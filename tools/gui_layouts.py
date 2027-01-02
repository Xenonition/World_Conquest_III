"""Writes the generated GUI2 layouts in gui/. Run from the repo root: python tools/gui_layouts.py
Each function returns (file name, layout text)."""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gui_gen import (button, cell, detail_pane, dialog, fill, grid, hbox, image, label, listbox, menu, panel,  # noqa: E402
                     row, scroll, size_lock, textbox, title_row, toggle)


def spacer(width=1, height=1):
    return f'[spacer]\nwidth = "({width})"\nheight = "({height})"\n[/spacer]'


def at_least(content, width):
    """The content, never narrower than this (for texts that change after the dialog is laid out)."""
    return grid(row(fill(content, size=0)), row(cell(spacer(width), size=0)))


SHOP_H = "min(430, screen_height - 300)"


def shop():
    tabs = listbox("tab_list", "tab_panel", cell(label("tab_text"), size=8), horizontal=True)
    rows = listbox("shop_list", "shop_panel", cell(image("item_icon", "s_icon")),
                   cell(label("item_name", wrap=26), grow=1), cell(label("item_price"), align="right"))
    icon = grid(row(cell(image("detail_icon"), size=0), cell(spacer(1, 72), size=0)))
    detail = panel(grid(
        row(cell(grid(row(cell(icon), fill(at_least(label("detail_name", wrap=50), "min(500, screen_width / 3)")))))),
        row(cell(size_lock(scroll("detail_text"), "min(640, screen_width - 560)", f"{SHOP_H} - 140"))),
        row(fill(grid(row(cell(grid(row(cell(spacer(1, 84), size=0), cell(label("after_label", wrap=46), size=0))), grow=1), cell(at_least(button("buy_btn", "Buy"), "210"), align="right"))))),
    ))
    body = grid(
        row(fill(grid(row(cell(label("title", "title"), grow=1), cell(label("gold_label", "gold"), align="right")),
                      row(cell(label("when_label"), grow=1), cell(label("discount_label"), align="right"))))),
        row(cell(tabs)),
        row(cell(grid(row(cell(size_lock(rows, "min(440, screen_width / 3)", SHOP_H), top=True), cell(detail, top=True))))),
        row(fill(grid(row(fill(at_least(label("cart_label", wrap=90), "min(680, screen_width / 2)")),
                          cell(button("army_btn", "Your army", 21), align="right"),
                          cell(button("woco_btn", "WoCopedia", 20), align="right"),
                          cell(button("undo_btn", "Undo last"), align="right"),
                          cell(button("ok", "Done shopping"), align="right"))))),
    )
    return "shop_dialog.cfg", dialog(
        "Between-map shop (lua/wc3/shop.lua): tabs, the offers on the left, the selected one explained on the "
        "right, what you are buying at the bottom.", body, linked_groups=("s_icon",), width=1240, height=720)


def unit_finder():
    def bar(c):
        return grid(row(cell(label("unit_" + c), size=0)), row(cell(image(c + "_bar"), size=0)))

    quick = [cell(button(f"quick_{i}", "Quick pick")) for i in range(1, 6)]
    head = grid(row(cell(spacer(54)), fill(label("head_name"), grow=1), cell(at_least(button("sort_hp", "HP"), 110)),
                    cell(at_least(button("sort_xp", "XP"), 110)), cell(at_least(button("sort_mp", "Moves"), 90))))
    unit_list = listbox("unit_list", "unit_panel", cell(image("unit_icon", "u_icon")),
                        cell(at_least(label("unit_name", wrap=26), 210)),
                        cell(at_least(label("unit_what", wrap=52), 400), grow=1),
                        cell(at_least(bar("hp"), 110)), cell(at_least(bar("xp"), 110)), cell(at_least(label("unit_mp"), 70)))
    body = grid(
        title_row(),
        row(fill(grid(row(cell(label("search_label")), fill(textbox("search")), cell(button("clear_btn", "Clear")))))),
        row(cell(grid(row(cell(label("quick_label")), *quick)))),
        row(fill(head)),
        row(cell(size_lock(unit_list, "min(1060, screen_width - 120)", "min(380, screen_height - 330)"))),
        row(fill(grid(row(fill(label("status")), cell(button("goto_btn", "Go to unit", 1), align="right"),
                          cell(button("cancel", "Close"), align="right"))))),
    )
    return "unit_finder_dialog.cfg", dialog(
        "Unit finder (lua/wc3/unit_finder.lua): all your units; one search over names, abilities, traits and items; "
        "click a heading to sort.", body, linked_groups=("u_icon",))


def blacksmith():
    stash = listbox("melt_list", "melt_panel", cell(image("melt_icon", "m_icon")), cell(label("melt_text", wrap=30), grow=1))
    height = "min(460, screen_height - 340)"
    width = "min(560, screen_width - 460)"
    slots = [cell(size_lock(grid(row(cell(image(f"fuse_icon_{i}")), cell(label(f"fuse_name_{i}", wrap=22), grow=1))),
                            "min(240, (screen_width - 300) / 3)", "50")) for i in (1, 2, 3)]
    # The card and the note have fixed sizes, so the Melt button stays put from one melt to the next
    selected = panel(grid(
        row(cell(label("item_header"))),
        row(cell(grid(row(cell(grid(row(cell(image("item_icon"), size=0), cell(spacer(1, 72), size=0)))),
                          fill(at_least(label("item_name", wrap=44), "min(420, screen_width / 3)")))))),
        row(cell(size_lock(scroll("item_card"), width, height + " - 190"))),
        row(cell(size_lock(scroll("melt_note"), width, "52"))),
        row(fill(grid(row(fill(button("melt_btn", "Melt", 1)), fill(button("scrap_btn", "Scrap", 2)),
                          fill(button("add_btn", "Add to Fuse")))))),
    ))
    body = grid(
        row(fill(grid(row(cell(label("title", "title"), grow=1), cell(label("uses"), align="right"),
                          cell(at_least(label("gold_label", "gold"), 100), align="right"))))),
        row(cell(grid(row(
            cell(grid(row(cell(label("stash_header"))),
                      row(cell(size_lock(stash, "min(360, screen_width / 3)", height + " - 50"))),
                      row(cell(label("stash_note", wrap=44)))), top=True),
            cell(selected, top=True))))),
        row(cell(label("fuse_note"))),
        row(fill(grid(row(*slots, cell(button("fuse_btn", "Fuse these 3", 3)),
                          cell(button("cancel", "Close"), align="right", grow=1))))),
    )
    return "blacksmith_dialog.cfg", dialog(
        "Blacksmith (lua/wc3/ui/blacksmith.lua): the stash, the selected item with what melting it does, and three items to fuse.",
        body, linked_groups=("m_icon",), width=1240, height=720)


def offers_with_detail(ok_label, *buttons):
    """The merc camp and the trading post: offers with prices on the left, the selected one on the right."""
    offers = listbox("offer_list", "offer_panel", cell(image("offer_icon", "o_icon")),
                     cell(label("offer_text"), grow=1), cell(label("offer_price"), align="right"))
    return grid(
        row(cell(grid(row(cell(label("title", "title"), grow=1), cell(label("gold_label", "gold"), align="right"))))),
        row(cell(label("intro"))),
        row(fill(grid(row(fill(offers, grow=1), fill(detail_pane("detail"), grow=2), grow=1))), grow=1),
        row(hbox(label("note"), *buttons, button("woco_btn", "WoCopedia", 20), button("ok", ok_label), button("cancel", "Leave"), align="right")),
    )


def merc():
    return "merc_dialog.cfg", dialog(
        "Mercenary camp (lua/wc3/poi.lua): three units for hire, the selected one explained on the right.",
        offers_with_detail("Hire"), linked_groups=("o_icon",), width=1200, height=720)


def gacha():
    parts = listbox("part_list", "part_panel", cell(image("part_icon", "p_icon")), cell(label("part_text"), grow=1))
    hero = grid(row(cell(image("hero_image"), align="center")),
                row(cell(label("hero_name_label"))))
    body = grid(
        row(cell(grid(row(cell(label("title", "title"), grow=1), cell(label("gold_label", "gold"), align="right"))))),
        row(cell(label("discount_label"))),
        row(fill(grid(row(cell(hero), fill(parts, grow=1), fill(detail_pane("detail"), grow=2), grow=1))), grow=1),
        row(hbox(button("reroll_all_btn", "Reroll all"), button("reroll_bonuses_btn", "Reroll bonuses"),
                 button("reroll_bigger_btn", "Bigger"), button("debug_pick_btn", "Debug: edit roll", 2),
                 button("woco_btn", "WoCopedia", 20),
                 button("accept_btn", "Accept", 1), button("cancel", "Leave"), align="right")),
    )
    return "gacha_dialog.cfg", dialog(
        "Build a Hero (lua/wc3/gacha_hero.lua): the rolled hero, its bonuses, abilities and weapon "
        "specials in a list; the selected one explained on the right.", body, linked_groups=("p_icon",),
        width=1200, height=720)


def invest():
    offers = listbox("offer_list", "offer_panel", cell(image("offer_icon", "o_icon")), cell(label("offer_text", wrap=30), grow=1),
                     cell(at_least(label("offer_mark"), "60"), align="right"))
    height = "min(480, screen_height - 280)"
    detail = grid(
        row(cell(size_lock(scroll("detail"), "min(640, screen_width - 500)", f"{height} - 50"))),
        row(cell(at_least(button("choose_btn", "Choose"), "180"), align="right")),
    )
    body = grid(
        title_row(),
        row(cell(at_least(label("intro"), "min(900, screen_width - 120)"))),
        row(cell(grid(row(cell(size_lock(offers, "min(400, screen_width / 3)", height), top=True), cell(detail, top=True))))),
        row(fill(grid(row(fill(at_least(label("summary", wrap=100), "min(700, screen_width / 2)")),
                          cell(button("army_btn", "Your army", 21), align="right"),
                          cell(button("woco_btn", "WoCopedia", 20), align="right"),
                          cell(button("status_btn", "Team bonuses"), align="right"), cell(button("ok", "Done"), align="right"))))),
    )
    return "invest_dialog.cfg", dialog(
        "Invest (lua/game_mechanics/invest/invest_show_dialog.lua): supplies, items, heroes and "
        "training in one list, all picks made in one go; the selected offer explained on the right.", body, linked_groups=("o_icon",),
        width=1200, height=720)


def trading_post():
    return "trading_post_dialog.cfg", dialog(
        "Trading post (lua/wc3/poi.lua): three items for sale, the selected one's card on the right.",
        offers_with_detail("Buy", button("army_btn", "Your army", 21)), linked_groups=("o_icon",), width=1200, height=720)


def army():
    units = listbox("army_list", "army_panel", cell(image("army_icon", "a_icon")), cell(label("army_text", wrap=38), grow=1),
                    cell(label("army_note", wrap=24), align="right"))
    height = "min(520, screen_height - 230)"
    detail = grid(row(cell(at_least(label("detail_name", wrap=50), "min(400, screen_width / 3)"))),
                  row(cell(size_lock(scroll("detail"), "min(500, screen_width - 680)", height + " - 40"))))
    body = grid(
        title_row(),
        row(cell(at_least(label("hint", wrap=130), "min(900, screen_width - 120)"))),
        row(cell(grid(row(cell(size_lock(units, "min(580, screen_width / 2)", height), top=True), cell(detail, top=True))))),
        row(cell(button("ok", "Back"), align="right")),
    )
    return "army_dialog.cfg", dialog(
        "Your army (lua/wc3/ui/army.lua): the stash and every unit with its items on the left, the selected one "
        "explained on the right. To look only.", body, linked_groups=("a_icon",), width=1200, height=720)


def item_popup():
    toggle_box = '[toggle_button]\nid = "dont_ask"\ndefinition = "default"\nlabel = _ "Always pick up without asking (change it in WoCopedia, Settings)"\n[/toggle_button]'
    body = grid(
        row(cell(grid(row(cell(image("item_image")), cell(grid(row(cell(label("title", "title"))), row(cell(label("intro"))))))))),
        row(cell(size_lock(scroll("item_card"), "min(600, screen_width - 80)", "min(260, screen_height - 320)"))),
        row(cell(label("note", wrap=80))),
        row(cell(toggle_box)),
        row(hbox(button("cancel", "Leave it here"), button("ok", "Pick up"), align="right")),
    )
    return "item_popup_dialog.cfg", dialog(
        "Item popup (lua/wc3/ui/item_popup.lua): pick up an item, or remind what one does.",
        body, width=680, height=560)


def confirm():
    body = grid(
        title_row(),
        row(fill(grid(row(cell(image("confirm_image")), fill(scroll("confirm_text"))))), grow=1),
        row(hbox(button("cancel", "No"), button("ok", "Yes"), align="right")),
    )
    return "confirm_dialog.cfg", dialog(
        "Yes/no question with a picture (ui.confirm in lua/wc3/ui/common.lua).", body, width=640, height=420)


def debug_panel():
    pages = listbox("page_list", "page_panel", cell(label("page_text", wrap=20), grow=1))
    entries = listbox("entry_list", "entry_panel", cell(image("entry_icon", "d_icon")),
                      cell(label("entry_text", wrap=26), grow=1), cell(label("entry_sub", wrap=24), align="right"))
    height = "min(470, screen_height - 270)"
    left = "min(420, screen_width / 3)"
    right = "min(560, screen_width - 230 - screen_width / 3)"
    filters = grid(row(
        cell(at_least(menu("kind_items", ["All kinds", "Melee weapons", "Ranged weapons", "Weapons for all attacks", "Gear", "Used once"]), 185)),
        cell(menu("kind_buffs", ["All buffs", "Stats", "Resistances", "Abilities", "Attacks"])),
        cell(menu("kind_levels", ["All levels"] + [f"Level {i}" for i in range(7)])),
        cell(at_least(menu("sort", ["Most points first", "Fewest points first", "By name"]), 185))))
    middle = grid(
        row(fill(grid(row(fill(textbox("search")), cell(button("clear_btn", "Clear")))))),
        row(cell(grid(row(cell(spacer(1, 34), size=0), cell(filters, size=0))))),
        row(cell(size_lock(entries, left, height + " - 90"))),
        row(cell(grid(row(cell(button("prev_btn", "Previous")), cell(at_least(label("leaf_label"), 120)), cell(button("next_btn", "Next")))))))
    detail = grid(
        row(cell(size_lock(scroll("detail"), right, height + " - 60"))),
        row(cell(at_least(label("why", wrap=60), "400"))),
        row(cell(grid(row(cell(at_least(label("amount_label"), 110), align="right"), cell(size_lock(textbox("amount"), "80", "32")))))),
        row(cell(grid(row(*[cell(at_least(button(f"act_{i}", "Add", 10 + i), 165)) for i in (1, 2, 3)])))))
    body = grid(
        row(fill(grid(row(cell(label("title", "title")), cell(label("note"), grow=1),
                          cell(at_least(label("side_label"), 260), align="right"),
                          cell(button("side_prev", "Previous", 3), align="right"), cell(button("side_next", "Next side", 4), align="right"))))),
        row(cell(grid(row(cell(at_least(pages, 170), top=True), cell(middle, top=True), cell(detail, top=True))))),
        row(fill(grid(row(fill(at_least(label("status", wrap=90), "min(600, screen_width / 2)")),
                          cell(button("off_btn", "Turn debug off", 2), align="right"),
                          cell(button("cancel", "Close"), align="right"))))),
    )
    return "debug_dialog.cfg", dialog(
        "Debug panel (lua/wc3/ui/debug.lua): pages, the page's entries with a search box, the selected entry and "
        "what can be done with it.", body, linked_groups=("d_icon",), width=1300, height=760)


def unit_items():
    slots = listbox("slot_list", "slot_panel", cell(image("slot_icon")),
                    cell(label("slot_text", wrap=20), grow=1), horizontal=True, linked="slot")
    attacks = listbox("attack_list", "attack_panel", cell(toggle("retal_toggle")), cell(label("attack_text"), grow=1),
                      horizontal=True, extra="has_minimum = false\n")
    stash = listbox("stash_list", "stash_panel", cell(image("stash_icon", "stash_icon")),
                    cell(label("stash_text", wrap=26), grow=1))
    inventory = grid(row(hbox(label("stash_header"), menu("filter", ["All", "Weapons", "Gear", "Books and potions"]))),
                     row(fill(stash, size=0), grow=1))

    def card(name, height, *below):
        # size_lock: both cards stay the same size whatever they say. The spacers keep room for
        # the 72 px picture and for longer names than the first one shown.
        picture = grid(row(cell(image(name + "_icon"), size=0), cell("[spacer]\nheight = 72\n[/spacer]", size=0)))
        name_box = grid(row(fill(label(name + "_name", wrap=26), size=0)),
                        row(cell('[spacer]\nwidth = "(min(270, screen_width / 7))"\n[/spacer]', size=0)))
        return panel(grid(row(cell(label(name + "_header"))),
                          row(cell(grid(row(cell(picture), fill(name_box))))),
                          row(cell(size_lock(scroll(name + "_card"), "min(420, (screen_width - 480) / 2)",
                                         f"min({height}, screen_height - {810 - height})"), top=True), grow=1), *below))

    body = grid(
        row(fill(grid(row(cell(image("unit_image")), cell(label("unit_info")), fill(slots))))),
        row(fill(grid(row(fill(inventory, grow=1), fill(card("equipped", 400), grow=2),
                          fill(card("item", 340, row(fill(label("action_note", wrap=50))),
                                    row(fill(button("action_btn", "Equip", 1)))), grow=2), grow=1))), grow=1),
        row(cell(grid(row(cell(label("attacks_header")), fill(attacks))))),
        row(hbox(button("send_btn", "Send to player...", 3), button("ok", "Close"), align="right")),
    )
    return "unit_items_dialog.cfg", dialog(
        "Unit items (lua/wc3/ui/unit_items.lua): the unit and its slots across the top, the player's stash on "
        "the left, the equipped and the selected item side by side, the counter-attack ticks at the bottom.",
        body, linked_groups=("stash_icon", "slot"), same_height=("slot",), width=1300, height=800)


def catalogue():
    cats = listbox("cat_list", "cat_panel", cell(label("cat_text"), grow=1))
    entries = listbox("entry_list", "entry_panel", cell(image("entry_icon", "e_icon")), cell(label("entry_text", wrap=30), grow=1),
                      cell(label("entry_sub", wrap=18), align="right"))
    # two link lists that take turns (lua/wc3/ui/catalogue.lua): a list can't be refilled from
    # inside its own click handler (the engine crashes), so a click fills the other one.
    # has_minimum: no row starts selected, so a single link can be clicked too.
    links = [listbox(f"related_{x}", "related_panel", cell(label("related_text", wrap=44), grow=1),
                     cell(label("related_kind"), align="right"), extra="has_minimum = false\n") for x in "ab"]
    left = "min(420, screen_width / 3)"
    right = "min(560, screen_width - 260 - screen_width / 3)"
    entries_side = grid(
        row(cell(menu("kind", ["All kinds", "Melee weapons", "Ranged weapons", "Weapons for all attacks", "Gear", "Used once"]))),
        row(cell(size_lock(entries, left, "min(500, screen_height - 260)"))),
        row(cell(grid(row(cell(button("prev_btn", "Previous")), cell(at_least(label("page_label"), 130)), cell(button("next_btn", "Next")))))))
    detail = grid(
        # an entry without links gets the whole height: detail_full takes turns with the rest
        row(cell(size_lock(scroll("detail_full"), right, "min(500, screen_height - 260) + 40", "full_box"))),
        row(cell(size_lock(scroll("detail"), right, "min(500, screen_height - 260) * 6 / 10", "detail_box"))),
        row(fill(grid(row(fill(at_least(label("related_label"), 260)),
                          cell(menu("links", ["All links", "Units", "Items", "Abilities", "Weapon specials", "Other"]), align="right"))))),
        row(cell(size_lock(grid(*[row(fill(x, size=0), grow=1) for x in links]), right, "min(500, screen_height - 260) * 4 / 10", "links_box"))))
    body = grid(
        row(fill(grid(row(cell(label("title", "title")), cell(label("search_label")), fill(textbox("search")),
                          cell(button("clear_btn", "Clear")))))),
        row(cell(grid(row(cell(cats, top=True), cell(entries_side, top=True), cell(detail, top=True))))),
        row(hbox(button("back_btn", "Back"), button("change_btn", "Change"),
                 button("help_btn", "Open in Wesnoth help", 3), button("cancel", "Close"), align="right")),
    )
    return "catalogue_dialog.cfg", dialog(
        "Catalogue (lua/wc3/ui/catalogue.lua, was the Wocopedia): categories, matching entries in pages, the entry's "
        "text and its links; one search box across everything.", body, linked_groups=("e_icon",), width=1300, height=760)


def run():
    tabs = listbox("tab_list", "tab_panel", cell(label("tab_text"), size=8), horizontal=True)
    rows = listbox("pick_list", "pick_panel", cell(image("pick_icon", "r_icon")),
                   cell(label("pick_text", wrap=30), grow=1), cell(label("pick_mark"), align="right"))
    bonuses = listbox("bonus_list", "bonus_panel", cell(toggle("bonus_toggle")), cell(label("bonus_text", wrap=50), grow=1),
                      extra="has_minimum = false\n")
    height = "min(530, screen_height - 330)"
    width = "min(620, screen_width - 560)"
    icon = grid(row(cell(image("detail_icon"), size=0), cell(spacer(1, 72), size=0)))
    # a row without bonuses gets the whole height: detail_full takes turns with the rest
    detail = panel(grid(
        row(cell(grid(row(cell(icon), fill(at_least(label("detail_name", wrap=50), "min(480, screen_width / 3)")))))),
        row(cell(size_lock(scroll("detail_full"), width, f"{height} - 130", "full_box"))),
        row(cell(size_lock(scroll("detail"), width, f"({height} - 160) * 6 / 10", "detail_box"))),
        row(cell(label("bonus_label", wrap=80))),
        row(cell(size_lock(bonuses, width, f"({height} - 160) * 4 / 10", "bonus_box"))),
        row(cell(at_least(button("choose_btn", "Choose"), "180"), align="right")),
    ))
    body = grid(
        title_row(),
        row(cell(tabs)),
        row(cell(at_least(label("hint", wrap=130), "min(1000, screen_width - 120)"))),
        row(cell(grid(row(cell(size_lock(rows, "min(420, screen_width / 3)", height), top=True), cell(detail, top=True))))),
        row(fill(grid(row(fill(at_least(label("summary", wrap=100), "min(800, screen_width / 2)")),
                          cell(button("woco_btn", "WoCopedia", 20), align="right"),
                          cell(button("ok", "Start the run"), align="right"))))),
    )
    return "run_dialog.cfg", dialog(
        "Prepare your run (lua/wc3/ui/run_window.lua): a tab per mechanic that carries over between campaigns, its "
        "choices on the left, the selected one explained on the right.", body, linked_groups=("r_icon",),
        width=1240, height=800)


LAYOUTS = [run, shop, unit_items, unit_finder, blacksmith, merc, trading_post, gacha, invest, army, item_popup, confirm, debug_panel, catalogue]

if __name__ == "__main__":
    root = os.path.join(os.path.dirname(__file__), "..", "gui")
    for fn in LAYOUTS:
        name, text = fn()
        with open(os.path.join(root, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("wrote gui/" + name)
