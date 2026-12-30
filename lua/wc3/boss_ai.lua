-- How the final boss itself moves. Wesnoth's own AI decides; this only gives it a goal and an order:
--   * it goes where most of its army is, after the army has moved (the engine's leader_goal), and stops
--     short of hexes where the enemies in reach could kill it (max_risk);
--   * it attacks once most of the army has acted, and only enemies its own units stand close to or that
--     came close to it, so bait can't draw it out and the fast Wyrm doesn't fly ahead (attacks aspect);
--     it weighs its own losses (leader_aggression);
--   * enemies near it are worth more to the army (the engine's protect_unit goal);
--   * once the army is nearly gone it goes for the nearest player leader, whatever the risk.
-- Until 0.33 it had no goal: leaders don't march, so the army left it alone at its camp.

local M = {}

M.CLUSTER = 4      -- hexes: the unit with the most others this close marks the middle of the army
M.LAST_STAND = 5   -- with fewer units than this left it stops hiding behind them
M.MAX_RISK = 1.0   -- damage the enemies in reach may do on a hex, as a share of the boss's hitpoints
M.AGGRESSION = 0.4
M.SUPPORT = 2      -- hexes: "close" for the enemies it may attack
M.GUARD_RADIUS, M.GUARD_VALUE = 6, 5

local dist = wesnoth.map.distance_between

-- the unit of `list` with the lowest cost(u); the first in map order on a tie
local function least(list, cost)
	local best, best_cost
	for _i, u in ipairs(list) do
		local c = cost(u)
		if not best or c < best_cost or c == best_cost and (u.x < best.x or u.x == best.x and u.y < best.y) then
			best, best_cost = u, c
		end
	end
	return best
end

-- the boss's units that can march: not the phylacteries
local function army_of(side)
	local army = {}
	for _i, u in ipairs(wesnoth.units.find_on_map { side = side, canrecruit = false }) do
		if u.max_moves > 0 then army[#army + 1] = u end
	end
	return army
end

local function boss_turn(army)
	local waiting = 0
	for _i, u in ipairs(army) do
		if u.moves > 0 then waiting = waiting + 1 end
	end
	return #army < M.LAST_STAND or waiting * 4 <= #army
end

-- Unit filters of the attacks aspect (names in M.apply), which can't pair attackers with targets: while the
-- army acts the boss is left out, and after that only the boss's targets matter
function M.may_attack(u)
	return not u.canrecruit or boss_turn(army_of(u.side))
end

function M.may_be_attacked(foe)
	local boss = wml.variables.wc3_boss_id and wesnoth.units.get(wml.variables.wc3_boss_id)
	if not boss then return true end
	local army = army_of(boss.side)
	if #army < M.LAST_STAND or not boss_turn(army) or dist(foe, boss) <= M.SUPPORT then return true end
	for _i, u in ipairs(army) do
		if dist(foe, u) <= M.SUPPORT then return true end
	end
	return false
end

-- The leader_goal of the boss's side: { x, y, max_risk }, or an empty table
function M.goal()
	local boss = wml.variables.wc3_boss_id and wesnoth.units.get(wml.variables.wc3_boss_id)
	if not boss then return {} end
	local army = army_of(boss.side)
	if #army < M.LAST_STAND then
		local prey = least(wesnoth.units.find_on_map { side = "1-" .. (wml.variables.wc2_highest_player_side
			or wml.variables.wc2_player_count or 1), canrecruit = true }, function(u) return dist(boss, u) end)
		if not prey then return {} end
		-- a hex next to it: there is no path onto an enemy
		local x, y = wesnoth.paths.find_vacant_hex(prey.x, prey.y, boss)
		return x and { x = x, y = y, max_risk = 1000 } or {}
	end
	local middle = least(army, function(u)
		local n = 0
		for _i, v in ipairs(army) do
			if dist(u, v) <= M.CLUSTER then n = n + 1 end
		end
		return dist(boss, u) / 1000 - n
	end)
	return { x = middle.x, y = middle.y, max_risk = M.MAX_RISK }
end

function M.apply(side)
	wesnoth.wml_actions.modify_side {
		side = side,
		wml.tag.ai {
			leader_aggression = M.AGGRESSION,
			wml.tag.goal {
				name = "protect_unit", value = M.GUARD_VALUE, protect_radius = M.GUARD_RADIUS,
				wml.tag.criteria { side = side, canrecruit = true },
			},
		},
	}
	local function modify(action, path, child)
		wesnoth.wml_actions.modify_ai { side = side, action = action, path = path, child }
	end
	modify("add", "aspect[leader_goal].facet", wml.tag.facet {
		id = "wc3_boss_goal", engine = "lua", invalidate_on_gamestate_change = true,
		code = "return wc3.boss_ai.goal()",
	})
	modify("add", "aspect[attacks].facet", wml.tag.facet {
		id = "wc3_boss_attacks", name = "ai_default_rca::aspect_attacks", invalidate_on_gamestate_change = true,
		wml.tag.filter_own { lua_function = "wc3.boss_ai.may_attack" },
		wml.tag.filter_enemy { lua_function = "wc3.boss_ai.may_be_attacked" },
	})
	-- after the army's own moves (20000) instead of first, before anything that would use up its moves (10000), and
	-- no walking back to the keep
	modify("delete", "stage[main_loop].candidate_action[move_leader_to_keep]")
	modify("delete", "stage[main_loop].candidate_action[move_leader_to_goals]")
	modify("add", "stage[main_loop].candidate_action", wml.tag.candidate_action {
		id = "wc3_boss_follow", engine = "cpp", name = "ai_default_rca::move_leader_to_goals_phase",
		max_score = 15000, score = 15000,
	})
end

return M
