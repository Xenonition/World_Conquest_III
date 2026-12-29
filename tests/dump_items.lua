-- Not a test: writes every item, the units players can have and the advancements books unlock, as the
-- game sees them (macros expanded, resistances resolved), to the persist file. Read by
-- tools/item_score.py --dump.
local ROOT = "~add-ons/World_Conquest_III/lua/"
wesnoth.dofile(ROOT .. "wc3/item_effects.lua")
local items = wesnoth.dofile(ROOT .. "wc3/items.lua")
local unit_pool = wesnoth.dofile(ROOT .. "wc3/unit_pool.lua")

-- a type only knows what it advances to once the engine has built it, which looking it up does
local type_ids = {}
for id in pairs(wesnoth.unit_types) do type_ids[#type_ids + 1] = id end
for _i, id in ipairs(type_ids) do local _built = wesnoth.unit_types[id] end

local function str(s)
	-- the persist file is WML: no double quotes, so strings are in <..> with % escapes
	return "<" .. tostring(s):gsub('[%%<>"\n\r]', function(c) return string.format("%%%02X", c:byte()) end) .. ">"
end
-- [tag] as {tag|key=value|...|child|child}
local function node(tag, cfg)
	local out, keys = { tag }, {}
	for k in pairs(cfg) do if type(k) == "string" then keys[#keys + 1] = k end end
	table.sort(keys)
	for _i, k in ipairs(keys) do out[#out + 1] = k .. "=" .. str(cfg[k]) end
	for _i, c in ipairs(cfg) do out[#out + 1] = node(c[1], c[2]) end
	return "{" .. table.concat(out, "|") .. "}"
end

local lines, seen_adv = {}, {}
local ids = {}
for id in pairs(items.catalog()) do ids[#ids + 1] = id end
table.sort(ids)
for _i, id in ipairs(ids) do lines[#lines + 1] = node("item", items.get(id)) end

local DTYPES = { "blade", "pierce", "impact", "fire", "cold", "arcane" }
for _i, id in ipairs(unit_pool.get_range(1, 4)) do
	local ut = wesnoth.unit_types[id]
	local u = wesnoth.units.create { type = id, random_traits = false, generate_name = false }
	local cfg = { id = id, level = ut.level, cost = ut.cost, hp = u.max_hitpoints, moves = u.max_moves, xp = u.max_experience,
		final = #(ut.advances_to or {}) == 0 }
	for _j, t in ipairs(DTYPES) do cfg[t] = u:resistance_against(t) end
	cfg.flat = u:defense_on("Gg")
	cfg.castle = u:defense_on("Ch")
	for atk in wml.child_range(u.__cfg, "attack") do cfg[#cfg + 1] = { "attack", atk } end
	cfg[#cfg + 1] = { "abilities", wml.get_child(u.__cfg, "abilities") or {} }
	lines[#lines + 1] = node("unit", cfg)
	for _j, source in ipairs({ ut, wesnoth.unit_types["Advancing" .. id] }) do
		for adv in wml.child_range(source.__cfg, "advancement") do
			if adv.id and not seen_adv[adv.id] then
				seen_adv[adv.id] = true
				lines[#lines + 1] = node("advancement", adv)
			end
		end
	end
end
wml.variables.wc3_dump = table.concat(lines, "\n")
wesnoth.wml_actions.set_global_variable { namespace = "wc3_dump", from_local = "wc3_dump", to_global = "data",
	side = "global", immediate = true }
wesnoth.wml_actions.endlevel { test_result = "pass", linger_mode = true }
