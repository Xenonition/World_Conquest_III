-- Test: what player units are worth to the enemy AI. Run by tests/target_value.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_target_value")
wesnoth.dofile("~add-ons/World_Conquest_III/tests/debug_setup.lua")()
wc3.target_value = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/target_value.lua")
local tv = wc3.target_value
local map = wesnoth.current.map

local function clear()
	for _, u in ipairs(wesnoth.units.find_on_map {}) do if not (u.canrecruit and u.side == 2) then u:erase() end end
end
local function put(type, side, id, x, y, leader)
	wesnoth.units.create({ type = type, side = side, id = id, name = id, canrecruit = leader or false, random_traits = false }):to_map(x, y)
	return wesnoth.units.get(x, y)
end

-- 1. The numbers
local function numbers()
	clear()
	local cost, cap = wesnoth.unit_types["Swordsman"].cost, wc3.config.ai_value_cap
	local price = function(id) return wc3.item_drops.price(wc3.items.get(id)) end
	local function is(u, want, what) t.check(tv.of(u) == want, string.format("%s: %d, wanted %d", what, tv.of(u), want)) end
	local u = put("Swordsman", 1, "plain", 5, 5)
	is(u, cost, "plain")
	-- training: an unnamed object on every recruit, not an investment in this one
	u:add_modification("object", { wml.tag.effect { apply_to = "hitpoints", increase_total = 1, heal_full = true } })
	is(wesnoth.units.get(5, 5), cost, "trained")
	wc3.items.equip(wesnoth.units.get(5, 5), "leather_armour")
	is(wesnoth.units.get(5, 5), math.min(cost + price("leather_armour"), cost * cap), "with an item")
	for i, buff in ipairs(wc3.config.shrine_buffs) do
		-- as a shrine gives it, and as the gacha does; the retired traits are ordinary ones (strong, quick)
		local want = cost + (buff.trait and buff.weight == 0 and 0 or wc3.config.ai_value_per_buff)
		local a = put("Swordsman", 1, "shrine", 7, 5)
		if buff.trait then a:add_modification("trait", buff.trait) else a:add_modification("object", { wml.tag.effect(buff.effect) }) end
		is(wesnoth.units.get(7, 5), want, "shrine buff " .. tostring(buff.name))
		put("Swordsman", 1, "gacha", 7, 5)
		wc3.gacha_hero.apply_bonuses(wesnoth.units.get(7, 5), { tostring(i) })
		is(wesnoth.units.get(7, 5), want, "gacha bonus " .. tostring(buff.name))
	end
	local l = put("Swordsman", 1, "leader", 9, 5, true)
	is(l, cost * wc3.config.ai_value_leader, "leader")
	put("Swordsman", 1, "capped", 11, 5)
	for _ = 1, 20 do wc3.gacha_hero.apply_bonuses(wesnoth.units.get(11, 5), { "1" }) end
	is(wesnoth.units.get(11, 5), cost * cap, "cap")

	-- refresh changes the cost and nothing else; the boss's roster value stays
	local gold = wc3.boss_scaling.measure().value
	local before = {}
	for _, v in ipairs(wesnoth.units.find_on_map { side = 1 }) do before[v.id] = wml.tostring(v.__cfg):gsub("\n%s*cost=[^\n]*", "") end
	tv.refresh()
	local changed = 0
	for _, v in ipairs(wesnoth.units.find_on_map { side = 1 }) do
		local after = wml.tostring(v.__cfg):gsub("\n%s*cost=[^\n]*", "")
		t.check(after == before[v.id], v.id .. " is otherwise the same")
		t.check(v.cost == tv.of(v), v.id .. " has its value")
		if v.cost ~= cost then changed = changed + 1 end
	end
	t.check(changed == 4, "four units worth more, got " .. changed)
	t.check(gold > cost * 5, "items and buffs count for the boss army")
	t.check(wc3.boss_scaling.measure().value == gold, "the AI value doesn't change it")
end

-- 2. Real AI turns: who does the AI attack first? The two targets swap places every turn.
local ROUNDS = 6
local cases = {
	{ "a geared hero", function(x) wc3.items.equip(put("Swordsman", 1, "hero", x, 5), "deathwhirl") end, 5, 6 },
	{ "a leader", function(x) put("Swordsman", 1, "hero", x, 5, true) end, 5, 6 },
	{ "the same without the new values", function(x) wc3.items.equip(put("Swordsman", 1, "hero", x, 5), "deathwhirl") end, 0, 4, true },
	{ "a hero it can hardly hurt", function(x)
		wc3.items.equip(put("Swordsman", 1, "hero", x, 5), "deathwhirl")
		wesnoth.units.get(x, 5):add_modification("object", { wml.tag.effect { apply_to = "resistance", replace = true,
			wml.tag.resistance { blade = 20, pierce = 20, impact = 20 } } })
	end, 0, 3 },
}
local first, tally, n = nil, {}, 0
wesnoth.game_events.add_repeating("attack", function()
	local ec = wesnoth.current.event_context
	if wesnoth.current.side == 2 and not first then first = wesnoth.units.get(ec.x2, ec.y2).id end
end)
local function case_of(i) return cases[(i - 1) // ROUNDS + 1] end
wesnoth.game_events.add_repeating("side 2 turn refresh", function()
	local c = case_of(n)
	if c and not c[5] then tv.refresh() end
end)

local function round()
	clear()
	local boss = wesnoth.units.find_on_map { side = 2, canrecruit = true }[1]
	if boss.x ~= map.playable_width or boss.y ~= 1 then boss:to_map(map.playable_width, 1) end
	wesnoth.sides[2].gold = 0
	put("Swordsman", 1, "far", 1, map.playable_height, true)
	local hx, px = 5, 11
	if n % 2 == 0 then hx, px = px, hx end
	case_of(n)[2](hx)
	put("Swordsman", 1, "plain", px, 5)
	for i, x in ipairs { 7, 8, 9 } do put("Orcish Warrior", 2, "orc" .. i, x, 7) end
end

wesnoth.game_events.add_repeating("side 1 turn refresh", function()
	local ok, err = pcall(function()
		if n == 0 then
			for x = 1, map.playable_width do for y = 1, map.playable_height do map[{ x, y }] = "Gg" end end
			numbers()
			wesnoth.sides[2].variables.wc3_is_neutral = true -- keeps the AI director and its tactics out of it
			wesnoth.wml_actions.modify_side { side = 2, wml.tag.ai { passive_leader = true, aggression = 0.3 } }
		else
			local c = case_of(n)
			tally[c] = (tally[c] or 0) + (first == "hero" and 1 or 0)
			first = nil
		end
		n = n + 1
		if case_of(n) then round() end
	end)
	t.check(ok, "Lua error: " .. tostring(err))
	if ok and case_of(n) then wesnoth.wml_actions.end_turn {} return end
	for _, c in ipairs(cases) do
		t.note(string.format("%s: attacked first %d of %d", c[1], tally[c] or -1, ROUNDS))
		t.check(tally[c] and tally[c] >= c[3] and tally[c] <= c[4], c[1] .. ": out of range")
	end
	t.note(t.failures == 0 and "all checks passed" or t.failures .. " checks failed")
	wesnoth.wml_actions.endlevel { test_result = t.failures == 0 and "pass" or "fail", linger_mode = true }
end)
