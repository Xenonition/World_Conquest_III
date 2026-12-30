-- What a run leaves for the next one: its items (Heirlooms) and its living units (Veterans). A veteran comes
-- back in its level 1 form with its name, traits, the training it rolled as a recruit and up to
-- config.veteran_bonuses of its shrine and Build a Hero bonuses; levels, advancements, legacies and items stay
-- behind.

local veterans = {}

local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")

-- The level 1 type a unit type grew from. origin: the type it joined as, if known. Types that never were
-- level 1 come back as their lowest form.
function veterans.first_form(type_id, origin)
	local function level(id) return wesnoth.unit_types[id] and wesnoth.unit_types[id].level end
	if origin and level(origin) == 1 then return origin end
	local lowest, seen, queue = type_id, { [type_id] = true }, { type_id }
	while #queue > 0 do
		local id = table.remove(queue, 1)
		if level(id) == 1 then return id end
		if level(id) < level(lowest) then lowest = id end
		local from = {}
		for _i, f in ipairs(wesnoth.unit_types[id].advances_from or {}) do
			if not seen[f] and level(f) and level(f) >= 1 and not f:find("^Advancing") then
				seen[f] = true
				from[#from + 1] = f
			end
		end
		byte_order.sort(from, function(f) return f end)
		for _i, f in ipairs(from) do queue[#queue + 1] = f end
	end
	return lowest
end

local function effect_text(e) return wml.tostring { wml.tag.effect(e) } end

-- The number in config.shrine_buffs of the bonus a modification came from, or nil
function veterans.buff_index(tag, mod)
	local pool = wc3.config.shrine_buffs
	if tag == "trait" then
		-- strong, quick and the like are in the pool too, but units also have them from birth: always kept as traits
		if not tostring(mod.id or ""):find("^wc3_") then return nil end
		for i, b in ipairs(pool) do if b.trait and b.trait.id == mod.id then return i end end
	elseif tag == "object" then
		local n = tostring(mod.id or ""):match("^wc3_gacha_(%d+)$") or tostring(mod.id or ""):match("^wc3_shrine_(%d+)$")
		if n then return pool[tonumber(n)] and tonumber(n) end
		-- a shrine's object had no id before 0.35
		if not mod.id and #mod == 1 and mod[1][1] == "effect" then
			for i, b in ipairs(pool) do
				if b.effect and effect_text(b.effect) == effect_text(mod[1][2]) then return i end
			end
		end
	end
end

-- A unit as the player's file keeps it
function veterans.record(u)
	local cfg = u.__cfg
	local form = veterans.first_form(u.type, u.variables.wc3_origin)
	local rec = { type = form, was = u.type, name = u.name, gender = u.gender, level = u.level }
	local buffs = {}
	for _i, m in ipairs(wml.get_child(cfg, "modifications") or {}) do
		local index = veterans.buff_index(m[1], m[2])
		if index then buffs[#buffs + 1] = index
		elseif m[1] == "trait" then rec[#rec + 1] = wml.tag.trait(m[2]) end
	end
	rec.buffs = table.concat(buffs, ",")
	return rec
end

local function eligible(u) return not u.canrecruit and not u.variables.wc3_is_caravan and wesnoth.unit_types[u.type] ~= nil end

-- Everything a side could bring back. Reads the game only.
function veterans.snapshot(side_num)
	local units, items = {}, wc3.items.stash(side_num)
	for _i, list in ipairs { wesnoth.units.find_on_map { side = side_num }, wesnoth.units.find_on_recall { side = side_num } } do
		for _j, u in ipairs(list) do
			for _k, e in ipairs(wc3.items.equipped(u)) do items[#items + 1] = e.id end
			if eligible(u) then units[#units + 1] = { level = u.level, xp = u.experience, rec = veterans.record(u) } end
		end
	end
	for i, e in ipairs(units) do e.i = i end
	table.sort(units, function(a, b)
		if a.level ~= b.level then return a.level > b.level end
		if a.xp ~= b.xp then return a.xp > b.xp end
		return a.i < b.i
	end)
	local keep = { items = table.concat(items, ",") }
	for _i, e in ipairs(units) do keep[#keep + 1] = wml.tag.unit(e.rec) end
	return keep
end

-- The units and items of a player's file that this version still knows
function veterans.offers(p)
	local keep, units, items, seen = wml.get_child(p, "keep") or {}, {}, {}, {}
	for rec in wml.child_range(keep, "unit") do
		if wesnoth.unit_types[rec.type] then units[#units + 1] = rec end
	end
	for id in tostring(keep.items or ""):gmatch("[^,]+") do
		if wc3.items.get(id) and not seen[id] then
			seen[id] = true
			items[#items + 1] = id
		end
	end
	return units, items
end

function veterans.buffs(rec)
	local list = {}
	for n in tostring(rec.buffs or ""):gmatch("%d+") do
		if wc3.config.shrine_buffs[tonumber(n)] then list[#list + 1] = tonumber(n) end
	end
	return list
end

-- The veteran, not on the map yet. buffs: the bonuses it keeps, as numbers. Synced code only when it is to be
-- placed; the window makes one to describe it.
function veterans.create(rec, side_num, buffs)
	local mods, heroic = { wml.tag.advancement { wc2_scenario.experience_penalty() } }, false
	for trait in wml.child_range(rec, "trait") do
		mods[#mods + 1] = wml.tag.trait(trait)
		heroic = heroic or trait.id == "heroic"
	end
	if not heroic and wc2_heroes.trait_heroic then table.insert(mods, 2, wml.tag.trait(wc2_heroes.trait_heroic)) end
	mods[#mods + 1] = wc2_heroes.hero_overlay_object()
	local u = wesnoth.units.create {
		type = rec.type, side = side_num, name = rec.name, gender = rec.gender, random_traits = false,
		wml.tag.modifications(mods),
	}
	local ids = {}
	for i, n in ipairs(buffs or {}) do if i <= wc3.config.veteran_bonuses then ids[#ids + 1] = tostring(n) end end
	wc3.gacha_hero.apply_bonuses(u, ids)
	u.hitpoints, u.moves = u.max_hitpoints, u.max_moves
	return u
end

function veterans.init()
	-- the type a unit joined as, for its way back down
	wesnoth.game_events.add_repeating("advance", function()
		local ec = wesnoth.current.event_context
		local u = ec.x1 and wesnoth.units.get(ec.x1, ec.y1)
		if u and wc2_scenario.is_human_side(u.side) and not u.variables.wc3_origin then u.variables.wc3_origin = u.type end
	end)
end

return veterans
