-- Test: the whole item catalogue. Run by tests/items_catalog.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_items_catalog")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/effects.lua")
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local ids = {}
	for id in pairs(items.catalog()) do ids[#ids + 1] = id end
	table.sort(ids)
	t.note(#ids .. " items")
	t.check(#ids > 400, "the generated catalogue is loaded")

	local function attack(u, name)
		for _, a in ipairs(u.attacks) do if a.name == name then return a end end
	end
	local function res(u, dtype) return 100 - wml.get_child(u.__cfg, "resistance")[dtype] end

	-- 1. every item: described without "Other effect", equipped or used without an error
	local undescribed, failed = {}, {}
	for _, id in ipairs(ids) do
		local item = items.get(id)
		local lines = items.describe(item)
		for _, s in ipairs(items.describe_sets(item)) do
			for _, l in ipairs(s.lines) do lines[#lines + 1] = l end
		end
		for _, l in ipairs(lines) do
			if l.text:find("Other effect", 1, true) then undescribed[#undescribed + 1] = id .. " (" .. l.text .. ")" end
		end
		if #lines == 0 then undescribed[#undescribed + 1] = id .. " (no lines)" end
		local ok, err = pcall(function()
			local u = wesnoth.units.create({ type = "Elvish Captain", side = 1, id = "cat_" .. id })
			u:to_map(5, 5)
			u = wesnoth.units.get("cat_" .. id)
			local reason = items.unusable_reason(u, item)
			if reason then
				t.note(id .. " can't go on the test unit: " .. tostring(reason))
			elseif items.kind(item) == "book" then
				assert(items.use(u, id))
			else
				local targets = items.attune_targets(u, item)
				local done, why = items.equip(u, id, targets and targets[1])
				assert(done, why)
			end
			u = wesnoth.units.get("cat_" .. id)
			local _ = u.__cfg -- the rebuilt unit serialises
			assert(u.max_hitpoints > 0 and #u.attacks > 0, "unit broken")
			u:erase()
		end)
		if not ok then failed[#failed + 1] = id .. ": " .. tostring(err) end
	end
	t.check(#undescribed == 0, #undescribed .. " items with undescribed effects: " .. table.concat(undescribed, "; "))
	t.check(#failed == 0, #failed .. " items failed to equip: " .. table.concat(failed, "; "))

	local function fresh(type_, id)
		local u = wesnoth.units.create({ type = type_, side = 1, id = id })
		u:to_map(6, 6)
		return wesnoth.units.get(id)
	end

	-- 2. magic attacks: `magic` items change spells only, `damage` items everything else
	local mage = fresh("Red Mage", "t_mage")
	local staff, fireball = attack(mage, "staff").damage, attack(mage, "fireball").damage
	t.check(#items.attune_targets(mage, { attune = "ranged" }) == 0, "a spell can't take a ranged weapon item")
	local magic_item, damage_item
	for _, id in ipairs(ids) do
		local it = items.get(id)
		if items.kind(it) == "gear" and not wml.get_child(it, "set_bonus") then
			local only, has_magic, has_dmg = true, false, false
			for eff in wml.child_range(it, "effect") do
				if eff.apply_to == "attack" and eff.wc3_target == "magic" and eff.increase_damage then has_magic = true
				elseif eff.apply_to == "attack" and eff.wc3_target == "nonmagic" and tostring(eff.increase_damage or ""):find("%%") then has_dmg = true
				elseif eff.apply_to == "attack" then only = false end
			end
			if only and has_magic and not has_dmg and not magic_item then magic_item = id end
			if only and has_dmg and not has_magic and not damage_item then damage_item = id end
		end
	end
	t.note("magic item " .. tostring(magic_item) .. ", damage item " .. tostring(damage_item))
	items.equip(mage, magic_item)
	mage = wesnoth.units.get("t_mage")
	t.check(attack(mage, "fireball").damage > fireball and attack(mage, "staff").damage == staff, "magic item: fireball up, staff same")
	mage:erase()
	mage = fresh("Red Mage", "t_mage2")
	items.equip(mage, damage_item)
	mage = wesnoth.units.get("t_mage2")
	t.check(attack(mage, "fireball").damage == fireball and attack(mage, "staff").damage > staff, "damage item: staff up, fireball same")
	mage:erase()

	-- 3. armour, penetrate, merge, set bonus
	local u = fresh("Elvish Captain", "t_set")
	local blade = res(u, "blade")
	t.check(items.equip(u, "cunctators_sword", "sword"), "equip Cunctator's sword")
	u = wesnoth.units.get("t_set")
	t.check(res(u, "blade") > blade, "armour raises blade resistance: " .. blade .. " -> " .. res(u, "blade"))
	t.check(items.equip(u, "cunctators_armour"), "equip Cunctator's armour")
	u = wesnoth.units.get("t_set")
	local sets = 0
	for obj in wml.child_range(wml.get_child(u.__cfg, "modifications"), "object") do
		if obj.wc3_set_bonus then sets = sets + 1 end
	end
	t.check(sets >= 1, "a set bonus object, got " .. sets)
	t.check(attack(u, "sword"):matches({ special_id = "struggle_loti" }) or attack(u, "sword"):matches({ special_id = "struggle" }),
		"the set bonus gives the sword struggle")
	u:erase()

	local pen
	for _, id in ipairs(ids) do
		for eff in wml.child_range(items.get(id), "effect") do
			if not pen and eff.apply_to == "wc3_penetrate" and items.kind(items.get(id)) == "gear" then pen = { id = id, type = eff.type } end
		end
	end
	u = fresh("Elvish Captain", "t_pen")
	items.equip(u, pen.id)
	u = wesnoth.units.get("t_pen")
	t.check(u:matches({ ability = "wc3_penetrate_" .. pen.type }), pen.id .. " gives " .. pen.type .. " penetration")
	t.check(attack(u, "sword"):matches({ special_id = "wc3_penetrator" }), "attacks carry the penetrator marker")
	u:erase()

	-- only the strongest backstab: a backstab weapon item on a unit that already backstabs
	u = fresh("Rogue", "t_stab")
	t.check(items.equip(u, "nightstalker", "dagger"), "equip Nightstalker on the Rogue's dagger")
	local stabs = 0
	for _, s in ipairs(attack(wesnoth.units.get("t_stab"), "dagger").specials) do
		if s[1] == "damage" and tostring(s[2].id):find("backstab") then stabs = stabs + 1 end
	end
	t.check(stabs == 1, "one backstab on the dagger, got " .. stabs)
	local overlays = table.concat(wesnoth.units.get("t_stab").overlays, ",")
	t.check(overlays:find("sword-overlay", 1, true), "weapon item mark on the unit: " .. overlays)
	wesnoth.units.get("t_stab"):erase()

	-- same-id duplicates: the Assassin's Ring on a Rogue (who backstabs already) and a shrine
	-- backstab buff on a Thief each leave one backstab (wc3_tidy_specials)
	local function stab_count(id, name)
		local n = 0
		for _, s in ipairs(attack(wesnoth.units.get(id), name).specials) do
			if s[1] == "damage" and tostring(s[2].id):find("backstab") then n = n + 1 end
		end
		return n
	end
	u = fresh("Rogue", "t_ring")
	t.check(items.equip(u, "assassins_ring"), "equip the Assassin's Ring")
	t.check(stab_count("t_ring", "dagger") == 1, "one backstab with the ring, got " .. stab_count("t_ring", "dagger"))
	wesnoth.units.get("t_ring"):erase()
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local stab_buff
	for _, b in ipairs(config.shrine_buffs) do if b.trait and b.trait.id == "wc3_backstab" then stab_buff = b end end
	if t.check(stab_buff, "the backstab buff exists") then
		u = fresh("Thief", "t_buff")
		u:add_modification("trait", stab_buff.trait)
		t.check(stab_count("t_buff", "dagger") == 1, "one backstab with the buff, got " .. stab_count("t_buff", "dagger"))
		u = wesnoth.units.get("t_buff")
		u:transform(u.type)
		t.check(stab_count("t_buff", "dagger") == 1, "still one after a rebuild")
		wesnoth.units.get("t_buff"):erase()
	end

	-- a LotI book records the advancement its tree needs
	u = fresh("Elvish Captain", "t_book")
	items.use(u, "book_of_magical_swordplay")
	local has = false
	for adv in wml.child_range(wml.get_child(wesnoth.units.get("t_book").__cfg, "modifications"), "advancement") do
		if adv.id == "BoMS" then has = true end
	end
	t.check(has, "the book records advancement BoMS")
	wesnoth.units.get("t_book"):erase()

	u = fresh("Elvish Captain", "t_merge")
	local sword = attack(u, "sword")
	local total = sword.damage * sword.number
	items.equip(u, "dagger_of_surprises", "sword")
	u = wesnoth.units.get("t_merge")
	t.check(attack(u, "sword").number == 1 and attack(u, "sword").damage >= total, "merge: one strike of the total")
	u:erase()

	-- every attack an item or set bonus adds has damage and strikes (Pyromancer's Ring's fireball
	-- once came out 0-4: the port read its damage=11 as a +11% stat)
	local bad = {}
	local function scan_new_attacks(cfg, id)
		for _i, child in ipairs(cfg) do
			if child[1] == "effect" and child[2].apply_to == "new_attack" then
				if (tonumber(child[2].damage) or 0) <= 0 or (tonumber(child[2].number) or 0) <= 0 then bad[#bad + 1] = id end
			elseif type(child[2]) == "table" then scan_new_attacks(child[2], id) end
		end
	end
	for id, item in pairs(items.catalog()) do scan_new_attacks(item, id) end
	table.sort(bad)
	t.check(#bad == 0, "new attacks without damage: " .. table.concat(bad, ", "))

	-- weapons (0.25) reach every non-magic attack of their range, no attack is chosen: a melee
	-- weapon boosts a Spearman's spear and a second melee attack another item added, not a
	-- ranged attack sharing the spear's name; it keeps working when a level-up renames the
	-- attack (Thug's club -> Bandit's mace-spiked); a pre-0.25 weapon tied to one attack is
	-- rebuilt by the save repair
	local melee_item
	for _j, id in ipairs(ids) do
		local it = items.get(id)
		if it.attune == "melee" and not wml.get_child(it, "filter") and not melee_item then
			for eff in wml.child_range(it, "effect") do
				if eff.wc3_target == "attuned" and eff.apply_to == "attack" and tostring(eff.increase_damage or ""):match("^%d+$")
					and not eff.range and not eff.name then melee_item = it end
			end
		end
	end
	local function dmg(u, name, range)
		for _, a in ipairs(u.attacks) do if a.name == name and a.range == range then return a.damage end end
	end
	if t.check(melee_item, "some melee weapon adds flat damage") then
		local twin = fresh("Spearman", "t_twin")
		twin:add_modification("object", { wml.tag.effect { apply_to = "new_attack", name = "spear", description = "thrown spear",
			type = "pierce", range = "ranged", damage = 5, number = 2 } })
		twin:add_modification("object", { wml.tag.effect { apply_to = "new_attack", name = "kick", description = "kick",
			type = "impact", range = "melee", damage = 3, number = 1 } })
		twin = wesnoth.units.get("t_twin")
		local spear, kick, thrown = dmg(twin, "spear", "melee"), dmg(twin, "kick", "melee"), dmg(twin, "spear", "ranged")
		t.check(items.equip(twin, melee_item.id), "equip " .. melee_item.id)
		twin = wesnoth.units.get("t_twin")
		t.check(dmg(twin, "spear", "melee") > spear and dmg(twin, "kick", "melee") > kick,
			melee_item.id .. " boosts every melee attack, including one another item added")
		t.check(dmg(twin, "spear", "ranged") == thrown, melee_item.id .. " leaves the ranged spear alone")
		twin:erase()

		local thug = fresh("Thug", "t_thug")
		items.equip(thug, melee_item.id)
		thug = wesnoth.units.get("t_thug")
		thug:transform("Bandit")
		thug = wesnoth.units.get("t_thug")
		local plain = wesnoth.units.create { type = "Bandit", random_traits = false }
		t.check(#items.equipped(thug) == 1 and dmg(thug, "mace-spiked", "melee") > dmg(plain, "mace-spiked", "melee"),
			"after Thug -> Bandit the weapon boosts the new mace: " .. tostring(dmg(thug, "mace-spiked", "melee"))
			.. " vs " .. tostring(dmg(plain, "mace-spiked", "melee")))
		thug:erase()

		-- a pre-0.25 save: the weapon's object names one attack
		local old = fresh("Spearman", "t_old")
		old:add_modification("object", { wc3_item = melee_item.id, wc3_slot = 1, wc3_attack = "spear",
			wml.tag.effect { apply_to = "attack", name = "spear", increase_damage = 1 } })
		old = wesnoth.units.get("t_old")
		t.check(items.repair_worn(old), "the save repair rebuilds a weapon tied to one attack")
		old = wesnoth.units.get("t_old")
		t.check(items.equipped(old)[1].attack == nil and not items.repair_worn(old), "and does nothing the second time")
		-- 0.28: Jester's Bells worn since before they lost their resistance penalty
		local jester = wesnoth.units.create({ type = "Spearman", side = 1, id = "jester" })
		items.equip(jester, "jesters_bells")
		t.check(not items.repair_worn(jester), "new bells need no repair")
		local blade = jester:resistance_against("blade")
		jester:remove_modifications({ wc3_slot = 1 }, "object")
		jester:add_modification("object", { wc3_item = "jesters_bells", wc3_slot = 1, wml.tag.effect { apply_to = "resistance",
			replace = false, wml.tag.resistance { blade = 20 } } })
		t.check(jester:resistance_against("blade") ~= blade, "old bells weaken")
		t.check(items.repair_worn(jester) and jester:resistance_against("blade") == blade and jester:ability("skirmisher"),
			"the save repair removes the penalty and adds skirmisher")
		old:erase()
	end

	-- cards say what a special or ability does, in numbers (the invest and shop lists show cards)
	local said
	for _j, id in ipairs(ids) do
		local card = tostring(items.card(items.get(id)))
		if card:find("backstab — Offense: ×2 damage", 1, true) then said = id break end
	end
	t.check(said, "an item card explains backstab in numbers")

	-- a book that unlocks upgrades lists them
	local books, bare = 0, {}
	for _j, id in ipairs(ids) do
		local teaches = false
		for eff in wml.child_range(items.get(id), "effect") do teaches = teaches or eff.apply_to == "new_advancement" end
		if teaches then
			books = books + 1
			for _k, s in ipairs(items.book_steps(items.get(id))) do t.note(id .. ": " .. s.text) end
			if #items.book_steps(items.get(id)) == 0 then bare[#bare + 1] = id end
		end
	end
	local bards = items.book_steps(items.get("tome_of_bards_volume_ii"))
	t.check(#bards == 3 and bards[3].after[1] == 1 and bards[3].instead == 2, "the second Tome of Bards: step 3 after 1, instead of 2")
	local study = items.book_steps(items.get("the_fencers_study"))[1]
	t.check(study.times == 5 and study.text == "All melee attacks: +1 damage; Defence +2% on all terrain", "the Fencer's Study: " .. study.text)
	local spells = items.book_steps(items.get("koscheis_journal"))[1].text
	t.check(spells:find("^All fire/cold/arcane ranged attacks: cone") and not spells:find("All cold"), "one line for three damage types: " .. spells)
	t.check(books >= 15 and #bare == 0, books .. " books list their upgrades; without: " .. table.concat(bare, ", "))

	-- Cards up to 0.35.0 gave one number for every strength of an ability or special: the same id with
	-- other numbers must read differently, on items and on every unit type
	local short = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/short.lua")
	local seen, same = {}, {}
	local function scan(cfg)
		for _j, c in ipairs(cfg) do
			local kind = c[1] == "abilities" and "ability" or (c[1] == "specials" or c[1] == "set_specials") and "special"
			if kind then
				for _k, a in ipairs(c[2]) do
					if a[2].id and a[2].name then
						local nums = {}
						for _l, k in ipairs { "value", "add", "sub", "multiply", "damage", "suck", "devastating_blow" } do nums[#nums + 1] = tostring(a[2][k]) end
						nums = table.concat(nums, "|"):gsub("nil", "")
						local key = kind .. ":" .. a[2].id .. " <" .. a[1] .. ">"
						local line = tostring(short.of(kind, a[1], a[2]))
						seen[key] = seen[key] or {}
						if not nums:find("%d") then nums = nil end -- a named part without the numbers
						if nums and seen[key][line] and seen[key][line] ~= nums then same[key .. " " .. line .. " " .. nums .. " / " .. seen[key][line]] = true end
						seen[key][line] = seen[key][line] or nums
					end
				end
			elseif type(c[2]) == "table" then scan(c[2]) end
		end
	end
	for _j, id in ipairs(ids) do scan(items.get(id)) end
	local resists = {}
	for id in pairs(wesnoth.unit_types) do
		local cfg = wesnoth.unit_types[id].__cfg
		scan(cfg)
		if (wml.get_child(cfg, "resistance") or {}).lightning then resists[#resists + 1] = id end
	end
	local list = {}
	for k in pairs(same) do list[#list + 1] = k end
	table.sort(list)
	t.check(#list == 0, "one text for different strengths: " .. table.concat(list, "; "))
	t.check(#resists == 0, "the cards say no unit resists lightning; these do: " .. table.concat(resists, ", "))

	local function card(id) return (tostring(items.card(items.get(id))):gsub("<[^>]*>", "")) end
	local function says(id, text) t.check(card(id):find(text, 1, true), id .. " says '" .. text .. "': " .. card(id)) end
	says("titans_bane", "20% devastating blow — 20% a hit")
	says("draingloves", "When hit: heals 1 HP")
	says("the_searing_ice", "suck 2 — +2 HP")
	says("ice_bow", "slow")
	says("static_cast", "lightning (no unit resists it)")
	says("souldrainer", "-70% damage")
	says("the_overdrawer", "only when attacking")
	says("potion_of_vitality", "Full heal")
	says("melange", "The undead can't use it.")
	local _text, times = card("heathenbasher"):gsub("by day, %-25%% at night", "")
	t.check(times == 1, "Heathenbasher says lawful once, not " .. times .. " times")
end)
