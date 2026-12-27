-- LotI's "Alter advancement" (right-click a unit that took an after-max-level advancement):
-- asks whether to change the last one, in a dialog instead of LotI's narrator message. Called
-- from loti/utils/global_events.cfg; the answer goes to WML variable wc3_respec_yes, and the
-- unit then picks again through the engine's own advancement dialog, as in LotI.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

local M = {}

-- Local: the question itself.
function M.ask(description, image)
	return ui.confirm(_ "Alter advancement", string.format(tostring(
		_ "The last advancement this unit took:\n\n<b>%s</b>\n\nChange it? The unit gets the experience back and picks again."),
		tostring(description or "?")), _ "Change it", _ "Keep it", image)
end

-- Synced, from WML: sets wc3_respec_yes for the [if] that follows.
function M.confirm(args)
	local side = tonumber(args.side) or wesnoth.current.side
	local res = wesnoth.sync.evaluate_single(_ "Alter advancement", function()
		return { yes = M.ask(args.description, args.image) }
	end, function() return { yes = false } end, side)
	wml.variables.wc3_respec_yes = res.yes and true or false
end

return M
