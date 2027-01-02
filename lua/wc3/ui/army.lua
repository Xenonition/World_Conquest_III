-- "Your army" (gui/army_dialog.cfg): your stash and all your units, recall list included, with what they wear and
-- their free slots. With an item, who can use it comes first. To look only: opened by the button in Invest, the
-- Shop and the Trading Post (ui.show_with_wocopedia). Local.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local explain = wesnoth.dofile("./explain.lua")

local army = {}

-- What a unit can do with the item: 1 use it now, 2 only in place of something it wears, 3 nothing; and in words
local function fit(u, item, free)
	local items = wc3.items
	local reason = items.unusable_reason(u, item)
	if reason then return 3, ui.color(ui.MUTED, reason) end
	if items.kind(item) == "book" then return 1, ui.color(ui.GREEN, _ "Can use it") end
	if free > 0 then return 1, ui.color(ui.GREEN, _ "Can use it") end
	return 2, ui.color(ui.GOLD, _ "Can use it, slots full")
end

-- One row per unit: { unit, name, worn = { items }, free, slots, rank, note }
function army.rows(side_num, item)
	local items, rows = wc3.items, {}
	for _i, list in ipairs { wesnoth.units.find_on_map { side = side_num }, wesnoth.units.find_on_recall { side = side_num } } do
		for _j, u in ipairs(list) do
			if not u.variables.wc3_is_caravan then
				local worn = {}
				for _k, e in ipairs(items.equipped(u)) do worn[#worn + 1] = items.get(e.id) end
				local type_name = tostring(wesnoth.unit_types[u.type].name)
				local name = tostring(u.name or "")
				local r = { unit = u, type_name = type_name, name = name ~= "" and name or type_name, worn = worn,
					slots = items.slots(u), rank = 0 }
				r.free = math.max(0, r.slots - #worn)
				if item then r.rank, r.note = fit(u, item, r.free) end
				rows[#rows + 1] = r
			end
		end
	end
	table.sort(rows, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		if a.unit.canrecruit ~= b.unit.canrecruit then return a.unit.canrecruit end
		if a.unit.level ~= b.unit.level then return a.unit.level > b.unit.level end
		return a.unit.id < b.unit.id
	end)
	return rows
end

-- without the flavour text: a stash can hold many
local function item_text(item)
	local plain = {}
	for k, v in pairs(item) do if k ~= "flavour" then plain[k] = v end end
	return ui.bold(item.name) .. "  " .. ui.small(ui.color(ui.MUTED, wc3.items.kind_label(item))) .. "\n"
		.. wc3.items.card(plain, nil, true)
end

local function stash_text(stash, coming)
	local out = {}
	if #coming > 0 then
		out[#out + 1] = ui.color(ui.GREEN, ui.bold(_ "Arrives when you close the window you came from"))
		for _i, item in ipairs(coming) do out[#out + 1] = item_text(item) end
		out[#out + 1] = ui.color(ui.GOLD, ui.bold(_ "Already in your stash"))
	end
	for _i, item in ipairs(stash) do out[#out + 1] = item_text(item) end
	if #stash == 0 then out[#out + 1] = ui.color(ui.MUTED, _ "Your stash is empty.") end
	return table.concat(out, "\n\n")
end

local function unit_text(r)
	local out = { ui.color(ui.GOLD, ui.bold(string.format(tostring(_ "Items: %d of %d slots used"), #r.worn, r.slots))) }
	for _i, item in ipairs(r.worn) do out[#out + 1] = item_text(item) end
	out[#out + 1] = explain.unit(r.unit, true)
	return table.concat(out, "\n\n")
end

-- item: what the player is looking at, or nil; coming: ids of items chosen but not in the stash yet
function army.show(side_num, item, coming)
	local items = wc3.items
	local function lookup(ids)
		local list = {}
		for _i, id in ipairs(ids) do list[#list + 1] = items.get(id) end
		return list
	end
	local stash, new = lookup(items.stash(side_num)), lookup(coming or {})
	local rows = army.rows(side_num, item)
	local can = 0
	for _i, r in ipairs(rows) do if r.rank == 1 or r.rank == 2 then can = can + 1 end end
	table.insert(rows, 1, { stash = true, name = _ "Your stash" })
	local ctx = { rows = rows }

	ui.show("army", ui.layout("army_dialog.cfg"), function(dialog)
		dialog.title.label = _ "Your army"
		ctx.hint = item and string.format(tostring(_ "%s: %d of your %d units can use it. They come first."),
				ui.color(ui.GOLD, ui.bold(item.name)), can, #rows - 1)
			or ui.color(ui.MUTED, _ "All your units, recall list included. Equip items on the map: right-click a unit, Items.")
		dialog.hint.label = ctx.hint
		local list = dialog.army_list
		ui.fill_list(list, rows, function(w, r)
			if r.stash then
				w.army_icon.label = ui.icon("items/chest.png")
				w.army_text.label = ui.bold(r.name)
				w.army_note.label = ui.small(#new > 0 and string.format(tostring(_ "%d items, %d on the way"), #stash, #new)
					or string.format(tostring(_ "%d items"), #stash))
				return
			end
			local worn = {}
			for i, it in ipairs(r.worn) do worn[i] = tostring(it.name) end
			w.army_icon.label = ui.icon(r.unit.__cfg.image or "units/unknown-unit.png")
			w.army_text.label = ui.bold(r.name) .. "  " .. ui.small(ui.color(ui.MUTED,
				string.format(tostring(_ "%s, level %d"), r.type_name, r.unit.level))) .. "\n"
				.. ui.small(#worn > 0 and ui.color(ui.GOLD, table.concat(worn, ", ")) or ui.color(ui.MUTED, _ "No items"))
			w.army_note.label = ui.small((r.note and r.note .. "\n" or "")
				.. string.format(tostring(_ "%d of %d slots free"), r.free, r.slots))
		end)
		local function update()
			local r = rows[list.selected_index or 1]
			ctx.detail = r.stash and stash_text(stash, new) or unit_text(r)
			dialog.detail_name.label = "<big>" .. ui.bold(r.name) .. "</big>"
			dialog.detail.label = ctx.detail
		end
		list.selected_index = 1
		list.on_modified = update
		update()
		ctx.select = function(i) list.selected_index = i; update() end
	end, nil, ctx)
end

return army
