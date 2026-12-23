# Gelaende, Baeume, Hecken, Autos, Bodenmaske, Luftbildkacheln
import numpy as np,pickle,json,gzip,struct,os,cv2
from scipy import ndimage as nd
X0,Y0,W,H=488400,5404700,3072,4096
OUT=__import__('os').environ.get('ZT_OUT','./out/alt/')
dgm=np.load('out/dgm.npy');dom=np.load('out/dom.npy')
# --- Gelaende 2 m Raster (Stuetzpunkte auf Zellecken), Zeile 0 = Norden
g=nd.gaussian_filter(dgm,.8)
P=np.pad(g,1,mode='edge');corner=(P[:-1,:-1]+P[1:,:-1]+P[:-1,1:]+P[1:,1:])/4 # (H+1,W+1)
h=corner[::2,::2];print(h.shape)
np.save('out/h2.npy',h)
q=np.round((h-380)*100).astype(np.int32)
d=q.copy();d[:,1:]-=q[:,:-1];d[1:,0]-=q[:-1,0];z=((d<<1)^(d>>31)).astype(np.uint16)
raw=(z&255).astype(np.uint8).tobytes()+(z>>8).astype(np.uint8).tobytes()
open(OUT+'terrain.bin.gz','wb').write(gzip.compress(raw,9));print('terrain',os.path.getsize(OUT+'terrain.bin.gz'))
# --- Luftbild 1 m
big=np.zeros((H*2,W*2,3),np.uint8)
for i in range(6):
    for j in range(8):
        t=cv2.imread(f'dop/t_{i}_{j}.jpg');r=(7-j)*1024
        big[r:r+1024,i*1024:i*1024+1024]=cv2.resize(t,(1024,1024),interpolation=cv2.INTER_AREA)
seam=(Y0+H-5407000)*2
diffs=np.abs(big[seam-300:seam+300].astype(int)-big[seam-301:seam+299].astype(int)).mean((1,2));s=seam-300+int(diffs.argmax());print('seam',s,seam,diffs.max(),np.median(diffs))
A=big[s-120:s].reshape(-1,3).astype(float);B=big[s:s+120].reshape(-1,3).astype(float)
ma,sa,mb,sb=np.median(A,0),A.std(0),np.median(B,0),B.std(0);print(ma,sa,mb,sb)
gain=np.clip(sa/sb,.8,1.5);off=ma-mb*gain
def corr(img,row0,scale): # row0 = Bildzeile im 0.5m-Raster
    rows=row0+np.arange(img.shape[0])*scale;w=(rows>=s)[:,None,None]
    o=img.astype(np.float32);o=np.where(w,o*gain+off,o)
    o=255*np.clip(o/255,0,1)**1.12                       # etwas mehr Kontrast
    l=o.mean(2,keepdims=True);o=l+(o-l)*1.28             # Saettigung
    return np.clip(o,0,255).astype(np.uint8)
big=corr(big,0,1)
cv2.imwrite('out/ortho_prev.jpg',cv2.resize(big,(1152,1536),interpolation=cv2.INTER_AREA))
bl=pickle.load(open('out/blds.pkl','rb'))
hot=np.zeros((8,6),int)
for b in bl:
    c=b['fp'].centroid;hot[int((c.y-Y0)//512),int((c.x-X0)//512)]+=1
tot=0;hi=[]
os.makedirs(OUT+'ortho',exist_ok=True)
for i in range(6):
    for j in range(8):
        r=(7-j)*1024
        if hot[j,i]>=45:
            t=corr(cv2.imread(f'dop/t_{i}_{j}.jpg'),r,.5);hi.append((i,j));ql=62
        else:t=big[r:r+1024,i*1024:i*1024+1024];ql=62
        f=OUT+f'ortho/{i}_{7-j}.webp';cv2.imwrite(f,t,[cv2.IMWRITE_WEBP_QUALITY,ql]);tot+=os.path.getsize(f)
cv2.imwrite(OUT+'ortho/far.webp',cv2.resize(big,(1536,2048),interpolation=cv2.INTER_AREA),[cv2.IMWRITE_WEBP_QUALITY,70])
print('ortho MB',tot/1e6,'hi',hi)
# --- Masken
rgb=cv2.resize(big,(W,H),interpolation=cv2.INTER_AREA)[:,:,::-1].astype(np.float32)
R,G_,B_=rgb[...,0],rgb[...,1],rgb[...,2]
exg=(2*G_-R-B_)/(R+G_+B_+1)
bm=np.zeros((H,W),np.uint8)
def ring(co):return np.round(np.c_[np.array(co)[:,0]-X0,Y0+H-np.array(co)[:,1]]).astype(np.int32)
for b in bl:
    for p in(b['fp'].geoms if b['fp'].geom_type=='MultiPolygon' else [b['fp']]):cv2.fillPoly(bm,[ring(p.exterior.coords)],1)
bd=cv2.dilate(bm,np.ones((3,3),np.uint8))
chm=np.clip(dom-dgm,0,45);chm[bd>0]=0
np.save('out/chm.npy',chm);np.save('out/exg.npy',exg);np.save('out/bm.npy',bm)
green=nd.gaussian_filter(exg,1.2)
sm=nd.gaussian_filter(chm,.9)
pk=np.zeros_like(bm)
for lo,hi_,k in((2.6,8,3),(8,16,5),(16,46,7)):
    m=(sm==nd.maximum_filter(sm,size=k))&(sm>=lo)&(sm<hi_);pk|=m.astype(np.uint8)
ys,xs=np.nonzero(pk);ok=green[ys,xs]>.03;ys,xs=ys[ok],xs[ok]
hh=np.maximum(chm[ys,xs],sm[ys,xs]);lum=nd.gaussian_filter((R+G_+B_)/3,2)[ys,xs]
hsvb=(B_-R)[ys,xs]
o=np.argsort(-hh);keep=[];from scipy.spatial import cKDTree
pts=np.c_[xs,ys][o].astype(float);hs=hh[o];tk=cKDTree(pts);dead=np.zeros(len(o),bool)
nb=tk.query_ball_point(pts,np.clip(hs*.19,1.7,4.2))
for i in range(len(o)):
    if dead[i]:continue
    keep.append(i)
    for k in nb[i]:
        if k>i:dead[k]=True
keep=np.array(keep);print('trees',len(keep))
rng=np.random.default_rng(1)
K=o[keep];tx=xs[K]+rng.uniform(.1,.9,len(K));tz=ys[K]+rng.uniform(.1,.9,len(K));th=hh[K]
con=(lum[K]<np.percentile(lum[K],38))&(th>9)
rec=np.zeros(len(K),dtype=[('x','<u2'),('z','<u2'),('h','u1'),('t','u1')])
rec['x']=np.round(tx*20);rec['z']=np.round(tz*16);rec['h']=np.clip(th*5,0,255);rec['t']=con
# raeumlich sortieren -> besser packbar
rec=rec[np.lexsort((rec['x'],rec['z']//1024))]
open(OUT+'trees.bin.gz','wb').write(gzip.compress(b''.join(rec[k].tobytes() for k in('x','z','h','t')),9));print('trees bytes',os.path.getsize(OUT+'trees.bin.gz'))
# Hecken/Buesche in Ortsnaehe
town=nd.maximum_filter(bm[::4,::4],size=13).repeat(4,0).repeat(4,1)
bu=(sm>.55)&(sm<2.6)&(green>.05)&(town>0)
ys,xs=np.nonzero(bu&(((np.indices(bm.shape).sum(0))%2)==0));print('bush cand',len(ys))
sel=rng.random(len(ys))<min(1,45000/len(ys));ys,xs=ys[sel],xs[sel]
r2=np.zeros(len(ys),dtype=[('x','<u2'),('z','<u2'),('h','u1')]);r2['x']=np.round((xs+rng.random(len(xs)))*20);r2['z']=np.round((ys+rng.random(len(xs)))*16);r2['h']=np.clip(chm[ys,xs]*50,30,255)
open(OUT+'bushes.bin.gz','wb').write(gzip.compress(b''.join(r2[k].tobytes() for k in('x','z','h')),9));print('bush',len(r2),os.path.getsize(OUT+'bushes.bin.gz'))
# Autos: 1.1-2.4 m hoch, nicht gruen, 5-16 m2
car=((chm>1.0)&(chm<2.6)&(green<.045)).astype(np.uint8)
n,lab,st,ce=cv2.connectedComponentsWithStats(car,connectivity=4);C=[]
for i in range(1,n):
    if 5<=st[i,4]<=17 and max(st[i,2:4])<=6:
        yy,xx=np.nonzero(lab[st[i,1]:st[i,1]+st[i,3],st[i,0]:st[i,0]+st[i,2]]==i)
        q=np.c_[xx,yy].astype(float);q-=q.mean(0)
        w,v=np.linalg.eigh(q.T@q/len(q));
        if w[1]<w[0]*1.35:continue
        C.append((ce[i,0]+.5,ce[i,1]+.5,float(np.arctan2(v[1,1],v[0,1]))))
print('cars',len(C));json.dump([[round(a,1),round(b,1),round(c,2)] for a,b,c in C],open('out/cars.json','w'))
# Bodenmaske 2 m: R=Gras G=Erde/Acker B=befestigt A->Wald in 4. Kanal
sat=(rgb.max(2)-rgb.min(2))/(rgb.max(2)+1);v=rgb.max(2)
forest=nd.gaussian_filter((sm>5).astype(np.float32),2.5)
grass=np.clip((exg-.02)/.06,0,1);soil=np.clip(((R-B_)/(v+1)-.13)/.08,0,1)*(1-grass)
paved=np.clip(1-grass-soil,0,1)*np.clip(1.6-sat*6,0,1)
soil=np.clip(1-grass-paved,0,1)
m=np.stack([paved,soil,grass],2)*255 # BGR => R=grass,G=soil,B=paved
m=cv2.resize(m.astype(np.float32),(W//2,H//2),interpolation=cv2.INTER_AREA);f=cv2.resize(forest,(W//2,H//2),interpolation=cv2.INTER_AREA)
m=np.round(m/32)*32
cv2.imwrite(OUT+'mask.png',np.clip(m*(1-f[...,None]*.999),0,255).astype(np.uint8),[cv2.IMWRITE_PNG_COMPRESSION,9]);print('mask',os.path.getsize(OUT+'mask.png'))
