Walk art staged for the distance-driven walk hook (not read by code yet).
- npcs/: Art Designer 2 villager walks, review-02 (still + motion passed) and review-03 (still passed; motion re-check pending). 1152x768, rows N E S W, 6 frames, 192 px cells, sole (96,183), 3 px rise on frames 2 and 5. Advance by scene distance from registration.json; static sheet at rest.
- monsters/: Art Designer 2 grounded walks, reviews 43 44 47 50 51 52-55 (motion GO). 480x480, rows N E S W, 4 keys, 120 px cells, foot (60,111), 3 px/pt, trialDistancesPx and loopPx per row, no extra bob or Y scaling. 52-55 replace 45 46 48 49.
- hover/: reviews 04-06 procedural hover keys for wisp-family statics (art/cartoon/statics), applied as accents over travel.
- npcs/npc_wanderer_pell_lotus_land: teal fix review-04 (walk sheet and art/cartoon/statics standing pose swapped together).
- battle/jelly/: Art Designer 3 Jelly Puff review-01 (time-driven 1200 ms hover, idle/attack/cast/defeat) with review-02 hurt (monster_jelly_hurt.png, registration-hurt.json) replacing review-01's hurt and the start of defeat.
