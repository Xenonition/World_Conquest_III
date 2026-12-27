-- Test: item popups. Run by tests/ui_item_popup.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_item_popup")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local popup = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/item_popup.lua").bind(items)
	local g = {}
	t.stub("wc2_utils", { global_vars = g })
	local item = items.get("deathwhirl")

	t.expect("item_popup", function() return -2 end)
	t.check(not popup.pickup(item, "Aelthas"), "Leave it: not picked up")
	t.expect("item_popup", function(_, ctx) ctx.set_dont_ask(true); return -1 end)
	t.check(popup.pickup(item, "Aelthas"), "Pick up")
	t.check(rawget(_G, "wc2_utils").global_vars.skip_pickup_dialog, "Don't ask again is remembered")
	t.check(popup.pickup(item, "Aelthas"), "after Don't ask again, picks up without a dialog")
	t.expect("item_popup", function() return -1 end)
	popup.remind(item)
end)
