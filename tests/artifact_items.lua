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
	-- an artifact that removes a special only to add it back doesn't say it loses it
	local ring = items.card(items.get("assassins_ring"))
	t.check(ring:find("backstab", 1, true) and not ring:find("loses", 1, true), "assassin's ring card: gains backstab, loses nothing: " .. ring)
	-- WC2's loyal rule is a plain effect of those items, listed on the card
	t.check(items.card(items.get("assassins_ring")):find("Loyal (no upkeep)", 1, true), "artifact card says it makes the unit loyal")
	t.check(not items.card(items.get("healing_potion")):find("Loyal", 1, true), "a LotI item doesn't")
	-- an ability removed to make room for the one added reads as a replacement, not a loss
	local herald = items.card(items.get("herald_armor"))
	t.check(herald:find("Replaces darkness", 1, true) and not herald:lower():find("loses", 1, true),
		"herald armor card: replaces darkness, loses nothing: " .. herald)

	-- potions, books and food from WC2 are consumables: used once, no slot, still make loyal
	for _, id in ipairs({ "forbidden_grimoire", "tome_of_secrets", "trolls_blood_potion", "holy_water", "melange" }) do
		t.check(items.kind(items.get(id)) == "book", id .. " is a consumable")
	end
	local reader = wesnoth.units.create({ type = "Spearman", side = 1, id = "reader" })
	reader:to_map(6, 6)
	local xp = reader.max_experience
	t.check(items.use(reader, "tome_of_secrets"), "tome of secrets can be used")
	reader = wesnoth.units.get("reader")
	t.check(reader.max_experience < xp and #items.equipped(reader) == 0, "it lowers XP needed and takes no slot")
	t.check(reader.status.loyal or reader.upkeep == "loyal", "a used WC2 artifact still makes the unit loyal")
	local ghoul = wesnoth.units.create({ type = "Ghoul", side = 1, id = "ghoul" })
	ghoul:to_map(7, 7)
	t.check(not items.use(ghoul, "melange"), "melange can't be used on the undead (its filter)")
	reader:erase(); wesnoth.units.get("ghoul"):erase()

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

	t.check(drops, "drops loaded")
end)
