#!/usr/bin/env python3
"""Draws the game's original pixel art. Re-run after editing: python3 tools/generate_art.py"""
import random
from pathlib import Path

from PIL import Image, ImageDraw

ASSETS = Path(__file__).resolve().parent.parent / "client" / "assets"
TILE = 16
FRAME_W, FRAME_H = 16, 24

OUTLINE = (34, 30, 44, 255)
GRASS = (92, 148, 72, 255)
GRASS_DARK = (76, 128, 66, 255)
GRASS_LIGHT = (122, 172, 80, 255)
DIRT = (176, 138, 92, 255)
DIRT_DARK = (150, 114, 78, 255)
DIRT_LIGHT = (198, 162, 112, 255)
WATER = (62, 118, 176, 255)
WATER_DARK = (50, 98, 156, 255)
FOAM = (168, 214, 228, 255)
WOOD = (150, 100, 62, 255)
WOOD_DARK = (106, 70, 48, 255)
WOOD_LIGHT = (184, 132, 80, 255)
LEAF = (52, 112, 70, 255)
LEAF_DARK = (36, 84, 62, 255)
LEAF_LIGHT = (96, 154, 76, 255)
STONE = (138, 142, 156, 255)
STONE_DARK = (98, 100, 118, 255)
STONE_LIGHT = (180, 186, 194, 255)


def new(w, h, color=(0, 0, 0, 0)):
    img = Image.new("RGBA", (w, h), color)
    return img, ImageDraw.Draw(img)


def speckle(img, rng, color, count):
    for _ in range(count):
        img.putpixel((rng.randrange(img.width), rng.randrange(img.height)), color)


def outline(img):
    """Adds a 1px dark border around the opaque silhouette."""
    out = img.copy()
    for y in range(img.height):
        for x in range(img.width):
            if img.getpixel((x, y))[3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < img.width and 0 <= ny < img.height and img.getpixel((nx, ny))[3]:
                    out.putpixel((x, y), OUTLINE)
                    break
    return out


# --- Tiles. Column numbers are referenced by client/maps/tile_legend.json ---

def grass(seed, tufts=3, flowers=False):
    rng = random.Random(seed)
    img, d = new(TILE, TILE, GRASS)
    speckle(img, rng, GRASS_DARK, 9)
    speckle(img, rng, GRASS_LIGHT, 5)
    for _ in range(tufts):
        x, y = rng.randrange(1, 14), rng.randrange(3, 15)
        d.point([(x, y), (x + 2, y), (x + 1, y - 1)], fill=GRASS_LIGHT)
        d.point((x + 1, y), fill=GRASS_DARK)
    if flowers:
        for (x, y), c in zip([(3, 4), (11, 7), (6, 12)], [(240, 220, 110, 255), (232, 232, 240, 255), (214, 120, 150, 255)]):
            d.point([(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)], fill=c)
            d.point((x, y), fill=(214, 150, 60, 255))
    return img


def path(seed):
    rng = random.Random(seed)
    img, d = new(TILE, TILE, DIRT)
    speckle(img, rng, DIRT_DARK, 14)
    speckle(img, rng, DIRT_LIGHT, 12)
    return img


def water(seed, shore=False):
    img, d = new(TILE, TILE, WATER)
    rng = random.Random(seed)
    for y in (4, 11):
        x = rng.randrange(1, 9)
        d.line([(x, y), (x + 4, y)], fill=WATER_DARK)
        d.line([(x + 1, y - 1), (x + 2, y - 1)], fill=FOAM)
    if shore:
        d.rectangle([0, 0, 15, 2], fill=DIRT_DARK)
        d.line([(0, 0), (15, 0)], fill=GRASS_DARK)
        for x in range(16):
            d.point((x, 3 + (x // 3) % 2), fill=FOAM)
    return img


def bridge():
    img, d = new(TILE, TILE, WOOD)
    for x in range(0, TILE, 4):
        d.line([(x, 0), (x, 15)], fill=WOOD_DARK)
        d.line([(x + 1, 0), (x + 1, 15)], fill=WOOD_LIGHT)
        d.point([(x + 2, 2), (x + 2, 13)], fill=WOOD_DARK)
    return img


def tile_atlas():
    tiles = [grass(1), grass(2, 5), grass(3, 2, True), path(4), water(5), water(6, True), bridge()]
    atlas, _ = new(TILE * len(tiles), TILE)
    for i, t in enumerate(tiles):
        atlas.paste(t, (i * TILE, 0))
    return atlas


# --- Player: an original wanderer with copper hair, mustard scarf and teal tunic ---

SKIN = (232, 182, 140, 255)
HAIR = (182, 92, 54, 255)
HAIR_LIGHT = (214, 124, 66, 255)
TUNIC = (46, 128, 132, 255)
TUNIC_DARK = (34, 96, 108, 255)
SCARF = (226, 172, 62, 255)
PANTS = (72, 68, 102, 255)
BOOTS = (92, 60, 46, 255)
PANTS_FAR = (52, 48, 76, 255)


def player_frame(facing, step):
    """facing: down/left/up (right is mirrored). step 0 and 2 are passing poses."""
    img, d = new(FRAME_W, FRAME_H)
    bob = 1 if step in (1, 3) else 0
    lift_l = 2 if step == 1 else 0
    lift_r = 2 if step == 3 else 0

    if facing == "left":
        stride = {1: 2, 3: -2}.get(step, 0)
        for offset, color in ((stride, PANTS), (-stride, PANTS_FAR)):
            x = 7 + offset
            d.rectangle([x, 17, x + 1, 20], fill=color)
            d.rectangle([x - 1, 20, x + 1, 21], fill=BOOTS)
    else:
        for x, lift in ((5, lift_l), (9, lift_r)):
            d.rectangle([x, 17, x + 1, 20 - lift], fill=PANTS)
            d.rectangle([x, 20 - lift, x + 1, 21 - lift], fill=BOOTS)

    top = 11 + bob
    if facing == "left":
        d.rectangle([5, top, 10, 17], fill=TUNIC)
        d.rectangle([9, top, 10, 17], fill=TUNIC_DARK)
        swing = {1: 1, 3: -1}.get(step, 0)
        d.rectangle([7 + swing, top + 1, 8 + swing, top + 4], fill=TUNIC_DARK)
        d.rectangle([7 + swing, top + 5, 8 + swing, top + 5], fill=SKIN)
        d.rectangle([5, top, 10, top + 1], fill=SCARF)
        d.rectangle([10, top + 2, 11, top + 3], fill=SCARF)
    else:
        d.rectangle([4, top, 11, 17], fill=TUNIC)
        d.rectangle([4, 16, 11, 17], fill=TUNIC_DARK)
        for x, lift in ((3, lift_r), (12, lift_l)):
            d.line([(x, top + 1), (x, top + 4 - lift // 2)], fill=TUNIC_DARK)
            d.point((x, top + 5 - lift // 2), fill=SKIN)
        d.rectangle([4, top, 11, top + 1], fill=SCARF)
        if facing == "down":
            d.rectangle([9, top + 2, 10, top + 4], fill=SCARF)
        else:
            d.rectangle([6, top + 2, 9, top + 4], fill=SCARF)

    head = 3 + bob
    d.rectangle([4, head + 1, 11, head + 7], fill=SKIN)
    d.rectangle([4, head, 11, head + 2], fill=HAIR)
    d.line([(5, head - 1), (10, head - 1)], fill=HAIR)
    d.line([(6, head), (8, head)], fill=HAIR_LIGHT)
    if facing == "down":
        d.line([(4, head + 3), (4, head + 5)], fill=HAIR)
        d.line([(11, head + 3), (11, head + 5)], fill=HAIR)
        d.point((9, head + 3), fill=HAIR)
        d.line([(6, head + 4), (6, head + 5)], fill=OUTLINE)
        d.line([(9, head + 4), (9, head + 5)], fill=OUTLINE)
    elif facing == "left":
        d.rectangle([8, head + 3, 11, head + 6], fill=HAIR)
        d.line([(5, head + 4), (5, head + 5)], fill=OUTLINE)
    else:
        d.rectangle([4, head + 3, 11, head + 6], fill=HAIR)
        d.line([(6, head + 3), (9, head + 3)], fill=HAIR_LIGHT)
    return outline(img)


def player_sheet():
    """4 columns (walk frames) x 4 rows (down, left, right, up)."""
    sheet, _ = new(FRAME_W * 4, FRAME_H * 4)
    for row, facing in enumerate(("down", "left", "right", "up")):
        for step in range(4):
            if facing == "right":
                frame = player_frame("left", step).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            else:
                frame = player_frame(facing, step)
            sheet.paste(frame, (step * FRAME_W, row * FRAME_H))
    return sheet


# --- Props. Bottom-centre of each image is where it touches the ground ---

def tree():
    img, d = new(32, 40)
    d.rectangle([13, 25, 18, 38], fill=WOOD)
    d.line([(17, 25), (17, 38)], fill=WOOD_DARK)
    d.point([(12, 38), (19, 38), (14, 30)], fill=WOOD_DARK)
    for box in ([2, 10, 19, 28], [12, 10, 29, 28], [6, 2, 25, 22]):
        d.ellipse(box, fill=LEAF_DARK)
    for box in ([4, 11, 17, 24], [14, 11, 27, 24], [7, 3, 23, 19]):
        d.ellipse(box, fill=LEAF)
    for x, y in ((10, 7), (13, 5), (16, 8), (7, 15), (20, 15), (11, 12), (23, 18)):
        d.line([(x, y), (x + 2, y)], fill=LEAF_LIGHT)
        d.point((x + 1, y - 1), fill=LEAF_LIGHT)
    return outline(img)


def rock():
    img, d = new(16, 16)
    d.polygon([(1, 14), (2, 8), (6, 4), (11, 5), (14, 10), (14, 14)], fill=STONE)
    d.polygon([(9, 14), (11, 5), (14, 10), (14, 14)], fill=STONE_DARK)
    d.line([(4, 7), (7, 5)], fill=STONE_LIGHT)
    d.point([(5, 8), (7, 11), (8, 12)], fill=STONE_DARK)
    return outline(img)


def bush():
    img, d = new(16, 16)
    d.ellipse([1, 6, 9, 14], fill=LEAF_DARK)
    d.ellipse([6, 6, 14, 14], fill=LEAF_DARK)
    d.ellipse([3, 3, 12, 12], fill=LEAF)
    d.point([(5, 6), (6, 5), (10, 8), (4, 9)], fill=LEAF_LIGHT)
    d.point([(8, 7), (11, 11), (5, 11)], fill=(206, 72, 92, 255))
    return outline(img)


def fence():
    img, d = new(16, 16)
    for y in (7, 11):
        d.rectangle([0, y, 15, y + 1], fill=WOOD)
    for x in (2, 11):
        d.rectangle([x, 4, x + 2, 14], fill=WOOD_LIGHT)
        d.line([(x + 2, 4), (x + 2, 14)], fill=WOOD_DARK)
    return img


def sign():
    img, d = new(16, 20)
    d.rectangle([7, 10, 8, 18], fill=WOOD_DARK)
    d.rectangle([2, 3, 13, 11], fill=WOOD_LIGHT)
    d.line([(4, 5), (11, 5)], fill=WOOD_DARK)
    d.line([(4, 8), (9, 8)], fill=WOOD_DARK)
    return outline(img)


# --- Monsters: 2 animation frames side by side, facing left ---

def slime(frame):
    img, d = new(16, 16)
    top = 5 + frame
    d.ellipse([2 - frame, top, 13 + frame, 18], fill=(98, 188, 170, 255))
    d.rectangle([0, 15, 15, 15], fill=(0, 0, 0, 0))
    d.line([(5, top + 2), (7, top + 1)], fill=(190, 238, 224, 255))
    d.line([(5, top + 4), (5, top + 5)], fill=OUTLINE)
    d.line([(9, top + 4), (9, top + 5)], fill=OUTLINE)
    return outline(img)


def goblin(frame):
    img, d = new(16, 20)
    skin, rag = (128, 162, 66, 255), (122, 82, 70, 255)
    for x in (5 - frame, 9 + frame):
        d.rectangle([x, 15, x + 1, 18], fill=skin)
    d.rectangle([5, 10, 10, 15], fill=rag)
    d.rectangle([3 + frame, 11, 4 + frame, 13], fill=skin)
    d.rectangle([4, 3, 11, 10], fill=skin)
    d.polygon([(4, 5), (1, 3), (4, 8)], fill=skin)
    d.polygon([(11, 5), (14, 3), (11, 8)], fill=skin)
    d.point([(5, 6), (8, 6)], fill=(240, 214, 70, 255))
    d.line([(5, 9), (8, 9)], fill=OUTLINE)
    d.line([(2 + frame, 8), (2 + frame, 13)], fill=STONE_LIGHT)
    return outline(img)


def wolf(frame):
    img, d = new(24, 16)
    fur, dark, light = (128, 124, 140, 255), (88, 84, 104, 255), (176, 172, 182, 255)
    for i, x in enumerate((8, 11, 16, 19)):
        shift = frame if i % 2 else -frame
        d.rectangle([x + shift, 11, x + shift + 1, 14], fill=dark)
    d.ellipse([6, 5, 20, 12], fill=fur)
    d.polygon([(19, 7), (23, 3 + frame), (21, 9)], fill=dark)
    d.rectangle([3, 4, 9, 10], fill=fur)
    d.rectangle([1, 7, 4, 9], fill=light)
    d.polygon([(4, 4), (5, 1), (7, 4)], fill=dark)
    d.polygon([(7, 4), (9, 1), (10, 5)], fill=dark)
    d.point((5, 6), fill=(246, 196, 60, 255))
    d.point((1, 7), fill=OUTLINE)
    return outline(img)


def strip(draw_frame):
    first, second = draw_frame(0), draw_frame(1)
    sheet, _ = new(first.width * 2, first.height)
    sheet.paste(first, (0, 0))
    sheet.paste(second, (first.width, 0))
    return sheet


# --- Item icons, 16x16 ---

def sword(blade, edge, spots=()):
    img, d = new(16, 16)
    d.line([(6, 9), (13, 2)], fill=blade, width=2)
    d.line([(7, 8), (13, 2)], fill=edge)
    d.line([(3, 8), (8, 13)], fill=WOOD_DARK, width=2)
    d.line([(2, 13), (5, 10)], fill=WOOD, width=2)
    for spot in spots:
        d.point(spot, fill=(168, 88, 50, 255))
    return outline(img)


def helmet():
    img, d = new(16, 16)
    d.pieslice([2, 3, 13, 18], 180, 360, fill=STONE)
    d.rectangle([2, 10, 13, 12], fill=STONE_DARK)
    d.line([(7, 3), (7, 9)], fill=STONE_LIGHT)
    d.line([(4, 7), (5, 6)], fill=STONE_LIGHT)
    return outline(img)


def armor():
    img, d = new(16, 16)
    d.polygon([(2, 3), (5, 2), (7, 4), (9, 4), (11, 2), (13, 3), (14, 7), (11, 8), (11, 14), (4, 14), (4, 8), (1, 7)], fill=WOOD)
    d.line([(7, 5), (7, 13)], fill=WOOD_DARK)
    d.line([(4, 11), (11, 11)], fill=WOOD_DARK)
    d.point([(8, 7), (8, 9)], fill=SCARF)
    return outline(img)


def potion():
    img, d = new(16, 16)
    d.rectangle([6, 2, 9, 3], fill=WOOD)
    d.rectangle([6, 4, 9, 6], fill=FOAM)
    d.ellipse([3, 5, 12, 14], fill=(204, 62, 80, 255))
    d.line([(5, 8), (5, 10)], fill=(246, 166, 170, 255))
    return outline(img)


def coins():
    img, d = new(16, 16)
    for x, y in ((2, 8), (8, 7), (5, 3)):
        d.ellipse([x, y, x + 6, y + 6], fill=SCARF)
        d.line([(x + 3, y + 2), (x + 3, y + 4)], fill=(166, 118, 40, 255))
    return outline(img)


def main():
    outputs = {
        "tiles/grassland_tiles.png": tile_atlas(),
        "characters/player.png": player_sheet(),
        "props/tree.png": tree(),
        "props/rock.png": rock(),
        "props/bush.png": bush(),
        "props/fence.png": fence(),
        "props/sign.png": sign(),
        "monsters/slime.png": strip(slime),
        "monsters/goblin.png": strip(goblin),
        "monsters/wolf.png": strip(wolf),
        "items/wooden_sword.png": sword(WOOD_LIGHT, SCARF),
        "items/rusty_sword.png": sword(STONE, STONE_LIGHT, ((8, 8), (10, 5), (9, 6))),
        "items/basic_helmet.png": helmet(),
        "items/leather_armor.png": armor(),
        "items/health_potion.png": potion(),
        "items/gold_coins.png": coins(),
    }
    for name, img in outputs.items():
        target = ASSETS / name
        target.parent.mkdir(parents=True, exist_ok=True)
        img.save(target)
        print(f"wrote {target.relative_to(ASSETS.parent.parent)} {img.size}")


if __name__ == "__main__":
    main()
