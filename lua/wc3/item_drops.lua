-- Enemy items and drops (ADR 0002; replaces LotI's DROPS, which also dropped from players'
-- units, and WC2's one artifact per enemy side).
--   * Carrying: an enemy unit of level 1+ that is recruited carries an item with
--     config.enemy_item_chance[scenario] %, then another with config.enemy_item_extra_chance %
--     each, up to its slots. Rolled by drop_weight from items worth at most
--     config.enemy_item_max_points[scenario], equipped like a player's (first attack that fits).
--   * Dropping: when an enemy carrying items dies, config.enemy_item_drop_chance % that one of
--     them (picked at random) drops on its hex. The rest are lost with it.
-- A dropped item lies there as a map
-- [item] (wc3_item=<id>, wc3_owner=<side that made the kill>), so it survives save/load:
--   * a player's unit that stops on it is asked "Pick up item?" (lua/wc3/ui/item_popup.lua);
--     yes puts it in that player's stash;
--   * right-clicking the hex shows "What does this item do?";
--   * at victory every item still on the ground goes to its owner's stash (or, with no
--     owner, the first player who still has a leader).

local _ = wesnoth.textdomain 'wesnoth-wc'
local on_event = wesnoth.require("on_event")

local drops = {}
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")
local items, config, popup

local function is_enemy_side(side_num)
	if wc2_scenario.is_human_side(side_num) then return false end
	local vars = wesnoth.sides[side_num].variables
	return not (vars.wc3_is_neutral or vars.wc3_is_dawnbreaker)
end

-- A weighted random item id; accept(item) narrows the choice. Synced code only.
function drops.roll(accept)
	local ids, total = {}, 0
	for id, item in pairs(items.catalog()) do
		if (tonumber(item.drop_weight) or 0) > 0 and (not accept or accept(item)) then ids[#ids + 1] = id end
	end
	byte_order.sort(ids) -- pairs() order differs between clients, and plain sort by locale
	for _i, id in ipairs(ids) do total = total + tonumber(items.get(id).drop_weight) end
	if total <= 0 then return nil end
	local r = mathx.random(total)
	for _i, id in ipairs(ids) do
		r = r - tonumber(items.get(id).drop_weight)
		if r <= 0 then return id end
	end
end

-- Puts item id on the ground at x,y. Synced code only.
function drops.place(x, y, id, owner)
	wesnoth.wml_actions.item {
		x = x, y = y, image = items.get(id).image, z_order = 20,
		wml.tag.variables { wc3_item = id, wc3_owner = owner },
	}
end

local function by_scenario(list)
	if type(list) ~= "table" then return tonumber(list) or 0 end
	local n = wc2_scenario.scenario_num and wc2_scenario.scenario_num() or 1
	return list[math.min(math.max(n, 1), #list)] or 0
end

-- Gives an enemy unit its items (see the top of this file). Synced code only.
function drops.arm(unit)
	local slots = items.slots(unit)
	if slots == 0 or mathx.random(100) > by_scenario(config.enemy_item_chance) then return 0 end
	local cap = by_scenario(config.enemy_item_max_points)
	local count = 0
	repeat
		local id = drops.roll(function(item)
			return items.kind(item) ~= "book" and (tonumber(item.points) or 0) <= cap and not items.unusable_reason(unit, item)
		end)
		if not id then break end
		local targets = items.attune_targets(unit, items.get(id))
		if not items.equip(unit, id, targets and targets[1]) then break end
		unit = wesnoth.units.get(unit.id)
		count = count + 1
	until count >= slots or mathx.random(100) > (config.enemy_item_extra_chance or 0)
	return count
end

-- The first player side that still has a leader
local function fallback_owner()
	for s = 1, wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1 do
		if wc2_scenario.is_human_side(s) and wesnoth.units.find_on_map({ side = s, canrecruit = true })[1] then return s end
	end
end

function drops.ground_items(x, y)
	local list = {}
	for _i, it in ipairs(wesnoth.interface.get_items(x, y)) do
		if it.variables.wc3_item and items.get(it.variables.wc3_item) then list[#list + 1] = it end
	end
	return list
end

function drops.init(items_mod, config_mod)
	items, config = items_mod, config_mod
	popup = wesnoth.dofile("./ui/item_popup.lua").bind(items)

	on_event("recruit", function(ec)
		local unit = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
		if unit and is_enemy_side(unit.side) then drops.arm(unit) end
	end)

	on_event("die", function(ec)
		local unit = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
		if not unit or not is_enemy_side(unit.side) then return end
		local carried = items.equipped(unit)
		if #carried == 0 or mathx.random(100) > (config.enemy_item_drop_chance or 0) then return end
		local id = carried[mathx.random(#carried)].id
		if not items.get(id) then return end
		local killer = ec.x2 and wesnoth.units.get(ec.x2, ec.y2)
		local owner = killer and wc2_scenario.is_human_side(killer.side) and killer.side or nil
		drops.place(ec.x1, ec.y1, id, owner)
		wesnoth.interface.float_label(ec.x1, ec.y1, "<span color='#e0bd6a'>" .. tostring(items.get(id).name) .. "</span>")
		wesnoth.allow_undo(false)
	end)

	-- fired by game_mechanics/dropping.lua when a unit stops on a map [item]
	on_event("wc2_drop_pickup", function(ec)
		local it = wc2_dropping.current_item
		local id = it and it.variables.wc3_item
		local item = id and items.get(id)
		if not item then return end
		local unit = wesnoth.units.get(ec.x1, ec.y1)
		if not unit or not wc2_scenario.is_human_side(unit.side) then return end
		local res = wesnoth.sync.evaluate_single(_ "Pick up item", function()
			return { take = popup.pickup(item, unit.name) }
		end, function() return { take = true } end, unit.side)
		if not res.take then return end
		items.give(unit.side, id)
		wc2_dropping.item_taken = true
		wesnoth.allow_undo(false)
		wesnoth.interface.float_label(ec.x1, ec.y1, string.format(tostring(_ "%s: to your stash"), tostring(item.name)), "224,189,106")
	end)

	-- victory: whatever is still on the ground goes to its owner's stash. Priority 10: before
	-- scenario.lua's victory handler moves on to the next map.
	on_event("victory", function()
		local map = wesnoth.current.map
		for x = 1, map.playable_width do for y = 1, map.playable_height do
		for _i, it in ipairs(drops.ground_items(x, y)) do
			local id = it.variables.wc3_item
			do
				local owner = tonumber(it.variables.wc3_owner)
				if not (owner and wesnoth.units.find_on_map({ side = owner, canrecruit = true })[1]) then
					owner = fallback_owner()
				end
				if owner then items.give(owner, id) end
				wesnoth.interface.remove_item(it.x, it.y, it.name)
			end
		end
		end end
	end, 10)

	wc2_utils.menu_item {
		id = "3_WC3_Ground_Item",
		description = _ "What does this item do?",
		image = "help/closed_section.png~SCALE(18,17)",
		synced = false,
		filter = function(x, y) return #drops.ground_items(x, y) > 0 end,
		handler = function(cx)
			for _i, it in ipairs(drops.ground_items(cx.x1, cx.y1)) do popup.remind(items.get(it.variables.wc3_item)) end
		end,
	}
end

return drops
