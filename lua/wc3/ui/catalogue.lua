-- The catalogue (0.21, replaces the Wocopedia): right-click, "WoCopedia". Categories on the
-- left, the matching entries, then the entry's text and its links ("Related"). One search box
-- across every category; Back goes to the previous entry. 1.18's GUI2 can't make links inside
-- text clickable (a link-aware label only offers to open a web address), so links are a list.
-- A unit entry can open the game's own help page for it. Local only, nothing synced.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local catalogue = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/catalogue.lua")

local M = {}
local ROW_CAP = 150 -- rows shown per category; type to narrow
local data -- built once per game

function M.sources()
	local w = rawget(_G, "wc3") or {}
	local utils = rawget(_G, "wc2_utils")
	local function global_flag(get, set) return { get = get, set = set } end
	return {
		items = w.items, config = w.config, unit_pool = w.unit_pool,
		training = rawget(_G, "wc2_training"), era = rawget(_G, "wc2_era"),
		side = wesnoth.interface.get_viewing_side, -- asked each time: hotseat players share this data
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
	local active = "related_b" -- the Related list on show; show_entry swaps before filling
	local history = state.history or {}

	local function preshow(dialog)
		dialog.title.label = _ "WoCopedia"
		dialog.search_label.label = _ "Search"
		dialog.related_label.label = ui.bold(_ "Related")

		local function counts(query)
			local out = {}
			for i, c in ipairs(catalogue.CATEGORIES) do
				out[i] = select(2, catalogue.find(d, c.id, query, 0))
			end
			return out
		end

		local function show_entry(e)
			current = e
			ctx.current = e and e.key
			dialog.detail.label = e and catalogue.text_of(d, e) or ""
			related = {}
			for _i, k in ipairs(e and e.related() or {}) do related[#related + 1] = d.by_key[k] end
			-- fill the hidden list and swap: the shown one may be the list whose click got us here,
			-- and refilling a listbox from inside its own callback crashes the engine (1.18)
			active = active == "related_a" and "related_b" or "related_a"
			local list = dialog[active]
			ui.fill_list(list, related, function(row, r)
				row.related_text.label = ui.bold(r.name) .. "  " .. ui.small(ui.color(ui.MUTED,
					tostring(catalogue.CATEGORIES[M.cat_index(r.cat)].name)))
			end)
			ctx.related = related
			ctx.active_related = active
			list.visible = true
			dialog[active == "related_a" and "related_b" or "related_a"].visible = "invisible"
			dialog.related_label.visible = #related > 0
			dialog.back_btn.enabled = #history > 0
			dialog.change_btn.visible = e and e.setting ~= nil or false
			dialog.help_btn.visible = e and e.help_topic ~= nil or false
		end

		local function fill_entries(select_key, force)
			local query = dialog.search.text
			local list, total = catalogue.find(d, catalogue.CATEGORIES[cat_i].id, query, ROW_CAP)
			shown = list
			-- an entry reached by a link or Back is shown even past the row cap
			local target = select_key and d.by_key[select_key]
			if force and target and target.cat == catalogue.CATEGORIES[cat_i].id then
				local present = false
				for _i, e in ipairs(shown) do if e.key == select_key then present = true end end
				if not present then shown[#shown + 1] = target end
			end
			ui.fill_list(dialog.entry_list, shown, function(row, e)
				row.entry_icon.label = e.icon or ""
				local sub = e.live_sub and e.live_sub() or e.sub
				row.entry_text.label = ui.bold(e.name) .. (sub and sub ~= "" and ("\n" .. ui.small(ui.color(ui.MUTED, sub))) or "")
			end)
			local pick = 1
			for i, e in ipairs(shown) do if e.key == select_key then pick = i end end
			if #shown > 0 then dialog.entry_list.selected_index = pick end
			dialog.status.label = ui.color(ui.MUTED, total > #shown
				and string.format(tostring(_ "%d of %d shown — type to narrow"), #shown, total)
				or string.format(tostring(_ "%d entries"), total))
			ctx.shown = shown
			show_entry(shown[pick])
		end

		local function fill_cats(select_key, force)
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
			fill_entries(select_key, force)
		end

		-- go to an entry from a link or Back: clear the search, open its category
		local function go(key, push)
			local e = d.by_key[key]
			if not e then return end
			if push and current then history[#history + 1] = current.key end
			dialog.search.text = ""
			cat_i = M.cat_index(e.cat)
			fill_cats(key, true)
		end

		dialog.search.on_modified = function() fill_cats(current and current.key) end
		dialog.cat_list.on_modified = function()
			cat_i = dialog.cat_list.selected_index or 1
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

		ctx.search = function(text) dialog.search.text = text; fill_cats(current and current.key) end
		ctx.category = function(id) cat_i = M.cat_index(id); dialog.cat_list.selected_index = cat_i; fill_entries() end
		ctx.select = function(i) dialog.entry_list.selected_index = i; show_entry(shown[i]) end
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
-- then reopens the catalogue where it was.
function M.show(key, d, ctx)
	d = d or M.data()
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
