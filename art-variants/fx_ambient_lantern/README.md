# Floating paper lantern

Moonwhisper (map ID `moonglow`) drifts this lantern upward among falling snow. The source file `chatgpt_1.png` is the unedited ChatGPT-generated RGBA drawing. The game loads the fitted `art/sprites/fx_ambient_lantern.png` once through its art library.

The placement brief calls for a compact, upright amber paper lantern with a bronze rim and a bright cream fold that holds against purple-blue snow. The original 5 × 7 emitter sprite supplied the footprint. The style and warm-light guidance came from `docs/ai-sprite-test/lair-props/HANDOVER.md`, its `style_reference_rd_4x.png` prop family sheet, and `website/public/scenes/moonwhisper.png`.

Run `python3 art-variants/fx_ambient_lantern/fit.py` with Pillow to crop, sample and export the original. The fitter selects eight colors from the generated pixels, preserves the lit fold and writes hard transparency.
