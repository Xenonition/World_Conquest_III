-- Creates the objectives of the scenarios: when you win and lose, who the enemies are, and what the
-- game does that nothing else announces. Every machine builds the same text (synced variables only).

local _ = wesnoth.textdomain 'wesnoth-wc'
local _lib = wesnoth.textdomain 'wesnoth-lib'

local GROUP_NAMES = { northerners = _ "Northerners", loyalists = _ "Loyalists", elves = _ "Elves", knalgans = _ "Knalgans",
	drakes = _ "Drakes", undead = _ "Undead", dunefolk = _ "Dunefolk" }

local function gold(text) return "<span color='#e0bd6a'><b>" .. tostring(text) .. "</b></span>" end

-- The army an enemy side recruits from ("Undead"), or nil when it isn't known
local function army_name(side)
	local group = side.variables["wc3_enemy_group"]
	local id = group and wml.variables[("wc2_enemy_army.group[%d].id"):format(group)]
	if not id then return nil end
	return tostring(GROUP_NAMES[id] or id:gsub("^%l", string.upper))
end

-- One line per enemy side: leader, army, and what makes a legendary leader special
local function enemy_lines()
	local lines, legends = {}, {}
	for _i, l in ipairs(wml.array_access.get("wc3_legends")) do legends[l.id or ""] = l end
	local dying = wesnoth.current.event_context
	for _i, side in ipairs(wesnoth.sides) do
		local army = not wc2_scenario.is_human_side(side.side) and army_name(side)
		if army then
			local leader
			for _j, u in ipairs(wesnoth.units.find_on_map { side = side.side, canrecruit = true }) do
				-- a dying unit is still on the map during its die event
				if not (dying.name == "die" and u.x == dying.x1 and u.y == dying.y1) then leader = leader or u end
			end
			local line
			if leader then
				line = string.format("%s: %s, %s", gold(army), tostring(leader.name), tostring(leader.__cfg.language_name))
				local legend = legends[leader.id]
				if legend and (legend.desc or "") ~= "" then line = line .. "\n      " .. tostring(legend.desc) end
			else
				line = string.format(tostring(_ "%s: leader slain"), gold(army))
			end
			lines[#lines + 1] = line
		end
	end
	return lines
end

-- What happens without being announced beforehand
local function hint_lines()
	local lines = {}
	local config, turns = wc3.config, wesnoth.scenario.turns
	if wc3.dawnbreakers then
		lines[#lines + 1] = string.format(tostring(_ "%s: from turn %d, every %d turns, elite enemies march in from the map edge to help the losing side."),
			gold(_ "Dawnbreakers"), wc3.dawnbreakers.start_turn(), config.dawnbreakers_interval)
	end
	if wc3.item_drops then
		local late = math.min(20, turns)
		lines[#lines + 1] = string.format(tostring(_ "%s: an enemy that carries items drops one %d%% of the time on turn 1, only %d%% on turn %d."),
			gold(_ "Item drops"), wc3.item_drops.drop_chance(1), wc3.item_drops.drop_chance(late), late)
	end
	if wc2_scenario.scenario_num() < 5 then
		lines[#lines + 1] = string.format(tostring(_ "%s: each turn you have left when you win means more gold, a cheaper shop and a bigger XP bottle on the next map."),
			gold(_ "Win early"))
	end
	lines[#lines + 1] = string.format(tostring(_ "%s: only units you recruit after a training get it."), gold(_ "Training"))
	return lines
end

function wesnoth.wml_actions.wc2_objectives(cfg)
	local boss = wc3 and wc3.final_boss
	local boss_phase = boss and boss.is_boss_phase()
	local win_desc = _ "Defeat all enemy leaders and commanders"
	if boss_phase then
		win_desc = string.format(tostring(_ "Defeat %s"), tostring(wml.variables["wc3_boss_name"] or _ "the Final Boss"))
	end

	local objectives = {
		silent = cfg and cfg.silent,
		summary = tostring(_lib("Difficulty: ")) .. tostring(wml.variables["wc2_difficulty.name"] or ""),
		notes_string = "<big>" .. tostring(_ "Enemies:") .. "</big>",
		wml.tag.objective { description = win_desc, condition = "win" },
		wml.tag.objective {
			description = string.format(tostring(_ "You haven't won by the end of turn %d"), wesnoth.scenario.turns),
			condition = "lose",
		},
		wml.tag.objective { description = _ "Lose your leader and all your commanders", condition = "lose" },
	}
	local function note(text) table.insert(objectives, wml.tag.note { description = text }) end

	local boss_status = boss and boss.status_text()
	if boss_status then note(boss_status) end
	if not boss_phase then
		local enemies = wc3 and enemy_lines() or {}
		for _i, line in ipairs(enemies) do note(line) end
	end
	-- the hints come last, under their own heading: [objectives] has one list of notes only
	local hints = { "<big>" .. tostring(_ "Good to know:") .. "</big>" }
	for _i, line in ipairs(wc3 and hint_lines() or {}) do hints[#hints + 1] = "<small>&#8226; " .. line .. "</small>" end
	hints[#hints + 1] = "<small>&#8226; " .. tostring(_ "Right-click an empty hex for the WoCopedia (rules, items, units) and to find a unit.") .. "</small>"
	objectives.note = table.concat(hints, "\n")
	wesnoth.wml_actions.objectives(objectives)
end

-- keep "leader slain" up to date, without opening the objectives
wesnoth.game_events.add_repeating("die", function()
	local ec = wesnoth.current.event_context
	local u = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
	if u and u.canrecruit and not wc2_scenario.is_human_side(u.side) and army_name(wesnoth.sides[u.side]) then
		wesnoth.wml_actions.wc2_objectives { silent = true }
	end
end)
