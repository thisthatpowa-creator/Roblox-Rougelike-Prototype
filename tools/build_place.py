"""Packages src/ into Emberfall.rbxlx, a place file Roblox Studio can open directly.

Run from anywhere:  python tools/build_place.py
The folder layout matches default.project.json, so Rojo users can skip this script.
"""

from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
OUTPUT = ROOT / "Emberfall.rbxlx"

_next_referent = 0


def referent():
    global _next_referent
    _next_referent += 1
    return f"RBX{_next_referent:08X}"


def item(class_name, name, children="", source=None, extra_properties=""):
    source_xml = ""
    if source is not None:
        source_xml = f'<ProtectedString name="Source">{escape(source)}</ProtectedString>'
    return (
        f'<Item class="{class_name}" referent="{referent()}"><Properties>'
        f'<string name="Name">{escape(name)}</string>{source_xml}{extra_properties}'
        f"</Properties>{children}</Item>\n"
    )


def read(path):
    return path.read_text(encoding="utf-8")


def modules_in(folder):
    """ModuleScripts for every plain .luau file in a folder, skipping init scripts."""
    parts = []
    for path in sorted(folder.glob("*.luau")):
        if not path.name.startswith("init."):
            parts.append(item("ModuleScript", path.stem, source=read(path)))
    return "".join(parts)


def main():
    shared = item("Folder", "Shared", children=modules_in(SRC / "shared"))
    server = item(
        "Script",
        "Server",
        children=modules_in(SRC / "server"),
        source=read(SRC / "server" / "init.server.luau"),
    )
    client = item(
        "LocalScript",
        "Client",
        children=modules_in(SRC / "client"),
        source=read(SRC / "client" / "init.client.luau"),
    )
    health = item("Script", "Health", source=read(SRC / "character" / "Health.server.luau"))

    player_scripts = item("StarterPlayerScripts", "StarterPlayerScripts", children=client)
    character_scripts = item("StarterCharacterScripts", "StarterCharacterScripts", children=health)

    services = [
        item("Workspace", "Workspace", extra_properties='<bool name="StreamingEnabled">false</bool>'),
        # Characters are spawned by the game when a map is chosen on the main menu.
        item("Players", "Players", extra_properties='<bool name="CharacterAutoLoads">false</bool>'),
        item("ReplicatedStorage", "ReplicatedStorage", children=shared),
        item("ServerScriptService", "ServerScriptService", children=server),
        item("StarterPlayer", "StarterPlayer", children=player_scripts + character_scripts),
    ]

    OUTPUT.write_text(
        '<roblox version="4">\n' + "".join(services) + "</roblox>\n",
        encoding="utf-8",
    )
    print(f"Wrote {OUTPUT} ({OUTPUT.stat().st_size:,} bytes, {_next_referent} instances)")


if __name__ == "__main__":
    main()
