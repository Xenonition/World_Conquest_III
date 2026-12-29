-- Shared helpers for WC3 tests: logging, checks, a scripted dialog driver, the end of a test.
--   local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_my_test")
local function new(test_id)
	local t = { failures = 0, lines = {} }
	function t.note(line)
		t.lines[#t.lines + 1] = line
		wml.variables.wc3_test_log = table.concat(t.lines, "\n")
		wesnoth.wml_actions.set_global_variable { namespace = "wc3_test", from_local = "wc3_test_log",
			to_global = test_id, side = "global", immediate = true }
	end
	function t.check(cond, msg)
		if not cond then t.failures = t.failures + 1; t.note("FAIL: " .. msg) end
		return cond
	end
	-- Dialogs expected next, in order: t.expect(name, fn(dialog, ctx) -> retval or nil)
	local queue = {}
	function t.expect(name, fn) queue[#queue + 1] = { name = name, fn = fn } end
	function t.hook(name, dialog, ctx)
		local h = table.remove(queue, 1)
		if not t.check(h, "unexpected dialog " .. name) then return nil end
		t.check(h.name == name, "expected dialog " .. h.name .. ", got " .. name)
		return h.fn(dialog, ctx)
	end
	function t.all_shown() return #queue == 0 end
	function t.run(fn)
		local ui = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/common.lua")
		ui.test_hook = t.hook
		local ok, err = pcall(fn)
		t.check(ok, "Lua error: " .. tostring(err))
		t.check(t.all_shown(), "some expected dialogs never appeared")
		t.note(t.failures == 0 and "all checks passed" or (t.failures .. " checks failed"))
		wesnoth.wml_actions.endlevel { test_result = t.failures == 0 and "pass" or "fail", linger_mode = true }
	end
	-- A global the code under test reads, if the test scenario didn't load it
	function t.stub(name, value)
		if rawget(_G, name) == nil then rawset(_G, name, value) end
		return rawget(_G, name)
	end
	-- A Lua error in an event handler: the engine reports it and carries on, so a test never noticed (a
	-- "moveto" handler failed on every move from 0.30 to 0.32). Every handler added after this counts.
	local events, seen = wesnoth.game_events, {}
	local function watched(name, fn)
		if type(fn) ~= "function" then return fn end
		return function(...)
			local ok, err = pcall(fn, ...)
			if ok then return end
			err = tostring(err)
			if not seen[err] then
				seen[err] = true
				t.check(false, "Lua error in a \"" .. tostring(name) .. "\" handler: " .. err)
			end
		end
	end
	local add, add_repeating = events.add, events.add_repeating
	events.add = function(cfg)
		cfg.action = watched(cfg.name or cfg.id, cfg.action)
		return add(cfg)
	end
	events.add_repeating = function(name, fn, ...) return add_repeating(name, watched(name, fn), ...) end
	return t
end
return new
