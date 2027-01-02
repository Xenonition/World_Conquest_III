-- The catalogue (0.21, replaces the Wocopedia): right-click, "WoCopedia". Categories on the
-- left, the matching entries, then the entry's text and its links ("Related"). One search box
-- across every category; Back goes to the previous entry. 1.18's GUI2 can't make links inside
-- text clickable (a link-aware label only offers to open a web address), so links are a list.
-- A unit entry can open the game's own help page for it. Local only, nothing synced.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local catalogue = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/catalogue.lua")

local M = {}
local PAGE = 100 -- rows per page of the entry list
local LINK_CAP = 100 -- links shown at once; the menu above them narrows them down
local LINK_KINDS = { nil, "units", "items", "abilities", "specials", "other" } -- the menu's options, in order
local NAMED = { units = true, items = true, abilities = true, specials = true }
local data -- built once per game
local for_side -- whose trainings and Doctrines to show; nil: the viewing side

function M.sources()
	local w = rawget(_G, "wc3") or {}
	local utils = rawget(_G, "wc2_utils")
	local function global_flag(get, set) return { get = get, set = set } end
	return {
		items = w.items, config = w.config, unit_pool = w.unit_pool, doctrines = w.doctrines,
		training = rawget(_G, "wc2_training"), era = rawget(_G, "wc2_era"),
		-- asked each time: hotseat players share this data
		side = function() return for_side or wesnoth.interface.get_viewing_side() end,
		settings = {
			pickup_confirm = utils and utils.global_vars and global_flag(
				function() return not utils.global_vars.skip_pickup_dialog end,
				function(v) utils.global_vars.skip_pickup_dialog = not v end),
			debug = global_flag(function() return rawget(_G, "wc3_debug_enabled") == true end,
				function(v) rawset(_G, "wc3_debug_enabled", v) end),
			difficulty = tostring(wml.variables["wc2_difficulty.name"] or "?"),
			markers = wml.variables["wc2_config_enable_unitmarker"] and tostring(_ "On") or tostring(_ "Off"),
			pickup = wml.variables["wc2_config_experimental_pickup"] and tostring(_ "On") or tostring(_ "Off"),
		},
	}
end

function M.data(src)
	if src then return catalogue.build(src) end
	data = data or catalogue.build(M.sources())
	return data
end

-- state: { key = entry to open, history = { keys } }; returns the state to reopen with, or nil
local function show_once(d, state, ctx)
	local cat_i, shown, related, current = 1, {}, {}, nil
	local page = 1
	local active = "related_b" -- the Related list on show; show_entry swaps before filling
	local history = state.history or {}

	local function preshow(dialog)
		dialog.title.label = _ "WoCopedia"
		dialog.search_label.label = _ "Search everything"

		local function counts(query)
			local out = {}
			for i, c in ipairs(catalogue.CATEGORIES) do
				out[i] = select(2, catalogue.find(d, c.id, query, 0))
			end
			return out
		end

		-- fills the hidden link list and swaps: the shown one may be the list whose click got us here,
		-- and refilling a listbox from inside its own callback crashes the engine (1.18)
		local function fill_links()
			local all, kind = current and current.related() or {}, LINK_KINDS[dialog.links.selected_index or 1]
			related = {}
			local total = 0
			for _i, k in ipairs(all) do
				local r = d.by_key[k]
				if not kind or r.cat == kind or (kind == "other" and not NAMED[r.cat]) then
					total = total + 1
					if total <= LINK_CAP then related[total] = r end
				end
			end
			active = active == "related_a" and "related_b" or "related_a"
			local list = dialog[active]
			ui.fill_list(list, related, function(row, r)
				row.related_text.label = ui.bold(r.name)
				row.related_kind.label = ui.small(ui.color(ui.MUTED, tostring(catalogue.CATEGORIES[M.cat_index(r.cat)].name)))
			end)
			ctx.related = related
			ctx.active_related = active
			list.visible = true
			dialog[active == "related_a" and "related_b" or "related_a"].visible = "invisible"
			dialog.related_label.label = #all == 0 and "" or ui.color(ui.GOLD, ui.bold(_ "Read more")) .. "  " .. ui.color(ui.MUTED,
				total > LINK_CAP and string.format(tostring(_ "first %d of %d links"), LINK_CAP, total)
				or string.format(tostring(_ "%d links"), total))
			dialog.links.visible = #all == 0 and "invisible" or #all > 6 and "visible" or "hidden"
			dialog.full_box.visible = #all == 0
			for _i, w in ipairs({ "detail_box", "links_box", "related_label" }) do dialog[w].visible = #all > 0 end
		end

		local function show_entry(e)
			current = e
			ctx.current = e and e.key
			dialog.links.selected_index = 1
			fill_links()
			-- only the box on show, once it is on show: a long text set in a hidden one makes the engine throw
			-- ("std::exception", 1.18) while it fits the window around it
			dialog[#(e and e.related() or {}) == 0 and "detail_full" or "detail"].label = e and catalogue.text_of(d, e) or ""
			dialog.back_btn.enabled = #history > 0
			dialog.change_btn.visible = e and e.setting ~= nil or false
			dialog.help_btn.visible = e and e.help_topic ~= nil or false
		end

		-- select_key: the entry to select, on whichever page it is; else the current page's first
		local function fill_entries(select_key)
			local cat = catalogue.CATEGORIES[cat_i].id
			local found = catalogue.find(d, cat, dialog.search.text)
			local by_kind = cat == "items" and catalogue.ITEM_KINDS[dialog.kind.selected_index or 1]
			if by_kind then
				local kept = {}
				for _i, e in ipairs(found) do if by_kind(d.items, e.item) then kept[#kept + 1] = e end end
				found = kept
			end
			local pages = math.max(1, (#found + PAGE - 1) // PAGE)
			page = math.min(page, pages)
			local pick = 1
			for i, e in ipairs(found) do
				if e.key == select_key then page, pick = (i - 1) // PAGE + 1, (i - 1) % PAGE + 1 end
			end
			shown = {}
			for i = (page - 1) * PAGE + 1, math.min(page * PAGE, #found) do shown[#shown + 1] = found[i] end
			ui.fill_list(dialog.entry_list, shown, function(row, e)
				row.entry_icon.label = (e.icon or "") ~= "" and ui.icon(e.icon, 32) or ""
				row.entry_text.label = ui.bold(e.name)
				local sub = e.live_sub and e.live_sub() or e.sub
				row.entry_sub.label = sub and ui.small(ui.color(ui.MUTED, sub)) or ""
			end)
			if #shown > 0 then dialog.entry_list.selected_index = pick end
			dialog.kind.visible = cat == "items" and "visible" or "hidden"
			dialog.page_label.label = ui.color(ui.MUTED, pages > 1
				and string.format(tostring(_ "Page %d of %d (%d)"), page, pages, #found)
				or string.format(tostring(_ "%d entries"), #found))
			dialog.prev_btn.visible = pages > 1 and "visible" or "hidden"
			dialog.next_btn.visible = pages > 1 and "visible" or "hidden"
			dialog.prev_btn.enabled = page > 1
			dialog.next_btn.enabled = page < pages
			ctx.shown, ctx.page, ctx.pages, ctx.total = shown, page, pages, #found
			show_entry(shown[pick])
		end
		local function turn(by) page = math.max(1, page + by); fill_entries() end

		local function fill_cats(select_key)
			local query = dialog.search.text
			local n = counts(query)
			-- a search that empties this category moves to the first one with matches
			if query ~= "" and n[cat_i] == 0 then
				for i = 1, #n do if n[i] > 0 then cat_i = i break end end
			end
			ui.fill_list(dialog.cat_list, catalogue.CATEGORIES, function(row, c)
				local i = M.cat_index(c.id)
				row.cat_text.label = (query ~= "" and n[i] == 0) and ui.color(ui.MUTED, tostring(c.name))
					or (ui.bold(c.name) .. (query ~= "" and ("  " .. ui.color(ui.MUTED, tostring(n[i]))) or ""))
			end)
			dialog.cat_list.selected_index = cat_i
			ctx.counts = n
			fill_entries(select_key)
		end

		-- go to an entry from a link or Back: clear the search, open its category
		local function go(key, push)
			local e = d.by_key[key]
			if not e then return end
			if push and current then history[#history + 1] = current.key end
			dialog.search.text = ""
			dialog.kind.selected_index = 1
			cat_i, page = M.cat_index(e.cat), 1
			fill_cats(key)
		end
		local function search() page = 1; fill_cats(current and current.key) end

		dialog.search.on_modified = search
		dialog.clear_btn.on_button_click = function() dialog.search.text = ""; search() end
		dialog.kind.on_modified = function() page = 1; fill_entries(current and current.key) end
		dialog.links.on_modified = fill_links
		dialog.prev_btn.on_button_click = function() turn(-1) end
		dialog.next_btn.on_button_click = function() turn(1) end
		dialog.cat_list.on_modified = function()
			cat_i, page = dialog.cat_list.selected_index or 1, 1
			fill_entries()
		end
		dialog.entry_list.on_modified = function() show_entry(shown[dialog.entry_list.selected_index or 0]) end
		local function follow(list_id)
			if list_id ~= active then return end -- a stale click on the hidden list
			local r = related[dialog[list_id].selected_index or 0]
			if r then go(r.key, true) end
		end
		dialog.related_a.on_modified = function() follow("related_a") end
		dialog.related_b.on_modified = function() follow("related_b") end
		-- (a widget's callbacks can be set but not read back, so keep them as locals too)
		local function back()
			local key = table.remove(history)
			if key then go(key, false) end
		end
		local function change()
			if current and current.setting then
				current.setting.set(not current.setting.get())
				fill_entries(current.key)
			end
		end
		dialog.back_btn.on_button_click = back
		dialog.change_btn.on_button_click = change

		if state.key and d.by_key[state.key] then
			go(state.key, false)
		else
			fill_cats()
		end
		dialog.search:focus()

		ctx.search = function(text) dialog.search.text = text; search() end
		ctx.category = function(id) cat_i, page = M.cat_index(id), 1; dialog.cat_list.selected_index = cat_i; fill_entries() end
		ctx.select = function(i) dialog.entry_list.selected_index = i; show_entry(shown[i]) end
		ctx.kind = function(i) dialog.kind.selected_index = i; page = 1; fill_entries() end
		ctx.links = function(i) dialog.links.selected_index = i; fill_links() end
		ctx.turn = turn
		-- as a click: select row i of the shown list and run its handler
		ctx.follow = function(i)
			dialog[active].selected_index = i
			follow(active)
		end
		ctx.back, ctx.change = back, change
		ctx.text = function() return current and catalogue.text_of(d, current) or "" end
	end

	local ret = ui.show("catalogue", ui.layout("catalogue_dialog.cfg"), preshow, nil, ctx)
	if ret == 3 and current and current.help_topic then
		return { key = current.key, history = history, help = current.help_topic }
	end
	return nil
end

function M.cat_index(id)
	for i, c in ipairs(catalogue.CATEGORIES) do if c.id == id then return i end end
	return 1
end

-- Opens the catalogue, at entry `key` if given. "Open in Wesnoth help" closes it, shows the
-- game's help page (an older, separate window that can't open over a GUI2 dialog safely),
-- then reopens the catalogue where it was. side_num: the player it is for, when that may not be the
-- viewing side (hotseat, windows shown after a map).
function M.show(key, d, ctx, side_num)
	d = d or M.data()
	for_side = side_num
	local state = { key = key }
	for _i = 1, 20 do
		state = show_once(d, state, ctx or {})
		if not state then return end
		if not ui.test_hook then gui.show_help(state.help) end
		if ctx then ctx.opened_help = state.help end
	end
end

function M.register()
	-- the old WML entry point (WC2's Wocopedia) still opens it
	function wesnoth.wml_actions.wc2_show_wocopedia() M.show() end
	local wc2_utils = rawget(_G, "wc2_utils")
	wc2_utils.menu_item {
		id = "5_WCT_Wocopedia_Option",
		description = _ "WoCopedia",
		image = "help/closed_section.png~SCALE(18,17)",
		synced = false,
		filter = function(x, y)
			local u = wesnoth.units.get(x, y)
			local arts = rawget(_G, "wc2_artifacts")
			if arts and arts.is_item_at(x, y) then return false end
			return not (u and u.side == wesnoth.current.side)
		end,
		handler = function() M.show() end,
	}
end

return M
