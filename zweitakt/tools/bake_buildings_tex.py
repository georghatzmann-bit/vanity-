#!/usr/bin/env python3
"""ZWEITAKT - Materialtexturen der Gebaeude -> game/baked/bld_raw/tex/<nn>_{alb,nor,orm}.png (1024^2, kachelbar).
Putz, Ziegel, Blech, Schindeln, Folie werden aus Hoehenfeldern errechnet; Stein/Holz/Beton stammen von polyhaven.com (CC0).
Albedo ist auf mittlere Helligkeit 0.5 (linear) normiert - der Farbton kommt je Haus aus den Daten."""
import os,sys,json,math,numpy as np,cv2,urllib.request
from scipy import ndimage as nd
from scipy.spatial import cKDTree
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));RAW=ROOT+'/game/baked/bld_raw';PH=ROOT+'/game/assets/textures/ph';OUT=RAW+'/tex'
os.makedirs(OUT,exist_ok=True);open(RAW+'/.gdignore','w').close();S=1024
sys.path.insert(0,ROOT+'/blender')
rng=np.random.default_rng(7)
def g(a,s):return nd.gaussian_filter(a,s,mode='wrap')
def noise(s,r=rng):
    a=g(r.standard_normal((S,S)),s);return (a-a.mean())/(a.std()+1e-9)
def fbm(s0,o=5,p=.55):return sum(noise(s0/2**k)*p**k for k in range(o))/1.6
def lin(a):return np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4)
def srgb(a):a=np.clip(a,0,1);return np.where(a<=.0031308,a*12.92,1.055*a**(1/2.4)-.055)
def nor(h,mx,my,k=1.):
    """h in m, mx/my = m je Pixel; +y = oben im Bild (OpenGL)"""
    dx=(np.roll(h,-1,1)-np.roll(h,1,1))/(2*mx)*k;dy=-(np.roll(h,-1,0)-np.roll(h,1,0))/(2*my)*k
    n=np.stack([-dx,-dy,np.ones_like(h)],2);return n/np.linalg.norm(n,axis=2,keepdims=True)
def ao(h,r,k):
    a=np.ones_like(h)
    for s in r:a-=np.clip((g(h,s)-h)*k/len(r),0,.8/len(r)*2)
    return np.clip(a,.15,1)
META=[]
def save(i,name,size,alb,n,a,ro,me=None,tint=(.5,.5,.5)):
    """alb: linear, wird auf Mittel .5 normiert"""
    alb=np.asarray(alb,float)
    if alb.ndim==2:alb=np.repeat(alb[...,None],3,2)
    m=alb.mean((0,1));alb=alb/m*.5
    me=np.zeros((S,S)) if me is None else me
    cv2.imwrite(f'{OUT}/{i:02d}_alb.png',(srgb(alb)[:,:,::-1]*255+.5).astype(np.uint8));cv2.imwrite(f'{OUT}/{i:02d}_nor.png',((n*.5+.5)[:,:,::-1]*255+.5).clip(0,255).astype(np.uint8))
    cv2.imwrite(f'{OUT}/{i:02d}_orm.png',(np.stack([me,np.broadcast_to(ro,(S,S)),a],2)*255+.5).clip(0,255).astype(np.uint8))
    META.append(dict(i=i,name=name,size=size,mean=[round(float(x),4) for x in (tint if tint else m)]));print(i,name,size,m.round(3))
def ph(i,name,src,size,rot=False,ns=1.,crop=None):
    d=RAW+'/ph/'+src
    if not os.path.exists(d+'/diff.jpg'):d=PH+'/'+src
    if not os.path.exists(d+'/diff.jpg'):
        d=RAW+'/ph/'+src;os.makedirs(d,exist_ok=True);U={'User-Agent':'game-asset-builder/1.0'};q=lambda u:urllib.request.urlopen(urllib.request.Request(u,headers=U),timeout=120).read()
        j=json.loads(q('https://api.polyhaven.com/files/'+src))
        for k,o in(('Diffuse','diff'),('nor_gl','nor_gl'),('arm','arm')):open(f'{d}/{o}.jpg','wb').write(q(j[k]['2k']['jpg']['url']))
    rd=lambda f:cv2.resize(cv2.imread(f'{d}/{f}.jpg'),(S,S),interpolation=cv2.INTER_AREA)[:,:,::-1]/255.
    A,N,R=lin(rd('diff')),rd('nor_gl')*2-1,rd('arm')
    if rot:   # 90 Grad drehen (Maserung quer)
        A=np.rot90(A);R=np.rot90(R);N=np.rot90(N);N=np.stack([-N[...,1],N[...,0],N[...,2]],2)
    N=N*[ns,ns,1];N/=np.linalg.norm(N,axis=2,keepdims=True)
    # grosse Helligkeitsflecken daempfen (weniger sichtbare Wiederholung)
    L=A.mean(2);A=A/(g(L,160)/L.mean())[...,None]**.7
    save(i,name,size,A,N,R[...,0],R[...,1],None,None)
def worley(n,wrap=S):
    p=rng.random((n,2))*wrap;P=np.concatenate([p+[dx*wrap,dy*wrap] for dx in(-1,0,1) for dy in(-1,0,1)]);k=np.arange(len(P))%n
    keep=(P>-20).all(1)&(P<wrap+20).all(1);P,k=P[keep],k[keep];t=cKDTree(P);yy,xx=np.mgrid[0:S,0:S]+.5;d,i=t.query(np.c_[xx.ravel(),yy.ravel()],k=2,workers=2);return d.reshape(S,S,2),k[i[:,0]].reshape(S,S)
def kratzputz():
    # 1.0 m: Koernung 2-3 mm, gekratzte Krater
    d,i=worley(110000);r=rng.random(110000)[i];b=np.sqrt(np.clip(1-(d[...,0]/2.5)**2,0,1))*(.45+.55*r);h=b*.0011+noise(1.2)*.00016+fbm(30)*.00022-.0012*np.clip(noise(3.2)-1.35,0,1.2)
    n=nor(h,1/S,1/S,.8);a=ao(h,(3,8),330)
    save(0,'kratzputz',1.0,.5+.035*(r-.5)+.03*noise(2)*.5+.006*fbm(60)-.10*np.clip((1-a),0,1),n,a,.93-.04*r)
def glattputz():
    h=noise(1.)*.00008+fbm(22,5,.6)*.00026;st=nd.gaussian_filter(rng.standard_normal((S,S)),(1.2,26),mode='wrap');h+=st/st.std()*.00012;n=nor(h,1.2/S,1.2/S,.9)
    save(1,'glattputz',1.2,.5+.006*fbm(70)+.012*noise(1.5),n,ao(h,(5,),240),.86+.03*noise(12)*.5)
def ziegel(i,name,kind,cols,rows,tw,rl,lip):
    import fenster as F
    yy,xx=np.mgrid[0:S,0:S];u=(xx+.5)/S*cols;v=(1-(yy+.5)/S)*rows     # v = dachaufwaerts
    W,Hh=tw*cols,rl*rows
    if kind=='biber':
        def cand(r):
            uu=u+.5*(r%2);f=uu%1;c=np.floor(uu)%cols;arc=.052/rl*(1-np.sqrt(np.clip(1-(2*f-1)**2,0,1)));return f,c,v-r-arc
        r0=np.floor(v);f1,c1,t1=cand(r0);f0,c0,t0=cand(r0-1);on=t1>=0
        f=np.where(on,f1,f0);c=np.where(on,c1,c0);t=np.where(on,t1,t0);rr=np.where(on,r0,r0-1)%rows
        gap=np.minimum(f,1-f)*tw;h=np.where(on,0,-lip*.9)*0+lip*(1-np.clip(t,0,1.6)*.62)-.004*np.exp(-(gap/.0022)**2)+.0012*np.sin(f*math.pi)
    else:
        r0=np.floor(v);t=v-r0;f=u%1;c=np.floor(u)%cols;rr=r0%rows;h=F.prof(kind,f)+lip*(1-t)-.0035*np.exp(-((f-(.995))/.012)**2)-.0035*np.exp(-((f-.005)/.012)**2)
        h=np.where(t<.035,h-.006*(1-t/.035)**2,h)
    id_=(rr*cols+c).astype(int);q=rng.random((3,rows*cols+cols));h=h+(q[0][id_]-.5)*.0025+(f-.5)*(q[1][id_]-.5)*.004;h+=noise(1.1)*.00014+noise(4)*.00016
    n=nor(h,W/S,Hh/S);a=ao(h,(5,14),42)
    dirt=np.clip(1-t*3.2,0,1)*.0+np.clip((t-.70)*2.8,0,1)*.16;alb=.5*(1+.20*(q[2][id_]-.5)+.05*fbm(40)+.05*noise(3)*.6)*(1-dirt)*(.55+.45*a)
    moos=np.clip(noise(5)*.7+noise(16)*.6-1.55,0,1)*np.clip(1.25-a+.2,0,1);al=np.stack([alb*(1-.25*moos),alb*(1-.05*moos),alb*(1-.45*moos)],2)
    save(i,name,[W,Hh],al,n,a,np.clip(.72+.10*q[1][id_]+.05*noise(3)+.15*moos,0,1))
def blech():
    # Trapezblech: 4 Sicken je 1,0 m, 30 mm tief (senkrecht laufend)
    x=(np.arange(S)+.5)/S*4%1;p=np.interp(x,[0,.18,.24,.76,.82,1],[0,0,1,1,0,0]);p=np.clip(p+.06*np.exp(-((x-.5)/.03)**2),0,1.1);h=np.tile(p*.028,(S,1));h=nd.gaussian_filter1d(h,2.0,axis=1,mode='wrap')
    yy,xx=np.mgrid[0:S,0:S];sc=np.zeros((S,S))
    for cx in(0,256,512,768):
        for cy in(170,682):
            d=np.hypot((xx-cx-0+512)%S-512,(yy-cy+512)%S-512);h+=.004*(d<5.5);sc=np.maximum(sc,(d<8)*1.)
    h+=fbm(40)*.00025;st=nd.gaussian_filter(rng.standard_normal((S,S)),(60,1.6),mode='wrap');st/=st.std()
    save(4+2,'trapezblech',1.0,.5+.012*st+.02*fbm(50)-.05*(1-np.clip(p,0,1))-.12*sc,nor(h,1/S,1/S),ao(h,(10,26),9),.42+.05*noise(10)*.5+.03*st,None)
def paneel():
    # Sandwichpaneel: glatte Kassetten 1,0 m hoch mit Fuge, feine Mikrolinierung (waagrecht verlegt)
    y=(np.arange(S)+.5)/S;h=np.zeros((S,S));h-=(.012*np.exp(-((((y+.5)%1)-.5)/.006)**4))[:,None];h+=(.0005*np.sin(y*math.pi*2*40))[:,None];h+=fbm(70)*.0004
    save(9,'paneel',1.0,.5+.02*fbm(60)-.2*(np.exp(-((((y+.5)%1)-.5)/.007)**4))[:,None],nor(h,1/S,1/S),ao(h,(6,),40),.38+.04*noise(9)*.5)
def schindel():
    # Faserzement-Schindeln 30x15 cm sichtbar, halber Versatz (Wand + Dach), 1.2 x 1.2 m
    yy,xx=np.mgrid[0:S,0:S];v=(1-(yy+.5)/S)*8;r=np.floor(v);t=v-r;u=(xx+.5)/S*4+.5*(r%2);c=np.floor(u)%4;f=u%1;id_=(r*4+c).astype(int);q=rng.random((3,40))
    h=.006*(1-t)-.004*np.exp(-(np.minimum(f,1-f)*.3/.0016)**2)+(q[0][id_]-.5)*.0014+noise(1.4)*.00012+noise(8)*.0002
    a=ao(h,(4,10),110);save(10,'schindel',1.2,.5*(1+.16*(q[1][id_]-.5)+.05*fbm(30)+.03*noise(2))*(.6+.4*a),nor(h,1.2/S,1.2/S),a,.7+.08*q[2][id_])
def folie():
    # Bitumen-/Kunststoffbahnen 1 m breit, 2 m Kachel
    x=(np.arange(S)+.5)/S*2%1;h=np.tile(.004*np.clip(1-np.abs(x-.05)/.05,0,1)**.3,(S,1))+noise(1.)*.0004+fbm(40)*.0016;pf=np.clip(fbm(90)-.4,0,1)
    save(15,'folie',2.0,.5+.05*fbm(80)+.05*noise(1.2)*.6-.05*pf,nor(h,2/S,2/S),ao(h,(6,),70),np.clip(.86-.25*pf,0,1))
if __name__=='__main__':
    kratzputz();glattputz();ph(2,'quader','sandstone_blocks_08',3.0);ph(3,'bruchstein','old_stone_wall',2.0);ph(4,'bretter_senkrecht','weathered_planks',2.0);ph(5,'bretter_waagrecht','weathered_plank_siding',1.57);blech();ph(7,'beton','concrete_wall_008',2.71)
    ph(8,'balken','rough_wood',.8,rot=True);paneel();schindel()
    ziegel(11,'pfanne','pfanne',4,4,.30,.34,.026);ziegel(12,'biber','biber',6,6,.18,.165,.026);ziegel(13,'falz','falz',4,4,.30,.34,.024);ph(14,'kies','gravel_floor_02',1.6);folie()
    META.sort(key=lambda m:m['i']);json.dump(META,open(OUT+'/meta.json','w'))
    if '--blatt' in sys.argv:
        R=[]
        for k in range(16):
            a=cv2.imread(f'{OUT}/{k:02d}_alb.png');n=cv2.imread(f'{OUT}/{k:02d}_nor.png');o=cv2.imread(f'{OUT}/{k:02d}_orm.png');L=(n[...,2]/127.5-1)*-.45+(n[...,1]/127.5-1)*.55+(n[...,0]/127.5-1)*.7;t=np.clip(lin(a/255.)*2*.42*(L.clip(0)[...,None]*1.15+.25*o[...,2:3]/255.),0,1);t=(srgb(t)*255).astype(np.uint8);z=t[:512,:512];cv2.putText(z,META[k]['name'],(8,30),0,.9,(0,0,255),2);R.append(z)
        cv2.imwrite(sys.argv[sys.argv.index('--blatt')+1],np.vstack([np.hstack(R[k:k+4]) for k in range(0,16,4)]))
