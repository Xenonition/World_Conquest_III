-- The Wildcard faction (era/factions/The_Wildcard.cfg): its recruit list is rolled when the
-- campaign starts. Eight roles, two units each, which become its eight recruit pairs:
-- healer, flier, cavalry, mage, specialist, archer, tank, fighter. The pool is every level 0-1
-- unit that is a recruit of another WC3 faction; each unit has one role (the first in that
-- order it qualifies for), and no unit is rolled twice.
--
-- Multiplayer: the pool and roles come from loaded unit types (client-local data), so the roll
-- runs on one machine and is broadcast (synced_roll, wesnoth.sync.evaluate_single; it works in
-- prestart because it shows nothing). The pool is also byte-sorted, so a second machine
-- rolling the same way would get the same list anyway.

local wildcard = {}

wildcard.ROLES = { "healer", "flier", "cavalry", "mage", "specialist", "archer", "tank", "fighter" }
-- how many of the eight recruit slots hold one unit instead of a pair ("A,A": recruiting it
-- swaps it with itself), picked at random
wildcard.SINGLES = 3

local MAGIC = { fire = true, cold = true, arcane = true }
-- abilities and weapon specials that make a unit a Specialist (sneaking or tricks, not raw
-- strength: first strike, charge or a forest ambush alone don't)
local SPECIAL_ABILITIES = { skirmisher = true, nightstalk = true, concealment = true, feeding = true }
local SPECIAL_SPECIALS = { backstab = true, poison = true, marksman = true, slow = true, plague = true }

local byte_less = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua").less

-- The role of a unit type, from its stats
function wildcard.role(id)
	local ut = wesnoth.unit_types[id]
	if not ut then return nil end
	local cfg = ut.__cfg
	local abilities = wml.get_child(cfg, "abilities") or {}
	for _i, a in ipairs(abilities) do
		if a[1] == "heals" or (a[2].id and (a[2].id:find("^heals") or a[2].id == "cures" or a[2].id == "curing")) then
			return "healer"
		end
	end
	-- a flier crosses deep water and mountains cheaply (movement types differ by name:
	-- fly, drakefly, undeadspirit...); cavalry is any other unit with 8+ moves, or mounted
	local u = wesnoth.units.create { type = id, random_traits = false, generate_name = false }
	if u:movement_on("Wo") <= 2 and u:movement_on("Mm") <= 2 then return "flier" end
	if ut.max_moves >= 8 or cfg.movement_type == "mounted" then return "cavalry" end

	local best_melee, best_ranged, ranged_magic = 0, 0, false
	local specials = {}
	for atk in wml.child_range(cfg, "attack") do
		local total = (atk.damage or 0) * (atk.number or 0)
		if atk.range == "ranged" then
			if total > best_ranged then best_ranged, ranged_magic = total, MAGIC[atk.type] or false end
		elseif total > best_melee then
			best_melee = total
		end
		for _i, s in ipairs(wml.get_child(atk, "specials") or {}) do
			specials[s[1]] = true
			if s[2].id then specials[s[2].id] = true end
		end
	end
	if ranged_magic and best_ranged >= best_melee then return "mage" end
	for _i, a in ipairs(abilities) do
		if SPECIAL_ABILITIES[a[2].id or ""] or SPECIAL_ABILITIES[a[1]] then return "specialist" end
	end
	for k in pairs(specials) do
		if SPECIAL_SPECIALS[k] then return "specialist" end
	end
	if best_ranged > best_melee then return "archer" end
	local phys = (u:resistance_against("blade") + u:resistance_against("pierce") + u:resistance_against("impact")) / 3
	if ut.max_hitpoints >= 42 or phys >= 20 then return "tank" end
	return "fighter"
end

-- Every recruit of the other WC3 factions (level 0-1), byte-sorted, by role:
-- { healer = { ids }, ... }
function wildcard.pool(factions)
	local seen, ids = {}, {}
	for _i, f in ipairs(factions) do
		if not f.wc3_wildcard then
			for p in wml.child_range(f, "pair") do
				for id in tostring(p.types or ""):gmatch("[^,]+") do
					local ut = wesnoth.unit_types[id]
					if ut and ut.level <= 1 and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
				end
			end
		end
	end
	table.sort(ids, byte_less)
	local by_role = {}
	for _i, r in ipairs(wildcard.ROLES) do by_role[r] = {} end
	for _i, id in ipairs(ids) do
		local r = wildcard.role(id)
		if r then table.insert(by_role[r], id) end
	end
	return by_role
end

-- Eight recruit slots { "A,B", ... }, one per role; wildcard.SINGLES random ones are a single
-- unit ("A,A"). Synced code only (mathx.random). A role short of units borrows from the next
-- roles in order, so the list always has 16 - SINGLES different units.
function wildcard.roll(factions)
	local by_role = wildcard.pool(factions)
	local taken, pairs_out = {}, {}
	local order = {}
	for i = 1, #wildcard.ROLES do order[i] = i end
	mathx.shuffle(order)
	local single = {}
	for k = 1, math.min(wildcard.SINGLES, #order) do single[order[k]] = true end
	local function draw(r)
		local options = {}
		for _i, id in ipairs(by_role[r]) do if not taken[id] then options[#options + 1] = id end end
		if #options == 0 then return nil end
		local id = options[mathx.random(#options)]
		taken[id] = true
		return id
	end
	for i in ipairs(wildcard.ROLES) do
		local need = single[i] and 1 or 2
		local pick = {}
		for k = 0, #wildcard.ROLES - 1 do
			local role = wildcard.ROLES[(i - 1 + k) % #wildcard.ROLES + 1]
			while #pick < need do
				local id = draw(role)
				if not id then break end
				pick[#pick + 1] = id
			end
			if #pick == need then break end
		end
		if #pick == need then
			if need == 1 then pick[2] = pick[1] end
			pairs_out[#pairs_out + 1] = table.concat(pick, ",")
		end
	end
	return pairs_out
end

-- roll() on one machine, the same list on all. Synced code (era.lua's prestart).
function wildcard.synced_roll(factions)
	local function encode() return { pairs = table.concat(wildcard.roll(factions), ";") } end
	local res = wesnoth.sync.evaluate_single("wc3 wildcard roll", encode, encode)
	return (res.pairs or "") ~= "" and stringx.split(res.pairs, ";") or {}
end

return wildcard
