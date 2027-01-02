-- World Conquest III — between-map shop

local _ = wesnoth.textdomain 'wesnoth-wc'

local ui = wesnoth.dofile("./ui/common.lua")

local shop = {}

function shop.init(config, upgrades_mod)
	shop.config = config
	shop.upgrades = upgrades_mod
end

function shop.get_discount(side_num)
	if side_num and wesnoth.sides[side_num].variables["wc3_dbg_free_shop"] then
		return 100
	end
	local turns_left = math.max(wesnoth.scenario.turns - wesnoth.current.turn, 0)
	-- whole-number maths so every client gets the same discount
	local c = shop.config
	local t2, k2 = turns_left * turns_left, c.shop_discount_half_turns * c.shop_discount_half_turns
	local discount = c.shop_discount_ceiling * t2 // (t2 + k2)
	-- Doctrines can add to it, or make the shop dearer (below 0)
	if side_num and wc3.doctrines then discount = math.min(discount + wc3.doctrines.shop_discount(side_num, turns_left), 95) end
	return discount
end

function shop.discounted_price(base_price, discount)
	return math.ceil(base_price * (1 - discount / 100))
end

-- Items offered: distinct rolls like enemy items and quest rewards (wc3.item_drops.roll: drop
-- weight scaled toward the scenario's target points). Synced (shop_screen runs it on every client).
local function roll_wc3_items(count)
	if not (wc3.items and wc3.item_drops) then return {} end
	local picks, taken = {}, {}
	for _i = 1, count do
		local id = wc3.item_drops.roll(function(item) return not taken[item.id] end)
		if not id then break end
		taken[id] = true
		picks[#picks + 1] = id
	end
	return picks
end

-- Which tab each category lists under
local TAB_OF = { wc3 = "items", training = "training",
	hero = "heroes", upgrade = "upgrades" }
local TABS = { "items", "training", "heroes", "upgrades" }
local TAB_LABELS = { items = _ "Items", training = _ "Training", heroes = _ "Heroes", upgrades = _ "Upgrades" }

-- What training @a i gives at level + 1 against now: "10% → 20%  +10% hitpoints"
function shop.training_text(i, level)
	local lines = { ui.color(ui.GOLD, level == 0 and _ "Chance for each new recruit" or _ "Chance for each new recruit, now → after") }
	for _i, c in ipairs(wc2_training.compare_levels(i, level, level + 1)) do
		local line
		if level == 0 then
			line = string.format("%s  %s", ui.bold(c.after .. "%"), c.desc)
		elseif c.now == nil then
			line = ui.color(ui.GREEN, string.format(tostring(_ "new: %d%%"), c.after)) .. "  " .. c.desc
		else
			line = string.format("%d%% → %s  %s", c.now, ui.bold(c.after .. "%"), c.desc)
			if c.was then line = line .. "  " .. ui.color(ui.MUTED, string.format(tostring(_ "(was %s)"), c.was)) end
		end
		lines[#lines + 1] = line
	end
	return table.concat(lines, "\n")
end

function shop.build_consumable_list(side_num)
	local consumables = {}
	local owned = wc3.items and wc3.items.owned_by(side_num)
	local fewer = wc3.doctrines and wc3.doctrines.fewer_offers(side_num) or 0
	local scenario_num = wc2_scenario.scenario_num()

	for _i, id in ipairs(roll_wc3_items((shop.config.wc3_shop_item_slots or 0) - fewer)) do
		local item = wc3.items.get(id)
		table.insert(consumables, {
			category = "wc3", id = id,
			name = item.name, description = wc3.items.kind_label(item),
			icon = item.image or "items/chest.png",
			detail = wc3.items.card(item, nil, true, owned),
			after = _ "Goes to your stash. Equip it from a unit's Items menu.",
			price = wc3.item_drops.price(item),
		})
	end

	if wc2_training then
		local available = wc2_training.list_available(side_num)
		mathx.shuffle(available)
		for i = 1, math.min(shop.config.shop_training_slots - fewer, #available) do
			local trainer_idx = available[i]
			local trainer = wc2_training.get_trainer(trainer_idx)
			local cur_level = wc2_training.get_level(side_num, trainer_idx)
			local max_level = #trainer.grade - 1
			table.insert(consumables, {
				category = "training", id = trainer_idx,
				name = tostring(trainer.name) .. " " .. tostring(_ "Training"),
				description = string.format(tostring(cur_level == 0 and _ "Not trained, next: level %d of %d"
					or _ "Next: level %d of %d"), cur_level + 1, max_level),
				detail = shop.training_text(trainer_idx, cur_level),
				after = _ "For units you recruit from now on. Units you already have don't change.",
				icon = trainer.image or "units/unknown-unit.png",
				price = 40 + (scenario_num * 8),
			})
		end
	end

	if wc3.unit_pool then
		local min_lv, max_lv = wc3.unit_pool.level_range_for_scenario(scenario_num)
		local hero_ids = wc3.unit_pool.synced_sample(min_lv, max_lv, shop.config.shop_hero_slots - fewer)
		for i = 1, #hero_ids do
			local utype = wesnoth.unit_types[hero_ids[i]]
			local price = 50 + (scenario_num * 12)
			table.insert(consumables, {
				category = "hero", id = hero_ids[i],
				name = utype.name,
				description = string.format(tostring(_ "Level %d hero"), utype.level),
				after = _ "Arrives next to your leader.",
				icon = utype.image or "units/unknown-unit.png",
				price = wc3.doctrines and wc3.doctrines.shop_hero_price(side_num, price) or price,
			})
		end
	end

	return consumables
end

function shop.build_upgrade_list(side_num)
	local config = shop.config
	local items = {}
	local defs = {
		{ id = "castle_hex", name = _ "Castle Hex", desc = _ "+1 starting castle hex", icon = "scenery/castle-ruins.png",
		  detail = _ "Adds one extra castle hex adjacent to your keep at the start of each map. More castle = faster recruiting." },
		{ id = "supply_village", name = _ "Supply Village", desc = _ "Castle hex with village (heals + income)", icon = "scenery/wc3-supply.png",
		  detail = _ "Places a village on a new castle hex next to your keep. Provides healing, income, and an extra recruit slot." },
		{ id = "base_income", name = _ "Trade Route", desc = _ "+3 base income per turn", icon = "icons/wc3-trade-route.png",
		  detail = _ "Increases your base income by 3 gold per turn. Stacks." },
		{ id = "quartermaster", name = _ "Quartermaster", desc = string.format(tostring(_ "-%d gold recall cost"), config.quartermaster_recall_discount), icon = "icons/wc3-quartermaster.png",
		  detail = string.format(tostring(_ "Recalling a unit costs %d gold less, down to a minimum of %d. Stacks."), config.quartermaster_recall_discount, config.quartermaster_min_recall) },
		{ id = "reinforcements", name = _ "Reinforcements", desc = _ "+1 free unit at map start", icon = "icons/wc3-reinforcements.png",
		  detail = _ "A random unit from your recruit list spawns next to your leader for free at the start of each map. Stacks." },
		{ id = "barracks", name = _ "Barracks", desc = string.format(tostring(_ "Auto-spawns a recruit every %d turns"), config.barracks_spawn_interval), icon = "scenery/wc3-barracks.png",
		  detail = string.format(tostring(_ "Places a special castle hex that automatically spawns a random recruit every %d turns. The hex must be empty for the spawn to occur."), config.barracks_spawn_interval) },
		{ id = "training_ground", name = _ "Training Ground", desc = string.format(tostring(_ "Castle hex: units gain +%d XP per turn"), config.training_ground_xp_per_turn), icon = "items/dummy.png",
		  detail = string.format(tostring(_ "Places a special castle hex. Any non-leader unit ending their turn on it gains %d XP. Units that reach max XP will advance automatically."), config.training_ground_xp_per_turn) },
		{ id = "blacksmith", name = _ "Blacksmith", desc = _ "Melt, fuse or scrap items", icon = "items/anvil.png",
		  detail = string.format(tostring(_ "Places a blacksmith hex next to your keep on every map. Right-click it to work on items in your stash: melt one into a random item of lower quality, fuse %d into one that is usually better, or scrap one for %d%% of its shop price. Each uses a smith charge: you get %d per map.\n\nBuying it again adds %d charges per map, from %d gold."),
			config.fuse_count, config.blacksmith_scrap_pct, config.blacksmith_charges_first, config.blacksmith_charges_more, config.upgrade_more_prices.blacksmith),
		  more_desc = string.format(tostring(_ "+%d smith charges per map"), config.blacksmith_charges_more),
		  more_detail = string.format(tostring(_ "Adds %d smith charges per map to the blacksmith you have. There is still one blacksmith hex."), config.blacksmith_charges_more) },
		{ id = "cannon", name = _ "Cannon", desc = string.format(tostring(_ "Castle hex: a unit starting there flies for a turn, +%d moves"), config.cannon_moves), icon = "scenery/wc3-cannon.png",
		  detail = string.format(tostring(_ "Places a cannon hex next to your keep on every map. A unit that starts its turn on it flies until the turn ends: it has %d more moves, and all terrain except walls costs it 1. Leaders are too heavy.\n\nIf it ends the turn where it can't stand, like a footman over deep water, it lands on the nearest free hex."), config.cannon_moves) },
		{ id = "village_levy", name = _ "Village Levy", desc = _ "Recruit at any empty village you own", icon = "icons/wc3-village-levy.png",
		  detail = _ "Right-click any empty village you own to recruit a unit there, at its normal price. As many as you can pay for, every turn, wherever your leader is. The recruit can move next turn, like any other." },
	}
	for _, def in ipairs(defs) do
		local owned, once = shop.upgrades.get_count(side_num, def.id), config.upgrade_once[def.id]
		table.insert(items, {
			category = "upgrade", id = def.id,
			name = def.name, description = def.desc,
			icon = def.icon,
			detail = def.detail,
			price = shop.upgrades.get_price(side_num, def.id),
			owned = owned, once = once, sold = once and owned > 0 or nil,
			more_desc = def.more_desc, more_detail = def.more_detail, -- once it is owned
		})
	end
	return items
end

-- The right-hand text of an offer
function shop.detail_text(item)
	if item.category == "hero" then
		-- only when looked at: it builds the unit
		item.detail = item.detail or wesnoth.dofile("./ui/explain.lua").unit_type(item.id, true)
		return item.detail
	elseif item.category == "upgrade" then
		local again = item.owned > 0 and item.more_detail
		local lines = { tostring(again or item.detail), "" }
		lines[#lines + 1] = string.format(tostring(_ "You have %d"), item.owned)
		if item.once then
			lines[#lines + 1] = ui.color(ui.MUTED, _ "You can only buy this once.")
		elseif again or not item.more_detail then
			lines[#lines + 1] = ui.color(ui.MUTED, string.format(tostring(_ "Each one you buy makes the next cost %d%% more."),
				math.floor((shop.config.upgrade_price_escalation - 1) * 100 + 0.5)))
		end
		return table.concat(lines, "\n")
	end
	return tostring(item.detail)
end

-- Local: shows the shop to its player and returns the purchases, oldest first: { item =, price = }.
-- Nothing is applied until it closes, so Undo only has to forget the last one.
function shop.choose(side_num, all_items, discount)
	local start_gold = wesnoth.sides[side_num].gold
	local bought = {}
	local tab, shown = 1, {}
	local selected = 1 -- kept, like the tab, when the window opens again
	local ctx = { bought = bought }

	local function gold()
		local g = start_gold
		for _i, b in ipairs(bought) do g = g - b.price end
		return g
	end
	local function price_of(item) return shop.discounted_price(item.price, discount) end

	local function preshow(dialog)
		local list = dialog.shop_list
		dialog.title.label = _ "Shop"
		dialog.when_label.label = ui.color(ui.MUTED, string.format(tostring(_ "Before map %d of 5"), wc2_scenario.scenario_num() + 1))
		dialog.discount_label.label = discount > 0 and ui.color(ui.GREEN, string.format(
			tostring(_ "%d%% off everything: you won with %d turns left"), discount,
			math.max(wesnoth.scenario.turns - wesnoth.current.turn, 0)))
			or discount < 0 and ui.color(ui.RED, string.format(tostring(_ "Everything costs %d%% more (Deadline)"), -discount)) or ""

		local function update_detail()
			selected = list.selected_index or 1
			local item = shown[selected]
			dialog.buy_btn.visible = item and "visible" or "hidden"
			if not item then
				dialog.detail_icon.label = ""
				dialog.detail_name.label = ui.color(ui.MUTED, _ "Nothing on offer here this time.")
				dialog.detail_text.label = ""
				dialog.after_label.label = ""
				return
			end
			local price, left = price_of(item), gold()
			dialog.detail_icon.label = item.icon
			dialog.detail_name.label = "<big>" .. ui.bold(item.name) .. "</big>\n" .. ui.color(ui.MUTED,
				(item.owned or 0) > 0 and item.more_desc or item.description)
			dialog.detail_text.label = shop.detail_text(item)
			dialog.buy_btn.enabled = not item.sold and left >= price
			dialog.buy_btn.label = item.sold and _ "Bought" or string.format(tostring(_ "Buy for %d gold"), price)
			local after = item.after and ui.color(ui.MUTED, item.after) .. "\n" or ""
			if item.sold then
				dialog.after_label.label = after .. ui.color(ui.GREEN, _ "Bought")
			elseif left >= price then
				dialog.after_label.label = after .. string.format(tostring(_ "Leaves you %d gold"), left - price)
			else
				dialog.after_label.label = after .. ui.color(ui.RED, string.format(tostring(_ "You need %d more gold"), price - left))
			end
		end

		-- keep: the row to select afterwards
		local function fill(keep)
			local left = gold()
			shown = {}
			for _i, item in ipairs(all_items) do
				if TAB_OF[item.category] == TABS[tab] then shown[#shown + 1] = item end
			end
			ui.fill_list(list, shown, function(row, item)
				local price = price_of(item)
				local ok = not item.sold and left >= price
				row.item_icon.label = ui.icon(item.icon)
				row.item_name.label = (ok and ui.bold(item.name) or ui.color("gray", item.name)) .. "\n" .. ui.small(ui.color(ui.MUTED,
					item.category == "upgrade" and string.format(tostring(_ "You have %d"), item.owned) or item.description))
				row.item_price.label = item.sold and ui.color(ui.GREEN, _ "Bought")
					or ui.color(left >= price and ui.GOLD or "gray", string.format(tostring(_ "%d gold"), price))
			end)
			if #shown > 0 then list.selected_index = math.min(keep or 1, #shown) end
			dialog.gold_label.label = ui.bold(string.format(tostring(_ "%d gold"), left))
			local names = {}
			for i = #bought, math.max(1, #bought - 2), -1 do
				names[#names + 1] = string.format("%s (%d)", tostring(bought[i].item.name), bought[i].price)
			end
			if #bought > 3 then names[#names + 1] = string.format(tostring(_ "%d more"), #bought - 3) end
			dialog.cart_label.label = ui.color(ui.GOLD, _ "Buying:") .. " "
				.. (#bought > 0 and table.concat(names, ", ") or tostring(_ "nothing yet")) .. "\n" .. ui.small(ui.color(ui.MUTED,
				_ "The shop closes until you win the next map. 15% of leftover gold carries over, split between players."))
			dialog.undo_btn.enabled = #bought > 0
			ctx.shown = shown
			update_detail()
		end

		local function buy()
			local i = list.selected_index
			local item = shown[i or 0]
			if not item or item.sold or gold() < price_of(item) then return end
			bought[#bought + 1] = { item = item, price = price_of(item), base = item.price }
			if item.category == "upgrade" then
				item.owned = item.owned + 1
				if item.once then item.sold = true else item.price = shop.upgrades.price_at(item.id, item.owned) end
			else
				item.sold = true
			end
			fill(i)
		end

		local function undo()
			local last = table.remove(bought)
			if not last then return end
			last.item.price, last.item.sold = last.base, nil
			if last.item.category == "upgrade" then last.item.owned = last.item.owned - 1 end
			fill(list.selected_index)
		end

		ui.fill_list(dialog.tab_list, TABS, function(row, t2) row.tab_text.label = ui.bold(TAB_LABELS[t2]) end)
		dialog.tab_list.selected_index = tab
		dialog.tab_list.on_modified = function() tab = dialog.tab_list.selected_index or 1; fill() end
		list.on_modified = update_detail
		dialog.buy_btn.on_button_click = buy
		dialog.undo_btn.on_button_click = undo
		fill(selected)

		ctx.buy, ctx.undo, ctx.gold = buy, undo, gold
		ctx.select = function(i) list.selected_index = i; update_detail() end
		ctx.tab = function(id)
			for i, t2 in ipairs(TABS) do if t2 == id then tab = i end end
			dialog.tab_list.selected_index = tab
			fill()
		end
	end

	local KEY = { wc3 = "item:", hero = "unit:", training = "training:" }
	ctx.selected = function() return selected, TABS[tab] end
	ui.show_with_wocopedia("shop", ui.layout("shop_dialog.cfg"), preshow, ctx, side_num, function()
		local item = shown[selected]
		return item and KEY[item.category] and KEY[item.category] .. item.id
	end, function()
		local item, coming = shown[selected], {}
		for _i, b in ipairs(bought) do if b.item.category == "wc3" then coming[#coming + 1] = b.item.id end end
		return item and item.category == "wc3" and wc3.items.get(item.id) or nil, coming
	end)
	return bought
end

function shop.show_for_side(side_num)
	local side = wesnoth.sides[side_num]
	local discount = shop.get_discount(side_num)

	local all_items = shop.build_consumable_list(side_num)
	for _, item in ipairs(shop.build_upgrade_list(side_num)) do table.insert(all_items, item) end

	if #all_items == 0 then return end

	local res = wesnoth.sync.evaluate_single(_ "WC3 Shop", function()
		local out = {}
		for i, b in ipairs(shop.choose(side_num, all_items, discount)) do
			out[i] = b.item.category .. ":" .. tostring(b.item.id) .. ":" .. b.price
		end
		return { purchases = table.concat(out, ";") }
	end, function() return { purchases = "" } end, side_num)

	local purchases_str = res.purchases or ""
	if purchases_str == "" then return end
	for entry in purchases_str:gmatch("[^;]+") do
		local category, id_str, price_str = entry:match("^(.-):(.-):(.+)$")
		local price = tonumber(price_str)
		local id = tonumber(id_str) or id_str

		side.gold = side.gold - price
		if wc3.style then wc3.style.count(side_num, "shop_gold", price) end

		if category == "wc3" then
			wc3.items.give(side_num, id_str)
		elseif category == "training" then
			if wc2_training and wc2_training.available(side_num, id) then
				wc2_training.inc_level(side_num, id, 1)
				local msg = wc2_training.generate_message(id, wc2_training.get_level(side_num, id))
				wesnoth.wml_actions.message(msg)
			end
		elseif category == "hero" then
			local leader = wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
			if leader then
				wc3.gacha_hero.place_hero(id, side_num, leader)
			end
		elseif category == "upgrade" then
			shop.upgrades.purchase(side_num, id)
		end
	end
end

return shop
