"""Fit the preserved ChatGPT drawing to the title icon canvas without painting pixels."""
from pathlib import Path
from PIL import Image
import numpy as np

HERE = Path(__file__).resolve().parent
CATALOG = HERE.parents[2] / 'TalesOfDorlune/Resources/Assets.xcassets/Wood/TitleSettingsGear.imageset'

def fit(side, canvas):
    source = Image.open(HERE/'chatgpt_original.png').convert('RGBA')
    alpha = source.getchannel('A').point(lambda a: 255 if a >= 128 else 0)
    samples = np.array(source.crop(alpha.getbbox()).resize((side, side), Image.Resampling.NEAREST))
    visible = samples[:, :, 3] >= 128
    rgb = samples[:, :, :3].astype(int)
    brass = rgb[:, :, 0] - rgb[:, :, 2] > 10
    baked = np.zeros_like(samples)
    for selection, shades in [(visible & brass, 6), (visible & ~brass, 7)]:
        values = samples[selection, :3].astype(float)
        centers = [np.median(values, axis=0)]
        def assignments():
            distance = ((values[:, None, :] - np.array(centers)[None, :, :]) ** 2).sum(axis=2)
            return distance.min(axis=1), distance.argmin(axis=1)
        for _ in range(shades-1):
            distance, _ = assignments()
            centers.append(values[distance.argmax()])
        for _ in range(10):
            _, groups = assignments()
            centers = [values[groups == k].mean(axis=0) for k in range(shades)]
        _, groups = assignments()
        baked[selection, :3] = np.array(centers).round().astype('uint8')[groups]
    baked[visible, 3] = 255
    raw = Image.fromarray(baked)
    tile = Image.new('RGBA', (canvas, canvas))
    tile.paste(raw, ((canvas-side)//2, (canvas-side)//2))
    return tile

if __name__ == '__main__':
    CATALOG.mkdir(parents=True, exist_ok=True)
    img = fit(42,56)
    img.save(CATALOG/'TitleSettingsGear.png')
