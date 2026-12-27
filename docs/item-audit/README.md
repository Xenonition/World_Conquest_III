# Item audit (ADR 0002)

Every LotI item and every WC2/WC3 artifact, with what each effect does and a first-pass
point score. Input for designing the WC3 item system: nothing here is decided yet.

- [items.csv](items.csv): one row per item (514): source, id, name, LotI slot (`sort`),
  points, parsed effects, set bonuses, gem recipe, drop weights, problems found.
- [effects.md](effects.md): every effect in use, how often, the rule LotI applies, and its
  point cost: 31 LotI item keys, 24 effect types, 70 weapon specials, 89 abilities.

Regenerate after changing costs (from the repo root):

```
wesnoth -p _main.cfg <outdir> --preprocess-defines=MULTIPLAYER,LOAD_WC2,NORMAL
python tools/item_audit.py <outdir>/_main.cfg.plain docs/item-audit
```

## Points

1 point is roughly +1% to a typical unit's fighting value. Costs are in
`tools/item_audit.py` (`KEY_RULES`, `EFFECT_COSTS`, `SPECIAL_COSTS`, `ABILITY_COSTS`), one
line each, so they can be tuned and everything re-scored. Rules of thumb used:

- A weapon-class item (sword, bow, ...) affects only that class of attack, about one attack,
  so its attack bonuses cost half the same bonus on any other item (all attacks).
- Set bonuses count at half value: they need the other item.
- Abilities and specials have a flat cost by kind (leadership 10, regenerates 15, poison 8,
  marksman 10...); LotI's own abilities default to 8 until each is read.
- Potions, gems and gold (34 items) are consumables and are not on this scale.

Medians (LotI, NORMAL difficulty): weapon-class items 31 points, other items 15.5,
WC2/WC3 artifacts 14. Highest: Dugi's Wrath 116, Dugi's Ward 75.5, Soul Render 71.5.

## Findings

1. **Slot unfairness, measured.** Median points by LotI slot: crossbow 44, bow 42.5,
   knife 38.5, axe 35, spear 35, mace 30, sword 27, staff 24, dagger 22, armour 20,
   boots 17, ring/amulet 16, helm/cloak 15, gauntlets 12. Weapon slots are worth about twice
   the others even at half cost, and which weapon slots a unit has decides how much it gets.
2. **Difficulty-scaled values misfire on WC3's extra difficulties.** 112 items have values
   written with the engine's `QUANTITY` macro, which only knows EASY, NORMAL and HARD. WC3's
   Peasant (`VERY_EASY`), Grand Marshal (`VERY_HARD`) and Nightmare (`NIGHTMARE`) define none of
   those, so the item keeps its fallback value: for 123 of the 152 affected values that is the
   HARD value, for 16 the EASY value, and 13 values are missing entirely. Every numeric one
   (123) makes the item weaker as difficulty rises (Deathbringer: damage 70 / 50 / 30), so
   Peasant players mostly get Hard-strength items. Checked by preprocessing with each define and comparing.
   **Decided:** the WC3 items use the NORMAL value on every difficulty (ADR 0002, 14).
3. **Typos that do nothing.** `resist_pierce` and `resist_blade` (Bringer of Fragility),
   `arcane_resit` (Redshirt Armour) and `fire_resistance` (Chaos) are never read by the stat
   builder. Two items use `apply_to=new animation` instead of `new_animation`.
4. **Same key, two meanings.** `attacks` is +X% strikes on a weapon item but +X strikes
   (flat) on any other item (`loti/lua/stats.lua`, PART IV). Players can't tell from the key.
5. **Hidden rules.** `defence` multiplies physical damage taken and counts half against
   impact; `dodge` multiplies chance to be hit; resistances are capped (physical 80%, fire
   and cold 90%, arcane 70%); "magic" attacks are picked by damage type or a hard-coded list
   of attack names. None of this is visible in game except in LotI's FAQ.
6. **Set bonuses:** 69 items have one (184 bonus entries), each needing one named other item.
7. **Gem recipes:** 50 items (the `armourword` / `weaponword` items) are crafted from gems;
   these go with the gems (ADR 0002).

## Not yet done

- Each LotI ability and special (most at the default 8 points) needs reading and its own
  cost and rule text.
- Scores are not checked against play: tune costs once William has looked at the extremes.
