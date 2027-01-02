-- Shared pieces of the WC3 dialogs (the 0.21 UI revamp): layout loading, colours, the generic
-- pick-one dialog and a test driver.
--
-- Every dialog is shown through ui.show(name, layout, preshow, postshow). In a game that is
-- gui.show_dialog. Tests set ui.test_hook: then the dialog is built and its preshow runs, the
-- hook inspects it (and may drive the dialog's handlers through ctx), and instead of waiting for
-- a click the dialog is closed at once. If the hook returns a number, postshow runs and that
-- number is returned as if the player had pressed a button.

local _ = wesnoth.textdomain 'wesnoth-wc'

-- One shared table however many files load this one (they all need the same test_hook).
local ui = rawget(_G, "wc3_ui")
if ui then return ui end
ui = {}
rawset(_G, "wc3_ui", ui)

ui.GOLD = "#e0bd6a"
ui.GREEN = "#8fd47a"
ui.RED = "#ff8f80"
ui.MUTED = "#b3a688"
ui.BLUE = "#8cb8ff"

ui.OK = -1
ui.CANCEL = -2

function ui.color(color, text)
	return string.format("<span color='%s'>%s</span>", color, tostring(text))
end

function ui.bold(text) return "<b>" .. tostring(text) .. "</b>" end
function ui.small(text) return "<small>" .. tostring(text) .. "</small>" end

-- A bar as an image: pct (0-100) of width filled with color "r,g,b". Built from the engine's image
-- functions, because its own progress bar has one fixed colour.
function ui.bar(pct, color, width)
	width = width or 100
	local full = math.max(0, math.min(width, width * pct // 100))
	local img = string.format("misc/blank-hex.png~SCALE(%d,7)~BG(38,48,62)", width)
	if full < 1 then return img end
	return string.format("%s~BLIT(misc/blank-hex.png~SCALE(%d,7)~BG(%s),0,0)", img, full, color)
end

-- An icon scaled down to a list row; keeps its proportions
function ui.icon(path, size)
	size = size or 48
	return string.format("%s~SCALE_INTO_SHARP(%d,%d)", path or "items/chest.png", size, size)
end

local layouts = {}
-- The [resolution] of gui/<file>.
function ui.layout(file)
	if not layouts[file] then
		layouts[file] = wml.get_child(wml.load("~add-ons/World_Conquest_III/gui/" .. file), "resolution")
	end
	return layouts[file]
end

ui.test_hook = nil -- function(name, dialog, ctx) -> retval or nil; tests only
local SENTINEL = "wc3 ui: closed by test"

-- Shows a dialog; returns GUI2's return value (ui.OK, ui.CANCEL or a button's return_value).
-- ctx is handed to the test hook so tests can call the dialog's handlers.
function ui.show(name, layout, preshow, postshow, ctx)
	if not ui.test_hook then
		return gui.show_dialog(layout, preshow, postshow)
	end
	-- An error escaping a GUI2 callback ends a unit test at once (exit 0), so every error is
	-- caught inside the callback and raised again after the dialog is gone.
	local retval, failure
	pcall(gui.show_dialog, layout, function(dialog)
		local ok, err = xpcall(function()
			if preshow then preshow(dialog) end
			retval = ui.test_hook(name, dialog, ctx or {})
			if retval and postshow then postshow(dialog) end
		end, debug.traceback)
		if not ok then failure = err end
		error(SENTINEL)
	end)
	if failure then error(failure, 0) end
	return retval
end

ui.WOCOPEDIA, ui.ARMY = 20, 21 -- return_value of the "WoCopedia" and "Your army" buttons (tools/gui_layouts.py)

-- ui.show for a dialog with a "WoCopedia" button: the button closes it, shows the WoCopedia at key_fn()'s
-- entry (nil: the front page) and opens the dialog again. preshow must restore what the player had done.
-- (Not on top of the dialog: the WoCopedia can open the game's help, which isn't safe over a GUI2 dialog.)
-- army_fn, for a dialog that also has a "Your army" button: returns the selected item and the ids of items on their
-- way to the stash (lua/wc3/ui/army.lua).
function ui.show_with_wocopedia(name, layout, preshow, ctx, side_num, key_fn, army_fn)
	while true do
		local ret = ui.show(name, layout, preshow, nil, ctx)
		if ret == ui.WOCOPEDIA then wc3.catalogue.show(key_fn(), nil, nil, side_num)
		elseif ret == ui.ARMY and army_fn then wc3.army.show(side_num, army_fn())
		else return ret end
	end
end

-- Fills a listbox from rows; fill(row_widget, row) sets the row's widgets.
function ui.fill_list(listbox, rows, fill)
	if listbox.item_count > 0 then listbox:remove_items_at(1, listbox.item_count) end
	for _, r in ipairs(rows) do
		fill(listbox:add_item(), r)
	end
end

-------------------------------------------------------------------------------
-- Pick one row from a list (gui/pick_dialog.cfg)
-------------------------------------------------------------------------------

-- rows: { icon=, name=, sub=, disabled= } (+ anything detail_fn needs). Returns the picked
-- index, or nil when cancelled.
function ui.pick(title, ok_label, rows, detail_fn)
	local chosen
	local ctx = { rows = rows }
	local result = ui.show("pick", ui.layout("pick_dialog.cfg"), function(dialog)
		dialog.title.label = title
		dialog.ok.label = ok_label
		local list = dialog.pick_list
		ui.fill_list(list, rows, function(row, r)
			row.item_icon.label = r.icon or "items/chest.png"
			row.item_name.label = r.disabled and ui.color("gray", r.name) or tostring(r.name)
			row.item_sub.label = r.sub or ""
		end)
		local function update()
			local i = list.selected_index
			if i and rows[i] then
				dialog.detail_text.label = detail_fn and detail_fn(rows[i]) or ""
				dialog.ok.enabled = not rows[i].disabled
			end
		end
		list.on_modified = update
		ctx.select = function(i) list.selected_index = i; update() end
		if #rows > 0 then
			list.selected_index = 1
			update()
		else
			dialog.ok.enabled = false
		end
	end, function(dialog)
		chosen = dialog.pick_list.selected_index
	end, ctx)
	if result ~= ui.OK or not chosen or not rows[chosen] or rows[chosen].disabled then return nil end
	return chosen
end

-- Yes/no question (gui/confirm_dialog.cfg). Returns true on yes. Local.
function ui.confirm(title, text, yes_label, no_label, image)
	local ret = ui.show("confirm", ui.layout("confirm_dialog.cfg"), function(dialog)
		dialog.title.label = title
		dialog.confirm_text.label = text
		dialog.confirm_image.label = image or "misc/blank-hex.png"
		dialog.ok.label = yes_label or _ "Yes"
		dialog.cancel.label = no_label or _ "No"
	end, nil, { title = title, text = text })
	return ret == ui.OK
end

return ui
