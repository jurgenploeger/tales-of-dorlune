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
Meadowbrook's own kit (KIT: the starting land's selected stills, world-review/selected-static-assets.json) comes
the same way, all but what's on hold (HELD). A land can have its own twin of a shared building or prop (TWINS:
Ingothold's underground houses, forge and carts for the desert town's, Designer 2's batches 5 and 6), drawn there
in its place in the cartoon world (`ArtLibrary.cartoonTwin`); the forge's static mouth is laid into its shell here.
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
    # Jurgen, 2026-12-08: "include all the buildings, NPC and scenery in the newest release": the other lands
    # whose stills passed (DELIVERY-*.json, FIVE-LAND-RECONCILIATION.json, review-29/32 READMEs).
    "review-04-shiverdell-ground-trees",
    "review-05-shiverdell-buildings-props",
    "review-07-starfall-ground-trees",
    "review-08-starfall-buildings",
    "review-09-starfall-props-cave",
    "review-10-emerald-road",
    "review-11-hidden-steppe",
    "review-12-dozywick",
    "review-13-briarmere",
    "review-26-designer2-genie-ground-trees",
    "review-27-designer2-genie-buildings",
    "review-31-designer2-smiling-buildings",
]
# Revisions that are alternates on trial, not the passed set.
SKIP_REVISIONS = ("path-alternates",)
CAVES = os.path.join(LANDS_DIR, "review-51-cave-caster-masks")
KIT = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-props-20261205/world-review/selected-static-assets.json")
# Wearable-art pause (WEARABLE-ART-PAUSE.md): the armour and weapon shops wait.
HELD = {"armour_shop", "weapon_shop"}
# Buildings whose camera-angle revisions in the kit came out narrower (Jurgen, 2026-12-10: a regression): their
# first exports, as drawn before the camera fixes, win over the kit's pick.
FIRST_RENDERS = os.path.expanduser("~/OpenBot/Shared/Art/building-narrow-redraws-20261210/designer2/review-01/RESTORE-FIRST-RENDERS.json")
INGOTHOLD = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-ingothold-underground-20261208/designer2")
# Each land's twins: its art id for the shared one, and the delivery it's drawn from (batch, manifest name).
TWINS = {
    "goldburg": {
        "inn_red": ("ingothold_inn_red", "batch-05-buildings/revision-1", "inn_red"),
        "inn": ("ingothold_inn_red", "batch-05-buildings/revision-1", "inn_red"),
        "bank": ("ingothold_bank", "batch-05-buildings/revision-1", "bank"),
        "assay_office": ("ingothold_assay_office", "batch-05-buildings/revision-1", "assay_office"),
        "miners_lodge": ("ingothold_miners_lodge", "batch-05-buildings/revision-1", "miners_lodge"),
        "blacksmith": ("ingothold_forge", "batch-05-buildings/revision-1", "forge_shell"),
        # The desert and starting-land houses become carved-rock dwellings (ios-layout-note.md), two kinds in turn.
        **{house: ("ingothold_dwelling_gable", "batch-05-buildings/revision-1", "dwelling_gable")
           for house in ["stone_hut", "dome_house", "house", "mushroom_house", "stone_townhouse", "timber_house"]},
        **{house: ("ingothold_dwelling_lean_to", "batch-05-buildings/revision-1", "dwelling_lean_to")
           for house in ["adobe_house", "sandstone_house", "house_purple", "mushroom_house_gold", "round_cottage",
                         "tea_house"]},
        "mine_cart": ("ingothold_cart_loaded", "batch-06-work-props", "cart_loaded"),
        "barrels": ("ingothold_barrels_pair", "batch-06-work-props", "barrels_pair"),
    },
}
KINDS = {"building", "prop", "tree", "bush", "scenery", "decoration"}
PROPS = os.path.join(ROOT, "art", "cartoon", "props")
RECORD = os.path.join(ROOT, "art", "cartoon", "lands.json")


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def entries(batch):
    """A batch's entries by id, each revision's over the one before."""
    folder = os.path.join(LANDS_DIR, batch)
    found = {}
    revisions = sorted((d for d in os.listdir(folder) if d.startswith("revision-") and not d.endswith(SKIP_REVISIONS)), key=lambda d: int(d.split("-")[1]))
    for sub in [""] + revisions:
        path = os.path.join(folder, sub, "mapping.json")
        if os.path.exists(path):
            data = json.load(open(path))
            # Most are a list of entries; a few a table by id.
            for entry in (data if isinstance(data, list) else [{"id": k, **v} for k, v in data.items()]):
                found[entry["id"]] = entry
    return found


def reuses(batch):
    """What a land reuses from another batch (the shared kit's boulder, brazier, statue..., Sneezle's shacks and palms
    for Pineapple Shore), copied into its batch and passed with it (reuse-mapping.json)."""
    path = os.path.join(LANDS_DIR, batch, "reuse-mapping.json")
    if not os.path.exists(path):
        return []
    return [dict(e, points=[p // 3 for p in e["pixels"]]) for e in json.load(open(path))
            if isinstance(e, dict) and e.get("id") and e.get("pixels") and e.get("path")]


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
    first = {e["id"]: e for e in json.load(open(FIRST_RENDERS))}
    for entry in json.load(open(KIT)):
        if entry["asset"] in first:
            e = first[entry["asset"]]
            entry = dict(entry, path=e["first_export"], sha256=e["first_export_sha256"],
                         size=list(Image.open(e["first_export"]).size))
        art, path = entry["asset"], entry["path"]
        kind = kinds.get(art)
        if art in HELD or kind not in KINDS:
            skipped.append(f"Meadowbrook kit: {art} ({'held' if art in HELD else kind})")
            continue
        if not os.path.exists(path) or sha(path) != entry["sha256"] or list(Image.open(path).size) != entry["size"]:
            problems.append(f"Meadowbrook kit: {art}: missing or changed since its selection")
            continue
        if art in taken:
            skipped.append(f"Meadowbrook kit: {art} (a land's own drawing already)")
            continue
        if art not in old and os.path.exists(os.path.join(PROPS, art + ".png")):
            problems.append(f"{art}: art/cartoon/props already has it from elsewhere")
            continue
        taken[art] = {"land": "meadowbrook-kit", "kind": kind, "source": os.path.relpath(path, LANDS_DIR), "sha256": entry["sha256"]}
    # Reused art comes last: a land's own drawing and the kit's win; one that doesn't fit is left out, not a problem.
    for batch in LANDS:
        for entry in reuses(batch):
            art, path = entry["id"], entry["path"]
            # Terrain adapters (terraces, waterfalls, fences) and the quests' town gate wait for their own wiring.
            if kinds.get(art) not in KINDS or art.startswith(("tile_", "cave_mouth", "cliff_fall", "terrace_")) \
                    or art in ("fence", "town_gate") or art in taken or art in HELD:
                continue
            if art not in old and os.path.exists(os.path.join(PROPS, art + ".png")):
                continue
            if not os.path.exists(path) or sha(path) != entry["sha256"] or any(p % 3 for p in entry["pixels"]) \
                    or list(Image.open(path).size) != entry["pixels"]:
                skipped.append(f"{batch}: reused {art} (missing, changed or not 3 a point)")
                continue
            taken[art] = {"land": batch, "kind": kinds[art], "source": os.path.relpath(path, LANDS_DIR),
                          "sha256": entry["sha256"], "points": entry["points"], "reused": True}
    twins, twin_art = {}, {}
    for land, table in TWINS.items():
        for shared, (art, batch, name) in table.items():
            if kinds.get(shared) not in KINDS or kinds.get(art) not in KINDS:
                problems.append(f"{land}: {shared} → {art}: both need an art id in art/assets.json")
                continue
            twins.setdefault(land, {})[shared] = art
            if art in twin_art:
                continue
            manifest = json.load(open(os.path.join(INGOTHOLD, batch, "manifest.json")))
            entry = next(a for a in manifest["assets"] if a["name"] == name)
            path = os.path.join(INGOTHOLD, batch, entry["file"])
            if sha(path) != entry["sha256"] or list(Image.open(path).size) != entry["pixels"]:
                problems.append(f"{land}: {art}: changed since its handoff")
                continue
            info = {"land": land, "kind": kinds[art], "source": os.path.relpath(path, LANDS_DIR), "sha256": entry["sha256"]}
            overlay = manifest.get("forge_overlay")
            if name == "forge_shell" and overlay:
                mouth = os.path.join(INGOTHOLD, batch, overlay["file"])
                info["mouth"] = {"source": os.path.relpath(mouth, LANDS_DIR), "sha256": sha(mouth)}
            twin_art[art] = info
    if problems:
        print("\n".join(problems))
        sys.exit(1)
    old_twins = record.get("twinArt", {})
    for art in old_twins:
        if os.path.exists(os.path.join(PROPS, art + ".png")):
            os.remove(os.path.join(PROPS, art + ".png"))
    for art, info in {**taken, **caves}.items():
        shutil.copyfile(os.path.join(LANDS_DIR, info["source"]), os.path.join(PROPS, art + ".png"))
    for art, info in twin_art.items():
        if "mouth" in info:
            # The static mouth on its own canvas, the same size as the shell's: laid over it (shell, then mouth).
            shell = Image.open(os.path.join(LANDS_DIR, info["source"])).convert("RGBA")
            shell.alpha_composite(Image.open(os.path.join(LANDS_DIR, info["mouth"]["source"])).convert("RGBA"))
            shell.save(os.path.join(PROPS, art + ".png"), optimize=True)
        else:
            shutil.copyfile(os.path.join(LANDS_DIR, info["source"]), os.path.join(PROPS, art + ".png"))
    json.dump({"_about": "The lands' cartoon buildings and props in art/cartoon/props and where they came from "
                         "(tools/cartoon_lands.py).", "props": dict(sorted(taken.items())),
               "caves": dict(sorted(caves.items())), "twins": twins, "twinArt": dict(sorted(twin_art.items()))},
              open(RECORD, "w"), indent=1)
    # The buildings drawn at the hero's size, re-cut finer over what was just copied (art/cartoon/building-scale.json).
    import cartoon_building_scale
    cartoon_building_scale.main()
    # Gumdrop Peaks' props, each sized to the hero from its master (tools/cartoon_gumdrop.py).
    import cartoon_gumdrop
    cartoon_gumdrop.main()
    print(f"{len(taken)} cartoon buildings and props from {len(LANDS)} lands, {len(caves)} cave mouths and masks; "
          f"{len(twin_art)} twins for {len(twins)} land; not taken: {len(skipped)}")
    for line in skipped:
        print("  skipped", line)


if __name__ == "__main__":
    main()
