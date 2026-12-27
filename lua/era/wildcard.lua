-- The Wildcard faction (era/factions/The_Wildcard.cfg): its recruit list is rolled when the
-- campaign starts. Eight roles, two units each, which become its eight recruit pairs:
-- healer, flier, cavalry, mage, specialist, archer, tank, fighter. The pool is every level 0-1
-- unit that is a recruit of another WC3 faction; each unit has one role (the first in that
-- order it qualifies for), and no unit is rolled twice.
--
-- Multiplayer: this runs in prestart (synced) on every machine with mathx.random, over a pool
-- sorted in byte order and roles read from unit stats. The pool is fixed WC3/mainline types,
-- the same on every machine, so every client rolls the same list.

local wildcard = {}

wildcard.ROLES = { "healer", "flier", "cavalry", "mage", "specialist", "archer", "tank", "fighter" }

local MAGIC = { fire = true, cold = true, arcane = true }
-- abilities and weapon specials that make a unit a Specialist (sneaking or tricks, not raw
-- strength: first strike, charge or a forest ambush alone don't)
local SPECIAL_ABILITIES = { skirmisher = true, nightstalk = true, concealment = true, feeding = true }
local SPECIAL_SPECIALS = { backstab = true, poison = true, marksman = true, slow = true, plague = true }

local function byte_less(a, b)
	for i = 1, math.min(#a, #b) do
		local ca, cb = a:byte(i), b:byte(i)
		if ca ~= cb then return ca < cb end
	end
	return #a < #b
end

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

-- Eight pairs { "A,B", ... }, one per role. Synced code only (mathx.random). A role with fewer
-- than two units borrows from the next roles in order, so the list always has 16 units.
function wildcard.roll(factions)
	local by_role = wildcard.pool(factions)
	local taken, pairs_out = {}, {}
	local function draw(r)
		local options = {}
		for _i, id in ipairs(by_role[r]) do if not taken[id] then options[#options + 1] = id end end
		if #options == 0 then return nil end
		local id = options[mathx.random(#options)]
		taken[id] = true
		return id
	end
	for i, r in ipairs(wildcard.ROLES) do
		local pick = {}
		for k = 0, #wildcard.ROLES - 1 do
			local role = wildcard.ROLES[(i - 1 + k) % #wildcard.ROLES + 1]
			while #pick < 2 do
				local id = draw(role)
				if not id then break end
				pick[#pick + 1] = id
			end
			if #pick == 2 then break end
		end
		if #pick == 2 then pairs_out[#pairs_out + 1] = table.concat(pick, ",") end
	end
	return pairs_out
end

return wildcard
