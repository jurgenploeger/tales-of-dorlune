# Private Chibi renderer fixtures

These supplied fittings are available only in a Debug run launched with the `chibi` flag in `TALES_OF_DORLUNE_DEBUG`. The regular game resolves its current art in both Debug without the flag and Release. The files are for private renderer checks while the image sources are reviewed.

The sheet cells are 64 × 64. Columns are frames. Rows run N, NE, E, SE, S, SW, W, NW. Feet meet the tile at (32, 61), measured from the top left. Eight walking cells play at 83 ms when walking and 50 ms at full run. Four standing poses play at 300 ms. All six attack cells fit the current strike and return timing on the battlefield.

`wardrobe.json` links item IDs and slots to fitted sheets and describes their material colors. Preview body support covers the original Human and Elf bodies with their Tousled and Swept hair families. An unavailable customization, worn item or dye uses the existing complete look. `npcs.json` selects approved preview files by the existing map art ID. `roster.json` records where other characters can be fitted later. Existing map IDs, portraits and save IDs continue to resolve through their original catalogs.
