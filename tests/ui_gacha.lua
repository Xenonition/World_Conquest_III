-- Test: gacha dialog plus the debug editor. Run by tests/ui_gacha.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_gacha")

t.run(function()
	local wc3 = t.stub("wc3", {})
	wc3.config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	wc3.dialog_utils = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/dialog_utils.lua")
	local pools = { [1] = { "Spearman", "Elvish Fighter" }, [2] = { "Swordsman", "Elvish Captain" } }
	wc3.unit_pool = {
		get = function(lv) return pools[lv] or {} end,
		level_range_for_scenario = function() return 1, 1 end,
		pick_random = function() return "Spearman" end,
	}
	t.stub("wc2_scenario", { scenario_num = function() return 1 end,
		experience_penalty = function() return wml.tag.effect { apply_to = "max_experience", increase = "0%" } end })
	t.stub("wc2_heroes", { generate_traits = function() return {} end,
		hero_overlay_object = function() return wml.tag.object {} end })
	wc3.poi = { buff_is_redundant = function() return false end }
	local gacha = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/gacha_hero.lua")
	local debug = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/gacha_debug.lua")
	local pool = wc3.config.shrine_buffs
	wesnoth.sides[1].gold = 300
	wesnoth.sides[1].variables.wc3_dbg_gacha_pick = true

	-- every rollable buff is filed under one of the four filters
	local kinds = {}
	for _, b in ipairs(pool) do kinds[debug.kind_of(b)] = (kinds[debug.kind_of(b)] or 0) + 1 end
	t.note(string.format("buff kinds: stats=%d resists=%d abilities=%d attacks=%d",
		kinds.stats or 0, kinds.resists or 0, kinds.abilities or 0, kinds.attacks or 0))
	t.check((kinds.abilities or 0) > 0 and (kinds.attacks or 0) > 0 and (kinds.resists or 0) > 0, "every filter has buffs")

	-- a bonus giving what the hero already has is noted; the hero row is the unit without bonuses
	local explain = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/explain.lua")
	local whelp = wesnoth.units.create { type = "Troll Whelp", random_traits = false }
	local regen
	for _, b in ipairs(pool) do if b.name == "Ability: Regenerates" then regen = b end end
	if t.check(regen and explain.overlap(regen, whelp)[1] == "regenerates", "regenerates on a troll is an overlap") then
		t.check(explain.buff(regen, nil, explain.overlap(regen, whelp)):find("already has regenerates", 1, true),
			"its card notes the troll already regenerates")
	end
	t.check(#explain.overlap(regen, wesnoth.units.create { type = "Spearman", random_traits = false }) == 0,
		"no overlap on a unit without it")

	t.expect("gacha", function(_, ctx)
		local ht = ctx.state()
		t.check(ht == "Spearman", "rolled the stubbed hero, got " .. tostring(ht))
		-- the list explains the hero, its bonuses and what its specials do
		-- rows: the hero, then one per bonus; nothing else, so no description shows twice
		t.check(#ctx.parts == 1 + #select(2, ctx.state()), "one row for the hero and one per bonus, got " .. #ctx.parts)
		for i, p in ipairs(ctx.parts) do
			local sub = tostring(p.sub)
			t.check(i == 1 and sub == "The hero" or i > 1 and sub:find("^Bonus"), "row " .. i .. " is " .. sub)
		end
		ctx.select(1)
		local hero = ctx.detail
		t.check(hero:find("first strike", 1, true) and hero:find("Strikes first", 1, true),
			"the hero row explains the Spearman's own first strike: " .. hero)
		return 2 -- Debug: edit roll
	end)
	t.expect("gacha_debug", function(_, ctx)
		t.check(#ctx.types == 2, "level 1 lists 2 hero types, got " .. #ctx.types)
		ctx.pick_type(1) -- sorted by name: Elvish Fighter
		ctx.remove() -- nothing selected yet is fine
		while #ctx.chosen > 0 do ctx.select_chosen(1); ctx.remove() end
		ctx.set_kind(4) -- Abilities
		for _, r in ipairs(ctx.pool_rows) do
			t.check(tostring(r.name):find("^Ability:"), "Abilities filter shows only abilities: " .. r.name)
		end
		ctx.select_pool(1)
		ctx.add()
		t.check(#ctx.chosen == 1, "one bonus chosen")
		return -1 -- Done
	end)
	t.expect("gacha", function(_, ctx)
		local ht, buffs = ctx.state()
		t.check(ht == "Elvish Fighter", "edited hero type, got " .. tostring(ht))
		t.check(#buffs == 1 and tostring(pool[buffs[1]].name):find("^Ability:"), "edited bonus list")
		t.check(ctx.selected() == 1, "an edited roll starts at the hero")
		ctx.select(2)
		return 20 -- WoCopedia
	end)
	local looked
	wc3.catalogue = { show = function(key) looked = key end }
	local spent
	t.expect("gacha", function(_, ctx)
		local ht, buffs, gold = ctx.state()
		t.check(looked == "buff:" .. buffs[1], "the WoCopedia opens at the bonus, got " .. tostring(looked))
		t.check(ht == "Elvish Fighter" and #buffs == 1 and gold == 0, "looking something up rolls nothing and costs nothing")
		t.check(ctx.selected() == 2, "and comes back to the same row, got " .. ctx.selected())
		ctx.reroll_all()
		ctx.select(1)
		ht, buffs, spent = ctx.state()
		looked = { ht, table.concat(buffs, ","), spent }
		t.check(spent > 0, "a reroll costs gold")
		wc3.catalogue.show = function(key) t.check(key == "unit:" .. ht, "the hero row opens the unit, got " .. tostring(key)) end
		return 20
	end)
	t.expect("gacha", function(_, ctx)
		local ht, buffs, gold = ctx.state()
		t.check(ht == looked[1] and table.concat(buffs, ",") == looked[2] and gold == looked[3], "the reroll and its price are kept")
		return 1 -- Accept
	end)
	local res = gacha.show(1, 0)
	t.check(res.unit_type == "Spearman", "result hero type, got " .. tostring(res.unit_type))
	t.check(res.total_cost > spent, "accepting costs gold on top of the reroll")
end)
