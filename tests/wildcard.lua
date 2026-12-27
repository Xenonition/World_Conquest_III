-- Test: The Wildcard's roll. Run by tests/wildcard.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_wildcard")

t.run(function()
	local wildcard = wesnoth.dofile("~add-ons/World_Conquest_III/lua/era/wildcard.lua")
	-- the era's factions, as lua/era/era.lua reads them
	local factions, wild = {}, nil
	for side in wml.child_range(wml.variables.wc3_test_era, "multiplayer_side") do
		local f = wml.get_child(side, "world_conquest_data")
		if f then
			f.id, f.name = side.id, side.name
			factions[#factions + 1] = f
			if f.wc3_wildcard then wild = side end
		end
	end
	t.check(wild, "The Wildcard is in the era")
	-- the lobby offers one placeholder leader; the real one is rolled from wc3_leaders
	t.check(wild and wild.leader == "WC3 Wildcard Leader" and wesnoth.unit_types[wild.leader],
		"lobby leader is the placeholder, got " .. tostring(wild and wild.leader))
	local wcd = wild and wml.get_child(wild, "world_conquest_data")
	local leaders = stringx.split(wcd and wcd.wc3_leaders or "")
	t.check(#leaders > 20, "many possible leaders, got " .. #leaders)
	for _, id in ipairs(leaders) do t.check(wesnoth.unit_types[id], "leader type exists: " .. id) end

	-- what era.lua's prestart uses: the broadcast roll decodes to 8 "A,B" pairs
	local synced = wildcard.synced_roll(factions)
	t.check(#synced == 8, "synced_roll gives 8 pairs, got " .. #synced)
	for _, p in ipairs(synced) do t.check(#stringx.split(p) == 2, "pair has 2 types: " .. p) end

	local pool = wildcard.pool(factions)
	local sizes = {}
	for _, r in ipairs(wildcard.ROLES) do
		sizes[#sizes + 1] = r .. " " .. #pool[r] .. " (" .. table.concat(pool[r], ", ") .. ")"
		t.check(#pool[r] >= 2, "role " .. r .. " has at least 2 units, got " .. #pool[r])
	end
	t.note(table.concat(sizes, "\n"))

	local healers = {}
	for _, id in ipairs(pool.healer) do healers[id] = true end
	for run = 1, 20 do
		local pairs_list = wildcard.roll(factions)
		t.check(#pairs_list == 8, "8 pairs, got " .. #pairs_list)
		local seen, n, healer, singles = {}, 0, false, 0
		for _, p in ipairs(pairs_list) do
			local two = stringx.split(p)
			t.check(#two == 2, "each slot names 2 types: " .. p)
			if two[1] == two[2] then singles = singles + 1; two = { two[1] } end
			for _, id in ipairs(two) do
				t.check(not seen[id], "no unit twice: " .. id)
				seen[id] = true
				n = n + 1
				if healers[id] then healer = true end
				t.check(wesnoth.unit_types[id] and wesnoth.unit_types[id].level <= 1, "level 0-1 recruit: " .. id)
			end
		end
		t.check(singles == wildcard.SINGLES, wildcard.SINGLES .. " single-unit slots, got " .. singles)
		t.check(n == 16 - wildcard.SINGLES, (16 - wildcard.SINGLES) .. " recruits, got " .. n)
		t.check(healer, "a healer every roll")
		if run == 1 then t.note("example roll: " .. table.concat(pairs_list, " | ")) end
	end
end)
