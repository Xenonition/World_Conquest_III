"""Jump from a save straight to a later map, with that save's army on it, to try something in the real game.

    python tools/play_test.py --map 5 --boss lich          a window to play in, from the newest save
    python tools/play_test.py --map 5 --boss-now --check   nobody plays, no window: fails on Lua errors
    python tools/play_test.py --map 5 --check --turns 0 --runs 12    how often does making map 5 crash?
    python tools/play_test.py --boss all --boss-now --check --fight --turns 8    the AI plays both sides

Skips the gacha and the shop. Each run generates a new random map. On map 5 the right-click menu has
"TEST: kill every enemy leader", which brings the boss; --boss-now does it at the start. You play every
player's side. --check passes the players' turns until --turns are over.

Runs a temporary copy of this checkout, changed by tests/play_test.lua, in its own userdata folders under
%TEMP%/wc3_play_test: your saves, settings and the installed mod are not touched.
"""
import argparse
import concurrent.futures
import glob
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time

from hidden_window import HiddenProcess
from preview_ui import EXE, REPO, userdata

SAVES = os.path.expanduser(r"~\Documents\My Games\Wesnoth1.18\saves")
STACK_OVERFLOW = 0xC00000FD  # what a failed map generation ends in
BOSSES = ["lich", "usurper", "wyrm"]
SAVE_NAME = "wc3_play_test.gz"
STARTING = threading.Lock()


def newest_save(target):
    found = [p for n in range(1, target) for p in glob.glob(os.path.join(SAVES, "WC3-*-Map %d of 5*.gz" % n))
             if " replay " not in p]
    if not found:
        sys.exit("no save of a map before map %d in %s: give one with --save" % (target, SAVES))
    return max(found, key=os.path.getmtime)


def copy_mod(dest, a, boss):
    shutil.copytree(a.mod, dest, ignore=shutil.ignore_patterns(".git", "__pycache__"))
    shutil.copyfile(os.path.join(REPO, "tests", "play_test.lua"), os.path.join(dest, "tests", "play_test.lua"))
    flag = lambda on: "true" if on else "false"
    with open(os.path.join(dest, "lua", "campaign_main.lua"), "a", encoding="utf-8") as f:
        f.write('\nwesnoth.dofile("~add-ons/World_Conquest_III/tests/play_test.lua") '
                '{ map = %d, boss = "%s", boss_now = %s, check = %s, fight = %s, turns = %d }\n'
                % (a.map, boss, flag(a.boss_now), flag(a.check), flag(a.fight), a.turns))


def prepare(ud, mod, save, fast):
    userdata(ud, mod)
    os.makedirs(os.path.join(ud, "saves"), exist_ok=True)
    shutil.copyfile(save, os.path.join(ud, "saves", SAVE_NAME))
    if fast:
        with open(os.path.join(ud, "preferences"), "w", encoding="utf-8") as f:
            f.write('turbo=yes\nturbo_speed=16\nskip_ai_moves=yes\nidle_anim=no\n'
                    'vsync=no\nanimate_map=no\nanimate_water=no\nunit_standing_animations=no\n')


def command(ud, a):
    return [a.wesnoth, "--userdata-dir=" + ud, "--nosound", "--windowed", "-r", a.size, "--load=" + SAVE_NAME]


def read_log(ud):
    text = ""
    for path in glob.glob(os.path.join(ud, "logs", "*.log")):
        with open(path, encoding="utf-8", errors="replace") as f:
            text += f.read()
    return text


def check(ud, a, shot):
    """One hidden run. Returns (verdict, lines the test logged)."""
    with STARTING:  # two games started in the same second fight over one log file name, and one stops
        time.sleep(2)
    started, code = time.time(), None
    with HiddenProcess(command(ud, a)) as game:
        while True:
            time.sleep(1)
            text = read_log(ud)
            code = game.exit_code()
            done = "PLAYTEST done" in text
            if done or code is not None or time.time() - started > a.timeout:
                break
        if shot and code is None:
            game.screenshot(shot)
    lines = [l.split("PLAYTEST ", 1)[1] for l in text.splitlines() if "PLAYTEST " in l]
    errors = [l.split("error scripting/lua: ", 1)[1] for l in text.splitlines() if "error scripting/lua: " in l]
    if code is not None:
        what = "crashed while generating the map" if code == STACK_OVERFLOW and not lines else "closed by itself (exit %s)" % code
        reasons = [l.split("error mapgen: ", 1)[1].strip() for l in text.splitlines() if "error mapgen: " in l]
        return "fail: " + ": ".join([what] + reasons[-1:]), lines
    if errors:
        return "fail: %d Lua errors, first: %s" % (len(errors), errors[0]), lines
    if not done and a.fight and any("lands with" in l for l in lines):
        return "pass", lines + ["stopped after %d s" % a.timeout]
    return ("pass" if done else "fail: not over after %d s" % a.timeout), lines


def play(ud, a):
    for _attempt in range(5):
        code = subprocess.call(command(ud, a))
        if code & 0xFFFFFFFF != STACK_OVERFLOW:
            return code
        print("the map generator crashed the game: trying again with a new map", flush=True)
    return 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--save", metavar="GZ", help="any save of an earlier map (default: your newest one)")
    ap.add_argument("--map", type=int, choices=range(2, 6), default=5)
    ap.add_argument("--boss", choices=BOSSES + ["all"], help="default: random; all: --runs of each, with --check")
    ap.add_argument("--boss-now", action="store_true", help="map 5: the boss lands after the first turn")
    ap.add_argument("--check", action="store_true", help="hidden, nobody plays; fails on Lua errors and crashes")
    ap.add_argument("--fight", action="store_true", help="with --check: the AI plays the players")
    ap.add_argument("--turns", type=int, default=1, help="with --check: full turns to play (1); 0 only loads the map")
    ap.add_argument("--runs", type=int, default=1, help="with --check: how many times, 4 at once")
    ap.add_argument("--timeout", type=int, default=100, help="with --check: seconds per run (100)")
    ap.add_argument("--shot", metavar="PNG", help="with --check: a picture of the end of the first run")
    ap.add_argument("--mod", metavar="DIR", default=REPO, help="test this checkout instead, e.g. master, to compare")
    ap.add_argument("--size", default="1280x720", help="window size (1280x720)")
    ap.add_argument("--wesnoth", default=EXE)
    a = ap.parse_args()
    if a.boss_now and a.map != 5:
        ap.error("--boss-now needs --map 5")
    if a.boss == "all" and not a.check:
        ap.error("--boss all needs --check")
    kinds = BOSSES if a.boss == "all" else [a.boss or ""]
    save = a.save or newest_save(a.map)
    print("from " + os.path.basename(save), flush=True)

    base = os.path.join(tempfile.gettempdir(), "wc3_play_test")
    os.makedirs(base, exist_ok=True)
    root = tempfile.mkdtemp(prefix="run_", dir=base)  # its own folder: several can run at once
    links = []
    try:
        for kind in kinds:
            copy_mod(os.path.join(root, "mod" + kind), a, kind)

        def ready(i):
            ud = os.path.join(root, "ud%d" % i)
            links.append(os.path.join(ud, "data", "add-ons", "World_Conquest_III"))
            prepare(ud, os.path.join(root, "mod" + kinds[i % len(kinds)]), save, a.check)
            return ud

        if not a.check:
            sys.exit(play(ready(0), a))
        failed = 0
        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            jobs = [pool.submit(lambda i=i: check(ready(i), a, os.path.abspath(a.shot) if a.shot and i == 0 else None))
                    for i in range(a.runs * len(kinds))]
            for i, job in enumerate(jobs):
                verdict, lines = job.result()
                failed += verdict != "pass"
                print("run %d: %s" % (i + 1, verdict))
                for line in lines:
                    print("  " + line, flush=True)
        print("%d of %d passed" % (len(jobs) - failed, len(jobs)))
        sys.exit(1 if failed else 0)
    finally:
        for link in links:  # the junctions first, so deleting the folder can't follow one
            if os.path.lexists(link):
                os.rmdir(link)
        shutil.rmtree(root, ignore_errors=True)


if __name__ == "__main__":
    main()
