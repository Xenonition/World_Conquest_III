# Item audit (ADR 0002)

Every LotI item and every WC2/WC3 artifact, with what each effect does and a point score.
Reviewed 2026-12-27: costs accepted, cap 60, every item kept (ADR 0002, decisions 16-19).

- [items.csv](items.csv): one row per item (514): source, id, name, LotI slot (`sort`),
  points, the profile it was scored as, whether it is over the cap, parsed effects, set
  bonuses, gem recipe, drop weights, problems found.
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
- Every ability and special has its own cost, read from its description and priced against
  the anchors. Negative costs are drawbacks (cancer, frostbite, anathema...).
- **Scored for the unit it suits:** the best of three profiles. *Fighter*: everything
  counts except `magic`. *Mage*: `magic` counts double and the unit's other attack changes
  a quarter (magic attacks get no `damage` bonus in LotI). *Support*: changes to the unit's
  own attacks count nothing, for scout and aura items whose drawback is weaker attacks.
  401 items score best as fighter, 65 as mage, 14 as support.
- Potions, gems and gold (34 items) are consumables and are not on this scale.

Anchors (accepted at review):

| Effect | Points |
|---|---|
| +1 move | 6 |
| +10% damage, all attacks / one weapon item's attack | 10 / 5 |
| +1 strike, all attacks | 15 |
| 10% dodge | 12 |
| +10% resistance to one type | 2 |
| +10 max HP | 6 |
| Regenerates / leadership / marksman | 15 / 10 / 10 |
| Poison, slow | 8 |

Medians (NORMAL difficulty): LotI weapon-class items 33, other LotI items 18, WC2/WC3
artifacts 12, all equipment 22.5.

### Over the cap (60): changes to make when porting

| Item | Points | Change | After |
|---|---|---|---|
| Dugi's Wrath | 127 | Remove berserk, the three auras (radiating insanity, warlord's rule, wrath), defence 15 and dodge 10 | 55 |
| Lilith's Old Precious | 73.4 | Remove dark aura | 58.4 |
| Hatred | 67.2 | +7 damage per strike → +5 | 55.2 |
| Overkill | 66 | +6 damage per strike → +4 | 60 |
| Brightslash | 65.5 | Remove heals +8 (keeps cures and regenerates 16) | 53.5 |
| Dugi's Ward | 64 | damage +15% → +10% | 59 |
| Lilith's Other Old Precious | 62 | damage +40% → +30% | 57 |
| Gloombringer | 62 | damage +50% → +40% | 57 |
| Dagger of Sicarii | 60.5 | damage +20% → +15% | 58 |

### Weakest

Five items score 0 or less even on their best profile (Jester's Bells was the sixth at −14; 0.28.0
dropped its −20% resistances and added skirmisher, now 10 + 10 = 20): The Unraveller −7, The Touch of God −6 (two
copies), Jawbreaker 0, the Humongously Enormous Megaspear 0. They stay (decision 18) and get
low drop weights.

## Findings

1. **Slot unfairness, measured.** Median points by LotI slot: crossbow 44, bow 40,
   knife 38.5, staff 35.5, axe 33, spear 31, mace 31, sword 25, dagger 23, amulet 23.5,
   armour 20, boots 19, helm 18, cloak 17.5, gauntlets 15, ring 14. Weapon slots are worth about twice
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
7. **Gem recipes:** 50 items (the `armourword` / `weaponword` items) are crafted from gems.
   **Decided:** they become regular drops with no recipe (ADR 0002, 19).
8. **Magic attacks are their own pool.** A "magic" attack (ranged fire/cold/arcane/
   lightning, or a name on LotI's list) gets only `magic` bonuses: no `damage`, no
   `damage_plus`, and no specials from items (`loti/lua/stats.lua`, PART V). So `damage`
   items do nothing for a mage's main attack, and Ascent (−75% damage, +45% magic) is a
   mage item, not a drawback.
9. **Duplicate names:** 17 names appear twice with different numbers (The Touch of God,
   Despicable Heroism, the Exterminator's set, Godsmasher, Stormforce...); usually one copy
   has no drop weight and the other is a later variant. Proposed: the port merges each pair
   into one item.

## Not yet done

- Scores are not checked against play: costs are tuned after play-testing.
