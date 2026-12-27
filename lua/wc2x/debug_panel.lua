-- WC3 Debug Panel — hidden context menu activated via Wocopedia easter egg
-- All state-changing actions go through evaluate_single for MP sync safety.
-- Dialog flow runs on the acting client only; mutations run on both clients.

local _ = wesnoth.textdomain 'wesnoth-wc'

local debug_panel = {}

wc2x_debug_enabled = false

local dbg_counter = 0
local loti_free_craft_sides = {}
local loti_orig_get_counts = nil
local loti_orig_add = nil

---------------------------------------------------------------------------
-- Shared definitions — both clients reference these by index
---------------------------------------------------------------------------
local UPGRADE_IDS = { "castle_hex", "supply_village", "base_income", "quartermaster", "reinforcements", "barracks", "training_ground", "blacksmith" }

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
local function msg(text, acting_side)
	if acting_side and wesnoth.interface.get_viewing_side() ~= acting_side then return end
	wesnoth.interface.add_chat_message("WC3", text)
end

local NO_ACTION = { action = "" }

---------------------------------------------------------------------------
-- Apply action — runs on BOTH clients after sync
---------------------------------------------------------------------------
local function apply_action(data)
	if not data or data.action == "" then return end
	local s = data.acting_side

	if data.action == "gold" then
		wesnoth.sides[data.side].gold = wesnoth.sides[data.side].gold + data.amount
		msg(string.format("+%d gold to side %d", data.amount, data.side), s)

	elseif data.action == "unit_xp" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		unit.experience = unit.experience + data.amount
		msg(string.format("%s +%d XP (%d/%d)", unit.name, data.amount, unit.experience, unit.max_experience), s)
		if unit.experience >= unit.max_experience then
			unit:advance(true, false)
			unit = wesnoth.units.get(data.x, data.y)
			if unit then msg(string.format("  → advanced to %s", unit.type), s) end
		end

	elseif data.action == "unit_xpmod" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		if data.pct == "reset" then
			unit:remove_modifications({ id = "wc3_dbg_xpmod" }, "object")
		else
			unit:add_modification("object", {
				id = "wc3_dbg_xpmod",
				wml.tag.effect { apply_to = "max_experience", increase = data.pct },
			})
		end
		msg(string.format("%s: XP to level %s → %d", unit.name, data.pct, unit.max_experience), s)
		if unit.experience >= unit.max_experience then
			unit:advance(true, false)
		end

	elseif data.action == "unit_maxlevel" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		local safety = 0
		while unit and #unit.advances_to > 0 and safety < 20 do
			unit.experience = unit.max_experience
			unit:advance(true, false)
			unit = wesnoth.units.get(data.x, data.y)
			safety = safety + 1
		end
		if unit then msg(string.format("%s → %s (max level)", unit.name, unit.type), s) end

	elseif data.action == "unit_hp" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		dbg_counter = dbg_counter + 1
		unit:add_modification("object", {
			id = "wc3_dbg_hp_" .. dbg_counter,
			wml.tag.effect { apply_to = "hitpoints", increase_total = data.amount },
		})
		unit.hitpoints = math.min(unit.hitpoints + data.amount, unit.max_hitpoints)
		msg(string.format("%s: +%d HP (%d/%d)", unit.name, data.amount, unit.hitpoints, unit.max_hitpoints), s)

	elseif data.action == "unit_mv" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		dbg_counter = dbg_counter + 1
		unit:add_modification("object", {
			id = "wc3_dbg_mv_" .. dbg_counter,
			wml.tag.effect { apply_to = "movement", increase = data.amount },
		})
		msg(string.format("%s: +%d movement (%d)", unit.name, data.amount, unit.max_moves), s)

	elseif data.action == "unit_heal" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		unit.hitpoints = unit.max_hitpoints
		unit.moves = unit.max_moves
		unit.status.poisoned = false
		unit.status.slowed = false
		msg(string.format("%s fully healed", unit.name), s)

	elseif data.action == "unit_dmg" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		dbg_counter = dbg_counter + 1
		unit:add_modification("object", {
			id = "wc3_dbg_dmg_" .. dbg_counter,
			wml.tag.effect { apply_to = "attack", increase_damage = data.pct },
		})
		msg(string.format("%s: +%s damage", unit.name, data.pct), s)

	elseif data.action == "unit_strikes" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		dbg_counter = dbg_counter + 1
		unit:add_modification("object", {
			id = "wc3_dbg_strikes_" .. dbg_counter,
			wml.tag.effect { apply_to = "attack", increase_attacks = data.amount },
		})
		msg(string.format("%s: +%d strikes", unit.name, data.amount), s)

	elseif data.action == "unit_altdmg" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		unit:add_modification("object", {
			id = "wc3_dbg_dt_" .. data.dtype,
			wml.tag.effect {
				apply_to = "attack",
				wml.tag.set_specials {
					mode = "append",
					wml.tag.damage_type {
						id = "wc3_dbg_alt_" .. data.dtype,
						alternative_type = data.dtype,
					},
				},
			},
		})
		msg(string.format("%s: +%s alternative type", unit.name, data.dtype), s)

	elseif data.action == "unit_buff" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		local buff = wc2x.config.shrine_buffs[data.idx]
		if not buff then return end
		wc2x.gacha_hero.apply_bonuses(unit, { tostring(data.idx) })
		msg(string.format("%s: added %s", unit.name, tostring(buff.name)), s)

	elseif data.action == "unit_upkeep" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		unit.upkeep = data.value
		msg(string.format("%s: upkeep → %s", unit.name, data.value), s)

	elseif data.action == "unit_overlay" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		unit:add_modification("object", {
			id = "wc3_dbg_hero_overlay",
			wml.tag.effect { apply_to = "overlay", add = "misc/hero-icon.png" },
		})
		msg(string.format("%s: hero overlay added", unit.name), s)

	elseif data.action == "upgrade" then
		wc2x.upgrades.purchase(data.side, data.upgrade_id)
		msg(string.format("Granted %s to side %d", data.upgrade_id, data.side), s)

	elseif data.action == "force_tactic" then
		wc2x.ai_director.debug.force(data.side, data.slot, data.tactic)
		msg(string.format("Forced side %d %s → %s", data.side, data.slot, data.tactic), s)

	elseif data.action == "boss_force" then
		wml.variables["wc2x_boss_force"] = data.kind ~= "" and data.kind or nil
		msg("Final boss: " .. (data.kind ~= "" and data.kind or "random"), s)

	elseif data.action == "boss_readout" then
		wesnoth.wml_actions.message { speaker = "narrator", caption = "Boss army scaling", message = wc2x.boss_scaling.readout() }

	elseif data.action == "boss_kills" then
		wml.variables["wc2x_campaign_kills"] = wc2x.boss_scaling.kills() + data.amount
		msg(string.format("Campaign kills: %d", wc2x.boss_scaling.kills()), s)

	elseif data.action == "boss_skip" then
		-- the victory event runs gacha/shop and advances wc2_scenario to 5
		wml.variables["wc2_scenario"] = 4
		wesnoth.wml_actions.endlevel {
			result = "victory",
			carryover_percentage = 0,
			carryover_add = false,
			carryover_report = false,
		}

	elseif data.action == "boss_spawn_now" then
		-- killing every regular enemy leader and commander is the boss trigger in final_boss.lua
		local players = wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1
		local boss_side = wml.variables["wc2x_boss_side"]
		for side_num = players + 1, #wesnoth.sides do
			if side_num ~= boss_side and not wesnoth.sides[side_num].variables["wc2x_is_neutral"] then
				wesnoth.wml_actions.kill { side = side_num, role = "commander", canrecruit = false, animate = false, fire_event = true }
			end
		end
		for side_num = players + 1, #wesnoth.sides do
			if side_num ~= boss_side and not wesnoth.sides[side_num].variables["wc2x_is_neutral"] then
				wesnoth.wml_actions.kill { side = side_num, canrecruit = true, animate = false, fire_event = true }
			end
		end

	elseif data.action == "free_shop" then
		local vars = wesnoth.sides[s].variables
		if vars["wc2x_dbg_free_shop"] then
			vars["wc2x_dbg_free_shop"] = nil
			msg("100% end-of-scenario discount OFF for side " .. s, s)
		else
			vars["wc2x_dbg_free_shop"] = true
			msg("100% end-of-scenario discount ON for side " .. s .. " (gacha + shop)", s)
		end

	elseif data.action == "gacha_pick" then
		local vars = wesnoth.sides[s].variables
		if vars["wc2x_dbg_gacha_pick"] then
			vars["wc2x_dbg_gacha_pick"] = nil
			msg("Gacha pick OFF for side " .. s, s)
		else
			vars["wc2x_dbg_gacha_pick"] = true
			msg("Gacha pick ON for side " .. s .. ": the gacha gets a Pick button for hero and bonuses", s)
		end

	elseif data.action == "item_give" then
		if wc2x.items.get(data.id) then
			wc2x.items.give(data.side, data.id)
			msg(string.format("Gave %s to side %d's stash", tostring(wc2x.items.get(data.id).name), data.side), s)
		end

	elseif data.action == "item_random" then
		local ids = {}
		for id, it in pairs(wc2x.items.catalog()) do
			if (tonumber(it.points) or 0) <= data.max_points then ids[#ids + 1] = id end
		end
		table.sort(ids) -- pairs() order differs between clients
		if #ids > 0 then
			local id = ids[mathx.random(#ids)]
			wc2x.items.give(data.side, id)
			msg(string.format("Gave %s to side %d's stash", tostring(wc2x.items.get(id).name), data.side), s)
		end

	elseif data.action == "item_clear" then
		wesnoth.sides[data.side].variables.wc3_stash = nil
		msg(string.format("Side %d's stash cleared", data.side), s)

	elseif data.action == "item_rebuild" then
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return end
		unit:transform(unit.type)
		wc2x.items.loti_rebuild(unit)
		msg(string.format("%s rebuilt", unit.name), s)

	elseif data.action == "melts_refill" then
		wesnoth.sides[data.side].variables.wc3_melts_left = wc2x.config.blacksmith_melts_per_map
		msg(string.format("Side %d: blacksmith melts refilled", data.side), s)

	elseif data.action == "loti_free_craft" then
		if not loti or not loti.gem then
			msg("LotI Era not loaded — toggle has no effect", s)
			return
		end
		if not loti_orig_get_counts then
			loti_orig_get_counts = loti.gem.get_counts
			loti_orig_add = loti.gem.add
			loti.gem.get_counts = function()
				if loti_free_craft_sides[wesnoth.current.side] then
					local counts = {}
					for _ = 1, #loti.gem.types do table.insert(counts, 999) end
					return counts
				end
				return loti_orig_get_counts()
			end
			loti.gem.add = function(gem, count)
				if loti_free_craft_sides[wesnoth.current.side] then return end
				loti_orig_add(gem, count)
			end
		end
		loti_free_craft_sides[s] = not loti_free_craft_sides[s] or nil
		if loti_free_craft_sides[s] then
			msg("LotI free crafting ON for side " .. s, s)
		else
			msg("LotI free crafting OFF for side " .. s, s)
		end
	end
end

---------------------------------------------------------------------------
-- Dialog (0.21 UI revamp) — runs on the acting client only, inside evaluate_single.
-- Sections on the left, their actions on the right. An action either returns a flat action
-- table (applied on every client by apply_action) or an info text, shown in the output box
-- the next time the panel opens. Follow-up choices use ui.pick.
---------------------------------------------------------------------------
local ui = wesnoth.dofile("./ui/common.lua")

-- Pick one string from a list; returns the index or nil
local function choose(title, list)
	local rows = {}
	for i, s in ipairs(list) do rows[i] = { name = tostring(s), sub = "", icon = "misc/blank-hex.png" } end
	return ui.pick(title, _ "Choose", rows)
end

local function ai_sides()
	local list = {}
	for i = (wml.variables.wc2_player_count or 1) + 1, #wesnoth.sides do
		if wesnoth.sides[i].controller == "ai" then list[#list + 1] = i end
	end
	return list
end

local function pick_ai_side(title)
	local sides = ai_sides()
	local names = {}
	for i, s in ipairs(sides) do names[i] = "Side " .. s end
	local k = choose(title, names)
	return k and sides[k]
end

local function toggle_label(on, text) return text .. (on and ": ON" or ": OFF") end

-- Every section: { name, actions = { { label, run = fn -> action table | { info = text } | nil } } }
function debug_panel.sections(side_num, x, y)
	local unit = x and wesnoth.units.get(x, y)
	local vars = wesnoth.sides[side_num].variables
	local sections = {}
	local function section(name, actions) sections[#sections + 1] = { name = name, actions = actions } end
	local function act(label, data) return { label = label, run = function() return data end } end

	section("Economy", {
		act("Gold +100", { action = "gold", side = side_num, amount = 100 }),
		act("Gold +500", { action = "gold", side = side_num, amount = 500 }),
		{ label = "Grant upgrade...", run = function()
			local k = choose("Grant upgrade to side " .. side_num, UPGRADE_IDS)
			return k and { action = "upgrade", side = side_num, upgrade_id = UPGRADE_IDS[k] }
		end },
		{ label = "View all sides' upgrades", run = function()
			local lines = {}
			for s = 1, (wml.variables.wc2_player_count or 1) do
				lines[#lines + 1] = string.format("<b>Side %d:</b>", s)
				local any = false
				for _i, uid in ipairs(UPGRADE_IDS) do
					local count = wc2x.upgrades.get_count(s, uid)
					if count > 0 then lines[#lines + 1] = string.format("  %s x%d", uid, count); any = true end
				end
				if not any then lines[#lines + 1] = "  (none)" end
			end
			return { info = table.concat(lines, "\n") }
		end },
		act(toggle_label(vars.wc2x_dbg_free_shop, "100% shop and gacha discount"), { action = "free_shop" }),
	})

	if wc2x.items then
		local items = wc2x.items
		local item_actions = {
			{ label = "Give item to stash...", run = function()
				local ids = {}
				for id in pairs(items.catalog()) do ids[#ids + 1] = id end
				table.sort(ids)
				local names = {}
				for i, id in ipairs(ids) do names[i] = tostring(items.get(id).name) end
				local k = choose("Give which item to side " .. side_num .. "?", names)
				return k and { action = "item_give", side = side_num, id = ids[k] }
			end },
			{ label = "Give random item...", run = function()
				local caps = { 15, 30, 45, 60 }
				local names = {}
				for i, c in ipairs(caps) do names[i] = "worth up to " .. c .. " points" end
				local k = choose("Random item for side " .. side_num, names)
				return k and { action = "item_random", side = side_num, max_points = caps[k] }
			end },
			act("Clear stash", { action = "item_clear", side = side_num }),
			act(string.format("Blacksmith: refill melts (now %d)", vars.wc3_melts_left or 0), { action = "melts_refill", side = side_num }),
		}
		if unit then
			item_actions[#item_actions + 1] = act("Re-run item rebuild on " .. tostring(unit.name), { action = "item_rebuild", x = x, y = y })
		end
		section("Items", item_actions)
	end

	if unit then
		local pos = { x = x, y = y }
		local function uact(label, data)
			data.x, data.y = pos.x, pos.y
			return act(label, data)
		end
		section("Unit: " .. tostring(unit.name), {
			uact("+50 XP", { action = "unit_xp", amount = 50 }),
			uact("+100 XP", { action = "unit_xp", amount = 100 }),
			uact("Max level", { action = "unit_maxlevel" }),
			uact("XP to level -25%", { action = "unit_xpmod", pct = "-25%" }),
			uact("XP to level -50%", { action = "unit_xpmod", pct = "-50%" }),
			uact("XP to level +25%", { action = "unit_xpmod", pct = "25%" }),
			uact("Reset XP modifiers", { action = "unit_xpmod", pct = "reset" }),
			uact("+10 max HP", { action = "unit_hp", amount = 10 }),
			uact("+20 max HP", { action = "unit_hp", amount = 20 }),
			uact("+2 movement", { action = "unit_mv", amount = 2 }),
			uact("+4 movement", { action = "unit_mv", amount = 4 }),
			uact("Full heal", { action = "unit_heal" }),
			uact("+10% damage (all attacks)", { action = "unit_dmg", pct = "10%" }),
			uact("+25% damage (all attacks)", { action = "unit_dmg", pct = "25%" }),
			uact("+1 strike (all attacks)", { action = "unit_strikes", amount = 1 }),
			uact("+2 strikes (all attacks)", { action = "unit_strikes", amount = 2 }),
			{ label = "Add alternative damage type...", run = function()
				local types = { "blade", "pierce", "impact", "fire", "cold", "arcane" }
				local k = choose("Add alternative damage type", types)
				return k and { action = "unit_altdmg", x = x, y = y, dtype = types[k] }
			end },
			{ label = "Add trait or ability (buff pool)...", run = function()
				local names = {}
				for i, b in ipairs(wc2x.config.shrine_buffs) do names[i] = tostring(b.name) end
				local k = choose("Add from the buff pool", names)
				return k and { action = "unit_buff", x = x, y = y, idx = k }
			end },
			uact("Upkeep: free", { action = "unit_upkeep", value = "free" }),
			uact("Upkeep: full", { action = "unit_upkeep", value = "full" }),
			uact("Add hero overlay", { action = "unit_overlay" }),
		})
	end

	if wc2x.ai_director and #ai_sides() > 0 then
		local dbg = wc2x.ai_director.debug
		section("AI director", {
			{ label = "View all tactics", run = function() return { info = dbg.get_tactics_text() } end },
			{ label = "View weights...", run = function()
				local s = pick_ai_side("Show weights for")
				return s and { info = dbg.get_weights_text(s) }
			end },
			{ label = "View personality...", run = function()
				local s = pick_ai_side("Show personality for")
				return s and { info = dbg.get_personality_text(s) }
			end },
			{ label = "Force tactic...", run = function()
				local s = pick_ai_side("Force a tactic on")
				if not s then return nil end
				local slots = { "strategic", "opportunistic" }
				local k = choose("Which slot?", slots)
				if not k then return nil end
				local list = dbg.get_tactic_names()[slots[k]]
				local j = #list > 0 and choose("Side " .. s .. " " .. slots[k], list)
				return j and { action = "force_tactic", side = s, slot = slots[k], tactic = list[j] }
			end },
			{ label = "Map labels on/off", run = function() dbg.labels(); return { info = "Map labels toggled." } end },
			{ label = "Unit overlays on/off", run = function() dbg.tactics(); return { info = "Unit overlays toggled." } end },
		})
	end

	local scenario = wml.variables["wc2_scenario"] or 1
	local boss = {
		{ label = "Choose boss (now: " .. (wml.variables["wc2x_boss_force"] or "random") .. ")...", run = function()
			local kinds = { "random", "lich", "usurper", "wyrm" }
			local k = choose("Which boss spawns on scenario 5?", kinds)
			return k and { action = "boss_force", kind = k == 1 and "" or kinds[k] }
		end },
		act("Show army scaling", { action = "boss_readout" }),
		act(string.format("Add 50 campaign kills (now %d)", wc2x.boss_scaling and wc2x.boss_scaling.kills() or 0), { action = "boss_kills", amount = 50 }),
	}
	if scenario < 5 then boss[#boss + 1] = act("Skip to the final scenario (win this one)", { action = "boss_skip" }) end
	if scenario == 5 and not wml.variables["wc2x_boss_id"] then
		boss[#boss + 1] = act("Spawn the boss now (kill all enemy leaders)", { action = "boss_spawn_now" })
	end
	section("Final boss", boss)

	local toggles = {
		act(toggle_label(vars.wc2x_dbg_gacha_pick, "Gacha: edit roll button"), { action = "gacha_pick" }),
	}
	if rawget(_G, "loti") and loti.gem then
		toggles[#toggles + 1] = act(toggle_label(loti_free_craft_sides[side_num], "LotI free crafting"), { action = "loti_free_craft" })
	end
	section("Toggles", toggles)
	return sections
end

-- Shows the panel until the player runs an action or closes it. Returns a flat action table.
local function collect_action(x, y)
	local side_num = wesnoth.current.side
	local output = string.format("Side %d, %d gold", side_num, wesnoth.sides[side_num].gold)
	local sec_i, act_i = 1, 1
	for _round = 1, 100 do
		local sections = debug_panel.sections(side_num, x, y)
		local ctx = { sections = sections }
		local picked
		local ret = ui.show("debug", ui.layout("debug_dialog.cfg"), function(dialog)
			dialog.title.label = "WC3 Debug"
			dialog.note.label = ui.color(ui.RED, "Changes the game for every player. Acts on your side.")
			dialog.output.label = output
			local function fill_actions()
				local sec = sections[dialog.section_list.selected_index or 1]
				ui.fill_list(dialog.action_list, sec and sec.actions or {}, function(row, a) row.action_text.label = a.label end)
				if sec and #sec.actions > 0 then dialog.action_list.selected_index = math.min(act_i, #sec.actions) end
				ctx.actions = sec and sec.actions or {}
			end
			ui.fill_list(dialog.section_list, sections, function(row, sec) row.section_text.label = ui.bold(sec.name) end)
			dialog.section_list.selected_index = math.min(sec_i, #sections)
			dialog.section_list.on_modified = function() act_i = 1; fill_actions() end
			fill_actions()
			ctx.select = function(si, ai)
				dialog.section_list.selected_index = si
				act_i = ai or 1
				fill_actions()
			end
		end, function(dialog)
			sec_i = dialog.section_list.selected_index or 1
			act_i = dialog.action_list.selected_index or 1
			local sec = sections[sec_i]
			picked = sec and sec.actions[act_i]
		end, ctx)
		if ret == 2 then
			wc2x_debug_enabled = false
			msg("Debug menu disabled.")
			return NO_ACTION
		end
		if ret ~= 1 or not picked then return NO_ACTION end
		local data = picked.run()
		if data and data.action then return data end
		output = data and data.info or output
	end
	return NO_ACTION
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------
-- for tests
debug_panel._collect, debug_panel._apply = collect_action, apply_action

function debug_panel.show(x, y)
	local acting_side = wesnoth.current.side
	local res = wesnoth.sync.evaluate_single(_ "Debug Panel", function()
		local data = collect_action(x, y)
		if data.action ~= "" then
			data.acting_side = acting_side
		end
		return data
	end, acting_side)
	apply_action(res)
end

function debug_panel.init(config)
	debug_panel.config = config

	wc2_utils.menu_item {
		id = "9_WC3_Debug_Panel",
		description = "WC3 Debug",
		image = "icons/action/editor-tool-unit_25.png",
		synced = true,
		filter = function()
			return wc2x_debug_enabled == true
		end,
		handler = function(cx)
			debug_panel.show(cx.x1, cx.y1)
		end,
	}
end

return debug_panel
