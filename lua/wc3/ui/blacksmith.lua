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
-- last: id of the item forged by the previous melt, shown in the result box.
function M.choose(side_num, last)
	local stash = items.stash(side_num)
	local left = wesnoth.sides[side_num].variables.wc3_melts_left or 0
	local rows = {}
	for _i, id in ipairs(stash) do
		local it = items.get(id)
		if it then rows[#rows + 1] = { id = id, item = it, ok = M.meltable(it) } end
	end
	local ctx = { rows = rows }

	local function preshow(dialog)
		dialog.title.label = _ "Blacksmith"
		dialog.intro.label = ui.color(ui.MUTED, _ "Melt an item down and forge a random new one from it. Melting lowers the quality: the new item is a little weaker.")
		dialog.uses.label = string.format(tostring(_ "Melts left this map: %d"), left)

		local function update()
			local r = rows[dialog.melt_list.selected_index or 0]
			if not r then
				dialog.melt_card.label = ui.color(ui.MUTED, _ "Your stash is empty.")
				dialog.melt_btn.enabled = false
				ctx.can_melt = false
				return
			end
			dialog.melt_card.label = items.card(r.item, not r.ok and _ "This item is too low quality to melt." or nil)
			ctx.can_melt = r.ok and left > 0
			dialog.melt_btn.enabled = ctx.can_melt
			dialog.forge_text.label = r.ok and string.format(tostring(
				_ "Melting %s destroys it and forges one random new item of lower quality."), ui.bold(r.item.name))
				or ui.color(ui.RED, _ "This item is too low quality to melt.")
		end

		ui.fill_list(dialog.melt_list, rows, function(row, r)
			row.melt_icon.label = r.item.image or "items/chest.png"
			row.melt_text.label = (r.ok and ui.bold(r.item.name) or ui.color("gray", r.item.name)) .. "\n"
				.. ui.small(r.ok and ui.color(ui.MUTED, items.kind_label(r.item)) or ui.color(ui.RED, _ "Too low quality to melt"))
		end)
		dialog.melt_list.on_modified = update

		local forged = last and items.get(last)
		if forged then
			dialog.result_icon.label = forged.image or "items/chest.png"
			dialog.result_text.label = ui.color(ui.GREEN, ui.bold(_ "Forged, and sent to your stash:")) .. "\n" .. ui.bold(forged.name)
		else
			dialog.result_icon.label = "misc/blank-hex.png"
			dialog.result_text.label = ""
		end

		if #rows > 0 then dialog.melt_list.selected_index = 1 end
		update()
		ctx.select = function(i) dialog.melt_list.selected_index = i; update() end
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
