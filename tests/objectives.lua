-- Test: the objectives text. Run by tests/objectives.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_objectives")

t.run(function()
	t.stub("wc2_utils", { menu_item = function() end, global_vars = {} })
	local leader = wesnoth.dofile("~add-ons/World_Conquest_III/tests/objectives_setup.lua")()
	local cfg
	local shown = wesnoth.wml_actions.objectives
	wesnoth.wml_actions.objectives = function(c) cfg = c end
	local function text()
		local out = { tostring(cfg.summary), tostring(cfg.note) }
		for _, c in ipairs(cfg) do out[#out + 1] = tostring(c[2].description) end
		return table.concat(out, "\n")
	end
	local function has(what, why) t.check(text():find(what, 1, true), why .. ": " .. text()) end

	wesnoth.wml_actions.wc2_objectives {}
	has("by the end of turn 30", "says the last turn")
	has("Undead", "names the enemy's army")
	has("Talrah", "names its leader")
	has("Bloodsworn", "says what makes it a legend")
	has("from turn 18, every 3 turns", "says when the Dawnbreakers come (60% of 30 turns)")
	has("49% of the time on turn 1, only 20% on turn 20", "says that item drops fall")

	-- the leader falls: the line changes, without opening the objectives
	cfg = nil
	wesnoth.wml_actions.kill { id = leader.id, fire_event = true, animate = false }
	if t.check(cfg, "a leader's death updates the objectives") then
		t.check(cfg.silent == true, "silently")
		has("leader slain", "and says it is slain")
	end
	wesnoth.wml_actions.objectives = shown
end)
