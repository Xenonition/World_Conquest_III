-- Unit finder (0.21 UI revamp): right-click, "Find a unit...". Search your units on the map by
-- ability, trait or equipped item; sort the matches by XP (closest to levelling first), HP
-- (most wounded first) or MP (most moves left first); "Go to" scrolls to the unit and selects
-- it. Local only (no synced state).

local _ = wesnoth.textdomain 'wesnoth-wc'
local wc2_utils = wesnoth.require("./../game_mechanics/utils.lua")
local ui = wesnoth.dofile("./ui/common.lua")
local unit_finder = {}

local MODES = { "ability", "trait", "item" }
local SORTS = { "xp", "hp", "mp" }

-- The tags (id -> name) one unit has in a mode
function unit_finder.tags_of(u, mode)
	local out = {}
	if mode == "trait" then
		for trait in wml.child_range(wml.get_child(u.__cfg, "modifications") or {}, "trait") do
			if trait.id and trait.id ~= "" then
				out[trait.id] = tostring(trait.male_name or trait.female_name or trait.name or trait.id)
			end
		end
	elseif mode == "ability" then
		for _i, child in ipairs(wml.get_child(u.__cfg, "abilities") or {}) do
			local a = child[2]
			if a.id and a.id ~= "" and a.name then out[a.id] = tostring(a.name) end
		end
	elseif mode == "item" and wc2x.items then
		for _i, e in ipairs(wc2x.items.equipped(u)) do
			local it = wc2x.items.get(e.id)
			out[e.id] = tostring(it and it.name or e.id)
		end
	end
	return out
end

-- { { id, name, count }, ... } across the side's units, sorted by name
function unit_finder.collect(units, mode, query)
	local by_id = {}
	for _i, u in ipairs(units) do
		for id, name in pairs(unit_finder.tags_of(u, mode)) do
			by_id[id] = by_id[id] or { id = id, name = name, count = 0 }
			by_id[id].count = by_id[id].count + 1
		end
	end
	local list = {}
	query = tostring(query or ""):lower()
	for _id, info in pairs(by_id) do
		if query == "" or info.name:lower():find(query, 1, true) then list[#list + 1] = info end
	end
	table.sort(list, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.id < b.id end)
	return list
end

local function ratio(a, b) return b > 0 and a / b or 0 end

function unit_finder.sort(units, how)
	local key
	if how == "xp" then key = function(u) return -ratio(u.experience, u.max_experience) end
	elseif how == "hp" then key = function(u) return ratio(u.hitpoints, u.max_hitpoints) end
	else key = function(u) return -u.moves end end
	table.sort(units, function(a, b)
		local ka, kb = key(a), key(b)
		if ka ~= kb then return ka < kb end
		return a.id < b.id
	end)
	return units
end

function unit_finder.show(side_num)
	side_num = side_num or wesnoth.interface.get_viewing_side()
	local all = wesnoth.units.find_on_map { side = side_num }
	local tags, shown = {}, {}
	local ctx = {}

	local function preshow(dialog)
		dialog.title.label = _ "Find a unit"
		dialog.mode_label.label = _ "Search in"
		dialog.search_label.label = _ "Name"
		dialog.sort_label.label = _ "Sort by"
		dialog.status.label = ""

		local function fill_units()
			local tag = tags[dialog.tag_list.selected_index or 0]
			local mode = MODES[dialog.mode.selected_index or 1]
			shown = {}
			for _i, u in ipairs(all) do
				if not tag or unit_finder.tags_of(u, mode)[tag.id] then shown[#shown + 1] = u end
			end
			unit_finder.sort(shown, SORTS[dialog.sort.selected_index or 1])
			ui.fill_list(dialog.unit_list, shown, function(row, u)
				row.unit_icon.label = (u.__cfg.image or "units/unknown-unit.png") .. "~SCALE(48,48)"
				local n = tostring(u.name)
				row.unit_name.label = ui.bold(n ~= "" and n or u.__cfg.language_name) .. "\n"
					.. ui.small(ui.color(ui.MUTED, string.format("%s, L%d", tostring(u.__cfg.language_name), u.level)))
				row.unit_where.label = string.format("(%d, %d)", u.x, u.y)
				row.unit_xp.label = string.format("XP %d/%d", u.experience, u.max_experience)
				row.unit_hp.label = string.format("HP %d/%d", u.hitpoints, u.max_hitpoints)
				row.unit_mp.label = string.format("MP %d/%d", u.moves, u.max_moves)
			end)
			if #shown > 0 then dialog.unit_list.selected_index = 1 end
			dialog.status.label = ui.color(ui.MUTED, string.format(tostring(_ "%d units"), #shown))
			ctx.shown = shown
		end

		local function fill_tags()
			tags = unit_finder.collect(all, MODES[dialog.mode.selected_index or 1], dialog.search.text)
			ui.fill_list(dialog.tag_list, tags, function(row, tag)
				row.tag_text.label = string.format("%s  %s", ui.bold(tag.name), ui.color(ui.MUTED, tostring(tag.count)))
			end)
			if #tags > 0 then dialog.tag_list.selected_index = 1 end
			ctx.tags = tags
			fill_units()
		end

		dialog.mode.on_modified = fill_tags
		dialog.search.on_modified = fill_tags
		dialog.tag_list.on_modified = fill_units
		dialog.sort.on_modified = fill_units
		fill_tags()

		ctx.set_mode = function(i) dialog.mode.selected_index = i; fill_tags() end
		ctx.set_sort = function(i) dialog.sort.selected_index = i; fill_units() end
		ctx.pick_tag = function(i) dialog.tag_list.selected_index = i; fill_units() end
		ctx.pick_unit = function(i) dialog.unit_list.selected_index = i end
	end

	local target
	local ret = ui.show("unit_finder", ui.layout("unit_finder_dialog.cfg"), preshow, function(dialog)
		target = shown[dialog.unit_list.selected_index or 0]
	end, ctx)
	if ret == 1 and target then
		wesnoth.interface.scroll_to_hex({ x = target.x, y = target.y }, false, false, true)
		wesnoth.units.select({ x = target.x, y = target.y })
	end
	return ret == 1 and target or nil
end

function unit_finder.init()
	wc2_utils.menu_item {
		id = "3_WC3_Unit_Finder",
		description = _ "Find a unit...",
		image = "icons/action/editor-tool-unit_25.png",
		synced = false,
		filter = function(x, y)
			local u = wesnoth.units.get(x, y)
			if u and u.side == wesnoth.current.side then
				return true
			end
			return not u
		end,
		handler = function()
			unit_finder.show()
		end,
	}
end

return unit_finder
