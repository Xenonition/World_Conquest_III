-- Test: the AI leader guard. Run by tests/ai_guard.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ai_guard")

t.run(function()
	local director = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ai_director.lua")
	director.config = { leader_guard_count = 2, leader_guard_distance = 5, leader_guard_restation = 3 }
	local side = 2
	for _, u in ipairs(wesnoth.units.find_on_map { side = side }) do u:erase() end
	local function put(type, x, y, id, leader)
		wesnoth.units.create { type = type, side = side, id = id, canrecruit = leader or false,
			random_traits = false, generate_name = false }:to_map(x, y)
	end
	put("Orcish Warrior", 8, 4, "leader", true)
	-- three equal-HP units: the guard must pick two without erroring, the same two every time
	put("Orcish Grunt", 9, 4, "grunt_c")
	put("Orcish Grunt", 9, 5, "grunt_a")
	put("Orcish Grunt", 7, 4, "grunt_b")
	local ok, err = pcall(director._maintain_guard, side)
	if t.check(ok, "guard with equal-HP candidates runs: " .. tostring(err)) then
		local g = director._guards()[side]
		t.check(g and #g.unit_ids == 2, "two guards picked, got " .. tostring(g and #g.unit_ids))
		if g then
			table.sort(g.unit_ids)
			t.check(g.unit_ids[1] == "grunt_a" and g.unit_ids[2] == "grunt_b",
				"ties go by id: " .. table.concat(g.unit_ids, ","))
		end
	end
end)
