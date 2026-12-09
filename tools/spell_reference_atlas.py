#!/usr/bin/env python3
"""Pack the reference spells' strips (Fire Bolt, First Aid, Power Strike) into one small atlas per spell.

The designers' strips are 4 cells of 768 px per layer, six layers a spell: 54 MiB decoded each, against a
4 MB budget for a spell in battle. Their drawn detail is about 280 px a cell, so this shrinks every cell to
`--cell` px (the glow, a soft halo, to half that), trims each layer to the union of its cells' ink (one crop
for all four drawings, so they stay registered) and packs them on one sheet, with a JSON that records each
layer's crop inside its cell, its pivot, fps and loop, so the game puts each drawing exactly where the
untrimmed cell would have been (`ReferenceSpells`, PixelSpells.swift).

No art lives in the repo: the strips and the output stay in the private art folder, and a Debug launch
points the game at the output with TALES_OF_DORLUNE_SPELLREF=<dir>.

    python3 tools/spell_reference_atlas.py <spell revision dir>... --out <dir> [--cell 256]
"""
import argparse
import json
import os
import sys

from PIL import Image

LAYERS = ["charge", "projectile", "trail", "impact", "ground", "glow"]


def layer_cells(rev, spec, cell):
    strip = Image.open(os.path.join(rev, spec["file"])).convert("RGBA")
    cw, ch = spec["cell_px"]
    cells = []
    for i in spec.get("order", range(1, spec["cells"] + 1)):
        box = ((i - 1) * cw, 0, i * cw, ch)
        cells.append(strip.crop(box).resize((cell, cell), Image.LANCZOS))
    return cells


def union_bbox(cells, threshold=2):
    box = None
    for c in cells:
        a = c.getchannel("A").point(lambda v: 255 if v > threshold else 0)
        b = a.getbbox()
        if b is None:
            continue
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    if box is None:
        return (0, 0, 1, 1)
    pad = 1
    n = cells[0].size[0]
    return (max(0, box[0] - pad), max(0, box[1] - pad), min(n, box[2] + pad), min(n, box[3] + pad))


def pack(sizes, width):
    """Shelf packing; returns positions and the sheet's height."""
    order = sorted(range(len(sizes)), key=lambda i: -sizes[i][1])
    pos = [None] * len(sizes)
    x = y = shelf = 0
    for i in order:
        w, h = sizes[i]
        if x + w > width:
            x, y, shelf = 0, y + shelf + 2, 0
        pos[i] = (x, y)
        x += w + 2
        shelf = max(shelf, h)
    return pos, y + shelf


def build(rev, out, cell):
    manifest = json.load(open(os.path.join(rev, "animation.json")))
    skill = manifest["skill"]
    pieces, layers = [], {}
    for name in LAYERS:
        spec = manifest["layers"].get(name)
        if not spec:
            continue
        size = cell // 2 if name == "glow" else cell
        cells = layer_cells(rev, spec, size)
        box = union_bbox(cells)
        layers[name] = {
            "cell": size, "crop": list(box), "pivot": spec["pivot_normalized"], "fps": spec["fps"],
            "loop": bool(spec["loop"]), "blend": spec["blend"], "z": spec["z_relative"], "frames": [],
        }
        for c in cells:
            pieces.append((name, c.crop(box)))
    width = 1024
    pos, height = pack([p[1].size for p in pieces], width)
    sheet = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    for (name, img), (x, y) in zip(pieces, pos):
        sheet.paste(img, (x, y))
        layers[name]["frames"].append([x, y, img.size[0], img.size[1]])
    os.makedirs(out, exist_ok=True)
    sheet.save(os.path.join(out, f"{skill}.png"), optimize=True)
    info = {
        "skill": skill, "atlas": f"{skill}.png", "size": [width, height], "layers": layers,
        "presentation": manifest.get("presentation", {}), "reduce_motion": manifest.get("static_reduce_motion", {}),
        "source": os.path.relpath(rev, out), "decoded_bytes": width * height * 4,
    }
    if "projectile" in manifest["layers"]:
        p = manifest["layers"]["projectile"]
        info["tail_socket"] = p.get("tail_socket_normalized")
        info["heading_degrees"] = p.get("heading_degrees_clockwise")
    if "trail" in manifest["layers"]:
        info["trail_attachment"] = manifest["layers"]["trail"].get("attachment_normalized")
    json.dump(info, open(os.path.join(out, f"{skill}.json"), "w"), indent=1)
    return skill, width, height


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("revisions", nargs="+")
    ap.add_argument("--out", required=True)
    ap.add_argument("--cell", type=int, default=256)
    args = ap.parse_args()
    total = 0
    for rev in args.revisions:
        skill, w, h = build(rev, args.out, args.cell)
        b = w * h * 4
        total += b
        print(f"{skill}: {w}x{h}, {b / 1e6:.2f} MB decoded ({b / 2**20:.2f} MiB)")
    print(f"all three: {total / 1e6:.2f} MB decoded")


if __name__ == "__main__":
    sys.exit(main())
