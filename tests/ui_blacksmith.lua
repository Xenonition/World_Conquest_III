-- Test: blacksmith. Run by tests/ui_blacksmith.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_blacksmith")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local smith = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/blacksmith.lua").bind(items, config,
		function(it) return math.max(5, 20 + math.floor(2 * tonumber(it.points) + 0.5)) end)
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
	t.check(wesnoth.sides[1].variables.wc3_melts_left == 3, "one melt used")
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
		t.check(not ctx.can_melt, "no melts left: Melt is off")
		return 1
	end)
	smith.choose(1)
	t.check(smith.melt(1, "deathwhirl") == nil, "no melts left: refused")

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
	t.check(#items.stash(1) == 2 and wesnoth.sides[1].variables.wc3_melts_left == 0, "one item gone, no melt used")
	t.check(smith.scrap(1, picked) == nil, "an item you don't have can't be scrapped")
	t.expect("blacksmith", function(_, ctx)
		t.check(ctx.selected == ctx.rows[2], "the next item is selected")
		return -2
	end)
	smith.choose(1, nil, res.row)
end)
