-- Test: the debug panel (every page and every action) and the sync check. Run by tests/ui_debug.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_debug")

t.run(function()
	local panel = wesnoth.dofile("~add-ons/World_Conquest_III/tests/debug_setup.lua")()
	local items = wc3.items
	rawset(_G, "wc3_debug_enabled", true)
	local function u() return wesnoth.units.get(6, 6) end

	-- opens the panel once: drive(ctx), then press button n of the selected entry
	local function press(page, key, n, drive)
		t.expect("debug", function(_, ctx)
			ctx.go(page)
			if drive then drive(ctx) end
			if key then t.check(ctx.select(key), page .. ": entry " .. tostring(key) .. " is listed") end
			local b = ctx.buttons[n]
			t.check(b, page .. "/" .. tostring(key) .. " has button " .. n)
			t.check(b and not b.why, page .. "/" .. tostring(key) .. " is on, got: " .. tostring(b and b.why))
			return 10 + n
		end)
		local data = panel._collect(6, 6)
		t.check(data.action ~= "", page .. "/" .. tostring(key) .. " gives an action")
		for k, v in pairs(data) do t.check(type(v) ~= "table" and type(v) ~= "userdata", "flat action: " .. k) end
		panel._apply(data)
		return data
	end
	local function amount(key, n) return function(ctx) ctx.select(key) ctx.amount(n) end end

	-- 0. The unit pool files every type under its real level (pairs() hands out types the engine
	-- has not read yet, which look like level 0: most heroes were never offered before 0.30)
	local filed, misfiled = 0, 0
	for lv = 0, 6 do
		for _i, id in ipairs(wc3.unit_pool.get(lv)) do
			filed = filed + 1
			if wesnoth.unit_types[id].level ~= lv then misfiled = misfiled + 1 end
		end
	end
	t.check(filed > 200 and misfiled == 0, string.format("unit pool: %d of %d under a wrong level", misfiled, filed))

	-- types that can't reach level 3 come up a fifth as often
	local pool = wc3.unit_pool
	t.check(pool.weight("Caribe") == 1 and pool.weight("Hunter Caribe") == 1 and pool.weight("Spearman") == 5
		and pool.weight("Royal Guard") == 5, "weights")
	local dead, draws = 0, 2000
	for _i = 1, draws do if pool.weight(pool.pick_random(2, 2)) == 1 then dead = dead + 1 end end
	local ends, all = 0, pool.get(2)
	for _i, id in ipairs(all) do if pool.weight(id) == 1 then ends = ends + 1 end end
	local want = draws * ends // (ends + 5 * (#all - ends))
	t.note(string.format("level 2: %d of %d are dead ends, drawn %d of %d (expected %d)", ends, #all, dead, draws, want))
	t.check(math.abs(dead - want) <= 60, "dead ends drawn as often as their weight says")
	t.check(#pool.sample(2, 2, 500) == #all, "a big sample holds every type once")

	-- an enemy's supply village, when its leader has walked off, died, or stands there
	local supply = wesnoth.wml_actions.wc2_map_supply_village
	supply { x = 9, y = 7, side = 2 }
	t.check(wesnoth.map.get_owner(9, 7) == 2, "village for the side whose leader walked off")
	supply { x = 9, y = 8 }
	supply { x = 9, y = 8, side = 3 }
	t.check(not wesnoth.current.map[{ 9, 8 }]:find("Vov", 1, true), "no village without anyone to own it")
	supply { x = 6, y = 6, side = 2 }
	t.check(wesnoth.map.get_owner(6, 6) == 1, "the unit standing there gets it")

	-- 1. Every entry of every page shows without an error
	t.expect("debug", function(_, ctx)
		local names = {}
		for _i, p in ipairs(ctx.pages) do
			names[#names + 1] = p.id
			ctx.go(p.id)
			for _j, r in ipairs(p.id == "items" and {} or p.rows()) do
				local d = type(r.detail) == "function" and r.detail() or r.detail
				t.check(d and d ~= "", p.id .. "/" .. r.name .. " has a text")
			end
			t.check(#ctx.shown > 0, p.id .. " has entries")
		end
		t.note("pages: " .. table.concat(names, ", "))
		-- items: all listed, filter, sort, search, leaves
		ctx.go("items")
		local total = ctx.found
		t.check(total == 479, "all items listed, got " .. total)
		t.check(ctx.shown[1].points >= ctx.shown[2].points, "most points first")
		ctx.sort(3)
		t.check(ctx.shown[1].name < ctx.shown[2].name, "by name")
		ctx.turn(1)
		t.check(ctx.view.tabs.items.leaf == 2, "next leaf")
		local sum = 0
		for k = 2, 6 do ctx.kind(k) sum = sum + ctx.found end
		t.check(sum == total, "the kinds add up to all items, got " .. sum)
		ctx.kind(1)
		ctx.search("deathwhirl")
		t.check(ctx.found == 1 and ctx.current.detail():find("points", 1, true), "search and card")
		return -2
	end)
	t.check(panel._collect(6, 6).action == "", "Close: no action")

	-- 2. Items: give, equip, drop, a book, take off
	press("items", "deathwhirl", 1)
	t.check(table.concat(items.stash(1), ",") == "deathwhirl", "Deathwhirl in the stash")
	-- the panel opens again where it was
	t.expect("debug", function(_, ctx)
		t.check(ctx.current and ctx.current.key == "deathwhirl", "opens again on the same item")
		return -2
	end)
	panel._collect(6, 6)
	local before = u().max_hitpoints
	local gear
	for _i, id in ipairs { "adamant_armor" } do gear = id end
	press("items", gear, 2, function(ctx) ctx.search(gear) end)
	t.check(#items.equipped(u()) == 1, "worn")
	t.expect("debug", function(_, ctx)
		ctx.go("items")
		t.check(ctx.buttons[2].why, "a full level 1 unit can't wear another")
		return 12
	end)
	t.expect("debug", function() return -2 end)
	t.check(panel._collect(6, 6).action == "", "a button that is off does nothing")
	press("items", gear, 3)
	t.check(#wc3.item_drops.ground_items(6, 6) == 1, "on the ground")
	press("unit", "strip", 1)
	t.check(#items.equipped(u()) == 0 and u().max_hitpoints == before, "taken off")

	-- 3. Unit: amounts, buffs, undo
	local hp, mv, dmg, str, xpmax, up = u().max_hitpoints, u().max_moves, u().attacks[1].damage, u().attacks[1].number, u().max_experience, u().upkeep
	local nattacks = #u().attacks
	press("unit", "hp", 1, amount("hp", 17))
	t.check(u().max_hitpoints == hp + 17, "+17 HP")
	press("unit", "hp", 2, amount("hp", 5))
	t.check(u().max_hitpoints == hp + 12, "-5 HP")
	press("unit", "hp", 2, amount("hp", 5000))
	t.check(u() and u().max_hitpoints >= 1, "never below 1 HP")
	press("unit", "mv", 1, amount("mv", 3))
	t.check(u().max_moves == mv + 3, "+3 moves")
	press("unit", "dmg", 1, amount("dmg", 100))
	t.check(u().attacks[1].damage == dmg * 2, "+100% damage")
	press("unit", "strikes", 1, amount("strikes", 2))
	t.check(u().attacks[1].number == str + 2, "+2 strikes")
	press("unit", "xpmod", 1, amount("xpmod", 50))
	t.check(u().max_experience > xpmax, "more XP needed")
	press("unit", "upkeep", 1)
	t.check(u().upkeep == "loyal", "free upkeep (the engine calls it loyal), got " .. tostring(u().upkeep))
	press("unit", "hero", 1)
	t.expect("debug", function(_, ctx) ctx.go("unit") ctx.select("alt") return 11 end)
	t.expect("pick", function(_, ctx) ctx.select(4) return -1 end)
	local alt = panel._collect(6, 6)
	t.check(alt.dtype == "fire", "second damage type picked")
	panel._apply(alt)
	-- every buff goes on without an error, traits and plain effects, and Undo takes all off
	for i = 1, #wc3.config.shrine_buffs do panel._apply { action = "unit_buff", x = 6, y = 6, idx = i } end
	press("unit", "undo", 1)
	t.check(u().max_hitpoints == hp and u().max_moves == mv and u().attacks[1].damage == dmg and u().attacks[1].number == str
		and u().max_experience == xpmax and u().upkeep == up,
		string.format("undo: HP %d/%d moves %d/%d damage %d/%d strikes %d/%d XP %d/%d upkeep %s/%s", u().max_hitpoints, hp, u().max_moves, mv,
			u().attacks[1].damage, dmg, u().attacks[1].number, str, u().max_experience, xpmax, tostring(u().upkeep), tostring(up)))
	local left = wml.tostring(u().__cfg):match("[^\n]*wc3_dbg[^\n]*")
	t.check(not left, "undo left " .. tostring(left))
	t.check(#u().attacks == nattacks, "undo takes added attacks off")
	press("buffs", 1, 1)
	press("unit", "undo", 1)
	press("unit", "rebuild", 1)
	t.check(u().max_hitpoints == hp, "a rebuild changes nothing")
	press("unit", "xp", 1, amount("xp", 5))
	t.check(u().experience == 5, "+5 XP")
	-- a bad amount: says so and stays open
	t.expect("debug", function(_, ctx) ctx.go("unit") ctx.select("xp") ctx.amount("abc") return 11 end)
	t.expect("debug", function(_, ctx) t.check(ctx.view.status:find("number"), "asks for a number") ctx.amount(5) return -2 end)
	panel._collect(6, 6)
	u().hitpoints = 3
	press("unit", "heal", 1)
	t.check(u().hitpoints == u().max_hitpoints, "healed")
	press("unit", "max", 1)
	t.check(#u().advances_to == 0, "highest level")
	press("unit", "legend", 1)
	t.check(u().variables.wc3_legendary, "legendary")

	-- 4. The side, and picking another side
	press("side", "clear", 1)
	t.check(#items.stash(1) == 0, "stash empty")
	press("side", "random", 1, amount("random", 30))
	t.check(#items.stash(1) == 1 and items.get(items.stash(1)[1]).points <= 30, "random item within the limit")
	local gold = wesnoth.sides[1].gold
	press("side", "gold", 2, amount("gold", 30))
	t.check(wesnoth.sides[1].gold == gold - 30, "gold taken")
	press("side", "melts", 1)
	press("side", "free", 1)
	t.check(wesnoth.sides[1].variables.wc3_dbg_free_shop, "free shop on")
	press("side", "free", 1)
	t.check(not wesnoth.sides[1].variables.wc3_dbg_free_shop, "free shop off")
	press("side", "gacha", 1)
	press("upgrades", "barracks", 1)
	press("upgrades", "barracks", 1)
	press("upgrades", "barracks", 2)
	t.check(wc3.upgrades.get_count(1, "barracks") == 1, "upgrade added and removed")
	t.expect("debug", function() return 4 end) -- ">"
	t.expect("debug", function(_, ctx)
		t.check(ctx.view.side == 2, "next side")
		ctx.go("items")
		t.check(ctx.buttons[1].why, "an enemy has no stash")
		return -2
	end)
	panel._collect(6, 6)
	press("spawn", "Spearman", 1, function(ctx) ctx.search("spearman") end)
	t.check(#wesnoth.units.find_on_map { side = 2, type = "Spearman" } == 1, "placed for side 2")

	-- 5. AI, map, boss
	press("ai", "labels", 1)
	t.check(wc3.ai_director.debug.labels_on(), "labels on")
	press("ai", "labels", 1)
	t.check(not wc3.ai_director.debug.labels_on(), "labels off")
	for _i, slot in ipairs { "strategic", "opportunistic" } do
		for i, name in ipairs(wc3.ai_director.debug.get_tactic_names()[slot]) do
			t.expect("debug", function(_, ctx) ctx.go("ai") ctx.select(2) return slot == "strategic" and 11 or 12 end)
			t.expect("pick", function(_, ctx) ctx.select(i) return -1 end)
			local data = panel._collect(6, 6)
			t.check(data.tactic == name and data.slot == slot, "force " .. name)
			panel._apply(data)
			local now = wc3.ai_director.debug.tactics_of(2)[slot]
			if now ~= "none" then
				panel._apply { action = "tactic_labels" }
				local n = select(2, tostring(wml.variables.wc3_dbg_tactic_labels):gsub("%d+,%d+", ""))
				t.note(string.format("%s: %s, %d labels", name, now, n))
				t.check(n > 0, "labels on units with a job")
				panel._apply { action = "tactic_labels" }
			end
		end
	end
	press("map", "turn", 1, amount("turn", 3))
	t.check(wesnoth.current.turn == 3, "turn 3, got " .. wesnoth.current.turn)
	panel._apply { action = "turn_limit", amount = 4 }
	panel._apply { action = "dawnbreakers" }
	t.check(wc3.boss_scaling.readout():find("army budget"), "the boss army readout")
	t.expect("debug", function(_, ctx) ctx.go("boss") ctx.select("which") return 11 end)
	t.expect("pick", function(_, ctx) ctx.select(2) return -1 end)
	panel._apply(panel._collect(6, 6))
	t.check(wml.variables.wc3_boss_force == "lich", "boss chosen")

	-- 6. Sync check
	local sync = wc3.sync_check
	local mine = sync.mine()
	t.note(string.format("fingerprint: %s, items %s, rules %s, units %s", mine.version, mine.items, mine.rules, mine.fp))
	t.check(mine.version:match("^%d+%.%d+%.%d+$"), "reads the mod's version")
	press("sync", "sync", 1)
	t.check(panel._view.sync_report:find("same as yours", 1, true), "same as itself")
	t.check(#sync.differences(mine, mine) == 0, "no difference")
	local other = { version = "0.1.0", fp = mine.fp, items = "x", rules = mine.rules }
	t.check(#sync.differences(mine, other) == 2, "version and items differ")
	t.check(#sync.differences(mine, { fp = mine.fp }) == 3, "an older version sends only its unit list")
	local h = sync._hash
	t.check(h({}):match("^h%x+$"), "never looks like a number, which WML would turn it into")
	t.check(h({ a = 1, b = { 2, 3 } }) == h({ b = { 2, 3 }, a = 1 }), "key order doesn't matter")
	t.check(h({ a = 1, b = { 2, 3 } }) ~= h({ a = 1, b = { 3, 2 } }), "values do")

	-- 7. Turn debug off
	t.expect("debug", function() return 2 end)
	panel._collect(6, 6)
	t.check(rawget(_G, "wc3_debug_enabled") == false, "debug turned off")
end)
