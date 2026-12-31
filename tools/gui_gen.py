"""Small builders for GUI2 dialog layouts (gui/*.cfg), so a dialog is a short Python script
instead of 400 lines of nested [grid]s. Used by tools/gui_layouts.py; the .cfg files it writes
are committed and are the source the game reads.

Every list row is a toggle_panel: a plain panel row crashes the engine (DESIGN.md, Tests).
"""


def label(i, definition=None, wrap=None):
    """wrap: start a new line after about this many characters."""
    d = f'definition = "{definition}"\n' if definition else ""
    d += f"wrap = true\ncharacters_per_line = {wrap}\n" if wrap else ""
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


def toggle(i):
    """A tick box without text of its own."""
    return f'[toggle_button]\nid = "{i}"\ndefinition = "no_label"\n[/toggle_button]'


def textbox(i):
    return f'[text_box]\nid = "{i}"\ndefinition = "default"\nlabel = ""\n[/text_box]'


def scroll(i):
    return f'[scroll_label]\nid = "{i}"\nlabel = ""\nuse_markup = true\nvertical_scrollbar_mode = "auto"\n[/scroll_label]'


def detail_pane(i, width=600, height=380, share=2):
    """A scroll label with a minimum size (at most 1/share of the screen). Without it the pane is sized
    for the first text shown, and a longer one selected later has to scroll in a tiny box."""
    w = f'[spacer]\nwidth = "(min({width}, screen_width / {share}))"\nheight = 1\n[/spacer]'
    h = f'[spacer]\nwidth = 1\nheight = "(min({height}, screen_height / {share}))"\n[/spacer]'
    return grid(row(cell(h, size=0), fill(scroll(i), size=0), grow=1),
                row(cell("[spacer]\n[/spacer]", size=0), cell(w, size=0)))


def size_lock(content, width, height, i=None):
    """The content at exactly this size (formulas), whatever text it holds. i: an id, to hide it."""
    ident = f'id = "{i}"\n' if i else ""
    return (f'[size_lock]\n{ident}definition = "default"\nwidth = "({width})"\nheight = "({height})"\n'
            f'[widget]\n{content}\n[/widget]\n[/size_lock]')


def cell(content, align="left", grow=0, border="all", size=3, top=False):
    v = 'vertical_alignment = "top"\n' if top else ""
    return (f'[column]\ngrow_factor = {grow}\nhorizontal_alignment = "{align}"\n{v}'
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


def panel(content):
    """A thin frame around the content."""
    return f'[panel]\ndefinition = "box_display_no_blur"\n{content}\n[/panel]'


def listbox(i, panel, *cols, horizontal=False, linked=None, extra=""):
    """A listbox whose rows are a toggle_panel holding the given columns; horizontal: its rows
    stand side by side. linked: a linked group for the rows; extra: more keys, each ending in a newline."""
    lg = f'linked_group = "{linked}"\n' if linked else ""
    tag = "horizontal_listbox" if horizontal else "listbox"
    across, down = ("initial_auto", "never") if horizontal else ("never", "initial_auto")
    return f'''[{tag}]
id = "{i}"
definition = "default"
horizontal_scrollbar_mode = "{across}"
vertical_scrollbar_mode = "{down}"
{extra}[list_definition]
[row]
[column]
horizontal_grow = true
[toggle_panel]
id = "{panel}"
{lg}{grid(row(*cols))}
[/toggle_panel]
[/column]
[/row]
[/list_definition]
[/{tag}]'''


def title_row():
    return row(cell(label("title", "title")))


def dialog(comment, body, linked_groups=(), width=1200, height=700, same_height=()):
    groups = "\n".join(f'[linked_group]\nid = "{g}"\nfixed_width = true\n'
                       + ("fixed_height = true\n" if g in same_height else "") + "[/linked_group]" for g in linked_groups)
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
