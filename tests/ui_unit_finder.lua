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

	local function xs(ctx)
		local out = {}
		for _, r in ipairs(ctx.shown) do if r.unit.x <= 5 and r.unit.y == 3 then out[#out + 1] = r.unit.x end end
		return table.concat(out, ",")
	end
	t.expect("unit_finder", function(_, ctx)
		t.check(#ctx.shown == #wesnoth.units.find_on_map { side = 1 }, "opens with every unit listed")
		t.check(xs(ctx):sub(1, 1) == "3", "most wounded first, got " .. xs(ctx))
		ctx.search("regenerates")
		t.check(xs(ctx) == "5", "an ability finds the troll, got " .. xs(ctx))
		ctx.search("captain")
		t.check(xs(ctx) == "3,4", "a type name finds the captains, got " .. xs(ctx))
		ctx.search("farmer")
		t.check(xs(ctx) == "4", "an item finds its wearer, got " .. xs(ctx))
		ctx.search("captain farmer")
		t.check(xs(ctx) == "4", "every word must match, got " .. xs(ctx))
		ctx.search("zzz")
		t.check(#ctx.shown == 0, "nonsense finds nothing")
		ctx.search("captain")
		ctx.sort_by("xp")
		t.check(xs(ctx) == "4,3", "XP: closest to levelling first, got " .. xs(ctx))
		ctx.sort_by("xp")
		t.check(xs(ctx) == "3,4", "the same heading again reverses, got " .. xs(ctx))
		t.check(ctx.quick[1] == "leadership", "the most shared ability is the first quick pick, got " .. tostring(ctx.quick[1]))
		return nil
	end)
	finder.show(1)

	-- sorting
	wesnoth.units.get(3, 3).moves, wesnoth.units.get(4, 3).moves, wesnoth.units.get(5, 3).moves = 1, 5, 2
	local units = finder.rows(wesnoth.units.find_on_map { side = 1, id = "u3,u4,u5" }) -- not the test leader
	finder.sort(units, "xp")
	t.check(units[1].unit.x == 4, "XP sort: most experienced first")
	finder.sort(units, "hp")
	t.check(units[1].unit.x == 3, "HP sort: most wounded first")
	finder.sort(units, "mp")
	t.check(units[1].unit.x == 4, "MP sort: most moves first")

	t.expect("unit_finder", function(_, ctx)
		ctx.search("farmer")
		ctx.pick_unit(1)
		return 1 -- Go to
	end)
	local target = finder.show(1)
	t.check(target and target.x == 4, "Go to returns the amulet wearer")
end)
