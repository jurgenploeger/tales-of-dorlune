# Chat emotes · Designer2 · Review01

Stage: Design still PASS (a8ee6736); handed to Engineer for private integration. Integration not yet verified. Private development only.

## Contents
15 IDs in requested order: heart, wave, happy, laugh, exclaim, question, dots, idea, music, check, sweat, sleep, gloom, sun, anger.

- exports/3x/{id}.png:84×84 RGBA,28pt canvas.
- exports/2x/{id}.png:56×56 RGBA.
- exports/1x/{id}.png:28×28 RGBA.
- picker-3x/{id}.png:96×96 RGBA supplementary originals fitted for32pt display in48×40pt picker cells.
- contacts/emotes-28pt-1x.png: native28pt contact sheet, all15 on representative cream bubbles; labels outside bubbles are review annotations only.
- contacts/emotes-28pt-3x.png: same board rendered at3×.
- contacts/picker-32pt-native.png: native32pt glyphs in48×40pt cells, user-request order.
- originals/: all15 generated originals plus the superseded exclaim haze version, preserved unchanged.
- manifest.json: IDs, source hashes, crop rectangles, exports, dimensions, bounds and hashes. export.py reproduces mechanical crop/uniform-fit/export/boards.

## Original art and consistency
Each glyph separately created with ChatGPT image generation. Warm honey/coral/teal/lavender palette, thick dark chocolate brown outlines, smooth shaded cartoon surfaces. No text embedded; punctuation is the requested exclaim/question/dots symbol artwork. No square plates. Exclaim received an imagegen alpha/background correction to remove unwanted haze; rejected original preserved. No procedural drawing of glyphs. Code only crops alpha margins, fits uniformly, exports sizes and builds representative review scaffolding.

## Small-size checks
Inspected native28pt bubble sheet and32pt picker. Happy uses open eyes/closed smile; laugh closed eyes/open mouth. Sweat has a yellow face/one blue drop; gloom a lavender cloud/two drops. Sun uses radial rays/face; idea a bulb with metal base. Those three pairs remain distinct at target size. Three separate thinking dots remain visible. Wave retains five-digit silhouette.

All45 requested exports: correct size, alpha min0/max255, zero alpha on all canvas borders. No glyph clipping at the export boundary. Supplemental picker exports retain the same artwork. Technical checks do not replace Design review or actual device contrast/legibility review.

## Handoff after Design passes
Use IDs from manifest,28×28pt in speech bubbles and32×32pt in48×40pt picker cells. Assets already contain colour: no template tint. Center the canvas, preserve aspect ratio and use smooth sampling. Bubble/picker backgrounds are UI and are not baked into PNGs. No runtime edits or release made. Send to Engineer only after Design still pass; actual chat bubble/picker capture remains pending.

Design nonblocking notes: dots are lighter/smaller; heart/check heavier than punctuation; set a little glossy but cohesive. Approved artwork handed over unchanged. Real chat/picker captures remain pending.
