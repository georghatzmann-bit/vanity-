"""Packt alle Kacheln in zwei Textur-Stapel: tex/lagen_farbe.jpg (sRGB) und tex/lagen_nra.webp (R=Rauheit, G=Normal.y, B=AO, A=Normal.x) + lagen.json"""
import json,os
import numpy as np,cv2
from wz_lagen import KACHELN,LAGEN,LN
from wz_lib import OUT,R,srgb
from wz_tex import noise,normal,K as KA
D=OUT+'/tex';PH=R+'/game/assets/textures/ph';N=1024;SP,ZE=6,6
Q=dict(putz_alt=('plastered_wall_04',1,1),sandstein=('grey_plaster_03',1,1),ziegel=('clay_roof_tiles_03',0,1),holz=('wooden_planks',1,1),holz_alt=('medieval_wood',1,1),holz_lamelle=('synthetic_wood',1,1),eiche=('oak_wood_planks',1,1),beton=('concrete_wall_008',1,1),betonwand=('concrete_slab_wall',1,1),platten=('concrete_pavers_02',1,1),asphalt=('asphalt_04',1,1),pflaster=('square_brick_paving',1,1),kopfstein=('cobblestone_floor_08',0,1),terrazzo=('terrazzo_tiles',1,1),fliesen=('granite_tile',1,1),trapez=('box_profile_metal_sheet',1,1),tor=('painted_metal_shutter',1,1),kies=('gravel_floor_02',0,1),gras=('grass_ground',0,1),erde=('brown_mud_02',0,1),stoff=('denim_fabric',1,1),leder=('brown_leather',1,1))
lin=lambda c:np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
gam=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.clip(c,1e-9,None)**(1/2.4)-.055)
def rd(f):return cv2.resize(cv2.imread(f)[...,::-1],(N,N),interpolation=cv2.INTER_AREA).astype(np.float32)/255
def kachel(n):
    f1=np.ones((N,N,3),np.float32);nn=np.tile(np.float32([.5,.5,1]),(N,N,1));arm=np.tile(np.float32([1,1,0]),(N,N,1))
    if n=='weiss':return f1*.998,nn,arm
    if n=='edelstahl':
        s=cv2.resize(np.random.default_rng(1).random((256,16)).astype(np.float32),(N,N),interpolation=cv2.INTER_LINEAR);arm[...,1]=.30+.16*s;return f1*(.93+.07*s[...,None]),normal(s*1.4,1.)[...,::-1],arm
    if n in Q:
        t,ti,w=Q[n];d,k,a=(rd(f'{PH}/{t}/{q}.jpg') for q in('diff','nor_gl','arm'))
        if ti:
            L=lin(d);m=L.reshape(-1,3).mean(0);L=L/m*.5;y=L.mean(2,keepdims=True);sa={'terrazzo':1.,'fliesen':1.,'platten':.35,'pflaster':.45}.get(n,.75);L=y+(L-y)*sa
            if n=='sandstein':L*=(.86+.28*noise(N,300,71,4))[...,None]
            d=gam(np.clip(L,0,1))
        if w>1:
            g=lambda q:np.tile(cv2.resize(q,(N//w,N//w),interpolation=cv2.INTER_AREA),(w,w,1));d,k,a=g(d),g(k),g(a)
        return d,k,a
    e={'solar':'png','bleiglas':'png'}.get(n,'jpg');no=f'{KA}/{n}_nor.{e}';return rd(f'{KA}/{n}_diff.{e}'),rd(no) if os.path.exists(no) else nn,rd(f'{KA}/{n}_arm.{e}')
IMP='''[remap]

importer="%s"
type="%s"

[deps]

source_file="res://assets/models/wahrzeichen/tex/%s"

[params]

compress/mode=2
compress/high_quality=%s
mipmaps/generate=true
%s'''
def imp(f,arr=False,hq=False,nm=0):
    p=f'{D}/{f}.import'
    t=open(p).read() if os.path.exists(p) else ''
    if 'compress/mode=2' in t and(not arr or f'slices/vertical={ZE}\n' in t):return
    open(p,'w').write(IMP%('2d_array_texture' if arr else 'texture','CompressedTexture2DArray' if arr else 'CompressedTexture2D',f,'true' if hq else 'false',f'slices/horizontal={SP}\nslices/vertical={ZE}\n' if arr else f'compress/normal_map={nm}\ndetect_3d/compress_to=0\n'))
def packen():
    A=np.zeros((ZE*N,SP*N,3),np.uint8);B=np.zeros((ZE*N,SP*N,4),np.uint8);q=lambda a:np.clip(a*255+.5,0,255).astype(np.uint8)
    for i,n in enumerate(KACHELN):
        d,k,a=kachel(n);y,x=i//SP*N,i%SP*N;A[y:y+N,x:x+N]=q(d);B[y:y+N,x:x+N]=q(np.stack([a[...,1],k[...,1],a[...,0],k[...,0]],2))
    cv2.imwrite(D+'/lagen_farbe.jpg',A[...,::-1],[cv2.IMWRITE_JPEG_QUALITY,93]);cv2.imwrite(D+'/lagen_nra.webp',B[...,[2,1,0,3]],[cv2.IMWRITE_WEBP_QUALITY,86])
    imp('lagen_farbe.jpg',True);imp('lagen_nra.webp',True);imp('schilder.png',hq=True);imp('blatt.png');imp('rauschen.png');imp('wasser_nor.jpg',nm=1)
    json.dump([[n,KACHELN.index(k),*LAGEN[n][2:10]] for n,(k,*_) in LAGEN.items()],open(D+'/lagen.txt','w'));open(D+'/.gdignore','w').close() if 0 else None
    for f in('lagen_farbe.jpg','lagen_nra.webp'):print(f,'%.1f MB'%(os.path.getsize(D+'/'+f)/1e6))
if __name__=='__main__':packen()
