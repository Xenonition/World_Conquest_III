# Changelog

## 0.40.0 — 2027-01-03

- **Village Levy** is simpler and stronger: recruit at any empty village you own, as many units as you can pay for, even next
  to an enemy. Nobody has to start the turn there any more. You buy it once, and it costs 200 gold (it was 100).
- **Cannon**: the unit it shoots also gets 3 more moves for that turn. You can only buy one; if you had more, one is left.
- New **Your army** button in Invest, the Shop and the Trading Post: your stash and all your units, recall list included, with
  the items they wear and their free slots. With an item selected, the units that can use it come first and the others say why
  they can't.
- Fixed: with some versions of the prices and item data, every player would have been told that their game differs from the
  others', although it was the same.

## 0.39.1 — 2027-01-02

- The Mercenary Camp, the Trading Post and Prepare your run have a **WoCopedia** button too. It opens at the unit, item or
  Doctrine you have selected; close it and you are back where you were, with your picks kept.

## 0.39.0 — 2027-01-02

Three things that make merfolk, nagas and slow units more useful. All are first versions: tell us how they play.

- **Fords** in new maps: ponds beside some villages, short inlets from the sea and small pools on the way to the enemy,
  different every time. Land units treat a ford as grass. Merfolk and nagas get 60% defense there.
- New shop upgrade **Cannon** (80 gold): a castle hex on every map. A unit that starts its turn on it flies for that turn.
  Not for leaders.
- New shop upgrade **Village Levy** (100 gold): recruit at a village. Start a turn with a unit on a village you own, move it
  off and right-click the village. Once a turn per purchase, and not with an enemy within 3 hexes.
- The WoCopedia's Game mechanics explain all three.
- New pictures: most shop upgrades, the Guarded Hoard, Trading Post, Ancient Shrine and Trade Caravan, and in the WoCopedia
  one for each legacy, kind of shrine buff and mechanics page.
- Shop castle hexes are no longer placed outside the map when a castle is at its edge.

## 0.38.0 — 2027-01-02

- Invest, Build a Hero and the Shop have a **WoCopedia** button. It opens at the item, hero, training or bonus you have
  selected; close it and you are back where you were, with your picks, purchases and rolled hero kept.

## 0.37.0 — 2026-12-31

- The Blacksmith can be bought more than once. The first gives the smith hex and 4 smith charges per map (it was 6), each
  further one 3 more charges per map, for 50 gold, then 80, 128 and so on.

## 0.36.0 — 2026-12-31

- Blacksmith: new **Fuse**. Put in 3 weapons or gear from your stash and get 1 random one, usually better than any of them if
  they are about equally good. You can't steer it towards one item.
- Blacksmith: Melt, Fuse and Scrap now each use a **smith charge**, 6 per map. Melt had 4 of its own and Scrap was free.
- Fixed the WoCopedia sometimes closing with a "std::exception" error when you click an entry with a long text.
- Invest is one window: choose both offers there and press Done, instead of one window after the other. You can put a choice
  back before you confirm. The rule is the same: two offers of different kinds.
- "Prepare your run" no longer starts with your last Doctrine and Tenets chosen. They are marked "Last time" instead.
- Books that teach something (The Fencer's Study, Tome of Bards and 13 more) now list the upgrades they add after the unit's
  last level, with numbers, wherever items are described. They only said "Teaches: Quick mastery of fencing". The WoCopedia's
  upgrades after the last level also give the numbers of extra attacks and the specials of new ones.
- Item cards say more, and 27 no longer show a wrong number (the effects were right, the text wasn't):
  - Devastating blow, absorbs and suck give the item's own strength. They said 5%, 3 HP and 1 HP on every item. Shield, absorb and
    Deathaura had the same mistake in the WoCopedia.
  - Extra attacks give their damage, type and specials, new attacks their specials, and both say when they only work on
    your own attack.
  - Items not every unit can use say what they need, before you try them on.
  - Potion of Vitality says it heals fully, and lightning damage that no unit resists it.
  - Lawful, chaotic, royalty and one aura are explained once instead of up to three times.
- Long descriptions no longer lose the end of a line behind the scroll bar.

## 0.35.0 — 2026-12-30

- Campaigns can now build on each other. Three new checkboxes in Create Game, under Custom Options, each off until the host
  ticks it. When map 1 opens, every player picks in one window at the same time, one tab for each:
  - **Doctrines:** 1 Doctrine and up to 2 Tenets, kept for the whole campaign. Each helps one way of playing and costs you in
    another. You choose from 3 Doctrines (of 6) and 6 Tenets (of 12), based on how you played your last three runs.
  - **Heirlooms:** bring 1 item you had at the end of your last run.
  - **Veterans:** bring 1 survivor of your last run, back at level 1. It keeps its name, hero status, traits, training and
    up to 3 shrine or Build a Hero bonuses of your choice, and leaves its levels, advancements and items.
- How you play is recorded in every campaign, on your own computer, also with the boxes off. A run counts from the first
  map you win. A campaign already under way starts recording on its next map.
- The WoCopedia lists all Doctrines and Tenets; your own are also in the Invest window's summary.
- Fixed "Always pick up without asking" being forgotten: the setting was never saved, in this mod or in World Conquest II.

## 0.34.0 — 2026-12-30

- Items rescored, which changes prices and how often they turn up on each map. Items that slow, poison or burn were
  priced too low and cost more; items that heal every turn cost less, so they pay off without wounded units
  next to the healer all the time. Effects are unchanged.
- The final boss marches with its army. It used to stay at its camp, alone after a few turns and easy to
  assassinate. It keeps to where most of its army is, attacks only what comes close to the army or to itself, and
  goes for your nearest leader once the army is nearly gone. A boss that already landed keeps its old behaviour.
- Fixed the game rarely crashing while it made map 4, for the same reason as map 5 in 0.33.0. Map 4 also gets fewer rivers now.

## 0.33.0 — 2026-12-29

- The final boss leads a coalition: a random army from every faction, where it used to be only undead, drakes or
  loyalists.
- That army is bought with a share of what your units on the map are worth (cost, items and buffs):
  75% on Lieutenant. Two thirds buys units, up to 45, and one third random items for the boss and its
  army, which can drop. This replaces the fixed army sizes, the free buffs on every unit and the boss's bonus HP.
- Fixed a Lua error on screen after every unit move, in 0.30.0 to 0.32.0. It also stopped enemy leaders and
  commanders that had just walked back from holding their position in that same turn.
- Fixed the game crashing about 1 time in 6 while it made map 5. Those maps now have about half the rivers and
  lakes they had, except the classic type, which stays about the same.
- Fixed enemies with a themed castle never getting their pet, an error inherited from World Conquest II.

## 0.32.0 — 2026-12-29

- Enemies now go for your valuable units. The AI used to see a hero in full gear as worth the same as a
  fresh recruit, and your leader as just another unit. Items, shrine and gacha buffs and being the leader now
  count, as far as it has a real chance to kill. Protect exposed heroes.
- Enemies make fewer bad trades for cheap units: their aggression is 0.1 to 0.5 (was 0.1 to 0.8). A map
  already started keeps its old values.

## 0.31.0 — 2026-12-29

- Enemy commanders stay within 2 hexes of the keep, ready to take over when the leader dies. They only
  attack enemies that come that close, and walk back if they are further away.

## 0.30.0 — 2026-12-29

- Fixed: heroes in the gacha, shop, invest and at bonus points, and mercenaries, came from a small part
  of the units they should. On one saved map 4, 29 of 97 level 2 types and 17 of 87 level 3 types could
  appear. All of them can now, so expect much more variety.
- Heroes and mercenaries that can never reach level 3 (Caribe, Giant Scorpion, Gryphon Rider, Young Ogre
  and the like) come up a fifth as often as the others.
- Enemy leaders stay on their keep. They used to walk out for a likely kill, however cautious, and
  then died there or stood outside with gold they couldn't spend. They recruit, and fight whatever comes next to
  them. The final boss still moves.
- Fixed: a Lua error on turn 2, and a missing supply village, when an enemy leader had left its keep.
- The game now warns in the chat when players run different versions of the mod or its data, on every
  player's turn, and says what differs.
- Debug panel rebuilt: it stays open after each action, can act on any side, and has a search box on every
  page. Items show their card and points, and can be given, put on a unit or dropped. Unit changes take any
  amount, and "Undo all" removes them. New: place any unit, set the turn and turn limit, send a Dawnbreakers
  wave, make a unit legendary, see item drop chances by turn, remove upgrades.
- Fixed: the debug panel's "Unit overlays" could put co-op games out of sync. Labels on the map replace it.

## 0.29.0 — 2026-12-29

- All 479 items have new hidden point values, which set their price, how often they appear, which
  ones enemies carry and what the blacksmith forges. No item's effects changed. Each item is now
  tried out on the game's own units, where the old values were fixed costs that ignored how strong
  an effect really is. Prices on average stay the same, but many items move:
  - Consumables were barely scored before. Potion of Authority costs 133 gold (was 56) and is rare on
    early maps; Spirits of a Madman's Alacrity, Potion of Speed and Potion of the Northern Winds
    cost more too, Potion of Mundanity less. Books are priced by what they teach, not all the same.
  - Weapons that burn, poison, drain or add strikes, and auras that weaken enemies, cost more.
    Staffs, bows and crossbows that only add damage cost less.

- Blacksmith: only your stash and the selected item now. After a melt the new item is on top of the
  list and already selected, so you can melt it again right away. Items that can't be melted are
  listed in grey and say why when you select them.
- Blacksmith: new "Scrap" button turns any item in your stash, potions and books included, into gold:
  a quarter of its shop price. It doesn't use up a melt.

## 0.28.0 — 2026-12-29

- Shop: rebuilt, with 6 items, 6 heroes and 3 trainings on offer (was 5, 2 and 2). Heroes show
  their stats, attacks and abilities; trainings show each chance now and after; the discount says
  why you got it; "Undo last" takes back a purchase until you close the shop.
- Unit finder: lists all your units with HP and XP bars. One search box covers names, types,
  abilities, traits and items; click HP, XP or Moves to sort.
- Blacksmith: what you destroy and what you get are side by side, and a melt shows the new item's
  full card, not just its name.
- WoCopedia: every entry can be reached (lists used to stop at 150) in pages of 100, items can be
  filtered by kind, and long lists of links by type. Fixed: abilities that come in several
  strengths shared one page, so regenerates could show an item's +4 instead of 8 HP, and an entry's
  only link couldn't be clicked.
- Objectives: "Map 3 of 5" instead of an internal name, the last turn, each enemy's army and
  leader, and hints about Dawnbreakers, falling item drops, winning early and training. New
  save files are named "WC3-2-Map 3 of 5" and so on.
- Item pickup says where the item goes and where to turn the question back on. "Send to player" shows the
  player's name and leader.
- Item cards say "+3% all resistances" instead of listing six equal ones.
- Jester's Bells: no longer lowers resistances, and gives skirmisher as well as diversion. Worth 20
  points (was -14), so 60 gold in the shop. Bells already worn are updated when a save loads.

## 0.27.0 — 2026-12-29

- Mercenary camp: the three units are a list on the left, and the selected one is explained on the
  right: stats, attacks, and what each ability and weapon special does (it showed only attack
  numbers). The trading post, already laid out this way, gets the same larger detail pane,
  and so do invest and the hero gacha.
- Items screen: new layout. The unit and its slots are across the top, your stash is on the left, and the
  equipped item and the selected stash item are side by side, so you can compare them. It picks
  the most similar equipped item by itself until you click a slot. When all slots are full, the
  button names the item it replaces and warns that it will be destroyed; the separate "replace
  which item?" question is gone.
- Fixed: the WoCopedia's training pages kept showing the level you had when you first opened them on
  a map (Melee level 1 after reaching level 2). Only the display was wrong; recruits got the
  right training.
- Training pages: a new "Your training" page lists everything your recruits get now, each
  training shows its level in the list ("Level 2 of 3"), and your level is marked on its page.
  "Team bonuses" in invest also says what each training level gives.

## 0.26.0 — 2026-12-28

- The final boss no longer waits in an arena at the map centre. When the last enemy leader falls
  you get a warning; before your next turn the boss and its whole army land together at a random
  stretch of map edge, at least 12 hexes from your units where possible, and act at once. If
  there is open sea they come by ship. Before, players could camp outside the arena and kill the boss
  before the units arriving from the map edges reached the fight. The army is also fully
  aggressive now: it ignores its own losses and doesn't go out of its way for villages.
- Enemy items: 15% of enemy recruits carry one on every map (was 10% on map 1 up to 30% on map
  5; later maps already have more enemies). The chance that a carrier drops an item now falls
  with the turn number, from 49% on turn 1 to 30% on turn 12 and 20% on turn 20, never below 10%
  (was always 50%), so stalling to farm items pays less.

## 0.25.0 — 2026-12-28

- Fixed: a unit killed by a knockback attack was knocked back instead and stayed alive at
  -1 HP. It now dies. Units left at 0 HP or less in a save are removed when it loads.

- Shorter, number-first text. Every ability and weapon special has a one-line summary in
  numbers ("regenerates — Heals 8 HP a turn, cures poison", "backstab — Offense: ×2 damage
  with an ally behind the target"), shown on item cards (so invest and shop items now say
  what their specials do), in the gacha and on WoCopedia pages; the full description stays
  on the ability's own WoCopedia page. AMLA and legacy steps are listed as stat changes
  ("+5% pierce/impact resistance", "Defence +2% on all terrain"), and the rules pages and
  some card lines are shorter ("Dodge +5%", "Fearless", "Loyal (no upkeep)").
- Weapons no longer ask which attack: a melee weapon boosts every non-magic melee attack, a
  ranged one every non-magic ranged attack, a legendary one all non-magic attacks. Before,
  the bonus sat on one attack by name and silently stopped working when a level-up renamed
  that attack (a Thug's club becomes a Bandit's mace) or the item that added it was
  removed; the choice also listed some attacks twice. Weapons already equipped are
  converted when a save is loaded.

## 0.24.0 — 2026-12-28

- WoCopedia: a max-level unit's page lists what it can pick after its last level (its AMLAs:
  the unit's own, LotI's generic ones for units without them, and its legacy). A new
  Legacies category shows each of LotI's twelve legacies step by step. Options only a book
  unlocks are left to the book's card.
- Gacha: the list is the hero and its bonuses, nothing else, so each ability or special is
  explained once (the hero's own on the hero row, a bonus's on that bonus). A bonus that
  gives something the hero already has says so ("already has regenerates").
- Fixed: Pyromancer's Ring with the Pyromancer's Sword gave a 0-4 fireball; it is 11-4 as in
  LotI (the port had read its damage as a +11% bonus to other attacks).

## 0.23.0 — 2026-12-28

- Multiplayer: closed possible out-of-sync causes. Some random picks sorted their options
  in an order that depends on each computer's language settings: item drops, shop items,
  blacksmith melts, enemy reinforcements, the AI's choice of tactic and WC2's hero lists.
  The Wildcard's recruit roll is now made on one computer and shared.
- The Coil and Monsters faction files are deleted (unused since the gacha release).
- Item rolls scale with the campaign: enemy items and quest rewards favour cheap items early
  and dear ones late.
- Guarded Hoards, caravans and bonus points now give any item (books and potions included),
  not just the 40 WC2 artifacts.
- Forbidden grimoire, Tome of secrets, Trolls blood potion, Holy water and Melange are now
  consumables: used once, no slot, like LotI's books and potions.
- Item cards: an ability an item swaps out reads "Replaces darkness, if the unit has it"
  instead of a red "Loses ability".
- Items are items: WC2 artifacts are no longer offered separately. The shop lists 5 items
  from the whole catalogue, and invest offers 5 fresh items each scenario (was a list of WC2
  artifacts), both scaled to the campaign like drops.
- Mercenary camps charge full price, and the unit you hire is now a hero (heroic trait and
  hero traits, like invest heroes).
- WC2 artifacts' "makes the holder loyal" is now an ordinary effect of those items, listed on
  their card.
- Every player starts the campaign with 2 random items in their stash.
- New point of interest, the **Trading Post**: three items for sale; buy one and it packs up.
- Build a Hero and Invest have the new look: one list with the selected line explained.
  Build a Hero lists the hero's bonuses, abilities and weapon specials and says what each
  does; invest explains heroes the same way.
- The Wildcard: its leader is always random (the lobby shows "Random leader"), and three of
  its eight recruit slots are a single unit instead of a pair.

## 0.22.0 — 2026-12-27

- New faction **The Wildcard**: your recruits are rolled when the campaign starts. Two each
  of healer, flier, cavalry, mage, specialist, archer, tank and fighter, picked from every
  other faction's level 0-1 recruits, so every run plays differently and always has a
  healer. The leader is any faction's leader; heroes come from every faction. The
  WoCopedia's Factions entry shows your roll.
- Item cards no longer say an artifact "loses" a special it then adds (14 artifacts, e.g.
  the Assassin's Ring: it only makes sure an attack never gets backstab twice).
- An attack never lists the same special twice, from items, shrine or gacha buffs alike.
  Combat numbers are unchanged (the game already used only the best copy).
- Fixed a Lua error on enemy turns when the leader's guard picked between units with
  equal HP (since 0.20.1).
- Weapon specials that shared a name with a different special are renamed: LotI's "parry"
  (hits back when the enemy misses) is now **riposte**, so **parry** is only the Parrying
  Dagger's lower enemy chance to hit; LotI's "pierce" (also hurts the enemy behind) is
  **pierce through**; magic-attack suck is **spell suck**. Only names changed.
- Fixed a crash when clicking a Related entry in the WoCopedia.
- The Rainbow is removed; The Wildcard replaces it. A campaign already started with it
  plays on, but its recruit-info dialog no longer knows the faction.

## 0.21.0 — 2026-12-27

- The invest screen and the shop show artifacts with the same item card as every other
  item, and the shop no longer offers artifacts meant only for enemies.
- LotI's stat builder is gone: units are built by the game itself, so items, level-ups and
  loading a save can no longer drop a unit's bonuses. Units keep LotI's resistance caps,
  random legacy and build-up abilities. LotI's Items menu and its "geared" trait are gone
  (use WC3's item screens).
- The add-on is now called World_Conquest_III (it was wc2-extras). Delete the old
  `wc2-extras` folder from your add-ons and install the new one.

- LotI is now built into World Conquest III. Switch off the LotI Modification in the lobby
  and remove the LotI_Era add-on; WC3 stops with a message if the modification is on, and
  warns if the add-on is still installed. Everything LotI does plays as it did online.
- LotI now behaves the same in single-player and hotseat as in online games. Before, some
  LotI rules applied only to human players offline but to every side online.
- Enemy units now get LotI titles in online games too (before, only offline).
- Fewer errors in the game log: about 1700 per session came from LotI's side filters, and
  an infected unit's death no longer runs every death script a second time.
- LotI's bonus attacks (such as the Nightprowler's fury) no longer gain bonuses from LotI
  weapon items: the new item system builds them differently, and LotI items are on their way
  out.
- New Items screen: right-click one of your units and pick "Items..." to see its item
  slots, equip items from your stash, use books, send items to another player, and choose
  which attacks the unit counter-attacks with. Item cards list exactly what each item does.
- The shop is split into tabs (Items, Training, Heroes, Upgrades) and also sells new-style
  items, which go to your stash.
- The unit finder is one screen: search by ability, trait or item, sort by XP, HP or moves
  left, then "Go to" the unit.
- New shop upgrade, the Blacksmith (buy once): a blacksmith hex by your keep on every map.
  Right-click it to melt up to 4 items per map; each becomes a random item of lower
  quality. Items already at the lowest quality can't be melted.
- The mercenary camp shows its three offers side by side.
- Invest shows which of your two picks you're on, and what you took first.
- All of LotI's items (439 of them) are now new-style items, with LotI's own names, looks
  and effects at Normal-difficulty strength. Any item fits any slot. Weapon items boost
  the one attack you pick; other items' damage bonuses never touch magic attacks, and
  magic bonuses only touch them. Matching items still give set bonuses. The nine strongest
  items were toned down, and the 17 items that existed twice are now one each. Devastating
  blow, which never worked in LotI's era, now works.
- World Conquest's artifacts are new-style items too: invest, bonus points, caravans, hoards
  and the shop put them in your stash, and you equip them like any item. Each still makes
  its holder loyal.
- Enemies now carry items: any recruited enemy may carry one or more (more often, and
  stronger ones, on later maps), and it fights with them. When a carrier dies, it has a 50%
  chance to drop one of its items. Enemies no longer get one World Conquest artifact per
  side, and enemies without items no longer drop anything. Step on a dropped item to pick
  it up into your stash; right-click it to see what it does. Items still on the
  ground at victory go to the player who made the kill. Your own units no longer drop
  items when they die, and gems no longer drop. The shop sells new-style items instead of
  LotI's.
- The WoCopedia is now a searchable catalogue: rules, every item, unit, ability, weapon
  special, training, shrine buff and faction, with one search box across all of them
  (names and descriptions). Each entry lists related entries you can click: a unit's
  abilities and specials and what it advances to, an ability's units and the items that
  give it. Back returns to the previous entry, and a unit can open its page in Wesnoth's
  own help. Settings moved into it too.
- Saves from 0.20.x and earlier don't carry over: finish runs in progress on 0.20.1 (keep
  the LotI_Era add-on installed for them).

## 0.20.1 — 2026-12-27

- Enemy leaders are harder to assassinate. They are less eager to leave their keep to
  fight, and every enemy leader now always has two of its toughest units guarding it
  (replaced when killed), instead of only sometimes.

## 0.20.0 — 2026-12-01

- Enemies start each map with more gold, and the gap grows map by map: on Lieutenant about
  405 / 450 / 495 / 540 / 635 on maps 1–5 (was 375 / 390 / 405 / 420 / 485). Other
  difficulties scale the same way.

## 0.19.1 — 2026-11-28

- Fixed Lua error messages (from the final boss, legend, item-drop, commander and terrain
  scripts) when a LotI infected unit turns into a zombie. LotI re-announces the death without
  saying which unit died, and those scripts now ignore that echo; the real death was already
  handled.

## 0.19.0 — 2026-11-22

- **Every enemy leader is now legendary** from map 2 (was one per map). Legends no longer
  drop an artifact, and they're no longer pushed to leave their keep and fight, so they stop
  getting picked off. A map already in progress keeps its single legend.
- Enemies can recruit more kinds of higher-level units: up to 6 level-2 and 4 level-3 types
  on later maps (was 3 and 2), and a level-4 type on map 5 where the faction has one.
- Dawnbreakers arrive from 60% of the turn limit on maps 2–5 (turn 18 of 30, for example);
  map 1 keeps 70%.

## 0.18.0 — 2026-11-21

- New faction **The Outriders**, built for speed: Cavalryman / Wolf Rider, Dune Rider /
  Elvish Scout, Horseman / Gryphon Rider, Drake Glider / Saurian Skirmisher, Ghost / Skeleton
  Rider, Falcon / Vampire Bat, Elvish Shaman / Saurian Augur and Mage / Dark Adept. Leaders:
  Dragoon, Elvish Rider, Goblin Knight, Gryphon Master or Dune Sunderer. Its heavy line units
  (Heavy Infantryman, Troll Whelp, dwarves…) come only as heroes, deserters and commanders.
- **Dawnbreakers** now fight as their own side (shown as "Dawnbreakers") instead of joining the
  enemy they rescue, so the enemy's AI can no longer hold them back. They don't take villages.
- Dawnbreakers start arriving at 70% of the map's turn limit (turn 18 of 25, for example)
  instead of turn 8, and their chat message no longer quotes your share of the villages.
- **Ancient Ruins are now Guarded Hoards:** the guardian stands on the hoard from the start of
  the map. Kill it and its gold or artifact is yours, with no visit needed. Ruins already on
  the map in a saved game work the old way until that map ends.
- Removed the neutral creeps (wolves, bats, scorpions…) scattered over each map: they never
  moved and nobody had a reason to fight them.

## 0.17.0 — 2026-11-21

- **War chest** now pays on the income you would have if you took every village you don't hold
  yet (your income plus an even share of the rest), at 40% instead of 60% per turn left. Grabbing
  the last villages before finishing no longer pays; a team holding two thirds of the map gets
  about the same as before.
- Fixed: spending war chest gold in the shop lowered every player's carryover gold. War chest
  gold is now ordinary gold and counts toward carryover like the rest.
- **Ancient Ruins** now raise a single guardian instead of 1–4 ambushers, and the reward (gold or
  an artifact) comes when the guardian dies — no walking back to the ruins. The player who lands
  the kill gets it.
- **Ancient Shrines** no longer have guards.
- **Thunder Maul** and WC2's **Azure pearl** no longer turn up anywhere (shop, ruins, caravans,
  legends, bonus points, enemies, invest), replaced by the two new items below. Units already carrying one
  keep it. Ruins, caravans and legendary leaders now roll only from items that can still drop.
- With LotI loaded, the shop also offers three LotI items (from LotI's normal drop pool) at
  the artifact price. Bought items go to the shared item storage, ready to equip.
- New item **Mender's Ankh**: at the start of your turn it heals one random wounded unit next
  to the bearer for 16 HP (after normal healing, stacking with healers).
- New item **Deadeye Quiver**: ranged attacks get +1 strike and +25% damage, but the bearer
  loses its melee attacks.
- **Dawnbreakers** replace hardened reinforcements: from turn 8, every 3 turns, near-legendary
  enemy units march in from the map edge to rescue the enemy side holding the fewest villages.
  They are leader-level units from that faction's leader list with the "dawnbreaker" trait
  (+25% HP, +25% damage, +2 moves, no upkeep) and a legendary affix, but drop no artifact. The more
  villages you hold, the bigger the force: 1 below 50%, 2 below 75%, 3 (with two affixes)
  above. Enemy recruits no longer get stronger as turns pass.
- Fixed enemy leaders that couldn't move (0 max moves). WC2 creates them immobile; LotI's
  stat rebuild happened to restore their moves, but only in networked multiplayer, so in
  single-player or hotseat games they stayed on their keep. Enemy leaders now always have their
  normal moves.

## 0.16.0 — 2026-11-03

- **War chest:** winning a map pays each player 60% of their income for every turn left, before
  the gacha and shop, shown in chat. Keeping a beaten enemy alive to farm used to out-earn
  finishing; now finishing pays nearly as much gold, plus the discount and XP bottle.
- **Hardened reinforcements** replace the rout: enemy units recruited later in a map get extra
  HP and damage (+2% at turn 8, +18% at 12, +50% at 16, up to +100%), announced in chat
  from +10%. They give the same XP, so late enemies stop being worth farming. The rout (a
  beaten enemy's income cut off) could be dodged by leaving the enemy one more village or unit.
- Enemy income now grows 20% per map instead of 15%, to keep up with the war chest.

## 0.15.1 — 2026-11-02

- Fixed the invest menu's "View Current Bonuses" entry showing no icon (it pointed at an image
  that doesn't exist in 1.18).
- The Rainbow: Mage / Dark Adept replace Sergeant / Orcish Leader, so the faction has a
  magic-attack pair instead of two leadership units. Sergeant and Orcish Leader move to its hero
  list (and Mage and Dark Adept out of it).
- The Rainbow gets an eighth pair, Dwarvish Fighter / Dune Soldier, as its regular infantry.

## 0.15.0 — 2026-11-02

- New permanent upgrade **Quartermaster** (35 gold): recalling costs 3 gold less per purchase,
  down to 5. It replaces Scout Network; Scout Networks you already own become Quartermasters.
  It applies to the next map's recalls straight away.
- Removed the Magnoshutadt and The Swarm factions.
- New faction **The Rainbow**: one unit from every faction in seven cross-faction pairs —
  Elvish Shaman / Dune Herbalist, Raven / Falcon, Skeleton Rider / Gryphon Rider, Walking
  Corpse / Peasant, Sergeant / Orcish Leader, Heavy Infantryman / Troll Whelp and Drake Burner
  / Elvish Archer. Leaders: Lieutenant, Elvish Druid, Orcish Warrior, Drake Flare, Dwarvish
  Steelclad or Troll. Its heroes, deserters and commanders also come from every faction.

## 0.14.4 — 2026-11-02

- The final boss now scales with difficulty: Lieutenant is unchanged; boss HP / damage is
  −20% / −10% on Peasant, −10% HP on Sergeant, +15% / +10% on General, +30% / +15% on Grand
  Marshal and +50% / +25% on Nightmare. Escorts get one shrine buff fewer on Peasant and one
  more on Grand Marshal and Nightmare. The narrator line at the boss's arrival names it, and a
  revived Lich keeps it. Before, the boss ignored difficulty, which elsewhere works mostly through
  enemy gold and training, neither of which reaches the boss.
- The final boss's bonus HP now comes from your best units instead of your kill count: +10%
  per point of the key-unit score above 4 (the score that already sets escort buffs), up to
  +60%. Kills used to give +5% per 50 (up to +100%), which made the boss tougher for slower
  parties and easier for ones that steamrolled. Kills are still counted for the narrator line.

## 0.14.3 — 2026-10-30

- A legendary leader's affixes are now traits shown beside "legendary" in the unit's traits
  (e.g. "legendary, ironclad, venomous"), with what each one gives in its tooltip. Since
  0.14.0 dropped the affix titles from the leader's name, they were only named in the
  narrator line and objectives. Ability parts no longer show as separate traits
  ("steadfast"): they are part of the affix.

## 0.14.2 — 2026-10-29

- The seven mainline trait bonuses (strong, quick, resilient, intelligent, healthy, fearless,
  loyal) no longer roll from shrines, the gacha or boss escorts: units already have their own
  traits. They are set to weight 0 rather than removed, so existing gacha heroes keep theirs.
- Debug: a per-side "Gacha Pick Hero/Bonuses" toggle in the debug menu (saved like the 100%
  discount). With it on, the gacha has a Pick button to choose the hero type and any bonuses
  from the shrine pool, including ones the unit couldn't normally roll.
- Enemy base income grows 15% per map after the first (`config.enemy_income_growth_pct`):
  for 3 players on Normal it is 36 / 42 / 47 / 53 / 58 gold per turn on maps 1–5, where it
  used to stay at 36. Start gold is unchanged.
- Fixed legendary leaders' +2 moves not applying (a Dwarvish Sentinel legend had 4 moves):
  LotI rebuilds units from their type and modifications, which threw away the directly set
  moves. The bonus is now part of the legendary trait, so it adds 2 to the type's moves.

## 0.14.1 — 2026-10-28

- Early-finish discount is an S-curve, 90 × t² ÷ (t² + 144) % for t turns left: 5% at 3
  turns left, 13% at 5, 36% at 10, 54% at 15, 66% at 20, 77% at 30, approaching 90%. It was
  3% per turn left, capped at 50%, so narrow wins now earn a little less and fast wins much more.

## 0.14.0 — 2026-10-28

- Gacha heroes are cheaper: 25 + 10 gold per map won (35 / 45 / 55 / 65), was 50 + 12
  (62 / 74 / 86 / 98). Rerolls are unchanged, so buying a decent roll beats rerolling.
- Trade caravan artifacts are dropped next to your leader (free castle hex first) instead of
  being equipped on the leader, so you choose who carries them.
- Legendary leaders lose the heroic trait, get 2 moves (other enemy leaders have none), and
  their side's AI sends the leader out to fight more readily (leader aggression at least 1.0).
- Legendary leaders no longer add "the Ironclad" etc. to their name, which stacked with
  LotI's leader title ("Alajaih the Ironclad the Enlightened Annihilator"). The affix names
  are listed in the announcement and objectives instead.

## 0.13.1 — 2026-10-27

- XP bottle rebalanced (was 8 XP per turn left, max 120): XP = M × turns left ÷ (turns left
  + 15), so it flattens out instead of hitting a cap, and the ceiling M grows with the map
  won: 60 / 90 / 120 / 150. Winning map 2 with 14 turns left gives 43 XP.
- Invested items are placed like other deliveries (free castle hex first) instead of always
  on the hex below the leader, which could be off the map, impassable or already taken.
- Code: invest, shop, item carryover and XP bottle deliveries share one placement path
  (`placement.lua`).

## 0.13.0 — 2026-10-27

- **Rout:** from turn 3, an enemy side down to its leader alone with at most one village
  loses its gold and income for the rest of the map, so it stops recruiting units to farm.
- **XP bottle:** finishing early leaves a bottle by your leader on the next map, worth 8 XP
  per turn left (max 120). Only your units can drink it; it is lost if not drunk that map.
- **Legendary leaders:** from scenario 2, one enemy leader per map gets the legendary trait
  (+25% HP, +25% damage on all attacks, a laurel),
  a title and 1–2 affixes (Ironclad, Colossal, Forcebound, Unyielding, Bloodsworn, Warlord,
  Shadowborn, Venomous). Killing it drops an artifact.

## 0.12.0 — 2026-10-27

- Seven more filler buffs in the shrine pool (77 total): +4 melee or ranged damage, +32 HP,
  +4 movement, +50% XP bonus, +20% all resistances, +10% defense everywhere.

## 0.11.0 — 2026-10-26

- Shrine buff pool grows from 41 to 70 buffs (shared with gacha and the boss escorts):
  - Filler: +3 melee or ranged damage, +24 HP, +10% all resistances, +5% defense everywhere,
    +40% XP bonus.
  - Traits: strong, quick, resilient, intelligent, healthy, fearless, loyal.
  - Mainline abilities few units have: stun, absorb, deflect, arcane edge, concealment, burrow,
    diversion, regenerates +4.
  - WC2's item and training abilities: distract, tenacity, banner, forcefield, darkness,
    corruption, fury, disengage.
- Shrines, Build a Hero and boss escorts no longer waste a buff on a unit that can't use it: a
  ranged buff on a unit with no ranged attack (or melee on no melee), a trait or ability the
  unit already has, or darkness on a unit that illuminates. A single gacha or escort roll also
  can't contain two buffs that overlap, like regenerates +8 and +4.

## 0.10.1 — 2026-10-25

- Fixed heroes from bonus points (and mercenary camp offers) coming out as different units on
  each player's screen. Each machine rolled on its own copy of the unit pool, and those copies
  can differ. The acting player's machine now rolls and sends the result to everyone; invest
  and shop hero offers use the same path. The pool is also sorted independently of the
  player's language setting.
- New: on turn 1 of each map, a chat warning tells any player whose unit list differs from
  Player 1's (usually a different LotI or WC3 version).
- Fixed a bonus point's training reward asking you to pick an advancement for the trainer (e.g.
  Master at Arms -> Champion/Shadowalker) on scenario 4 and later. The trainer is only shown while
  it speaks and is then removed; WC2 advanced it to look senior, and LotI's extra advancement
  options turned that into a choice. The trainer now appears at its base type.

## 0.10.0 — 2026-10-05

- Adaptive final boss army: the escort's size follows the total value of the players'
  units (arena 13–18, edges 10–20), escort units get 0–4 shrine buffs to match the players'
  best units (heroes, item carriers, level 2+ and leaders, compared against their own unit
  type), and the boss gets +5% HP per 50 enemies the players killed this campaign (up to
  +100%). Kills are counted from this version on.
- LotI gold left on the ground at victory is now split evenly between all players with a leader,
  instead of all of it going to whoever's turn it was. It is collected before the gacha and shop, so it
  can be spent there.
- Heroes found at WC2 bonus points now come from the shared unit pool (like invest, the gacha,
  shop heroes and mercenary camps), at the scenario's level, instead of WC2's faction hero lists
  advanced after spawning.
- Debug panel, unit Progression menu: change the XP a unit needs to level (-25%, -50%, +25%,
  stackable) or reset those debug modifiers.
- Debug panel "Final Boss" menu: shows the adaptive-army readout and can add campaign kills.

## 0.9.1 — 2026-10-04

- Fixed Retrain being offered on recalled units: the "recruited this turn" mark only stored the
  turn number and carried over between maps, so a unit recruited on turn N of an earlier map
  qualified again when recalled on turn N. The mark now includes the scenario and is cleared on
  recall.
- Fixed points of interest (e.g. a mercenary camp) and creeps spawning on the same hex as a WC2
  bonus point or an existing unit.

## 0.9.0 — 2026-10-04

- Item pickup menu: new "Send to my leader" option, which places the item next to your own
  leader (not shown when the unit on the item is the leader).
- Fixed LotI items and gems left on the ground being lost at victory. WC3's collector ran after
  LotI's own victory handler, which had already cleared its item list; it now runs first.

## 0.8.0 — 2026-10-03

- Stepping on a WC2 item now offers: pick up, leave it, or send it to another player. A sent
  item appears next to that player's leader. Units that can't use an item can still send it on.
- Mercenary camp offers are rolled on the first visit and stay fixed for that camp for the rest
  of the scenario, shared by all players; walking in and out no longer re-rolls them.

## 0.7.0 — 2026-10-02

- WC2 items left on the ground at the end of a scenario are no longer lost: they are delivered
  to their owner's castle at the start of the next map (the killer for drops, the finder for
  loot, the buyer for invest/shop items; otherwise the nearest player).

## 0.6.2 — 2026-10-02

- Trade caravan pays out on any castle or keep hex; it no longer needs your leader within 3
  hexes. Artifact rewards still go to your leader, or drop on the hex if you have none.

## 0.6.1 — 2026-09-30

- Fixed the shrine/gacha "Melee: Backstab" buff never triggering: it checked a direction
  ("opposite") that Wesnoth does not recognise. It now uses the same check as mainline backstab,
  and units that already have the broken buff are repaired when a save loads.

## 0.6.0 — 2026-09-29

- Retrain: right-click a unit recruited this turn to re-roll its training for 50% of its
  recruit cost, instead of recruiting and dismissing units to fish for good rolls.
- Fixed the trade caravan never paying out: its arrival check read the event location from the
  handler argument, which is always empty, so it silently did nothing.

## 0.5.0 — 2026-09-27

- Invest menu showed training as "level X/4" when the top level is 3, and never labelled the
  final step "Maximum Level". Both now use the real maximum.
- Removed leftover unit-discount code from the shop summary (it only logged warnings).

## 0.4.1 — 2026-09-27

- Mercenary camp units cost half their normal price (was 1.2x). They stay plain units with no
  heroic trait or buffs, giving the camp a niche as cheap mid-war reinforcements.
- Hired mercenaries now receive your faction's training upgrades, like normal recruits.

## 0.4.0 — 2026-09-26

- Final boss roster: the random boss is replaced by one of three hand-designed bosses, each
  with a signature mechanic, a phase change at half HP and a themed army — the Lich
  Sovereign (phylacteries), the Wyrm of the Last Age (scorching aura, Wrath) and the Usurper
  (lieutenants shield him; the Crown's Guard), with custom sprites and portraits.
- Each boss has a unique attack kit: the Lich's plague touch, slowing chill and death knell
  plus an aura that weakens adjacent enemies; the Wyrm's supercharged devour, stunning tail
  and burning breath (its own status: orange tint, 6 damage for 2 turns, not cured by
  villages); the Usurper's first-strike blade, execute stroke and a leadership aura that
  works on allies of any level.
- Objectives show the boss's status. Debug panel "Final Boss" menu: force which boss spawns,
  skip to the final scenario, or spawn the boss immediately.
- Fixed location searches that put the radius at the top level of a filter (applied after
  [not]): the Usurper's lieutenants never spawned, arena evacuation did nothing and item
  placement could pick blocked hexes.
- Boss edge units only spawn on hexes they can stand on (cavalry stuck in deep water), and
  no longer pick off-map border hexes.

## 0.3.1 — 2026-09-25

Fixes from the pre-release audit.

- The final boss arena is placed at the clearest site near the map centre instead of
  stamping over whatever was there (keeps and leaders are never covered), and units
  already in its footprint are moved out instead of being trapped behind the chasm.
- Shrines no longer roll a buff the unit already has.
- Fixed the final boss's escort army spawning on different hexes per client in
  multiplayer (unsorted hex list fed to a shuffle).
- Barracks, training grounds and pending reinforcements now survive save/load and MP
  rejoin (their locations were only kept in Lua memory).
- AI director tactics and Micro AI ids now survive save/load; previously a reload
  orphaned the running Micro AIs and could reuse their ids. The assassin unit-id counter
  is saved too.
- Ancient Ruins ambush: loot is now claimable only after the ambushers die (it was
  granted on the same step the guards spawned).
- Shop heroes now come from the shared unit pool at their real level (they were old
  faction heroes shown at level 1 and advanced after purchase).
- Items bought in the shop are dropped on the nearest free hex outside the castle when
  no castle hex is free (they were force-given to the leader, bypassing item restrictions).
- Gacha, invest and shop heroes are placed castle-first next to the leader, and go to
  the recall list instead of crashing when the leader is boxed in.
- Four-player games: when one leader has been defeated, the gacha and shop now run for
  the remaining players (the highest-numbered player was being skipped).
- AI-controlled sides (e.g. a disconnected player) no longer pop gacha, shop or
  mercenary dialogs on another client.
- Unit Finder now closes and selects the chosen unit (with its coordinates listed), so
  you can tell which unit in a group has the trait.
- Bloodprice Blade: per-turn HP loss reduced from 8 to 4.
- Debug panel: removed the old Traits/Abilities menus (they applied melee-only specials
  to every attack, and their backstab and teleport were broken); the buff-pool picker
  replaces them. The shop now opens at 0 gold when the free-shop toggle is on.

## 0.3.0 — 2026-09-23

- Final boss encounter on scenario 5: arena at the map centre, random boss advanced
  toward level 6, escort army and flyers; killing it wins the campaign.
- Four new player factions: The Coil, Magnoshutadt, The Swarm, Monsters.
- Build a Hero (gacha) after each victory; shared unit pool for invest, gacha, shop and
  mercenary camp, with hero level scaling by scenario.
- WC3-exclusive buffs: supercharge, bulwark, sunder, duelist, pack hunter, flurry, anchor;
  15 new stat/resistance/healing entries in the buff pool.
- Nine new items: Bloodprice Blade, Gambler's Die, Plague Banner, Hive Crown, Thunder
  Maul, Aegis of the Stubborn, Jester's Bells, Parrying Dagger, Marshal's Baton, with
  custom icons.
- AI director: castle defense and fighting retreat tactics, stochastic reassessment,
  bodyguard boost.
- Unit Finder right-click menu; debug panel (hidden) with buff picker and free-shop toggle.
- Fixes: leadership only boosting its bearer, steadfast doubling weaknesses, teleport
  reaching enemy villages, gacha dialog showing to the wrong player, hero advancement
  crash, unit finder crash, several LotI Era interaction bugs.

## 0.2.0 — 2026-09-11

- AI director with tactic engine (rally, turtle, grab, ambush, raid, bodyguard).
- Shrine buff table with weighted drops including rare abilities.
- POI guard scaling by scenario; ruins drop artifacts next to the unit.
- Trade Route (+3 income) replaces the starting-gold upgrade; unit and recall discount
  upgrades removed.
- Enemy gold multiplier reduced; fortification sprites and hex labels.

## 0.1.0 — 2026-09-08

- Standalone fork of World Conquest II with income-based enemy economy, points of
  interest, between-map shop and permanent upgrades.
