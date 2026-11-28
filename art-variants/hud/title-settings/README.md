# Settings on the title screen

The original PNG came from built-in ChatGPT image generation. The references were the previous title gear, the book and star beside it, and the Birch & Leaf button sheet in docs/ai-sprite-test/hud/buttons_colour_game_size.png.

The brief called for eight blunt steel teeth and a small, solid brass hub. The fitted drawing is 42 × 42 pixels in a transparent 56 × 56 canvas at 2×. TitleRoundButtonStyle places it in a 28 pt overlay.

Run `python3 art-variants/hud/title-settings/fit.py` with Pillow and NumPy to recreate the catalog image. The fitter crops the source alpha, samples the visible drawing and groups the two materials into a small palette.
