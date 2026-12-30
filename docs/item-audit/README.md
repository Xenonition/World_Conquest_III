# Item points (ADR 0002)

Every item's point score, what it is made of, and what the first review of LotI's items found.
[points.csv](points.csv) has one row per item: points, and how many come from damage, staying
power, auras, everything else and set bonuses, plus the unit it suits best.

After changing an item's effects, or a number in the scorer (from the repo root):

```
python tools/item_score.py     # reads items and units out of the game, writes points.csv (15 s)
python tools/item_port.py      # puts the points into resources/data/wc3_items.cfg
```

## How items are scored (since 2026-12-29)

1 point is roughly +1% to the fighting value of a unit the item suits.

- The game writes out what players really get (`tests/dump_items.lua`): items with their macros
  expanded, units with their real resistances, what each book unlocks.
- **Fighting value** = damage dealt per turn × how long the unit lasts. Each turn it attacks once
  with its best weapon and is attacked once (65% melee, 35% ranged), by enemies with the average
  damage and damage types of the game's own units.
- Each item is put on all 170 units of level 2 and 3. The score is 100 × ln(value after / before),
  averaged over the best quarter of the units that can use it: a mage's item is scored on mages. A unit
  weaker than typical is measured against a typical one, so doubling a tiny attack isn't worth much.
- **Auras** use their real strength (−10% and −40% enemy damage used to cost the same) and count for
  1.3 allies or 1.5 enemies next to the unit. Leadership is averaged over allies of level 1 to 4.
- **Amounts count in full, use counts as average** (2026-12-30). Nothing is taken off for overkill or for
  healing a unit that is hardly hurt: getting the most out of an item is up to the player. How often an
  effect applies (neighbours, set-ups) is an average, so clever play beats the price.
- **Healing each turn** (healers, regeneration, the Mender's Ankh) is priced at 60% of its full amount
  (`HEAL_USED`), so an item pays off without wounded units next to it every turn. Heals +40 comes out near
  what players' saves show in use (40 healer turns: 1.75 allies next to a healer, missing 15 HP each).
  Life drain counts in full: it heals units that are fighting. The old limit of 25 HP per ally is gone.
- **Slow** also halves the target's attack on its own turn, if it lives that long (`OUTLIVES`, 65%).
  **Poison and incineration** count one full turn, 8 and 16 HP. **Chances to kill outright** count per hit.
- **Judgment calls**, because a fight simulation can't see them: moves (6 each), hiding, skirmisher,
  teleport, gold, XP, plague, one-time healing. They are tables at the top of the script, and so are
  the estimates for specials that need a set-up (backstab counts ×1.5, not ×2).
- **Books** count 40% of what their first three advancements give, on units at their last level: they
  do nothing before that and cost an advancement each. Set bonuses count 25%.
- **Potions** are scored like equipment: permanent and using no slot, but only one unit ever has them.
- `SCALE` keeps the median equipment item near 22.5 points, where the old scores had it, so the
  prices and drop targets in `lua/wc3/config.lua` keep their meaning.

The first scorer (`tools/item_audit.py`, in git before 2026-12-29) had a fixed cost per effect. It
ignored the strength of most auras, charged weapons half although they now reach every attack of their
range, overrated flat resistances, and left potions out.

Items above 60 points are never carried by enemies (`config.enemy_item_max_points`).

### Toned down when ported (first review; points from the first scorer)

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
