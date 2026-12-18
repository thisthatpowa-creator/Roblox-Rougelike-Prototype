"""Installs (or removes) the Emberfall Saves plugin in Roblox Studio.

    python tools/studio_saves/install.py            install it, or update it
    python tools/studio_saves/install.py remove     remove it

With it installed, play tests of Emberfall.rbxlx keep your saved run and your run list on
this computer, so they are still there next time. Without it, they last only until the
play test stops (unless the place is published: see the README). Studio picks the plugin
up the next time it starts; a Studio window that is already open needs closing and
reopening. Removing the plugin keeps the saved data in Studio's settings, so installing
it again brings the saves back.
"""
import os
import sys
from pathlib import Path
from xml.sax.saxutils import escape

here = Path(__file__).resolve().parent
plugins = Path(os.environ["LOCALAPPDATA"]) / "Roblox" / "Plugins"
target = plugins / "EmberfallSaves.rbxmx"

if len(sys.argv) > 1 and sys.argv[1] == "remove":
    if target.exists():
        target.unlink()
        print(f"Removed {target}")
    else:
        print("The Emberfall Saves plugin was not installed.")
    sys.exit(0)

source = (here / "EmberfallSaves.luau").read_text(encoding="utf-8")
plugins.mkdir(parents=True, exist_ok=True)
target.write_text(
    '<roblox version="4"><Item class="Script" referent="RBX0"><Properties>'
    '<string name="Name">EmberfallSaves</string>'
    f'<ProtectedString name="Source">{escape(source)}</ProtectedString>'
    "</Properties></Item></roblox>",
    encoding="utf-8",
)
print(f"Installed {target}")
print("Close and reopen Studio windows that are already open, so they load it.")
