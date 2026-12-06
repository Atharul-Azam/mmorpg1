#!/usr/bin/env python3
"""Static checks that need no Godot. Run: python3 tools/validate_project.py [preview.png]

With a path argument it also composites an approximate picture of the map.
This does NOT run any GDScript; see client/tests/run_tests.gd for that.
"""
import json
import re
import sys
from collections import deque
from pathlib import Path

from PIL import Image

CLIENT = Path(__file__).resolve().parent.parent / "client"
errors = []


def check(ok, message):
    if not ok:
        errors.append(message)


for source in [*(CLIENT / "scripts").rglob("*.gd"), *(CLIENT / "tests").rglob("*.gd"), *CLIENT.rglob("*.tscn"), CLIENT / "project.godot"]:
    for ref in re.findall(r'res://[\w./-]+\.\w+', source.read_text()):
        check((CLIENT / ref[6:]).is_file(), f"{source.name}: missing {ref}")

legend = json.loads((CLIENT / "maps/tile_legend.json").read_text())
data = json.loads((CLIENT / "maps/grassland.json").read_text())
rows, size = data["rows"], data["tile_size"]
width, height = len(rows[0]), len(rows)
check(all(len(r) == width for r in rows), "map rows differ in width")
check(all(c in legend for r in rows for c in r), "map uses an unknown tile")


def walkable(x, y):
    return 0 <= x < width and 0 <= y < height and not legend[rows[y][x]].get("solid", False)


spawn = tuple(data["spawn"])
check(walkable(*spawn), "spawn is not walkable")
seen, queue = {spawn}, deque([spawn])
while queue:
    x, y = queue.popleft()
    for cell in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
        if cell not in seen and walkable(*cell):
            seen.add(cell)
            queue.append(cell)
total = sum(walkable(x, y) for y in range(height) for x in range(width))
check(len(seen) == total, f"{total - len(seen)} walkable tiles are unreachable from spawn")
edge = [(x, y) for x, y in seen if x in (0, width - 1) or y in (0, height - 1)]
check(not edge, f"player can reach the map edge at {edge[:5]}")

sheet = Image.open(CLIENT / "assets/characters/player.png")
check(sheet.size == (16 * 4, 24 * 4), f"player sheet has size {sheet.size}")

items = json.loads((CLIENT / "data/items.json").read_text())
monsters = json.loads((CLIENT / "data/monsters.json").read_text())
areas = json.loads((CLIENT / "data/spawns.json").read_text())["areas"]
for item_id, item in items.items():
    check({"name", "description", "category", "stack_limit", "icon"} <= item.keys(), f"item {item_id}: missing fields")
    check((CLIENT / item["icon"][6:]).is_file(), f"item {item_id}: missing icon")
    if item["category"] in ("weapon", "helmet", "chest"):
        check(item["stack_limit"] == 1, f"item {item_id}: equipment must not stack")
needed = {"name", "sprite", "max_hp", "attack", "defense", "speed", "detect_range", "aggro_range",
          "attack_range", "attack_cooldown", "xp_reward", "loot"}
for monster_id, monster in monsters.items():
    check(needed <= monster.keys(), f"monster {monster_id}: missing {needed - monster.keys()}")
    check((CLIENT / monster["sprite"][6:]).is_file(), f"monster {monster_id}: missing sprite")
    check(monster["attack_range"] < monster["detect_range"] <= monster["aggro_range"], f"monster {monster_id}: bad ranges")
    for entry in monster["loot"]:
        check(entry["item"] in items, f"monster {monster_id}: unknown loot {entry['item']}")
        check(0 <= entry["chance"] <= 1, f"monster {monster_id}: bad chance")
for area in areas:
    left, top, w, h = area["rect"]
    check(area["monster"] in monsters, f"spawn {area['name']}: unknown monster")
    cells = [(x, y) for x in range(left, left + w) for y in range(top, top + h) if (x, y) in seen]
    check(len(cells) >= area["max_alive"], f"spawn {area['name']}: not enough open tiles")
    gap = min(max(abs(x - spawn[0]), abs(y - spawn[1])) for x, y in cells)
    reach = monsters[area["monster"]]["detect_range"] / size
    print(f"spawn {area['name']}: {len(cells)} tiles, {gap} tiles from player start (detects at {reach:.1f})")

sys.path.insert(0, str(Path(__file__).resolve().parent))
from export_server_data import outputs  # noqa: E402

for target, text in outputs().items():
    check(target.is_file() and target.read_text() == text,
          f"{target.name} is out of date: run python3 tools/export_server_data.py")

if len(sys.argv) > 1:
    atlas = Image.open(CLIENT / "assets/tiles/grassland_tiles.png")
    out = Image.new("RGBA", (width * size, height * size))
    props = []
    for y, row in enumerate(rows):
        for x, symbol in enumerate(row):
            tile = legend[symbol]
            column = tile["ground"]
            if "shore" in tile and y and rows[y - 1][x] not in (symbol, "b"):
                column = tile["shore"]
            out.paste(atlas.crop((column * size, 0, (column + 1) * size, size)), (x * size, y * size))
            if "prop" in tile:
                image = Image.open(CLIENT / f"assets/props/{tile['prop']}.png")
                props.append(((y + 1) * size - 1, x * size + size // 2, image))
    props.append((spawn[1] * size + 11, spawn[0] * size + size // 2, sheet.crop((0, 0, 16, 24))))
    for feet_y, feet_x, image in sorted(props, key=lambda p: p[0]):
        # The player's feet sit one pixel above the bottom of its frame.
        drop = 1 if image.size == (16, 24) else 0
        out.alpha_composite(image, (max(0, feet_x - image.width // 2), max(0, feet_y - image.height + drop)))
    out.resize((out.width * 2, out.height * 2), Image.Resampling.NEAREST).save(sys.argv[1])

for error in errors:
    print("ERROR:", error)
print(f"{'FAILED' if errors else 'OK'}: {width}x{height} map, {len(seen)} reachable tiles")
sys.exit(1 if errors else 0)
