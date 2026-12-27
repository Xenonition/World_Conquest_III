-- Custom [effect] types for the WC3 item system (ADR 0002, decision 20).
--
-- The engine calls wesnoth.effects.<apply_to>(unit, cfg) every time it applies a unit's
-- modifications: when they are added, and on every rebuild (level-up, transform,
-- remove_modifications). So these effects are never lost the way LotI's stat-builder stats
-- are. Each handler only reads the unit and its own cfg: no randomness, no side effects
-- beyond the changes it hands the engine. The changes go through add_modification(..., false),
-- which applies them without storing them, so the next rebuild recomputes them.
--
-- Loaded at file scope by campaign_main.lua (and the test scenario), before any unit is built.

local T = wml.tag

-- Terrain keys of [defense] -> a terrain code of that class, for chance_to_be_hit
local terrain_codes = { fungus = "Tt", cave = "Ut", sand = "Dt", reef = "Wrt", hills = "Ht",
	swamp_water = "St", shallow_water = "Wst", castle = "Ct", mountains = "Mt",
	deep_water = "Wdt", flat = "Gt", forest = "Ft", frozen = "At", village = "Vt",
	unwalkable = "Qt" }

local function apply_unsaved(u, effect)
	wesnoth.units.add_modification(u, "object", { T.effect(effect) }, false)
end

-- apply_to=wc3_dodge value=X: multiply the chance to be hit on every terrain by (100-X)%.
-- Never pushes a terrain below 20% (LotI's floor, stats.lua PART V). Multiplying commutes,
-- so the result doesn't depend on the order of the unit's modifications.
function wesnoth.effects.wc3_dodge(u, cfg)
	local x = tonumber(cfg.value) or 0
	if x == 0 then return end
	local defense = {}
	for key, code in pairs(terrain_codes) do
		local hit = wesnoth.units.chance_to_be_hit(u, code)
		local new = math.floor(hit * (100 - x) / 100 + 0.5)
		if hit >= 20 and new < 20 then new = 20 end
		if hit < 20 then new = hit end
		defense[key] = new
	end
	apply_unsaved(u, { apply_to = "defense", replace = true, T.defense(defense) })
end

-- LotI's resistance caps: physical 80%, fire and cold 90%, arcane 70% (stats.lua PART V).
local resistance_cap = { blade = 80, pierce = 80, impact = 80, fire = 90, cold = 90, arcane = 70 }

-- apply_to=wc3_resistance [resistance] blade=X ...: +X% resistance (positive = better, the
-- way players read it), stopping at the cap. A resistance already above the cap is left
-- alone, never lowered. Negative values always apply.
function wesnoth.effects.wc3_resistance(u, cfg)
	local wanted = wml.get_child(cfg, "resistance")
	if not wanted then return end
	local current = wml.get_child(u.__cfg, "resistance") -- damage taken, in %
	local change = {}
	for dtype, v in pairs(wanted) do
		local x = type(dtype) == "string" and tonumber(v)
		if x and x ~= 0 then
			local resist = 100 - (current[dtype] or 100)
			local delta = x
			if x > 0 then
				local cap = resistance_cap[dtype] or 80
				delta = math.max(0, math.min(x, cap - resist))
			end
			if delta ~= 0 then
				change[dtype] = -delta
			end
		end
	end
	if next(change) then
		apply_unsaved(u, { apply_to = "resistance", replace = false, T.resistance(change) })
	end
end

-- Names of every bonus attack this unit's modifications define, so one bonus attack never
-- copies another.
local function bonus_attack_names(u)
	local names = {}
	local mods = wml.get_child(u.__cfg, "modifications") or {}
	for _, mod in ipairs(mods) do
		for eff in wml.child_range(mod[2], "effect") do
			if eff.apply_to == "bonus_attack" and eff.name then
				names[eff.name] = true
			end
		end
	end
	return names
end

-- The attack animation to reuse for a bonus attack copied from `source` (LotI clone_anim):
-- one filtered on the attack's name wins, else one on its range, else an unfiltered one.
local function find_attack_anim(u, source)
	local by_name, by_range, any
	local function scan(container)
		for anim in wml.child_range(container, "attack_anim") do
			local f = wml.get_child(anim, "filter_attack")
			if f and f.name == source.name then
				by_name = by_name or anim
			elseif f and f.range == source.range then
				by_range = anim
			elseif not f then
				any = anim
			end
		end
	end
	local ut = wesnoth.unit_types[u.type]
	if not ut then return nil end
	local tcfg = ut.__cfg
	scan(tcfg)
	if u.gender == "female" then
		local female = wml.get_child(tcfg, "female")
		if female then scan(female) end
	end
	for variation in wml.child_range(tcfg, "variation") do
		if variation.variation_name == u.variation then scan(variation) end
	end
	return by_name or by_range or any
end

-- apply_to=bonus_attack (LotI): adds a copy of the unit's strongest attack (damage x
-- strikes) under a new name, with damage/strikes changed by damage=/attacks=/number= (in %),
-- and extra [specials]. Options: range=, force_original_attack=, force_original_type=, type=,
-- icon=, description=, merge=, attack_weight=, defense_weight=, clone_anim=.
-- Replaces stats.lua PART VI, which did this inside the stat builder.
function wesnoth.effects.bonus_attack(u, cfg)
	if not cfg.name then return end
	for _, a in ipairs(u.attacks) do
		if a.name == cfg.name then return end -- already there (never two of one bonus attack)
	end
	local skip = bonus_attack_names(u)
	local best, best_value
	for _, a in ipairs(u.attacks) do
		local ok = not skip[a.name]
			and (cfg.force_original_attack == nil or cfg.force_original_attack == a.name)
			and (not cfg.range or cfg.range == a.range)
			and (not cfg.force_original_type or cfg.force_original_type == a.type)
		if ok then
			local value = a.damage * a.number
			if cfg.force_original_type and cfg.force_original_type == a.type then
				value = value * 1000000
			end
			if not best_value or value > best_value then
				best, best_value = a, value
			end
		end
	end
	local atk
	if best then
		atk = best.__cfg
	elseif cfg.range == "melee" or not cfg.range then
		-- LotI's fallback for a unit with no matching attack
		local _ = wesnoth.textdomain "wesnoth-units"
		atk = { name = "fangs", description = _ "fangs", icon = "attacks/fangs-animal.png",
			type = "blade", range = "melee", damage = 5, number = 4 }
	else
		return
	end
	local source_name, source_range = atk.name, atk.range

	local damage_pct = 100 + (tonumber(cfg.damage) or 0)
	local strikes_pct = 100 + (tonumber(cfg.number) or 0) + (tonumber(cfg.attacks) or 0)
	atk.damage = math.floor(atk.damage * damage_pct / 100 + 0.5)
	atk.number = math.floor(atk.number * strikes_pct / 100 + 0.5)
	if cfg.merge then
		atk.damage = atk.damage * atk.number
		atk.number = 1
	elseif atk.number < 1 then
		atk.number = 1
	end
	atk.name = cfg.name
	atk.type = cfg.type or atk.type
	atk.icon = cfg.icon or atk.icon
	atk.description = cfg.description or atk.description
	atk.attack_weight = cfg.attack_weight or atk.attack_weight
	atk.defense_weight = cfg.defense_weight or atk.defense_weight

	local extra = wml.get_child(cfg, "specials")
	if extra then
		local specials = wml.get_child(atk, "specials")
		if not specials then
			specials = {}
			table.insert(atk, T.specials(specials))
		end
		for _, s in ipairs(extra) do
			table.insert(specials, s)
		end
	end
	atk.apply_to = "new_attack"
	apply_unsaved(u, atk)

	if cfg.clone_anim then
		local anim = find_attack_anim(u, { name = source_name, range = source_range })
		if anim then
			anim = wml.clone(anim)
			local f = wml.get_child(anim, "filter_attack")
			if f then
				f.name = cfg.name
				f.range = nil
			else
				table.insert(anim, T.filter_attack { name = cfg.name })
			end
			apply_unsaved(u, { apply_to = "new_animation", T.attack_anim(anim) })
		end
	end
end

-- apply_to=improve_bonus_attack name=X increase_damage=D increase_attacks=N (LotI, in %):
-- improves the bonus attack named X. Applied after it, since the improving advancement
-- requires the bonus attack's. LotI added the percentages to the bonus attack's own; here
-- they multiply (+30% then +20% is +56%, not +50%).
function wesnoth.effects.improve_bonus_attack(u, cfg)
	if not cfg.name then return end
	local effect = { apply_to = "attack", name = cfg.name }
	if cfg.increase_damage then effect.increase_damage = tostring(cfg.increase_damage) .. "%" end
	if cfg.increase_attacks then effect.increase_attacks = tostring(cfg.increase_attacks) .. "%" end
	apply_unsaved(u, effect)
end

-------------------------------------------------------------------------------
-- Effects the ported LotI items use (tools/item_port.py)
-------------------------------------------------------------------------------

-- apply_to=wc3_armour value=X (LotI `defence`): blade and pierce damage taken x (100-X)%,
-- impact x (100-X/2)% ("hammers always beat armour"). Stops at 80% resistance and never
-- lowers one that is already above it, like LotI's caps (stats.lua PART V).
function wesnoth.effects.wc3_armour(u, cfg)
	local x = tonumber(cfg.value) or 0
	if x == 0 then return end
	local current = wml.get_child(u.__cfg, "resistance") -- damage taken, in %
	local set = {}
	for dtype, factor in pairs({ blade = x, pierce = x, impact = x / 2 }) do
		local taken = current[dtype] or 100
		local new = math.floor(taken * (100 - factor) / 100 + 0.5)
		if new < 20 then new = math.min(taken, 20) end
		set[dtype] = new
	end
	apply_unsaved(u, { apply_to = "resistance", replace = true, T.resistance(set) })
end

-- apply_to=wc3_merge plus an attack filter (LotI `merge`): the matching attacks' strikes
-- become one strike of their total damage.
function wesnoth.effects.wc3_merge(u, cfg)
	local filter = wml.clone(cfg)
	filter.apply_to = nil
	for _, a in ipairs(u.attacks) do
		if a.number > 1 and a:matches(filter) then
			apply_unsaved(u, { apply_to = "attack", name = a.name, range = a.range, set_damage = a.damage * a.number, set_attacks = 1 })
		end
	end
end

local _ = wesnoth.textdomain 'wesnoth-wc'
local PENETRATOR = "wc3_penetrator" -- dummy special on every attack of a unit that penetrates
local DTYPE_NAME = { blade = _ "blade", pierce = _ "pierce", impact = _ "impact", fire = _ "fire",
	cold = _ "cold", arcane = _ "arcane" }

-- apply_to=wc3_penetrate type=T value=X (LotI `T_penetrate`): enemies this unit attacks get
-- -X% T resistance (all such effects on the unit add up; at most 80). One ability per type,
-- added by the first of the unit's effects of that type.
function wesnoth.effects.wc3_penetrate(u, cfg)
	local dtype = cfg.type
	if not DTYPE_NAME[dtype] then return end
	local id = "wc3_penetrate_" .. dtype
	local abilities = wml.get_child(u.__cfg, "abilities") or {}
	for _i, ab in ipairs(abilities) do
		if ab[2].id == id then return end -- an earlier effect added the total
	end
	local total = 0
	for _i, mod in ipairs(wml.get_child(u.__cfg, "modifications") or {}) do
		for eff in wml.child_range(mod[2], "effect") do
			if eff.apply_to == "wc3_penetrate" and eff.type == dtype then total = total + (tonumber(eff.value) or 0) end
		end
	end
	if total <= 0 then return end
	apply_unsaved(u, { apply_to = "new_ability", T.abilities { T.resistance {
		id = id, sub = total, max_value = 80, apply_to = dtype,
		affect_self = false, affect_allies = false, affect_enemies = true,
		name = string.format(tostring(_ "%s penetration %d%%"), tostring(DTYPE_NAME[dtype]), total),
		description = string.format(tostring(_ "Enemies this unit attacks get %d%% less %s resistance (it can't go below -80%%)."), total, tostring(DTYPE_NAME[dtype])),
		T.affect_adjacent { adjacent = "n,ne,se,s,sw,nw" },
		T.filter_second_weapon { special_id = PENETRATOR },
	} } })
	local has = false
	for _i, a in ipairs(u.attacks) do
		if a:matches({ special_id = PENETRATOR }) then has = true end
	end
	if not has then
		apply_unsaved(u, { apply_to = "attack", T.set_specials { mode = "append", T.dummy { id = PENETRATOR } } })
	end
end

-- LotI's devastating blow ([dummy] id=devastating_blow devastating_blow=X on an attack): on each
-- hit, X% chance that the target loses 20% of its current HP; it can't kill. LotI's era had the
-- special but no code for it. Synced (attack events), so mathx.random is safe.
local function devastate(hitter_x, hitter_y, target_x, target_y, weapon_cfg)
	if not weapon_cfg then return end
	local specials = wml.get_child(weapon_cfg, "specials")
	if not specials then return end
	local target = wesnoth.units.get(target_x, target_y)
	if not target or target.hitpoints <= 1 then return end
	for _i, s in ipairs(specials) do
		local chance = s[1] == "dummy" and s[2].id == "devastating_blow" and tonumber(s[2].devastating_blow)
		if chance and mathx.random(100) <= chance then
			local loss = math.floor(target.hitpoints * 0.2)
			if loss > 0 then
				target.hitpoints = math.max(1, target.hitpoints - loss)
				wesnoth.interface.float_label(target_x, target_y, "<span color='#ff8f80'>" .. tostring(_ "devastating blow") .. "</span>")
			end
		end
	end
end

local on_event = wesnoth.require("on_event")
on_event("attacker_hits", function(ctx)
	devastate(ctx.x1, ctx.y1, ctx.x2, ctx.y2, wml.get_child(ctx, "weapon"))
end)
on_event("defender_hits", function(ctx)
	devastate(ctx.x2, ctx.y2, ctx.x1, ctx.y1, wml.get_child(ctx, "second_weapon"))
end)

-- apply_to=wc3_tidy_specials: no attack lists a weapon special twice. Added to every item's
-- object and to every shrine/gacha buff that adds a special (lua/wc3/config.lua), so it runs
-- after them (the engine applies a unit's advancements, then traits, then objects, each in the
-- order taken). Two rules:
--   - specials with the same id: only the strongest is kept. The engine already uses only the
--     best value per id (1.18 units/abilities.cpp, unit_abilities::effect), so this changes
--     what the attack shows, not the numbers;
--   - LotI's backstab variants have different ids (backstab, greater backstab...), which the
--     engine would multiply together: only the strongest is kept, as LotI's stat builder did
--     (stats.lua PART VII). A charge-style backstab (apply_to other than "both") counts 3/4.
-- Saves from 0.21.0 name it wc3_best_backstab: that name runs the same rule.
local function special_strength(s)
	local cfg = s[2]
	local q = tonumber(cfg.multiply) or tonumber(cfg.value) or tonumber(cfg.add) or 0
	if s[1] == "damage" and cfg.id and cfg.id:find("backstab", 1, true) and cfg.apply_to ~= "both" then q = q * 0.75 end
	return q
end

function wesnoth.effects.wc3_tidy_specials(u)
	for _i, a in ipairs(u.attacks) do
		local groups, order = {}, {}
		for _j, s in ipairs(a.specials) do
			local cfg = s[2]
			if cfg.id and cfg.id ~= "" then
				local key = cfg.id
				if s[1] == "damage" and cfg.multiply and cfg.id:find("backstab", 1, true) then key = "\0backstab" end
				if not groups[key] then groups[key] = {}; order[#order + 1] = key end
				table.insert(groups[key], s)
			end
		end
		local remove, keep = {}, {}
		for _j, key in ipairs(order) do
			local g = groups[key]
			if #g > 1 then
				local best = g[1]
				for _k = 2, #g do
					if special_strength(g[_k]) > special_strength(best) then best = g[_k] end
				end
				local ids = {}
				for _k, s in ipairs(g) do
					if not ids[s[2].id] then ids[s[2].id] = true; remove[#remove + 1] = s[2].id end
				end
				keep[#keep + 1] = T[best[1]](best[2])
			end
		end
		if #remove > 0 then
			apply_unsaved(u, { apply_to = "attack", name = a.name, remove_specials = table.concat(remove, ","),
				T.set_specials { mode = "append", table.unpack(keep) } })
		end
	end
end
wesnoth.effects.wc3_best_backstab = wesnoth.effects.wc3_tidy_specials
