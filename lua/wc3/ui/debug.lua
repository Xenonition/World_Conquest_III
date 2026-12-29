-- The debug panel's one dialog: pages on the left, the page's entries in the middle, the selected
-- entry with its buttons on the right. What is in it: lua/wc3/debug_pages.lua. Local; it changes
-- nothing in the game, only `view` (what is selected, for when the panel opens again).

local ui = wesnoth.dofile("./common.lua")
local M = {}

local PAGE = 50 -- entries shown at once
local BUTTONS = { "act_1", "act_2", "act_3" }
local FIRST_BUTTON = 11 -- return value of act_1
local MENUS = { items = "kind_items", buffs = "kind_buffs", levels = "kind_levels" }

local function matches(row, query)
	return query == "" or (row.name .. " " .. tostring(row.key)):lower():find(query, 1, true) ~= nil
end

-- 1: points or level, high first; 2: low first; 3: name
local function sorted(rows, how)
	table.sort(rows, function(a, b)
		if a.points and how ~= 3 and a.points ~= b.points then
			if how == 1 then return a.points > b.points end
			return a.points < b.points
		end
		if a.order and b.order then return a.order < b.order end
		if a.name ~= b.name then return a.name < b.name end
		return tostring(a.key) < tostring(b.key)
	end)
	return rows
end

-- Shows the panel once. view: { page, side, x, y, status, tabs = { [page id] = { key, query, kind,
-- sort, leaf, amounts } } }. Returns "off", "close", "again" or an action table.
function M.show(pages, view, side_name)
	view.tabs = view.tabs or {}
	local ctx = { pages = pages, view = view }
	local page_i = 1
	for i, p in ipairs(pages) do if p.id == view.page then page_i = i end end
	local shown, buttons, current = {}, {}, nil
	local side_step

	local function tab()
		local id = pages[page_i].id
		view.page = id
		view.tabs[id] = view.tabs[id] or { query = "", kind = 1, sort = 1, leaf = 1, amounts = {} }
		return view.tabs[id]
	end

	local function preshow(dialog)
		dialog.title.label = "WC3 Debug"
		dialog.note.label = ui.color(ui.RED, "Changes the game for every player.")
		dialog.side_label.label = "Acts on " .. ui.bold(side_name(view.side))
		dialog.status.label = ui.color(ui.GREEN, view.status or "")

		local function keep_amount()
			if current and current.amount then tab().amounts[current.key] = tonumber(dialog.amount.text) end
		end

		local function show_row(row)
			current = row
			local t = tab()
			t.key = row and row.key
			local d = row and row.detail or ""
			dialog.detail.label = type(d) == "function" and d() or d
			buttons = row and (type(row.buttons) == "function" and row.buttons() or row.buttons) or {}
			local why
			for i, id in ipairs(BUTTONS) do
				local b = buttons[i]
				dialog[id].visible = b and "visible" or "hidden"
				if b then
					dialog[id].label = b.label
					dialog[id].enabled = not b.why
					why = why or b.why
				end
			end
			dialog.why.label = why and ui.color(ui.MUTED, why) or ""
			local has = row and row.amount ~= nil
			dialog.amount.visible = has and "visible" or "hidden"
			dialog.amount_label.label = has and row.amount_label or ""
			if has then dialog.amount.text = tostring(t.amounts[row.key] or row.amount) end
			ctx.current, ctx.buttons, ctx.why = row, buttons, why
		end

		-- keep: stay on the remembered entry's leaf
		local function fill(keep)
			local t, p = tab(), pages[page_i]
			local query = t.query:lower()
			local found = {}
			for _i, r in ipairs(p.rows()) do
				if matches(r, query) and (not p.menu or t.kind == 1 or r.kind == t.kind) then found[#found + 1] = r end
			end
			if p.menu or (found[1] and found[1].order) then sorted(found, t.sort) end
			local leaves = math.max(1, (#found + PAGE - 1) // PAGE)
			t.leaf = math.min(t.leaf, leaves)
			local pick = 1
			if keep then
				for i, r in ipairs(found) do
					if r.key == t.key then t.leaf, pick = (i - 1) // PAGE + 1, (i - 1) % PAGE + 1 end
				end
			end
			shown = {}
			for i = (t.leaf - 1) * PAGE + 1, math.min(t.leaf * PAGE, #found) do shown[#shown + 1] = found[i] end
			ui.fill_list(dialog.entry_list, shown, function(row, r)
				row.entry_icon.label = ui.icon(r.icon or "misc/blank-hex.png", 32)
				row.entry_text.label = ui.bold(r.name)
				row.entry_sub.label = r.sub and ui.small(r.sub) or ""
			end)
			if #shown > 0 then dialog.entry_list.selected_index = pick end
			dialog.leaf_label.label = ui.color(ui.MUTED, leaves > 1
				and string.format("%d-%d of %d", (t.leaf - 1) * PAGE + 1, math.min(t.leaf * PAGE, #found), #found)
				or p.menu and #found .. " found" or "")
			for id, on in pairs({ prev_btn = t.leaf > 1, next_btn = t.leaf < leaves }) do
				dialog[id].visible = leaves > 1 and "visible" or "hidden"
				dialog[id].enabled = on
			end
			ctx.shown, ctx.found = shown, #found
			show_row(shown[pick])
		end

		local function open_page()
			local t, p = tab(), pages[page_i]
			dialog.search.text = t.query
			for menu, id in pairs(MENUS) do
				dialog[id].visible = p.menu == menu
				if p.menu == menu then dialog[id].selected_index = t.kind end
			end
			dialog.sort.visible = p.menu == "items"
			for _i, id in ipairs { "side_label", "side_prev", "side_next" } do dialog[id].visible = p.side and "visible" or "hidden" end
			dialog.sort.selected_index = t.sort
			fill(true)
		end

		ui.fill_list(dialog.page_list, pages, function(row, p) row.page_text.label = ui.bold(p.name) end)
		dialog.page_list.selected_index = page_i

		local function go(i) keep_amount(); current = nil; page_i = i; open_page() end
		local function search(text) tab().query = text; tab().leaf = 1; fill(false) end
		local function turn(by) tab().leaf = math.max(1, tab().leaf + by); fill(false) end
		dialog.page_list.on_modified = function() go(dialog.page_list.selected_index or 1) end
		dialog.entry_list.on_modified = function() keep_amount(); show_row(shown[dialog.entry_list.selected_index or 0]) end
		-- setting the text from open_page also gets here: only a real change searches again
		dialog.search.on_modified = function() if dialog.search.text ~= tab().query then search(dialog.search.text) end end
		dialog.clear_btn.on_button_click = function() dialog.search.text = ""; search("") end
		for _m, id in pairs(MENUS) do
			dialog[id].on_modified = function() tab().kind = dialog[id].selected_index; tab().leaf = 1; fill(false) end
		end
		dialog.sort.on_modified = function() tab().sort = dialog.sort.selected_index; tab().leaf = 1; fill(false) end
		dialog.prev_btn.on_button_click = function() turn(-1) end
		dialog.next_btn.on_button_click = function() turn(1) end

		open_page()

		-- for tests: as clicks
		ctx.go = function(id) for i, p in ipairs(pages) do if p.id == id then dialog.page_list.selected_index = i; go(i) end end end
		ctx.search = function(text) dialog.search.text = text; search(text) end
		ctx.kind = function(i) dialog[MENUS[pages[page_i].menu]].selected_index = i; tab().kind = i; tab().leaf = 1; fill(false) end
		ctx.sort = function(i) tab().sort = i; tab().leaf = 1; fill(false) end
		ctx.turn = turn
		ctx.select = function(key)
			for i, r in ipairs(shown) do
				if r.key == key then keep_amount(); dialog.entry_list.selected_index = i; show_row(r) return true end
			end
			return false
		end
		ctx.amount = function(n) dialog.amount.text = tostring(n) end
	end

	local amount
	local ret = ui.show("debug", ui.layout("debug_dialog.cfg"), preshow, function(dialog)
		if current and current.amount then
			amount = tonumber(dialog.amount.text)
			tab().amounts[current.key] = amount
		end
	end, ctx)

	if ret == 2 then return "off" end
	if ret == 3 or ret == 4 then side_step = ret == 3 and -1 or 1 end
	if side_step then
		view.side = (view.side - 1 + side_step) % #wesnoth.sides + 1
		view.status = nil
		return "again"
	end
	local b = buttons[ret - FIRST_BUTTON + 1]
	if b and current then
		if b.why then return "again" end
		if current.amount and not (amount and amount >= 0) then
			view.status = "Type a whole number, 0 or more."
			return "again"
		end
		return b.run(math.floor(amount or 0)) or "again"
	end
	-- Enter in a text box closes the dialog with "OK": open it again
	if ret == ui.OK then return "again" end
	return "close"
end

return M
