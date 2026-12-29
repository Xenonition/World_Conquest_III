-- Test: blacksmith. Run by tests/ui_blacksmith.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_blacksmith")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local smith = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/blacksmith.lua").bind(items, config)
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
	items.give(1, "deathwhirl")
	t.expect("blacksmith", function(_, ctx)
		t.check(#ctx.rows == 1 and #ctx.refused == 1, "the cheapest item is named apart, not offered")
		ctx.select(1)
		t.check(ctx.can_melt, "Melt is on for Deathwhirl")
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
		t.check(#ctx.rows + #ctx.refused == 2, "the reopened dialog lists the new stash")
		t.check(ctx.shows_forged, "and shows what was forged")
		if #ctx.rows > 0 then
			ctx.select(1)
			t.check(not ctx.shows_forged, "until another item is selected")
		end
		return -2
	end)
	t.check(smith.choose(1, forged).item == nil, "closing returns nothing to melt")

	wesnoth.sides[1].variables.wc3_melts_left = 0
	items.give(1, "deathwhirl")
	t.check(smith.melt(1, "deathwhirl") == nil, "no melts left: refused")
end)
