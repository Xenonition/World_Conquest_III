-- Runs while the scenario of tests/fords.cfg is generated: makes real maps, checks their fords and returns a
-- small scenario whose start event (tests/fords.lua) logs the findings.
local function neighbours(x, y)
	local up = x % 2 == 0 and y or y - 1
	return { { x, y - 1 }, { x + 1, up }, { x + 1, up + 1 }, { x, y + 1 }, { x - 1, up + 1 }, { x - 1, up } }
end

return function(a)
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/map/main.lua")
	local cfg = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua").fords
	local lines, failures = {}, 0
	local groups -- what fords.lua placed: some map types have fords of their own besides
	rawset(_G, "wc3_fords_placed", function(g) groups = g end)
	local function check(ok, text) if not ok then failures = failures + 1; lines[#lines + 1] = "FAIL: " .. text end end
	for num = a.first, a.last do
		for _run = 1, a["repeat"] do
			settings.scenario_num = num
			local started = wesnoth.ms_since_init()
			local res = wc_ii_generate_scenario(a.nplayers, { id = "wc3_fords", wml.tag.scenario {} })
			local rows = {}
			for line in res.map_data:gmatch("[^\n]+") do
				local row = {}
				for code in line:gmatch("[^,]+") do row[#row + 1] = (code:gsub("^%s*%w+%s+(%S)", "%1"):gsub("%s", "")) end
				if #row > 1 then rows[#rows + 1] = row end
			end
			local function at(x, y) return rows[y + 1] and rows[y + 1][x + 1] or "" end
			local w, h = #rows[1] - 2, #rows - 2
			local owner, hexes, biggest, grounds = {}, 0, 0, 0
			for g, group in ipairs(groups) do
				hexes, biggest = hexes + #group, math.max(biggest, #group)
				for _, hex in ipairs(group) do
					owner[hex[2] * 1000 + hex[1]] = g
					check(at(hex[1], hex[2]) == "Wwf", "map " .. num .. ": no ford at " .. hex[1] .. "," .. hex[2])
				end
			end
			for g, group in ipairs(groups) do
				for _, hex in ipairs(group) do
					for _, n in ipairs(neighbours(hex[1], hex[2])) do
						check(at(n[1], n[2]) ~= "Wwf" or owner[n[2] * 1000 + n[1]] == g, "map " .. num .. ": two fords touch at " .. n[1] .. "," .. n[2])
						check(not at(n[1], n[2]):find("^[CK]"), "map " .. num .. ": a ford touches a castle at " .. n[1] .. "," .. n[2])
					end
				end
			end
			for y = 1, h do for x = 1, w do if at(x, y):find("^[GRD]") then grounds = grounds + 1 end end end
			check(biggest <= cfg.inlet_length[2], "map " .. num .. ": a ford of " .. biggest .. " hexes")
			check(hexes * 5 < grounds, "map " .. num .. ": fords cover much of the ground")
			lines[#lines + 1] = string.format("map %d, %dx%d: %d fords, %d hexes, biggest %d, %d ms", num, w, h, #groups, hexes, biggest,
				wesnoth.ms_since_init() - started)
			std_print("FORDS " .. lines[#lines])
		end
	end
	local T = wml.tag
	local grass = ("Gg, "):rep(11) .. "Gg\n"
	return {
		id = "wc3_fords", name = "Unit Test wc3_fords", turns = 2, victory_when_enemies_defeated = false,
		map_data = grass:rep(3) .. "Gg, 1 Kh, " .. ("Gg, "):rep(7) .. "2 Kh, Gg, Gg\n" .. grass:rep(4),
		T.side { side = 1, controller = "human", type = "Spearman", canrecruit = true, id = "alice", gold = 100 },
		T.side { side = 2, controller = "human", type = "Spearman", canrecruit = true, id = "bob", gold = 100, team_name = "north" },
		T.variables { fords_report = table.concat(lines, "\n"), fords_failures = failures },
		T.event { name = "start", T.lua { code = 'wesnoth.dofile("~add-ons/World_Conquest_III/tests/fords.lua")' } },
	}
end
