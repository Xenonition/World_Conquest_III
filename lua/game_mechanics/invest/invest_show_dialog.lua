local _ = wesnoth.textdomain 'wesnoth-wc'

local ui = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/common.lua")
local explain = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/explain.lua")

-- The invest dialog (gui/invest_dialog.cfg, 0.23 revamp): one list of offers (supplies,
-- items, heroes, training), the selected one explained on the right. Local; invest.lua runs
-- it inside evaluate_single. Returns { pick = "gold"|"item"|"hero"|"training", type =, name = }.
-- dialog_args: items_available (item ids), heroes_available (type ids), trainings_available
-- (trainer indices), gold_available, pick_number, pick_total, picked_name.
local function offers_of(args, side_num)
	local rows = {}
	if args.gold_available then
		local galleon = wc2_color.tc_image("units/transport/transport-galleon.png")
		rows[#rows + 1] = { pick = "gold", name = tostring(_ "Stock up supplies"),
			icon = "misc/blank-hex.png~SCALE(72,72)~BLIT(" .. galleon .. ",0,0)~SCALE(36,36)",
			sub = _ "+70 gold and +1 village",
			detail = ui.bold(_ "Stock up supplies") .. "\n\n" .. tostring(_ "Gives 70 gold and places a village on your keep.") }
	end
	local items = rawget(_G, "wc3") and wc3.items
	for _i, id in ipairs(args.items_available or {}) do
		local item = items and items.get(id)
		if item then
			rows[#rows + 1] = { pick = "item", type = id, name = tostring(item.name), icon = item.image or "items/chest.png",
				sub = items.kind_label(item),
				detail = items.card(item) .. "\n\n" .. ui.color(ui.MUTED, _ "Goes to your stash: equip it from a unit's Items menu.") }
		end
	end
	for _i, id in ipairs(args.heroes_available or {}) do
		local ut = wesnoth.unit_types[id]
		if ut then
			rows[#rows + 1] = { pick = "hero", type = id, name = tostring(ut.name),
				icon = wc2_color.tc_image(ut.image) .. "~SCALE(36,36)",
				sub = string.format(tostring(_ "Level %d hero"), ut.level), detail_type = id }
		end
	end
	for _i, v in ipairs(args.trainings_available or {}) do
		local info = wc2_training.get_trainer(v)
		local grade = wc2_training.get_level(side_num, v)
		local title = stringx.vformat(_ "$name Training", { name = info.name })
		local max_grade = #info.grade - 1
		rows[#rows + 1] = { pick = "training", type = v, name = tostring(title), icon = info.image,
			sub = wc2_training.describe_training_level2(grade, max_grade) .. " → " .. wc2_training.describe_training_level2(grade + 1, max_grade),
			detail = ui.bold(_ "Before:") .. "\n" .. tostring(wc2_training.generate_message(v, grade).message)
				.. "\n\n" .. ui.bold(_ "After:") .. "\n" .. tostring(wc2_training.generate_message(v, grade + 1).message) }
	end
	return rows
end

function wc2_show_invest_dialog_impl(dialog_args)
	local side_num = wesnoth.current.side
	local rows = offers_of(dialog_args, side_num)
	local chosen
	local ctx = { rows = rows }
	local function preshow(dialog)
		local t = string.format(tostring(_ "Invest: pick %d of %d"), dialog_args.pick_number or 1, dialog_args.pick_total or 2)
		if dialog_args.picked_name then
			t = t .. "   " .. ui.small(ui.color(ui.MUTED, string.format(tostring(_ "(you took: %s)"), tostring(dialog_args.picked_name))))
		end
		dialog.title.label = t
		dialog.intro.label = ui.color(ui.MUTED, _ "Pick one offer. Heroes arrive next to your leader, items go to your stash.")
		local list = dialog.offer_list
		ui.fill_list(list, rows, function(row, r)
			row.offer_icon.label = r.icon or "items/chest.png"
			row.offer_text.label = ui.bold(r.name) .. "\n" .. ui.small(ui.color(ui.MUTED, tostring(r.sub or "")))
		end)
		local function update()
			chosen = rows[list.selected_index or 0]
			if chosen and chosen.detail_type and not chosen.detail then chosen.detail = explain.unit_type(chosen.detail_type) end
			ctx.detail = chosen and chosen.detail or ""
			dialog.detail.label = ctx.detail
			dialog.ok.enabled = chosen ~= nil
		end
		list.on_modified = update
		local du = rawget(_G, "wc3") and wc3.dialog_utils
		dialog.status_btn.visible = du and true or false
		dialog.status_btn.on_button_click = function()
			if du then dialog.detail.label = du.build_invest_summary(side_num) end
		end
		ctx.select = function(i) list.selected_index = i; update() end
		if #rows > 0 then list.selected_index = 1 end
		update()
	end
	local d_res = ui.show("invest", ui.layout("invest_dialog.cfg"), preshow, nil, ctx)
	return d_res, chosen and { pick = chosen.pick, type = chosen.type, name = chosen.name } or nil
end

function wc2_show_invest_dialog(args)
	while true do
		local d_res, res = wc2_show_invest_dialog_impl(args)
		if d_res == ui.OK and res then
			return res
		end
	end
end

return wc2_show_invest_dialog
