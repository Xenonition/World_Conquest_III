-- Test: invest dialog. Run by tests/ui_invest.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_invest")

t.run(function()
	t.stub("wc3", false)
	t.stub("wc2_color", { tc_text = function(s) return tostring(s) end, tc_image = function(s) return s end })
	local ROOT = "~add-ons/World_Conquest_III/lua/"
	local show = wesnoth.dofile(ROOT .. "game_mechanics/invest/invest_show_dialog.lua")
	local function kinds(list)
		local out = {}
		for i, r in ipairs(list) do out[i] = r.pick .. (r.type and ":" .. r.type or "") end
		return table.concat(out, ",")
	end

	t.expect("invest", function(_, ctx)
		t.check(kinds(ctx.rows) == "gold,hero:Spearman,hero:Swordsman", "supplies and heroes listed, got " .. kinds(ctx.rows))
		-- a hero's detail explains it: stats, attacks, abilities and specials
		ctx.select(2)
		t.check(ctx.detail:find("Attacks", 1, true), "hero detail lists its attacks: " .. ctx.detail)
		ctx.toggle(2)
		t.check(kinds(ctx.picked) == "hero:Spearman" and ctx.summary:find("1 of 2"), "one chosen: " .. ctx.summary)
		ctx.toggle(3)
		t.check(kinds(ctx.picked) == "hero:Swordsman", "a second hero replaces the first, got " .. kinds(ctx.picked))
		return -1 -- one is missing: Done must not count
	end)
	t.expect("invest", function(_, ctx)
		t.check(kinds(ctx.picked) == "hero:Swordsman", "it opens again with the pick kept, got " .. kinds(ctx.picked))
		ctx.toggle(3)
		t.check(#ctx.picked == 0, "a pick can be put back")
		ctx.toggle(3) ctx.toggle(1)
		return -2 -- nor can Escape skip it
	end)
	t.expect("invest", function() return -1 end)
	local res = show { heroes_available = { "Spearman", "Swordsman" }, gold_available = true, picks = 2 }
	t.check(kinds(res) == "hero:Swordsman,gold", "both picks come back, got " .. kinds(res))

	-- item offers are item ids, shown with their card
	rawset(_G, "wc3", { items = wesnoth.dofile(ROOT .. "wc3/items.lua") })
	t.expect("invest", function(_, ctx)
		t.check(#ctx.rows == 3 and ctx.rows[2].name == "Adamant armor", "the item offer is listed by name, got " .. tostring(ctx.rows[2].name))
		ctx.select(2)
		t.check(ctx.detail:find("stash", 1, true), "its detail is the card plus where it goes")
		ctx.toggle(1) ctx.toggle(2) ctx.toggle(3)
		t.check(kinds(ctx.picked) == "item:adamant_armor,hero:Spearman", "a third kind replaces the oldest pick, got " .. kinds(ctx.picked))
		ctx.select(1)
		return 20 -- WoCopedia: supplies have no entry
	end)
	local looked = {}
	wc3.catalogue = { show = function(key, _d, _c, side) looked[#looked + 1] = tostring(key) .. "/" .. side end }
	for i = 2, 3 do
		t.expect("invest", function(_, ctx)
			t.check(ctx.selected() == i - 1, "the WoCopedia comes back to the same row, got " .. ctx.selected())
			t.check(kinds(ctx.picked) == "item:adamant_armor,hero:Spearman", "and the picks are kept, got " .. kinds(ctx.picked))
			ctx.select(i)
			return 20
		end)
	end
	local army_item, army_coming
	wc3.army = { show = function(_side, item, coming) army_item, army_coming = item, coming end }
	t.expect("invest", function(_, ctx) ctx.select(2) return 21 end) -- Your army
	t.expect("invest", function(_, ctx)
		t.check(army_item and army_item.id == "adamant_armor" and table.concat(army_coming, ",") == "adamant_armor", "Your army gets the item and the pick")
		t.check(ctx.selected() == 2 and kinds(ctx.picked) == "item:adamant_armor,hero:Spearman", "and the picks are kept")
		return -1
	end)
	show { gold_available = true, items_available = { "adamant_armor" }, heroes_available = { "Spearman" }, picks = 2 }
	t.check(table.concat(looked, ",") == "nil/1,item:adamant_armor/1,unit:Spearman/1", "the WoCopedia opens at the selected offer: " .. table.concat(looked, ","))

	-- the synced part: every pick is given, once (Pathfinder: one pick)
	local given, asked = {}, nil
	rawset(_G, "wc2_scenario", { is_human_side = function() return true end, scenario_num = function() return 1 end })
	rawset(_G, "wc2_training", { list_available = function() return { 3 } end, inc_level = function(_s, i) given[#given + 1] = "training " .. i end })
	rawset(_G, "wc3", { items = { get = function() return {} end, give = function(_s, id) given[#given + 1] = "item " .. id end },
		doctrines = { invest_picks = function() return 2 end } })
	local invest = wesnoth.dofile(ROOT .. "game_mechanics/invest/invest.lua")
	wesnoth.sides[1].variables.wc3_invest_items = "a,b,c"
	rawset(_G, "wc2_show_invest_dialog", function(args)
		asked = args.picks
		return { { pick = "training", type = 3 }, { pick = "item", type = "b" } }
	end)
	invest.invest()
	t.check(asked == 2 and table.concat(given, ",") == "training 3,item b", "both picks are given: " .. table.concat(given, ","))
	t.check(wesnoth.sides[1].variables.wc3_invest_items == "a,c", "the item leaves the offers")
end)
