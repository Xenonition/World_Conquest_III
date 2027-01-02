-- Test: the "Your army" window. Run by tests/ui_army.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_army")
local ROOT = "~add-ons/World_Conquest_III/lua/"

t.run(function()
	local wc3 = t.stub("wc3", {})
	wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
	wc3.items = wesnoth.dofile(ROOT .. "wc3/items.lua")
	wc3.config = wesnoth.dofile(ROOT .. "wc3/config.lua")
	wc3.dialog_utils = wesnoth.dofile(ROOT .. "wc3/dialog_utils.lua")
	wc3.army = wesnoth.dofile(ROOT .. "wc3/ui/army.lua")
	local items = wc3.items
	for _, u in ipairs(wesnoth.units.find_on_map {}) do u:erase() end
	local function unit(id, type, x, side)
		local u = wesnoth.units.create { id = id, type = type, side = side or 1, name = id, random_traits = false }
		if x then u:to_map(x, 5) else u:to_recall() end
		return x and wesnoth.units.get(id)
	end
	local full = unit("full", "Swordsman", 3)
	items.equip(full, "adamant_armor")
	items.equip(wesnoth.units.get("full"), "lucky_farmers_amulet")
	unit("fresh", "Spearman", 4)
	unit("recalled", "Swordsman")
	unit("zero", "Peasant", 5)
	unit("mage", "Mage", 6)
	unit("enemy", "Spearman", 7, 2)
	unit("caravan", "Ruffian", 8).variables.wc3_is_caravan = true
	items.give(1, "healing_potion")

	local function ids(rows)
		local out = {}
		for _, r in ipairs(rows) do out[#out + 1] = r.stash and "stash" or r.unit.id end
		return table.concat(out, ",")
	end
	t.check(#wc3.army.rows(1) == 5, "your units, recall list included, no enemies or caravan: " .. ids(wc3.army.rows(1)))

	-- a sword: who has room first, then the full ones, then who can't carry or swing it
	local sword = items.get("deathwhirl")
	local rows = wc3.army.rows(1, sword)
	local rank = {}
	for _, r in ipairs(rows) do rank[r.unit.id] = r.rank end
	t.check(rank.fresh == 1 and rank.recalled == 1 and rank.full == 2 and rank.zero == 3, "ranks: " .. ids(rows))
	for _, r in ipairs(rows) do
		local reason = items.unusable_reason(r.unit, sword)
		t.check((r.rank == 3) == (reason ~= nil), r.unit.id .. ": the same answer as the Items window")
	end
	t.check(rows[1].unit.id == "recalled" and rows[2].rank <= rows[3].rank and rows[#rows].rank == 3, "in order: " .. ids(rows))
	for _, r in ipairs(wc3.army.rows(1, items.get("healing_potion"))) do
		t.check(r.rank == 1, "a potion needs no slot: " .. r.unit.id)
	end

	t.expect("army", function(_, ctx)
		t.check(ctx.rows[1].stash and ctx.detail:find(tostring(items.get("healing_potion").name), 1, true), "the stash first: " .. ctx.detail)
		t.check(ctx.detail:find("Deathwhirl", 1, true), "with what is on its way")
		for i, r in ipairs(ctx.rows) do
			ctx.select(i)
			if r.unit and r.unit.id == "full" then
				t.check(ctx.detail:find("2 of 2", 1, true) and ctx.detail:find("Adamant armor", 1, true)
					and ctx.detail:find("Attacks", 1, true), "a unit's items and attacks: " .. ctx.detail)
			end
		end
		return -1
	end)
	wc3.army.show(1, nil, { "deathwhirl" })

	-- the button in the trading post: the selected item, then back to it
	local poi = wesnoth.dofile(ROOT .. "wc3/poi.lua")
	local goods = {}
	for i, id in ipairs { "healing_potion", "deathwhirl" } do goods[i] = { id = id, item = items.get(id), cost = 20 } end
	t.expect("trading_post", function(_, ctx) ctx.select(2); return 21 end)
	t.expect("army", function(_, ctx)
		t.check(ctx.hint:find("Deathwhirl", 1, true), "opens for the selected item: " .. ctx.hint)
		return -1
	end)
	t.expect("trading_post", function(_, ctx)
		t.check(ctx.selected() == 2, "back at the same item")
		return -1
	end)
	t.check(poi.trade_choose(goods, 30, 1).buy == "deathwhirl:20", "and it can be bought")
	t.check(#items.stash(1) == 1, "looking changes nothing")
end)
