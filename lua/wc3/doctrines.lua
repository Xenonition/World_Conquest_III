-- Doctrines and Tenets: a player's build for the whole campaign, picked when map 1 opens (run_start.lua) if the
-- host switched them on. Each shifts how the player's own units and gold work, for better and for worse, and
-- never touches another player's. The offer leans to how the player played their last runs (style.lua).
--
-- The picks are the side variables wc3_doctrine (one id) and wc3_tenets (ids, comma-separated).
-- Unit effects are one [object] with id wc3_doctrine per unit, kept right by doctrines.apply_to_unit, which runs
-- on every placement (unit_rules.lua).

local _ = wesnoth.textdomain 'wesnoth-wc'
local on_event = wesnoth.game_events.add_repeating

local doctrines = {}

-- measure: the behaviour of style.lua that brings it up. Ids are saved: never rename or reuse one.
doctrines.LIST = {
	{ id = "front", big = true, name = _ "Lead from the Front", icon = "attacks/sword-holy.png", measure = "leader_damage",
		gain = _ "Your leader deals 30% more damage.", cost = _ "Your other units deal 10% less damage." },
	{ id = "ranks", big = true, name = _ "Endless Ranks", icon = "attacks/spear-simple.png", measure = "recruits",
		gain = _ "You get 25% of each recruit's cost back.", cost = _ "Your units need 30% more XP to level up." },
	{ id = "few", big = true, name = _ "Chosen Few", icon = "attacks/heater-shield.png", measure = "few_recruits",
		gain = _ "Heroes need 20% less XP to level up.", cost = _ "Recruits have 15% less HP." },
	{ id = "march", big = true, name = _ "Forced March", icon = "icons/boots_elven.png", measure = "turns_left",
		gain = _ "All your units have +1 move.", cost = _ "All your units have 10% less HP." },
	{ id = "coffers", big = true, name = _ "Full Coffers", icon = "items/gold-coins-medium.png", measure = "gold_held",
		gain = _ "Each turn you gain 10% of the gold you hold, up to 15.", cost = _ "Your villages no longer reduce upkeep." },
	{ id = "path", big = true, name = _ "Pathfinder", icon = "icons/letter_and_ale.png", measure = "sites",
		gain = _ "Hoards, shrines and caravans reward you twice. Mercenary camps and trading posts charge you half.",
		cost = _ "You get 1 Invest pick each map instead of 2." },

	{ id = "vanguard", name = _ "Vanguard", icon = "icons/cuirass_muscled.png", measure = "leader_hurt",
		gain = _ "Your leader has +1 move.", cost = _ "Your leader has 10% less HP." },
	{ id = "duelist", name = _ "Duelist", icon = "attacks/saber-human.png", measure = "leader_kills",
		gain = _ "Your leader deals about 15% more damage when attacking.", cost = _ "Your leader deals about 15% less damage when defending." },
	{ id = "muster", name = _ "Mustering", icon = "attacks/pitchfork.png", measure = "recruit_turns",
		gain = _ "Recruits have +2 moves on their first full turn.", cost = _ "Recruits have 5% less HP." },
	{ id = "tally", name = _ "Grim Tally", icon = "icons/skull_ring.png", measure = "losses",
		gain = _ "You get 4 gold for each unit you lose.", cost = _ "Your units don't heal by resting." },
	{ id = "camp", name = _ "Campfires", icon = "attacks/torch.png", measure = "few_losses",
		gain = _ "Resting heals 2 HP more.", cost = _ "Villages heal 2 HP less." },
	{ id = "guard", name = _ "Old Guard", icon = "icons/helmet_corinthian.png", measure = "recalls",
		gain = _ "Recalling a unit costs 5 gold less.", cost = _ "Recruits need 10% more XP to level up." },
	{ id = "day", name = _ "Daybreak", icon = "attacks/lightbeam.png", measure = "day_attacks",
		gain = _ "Your units have +1 move by day.", cost = _ "Your units have -1 move by night." },
	{ id = "deadline", name = _ "Deadline", icon = "icons/key_silver.png", measure = "early_win",
		gain = _ "Winning with 10 or more turns left adds 10% to your shop discount.",
		cost = _ "Winning with fewer makes the shop 15% dearer." },
	{ id = "haggler", name = _ "Haggler", icon = "icons/bag.png", measure = "shop_gold",
		gain = _ "The shop is 10% cheaper.", cost = _ "The shop offers one item, one training and one hero fewer." },
	{ id = "nest", name = _ "Nest Egg", icon = "items/chest-plain-open.png", measure = "gold_end",
		gain = _ "+40 gold at the start of each map.", cost = _ "-2 gold every turn." },
	{ id = "company", name = _ "Free Company", icon = "icons/crossed_sword_and_hammer.png", measure = "mercenaries",
		gain = _ "Mercenaries cost 25% less.", cost = _ "Heroes in the shop cost 25% more." },
	{ id = "raid", name = _ "Land Grab", icon = "icons/coins_copper.png", measure = "village_raids",
		gain = _ "+5 gold for each village you take from an enemy.", cost = _ "-5 gold for each village an enemy takes from you." },
}

local BY_ID = {}
for _i, d in ipairs(doctrines.LIST) do BY_ID[d.id] = d end
function doctrines.get(id) return BY_ID[id] end

-- The ids a side picked, the doctrine first
function doctrines.picked(side_num)
	local vars, list = wesnoth.sides[side_num].variables, {}
	for id in ((vars.wc3_doctrine or "") .. "," .. (vars.wc3_tenets or "")):gmatch("[^,]+") do
		if BY_ID[id] then list[#list + 1] = id end
	end
	return list
end

function doctrines.has(side_num, id)
	if not wesnoth.sides[side_num] then return false end
	for _i, p in ipairs(doctrines.picked(side_num)) do if p == id then return true end end
	return false
end

-- What it gives and costs, for detail panes
function doctrines.text(d, ui)
	return ui.color(ui.GREEN, "+ " .. tostring(d.gain)) .. "\n\n" .. ui.color(ui.RED, "- " .. tostring(d.cost))
end

-------------------------------------------------------------------------------
-- The offer
-------------------------------------------------------------------------------

-- A small number generator of its own: the offer is worked out on one machine only, where the game's synced
-- generator must not be touched. seed: a synced roll.
local function generator(seed)
	local x = seed % 2147483647
	if x == 0 then x = 1 end
	return function(n)
		x = x * 48271 % 2147483647
		return x % n + 1
	end
end

-- averages: behaviour -> score (style.average); empty for a player without runs: then all is random.
function doctrines.make_offer(averages, seed)
	local rnd = generator(seed)
	local function choose(big, counts)
		local pool, fits, offer = {}, {}, {}
		for _i, d in ipairs(doctrines.LIST) do if (d.big or false) == big then pool[#pool + 1] = d.id end end
		for i = #pool, 2, -1 do
			local j = rnd(i)
			pool[i], pool[j] = pool[j], pool[i]
		end
		for i, id in ipairs(pool) do
			local score = averages[BY_ID[id].measure]
			if score then fits[#fits + 1] = { id = id, score = score, i = i } end
		end
		table.sort(fits, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.i < b.i end)
		local taken = {}
		for i = 1, math.min(counts.fit, #fits) do
			offer[#offer + 1] = fits[i].id
			taken[fits[i].id] = true
		end
		for _i, id in ipairs(pool) do
			if #offer >= counts.fit + counts.any then break end
			if not taken[id] then offer[#offer + 1] = id end
		end
		-- in the list's order, so nothing shows which ones came up at random
		local set, sorted = {}, {}
		for _i, id in ipairs(offer) do set[id] = true end
		for _i, d in ipairs(doctrines.LIST) do if set[d.id] then sorted[#sorted + 1] = d.id end end
		return sorted
	end
	return choose(true, wc3.config.doctrine_offers), choose(false, wc3.config.tenet_offers)
end

-- The offer in a player's file, made now if there is none or it doesn't fit this version. Changes p.
function doctrines.offer(p, seed)
	local function read(text, big, counts)
		local list = {}
		for id in tostring(text or ""):gmatch("[^,]+") do
			if BY_ID[id] and (BY_ID[id].big or false) == big then list[#list + 1] = id end
		end
		return #list == counts.fit + counts.any and list or nil
	end
	local big = read(p.offer_doctrines, true, wc3.config.doctrine_offers)
	local small = read(p.offer_tenets, false, wc3.config.tenet_offers)
	if not big or not small then
		big, small = doctrines.make_offer(wc3.style.average(wc3.profile.runs(p)), seed)
		p.offer_doctrines, p.offer_tenets = table.concat(big, ","), table.concat(small, ",")
	end
	return big, small
end

-------------------------------------------------------------------------------
-- Units
-------------------------------------------------------------------------------

local function kind_of(u)
	if u.canrecruit then return "leader" end
	return u:matches { wml.tag.filter_wml { wml.tag.modifications { wml.tag.trait { id = "heroic" } } } } and "hero" or "recruit"
end

local OBJECT = "wc3_doctrine"

-- The effects a unit of this kind gets
function doctrines.unit_effects(side_num, kind)
	local function has(id) return doctrines.has(side_num, id) end
	local leader, hero, recruit = kind == "leader", kind == "hero", kind == "recruit"
	local hp, xp, moves, damage = 0, 0, 0, {}
	if has("ranks") then xp = xp + 30 end
	if has("few") then
		if hero then xp = xp - 20 elseif recruit then hp = hp - 15 end
	end
	if has("march") then moves, hp = moves + 1, hp - 10 end
	if has("vanguard") and leader then moves, hp = moves + 1, hp - 10 end
	if has("duelist") and leader then
		-- the engine drops the fraction here, so 20 and 10 come out at about the 15% it says for a leader's 6-12
		damage[#damage + 1] = wml.tag.damage { id = "wc3_doctrine_duelist_attack", multiply = 1.2, active_on = "offense" }
		damage[#damage + 1] = wml.tag.damage { id = "wc3_doctrine_duelist_defend", multiply = 0.9, active_on = "defense" }
	end
	if has("muster") and recruit then hp = hp - 5 end
	if has("guard") and recruit then xp = xp + 10 end

	local effects = {}
	if hp ~= 0 then effects[#effects + 1] = wml.tag.effect { apply_to = "hitpoints", increase_total = hp .. "%" } end
	if xp ~= 0 then effects[#effects + 1] = wml.tag.effect { apply_to = "max_experience", increase = xp .. "%" } end
	if moves ~= 0 then effects[#effects + 1] = wml.tag.effect { apply_to = "movement", increase = moves } end
	if has("front") then
		effects[#effects + 1] = wml.tag.effect { apply_to = "attack", increase_damage = leader and "30%" or "-10%" }
	end
	if #damage > 0 then effects[#effects + 1] = wml.tag.effect { apply_to = "new_ability", wml.tag.abilities(damage) } end
	return effects
end

-- Gives a player's unit what its side's picks do to it, once. Returns whether anything changed. Synced code only.
function doctrines.apply_to_unit(u)
	if not wc2_scenario.is_human_side(u.side) or u.variables.wc3_is_caravan then return false end
	local picks = doctrines.picked(u.side)
	local mark = #picks > 0 and (table.concat(picks, ",") .. ":" .. kind_of(u)) or nil
	if u.variables.wc3_doctrine_mark == mark then return false end
	local full_hp, full_moves = u.hitpoints >= u.max_hitpoints, u.moves >= u.max_moves
	local id, hp, moves = u.id, u.hitpoints, u.moves
	if u.variables.wc3_doctrine_mark then u:remove_modifications({ id = OBJECT }, "object") end
	if mark then
		local effects = doctrines.unit_effects(u.side, kind_of(u))
		if #effects > 0 then
			effects.id = OBJECT
			u:add_modification("object", effects)
		end
	end
	u = wesnoth.units.get(id) or u
	u.variables.wc3_doctrine_mark = mark
	u.hitpoints = full_hp and u.max_hitpoints or math.min(hp, u.max_hitpoints)
	u.moves = full_moves and u.max_moves or math.min(moves, u.max_moves)
	return true
end

-------------------------------------------------------------------------------
-- Gold and the shop
-------------------------------------------------------------------------------

local function pay(side_num, amount)
	local side = wesnoth.sides[side_num]
	if amount < 0 then amount = math.max(amount, -math.max(side.gold, 0)) end
	side.gold = side.gold + amount
end

-- Percent added to the shop's discount; negative makes it dearer
function doctrines.shop_discount(side_num, turns_left)
	local d = 0
	if doctrines.has(side_num, "haggler") then d = d + 10 end
	if doctrines.has(side_num, "deadline") then
		d = d + (turns_left >= wc3.config.doctrine_deadline_turns and 10 or -15)
	end
	return d
end

function doctrines.fewer_offers(side_num) return doctrines.has(side_num, "haggler") and 1 or 0 end
function doctrines.shop_hero_price(side_num, price)
	return doctrines.has(side_num, "company") and price * 125 // 100 or price
end
function doctrines.merc_price(side_num, price)
	if doctrines.has(side_num, "company") then price = price * 75 // 100 end
	if doctrines.has(side_num, "path") then price = price // 2 end
	return price
end
function doctrines.trade_price(side_num, price) return doctrines.has(side_num, "path") and price // 2 or price end
function doctrines.site_rewards(side_num) return doctrines.has(side_num, "path") and 2 or 1 end
function doctrines.invest_picks(side_num) return doctrines.has(side_num, "path") and 1 or 2 end
function doctrines.recall_discount(side_num) return doctrines.has(side_num, "guard") and 5 or 0 end

-- What a side's picks do when a map starts. Once per map: after the choice on map 1.
function doctrines.start_map(side_num)
	local side = wesnoth.sides[side_num]
	if side.variables.wc3_doctrine_map == wc2_scenario.scenario_num() then return end
	side.variables.wc3_doctrine_map = wc2_scenario.scenario_num()
	if #doctrines.picked(side_num) == 0 then return end
	if doctrines.has(side_num, "coffers") then side.village_support = 0 end
	if doctrines.has(side_num, "nest") then
		pay(side_num, 40)
		side.base_income = side.base_income - 2
	end
	for _i, u in ipairs(wesnoth.units.find_on_map { side = side_num }) do doctrines.apply_to_unit(u) end
	for _i, u in ipairs(wesnoth.units.find_on_recall { side = side_num }) do doctrines.apply_to_unit(u) end
end

-------------------------------------------------------------------------------
-- During play
-------------------------------------------------------------------------------

-- Healing happens between "side turn" and "turn refresh": what the units were like before it.
-- id -> { hp, rested, village }. Never saved: the two events follow each other without a pause.
local before = {}

local function heals_hex(u)
	local info = wesnoth.terrain_types[wesnoth.current.map[{ u.x, u.y }]]
	return info ~= nil and (info.healing or 0) > 0
end

local function before_healing(side_num)
	before = {}
	if wesnoth.current.turn <= 1 then return end
	local tally, camp = doctrines.has(side_num, "tally"), doctrines.has(side_num, "camp")
	if not tally and not camp then return end
	for _i, u in ipairs(wesnoth.units.find_on_map { side = side_num }) do
		if camp and not u.status.poisoned and not u.status.unhealable then
			before[u.id] = { hp = u.hitpoints, rested = u.resting and not tally,
				village = heals_hex(u) and not u:matches { ability_type = "regenerate" } }
		end
		if tally then u.resting = false end
	end
end

-- Resting: 2 HP more. A village that did the healing (8, or 10 with rest): 2 HP less.
local function after_healing()
	for id, b in pairs(before) do
		local u = wesnoth.units.get(id)
		if u then
			local got = u.hitpoints - b.hp
			-- more than a village alone gives: a unit that always heals as if it rested
			local rested = b.rested or (b.village and got > 8)
			local change = rested and 2 or 0
			if b.village and got > 0 and got <= 10 then
				-- against the whole 8, so a unit healed to full only loses what the 2 HP really paid for
				u.hitpoints = math.min(u.max_hitpoints, b.hp + 6 + (rested and 4 or 0))
			elseif change > 0 then
				u.hitpoints = math.max(u.hitpoints, math.min(u.max_hitpoints, u.hitpoints + change))
			end
		end
	end
	before = {}
end

local function first_turn_moves(u)
	if not u.variables.wc3_muster then return end
	u.variables.wc3_muster = nil
	u.moves = u.moves + 2
end

function doctrines.init()
	on_event("start", function()
		if wc2_scenario.scenario_num() == 1 then return end -- run_start.lua, after the choice
		for s = 1, wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1 do doctrines.start_map(s) end
	end)

	on_event("side turn", function()
		local s = wesnoth.current.side
		if wc2_scenario.is_human_side(s) then before_healing(s) end
	end)

	on_event("turn refresh", function()
		local s = wesnoth.current.side
		if not wc2_scenario.is_human_side(s) or #doctrines.picked(s) == 0 then return end
		after_healing()
		if doctrines.has(s, "coffers") and wesnoth.current.turn > 1 then
			pay(s, math.min(15, math.max(wesnoth.sides[s].gold, 0) * 10 // 100))
		end
		local muster, day = doctrines.has(s, "muster"), doctrines.has(s, "day")
		if not muster and not day then return end
		for _i, u in ipairs(wesnoth.units.find_on_map { side = s }) do
			if muster then first_turn_moves(u) end
			if day and u.moves > 0 then
				local light = wesnoth.schedule.get_time_of_day({ u.x, u.y }).lawful_bonus or 0
				if light > 0 then u.moves = u.moves + 1 elseif light < 0 then u.moves = math.max(u.moves - 1, 1) end
			end
		end
	end)

	on_event("recruit", function()
		local ec = wesnoth.current.event_context
		local u = wesnoth.units.get(ec.x1, ec.y1)
		if not u or not wc2_scenario.is_human_side(u.side) then return end
		if doctrines.has(u.side, "ranks") then
			local ut = wesnoth.unit_types[u.type]
			pay(u.side, (ut and ut.cost or 0) * 25 // 100)
		end
		if doctrines.has(u.side, "muster") then u.variables.wc3_muster = true end
	end)

	on_event("die", function()
		local ec = wesnoth.current.event_context
		local u = wesnoth.units.get(ec.x1, ec.y1)
		if u and not u.canrecruit and not u.variables.wc3_is_caravan and wc2_scenario.is_human_side(u.side)
			and doctrines.has(u.side, "tally") then
			pay(u.side, 4)
		end
	end)

	on_event("capture", function()
		local ec = wesnoth.current.event_context
		local u, owner = wesnoth.units.get(ec.x1, ec.y1), wml.variables.owner_side or 0
		if not u or owner == 0 or owner == u.side then return end
		local mine, theirs = wc2_scenario.is_human_side(u.side), wc2_scenario.is_human_side(owner)
		if mine and not theirs and doctrines.has(u.side, "raid") then pay(u.side, 5) end
		if theirs and not mine and doctrines.has(owner, "raid") then pay(owner, -5) end
	end)
end

return doctrines
