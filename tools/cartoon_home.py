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
    art/cartoon/buttons/gel-blue-<state>-h<34|44|56>-plain.png
        Blue without its two painted sparkles, for the small buttons that aren't a screen's main choice
        (Jurgen, 2026-12-08: the stars only on the important buttons): each sparkle's pixels, and a little
        round them, filled across each row from the gel either side (`unsparkle`).
    art/cartoon/buttons/gel-brown-<state>-h<34|44|56>.png
        The plain blue recoloured to the HUD's warm brown, as the round HUD faces are (`cartoon_hud.warm`),
        for the HUD's action buttons (Talk to, Open, Pick up, Trade): the iOS App Designer, 2026-12-10,
        "round brown HUD buttons ... do not leave that button blue, and do not make it gold either".
        `--brown` makes only these, from the plain blue already in art/cartoon/buttons.
    art/cartoon/hud/chip_<coin|sun|moon|location_pin>.png
        The brown HUD chips' pictures (chip-icons review 01, Art Designer 2), 34 points tall at 3 pixels a
        point (`FairyHUD.chipIcon`): the gold coin with its star wherever gold is shown (Jurgen, 2026-12-08:
        "Check everywhere for consistency"), the sun and moon on the time chip, the pin on the map's.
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
CHIPS = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-home-hud-plan/chip-icons/review-01-designer2")
HUD_OUT = os.path.join(ROOT, "art", "cartoon", "hud")


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def checked(path, record):
    if sha(path) != record["sha256"]:
        raise SystemExit(f"{path}: SHA-256 differs from the manifest")
    size = Image.open(path).size
    if list(size) != list(record["pixels"]):
        raise SystemExit(f"{path}: {size} is not the manifest's {record['pixels']}")


def unsparkle(image):
    """The blue gel with its yellow sparkles painted out: every warm pixel inside the capsule, grown by a few
    pixels for the sparkle's outline and glow, filled row by row from the gel's own pixels either side."""
    import numpy as np
    from PIL import ImageFilter

    pixels = np.asarray(image.convert("RGBA")).astype(float)
    r, g, b, a = (pixels[..., i] for i in range(4))
    warm = (a > 200) & (r > b + 20) & (r > 90)
    reach = 2 * max(2, image.height // 34 + 1) + 1
    grown = np.asarray(Image.fromarray((warm * 255).astype("uint8")).filter(ImageFilter.MaxFilter(reach))) > 0
    # One sparkle in each half of the capsule.
    half = image.width // 2
    regions = []
    for lo, hi in ((0, half), (half, image.width)):
        rows, cols = np.nonzero(grown[:, lo:hi])
        if len(rows):
            regions.append((rows, cols + lo))
    out = pixels.copy()
    for rows, cols in regions:
        x0, x1 = cols.min() - 1, cols.max() + 1
        for y in range(rows.min(), rows.max() + 1):
            left, right = pixels[y, x0], pixels[y, x1]
            for x in range(x0 + 1, x1):
                t = (x - x0) / (x1 - x0)
                out[y, x] = left * (1 - t) + right * t
    return Image.fromarray(out.round().clip(0, 255).astype("uint8"), "RGBA")


def brown(caps):
    """gel-brown-* from gel-blue-*-plain (already written), recoloured by `cartoon_hud.warm`."""
    from cartoon_hud import warm
    for name in sorted(caps):
        if name.startswith("gel-blue-") and name.endswith("-plain"):
            out = name.replace("gel-blue-", "gel-brown-").removesuffix("-plain")
            warm(Image.open(os.path.join(BUTTON_OUT, name + ".png")).convert("RGBA")) \
                .save(os.path.join(BUTTON_OUT, out + ".png"), optimize=True)
            caps[out] = caps[name]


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
        if name.startswith("gel-blue-") and "disabled" not in name:
            unsparkle(Image.open(source)).save(os.path.join(BUTTON_OUT, name + "-plain.png"), optimize=True)
            caps[name + "-plain"] = caps[name]
    brown(caps)
    with open(os.path.join(BUTTON_OUT, "buttons.json"), "w") as out:
        json.dump(caps, out, indent=1, sort_keys=True)
        out.write("\n")
    chips = json.load(open(os.path.join(CHIPS, "manifest.json")))["assets"]
    for record in chips:
        source = os.path.join(CHIPS, record["file"])
        checked(source, record)
        Image.open(source).save(os.path.join(HUD_OUT, f"chip_{record['name']}.png"), optimize=True)
    print(f"home: 2 backgrounds; buttons: {len(caps)} gel capsules; chips: {len(chips)}")


if __name__ == "__main__":
    import sys
    if "--brown" in sys.argv:
        path = os.path.join(BUTTON_OUT, "buttons.json")
        caps = json.load(open(path))
        brown(caps)
        with open(path, "w") as out:
            json.dump(caps, out, indent=1, sort_keys=True)
            out.write("\n")
        print("buttons: brown gels from the plain blue")
    else:
        main()
