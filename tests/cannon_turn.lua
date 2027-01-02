-- Test: a cannon flight over a real end of turn. Run by tests/naval_upgrades.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_cannon_turn")
local ROOT = "~add-ons/World_Conquest_III/lua/"
t.stub("wc2_scenario", { is_human_side = function(s) return s == 1 end })
t.stub("wc3", {})
wc3.unit_rules = wesnoth.dofile(ROOT .. "wc3/unit_rules.lua")
local cannon = wesnoth.dofile(ROOT .. "wc3/cannon.lua")
cannon.init(wesnoth.dofile(ROOT .. "wc3/config.lua"), { forts_of = function(side) return side == 1 and { { x = 10, y = 4 } } or {} end })
local map = wesnoth.current.map
for _, h in ipairs(wesnoth.map.find { x = "12-15", y = "1-7" }) do
	if not wesnoth.units.get(h[1], h[2]) then map[h] = "Wo" end
end
local old = wesnoth.units.get(10, 4)
if old then old:erase() end
wesnoth.units.create({ id = "foot", type = "Spearman", side = 1, random_traits = false, hitpoints = 20 }):to_map(10, 4)
local function foot() return wesnoth.units.get("foot") end
local has_moved
wesnoth.game_events.add_repeating("turn refresh", function()
	if wesnoth.current.side ~= 1 or has_moved then return end
	has_moved = true
	t.check(foot():movement_on("Wo") == 1, "it flies on its turn")
	t.check(foot().moves == 8 and foot().max_moves == 8, "with 3 more moves, " .. foot().moves)
	foot():to_map(14, 4)
	wesnoth.wml_actions.end_turn {}
end, -10)
wesnoth.game_events.add_repeating("side 2 turn 1", function()
	t.run(function()
		local u = foot()
		t.check(has_moved, "side 1 had its turn")
		t.check(u:movement_on("Wo") > 90, "the engine ended the flight")
		t.check(u.max_moves == 5 and u.moves <= 5, "and took the extra moves back, " .. u.moves .. "/" .. u.max_moves)
		t.check(tostring(map[{ u.x, u.y }]) ~= "Wo", "it came down on land, at " .. u.x .. "," .. u.y)
		t.check(u.hitpoints == 20, "with its HP, " .. u.hitpoints)
	end)
end)
