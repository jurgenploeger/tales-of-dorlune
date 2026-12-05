# Cartoon art test (2026-12-05)

The user, 2026-12-05, after noticing Fairyland Online is real-time 3D, not pixel art (docs/fairyland-online.md,
FairyLand Online Global Edition), and showing Kingdom Rush Origins: "what do you consider this style? It feels a
bit more in between fairyland 3d and 2d pixel art", then "Oke lets test this first".

The style is hand-drawn 2D cartoon art (vector-like, cel shaded, bold outlines): fully 2D, so it would keep the
engine as it is, but every sprite, tile and walk sheet would be redrawn, and the tools built round the pixel grid
(pixel_style, wind, blinking, breathing, dye masks, pixel_kit) redone or retired. Kingdom Rush is named as a
reference for the feel only: its screenshots aren't sent to ChatGPT and nothing of it is copied.

`1_cartoon_scene.txt` is the prompt: two of today's scenes redrawn, the hero in three views and a 4-frame walk,
a few props and two seamless ground tiles, so we can judge the look and whether walk cycles and tiles hold up.
Attach `today_groves_meadow.png`, `today_river_bridge_land.png` (screenshots of 2026-11-28, their debug line
cut off), `hero_walk_sheet_x6.png`, `tree_x8.png`, `apple_tree_x8.png`, `house_x4.png`. Nothing in the game
changes till the user picks.

## Result (2026-12-05)

ChatGPT's answer is in `art-variants/cartoon_test/` (the 8× previews and compare.png left out). The brief held:
- Both scenes match the screenshots' layouts.
- Sprites have clean edges (2 to 9% of a sprite's pixels half see-through, all on the outline).
- Both tiles wrap seamlessly (edge difference 0).
- The walk strip keeps one foot line (row 167) in all four frames.

Weak spots:
- The walk cycle swells the near boot on the stride frames, a stomp toward the camera that breaks the flat
  camera. Its two passing frames are almost the same, so it reads as stamping, not walking.
- The meadow is flatter than ours: less grass texture, and the groves are rounder and alike.
- One hero is 160 pixels tall, about three times the 48 of today's sheets.

What a switch would cost (2,738 sprites in art/sprites, 56 armour sheets, 82 hair layers): everything is built on
the pixel grid. That covers the paper-doll layers and dyes, blinking and breathing in whole pixels, wind moving
leaf clumps a pixel at a time, footprints, tall grass, the shaders and tools/pixel_style.py. It would be a
redraw of every sprite and a rewrite of those systems, with no way yet to keep one hero consistent over every
armour, body, hairstyle and direction.
