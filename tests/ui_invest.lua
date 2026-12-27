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

	-- artifacts show as their WC3 item
	rawset(_G, "wc3", { items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua") })
	t.stub("wc2_artifacts", { get_artifact = function(i) return { name = "old name", icon = "x.png", description = "old", info = "old info" } end })
	t.expect("invest", function(_, ctx)
		local name
		for _, v in pairs(ctx.index_map) do
			if v.res.pick == "item" then name = v.res.name end
		end
		t.check(name == "Adamant armor", "artifact 1 listed as its WC3 item, got " .. tostring(name))
		return -1
	end)
	show { items_available = { "1" }, pick_number = 1, pick_total = 2 }
end)
