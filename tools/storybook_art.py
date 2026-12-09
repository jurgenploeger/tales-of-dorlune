#!/usr/bin/env python3
"""The storybook (How to play) and the home screen's corner buttons, brought into the game from the
designers' packages (Jurgen, 2026-12-08: "We should also include the storybook stuff, it's approved").

    python3 tools/storybook_art.py

From ~/OpenBot/Shared/Art/cartoon-home-corner-storybook-20261207/:

    art/cartoon/storybook/page<NN>.jpg
        storybook-review-07-edge-fill's ten square paintings (assets/page<NN>-portrait@3x.png, the approved
        centre-safe crop), 840 pixels (280 points at 3 a point), JPEG: opaque, the soft watercolour edge comes
        from the mask below, so one mask serves every page and both layouts (`StorybookView`).
    art/cartoon/storybook/edge_mask.png
        The package's "a-watercolour" edge (edges/a-watercolour-alpha.png) as an alpha-only PNG, stretched over
        whatever box the painting fills (square upright, the left leaf on its side).
    art/cartoon/storybook/single_page.png, open_book.png
        The book's frames (book/single-page.png upright, book/open-book.png on its side), scaled so the package's
        nine-slice caps (80 source pixels drawn as 30, `nine` in its prepare.py) are 30 pixels here: drawn at
        3 pixels a point with 10-point cap insets, they match the mock-ups.
    art/cartoon/storybook/close.png, previous.png, next.png
        storybook-controls-05's incised close (22 points) and the ribbon arrows (38 points), as delivered @3x.
    art/cartoon/home/corner_<settings|book|language>[_pressed].png
        The home screen's corner buttons, 60-point canvases (a 52-point rim) at 3 pixels a point: Settings from
        review-03-designer2-two-controls (the corrected cog), How to play and Language from review-01-corner-controls.
"""

import os
import shutil

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKAGE = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-home-corner-storybook-20261207")
BOOK = os.path.join(PACKAGE, "storybook-review-07-edge-fill")
CONTROLS = os.path.join(PACKAGE, "storybook-controls-05")
OUT = os.path.join(ROOT, "art", "cartoon", "storybook")
HOME_OUT = os.path.join(ROOT, "art", "cartoon", "home")

PAGES = 10
PAGE_PIXELS = 840
#: The package's nine-slice: 80 source pixels drawn 30 wide.
SOURCE_CAP, DRAWN_CAP = 80, 30
CORNERS = {
    "settings": os.path.join(PACKAGE, "review-03-designer2-two-controls", "icons", "settings-{}@3x.png"),
    "book": os.path.join(PACKAGE, "review-01-corner-controls", "icons", "how-to-play-{}@3x.png"),
    "language": os.path.join(PACKAGE, "review-01-corner-controls", "icons", "language-{}@3x.png"),
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for page in range(PAGES):
        im = Image.open(os.path.join(BOOK, "assets", f"page{page:02}-portrait@3x.png")).convert("RGB")
        im = im.resize((PAGE_PIXELS, PAGE_PIXELS), Image.Resampling.LANCZOS)
        im.save(os.path.join(OUT, f"page{page:02}.jpg"), quality=86, optimize=True, progressive=True)

    mask = Image.open(os.path.join(BOOK, "edges", "a-watercolour-alpha.png")).convert("L")
    mask = mask.resize((500, 500), Image.Resampling.LANCZOS)
    alpha = Image.new("LA", mask.size, 0)
    alpha.putalpha(mask)
    alpha.save(os.path.join(OUT, "edge_mask.png"), optimize=True)

    scale = DRAWN_CAP / SOURCE_CAP
    for source, name in [("single-page.png", "single_page.png"), ("open-book.png", "open_book.png")]:
        im = Image.open(os.path.join(BOOK, "book", source)).convert("RGBA")
        im = im.resize((round(im.width * scale), round(im.height * scale)), Image.Resampling.LANCZOS)
        im.save(os.path.join(OUT, name), optimize=True)

    for source, name in [("close-incised", "close"), ("previous-ribbon", "previous"), ("next-ribbon", "next")]:
        shutil.copyfile(os.path.join(CONTROLS, f"{source}@3x.png"), os.path.join(OUT, f"{name}.png"))

    for name, pattern in CORNERS.items():
        for state, suffix in [("normal", ""), ("pressed", "_pressed")]:
            im = Image.open(pattern.format(state))
            assert im.size == (180, 180), (name, state, im.size)
            im.save(os.path.join(HOME_OUT, f"corner_{name}{suffix}.png"), optimize=True)

    total = sum(os.path.getsize(os.path.join(d, f)) for d in (OUT,) for f in os.listdir(d))
    print(f"storybook: {len(os.listdir(OUT))} files, {total / 1e6:.1f} MB; corner buttons: {len(CORNERS) * 2}")


if __name__ == "__main__":
    main()
