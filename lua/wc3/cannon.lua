-- The Cannon upgrade: a castle hex that shoots a unit across the map. A unit (not a leader) that starts its
-- turn on it flies until that turn ends: every terrain but walls costs it 1 move, and it has
-- config.cannon_moves more. Bought once. The hexes are placed and remembered by upgrades.lua.

local _ = wesnoth.textdomain 'wesnoth-wc'
local T = wml.tag

local cannon = {}
local config
local FLYING = "wc3_cannon_flight" -- unit variable while it flies

function cannon.can_fly(u, side_num)
	return u and u.side == side_num and not u.canrecruit and not u.variables.wc3_is_caravan
end

function cannon.launch(u)
	-- "turn end": the engine takes it off when the side ends its turn
	u:add_modification("object", { id = "wc3_cannon", duration = "turn end", T.effect { apply_to = "movement_costs", replace = true,
		T.movement_costs { deep_water = 1, shallow_water = 1, reef = 1, swamp_water = 1, flat = 1, sand = 1, forest = 1, hills = 1,
			mountains = 1, village = 1, castle = 1, cave = 1, frozen = 1, unwalkable = 1, fungus = 1 } },
		T.effect { apply_to = "movement", increase = config.cannon_moves } })
	u.moves = math.min(u.moves + config.cannon_moves, u.max_moves) -- the effect only raises the maximum
	u.variables[FLYING] = true
	wesnoth.interface.float_label(u.x, u.y, string.format(tostring(_ "Flies this turn, +%d moves"), config.cannon_moves), "224,189,106")
end

-- The turn is over: a unit above ground it can't stand on comes down on the nearest free hex it can
function cannon.land(u)
	u.variables[FLYING] = nil
	local id = u.id
	-- the engine has just rebuilt the unit, which drops LotI's build-up abilities
	if wc3.unit_rules then u = wc3.unit_rules.apply(u) end
	u = wesnoth.units.get(id) or u
	if u:movement_on(wesnoth.current.map[{ u.x, u.y }]) <= u.max_moves then return end
	-- (wesnoth.paths.find_vacant_hex only looks where the unit can walk, so not across open sea)
	local spot, best
	for _i, hex in ipairs(wesnoth.map.find { T["not"] { T.filter {} } }) do
		local dist = wesnoth.map.distance_between({ x = u.x, y = u.y }, hex)
		if (not best or dist < best) and u:movement_on(wesnoth.current.map[hex]) <= u.max_moves then spot, best = hex, dist end
	end
	if not spot then return end
	u:to_map(spot.x, spot.y)
	wesnoth.interface.float_label(spot.x, spot.y, tostring(_ "Landed here"), "224,189,106")
end

function cannon.init(config_mod, upgrades)
	config = config_mod
	local on_event = wesnoth.game_events.add_repeating
	on_event("turn refresh", function()
		local side_num = wesnoth.current.side
		for _i, loc in ipairs(upgrades.forts_of(side_num, "cannon")) do
			local u = wesnoth.units.get(loc.x, loc.y)
			if cannon.can_fly(u, side_num) then cannon.launch(u) end
		end
	end)
	on_event("side turn end", function()
		for _i, u in ipairs(wesnoth.units.find_on_map { side = wesnoth.current.side }) do
			if u.variables[FLYING] then cannon.land(u) end
		end
	end)
end

return cannon
