"""
build.py - packages the Luau source tree into TrueOrFalse.rbxlx.

Usage:
    python build.py

The generated .rbxlx can be opened directly in Roblox Studio
(File > Open from File). No Rojo installation is required.

Instance mapping:
    src/shared/**        -> ReplicatedStorage.Shared
    src/server/**        -> ServerScriptService.Server.** (matches default.project.json)
    src/client/**        -> StarterPlayer.StarterPlayerScripts.**

The lobby, arena, Trivia pad and Ranked Race maps are not built here: they are
saved in the published place and edited in Studio. A .rbxlx built from this
script only carries the scripts.
"""

from __future__ import annotations

import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "src"
OUTPUT = ROOT / "TrueOrFalse.rbxlx"

_referent_counter = 0


def next_referent() -> str:
    global _referent_counter
    _referent_counter += 1
    return f"RBX{_referent_counter}"


def quoted(text: str) -> str:
    """Escape XML text (property values)."""
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )


class Node:
    def __init__(
        self,
        class_name: str,
        name: str,
        source: str | None = None,
        properties: list[str] | None = None,
    ):
        self.class_name = class_name
        self.name = name
        self.source = source
        self.properties = properties or []
        self.children: list[Node] = []

    def child(self, name: str) -> "Node | None":
        for item in self.children:
            if item.name == name:
                return item
        return None

    def to_xml(self, indent: int = 0, parts: list[str] | None = None) -> list[str]:
        if parts is None:
            parts = []

        pad = "\t" * indent
        parts.append(f'{pad}<Item class="{self.class_name}" referent="{next_referent()}">')
        parts.append(f"{pad}\t<Properties>")
        parts.append(f'{pad}\t\t<string name="Name">{quoted(self.name)}</string>')

        for prop in self.properties:
            parts.append(f"{pad}\t\t{prop}")

        if self.class_name in ("Script", "LocalScript", "ModuleScript") and self.source is not None:
            parts.append(f'{pad}\t\t<bool name="Disabled">false</bool>')
            # CDATA cannot contain "]]>" - split it safely.
            safe = self.source.replace("]]>", "]]]]><![CDATA[>")
            parts.append(f'{pad}\t\t<ProtectedString name="Source"><![CDATA[{safe}]]></ProtectedString>')

        if self.class_name == "Workspace":
            parts.append(f'{pad}\t\t<bool name="StreamingEnabled">false</bool>')

        if self.class_name == "Players":
            parts.append(f'{pad}\t\t<bool name="CharacterAutoLoads">true</bool>')

        parts.append(f"{pad}\t</Properties>")

        for item in self.children:
            item.to_xml(indent + 1, parts)

        parts.append(f"{pad}</Item>")
        return parts


def make_script(path: Path) -> Node:
    name = path.name
    class_name = "ModuleScript"

    if name.endswith(".server.lua"):
        class_name = "Script"
        name = name[: -len(".server.lua")]
    elif name.endswith(".client.lua"):
        class_name = "LocalScript"
        name = name[: -len(".client.lua")]
    else:
        name = name[: -len(".lua")]

    source = path.read_text(encoding="utf-8")
    return Node(class_name, name, source)


def folder(name: str) -> Node:
    return Node("Folder", name)


def add_tree(root: Node, directory: Path) -> None:
    """Adds the .lua files under `directory` to `root`, recreating subfolders."""
    entries = sorted(directory.iterdir(), key=lambda p: (p.is_file(), p.name.lower()))

    for entry in entries:
        if entry.is_dir():
            sub = root.child(entry.name)
            if sub is None:
                sub = folder(entry.name)
                root.children.append(sub)
            add_tree(sub, entry)
        elif entry.suffix == ".lua":
            root.children.append(make_script(entry))


def build() -> None:
    global _referent_counter
    _referent_counter = 0

    if not SRC.is_dir():
        sys.exit(f"Source directory not found: {SRC}")

    workspace = Node("Workspace", "Workspace")
    workspace.children.append(Node("Terrain", "Terrain"))

    replicated = Node("ReplicatedStorage", "ReplicatedStorage")
    shared = folder("Shared")
    add_tree(shared, SRC / "shared")
    replicated.children.append(shared)

    server_scripts = Node("ServerScriptService", "ServerScriptService")
    server_root = folder("Server")
    add_tree(server_root, SRC / "server")
    server_scripts.children.append(server_root)

    starter_player = Node("StarterPlayer", "StarterPlayer")
    starter_player_scripts = Node("StarterPlayerScripts", "StarterPlayerScripts")
    add_tree(starter_player_scripts, SRC / "client")
    starter_player.children.append(starter_player_scripts)

    services = [
        workspace,
        Node("Lighting", "Lighting"),
        replicated,
        server_scripts,
        Node("StarterGui", "StarterGui"),
        starter_player,
        Node("Players", "Players"),
        Node("SoundService", "SoundService"),
    ]

    header = [
        '<?xml version="1.0" encoding="utf-8"?>',
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
        "\t<External>null</External>",
        "\t<External>nil</External>",
    ]

    parts: list[str] = []
    for service in services:
        service.to_xml(1, parts)

    xml = "\n".join(header + parts + ["</roblox>", ""])
    OUTPUT.write_text(xml, encoding="utf-8")

    # Validate the generated document before declaring success.
    ET.parse(OUTPUT)

    script_count = sum(1 for p in SRC.rglob("*.lua"))
    print(f"Built {OUTPUT.name}: {script_count} scripts, {len(xml) / 1024:.1f} KiB")
    print("Open it in Roblox Studio with: File > Open from File")


if __name__ == "__main__":
    build()
