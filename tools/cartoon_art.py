#!/usr/bin/env python3
"""The cartoon hero (docs/ai-sprite-test/cartoon-hero): an approved package of standing sheets brought into
art/outfits/ as an outfit OutfitArt can draw, 3 pixels a point (a 192-pixel cell shown as 64 points, the hero
144 pixels = 48 points, feet at (96, 183), the same anchor as the 64-pixel sheets' (32, 61)).

    python3 tools/cartoon_art.py import ~/OpenBot/Shared/Art/cartoon-starter-20261205/revision-3

The package's sheets are 1536 × 192, eight standing cells in a row (N NE E SE S SW W NW), with `_hair`, `_skin`
and `_dye` masks (hair and skin white, dye red for the main cloth and green for the trim, anti-aliased). They are
turned into one column of eight rows (`native/<prefix>_<length>_<race>_stand.png`, masks beside it), the layout
OutfitArt reads, and every pose is drawn from that one standing frame (`stand`) until the idle, walk and battle
frames are drawn. No pixel of the art is changed.

Recolouring is by tone, not exact colours (`tone`: the art is cel-shaded with anti-aliased edges): OutfitArt
places each masked pixel's luminance among the luminances of the colour table's own source shades (the base
colour the tables recolour from: ginger hair, fair skin, the starter's green tunic and gold clasps, the same
families the cartoon art is drawn in) and takes the colour between those shades' targets (art/outfits/
hair-dyes.json, skin.json, the dyes' targets), darker below the first and toward white above the last, so the
tone steps and the dark outline (outside the masks) stay and a dark cloth stays dark in any dye.

The outfit (`cartoon_starter`, prefix k) is shown only with the debug flag `cartoon` until the user picks the
cartoon set for play: nothing a player sees changes.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "art/outfits"
NAME = "cartoon_starter"
PREFIX = "k"
CELL = 192
HEADINGS = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]


def column(img):
    """A 1536 × 192 row of eight cells as a 192 × 1536 column, top to bottom in the same order."""
    out = Image.new("RGBA", (CELL, CELL * 8), (0, 0, 0, 0))
    for i in range(8):
        out.paste(img.crop((i * CELL, 0, (i + 1) * CELL, CELL)), (0, i * CELL))
    return out


def luminance(rgb):
    return (0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2]) / 255.0


def quantiles(values, n):
    if len(values) == 0:
        return []
    return [round(float(np.quantile(values, (i + 0.5) / n)), 4) for i in range(n)]


def ramp_size(table_values):
    return len(table_values)


def main(package):
    package = Path(package).expanduser()
    manifest = json.loads((OUT / "outfits.json").read_text())
    starter = manifest["outfits"]["starter"]
    hair_table = json.loads((OUT / "hair-dyes.json").read_text())
    skin_table = json.loads((OUT / "skin.json").read_text())
    sizes = {
        "hair": max(len(v) for v in hair_table.values()),
        "skin": max(len(v) for v in skin_table.values()),
        "main": len(starter["dyes"]["main"]["source"]),
        "trim": len(starter["dyes"]["trim"]["source"]),
    }
    samples = {k: [] for k in sizes}
    stems = []
    for sheet in sorted(package.glob("starter_*_*.png")):
        parts = sheet.stem.split("_")
        if len(parts) != 3:
            continue
        _, length, race = parts
        stem = f"{PREFIX}_{length}_{race}"
        base = Image.open(sheet).convert("RGBA")
        assert base.size == (CELL * 8, CELL), f"{sheet.name} is {base.size}, not {CELL * 8}×{CELL}"
        masks = {kind: Image.open(sheet.with_name(f"{sheet.stem}_{kind}.png")).convert("RGBA") for kind in ("skin", "hair", "dye")}
        column(base).save(OUT / "native" / f"{stem}_stand.png", optimize=True)
        for kind, mask in masks.items():
            assert mask.size == base.size, f"{sheet.stem}_{kind} is {mask.size}"
            column(mask).save(OUT / "masks" / f"{stem}_stand_{kind}.png", optimize=True)
        a = np.array(base).astype(np.float64)
        lum = luminance(a[..., :3])
        visible = a[..., 3] > 0
        m = {kind: np.array(mask) for kind, mask in masks.items()}
        skin = (m["skin"][..., 3] > 0) & visible
        hair = (m["hair"][..., 3] > 0) & visible & ~skin
        dye = (m["dye"][..., 3] > 0) & visible & ~skin & ~hair
        main = dye & (m["dye"][..., 0] >= m["dye"][..., 1])
        trim = dye & ~main
        for key, sel in (("skin", skin), ("hair", hair), ("main", main), ("trim", trim)):
            samples[key].append(lum[sel])
        stems.append(stem)
    assert stems, f"no starter_<length>_<race>.png sheets in {package}"
    tones = {k: quantiles(np.concatenate(v), sizes[k]) for k, v in samples.items()}
    manifest["outfits"][NAME] = {
        "prefix": PREFIX,
        "hair": starter["hair"],
        "dyes": starter["dyes"],
        "cell": CELL,
        "smooth": True,
        "stand": True,
        "tone": True,
        "cadence": {"columns": {"idle": 1, "walk": 1, "battle": 1}, "idleMs": 900, "walkMs": 83},
    }
    (OUT / "outfits.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    print("imported", ", ".join(stems), "(art tones under each mask, for reference:", json.dumps(tones) + ")")


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] != "import":
        sys.exit(__doc__)
    main(sys.argv[2])
