-- The final boss's army, bought with a budget taken from the players' own strength when it lands:
--   value  = gold value of every player unit on the map: cost, items, buffs (target_value.worth)
--   budget = value x config.boss_army_pct (by difficulty)
--   config.boss_army_item_pct % of the budget buys items, the rest random units from every faction
-- The more the players have, the more units come and the better they are equipped. Difficulty also
-- changes the boss's own HP and damage (config.boss_difficulty).
-- Everything here is computed from synced game state; the unit types are rolled on one machine
-- (unit_pool.lua). Call from synced code only.

local _ = wesnoth.textdomain "wesnoth-wc"

local scaling = {}

local RESULT_VAR = "wc3_boss_scaling"

local function type_cost(id) return wesnoth.unit_types[id].cost end

local function difficulty()
	return wc3.config.boss_difficulty[wesnoth.scenario.difficulty] or wc3.config.boss_difficulty.NORMAL
end

function scaling.measure()
	local value, count, detail = 0, 0, {}
	for _i, side in ipairs(wesnoth.sides) do
		if wc2_scenario.is_human_side(side.side) then
			local units, items, buffs, n = 0, 0, 0, 0
			for _j, u in ipairs(wesnoth.units.find_on_map { side = side.side }) do
				local worth, item_gold, buff_gold = wc3.target_value.worth(u)
				value = value + worth
				units, items, buffs, n = units + worth - item_gold - buff_gold, items + item_gold, buffs + buff_gold, n + 1
			end
			count = count + n
			detail[#detail + 1] = string.format("  side %d: %d units %d, items %d, buffs %d", side.side, n, units, items, buffs)
		end
	end
	local diff = difficulty()
	local budget = value * diff.army_pct // 100
	local item_gold = budget * wc3.config.boss_army_item_pct // 100
	return {
		value = value, units = count, budget = budget, unit_gold = budget - item_gold, item_gold = item_gold,
		diff_hp = diff.hp, diff_damage = diff.damage, detail = table.concat(detail, "\n"),
	}
end

-- A type that fights on land: merfolk and nagas would crawl after the players
local function walks(id)
	local u = wesnoth.units.create { type = id, random_traits = false, generate_name = false }
	return wesnoth.units.movement_on(u, "Gg") <= 1
end

-- Random types worth at most `gold` together. Returns the ids and the gold left (all of the units
-- that would exceed config.boss_army_max leave theirs for items).
function scaling.buy_units(gold)
	local config = wc3.config
	local ids = wc3.unit_pool.sync_ids(function()
		local pools, usable, picked, left = {}, {}, {}, gold
		for i, entry in ipairs(config.boss_army_levels) do pools[i] = wc3.unit_pool.get(entry.level) end
		while #picked < config.boss_army_max do
			-- only types that can walk and are still affordable
			local total = 0
			for i, pool in ipairs(pools) do
				for j = #pool, 1, -1 do
					local id = pool[j]
					if usable[id] == nil then usable[id] = type_cost(id) > 0 and walks(id) end
					if not usable[id] or type_cost(id) > left then table.remove(pool, j) end
				end
				if #pool > 0 then total = total + config.boss_army_levels[i].weight end
			end
			if total == 0 then break end
			local roll = mathx.random(total)
			for i, pool in ipairs(pools) do
				if #pool > 0 then
					roll = roll - config.boss_army_levels[i].weight
					if roll <= 0 then
						local id = pool[mathx.random(#pool)]
						picked[#picked + 1] = id
						left = left - type_cost(id)
						break
					end
				end
			end
		end
		return picked
	end)
	for _i, id in ipairs(ids) do gold = gold - type_cost(id) end
	return ids, gold
end

-- One random item the unit can wear for at most `gold`. Returns its price, or nil.
local function give_item(unit_id, gold)
	local items, drops = wc3.items, wc3.item_drops
	local u = wesnoth.units.get(unit_id)
	if not u or #items.equipped(u) >= items.slots(u) then return nil end
	local worn = {}
	for _i, e in ipairs(items.equipped(u)) do worn[e.id] = true end
	local id = drops.roll(function(item)
		return items.kind(item) ~= "book" and not worn[item.id] and drops.price(item) <= gold
			and not items.unusable_reason(u, item)
	end)
	if not id or not items.equip(u, id) then return nil end
	return drops.price(items.get(id))
end

-- Spends `gold` on items: the boss fills its slots first, then the army in random order, one each per
-- round, until nothing more is affordable. Returns the number of items and the gold left.
function scaling.equip(boss_id, army_ids, gold)
	local count = 0
	local function buy(id)
		local price = give_item(id, gold)
		if not price then return false end
		gold, count = gold - price, count + 1
		return true
	end
	while buy(boss_id) do end
	local order = {}
	for i, id in ipairs(army_ids) do order[i] = id end
	mathx.shuffle(order)
	while #order > 0 do
		local again = {}
		for _i, id in ipairs(order) do
			if buy(id) then again[#again + 1] = id end
		end
		order = again
	end
	for _i, list in ipairs { { boss_id }, army_ids } do
		for _j, id in ipairs(list) do
			local u = wesnoth.units.get(id)
			if u then u.hitpoints, u.moves = u.max_hitpoints, u.max_moves end
		end
	end
	return count, gold
end

-- stored at the landing, so the Lich's revival and the debug readout use the same numbers
function scaling.save(result)
	wml.variables[RESULT_VAR] = {
		value = result.value, budget = result.budget, army = result.army, items = result.items,
		stranded = result.stranded, diff_hp = result.diff_hp, diff_damage = result.diff_damage,
	}
end

function scaling.saved()
	return wml.variables[RESULT_VAR]
end

function scaling.apply_boss_difficulty(u, result)
	local hp, damage = result and result.diff_hp or 0, result and result.diff_damage or 0
	if not u or (hp == 0 and damage == 0) then return end
	local obj = { id = "wc3_boss_difficulty" }
	if hp ~= 0 then table.insert(obj, wml.tag.effect { apply_to = "hitpoints", increase_total = hp .. "%" }) end
	if damage ~= 0 then table.insert(obj, wml.tag.effect { apply_to = "attack", increase_damage = damage .. "%" }) end
	u:add_modification("object", obj)
end

function scaling.intro_line(result)
	local lines = { string.format(tostring(_ "Your armies are worth %d gold. Against them stand %d warriors from every land you conquered, carrying %d items."),
		result.value, result.army, result.items) }
	if result.diff_hp ~= 0 or result.diff_damage ~= 0 then
		table.insert(lines, string.format(tostring(_ "%s difficulty: the enemy's master has %+d%% hitpoints and %+d%% damage."),
			tostring(wml.variables["wc2_difficulty.name"] or ""), result.diff_hp, result.diff_damage))
	end
	return table.concat(lines, "\n")
end

function scaling.readout()
	local r = scaling.measure()
	local lines = {
		string.format("Gold value of all player units on the map: %d", r.value),
		r.detail,
		string.format("Difficulty %s: army budget %d%% of that = %d gold", tostring(wesnoth.scenario.difficulty), difficulty().army_pct, r.budget),
		string.format("  -> %d for random units (at most %d), %d for their items", r.unit_gold, wc3.config.boss_army_max, r.item_gold),
		string.format("Boss: %+d%% HP, %+d%% damage", r.diff_hp, r.diff_damage),
	}
	local saved = scaling.saved()
	if saved and saved.army then
		table.insert(lines, string.format("At the landing: value %d, budget %d, %d units, %d items, %d units found no room",
			saved.value, saved.budget, saved.army, saved.items, saved.stranded or 0))
	end
	return table.concat(lines, "\n")
end

return scaling
