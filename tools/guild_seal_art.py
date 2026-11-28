"""Export the chosen guild seals and stretchable title furniture to the native asset catalog."""
import argparse
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SHEET = ROOT / "art-variants/guild-seals/picked-sheet.png"
WOOD = ROOT / "TalesOfDorlune/Resources/Assets.xcassets/Wood"
# Each native pick sits at the top left of an 82 × 46 cell, four cells across.
PICKS = [
    *((f"GuildSealRank{i}", f"seal_rank_{i}", (23, 25)) for i in range(1, 6)),
    ("GuildSealCheck", "equipped_check", (12, 12)),
    ("GuildSealLock", "goal_lock", (14, 16)),
    ("WoodGuildSealBadge", "seal_badge_light", (46, 20)),
    ("WoodGuildSealBanner", "seal_banner_light", (82, 46)),
    ("WoodGuildSealBadge", "seal_badge_dark", (46, 20)),
    ("WoodGuildSealBanner", "seal_banner_dark", (82, 46)),
]

def export(check):
    sheet = Image.open(SHEET).convert("RGBA")
    for index, (catalog, name, (width, height)) in enumerate(PICKS):
        left, top = (index % 4) * 82, (index // 4) * 46
        piece = sheet.crop((left, top, left + width, top + height))
        path = WOOD / (catalog + ".imageset") / (name + ".png")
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
