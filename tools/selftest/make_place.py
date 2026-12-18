"""Builds a self-test place: optionally the full game from <project>/src, plus a test
server Script, a test LocalScript and the marker the temporary plugin looks for.
Usage: python make_place.py <out.rbxlx> <server.luau> <client.luau> [<project root>] [<suite>]
The suite name (all, town or animations) is stored where the test client can read it.
"""
import sys
from pathlib import Path
from xml.sax.saxutils import escape

out, server_path, client_path = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
project = Path(sys.argv[4]) if len(sys.argv) > 4 else None
suite = sys.argv[5] if len(sys.argv) > 5 else "all"

_ref = 0


def item(class_name, name, children="", source=None, extra=""):
    global _ref
    _ref += 1
    source_xml = ""
    if source is not None:
        source_xml = f'<ProtectedString name="Source">{escape(source)}</ProtectedString>'
    return (f'<Item class="{class_name}" referent="RBX{_ref:08X}"><Properties>'
            f'<string name="Name">{escape(name)}</string>{source_xml}{extra}</Properties>{children}</Item>\n')


def read(path):
    return Path(path).read_text(encoding="utf-8")


def modules_in(folder):
    return "".join(item("ModuleScript", p.stem, source=read(p))
                   for p in sorted(folder.glob("*.luau")) if not p.name.startswith("init."))


shared = server = client = health = ""
if project:
    src = project / "src"
    shared = item("Folder", "Shared", children=modules_in(src / "shared"))
    server = item("Script", "Server", children=modules_in(src / "server"), source=read(src / "server" / "init.server.luau"))
    client = item("LocalScript", "Client", children=modules_in(src / "client"), source=read(src / "client" / "init.client.luau"))
    health = item("Script", "Health", source=read(src / "character" / "Health.server.luau"))

services = [
    item("Workspace", "Workspace", extra='<bool name="StreamingEnabled">false</bool>'),
    item("Players", "Players", extra='<bool name="CharacterAutoLoads">false</bool>'),
    item("ReplicatedStorage", "ReplicatedStorage", children=shared + item(
        "StringValue", "SelfTestSuite", extra=f'<string name="Value">{escape(suite)}</string>')),
    item("ServerScriptService", "ServerScriptService",
         children=server + item("Script", "SelfTestServer", source=read(server_path))),
    item("ServerStorage", "ServerStorage", children=item("Folder", "EmberfallSelfTest")),
    item("StarterPlayer", "StarterPlayer", children=(
        item("StarterPlayerScripts", "StarterPlayerScripts",
             children=client + item("LocalScript", "SelfTestClient", source=read(client_path)))
        + item("StarterCharacterScripts", "StarterCharacterScripts", children=health))),
]
out.write_text('<roblox version="4">\n' + "".join(services) + "</roblox>\n", encoding="utf-8")
print(f"Wrote {out} ({out.stat().st_size:,} bytes)")
