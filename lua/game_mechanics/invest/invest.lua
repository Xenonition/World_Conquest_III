local on_event = wesnoth.require("on_event")
local _ = wesnoth.textdomain 'wesnoth-wc'

local wc2_invest = {}

-- WC3: invest offers items like every other source (items are items): each scenario, every
-- player gets config.invest_item_offers fresh rolls (wc3.item_drops.roll, scaled to the
-- scenario), kept in the side variable wc3_invest_items. WC2's artifact lists (wc2.items,
-- wc2.items_left) are no longer read.
function wc2_invest.initialize()
	local count = wc3 and wc3.config and wc3.config.invest_item_offers or 5
	for side_num, side in ipairs(wesnoth.sides) do
		if wc2_scenario.is_human_side(side_num) then
			local picks, taken = {}, {}
			for _i = 1, count do
				local id = wc3.item_drops.roll(function(item) return not taken[item.id] end)
				if not id then break end
				taken[id] = true
				picks[#picks + 1] = id
			end
			side.variables["wc3_invest_items"] = table.concat(picks, ",")
		end
	end
end

on_event("prestart", function()
	wc2_invest.initialize()
end)

local function find_index(t, v)
	for i,v2 in ipairs(t) do
		if v2 == v then return i end
	end
end

function wc2_invest.do_gold()
	local side_num = wesnoth.current.side
	local side = wesnoth.sides[side_num]
	local leaders = wesnoth.units.find_on_map { side = side_num, canrecruit = true }
	side.gold = side.gold + 70
	wesnoth.wml_actions.wc2_map_supply_village {
		x = leaders[1].x,
		y = leaders[1].y
	}
end

function wc2_invest.do_hero(t)
	local side_num = wesnoth.current.side
	local leader = wesnoth.units.find_on_map { side = side_num, canrecruit = true }[1]
	wc3.gacha_hero.place_hero(t, side_num, leader)
end

function wc2_invest.do_training(t)
	local side_num = wesnoth.current.side
	wc2_training.inc_level(side_num, t)
end

function wc2_invest.do_item(t)
	local side_num = wesnoth.current.side
	local side = wesnoth.sides[side_num]
	local items_available = stringx.split(side.variables["wc3_invest_items"] or "")
	local i = find_index(items_available, tostring(t))
	if i == nil or not wc3.items.get(t) then
		error("wc2 invest: invalid item pick '" .. tostring(t) .. "' (" .. type(t) ..")")
	end
	table.remove(items_available, i)
	side.variables["wc3_invest_items"] = table.concat(items_available, ",")
	wc3.items.give(side_num, t)
end

local function generate_hero_pool(count)
	if not (wc3 and wc3.unit_pool) then return {} end
	local scenario_num = wc2_scenario.scenario_num()
	local min_lv, max_lv = wc3.unit_pool.level_range_for_scenario(scenario_num)
	return wc3.unit_pool.synced_sample(min_lv, max_lv, count)
end

function wc2_invest.invest()
	local side_num = wesnoth.current.side
	local side = wesnoth.sides[side_num]
	local items_available = stringx.split(side.variables["wc3_invest_items"] or "")
	local heroes_available = generate_hero_pool(5)
	local trainings_available = wc2_training.list_available(side_num, {2,3,4,5,6})
	local gold_available = true
	local picked_name
	local picks = rawget(_G, "wc3") and wc3.doctrines and wc3.doctrines.invest_picks(side_num) or 2
	for i = 1, picks do
		local res = wesnoth.sync.evaluate_single(_"WC2 Invest", function()
			return wc2_show_invest_dialog {
				items_available = items_available,
				heroes_available = heroes_available,
				trainings_available = trainings_available,
				gold_available = gold_available,
				pick_number = i, pick_total = picks, picked_name = picked_name,
			}
		end)
		picked_name = res.name
		if res.pick == "gold" then
			wc2_invest.do_gold()
			gold_available = nil
		elseif res.pick == "hero" then
			wc2_invest.do_hero(res.type)
			heroes_available = nil
		elseif res.pick == "training" then
			wc2_invest.do_training(res.type)
			trainings_available = nil
		elseif res.pick == "item" then
			wc2_invest.do_item(res.type)
			items_available = nil
		else
			error("wc2 invest: invalid pick , pick='" .. tostring(res.pick) .. "'.")
		end
	end

end

function wesnoth.wml_actions.wc2_invest(cfg)
	--disallow undoing.
	mathx.random(100)
	wc2_invest.invest()
end

return wc2_invest
