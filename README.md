# World Conquest III

A co-op campaign for **Battle for Wesnoth 1.18**: a standalone fork of World Conquest II
with a living enemy economy, points of interest, a between-map shop and gacha, new items
and buffs, and a final boss. 1–4 players, five random maps.

## What's different from World Conquest II

- **Enemies earn income.** They start with less gold but take villages and recruit every
  turn, and each AI rolls its own personality and switches tactics mid-map (rushes,
  turtling, raids on your leader, forest ambushes, assassins). Their leaders stay cautious
  and always keep two guards close.
- **Starting items:** every player begins with 2 random items in their stash.
- **Points of interest** on every map: Guarded Hoards (kill the guardian standing on the hoard to take its gold or an item), unguarded shrines
  that grant a unit a permanent random buff, mercenary camps hiring off-faction heroes, trading posts
  selling three items, and merchant caravans to escort.
- **After each victory:** Build a Hero — roll a random hero with 2–3 random buffs and
  reroll it for gold — then a shop with artifacts, LotI items (when LotI is loaded), training, heroes and
  permanent upgrades
  (extra castle hexes, supply villages, income, barracks, training grounds…).
- **Finish fast, pay less.** Every turn left on the clock cuts shop and gacha prices, a
  little for a narrow win (13% off with 5 turns left) and a lot for a fast one (54% with 15,
  66% with 20, up to about 80%), plus an XP bottle waiting by your leader on the next map that grows with the
  turns left and with each map won. Each turn left also pays a war chest of 40% of the
  income you'd have with the whole map taken, and enemy Dawnbreakers (near-legendary leader-level
  units) march in from the map edge as the map drags on, bigger the more of the map you hold, so
  stalling to farm doesn't pay.
- **Legendary leaders:** from map two, every enemy leader is a legend with extra HP,
  damage and moves, plus affixes like Ironclad, Colossal or Forcebound.
- **New buffs** you can only get in WC3: supercharge, bulwark, sunder, duelist, pack
  hunter, flurry and anchor.
- **Campaigns that build on each other** (three checkboxes in Create Game, Custom Options): pick a Doctrine and two Tenets,
  each with a drawback, offered by how you played your last runs; bring one item from your last run; bring one
  survivor back at level 1.
- **70 shrine buffs**, from stats to rare abilities you rarely see otherwise:
  mainline’s stun, burrow and diversion, and WC2 item powers like banner, corruption and fury.
- **Cursed items** with real downsides, like the Bloodprice Blade (drains 100% of damage,
  but it bleeds you every turn) or the Gambler's Die (every strike is a coin flip).
- **A final boss** on map five: one of three — a Lich you must hunt phylacteries to kill, a
  dragon whose aura burns everyone beside it, or a Usurper shielded by his lieutenants. It lands at a random map edge with
  a coalition army from every faction. The more your units on the map, their items and buffs are worth, the bigger that
  army is and the more items it carries.
- **The Outriders:** a mobile faction of riders, flyers and skirmishers.
- **Fords, Cannon, Village Levy:** ponds and pools where merfolk and nagas fight well, a castle hex that lets a unit fly for a
  turn, and recruiting at any village you own.
- **WoCopedia** (right-click): a searchable catalogue of every item, unit, ability, weapon
  special, training, shrine buff and legacy, with clickable related entries; max-level units
  list their AMLA options. The windows where you choose or buy something have a button for it too.
- **Your army:** while you choose items, a button shows your stash, what every unit wears and who can use the item you look at.
- **The Wildcard:** a faction whose recruits and leader are rolled at campaign start: one slot
  per role (healer, flier, cavalry, mage, specialist, archer, tank, fighter), most a swapping
  pair, three a single unit.
- **Unit Finder** (right-click): all your units with HP and XP bars; search by name, type,
  ability, trait or item.

Includes LotI (Legend of the Invincibles units, after-max-level advancements, titles, items
and crafting), forked from the LotI Era add-on into `loti/`. Switch off the LotI Modification
and remove the `LotI_Era` add-on: WC3 refuses to start with the modification on.

## Install

Install from the in-game add-on server (once published), or copy this folder into
`Documents/My Games/Wesnoth1.18/data/add-ons/`.

In multiplayer every player needs the same WC3 version. On turn 1 of each map, WC3
posts a chat warning to any player whose unit list differs from Player 1's.

## For developers

Design, numbers and technical notes: [DESIGN.md](DESIGN.md). Release notes:
[CHANGELOG.md](CHANGELOG.md). Tuning values live in `lua/wc3/config.lua`.
Working conventions (worktrees, release steps, multiplayer-safety rules, lint):
[CLAUDE.md](CLAUDE.md). `tools/retag_saves.py` updates local saves to a new release.

## Licence

GPL-3.0 (`LICENSE`). WC3 derives from World Conquest II (Battle for Wesnoth, GPL-2.0 or
later) and includes LotI (`loti/`, GPL-3.0, by lhybrideur after Dugi's *Legend of the
Invincibles*; image credits in `loti/images/origins.txt`).
