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

	t.expect("gacha", function(_, ctx)
		local ht = ctx.state()
		t.check(ht == "Spearman", "rolled the stubbed hero, got " .. tostring(ht))
		-- the list explains the hero, its bonuses and what its specials do
		local kinds, firststrike = {}, nil
		for i, p in ipairs(ctx.parts) do
			kinds[tostring(p.sub)] = true
			if tostring(p.text):find("first strike", 1, true) then ctx.select(i); firststrike = ctx.detail end
		end
		t.check(kinds["The hero"] and kinds["Bonus"] and kinds["Weapon special"], "hero, bonus and special rows")
		t.check(firststrike and #firststrike > 30, "first strike is explained: " .. tostring(firststrike))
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
		return 1 -- Accept
	end)
	local res = gacha.show(1, 0)
	t.check(res.unit_type == "Elvish Fighter", "result hero type, got " .. tostring(res.unit_type))
	t.check(res.total_cost > 0, "accepting costs gold")
end)
