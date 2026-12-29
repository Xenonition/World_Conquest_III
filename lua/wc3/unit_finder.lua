-- Unit finder (0.21, one search since 0.28): right-click, "Find a unit...". Lists all your units on
-- the map; one search box looks through names, types, abilities, traits and items; the headings
-- sort by HP (most wounded first), XP (closest to levelling first) or moves left. "Go to" scrolls
-- to the unit and selects it. Local only (no synced state).

local _ = wesnoth.textdomain 'wesnoth-wc'
local wc2_utils = wesnoth.require("./../game_mechanics/utils.lua")
local ui = wesnoth.dofile("./ui/common.lua")
local unit_finder = {}

-- The names a unit can be found by: { abilities = {..}, traits = {..}, items = {..} }
function unit_finder.tags_of(u)
	local cfg = u.__cfg
	local abilities, traits, worn, seen = {}, {}, {}, {}
	for _i, child in ipairs(wml.get_child(cfg, "abilities") or {}) do
		local name = tostring(child[2].name or "")
		if name ~= "" and not seen[name] then
			seen[name] = true
			abilities[#abilities + 1] = name
		end
	end
	for trait in wml.child_range(wml.get_child(cfg, "modifications") or {}, "trait") do
		local name = tostring(trait.male_name or trait.female_name or trait.name or "")
		if name ~= "" then traits[#traits + 1] = name end
	end
	for _i, e in ipairs(wc3.items and wc3.items.equipped(u) or {}) do
		local it = wc3.items.get(e.id)
		worn[#worn + 1] = tostring(it and it.name or e.id)
	end
	return { abilities = abilities, traits = traits, items = worn }
end

-- One row per unit, with the lower-case text the search looks through
function unit_finder.rows(units)
	local rows = {}
	for i, u in ipairs(units) do
		local tags = unit_finder.tags_of(u)
		local type_name = tostring(u.__cfg.language_name or u.type)
		local name = tostring(u.name or "")
		local words = { name, type_name }
		for _k, list in pairs(tags) do words[#words + 1] = table.concat(list, " ") end
		rows[i] = { unit = u, name = name ~= "" and name or type_name, type_name = type_name, tags = tags,
			search = table.concat(words, " "):lower() }
	end
	return rows
end

-- The rows that match every word of the query
function unit_finder.find(rows, query)
	local out = {}
	for _i, r in ipairs(rows) do
		local ok = true
		for w in tostring(query or ""):lower():gmatch("%S+") do ok = ok and r.search:find(w, 1, true) ~= nil end
		if ok then out[#out + 1] = r end
	end
	return out
end

-- The abilities and items most of your units share: at most @a n names
function unit_finder.quick_picks(rows, n)
	local count, list = {}, {}
	for _i, r in ipairs(rows) do
		for _j, names in ipairs({ r.tags.abilities, r.tags.items }) do
			for _k, name in ipairs(names) do
				if not count[name] then list[#list + 1] = name end
				count[name] = (count[name] or 0) + 1
			end
		end
	end
	table.sort(list, function(a, b) if count[a] ~= count[b] then return count[a] > count[b] end return a < b end)
	while #list > n do table.remove(list) end
	return list
end

local function ratio(a, b) return b > 0 and a / b or 0 end

local KEYS = {
	hp = function(u) return ratio(u.hitpoints, u.max_hitpoints) end,
	xp = function(u) return -ratio(u.experience, u.max_experience) end,
	mp = function(u) return -u.moves end,
}

function unit_finder.sort(rows, how, reverse)
	local key = KEYS[how]
	table.sort(rows, function(a, b)
		local ka, kb = key(a.unit), key(b.unit)
		if ka ~= kb then
			if reverse then return ka > kb end
			return ka < kb
		end
		return a.unit.id < b.unit.id
	end)
	return rows
end

local QUICK = 5 -- quick_1 .. quick_5 in the layout
local HEADS = { { "hp", _ "HP" }, { "xp", _ "XP" }, { "mp", _ "Moves" } }
local GREEN, YELLOW, RED, BLUE = "110,196,98", "222,184,74", "224,92,80", "120,160,235"

function unit_finder.show(side_num)
	side_num = side_num or wesnoth.interface.get_viewing_side()
	local all = unit_finder.rows(wesnoth.units.find_on_map { side = side_num })
	local how, reverse = "hp", false
	local shown = {}
	local ctx = {}

	local function preshow(dialog)
		local list = dialog.unit_list

		local function fill()
			shown = unit_finder.sort(unit_finder.find(all, dialog.search.text), how, reverse)
			ui.fill_list(list, shown, function(row, r)
				local u = r.unit
				row.unit_icon.label = ui.icon(u.__cfg.image or "units/unknown-unit.png")
				row.unit_name.label = ui.bold(r.name) .. "\n" .. ui.small(ui.color(ui.MUTED,
					string.format(tostring(_ "%s, level %d"), r.type_name, u.level)))
				local what = table.concat(r.tags.abilities, ", ")
				if #r.tags.items > 0 then
					what = what .. (what ~= "" and ", " or "") .. ui.color(ui.GOLD, table.concat(r.tags.items, ", "))
				end
				local traits = ui.small(ui.color(ui.MUTED, table.concat(r.tags.traits, ", ")))
				row.unit_what.label = what .. (what ~= "" and #r.tags.traits > 0 and "\n" or "") .. traits
				local hp = u.hitpoints * 100 // math.max(1, u.max_hitpoints)
				row.unit_hp.label = string.format("%d/%d", u.hitpoints, u.max_hitpoints)
				row.hp_bar.label = ui.bar(hp, hp > 66 and GREEN or hp > 33 and YELLOW or RED)
				row.unit_xp.label = string.format("%d/%d", u.experience, u.max_experience)
				row.xp_bar.label = ui.bar(u.experience * 100 // math.max(1, u.max_experience), BLUE)
				row.unit_mp.label = string.format("%d/%d", u.moves, u.max_moves)
			end)
			if #shown > 0 then list.selected_index = 1 end
			dialog.goto_btn.enabled = #shown > 0
			for _i, h in ipairs(HEADS) do
				-- button labels take no markup, so the arrow shows which one sorts
				dialog["sort_" .. h[1]].label = tostring(h[2]) .. (h[1] == how and (reverse and " ▲" or " ▼") or "")
			end
			dialog.status.label = ui.color(ui.MUTED, #shown == #all
				and string.format(tostring(_ "All %d of your units on the map"), #all)
				or string.format(tostring(_ "%d of your %d units on the map"), #shown, #all))
			ctx.shown = shown
		end
		local function search(text) dialog.search.text = text; fill() end
		local function sort_by(id)
			reverse = id == how and not reverse
			how = id
			fill()
		end

		dialog.title.label = _ "Find a unit"
		dialog.search_label.label = _ "Name, type, ability, trait or item"
		dialog.head_name.label = ui.color(ui.MUTED, _ "Click HP, XP or Moves to sort; again to reverse")
		local quick = unit_finder.quick_picks(all, QUICK)
		dialog.quick_label.label = #quick > 0 and ui.color(ui.MUTED, _ "Quick picks") or ""
		for i = 1, QUICK do
			local b = dialog["quick_" .. i]
			b.visible = quick[i] ~= nil
			if quick[i] then
				b.label = quick[i]
				b.on_button_click = function() search(quick[i]) end
			end
		end
		for _i, h in ipairs(HEADS) do
			dialog["sort_" .. h[1]].on_button_click = function() sort_by(h[1]) end
		end
		dialog.search.on_modified = fill
		dialog.clear_btn.on_button_click = function() search("") end
		fill()
		dialog.search:focus()

		ctx.search, ctx.sort_by, ctx.quick = search, sort_by, quick
		ctx.pick_unit = function(i) list.selected_index = i end
	end

	local target
	local ret = ui.show("unit_finder", ui.layout("unit_finder_dialog.cfg"), preshow, function(dialog)
		local r = shown[dialog.unit_list.selected_index or 0]
		target = r and r.unit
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
