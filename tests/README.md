# Tests

Headless unit tests: each `.cfg` here defines a `[test]` scenario (the engine's
`GENERIC_UNIT_TEST` macro), loaded only when Wesnoth runs in test mode.

```
python tools/run_tests.py [--userdata-dir DIR] [test_id ...]
```

`--ai` adds the four tests that play real AI turns (`AI_TESTS`): only needed after a change to the AI or to what it reads.

The runner starts `wesnoth -u <id>` for each test, reports pass/fail from the exit code, and
prints the test's own log (a global variable in `userdata/persist/wc3_test.cfg`). Test mode
also replays the game afterwards, so a test that passes has also replayed cleanly.

`--userdata-dir` must contain this checkout as `data/add-ons/World_Conquest_III`. The default (your
normal userdata) has master there; to test a worktree, make a scratch userdata dir with a
junction to it:

```
mklink /J "<scratch>\data\add-ons\World_Conquest_III" "<worktree>"
```

| Test | Covers |
|---|---|
| `wc3_items_catalog` | Every generated item is described and equips or is used without an error; magic vs non-magic targets, armour, set bonus, penetration, merge; one backstab from an artifact or a shrine buff on a unit that already backstabs; every added attack has damage; a melee weapon boosts every melee attack (one added by another item too) but not a same-named ranged one, survives a level-up that renames the attack, and the pre-0.25 save repair; cards explain specials in numbers |
| `wc3_artifact_items` | WC2 artifacts map to WC3 items; deliveries go to the stash; loyal holder |
| `wc3_item_drops` | Enemy recruits carry items (count, cap, no books, level 0 none); a carrier drops one of its own, owned by the killer; others and players' units drop nothing; the drop chance falls with the turn; pickup popup; victory sweep |
| `wc3_items_slice` | LotI's Lua loads; the stat builder's replacement (legacy, resistance caps, build-up abilities through a rebuild); LotI bonus attacks; WC3 items through level-up, transform, `[update_stats]` and save/load; slots, replacing, level 0 |
| `wc3_run_start` | Between campaigns: the player's file, play-style scores, the offer (sizes, best fits in it), what each kind of Doctrine and Tenet does to units, healing, gold and prices, a run saved once and never into another player's file, veterans and heirlooms round trip, the window, the WoCopedia button and back with picks and ticks kept |
| `wc3_gui_smoke` | Every `gui/*.cfg` dialog layout builds |
| `wc3_ui_blacksmith` | Blacksmith: meltable rule, forge candidates, melt, scrap, fuse and its odds, smith charges |
| `wc3_ui_debug` | Debug panel: every page and nearly every action, item search / filter / sort, undo leaves nothing behind after every buff, each AI tactic forced, labels; the unit pool files types under their real level and draws dead ends less often; enemy supply villages without a leader on them; the sync check's fingerprint and differences |
| `wc3_ui_gacha` | Gacha: one row for the hero and one per bonus, the hero row explaining its own specials; a bonus the hero already has is noted; debug button opens the editor; hero type, bonus filter, add/remove, accept; the WoCopedia button keeps the roll and the gold spent |
| `wc3_ui_invest` | Invest: entries listed, two picks of different kinds in one window, both given; the WoCopedia button opens the selected offer and keeps the picks |
| `wc3_ui_item_popup` | Pick up / leave, Don't ask again, the reminder popup |
| `wc3_ui_merc` | Mercenary camp: three offers, affordability, the selected unit's abilities and specials explained, hire, leave; trading post: the same with item cards; the WoCopedia button and back in both |
| `wc3_ui_army` | Your army: units on the map and recall list, who can use an item and in what order, the stash with what is on its way, opening it from the trading post and back |
| `wc3_ui_respec` | Alter advancement's question: Change it / Keep it reach WML |
| `wc3_ui_shop` | Shop: tabs, WC3 items (points hidden), buying an item and an upgrade, one that is bought once; the WoCopedia button and back: tab, row, purchases and gold kept |
| `wc3_ai_guard` | AI leader guard: equal-HP candidates don't error and ties go by id |
| `wc3_leader_keep` | Real AI turns: an enemy leader stays on its keep although a kill is in reach (and leaves without the rule), attacks what is next to it, walks back when away; the commander stays near the keep, attacks what comes close, walks back, and takes over on the keep when the leader dies |
| `wc3_boss_ai` | Real AI turns: the final boss marches with its army (and stays behind without the rules), ignores a bait away from it, attacks enemies close to the army or to itself, and goes for the player's leader when the army is nearly gone |
| `wc3_target_value` | Values of items, books, buffs, leaders and the caps; setting one changes nothing else on the unit; real AI turns: a geared hero and a leader are attacked before a plain unit, an armoured one isn't; the boss army counts items and buffs |
| `wc3_free_units` | Reinforcements and Barracks units come from the recruit list and get the side's training |
| `wc3_fords` | Fords: three real maps made by the real generator, in the engine's map generation environment, and 40 made-up ones: size, distance to castles, none touch, only plain ground, by chance |
| `wc3_naval_upgrades` | Cannon: one hex, remembered, flight and extra moves, landing out of the sea, no leaders. Village Levy: where it works, again in one turn, price, recruit event and training, the window |
| `wc3_cannon_turn` | A cannon flight over a real end of turn: the engine ends it and the unit comes down on land |
| `wc3_knockback` | A real knockback attack: a survivor is knocked one hex back, a killed unit dies where it stood and no unit is left at 0 HP or less |
| `wc3_boss_landing` | Final boss landing and its army: bought within budget for a weak, average and very rich party, mixed, with items, all on the map; the risen Lich keeps its items; sites at the edge, away from players, varied, by ship on an island, never where players can't walk; one AI-played round per boss (warning first, whole host lands together, moves that turn); a pre-0.26 save's arena |
| `wc3_wildcard` | The Wildcard: in the era, every role has 2+ units, 20 rolls each give 8 pairs of 16 different level 0-1 recruits with a healer |
| `wc3_ui_catalogue` | WoCopedia catalogue: no two different weapon specials share a name, every category filled, training pages follow the current level, every entry's text builds and its links resolve, search, following a link and Back, a setting's Change, the built-in help button reopening at the entry, the 12 legacies with their steps, max-level units listing AMLAs without book-only ones, every ability and special has a short stat line |
| `wc3_ui_unit_finder` | Unit finder: ability and item search, XP / HP / MP sort, Go to |
| `wc3_ui_unit_items` | Unit items dialog: the equipped card to compare with, equip, counter-attack ticks through a rebuild, book, filter, send, replace |

A pass needs exit code 0 **and** "all checks passed" in the test's log: an error inside a
dialog callback ends the game with exit code 0 before the test finishes.

New tests start from `tests/lib.lua` (log, checks, a queue of expected dialogs for
`ui.test_hook`, stubs for globals a test scenario doesn't load).

## Playing a later map

`tools/play_test.py` jumps from a save straight to a later map with that save's army on it, skipping the gacha
and the shop. It runs a temporary copy of this checkout, changed by `tests/play_test.lua`, in its own userdata
folders, so real saves, settings and the installed mod are not touched.

```
python tools/play_test.py --map 5 --boss lich                  # a window to play in, from the newest save
python tools/play_test.py --map 5 --boss-now --check           # hidden, nobody plays: fails on Lua errors
python tools/play_test.py --map 5 --check --turns 0 --runs 40  # how often does making the map crash?
python tools/play_test.py --map 5 --boss-now --check --fight --turns 8 --boss all   # the AI plays both sides, once per boss
```

`--save` picks another save. On map 5 the right-click menu has "TEST: kill every enemy leader", which brings the
boss after End Turn. `--check` finds what the unit tests can't: they run on small fixed maps with few of the
real scenario's events. Run it after changing map generation, scenario events or the boss.
Each boss turn prints where it is, its HP, how many of its units are near and how far the players are.
`--mod DIR` runs another checkout (master, to compare). The AI plays a player badly: use `--fight` to see that things
work, not to judge difficulty. That, and how a fight feels, is William's to test in a real game.

## Looking at a dialog, or at a save

The tests close every dialog before it is drawn, so they can't tell whether it looks right. To see
one in the real game, without playing up to it:

```
python tools/preview_ui.py shop --shot out.png             # saves a picture; no window appears
python tools/preview_ui.py --save "<file>.gz" --shot o.png # the same for a saved game: a real map
python tools/preview_ui.py shop                            # opens a window; close the dialog to quit
```

`--size` sets the window size (1280x720), `--wait` the seconds before the picture (20; a save needs
about 30). To take several pictures at once, give each run its own `--userdata` folder.

`python tools/preview_ui.py --help` lists the previews. To add one, write an entry in
`tests/preview.lua` that calls the real dialog function with sample data, and a `{WC3_PREVIEW name}`
line in `tests/preview.cfg`.

How it works: `wesnoth -u <scenario>` jumps straight into a `[test]` scenario, its start event opens
the dialog, and `--showgui` draws what test mode normally hides. A save is copied and opened with
`--load`. For a picture, `tools/hidden_window.py` starts the game on a second Windows desktop that is
never on screen: it draws as usual, but takes no focus and gets no clicks. It uses its own userdata
folder, so saves and settings are not touched, and runs the checkout it is started from, so a
worktree can be previewed before merging. A new campaign can't be started this way
(`--campaign` closes at once for a multiplayer campaign); use a save, or `play_test.py` above.
