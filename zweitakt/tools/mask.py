import numpy as np,cv2,os
from scipy import ndimage as nd
W,H=3072,4096;OUT=__import__('os').environ.get('ZT_OUT','./out/alt/')
exg=np.load('out/exg.npy');chm=np.load('out/chm.npy');sm=nd.gaussian_filter(chm,.9)
rgb=np.zeros((H,W,3),np.float32)
for i in range(6):
    for j in range(8):
        t=cv2.imread(OUT+f'ortho/{i}_{j}.webp')[:,:,::-1];rgb[j*512:j*512+512,i*512:i*512+512]=cv2.resize(t,(512,512),interpolation=cv2.INTER_AREA)
R,G_,B_=rgb[...,0],rgb[...,1],rgb[...,2]
# Bodenmaske 2 m: R=Gras G=Erde/Acker B=befestigt A->Wald in 4. Kanal
sat=(rgb.max(2)-rgb.min(2))/(rgb.max(2)+1);v=rgb.max(2)
forest=nd.gaussian_filter((sm>5).astype(np.float32),2.5)
grass=np.clip((exg-.02)/.06,0,1);soil=np.clip(((R-B_)/(v+1)-.13)/.08,0,1)*(1-grass)
paved=np.clip(1-grass-soil,0,1)*np.clip(1.6-sat*6,0,1)
soil=np.clip(1-grass-paved,0,1)
m=np.stack([paved,soil,grass],2)*255 # BGR => R=grass,G=soil,B=paved
m=cv2.resize(m.astype(np.float32),(W//2,H//2),interpolation=cv2.INTER_AREA);f=cv2.resize(forest,(W//2,H//2),interpolation=cv2.INTER_AREA)
m=cv2.medianBlur(np.clip(m,0,255).astype(np.uint8),5).astype(np.float32);m=np.round(m/64)*63
cv2.imwrite(OUT+'mask.png',np.clip(m*(1-f[...,None]*.999),0,255).astype(np.uint8),[cv2.IMWRITE_PNG_COMPRESSION,9]);print('mask',os.path.getsize(OUT+'mask.png'))
