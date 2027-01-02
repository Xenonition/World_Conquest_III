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

-- the game's own trainers, with two trainings taken
local function load_training()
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
end

-- the WoCopedia on "Your training"
function previews.trainings()
	load_training()
	wesnoth.dofile(ROOT .. "wc3/ui/catalogue.lua").show("training:0")
end

local ui = wesnoth.dofile(ROOT .. "wc3/ui/common.lua")

-- Runs open() and calls drive(ctx) once the dialog has filled itself, to show another tab or row.
local function with_ctx(open, drive)
	local show = ui.show
	ui.show = function(name, layout, preshow, postshow, ctx)
		return show(name, layout, function(dialog) preshow(dialog); drive(ctx) end, postshow, ctx)
	end
	open()
	ui.show = show
end

-- everything invest can offer, two picks made
function previews.invest()
	rawset(_G, "wc2_color", { tc_text = function(s) return tostring(s) end, tc_image = function(s) return s end })
	load_training()
	local show = wesnoth.dofile(ROOT .. "game_mechanics/invest/invest_show_dialog.lua")
	with_ctx(function()
		show { gold_available = true, picks = 2, trainings_available = { 3, 4, 5 },
			items_available = { "adamant_armor", "deathwhirl", "thunder_blade", "healing_potion", "lucky_farmers_amulet" },
			heroes_available = { "Spearman", "White Mage", "Elvish Captain", "Troll", "Dune Captain" } }
	end, function(ctx) ctx.toggle(1) ctx.toggle(8) end)
end

-- the real shop on map 3 with the real upgrades, 180 gold
local function shop(tab)
	load_training()
	rawset(_G, "wc2_scenario", { scenario_num = function() return 3 end, is_human_side = function(s) return s <= 2 end })
	wc3.item_drops = wesnoth.dofile(ROOT .. "wc3/item_drops.lua")
	wc3.item_drops.init(wc3.items, wc3.config)
	wc3.unit_pool = { level_range_for_scenario = function() return 2, 2 end,
		synced_sample = function() return { "White Mage", "Elvish Captain", "Troll", "Dune Captain", "Drake Warrior", "Swordsman" } end }
	local owned = { castle_hex = 1, base_income = 2, blacksmith = 1 }
	local shop_mod = wesnoth.dofile(ROOT .. "wc3/shop.lua")
	shop_mod.init(wc3.config, { get_price = function() return 60 end, price_at = function() return 60 end, purchase = function() end,
		get_count = function(_, id) return owned[id] or 0 end })
	wesnoth.sides[1].gold = 180
	with_ctx(function() shop_mod.show_for_side(1) end, function(ctx)
		ctx.tab(tab)
		if tab == "upgrades" then ctx.select(8) end -- the one with its own text once owned
		if tab == "cannon" then ctx.tab("upgrades") ctx.select(9) end
		if tab == "levy" then ctx.tab("upgrades") ctx.select(10) end
	end)
end
function previews.shop() shop("items") end
function previews.shop_training() shop("training") end
function previews.shop_heroes() shop("heroes") end
function previews.shop_upgrades() shop("upgrades") end
function previews.shop_cannon() shop("cannon") end
function previews.shop_levy() shop("levy") end

-- "Your army", with a sword looked at and one on its way
local function army(item, drive)
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	local worn = { ["Elvish Captain"] = { "deathwhirl", "adamant_armor" }, ["White Mage"] = { "lucky_farmers_amulet" }, Troll = { "leather_armour" } }
	for i, type in ipairs { "Elvish Captain", "White Mage", "Troll", "Spearman", "Mage", "Elvish Shaman", "Peasant", "Merman Fighter", "Swordsman" } do
		local u = wesnoth.units.create { type = type, side = 1, id = "army" .. i, generate_name = true }
		for _, id in ipairs(worn[type] or {}) do wc3.items.equip(u, id) end
		if i > 6 then u:to_recall() else u:to_map(3 + i, 5) end
	end
	for _, id in ipairs { "leather_armour", "healing_potion", "potion_of_authority" } do wc3.items.give(1, id) end
	with_ctx(function()
		wesnoth.dofile(ROOT .. "wc3/ui/army.lua").show(1, item and wc3.items.get(item), { "axe_of_perun" })
	end, drive or function() end)
end
function previews.army() army() end
function previews.army_item() army("axe_of_perun") end
function previews.army_unit() army("axe_of_perun", function(ctx) ctx.select(#ctx.rows - 1) end) end

function previews.village_levy()
	local side = wesnoth.sides[1]
	side.recruit, side.gold = { "Merman Fighter", "Spearman", "Mage", "Horseman", "Heavy Infantryman" }, 21
	wesnoth.dofile(ROOT .. "wc3/village_levy.lua").choose(1)
end

-- just after a melt
function previews.blacksmith()
	for _, id in ipairs { "deathwhirl", "leather_armour", "lucky_farmers_amulet", "axe_of_perun", "the_unraveller", "potion_of_authority", "leather_armour" } do wc3.items.give(1, id) end
	wesnoth.sides[1].variables.wc3_melts_left = 2
	local smith = wesnoth.dofile(ROOT .. "wc3/ui/blacksmith.lua").bind(wc3.items, wc3.config,
		function(it) return math.max(5, 20 + math.floor(2 * tonumber(it.points) + 0.5)) end,
		function() return 7 end)
	with_ctx(function() smith.choose(1, "leather_armour") end, function(ctx)
		for i = 2, 3 do ctx.select(i) ctx.add() end
	end)
end

function previews.unit_finder()
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	for i, t in ipairs { "Elvish Captain", "Troll", "White Mage", "Elvish Shaman", "Spearman", "Troll Whelp", "Mage of Light" } do
		wesnoth.units.create({ type = t, side = 1, hitpoints = 8 + 4 * i, experience = 7 * i, moves = i % 5 }):to_map(2 + i, 5)
	end
	wesnoth.dofile(ROOT .. "wc3/unit_finder.lua").show(1)
end

function previews.item_popup()
	wesnoth.dofile(ROOT .. "wc3/ui/item_popup.lua").bind(wc3.items).pickup(wc3.items.get("deathwhirl"), "Sample")
end

-- the longest book: its upgrades must be readable
function previews.item_popup_book()
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	wesnoth.dofile(ROOT .. "wc3/ui/item_popup.lua").bind(wc3.items).pickup(wc3.items.get("serendipity"), "Sample")
end
function previews.unit_items_book()
	rawset(_G, "wc2_scenario", { is_human_side = function(s) return s <= 2 end })
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	wesnoth.units.create({ type = "Elvish Captain", side = 1, id = "hero", name = "Sample" }):to_map(5, 5)
	wc3.items.give(1, "koscheis_journal")
	wesnoth.dofile(ROOT .. "wc3/ui/unit_items.lua").bind(wc3.items).choose(wesnoth.units.get("hero"), 1)
end

-- "Send to player..." in the items dialog: goes straight to its second question
function previews.send_to()
	rawset(_G, "wc2_scenario", { is_human_side = function(s) return s <= 2 end })
	wesnoth.units.create({ type = "Elvish Captain", side = 1, id = "hero", name = "Sample" }):to_map(5, 5)
	wc3.items.give(1, "deathwhirl")
	local show = ui.show
	ui.show = function(name, layout, preshow, postshow, ctx)
		if name ~= "unit_items" then return show(name, layout, preshow, postshow, ctx) end
		ui.test_hook = function() return 3 end
		local ret = show(name, layout, preshow, postshow, ctx)
		ui.test_hook = nil
		return ret
	end
	wesnoth.dofile(ROOT .. "wc3/ui/unit_items.lua").bind(wc3.items).choose(wesnoth.units.get("hero"), 1)
end

function previews.respec()
	wesnoth.dofile(ROOT .. "wc3/ui/respec.lua").ask("better with sword", "attacks/sword-human.png")
end

function previews.wocopedia()
	load_training()
	wesnoth.dofile(ROOT .. "wc3/ui/catalogue.lua").show()
end

function previews.wocopedia_item()
	load_training()
	wesnoth.dofile(ROOT .. "wc3/ui/catalogue.lua").show("item:deathwhirl")
end

function previews.wocopedia_doctrine()
	load_training()
	wc3.doctrines = wesnoth.dofile(ROOT .. "wc3/doctrines.lua")
	wesnoth.sides[1].variables.wc3_doctrine = "path"
	wesnoth.dofile(ROOT .. "wc3/ui/catalogue.lua").show("doctrine:path")
end

-- an ability with a long list of links
function previews.wocopedia_links()
	load_training()
	wc3.unit_pool = wesnoth.dofile(ROOT .. "wc3/unit_pool.lua")
	wesnoth.dofile(ROOT .. "wc3/ui/catalogue.lua").show("ability:regenerates")
end

-- map 3 against an undead side with a legendary leader
function previews.objectives()
	load_training()
	wesnoth.dofile("~add-ons/World_Conquest_III/tests/objectives_setup.lua")()
	wesnoth.wml_actions.wc2_objectives {} -- the game opens them itself when the turn starts
	return "stay"
end

-- the debug panel, on one of its pages
local function debug_page(page, side, drive)
	local panel = wesnoth.dofile("~add-ons/World_Conquest_III/tests/debug_setup.lua")()
	panel._view.page, panel._view.side = page, side
	with_ctx(function() panel._collect(6, 6) end, drive or function() end)
end
function previews.debug() debug_page("items") end
function previews.debug_unit() debug_page("unit") end
function previews.debug_buffs() debug_page("buffs", 1, function(ctx) ctx.kind(4) end) end
function previews.debug_side() debug_page("side") end
function previews.debug_upgrades() debug_page("upgrades") end
function previews.debug_spawn() debug_page("spawn", 2, function(ctx) ctx.search("elvish") end) end
function previews.debug_ai() debug_page("ai", 2) end
function previews.debug_map() debug_page("map") end
function previews.debug_boss() debug_page("boss") end
function previews.debug_sync()
	local panel = wesnoth.dofile("~add-ons/World_Conquest_III/tests/debug_setup.lua")()
	panel._view.page = "sync"
	panel._apply { action = "sync_check" }
	panel._collect(6, 6)
end
function previews.gacha_debug()
	wesnoth.dofile("~add-ons/World_Conquest_III/tests/debug_setup.lua")()
	wesnoth.dofile(ROOT .. "wc3/ui/gacha_debug.lua").edit("White Mage", { 3, 12 })
end

-- the window at the start of a run, on one of its tabs, with a made-up last run
local function run_tab(i, drive)
	wesnoth.dofile("~add-ons/World_Conquest_III/tests/run_setup.lua")()
	local units = {}
	for _, id in ipairs { "Elvish Captain", "White Mage", "Troll" } do
		local u = wesnoth.units.create { type = id, side = 1, name = id == "Troll" and "Grod" or "Sample" }
		wc3.gacha_hero.apply_bonuses(u, id == "Troll" and {} or { "8", "4", "12", "14" })
		units[#units + 1] = wc3.veterans.record(u)
	end
	with_ctx(function()
		wc3.run_window.choose { side = 1, items = { "deathwhirl", "adamant_armor", "lucky_farmers_amulet" }, units = units,
			doctrines = { big = { "front", "few", "path" }, small = { "vanguard", "duelist", "camp", "guard", "day", "nest" }, last = "few,camp,duelist" } }
	end, function(ctx) ctx.tab(i) if drive then drive(ctx) end end)
end
function previews.run() run_tab(1, function(ctx) ctx.select(2) end) end
function previews.run_heirloom() run_tab(2, function(ctx) ctx.toggle() end) end
function previews.run_veteran() run_tab(3, function(ctx) ctx.toggle() end) end

-- closing the dialog closes the game, unless the preview returns "stay"
return function(name)
	if previews[name]() == "stay" then return end
	wesnoth.wml_actions.endlevel { test_result = "pass", linger_mode = false }
end
