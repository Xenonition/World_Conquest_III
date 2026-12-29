-- Unit items dialog (0.21 UI revamp): right-click one of your units, "Items...".
--
-- The unit and its slots run across the top, the player's stash is on the left, and next to it
-- the selected equipped item and the selected stash item side by side. Until the player clicks a
-- slot, the equipped card follows the stash selection to the most similar equipped item. The
-- button under the stash item equips it (when every slot is full: in place of the item in the
-- selected slot, which it names) or uses it. Each button ends the dialog with one action; the
-- menu handler applies it in synced code and opens the dialog again, so what the player sees is
-- always the real state. The counter-attack ticks travel with every result and are applied each
-- round.
--
-- Results are flat tables (CLAUDE.md, multiplayer rules):
--   { action = "close"|"equip"|"use"|"send", item = id, attack = name, slot = n, to = side,
--     retal = "name1,name2" (attacks allowed to counter-attack) }

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

local M = {}
local items -- set by register

local BLANK = "misc/blank-hex.png"
local FILTERS = { "all", "weapon", "gear", "book" }

local function unit_name(u)
	local n = tostring(u.name)
	return n ~= "" and n or tostring(wesnoth.unit_types[u.type].name)
end

local function attack_line(a)
	local s = string.format("%s  %d-%d %s", tostring(a.description), a.damage, a.number, a.type)
	return s .. "  " .. ui.color(ui.MUTED, a.range)
end

-- Other human sides an item can be sent to.
local function send_targets(side_num)
	local list = {}
	for _i, s in ipairs(wesnoth.sides) do
		if s.side ~= side_num and wc2_scenario.is_human_side(s.side) then list[#list + 1] = s end
	end
	return list
end

-- Shows the dialog once on the local client and returns one action table.
function M.choose(u, side_num)
	local res = { action = "close" }
	local ctx = {}
	local equipped = items.equipped(u)
	local stash = items.stash(side_num)
	local nslots = items.slots(u)
	local off = items.retaliation_off(u)
	local retal_rows = {}

	local shown = {} -- stash rows after the filter
	local function selected_row(dialog)
		local i = dialog.stash_list.selected_index
		return i and shown[i]
	end

	local by_slot = {}
	for _i, e in ipairs(equipped) do by_slot[e.slot] = e end
	local slot_clicked = false

	-- What the button under the stash item does: { action (nil: button off), label, note, slot it replaces }
	local function plan(dialog)
		local r = selected_row(dialog)
		if not r then return { label = _ "Equip", note = "" } end
		local book = items.kind(r.item) == "book"
		if r.reason then return { label = book and _ "Use on this unit" or _ "Equip", note = "" } end
		if book then
			return { action = "use", label = _ "Use on this unit", note = _ "Used up at once. Your equipped items stay." }
		end
		if #equipped < nslots then return { action = "equip", label = _ "Equip", note = _ "Goes into a free slot." } end
		local e = by_slot[dialog.slot_list.selected_index]
		if not e then return { label = _ "Replace", note = _ "All slots are full. Click the item to replace." } end
		local old = items.get(e.id)
		local name = tostring(old and old.name or e.id)
		return { action = "equip", slot = e.slot, label = string.format(tostring(_ "Replace %s"), name),
			note = string.format(tostring(_ "%s will be destroyed."), name) }
	end

	local function show_card(dialog, prefix, item, reason)
		dialog[prefix .. "_icon"].label = item.image or "items/chest.png"
		dialog[prefix .. "_name"].label = ui.bold(item.name) .. "\n" .. ui.small(ui.color(ui.MUTED, items.kind_label(item)))
		dialog[prefix .. "_card"].label = items.card(item, reason, true)
	end

	local function show_empty(dialog, prefix, text)
		dialog[prefix .. "_icon"].label = BLANK
		dialog[prefix .. "_name"].label = ""
		dialog[prefix .. "_card"].label = ui.color(ui.MUTED, text)
	end

	-- the equipped card and the button, which both depend on the selected slot
	local function refresh_slot(dialog)
		local s = dialog.slot_list.selected_index or 1
		local it = by_slot[s] and items.get(by_slot[s].id)
		if it then
			show_card(dialog, "equipped", it)
		else
			show_empty(dialog, "equipped", s > nslots
				and string.format(tostring(_ "Locked: opens at level %d"), s) or _ "Empty slot")
		end
		local todo = plan(dialog)
		dialog.action_btn.label = todo.label
		dialog.action_btn.enabled = todo.action ~= nil
		dialog.action_note.label = ui.color(ui.MUTED, todo.note)
		-- GUI2 widgets can't be read back from Lua; tests look here
		ctx.equipped, ctx.action, ctx.action_label = it and it.id, todo.action, tostring(todo.label)
	end

	-- the slot whose item is most like `item`: the same kind and attacks, else the same kind,
	-- else the first item, else slot 1
	local function similar_slot(item)
		local best, best_score = 1, 0
		for s = 1, nslots do
			local it = by_slot[s] and items.get(by_slot[s].id)
			if it then
				local score = tostring(items.kind_label(it)) == tostring(items.kind_label(item)) and 3
					or items.kind(it) == items.kind(item) and 2 or 1
				if score > best_score then best, best_score = s, score end
			end
		end
		return best
	end

	local function refresh_card(dialog)
		local r = selected_row(dialog)
		if r then
			if not slot_clicked then dialog.slot_list.selected_index = similar_slot(r.item) end
			show_card(dialog, "item", r.item, r.reason)
		else
			show_empty(dialog, "item", #stash == 0
				and _ "Your stash is empty. Items you buy, find or are sent arrive here."
				or _ "Nothing of this kind in your stash.")
		end
		dialog.send_btn.enabled = r ~= nil and #send_targets(side_num) > 0
		refresh_slot(dialog)
	end

	local function fill_stash(dialog)
		local f = FILTERS[dialog.filter.selected_index or 1]
		shown = {}
		for _i, id in ipairs(stash) do
			local item = items.get(id)
			if item and (f == "all" or items.kind(item) == f) then
				local reason = items.unusable_reason(u, item)
				shown[#shown + 1] = { id = id, item = item, reason = reason and tostring(reason) or nil }
			end
		end
		ui.fill_list(dialog.stash_list, shown, function(row, r)
			row.stash_icon.label = r.item.image or "items/chest.png"
			local name = r.reason and ui.color("gray", r.item.name) or ui.bold(r.item.name)
			row.stash_text.label = name .. "\n" .. ui.small(ui.color(ui.MUTED, items.kind_label(r.item)))
				.. (r.reason and ("  " .. ui.small(ui.color(ui.RED, r.reason))) or "")
		end)
		if #shown > 0 then dialog.stash_list.selected_index = 1 end
		refresh_card(dialog)
	end

	local function retal_string()
		local on = {}
		for _i, r in ipairs(retal_rows) do
			if r.on then on[#on + 1] = r.name end
		end
		return table.concat(on, ",")
	end

	local function preshow(dialog)
		dialog.unit_image.label = u.__cfg.image or wesnoth.unit_types[u.type].image
		dialog.unit_info.label = string.format("%s\n%s\n%s", ui.color(ui.GOLD, ui.bold(unit_name(u))),
			ui.small(tostring(wesnoth.unit_types[u.type].name)), ui.small(ui.color(ui.MUTED,
				string.format(tostring(_ "Level %d, %d/%d HP"), u.level, u.hitpoints, u.max_hitpoints))))

		local slot_rows = {}
		for s = 1, items.MAX_SLOTS do
			local e = by_slot[s]
			local it = e and items.get(e.id)
			if s > nslots then
				slot_rows[s] = { icon = "", text = ui.small(ui.color("gray",
					string.format(tostring(_ "Slot %d opens at level %d"), s, s))) }
			elseif it then
				slot_rows[s] = { icon = (it.image or "items/chest.png") .. "~SCALE_SHARP(54,54)", text = ui.bold(it.name) .. "\n"
					.. ui.small(ui.color(ui.MUTED, items.kind_label(it))) }
			else
				slot_rows[s] = { icon = "", text = ui.color(ui.MUTED, _ "Empty slot") }
			end
		end
		ui.fill_list(dialog.slot_list, slot_rows, function(row, r)
			row.slot_icon.label = r.icon
			row.slot_text.label = r.text
		end)

		dialog.attacks_header.label = ui.color(ui.GOLD, ui.bold(_ "Counter-attack with"))
		for _i, a in ipairs(u.attacks) do
			local by_design = a.defense_weight <= 0 and not off[a.name]
			retal_rows[#retal_rows + 1] = { name = a.name, on = not off[a.name] and not by_design, fixed = by_design,
				text = attack_line(a) .. (by_design and ("  " .. ui.color(ui.MUTED, _ "(never counter-attacks)")) or "") }
		end
		ui.fill_list(dialog.attack_list, retal_rows, function(row, r)
			row.retal_toggle.selected = r.on
			row.retal_toggle.enabled = not r.fixed
			row.attack_text.label = r.text
			row.retal_toggle.on_modified = function() r.on = row.retal_toggle.selected end
		end)

		dialog.stash_header.label = ui.color(ui.GOLD, ui.bold(string.format(tostring(_ "Your stash (%d)"), #stash)))
		dialog.equipped_header.label = ui.color(ui.GOLD, ui.bold(_ "Equipped now"))
		dialog.item_header.label = ui.color(ui.GOLD, ui.bold(_ "Selected in your stash"))
		dialog.slot_list.on_modified = function() slot_clicked = true; refresh_slot(dialog) end
		dialog.filter.on_modified = function() fill_stash(dialog) end
		dialog.stash_list.on_modified = function() refresh_card(dialog) end
		fill_stash(dialog)

		ctx.dialog, ctx.retal_rows = dialog, retal_rows
		ctx.shown = function() return shown end
		ctx.select = function(i) dialog.stash_list.selected_index = i; refresh_card(dialog) end
		ctx.select_slot = function(s) dialog.slot_list.selected_index = s; slot_clicked = true; refresh_slot(dialog) end
		ctx.refresh = function() fill_stash(dialog) end
	end

	local picked, todo
	local function postshow(dialog)
		local r = selected_row(dialog)
		picked = r and r.id
		todo = plan(dialog)
	end

	local retval = ui.show("unit_items", ui.layout("unit_items_dialog.cfg"), preshow, postshow, ctx)
	if retval == 1 and todo.action then res.action = todo.action
	elseif retval == 3 and picked then res.action = "send" end
	res.item = res.action ~= "close" and picked or nil
	res.slot = res.action == "equip" and todo.slot or nil
	res.retal = retal_string()
	ctx.result = res

	-- Which player to send it to, still on this client
	local item = res.item and items.get(res.item)
	if res.action == "send" and item then
		local rows = {}
		for _i, s in ipairs(send_targets(side_num)) do
			local leader = wesnoth.units.find_on_map({ side = s.side, canrecruit = true })[1]
			local name = tostring(s.side_name or "") -- the player's name
			if name == "" then name = string.format(tostring(_ "Player %d"), s.side) end
			rows[#rows + 1] = { to = s.side, name = name, icon = leader and leader.__cfg.image or "units/unknown-unit.png",
				sub = leader and string.format(tostring(_ "Leader: %s, level %d"), tostring(leader.__cfg.language_name), leader.level) or "" }
		end
		local k = ui.pick(string.format(tostring(_ "Send %s to which player?"), tostring(item.name)), _ "Send", rows)
		if not k then return { action = "again", retal = res.retal } end
		res.to = rows[k].to
	end
	return res
end

-- Applies one result; runs on every client. Returns true to show the dialog again.
function M.apply(u, side_num, res)
	if res.retal then
		local on = {}
		for n in tostring(res.retal):gmatch("[^,]+") do on[n] = true end
		items.set_retaliation(u, on)
	end
	local id = res.item
	if res.action == "equip" and id then
		if items.take(side_num, id) then
			local ok, reason = items.equip(u, id, res.attack, res.slot)
			if not ok then
				items.give(side_num, id)
				wesnoth.log("warning", "wc3 items: equip refused: " .. tostring(reason))
			end
		end
	elseif res.action == "use" and id then
		if items.take(side_num, id) then
			local ok = items.use(u, id)
			if not ok then items.give(side_num, id) end
		end
	elseif res.action == "send" and id and res.to then
		local to = tonumber(res.to)
		if to and wc2_scenario.is_human_side(to) then
			if items.send(side_num, to, id) then
				local it = items.get(id)
				wesnoth.interface.add_chat_message(string.format(tostring(_ "Side %d sent %s to side %d."),
					side_num, tostring(it and it.name or id), to))
			end
		end
	end
	return res.action ~= "close"
end

function M.bind(items_mod)
	items = items_mod
	return M
end

function M.register(items_mod)
	M.bind(items_mod)
	wc2_utils.menu_item {
		id = "3_WC3_Items",
		description = _ "Items...",
		image = "items/chest-plain-closed.png~SCALE(25,25)",
		synced = true,
		filter = function(x, y)
			local u = wesnoth.units.get(x, y)
			return u and u.side == wesnoth.current.side and wesnoth.sides[u.side].is_local
		end,
		handler = function(cx)
			local u = wesnoth.units.get(cx.x1, cx.y1)
			if not u then return end
			local side_num = u.side
			-- one synced choice per round; the dialog reopens until the player closes it
			for _round = 1, 50 do -- not `_`: that is gettext, used below
				local res = wesnoth.sync.evaluate_single(_ "Items", function()
					return M.choose(u, side_num)
				end, function() return { action = "close" } end, side_num)
				if not M.apply(u, side_num, res) then break end
				u = wesnoth.units.get(cx.x1, cx.y1)
				if not u then break end
			end
		end,
	}
end

return M
