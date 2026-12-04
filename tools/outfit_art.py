#!/usr/bin/env python3
"""Hero outfits (items.json `outfit`): curated whole-hero sheets, brought into art/outfits/.

An outfit is body wear in the armour slot drawn as one complete 64-pixel sheet per outfit, race (human,
elf) and hair length (short, long), 48 pixels painted standing (feet at (32, 61), `ChibiMotion.anchor`):
idle 4 columns, walk 8, battle-ready 6, rows N, NE, E, SE, S, SW, W, NW, with `idle_shut` (baked shut
eyes) for the blink, and white skin and hair masks and a red (main cloth) / green (trim) dye mask for
every sheet. The game recolours them (`OutfitArt`): skin and hair by exact source-colour lookups on
their masks only, an outfit's dyes on its dye mask only. `starter` (prefix c) has no item: it's the hero
with nothing worn. The weapon anchors are kept but not used yet (2026-12-04: no weapon in hand on the
48-pixel sheets until that's designed).

    python3 tools/outfit_art.py import <review package>…  # copy cleared packages into art/outfits/
                                                          # (one with every outfit, or one per outfit)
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
PREFIXES = {"traveller": "a", "steel": "b", "starter": "c"}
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


KEYS = {"traveller": "outfit_a", "steel": "outfit_b", "starter": "outfit_c"}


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


def cadence(package: pathlib.Path) -> dict | None:
    """The sheets' own beat where the package's manifest gives one (the 48-pixel sheets: idle 900 ms), as
    OutfitArt's `cadence`; their columns are already in play order (`sourceSlots`)."""
    path = package / "manifest.json"
    if not path.exists():
        return None
    timings = json.loads(path.read_text()).get("timingsMS") or {}
    beat = {}
    for pose, key in (("idle", "idleMs"), ("walk", "walkMs")):
        frames = timings.get(pose) or []
        if frames and len(set(frames)) == 1:
            beat[key] = frames[0]
    return beat or None


def manifest(packages: dict, hair_tables: dict) -> dict:
    package = next(iter(packages.values()))
    proposals = package / "dye-window-default-proposals.json"
    pairs = json.loads(proposals.read_text())["suggestedDefaults"] if proposals.exists() else DYE_PAIRS
    return {
        "version": 2,
        "about": "Curated hero outfits (items.json `outfit`), tools/outfit_art.py. Sheets "
                 "native/<prefix>_<length>_<race>_<pose>.png, 64-pixel cells, rows N NE E SE S SW W NW, "
                 "feet at (32, 61); masks/<same>_{skin,hair,dye}.png. From "
                 + ", ".join(sorted({f"{p.parent.name}/{p.name}" for p in packages.values()})) + ".",
        "outfits": {name: {"prefix": PREFIXES[name], "hair": hair_tables.get(name, "hair-dyes"),
                           "dyes": gear_dyes(packages[name], name)}
                    | ({"cadence": cadence(packages[name])} if cadence(packages[name]) else {})
                    for name in packages},
        "races": list(RACES),
        "poses": POSES,
        # The saved hairstyles (content/appearance.json `styles`, and a race's own) by the hair length
        # the outfit sheets have: long hair falls past the shoulders.
        "styleLength": {
            "spiky": "short", "crop": "short", "swept": "short", "messy": "short", "bob": "short",
            "tousled": "short", "long": "long", "ponytail": "long", "shoulder": "long", "braids": "long",
        },
        "defaultLength": "short",
        # The HUD portrait's square (x, y, side) in a 64-pixel cell: the 48-pixel head, top of the hair (y 13)
        # to the chin (y 38), with a little shoulder.
        "portrait": [17, 12, 30],
        # Main and trim pairs the dye window offers first: two of one dye (or amber with golden) merge.
        "dyePairs": [[pair["main"], pair["trim"]] for pair in pairs],
    }


# The designer's contrasting main/trim pairs (2026-12-03 review: Snow White on Snow White, Midnight on
# Midnight and amber with golden merge).
DYE_PAIRS = [{"main": "azure_dye", "trim": "golden_dye"}, {"main": "crimson_dye", "trim": "snow_white_dye"},
             {"main": "midnight_dye", "trim": "golden_dye"}]


def import_package(*given: pathlib.Path) -> None:
    """Every outfit from the packages given: a package holds those whose dye lookups (gear-dye-colors.json
    `outfit_<prefix>`) it has; a later package's outfit replaces an earlier one's."""
    packages = {}
    for package in given:
        for part in ("native", "masks", "weapon-anchors.json", "skin.json", "hair-dyes.json", "gear-dye-colors.json"):
            if not (package / part).exists():
                sys.exit(f"{package}: missing {part}")
        held = json.loads((package / "gear-dye-colors.json").read_text())
        for name, key in KEYS.items():
            if key in held:
                packages[name] = package
    if not packages:
        sys.exit("no outfit in the packages given")
    skins = {json.dumps(json.loads((p / "skin.json").read_text())["sourceRGBToTargetBySaveID"], sort_keys=True) for p in packages.values()}
    if len(skins) != 1:
        sys.exit("the packages' skin tables differ: one skin.json serves every outfit")
    anchors, eyes = {}, {}
    for name, package in packages.items():
        prefix = PREFIXES[name]
        theirs = json.loads((package / "weapon-anchors.json").read_text())
        # The frames' eyes: eyes-frame-manifest.json (the 48-pixel packages), else eyes.json `frames`.
        framed = package / "eyes-frame-manifest.json"
        frames = json.loads((framed if framed.exists() else package / "eyes.json").read_text())["frames"]
        keys = [key for key in frame_keys() if key.startswith(prefix + "_")]
        missing = [key for key in keys if key not in theirs or key not in frames]
        if missing:
            sys.exit(f"{name}: {len(missing)} frames without an anchor or eyes, e.g. {missing[:3]}")
        anchors.update({key: value for key, value in theirs.items() if key.startswith(prefix + "_")})
        eyes.update({key: value for key, value in frames.items() if key.startswith(prefix + "_")})
    if OUT.exists():
        shutil.rmtree(OUT)
    (OUT / "native").mkdir(parents=True)
    (OUT / "masks").mkdir()
    for name, package in packages.items():
        for length in LENGTHS:
            for race in RACES:
                stem = f"{PREFIXES[name]}_{length}_{race}"
                for pose, columns in POSES.items():
                    names = [(f"native/{stem}_{pose}.png", "native")]
                    if pose == "idle":
                        names.append((f"native/{stem}_idle_shut.png", "native"))
                    names += [(f"masks/{stem}_{pose}_{kind}.png", "masks") for kind in ("skin", "hair", "dye")]
                    if pose == "idle":
                        # The shut-eye sheets' own masks: their lids are skin.
                        names += [(f"masks/{stem}_idle_shut_{kind}.png", "masks") for kind in ("skin", "hair", "dye")]
                    for file, folder in names:
                        source = package / file
                        if not source.is_file():
                            sys.exit(f"{source}: missing")
                        if png_size(source) != (64 * columns, 512):
                            sys.exit(f"{source}: {png_size(source)}, not {(64 * columns, 512)}")
                        shutil.copyfile(source, OUT / file)
    write_json(OUT / "weapon-anchors.json",
               {key: {"hand": value["hand"], "front": value["drawOrder"] == "front"} for key, value in anchors.items()})
    write_json(OUT / "eyes.json", {key: value["boxes"] for key, value in eyes.items()})
    write_json(OUT / "skin.json", json.loads(skins.pop()))
    # Each outfit's hair colours: one table for all where the packages agree, else each its own.
    tables = {name: json.loads((package / "hair-dyes.json").read_text()) for name, package in packages.items()}
    hair_tables = {}
    shared = next(iter(tables.values()))
    write_json(OUT / "hair-dyes.json", shared)
    for name, table in tables.items():
        if table != shared:
            write_json(OUT / f"hair-dyes-{PREFIXES[name]}.json", table)
            hair_tables[name] = f"hair-dyes-{PREFIXES[name]}"
    # An outfit's own hair colours where its sheets need them (a helmet's shade): hair-dyes-outfit-<prefix>.json.
    for name, package in packages.items():
        own = package / f"hair-dyes-outfit-{PREFIXES[name]}.json"
        if own.exists():
            write_json(OUT / f"hair-dyes-{PREFIXES[name]}.json", json.loads(own.read_text()))
            hair_tables[name] = f"hair-dyes-{PREFIXES[name]}"
    write_json(OUT / "outfits.json", manifest(packages, hair_tables))
    print(f"art/outfits: {sum(1 for _ in OUT.rglob('*.png'))} sheets and masks, outfits {sorted(packages)}")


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
    if len(sys.argv) >= 3 and sys.argv[1] == "import":
        import_package(*(pathlib.Path(arg).expanduser() for arg in sys.argv[2:]))
    elif len(sys.argv) == 2 and sys.argv[1] == "icons":
        icons()
    else:
        sys.exit(__doc__)
