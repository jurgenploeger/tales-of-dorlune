#!/usr/bin/env python3
"""Dorlune map pictograms. Each pair has its own pixel grid for the atlas and minimap."""


from PIL import Image, ImageColor


# Ink, shadow, body, light, glint, and optional accent shades.
# The metal, coin, heart, cloth and wood ramps echo the existing HUD and town art.
PALETTES = {
    "healer": ("39162c", "9d3157", "df4e6c", "fc7a8a", "ffe3c8"),
    "shop":   ("1c322e", "22734e", "4ea961", "82cc71", "d3eb99", "f9e3af", "926039"),
    "smith":  ("242635", "4d5268", "757e98", "9baec1", "dde9e6"),
    "weaver": ("41233c", "8b3a68", "c85c99", "ed86b4", "ffc5cb", "ddad71", "97623f"),
    "barber": ("17343a", "23777a", "42a9a5", "83d4c6", "e4eee3", "94b3b9", "d8b365"),
    "bank":   ("402336", "92532f", "d98e36", "f8d85e", "faf7a1"),
    "guild":  ("2c213c", "583d83", "9266d9", "be9deb", "eadcf1", "f4d77c", "a57246"),
    "lost":   ("3b1d29", "973641", "d95343", "ef7e5b", "ffac79", "f6ca76", "af783f"),
}

# A dot is transparent. K = ink; s, m, l, h = shade through glint.
# A and B are a second material, such as an awning stripe, gold clasp or wooden rim.
GRIDS = {
    "healer": (
        """
...KKKK....KKKK...
.KKllllKKKKmmmKK..
.KlhhlllmKmmmlmsK.
KlhhllmlmmmlllmmsK
KlhllmmmmmmllmmmsK
KlllmmmmmmmmmmmmsK
KlmmmmmmmmmmmmmsKK
.KmmmmmmmmmmmmssK.
..KmmmmmmmmmmssK..
...KmmmmmmmmssK...
....KmmmmmmssK....
.....KmmmmssK.....
......KmmssK......
.......KssK.......
........KK........
""",
        """
..KKK.KKK..
.KlllKmmmK.
KlhllmmlmsK
KlllmmmlmsK
KlmmmmmmsmK
.KmmmmmsmK.
..KmmmssK..
...KmssK...
....KsK....
.....K.....
""",
    ),
    "shop": (
        """
...KKKKKKKKKKKK...
..KlllhAAmlllAmK..
..KlllhAAmmllAAmK.
.KlllhAAAmmllAAmsK
.KlllhAAAmmmllAmsK
KlllhAAAmmmllAAmsK
KlllKAAAKmmmKAAmsK
KmmmsAAAKmmmsAAmsK
.KssKKBKKKssKKBKKK.
.KAlK.........KmsK.
.KAlK.........KmsK.
.KllK.........KmsK.
.KllKKKKKKKKKKKmsK.
.KAAllllllllllmmsK.
.KlmmmmmmmmmmmmsKK.
..KKKKKKKKKKKKKK...
""",
        """
..KKKKKKK..
.KlhAAmAmK.
.KllAAmlAmK
KllAAmmmAmK
KlKAAKmmKAK
KmsKKKssKKK
.KlK...KsK.
.KlK...KsK.
.KlllllmsK.
..KKKKKKK..
""",
    ),
    "smith": (
        """
........KKKKKKKKK.
.KKKKKKKllllhlhhK.
KllhhllllllmmmmmsK
.KllmmmmmmmmmmmmsK
..KlllmmmmmmmssssK
...KKmlmmmsssKKKK.
.....KKmmmssK.....
.......KmmssK.....
.......KlmsK......
.......KlmsK......
......KllmssK.....
.....KllmmsssK....
...KKlllmmmsssKK..
..KllhhllllmmmmsK.
..KmmmmmmmssssssK.
...KKKKKKKKKKKKK..
""",
        """
.....KKKKK.
KKKKKllhhhK
KllllmmmmsK
.KmlllmmssK
..KKmmsKKK.
....KmsK...
....KlsK...
...KlmssK..
..KllllmsK.
..KmmssssK.
...KKKKKK..
""",
    ),
    "weaver": (
        """
..KKKKKKKKKKKKKK..
.KAAAAAABBAAAAABK.
KhAAAAABKKBAAAAABK
KAAAAAAAAAAAAAABBK
.KKBBBBBBBBBBBBKK.
...KlhlllmmmmssK..
...KlllmmllllmsK..
...KlhlllmmmmssK..
...KlmmmllhllmsK..
...KlhhlllmmmssK..
...KlmmmmllllmsK..
...KllhhllmmmssK..
...KmmmlllllmssK..
...KllllmmmmmssK..
.KKAmKKKKKKKKBABK.
KhAAAAAAAAAAAAAABK
KAAAAAAAAAAAABBBBK
.KKKKKKKKKKKKKKKK.
""",
        """
.KKKKKKKKK.
KAAABBBAABK
KAAAAAAABBK
.KKKKKKKKK.
..KhlmlsK..
..KllmmsK..
..KmlhlsK..
..KllmmsK..
.KKKKKKKKK.
KAAAAAAABBK
.KKKKKKKKK.
""",
    ),
    "barber": (
        """
..KK.........KK..
..KhK.......KhK..
..KhhK.....KhAK..
...KhAK...KhAK...
...KhhAK.KhAAK...
....KhAAKhAAK....
.....KhAhAAK.....
......KhAAK......
......KKBBK......
.....KlmKBmK.....
..KKKlmK..KmlKKK.
.KllhlK...KllhmlK
KlhKKlmK.KlmKKmlK
KlK..KmK.KlK..KmK
KlK..KmK.KlK..KsK
KmmKKmsK.KmmKKmsK
.KlmmmsK..KlmmsK.
..KKKKK....KKKK..
""",
        """
.KK.....KK.
.KhK...KhK.
..KhK.KAK..
..KhKAKK...
...KhAAK...
....KBK....
.KKKlKlmKK.
KhlmK.KllmK
Kl.mK.Km.mK
KmmsK.KmmsK
.KKK...KKK.
""",
    ),
    "bank": (
        """
.......KKKKKK.....
.....KKlhhhllKK...
....KlhhhlllllmK..
....KhlmllhllmsK..
....KlllmmllmmsK..
....KlmmmmmssssKK.
....KshllllmmmsmsK
....KKsmmmmssmmsK.
..KKllKKKKKKmsssK.
.KlhhhhlllmKllmsK.
KlhlllmmllmKssssK.
KllmllmllmsKmmmmsK
KmlmmllmmsKlllmsK.
KmlmmmmsssKmmmsK..
KshlllmmmsKKKKK...
.KsmmmmssK........
..KKKKKKK.........
""",
        """
....KKKKK..
...KlhhllK.
...KllllmK.
...KmmmlsK.
...KsmmssKK
.KKKKKKllsK
KlhhllmKmK.
KllmllsKssK
KmmllmsKmsK
KsmmlssKKK.
.KKKKKK....
""",
    ),
    "guild": (
        """
.......KK........
....KKKhhKKK.....
.KKKlllAAmmmKKK..
KllhAAAABAAAAAmK.
KhAAlmmmssmmABmK.
KlAlmmmmmmmsABsK.
KlAlmmmAmmmsABsK.
KlAlmmAhAmmsABsK.
KlAlmAAAAAmsABsK.
KlAlmmABAmmsABsK.
KlAlmmmBmmmsABsK.
.KlAmmmmmmsABsK..
..KlAmmlmsABsK...
...KlAmmsABsK....
....KlABABsK.....
.....KlABsK......
......KlKK.......
.......K.........
""",
        """
.....K.....
..KKKAKKK..
KKlAAAAABKK
KlAmmmmmsBK
KlAmlAmmABK
KlAmAAAmABK
KlAmmAmmABK
.KAmmmmsBK.
..KlAmABK..
...KlABK...
....KKK....
""",
    ),
    "lost": (
        """
....KKK..KKKK....
....KllKKmmlK....
.....KlhmlmmK....
.....KlmmmsK.....
......KAAAK......
.....KAhAABKK....
.....KmmmKBAK....
....KlllmmKsBK...
...KlhlllmmKmsK..
..KlhhllmmmlmmsK.
..KlhllmmmmmmssK.
.KlllmmmmmmmmsmsK
.KllmmmmmmmmssmsK
.KlmmmllmmmssmssK
.KmmsmmmmmmmsmssK
..KmsmmmmmmssmsK.
..KKssssmsssssK..
....KKKKKKKKKK...
""",
        """
..KKK.KKK..
..KllKmmsK.
...KlmmK...
...KAABK...
...KlmBAK..
..KlhmmBmK.
.KlhllmmsmK
KlmmmmmsssK
KmmsmmmsssK
.KsssssssK.
..KKKKKKK..
""",
    ),
}


def drawing(key, size, grid):
    """Center a hand-authored native grid and leave its exterior transparent."""
    rows = grid.strip().splitlines()
    left = min(len(row) - len(row.lstrip(".")) for row in rows)
    rows = [row[left:] for row in rows]
    width = max(len(row.rstrip(".")) for row in rows)
    if max(width, len(rows)) > size - 2:
        raise ValueError(f"{key}: drawing exceeds the {size}px canvas inset")
    colors = dict(zip("KsmlhAB", (ImageColor.getrgb("#" + color) + (255,) for color in PALETTES[key])))
    image = Image.new("RGBA", (size, size))
    x_origin = (size - width) // 2
    y_origin = (size - len(rows)) // 2
    for y, row in enumerate(rows):
        for x, symbol in enumerate(row):
            if symbol != ".":
                image.putpixel((x_origin + x, y_origin + y), colors[symbol])
    return image


def drawings():
    assets = {}
    for key, (large, small) in GRIDS.items():
        assets["map_poi_" + key] = drawing(key, 20, large)
        assets["map_poi_" + key + "_small"] = drawing(key, 13, small)
    return assets
