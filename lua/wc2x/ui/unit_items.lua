-- Unit items dialog (0.21 UI revamp): right-click one of your units, "Items...".
--
-- Shows that unit's slots and attacks and the player's stash. Each button ends the dialog with
-- one action (equip, use, send); the menu handler applies it in synced code and opens the
-- dialog again, so what the player sees is always the real state. The counter-attack ticks
-- travel with every result and are applied each round.
--
-- Results are flat tables (CLAUDE.md, multiplayer rules):
--   { action = "close"|"equip"|"use"|"send", item = id, attack = name, slot = n, to = side,
--     retal = "name1,name2" (attacks allowed to counter-attack) }

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

local M = {}
local items -- set by register

local FILTERS = { "all", "weapon", "gear", "book" }

local function unit_name(u)
	local n = tostring(u.name)
	return n ~= "" and n or tostring(wesnoth.unit_types[u.type].name)
end

-- The item card: name, kind, generated effect lines, why it can't be used, flavour.
function M.card(item, reason)
	local out = { ui.bold(item.name), ui.color(ui.GOLD, items.kind_label(item)), "" }
	for _i, l in ipairs(items.describe(item)) do
		out[#out + 1] = l.good and l.text or ui.color(ui.RED, l.text)
	end
	if item.set_bonus then out[#out + 1] = ui.color(ui.BLUE, item.set_bonus) end
	if reason then out[#out + 1] = "\n" .. ui.color(ui.RED, ui.bold(reason)) end
	if item.flavour then out[#out + 1] = "\n" .. ui.color(ui.MUTED, "<i>" .. tostring(item.flavour) .. "</i>") end
	return table.concat(out, "\n")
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

	local function refresh_card(dialog)
		local r = selected_row(dialog)
		if not r then
			dialog.item_card.label = ui.color(ui.MUTED, _ "Your stash is empty. Items you buy, find or are sent arrive here.")
			dialog.equip_btn.enabled, dialog.use_btn.enabled, dialog.send_btn.enabled = false, false, false
			ctx.buttons = { equip = false, use = false, send = false }
			return
		end
		dialog.item_card.label = M.card(r.item, r.reason)
		local kind = items.kind(r.item)
		dialog.equip_btn.enabled = kind ~= "book" and not r.reason
		local equip_label = (#equipped >= nslots and nslots > 0) and _ "Equip (replace)..." or _ "Equip"
		dialog.equip_btn.label = equip_label
		dialog.use_btn.enabled = kind == "book"
		dialog.send_btn.enabled = #send_targets(side_num) > 0
		-- GUI2 widgets can't be read back from Lua; tests look here
		ctx.buttons = { equip = kind ~= "book" and not r.reason, use = kind == "book",
			send = #send_targets(side_num) > 0, equip_label = tostring(equip_label) }
	end

	local function fill_stash(dialog)
		local f = FILTERS[dialog.filter.selected_index or 1]
		shown = {}
		for _i, id in ipairs(stash) do
			local item = items.get(id)
			if item and (f == "all" or items.kind(item) == f) then
				local reason = items.kind(item) ~= "book" and items.unusable_reason(u, item) or nil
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

	local ACTIONS = { [1] = "equip", [2] = "use", [3] = "send" } -- the buttons' return_value

	local function preshow(dialog)
		dialog.title.label = string.format(tostring(_ "Items: %s"), unit_name(u))
		dialog.unit_image.label = u.__cfg.image or wesnoth.unit_types[u.type].image
		dialog.unit_info.label = string.format("%s\n%s", ui.bold(unit_name(u)),
			ui.color(ui.MUTED, string.format(tostring(_ "%s, level %d, %d/%d HP"),
				tostring(wesnoth.unit_types[u.type].name), u.level, u.hitpoints, u.max_hitpoints)))
		dialog.slots_header.label = ui.color(ui.GOLD, ui.bold(string.format(tostring(
			_ "Slots: %d of %d used. Slots = level, up to 4. Replacing an item destroys it."), #equipped, nslots)))

		local slot_rows = {}
		local by_slot = {}
		for _i, e in ipairs(equipped) do by_slot[e.slot] = e end
		for s = 1, items.MAX_SLOTS do
			local e = by_slot[s]
			local it = e and items.get(e.id)
			if s > nslots then
				slot_rows[s] = { icon = "misc/blank-hex.png", text = ui.color("gray",
					string.format(tostring(_ "Locked: opens at level %d"), s)) }
			elseif it then
				slot_rows[s] = { icon = it.image or "items/chest.png", text = ui.bold(it.name) .. "\n"
					.. ui.small(ui.color(ui.MUTED, e.attack and string.format(tostring(_ "On: %s"), e.attack) or items.kind_label(it))) }
			else
				slot_rows[s] = { icon = "misc/blank-hex.png", text = ui.color(ui.MUTED, _ "Empty slot") }
			end
		end
		ui.fill_list(dialog.slot_list, slot_rows, function(row, r)
			row.slot_icon.label = r.icon
			row.slot_text.label = r.text
		end)

		dialog.attacks_header.label = ui.color(ui.GOLD, ui.bold(_ "Attacks: tick the ones this unit counter-attacks with"))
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
		dialog.filter.on_modified = function() fill_stash(dialog) end
		dialog.stash_list.on_modified = function() refresh_card(dialog) end
		dialog.status.label = ""
		fill_stash(dialog)

		ctx.dialog, ctx.retal_rows = dialog, retal_rows
		ctx.shown = function() return shown end
		ctx.refresh = function() fill_stash(dialog) end
	end

	local picked
	local function postshow(dialog)
		local r = selected_row(dialog)
		picked = r and r.id
	end

	local retval = ui.show("unit_items", ui.layout("unit_items_dialog.cfg"), preshow, postshow, ctx)
	res.action = ACTIONS[retval] or "close"
	res.item = res.action ~= "close" and picked or nil
	res.retal = retal_string()
	ctx.result = res

	-- Follow-up questions, still on this client
	local item = res.item and items.get(res.item)
	if res.action == "equip" and item then
		local targets = items.attune_targets(u, item)
		if targets then
			if #targets == 1 then
				res.attack = targets[1]
			else
				local rows = {}
				for _i, n in ipairs(targets) do
					for _j, a in ipairs(u.attacks) do
						if a.name == n then rows[#rows + 1] = { attack = n, icon = a.icon, name = tostring(a.description), sub = attack_line(a) } end
					end
				end
				local j = ui.pick(string.format(tostring(_ "Which attack takes %s?"), tostring(item.name)), _ "Choose", rows,
					function(r) return r.sub end)
				if not j then return { action = "again", retal = res.retal } end
				res.attack = rows[j].attack
			end
		end
		if #equipped >= nslots then
			local rows = {}
			for _i, e in ipairs(equipped) do
				local it = items.get(e.id)
				rows[#rows + 1] = { slot = e.slot, item = it, icon = it and it.image, name = it and tostring(it.name) or e.id }
			end
			local k = ui.pick(_ "All slots are full. Replace which item? It will be destroyed.", _ "Replace", rows,
				function(r) return r.item and M.card(r.item) or "" end)
			if not k then return { action = "again", retal = res.retal } end
			res.slot = rows[k].slot
		end
	elseif res.action == "send" and item then
		local rows = {}
		for _i, s in ipairs(send_targets(side_num)) do
			rows[#rows + 1] = { to = s.side, icon = "items/chest-plain-closed.png",
				name = string.format(tostring(_ "Side %d"), s.side), sub = tostring(s.name or "") }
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
			for _ = 1, 50 do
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
