-- Test: the catalogue. Run by tests/ui_catalogue.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_catalogue")

t.run(function()
	wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/item_effects.lua")
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local unit_pool = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/unit_pool.lua")
	local catalogue = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/catalogue.lua")
	local M = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/catalogue.lua")
	local flags = { pickup = true, debug = false }
	local function flag(name) return { get = function() return flags[name] end, set = function(v) flags[name] = v end } end
	local my_level = 1
	local training = {
		get_list = function() return { { name = "Melee", image = "x.png", grade = { {}, {}, {} } } } end,
		get_trainer = function() return { name = "Melee", grade = { {}, {}, {} } } end,
		get_level = function() return my_level end,
		generate_message = function(_i, g) return { caption = "Melee level " .. g, message = "+1 melee damage" } end,
	}
	local era = { factions_wml = { { name = "Test faction", heroes = "Elvish Captain",
		{ "pair", { types = "Spearman,Elvish Fighter" } } } },
		expand_hero_types = function(s) return stringx.split(s) end }
	local clock = os.clock()
	local d = catalogue.build { items = items, config = config, unit_pool = unit_pool, training = training,
		doctrines = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/doctrines.lua"),
		era = era, side = function() return 1 end, settings = { pickup_confirm = flag("pickup"), debug = flag("debug"), difficulty = "Hard" } }
	local sizes = {}
	for _, c in ipairs(catalogue.CATEGORIES) do
		sizes[#sizes + 1] = c.id .. " " .. #d.entries[c.id]
		t.check(#d.entries[c.id] > 0, "category " .. c.id .. " has entries")
	end
	t.note(string.format("built in %.2f s: %s", os.clock() - clock, table.concat(sizes, ", ")))

	-- every entry's text builds, isn't too tall to draw (one image, 32767 px), and its links resolve
	clock = os.clock()
	local worst = 0
	for _, list in pairs(d.entries) do
		for _, e in ipairs(list) do
			local ok, text = pcall(catalogue.text_of, d, e)
			if t.check(ok, "text of " .. e.key .. ": " .. tostring(text)) then
				local _l, lines = text:gsub("\n", "")
				worst = math.max(worst, lines)
				t.check(lines < 300, e.key .. " has " .. lines .. " lines")
			end
			for _, k in ipairs(e.related()) do t.check(d.by_key[k], e.key .. " links to missing " .. k) end
		end
	end
	-- every picture is a real file (the training stub's isn't)
	for cat, list in pairs(d.entries) do
		for _, e in ipairs(cat ~= "trainings" and list or {}) do
			local file = tostring(e.icon or ""):match("^[^~]*")
			t.check(filesystem.have_asset("images", file), e.key .. " has no picture: " .. file)
		end
	end
	t.note(string.format("every text built in %.2f s, longest %d lines", os.clock() - clock, worst))

	-- no two weapon specials with different meanings share a name (parry, pierce, suck once did);
	-- a number in the name (plague (Ghoul), berserk (3)) marks variants of one special, and one id
	-- in several strengths (suck 1, suck 2) is one special
	local by_name = {}
	for _, e in ipairs(d.entries.specials) do
		local n = tostring(e.name):lower():gsub("%s*%b()", ""):gsub("%s*[%+%-]?%d+%%?", "")
		by_name[n] = by_name[n] or {}
		local id, known = e.key:match("^special:[^:]+"), false
		for _, k in ipairs(by_name[n]) do known = known or k:match("^special:[^:]+") == id end
		if not known then table.insert(by_name[n], e.key) end
	end
	local ALLOWED = { plague = true, cooldown = true, ["lesser berserk"] = true }
	for n, keys in pairs(by_name) do
		if #keys > 1 and not ALLOWED[n] then t.check(false, "special name '" .. n .. "' is used by " .. table.concat(keys, ", ")) end
	end

	-- links: the troll whelp has regenerates; the ability lists the troll back
	-- every ability and special has a short stat line (lua/wc3/ui/short.lua)
	local no_short = {}
	for _i, cat in ipairs({ "abilities", "specials" }) do
		for _j, e in ipairs(d.entries[cat]) do
			if not e.short then no_short[#no_short + 1] = e.key end
		end
	end
	t.check(#no_short == 0, "no short line: " .. table.concat(no_short, ", "))
	t.check(d.by_key["ability:regenerates"].short == "Heals 8 HP a turn, cures poison",
		"regenerates' line is built from its value: " .. tostring(d.by_key["ability:regenerates"].short))
	-- one id, several strengths: each has its own page, and a troll links to its own
	local weak
	for _i, e in ipairs(d.entries.abilities) do if e.name == "regenerates +4" then weak = e end end
	t.check(d.by_key["ability:regenerates"].name == "regenerates" and weak and weak.short:find("4 HP", 1, true),
		"regenerates and regenerates +4 are separate entries")
	local whelp = d.by_key["unit:Troll Whelp"]
	local regen = d.by_key["ability:regenerates"]
	t.check(whelp and regen, "troll whelp and regenerates are listed")
	local function has(list, key) for _, k in ipairs(list) do if k == key then return true end end end
	t.check(has(whelp.related(), "ability:regenerates"), "the whelp links to regenerates")
	t.check(has(regen.related(), "unit:Troll Whelp"), "regenerates links back to the whelp")
	t.check(has(whelp.related(), "unit:Troll"), "the whelp links to what it advances to")
	t.check(has(d.by_key["faction:1"].related(), "unit:Spearman"), "the faction links to its recruits")

	-- AMLAs and legacies (LotI): the twelve legacies, each with its steps, and a max-level
	-- unit's page listing what it can pick after its last level
	t.check(#d.entries.legacies == 12, "12 legacies, got " .. #d.entries.legacies)
	local steps = {}
	for _i, e in ipairs(d.entries.legacies) do
		local _s, n = e.text:gsub("\n<span", "")
		steps[#steps + 1] = e.name .. " " .. n
		t.check(n >= 3, e.name .. " has its steps, got " .. n)
	end
	t.note("legacy steps: " .. table.concat(steps, ", "))
	local kings = d.by_key["legacy:legacy_of_kings"]
	if t.check(kings, "Legacy of Kings is listed") then
		local text = type(kings.text) == "function" and kings.text() or kings.text
		t.check(kings.name == "Legacy of Kings", "legacy name from its steps, got " .. tostring(kings.name))
		t.check(text:find("Adjacent allies +10% damage", 1, true), "its first step is listed, in numbers")
		t.note(text)
	end
	local max_unit, loti_unit
	for _i, e in ipairs(d.entries.units) do
		if #(wesnoth.unit_types[e.unit_type].advances_to or {}) == 0 then
			max_unit = max_unit or e
			if wesnoth.unit_types["Advancing" .. e.unit_type] then loti_unit = loti_unit or e end
		end
	end
	if t.check(loti_unit, "a max-level LotI unit is listed") then
		local text = type(loti_unit.text) == "function" and loti_unit.text() or loti_unit.text
		t.check(not text:find("Book of", 1, true), loti_unit.key .. ": options only a book unlocks are left out")
		t.note(loti_unit.key .. "\n" .. text:match("After its last level.*"))
	end
	if t.check(max_unit, "a max-level unit is listed") then
		local text = type(max_unit.text) == "function" and max_unit.text() or max_unit.text
		t.check(text:find("AMLA", 1, true) and text:find("legacy", 1, true), max_unit.key .. " lists its AMLAs")
		t.note(max_unit.key .. "\n" .. text:match("After its last level.*"))
	end
	-- an item that gives an ability links to it, and the ability back
	local giver
	for _, e in ipairs(d.entries.items) do
		for _, k in ipairs(e.related()) do if k:find("^ability:") then giver = giver or { e, k } end end
	end
	if t.check(giver, "some item gives an ability") then
		t.check(has(d.by_key[giver[2]].related(), giver[1].key), giver[2] .. " links back to " .. giver[1].key)
	end

	-- training gained after a page was first read shows at once (regression: it was cached)
	local melee, mine = d.by_key["training:1"], d.by_key["training:0"]
	t.check(catalogue.text_of(d, melee):find("Level 1 of 2", 1, true), "training page: level 1")
	my_level = 2
	t.check(catalogue.text_of(d, melee):find("Level 2 of 2", 1, true)
		and catalogue.text_of(d, melee):find("Melee level 2  ◄", 1, true), "training page follows the level: " .. catalogue.text_of(d, melee))
	t.check(melee.live_sub() == "Level 2 of 2", "and so does its row, got " .. melee.live_sub())
	t.check(catalogue.text_of(d, mine):find("+1 melee damage", 1, true), "the overview lists what the level gives")
	my_level = 0
	t.check(catalogue.text_of(d, mine):find("Not trained: Melee", 1, true), "the overview lists untrained ones")

	-- search: every word must match, name or text
	local found = catalogue.find(d, "abilities", "regenerat")
	t.check(#found >= 1 and found[1].key:find("regenerat"), "search finds regenerates")
	t.check(#catalogue.find(d, "items", "fire resistance") > 0, "search matches card text")
	t.check(#catalogue.find(d, "items", "zzzz nothing") == 0, "nonsense finds nothing")

	-- the dialog: search, follow a link, Back, a setting, the built-in help button
	t.expect("catalogue", function(_, ctx)
		t.check(ctx.current == "mechanics:1", "opens on the first rules page, got " .. tostring(ctx.current))
		ctx.search("troll whelp")
		t.check(ctx.counts[3] >= 1, "units category counts the whelp")
		t.check(ctx.current == "unit:Troll Whelp", "search moves to the units with the match, got " .. tostring(ctx.current))
		local ri
		for i, r in ipairs(ctx.related) do if r.key == "ability:regenerates" then ri = i end end
		if t.check(ri, "Related lists regenerates") then
			local clicked = ctx.active_related
			ctx.follow(ri)
			-- regression: refilling the clicked list from its own click crashed the game
			t.check(ctx.active_related ~= clicked, "a link click fills the other Related list, not the clicked one")
			t.check(ctx.current == "ability:regenerates", "following the link opens regenerates")
			t.check(ctx.text():find("Units that have it"), "the ability page counts its units")
			ctx.back()
			t.check(ctx.current == "unit:Troll Whelp", "Back returns to the whelp, got " .. tostring(ctx.current))
		end
		ctx.category("settings")
		t.check(ctx.current == "setting:pickup_confirm", "settings open on the first setting")
		ctx.change()
		t.check(flags.pickup == false, "Change switches the setting")
		ctx.category("units")
		t.check(#ctx.shown <= 100 and ctx.pages > 1, "units come in pages of 100, got " .. #ctx.shown .. " on 1 of " .. ctx.pages)
		local seen, n = {}, 0
		for i = 1, ctx.pages do
			for _, e in ipairs(ctx.shown) do if not seen[e.key] then seen[e.key] = true; n = n + 1 end end
			if i < ctx.pages then ctx.turn(1) end
		end
		t.check(n == #d.entries.units, "the pages hold every unit once: " .. n .. " of " .. #d.entries.units)
		-- item kinds: the five kinds add up to all items
		ctx.category("items")
		local all, sum = ctx.total, 0
		for i = 2, 6 do ctx.kind(i); sum = sum + ctx.total end
		t.check(all == #d.entries.items and sum == all, "item kinds add up: " .. sum .. " of " .. all)
		ctx.kind(1)
		-- an entry with many links: the menu narrows them
		ctx.search("regenerates")
		ctx.category("abilities")
		t.note(ctx.current .. " links: " .. #ctx.related)
		ctx.links(3)
		for _, r in ipairs(ctx.related) do t.check(r.cat == "items", "the Items filter shows only items, got " .. r.key) end
		ctx.search("")
		ctx.category("units")
		ctx.search("troll whelp")
		return 3 -- Open in Wesnoth help
	end)
	t.expect("catalogue", function(_, ctx)
		t.check(ctx.opened_help == "unit_Troll Whelp", "help opened for the whelp, got " .. tostring(ctx.opened_help))
		t.check(ctx.current == "unit:Troll Whelp", "reopens at the same entry")
		return -2
	end)
	M.show(nil, d, {})
end)
