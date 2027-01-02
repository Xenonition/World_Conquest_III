-- WC3: fords, scattered over every generated map so that merfolk and nagas have places to fight on land.
-- A ford counts as grass or as shallow water, whichever suits the unit: nothing changes for land units.
-- Three kinds, all by chance (config.fords): ponds beside villages, short inlets from the sea, and pools
-- around the ways between keeps. They keep away from castles and never touch each other, so they can't
-- form a line to defend. Runs after the postgeneration scripts, on the finished map.

local FORD = "Wwf"
local fords = {}

-- hex x,y <-> one number, so that sets and lists need no tables per hex
local function key(x, y) return y * 1000 + x end
local function xy(k) return k % 1000, k // 1000 end

-- code_at(x, y): terrain code. w, h: playable size (hexes 1..w, 1..h). from, to: lists of keeps {x, y}
-- between which units march. blocked: set of keys that must stay as they are. cfg: config.fords.
-- Returns the hexes to turn into fords, as a list of groups of { x, y }, and how many of each kind.
function fords.plan(code_at, w, h, from, to, blocked, cfg)
	local near_cache = {}
	local function neighbours(k)
		if near_cache[k] then return near_cache[k] end
		local x, y = xy(k)
		local up = x % 2 == 0 and y or y - 1 -- even columns sit half a hex lower
		local out = {}
		for _i, n in ipairs { { x, y - 1 }, { x + 1, up }, { x + 1, up + 1 }, { x, y + 1 }, { x - 1, up + 1 }, { x - 1, up } } do
			if n[1] >= 1 and n[1] <= w and n[2] >= 1 and n[2] <= h then out[#out + 1] = key(n[1], n[2]) end
		end
		near_cache[k] = out
		return out
	end
	local codes, castles, villages, water = {}, {}, {}, {}
	for y = 1, h do
		for x = 1, w do
			local k, code = key(x, y), code_at(x, y)
			codes[k] = code
			if code:find("^[CK]") or code:find("%^[CK]") then castles[#castles + 1] = k
			elseif code:find("%^V") then villages[#villages + 1] = k
			elseif code:find("^W") and not code:find("%^") then water[#water + 1] = k end
		end
	end

	-- steps from the nearest of the given hexes, up to a limit
	local function distances(list, limit)
		local dist, queue = {}, {}
		for _i, k in ipairs(list) do dist[k] = 0; queue[#queue + 1] = k end
		local i = 1
		while queue[i] do
			local k = queue[i]
			if dist[k] < limit then
				for _j, n in ipairs(neighbours(k)) do
					if not dist[n] then dist[n] = dist[k] + 1; queue[#queue + 1] = n end
				end
			end
			i = i + 1
		end
		return dist, queue
	end
	local castle_dist = distances(castles, cfg.castle_distance - 1)
	local function plain(k)
		return not castle_dist[k] and not blocked[k] and codes[k]:find("^[GRD]") ~= nil and not codes[k]:find("%^")
	end

	-- the sea: the largest body of water
	local sea, sea_size, seen = {}, 0, {}
	local is_water = {}
	for _i, k in ipairs(water) do is_water[k] = true end
	for _i, start in ipairs(water) do
		if not seen[start] then
			local body, i = { start }, 1
			seen[start] = true
			while body[i] do
				for _j, n in ipairs(neighbours(body[i])) do
					if is_water[n] and not seen[n] then seen[n] = true; body[#body + 1] = n end
				end
				i = i + 1
			end
			if #body > sea_size then
				sea, sea_size = {}, #body
				for _j, k in ipairs(body) do sea[k] = true end
			end
		end
	end
	local function touches(k, set)
		for _i, n in ipairs(neighbours(k)) do if set[n] then return true end end
		return false
	end

	-- the ways between the keeps: cheapest paths, where plain ground is cheap
	local function step_cost(k)
		local code = codes[k]
		if code:find("^[XQ_]") or code:find("%^[XQ]") or code:find("^Wo") then return nil end
		if code:find("^M") then return 9 end
		if code:find("^H") then return 4 end
		if code:find("%^F") then return 3 end
		return code:find("^[GRDCKI]") and 1 or 2
	end
	local way, way_list = {}, {}
	for _i, a in ipairs(from) do
		local start = key(a[1], a[2])
		local cost, prev, buckets, last = { [start] = 0 }, {}, { [0] = { start } }, 0
		local c = 0
		while c <= last do
			for _j, k in ipairs(buckets[c] or {}) do
				if cost[k] == c then
					for _n, n in ipairs(neighbours(k)) do
						local s = step_cost(n)
						if s and (not cost[n] or c + s < cost[n]) then
							cost[n], prev[n] = c + s, k
							buckets[c + s] = buckets[c + s] or {}
							table.insert(buckets[c + s], n)
							last = math.max(last, c + s)
						end
					end
				end
			end
			c = c + 1
		end
		for _j, b in ipairs(to) do
			local k = prev[key(b[1], b[2])]
			while k and k ~= start do
				if not way[k] then way[k] = true; way_list[#way_list + 1] = k end
				k = prev[k]
			end
		end
	end
	local way_dist, near_way = distances(way_list, cfg.pool_way_distance)

	local taken, groups, counts = {}, {}, { ponds = 0, inlets = 0, pools = 0 }
	for _i, k in ipairs(water) do if codes[k] == FORD then taken[k] = true end end -- some maps have their own
	local function add(kind, hexes)
		for _i, k in ipairs(hexes) do
			if taken[k] or touches(k, taken) then return false end
		end
		local group = {}
		for i, k in ipairs(hexes) do taken[k] = true; group[i] = { xy(k) } end
		groups[#groups + 1] = group
		counts[kind] = counts[kind] + 1
		return true
	end
	local function chance(pct) return mathx.random(100) <= pct end
	local function plain_neighbours(k)
		local out = {}
		for _i, n in ipairs(neighbours(k)) do if plain(n) then out[#out + 1] = n end end
		mathx.shuffle(out)
		return out
	end
	local function apart(k, others, steps)
		local x, y = xy(k)
		for _i, o in ipairs(others) do
			local ox, oy = xy(o)
			if math.abs(x - ox) + math.abs(y - oy) < steps then return false end
		end
		return true
	end

	-- inlets: from the sea, towards the nearest way
	local shore, starts = {}, {}
	for y = 1, h do
		for x = 1, w do
			local k = key(x, y)
			if plain(k) and touches(k, sea) then shore[#shore + 1] = k end
		end
	end
	mathx.shuffle(shore)
	for _try = 1, math.max(cfg.inlet_tries_min, w * h // cfg.inlet_hexes_per_try) do
		if chance(cfg.inlet_chance) then
			local length = mathx.random(cfg.inlet_length[1], cfg.inlet_length[2])
			for _i, start in ipairs(shore) do
				if apart(start, starts, 10) then
					local path, on_path = { start }, { [start] = true }
					while #path < length do
						local best, best_score
						for _j, n in ipairs(plain_neighbours(path[#path])) do
							local joins = 0
							for _n, o in ipairs(neighbours(n)) do if on_path[o] then joins = joins + 1 end end
							if not on_path[n] and joins == 1 and not touches(n, sea) then
								local score = (way_dist[n] or 9) * 2 + mathx.random(0, 3)
								if not best or score < best_score then best, best_score = n, score end
							end
						end
						if not best then break end
						path[#path + 1], on_path[best] = best, true
					end
					if #path >= cfg.inlet_length[1] and add("inlets", path) then
						starts[#starts + 1] = start
						break
					end
				end
			end
		end
	end

	-- ponds: 1 or 2 hexes beside a village
	for _i, v in ipairs(villages) do
		if not castle_dist[v] and chance(cfg.pond_chance) then
			local spots = plain_neighbours(v)
			local pond = { spots[1] }
			if spots[1] and chance(70) then
				for j = 2, #spots do
					if #pond == 1 and touches(spots[j], { [spots[1]] = true }) then pond[2] = spots[j] end
				end
			end
			if #pond > 0 then add("ponds", pond) end
		end
	end

	-- pools: 2 or 3 hexes near a way
	local spots, centres = {}, {}
	for _i, k in ipairs(near_way) do if plain(k) then spots[#spots + 1] = k end end
	mathx.shuffle(spots)
	local want = w * h * mathx.random(50, 150) // (100 * cfg.pool_hexes_each)
	want = math.min(want, cfg.pools_max)
	for _i, k in ipairs(spots) do
		if counts.pools >= want then break end
		if apart(k, centres, 5) then
			local pool, size = { k }, mathx.random(2, 3)
			for _j, n in ipairs(plain_neighbours(k)) do if #pool < size then pool[#pool + 1] = n end end
			if #pool > 1 and add("pools", pool) then centres[#centres + 1] = k end
		end
	end
	return groups, counts
end

-- every x,y written in the scenario's events so far (bonus points, sounds, items): their hexes stay as they are
local function collect_hexes(t, set)
	local x, y = tonumber(t.x), tonumber(t.y)
	if x and y then set[key(x, y)] = true end
	for _i, v in ipairs(t) do
		if type(v) == "table" then collect_hexes(v, set) end
	end
end

-- On the global `map` while a scenario is generated (wct_map_generator.lua)
function fords.place(map, scenario_data, cfg)
	local keeps = { {}, {} } -- the players', the enemies'
	for i = 1, scenario_data.nplayers do
		local loc = map.special_locations[tostring(i)]
		if loc then table.insert(keeps[i <= scenario_data.nhumanplayers and 1 or 2], { loc[1], loc[2] }) end
	end
	local blocked = {}
	collect_hexes(scenario_data.scenario.event, blocked)
	local groups, counts = fords.plan(function(x, y) return map[{ x, y }] end, map.width - 2, map.height - 2,
		keeps[1], keeps[2], blocked, cfg)
	for _i, group in ipairs(groups) do
		for _j, hex in ipairs(group) do map[hex] = FORD end
	end
	wesnoth.log("info", string.format("fords: %d ponds, %d inlets, %d pools", counts.ponds, counts.inlets, counts.pools))
	local test_hook = rawget(_G, "wc3_fords_placed") -- tests/fords_generate.lua
	if test_hook then test_hook(groups) end
end

return fords
