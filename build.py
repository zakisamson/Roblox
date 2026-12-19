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
    src/maps/*.rbxmx     -> Workspace.RankedRaceMaps.** (also embedded in .rbxlx)
    src/maps/TriviaPad.rbxmx -> Workspace.TriviaPad (lobby Trivia pad)
"""

from __future__ import annotations

import math
import os
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent
SRC = ROOT / "src"
MAPS_DIR = SRC / "maps"
OUTPUT = ROOT / "TrueOrFalse.rbxlx"

# ---------------------------------------------------------------------------
# Ranked Race maps
#
# The two race maps are real Instances (Parts inside Models) so they are
# editable in Studio's Explorer/viewport. build.py writes them both into the
# .rbxlx Workspace and as .rbxmx assets used by the Rojo project.
# ---------------------------------------------------------------------------

MATERIAL_TOKEN = {
    "Plastic": 256,
    "SmoothPlastic": 272,
    "Neon": 288,
    "Metal": 1088,
    "Concrete": 816,
    "Slate": 800,
    "Granite": 832,
    "Glass": 1568,
}

SHAPE_TOKEN = {"Ball": 0, "Block": 1, "Cylinder": 2, "Wedge": 3}


def color_uint(color: tuple[int, int, int]) -> int:
    r, g, b = color
    return 0xFF000000 | (b << 16) | (g << 8) | r


def yaw_matrix(radians: float) -> tuple[float, ...]:
    c, s = math.cos(radians), math.sin(radians)
    return (c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c)


def rotate_z_90() -> tuple[float, ...]:
    return (0.0, -1.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0)


IDENTITY = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)


def num(value: float) -> str:
    text = f"{value:.6f}".rstrip("0").rstrip(".")
    return text if text and text != "-0" else "0"


def part_properties(
    size: tuple[float, float, float],
    position: tuple[float, float, float],
    color: tuple[int, int, int],
    rotation: tuple[float, ...] = IDENTITY,
    material: str = "SmoothPlastic",
    can_collide: bool = True,
    transparency: float = 0.0,
    shape: str = "Block",
) -> list[str]:
    r = rotation
    return [
        f'<Vector3 name="Size"><X>{num(size[0])}</X><Y>{num(size[1])}</Y><Z>{num(size[2])}</Z></Vector3>',
        "<CoordinateFrame name=\"CFrame\">"
        f"<X>{num(position[0])}</X><Y>{num(position[1])}</Y><Z>{num(position[2])}</Z>"
        f"<R00>{num(r[0])}</R00><R01>{num(r[1])}</R01><R02>{num(r[2])}</R02>"
        f"<R10>{num(r[3])}</R10><R11>{num(r[4])}</R11><R12>{num(r[5])}</R12>"
        f"<R20>{num(r[6])}</R20><R21>{num(r[7])}</R21><R22>{num(r[8])}</R22>"
        "</CoordinateFrame>",
        f'<Color3uint8 name="Color3uint8">{color_uint(color)}</Color3uint8>',
        f'<token name="Material">{MATERIAL_TOKEN.get(material, 272)}</token>',
        f'<token name="shape">{SHAPE_TOKEN.get(shape, 1)}</token>',
        f'<bool name="Anchored">true</bool>',
        f'<bool name="CanCollide">{"true" if can_collide else "false"}</bool>',
        f'<float name="Transparency">{num(transparency)}</float>',
        '<token name="TopSurface">0</token>',
        '<token name="BottomSurface">0</token>',
    ]


def map_part(
    name: str,
    size: tuple[float, float, float],
    position: tuple[float, float, float],
    color: tuple[int, int, int],
    **kwargs,
) -> "Node":
    return Node("Part", name, properties=part_properties(size, position, color, **kwargs))


def progress_node(
    name: str,
    progress_id: int,
    size: tuple[float, float, float],
    position: tuple[float, float, float],
    color: tuple[int, int, int],
    rotation: tuple[float, ...] = IDENTITY,
) -> "Node":
    part = map_part(name, size, position, color, rotation=rotation)
    part.children.append(
        Node("IntValue", "ProgressId", properties=[f'<int name="Value">{progress_id}</int>'])
    )
    return part


def model(name: str) -> "Node":
    return Node("Model", name)


def build_straight_track() -> "Node":
    """Linear 0..25 track along +Z, centered on X = 130."""
    root = model("StraightTrack")
    nodes = folder("Nodes")
    decor = folder("Decor")
    root.children.extend([nodes, decor])

    start_z = -125.0
    spacing = 15.0
    origin_x = 130.0
    intact = (118, 196, 132)
    start_color = (94, 172, 240)
    finish_color = (235, 204, 92)

    for position in range(26):
        if position == 0:
            name = "Start"
            size = (18.0, 1.0, 18.0)
            color = start_color
        elif position == 25:
            name = "Finish"
            size = (18.0, 1.0, 18.0)
            color = finish_color
        else:
            name = f"Progress_{position:02d}"
            size = (14.0, 1.0, 14.0)
            color = intact
        z = start_z + position * spacing
        nodes.children.append(
            progress_node(name, position, size, (origin_x, 1.0, z), color)
        )

    # Finish gate: two neon pillars + beam, non-collidable so it never blocks.
    finish_z = start_z + 25 * spacing
    for side in (-1, 1):
        decor.children.append(
            map_part(
                "FinishPillar",
                (1.0, 16.0, 1.0),
                (origin_x + side * 9.5, 9.0, finish_z),
                finish_color,
                material="Neon",
                can_collide=False,
            )
        )
    decor.children.append(
        map_part(
            "FinishBeam",
            (19.0, 1.4, 1.0),
            (origin_x, 17.0, finish_z),
            finish_color,
            material="Neon",
            can_collide=False,
        )
    )

    # Start line marker.
    decor.children.append(
        map_part(
            "StartMarker",
            (18.0, 0.3, 1.0),
            (origin_x, 1.65, start_z + 6.0),
            start_color,
            material="Neon",
            can_collide=False,
        )
    )
    return root


def build_spiraling_tower() -> "Node":
    """Ascending spiral of 0..25 nodes around a central non-collidable core."""
    root = model("SpiralingTower")
    nodes = folder("Nodes")
    decor = folder("Decor")
    root.children.extend([nodes, decor])

    center_x, center_z = -120.0, 120.0
    radius = 36.0
    vertical_step = 4.0
    angular_step = math.radians(30.0)
    base_y = 2.0
    intact = (104, 210, 226)
    start_color = (118, 228, 160)
    finish_color = (198, 152, 255)

    for position in range(26):
        angle = position * angular_step
        x = center_x + math.cos(angle) * radius
        z = center_z + math.sin(angle) * radius
        y = base_y + position * vertical_step
        if position == 0:
            name = "Start"
            size = (18.0, 1.0, 18.0)
            color = start_color
        elif position == 25:
            name = "Finish"
            size = (22.0, 2.0, 22.0)
            color = finish_color
        else:
            name = f"Progress_{position:02d}"
            size = (14.0, 1.0, 14.0)
            color = intact
        nodes.children.append(
            progress_node(
                name,
                position,
                size,
                (x, y, z),
                color,
                rotation=yaw_matrix(angle),
            )
        )

    # Central visual core. Radius 6 stays well inside the radius-36 spiral and
    # is non-collidable so it can never be used as a shortcut or trap.
    total_height = base_y + 25 * vertical_step + 8.0
    decor.children.append(
        map_part(
            "CentralCore",
            (total_height, 12.0, 12.0),
            (center_x, total_height / 2.0, center_z),
            (62, 66, 82),
            rotation=rotate_z_90(),
            material="Concrete",
            can_collide=False,
            shape="Cylinder",
        )
    )

    # Finish crown at node 25.
    finish_angle = 25 * angular_step
    finish_x = center_x + math.cos(finish_angle) * radius
    finish_z = center_z + math.sin(finish_angle) * radius
    finish_y = base_y + 25 * vertical_step
    for index in range(4):
        angle = finish_angle + index * (math.pi / 2)
        px = finish_x + math.cos(angle) * 11.0
        pz = finish_z + math.sin(angle) * 11.0
        decor.children.append(
            map_part(
                "FinishPost",
                (0.8, 12.0, 0.8),
                (px, finish_y + 7.0, pz),
                finish_color,
                material="Neon",
                can_collide=False,
            )
        )
    decor.children.append(
        map_part(
            "FinishCrown",
            (21.0, 1.0, 21.0),
            (finish_x, finish_y + 13.0, finish_z),
            finish_color,
            material="Neon",
            can_collide=False,
        )
    )
    return root


def build_map_container() -> "Node":
    container = folder("RankedRaceMaps")
    container.children.append(build_straight_track())
    container.children.append(build_spiraling_tower())
    return container


# ---------------------------------------------------------------------------
# Trivia pad
#
# The lobby's Trivia pad is a real Model in Workspace (like the race maps) so
# it shows up in Studio's editor. MapBuilder only looks it up at runtime; the
# client and TriviaService find the zone by its "TriviaZone" tag.
# ---------------------------------------------------------------------------

TRIVIA_PAD_POSITION = (-30.0, 0.0, 322.0)
TRIVIA_PAD_SIZE = (14.0, 0.8, 14.0)
TRIVIA_ACCENT = (150, 110, 230)

GOTHAM = "rbxasset://fonts/families/GothamSSm.json"


def color3(color: tuple[int, int, int], name: str) -> str:
    r, g, b = (num(c / 255) for c in color)
    return f'<Color3 name="{name}"><R>{r}</R><G>{g}</G><B>{b}</B></Color3>'


def udim2(name: str, xs: float, xo: int, ys: float, yo: int) -> str:
    return f'<UDim2 name="{name}"><XS>{num(xs)}</XS><XO>{xo}</XO><YS>{num(ys)}</YS><YO>{yo}</YO></UDim2>'


def tags(*names: str) -> str:
    import base64

    encoded = base64.b64encode("\0".join(names).encode("utf-8")).decode("ascii")
    return f'<BinaryString name="Tags">{encoded}</BinaryString>'


def text_label(name: str, text: str, weight: int, size: float, color: tuple[int, int, int],
               box: tuple[int, int, int, int]) -> "Node":
    x, y, w, h = box  # offsets; width is "1 + w" so labels stretch with the card
    return Node("TextLabel", name, properties=[
        udim2("Size", 1, w, 0, h),
        udim2("Position", 0, x, 0, y),
        '<float name="BackgroundTransparency">1</float>',
        f'<Font name="FontFace"><Family><url>{GOTHAM}</url></Family>'
        f'<Weight>{weight}</Weight><Style>Normal</Style></Font>',
        f'<string name="Text">{quoted(text)}</string>',
        color3(color, "TextColor3"),
        f'<float name="TextSize">{num(size)}</float>',
        '<bool name="TextScaled">true</bool>',
    ])


def build_trivia_pad() -> "Node":
    px, py, pz = TRIVIA_PAD_POSITION
    sx, sy, sz = TRIVIA_PAD_SIZE
    root = model("TriviaPad")

    pad = map_part("Pad_Trivia", TRIVIA_PAD_SIZE, (px, py + sy / 2, pz), TRIVIA_ACCENT,
                   material="Neon", transparency=0.15)
    pad.children.append(Node("PointLight", "Glow", properties=[
        '<float name="Brightness">1.4</float>',
        '<float name="Range">22</float>',
        color3(TRIVIA_ACCENT, "Color"),
    ]))
    root.children.append(pad)

    zone = map_part("Zone_Trivia", (sx, 14.0, sz), (px, py + 7 + sy / 2, pz), (163, 162, 165),
                    can_collide=False, transparency=1.0)
    zone.properties += [
        '<bool name="CanTouch">false</bool>',
        '<bool name="CanQuery">false</bool>',
        tags("TriviaZone"),
    ]
    root.children.append(zone)

    board = map_part("Sign_Trivia", (12.0, 6.0, 0.6), (px, py + sy / 2 + 8.4, pz - 0.2), (24, 27, 34),
                     can_collide=False, transparency=1.0)
    board.properties += [
        '<bool name="CanTouch">false</bool>',
        '<bool name="CanQuery">false</bool>',
    ]
    billboard = Node("BillboardGui", "Info", properties=[
        udim2("Size", 0, 260, 0, 84),
        '<Vector3 name="StudsOffsetWorldSpace"><X>0</X><Y>2</Y><Z>0</Z></Vector3>',
        '<float name="MaxDistance">140</float>',
    ])
    card = Node("Frame", "Card", properties=[
        udim2("Size", 1, 0, 1, 0),
        color3((18, 20, 27), "BackgroundColor3"),
        '<float name="BackgroundTransparency">0.15</float>',
        '<int name="BorderSizePixel">0</int>',
    ])
    card.children += [
        Node("UICorner", "UICorner", properties=['<UDim name="CornerRadius"><S>0</S><O>10</O></UDim>']),
        Node("UIStroke", "UIStroke", properties=[color3(TRIVIA_ACCENT, "Color"), '<float name="Thickness">1.5</float>']),
        text_label("Title", "TRIVIA", 900, 21, TRIVIA_ACCENT, (8, 10, -16, 28)),
        text_label("Tagline", "Learn 10 facts, earn coins", 400, 12, (190, 196, 208), (8, 40, -16, 16)),
        text_label("Hint", "STEP ON TO PLAY \u00b7 SOLO", 700, 12, (255, 255, 255), (8, 60, -16, 16)),
    ]
    billboard.children.append(card)
    board.children.append(billboard)
    root.children.append(board)
    return root


def write_map_assets() -> None:
    MAPS_DIR.mkdir(parents=True, exist_ok=True)
    for builder in (build_straight_track, build_spiraling_tower, build_trivia_pad):
        root = builder()
        parts: list[str] = []
        root.to_xml(1, parts)
        header = [
            '<?xml version="1.0" encoding="utf-8"?>',
            '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
            'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
            'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
            "\t<External>null</External>",
            "\t<External>nil</External>",
        ]
        xml = "\n".join(header + parts + ["</roblox>", ""])
        path = MAPS_DIR / f"{root.name}.rbxmx"
        path.write_text(xml, encoding="utf-8")
        ET.parse(path)
        print(f"Wrote {path.relative_to(ROOT)}")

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
    workspace.children.append(build_map_container())
    workspace.children.append(build_trivia_pad())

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

    write_map_assets()

    # Validate the generated document before declaring success.
    ET.parse(OUTPUT)

    script_count = sum(1 for p in SRC.rglob("*.lua"))
    print(f"Built {OUTPUT.name}: {script_count} scripts, {len(xml) / 1024:.1f} KiB")
    print("Open it in Roblox Studio with: File > Open from File")


if __name__ == "__main__":
    build()
