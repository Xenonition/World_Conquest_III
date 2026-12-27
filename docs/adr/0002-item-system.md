# ADR 0002: WC3 item system

- **Status:** accepted (2026-12-27); enemy items and the item list follow the audit
- **Bead:** `workplan-wc3-loti-fork` (phases 3–4 of ADR 0001)

## Context

WC3 runs two item systems: WC2/WC3 artifacts (permanent `[object]`s, referenced by index from
saves) and LotI's equipment (about 470 items, 25+ slot types, shared storage, gems and
crafting, drops). Problems William wants solved:

1. **Unfair slots.** LotI derives a unit's slots from its attack names
   (`loti.util.list_equippable_sorts`, `loti/lua/main.lua`), plus hard-coded unit lists; some
   strong items are slot-specific, so some units get much more out of items than others.
2. **Effects lost.** LotI item effects disappear at scenario start on units that also have a
   WC2 item. Likely cause (unreproduced): WC2 artifact pickup and training call
   `unit:transform`, a native rebuild that drops LotI's custom stats, and LotI's
   `updated=yes` flag (never cleared) stops its stat builder re-running.
3. **Two systems, many rules.** One item system with simple rules plays better.
4. **Hidden rules.** LotI items have effects and interactions players only find out by trying
   them.
5. **Crafting built for a 200-scenario campaign.** Gems and recipes don't fit 5 maps.

LotI's stat builder (`wesnoth.update_stats`, `loti/lua/stats.lua`) is the root of 2 and part
of 4: it recreates every unit on placement, level-up and equip, and is the only thing that
understands LotI's own item keys (`defence`, `dodge`, `magic`, weapon-class bonuses,
penetration). LotI item data has no tier field: only drop weights in three drop groups, gem
costs (49 items), set bonuses (`[latent]`, 181), and difficulty-scaled values (`QUANTITY`,
125 uses).

## Decisions

1. **One item system, WC3's own** (ADR 0001). WC2/WC3 artifacts and LotI items are ported
   into it as data; items get stable string ids, not list positions.
2. **Engine-native effects, no stat builder.** An equipped item is an `[object]` with standard
   effects (plus WC3 weapon specials/abilities where needed), added with `add_modification`
   and removed with `remove_modifications`. LotI's stat builder is replaced; its non-item jobs
   (legacy assignment, the "geared" trait, AMLA gating, LotI's own effect types such as
   `bonus_attack`, `new_advancement`, `loyal`) move to dedicated hooks.
3. **Slots = unit level, capped at 4** (level 0 units have none). Any item goes in any slot.
4. **No swapping.** An equipped item stays on its unit. Equipping into a full unit replaces an
   item of the player's choice, and the replaced item is destroyed. Reason: building a strong
   unit should cost commitment, and items can't be cycled to whichever unit fights next.
5. **Death destroys the unit's items.**
6. **One inventory (stash) per player**, held in side variables. Players can transfer items
   between inventories at any time (synced through `wesnoth.sync.evaluate_single`).
7. **Deliveries go to the inventory:** invest, shop, caravans, bonus points. Ground items left
   at victory go to the inventory of the player who made the kill. This retires most artifact
   delivery in `placement.lua`, the item owner tracking and next-map delivery
   (`item_carryover.lua`), LotI's victory collection, and the `$enemy_sides` /
   `dropping_side` / AI item-pick workarounds.
8. **Effect types and generated text.** The audit catalogues every effect used by LotI items
   and WC2/WC3 artifacts and reduces them to a fixed list of effect types, each with one
   written rule. Items are defined only from effect types; descriptions are generated from
   them, so no item has an unwritten effect.
9. **Shown in two places:** the item card in the inventory dialog (generated description,
   the unit's stats before and after), and two new Wocopedia pages, *Items* and *Effects*,
   generated at runtime like its existing artifacts page
   (`lua/game_mechanics/wocopedia/help.lua`).
10. **Points, not tiers.** Each effect type has a point cost; an item's value is the sum, scored
    freely during the audit. Points drive:
    - drop tables and the shop (a lever on how fast players get stronger, per map);
    - the blacksmith: salvaging an item rerolls it into a random item worth the salvaged
      item's points minus X;
    - shop prices;
    - adaptive difficulty: a unit's item points feed the strength score used to scale the
      final boss and enemies (today's key-unit score in DESIGN.md, *Final boss*).
11. **No gems.** Gem drops and gem crafting are removed.
12. **Blacksmith** is an end-of-map shop upgrade, bought at most once, like Barracks,
    Reinforcements and Training Ground. It places a blacksmith hex; right-clicking it opens
    the salvage menu.
13. **Set bonuses stay**, shown on the item card.
14. **No difficulty-scaled item values.** Each item has one value on every difficulty: the
    NORMAL value where LotI used `QUANTITY` (the audit's numbers). Reason: values that change
    with difficulty confuse players, and LotI's only covered 3 of WC3's 6 difficulties.

15. **Every attack effect names its target:** all attacks, melee only, ranged only, by damage
    type (LotI's "magic", as an explicit filter), or one attuned attack.
    - Former LotI weapon items keep their range (`loti/lua/items.lua` melee/ranged class
      lists): a sword attunes to one melee attack the player picks, a bow to one ranged
      attack.
    - Keys get one meaning each: LotI `attacks` becomes `strikes_pct` on weapon items and
      flat `strikes` on others; fractional strikes need a written rounding rule.
    - An item the unit can't use (e.g. ranged-only on a unit with no ranged attack) can still
      be picked up; the equip dialog shows it as unusable for that unit instead of a pickup
      filter.
    - LotI's "magic" attacks (ranged fire/cold/arcane/lightning, plus a list of attack
      names) get only the `magic` bonus, never `damage` or an item's specials. In WC3 every
      effect states its target, so this becomes visible, not a hidden exception.

Decided at the audit review (2026-12-27), from `docs/item-audit/`:

16. **The audit's point costs are accepted** as the scale (anchors in the audit README).
    An item is scored for the unit it suits: the best of a fighter, mage and support profile.
17. **Cap at 60 points.** The nine items above it are toned down when ported, with the
    changes listed in the audit README. Reason: points drive the blacksmith reroll and
    adaptive difficulty, so outliers distort both.
18. **Every item is kept** for the first build; drop weights control what appears. Removing
    items is cheap later, and play shows which ones confuse players.
19. **Non-equipment items:**
    - the 49 gem-crafted *word* items (`weaponword`, `armourword`) become regular top-end
      items: drops and blacksmith results, no recipe;
    - books (`limited`, 24) stay one-use and permanent, and don't take a slot;
    - potions (21) stay as shop and drop consumables;
    - gems are removed (decision 11); gold piles become plain gold drops.

## Open

- **Enemies:** which enemies carry items and whether they drop them, designed after the
  core system and the audit.
- **X** for the blacksmith reroll, and the blacksmith's price.
- **Migration:** none planned (clean break at the release, ADR 0001).
