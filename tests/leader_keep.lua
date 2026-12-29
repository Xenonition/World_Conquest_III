-- Test: an enemy leader stays on its keep. Run by tests/leader_keep.cfg. Each case is set up on side
-- 1's turn, the real AI plays side 2, and the result is checked when side 1's next turn starts.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_leader_keep")
local ROOT = "~add-ons/World_Conquest_III/lua/wc3/"
rawset(_G, "wc2_scenario", { is_human_side = function(s) return s == 1 end, scenario_num = function() return 3 end })
wml.variables.wc2_player_count = 1
local config = wesnoth.dofile(ROOT .. "config.lua")
local director = wesnoth.dofile(ROOT .. "ai_director.lua")
director.init(config)
wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/promote_commander.lua")

local keep
local function leader() return wesnoth.units.find_on_map { side = 2, canrecruit = true }[1] end

-- the leader on x,y; a dying Peasant for it to kill on px,py
local function setup(x, y, px, py)
	for _, u in ipairs(wesnoth.units.find_on_map { canrecruit = false }) do u:erase() end
	leader():erase()
	wesnoth.units.create({ type = "Orcish Warlord", side = 2, canrecruit = true, random_traits = false }):to_map(x, y)
	local p = wesnoth.units.create { type = "Peasant", side = 1, id = "bait", random_traits = false }
	p:to_map(px, py)
	p.hitpoints = 1
	wesnoth.sides[2].gold = 0
	wesnoth.wml_actions.modify_side { side = 2, wml.tag.ai { leader_aggression = -5 } }
end
-- a commander of side 2 on x,y; a Warlord's bait on px,py
local function setup_commander(x, y, px, py)
	setup(keep.x, keep.y, px, py)
	local u = wesnoth.units.create { type = "Orcish Warrior", side = 2, id = "commander", random_traits = false }
	u.role = "commander"
	u:to_map(x, y)
end
-- set by an attack on the bait: whether it dies is up to the dice (three misses in a row, 1 in 15)
local commander_attacked = false
wesnoth.game_events.add_repeating("attack", function()
	local ec = wesnoth.current.event_context
	if wesnoth.units.get(ec.x1, ec.y1).id == "commander" then commander_attacked = true end
end)
local function orders() return wesnoth.sides[2].variables.wc3_dir_commander or "" end
local function commander_distance()
	local u = wesnoth.units.find_on_map { id = "commander" }[1]
	return u and wesnoth.map.distance_between(u.x, u.y, keep.x, keep.y) or 99
end
local function bait() return #wesnoth.units.find_on_map { id = "bait" } == 1 end
local function on_keep() local l = leader() return l and l.x == keep.x and l.y == keep.y end
local function where() local l = leader() return l and l.x .. "," .. l.y or "dead" end

local cases = {
	{ "without the rule the bait draws it out, even at leader aggression -5",
		function() config.leader_holds_keep = false setup(keep.x, keep.y, keep.x, keep.y + 4) end,
		function() return not on_keep() end },
	{ "with the rule it stays",
		function() config.leader_holds_keep = true setup(keep.x, keep.y, keep.x, keep.y + 4) end,
		function() return on_keep() and bait() end },
	{ "it still attacks what is next to it",
		function()
			setup(keep.x, keep.y, keep.x, keep.y + 1)
			wesnoth.units.get(keep.x, keep.y + 1).hitpoints = 18
		end,
		function() return on_keep() and (not bait() or wesnoth.units.find_on_map { id = "bait" }[1].hitpoints < 18) end },
	{ "away from its keep it walks back and stays",
		function() setup(keep.x + 2, keep.y + 1, keep.x, keep.y + 4) end,
		function() return on_keep() and bait() end },
	{ "the commander doesn't chase a bait 4 hexes from the keep",
		function() setup_commander(keep.x - 1, keep.y + 1, keep.x, keep.y + 4) end,
		function() return bait() and commander_distance() <= 2 end },
	{ "it attacks an enemy 2 hexes from the keep and stays close",
		function() commander_attacked = false setup_commander(keep.x - 1, keep.y, keep.x, keep.y + 2) end,
		function() return commander_attacked and commander_distance() <= 3 and orders():find("stationed_guardian") end },
	{ "a commander far away walks back",
		function() setup_commander(keep.x - 5, keep.y + 2, keep.x - 5, keep.y + 5) end,
		function() return bait() and orders():find("goto") and commander_distance() <= 2 end },
	{ "when the leader dies it takes over and goes to the keep",
		function()
			setup_commander(keep.x - 1, keep.y + 1, keep.x, keep.y + 5)
			wesnoth.wml_actions.kill { side = 2, canrecruit = true, fire_event = true, animate = false }
		end,
		function() return on_keep() and leader().type == "Orcish Warrior" end },
}

local n = 0
local function finish()
	t.note(t.failures == 0 and "all checks passed" or t.failures .. " checks failed")
	wesnoth.wml_actions.endlevel { test_result = t.failures == 0 and "pass" or "fail", linger_mode = true }
end
wesnoth.game_events.add_repeating("side 1 turn refresh", function()
	local ok, err = pcall(function()
		if n == 0 then
			keep = leader().loc
			-- the test map is keeps all over: leave this one, with a castle hex
			local map = wesnoth.current.map
			for x = 1, map.playable_width do
				for y = 1, map.playable_height do map[{ x, y }] = "Gg" end
			end
			map[keep], map[{ keep.x, keep.y - 1 }] = "Kh", "Ch"
		end
		if n > 0 then
			local good = cases[n][3]()
			t.note(string.format("%s: leader at %s, keep %d,%d, bait %s", cases[n][1], where(), keep.x, keep.y, bait() and "alive" or "dead"))
			t.check(good, cases[n][1])
		end
		n = n + 1
		if cases[n] then cases[n][2]() end
	end)
	if not ok then t.check(false, "Lua error: " .. tostring(err)) return finish() end
	if not cases[n] then return finish() end
	wesnoth.wml_actions.end_turn {}
end)
