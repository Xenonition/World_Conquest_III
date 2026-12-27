# ADR 0001: Fork LotI into wc2-extras; replace both item systems with WC3's own

- **Status:** accepted (2026-12-27)
- **Bead:** `workplan-wc3-loti-fork`

## Context

WC3 is played with the LotI modification (add-on `LotI_Era`, v3.0.4a installed, by lhybrideur,
built from Dugi's *Legend of the Invincibles*). Players want everything it provides: units, AMLA
(after-max-level advancements), titles, legacies, items and crafting, custom abilities and
weapon specials, terrain.

Running it as a separate add-on has cost us:

- **Two item systems.** WC2/WC3 artifacts (permanent `[object]`s, referenced by index from
  saves, `resources/data/artifacts.cfg`) and LotI's equipment (swappable slots, shared storage,
  gems and crafting, drops, stats rebuilt by `wesnoth.update_stats` on every placement). Shop,
  drops, carryover, boss scoring and the debug panel each handle both.
- **Bugs we can't fix at source.** DESIGN.md's *LotI Era compatibility* table lists six LotI
  behaviours WC3 works around at runtime (`controller=` filters ignored in networked MP, drops
  on player sides, AI item-pick dialogs, own-drop pickup, the zombie `die` echo, ground items
  lost on victory). Every WC3 `die` handler carries a nil guard for the zombie echo. We cannot
  edit LotI's files: players download them from the add-on server.
- **Coupling:** 14 WC3 Lua files reference `loti`.

## Decision

1. **Fork LotI into wc2-extras.** Its content lives in this repo and loads as part of WC3; the
   `LotI_Era` add-on is no longer used. The fork starts from upstream git history
   (`github.com/rodolphecombe/loti-era`, GPL-3.0, active as of 2026-10), not from the installed
   files, so upstream fixes can still be merged while the two stay close.
2. **Inside wc2-extras, not a separate add-on of ours.** WC3 is the only consumer, and the item
   rework needs LotI and WC3 in one codebase; two add-ons would recreate the boundary we are
   removing. Cost accepted: WC3's download grows by about 29 MB (mostly images).
3. **Keep LotI's ids** (unit types, item numbers, ability ids) so behaviour is unchanged on day
   one. Consequence: WC3 and the original `LotI_Era` add-on cannot both be active; WC3 must
   detect it and refuse to start with a clear message.
4. **One item system, WC3's own.** Neither LotI's equipment nor WC2's artifacts survive as
   systems: WC3 builds its own, and both item sets are ported into it as data (definitions,
   effects, art), along with the LotI abilities and specials those items need. Reason: William
   wants to change how equipping and swapping work, which neither system's model allows
   without a rewrite. The equipment mechanic itself is a separate decision (a later ADR).
5. **Licence.** LotI is GPL-3.0; WC3 derives from World Conquest II (Wesnoth, GPL-2.0-or-later),
   so the combined add-on is distributed under GPL-3.0. Add a LICENSE file and keep LotI's
   credits (`[about]` entries, `images/origins.txt`).

## Phases

Phases are milestones on one branch; William ships them together as one release once all
are done (decided 2026-12-27).

1. **Lift.** Bring LotI in unchanged (git subtree, own folder), load its units, macros, Lua and
   global events from WC3, block the separate add-on. Done when a game plays the same as
   0.20.x with LotI enabled.
2. **Fix at source, non-item bugs only:** `controller=` filters, elite mods on player recruits
   (`$enemy_sides`), and the zombie `die` echo. (WC3's `die` nil checks were kept as defensive
   guards, not removed: they cost nothing and cover any unit-less die event.) The
   three item workarounds (AI item-pick dialog, own-drop pickup, ground items on victory) stay
   until phase 4 replaces LotI's item code.
3. **Design the item system:** ADR 0002.
4. **Build it and port items.** WC2/WC3 artifacts and LotI items move into it; shop, drops,
   invest, caravans, carryover and boss scoring use it; LotI's item code is removed from the
   fork. **This includes replacing LotI's stat builder** (`wesnoth.update_stats`,
   `lua/stats.lua`): items become engine-native effects, and the builder's non-item jobs move
   to dedicated hooks (see ADR 0002).

## Consequences

- **Saves:** a 0.20.x save lists `LotI_Era` as a required modification, so loading it in the
  forked version would load LotI twice. Expect a clean break at phase 1: runs in progress
  finish on 0.20.x. (Unverified until phase 1 is built.)
- **Upstream:** we own the fork's bugs from now on. Merging upstream gets harder as phases 2–4
  diverge; once phase 4 removes LotI's item code, assume we no longer track upstream.
- **Maintenance:** LotI's ~470 items and its abilities become WC3's to balance and document.

## Alternatives considered

- **Keep loading LotI, send fixes upstream as pull requests.** Cheapest, and upstream merges
  PRs, but WC3-specific fixes (co-op side layout) would not be accepted, release timing is not
  ours, and the two item systems remain.
- **New WC3 item core without forking LotI.** Leaves LotI's units, AMLA and titles behind;
  rejected once those were wanted. (The item core itself is chosen, inside the fork.)
- **Keep LotI's item system and add WC2 artifacts to it.** Least item work, but locks in LotI's
  equip and swap model, which William wants to change.
- **Fork as a separate add-on of ours.** Smaller WC3 updates and reusable by others, but two
  repos and releases per change, and the item merge would span add-ons.

## Phase 1 notes

- Loading and the guard against the separate add-on are described in DESIGN.md
  (*LotI Era compatibility*). Duplicate unit types don't break loading: the engine logs an
  error and keeps the first (`src/units/types.cpp`, 1.18).
- Still open: whether the add-on server only sends changed files on update (size cost).

## Notes for phase 4

- LotI's stat rebuild (`wesnoth.update_stats`, `lua/stats.lua`) is not item-only: it also assigns
  legacies, applies advancement (AMLA) effects, loyalty and visuals, and reads every
  modification on the unit. The new item system must either feed it or replace the parts it
  needs. Decided: replace it (ADR 0002).
