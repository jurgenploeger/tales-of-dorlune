#!/usr/bin/env python3
"""Fishing art for the cartoon world, from Art Designer 2's package (cartoon-fishing-20261210, review-01).

  python3 tools/cartoon_fishing.py [package]

Writes:
  art/cartoon/fishing/swim_<fish>.png   4 frames facing right, cut again from the preserved master
                                        (originals/fish-swim.png) at the size the game shows them: the
                                        Designer asked for minnow and tiny_blue at 22 points or more, and the
                                        package's 96 x 72 cells drew them at 16 and 12. LANCZOS from the
                                        master, never a nearest upscale. Left is the right strip mirrored.
  art/cartoon/fishing/<fx>.png          the bobber, line, ripple, bite marker, splash, leap and HUD picture
                                        as exported (3 pixels a point).
  art/cartoon/statics/icons/item_<id>.png  the rod's and each fish's picture for the Bag (192 pixels).
  art/cartoon/fishing/fishing.json      cells, anchors and timing for ContinentScene+Fishing.
"""
import json
import shutil
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(
    "/Users/jurgenploeger/OpenBot/Shared/Art/cartoon-fishing-20261210/designer2/review-01")
OUT = ROOT / "art/cartoon/fishing"
ICONS = ROOT / "art/cartoon/statics/icons"

# Rows of originals/fish-swim.png (4 columns x 6 rows of 256) and each row's swim baseline, as prepare.py cut them.
NAMES = ["silver_minnow", "gold_carp", "spotted_trout", "pale_catfish", "tiny_blue", "rare_koi"]
BASELINES = [150, 385, 642, 895, 1144, 1410]
# Ink width in pixels at 3 a point: minnow 23 pt, tiny blue 22 pt (the Designer's floor), the rest larger.
WIDTHS = {"silver_minnow": 69, "gold_carp": 96, "spotted_trout": 96, "pale_catfish": 96, "tiny_blue": 66, "rare_koi": 102}
CELL = (132, 96)
NOSE = 120  # the nose's column in a cell facing right
FX = ["bite_marker", "bobber_float", "bobber_dip", "bobber_hooked", "ripple", "line", "hook_glyph", "hud_fish",
      "splash_0", "splash_1", "splash_2", "trout_leap_0", "trout_leap_1", "trout_leap_2"]


def clean(im, n):
    im = im.copy()
    im.putalpha(im.getchannel("A").point(lambda a: 0 if a < n else a))
    return im


def swim():
    master = Image.open(PACKAGE / "originals/fish-swim.png").convert("RGBA")
    nx, ny = 4, 6
    sizes = {}
    for j, name in enumerate(NAMES):
        cells = [clean(master.crop((round(i * master.width / nx), round(j * master.height / ny),
                                    round((i + 1) * master.width / nx), round((j + 1) * master.height / ny))), 32)
                 for i in range(nx)]
        boxes = [c.getbbox() for c in cells]
        scale = WIDTHS[name] / max(b[2] - b[0] for b in boxes)
        strip = Image.new("RGBA", (CELL[0] * 4, CELL[1]))
        for i, (c, b) in enumerate(zip(cells, boxes)):
            ink = c.crop(b).resize((round((b[2] - b[0]) * scale), round((b[3] - b[1]) * scale)), Image.Resampling.LANCZOS)
            ink = clean(ink, 8)
            y = round(CELL[1] / 2 - (BASELINES[j] - j * 256 - b[1]) * scale)
            frame = Image.new("RGBA", CELL)
            frame.alpha_composite(ink, (NOSE - ink.width, y))
            fb = frame.getbbox()
            assert fb and fb[0] > 0 and fb[1] > 0 and fb[2] < CELL[0] and fb[3] < CELL[1], (name, i, fb)
            strip.alpha_composite(frame, (CELL[0] * i, 0))
        strip.save(OUT / f"swim_{name}.png", optimize=True)
        bb = strip.getbbox()
        sizes[name] = {"inkWidthPt": round(WIDTHS[name] / 3, 1), "inkHeightPt": round((bb[3] - bb[1]) / 3, 1)}
    return sizes


ASSETS = ROOT / "art/assets.json"
SPRITES = ROOT / "art/sprites"


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    ICONS.mkdir(parents=True, exist_ok=True)
    sizes = swim()
    for name in FX:
        shutil.copy2(PACKAGE / "exports/fx" / f"{name}.png", OUT / f"{name}.png")
    text = ASSETS.read_text()
    known = {entry["id"] for entry in json.loads(text)["assets"]}
    added = []
    for path in sorted((PACKAGE / "exports/items").glob("*.png")):
        shutil.copy2(path, ICONS / f"item_{path.stem}.png")
        # The pixel world's picture (and check_content's): the cartoon icon shrunk to 64, hand-made, no request.
        Image.open(path).convert("RGBA").resize((64, 64), Image.LANCZOS).save(SPRITES / f"item_{path.stem}.png", optimize=True)
        if f"item_{path.stem}" not in known:
            added.append(f"item_{path.stem}")
    if added:
        # Appended in the file's own layout (json.dumps would rewrite all of it).
        tail = "    }\n  ]\n}\n"
        assert text.endswith(tail)
        entries = "".join(f'    }},\n    {{\n      "id": "{name}",\n      "kind": "item"\n' for name in added)
        ASSETS.write_text(text[: -len(tail)] + entries + tail)
    meta = {
        "_about": "tools/cartoon_fishing.py: Art Designer 2's fishing package review-01, 3 pixels a point",
        "swim": {"cell": list(CELL), "frames": 4, "frameMs": 180, "anchor": [CELL[0] // 2, CELL[1] // 2], "sizes": sizes},
        "bobberAnchor": [36, 68], "splashAnchor": [72, 104], "leapAnchor": [72, 129],
    }
    (OUT / "fishing.json").write_text(json.dumps(meta, indent=1) + "\n")
    print(json.dumps(sizes))


if __name__ == "__main__":
    main()
