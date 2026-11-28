# Clock and coordinate symbols

These are the three unaltered transparent PNGs from ChatGPT image generation. Each symbol was generated separately. The runtime loads the fitted PNGs with the same names in `art/sprites`. This source directory stays outside the app bundle.

The visual references are the previous native symbols, the approved wood sockets and the Birch & Leaf handover in `docs/ai-sprite-test/hud/HANDOVER.md`, with its `buttons_colour_game_size.png` sheet. The briefs ask for a frontal eight-ray gold sun inspired by the gold coin, an ivory and blue-silver crescent open to the upper right, and a coral enamel pin whose opening reveals the wood. Light comes from the upper left. Each symbol has a hard contour, works on birch and walnut and leaves room for the clock or coordinates.

Run `python3 tools/hud_icon_art.py` to fit the originals at 18 × 18, 18 × 18 and 17 × 17. The exporter samples the original ink and enamel, uses the HUD palette and centers the result. Pass `--sheet preview.png` for the exact 8× enlargement.
