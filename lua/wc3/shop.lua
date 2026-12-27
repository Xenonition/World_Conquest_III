-- World Conquest III — between-map shop

local _ = wesnoth.textdomain 'wesnoth-wc'

local ui = wesnoth.dofile("./ui/common.lua")
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")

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
	return c.shop_discount_ceiling * t2 // (t2 + k2)
end

function shop.discounted_price(base_price, discount)
	return math.ceil(base_price * (1 - discount / 100))
end

-- LotI items the shop can offer, rolled with LotI's drop weights. Built from item numbers sorted by
-- LotI's numbers_between (not pairs(), whose order can differ between clients), so every client
-- makes the same mathx.random calls and gets the same picks.
local function roll_loti_items(count)
	if not (loti and loti.item and loti.item.type and loti.item.storage) then return {} end
	local group = shop.config.loti_shop_group
	local weighted = {}
	for _i, number in ipairs(loti.item.type.numbers_between()) do
		for _j = 1, tonumber(loti.item.type[number][group]) or 0 do
			table.insert(weighted, number)
		end
	end
	local picks = {}
	while #picks < count and #weighted > 0 do
		local number = weighted[mathx.random(#weighted)]
		table.insert(picks, number)
		local rest = {}
		for _i, n in ipairs(weighted) do
			if n ~= number then table.insert(rest, n) end
		end
		weighted = rest
	end
	return picks
end

-- WC3 items offered: a synced pick from the catalogue, sorted by id (same on every client).
local function roll_wc3_items(count)
	if not (wc3.items and wc3.items.catalog) then return {} end
	local ids = {}
	for id, item in pairs(wc3.items.catalog()) do
		-- artifacts have their own rows below
		if (tonumber(item.drop_weight) or 1) > 0 and not item.wc2_artifact then ids[#ids + 1] = id end
	end
	byte_order.sort(ids) -- byte order: Lua's string order follows the locale (desync)
	local picks = {}
	while #picks < count and #ids > 0 do
		picks[#picks + 1] = table.remove(ids, mathx.random(#ids))
	end
	return picks
end

-- Which tab each category lists under
local TAB_OF = { wc3 = "items", artifact = "items", loti = "items", training = "training",
	hero = "heroes", upgrade = "upgrades" }
local TABS = { "items", "training", "heroes", "upgrades" }
local TABS_LABEL = { items = _ "Items", training = _ "Training", heroes = _ "Heroes", upgrades = _ "Upgrades" }

function shop.build_consumable_list(side_num)
	local consumables = {}
	local slots = shop.config.shop_slots_per_category
	local scenario_num = wc2_scenario.scenario_num()

	for _i, id in ipairs(roll_wc3_items(shop.config.wc3_shop_item_slots or 0)) do
		local item = wc3.items.get(id)
		table.insert(consumables, {
			category = "wc3", id = id,
			name = item.name, description = wc3.items.kind_label(item),
			icon = item.image or "items/chest.png",
			card = wc3.items.card(item),
			price = shop.config.wc3_item_price_base + math.floor((tonumber(item.points) or 0) * shop.config.wc3_item_price_per_point + 0.5),
		})
	end

	if wc2_artifacts then
		local all_artifacts = wc2_artifacts.get_artifact_list()
		-- only artifacts players may get (was every non-retired one, enemy-only ones included)
		local indices = wc2_artifacts.fresh_artifacts_list("player")
		mathx.shuffle(indices)
		local offset = #indices > 0 and ((side_num - 1) * slots) % #indices or 0
		for i = 1, math.min(slots, #indices) do
			local idx = ((offset + i - 1) % #indices) + 1
			local artifact = all_artifacts[indices[idx]]
			local item_id = wc3.items and wc3.items.by_artifact and wc3.items.by_artifact(indices[idx])
			local item = item_id and wc3.items.get(item_id)
			if item then
				-- artifacts are WC3 items now: same card, bought into the stash
				table.insert(consumables, {
					category = "wc3", id = item.id,
					name = item.name, description = wc3.items.kind_label(item),
					icon = item.image or artifact.icon or "items/chest.png",
					card = wc3.items.card(item),
					price = 30 + (scenario_num * 10),
				})
			else
				table.insert(consumables, {
					category = "artifact", id = indices[idx],
					name = artifact.name, description = artifact.description or "",
					icon = artifact.icon or "items/chest.png",
					info = artifact.info or "",
					price = 30 + (scenario_num * 10),
				})
			end
		end
	end

	for _i, number in ipairs(roll_loti_items(shop.config.loti_shop_slots)) do
		local item = loti.item.type[number]
		table.insert(consumables, {
			category = "loti", id = number,
			name = item.name, description = item.description or "",
			icon = item.image or "items/chest.png",
			info = tostring(_ "Goes to the shared item storage; equip it from a unit's LotI items menu."),
			price = 30 + (scenario_num * 10),
		})
	end

	if wc2_training then
		local available = wc2_training.list_available(side_num)
		mathx.shuffle(available)
		for i = 1, math.min(slots, #available) do
			local trainer_idx = available[i]
			local trainer = wc2_training.get_trainer(trainer_idx)
			local cur_level = wc2_training.get_level(side_num, trainer_idx)
			local max_level = #trainer.grade - 1
			local desc = wc2_training.describe_training_level(trainer.name, cur_level, max_level)
				.. " → " .. wc2_training.describe_training_level(trainer.name, cur_level + 1, max_level)
			table.insert(consumables, {
				category = "training", id = trainer_idx,
				name = tostring(trainer.name) .. " " .. tostring(_ "Training"),
				description = desc,
				icon = trainer.image or "units/unknown-unit.png",
				price = 40 + (scenario_num * 8),
			})
		end
	end

	if wc3.unit_pool then
		local min_lv, max_lv = wc3.unit_pool.level_range_for_scenario(scenario_num)
		local hero_ids = wc3.unit_pool.synced_sample(min_lv, max_lv, slots)
		for i = 1, #hero_ids do
			local utype = wesnoth.unit_types[hero_ids[i]]
			table.insert(consumables, {
				category = "hero", id = hero_ids[i],
				name = utype.name,
				description = string.format(tostring(_ "Recruit a level %d hero unit"), utype.level),
				icon = utype.image or "units/unknown-unit.png",
				price = 50 + (scenario_num * 12),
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
		{ id = "supply_village", name = _ "Supply Village", desc = _ "Castle hex with village (heals + income)", icon = "scenery/wct-outpost.png",
		  detail = _ "Places a village on a new castle hex next to your keep. Provides healing, income, and an extra recruit slot." },
		{ id = "base_income", name = _ "Trade Route", desc = _ "+3 base income per turn", icon = "items/gold-coins-small.png",
		  detail = _ "Increases your base income by 3 gold per turn. Stacks." },
		{ id = "quartermaster", name = _ "Quartermaster", desc = string.format(tostring(_ "-%d gold recall cost"), config.quartermaster_recall_discount), icon = "items/gold-coins-small.png",
		  detail = string.format(tostring(_ "Recalling a unit costs %d gold less, down to a minimum of %d. Stacks."), config.quartermaster_recall_discount, config.quartermaster_min_recall) },
		{ id = "reinforcements", name = _ "Reinforcements", desc = _ "+1 free unit at map start", icon = "icons/crossed_sword_and_hammer.png",
		  detail = _ "A random unit from your recruit list spawns next to your leader for free at the start of each map. Stacks." },
		{ id = "barracks", name = _ "Barracks", desc = string.format(tostring(_ "Auto-spawns a recruit every %d turns"), config.barracks_spawn_interval), icon = "scenery/castle-ruins.png",
		  detail = string.format(tostring(_ "Places a special castle hex that automatically spawns a random recruit every %d turns. The hex must be empty for the spawn to occur."), config.barracks_spawn_interval) },
		{ id = "training_ground", name = _ "Training Ground", desc = string.format(tostring(_ "Castle hex: units gain +%d XP per turn"), config.training_ground_xp_per_turn), icon = "icons/potion_red_small.png",
		  detail = string.format(tostring(_ "Places a special castle hex. Any non-leader unit ending their turn on it gains %d XP. Units that reach max XP will advance automatically."), config.training_ground_xp_per_turn) },
		{ id = "blacksmith", name = _ "Blacksmith", desc = _ "Melt items into new ones (buy once)", icon = "items/anvil.png",
		  detail = string.format(tostring(_ "Places a blacksmith hex next to your keep on every map. Right-click it to melt an item from your stash: it is destroyed and a random item of lower quality is forged from it. Up to %d melts per map."), config.blacksmith_melts_per_map) },
	}
	for _, def in ipairs(defs) do
		table.insert(items, {
			category = "upgrade", id = def.id,
			name = def.name, description = def.desc,
			icon = def.icon,
			detail = def.detail,
			price = shop.upgrades.get_price(side_num, def.id),
			owned = shop.upgrades.get_count(side_num, def.id),
			max = (config.upgrade_max or {})[def.id],
			sold = shop.upgrades.maxed and shop.upgrades.maxed(side_num, def.id) or nil,
		})
	end
	return items
end

function shop.build_detail_text(item, price, can_afford, discount)
	local du = wc3.dialog_utils
	local lines = {}

	if item.card then
		table.insert(lines, item.card)
	else
		table.insert(lines, du.big(du.bold(tostring(item.name))))
		table.insert(lines, "")
		table.insert(lines, tostring(item.description))
	end

	if item.card then
		table.insert(lines, "")
		table.insert(lines, du.gray(tostring(_ "Goes to your stash. Equip it from a unit's Items menu.")))
	elseif item.detail then
		table.insert(lines, "")
		table.insert(lines, tostring(item.detail))
	elseif item.info and item.info ~= "" then
		table.insert(lines, "")
		table.insert(lines, tostring(item.info))
	end

	table.insert(lines, "")
	table.insert(lines, du.bold(tostring(_ "Price:")) .. " " .. du.price_label(item.price, price, discount))

	if item.owned and item.owned > 0 then
		table.insert(lines, string.format("%s %d", du.bold(tostring(_ "Owned:")), item.owned))
	end

	if not can_afford then
		table.insert(lines, "")
		table.insert(lines, du.colored(tostring(_ "Not enough gold!"), "#cc3333"))
	end

	return table.concat(lines, "\n")
end

function shop.show_for_side(side_num)
	local side = wesnoth.sides[side_num]
	local discount = shop.get_discount(side_num)
	local du = wc3.dialog_utils

	local consumables = shop.build_consumable_list(side_num)
	local all_items = {}
	for _, item in ipairs(consumables) do table.insert(all_items, item) end
	for _, item in ipairs(shop.build_upgrade_list(side_num)) do table.insert(all_items, item) end

	if #all_items == 0 then return end

	local res = wesnoth.sync.evaluate_single(_ "WC3 Shop", function()
		local gold_remaining = side.gold
		local purchase_strings = {}

		local function format_item(item)
			local price = shop.discounted_price(item.price, discount)
			local can_afford = gold_remaining >= price
			local name_str = tostring(item.name)
			if item.sold then
				return { icon = item.icon, name = du.gray(name_str .. " — SOLD"), subtitle = "" }
			end
			if item.owned and item.owned > 0 then
				name_str = name_str .. du.colored(string.format(" [x%d]", item.owned), "#aaaaff")
			end
			if not can_afford then name_str = du.gray(name_str) end
			local price_str = can_afford
				and du.colored(string.format("%d gold", price), "yellow")
				or du.gray(string.format("%d gold", price))
			return { icon = item.icon or "items/chest.png", name = name_str, subtitle = price_str }
		end

		local tab = "items"
		local shown = {}
		local ctx = {}

		local function preshow(dialog)
			dialog.gold_label.label = du.gold_header(gold_remaining)
			if discount > 0 then
				dialog.discount_label.label = du.colored(string.format(tostring(_ "Discount: %d%%"), discount), "green")
			else
				dialog.discount_label.label = ""
			end

			local list = dialog.shop_list
			local function update_detail()
				local idx = list.selected_index
				local item = idx and shown[idx]
				if not item then
					dialog.detail_text.label = du.build_upgrades_summary(side_num)
					dialog.buy_btn.enabled = false
					return
				end
				local price = shop.discounted_price(item.price, discount)
				dialog.buy_btn.enabled = not item.sold and gold_remaining >= price
				if item.sold then
					dialog.detail_text.label = du.gray(tostring(_ "Already purchased."))
				else
					dialog.detail_text.label = shop.build_detail_text(item, price, gold_remaining >= price, discount)
				end
			end

			local function fill()
				shown = {}
				for _i, item in ipairs(all_items) do
					if TAB_OF[item.category] == tab then shown[#shown + 1] = item end
				end
				ui.fill_list(list, shown, function(row, item)
					local f = format_item(item)
					row.item_icon.label = f.icon
					row.item_name.label = f.name
					row.item_price.label = f.subtitle
				end)
				for _i, t2 in ipairs(TABS) do
					local w = dialog["tab_" .. t2]
					-- button labels take no markup: the open tab is bracketed
					w.label = t2 == tab and ("[ " .. tostring(TABS_LABEL[t2]) .. " ]") or TABS_LABEL[t2]
				end
				if #shown > 0 then list.selected_index = 1 end
				update_detail()
				ctx.shown = shown
			end
			list.on_modified = update_detail

			local function buy()
				local idx = list.selected_index
				local item = idx and shown[idx]
				if not item or item.sold then return end
				local price = shop.discounted_price(item.price, discount)
				if gold_remaining < price then return end

				gold_remaining = gold_remaining - price
				table.insert(purchase_strings, item.category .. ":" .. tostring(item.id) .. ":" .. price)

				if item.category == "upgrade" then
					item.owned = (item.owned or 0) + 1
					item.price = math.ceil(item.price * shop.config.upgrade_price_escalation)
					if item.max and item.owned >= item.max then item.sold = true end
				else
					item.sold = true
				end

				dialog.gold_label.label = du.gold_header(gold_remaining)
				local keep = idx
				fill()
				list.selected_index = math.min(keep, #shown)
				update_detail()
			end
			dialog.buy_btn.on_button_click = buy
			for _i, t2 in ipairs(TABS) do
				dialog["tab_" .. t2].on_button_click = function() tab = t2; fill() end
			end
			fill()

			ctx.buy = buy
			ctx.select = function(i) list.selected_index = i; update_detail() end
			ctx.tab = function(t2) tab = t2; fill() end
			ctx.gold = function() return gold_remaining end
		end

		ui.show("shop", ui.layout("shop_dialog.cfg"), preshow, nil, ctx)

		return { purchases = table.concat(purchase_strings, ";") }
	end, function() return { purchases = "" } end, side_num)

	local purchases_str = res.purchases or ""
	if purchases_str == "" then return end
	for entry in purchases_str:gmatch("[^;]+") do
		local category, id_str, price_str = entry:match("^(.-):(.-):(.+)$")
		local price = tonumber(price_str)
		local id = tonumber(id_str) or id_str

		side.gold = side.gold - price

		if category == "wc3" then
			wc3.items.give(side_num, id_str)
		elseif category == "artifact" then
			wc3.placement.queue_artifact(side_num, id)
		elseif category == "loti" then
			if loti and loti.item and loti.item.storage then loti.item.storage.add(id) end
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
