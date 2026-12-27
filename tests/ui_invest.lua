-- Test: invest dialog. Run by tests/ui_invest.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_invest")

t.run(function()
	t.stub("wc3", false)
	t.stub("wc2_color", { tc_text = function(s) return tostring(s) end, tc_image = function(s) return s end })
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/game_mechanics/invest/invest_show_dialog.lua")
	local show = rawget(_G, "wc2_show_invest_dialog")

	t.expect("invest", function(_, ctx)
		local picks = {}
		for _, v in pairs(ctx.index_map) do picks[#picks + 1] = v.res.pick end
		table.sort(picks)
		t.check(table.concat(picks, ",") == "gold,hero,hero", "hero offers and supplies listed, got " .. table.concat(picks, ","))
		return -1 -- OK on the first entry
	end)
	local res = show { heroes_available = { "Spearman", "Swordsman" }, gold_available = true,
		pick_number = 2, pick_total = 2, picked_name = "Deathwhirl" }
	t.check(res.pick == "hero" or res.pick == "gold", "a pick came back, got " .. tostring(res.pick))
	t.check(res.name and res.name ~= "", "the pick carries its name for the tracker")
end)
