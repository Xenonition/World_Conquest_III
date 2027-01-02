local _ = wesnoth.textdomain 'wesnoth-wc'

local ui = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/common.lua")
local explain = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/explain.lua")

-- The invest dialog (gui/invest_dialog.cfg): one list of offers (supplies, items, heroes, training), the
-- selected one explained on the right. All picks are made here (0.35.1; one window per pick before), each of a
-- different kind. Local; invest.lua runs it inside evaluate_single. Returns the picks in the order chosen:
-- { { pick = "gold"|"item"|"hero"|"training", type = }, ... }.
-- dialog_args: items_available (item ids), heroes_available (type ids), trainings_available (trainer
-- indices), gold_available, picks (how many to take).
local function offers_of(args, side_num)
	local rows = {}
	if args.gold_available then
		local galleon = wc2_color.tc_image("units/transport/transport-galleon.png")
		rows[#rows + 1] = { pick = "gold", name = tostring(_ "Stock up supplies"),
			icon = "misc/blank-hex.png~SCALE(72,72)~BLIT(" .. galleon .. ",0,0)",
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
				icon = wc2_color.tc_image(ut.image),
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

function wc2_show_invest_dialog(args)
	local side_num = wesnoth.current.side
	local rows = offers_of(args, side_num)
	local kinds, kind_count = {}, 0
	for _i, r in ipairs(rows) do
		if not kinds[r.pick] then kinds[r.pick], kind_count = true, kind_count + 1 end
	end
	local need = math.min(args.picks or 2, kind_count)
	local picked = {} -- rows, oldest first
	local selected = 1 -- kept when the window opens again
	local ctx = { rows = rows, picked = picked, need = need }

	local function chosen(r)
		for i, p in ipairs(picked) do if p == r then return i end end
	end
	-- picks a row or puts it back; it replaces the pick of its own kind, else, one too many, the oldest
	local function toggle(r)
		local at = chosen(r)
		if at then table.remove(picked, at) return end
		for i, p in ipairs(picked) do if p.pick == r.pick then at = i end end
		if not at and #picked >= need then at = 1 end
		if at then table.remove(picked, at) end
		picked[#picked + 1] = r
	end

	local function preshow(dialog)
		local list = dialog.offer_list
		dialog.title.label = _ "Invest"
		dialog.intro.label = ui.color(ui.MUTED, need == 1 and _ "Choose one offer."
			or string.format(tostring(_ "Choose %d offers of different kinds: supplies, an item, a hero or a training."), need))
		ui.fill_list(list, rows, function(row, r)
			row.offer_icon.label = ui.icon(r.icon)
			row.offer_text.label = ui.bold(r.name) .. "\n" .. ui.small(ui.color(ui.MUTED, tostring(r.sub or "")))
		end)
		-- the rows are changed in place: filling the list again would scroll it back to the top
		local function show_picks()
			for i, r in ipairs(rows) do list[i].offer_mark.label = chosen(r) and ui.color(ui.GOLD, _ "Chosen") or "" end
			local names = {}
			for i, r in ipairs(picked) do names[i] = r.name end
			ctx.summary = ui.color(ui.GOLD, string.format(tostring(_ "Chosen %d of %d:"), #picked, need)) .. " "
				.. (#names > 0 and table.concat(names, ", ") or tostring(_ "none"))
			dialog.summary.label = ctx.summary
			dialog.ok.enabled = #picked == need
		end
		local function show_detail()
			selected = list.selected_index or 1
			local r = rows[selected]
			if r and r.detail_type and not r.detail then r.detail = explain.unit_type(r.detail_type) end
			ctx.detail = r and r.detail or ""
			dialog.detail.label = ctx.detail
			dialog.choose_btn.enabled = r ~= nil
			dialog.choose_btn.label = r and chosen(r) and _ "Put back" or _ "Choose"
		end
		list.on_modified = show_detail
		dialog.choose_btn.on_button_click = function()
			local r = rows[list.selected_index or 0]
			if not r then return end
			toggle(r)
			show_picks()
			show_detail()
		end
		local du = rawget(_G, "wc3") and wc3.dialog_utils
		dialog.status_btn.visible = du and true or false
		dialog.status_btn.on_button_click = function()
			if du then dialog.detail.label = du.build_invest_summary(side_num) end
		end
		ctx.select = function(i) list.selected_index = i; show_detail() end
		ctx.toggle = function(i) ctx.select(i); toggle(rows[i]); show_picks(); show_detail() end
		if #rows > 0 then list.selected_index = selected end
		show_picks()
		show_detail()
	end

	local KEY = { item = "item:", hero = "unit:", training = "training:" }
	local function wocopedia_key()
		local r = rows[selected]
		return r and KEY[r.pick] and KEY[r.pick] .. r.type
	end
	local function army_item()
		local r, coming = rows[selected], {}
		for _i, p in ipairs(picked) do if p.pick == "item" then coming[#coming + 1] = p.type end end
		return r and r.pick == "item" and wc3.items.get(r.type) or nil, coming
	end
	ctx.selected = function() return selected end

	-- Escape can't skip it: it opens again with the picks made so far
	repeat
		local ret = ui.show_with_wocopedia("invest", ui.layout("invest_dialog.cfg"), preshow, ctx, side_num, wocopedia_key,
			army_item)
	until ret == ui.OK and #picked == need

	local res = {}
	for i, r in ipairs(picked) do res[i] = { pick = r.pick, type = r.type } end
	return res
end

return wc2_show_invest_dialog
