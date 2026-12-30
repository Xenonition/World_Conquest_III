-- What carries over between campaigns, at both ends of a run. When map 1 opens every player picks, at the same
-- time, from the mechanics the host switched on (Create Game, Custom Options: wc3_mode_*): a Doctrine and
-- Tenets, an heirloom, a veteran. After every map won, the run is saved to the player's file (profile.lua).

local _ = wesnoth.textdomain 'wesnoth-wc'
local on_event = wesnoth.game_events.add_repeating

local run_start = {}

function run_start.modes()
	return {
		doctrines = wml.variables.wc3_mode_doctrines == true,
		heirlooms = wml.variables.wc3_mode_heirlooms == true,
		veterans = wml.variables.wc3_mode_veterans == true,
	}
end

local function players()
	local list = {}
	for s = 1, wml.variables.wc2_highest_player_side or wml.variables.wc2_player_count or 1 do list[#list + 1] = s end
	return list
end

-- On the player's own machine: opens their file and, if ask, the window. Returns what everyone needs.
local function on_owner(side_num, rolls, ask)
	local slot = wc3.profile.slot(side_num)
	local p = wc3.profile.read(slot)
	if not p.id then p.id = rolls.id end
	local res = { profile = p.id }
	local modes = run_start.modes()
	if ask and (modes.doctrines or modes.heirlooms or modes.veterans) then
		local units, items = wc3.veterans.offers(p)
		local offer
		if modes.doctrines then
			local big, small = wc3.doctrines.offer(p, rolls.seed)
			offer = { big = big, small = small, last = (p.last_doctrine or "") .. "," .. (p.last_tenets or "") }
		end
		local picks = wc3.run_window.choose {
			side = side_num, doctrines = offer,
			items = modes.heirlooms and items or nil, units = modes.veterans and units or nil,
		}
		res.doctrine, res.tenets, res.item = picks.doctrine, picks.tenets, picks.item
		if picks.unit then
			res.buffs = table.concat(picks.buffs, ",")
			res[1] = wml.tag.unit(picks.unit)
		end
		if modes.doctrines then p.last_doctrine, p.last_tenets = picks.doctrine, picks.tenets end
	end
	wc3.profile.write(slot, p)
	return res
end

-- Synced: gives a side what its player picked. Checked again here: the picks come from the player's own file.
function run_start.apply(side_num, res)
	local vars, modes = wesnoth.sides[side_num].variables, run_start.modes()
	if modes.doctrines then
		local function valid(text, big, most)
			local list, seen = {}, {}
			for id in tostring(text or ""):gmatch("[^,]+") do
				local d = wc3.doctrines.get(id)
				if d and (d.big or false) == big and not seen[id] and #list < most then
					seen[id] = true
					list[#list + 1] = id
				end
			end
			return #list > 0 and table.concat(list, ",") or nil
		end
		vars.wc3_doctrine = valid(res.doctrine, true, wc3.config.doctrine_offers.pick)
		vars.wc3_tenets = valid(res.tenets, false, wc3.config.tenet_offers.pick)
	end
	if modes.heirlooms and res.item and wc3.items.get(res.item) then wc3.items.give(side_num, res.item) end
	local rec = modes.veterans and wml.get_child(res, "unit")
	local leader = wesnoth.units.find_on_map({ side = side_num, canrecruit = true })[1]
	if rec and leader and wesnoth.unit_types[rec.type] then
		local buffs = {}
		for n in tostring(res.buffs or ""):gmatch("%d+") do buffs[#buffs + 1] = tonumber(n) end
		wc3.placement.unit_to_map(wc3.veterans.create(rec, side_num, buffs), leader)
	end
	wc3.doctrines.start_map(side_num)
end

-- Starts recording a side's run, on map 1 or, for a campaign from before 0.35, on the next map. Synced.
function run_start.open(ask)
	local rolls, sides = {}, {}
	for _i, s in ipairs(players()) do
		if not wesnoth.sides[s].variables.wc3_run then
			sides[#sides + 1] = s
			rolls[s] = { id = string.format("%d-%d", mathx.random(1000000000), mathx.random(1000000000)),
				run = string.format("%d-%d", mathx.random(1000000000), mathx.random(1000000000)),
				seed = mathx.random(1000000000) }
		end
	end
	if #sides == 0 then return end
	local answers = wesnoth.sync.evaluate_multiple(_ "Prepare your run", function(s) return on_owner(s, rolls[s], ask) end,
		function() return {} end, sides)
	for _i, s in ipairs(sides) do
		local res = answers[s] or {}
		wesnoth.sides[s].variables.wc3_run = rolls[s].run
		wesnoth.sides[s].variables.wc3_profile = res.profile
		if ask then run_start.apply(s, res) end
	end
end

-- Saves the run to the player's file: how they played, and (keep) what is left. Synced.
function run_start.save(side_num, keep)
	local run = wc3.style.run(side_num)
	if not run then return end
	local snapshot = keep and wc3.veterans.snapshot(side_num)
	local seed = mathx.random(1000000000)
	wc3.profile.update(side_num, function(p)
		wc3.profile.put_run(p, run)
		if snapshot then
			snapshot.run = run.id
			wc3.profile.put_keep(p, snapshot)
		end
		-- another run counts: the next one gets a new offer
		p.offer_doctrines, p.offer_tenets = nil, nil
		wc3.doctrines.offer(p, seed)
	end)
end

function run_start.init()
	on_event("start", function() run_start.open(wc2_scenario.scenario_num() == 1) end, -5)
	-- Counted before the war chest (priority 10) pays out; saved after the shop (0), with what was bought.
	on_event("victory", function()
		for _i, s in ipairs(players()) do wc3.style.end_map(s) end
	end, 11)
	on_event("victory", function()
		for _i, s in ipairs(players()) do
			if wesnoth.units.find_on_map({ side = s, canrecruit = true })[1] then run_start.save(s, true) end
		end
	end, -5)
	-- A lost run still says how the player plays, once a map was won
	on_event("defeat", function()
		for _i, s in ipairs(players()) do
			if wesnoth.sides[s].variables.wc3_style_map then
				wc3.style.end_map(s)
				run_start.save(s, false)
			end
		end
	end)
end

return run_start
