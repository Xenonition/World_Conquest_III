-- Test: the unit items dialog, driven through ui.test_hook. Run by tests/ui_unit_items.cfg.
local failures, log_lines = 0, {}
local function note(line)
	log_lines[#log_lines + 1] = line
	wml.variables.wc3_test_log = table.concat(log_lines, "\n")
	wesnoth.wml_actions.set_global_variable { namespace = "wc3_test", from_local = "wc3_test_log",
		to_global = "wc3_ui_unit_items", side = "global", immediate = true }
end
local function check(cond, msg)
	if not cond then failures = failures + 1; note("FAIL: " .. msg) end
	return cond
end

local function run_tests()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local ui = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/common.lua")
	local M = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/unit_items.lua").bind(items)
	if not rawget(_G, "wc2_scenario") then
		rawset(_G, "wc2_scenario", { is_human_side = function(s) return s >= 1 and s <= 2 end })
	end
	items.catalog().test_book = { id = "test_book", name = "Test Book", kind = "book",
		{ "effect", { apply_to = "hitpoints", increase_total = 5 } } }

	local hooks = {}
	local function hook(name, dialog, ctx)
		local h = table.remove(hooks, 1)
		if not check(h, "unexpected dialog " .. name) then return nil end
		check(h.name == name, "expected dialog " .. h.name .. ", got " .. name)
		return h.fn(dialog, ctx)
	end
	ui.test_hook = hook

	wesnoth.units.create({ type = "Elvish Captain", side = 1, random_traits = false, generate_name = false }):to_map(5, 5)
	wesnoth.game_events.fire("unit placed activate")
	local u = wesnoth.units.get(5, 5)
	items.give(1, "lucky_farmers_amulet")
	items.give(1, "deathwhirl")
	items.give(1, "test_book")

	local function find(ctx, id)
		for i, r in ipairs(ctx.shown()) do if r.id == id then return i end end
	end

	-- 1. The dialog shows 4 slot rows (2 open), every attack, the whole stash; equip deathwhirl
	hooks[#hooks + 1] = { name = "unit_items", fn = function(d, ctx)
		check(d.slot_list.item_count == 4, "4 slot rows, got " .. d.slot_list.item_count)
		check(d.attack_list.item_count == #u.attacks, "one row per attack")
		check(d.stash_list.item_count == 3, "3 stash rows, got " .. d.stash_list.item_count)
		ctx.select(find(ctx, "deathwhirl"))
		check(ctx.action == "equip" and ctx.action_label == "Equip", "Equip into a free slot, got " .. ctx.action_label)
		return 1 -- Equip
	end }
	local res = M.choose(u, 1)
	check(res.action == "equip" and res.item == "deathwhirl" and res.attack == nil,
		"equip deathwhirl, no attack asked, got " .. tostring(res.action) .. "/" .. tostring(res.item) .. "/" .. tostring(res.attack))
	check(res.retal == "sword,bow", "both attacks counter-attack by default, got " .. tostring(res.retal))
	check(M.apply(u, 1, res), "equip reopens the dialog")
	u = wesnoth.units.get(5, 5)
	check(#items.equipped(u) == 1, "one item equipped")
	check(#items.stash(1) == 2, "stash down to 2")

	-- 2. Untick the bow: it stops counter-attacking, and keeps that through a rebuild
	hooks[#hooks + 1] = { name = "unit_items", fn = function(_, ctx)
		for _, r in ipairs(ctx.retal_rows) do if r.name == "bow" then r.on = false end end
		return ui.CANCEL
	end }
	res = M.choose(u, 1)
	check(res.action == "close" and res.retal == "sword", "close with bow off, got " .. tostring(res.retal))
	check(not M.apply(u, 1, res), "close does not reopen")
	local function bow_weight(unit)
		for _, a in ipairs(unit.attacks) do if a.name == "bow" then return a.defense_weight end end
	end
	u = wesnoth.units.get(5, 5)
	check(bow_weight(u) == 0, "bow defense_weight 0, got " .. tostring(bow_weight(u)))
	u:transform(u.type)
	check(bow_weight(wesnoth.units.get(5, 5)) == 0, "bow stays off after rebuild")
	check(items.retaliation_off(u).bow, "retaliation_off reports bow")
	items.set_retaliation(u, { sword = true, bow = true })
	check(bow_weight(wesnoth.units.get(5, 5)) == 1, "bow back on")

	-- 3. A book: Use applies it with no slot
	local hp = u.max_hitpoints
	hooks[#hooks + 1] = { name = "unit_items", fn = function(_, ctx)
		ctx.select(find(ctx, "test_book"))
		check(ctx.action == "use", "the button uses a book")
		return 1
	end }
	res = M.choose(u, 1)
	check(res.action == "use" and res.item == "test_book", "use the book")
	M.apply(u, 1, res)
	u = wesnoth.units.get(5, 5)
	check(u.max_hitpoints == hp + 5, "book +5 HP, got " .. (u.max_hitpoints - hp))
	check(#items.equipped(u) == 1, "book took no slot")

	-- 4. Filter: Weapons hides the amulet; Send it to side 2 through the follow-up pick
	hooks[#hooks + 1] = { name = "unit_items", fn = function(d, ctx)
		d.filter.selected_index = 3 -- Gear
		ctx.refresh()
		check(#ctx.shown() == 1 and ctx.shown()[1].id == "lucky_farmers_amulet", "Gear filter shows only the amulet")
		d.stash_list.selected_index = 1
		return 3 -- Send
	end }
	hooks[#hooks + 1] = { name = "pick", fn = function(_, ctx)
		check(#ctx.rows == 1 and ctx.rows[1].to == 2, "one send target: side 2")
		return ui.OK
	end }
	res = M.choose(u, 1)
	check(res.action == "send" and res.to == 2, "send to side 2")
	M.apply(u, 1, res)
	check(#items.stash(1) == 0 and #items.stash(2) == 1, "amulet moved to side 2's stash")

	-- 5. Full unit: equipping replaces the item in the selected slot
	items.give(1, "lucky_farmers_amulet")
	items.give(1, "lucky_farmers_amulet")
	hooks[#hooks + 1] = { name = "unit_items", fn = function() return 1 end }
	M.apply(u, 1, M.choose(u, 1))
	u = wesnoth.units.get(5, 5)
	check(#items.equipped(u) == 2, "two items on a level 2 unit")
	hooks[#hooks + 1] = { name = "unit_items", fn = function(_, ctx)
		check(ctx.action_label:find("Replace " .. tostring(items.get("lucky_farmers_amulet").name), 1, true),
			"the button names the item it replaces: " .. ctx.action_label)
		-- the equipped card: the amulet (slot 2) is most like the selected amulet; clicking slot 1 wins
		check(ctx.equipped == "lucky_farmers_amulet", "compares with the similar equipped item: " .. tostring(ctx.equipped))
		ctx.select_slot(1)
		ctx.select(1)
		check(ctx.equipped == "deathwhirl", "a clicked slot stays selected")
		ctx.select_slot(4)
		check(ctx.equipped == nil and ctx.action == nil, "a locked slot can't be replaced")
		ctx.select_slot(1)
		return 1
	end }
	res = M.choose(u, 1)
	check(res.slot == 1, "replace slot 1")
	M.apply(u, 1, res)
	u = wesnoth.units.get(5, 5)
	local worn = {}
	for _, e in ipairs(items.equipped(u)) do worn[e.slot] = e.id end
	check(worn[1] == "lucky_farmers_amulet" and worn[2] == "lucky_farmers_amulet", "slot 1 was replaced")

	-- the right-click menu handler itself (regression: its loop variable once hid gettext `_`)
	local handler
	local saved_utils = rawget(_G, "wc2_utils")
	rawset(_G, "wc2_utils", { menu_item = function(cfg) handler = cfg.handler end })
	M.register(items)
	rawset(_G, "wc2_utils", saved_utils)
	hooks[#hooks + 1] = { name = "unit_items", fn = function() return ui.CANCEL end }
	local hok, herr = pcall(handler, { x1 = 5, y1 = 5 })
	check(hok, "Items... menu handler runs: " .. tostring(herr))
	check(#hooks == 0, "every expected dialog appeared")
end

local ok, err = pcall(run_tests)
check(ok, "Lua error: " .. tostring(err))
note(failures == 0 and "all checks passed" or (failures .. " checks failed"))
wesnoth.wml_actions.set_global_variable { namespace = "wc3_test", from_local = "wc3_test_log",
	to_global = "wc3_ui_unit_items", side = "global", immediate = true }
wesnoth.wml_actions.endlevel { test_result = failures == 0 and "pass" or "fail", linger_mode = true }
