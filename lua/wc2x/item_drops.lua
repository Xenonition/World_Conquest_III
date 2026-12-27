-- WC3 item drops (ADR 0002, decision 7; replaces LotI's DROPS, which also dropped from players'
-- units). An enemy unit that dies drops a WC3 item on its hex: config.wc3_drop_chance %, and
-- enemy leaders always. Weighted by the items' drop_weight. The item lies there as a map
-- [item] (wc3_item=<id>, wc3_owner=<side that made the kill>), so it survives save/load:
--   * a player's unit that stops on it is asked "Pick up item?" (lua/wc2x/ui/item_popup.lua);
--     yes puts it in that player's stash;
--   * right-clicking the hex shows "What does this item do?";
--   * at victory every item still on the ground goes to its owner's stash (or, with no
--     owner, the first player who still has a leader).

local _ = wesnoth.textdomain 'wesnoth-wc'
local on_event = wesnoth.require("on_event")

local drops = {}
local items, config, popup

local function is_enemy_side(side_num)
	if wc2_scenario.is_human_side(side_num) then return false end
	local vars = wesnoth.sides[side_num].variables
	return not (vars.wc2x_is_neutral or vars.wc2x_is_dawnbreaker)
end

-- A weighted random item id. Synced code only.
function drops.roll()
	local ids, total = {}, 0
	for id, item in pairs(items.catalog()) do
		if (tonumber(item.drop_weight) or 0) > 0 then ids[#ids + 1] = id end
	end
	table.sort(ids) -- pairs() order differs between clients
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

	on_event("die", function(ec)
		local unit = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
		if not unit or not is_enemy_side(unit.side) then return end
		local leader = unit.canrecruit and config.wc3_drop_from_leaders
		if not leader and mathx.random(100) > (config.wc3_drop_chance or 0) then return end
		local id = drops.roll()
		if not id then return end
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
