"""Compose the class pennants and rosette. The game draws each master from their standing sprite."""
import argparse
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "art-variants/guild-banners/picked-sheet.png"
WOOD = ROOT / "TalesOfDorlune/Resources/Assets.xcassets/Wood"
GUILDS = ("fighter", "mage", "tamer")

def export(sheet_path, check):
    sheet = Image.open(sheet_path).convert("RGBA")
    rosette = sheet.crop((0, 171, 24, 200))
    for index, guild in enumerate(GUILDS):
        left = index * 96
        backdrop = sheet.crop((left, 0, left + 96, 154))
        dark_rail = sheet.crop((left, 154, left + 96, 171))
        for theme in ("birch", "walnut"):
            panel = backdrop.copy()
            if theme == "walnut":
                panel.paste(dark_rail, (0, 0))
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
    parser.add_argument("--sheet", type=Path, default=SHEET)
    args = parser.parse_args()
    export(args.sheet, args.check)
