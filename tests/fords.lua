-- Test: fords. Reports what tests/fords_generate.lua found in real maps, then checks the rules on a made-up
-- map many times over. Run by tests/fords.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_fords")

t.run(function()
	t.note(tostring(wml.variables.fords_report))
	t.check(wml.variables.fords_failures == 0, "the generated maps break a rule")
	t.check(tostring(wml.variables.fords_report):find("map 3"), "three maps were made")

	local fords = wesnoth.dofile("~add-ons/World_Conquest_III/lua/map/postgeneration_utils/fords.lua")
	local cfg = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua").fords
	-- 40 x 40: sea in the west, a castle in two corners, villages, a forest, a wall
	local function code(x, y)
		if x <= 6 then return x <= 4 and "Wo" or "Ww" end
		if (x == 10 and y == 5) or (x == 36 and y == 36) then return "Kh" end
		if (x == 11 and y == 5) or (x == 35 and y == 36) then return "Ch" end
		if x % 9 == 0 and y % 9 == 0 then return "Gg^Vh" end
		if x > 20 and x < 25 and y > 10 and y < 20 then return "Gg^Fp" end
		if x == 30 and y < 15 then return "Xu" end
		return y % 7 == 0 and "Re" or "Gg"
	end
	local blocked = {}
	for x = 1, 40 do blocked[20 * 1000 + x] = true end -- row 20 is taken
	local sums, none = { ponds = 0, inlets = 0, pools = 0 }, { ponds = 0, inlets = 0 }
	for _ = 1, 40 do
		local groups, counts = fords.plan(code, 40, 40, { { 10, 5 } }, { { 36, 36 } }, blocked, cfg)
		local owner = {}
		for g, group in ipairs(groups) do
			t.check(#group <= cfg.inlet_length[2], "a ford of " .. #group .. " hexes")
			for _, hex in ipairs(group) do
				local x, y = hex[1], hex[2]
				t.check(code(x, y):find("^[GR]") and not code(x, y):find("%^"), "only plain ground changes, not " .. code(x, y))
				t.check(y ~= 20, "a taken hex changed")
				for _, c in ipairs { { 10, 5 }, { 11, 5 }, { 36, 36 }, { 35, 36 } } do
					t.check(wesnoth.map.distance_between(hex, c) >= cfg.castle_distance, "too close to a castle: " .. x .. "," .. y)
				end
				owner[y * 1000 + x] = g
			end
		end
		for g, group in ipairs(groups) do
			for _, hex in ipairs(group) do
				for _, n in ipairs { wesnoth.map.get_adjacent_hexes(hex[1], hex[2]) } do
					local o = owner[(n.y or n[2]) * 1000 + (n.x or n[1])]
					t.check(not o or o == g, "two fords touch")
				end
			end
		end
		t.check(counts.pools <= cfg.pools_max, "too many pools")
		for k, n in pairs(counts) do sums[k] = sums[k] + n end
		if counts.inlets == 0 then none.inlets = none.inlets + 1 end
	end
	t.note(string.format("40 made-up maps: %d ponds, %d inlets, %d pools; %d without an inlet", sums.ponds, sums.inlets, sums.pools, none.inlets))
	t.check(sums.ponds > 40 and sums.ponds < 40 * 16 * 0.6, "some villages have a pond, most don't: " .. sums.ponds)
	t.check(sums.inlets > 0 and none.inlets > 0, "some maps have inlets, some don't")
	t.check(sums.pools > 40, "pools appear")
end)
