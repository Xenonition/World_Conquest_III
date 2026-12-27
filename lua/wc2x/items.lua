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
		for _, res in ipairs(wesnoth.scenario.resources) do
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
	for _, a in ipairs(u.attacks) do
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
local function loti_rebuild(u)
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
		for _, n in ipairs(targets) do
			if n == attack then ok = true end
		end
		if not ok then return false, "attack " .. tostring(attack) .. " can't take this item" end
	else
		attack = nil
	end

	local equipped = items.equipped(u)
	local used = {}
	for _, e in ipairs(equipped) do used[e.slot] = true end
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
		loti_rebuild(u)
	end
	return true
end

-------------------------------------------------------------------------------
-- Equip dialog (right-click a unit)
-------------------------------------------------------------------------------

local pick_wml
local function pick(title, ok_label, rows, detail_fn)
	pick_wml = pick_wml or wml.get_child(wml.load "~add-ons/wc2-extras/gui/pick_dialog.cfg", "resolution")
	local chosen
	local result = gui.show_dialog(pick_wml, function(dialog)
		dialog.title.label = title
		dialog.ok.label = ok_label
		local list = dialog.pick_list
		for i, r in ipairs(rows) do
			local row = list:add_item()
			row.item_icon.label = r.icon or "items/chest.png"
			row.item_name.label = r.name
			row.item_sub.label = r.sub or ""
		end
		local function update()
			local i = list.selected_index
			if i and rows[i] then
				dialog.detail_text.label = detail_fn(rows[i])
				dialog.ok.enabled = not rows[i].disabled
			end
		end
		list.on_modified = update
		if #rows > 0 then
			list.selected_index = 1
			update()
		else
			dialog.ok.enabled = false
		end
	end, function(dialog)
		chosen = dialog.pick_list.selected_index
	end)
	-- the "ok" button closes the dialog with retval -1 (GUI2's OK), anything else is cancel
	if result ~= -1 or not chosen or not rows[chosen] or rows[chosen].disabled then return nil end
	return chosen
end

local function item_card(item, reason)
	local lines = { "<b>" .. tostring(item.name) .. "</b>" }
	if item.points then lines[#lines + 1] = string.format(tostring(_ "Value: %s points"), item.points) end
	if item.attune then
		lines[#lines + 1] = item.attune == "melee" and tostring(_ "Weapon: bonuses apply to one melee attack you choose")
			or tostring(_ "Weapon: bonuses apply to one ranged attack you choose")
	end
	if reason then lines[#lines + 1] = "<span color='#ff6060'>" .. tostring(reason) .. "</span>" end
	if item.flavour then lines[#lines + 1] = "<i>" .. tostring(item.flavour) .. "</i>" end
	return table.concat(lines, "\n\n")
end

-- Runs on one client: returns { item=id, attack=name, slot=n } or {} when cancelled.
local function choose(u, side_num)
	local stash = items.stash(side_num)
	local rows = {}
	for _, id in ipairs(stash) do
		local item = items.get(id)
		if item then
			local reason = items.unusable_reason(u, item)
			rows[#rows + 1] = { id = id, item = item, reason = reason, disabled = reason ~= nil,
				icon = item.image, name = reason and ("<span color='gray'>" .. tostring(item.name) .. "</span>") or tostring(item.name),
				sub = item.points and string.format(tostring(_ "%s points"), item.points) or "" }
		end
	end
	local equipped = items.equipped(u)
	local title = string.format(tostring(_ "Equip %s (%d of %d slots used)"), tostring(u.name ~= "" and u.name or wesnoth.unit_types[u.type].name), #equipped, items.slots(u))
	local i = pick(title, _ "Equip", rows, function(r) return item_card(r.item, r.reason) end)
	if not i then return {} end
	local choice = { item = rows[i].id }
	local item = rows[i].item

	local targets = items.attune_targets(u, item)
	if targets then
		if #targets == 1 then
			choice.attack = targets[1]
		else
			local arows = {}
			for _, n in ipairs(targets) do
				for _, a in ipairs(u.attacks) do
					if a.name == n then
						arows[#arows + 1] = { attack = n, icon = a.icon, name = tostring(a.description),
							sub = string.format("%d-%d %s", a.damage, a.number, a.type) }
					end
				end
			end
			local j = pick(_ "Which attack takes the weapon?", _ "Choose", arows, function(r) return r.name end)
			if not j then return {} end
			choice.attack = arows[j].attack
		end
	end

	if #equipped >= items.slots(u) then
		local srows = {}
		for _, e in ipairs(equipped) do
			local it = items.get(e.id)
			srows[#srows + 1] = { slot = e.slot, item = it, icon = it and it.image, name = it and tostring(it.name) or e.id }
		end
		local k = pick(_ "All slots are full. Replace which item? It will be destroyed.", _ "Replace", srows,
			function(r) return r.item and item_card(r.item) or "" end)
		if not k then return {} end
		choice.slot = srows[k].slot
	end
	return choice
end

function items.init()
	wc2_utils.menu_item {
		id = "3_WC3_Equip",
		description = _ "Equip an item",
		image = "items/chest-plain-closed.png~SCALE(25,25)",
		synced = true,
		filter = function(x, y)
			local u = wesnoth.units.get(x, y)
			return u and u.side == wesnoth.current.side and wesnoth.sides[u.side].is_local
				and items.slots(u) > 0 and #items.stash(u.side) > 0
		end,
		handler = function(cx)
			local u = wesnoth.units.get(cx.x1, cx.y1)
			if not u or items.slots(u) == 0 then return end
			local side_num = u.side
			local res = wesnoth.sync.evaluate_single(_ "Equip an item", function()
				return choose(u, side_num)
			end, function() return {} end, side_num)
			if not res.item then return end
			-- re-checked here: this runs on every client
			if not items.take(side_num, res.item) then return end
			local ok, reason = items.equip(u, res.item, res.attack, res.slot)
			if not ok then
				items.give(side_num, res.item)
				wesnoth.log("warning", "wc3 items: equip refused: " .. tostring(reason))
			end
		end,
	}
end

return items
