-- Values kept on this computer between games (userdata/persist/<namespace>.cfg), by name:
--   local vars = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/global_vars.lua")("wc2")
--   vars.skip_pickup_dialog = true
-- Numbers, strings, booleans, or a WML table; nil when never set. The engine's own version of this
-- (wesnoth.experimental.wml.global_vars) does nothing in 1.18: it neither reads nor writes the file.
-- Local code only: inside a synced choice, or in an unsynced menu.

local TEMP = "wc3_global_variable"

return function(namespace)
	local function clear()
		wml.array_variables[TEMP] = {}
		wml.variables[TEMP] = nil
	end
	return setmetatable({}, {
		__index = function(_self, name)
			clear()
			wesnoth.wml_actions.get_global_variable { namespace = namespace, from_global = name, to_local = TEMP }
			local value = wml.array_variables[TEMP][1]
			if value == nil then value = wml.variables[TEMP] end
			clear()
			if value == "" then return nil end
			return value
		end,
		__newindex = function(_self, name, value)
			clear()
			if value == nil then
				wesnoth.wml_actions.clear_global_variable { namespace = namespace, global = name, immediate = true }
				return
			end
			if type(value) == "table" then wml.array_variables[TEMP] = { value } else wml.variables[TEMP] = value end
			wesnoth.wml_actions.set_global_variable { namespace = namespace, from_local = TEMP, to_global = name, immediate = true }
			clear()
		end,
	})
end
