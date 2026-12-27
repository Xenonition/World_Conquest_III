-- Test: the shop dialog. Run by tests/ui_shop.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_shop")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local bought = {}
	local upgrades = {
		get_price = function() return 50 end,
		get_count = function() return 0 end,
		purchase = function(side, id) bought[#bought + 1] = side .. ":" .. id end,
	}
	local wc3 = t.stub("wc3", {})
	wc3.items, wc3.config, wc3.upgrades = items, config, upgrades
	wc3.dialog_utils = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/dialog_utils.lua")
	t.stub("wc2_scenario", { scenario_num = function() return 2 end, is_human_side = function(s) return s <= 2 end })
	for _, g in ipairs({ "wc2_training", "loti" }) do t.stub(g, false) end
	-- artifact 1 (adamant_armor) is for players; artifact 3 isn't (and has no WC3 version)
	t.stub("wc2_artifacts", {
		get_artifact_list = function() return { { name = "Adamant" }, { name = "Two" }, { name = "Enemy only" } } end,
		fresh_artifacts_list = function(for_type) return for_type == "player" and { 1 } or { 1, 3 } end,
	})
	local shop = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/shop.lua")
	shop.init(config, upgrades)
	wesnoth.sides[1].gold = 500

	t.expect("shop", function(_, ctx)
		t.check(#ctx.shown == 4, "Items tab lists 3 WC3 items (config.wc3_shop_item_slots) + 1 artifact, got " .. #ctx.shown)
		local art = 0
		for _, it in ipairs(ctx.shown) do
			if it.id == "adamant_armor" then art = art + 1 end
			t.check(it.category == "wc3", "Items tab row is a WC3 item")
			t.check(not tostring(it.card):gsub("<i>.-</i>", ""):find("point"), "the item card hides points (flavour aside)")
		end
		t.check(art == 1, "the player artifact is offered once, as its WC3 item")
		ctx.select(1)
		local first = ctx.shown[1].id
		ctx.buy()
		t.check(ctx.shown[1].sold, "bought item shows as sold")
		ctx.tab("upgrades")
		t.check(#ctx.shown == 8 and ctx.shown[1].category == "upgrade", "Upgrades tab lists 8 upgrades, got " .. #ctx.shown)
		ctx.select(1)
		ctx.buy()
		ctx.tab("heroes")
		t.check(#ctx.shown == 0, "no hero rows without a unit pool")
		ctx.first = first
		return -2
	end)
	shop.show_for_side(1)
	t.check(#items.stash(1) == 1, "one item in the stash, got " .. #items.stash(1))
	t.check(bought[1] == "1:castle_hex", "castle hex upgrade bought, got " .. tostring(bought[1]))
	t.check(wesnoth.sides[1].gold < 500, "gold spent")
end)
