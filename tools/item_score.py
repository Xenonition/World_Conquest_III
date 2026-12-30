"""Scores every WC3 item by simulating it on the game's own units (replaces item_audit.py's fixed costs).

    python tools/item_score.py            # dump the data from the game, score, write docs/item-audit/points.csv
    python tools/item_port.py             # put the points into resources/data/wc3_items.cfg

The game itself writes the data (tests/dump_items.lua: items with macros expanded, units with their real
resistances, what each book unlocks), so what is scored is what players get.

How an item is scored
- Fighting value of a unit = damage it deals x how long it lasts. Each turn it makes one attack with its
  best weapon and receives one (65% melee, 35% ranged). Lasting = hitpoints (plus healing over
  HEAL_TURNS turns) / damage taken, against average enemy damage and damage types (measured from the units).
- The item is applied to every level 2 and 3 unit. Its value there is
  100 x ln(new / old fighting value), so +10% is about 10 and effects add up instead of compounding.
- The score is the average over the best quarter of the units that can use it: an item goes to a unit it
  suits, and a mage's item is scored on mages.
- Effects count in full, with nothing taken off for overkill or healing a unit that is hardly hurt; how often
  they apply (neighbours, set-ups) is an average. Healing each turn is priced at HEAL_USED of its amount.
- Auras count through ALLIES adjacent allies or FOES adjacent enemies.
- What the simulation can't see (moves, hiding, gold...) has a fixed cost in the tables at the end of it.
- Everything simulated is multiplied by SCALE, set so the median equipment item keeps the 22.5 points it
  had: prices and drop targets in lua/wc3/config.lua stay meaningful.
"""
import argparse
import collections
import csv
import math
import os
import re
import statistics
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from preview_ui import userdata  # noqa: E402
from run_tests import DEFAULT_EXE  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "docs", "item-audit", "points.csv")

SCALE = 0.64
ALLIES, FOES = 1.3, 1.5   # adjacent units an aura reaches in a typical turn
MELEE = 0.65              # share of attacks received that are melee
HEAL_TURNS = 1.25         # turns of healing that count as extra hitpoints
HEAL_USED = 0.6           # healing each turn (healers, regeneration) is priced at 60% of its full amount: nobody
                          # keeps wounded units next to a healer every turn, and full use should be a bargain
POISON, BURN = 8, 16      # hitpoints lost to one turn of poison or incineration: curing it, or a kill before the
                          # first turn, makes up for the later turns
OUTLIVES = 0.65           # share of the enemies hit that live to attack on their own turn, still slowed
FOE_HP_LEFT = 35          # hitpoints an enemy has left when a chance to kill comes up
TO_HIT = 0.5              # average chance to hit, both ways
ENEMY_DAMAGE = 27.4       # average best attack of a level 2 unit (damage x strikes)
STRIKES = 3.2
ALLY_HP = 46.5
SET_BONUS = 0.25          # a set bonus needs one named item out of 479
DAMAGE_FLOOR = -12        # losing the attack costs no more: whoever carries it still blocks, leads or heals
BOOK = 0.4                # a book only pays off after the last level, one advancement at a time
DTYPES = ("blade", "pierce", "impact", "fire", "cold", "arcane")
TYPE_SHARE = {"blade": .35, "pierce": .25, "impact": .20, "fire": .10, "cold": .04, "arcane": .06}
MAGIC_TYPES = {"fire", "cold", "arcane", "lightning", "arcane_focus", "electric", "energy"}
CAPS = {"blade": 80, "pierce": 80, "impact": 80, "fire": 90, "cold": 90, "arcane": 70}
ARMY = {1: .3, 2: .4, 3: .25, 4: .05}  # allies' levels, for leadership

# Fixed costs, in final points. Moves, hiding and other things the fight simulation can't see.
MOVE, VISION, LOYAL, XP_PER_PCT = 6, .5, 2, .5
EFFECT_POINTS = {"alignment": 1, "movement_costs": 6, "fearless": 2, "healthy": 3, "wc2_min_defense": 6}
STATUS_POINTS = {"unpoisonable": 3, "undrainable": .5, "unplagueable": .5}
ABILITY_POINTS = {
    "skirmisher": 10, "distract": 8, "teleport": 8, "penetrate_loti": 6, "wardrums_loti": 14,
    "ambush": 6, "concealment": 4, "nightstalk": 10, "lesser nightstalk loti": 6, "twilightstalk_loti": 4,
    "submerge": 4, "illumination": 6, "improved illumination loti": 8, "darkens_loti": 6, "darkens": 8,
    "darkness": 6, "producer_loti": 6, "steals_loti": 4, "tax collector loti": -4, "bezoar": 0,
    "curing": 4, "feeding": 4, "unholy hunger loti": 4, "murderlust_loti": 5, "killhunger_loti": 2,
    "evisceration_loti": 5, "martyrdom_loti": 4, "relentless tide loti": 6, "triggerable_loti": 4,
    "vindictive_loti": 3, "unforgiving_loti": 3, "autocast_loti": 12, "from the ashes loti": 12,
    "necromancy_loti": 12, "cowardice_loti": -5, "parasite_loti": -4, "wc2_corruption": 10,
    "unholybane_loti_16": 4, "tenacity": 3, "firststrike_leadership_loti": 5, "alliance_loti": 5,
}
SPECIAL_POINTS = {
    "plague": 4, "plague(Deathblade)": 6, "plague(Ghost)": 6, "plague(Revenant)": 6, "plague(Soulless)": 6,
    "firststrike": 4, "knockback_loti": 5, "supreme knockback loti": 6, "hit and run loti": 8,
    "wc2_disengage": 4, "mind_raid_loti": 3, "killjoy_loti": 5, "sense of purpose loti": 2,
    "soul extraction loti": 4, "nosferatu gorge loti": 4,
    "raijers saloon loti": 4, "infect_loti": 2, "greater infect loti": 3, "trickery_loti": 4, "doom_loti": 6,
    "arcane_damage": 3, "lord of the flies loti": 0, "shockwave_loti": 6,
    "chaotic loti": 1, "lawful loti": 1, "kamikaze sprint loti": 6,
}
ITEM_POINTS = {  # one-time effects run by [on_equip]: full heal; restored moves and attacks
    "greater_healing_potion": 8, "healing_potion": 3, "potion_of_vitality": 3,
}
# damage multipliers of specials: (own attack, defending); a x2 that needs a set-up counts part of the time
DAMAGE_MULT = {
    "backstab": (1.5, 1), "greater backstab loti": (1.75, 1), "uber backstab loti": (2, 1), "lurk_loti": (1.3, 1),
    # these double both sides' damage, or repeat the fight; targets die before it all counts
    "charge": (1.6, 1), "anger_loti": (1.6, 1), "lesser berserk loti 2": (1.5, 1.5), "lesser berserk loti 3": (1.8, 1.8),
    "lesser berserk loti 5": (2.2, 2.2), "berserk": (2.5, 2.5), "cleave_loti": (1.3, 1), "explosive_loti": (1.5, 1),
    "cone_loti": (1.45, 1), "hose_loti": (1.4, 1), "pierce_loti": (1.1, 1), "anarchy_loti": (1.15, 1.15),
    "misanthropia_loti": (1.2, 1.2), "misnania_loti": (1.07, 1.07), "misdryadia_loti": (1.1, 1.1),
    "misorcia_loti": (1.1, 1.1), "misdraconia_loti": (1.1, 1.1), "unholybane_loti": (1.25, 1.25),
    "wc3_gamble_damage": (1.5, 1.5),
    "swarm": (.75, .75),  # strikes fall with the hitpoints left
}
# multipliers on what the enemy deals back in the same fight: (own attack, defending)
FOE_MULT = {
    "struggle_loti": (.8, .8), "dazzle_loti": (.92, .92), "lethargy_loti": (.8, .8), "lesser lethargy loti": (.85, .85),
    "mayhem_loti": (.8, 1), "absorb": (.75, .75), "horrid_loti_dummy": (.67, 1), "distant attack loti": (.1, 1),
    "charge": (1.6, 1), "anger_loti": (1.6, 1), "wc3_parry": (1, .6), "deflect": (1, .8),
    "lesser berserk loti 2": (1.5, 1.5), "lesser berserk loti 3": (1.8, 1.8), "lesser berserk loti 5": (2.2, 2.2),
    "berserk": (2.5, 2.5),
}
HIT_MULT = {"magical": (.7, .7), "focused_loti": (.8, .8), "guided_loti": (.9, .9), "marksman": (.6, TO_HIT)}
# extra damage per fight by a hit that lands, whatever the weapon: poison, burning, impact
RIDERS = {"poison": POISON, "infect_loti": POISON, "greater infect loti": POISON, "incinerate_loti": BURN, "extra damage 5 impact loti": 4,
          "explosive slow loti": 2}
# chance to kill outright with each hit: (own attack, defending)
KILL_CHANCE = {"disintegrate_loti": (.02, .02), "soul annihilation loti": (.01, .01), "soul thrash loti": (.01, 0)}


def log(x):
    return 100 * math.log(max(x, .05))


def num(v, default=0.0):
    m = re.match(r"^\s*([+-]?\d+(?:\.\d+)?)", str(v if v is not None else ""))
    return float(m.group(1)) if m else default


def kids(n, tag):
    return [c for c in n["children"] if c["tag"] == tag]


def load(path):
    """The {tag|key=<value>|{child}} lines tests/dump_items.lua writes."""
    with open(path, encoding="utf-8") as f:
        s = f.read()
    s = s[s.index('data="') + 6:s.rindex('"')]

    def node(i):
        j = i + 1
        while s[j] not in "|}":
            j += 1
        n = {"tag": s[i + 1:j], "attrs": {}, "children": []}
        while s[j] == "|":
            j += 1
            if s[j] == "{":
                c, j = node(j)
                n["children"].append(c)
            else:
                k = s.index("=<", j)
                e = s.index(">", k)
                n["attrs"][s[j:k]] = re.sub(r"%([0-9A-F]{2})", lambda m: chr(int(m.group(1), 16)), s[k + 2:e])
                j = e + 1
        return n, j + 1
    out, i = [], 0
    while i < len(s):
        if s[i] == "{":
            n, i = node(i)
            out.append(n)
        else:
            i += 1
    return out


class Unit:
    def __init__(self, n, magic_names):
        a = n["attrs"]
        self.id, self.level, self.hp = a["id"], int(a["level"]), num(a["hp"])
        self.final = a["final"] == "true"
        self.res = {t: num(a[t]) for t in DTYPES}
        self.hit = 1 - (num(a["flat"]) + num(a["castle"])) / 200  # half in the open, half in a castle
        self.attacks = []
        self.names = magic_names
        for at in kids(n, "attack"):
            self.add_attack(at["attrs"], [(s["tag"], s["attrs"]) for sp in kids(at, "specials") for s in sp["children"]])
        self.abilities = [(x["tag"], x["attrs"]) for ab in kids(n, "abilities") for x in ab["children"]]
        self.fights = 1      # attacks on its own turn
        self.points = 0      # fixed costs, final points
        self.aura = 0        # simulated auras, before SCALE

    def add_attack(self, a, specials):
        at = {"name": a.get("name", ""), "range": a.get("range", "melee"), "type": a.get("type", "blade"),
              "base": num(a.get("damage")), "num": num(a.get("number"), 1), "pct": 0.0, "flat": 0.0, "npct": 0.0,
              "nflat": 0.0, "specials": list(specials), "defend": num(a.get("defense_weight"), 1) > 0, "pen": {}}
        at["magic"] = at["range"] == "ranged" and at["type"] in MAGIC_TYPES or at["name"] in self.names
        self.attacks.append(at)
        return at

    def copy(self):
        u = Unit.__new__(Unit)
        u.__dict__.update(self.__dict__)
        u.res = dict(self.res)
        u.attacks = [dict(x, specials=list(x["specials"]), pen=dict(x["pen"])) for x in self.attacks]
        u.abilities = list(self.abilities)
        return u

    def value(self):
        """(damage dealt, staying power) per turn."""
        ids = {a.get("id"): (t, a) for t, a in self.abilities}
        taken = {"melee": 1.0, "ranged": 1.0, "own": 1.0}  # multipliers on damage taken when defending / attacking
        heal = 0.0
        hits_taken = 2 * STRIKES * self.hit

        def strike(at, offence):
            """(damage, healing, multiplier on the enemy's damage) of one fight with this attack."""
            i = 0 if offence else 1
            dmg = max(1.0, at["base"] * (1 + at["pct"] / 100) + at["flat"])
            n = max(1.0, at["num"] * (1 + at["npct"] / 100) + at["nflat"])
            hit, mult, rider, foe, sp_heal = TO_HIT, 1.0, 0.0, 1.0, 0.0
            seen = set()
            for tag, s in at["specials"]:
                sid = s.get("id", "")
                if sid == "suck" or sid == "spell_suck" or sid == "devastating_blow":
                    pass  # these add up
                elif sid in seen:
                    continue
                seen.add(sid)
                if sid in HIT_MULT:
                    hit = max(hit, HIT_MULT[sid][i])
                mult *= DAMAGE_MULT.get(sid, (1, 1))[i]
                rider = max(rider, RIDERS.get(sid, 0))
                if tag == "slow":
                    foe *= .7
                foe *= FOE_MULT.get(sid, (1, 1))[i]
            hits = n * hit
            seen_sum = collections.Counter()
            for tag, s in at["specials"]:
                seen_sum[s.get("id", "")] += num(s.get("suck")) + num(s.get("devastating_blow"))
            sp_heal += hits * (seen_sum["suck"] + seen_sum["spell_suck"])
            dmg *= mult * (1 + at["pen"].get(at["type"], 0) / 100)
            total = dmg * hits + hits * seen_sum["devastating_blow"] / 100 * .2 * FOE_HP_LEFT
            total += hits * FOE_HP_LEFT * sum(KILL_CHANCE[sid][i] for sid in seen if sid in KILL_CHANCE)
            total += rider * (1 - (1 - hit) ** n)
            for tag, s in at["specials"]:
                if tag == "drains":
                    sp_heal += total * num(s.get("value"), 50) / 100 * .8  # not from the undead
                elif s.get("id") == "leeches_loti":
                    sp_heal += total * .1
            slowed = 1 - (1 - hit) ** n if any(tag == "slow" for tag, s in at["specials"]) else 0.0
            return total, sp_heal, foe, slowed

        conv = sum(num(a.get("sub")) for t, a in self.abilities if a.get("id") == "conviction_loti") / 100
        frail = sum(num(a.get("sub")) for t, a in self.abilities if a.get("id") == "frail tide loti") / 100
        banner = .15 if "wc3_plague_banner" in ids else 0

        def soften(at, total):
            return total * (1 + banner + (conv if at["type"] in ("fire", "cold", "arcane") else frail))

        best = (0.0, 0.0, 1.0, 0.0)
        for at in self.attacks:
            t, h, f, sl = strike(at, True)
            t = soften(at, t)
            if t + h * .5 + (1 - f + .5 * OUTLIVES * sl) * 10 > best[0] + best[1] * .5 + (1 - best[2] + .5 * OUTLIVES * best[3]) * 10:
                best = (t, h, f, sl)
        dealt = best[0] * self.fights
        heal += best[1] * self.fights
        taken["own"] = best[2]
        for rng, share in (("melee", MELEE), ("ranged", 1 - MELEE)):
            back = (0.0, 0.0, 1.0)
            for at in self.attacks:
                if at["range"] == rng and at["defend"]:
                    t, h, f, sl = strike(at, False)
                    t = soften(at, t)
                    if t > back[0]:
                        back = (t, h, f)
            dealt += share * back[0]
            heal += share * back[1]
            # an enemy slowed by our attack deals half damage until its own turn ends (slowing it again adds nothing)
            slowed = best[3] * OUTLIVES
            taken[rng] = slowed * min(.5, back[2]) + (1 - slowed) * back[2]
        # damage taken: half while attacking, half while defending
        steadfast = 50 if "steadfast" in ids else 70 if "unyielding_loti" in ids else None
        zeal = "zeal_loti" in ids
        guard = 10 if "careful_loti" in ids else 0
        alone = .35 * sum(num(a.get("add")) for t, a in self.abilities if a.get("id") in ("forsaken_loti", "exile_loti"))
        magic_ward = sum(num(a.get("add")) for t, a in self.abilities if a.get("id") == "antimagic_loti")

        def through(defending):
            total = 0
            for t, share in TYPE_SHARE.items():
                r = self.res[t] + alone + (magic_ward if t in ("fire", "cold", "arcane") else 0)
                if r > 0 and defending and steadfast:
                    r = max(r, min(2 * r, steadfast))
                if r > 0 and not defending and zeal:
                    r = max(r, min(2 * r, 70))
                if defending:
                    r += guard
                total += share * (1 - min(r, CAPS[t]) / 100)
            return total
        foe_cut = 1.0
        for t, a in self.abilities:
            if a.get("id") in ("despair_loti", "forcefield"):
                foe_cut *= 1 + num(a.get("value")) / 100
            elif a.get("id") == "diversion":
                foe_cut *= .85
            elif a.get("id") in ("freezing_loti", "northfrost aura loti"):
                foe_cut *= .8  # halves the attacks of enemies that start their turn close enough
            elif a.get("id") == "thorns_loti":
                dealt += 4 * STRIKES * self.hit * .35
            elif a.get("id") == "retribution_loti":
                dealt += .25 * ENEMY_DAMAGE * self.hit
            elif a.get("id") == "absorb_loti":
                heal += hits_taken * num(a.get("value"), 1)
            elif a.get("id") == "mockery_loti":
                heal += 2 * STRIKES * (1 - self.hit) * 2
            elif a.get("id") == "blood drinking loti":
                heal += 1.5
            elif a.get("id") == "leech_loti":
                dealt += 2 * FOES
                heal += 2 * FOES
            elif a.get("id") == "dark aura loti":
                dealt += FOES * POISON
            elif a.get("id") == "deathaura_loti":
                dealt += FOES * (num(a.get("damage")) + POISON)
            elif a.get("id") == "flaming radiance loti":
                dealt += FOES * 12
            elif a.get("id") == "wrath_loti":
                dealt += best[0] and 1.5 * STRIKES * TO_HIT
            elif a.get("id") in ("cancer_loti",):
                heal -= 8
            elif a.get("id") == "frostbite_loti":
                heal -= 24 * (1 - self.res["cold"] / 100)
        regen = max([num(a.get("value")) for t, a in self.abilities if t == "regenerate"] or [0])
        heal += regen * HEAL_USED
        if any(a.get("id") == "wc3_bloodprice" for at in self.attacks for t, a in at["specials"]):
            heal -= 4
        blow = ENEMY_DAMAGE * self.hit * foe_cut
        per_turn = blow * (through(False) * taken["own"]
                           + through(True) * (MELEE * taken["melee"] + (1 - MELEE) * taken["ranged"]))
        lasting = max(self.hp * .3, self.hp + heal * HEAL_TURNS) / max(per_turn, 1)
        return dealt, lasting


def lead(level):
    return sum(w * log(1 + .25 * max(0, level - lv)) for lv, w in ARMY.items())


def aura_points(tag, a):
    """What an ability does for adjacent allies: before SCALE."""
    sid = a.get("id", "")
    value = num(a.get("value"), num(a.get("add")))
    if sid.startswith("leadership loti") or sid == "leadership":
        return ALLIES * lead(int(sid[-1]) if sid[-1].isdigit() else 2)
    if sid in ("antisocial", "anathema_loti"):
        return .5 * ALLIES * log(1 + value / 100)  # a drawback you can mostly avoid: keep it away from allies
    if tag == "leadership" and sid not in ("despair_loti", "forcefield", "alliance_loti"):
        return ALLIES * log(1 + value / 100)
    if sid in ("despair_loti", "forcefield"):
        return -.5 * log(1 + value / 100)  # enemies next to it also fight its neighbours
    if sid in ("shield_loti", "royalty", "aura of power") or sid.startswith("increase_resistance"):
        v = value or (25 if "25" in sid else 20)
        return -ALLIES * log(1 - v / 100)
    if sid == "antimagic_loti":
        return -ALLIES * log(1 - .17 * value / 100)
    if sid == "conviction_loti":
        return ALLIES * log(1 + .25 * num(a.get("sub")) / 100)
    if sid == "frail tide loti":
        return ALLIES * log(1 + .75 * num(a.get("sub")) / 100)
    if sid == "wc3_plague_banner":
        return ALLIES * log(1.15)
    if sid == "wc3_plague_banner_allies":
        return .5 * ALLIES * log(.9)
    if sid == "wc3_marshal":
        return ALLIES * log((TO_HIT + .15) / TO_HIT)
    if sid == "marksman_leadership_loti":
        return ALLIES * log(1 + .4 * .55 * .2)
    if sid == "backstab_leadership_loti":
        return ALLIES * log(1 + .6 * .55 * .4)
    if sid == "charge_leadership_loti":
        return ALLIES * log(1 + .6 * .55 * .15)
    if sid == "drain_leadership_loti":
        return ALLIES * log(1 + .6 * .25 * ENEMY_DAMAGE * .8 * HEAL_TURNS / ALLY_HP)
    if sid == "poison_leadership_loti":
        return ALLIES * log(1 + .55 * POISON / (ENEMY_DAMAGE * TO_HIT))
    if sid == "hate speech loti":
        return ALLIES * log(1 + .55 * .15)
    if sid == "diversion":
        return ALLIES * .5 * -log(.85)
    if sid == "freezing_loti":
        return .5 * -log(.8)
    if sid == "northfrost aura loti":
        return ALLIES * -log(.8) + 15  # two hexes: covers its neighbours, and enemies move half as far
    if sid == "thorns aura loti":
        return ALLIES * log(1 + 4 * STRIKES * TO_HIT * .35 / (ENEMY_DAMAGE * .8))
    if sid == "wc3_lone_mender":
        return HEAL_USED * .8 * log(1 + 16 * HEAL_TURNS / ALLY_HP)
    if tag == "heals" and value > 0:
        return HEAL_USED * ALLIES * log(1 + value * HEAL_TURNS / ALLY_HP)
    return 0


UNKNOWN = collections.Counter()
SIMULATED = {"steadfast", "unyielding_loti", "zeal_loti", "careful_loti", "forsaken_loti", "exile_loti", "thorns_loti",
             "retribution_loti", "absorb_loti", "mockery_loti", "blood drinking loti", "leech_loti", "dark aura loti",
             "deathaura_loti", "flaming radiance loti", "wrath_loti", "cancer_loti", "frostbite_loti", "regenerates"}
SIM_SPECIALS = {"suck", "spell_suck", "devastating_blow", "slow", "horrid_loti", "drains", "wc3_bloodprice", "leeches_loti",
                "wc3_gamble", ""}


def add_ability(u, tag, a):
    sid = a.get("id", "")
    same = [i for i, (t, b) in enumerate(u.abilities) if t == tag and b.get("id") == sid]
    if same and num(u.abilities[same[0]][1].get("value")) >= num(a.get("value")):
        return  # it has it already
    aura = aura_points(tag, a)
    if sid in ABILITY_POINTS:
        u.points += ABILITY_POINTS[sid]
    elif not aura and sid not in SIMULATED and tag != "regenerate" and a.get("value", "x") != "":
        if len(a) > 2:
            UNKNOWN["ability " + tag + ":" + sid] += 1
    u.aura += aura
    u.abilities.append((tag, a))


def matches(at, e):
    target = e.get("wc3_target")
    if target == "attuned":
        target = {"melee": "nonmagic_melee", "ranged": "nonmagic_ranged"}.get(e.get("attune"), "nonmagic")
    if target == "magic" and not at["magic"]:
        return False
    if target and target.startswith("nonmagic"):
        if at["magic"] or (target != "nonmagic" and not target.endswith(at["range"])):
            return False
    if e.get("range") and at["range"] not in e["range"].split(","):
        return False
    return not e.get("type") or at["type"] in e["type"].split(",")


def apply(u, effects, attune=None):
    """Puts [effect]s on a unit. Returns False when an attack effect finds no attack."""
    touched = None
    for n in effects:
        e = dict(n["attrs"], attune=attune)
        a = e.get("apply_to")
        if a == "attack":
            hit = [at for at in u.attacks if matches(at, e)]
            specials = [(s["tag"], s["attrs"]) for sp in kids(n, "set_specials") for s in sp["children"]]
            if hit:
                touched = True
            elif touched is None:
                touched = False
            for at in hit:
                v = e.get("increase_damage")
                if v:
                    at["pct" if "%" in v else "flat"] += num(v)
                v = e.get("increase_attacks")
                if v:
                    at["npct" if "%" in v else "nflat"] += num(v)
                if e.get("set_type"):
                    at["type"] = e["set_type"]
                gone = (e.get("remove_specials") or "").split(",")
                at["specials"] = [s for s in at["specials"] if s[1].get("id") not in gone] + specials
            if hit:
                for tag, s in {x[1].get("id", ""): x for x in specials}.values():
                    sid = s.get("id", "")
                    share = 1 if len(hit) == len(u.attacks) else .8
                    if sid in SPECIAL_POINTS:
                        u.points += share * SPECIAL_POINTS[sid]
                    elif not any(sid in t for t in (SIM_SPECIALS, DAMAGE_MULT, HIT_MULT, FOE_MULT, RIDERS, KILL_CHANCE)):
                        UNKNOWN["special " + tag + ":" + sid] += 1
        elif a == "new_ability":
            for ab in kids(n, "abilities"):
                for x in ab["children"]:
                    add_ability(u, x["tag"], x["attrs"])
        elif a == "remove_ability":
            for ab in kids(n, "abilities"):
                gone = {(x["tag"], x["attrs"].get("id")) for x in ab["children"]}
                for t, b in [x for x in u.abilities if (x[0], x[1].get("id")) in gone]:
                    u.abilities.remove((t, b))
                    u.aura -= aura_points(t, b)
                    u.points -= ABILITY_POINTS.get(b.get("id"), 0)
        elif a in ("wc3_resistance", "resistance"):
            for r in kids(n, "resistance"):
                for t, v in r["attrs"].items():
                    if t in u.res:
                        u.res[t] += num(v) * (1 if a == "wc3_resistance" else -1)
        elif a == "wc2_min_resistance":
            for r in kids(n, "resistance"):
                for t, v in r["attrs"].items():
                    if t in u.res:
                        u.res[t] = max(u.res[t], 100 - num(v))
        elif a == "wc3_armour":
            for t, part in (("blade", 1), ("pierce", 1), ("impact", .5)):
                u.res[t] = 100 - (100 - u.res[t]) * (1 - num(e["value"]) * part / 100)
        elif a == "wc3_dodge":
            u.hit *= 1 - num(e["value"]) / 100
        elif a == "defense":
            for d in kids(n, "defense"):
                v = [num(d["attrs"].get(t)) for t in ("flat", "castle", "forest", "hills")]
                u.hit += sum(v) / len(v) / 100
        elif a == "hitpoints":
            v = e.get("increase_total") or ""
            if "$" in v:
                v = "9"  # Ghast's marrow: 3 per map won, seen from the middle of the campaign
            grow = u.hp * num(v) / 100 if "%" in v else num(v)
            u.hp += grow * (u.level if e.get("times") == "per level" else 1)
        elif a == "movement":
            u.points += MOVE * num(e.get("increase"))
        elif a == "vision":
            u.points += VISION * num(e.get("increase"))
        elif a == "wc3_penetrate":
            for at in u.attacks:
                at["pen"][e["type"]] = at["pen"].get(e["type"], 0) + num(e["value"])
        elif a == "max_attacks":
            u.fights += num(e.get("increase"))
        elif a == "max_experience":
            u.points -= XP_PER_PCT * num(e.get("increase"))
        elif a == "loyal":
            u.points += LOYAL
        elif a == "remove_attacks":
            u.attacks = [at for at in u.attacks if not matches(at, e)]
        elif a == "new_attack":
            u.add_attack(e, [(s["tag"], s["attrs"]) for sp in kids(n, "specials") for s in sp["children"]])
        elif a == "bonus_attack":
            pool = [at for at in u.attacks if (not e.get("range") or at["range"] == e["range"])
                    and e.get("force_original_attack") in (None, at["name"])]
            if pool:
                src = max(pool, key=lambda x: x["base"] * x["num"])
                at = dict(src, specials=src["specials"] + [(s["tag"], s["attrs"]) for sp in kids(n, "specials") for s in sp["children"]],
                          pen=dict(src["pen"]), name=e.get("name", ""))
                at["pct"] += num(e.get("damage"))
                at["npct"] += num(e.get("attacks") or e.get("number"))
                at["type"] = e.get("type") or at["type"]
                at["defend"] = num(e.get("defense_weight"), 1) > 0
                u.attacks.append(at)
        elif a == "status":
            u.points += sum(STATUS_POINTS.get(x.strip(), 0) for x in e.get("add", "").split(","))
        elif a in EFFECT_POINTS:
            u.points += EFFECT_POINTS[a]
        elif a not in ("new_advancement", "new_animation", "wc2_update_aura", "image_mod", "wc3_merge", "pre_teleport",
                       "post_teleport", "improve_bonus_attack", "opponent"):
            UNKNOWN["effect " + str(a)] += 1
    return touched is not False


def gain(unit, effects, attune=None):
    """Points of these effects on this unit, or None when it can't use them. Also the parts."""
    u = unit.copy()
    if not apply(u, effects, attune):
        return None
    # measured against at least a typical unit of its level: doubling a healer's tiny attack is not
    # worth what doubling a fighter's is
    parts = [SCALE * log(1 + (new - old) / max(old, typical))
             for old, new, typical in zip(unit.base, u.value(), unit.typical)]
    parts[0] = max(parts[0], DAMAGE_FLOOR)
    parts += [SCALE * u.aura, u.points]
    return sum(parts), parts


def best_quarter(units, effects, attune=None):
    rows = [(g[0], g[1], u.id) for u in units for g in [gain(u, effects, attune)] if g]
    if not rows:
        return 0.0, (0, 0, 0, 0), ""
    rows.sort(reverse=True)
    top = rows[:max(1, len(rows) // 4)]
    who = top[0][2] if rows[0][0] - rows[-1][0] > .05 else "any"
    return statistics.mean(r[0] for r in top), tuple(statistics.mean(r[1][i] for r in top) for i in range(4)), who


def book_steps(book, advancements):
    """The effects after one, two and three of the advancements a book opens, in the order they unlock."""
    have, out, steps, stages = {book}, [], 0, []
    while steps < 3:
        step = None
        for adv in advancements:
            need = [x.strip() for x in adv["attrs"].get("require_amla", "").split(",") if x.strip()]
            if adv["attrs"]["id"] not in have and need and book in " ".join(need) and all(x in have for x in need):
                step = adv
                break
        if not step:
            break
        have.add(step["attrs"]["id"])
        times = min(int(num(step["attrs"].get("max_times"), 1)), 3 - steps)
        for _ in range(times):
            # every advancement after the last level gives +3 HP and dearer levels: not the book's doing
            out += [e for e in kids(step, "effect") if e["attrs"].get("apply_to") not in ("max_experience", "hitpoints", "status")]
        steps += times
        stages.append(list(out))
    return stages


def score(item, units, advancements):
    attune = item["attrs"].get("attune")
    effects = kids(item, "effect")
    for oe in kids(item, "on_equip"):
        effects += [n for c in oe["children"] for n in ([c] if c["tag"] == "effect" else kids(c, "effect"))
                    + [e for v in kids(c, "value") for e in kids(v, "effect")]]
    pts, parts, who = best_quarter(units, effects, attune)
    note = ""
    for e in effects:
        if e["attrs"].get("apply_to") == "new_advancement":
            final = [u for u in units if u.final]
            p, bp, who = max(best_quarter(final, s, attune) for s in book_steps(e["attrs"]["id"], advancements))
            pts += BOOK * p
            parts = tuple(x + BOOK * y for x, y in zip(parts, bp))
            note = "book: %.0f x %s" % (p, BOOK)
    sets = 0.0
    for b in kids(item, "set_bonus"):
        with_set = best_quarter(units, effects + kids(b, "effect"), attune)[0]
        sets += SET_BONUS * (with_set - best_quarter(units, effects, attune)[0])
    once = ITEM_POINTS.get(item["attrs"]["id"], 0)
    return round(pts + sets + once, 1), parts, sets, once, who, note


def dump(exe):
    ud = userdata(os.path.join(os.environ.get("TEMP", "/tmp"), "wc3_item_score"))
    subprocess.run([exe, "--userdata-dir=" + ud, "--nosound", "-u", "wc3_dump_items"], timeout=120)
    return os.path.join(ud, "persist", "wc3_dump.cfg")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", help="an earlier dump (persist/wc3_dump.cfg) instead of running the game")
    ap.add_argument("--wesnoth", default=DEFAULT_EXE)
    ap.add_argument("--out", default=OUT)
    a = ap.parse_args()
    nodes = load(a.data or dump(a.wesnoth))
    with open(os.path.join(ROOT, "lua", "wc3", "items.lua"), encoding="utf-8") as f:
        text = f.read()
    names = "".join(re.findall(r'"([^"]*)"', text.split("items.MAGIC_NAMES =", 1)[1].split("\n\n", 1)[0]))
    units = [Unit(n, set(x.strip() for x in names.split(","))) for n in nodes if n["tag"] == "unit"]
    units = [u for u in units if u.level in (2, 3) and u.attacks]
    for u in units:
        u.base = u.value()
    for u in units:
        peers = [v.base for v in units if v.level == u.level]
        u.typical = [statistics.median(p[i] for p in peers) for i in (0, 1)]
    advancements = [n for n in nodes if n["tag"] == "advancement"]
    items = [n for n in nodes if n["tag"] == "item"]
    rows = []
    for it in items:
        pts, parts, sets, once, who, note = score(it, units, advancements)
        rows.append({"id": it["attrs"]["id"], "name": it["attrs"]["name"], "kind": it["attrs"]["kind"],
                     "sort": it["attrs"].get("loti_sort", ""), "points": pts,
                     "damage": round(parts[0], 1), "staying": round(parts[1], 1), "auras": round(parts[2], 1),
                     "other": round(parts[3] + once, 1), "sets": round(sets, 1), "best_on": who, "note": note})
    rows.sort(key=lambda r: r["id"])
    with open(a.out, "w", newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0]))
        wr.writeheader()
        wr.writerows(rows)
    gear = [r["points"] for r in rows if r["kind"] != "book"]
    print("%d items on %d units; median equipment %.1f, consumables %.1f" % (len(rows), len(units), statistics.median(gear),
          statistics.median(r["points"] for r in rows if r["kind"] == "book")))
    for k, n in sorted(UNKNOWN.items()):
        print("not scored:", k)


if __name__ == "__main__":
    main()
