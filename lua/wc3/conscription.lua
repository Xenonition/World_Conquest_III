-- The Conscription upgrade: recruit at a village. A unit that starts its turn on a village you own makes the
-- village ready for that turn; once it has stepped off, right-click the village to recruit a unit there at
-- its normal price. One a turn for each purchase, and not with an enemy close by.
-- It fires the "recruit" event, so training, Doctrines, recruit pairs and invest work as for any recruit.
-- (The engine itself only recruits onto castle connected to a leader's keep.)

local _ = wesnoth.textdomain 'wesnoth-wc'
local T = wml.tag

local conscription = {}
local READY, USED = "wc3_conscript_ready", "wc3_conscript_used" -- side variables: "x,y;x,y", recruits this turn
local config, upgrades

local function leader_of(side_num)
	return wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
end

function conscription.left(side_num)
	return upgrades.get_count(side_num, "conscription") - (wesnoth.sides[side_num].variables[USED] or 0)
end

-- The side's turn starts: which villages are held
function conscription.muster(side_num)
	local vars = wesnoth.sides[side_num].variables
	local ready = {}
	if upgrades.get_count(side_num, "conscription") > 0 then
		for _i, u in ipairs(wesnoth.units.find_on_map { side = side_num }) do
			if not u.variables.wc3_is_caravan and wesnoth.map.get_owner(u.x, u.y) == side_num then
				ready[#ready + 1] = u.x .. "," .. u.y
				if not conscription.enemy_near(side_num, u.x, u.y) then
					wesnoth.interface.float_label(u.x, u.y, tostring(_ "Conscripts ready"), "224,189,106")
				end
			end
		end
	end
	vars[READY] = table.concat(ready, ";")
	vars[USED] = 0
end

function conscription.enemy_near(side_num, x, y)
	for _i, u in ipairs(wesnoth.units.find_on_map { T.filter_location { x = x, y = y, radius = config.conscription_enemy_distance } }) do
		if wesnoth.sides.is_enemy(side_num, u.side) and not wesnoth.sides[u.side].variables.wc3_is_neutral then return true end
	end
	return false
end

function conscription.can(side_num, x, y)
	return wc2_scenario.is_human_side(side_num) and conscription.left(side_num) > 0
		and (";" .. (wesnoth.sides[side_num].variables[READY] or "") .. ";"):find(";" .. x .. "," .. y .. ";", 1, true) ~= nil
		and wesnoth.map.get_owner(x, y) == side_num and not wesnoth.units.get(x, y)
		and leader_of(side_num) ~= nil and not conscription.enemy_near(side_num, x, y)
end

-- What the side can recruit: unit type ids
function conscription.types(side_num)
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
function conscription.choose(side_num)
	local ui = wesnoth.dofile("./ui/common.lua")
	local explain = wesnoth.dofile("./ui/explain.lua")
	local gold, rows = wesnoth.sides[side_num].gold, {}
	for _i, id in ipairs(conscription.types(side_num)) do
		local ut = wesnoth.unit_types[id]
		rows[#rows + 1] = { id = id, name = tostring(ut.name), icon = ui.icon(ut.image), disabled = gold < ut.cost,
			sub = ui.color(gold < ut.cost and "gray" or ui.GOLD, string.format(tostring(_ "%d gold"), ut.cost)) }
	end
	local i = ui.pick(string.format(tostring(_ "Conscript a unit (you have %d gold)"), gold), _ "Recruit", rows,
		function(r) return explain.unit_type(r.id) end)
	return i and rows[i].id
end

-- Synced: recruits type_id at x,y if that is allowed. Returns the unit, or nil.
function conscription.recruit(side_num, type_id, x, y)
	local allowed = false
	for _i, id in ipairs(conscription.types(side_num)) do allowed = allowed or id == type_id end
	local side = wesnoth.sides[side_num]
	if not allowed or not conscription.can(side_num, x, y) then return nil end
	local cost = wesnoth.unit_types[type_id].cost
	if side.gold < cost then return nil end
	side.gold = side.gold - cost
	side.variables[USED] = (side.variables[USED] or 0) + 1
	wesnoth.wml_actions.unit { side = side_num, type = type_id, x = x, y = y, moves = 0, attacks_left = 0,
		generate_name = true, random_gender = true }
	local leader = leader_of(side_num)
	wesnoth.game_events.fire("recruit", x, y, leader.x, leader.y)
	return wesnoth.units.get(x, y)
end

function conscription.init(config_mod, upgrades_mod)
	config, upgrades = config_mod, upgrades_mod
	wesnoth.game_events.add_repeating("turn refresh", function()
		if wc2_scenario.is_human_side(wesnoth.current.side) then conscription.muster(wesnoth.current.side) end
	end)
	wc2_utils.menu_item {
		id = "3_WC3_Conscript",
		description = _ "Conscript a unit here...",
		image = "icons/crossed_sword_and_hammer.png~SCALE(25,25)",
		synced = true,
		filter = function(x, y)
			local side_num = wesnoth.current.side
			return wesnoth.sides[side_num].is_local and conscription.can(side_num, x, y)
		end,
		handler = function(cx)
			local side_num = wesnoth.current.side
			if not conscription.can(side_num, cx.x1, cx.y1) then return end
			local res = wesnoth.sync.evaluate_single(_ "Conscription", function()
				return { type = conscription.choose(side_num) or "" }
			end, function() return { type = "" } end, side_num)
			if (res.type or "") ~= "" then conscription.recruit(side_num, res.type, cx.x1, cx.y1) end
		end,
	}
end

return conscription
