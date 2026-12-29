"""Port LotI's items into WC3's item catalogue (ADR 0002, phase 4).

    python tools/item_port.py

Reads loti/utils/item_list.cfg (the source, so macros and translatable strings survive) and
docs/item-audit/points.csv (points by item id, from tools/item_score.py), writes resources/data/wc3_items.cfg. Deterministic: the
same input gives the same file, so diffs show real changes.

Translation rules (ADR 0002 decisions 8, 14, 15, 17, 19):
- NORMAL difficulty values: {QUANTITY key easy normal hard} -> key=normal; `#ifdef EASY`
  blocks dropped, `#ifndef HARD` blocks kept.
- Weapon items (LotI sort sword, bow, ...) attune to one attack the player picks: melee
  sorts to a melee attack, ranged sorts to a ranged one, crafted weapon words to any. Their
  attack keys apply to that attack (wc3_target=attuned).
- Other items' attack keys apply to all non-magic attacks (wc3_target=nonmagic, or
  nonmagic_melee / nonmagic_ranged); `magic` and `spell_suck` to magic attacks
  (wc3_target=magic). lua/wc3/items.lua turns wc3_target into the engine's attack filter.
- `attacks` is +X% strikes on a weapon item, +X strikes on others (the LotI meaning, made
  explicit). `defence` -> wc3_armour, `dodge` -> wc3_dodge, `*_resist` and plain
  `apply_to=resistance` -> wc3_resistance, `*_penetrate` -> wc3_penetrate, `vision` -> vision,
  `suck` / `spell_suck` / `devastating_blow` -> the LotI dummy specials LotI's events read.
- [latent] set bonuses -> [set_bonus] needs=<item ids> with the same rules.
- [effect]s, [specials] bodies and [on_equip] are copied as written (macros kept).
- Books (`limited`) and potions are one-use (kind=book); gems and gold piles are dropped.
- Typo keys that LotI never read (resist_blade, ...) are dropped; `new animation` is fixed.
- drop_weight: LotI's largest drop weight; crafted word items get 1. Items with 0 (LotI's
  scripted rewards) are never offered by the shop, drops or the blacksmith.
- Duplicate names are merged into one item (the copy with drop weights wins).
- The nine items toned down at the first review get the changes listed in docs/item-audit/README.md.
"""
import csv
import os
import re
import sys
import unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "loti", "utils", "item_list.cfg")
POINTS = os.path.join(ROOT, "docs", "item-audit", "points.csv")
OUT = os.path.join(ROOT, "resources", "data", "wc3_items.cfg")
ARTIFACTS = os.path.join(ROOT, "resources", "data", "artifacts.cfg")
# WC2 pickup animations: nothing to animate once items go to the stash
ARTIFACT_SKIP_MACROS = ("WCT_ANIMATION", "WCT_ANIMATION_RING")

MELEE = {"sword", "axe", "dagger", "spear", "mace", "staff", "polearm", "exotic", "claws", "essence"}
RANGED = {"bow", "xbow", "knife", "sling", "thunderstick"}
BOOK_SORTS = {"limited", "potion"}
SKIP_SORTS = {"gem", "gold"}
DTYPES = ["blade", "pierce", "impact", "fire", "cold", "arcane"]
DEAD_KEYS = {"resist_pierce", "resist_blade", "arcane_resit", "fire_resistance"}
DROP_KEYS = ["drop", "expanded_drop", "gladiators_drop"]
GEM_KEYS = {"obsidians", "topazes", "opals", "pearls", "diamonds", "rubies", "emeralds",
            "amethysts", "sapphires", "black_pearls"}
IGNORED = GEM_KEYS | {"number", "sort", "image", "name", "flavour", "description_override",
                      "rare_drop", "inferno_drop", "gem", "gem_expanded", "high_gem",
                      "gold_quantity", "armour", "sound", "sound_male", "sound_female",
                      "description", "info", "not_available", "delayed_variable_substitution"} | set(DROP_KEYS)

# Items toned down when ported (docs/item-audit/README.md): LotI number -> changes
OVERRIDES = {
    600: {"drop_macros": ["WEAPON_SPECIAL_BERSERK", "ABILITY_BERSERK_LEADERSHIP_LOTI",
                           "ABILITY_CHARGE_LEADERSHIP_LOTI", "ABILITY_WRATH_LOTI"],
           "drop_keys": ["defence", "dodge"]},
    811: {"drop_macros": ["ABILITY_TOXIC_AURA_LOTI"]},
    557: {"set": {"damage_plus": "5"}},
    376: {"set": {"damage_plus": "4"}},
    182: {"replace_macros": {"ABILITY_CURES": "ABILITY_UNPOISON"}},
    560: {"set": {"damage": "10"}},
    611: {"set": {"damage": "30"}},
    583: {"set": {"damage": "40"}},
    52: {"set": {"damage": "15"}},
}

LOTI_KEYS = {"damage", "damage_plus", "melee_damage", "ranged_damage", "melee_damage_plus",
             "ranged_damage_plus", "attacks", "attacks_plus", "magic", "suck", "spell_suck",
             "devastating_blow", "damage_type", "merge", "icon", "defence", "dodge", "vision"}
LOTI_KEYS |= {t + "_resist" for t in DTYPES} | {t + "_penetrate" for t in DTYPES}

TAG = re.compile(r"^\[(/)?([A-Za-z0-9_ ]+)\]")
KEY = re.compile(r"^([A-Za-z0-9_]+)\s*=\s*(.*)$", re.S)


# --------------------------------------------------------------------------------------------
# Source parser: nodes keep their attributes in order, macro lines, children, and the
# resolved source lines (for copying a block as written).
# --------------------------------------------------------------------------------------------

def strip_comment(s):
    # a '#' outside quotes starts a comment
    out, q = [], False
    for ch in s:
        if ch == '"':
            q = not q
        if ch == "#" and not q:
            break
        out.append(ch)
    return "".join(out).rstrip()


def clean(v):
    v = v.strip()
    if v.startswith("_"):
        v = v[1:].strip()
    if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
        v = v[1:-1]
    return v.replace('""', '"')


def resolve_lines(text):
    """Applies the NORMAL-difficulty #ifdef choices; returns the lines kept."""
    out, stack = [], []
    for line in text.split("\n"):
        s = line.strip()
        if s.startswith("#ifdef ") or s.startswith("#ifndef "):
            word, sym = s.split()[0], s.split()[1]
            if sym not in ("EASY", "HARD", "NORMAL"):
                sys.exit("unexpected preprocessor symbol: " + s)
            on = (sym == "NORMAL") if word == "#ifdef" else (sym != "NORMAL")
            stack.append(on)
            continue
        if s.startswith("#else"):
            stack[-1] = not stack[-1]
            continue
        if s.startswith("#endif"):
            stack.pop()
            continue
        if all(stack):
            out.append(line)
    return out


def new_node(tag):
    return {"tag": tag, "entries": [], "lines": []}


def parse(lines):
    root = new_node("root")
    stack = [root]
    i = 0
    while i < len(lines):
        line = lines[i]
        s = line.strip()
        # multi-line quoted value
        if KEY.match(s) and s.count('"') % 2 == 1:
            j = i
            while True:
                j += 1
                line += "\n" + lines[j]
                if lines[j].count('"') % 2 == 1:
                    break
            s = line.strip()
            i = j
        for n in stack[1:]:
            n["lines"].append(line)
        i += 1
        body = strip_comment(s) if not (KEY.match(s) and '"' in s) else s
        if not body or body.startswith("#"):
            continue
        m = TAG.match(body)
        if m:
            if m.group(1):
                closed = stack.pop()
                if closed["tag"] != m.group(2):
                    sys.exit("mismatched [/%s] for [%s]" % (m.group(2), closed["tag"]))
            else:
                n = new_node(m.group(2))
                n["lines"].append(line)
                stack[-1]["entries"].append(("node", n))
                stack.append(n)
            continue
        if body.startswith("{"):
            q = re.match(r"^\{QUANTITY\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s*\}$", body)
            if q:
                stack[-1]["entries"].append(("attr", q.group(1), q.group(3)))
                # the copied lines get the NORMAL value too
                for n in stack[1:]:
                    n["lines"][-1] = re.sub(r"\{QUANTITY.*\}", "%s=%s" % (q.group(1), q.group(3)), n["lines"][-1])
            else:
                stack[-1]["entries"].append(("macro", body))
            continue
        k = KEY.match(body)
        if k:
            v = k.group(2)
            if not v.startswith(("_", '"')):
                v = strip_comment(v)
            stack[-1]["entries"].append(("attr", k.group(1), v.strip()))
            continue
        sys.exit("can't parse line: " + s)
    return root


def attrs(node):
    """Last value wins, like WML."""
    d = {}
    for e in node["entries"]:
        if e[0] == "attr":
            d[e[1]] = e[2]
    return d


def children(node, tag=None):
    return [e[1] for e in node["entries"] if e[0] == "node" and (tag is None or e[1]["tag"] == tag)]


# --------------------------------------------------------------------------------------------
# Writer
# --------------------------------------------------------------------------------------------

def tstr(raw):
    """A translatable value as written in the source, or a plain one quoted."""
    raw = raw.strip()
    if raw.startswith("_"):
        return "_ " + raw[1:].strip()
    if raw.startswith('"'):
        return raw
    return '"%s"' % raw


def reindent(block_lines, depth):
    """Copies source lines, re-indented to `depth` tabs."""
    strip = None
    out = []
    for ln in block_lines:
        if not ln.strip():
            continue
        lead = len(ln) - len(ln.lstrip("\t "))
        if strip is None:
            strip = lead
        out.append("\t" * depth + ln[min(lead, strip):] if lead >= strip else "\t" * depth + ln.lstrip())
    return out


class Effects:
    """Collects the WC3 [effect]s of one item or set bonus, as text lines."""

    def __init__(self, depth):
        self.depth = depth
        self.lines = []
        self.count = 0

    def add(self, keys, body=None):
        d = "\t" * self.depth
        self.lines.append(d + "[effect]")
        for k, v in keys:
            self.lines.append(d + "\t%s=%s" % (k, v))
        for b in body or []:
            self.lines.append(b)
        self.lines.append(d + "[/effect]")
        self.count += 1

    def attack(self, target, keys, body=None):
        self.add([("apply_to", "attack"), ("wc3_target", target)] + keys, body)

    def specials(self, target, special_lines):
        d = "\t" * (self.depth + 1)
        body = [d + "[set_specials]", d + "\tmode=append"] + special_lines + [d + "[/set_specials]"]
        self.attack(target, [], body)

    def dummy(self, target, sid, value, name, desc):
        d = "\t" * (self.depth + 2)
        self.specials(target, [d + "[dummy]", d + "\tid=" + sid, d + "\t%s=%s" % (sid if sid != "spell_suck" else "suck", value),
                               d + '\tname= _ "%s"' % name, d + '\tdescription= _ "%s"' % desc, d + "[/dummy]"])

    def raw(self, node):
        self.lines += reindent(node["lines"], self.depth)
        self.count += 1


def num(v):
    try:
        return float(clean(v))
    except ValueError:
        return None


def fmt(x):
    return str(int(x)) if float(x).is_integer() else str(x)


def translate(node, weapon, eff, item_name, ids_by_number, ov):
    """Turns one LotI [object] or [latent] into WC3 effects, in source order."""
    tgt = "attuned" if weapon else "nonmagic"
    resist = {}
    resist_at = None
    a = attrs(node)
    drop_keys = set(ov.get("drop_keys", []))
    handled = set()

    def flush_resist():
        if resist:
            d = "\t" * (eff.depth + 1)
            body = [d + "[resistance]"] + [d + "\t%s=%s" % (t, fmt(resist[t])) for t in DTYPES if t in resist] + [d + "[/resistance]"]
            eff.add([("apply_to", "wc3_resistance")], body)
            resist.clear()

    for e in node["entries"]:
        if e[0] == "attr":
            k = e[1]
            if k in handled or k in drop_keys:
                continue
            if node["tag"] == "latent" and (k not in LOTI_KEYS or clean(a.get("apply_to", ""))):
                # a latent with apply_to is an [effect]: its damage=/number= are that effect's
                # (e.g. a set bonus's new_attack damage=11), written out below, not LotI stats
                continue
            handled.add(k)
            v = ov.get("set", {}).get(k, clean(a[k]))  # last value wins
            x = num(v)
            if k in IGNORED or k in DEAD_KEYS or k in ("desc", "number_required", "required", "needed", "apply_to"):
                continue
            if k.endswith("_resist") and k[:-7] in DTYPES:
                resist[k[:-7]] = resist.get(k[:-7], 0) + x
                continue
            if k.endswith("_penetrate") and k[:-10] in DTYPES:
                eff.add([("apply_to", "wc3_penetrate"), ("type", k[:-10]), ("value", fmt(x))])
            elif k == "damage":
                eff.attack(tgt, [("increase_damage", fmt(x) + "%")])
            elif k == "damage_plus":
                eff.attack(tgt, [("increase_damage", fmt(x))])
            elif k in ("melee_damage", "ranged_damage"):
                eff.attack("nonmagic_" + k[:-7], [("increase_damage", fmt(x) + "%")])
            elif k in ("melee_damage_plus", "ranged_damage_plus"):
                eff.attack("nonmagic_" + k[:-12], [("increase_damage", fmt(x))])
            elif k == "attacks":
                eff.attack(tgt, [("increase_attacks", fmt(x) + "%" if weapon else fmt(x))])
            elif k == "attacks_plus":
                eff.attack(tgt, [("increase_attacks", fmt(x))])
            elif k == "magic":
                eff.attack("magic", [("increase_damage", fmt(x) + "%")])
            elif k == "suck":
                eff.dummy(tgt, "suck", fmt(x), "suck",
                          "Heals this unit %s HP on each hit with blade, pierce, impact or arcane damage." % fmt(x))
            elif k == "spell_suck":
                # "spell suck", not "suck": the two differ (magic vs non-magic attacks)
                eff.dummy("magic", "spell_suck", fmt(x), "spell suck",
                          "Heals this unit %s HP on each hit with a magic attack." % fmt(x))
            elif k == "devastating_blow":
                eff.dummy(tgt, "devastating_blow", fmt(x), "devastating blow",
                          "%s%% chance on each hit that the target loses 20%% of its HP. It can't kill." % fmt(x))
            elif k == "damage_type":
                eff.attack(tgt, [("set_type", v)])
            elif k == "merge":
                if v in ("yes", "true"):
                    eff.add([("apply_to", "wc3_merge"), ("wc3_target", tgt)])
            elif k == "icon":
                if weapon:
                    eff.attack(tgt, [("set_icon", v)])
            elif k == "defence":
                eff.add([("apply_to", "wc3_armour"), ("value", fmt(x))])
            elif k == "dodge":
                eff.add([("apply_to", "wc3_dodge"), ("value", fmt(x))])
            elif k == "vision":
                eff.add([("apply_to", "vision"), ("increase", fmt(x))])
            else:
                sys.exit("%s: unhandled key %s" % (item_name, k))
        elif e[0] == "node":
            c = e[1]
            if node["tag"] == "latent":
                continue  # the latent's own children belong to its effect part, below
            if c["tag"] == "effect":
                ap = clean(attrs(c).get("apply_to", ""))
                if ap == "resistance" and clean(attrs(c).get("replace", "false")) in ("false", "no"):
                    r = children(c, "resistance")
                    if len(r) == 1 and all(x[0] == "attr" for x in r[0]["entries"]):
                        for t, v in attrs(r[0]).items():
                            resist[t] = resist.get(t, 0) - num(v)
                        continue
                if ap == "new animation":
                    c["lines"] = [ln.replace("new animation", "new_animation") for ln in c["lines"]]
                eff.raw(c)
            elif c["tag"] in ("specials", "specials_melee", "specials_ranged"):
                t = tgt if c["tag"] == "specials" else "nonmagic_" + c["tag"][9:]
                body = reindent(c["lines"][1:-1], eff.depth + 2)
                if body:
                    eff.specials(t, body)
            elif c["tag"] in ("latent", "on_equip"):
                pass  # handled by the caller
            else:
                sys.exit("%s: unhandled child [%s]" % (item_name, c["tag"]))
    flush_resist()
    # a [latent] is itself an [effect]
    if node["tag"] == "latent" and clean(a.get("apply_to", "")):
        ap = clean(a["apply_to"])
        if ap == "resistance" and len(children(node, "resistance")) == 1:
            r = attrs(children(node, "resistance")[0])
            fake = new_node("x")
            fake["entries"] = [("attr", t + "_resist", fmt(-num(v))) for t, v in r.items()]
            translate(fake, weapon, eff, item_name, ids_by_number, {})
        else:
            d = "\t" * (eff.depth + 1)
            body = []
            for k, v in a.items():
                if k not in ("desc", "number_required", "required", "needed"):
                    body.append(d + "%s=%s" % (k, v))
            for c in children(node):
                body += reindent(c["lines"], eff.depth + 1)
            if ap == "improve_bonus_attack":
                body = [b for b in body if not b.strip().startswith("required=")]
            eff.lines += ["\t" * eff.depth + "[effect]"] + body + ["\t" * eff.depth + "[/effect]"]
            eff.count += 1


def apply_overrides(node, ov):
    if not ov:
        return
    drop = set(ov.get("drop_macros", []))
    rep = ov.get("replace_macros", {})

    def walk(n):
        new = []
        for e in n["entries"]:
            if e[0] == "macro":
                name = e[1].strip("{}").split()[0]
                if name in drop:
                    continue
                if name in rep:
                    e = ("macro", e[1].replace(name, rep[name]))
            elif e[0] == "node":
                walk(e[1])
            new.append(e)
        n["entries"] = new
        lines = []
        for ln in n["lines"]:
            m = re.match(r"^\s*\{([A-Z_0-9:]+)", ln)
            if m and m.group(1) in drop:
                continue
            if m and m.group(1) in rep:
                ln = ln.replace(m.group(1), rep[m.group(1)])
            lines.append(ln)
        n["lines"] = lines
    walk(node)
    # drop effects whose [abilities] / [specials] became empty
    keep = []
    for e in node["entries"]:
        if e[0] == "node" and e[1]["tag"] in ("effect", "specials"):
            inner = [x for x in e[1]["lines"][1:-1] if x.strip() and not re.match(r"^\s*(\[/?abilities\]|apply_to=new_ability)\s*$", x)]
            if not inner:
                continue
        keep.append(e)
    node["entries"] = keep


def slug(name):
    s = re.sub("['\u2019]", "", name)  # "Farmer's" -> farmers
    s = unicodedata.normalize("NFKD", s).encode("ascii", "ignore").decode()
    s = re.sub(r"[^a-z0-9]+", "_", s.lower()).strip("_")
    return "_".join(s.split("_")[:6])  # one joke name is 30 words long


def read_points():
    """Points by item id. A new item has 0 until tools/item_score.py has seen it in the game."""
    with open(POINTS, encoding="utf-8") as f:
        return {r["id"]: float(r["points"]) for r in csv.DictReader(f)}


def main():
    with open(SRC, encoding="utf-8") as f:
        text = f.read()
    body = text.split("#define ITEM_LIST", 1)[1].split("#enddef", 1)[0]
    root = parse(resolve_lines(body))
    objs = children(root, "object")

    points = read_points()

    # pick one object per name (decision: merge duplicates)
    by_name = {}
    for o in objs:
        a = attrs(o)
        sort = clean(a.get("sort", ""))
        if sort in SKIP_SORTS:
            continue
        nm = clean(a["name"])
        weight = sum(num(a[k]) or 0 for k in DROP_KEYS if k in a)
        by_name.setdefault(nm, []).append((weight, -int(clean(a["number"])), o))
    chosen, ids_by_number, used = [], {}, {}
    for nm, copies in by_name.items():
        copies.sort(key=lambda c: (c[0], c[1]), reverse=True)
        o = copies[0][2]
        iid = slug(nm)
        if iid in used:
            sys.exit("id collision: %s (%s / %s)" % (iid, nm, used[iid]))
        used[iid] = nm
        for c in copies:
            ids_by_number[int(clean(attrs(c[2])["number"]))] = iid
        chosen.append((iid, o, [int(clean(attrs(c[2])["number"])) for c in copies]))
    chosen.sort(key=lambda c: int(clean(attrs(c[1])["number"])))

    out = ["#textdomain wesnoth-loti-era", "",
           "# GENERATED by tools/item_port.py from loti/utils/item_list.cfg: don't edit by hand.",
           "# WC3 item catalogue (ADR 0002). One [item] per item, read by lua/wc3/items.lua from the",
           "# wc3_item_data resource. Equipping puts the item's [effect]s on the unit inside one",
           "# [object], so the engine itself keeps them applied (decision 20).",
           "#",
           "# Keys: id (never reused or renamed: saves refer to it), name, image, points (hidden),",
           "# kind (weapon / gear / book), attune (weapons: melee / ranged / any), loti_number,",
           "# loti_sort, drop_weight, flavour. wc3_target on an attack effect: attuned (every",
           "# non-magic attack of the weapon's range), nonmagic, nonmagic_melee, nonmagic_ranged or magic.",
           "", "#define WC3_ITEM_DEFINITIONS"]
    stats = {"items": 0, "sets": 0, "books": 0, "weapons": 0}
    for iid, o, numbers in chosen:
        a = attrs(o)
        number = int(clean(a["number"]))
        sort = clean(a.get("sort", ""))
        ov = OVERRIDES.get(number, {})
        apply_overrides(o, ov)
        weapon = sort in MELEE or sort in RANGED or sort == "weaponword"
        kind = "book" if sort in BOOK_SORTS else ("weapon" if weapon else "gear")
        weight = max([num(a[k]) or 0 for k in DROP_KEYS if k in a] or [0])
        if sort in ("weaponword", "armourword") and weight == 0:
            weight = 1  # crafted in LotI; regular finds in WC3 (decision 19)
        lines = ["\t[item]", "\t\tid=" + iid, "\t\tname=" + tstr(a["name"]),
                 "\t\timage=" + clean(a.get("image", "items/bones.png")),
                 "\t\tpoints=" + fmt(points.get(iid, 0)), "\t\tkind=" + kind]
        if weapon:
            lines.append("\t\tattune=" + ("melee" if sort in MELEE else "ranged" if sort in RANGED else "any"))
        lines += ["\t\tloti_number=" + ",".join(str(n) for n in numbers), "\t\tloti_sort=" + sort,
                  "\t\tdrop_weight=" + fmt(weight)]
        if "flavour" in a:
            lines.append("\t\tflavour=" + tstr(a["flavour"]))
        eff = Effects(2)
        translate(o, weapon, eff, iid, ids_by_number, ov)
        lines += eff.lines
        for c in children(o, "on_equip"):
            lines += reindent(c["lines"], 2)
            # WML can't be put in words: keep LotI's own text, shown when the effects say nothing
            if "description_override" in a:
                lines.insert(lines.index("\t\tdrop_weight=" + fmt(weight)) + 1, "\t\ton_equip_text=" + tstr(a["description_override"]))
        for lat in children(o, "latent"):
            la = attrs(lat)
            req = clean(la.get("required", la.get("number_required", "")))
            needs = []
            for t in re.findall(r"\d+", req):
                if int(t) in ids_by_number:
                    needs.append(ids_by_number[int(t)])
            if not needs:
                continue  # needs only removed items (gems)
            se = Effects(3)
            translate(lat, weapon, se, iid, ids_by_number, {})
            lines += ["\t\t[set_bonus]", "\t\t\tneeds=" + ",".join(needs),
                      "\t\t\tneeded=" + clean(la.get("needed", "1"))] + se.lines + ["\t\t[/set_bonus]"]
            stats["sets"] += 1
        lines.append("\t[/item]")
        out += lines
        stats["items"] += 1
        stats["books"] += kind == "book"
        stats["weapons"] += kind == "weapon"
    out.append("#enddef")
    out += port_artifacts(used, stats)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(out) + "\n")
    ids = set(re.findall(r"^\t\tid=(\S+)$", "\n".join(out), re.M))
    for iid in sorted(ids - set(points)):
        print("no score yet (0 points): %s. Run tools/item_score.py, then this again" % iid)
    print("wrote", os.path.relpath(OUT, ROOT), stats, "from", len(objs), "LotI objects")


# the special id each WEAPON_SPECIAL_* macro defines (data/core/macros/weapon_specials.cfg,
# resources/data/specials.cfg)
# WC2 artifacts that are potions, books or food: one use, no slot (kind=book), like LotI's
CONSUMABLE_ARTIFACTS = {"forbidden_grimoire", "tome_of_secrets", "trolls_blood_potion", "holy_water", "melange"}

SPECIAL_MACRO_IDS = {"BACKSTAB": "backstab", "DRAIN": "drains", "CHARGE": "charge", "MARKSMAN": "marksman",
                     "PLAGUE": "plague", "FIRSTSTRIKE": "firststrike", "POISON": "poison", "SLOW": "slow",
                     "MAGICAL": "magical", "SWARM": "swarm", "ABSORB": "absorb", "DEFLECT": "deflect"}


def drop_readded_specials(lines):
    """WC2 artifacts remove a special and then append it again (remove_specials=backstab plus
    {WEAPON_SPECIAL_BACKSTAB}) so an attack never has it twice. wc3_tidy_specials does that for
    every unit now, so ids the same effect adds back are dropped; real removals (marksman for
    magical, deflect for parry, drains for the Bloodprice drain) stay."""
    text = "\n".join(lines)
    readded = set(re.findall(r"^\s*id\s*=\s*(\w+)", text, re.M))
    for macro in re.findall(r"\{WEAPON_SPECIAL_(\w+)", text):
        if macro in SPECIAL_MACRO_IDS:
            readded.add(SPECIAL_MACRO_IDS[macro])
    out = []
    for line in lines:
        m = re.match(r"^(\s*)remove_specials\s*=\s*(\S+)\s*$", line)
        if m:
            kept = [i for i in m.group(2).split(",") if i not in readded]
            if not kept:
                continue
            line = m.group(1) + "remove_specials=" + ",".join(kept)
        out.append(line)
    return out


def port_artifacts(used, stats):
    """WC2/WC3 artifacts (resources/data/artifacts.cfg) as WC3 items: their effects as written,
    wc2_artifact=<index in that list> so WC2 code that hands out artifacts can hand out the item
    instead, and an [effect] apply_to=loyal (WC2's "holding an item makes a unit loyal", a plain
    effect of these items, listed on their card). Artifacts players can't get (retired, enemy-only) are left out."""
    with open(ARTIFACTS, encoding="utf-8") as f:
        text = f.read()
    body = text.split("#define WORLD_CONQUEST_TEK_ARTIFACT_DEFINITIONS", 1)[1].split("#enddef", 1)[0]
    arts = children(parse(resolve_lines(body)), "artifact")
    points = read_points()
    out = ["", "#textdomain wesnoth-wc", "",
           "# WC2/WC3 artifacts, from resources/data/artifacts.cfg (same generator).",
           "#define WC3_ARTIFACT_ITEM_DEFINITIONS"]
    for index, art in enumerate(arts, 1):
        a = attrs(art)
        na = set(clean(a.get("not_available", "")).split(","))
        if "player" in na or "retired" in na:
            continue
        nm = clean(a["name"])
        iid = slug(nm)
        if iid in used:
            sys.exit("artifact id collides with a LotI item: " + iid)
        used[iid] = nm
        lines = ["\t[item]", "\t\tid=" + iid, "\t\tname=" + tstr(a["name"]), "\t\timage=" + clean(a["icon"]),
                 "\t\tpoints=" + fmt(points.get(iid, 0)), "\t\tkind=" + ("book" if iid in CONSUMABLE_ARTIFACTS else "gear"),
                 "\t\twc2_artifact=%d" % index,
                 "\t\tloti_sort=artifact", "\t\tdrop_weight=1"]
        if "info" in a:
            lines.append("\t\tflavour=" + tstr(a["info"]))
        for e in art["entries"]:
            if e[0] == "node" and e[1]["tag"] in ("effect", "filter"):
                lines += drop_readded_specials(reindent(e[1]["lines"], 2))
            elif e[0] == "macro" and e[1].strip("{}").split()[0] not in ARTIFACT_SKIP_MACROS:
                lines.append("\t\t" + e[1])
            elif e[0] == "node":
                sys.exit("%s: unhandled child [%s]" % (iid, e[1]["tag"]))
        # WC2's "holding an item makes a unit loyal", now a plain effect of these items: the card
        # lists it like any other (0.23; was a wc2_loyal flag the code added it from)
        lines += ["\t\t[effect]", "\t\t    apply_to=loyal", "\t\t[/effect]"]
        lines.append("\t[/item]")
        out += lines
        stats["artifacts"] = stats.get("artifacts", 0) + 1
    out.append("#enddef")
    return out


if __name__ == "__main__":
    main()
