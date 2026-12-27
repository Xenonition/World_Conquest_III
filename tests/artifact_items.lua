-- Test: WC2 artifacts reach players as WC3 items. Run by tests/artifact_items.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_artifact_items")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/effects.lua")
	t.stub("wc2_scenario", { is_human_side = function(s) return s == 1 end })
	t.stub("wc2_utils", { menu_item = function() end, global_vars = {}, get_wc2_data = function() return {} end })
	t.stub("wc2_convert", { wml_to_lon = function() return {} end })
	local wc3 = t.stub("wc3", {})
	wc3.items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	wc3.config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	wc3.config.wc3_drop_chance = 0
	wc3.config.wc3_drop_from_leaders = false
	wc3.item_drops = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_drops.lua")
	wc3.item_drops.init(wc3.items, wc3.config)
	local artifacts = wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/artifacts.lua")
	artifacts.drop_message = function() end -- a narrator message would wait for a click
	local items, drops = wc3.items, wc3.item_drops

	t.check(items.by_artifact(1) == "adamant_armor", "artifact 1 is Adamant armor, got " .. tostring(items.by_artifact(1)))
	t.check(items.by_artifact(3) == nil, "the retired Azure pearl has no WC3 item")
	local armor = items.get("adamant_armor")
	local card = items.card(armor)
	t.check(card:find("Loyal", 1, true) and card:find("steadfast", 1, true), "card: steadfast and loyal")

	-- 1. a delivery (invest, bonus point, caravan, shop) goes to the stash
	artifacts.place_item(4, 4, 1, 1)
	t.check(items.stash(1)[1] == "adamant_armor" and #drops.ground_items(4, 4) == 0, "placed for side 1: in the stash")
	local hero = wesnoth.units.create({ type = "Spearman", side = 1, id = "hero" })
	hero:to_map(4, 4)
	artifacts.give_item(hero, 2, true)
	t.check(items.stash(1)[2] == "assassins_ring", "given to a player's unit: in the stash")
	for obj in wml.child_range(wml.get_child(wesnoth.units.get("hero").__cfg, "modifications"), "object") do
		t.check(not obj.wc2_atrifact_id, "no WC2 artifact object on the player's unit")
	end

	-- 2. equipped, the ported artifact makes its holder loyal
	t.check(items.equip(wesnoth.units.get("hero"), "adamant_armor"), "equip Adamant armor")
	t.check(wesnoth.units.get("hero").upkeep == "loyal", "loyal after equipping, got " .. tostring(wesnoth.units.get("hero").upkeep))

	-- 3. an enemy carrying an artifact drops the WC3 item for its killer
	local foe = wesnoth.units.create({ type = "Orcish Grunt", side = 2, id = "foe" })
	foe:add_modification("object", { wc2_atrifact_id = 1, wc2_is_artifact = true })
	foe:to_map(4, 5)
	wesnoth.wml_actions.kill { id = "foe", fire_event = true, animate = false, wml.tag.secondary_unit { id = "hero" } }
	local ground = drops.ground_items(4, 5)
	t.check(#ground == 1 and ground[1].variables.wc3_item == "adamant_armor" and tonumber(ground[1].variables.wc3_owner) == 1,
		"the enemy's artifact lies on the ground as the WC3 item, owned by the killer")
end)
