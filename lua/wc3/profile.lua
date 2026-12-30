-- The player's file: what outlasts a campaign. Wesnoth keeps it on the player's own computer
-- (userdata/persist/wc3_profile.cfg, a "global variable"), so every read and write happens inside a
-- synced choice (evaluate_single/multiple): only the side's owner runs it, a replay never does, and what the
-- others need comes back as the choice's result.
--
-- One profile per player on this computer ("p1", "p2" when two play on one machine):
--   id                           random; the side variable wc3_profile holds it during a run, so a player who
--                                takes over a friend's side never writes the friend's run into their own file
--   last_doctrine, last_tenets   the last build, chosen already next time if it is offered again
--   offer_doctrines/_tenets      what the next run offers, fixed until another run counts
--   [run] (3, newest first)      id, map (last one won), one number per behaviour (style.lua)
--   [keep]                       run, items (ids), [unit]s: what the last run left (veterans.lua)

local profile = {}

profile.NAMESPACE = "wc3_profile"
profile.RUNS = 3
local MAX_PLAYERS = 4

local global_vars = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/global_vars.lua")
local function store() return global_vars(profile.NAMESPACE) end

-- Local code only, like everything here that is not said to be synced.
function profile.read(slot)
	local p = store()["p" .. slot]
	return type(p) == "table" and p or {}
end

function profile.write(slot, p) store()["p" .. slot] = p end

-- The profile of a side on the machine that plays it: the first local player has p1, the second p2
function profile.slot(side_num)
	local n = 0
	for s = 1, side_num do
		if wc2_scenario.is_human_side(s) and (s == side_num or wesnoth.sides[s].is_local) then n = n + 1 end
	end
	return n
end

function profile.runs(p)
	local list = {}
	for r in wml.child_range(p, "run") do list[#list + 1] = r end
	return list
end

-- Puts a run first in the list (replacing itself after a reload) and forgets the oldest
function profile.put_run(p, run)
	local list = { run }
	for _i, r in ipairs(profile.runs(p)) do
		if r.id ~= run.id and #list < profile.RUNS then list[#list + 1] = r end
	end
	for i = #p, 1, -1 do if p[i][1] == "run" then table.remove(p, i) end end
	for _i, r in ipairs(list) do p[#p + 1] = wml.tag.run(r) end
end

function profile.put_keep(p, keep)
	for i = #p, 1, -1 do if p[i][1] == "keep" then table.remove(p, i) end end
	p[#p + 1] = wml.tag.keep(keep)
end

-- Synced code only. fn(p) changes the side's profile on its owner's machine.
function profile.update(side_num, fn)
	local id = wesnoth.sides[side_num].variables.wc3_profile
	if not id then return end
	wesnoth.sync.evaluate_single("WC3 profile", function()
		for slot = 1, MAX_PLAYERS do
			local p = profile.read(slot)
			if p.id == id then
				fn(p)
				profile.write(slot, p)
				return { saved = true }
			end
		end
		return { saved = false }
	end, function() return { saved = false } end, side_num)
end

return profile
