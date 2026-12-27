-- Item popups (0.21 UI revamp): the item card on its own.
--   pickup(item, finder) -> true to pick up: "Pick up item?" with Leave it / Pick up and a
--     "Don't ask again" box (per computer, wc2_utils.global_vars.skip_pickup_dialog: the same
--     Wocopedia setting as WC2's pickup question);
--   remind(item): "What does this item do?", OK only.
-- Local; callers run them inside evaluate_single. Wired to drops and ground items when those
-- are built (phase 4).

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

local M = {}
local items

function M.bind(items_mod)
	items = items_mod
	return M
end

local function global_vars()
	local u = rawget(_G, "wc2_utils")
	return u and u.global_vars
end

local function show(item, title, intro, ask)
	local ctx = {}
	local dont_ask = false
	local ret = ui.show("item_popup", ui.layout("item_popup_dialog.cfg"), function(dialog)
		dialog.title.label = title
		dialog.intro.label = ui.color(ui.MUTED, intro)
		dialog.item_image.label = (item.image or "items/chest.png") .. "~SCALE(72,72)"
		dialog.item_card.label = items.card(item) .. (ask and ("\n\n" .. ui.color(ui.MUTED,
			_ "Picked-up items go to your stash. Equip them from a unit's Items menu.")) or "")
		dialog.dont_ask.visible = ask and "visible" or "hidden"
		dialog.cancel.visible = ask and "visible" or "hidden"
		dialog.ok.label = ask and _ "Pick up" or _ "OK"
		dialog.dont_ask.on_modified = function() dont_ask = dialog.dont_ask.selected end
		ctx.set_dont_ask = function(v) dont_ask = v end
	end, nil, ctx)
	return ret, dont_ask
end

function M.pickup(item, finder_name)
	local g = global_vars()
	if g and g.skip_pickup_dialog then return true end
	local ret, dont_ask = show(item, _ "Pick up item?",
		string.format(tostring(_ "%s found this."), tostring(finder_name or "")), true)
	if ret == ui.OK and dont_ask and g then g.skip_pickup_dialog = true end
	return ret == ui.OK
end

function M.remind(item)
	show(item, _ "What does this item do?", _ "Lying on the ground. Step on it to pick it up.", false)
end

return M
