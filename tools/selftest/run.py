"""Plays the game in a separate Roblox Studio window and reports what really happened.

    python tools/selftest/run.py              everything but saving (about seven minutes)
    python tools/selftest/run.py town         menus and the town only
    python tools/selftest/run.py animations   menus and the animation measurements only
    python tools/selftest/run.py arts         the weapon arts and keepsakes (about four minutes)
    python tools/selftest/run.py boss         boss rounds (about four minutes)
    python tools/selftest/run.py saves        saving and continuing, across two Studio sessions

What it does, start to finish:
  1. Builds a test copy of the game from src/ in your temp folder.
  2. Drops a temporary plugin into Studio's Plugins folder. It only acts on that test copy.
  3. Opens the test copy in a NEW Studio window and starts a play test by itself.
  4. In the play test, test_client.luau works the menus, performs every action on your
     avatar and measures each joint, casts every spell at the dummies, then photographs,
     walks and plays the town: starting with no skills, chests, rounds, the shop, equipping
     items and the skills they give, level ups, enemy scaling, dying and restarting.
  5. Closes that one Studio window and removes the plugin. Other Studio windows are untouched.

Output: the measurements in the terminal, and contact sheets of screenshots. sheets.py
finds the game view inside the Studio window, whichever panels are open.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

here = Path(__file__).resolve().parent
project = here.parent.parent
suite = sys.argv[1] if len(sys.argv) > 1 else "all"
# Each suite is one Studio session, except saves: two, one after the other.
PARTS = {"all": ["all"], "town": ["town"], "animations": ["animations"], "arts": ["arts"], "boss": ["boss"],
         "saves": ["saves1", "saves2"]}
if suite not in PARTS:
    sys.exit("Usage: python tools/selftest/run.py [all|town|animations|arts|boss|saves]")

work = Path(tempfile.gettempdir()) / "emberfall-selftest"
work.mkdir(exist_ok=True)
place, shots = work / "selftest.rbxlx", work / "shots"


def run(script, *arguments, required=True):
    subprocess.run([sys.executable, str(here / script), *map(str, arguments)], check=required)


for part in PARTS[suite]:
    if len(PARTS[suite]) > 1:
        print(f"=== {part}")
        shots = work / f"shots_{part}"
    run("make_place.py", place, here / "test_server.luau", here / "test_client.luau", project, part)
    run("run_selftest.py", place, here / "plugin.luau", 660, shots)
    run("sheets.py", shots, work, part if len(PARTS[suite]) > 1 else "", required=False)
