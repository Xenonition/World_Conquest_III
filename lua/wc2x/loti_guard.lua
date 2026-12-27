-- WC3 carries its own copy of LotI (loti/, docs/adr/0001-fork-loti-into-wc3.md), so the
-- separate LotI_Era add-on must not run alongside it.
--
-- * Enabled as a modification: its events would run next to WC3's copy (every LotI event
--   twice). Every client has the same modifications, so this is safe to act on: end the game.
-- * Only installed: its unit types and global preload script still load on that machine.
--   WC3's copy of LotI's Lua then skips itself (loti/_main.cfg, wc3_loti_addon_preloaded), so
--   nothing runs twice while both copies are identical; warn that player to remove it.

local _ = wesnoth.textdomain 'wesnoth-wc'

local loti_guard = {}

local ADDON_ID = "LotI_Era"

local function addon_enabled()
	for i, mod in ipairs(wesnoth.scenario.modifications or {}) do
		if mod.id == ADDON_ID then return true end
	end
	return false
end

function loti_guard.init()
	wesnoth.game_events.add_repeating("start", function()
		if addon_enabled() then
			wesnoth.wml_actions.message {
				speaker = "narrator",
				image = "wesnoth-icon.png",
				caption = _ "LotI is built into World Conquest III",
				message = _ "World Conquest III now includes LotI. Start a new game with the LotI Modification switched off, and remove the LotI_Era add-on.",
			}
			wesnoth.wml_actions.endlevel { result = "defeat", linger_mode = false }
			return
		end
		if rawget(_G, "wc3_loti_addon_preloaded") then -- strict mode: may never have been assigned
			-- Local only: changes nothing in the game state
			wesnoth.interface.add_chat_message("World Conquest III",
				_ "The LotI_Era add-on is installed. WC3 now includes LotI; please remove that add-on, future versions will conflict with it.")
		end
	end)
end

return loti_guard
