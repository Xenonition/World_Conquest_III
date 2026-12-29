-- Where the final boss's host comes ashore: a random stretch of map edge away from every player
-- unit. Used by final_boss.lua. Everything is read from synced state in a fixed order and rolled
-- with mathx.random, so all clients pick the same site. Call from synced code only.

local landing = {}

landing.PLAYER_DISTANCE = 12  -- hexes to the nearest player unit; if no site is, the farthest ones
landing.LAND_DEPTH = 2        -- on foot: within this many hexes of the edge row
landing.SEA_DEPTH = 10        -- by ship: a shore up to this deep, if open sea links it to the edge
landing.SHIP_RANGE = 3        -- the ship's hex is at most this far from the camp's keep
landing.ROOM_RADIUS = 5
landing.ROOM = 40             -- walkable hexes wanted within ROOM_RADIUS, so the host fits;
landing.ROOM_MAX = 70         -- more for a big host, up to this many of the 91 there

local KEEP, CASTLE = "Kud", "Cd"
local SHIP_IMAGE = "units/transport/transport-galleon.png"

local function key(x, y) return x * 1000 + y end

local function terrain_at(x, y) return tostring(wesnoth.current.map[{ x, y }]) end

local function adjacent_on_map(x, y)
	local map, res = wesnoth.current.map, {}
	for _i, h in ipairs { wesnoth.map.get_adjacent_hexes(x, y) } do
		if h.x >= 1 and h.y >= 1 and h.x <= map.playable_width and h.y <= map.playable_height then
			res[#res + 1] = { x = h.x, y = h.y }
		end
	end
	return res
end

-- hexes reachable from `starts` through hexes accept(x, y) allows; up to max_steps away if given.
-- Returns a set key -> { x, y, from = the start it was reached from }
local function flood(starts, accept, max_steps)
	local seen, frontier = {}, {}
	for _i, h in ipairs(starts) do
		if not seen[key(h.x, h.y)] then
			local node = { x = h.x, y = h.y }
			node.from = node
			seen[key(h.x, h.y)] = node
			frontier[#frontier + 1] = node
		end
	end
	local steps = 0
	while #frontier > 0 and not (max_steps and steps >= max_steps) do
		local next_frontier = {}
		for _i, h in ipairs(frontier) do
			for _j, a in ipairs(adjacent_on_map(h.x, h.y)) do
				if not seen[key(a.x, a.y)] and accept(a.x, a.y) then
					a.from = h.from
					seen[key(a.x, a.y)] = a
					next_frontier[#next_frontier + 1] = a
				end
			end
		end
		frontier = next_frontier
		steps = steps + 1
	end
	return seen
end

-- hexes a walking unit can reach from the players' leaders, whatever stands in the way
function landing.walkable(player_units)
	local walker = wesnoth.units.create { type = "Royal Guard", random_traits = false, generate_name = false }
	local passable = {}
	local starts = {}
	for _i, u in ipairs(player_units) do
		if u.canrecruit then starts[#starts + 1] = { x = u.x, y = u.y } end
	end
	return flood(starts, function(x, y)
		local code = terrain_at(x, y)
		if passable[code] == nil then passable[code] = wesnoth.units.movement_on(walker, code) < 99 end
		return passable[code]
	end)
end

-- key -> the open-sea hex (deep water linked to the map edge) nearest to it, within SHIP_RANGE
local function ship_hexes()
	local map = wesnoth.current.map
	local function deep(x, y) return terrain_at(x, y):match("^Wo") ~= nil end
	local rim = {}
	for x = 1, map.playable_width do
		for y = 1, map.playable_height do
			if (x == 1 or y == 1 or x == map.playable_width or y == map.playable_height) and deep(x, y) then
				rim[#rim + 1] = { x = x, y = y }
			end
		end
	end
	local sea = flood(rim, deep)
	local starts = {}
	for x = 1, map.playable_width do -- in map order, not pairs()
		for y = 1, map.playable_height do
			if sea[key(x, y)] then starts[#starts + 1] = { x = x, y = y } end
		end
	end
	local near = flood(starts, function() return true end, landing.SHIP_RANGE)
	return near
end

local function free(x, y)
	return wesnoth.current.map:on_board(x, y) -- map.find also returns the border hexes
		and not wesnoth.units.get(x, y) and #wesnoth.interface.get_items(x, y) == 0
		and not terrain_at(x, y):match("%^V")
end

-- the camp (keep + ring) may not cover a village, item, unit or castle
local function camp_fits(x, y)
	local hexes = adjacent_on_map(x, y)
	if #hexes < 6 then return false end
	hexes[#hexes + 1] = { x = x, y = y }
	for _i, h in ipairs(hexes) do
		local code = terrain_at(h.x, h.y)
		if not free(h.x, h.y) or code:match("^[KC]") or code:match("%^[KC]") then return false end
	end
	return true
end

-- The landing site for `host_size` units: { x, y, ship = { x, y } or nil, walk = set of walkable hexes }
function landing.pick(player_units, host_size)
	local map = wesnoth.current.map
	local walk = landing.walkable(player_units)
	local ships = ship_hexes()

	local edge, inland = {}, {}
	for x = 1, map.playable_width do
		for y = 1, map.playable_height do
			local code = terrain_at(x, y)
			if walk[key(x, y)] and not code:match("^[WS]") and camp_fits(x, y) then
				local depth = math.min(x - 1, y - 1, map.playable_width - x, map.playable_height - y)
				local ship = depth <= landing.SEA_DEPTH and ships[key(x, y)]
				local site = { x = x, y = y, ship = ship and { x = ship.from.x, y = ship.from.y } or nil }
				site.dist = math.huge
				for _i, u in ipairs(player_units) do
					site.dist = math.min(site.dist, wesnoth.map.distance_between({ x = x, y = y }, { x = u.x, y = u.y }))
				end
				table.insert((ship or depth <= landing.LAND_DEPTH) and edge or inland, site)
			end
		end
	end

	-- enough walkable hexes around it for the host
	local room = math.max(landing.ROOM, math.min(landing.ROOM_MAX, (host_size or 0) + 10))
	local function roomy(site)
		local n = 0
		for _i, h in ipairs(wesnoth.map.find { x = site.x, y = site.y, radius = landing.ROOM_RADIUS }) do
			if walk[key(h.x, h.y)] then n = n + 1 end
		end
		return n >= room
	end
	local function best_of(list)
		local far, max = {}, 0
		for _i, s in ipairs(list) do
			max = math.max(max, s.dist)
			if s.dist >= landing.PLAYER_DISTANCE then far[#far + 1] = s end
		end
		if #far > 0 then return far end
		for _i, s in ipairs(list) do
			if s.dist == max then far[#far + 1] = s end
		end
		return far
	end
	local roomy_edge = {}
	for _i, s in ipairs(edge) do
		if roomy(s) then roomy_edge[#roomy_edge + 1] = s end
	end
	-- a map whose whole rim is walls or crowded falls back to tighter, then inland sites
	for _i, list in ipairs { roomy_edge, edge, inland } do
		if #list > 0 then
			local sites = best_of(list)
			local site = sites[mathx.random(#sites)]
			site.walk = walk
			return site
		end
	end
end

-- Keep and castle ring for the boss, and the ship if it came by sea
function landing.make_camp(site)
	wesnoth.current.map[{ site.x, site.y }] = KEEP
	for _i, h in ipairs(adjacent_on_map(site.x, site.y)) do
		wesnoth.current.map[{ h.x, h.y }] = CASTLE
	end
	if site.ship and not wesnoth.units.get(site.ship.x, site.ship.y) then
		wesnoth.wml_actions.item { x = site.ship.x, y = site.ship.y, image = SHIP_IMAGE, name = "wc3_boss_ship" }
	end
end

-- Puts a unit on the free hex nearest the camp that it can stand on and the players can walk to, so none
-- is stranded on an islet.
function landing.place(unit, site)
	if not site.order then
		site.order = {}
		for _i, h in ipairs(wesnoth.map.find { x = site.x, y = site.y, radius = 14 }) do
			site.order[#site.order + 1] = { x = h.x, y = h.y, d = wesnoth.map.distance_between(site, h) }
		end
		table.sort(site.order, function(a, b)
			if a.d ~= b.d then return a.d < b.d end
			if a.x ~= b.x then return a.x < b.x end
			return a.y < b.y
		end)
	end
	for _i, h in ipairs(site.order) do
		if (h.d <= 1 or not site.walk or site.walk[key(h.x, h.y)]) and free(h.x, h.y)
			and wesnoth.units.movement_on(unit, terrain_at(h.x, h.y)) < 99 then
			unit:to_map(h.x, h.y)
			return true
		end
	end
	return false
end

return landing
