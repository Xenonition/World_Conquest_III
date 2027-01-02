-- WC2 Extras — persistent upgrades
-- State stored in side variables (wc3_upgrades.*), persists via savegame.
-- Fortification hex positions are placed each scenario and mirrored into side variables
-- so they survive save/load and MP rejoin.

local _ = wesnoth.textdomain 'wesnoth-wc'
local on_event = wesnoth.game_events.add_repeating

local upgrades = {}

-- Per-scenario fortification locations: { [side_num] = { barracks = {{x,y},...}, training = {{x,y},...} } }
local fortifications = {}

local function encode_locs(locs)
	local parts = {}
	for i, loc in ipairs(locs) do parts[i] = loc.x .. "," .. loc.y end
	return table.concat(parts, ";")
end

local function decode_locs(str)
	local locs = {}
	for x, y in (str or ""):gmatch("(%d+),(%d+)") do
		table.insert(locs, { x = tonumber(x), y = tonumber(y) })
	end
	return locs
end

local function persist_side(side_num)
	local vars = wesnoth.sides[side_num].variables
	local forts = fortifications[side_num] or { barracks = {}, training = {}, blacksmith = {}, cannon = {} }
	vars["wc3_forts_barracks"] = encode_locs(forts.barracks)
	vars["wc3_forts_training"] = encode_locs(forts.training)
	vars["wc3_forts_blacksmith"] = encode_locs(forts.blacksmith or {})
	vars["wc3_forts_cannon"] = encode_locs(forts.cannon or {})
	vars["wc3_pending_reinf"] = (upgrades.pending_reinforcements or {})[side_num] or 0
end

-- Save files and rejoining MP clients get a fresh Lua state; rebuild it from side variables
on_event("preload", function()
	fortifications = {}
	upgrades.pending_reinforcements = nil
	for side_num = 1, (wml.variables.wc2_player_count or 1) do
		local vars = wesnoth.sides[side_num] and wesnoth.sides[side_num].variables
		if vars then
			fortifications[side_num] = {
				barracks = decode_locs(vars["wc3_forts_barracks"]),
				training = decode_locs(vars["wc3_forts_training"]),
				blacksmith = decode_locs(vars["wc3_forts_blacksmith"]),
				cannon = decode_locs(vars["wc3_forts_cannon"]),
			}
			local reinf = vars["wc3_pending_reinf"] or 0
			if reinf > 0 then
				upgrades.pending_reinforcements = upgrades.pending_reinforcements or {}
				upgrades.pending_reinforcements[side_num] = reinf
			end
		end
	end
end)

function upgrades.init(config)
	upgrades.config = config
end

function upgrades.get_count(side_num, upgrade_id)
	local side = wesnoth.sides[side_num]
	return side.variables["wc3_upgrades." .. upgrade_id] or 0
end

function upgrades.purchase(side_num, upgrade_id)
	local side = wesnoth.sides[side_num]
	local key = "wc3_upgrades." .. upgrade_id
	side.variables[key] = (side.variables[key] or 0) + 1
end

-- Smith charges per map: none without a blacksmith
function upgrades.smith_charges(side_num)
	local count = upgrades.get_count(side_num, "blacksmith")
	if count <= 0 then return 0 end
	return upgrades.config.blacksmith_charges_first + upgrades.config.blacksmith_charges_more * (count - 1)
end

-- The side's special hexes of one kind this map: { { x =, y = }, ... }
function upgrades.forts_of(side_num, kind)
	return (fortifications[side_num] or {})[kind] or {}
end

-- The side's blacksmith hex this map, or nil
function upgrades.blacksmith_at(side_num, x, y)
	for _i, loc in ipairs((fortifications[side_num] or {}).blacksmith or {}) do
		if loc.x == x and loc.y == y then return loc end
	end
	return nil
end

-- What an upgrade costs a side that has `count` of it
function upgrades.price_at(upgrade_id, count)
	local base = upgrades.config.upgrade_prices[upgrade_id]
	if not base then return 999999 end
	local more = upgrades.config.upgrade_more_prices[upgrade_id]
	if more and count > 0 then base, count = more, count - 1 end
	-- (less a hair: 50 x 1.6 x 1.6 is 128.00000000000003 in floating point)
	return math.ceil(base * (upgrades.config.upgrade_price_escalation ^ count) - 0.0001)
end

function upgrades.get_price(side_num, upgrade_id)
	return upgrades.price_at(upgrade_id, upgrades.get_count(side_num, upgrade_id))
end

function upgrades.apply_for_side(side_num)
	local side = wesnoth.sides[side_num]

	local income_count = upgrades.get_count(side_num, "base_income")
	if income_count > 0 then
		wesnoth.wml_actions.modify_side {
			side = side_num,
			income = income_count * 3,
		}
	end

	local reinf_count = upgrades.get_count(side_num, "reinforcements")
	if reinf_count > 0 then
		upgrades.pending_reinforcements = upgrades.pending_reinforcements or {}
		upgrades.pending_reinforcements[side_num] = reinf_count
	end
end

function upgrades.apply_castle_hexes(side_num)
	fortifications[side_num] = { barracks = {}, training = {}, blacksmith = {}, cannon = {} }
	wesnoth.sides[side_num].variables.wc3_melts_left = upgrades.smith_charges(side_num)

	local castle_count = upgrades.get_count(side_num, "castle_hex")
	local supply_count = upgrades.get_count(side_num, "supply_village")
	local barracks_count = upgrades.get_count(side_num, "barracks")
	local training_count = upgrades.get_count(side_num, "training_ground")
	local smith_count = math.min(upgrades.get_count(side_num, "blacksmith"), 1)
	local cannon_count = math.min(upgrades.get_count(side_num, "cannon"), 1)

	if castle_count + supply_count + barracks_count + training_count + smith_count + cannon_count == 0 then
		return
	end

	local leader = wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
	if not leader then return end

	local castle_hexes = wesnoth.map.find {
		terrain = "C*,K*,*^C*,*^K*",
		wml.tag["and"] {
			x = leader.x, y = leader.y,
			radius = 999,
			wml.tag.filter_radius { terrain = "C*,K*,*^C*,*^K*" },
		},
	}

	local expansion_candidates = {}
	local seen = {}
	for _, hex in ipairs(castle_hexes) do
		local adj_list = { wesnoth.map.get_adjacent_hexes(hex) }
		for _, adj in ipairs(adj_list) do
			local terrain = wesnoth.current.map[adj]
			-- (the border around the map has terrain too)
			if terrain and wesnoth.current.map:on_board(adj) and not tostring(terrain):match("[CK]") then
				local coord_key = adj.x .. "," .. adj.y
				if not seen[coord_key] then
					seen[coord_key] = true
					table.insert(expansion_candidates, adj)
				end
			end
		end
	end

	mathx.shuffle(expansion_candidates)
	local placed = 0

	for i = 1, supply_count do
		if placed >= #expansion_candidates then break end
		placed = placed + 1
		local loc = expansion_candidates[placed]
		wesnoth.current.map[loc] = "Ch^Vov"
		wesnoth.map.set_owner(loc, side_num, false)
		wesnoth.wml_actions.item {
			x = loc.x, y = loc.y,
			image = "scenery/wc3-supply.png",
			z_order = -5,
		}
		wesnoth.wml_actions.label { x = loc.x, y = loc.y, text = _ "Supply" }
	end

	for i = 1, barracks_count do
		if placed >= #expansion_candidates then break end
		placed = placed + 1
		local loc = expansion_candidates[placed]
		wesnoth.current.map[loc] = "Ch"
		table.insert(fortifications[side_num].barracks, { x = loc.x, y = loc.y })
		wesnoth.wml_actions.item {
			x = loc.x, y = loc.y,
			image = "scenery/wc3-barracks.png",
			z_order = -5,
		}
		wesnoth.wml_actions.label { x = loc.x, y = loc.y, text = _ "Barracks" }
	end

	for i = 1, training_count do
		if placed >= #expansion_candidates then break end
		placed = placed + 1
		local loc = expansion_candidates[placed]
		wesnoth.current.map[loc] = "Ch"
		table.insert(fortifications[side_num].training, { x = loc.x, y = loc.y })
		wesnoth.wml_actions.item {
			x = loc.x, y = loc.y,
			image = "items/dummy.png",
			z_order = -5,
		}
		wesnoth.wml_actions.label { x = loc.x, y = loc.y, text = _ "Training" }
	end

	for i = 1, smith_count do
		if placed >= #expansion_candidates then break end
		placed = placed + 1
		local loc = expansion_candidates[placed]
		wesnoth.current.map[loc] = "Ch"
		table.insert(fortifications[side_num].blacksmith, { x = loc.x, y = loc.y })
		wesnoth.wml_actions.item {
			x = loc.x, y = loc.y,
			image = "items/anvil.png",
			z_order = -5,
		}
		wesnoth.wml_actions.label { x = loc.x, y = loc.y, text = _ "Blacksmith" }
	end

	for i = 1, cannon_count do
		if placed >= #expansion_candidates then break end
		placed = placed + 1
		local loc = expansion_candidates[placed]
		wesnoth.current.map[loc] = "Ch"
		table.insert(fortifications[side_num].cannon, { x = loc.x, y = loc.y })
		wesnoth.wml_actions.item {
			x = loc.x, y = loc.y,
			image = "scenery/wc3-cannon.png",
			z_order = -5,
		}
		wesnoth.wml_actions.label { x = loc.x, y = loc.y, text = _ "Cannon" }
	end

	for i = 1, castle_count do
		if placed >= #expansion_candidates then break end
		placed = placed + 1
		wesnoth.current.map[expansion_candidates[placed]] = "Ch"
	end
end

-- Apply at scenario start
on_event("wc2_start", function(cx)
	fortifications = {}
	upgrades.pending_reinforcements = {}
	for side_num = 1, (wml.variables.wc2_player_count or 1) do
		upgrades.apply_castle_hexes(side_num)
		upgrades.apply_for_side(side_num)
		wc3.placement.deliver_pending(side_num)
		persist_side(side_num)
	end
end)

-- Spawn reinforcements on turn 1
on_event("turn 1", function(cx)
	if not upgrades.pending_reinforcements then return end
	local sorted_sides = {}
	for side_num in pairs(upgrades.pending_reinforcements) do table.insert(sorted_sides, side_num) end
	table.sort(sorted_sides)
	for _, side_num in ipairs(sorted_sides) do
		local count = upgrades.pending_reinforcements[side_num]
		local leader = wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
		if leader then
			local adj_hexes = { wesnoth.map.get_adjacent_hexes(leader.x, leader.y) }
			local recruit_list = wesnoth.sides[side_num].recruit
			local spawned = 0
			for _, hex in ipairs(adj_hexes) do
				if spawned >= count then break end
				if not wesnoth.units.get(hex.x, hex.y) then
					wesnoth.wml_actions.unit {
						side = side_num,
						type = recruit_list[mathx.random(#recruit_list)],
						x = hex.x, y = hex.y,
						moves = 0, generate_name = true,
					}
					local u = wesnoth.units.get(hex.x, hex.y)
					if u then wc2_training.apply(u) end
					spawned = spawned + 1
				end
			end
		end
	end
	upgrades.pending_reinforcements = nil
	for side_num = 1, (wml.variables.wc2_player_count or 1) do
		wesnoth.sides[side_num].variables["wc3_pending_reinf"] = 0
	end
end)

-- Training ground XP
on_event("side turn end", function(cx)
	local side_num = wesnoth.current.side
	if not wc2_scenario.is_human_side(side_num) then return end
	local forts = fortifications[side_num]
	if not forts then return end
	local config = upgrades.config
	for _, loc in ipairs(forts.training) do
		local u = wesnoth.units.get(loc.x, loc.y)
		if u and u.side == side_num and not u.canrecruit then
			u.experience = u.experience + config.training_ground_xp_per_turn
			u:advance(true, true)
			wesnoth.interface.float_label(loc.x, loc.y, string.format("+%d XP", config.training_ground_xp_per_turn))
		end
	end
end)

-- Barracks spawn
on_event("side turn", function(cx)
	local side_num = wesnoth.current.side
	if not wc2_scenario.is_human_side(side_num) then return end
	local config = upgrades.config
	if wesnoth.current.turn % config.barracks_spawn_interval ~= 0 then return end
	local forts = fortifications[side_num]
	if not forts then return end
	local recruit_list = wesnoth.sides[side_num].recruit
	if #recruit_list == 0 then return end
	for _, loc in ipairs(forts.barracks) do
		if not wesnoth.units.get(loc.x, loc.y) then
			wesnoth.wml_actions.unit {
				side = side_num,
				type = recruit_list[mathx.random(#recruit_list)],
				x = loc.x, y = loc.y,
				moves = 0, generate_name = true,
			}
			local u = wesnoth.units.get(loc.x, loc.y)
			if u then wc2_training.apply(u) end
			wesnoth.interface.float_label(loc.x, loc.y, "Barracks recruit!")
		end
	end
end)

return upgrades
