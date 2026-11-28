#!/usr/bin/env python3
"""Export Dorlune's picked map signs and reproduce signs awaiting replacement."""
import argparse
import io
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageColor, ImageDraw
from pixel_kit import outline_deep

ROOT = Path(__file__).resolve().parents[1]
SPRITES = ROOT / 'art' / 'sprites'
PICKS = ROOT / 'art-variants' / 'map_poi_chatgpt'
# Shared enamel, wood and metal ramps taken from the small HUD and world props.
GOLD = dict(w='#fff3bf', h='#ffdb68', m='#f5aa35', s='#b86929', d='#75422c')
LAPIS = dict(w='#e2fbf5', h='#a2e2ff', m='#579df5', s='#3967b4', d='#323f72')
RUNE = dict(w='#c7fff1', h='#78f3e7', m='#2acce3', s='#2289ab', d='#24536e',
            k='#18364b', b='#746557', g='#cfaa68')
WOOD = dict(w='#ffe4a0', h='#e5a654', m='#c0763e', s='#8c4d39', d='#5b3435',
            k='#352c3b', g='#f2c35f', b='#af7b4f', l='#fff1b2')
STEEL = dict(w='#faf8dc', h='#c9d9d4', m='#91a9b3', s='#62728c', d='#42465f',
             a='#ffcf62', g='#e49735')

# Each matrix is a painted interior. The final outline is one native pixel.
# Map and minimap have separate paintings so a clasp, rune or punctuation gap
# remains a deliberate pixel at both display sizes.
def painted(size, matrix, palette):
    rows = matrix.split()
    width, height = max(map(len, rows)), len(rows)
    if width > size-2 or height > size-2:
        raise ValueError(f'{width}x{height} drawing exceeds {size}px with its outline')
    left, top = (size-width)//2, (size-height)//2
    image = Image.new('RGBA', (size,size))
    for y,row in enumerate(rows):
        for x,mark in enumerate(row):
            if mark != '.':
                image.putpixel((left+x,top+y),ImageColor.getcolor(palette[mark],'RGBA'))
    return Image.fromarray(outline_deep(np.asarray(image)))


PRIMARY = {
    'quest': (LAPIS, '''
        .......h
        ......whh
        ......whh
        .....whhhm
        .....whhhm
        hhhhhwhhhmmmmmm
        .whhhhhhmmmmms
        ..hhhhhmmmms
        ...hhhmmsms
        ....hhmsss
        ...hhhmmsss
        ...hhm..mss
        ..hm......ss
    ''', '''
        ....h
        ....wh
        ...whh
        hhhhmmmmm
        .hhhmsss
        ..hhmss
        ..hhmss
        .hm...ss
    '''),
    'quest_new': (GOLD, '''
        .whhhh
        wwhhhmm
        whhhhmm
        whhmmms
        whhmmms
        whhmms
        .hhmms
        .hhmms
        .hmmms
        .hmms
        ..mss
        .
        .
        .whhm
        .hhms
        .mmss
    ''', '''
        whhh
        whhm
        hhmm
        hhmm
        .hms
        .hms
        .ms
        .
        .
        .hm
        .ms
    '''),
    'quest_ready': (GOLD, '''
        ...hhhhhm
        .hhwwhhhmm
        hwwhhmmmmms
        whhms..hhms
        hmm....hmms
        .......hmms
        ......hhmms
        .....whmms
        ....whmss
        ...hhmms
        ...hmms
        ....ms
        .
        .
        ...whhm
        ...hmms
    ''','''
        .whhhm
        whhmmms
        hm..hms
        ....hms
        ...hmms
        ..hmms
        ..hms
        ..ms
        .
        .
        ..hm
    '''),
    'waystone': (RUNE, '''
        .......h
        ......hwm
        .....hwhms
        ....hwhmmss
        ....whhhmss
        ....whmmmds
        ....hmswmss
        ....hmwwhss
        ....hmswmds
        ....hmmsmds
        ....hmmmsds
        ....hmmssds
        ....mmsddds
        ...gghssddbb
        ..gggmbbbbbsb
        ..bbbssssdddb
    ''','''
        ....h
        ...hwm
        ..hhmss
        ..hwmss
        ..hmwss
        ..hwwms
        ..hmwss
        ..hmsss
        ..mssds
        .ggmsbbd
        .bbsssdd
    '''),
    'chest': (WOOD, '''
        ...hhhhhmmmmmm
        ..hmwhhhhhhmmmms
        .hhshhmmmmhsmmmms
        .hhshhhmmmhsmmmmss
        hhbswhhmmmhsmmmmss
        hhbsmmmmmmhsmmmsss
        mmbsmmmmmmhsmmsssd
        ddbddddgggdbdddddd
        sssbsssglgssbsssss
        sssbmmsgdgssbsssss
        sssbhmmgggmsbsssss
        sssbmmmmmmmmsssssd
        sssbsssssssssddddd
        dddbddddddddbddddd
    ''','''
        ..hhmmmm
        .hbhhhmbms
        hhbhmmmbmss
        mmbmmmmbmss
        ddddgggdddd
        ssbsgwgbsds
        ssbsgdgbsss
        ssbmgggbsss
        ddbssssbddd
    '''),
}

# Stair silhouettes share cold masonry. A separate warm arrow sits on the open side.
# Glyph and stone arrangement both reverse so the two directions read in silhouette.
def stairs(size, up):
    big = size == 20
    image = Image.new('RGBA',(size,size))
    d = ImageDraw.Draw(image)
    unit = 3 if big else 2
    x0,y0 = (2,13) if big else (1,8)
    tiers=4 if big else 3
    for tier in reversed(range(tiers)):
        x,y=x0+unit*tier,y0-unit*tier
        d.rectangle((x,y,x0+unit*tiers,y+unit),STEEL['s'])
        d.line((x,y,x0+unit*tiers-1,y),STEEL['h'])
        d.point((x,y),fill=STEEL['w'])
        d.line((x+1,y+unit-1,x0+unit*tiers,y+unit-1),STEEL['d'])
        d.line((x,y+1,x+unit-1,y+1),STEEL['m'])
    if not up:
        image=image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    d=ImageDraw.Draw(image)
    if big:
        if up:
            d.polygon([(3,6),(6,2),(9,6),(7,6),(7,10),(5,10),(5,6)],fill=STEEL['a'])
            d.line((4,6,6,3),STEEL['w'])
            d.line((7,7,7,10),STEEL['g'])
        else:
            d.polygon([(12,2),(14,2),(14,6),(16,6),(13,10),(10,6),(12,6)],fill=STEEL['a'])
            d.line((12,2,12,6),STEEL['w'])
            d.line((14,6,13,8),STEEL['g'])
    else:
        if up:
            d.polygon([(1,4),(3,1),(5,4),(4,4),(4,6),(2,6),(2,4)],fill=STEEL['a'])
            d.point((3,2),fill=STEEL['w'])
        else:
            d.polygon([(8,1),(10,1),(10,4),(11,4),(9,7),(7,4),(8,4)],fill=STEEL['a'])
            d.point((8,2),fill=STEEL['w'])
    return Image.fromarray(outline_deep(np.asarray(image)))


def cluster():
    image=Image.new('RGBA',(26,26))
    d=ImageDraw.Draw(image)
    def octagon(inset,bevel,fill):
        lo,hi=inset,25-inset
        d.polygon([(lo+bevel,lo),(hi-bevel,lo),(hi,lo+bevel),(hi,hi-bevel),
                   (hi-bevel,hi),(lo+bevel,hi),(lo,hi-bevel),(lo,lo+bevel)],fill=fill)
    octagon(0,5,'#442b2b')
    octagon(1,5,'#af783c')
    octagon(2,4,'#f3bf64')
    octagon(3,4,'#352944')
    octagon(4,3,'#253354')
    d.line((6,1,19,1),fill='#ffe6a0')
    d.line((1,6,1,17),fill='#eeca77')
    d.line((6,23,18,23),fill='#a16d44')
    return image


def other_signs():
    paper=dict(w='#fff1b2',h='#f1cc85',m='#dfaa65',s='#af7552',d='#80564b',
               r='#ab5045',g='#729066')
    all_maps=painted(20, '''
        hh.....hh........
        whhhhhhwh.....shh
        whhggghwhmmmmsmwh
        whggghhwhmhhhmhwh
        whgghhhwhhhhmmhwh
        whhhrrhwhhmmgghwh
        whhhhhrrmhmmgghwh
        whhhhhhwrrrmhhhwh
        whhmmhhwhmrmhhrwh
        whhmmhhwhhmrrrhwh
        whhhhmmwhhmmhrhwh
        whhhhhhwhhmmhhhwh
        whhhhhswhhmmhhmwh
        mmss...hhhhhhs.sh
        .........ss
    ''',paper)
    lock=painted(20,'''
        .....hhhh
        ...hwwhhmm
        ..hwh...mms
        ..wh.....ms
        ..hh.....ms
        ..hh.....ms
        .whhhhhhhmms
        whwwhhhhhhmms
        whhhhhmmmmmms
        hhhmmddmmmmms
        hhmmdssdmmsms
        hhmmdssdmmsms
        hhmmmddmmmsss
        hhmmsddmsssss
        hmmmmmmssssss
        .msssssssssd
    ''',GOLD)
    cave_geometry='''
        ...hhm
        ..hwhms
        .hwhmmss
        .hmdkkms
        hhmkkkksm
        hmkkkkkss
        mmkkkkksss
        mskkkkkkds
    '''
    rock=dict(w='#f7e8bd',h='#c0beb5',m='#88949a',s='#596572',d='#424251',k='#29262f')
    selected=dict(w='#fff0c0',h='#ffdc74',m='#dda23d',s='#926344',d='#604331',k='#29262f')
    # The selected arch carries a bright stone on its threshold as well as a gold face.
    selected_cave=painted(12,cave_geometry,selected)
    ImageDraw.Draw(selected_cave).line((4,9,8,9),fill=selected['h'])
    return {'all':all_maps,'lock':lock,'cluster':cluster(),
            'cave':painted(12,cave_geometry,rock),'cave_selected':selected_cave}


def legacy_drawings():
    from map_poi_services import drawings as service_drawings
    sprites = service_drawings()
    for key,(palette,large,small) in PRIMARY.items():
        sprites['map_poi_'+key]=painted(20,large,palette)
        sprites['map_poi_'+key+'_small']=painted(13,small,palette)
    for key,up in [('stairs_up',True),('stairs_down',False)]:
        sprites['map_poi_'+key]=stairs(20,up)
        sprites['map_poi_'+key+'_small']=stairs(13,up)
    sprites.update({'map_poi_'+key:image for key,image in other_signs().items()})
    return sprites


def exports():
    entries = json.loads((ROOT / 'art/assets.json').read_text())['assets']
    names = {entry['id'] for entry in entries if entry['id'].startswith('map_poi_')}
    picks = {path.stem: path for path in PICKS.glob('*.png')}
    unknown = picks.keys() - names
    if unknown:
        raise ValueError(f'Unregistered map signs: {sorted(unknown)}')
    data = {}
    special = {'map_poi_cave': 12, 'map_poi_cave_selected': 12, 'map_poi_cluster': 26}
    for name, path in picks.items():
        blob = path.read_bytes()
        size = special.get(name, 13 if name.endswith('_small') else 20)
        with Image.open(io.BytesIO(blob)) as image:
            alpha_values = set(image.convert('RGBA').getchannel('A').getdata())
            if image.format != 'PNG' or image.size != (size, size) or alpha_values != {0, 255}:
                raise ValueError(f'Expected a transparent, hard-edged {size}px map sign: {path}')
        data[name] = blob
    pending = names - picks.keys()
    if pending:
        legacy = legacy_drawings()
        for name in pending:
            # A sparse working tree can omit art-variants. Never overwrite a
            # selected export with its previous drawing when its source is absent.
            native = SPRITES / (name + '.png')
            if native.is_file():
                data[name] = native.read_bytes()
                with Image.open(io.BytesIO(data[name])) as image:
                    if image.size != legacy[name].size or image.convert('RGBA').tobytes() != legacy[name].tobytes():
                        raise ValueError(f'Missing picked source for changed export: {PICKS / native.name}')
            else:
                buffer = io.BytesIO()
                legacy[name].save(buffer, format='PNG', optimize=True)
                data[name] = buffer.getvalue()
    return data


def drawings():
    return {name: Image.open(io.BytesIO(data)).convert('RGBA') for name, data in exports().items()}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true', help='Verify the native export for each map sign')
    parser.add_argument('--out', type=Path, default=SPRITES)
    args = parser.parse_args()
    images = exports()
    if not args.check:
        args.out.mkdir(parents=True, exist_ok=True)
    for name, data in sorted(images.items()):
        path = args.out / (name + '.png')
        if args.check:
            if not path.is_file() or path.read_bytes() != data:
                raise SystemExit(f'Art differs: {path}')
        elif not path.is_file() or path.read_bytes() != data:
            path.write_bytes(data)
    print('Verified' if args.check else 'Exported', len(images), 'map and filter icons.')
