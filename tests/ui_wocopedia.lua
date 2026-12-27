-- Test: Wocopedia item pages. Run by tests/ui_wocopedia.cfg.
local t = wesnoth.dofile("~add-ons/World_Conquest_III/tests/lib.lua")("wc3_ui_wocopedia")

t.run(function()
	local items = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/items.lua")
	local config = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/config.lua")
	local clock = os.clock()
	local pages = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/wocopedia_items.lua")(items, config)
	t.note(string.format("%d pages, built in %.2f s", #pages, os.clock() - clock))
	local all, count = "", 0
	for _, p in ipairs(pages) do
		if p.group then all = all .. p.text; count = count + p.count end
		t.check(not p.text:gsub("<i>.-</i>", ""):lower():find("point"), "no points on page " .. tostring(p.title))
		t.check(#p.text < 60000, "page " .. tostring(p.title) .. " is short enough to show, " .. #p.text)
		-- a page is drawn as one image of at most 32767 px: keep well under (~25 px a line at 1.5x zoom)
		local _l, lines = p.text:gsub("\n", "")
		t.check(lines < 400, "page " .. tostring(p.title) .. " has few enough lines to draw, " .. lines)
	end
	t.check(count == #(function() local l = {} for id in pairs(items.catalog()) do l[#l + 1] = id end return l end)(),
		"every item is on a page, " .. count)
	t.check(all:find("Deathwhirl", 1, true) and all:find("Lucky Farmer", 1, true), "both items listed")
	-- the markup must parse: show it in the help dialog's simple page label
	local layout = wml.get_child(wml.load("~add-ons/World_Conquest_III/gui/help_dialog.cfg"), "resolution")
	local ui = wesnoth.dofile("~add-ons/World_Conquest_III/lua/wc3/ui/common.lua")
	t.expect("help", function(d)
		local root = d:find("treeview_topics")
		local details = d:find("details")
		local c2 = os.clock()
		for _, p in ipairs(pages) do
			root:add_item_of_type("category").label_topic.label = p.title
			details:add_item_of_type("simple").label_content.marked_up_text = p.text
		end
		t.note(string.format("pages filled into the dialog in %.2f s", os.clock() - c2))
		return nil
	end)
	ui.show("help", layout, nil, nil, {})
end)
