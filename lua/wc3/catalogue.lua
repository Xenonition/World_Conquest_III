-- The catalogue's data (0.21, replaces the Wocopedia): every entry the catalogue dialog
-- (lua/wc3/ui/catalogue.lua) lists, by category, with its text, search words and links.
-- Read-only and local (nothing here changes the game), so it needs no sync. Built once per game:
-- the unit types, items and training data don't change during one.
--
-- An entry: { key = "unit:Spearman", cat = "units", name, sub (small second line), icon,
--   text (string, or a function building it when first shown), search (lowercase words),
--   related = function() -> { keys } , help_topic (built-in help page), setting (Settings) }

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./ui/common.lua")
local short = wesnoth.dofile("./ui/short.lua")

local catalogue = {}

catalogue.CATEGORIES = {
	{ id = "mechanics", name = _ "Game mechanics" },
	{ id = "items", name = _ "Items" },
	{ id = "units", name = _ "Units" },
	{ id = "legacies", name = _ "Legacies" },
	{ id = "abilities", name = _ "Abilities" },
	{ id = "specials", name = _ "Weapon specials" },
	{ id = "trainings", name = _ "Trainings" },
	{ id = "doctrines", name = _ "Doctrines" },
	{ id = "buffs", name = _ "Shrine buffs" },
	{ id = "factions", name = _ "Factions" },
	{ id = "settings", name = _ "Settings" },
}

local function caption(text) return "<big><b>" .. tostring(text) .. "</b></big>" end
local function strip(text) return (tostring(text or ""):gsub("<[^>]*>", ""):gsub("&[a-z]+;", "")) end
local function str(v) return v ~= nil and tostring(v) or "" end

-- byte order (locale-independent), first by name then key
local function by_name(a, b)
	local na, nb = strip(a.name):lower(), strip(b.name):lower()
	if na ~= nb then return na < nb end
	return a.key < b.key
end

-- A shrine buff's picture, by a word of its name (config.shrine_buffs; not translated)
local BUFF_ICONS = {
	{ "Hitpoints", "icons/potion_red_medium.png" }, { "Movement", "icons/boots_elven.png" }, { "XP", "icons/book.png" },
	{ "Blade", "attacks/sword-steel.png" }, { "Impact", "attacks/mace.png" }, { "Pierce", "attacks/spear.png" },
	{ "Fire", "attacks/fireball.png" }, { "Cold", "attacks/iceball.png" }, { "Arcane", "attacks/lightbeam.png" },
	{ "Ability", "icons/wc3-page-ability.png" }, { "Melee:", "icons/wc3-page-special.png" },
	{ "Ranged:", "icons/wc3-page-special.png" }, { "Melee", "attacks/sword-human.png" }, { "Ranged", "attacks/bow.png" },
}
local function buff_icon(buff)
	for _i, b in ipairs(BUFF_ICONS) do
		if str(buff.name):find(b[1], 1, true) then return b[2] end
	end
	return "items/altar.png"
end

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------

-- sources (tests pass their own): items, config, unit_pool, training, era, side (a function:
-- the data is kept for the whole map, and the viewing side can change),
-- settings = { get(id), set(id, value) }
function catalogue.build(src)
	local entries, by_key = {}, {}
	for _i, c in ipairs(catalogue.CATEGORIES) do entries[c.id] = {} end
	local function add(e)
		if by_key[e.key] then return by_key[e.key] end
		e.search = (strip(e.name) .. " " .. (e.search or "")):lower()
		by_key[e.key] = e
		table.insert(entries[e.cat], e)
		return e
	end
	-- reverse links, filled while building: key -> set of keys
	local links = {}
	local function link(a, b)
		if a == b then return end
		links[a] = links[a] or {}
		links[a][b] = true
	end

	-- abilities and specials, from any [abilities] / [specials] WML; returns their keys
	-- One id can come in several strengths under different names (regenerates, regenerates +4,
	-- regenerates (16)): each gets its own entry, or a troll's page would show an item's number.
	local function variant_key(key, name)
		local first = by_key[key]
		if first and first.name ~= name then return key .. ":" .. name end
		return key
	end
	local function note_ability(tag, cfg)
		if not cfg.id or cfg.id == "" or not cfg.name or str(cfg.name) == "" then return nil end
		local key = variant_key("ability:" .. cfg.id, str(cfg.name))
		local e = by_key[key] or add { key = key, cat = "abilities", name = str(cfg.name),
			icon = "icons/wc3-page-ability.png", desc = str(cfg.description),
			search = str(cfg.description), short = short.of("ability", tag, cfg) }
		if e.desc == "" and cfg.description then e.desc = str(cfg.description) end
		return key
	end
	local function note_special(tag, cfg)
		if not cfg.id or cfg.id == "" or not cfg.name or str(cfg.name) == "" then return nil end
		local name = str(short.name(cfg))
		local key = variant_key("special:" .. cfg.id, name)
		local e = by_key[key] or add { key = key, cat = "specials", name = name,
			icon = "icons/wc3-page-special.png", desc = str(cfg.description),
			search = str(cfg.description), short = short.of("special", tag, cfg) }
		if e.desc == "" and cfg.description then e.desc = str(cfg.description) end
		return key
	end
	-- every ability and special in a WML table, however deep (effects, set bonuses, advancements)
	local function scan(cfg, out_abilities, out_specials)
		for _i, child in ipairs(cfg) do
			local tag, body = child[1], child[2]
			if tag == "abilities" then
				for _j, a in ipairs(body) do
					local k = note_ability(a[1], a[2])
					if k then out_abilities[k] = true end
				end
			elseif tag == "specials" or tag == "set_specials" then
				for _j, s in ipairs(body) do
					if s[1] ~= "filter" then
						local k = note_special(s[1], s[2])
						if k then out_specials[k] = true end
					end
				end
			elseif type(body) == "table" then
				scan(body, out_abilities, out_specials)
			end
		end
	end

	-- Game mechanics: rules pages
	local mech = catalogue.mechanics_pages(src)
	for i, p in ipairs(mech) do
		add { key = "mechanics:" .. i, cat = "mechanics", name = p.title, icon = p.icon,
			text = caption(p.title) .. "\n\n" .. p.text, search = strip(p.text), order = i }
	end

	local unit_ids = {}
	if src.unit_pool then
		for _i, id in ipairs(src.unit_pool.get_range(0, 10)) do unit_ids[#unit_ids + 1] = id end
	end
	for _i, f in ipairs(src.era and src.era.factions_wml or {}) do
		for p in wml.child_range(f, "pair") do
			for id in tostring(p.types or ""):gmatch("[^,]+") do unit_ids[#unit_ids + 1] = id end
		end
	end
	-- the units' own abilities first: a plain name (regenerates) belongs to them, not to an item's
	-- variant with the same id (regenerates +4)
	for _i, id in ipairs(unit_ids) do
		local cfg = wesnoth.unit_types[id] and wesnoth.unit_types[id].__cfg or {}
		scan({ { "abilities", wml.get_child(cfg, "abilities") or {} } }, {}, {})
		for atk in wml.child_range(cfg, "attack") do scan({ { "attack", atk } }, {}, {}) end
	end

	-- Items
	local items = src.items
	catalogue.items = items -- AMLA steps are worded by its card text (catalogue.adv_line)
	if items then
		local item_ids = {}
		for id in pairs(items.catalog()) do item_ids[#item_ids + 1] = id end
		table.sort(item_ids) -- the same entries every time
		for _i, id in ipairs(item_ids) do
			local item = items.get(id)
			local abil, spec = {}, {}
			scan(item, abil, spec)
			local e = add { key = "item:" .. id, cat = "items", name = str(item.name),
				item = item, sub = str(items.kind_label(item)), icon = item.image or "items/chest.png",
				text = function() return items.card(item) end, search = strip(items.card(item)) }
			e.out = {}
			for k in pairs(abil) do e.out[#e.out + 1] = k; link(k, e.key) end
			for k in pairs(spec) do e.out[#e.out + 1] = k; link(k, e.key) end
			for bonus in wml.child_range(item, "set_bonus") do
				for other in tostring(bonus.needs or ""):gmatch("[^,]+") do
					e.out[#e.out + 1] = "item:" .. other
					link("item:" .. other, e.key)
				end
			end
		end
	end

	-- Units: every type in an advancement tree (what heroes, recruits and level-ups can be),
	-- without LotI's hidden Advancing<type> helpers
	local seen_unit = {}
	-- legacy chains, collected from the units' advancements (catalogue.collect_legacies)
	local legacy_steps = {}
	for _i, id in ipairs(unit_ids) do
		local ut = wesnoth.unit_types[id]
		if ut and not seen_unit[id] and not id:find("^Advancing") then
			seen_unit[id] = true
			local cfg = ut.__cfg
			local abil, spec, learn_a, learn_s = {}, {}, {}, {}
			scan({ { "abilities", wml.get_child(cfg, "abilities") or {} } }, abil, spec)
			for atk in wml.child_range(cfg, "attack") do scan({ { "attack", atk } }, abil, spec) end
			for adv in wml.child_range(cfg, "advancement") do scan(adv, learn_a, learn_s) end
			local hidden = wesnoth.unit_types["Advancing" .. id]
			if hidden then
				for adv in wml.child_range(hidden.__cfg, "advancement") do scan(adv, learn_a, learn_s) end
			end
			catalogue.collect_legacies(catalogue.amlas(id), legacy_steps)
			local names = {}
			for k in pairs(abil) do names[#names + 1] = strip(by_key[k].name) end
			for k in pairs(spec) do names[#names + 1] = strip(by_key[k].name) end
			local e = add { key = "unit:" .. id, cat = "units", name = str(ut.name),
				sub = string.format("L%d %s", ut.level, str(cfg.race)),
				icon = (ut.icon and ut.icon ~= "" and ut.icon or ut.image) .. "~SCALE(36,36)",
				search = table.concat(names, " ") .. " " .. str(cfg.race), help_topic = "unit_" .. id,
				unit_type = id }
			e.has, e.learns = {}, {}
			for k in pairs(abil) do e.has[#e.has + 1] = k; link(k, e.key) end
			for k in pairs(spec) do e.has[#e.has + 1] = k; link(k, e.key) end
			for k in pairs(learn_a) do if not abil[k] then e.learns[#e.learns + 1] = k; link(k, e.key) end end
			for k in pairs(learn_s) do if not spec[k] then e.learns[#e.learns + 1] = k; link(k, e.key) end end
		end
	end
	for _i, e in ipairs(entries.units) do
		for _j, to in ipairs(wesnoth.unit_types[e.unit_type].advances_to or {}) do
			if by_key["unit:" .. to] then link("unit:" .. to, e.key) end
		end
	end

	-- Legacies: LotI's twelve, one given at random to most units (lua/wc3/unit_rules.lua)
	local lorder = {}
	for lid in pairs(legacy_steps) do lorder[#lorder + 1] = lid end
	table.sort(lorder)
	for i, lid in ipairs(lorder) do
		local name = catalogue.legacy_name(lid, legacy_steps[lid])
		local text = catalogue.legacy_text(name, legacy_steps[lid])
		add { key = "legacy:" .. lid, cat = "legacies", name = name, order = i,
			icon = "icons/wc3-legacies/" .. lid .. ".png", text = text, search = strip(text) }
	end

	-- Trainings
	local training = src.training
	if training then
		add { key = "training:0", cat = "trainings", name = tostring(_ "Your training"), order = 0,
			icon = "items/book2.png", live = true,
			text = function() return catalogue.training_overview(training, src.side()) end }
		for i, trainer in ipairs(training.get_list()) do
			add { key = "training:" .. i, cat = "trainings", name = str(trainer.name),
				icon = trainer.image or "items/book2.png", order = i,
				live = true, live_sub = function() return catalogue.training_level(training, i, src.side()) end,
				text = function() return catalogue.training_text(training, i, src.side()) end,
				search = strip(catalogue.training_text(training, i)) }
		end
	end

	-- Doctrines and Tenets
	if src.doctrines then
		for i, d in ipairs(src.doctrines.LIST) do
			local function sub()
				local kind = tostring(d.big and _ "Doctrine" or _ "Tenet")
				return src.doctrines.has(src.side(), d.id) and kind .. ", " .. tostring(_ "yours") or kind
			end
			add { key = "doctrine:" .. d.id, cat = "doctrines", name = str(d.name), icon = d.icon, order = i,
				live = true, live_sub = sub, search = strip(str(d.gain) .. " " .. str(d.cost)),
				text = function() return caption(d.name) .. "\n" .. ui.color(ui.MUTED, sub()) .. "\n\n" .. src.doctrines.text(d, ui) end }
		end
	end

	-- Shrine buffs
	for i, buff in ipairs(src.config and src.config.shrine_buffs or {}) do
		local container = buff.effect and { wml.tag.effect(buff.effect) } or buff.trait or {}
		local abil, spec = {}, {}
		scan(container, abil, spec)
		local lines = {}
		if items then
			for _j, l in ipairs(items.describe_effects(container, {})) do lines[#lines + 1] = l.text end
		end
		for k in pairs(abil) do lines[#lines + 1] = strip(by_key[k].name) .. ": " .. strip(by_key[k].short or by_key[k].desc) end
		local e = add { key = "buff:" .. i, cat = "buffs", name = str(buff.name), order = i,
			sub = string.format(tostring(_ "weight %d"), buff.weight or 1), icon = buff_icon(buff),
			text = caption(buff.name) .. "\n\n" .. table.concat(lines, "\n") .. "\n\n"
				.. ui.color(ui.MUTED, tostring(_ "Shrines and the gacha give one of these at random; the weight is how often, relative to the others.")),
			search = table.concat(lines, " ") }
		e.out = {}
		for k in pairs(abil) do e.out[#e.out + 1] = k; link(k, e.key) end
	end

	-- Factions
	for i, f in ipairs(src.era and src.era.factions_wml or {}) do
		local recruits = {}
		for p in wml.child_range(f, "pair") do
			for id in tostring(p.types or ""):gmatch("[^,]+") do recruits[#recruits + 1] = id end
		end
		-- The Wildcard has no fixed recruits: show the viewing side's roll if it plays it
		local wildcard_note = ""
		if f.wc3_wildcard then
			wildcard_note = "\n\n" .. ui.color(ui.MUTED, tostring(_ "Recruits are rolled when the campaign starts: one slot each for healer, flier, cavalry, mage, specialist, archer, tank and fighter, from every other faction's level 0-1 recruits. Most slots are a pair that swaps on each recruit; three are a single unit. The leader is a random one."))
			local side = src.side and wesnoth.sides[src.side()]
			if side and side.variables["wc2.faction_id"] == f.id then
				for _j, p in ipairs(wml.array_access.get("wc2.pair", side)) do
					local last
					for id in tostring(p.types or ""):gmatch("[^,]+") do
						if id ~= last then recruits[#recruits + 1] = id end
						last = id
					end
				end
			end
		end
		local function names(list)
			local out = {}
			for _j, id in ipairs(list) do
				local ut = wesnoth.unit_types[id]
				out[#out + 1] = ut and str(ut.name) or id
			end
			return table.concat(out, ", ")
		end
		local function expand(s) return src.era.expand_hero_types and src.era.expand_hero_types(s or "") or {} end
		local heroes, commanders, deserters = expand(f.heroes), expand(f.commanders), expand(f.deserters)
		local text = caption(f.name) .. "\n\n" .. ui.bold(_ "Recruits") .. "\n" .. names(recruits)
			.. "\n\n" .. ui.bold(_ "Heroes") .. "\n" .. names(heroes)
			.. "\n\n" .. ui.bold(_ "Commanders") .. "\n" .. names(commanders)
			.. "\n\n" .. ui.bold(_ "Deserters") .. "\n" .. names(deserters) .. wildcard_note
		local e = add { key = "faction:" .. i, cat = "factions", name = str(f.name), order = i,
			icon = f.image or "icons/crossed_sword_and_hammer.png", text = text, search = strip(text) }
		e.out = {}
		for _j, list in ipairs({ recruits, heroes, commanders, deserters }) do
			for _k, id in ipairs(list) do
				if by_key["unit:" .. id] then e.out[#e.out + 1] = "unit:" .. id; link("unit:" .. id, e.key) end
			end
		end
	end

	-- Settings
	for i, s in ipairs(catalogue.settings(src)) do
		s.key, s.cat, s.order = "setting:" .. s.id, "settings", i
		s.icon = s.icon or "icons/action/editor-tool-unit_25.png"
		add(s)
	end

	-- ability / special texts and their "who has it" counts (needs every unit and item first)
	for _i, cat in ipairs({ "abilities", "specials" }) do
		for _j, e in ipairs(entries[cat]) do
			e.text = function() return catalogue.tag_text(e, links[e.key] or {}, by_key) end
		end
	end

	-- link lists
	for _i, list in pairs(entries) do
		for _j, e in ipairs(list) do
			local own = {}
			for _k, k in ipairs(e.has or {}) do own[#own + 1] = k end
			for _k, k in ipairs(e.learns or {}) do own[#own + 1] = k end
			for _k, k in ipairs(e.out or {}) do own[#own + 1] = k end
			local back = links[e.key] or {}
			e.related = function() return catalogue.related_keys(e, own, back, by_key) end
		end
	end

	for cat, list in pairs(entries) do
		if cat == "mechanics" or cat == "trainings" or cat == "doctrines" or cat == "buffs" or cat == "factions" or cat == "settings"
			or cat == "legacies" then
			table.sort(list, function(a, b) return a.order < b.order end)
		else
			table.sort(list, by_name)
		end
	end
	return { entries = entries, by_key = by_key, items = items }
end

-- The keys an entry links to: its own (abilities, specials, set items...) first, then who has
-- or gives it; unit advancements both ways.
function catalogue.related_keys(e, own, back, by_key)
	local out, seen = {}, { [e.key] = true }
	local function put(k)
		if not seen[k] and by_key[k] then seen[k] = true; out[#out + 1] = k end
	end
	if e.unit_type then
		for _i, to in ipairs(wesnoth.unit_types[e.unit_type].advances_to or {}) do put("unit:" .. to) end
	end
	local function sorted(set_or_list)
		local list = {}
		for k, v in pairs(set_or_list) do list[#list + 1] = (v == true) and k or v end
		table.sort(list, function(a, b) return by_name(by_key[a] or { name = a, key = a }, by_key[b] or { name = b, key = b }) end)
		return list
	end
	for _i, k in ipairs(sorted(own)) do put(k) end
	-- items before units in the "who has it" half
	local back_list = sorted(back)
	for _i, k in ipairs(back_list) do if k:find("^item:") then put(k) end end
	for _i, k in ipairs(back_list) do if not k:find("^item:") then put(k) end end
	return out
end

function catalogue.tag_text(e, back, by_key)
	local units, learn, items_n = 0, 0, 0
	for k in pairs(back) do
		local o = by_key[k]
		if o and o.cat == "units" then
			local learned = false
			for _i, l in ipairs(o.learns or {}) do if l == e.key then learned = true end end
			if learned then learn = learn + 1 else units = units + 1 end
		elseif o and o.cat == "items" then
			items_n = items_n + 1
		end
	end
	local lines = { caption(e.name), "" }
	if e.short then lines[#lines + 1] = ui.bold(e.short) end
	lines[#lines + 1] = e.desc ~= "" and ui.color(ui.MUTED, e.desc) or ui.color(ui.MUTED, tostring(_ "No description."))
	lines[#lines + 1] = ""
	if units > 0 then lines[#lines + 1] = string.format(tostring(_ "Units that have it: %d"), units) end
	if learn > 0 then lines[#lines + 1] = string.format(tostring(_ "Units that can learn it after their last level: %d"), learn) end
	if items_n > 0 then lines[#lines + 1] = string.format(tostring(_ "Items that give it: %d"), items_n) end
	return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Texts
-------------------------------------------------------------------------------

local DTYPES = { "blade", "pierce", "impact", "fire", "cold", "arcane" }

-- A unit type's page (built when first shown: it makes a unit to read its resistances)
function catalogue.unit_text(e, by_key)
	local ut = wesnoth.unit_types[e.unit_type]
	local cfg = ut.__cfg
	local out = { caption(ut.name), string.format(tostring(_ "Level %d %s, %s, cost %d"), ut.level, str(cfg.race),
		str(ut.alignment), ut.cost), string.format(tostring(_ "HP %d   MP %d   XP %d"), ut.max_hitpoints, ut.max_moves,
		ut.max_experience), "" }
	out[#out + 1] = ui.bold(_ "Attacks")
	for atk in wml.child_range(cfg, "attack") do
		local specials = {}
		for _i, s in ipairs(wml.get_child(atk, "specials") or {}) do
			if s[2].name and str(s[2].name) ~= "" then specials[#specials + 1] = str(s[2].name) end
		end
		out[#out + 1] = string.format("  %s %d-%d %s, %s%s", str(atk.description or atk.name), atk.damage or 0,
			atk.number or 0, str(atk.type), str(atk.range), #specials > 0 and (" — " .. table.concat(specials, ", ")) or "")
	end
	local function names(keys)
		local list = {}
		for _i, k in ipairs(keys) do
			if by_key[k] and by_key[k].cat == "abilities" then list[#list + 1] = strip(by_key[k].name) end
		end
		table.sort(list)
		return table.concat(list, ", ")
	end
	local has, learns = names(e.has), names(e.learns)
	if has ~= "" then out[#out + 1] = "\n" .. ui.bold(_ "Abilities") .. "\n  " .. has end
	if learns ~= "" then out[#out + 1] = "\n" .. ui.bold(_ "Can learn after its last level") .. "\n  " .. learns end
	local ok, u = pcall(wesnoth.units.create, { type = e.unit_type, random_traits = false, generate_name = false })
	if ok and u then
		local res = {}
		for _i, d in ipairs(DTYPES) do res[#res + 1] = string.format("%s %d%%", d, u:resistance_against(d)) end
		out[#out + 1] = "\n" .. ui.bold(_ "Resistances") .. "\n  " .. table.concat(res, ", ")
	end
	local adv = {}
	for _i, to in ipairs(ut.advances_to or {}) do
		local t = wesnoth.unit_types[to]
		if t then adv[#adv + 1] = str(t.name) end
	end
	if #adv > 0 then out[#out + 1] = "\n" .. ui.bold(_ "Advances to") .. "\n  " .. table.concat(adv, ", ") end
	if #adv == 0 then
		local amla = catalogue.amla_text(e.unit_type)
		if amla then out[#out + 1] = "\n" .. amla end
	end
	return table.concat(out, "\n")
end

-------------------------------------------------------------------------------
-- AMLAs and legacies (LotI: what a unit can pick after its last level)
-------------------------------------------------------------------------------

-- A unit type's AMLA [advancement]s, its own and its hidden Advancing<type>'s, once each (by id
-- and prerequisites: every legacy has its own awareness_dummy)
function catalogue.amlas(type_id)
	local out, seen = {}, {}
	for _i, t in ipairs({ type_id, "Advancing" .. type_id }) do
		local ut = wesnoth.unit_types[t]
		if ut then
			for adv in wml.child_range(ut.__cfg, "advancement") do
				local k = tostring(adv.id) .. "|" .. tostring(adv.require_amla)
				if adv.id and not seen[k] then
					seen[k] = true
					out[#out + 1] = adv
				end
			end
		end
	end
	return out
end

-- An AMLA step in numbers, worded as on item cards (items.step_line)
function catalogue.adv_line(a)
	local items = catalogue.items
	return items and items.step_line and items.step_line(a) or strip(a.description)
end

-- The legacy ids among advancements: LotI's {LEGACY_DISCOVERY X} adds awareness_dummy with
-- require_amla=X, one per legacy
local function legacy_ids(advs)
	local ids = {}
	for _i, a in ipairs(advs) do
		if a.id == "awareness_dummy" and a.require_amla then ids[tostring(a.require_amla):match("^%s*(.-)%s*$")] = true end
	end
	return ids
end

local function needs_of(a)
	local list = {}
	for n in tostring(a.require_amla or ""):gmatch("[^,]+") do
		n = n:match("^%s*(.-)%s*$") -- LotI writes some as "undead_legacy, UL1"
		if n ~= "" then list[#list + 1] = n end
	end
	return list
end

-- Sorts advancements out: legacy_of[a] is the legacy a step belongs to (it needs the legacy,
-- or a step that does); open[a] is true when picking AMLAs alone can reach it, false when it
-- needs something only an item gives (a book's own id) or the hidden workaround (backup_amla)
local function classify(advs)
	local legacies = legacy_ids(advs)
	local by_id = {}
	for _i, a in ipairs(advs) do
		if a.id ~= "awareness_dummy" then by_id[a.id] = by_id[a.id] or a end
	end
	local legacy_of, open, busy = {}, {}, {}
	local function visit(a)
		if open[a] ~= nil then return end
		if busy[a] then open[a] = false return end
		busy[a] = true
		local ok, leg = a.id ~= "backup_amla", nil
		for _j, n in ipairs(needs_of(a)) do
			if legacies[n] then leg = n
			elseif n ~= "awareness" then
				local b = by_id[n]
				if not b then ok = false
				else
					visit(b)
					ok = ok and open[b]
					leg = leg or legacy_of[b]
				end
			end
		end
		legacy_of[a], open[a], busy[a] = leg, ok, nil
	end
	for _i, a in ipairs(advs) do if a.id ~= "awareness_dummy" then visit(a) end end
	return legacy_of, open
end

-- Adds each legacy's steps to into[legacy_id][adv_id]
function catalogue.collect_legacies(advs, into)
	local legacy_of, open = classify(advs)
	for a, leg in pairs(legacy_of) do
		if leg and open[a] then
			into[leg] = into[leg] or {}
			into[leg][a.id] = into[leg][a.id] or a
		end
	end
end

-- "Legacy of Kings": the name the steps' descriptions end with, else the id made readable
function catalogue.legacy_name(lid, steps)
	for _i, a in pairs(steps or {}) do
		local n = str(a.description):match("%(([^()]*[Ll]egacy[^()]*)%)%s*$")
		if n then return n end
	end
	return (lid:gsub("_", " "):gsub("^%l", string.upper))
end

-- A legacy's steps in the order they unlock (each needs the one before)
function catalogue.legacy_text(name, steps)
	local by_need, first = {}, {}
	for id, a in pairs(steps) do
		local prev
		for _i, n in ipairs(needs_of(a)) do if steps[n] then prev = n end end
		if prev then by_need[prev] = by_need[prev] or {}; table.insert(by_need[prev], id)
		else first[#first + 1] = id end
	end
	table.sort(first)
	local lines, n = {}, 0
	local function walk(id)
		n = n + 1
		local times = tonumber(steps[id].max_times) or 1
		lines[#lines + 1] = ui.color(ui.GOLD, tostring(n) .. ".") .. " " .. catalogue.adv_line(steps[id])
			.. (times > 1 and ("  " .. ui.small(ui.color(ui.MUTED, string.format(tostring(_ "(up to %d times)"), times)))) or "")
		local nexts = by_need[id] or {}
		table.sort(nexts)
		for _i, nx in ipairs(nexts) do walk(nx) end
	end
	for _i, id in ipairs(first) do walk(id) end
	return caption(name) .. "\n\n" .. ui.color(ui.MUTED, tostring(_ "Each unit has 1 of 12 at random (not undead, mechanical, elemental). First AMLA reveals it; each next AMLA can take a step. Every step: +3 max HP, full heal, +20% XP to the next."))
		.. "\n\n" .. ui.bold(_ "Steps") .. "\n" .. table.concat(lines, "\n")
end

-- LotI gives units without their own LotI AMLAs (mainline types and the like) these, plus the
-- legacies, when they first level (loti/_main.cfg, "makes non-mainline/non-LotI units able to
-- have legacies")
catalogue.GENERIC_AMLAS = {
	{ _ "+2% blade, pierce and impact resistance", 3 },
	{ _ "Dodge +2%", 5 },
	{ _ "+1 move", 2 },
}

-- The AMLA section of a max-level unit's page: what it can pick after its last level. Leaves
-- out the legacy chains (one line points to Legacies) and the options only an item unlocks
-- (a book's AMLAs need the book's own id, which no advancement gives).
function catalogue.amla_text(type_id)
	local ut = wesnoth.unit_types[type_id]
	if not ut then return nil end
	local advs = catalogue.amlas(type_id)
	local legacy_of, open = classify(advs)
	local lines, number_of = {}, {}
	local function line(desc, times, after)
		local extra = {}
		if times < 0 then extra[#extra + 1] = tostring(_ "any number of times")
		elseif times > 1 then extra[#extra + 1] = string.format("×%d", times) end
		if after and #after > 0 then extra[#extra + 1] = string.format(tostring(_ "after %s"), table.concat(after, ", ")) end
		lines[#lines + 1] = ui.color(ui.GOLD, tostring(#lines + 1) .. ".") .. " " .. desc
			.. (#extra > 0 and ("  " .. ui.small(ui.color(ui.MUTED, "(" .. table.concat(extra, "; ") .. ")"))) or "")
		return #lines
	end
	for _i, a in ipairs(advs) do
		if open[a] and not legacy_of[a] and strip(a.description) ~= "" then
			local after = {}
			for _j, n in ipairs(needs_of(a)) do
				if number_of[n] then after[#after + 1] = tostring(number_of[n]) end
			end
			number_of[a.id] = line(catalogue.adv_line(a), tonumber(a.max_times) or 1, after)
		end
	end
	local predefined = false
	for dummy in wml.child_range(wml.get_child(ut.__cfg, "abilities") or {}, "dummy") do
		if dummy.id == "LotI_era_has_predefined AMLAs" then predefined = true end
	end
	local hidden = wesnoth.unit_types["Advancing" .. type_id]
	if hidden then
		for dummy in wml.child_range(wml.get_child(hidden.__cfg, "abilities") or {}, "dummy") do
			if dummy.id == "LotI_era_has_predefined AMLAs" then predefined = true end
		end
	end
	if not predefined then
		for _i, g in ipairs(catalogue.GENERIC_AMLAS) do line(tostring(g[1]), g[2]) end
	end
	local w = rawget(_G, "wc3")
	local no_legacy = w and w.unit_rules and w.unit_rules.NO_LEGACY_RACES or {}
	if no_legacy[ut.race] then
		lines[#lines + 1] = "• " .. ui.color(ui.MUTED, _ "no legacy (its race gets none)")
	else
		lines[#lines + 1] = "• " .. tostring(_ "the steps of its legacy, one of twelve given at random (see Legacies)")
	end
	return ui.bold(_ "After its last level (AMLA)") .. "\n" .. table.concat(lines, "\n")
end

-- "Level 2 of 3" / "Not trained"
function catalogue.training_level(training, i, side)
	local level = training.get_level(side, i)
	if level <= 0 then return tostring(_ "Not trained") end
	return string.format(tostring(_ "Level %d of %d"), level, #training.get_trainer(i).grade - 1)
end

local TRAINING_NOTE = _ "Each recruit rolls these when it is recruited. Training you get later doesn't change units you already have."

-- Everything the side's recruits get now, on one page
function catalogue.training_overview(training, side)
	local out, untrained = { caption(_ "Your training"), "" }, {}
	for i, trainer in ipairs(training.get_list()) do
		local level = training.get_level(side, i)
		if level > 0 then
			out[#out + 1] = ui.color(ui.GOLD, ui.bold(trainer.name)) .. "  " .. catalogue.training_level(training, i, side)
				.. "\n" .. str(training.generate_message(i, level).message) .. "\n"
		else
			untrained[#untrained + 1] = str(trainer.name)
		end
	end
	if #untrained > 0 then
		out[#out + 1] = ui.color(ui.MUTED, string.format(tostring(_ "Not trained: %s"), table.concat(untrained, ", "))) .. "\n"
	end
	out[#out + 1] = ui.color(ui.MUTED, TRAINING_NOTE)
	return table.concat(out, "\n")
end

-- side nil: without marking a level (search text)
function catalogue.training_text(training, i, side)
	local trainer = training.get_trainer(i)
	local current = side and training.get_level(side, i) or -1
	local out = { caption(trainer.name), side and ui.color(ui.GOLD, catalogue.training_level(training, i, side)) .. "\n" or "" }
	for grade = 1, #trainer.grade - 1 do
		local m = training.generate_message(i, grade)
		local block = ui.bold(m.caption or "") .. "\n" .. str(m.message)
		if grade == current then
			block = ui.color("#00FF00", ui.bold(tostring(m.caption or "") .. "  ◄ " .. tostring(_ "yours")) .. "\n" .. str(m.message))
		end
		out[#out + 1] = block .. "\n"
	end
	out[#out + 1] = ui.color(ui.MUTED, TRAINING_NOTE)
	return table.concat(out, "\n")
end

function catalogue.mechanics_pages(src)
	local config = src.config or {}
	return {
		{ title = _ "General", icon = "icons/wc3-page-general.png", text = table.concat({
			tostring(_ "<b>Gold carryover</b>: 15%, split evenly between players; none if negative. The early finish bonus beats village control."),
			tostring(_ "<b>Autorecall</b>: <b>heroic</b> units are recalled free at each scenario start (up to castle size)."),
			tostring(_ "<b>Recall cost</b>: lower for units costing under 17 gold."),
			tostring(_ "<b>Upkeep</b>: none for <b>heroic</b> units and units holding a loyal item."),
			tostring(_ "<b>Bonus points</b>: 1 per player on each map. A player unit picks it up: an item, a unit or training."),
		}, "\n\n") },
		{ title = _ "Training", icon = "items/dummy.png", text = table.concat({
			tostring(_ "Applies to units recruited after you get it, never to older ones. The Trainings category lists every level; yours in green."),
			tostring(_ "<b>Each recruit</b> rolls separately; a unit that got some has the <b>trained</b> trait."),
			tostring(_ "<b>Army discipline</b>: scenarios 1-3, each training level you own gives a 2-4% chance that a trainer is advanced (2 levels). From scenario 4 all are."),
		}, "\n\n") },
		{ title = _ "Factions", icon = "icons/wc3-page-factions.png", text = tostring(_ "Each faction pairs two mainline factions: one with a healer (Drakes, Dunefolk, Rebels, Loyalists), one without (Orcs, Dwarves, Undead). Recruits come in pairs: sometimes you must recruit one to unlock the other. Heroes, deserters and random leaders depend on the faction; items don't.") },
		{ title = _ "Items: slots and the stash", icon = "icons/wc3-page-items.png", text = table.concat({
			tostring(_ "From invest, the shop, map events and enemies. They wait in your stash. The Items category lists them all."),
			tostring(_ "<b>Slots</b>: 1 per level, max 4. Level 0: none."),
			tostring(_ "<b>Equip</b>: right-click a unit, Items..., pick, Equip."),
			tostring(_ "<b>Full</b>: equipping asks which item to replace; that item is destroyed."),
			tostring(_ "<b>Death</b>: the unit's items are lost."),
			tostring(_ "<b>Stash</b>: one per player. Send items to another player from the Items screen."),
			tostring(_ "<b>Books and potions</b>: used once, permanent, no slot."),
			tostring(_ "<b>Counter-attacks</b>: set on the Items screen."),
			tostring(_ "<b>Enemies</b> carry items too and may drop one when killed."),
		}, "\n\n") },
		{ title = _ "Items: effects explained", icon = "icons/wc3-page-effects.png", text = table.concat({
			tostring(_ "<b>Weapons</b>: a melee weapon boosts every non-magic melee attack, a ranged one every non-magic ranged attack, a legendary one all non-magic attacks."),
			tostring(_ "<b>Magic attacks</b>: ranged fire, cold and arcane, plus spell-like ones (ensnare, thorns). Only bonuses that name magic attacks reach them."),
			tostring(_ "<b>Non-magic attacks</b>: all others."),
			tostring(_ "<b>Dodge X%</b>: enemies hit X% less often. Multiplies; chance to be hit stays at least 20%."),
			tostring(_ "<b>Armour X%</b>: +X% blade and pierce, +X/2% impact resistance. Multiplies."),
			tostring(_ "<b>Resistance caps</b>: blade/pierce/impact 80%, fire/cold 90%, arcane 70%."),
			tostring(_ "<b>Penetration</b>: enemies it attacks lose that much resistance, down to -80%."),
			tostring(_ "<b>Suck X</b>: +X HP per non-magic hit. <b>Spell suck X</b>: per magic hit."),
			tostring(_ "<b>Riposte</b>: an enemy miss means your next strike hits. <b>Parry</b>: enemy chance to hit -X%."),
			tostring(_ "<b>Pierce through</b>: also hurts the enemy behind the target."),
			tostring(_ "<b>Devastating blow</b>: a chance per hit to take 20% of the target's HP; can't kill."),
			tostring(_ "<b>Strikes merge into 1</b>: one strike dealing all strikes' damage."),
			tostring(_ "<b>Extra attack</b>: a new attack copied from its strongest one."),
			tostring(_ "<b>Set bonus</b>: extra effects while it also wears the named item."),
			tostring(_ "<b>% bonuses</b> on one attack multiply, in equip order."),
		}, "\n\n") },
		{ title = _ "Fords", icon = "icons/wc3-page-fords.png", text = table.concat({
			tostring(_ "Patches of very shallow water on land: ponds beside villages, inlets from the sea and pools on the way to the enemy. Every map has different ones."),
			tostring(_ "<b>Land units</b>: a ford is the same as grass. It doesn't slow them down or make them easier to hit."),
			tostring(_ "<b>Merfolk and nagas</b>: a ford is shallow water, so it costs 1 move and gives them 60% defense, against 30% on grass."),
		}, "\n\n") },
		{ title = _ "Cannon and Village Levy", icon = "scenery/wc3-cannon.png", text = string.format(tostring(
			_ "Two upgrades from the shop.\n\n<b>Cannon</b>: a castle hex on every map. A unit that starts its turn there (not a leader) flies until the turn ends: all terrain except walls costs it 1 move. If it ends the turn where it can't stand, it lands on the nearest free hex.\n\n<b>Village Levy</b>: recruit at a village. One of your units must start its turn on a village you own, then move off; right-click the village to recruit there at the normal price. Once per turn for each purchase, and not with an enemy within %d hexes."),
			config.levy_enemy_distance or 3) },
		{ title = _ "Blacksmith", icon = "items/anvil.png", text = string.format(tostring(
			_ "Bought in the shop. A blacksmith hex sits next to your keep on every map: right-click it to work on items in your stash. You have %d smith charges per map, and %d more for each further Blacksmith you buy. Everything below uses one.\n\n<b>Melt</b>: an item becomes a random lower-quality one. The lowest-quality items can't be melted.\n\n<b>Fuse</b>: %d items become one random item, usually better than any of them if they are about equally good. A strong item with weak ones gives less.\n\n<b>Scrap</b>: any item for %d%% of its shop price.\n\nPotions and books can only be scrapped."),
			config.blacksmith_charges_first or 4, config.blacksmith_charges_more or 3, config.fuse_count or 3, config.blacksmith_scrap_pct or 25) },
	}
end

-- Settings entries. A toggle has setting = { get(), set(v) }; others are information only.
function catalogue.settings(src)
	local s = src.settings or {}
	local function onoff(v) return v and tostring(_ "On") or tostring(_ "Off") end
	local list = {
		{ id = "pickup_confirm", name = _ "Ask before picking up items",
			about = _ "Ask before a unit picks up an item it walked onto. Kept on this computer.",
			setting = s.pickup_confirm },
		{ id = "debug", name = _ "Enable detailed logging",
			about = _ "Writes more detail to the game's log.", setting = s.debug },
		{ id = "difficulty", name = _ "Difficulty", about = _ "Chosen when the campaign started.", value = s.difficulty },
		{ id = "markers", name = _ "Unit markers", about = _ "Set when the campaign started.", value = s.markers },
		{ id = "pickup", name = _ "Experimental pickup", about = _ "Set when the campaign started.", value = s.pickup },
	}
	for _i, e in ipairs(list) do
		e.text = function()
			local v = e.setting and onoff(e.setting.get()) or str(e.value)
			e.sub = v
			return caption(e.name) .. "\n\n" .. tostring(e.about) .. "\n\n" .. ui.bold(_ "Now:") .. " " .. v
				.. (e.setting and ("\n\n" .. ui.color(ui.MUTED, tostring(_ "Press Change to switch it."))) or "")
		end
		e.sub = e.setting and onoff(e.setting.get()) or str(e.value)
		e.search = tostring(e.about)
	end
	return list
end

-------------------------------------------------------------------------------
-- Searching
-------------------------------------------------------------------------------

-- The entries of one category matching a query (every word must appear), at most `cap`.
-- Returns the list and the total number of matches.
function catalogue.find(data, cat, query, cap)
	local words = {}
	for w in tostring(query or ""):lower():gmatch("%S+") do words[#words + 1] = w end
	local out, total = {}, 0
	for _i, e in ipairs(data.entries[cat] or {}) do
		local ok = true
		for _j, w in ipairs(words) do
			if not e.search:find(w, 1, true) then ok = false break end
		end
		if ok then
			total = total + 1
			if not cap or #out < cap then out[#out + 1] = e end
		end
	end
	return out, total
end

-- Item kinds of the WoCopedia's menu, in its order (the first shows all)
catalogue.ITEM_KINDS = {
	function() return true end,
	function(items, it) return items.kind(it) == "weapon" and it.attune == "melee" end,
	function(items, it) return items.kind(it) == "weapon" and it.attune == "ranged" end,
	function(items, it) return items.kind(it) == "weapon" and it.attune ~= "melee" and it.attune ~= "ranged" end,
	function(items, it) return items.kind(it) == "gear" end,
	function(items, it) return items.kind(it) == "book" end,
}

-- An entry's text, built on first use
function catalogue.text_of(data, e)
	if e.unit_type and not e.text then e.text = function() return catalogue.unit_text(e, data.by_key) end end
	if type(e.text) == "function" then
		-- built every time: the current value, or the current training level (it was built once
		-- per map until 0.27, so training gained later that map still showed the old level)
		if e.cat == "settings" or e.live then return e.text() end
		e.text = e.text()
	end
	return e.text or ""
end

return catalogue
