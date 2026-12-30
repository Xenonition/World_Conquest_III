-- Test: the final boss's landing. Run by tests/boss_landing.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_boss_landing")
local ROOT = "~add-ons/World_Conquest_III/lua/"
local landing = wesnoth.dofile(ROOT .. "wc3/boss_landing.lua")
local SIZE = 40

-- a SIZE x SIZE map (plus border) from a function of playable coordinates
local function load_map(code_at)
	local rows = {}
	for y = 0, SIZE + 1 do
		local row = {}
		for x = 0, SIZE + 1 do row[#row + 1] = code_at(x, y) end
		rows[#rows + 1] = table.concat(row, ", ")
	end
	wesnoth.wml_actions.replace_map { map_data = table.concat(rows, "\n") .. "\n", expand = true, shrink = true }
end
local function depth(x, y) return math.min(x - 1, y - 1, SIZE - x, SIZE - y) end
local function players() return wesnoth.units.find_on_map { side = 1 } end
local function dist_to_players(h)
	local d = math.huge
	for _, u in ipairs(players()) do d = math.min(d, wesnoth.map.distance_between({ x = u.x, y = u.y }, h)) end
	return d
end
local function clear(filter) for _, u in ipairs(wesnoth.units.find_on_map(filter)) do u:erase() end end
local function put(type, side, x, y, leader)
	wesnoth.units.create { type = type, side = side, canrecruit = leader or false }:to_map(x, y)
end

local grass = function() return "Gg" end
local island = function(x, y) return depth(x, y) < 5 and "Wo" or (depth(x, y) == 5 and "Ww" or "Gg") end
local walled = function(x, y) return depth(x, y) < 4 and "Xu" or "Gg" end
-- the east half is across a chasm: no site there
local split = function(x) return x == 24 and "Qxu" or "Gg" end

local function site_checks()
	clear {}
	load_map(grass)
	put("Lieutenant", 1, 20, 20, true)
	local seen = {}
	for _ = 1, 12 do
		local s = landing.pick(players())
		t.check(s and not s.ship and depth(s.x, s.y) >= 1 and depth(s.x, s.y) <= landing.LAND_DEPTH, "grass: by land, at the edge")
		t.check(dist_to_players(s) >= landing.PLAYER_DISTANCE, "grass: 12+ hexes from the players")
		seen[s.x .. "," .. s.y] = true
	end
	local n = 0
	for _ in pairs(seen) do n = n + 1 end
	t.check(n >= 6, "grass: the site varies, got " .. n .. " of 12")

	-- players everywhere: the farthest site is used
	for x = 4, 36, 8 do for y = 4, 36, 8 do if not wesnoth.units.get(x, y) then put("Spearman", 1, x, y) end end end
	t.check(landing.pick(players()), "crowded map: still finds a site")
	clear { side = 1, canrecruit = false }

	load_map(island)
	for _ = 1, 5 do
		local s = landing.pick(players())
		if t.check(s and s.ship, "island: comes by ship") then
			t.check(tostring(wesnoth.current.map[{ s.ship.x, s.ship.y }]) == "Wo", "island: the ship is on deep water")
			t.check(tostring(wesnoth.current.map[{ s.x, s.y }]) == "Gg", "island: the camp is on land")
		end
	end
	load_map(walled)
	local s = landing.pick(players())
	t.check(s and tostring(wesnoth.current.map[{ s.x, s.y }]) == "Gg", "walled rim: falls back to an inland site")
	load_map(split)
	for _ = 1, 5 do
		t.check(landing.pick(players()).x < 24, "never where the players can't walk to")
	end
end

local ROUNDS = {
	-- roster: how many level 3 units the player has on the map, and items on each
	{ kind = "lich", map = grass, roster = 5, gear = 0 },
	{ kind = "usurper", map = island, roster = 100, gear = 2 }, -- more than boss_army_max can use
	{ kind = "wyrm", map = grass, roster = 40, gear = 1 },
	{ kind = "usurper", map = grass, old = true, roster = 20, gear = 1 },
}
local round, messages, landed = 0, {}, nil

local function start_round()
	round = round + 1
	local r = ROUNDS[round]
	clear {}
	for _, u in ipairs(wesnoth.units.find_on_recall { side = 1 }) do u:erase() end
	for _, v in ipairs { "wc3_boss_scaling", "wc3_boss_id", "wc3_boss_kind", "wc3_arena_x", "wc3_arena_y", "wc3_boss_pending", "wc3_boss_phase_done" } do
		wml.variables[v] = nil
	end
	load_map(r.map)
	if r.old then
		for _, h in ipairs(wesnoth.map.find { x = 20, y = 20, radius = 3 }) do
			wesnoth.current.map[h] = wesnoth.map.distance_between({ x = 20, y = 20 }, h) == 3 and "Qxu" or "Cd"
		end
		wml.variables.wc3_arena_x, wml.variables.wc3_arena_y = 20, 20
	end
	wml.variables.wc3_boss_force = r.kind
	put("Lieutenant", 1, r.old and 8 or 20, r.old and 8 or 20, true)
	-- the host sometimes reaches the leader in its first move: killing it would end the test in defeat
	local leader = wesnoth.units.find_on_map { side = 1, canrecruit = true }[1]
	leader.max_hitpoints = 9999
	leader.hitpoints = 9999
	for i = 1, r.roster do
		local u = wesnoth.units.create { type = "Royal Guard", side = 1, id = "roster" .. round .. "_" .. i }
		for k = 1, r.gear do u:add_modification("object", { wc3_item = "leather_armour", wc3_slot = k }) end
		-- in the middle, out of the landing's way
		local x, y = wesnoth.paths.find_vacant_hex(r.old and 32 or 20, r.old and 32 or 20, u)
		u:to_map(x, y)
	end
	wesnoth.units.create({ type = "Royal Guard", side = 1 }):to_recall() -- doesn't count
	wc3.final_boss = wesnoth.dofile(ROOT .. "wc3/final_boss.lua")
	wc3.final_boss.init(wc3.config)
	put("Orcish Warrior", 2, 12, 12, true)
	messages = {}
	wesnoth.wml_actions.kill { side = 2, canrecruit = true, animate = false, fire_event = true }
	local name = "round " .. round .. " (" .. r.kind .. "): "
	t.check(wml.variables.wc3_boss_pending and #messages == 1, name .. "a warning when the last leader dies")
	t.check(#wesnoth.units.find_on_map { side = 2 } == 0, name .. "nothing has landed yet")
	t.check(wc3.final_boss.status_text(), name .. "the objectives mention it")
end

-- on the boss side's "turn refresh": it has landed and the AI hasn't moved yet
local function check_landing()
	local r = ROUNDS[round]
	local name = "round " .. round .. " (" .. r.kind .. "): "
	local boss = wesnoth.units.get(wml.variables.wc3_boss_id or "none")
	if not t.check(boss, name .. "the boss has landed") then return end
	t.check(not wml.variables.wc3_boss_pending, name .. "no longer pending")
	local saved = wc3.boss_scaling.saved()
	local expected = 1 + saved.army + (r.kind == "lich" and 3 or 0) + (r.kind == "usurper" and 3 or 0)
	local host = wesnoth.units.find_on_map { side = 2 }
	t.check(#host == expected, name .. "whole host on the map: " .. #host .. " of " .. expected)
	t.check((saved.stranded or 0) == 0, name .. saved.stranded .. " units found no room")
	-- what the army is worth, against its budget
	local units, gold, items, types, levels, n_types, worn_by_boss = 0, 0, 0, {}, {}, 0, #wc3.items.equipped(boss)
	for _, u in ipairs(host) do
		for _, e in ipairs(wc3.items.equipped(u)) do
			items = items + 1
			gold = gold + wc3.item_drops.price(wc3.items.get(e.id))
		end
		local ut = wesnoth.unit_types[u.type]
		if u.id ~= boss.id and not u.variables.wc3_lieutenant and u.type ~= "WC3 Phylactery" then
			units, gold = units + 1, gold + ut.cost
			levels[ut.level] = (levels[ut.level] or 0) + 1
			if not types[u.type] then types[u.type] = true n_types = n_types + 1 end
		end
		if u.hitpoints ~= u.max_hitpoints then t.check(false, name .. u.type .. " starts wounded") end
	end
	local pct = wc3.config.boss_difficulty.NORMAL.army_pct
	t.note(string.format("%svalue %d, budget %d, spent %d: %d units (L2 %d, L3 %d, L4 %d; %d types), %d items, %d on the boss", name, saved.value,
		saved.budget, gold, units, levels[2] or 0, levels[3] or 0, levels[4] or 0, n_types, items, worn_by_boss))
	t.check(saved.budget == saved.value * pct // 100, name .. "budget")
	t.check(gold <= saved.budget and gold >= saved.budget * 0.8, name .. "spends the budget")
	t.check(units == saved.army and units <= wc3.config.boss_army_max, name .. "army size")
	t.check(items == saved.items and worn_by_boss >= 1, name .. "items, the boss has some")
	t.check(n_types >= units * 0.5, name .. "a mixed army")
	if r.roster == 100 then t.check(units == wc3.config.boss_army_max, name .. "at the cap") end
	t.check(dist_to_players(boss) >= (r.old and 1 or 12), name .. "boss away from the players")
	local far, stuck = 0, 0
	for _, u in ipairs(host) do
		if u.type ~= "WC3 Phylactery" then
			far = math.max(far, wesnoth.map.distance_between({ x = u.x, y = u.y }, { x = boss.x, y = boss.y }))
			if u.moves ~= u.max_moves or wesnoth.units.movement_on(u, tostring(wesnoth.current.map[{ u.x, u.y }])) >= 99 then stuck = stuck + 1 end
		end
	end
	t.check(far <= 9, name .. "lands together, farthest " .. far)
	t.check(stuck == 0, name .. stuck .. " units on impassable ground or out of moves")
	if r.old then
		t.check(boss.x == 20 and boss.y == 20, name .. "the old arena is used")
		t.check(#wesnoth.map.find { terrain = "Qxu" } == 0, name .. "its ring opens")
	else
		t.check(#wesnoth.map.find { terrain = "Cd", wml.tag["and"] { x = boss.x, y = boss.y, radius = 1 } } == 6, name .. "camp ring")
		t.check((#wesnoth.interface.get_items(wml.variables.wc3_arena_x, wml.variables.wc3_arena_y) == 0), name .. "no item under the boss")
	end
	landed = {}
	for _, u in ipairs(host) do landed[u.id] = u.x .. "," .. u.y end
	t.note(name .. "at " .. boss.x .. "," .. boss.y .. ", host " .. #host .. ", spread " .. far)
end

local function check_moved()
	local moved = 0
	for _, u in ipairs(wesnoth.units.find_on_map { side = 2 }) do
		if landed and landed[u.id] and landed[u.id] ~= u.x .. "," .. u.y then moved = moved + 1 end
	end
	local army = wc3.boss_scaling.saved().army
	t.check(moved >= math.min(5, army // 2), "round " .. round .. ": the host moves on the turn it lands, moved " .. moved)
	if ROUNDS[round].kind ~= "lich" then return end
	-- slain while its phylacteries stand, the Lich rises again with its items
	local function worn(u)
		local ids = {}
		for _, e in ipairs(wc3.items.equipped(u)) do ids[#ids + 1] = e.id end
		return table.concat(ids, ",")
	end
	local old = wml.variables.wc3_boss_id
	local items = worn(wesnoth.units.get(old))
	wesnoth.wml_actions.kill { id = old, animate = false, fire_event = true }
	local new = wesnoth.units.get(wml.variables.wc3_boss_id)
	t.check(new and new.id ~= old and items ~= "" and worn(new) == items, "the risen Lich keeps its items: " .. items)
end

local function guard(fn)
	local ok, err = pcall(fn)
	t.check(ok, "Lua error: " .. tostring(err))
	return ok
end

wesnoth.wml_actions.message = function(cfg) messages[#messages + 1] = tostring(cfg.message) end
wesnoth.wml_actions.wc2_objectives = function() end
wml.variables.wc2_scenario = 5
wml.variables.wc2_player_count = 1
wml.variables.wc3_boss_side = 2
wesnoth.sides[1].team_name = "wc2_player"
-- as add_boss_side in side_definitions.lua
wesnoth.wml_actions.modify_side { side = 2, wml.tag.ai { aggression = 1.0, caution = 0.0, village_value = 0,
	villages_per_scout = 0, leader_aggression = 0.8, grouping = "offensive", passive_leader = false } }
rawset(_G, "wc2_heroes", {})
wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
rawset(_G, "wc3", {})
rawset(_G, "loti", false)
rawset(_G, "wc2_scenario", { scenario_num = function() return 5 end, is_human_side = function(s) return s == 1 end })
rawset(_G, "wc2_utils", { menu_item = function() end })
for _, name in ipairs { "config", "items", "unit_pool", "item_drops", "target_value", "boss_scaling", "boss_roster" } do
	wc3[name] = wesnoth.dofile(ROOT .. "wc3/" .. name .. ".lua")
end
wc3.item_drops.init(wc3.items, wc3.config)
wc3.boss_landing = landing
wc3.boss_ai = wesnoth.dofile(ROOT .. "wc3/boss_ai.lua")
guard(site_checks)

wesnoth.game_events.add_repeating("side 1 turn refresh", function()
	if round > 0 then guard(check_moved) end
	if round == #ROUNDS then return t.run(function() end) end
	if not guard(start_round) then return t.run(function() end) end
	wesnoth.wml_actions.end_turn {}
end)
wesnoth.game_events.add_repeating("side 2 turn refresh", function() guard(check_landing) end)
