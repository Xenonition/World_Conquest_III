-- Test: every gui/*.cfg dialog layout builds. Run by tests/gui_smoke.cfg.
local failures, log_lines = 0, {}
local function note(line)
	log_lines[#log_lines + 1] = line
	wml.variables.wc3_test_log = table.concat(log_lines, "\n")
end
local function check(cond, msg)
	if not cond then failures = failures + 1; note("FAIL: " .. msg) end
	return cond
end

local SENTINEL = "wc3 gui smoke: built"
local function try_build(file)
	local res = wml.get_child(wml.load("~add-ons/World_Conquest_III/gui/" .. file), "resolution")
	if not check(res, file .. ": no [resolution]") then return end
	local built = false
	local ok, err = pcall(gui.show_dialog, res, function(dialog)
		built = dialog ~= nil
		error(SENTINEL)
	end)
	note(string.format("%s: built=%s ok=%s err=%s", file, tostring(built), tostring(ok), tostring(err)))
	check(built, file .. " did not build")
end

local ok, err = pcall(function()
	for _, f in ipairs(filesystem.read_file("~add-ons/World_Conquest_III/gui") or {}) do
		if type(f) == "string" and f:match("%.cfg$") and f ~= "macros" then try_build(f) end
	end
end)
check(ok, "Lua error: " .. tostring(err))
note(failures == 0 and "all checks passed" or (failures .. " checks failed"))
wesnoth.wml_actions.set_global_variable { namespace = "wc3_test", from_local = "wc3_test_log",
	to_global = "wc3_gui_smoke", side = "global", immediate = true }
wesnoth.wml_actions.endlevel { test_result = failures == 0 and "pass" or "fail", linger_mode = true }
