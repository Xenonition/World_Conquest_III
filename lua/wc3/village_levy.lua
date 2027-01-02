-- The Village Levy upgrade (bought once): right-click any empty village you own to recruit a unit there at its
-- normal price, as often as you can pay for. Like any recruit, it can't move or attack until next turn.
-- It fires the "recruit" event, so training, Doctrines, recruit pairs and invest work as for any recruit.
-- (The engine itself only recruits onto castle connected to a leader's keep.)

local _ = wesnoth.textdomain 'wesnoth-wc'

local village_levy = {}
local upgrades

local function leader_of(side_num)
	return wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
end

function village_levy.can(side_num, x, y)
	return wc2_scenario.is_human_side(side_num) and upgrades.get_count(side_num, "village_levy") > 0
		and wesnoth.map.get_owner(x, y) == side_num and not wesnoth.units.get(x, y) and leader_of(side_num) ~= nil
end

-- What the side can recruit: unit type ids
function village_levy.types(side_num)
	local out, seen = {}, {}
	local function add(list)
		for _i, id in ipairs(list or {}) do
			if not seen[id] and wesnoth.unit_types[id] then seen[id] = true; out[#out + 1] = id end
		end
	end
	add(wesnoth.sides[side_num].recruit)
	local leader = leader_of(side_num)
	add(leader and leader.extra_recruit)
	return out
end

-- Local: the player picks a type id, or nil
function village_levy.choose(side_num)
	local ui = wesnoth.dofile("./ui/common.lua")
	local explain = wesnoth.dofile("./ui/explain.lua")
	local gold, rows = wesnoth.sides[side_num].gold, {}
	for _i, id in ipairs(village_levy.types(side_num)) do
		local ut = wesnoth.unit_types[id]
		rows[#rows + 1] = { id = id, name = tostring(ut.name), icon = ui.icon(ut.image), disabled = gold < ut.cost,
			sub = ui.color(gold < ut.cost and "gray" or ui.GOLD, string.format(tostring(_ "%d gold"), ut.cost)) }
	end
	local i = ui.pick(string.format(tostring(_ "Raise a levy (you have %d gold)"), gold), _ "Recruit", rows,
		function(r) return explain.unit_type(r.id) end)
	return i and rows[i].id
end

-- Synced: recruits type_id at x,y if that is allowed. Returns the unit, or nil.
function village_levy.recruit(side_num, type_id, x, y)
	local allowed = false
	for _i, id in ipairs(village_levy.types(side_num)) do allowed = allowed or id == type_id end
	local side = wesnoth.sides[side_num]
	if not allowed or not village_levy.can(side_num, x, y) then return nil end
	local cost = wesnoth.unit_types[type_id].cost
	if side.gold < cost then return nil end
	side.gold = side.gold - cost
	wesnoth.wml_actions.unit { side = side_num, type = type_id, x = x, y = y, moves = 0, attacks_left = 0,
		generate_name = true, random_gender = true }
	local leader = leader_of(side_num)
	wesnoth.game_events.fire("recruit", x, y, leader.x, leader.y)
	return wesnoth.units.get(x, y)
end

function village_levy.init(upgrades_mod)
	upgrades = upgrades_mod
	wc2_utils.menu_item {
		id = "3_WC3_Village_Levy",
		description = _ "Raise a levy here...",
		image = "icons/wc3-village-levy.png~SCALE(25,25)",
		synced = true,
		filter = function(x, y)
			local side_num = wesnoth.current.side
			return wesnoth.sides[side_num].is_local and village_levy.can(side_num, x, y)
		end,
		handler = function(cx)
			local side_num = wesnoth.current.side
			if not village_levy.can(side_num, cx.x1, cx.y1) then return end
			local res = wesnoth.sync.evaluate_single(_ "Village Levy", function()
				return { type = village_levy.choose(side_num) or "" }
			end, function() return { type = "" } end, side_num)
			if (res.type or "") ~= "" then village_levy.recruit(side_num, res.type, cx.x1, cx.y1) end
		end,
	}
end

return village_levy
