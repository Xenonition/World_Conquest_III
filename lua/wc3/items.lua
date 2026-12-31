-- WC3 item system (ADR 0002): catalogue, per-player stash, equipping.
--
-- Phase 4 first slice. An equipped item is one [object] on the unit holding the item's
-- [effect]s, plus wc3_item=<id> and wc3_slot=<n>. The engine re-applies it on every rebuild,
-- so it survives level-ups, transforms and save/load (decision 20). Rules:
--   * slots = unit level, at most 4; level 0 has none (decision 3);
--   * equipping into a full unit replaces one item, which is destroyed (decision 4);
--   * a dead unit's items are gone with it (decision 5): nothing to do, they live on the unit;
--   * one stash per player, a side variable (decision 6).

local _ = wesnoth.textdomain 'wesnoth-wc'
local T = wml.tag

local items = {}

items.MAX_SLOTS = 4
local STASH_VAR = "wc3_stash" -- side variable: comma-separated item ids

-------------------------------------------------------------------------------
-- Catalogue
-------------------------------------------------------------------------------

local catalog -- id -> item cfg, built on first use from the wc3_item_data resource

function items.catalog()
	if not catalog then
		catalog = {}
		for _i, res in ipairs(wesnoth.scenario.resources) do
			for list in wml.child_range(res, "wc3_items") do
				for item in wml.child_range(list, "item") do
					catalog[item.id] = item
				end
			end
		end
	end
	return catalog
end

function items.get(id)
	return items.catalog()[id]
end

-- The WC3 item ported from WC2 artifact number `index` (resources/data/artifacts.cfg), or nil
-- (retired and enemy-only artifacts have none).
local by_artifact
function items.by_artifact(index)
	if not by_artifact then
		by_artifact = {}
		for id, item in pairs(items.catalog()) do
			if item.wc2_artifact then by_artifact[tonumber(item.wc2_artifact)] = id end
		end
	end
	return by_artifact[tonumber(index)]
end

-------------------------------------------------------------------------------
-- Stash
-------------------------------------------------------------------------------

function items.stash(side_num)
	local list = {}
	local s = wesnoth.sides[side_num].variables[STASH_VAR] or ""
	for id in s:gmatch("[^,]+") do
		list[#list + 1] = id
	end
	return list
end

local function set_stash(side_num, list)
	wesnoth.sides[side_num].variables[STASH_VAR] = #list > 0 and table.concat(list, ",") or nil
end

-- Synced code only.
function items.give(side_num, id)
	if not items.get(id) then
		wml.error("wc3 items: unknown item id '" .. tostring(id) .. "'")
	end
	local list = items.stash(side_num)
	list[#list + 1] = id
	set_stash(side_num, list)
end

-- Removes one copy of id from the stash; returns true if it was there. Synced code only.
function items.take(side_num, id)
	local list = items.stash(side_num)
	for i, v in ipairs(list) do
		if v == id then
			table.remove(list, i)
			set_stash(side_num, list)
			return true
		end
	end
	return false
end

-------------------------------------------------------------------------------
-- Units
-------------------------------------------------------------------------------

function items.slots(u)
	return math.max(0, math.min(u.level, items.MAX_SLOTS))
end

-- The set of item ids a side has: its stash and what its units wear, recall list included
function items.owned_by(side_num)
	local set = {}
	for _i, id in ipairs(items.stash(side_num)) do set[id] = true end
	for _i, list in ipairs({ wesnoth.units.find_on_map { side = side_num }, wesnoth.units.find_on_recall { side = side_num } }) do
		for _j, u in ipairs(list) do
			for _k, e in ipairs(items.equipped(u)) do set[e.id] = true end
		end
	end
	return set
end

-- { { slot = n, id = item id, attack = the chosen attack of a weapon equipped before 0.25 }, ... }
-- by slot
function items.equipped(u)
	local list = {}
	local mods = wml.get_child(u.__cfg, "modifications") or {}
	for obj in wml.child_range(mods, "object") do
		if obj.wc3_item then
			list[#list + 1] = { slot = obj.wc3_slot, id = obj.wc3_item, attack = obj.wc3_attack }
		end
	end
	table.sort(list, function(a, b) return a.slot < b.slot end)
	return list
end

-- LotI's "magic" attacks (stats.lua PART V): ranged with a magical damage type, or one of
-- these names. They get only `magic` bonuses, never weapon items or other attack bonuses
-- (ADR 0002, decision 15). Effects say so with wc3_target (see expand_target).
items.MAGIC_TYPES = "fire,cold,arcane,lightning,arcane_focus,electric,energy"
items.MAGIC_NAMES = "thorns,gossamer,entangle,ensnare,water spray,waterspray,ink,magic blast,"
	.. "blast wave,sand,water breath,tornado,blade shower,aura wave,windblade,dust,"
	.. "will of shassagoth,ravage,sand storm, sorrow,memory,death,pulse,lightning,icicles,"
	.. "degeneration,degeneration_amla,curse,kenaz_rune,cold blast,ryushino,vine_attack"

function items.is_magic(a)
	return a:matches({ range = "ranged", type = items.MAGIC_TYPES, T["or"] { name = items.MAGIC_NAMES } })
end

-- Turns wc3_target into the engine's attack filter, in place. attune: the item's attune.
-- Since 0.25 a weapon's own effects ("attuned") reach every non-magic attack of its range
-- (melee, ranged, or all for `any`): no attack is chosen, so nothing breaks when a level-up
-- renames an attack or the item that added an attack is gone.
local function expand_target(e, attune)
	local target = e.wc3_target or (e.attuned and "attuned")
	e.wc3_target, e.attuned = nil, nil
	if target == "attuned" then
		target = (attune == "melee" or attune == "ranged") and ("nonmagic_" .. attune) or "nonmagic"
	end
	if target == "magic" then
		e.range, e.type = "ranged", items.MAGIC_TYPES
		table.insert(e, T["or"] { name = items.MAGIC_NAMES })
	elseif target and target:match("^nonmagic") then
		local range = target:match("^nonmagic_(%a+)$")
		e.range = range
		table.insert(e, T["not"] { range = "ranged", type = items.MAGIC_TYPES })
		table.insert(e, T["not"] { name = items.MAGIC_NAMES })
	end
	return e
end

-- Attacks an item can attune to on this unit (names), or nil if it doesn't attune. Magic
-- attacks never take weapon items.
function items.attune_targets(u, item)
	if not item.attune then return nil end
	local names, seen = {}, {}
	for _i, a in ipairs(u.attacks) do
		if (item.attune == "any" or a.range == item.attune) and not items.is_magic(a) and not seen[a.name] then
			seen[a.name] = true -- once each: the item reaches every attack of that name (and range)
			names[#names + 1] = a.name
		end
	end
	return names
end

-- nil if the unit can use the item, else the reason it can't (shown in the equip dialog).
-- What a unit needs to use an item with a [filter], in words
local NEEDS = {
	{ "range = 'melee'", _ "Needs a melee attack." },
	{ "range = 'ranged'", _ "Needs a ranged attack." },
	{ "type = 'blade'", _ "Needs a blade or pierce attack." },
	{ "type = 'fire'", _ "Needs a fire, cold or arcane attack." },
}
function items.requirement(item)
	local filter = wml.get_child(item, "filter")
	if not filter then return nil end
	for _i, n in ipairs(NEEDS) do
		if tostring(filter.formula or ""):find(n[1], 1, true) then return n[2] end
	end
	if wml.get_child(filter, "not") then return _ "The undead can't use it." end -- the only other one: Melange
	return _ "Not every unit can use it."
end

function items.unusable_reason(u, item)
	if items.slots(u) == 0 and items.kind(item) ~= "book" then
		return _ "Level 0 units can't carry items."
	end
	local filter = wml.get_child(item, "filter")
	if filter and not u:matches(filter) then
		return items.requirement(item)
	end
	local targets = items.attune_targets(u, item)
	if targets and #targets == 0 then
		if item.attune == "melee" then
			return _ "Needs a melee attack (not a spell)."
		elseif item.attune == "ranged" then
			return _ "Needs a ranged attack (not a spell)."
		end
		return _ "Needs an attack that isn't a spell."
	end
	return nil
end

local ARMOUR_SORTS = { armour = true, helm = true, boots = true, gauntlets = true, armourword = true }

-- The [object] an item puts on a unit.
local function item_object(item, slot)
	local obj = {
		wc3_item = item.id,
		wc3_slot = slot,
		name = item.name,
		image = item.image,
	}
	for eff in wml.child_range(item, "effect") do
		if items.effect_applies(eff) then table.insert(obj, T.effect(expand_target(wml.clone(eff), item.attune))) end
	end
	if items.makes_loyal(item) then
		table.insert(obj, T.effect { apply_to = "wc2_overlay", add = "misc/loyal-icon.png" })
	end
	-- LotI's item marks on the unit's picture (was its stat builder)
	local mark = item.attune and "misc/sword-overlay.png"
		or (ARMOUR_SORTS[item.loti_sort or ""] and "misc/armour-overlay.png") or "misc/orb-overlay.png"
	table.insert(obj, T.effect { apply_to = "wc2_overlay", add = mark })
	table.insert(obj, T.effect { apply_to = "wc3_tidy_specials" })
	return obj
end

-- An item makes its holder loyal (no upkeep) through a plain [effect] apply_to=loyal (WC2's
-- artifacts carry one since 0.23). The game's "items make units loyal" option off drops it.
local function loyal_allowed() return wml.variables["wc2_config_items_make_loyal"] ~= false end
function items.effect_applies(eff)
	return eff.apply_to ~= "loyal" or loyal_allowed()
end
function items.makes_loyal(item)
	if not loyal_allowed() then return false end
	for eff in wml.child_range(item, "effect") do
		if eff.apply_to == "loyal" then return true end
	end
	return false
end

-- Runs an item's [on_equip] WML with the unit stored in $armed (LotI's convention, e.g. a
-- healing potion setting armed.hitpoints). Returns the unit as it is afterwards.
local function run_on_equip(u, item)
	local oe = wml.get_child(item, "on_equip")
	if not oe then return u end
	local id = u.id
	wml.variables.armed = u.__cfg
	wesnoth.wml_actions.command(oe)
	wesnoth.wml_actions.unstore_unit { variable = "armed", find_vacant = false }
	wml.variables.armed = nil
	return wesnoth.units.get(id) or u
end

-------------------------------------------------------------------------------
-- Set bonuses: [set_bonus] needs=<ids> needed=N inside an item. While the unit also wears
-- N of the needed items, the bonus's [effect]s apply, in one [object] wc3_set_bonus=<item id>.
-------------------------------------------------------------------------------

-- { { item = item, bonus = [set_bonus] cfg }, ... } active on these equipped entries
function items.active_sets(equipped)
	local have = {}
	for _i, e in ipairs(equipped) do have[e.id] = true end
	local list = {}
	for _i, e in ipairs(equipped) do
		local item = items.get(e.id)
		for bonus in wml.child_range(item or {}, "set_bonus") do
			local n = 0
			for id in tostring(bonus.needs or ""):gmatch("[^,]+") do
				if have[id] then n = n + 1 end
			end
			if n >= (tonumber(bonus.needed) or 1) then
				list[#list + 1] = { item = item, bonus = bonus }
			end
		end
	end
	return list
end

-- Re-applies the unit's set bonuses. Synced code only.
function items.refresh_sets(u)
	u:remove_modifications({ glob_on_wc3_set_bonus = "*" }, "object") -- config::matches wildcard
	for _i, s in ipairs(items.active_sets(items.equipped(u))) do
		local obj = { wc3_set_bonus = s.item.id, name = s.item.name }
		for eff in wml.child_range(s.bonus, "effect") do
			table.insert(obj, T.effect(expand_target(wml.clone(eff), s.item.attune)))
		end
		u:add_modification("object", obj)
	end
end

-- After an engine rebuild (removing a modification rebuilds the unit): puts back what a rebuild
-- drops, i.e. LotI's build-up abilities (lua/wc3/unit_rules.lua).
-- 0.25 save repair: weapons equipped before carry a chosen attack (wc3_attack) and reach only
-- the attack of that name. Rebuilds their objects the 0.25 way, in slot order (on-equip
-- effects such as books' advancements are not run again). Returns true if anything changed.
-- 0.28: the same for Jester's Bells worn since before they lost their resistance penalty.
local function is_stale(u, e)
	if e.attack then return true end
	if e.id ~= "jesters_bells" then return false end
	for obj in wml.child_range(wml.get_child(u.__cfg, "modifications") or {}, "object") do
		if obj.wc3_slot == e.slot then
			for eff in wml.child_range(obj, "effect") do
				if eff.apply_to == "resistance" then return true end
			end
		end
	end
	return false
end

function items.repair_worn(u)
	local list, changed = items.equipped(u), false
	for _i, e in ipairs(list) do
		local item = is_stale(u, e) and items.get(e.id)
		if item then
			u:remove_modifications({ wc3_slot = e.slot }, "object")
			u:add_modification("object", item_object(item, e.slot))
			changed = true
		end
	end
	if changed then items.refresh_sets(u) end
	return changed
end

function items.after_rebuild(u)
	local w = rawget(_G, "wc3")
	if w and w.unit_rules and u.x and u.x > 0 then return w.unit_rules.apply(u) end
	return u
end

-- Puts item `id` on unit u. _attack: unused since 0.25 (weapons reach every attack of their
-- range; kept so callers and replays from before still fit). replace_slot: the slot to replace
-- when the unit is full (that item is destroyed). Does not touch the stash. Returns true, or
-- false and a reason. Synced code only.
function items.equip(u, id, _attack, replace_slot)
	local item = items.get(id)
	if not item then return false, "unknown item" end
	local reason = items.unusable_reason(u, item)
	if reason then return false, reason end

	local equipped = items.equipped(u)
	local used = {}
	for _i, e in ipairs(equipped) do used[e.slot] = true end
	local slot
	if replace_slot then
		if not used[replace_slot] then return false, "nothing in slot " .. tostring(replace_slot) end
		u:remove_modifications({ wc3_slot = replace_slot }, "object")
		slot = replace_slot
	else
		for s = 1, items.slots(u) do
			if not used[s] then slot = s break end
		end
		if not slot then return false, "no free slot" end
	end
	u:add_modification("object", item_object(item, slot))
	items.refresh_sets(u)
	u = run_on_equip(u, item)
	items.after_rebuild(u) -- refresh_sets and replacing rebuild the unit
	return true
end

-------------------------------------------------------------------------------
-- Kinds, descriptions
-------------------------------------------------------------------------------

-- "weapon" (attunes to an attack), "book" (used once, no slot) or "gear".
function items.kind(item)
	if item.kind then return item.kind end
	if item.attune then return "weapon" end
	return "gear"
end

function items.kind_label(item)
	local k = items.kind(item)
	if k == "weapon" then
		if item.attune == "melee" then return _ "Weapon (melee)" end
		if item.attune == "ranged" then return _ "Weapon (ranged)" end
		return _ "Weapon (all attacks)"
	elseif k == "book" then
		return _ "Used once, takes no slot"
	end
	return _ "Gear"
end

local DTYPE_NAMES = { blade = _ "blade", pierce = _ "pierce", impact = _ "impact",
	fire = _ "fire", cold = _ "cold", arcane = _ "arcane" }
local DTYPE_ORDER = { "blade", "pierce", "impact", "fire", "cold", "arcane" }
local STATUS_NAMES = { unpoisonable = _ "poison", unslowable = _ "slow", undrainable = _ "drain",
	unplagueable = _ "plague", unpetrifiable = _ "petrify" }
-- Effects that only change looks: not described
local COSMETIC = { new_animation = true, image_mod = true, overlay = true, profile = true, ellipse = true,
	halo = true, wc2_update_aura = true, wc2_overlay = true,
	-- bookkeeping, not an effect a player sees
	wc3_tidy_specials = true, wc3_best_backstab = true }

local function signed(n) return (n >= 0 and "+" or "") .. tostring(n) end
local function pct(v) -- "40%" or 40 -> 40
	return tonumber(tostring(v):match("^(-?[%d.]+)"))
end
local function dname(t) return tostring(DTYPE_NAMES[t] or t) end
-- the type an attack deals: LotI's lightning is in no unit's resistances, so it always does full damage
local function hit_type(t)
	return t == "lightning" and tostring(_ "lightning (no unit resists it)") or dname(t)
end

-- Which attacks an [effect] apply_to=attack (or wc3_merge) changes, in words.
local function target_text(eff, item)
	local t = eff.wc3_target or (eff.attuned and "attuned")
	if t == "attuned" then
		if item.attune == "melee" then return tostring(_ "Non-magic melee attacks") end
		if item.attune == "ranged" then return tostring(_ "Non-magic ranged attacks") end
		return tostring(_ "All non-magic attacks")
	elseif t == "magic" then return tostring(_ "Magic attacks")
	elseif t == "nonmagic" then return tostring(_ "All non-magic attacks")
	elseif t == "nonmagic_melee" then return tostring(_ "Non-magic melee attacks")
	elseif t == "nonmagic_ranged" then return tostring(_ "Non-magic ranged attacks")
	end
	local parts = {}
	if eff.type then parts[#parts + 1] = (eff.type:gsub("[^,]+", dname):gsub(",", "/")) end
	if eff.range == "melee" then parts[#parts + 1] = tostring(_ "melee")
	elseif eff.range == "ranged" then parts[#parts + 1] = tostring(_ "ranged") end
	if eff.name then
		return string.format(tostring(_ "Attack “%s”"), eff.name)
	elseif #parts > 0 then
		return string.format(tostring(_ "All %s attacks"), table.concat(parts, " "))
	end
	return tostring(_ "All attacks")
end

-- Names of the specials/abilities in a [set_specials]/[abilities] block, deduplicated, each with
-- its short stat line when there is one (lua/wc3/ui/short.lua): "regenerates — Heals 8 HP a turn"
local short_lines
local function names_in(block, kind)
	short_lines = short_lines or wesnoth.dofile("./ui/short.lua")
	local out, seen, at_id = {}, {}, {}
	for _i, c in ipairs(block or {}) do
		local cfg = c[2]
		local n = short_lines.name(cfg)
		-- a nameless part of a named ability (LotI's Legacy of Kings: a damage aura with a name
		-- and a resistance aura with the same id, no name): its line joins the named one
		if (n == nil or tostring(n) == "") and kind and cfg.id and at_id[cfg.id] then
			local line = short_lines.of(kind, c[1], cfg)
			-- (once: LotI splits one effect over several tags)
			if line and not out[at_id[cfg.id]]:find(line, 1, true) then out[at_id[cfg.id]] = out[at_id[cfg.id]] .. "; " .. line end
		end
		n = n and tostring(n)
		-- once per name and tag: LotI gives one name to a damage and a resistance aura
		if n and n ~= "" and not seen[n .. "|" .. c[1]] then
			seen[n .. "|" .. c[1]] = true
			local line = kind and short_lines.of(kind, c[1], cfg)
			out[#out + 1] = line and (n .. " — " .. line) or n
			if cfg.id then at_id[cfg.id] = #out end
		end
	end
	return out
end

-- What a list of [effect]s does, one line per change: { { text, good }, ... }. Generated from
-- the effects so the text can't drift from the numbers (ADR 0002, decision 8). Points are
-- never shown: they are a hidden balancing number. An effect this can't put in words gets an
-- "Other effect" line, which the catalogue test treats as a failure.
function items.describe_effects(container, item)
	local lines = {}
	local function specials(eff) -- of a new or extra attack
		local names = names_in(wml.get_child(eff, "specials"), "special")
		return #names > 0 and ": " .. table.concat(names, "; ") or ""
	end
	local function use(eff) return eff.defense_weight == 0 and tostring(_ ", only when attacking") or "" end
	local function add(good, fmt, ...)
		lines[#lines + 1] = { text = string.format(tostring(fmt), ...), good = good }
	end
	for eff in wml.child_range(container, "effect") do
		local a = eff.apply_to
		local before = #lines
		if a == "hitpoints" then
			if eff.increase_total then
				local n = pct(eff.increase_total) or 0
				local unit = tostring(eff.increase_total):find("%%") and "%" or ""
				if eff.times == "per level" then
					add(n >= 0, _ "%s%s max HP per level", signed(n), unit)
				else
					add(n >= 0, _ "%s%s max HP", signed(n), unit)
				end
			end
			if eff.heal_full then add(true, _ "Full heal") end
			if eff.increase then add((pct(eff.increase) or 0) >= 0, _ "%s HP now", signed(pct(eff.increase) or 0)) end
		elseif a == "movement" and eff.increase then
			local n = tonumber(eff.increase) or 0
			add(n >= 0, _ "%s moves", signed(n))
		elseif a == "vision" and eff.increase then
			local n = tonumber(eff.increase) or 0
			add(n >= 0, _ "%s vision", signed(n))
		elseif a == "wc3_dodge" then
			local n = tonumber(eff.value) or 0
			add(n >= 0, _ "Dodge %s%%", signed(n))
		elseif a == "wc3_armour" then
			local n = tonumber(eff.value) or 0
			add(n >= 0, _ "Armour: %s%% blade/pierce, %s%% impact resistance", signed(n), signed(n // 2))
		elseif a == "wc3_resistance" or (a == "resistance" and wml.get_child(eff, "resistance")) then
			local r = wml.get_child(eff, "resistance") or {}
			local sign = a == "resistance" and -1 or 1 -- the engine's own values are damage taken
			local all = not (a == "resistance" and eff.replace == true) and tonumber(r.blade)
			for _i, t in ipairs(DTYPE_ORDER) do
				if tonumber(r[t]) ~= all then all = nil end
			end
			if all then add(all * sign >= 0, _ "%s%% all resistances", signed(all * sign)) end
			for _i, t in ipairs(all and {} or DTYPE_ORDER) do
				local n = tonumber(r[t])
				if n and a == "resistance" and eff.replace == true then
					add(true, _ "%s resistance set to %d%%", dname(t), 100 - n)
				elseif n then
					n = n * sign
					add(n >= 0, _ "%s%% %s resistance", signed(n), dname(t))
				end
			end
		elseif a == "wc2_min_resistance" then
			local r = wml.get_child(eff, "resistance") or {}
			for _i, t in ipairs(DTYPE_ORDER) do
				if tonumber(r[t]) then add(true, _ "%s resistance at least %d%%", dname(t), 100 - tonumber(r[t])) end
			end
		elseif a == "wc2_min_defense" then
			local parts = {}
			for k, v in pairs(wml.get_child(eff, "defense") or {}) do
				if type(k) == "string" then parts[#parts + 1] = string.format("%s %d%%", k, 100 - math.abs(tonumber(v) or 0)) end
			end
			table.sort(parts)
			add(true, _ "Defence at least: %s", table.concat(parts, ", "))
		elseif a == "fearless" then
			add(true, _ "Fearless")
		elseif a == "healthy" then
			add(true, _ "Healthy")
		elseif a == "remove_attacks" then
			add(false, _ "Loses %s", target_text(eff, item):lower())
		elseif a == "loyal" then
			if items.effect_applies(eff) then add(true, _ "Loyal (no upkeep)") end
		elseif a == "wc3_penetrate" then
			add(true, _ "Enemies it attacks: -%d%% %s resistance", tonumber(eff.value) or 0, dname(eff.type))
		elseif a == "wc3_merge" then
			add(true, _ "%s: strikes merge into 1", target_text(eff, item))
		elseif a == "attack" then
			local target = target_text(eff, item)
			if eff.increase_damage then
				local n = pct(eff.increase_damage) or 0
				local unit = tostring(eff.increase_damage):find("%%") and "%" or ""
				add(n >= 0, "%s: %s%s %s", target, signed(n), unit, tostring(_ "damage"))
			end
			if eff.increase_attacks then
				local n = pct(eff.increase_attacks) or 0
				local unit = tostring(eff.increase_attacks):find("%%") and "%" or ""
				add(n >= 0, "%s: %s%s %s", target, signed(n), unit, tostring(_ "strikes"))
			end
			if eff.set_type then add(true, _ "%s: damage type becomes %s", target, hit_type(eff.set_type)) end
			if eff.increase_accuracy then add(true, _ "%s: %s%% accuracy", target, signed(pct(eff.increase_accuracy) or 0)) end
			if eff.increase_parry then add(true, _ "%s: %s%% parry", target, signed(pct(eff.increase_parry) or 0)) end
			if eff.defense_weight == 0 then add(false, _ "%s: never counter-attacks", target) end
			for _i, n in ipairs(names_in(wml.get_child(eff, "set_specials"), "special")) do
				add(true, "%s: %s", target, n)
			end
			-- WC2 artifacts remove a special before adding it again (remove_specials=backstab +
			-- set_specials backstab) so an attack never has it twice: that is not a loss
			if eff.remove_specials then
				local readded, lost = {}, {}
				for _i, s in ipairs(wml.get_child(eff, "set_specials") or {}) do
					if s[2].id then readded[s[2].id] = true end
				end
				for id in tostring(eff.remove_specials):gmatch("[^,%s]+") do
					if not readded[id] then lost[#lost + 1] = id end
				end
				if #lost > 0 then add(false, _ "%s: loses %s", target, table.concat(lost, ", ")) end
			end
			if #lines == before and eff.set_icon then before = -1 end -- only a new icon
		elseif a == "new_ability" then
			for _i, n in ipairs(names_in(wml.get_child(eff, "abilities"), "ability")) do
				add(true, _ "Ability: %s", n)
			end
			if #lines == before then before = -1 end -- hidden helper abilities
		elseif a == "remove_ability" then
			-- WC2 artifacts remove an ability that would clash with the one they add (darkness
			-- for illuminates, heals +4 for cures): a replacement, shown neutral. The removal
			-- tags carry only an id, so the id is the name.
			local adds = false
			for e2 in wml.child_range(container, "effect") do adds = adds or e2.apply_to == "new_ability" end
			local ids = {}
			for _i, c in ipairs(wml.get_child(eff, "abilities") or {}) do
				local n = c[2].name and tostring(c[2].name) or tostring(c[2].id or ""):gsub("_", " ")
				if n ~= "" then ids[#ids + 1] = n end
			end
			local list = table.concat(ids, ", ")
			if adds and list ~= "" then
				add("neutral", _ "Replaces %s, if the unit has it", list)
			elseif list ~= "" then
				add(false, _ "Loses ability: %s", list)
			else
				add(false, _ "Loses an ability")
			end
		elseif a == "new_attack" then
			add(true, "%s%s", string.format(tostring(_ "New attack: %s %d-%d %s (%s%s)"), tostring(eff.description or eff.name or "?"),
				tonumber(eff.damage) or 0, tonumber(eff.number) or 0, hit_type(eff.type), tostring(eff.range or ""), use(eff)), specials(eff))
		elseif a == "bonus_attack" then
			-- a copy of the unit's strongest attack, changed by these percentages (item_effects.lua)
			local parts = {}
			local dmg, num = tonumber(eff.damage) or 0, (tonumber(eff.number) or 0) + (tonumber(eff.attacks) or 0)
			if dmg ~= 0 then parts[#parts + 1] = string.format("%s%% %s", signed(dmg), tostring(_ "damage")) end
			if num ~= 0 then parts[#parts + 1] = string.format("%s%% %s", signed(num), tostring(_ "strikes")) end
			if eff.type then parts[#parts + 1] = hit_type(eff.type) end
			local from = eff.force_original_attack and string.format(tostring(_ "copies “%s”"), eff.force_original_attack)
				or string.format(tostring(_ "copies its best %s attack"), tostring(eff.range or "")):gsub("  ", " ")
			table.insert(parts, 1, from)
			add(true, "%s%s", string.format(tostring(_ "Extra attack: %s (%s)"), tostring(eff.description or eff.name or "?"),
				table.concat(parts, ", ") .. use(eff)), specials(eff))
		elseif a == "improve_bonus_attack" then
			add(true, _ "Extra attack “%s”: %s%% damage", tostring(eff.name or "?"), signed(tonumber(eff.increase_damage) or 0))
		elseif a == "max_attacks" then
			add(true, _ "%s attacks per turn", signed(tonumber(eff.increase or eff.add) or 0))
		elseif a == "alignment" then
			add(true, _ "Alignment becomes %s", tostring(eff.set or eff.alignment or "?"))
		elseif a == "status" then
			for s in tostring(eff.add or ""):gmatch("[^,]+") do
				if STATUS_NAMES[s] then add(true, _ "Immune to %s", tostring(STATUS_NAMES[s])) else add(true, _ "Status: %s", s) end
			end
		elseif a == "movement_costs" then
			local parts = {}
			for k, v in pairs(wml.get_child(eff, "movement_costs") or {}) do
				if type(k) == "string" then parts[#parts + 1] = string.format("%s %s", k, tostring(v)) end
			end
			table.sort(parts)
			add(true, _ "Movement costs: %s", table.concat(parts, ", "))
		elseif a == "defense" then
			local parts, values, count = {}, {}, 0
			for k, v in pairs(wml.get_child(eff, "defense") or {}) do
				if type(k) == "string" then
					local n = tonumber(v) or 0
					local shown = eff.replace and string.format("%d%%", 100 - math.abs(n)) or string.format("%s%%", signed(-n))
					parts[#parts + 1] = k .. " " .. shown
					values[shown] = true
					count = count + 1
				end
			end
			table.sort(parts)
			local only = next(values)
			if count >= 10 and only and next(values, only) == nil then
				add(true, _ "Defence %s on all terrain", only) -- the same on every terrain
			else
				add(true, _ "Terrain defence: %s", table.concat(parts, ", "))
			end
		elseif a == "new_advancement" then
			add(true, _ "Teaches: %s", tostring(eff.description or eff.id or "?"))
		elseif a == "max_experience" then
			local n = pct(eff.increase) or 0
			add(n <= 0, _ "%s%% experience to level up", signed(n))
		elseif a == "zoc" then
			add(true, eff.value and _ "Gains zone of control" or _ "Loses zone of control")
		elseif COSMETIC[a] then
			before = -1
		end
		if #lines == before then
			add(true, _ "Other effect: %s", tostring(a))
		end
	end
	return lines
end

local function plain(text) return (tostring(text or ""):gsub("<[^>]*>", ""):gsub("&[a-z]+;", "")) end

-- An upgrade after the last level (AMLA) in numbers: its effects as item cards word them ("+2%
-- blade resistance"), leaving out LotI's bonus on every step (+3 max HP and a full heal, +20% XP
-- to the next); LotI's own description if the card can't word it
function items.step_line(a)
	local container = {}
	for eff in wml.child_range(a, "effect") do
		local default = eff.apply_to == "max_experience" or (eff.apply_to == "hitpoints" and eff.heal_full)
		if not default then container[#container + 1] = T.effect(eff) end
	end
	local parts, by_value, by_change = {}, {}, {}
	for _i, l in ipairs(items.describe_effects(container, {})) do
		local text = plain(l.text):gsub("_loti%f[%W]", "")
		if text:find("^Other effect") then return plain(a.description) end
		-- "Replaces X, if the unit has it": a step upgrading its own ability; not news here
		if l.good ~= "neutral" then
			-- one line per resistance value: "+5% pierce/impact resistance"
			local v, dtype = text:match("^([+-]%d+%%) (%a+) resistance$")
			-- one line per change to attacks of several types: "All fire/cold ranged attacks: cone"
			local atype, change = text:match("^All (%a+) (%a+ attacks: .*)$")
			local at = atype and by_change[change]
			if v and by_value[v] then
				local p = parts[by_value[v]]
				parts[by_value[v]] = p:gsub(" resistance$", "/" .. dtype .. " resistance")
			elseif at then
				parts[at.i] = parts[at.i]:gsub("^All " .. at.types, "All " .. at.types .. "/" .. atype)
				at.types = at.types .. "/" .. atype
			else
				parts[#parts + 1] = text
				if v then by_value[v] = #parts end
				if atype then by_change[change] = { i = #parts, types = atype } end
			end
		end
	end
	if #parts == 0 then return plain(a.description) end
	return table.concat(parts, "; ")
end

local function needs(a)
	local list = {}
	for n in tostring(a.require_amla or ""):gmatch("[^,]+") do list[#list + 1] = n:match("^%s*(.-)%s*$") end
	return list
end

-- LotI's books unlock steps every unit type with LotI's AMLAs carries, the same on all: they are
-- read from one of these
local BOOK_STEP_TYPES = { "AdvancingDuke LotI", "AdvancingElvish Sylph LotI" }
local book_advs

-- The upgrades a book unlocks: { { text, times, after = { step numbers }, instead = step number }, ... }
function items.book_steps(item)
	local first
	for eff in wml.child_range(item, "effect") do
		if eff.apply_to == "new_advancement" and not wml.get_child(eff, "advancement") then first = first or eff.id end
	end
	if not first then return {} end
	if not book_advs then
		book_advs = {}
		for _i, id in ipairs(BOOK_STEP_TYPES) do
			local ut = wesnoth.unit_types[id]
			if ut and #book_advs == 0 then
				for a in wml.child_range(ut.__cfg, "advancement") do book_advs[#book_advs + 1] = a end
			end
		end
	end
	local steps, number_of = {}, { [first] = 0 }
	for _i, a in ipairs(book_advs) do -- in the file a step always comes after those it needs
		local after, ours = {}, false
		for _j, n in ipairs(needs(a)) do
			if number_of[n] then
				ours = true
				if number_of[n] > 0 then after[#after + 1] = number_of[n] end
			end
		end
		if ours then
			steps[#steps + 1] = { text = items.step_line(a), times = tonumber(a.max_times) or 1, after = after,
				-- two steps with one id: the engine counts them as one, so only one can be taken
				instead = number_of[a.id] }
			number_of[a.id] = number_of[a.id] or #steps
		end
	end
	return steps
end

-- Those steps as card lines
local function book_lines(item, ui)
	local steps = items.book_steps(item)
	if #steps == 0 then return {} end
	local out = { "", ui.color(ui.GOLD, _ "After the unit's last level, adds these to its upgrades:") }
	for i, s in ipairs(steps) do
		local notes = {}
		if s.times > 1 then notes[#notes + 1] = string.format(tostring(_ "up to %d times"), s.times) end
		local last = 0
		for _j, n in ipairs(s.after) do last = math.max(last, n) end
		if last > 0 then notes[#notes + 1] = string.format(tostring(_ "after %d"), last) end
		if s.instead then notes[#notes + 1] = string.format(tostring(_ "instead of %d"), s.instead) end
		out[#out + 1] = ui.color(ui.GOLD, i .. ".") .. " " .. s.text
			.. (#notes > 0 and "  " .. ui.small(ui.color(ui.MUTED, "(" .. table.concat(notes, "; ") .. ")")) or "")
	end
	return out
end

function items.describe(item)
	local lines = items.describe_effects(item, item)
	-- the one thing LotI's potion scripts do that no [effect] says
	local heals = false
	for eff in wml.child_range(item, "effect") do heals = heals or eff.heal_full end
	for set in wml.child_range(wml.get_child(item, "on_equip") or {}, "set_variable") do
		if #lines > 0 and not heals and set.name == "armed.hitpoints" then lines[#lines + 1] = { text = tostring(_ "Full heal"), good = true } end
	end
	-- an [on_equip] script can't be put in words: the port keeps LotI's own text for it
	if #lines == 0 and item.on_equip_text then lines[1] = { text = tostring(item.on_equip_text), good = true } end
	return lines
end

-- Set bonus lines: { { with = "Name, Name", lines = describe lines }, ... }
function items.describe_sets(item)
	local out = {}
	for bonus in wml.child_range(item, "set_bonus") do
		local names, ids = {}, {}
		for id in tostring(bonus.needs or ""):gmatch("[^,]+") do
			ids[#ids + 1] = id
			local other = items.get(id)
			names[#names + 1] = other and tostring(other.name) or id
		end
		out[#out + 1] = { with = table.concat(names, ", "), ids = ids, lines = items.describe_effects(bonus, item) }
	end
	return out
end

-- The item card shown in every dialog: name, kind, effect lines, set bonuses, why it can't be
-- used, flavour. body_only leaves the name and kind out (the items dialog shows them by the picture).
-- owned: set of item ids the player has; set bonuses they complete are marked (the shop).
local card_ui -- loaded once: card() runs for every item when the Wocopedia is built
function items.card(item, reason, body_only, owned)
	card_ui = card_ui or wesnoth.dofile("./ui/common.lua")
	local ui = card_ui
	local out = body_only and {} or { ui.bold(item.name), ui.color(ui.GOLD, items.kind_label(item)), "" }
	for _i, l in ipairs(items.describe(item)) do
		if l.good == "neutral" then out[#out + 1] = ui.color(ui.MUTED, l.text)
		else out[#out + 1] = l.good and l.text or ui.color(ui.RED, l.text) end
	end
	for _i, l in ipairs(book_lines(item, ui)) do out[#out + 1] = l end
	for _i, s in ipairs(items.describe_sets(item)) do
		local have = owned ~= nil
		for _j, id in ipairs(s.ids) do have = have and owned[id] end
		local color = have and ui.GREEN or ui.BLUE
		out[#out + 1] = ui.color(color, string.format(tostring(have and _ "Set bonus, worn with %s (yours):"
			or _ "Set bonus, worn with %s:"), s.with))
		for _j, l in ipairs(s.lines) do
			out[#out + 1] = ui.color(color, "  " .. l.text)
		end
	end
	local needs_text = not reason and items.requirement(item)
	if needs_text then out[#out + 1] = "\n" .. ui.color(ui.MUTED, needs_text) end
	if reason then out[#out + 1] = "\n" .. ui.color(ui.RED, ui.bold(reason)) end
	if item.flavour then out[#out + 1] = "\n" .. ui.color(ui.MUTED, "<i>" .. tostring(item.flavour) .. "</i>") end
	return table.concat(out, "\n")
end

-------------------------------------------------------------------------------
-- Using a book, sending items
-------------------------------------------------------------------------------

-- Applies a book's effects for good, without a slot. Synced code only.
function items.use(u, id)
	local item = items.get(id)
	if not item or items.kind(item) ~= "book" then return false, "not usable" end
	local reason = items.unusable_reason(u, item)
	if reason then return false, reason end
	local obj = { wc3_book = item.id, name = item.name, image = item.image }
	for eff in wml.child_range(item, "effect") do
		if items.effect_applies(eff) then table.insert(obj, T.effect(expand_target(wml.clone(eff), nil))) end
	end
	-- as for gear: the loyal mark, and no attack lists a special twice
	if items.makes_loyal(item) then
		table.insert(obj, T.effect { apply_to = "wc2_overlay", add = "misc/loyal-icon.png" })
	end
	table.insert(obj, T.effect { apply_to = "wc3_tidy_specials" })
	u:add_modification("object", obj)
	-- LotI books unlock advancement trees: new_advancement id=X records advancement X as taken,
	-- which the tree's require_amla needs (was LotI's stat builder)
	for eff in wml.child_range(item, "effect") do
		if eff.apply_to == "new_advancement" and eff.id and not wml.get_child(eff, "advancement") then
			u:add_modification("advancement", { id = eff.id })
		end
	end
	run_on_equip(u, item)
	return true
end

-- Moves one copy of id from one stash to another. Synced code only.
function items.send(from_side, to_side, id)
	if from_side == to_side or not items.take(from_side, id) then return false end
	items.give(to_side, id)
	return true
end

-------------------------------------------------------------------------------
-- Counter-attack choice ("retaliation")
-------------------------------------------------------------------------------
-- An attack the player doesn't want to counter-attack with gets defense_weight=0, through one
-- [object] wc3_retaliation=yes, so the engine keeps it across rebuilds. LotI's own version
-- (unit variable disabled_defences, re-applied by its stat builder) is folded into it the first
-- time the player changes the setting here.

-- Names of attacks the player turned off (ours and LotI's), as a set.
function items.retaliation_off(u)
	local off = {}
	local mods = wml.get_child(u.__cfg, "modifications") or {}
	for obj in wml.child_range(mods, "object") do
		if obj.wc3_retaliation then
			for eff in wml.child_range(obj, "effect") do off[eff.name] = true end
		end
	end
	-- LotI stores one [disabled_defences] name= per attack in the unit's [variables]
	for d in wml.child_range(wml.get_child(u.__cfg, "variables") or {}, "disabled_defences") do
		if d.name then off[d.name] = true end
	end
	return off
end

-- Sets which attacks may counter-attack. on: set of attack names allowed. Synced code only.
function items.set_retaliation(u, on)
	local off_now = items.retaliation_off(u)
	local effects, changed = {}, false
	for _i, a in ipairs(u.attacks) do
		local want_off = not on[a.name] and (off_now[a.name] or a.defense_weight > 0)
		if want_off ~= (off_now[a.name] or false) then changed = true end
		if want_off then
			effects[#effects + 1] = T.effect { apply_to = "attack", name = a.name, defense_weight = 0 }
		end
	end
	if not changed then return false end
	u.variables.disabled_defences = nil
	u:remove_modifications({ wc3_retaliation = "yes" }, "object")
	if #effects > 0 then
		local obj = { wc3_retaliation = "yes", name = _ "Counter-attack choice" }
		for _i, e in ipairs(effects) do table.insert(obj, e) end
		u:add_modification("object", obj)
	end
	items.after_rebuild(u)
	return true
end

-------------------------------------------------------------------------------
-- Right-click menu
-------------------------------------------------------------------------------

function items.init()
	local unit_items = wesnoth.dofile("./ui/unit_items.lua")
	unit_items.register(items)
	wesnoth.dofile("./ui/blacksmith.lua").register(items, wc3.config, wc3.upgrades,
		function(item) return wc3.item_drops.price(item) end)
end

return items
