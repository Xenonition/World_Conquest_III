-- Test: the shop dialog. Run by tests/ui_shop.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_shop")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local bought = {}
	local real = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/upgrades.lua")
	real.init(config)
	local upgrades = {
		price_at = real.price_at,
		get_price = function(_, id) return real.price_at(id, 0) end,
		get_count = function() return 0 end,
		purchase = function(side, id) bought[#bought + 1] = side .. ":" .. id end,
	}
	local wc3 = t.stub("wc3", {})
	wc3.items, wc3.config, wc3.upgrades = items, config, upgrades
	wc3.dialog_utils = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/dialog_utils.lua")
	t.stub("wc2_scenario", { scenario_num = function() return 2 end, is_human_side = function(s) return s <= 2 end })
	for _, g in ipairs({ "wc2_training", "loti" }) do t.stub(g, false) end
	t.stub("wc2_utils", { menu_item = function() end, global_vars = {} })
	wc3.item_drops = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_drops.lua")
	wc3.item_drops.init(items, config)
	local shop = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/shop.lua")
	shop.init(config, upgrades)
	wesnoth.sides[1].gold = 500

	t.expect("shop", function(_, ctx)
		-- one list: items are items (WC2 artifacts roll like the rest), all different
		t.check(#ctx.shown == config.wc3_shop_item_slots, "Items tab lists config.wc3_shop_item_slots items, got " .. #ctx.shown)
		local seen = {}
		for _, it in ipairs(ctx.shown) do
			t.check(not seen[it.id], "no item offered twice: " .. tostring(it.id))
			seen[it.id] = true
			t.check(it.category == "wc3", "Items tab row is a WC3 item")
			t.check(not tostring(it.card):gsub("<i>.-</i>", ""):find("point"), "the item card hides points (flavour aside)")
		end
		ctx.select(1)
		local first = ctx.shown[1].id
		ctx.buy()
		t.check(ctx.shown[1].sold, "bought item shows as sold")
		ctx.tab("upgrades")
		t.check(#ctx.shown == 10 and ctx.shown[1].category == "upgrade", "Upgrades tab lists 10 upgrades, got " .. #ctx.shown)
		ctx.select(1)
		ctx.buy()
		-- Undo forgets the last purchase and gives the gold back
		local gold = ctx.gold()
		ctx.select(1)
		local price = ctx.shown[1].price
		ctx.buy()
		t.check(ctx.gold() < gold and ctx.shown[1].owned == 2, "a second castle hex can be bought")
		ctx.undo()
		t.check(ctx.gold() == gold and ctx.shown[1].owned == 1 and ctx.shown[1].price == price, "Undo takes it back: gold, count and price")
		ctx.select(2)
		ctx.buy()
		ctx.undo()
		t.check(#ctx.bought == 2, "two purchases left, got " .. #ctx.bought)
		-- the blacksmith: 100, then more charges from 50 gold
		ctx.select(8)
		local smith = ctx.shown[8]
		t.check(smith.id == "blacksmith" and smith.price == 100, "the first blacksmith costs 100, got " .. smith.price)
		ctx.buy()
		t.check(smith.price == 50 and shop.detail_text(smith):find("Adds 3 smith charges", 1, true), "a second one 50, for charges: " .. shop.detail_text(smith))
		ctx.buy()
		t.check(smith.price == 80 and smith.owned == 2, "a third one 80, got " .. smith.price)
		ctx.undo()
		ctx.undo()
		t.check(smith.price == 100 and smith.owned == 0, "Undo goes all the way back")
		ctx.tab("heroes")
		t.check(#ctx.shown == 0, "no hero rows without a unit pool")
		ctx.first = first
		return -2
	end)
	shop.show_for_side(1)
	t.check(#items.stash(1) == 1, "one item in the stash, got " .. #items.stash(1))
	t.check(bought[1] == "1:castle_hex", "castle hex upgrade bought, got " .. tostring(bought[1]))
	t.check(wesnoth.sides[1].gold < 500, "gold spent")
	t.check(#bought == 1, "the undone purchases never happen, got " .. table.concat(bought, ", "))

	-- prices and smith charges by number bought
	local vars = wesnoth.sides[1].variables
	local prices, charges = {}, {}
	for n = 0, 4 do
		vars["wc3_upgrades.blacksmith"] = n
		prices[#prices + 1], charges[#charges + 1] = real.get_price(1, "blacksmith"), real.smith_charges(1)
	end
	t.check(table.concat(prices, ",") == "100,50,80,128,205", "blacksmith prices: " .. table.concat(prices, ","))
	t.check(table.concat(charges, ",") == "0,4,7,10,13", "smith charges: " .. table.concat(charges, ","))
	t.check(real.price_at("castle_hex", 1) == 80 and real.price_at("castle_hex", 2) == 128, "other upgrades cost 60% more each time")
	vars["wc3_upgrades.blacksmith"] = nil

	-- nobody pays for what they undid
	local before, stash = wesnoth.sides[1].gold, #items.stash(1)
	t.expect("shop", function(_, ctx) ctx.buy(); ctx.undo(); ctx.undo(); return -2 end)
	shop.show_for_side(1)
	t.check(wesnoth.sides[1].gold == before and #items.stash(1) == stash, "buy, undo, leave: nothing changed")

	-- Village Levy is bought once; the others can be bought again
	wesnoth.sides[1].gold = 1000
	local function levy(ctx)
		ctx.tab("upgrades")
		for i, it in ipairs(ctx.shown) do if it.id == "village_levy" then ctx.select(i) return it end end
	end
	t.expect("shop", function(_, ctx)
		local it = levy(ctx)
		t.check(it.price == config.upgrade_prices.village_levy and not it.sold, "on sale, " .. it.price .. " gold")
		ctx.buy() ctx.buy()
		t.check(it.sold and #ctx.bought == 1, "a second one can't be bought")
		ctx.undo()
		t.check(not it.sold and it.owned == 0 and ctx.gold() == 1000, "Undo puts it back on sale")
		return -2
	end)
	shop.show_for_side(1)
	upgrades.get_count = function(_, id) return id == "village_levy" and 1 or 0 end
	t.expect("shop", function(_, ctx)
		t.check(levy(ctx).sold, "once you have it, it is sold")
		ctx.buy()
		t.check(#ctx.bought == 0 and not ctx.shown[1].sold, "and only that one")
		return -2
	end)
	shop.show_for_side(1)
	upgrades.get_count = function() return 0 end

	-- the WoCopedia button: the real catalogue at the selected item, then the shop as it was
	wesnoth.sides[1].gold = 500
	wc3.catalogue = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/catalogue.lua")
	local id, left
	t.expect("shop", function(_, ctx)
		ctx.select(1)
		ctx.buy()
		ctx.select(3)
		id, left = ctx.shown[3].id, ctx.gold()
		return 20
	end)
	t.expect("catalogue", function(_, ctx)
		t.check(ctx.current == "item:" .. id, "the WoCopedia opens at the item, got " .. tostring(ctx.current))
		return -2
	end)
	local army_item, army_coming
	wc3.army = { show = function(_side, item, coming) army_item, army_coming = item, coming end }
	t.expect("shop", function(_, ctx)
		t.check(ctx.selected() == 3 and ctx.shown[1].sold and ctx.gold() == left, "same row, purchase and gold")
		return 21 -- Your army
	end)
	t.expect("shop", function(_, ctx)
		t.check(army_item and army_item.id == id and #army_coming == 1 and army_coming[1] == ctx.shown[1].id,
			"Your army gets the selected item and what is bought")
		t.check(ctx.selected() == 3 and ctx.shown[1].sold and ctx.gold() == left, "and comes back the same way")
		ctx.tab("upgrades")
		ctx.select(2)
		return 20
	end)
	t.expect("catalogue", function(_, ctx)
		t.check(ctx.current and not ctx.current:find("^item:"), "an upgrade opens the front page, got " .. tostring(ctx.current))
		return -2
	end)
	t.expect("shop", function(_, ctx)
		local row, tab = ctx.selected()
		t.check(row == 2 and tab == "upgrades", "same tab and row, got " .. tostring(tab) .. " " .. row)
		ctx.undo()
		t.check(ctx.gold() == 500, "Undo still works after the WoCopedia")
		return -2
	end)
	shop.show_for_side(1)
	t.check(wesnoth.sides[1].gold == 500 and #items.stash(1) == stash, "looking things up costs nothing")

	-- hotseat: it shows the player it was opened for, not whoever is looking at the map
	t.expect("catalogue", function()
		t.check(wc3.catalogue.sources().side() == 2, "the WoCopedia is player 2's")
		return -2
	end)
	wc3.catalogue.show(nil, nil, nil, 2)
end)
