"""Open one WC3 dialog straight away in a real Wesnoth window, without starting a campaign.

    python tools/preview_ui.py merc                 # stays open until you close the dialog
    python tools/preview_ui.py merc --shot out.png  # saves a picture of the window, then closes it

Names are the entries of tests/preview.lua. It works like the unit tests: `wesnoth -u <scenario>`
jumps into a [test] scenario whose start event opens the dialog, and `--showgui` makes the window
visible. The game runs with its own userdata folder (%TEMP%/wc3_preview), whose add-on is a
junction to this checkout, so it shows this worktree's code and never touches your saves or settings.
Windows only.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
import time

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
EXE = r"D:\SteamLibrary\steamapps\common\wesnoth\wesnoth.exe"

# PrintWindow draws the window even when others cover it
SHOT = r'''
Add-Type -AssemblyName System.Drawing
Add-Type @"
using System; using System.Runtime.InteropServices;
public class W {
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr d, uint f);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  public struct R { public int Left, Top, Right, Bottom; }
}
"@
[void][W]::SetProcessDPIAware()
$h = (Get-Process -Id $env:WC3_PID).MainWindowHandle
if ($h -eq 0) { Write-Error "no window"; exit 1 }
$r = New-Object W+R; [void][W]::GetWindowRect($h, [ref]$r)
$b = New-Object Drawing.Bitmap ($r.Right - $r.Left), ($r.Bottom - $r.Top)
$g = [Drawing.Graphics]::FromImage($b); $d = $g.GetHdc()
[void][W]::PrintWindow($h, $d, 2); $g.ReleaseHdc($d); $b.Save($env:WC3_OUT)
'''


def userdata():
    ud = os.path.join(tempfile.gettempdir(), "wc3_preview")
    addons = os.path.join(ud, "data", "add-ons")
    os.makedirs(addons, exist_ok=True)
    link = os.path.join(addons, "World_Conquest_III")
    if os.path.lexists(link):
        os.rmdir(link)  # removes the junction only; fails on a real folder with files in it
    subprocess.run(["cmd", "/c", "mklink", "/J", link, REPO], check=True, stdout=subprocess.DEVNULL)
    return ud


def main():
    with open(os.path.join(REPO, "tests", "preview.cfg"), encoding="utf-8") as f:
        names = re.findall(r"^\{WC3_PREVIEW (\w+)\}", f.read(), re.M)
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", choices=names)
    ap.add_argument("--shot", metavar="PNG", help="save a picture of the window and close it")
    ap.add_argument("--wait", type=int, default=20, help="seconds to let the game load before the picture (20)")
    ap.add_argument("--size", default="1280x720", help="window size (1280x720)")
    ap.add_argument("--wesnoth", default=EXE)
    a = ap.parse_args()
    game = subprocess.Popen([a.wesnoth, "--userdata-dir=" + userdata(), "--nosound", "--windowed", "-r", a.size,
                             "--showgui", "--noreplaycheck", "-u", "wc3_preview_" + a.name])
    if not a.shot:
        sys.exit(game.wait())
    try:
        time.sleep(a.wait)
        if game.poll() is not None:
            sys.exit("the game closed by itself (exit %s): the dialog probably errored" % game.returncode)
        out = os.path.abspath(a.shot)
        subprocess.run(["powershell", "-NoProfile", "-Command", SHOT], check=True,
                       env=dict(os.environ, WC3_PID=str(game.pid), WC3_OUT=out))
        print("saved " + out)
    finally:
        if game.poll() is None:
            game.kill()


if __name__ == "__main__":
    main()
