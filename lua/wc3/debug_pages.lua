-- What the debug panel offers (lua/wc3/debug_panel.lua applies it, lua/wc3/ui/debug.lua shows it).
--
-- pages(view) returns { { id, name, menu, side, rows = { row, ... } }, ... }
--   view: { side = the side to act on, x, y = the clicked hex }
--   menu: which filter the page shows ("items", "buffs", "levels") or nil
--   side: true if the page acts on the chosen side
--   row:  { key, name, sub, icon, detail = text or function, kind, points, amount, amount_label,
--           buttons = { { label, run = function(amount) -> action or nil, why = why it's off }, ... } }
-- An action is a flat table (numbers, strings, booleans): it is sent to every player's machine.
-- Building the pages changes nothing in the game. Local display only, so plain sorting is fine.

local ui = wesnoth.dofile("./ui/common.lua")
local explain = wesnoth.dofile("./ui/explain.lua")
local kind_of = wesnoth.dofile("./ui/gacha_debug.lua").kind_of

local M = {}

local BLANK = "misc/blank-hex.png"
local NO_UNIT = "Right-click a unit and open the panel there to use this."

local function player_count() return wml.variables.wc2_player_count or 1 end
local function on_off(v) return v and ui.color(ui.GREEN, "ON") or ui.color(ui.MUTED, "off") end

-- A button that always sends the same action
local function btn(label, action, why) return { label = label, why = why, run = function() return action end } end

-- Rows for a value that takes an amount: Add and Remove
local function plus_minus(action, why)
	local function signed(sign)
		return function(amount)
			local a = { amount = sign * amount }
			for k, v in pairs(action) do a[k] = v end
			return amount ~= 0 and a or nil
		end
	end
	return { { label = "Add", run = signed(1), why = why }, { label = "Remove", run = signed(-1), why = why } }
end

function M.side_name(s)
	local side = wesnoth.sides[s]
	local v = side.variables
	local who = s <= player_count() and tostring(side.side_name or "")
		or v.wc3_is_neutral and "neutral" or v.wc3_is_dawnbreaker and "Dawnbreakers"
		or s == wml.variables.wc3_boss_side and "boss" or "enemy"
	return string.format("Side %d%s", s, who ~= "" and " (" .. who .. ")" or "")
end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------

local function item_rows(view, unit)
	local items = wc3.items
	local rows = {}
	local full = unit and #items.equipped(unit) >= items.slots(unit)
	for id, item in pairs(items.catalog()) do
		local kind = items.kind(item)
		local points = tonumber(item.points) or 0
		-- worked out when the row is selected: 479 of these at once would be slow
		local function wear()
			local book = kind == "book"
			local reason = not unit and NO_UNIT or items.unusable_reason(unit, item)
				or (not book and full and "All slots are full. Take the unit's items off first (page Unit).") or nil
			return { label = book and "Use on unit" or "Equip on unit", why = reason and tostring(reason),
				run = function() return { action = "item_wear", id = id, x = view.x, y = view.y } end }
		end
		rows[#rows + 1] = {
			key = id, name = tostring(item.name), icon = item.image, points = points,
			kind = kind == "weapon" and (item.attune == "melee" and 2 or item.attune == "ranged" and 3 or 4)
				or kind == "gear" and 5 or 6,
			sub = string.format("%.1f points", points),
			detail = function()
				local price = wc3.item_drops and string.format(", %d gold in the shop", wc3.item_drops.price(item)) or ""
				return items.card(item, unit and items.unusable_reason(unit, item))
					.. "\n\n" .. ui.color(ui.MUTED, string.format("%.1f points%s\nid: %s", points, price, id))
			end,
			buttons = function()
				return {
					btn("Give to stash", { action = "item_give", side = view.side, id = id },
						view.side > player_count() and "Only players have a stash." or nil),
					wear(),
					btn("Drop on this hex", { action = "item_drop", side = view.side, id = id, x = view.x, y = view.y }),
				}
			end,
		}
	end
	return rows
end

-------------------------------------------------------------------------------
-- The clicked unit
-------------------------------------------------------------------------------

local DAMAGE_TYPES = { "blade", "pierce", "impact", "fire", "cold", "arcane" }

local function unit_rows(view, unit)
	local card = explain.unit(unit)
	local worn = {}
	for _i, e in ipairs(wc3.items.equipped(unit)) do
		local item = wc3.items.get(e.id)
		worn[#worn + 1] = tostring(item and item.name or e.id)
	end
	card = string.format("%s\n\nXP %d/%d, upkeep %s\nItems: %s", card, unit.experience, unit.max_experience,
		tostring(unit.upkeep), #worn > 0 and table.concat(worn, ", ") or "none")
	local rows = {}
	local function row(key, name, sub, what, buttons, amount, amount_label)
		rows[#rows + 1] = { key = key, name = name, sub = sub, icon = BLANK, buttons = buttons, amount = amount,
			amount_label = amount_label, detail = ui.color(ui.GOLD, what) .. "\n\n" .. card }
	end
	local function act(action, more)
		local a = { action = action, x = view.x, y = view.y }
		for k, v in pairs(more or {}) do a[k] = v end
		return a
	end
	row("xp", "Experience", string.format("%d/%d", unit.experience, unit.max_experience),
		"Give or take XP. Reaching the maximum levels the unit up at once.", plus_minus(act("unit_xp")), 50, "XP")
	row("hp", "Max hitpoints", string.format("%d/%d", unit.hitpoints, unit.max_hitpoints),
		"More or fewer hitpoints.", plus_minus(act("unit_hp")), 10, "HP")
	row("mv", "Movement", tostring(unit.max_moves), "More or fewer moves per turn.", plus_minus(act("unit_mv")), 2, "moves")
	row("dmg", "Damage", nil, "Damage of every attack, in percent.", plus_minus(act("unit_dmg")), 25, "%")
	row("strikes", "Strikes", nil, "Strikes of every attack.", plus_minus(act("unit_strikes")), 1, "strikes")
	row("xpmod", "XP needed to level", tostring(unit.max_experience), "How much XP the next level takes, in percent.",
		plus_minus(act("unit_xpmod")), 25, "%")
	row("heal", "Heal and rest", nil, "Full hitpoints, moves and attacks; no poison or slow.", { btn("Heal", act("unit_heal")) })
	row("max", "Highest level", "level " .. unit.level, "Levels the unit up until it has nothing left to become.",
		{ btn("Level up fully", act("unit_maxlevel")) })
	local types = {}
	for i, t in ipairs(DAMAGE_TYPES) do types[i] = { name = t, icon = "attacks/blank-attack.png" } end
	row("alt", "Second damage type", nil, "Every attack also counts as this type; the better one is used.", { { label = "Choose...", run = function()
		local k = ui.pick("Second damage type", "Add", types)
		return k and act("unit_altdmg", { dtype = DAMAGE_TYPES[k] })
	end } })
	row("upkeep", "Upkeep", tostring(unit.upkeep), "Whether the unit costs upkeep.",
		{ btn("Free", act("unit_upkeep", { value = "free" })), btn("Full", act("unit_upkeep", { value = "full" })) })
	row("hero", "Hero icon", nil, "Puts the hero icon on the unit's picture. Looks only.", { btn("Add", act("unit_overlay")) })
	row("strip", "Items worn", tostring(#worn), "Destroys everything the unit wears. Books already read stay.",
		{ btn("Take all off", act("unit_strip"), #worn == 0 and "It wears nothing." or nil) })
	row("rebuild", "Rebuild", nil, "Builds the unit again from its type, traits and items, as a level-up or a load does. "
		.. "Its stats should not change; if they do, that's a bug.", { btn("Rebuild", act("item_rebuild")) })
	row("legend", "Legendary", unit.variables.wc3_legendary and "yes" or "no",
		"Makes it a legend, as enemy leaders are from map 2: more HP, damage and moves, plus random affixes. Can't be undone.",
		{ btn("Make legendary", act("unit_legendary"), unit.variables.wc3_legendary and "It already is one." or nil) })
	row("undo", "Undo all debug changes", nil, "Removes the stats, buffs, damage types and hero icon added from this panel and puts "
		.. "the upkeep back. Experience, levels, items and legendary stay.", { btn("Undo all", act("unit_undo")) })
	return rows
end

local BUFF_KIND = { stats = 2, resists = 3, abilities = 4, attacks = 5 }

local function buff_rows(view, unit)
	local rows = {}
	for i, b in ipairs(wc3.config.shrine_buffs) do
		rows[i] = {
			key = i, name = tostring(b.name), icon = BLANK, kind = BUFF_KIND[kind_of(b)], order = i,
			detail = function() return explain.buff(b, wc3.items, unit and explain.overlap(b, unit)) end,
			buttons = { btn("Add to unit", { action = "unit_buff", x = view.x, y = view.y, idx = i }, not unit and NO_UNIT or nil) },
		}
	end
	return rows
end

-------------------------------------------------------------------------------
-- The side: gold, stash, upgrades
-------------------------------------------------------------------------------

local function side_rows(view)
	local s = view.side
	local side = wesnoth.sides[s]
	local vars = side.variables
	local no_player = s > player_count() and "Only for player sides." or nil
	local stash = wc3.items.stash(s)
	local names = {}
	for i, id in ipairs(stash) do names[i] = tostring((wc3.items.get(id) or {}).name or id) end
	local stash_text = #names > 0 and "\n\nStash: " .. table.concat(names, ", ") or "\n\nThe stash is empty."
	return {
		{ key = "gold", name = "Gold", sub = tostring(side.gold), icon = "items/gold-coins-small.png", amount = 100, amount_label = "gold",
			detail = "Give or take gold.", buttons = plus_minus({ action = "gold", side = s }) },
		{ key = "random", name = "Random item", icon = "items/chest.png", amount = 30, amount_label = "points at most",
			detail = "One item to the stash, any kind, worth at most this many points." .. stash_text,
			buttons = { { label = "Give", why = no_player, run = function(n) return { action = "item_random", side = s, max_points = n } end } } },
		{ key = "clear", name = "Empty the stash", sub = #stash .. " items", icon = "items/chest-open.png",
			detail = "Destroys every item in the stash. Items units wear stay." .. stash_text,
			buttons = { btn("Empty", { action = "item_clear", side = s }, no_player or #stash == 0 and "It is empty." or nil) } },
		{ key = "melts", name = "Blacksmith melts", sub = (vars.wc3_melts_left or 0) .. " left", icon = "items/anvil.png",
			detail = "Back to a full map's worth of melts.",
			buttons = { btn("Refill", { action = "melts_refill", side = s }, no_player) } },
		{ key = "free", name = "Free shop and gacha", sub = on_off(vars.wc3_dbg_free_shop), icon = "items/gold-coins-small.png",
			detail = "100% off in the shop and the gacha between maps, for this side.",
			buttons = { btn(vars.wc3_dbg_free_shop and "Turn off" or "Turn on", { action = "free_shop", side = s }, no_player) } },
		{ key = "gacha", name = "Edit gacha rolls", sub = on_off(vars.wc3_dbg_gacha_pick), icon = "items/altar.png",
			detail = "Adds a \"Debug: edit roll...\" button to this side's gacha, to choose the hero and its bonuses.",
			buttons = { btn(vars.wc3_dbg_gacha_pick and "Turn off" or "Turn on", { action = "gacha_pick", side = s }, no_player) } },
	}
end

local function upgrade_rows(view)
	local rows = {}
	local no_player = view.side > player_count() and "Only for player sides." or nil
	for i, u in ipairs(wc3.shop.build_upgrade_list(view.side)) do
		local owners = {}
		for s = 1, player_count() do owners[s] = string.format("%s: %d", M.side_name(s), wc3.upgrades.get_count(s, u.id)) end
		rows[i] = {
			key = u.id, name = tostring(u.name), icon = u.icon, sub = "has " .. u.owned, order = i,
			detail = string.format("%s\n%s\n\n%s\n\nNext one costs %d gold.\n%s", ui.bold(u.name), tostring(u.detail),
				table.concat(owners, "\n"), u.price, ui.color(ui.MUTED, "Quartermaster works at once, the others from the next map.")),
			buttons = {
				btn("Add", { action = "upgrade", side = view.side, upgrade_id = u.id, amount = 1 }, no_player or u.sold and "It can be had only once." or nil),
				btn("Remove", { action = "upgrade", side = view.side, upgrade_id = u.id, amount = -1 }, no_player or u.owned == 0 and "It has none." or nil),
			},
		}
	end
	return rows
end

-------------------------------------------------------------------------------
-- AI, spawning, the map, the boss, sync
-------------------------------------------------------------------------------

local function ai_rows()
	local dbg = wc3.ai_director.debug
	local rows = {}
	local function force(s, slot)
		return function()
			local names = dbg.get_tactic_names()[slot]
			local list = {}
			for i, n in ipairs(names) do list[i] = { name = (n:gsub("_", " ")), icon = BLANK } end
			local k = ui.pick(string.format("Side %d: %s tactic", s, slot), "Force", list)
			return k and { action = "force_tactic", side = s, slot = slot, tactic = names[k] }
		end
	end
	for s = player_count() + 1, #wesnoth.sides do
		local side = wesnoth.sides[s]
		if side.controller == "ai" then
			local leader = wesnoth.units.find_on_map { side = s, canrecruit = true }[1]
			local tactics = dbg.tactics_of(s)
			local why = not leader and "It has no leader." or nil
			rows[#rows + 1] = {
				key = s, name = M.side_name(s), icon = leader and wesnoth.unit_types[leader.type].image or BLANK, order = s,
				sub = string.format("%d gold, %d units, %d villages\n%s / %s", side.gold, #wesnoth.units.find_on_map { side = s },
					side.num_villages, tactics.strategic, tactics.opportunistic),
				detail = function()
					return string.format("%s\nArmy tactic: %s\nSmall raid: %s\nLeader guard: %d units\n\n%s\n\n%s",
						ui.bold(M.side_name(s) .. (leader and ", " .. tostring(leader.name) or "")),
						tactics.strategic, tactics.opportunistic, tactics.guards, dbg.get_weights_text(s), dbg.get_personality_text(s))
				end,
				buttons = { { label = "Army tactic...", run = force(s, "strategic"), why = why },
					{ label = "Small raid...", run = force(s, "opportunistic"), why = why } },
			}
		end
	end
	local on = dbg.labels_on()
	rows[#rows + 1] = {
		key = "labels", name = "Tactic labels on the map", sub = on_off(on), icon = BLANK, order = 1000,
		detail = "Writes each AI unit's job (its tactic, or leader guard) on its hex, updated when a player's turn starts. Every player sees them.",
		buttons = { btn(on and "Turn off" or "Turn on", { action = "tactic_labels" }) },
	}
	return rows
end

local function spawn_rows(view)
	local rows = {}
	for lv = 0, 6 do
		for _i, id in ipairs(wc3.unit_pool.get(lv)) do
			local ut = wesnoth.unit_types[id]
			rows[#rows + 1] = {
				key = id, name = tostring(ut.name), icon = ut.image, kind = lv + 2, sub = "level " .. lv, points = lv,
				detail = function() return explain.unit_type(id) .. "\n\n" .. ui.color(ui.MUTED, "id: " .. id) end,
				buttons = { btn("Place here", { action = "spawn", side = view.side, type = id, x = view.x, y = view.y }) },
			}
		end
	end
	return rows
end

local function drop_table()
	local lines, turns = {}, wesnoth.scenario.turns
	local now = wesnoth.current.turn
	for t = 1, turns > 0 and turns or 30 do
		if t == now or t % 5 == 0 or t == 1 then
			local text = string.format("Turn %d: %d%%", t, wc3.item_drops.drop_chance(t))
			lines[#lines + 1] = t == now and ui.bold(text .. "  (now)") or text
		end
	end
	return table.concat(lines, "\n")
end

local function map_rows()
	local turn, last = wesnoth.current.turn, wesnoth.scenario.turns
	local start = wc3.dawnbreakers.start_turn()
	return {
		{ key = "turn", name = "Turn number", sub = string.format("%d of %s", turn, last > 0 and last or "no limit"), icon = BLANK, amount = turn, amount_label = "turn",
			detail = "Jumps to this turn number. The turns between are not played: no income, no waves, nothing they would have started.",
			buttons = { { label = "Set", run = function(n) return { action = "turn", amount = n } end } } },
		{ key = "limit", name = "Turn limit", sub = last > 0 and tostring(last) or "none", icon = BLANK, amount = 5, amount_label = "turns",
			detail = "More or fewer turns for this map. Also moves the Dawnbreakers' first turn, which is a share of the limit.",
			buttons = plus_minus({ action = "turn_limit" }, last <= 0 and "This map has no turn limit." or nil) },
		{ key = "dawn", name = "Dawnbreakers", sub = "first on turn " .. start, icon = BLANK,
			detail = string.format("A wave now, for the enemy side with the fewest villages. Players hold %d%% of the villages, which sets its size.\n\nThe normal waves: turn %d, then every %d turns.",
				wc3.dawnbreakers.player_village_pct(), start, wc3.config.dawnbreakers_interval),
			buttons = { btn("Send a wave", { action = "dawnbreakers" }) } },
		{ key = "drops", name = "Item drop chance", sub = wc3.item_drops.drop_chance(turn) .. "% now", icon = "items/chest.png",
			detail = function() return "Chance that a slain enemy with an item drops it:\n\n" .. drop_table() end, buttons = {} },
	}
end

local function boss_rows()
	local scenario = wml.variables.wc2_scenario or 1
	local forced = wml.variables.wc3_boss_force or "random"
	local kinds = { "random", "lich", "usurper", "wyrm" }
	local list = {}
	for i, k in ipairs(kinds) do list[i] = { name = k, icon = BLANK } end
	local function readout() return wc3.boss_scaling.readout() end
	return {
		{ key = "army", name = "Army size", icon = BLANK, sub = nil, detail = readout, buttons = {} },
		{ key = "kills", name = "Campaign kills", sub = tostring(wc3.boss_scaling.kills()), icon = BLANK, amount = 50, amount_label = "kills",
			detail = readout, buttons = plus_minus({ action = "boss_kills" }) },
		{ key = "which", name = "Which boss", sub = forced, icon = BLANK, detail = "The boss that comes on the last map.",
			buttons = { { label = "Choose...", run = function()
				local k = ui.pick("Which boss?", "Choose", list)
				return k and { action = "boss_force", kind = k == 1 and "" or kinds[k] }
			end } } },
		{ key = "skip", name = "Go to the last map", sub = "now map " .. scenario, icon = BLANK,
			detail = "Wins this map; the shop and gacha follow, then the last map.",
			buttons = { btn("Win and skip", { action = "boss_skip" }, scenario >= 5 and "This is the last map." or nil) } },
		{ key = "bring", name = "Bring the boss now", icon = BLANK,
			detail = "Kills every enemy leader, which is what calls the boss. It lands on its next turn.",
			buttons = { btn("Bring it", { action = "boss_spawn_now" }, scenario ~= 5 and "Only on the last map."
				or (wml.variables.wc3_boss_id or wml.variables.wc3_boss_pending) and "It is here or on its way." or nil) } },
	}
end

local function sync_rows(view)
	local mine = wc3.sync_check.mine()
	return { { key = "sync", name = "Compare all players", sub = "you: " .. mine.version, icon = BLANK,
		detail = (view.sync_report or "Asks every player's game for its mod version, item data, rules and unit list and says who differs from you.")
			.. "\n\n" .. ui.color(ui.MUTED, "The same check runs by itself on every player's turn and writes in the chat when something differs."),
		buttons = { btn("Check now", { action = "sync_check" }) } } }
end

-------------------------------------------------------------------------------

function M.pages(view)
	local unit = view.x and wesnoth.units.get(view.x, view.y)
	local pages = {}
	-- rows are built when the page is opened
	local function page(id, name, menu, build, side)
		local rows
		pages[#pages + 1] = { id = id, name = name, menu = menu, side = side,
			rows = function() rows = rows or build(view, unit) return rows end }
	end
	page("items", "Items", "items", item_rows, true)
	if unit then page("unit", "Unit: " .. tostring(unit.name ~= "" and unit.name or wesnoth.unit_types[unit.type].name), nil, unit_rows) end
	page("buffs", "Buffs", "buffs", buff_rows)
	page("side", "Gold and stash", nil, side_rows, true)
	page("upgrades", "Upgrades", nil, upgrade_rows, true)
	page("spawn", "Place a unit", "levels", spawn_rows, true)
	page("ai", "Enemy AI", nil, ai_rows)
	page("map", "Turns and events", nil, map_rows)
	page("boss", "Final boss", nil, boss_rows)
	page("sync", "Sync check", nil, sync_rows)
	return pages
end

return M
