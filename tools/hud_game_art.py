#!/usr/bin/env python3
"""The HUD at game size (its pieces still named Wood*; since 2026-12-05 the HUD's own, the ring, plate, pills,
round button, sockets, joystick, minimap ring and compass, are Cream & Gold's kit B, art-variants/hud/kit_b/,
docs/ai-sprite-test/hud-b): ChatGPT's 1280-pixel pieces (art-variants/hud/, docs/ai-sprite-test/hud/
HANDOVER.md) cut and shrunk to 3 pixels a point into the asset catalog, `Assets.xcassets/Wood/`, each with its
Dark Mode twin as the catalog's dark appearance (so SwiftUI swaps them as the look changes, `WoodArt`), but for
kit B's (`KIT_B`), light in both looks since 0.9.307.

    python3 tools/hud_game_art.py

- `WoodWindowFrame`: the window frame as a nine-slice, its corners 64 pixels (21 points), one whole motif of
  each rail between them (216 and 152 source pixels, 72 and 51 here) to tile, its parchment pane cut out:
  the windows keep their deep pane under it, a warm walnut in both looks (`HUDStyle.glass`), for their
  cream text.
- `WoodClose` and `WoodClosePressed`: the close button, 30 points.
- `WoodButton<Name>` and `...Pressed`: the round buttons with their enamel pictures, 56 points, and the
  plain one (`WoodButtonRound`) for a button with none.
- `WoodMinimapRing` (its ring 143 points, its window 114), `WoodCompass` and `WoodNeedle` (42).
- `WoodJoystickBase` (142) and `WoodJoystickKnob` (58), `WoodPortraitRing` (its ring 76).
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
HUD = ROOT / "art-variants/hud"
# Cream & Gold's kit B, the HUD's own pieces: light in both looks, no Dark Mode twin (the user, 2026-12-05:
# "keep the light mode HUD only").
KIT_B = {"WoodPill", "WoodHeroPlate", "WoodSkillSocket", "WoodButtonRound", "WoodButtonRoundPressed",
         "WoodMinimapRing", "WoodCompass", "WoodNeedle", "WoodJoystickBase", "WoodJoystickKnob", "WoodPortraitRing"}
CAT = ROOT / "TalesOfDorlune/Resources/Assets.xcassets/Wood"
X = 3  # pixels a point


def load(path, dark):
    p = Path(path)
    return Image.open(p.with_name(p.stem + ("_dark" if dark else "") + p.suffix)).convert("RGBA")


def shrink(img, size):
    return img.resize(size, Image.LANCZOS)


def write(name, light, dark):
    folder = CAT / f"{name}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    light.save(folder / f"{name}.png")
    images = [{"filename": f"{name}.png", "idiom": "universal", "scale": "3x"}]
    if name in KIT_B or name[:-1] in KIT_B:
        (folder / f"{name}_dark.png").unlink(missing_ok=True)
    else:
        dark.save(folder / f"{name}_dark.png")
        images.append({"appearances": [{"appearance": "luminosity", "value": "dark"}], "filename": f"{name}_dark.png",
                       "idiom": "universal", "scale": "3x"})
    (folder / "Contents.json").write_text(json.dumps({
        "images": images,
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n")


def round_piece(path, diameter_px, points, box=None):
    """A round piece, its `diameter_px` (in the 1280 canvas) `points` across: the whole canvas, or `box`."""
    out = []
    for dark in (False, True):
        img = load(path, dark)
        if box:
            img = img.crop(box)
        k = points * X / diameter_px
        out.append(shrink(img, (round(img.width * k), round(img.height * k))))
    return out


def window_frame():
    geo = json.loads((HUD / "windows/geometry.json").read_text())["assets"]["window_frame"]
    l, t, r, b = geo["slice_rect"]
    c = geo["cap_insets_px"][0]
    ph, pv = geo["edge_tile_period_px"]["horizontal"], geo["edge_tile_period_px"]["vertical"]
    light = load(HUD / "windows/window_frame.png", False)
    a = np.array(light)
    pane = (a[..., :3] == geo["pane_rgb_light"]).all(-1) & (a[..., 3] > 0)
    labels, _ = ndimage.label(pane)
    cut = labels == labels[640, 640]
    out = []
    for dark in (False, True):
        src = np.array(load(HUD / "windows/window_frame.png", dark))
        src[cut, 3] = 0
        src = Image.fromarray(src)
        # Corners, one motif of each rail, a clear middle.
        xs = [(l, l + c), (l + c, l + c + ph), (r - c, r)]
        ys = [(t, t + c), (t + c, t + c + pv), (b - c, b)]
        cw, mw, mh = 64, 72, 51
        sizes_x, sizes_y = [cw, mw, cw], [cw, mh, cw]
        sheet = Image.new("RGBA", (sum(sizes_x), sum(sizes_y)), (0, 0, 0, 0))
        oy = 0
        for (y0, y1), hy in zip(ys, sizes_y):
            ox = 0
            for (x0, x1), wx in zip(xs, sizes_x):
                sheet.alpha_composite(shrink(src.crop((x0, y0, x1, y1)), (wx, hy)), (ox, oy))
                ox += wx
            oy += hy
        out.append(sheet)
    write("WoodWindowFrame", *out)


def panel_frame():
    """The window frame at half size, for the HUD's small panels (its corners 11 points)."""
    big = CAT / "WoodWindowFrame.imageset"
    out = []
    for name in ("WoodWindowFrame.png", "WoodWindowFrame_dark.png"):
        img = Image.open(big / name)
        out.append(shrink(img, (img.width // 2, img.height // 2)))
    write("WoodPanelFrame", *out)


# Pieces stretched along their length (`WoodThreeSlice`): each cut into a left cap, a strip of its middle that
# stretches, and a right cap, at `HEIGHT` points tall (the game scales them to the height it draws them).
# name: (source, top, bottom, left cap from-to, middle strip from-to, right cap from-to, both looks dark).
THREE = {
    "WoodTitleBar": ("windows/window_title_bar", 548, 732, (80, 248), (636, 644), (1032, 1200), False),
    "WoodTab": ("windows/tab_open", 494, 785, (128, 352), (636, 644), (928, 1152), True),
    "WoodCapsule": ("windows/button_capsule", 460, 820, (80, 400), (636, 644), (880, 1200), False),
    "WoodCapsulePressed": ("windows/button_capsule_pressed", 460, 820, (80, 400), (636, 644), (880, 1200), False),
    "WoodCapsuleGold": ("windows/button_capsule_gold", 460, 820, (80, 400), (636, 644), (880, 1200), False),
    "WoodCapsuleGoldPressed": ("windows/button_capsule_gold_pressed", 460, 820, (80, 400), (636, 644), (880, 1200), False),
    "WoodPlaque": ("windows/speech_name_plaque", 552, 728, (290, 398), (636, 644), (882, 990), False),
    # Cream & Gold's (kit B, 2026-12-05): the pill chocolate in both looks, the plate cream (cocoa in Dark Mode).
    "WoodPill": ("kit_b/pill_plate", 457, 823, (80, 500), (736, 744), (971, 1200), False),
    "WoodHeroPlate": ("kit_b/hero_plate", 442, 838, (58, 547), (760, 768), (986, 1222), False),
}
# The rest (the user, 2026-11-28: "Finish everything that was not carved yet"). A piece that holds the windows'
# cream lettering is walnut in both looks (the last True), as the panes are.
THREE.update({
    "WoodToast": ("last/toast_plate", 564, 716, (80, 220), (636, 644), (1060, 1200), True),
    "WoodBanner": ("last/banner_ribbon", 509, 771, (80, 280), (636, 644), (1000, 1200), True),
    "WoodRowSelected": ("last/dropdown_row_selected", 588, 692, (80, 140), (636, 644), (1140, 1200), True),
    "WoodTextField": ("last/text_field", 577, 704, (80, 170), (636, 644), (1110, 1200), True),
    "WoodPartyFrame": ("last/party_frame", 464, 816, (80, 460), (760, 768), (1093, 1200), True),
    "WoodGroove": ("bits/progress_groove", 588, 691, (120, 190), (636, 644), (1090, 1160), False),
    "WoodSliderTrack": ("bits/slider_track", 553, 727, (120, 250), (636, 644), (1030, 1160), False),
    "WoodNameplate": ("bits/battle_nameplate", 490, 790, (120, 300), (636, 644), (980, 1160), False),
    "WoodSectionRule": ("windows/section_heading_ornament", 576, 704, (80, 270), (636, 644), (1150, 1200), False),
    "WoodRowDivider": ("windows/row_divider", 630, 650, (104, 140), (636, 644), (1140, 1176), False),
})
HEIGHT = 40


def three_slices():
    ratios = {}
    for name, (src, top, bottom, left, middle, right, dark_only) in THREE.items():
        k = HEIGHT * X / (bottom - top)
        pieces = {}
        for dark in (False, True):
            img = load(HUD / f"{src}.png", dark or dark_only)
            for part, (x0, x1) in (("L", left), ("M", middle), ("R", right)):
                piece = img.crop((x0, top, x1, bottom))
                pieces.setdefault(part, []).append(shrink(piece, (max(1, round((x1 - x0) * k)), HEIGHT * X)))
        for part, (light, dark) in pieces.items():
            write(name + part, light, dark)
        ratios[name] = [round((left[1] - left[0]) / (bottom - top), 4), round((right[1] - right[0]) / (bottom - top), 4)]
    print("cap widths (share of height):", json.dumps(ratios))


def nine(name, src, box, corner, out_corner, dark_only):
    """A piece stretched both ways (its corners `corner` source pixels, `out_corner` here), its middle tiled."""
    l, t, r, b = box
    out = []
    for dark in (False, True):
        img = load(HUD / f"{src}.png", dark or dark_only)
        xs = [(l, l + corner), (l + corner, r - corner), (r - corner, r)]
        ys = [(t, t + corner), (t + corner, b - corner), (b - corner, b)]
        # The middle a narrow strip of its own middle, so it stretches without its edges' carving.
        mid = lambda a, z: ((a + z) // 2 - 4, (a + z) // 2 + 4)
        xs[1], ys[1] = mid(*xs[1]), mid(*ys[1])
        sizes = [out_corner, 8, out_corner]
        sheet = Image.new("RGBA", (sum(sizes), sum(sizes)), (0, 0, 0, 0))
        oy = 0
        for (y0, y1), hy in zip(ys, sizes):
            ox = 0
            for (x0, x1), wx in zip(xs, sizes):
                sheet.alpha_composite(shrink(img.crop((x0, y0, x1, y1)), (wx, hy)), (ox, oy))
                ox += wx
            oy += hy
        out.append(sheet)
    write(name, *out)


# Pieces drawn whole at a size (points), from their box on the canvas, and in both looks' walnut or not.
WHOLE = {
    "WoodSlot": ("bits/item_slot", (120, 120, 1160, 1160), 56, False),
    "WoodSlotEmpty": ("bits/item_slot_empty", (120, 120, 1160, 1160), 56, False),
    "WoodEquipSlot": ("bits/equip_slot", (120, 120, 1160, 1160), 56, False),
    "WoodSwitchOff": ("bits/switch_off", (120, 340, 1160, 940), 52, False),
    "WoodSwitchOn": ("bits/switch_on", (120, 340, 1160, 940), 52, False),
    "WoodSwitchKnob": ("bits/switch_knob", (120, 120, 1160, 1160), 30, False),
    "WoodSliderKnob": ("bits/slider_knob", (120, 120, 1160, 1160), 30, False),
    "WoodCountBadge": ("bits/count_badge", (120, 120, 1160, 1160), 24, False),
    "WoodNoticeDot": ("bits/notice_dot", (120, 120, 1160, 1160), 14, False),
    "WoodPageDotOn": ("bits/page_dot_on", (120, 120, 1160, 1160), 12, False),
    "WoodPageDotOff": ("bits/page_dot_off", (120, 120, 1160, 1160), 12, False),
    "WoodTimerRing": ("bits/turn_timer_ring", (120, 120, 1160, 1160), 56, False),
    "WoodSquareButton": ("bits/icon_button_square", (120, 120, 1160, 1160), 40, False),
    "WoodSquareButtonPressed": ("bits/icon_button_square_pressed", (120, 120, 1160, 1160), 40, False),
    "WoodCoachArrow": ("last/coach_arrow", (255, 180, 1025, 1100), 40, False),
    "WoodMapPin": ("last/map_pin", (272, 120, 1007, 1160), 32, False),
    "WoodSkillSocket": ("kit_b/skill_socket", (100, 100, 1180, 1180), 60, False),
    "WoodNameplateWhole": ("bits/battle_nameplate", (120, 490, 1160, 790), 60, False),
}


def wholes():
    for name, (src, box, points, dark_only) in WHOLE.items():
        out = []
        for dark in (False, True):
            img = load(HUD / f"{src}.png", dark or dark_only).crop(box)
            k = points * X / max(img.width, img.height)
            out.append(shrink(img, (round(img.width * k), round(img.height * k))))
        write(name, *out)
    # The selected slot: its gold deepened (hud_wood_art.py's fix), and its dark twin as drawn.
    fixed = Image.open(HUD / "fixed/item_slot_selected.png").convert("RGBA").crop((120, 120, 1160, 1160))
    dark = load(HUD / "bits/item_slot_selected.png", True).crop((120, 120, 1160, 1160))
    write("WoodSlotSelected", shrink(fixed, (168, 168)), shrink(dark, (168, 168)))


def tab_divider():
    out = []
    for dark in (False, True):
        img = load(HUD / "windows/tab_closed.png", dark).crop((618, 440, 662, 840))
        out.append(shrink(img, (round(44 * 84 / 400), 84)))  # 28 points tall
    write("WoodTabDivider", *out)


def portrait_ring():
    """Kit B's portrait ring (72 points over its 1020-pixel drawing), moved so its window's middle, (650, 630)
    as drawn, is the canvas's: `HeroRing` and the party's faces put your face there. Its socket's middle is
    then (265, 1015), its drawing's box (120, 140) to (1140, 1160)."""
    out = []
    for dark in (False, True):
        img = load(HUD / "kit_b/hero_portrait_ring.png", dark)
        moved = Image.new("RGBA", img.size, (0, 0, 0, 0))
        moved.alpha_composite(img, (-10, 10))
        k = 76 * X / 1000
        out.append(shrink(moved, (round(moved.width * k), round(moved.height * k))))
    return out


def main():
    window_frame()
    panel_frame()
    three_slices()
    tab_divider()
    wholes()
    nine("WoodInset", "windows/inset_panel", (81, 454, 1200, 826), 80, 40, True)
    nine("WoodDropdown", "last/dropdown_menu", (140, 293, 1140, 987), 96, 40, True)
    nine("WoodRewardCard", "last/reward_card", (190, 90, 1090, 1190), 90, 40, True)
    for state in ("", "_pressed"):
        write("WoodClose" + ("Pressed" if state else ""), *round_piece(HUD / f"windows/close_button{state}.png", 1040, 30, (120, 120, 1160, 1160)))
        write("WoodButtonRound" + ("Pressed" if state else ""), *round_piece(HUD / f"kit_b/button_round{state}.png", 1080, 56, (100, 100, 1180, 1180)))
    names = sorted(p.stem[len("button_"):] for p in (HUD / "buttons").glob("button_*.png")
                   if not p.stem.endswith(("_dark", "_pressed")))
    for name in names:
        camel = "".join(w.capitalize() for w in name.split("_"))
        for state in ("", "_pressed"):
            write(f"WoodButton{camel}" + ("Pressed" if state else ""),
                  *round_piece(HUD / f"buttons/button_{name}{state}.png", 1041, 56, (120, 120, 1161, 1161)))
    write("WoodMinimapRing", *round_piece(HUD / "kit_b/minimap_frame.png", 1080, 143))
    write("WoodCompass", *round_piece(HUD / "kit_b/compass_medallion.png", 1080, 42))
    write("WoodNeedle", *round_piece(HUD / "kit_b/compass_needle.png", 1080, 42))
    write("WoodJoystickBase", *round_piece(HUD / "kit_b/joystick_base.png", 1080, 142, (100, 100, 1180, 1180)))
    write("WoodJoystickKnob", *round_piece(HUD / "kit_b/joystick_knob.png", 1080, 58, (100, 100, 1180, 1180)))
    write("WoodPortraitRing", *portrait_ring())
    (CAT / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n")
    print("wrote", len(list(CAT.glob("*.imageset"))), "pieces to", CAT.relative_to(ROOT))


if __name__ == "__main__":
    main()
