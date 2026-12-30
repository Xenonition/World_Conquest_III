-- How each player plays, for the Doctrines and Tenets the next run offers (doctrines.lua). Counts per map in
-- side variables (wc3_style.*); when the map ends every behaviour becomes a score, 100 = a typical player
-- (config.style_typical), and the run's average goes into the player's file. Recorded in every campaign,
-- whether or not Doctrines are switched on.

local style = {}
local on_event = wesnoth.game_events.add_repeating

local function key(name) return "wc3_style." .. name end
function style.get(side_num, name) return wesnoth.sides[side_num].variables[key(name)] or 0 end
function style.count(side_num, name, amount)
	if not wc2_scenario.is_human_side(side_num) then return end
	local vars = wesnoth.sides[side_num].variables
	vars[key(name)] = (vars[key(name)] or 0) + (amount or 1)
end

-- What the counts of one map say: behaviour -> value (nil: this map says nothing about it)
function style.values(side_num)
	local function c(name) return style.get(side_num, name) end
	local function share(part, whole) return whole > 0 and part * 100 // whole or nil end
	local turns = math.max(c("turns"), 1)
	local left = math.max(wesnoth.scenario.turns - wesnoth.current.turn, 0)
	return {
		leader_damage = share(c("leader_damage"), c("damage")),
		leader_hurt = share(c("leader_hurt"), c("hurt")),
		leader_kills = share(c("leader_kills"), c("kills")),
		recruits = c("recruits"),
		few_recruits = c("recruits"),
		recruit_turns = share(c("recruit_turns"), turns),
		losses = c("losses"),
		few_losses = c("losses"),
		recalls = c("recalls"),
		day_attacks = share(c("day_attacks"), c("attacks")),
		turns_left = share(left, math.max(wesnoth.scenario.turns, 1)),
		early_win = left >= wc3.config.doctrine_deadline_turns and 100 or 0,
		gold_held = c("gold_held") // turns,
		gold_end = math.max(wesnoth.sides[side_num].gold, 0),
		sites = c("sites"),
		mercenaries = c("mercenaries"),
		village_raids = c("village_raids"),
		shop_gold = c("shop_gold"), -- spent before this map: the shop opens after the last one was counted
	}
end

-- A value against the typical one, 100 = typical. few_* count the other way round.
function style.score(name, value, map)
	local typical = wc3.config.style_typical[name]
	if type(typical) == "table" then typical = typical[map] end
	if not typical or typical == 0 or not value then return nil end
	local s
	if name:find("^few_") then s = typical * 100 // math.max(value, 1) else s = value * 100 // typical end
	return math.min(s, wc3.config.style_max_score)
end

-- Adds the map to the run's sums and starts the counts over
function style.end_map(side_num)
	local vars = wesnoth.sides[side_num].variables
	local map = wc2_scenario.scenario_num()
	for name, value in pairs(style.values(side_num)) do
		local s = style.score(name, value, map)
		if s then
			vars["wc3_style_sum." .. name] = (vars["wc3_style_sum." .. name] or 0) + s
			vars["wc3_style_maps." .. name] = (vars["wc3_style_maps." .. name] or 0) + 1
		end
	end
	vars.wc3_style = nil
	vars.wc3_style_map = map
end

-- The run so far as the player's file keeps it, or nil before the first map ended
function style.run(side_num)
	local vars = wesnoth.sides[side_num].variables
	if not vars.wc3_run or not vars.wc3_style_map then return nil end
	local run = { id = vars.wc3_run, map = vars.wc3_style_map }
	for name in pairs(wc3.config.style_typical) do
		local n = vars["wc3_style_maps." .. name]
		if n then run[name] = vars["wc3_style_sum." .. name] // n end
	end
	return run
end

-- The last runs together, behaviour -> score; the newest counts most (config.style_run_weights)
function style.average(runs)
	local res = {}
	for name in pairs(wc3.config.style_typical) do
		local sum, weight = 0, 0
		for i, w in ipairs(wc3.config.style_run_weights) do
			local s = runs[i] and runs[i][name]
			if s then sum, weight = sum + s * w, weight + w end
		end
		if weight > 0 then res[name] = sum // weight end
	end
	return res
end

local function human_unit(x, y)
	local u = x and wesnoth.units.get(x, y)
	return u and wc2_scenario.is_human_side(u.side) and u or nil
end

-- from hit to for damage
local function hit(from, to, damage)
	if from then
		style.count(from.side, "damage", damage)
		if from.canrecruit then style.count(from.side, "leader_damage", damage) end
	end
	if to then
		style.count(to.side, "hurt", damage)
		if to.canrecruit then style.count(to.side, "leader_hurt", damage) end
	end
end

function style.init()
	local current = wesnoth.current
	-- in both hit events x1,y1 is the attacker and x2,y2 the defender
	on_event("attacker hits", function()
		local ec = current.event_context
		hit(human_unit(ec.x1, ec.y1), human_unit(ec.x2, ec.y2), ec.damage_inflicted or 0)
	end)
	on_event("defender hits", function()
		local ec = current.event_context
		hit(human_unit(ec.x2, ec.y2), human_unit(ec.x1, ec.y1), ec.damage_inflicted or 0)
	end)
	on_event("attack", function()
		local ec = current.event_context
		local u = human_unit(ec.x1, ec.y1)
		if not u then return end
		style.count(u.side, "attacks")
		if (wesnoth.schedule.get_time_of_day({ u.x, u.y }).lawful_bonus or 0) > 0 then style.count(u.side, "day_attacks") end
	end)
	on_event("die", function()
		local ec = current.event_context
		local dead, killer = human_unit(ec.x1, ec.y1), human_unit(ec.x2, ec.y2)
		if dead and not dead.canrecruit and not dead.variables.wc3_is_caravan then style.count(dead.side, "losses") end
		if killer and not dead then
			style.count(killer.side, "kills")
			if killer.canrecruit then style.count(killer.side, "leader_kills") end
		end
	end)
	on_event("recruit", function()
		local ec = current.event_context
		local u = human_unit(ec.x1, ec.y1)
		if not u then return end
		style.count(u.side, "recruits")
		if style.get(u.side, "last_recruit_turn") ~= current.turn then
			style.count(u.side, "recruit_turns")
			wesnoth.sides[u.side].variables[key("last_recruit_turn")] = current.turn
		end
	end)
	on_event("recall", function()
		local ec = current.event_context
		local u = human_unit(ec.x1, ec.y1)
		if u then style.count(u.side, "recalls") end
	end)
	on_event("capture", function()
		local ec = current.event_context
		local u, owner = human_unit(ec.x1, ec.y1), wml.variables.owner_side or 0
		if u and owner > 0 and not wc2_scenario.is_human_side(owner) then style.count(u.side, "village_raids") end
	end)
	on_event("side turn end", function()
		style.count(current.side, "turns")
		style.count(current.side, "gold_held", math.max(wesnoth.sides[current.side].gold, 0))
	end)
end

return style
