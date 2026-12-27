-- What a unit, its abilities and its weapon specials do, as text for detail panes (gacha,
-- invest). Reads the unit's own WML, so bonuses already applied to it are included.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

local M = {}

local function str(v) return v ~= nil and tostring(v) or "" end
local function strip(s) return (str(s):gsub("<[^>]*>", "")) end

-- { { name=, desc= }, ... } of a WML [abilities] or [specials] block: named entries only,
-- once each (LotI repeats some per level)
local function named(block, out, seen)
	for _i, c in ipairs(block or {}) do
		local cfg = c[2]
		local name = strip(cfg.name)
		if c[1] ~= "filter" and name ~= "" and not seen[name] then
			seen[name] = true
			out[#out + 1] = { name = name, desc = strip(cfg.description) }
		end
	end
	return out
end

-- The unit's abilities, and its weapon specials with the attacks that have them
function M.parts(u)
	local cfg = u.__cfg
	local abilities = named(wml.get_child(cfg, "abilities"), {}, {})
	local specials, seen = {}, {}
	for atk in wml.child_range(cfg, "attack") do named(wml.get_child(atk, "specials"), specials, seen) end
	return abilities, specials
end

local function section(title, list)
	if #list == 0 then return nil end
	local lines = { ui.bold(title) }
	for _i, p in ipairs(list) do
		lines[#lines + 1] = ui.color(ui.GOLD, p.name) .. (p.desc ~= "" and (": " .. p.desc) or "")
	end
	return table.concat(lines, "\n")
end

-- Stats, attacks, then every ability and special explained
function M.unit(u)
	local ut = wesnoth.unit_types[u.type]
	local out = { "<big>" .. ui.bold(str(ut and ut.name or u.type)) .. "</big>",
		ui.color(ui.MUTED, string.format(tostring(_ "Level %d   HP %d   MP %d   XP %d   %s"), u.level, u.max_hitpoints,
			u.max_moves, u.max_experience, str(u.alignment))) }
	local atk = {}
	for a in wml.child_range(u.__cfg, "attack") do
		local sp = {}
		for _i, p in ipairs(named(wml.get_child(a, "specials"), {}, {})) do sp[#sp + 1] = p.name end
		atk[#atk + 1] = string.format("%s %d-%d %s, %s%s", str(a.description or a.name), a.damage or 0, a.number or 0,
			str(a.type), str(a.range), #sp > 0 and (" (" .. table.concat(sp, ", ") .. ")") or "")
	end
	if #atk > 0 then out[#out + 1] = "\n" .. ui.bold(_ "Attacks") .. "\n" .. table.concat(atk, "\n") end
	local abilities, specials = M.parts(u)
	local a, s = section(_ "Abilities", abilities), section(_ "Weapon specials", specials)
	if a then out[#out + 1] = "\n" .. a end
	if s then out[#out + 1] = "\n" .. s end
	return table.concat(out, "\n")
end

-- The same for a unit type (a throwaway unit without random traits)
function M.unit_type(type_id)
	local ok, u = pcall(wesnoth.units.create, { type = type_id, random_traits = false, generate_name = false })
	if not ok or not u then return str(type_id) end
	return M.unit(u)
end

-- One shrine/gacha buff: what it changes, then any ability or special it gives, explained
function M.buff(buff, items)
	local container = buff.trait or { wml.tag.effect(buff.effect or {}) }
	local lines = { ui.bold(str(buff.name)) }
	if items and items.describe_effects then
		for _i, l in ipairs(items.describe_effects(container, {})) do lines[#lines + 1] = l.text end
	end
	local abil, spec = {}, {}
	local seen = {}
	local function scan(cfg)
		for _i, child in ipairs(cfg) do
			if child[1] == "abilities" then named(child[2], abil, seen)
			elseif child[1] == "specials" or child[1] == "set_specials" then named(child[2], spec, seen)
			elseif type(child[2]) == "table" then scan(child[2]) end
		end
	end
	scan(container)
	local a, s = section(_ "Ability", abil), section(_ "Weapon special", spec)
	if a then lines[#lines + 1] = "\n" .. a end
	if s then lines[#lines + 1] = "\n" .. s end
	return table.concat(lines, "\n")
end

return M
