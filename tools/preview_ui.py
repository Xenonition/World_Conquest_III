"""Look at one dialog, or at a save, in the real game.

    python tools/preview_ui.py shop                         open a window; close the dialog to quit
    python tools/preview_ui.py shop --shot shop.png         save a picture; no window appears
    python tools/preview_ui.py --save "C:/.../x.gz" --shot map.png    the same for a saved game

Names come from tests/preview.cfg, what they show from tests/preview.lua. Runs this checkout's
code in its own userdata folder (%TEMP%/wc3_preview), so your saves and settings are not touched;
a save is copied there first.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EXE = r"D:\SteamLibrary\steamapps\common\wesnoth\wesnoth.exe"


def userdata(ud, repo=REPO):
    addons = os.path.join(ud, "data", "add-ons")
    os.makedirs(addons, exist_ok=True)
    link = os.path.join(addons, "World_Conquest_III")
    if os.path.lexists(link):
        os.rmdir(link)  # removes the junction only; fails on a real folder with files in it
    subprocess.run(["cmd", "/c", "mklink", "/J", link, repo], check=True, stdout=subprocess.DEVNULL)
    return ud


def main():
    with open(os.path.join(REPO, "tests", "preview.cfg"), encoding="utf-8") as f:
        names = re.findall(r"^\{WC3_PREVIEW (\w+)\}", f.read(), re.M)
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", nargs="?", choices=names)
    ap.add_argument("--save", metavar="GZ", help="open this saved game instead of a dialog")
    ap.add_argument("--shot", metavar="PNG", help="save a picture and quit, without showing a window")
    ap.add_argument("--wait", type=int, default=20, help="seconds to let the game load before the picture (20)")
    ap.add_argument("--size", default="1280x720", help="window size (1280x720)")
    ap.add_argument("--userdata", default=os.path.join(tempfile.gettempdir(), "wc3_preview"),
                    help="userdata folder; give each its own to run several at once")
    ap.add_argument("--wesnoth", default=EXE)
    a = ap.parse_args()
    if bool(a.name) == bool(a.save):
        ap.error("give a dialog name or --save")
    ud = userdata(os.path.abspath(a.userdata))
    cmd = [a.wesnoth, "--userdata-dir=" + ud, "--nosound", "--windowed", "-r", a.size]
    copy = None
    if a.save:
        os.makedirs(os.path.join(ud, "saves"), exist_ok=True)
        copy = os.path.join(ud, "saves", "wc3_preview.gz")
        shutil.copyfile(a.save, copy)
        cmd.append("--load=wc3_preview.gz")
    else:
        cmd += ["--showgui", "--noreplaycheck", "-u", "wc3_preview_" + a.name]
    try:
        if not a.shot:
            sys.exit(subprocess.call(cmd))
        from hidden_window import HiddenProcess
        with HiddenProcess(cmd) as game:
            time.sleep(a.wait)
            if game.exit_code() is not None:
                sys.exit("the game closed by itself (exit %s): see %s" % (game.exit_code(), os.path.join(ud, "logs")))
            out = os.path.abspath(a.shot)
            game.screenshot(out)
            print("saved " + out)
    finally:
        if copy:
            os.remove(copy)


if __name__ == "__main__":
    main()
