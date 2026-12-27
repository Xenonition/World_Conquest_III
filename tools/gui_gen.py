"""Small builders for GUI2 dialog layouts (gui/*.cfg), so a dialog is a short Python script
instead of 400 lines of nested [grid]s. Used by tools/gui_layouts.py; the .cfg files it writes
are committed and are the source the game reads.

Every list row is a toggle_panel: a plain panel row crashes the engine (DESIGN.md, Tests).
"""


def label(i, definition=None):
    d = f'definition = "{definition}"\n' if definition else ""
    return f'[label]\n{d}id = "{i}"\nuse_markup = true\n[/label]'


def image(i, linked=None):
    lg = f'linked_group = "{linked}"\n' if linked else ""
    return f'[image]\nid = "{i}"\n{lg}[/image]'


def button(i, text, return_value=None):
    rv = f"return_value = {return_value}\n" if return_value is not None else ""
    return f'[button]\nid = "{i}"\nlabel = _ "{text}"\n{rv}[/button]'


def menu(i, options):
    opts = "\n".join(f'[option]\nlabel = _ "{o}"\n[/option]' for o in options)
    return f'[menu_button]\nid = "{i}"\ndefinition = "default"\n{opts}\n[/menu_button]'


def textbox(i):
    return f'[text_box]\nid = "{i}"\ndefinition = "default"\nlabel = ""\n[/text_box]'


def scroll(i):
    return f'[scroll_label]\nid = "{i}"\nlabel = ""\nuse_markup = true\n[/scroll_label]'


def cell(content, align="left", grow=0, border="all", size=3):
    return (f'[column]\ngrow_factor = {grow}\nhorizontal_alignment = "{align}"\n'
            f'border = "{border}"\nborder_size = {size}\n{content}\n[/column]')


def fill(content, grow=1, size=3):
    return (f'[column]\ngrow_factor = {grow}\nhorizontal_grow = true\nvertical_grow = true\n'
            f'border = "all"\nborder_size = {size}\n{content}\n[/column]')


def row(*cols, grow=0):
    return f"[row]\ngrow_factor = {grow}\n" + "\n".join(cols) + "\n[/row]"


def grid(*rows):
    return "[grid]\n" + "\n".join(rows) + "\n[/grid]"


def hbox(*contents, align="left"):
    """One row of widgets side by side, in one cell."""
    return cell(grid(row(*[cell(c) for c in contents])), align=align)


def listbox(i, panel, *cols):
    """A listbox whose rows are a toggle_panel holding the given columns."""
    return f'''[listbox]
id = "{i}"
definition = "default"
horizontal_scrollbar_mode = "never"
vertical_scrollbar_mode = "initial_auto"
[list_definition]
[row]
[column]
horizontal_grow = true
[toggle_panel]
id = "{panel}"
{grid(row(*cols))}
[/toggle_panel]
[/column]
[/row]
[/list_definition]
[/listbox]'''


def title_row():
    return row(cell(label("title", "title")))


def dialog(comment, body, linked_groups=(), width=1200, height=700):
    groups = "\n".join(f'[linked_group]\nid = "{g}"\nfixed_width = true\n[/linked_group]' for g in linked_groups)
    doc = f'''#textdomain wesnoth-wc

{{gui/macros}}

# {comment}
# Written by tools/gui_layouts.py (edit there, then run it).

[resolution]
maximum_width = {width}
maximum_height = {height}
[helptip]
id = "tooltip_large"
[/helptip]
[tooltip]
id = "tooltip_large"
[/tooltip]
{groups}
{body}
[/resolution]
'''
    out, depth = [], 0
    for line in doc.split("\n"):
        s = line.strip()
        if s.startswith("[/"):
            depth -= 1
        out.append(("    " * max(depth, 0) + s) if s else "")
        if s.startswith("[") and not s.startswith("[/"):
            depth += 1
    return "\n".join(out)


def cards(i, panel, *rows_):
    """A horizontal_listbox: one card per offer, each card a toggle_panel of stacked rows."""
    return f'''[horizontal_listbox]
id = "{i}"
definition = "default"
horizontal_scrollbar_mode = "auto"
vertical_scrollbar_mode = "never"
[list_definition]
[row]
[column]
vertical_grow = true
[toggle_panel]
id = "{panel}"
{grid(*[row(cell(r, align="center")) for r in rows_])}
[/toggle_panel]
[/column]
[/row]
[/list_definition]
[/horizontal_listbox]'''
