-- WC3 debug panel: a hidden right-click entry, switched on in the WoCopedia's settings.
-- What it offers is in debug_pages.lua, the dialog in ui/debug.lua; this file applies the actions.
--
-- The dialog runs on the acting player's machine inside evaluate_single and returns a flat action
-- table, which every machine then applies: nothing may be changed from the dialog itself. The panel
-- opens again after each action until it is closed.

local _ = wesnoth.textdomain 'wesnoth-wc'
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")
local dialog = wesnoth.dofile("./ui/debug.lua")
local pages = wesnoth.dofile("./debug_pages.lua")

local debug_panel = {}

wc3_debug_enabled = false

-- What the player last had open; this machine only, never read by apply
local view = {}

-------------------------------------------------------------------------------
-- Actions. Each runs on every machine and returns a line saying what happened.
-------------------------------------------------------------------------------

local actions = {}

local function signed(n) return (n >= 0 and "+" or "") .. n end

-- Everything the panel puts on a unit carries wc3_dbg=yes, so "Undo all" finds it. The ids of
-- panels before 0.30 start with wc3_dbg_.
local function modify(unit, kind, cfg)
	cfg.wc3_dbg = "yes"
	unit:add_modification(kind, cfg)
end

local function effect(unit, id, eff)
	modify(unit, "object", { id = "wc3_dbg_" .. id, wml.tag.effect(eff) })
end

-- Levels a unit up for as long as it has the XP, at most `times`
local function level_up(unit, times)
	local id = unit.id
	for _i = 1, times do
		if not unit or unit.experience < unit.max_experience or #unit.advances_to == 0 then break end
		unit:advance(true, false)
		unit = wesnoth.units.get(id)
	end
	return unit
end

-- Actions on the clicked unit: fn(unit, data) -> text
local function on_unit(name, fn)
	actions[name] = function(data)
		local unit = wesnoth.units.get(data.x, data.y)
		if not unit then return "There is no unit there any more." end
		local label = tostring(unit.name)
		return (label ~= "" and label or tostring(wesnoth.unit_types[unit.type].name)) .. ": " .. fn(unit, data)
	end
end

on_unit("unit_xp", function(unit, data)
	unit.experience = math.max(0, unit.experience + data.amount)
	local before = unit.type
	unit = level_up(unit, 1)
	return string.format("%s XP%s", signed(data.amount), unit and unit.type ~= before and ", now " .. tostring(wesnoth.unit_types[unit.type].name) or "")
end)

on_unit("unit_maxlevel", function(unit)
	local id = unit.id
	for _i = 1, 20 do
		if not unit or #unit.advances_to == 0 then break end
		unit.experience = unit.max_experience
		unit:advance(true, false)
		unit = wesnoth.units.get(id)
	end
	return "now " .. (unit and tostring(wesnoth.unit_types[unit.type].name) or "gone")
end)

on_unit("unit_xpmod", function(unit, data)
	effect(unit, "xpmod", { apply_to = "max_experience", increase = data.amount .. "%" })
	level_up(unit, 1)
	return signed(data.amount) .. "% XP needed to level"
end)

on_unit("unit_hp", function(unit, data)
	-- at least 1 hitpoint left
	local amount = math.max(data.amount, 1 - unit.max_hitpoints)
	effect(unit, "hp", { apply_to = "hitpoints", increase_total = amount })
	unit.hitpoints = math.max(1, math.min(unit.hitpoints + amount, unit.max_hitpoints))
	return string.format("%s max HP (%d/%d)", signed(amount), unit.hitpoints, unit.max_hitpoints)
end)

on_unit("unit_mv", function(unit, data)
	local amount = math.max(data.amount, -unit.max_moves)
	effect(unit, "mv", { apply_to = "movement", increase = amount })
	unit.moves = math.max(0, math.min(unit.moves + amount, unit.max_moves))
	return string.format("%s movement (%d)", signed(amount), unit.max_moves)
end)

on_unit("unit_dmg", function(unit, data)
	effect(unit, "dmg", { apply_to = "attack", increase_damage = data.amount .. "%" })
	return signed(data.amount) .. "% damage"
end)

on_unit("unit_strikes", function(unit, data)
	effect(unit, "strikes", { apply_to = "attack", increase_attacks = data.amount })
	return signed(data.amount) .. " strikes"
end)

on_unit("unit_altdmg", function(unit, data)
	effect(unit, "dt_" .. data.dtype, {
		apply_to = "attack",
		wml.tag.set_specials { mode = "append", wml.tag.damage_type { id = "wc3_dbg_alt_" .. data.dtype, alternative_type = data.dtype } },
	})
	return "attacks also count as " .. data.dtype
end)

on_unit("unit_heal", function(unit)
	unit.hitpoints = math.max(unit.hitpoints, unit.max_hitpoints)
	unit.moves = unit.max_moves
	unit.attacks_left = unit.max_attacks
	unit.status.poisoned = false
	unit.status.slowed = false
	return "healed and rested"
end)

on_unit("unit_buff", function(unit, data)
	local buff = wc3.config.shrine_buffs[data.idx]
	if buff.trait then
		modify(unit, "trait", wml.clone(buff.trait))
	else
		effect(unit, "buff_" .. data.idx, buff.effect)
	end
	return "added " .. tostring(buff.name)
end)

on_unit("unit_upkeep", function(unit, data)
	if unit.variables.wc3_dbg_upkeep == nil then unit.variables.wc3_dbg_upkeep = unit.upkeep end
	unit.upkeep = data.value
	return "upkeep " .. data.value
end)

on_unit("unit_overlay", function(unit)
	effect(unit, "hero_overlay", { apply_to = "overlay", add = "misc/hero-icon.png" })
	return "hero icon added"
end)

on_unit("unit_legendary", function(unit)
	if unit.variables.wc3_legendary then return "is a legend already" end
	local count = wc3.config.legendary_affix_count[wml.variables.wc2_scenario or 1] or 1
	local legend = wc3.legendary.make(unit, count)
	-- enemy leaders are listed in the objectives
	if unit.canrecruit and unit.side > (wml.variables.wc2_player_count or 1) then
		local list = wml.array_access.get("wc3_legends")
		list[#list + 1] = legend
		wml.array_access.set("wc3_legends", list)
	end
	return "now legendary: " .. legend.desc
end)

on_unit("unit_undo", function(unit)
	local id, hp, moves = unit.id, unit.hitpoints, unit.moves
	for _i, kind in ipairs { "object", "trait" } do
		unit:remove_modifications({ wc3_dbg = "yes" }, kind)
		unit:remove_modifications({ glob_on_id = "wc3_dbg_*" }, kind)
	end
	unit = wc3.items.after_rebuild(wesnoth.units.get(id) or unit)
	unit.hitpoints = math.min(hp, unit.max_hitpoints)
	unit.moves = math.min(moves, unit.max_moves)
	if unit.variables.wc3_dbg_upkeep ~= nil then
		unit.upkeep = unit.variables.wc3_dbg_upkeep
		unit.variables.wc3_dbg_upkeep = nil
	end
	return "debug changes removed"
end)

on_unit("unit_strip", function(unit)
	local id, hp = unit.id, unit.hitpoints
	unit:remove_modifications({ glob_on_wc3_item = "*" }, "object")
	unit = wesnoth.units.get(id) or unit
	wc3.items.refresh_sets(unit)
	unit = wc3.items.after_rebuild(wesnoth.units.get(id) or unit)
	unit.hitpoints = math.min(hp, unit.max_hitpoints)
	return "items taken off"
end)

on_unit("item_wear", function(unit, data)
	local items = wc3.items
	local item = items.get(data.id)
	if not item then return "unknown item" end
	local fn = items.kind(item) == "book" and items.use or items.equip
	local ok, reason = fn(unit, data.id)
	return ok and "got " .. tostring(item.name) or tostring(reason)
end)

on_unit("item_rebuild", function(unit)
	wc3.unit_rules.rebuild(unit)
	return "rebuilt"
end)

-- Actions on a side

function actions.gold(data)
	local side = wesnoth.sides[data.side]
	side.gold = side.gold + data.amount
	return string.format("Side %d: %s gold (%d)", data.side, signed(data.amount), side.gold)
end

function actions.upgrade(data)
	local key = "wc3_upgrades." .. data.upgrade_id
	local vars = wesnoth.sides[data.side].variables
	vars[key] = math.max(0, (vars[key] or 0) + data.amount)
	if data.upgrade_id == "quartermaster" then wesnoth.wml_actions.wc2_set_recall_cost {} end
	return string.format("Side %d has %d of that upgrade", data.side, vars[key])
end

local function toggle(data, var, what)
	local vars = wesnoth.sides[data.side].variables
	vars[var] = not vars[var] or nil
	return string.format("Side %d: %s %s", data.side, what, vars[var] and "on" or "off")
end
function actions.free_shop(data) return toggle(data, "wc3_dbg_free_shop", "free shop and gacha") end
function actions.gacha_pick(data) return toggle(data, "wc3_dbg_gacha_pick", "editing gacha rolls") end

local function give(side_num, id)
	wc3.items.give(side_num, id)
	return string.format("Side %d got %s", side_num, tostring(wc3.items.get(id).name))
end

function actions.item_give(data)
	return wc3.items.get(data.id) and give(data.side, data.id) or "unknown item"
end

function actions.item_random(data)
	local ids = {}
	for id, it in pairs(wc3.items.catalog()) do
		if (tonumber(it.points) or 0) <= data.max_points then ids[#ids + 1] = id end
	end
	if #ids == 0 then return "No item is worth that little." end
	byte_order.sort(ids) -- pairs() order differs between clients, and plain sort by locale
	return give(data.side, ids[mathx.random(#ids)])
end

function actions.item_clear(data)
	wesnoth.sides[data.side].variables.wc3_stash = nil
	return string.format("Side %d's stash is empty", data.side)
end

function actions.melts_refill(data)
	wesnoth.sides[data.side].variables.wc3_melts_left = wc3.config.blacksmith_melts_per_map
	return string.format("Side %d: melts refilled", data.side)
end

function actions.item_drop(data)
	if not wc3.items.get(data.id) then return "unknown item" end
	local owner = data.side <= (wml.variables.wc2_player_count or 1) and data.side or nil
	wc3.item_drops.place(data.x, data.y, data.id, owner)
	return tostring(wc3.items.get(data.id).name) .. " lies on the ground"
end

function actions.spawn(data)
	if not wesnoth.unit_types[data.type] then return "unknown unit type" end
	local u = wesnoth.units.create { type = data.type, side = data.side, generate_name = true }
	local x, y = wesnoth.paths.find_vacant_hex(data.x, data.y, u)
	if not x then return "There is no free hex nearby." end
	u:to_map(x, y)
	return string.format("%s placed at %d,%d for side %d", tostring(wesnoth.unit_types[data.type].name), x, y, data.side)
end

-- The AI, the map, the boss

function actions.force_tactic(data)
	wc3.ai_director.debug.force(data.side, data.slot, data.tactic)
	return string.format("Side %d: %s asked for, see the list", data.side, (data.tactic:gsub("_", " ")))
end

function actions.tactic_labels()
	local n = wc3.ai_director.debug.toggle_labels()
	return n and string.format("Tactic labels on (%d units)", n) or "Tactic labels off"
end

function actions.turn(data)
	local last = wesnoth.scenario.turns
	local n = math.max(1, last > 0 and math.min(data.amount, last) or data.amount)
	wesnoth.wml_actions.modify_turns { current = n }
	return "It is now turn " .. n
end

function actions.turn_limit(data)
	local n = math.max(wesnoth.current.turn, wesnoth.scenario.turns + data.amount)
	wesnoth.wml_actions.modify_turns { value = n }
	return "The turn limit is now " .. n
end

function actions.dawnbreakers()
	local n = wc3.dawnbreakers.spawn_wave()
	return n > 0 and n .. " Dawnbreakers arrived" or "No wave: no enemy leader is left to rescue, or no room at the edge"
end

function actions.boss_force(data)
	wml.variables.wc3_boss_force = data.kind ~= "" and data.kind or nil
	return "Final boss: " .. (data.kind ~= "" and data.kind or "random")
end

function actions.boss_kills(data)
	wml.variables.wc3_campaign_kills = math.max(0, wc3.boss_scaling.kills() + data.amount)
	return "Campaign kills: " .. wc3.boss_scaling.kills()
end

function actions.boss_skip()
	-- the victory event runs gacha/shop and advances wc2_scenario to 5
	wml.variables.wc2_scenario = 4
	wesnoth.wml_actions.endlevel { result = "victory", carryover_percentage = 0, carryover_add = false, carryover_report = false }
	return "This map is won"
end

function actions.boss_spawn_now()
	-- killing every regular enemy leader and commander is the boss trigger in final_boss.lua
	local players = wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1
	local boss_side = wml.variables.wc3_boss_side
	for _i, who in ipairs { { role = "commander", canrecruit = false }, { canrecruit = true } } do
		for s = players + 1, #wesnoth.sides do
			if s ~= boss_side and not wesnoth.sides[s].variables.wc3_is_neutral then
				wesnoth.wml_actions.kill { side = s, role = who.role, canrecruit = who.canrecruit, animate = false, fire_event = true }
			end
		end
	end
	return "Every enemy leader is dead"
end

function actions.sync_check()
	view.sync_report = wc3.sync_check.report()
	return "Asked every player"
end

-- these end the map or start a scene: the panel must not open on top
local CLOSES = { boss_skip = true, boss_spawn_now = true }

local function apply_action(data)
	local fn = data and actions[data.action]
	if not fn then return end
	local text = fn(data)
	if data.acting_side and wesnoth.interface.get_viewing_side() ~= data.acting_side then return end
	view.status = text
	wesnoth.interface.add_chat_message("WC3 debug", text)
end

-------------------------------------------------------------------------------
-- The dialog, on the acting player's machine
-------------------------------------------------------------------------------

local function collect_action(x, y)
	view.x, view.y = x, y
	view.side = view.side or wesnoth.current.side
	for _round = 1, 1000 do
		local res = dialog.show(pages.pages(view), view, pages.side_name)
		if type(res) == "table" then return res end
		if res == "off" then wc3_debug_enabled = false end
		if res ~= "again" then break end
	end
	return { action = "" }
end

-- for tests
debug_panel._collect, debug_panel._apply, debug_panel._view = collect_action, apply_action, view

function debug_panel.show(x, y)
	local acting_side = wesnoth.current.side
	view.status, view.sync_report, view.side = nil, nil, nil
	for _round = 1, 1000 do
		local data = wesnoth.sync.evaluate_single(_ "Debug Panel", function()
			local res = collect_action(x, y)
			res.acting_side = acting_side
			return res
		end, function() return { action = "" } end, acting_side)
		if (data.action or "") == "" then return end
		apply_action(data)
		if CLOSES[data.action] then return end
	end
end

function debug_panel.init(config)
	debug_panel.config = config

	wc2_utils.menu_item {
		id = "9_WC3_Debug_Panel",
		description = "WC3 Debug",
		image = "icons/action/editor-tool-unit_25.png",
		synced = true,
		filter = function()
			return wc3_debug_enabled == true
		end,
		handler = function(cx)
			debug_panel.show(cx.x1, cx.y1)
		end,
	}
end

return debug_panel
