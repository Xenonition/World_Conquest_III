-- Test: how the final boss moves. Run by tests/boss_ai.cfg. Each case is set up on side 1's turn, the real
-- AI plays side 2, and the result is checked when side 1's next turn starts.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_boss_ai")
wml.variables.wc2_player_count = 1
rawset(_G, "wc3", rawget(_G, "wc3") or {})
wc3.boss_ai = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/boss_ai.lua")

local dist = wesnoth.map.distance_between
local map = wesnoth.current.map
local W, H = map.playable_width, map.playable_height
local MID = H // 2
local frozen, attacked = false, false

local function boss() return wesnoth.units.get("boss") end
local function army() return wesnoth.units.find_on_map { side = 2, canrecruit = false } end
local function place(type, side, x, y, cfg)
	cfg = cfg or {}
	cfg.type, cfg.side, cfg.random_traits = type, side, false
	local u = wesnoth.units.create(cfg)
	u:to_map(x, y)
	return u
end

-- the boss near the left edge, `n` units from column x on, the player's leader at the right edge
local function setup(n, x, bait_x, bait_y)
	for _, u in ipairs(wesnoth.units.find_on_map {}) do u:erase() end
	attacked = false
	place("Royal Guard", 1, W - 1, MID, { canrecruit = true, id = "player" })
	place("WC3 Wyrm", 2, 2, MID, { canrecruit = true, id = "boss" })
	for i = 1, n do place("Orcish Grunt", 2, x + (i - 1) // 3, MID - 1 + (i - 1) % 3) end
	if bait_x then place("Peasant", 1, bait_x, bait_y, { id = "bait" }).hitpoints = 1 end
	wesnoth.sides[2].gold = 0
	wml.variables.wc3_boss_id = "boss"
end
-- hexes from the boss to the nearest unit of its army
local function gap()
	local d = 99
	for _, u in ipairs(army()) do d = math.min(d, dist(u, boss())) end
	return d
end

wesnoth.game_events.add_repeating("attack", function()
	local ec = wesnoth.current.event_context
	if wesnoth.units.get(ec.x1, ec.y1).id == "boss" then attacked = true end
end)
wesnoth.game_events.add_repeating("side 2 turn refresh", function()
	for _, u in ipairs(frozen and army() or {}) do u.moves = 0 end
end)

local cases = {
	{ "without the rules it stays behind",
		function() setup(6, 4) end,
		function() return boss().x == 2 and gap() >= 3 end },
	{ "it marches with its army",
		function() wc3.boss_ai.apply(2) setup(6, 4) end,
		function() return boss().x > 2 and gap() <= 2 end },
	{ "it doesn't take a bait away from its army",
		function() frozen = true setup(6, 6, 2, MID + 4) end,
		function() return not attacked and gap() <= 2 end },
	{ "it attacks an enemy close to its army",
		function() setup(6, 3, 6, MID) end,
		function() return attacked end },
	{ "it attacks an enemy that comes close to it",
		function() setup(6, 6, 2, MID + 2) end,
		function() return attacked end },
	{ "with its army nearly gone it goes for the player's leader",
		function() setup(3, 3) end,
		function() return dist(boss(), wesnoth.units.get("player")) < W - 3 - 4 end },
}

local n = 0
local function finish()
	t.note(t.failures == 0 and "all checks passed" or t.failures .. " checks failed")
	wesnoth.wml_actions.endlevel { test_result = t.failures == 0 and "pass" or "fail", linger_mode = true }
end
wesnoth.game_events.add_repeating("side 1 turn refresh", function()
	local ok, err = pcall(function()
		if n == 0 then
			for x = 1, W do
				for y = 1, H do map[{ x, y }] = "Gg" end
			end
		else
			local b = boss()
			t.note(string.format("%s: map %dx%d, boss at %s, %d from its army, attacked: %s", cases[n][1], W, H,
				b and b.x .. "," .. b.y or "dead", b and gap() or -1, tostring(attacked)))
			t.check(b and cases[n][3](), cases[n][1])
		end
		n = n + 1
		if cases[n] then cases[n][2]() end
	end)
	if not ok then t.check(false, "Lua error: " .. tostring(err)) return finish() end
	if not cases[n] then return finish() end
	wesnoth.wml_actions.end_turn {}
end)
