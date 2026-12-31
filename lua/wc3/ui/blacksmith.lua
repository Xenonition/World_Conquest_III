-- Blacksmith (ADR 0002, decisions 12, 21 and 24): right-click your blacksmith hex, "Blacksmith...".
-- Everything it does to stash items uses one of the side's smith charges (upgrades.smith_charges):
--   * Melt destroys an item and forges one random item worth at most its points minus
--     config.blacksmith_point_loss. An item with nothing cheaper to forge can't be melted.
--   * Scrap destroys any item for config.blacksmith_scrap_pct % of its shop price.
--   * Fuse destroys config.fuse_count weapons or gear and forges one random item near a random share
--     of their points together (M.fuse_candidates). Players must not be able to aim for one item.
-- Points stay hidden.
--
-- Same loop as the unit items dialog: the dialog returns one action, the handler applies it in
-- synced code (the forge roll is mathx.random there, so every client rolls the same), and the
-- dialog reopens with the forged item on top of the list and selected.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")

local M = {}
local items, config, price, total -- set by bind

-- price_of(item): its shop price before discounts; charges_of(side_num): its smith charges per map
function M.bind(items_mod, config_mod, price_of, charges_of)
	items, config, price, total = items_mod, config_mod, price_of, charges_of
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

function M.fusable(item) return items.kind(item) ~= "book" end

-- What fusing `ids` can forge when `pct` % of their points together is rolled: the
-- config.fuse_choices items nearest to that, never one put in. Few items are worth the most, so a
-- range of points alone would let players force one of those. Same list on every client.
function M.fuse_candidates(ids, pct)
	local sum, used = 0, {}
	for _i, id in ipairs(ids) do
		sum = sum + points(items.get(id))
		used[id] = true
	end
	local target = math.max(0, sum) * pct / 100
	local list = {}
	for id, it in pairs(items.catalog()) do
		if not used[id] and M.fusable(it) and it.points and (tonumber(it.drop_weight) or 1) > 0 then list[#list + 1] = id end
	end
	byte_order.sort(list)
	local place = {}
	for i, id in ipairs(list) do place[id] = i end
	table.sort(list, function(a, b)
		local da, db = math.abs(points(items.get(a)) - target), math.abs(points(items.get(b)) - target)
		if da ~= db then return da < db end
		return place[a] < place[b]
	end)
	for i = #list, config.fuse_choices + 1, -1 do list[i] = nil end
	return list
end

function M.scrap_value(item)
	return math.max(1, price(item) * config.blacksmith_scrap_pct // 100)
end

-- A click this soon (ms) after an action reopened the dialog is the end of a double click, not a
-- choice to destroy the newly selected item too.
local DOUBLE_CLICK = 400

-- The rows of the list: the item just forged, then what can be melted, then what can't, books last.
local function stash_rows(side_num, last)
	local first, can, weak, books = {}, {}, {}, {}
	local ids = items.stash(side_num)
	local forged_at
	for i, id in ipairs(ids) do if id == last then forged_at = i end end -- items.give adds at the end
	for i, id in ipairs(ids) do
		local it = items.get(id)
		if it then
			local r = { id = id, item = it, meltable = M.meltable(it), fusable = M.fusable(it), forged = i == forged_at }
			local list = r.forged and first or r.meltable and can or r.fusable and weak or books
			list[#list + 1] = r
		end
	end
	for _i, list in ipairs { can, weak, books } do
		for _j, r in ipairs(list) do first[#first + 1] = r end
	end
	return first
end

-- Local: shows the dialog, returns { item = id } to melt, { item = id, scrap = true, row =, forged = }
-- to scrap (its row, and whether it is the one just forged), { fuse = "id,id,id" }, or {} to close.
-- last: id of the item forged last, if you still have it.
-- start_row: the row to select, after a scrap (so the next item is ready to scrap).
function M.choose(side_num, last, start_row)
	local left = wesnoth.sides[side_num].variables.wc3_melts_left or 0
	local rows = stash_rows(side_num, last)
	local chosen = {} -- rows to fuse, in the order they were added
	local ctx = { rows = rows, chosen = chosen }

	local function note(r)
		if items.kind(r.item) == "book" then return ui.color(ui.RED, _ "Potions and books can only be scrapped.") end
		if left <= 0 then return ui.color(ui.RED, _ "No smith charges left on this map.") end
		if not r.meltable then return ui.color(ui.RED, _ "Too weak to melt: there is nothing weaker to make from it.") end
		return tostring(_ "Melting destroys this item and gives you one random weaker weapon or gear.")
	end

	local function preshow(dialog)
		dialog.title.label = _ "Blacksmith"
		dialog.uses.label = ui.color(left > 0 and ui.GOLD or ui.RED, ui.bold(string.format(
			tostring(_ "%d of %d smith charges left on this map"), left, math.max(left, total(side_num)))))
		dialog.gold_label.label = string.format(tostring(_ "%d gold"), wesnoth.sides[side_num].gold)
		dialog.stash_header.label = ui.color(ui.GOLD, ui.bold(_ "Your stash"))
		dialog.stash_note.label = ui.small(ui.color(ui.MUTED, _ "Melt, Scrap and Fuse each use 1 smith charge. Unequip an item a unit wears first."))

		dialog.fuse_note.label = ui.color(ui.GOLD, ui.bold(_ "Fuse")) .. "  " .. ui.small(ui.color(ui.MUTED, string.format(
			tostring(_ "destroys %d weapons or gear and gives you 1 random one, usually better if they are about equally good."),
			config.fuse_count)))

		local function in_fuse(r)
			for i, c in ipairs(chosen) do if c == r then return i end end
		end
		local function row_text(r)
			local name, kind = ui.bold(r.item.name), ui.small(ui.color(ui.MUTED, items.kind_label(r.item)))
			if r.forged then name = ui.color(ui.GREEN, name) elseif not r.fusable then name = ui.color("gray", name) end
			return name .. "\n" .. kind .. (in_fuse(r) and "  " .. ui.small(ui.color(ui.GOLD, _ "to fuse")) or "")
		end

		local function update()
			local r = rows[dialog.melt_list.selected_index or 0]
			ctx.selected = r
			ctx.can_melt = r ~= nil and r.meltable and left > 0
			dialog.melt_btn.enabled = ctx.can_melt
			dialog.scrap_btn.enabled = r ~= nil and left > 0
			ctx.can_add = r ~= nil and left > 0 and r.fusable and (in_fuse(r) ~= nil or #chosen < config.fuse_count)
			dialog.add_btn.enabled = ctx.can_add
			dialog.add_btn.label = r and in_fuse(r) and _ "Take out of Fuse" or _ "Add to Fuse"
			ctx.can_fuse = left > 0 and #chosen == config.fuse_count
			dialog.fuse_btn.enabled = ctx.can_fuse
			for i = 1, config.fuse_count do
				local c = chosen[i]
				dialog["fuse_icon_" .. i].label = ui.icon(c and (c.item.image or "items/chest.png") or "misc/blank-hex.png", 40)
				dialog["fuse_name_" .. i].label = c and ui.small(ui.bold(c.item.name)) or ui.small(ui.color(ui.MUTED, _ "empty"))
			end
			dialog.scrap_btn.label = r and string.format(tostring(_ "Scrap for %d gold"), M.scrap_value(r.item)) or _ "Scrap"
			dialog.item_header.label = r and r.forged and ui.color(ui.GREEN, ui.bold(_ "Just forged, now in your stash"))
				or ui.color(ui.GOLD, ui.bold(_ "Selected item"))
			dialog.item_icon.label = r and (r.item.image or "items/chest.png") or ""
			dialog.item_name.label = r and (ui.bold(r.item.name) .. "\n" .. ui.color(ui.MUTED, items.kind_label(r.item))) or ""
			dialog.item_card.label = r and items.card(r.item, nil, true) or ui.color(ui.MUTED, _ "Your stash is empty.")
			dialog.melt_note.label = r and note(r) or ""
		end

		ui.fill_list(dialog.melt_list, rows, function(row, r)
			row.melt_icon.label = ui.icon(r.item.image) .. (r.fusable and "" or "~GS()")
			row.melt_text.label = row_text(r)
		end)
		if #rows > 0 then dialog.melt_list.selected_index = math.max(1, math.min(start_row or 1, #rows)) end
		dialog.melt_list.on_modified = update
		update()
		local function add()
			local i = dialog.melt_list.selected_index or 0
			local r = rows[i]
			if not r or not ctx.can_add then return end
			local at = in_fuse(r)
			if at then table.remove(chosen, at) else chosen[#chosen + 1] = r end
			dialog.melt_list[i].melt_text.label = row_text(r)
			update()
		end
		dialog.add_btn.on_button_click = add
		ctx.add = add
		ctx.select = function(i) dialog.melt_list.selected_index = i; update() end
	end

	local picked, picked_row, ret, opened
	repeat
		for i = #chosen, 1, -1 do chosen[i] = nil end
		opened = wesnoth.ms_since_init()
		ret = ui.show("blacksmith", ui.layout("blacksmith_dialog.cfg"), preshow, function(dialog)
			picked_row = dialog.melt_list.selected_index or 0
			picked = rows[picked_row]
		end, ctx)
	until (ret ~= 1 and ret ~= 2 and ret ~= 3) or not (last or start_row) or ui.test_hook or wesnoth.ms_since_init() - opened >= DOUBLE_CLICK
	if ret == 3 and #chosen == config.fuse_count then
		local ids = {}
		for i, r in ipairs(chosen) do ids[i] = r.id end
		return { fuse = table.concat(ids, ",") }
	end
	if ret == 1 and picked and picked.meltable then return { item = picked.id } end
	if ret == 2 and picked then return { item = picked.id, scrap = true, row = picked_row, forged = picked.forged } end
	return {}
end

local function charges(side_num) return wesnoth.sides[side_num].variables.wc3_melts_left or 0 end
local function use_charge(side_num) wesnoth.sides[side_num].variables.wc3_melts_left = charges(side_num) - 1 end

-- Synced: melts one copy of id from the side's stash. Returns the forged id, or nil.
function M.melt(side_num, id)
	local item = items.get(id)
	if not item or charges(side_num) <= 0 or not M.meltable(item) then return nil end
	if not items.take(side_num, id) then return nil end
	local list = M.candidates(item)
	local forged = list[mathx.random(#list)]
	items.give(side_num, forged)
	use_charge(side_num)
	return forged
end

-- Synced: destroys the items (ids, comma-separated) and forges one from them. Returns its id, or nil.
function M.fuse(side_num, fuse)
	local ids = stringx.split(fuse)
	if #ids ~= config.fuse_count or charges(side_num) <= 0 then return nil end
	for _i, id in ipairs(ids) do
		if not items.get(id) or not M.fusable(items.get(id)) then return nil end
	end
	for i, id in ipairs(ids) do
		if not items.take(side_num, id) then
			for j = 1, i - 1 do items.give(side_num, ids[j]) end
			return nil
		end
	end
	local list = M.fuse_candidates(ids, mathx.random(config.fuse_pct_min, config.fuse_pct_max))
	local forged = list[mathx.random(#list)] -- all equally likely: by drop weight a common one came up 23% of the time
	items.give(side_num, forged)
	use_charge(side_num)
	return forged
end

-- Synced: destroys one copy of id from the side's stash for gold. Returns the gold, or nil.
function M.scrap(side_num, id)
	local item = items.get(id)
	if not item or charges(side_num) <= 0 or not items.take(side_num, id) then return nil end
	use_charge(side_num)
	local gold = M.scrap_value(item)
	wesnoth.sides[side_num].gold = wesnoth.sides[side_num].gold + gold
	return gold
end

function M.register(items_mod, config_mod, upgrades, price_of)
	M.bind(items_mod, config_mod, price_of, upgrades.smith_charges)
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
				if not res.item and not res.fuse then break end
				if res.fuse then
					last, row = M.fuse(side_num, res.fuse), nil
				elseif res.scrap then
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
