-- Blacksmith (ADR 0002, decisions 12 and 21): right-click your blacksmith hex, "Blacksmith...".
-- Melting a stash item destroys it and forges one random item worth at most its points minus
-- config.blacksmith_point_loss, up to config.blacksmith_melts_per_map times per map. An item
-- with nothing cheaper to forge can't be melted. Points stay hidden.
-- Scrapping destroys any stash item for config.blacksmith_scrap_pct % of its shop price, and
-- uses no melt.
--
-- Same loop as the unit items dialog: the dialog returns one melt or scrap, the handler applies it in
-- synced code (the forge roll is mathx.random there, so every client rolls the same), and the
-- dialog reopens with the forged item on top of the list and selected, ready to melt again.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")

local M = {}
local items, config, price -- set by bind

-- price_of(item): its shop price before discounts
function M.bind(items_mod, config_mod, price_of)
	items, config, price = items_mod, config_mod, price_of
	return M
end

local function points(item) return tonumber(item.points) or 0 end

-- Items a melt of `item` can forge, sorted by id (the same list on every client)
function M.candidates(item)
	local limit = points(item) - config.blacksmith_point_loss
	local list = {}
	for id, it in pairs(items.catalog()) do
		if id ~= item.id and items.kind(it) ~= "book" and it.points and points(it) <= limit
			and (tonumber(it.drop_weight) or 1) > 0 then
			list[#list + 1] = id
		end
	end
	byte_order.sort(list) -- byte order: Lua's string order follows the locale (desync)
	return list
end

function M.meltable(item)
	return items.kind(item) ~= "book" and #M.candidates(item) > 0
end

function M.scrap_value(item)
	return math.max(1, price(item) * config.blacksmith_scrap_pct // 100)
end

-- A click this soon (ms) after a melt or scrap reopened the dialog is the end of a double click, not a
-- choice to destroy the newly selected item too.
local DOUBLE_CLICK = 400

-- The rows of the list: the item just forged, then what can be melted, then what can't.
local function stash_rows(side_num, last)
	local first, can, cannot = {}, {}, {}
	local ids = items.stash(side_num)
	local forged_at
	for i, id in ipairs(ids) do if id == last then forged_at = i end end -- items.give adds at the end
	for i, id in ipairs(ids) do
		local it = items.get(id)
		if it then
			local r = { id = id, item = it, meltable = M.meltable(it), forged = i == forged_at }
			local list = r.forged and first or r.meltable and can or cannot
			list[#list + 1] = r
		end
	end
	for _i, list in ipairs { can, cannot } do
		for _j, r in ipairs(list) do first[#first + 1] = r end
	end
	return first
end

-- Local: shows the dialog, returns { item = id } to melt, { item = id, scrap = true, row =, forged = }
-- to scrap (its row, and whether it is the one just forged), or {} to close. last: id of the item forged by the last melt, if you still have it.
-- start_row: the row to select, after a scrap (so the next item is ready to scrap).
function M.choose(side_num, last, start_row)
	local left = wesnoth.sides[side_num].variables.wc3_melts_left or 0
	local rows = stash_rows(side_num, last)
	local ctx = { rows = rows }

	local function note(r)
		if items.kind(r.item) == "book" then return ui.color(ui.RED, _ "Potions and books can't be melted.") end
		if not r.meltable then return ui.color(ui.RED, _ "Too weak to melt: there is nothing weaker to make from it.") end
		if left <= 0 then return ui.color(ui.RED, _ "No melts left on this map.") end
		return tostring(_ "Melting destroys this item and gives you one random weaker weapon or gear.")
	end

	local function preshow(dialog)
		dialog.title.label = _ "Blacksmith"
		dialog.uses.label = ui.color(left > 0 and ui.GOLD or ui.RED, ui.bold(string.format(
			tostring(_ "%d of %d melts left on this map"), left, config.blacksmith_melts_per_map)))
		dialog.gold_label.label = string.format(tostring(_ "%d gold"), wesnoth.sides[side_num].gold)
		dialog.stash_header.label = ui.color(ui.GOLD, ui.bold(_ "Your stash"))
		dialog.stash_note.label = ui.small(ui.color(ui.MUTED, _ "To melt or scrap an item a unit wears, unequip it first."))

		local function update()
			local r = rows[dialog.melt_list.selected_index or 0]
			ctx.selected = r
			ctx.can_melt = r ~= nil and r.meltable and left > 0
			dialog.melt_btn.enabled = ctx.can_melt
			dialog.scrap_btn.enabled = r ~= nil
			dialog.scrap_btn.label = r and string.format(tostring(_ "Scrap for %d gold"), M.scrap_value(r.item)) or _ "Scrap"
			dialog.item_header.label = r and r.forged and ui.color(ui.GREEN, ui.bold(_ "Just forged, now in your stash"))
				or ui.color(ui.GOLD, ui.bold(_ "Selected item"))
			dialog.item_icon.label = r and (r.item.image or "items/chest.png") or ""
			dialog.item_name.label = r and (ui.bold(r.item.name) .. "\n" .. ui.color(ui.MUTED, items.kind_label(r.item))) or ""
			dialog.item_card.label = r and items.card(r.item, nil, true) or ui.color(ui.MUTED, _ "Your stash is empty.")
			dialog.melt_note.label = r and note(r) or ""
		end

		ui.fill_list(dialog.melt_list, rows, function(row, r)
			row.melt_icon.label = ui.icon(r.item.image) .. (r.meltable and "" or "~GS()")
			local name, kind = ui.bold(r.item.name), ui.small(ui.color(ui.MUTED, items.kind_label(r.item)))
			if r.forged then name = ui.color(ui.GREEN, name) elseif not r.meltable then name = ui.color("gray", name) end
			row.melt_text.label = name .. "\n" .. kind
		end)
		if #rows > 0 then dialog.melt_list.selected_index = math.max(1, math.min(start_row or 1, #rows)) end
		dialog.melt_list.on_modified = update
		update()
		ctx.select = function(i) dialog.melt_list.selected_index = i; update() end
	end

	local picked, picked_row, ret, opened
	repeat
		opened = wesnoth.ms_since_init()
		ret = ui.show("blacksmith", ui.layout("blacksmith_dialog.cfg"), preshow, function(dialog)
			picked_row = dialog.melt_list.selected_index or 0
			picked = rows[picked_row]
		end, ctx)
	until (ret ~= 1 and ret ~= 2) or not (last or start_row) or ui.test_hook or wesnoth.ms_since_init() - opened >= DOUBLE_CLICK
	if ret == 1 and picked and picked.meltable then return { item = picked.id } end
	if ret == 2 and picked then return { item = picked.id, scrap = true, row = picked_row, forged = picked.forged } end
	return {}
end

-- Synced: melts one copy of id from the side's stash. Returns the forged id, or nil.
function M.melt(side_num, id)
	local vars = wesnoth.sides[side_num].variables
	local item = items.get(id)
	if not item or (vars.wc3_melts_left or 0) <= 0 or not M.meltable(item) then return nil end
	if not items.take(side_num, id) then return nil end
	local list = M.candidates(item)
	local forged = list[mathx.random(#list)]
	items.give(side_num, forged)
	vars.wc3_melts_left = vars.wc3_melts_left - 1
	return forged
end

-- Synced: destroys one copy of id from the side's stash for gold. Returns the gold, or nil.
function M.scrap(side_num, id)
	local item = items.get(id)
	if not item or not items.take(side_num, id) then return nil end
	local gold = M.scrap_value(item)
	wesnoth.sides[side_num].gold = wesnoth.sides[side_num].gold + gold
	return gold
end

function M.register(items_mod, config_mod, upgrades, price_of)
	M.bind(items_mod, config_mod, price_of)
	wc2_utils.menu_item {
		id = "3_WC3_Blacksmith",
		description = _ "Blacksmith...",
		image = "items/anvil.png~SCALE(25,25)",
		synced = true,
		filter = function(x, y)
			local side = wesnoth.current.side
			return wesnoth.sides[side].is_local and upgrades.blacksmith_at(side, x, y) ~= nil
		end,
		handler = function()
			local side_num = wesnoth.current.side
			local last, row
			for _i = 1, 200 do
				local res = wesnoth.sync.evaluate_single(_ "Blacksmith", function()
					return M.choose(side_num, last, row)
				end, function() return {} end, side_num)
				if not res.item then break end
				if res.scrap then
					M.scrap(side_num, res.item)
					row = res.row
					if res.forged then last = nil end
				else
					last, row = M.melt(side_num, res.item), nil
				end
			end
		end,
	}
end

return M
