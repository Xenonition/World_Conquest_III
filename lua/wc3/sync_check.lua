-- Do all players run the same mod? Different versions play on without a word until a price or a
-- roll differs and the games drift apart. Every machine works out a small fingerprint (mod version,
-- unit list, item data, rules); each player's is sent when their turn starts, and a machine whose
-- own differs says so in its chat. The debug panel shows the same check on request.
--
-- Only the side whose turn it is sends: no machine ever waits for someone else's answer.

local _ = wesnoth.textdomain 'wesnoth-wc'
local byte_order = wesnoth.dofile("~add-ons/World_Conquest_III/lua/shared_utils/byte_order.lua")

local sync_check = {}

-- Hash of a plain table: numbers, booleans and strings, keys in byte order. Translatable text
-- (userdata) is left out: it differs with the player's language.
local function hash(value)
	local h = 0
	local function add(s)
		for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end
		h = (h * 31 + 7) % 4294967296
	end
	local function walk(v)
		local kind = type(v)
		if kind == "number" then add(string.format("%.10g", v))
		elseif kind == "string" or kind == "boolean" then add(tostring(v))
		elseif kind == "table" then
			local keys = {}
			for k, x in pairs(v) do
				local t = type(x)
				if t == "number" or t == "string" or t == "boolean" or t == "table" then
					keys[#keys + 1] = { k = k, s = type(k) == "number" and string.format("#%08g", k) or tostring(k) }
				end
			end
			byte_order.sort(keys, function(e) return e.s end)
			for _i, e in ipairs(keys) do add(e.s) walk(v[e.k]) end
			add("}")
		end
	end
	walk(value)
	-- the letter keeps it text: a hash of digits only came back from WML as a number and "differed"
	return string.format("h%08x", h)
end
sync_check._hash = hash -- for tests

-- From the changelog's newest release heading: the engine doesn't let Lua read _server.pbl.
local function mod_version()
	local ok, text = pcall(filesystem.read_file, "~add-ons/World_Conquest_III/CHANGELOG.md")
	return ok and ("\n" .. tostring(text)):match("\n## (%d+%.%d+%.%d+)") or "?"
end

-- "fp" is the unit list: the name older versions send at turn 1, so they are compared too
local mine
function sync_check.mine()
	mine = mine or {
		version = mod_version(),
		fp = wc3.unit_pool.fingerprint(),
		items = hash(wc3.items.catalog()),
		rules = hash(wc3.config),
	}
	return mine
end

-- What differs, in words: a list, empty when all is the same. a: ours, b: theirs
function sync_check.differences(a, b)
	local out = {}
	if a.version ~= b.version then
		out[#out + 1] = string.format(tostring(_ "mod version (yours %s, theirs %s)"), a.version, tostring(b.version or _ "older"))
	end
	if a.items ~= b.items then out[#out + 1] = tostring(_ "item data") end
	if a.rules ~= b.rules then out[#out + 1] = tostring(_ "rules and prices") end
	if a.fp ~= b.fp then
		out[#out + 1] = string.format(tostring(_ "unit list (yours %s, theirs %s)"), a.fp, tostring(b.fp))
	end
	return out
end

-- Side side_num's fingerprint, on every machine. Synced code only.
local function ask(side_num)
	local function send() return sync_check.mine() end
	return wesnoth.sync.evaluate_single("unit pool check", send, send, side_num)
end

local warned = {}
local function compare(side_num, theirs)
	local diff = sync_check.differences(sync_check.mine(), theirs)
	local text = table.concat(diff, ", ")
	if #diff == 0 or warned[side_num] == text then return end
	warned[side_num] = text
	wesnoth.interface.add_chat_message("WC3", string.format(tostring(
		_ "Your game differs from player %d's: %s. The games will go out of sync: everyone should update to the same version and reload."),
		side_num, text))
end

-- For the debug panel: asks every player. Returns a text for this machine. Synced code only.
function sync_check.report()
	local lines = {}
	for s = 1, wml.variables.wc2_player_count or 1 do
		local theirs = ask(s)
		local diff = sync_check.differences(sync_check.mine(), theirs)
		lines[#lines + 1] = string.format("<b>Player %d</b>, version %s: %s", s, tostring(theirs.version or "older"),
			#diff == 0 and "same as yours" or "DIFFERENT " .. table.concat(diff, ", "))
	end
	return table.concat(lines, "\n")
end

function sync_check.init()
	-- turn 1 as versions before 0.30 do it, so a mix of old and new gets the message too
	wesnoth.game_events.add_repeating("turn 1", function() compare(1, ask(1)) end)
	-- and on every player's turn: covers a game loaded in the middle of a map
	wesnoth.game_events.add_repeating("side turn", function()
		local s = wesnoth.current.side
		if wc2_scenario.is_human_side(s) then compare(s, ask(s)) end
	end)
end

return sync_check
