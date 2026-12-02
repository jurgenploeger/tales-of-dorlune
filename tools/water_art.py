#!/usr/bin/env python3
"""Re-export the approved drawn Dorlune sea and inland water. Optionally preview the game projection."""

import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPRITES = ROOT / "art" / "sprites"
MASTERS = ROOT / "art-variants" / "water_chatgpt"
CELL = 44


def preview(sea, lake, path):
    """The sea and a lake of the old tile and the new, turned and squashed as the game draws them."""
    from PIL import Image  # only for the preview

    def tiled(rows, cells, cell=CELL):
        n = len(rows)
        img = Image.new("RGB", (cells * cell, cells * cell))
        px = img.load()
        for y in range(cells * cell):
            for x in range(cells * cell):
                px[x, y] = tuple(rows[y % n][x % n][:3])
        return img

    def onscreen(img):
        big = img.resize((img.width * 44 // CELL, img.height * 44 // CELL), Image.NEAREST)
        turned = big.rotate(45, resample=Image.NEAREST, expand=True)
        return turned.resize((turned.width, turned.height // 2), Image.NEAREST)

    def versions(rows, cells, cell=CELL):
        """A land's water as GroundTiles lays it: each cell one of the tile's four versions
        (`ArtLibrary.variantPixels`: shifted and mirrored inside a soft frame of the tile)."""
        shifts = [(0, 0, False, False), (cell // 2, cell // 2, False, False), (cell // 4, cell * 5 // 8, True, False),
                  (cell * 5 // 8, cell // 4, False, True)]
        img = Image.new("RGB", (cells * cell, cells * cell))
        px = img.load()
        band = cell / 5
        for cy in range(cells):
            for cx in range(cells):
                h = (cx * 0x9E3779B1 ^ cy * 0x85EBCA77) & 0xFFFFFFFF
                dx, dy, mx, my = shifts[(h >> 7) % 4]
                for y in range(cell):
                    for x in range(cell):
                        sx, sy = (x + dx) % cell, (y + dy) % cell
                        if mx:
                            sx = cell - 1 - sx
                        if my:
                            sy = cell - 1 - sy
                        edge = min(x, y, cell - 1 - x, cell - 1 - y)
                        t = max(0.0, min(1.0, (edge - 1) / band))
                        inside = t * t * (3 - 2 * t)
                        a, b = rows[y][x], rows[sy][sx]
                        px[cx * cell + x, cy * cell + y] = tuple(round(a[i] * (1 - inside) + b[i] * inside) for i in range(3))
        return img

    old = Image.open(SPRITES / "tile_water.png").convert("RGB")
    old_rows = [[old.getpixel((x, y)) for x in range(old.width)] for y in range(old.height)]
    shots = [onscreen(tiled(old_rows, 16, cell=old.width)), onscreen(tiled(sea, 16)), onscreen(versions(lake, 16))]
    w = sum(s.width for s in shots) + 20 * (len(shots) - 1)
    out = Image.new("RGB", (w, max(s.height for s in shots)), (20, 20, 20))
    x = 0
    for s in shots:
        out.paste(s, (x, 0))
        x += s.width + 20
    out.save(path)


def main():
    args = sys.argv[1:]
    if "--preview" in args:
        from PIL import Image

        def rows(name):
            with Image.open(MASTERS / name) as image:
                rgb = image.convert("RGB")
                return [[rgb.getpixel((x, y)) for x in range(rgb.width)] for y in range(rgb.height)]

        preview(rows("sea.png"), rows("tile_water.png"), args[args.index("--preview") + 1])
    for name in ("sea.png", "tile_water.png"):
        shutil.copyfile(MASTERS / name, SPRITES / name)


if __name__ == "__main__":
    main()
