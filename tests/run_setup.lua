-- The modules that carry things over between campaigns, for their test and their previews: map 1, one player.
return function()
	local ROOT = "~add-ons/World_Conquest_III/lua/"
	local function load(name) return wesnoth.dofile(ROOT .. "wc3/" .. name .. ".lua") end
	rawset(_G, "on_event", wesnoth.game_events.add_repeating)
	rawset(_G, "T", wml.tag)
	load("item_effects")
	local wc3 = rawget(_G, "wc3") or {}
	rawset(_G, "wc3", wc3)
	if rawget(_G, "loti") == nil then rawset(_G, "loti", false) end
	wml.variables.wc2_scenario, wml.variables.wc2_player_count = 1, 1
	rawset(_G, "wc2_scenario", { scenario_num = function() return wml.variables.wc2_scenario end,
		is_human_side = function(s) return s <= 1 end,
		experience_penalty = function() return wml.tag.effect { apply_to = "max_experience", increase = "0%" } end })
	rawset(_G, "wc2_heroes", { trait_heroic = { id = "heroic", male_name = "heroic", female_name = "heroic" },
		hero_overlay_object = function() return wml.tag.object { id = "wc2_hero_overlay" } end })
	if rawget(_G, "wc2_utils") == nil then rawset(_G, "wc2_utils", { menu_item = function() end }) end
	for _, name in ipairs { "config", "dialog_utils", "items", "upgrades", "shop", "placement", "gacha_hero", "profile", "style",
		"doctrines", "veterans", "ui/run_window", "run_start" } do
		wc3[name:gsub("^ui/", "")] = load(name)
	end
	wc3.upgrades.init(wc3.config)
	wc3.shop.init(wc3.config, wc3.upgrades)
	wc3.profile.NAMESPACE = "wc3_profile_test"
end
