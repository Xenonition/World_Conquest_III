-- Blacksmith (ADR 0002, decisions 12 and 21): right-click your blacksmith hex, "Blacksmith...".
-- Melting a stash item destroys it and forges one random item worth at most its points minus
-- config.blacksmith_point_loss, up to config.blacksmith_melts_per_map times per map. An item
-- with nothing cheaper to forge can't be melted. Points stay hidden.
--
-- Same loop as the unit items dialog: the dialog returns one melt, the handler applies it in
-- synced code (the forge roll is mathx.random there, so every client rolls the same), and the
-- dialog reopens showing what was forged.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")

local M = {}
local items, config -- set by bind

function M.bind(items_mod, config_mod)
	items, config = items_mod, config_mod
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

-- Local: shows the dialog, returns { item = id } to melt or {} to close.
-- last: id of the item forged by the previous melt, shown on the right until another is selected.
function M.choose(side_num, last)
	local left = wesnoth.sides[side_num].variables.wc3_melts_left or 0
	local rows, refused = {}, {}
	for _i, id in ipairs(items.stash(side_num)) do
		local it = items.get(id)
		if it and M.meltable(it) then rows[#rows + 1] = { id = id, item = it }
		elseif it then refused[#refused + 1] = tostring(it.name) end
	end
	local forged = last and items.get(last)
	local ctx = { rows = rows, refused = refused }

	local function preshow(dialog)
		dialog.title.label = _ "Blacksmith"
		dialog.uses.label = ui.color(left > 0 and ui.GOLD or ui.RED, ui.bold(string.format(
			tostring(_ "%d of %d melts left on this map"), left, config.blacksmith_melts_per_map)))
		dialog.stash_header.label = ui.color(ui.GOLD, ui.bold(_ "Your stash"))
		dialog.melt_header.label = ui.color(ui.GOLD, ui.bold(_ "You destroy"))
		dialog.unmeltable.label = #refused > 0 and ui.small(ui.color(ui.MUTED,
			string.format(tostring(_ "Can't be melted (too weak, or used once): %s"), table.concat(refused, ", ")))) or ""

		local function item_pane(name, item)
			dialog[name .. "_icon"].label = item and (item.image or "items/chest.png") or ""
			dialog[name .. "_name"].label = item and (ui.bold(item.name) .. "\n" .. ui.color(ui.MUTED, items.kind_label(item))) or ""
			dialog[name .. "_card"].label = item and items.card(item, nil, true) or ""
		end

		local function update(show_forged)
			local r = rows[dialog.melt_list.selected_index or 0]
			item_pane("melt", r and r.item)
			if not r then dialog.melt_card.label = ui.color(ui.MUTED, _ "Nothing in your stash can be melted.") end
			ctx.can_melt = r ~= nil and left > 0
			dialog.melt_btn.enabled = ctx.can_melt
			dialog.melt_btn.label = r and string.format(tostring(_ "Melt %s"), tostring(r.item.name)) or _ "Melt"
			ctx.shows_forged = show_forged and forged ~= nil
			if ctx.shows_forged then
				dialog.get_header.label = ui.color(ui.GREEN, ui.bold(_ "You got this, it is in your stash"))
				item_pane("get", forged)
			else
				dialog.get_header.label = ui.color(ui.GOLD, ui.bold(_ "You get"))
				item_pane("get", nil)
				dialog.get_name.label = r and ui.bold(_ "One random weaker item") or ""
				dialog.get_card.label = r and tostring(_ "A weapon or gear, never a potion or book. It goes to your stash.") or ""
			end
		end

		ui.fill_list(dialog.melt_list, rows, function(row, r)
			row.melt_icon.label = ui.icon(r.item.image)
			row.melt_text.label = ui.bold(r.item.name) .. "\n" .. ui.small(ui.color(ui.MUTED, items.kind_label(r.item)))
		end)
		if #rows > 0 then dialog.melt_list.selected_index = 1 end
		dialog.melt_list.on_modified = function() update(false) end
		update(true)
		ctx.select = function(i) dialog.melt_list.selected_index = i; update(false) end
	end

	local picked
	local ret = ui.show("blacksmith", ui.layout("blacksmith_dialog.cfg"), preshow, function(dialog)
		local r = rows[dialog.melt_list.selected_index or 0]
		picked = r and r.id
	end, ctx)
	if ret == 1 and picked then return { item = picked } end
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

function M.register(items_mod, config_mod, upgrades)
	M.bind(items_mod, config_mod)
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
			local last
			for _i = 1, 50 do
				local res = wesnoth.sync.evaluate_single(_ "Blacksmith", function()
					return M.choose(side_num, last)
				end, function() return {} end, side_num)
				if not res.item then break end
				last = M.melt(side_num, res.item)
			end
		end,
	}
end

return M
