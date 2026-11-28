"""Compose chosen class pennants with the original game portraits and chosen selection rosette."""
import argparse
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "art-variants/guild-banners/picked-sheet.png"
WOOD = ROOT / "TalesOfDorlune/Resources/Assets.xcassets/Wood"
PORTRAITS = [
    ("fighter", "warrior_neutral"),
    ("mage", "diviner_neutral"),
    ("tamer", "journeyman_happy"),
]

def export(check):
    sheet = Image.open(SHEET).convert("RGBA")
    rosette = sheet.crop((0, 171, 24, 200))
    for index, (guild, portrait_id) in enumerate(PORTRAITS):
        left = index * 96
        backdrop = sheet.crop((left, 0, left + 96, 154))
        dark_rail = sheet.crop((left, 154, left + 96, 171))
        portrait_path = ROOT / "art/sprites" / f"portrait_npc_{portrait_id}.png"
        portrait = Image.open(portrait_path).convert("RGBA").resize((64, 80), Image.Resampling.NEAREST)
        # The localized name scroll covered the portrait below its 66th row in the original layout.
        portrait = portrait.crop((0, 0, 64, 66))
        for theme in ("birch", "walnut"):
            panel = backdrop.copy()
            if theme == "walnut":
                panel.paste(dark_rail, (0, 0))
            panel.alpha_composite(portrait, (16, 19))
            for state in ("idle", "selected"):
                piece = panel.copy()
                if state == "selected":
                    piece.alpha_composite(rosette, (70, 4))
                catalog = f"GuildBanner{guild.capitalize()}{state.capitalize()}.imageset"
                path = WOOD / catalog / f"{guild}_{theme}_{state}.png"
                if check:
                    with Image.open(path) as current:
                        if current.size != piece.size or current.convert("RGBA").tobytes() != piece.tobytes():
                            raise SystemExit(f"Different from the chosen guild artwork: {path}")
                else:
                    piece.save(path)

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Compare native pixels without writing files.")
    export(parser.parse_args().check)
