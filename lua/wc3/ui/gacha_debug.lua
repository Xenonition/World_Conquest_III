-- Gacha debug editor (0.21 UI revamp): opened from the gacha's "Debug: edit roll..." button
-- when the side's gacha-pick debug toggle is on. Free choice of the hero type and bonuses;
-- picks skip the "unit can't use this" check so any bonus can be tested.
--
-- Runs inside the gacha's own evaluate_single, so it only returns local values.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local explain = wesnoth.dofile("./explain.lua")

local M = {}

local KINDS = { "all", "stats", "resists", "abilities", "attacks" }

-- Which filter a buff-pool entry falls under, from its name
function M.kind_of(buff)
	local n = tostring(buff.name)
	if n:find("^Ability:") then return "abilities" end
	if n:find("^Melee:") or n:find("^Ranged:") or n:find("^All Attacks:") then return "attacks" end
	if n:find("Resist") then return "resists" end
	return "stats"
end

local function matches(text, query)
	return query == "" or tostring(text):lower():find(query:lower(), 1, true) ~= nil
end

-- hero_type: unit type id; buffs: list of buff-pool indices. Returns the edited pair (the
-- originals when cancelled).
function M.edit(hero_type, buffs)
	local pool = wc3.config.shrine_buffs
	local new_type, chosen = hero_type, {}
	for i, b in ipairs(buffs) do chosen[i] = b end
	local ctx = {}

	local function type_name(id) return tostring(wesnoth.unit_types[id].name) end

	local function preshow(dialog)
		dialog.title.label = _ "Gacha debug: edit the roll"
		dialog.note.label = ui.color(ui.RED, _ "Debug only. Picks skip the \"unit can't use this\" check.")

		local types, pool_rows = {}, {}

		-- what the bonus clicked last does
		local function show_bonus(idx)
			ctx.bonus = idx and pool[idx] and explain.buff(pool[idx], wc3.items) or ""
			dialog.bonus_detail.label = ctx.bonus
		end

		local function show_hero()
			local ut = wesnoth.unit_types[new_type]
			dialog.hero_label.label = ui.bold(ut and ut.name or new_type) .. "\n"
				.. ui.color(ui.MUTED, string.format(tostring(_ "Level %d"), ut and ut.level or 0))
		end

		local function fill_chosen()
			local rows = {}
			for i, idx in ipairs(chosen) do rows[i] = { idx = idx } end
			ui.fill_list(dialog.chosen_list, rows, function(row, r)
				row.chosen_text.label = tostring(pool[r.idx] and pool[r.idx].name or r.idx)
			end)
			dialog.chosen_header.label = ui.color(ui.GOLD, ui.bold(string.format(tostring(_ "Bonuses (%d)"), #chosen)))
			ctx.chosen = chosen
		end

		local function fill_pool()
			local kind = KINDS[dialog.kind.selected_index or 1]
			local query = tostring(dialog.pool_search.text or "")
			local taken = {}
			for _i, idx in ipairs(chosen) do taken[idx] = true end
			pool_rows = {}
			for i, b in ipairs(pool) do
				if not taken[i] and (kind == "all" or M.kind_of(b) == kind) and matches(b.name, query) then
					pool_rows[#pool_rows + 1] = { idx = i, name = tostring(b.name) }
				end
			end
			ui.fill_list(dialog.pool_list, pool_rows, function(row, r) row.pool_text.label = r.name end)
			if #pool_rows > 0 then dialog.pool_list.selected_index = 1 end
			show_bonus(pool_rows[1] and pool_rows[1].idx)
			dialog.pool_header.label = ui.color(ui.GOLD, ui.bold(_ "Bonus pool"))
			ctx.pool_rows = pool_rows
		end

		local function fill_types()
			local lv = (dialog.level.selected_index or 1) - 1
			local query = tostring(dialog.type_search.text or "")
			types = {}
			for _i, id in ipairs(wc3.unit_pool.get(lv) or {}) do
				if wesnoth.unit_types[id] and matches(type_name(id), query) then types[#types + 1] = id end
			end
			-- local display order only; the result is broadcast by the gacha's evaluate_single
			table.sort(types, function(a, b) return type_name(a) < type_name(b) end)
			ui.fill_list(dialog.type_list, types, function(row, id)
				row.type_icon.label = (wesnoth.unit_types[id].image or "units/unknown-unit.png") .. "~SCALE(36,36)"
				row.type_text.label = type_name(id)
			end)
			dialog.types_header.label = ui.color(ui.GOLD, ui.bold(_ "Hero type"))
			ctx.types = types
		end

		dialog.level.on_modified = fill_types
		dialog.type_search.on_modified = fill_types
		dialog.type_list.on_modified = function()
			local id = types[dialog.type_list.selected_index or 0]
			if id then new_type = id; show_hero() end
		end
		dialog.kind.on_modified = fill_pool
		dialog.pool_list.on_modified = function()
			local r = pool_rows[dialog.pool_list.selected_index or 0]
			if r then show_bonus(r.idx) end
		end
		dialog.chosen_list.on_modified = function() show_bonus(chosen[dialog.chosen_list.selected_index or 0]) end
		dialog.pool_search.on_modified = fill_pool

		local function add()
			local r = pool_rows[dialog.pool_list.selected_index or 0]
			if not r then return end
			chosen[#chosen + 1] = r.idx
			fill_chosen()
			fill_pool()
		end
		local function remove()
			local i = dialog.chosen_list.selected_index
			if not i or not chosen[i] then return end
			table.remove(chosen, i)
			fill_chosen()
			fill_pool()
		end
		dialog.add_btn.on_button_click = add
		dialog.remove_btn.on_button_click = remove
		dialog.clear_btn.on_button_click = function() chosen = {}; fill_chosen(); fill_pool() end

		local ut = wesnoth.unit_types[new_type]
		dialog.level.selected_index = math.min((ut and ut.level or 1), 6) + 1
		show_hero()
		fill_types()
		fill_chosen()
		fill_pool()

		ctx.add = add
		ctx.remove = remove
		ctx.select_pool = function(i) dialog.pool_list.selected_index = i; show_bonus(pool_rows[i].idx) end
		ctx.select_chosen = function(i) dialog.chosen_list.selected_index = i end
		ctx.pick_type = function(i) dialog.type_list.selected_index = i; new_type = types[i]; show_hero() end
		ctx.set_kind = function(i) dialog.kind.selected_index = i; fill_pool() end
	end

	local ret = ui.show("gacha_debug", ui.layout("gacha_debug_dialog.cfg"), preshow, nil, ctx)
	if ret ~= ui.OK then return hero_type, buffs end
	return new_type, chosen
end

return M
