-- World Conquest III — forked campaign main

T = wml.tag
local _ = wesnoth.textdomain 'wesnoth-wc'
on_event = wesnoth.game_events.add_repeating

wesnoth.dofile("./game_mechanics/_load.lua")

-- WC3 item system (ADR 0002): custom [effect] types first, before any unit is rebuilt
wesnoth.dofile("./wc3/item_effects.lua")

wc2_era = wesnoth.require("./era/era.lua")

-- Load WC3 modules before enemy/scenario (they hook into the same events)
wc3 = {}
wc3.config = wesnoth.dofile("./wc3/config.lua")
wc3.dialog_utils = wesnoth.dofile("./wc3/dialog_utils.lua")
wc3.placement = wesnoth.dofile("./wc3/placement.lua")
wc3.upgrades = wesnoth.dofile("./wc3/upgrades.lua")
wc3.upgrades.init(wc3.config)
wc3.cannon = wesnoth.dofile("./wc3/cannon.lua")
wc3.cannon.init(wc3.config, wc3.upgrades)
wc3.village_levy = wesnoth.dofile("./wc3/village_levy.lua")
wc3.village_levy.init(wc3.upgrades)
wc3.poi = wesnoth.dofile("./wc3/poi.lua")
wc3.poi.init(wc3.config)
wc3.shop = wesnoth.dofile("./wc3/shop.lua")
wc3.shop.init(wc3.config, wc3.upgrades)

wc2_enemy = wesnoth.dofile("./campaign/enemy.lua")
-- what carries over between campaigns: Doctrines, Heirlooms, Veterans
wc3.profile = wesnoth.dofile("./wc3/profile.lua")
wc3.style = wesnoth.dofile("./wc3/style.lua")
wc3.style.init()
wc3.doctrines = wesnoth.dofile("./wc3/doctrines.lua")
wc3.doctrines.init()
wc3.veterans = wesnoth.dofile("./wc3/veterans.lua")
wc3.veterans.init()
wc3.run_window = wesnoth.dofile("./wc3/ui/run_window.lua")
wc3.run_start = wesnoth.dofile("./wc3/run_start.lua")
wc3.run_start.init()
wc3.enemy_scaling = wesnoth.dofile("./wc3/enemy_scaling.lua")
wc3.enemy_scaling.init(wc3.config)
wc3.ai_director = wesnoth.dofile("./wc3/ai_director.lua")
wc3.ai_director.init(wc3.config)
wc3.debug = wc3.ai_director.debug
wc3.debug_panel = wesnoth.dofile("./wc3/debug_panel.lua")
wc3.debug_panel.init(wc3.config)
wc3.boss_roster = wesnoth.dofile("./wc3/boss_roster.lua")
wc3.boss_scaling = wesnoth.dofile("./wc3/boss_scaling.lua")
wc3.boss_landing = wesnoth.dofile("./wc3/boss_landing.lua")
wc3.boss_ai = wesnoth.dofile("./wc3/boss_ai.lua")
wc3.final_boss = wesnoth.dofile("./wc3/final_boss.lua")
wc3.final_boss.init(wc3.config)
wc3.unit_finder = wesnoth.dofile("./wc3/unit_finder.lua")
wc3.unit_finder.init()
wc3.retrain = wesnoth.dofile("./wc3/retrain.lua")
wc3.item_carryover = wesnoth.dofile("./wc3/item_carryover.lua")
wc3.retrain.init(wc3.config)
wc3.unit_pool = wesnoth.dofile("./wc3/unit_pool.lua")
wc3.gacha_hero = wesnoth.dofile("./wc3/gacha_hero.lua")
wc3.item_curses = wesnoth.dofile("./wc3/item_curses.lua")
wc3.item_curses.init()
wc3.burning = wesnoth.dofile("./wc3/burning.lua")
wc3.burning.init()
wc3.xp_bottle = wesnoth.dofile("./wc3/xp_bottle.lua")
wc3.xp_bottle.init()
wc3.war_chest = wesnoth.dofile("./wc3/war_chest.lua")
wc3.war_chest.init()
wc3.legendary = wesnoth.dofile("./wc3/legendary.lua")
wc3.legendary.init()
wc3.dawnbreakers = wesnoth.dofile("./wc3/dawnbreakers.lua")
wc3.dawnbreakers.init()
wc3.migrations = wesnoth.dofile("./wc3/migrations.lua")
wc3.migrations.init()
wc3.loti_guard = wesnoth.dofile("./wc3/loti_guard.lua")
wc3.loti_guard.init()
-- what LotI's stat builder did that WC3 keeps (legacy, resistance caps, [update_stats])
wc3.unit_rules = wesnoth.dofile("./wc3/unit_rules.lua")
wc3.unit_rules.init()
wc3.items = wesnoth.dofile("./wc3/items.lua")
wc3.items.init()
wc3.item_drops = wesnoth.dofile("./wc3/item_drops.lua")
wc3.item_drops.init(wc3.items, wc3.config)
-- makes geared heroes and leaders worth more to the enemy AI
wc3.target_value = wesnoth.dofile("./wc3/target_value.lua")
wc3.target_value.init()
-- warns when players run different versions of the mod or its data
wc3.sync_check = wesnoth.dofile("./wc3/sync_check.lua")
wc3.sync_check.init()
-- LotI's Alter advancement asks through this (loti/utils/global_events.cfg)
wc3.respec_confirm = wesnoth.dofile("./wc3/ui/respec.lua").confirm
-- the WoCopedia: a searchable catalogue of rules, items, units, abilities, specials, trainings...
wc3.catalogue = wesnoth.dofile("./wc3/ui/catalogue.lua")
wc3.catalogue.register()
wc3.army = wesnoth.dofile("./wc3/ui/army.lua")

wc2_scenario = wesnoth.dofile("./campaign/scenario.lua")
wesnoth.dofile("./campaign/autorecall.lua")
wesnoth.dofile("./campaign/objectives.lua")
wesnoth.dofile("./campaign/enemy_themed.lua")

-- (LotI's item system hooks are gone: WC3 items replace it, ADR 0002)

on_event("prestart", function(cx)
	wesnoth.wml_actions.wc2_fix_colors {
		wml.tag.player_sides {
			side="1,2,3,4",
			wml.tag.has_unit {
				canrecruit = true,
			}
		}
	}

	-- enemy_sides (LotI's elite mods and corruption) is now set by the forked LotI's own
	-- prestart event (loti/utils/global_events.cfg, DROPS_EXT)
end)
