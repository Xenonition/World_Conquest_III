-- The campaign modules the debug panel works on, for its test and its previews: two players, map 3.
-- unit: put a Spearman of side 1 on 6,6.
return function()
	local ROOT = "~add-ons/World_Conquest_III/lua/"
	local function load(name) return wesnoth.dofile(ROOT .. "wc3/" .. name .. ".lua") end
	rawset(_G, "on_event", wesnoth.game_events.add_repeating)
	rawset(_G, "T", wml.tag)
	load("item_effects")
	local wc3 = rawget(_G, "wc3") or {}
	rawset(_G, "wc3", wc3)
	if rawget(_G, "loti") == nil then rawset(_G, "loti", false) end
	rawset(_G, "wc2_scenario", { scenario_num = function() return 3 end, is_human_side = function(s) return s <= 1 end })
	if rawget(_G, "wc2_utils") == nil then rawset(_G, "wc2_utils", { menu_item = function() end }) end
	wml.variables.wc2_scenario, wml.variables.wc2_player_count = 3, 1
	for _, name in ipairs { "config", "dialog_utils", "items", "upgrades", "shop", "poi", "unit_pool", "unit_rules", "legendary",
		"dawnbreakers", "boss_scaling", "ai_director", "item_drops", "sync_check", "gacha_hero", "target_value" } do
		wc3[name] = load(name)
	end
	wesnoth.dofile(ROOT .. "game_mechanics/supply.lua")
	wc3.upgrades.init(wc3.config)
	wc3.shop.init(wc3.config, wc3.upgrades)
	wc3.poi.init(wc3.config)
	wc3.ai_director.init(wc3.config)
	wc3.item_drops.init(wc3.items, wc3.config)
	-- side 2: an AI enemy with a leader and two units
	local enemy = wesnoth.sides[2]
	enemy.controller = "ai"
	enemy.gold = 140
	for i, id in ipairs { "Orcish Grunt", "Orcish Archer" } do
		wesnoth.units.create({ type = id, side = 2 }):to_map(12 + i, 5)
	end
	wesnoth.units.create({ type = "Spearman", side = 1, id = "dbg_spearman", name = "Aldric", random_traits = false }):to_map(6, 6)
	return load("debug_panel")
end
