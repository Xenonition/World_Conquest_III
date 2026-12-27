-- Test: unit finder. Run by tests/ui_unit_finder.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_unit_finder")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	local wc3 = t.stub("wc3", {})
	wc3.items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local finder = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/unit_finder.lua")
	local function place(type, x, y, extra)
		local cfg = { type = type, side = 1, random_traits = false, generate_name = false, id = "u" .. x }
		for k, v in pairs(extra or {}) do cfg[k] = v end
		wesnoth.units.create(cfg):to_map(x, y)
		return wesnoth.units.get(x, y)
	end
	place("Elvish Captain", 3, 3, { hitpoints = 10, experience = 5, moves = 1 })
	place("Elvish Captain", 4, 3, { experience = 90, moves = 5 })
	place("Troll Whelp", 5, 3, { moves = 2 }) -- regenerates
	t.check(wc3.items.equip(wesnoth.units.get(4, 3), "lucky_farmers_amulet"), "equip amulet")

	t.expect("unit_finder", function(_, ctx)
		local names = {}
		for _, tag in ipairs(ctx.tags) do names[#names + 1] = tag.name end
		t.note("abilities: " .. table.concat(names, ", "))
		local regen
		for i, tag in ipairs(ctx.tags) do if tag.id == "regenerates" then regen = i end end
		if t.check(regen, "regenerates is listed") then
			ctx.pick_tag(regen)
			t.check(#ctx.shown == 1 and ctx.shown[1].type == "Troll Whelp", "regenerates finds the troll")
		end
		ctx.set_mode(3) -- Items
		t.check(#ctx.tags == 1 and ctx.tags[1].id == "lucky_farmers_amulet", "Items mode lists the amulet")
		t.check(#ctx.shown == 1 and ctx.shown[1].x == 4, "amulet finds its wearer")
		ctx.set_mode(1)
		ctx.pick_tag(1)
		return nil
	end)
	finder.show(1)

	-- sorting, without the tag filter
	wesnoth.units.get(3, 3).moves, wesnoth.units.get(4, 3).moves, wesnoth.units.get(5, 3).moves = 1, 5, 2
	local units = wesnoth.units.find_on_map { side = 1, id = "u3,u4,u5" } -- not the test leader
	finder.sort(units, "xp")
	t.check(units[1].x == 4, "XP sort: most experienced first")
	finder.sort(units, "hp")
	t.check(units[1].x == 3, "HP sort: most wounded first")
	finder.sort(units, "mp")
	t.check(units[1].x == 4, "MP sort: most moves first")

	t.expect("unit_finder", function(_, ctx)
		ctx.set_mode(3)
		ctx.pick_unit(1)
		return 1 -- Go to
	end)
	local target = finder.show(1)
	t.check(target and target.x == 4, "Go to returns the amulet wearer")
end)
