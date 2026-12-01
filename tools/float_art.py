#!/usr/bin/env python3
"""What floats on a land's lakes, rivers and ponds (the user, 2026-11-25, after ZeFrost's pond: "Our lakes,
rivers and ponds should also have the floating petals, moving a bit up and down slowly so it looks like it's
floating on water, and it should have the white line underneath"), and that white line itself.

Floating things, drawn by hand pixel by pixel (too small for pixel_kit's finish, as the critters are), each on
a 32-pixel canvas like the lily pad's, in the middle of it:
  float_petals        three or four pink petals drifting apart
  float_petals_white  the same in cream
  float_blossom       one small five-petalled flower, a yellow eye
  float_leaf          a small round leaf, a notch cut in it
Each lit from the top left, outlined in a deep shade of its own colour.

And for everything that sits in the water (those, the lily pad and the shallows' rocks), `rim_<id>`: the pale
line where the water meets it, one pixel round the lower half of its outline, on a canvas the same size, so the
game lays it at the same spot and anchor (`LandStage.placeFloaters`, `addScenery`). The thing bobs a pixel over
it; the line stays on the water.

    python3 tools/float_art.py              # writes art/sprites/float_*.png and rim_*.png
    python3 tools/float_art.py --sheet out.png

Needs pillow + numpy.
"""
import pathlib
import sys

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPR = ROOT / "art" / "sprites"
SIZE = 32


FLOATS = ("float_petals", "float_petals_white", "float_blossom", "float_leaf")
PICKED = ROOT / "art-variants" / "floaters"


def canvas():
    return np.zeros((SIZE, SIZE, 4), np.uint8)


# What else sits in the water and gets a line where it meets it.
RIMMED = ["lily_pad", "water_rock", "water_rock_2", "water_rock_3", "water_rock_4"]
RIM = (240, 250, 248)


def rim(img):
    """The water's pale line round the lower part of `img`'s outline: the pixels just outside it, below
    the top third of what's drawn, a little out past its sides."""
    a = img[..., 3] > 0
    if not a.any():
        return np.zeros_like(img)
    rows = np.nonzero(a.any(axis=1))[0]
    top, bottom = rows.min(), rows.max()
    cut = top + (bottom - top) * 0.45
    ring = np.zeros_like(a)
    for dy, dx in ((1, 0), (0, 1), (0, -1), (1, 1), (1, -1)):
        ring |= np.roll(np.roll(a, dy, 0), dx, 1)
    ring &= ~a
    # As big as what it rims (the lily pad is 24 since 2026-12-01; the floats 32).
    out = np.zeros_like(img)
    for y, x in zip(*np.nonzero(ring)):
        if y >= cut:
            out[y, x] = (*RIM, 200)
    return out


def main(argv):
    made = {name: Image.open(PICKED / f"{name}.png").convert("RGBA") for name in FLOATS}
    for name, img in made.items():
        img.save(SPR / f"{name}.png")
    rims = {}
    for name in list(FLOATS) + RIMMED:
        path = SPR / f"{name}.png"
        if not path.exists():
            continue
        src = np.asarray(Image.open(path).convert("RGBA"))
        rims[name] = Image.fromarray(rim(src), "RGBA")
        output = SPR / f"rim_{name}.png"
        if output.exists():
            with Image.open(output) as current:
                if current.size == rims[name].size and current.convert("RGBA").tobytes() == rims[name].tobytes():
                    continue
        rims[name].save(output)
    print(f"wrote {len(made)} floating things and {len(rims)} waterlines")
    if argv[:1] == ["--sheet"]:
        names = list(rims)
        sheet = Image.new("RGBA", (len(names) * 34, 34), (74, 150, 170, 255))
        for k, name in enumerate(names):
            sheet.alpha_composite(rims[name], (k * 34 + 1, 1))
            sheet.alpha_composite(Image.open(SPR / f"{name}.png").convert("RGBA").resize((SIZE, SIZE), Image.NEAREST), (k * 34 + 1, 0))
        sheet.resize((sheet.width * 6, sheet.height * 6), Image.NEAREST).save(argv[1])
        print(argv[1])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
