-- Shared by tests/objectives.lua and the "objectives" preview: map 3, side 2 is an undead enemy whose
-- leader is a legend.
return function()
	local ROOT = "~add-ons/World_Conquest_III/lua/"
	if not rawget(_G, "wc3") then rawset(_G, "wc3", {}) end
	rawset(_G, "wc2_scenario", { scenario_num = function() return 3 end, is_human_side = function(s) return s == 1 end })
	wc3.config = wesnoth.dofile(ROOT .. "wc3/config.lua")
	wc3.dawnbreakers = wesnoth.dofile(ROOT .. "wc3/dawnbreakers.lua")
	wc3.items = wc3.items or wesnoth.dofile(ROOT .. "wc3/items.lua")
	wc3.item_drops = wesnoth.dofile(ROOT .. "wc3/item_drops.lua")
	wc3.item_drops.init(wc3.items, wc3.config)
	wesnoth.dofile(ROOT .. "campaign/objectives.lua")
	wesnoth.scenario.turns = 30
	wesnoth.sides[2].variables.wc3_enemy_group = 0
	wml.variables["wc2_enemy_army.group[0].id"] = "undead"
	wml.variables["wc2_difficulty.name"] = "Lieutenant"
	local leader = wesnoth.units.find_on_map({ side = 2, canrecruit = true })[1]
	leader.name = "Talrah"
	wml.array_access.set("wc3_legends", { { id = leader.id, name = "Talrah", desc = "Bloodsworn (melee drains)" } })
	return leader
end
