-- Locale-independent string order. Lua compares strings with strcoll, so `a < b` and a plain
-- table.sort follow the player's locale and can order the same ids differently on two
-- machines. Anything that feeds synced randomness (a sorted list that is then shuffled or
-- picked from) must use this instead: a desync otherwise. See CLAUDE.md "Multiplayer rules".
--   local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")
--   byte_order.sort(list)                 -- strings
--   byte_order.sort(list, function(x) return x.id end)  -- by a string key

local byte_order = {}

function byte_order.less(a, b)
	for i = 1, math.min(#a, #b) do
		local ca, cb = a:byte(i), b:byte(i)
		if ca ~= cb then return ca < cb end
	end
	return #a < #b
end

function byte_order.sort(list, key)
	if key then
		table.sort(list, function(x, y) return byte_order.less(key(x), key(y)) end)
	else
		table.sort(list, byte_order.less)
	end
	return list
end

return byte_order
