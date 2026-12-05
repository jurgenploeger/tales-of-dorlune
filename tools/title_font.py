#!/usr/bin/env python3
"""The game's title face since 0.9.306 (the user, 2026-12-05: "implement the new look from the relaunch
page", direction B, docs/ai-sprite-test/hud-b): Fredoka (The Fredoka Project Authors, SIL Open Font
License, no reserved name; `tools/fonts/FredokaVariable.ttf` and `Fredoka-OFL.txt`, version 2.001), the
closest open rounded display face to the relaunch page's, cut to one static instance at weight 640 and
normal width, named Dorlune Title so it's never mistaken for Fredoka's own:
- `DorluneTitle-SemiBold`: window titles, tabs, section titles, banners, level badges (`HUDStyle.title`).
Labels and body text stay in Allo Dorlune (`tools/allo_font.py`). Latin only: other scripts fall back
to the system's font.

    python3 tools/title_font.py        # → TalesOfDorlune/Resources/Fonts/DorluneTitle-SemiBold.ttf

Needs fonttools.
"""
import pathlib
import shutil

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCE = ROOT / "tools" / "fonts" / "FredokaVariable.ttf"
OUT = ROOT / "TalesOfDorlune" / "Resources" / "Fonts"
FAMILY = "Dorlune Title"
STYLE = "SemiBold"
WEIGHT = 640


def main():
    postscript = f"DorluneTitle-{STYLE}"
    font = instancer.instantiateVariableFont(TTFont(SOURCE), {"wght": WEIGHT, "wdth": 100}, updateFontNames=False)
    names = font["name"]
    for record in list(names.names):
        if record.nameID in (1, 2, 3, 4, 6, 16, 17, 25):
            names.removeNames(nameID=record.nameID)
    for platform in ((3, 1, 0x409), (1, 0, 0)):
        names.setName(FAMILY, 1, *platform)
        names.setName(STYLE, 2, *platform)
        names.setName(f"{postscript};2.001", 3, *platform)
        names.setName(f"{FAMILY} {STYLE}", 4, *platform)
        names.setName(postscript, 6, *platform)
    if "STAT" in font:
        del font["STAT"]
    font["OS/2"].usWeightClass = 600
    OUT.mkdir(parents=True, exist_ok=True)
    font.save(OUT / f"{postscript}.ttf")
    shutil.copy(SOURCE.parent / "Fredoka-OFL.txt", OUT / "Fredoka-OFL.txt")
    print("wrote", OUT / f"{postscript}.ttf")


if __name__ == "__main__":
    main()
