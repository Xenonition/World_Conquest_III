-- "Prepare your run" (gui/run_dialog.cfg): one tab per mechanic that carries over between campaigns. Local:
-- shows the window to one player and returns their picks (lua/wc3/run_start.lua applies them on every machine).
--
-- To add a mechanic: another entry in `tabs` below. rows: { id, name, sub, icon, icon_name }; detail(row): the
-- text on the right; key(row): its WoCopedia entry; toggle(row) picks it or puts it back; chosen(row);
-- summary(): its line at the bottom; hint: the line under the tabs; empty: what to say without rows. bonuses(row) (optional): a tick list below
-- the text, { name, on, set(on) -> what it is now }.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")
local explain = wesnoth.dofile("./explain.lua")

local window = {}

local function type_name(id) return tostring(wesnoth.unit_types[id] and wesnoth.unit_types[id].name or id) end

local function doctrine_tab(offer)
	local D, config = wc3.doctrines, wc3.config
	local picked = {} -- ids, oldest first
	local rows = {}
	for _i, list in ipairs { offer.big, offer.small } do
		for _j, id in ipairs(list) do
			local d = D.get(id)
			rows[#rows + 1] = { id = id, name = d.name, icon = d.icon, big = d.big or false,
				sub = d.big and _ "Doctrine" or _ "Tenet" }
		end
	end
	local function most(big) return (big and config.doctrine_offers or config.tenet_offers).pick end
	local function of(big)
		local list = {}
		for _i, id in ipairs(picked) do if (D.get(id).big or false) == big then list[#list + 1] = id end end
		return list
	end
	local tab = { id = "doctrines", label = _ "Doctrines", rows = rows,
		hint = string.format(tostring(_ "Pick %d Doctrine and up to %d Tenets for the whole campaign. The choices are based on how you played your last runs."),
			most(true), most(false)) }
	function tab.chosen(row)
		for _i, id in ipairs(picked) do if id == row.id then return true end end
		return false
	end
	function tab.toggle(row)
		for i, id in ipairs(picked) do
			if id == row.id then table.remove(picked, i) return end
		end
		-- one too many: the oldest of its kind goes
		local same = of(row.big)
		if #same >= most(row.big) then
			for i, id in ipairs(picked) do if id == same[1] then table.remove(picked, i) break end end
		end
		picked[#picked + 1] = row.id
	end
	function tab.detail(row) return D.text(D.get(row.id), ui) end
	function tab.key(row) return "doctrine:" .. row.id end
	function tab.summary()
		local names = {}
		for _i, big in ipairs { true, false } do
			for _j, id in ipairs(of(big)) do names[#names + 1] = tostring(D.get(id).name) end
		end
		return #names > 0 and table.concat(names, ", ") or tostring(_ "none")
	end
	function tab.result(res)
		res.doctrine, res.tenets = table.concat(of(true), ","), table.concat(of(false), ",")
	end
	-- the last build is only marked: a new campaign is a new choice
	for id in tostring(offer.last or ""):gmatch("[^,]+") do
		for _i, row in ipairs(rows) do if row.id == id then row.last = true end end
	end
	return tab
end

-- A tab where one row or none is picked
local function single(tab)
	local picked
	function tab.chosen(row) return picked == row end
	function tab.toggle(row) if picked == row then picked = nil else picked = row end end
	function tab.summary() return picked and tostring(picked.name) or tostring(_ "none") end
	function tab.picked() return picked end
	return tab
end

local function heirloom_tab(ids)
	local rows = {}
	for _i, id in ipairs(ids) do
		local item = wc3.items.get(id)
		rows[#rows + 1] = { id = id, name = item.name, sub = wc3.items.kind_label(item), icon = item.image or "items/chest.png" }
	end
	local tab = single { id = "heirloom", label = _ "Heirloom", rows = rows,
		hint = _ "Bring one item from your last run. It goes to your stash.",
		empty = _ "Nothing here yet. Win a map, and the items you have then are offered in your next campaign." }
	function tab.detail(row) return wc3.items.card(wc3.items.get(row.id), nil, true) end
	function tab.key(row) return "item:" .. row.id end
	function tab.result(res) res.item = tab.picked() and tab.picked().id or nil end
	return tab
end

local function veteran_tab(units, side_num)
	local rows, most = {}, wc3.config.veteran_bonuses
	for _i, rec in ipairs(units) do
		local buffs, keep = wc3.veterans.buffs(rec), {}
		for i = 1, #buffs do keep[i] = i <= most end
		local ut = wesnoth.unit_types[rec.was] or wesnoth.unit_types[rec.type]
		local name = tostring(rec.name or "")
		rows[#rows + 1] = { rec = rec, buffs = buffs, keep = keep, name = name ~= "" and name or type_name(rec.was),
			sub = string.format(tostring(_ "Level %d %s"), rec.level or 1, type_name(rec.was)), icon = ut.image }
	end
	local tab = single { id = "veteran", label = _ "Veteran", rows = rows,
		hint = _ "Bring one survivor of your last run. It joins next to your leader.",
		empty = _ "Nobody here yet. Win a map, and the units alive then are offered in your next campaign." }
	local function kept(row)
		local list = {}
		for i, n in ipairs(row.buffs) do if row.keep[i] then list[#list + 1] = n end end
		return list
	end
	function tab.detail(row)
		if not row.text then
			local traits, trained = {}, nil
			for trait in wml.child_range(row.rec, "trait") do
				if trait.id == "wc3_trained" then trained = tostring(trait.description or "")
				else
					local name = tostring(row.rec.gender == "female" and trait.female_name or trait.male_name or trait.name or "")
					if name ~= "" then traits[#traits + 1] = name end
				end
			end
			local ut = wesnoth.unit_types[row.rec.type]
			local lines = { "<big>" .. ui.bold(string.format(tostring(_ "Comes back as %s, level %d"), type_name(row.rec.type), ut.level)) .. "</big>" }
			if #traits > 0 then lines[#lines + 1] = ui.color(ui.GREEN, _ "Keeps its traits:") .. " " .. table.concat(traits, ", ") end
			if trained and trained ~= "" then
				lines[#lines + 1] = ui.color(ui.GREEN, _ "Keeps its training:") .. " " .. (trained:gsub("\n", ", "))
			end
			lines[#lines + 1] = ui.color(ui.RED, _ "Leaves behind:") .. " " .. tostring(_ "its levels, advancements and items")
			local ok, u = pcall(wc3.veterans.create, row.rec, side_num, {})
			if ok and u then lines[#lines + 1] = "\n" .. explain.unit(u, true) end
			row.text = table.concat(lines, "\n")
		end
		return row.text
	end
	function tab.key(row) return "unit:" .. row.rec.type end -- the type it comes back as
	function tab.bonuses(row)
		local list = {}
		for i, n in ipairs(row.buffs) do
			list[i] = { name = wc3.config.shrine_buffs[n].name, on = row.keep[i], set = function(on)
				if on and #kept(row) >= most then on = false end
				row.keep[i] = on
				return on
			end }
		end
		return list, string.format(tostring(_ "Its shrine and Build a Hero bonuses: tick up to %d to keep"), most)
	end
	function tab.result(res)
		local row = tab.picked()
		if row then res.unit, res.buffs = row.rec, kept(row) end
	end
	return tab
end

-- args: side, doctrines = { big, small, last }, items = { ids }, units = { records }; a missing one has no tab.
-- Returns { doctrine, tenets, item, unit, buffs }.
function window.choose(args)
	local tabs = {}
	if args.doctrines then tabs[#tabs + 1] = doctrine_tab(args.doctrines) end
	if args.items then tabs[#tabs + 1] = heirloom_tab(args.items) end
	if args.units then tabs[#tabs + 1] = veteran_tab(args.units, args.side) end

	local current, selected = 1, 1 -- kept, like the picks, when the window opens again
	local ctx = { tabs = tabs }
	local function preshow(dialog)
		local list = dialog.pick_list
		dialog.title.label = _ "Prepare your run"

		local function show_detail()
			local tab = tabs[current]
			selected = list.selected_index or 1
			local row = tab.rows[selected]
			dialog.choose_btn.visible = row and "visible" or "hidden"
			local bonuses, header = {}, nil
			if row and tab.bonuses then bonuses, header = tab.bonuses(row) end
			dialog.full_box.visible = #bonuses == 0
			dialog.detail_box.visible = #bonuses > 0
			dialog.bonus_box.visible = #bonuses > 0
			dialog.bonus_label.visible = #bonuses > 0
			if not row then
				dialog.detail_icon.label, dialog.detail_name.label = "", ""
				dialog.detail_full.label = ui.color(ui.MUTED, tab.empty or "")
				return
			end
			local text = tab.detail(row)
			ctx.detail, ctx.bonuses = text, bonuses
			dialog.detail_icon.label = row.icon
			dialog.detail_name.label = "<big>" .. ui.bold(row.name) .. "</big>\n" .. ui.color(ui.MUTED, row.sub)
			dialog[#bonuses > 0 and "detail" or "detail_full"].label = text
			if #bonuses > 0 then
				dialog.bonus_label.label = ui.color(ui.GOLD, header)
				ui.fill_list(dialog.bonus_list, bonuses, function(w, b)
					w.bonus_toggle.selected = b.on
					w.bonus_text.label = tostring(b.name)
					w.bonus_toggle.on_modified = function() w.bonus_toggle.selected = b.set(w.bonus_toggle.selected) end
				end)
			end
			dialog.choose_btn.label = tab.chosen(row) and _ "Put back" or _ "Choose"
		end

		local function fill(keep)
			local tab = tabs[current]
			dialog.hint.label = ui.color(ui.MUTED, tab.hint)
			ui.fill_list(list, tab.rows, function(w, row)
				local on = tab.chosen(row)
				w.pick_icon.label = ui.icon(row.icon)
				w.pick_text.label = (on and ui.color(ui.GOLD, ui.bold(row.name)) or ui.bold(row.name)) .. "\n"
					.. ui.small(ui.color(ui.MUTED, row.sub))
				w.pick_mark.label = on and ui.color(ui.GOLD, _ "Chosen") or row.last and ui.color(ui.MUTED, _ "Last time") or ""
			end)
			if #tab.rows > 0 then list.selected_index = keep or 1 end
			local lines = {}
			for _i, t2 in ipairs(tabs) do lines[#lines + 1] = ui.color(ui.GOLD, tostring(t2.label) .. ":") .. " " .. t2.summary() end
			ctx.summary = table.concat(lines, "\n")
			dialog.summary.label = ctx.summary
			show_detail()
		end

		local function toggle()
			local i = list.selected_index
			local row = tabs[current].rows[i or 0]
			if not row then return end
			tabs[current].toggle(row)
			fill(i)
		end

		ui.fill_list(dialog.tab_list, tabs, function(w, tab) w.tab_text.label = ui.bold(tab.label) end)
		dialog.tab_list.selected_index = current
		dialog.tab_list.on_modified = function() current = dialog.tab_list.selected_index or 1; fill() end
		list.on_modified = show_detail
		dialog.choose_btn.on_button_click = toggle
		fill(selected)

		ctx.toggle = toggle
		ctx.select = function(i) list.selected_index = i; show_detail() end
		ctx.tab = function(i) current = i; dialog.tab_list.selected_index = i; fill() end
	end
	ctx.selected = function() return selected, current end
	ui.show_with_wocopedia("run", ui.layout("run_dialog.cfg"), preshow, ctx, args.side, function()
		local tab = tabs[current]
		local row = tab.rows[selected]
		return row and tab.key(row)
	end)

	local res = {}
	for _i, tab in ipairs(tabs) do tab.result(res) end
	return res
end

return window
