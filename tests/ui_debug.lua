-- Test: debug panel. Run by tests/ui_debug.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_debug")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	local wc3 = t.stub("wc3", {})
	wc3.items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	wc3.config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	wc3.upgrades = { get_count = function() return 0 end, purchase = function() end }
	t.stub("wc3_debug_enabled", true)
	t.stub("loti", false)
	local panel = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/debug_panel.lua")
	wesnoth.units.create({ type = "Spearman", side = 1 }):to_map(6, 6)

	local function find(sections, sname, prefix)
		for si, s in ipairs(sections) do
			if s.name:find(sname, 1, true) then
				for ai, a in ipairs(s.actions) do
					if a.label:find(prefix, 1, true) == 1 then return si, ai end
				end
			end
		end
	end

	-- 1. Gold +100 comes back as a flat action
	t.expect("debug", function(_, ctx)
		local names = {}
		for _, s in ipairs(ctx.sections) do names[#names + 1] = s.name end
		t.note("sections: " .. table.concat(names, ", "))
		t.check(find(ctx.sections, "Unit:", "+50 XP"), "a unit section for the clicked unit")
		ctx.select(find(ctx.sections, "Economy", "Gold +100"))
		return 1
	end)
	local data = panel._collect(6, 6)
	t.check(data.action == "gold" and data.amount == 100, "Gold +100, got " .. tostring(data.action))

	-- 2. Give item to stash, through the follow-up pick
	t.expect("debug", function(_, ctx)
		ctx.select(find(ctx.sections, "Items", "Give item"))
		return 1
	end)
	t.expect("pick", function(_, ctx)
		for i, r in ipairs(ctx.rows) do if r.name == "Deathwhirl" then ctx.select(i) end end
		return -1
	end)
	data = panel._collect(6, 6)
	t.check(data.action == "item_give" and data.id == "deathwhirl", "give Deathwhirl")
	panel._apply(data)
	t.check(table.concat(wc3.items.stash(1), ",") == "deathwhirl", "Deathwhirl in the stash")

	-- 3. An info action keeps the panel open, then Close
	t.expect("debug", function(_, ctx)
		ctx.select(find(ctx.sections, "Economy", "View all"))
		return 1
	end)
	t.expect("debug", function() return -2 end)
	t.check(panel._collect(6, 6).action == "", "info then close: nothing to apply")

	-- 4. Random item and clear
	panel._apply({ action = "item_random", side = 1, max_points = 30, acting_side = 1 })
	t.check(#wc3.items.stash(1) == 2, "random item added")
	panel._apply({ action = "item_clear", side = 1, acting_side = 1 })
	t.check(#wc3.items.stash(1) == 0, "stash cleared")

	-- 5. Turn debug off
	t.expect("debug", function() return 2 end)
	panel._collect(6, 6)
	t.check(rawget(_G, "wc3_debug_enabled") == false, "debug turned off")
end)
