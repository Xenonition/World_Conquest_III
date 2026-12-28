-- WC3 Final Boss (scenario 5): when the last regular leader and commander die, a warning; at the
-- start of the boss side's next turn the boss and its whole host land together at a random stretch
-- of map edge away from the players (boss_landing.lua) and act at once.

local on_event = wesnoth.game_events.add_repeating
local _ = wesnoth.textdomain "wesnoth-wc"

local boss = {}

local PENDING_VAR = "wc3_boss_pending" -- set between the warning and the landing

local boss_spawned = false
local boss_side_num = nil
local boss_unit_id = nil

-- Saves from before 0.26.0 made on map 5 have the old arena at the map centre, closed by a chasm
-- ring: the boss still appears there, and the ring opens.
local function old_arena()
	local cx, cy = wml.variables["wc3_arena_x"], wml.variables["wc3_arena_y"]
	if not (cx and cy) then return nil end
	for _i, h in ipairs(wesnoth.map.find { x = cx, y = cy, radius = 3 }) do
		if tostring(wesnoth.current.map[h]):match("^Qxu") then wesnoth.current.map[h] = "Rr" end
	end
	return { x = cx, y = cy, old = true }
end

local function player_units()
	local last = wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1
	return wesnoth.units.find_on_map { side = "1-" .. last }
end

local function lift_landing_fog(site)
	for side_num = 1, wml.variables["wc2_player_count"] or 1 do
		wesnoth.wml_actions.lift_fog {
			wml.tag.filter_side { side = side_num },
			x = site.x, y = site.y,
			radius = 7,
			multiturn = true,
		}
	end
end

function boss.current_def()
	local kind = wml.variables["wc3_boss_kind"]
	return kind and wc3.boss_roster.get(kind)
end

function boss.context()
	local id = wml.variables["wc3_boss_id"]
	local cx, cy = wml.variables["wc3_arena_x"], wml.variables["wc3_arena_y"]
	return {
		side = boss_side_num or wml.variables["wc3_boss_side"],
		cx = cx, cy = cy,
		boss = id and wesnoth.units.find_on_map({ id = id })[1],
	}
end

local function spawn_boss()
	if boss_spawned then return end
	boss_side_num = boss_side_num or wml.variables["wc3_boss_side"]
	if not boss_side_num then return end

	local landing = wc3.boss_landing
	local site = old_arena()
	if not site then
		site = landing.pick(player_units())
		if not site then return end -- no walkable hex free: try again next turn
		landing.make_camp(site)
		-- the Lich revives here, and phylacteries and lieutenants are placed around it (names kept
		-- from the old arena, for saves)
		wml.variables["wc3_arena_x"], wml.variables["wc3_arena_y"] = site.x, site.y
	end
	boss_spawned = true
	wml.variables[PENDING_VAR] = nil
	lift_landing_fog(site)

	local cx, cy = site.x, site.y
	-- someone may stand on the old arena's keep
	local blocker = wesnoth.units.get(cx, cy)
	if blocker then
		local bx, by = wesnoth.paths.find_vacant_hex(cx, cy, blocker)
		if bx then blocker:to_map(bx, by) end
	end

	-- measured before anything spawns: army size, escort buffs and boss HP scale with the players
	local scale = wc3.boss_scaling.measure()
	wc3.boss_scaling.save(scale)

	local kind = wc3.boss_roster.pick()
	local def = wc3.boss_roster.get(kind)
	wml.variables["wc3_boss_kind"] = kind
	local title = def.titles[mathx.random(#def.titles)]

	local unit_cfg = {
		x = cx, y = cy,
		type = def.type,
		side = boss_side_num,
		canrecruit = true,
		generate_name = true,
	}
	if wc2_heroes.trait_heroic then
		unit_cfg[1] = wml.tag.modifications {
			wml.tag.trait(wc2_heroes.trait_heroic),
		}
	end
	wesnoth.wml_actions.unit(unit_cfg)

	local boss_unit = wesnoth.units.find_on_map({ side = boss_side_num, canrecruit = true })[1]
	if boss_unit then
		local base_name = tostring(boss_unit.name)
		if base_name == "" then base_name = def.fallback_name end
		boss_unit.name = base_name .. " " .. tostring(title)
		wc3.boss_scaling.apply_boss_hp(boss_unit, scale.hp_pct)
		wc3.boss_scaling.apply_boss_difficulty(boss_unit, scale)
		boss_unit.hitpoints = boss_unit.max_hitpoints
		boss_unit_id = boss_unit.id
		wml.variables["wc3_boss_id"] = boss_unit.id
		wml.variables["wc3_boss_name"] = tostring(boss_unit.name)
	end

	wesnoth.sides[boss_side_num].hidden = false

	local function land(types, count, swift)
		for _i = 1, count do
			local u = wesnoth.units.create {
				type = types[mathx.random(#types)],
				side = boss_side_num,
				generate_name = true,
				random_traits = true,
			}
			if swift then
				u:add_modification("object", {
					id = "wc3_boss_flyer_swift",
					wml.tag.effect {
						apply_to = "movement_costs",
						replace = true,
						wml.tag.movement_costs {
							flat = 1, castle = 1, village = 1, forest = 1,
							hills = 1, mountains = 1, swamp = 1, sand = 1,
							cave = 1, shallow_water = 1, deep_water = 1,
							reef = 1, frozen = 1, fungus = 1, unwalkable = 1,
						},
					},
					wml.tag.effect {
						apply_to = "movement",
						increase = 3,
					},
				})
				u.moves = u.max_moves
			end
			if landing.place(u, site, swift) then wc3.boss_scaling.buff_escort(u, scale.bonuses) end
		end
	end
	land(def.army, scale.arena)
	land(def.edge, scale.edge, def.edge_swift) -- the fast outriders, around the escort

	wesnoth.wml_actions.music {
		name = "the_king_is_dead.ogg",
		immediate = true,
		append = false,
	}

	wesnoth.wml_actions.scroll_to { x = cx, y = cy }
	if not site.old then
		wesnoth.wml_actions.message {
			speaker = "narrator",
			message = site.ship and _ "Sails on the horizon! A host comes ashore."
				or _ "A host marches in from beyond the edge of the map.",
		}
	end

	wesnoth.wml_actions.message {
		side = boss_side_num,
		canrecruit = true,
		message = def.intro,
	}
	local intro = wc3.boss_scaling.intro_line(scale)
	if intro then
		wesnoth.wml_actions.message { speaker = "narrator", message = intro }
	end
	if def.on_spawn then def.on_spawn(boss.context()) end

	wesnoth.wml_actions.music {
		name = "battle-epic.ogg",
		immediate = true,
		append = false,
	}
	wesnoth.wml_actions.music {
		name = "the_dangerous_symphony.ogg",
		append = true,
	}
	wesnoth.wml_actions.music {
		name = "weight_of_revenge.ogg",
		append = true,
	}

	wesnoth.wml_actions.wc2_objectives {}
end

local function check_regular_leaders_dead(dying_x, dying_y)
	local scenario_num = wml.variables["wc2_scenario"] or 1
	if scenario_num ~= 5 then return false end
	if boss_spawned then return false end

	local nplayers = wml.variables["wc2_player_count"] or 1
	local first_enemy = math.max(nplayers, 3) + 1
	local n_enemy_sides = 4
	for i = first_enemy, first_enemy + n_enemy_sides - 1 do
		local leaders = wesnoth.units.find_on_map({ side = i, canrecruit = true })
		for _, l in ipairs(leaders) do
			if l.x ~= dying_x or l.y ~= dying_y then return false end
		end
		local commanders = wesnoth.units.find_on_map({ side = i, role = "commander", canrecruit = false })
		if #commanders > 0 then return false end
	end
	return true
end

local function restore_state()
	boss_side_num = wml.variables["wc3_boss_side"]
	local bid = wml.variables["wc3_boss_id"]
	if bid then
		boss_unit_id = bid
		boss_spawned = true
	end
end

function boss.init(config)
	on_event("preload", function()
		restore_state()
	end)

	-- the landing: "side turn" comes before the side's moves, so the host acts the turn it arrives
	on_event("side turn", function()
		if wml.variables[PENDING_VAR] and wesnoth.current.side == wml.variables["wc3_boss_side"] then spawn_boss() end
	end)

	on_event("die", function()
		local scenario_num = wml.variables["wc2_scenario"] or 1
		if scenario_num ~= 5 then return end

		local ec = wesnoth.current.event_context
		if not ec.x1 then return end -- defensive: a die event fired without a unit
		local dying = wesnoth.units.get(ec.x1, ec.y1)
		if not dying then return end

		if dying.canrecruit and not boss_spawned and not wml.variables[PENDING_VAR]
			and check_regular_leaders_dead(ec.x1, ec.y1) then
			wml.variables[PENDING_VAR] = true
			wesnoth.wml_actions.message {
				speaker = "narrator",
				message = _ "The last of their leaders has fallen, but it is not over. Their master is coming with a great host, and will arrive before your next turn. No one knows where.",
			}
			wesnoth.wml_actions.wc2_objectives {}
		end

		if not boss_spawned then return end
		local def = boss.current_def()
		local bid = wml.variables["wc3_boss_id"] or boss_unit_id
		if bid and dying.id == bid then
			if def and def.on_boss_death and def.on_boss_death(boss.context()) then
				boss_unit_id = wml.variables["wc3_boss_id"]
				wesnoth.wml_actions.wc2_objectives {}
				return
			end
			local boss_name = wml.variables["wc3_boss_name"] or "the Final Boss"
			wesnoth.wml_actions.message {
				side = "1",
				canrecruit = true,
				message = boss_name .. _ " is slain! Against all odds, we have prevailed.",
			}
			wesnoth.wml_actions.message {
				side = "1,2,3",
				canrecruit = false,
				message = _ "From a handful of soldiers to conquerors of an entire world. What a journey it has been.",
			}
			wesnoth.audio.play("ambient/ship.ogg")
			wesnoth.wml_actions.endlevel {
				result = "victory",
				carryover_percentage = 0,
				carryover_add = false,
				carryover_report = false,
				music = "sad.ogg",
				end_text = _ "The End",
				next_scenario = "",
			}
		elseif def and def.on_unit_death and def.on_unit_death(boss.context(), dying) then
			-- the dying unit is still on the map during the die event; leave it out of the counts
			boss.excluded_id = dying.id
			wesnoth.wml_actions.wc2_objectives {}
			boss.excluded_id = nil
		end
	end)

	-- One phase change per boss, at half HP
	on_event("attack end", function()
		if not boss_spawned or wml.variables["wc3_boss_phase_done"] then return end
		local def = boss.current_def()
		local ctx = boss.context()
		if not (def and ctx.boss) then return end
		if ctx.boss.hitpoints * 2 <= ctx.boss.max_hitpoints then
			wml.variables["wc3_boss_phase_done"] = true
			if def.on_phase then def.on_phase(ctx) end
			wesnoth.wml_actions.wc2_objectives {}
		end
	end)

	-- "turn refresh" fires after start-of-turn healing, so villages and healers can't cancel the aura
	on_event("turn refresh", function()
		if not boss_spawned then return end
		local def = boss.current_def()
		if not (def and def.on_turn_refresh) then return end
		local ctx = boss.context()
		if ctx.boss then def.on_turn_refresh(ctx, wesnoth.current.side) end
	end)
end

function boss.status_text()
	if wml.variables[PENDING_VAR] then
		return tostring(_ "The enemy's master and its host arrive at a random map edge before your next turn")
	end
	local def = boss_spawned and boss.current_def()
	return def and def.status_text and def.status_text(boss.excluded_id) or nil
end

function boss.is_boss_phase()
	return boss_spawned
end

function boss.get_boss_side()
	return boss_side_num
end

return boss
