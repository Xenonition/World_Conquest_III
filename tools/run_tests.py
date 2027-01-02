"""Run WC3's unit tests (tests/*.cfg) in Wesnoth's headless test mode.

    python tools/run_tests.py [--userdata-dir DIR] [--wesnoth EXE] [test_id ...]

Each test is a [test] scenario run with `wesnoth -u <id>`; the exit code is 0 on pass.
The userdata dir must have this checkout in data/add-ons/World_Conquest_III (the normal one links
master; for a worktree, use a scratch userdata dir whose add-ons/World_Conquest_III is a junction to
it). A test's own log is read back from userdata/persist/wc3_test.cfg (a global variable the test
sets), since the engine's log file is not always written on Windows.
"""
import argparse
import os
import re
import subprocess
import sys

TESTS = ["wc3_objectives", "wc3_run_start", "wc3_items_slice", "wc3_gui_smoke", "wc3_ui_unit_items", "wc3_ui_shop", "wc3_ui_gacha", "wc3_ui_unit_finder", "wc3_ui_blacksmith", "wc3_ui_merc", "wc3_ui_army", "wc3_ui_invest", "wc3_ui_item_popup", "wc3_ui_respec", "wc3_ui_catalogue", "wc3_ui_debug", "wc3_items_catalog", "wc3_item_drops", "wc3_artifact_items", "wc3_wildcard", "wc3_knockback", "wc3_boss_landing", "wc3_free_units", "wc3_fords", "wc3_naval_upgrades", "wc3_cannon_turn"]
# real AI turns: only after changing how the AI behaves, or what it reads (values, sides)
AI_TESTS = ["wc3_ai_guard", "wc3_leader_keep", "wc3_boss_ai", "wc3_target_value"]
DEFAULT_EXE = r"D:\SteamLibrary\steamapps\common\wesnoth\wesnoth.exe"
DEFAULT_UD = os.path.expanduser(r"~\Documents\My Games\Wesnoth1.18")
# unit_test_result in the engine's src/game_launcher.hpp (1.18)
RESULTS = {0: "pass", 1: "fail", 3: "fail: loading the replay", 4: "fail: playing the replay",
           6: "fail: WML error", 7: "fail: defeat", 8: "fail: ended in victory"}


def test_log(userdata, test):
    path = os.path.join(userdata, "persist", "wc3_test.cfg")
    if not os.path.exists(path):
        return None
    text = open(path, encoding="utf-8", errors="replace").read()
    m = re.search(r'%s="((?:[^"]|"")*)"' % re.escape(test), text)
    return m.group(1).replace('""', '"') if m else None


def main():
    sys.stdout.reconfigure(encoding="utf-8")  # logs hold arrows and dashes the Windows console code page lacks
    ap = argparse.ArgumentParser()
    ap.add_argument("--userdata-dir", default=DEFAULT_UD)
    ap.add_argument("--wesnoth", default=DEFAULT_EXE)
    ap.add_argument("--timeout", type=int, default=300)
    ap.add_argument("--ai", action="store_true", help="also the tests that play AI turns")
    ap.add_argument("tests", nargs="*")
    a = ap.parse_args()
    a.tests = a.tests or TESTS + (AI_TESTS if a.ai else [])
    failed = 0
    persist = os.path.join(a.userdata_dir, "persist", "wc3_test.cfg")
    for t in a.tests:
        if os.path.exists(persist):
            os.remove(persist)
        try:
            r = subprocess.run([a.wesnoth, "--userdata-dir=" + a.userdata_dir, "--nosound",
                                "-u", t], timeout=a.timeout)
            code = r.returncode
        except subprocess.TimeoutExpired:
            code = None
        verdict = "fail: timed out" if code is None else RESULTS.get(code, "fail: exit %s" % code)
        log = test_log(a.userdata_dir, t)
        # An error escaping a GUI2 callback ends the game with exit code 0, so a pass only counts
        # when the test also logged that it got to the end.
        if verdict == "pass" and not (log and "all checks passed" in log):
            verdict = "fail: ended early (no 'all checks passed' in the log)"
        print("%s: %s" % (t, verdict))
        if log:
            print("  " + log.replace("\n", "\n  "))
        if verdict != "pass":
            failed += 1
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
