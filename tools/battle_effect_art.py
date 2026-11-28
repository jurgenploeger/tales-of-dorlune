#!/usr/bin/env python3
"""Export native battle effects and check the bundled skill strips."""
import argparse
import json

from PIL import Image

from picked_effects import OUT, ROOT, export


BATTLE_EFFECTS = {
    "battle_fx_claws": (32, 32, 4),
    "battle_fx_bolt": (16, 16, 4),
    "battle_fx_bolt_up": (16, 16, 4),
    "battle_fx_puff": (24, 24, 4),
    "battle_fx_spark": (32, 32, 4),
    "battle_fx_ice_64": (64, 64, 4),
    "battle_fx_ice_48": (48, 48, 4),
    "battle_fx_ice_40": (40, 40, 4),
    "battle_fx_raised": (11, 13, 1),
    "battle_fx_lowered": (11, 13, 1),
    "battle_fx_poison": (11, 13, 1),
    "battle_fx_rune": (64, 32, 4),
    "battle_fx_beam": (8, 16, 4),
    "battle_fx_spiral": (32, 32, 4),
    "battle_fx_seal_close": (32, 32, 5),
    "battle_fx_seal_break": (32, 32, 5),
    "battle_fx_wave": (64, 32, 4),
    "battle_fx_seal_mark": (7, 7, 2),
}


def spell_checks():
    skills = json.loads((ROOT / "content/skills.json").read_text())
    for skill in skills["skills"] if isinstance(skills, dict) else skills:
        stem = f"spell_{skill['id']}"
        for part, cells, required in [("cast", 6, True), ("impact", 8, True), ("fly", 4, False), ("flyup", 4, False)]:
            path = OUT / f"{stem}_{part}.png"
            if not required and not path.exists():
                assert not (OUT / f"{stem}_{'flyup' if part == 'fly' else 'fly'}.png").exists(), stem
                continue
            with Image.open(path) as image:
                assert image.size == (64 * cells, 64), path
                for x in range(cells):
                    alpha = image.crop((x * 64, 0, (x + 1) * 64, 64)).convert("RGBA").getchannel("A")
                    assert alpha.getbbox() and set(alpha.tobytes()) <= {0, 255}, (path, x)


def make(check):
    export(BATTLE_EFFECTS, check)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    make(args.check)
    if args.check:
        spell_checks()
        print("Battle auxiliary and skill strips match native dimensions and hard alpha.")
