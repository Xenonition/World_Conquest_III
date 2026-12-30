-- The jobs LotI's stat builder (loti/lua/stats.lua, deleted in 0.21) did that WC3 keeps
-- (ADR 0002, decision 20: the engine is the only thing that builds units).
--
-- * [update_stats] (LotI's WML tag, still used where LotI edits a stored unit's WML and puts it
--   back, e.g. after an after-max-level advancement) now rebuilds the unit with the engine:
--   transform to its own type, which re-applies every modification, keeping HP, moves and
--   attacks left. It no longer computes any stat itself.
-- * Every unit placed gets, once:
--     - resistance caps: physical 80%, fire and cold 90%, arcane 70% (the builder clamped every
--       unit's resistances), as hidden resistance abilities with max_value, which the engine
--       applies after everything else whatever the order of modifications;
--     - a legacy (LotI's random one-of-twelve, for races that can have one), the same pick the
--       builder made: a hash of the unit and the game's base_seed, so every client agrees;
--     - "awareness" once it took "awareness_dummy" (legacy advancements need both).
-- * Elvish Assassins (LotI) get their execution attack object (was a "pre stats update" hook in
--   loti/units/Elvish_Assassin.cfg).
-- * LotI's build-up abilities (wrath, resolve, ...) are set straight into a unit's abilities,
--   which any engine rebuild drops; their intensities are mirrored in unit variables
--   (loti/lua/main.lua) and restored after a rebuild.

local T = wml.tag
local on_event = wesnoth.require("on_event")

local rules = {}

rules.LEGACIES = { "fire_dragon_legacy", "ice_dragon_legacy", "dark_dragon_legacy", "undead_legacy",
	"legacy_of_kings", "legacy_of_titans", "legacy_of_sorrow", "legacy_of_light", "legacy_of_phoenix",
	"legacy_of_exile", "legacy_of_the_freezing_north", "legacy_of_the_free" }
local NO_LEGACY_RACES = { undead = true, mechanical = true, elemental = true }
rules.NO_LEGACY_RACES = NO_LEGACY_RACES

local function advancements(u)
	local set = {}
	for adv in wml.child_range(wml.get_child(u.__cfg, "modifications") or {}, "advancement") do
		if adv.id then set[adv.id] = true end
	end
	return set
end

-- LotI's seed (stats.lua get_random_seed_from_unit): deterministic, so no synced random needed
local function legacy_seed(u)
	local seed = u.x
	seed = (seed << 3) ~ u.y
	if u.type and #u.type > 0 then seed = (seed << 3) ~ string.byte(u.type) end
	if u.race and #u.race > 0 then seed = (seed << 3) ~ string.byte(u.race) end
	if u.id and #u.id > 0 then seed = (seed << 3) ~ string.byte(u.id, #u.id) end
	return (tonumber(wml.variables["base_seed"]) or 0) ~ seed
end

function rules.ensure_caps(u)
	if u:matches({ ability = "wc3_cap_physical" }) then return false end
	u:add_modification("object", { wc3_caps = true, T.effect { apply_to = "new_ability", T.abilities {
		T.resistance { id = "wc3_cap_physical", add = 0, max_value = 80, apply_to = "blade,pierce,impact", affect_self = true },
		T.resistance { id = "wc3_cap_elemental", add = 0, max_value = 90, apply_to = "fire,cold", affect_self = true },
		T.resistance { id = "wc3_cap_arcane", add = 0, max_value = 70, apply_to = "arcane", affect_self = true },
	} } })
	return true
end

function rules.ensure_legacy(u)
	if NO_LEGACY_RACES[u.race] then return false end
	for id in pairs(advancements(u)) do
		if id:find("legacy", 1, true) then return false end
	end
	local pick = rules.LEGACIES[legacy_seed(u) % #rules.LEGACIES + 1]
	u:add_modification("advancement", { id = pick })
	return true
end

function rules.ensure_awareness(u)
	local have = advancements(u)
	if have.awareness_dummy and not have.awareness then
		u:add_modification("advancement", { id = "awareness" })
		return true
	end
	return false
end

local _ = wesnoth.textdomain "wesnoth-loti-era"
function rules.ensure_execution(u)
	if u.type ~= "Elvish Assassin LotI" then return false end
	for obj in wml.child_range(wml.get_child(u.__cfg, "modifications") or {}, "object") do
		if obj.id == "execution" then return false end
	end
	u:add_modification("object", { id = "execution",
		T.effect { apply_to = "remove_attacks", name = "execution" },
		T.effect { apply_to = "bonus_attack", name = "execution_bonus_attack", description = _ "execution",
			icon = "attacks/bow-elven-magic.png", range = "ranged", defense_weight = 0, damage = -40,
			merge = true, force_original_attack = "longbow" },
	})
	return true
end

-- All the per-unit rules; returns the unit (fresh proxy) and whether anything changed.
function rules.apply(u)
	local id = u.id
	local changed = rules.ensure_caps(u)
	changed = rules.ensure_legacy(u) or changed
	changed = rules.ensure_awareness(u) or changed
	changed = rules.ensure_execution(u) or changed
	if (rawget(_G, "wc3") or {}).doctrines then
		changed = wc3.doctrines.apply_to_unit(wesnoth.units.get(id) or u) or changed
		u = wesnoth.units.get(id) or u
	end
	-- LotI's hidden "Advancing<type>" types (its AMLA respec, loti/utils/amla.cfg) are never a
	-- real advancement
	local adv, kept = u.advances_to, {}
	for _i, t in ipairs(adv) do if not t:find("^Advancing") then kept[#kept + 1] = t end end
	if #kept ~= #adv then u.advances_to = kept changed = true end
	u = wesnoth.units.get(id) or u
	if rawget(_G, "loti") and loti.restore_buildup then changed = loti.restore_buildup(u) or changed end
	return wesnoth.units.get(id) or u, changed
end

-- An engine rebuild that keeps the unit's current state. Synced code only.
function rules.rebuild(u)
	local id, hp, moves, attacks = u.id, u.hitpoints, u.moves, u.attacks_left
	if u.variation and u.variation ~= "" then u:transform(u.type, u.variation) else u:transform(u.type) end
	u = wesnoth.units.get(id) or u
	u.hitpoints = math.min(hp, u.max_hitpoints)
	u.moves = moves
	u.attacks_left = attacks
	return rules.apply(u)
end

function rules.init()
	function wesnoth.wml_actions.update_stats(cfg)
		for _i, u in ipairs(wesnoth.units.find_on_map(cfg)) do rules.rebuild(u) end
	end
	-- LotI's own Lua still calls this on dead paths (its old item system); keep them harmless
	function wesnoth.update_stats(cfg) return cfg end

	on_event("unit placed", function(ec)
		local u = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
		local changed = u and select(2, rules.apply(u))
		-- every event handler blocks undo unless it says otherwise (1.18 game_events/pump.cpp);
		-- a unit that needed nothing (e.g. a recall) keeps its recruit/recall undoable
		if not changed then wesnoth.experimental.game_events.set_undoable(true) end
	end)
	-- units made without a "unit placed" event (LotI's old turn-refresh workaround named plague)
	on_event("turn refresh", function()
		for _i, u in ipairs(wesnoth.units.find_on_map { side = wesnoth.current.side,
			T["not"] { ability = "wc3_cap_physical" } }) do
			rules.apply(u)
		end
	end)
	on_event("post advance", function(ec)
		local u = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
		if u then rules.apply(u) end
	end)
end

return rules
