-- Test: alter advancement question. Run by tests/ui_respec.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_respec")

t.run(function()
	local respec = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/respec.lua")
	t.expect("confirm", function(_, ctx)
		t.check(tostring(ctx.text):find("better with sword", 1, true), "the question names the advancement")
		return -1
	end)
	respec.confirm({ description = "better with sword", image = "attacks/sword-human.png", side = 1 })
	t.check(wml.variables.wc3_respec_yes == true, "Change it sets wc3_respec_yes")
	t.expect("confirm", function() return -2 end)
	respec.confirm({ description = "better with sword", side = 1 })
	t.check(wml.variables.wc3_respec_yes == false, "Keep it clears wc3_respec_yes")
end)
