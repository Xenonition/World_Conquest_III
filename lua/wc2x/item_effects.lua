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
