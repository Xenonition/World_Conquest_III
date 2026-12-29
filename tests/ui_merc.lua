-- Test: mercenary camp dialog. Run by tests/ui_merc.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_merc")

t.run(function()
	local wc3 = t.stub("wc3", {})
	wc3.config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	wc3.dialog_utils = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/dialog_utils.lua")
	local poi = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/poi.lua")
	local offers = {}
	for _, id in ipairs({ "Spearman", "Dwarvish Steelclad", "White Mage" }) do
		local ut = wesnoth.unit_types[id]
		offers[#offers + 1] = { type_id = id, utype = ut, cost = math.floor(ut.cost / 2) }
	end

	t.expect("merc", function(_, ctx)
		t.check(#ctx.offers == 3, "three offers")
		ctx.select(2)
		t.check(not ctx.can_hire, "can't afford the Steelclad with 15 gold")
		ctx.select(1)
		t.check(ctx.can_hire, "can afford the Spearman")
		t.check(ctx.detail:find("Attacks", 1, true) and ctx.detail:find("first strike", 1, true),
			"its attacks and special are explained: " .. ctx.detail)
		ctx.select(3)
		t.check(ctx.detail:find("Abilities", 1, true) and ctx.detail:find("Weapon specials", 1, true),
			"the White Mage's abilities and specials are explained: " .. ctx.detail)
		ctx.select(1)
		return -1
	end)
	local res = poi.merc_choose(offers, 15)
	t.check(res.hire == "Spearman:" .. offers[1].cost, "hire the Spearman, got " .. tostring(res.hire))

	t.expect("merc", function() return -2 end)
	t.check(poi.merc_choose(offers, 200).hire == "", "Leave hires nothing")

	-- trading post: three items, the card shown, buy one you can afford
	wc3.items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local goods = {}
	for _, id in ipairs({ "adamant_armor", "tome_of_secrets", "healing_potion" }) do
		goods[#goods + 1] = { id = id, item = wc3.items.get(id), cost = id == "adamant_armor" and 90 or 20 }
	end
	t.expect("trading_post", function(_, ctx)
		t.check(#ctx.offers == 3, "three goods")
		ctx.select(1)
		t.check(not ctx.can_buy, "can't afford the armour with 30 gold")
		ctx.select(2)
		t.check(ctx.can_buy, "can afford the tome")
		t.check(ctx.detail:find(tostring(goods[2].item.name), 1, true), "the selected item's card is shown")
		return -1
	end)
	local bought = poi.trade_choose(goods, 30)
	t.check(bought.buy == "tome_of_secrets:20", "buy the tome, got " .. tostring(bought.buy))
	t.expect("trading_post", function() return -2 end)
	t.check(poi.trade_choose(goods, 200).buy == "", "Leave buys nothing")
end)
