# World Conquest III (repo and add-on id `World_Conquest_III`)

Co-op Wesnoth 1.18 campaign forked from World Conquest II, played in multiplayer. Includes LotI,
forked from the LotI Era add-on into `loti/` (`git subtree`; edits marked `WC3:`; plan in
[docs/adr/0001-fork-loti-into-wc3.md](docs/adr/0001-fork-loti-into-wc3.md)).
Read before working: [DESIGN.md](DESIGN.md) (systems, numbers, technical notes, known issues,
open items), [CHANGELOG.md](CHANGELOG.md) (what each release changed and why). Shared Wesnoth
paths and the dev loop: `../CLAUDE.md`. Open work: beads board, `bd list` filtered to `wc3`.

## Working rules

- **Edit in a sibling worktree, never on master**: `git worktree add -b <type>/<name> ../World_Conquest_III-<name> master`.
  The main checkout is symlinked into the game's add-ons folder, so master is what the game
  runs; in-game testing therefore needs a merge.
- **Don't merge or push until William says "merge and ship".** Then:
  1. Bump `version=` in `_server.pbl`: patch for fixes, minor for features.
  2. Turn the CHANGELOG's top section into `## X.Y.Z — <date>`.
  3. Merge to master (`--ff-only` when possible), run lint, `git push origin master`.
  4. Remove the worktree and branch.
  5. `python tools/retag_saves.py X.Y.Z` (backs up first, keeps save dates).
  6. Close the bead with the sha.
- Every change updates the docs it touches: DESIGN.md (how it works), CHANGELOG.md (player-
  facing), README.md (feature list) as relevant.
- Commit by path, never `git add -A`.

## Checks

- `luacheck lua` — compare the warning total with master (currently 26); new code adds none.
- `lint.bat` also runs lua-language-server over `lua/` minus `loti/` and `tests/`, with the
  1.18 API stubs in `types/` (currently 33 warnings). Judge it as a diff against master; when a
  warning is a missing or wrong stub, fix the stub against the 1.18 source.
- Verify every engine API, WML key and special against the 1.18 source or wiki before using
  it (`D:/SteamLibrary/steamapps/common/wesnoth/data/` for WML/macros, GitHub branch `1.18`
  for C++). Silent no-ops are common.
- `python tools/run_tests.py` runs the headless unit tests in `tests/` (DESIGN.md, *Tests*);
  a worktree needs `--userdata-dir` pointing at a scratch userdata whose add-on is a junction
  to it. Tests don't replace play: say "not tested in game" until William has played it.
- `python tools/preview_ui.py <dialog> --shot out.png` pictures one dialog in the real game without
  showing a window; `--save FILE.gz` does the same for a save (tests/README.md, *Looking at a
  dialog, or at a save*). After changing a dialog's layout, take a shot and look at it. Without
  `--shot` a window opens for William to try: only when William asks.
- `run_tests.py --ai` and `play_test.py ... --fight` play AI turns: run them only when the change or release
  touches enemy behaviour. Difficulty and feel (is the boss hard to assassinate?) are William's to judge in a
  real game: check the simple facts and hand him the rest.
- `python tools/play_test.py --map 5 --boss-now --check` plays a later map from the newest save, hidden, and
  fails on Lua errors and crashes; `--runs N` repeats it. Run it after changing map generation, scenario
  events or the boss. Without `--check` it opens a window to play in: only when William asks.

## Multiplayer rules (most past bugs were these)

- Random only via `mathx.random`/`mathx.shuffle`, in synced code.
- Anything built from client-local data (loaded unit types, `pairs()` order, locale-dependent
  string sorting) must not feed synced randomness. Roll on one machine and broadcast via
  `wesnoth.sync.evaluate_single` — use `wc3.unit_pool.sync_ids` / `synced_sample` for unit picks.
- Dialogs that change state run inside `evaluate_single` with an AI fallback; results are flat
  tables of strings/numbers/booleans.
- Lua state is lost on load/rejoin: persist in WML variables and rebuild on `preload`.

## Data that saves depend on

- `config.shrine_buffs`, WC2 artifacts (`resources/data/artifacts.cfg`) and trainers are
  referenced **by index** from saved units: append only, never reorder or delete.
- Save repairs go in `lua/wc3/migrations.lua` (runs on preload, must be idempotent).

## Debugging from saves

Saves are gzipped WML in `C:/Users/PC/Documents/My Games/Wesnoth1.18/saves/`. Useful parts:
`[replay]` (`[choose]` records dialog picks), `[statistics]`, side `[variables]`. Autosaves rotate,
so ask William for the scenario/turn early. Units get rules on every placement
(`lua/wc3/unit_rules.lua`: legacy, resistance caps) — suspect it when units change unexpectedly.
