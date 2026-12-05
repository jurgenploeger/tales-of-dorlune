# Direction B, "Cream & Gold" (proposed 2026-12-05)

The user, 2026-12-05, after Fairyland Online's own relaunch page (Rocket Games, closed beta from
2026-11-25): "Can we apply this styling to fonts, buttons, UI elements etc. Also the HUD should be
updated by chatgpt."

What the page does, measured from its CSS and images (none of its art is copied here):
- Parchment creams `#FFF4DF`, `#FFF0CB`, `#FFFEF8`; honey golds `#FFE1A1`, `#F2BF63`; browns `#AE7D4F`,
  `#765334`, text `rgba(61,37,31)`.
- A storybook binder: a quilted golden frame round cream pages that fade warm toward their foot.
- Titles in a chunky rounded display face, cream with a brown outline and a soft white glow; plates for
  subtitles in chocolate brown edged in gold with ✦ either side; small cream tags ("PART 01").
- Glossy capsule buttons, sky blue for the main action (✦ either side), rose pink for the second.

`mockup_B_bag.png` (`mockup_B_bag.html`, rendered with Playwright at 2×) is the Bag in that look. The
face is Fredoka (OFL, Google Fonts), the closest open rounded display face to the page's; in the game it
would replace SF Pro Rounded Heavy for titles (`HUDStyle.title`), Allo staying for text.

`1_hud_kit_B.txt` is the prompt for ChatGPT's image model, in the shape of direction A's
(`../hud/2_hud_kit_A.txt`): attach the mock-up and today's HUD screenshot. Windows, tabs and the speech
window would follow in a second prompt once the kit is picked.

Open before building: the user's pick of the look; whether Fredoka replaces the titles' face; contrast
(the mock-up's tan tag text, `#AE7D4F` on cream, is about 3.4 : 1, under the 4.5 small text needs:
`#765334` in the game).

`2_logo_B.txt` (the user, 2026-12-05: "I also want our logo updated") asks for the logo in the same look:
golden honey DORLUNE in a thick brown outline, "Tales of" on a chocolate plate with sparkles, kept clear of
FO's own logo (its sun badge, orange letters, lips and wings). Attach today's logo and the mock-up. A picked
one goes in `art-variants/logo/` and `tools/logo_art.py` copies it (`PICKED`).

## Result (2026-12-05)

ChatGPT's kit (`art-variants/hud/kit_b/`, with its `asset_checks.json` and contact sheet): all 13 pieces and their
dark twins at 1280, alpha 0 or 255, 40 colours each, twins registered pixel for pixel, windows clear (the
minimap's 0.8 of it). Drawn with code, not its image model (every round piece's box the same, exactly 40 colours):
clean and flat, which sits well with the paper windows. The pressed buttons barely differ from the normal ones.
In the game since 0.9.306 (`tools/hud_game_art.py`); the blue battle buttons not yet.

The logo: the user picked the nameplate (`art-variants/logo/picked.png`; the ribbon, `ribbon_2026-12-05.png`, not),
the holes in "Tales of"'s a, e and o filled with the plate's brown (`tools/logo_art.py` `plate_counters`).
