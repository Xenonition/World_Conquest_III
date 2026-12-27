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

-- { { slot = n, id = item id, attack = attuned attack name or nil }, ... } by slot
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

-- Attacks an item can attune to on this unit (names), or nil if it doesn't attune.
function items.attune_targets(u, item)
	if not item.attune then return nil end
	local names = {}
	for _i, a in ipairs(u.attacks) do
		if a.range == item.attune then
			names[#names + 1] = a.name
		end
	end
	return names
end

-- nil if the unit can use the item, else the reason it can't (shown in the equip dialog).
function items.unusable_reason(u, item)
	if items.slots(u) == 0 then
		return _ "Level 0 units can't carry items."
	end
	local targets = items.attune_targets(u, item)
	if targets and #targets == 0 then
		if item.attune == "melee" then
			return _ "Needs a melee attack."
		end
		return _ "Needs a ranged attack."
	end
	return nil
end

-- The [object] an item puts on a unit.
local function item_object(item, slot, attack)
	local obj = {
		wc3_item = item.id,
		wc3_slot = slot,
		wc3_attack = attack,
		name = item.name,
		image = item.image,
	}
	for eff in wml.child_range(item, "effect") do
		local e = wml.clone(eff)
		if e.attuned then
			e.attuned = nil
			e.name = attack
		end
		table.insert(obj, T.effect(e))
	end
	return obj
end

-- While LotI's stat builder still exists, any native rebuild drops the stats it computes
-- for LotI items; run it again. Goes away with the builder.
function items.loti_rebuild(u)
	if wesnoth.wml_actions.update_stats and u.x and u.x > 0 then
		wesnoth.wml_actions.update_stats { id = u.id }
	end
end

-- Puts item `id` on unit u. attack: the attack name for an attuning item. replace_slot: the
-- slot to replace when the unit is full (that item is destroyed). Does not touch the stash.
-- Returns true, or false and a reason. Synced code only.
function items.equip(u, id, attack, replace_slot)
	local item = items.get(id)
	if not item then return false, "unknown item" end
	local reason = items.unusable_reason(u, item)
	if reason then return false, reason end
	local targets = items.attune_targets(u, item)
	if targets then
		local ok = false
		for _i, n in ipairs(targets) do
			if n == attack then ok = true end
		end
		if not ok then return false, "attack " .. tostring(attack) .. " can't take this item" end
	else
		attack = nil
	end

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
	u:add_modification("object", item_object(item, slot, attack))
	if replace_slot then
		items.loti_rebuild(u)
	end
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
		return item.attune == "melee" and _ "Weapon (melee)" or _ "Weapon (ranged)"
	elseif k == "book" then
		return _ "Book: used once, takes no slot"
	end
	return _ "Gear"
end

local DTYPE_NAMES = { blade = _ "blade", pierce = _ "pierce", impact = _ "impact",
	fire = _ "fire", cold = _ "cold", arcane = _ "arcane" }
local DTYPE_ORDER = { "blade", "pierce", "impact", "fire", "cold", "arcane" }

local function signed(n) return (n >= 0 and "+" or "") .. tostring(n) end
local function pct(v) -- "40%" or 40 -> 40
	return tonumber(tostring(v):match("^(-?[%d.]+)"))
end

-- What an item does, one line per effect: { { text = string, good = bool }, ... }. Generated
-- from the [effect]s so the text can't drift from the numbers (ADR 0002, decision 8). Points
-- are never shown: they are a hidden balancing number.
function items.describe(item)
	local lines = {}
	local function add(good, fmt, ...)
		lines[#lines + 1] = { text = string.format(tostring(fmt), ...), good = good }
	end
	local range = item.attune == "melee" and tostring(_ "melee") or tostring(_ "ranged")
	for eff in wml.child_range(item, "effect") do
		local a = eff.apply_to
		if a == "hitpoints" and eff.increase_total then
			local n = tonumber(eff.increase_total) or 0
			add(n >= 0, _ "%s max HP", signed(n))
		elseif a == "movement" and eff.increase then
			local n = tonumber(eff.increase) or 0
			add(n >= 0, _ "%s moves", signed(n))
		elseif a == "wc3_dodge" then
			local n = tonumber(eff.value) or 0
			add(n >= 0, _ "Dodge %d%%: enemies hit %d%% less often", n, n)
		elseif a == "wc3_resistance" then
			local r = wml.get_child(eff, "resistance") or {}
			for _i, t in ipairs(DTYPE_ORDER) do
				local n = tonumber(r[t])
				if n then add(n >= 0, _ "%s%% %s resistance", signed(n), DTYPE_NAMES[t]) end
			end
		elseif a == "attack" then
			local target = eff.attuned and string.format(tostring(_ "Chosen %s attack"), range)
				or (eff.range and string.format(tostring(_ "All %s attacks"), eff.range)) or tostring(_ "All attacks")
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
			local sp = wml.get_child(eff, "set_specials")
			if sp then
				for _i, c in ipairs(sp) do
					if c[2].name then add(true, "%s: %s", target, tostring(c[2].name)) end
				end
			end
		elseif a == "new_ability" then
			local ab = wml.get_child(eff, "abilities") or {}
			for _i, c in ipairs(ab) do
				if c[2].name then add(true, _ "Ability: %s", tostring(c[2].name)) end
			end
		elseif a == "bonus_attack" then
			add(true, _ "Extra attack: %s", tostring(eff.description or eff.name or "?"))
		end
	end
	return lines
end

-- The item card shown in every dialog: name, kind, effect lines, why it can't be used, flavour.
function items.card(item, reason)
	local ui = wesnoth.dofile("./ui/common.lua")
	local out = { ui.bold(item.name), ui.color(ui.GOLD, items.kind_label(item)), "" }
	for _i, l in ipairs(items.describe(item)) do
		out[#out + 1] = l.good and l.text or ui.color(ui.RED, l.text)
	end
	if item.set_bonus then out[#out + 1] = ui.color(ui.BLUE, item.set_bonus) end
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
	local obj = { wc3_book = item.id, name = item.name, image = item.image }
	for eff in wml.child_range(item, "effect") do table.insert(obj, T.effect(wml.clone(eff))) end
	u:add_modification("object", obj)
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
	items.loti_rebuild(u)
	return true
end

-------------------------------------------------------------------------------
-- Right-click menu
-------------------------------------------------------------------------------

function items.init()
	local unit_items = wesnoth.dofile("./ui/unit_items.lua")
	unit_items.register(items)
	wesnoth.dofile("./ui/blacksmith.lua").register(items, wc2x.config, wc2x.upgrades)
end

return items
