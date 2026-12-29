-- Test: Reinforcements and Barracks units (lua/wc3/upgrades.lua) come from the side's recruit list
-- and get the side's training. Run by tests/free_units.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_free_units")
local ROOT = "~add-ons/World_Conquest_III/lua/"

t.run(function()
	rawset(_G, "wc2_convert", wesnoth.dofile(ROOT .. "shared_utils/wml_converter.lua"))
	for _, name in ipairs { "utils", "color", "training" } do
		rawset(_G, "wc2_" .. name, wesnoth.dofile(ROOT .. "game_mechanics/" .. name .. ".lua"))
	end
	for _, res in ipairs(wesnoth.scenario.resources) do
		if res.id == "wc3_trainer_data" then
			wc2_utils.world_conquest_data = { trainer = wml.get_child(res, "world_conquest_data") }
		end
	end
	t.stub("wc2_scenario", { is_human_side = function(s) return s == 1 end })
	t.stub("wc3", {})
	wc3.placement = wc3.placement or { deliver_pending = function() end }
	local config = wesnoth.dofile(ROOT .. "wc3/config.lua")
	local upgrades = wesnoth.dofile(ROOT .. "wc3/upgrades.lua")
	upgrades.init(config)

	-- Movement training 2: +22% moves for every unit, so training is certain to show
	wc2_training.set_level(1, 2, 2)
	local side = wesnoth.sides[1]
	side.recruit = { "Spearman", "Mage" }
	local leader = wesnoth.units.find_on_map({ side = 1, canrecruit = true })[1]
	local fx, fy = leader.x + 4, leader.y
	local hut = wesnoth.units.get(fx, fy)
	if hut then hut:erase() end
	side.variables.wc3_forts_barracks = fx .. "," .. fy
	side.variables.wc3_pending_reinf = 3
	wesnoth.game_events.fire("preload")

	local function check(units, what)
		for _, u in ipairs(units) do
			local trait
			for m in wml.child_range(wml.get_child(u.__cfg, "modifications") or {}, "trait") do
				if m.id == "wc3_trained" then trait = m end
			end
			t.check(u.type == "Spearman" or u.type == "Mage", what .. ": from the recruit list, got " .. u.type)
			t.check(trait and u.max_moves > wesnoth.unit_types[u.type].max_moves, what .. ": " .. u.type .. " is trained")
			t.note(string.format("%s: %s, %d moves (type %d)", what, u.type, u.max_moves, wesnoth.unit_types[u.type].max_moves))
		end
	end
	wesnoth.game_events.fire("turn 1")
	local free = wesnoth.units.find_on_map({ side = 1, canrecruit = false })
	t.check(#free == 3, "3 reinforcements, got " .. #free)
	check(free, "reinforcements")

	config.barracks_spawn_interval = 1 -- so this turn counts
	wesnoth.game_events.fire("side turn")
	local u = wesnoth.units.get(fx, fy)
	if t.check(u, "the barracks spawned a unit") then check({ u }, "barracks") end
end)
