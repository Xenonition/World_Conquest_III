# ADR 0001: Fork LotI into wc2-extras and unify the item systems

- **Status:** proposed (2026-12-27)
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
   merge needs both systems in one codebase; two add-ons would recreate the boundary we are
   removing. Cost accepted: WC3's download grows by about 29 MB (mostly images).
3. **Keep LotI's ids** (unit types, item numbers, ability ids) so behaviour is unchanged on day
   one. Consequence: WC3 and the original `LotI_Era` add-on cannot both be active; WC3 must
   detect it and refuse to start with a clear message.
4. **One item system: LotI's.** WC2/WC3 artifacts become items in the forked LotI system,
   using its swappable-slot model; the artifact code paths are retired.
5. **Licence.** LotI is GPL-3.0; WC3 derives from World Conquest II (Wesnoth, GPL-2.0-or-later),
   so the combined add-on is distributed under GPL-3.0. Add a LICENSE file and keep LotI's
   credits (`[about]` entries, `images/origins.txt`).

## Phases

Each phase ships as its own release and is played before the next starts.

1. **Lift.** Bring LotI in unchanged (git subtree, own folder), load its units, macros, Lua and
   global events from WC3, block the separate add-on. Done when a game plays the same as
   0.20.x with LotI enabled.
2. **Fix at source.** Replace the six runtime workarounds and the `die` nil guards with fixes in
   the forked code.
3. **Merge items.** Artifacts become LotI items; shop, drops, invest, caravans, carryover and
   boss scoring use one system.
4. **Optional: native item effects.** Replace `update_stats`' full rebuild with engine
   add/remove of objects (`[object]` / `[remove_object]`, which calls
   `unit:remove_modifications`, `data/lua/wml/object.lua`), only if the rebuild still causes
   bugs after phase 2.

## Consequences

- **Saves:** a 0.20.x save lists `LotI_Era` as a required modification, so loading it in the
  forked version would load LotI twice. Expect a clean break at phase 1: runs in progress
  finish on 0.20.x. (Unverified until phase 1 is built.)
- **Upstream:** we own the fork's bugs from now on. Merging upstream gets harder as phases 2–4
  diverge; after phase 3 assume we no longer track upstream.
- **Maintenance:** LotI's ~470 items and its abilities become WC3's to balance and document.

## Alternatives considered

- **Keep loading LotI, send fixes upstream as pull requests.** Cheapest, and upstream merges
  PRs, but WC3-specific fixes (co-op side layout) would not be accepted, release timing is not
  ours, and the two item systems remain.
- **New WC3 item core, LotI items ported as data.** Leaves LotI's units, AMLA and titles behind,
  or requires porting them anyway; rejected once all of LotI was wanted.
- **Fork as a separate add-on of ours.** Smaller WC3 updates and reusable by others, but two
  repos and releases per change, and the item merge would span add-ons.

## Open for phase 1

- How LotI's global events load inside a campaign (a `[resource]` loaded by WC3's scenarios, as
  `wc2x_scenario_res` already does, versus a WC3-side `[modification]`).
- How to detect the original add-on before its duplicate unit definitions break loading.
- Whether the add-on server only sends changed files on update (affects the size cost).
