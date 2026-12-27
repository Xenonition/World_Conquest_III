"""Minimal parser for Wesnoth's preprocessed WML (the .plain file from `wesnoth -p`).

Nodes are dicts: {"tag": name, "attrs": {key: value}, "children": [node, ...]}.
Good enough for data audits; not a full WML implementation (no [+tag] merging, no
translatable-string metadata beyond stripping the leading `_`).
"""
import re

_KEY = re.compile(r"^([A-Za-z0-9_,]+)\s*=\s*(.*)$")
_TAG = re.compile(r"^\[(/)?(\+)?([A-Za-z0-9_]+)\]")


def _strip_value(v):
    v = v.strip()
    if v.startswith("_ "):
        v = v[2:].strip()
    elif v.startswith("_\""):
        v = v[1:]
    parts = []
    # Concatenation with '+' between quoted pieces
    for piece in re.split(r'"\s*\+\s*_?\s*"', v):
        parts.append(piece)
    v = "".join(parts)
    if v.startswith('"') and v.endswith('"') and len(v) >= 2:
        v = v[1:-1]
    v = v.replace('""', '"')
    if v.startswith("<<") and v.endswith(">>"):
        v = v[2:-2]
    return v


def _quotes_open(s):
    # A value is unfinished while it has an odd number of quotes outside << >>
    if "<<" in s and ">>" not in s.split("<<", 1)[1]:
        return True
    if "<<" in s:
        return False
    return s.count('"') % 2 == 1


def parse(path):
    root = {"tag": "", "attrs": {}, "children": []}
    stack = [root]
    with open(path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    # Drop the preprocessor's location/textdomain markers (byte 0xFE, read here as U+FFFD);
    # each runs to the end of its line and can split a key=value pair across lines.
    text = re.sub("\ufffd(?:line|textdomain)[^\n]*\n", "", text)
    lines = text.split("\n")
    i = 0
    n = len(lines)
    while i < n:
        raw = lines[i]
        i += 1
        line = raw.strip()
        if not line or line.startswith("\ufffd") or line.startswith("\xfe") or line.startswith("#"):
            continue
        tm = _TAG.match(line)
        if tm and tm.group(1):
            if len(stack) > 1:
                stack.pop()
            continue
        if tm:
            name = tm.group(3)
            node = {"tag": name, "attrs": {}, "children": []}
            stack[-1]["children"].append(node)
            stack.append(node)
            continue
        m = _KEY.match(line)
        if not m:
            continue
        key, val = m.group(1), m.group(2)
        while _quotes_open(val) and i < n:
            val += "\n" + lines[i]
            i += 1
        val = _strip_value(val)
        keys = key.split(",")
        vals = val.split(",") if len(keys) > 1 else [val]
        for k_i, k in enumerate(keys):
            stack[-1]["attrs"][k] = vals[k_i] if k_i < len(vals) else ""
    return root


def find_all(node, tag):
    out = []
    for c in node["children"]:
        if c["tag"] == tag:
            out.append(c)
        out.extend(find_all(c, tag))
    return out


def children(node, tag):
    return [c for c in node["children"] if c["tag"] == tag]
