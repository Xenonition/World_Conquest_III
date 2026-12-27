-- Test: Wocopedia item pages. Run by tests/ui_wocopedia.cfg.
local t = wesnoth.dofile("~add-ons/wc2-extras/tests/lib.lua")("wc3_ui_wocopedia")

t.run(function()
	local items = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/items.lua")
	local config = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/config.lua")
	local pages = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/ui/wocopedia_items.lua")(items, config)
	t.check(#pages == 5, "5 pages, got " .. #pages)
	local all
	for _, p in ipairs(pages) do
		if tostring(p.title) == "All items" then all = p.text end
		t.check(not p.text:lower():find("point"), "no points on page " .. tostring(p.title))
	end
	if t.check(all, "an All items page") then
		t.check(all:find("Deathwhirl", 1, true) and all:find("Lucky Farmer", 1, true), "both items listed")
		t.check(all:find("Lucky Farmer", 1, true) < all:find("Deathwhirl", 1, true) == false, "sorted by name")
	end
	-- the markup must parse: show it in the help dialog's simple page label
	local layout = wml.get_child(wml.load("~add-ons/wc2-extras/gui/help_dialog.cfg"), "resolution")
	local ui = wesnoth.dofile("~add-ons/wc2-extras/lua/wc2x/ui/common.lua")
	t.expect("help", function(d)
		local root = d:find("treeview_topics")
		local details = d:find("details")
		for _, p in ipairs(pages) do
			root:add_item_of_type("category").label_topic.label = p.title
			details:add_item_of_type("simple").label_content.marked_up_text = p.text
		end
		return nil
	end)
	ui.show("help", layout, nil, nil, {})
end)
