-- Test: blacksmith. Run by tests/ui_blacksmith.cfg.
local t = wesnoth.dofile("~add-ons/wc2-extras/tests/lib.lua")("wc3_ui_blacksmith")

t.run(function()
	local items = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/items.lua")
	local config = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/config.lua")
	local smith = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/ui/blacksmith.lua").bind(items, config)
	local cat = items.catalog()
	-- a cheap item, so Deathwhirl (39) and the amulet (23.6) have something to forge
	cat.test_trinket = { id = "test_trinket", name = "Test Trinket", points = 3,
		{ "effect", { apply_to = "hitpoints", increase_total = 1 } } }
	cat.test_book = { id = "test_book", name = "Test Book", kind = "book", points = 1 }

	t.check(smith.meltable(cat.deathwhirl), "Deathwhirl can be melted")
	t.check(not smith.meltable(cat.test_trinket), "the cheapest item can't be melted")
	t.check(not smith.meltable(cat.test_book), "books can't be melted")
	local c = smith.candidates(cat.lucky_farmers_amulet)
	t.check(#c == 1 and c[1] == "test_trinket", "the amulet (23.6) forges only the trinket, got " .. table.concat(c, ","))
	t.check(#smith.candidates(cat.deathwhirl) == 2, "Deathwhirl (39) can forge the amulet or the trinket")

	wesnoth.sides[1].variables.wc3_melts_left = 4
	items.give(1, "test_trinket")
	items.give(1, "deathwhirl")
	t.expect("blacksmith", function(_, ctx)
		ctx.select(1)
		t.check(not ctx.can_melt, "Melt is off for the trinket")
		ctx.select(2)
		t.check(ctx.can_melt, "Melt is on for Deathwhirl")
		return 1
	end)
	local res = smith.choose(1)
	t.check(res.item == "deathwhirl", "melt Deathwhirl")
	local forged = smith.melt(1, res.item)
	t.check(forged == "lucky_farmers_amulet" or forged == "test_trinket", "forged a cheaper item, got " .. tostring(forged))
	t.check(wesnoth.sides[1].variables.wc3_melts_left == 3, "one melt used")
	local stash = table.concat(items.stash(1), ",")
	t.check(not stash:find("deathwhirl") and stash:find(forged), "stash: Deathwhirl gone, forged item in, got " .. stash)

	t.expect("blacksmith", function(_, ctx)
		t.check(#ctx.rows == 2, "the reopened dialog lists the new stash")
		return -2
	end)
	t.check(smith.choose(1, forged).item == nil, "closing returns nothing to melt")

	wesnoth.sides[1].variables.wc3_melts_left = 0
	items.give(1, "deathwhirl")
	t.check(smith.melt(1, "deathwhirl") == nil, "no melts left: refused")
end)
