"""Item audit for ADR 0002: catalogue every effect used by LotI items and WC2/WC3 artifacts,
and give every item a first-pass point score.

    wesnoth -p _main.cfg <outdir> --preprocess-defines=MULTIPLAYER,LOAD_WC2,NORMAL
    python tools/item_audit.py <outdir>/_main.cfg.plain docs/item-audit

Writes items.csv (one row per item) and effects.md (every effect type, its count, how
LotI applies it, and its point cost). Point costs live in COSTS / SPECIAL_COSTS /
ABILITY_COSTS below: a first pass, meant to be tuned.

Scale: 1 point is roughly +1% to a typical unit's fighting value. A weapon-class item
(sort=sword, bow, ...) only affects that unit's attacks of that class, about one attack,
so its attack bonuses cost half what the same bonus on a non-weapon item (all attacks) costs.

Each item is scored for the unit it suits: the best of three profiles.
- fighter: everything counts; `magic` and `spell_suck` count nothing.
- mage: `magic` and `spell_suck` count double (a mage's main attack); the unit's other
  attack changes (damage, strikes, specials) count a quarter. In LotI a magic attack gets
  only the `magic` bonus, never `damage` or an item's specials (stats.lua, PART V).
- support: changes to the unit's own attacks count nothing, so a scout or aura item whose
  drawback is weaker attacks is judged on what it is for.
"""
import collections
import csv
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import wml_plain as w  # noqa: E402

# How LotI's stat builder reads each item key (loti/lua/stats.lua, PART IV-V)
WEAPON_SORTS = {"sword", "bow", "axe", "xbow", "dagger", "knife", "spear", "mace", "staff",
                "polearm", "sling", "exotic", "thunderstick", "claws", "essence", "weaponword"}
CONSUMABLE_SORTS = {"potion", "gem", "gold"}
DAMAGE_TYPES = ["blade", "pierce", "impact", "fire", "cold", "arcane"]
BOOKKEEPING_KEYS = {"name", "image", "number", "sort", "flavour", "icon", "description_override",
                    "drop", "expanded_drop", "gladiators_drop", "rare_drop", "inferno_drop",
                    "gem", "gem_expanded", "high_gem", "delayed_variable_substitution",
                    "obsidians", "topazes", "opals", "pearls", "diamonds", "rubies", "emeralds",
                    "amethysts", "sapphires", "black_pearls", "gold_quantity", "armour",
                    "description", "info", "sound", "sound_male", "sound_female", "not_available"}
GEM_KEYS = ["obsidians", "topazes", "opals", "pearls", "diamonds", "rubies", "emeralds",
            "amethysts", "sapphires", "black_pearls"]
DROP_KEYS = ["drop", "expanded_drop", "gladiators_drop", "rare_drop", "inferno_drop"]

# key -> (rule text, cost on a weapon-class item, cost on any other item), per unit of value
KEY_RULES = {
    "damage": ("Weapon item: +X% damage on the unit's attacks of that weapon class. Other items: +X% damage on all attacks except magic attacks.", 0.5, 1.0),
    "damage_plus": ("+X flat damage per strike (weapon class, or all attacks on other items).", 3.0, 6.0),
    "melee_damage": ("+X% damage on melee attacks.", None, 0.75),
    "melee_damage_plus": ("+X flat damage on melee attacks.", None, 4.5),
    "ranged_damage": ("+X% damage on ranged attacks.", None, 0.75),
    "ranged_damage_plus": ("+X flat damage on ranged attacks.", None, 4.5),
    "attacks": ("Weapon item: +X% strikes on that weapon class. Other items: +X strikes (flat) on all attacks.", 0.5, 15.0),
    "attacks_plus": ("+X strikes (flat) on that weapon class.", 8.0, 15.0),
    "suck": ("Heals the wielder X HP on each hit (blade, pierce, impact or arcane); shown as the special 'suck'.", 2.0, 3.0),
    "devastating_blow": ("X% chance per hit that the target loses 20% of its HP; cannot kill.", 0.4, 0.6),
    "damage_type": ("Changes the damage type of that weapon class (all attacks on other items).", 2.0, 2.0),
    "merge": ("Merges all strikes of that weapon class into one strike of the total damage.", 0.0, 0.0),
    "magic": ("+X% damage on 'magic' attacks: ranged fire/cold/arcane/lightning attacks, or attacks on a hard-coded name list. Magic attacks get no `damage` bonus and no item specials.", 0.5, 0.5),
    "spell_suck": ("Heals X HP on each hit with a 'magic' attack.", 2.0, 2.0),
    "defence": ("Multiplies blade and pierce damage taken by (100-X)%, impact by (100-X/2)%; resistances are capped at 80%.", 0.6, 0.6),
    "dodge": ("Multiplies the unit's chance to be hit on every terrain by (100-X)%.", 1.2, 1.2),
    "vision": ("+X vision range.", 0.5, 0.5),
}
for t in DAMAGE_TYPES:
    KEY_RULES[t + "_resist"] = ("+X%% %s resistance (added; capped: physical 80%%, fire/cold 90%%, arcane 70%%)." % t, 0.2, 0.2)
    KEY_RULES[t + "_penetrate"] = ("Adjacent enemies this unit attacks get -X%% %s resistance (max 80)." % t, 0.15, 0.15)
# Keys present in items that the stat builder never reads: silent no-ops (typos)
DEAD_KEYS = {"resist_pierce", "resist_blade", "arcane_resit", "fire_resistance"}

# [effect] apply_to -> (rule text, points per item that has it, or per unit of `increase`)
EFFECT_COSTS = {
    "movement": ("Standard: +X moves.", 6.0, "increase"),
    "hitpoints": ("Standard: +X max HP (or +X%).", 0.6, "increase"),
    "new_ability": ("Standard: grants abilities (scored per ability).", 0.0, None),
    "new_attack": ("Standard: adds an attack.", 15.0, None),
    "bonus_attack": ("LotI: adds a copy of the unit's strongest attack with changed stats (stat builder).", 12.0, None),
    "improve_bonus_attack": ("LotI: improves a bonus attack.", 6.0, None),
    "new_advancement": ("LotI: grants an advancement (stat builder).", 10.0, None),
    "max_attacks": ("LotI: more attacks per turn.", 20.0, None),
    "alignment": ("Changes alignment.", 3.0, None),
    "movement_costs": ("Changes movement costs (e.g. flying, swimming).", 8.0, None),
    "defense": ("Standard: changes terrain defence.", 6.0, None),
    "status": ("Sets a status (e.g. unpoisonable, unslowable).", 5.0, None),
    "attack": ("Standard: modifies attacks (filters on range/name).", 0.0, "attack"),
    "new_animation": ("Visual only.", 0.0, None),
    "new animation": ("Typo of new_animation; probably a no-op (not checked in game).", 0.0, None),
    "image_mod": ("Visual only.", 0.0, None),
    "zoc": ("Standard: zone of control on/off.", 5.0, None),
    "fearless": ("WC2: fearless trait effect.", 3.0, None),
    "healthy": ("WC2: healthy trait effect.", 4.0, None),
    "max_experience": ("Standard: changes XP needed to level (per % less).", -0.3, "increase"),
    "remove_ability": ("Standard: removes an ability (a drawback).", -6.0, None),
    "remove_attacks": ("Standard: removes attacks (a drawback).", -15.0, None),
    "resistance": ("Standard: changes resistances.", 0.2, "resistance"),
    "wc2_min_resistance": ("WC2 Lua: raises resistances up to a floor, never lowers them.", 0.1, "resistance"),
    "wc2_min_defense": ("WC2 Lua: raises terrain defence up to a floor.", 6.0, None),
    "wc2_update_aura": ("WC2 Lua: picks the halo for illumination/darkness/forcefield.", 0.0, None),
    "pre_teleport": ("Standard: teleport animation.", 0.0, None),
    "post_teleport": ("Standard: teleport animation.", 0.0, None),
    "opponent": ("Unknown in this position; check by hand.", 0.0, None),
}

# Specials and abilities: cost per item that has it, looked up by "tag:id", then id, then the
# tag default. Each LotI one was read (its description in the preprocessed add-on) and priced
# against the anchors marksman 10, leadership 10, regenerates 15, poison/slow 8. A paired tag
# (the second half of a two-tag special, e.g. horrid's damage part) costs 0. Negative = drawback.
SPECIAL_COSTS = {
    "_tag": {"poison": 8, "slow": 8, "chance_to_hit": 8, "drains": 8, "berserk": 10,
             "plague": 5, "firststrike": 5, "petrifies": 15, "damage": 6, "attacks": 6,
             "dummy": 8, "heal_on_hit": 6},
    # strikes, counters
    "anger_loti": 8, "distant attack loti": 15, "berserk": 15, "lesser berserk loti 2": 6,
    "wct_fury": 8, "firststrike": 5, "swarm": -3,
    # chance to hit
    "marksman": 10, "magical": 10, "focused_loti": 12, "deflect": 6, "wc2x_parry": 10,
    "struggle_loti": 6, "wc2x_gamble": 8, "wc2x_gamble_damage": 0, "dazzle_loti": 4,
    "sense of purpose loti": 2, "trickery_loti": 5,
    # damage multipliers
    "backstab": 8, "greater backstab loti": 10, "uber backstab loti": 14, "charge": 5,
    "lurk_loti": 6, "absorb": 8, "anarchy_loti": 4, "chaotic loti": 2, "lawful loti": 2,
    "lord of the flies loti": 3, "misanthropia_loti": 5, "misdraconia_loti": 3,
    "misdryadia_loti": 3, "misnania_loti": 3, "misorcia_loti": 3, "unholybane_loti": 5,
    "damage:horrid_loti": 8, "horrid_loti_dummy": 0, "arcane_damage": 4,
    "extra damage 5 impact loti": 6,
    # splash
    "cleave_loti": 12, "explosive_loti": 15, "explosive slow loti": 10, "cone_loti": 15,
    "hose_loti": 20, "pierce_loti": 8, "kamikaze sprint loti": 8, "shockwave_loti": 12,
    # kill chances, control, after-hit
    "disintegrate_loti": 8, "soul annihilation loti": 5, "soul thrash loti": 5,
    "knockback_loti": 5, "supreme knockback loti": 8, "stun": 5, "mayhem_loti": 6,
    "lethargy_loti": 6, "incinerate_loti": 15, "killjoy_loti": 5, "mind_raid_loti": 2,
    "hit and run loti": 8, "wc2_disengage": 4,
    # drain, poison, plague
    "drains": 8, "wc2x_bloodprice": 10, "leeches_loti": 4, "poison": 8, "infect_loti": 6,
    "greater infect loti": 8, "plague": 4, "plague(Deathblade)": 6, "plague(Ghost)": 6,
    "plague(Revenant)": 6, "plague(Soulless)": 6, "slow": 8,
}
ABILITY_COSTS = {
    "_tag": {"leadership": 10, "regenerate": 15, "heals": 8, "skirmisher": 10, "hides": 6,
             "illuminates": 6, "teleport": 8, "resistance": 8, "dummy": 8, "damage": 8,
             "poison": 8, "firststrike": 6, "chance_to_hit": 8, "drains": 8, "berserk": 8,
             "periodic_damage_aura": 8, "steadfast": 8},
    # auras that buff allies
    "leadership loti 6": 18, "banner": 15, "extra damage aura loti 10": 8,
    "extra damage aura loti 25": 18, "alliance_loti": 6, "leadership:aura of power": 15,
    "resistance:aura of power": 6, "leadership:royalty": 20, "resistance:royalty": 10,
    "wc2x_marshal": 12, "marksman_leadership_loti": 15, "backstab_leadership_loti": 15,
    "berserk_leadership_loti": 20, "charge_leadership_loti": 10, "drain_leadership_loti": 12,
    "firststrike_leadership_loti": 10, "poison_leadership_loti": 15, "shield_loti": 12,
    "antimagic_loti": 10, "relentless tide loti": 6, "hate speech loti": 6, "martyrdom_loti": 4,
    "distract": 8, "thorns aura loti": 8, "evisceration_loti": 6,
    # auras that hurt enemies
    "despair_loti": 12, "forcefield": 8, "diversion": 10, "conviction_loti": 8,
    "frail tide loti": 10, "wc2x_plague_banner": 6, "wc2x_plague_banner_allies": 0,
    "dark aura loti": 15, "freezing_loti": 15, "northfrost aura loti": 22,
    "flaming radiance loti": 15, "deathaura_loti": 18, "leech_loti": 6, "wc2_corruption": 10,
    "unholybane_loti_16": 6,
    # healing
    "heals:": 4, "healing": 8, "curing": 10, "healing_loti_16": 14, "healing_loti_40": 22,
    "wc2x_lone_mender": 10, "regenerates": 15, "regenerates loti 16": 22,
    "regenerates loti 24": 26, "absorb_loti": 4, "blood drinking loti": 3, "killhunger_loti": 3,
    "murderlust_loti": 5, "mockery_loti": 4, "feeding": 4, "unholy hunger loti": 4,
    "from the ashes loti": 12, "parasite_loti": 0,
    # defence
    "steadfast": 8, "tenacity": 4, "unyielding_loti": 10, "zeal_loti": 8, "forsaken_loti": 6,
    "bezoar": 12, "retribution_loti": 8, "thorns_loti": 5, "triggerable_loti": 4,
    "wrath_loti": 6,
    # movement, vision, time of day, economy
    "skirmisher": 10, "teleport": 8, "penetrate_loti": 6, "ambush": 6, "concealment": 4,
    "nightstalk": 10, "lesser nightstalk loti": 6, "twilightstalk_loti": 4, "submerge": 4,
    "illumination": 6, "improved illumination loti": 8, "darkens_loti": 6, "darkens": 8,
    "illuminates:darkness": 0, "producer_loti": 6, "steals_loti": 4,
    # drawbacks
    "anathema_loti": -10, "antisocial": -6, "cancer_loti": -10, "frostbite_loti": -15,
    "cowardice_loti": -5, "tax collector loti": -4,
}
SET_BONUS_FACTOR = 0.5  # set bonuses only apply with the other item, so count half
ATTACK_KEYS = {"damage", "damage_plus", "melee_damage", "melee_damage_plus", "ranged_damage",
               "ranged_damage_plus", "attacks", "attacks_plus", "suck", "devastating_blow",
               "damage_type", "merge"}
MAGIC_KEYS = {"magic", "spell_suck"}
CAP = 60  # ADR 0002 review: items above this are toned down when ported
PROFILES = {  # bucket weights: (attack, magic, other)
    "fighter": (1.0, 0.0, 1.0),
    "mage": (0.25, 2.0, 1.0),
    "support": (0.0, 0.0, 1.0),
}


def bucket(k):
    return "attack" if k in ATTACK_KEYS else ("magic" if k in MAGIC_KEYS else "other")


def add(b, name, pts):
    b[name] = b.get(name, 0.0) + pts


def clean(s):
    return re.sub(r"\ufffd.*$", "", s or "").strip()


def num(v):
    try:
        return float(clean(str(v)))
    except ValueError:
        return None


def special_cost(table, node):
    sid = clean(node["attrs"].get("id", ""))
    for key in ("%s:%s" % (node["tag"], sid), sid):
        if key in table:
            return table[key], sid
    return table["_tag"].get(node["tag"], 8), sid


def score_keys(attrs, weapon):
    pts, parts = {}, []
    for k, v in attrs.items():
        if k in BOOKKEEPING_KEYS:
            continue
        rule = KEY_RULES.get(k)
        if not rule:
            continue
        cost = rule[1] if weapon else rule[2]
        if cost is None:
            cost = rule[2]
        val = num(v)
        if k in ("damage_type", "merge"):
            val = 1.0
        if val is None:
            continue
        add(pts, bucket(k), cost * val)
        parts.append("%s=%s" % (k, clean(str(v))))
    return pts, parts


def score_effect(eff):
    apply_to = clean(eff["attrs"].get("apply_to", ""))
    rule = EFFECT_COSTS.get(apply_to)
    parts, pts = [], {}
    if apply_to == "new_ability":
        seen = set()
        for ab in w.children(eff, "abilities"):
            for a in ab["children"]:
                c, aid = special_cost(ABILITY_COSTS, a)
                if (a["tag"], aid) in seen:
                    continue
                seen.add((a["tag"], aid))
                add(pts, "other", c)
                parts.append("ability:%s" % (aid or a["tag"]))
        return pts, parts
    if not rule:
        return {}, ["UNSCORED effect:%s" % apply_to]
    _, cost, per = rule
    if per == "increase":
        inc = clean(eff["attrs"].get("increase", "") or eff["attrs"].get("increase_total", "")
                    or eff["attrs"].get("add", ""))
        val = num(inc.rstrip("%")) if inc else None
        add(pts, "other", cost * (val if val is not None else 1))
        parts.append("%s %s" % (apply_to, inc))
    elif per == "attack":
        for k in ("increase_damage", "increase_attacks"):
            inc = clean(eff["attrs"].get(k, ""))
            val = num(inc.rstrip("%")) if inc else None
            if val is not None:
                pct = inc.endswith("%")
                add(pts, "attack", (0.5 if pct else (3.0 if k == "increase_damage" else 8.0)) * val)
                parts.append("attack %s %s" % (k, inc))
        for sp in w.children(eff, "set_specials"):
            for s in sp["children"]:
                c, sid = special_cost(SPECIAL_COSTS, s)
                add(pts, "attack", c)
                parts.append("special:%s" % (sid or s["tag"]))
    elif per == "resistance":
        for r in w.children(eff, "resistance"):
            for t, v in r["attrs"].items():
                val = num(v)
                if val is not None:
                    gain = (100 - val) if apply_to == "wc2_min_resistance" else -val
                    if apply_to == "resistance" and eff["attrs"].get("replace") not in ("yes", "true"):
                        gain = -val
                    add(pts, "other", cost * gain)
                    parts.append("%s %s=%s" % (apply_to, t, v))
    else:
        add(pts, "other", cost)
        parts.append(apply_to)
    return pts, parts


def audit_item(node, source):
    a = node["attrs"]
    sort = clean(a.get("sort", "artifact"))
    weapon = sort in WEAPON_SORTS
    pts, parts = score_keys(a, weapon)
    dead = [k for k in a if k in DEAD_KEYS]
    unknown = [k for k in a if k not in BOOKKEEPING_KEYS and k not in KEY_RULES and k not in DEAD_KEYS
               and source == "loti"]
    sets = []
    for c in node["children"]:
        if c["tag"] in ("effect", "on_equip"):
            # [on_equip] is WML run on equip; score the effects it hands the unit
            for e in ([c] if c["tag"] == "effect" else w.find_all(c, "effect")):
                p, ps = score_effect(e)
                for kb, v in p.items():
                    add(pts, kb, v)
                parts += ps
        elif c["tag"].startswith("specials"):
            seen = set()
            for s in c["children"]:
                cst, sid = special_cost(SPECIAL_COSTS, s)
                # One special is often several tags sharing an id (e.g. lawful: day and night parts)
                if (s["tag"], sid) in seen:
                    continue
                seen.add((s["tag"], sid))
                add(pts, "attack", cst)
                parts.append("special:%s%s" % (sid or s["tag"], "" if c["tag"] == "specials" else " (%s)" % c["tag"][9:]))
        elif c["tag"] == "latent":
            req = clean(c["attrs"].get("number_required", ""))
            sets.append(req)
            lp, _ = score_keys(c["attrs"], weapon)
            if clean(c["attrs"].get("apply_to", "")):  # a [latent] is also an [effect]
                for kb, v in score_effect(c)[0].items():
                    add(lp, kb, v)
            for k in ("increase_damage", "increase_attacks", "increase", "increase_total"):
                v = num(c["attrs"].get(k, ""))
                if v is not None:
                    add(lp, "other", 0.5 * v)
            for kb, v in lp.items():
                add(pts, kb, SET_BONUS_FACTOR * v)
            parts.append("set bonus (needs %s): %s" % (req, clean(c["attrs"].get("desc", ""))[:80]))
    scores = {name: sum(wt * pts.get(b, 0.0) for wt, b in zip(ws, ("attack", "magic", "other")))
              for name, ws in PROFILES.items()}
    profile = max(scores, key=lambda n: (scores[n], n == "fighter"))
    gems = {k: clean(a[k]) for k in GEM_KEYS if k in a and num(a[k])}
    drops = {k: clean(a[k]) for k in DROP_KEYS if k in a}
    return {
        "source": source,
        "id": clean(a.get("number", "")) if source == "loti" else clean(a.get("name", "")),
        "name": clean(a.get("name", "")),
        "sort": sort,
        "kind": "consumable" if sort in CONSUMABLE_SORTS else ("weapon" if weapon else "other"),
        "points": round(scores[profile], 1),
        "profile": profile,
        "over_cap": "yes" if scores[profile] > CAP else "",
        "effects": "; ".join(parts),
        "set_bonus_needs": ",".join(sets),
        "gem_recipe": ",".join("%s:%s" % kv for kv in gems.items()),
        "drop_weights": ",".join("%s:%s" % kv for kv in drops.items()),
        "dead_keys": ",".join(dead),
        "unknown_keys": ",".join(unknown),
        "not_available": clean(a.get("not_available", "")),
    }


def main():
    plain, outdir = sys.argv[1], sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    root = w.parse(plain)
    loader = [u for u in w.find_all(root, "unit_type") if u["attrs"].get("id") == "Item Data Loader LotI"][0]
    loti_items = w.children(w.children(loader, "advancement")[0], "object")
    artifacts = w.find_all(root, "artifact")
    rows = [audit_item(i, "loti") for i in loti_items] + [audit_item(a, "wc2") for a in artifacts]

    with open(os.path.join(outdir, "items.csv"), "w", newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        wr.writeheader()
        wr.writerows(rows)

    # Effect catalogue with counts
    key_count, eff_count, spec_count, abil_count = (collections.Counter() for _ in range(4))
    examples = collections.defaultdict(list)
    for src, items in (("loti", loti_items), ("wc2", artifacts)):
        for it in items:
            nm = clean(it["attrs"].get("name", ""))
            for k in it["attrs"]:
                if k not in BOOKKEEPING_KEYS:
                    key_count[k] += 1
                    examples[("key", k)].append(nm)
            for c in it["children"]:
                if c["tag"] == "effect":
                    ap = clean(c["attrs"].get("apply_to", ""))
                    eff_count[ap] += 1
                    examples[("eff", ap)].append(nm)
                    for ab in w.children(c, "abilities"):
                        for x in ab["children"]:
                            kid = (x["tag"], clean(x["attrs"].get("id", "")))
                            abil_count[kid] += 1
                            examples[("abil", kid)].append(nm)
                    for sp in w.children(c, "set_specials"):
                        for x in sp["children"]:
                            kid = (x["tag"], clean(x["attrs"].get("id", "")))
                            spec_count[kid] += 1
                            examples[("spec", kid)].append(nm)
                elif c["tag"].startswith("specials"):
                    for x in c["children"]:
                        kid = (x["tag"], clean(x["attrs"].get("id", "")))
                        spec_count[kid] += 1
                        examples[("spec", kid)].append(nm)

    def ex(key):
        names = examples[key]
        return ", ".join(sorted(set(names))[:3])

    L = ["# Effect catalogue", "",
         "Generated by `tools/item_audit.py` from the preprocessed add-on (NORMAL difficulty).",
         "Counts are items using the effect. Costs are first-pass points per unit of value.", "",
         "## LotI item keys (read only by LotI's stat builder)", "",
         "| Key | Items | Rule | Cost (weapon / other) | Examples |", "|---|---|---|---|---|"]
    for k, n in key_count.most_common():
        if k in KEY_RULES:
            r = KEY_RULES[k]
            L.append("| `%s` | %d | %s | %s / %s | %s |" % (k, n, r[0], r[1] if r[1] is not None else "-", r[2], ex(("key", k))))
        elif k in DEAD_KEYS:
            L.append("| `%s` | %d | **No effect: the stat builder never reads it (typo)** | 0 | %s |" % (k, n, ex(("key", k))))
        else:
            L.append("| `%s` | %d | Not an item stat (set-bonus / WC2 bookkeeping) | - | %s |" % (k, n, ex(("key", k))))
    L += ["", "## Effects (`[effect] apply_to=`)", "", "| apply_to | Uses | Rule | Cost | Examples |", "|---|---|---|---|---|"]
    for k, n in eff_count.most_common():
        r = EFFECT_COSTS.get(k, ("**Unscored**", 0, None))
        L.append("| `%s` | %d | %s | %s | %s |" % (k, n, r[0], r[1], ex(("eff", k))))
    L += ["", "## Weapon specials", "", "| Special (tag: id) | Uses | Cost | Examples |", "|---|---|---|---|"]
    for (t, i), n in spec_count.most_common():
        c, _ = special_cost(SPECIAL_COSTS, {"tag": t, "attrs": {"id": i}})
        L.append("| %s: %s | %d | %s | %s |" % (t, i or "-", n, c, ex(("spec", (t, i)))))
    L += ["", "## Abilities", "", "| Ability (tag: id) | Uses | Cost | Examples |", "|---|---|---|---|"]
    for (t, i), n in abil_count.most_common():
        c, _ = special_cost(ABILITY_COSTS, {"tag": t, "attrs": {"id": i}})
        L.append("| %s: %s | %d | %s | %s |" % (t, i or "-", n, c, ex(("abil", (t, i)))))
    with open(os.path.join(outdir, "effects.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(L) + "\n")

    by_kind = collections.Counter(r["kind"] for r in rows)
    print("items:", len(rows), dict(by_kind))
    print("unscored effects:", sum("UNSCORED" in r["effects"] for r in rows))
    print("items with dead keys:", [r["name"] for r in rows if r["dead_keys"]])
    print("unknown keys:", collections.Counter(k for r in rows for k in r["unknown_keys"].split(",") if k))


if __name__ == "__main__":
    main()
