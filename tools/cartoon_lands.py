#!/usr/bin/env python3
"""The lands' cartoon buildings and props, brought into the cartoon world (art/cartoon/props).

    python3 tools/cartoon_lands.py

Reads the land deliveries whose stills the Designer passed (LANDS: Art Designer 1's batches in
~/OpenBot/Shared/Art/cartoon-lands-20261207, each a mapping.json and any revision-N/mapping.json over it, a
later revision's entry winning), checks each file's SHA-256 and that it is 3 pixels a point, and copies every
building and prop to art/cartoon/props/<id>.png, where `ArtLibrary.cartoonURL` finds it by its art id.
Ground tiles and fences aren't taken: nothing draws them in the cartoon world yet. The caves' mouths come from
CAVES (review-51: each mouth's ground anchor, and the shadow mask its raised arch casts, `LandStage.placeMouth`):
the slime's mouth has no mask yet, so it casts none.
What it copied, and from where, is art/cartoon/lands.json; a rerun first removes what the last one copied.
"""

import hashlib
import json
import os
import shutil
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANDS_DIR = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-lands-20261207")
# Stills accepted (OUTDOOR-CURRENT-STATUS.json `art_still_accepted`, 2026-12-08), and Ingothold Lake's four
# new assets (its `partial`). Sneezle Sands, Genie Desert and Smiling Forest join once the Designer passes them.
LANDS = [
    "review-40-pineapple-shore",
    "review-41-twilight-woods",
    "review-42-frog-swamp",
    "review-43-swan-lake",
    "review-44-lotus-land",
    "review-45-wolf-lair",
    "review-46-windswept-downs",
    "review-47-marionette-rise",
    "review-48-snow-white-forest",
    "review-49-moonwhisper",
    "review-50-ingothold-lake",
]
CAVES = os.path.join(LANDS_DIR, "review-51-cave-caster-masks")
KINDS = {"building", "prop", "tree", "bush", "scenery", "decoration"}
PROPS = os.path.join(ROOT, "art", "cartoon", "props")
RECORD = os.path.join(ROOT, "art", "cartoon", "lands.json")


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def entries(batch):
    """A batch's entries by id, each revision's over the one before."""
    folder = os.path.join(LANDS_DIR, batch)
    found = {}
    revisions = sorted((d for d in os.listdir(folder) if d.startswith("revision-")), key=lambda d: int(d.split("-")[1]))
    for sub in [""] + revisions:
        path = os.path.join(folder, sub, "mapping.json")
        if os.path.exists(path):
            for entry in json.load(open(path)):
                found[entry["id"]] = entry
    return found


def main():
    assets = json.load(open(os.path.join(ROOT, "art", "assets.json")))["assets"]
    kinds = {a["id"]: a.get("kind") for a in assets} if isinstance(assets, list) else {k: v.get("kind") for k, v in assets.items()}
    record = json.load(open(RECORD)) if os.path.exists(RECORD) else {}
    old = {**record.get("props", {}), **record.get("caves", {})}
    for art in old:
        path = os.path.join(PROPS, art + ".png")
        if os.path.exists(path):
            os.remove(path)
    taken, skipped, problems = {}, [], []
    for batch in LANDS:
        for art, entry in sorted(entries(batch).items()):
            kind = kinds.get(art)
            if kind not in KINDS or art.startswith(("tile_", "cave_mouth")):
                skipped.append(f"{batch}: {art} ({kind})")
                continue
            path = entry["path"]
            if not os.path.exists(path) or sha(path) != entry["sha256"]:
                problems.append(f"{batch}: {art}: missing or changed since its handoff")
                continue
            size = Image.open(path).size
            if list(size) != [p * 3 for p in entry["points"]]:
                problems.append(f"{batch}: {art}: {size} px is not 3 a point of {entry['points']}")
                continue
            if art in taken and taken[art]["sha256"] != entry["sha256"]:
                problems.append(f"{art}: drawn differently in {taken[art]['land']} and {batch}")
                continue
            if art not in old and os.path.exists(os.path.join(PROPS, art + ".png")):
                problems.append(f"{art}: art/cartoon/props already has it from elsewhere")
                continue
            taken[art] = {"land": batch, "kind": kind, "source": os.path.relpath(path, LANDS_DIR), "sha256": entry["sha256"],
                          "points": entry["points"]}
    caves = {}
    masks = {}
    for path in ["mapping.json", "revision-2-hollow/mapping.json"]:
        for entry in json.load(open(os.path.join(CAVES, path))):
            masks[entry["id"]] = entry
    for entry in json.load(open(os.path.join(CAVES, "anchor-review", "ground-anchors.json"))):
        mouth, art = entry["mouth"], entry["id"]
        if sha(mouth) != entry["mouth_sha256"] or list(Image.open(mouth).size) != entry["pixels"]:
            problems.append(f"{art}: its mouth changed since the anchors were measured")
            continue
        caves[art] = {"source": os.path.relpath(mouth, LANDS_DIR), "sha256": entry["mouth_sha256"],
                      "groundAnchor": entry["groundAnchor"]}
        mask = masks.get(art + "-shadow")
        if mask:
            if sha(mask["path"]) != mask["sha256"] or Image.open(mask["path"]).size != Image.open(mouth).size:
                problems.append(f"{art}: its shadow mask changed since its handoff or doesn't fit the mouth")
                continue
            caves[art + "-shadow"] = {"source": os.path.relpath(mask["path"], LANDS_DIR), "sha256": mask["sha256"],
                                      "groundAnchor": entry["groundAnchor"]}
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    for art, info in {**taken, **caves}.items():
        shutil.copyfile(os.path.join(LANDS_DIR, info["source"]), os.path.join(PROPS, art + ".png"))
    json.dump({"_about": "The lands' cartoon buildings and props in art/cartoon/props and where they came from "
                         "(tools/cartoon_lands.py).", "props": dict(sorted(taken.items())),
               "caves": dict(sorted(caves.items()))},
              open(RECORD, "w"), indent=1)
    print(f"{len(taken)} cartoon buildings and props from {len(LANDS)} lands, {len(caves)} cave mouths and masks; "
          f"not taken: {len(skipped)}")
    for line in skipped:
        print("  skipped", line)


if __name__ == "__main__":
    main()
