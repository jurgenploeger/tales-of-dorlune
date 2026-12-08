#!/usr/bin/env python3
"""Art Designer 2's Fairyland window kit, brought into the game (`TalesOfDorlune/UI/FairyFrame.swift`).

    python3 tools/cartoon_ui.py

Copies the masters of kit 01 revision 1 (Designer PASS 486c2ce4) named in its HANDOFF.json, each checked
against its SHA-256 and size, to art/cartoon/ui/ (3 pixels a point):

    window_header.png   810 x 857: the titled window, nine-sliced 48 / 36 / 36 / 36 points
    window_plain.png    810 x 860: no title, and speech windows, 36 points all round
    close.png           96 x 96: the close button, 32 points
"""

import hashlib
import json
import os
import shutil

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIT = os.path.expanduser("~/OpenBot/Shared/Art/cartoon-home-hud-plan/kit-01-window-frames/revision-1")
OUT = os.path.join(ROOT, "art", "cartoon", "ui")
PIECES = {"masters/header@3x.png": ("window_header.png", (810, 857)),
          "masters/plain@3x.png": ("window_plain.png", (810, 860)),
          "masters/close@3x.png": ("close.png", (96, 96))}


def main():
    handoff = json.load(open(os.path.join(KIT, "HANDOFF.json")))
    digests = {os.path.relpath(f["path"], KIT): f["sha256"] for f in handoff["files"]}
    os.makedirs(OUT, exist_ok=True)
    for src, (name, size) in PIECES.items():
        path = os.path.join(KIT, src)
        assert hashlib.sha256(open(path, "rb").read()).hexdigest() == digests[src], f"{src}: SHA-256 differs from HANDOFF.json"
        assert Image.open(path).size == size, f"{src}: {Image.open(path).size}, not {size}"
        shutil.copyfile(path, os.path.join(OUT, name))
        print(f"{src} -> art/cartoon/ui/{name}")


if __name__ == "__main__":
    main()
