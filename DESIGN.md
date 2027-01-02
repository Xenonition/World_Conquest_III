# World Conquest III — Design Document

World Conquest III (WC3) is a standalone fork of World Conquest II (WC2) for Battle for
Wesnoth 1.18. It keeps WC2's five-scenario co-op structure, random maps, era and
training, and adds systems aimed at WC2's replayability problems: the gold-dump-and-turtle
loop, no reason to contest territory, few ways to invest between maps, and an anticlimactic
ending.

Numbers below are the current values in `lua/wc3/config.lua` unless noted; treat them as
playtest defaults, not final balance.

## Design pillars

1. **Territory matters.** Enemies earn income from villages like a normal MP side, so
   leaving the map to them makes the game harder.
2. **Finish, don't farm.** Finishing a map early is rewarded (war chest, shop discount and
   an XP bottle), and enemy Dawnbreakers march in as the map goes on, so sitting on the last enemy
   to farm XP costs gold and gets riskier every turn.
3. **Every run is different.** Heroes, shop stock, shrine buffs and the final boss are rolled
   from large pools, so no two campaigns play the same.
4. **Decisions over free power.** New items carry real downsides; buffs are rare and random.

## Core changes from WC2

### Enemy economy: income, not a lump sum

WC2 gives enemies a large starting gold pile and pre-places most of their army. WC3 gives
each enemy side the map file's gold (300; 350 on map 5) plus (`enemy_start_gold_base` 100 +
`enemy_start_gold_per_map` 75 × map) × `enemy_gold_multiplier` (0.5) × difficulty scale (0.8–1.5×) × a random 0.7–1.3, a base
income of max(10 × players, 10 × players × difficulty scale) per turn that grows by
`enemy_income_growth_pct` (20%) per map after the first, 5 gold per village (players get
2), and pre-captures 30% of villages (+10% per scenario, max 80%, never within 4 hexes of a
player). For 3 players on Normal (×1.2) that is 36 / 44 / 51 / 58 / 65 gold per turn on
maps 1–5. Start gold on Normal averages 405 / 450 / 495 / 540 / 635 (the per-map step was
25 until 0.20.0, which left it nearly flat at 375–485). It stays modest, but income keeps pace with the players' between-map
gains (heroes, upgrades, XP bottles, war chests). Growth went from 15% to 20% with the
war chest (0.16.0), which pays teams that finish normally gold they didn't get before. The default AI
already contests villages and recruits from income, so territory matters without custom AI.

Enemy strength also scales by scenario:
- **Leaders** spawn at level 2 (S1), 3 (S2–3), 4 (S4) and 5 (S5), walking up their
  advancement tree.
- **Recruit lists** gain random higher-level types from the faction's `recall` lists
  (`enemy_scaling.expand_recruits`, `config.enemy_recruit_tiers`): level 2 — 4 types on S2, 5 on
  S3, 6 on S4–S5; level 3 — 1 on S3, 3 on S4, 4 on S5; level 4 — 1 on S5. Factions have no
  level-4 list, so that tier follows the upgrade paths of the base recruits and adds nothing when
  none reaches level 4. (Until 0.19.0: 3 level-2 types from S2, 2 level-3 from S4, and a level-4
  tier set to start on a nonexistent S6.)
- **Assassins:** from S2, each enemy recruit has a 12% chance to become an assassin that
  hunts the nearest player leader (Micro AI `assassin`).
- **Personality:** each AI side rolls aggression, caution, village focus, leader
  aggression and recruitment habits from ranges, so enemies behave differently per map.
  Aggression only discounts the AI's own losses, whatever the target is worth (0.1–0.5; until 0.32 up to
  0.8, which made it trade units for cheap ones too).
- **Target value** (`lua/wc3/target_value.lua`): the engine rates an attack by chance to kill x the target's
  cost (plus up to 100% for experience), so geared heroes counted like recruits. Before each enemy turn
  every player unit's own cost becomes: type cost + shop price of its items and books + 8 per shrine or
  gacha buff, at most 3x; leaders are always 4x (`config.ai_value_*`). Units on an AI director
  tactic or guarding pick targets by their Micro AI, not by value. Only the AI uses it. A
  unit's cost can only be set by creating it, so the unit is put back from its own data when its value
  changed. A target the AI can't kill gains nothing from being worth more, so tanks aren't swarmed.
  Everything of ours that wants a price reads the unit type's cost.
- **Dawnbreakers** (`lua/wc3/dawnbreakers.lua`): from 70% of the turn limit on map 1 and
  60% on later maps (rounded up, `config.dawnbreakers_start_pct_first` / `_start_pct`; turn 18
  of 25 on a 2-player map 1, 18 of 30 on a 2-player map 2, 34 of 56 on a 1-player map 5), every 3 turns (on "new turn"),
  near-legendary enemy units arrive from the map edge to rescue the enemy side with a living
  leader and the fewest villages (ties: lowest side number). Each is a leader-level unit (level 2
  on map 1, 3 on maps 2–3, 4 on map 4, 5 on map 5, as `config.enemy_leader_level`) drawn from
  that faction's WC2 leader list and resolved like its leader (`wc2_enemy.resolve_leader_type`);
  the list is read, not consumed, and if the faction is unknown the shared unit pool at that
  level is used (`unit_pool.synced_sample`). They get the "dawnbreaker" trait (+25% HP, +25%
  damage, +2 moves as `config.legendary_moves`, loyal: no upkeep) and legendary affixes
  (`legendary.roll_affixes`), but no artifact drop. The wave grows with the % of villages players hold
  (`config.dawnbreakers_tiers`): under 50%, 1 unit with 1 affix; 50–74%, 2 with 1; 75%+, 3 with
  2. They enter on free edge hexes hidden from every player, nearest the rescued leader (visible
  edge hexes only when no hidden one is free), skipping hexes the unit can't enter; chat names the
  size and the side rescued.

  They belong to their own side, **Dawnbreakers** (`add_dawnbreaker_side` in
  `side_definitions.lua`, side variable `wc3_is_dawnbreaker`, placed before the neutral side):
  leaderless AI on the enemy team with no gold or income and an offensive AI config
  (`village_value = 0`). On their own side no enemy side's AI-director tactic can claim them (one
  that joined the rescued side was parked by a hold-position tactic and never moved). A side with
  no leader counts as defeated (`defeat_condition = no_leader_left`, `game_board.cpp`), so it never
  blocks victory but still takes its turns, like the final boss side. They hold no villages: a
  "capture" by them is handed back to the previous owner (`owner_side`). The AI director, the
  map-start enemy village grab and the rescue pick skip the side; it stays in LotI's
  `$enemy_sides`; it neither carries nor drops WC3 items. Saves from before 0.18.0 have no such side, so there
  Dawnbreakers join the rescued side until the next map. They give leader-level kill XP (8 × level) but cost far more to beat, so
  stalling a won map is a real fight rather than a farm. Neutral sides and the final boss side
  are never rescued. They carry no items, so they drop none.

  History: 0.16.0's hardened reinforcements gave every enemy recruit +HP/damage growing with the
  turn number ((T − 6)² // 2 %, capped at 100%), which made late recruits poor XP but also made
  every enemy recruit tougher whether the players were winning or not. That replaced the rout
  (cutting a beaten side's income at ≤1 village), which players dodged by holding the enemy just
  above the line. Dawnbreakers scale with how far ahead the players are instead.
- **Legendary leaders** (`lua/wc3/legendary.lua`): from S2, every enemy leader (not the
  neutral, Dawnbreaker or boss sides) loses WC2's heroic trait and gets the "legendary" trait
  instead (+25% HP, +25% damage on all attacks, +2 moves, laurel overlay) and affixes (1 in
  S2–3, 2 in S4–5). No drop. Made on "start", after prestart's `[wc2_enemy]` made the leaders;
  one narrator message lists them all, and the objectives name them (WML array
  `wc3_legends`: id, name, desc, slain; see *Objectives*). It gets
  no title of its own: LotI already gives every AI leader one when it is placed
  (`check_unit_title`), and stacking ours on top read as two titles.

  Legends keep their side's rolled AI `leader_aggression` (-5 to -1, `enemy_scaling`; see
  *AI director* for why it stays below 0). The
  +2 moves are a trait effect on top of the unit type's moves, because LotI's
  stat builder (removed in 0.21.0) recreated units from their type and modifications and
  dropped directly set stats; engine rebuilds (`unit:transform`) do the same. Enemy leaders have their type's moves: WC2 created them with `max_moves = 0`, which
  LotI's rebuild undid only in networked MP until the fork removed that filter (see the `controller=` row under LotI
  compatibility), so leaders in single-player, hotseat or LotI-less games never moved. WC3
  dropped the `max_moves = 0` in 0.17.0 so leaders move the same everywhere.

  History: until 0.19.0 one random leader per map was legendary, dropped a WC2 artifact when
  killed, and had its leader aggression raised to at least 1.0 so it would come out and fight.
  That got legends assassinated far from their keep; every leader is now a legend, and none
  drops anything or is pushed out.

  Affixes (`config.legendary_affixes`) are data only: each is a list of shrine buff names
  or inline effects, and parts the leader already has or can't use are skipped
  (`poi.buff_is_redundant`). Each rolled affix is added as one trait named after it
  (id `wc3_affix_<title>`, tooltip from `desc`) holding the effects of its usable parts, so
  the sidebar reads "legendary, ironclad, …"; a part that is a trait of its own (Ability:
  Steadfast) contributes only its effects, so it isn't listed twice. Weighted toward making the leader hard to burst down:

  | Affix | Weight | Parts |
  |---|---|---|
  | Ironclad | 3 | steadfast, +20% all resistances |
  | Colossal | 3 | +50% HP |
  | Forcebound | 3 | forcefield, +10% all resistances |
  | Unyielding | 2 | melee first strike, +1 melee strike |
  | Bloodsworn | 1 | melee drain, regenerates |
  | Warlord | 1 | leadership, banner |
  | Shadowborn | 1 | darkness, corruption |
  | Venomous | 1 | melee poison, +2 melee damage |

### AI director

Every AI side runs two tactic slots, reassessed stochastically (35% base chance per turn
once a tactic's minimum duration has passed, adjusted by the side's personality):

| Slot | Tactics |
|---|---|
| Strategic (army posture) | rally strike, village turtle, village grab, castle defense, fighting retreat |
| Opportunistic (small ops) | raid leader, forest ambush |

Tactics are implemented with Micro AIs and also tune recruitment saving (e.g. castle
defense spends everything). Slot state is mirrored into side variables so it survives
save/load — the Micro AIs themselves are saved with the side's AI config, so their owning
slots must be too, or a reload would leave orphaned Micro AIs running.

**Leader safety.** Early heroes (often carrying LotI items) were assassinating enemy leaders
that had walked out alone. Four fixes:
- **Leaders hold their keep** (`hold_keep` in the AI director, `config.leader_holds_keep`): a leader on
  a keep gets 0 moves at "turn refresh" and when it arrives there, so it recruits and attacks only what is next
  to it. Away from a keep it has its moves and walks back. Not the final boss. The aggression range and the guard below were not enough: the
  engine's attack rating multiplies expected losses by `leader_aggression` but adds the chance to kill in full, so
  even at -5 a likely kill drew the leader out as far as it could walk. Out there it can't recruit, and
  the engine won't walk it back through hexes players can reach unless it gets to the keep in one turn.
- `leader_aggression` (how readily the leader joins attacks; 0 = like any unit, engine
  default -4) is rolled from -5 to -1, was -5 to 1, so no leader fights as freely as a
  regular unit (`config.ai_personality_ranges`).
- **The commander waits near the keep** (`maintain_commander`), since it becomes the leader when the
  leader dies (`promote_commander.lua`): no tactic, no guard duty. Decided at each side turn and stored in
  `wc3_dir_commander`: an enemy within `config.commander_keep_distance` (2) hexes of the keep, it attacks it
  (`stationed_guardian`); none, it has no moves; further away, it walks back (`goto`). The keep is the
  leader's, or the side's starting one while the leader is off its keep.
- **Leader guard**, outside the tactic slots (`maintain_guard`): every side turn, before the
  tactics are reassessed, the side keeps `config.leader_guard_count` (2) units as
  `stationed_guardian` Micro AIs around its leader, attacking within
  `config.leader_guard_distance` (5) hexes. Dead guards are replaced by the side's
  highest-HP unit that no tactic owns (ties by id, compared byte by byte; 1.18's Lua unit has
  no `underlying_id`, which 0.20.1–0.21.0 read and so errored on a tie), and the station moves to the
  leader once it is `config.leader_guard_restation` (3) hexes away. Guards are excluded from
  tactics; castle defense still adds more. Persisted in the side variable `wc3_dir_guard`.
  This replaced the opportunistic "leader bodyguard" tactic, which guarded only when the
  roll picked it. A save made mid-map before this change can still hold that tactic in its slot; it runs
  out normally at the next reassessment.

### Fords

Merfolk and nagas were a poor pick: on 18 maps from saves a Merman needed 7.1 turns to an enemy keep (Spearman 5.6), and most
water lies at the map edge. `lua/map/postgeneration_utils/fords.lua` runs after every map type's script and turns some plain
ground into ford (`Wwf`: grass or shallow water, whichever is better for the unit, so land units lose and gain nothing).
Three kinds, all by chance (`config.fords`): ponds beside villages (30% each), inlets from the sea (3-5 hexes), pools of 2-3
hexes near the ways between player and enemy keeps (15 at most). At least 3 hexes from any castle, and no two fords touch, so players
can't hold a line of them against the AI. Hexes named in the scenario's events (bonus points) stay as they are. They give
places to fight, not speed (about 6.9 turns); the Cannon is for that. Only new maps have them.

### Points of interest (POIs)

3 POIs per map, +1 every two scenarios, placed during map generation. (Until 0.18.0, 4
neutral creeps were scattered too; they sat as idle guardians players never had a reason to
visit, so they were removed.)

| POI | Guards | Reward |
|---|---|---|
| Guarded Hoard (id `ruins`) | One guardian (type by scenario, `config.ruin_guardian_types`) stands on the hoard's hex from the start, neutral side, `ai_special=guardian` | Paid when the guardian dies: gold (40–80 + 10–20 per scenario), or 50% chance of an item for the stash, scaled to the scenario (`item_drops.reward`). The killing player gets it; if no player landed the kill (e.g. burning), the player with the nearest unit. The chest image (`[item]` named `wc3_hoard`) and label are cleared then. If the guardian can't stand on the hex, the hoard is unguarded and pays whoever steps on it |
| Mercenary Camp | None | Hire one of 3 off-faction units from the shared unit pool at their normal cost (`config.merc_cost_multiplier`, 1; half price before 0.23). Offers are rolled on the first visit and fixed for that camp, shared by all players; higher levels appear in later scenarios. Since 0.23 a merc is a hero, made by `gacha_hero.create_hero` like invest and gacha heroes (heroic and hero traits, hero XP penalty, overlay), without gacha bonuses; boxed in, it goes to the nearest free hex. Dialog `gui/merc_dialog.cfg` (0.27): offers on the left, the selected unit explained on the right (`ui/explain.lua`) |
| Ancient Shrine | None | One random permanent buff from the buff pool for the capturing unit |
| Trading Post (id `trading_post`, 0.23) | None | Buy one of 3 items (rolled like shop items, scaled to the scenario, at shop price × `config.trade_price_multiplier`, 1) into your stash. Goods are rolled on the first visit and kept for that post (`wc3_trade_offers_s<n>_<x>_<y>`), shared by all players; buying one packs the post up, Leave keeps it. Dialog `gui/trading_post_dialog.cfg`, the same layout with the item's card. Both detail panes have a minimum size (`detail_pane` in `tools/gui_gen.py`), or a short first offer would leave a tiny pane for the rest |
| Trade Caravan | None; the caravan (a Ruffian with 4 moves and +10 HP) is yours to move and can be killed | Move it onto any castle or keep hex: gold (40 + 15/scenario), an item for the stash, scaled to the scenario, or training |

Hoard guardians live on a dedicated neutral side (see *Neutral POI side*). History: until
0.17.0 "Ancient Ruins" raised 1–4 ambushers and paid out only when a player came back, and
shrines had 1–4 guards; 0.17.0 raised one guardian next to the ruins on first visit and paid on
its death; 0.18.0 places the guardian on the hex at map start and renames the POI. Saves keep
working: a 0.17.0 ruin still raises its guardian when visited (that guardian's
`wc3_ruin_guardian` is the disturber's side, the fallback payee), and an old ruin with
ambushers still alive stays blocked until they die.

### Invest (scenario start)

Each player picks two of: +70 gold (plus a supply village), a hero from 5 random offers,
a training level, or an item. Hero offers come from the shared unit pool (below). Item
offers: `config.invest_item_offers` (5) fresh rolls each scenario (`item_drops.roll`, scaled),
side variable `wc3_invest_items`; the pick goes to the stash. (WC2's lists of 9 artifacts plus
one per map, `wc2.items` / `wc2.items_left`, are no longer read.) The dialog
(`gui/invest_dialog.cfg`, 0.23) is one list of every offer with the selected one explained on
the right: an item's card, a hero's stats, attacks, abilities and weapon specials with their
descriptions (`lua/wc3/ui/explain.lua`), training before and after. "Team bonuses" shows the
team's bonuses in the same pane. Both picks are made in this one window (0.35.1; one window after the other before) and
sent as one synced choice: "Choose" marks an offer, a second one of the same kind replaces the first, and "Done" works once
all picks are made. Pathfinder: one pick. A "WoCopedia" button looks the selected offer up (see *The WoCopedia is a catalogue*).

### Between campaigns: Doctrines, Heirlooms, Veterans

Three host checkboxes (`[options]` in `WC_II_scenario.cfg`, variables `wc3_mode_doctrines`, `wc3_mode_heirlooms`,
`wc3_mode_veterans`), off by default. The engine sets them after map 1 is generated and before its prestart.

- **Flow** (`run_start.lua`): at map 1's start `evaluate_multiple` opens the window (`ui/run_window.lua`, one tab per
  mechanic: a new mechanic is one more table in `window.choose`) for all players at once; every machine then applies the
  picks. With only heirlooms or veterans on and nothing saved, the tabs say so. After each map won the run is saved to the player's file, after the shop; a
  defeat saves the play style only, and only once a map was won.
- **The player's file** (`profile.lua`): `userdata/persist/wc3_profile.cfg` on the player's own computer. A side is tied to its
  file by the side variable `wc3_profile`, so whoever takes over a friend's side doesn't record into their own file.
  `lua/shared_utils/global_vars.lua` reads and writes it: 1.18's `wesnoth.experimental.wml.global_vars` silently does
  neither. It is only safe inside a synced choice or an unsynced menu.
- **Play style** (`style.lua`): counts per map in side variables, scored against `config.style_typical` (100 = typical, capped at
  300, `few_*` the other way round). Recorded in every campaign. The last 3 runs count 50/30/20.
- **The offer** (`doctrines.make_offer`): 3 Doctrines (2 best fits, 1 random) and 6 Tenets (4 and 2). It stays the same until
  another run counts, so restarting map 1 doesn't reroll it. Nothing starts chosen;
  the last build is marked "Last time". The window only says that choices are based on how you played,
  not which or why.
- **What they do**: `doctrines.LIST`, shown in the WoCopedia. Every one has a drawback, and affects only the player's own units,
  gold and prices. Unit effects are one object (`wc3_doctrine`) that `unit_rules` keeps up to date. The engine drops fractions
  from damage specials, so Duelist uses +20% / -10% to come out near the 15% it states on a leader's usual 6-12 damage. Lead
  from the Front pays off once the leader deals about a quarter of your damage.
- **Heirlooms**: any item from the stash or worn at the end of the last map won.
- **Veterans** (`veterans.lua`): back as the level 1 unit it grew from (`wc3_origin`, or else the type tree), as a hero. Keeps name,
  traits, rolled training and up to 3 (`config.veteran_bonuses`) shrine or gacha bonuses, stored as `shrine_buffs` indexes.

### Leader deliveries

Everything handed to a player's leader goes through `lua/wc3/placement.lua`, so it all
lands the same way: on a free castle hex if there is one, otherwise the nearest free hex
within 4 (never one with a unit or another item), with a deterministic order for MP.

- **Now:** `placement.artifact_to_leader` (invest items); a boxed-in leader gets the
  artifact directly. Heroes and reinforcements use `placement.unit_to_map`.
- **Next map:** `placement.queue_artifact` stores carried-over and shop artifacts in the
  side variable `wc3_pending_artifacts`; `xp_bottle` stores `wc3_pending_xp_bottle`. On
  `wc2_start`, after the castle upgrades, `placement.deliver_pending` places both for each
  player side, sharing one set of taken hexes. The variable names are unchanged
  from earlier versions, so saves taken between maps still deliver.

### Between-map sequence (after winning scenarios 1–4)

For each surviving player, in side order:

1. **Build a Hero (gacha).** A random hero from the unit pool with 2–3 random buffs.
   Cost 25 + 10 × map won (35 / 45 / 55 / 65g), cheap next to the rerolls so taking a
   mediocre roll is worth it. Rerolls: everything (15g), buffs only (10g), or a
   "bigger" roll with 4–5 buffs (35g). What you see is exactly what you get — the unit is
   shown at its real level. The dialog opens even if the player can't afford anything.
   Since 0.23 (`gui/gacha_dialog.cfg`) it lists what is on offer, one row each, and selecting
   a row explains it (`lua/wc3/ui/explain.lua`: descriptions from the unit's own WML). Since
   0.24 that is the hero (stats, attacks and its own abilities and specials, before bonuses)
   and one row per bonus (what it changes, and what any ability or special it gives does), so
   each description shows once. A bonus giving an ability or special the hero already has
   (`explain.overlap`, by name) says so on its row and card: they don't stack (the engine
   uses the best value per id, `wc3_tidy_specials` keeps the strongest special).
2. **Shop.** Skipped at 0 gold. Four tabs: Items, Training, Heroes, Upgrades. Offers on the left,
   the selected one explained on the right (item card, a training's chances now and after,
   a hero's stats and abilities). Purchases are applied when it closes, so "Undo last" only drops
   the last entry of the list `shop.choose` returns.

Both apply the **early-finish discount**: `90 × t² // (t² + 12²)` %, t = turns left
(`config.shop_discount_ceiling`, `shop_discount_half_turns`). Squaring t makes it an
S-shaped (Hill) curve rather than the XP bottle's: a narrow win earns little (5% at 3 turns
left, 13% at 5), it climbs fastest around 12 turns left (36% at 10, 54% at 15) and flattens
toward 90% for very fast wins (66% at 20, 77% at 30, 82% at 40). It applies to
everything, including permanent upgrades — this is intentional: finishing fast is the
strongest lever in the mod, which is the anti-farming mechanism.

**War chest** (`lua/wc3/war_chest.lua`). Holding a won map open earns about one income per
turn, which beat the discount's shrinkage (playtest: a team kept a beaten leader alive to
farm). So at victory (maps 1–4) each player with a leader gets
`(total_income + share × village_gold) × t × 40 // 100` gold, t = turns left
(`config.war_chest_income_pct`). `side.total_income` is the engine's base income + villages ×
village gold, before upkeep; `share` is the villages on the map that no player side holds
(enemy-owned or neutral), split evenly between players with a leader, rounded down. Paying on
this theoretical income means taking the last villages before finishing earns nothing extra.
Paid at victory priority 10, before the gacha and shop (priority 0.5), with a chat line showing
the sum. It is ordinary gold afterwards, so what isn't spent counts toward carryover like any
other gold (0.16.0 kept it out by subtracting it, which went negative when it was spent in the
shop and cut everyone's carryover). 40% (not 100%) because finishing also earns the discount,
carryover and bottle, and Dawnbreakers make stalling riskier, so near-parity on gold
is enough; it was 60% of actual income in 0.16.0, which pays about the same for a team holding
two thirds of the villages.

**XP bottle** (`lua/wc3/xp_bottle.lua`). The discount is one-off gold while farmed XP
compounds across maps, so finishing also pays in XP: at victory, each player still in the
game is owed `M × t // (t + 15)` XP, t = turns left, where M is the ceiling for the map just
won (60 / 90 / 120 / 150 for maps 1–4, `config.xp_bottle_ceiling`): it climbs about M/15
per turn early, then flattens toward M, and later maps pay more because XP is worth less to
higher-level units. Whole-number maths, so every client gets the same amount; computed at
victory priority 10, before the map number advances. On the next map a
blue XP bottle (`images/items/wc3-xp-bottle.png`) labelled "+N XP" is placed next to their
leader with the other deliveries (see *Leader deliveries*); only the owner's units can drink it, and `unit:advance` then levels the unit with the engine's synced
advancement choice, as after a fight. An undrunk bottle is lost at the end of that map.

**Item pickup choices.** Stepping on a WC2 item opens a choice: pick it up, leave it, send it
next to your own leader (unless the unit is the leader), or send it to another player who still
has a leader, which places it on the nearest free hex to that
leader (castle wins ties) and makes them its owner for carryover. A unit that can't use the item
can still leave or send it. The "skip pickup confirmation" preference still picks items up
directly.

**Item carryover.** WC2 items still on the ground at victory (scenarios 1–4) are not lost:
each is sent to its owner and placed at their castle at the start of the next map, through the
same delivery as shop purchases (`lua/wc3/item_carryover.lua`). The owner is set when the item
appears: the killer's player for death drops, the finder for bonus points, ruins and the caravan,
the buyer for invest and shop items. Items with no owner, or whose owner has been defeated, go to
the player whose leader is nearest. LotI items are not affected.

**Shop consumables** (random each visit): `config.wc3_shop_item_slots` (6) items, all
different, rolled like enemy items and quest rewards (`item_drops.roll`, scaled to the
scenario) from every item: WC2 artifacts are items like any other since 0.23 (they had two
rows of their own, and LotI's storage had rows before 0.21). Priced by `item_drops.price`:
`wc3_item_price_base` (20) + points × `wc3_item_price_per_point` (2), at least 5; bought into
the stash. Also 3 trainings (`shop_training_slots`; 40 + 8/scenario) and 6 heroes from the unit pool
(`shop_hero_slots`; 50 + 12/scenario).

**Permanent upgrades** (always available; price ×1.6 per purchase):

| Upgrade | Base price | Effect |
|---|---|---|
| Castle Hex | 50 | +1 castle hex next to your keep each map |
| Supply Village | 80 | Castle hex with a village (healing, income, recruit slot) |
| Trade Route | 30 | +3 base income per turn |
| Quartermaster | 35 | −3 gold recall cost (WC2's is unit cost + 3, max 20), down to 5. Applied when the map is won (`wc2_set_recall_cost` re-runs the effect on map and recall-list units). Replaced Scout Network (fog reveal) in 0.15.0, which did too little; `migrations.lua` converts owned Scout Networks 1:1 and refreshes recall costs |
| Reinforcements | 70 | +1 free random recruit next to your leader on turn 1 |
| Barracks | 120 | Castle hex that spawns a free recruit every 4 turns |
| Training Ground | 90 | Castle hex; non-leaders ending a turn there gain 4 XP |
| Blacksmith | 100, then 50 (`upgrade_more_prices`, ×1.6 from there) | First: a castle hex next to the keep each map; right-click it to melt, fuse or scrap stash items (below), 4 smith charges per map. Each further one: +3 charges, no second hex |

| Cannon | 80 | Castle hex (`lua/wc3/cannon.lua`). A non-leader that starts its turn there gets an object with `duration="turn end"`: all terrain but walls costs 1 move, and +3 moves (`config.cannon_moves`). One cannon, bought once (0.40; before, each purchase added one). The engine takes it off before "side turn end", where a unit that can't stand on its hex moves to the nearest free one it can, without damage |
| Village Levy | 200 | Recruit at any empty village you own (`lua/wc3/village_levy.lua`): right-click it, recruit list, normal price, as many as you can pay for. Bought once (`config.upgrade_once`). Until 0.39.1 it cost 100, a unit had to start its turn there, once a turn per purchase and no enemy within 3 hexes. The engine recruits only onto castle linked to a leader's keep, so the unit is created and a "recruit" event fired: training, pairs, Doctrines and invest work as usual |

Upgrades are always shown (not randomized) so players can plan multi-map strategies.
Fortification locations are mirrored into side variables so they survive save/load.

### Shared unit pool

Invest, gacha, shop heroes, the mercenary camp and heroes found at WC2 bonus points all draw from one pool
(`lua/wc3/unit_pool.lua`): every unit type that appears in any advancement tree (it
advances to something, or something advances to it). This deliberately includes units
players can't normally field, while excluding dead-end monsters, ships and props nobody
wants to invest in. Level range by scenario: S1 Lv1–2, S2 Lv2, S3 Lv2–3, S4 Lv3.

The pool is built from the unit types loaded on each machine, so it can differ between players.
Random picks therefore never run on every machine: `unit_pool.synced_sample` / `sync_ids` roll
on the acting player's machine (via `wesnoth.sync.evaluate_single`) and send the chosen type ids
to everyone. Inside a dialog that is already synced (the gacha) they just roll locally. The pool
is sorted by byte order, not with Lua's locale-dependent string `<`. The sync
check compares a fingerprint of it (count + hash), since a hero type missing on one machine would
still break that player's game.

A type whose whole advancement line ends below level 3 (`config.unit_pool_full_level`) is drawn with
weight 1 instead of 5 (`unit_pool.weight`): 36 types, such as the Caribe. Enemy leaders and
recruits don't come from this pool.

`pairs(wesnoth.unit_types)` hands out types the engine has not read in full yet, which look like
level 0. Look each one up by id before using its fields. Until 0.30 the pool did not: on a loaded
map 4 it held 29 of the 97 level 2 types, and the rest were never offered.

### Buff pool (shrines and gacha)

One weighted pool in `config.shrine_buffs` (77 entries, 70 of them rollable, total weight 96) feeds shrines
and gacha rolls. New entries are appended only: gacha buffs
that aren't traits are stored on units by their index in this list.

- **Stat buffs** (common): HP (+8 to +32), melee/ranged damage (+1 to +4) and strikes,
  movement (+1 to +4), XP (+20%/+40%/+50%), +15% resistance per damage type, +10% or +20% all
  resistances, +5% or +10% defense on every terrain.
- **Traits** (weight 0 since 0.14.2, so never rolled): strong, quick, resilient, intelligent,
  healthy, fearless, loyal. Every unit already rolls its own traits, so they read as wasted
  bonuses. They stay in the list because indices are stored, and the debug panel and gacha pick
  still offer them. They use the mainline trait ids, so a unit that already has one is skipped.
- **Abilities** (rare): ambush, skirmisher, regenerates (+8, or +4 with the same id so a unit
  never gets both), leadership, teleport (own villages only), nightstalk, steadfast, cures,
  heals +4/+8; from mainline units outside the default era: concealment, burrow, diversion;
  from WC2's items and training: distract, tenacity, banner, forcefield, darkness (skipped on
  units that illuminate), corruption; and WC3-exclusive:
  - **Bulwark** — adjacent allies +10% all resistances.
  - **Sunder** — adjacent enemies −15% all resistances.
  - **Anchor** — +10% all resistances per adjacent enemy, up to +30% (cap 70%).
- **Weapon specials** (rare): backstab, poison, drain, marksman, berserk; from mainline:
  stun, absorb (×0.75 incoming), deflect (all attacks), arcane edge (all attacks); from WC2:
  fury (melee, berserk capped at 3 rounds), disengage (ranged, 1 move back after attacking);
  and WC3-exclusive:
  - **Supercharge** (melee) — ×4 damage both ways when attacking.
  - **Duelist** — +50% damage when nobody else is adjacent to either fighter.
  - **Pack Hunter** (melee) — +10% damage per other ally adjacent to the target, up to +30%.
  - **Flurry** (melee) — double strikes, half damage per strike.

The WC2 abilities reuse WC2's ids, so WC2's handlers in `ability_events.lua` (corruption,
disengage) and its aura halo effect work for them unchanged. Petrify is deliberately left
out: it would remove player heroes for good.

`poi.buff_is_redundant` decides which buffs a unit would waste: a trait it already has, an
ability id it already has, a conflicting ability (`conflicts`), or an attack buff for a range
it has no attack in (a ranged buff on a melee-only unit). Shrines and gacha both
skip those. When several buffs are rolled at once (gacha), each pick is applied
before the next check, so one roll can't hold two buffs that cancel out (regenerates +8 and
+4). Gacha checks against an unplaced copy of the hero (`gacha.create_hero`): hero traits
don't depend on random rolls, so the copy matches the hero that is placed.

Scaling buffs use one named `[dummy]` tag for the tooltip plus unnamed, mutually exclusive
tiers (the same pattern mainline uses for diversion and feeding).

**Stacking rules** (engine, `src/units/abilities.cpp`): specials of the same kind with the
same id take the best value; different ids multiply (`multiply`) or add (`add`/`sub`); fixed
`value`s (drain %, magical 70%) take the highest. So supercharge + charge is ×8 — accepted
as a rare jackpot combo.

### WC3 items

Eleven items are appended after the WC2 artifact list in `resources/data/artifacts.cfg`
(saves reference artifacts by index, so new items always go at the end). Items can't be
removed once picked up, so the downside is the decision of *who* carries it.

| Item | Upside | Downside |
|---|---|---|
| Bloodprice Blade | Melee drains 100% of damage | Bearer loses 4 HP at the start of each of its turns (can't kill) |
| Gambler's Die | All attacks: fixed 50% to hit, +50% damage | Every strike is a coin flip |
| Plague Banner | Adjacent enemies −15% resistances | Adjacent allies −10% resistances |
| Hive Crown | Melee +2 strikes | Melee gains swarm (strikes shrink with HP) |
| Thunder Maul (retired 0.17.0) | Melee stun | Bearer has no zone of control |
| Aegis of the Stubborn | Melee absorb (×0.75 incoming) and deflect | −2 moves |
| Jester's Bells | Diversion, skirmisher (0.28.0; was diversion for −20% all resistances) | None |
| Parrying Dagger | Melee parry: −20% enemy chance to hit when defending | None |
| Marshal's Baton | Adjacent allies +15% chance to hit | Bearer deals half damage |
| Mender's Ankh | Start of turn: heals one wounded adjacent ally 16 HP (twice heals +8, stacks with healers) | The target is random |
| Deadeye Quiver | Ranged +1 strike, +25% damage | Bearer loses its melee attacks (no melee retaliation) |

**Retired items.** An artifact can't be deleted (saves index the list), so it is retired with
`not_available=retired` (plus `enemy,player` for WC2's own filters). `fresh_artifacts_list` drops
retired items for every caller, and every artifact roll goes through it: shop, invest and
WC2's own bonus-point fallback. (Ruins, caravans and bonus points roll any item since
0.22.1, `item_drops.reward`.) `migrations.lua` strips retired ids from the pick lists WC2 persists in saves
(`wc2.random_items`, `wc2_enemy_army.artifacts`, each side's `wc2.items_left` / `wc2.items`).
Units already carrying one keep it. Retired: Thunder Maul and WC2's Azure pearl (0.17.0).

Bloodprice's per-turn loss and the Mender's Ankh heal are the item effects that need Lua
(`item_curses.lua`), since item effects can't express recurring damage or a single random
target. The ankh is a `[dummy]` ability (`wc3_lone_mender`) that the Lua finds by id; it runs
on "turn refresh", which fires after start-of-turn healing (`play_controller::do_init_side`), so
it only picks allies still wounded after normal healing. Ankh and Quiver icons are spritegen
`wesnoth-item` art (FLUX.2 Klein, seeds 1248660969 and 2009925922). Icons are in `images/items/wc3-*.png`
(72×72); source art lives outside the repo.

### Final boss (scenario 5)

**Trigger.** When every regular enemy leader and commander is dead, a warning appears
(`wc3_boss_pending`, also in the objectives). At the start of the boss side's next turn ("side
turn", before its moves) one of three bosses (`lua/wc3/boss_roster.lua`) lands with its whole
army, which acts that same turn. Its AI is all-out (`add_boss_side` in `side_definitions.lua`):
aggression 1.0 (own losses ignored), caution 0, no interest in villages; the boss itself has leader
aggression 0.4. Killing the boss ends the campaign in victory; the between-map
sequence does not run after scenario 5.

**Moving** (`lua/wc3/boss_ai.lua`, since 0.34; set when it lands). The engine's AI decides every move; we give the
side a goal and an order, with the engine's own settings:
- `leader_goal`: the unit with the most others within 4 hexes, i.e. the thick of the army. The engine stops short of
  hexes where the enemies in reach could deal more damage than the boss has HP (`max_risk` 1). With fewer than 5
  units left the goal is the nearest player leader, whatever the risk.
- That move comes after the army's own (candidate action score 15000, `move_to_targets` has 20000), and the one
  that walks a leader back to its keep is gone.
- `attacks`: the boss is left out until three quarters of the army has acted, and then only enemies within 2 hexes of
  the boss or one of its units count, so bait can't draw it out and the fast Wyrm doesn't fly ahead.
- a `protect_unit` goal makes enemies within 6 hexes of the boss worth more to the army. No fixed bodyguards.

Before, it stayed at the camp with nobody within 6 hexes from about turn 4. `play_test.py --check --fight` (the AI plays
the players) prints how many of its units are near the boss each turn.

**Landing** (`lua/wc3/boss_landing.lua`). One random site, rolled from every hex that
- players can walk to (so nobody lands on an islet), with a radius-1 camp free of villages,
  items, units and castles, and 40–70 walkable hexes within 5, by the size of the host;
- is at the map edge: on foot, 1–2 hexes in from the edge row; by ship, a shore up to 10 hexes in
  that is within 3 hexes of deep water linked to the edge (a galleon image marks the ship);
- is 12+ hexes from every player unit, or else the farthest there is.

If none fits, it drops the room rule, then the edge rule. The camp (keep + castle ring) is built
on landing; the army lands around the boss, each unit on the nearest free hex it can stand on. On the five map-5 maps in the playtest saves every site was
by ship, since those maps are ringed by sea. `wc3_arena_x/y` hold the camp's keep.

History: until 0.26.0 the boss had an arena closed by a chasm near the map centre, visible from
turn 1, and appeared the moment the last leader died. Players camped outside it and killed the boss
the turn after it appeared; its 20 edge units, spread around the whole map 30 hexes away, never
arrived. A save made on map 5 before that keeps its arena: the boss lands there, and the
ring opens.

**Adaptive army** (`lua/wc3/boss_scaling.lua`). One number, measured when the host lands: the **gold
value of every player unit on the map**: type cost + shop price of items and books + 8 per shrine or
gacha buff (`target_value.worth`: what the enemy AI sees, without its caps and leader bonus). The recall list,
stash items and unspent gold don't count.

- **Budget** = that value x `army_pct` of the difficulty (`config.boss_difficulty`): Peasant 55%, Sergeant
  65, Lieutenant 75, General 85, Grand Marshal 95, Nightmare 110.
- **Units**, 67% of it: random types from every faction (`unit_pool`, levels 2/3/4 at 2:6:2,
  `config.boss_army_levels`) that move well on land (no merfolk or nagas), until nothing more is affordable or there are 45
  (`config.boss_army_max`). A coalition of the lands the players conquered, whichever boss leads it. The types
  are rolled on one machine and sent to the others.
- **Items**, 33% (`config.boss_army_item_pct`) plus what the units left: random items at shop price, rolled
  like enemy items. The boss fills its 4 slots first, then the army in random order, one each per round.
  They can drop like any enemy item. The revived Lich keeps its own.
- **Difficulty** also changes the boss's HP / damage: Peasant −20/−10%, Sergeant −10/0%, Lieutenant 0/0, General
  +15/+10%, Grand Marshal +30/+15%, Nightmare +50/+25%, as one object (`wc3_boss_difficulty`).

The lieutenants, phylacteries and phase summons come on top. The landing site must have room for the
host (up to `ROOM_MAX` hexes); units that still find none are counted in the debug panel. The numbers used are
stored in `wc3_boss_scaling`; the debug panel shows them live.

History: until 0.33 two scores drove four formulas: roster cost set 23–38 units from the boss's own faction,
and the best heroes' stats set 0–4 shrine buffs per unit and up to +60% boss HP. Both hit their caps on map 4.

**Design rule:** each boss has one signature mechanic and one phase change at 50% HP. The
default AI controls the boss and doesn't understand gimmicks, so every mechanic is either
passive or driven by our Lua — never something the AI must choose to do.

| | Lich Sovereign | Wyrm of the Last Age | The Usurper |
|---|---|---|---|
| Unit | Level 5, 120 HP, undeadfoot, chaotic | Level 5, 150 HP, drakefly, chaotic | Level 5, 102 HP, smallfoot, lawful |
| Attacks | soul rend 9-3 arcane, drains + plague (victims rise as Soulless); grave chill 10-4 cold, magical + slows; death knell 28-1 arcane, magical | devour 18-1 blade, supercharge (x4 both ways when attacking); tail sweep 14-2 impact, stun; inferno 11-4 fire, marksman + burning (6 fire damage for the target's next 2 turns, after healing; orange tint and status icon; can't kill; re-hit restarts the timer) | kingsblade 12-4 blade, first strike; executioner's stroke 16-2 blade, execute (x2 vs targets below half HP at the start of the fight); crossbow 10-3 pierce, marksman |
| Abilities | regenerates, skirmisher, chill of the grave (adjacent enemies deal 15% less damage) | regenerates | regenerates, skirmisher, steadfast, tyrant's command (adjacent allies of any level +25% damage) |
| Signature | **Phylacteries:** 3 immobile phylacteries spawn hidden in the fog, 10+ hexes from the camp and 5+ from player units. While any survives, the slain Lich rises at the camp's keep with half HP and no actions left that turn | **Scorching aura:** player units adjacent to the Wyrm at the start of their turn take 8 fire damage after healing is applied, so villages and healers can't cancel it (resistance applies; can't kill) | **Royal shield:** 3 lieutenants (General, Arch Mage, Master Bowman) spawn 5–7 hexes from the camp; each living one gives the Usurper +25% resistance to everything |
| Phase at 50% HP | **Grave Tide:** 5 undead rise around the Lich | **Wrath:** +1 strike on all attacks, +2 moves | **The Crown's Guard:** 4 Royal Guards appear, and the AI is told to leave the keep and fight (`leader_ignores_keep`, `leader_aggression=1`) |

Every boss also gets the heroic trait and a random title. The boss unit types
(`units/wc3_bosses.cfg`) are standalone — no `[base_unit]` — so mainline rebalances can't
change them. Each has its own attack kit built only from stock specials, WC3 specials and
condition filters (no Lua). Signatures appear in the unit's
help as `[dummy]` abilities. The objectives screen shows the boss's status (phylacteries
remaining, lieutenants alive, enraged).

State lives in WML variables (`wc3_boss_kind`, `wc3_boss_id`, `wc3_boss_phase_done`) and
on the map (phylactery units, lieutenants tagged with a `wc3_lieutenant` unit variable), so
save/load needs no extra restore logic. The debug panel can force which boss spawns.

Art: `images/units/wc3-bosses/` (unit sprites and the phylactery) and
`images/portraits/wc3-bosses/` (portraits); replacing the files swaps the art without code changes.

Own pictures for shop upgrades, map sites (`images/scenery/wc3-*.png`) and the WoCopedia (`images/icons/wc3-*.png`,
`images/icons/wc3-legacies/<legacy id>.png`) come from the `spritegen` tool, profile `wesnoth-item`: 72x72, 24 colours,
map pictures with a soft ground shadow. Buildings must match mainline's view: 2:1 isometric (ground edges 26.6 degrees from
horizontal, uprights vertical, no perspective), lit from the upper right, shadow to the left. The four map sites were
generated from a plain isometric block model given to Flux 2 Klein as a reference image.

### Factions

WC2's era plus two WC3 factions built from base-game units: **The Outriders** and **The
Wildcard** (below). Eight pairs, where WC2 factions have six or seven, is fine: nothing in
the code limits it. Removed factions: Magnoshutadt and The Swarm (0.15.0), The Rainbow
(0.22.0, replaced by The Wildcard; its every-faction hero lists live on as `Wildcard_*`), The
Coil and Monsters (out of the era since the gacha release, `a209559`; files deleted 0.22.1). A save that
used a removed faction still plays (pairs and hero lists live in side variables) but loses
the faction lookup, e.g. the recruit-info dialog.

**The Outriders** (`era/factions/The_Outriders.cfg`, 0.18.0) is the mobile faction: eleven
of its sixteen recruits move 7 or more. Pairs: skirmish (Cavalryman / Wolf Rider), ranged
riders (Dune Rider / Elvish Scout), shock (Horseman / Gryphon Rider), fire support (Drake
Glider / Saurian Skirmisher), undead raiders (Ghost / Skeleton Rider), level-0 flyers (Falcon /
Vampire Bat), support (Elvish Shaman / Saurian Augur) and casters (Mage / Dark Adept). The last
two pairs are slow because no mobile level-1 healer or caster exists. Leaders are fast level 2s:
Dragoon, Elvish Rider, Goblin Knight, Gryphon Master, Dune Sunderer. The line-holders it lacks
(Heavy Infantryman, Troll Whelp, dwarves, Dune Soldier…) come only from its own
`Outriders_commanders/heroes/deserters` lists.

**The Wildcard** (`era/factions/The_Wildcard.cfg`, `lua/era/wildcard.lua`, 0.22.0) has no
fixed recruits: `init_side` (`lua/era/era.lua`) rolls its eight pairs at prestart, once per
campaign (the pairs live in side variables like every faction's), then runs WC2's normal pair
setup. Pool: every level 0-1 type in another faction's `[pair]`s, byte-sorted. Each type gets
the first role it qualifies for, in this order:
  - **healer**: heals or cures;
  - **flier**: deep water and mountains cost at most 2 (movement types are named differently:
    fly, drakefly, undeadspirit…);
  - **cavalry**: 8+ moves, or the mounted movement type;
  - **mage**: its best ranged attack is fire, cold or arcane and at least its best melee;
  - **specialist**: skirmisher, nightstalk, concealment, feeding, or a backstab, poison,
    marksman, slow or plague attack (not first strike, charge or ambush alone);
  - **archer**: its best ranged attack beats its best melee;
  - **tank**: 42+ HP or 20%+ average physical resistance;
  - **fighter**: the rest.
A slot is a pair of two different units of one role, except `wildcard.SINGLES` (3) random
slots that hold one unit as `"A,A"` (recruiting it swaps it with itself; the recruit-info
dialog shows it once). A role short of units borrows from the next roles, so the list is
always 16 − 3 = 13 units. Synced: rolled on one machine and broadcast
(`wildcard.synced_roll`). Leader: the lobby offers only a placeholder, `WC3 Wildcard Leader`
(`units/wc3_wildcard_leader.cfg`, shown as "Random leader"), because 1.18's leader picker
always lists every `leader=` type; `init_side` transforms it into a random type from the
faction's `wc3_leaders` (every faction's random leaders), full HP and moves. Heroes/deserters/commanders: `Wildcard_*` in `era/campaign/heroes.cfg`
(every faction). The catalogue's Factions entry lists the viewing side's roll.

### Player tools

- **Retrain** (right-click menu): on a unit recruited this turn, re-roll its training for 50%
  of its recruit cost (`retrain_cost_pct`), as often as the player can pay. It replaces the
  recruit-and-dismiss loop players used to fish for good training; veterans can't be re-rolled.
- **Unit Finder** (right-click, "Find a unit..."; `lua/wc3/unit_finder.lua`): lists all your
  units on the map with HP and XP bars. One search box looks through names, types, abilities,
  traits and items (every word must match); up to five quick-pick buttons hold the abilities and
  items most of your units share. The headings sort by HP (most wounded first), XP (closest to
  levelling first) or moves left; again reverses. "Go to unit" scrolls to it and selects it. The
  bars are images built from the engine's image functions (`ui.bar`): its own progress bar
  widget has one fixed colour.
- **Objectives** (`lua/campaign/objectives.lua`, `[wc2_objectives]`): last turn, a line per
  enemy side (army from `wc2_enemy_army.group[wc3_enemy_group].id`, leader, legendary affixes,
  "leader slain"), then hints about what nothing else announces: Dawnbreakers' first turn, falling
  item drops, the early-win bonus, training. The title is the scenario name (`lua/map/main.lua`),
  which also starts the save file names. Rebuilt when an enemy leader dies.
- **Debug panel** (hidden): enabled from WoCopedia → Settings → "Enable detailed logging" → Change,
  then right-click a hex or unit → WC3 Debug. One dialog (`lua/wc3/ui/debug.lua`): pages on the left,
  the page's entries with a search box in the middle, the selected entry's text and buttons on the
  right. It opens again after each action with a line saying what happened, until it is closed.
  "Acts on Side N" picks the side for items, gold, upgrades and placed units.
  - `lua/wc3/debug_pages.lua` says what is offered: items (kind, points, card; give, equip, drop),
    the clicked unit (amounts to add or remove, undo), buffs, gold and stash, upgrades, placing any unit,
    the enemy AI (gold, units, tactics, weights, personality, force a tactic), turns and events
    (turn number, limit, a Dawnbreakers wave, item drop chances), the final boss, the sync check.
  - `lua/wc3/debug_panel.lua` applies the actions: the dialog runs in `evaluate_single` and returns a
    flat table, which every machine applies. To add one: a row in debug_pages, a function in `actions`.
  - Everything put on a unit carries `wc3_dbg=yes`, which "Undo all" removes. XP, levels, items
    and legendary stay.
  - Tactic labels are map labels set in synced code. Before 0.30 "Unit overlays" changed units on the
    clicking player's machine only, a desync in co-op, and never came off.
  - "Edit gacha rolls" adds a "Debug: edit roll..." button to the side's gacha
    (`lua/wc3/ui/gacha_debug.lua`): hero type by level, the full shrine pool by kind, both with a
    search box, the clicked bonus explained. Picks skip the can-it-use-this check.
- **Sync check** (`lua/wc3/sync_check.lua`): each machine has a fingerprint: mod version (the newest
  heading in CHANGELOG.md: the engine won't let Lua read `_server.pbl`), unit list, item data and
  `config.lua`. Text in the player's language is left out. When a player's turn starts their machine
  sends its own, and a machine that differs says so in its chat, once per difference. It also runs at turn 1
  under the name older versions used, so a mix of old and new is reported there.

### WC3 item system

Replaces both WC2 artifacts and LotI items (`docs/adr/0002-item-system.md`); built in slices.
So far:

- **Catalogue:** `[item]`s in `resources/data/wc3_items.cfg`, in the `wc3_item_data`
  resource every generated scenario loads. String ids from the name (saves refer to them:
  never rename). **Generated** by `tools/item_port.py` from `loti/utils/item_list.cfg`:
  439 items (LotI's 469 minus gems, gold piles and 17 duplicate names). Its docstring lists
  every translation rule; the main ones:
  - NORMAL values on every difficulty; the nine over-cap items get the audit's changes.
  - Weapon items (`attune=melee/ranged`, `any` for legendary weapons): since 0.25 their
    `wc3_target=attuned` effects reach every non-magic attack of that range (`any`: all
    non-magic attacks), the same filter as `nonmagic_melee`/`_ranged`/`nonmagic`. No attack
    is chosen on equipping. Before, the effect sat on one attack picked by name, which broke
    silently when a level-up renamed it (Thug `club` → Bandit `mace-spiked`) or the item
    that added it was gone. `items.repair_worn` (save repair in `migrations.lua`)
    rebuilds pre-0.25 weapon objects (`wc3_attack` set) without the choice. A weapon still
    needs one non-magic attack of its range to be equipped (`attune_targets`). Other items'
    attack bonuses use `wc3_target=nonmagic` (`_melee`/`_ranged`) or `magic`; `items.lua`
    turns these into the engine's attack filter (`[or]`/`[not]` on LotI's magic types and
    names, `items.MAGIC_*`).
  - **Short stat lines** (`lua/wc3/ui/short.lua`, 0.25): every ability and weapon special a
    player can meet has a one-line summary in numbers ("Adjacent allies +25% damage"). Built
    from the WML values for heals, regenerate, illuminates, leadership, chance_to_hit,
    resistance, damage, attacks, berserk, drains, plague, poison, slow, firststrike and
    petrifies when no filter changes the meaning; `short.TEXT` (by WoCopedia key) holds the
    rest, LotI's Lua-driven abilities above all. Item cards append it to each ability or
    special ("backstab — Offense: ×2 damage…"), the gacha, invest and buff pages use it
    instead of the description, and the WoCopedia page of an ability shows it above the full
    description. AMLA and legacy steps are worded by the card code (`catalogue.adv_line`,
    without LotI's +3 HP/+20% XP on every step). `wc3_ui_catalogue` fails on any ability or
    special without a line: add one to `short.TEXT` when content brings a new one.
  - LotI keys become effects: `defence` → `wc3_armour`, `dodge` → `wc3_dodge`, resistances
    → `wc3_resistance`, penetration → `wc3_penetrate`, `merge` → `wc3_merge`, `vision`,
    and LotI's dummy specials for suck, spell suck and devastating blow. Custom effects are
    in `lua/wc3/item_effects.lua`; devastating blow (which LotI's era never implemented)
    is an attack-hit handler there.
  - `[latent]` → `[set_bonus] needs=<ids>`: `items.refresh_sets` keeps one
    `wc3_set_bonus=<id>` object per active bonus, recomputed on every equip.
  - `[on_equip]` WML runs with the unit in `$armed`, as in LotI; its LotI text
    (`on_equip_text`) shows when the effects alone say nothing.
  - `drop_weight` 0 (LotI's scripted rewards) keeps an item out of the shop and the forge.
  - **WC2/WC3 artifacts** (`resources/data/artifacts.cfg`) are ported too, 40 of 45 (not the
    retired or enemy-only ones), as `WC3_ARTIFACT_ITEM_DEFINITIONS`: effects and `[filter]`
    as written, `wc2_artifact=<index>`, and (0.23) a plain `[effect] apply_to=loyal`: WC2's
    "holding an item makes a unit loyal" is an ordinary effect of these 40 items, listed on
    their card as "Loyal: no upkeep" (was the `wc2_loyal` flag). With the game's
    items-make-loyal option off, `items.effect_applies` drops it and the card leaves it out. `items.by_artifact(index)` maps back.
- **Artifact routing** (`lua/game_mechanics/artifacts.lua`): every WC2 path that hands a
  player an artifact (invest, bonus points, caravans, hoards, the shop's artifact offers,
  next-map delivery) goes through `place_item` or `give_item`, which now put the WC3 item in
  the player's stash. The invest dialog shows an artifact's WC3 item card. Inside a die event the item goes on the ground instead. Enemies no
  longer get artifacts (WC2's recruit handler in `lua/campaign/enemy.lua` is gone). WC2's own Wocopedia artifact page is gone.
- **Enemy items and drops** (`lua/wc3/item_drops.lua`, ADR 0002 decision 23; replaces
  LotI's `DROPS`, which also fired for players' units, and WC2's one artifact per enemy
  side). A recruited enemy unit of level 1+ carries an item `config.enemy_item_chance`
  (15) % of the time on every map (10–30% by scenario until 0.26.0; later maps already have more
  enemy sides, so the two multiplied), then one more at `enemy_item_extra_chance` % each, up to its
  slots; rolled by `drops.weight` (catalogue sorted by id, synced recruit event) from
  non-book items worth at most `enemy_item_max_points`[scenario] that the unit can use, and
  equipped on the first attack that fits. When a carrier dies, `drops.drop_chance(turn)` %
  that one of its items, picked at random, drops: a falling Hill curve in the turn number t,
  `10 + 40 × 12² // (t² + 12²)` (`enemy_item_drop_chance` / `_floor` / `_half_turns`): 49% on turn
  1, 42% on 6, 30% on 12, 20% on 20, 15% on 30, never under 10%, so stalling to farm items pays
  less and less (flat 50% until 0.26.0). It uses turns, not % of the turn limit, so long maps
  give no longer farming window; enemies without items drop nothing.
  Neutral and Dawnbreaker sides neither carry nor drop. The item is a map `[item]` with `wc3_item` and `wc3_owner` (the killer's side, if a
  player), so it survives save/load. A player's unit stopping on it gets "Pick up item?"
  (evaluate_single; the AI fallback takes it) and yes goes to that player's stash. Right-
  click shows the card. At victory (priority 10) the rest goes to the owner's stash, or the
  first player with a leader. LotI's gem drops are gone with gems.
- **Item points** (hidden; `docs/item-audit/README.md`): how much an item adds to the fighting value of
  a unit it suits, from `tools/item_score.py`, which reads the items and units out of the game and
  simulates one on the other. They set the price, how often an item is rolled, which items enemies may
  carry and what the blacksmith can forge. Run it, then `tools/item_port.py`, after changing any
  item's effects: points are not typed by hand.
- **Rolls scale with the campaign** (`drops.weight`, 0.22.1): an item's weight is
  `drop_weight × 1000 / (1 + ((points − target) / spread)²)`, whole numbers, minimum 1,
  with `config.item_points_target` by scenario (10, 18, 26, 34, 42) and
  `config.item_points_spread` (12). In tests the average rolled item is 15 points in
  scenario 1 and 30 in scenario 5. Used by enemy items (still under their point cap) and by
  **quest rewards** (`drops.reward`): Guarded Hoards, caravans and bonus points roll from
  every item, consumables included, into the finder's stash. They used to give only WC2
  artifacts, picked evenly (40 items, mostly 0–20 points).
- **Starting items** (0.23): at campaign start (`wc2_start`, scenario 1) every player gets
  `config.start_items` (2) different rolls, scaled to scenario 1, in their stash. Side
  variable `wc3_start_items` marks it done (`wc2_start` can fire twice); the start event's
  narrator message lists what each player got.
- **Equipped item** = one `[object]` on the unit with the item's `[effect]`s and
  `wc3_item`, `wc3_slot`, `wc3_attack`. Slots = level, at most 4. Equipping into a full unit
  replaces (destroys) the chosen item.
- **Stash:** side variable `wc3_stash`, comma-separated item ids (`lua/wc3/items.lua`).
- **Unit items dialog** (`lua/wc3/ui/unit_items.lua`, `gui/unit_items_dialog.cfg`):
  right-click one of your units, "Items...". The unit and its 4 slots (locked past its level) run
  across the top; below, the stash (filter: weapons / gear / books and potions) and two cards side by
  side to compare: the item in the selected slot and the selected stash item. Until a slot is clicked,
  the slot follows the stash selection to the most similar item (same kind and attacks, else same
  kind, else the first). The counter-attack ticks are at the bottom. One button under the stash
  item acts on it (`plan`): "Equip" into a free slot, "Replace <item>" for the selected slot when all
  are full, with a warning that the old item is destroyed, or "Use on this unit". "Send to player"
  asks which player with the pick dialog. Each button ends the dialog with one action; the handler
  applies it in synced code and reopens the dialog, so it always shows the real state; every result
  also carries the counter-attack ticks. Results are flat (`retal` = allowed attack names,
  comma-separated; `slot` = the slot to replace). Layout: the slots and ticks are
  `[horizontal_listbox]`es, and the card texts sit in a `[size_lock]`. A linked group on the cards
  instead makes them too wide to fit, because linked widgets don't shrink.
- **Item card:** effect lines are generated from the `[effect]`s (`items.describe`).
  Points are a hidden balancing number and never shown.
  A written line for an ability or special that comes in several strengths takes its number from
  the attribute named in `short.STRENGTH` (`lua/wc3/ui/short.lua`); `wc3_items_catalog` fails when
  one id with different numbers reads the same. `items.requirement` words an item's `[filter]`.
  LotI's books that only unlock upgrades after the last level (`new_advancement id=X`) list them
  under that (`items.book_steps`): the steps whose `require_amla` leads back to X, read from one
  LotI unit type, as every type with LotI's AMLAs carries the same ones. `items.step_line` words a
  step, there and in the WoCopedia.
- **Consumables** (`kind=book`, "Used once, takes no slot"): LotI's books and potions, and
  five WC2 artifacts that are potions, books or food (Forbidden grimoire, Tome of secrets,
  Trolls blood potion, Holy water, Melange; `CONSUMABLE_ARTIFACTS` in `tools/item_port.py`).
  Use applies the effects as an `[object]` with `wc3_book`, no slot, after the item's
  `[filter]` (so Melange still refuses the undead), plus loyal for WC2 artifacts and
  `wc3_tidy_specials`, as gear gets. A unit already wearing one of the five as gear keeps it;
  unequipped, it returns as a consumable.
- **Ability removals on cards:** an item that removes an ability and adds one shows the
  removal as "Replaces X, if the unit has it" (grey, not red): WC2's artifacts remove the
  ability that would clash with theirs (darkness for illuminates, heals +4 for cures).
- **Blacksmith** (`lua/wc3/ui/blacksmith.lua`, ADR 0002 decisions 21 and 24): right-click your
  blacksmith hex, "Blacksmith...". Melt, Fuse and Scrap each use one smith charge,
  4 per player per map and 3 more for each further Blacksmith bought (`upgrades.smith_charges`,
  `config.blacksmith_charges_first/more`), counted in side variable
  `wc3_melts_left` (its old name, for saves; reset when the castle hexes are placed). All rolls are
  in synced code from the catalogue sorted by id; potions and books can only be scrapped.
  - **Melt:** an item becomes a random one worth at most its points − `config.blacksmith_point_loss`
    (5). An item with nothing that much cheaper can't be melted.
  - **Fuse:** `config.fuse_count` (3) items become one. A random 45-75 % (`fuse_pct_min/max`) of
    their points together is the aim, and the result is one of the `fuse_choices` (20) items
    nearest to it, all equally likely, never one put in. The nearest 20 rather than a range of points:
    so few items are worth the most that three strong ones would always give the same one. No item
    comes out more than 5 % of the time (`wc3_ui_blacksmith` works out the exact odds).
  - **Scrap:** any item for `config.blacksmith_scrap_pct` (25) % of its shop price before discounts.
  - The stash is on the left, the selected item on the right, the three slots of Fuse below. After an
    action the dialog reopens with the forged item on top and selected; a click within 0.4 s of
    reopening is ignored, or a double click would act on it too. Points are never shown: the dialog
    says weaker or usually better.
  - The hex position is kept in `wc3_forts_blacksmith` for save/load.
- **Item popups** (`lua/wc3/ui/item_popup.lua`): the item with Leave it here /
  Pick up and "Always pick up without asking" (kept per computer in `wc2_utils.global_vars.skip_pickup_dialog`, which really persists since 0.35, the Wocopedia setting WC2's pickup question already uses), and
  "What does this item do?". Built and tested; wired in when drops and ground items land.
- **Alter advancement** (LotI's right-click entry): the "change your last advancement?"
  question is a dialog (`lua/wc3/ui/respec.lua`, `ui.confirm`) instead of the narrator. The
  answer goes to WML variable `wc3_respec_yes`; on yes, LotI's code gives the experience back
  and the engine's own advancement dialog offers the choices, as before.
- **The WoCopedia is a catalogue** (`lua/wc3/catalogue.lua` data, `lua/wc3/ui/catalogue.lua`
  dialog, `gui/catalogue_dialog.cfg`; replaces WC2's `wocopedia/help.lua`, same right-click
  entry and `[wc2_show_wocopedia]` tag). Categories: Game mechanics (rules pages), Items
  (`items.card`), Units (every type in an advancement tree, as `unit_pool`, plus faction
  recruits; LotI's hidden `Advancing<type>` skipped), Abilities and Weapon specials
  (collected from those units, their after-max-level advancements, items and shrine buffs;
  keyed by id, plus the name for a second strength of the same id, e.g. regenerates +4), Legacies, Trainings ("Your training" first), Shrine buffs, Factions, Settings. The data
  is built once per map and entry texts are kept, except `live` entries (trainings) and settings,
  which are built on every view.
  - **AMLAs and legacies** (0.24): a unit type with no `advances_to` gets an "After its last
    level" section from its and its `Advancing<type>`'s `[advancement]`s. `classify` follows
    `require_amla`: a step needing a legacy (LotI's `{LEGACY_DISCOVERY X}` adds an
    `awareness_dummy` with `require_amla=X`), or a step that does, belongs to that legacy and
    goes to the Legacies category; a step needing an id no advancement gives (a book's own,
    e.g. `BoMS`) is left out, as is LotI's `backup_amla` workaround. Types without LotI's
    `LotI_era_has_predefined AMLAs` dummy also list the generic armour/dodge/movement AMLAs
    LotI adds at runtime (`loti/_main.cfg`, `catalogue.GENERIC_AMLAS`: keep in step).
  - **From other windows:** Invest, Build a Hero, the Shop, Prepare your run, the Mercenary Camp and the Trading Post have a
    "WoCopedia" button (`ui.show_with_wocopedia`, `lua/wc3/ui/common.lua`): it closes the window, shows the WoCopedia at the
    selected item, unit, training, bonus or Doctrine (shop upgrades and supplies: the front page), then opens the window again
    with picks, purchases, roll, gold, tab, row and ticks kept. Not on top of the window, because "Open in Wesnoth help"
    isn't safe over a GUI2 dialog. It is shown for the player who is choosing (`side_num`), which in hotseat
    may not be the viewing side.
  - **Your army** (`lua/wc3/ui/army.lua`, 0.40): the same function opens it from a second button in Invest, the Shop and the
    Trading Post: the stash and every unit, recall list included, with worn items and free slots. With an item selected, units are
    ranked by `items.unusable_reason` (the Items window's check): free slot, full slots, can't use it. Items bought or picked
    but not given yet are listed as on their way. To look only: nothing chosen reaches the stash until the window closes, and
    equipping would need synced code.
  - **Lists:** 100 entries a page; items can be filtered by kind. An entry's links ("Read more")
    show their category and a count, at most 100 at once, and from 7 links on a menu narrows them
    to units, items, abilities or weapon specials.
  - **Search:** one box; every word must appear in the entry's name or text. Categories show
    their match counts and the view moves to the first with matches. At most 150 rows a
    category (type to narrow); an entry reached by a link is always shown.
  - **Links:** 1.18's GUI2 can't make links inside text clickable (a `link_aware` label only
    offers to open a web address; rich labels came in 1.19), so each entry has a "Related"
    list: its own abilities, specials, set items or units first, then who has or gives it.
    Back walks a history of entries. There are two Related listboxes that take turns: a click
    fills the hidden one and swaps, because refilling a listbox from inside its own
    `on_modified` crashed the game (no Lua error; 1.18 has no GUI timer to defer it).
  - **Built-in help:** a unit's "Open in Wesnoth help" closes the catalogue, opens the game's
    help page (`gui.show_help("unit_<id>")`, the older SDL help window, not opened over a
    GUI2 dialog) and reopens the catalogue at the same entry.
  - **Speed:** built once per game (~0.5 s headless for ~1000 entries); an entry's text is
    built when first shown (a unit's makes a unit to read its resistances). Only one entry's
    text is laid out at a time, so no page approaches GUI2's 32767 px text image limit.
  - Settings: pickup confirmation (per computer) and "Enable detailed logging" (the hidden
    debug panel switch) toggle with Change; difficulty, unit markers and experimental
    pickup are shown read-only, as before. Factions are text now (recruits, heroes,
    commanders, deserters); WC2's page also listed random leaders, which this one doesn't.
- **Sending:** `items.send` moves one copy between two human sides' stashes, with a chat line.
- **Counter-attack choice** (was LotI's "Select weapons for retaliation"): unticked attacks
  get `defense_weight=0` through one `[object] wc3_retaliation=yes`, so the engine keeps it
  across rebuilds. LotI's `disabled_defences` unit variable is read too and dropped the first
  time the player changes the setting here. Attacks whose type never counter-attacks show
  without a tick box.
- **Custom effect types** (`lua/wc3/item_effects.lua`, loaded first in `campaign_main.lua`):
  `wc3_dodge`, `wc3_resistance`, and LotI's `bonus_attack` / `improve_bonus_attack`, which
  moved here from the stat builder. The engine re-applies them on every rebuild, so they
  survive level-ups, transforms and save/load.
- **LotI's stat builder is gone** (`loti/lua/stats.lua` deleted, ADR 0002 decision 20). It
  rebuilt every unit when placed, on turn refresh and after LotI changes, computing stats
  outside the unit's modifications. Its jobs now:
  - LotI items, item sets, penetration, magic/dodge/armour keys: WC3 items (above).
    LotI's AMLAs that used `*_penetrate=` keys (8 unit files, `amla.cfg`) were rewritten
    to `wc3_penetrate` effects.
  - `lua/wc3/unit_rules.lua`, on `unit placed`, `post advance`, and each side's turn refresh
    for units still missing them (units made without a placement event, e.g. plague):
    resistance caps on every unit (physical 80%, fire and cold 90%, arcane 70%, as hidden
    resistance abilities with `max_value`, which the engine applies last whatever the order
    of modifications; 1.18 `unit::resistance_against`); LotI's random legacy, same
    seeded pick (`base_seed` and the unit's hex, type, race and id, so clients agree without
    synced random); `awareness` once `awareness_dummy` is taken; the Elvish Assassin's
    execution attack (was a "pre stats update" WML hook); dropping LotI's hidden
    `Advancing<type>` types from `advances_to`. A placement that changes nothing marks itself
    undoable (1.18 makes every event handler block undo unless it says so), so recalls stay
    undoable.
  - Build-up abilities (latent wrath, resolve, elusiveness, precision, briskness) are set
    straight into a unit's abilities, which a rebuild drops; their intensities are mirrored
    in `wc3_buildup_<id>` unit variables and put back after a rebuild (`loti.restore_buildup`).
  - The item marks on the unit picture (sword, armour, orb overlays; the loyal icon for
    loyal artifacts): effects in each item's `[object]`.
  - **Tidy specials** (`wc3_tidy_specials`, `lua/wc3/item_effects.lua`): no attack lists a
    special twice. Same id: the strongest is kept; the engine already uses only the best
    value per id (1.18 `unit_abilities::effect`), so this only cleans what the attack
    shows. LotI's backstab variants have different ids and would multiply: only the
    strongest backstab is kept, as LotI's builder did. It runs from every item's `[object]`
    and from every shrine/gacha trait buff that adds a special (`config.lua`, after
    `shrine_buffs`); the engine applies advancements, then traits, then objects, so it sees
    everything added before it. 0.21.0 saves name it `wc3_best_backstab` (an alias). WC2
    artifacts no longer remove a special they add back (`tools/item_port.py`
    `drop_readded_specials`); real removals stay (marksman for the magical ring, deflect for
    parry, drains for the Bloodprice drain).
  - **Special names are unique** (`wc3_ui_catalogue` checks it): LotI's `parry_loti` is shown
    as "riposte" and `pierce_loti` as "pierce through" (`loti/utils/abilities.cfg`, ids
    unchanged, so LotI's events still find them); the port's `spell_suck` is "spell suck".
    Variants of one special (plague (Ghoul), lesser berserk (3)) may share a base name.
  - LotI books' `new_advancement id=X` (which unlocks an advancement tree) also records
    advancement X, as the tree's `require_amla` needs.
  - `[update_stats]` (still used by LotI's AMLA and respec WML) is now an engine rebuild
    keeping HP, moves and attacks left. `wesnoth.update_stats` is a no-op for LotI's dead
    item code.
  - Dropped: the "geared" trait (WC3 shows items itself), LotI's Items menu, ground-item
    pickup and victory collection, and their WC3 wrappers.
- **Change from LotI:** a bonus attack (e.g. the Nightprowler's fury) no longer inherits
  bonuses from LotI weapon items: it is copied before the builder applies them.
  `improve_bonus_attack` multiplies instead of adding (+30% then +20% is +56%).

### Tests

`python tools/run_tests.py [--userdata-dir DIR]` runs each `[test]` in `tests/` with
`wesnoth -u <id>` (headless, then replays the game to check it replays). `_main.cfg` defines
`LOAD_WC2` under the engine's `TEST` define, so tests see the add-on's units and Lua. A test
logs to a global variable (`userdata/persist/wc3_test.cfg`) that the runner prints, because
no engine log file appeared in these runs on Windows (with or without `--log-to-file`). The userdata dir must hold this
checkout as `data/add-ons/World_Conquest_III`: the normal one links master, so a worktree needs a
scratch userdata dir with a junction. `wc3_items_slice` covers the item system and LotI's
loading; `wc3_gui_smoke` builds every `gui/*.cfg` layout; `wc3_ui_*` drive one dialog each.

**Dialog tests.** Every WC3 dialog is shown through `ui.show` (`lua/wc3/ui/common.lua`).
With `ui.test_hook` set (tests only), the dialog is built and its preshow runs, the hook
checks widgets and drives the dialog through a `ctx` table, and the dialog closes at once;
a number returned by the hook acts as the button pressed. Two engine traps: an error that
escapes a GUI2 callback ends the whole test run with exit code 0 (so `ui.show` catches it
inside the callback and re-raises it, and the runner only counts a pass whose log ends
"all checks passed"); and widget properties such as `enabled` can't be read back, so
dialogs record what tests need in `ctx`. A listbox row must be a `toggle_panel`: a plain
`panel` row crashes the engine. Never set the text of a `scroll_label` inside a hidden box: once the window
has been drawn, a long text there can throw a bare "std::exception" (tests don't draw, so they miss it). Switch
the boxes first, then fill the one on show. Tests run at the start event and fire `unit placed` themselves where they need it.

## Technical notes

### Layout

| Path | Contents |
|---|---|
| `lua/wc3/` | WC3 systems: `items`, `item_effects`, `config`, `ai_director`, `enemy_scaling`, `poi`, `shop`, `upgrades`, `gacha_hero`, `unit_pool`, `placement`, `item_curses`, `burning`, `item_carryover`, `xp_bottle`, `war_chest`, `legendary`, `dawnbreakers`, `sync_check`, `retrain`, `migrations`, `final_boss`, `boss_landing`, `boss_roster`, `boss_scaling`, `run_start`, `profile`, `style`, `doctrines`, `veterans`, `unit_finder`, `debug_panel`, `dialog_utils` |
| `units/` | WC3 unit types (final bosses, phylactery) |
| `lua/campaign_main.lua` | Loads WC3 modules and LotI workarounds |
| `lua/campaign/`, `lua/game_mechanics/`, `lua/map/` | Forked WC2 code (scenario flow, invest, artifacts, map generation) |
| `resources/data/` | Artifacts, training, trait data |
| `era/factions/` | Faction definitions |
| `gui/` | Shop, gacha, merc and help dialogs |
| `tools/` | Dev scripts (not loaded by the game): `retag_saves.py`, `run_tests.py`, `item_score.py` (item points, `docs/item-audit/`), `item_port.py` (builds `wc3_items.cfg`), `preview_ui.py` |
| `tests/` | Unit-test scenarios, loaded only in test mode |

`lua/wc3/placement.lua` is the one place that decides where things appear next to a
leader (castle hexes first, then nearest free hex, deterministic order); items, gacha
heroes and shop heroes use it, and heroes fall back to the recall list if boxed in.

### Save/load and MP rejoin

Lua module state is lost on load and on MP rejoin (fresh Lua state). Anything that
changes behaviour later must live in WML variables and be rebuilt on `preload`:
fortification locations and pending reinforcements (`upgrades.lua`), AI director slots
and the Micro AI id counter (`ai_director.lua`), the assassin id counter
(`enemy_scaling.lua`) and boss state (`final_boss.lua`).

### Changing how the AI behaves
Each AI side runs a loop over a list of *candidate actions*: do the highest-scoring one that applies, then look again.
Default order (engine's `data/core/macros/ai_candidate_actions.cfg`): retreat injured 192000, spread poison 190000,
recruit 180000, leader to its goal 140000, leader to its keep 120000, attack 100000, healers 96000, heal 80000, villages 60000,
march on targets 20000, leader shares keep 10000, move to any enemy 1000. Within an action the engine's C++ picks the
move; an attack is worth roughly chance to kill x target value, minus expected losses x (1 - aggression).

What a mod can change. Use the first level that does the job: 1-3 leave the decisions to the AI, 4 and 6 script them.

| Level | How | Used in |
|---|---|---|
| 1. Settings ("aspects"), about 25 a side: aggression, caution, grouping, village_value, retreat_factor, leader_*, recruitment_* | `[ai]` in the side, or `modify_side`; a Lua function can supply the value (`engine=lua` facet) | `enemy_scaling.lua`, `side_definitions.lua` |
| 2. Goals and filters: targets, `protect_unit` / `protect_location`, `leader_goal`, `avoid`, who may attack whom (`attacks`) | `[goal]`, `modify_ai` facets, `lua_function` in filters | `boss_ai.lua` |
| 3. What a unit is worth as a target | the unit's own cost, set before each enemy turn | `target_value.lua` |
| 4. Micro AIs: guard, goto, patrol, escort, assassin, healer support, bottleneck | `[micro_ai]` | `ai_director.lua` |
| 5. The action list: add, delete, re-score | `modify_ai`, path `stage[main_loop].candidate_action[id]`; add without `[id]` | `boss_ai.lua` |
| 6. An action of our own | `[candidate_action] engine=lua` with evaluation and execution functions | nowhere yet |

Not possible: changing the C++ formulas (only their inputs, or replacing a whole action), or planning beyond the current turn.
The AI doesn't understand most custom effects, so they must work without it choosing them.

Traps:
- An action scored below 10000 finds the leader without moves (`leader shares keep` uses them up).
- `attacks` takes one filter for attackers and one for targets; it can't pair them. `boss_ai.lua` gets around it by
  letting the army act first.
- `leader_goal` on a hex an enemy stands on gives no path: aim next to it.
- A leader never marches on targets unless `leader_ignores_keep` is on, and then a fast one runs ahead of its army.

### Multiplayer sync safety

- All random calls use `mathx.random`, never `math.random`.
- Every `pairs()` loop whose order feeds randomness or state is sorted first (Lua's hash
  order differs between clients). Two such bugs were found and fixed: mercenary level
  selection and the boss army's spawn hexes.
- Every dialog that changes game state (gacha, shop, mercenary camp, debug panel) runs in
  `wesnoth.sync.evaluate_single` with the acting side, and gacha/shop/merc pass an AI
  fallback that declines, so an AI-controlled (e.g. disconnected) side never pops a
  dialog on another client.
- Return values from `evaluate_single` are flat tables of strings/numbers/booleans.
- Data that can differ per client never feeds synced randomness. The unit pool is built from
  each client's loaded unit types, so picks from it are rolled on the acting client and
  broadcast (`unit_pool.sync_ids`); the sync check warns players whose pool
  differs. Before 0.10.1 each client rolled on its own pool and bonus-point
  heroes came out as different units per player.
- No `os.time`, `os.clock`, `tostring(table)` or other client-local values in game logic.
- Strings are sorted with `lua/shared_utils/byte_order.lua` wherever the order feeds
  randomness: Lua's `<` and a plain `table.sort` use the C library's locale collation. Before
  0.22.1 the item drop roll, shop item offers, blacksmith melts, enemy scaling type pools, the
  debug random item, WC2's hero-list arrays and `world_conquest_data` merge order, and the AI
  director's tactic pick sorted that way (the tactic pick also summed float weights in
  `pairs()` order). The Wildcard's roll is broadcast like the unit pool
  (`wildcard.synced_roll`).
- GUI2: never refill a listbox from inside its own `on_modified` (the engine crashes with no
  Lua error; 1.18 has no GUI timer to defer it). The WoCopedia's link lists take turns
  instead.

### Neutral POI side

Ruin guardians live on a dedicated side with:
- `team_name = "wc2_enemy"` — allied with enemies so the AI doesn't waste turns on them
- `ai_algorithm = "idle_ai"` — they never move or attack; defence is automatic
- `wc3_is_neutral = true` side variable — identifies the side in code
- Excluded from the AI director, village capture, enemy scaling and recruit events

## Known issues & mod interactions

### LotI Era compatibility

**LotI is forked into `loti/`** (since 0.21.0, `docs/adr/0001-fork-loti-into-wc3.md`): the
upstream era repo (`rodolphecombe/loti-era` commit `ddd67d7`, whose code matches the 3.0.4a
add-on release) imported with `git subtree --squash`, so `git subtree pull --prefix=loti` can
still merge upstream. Edits to the fork are marked `WC3:` in comments. How it loads:

- `_main.cfg` includes `{./loti}`, which defines LotI's units, macros, terrain and two
  resources. Paths were rewritten from `~add-ons/LotI_Era/` to `~add-ons/World_Conquest_III/loti/`.
- `wc3_loti_lua` (LotI's `lua/main.lua`) is the first resource in every generated scenario
  (`lua/map/main.lua`), because WC3's Lua wraps LotI functions as it loads. Upstream ran it as
  a global preload script, which runs in every multiplayer game.
- `wc3_loti_events` (was `[modification] id=LotI_Era`) is loaded by the WC3 `[campaign]`;
  campaign resources are appended after the scenario's, where modification events went.
- `lua/wc3/loti_guard.lua`: with the separate LotI Modification enabled, every LotI event
  would run twice, so the game ends at start with a message (all clients share the
  modification list). With the add-on only installed, its preload script defines `loti` first
  and WC3's copy skips itself (`wc3_loti_addon_preloaded`), so nothing is wrapped twice while
  both copies match; that player gets a chat warning to remove it. Both copies' unit types
  load too, and the engine keeps whichever `[unit_type]` of an id it reads first (not checked
  which), so the add-on must be gone before the fork's units diverge (phase 2).
- WC3 code still checks `if loti`; it is always set now.
- Game Lua runs in strict mode (`data/lua/ilua.lua`, switched on in every kernel): reading a
  global nobody assigned raises an error. So the loader and `loti_guard.lua` test `loti` and
  `wc3_loti_addon_preloaded` with `rawget(_G, ...)`; before that fix the loader stopped at
  `if loti` and LotI's Lua never loaded (found by `tests/`, never shipped).

Several LotI behaviours
assume a standard campaign side layout and break in WC3's co-op structure. WC3 applies
runtime workarounds; none modify LotI's files.

| Issue | Root cause | WC3 workaround | File |
|---|---|---|---|
| `controller=` SSF warnings (~1700/session) | LotI used `controller=human` in `[filter_side]` blocks. Wesnoth 1.18 ignores `controller=` in SSFs **only in networked MP synced code** (`src/side_filter.cpp`), logging an error each time and matching every side; in single-player and hotseat it is applied | **Fixed in the fork (0.21.0).** Five filters (item pickup, gem cleanup, the placement and turn-refresh stat rebuilds, respec) were removed, so every game mode now does what networked MP did: these run for every side. The title event (`[not] controller=human`, which in networked MP matched nothing, so no unit got a title) now uses `[not] side=$wc3_human_sides`, a range WC3 sets per scenario (`lua/map/main.lua`), so non-player units get LotI titles. The unused `GOLD_CHEST` macro also uses `$wc3_human_sides` | `loti/utils/global_events.cfg`, `loti/utils/utils.cfg` (marked `WC3:`) |
| Knockback left killed units alive at negative HP | 1.18 fires `attack end` inside `unit_killed`, before the dying unit is erased, and erases it by its old hex: a unit knocked away then survived. | **Fixed in the fork (0.25.0):** `wml_actions.knockback` skips units at 0 HP or less; the preload repair (`migrations.lua`) removes any unit a save still has like that. Test `wc3_knockback` | `loti/lua/main.lua` (marked `WC3:`) |
| Player recruits get elite mods (reflect, temptation) | LotI's `DROPS` macro set `$enemy_sides` to its argument `1,2,...,12`, including the player sides | **Fixed in the fork (0.21.0):** LotI's own prestart event now lists every side that isn't a player (`side > wc2_player_count`) or WC3's neutral POI side; WC3's overwrite was removed. Same result as before | `loti/utils/global_events.cfg` (`DROPS_EXT`) |
| Item pickup dialog fires for AI units | LotI's `item_pick` event fired for every side | **Gone (0.21.0):** LotI's item system (pickup, menu, drops) is removed; WC3 items replace it | — |
| Lua errors in `die` handlers when an infected unit dies | LotI's zombie event (`name=die` with `status=infected`) re-fired `last breath` and `die` via `[fire_event]` with `[filter] find_in=unit` instead of `[primary_unit]`, so every die handler ran a second time with no unit | **Fixed in the fork (0.21.0):** both re-fires removed; the handler already runs inside the real `die`. WC3's `die` handlers keep their `x1` nil check as a defensive guard | `loti/utils/abilities_events.cfg`; guards in `artifacts.lua`, `promote_commander.lua`, `destruction.lua`, `final_boss.lua`, `legendary.lua` |
| Uncollected items lost on victory | LotI only auto-picked some ground items | **Gone (0.21.0)** with LotI's item system; WC3's own victory sweep gives ground items to their owner (*Enemy items and drops*) | `lua/wc3/item_drops.lua` |

### Base World Conquest coexistence

When both WC3 and the original World Conquest add-on are installed, several WML macros
are defined by both. WC3 adds `#undef` before each redefinition to suppress preprocessor
warnings: `ICON_THREE`, `ICON_FOUR`, `IMAGE_ONE`, `WC2_CAMPAIGN_NEW`, `WC2_SCENARIO_NEW`,
`WC_II_PAIR` (in `_main.cfg` and `scenarios/WC_II_scenario.cfg`), and
`WCT_CHANCE_ARCANE_BOOST` (in `resources/data/training.cfg`).

### Accepted quirks

- **Four-player defeat.** In 4-player games one leader may die without ending the
  scenario (inherited from WC2). That player skips the gacha and shop.
- **Shop and ruins can drop player-restricted WC2 items** (Root of the Elder Wose,
  Stormbringer, Sylph Bow). Invest respects the restriction; this is accepted.
- **Bloodprice on turn 1** costs 4 HP with no healing to offset it, because the engine
  skips start-of-turn healing on a side's first turn.
- **Attack preview** for adjacency-based specials (pack hunter, duelist, backstab) is
  computed before the attacker moves, so the preview numbers can differ from the real
  fight.

- **Deserter advancement prompt.** WC2's starting deserter hero is advanced by scenario
  (`wc2_heroes.place`); with LotI's extra advancement options the player may be asked to
  pick one. It is a unit they keep, so the choice is accepted. (The bonus-point trainer,
  which only appears briefly, is no longer advanced since 0.10.1.)

## Open items

- Deferred design: a story-driven unit mechanic.
- Deferred bug, likely base WC2 or the engine: a player keep with a short castle. A 2p
  scenario 1 map (0.23.0) gave player 2 two castle hexes instead of four; the engine's
  generator places castle_size − 1 (4) around every keep, so a later step overwrote two with
  Hh^Fmw. WC3's map generation is base WC2's apart from resource ids, side setup,
  scenario 5's ending and two limits that stop map 5 crashing (`default_generate_map` in
  `lua/map/generator/utilities.lua`, 0.33), so the cause is upstream; not found. A guarantee was written and
  dropped: fix it at the cause. (The bonus-point artifact report is closed: those items go
  straight to the stash since 0.21.0.)
