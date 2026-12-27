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
		return -1
	end)
	local res = poi.merc_choose(offers, 15)
	t.check(res.hire == "Spearman:" .. offers[1].cost, "hire the Spearman, got " .. tostring(res.hire))

	t.expect("merc", function() return -2 end)
	t.check(poi.merc_choose(offers, 200).hire == "", "Leave hires nothing")
end)
