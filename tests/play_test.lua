-- The changes tools/play_test.py makes to the temporary copy of the mod it runs: go straight from a save to
-- a later map with that save's army. Never loaded by the real game.
--   opts = { map = 5, boss = "lich" or "", boss_now = bool, check = bool, turns = n }

local on_event = wesnoth.game_events.add_repeating
local FLAG = "wc3_test_fielded"
local FIELDED = 20 -- per player, when the save is from the start of a map and only the leaders are on it

return function(opts)
	local function log(line) wesnoth.log("warning", "PLAYTEST " .. line) end
	local function players() return wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1 end

	-- remember who was on the map, then win it without the gacha and the shop
	local function leave_map()
		for side = 1, players() do
			local units = wesnoth.units.find_on_map { side = side, canrecruit = false }
			if #units == 0 then
				units = wesnoth.units.find_on_recall { side = side }
				local worth = {}
				for _, u in ipairs(units) do worth[u.id] = (wc3.target_value.worth(u)) end
				table.sort(units, function(a, b)
					if worth[a.id] ~= worth[b.id] then return worth[a.id] > worth[b.id] end
					return a.id < b.id
				end)
				for i = #units, FIELDED + 1, -1 do units[i] = nil end
			end
			for _, u in ipairs(units) do u.variables[FLAG] = true end
		end
		wc3.gacha_hero, wc3.shop = nil, nil
		wml.variables.wc2_scenario = opts.map - 1 -- the victory event adds one
		wesnoth.wml_actions.endlevel { result = "victory", carryover_percentage = 0, carryover_add = false,
			carryover_report = false, linger_mode = false }
	end

	local function field_army()
		local n = 0
		for side = 1, players() do
			local leader = wesnoth.units.find_on_map { side = side, canrecruit = true }[1]
			for _, u in ipairs(leader and wesnoth.units.find_on_recall { side = side } or {}) do
				if u.variables[FLAG] then
					local x, y = wesnoth.paths.find_vacant_hex(leader.x, leader.y, u)
					if x then
						u:to_map(x, y)
						u.hitpoints, u.moves = u.max_hitpoints, u.max_moves
						n = n + 1
					end
				end
			end
			for _, u in ipairs(wesnoth.units.find_on_map { side = side }) do u.variables[FLAG] = nil end
		end
		return n
	end

	local function bring_boss()
		for _, who in ipairs { { role = "commander", canrecruit = false }, { canrecruit = true } } do
			for side = players() + 1, #wesnoth.sides do
				if side ~= wml.variables.wc3_boss_side and not wesnoth.sides[side].variables.wc3_is_neutral then
					wesnoth.wml_actions.kill { side = side, role = who.role, canrecruit = who.canrecruit, animate = false, fire_event = true }
				end
			end
		end
	end

	local function arrived() return (wml.variables.wc2_scenario or 1) >= opts.map end

	on_event("preload", function()
		wc3_debug_enabled = true
		if not arrived() then leave_map() end
	end, -50)

	on_event("start", function()
		if not arrived() then return end
		if opts.boss ~= "" then wml.variables.wc3_boss_force = opts.boss end
		log("map " .. wml.variables.wc2_scenario .. ", " .. field_army() .. " units fielded")
		if opts.check then
			-- a level-up would open a dialog
			for side = 1, players() do
				for _, u in ipairs(wesnoth.units.find_on_map { side = side }) do u.max_experience, u.experience = 99999, 0 end
			end
		end
		if opts.boss_now then bring_boss() end
	end, -50)

	wc2_utils.menu_item {
		id = "0_WC3_Test_Boss",
		description = "TEST: kill every enemy leader (the boss lands after End Turn)",
		image = "icons/action/editor-tool-unit_25.png",
		synced = true,
		filter = function()
			return wml.variables.wc2_scenario == 5 and not wml.variables.wc3_boss_id and not wml.variables.wc3_boss_pending
		end,
		handler = bring_boss,
	}

	if not opts.check then return end
	-- nobody at the keyboard: no messages, the players pass
	wesnoth.wml_actions.message = function() end
	on_event("turn refresh", function()
		if not arrived() then return end
		local side, turn = wesnoth.current.side, wesnoth.current.turn
		if turn > opts.turns then return log("done") end
		if wml.variables.wc3_boss_id and side == wml.variables.wc3_boss_side then
			local r, boss = wc3.boss_scaling.saved(), wesnoth.units.get(wml.variables.wc3_boss_id)
			log(string.format("turn %d: %s at %d,%d, army %d, items %d, no room for %d", turn, boss and boss.type or "?",
				boss and boss.x or 0, boss and boss.y or 0, r.army, r.items, r.stranded or 0))
		end
		if side <= players() then wesnoth.wml_actions.end_turn {} end
	end, -50)
end
