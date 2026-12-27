-- Test: invest dialog. Run by tests/ui_invest.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_invest")

t.run(function()
	t.stub("wc3", false)
	t.stub("wc2_color", { tc_text = function(s) return tostring(s) end, tc_image = function(s) return s end })
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/invest/invest_show_dialog.lua")
	local show = rawget(_G, "wc2_show_invest_dialog")

	t.expect("invest", function(_, ctx)
		local picks = {}
		for _, r in ipairs(ctx.rows) do picks[#picks + 1] = r.pick end
		table.sort(picks)
		t.check(table.concat(picks, ",") == "gold,hero,hero", "hero offers and supplies listed, got " .. table.concat(picks, ","))
		-- a hero's detail explains it: stats, attacks, abilities and specials
		for i, r in ipairs(ctx.rows) do
			if r.pick == "hero" then
				ctx.select(i)
				t.check(ctx.detail:find("Attacks", 1, true), "hero detail lists its attacks: " .. ctx.detail)
			end
		end
		ctx.select(1)
		return -1 -- OK on the first entry
	end)
	local res = show { heroes_available = { "Spearman", "Swordsman" }, gold_available = true,
		pick_number = 2, pick_total = 2, picked_name = "Deathwhirl" }
	t.check(res.pick == "hero" or res.pick == "gold", "a pick came back, got " .. tostring(res.pick))
	t.check(res.name and res.name ~= "", "the pick carries its name for the tracker")

	-- item offers are item ids, shown with their card
	rawset(_G, "wc3", { items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua") })
	t.expect("invest", function(_, ctx)
		t.check(#ctx.rows == 1 and ctx.rows[1].pick == "item" and ctx.rows[1].name == "Adamant armor",
			"the item offer is listed by name, got " .. tostring(ctx.rows[1] and ctx.rows[1].name))
		t.check(ctx.detail:find("stash", 1, true), "its detail is the card plus where it goes")
		return -1
	end)
	local r2 = show { items_available = { "adamant_armor" }, pick_number = 1, pick_total = 2 }
	t.check(r2.pick == "item" and r2.type == "adamant_armor", "picking it returns the item id")
end)
