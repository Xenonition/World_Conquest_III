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

local catalogue = {}

catalogue.CATEGORIES = {
	{ id = "mechanics", name = _ "Game mechanics" },
	{ id = "items", name = _ "Items" },
	{ id = "units", name = _ "Units" },
	{ id = "legacies", name = _ "Legacies" },
	{ id = "abilities", name = _ "Abilities" },
	{ id = "specials", name = _ "Weapon specials" },
	{ id = "trainings", name = _ "Trainings" },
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

-------------------------------------------------------------------------------
-- Building
-------------------------------------------------------------------------------

-- sources (tests pass their own): items, config, unit_pool, training, era, side,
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
	local function note_ability(tag, cfg)
		if not cfg.id or cfg.id == "" or not cfg.name or str(cfg.name) == "" then return nil end
		local key = "ability:" .. cfg.id
		local e = by_key[key] or add { key = key, cat = "abilities", name = str(cfg.name),
			sub = tag, icon = "icons/potion_green_small.png", desc = str(cfg.description),
			search = str(cfg.description) }
		if e.desc == "" and cfg.description then e.desc = str(cfg.description) end
		return key
	end
	local function note_special(tag, cfg)
		if not cfg.id or cfg.id == "" or not cfg.name or str(cfg.name) == "" then return nil end
		local key = "special:" .. cfg.id
		local e = by_key[key] or add { key = key, cat = "specials", name = str(cfg.name),
			sub = tag, icon = "icons/potion_red_small.png", desc = str(cfg.description),
			search = str(cfg.description) }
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
		add { key = "mechanics:" .. i, cat = "mechanics", name = p.title, icon = "help/closed_section.png",
			text = caption(p.title) .. "\n\n" .. p.text, search = strip(p.text), order = i }
	end

	-- Items
	local items = src.items
	if items then
		for id, item in pairs(items.catalog()) do
			local abil, spec = {}, {}
			scan(item, abil, spec)
			local e = add { key = "item:" .. id, cat = "items", name = str(item.name),
				sub = str(items.kind_label(item)), icon = item.image or "items/chest.png",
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
	local unit_ids = {}
	if src.unit_pool then
		for _i, id in ipairs(src.unit_pool.get_range(0, 10)) do unit_ids[#unit_ids + 1] = id end
	end
	for _i, f in ipairs(src.era and src.era.factions_wml or {}) do
		for p in wml.child_range(f, "pair") do
			for id in tostring(p.types or ""):gmatch("[^,]+") do unit_ids[#unit_ids + 1] = id end
		end
	end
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
			icon = "units/unknown-unit-cropped.png", text = text, search = strip(text) }
	end

	-- Trainings
	local training = src.training
	if training then
		for i, trainer in ipairs(training.get_list()) do
			add { key = "training:" .. i, cat = "trainings", name = str(trainer.name),
				icon = trainer.image or "items/book2.png", order = i,
				text = function() return catalogue.training_text(training, i, src.side) end,
				search = strip(catalogue.training_text(training, i, src.side)) }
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
		for k in pairs(abil) do lines[#lines + 1] = strip(by_key[k].name) .. ": " .. strip(by_key[k].desc) end
		local e = add { key = "buff:" .. i, cat = "buffs", name = str(buff.name), order = i,
			sub = string.format(tostring(_ "weight %d"), buff.weight or 1), icon = "items/altar.png",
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
			local side = src.side and wesnoth.sides[src.side]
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
		if cat == "mechanics" or cat == "trainings" or cat == "buffs" or cat == "factions" or cat == "settings"
			or cat == "legacies" then
			table.sort(list, function(a, b) return a.order < b.order end)
		else
			table.sort(list, by_name)
		end
	end
	return { entries = entries, by_key = by_key }
end

-- The keys an entry links to: its own (abilities, specials, set items...) first, then who has
-- or gives it; unit advancements both ways. At most 80.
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
	while #out > 80 do table.remove(out) end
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
	local lines = { caption(e.name), "", e.desc ~= "" and e.desc or ui.color(ui.MUTED, tostring(_ "No description.")), "" }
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
		lines[#lines + 1] = ui.color(ui.GOLD, tostring(n) .. ".") .. " " .. strip(steps[id].description)
			.. (times > 1 and ("  " .. ui.small(ui.color(ui.MUTED, string.format(tostring(_ "(up to %d times)"), times)))) or "")
		local nexts = by_need[id] or {}
		table.sort(nexts)
		for _i, nx in ipairs(nexts) do walk(nx) end
	end
	for _i, id in ipairs(first) do walk(id) end
	return caption(name) .. "\n\n" .. ui.color(ui.MUTED, tostring(_ "Every unit gets one of the twelve legacies at random when it first enters play (undead, mechanical and elemental units get none). After its last level, its first AMLA reveals the legacy; each further AMLA can then take the next step. Every step also gives +3 HP, a full heal and +20% XP to the next."))
		.. "\n\n" .. ui.bold(_ "Steps") .. "\n" .. table.concat(lines, "\n")
end

-- LotI gives units without their own LotI AMLAs (mainline types and the like) these, plus the
-- legacies, when they first level (loti/_main.cfg, "makes non-mainline/non-LotI units able to
-- have legacies")
local _loti = wesnoth.textdomain "wesnoth-loti-era"
catalogue.GENERIC_AMLAS = {
	{ _loti "better protected from physical blows (2% better resistances)", 3 },
	{ _loti "better at blocking (lowering the chance to be hit by 2%)", 5 },
	{ _loti "faster", 2 },
}

-- The AMLA section of a max-level unit's page: what it can pick after its last level. Leaves
-- out the legacy chains (one line points to Legacies) and the options only an item unlocks
-- (a book's AMLAs need the book's own id, which no advancement gives).
function catalogue.amla_text(type_id)
	local ut = wesnoth.unit_types[type_id]
	if not ut then return nil end
	local advs = catalogue.amlas(type_id)
	local legacy_of, open = classify(advs)
	local desc_of = {}
	for _i, a in ipairs(advs) do desc_of[a.id] = strip(a.description) end
	local lines = {}
	local function line(desc, times, after)
		local extra = {}
		if times < 0 then extra[#extra + 1] = tostring(_ "any number of times")
		elseif times > 1 then extra[#extra + 1] = string.format(tostring(_ "up to %d times"), times) end
		for _i, d in ipairs(after or {}) do extra[#extra + 1] = string.format(tostring(_ "after: %s"), d) end
		lines[#lines + 1] = "• " .. desc
			.. (#extra > 0 and ("  " .. ui.small(ui.color(ui.MUTED, "(" .. table.concat(extra, "; ") .. ")"))) or "")
	end
	for _i, a in ipairs(advs) do
		if open[a] and not legacy_of[a] and desc_of[a.id] ~= "" then
			local after = {}
			for _j, n in ipairs(needs_of(a)) do
				if desc_of[n] and desc_of[n] ~= "" then after[#after + 1] = desc_of[n] end
			end
			line(desc_of[a.id], tonumber(a.max_times) or 1, after)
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

function catalogue.training_text(training, i, side)
	local trainer = training.get_trainer(i)
	local current = side and training.get_level and training.get_level(side, i) or -1
	local out = { caption(trainer.name), "" }
	for grade = 1, #trainer.grade - 1 do
		local m = training.generate_message(i, grade)
		local block = ui.bold(m.caption or "") .. "\n" .. str(m.message)
		if grade == current then block = ui.color("#00FF00", block) end
		out[#out + 1] = block .. "\n"
	end
	out[#out + 1] = ui.color(ui.MUTED, tostring(_ "Your current level is shown in green. Training applies to units recruited after it."))
	return table.concat(out, "\n")
end

function catalogue.mechanics_pages(src)
	local config = src.config or {}
	return {
		{ title = _ "General", text = table.concat({
			tostring(_ "<b>Gold</b>\nCarryover rate is 15% and split evenly among players. Negative amounts will not carry over. Early finish bonus is superior to village control, but it is not directly related to the carryover amount."),
			tostring(_ "<b>Autorecall</b>\nUnits with the <b>heroic</b> trait are recalled at the start of each scenario with no cost (up to castle size)."),
			tostring(_ "<b>Recall Cost</b>\nUnits costing less than 17 gold are cheaper to recall."),
			tostring(_ "<b>Upkeep</b>\nUnits with the <b>heroic</b> trait or wearing a World Conquest <b>artifact</b> have free upkeep."),
			tostring(_ "<b>Bonus Points</b>\nIn every scenario the game generates as many bonus points on the map as there are players in the game, the bonus points can be picked up by player units and either contain artifacts, loyal units, or training."),
		}, "\n\n") },
		{ title = _ "Training", text = table.concat({
			tostring(_ "Training improves newly recruited units, it has no effect on already recruited units. Each trainer has levels; the Trainings category lists what every level does, with yours in green."),
			tostring(_ "<b>Training</b>\nEvery time you recruit a new unit, your training levels will be applied. If a unit gains training benefits, you can see them with the trait \"trained\". Each unit’s chance of gaining training benefits is independent of another’s."),
			tostring(_ "<b>Army discipline</b>\nAt scenarios 1 to 3, for each training level players already own, trainers found have 2% to 4% chance to become advanced trainers (provide 2 levels). Becomes irrelevant from scenario 4 onwards because all trainers will always be advanced."),
		}, "\n\n") },
		{ title = _ "Factions", text = tostring(_ "The World Conquest era consists of factions that are built from pairs of mainline factions. One faction will have a healer available (Drakes, Dunefolk, Rebels and Loyalists) and one will not (Orcs, Dwarves and Undead). The recruit list is also organized in pairs so that sometimes you will have to recruit a different unit before you can recruit the units that you want. The available heroes, deserters, and random leaders also depend on your factions; the items you can get do not depend on the faction you choose.") },
		{ title = _ "Items: slots and the stash", text = table.concat({
			tostring(_ "Items make a unit stronger. They come from invest, the shop, map events and enemies, and wait in your stash until you equip them. The Items category lists every one."),
			tostring(_ "<b>Slots</b>: a unit has one item slot per level, up to 4. Level 0 units carry no items."),
			tostring(_ "<b>Equipping</b>: right-click your unit, Items..., pick an item from your stash and press Equip. A weapon item asks which attack of its range takes it."),
			tostring(_ "<b>Replacing</b>: when every slot is full, equipping asks which item to replace. The replaced item is destroyed."),
			tostring(_ "<b>Death</b>: a unit that dies loses its items."),
			tostring(_ "<b>Stash</b>: each player has one. Send items to another player from the Items screen at any time."),
			tostring(_ "<b>Books and potions</b>: used once for a permanent effect. They take no slot."),
			tostring(_ "<b>Counter-attacks</b>: the Items screen also sets which attacks a unit fights back with."),
			tostring(_ "<b>Enemies</b> can carry items too. When one dies, it may drop one of them."),
		}, "\n\n") },
		{ title = _ "Items: effects explained", text = table.concat({
			tostring(_ "<b>Chosen attack</b>: a weapon item adds its bonuses to the one attack picked when it was equipped: a melee attack for melee weapons, a ranged one for ranged weapons, any attack for legendary weapons."),
			tostring(_ "<b>Magic attacks</b>: ranged fire, cold and arcane attacks, and a few spell-like attacks such as ensnare or thorns. They only get bonuses that name magic attacks; weapon items and other damage bonuses never apply to them."),
			tostring(_ "<b>Non-magic attacks</b>: every other attack."),
			tostring(_ "<b>Dodge X%</b>: enemies hit X% less often. Several dodge effects multiply. Chance to be hit never goes below 20% this way."),
			tostring(_ "<b>Armour X%</b>: X% less blade and pierce damage taken and half that against impact. Several armour effects multiply."),
			tostring(_ "<b>Resistance</b>: added to the unit's resistance. Resistances stop at 80% for blade, pierce and impact, 90% for fire and cold, and 70% for arcane."),
			tostring(_ "<b>Penetration</b>: enemies this unit attacks have that much less resistance of that type, down to -80%."),
			tostring(_ "<b>Suck X</b>: heals the attacker X HP on each hit with a non-magic attack. <b>Spell suck X</b> does the same for magic attacks."),
			tostring(_ "<b>Riposte</b> (LotI): when the enemy misses this unit, the unit hits back for sure. Not the same as <b>parry</b>, which lowers the enemy's chance to hit."),
			tostring(_ "<b>Pierce through</b> (LotI): the attack also hurts the enemy standing behind the target."),
			tostring(_ "<b>Devastating blow</b>: a chance on each hit that the target loses a fifth of its current HP. It can't kill."),
			tostring(_ "<b>Strikes merge into one</b>: the attack hits once, for the damage of all its strikes together."),
			tostring(_ "<b>Extra attack</b>: the unit gains a new attack built from its strongest one."),
			tostring(_ "<b>Set bonus</b>: extra effects while the unit also wears the named item."),
			tostring(_ "<b>Percent bonuses</b> on the same attack multiply, in the order the items were equipped."),
		}, "\n\n") },
		{ title = _ "Blacksmith", text = string.format(tostring(
			_ "Bought once in the shop. A blacksmith hex appears next to your keep on every map: right-click it to melt an item from your stash. The item is destroyed and a random item of lower quality is forged from it. You can melt %d items per map. Items already at the lowest quality can't be melted."),
			config.blacksmith_melts_per_map or 4) },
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

-- An entry's text, built on first use
function catalogue.text_of(data, e)
	if e.unit_type and not e.text then e.text = function() return catalogue.unit_text(e, data.by_key) end end
	if type(e.text) == "function" then
		if e.cat == "settings" then return e.text() end -- shows the current value every time
		e.text = e.text()
	end
	return e.text or ""
end

return catalogue
