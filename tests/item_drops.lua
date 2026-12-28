-- Test: item drops. Run by tests/item_drops.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_item_drops")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	t.stub("wc2_scenario", { is_human_side = function(s) return s == 1 end, scenario_num = function() return 1 end })
	t.stub("wc2_utils", { menu_item = function() end, global_vars = {} })
	rawset(_G, "wc2_dropping", wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/dropping.lua"))
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	config.enemy_item_chance = 100
	config.enemy_item_extra_chance = 100
	local drops = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_drops.lua")
	drops.init(items, config)

	-- the drop chance falls with the turn number on a Hill curve and never below its floor
	local turns = {}
	for turn = 1, 200 do
		local c = drops.drop_chance(turn)
		turns[turn] = c
		t.check(math.type(c) == "integer" and c >= config.enemy_item_drop_floor and c <= (turns[turn - 1] or 50),
			"drop chance on turn " .. turn .. ": " .. tostring(c))
	end
	t.check(turns[12] == 30, "halfway to the floor on turn 12, got " .. turns[12])
	t.note(string.format("drop chance: turn 1 %d, 6 %d, 12 %d, 20 %d, 30 %d, 50 %d", turns[1], turns[6], turns[12], turns[20], turns[30], turns[50]))
	config.enemy_item_drop_chance, config.enemy_item_drop_floor = 100, 100

	-- the roll only picks items that can drop
	local seen_zero = false
	for _ = 1, 200 do
		if (tonumber(items.get(drops.roll()).drop_weight) or 0) <= 0 then seen_zero = true end
	end
	t.check(not seen_zero, "never rolls a drop_weight 0 item")

	-- the roll scales with the campaign: scenario 1 favours cheap items, scenario 5 dear ones
	local scen = 1
	rawset(_G, "wc2_scenario", { is_human_side = function(s) return s == 1 end, scenario_num = function() return scen end })
	local cheap, dear = { points = 10, drop_weight = 1 }, { points = 50, drop_weight = 1 }
	t.check(drops.weight(cheap) > 10 * drops.weight(dear), "scenario 1: a 10-point item outweighs a 50-point one 10x")
	local function avg_points(n)
		local sum = 0
		for _ = 1, n do sum = sum + (tonumber(items.get(drops.roll()).points) or 0) end
		return sum / n
	end
	local early = avg_points(300)
	scen = 5
	t.check(drops.weight(dear) > drops.weight(cheap), "scenario 5: the 50-point item outweighs the 10-point one")
	local late = avg_points(300)
	t.note(string.format("average rolled points: scenario 1 %.1f, scenario 5 %.1f", early, late))
	t.check(late > early + 10, "later scenarios roll dearer items")
	scen = 1

	-- campaign start: 2 items each, once even if wc2_start fires twice
	wml.variables.wc2_scenario = 1
	local start_before = #items.stash(1)
	wesnoth.game_events.fire("wc2_start")
	wesnoth.game_events.fire("wc2_start")
	t.check(#items.stash(1) == start_before + config.start_items, "campaign start gives " .. config.start_items
		.. " items once, got " .. (#items.stash(1) - start_before))
	t.check(#items.stash(2) == 0, "not to a non-player side")
	for _ = 1, #items.stash(1) - start_before do items.take(1, items.stash(1)[#items.stash(1)]) end
	wml.variables.wc2_scenario = nil

	-- a quest reward goes to the stash
	local before = #items.stash(1)
	local got = drops.reward(1, 3, 3)
	t.check(got and #items.stash(1) == before + 1, "a quest reward lands in the stash")
	for _ = 1, #items.stash(1) - before do items.take(1, items.stash(1)[#items.stash(1)]) end

	-- 1. a recruited level 2 enemy carries items, as many as its slots at 100%, none over the cap
	wesnoth.units.create({ type = "Spearman", side = 1, id = "hero" }):to_map(4, 4)
	wesnoth.units.create({ type = "Orcish Warrior", side = 2, id = "foe" }):to_map(4, 5)
	wesnoth.game_events.fire("recruit", 4, 5)
	local carried = items.equipped(wesnoth.units.get("foe"))
	t.check(#carried == 2, "a level 2 enemy carries 2 items at 100%, got " .. #carried)
	local ok = true
	for _, e in ipairs(carried) do
		local it = items.get(e.id)
		if items.kind(it) == "book" or tonumber(it.points) > config.enemy_item_max_points[1] then ok = false end
	end
	t.check(ok, "no books, nothing over scenario 1's cap")
	local was = {}
	for _, e in ipairs(carried) do was[e.id] = true end

	-- 2. it dies: one of its items drops, owned by the killer's side
	wesnoth.wml_actions.kill { id = "foe", fire_event = true, animate = false, wml.tag.secondary_unit { id = "hero" } }
	local ground = drops.ground_items(4, 5)
	if t.check(#ground == 1, "one item on the enemy's hex, got " .. #ground) then
		t.check(tonumber(ground[1].variables.wc3_owner) == 1, "owned by the killer's side")
		t.check(was[ground[1].variables.wc3_item], "it is one of the items it carried")
	end
	local dropped = ground[1] and ground[1].variables.wc3_item

	-- an enemy with no items drops nothing; level 0 enemies carry none
	wesnoth.units.create({ type = "Goblin Spearman", side = 2, id = "gob" }):to_map(7, 5)
	t.check(drops.arm(wesnoth.units.get("gob")) == 0, "a level 0 enemy carries nothing")
	wesnoth.wml_actions.kill { id = "gob", fire_event = true, animate = false }
	t.check(#drops.ground_items(7, 5) == 0, "an enemy without items drops nothing")

	-- 2. a player's own unit dying drops nothing
	wesnoth.units.create({ type = "Spearman", side = 1, id = "victim" }):to_map(6, 6)
	wesnoth.wml_actions.kill { id = "victim", fire_event = true, animate = false }
	t.check(#drops.ground_items(6, 6) == 0, "players' units don't drop items")

	-- 3. stepping on it: Leave it keeps it there, Pick up moves it to the stash
	local hero = wesnoth.units.get("hero")
	hero:to_map(4, 5)
	t.expect("item_popup", function() return -2 end)
	wesnoth.game_events.fire("moveto", 4, 5)
	t.check(#drops.ground_items(4, 5) == 1 and #items.stash(1) == 0, "Leave it: still on the ground")
	t.expect("item_popup", function(_, ctx)
		return -1
	end)
	wesnoth.game_events.fire("moveto", 4, 5)
	t.check(#drops.ground_items(4, 5) == 0, "Pick up: gone from the ground")
	t.check(items.stash(1)[1] == dropped, "Pick up: in side 1's stash")

	-- 4. victory sweeps the rest into the owner's stash (the leader-less owner falls back)
	wesnoth.units.create({ type = "Spearman", side = 1, id = "lead", canrecruit = true }):to_map(8, 6)
	drops.place(7, 3, "deathwhirl", 1)
	drops.place(8, 3, "deathwhirl", nil)
	wesnoth.game_events.fire("victory")
	t.check(#drops.ground_items(7, 3) + #drops.ground_items(8, 3) == 0, "victory: nothing left on the ground")
	t.check(#items.stash(1) == 3, "victory: both went to side 1, stash " .. table.concat(items.stash(1), ","))
end)
