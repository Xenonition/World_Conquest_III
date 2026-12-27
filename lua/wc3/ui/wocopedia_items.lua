-- Wocopedia pages for WC3 items (ADR 0002, decision 7): { { title, text }, ... }, the first is
-- the category page. Item lines come from items.card, so the help can't drift from the items.

local _ = wesnoth.textdomain 'wesnoth-wc'
local ui = wesnoth.dofile("./common.lua")

-- LotI's slots become page groups (the slots themselves are gone: any item fits any slot)
local GROUP_ORDER = { "melee", "ranged", "legendary_weapon", "armour", "helm", "cloak", "boots",
	"gauntlets", "amulet", "ring", "legendary_gear", "artifact", "book", "potion", "other" }
local GROUP_NAME = {
	melee = _ "Melee weapons", ranged = _ "Ranged weapons", legendary_weapon = _ "Legendary weapons",
	armour = _ "Armour", helm = _ "Helmets", cloak = _ "Cloaks", boots = _ "Boots", gauntlets = _ "Gauntlets",
	amulet = _ "Amulets", ring = _ "Rings", legendary_gear = _ "Legendary armour", book = _ "Books",
	potion = _ "Potions", artifact = _ "World Conquest artifacts", other = _ "Other items",
}
local GROUP_OF = { armour = "armour", helm = "helm", cloak = "cloak", boots = "boots", gauntlets = "gauntlets",
	amulet = "amulet", ring = "ring", weaponword = "legendary_weapon", armourword = "legendary_gear",
	limited = "book", potion = "potion", artifact = "artifact" }
for _i, s in ipairs({ "sword", "axe", "dagger", "spear", "mace", "staff", "polearm", "exotic", "claws", "essence" }) do
	GROUP_OF[s] = "melee"
end
for _i, s in ipairs({ "bow", "xbow", "knife", "sling", "thunderstick" }) do GROUP_OF[s] = "ranged" end

local CARDS_PER_PAGE = 20
local cached -- the catalogue doesn't change during a game, so the pages are built once

return function(items, config)
	if cached then return cached end
	local pages = {}
	local function page(title, text) pages[#pages + 1] = { title = title, text = tostring(text) } end

	page(_ "WC3 Items", _ "Items make a unit stronger. They come from invest, the shop, map events and enemies, and wait in your stash until you equip them. The pages below explain the rules, list every item and spell out what each effect does.")

	page(_ "Slots and the stash", table.concat({
		tostring(_ "<b>Slots</b>: a unit has one item slot per level, up to 4. Level 0 units carry no items."),
		tostring(_ "<b>Equipping</b>: right-click your unit, Items..., pick an item from your stash and press Equip. A weapon item asks which attack of its range takes it."),
		tostring(_ "<b>Replacing</b>: when every slot is full, equipping asks which item to replace. The replaced item is destroyed."),
		tostring(_ "<b>Death</b>: a unit that dies loses its items."),
		tostring(_ "<b>Stash</b>: each player has one. Send items to another player from the Items screen at any time."),
		tostring(_ "<b>Books and potions</b>: used once for a permanent effect. They take no slot."),
		tostring(_ "<b>Counter-attacks</b>: the Items screen also sets which attacks a unit fights back with."),
	}, "\n\n"))

	-- one page per kind of item (LotI's old slot names), cards sorted by name
	local groups, order = {}, {}
	for id, item in pairs(items.catalog()) do
		local g = GROUP_OF[item.loti_sort or ""] or "other"
		if not groups[g] then groups[g] = {} end
		table.insert(groups[g], id)
	end
	for _i, g in ipairs(GROUP_ORDER) do
		if groups[g] then order[#order + 1] = g end
	end
	for _i, g in ipairs(order) do
		local ids = groups[g]
		table.sort(ids, function(a, b)
			local na, nb = tostring(items.get(a).name), tostring(items.get(b).name)
			if na ~= nb then return na < nb end
			return a < b
		end)
		-- at most CARDS_PER_PAGE cards a page: the engine draws a page as one image, which can't be
		-- taller than 32767 px (cairo; "Text is too long to render" in 1.18 font/text.cpp), and
		-- a 100-item page passed that
		local chunks = math.ceil(#ids / CARDS_PER_PAGE)
		for c = 1, chunks do
			local cards = {}
			for j = (c - 1) * CARDS_PER_PAGE + 1, math.min(c * CARDS_PER_PAGE, #ids) do
				cards[#cards + 1] = items.card(items.get(ids[j]))
			end
			local title = chunks > 1 and string.format("%s (%d/%d)", tostring(GROUP_NAME[g]), c, chunks) or GROUP_NAME[g]
			page(title, table.concat(cards, "\n\n" .. ui.color(ui.MUTED, "――――――――") .. "\n\n"))
			pages[#pages].group, pages[#pages].count = g, #cards
		end
	end

	page(_ "Effects explained", table.concat({
		tostring(_ "<b>Chosen attack</b>: a weapon item adds its bonuses to the one attack picked when it was equipped: a melee attack for melee weapons, a ranged one for ranged weapons, any attack for legendary weapons."),
		tostring(_ "<b>Magic attacks</b>: ranged fire, cold and arcane attacks, and a few spell-like attacks such as ensnare or thorns. They only get bonuses that name magic attacks; weapon items and other damage bonuses never apply to them."),
		tostring(_ "<b>Non-magic attacks</b>: every other attack."),
		tostring(_ "<b>Dodge X%</b>: enemies hit X% less often. Several dodge effects multiply. Chance to be hit never goes below 20% this way."),
		tostring(_ "<b>Armour X%</b>: X% less blade and pierce damage taken and half that against impact. Several armour effects multiply."),
		tostring(_ "<b>Resistance</b>: added to the unit's resistance. Items stop at 80% for blade, pierce and impact, 90% for fire and cold, and 70% for arcane."),
		tostring(_ "<b>Penetration</b>: enemies this unit attacks have that much less resistance of that type, down to -80%."),
		tostring(_ "<b>Suck X</b>: heals the attacker X HP on each hit."),
		tostring(_ "<b>Devastating blow</b>: a chance on each hit that the target loses a fifth of its current HP. It can't kill."),
		tostring(_ "<b>Strikes merge into one</b>: the attack hits once, for the damage of all its strikes together."),
		tostring(_ "<b>Extra attack</b>: the unit gains a new attack built from its strongest one."),
		tostring(_ "<b>Set bonus</b>: extra effects while the unit also wears the named item."),
		tostring(_ "<b>Percent bonuses</b> on the same attack multiply, in the order the items were equipped."),
	}, "\n\n"))

	page(_ "Blacksmith", string.format(tostring(
		_ "Bought once in the shop. A blacksmith hex appears next to your keep on every map: right-click it to melt an item from your stash. The item is destroyed and a random item of lower quality is forged from it. You can melt %d items per map. Items already at the lowest quality can't be melted."),
		config.blacksmith_melts_per_map or 4))
	cached = pages
	return pages
end
