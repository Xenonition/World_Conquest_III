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
    *Updated 2026-12-29:* items are now scored by simulation (`tools/item_score.py`, audit README)
    instead of the fixed costs of 16. The nine items keep their changes; items the new scorer puts
    above 60 (the highest is 79) keep their effects, cost more, and are never carried by enemies.
18. **Every item is kept** for the first build; drop weights control what appears. Removing
    items is cheap later, and play shows which ones confuse players.
19. **Non-equipment items:**
    - the 49 gem-crafted *word* items (`weaponword`, `armourword`) become regular top-end
      items: drops and blacksmith results, no recipe;
    - books (`limited`, 24) stay one-use and permanent, and don't take a slot;
    - potions (21) stay as shop and drop consumables;
    - gems are removed (decision 11); gold piles become plain gold drops.

20. **No stat builder: the engine is the only one that builds units.** (2026-12-27.) LotI's
    builder computes stats outside the unit's modifications, so any engine rebuild (level-up,
    `unit:transform`, `remove_modifications`) wipes them until it runs again: the likely cause
    of problem 2. Splitting it into several smaller builders keeps that flaw. Instead:
    - item effects are plain `[effect]`s in the item's `[object]`, which the engine re-applies
      itself;
    - what the engine can't express becomes a custom effect type, `wesnoth.effects.<name>`,
      which the engine calls on every rebuild (`unit.cpp` → `game_lua_kernel::apply_effect`;
      WC2 already does this for `wc2_min_resistance`). Handlers read only the unit and their
      own cfg and hand their changes back unsaved, so they recompute on each rebuild. First
      ones (`lua/wc3/item_effects.lua`): `bonus_attack` and `improve_bonus_attack` (same names,
      so LotI's 71 uses in 43 unit files keep working), `wc3_dodge` (multiplies chance to be
      hit, floor 20%), `wc3_resistance` (adds resistance up to LotI's caps);
    - per-hit effects (suck, devastating blow) are specials with LotI's hit events;
    - one-time jobs (random legacy) and item-change jobs (set bonuses) add stored
      modifications once, from events.
    Costs: `defence` and `dodge` from several items add instead of multiplying; a bonus attack
    copies its source attack as it is at that point of the unit's modifications (in the order
    they were gained). The builder's other jobs are listed in Open and move one by one; it is
    deleted with the last.
21. **Blacksmith rules.** (2026-12-27.) Melting destroys the item and forges one random item
    worth at most its points minus 5 (`config.blacksmith_point_loss`). Melting is free, and
    each player can melt 4 items per map (`config.blacksmith_melts_per_map`). An item is
    unmeltable, shown greyed as "too low quality to melt", when no other item is worth that
    little, so a melt never comes up empty. The blacksmith is one extra castle hex next to the
    keep each map, placed like the Barracks. Points stay hidden, but players are told that
    melting lowers quality. Update (2026-12-29): the forged item is selected for the next melt,
    and everything unmeltable, books included, is listed grey with its reason. Any stash
    item can also be scrapped for 25% of its shop price, without using a melt (William).
22. **UIs keep Wesnoth's standard look.** (2026-12-27.) The mockups
    (https://claude.ai/artifact/VPKgNxWYKMTCHS7EDTLz7J) fix each dialog's shape and flow; GUI2's
    default widget skins stay, with colour only in text.
23. **Enemies carry items from the catalogue, and drop one of them.** (2026-12-27, William.)
    WC2's one artifact per enemy side is removed. A recruited enemy unit may carry any item
    (more than one, up to its slots); when a carrier dies, one roll decides whether it drops,
    then one of its items is picked at random. Enemies without items drop nothing. Numbers
    are `config.enemy_item_*`, first guesses: carry 10–30% by scenario, +30% per extra item,
    points cap 25–60 by scenario, drop 50%.
24. **Fuse, and smith charges.** (2026-12-31, William.) Three weapons or gear become one random
    item worth 45-75% of their points together, picked from the 20 nearest so nobody can work out
    how to make a given item. Melt, Fuse and Scrap each use a smith charge, 6 per map; this
    replaces decision 21's 4 melts and free scrapping. Update (2026-12-31, William): 4 charges with
    the first Blacksmith and 3 more with each further one, from 50 gold; this ends decision 12's
    "bought at most once". There is still one hex.

## Open

- **Port done (2026-12-27):** `tools/item_port.py` generates the catalogue; decisions 14,
  15, 17 and 19 and the audit's duplicate merge are applied there. WC2/WC3 artifacts are
  ported by the same tool and reach players through the stash. Enemy items: decision 23.
  The stat builder is deleted (2026-12-27); where each of its jobs went: DESIGN.md, *WC3
  item system*, "LotI's stat builder is gone". The redeem attack needed nothing (LotI's own
  events run it, not the builder); `disabled_defences` was already folded into WC3's
  retaliation setting.
- **Bonus attack animations after loading a save:** the copied animation is applied unsaved,
  like every custom effect; check in game that it is there after a load.

- **Migration:** none planned (clean break at the release, ADR 0001).
