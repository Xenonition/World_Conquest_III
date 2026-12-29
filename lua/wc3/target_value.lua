-- What a player's unit is worth to the enemy AI. The engine rates an attack by chance to kill x the
-- target's cost, so a hero in good gear counted like a fresh recruit of its type, and a leader like
-- anyone else. Its formula can't be changed, but a unit's own cost can: before each enemy turn, every
-- player unit gets a cost that includes its items, its buffs and being the leader. (The engine adds up to
-- double for experience.) Nothing else reads a unit's own cost: use wesnoth.unit_types[u.type].cost.

local target_value = {}

-- A table's keys and values in a fixed order, to compare two effects
local function signature(cfg)
	local parts = {}
	for k, v in pairs(cfg) do
		if type(k) == "string" then parts[#parts + 1] = k .. "=" .. tostring(v) end
	end
	table.sort(parts)
	for _i, child in ipairs(cfg) do parts[#parts + 1] = "[" .. child[1] .. "]" .. signature(child[2]) end
	return table.concat(parts, ";")
end

-- The shrine buffs: ids of those that are traits, and the effects of the plain ones. Not the retired
-- traits (weight 0): they share ids with strong, quick etc., which every recruit rolls.
local BUFF_TRAITS, BUFF_EFFECTS

-- Gold's worth of items worn and books read, and the number of shrine and gacha buffs
local function investment(u)
	if not BUFF_TRAITS then
		BUFF_TRAITS, BUFF_EFFECTS = {}, {}
		for _i, buff in ipairs(wc3.config.shrine_buffs) do
			if buff.trait then BUFF_TRAITS[buff.trait.id] = buff.weight > 0 else BUFF_EFFECTS[signature(buff.effect)] = true end
		end
	end
	local gold, buffs = 0, 0
	local mods = wml.get_child(u.__cfg, "modifications") or {}
	for trait in wml.child_range(mods, "trait") do
		if BUFF_TRAITS[trait.id] then buffs = buffs + 1 end
	end
	for obj in wml.child_range(mods, "object") do
		local item = wc3.items.get(obj.wc3_item or obj.wc3_book or "")
		if item then
			gold = gold + wc3.item_drops.price(item)
		elseif tostring(obj.id or ""):find("^wc3_gacha_") then
			buffs = buffs + 1
		else
			-- a shrine's plain buff carries no name (poi.lua), and training leaves unnamed objects too
			local eff = not obj.id and #obj == 1 and wml.get_child(obj, "effect")
			if eff and BUFF_EFFECTS[signature(eff)] then buffs = buffs + 1 end
		end
	end
	return gold, buffs
end

-- What a unit is worth in all, uncapped: cost + items + buffs, and the last two on their own. The final
-- boss's army is bought from the sum over all player units (boss_scaling.lua).
function target_value.worth(u)
	local gold, buffs = investment(u)
	local buff_gold = buffs * wc3.config.ai_value_per_buff
	return wesnoth.unit_types[u.type].cost + gold + buff_gold, gold, buff_gold
end

function target_value.of(u)
	local config = wc3.config
	local cost = wesnoth.unit_types[u.type].cost
	if u.canrecruit then return cost * config.ai_value_leader end
	return math.min((target_value.worth(u)), cost * config.ai_value_cap)
end

-- Sets the cost of every player unit on the map. Only creating a unit sets its cost, so one whose value
-- changed is put back from its own data; a level-up resets it to the type's. Synced code only.
function target_value.refresh()
	for _i, u in ipairs(wesnoth.units.find_on_map {}) do
		if wc2_scenario.is_human_side(u.side) then
			local value = target_value.of(u)
			if u.cost ~= value then
				local cfg, x, y = u.__cfg, u.x, u.y
				cfg.cost = value
				wesnoth.units.create(cfg):to_map(x, y)
			end
		end
	end
end

function target_value.init()
	wesnoth.game_events.add_repeating("turn refresh", function()
		if not wc2_scenario.is_human_side(wesnoth.current.side) then target_value.refresh() end
	end)
end

return target_value
