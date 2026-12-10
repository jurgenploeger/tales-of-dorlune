#!/usr/bin/env python3
"""Cartoon buildings at the hero's size: re-cut from their large originals (art/cartoon/building-scale.json).

    python3 tools/cartoon_building_scale.py          # re-cut every building in the table
    python3 tools/cartoon_building_scale.py --check  # only report

Jurgen, 2026-12-10: every building drawn so its door is about 1.1x the hero (48 pt), one factor per building
(houses of a type share one size), none wider on screen than about 70% of an iPhone SE (262 pt), and never
blown up soft at runtime. Each building in `scale` is cut again from the large painting it was first cut from
(`originals`, under ~/OpenBot/Shared/Art), its outline matched to the 3 px/pt sprite art/cartoon/props holds
(tools/cartoon_lands.py copies that first; this tool runs after it), on a canvas `factor` times bigger, so the
picture's foot and every pixel sit where they did, only finer. Its pixels per point go in `density`: the game
draws it at its old size from them (`ArtLibrary.sprite`), and `BuildingScale` grows it by `factor`, sharp.
A building whose original is smaller than it needs is enlarged from it (listed under `upscaled`), still far
softer-free than stretching the 3 px/pt cut at runtime. `rows` is how many cells the picture stands, for
`WorldMap.placeOwnBuildings` to keep the people behind it clear.
"""

import json
import math
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHARED = os.path.expanduser("~/OpenBot/Shared/Art")
TABLE = os.path.join(ROOT, "art", "cartoon", "building-scale.json")
LANDS = os.path.join(ROOT, "art", "cartoon", "lands.json")
LANDS_DIR = os.path.join(SHARED, "cartoon-lands-20261207")
PROPS = os.path.join(ROOT, "art", "cartoon", "props")
TILE = 44  # points a cell


def box(image, threshold=32):
    alpha = np.array(image.getchannel("A")) > threshold
    return Image.fromarray(alpha.astype("uint8") * 255).getbbox()


def recut(art, factor, original_path):
    record = json.load(open(LANDS))["props"][art]
    base = Image.open(os.path.join(LANDS_DIR, record["source"])).convert("RGBA")
    original = Image.open(original_path).convert("RGBA")
    sb, ob = box(base), box(original)
    # The original's outline onto the sprite's, `factor` times bigger.
    k = (sb[2] - sb[0]) * factor / (ob[2] - ob[0])
    size = (round(base.width * factor), round(base.height * factor))
    big = original.convert("RGBa").resize((round(original.width * k), round(original.height * k)), Image.LANCZOS)
    was = np.array(base).astype(float)
    at = (round(sb[0] * factor - ob[0] * k), round(sb[1] * factor - ob[1] * k))
    reach = math.ceil(factor * 1.5)

    def placed(dx, dy):
        canvas = Image.new("RGBa", size)
        canvas.paste(big, (at[0] + dx, at[1] + dy))
        # The check: the new cut brought back to the sprite's size is the sprite.
        back = np.array(canvas.resize(base.size, Image.LANCZOS).convert("RGBA")).astype(float)
        solid = (back[..., 3] > 200) & (was[..., 3] > 200)
        return float(np.abs(back[..., :3] - was[..., :3])[solid].mean()), canvas

    # The outlines' boxes put it within a pixel or two of the sprite: nudged to where it matches best.
    tries = {(dx, dy): placed(dx, dy)[0] for dx in range(-reach, reach + 1, max(1, reach // 3))
             for dy in range(-reach, reach + 1, max(1, reach // 3))}
    near = min(tries, key=tries.get)
    tries = {(dx, dy): placed(dx, dy)[0] for dx in range(near[0] - 2, near[0] + 3) for dy in range(near[1] - 2, near[1] + 3)}
    error, canvas = placed(*min(tries, key=tries.get))
    canvas = canvas.convert("RGBA")
    points = (base.width / 3, base.height / 3)
    return canvas, {"density": round(size[0] / points[0], 4), "error": round(error, 1), "upscale": round(k, 3),
                    "points": points, "onScreen": ((sb[2] - sb[0]) / 3 * factor, (sb[3] - sb[1]) / 3 * factor)}


def main():
    check = "--check" in sys.argv
    table = json.load(open(TABLE))
    density, rows, upscaled, problems = {}, {}, [], []
    print(f"{'building':18} {'factor':>6} {'on screen pt':>13} {'px/pt':>6} {'from orig':>9} {'error':>5}")
    for art, factor in sorted(table["scale"].items()):
        original = os.path.join(SHARED, table["originals"][art])
        canvas, info = recut(art, factor, original)
        width, height = info["onScreen"]
        print(f"{art:18} {factor:6.2f} {width:6.0f}x{height:<6.0f} {info['density']:6.2f} {info['upscale']:9.2f} {info['error']:5.1f}")
        if width > table["maxWidth"] + 0.5:
            problems.append(f"{art}: {width:.0f} pt wide, over {table['maxWidth']}")
        if info["error"] > 8:
            problems.append(f"{art}: the re-cut doesn't match its sprite (error {info['error']})")
        if info["upscale"] > 1.001:
            upscaled.append(art)
        density[art] = info["density"]
        rows[art] = math.ceil(info["points"][1] * factor / TILE)
        if not check:
            canvas.save(os.path.join(PROPS, art + ".png"), optimize=True)
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    if not check:
        table["density"], table["rows"], table["upscaled"] = density, rows, upscaled
        json.dump(table, open(TABLE, "w"), indent=1)
        open(TABLE, "a").write("\n")
    print(f"{len(density)} buildings re-cut" + (f"; enlarged from a smaller original: {', '.join(upscaled)}" if upscaled else ""))


if __name__ == "__main__":
    main()
