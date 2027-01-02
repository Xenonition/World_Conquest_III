-- Test: the Cannon and Village Levy upgrades. Run by tests/naval_upgrades.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_naval_upgrades")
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
	wc3.placement = { deliver_pending = function() end }
	wc3.unit_rules = wesnoth.dofile(ROOT .. "wc3/unit_rules.lua")
	local config = wesnoth.dofile(ROOT .. "wc3/config.lua")
	local upgrades = wesnoth.dofile(ROOT .. "wc3/upgrades.lua")
	upgrades.init(config)
	local cannon = wesnoth.dofile(ROOT .. "wc3/cannon.lua")
	cannon.init(config, upgrades)
	local village_levy = wesnoth.dofile(ROOT .. "wc3/village_levy.lua")
	village_levy.init(upgrades)
	local fire = wesnoth.game_events.fire
	local map, side = wesnoth.current.map, wesnoth.sides[1]
	local function unit(id) return wesnoth.units.get(id) end
	local function put(id, type, x, y, s)
		local old = wesnoth.units.get(x, y)
		if old and not old.canrecruit then old:erase() end
		wesnoth.units.create({ id = id, type = type, side = s or 1, random_traits = false }):to_map(x, y)
		return unit(id)
	end
	for _, u in ipairs(wesnoth.units.find_on_map { canrecruit = false }) do u:erase() end
	local leader = wesnoth.units.find_on_map({ side = 1, canrecruit = true })[1]

	for _, h in ipairs(wesnoth.map.find { include_borders = true }) do map[h] = "Gg" end -- the test map is all castle
	map[{ leader.x, leader.y }] = "Kh"

	-- placing: one cannon even for a save with two, remembered over a reload
	upgrades.purchase(1, "cannon") upgrades.purchase(1, "cannon")
	wml.variables.wc2_player_count = 1
	fire("wc2_start")
	local forts = upgrades.forts_of(1, "cannon")
	t.check(#forts == 1 and tostring(map[{ forts[1].x, forts[1].y }]) == "Ch", "one cannon hex, got " .. #forts)
	local a = forts[1]
	fire("preload")
	t.check(#upgrades.forts_of(1, "cannon") == 1 and upgrades.forts_of(1, "cannon")[1].x == a.x, "still there after loading")

	-- flight
	local u = put("foot", "Spearman", a.x, a.y)
	u.hitpoints, u.experience = 20, 7
	local plain = { deep = u:movement_on("Wo"), hill = u:movement_on("Hh"), wall = u:movement_on("Xu") }
	local max_hp, max_moves = u.max_hitpoints, u.max_moves
	t.check(plain.deep > 90, "a spearman can't cross deep water")
	fire("turn refresh")
	u = unit("foot")
	t.check(u:movement_on("Wo") == 1 and u:movement_on("Mm") == 1 and u:movement_on("Qxu") == 1 and u:movement_on("Uu") == 1, "it flies")
	t.check(u:movement_on("Xu") == plain.wall, "but not through walls")
	t.check(u.max_moves == max_moves + 3 and u.moves == u.max_moves, "with 3 more moves, " .. u.moves .. "/" .. u.max_moves)
	t.check(u.hitpoints == 20 and u.experience == 7, "HP and XP are its own")
	local function engine_turn_end() -- what the engine does before "side turn end"
		for _, w in ipairs(wesnoth.units.find_on_map { side = 1 }) do w:remove_modifications({ id = "wc3_cannon" }, "object") end
		fire("side turn end")
	end
	-- over open sea at the end: lands on the nearest hex it can stand on
	local sea = { 12, 8 }
	for _, h in ipairs(wesnoth.map.find { x = sea[1], y = sea[2], radius = 2 }) do
		if not wesnoth.units.get(h[1], h[2]) then map[h] = "Wo" end
	end
	u:to_map(sea[1], sea[2])
	engine_turn_end()
	u = unit("foot")
	t.check(u:movement_on(map[{ u.x, u.y }]) <= u.max_moves, "it came down where it can stand: " .. tostring(map[{ u.x, u.y }]))
	t.check(wesnoth.map.distance_between(sea, { u.x, u.y }) == 3, "on the nearest such hex, " .. wesnoth.map.distance_between(sea, { u.x, u.y }) .. " away")
	t.check(u:movement_on("Wo") == plain.deep and u:movement_on("Hh") == plain.hill, "and walks again")
	t.check(u.max_moves == max_moves and u.moves <= max_moves, "without the extra moves, " .. u.moves .. "/" .. u.max_moves)
	t.check(u.hitpoints == 20 and u.max_hitpoints == max_hp and not u.variables.wc3_cannon_flight, "nothing else changed, HP " .. u.hitpoints)
	-- a merman may stay in the sea; a leader and another side's unit don't fly
	local m = put("fish", "Merman Fighter", a.x, a.y)
	fire("turn refresh")
	m = unit("fish")
	m:to_map(sea[1], sea[2])
	engine_turn_end()
	m = unit("fish")
	t.check(m.x == sea[1] and m.y == sea[2], "a merman stays in the sea")
	t.check(not cannon.can_fly(leader, 1) and not cannon.can_fly(put("foe", "Spearman", a.x, a.y, 2), 1), "no leaders, no enemies")
	unit("foe"):erase() unit("fish"):erase() unit("foot"):erase()

	-- village_levy: a village far from everybody
	local v
	for _, h in ipairs(wesnoth.map.find { x = "2-20", y = "2-20" }) do
		local near = wesnoth.units.find_on_map { wml.tag.filter_location { x = h[1], y = h[2], radius = 4 } }
		if #near == 0 then v = h break end
	end
	local x, y = v[1], v[2]
	map[v] = "Gg^Vh"
	wesnoth.map.set_owner(x, y, 1)
	side.recruit, side.gold = { "Spearman", "Mage" }, 100
	wc2_training.set_level(1, 2, 2) -- movement: certain to show
	t.check(not village_levy.can(1, x, y), "nothing without the upgrade")
	upgrades.purchase(1, "village_levy")
	t.check(village_levy.can(1, x, y), "with it, any empty village you own")
	put("guard", "Spearman", x, y)
	t.check(not village_levy.can(1, x, y), "not while the village is occupied")
	unit("guard"):to_map(x + 1, y)
	put("foe", "Spearman", x, y + 1, 2)
	t.check(village_levy.can(1, x, y), "also with an enemy next to it")
	unit("foe"):erase()
	wesnoth.map.set_owner(x, y, 2)
	t.check(not village_levy.can(1, x, y), "not in somebody else's village")
	wesnoth.map.set_owner(x, y, 1)

	t.expect("pick", function(_, ctx)
		t.check(#ctx.rows == 2 and not ctx.rows[1].disabled, "the recruit list, got " .. #ctx.rows)
		ctx.select(2)
		return -1
	end)
	local picked = village_levy.choose(1)
	t.check(picked == "Spearman" or picked == "Mage", "picks a type, got " .. tostring(picked))
	local fired = 0
	wesnoth.game_events.add_repeating("recruit", function() fired = fired + 1 end)
	t.check(not village_levy.recruit(1, "Troll", x, y), "only from the recruit list")
	local r = village_levy.recruit(1, "Mage", x, y)
	if t.check(r, "it recruits") then
		t.check(r.type == "Mage" and r.moves == 0 and r.attacks_left == 0, "a mage that can't act yet")
		t.check(side.gold == 100 - wesnoth.unit_types.Mage.cost, "at the normal price, " .. side.gold .. " left")
		t.check(fired == 1 and r.max_moves > wesnoth.unit_types.Mage.max_moves, "with a recruit event and its training")
		r:erase()
	end
	side.gold = 100
	r = village_levy.recruit(1, "Spearman", x, y)
	if t.check(r, "and again in the same turn") then r:erase() end
	map[{ x + 2, y }] = "Gg"
	t.check(not village_levy.can(1, x + 2, y), "not where there is no village")
	side.gold = 5
	t.check(not village_levy.recruit(1, "Mage", x, y) and side.gold == 5, "not without the gold")
	t.expect("pick", function(_, ctx)
		t.check(ctx.rows[1].disabled and ctx.rows[2].disabled, "what you can't pay for is greyed out")
		return -1
	end)
	t.check(village_levy.choose(1) == nil, "and can't be picked")
end)
