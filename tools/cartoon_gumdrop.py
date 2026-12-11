#!/usr/bin/env python3
"""Gumdrop Peaks' cartoon props (Art Designer 2's gumdrop batch, Design passes 27bbf3d2 and 3d860412), sized to the hero.

    python3 tools/cartoon_gumdrop.py        (also run at the end of tools/cartoon_lands.py)

The batch's canvases are all 192 pixels, a provisional size; Design: "do not treat every canvas as equal world
size". Each prop is cut from its master (gumdrop-review-01/masters, unscaled crops) to its own height in points
(HEIGHTS, against the cartoon hero's 48: candy canes 1.5 heroes and lollipops 1.2, about a cell across, as a farm plants them a cell apart; the cupcake 1.25, the marshmallows
1.1, gifts 0.7, the donut rock and gumdrops scenery-sized), at 3 pixels a point, on a canvas a multiple of 3, its
drawing centred across it with a 4-point margin: the game stands it on its lowest row (`LandStage.foot`), centred.
The chest is review-02's pair, closed and open (`ChestLook`: `chest_candy` closed, `chest_candy_open` once opened),
both 240 × 288 with their foot at 120, 276, scaled by one factor so the closed box is 0.7 of the hero and the
two states keep their registration. What it wrote goes into art/cartoon/lands.json's props (land "gumdrop").
"""

import hashlib
import json
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BATCH = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-props-all-lands-20261210/designer2")
PROPS = os.path.join(ROOT, "art", "cartoon", "props")
RECORD = os.path.join(ROOT, "art", "cartoon", "lands.json")
HERO = 48
HEIGHTS = {
    "candy_cane": 1.5, "lollipop": 1.2, "lollipop_berry": 1.2, "lollipop_lemon": 1.2, "lollipop_pink": 1.2,
    "lollipop_sky": 1.2, "giant_cupcake": 1.25, "marshmallow_stack": 1.1,
    "cupcake": 1.0,
    "gift_box": 0.7, "gift_box_blue": 0.7, "gift_box_gold": 0.7, "gift_box_purple": 0.7,
    "donut_rock": 0.65, "gumdrops": 0.5,
}
# The cupcakes scattered over the land and stacked by the farm, the hero's height; the rest's one giant
# cupcake keeps 1.25 as its landmark (Design, 2026-12-10: at 1.5 heroes every cupcake covered the bubbles).
MASTER = {"cupcake": "giant_cupcake"}
# Review-03's alpha-clean masters (AD2, 2026-12-10: the old ones' see-through pixels held alpha 1-23 haze, and 26
# stray specks round the gumdrops), used where there is one; the opaque drawing is the same.
CLEAN = "gumdrop-review-03-alpha-clean"
CHEST = {"chest_candy": "chest_candy_closed@3x.png", "chest_candy_open": "chest_candy_open@3x.png"}
CHEST_HEIGHT = 0.7
MARGIN = 4 * 3


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def up3(n):
    return (n + 2) // 3 * 3


def ink(image):
    return image.getchannel("A").point(lambda a: 255 if a > 16 else 0).getbbox()


def main():
    made = {}
    for art, heroes in HEIGHTS.items():
        name = MASTER.get(art, art) + ".png"
        path = os.path.join(BATCH, CLEAN, "masters", name)
        if not os.path.exists(path):
            path = os.path.join(BATCH, "gumdrop-review-01", "masters", name)
        master = Image.open(path).convert("RGBA")
        master = master.crop(ink(master))
        height = round(HERO * heroes * 3)
        width = max(1, round(master.width * height / master.height))
        drawn = master.resize((width, height), Image.LANCZOS)
        canvas = Image.new("RGBA", (up3(width + 2 * MARGIN), up3(height + 2 * MARGIN)))
        canvas.alpha_composite(drawn, ((canvas.width - width) // 2, canvas.height - MARGIN - height))
        canvas.save(os.path.join(PROPS, art + ".png"), optimize=True)
        made[art] = {"land": "gumdrop", "kind": "prop", "source": os.path.relpath(path, BATCH), "sha256": sha(path),
                     "points": [canvas.width // 3, canvas.height // 3], "heroes": heroes}
    folder = os.path.join(BATCH, "gumdrop-review-02-chest")
    closed = Image.open(os.path.join(folder, CHEST["chest_candy"])).convert("RGBA")
    box = ink(closed)
    factor = HERO * CHEST_HEIGHT * 3 / (box[3] - box[1])
    for art, name in CHEST.items():
        path = os.path.join(folder, name)
        picture = Image.open(path).convert("RGBA")
        # Scaled about the foot (120, 276) onto a canvas a multiple of 3, the foot still centred across it.
        size = (up3(round(240 * factor)), up3(round(288 * factor)))
        scaled = picture.resize((round(240 * factor), round(288 * factor)), Image.LANCZOS)
        canvas = Image.new("RGBA", size)
        canvas.alpha_composite(scaled, ((size[0] - scaled.width) // 2, size[1] - scaled.height))
        canvas.save(os.path.join(PROPS, art + ".png"), optimize=True)
        made[art] = {"land": "gumdrop", "kind": "prop", "source": os.path.relpath(path, BATCH), "sha256": sha(path),
                     "points": [size[0] // 3, size[1] // 3], "heroes": CHEST_HEIGHT}
    record = json.load(open(RECORD))
    record["props"] = dict(sorted({**record["props"], **made}.items()))
    json.dump(record, open(RECORD, "w"), indent=1)
    for art, info in made.items():
        print(f"{art}: {info['points'][0]} × {info['points'][1]} pt, {info['heroes']} heroes")


if __name__ == "__main__":
    main()
