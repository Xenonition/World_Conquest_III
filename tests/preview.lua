-- Opens one dialog with sample data, for looking at it: python tools/preview_ui.py <name>.
-- Each entry calls the real dialog function, so what shows is what players get.
local ROOT = "~add-ons/World_Conquest_III/lua/"
rawset(_G, "wc3", {
	config = wesnoth.dofile(ROOT .. "wc3/config.lua"),
	dialog_utils = wesnoth.dofile(ROOT .. "wc3/dialog_utils.lua"),
	items = wesnoth.dofile(ROOT .. "wc3/items.lua"),
})

local previews = {}

function previews.merc()
	local offers = {}
	for _, id in ipairs { "Spearman", "White Mage", "Elvish Sorceress" } do
		local ut = wesnoth.unit_types[id]
		offers[#offers + 1] = { type_id = id, utype = ut, cost = ut.cost }
	end
	wesnoth.dofile(ROOT .. "wc3/poi.lua").merc_choose(offers, 32)
end

function previews.trading_post()
	local offers = {}
	for i, id in ipairs { "healing_potion", "adamant_armor", "deathwhirl" } do
		offers[#offers + 1] = { id = id, item = wc3.items.get(id), cost = 25 * i }
	end
	wesnoth.dofile(ROOT .. "wc3/poi.lua").trade_choose(offers, 60)
end

function previews.invest()
	rawset(_G, "wc2_color", { tc_text = function(s) return tostring(s) end, tc_image = function(s) return s end })
	wesnoth.dofile(ROOT .. "game_mechanics/invest/invest_show_dialog.lua") {
		gold_available = true, items_available = { "adamant_armor", "deathwhirl" },
		heroes_available = { "Spearman", "White Mage" }, pick_number = 1, pick_total = 2,
	}
end

function previews.gacha()
	rawset(_G, "wc2_scenario", { scenario_num = function() return 1 end,
		experience_penalty = function() return wml.tag.effect { apply_to = "max_experience", increase = "0%" } end })
	rawset(_G, "wc2_heroes", { generate_traits = function() return {} end,
		hero_overlay_object = function() return wml.tag.object {} end })
	wc3.poi = wesnoth.dofile(ROOT .. "wc3/poi.lua")
	wc3.unit_pool = { get = function() return { "White Mage" } end, level_range_for_scenario = function() return 2, 2 end,
		pick_random = function() return "White Mage" end }
	wesnoth.sides[1].gold = 300
	wesnoth.dofile(ROOT .. "wc3/gacha_hero.lua").show(1, 0)
end

function previews.items()
	rawset(_G, "wc2_scenario", { is_human_side = function(s) return s <= 2 end })
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	wesnoth.units.create({ type = "Elvish Captain", side = 1, id = "hero", name = "Sample" }):to_map(5, 5)
	wc3.items.equip(wesnoth.units.get("hero"), "adamant_armor")
	wc3.items.equip(wesnoth.units.get("hero"), "deathwhirl")
	for _, id in ipairs { "thunder_blade", "leather_armour", "lucky_farmers_amulet", "healing_potion" } do
		if wc3.items.get(id) then wc3.items.give(1, id) end
	end
	wesnoth.dofile(ROOT .. "wc3/ui/unit_items.lua").bind(wc3.items).choose(wesnoth.units.get("hero"), 1)
end

-- the same with four slots, long names and long effects
function previews.items_full()
	rawset(_G, "wc2_scenario", { is_human_side = function(s) return s <= 2 end })
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	wesnoth.units.create({ type = "Ancient Lich", side = 1, id = "hero", name = "Sample" }):to_map(5, 5)
	for _, id in ipairs { "lucky_farmers_amulet", "adamant_armor", "axe_of_perun", "absence_of_purpose_and_meaning" } do
		wc3.items.equip(wesnoth.units.get("hero"), id)
	end
	for _, id in ipairs { "ashes_of_dead_suns", "aevyns_wrath", "leather_armour", "healing_potion", "avenging_fire", "deathwhirl" } do
		wc3.items.give(1, id)
	end
	wesnoth.dofile(ROOT .. "wc3/ui/unit_items.lua").bind(wc3.items).choose(wesnoth.units.get("hero"), 1)
end

-- the WoCopedia on "Your training", with the real trainers
function previews.trainings()
	for _, name in ipairs { "utils", "color", "training" } do
		if name == "utils" then rawset(_G, "wc2_convert", wesnoth.dofile(ROOT .. "shared_utils/wml_converter.lua")) end
		rawset(_G, "wc2_" .. name, wesnoth.dofile(ROOT .. "game_mechanics/" .. name .. ".lua"))
	end
	for _, res in ipairs(wesnoth.scenario.resources) do
		if res.id == "wc3_trainer_data" then
			wc2_utils.world_conquest_data = { trainer = wml.get_child(res, "world_conquest_data") }
		end
	end
	wc2_training.set_level(1, 3, 2)
	wc2_training.set_level(1, 6, 1)
	wesnoth.dofile(ROOT .. "wc3/ui/catalogue.lua").show("training:0")
end

-- closing the dialog closes the game
return function(name)
	previews[name]()
	wesnoth.wml_actions.endlevel { test_result = "pass", linger_mode = false }
end
