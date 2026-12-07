# Masks for the cartoon walk atlas: each pixel takes the class (skin, hair, main dye, trim dye, none)
# of the nearest colour among the standing sheet's pixels at about the same height in the cell (within
# 12 rows of each 8-row band: unbanded, the brown boots and trousers took the hair's shades).
# Usage (from the repo root): python3 tools/cartoon_walk_masks.py art/outfits/native/k_short_human_walk.png OUT
# then copy OUT/walk_{skin,hair,dye}.png to art/outfits/masks/k_short_human_walk_*.png.
from PIL import Image
import numpy as np, sys
A=np.array(Image.open(sys.argv[1]).convert('RGBA')); out_dir=sys.argv[2]
S=np.array(Image.open('art/outfits/native/k_short_human_stand.png').convert('RGBA'))
C=192
labels=np.zeros(S.shape[:2],int)
for k,name in enumerate(['skin','hair','dye'],1):
    M=np.array(Image.open(f'art/outfits/masks/k_short_human_stand_{name}.png').convert('RGBA'))
    on=(M[...,3]>0)&(labels==0)
    if name=='dye':
        labels[on&(M[...,0]>=M[...,1])]=3; labels[on&(M[...,0]<M[...,1])]=4
    else: labels[on]=k
sy=np.arange(S.shape[0])%C
sel=S[...,3]>0
scol=S[...,:3].astype(np.float32)
out=np.zeros(A.shape[:2],int)
ay=np.arange(A.shape[0])%C
band=8
for y0 in range(0,C,band):
    srows=np.where((sy>=y0-12)&(sy<y0+band+12))[0]
    ss=sel[srows]; cols=scol[srows][ss]; labs=labels[srows][ss]
    if len(cols)==0: continue
    arows=np.where((ay>=y0)&(ay<y0+band))[0]
    am=A[arows][...,3]>0
    acols=A[arows][...,:3][am].astype(np.float32)
    if len(acols)==0: continue
    uq,inv=np.unique(acols,axis=0,return_inverse=True)
    uc,cinv=np.unique(cols,axis=0,return_inverse=True)
    votes=np.zeros((len(uc),5),int); np.add.at(votes,(cinv.ravel(),labs),1); ul=votes.argmax(1)
    best=np.zeros(len(uq),int)
    for s in range(0,len(uq),1024):
        d=((uq[s:s+1024,None,:]-uc[None,:,:])**2).sum(2); best[s:s+1024]=ul[d.argmin(1)]
    blk=np.zeros(am.shape,int); blk[am]=best[inv.ravel()]
    out[arows]=np.where(am,blk,out[arows])
for name in ['skin','hair','dye']:
    m=np.zeros(A.shape,np.uint8)
    if name=='dye': m[out==3]=[255,0,0,255]; m[out==4]=[0,255,0,255]
    else: m[out==(1 if name=='skin' else 2)]=[255,255,255,255]
    Image.fromarray(m).save(f'{out_dir}/walk_{name}.png')
P=np.zeros(A.shape,np.uint8)
for k,c in {0:[40,40,40],1:[255,200,150],2:[255,80,0],3:[0,160,0],4:[220,220,0]}.items(): P[(out==k)&(A[...,3]>0)]=c+[255]
Image.fromarray(P).save(f'{out_dir}/classes_full.png')
