"""Writes the generated GUI2 layouts in gui/. Run from the repo root: python tools/gui_layouts.py
Each function returns (file name, layout text)."""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gui_gen import (button, cell, detail_pane, dialog, fill, grid, hbox, image, label, listbox, menu, panel,  # noqa: E402
                     row, scroll, size_lock, textbox, title_row, toggle)


def unit_finder():
    tag_list = listbox("tag_list", "tag_panel", cell(label("tag_text"), grow=1))
    unit_cols = [cell(image("unit_icon", "u_icon")), cell(label("unit_name"), grow=1)]
    for c in ("where", "xp", "hp", "mp"):
        unit_cols.append(cell(label("unit_" + c)))
    unit_list = listbox("unit_list", "unit_panel", *unit_cols)
    body = grid(
        title_row(),
        row(hbox(label("mode_label"), menu("mode", ["Abilities", "Traits", "Items"]),
                 label("search_label"), textbox("search"),
                 label("sort_label"), menu("sort", ["XP", "HP", "MP"]))),
        row(fill(grid(row(fill(tag_list, grow=1), fill(unit_list, grow=3)))), grow=1),
        row(hbox(label("status"), button("goto_btn", "Go to", 1), button("cancel", "Close"), align="right")),
    )
    return "unit_finder_dialog.cfg", dialog(
        "Unit finder (lua/wc3/unit_finder.lua): search your units by ability, trait or item; sort by XP, HP, MP.",
        body, linked_groups=("u_icon",))


def blacksmith():
    stash = listbox("melt_list", "melt_panel", cell(image("melt_icon", "m_icon")), cell(label("melt_text"), grow=1))
    body = grid(
        title_row(),
        row(cell(label("intro"))),
        row(fill(grid(row(fill(stash, grow=1), fill(scroll("melt_card"), grow=1),
                          fill(grid(row(fill(scroll("forge_text"))),
                                    row(cell(image("result_icon"))),
                                    row(cell(label("result_text")))), grow=1)))), grow=1),
        row(hbox(label("uses"), button("melt_btn", "Melt and forge", 1), button("cancel", "Close"), align="right")),
    )
    return "blacksmith_dialog.cfg", dialog(
        "Blacksmith (lua/wc3/ui/blacksmith.lua): melt a stash item, forge a random weaker one.",
        body, linked_groups=("m_icon",))


def offers_with_detail(ok_label):
    """The merc camp and the trading post: offers with prices on the left, the selected one on the right."""
    offers = listbox("offer_list", "offer_panel", cell(image("offer_icon", "o_icon")),
                     cell(label("offer_text"), grow=1), cell(label("offer_price"), align="right"))
    return grid(
        row(cell(grid(row(cell(label("title", "title"), grow=1), cell(label("gold_label", "gold"), align="right"))))),
        row(cell(label("intro"))),
        row(fill(grid(row(fill(offers, grow=1), fill(detail_pane("detail"), grow=2), grow=1))), grow=1),
        row(hbox(label("note"), button("ok", ok_label), button("cancel", "Leave"), align="right")),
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
                 button("accept_btn", "Accept", 1), button("cancel", "Leave"), align="right")),
    )
    return "gacha_dialog.cfg", dialog(
        "Build a Hero (lua/wc3/gacha_hero.lua): the rolled hero, its bonuses, abilities and weapon "
        "specials in a list; the selected one explained on the right.", body, linked_groups=("p_icon",),
        width=1200, height=720)


def invest():
    offers = listbox("offer_list", "offer_panel", cell(image("offer_icon", "o_icon")), cell(label("offer_text"), grow=1))
    body = grid(
        title_row(),
        row(cell(label("intro"))),
        row(fill(grid(row(fill(offers, grow=1), fill(detail_pane("detail"), grow=2), grow=1))), grow=1),
        row(hbox(button("status_btn", "Team bonuses"), button("ok", "Take"), align="right")),
    )
    return "invest_dialog.cfg", dialog(
        "Invest (lua/game_mechanics/invest/invest_show_dialog.lua): supplies, items, heroes and "
        "training in one list; the selected offer explained on the right.", body, linked_groups=("o_icon",),
        width=1200, height=720)


def trading_post():
    return "trading_post_dialog.cfg", dialog(
        "Trading post (lua/wc3/poi.lua): three items for sale, the selected one's card on the right.",
        offers_with_detail("Buy"), linked_groups=("o_icon",), width=1200, height=720)


def item_popup():
    toggle = '[toggle_button]\nid = "dont_ask"\ndefinition = "default"\nlabel = _ "Don\'t ask again"\n[/toggle_button]'
    body = grid(
        title_row(),
        row(cell(label("intro"))),
        row(fill(grid(row(cell(image("item_image")), fill(scroll("item_card"))))), grow=1),
        row(hbox(toggle, button("cancel", "Leave it"), button("ok", "Pick up"), align="right")),
    )
    return "item_popup_dialog.cfg", dialog(
        "Item popup (lua/wc3/ui/item_popup.lua): pick up an item, or remind what one does.",
        body, width=640, height=520)


def confirm():
    body = grid(
        title_row(),
        row(fill(grid(row(cell(image("confirm_image")), fill(scroll("confirm_text"))))), grow=1),
        row(hbox(button("cancel", "No"), button("ok", "Yes"), align="right")),
    )
    return "confirm_dialog.cfg", dialog(
        "Yes/no question with a picture (ui.confirm in lua/wc3/ui/common.lua).", body, width=640, height=420)


def debug_panel():
    sections = listbox("section_list", "section_panel", cell(label("section_text"), grow=1))
    actions = listbox("action_list", "action_panel", cell(label("action_text"), grow=1))
    body = grid(
        title_row(),
        row(cell(label("note"))),
        row(fill(grid(row(fill(sections, grow=1), fill(grid(row(fill(actions), grow=1),
                                                             row(fill(scroll("output")), grow=1)), grow=3)))), grow=1),
        row(hbox(button("off_btn", "Turn debug off", 2), button("run_btn", "Run", 1), button("cancel", "Close"), align="right")),
    )
    return "debug_dialog.cfg", dialog(
        "Debug panel (lua/wc3/debug_panel.lua): sections on the left, their actions on the right.", body)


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
    entries = listbox("entry_list", "entry_panel", cell(image("entry_icon", "e_icon")), cell(label("entry_text"), grow=1))
    # two Related lists that take turns (lua/wc3/ui/catalogue.lua): a list can't be refilled from
    # inside its own click handler (the engine crashes), so a click fills the other one
    related_a = listbox("related_a", "related_panel", cell(label("related_text"), grow=1))
    related_b = listbox("related_b", "related_panel", cell(label("related_text"), grow=1))
    detail = grid(row(fill(scroll("detail")), grow=3),
                  row(cell(label("related_label"))),
                  row(fill(related_a), grow=2),
                  row(fill(related_b), grow=2))
    body = grid(
        title_row(),
        row(hbox(label("search_label"), textbox("search"), label("status"))),
        row(fill(grid(row(fill(cats, grow=1), fill(entries, grow=2), fill(detail, grow=3)))), grow=1),
        row(hbox(button("back_btn", "Back"), button("change_btn", "Change"),
                 button("help_btn", "Open in Wesnoth help", 3), button("cancel", "Close"), align="right")),
    )
    return "catalogue_dialog.cfg", dialog(
        "Catalogue (lua/wc3/ui/catalogue.lua, was the Wocopedia): categories, matching entries, the entry's "
        "text and its links; one search box across everything.", body, linked_groups=("e_icon",), width=1300, height=760)


LAYOUTS = [unit_items, unit_finder, blacksmith, merc, trading_post, gacha, invest, item_popup, confirm, debug_panel, catalogue]

if __name__ == "__main__":
    root = os.path.join(os.path.dirname(__file__), "..", "gui")
    for fn in LAYOUTS:
        name, text = fn()
        with open(os.path.join(root, name), "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
        print("wrote gui/" + name)
