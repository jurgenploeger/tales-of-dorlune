#!/usr/bin/env python3
"""A preview of the world map and minimap as the game draws them since 0.9.279 (`TalesOfDorlune/World/MapArt.swift`,
the pins in `MapPinArt`, `TalesOfDorlune/UI/WorldHUD.swift`), from the real continent (content/world.json, maps.json):
each cell a colour (its land's ground, the roads, rivers and sea), grown three times by AdvMAME3x, the sand rim,
foam and shallows along the sea, the pale bank round the water, the road's darker edge, and trees and houses as
the game's little pictures. Not the game's own layout: the trees here are scattered by the land's ground (the game
draws its plan's own), its houses along a town's streets, and the hills are left flat. Keep the drawing in step
with MapArt.swift.

    python3 tools/map_art_preview.py OUT.png [--land meadowbrook] [--cells 140x220]
"""
import json
import math
import pathlib
import random
import sys

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import world_layout as wl  # noqa: E402

K = 3
GROUND = {"tile_grass": (104, 176, 72), "tile_dark_grass": (84, 140, 70), "tile_forest_floor": (80, 132, 66),
          "tile_swamp": (104, 120, 70), "tile_sand": (232, 208, 140), "tile_desert": (226, 190, 116),
          "tile_snow": (236, 242, 246), "tile_scree": (150, 148, 140)}
SEA, WATER, PATH = (40, 110, 190), (64, 150, 214), (216, 186, 128)
SAND, BANK, CREAM, FOAM = (0xF2, 0xE2, 0xB0), (0xEE, 0xE8, 0xC8), (0xF6, 0xED, 0xCF), (0xEC, 0xF8, 0xFC)
INK, TRUNK, WALL = (0x3C, 0x28, 0x1E), (0x7A, 0x4E, 0x2E), (0xF0, 0xE2, 0xC2)
AWAY, LAND, ROAD, RIVER, OCEAN = 0, 1, 2, 3, 4

BIG = ["..ooo..", ".ollco.", "ollccco", "olcccdo", "occcddo", ".ocddo.", "..oto..", "...t..."]
TREE = [".ooo.", "ollco", "olcco", "occdo", ".odo.", "..t.."]
PINE = ["..o..", ".olo.", "olcdo", ".olo.", "olcdo", "ooooo", "..t.."]


def mix(a, b, t):
    return tuple(int(round(x * (1 - t) + y * t)) for x, y in zip(a, b))


def shade(c, k):
    return tuple(min(255, int(x * k)) for x in c)


def house_rows(width):
    roof = (width + 1) // 2 - 1
    rows = []
    for step in range(roof):
        inset = roof - 1 - step
        row = ["."] * width
        for x in range(inset, width - inset):
            edge = x in (inset, width - 1 - inset)
            row[x] = "o" if step == 0 or edge else ("l" if x < width // 2 else "c" if x == width // 2 else "d")
        rows.append(row)
    rows.append(["o"] * width)
    for wall in range(2):
        row = ["."] * width
        for x in range(1, width - 1):
            edge = x in (1, width - 2)
            row[x] = "o" if edge else ("x" if (x == width // 2 and wall == 1) or (x == width // 2 - 2 and wall == 0)
                                        else "s" if x > width // 2 else "w")
        rows.append(row)
    rows.append(["."] + ["o"] * (width - 2) + ["."])
    return rows


def draw(img, rows, foot_x, foot_y, base):
    h, w = img.shape[:2]
    left, top = foot_x - len(rows[0]) // 2, foot_y - len(rows) + 1
    for dy, row in enumerate(rows):
        if dy < len(rows) // 2:
            continue
        for dx, m in enumerate(row):
            x, y = left + dx + 1, top + dy + 1
            if m != "." and 0 <= x < w and 0 <= y < h:
                img[y, x] = (img[y, x] * 0.72).astype(np.uint8)
    for dy, row in enumerate(rows):
        for dx, m in enumerate(row):
            colour = {"o": mix(shade(base, 0.42), INK, 0.35), "l": shade(base, 1.25), "c": base, "d": shade(base, 0.72),
                      "t": TRUNK, "w": WALL, "s": shade(WALL, 0.84), "x": INK}.get(m)
            x, y = left + dx, top + dy
            if colour and 0 <= x < w and 0 <= y < h:
                img[y, x] = colour


def render(land_id, cols, rows_):
    maps = {m["id"]: m for m in json.load(open(ROOT / "content" / "maps.json"))["maps"]}
    world = json.load(open(ROOT / "content" / "world.json"))
    lands = {k: v for k, v in maps.items() if "cave" not in v["theme"]}
    own, _, wet, _ = wl.unpack(world, lands)
    x0, y0 = world["lands"][land_id]
    cx, cy = x0 + world["middles"][land_id][0], y0 + world["middles"][land_id][1]
    left, top = cx - cols // 2, cy + rows_ // 2
    kind = np.full((rows_, cols), OCEAN, np.uint8)
    colour = np.zeros((rows_, cols, 3), np.uint8)
    colour[:] = SEA
    ground = {}
    for lid, cells in own.items():
        for x, y in cells:
            c, r = x - left, top - 1 - y
            if 0 <= c < cols and 0 <= r < rows_:
                kind[r, c] = LAND
                colour[r, c] = GROUND.get(maps[lid]["theme"]["ground"], (110, 170, 80))
                ground[(r, c)] = maps[lid]["theme"]["ground"]
    for cells in wet.values():
        for x, y in cells:
            c, r = x - left, top - 1 - y
            if 0 <= c < cols and 0 <= r < rows_:
                kind[r, c], colour[r, c] = RIVER, WATER
    houses = []
    for lid in lands:
        if lid not in world["lands"]:
            continue
        lx, ly = world["lands"][lid]
        mx, my = lx + world["middles"][lid][0], ly + world["middles"][lid][1]
        roads = world["roads"].get(lid, {})
        crossings = {to: (lx + r["at"][0], ly + r["at"][1]) for to, r in roads.items()}
        intos = {to: r["into"] for to, r in roads.items() if "into" in r}
        lines = [s for _, s in wl.road_lines(lid, maps[lid], (mx, my), crossings, {to: r.get("via") for to, r in roads.items()}, intos)]
        town = maps[lid].get("town")
        if town:
            lines += [[(mx + a, my + b), (mx + c, my + d)] for a, b, c, d in town.get("streets", [])]
        for stops in lines:
            for x, y in wl.along(stops):
                for dx in (0, 1):
                    c, r = int(math.floor(x)) - left + dx, top - 1 - int(math.floor(y))
                    if 0 <= c < cols and 0 <= r < rows_ and kind[r, c] == LAND:
                        kind[r, c], colour[r, c] = ROAD, PATH
        if town:
            tw, th = town["size"]
            for (a, b, c, d) in town.get("streets", []):
                length = max(abs(c - a), abs(d - b))
                for t in range(3, length, 7):
                    px, py = a + (c - a) * t / max(1, length), b + (d - b) * t / max(1, length)
                    for side in (-1, 1):
                        hx, hy = (px, py + side * 3) if b == d else (px + side * 3, py)
                        if abs(hx) < tw / 2 - 1 and abs(hy) < th / 2 - 1:
                            houses.append((mx + hx, my + hy))
        for b in maps[lid].get("buildings") or []:
            houses.append((mx + b["x"], my + b["y"]))
    # AdvMAME3x on the kinds, colours following.
    H, W = rows_ * K, cols * K
    gk = np.zeros((H, W), np.uint8)
    gc = np.zeros((H, W, 3), np.uint8)
    for y in range(rows_):
        for x in range(cols):
            def at(dx, dy):
                return (min(max(y + dy, 0), rows_ - 1), min(max(x + dx, 0), cols - 1))
            A, B, C, D, E, F, G, Hh, I = (at(-1, -1), at(0, -1), at(1, -1), at(-1, 0), at(0, 0), at(1, 0), at(-1, 1), at(0, 1), at(1, 1))
            k = lambda p: (int(kind[p]), tuple(colour[p]) if kind[p] == LAND else None)
            out = [E] * 9
            if k(B) != k(Hh) and k(D) != k(F):
                if k(D) == k(B): out[0] = D
                if (k(D) == k(B) and k(E) != k(C)) or (k(B) == k(F) and k(E) != k(A)): out[1] = B
                if k(B) == k(F): out[2] = F
                if (k(D) == k(B) and k(E) != k(G)) or (k(D) == k(Hh) and k(E) != k(A)): out[3] = D
                if (k(B) == k(F) and k(E) != k(I)) or (k(Hh) == k(F) and k(E) != k(C)): out[5] = F
                if k(D) == k(Hh): out[6] = D
                if (k(D) == k(Hh) and k(E) != k(I)) or (k(Hh) == k(F) and k(E) != k(G)): out[7] = Hh
                if k(Hh) == k(F): out[8] = F
            for n, p in enumerate(out):
                gk[y * K + n // 3, x * K + n % 3] = kind[p]
                gc[y * K + n // 3, x * K + n % 3] = colour[p]
    img = gc.copy()
    pad = np.pad(gk, 4, constant_values=OCEAN)
    def nb(test):
        m = np.zeros_like(gk, bool)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            m |= test(pad[4 + dy:4 + dy + H, 4 + dx:4 + dx + W])
        return m
    landish = lambda a: (a == LAND) | (a == ROAD)
    near4 = np.zeros_like(gk, bool)
    for dy in range(-4, 5):
        for dx in range(-4, 5):
            if abs(dx) + abs(dy) <= 4:
                near4 |= landish(pad[4 + dy:4 + dy + H, 4 + dx:4 + dx + W])
    sea_nb, water_nb, road_nb, land_nb = nb(lambda a: a == OCEAN), nb(lambda a: a == RIVER), nb(lambda a: a == ROAD), nb(landish)
    def apply(mask, fn):
        ys, xs = np.nonzero(mask)
        for y, x in zip(ys, xs):
            img[y, x] = fn(tuple(int(v) for v in gc[y, x]), x, y)
    apply((gk == LAND) & sea_nb, lambda c, x, y: mix(c, SAND, 0.75))
    apply((gk == LAND) & ~sea_nb & water_nb, lambda c, x, y: mix(c, BANK, 0.65))
    apply((gk == LAND) & ~sea_nb & ~water_nb & road_nb, lambda c, x, y: shade(c, 0.8))
    apply(gk == ROAD, lambda c, x, y: mix(c, CREAM, 0.35))
    apply((gk == RIVER) & land_nb, lambda c, x, y: shade(c, 1.18))
    apply((gk == OCEAN) & land_nb, lambda c, x, y: FOAM if (x // 2 + y // 3) % 4 != 3 else c)
    apply((gk == OCEAN) & ~land_nb & near4, lambda c, x, y: mix(c, FOAM, 0.28))
    # Trees scattered by ground (the game: its plan's own), houses.
    rng = random.Random(3)
    stands = []
    density = {"tile_forest_floor": 0.12, "tile_dark_grass": 0.09, "tile_grass": 0.05, "tile_swamp": 0.07, "tile_snow": 0.05,
               "tile_sand": 0.01, "tile_desert": 0.005, "tile_scree": 0.02}
    crowns = {"tile_snow": (60, 120, 100), "tile_sand": (96, 160, 80), "tile_desert": (120, 150, 70)}
    for (r, c), g in ground.items():
        if kind[r, c] != LAND or rng.random() > density.get(g, 0.04):
            continue
        rows = PINE if g == "tile_snow" else (BIG if rng.random() < 0.25 else TREE)
        crown = crowns.get(g, rng.choice([(78, 150, 70), (96, 168, 74), (200, 120, 160), (214, 140, 60)]))
        stands.append((r * K + K - 1, c * K + K // 2, rows, crown))
    roofs = [(176, 92, 74), (120, 84, 160), (78, 120, 170), (200, 130, 60), (90, 140, 80)]
    for hx, hy in houses:
        c, r = int(hx) - left, top - 1 - int(hy)
        if 0 <= c < cols and 0 <= r < rows_:
            stands.append((r * K + K - 1, c * K + K // 2, house_rows(rng.choice([7, 9])), rng.choice(roofs)))
    for y, x, rows, base in sorted(stands, key=lambda s: s[0]):
        draw(img, [list(r) for r in rows], x, y, base)
    return Image.fromarray(img)


def pin(disc, compact=False):
    size, ring, point = (18, 1, 5) if compact else (28, 2, 7)
    img = np.zeros((size + point, size, 4), np.uint8)
    outline, wood, lit, dark, inner = (0x42, 0x28, 0x1A), (0x6E, 0x46, 0x28), (0x96, 0x68, 0x3F), (0x56, 0x36, 0x1E), (0x2E, 0x1C, 0x12)
    c, rad = (size - 1) / 2, size / 2
    top, widest = size - 3, size // 4
    for y in range(top, size + point):
        half = round(widest * (size + point - y) / (size + point - top))
        for dx in range(-half, half + 1):
            x = round(c) + dx - (1 if size % 2 == 0 and dx > 0 else 0)
            img[y, x] = (*(outline if abs(dx) == half or y == size + point - 1 else lit if dx < 0 else wood), 255)
    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            d = rad - math.hypot(dx, dy)
            if d <= 0:
                continue
            t = (dx + dy) / rad
            col = outline if d < 1 else (lit if t < -0.45 else dark if t > 0.45 else wood) if d < 1 + ring else inner if d < 2 + ring \
                else (shade(disc, 1.12) if t < 0 else disc)
            img[y, x] = (*col, 255)
    return Image.fromarray(img)


def main(argv):
    out = pathlib.Path(argv[0])
    land = argv[argv.index("--land") + 1] if "--land" in argv else "meadowbrook"
    cols, rows = (int(v) for v in (argv[argv.index("--cells") + 1] if "--cells" in argv else "140x220").split("x"))
    pic = render(land, cols, rows)
    pins = Image.new("RGBA", (6 * 36 + 8, 46), (0, 0, 0, 0))
    for n, disc in enumerate([(0xF6, 0xC8, 0x5A), (0xE8, 0x78, 0x8C), (0x78, 0xC4, 0x78), (0xEC, 0xA0, 0x46), (0x78, 0xBE, 0xEB), (0xAA, 0x8C, 0xDC)]):
        pins.alpha_composite(pin(disc), (4 + n * 36, 4))
    sheet = Image.new("RGBA", (pic.width, pic.height + pins.height), (40, 30, 22, 255))
    sheet.paste(pic, (0, 0))
    sheet.alpha_composite(pins, (0, pic.height))
    sheet = sheet.resize((sheet.width * 2, sheet.height * 2), Image.NEAREST)
    sheet.save(out)
    print(f"wrote {out} ({sheet.width}x{sheet.height})")


if __name__ == "__main__":
    main(sys.argv[1:])
