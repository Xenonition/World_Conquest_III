-- Wocopedia pages for WC3 items (ADR 0002, decision 7): { { title, text }, ... }, the first is
-- the category page. Item lines come from items.card, so the help can't drift from the items.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

return function(items, config)
	local pages = {}
	local function page(title, text) pages[#pages + 1] = { title = title, text = tostring(text) } end

	page(_ "WC3 Items", _ "Items make a unit stronger. They come from invest, the shop, map events and enemies, and wait in your stash until you equip them. The pages below explain the rules, list every item and spell out what each effect does.")

	page(_ "Slots and the stash", table.concat({
		tostring(_ "<b>Slots</b>: a unit has one item slot per level, up to 4. Level 0 units carry no items."),
		tostring(_ "<b>Equipping</b>: right-click your unit, Items..., pick an item from your stash and press Equip. A weapon item asks which attack of its range takes it."),
		tostring(_ "<b>Replacing</b>: when every slot is full, equipping asks which item to replace. The replaced item is destroyed."),
		tostring(_ "<b>Death</b>: a unit that dies loses its items."),
		tostring(_ "<b>Stash</b>: each player has one. Send items to another player from the Items screen at any time."),
		tostring(_ "<b>Books</b>: used once for a permanent effect. They take no slot."),
		tostring(_ "<b>Counter-attacks</b>: the Items screen also sets which attacks a unit fights back with."),
	}, "\n\n"))

	local ids = {}
	for id in pairs(items.catalog()) do ids[#ids + 1] = id end
	table.sort(ids, function(a, b)
		local na, nb = tostring(items.get(a).name), tostring(items.get(b).name)
		if na ~= nb then return na < nb end
		return a < b
	end)
	local cards = {}
	for _i, id in ipairs(ids) do cards[#cards + 1] = items.card(items.get(id)) end
	page(_ "All items", table.concat(cards, "\n\n" .. ui.color(ui.MUTED, "――――――――") .. "\n\n"))

	page(_ "Effects explained", table.concat({
		tostring(_ "<b>Dodge X%</b>: enemies hit X% less often. Several dodge effects multiply. Chance to be hit never goes below 20% this way."),
		tostring(_ "<b>Resistance</b>: added to the unit's resistance, up to 80% for blade, pierce and impact, 90% for fire and cold, and 70% for arcane."),
		tostring(_ "<b>Chosen melee / ranged attack</b>: the bonus goes to the one attack picked when the weapon item was equipped."),
		tostring(_ "<b>Extra attack</b>: the unit gains a new attack built from its strongest one."),
	}, "\n\n"))

	page(_ "Blacksmith", string.format(tostring(
		_ "Bought once in the shop. A blacksmith hex appears next to your keep on every map: right-click it to melt an item from your stash. The item is destroyed and a random item of lower quality is forged from it. You can melt %d items per map. Items already at the lowest quality can't be melted."),
		config.blacksmith_melts_per_map or 4))
	return pages
end
