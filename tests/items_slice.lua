-- Test: WC3 item system, phase 4 first slice. Run by tests/items_slice.cfg.
-- Every failed check is logged as "wc3 test FAIL: ..."; the scenario ends pass or fail.

wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")

-- Messages also go to the WML variable wc3_test_log (the log file is not always there on
-- Windows).
local failures = 0
local log_lines = {}
local function note(line)
	log_lines[#log_lines + 1] = line
	wml.variables.wc3_test_log = table.concat(log_lines, "\n")
end
local function check(cond, msg)
	if not cond then
		failures = failures + 1
		wesnoth.log("error", "wc3 test FAIL: " .. msg)
		note("FAIL: " .. msg)
	end
	return cond
end
local function info(msg)
	wesnoth.log("info", "wc3 test: " .. msg)
	note(msg)
end

local DTYPES = { "blade", "pierce", "impact", "fire", "cold", "arcane" }
local TERRAINS = { flat = "Gt", forest = "Ft", hills = "Ht", village = "Vt" }

-- The stats an item can change, as a table and as one comparable string
local function stats(u)
	local s = { hp = u.max_hitpoints, moves = u.max_moves, res = {}, hit = {}, atk = {} }
	local r = wml.get_child(u.__cfg, "resistance")
	for _, t in ipairs(DTYPES) do s.res[t] = 100 - r[t] end
	for k, code in pairs(TERRAINS) do s.hit[k] = wesnoth.units.chance_to_be_hit(u, code) end
	for _, a in ipairs(u.attacks) do s.atk[a.name] = { damage = a.damage, number = a.number } end
	local parts = { "hp=" .. s.hp, "mv=" .. s.moves }
	for _, t in ipairs(DTYPES) do parts[#parts + 1] = t .. "=" .. s.res[t] end
	for _, k in ipairs({ "flat", "forest", "hills", "village" }) do parts[#parts + 1] = k .. "=" .. s.hit[k] end
	local names = {}
	for n in pairs(s.atk) do names[#names + 1] = n end
	table.sort(names)
	for _, n in ipairs(names) do parts[#parts + 1] = n .. "=" .. s.atk[n].damage .. "-" .. s.atk[n].number end
	s.str = table.concat(parts, " ")
	return s
end

-- Stats with and without the unit's WC3 items, both rebuilt by the engine from the same cfg,
-- so the difference is the items alone (not whatever LotI's builder last wrote).
local function with_and_without(u)
	local a = wesnoth.units.create(u.__cfg)
	a:transform(a.type)
	local b = wesnoth.units.create(u.__cfg)
	b:remove_modifications({ wc3_item = "lucky_farmers_amulet" }, "object")
	b:remove_modifications({ wc3_item = "deathwhirl" }, "object")
	return stats(a), stats(b)
end

local function place(type, x, y, extra)
	local cfg = { type = type, side = 1, random_traits = false, generate_name = false }
	for k, v in pairs(extra or {}) do cfg[k] = v end
	wesnoth.units.create(cfg):to_map(x, y) -- fires unit placed: LotI's builder runs
	return wesnoth.units.get(x, y)
end

local function round(x) return math.floor(x + 0.5) end

-- Expected item effects, checked against the same unit without its items
local function check_items(u, label, with_deathwhirl)
	local w, wo = with_and_without(u)
	check(w.hp - wo.hp == 16, label .. ": amulet +16 HP, got " .. (w.hp - wo.hp))
	local arcane = math.max(0, math.min(10, 70 - wo.res.arcane))
	check(w.res.arcane - wo.res.arcane == arcane, label .. ": amulet arcane +" .. arcane .. ", got " .. (w.res.arcane - wo.res.arcane))
	local dodge = with_deathwhirl and 0.9 * 0.95 or 0.9
	for k in pairs(TERRAINS) do
		local expect = wo.hit[k] >= 20 and math.max(20, round(wo.hit[k] * dodge)) or wo.hit[k]
		if with_deathwhirl then
			expect = math.max(20, round(round(wo.hit[k] * 0.9) * 0.95))
		end
		check(w.hit[k] == expect, string.format("%s: dodge on %s: %d -> expected %d, got %d", label, k, wo.hit[k], expect, w.hit[k]))
	end
	if with_deathwhirl then
		local sw, swo = w.atk.sword, wo.atk.sword
		check(sw and swo and sw.damage == swo.damage + round(swo.damage * 0.4),
			label .. ": deathwhirl sword +40% damage")
		check(w.atk.bow and wo.atk.bow and w.atk.bow.damage == wo.atk.bow.damage, label .. ": deathwhirl leaves the bow alone")
		check(w.moves - wo.moves == 1, label .. ": deathwhirl +1 move")
		local blade = math.max(0, math.min(5, 80 - wo.res.blade))
		check(w.res.blade - wo.res.blade == blade, label .. ": deathwhirl blade +" .. blade)
	end
	info(label .. ": with items " .. w.str)
end

local function run_tests()
-------------------------------------------------------------------------------
-- 0. LotI's Lua loaded from the wc3_loti_lua resource (regression: under 1.18's strict
--    globals, its loader once read an unset global and stopped)
-------------------------------------------------------------------------------
if not check(type(wesnoth.wml_actions.set_wrath_intensity) == "function", "LotI's Lua is loaded") then
	return
end
check(wesnoth.update_stats == nil or wesnoth.update_stats({ x = 1 }).x == 1, "LotI's stat builder is gone")
-- what replaces it (lua/wc3/unit_rules.lua); campaign_main.lua inits it in a real game
local rules = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/unit_rules.lua")
rules.init()
do
	local u = place("Elvish Fighter", 11, 7)
	wesnoth.game_events.fire("unit placed", 11, 7)
	u = wesnoth.units.get(11, 7)
	local legacy
	for adv in wml.child_range(wml.get_child(u.__cfg, "modifications"), "advancement") do
		if adv.id and adv.id:find("legacy") then legacy = adv.id end
	end
	check(legacy, "a placed unit gets a legacy")
	check(u:matches({ ability = "wc3_cap_physical" }), "a placed unit gets the resistance caps")
	-- caps: 95% blade resistance from an effect shows as 80%
	u:add_modification("object", { { "effect", { apply_to = "resistance", replace = true, { "resistance", { blade = 5, fire = 5, arcane = 5 } } } } })
	u = wesnoth.units.get(11, 7)
	-- resistance_against gives the resistance in %
	check(u:resistance_against("blade") == 80 and u:resistance_against("fire") == 90 and u:resistance_against("arcane") == 70,
		string.format("caps 80/90/70, got %d/%d/%d", u:resistance_against("blade"), u:resistance_against("fire"),
			u:resistance_against("arcane")))
	-- placing it again changes nothing (same legacy, one caps object)
	wesnoth.game_events.fire("unit placed", 11, 7)
	local caps = 0
	for obj in wml.child_range(wml.get_child(wesnoth.units.get(11, 7).__cfg, "modifications"), "object") do
		if obj.wc3_caps then caps = caps + 1 end
	end
	check(caps == 1, "caps added once, got " .. caps)
	-- build-up abilities survive a rebuild
	wesnoth.wml_actions.set_wrath_intensity { id = u.id, set = 6 }
	wesnoth.wml_actions.update_stats { x = 11, y = 7 }
	local wrath = wml.get_child(wml.get_child(wesnoth.units.get(11, 7).__cfg, "abilities"), "damage", "latent_wrath")
	check(wrath and wrath.add == 6, "wrath 6 kept through a rebuild, got " .. tostring(wrath and wrath.add))
	wesnoth.units.get(11, 7):erase()
end

-------------------------------------------------------------------------------
-- 1. LotI bonus attack (an advancement with apply_to=bonus_attack)
-------------------------------------------------------------------------------
do
	local u = place("Elvish Nightprowler LotI", 3, 7)
	local berserk
	-- LotI keeps a type's real AMLAs on a hidden type "Advancing<type>" (loti/utils/amla.cfg)
	for adv in wml.child_range(wesnoth.unit_types["Advancing" .. u.type].__cfg, "advancement") do
		if adv.id == "berserk" then berserk = adv end
	end
	check(berserk, "Nightprowler has the berserk advancement")
	local bow
	for _, a in ipairs(u.attacks) do if a.name == "bow" then bow = { damage = a.damage, number = a.number } end end
	u:add_modification("advancement", berserk)

	local function bonus_ok(unit, label)
		local n, atk = 0, nil
		for _, a in ipairs(unit.attacks) do
			if a.name == "bow_berserk" then n = n + 1 atk = a end
		end
		if not check(n == 1, label .. ": one bow_berserk attack, got " .. n) then return end
		check(atk.damage == round(bow.damage * 0.7) and atk.number == round(bow.number * 0.6),
			string.format("%s: bow_berserk %d-%d from bow %d-%d", label, atk.damage, atk.number, bow.damage, bow.number))
		check(atk.range == "ranged", label .. ": bow_berserk is ranged")
	end
	bonus_ok(u, "bonus attack added")
	u:transform(u.type)
	bonus_ok(wesnoth.units.get(3, 7), "bonus attack after transform")
	wesnoth.wml_actions.update_stats { x = 3, y = 7 }
	bonus_ok(wesnoth.units.get(3, 7), "bonus attack after [update_stats]")
	bonus_ok(wesnoth.units.create(wesnoth.units.get(3, 7).__cfg), "bonus attack after save/load")
end

-------------------------------------------------------------------------------
-- 2. Two items on a level 2 unit, through rebuilds, save/load and a level-up
-------------------------------------------------------------------------------
do
	local u = place("Elvish Captain", 5, 7)
	check(items.slots(u) == 2, "level 2 unit has 2 slots, got " .. items.slots(u))
	items.give(1, "lucky_farmers_amulet")
	items.give(1, "deathwhirl")
	check(#items.stash(1) == 2, "stash holds 2 items")
	check(items.take(1, "lucky_farmers_amulet") and items.take(1, "deathwhirl"), "take both from the stash")
	check(#items.stash(1) == 0, "stash empty after taking")

	local ok, why = items.equip(u, "deathwhirl", "bow")
	check(not ok, "deathwhirl refuses a ranged attack (" .. tostring(why) .. ")")
	check(items.equip(u, "lucky_farmers_amulet"), "equip amulet")
	check(items.equip(u, "deathwhirl", "sword"), "equip deathwhirl on the sword")
	check(not items.equip(u, "lucky_farmers_amulet"), "a third item doesn't fit")
	check(#items.equipped(u) == 2, "two items equipped")

	u = wesnoth.units.get(5, 7)
	check_items(u, "equipped", true)
	local before = stats(u).str

	u:transform(u.type)
	u = wesnoth.units.get(5, 7)
	check_items(u, "after transform", true)

	wesnoth.wml_actions.update_stats { x = 5, y = 7 }
	u = wesnoth.units.get(5, 7)
	check_items(u, "after [update_stats]", true)

	local loaded = wesnoth.units.create(u.__cfg)
	check(stats(loaded).str == stats(u).str, "save/load keeps the stats: " .. stats(loaded).str .. " vs " .. stats(u).str)
	info("before rebuilds " .. before)

	u.advances_to = { "Elvish Marshal" }
	u.experience = u.max_experience
	u:advance(false, true)
	u = wesnoth.units.get(5, 7)
	check(u.type == "Elvish Marshal", "advanced to Elvish Marshal, got " .. u.type)
	check(items.slots(u) == 3, "level 3 unit has 3 slots")
	check(#items.equipped(u) == 2, "items kept through the level-up")
	check_items(u, "after level-up", true)
end

-------------------------------------------------------------------------------
-- 3. Replacing destroys the old item; level 0 carries nothing
-------------------------------------------------------------------------------
do
	local u = place("Elvish Fighter", 7, 7)
	check(items.slots(u) == 1, "level 1 unit has 1 slot")
	check(items.equip(u, "lucky_farmers_amulet"), "equip amulet on level 1")
	local hp_with = wesnoth.units.get(7, 7).max_hitpoints
	check(not items.equip(wesnoth.units.get(7, 7), "deathwhirl", "sword"), "full unit refuses without a replace slot")
	check(items.equip(wesnoth.units.get(7, 7), "deathwhirl", "sword", 1), "replace slot 1 with deathwhirl")
	u = wesnoth.units.get(7, 7)
	local eq = items.equipped(u)
	check(#eq == 1 and eq[1].id == "deathwhirl", "only deathwhirl is equipped after replacing")
	check(u.max_hitpoints == hp_with - 16, "amulet's +16 HP is gone after replacing")

	local z = place("Walking Corpse", 9, 7)
	check(items.slots(z) == 0, "level 0 unit has no slots")
	check(not items.equip(z, "lucky_farmers_amulet"), "level 0 unit can't equip")
end

end

local ok, err = pcall(run_tests)
check(ok, "Lua error: " .. tostring(err))
info(failures == 0 and "all checks passed" or (failures .. " checks failed"))
-- Also to userdata/persist/wc3_test.cfg, which tools/run_tests.py prints
wesnoth.wml_actions.set_global_variable { namespace = "wc3_test", from_local = "wc3_test_log",
	to_global = "wc3_items_slice", side = "global", immediate = true }
wesnoth.wml_actions.endlevel { test_result = failures == 0 and "pass" or "fail", linger_mode = true }
