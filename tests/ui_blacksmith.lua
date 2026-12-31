-- Test: blacksmith. Run by tests/ui_blacksmith.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_blacksmith")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local smith = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/blacksmith.lua").bind(items, config,
		function(it) return math.max(5, 20 + math.floor(2 * tonumber(it.points) + 0.5)) end,
		function() return 4 end)
	local cat = items.catalog()
	cat.test_book = { id = "test_book", name = "Test Book", kind = "book", points = 1 }
	local cheapest
	for id, it in pairs(cat) do
		if items.kind(it) ~= "book" and (not cheapest or (tonumber(it.points) < tonumber(cat[cheapest].points))
			or (tonumber(it.points) == tonumber(cat[cheapest].points) and id < cheapest)) then cheapest = id end
	end
	t.note("cheapest " .. cheapest .. " (" .. cat[cheapest].points .. ")")

	t.check(smith.meltable(cat.deathwhirl), "Deathwhirl can be melted")
	t.check(not smith.meltable(cat[cheapest]), "the cheapest item can't be melted")
	t.check(not smith.meltable(cat.test_book), "books can't be melted")
	local c = smith.candidates(cat.deathwhirl)
	local ok = #c > 0
	for _, id in ipairs(c) do
		if tonumber(cat[id].points) > tonumber(cat.deathwhirl.points) - config.blacksmith_point_loss or items.kind(cat[id]) == "book" then ok = false end
	end
	t.check(ok, "Deathwhirl forges only non-book items worth 5 less, " .. #c .. " candidates")
	local in_c = {}
	for _, id in ipairs(c) do in_c[id] = true end

	wesnoth.sides[1].variables.wc3_melts_left = 4
	items.give(1, cheapest)
	items.give(1, "test_book")
	items.give(1, "deathwhirl")
	t.expect("blacksmith", function(_, ctx)
		t.check(#ctx.rows == 3 and ctx.selected.id == "deathwhirl", "the whole stash is listed, what can be melted first")
		t.check(ctx.can_melt, "Melt is on for Deathwhirl")
		ctx.select(2)
		t.check(ctx.selected.id == cheapest and not ctx.can_melt, "and off for the cheapest item")
		ctx.select(3)
		t.check(ctx.selected.id == "test_book" and not ctx.can_melt, "and off for a book")
		ctx.select(1)
		return 1
	end)
	local res = smith.choose(1)
	t.check(res.item == "deathwhirl", "melt Deathwhirl")
	local forged = smith.melt(1, res.item)
	t.check(in_c[forged], "forged one of the candidates, got " .. tostring(forged))
	t.check(wesnoth.sides[1].variables.wc3_melts_left == 3, "one charge used")
	local stash = table.concat(items.stash(1), ",")
	t.check(not stash:find("deathwhirl") and stash:find(forged), "stash: Deathwhirl gone, forged item in, got " .. stash)

	t.expect("blacksmith", function(_, ctx)
		t.check(#ctx.rows == 3, "the reopened dialog lists the new stash")
		t.check(ctx.selected.id == forged and ctx.selected.forged, "with the forged item on top and selected")
		t.check(ctx.can_melt == smith.meltable(cat[forged]), "ready to melt again if it isn't the weakest")
		return -2
	end)
	t.check(smith.choose(1, forged).item == nil, "closing returns nothing to melt")

	wesnoth.sides[1].variables.wc3_melts_left = 0
	items.give(1, "deathwhirl")
	t.expect("blacksmith", function(_, ctx)
		t.check(not ctx.can_melt, "no charges left: Melt is off")
		return 1
	end)
	smith.choose(1)
	t.check(smith.melt(1, "deathwhirl") == nil, "no charges left: refused")

	t.check(smith.scrap(1, "deathwhirl") == nil, "nor scrap")

	wesnoth.sides[1].variables.wc3_melts_left = 5
	for _, id in ipairs(items.stash(1)) do items.take(1, id) end
	for _, id in ipairs { "deathwhirl", "test_book", cheapest } do items.give(1, id) end
	t.expect("blacksmith", function(_, ctx)
		ctx.select(2)
		return 2
	end)
	res = smith.choose(1)
	local picked = res.item
	t.check(res.scrap and res.row == 2 and picked ~= "deathwhirl", "an item that can't be melted can be scrapped")
	local gold = wesnoth.sides[1].gold
	local paid = smith.scrap(1, picked)
	t.check(paid == smith.scrap_value(cat[picked]) and paid >= 1, "for its scrap value, " .. tostring(paid))
	t.check(wesnoth.sides[1].gold == gold + paid and math.type(paid) == "integer", "paid in whole gold")
	t.check(#items.stash(1) == 2 and wesnoth.sides[1].variables.wc3_melts_left == 4, "one item gone, one charge used")
	t.check(smith.scrap(1, picked) == nil, "an item you don't have can't be scrapped")
	t.expect("blacksmith", function(_, ctx)
		t.check(ctx.selected == ctx.rows[2], "the next item is selected")
		return -2
	end)
	smith.choose(1, nil, res.row)

	-- Fuse
	for _, id in ipairs(items.stash(1)) do items.take(1, id) end
	for _, id in ipairs { "deathwhirl", "deathwhirl", "leather_armour", "test_book" } do items.give(1, id) end
	t.expect("blacksmith", function(_, ctx)
		ctx.select(4)
		t.check(ctx.selected.id == "test_book" and not ctx.can_add, "a book can't be fused")
		for i = 1, 2 do ctx.select(i) ctx.add() end
		t.check(#ctx.chosen == 2 and not ctx.can_fuse, "two items: not yet")
		ctx.add()
		t.check(#ctx.chosen == 1, "an item can be taken out again")
		ctx.add()
		ctx.select(3)
		ctx.add()
		t.check(ctx.can_fuse, "three items: ready")
		return 3
	end)
	res = smith.choose(1)
	local parts = stringx.split(res.fuse)
	table.sort(parts)
	t.check(table.concat(parts, ",") == "deathwhirl,deathwhirl,leather_armour", "the three go in, got " .. tostring(res.fuse))
	local new = smith.fuse(1, res.fuse)
	t.check(new and new ~= "deathwhirl" and new ~= "leather_armour" and items.kind(cat[new]) ~= "book", "fused into another item, " .. tostring(new))
	stash = table.concat(items.stash(1), ",")
	t.check(stash == "test_book," .. new, "stash: the three gone, the new one in, got " .. stash)
	t.check(wesnoth.sides[1].variables.wc3_melts_left == 3, "one charge used")
	items.give(1, "deathwhirl")
	t.check(smith.fuse(1, "deathwhirl,deathwhirl,deathwhirl") == nil and smith.fuse(1, "deathwhirl," .. new .. ",test_book") == nil
		and smith.fuse(1, "deathwhirl," .. new) == nil and #items.stash(1) == 3 and wesnoth.sides[1].variables.wc3_melts_left == 3,
		"items you don't have, a book or only two: refused, nothing lost")

	-- nobody can aim: whatever goes in, no item comes out often. Exact odds, over every share.
	local by_points = {}
	for id, it in pairs(cat) do if smith.fusable(it) then by_points[#by_points + 1] = id end end
	table.sort(by_points, function(a, b)
		local pa, pb = tonumber(cat[a].points), tonumber(cat[b].points)
		if pa ~= pb then return pa < pb end
		return a < b
	end)
	local worst, worst_text, n = 0, "", #by_points
	for _, q in ipairs { 0.001, 0.1, 0.25, 0.5, 0.75, 0.9, 0.95, 1 } do
		local at = math.max(1, math.min(n - 2, math.floor(n * q)))
		local ids, odds, steps = { by_points[at], by_points[at + 1], by_points[at + 2] }, {}, config.fuse_pct_max - config.fuse_pct_min + 1
		for pct = config.fuse_pct_min, config.fuse_pct_max do
			local list = smith.fuse_candidates(ids, pct)
			for _, id in ipairs(list) do odds[id] = (odds[id] or 0) + 1 / #list / steps end
		end
		local top, top_id = 0, nil
		for id, o in pairs(odds) do if o > top then top, top_id = o, id end end
		t.note(string.format("fusing around %.0f points: likeliest %s, %.1f%%", tonumber(cat[ids[2]].points), top_id, top * 100))
		if top > worst then worst, worst_text = top, table.concat(ids, "+") .. " -> " .. top_id end
	end
	t.check(worst < 0.06, string.format("no item comes out of a fuse more than 6%% of the time: %s %.1f%%", worst_text, worst * 100))
end)
