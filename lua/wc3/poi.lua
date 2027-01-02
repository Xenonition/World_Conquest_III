-- WC2 Extras — points of interest
-- Uses WC2's [item] + wc2_drop_pickup pattern for pickup detection.

local on_event = wesnoth.game_events.add_repeating
local _ = wesnoth.textdomain 'wesnoth-wc'


local poi = {}

function poi.init(config)
	poi.config = config
end

-- Lazily resolve the neutral side — survives save/load where "start" doesn't re-fire.
function poi.get_neutral_side()
	if poi.neutral_side then return poi.neutral_side end
	for i = 1, #wesnoth.sides do
		if wesnoth.sides[i].variables["wc3_is_neutral"] then
			poi.neutral_side = i
			return i
		end
	end
	poi.neutral_side = #wesnoth.sides
	return poi.neutral_side
end

local HOARD_ITEM = "wc3_hoard"

poi.types = {
	{
		-- "ruins" is the id saves know; shown as the Guarded Hoard since 0.18.0
		id = "ruins",
		name = _ "Guarded Hoard",
		image = "scenery/wc3-hoard.png",
		weight = 3,
	},
	{
		id = "mercenary_camp",
		name = _ "Mercenary Camp",
		image = "scenery/tent-fancy-red.png",
		weight = 2,
	},
	{
		-- 0.23: like the mercenary camp, for items
		id = "trading_post",
		name = _ "Trading Post",
		image = "scenery/wc3-trading.png",
		weight = 2,
	},
	{
		id = "shrine",
		name = _ "Ancient Shrine",
		image = "scenery/wc3-shrine.png",
		weight = 2,
	},
	{
		id = "caravan",
		name = _ "Trade Caravan",
		image = "scenery/wc3-caravan.png",
		weight = 1,
		min_scenario = 2,
	},
}

-- The mercenary camp dialog (local). offers: { type_id, utype, cost }; side_num: the visitor. Returns the flat
-- result { hire = "type:cost" } or { hire = "" } when the player leaves.
function poi.merc_choose(offers, gold_now, side_num)
	local ui = wesnoth.dofile("./ui/common.lua")
	local explain = wesnoth.dofile("./ui/explain.lua")
	local du = wc3.dialog_utils
	local hire_target
	local selected = 1 -- kept when the window opens again
	local ctx = { offers = offers }
	local function preshow(dialog)
		dialog.title.label = _ "Mercenary Camp"
		dialog.gold_label.label = du.gold_header(gold_now)
		dialog.intro.label = ui.color(ui.MUTED, _ "Hired next to this camp, as a hero: heroic trait and hero traits, like invest heroes.")
		dialog.note.label = ui.color(ui.MUTED, _ "Hire one and the camp is gone. Leave keeps it here with the same offers.")
		local list = dialog.offer_list
		ui.fill_list(list, offers, function(row, o)
			local ut = o.utype
			row.offer_icon.label = ut.image or "units/unknown-unit.png"
			row.offer_text.label = ui.bold(ut.name) .. "\n" .. ui.small(ui.color(ui.MUTED,
				string.format(tostring(_ "Level %d, %d HP, %d moves"), ut.level, ut.max_hitpoints, ut.max_moves)))
			local price = ui.bold(string.format(tostring(_ "%d gold"), o.cost))
			if o.cost < ut.cost then price = du.strike(ut.cost) .. " " .. price end
			row.offer_price.label = gold_now >= o.cost and ui.color(ui.GOLD, price) or du.gray(price)
		end)
		local function update()
			selected = list.selected_index or 1
			hire_target = offers[selected]
			ctx.detail = hire_target and explain.unit_type(hire_target.type_id) or ""
			dialog.detail.label = ctx.detail
			dialog.ok.enabled = hire_target ~= nil and gold_now >= hire_target.cost
			ctx.can_hire = hire_target ~= nil and gold_now >= hire_target.cost
		end
		list.on_modified = update
		if #offers > 0 then list.selected_index = selected end
		update()
		ctx.select = function(i) list.selected_index = i; update() end
	end
	ctx.selected = function() return selected end
	local d_res = ui.show_with_wocopedia("merc", ui.layout("merc_dialog.cfg"), preshow, ctx, side_num, function()
		return hire_target and "unit:" .. hire_target.type_id
	end)
	if d_res ~= ui.OK or not hire_target or gold_now < hire_target.cost then
		return { hire = "" }
	end
	return { hire = hire_target.type_id .. ":" .. tostring(hire_target.cost) }
end

-- The trading post dialog (local). offers: { id, item, cost }. Returns { buy = "id:cost" } or
-- { buy = "" } when the player leaves.
function poi.trade_choose(offers, gold_now, side_num)
	local ui = wesnoth.dofile("./ui/common.lua")
	local du = wc3.dialog_utils
	local pick
	local selected = 1 -- kept when the window opens again
	local ctx = { offers = offers }
	local function preshow(dialog)
		dialog.title.label = _ "Trading Post"
		dialog.gold_label.label = du.gold_header(gold_now)
		dialog.intro.label = ui.color(ui.MUTED, _ "Bought items go to your stash.")
		dialog.note.label = ui.color(ui.MUTED, _ "Buy one and the post packs up. Leave keeps it here with the same goods.")
		local list = dialog.offer_list
		ui.fill_list(list, offers, function(row, o)
			row.offer_icon.label = o.item.image or "items/chest.png"
			row.offer_text.label = ui.bold(o.item.name) .. "\n" .. ui.small(ui.color(ui.MUTED, wc3.items.kind_label(o.item)))
			local price = string.format(tostring(_ "%d gold"), o.cost)
			row.offer_price.label = gold_now >= o.cost and ui.color(ui.GOLD, price) or du.gray(price)
		end)
		local function update()
			selected = list.selected_index or 1
			pick = offers[selected]
			ctx.detail = pick and wc3.items.card(pick.item) or ""
			dialog.detail.label = ctx.detail
			dialog.ok.enabled = pick ~= nil and gold_now >= pick.cost
			ctx.can_buy = pick ~= nil and gold_now >= pick.cost
		end
		list.on_modified = update
		if #offers > 0 then list.selected_index = selected end
		update()
		ctx.select = function(i) list.selected_index = i; update() end
	end
	ctx.selected = function() return selected end
	local res = ui.show_with_wocopedia("trading_post", ui.layout("trading_post_dialog.cfg"), preshow, ctx, side_num, function()
		return pick and "item:" .. pick.id
	end, function() return pick and pick.item end)
	if res ~= ui.OK or not pick or gold_now < pick.cost then return { buy = "" } end
	return { buy = pick.id .. ":" .. tostring(pick.cost) }
end

function poi.get_mercenary_pool()
	local by_level = {}
	for lv = 1, 6 do
		local pool = wc3.unit_pool.get(lv)
		if #pool > 0 then
			by_level[lv] = pool
		end
	end
	return by_level
end

local function get_merc_level_weights(scenario_num)
	local cfg = poi.config.merc_level_weights
	if not cfg then return { [2] = 10 } end
	local best = cfg[1].weights
	for _, entry in ipairs(cfg) do
		if scenario_num >= entry.scenario then best = entry.weights end
	end
	return best
end

local function pick_weighted_merc(by_level, level_weights)
	local total_w = 0
	local candidates = {}
	for lvl, w in pairs(level_weights) do
		if by_level[lvl] and #by_level[lvl] > 0 then
			total_w = total_w + w
			table.insert(candidates, { level = lvl, weight = w })
		end
	end
	table.sort(candidates, function(a, b) return a.level < b.level end)
	if total_w == 0 then return nil end
	local roll = mathx.random(total_w)
	local sum = 0
	for _, c in ipairs(candidates) do
		sum = sum + c.weight
		if roll <= sum then
			local pool = {}
			for i, id in ipairs(by_level[c.level]) do pool[i] = id end
			return wc3.unit_pool.draw(pool), c.level
		end
	end
	return nil
end

local function adjacent_hexes(loc_or_x, y)
	if not loc_or_x then return {} end
	if type(loc_or_x) == "number" then
		return { wesnoth.map.get_adjacent_hexes(loc_or_x, y) }
	end
	if loc_or_x.x and loc_or_x.y then
		return { wesnoth.map.get_adjacent_hexes(loc_or_x.x, loc_or_x.y) }
	end
	return { wesnoth.map.get_adjacent_hexes(loc_or_x) }
end

function poi.find_placement_candidates(min_distance_from_keep)
	min_distance_from_keep = min_distance_from_keep or 6
	local candidates = {}
	local keeps = wesnoth.map.find { terrain = "K*,*^K*" }
	local map_w, map_h = wesnoth.current.map.playable_width, wesnoth.current.map.playable_height
	local border = wesnoth.current.map.border_size or 1
	local all_hexes = wesnoth.map.find {
		terrain = "G*,Hh*,Mm*,Dd*,Ss*,Aa*,Rb*,Rd*,Re*,Rr*,Rp*",
		wml.tag["not"] { terrain = "*^V*,C*,K*,X*,Q*" },
	}
	for _, hex in ipairs(all_hexes) do
		if hex.x > border and hex.y > border and hex.x <= map_w and hex.y <= map_h then
			local too_close = false
			for _, keep in ipairs(keeps) do
				if wesnoth.map.distance_between(hex, keep) < min_distance_from_keep then
					too_close = true
					break
				end
			end
			-- POIs are placed at "start", after WC2's bonus points (prestart) and pre-placed units:
			-- never share a hex with one, or both pickups fire on the same step
			if not too_close and (#wesnoth.interface.get_items(hex.x, hex.y) > 0 or wesnoth.units.get(hex.x, hex.y)) then
				too_close = true
			end
			if not too_close then
				local adj = { wesnoth.map.get_adjacent_hexes(hex) }
				local reachable = 0
				for _, a in ipairs(adj) do
					local t = wesnoth.current.map[a]
					if t and not tostring(t):match("[XQ]") then
						reachable = reachable + 1
					end
				end
				if reachable >= 3 then
					table.insert(candidates, hex)
				end
			end
		end
	end
	return candidates
end

-- unit types the ruins' guardian is picked from: the latest tier at or below this scenario
local function ruin_guardian_types(scenario_num)
	local types
	for _, tier in ipairs(poi.config.ruin_guardian_types) do
		if scenario_num >= tier.scenario then types = tier.types end
	end
	return types
end

local function weighted_pick(pool)
	local total = 0
	for _, entry in ipairs(pool) do total = total + entry.weight end
	local roll = mathx.random(total)
	local sum = 0
	for i, entry in ipairs(pool) do
		sum = sum + entry.weight
		if roll <= sum then return i, entry end
	end
	return #pool, pool[#pool]
end

function poi.place_all()
	local player_count = wml.variables.wc2_player_count or 1
	-- Find the dedicated neutral side (marked with wc3_is_neutral variable),
	-- added after all enemy sides. Uses idle_ai so its units never move.
	poi.neutral_side = nil
	for i = 1, #wesnoth.sides do
		if wesnoth.sides[i].variables["wc3_is_neutral"] then
			poi.neutral_side = i
			break
		end
	end
	if not poi.neutral_side then
		poi.neutral_side = #wesnoth.sides
	end
	local config = poi.config
	local candidates = poi.find_placement_candidates()
	if #candidates == 0 then return end
	mathx.shuffle(candidates)

	local scenario_num = wc2_scenario.scenario_num()
	local placed = 0

	local pool = {}
	for _, t in ipairs(poi.types) do
		if not t.min_scenario or scenario_num >= t.min_scenario then
			table.insert(pool, { poi_type = t, weight = t.weight or 1 })
		end
	end

	local poi_count = config.poi_base_count + math.floor((scenario_num - 1) * config.poi_per_scenario)
	poi_count = math.min(poi_count, #candidates)

	for _ = 1, poi_count do
		if #pool == 0 or placed >= #candidates then break end
		local _, pick = weighted_pick(pool)
		local poi_type = pick.poi_type
		placed = placed + 1
		local loc = candidates[placed]

		if poi_type.id == "ruins" and poi.place_hoard_guardian(loc) then
			-- decoration only (no wc3_poi_type): the guardian holds the tile, its death pays out
			wesnoth.wml_actions.item {
				x = loc.x, y = loc.y, image = poi_type.image, z_order = 10, name = HOARD_ITEM,
				wml.tag.variables { wc3_hoard = true },
			}
		else
			-- a hoard whose guardian can't stand here is simply there for the taking (poi.activate)
			wesnoth.wml_actions.item {
				x = loc.x, y = loc.y, image = poi_type.image, z_order = 10,
				wml.tag.variables { wc3_poi_type = poi_type.id, wc3_ambush_triggered = true },
			}
		end
		wesnoth.wml_actions.label { x = loc.x, y = loc.y, text = poi_type.name }

	end
end

-- Pickup via WC2's dropping.lua wc2_drop_pickup event.
-- dropping.lua fires this when any unit steps on an [item].
on_event("wc2_drop_pickup", function(ec)
	local item = wc2_dropping.current_item
	if not item or not item.variables.wc3_poi_type then return end

	local side_num = wesnoth.current.side
	if not wc2_scenario.is_human_side(side_num) then return end

	local cx = wesnoth.current.event_context
	local x, y = cx.x1, cx.y1
	if not x or not y then return end

	local poi_type_id = item.variables.wc3_poi_type

	-- saves from before this change: a ruin whose ambushers are still alive stays blocked
	local poi_key = x .. "," .. y
	for _, adj in ipairs(adjacent_hexes(x, y)) do
		local guard = wesnoth.units.get(adj.x, adj.y)
		if guard and guard.variables.wc3_poi_guard == poi_key then
			return
		end
	end

	local unit = wesnoth.units.get(x, y)
	if not unit then return end

	-- Ruins: disturbing them raises one guardian and the ruins are spent; killing the guardian
	-- pays the reward (see the "die" handler), so nobody has to walk back. An old save's ruin
	-- whose ambush already ran just pays out.
	if poi_type_id == "ruins" and not item.variables.wc3_ambush_triggered
		and poi.spawn_ruin_guardian(x, y, side_num) then
		wc2_dropping.remove_current_item()
		wesnoth.wml_actions.label { x = x, y = y, text = "" }
		wesnoth.wml_actions.message {
			speaker = "narrator", caption = _ "Ancient Ruins",
			message = _ "The dead stir as you disturb the ruins! Destroy the guardian to claim its treasure.",
			image = "scenery/wc3-hoard.png",
		}
		return
	end

	local consumed = poi.activate(unit, poi_type_id)
	if consumed ~= false then
		if wc3.style then wc3.style.count(side_num, "sites") end
		wc2_dropping.remove_current_item()
		wesnoth.wml_actions.label { x = x, y = y, text = "" }
	end
end)

-- true if the unit has no attack the effect could change (a ranged buff on a melee-only unit)
local function lacks_attack_for(unit, effect)
	if effect.apply_to ~= "attack" then return false end
	for i, attack in ipairs(unit.attacks) do
		if not effect.range or attack.range == effect.range then return false end
	end
	return true
end

-- A buff is wasted on a unit if it already carries the trait, already has the ability id (the
-- engine drops the duplicate), has an ability the buff conflicts with, or has no attack of the
-- range the buff changes. Shrines skip such buffs so no roll is wasted.
function poi.buff_is_redundant(unit, buff)
	if buff.conflicts and unit:matches { ability = buff.conflicts } then return true end
	local effects = {}
	if buff.effect then effects[1] = buff.effect end
	local trait = buff.trait
	if trait then
		if unit:matches { wml.tag.filter_wml { wml.tag.modifications { wml.tag.trait { id = trait.id } } } } then
			return true
		end
		for i, child in ipairs(trait) do
			if child[1] == "effect" then table.insert(effects, child[2]) end
		end
	end
	for i, effect in ipairs(effects) do
		if lacks_attack_for(unit, effect) then return true end
		if effect.apply_to == "new_ability" then
			local abilities = wml.get_child(effect, "abilities")
			for j, ability in ipairs(abilities or {}) do
				if ability[2].name and unit:matches { ability = ability[2].id } then
					return true
				end
			end
		end
	end
	return false
end

-- WML action, Lua [unit] and WC2 items all skip impassable and unwalkable hexes
local function can_stand(hex)
	if wesnoth.units.get(hex.x, hex.y) then return false end
	local terr = wesnoth.current.map[hex]
	return terr ~= nil and not tostring(terr):match("[XQ]")
end

-- Guarded Hoard: one guardian (type by scenario) stands on the hoard's hex from the start, on the
-- neutral side with ai_special=guardian so it holds the tile. Its death pays the reward (see the
-- "die" handler). false if the guardian can't stand there.
function poi.place_hoard_guardian(loc)
	if not can_stand(loc) then return false end
	local types = ruin_guardian_types(wc2_scenario.scenario_num())
	local u = wesnoth.units.create {
		side = poi.get_neutral_side(),
		type = types[mathx.random(#types)],
		generate_name = true, random_traits = true, upkeep = "free",
		wml.tag.ai { ai_special = "guardian" },
	}
	if wesnoth.units.movement_on(u, wesnoth.current.map[loc]) > u.max_moves then return false end
	u.variables.wc3_ruin_guardian = 0       -- no disturber: the killer (or nearest player) is paid
	u.variables.wc3_hoard_x = loc.x
	u.variables.wc3_hoard_y = loc.y
	u:to_map(loc.x, loc.y)
	return true
end

-- 0.17.0 saves: one guardian on the neutral side next to the ruins at (x, y); false if no hex is free.
-- side_num, the player who disturbed it, gets the reward if no player lands the kill.
function poi.spawn_ruin_guardian(x, y, side_num)
	local types = ruin_guardian_types(wc2_scenario.scenario_num())
	local adj = adjacent_hexes(x, y)
	mathx.shuffle(adj)
	for _, hex in ipairs(adj) do
		if can_stand(hex) then
			local u = wesnoth.units.create {
				side = poi.get_neutral_side(),
				type = types[mathx.random(#types)],
				x = hex.x, y = hex.y,
				generate_name = true, random_traits = true, upkeep = "free",
				wml.tag.ai { ai_special = "guardian" },
			}
			u.variables.wc3_ruin_guardian = side_num
			u:to_map()
			return true
		end
	end
	return false
end

-- Gold, or (half the time) an item for side_num's stash, scaled to the campaign
-- (wc3.item_drops.reward)
function poi.ruins_reward(side_num, x, y)
	local config = poi.config
	local scenario_num = wc2_scenario.scenario_num()
	if mathx.random(2) == 1 and wc3.item_drops then
		wesnoth.wml_actions.message {
			speaker = "narrator", caption = _ "Guarded Hoard",
			message = _ "The guardian falls, and its hoard yields a relic of power!",
			image = "scenery/wc3-hoard.png",
		}
		if wc3.item_drops.reward(side_num, x, y) then return end
	end
	local base = config.poi_gold_reward_base
	local per_sc = config.poi_gold_reward_per_scenario
	local gold_base = type(base) == "table" and mathx.random(base[1], base[2]) or base
	local gold_scale = type(per_sc) == "table" and mathx.random(per_sc[1], per_sc[2]) or per_sc
	local gold = gold_base + (scenario_num * gold_scale)
	local side = wesnoth.sides[side_num]
	side.gold = side.gold + gold
	wesnoth.wml_actions.message {
		speaker = "narrator", caption = _ "Guarded Hoard",
		message = string.format(tostring(_ "The guardian falls, and its hoard holds %d gold."), gold),
		image = "scenery/wc3-hoard.png",
	}
end

-- How often a site pays this player: twice with the Pathfinder doctrine
local function site_rewards(side_num) return wc3.doctrines and wc3.doctrines.site_rewards(side_num) or 1 end

local function shrine_reward(unit)
	local config = poi.config
	local buffs, number_of = {}, {}
	for i, b in ipairs(config.shrine_buffs or {}) do
		number_of[b] = i
		if not poi.buff_is_redundant(unit, b) then table.insert(buffs, b) end
	end
	if #buffs == 0 then return end
	local total_w = 0
	for _, b in ipairs(buffs) do total_w = total_w + b.weight end
	local roll = mathx.random(total_w)
	local sum = 0
	local buff
	for _, b in ipairs(buffs) do
		sum = sum + b.weight
		if roll <= sum then buff = b; break end
	end
	if not buff then buff = buffs[#buffs] end
	wesnoth.wml_actions.message {
		speaker = "narrator", caption = _ "Ancient Shrine",
		message = string.format(tostring(_ "The shrine's power flows into %s: %s!"), unit.name, buff.name),
		image = "scenery/wc3-shrine.png",
	}
	if buff.trait then
		unit:add_modification("trait", buff.trait)
	else
		-- the id says which bonus it was, for a unit that comes back in another campaign (veterans.lua)
		unit:add_modification("object", { id = "wc3_shrine_" .. number_of[buff], wml.tag.effect(buff.effect) })
	end
end

function poi.activate(unit, poi_type)
	local config = poi.config
	local side = wesnoth.sides[unit.side]

	if poi_type == "ruins" then
		-- no free hex for a guardian: the treasure is simply there, dropped next to the finder
		local drop = { x = unit.x, y = unit.y }
		for _, hex in ipairs(adjacent_hexes(unit)) do
			if can_stand(hex) then drop = hex; break end
		end
		for _i = 1, site_rewards(unit.side) do poi.ruins_reward(unit.side, drop.x, drop.y) end

	elseif poi_type == "mercenary_camp" then
		local by_level = poi.get_mercenary_pool()
		local has_any = false
		for _, pool in pairs(by_level) do
			if #pool > 0 then has_any = true; break end
		end
		if not has_any then return false end

		local scenario_num = wc2_scenario.scenario_num()
		local level_weights = get_merc_level_weights(scenario_num)
		local offer_count = config.merc_offer_count or 3
		local cost_mult = config.merc_cost_multiplier or 1

		-- Offers are rolled on the first visit and kept for this camp for the rest of the scenario,
		-- shared by every player, so walking in and out no longer re-rolls them.
		local offers_var = string.format("wc3_merc_offers_s%d_%d_%d", scenario_num, unit.x, unit.y)
		local offer_types
		local saved = wml.variables[offers_var]
		if saved and saved ~= "" then
			offer_types = stringx.split(saved)
		else
			-- rolled on the visitor's machine and sent to everyone: unit lists can differ per machine
			offer_types = wc3.unit_pool.sync_ids(function()
				local picked, seen_offers = {}, {}
				for _ = 1, offer_count + 5 do
					if #picked >= offer_count then break end
					local name = pick_weighted_merc(by_level, level_weights)
					if name and not seen_offers[name] and wesnoth.unit_types[name] then
						seen_offers[name] = true
						table.insert(picked, name)
					end
				end
				return picked
			end)
			wml.variables[offers_var] = table.concat(offer_types, ",")
		end

		local offers = {}
		for i, name in ipairs(offer_types) do
			local utype = wesnoth.unit_types[name]
			if utype then
				local cost = math.floor(utype.cost * cost_mult)
				if wc3.doctrines then cost = wc3.doctrines.merc_price(unit.side, cost) end
				table.insert(offers, { type_id = name, utype = utype, cost = cost, icon = utype.image, level = utype.level })
			end
		end

		if #offers == 0 then return false end

		local res = wesnoth.sync.evaluate_single(_ "Mercenary Camp", function()
			return poi.merc_choose(offers, side.gold, unit.side)
		end, function() return { hire = "" } end, unit.side)

		local hire_str = res.hire or ""
		if hire_str == "" then return false end
		local type_id, cost_str = hire_str:match("^(.-):(.+)$")
		local cost = tonumber(cost_str)
		if not type_id or not cost then return false end

		local spawn_hex = nil
		for _, hex in ipairs(adjacent_hexes(unit)) do
			if not wesnoth.units.get(hex.x, hex.y) then
				local terr = wesnoth.current.map[hex]
				if terr and not tostring(terr):match("[XQ]") then
					spawn_hex = hex
					break
				end
			end
		end
		-- a hero, made like invest and gacha heroes (heroic and hero traits, hero XP penalty, overlay)
		local hero = wc3.gacha_hero.create_hero(type_id, unit.side)
		hero.moves = 0
		if spawn_hex then hero:to_map(spawn_hex.x, spawn_hex.y)
		else wc3.placement.unit_to_map(hero, unit) end -- boxed in: the nearest free hex
		if hero.valid == "map" and wc2_training then wc2_training.apply(hero) end
		side.gold = side.gold - cost
		if wc3.style then wc3.style.count(unit.side, "mercenaries") end

	elseif poi_type == "trading_post" then
		if not (wc3.items and wc3.item_drops) then return false end
		-- goods are rolled on the first visit and kept for this post (shared by every player),
		-- like the mercenary camp's offers. The item list is the same on every machine (this
		-- add-on's data), so the synced roll needs no broadcast.
		local scenario_num = wc2_scenario.scenario_num()
		local var = string.format("wc3_trade_offers_s%d_%d_%d", scenario_num, unit.x, unit.y)
		local ids = stringx.split(wml.variables[var] or "")
		if #ids == 0 then
			local taken = {}
			for _i = 1, config.trade_offer_count or 3 do
				local id = wc3.item_drops.roll(function(item) return not taken[item.id] end)
				if not id then break end
				taken[id] = true
				ids[#ids + 1] = id
			end
			wml.variables[var] = table.concat(ids, ",")
		end
		local offers = {}
		for _i, id in ipairs(ids) do
			local item = wc3.items.get(id)
			if item then
				local cost = math.floor(wc3.item_drops.price(item) * (config.trade_price_multiplier or 1) + 0.5)
				if wc3.doctrines then cost = wc3.doctrines.trade_price(unit.side, cost) end
				offers[#offers + 1] = { id = id, item = item, cost = math.max(5, cost) }
			end
		end
		if #offers == 0 then return false end
		local res = wesnoth.sync.evaluate_single(_ "Trading Post", function()
			return poi.trade_choose(offers, side.gold, unit.side)
		end, function() return { buy = "" } end, unit.side)
		local id, cost_str = tostring(res.buy or ""):match("^(.-):(.+)$")
		local cost = tonumber(cost_str)
		if not id or not cost or not wc3.items.get(id) or side.gold < cost then return false end
		side.gold = side.gold - cost
		wc3.items.give(unit.side, id)
		wesnoth.interface.float_label(unit.x, unit.y, string.format(tostring(_ "%s: to your stash"), tostring(wc3.items.get(id).name)), "224,189,106")
		wml.variables[var] = nil

	elseif poi_type == "caravan" then
		wesnoth.wml_actions.message {
			speaker = "narrator", caption = _ "Trade Caravan",
			message = _ "A merchant caravan asks for your protection. Escort them to your castle for a reward!",
			image = "scenery/wc3-caravan.png",
		}
		local spawn_hex = nil
		for _, hex in ipairs(adjacent_hexes(unit)) do
			if not wesnoth.units.get(hex.x, hex.y) then
				local terr = wesnoth.current.map[hex]
				if terr and not tostring(terr):match("[XQ]") then
					spawn_hex = hex
					break
				end
			end
		end
		if not spawn_hex then spawn_hex = { x = unit.x, y = unit.y } end
		wesnoth.wml_actions.unit {
			side = unit.side, type = "Ruffian",
			x = spawn_hex.x, y = spawn_hex.y,
			name = _ "Trade Caravan", generate_name = false,
			canrecruit = false, upkeep = "free", max_moves = 4, moves = 0,
			wml.tag.modifications {
				wml.tag.object { wml.tag.effect { apply_to = "hitpoints", increase_total = 10 } },
			},
			wml.tag.variables { wc3_is_caravan = true },
		}

	elseif poi_type == "shrine" then
		for _i = 1, site_rewards(unit.side) do shrine_reward(unit) end
	end
end

local function caravan_reward(u, cx)
	local config = poi.config
	local side = wesnoth.sides[u.side]
	local scenario_num = wc2_scenario.scenario_num()
	local weights = config.caravan_reward_weights
	local total = weights.gold + weights.artifact + weights.training
	local roll = mathx.random(total)

	if roll <= weights.gold then
		local gold = config.caravan_gold_reward_base + (scenario_num * config.caravan_gold_reward_per_scenario)
		side.gold = side.gold + gold
		wesnoth.wml_actions.message {
			speaker = "narrator", caption = _ "Caravan Arrived!",
			message = string.format(tostring(_ "The caravan reached safety! The merchants pay you %d gold for your protection."), gold),
			image = "scenery/wc3-caravan.png",
		}
	elseif roll <= weights.gold + weights.artifact and wc3.item_drops then
		wesnoth.wml_actions.message {
			speaker = "narrator", caption = _ "Caravan Arrived!",
			message = _ "The caravan reached safety! The merchants reward you with a rare item.",
			image = "scenery/wc3-caravan.png",
		}
		if not wc3.item_drops.reward(u.side, cx.x1, cx.y1) then
			local gold = config.caravan_gold_reward_base + (scenario_num * config.caravan_gold_reward_per_scenario)
			side.gold = side.gold + gold
			wesnoth.wml_actions.message {
				speaker = "narrator", caption = _ "Caravan Arrived!",
				message = string.format(tostring(_ "The caravan reached safety! The merchants pay you %d gold for your protection."), gold),
				image = "scenery/wc3-caravan.png",
			}
		end
	else
		local gave_training = false
		if wc2_training then
			local traintype, amount = wc2_training.pick_bonus(u.side)
			if traintype then
				wesnoth.wml_actions.message {
					speaker = "narrator", caption = _ "Caravan Arrived!",
					message = _ "The caravan reached safety! A traveling master among the merchants offers to train your troops.",
					image = "scenery/wc3-caravan.png",
				}
				wc2_training.give_bonus(u.side, { x1 = cx.x1, y1 = cx.y1 }, amount, traintype)
				gave_training = true
			end
		end
		if not gave_training then
			local gold = config.caravan_gold_reward_base + (scenario_num * config.caravan_gold_reward_per_scenario)
			side.gold = side.gold + gold
			wesnoth.wml_actions.message {
				speaker = "narrator", caption = _ "Caravan Arrived!",
				message = string.format(tostring(_ "The caravan reached safety! The merchants pay you %d gold for your protection."), gold),
				image = "scenery/wc3-caravan.png",
			}
		end
	end
end

-- Caravan arrival: when the caravan unit moves onto any castle/keep hex
-- add_repeating handlers get no event context as an argument; read it from wesnoth.current
on_event("moveto", function()
	local cx = wesnoth.current.event_context
	if not cx.x1 or not cx.y1 then return end
	local u = wesnoth.units.get(cx.x1, cx.y1)
	if not u or not u.variables.wc3_is_caravan then return end

	local terrain = tostring(wesnoth.current.map[{cx.x1, cx.y1}])
	-- castle or keep, as the base terrain or an overlay (e.g. "Ch", "Kh", "Gg^Cov")
	if not (terrain:match("^[CK]") or terrain:match("%^[CK]")) then return end

	for _i = 1, site_rewards(u.side) do caravan_reward(u, cx) end

	u:erase()
end)

on_event("die", function()
	local disturber = wml.variables["unit.variables.wc3_ruin_guardian"]
	if disturber then
		local x, y = wml.variables["unit.x"], wml.variables["unit.y"]
		-- the killing player gets it; burning or a non-player kill falls back to the disturber
		-- (0.17.0 ruins) or, for a Guarded Hoard, the player with the nearest unit
		local killer = wml.variables["second_unit.side"]
		local side_num = (killer and wc2_scenario.is_human_side(killer)) and killer or nil
		if not side_num and disturber ~= 0 then side_num = disturber end
		if not side_num then
			local best
			for _, u in ipairs(wesnoth.units.find_on_map {}) do
				if wc2_scenario.is_human_side(u.side) then
					local d = wesnoth.map.distance_between(u.x, u.y, x, y)
					if not best or d < best then best, side_num = d, u.side end
				end
			end
		end
		local hx = wml.variables["unit.variables.wc3_hoard_x"]
		local hy = wml.variables["unit.variables.wc3_hoard_y"]
		if hx and hy then
			wesnoth.interface.remove_item(hx, hy, HOARD_ITEM)
			wesnoth.wml_actions.label { x = hx, y = hy, text = "" }
		end
		if side_num then
			if wc3.style then wc3.style.count(side_num, "sites") end
			for _i = 1, site_rewards(side_num) do poi.ruins_reward(side_num, x, y) end
		end
	end
	if wml.variables["unit.variables.wc3_is_caravan"] then
		wesnoth.wml_actions.message {
			speaker = "narrator", caption = _ "Caravan Lost",
			message = _ "The trade caravan has been destroyed. The merchants and their goods are lost.",
			image = "scenery/wc3-caravan.png",
		}
	end
end)

function poi.capture_villages_for_enemies()
	local config = poi.config
	local scenario_num = wc2_scenario.scenario_num()
	local pct = math.min(
		config.enemy_village_base_pct + (scenario_num - 1) * config.enemy_village_pct_per_scenario,
		config.enemy_village_max_pct
	)
	if pct <= 0 then return end

	local player_count = wml.variables.wc2_player_count or 1
	local enemy_sides = {}
	for i = player_count + 1, #wesnoth.sides do
		local s = wesnoth.sides[i]
		if s and s.controller == "ai" and not s.variables["wc3_is_neutral"]
			and not s.variables["wc3_is_dawnbreaker"] then
			table.insert(enemy_sides, i)
		end
	end
	if #enemy_sides == 0 then return end

	local player_keeps = {}
	for side_num = 1, player_count do
		local leader = wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
		if leader then
			table.insert(player_keeps, { x = leader.x, y = leader.y })
		end
	end

	local all_villages = wesnoth.map.find { terrain = "*^V*" }
	local capturable = {}
	for _, v in ipairs(all_villages) do
		local too_close = false
		for _, keep in ipairs(player_keeps) do
			if wesnoth.map.distance_between(v, keep) < config.enemy_village_safe_radius then
				too_close = true
				break
			end
		end
		if not too_close then
			table.insert(capturable, v)
		end
	end

	local villages_per_side = math.floor(#capturable * pct / 100 / #enemy_sides)
	if villages_per_side < 1 then return end

	local enemy_leaders = {}
	for _, side_num in ipairs(enemy_sides) do
		local leader = wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
		if leader then
			table.insert(enemy_leaders, { side = side_num, x = leader.x, y = leader.y })
		end
	end
	if #enemy_leaders == 0 then return end

	local claimed = {}
	for _, el in ipairs(enemy_leaders) do
		local dists = {}
		for i, v in ipairs(capturable) do
			if not claimed[i] then
				table.insert(dists, { idx = i, d = wesnoth.map.distance_between(v, el) })
			end
		end
		table.sort(dists, function(a, b) return a.d < b.d end)
		for j = 1, math.min(villages_per_side, #dists) do
			claimed[dists[j].idx] = true
			wesnoth.map.set_owner(capturable[dists[j].idx], el.side, false)
		end
	end
end

on_event("start", function(cx)
	poi.place_all()
	poi.capture_villages_for_enemies()
end)

return poi
