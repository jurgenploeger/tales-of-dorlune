#!/usr/bin/env python3
"""Hero outfits (items.json `outfit`): curated whole-hero sheets, brought into art/outfits/.

An outfit is body wear in the armour slot drawn as one complete 64-pixel sheet per outfit, race (human,
elf) and hair length (short, long), at NPC size (36 pixels painted, feet at (32, 61), `ChibiMotion.anchor`):
idle 4 columns, walk 8, battle-ready 6, rows N, NE, E, SE, S, SW, W, NW, with `idle_shut` (baked shut
eyes) for the blink, and white skin and hair masks and a red (main cloth) / green (trim) dye mask for
every sheet. The game recolours them (`OutfitArt`): skin and hair by exact source-colour lookups on
their masks only, an outfit's dyes on its dye mask only, and lays the weapon in hand at the frame's hand
(`weapon-anchors.json`, in front of or behind the body per frame). Nothing else is drawn over them.

    python3 tools/outfit_art.py import <review package>   # copy a cleared package into art/outfits/
    python3 tools/outfit_art.py icons                     # the outfits' item icons (art/assets.json derive)

The package is the designer's review folder (native/, masks/ with the shut-eye masks, weapon-anchors.json,
eyes.json, skin.json, hair-dyes.json, gear-dye-colors.json; optionally hair-dyes-outfit-<prefix>.json and
dye-window-default-proposals.json). `import` checks every sheet's size and that every frame has an anchor
and eyes (or a skip), minifies the JSON, and writes `outfits.json` with each outfit's exact dye lookups.
"""

import json
import pathlib
import shutil
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "art" / "outfits"
PREFIXES = {"traveller": "a", "steel": "b"}
RACES = ("human", "elf")
LENGTHS = ("short", "long")
POSES = {"idle": 4, "walk": 8, "battle": 6}
HEADINGS = ("N", "NE", "E", "SE", "S", "SW", "W", "NW")


def png_size(path: pathlib.Path) -> tuple[int, int]:
    data = path.read_bytes()[:24]
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        sys.exit(f"{path}: not a PNG")
    return struct.unpack(">II", data[16:24])


def stems():
    for prefix in PREFIXES.values():
        for length in LENGTHS:
            for race in RACES:
                yield f"{prefix}_{length}_{race}"


def frame_keys():
    for stem in stems():
        for pose, columns in POSES.items():
            for heading in HEADINGS:
                for column in range(columns):
                    yield f"{stem}_{pose}_{heading}_{column}"


KEYS = {"traveller": "outfit_a", "steel": "outfit_b"}


def gear_dyes(package: pathlib.Path, name: str) -> dict:
    """An outfit's exact dye lookups (the package's gear-dye-colors.json, the runtime's own shape: per
    channel four source shades and each dye's four, in order), as {main|trim: {source, targets}}."""
    table = json.loads((package / "gear-dye-colors.json").read_text())[KEYS[name]]
    items = json.loads((ROOT / "content" / "items.json").read_text())["items"]
    dyes = {item["id"] for item in items if item.get("dye")}
    result = {}
    for channel in ("main", "trim"):
        entry = table[channel]
        source = entry["source"]
        targets = entry["destinations"]
        if set(targets) != dyes:
            sys.exit(f"{name} {channel}: dyes {sorted(set(targets) ^ dyes)} differ from items.json")
        for dye_id, colours in targets.items():
            if len(colours) != len(source):
                sys.exit(f"{name} {channel} {dye_id}: {len(colours)} shades for {len(source)}")
        result[channel] = {"source": source, "targets": targets}
    return result


def write_json(path: pathlib.Path, data) -> None:
    path.write_text(json.dumps(data, separators=(",", ":"), sort_keys=True) + "\n")


def manifest(package: pathlib.Path, hair_tables: dict) -> dict:
    proposals = package / "dye-window-default-proposals.json"
    pairs = json.loads(proposals.read_text())["suggestedDefaults"] if proposals.exists() else DYE_PAIRS
    return {
        "version": 2,
        "about": "Curated hero outfits (items.json `outfit`), tools/outfit_art.py. Sheets "
                 "native/<prefix>_<length>_<race>_<pose>.png, 64-pixel cells, rows N NE E SE S SW W NW, "
                 "feet at (32, 61); masks/<same>_{skin,hair,dye}.png. From the 2026-12-03 pilot: "
                 f"{package.name}.",
        "outfits": {name: {"prefix": prefix, "hair": hair_tables.get(name, "hair-dyes"), "dyes": gear_dyes(package, name)}
                    for name, prefix in PREFIXES.items()},
        "races": list(RACES),
        "poses": POSES,
        # The saved hairstyles (content/appearance.json `styles`, and a race's own) by the hair length
        # the outfit sheets have: long hair falls past the shoulders.
        "styleLength": {
            "spiky": "short", "crop": "short", "swept": "short", "messy": "short", "bob": "short",
            "tousled": "short", "long": "long", "ponytail": "long", "shoulder": "long", "braids": "long",
        },
        "defaultLength": "short",
        # The HUD portrait's square (x, y, side) in a 64-pixel cell, as the town chibi heroes'.
        "portrait": [17, 19, 30],
        # Main and trim pairs the dye window offers first: two of one dye (or amber with golden) merge.
        "dyePairs": [[pair["main"], pair["trim"]] for pair in pairs],
    }


# The designer's contrasting main/trim pairs (2026-12-03 review: Snow White on Snow White, Midnight on
# Midnight and amber with golden merge).
DYE_PAIRS = [{"main": "azure_dye", "trim": "golden_dye"}, {"main": "crimson_dye", "trim": "snow_white_dye"},
             {"main": "midnight_dye", "trim": "golden_dye"}]


def import_package(package: pathlib.Path) -> None:
    for part in ("native", "masks", "weapon-anchors.json", "eyes.json", "skin.json", "hair-dyes.json", "gear-dye-colors.json"):
        if not (package / part).exists():
            sys.exit(f"{package}: missing {part}")
    anchors = json.loads((package / "weapon-anchors.json").read_text())
    eyes = json.loads((package / "eyes.json").read_text())["frames"]
    missing = [key for key in frame_keys() if key not in anchors or key not in eyes]
    if missing:
        sys.exit(f"{len(missing)} frames without an anchor or eyes, e.g. {missing[:3]}")
    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / "native").mkdir(parents=True)
    (OUT / "masks").mkdir()
    for stem in stems():
        for pose, columns in POSES.items():
            names = [(f"native/{stem}_{pose}.png", "native")]
            if pose == "idle":
                names.append((f"native/{stem}_idle_shut.png", "native"))
            names += [(f"masks/{stem}_{pose}_{kind}.png", "masks") for kind in ("skin", "hair", "dye")]
            if pose == "idle":
                # The shut-eye sheets' own masks: their lids are skin.
                names += [(f"masks/{stem}_idle_shut_{kind}.png", "masks") for kind in ("skin", "hair", "dye")]
            for name, folder in names:
                source = package / name
                if not source.is_file():
                    sys.exit(f"{source}: missing")
                if png_size(source) != (64 * columns, 512):
                    sys.exit(f"{source}: {png_size(source)}, not {(64 * columns, 512)}")
                shutil.copyfile(source, OUT / name)
    write_json(OUT / "weapon-anchors.json",
               {key: {"hand": value["hand"], "front": value["drawOrder"] == "front"} for key, value in anchors.items()})
    write_json(OUT / "eyes.json", {key: value["boxes"] for key, value in eyes.items()})
    skin = json.loads((package / "skin.json").read_text())
    write_json(OUT / "skin.json", skin["sourceRGBToTargetBySaveID"])
    write_json(OUT / "hair-dyes.json", json.loads((package / "hair-dyes.json").read_text()))
    # An outfit's own hair colours where its sheets need them (a helmet's shade): hair-dyes-outfit-<prefix>.json.
    hair_tables = {}
    for name, prefix in PREFIXES.items():
        own = package / f"hair-dyes-outfit-{prefix}.json"
        if own.exists():
            write_json(OUT / f"hair-dyes-{prefix}.json", json.loads(own.read_text()))
            hair_tables[name] = f"hair-dyes-{prefix}"
    write_json(OUT / "outfits.json", manifest(package, hair_tables))
    print(f"art/outfits: {sum(1 for _ in OUT.rglob('*.png'))} sheets and masks")


def icons() -> None:
    """Each outfit's icon is a palette swap of a shipped icon (art/assets.json `derive`), written as its
    own PNG the way the game recolours a derive (Recolor, mirrored by tools/palette_preview.py)."""
    import numpy as np
    from PIL import Image
    sys.path.insert(0, str(ROOT / "tools"))
    from palette_preview import recolor
    assets = json.loads((ROOT / "art" / "assets.json").read_text())["assets"]
    for asset in assets:
        if not asset["id"].startswith("item_outfit_"):
            continue
        derive = asset["derive"]
        base = np.asarray(Image.open(ROOT / "art" / "sprites" / f"{derive['from']}.png").convert("RGBA")).astype(float) / 255
        swapped = np.clip(recolor(base, derive["recolor"]), 0, 1)
        swapped[..., 3] = base[..., 3]
        Image.fromarray((swapped * 255).round().astype(np.uint8), "RGBA").save(ROOT / "art" / "sprites" / f"{asset['id']}.png")
        print(f"art/sprites/{asset['id']}.png")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "import":
        import_package(pathlib.Path(sys.argv[2]).expanduser())
    elif len(sys.argv) == 2 and sys.argv[1] == "icons":
        icons()
    else:
        sys.exit(__doc__)
