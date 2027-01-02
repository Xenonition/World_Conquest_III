-- Test: what carries over between campaigns. Run by tests/run_start.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_run_start")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/tests/run_setup.lua")()
	local D, P, S, V, R = wc3.doctrines, wc3.profile, wc3.style, wc3.veterans, wc3.run_start
	local vars = wesnoth.sides[1].variables
	local fire = wesnoth.game_events.fire
	local function build(big, small) vars.wc3_doctrine, vars.wc3_tenets = big, small end
	local function split(s) return stringx.split(s or "") end
	S.init() D.init() V.init()
	local flags = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/global_vars.lua")("wc3_profile_test")
	flags.on, flags.off = true, false
	t.check(flags.on == true and flags.off == false and flags.other == nil, "settings on this computer come back")
	flags.on = nil
	t.check(flags.on == nil, "and can be forgotten")
	for i = 1, 4 do P.write(i, { id = "old" .. i }) end

	-- the offer: always the same number, none twice; without runs all random, with runs the best fits are in it
	for seed = 1, 60 do
		local big, small = D.make_offer({}, seed * 7919)
		t.check(#big == 3 and #small == 6, "3 and 6 on offer, got " .. #big .. " and " .. #small)
		local seen = {}
		for _, id in ipairs(big) do t.check(D.get(id).big and not seen[id], "a doctrine, once: " .. id) seen[id] = true end
		for _, id in ipairs(small) do t.check(not D.get(id).big and not seen[id], "a tenet, once: " .. id) seen[id] = true end
		big = table.concat(D.make_offer({ recruits = 250, sites = 200, leader_damage = 20, turns_left = 10 }, seed * 7919), ",")
		t.check(big:find("ranks") and big:find("path"), "the two best fits are offered: " .. big)
	end
	for _, d in ipairs(D.LIST) do
		t.check(wc3.config.style_typical[d.measure], d.id .. " has a behaviour that is counted: " .. tostring(d.measure))
		t.check(filesystem.have_file("images/" .. d.icon) or filesystem.have_file("data/core/images/" .. d.icon)
			or filesystem.have_image and filesystem.have_image(d.icon) or filesystem.have_image == nil, d.id .. " has a picture: " .. d.icon)
	end

	-- scores: 100 is typical, few_* the other way round, map 1 says nothing about recalls
	t.check(S.score("recruits", 22, 1) == 200, "twice the typical recruits scores 200")
	t.check(S.score("few_recruits", 22, 1) == 50, "and 50 as few recruits")
	t.check(S.score("recalls", 0, 1) == nil and S.score("recalls", 2, 2) == 200, "no recalls counted on map 1")
	t.check(S.average({ { sites = 200 }, { sites = 100 }, { sites = 0 } }).sites == 130, "the newest run counts most")
	t.check(S.average({ { sites = 200 } }).sites == 200, "one run counts fully")

	-- unit effects
	local leader = wesnoth.units.find_on_map({ side = 1, canrecruit = true })[1]
	if not leader then
		leader = wesnoth.units.create { type = "Lieutenant", side = 1, id = "boss1", canrecruit = true, random_traits = false }
		leader:to_map(4, 4)
	end
	local lid = leader.id
	local function L() return wesnoth.units.get(lid) end
	wesnoth.units.create({ type = "Troll", side = 2, id = "foe", random_traits = false }):to_map(10, 5)
	local base_moves, base_hp = L().max_moves, L().max_hitpoints
	local function damage(u, foe_attacks)
		local foe = wesnoth.units.get("foe")
		local _, _, a, b = wesnoth.simulate_combat(foe_attacks and foe or u, 1, foe_attacks and u or foe, 1)
		return foe_attacks and b.damage or a.damage
	end
	build(nil, nil)
	local plain, plain_def = damage(L()), damage(L(), true)
	build("march", "vanguard,duelist")
	t.check(D.apply_to_unit(L()), "a unit gets its doctrine")
	t.check(not D.apply_to_unit(L()), "only once")
	t.check(L().max_moves == base_moves + 2 and L().moves == L().max_moves, "+2 moves, got " .. L().max_moves .. " from " .. base_moves)
	t.check(math.abs(L().max_hitpoints - base_hp * 0.8) <= 1, "-20% HP, got " .. L().max_hitpoints .. " from " .. base_hp)
	t.check(math.abs(damage(L()) - plain * 1.15) <= 1.5 and damage(L()) >= plain, "duelist attacks harder: " .. plain .. " -> " .. damage(L()))
	t.check(math.abs(damage(L(), true) - plain_def * 0.85) <= 1 and damage(L(), true) < plain_def,
		"and defends weaker: " .. plain_def .. " -> " .. damage(L(), true))
	build(nil, nil)
	D.apply_to_unit(L())
	t.check(L().max_moves == base_moves and L().max_hitpoints == base_hp and damage(L()) == plain, "gone without a trace")

	wesnoth.units.create({ type = "Spearman", side = 1, id = "sp", random_traits = false }):to_map(6, 6)
	local function sp() return wesnoth.units.get("sp") end
	local xp, hp, dmg = sp().max_experience, sp().max_hitpoints, damage(sp())
	build("few", "guard")
	D.apply_to_unit(sp())
	t.check(math.abs(sp().max_hitpoints - hp * 0.85) <= 1, "a recruit has 15% less HP: " .. sp().max_hitpoints .. " from " .. hp)
	t.check(math.abs(sp().max_experience - xp * 1.1) <= 1, "and needs 10% more XP: " .. sp().max_experience .. " from " .. xp)
	sp():add_modification("trait", wc2_heroes.trait_heroic)
	D.apply_to_unit(sp())
	t.check(sp().max_hitpoints == hp and math.abs(sp().max_experience - xp * 0.8) <= 1, "a hero needs 20% less instead: " .. sp().max_experience)
	build("front", nil)
	D.apply_to_unit(sp()) D.apply_to_unit(L())
	t.check(damage(L()) > plain and damage(sp()) <= dmg, "lead from the front: leader up, others down")

	-- healing, between the two events the engine heals in (the test plays the engine's part)
	local function heal(rested, at_village, engine)
		wesnoth.current.map[{ 6, 6 }] = at_village and "Gg^Vh" or "Gg"
		sp().hitpoints, sp().resting = 10, rested
		fire("side turn")
		local resting = sp().resting
		sp().hitpoints = 10 + engine
		fire("turn refresh")
		return sp().hitpoints - 10, resting
	end
	wesnoth.wml_actions.modify_turns { value = 30, current = 2 }
	if wesnoth.current.turn > 1 then
		build(nil, "camp")
		t.check(heal(true, false, 2) == 4, "campfires: rest heals 4")
		t.check(heal(false, true, 8) == 6, "a village heals 6")
		t.check(heal(true, true, 10) == 10, "both heal 10 as before")
		t.check(heal(false, false, 0) == 0, "nothing without either")
		build(nil, "tally")
		local _, resting = heal(true, false, 0)
		t.check(resting == false, "grim tally: no resting")
	else
		t.check(false, "the healing checks need turn 2")
	end

	-- gold
	build("coffers", nil)
	wesnoth.sides[1].gold = 100
	fire("turn refresh")
	t.check(wesnoth.sides[1].gold == 110, "full coffers pays 10%, got " .. wesnoth.sides[1].gold)
	wesnoth.sides[1].gold = 400
	fire("turn refresh")
	t.check(wesnoth.sides[1].gold == 415, "15 at most, got " .. wesnoth.sides[1].gold)
	build("ranks", "muster")
	wesnoth.sides[1].gold = 100
	fire("recruit", 6, 6)
	t.check(wesnoth.sides[1].gold == 100 + wesnoth.unit_types.Spearman.cost * 25 // 100, "a quarter of the recruit's cost back")
	sp().moves = 3
	fire("turn refresh")
	t.check(sp().moves == 5, "mustering: +2 moves, got " .. sp().moves)
	fire("turn refresh")
	t.check(sp().moves == 5, "once")
	build(nil, "day")
	for _, bonus in ipairs { 25, -25, 0 } do
		wesnoth.wml_actions.replace_schedule { wml.tag.time { id = "t" .. bonus, lawful_bonus = bonus } }
		sp().moves = 4
		fire("turn refresh")
		t.check(sp().moves == 4 + (bonus > 0 and 1 or bonus < 0 and -1 or 0), "daybreak at light " .. bonus .. ": " .. sp().moves)
	end
	build(nil, "tally,raid")
	wesnoth.sides[1].gold = 100
	wesnoth.units.create({ type = "Spearman", side = 1, id = "lost", random_traits = false }):to_map(8, 5)
	wesnoth.wml_actions.kill { id = "lost", fire_event = true, animate = false }
	t.check(wesnoth.sides[1].gold == 104, "grim tally: 4 gold for a lost unit, got " .. wesnoth.sides[1].gold)
	local foe_village = wesnoth.sides[1].gold
	wml.variables.owner_side = 2
	fire("capture", 6, 6)
	t.check(wesnoth.sides[1].gold == foe_village + 5, "land grab: +5, got " .. wesnoth.sides[1].gold - foe_village)
	wml.variables.owner_side = 1
	fire("capture", 10, 5)
	t.check(wesnoth.sides[1].gold == foe_village, "and -5 when an enemy takes one")
	wml.variables.owner_side = nil
	build("path", "nest,company")
	t.check(D.merc_price(1, 40) == 15 and D.shop_hero_price(1, 80) == 100 and D.invest_picks(1) == 1, "prices and picks")
	local income = wesnoth.sides[1].base_income
	wesnoth.sides[1].gold, vars.wc3_doctrine_map = 100, nil
	D.start_map(1) D.start_map(1)
	t.check(wesnoth.sides[1].gold == 140 and wesnoth.sides[1].base_income == income - 2, "nest egg, once a map")
	build(nil, "deadline,haggler")
	t.check(D.shop_discount(1, 10) == 20 and D.shop_discount(1, 9) == -5, "shop discounts add up")

	-- veterans: down to level 1, with what it keeps
	t.check(V.first_form("Royal Guard") == "Spearman", "a Royal Guard was a Spearman, got " .. V.first_form("Royal Guard"))
	t.check(V.first_form("White Mage", "Mage") == "Mage", "the type it joined as")
	build(nil, nil)
	local cap = wesnoth.units.create { type = "Elvish Captain", side = 1, id = "cap", name = "Lin", gender = "female", random_traits = false,
		wml.tag.modifications { wml.tag.trait { id = "strong", male_name = "strong", wml.tag.effect { apply_to = "hitpoints", increase_total = 1 } },
			wml.tag.trait { id = "wc3_trained", description = "+4 HP", wml.tag.effect { apply_to = "hitpoints", increase_total = 4 } } } }
	cap:to_map(7, 5)
	wc3.gacha_hero.apply_bonuses(wesnoth.units.get("cap"), { "1", "12" })
	-- a shrine's bonus as 0.34 saved it, without an id
	wesnoth.units.get("cap"):add_modification("object", { wml.tag.effect(wc3.config.shrine_buffs[4].effect) })
	wc3.items.give(1, "adamant_armor")
	t.check(wc3.items.equip(wesnoth.units.get("cap"), "deathwhirl") ~= nil, "equipped")

	-- the end of a map saves both, and the run's style
	vars.wc3_run = nil
	wml.variables.wc3_mode_doctrines, wml.variables.wc3_mode_heirlooms, wml.variables.wc3_mode_veterans = false, false, false
	P.write(1, {})
	R.open(true) -- everything off: no window
	t.check(vars.wc3_run and vars.wc3_profile and P.read(1).id == vars.wc3_profile, "the run is tied to the player's file")
	t.check(vars.wc3_doctrine == nil, "nothing picked with everything off")
	vars.wc3_style = nil
	S.count(1, "recruits", 30) S.count(1, "sites", 5)
	S.end_map(1)
	R.save(1, true)
	R.save(1, true)
	local p = P.read(1)
	t.check(#P.runs(p) == 1 and P.runs(p)[1].recruits == 272, "one run, however often it is saved: " .. tostring(#P.runs(p) > 0 and P.runs(p)[1].recruits))
	t.check(#split(p.offer_doctrines) == 3 and #split(p.offer_tenets) == 6 and p.offer_doctrines:find("path"), "the next offer is made: " .. tostring(p.offer_doctrines))
	local units, items = V.offers(p)
	t.check(#units == 2 and units[1].name ~= nil and units[1].was == "Elvish Captain" and units[1].type == "Elvish Fighter",
		"units saved, best first, as level 1: " .. #units .. " " .. tostring(units[1] and units[1].type))
	t.check(units[1].buffs == "1,12,4", "with its bonuses, the old kind too: " .. tostring(units[1].buffs))
	table.sort(items)
	t.check(table.concat(items, ",") == "adamant_armor,deathwhirl" or #items == 1, "stash and worn items saved: " .. table.concat(items, ","))

	-- someone else's side never lands in this file
	vars.wc3_profile = "stranger"
	S.end_map(1)
	vars.wc3_run = "another"
	R.save(1, true)
	t.check(#P.runs(P.read(1)) == 1, "a stranger's run isn't saved here")

	-- the next campaign: pick in the window
	wml.variables.wc3_mode_doctrines, wml.variables.wc3_mode_heirlooms, wml.variables.wc3_mode_veterans = true, true, true
	vars.wc3_run, vars.wc3_doctrine_map = nil, nil
	for _, u in ipairs { wesnoth.units.get("cap"), sp() } do u:erase() end
	local stash = #wc3.items.stash(1)
	local offered = P.read(1).offer_doctrines
	t.expect("run", function(_, ctx)
		t.check(#ctx.tabs == 3 and #ctx.tabs[1].rows == 9, "three tabs, nine choices")
		t.check(tostring(ctx.tabs[1].hint):find("based on how you played"), "says what the choices are based on")
		ctx.select(1) ctx.toggle()
		ctx.select(2) ctx.toggle() -- a second doctrine replaces the first
		t.check(ctx.tabs[1].chosen(ctx.tabs[1].rows[2]) and not ctx.tabs[1].chosen(ctx.tabs[1].rows[1]), "one doctrine at a time")
		for i = 4, 6 do ctx.select(i) ctx.toggle() end
		t.check(not ctx.tabs[1].chosen(ctx.tabs[1].rows[4]) and ctx.tabs[1].chosen(ctx.tabs[1].rows[6]), "two tenets at most")
		ctx.select(6) ctx.toggle()
		ctx.tab(2) ctx.select(1) ctx.toggle()
		ctx.tab(3) ctx.select(1) ctx.toggle()
		t.check(ctx.detail:find("Elvish Fighter"), "says what it comes back as: " .. ctx.detail)
		t.check(#ctx.bonuses == 3 and ctx.bonuses[1].on, "its bonuses can be ticked")
		ctx.bonuses[2].set(false)
		return 20 -- WoCopedia
	end)
	local looked = {}
	wc3.catalogue = { show = function(key, _d, _c, side) looked[#looked + 1] = tostring(key) .. "/" .. math.tointeger(side) end }
	t.expect("run", function(_, ctx)
		local row, tab = ctx.selected()
		t.check(tab == 3 and row == 1, "the WoCopedia comes back to the same tab and row, got " .. tab .. " " .. row)
		t.check(ctx.tabs[3].chosen(ctx.tabs[3].rows[1]) and ctx.bonuses[1].on and not ctx.bonuses[2].on, "with the picks and ticks")
		ctx.tab(2)
		return 20
	end)
	t.expect("run", function(_, ctx)
		ctx.tab(1) ctx.select(2)
		return 20
	end)
	t.expect("run", function(_, ctx)
		local row, tab = ctx.selected()
		t.check(tab == 1 and row == 2, "the second row too, got " .. tab .. " " .. row)
		return -1
	end)
	local choose = wc3.run_window.choose
	wc3.run_window.choose = function(args) -- an error in a synced choice only reaches the engine's log
		local ok, res = xpcall(choose, debug.traceback, args)
		t.check(ok, "the window: " .. tostring(res))
		return ok and res or {}
	end
	R.open(true)
	t.check(#looked == 3 and looked[1] == "unit:Elvish Fighter/1" and looked[2]:find("^item:")
		and looked[3] == "doctrine:" .. split(offered)[2] .. "/1", "the WoCopedia opens at the selected row: " .. table.concat(looked, ", "))
	t.check(vars.wc3_doctrine == split(offered)[2], "the doctrine is the side's: " .. tostring(vars.wc3_doctrine))
	t.check(#split(vars.wc3_tenets) == 1, "one tenet: " .. tostring(vars.wc3_tenets))
	t.check(#wc3.items.stash(1) == stash + 1, "the heirloom is in the stash")
	local vet = wesnoth.units.find_on_map { side = 1, type = "Elvish Fighter" }[1]
	if t.check(vet, "the veteran is on the map") then
		t.check(tostring(vet.name) == "Lin" and vet.level == 1, "under its own name")
		t.check(vet.moves == vet.max_moves and vet.hitpoints == vet.max_hitpoints, "ready to go")
		local kept = V.record(vet)
		t.check(kept.buffs == "1,4", "with the bonuses left ticked: " .. kept.buffs)
		t.check(vet:matches { wml.tag.filter_wml { wml.tag.modifications { wml.tag.trait { id = "wc3_trained" } } } }
			and vet:matches { wml.tag.filter_wml { wml.tag.modifications { wml.tag.trait { id = "strong" } } } }
			and vet:matches { wml.tag.filter_wml { wml.tag.modifications { wml.tag.trait { id = "heroic" } } } }, "its traits, training and hero status")
		t.check(#wc3.items.equipped(vet) == 0, "without items")
	end
	t.check(P.read(1).last_doctrine == vars.wc3_doctrine and P.read(1).offer_doctrines == offered, "remembered, and the offer stays")

	-- quit and start again: the same offer, the last picks marked but not chosen
	vars.wc3_run = nil
	t.expect("run", function(_, ctx)
		local marked, chosen = {}, 0
		for _, row in ipairs(ctx.tabs[1].rows) do
			if row.last then marked[#marked + 1] = row.id end
			if ctx.tabs[1].chosen(row) then chosen = chosen + 1 end
		end
		t.check(#marked == 2 and marked[1] == split(offered)[2], "last time's picks are marked: " .. table.concat(marked, ","))
		t.check(chosen == 0, "and nothing is chosen yet, got " .. chosen)
		return -1
	end)
	R.open(true)
	t.check(vars.wc3_doctrine == nil and vars.wc3_tenets == nil, "so nothing is taken without a choice")
end)
