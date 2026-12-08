#!/usr/bin/env python3
"""Art Designer 2's home screen and gel buttons, brought into the game (Jurgen, 2026-12-08: "We need the new
homescreen, buttons and HUD as well").

    python3 tools/cartoon_home.py

From the home production 12 package (Designer passed the background, logo, Start and composites; the button
look approved in production 04), each file checked against its manifest's SHA-256 and size:

    art/cartoon/home/home_portrait.jpg, home_landscape.jpg
        "A Sunlit Adventure Clearing", 440 x 956 and 956 x 440 points at 3 pixels a point, centred and
        filling the screen (`HomeBackdrop`). Opaque, so kept as JPEG (a quarter of the PNG's size).
    art/cartoon/buttons/gel-<colour>-<state>-h<34|44|56>.png
        The gel capsules, blue, gold, green and danger, normal and pressed, and the grey disabled, at the
        three heights; stretched across their middle, their ends (cap insets in buttons.json) kept whole
        (`GelButtonFace`).
"""

import hashlib
import json
import os

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKAGE = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-home-hud-plan/production-12-home")
BUTTONS = os.path.join(PACKAGE, "buttons", "production-04-buttons")
HOME_OUT = os.path.join(ROOT, "art", "cartoon", "home")
BUTTON_OUT = os.path.join(ROOT, "art", "cartoon", "buttons")


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def checked(path, record):
    if sha(path) != record["sha256"]:
        raise SystemExit(f"{path}: SHA-256 differs from the manifest")
    size = Image.open(path).size
    if list(size) != list(record["pixels"]):
        raise SystemExit(f"{path}: {size} is not the manifest's {record['pixels']}")


def main():
    os.makedirs(HOME_OUT, exist_ok=True)
    os.makedirs(BUTTON_OUT, exist_ok=True)
    records = {r["file"]: r for r in json.load(open(os.path.join(PACKAGE, "manifest.json")))["records"]}
    for name in ("portrait", "landscape"):
        source = os.path.join(PACKAGE, "assets", f"home-{name}@3x.png")
        checked(source, records[f"assets/home-{name}@3x.png"])
        Image.open(source).convert("RGB").save(os.path.join(HOME_OUT, f"home_{name}.jpg"), quality=88, optimize=True)

    listed = {r["file"]: r["sha256"] for r in json.load(open(os.path.join(PACKAGE, "FILE-LIST.json")))}
    caps = {}
    for record in json.load(open(os.path.join(BUTTONS, "manifest.json")))["records"]:
        source = os.path.join(BUTTONS, record["file"])
        if sha(source) != listed.get("buttons/production-04-buttons/" + record["file"]):
            raise SystemExit(f"{source}: SHA-256 differs from the manifest")
        name = record["name"].replace("@3x", "")
        Image.open(source).save(os.path.join(BUTTON_OUT, name + ".png"), optimize=True)
        caps[name] = {"height": record["height_pt"], "cap": record["cap_insets_px"][1] / 3,
                      "textCenterY": round(record["text_center_y_px"] / 3, 2)}
    with open(os.path.join(BUTTON_OUT, "buttons.json"), "w") as out:
        json.dump(caps, out, indent=1, sort_keys=True)
        out.write("\n")
    print(f"home: 2 backgrounds; buttons: {len(caps)} gel capsules")


if __name__ == "__main__":
    main()
