#!/usr/bin/env python3
"""Kleinkram-Materialien: baut die drei Textur-Felder (Albedo/Normal/ORM, 4x4 Lagen a 1024 px) fuer game/shaders/prop_pbr.gdshader.
Quellen: polyhaven.com + ambientcg.com (CC0) + eigene prozedurale Lagen. Ergebnis: game/assets/models/kleinkram/prop_{alb,nor,orm}.png
Albedo ist auf mittlere lineare Helligkeit 0.5 normiert; der Shader rechnet Albedo*2*Farbton -> der Farbton im Modell ist die echte Farbe."""
import os,io,sys,json,math,zipfile,urllib.request
import numpy as np,cv2
from scipy import ndimage as nd
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=R+'/game/assets/models/kleinkram/'
C=os.environ.get('ZT_SCRATCH','/tmp/claude-0/s/774785565310/scratchpad')+'/props_tex/';N=1024;UA={'User-Agent':'game-asset-builder/1.0'}
LAYERS=['galv','lack','plastik','bretter','holz','rinde','stirn','beton','naturstein','putz','stroh','gummi','alu','guss','stein','solar']
rng=np.random.default_rng(7)
def get(u,f):
    f=C+f
    if not os.path.exists(f):
        os.makedirs(os.path.dirname(f),exist_ok=True);b=urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=180).read();open(f,'wb').write(b)
    return f
def rd(f,s=N):
    im=cv2.imread(f,cv2.IMREAD_COLOR)[:,:,::-1].astype(np.float32)/255
    return cv2.resize(im,(s,s),interpolation=cv2.INTER_AREA)
def ph(n):
    F=json.load(urllib.request.urlopen(urllib.request.Request('https://api.polyhaven.com/files/'+n,headers=UA),timeout=60)) if not os.path.exists(C+f'ph/{n}/arm.jpg') else None
    for k,o in(('Diffuse','diff'),('nor_gl','nor'),('arm','arm')):
        if F:get(F[k]['2k']['jpg']['url'],f'ph/{n}/{o}.jpg')
    return [rd(C+f'ph/{n}/{o}.jpg') for o in('diff','nor','arm')]
def acg(n):
    z=zipfile.ZipFile(get(f'https://ambientcg.com/get?file={n}_1K-JPG.zip',f'acg/{n}.zip'));g=lambda s:next((x for x in z.namelist() if x.endswith(s+'.jpg')),None)
    def r(s,d):
        f=g(s)
        return np.full((N,N,3),d,np.float32) if f is None else cv2.resize(cv2.imdecode(np.frombuffer(z.read(f),np.uint8),1)[:,:,::-1].astype(np.float32)/255,(N,N),interpolation=cv2.INTER_AREA)
    no=r('NormalGL',.5) if g('NormalGL') else np.dstack([np.full((N,N),.5),np.full((N,N),.5),np.ones((N,N))]).astype(np.float32)
    return r('Color',.7),no,np.dstack([r('AmbientOcclusion',1.)[...,0],r('Roughness',.5)[...,0],r('Metalness',0.)[...,0]])
lin=lambda c:np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4);srgb=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.clip(c,1e-6,None)**(1/2.4)-.055)
def norm(a,desat=0.,contrast=1.,flat=0.):
    l=lin(a);Y=(l*[.2126,.7152,.0722]).sum(2,keepdims=True);l=l*(1-desat)+Y*desat;m=l.mean((0,1));m=m*0+Y.mean() if desat<.5 else m
    if flat>0: # grosse Helligkeitsflecken ausgleichen (kachelt sonst sichtbar)
        b=nd.gaussian_filter(Y[...,0],90,mode='wrap')[...,None];l=l*(1-flat+flat*Y.mean()/b)
    r=l/m;r=np.clip(1+(r-1)*contrast,.05,2.);r=r/r.mean((0,1),keepdims=True).mean();return srgb(np.clip(r*.5,0,1)).astype(np.float32)
def noise(s,oct=5,seed=0):
    r=np.random.default_rng(seed);o=np.zeros((N,N),np.float32);a=1.;t=0
    for i in range(oct):
        k=int(s*2**i)
        if k>N:break
        g=r.random((k,k)).astype(np.float32);g=np.pad(g,((2,2),(2,2)),'wrap');f=N/k;q=cv2.resize(g,None,fx=f,fy=f,interpolation=cv2.INTER_CUBIC);c=int(2*f);o+=a*(q[c:c+N,c:c+N]-.5);t+=a;a*=.5
    return o/t
def nfh(h,s=1.):
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*s;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*s;z=np.ones_like(h);l=np.sqrt(gx*gx+gy*gy+1);return np.dstack([-gx/l*.5+.5,gy/l*.5+.5,z/l*.5+.5]).astype(np.float32)
g3=lambda v:np.dstack([v,v,v]).astype(np.float32)
def galv():
    n=900;p=rng.random((n,2))*N;q=np.concatenate([p+[dx*N,dy*N] for dx in(-1,0,1) for dy in(-1,0,1)]);from scipy.spatial import cKDTree
    yy,xx=np.mgrid[0:N,0:N];d,i=cKDTree(q).query(np.dstack([xx,yy]).reshape(-1,2)+np.dstack([noise(16,3,1),noise(16,3,2)]).reshape(-1,2)*30);i=(i%n).reshape(N,N)
    s=rng.random(n)[i];an=rng.random(n)[i]*6.28;st=np.sin((xx*np.cos(an)+yy*np.sin(an))*.55)*.5
    v=1+(s-.5)*.16+st*.03+noise(4,6,3)*.35;v=np.clip(v,.5,1.5)
    return srgb(np.clip(g3(v/v.mean()*.5),0,1)),nfh(nd.gaussian_filter((s*1.2).astype(np.float32),1.2,mode='wrap')+noise(64,3,4)*.6,.35),np.dstack([np.ones((N,N)),np.clip(.42+(s-.5)*.16+noise(6,5,5)*.35,.2,.8),np.full((N,N),.92)])
def lack():
    b=noise(3,7,11);streak=cv2.resize(noise(64,4,12)[:,:],(N,N));streak=nd.uniform_filter1d(streak,160,axis=0,mode='wrap');v=1+b*.16+streak*.35
    peel=noise(128,3,13);chips=np.clip((noise(40,5,14)+noise(5,3,15)*.8-.47)*40,0,1);v=v*(1-chips*.55)
    return srgb(np.clip(g3(v/v.mean()*.5),0,1)),nfh(peel*.9-chips*.8,.5),np.dstack([1-chips*.2,np.clip(.36+b*.3+streak*.5+chips*.35,.12,.95),chips*.0])
def stirn():
    yy,xx=(np.mgrid[0:N,0:N]/N-.5)*2;r=np.hypot(xx,yy)+noise(4,4,21)*.12;th=np.arctan2(yy,xx);rings=.5+.5*np.sin(r*95+noise(8,3,22)*5);cr=np.zeros((N,N))
    for k in range(9):
        a=rng.random()*6.28;w=.010+rng.random()*.012;d=np.abs(np.angle(np.exp(1j*(th-a+noise(6,3,30+k)*.35))));cr=np.maximum(cr,np.clip(1-d*r/w,0,1)*np.clip((r-.05)*4,0,1)*np.clip((rng.random()*.5+.55-r)*8,0,1))
    bark=np.clip((r-.90)*18,0,1);v=.62+rings*.14-r*.10+noise(200,2,24)*.12;col=np.dstack([v,v*.80,v*.56])*(1-cr[...,None]*.75);col=col*(1-bark[...,None])+np.array([.22,.16,.12])*bark[...,None]*(1+noise(60,3,25)[...,None])
    return norm(np.clip(srgb(np.clip(col*.62,0,1)),0,1)),nfh(rings*.25-cr*2-bark*1.2+noise(120,3,26),1.4),np.dstack([1-cr*.7,np.full((N,N),.86),np.zeros((N,N))])
def solar():
    # ein Modul 1.0 x 1.7 m -> Lage zeigt 6 x 10 Zellen (u=Breite, v=Hoehe)
    u=np.linspace(0,1,N,endpoint=False);yy,xx=np.meshgrid(u,u,indexing='ij');fr=np.minimum(np.minimum(xx,1-xx)*1.0,np.minimum(yy,1-yy)*1.7);cx=(xx-.03)/.94*6%1;cy=(yy-.02)/.96*10%1;ins=(fr>.028)
    gap=np.maximum(np.abs(cx-.5),np.abs(cy-.5));corner=(np.abs(cx-.5)+np.abs(cy-.5));cell=(gap<.487)&(corner<.93)&ins;bus=(np.abs((cx*5)%1-.5)<.022)&cell;fing=(np.sin(cy*np.pi*2*26)>.86)&cell
    col=np.zeros((N,N,3));col[:]=(.70,.72,.74);ci=(np.floor((xx-.03)/.94*6)+np.floor((yy-.02)/.96*10)*7).astype(int)%64;var=(.85+rng.random(64)*.3)[ci]
    col[ins]=(.42,.44,.48);col=np.where(cell[...,None],np.dstack([.016*var,.030*var,.085*var]),col);col=np.where(fing[...,None],col*1.5+.006,col);col=np.where(bus[...,None],[.30,.32,.35],col);fm=(fr<=.028)
    # hier echte Farbe (Shader-Farbton = 0.5 -> x1)
    return srgb(np.clip(col,0,1)).astype(np.float32),nfh(nd.gaussian_filter((~ins).astype(np.float32)*3,1.5),.6),np.dstack([np.ones((N,N)),np.where(fm,.38,.09),np.where(fm,.9,0.)])
def main():
    A=np.zeros((N*4,N*4,3),np.uint8);B=A.copy();O=A.copy()
    def pick(n):
        if n in('galv','lack','stirn','solar'):return globals()[n]()
        if n=='plastik':a,b,o=acg('Plastic010');b=nfh(noise(170,2,40)*.8,.35);o[...,1]=np.clip(.48+noise(4,6,41)*.35,.2,.9);o[...,0]=1;o[...,2]=0;v=1+noise(3,7,42)*.14;return srgb(g3(v/v.mean()*.5)),b,o
        if n=='bretter':a,b,o=ph('wood_planks_grey');return norm(a,.85,1.),b,o
        if n=='holz':a,b,o=ph('fine_grained_wood');return norm(a,.72,1.1,.7),b,o
        if n=='rinde':a,b,o=ph('pine_bark');return norm(a,.45),b,o
        if n=='beton':a,b,o=ph('concrete_wall_008');return norm(a,.6,1.,.5),b,o
        if n=='naturstein':a,b,o=ph('stone_wall');return norm(a,.25),b,o
        if n=='putz':a,b,o=ph('white_stucco');return norm(a,.6,1.,.7),b,o
        if n=='stroh':a,b,o=acg('ThatchedRoof001A');return norm(a,.1),b,o
        if n=='gummi':a,b,o=acg('Rubber004');o[...,2]=0;return norm(a,.9),b,o
        if n=='alu':a,b,o=acg('Metal009');o[...,2]=.95;o[...,1]=np.clip(o[...,1]*.6+.28,0,1);o[...,0]=1;return norm(a,.9,.5,.8),b,o
        if n=='guss':a,b,o=acg('Metal024');h=noise(80,4,50);o[...,2]=.7;o[...,1]=np.clip(o[...,1]*.4+.42,0,1);o[...,0]=1;return norm(a,.7,.7,.6),nfh(h*1.4,1.),o
        if n=='stein':a,b,o=ph('rock_face_03');return norm(a,.75,.9,.5),b,o
    for i,n in enumerate(LAYERS):
        a,b,o=pick(n);y,x=i//4*N,i%4*N
        for D,s in((A,a),(B,b),(O,o)):D[y:y+N,x:x+N]=np.clip(np.nan_to_num(s)*255+.5,0,255).astype(np.uint8)
        print(n,'alb %.2f rau %.2f met %.2f'%(a.mean(),o[...,1].mean(),o[...,2].mean()))
    os.makedirs(OUT,exist_ok=True)
    for n,D in(('alb',A),('nor',B),('orm',O)):
        f=OUT+f'prop_{n}.jpg';cv2.imwrite(f,D[:,:,::-1],[cv2.IMWRITE_JPEG_QUALITY,93]);print(f,os.path.getsize(f)//1024,'KB')
        imp='''[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[deps]

source_file="res://assets/models/kleinkram/prop_%s.jpg"

[params]

compress/mode=2
compress/high_quality=%s
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/channel_pack=%d
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=4
slices/vertical=4
'''%(n,'true' if n!='orm' else 'false',1 if n!='alb' else 0)
        if not os.path.exists(f+'.import'):open(f+'.import','w').write(imp)
    cv2.imwrite(C+'kontakt.jpg',np.concatenate([cv2.resize(D[:,:,::-1],(1024,1024),interpolation=cv2.INTER_AREA) for D in(A,B,O)],1))
def netz():
    """6 Lagen 1024 px = 1 m: Maschendraht 50 mm, Doppelstabmatte 50x200, Staebe 120 mm, Ballnetz, Lattenzaun, Jaegerzaun. R = Deckung, G/B = Normale"""
    S=2;K=N*S;out=np.zeros((N*3,N*2,3),np.uint8)
    yy,xx=np.mgrid[0:K,0:K].astype(np.float32)/K
    def fertig(d,r,i,maske=None):
        # d = Abstand zur Drahtmitte in m, r = Radius
        cov=np.clip((r-d)*K+.5,0,1)*(1 if maske is None else maske);h=np.sqrt(np.clip(r*r-d*d,0,None));gx=(np.roll(h,-1,1)-np.roll(h,1,1))*K*.5;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*K*.5;l=np.sqrt(gx**2+gy**2+1)
        im=np.dstack([cov,-gx/l*.5+.5,gy/l*.5+.5]);im=cv2.resize(im,(N,N),interpolation=cv2.INTER_AREA);y,x=i//2*N,i%2*N;out[y:y+N,x:x+N]=np.clip(im*255+.5,0,255).astype(np.uint8)
    def masche(p,r,i):
        # Zickzackdraehte, die sich verhaken
        w=p*1.4142;a=np.abs(((xx+yy)/w*1.0)%1-.5)*w/1.4142;b=np.abs(((xx-yy)/w)%1-.5)*w/1.4142;fertig(np.minimum(a,b),r,i)
    P=1/14.;masche(P/1.0,.0017,0)
    v=np.abs((xx*20)%1-.5)/20;h=np.minimum(np.abs((yy*5)%1-.5)/5-.0045,1);h=np.abs(h);fertig(np.minimum(v,h),.0033,1)
    fertig(np.abs((xx*8)%1-.5)/8,.0068,2)
    q=1/9.;a=np.abs((xx*9)%1-.5)/9;b=np.abs((yy*9)%1-.5)/9;fertig(np.minimum(a,b),.0028,3)
    # Holzzaeune fuer die Ferne: Hoehe z = 1 - yy (Boden unten), Masse wie blender/kleinkram_modelle.py
    z=1-yy;band=lambda m_,h_:np.abs(z-m_)<h_;x=(xx*8)%1
    im=np.zeros((K,K,3),np.float32)+.5;im[:,:,0]=((np.abs(x-.5)/8<.0425)&(z>.05)&(z<.96))|(((band(.26,.0375))|(band(.74,.0375))));out[N*2:,:N]=np.clip(cv2.resize(im,(N,N),interpolation=cv2.INTER_AREA)*255+.5,0,255).astype(np.uint8)
    u=xx*7;q=.8*(z-.46)*6.8;f=2.5/17/math.hypot(1,.8);d=np.minimum(np.abs((u-q+.5)%1-.5),np.abs((u+q+.5)%1-.5))*f;h=np.minimum(np.abs(z-.24),np.abs(z-.66))-.009
    fertig(np.minimum(np.where((z>.06)&(z<.86),d,1),np.clip(h,0,1)),.019,5)
    f=OUT+'prop_netz.png';cv2.imwrite(f,out[:,:,::-1]);print(f,os.path.getsize(f)//1024,'KB')
    if not os.path.exists(f+'.import'):open(f+'.import','w').write(open(OUT+'prop_alb.jpg.import').read().replace('prop_alb.jpg','prop_netz.png').replace('horizontal=4','horizontal=2').replace('vertical=4','vertical=3'))
if '--netz' not in sys.argv:main()
netz()
