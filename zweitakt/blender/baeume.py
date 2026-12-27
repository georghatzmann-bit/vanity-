#!/usr/bin/env python3
"""NATUR - Pflanzenfabrik fuer ZWEITAKT: HEIMSHEIM.  Aufruf:  python3 blender/baeume.py <schritt...>
  laden      CC0-Vorlagen holen (ambientCG LeafSets/Bark, Poly Haven Rinden) -> $NATUR_TMP
  zweige     Zweig-Karten je Art aus einzelnen Blaettern/Nadeln aufbauen und mit Cycles backen (Farbe+Alpha, Normale, AO)
  baeume     Baeume, Hecken, Buesche, Graeser in 3 Stufen erzeugen -> game/assets/models/natur/*.vmesh
  fern       Impostor-Ansichten (12 Richtungen x 2 Hoehenwinkel) aus dem Nahmodell backen
Danach packt game/dev-Skript 'tools/pack_natur' (in bake_nature.py) alles in BC7-Texturfelder.
Modellachsen: hier Z hoch, -Y vorn; beim Schreiben -> Godot (x, z, -y)."""
import sys,os,math,json,urllib.request,zipfile,io
import numpy as np
os.environ.setdefault('OPENCV_IO_ENABLE_OPENEXR','1')
import cv2
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TMP=os.environ.get('NATUR_TMP','/tmp/claude-0/s/774785565310/scratchpad/natur')
OUT=R+'/game/assets/models/natur'
UA={'User-Agent':'game-asset-builder/1.0'}
TW=1024                                   # Kantenlaenge eines Zweig-Atlas (4 Zellen)
IW,IH,INA,INE=160,256,12,2                # Impostor: Zellgroesse, Azimute, Hoehenwinkel
IEL=(4.0,38.0)                            # Hoehenwinkel der Ansichten in Grad
s2l=lambda c:np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4)
l2s=lambda c:np.where(c<=.0031308,c*12.92,1.055*np.maximum(c,1e-9)**(1/2.4)-.055)
nz=lambda v:v/np.maximum(np.linalg.norm(v,axis=-1,keepdims=True),1e-9)

# ---------------------------------------------------------------- Vorlagen
LEAF=('001','002','003','004','009','010','014','016','019','024')
BARK_PH=('bark_brown_02','bark_willow_02','japanese_sycamore','sakura_bark','tree_bark_03','pine_bark','bark_platanus')
def get(u,f):
    if os.path.exists(f) and os.path.getsize(f)>0:return f
    os.makedirs(os.path.dirname(f),exist_ok=True)
    b=urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=180).read();open(f+'.part','wb').write(b);os.replace(f+'.part',f);return f
def laden():
    for n in LEAF:
        d=f'{TMP}/acg/LeafSet{n}'
        if not os.path.exists(f'{d}/LeafSet{n}_1K-JPG_Color.jpg'):
            z=zipfile.ZipFile(get(f'https://ambientcg.com/get?file=LeafSet{n}_1K-JPG.zip',f'{TMP}/acg/LeafSet{n}.zip'));os.makedirs(d,exist_ok=True)
            for m in z.namelist():
                if m.endswith('.jpg') and '/' not in m:open(f'{d}/{m}','wb').write(z.read(m))
    for n in BARK_PH:
        F=json.load(urllib.request.urlopen(urllib.request.Request('https://api.polyhaven.com/files/'+n,headers=UA),timeout=60))
        for k,o in(('Diffuse','diff'),('nor_gl','nor'),('AO','ao'),('Rough','rough')):
            if k in F:get(F[k]['1k']['jpg']['url'],f'{TMP}/rinde/{n}_{o}.jpg')
    F=json.load(urllib.request.urlopen(urllib.request.Request('https://api.polyhaven.com/files/fern_02',headers=UA),timeout=60))
    for k,o in(('Diffuse','diff'),('nor_gl','nor'),('Alpha','alpha')):get(F[k]['2k']['jpg']['url'],f'{TMP}/farn/{o}.jpg')
    if not os.path.exists(f'{TMP}/rinde/Bark001_1K-JPG_Color.jpg'):
        z=zipfile.ZipFile(get('https://ambientcg.com/get?file=Bark001_1K-JPG.zip',f'{TMP}/rinde/Bark001.zip'))
        for m in z.namelist():
            if m.endswith('.jpg') and '/' not in m:open(f'{TMP}/rinde/{m}','wb').write(z.read(m))
    print('Vorlagen vollstaendig')

def leaves_of(sid,color):
    """Einzelblaetter eines LeafSets: [(uv-Rechteck, Seitenverhaeltnis)], Bildpfad farbangepasst auf Zielfarbe (sRGB)"""
    p=f'{TMP}/acg/LeafSet{sid}/LeafSet{sid}_1K-JPG_'
    c=cv2.imread(p+'Color.jpg')[:,:,::-1].astype(np.float32)/255;a=cv2.imread(p+'Opacity.jpg',0)
    if sid=='019':c,a=[cv2.rotate(q,cv2.ROTATE_90_CLOCKWISE) for q in(np.ascontiguousarray(c),a)]   # Spitze nach oben
    n,lab,st,ce=cv2.connectedComponentsWithStats((a>128).astype(np.uint8));h,w=a.shape;L=[]
    big=np.median([s[4] for s in st[1:] if s[4]>2000])
    for i in range(1,n):
        x,y,ww,hh,ar=st[i]
        if ar<big*.45:continue
        cn,_=cv2.findContours((lab==i).astype(np.uint8),cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_SIMPLE);m=max(cn,key=cv2.contourArea)
        L.append(dict(uv=(x/w,1-(y+hh)/h,(x+ww)/w,1-y/h),asp=ww/hh,sol=cv2.contourArea(m)/max(cv2.contourArea(cv2.convexHull(m)),1)))
    m=a>128;lin=s2l(c);mean=lin[m].mean(0);tgt=s2l(np.array(color)/255.)
    lum=lin.mean(2,keepdims=True);ml=lum[m].mean()
    # Helligkeitsstruktur (Adern) behalten, Farbe weitgehend auf Zielton ziehen
    out=np.clip((lin/mean*.45+np.clip(lum/ml,.3,2.2)*.55)*tgt,0,1)
    k=cv2.erode(m.astype(np.uint8),np.ones((3,3),np.uint8))>0
    o=out.copy();src=(~k).astype(np.uint8);_,idx=cv2.distanceTransformWithLabels(src,cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL)
    ys,xs=np.nonzero(k);ln=np.zeros(idx.max()+1,np.int64);ln[idx[ys,xs]]=ys*w+xs;o=out.reshape(-1,3)[ln[idx]].reshape(out.shape)
    f=f'{TMP}/work/leaf_{sid}_{"_".join(str(int(v)) for v in color)}.png';os.makedirs(os.path.dirname(f),exist_ok=True)
    rgba=np.dstack([np.round(l2s(o)*255),a]).astype(np.uint8);cv2.imwrite(f,rgba[:,:,[2,1,0,3]])
    return f,L,p+'NormalGL.jpg'

# ---------------------------------------------------------------- Zweig-Geometrie (Karte liegt in XY, Wuchsrichtung +Y, Blick von +Z)
class Geo:
    def __init__(s):s.v=[];s.f=[];s.uv=[];s.c=[];s.n=0
    def add(s,v,f,uv,c):
        v=np.asarray(v,float);s.v.append(v);s.f.append(np.asarray(f)+s.n);s.uv.append(np.asarray(uv,float));s.c.append(np.broadcast_to(np.asarray(c,float),(len(v),4)));s.n+=len(v)
def frame(d,up):
    d=nz(np.asarray(d,float));r=np.cross(d,up);l=np.linalg.norm(r)
    r=r/l if l>1e-6 else np.array([1.,0,0]);return r,d,np.cross(r,d)
def add_leaf(g,p,d,nrm,ln,leaf,tint,rng,curl=.25,fold=.22,wid=1.):
    """Blatt als gewoelbtes Netz 3x5 mit Mittelrippenknick"""
    r,d,n=frame(d,nrm);w=ln*leaf['asp']*wid;u0,v0,u1,v1=leaf['uv'];V=[];U=[]
    for j in range(5):
        t=j/4;z=-curl*ln*t*t;yy=ln*(t-.08*curl*t*t)
        for i in range(3):
            s=i-1;V.append(p+d*yy+r*(s*w*.5)+n*(z+abs(s)*fold*w*.5*(1-.3*t)));U.append((u0+(u1-u0)*i/2,v0+(v1-v0)*t))
    F=[(a,a+1,a+4,a+3) for j in range(4) for a in(j*3,j*3+1)]
    g.add(V,F,U,(*tint,1.))
def add_tube(g,P,rad,col,seg=5):
    P=np.asarray(P,float);n=len(P);rad=np.broadcast_to(rad,n);T=nz(np.gradient(P,axis=0));up=np.array([.13,.21,.97]);V=[]
    a=np.arange(seg)/seg*2*math.pi
    for i in range(n):
        r,_,k=frame(T[i],up);V.append(P[i]+(np.cos(a)[:,None]*r+np.sin(a)[:,None]*k)*rad[i])
    V=np.concatenate(V);F=[(i*seg+j,i*seg+(j+1)%seg,(i+1)*seg+(j+1)%seg,(i+1)*seg+j) for i in range(n-1) for j in range(seg)]
    g.add(V,F,np.zeros((len(V),2)),(*col,0.))
def add_needles(g,P,D,N,ln,wd,cols):
    """viele Nadeln auf einmal: schmale gefaltete Streifen"""
    P=np.asarray(P);D=nz(D);S=nz(np.cross(D,N));Nn=np.cross(S,D);ln=np.broadcast_to(ln,len(P))[:,None];wd=np.broadcast_to(wd,len(P))[:,None]
    a=P-S*wd*.5;b=P+S*wd*.5;m=P+D*ln*.6-Nn*ln*.03;c=m+S*wd*.45;d=m-S*wd*.45;e=P+D*ln-Nn*ln*.12
    V=np.stack([a,b,c,d,e],1).reshape(-1,3);k=np.arange(len(P))[:,None]*5
    F4=k+np.array([[0,1,2,3]]);F3=k+np.array([[3,2,4]]);C=np.repeat(np.c_[cols,np.zeros(len(P))],5,0)
    g.v.append(V);g.f.append(F4+g.n);g.f.append(F3+g.n);g.uv.append(np.zeros((len(V),2)));g.c.append(C);g.n+=len(V)
def bez(p0,d,ln,n,rng,wig=.06,droop=0.):
    t=np.linspace(0,1,n)[:,None];d=nz(np.asarray(d,float));s=np.array([-d[1],d[0],0]);w=np.cumsum(rng.normal(0,wig,(n,1)),0);w-=w[0]
    return np.asarray(p0)+d*ln*t+s*w*ln*.3+np.array([0,-droop,0])*ln*t*t+np.array([0,0,1])*np.cumsum(rng.normal(0,wig*.4,(n,1)),0)*ln*.3

def twig_broad(g,L,rng,cfg,base,size,sc):
    """Laubzweig: Achse, Seitentriebe, wechselstaendige Blaetter in mehreren Ebenen. size = Zellgroesse (1.0), sc = Blattlaenge relativ zur Zelle"""
    lf=cfg['leaf']*sc;stem=np.array(cfg['stem'])/255.;stem=s2l(stem);ax=bez((base[0],base[1]+.0*size,0),(rng.uniform(-.06,.06),1,0),size*.80,9,rng)
    add_tube(g,ax,np.linspace(.0075,.0022,9)*size,stem);sh=[(ax,1.)]
    n=cfg.get('side',7);sg=1
    for i in range(n):
        t=.10+.80*(i+rng.uniform(-.25,.25))/n;k=t*8;j=int(min(k,7));p=ax[j]+(ax[j+1]-ax[j])*(k-j);sg=-sg
        a=math.radians(rng.uniform(*cfg.get('ang',(38,62))));ln=size*(.50*math.sin(math.pi*min(1,.30+.62*t))+.05)*rng.uniform(.82,1.1)
        P=bez(p+np.array([0,0,rng.uniform(-.05,.05)*size]),(sg*math.sin(a),math.cos(a),rng.uniform(-.2,.2)),ln,6,rng,droop=cfg.get('droop',0));add_tube(g,P,np.linspace(.0042,.0014,6)*size,stem*rng.uniform(.8,1.1),4);sh.append((P,ln/size))
        if ln>.3*size:
            for q in(.35,.62):
                b=P[int(q*5)];aa=a*.35+rng.uniform(-.25,.25)-.75*rng.choice([-1,1]);PP=bez(b,(sg*math.sin(aa),math.cos(aa),rng.uniform(-.2,.3)),ln*.42,4,rng);add_tube(g,PP,np.linspace(.0026,.0012,4)*size,stem,3);sh.append((PP,ln*.42/size))
    for P,l in sh:
        m=max(3,int(l*size/(lf*cfg.get('gap',.33))));s=1
        for i in range(m+1):
            t=min(1,(i+.35)/m);k=t*(len(P)-1);j=int(min(k,len(P)-2));p=P[j]+(P[j+1]-P[j])*(k-j);d=nz(P[j+1]-P[j]);s=-s
            side=np.array([d[1],-d[0],0])*s;a=math.radians(rng.uniform(35,72)) if i<m else rng.uniform(-.2,.2)
            dd=d*math.cos(a)+side*math.sin(a)+np.array([0,-cfg.get('hang',.15),rng.uniform(-.55,.25)])
            nn=np.array([rng.normal(0,.42),rng.normal(.12,.42),1.]);le=L[rng.integers(len(L))]
            age=.82+.30*t*l+rng.normal(0,.10);hue=rng.normal(0,.045);tint=np.clip(np.array([1+hue*1.6,1,1-hue])*age,.45,1.5)
            q=p+nz(dd)*lf*.22;add_tube(g,[p,q],.0011*size,stem*1.3+[0,.04,0],3)
            add_leaf(g,q+np.array([0,0,rng.uniform(0,.05)*size]),dd,nn,lf*rng.uniform(.72,1.12),le,tint,rng,curl=rng.uniform(.05,.45),fold=rng.uniform(.08,.34),wid=cfg.get('wid',1.))
def twig_spray(g,L,rng,cfg,base,size,sc):
    """Zweige aus fertigen Trieb-Fotos (Thuja, Liguster/Buchs)"""
    stem=s2l(np.array(cfg['stem'])/255.);ax=bez((base[0],base[1],0),(0,1,0),size*.72,8,rng);add_tube(g,ax,np.linspace(.008,.003,8)*size,stem)
    for i in range(cfg.get('n',26)):
        t=rng.uniform(.02,1)**.9;k=t*7;j=int(min(k,6));p=ax[j]+(ax[j+1]-ax[j])*(k-j);s=rng.choice([-1,1]);a=math.radians(rng.uniform(8,68))*(1-.6*t);ln=cfg['leaf']*sc*rng.uniform(.75,1.15)
        d=np.array([s*math.sin(a),math.cos(a),rng.uniform(-.3,.2)]);b=p+np.array([s*rng.uniform(0,.16)*size*(1-t),0,rng.uniform(-.06,.10)*size]);le=L[rng.integers(len(L))];v=rng.uniform(.68,1.18)
        add_leaf(g,b,d,np.array([rng.normal(0,.4),rng.normal(0,.3),1]),ln,le,np.array([v*(1+rng.normal(0,.05)),v,v]),rng,curl=rng.uniform(.0,.3),fold=rng.uniform(0,.2))
def twig_conifer(g,L,rng,cfg,base,size,sc):
    stem=s2l(np.array(cfg['stem'])/255.);tc=s2l(np.array(cfg['color'])/255.);kind=cfg['kind'];ax=bez((base[0],base[1],0),(0,1,0),size*.84,10,rng,wig=.03);sh=[(ax,.84,.006)];sg=1
    n=cfg['side']
    for i in range(n):
        t=.05+.86*i/n+rng.uniform(-.02,.02);k=t*9;j=int(min(k,8));p=ax[j]+(ax[j+1]-ax[j])*(k-j);sg=-sg;a=math.radians(rng.uniform(*cfg['ang']))
        ln=(.52*(1-t)**.75+.07)*rng.uniform(.8,1.1);P=bez(p,(sg*math.sin(a),math.cos(a),rng.uniform(-.12,.12)),ln*size,6,rng,wig=.04,droop=cfg.get('droop',0));sh.append((P,ln,.0032))
        if ln>.17:
            s3=1
            for q in np.arange(.22,.95,.17 if kind!='laerche' else .3):
                j2=q*5;jj=int(min(j2,4));b=P[jj]+(P[jj+1]-P[jj])*(j2-jj);s3=-s3;a2=a*sg+s3*math.radians(rng.uniform(36,55));l2=ln*(.42*(1-q)+.12);sh.append((bez(b,(math.sin(a2),math.cos(a2),rng.uniform(-.1,.1)),l2*size,4,rng,wig=.03),l2,.0022))
    PP=[];DD=[];NN=[];CC=[];LL=[]
    for P,l,r in sh:
        add_tube(g,P,np.linspace(r,r*.45,len(P))*size,stem*rng.uniform(.7,1.1),4)
        nl=cfg['needle'];cnt=int(l*cfg['dens']);t=rng.random(cnt)
        if kind=='kiefer':t=.45+.55*t**.8 if l>.3 else t*.9+.1
        if kind=='laerche':t=np.round(t*l*26)/(l*26)
        t=np.clip(t,0,.999);k=t*(len(P)-1);j=k.astype(int);d=P[j+1]-P[j];p=P[j]+d*(k-j)[:,None];d=nz(d);o=nz(np.cross(d,[0.,0,1]));u=np.cross(o,d)
        ph=rng.random(cnt)*2*math.pi
        if kind=='fichte':ph=np.where(rng.random(cnt)<.72,rng.normal(0,.55,cnt)+np.where(rng.random(cnt)<.5,0,math.pi),ph)   # Nadeln gescheitelt
        rad=np.cos(ph)[:,None]*o+np.sin(ph)[:,None]*u;fw=rng.uniform(*cfg['lean'],cnt)[:,None];nd=nz(d*fw+rad)
        fw=rng.normal(0,1,(cnt,3))*.12;PP.append(p);DD.append(nd+fw);NN.append(np.tile([0,0,1.],(cnt,1))+rng.normal(0,.5,(cnt,3)));tip=(t[:,None]*l*1.2)
        v=np.clip(.62+.42*np.sin(ph)[:,None]*.5+.42*tip+rng.normal(0,.13,(cnt,1)),.3,1.7);CC.append(tc*v*np.array([1+0*v[:,0],1+0*v[:,0],1-.12*tip[:,0]]).T);LL.append(nl*rng.uniform(.7,1.15,cnt)*(1-.25*t))
    add_needles(g,np.concatenate(PP),np.concatenate(DD),np.concatenate(NN),np.concatenate(LL)*size*sc,cfg['nw']*size*sc,np.concatenate(CC))

# Arten: Blattvorlage, Zielfarbe (sRGB-Albedo, gedaempft wie im Luftbild), Blattlaenge relativ zur ~1-m-Karte
ART={
 'linde':  dict(set='004',color=(92,116,52),leaf=.120,stem=(84,72,54),wid=1.12,hang=.35,side=7,gap=.36),
 'ahorn':  dict(set='010',color=(84,110,46),leaf=.150,stem=(92,78,58),hang=.25,side=6,gap=.34,wid=1.),
 'buche':  dict(set='024',color=(76,101,42),leaf=.092,stem=(86,78,68),hang=.12,side=9,gap=.36,ang=(42,66)),
 'eiche':  dict(set='016',color=(86,103,46),leaf=.120,stem=(88,78,62),hang=.05,side=7,gap=.27),
 'birke':  dict(set='014',color=(104,124,60),leaf=.080,stem=(70,56,46),hang=.55,side=11,gap=.33,ang=(24,44),droop=.18),
 'apfel':  dict(set='003',color=(96,113,64),leaf=.092,stem=(92,80,66),wid=1.45,hang=.05,side=7,gap=.34),
 'kirsche':dict(set='001',color=(78,102,44),leaf=.120,stem=(94,70,60),hang=.45,side=7,gap=.36),
 'hasel':  dict(set='009',color=(88,108,50),leaf=.125,stem=(98,82,60),wid=1.0,hang=.2,side=7,gap=.32),
 'hain':   dict(set='014',color=(80,106,46),leaf=.078,stem=(84,74,60),hang=.05,side=9,gap=.34),
 'liguster':dict(set='002',color=(78,98,44),leaf=.30,stem=(90,80,60),fn='spray',n=34),
 'thuja':  dict(set='019',color=(74,94,48),leaf=.33,stem=(88,66,46),fn='spray',n=64),
 'fichte': dict(fn='conifer',kind='fichte',color=(63,84,50),stem=(98,74,52),side=20,ang=(46,62),needle=.036,nw=.0042,dens=560,lean=(.55,1.1),droop=.05),
 'kiefer': dict(fn='conifer',kind='kiefer',color=(82,100,66),stem=(120,88,62),side=9,ang=(28,58),needle=.092,nw=.0040,dens=620,lean=(.5,1.5)),
 'laerche':dict(fn='conifer',kind='laerche',color=(104,126,64),stem=(112,90,68),side=22,ang=(44,74),needle=.046,nw=.0044,dens=900,lean=(-.2,.9),droop=.14),
 'farn':   dict(fn='foto',color=(84,112,44)),
}
ARTEN=list(ART)
CELL=.5
def build_twig_geo(name):
    """4 Zellen: 0/1 = Nahzweige (1 Karte ~ 1 m), 2/3 = Astkarten fuer LOD1/2 (1 Karte ~ 2.4 m)"""
    c=ART[name];rng=np.random.default_rng(abs(hash(name))%1000 if False else sum(map(ord,name)));g=Geo();L=None;img=None;nor=None
    if 'set' in c:
        img,L,nor=leaves_of(c['set'],c['color']);L=sorted(L,key=lambda q:-q['sol'])[:max(3,int(len(L)*.75))]
    fn={'spray':twig_spray,'conifer':twig_conifer}.get(c.get('fn'),twig_broad)
    for i in range(4):
        base=(.25+.5*(i%2),.5*(1-i//2)+.012);k=len(g.v)
        if i<2:fn(g,L,rng,c,base,CELL*.95,CELL*(1.0 if c.get('fn')!='conifer' else 1/CELL))
        else:
            # Astkarte: mehrere kleine Zweige an einem gemeinsamen Ast
            stem=s2l(np.array(c['stem'])/255.);ax=bez((base[0],base[1],-.03),(0,1,0),CELL*.62,8,rng);add_tube(g,ax,np.linspace(.0062,.002,8)*CELL,stem*.8);s=1
            T=np.linspace(.04,1,10 if c.get('fn')!='conifer' else 9)
            for t in T:
                s=-s;kk=t*7;j=int(min(kk,6));p=ax[j]+(ax[j+1]-ax[j])*(kk-j);sz=CELL*(.50-.12*t)*rng.uniform(.9,1.08);a=(math.radians(rng.uniform(42,66))*s*(1-t*.95)) if t<1 else 0
                g2=Geo();fn(g2,L,rng,c|dict(side=max(4,int(c.get('side',7)*.6)),n=int(c.get('n',20)*.45),dens=c.get('dens',0)*.55,gap=c.get('gap',.33)*1.15,nw=c.get('nw',0)*1.5),(0,0),sz,sz*(1.0 if c.get('fn')!='conifer' else 1/sz)*1.12)
                V=np.concatenate(g2.v);ca,sa=math.cos(-a),math.sin(-a);z=rng.uniform(-.03,.05);V=np.c_[V[:,0]*ca-V[:,1]*sa+p[0],V[:,0]*sa+V[:,1]*ca+p[1],V[:,2]+z]
                dark=.78+.3*(z+.03)/.08;C=np.concatenate(g2.c).copy();C[:,:3]*=dark
                g.v.append(V);g.f+= [f+g.n for f in g2.f];g.uv+=g2.uv;g.c.append(C);g.n+=len(V)
        # weich auf die Zelle begrenzen, damit nichts abgeschnitten wirkt
        for q in range(k,len(g.v)):
            V=g.v[q];cx=base[0];x=V[:,0]-cx;lim=CELL*.485;V=V.copy();V[:,0]=cx+lim*np.tanh(x/lim*1.02);y=V[:,1]-(base[1]-.012);V[:,1]=(base[1]-.012)+np.where(y>CELL*.86,CELL*.86+CELL*.125*np.tanh((y-CELL*.86)/(CELL*.125)),y);V[:,1]=np.maximum(V[:,1],base[1]-.010);g.v[q]=V
    return g,img,nor

# ---------------------------------------------------------------- Blender-Helfer
def scene(w,h,spp,threads=2):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;bpy.context.preferences.view.show_splash=False;s.render.engine='CYCLES';s.cycles.samples=spp;s.cycles.use_denoising=False;s.cycles.device='CPU'
    s.render.resolution_x=w;s.render.resolution_y=h;s.render.film_transparent=True;s.view_settings.view_transform='Raw';s.render.threads_mode='FIXED';s.render.threads=threads
    s.render.image_settings.file_format='OPEN_EXR';s.render.image_settings.color_depth='16';s.render.image_settings.color_mode='RGBA';s.cycles.max_bounces=0;s.cycles.transparent_max_bounces=64;s.cycles.pixel_filter_type='BLACKMAN_HARRIS';s.cycles.filter_width=1.2
    s.render.use_persistent_data=True;s.world=bpy.data.worlds.new('w');return bpy,s
def mesh_obj(bpy,name,V,Fs,uv,col,nrm=None,extra=None):
    m=bpy.data.meshes.new(name);F=[f for a in Fs for f in np.atleast_2d(a).tolist()];m.from_pydata(np.asarray(V).tolist(),[],F)
    li=np.zeros(len(m.loops),np.int32);m.loops.foreach_get('vertex_index',li)
    u=m.uv_layers.new(name='uv');u.data.foreach_set('uv',np.asarray(uv,np.float32)[li].ravel())
    for n,d in({'col':col}|(extra or {})).items():
        a=m.attributes.new(n,'FLOAT_COLOR','POINT');dd=np.asarray(d,np.float32);dd=np.c_[dd,np.ones(len(dd))] if dd.shape[1]==3 else dd;a.data.foreach_set('color',dd.ravel())
    if nrm is not None:
        a=m.attributes.new('sn','FLOAT_VECTOR','POINT');a.data.foreach_set('vector',np.asarray(nrm,np.float32).ravel())
    m.polygons.foreach_set('use_smooth',np.ones(len(m.polygons),bool));m.update();o=bpy.data.objects.new(name,m);bpy.context.collection.objects.link(o);return o
def rd(f):
    import bpy
    i=bpy.data.images.load(f,check_existing=False);i.colorspace_settings.name='Non-Color';w,h=i.size;a=np.empty(w*h*4,np.float32);i.pixels.foreach_get(a);bpy.data.images.remove(i);return a.reshape(h,w,4)[::-1].copy()

def farn_bild():
    """Farnwedel aus dem Foto (Poly Haven fern_02, CC0) in 4 Zellen, Stielansatz unten Mitte"""
    c=cv2.imread(f'{TMP}/farn/diff.jpg')[:,:,::-1].astype(np.float32)/255;a=cv2.imread(f'{TMP}/farn/alpha.jpg',0).astype(np.float32)/255;n=cv2.imread(f'{TMP}/farn/nor.jpg')[:,:,::-1].astype(np.float32)/127.5-1
    m,L,st,_=cv2.connectedComponentsWithStats((cv2.morphologyEx(a,cv2.MORPH_CLOSE,np.ones((9,9)))>.4).astype(np.uint8));o=np.argsort(-st[1:,4])[:4]+1;C=np.zeros((TW,TW,3),np.float32);A=np.zeros((TW,TW),np.float32);N=np.zeros((TW,TW,3),np.float32);N[...,2]=1;h=TW//2
    for i,j in enumerate(o):
        x,y,w,hh=st[j,:4];k=(L[y:y+hh,x:x+w]==j);sc=(h-14)/hh;W_=max(8,int(w*sc*1.12));f=lambda q:cv2.resize(q,(W_,h-14),interpolation=cv2.INTER_AREA);al=f(a[y:y+hh,x:x+w]*k);x0=(i%2)*h+h//2-W_//2;y0=(i//2)*h+10;q=slice(y0,y0+h-14),slice(x0,x0+W_);C[q]=f(s2l(c[y:y+hh,x:x+w]));A[q]=al;N[q]=nz(f(n[y:y+hh,x:x+w]))
    k=A>.5;t=s2l(np.array(ART['farn']['color'])/255.);C*=(.65+.35*t/np.maximum(C[k].mean(0),1e-3))*(t.mean()/((C[k].mean(0)*(.65+.35*t/np.maximum(C[k].mean(0),1e-3))).mean()));C=np.clip(C,0,1);np.savez_compressed(f'{TMP}/work/zweig_farn.npz',col=C.astype(np.float16),a=A.astype(np.float16),n=N.astype(np.float16),ao=np.ones((TW,TW),np.float16));print('farn Deckung',round(float(k.mean()),2),'Farbe',np.round(l2s(C[k].mean(0))*255).astype(int))
def zweige(names):
    for name in names:
        if ART[name].get('fn')=='foto':farn_bild();continue
        g,img,nor=build_twig_geo(name);bpy,s=scene(TW,TW,40);o=mesh_obj(bpy,name,np.concatenate(g.v),g.f,np.concatenate(g.uv),np.concatenate(g.c))
        cam=bpy.data.cameras.new('c');cam.type='ORTHO';cam.ortho_scale=1.0;co=bpy.data.objects.new('c',cam);co.location=(.5,.5,5);bpy.context.collection.objects.link(co);s.camera=co
        m=bpy.data.materials.new('m');m.use_nodes=True;t=m.node_tree;t.nodes.clear();N=t.nodes.new;out=N('ShaderNodeOutputMaterial');mix=N('ShaderNodeMixShader');tr=N('ShaderNodeBsdfTransparent');em=N('ShaderNodeEmission');L=t.links.new
        at=N('ShaderNodeAttribute');at.attribute_name='col';L(tr.outputs[0],mix.inputs[1]);L(em.outputs[0],mix.inputs[2]);L(mix.outputs[0],out.inputs[0])
        if img:
            ti=N('ShaderNodeTexImage');ti.image=bpy.data.images.load(img);ti.interpolation='Linear';mu=N('ShaderNodeMix');mu.data_type='RGBA';mu.blend_type='MULTIPLY';mu.inputs[0].default_value=1;L(ti.outputs[0],mu.inputs[6]);L(at.outputs['Color'],mu.inputs[7])
            sel=N('ShaderNodeMix');sel.data_type='RGBA';L(at.outputs['Alpha'],sel.inputs[0]);L(at.outputs['Color'],sel.inputs[6]);L(mu.outputs[2],sel.inputs[7]);col=sel.outputs[2]
            th=N('ShaderNodeMath');th.operation='GREATER_THAN';th.inputs[1].default_value=.5;L(ti.outputs[1],th.inputs[0]);sa=N('ShaderNodeMix');sa.data_type='FLOAT';L(at.outputs['Alpha'],sa.inputs[0]);sa.inputs[2].default_value=1;L(th.outputs[0],sa.inputs[3]);L(sa.outputs[0],mix.inputs[0])
        else:col=at.outputs['Color'];mix.inputs[0].default_value=1
        o.data.materials.append(m);R_=[]
        gm=N('ShaderNodeNewGeometry');fl=N('ShaderNodeVectorMath');fl.operation='MULTIPLY_ADD';fl.inputs[1].default_value=(.5,.5,.5);fl.inputs[2].default_value=(.5,.5,.5);L(gm.outputs['Normal'],fl.inputs[0]);nn=fl.outputs[0]
        ao=N('ShaderNodeAmbientOcclusion');ao.samples=8;ao.inputs['Distance'].default_value=.06
        for k,so in(('col',col),('nor',nn),('ao',ao.outputs['AO'])):
            L(so,em.inputs[0]);s.render.filepath=f'{TMP}/work/{name}_{k}.exr'
            if k=='ao':s.cycles.samples=24
            bpy.ops.render.render(write_still=True);R_.append(rd(s.render.filepath))
        c,n,a=R_;al=np.clip(c[...,3],0,1);un=lambda q:q[...,:3]/np.maximum(q[...,3:],1e-3)
        ao=np.clip(un(a)[...,0],0,1);co_=un(c)*(.55+.45*ao)[...,None];nn=un(n)*2-1;nn[...,2]=np.abs(nn[...,2]);nn=nz(nn)
        np.savez_compressed(f'{TMP}/work/zweig_{name}.npz',col=co_.astype(np.float16),a=al.astype(np.float16),n=nn.astype(np.float16),ao=ao.astype(np.float16))
        print(name,'Deckung je Zelle',[round(float((al[(i//2)*512:(i//2)*512+512,(i%2)*512:(i%2)*512+512]>.5).mean()),2) for i in range(4)],'Farbe',np.round(l2s(co_[al>.6].mean(0))*255).astype(int),flush=True)


# ---------------------------------------------------------------- Rinde: 8 Schichten (kachelbar)
RINDE=('linde','obst','buche','kirsche','eiche','birke','kiefer','fichte','schnitt')
def schnitt_bild():
    """Hirnholz: Jahresringe, Trockenrisse, Saegespuren, Kern dunkler; Scheibe fuellt das ganze Bild"""
    n=1024;rng=np.random.default_rng(4);y,x=(np.mgrid[0:n,0:n]+.5)/n*2-1;no=lambda s:gaussian_filter(rng.normal(size=(n,n)),s,mode='wrap')*s*2.4;x=x+.035;y=y-.02;a=np.arctan2(y,x);wob=.035*np.sin(3*a+1)+.022*np.sin(5*a+2)+.012*no(28);r=np.hypot(x,y)*(1+wob)
    u=r*30+1.3*np.interp(r,np.linspace(0,1.5,40),np.cumsum(rng.normal(0,.35,40)));f=u%1;ring=np.clip(f**2.2,0,1)*(1-np.clip((f-.93)/.07,0,1));kern=np.clip((.52-r)/.14,0,1);c=np.array([214,176,122.])/255*(1-.0*r)[...,None]*np.ones((n,n,1));c=c*(1-kern[...,None]*(1-np.array([.80,.66,.52])))*(1-ring[...,None]*(1-np.array([.72,.60,.45])))*(1+.05*no(2)[...,None])*(1+.10*no(40)[...,None])
    ri=np.zeros((n,n))
    for k in range(9):
        w=rng.uniform(-3.14,3.14);r0,r1=rng.uniform(.02,.4),rng.uniform(.55,1.05);d=np.abs(((a-w+.05*np.sin(r*9+k)+3.14159)%6.28318)-3.14159)*r;ri=np.maximum(ri,np.clip(1-d/(.006+.010*np.clip(r-r0,0,1)),0,1)*(r>r0)*(r<r1))
    c*=(1-.75*ri)[...,None];grau=np.clip(.35+.25*no(50),0,.7)[...,None];c=c*(1-grau)+c.mean(2,keepdims=True)*np.array([.97,.95,.90])*.86*grau;sg=np.sin((x*.8+y*.6)*150+2*no(30))*.5;h=-.25*ring-1.6*ri+.05*sg+.05*no(1.5);gy,gx=np.gradient(h);k=9.;N=nz(np.dstack([-gx*k,gy*k,np.ones((n,n))]));return np.clip(c,0,1).astype(np.float32),N.astype(np.float32),np.clip(1-.8*ri,.1,1).astype(np.float32)
def rinde_bild(name):
    """-> Farbe (sRGB float), Normale (xyz -1..1), AO, je 1024x1024"""
    if name=='schnitt':return schnitt_bild()
    def ph(n,o):
        i=cv2.imread(f'{TMP}/rinde/{n}_{o}.jpg');return cv2.resize(i,(1024,1024))[:,:,::-1].astype(np.float32)/255
    def tone(c,rgb,sat=1.,con=1.):
        l=s2l(c);m=l.mean((0,1));g=l.mean(2,keepdims=True)/m.mean();q=l/m;q=g+(q-g)*sat;q=1+(q-1)*con;return np.clip(l2s(np.clip(q,.05,4)*s2l(np.array(rgb)/255.)),0,1)
    src=dict(linde='bark_brown_02',obst='bark_willow_02',buche='japanese_sycamore',kirsche='sakura_bark',birke='sakura_bark',kiefer='pine_bark',fichte='bark_platanus')
    if name=='eiche':
        q=f'{TMP}/rinde/Bark001_1K-JPG_'
        c=cv2.imread(q+'Color.jpg')[:,:,::-1].astype(np.float32)/255;n=cv2.imread(q+'NormalGL.jpg')[:,:,::-1].astype(np.float32)/255;d=cv2.imread(q+'Displacement.jpg',0).astype(np.float32)/255;ao=np.clip(.35+1.2*d,0,1);c,n,ao=[np.concatenate([q,q],1) if q.shape[1]==512 else q for q in(c,n,ao)]
        return tone(c,(104,97,86),.8,.85),n*2-1,ao
    c,n,ao=ph(src[name],'diff'),ph(src[name],'nor')*2-1,ph(src[name],'ao')[...,0]
    if name=='linde':return tone(c,(98,90,74),.6,.9),n,ao
    if name=='obst':return tone(c,(108,100,88),.7,.95),n,ao
    if name=='buche':
        n=n*[.45,.45,1];return tone(c,(128,127,117),.35,.30),nz(n),.6+.4*ao
    if name=='kirsche':return tone(c,(104,82,72),.8,1.),n,ao
    if name=='kiefer':return tone(c,(124,90,66),.95,1.),n,ao
    if name=='fichte':return tone(c,(96,82,70),.7,1.1),n,ao
    if name=='birke':
        rng=np.random.default_rng(5)
        def wn(sx,sy,k):
            a=rng.normal(size=(1024,1024));return _norm(cv2.GaussianBlur(np.tile(a,(3,3)).astype(np.float32),(0,0),sigmaX=sx,sigmaY=sy)[1024:2048,1024:2048])*k
        _norm=lambda a:(a-a.mean())/a.std()
        base=np.array([.80,.785,.74])*(1+.045*wn(60,14,1)[...,None])+np.array([.03,.005,-.03])*wn(90,90,1)[...,None]
        li=np.clip((wn(26,1.6,1)-1.35)*2.2,0,1);bl=np.clip((wn(34,20,1)+.45*wn(7,3,1)-1.55)*2.6,0,1);dark=np.maximum(li*.62,bl)[...,None]
        c=base*(1-dark)+np.array([.16,.14,.125])*(1+.25*wn(3,5,1)[...,None])*dark;h=-(li*.35+bl)*1.0+.08*wn(8,2,1)*bl
        gx=np.roll(h,-1,1)-np.roll(h,1,1);gy=np.roll(h,-1,0)-np.roll(h,1,0);return np.clip(c,0,1),nz(np.dstack([-gx*1.6,gy*1.6,np.ones_like(h)])),np.clip(1-.5*dark[...,0],0,1)

# ---------------------------------------------------------------- Baumgeruest
from scipy.spatial import cKDTree
from scipy.ndimage import map_coordinates,gaussian_filter
UP=np.array([0,0,1.])
class Skel:
    """Knoten mit Elter, Radius"""
    def __init__(s):s.p=[];s.par=[]
def colonize(rng,trunk,pts,D,di,dk,trop=.12,maxit=90,noise=.18):
    P=[np.array(q,float) for q in trunk];par=[-1]+list(range(len(trunk)-1));A=np.asarray(pts,float);kids=[set() for _ in P];lead=len(P)
    for it in range(maxit):
        if len(A)==0:break
        T=cKDTree(np.array(P));d,i=T.query(A);m=d<di
        if not m.any():
            k=i[np.argmin(d)];q=P[k]+nz(A[np.argmin(d)]-P[k])*D;P.append(q);par.append(int(k));kids.append(set());continue
        dirs={}
        for a,k in zip(A[m],i[m]):dirs.setdefault(int(k),[]).append(a)
        new=0
        for k,L in dirs.items():
            v=nz(np.array(L)-P[k]).sum(0);v=nz(nz(v)+UP*trop+rng.normal(0,noise,3));q=P[k]+v*D
            if any(np.linalg.norm(P[c]-q)<D*.45 for c in kids[k]):continue
            P.append(q);par.append(k);kids.append(set());kids[k].add(len(P)-1);new+=1
        d,_=cKDTree(np.array(P)).query(A);A=A[d>dk]
        if not new:break
    return np.array(P),np.array(par)
def radii(P,par,rb,ex=2.3):
    n=len(P);w=np.zeros(n);ch=[[] for _ in range(n)]
    for i in range(1,n):ch[par[i]].append(i)
    for i in range(n-1,-1,-1):w[i]=max(1.,sum(w[c] for c in ch[i])) if ch[i] else 1.
    r=w**(1/ex);return r/r[0]*rb,w,ch
def chains(P,r,ch,rmin):
    out=[];st=[(0,None)]
    while st:
        i,pp=st.pop();L=[pp] if pp is not None else [];L.append(i);
        while ch[i]:
            c=sorted(ch[i],key=lambda k:-r[k]);st+= [(k,i) for k in c[1:]];i=c[0];L.append(i)
        rr=np.array([r[k] for k in L]);
        if pp is not None:rr[0]=min(rr[0],rr[1]*1.15)
        k=np.argmax(rr<rmin) if (rr<rmin).any() else len(L)
        if k>=2:out.append((np.array([P[j] for j in L[:k]]),rr[:k],pp is None))
    return out
def rdp(P,tol):
    keep=np.zeros(len(P),bool);keep[[0,-1]]=1;st=[(0,len(P)-1)]
    while st:
        a,b=st.pop()
        if b<=a+1:continue
        d=P[b]-P[a];l=np.linalg.norm(d);q=P[a+1:b]-P[a];h=np.linalg.norm(np.cross(q,d/l),axis=1) if l>1e-6 else np.linalg.norm(q,axis=1);k=int(np.argmax(h))
        if h[k]>tol:keep[a+1+k]=1;st+= [(a,a+1+k),(a+1+k,b)]
    return keep
class Mesh:
    """Sammelpuffer: pos,nrm,tan,uv,uv2(Schicht,Typ),col(AO,Phase,Flattern,Biegung)"""
    def __init__(s):s.a=[[] for _ in range(6)];s.f=[];s.n=0
    def add(s,p,n,t,uv,lay,typ,col,f):
        k=len(p);s.a[0].append(p);s.a[1].append(n);s.a[2].append(t);s.a[3].append(uv);s.a[4].append(np.tile([lay,typ],(k,1)));s.a[5].append(col);s.f.append(np.asarray(f)+s.n);s.n+=k
    def done(s):return [np.concatenate(x) for x in s.a]+[np.concatenate(s.f)]
    def tris(s):return sum(len(f) for f in s.f)
def tube(M,P,r,lay,seg,rng,H,root=False,flare=1.,tex=.9,twist=0.,gnarl=0.,aof=None):
    """Ast/Stamm als Schlauch mit Rindenkoordinaten; Wurzelanlauf am Stammfuss"""
    n=len(P);T=nz(np.gradient(P,axis=0));R=np.cross(T[0],[.31,.95,.05]);R=nz(R);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1))];ph=rng.uniform(0,6.28);a=np.arange(seg+1)/seg*2*math.pi
    rep=max(1,round(2*math.pi*r[0]/tex));vs=rep/(2*math.pi*max(r[0],.02)) if r[0]>.09 else 1/tex;V=[];N=[];TT=[];U=[]
    for i in range(n):
        R=nz(R-T[i]*(R@T[i]));B=np.cross(T[i],R);d=np.cos(a)[:,None]*R+np.sin(a)[:,None]*B;rr=np.full(seg+1,r[i])
        if root:
            h=max(P[i][2],0);fl=math.exp(-h/(.9*r[0]+.12))*flare;rr=rr*(1+fl*(.42+.30*np.cos(5*a+ph)+.16*np.cos(3*a+ph*2)));rr*=1+.035*np.sin(4*a+ph+h*1.1)*(1-.3*fl)
        if gnarl:rr=rr*(1+gnarl*np.sin(3*a+ph+L[i]*2.1)+gnarl*.6*np.sin(5*a-ph+L[i]*3.3))
        dr=(r[min(i+1,n-1)]-r[max(i-1,0)])/max(L[min(i+1,n-1)]-L[max(i-1,0)],1e-4)
        V.append(P[i]+d*rr[:,None]);N.append(nz(d-T[i]*dr));TT.append(np.c_[-np.sin(a)[:,None]*R+np.cos(a)[:,None]*B,np.ones(seg+1)]);U.append(np.c_[a/(2*math.pi)*rep,np.full(seg+1,-L[i]*vs)])
    V=np.concatenate(V);z=V[:,2];q=seg+1;F=np.array([(i*q+j,(i+1)*q+j+1,i*q+j+1) for i in range(n-1) for j in range(seg)]+[(i*q+j,(i+1)*q+j,(i+1)*q+j+1) for i in range(n-1) for j in range(seg)])
    ao=np.ones(len(V));
    if root:ao=.45+.55*np.clip(z/.6,0,1)
    if aof:ao=ao*(.25+.75*aof(V,np.concatenate(N)))
    M.add(V,np.concatenate(N),np.concatenate(TT),np.concatenate(U),lay,0,np.c_[ao,np.full(len(V),rng.random()),np.zeros(len(V)),np.clip(np.linalg.norm(V[:,:2]-0,axis=1)/6,0,1)*(0 if root else 1)],F)

UVB={}
def cell_uv(art,k):
    """enger Ausschnitt der Zelle: (u0,v0,u1,v1) + Anteil Breite/Hoehe an der Zelle"""
    if (art,k) not in UVB:
        a=np.load(f'{TMP}/work/zweig_{art}.npz')['a'].astype(np.float32);x0,y0=(k%2)*512,(k//2)*512;b=a[y0:y0+512,x0:x0+512]>.25;ys,xs=np.nonzero(b);l,r,t=max(xs.min()-3,0),min(xs.max()+4,512),max(ys.min()-3,0)
        hw=max(256-l,r-256);l,r=max(256-hw,0),min(256+hw,512);UVB[art,k]=((x0+l)/1024,(y0+508)/1024,(x0+r)/1024,(y0+t)/1024,(r-l)/512,(508-t)/512)
    return UVB[art,k]
def cards(M,art,lay,B,D,N,S,CC,cen,rad,rng,cells=(0,1),fold=.22,mode='x',ao=None,sw=(.42,.40,.18),flut=1.,nup=0.):
    """Blattkarten: Fusspunkt B, Richtung D, Flaechennormale N, Laenge S; CC=Klumpenmitte je Karte; Normale = Mischung aus Klumpen-, Kronen- und Kartennormale"""
    m=len(B);D=nz(D);X=nz(np.cross(D,N));N=np.cross(X,D);k=rng.choice(cells,m);uv=np.array([cell_uv(art,int(q)) for q in k]);w=(S*uv[:,4])[:,None];l=(S*uv[:,5])[:,None]
    if mode=='x':   # laengs geknickt: 3 Spalten x 2 Reihen
        cu=np.array([0,.5,1,0,.5,1]);cv=np.array([0,0,0,1,1,1.]);dz=np.array([-1,0,-1,-1,0,-1.])*fold
        F=np.array([[0,4,1],[0,3,4],[1,5,2],[1,4,5]])
    elif mode=='y': # quer gebogen: 2 Spalten x 3 Reihen (haengende Nadelzweige)
        cu=np.array([0,1,0,1,0,1.]);cv=np.array([0,0,.5,.5,1,1.]);dz=np.array([-.3,-.3,.35,.35,-.9,-.9])*fold;F=np.array([[0,3,1],[0,2,3],[2,5,3],[2,4,5]])
    else:cu=np.array([0,1,0,1.]);cv=np.array([0,0,1,1.]);dz=np.zeros(4);F=np.array([[0,3,1],[0,2,3]])
    q=len(cu);P=B[:,None]+X[:,None]*((cu-.5)[None,:,None]*w[:,None])+D[:,None]*(cv[None,:,None]*l[:,None])+N[:,None]*(dz[None,:,None]*w[:,None])
    flip=rng.random(m)<.5;U=np.stack([np.where(flip[:,None],uv[:,2:3]+(uv[:,0:1]-uv[:,2:3])*cu,uv[:,0:1]+(uv[:,2:3]-uv[:,0:1])*cu),uv[:,1:2]+(uv[:,3:4]-uv[:,1:2])*cv],2)
    n1=nz(P-CC[:,None]);n2=nz((P-cen)/rad);sg=np.sign((N*n2.mean(1)).sum(1))[:,None];n3=(N*sg)[:,None]*np.ones((1,q,1))
    nn=nz(n1*sw[0]+n2*sw[1]+n3*sw[2]+UP*nup).reshape(-1,3);P=P.reshape(-1,3);tx=np.repeat(X*np.where(flip,-1,1)[:,None],q,0);tx=nz(tx-nn*(tx*nn).sum(1,keepdims=True));hand=np.repeat(np.where(flip,-1.,1.),q)
    a=ao(P,nn) if ao else np.ones(len(P));ph=np.repeat(rng.random(m),q);fl=np.tile(.25+.75*cv,m)*flut
    M.add(P,nn,np.c_[tx,hand],U.reshape(-1,2),lay,1,np.c_[a,ph,fl,np.clip(np.linalg.norm(P[:,:2],axis=1)/6,0,1)],(np.arange(m)[:,None,None]*q+F[None]).reshape(-1,3))
def ao_field(B,D,S,cov=.42,h=.55,k=.62,floor=.10):
    """Kronenverschattung: Blattflaechendichte im Raster, Lichteinfall aus 30 Himmelsrichtungen"""
    C=B+nz(D)*S[:,None]*.5;lo=C.min(0)-2.5;hi=C.max(0)+2.5;n=np.ceil((hi-lo)/h).astype(int)+1;G=np.zeros(n,np.float32);i=np.round((C-lo)/h).astype(int);np.add.at(G,tuple(i.T),S*S*.62*cov/h**3);G=gaussian_filter(G,.9)
    ds=[(math.cos(e)*math.cos(a),math.cos(e)*math.sin(a),math.sin(e),math.sin(e)+.18) for e in(.12,.45,.85,1.25) for a in np.arange(7)/7*6.283+e]
    def f(P,N):
        o=np.zeros(len(P));wt=np.zeros(len(P))
        for x,y,z,w in ds:
            t=np.zeros(len(P));d=np.array([x,y,z])
            for s in range(1,14):t+=map_coordinates(G,((P+d*(s*h)+N*.15-lo)/h).T,order=1,mode='constant')
            c=w*np.clip(.35+.65*(N@d),.05,1);o+=c*np.exp(-t*h*k);wt+=c
        return np.clip(floor+(1-floor)*(o/wt)**.85,0,1)
    return f
def fps(P,k,rng):
    if k>=len(P):return np.arange(len(P))
    i=[int(np.argmax(P[:,2]))];d=np.linalg.norm(P-P[i[0]],axis=1)
    while len(i)<k:j=int(np.argmax(d*rng.uniform(.8,1,len(d))));i.append(j);d=np.minimum(d,np.linalg.norm(P-P[j],axis=1))
    return np.array(i)

def laubbaum(seed,H,z0,Rc,art,rinde,prof,rb,nk=34,npt=1500,D=None,leader=.5,trop=.12,N0=1100,cs=1.,hang=0.,lean=.03,clump=(.26,.40),flat=1.,ex=2.35,rmin=.014,gnarl=0.,sw=(.42,.40,.18),low=0.,stems=1,k_ao=.62,N1=230,N2=165,flare=1.):
    """Laubbaum per Raumbesiedlung. prof(t)=relativer Kronenradius ueber Kronenhoehe t. Rueckgabe: 3 Stufen"""
    rng=np.random.default_rng(seed);D=D or max(.22,H/42);hc=H-z0;ct=rng.normal(0,lean*H,2);ctr=lambda z:np.array([ct[0]*(z/H)**1.5,ct[1]*(z/H)**1.5,0*z])
    K=[];g=rng.uniform(0,6.28)
    for i in range(nk):   # Laubmassen auf der Kronenhuelle, ein paar im Inneren
        t=(i+.5)/nk;t=t**.9;a=g+i*2.39996+rng.normal(0,.22);rr=Rc*prof(t)*(rng.uniform(.60,.86) if i%5 else rng.uniform(.05,.45));z=z0+hc*(.05+.88*t)+rng.normal(0,.03)*hc;rk=Rc*rng.uniform(*clump)*(.72+.28*prof(t));K.append([*(ctr(z)[:2]+rr*np.array([math.cos(a),math.sin(a)])),min(z,H-rk*.7),rk])
    K=np.array(K);w=K[:,3]**2.6;j=rng.choice(nk,npt,p=w/w.sum());q=nz(rng.normal(size=(npt,3)))*(rng.random(npt)**(1/2.2))[:,None]*K[j,3:4]*[1,1,.78*flat];A=K[j,:3]+q
    A=A[(A[:,2]>z0*.82)&(A[:,2]<H)]
    zl=z0+hc*leader;nt=max(4,int(zl/D));tz=np.linspace(0,zl,nt);wob=np.cumsum(rng.normal(0,.035,(nt,2)),0)*D*2.2;wob-=wob[0];tr=np.c_[[ctr(z)[:2] for z in tz]+wob*np.linspace(0,1,nt)[:,None]**.7,tz];tr[0,2]=-.35
    P,par=colonize(rng,tr,A,D,D*7.5,D*1.75,trop);r,wt,ch=radii(P,par,rb,ex)
    r=np.maximum(r,.004);Ps=P.copy()
    for _ in range(2):   # glaetten
        Q=Ps.copy()
        for i in range(1,len(P)):
            if len(ch[i])>=1:c=max(ch[i],key=lambda k:r[k]);Q[i]=Ps[i]*.5+.25*(Ps[par[i]]+Ps[c])
        Ps=Q
    Ps[0]=P[0]
    # Blattkarten an den Zweigenden
    tip=np.array([i for i in range(1,len(P)) if wt[i]<=4 and P[i,2]>z0*.8]);sl=np.array([1.+1.2*(wt[i]<=1.5) for i in tip]);j=tip[rng.choice(len(tip),N0,p=sl/sl.sum())];t=rng.random(N0)[:,None];pa=np.array([par[i] for i in j]);B=Ps[pa]*(1-t)+Ps[j]*t;sd=nz(Ps[j]-Ps[pa])
    kt=cKDTree(K[:,:3]);_,kk=kt.query(B);CC=K[kk,:3]-[0,0,.15]*K[kk,3:4];cen=np.array([ct[0]*.5,ct[1]*.5,z0+hc*.42]);rad=np.array([Rc,Rc,hc*.60]);out=nz((B-cen)/rad)
    Di=nz(sd*.55+out*.55+nz(B-CC)*.35+rng.normal(0,.42,(N0,3))+UP*(.18-hang));Nn=nz(out*.45+UP*.65+rng.normal(0,.55,(N0,3)));S=cs*rng.uniform(.78,1.18,N0)
    B=B-Di*S[:,None]*.12;ao=ao_field(B,Di,S,h=max(.4,H/34),k=k_ao);L=[]
    for lod,(n,rm,sg,cell,sc) in enumerate(((N0,rmin,(12,7,5,4,3),(0,1),1.),(N1,rmin*3.4,(7,5,4,3,3),(2,3),None),(N2,rmin*8,(5,4,3,3,3),(2,3),None))):
        M=Mesh();
        for q,rr,root in chains(Ps,r,ch,max(rm,rb*(.125,.24,.45)[lod])):
            keep=rdp(q,max(.0022*H*(1+lod*2.),rr[0]*(.20+.22*lod)));q,rr=q[keep],rr[keep]
            if root and lod<2:   # Stammfuss fein unterteilen
                zz=[z for z in((-.35,.0,.18,.45,1.) if lod==0 else(-.35,.12,.8)) if z<q[-1,2]];qi=np.array([[np.interp(z,q[:,2],q[:,k]) for k in(0,1)]+[z] for z in zz]);ri=np.interp(zz,q[:,2],rr);m=q[:,2]>zz[-1]+.25;q=np.r_[qi,q[m]];rr=np.r_[ri,rr[m]]
            s_=sg[0] if root else sg[1] if rr[0]>rb*.42 else sg[2] if rr[0]>rb*.24 else sg[3] if rr[0]>rb*.13 else sg[4]
            if len(q)>1:tube(M,q,rr,rinde,s_,rng,H,root,flare,gnarl=gnarl if rr[0]>.05 else 0,aof=ao)
        bt=M.tris();i=np.arange(n) if lod==0 else fps(B+Di*S[:,None]*.5,n,rng);sc=sc or (N0*S.mean()**2/n)**.5/S.mean()*(1.02 if lod==1 else 1.0);s2=S[i]*sc
        cards(M,art,ARTEN.index(art),B[i]-Di[i]*((s2-S[i])*.62)[:,None],Di[i],Nn[i],s2,CC[i],cen,rad,rng,cell,fold=.20,mode='x' if lod<2 else 'f',ao=ao,sw=sw);L.append(M)
        if lod==0:rep=(bt,len(P))
    return L,dict(h=float(max((B+Di*S[:,None]*.6)[:,2].max(),1)),r=float(rb),info=rep)

ORTSBAUM=('linde_o','ahorn_o','linde_b','ahorn_s');ORTS_AO=(1.,.86,.78,.80)      # Schatten in der Krone je Stufe (nah, mittel, fern, Fernbild): grosse Karten decken weniger ab und wirkten beim Stufenwechsel um ein Fuenftel heller
def ortsbaum(seed,H,z0,Rc,art,rinde,prof,rb,nk=22,N0=760,NI=420,cs=.9,leader=.72,ex=2.2,lean=.015,rmin=.024,clump=(.27,.44),k_ao=1.0,N1=190,N2=165,ballen=.80,tief=.22,D=None,trop=.10,unrund=.21):
    """Baum im Ort (Linde, Ahorn am Markt, an der Kirche, am Schloss): runde, dichte Krone aus weichen Laubballen, die bei z0 (2,5 bis 3 m) beginnt, innen dunkel. Aufgebaut von aussen nach innen:
    Ballen auf der Kronenhuelle -> Blattkarten auf der Oberflaeche der Ballen (nach aussen gerichtet, keine waagerechten Lagen) -> flache dunkle Karten im Inneren (kein Durchblick) -> Aeste, die zu den Ballen fuehren.
    prof(t) = relativer Halbmesser ueber Kronenhoehe t. Rueckgabe wie laubbaum(): 3 Stufen"""
    rng=np.random.default_rng(seed);D=D or max(.24,H/36);hc=H-z0;cen=np.array([0,0,z0+hc*.46]);rad=np.array([Rc,Rc,hc*.54]);ct=rng.normal(0,lean*H,2);ctr=lambda z:np.array([ct[0]*(z/H)**1.5,ct[1]*(z/H)**1.5,0*z])
    # 1) Ballen gleichmaessig auf der Huelle (Fibonacci), leicht verschoben und verschieden gross
    K=[];g,p1,p2=rng.uniform(0,6.28,3)
    for i in range(nk):
        t=(i+.5)/nk;a=g+i*2.39996+rng.normal(0,.20);rk=Rc*rng.uniform(*clump)*(.74+.26*prof(t));z=z0+rk*.62+(hc-rk*1.35)*t;rr=max(Rc*prof((z-z0)/hc)*rng.uniform(.84,1.06)*(1+unrund*(math.sin(2*a+p1)*.6+math.sin(3*a+p2+t*4)*.5))-rk*.86,0);K.append([*(ctr(z)[:2]+rr*np.array([math.cos(a),math.sin(a)])),z,rk])
    K=np.array(K);kern=np.array([[*ctr(z0+hc*t)[:2],z0+hc*t,Rc*r] for t,r in((.26,.50),(.48,.62),(.70,.46))])
    # 2) Astgeruest: Raumbesiedlung zu Punkten in den Ballen
    npt=900;w=K[:,3]**2.4;j=rng.choice(nk,npt,p=w/w.sum());A=K[j,:3]+nz(rng.normal(size=(npt,3)))*(rng.random(npt)**(1/2.4))[:,None]*K[j,3:4]*.80
    zl=z0+hc*leader;nt=max(4,int(zl/D));tz=np.linspace(0,zl,nt);wob=np.cumsum(rng.normal(0,.030,(nt,2)),0)*D*2.;wob-=wob[0];tr=np.c_[[ctr(z)[:2] for z in tz]+wob*np.linspace(0,1,nt)[:,None]**.7,tz];tr[0,2]=-.35
    # Aeste gehen erst ab Kronenbeginn vom Stamm ab
    P,par=colonize(rng,tr,A[A[:,2]>z0*.95],D,D*7.,D*1.8,trop);r,wt,ch=radii(P,par,rb,ex);r=np.maximum(r,.004);Ps=P.copy()
    for _ in range(3):
        Q=Ps.copy()
        for i in range(1,len(P)):
            if len(ch[i])>=1:c=max(ch[i],key=lambda k:r[k]);Q[i]=Ps[i]*.5+.25*(Ps[par[i]]+Ps[c])
        Ps=Q
    Ps[0]=P[0]
    # 3) Blattkarten auf der Aussenhaut der Ballen; was in einem Nachbarballen steckt, faellt weg
    def haut(n,k0,k1):
        """n Punkte auf den Ballen, nur die freie Oberflaeche"""
        X=[];Y=[];I=[];m=0;wk=K[:,3]**2;wk=wk/wk.sum()
        while m<n:
            q=rng.choice(nk,n*3,p=wk);d=nz(rng.normal(size=(n*3,3)));f=rng.uniform(k0,k1,n*3);p=K[q,:3]+d*(K[q,3]*f)[:,None]*[1,1,.90];e=np.linalg.norm((p[:,None]-K[None,:,:3])/[1,1,.90],axis=2)/K[None,:,3];e[np.arange(len(q)),q]=9
            o=(e.min(1)>.78)&(((p-kern[:,None,:3])**2).sum(2)>(kern[:,None,3]*.9)**2).all(0)&(p[:,2]>z0*.90);X.append(p[o]);Y.append(d[o]);I.append(q[o]);m+=int(o.sum())
        return np.concatenate(X)[:n],np.concatenate(Y)[:n],np.concatenate(I)[:n]
    F_,d,kk=haut(N0*3,.62,1.);i=fps(F_,N0,rng);F_,d,kk=F_[i],d[i],kk[i];S=cs*rng.uniform(.74,1.16,N0);a_=nz(F_-cen);F_=F_+d*(rng.random(N0)**5*.55)[:,None]
    # Zweige haengen am Rand etwas ueber, oben stehen sie schraeg nach aussen. Flaeche zeigt nach aussen und nach oben, darum liegen sie wie Schindeln und nicht in Tellern
    tan=nz(np.cross(d,UP+rng.normal(0,.25,(N0,3))));ab=nz(np.cross(tan,d));ab*=np.sign(ab[:,2:3]*-1+1e-6);Di=nz(d*.62+ab*(.55*(1-d[:,2:3]*.4))+tan*rng.normal(0,.55,(N0,1))+rng.normal(0,.20,(N0,3)));Nn=nz(d*.80+a_*.30+UP*.22+rng.normal(0,.34,(N0,3)));B=F_-Di*S[:,None]*.52;CC=K[kk,:3]-[0,0,.12]*K[kk,3:4]
    # 4) Inneres: grosse, flache Karten zwischen Stamm und Ballen. Sie liegen im Schatten und verdecken den Himmel
    q=rng.integers(0,len(kern),NI);dI=nz(rng.normal(size=(NI,3)));FI=np.where((rng.random(NI)<.55)[:,None],kern[q,:3]+dI*(kern[q,3]*rng.uniform(.55,1.05,NI))[:,None],0);l=rng.integers(0,nk,NI);m=(FI==0).all(1);FI[m]=(K[l,:3]+dI*(K[l,3]*rng.uniform(.10,.55,NI))[:,None])[m];FI[:,2]=np.maximum(FI[:,2],z0*1.02);SI=cs*rng.uniform(1.05,1.55,NI);DI=nz(rng.normal(size=(NI,3))*[1,1,.6]);NI_=nz(dI+rng.normal(0,.5,(NI,3)));BI=FI-DI*SI[:,None]*.5
    ao0=ao_field(np.r_[B,BI],np.r_[Di,DI],np.r_[S,SI],h=max(.36,H/34),k=k_ao,cov=.34);ao=lambda P_,N_:np.clip(ao0(P_,N_)*(1-tief*np.clip(1.15-np.linalg.norm((P_-cen)/rad,axis=1),0,1)*1.5),.04,1);L=[]
    for lod,(n,ni,rm,sg,cell) in enumerate(((N0,NI,rmin,(12,7,5,4,3),(0,1)),(N1,int(N1*.32),rmin*2.6,(7,5,4,3,3),(2,3)),(int(N2*.70),N2-int(N2*.70)-6,rmin*6,(5,4,3,3,3),(2,3)))):
        M=Mesh()
        for q,rr,root in chains(Ps,r,ch,min(max(rm,rb*(.14,.26,.50)[lod]),rb*.55)):
            keep=rdp(q,max(.0026*H*(1+lod*2.),rr[0]*(.22+.22*lod)));q,rr=q[keep],rr[keep]
            if root and lod<2:
                zz=[z for z in((-.35,.0,.18,.45,1.) if lod==0 else(-.35,.12,.8)) if z<q[-1,2]];qi=np.array([[np.interp(z,q[:,2],q[:,k]) for k in(0,1)]+[z] for z in zz]);ri=np.interp(zz,q[:,2],rr);m=q[:,2]>zz[-1]+.25;q=np.r_[qi,q[m]];rr=np.r_[ri,rr[m]]
            s_=sg[0] if root else sg[1] if rr[0]>rb*.42 else sg[2] if rr[0]>rb*.24 else sg[3] if rr[0]>rb*.13 else sg[4]
            if len(q)>1:tube(M,q,rr,rinde,s_,rng,H,root,1.,aof=ao)
        bt=M.tris()
        for b_,d_,n_,s_,c_,k_,innen in((B,Di,Nn,S,CC,n,0),(BI,DI,NI_,SI,FI-dI,ni,1)):
            i=np.arange(k_) if k_>=len(b_) else fps(b_+d_*s_[:,None]*.5,k_,rng);sc=min((len(b_)/max(k_,1))**.5*(1.02 if lod==1 else 1.05),3.1) if k_<len(b_) else 1.;s2=s_[i]*sc
            cards(M,art,ARTEN.index(art),b_[i]-d_[i]*((s2-s_[i])*.52)[:,None],d_[i],n_[i],s2,c_[i],cen,rad,rng,cell,fold=.20,mode='f' if innen or lod==2 else 'x',ao=lambda P_,N_:ao(P_,N_)*ORTS_AO[lod],sw=(.60,.30,.10),flut=.5 if innen else 1.)
        L.append(M)
        if lod==0:rep=(bt,len(P))
    return L,dict(h=float(max((F_+Di*S[:,None]*.2)[:,2].max(),1)),r=float(rb),info=rep)

def nadelbaum(seed,H,z0,Rc,art,rinde,rb,whorl=.42,nb=6,ang=(-8,14),droop=.22,upt=.16,cs=1.25,percent=1.,pw=.82,dead=True,N1=1.,sparse=0.,sw=(.10,.42,.48),k_ao=.55,topr=.05,hangk=.75):
    """Fichte/Laerche: durchgehender Stamm, Quirle, haengende Zweigfaecher"""
    rng=np.random.default_rng(seed);M=[Mesh(),Mesh(),Mesh()];lean=rng.normal(0,.008*H,2);nz_=int(H/1.6);tz=np.r_[-.35,0,.2,.5,1.1,np.linspace(2.2,H,nz_)];tr=np.c_[[lean*(max(z,0)/H)**1.6 for z in tz],tz];tr[5:-1,:2]+=np.cumsum(rng.normal(0,.012,(len(tz)-6,2)),0);rr=rb*(1-np.clip(tz,0,H)/H)**.85+.012
    tube(M[0],tr,rr,rinde,10,rng,H,True,.75);i1=np.r_[0,2,4,np.arange(6,len(tz),3)];i1=np.unique(np.r_[i1,len(tz)-1]);tube(M[1],tr[i1],rr[i1],rinde,6,rng,H,True,.6);i2=[0,len(tz)//2,len(tz)-1];tube(M[2],tr[i2],rr[i2]*1.1,rinde,4,rng,H,True,.3)
    at=lambda z:np.array([np.interp(z,tz,tr[:,0]),np.interp(z,tz,tr[:,1]),z]);C=[];big=[];z=z0*.35 if dead else z0;a0=0.
    while z<H-.25:
        live=z>=z0;t=max(0,(z-z0)/(H-z0));Rl=Rc*((1-t)**pw*(min(1,.70+t*2.6) if live else .0))+.10+topr*Rc*(1-t);a0+=rng.uniform(.4,1.3);m=nb if live else 3
        for b in range(m):
            if live and rng.random()<sparse:continue
            a=a0+b/m*6.283+rng.normal(0,.16);L=Rl*rng.uniform(.78,1.12) if live else rng.uniform(.5,1.6);el=math.radians(rng.uniform(*ang))+t*.62+t**4*.45;cz=cs*min(1.,.26+.50*L);d=np.array([math.cos(a)*math.cos(el),math.sin(a)*math.cos(el),math.sin(el)]);o=at(z+rng.uniform(-.1,.1));dr=droop*L*(1-t*.75)
            pt=lambda s,o=o,d=d,L=L,dr=dr:o+d*L*s-UP*dr*math.sin(min(s,1)*math.pi*.62)*s+UP*upt*L*max(0,s-.55)**2*2.2
            Q=np.array([pt(s) for s in((0,.45,.96) if L>1.2 else (0,.9))]);r0=.012+.011*L;q=np.linspace(r0,.005,len(Q))
            if L>.7 or not live:tube(M[0],Q,q,rinde,3,rng,H)
            if L>2.6 and rng.random()<.3:tube(M[1],Q[[0,-1]],q[[0,-1]]*1.3,rinde,3,rng,H)
            if not live:continue
            hd=np.array([-math.sin(a),math.cos(a),0]);n=max(1,int(round(L/(cz*.62)*percent)));
            for k in range(n):
                s=1-(k*.62*cz)/max(L,.3)-.55*cz/max(L,.5);s=max(s,.02);T=nz(pt(min(s+.12,1))-pt(max(s-.05,0)));C.append((pt(s),T+rng.normal(0,.09,3)-UP*.05,UP*1.+hd*rng.normal(0,.38)+T*.15,cz*rng.uniform(.85,1.12),*o))
                if s<.97 and L>.8 and rng.random()<hangk:   # senkrecht haengende Zweigvorhaenge fuellen die Quirlabstaende
                    C.append((pt(s)+UP*.04,-UP*1.+d*rng.uniform(.25,.6)+rng.normal(0,.12,3),d*rng.uniform(.5,1)+hd*rng.normal(0,.6),cz*rng.uniform(.55,.85),*o))
                if L>1.1 and s<.88:   # Seitenfaecher links/rechts, leicht haengend
                    for sg in(-1,1):
                        if rng.random()<.86*percent:C.append((pt(min(1,s+rng.uniform(0,.2))),T*.55+hd*sg*.85-UP*rng.uniform(.10,.42),UP+hd*sg*.35+rng.normal(0,.2,3),cz*rng.uniform(.66,.95)*(1-.25*s),*o))
            big.append((o+d*L*.02,nz(pt(.97)-o),UP+hd*rng.normal(0,.25),L*1.08+.12,*o))
        z+=whorl*rng.uniform(.8,1.2)*(1.15-.45*t)
    # Spitze
    for k in range(5):a=k*1.2;C.append((at(H-.55-.16*k),UP+np.array([math.cos(a),math.sin(a),0])*(.04+.13*k),np.array([-math.sin(a),math.cos(a),.1]),cs*(.40+.02*k),*at(H-1.5)));
    for k in range(2):a=k*1.57;big.append((at(H-1.0),UP,np.array([math.cos(a),math.sin(a),.1]),1.05,*at(H-1)))
    un=lambda Z:(np.array([q[0] for q in Z]),nz(np.array([q[1] for q in Z])),nz(np.array([q[2] for q in Z])),np.array([q[3] for q in Z]),np.array([q[4:7] for q in Z]))
    B,D,N,S,O=un(C);ao=ao_field(B,D,S,h=max(.4,H/40),k=k_ao,floor=.28);cen=np.array([lean[0]*.4,lean[1]*.4,z0+(H-z0)*.25]);rad=np.array([Rc,Rc,(H-z0)*.95]);lay=ARTEN.index(art)
    cards(M[0],art,lay,B,D,N,S,O-UP*.6,cen,rad,rng,(0,1),fold=.10,mode='y',ao=ao,sw=sw,flut=.5)
    B1,D1,N1_,S1,O1=un(big);kp=rng.random(len(B1))<N1;w=1.0
    cards(M[1],art,lay,B1[kp],D1[kp],N1_[kp],S1[kp]*w,O1[kp]-UP*.6,cen,rad,rng,(2,3),fold=.10,mode='y',ao=ao,sw=sw,flut=.5)
    # Stufe 2: Kegelfaecher aus grossen Karten
    n2=int(70+H*3.2);t=(np.arange(n2)+.5)/n2;zz=z0+(H-z0)*(1-(1-t)**.62)*.93;a=np.arange(n2)*2.39996;Rl=Rc*(1-(zz-z0)/(H-z0))**pw+.3;D2=np.c_[np.cos(a),np.sin(a),-.12+.5*t];B2=np.array([at(q) for q in zz]);S2=Rl*1.25+.35
    cards(M[2],art,lay,B2,D2,np.tile(UP,(n2,1))+rng.normal(0,.55,(n2,3)),S2,B2-UP*.6,cen,rad,rng,(2,3),mode='f',ao=ao,sw=sw,flut=.4)
    for k in range(3):a=k*1.05;cards(M[2],art,lay,np.array([at(z0)+UP*(H-z0)*.0]),np.array([UP]),np.array([[math.cos(a),math.sin(a),0.]]),np.array([(H-z0)*1.0]),np.array([at(z0)]),cen,rad,rng,(2,3),mode='f',ao=ao,sw=sw,flut=.3)
    return M,dict(h=H,r=float(rb),info=(M[0].tris(),len(C)))

def hecke(seed,art,Lx,W,Hh,n=400,cs=.42,rough=.05,top=.0,form=.5,triebe=12):
    """Heckenstueck (Lx m, entlang X), wird alle 1,75 m gesetzt und ueberlappt. form 0 = wild gewachsen .. 1 = sauber geschnitten.
    Kern: buckliger, unten eingezogener Koerper (sehr dunkel, nie als Kasten zu sehen). Davor: Blattkarten auf der Haut, Bueschel an der Oberkante, einzelne Triebe, haengende Zweige am Boden."""
    rng=np.random.default_rng(seed);out=[];ix=ARTEN.index(art);ph=rng.uniform(0,6.28,8);wi=1-form
    def beule(x,t):   # Radius-Faktor der Haut an Laenge x und Umfangswinkel t (0 = Fuss links, 1 = Fuss rechts)
        return 1+(.05+.10*wi)*np.sin(x*3.9+ph[0]+3*t)+(.03+.07*wi)*np.sin(x*7.3-t*9+ph[1])+.035*np.sin(t*21+x*2.1+ph[2])
    def oben(x):return 1+(.025+.085*wi)*np.sin(x*2.9+ph[3])+(.02+.06*wi)*np.sin(x*6.7+ph[4])+.02*np.sin(x*13+ph[5])
    def haut(x,t,f=1.):
        """Punkt und Normale auf der Heckenoberflaeche. t in 0..1 laeuft links hoch, ueber die Krone, rechts runter"""
        x=np.asarray(x,float);t=np.asarray(t,float);a=math.pi*t;c,s_=np.cos(a),np.sin(a);e=.42+.20*wi                  # Superellipse: unten fast senkrecht, oben gerundet
        y=-np.sign(c)*np.abs(c)**e*W*.5;z=np.abs(s_)**(e*.95)*Hh;zz=z/Hh;y=y*(.80+.26*np.clip(zz*2.4,0,1)-.20*np.clip(zz-.45,0,1));en=np.clip((np.abs(x)-Lx*.5+.42)/.42,0,1);k=1-.30*en**2
        b=beule(x,t);y=y*b*k;z=z*oben(x)*(.94+.06*b)*(1-.13*en**2);no=np.stack([.35*np.sign(x)*en,-np.sign(c)*np.abs(c)**.8*1.,np.abs(s_)**1.6*1.1],-1);return np.stack([x,y*f,z*(1-(1-f)*.42)],-1),nz(no)
    tt=np.linspace(0,1,600);kk=haut(np.zeros(600),tt)[0];bg=np.r_[0,np.cumsum(np.linalg.norm(np.diff(kk,axis=0),axis=1))];T_=lambda u:np.interp(np.asarray(u)*bg[-1],bg,tt)      # gleichmaessig nach Bogenlaenge verteilen
    for lod,(n_,c_,s_,nx,nt) in enumerate(((n,(0,1),1.,8,9),(int(n*.27),(2,3),1.78,4,6),(int(n*.075),(2,3),2.9,2,5))):
        M=Mesh();f_=.70 if lod<2 else .80
        # Kern
        gx,gt=np.meshgrid(np.linspace(-Lx*.5+.16,Lx*.5-.16,nx+1),np.linspace(0,1,nt+1),indexing='ij');P,No=haut(gx.ravel(),T_(gt.ravel()),f_);en_=np.clip((np.abs(P[:,0])-Lx*.5+.55)/.4,0,1);P[:,1]*=1-.45*en_;P[:,2]*=1-.16*en_;P[:,2]-=np.where((gt.ravel()<.01)|(gt.ravel()>.99),.12,0);ii,jj=np.meshgrid(np.arange(nx+1),np.arange(nt+1),indexing='ij')
        U=np.c_[.075+.135*(ii.ravel()%2),.37-.135*(jj.ravel()%2)];q=lambda a,b:a*(nt+1)+b;F=[]
        for a in range(nx):
            for b in range(nt):F+=[(q(a,b),q(a+1,b),q(a+1,b+1)),(q(a,b),q(a+1,b+1),q(a,b+1))]
        for a in(0,nx):F+=[(q(a,0),q(a,b),q(a,b+1)) if a else (q(a,0),q(a,b+1),q(a,b)) for b in range(1,nt)]
        F=np.array(F);c=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]);fa=np.where((c*No[F[:,0]]).sum(1)>0,1,0);F=np.where(fa[:,None]==1,F[:,::-1],F)
        zz=np.clip(P[:,2]/Hh,0,1);M.add(P,No,np.tile([1.,0,0,1.],(len(P),1)),U,ix,2,np.c_[.14+.20*zz,np.full(len(P),.5),np.zeros(len(P)),np.zeros(len(P))],F)
        # Haut: Dichte schwankt (Loecher zeigen den dunklen Kern), unten und an den Kanten dichter
        m=n_*3;x=rng.uniform(-Lx*.5,Lx*.5,m);t=T_(rng.beta(.88,.88,m)*.97+.015);di=.62+.38*np.sin(x*4.3+ph[6])*np.sin(t*13+ph[7]);w=np.clip(di,.12,1);j=rng.choice(m,n_,replace=False,p=w/w.sum());x,t=x[j],t[j]
        S=cs*s_*rng.uniform(.72,1.28,n_);B,no=haut(x,t);nk=max(2,int(n_*.13));sk=np.where(rng.random(nk)<.5,-1.,1.);B[:nk]=np.c_[sk*(Lx*.5-rng.uniform(.0,.16,nk)),rng.uniform(-.34,.34,nk)*W,rng.uniform(.03,.90,nk)*Hh];no[:nk]=np.c_[sk,rng.normal(0,.35,nk),np.zeros(nk)+.1];no=nz(no);B=B-no*(S*.34+rng.uniform(-.05,.07,n_)*(1+wi))[:,None];fuss=np.clip(1-B[:,2]/(.28*Hh),0,1)[:,None]
        D=nz(no*(.80+.3*fuss)+UP*(.45-.95*fuss)+rng.normal(0,.40+.12*wi,(n_,3)));N=nz(UP*.65+no*.45+rng.normal(0,.5,(n_,3)));B[:,2]=np.maximum(B[:,2],.05+.10*rng.random(n_))
        # Bueschel an der Oberkante und Triebe: machen den Umriss unruhig
        mo=max(3,int(n_*(.17+.08*wi)));xo=rng.uniform(-Lx*.48,Lx*.48,mo);to=np.clip(.5+rng.normal(0,.13,mo),.24,.76);Bo,no_=haut(xo,to);So=cs*s_*rng.uniform(.55,1.05,mo);Bo-=no_*So[:,None]*.38;Do=nz(UP*1.+no_*.35+rng.normal(0,.30,(mo,3)));No_=nz(no_*.6+rng.normal(0,.7,(mo,3))+[0,.3,.2])
        mt=triebe if lod==0 else (triebe//3 if lod==1 else 0);xt=rng.uniform(-Lx*.47,Lx*.47,mt);Bt,nt_=haut(xt,np.clip(.5+rng.normal(0,.16,mt),.2,.8));St=cs*(1. if lod==0 else 1.35)*rng.uniform(.75,1.25,mt);Bt-=nt_*.10;Dt=nz(UP*1.25+nt_*.25+rng.normal(0,.24,(mt,3)));Nt=nz(rng.normal(0,1,(mt,3))+[0,.4,0])
        B=np.r_[B,Bo,Bt];D=np.r_[D,Do,Dt];N=np.r_[N,No_,Nt];S=np.r_[S,So,St]
        def ao(p,nn_):
            z=np.clip(p[:,2]/Hh,0,1.2);k=np.abs(p[:,1])/(W*.5*(.80+.26*np.clip(z*2.4,0,1)-.20*np.clip(z-.45,0,1)));tief=np.clip((np.maximum(k,z**3)-.62)/.42,0,1);return np.clip((.30+.70*np.clip(z*1.5,0,1)**.8)*(.34+.66*tief),.10,1)
        cards(M,art,ix,B,D,N,S,B-nz(np.c_[B[:,0]*0,B[:,1],B[:,2]-Hh*.45])*.4,np.array([0,0,Hh*.30]),np.array([3.2,W*.62,Hh*.80]),rng,c_,mode='x' if lod==0 else 'f',ao=ao,sw=(.42,.30,.28),flut=.6);out.append(M)
    return out,dict(h=Hh*1.03,r=0.,info=(0,0))

sph=lambda a=.75,b=.62:(lambda t:max(.12,math.sin(math.pi*min(max(t,0.02),.985)**a)**b))
egg=lambda t:max(.10,math.sin(math.pi*min(max(t,.02),.99)**.62)**.85)
dome=lambda t:max(.14,(1-(max(t-.25,0)/.76)**2.3))*(.62+.38*min(1,t/.25))
flatk=lambda t:max(.2,math.sin(math.pi*(.18+.72*t))**.5)
O=lambda n:ARTEN.index(n);RI=lambda n:RINDE.index(n)
def arten():
    """alle Modelle: name -> (Erzeuger, Gruppe)"""
    A={}
    A['linde_g']=lambda:laubbaum(11,17.,2.7,5.6,'linde',RI('linde'),sph(.70,.55),.33,nk=46,npt=1900,leader=.62,N0=1750,cs=1.12,hang=.12,N1=300)
    A['linde_m']=lambda:laubbaum(12,9.5,2.1,3.1,'linde',RI('linde'),sph(.72,.58),.17,nk=30,npt=1300,leader=.6,N0=1150,cs=.80,hang=.08,N1=230)
    A['ahorn_g']=lambda:laubbaum(21,15.5,2.6,5.4,'ahorn',RI('linde'),dome,.29,nk=42,npt=1800,leader=.45,N0=1700,cs=1.12,N1=290)
    A['ahorn_m']=lambda:laubbaum(22,8.,2.2,2.7,'ahorn',RI('linde'),sph(.86,.5),.13,nk=26,npt=1200,leader=.5,N0=1050,cs=.76,N1=220)
    A['buche_w1']=lambda:laubbaum(31,27.,10.5,4.3,'buche',RI('buche'),sph(.72,.6),.27,nk=40,npt=1700,D=.62,leader=.8,N0=1550,cs=1.22,N1=270,lean=.02,rmin=.02)
    A['buche_w2']=lambda:laubbaum(32,24.,7.5,4.8,'buche',RI('buche'),dome,.29,nk=42,npt=1700,D=.58,leader=.6,N0=1650,cs=1.22,N1=280,lean=.03,rmin=.02)
    A['buche_r']=lambda:laubbaum(33,20.,1.6,5.9,'buche',RI('buche'),sph(.60,.5),.34,nk=52,npt=2100,D=.52,leader=.7,N0=2000,cs=1.18,N1=330,lean=.04,rmin=.02)
    A['eiche_w']=lambda:laubbaum(41,23.,8.,5.0,'eiche',RI('eiche'),dome,.33,nk=36,npt=1500,D=.55,leader=.55,N0=1550,cs=1.2,N1=270,lean=.03,rmin=.02,gnarl=.05,clump=(.28,.42))
    A['eiche_f']=lambda:laubbaum(42,15.5,2.4,6.4,'eiche',RI('eiche'),dome,.40,nk=44,npt=1700,D=.42,leader=.38,N0=1750,cs=1.12,N1=300,gnarl=.06,clump=(.25,.38),rmin=.018)
    A['birke_1']=lambda:laubbaum(51,15.,3.4,2.7,'birke',RI('birke'),egg,.145,nk=34,npt=1500,D=.36,leader=.93,N0=1350,cs=.88,N1=260,hang=.62,trop=.22,clump=(.30,.46),k_ao=.42,flare=.6)
    A['birke_2']=lambda:laubbaum(52,11.,2.6,2.2,'birke',RI('birke'),egg,.11,nk=28,npt=1300,D=.30,leader=.93,N0=1100,cs=.76,hang=.6,trop=.2,clump=(.30,.46),k_ao=.42,flare=.6,N1=190)
    A['apfel_1']=lambda:laubbaum(61,5.6,1.45,2.75,'apfel',RI('obst'),dome,.155,nk=26,npt=1000,D=.20,leader=.12,N0=1150,cs=.60,gnarl=.09,trop=.04,clump=(.26,.38),rmin=.010,N1=180,N2=46,lean=.035)
    A['apfel_2']=lambda:laubbaum(62,6.6,1.7,2.9,'apfel',RI('obst'),sph(.8,.5),.175,nk=30,npt=1150,D=.23,leader=.2,N0=1250,cs=.65,gnarl=.09,trop=.06,clump=(.24,.36),rmin=.010,N1=190,N2=48,lean=.045)
    A['apfel_3']=lambda:laubbaum(63,4.6,1.3,2.0,'apfel',RI('obst'),flatk,.11,nk=20,npt=800,D=.18,leader=.1,N0=860,cs=.54,gnarl=.08,trop=.02,clump=(.28,.42),rmin=.009,N1=150,N2=40,lean=.06)
    A['kirsche_1']=lambda:laubbaum(71,8.6,1.9,3.4,'kirsche',RI('kirsche'),sph(.78,.55),.20,nk=32,npt=1300,D=.28,leader=.35,N0=1300,cs=.78,trop=.14,hang=.14,rmin=.012,N1=200)
    A['kirsche_2']=lambda:laubbaum(72,6.8,1.7,2.4,'kirsche',RI('kirsche'),egg,.14,nk=26,npt=1100,D=.24,leader=.5,N0=1000,cs=.70,trop=.16,hang=.10,rmin=.011,N1=170)
    A['fichte_1']=lambda:nadelbaum(81,27.,7.0,3.3,'fichte',RI('fichte'),.24,whorl=.54,nb=6,cs=1.35)
    A['fichte_2']=lambda:nadelbaum(82,21.,2.6,3.6,'fichte',RI('fichte'),.21,whorl=.50,nb=6,cs=1.3)
    A['fichte_3']=lambda:nadelbaum(83,9.,.35,2.1,'fichte',RI('fichte'),.12,whorl=.38,nb=6,cs=.92,dead=False,droop=.14,ang=(0,20))
    A['kiefer_1']=lambda:laubbaum(91,22.5,12.5,3.7,'kiefer',RI('kiefer'),dome,.235,nk=26,npt=950,D=.55,leader=.82,N0=1250,cs=1.04,lean=.035,rmin=.018,clump=(.28,.42),flat=.62,sw=(.55,.27,.18),k_ao=.5,N1=190,N2=48,flare=.5)
    A['kiefer_2']=lambda:laubbaum(92,17.,6.5,3.6,'kiefer',RI('kiefer'),sph(.7,.5),.22,nk=28,npt=1000,D=.46,leader=.75,N0=1300,cs=1.0,lean=.05,rmin=.017,clump=(.27,.40),flat=.62,sw=(.55,.27,.18),k_ao=.5,N1=195,N2=48,flare=.5)
    A['laerche']=lambda:nadelbaum(101,24.,8.,2.7,'laerche',RI('fichte'),.21,whorl=.62,nb=5,cs=1.25,droop=.10,ang=(-14,10),upt=.3,sparse=.10,percent=1.,hangk=.55,k_ao=.4,pw=.75)
    A['jung']=lambda:laubbaum(111,4.8,1.1,1.35,'hain',RI('buche'),egg,.05,nk=18,npt=700,D=.18,leader=.8,N0=460,cs=.62,rmin=.008,N1=120,N2=34,flare=.4)
    # Baeume im Ort (Gruppe o): eigene Formen statt gestreckter Waldbaeume. Verhaeltnis Breite zu Hoehe: schmal .60, eifoermig .80, rund .90, breit und rund 1.12
    A['linde_o']=lambda:ortsbaum(211,10.5,2.95,4.45,'linde',RI('linde'),sph(.80,.60),.19,nk=32,leader=.80,N0=1040,NI=400,cs=.77,rmin=.030,N1=200)
    A['ahorn_o']=lambda:ortsbaum(221,10.,2.8,4.5,'ahorn',RI('linde'),sph(.86,.57),.18,nk=30,leader=.62,N0=980,NI=400,cs=.80,rmin=.030,N1=200)
    A['linde_b']=lambda:ortsbaum(212,9.,2.65,5.0,'linde',RI('linde'),sph(.88,.54),.18,nk=34,leader=.55,N0=1100,NI=440,cs=.78,rmin=.036,N1=205)
    A['ahorn_s']=lambda:ortsbaum(222,9.,2.5,2.7,'ahorn',RI('linde'),sph(.80,.60),.13,nk=26,leader=.85,N0=780,NI=300,cs=.66,N1=190)
    # Buesche (Gruppe b)
    A['busch_hasel']=lambda:busch(121,'hasel',3.0,1.75,540,.66)
    A['busch_wild']=lambda:busch(122,'hain',2.0,1.45,480,.52)
    A['busch_rund']=lambda:busch(123,'liguster',1.3,.85,380,.44,ball=True)
    A['hecke_thuja']=lambda:hecke(131,'thuja',2.3,.92,1.8,n=270,cs=.46,form=.80,triebe=8)
    A['hecke_liguster']=lambda:hecke(132,'liguster',2.3,.88,1.35,n=270,cs=.38,form=.45,triebe=16)
    A['hecke_hain']=lambda:hecke(133,'hain',2.3,1.0,1.6,n=260,cs=.47,form=.15,triebe=18)
    A['farn']=lambda:farn(171)
    A['stumpf']=lambda:stumpf(181)
    A['totholz']=lambda:totholz(182)
    A['polter']=lambda:polter(183)
    return A
def busch(seed,art,H,Rb,N0,cs,ball=False):
    rng=np.random.default_rng(seed);nk=16 if not ball else 9;K=[]
    for i in range(nk):
        t=(i+.5)/nk;a=i*2.39996+rng.normal(0,.3);e=math.acos(1-t*.96) if ball else math.acos(1-t);rr=.62 if not ball else .58;K.append([Rb*rr*math.sin(e)*math.cos(a),Rb*rr*math.sin(e)*math.sin(a),H*(.16+.50*math.cos(e)*rng.uniform(.8,1.1)),Rb*rng.uniform(.34,.50)*(1. if not ball else 1.1)])
    K=np.array(K);w=K[:,3]**2;j=rng.choice(nk,N0,p=w/w.sum());n=nz(rng.normal(size=(N0,3)));P=K[j,:3]+n*K[j,3:4]*rng.uniform(.45,.95,(N0,1))*[1,1,.9];cen=np.array([0,0,H*.30]);rad=np.array([Rb,Rb,H*.7]);o=nz((P-cen)/rad)
    P[:,2]=np.maximum(P[:,2],.06+.12*rng.random(N0));P*=np.minimum(1,1.0/np.maximum(np.linalg.norm((P-[0,0,0])/[Rb,Rb,H],axis=1),1e-3))[:,None]
    D=nz(o*.6+n*.35+UP*.42+rng.normal(0,.38,(N0,3)));N=nz(o*.5+UP*.55+rng.normal(0,.5,(N0,3)));S=cs*rng.uniform(.8,1.2,N0);B=P-D*S[:,None]*.45;B[:,2]=np.maximum(B[:,2],-.05);ao0=ao_field(B,D,S,h=.28,k=.75,floor=.12);ao=lambda p,nn:ao0(p,nn)*np.clip(.45+.55*p[:,2]/(H*.35),.35,1);out=[]
    for lod,(m,cell) in enumerate(((N0,(0,1)),(int(N0*.24),(2,3)),(int(N0*.065)+6,(2,3)))):
        M=Mesh()
        if lod==0:
            for k in range(11 if not ball else 5):
                a=k*2.4;e=rng.uniform(.25,.95);d=np.array([math.sin(e)*math.cos(a),math.sin(e)*math.sin(a),math.cos(e)]);L=H*.72;Q=np.array([d*[.12,.12,0]-UP*.1,d*L*.5+rng.normal(0,.05,3),d*L+UP*.1*L]);tube(M,Q,np.array([.022,.014,.005])*(H/2)**.5,RI('obst'),3,rng,H)
        i=np.arange(N0) if lod==0 else fps(P,m,rng);sc=1 if lod==0 else (N0/m)**.5*.98;s2=S[i]*sc;bb=B[i]-D[i]*((s2-S[i])*.5)[:,None];bb[:,2]=np.maximum(bb[:,2],-.15)
        cards(M,art,ARTEN.index(art),bb,D[i],N[i],s2,K[j[i],:3],cen,rad,rng,cell,mode='x' if lod==0 else 'f',ao=ao,sw=(.45,.37,.18),flut=.8);out.append(M)
    return out,dict(h=float(H),r=0.,info=(0,0))

def farn(seed,R=.72,n=13):
    """Wurmfarn: Trichter aus gebogenen Wedeln"""
    rng=np.random.default_rng(seed);out=[];lay=ARTEN.index('farn')
    for lod,(m,sg) in enumerate(((n,5),(8,3),(5,2))):
        M=Mesh()
        for i in range(m):
            a=i*2.39996+rng.normal(0,.2);L=R*rng.uniform(.80,1.15)*(1 if lod<2 else 1.1);el=math.radians(rng.uniform(52,76) if i<m*.7 else rng.uniform(72,86));be=math.radians(rng.uniform(62,95));e=np.array([math.cos(a),math.sin(a),0]);hd=np.array([-math.sin(a),math.cos(a),0]);p=e*.03;u=cell_uv('farn',int(rng.integers(0,4)));w=L*u[4]/u[5]*(1.25 if lod==0 else 1.5)*.5;V=[];N=[];U=[];ro=rng.normal(0,.25)
            for k in range(sg+1):
                t=k/sg;g=el-be*t**1.3;d=e*math.cos(g)+UP*math.sin(g);nn=nz(UP*math.cos(g)-e*math.sin(g));s_=nz(hd+nn*ro)
                for q in(-1,1):V.append(p+s_*q*w);N.append(nz(nn+UP*.6+s_*q*.3));U.append([u[0]+(u[2]-u[0])*(q*.5+.5),u[1]+(u[3]-u[1])*t])
                p=p+d*L/sg
            V=np.array(V);N=np.array(N);k=np.arange(sg)*2;F=np.r_[np.c_[k,k+3,k+1],np.c_[k,k+2,k+3]];t=np.repeat(np.linspace(0,1,sg+1),2);M.add(V,N,np.tile([*hd,1.],(len(V),1)),np.array(U),lay,1,np.c_[.30+.70*t**.8,np.full(len(V),rng.random()),.2+.6*t,t*.25],F)
        out.append(M)
    return out,dict(h=float(R*.75),r=0.,info=(0,0))

def scheibe(M,P,D,r,seg,ro,ao=1.,dome=0.):
    """Schnittflaeche (Kreisscheibe) quer zu D"""
    D=nz(np.asarray(D,float));X=nz(np.cross(D,[.31,.95,.05]));Y=np.cross(D,X);a=np.arange(seg)/seg*2*math.pi;V=np.r_[[P+D*dome],P+(np.cos(a)[:,None]*X+np.sin(a)[:,None]*Y)*np.reshape(r,(-1,1))];U=np.r_[[[.5,.5]],np.c_[.5+.485*np.cos(a+ro),.5+.485*np.sin(a+ro)]];k=np.arange(seg);F=np.c_[np.zeros(seg,int),1+(k+1)%seg,1+k];t=X*math.cos(ro)-Y*math.sin(ro)
    M.add(V,np.tile(D,(seg+1,1)),np.tile([*t,1.],(seg+1,1)),U,RINDE.index('schnitt'),0,np.tile([ao,.5,0,0],(seg+1,1)),F)
def stamm(M,A,E,r0,r1,lay,seg,rng,ao=1.,mid=1,bend=0.,caps=(1,1)):
    """liegender Stammabschnitt mit Schnittflaechen"""
    A,E=np.asarray(A,float),np.asarray(E,float);t=np.linspace(0,1,mid+2);P=A+(E-A)*t[:,None]+np.sin(t*3.14)[:,None]*np.array([0,bend,bend*.3]);r=r0+(r1-r0)*t;k=M.n;tube(M,P,r,lay,seg,rng,1.);c=M.a[5][-1];V=M.a[0][-1];c[:,3]=0;c[:,0]=np.broadcast_to(ao(V,M.a[1][-1]) if callable(ao) else ao,len(V))
    for e,(p,d,q) in enumerate(((A,A-E,r0),(E,E-A,r1))):
        if caps[e]:scheibe(M,p,d,np.full(seg,q),seg,rng.uniform(0,6.28),.95)
def stumpf(seed,R=.30,H=.42):
    out=[]
    for sg,z in((12,(-.2,0,.12,.27,H)),(7,(-.2,.1,H)),(5,(-.1,H))):
        rng=np.random.default_rng(seed);M=Mesh();z=np.array(z);tube(M,np.c_[0*z,0*z,z],R*(1-.12*z/H),RI('fichte'),sg,rng,1.,True,1.2);M.a[5][-1][:,3]=0;V=M.a[0][-1][-(sg+1):-1];scheibe(M,np.array([0,0,H]),UP,np.linalg.norm(V[:,:2],axis=1)*1.005,sg,.7,1.,.01);
        q=M.a[0][-1];x=V[:,:2];q[1:,:2]=x;q[1:,2]=V[:,2];out.append(M)
    return out,dict(h=H,r=R,info=(0,0))
def totholz(seed,L=6.5,R=.19):
    out=[]
    for lod,(sg,m) in enumerate(((9,5),(6,2),(4,0))):
        rng=np.random.default_rng(seed);M=Mesh();ao=lambda V,N:np.clip(.45+.55*(N[:,2]*.5+.5),0,1)*np.clip(.5+V[:,2]*2.5,.35,1);stamm(M,[-L/2,0,R*.55],[L/2,.25,R*.35],R,R*.55,RI('buche'),sg,rng,ao,m,.22,(1,1))
        if lod<2:
            for x,a,l in((-.9,1.1,.55),(.6,-.8,.9),(1.7,1.4,1.2),(2.5,-1.2,.7),(2.9,.5,1.1)):
                o=np.array([x,.2,R*.6]);d=np.array([.45,math.sin(a),abs(math.cos(a))*.9]);d/=np.linalg.norm(d);tube(M,np.array([o,o+d*l*.6,o+d*l+UP*.08]),np.array([.045,.032,.010]),RI('buche'),4 if lod==0 else 3,rng,1.);M.a[5][-1][:,3]=0
        out.append(M)
    return out,dict(h=.6,r=0.,info=(0,0))
def polter(seed,L=5.,B=3.5,n=34):
    """Holzpolter am Waldweg: gestapelte Staemme, Laenge entlang X"""
    rng=np.random.default_rng(seed);K=[]           # Stapeln: jeder Stamm rollt auf die tiefste freie Stelle
    for i in range(n):
        r=rng.uniform(.15,.25);best=None
        for y in np.linspace(-B/2+r,B/2-r,90):
            z=r
            for yy,zz,q in K:
                if abs(y-yy)<r+q:z=max(z,zz+math.sqrt((r+q)**2-(y-yy)**2)*.995)
            c=z+.10*abs(y)+(9 if z>1.9-.45*abs(y)*.5 else 0)
            if best is None or c<best[0]:best=(c,y,z)
        K.append((best[1],best[2],r))
    out=[];off=rng.uniform(-.16,.16,(n,2));rs=rng.integers(1e6,size=n);top=max(z for _,z,_ in K)
    for lod,sg in enumerate((10,6,4)):
        M=Mesh()
        for i,(y,z,r) in enumerate(K):
            ob=lambda V,N,z=z:np.clip(.30+.55*(z/top)**1.5+.25*N[:,2]*(z/top),.18,1);stamm(M,[-L/2+off[i,0],y,z],[L/2+off[i,1],y,z],r*(1.04 if i%2 else .93),r*(.93 if i%2 else 1.04),RI('fichte'),sg,np.random.default_rng(rs[i]),ob,1 if lod==0 else 0,0.)
        out.append(M)
    return out,dict(h=float(top+.2),r=0.,info=(0,0))

def write_mesh(name,L,meta):
    d=f'{TMP}/mesh';os.makedirs(d,exist_ok=True);o={'meta':json.dumps(meta)}
    for l,M in enumerate(L):
        p,n,t,uv,u2,c,f=M.done();sw=lambda a:np.c_[a[:,0],a[:,2],-a[:,1]]     # Z hoch -> Y hoch
        o|={f'p{l}':sw(p).astype(np.float32),f'n{l}':sw(nz(n)).astype(np.float32),f't{l}':np.c_[sw(t[:,:3]),t[:,3]].astype(np.float32),f'uv{l}':uv.astype(np.float32),f'u2{l}':u2.astype(np.float32),f'c{l}':(np.clip(c,0,1)*255).astype(np.uint8),f'f{l}':f.astype(np.int32)}
    np.savez_compressed(f'{d}/{name}.npz',**o)
def baeume(names):
    A=arten()
    for n in names or A:
        L,m=A[n]();write_mesh(n,L,m);P=L[0].done()[0];print(f'{n:15s} Dreiecke {[M.tris() for M in L]} Hoehe {m["h"]:.1f} Breite {np.ptp(P[:,0]):.1f} {m["info"]}',flush=True)

# ---------------------------------------------------------------- Fernansichten (Impostor)
def _dil(c,a):
    m=a>.5;_,l=cv2.distanceTransformWithLabels((~m).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL);ys,xs=np.nonzero(m);t=np.zeros(l.max()+1,np.int64);t[l[ys,xs]]=ys*m.shape[1]+xs;return c.reshape(-1,3)[t[l]].reshape(c.shape)
def fern(names):
    """12 Azimute x 2 Hoehenwinkel, orthografisch; Farbe+Alpha, Normale im Ansichtsraum (x rechts, y oben, z zum Auge), AO"""
    A=list(arten())
    for name in names or A:
        if name in('stumpf','totholz','polter'):continue   # nur im Nahbereich sichtbar
        z=np.load(f'{TMP}/mesh/{name}.npz');p,n,uv,u2,c,f=z['p0'],z['n0'],z['uv0'],z['u20'],z['c0'].astype(np.float32)/255,z['f0'];art=ARTEN[int(u2[u2[:,1]>.5][0,0])];bark=int(u2[u2[:,1]<.5][0,0]) if (u2[:,1]<.5).any() else 0
        P=np.c_[p[:,0],-p[:,2],p[:,1]];N=np.c_[n[:,0],-n[:,2],n[:,1]];top=float(P[:,2].max());wid=float(np.abs(P[:,:2]).max());rad=float(np.linalg.norm(P[:,:2],axis=1).max());cs=max(top*1.05,2*rad*1.03*IH/IW)  # Bildhoehe in m
        bpy,s=scene(IW,IH,48);o=mesh_obj(bpy,name,P,[f],uv,c,N,{'u2':np.c_[u2,np.zeros(len(u2))]})
        m=bpy.data.materials.new('m');m.use_nodes=True;t=m.node_tree;t.nodes.clear();T=t.nodes.new;L=t.links.new;out=T('ShaderNodeOutputMaterial');mix=T('ShaderNodeMixShader');em=T('ShaderNodeEmission');L(T('ShaderNodeBsdfTransparent').outputs[0],mix.inputs[1]);L(em.outputs[0],mix.inputs[2]);L(mix.outputs[0],out.inputs[0])
        def img(arr,nm):
            i=bpy.data.images.new(nm,arr.shape[1],arr.shape[0],alpha=True,float_buffer=True);i.colorspace_settings.name='Non-Color';i.pixels.foreach_set(np.ascontiguousarray(arr[::-1],np.float32).ravel());i.pack();q=T('ShaderNodeTexImage');q.image=i;return q
        d=np.load(f'{TMP}/work/zweig_{art}.npz');lf=img(np.dstack([_dil(d['col'],d['a']),d['a']]).astype(np.float32),'l');ln=img(np.dstack([d['n']*.5+.5,d['a']]).astype(np.float32),'ln');rc,_,_=rinde_bild(RINDE[bark]);bk=img(np.dstack([s2l(rc),np.ones(rc.shape[:2])]).astype(np.float32)[::2,::2],'b')
        # Godot-UV: v nach unten; Blender: v nach oben
        uvn=T('ShaderNodeUVMap');uvn.uv_map='uv';fl=T('ShaderNodeVectorMath');fl.operation='MULTIPLY_ADD';fl.inputs[1].default_value=(1,-1,1);fl.inputs[2].default_value=(0,1,0);L(uvn.outputs[0],fl.inputs[0])
        for q in(lf,ln,bk):L(fl.outputs[0],q.inputs[0])
        at=T('ShaderNodeAttribute');at.attribute_name='u2';sp=T('ShaderNodeSeparateColor');L(at.outputs['Color'],sp.inputs[0]);ac=T('ShaderNodeAttribute');ac.attribute_name='col';sc=T('ShaderNodeSeparateColor');L(ac.outputs['Color'],sc.inputs[0]);sn=T('ShaderNodeAttribute');sn.attribute_name='sn'
        lt=T('ShaderNodeMath');lt.operation='GREATER_THAN';lt.inputs[1].default_value=.5;L(sp.outputs[1],lt.inputs[0]);isl=lt.outputs[0]
        g15=T('ShaderNodeMath');g15.operation='GREATER_THAN';g15.inputs[1].default_value=1.5;L(sp.outputs[1],g15.inputs[0])
        sel=T('ShaderNodeMix');sel.data_type='RGBA';L(isl,sel.inputs[0]);L(bk.outputs[0],sel.inputs[6]);L(lf.outputs[0],sel.inputs[7]);vm=T('ShaderNodeVectorMath');vm.operation='SCALE';L(sel.outputs[2],vm.inputs[0]);br=T('ShaderNodeMath');br.operation='MULTIPLY_ADD';br.inputs[1].default_value=.28;br.inputs[2].default_value=.86;L(sc.outputs[1],br.inputs[0]);L(br.outputs[0],vm.inputs['Scale'])
        ga=T('ShaderNodeMath');ga.operation='GREATER_THAN';ga.inputs[1].default_value=.5;L(lf.outputs[1],ga.inputs[0]);mx=T('ShaderNodeMath');mx.operation='MAXIMUM';L(ga.outputs[0],mx.inputs[0]);L(g15.outputs[0],mx.inputs[1]);sa=T('ShaderNodeMix');sa.data_type='FLOAT';L(isl,sa.inputs[0]);sa.inputs[2].default_value=1;L(mx.outputs[0],sa.inputs[3]);L(sa.outputs[0],mix.inputs[0])
        # Normale: Kronennormale + etwas Kartenrelief, im Ansichtsraum
        vt=T('ShaderNodeVectorTransform');vt.vector_type='NORMAL';vt.convert_from='OBJECT';vt.convert_to='CAMERA';L(sn.outputs['Vector'],vt.inputs[0]);nn=T('ShaderNodeVectorMath');nn.operation='MULTIPLY_ADD';nn.inputs[1].default_value=(.5,.5,-.5);nn.inputs[2].default_value=(.5,.5,.5);L(vt.outputs[0],nn.inputs[0])
        aoo=T('ShaderNodeCombineColor');L(sc.outputs[0],aoo.inputs[0]);L(isl,aoo.inputs[1])
        # alle 24 Ansichten als gedrehte Instanzen nebeneinander -> ein einziger Rendervorgang
        import mathutils
        o.data.materials.append(m);W_,H_=IW*INA,IH*INE;cw=cs*IW/IH;cam=bpy.data.cameras.new('c');cam.type='ORTHO';cam.sensor_fit='HORIZONTAL';cam.ortho_scale=cw*INA;co=bpy.data.objects.new('c',cam);bpy.context.collection.objects.link(co);s.camera=co;co.location=(cw*INA/2,cs*INE/2,300);cam.clip_end=900;s.render.resolution_x,s.render.resolution_y=W_,H_
        for e in range(INE):
            el=math.radians(IEL[e])
            for a in range(INA):
                az=a/INA*2*math.pi;d_=mathutils.Vector((math.sin(az)*math.cos(el),-math.cos(az)*math.cos(el),math.sin(el)));q=(-d_).to_track_quat('-Z','Y').inverted()    # Richtung zum Auge; az=0 -> Godot +Z
                k=o if e==a==0 else bpy.data.objects.new(f'k{e}_{a}',o.data)
                if k is not o:bpy.context.collection.objects.link(k)
                ctr=mathutils.Vector((0,0,cs*.48 if e==0 else top*.5));k.rotation_mode='QUATERNION';k.rotation_quaternion=q;k.location=mathutils.Vector(((a+.5)*cw,(INE-1-e+.5)*cs,0))-(q@ctr)
        R_=[]
        for k,so in(('c',vm.outputs[0]),('n',nn.outputs[0]),('a',aoo.outputs[0])):
            L(so,em.inputs[0]);s.cycles.samples=24 if k=='c' else 9;s.render.filepath=f'{TMP}/work/_f_{name}.exr';bpy.ops.render.render(write_still=True);R_.append(rd(s.render.filepath));os.remove(s.render.filepath)
        un=lambda v:v[...,:3]/np.maximum(v[...,3:],1e-3);al=np.clip(R_[0][...,3],0,1);yy,xx=np.mgrid[0:H_,0:W_];al[(yy%IH<2)|(yy%IH>IH-3)|(xx%IW<2)|(xx%IW>IW-3)]=0;col=un(R_[0]);v=un(R_[1])*2-1;v[...,2]=np.maximum(v[...,2],.05);nr=nz(v);ao=un(R_[2])[...,:2]
        np.savez_compressed(f'{TMP}/work/fern_{name}.npz',col=col.astype(np.float16),a=al.astype(np.float16),n=nr.astype(np.float16),ao=(ao[...,0]*(ORTS_AO[3] if name in ORTSBAUM else 1.)).astype(np.float16),leaf=ao[...,1].astype(np.float16),size=cs,top=top,rad=rad);print(name,'fern: Bildhoehe %.1f m'%cs,'Farbe',np.round(l2s(col[al>.5].mean(0))*255).astype(int),flush=True)

if __name__=='__main__':
    a=sys.argv[1:]
    if 'laden' in a:laden()
    if a and a[0]=='zweige':zweige(a[1:] or ARTEN)
    if a and a[0]=='baeume':baeume(a[1:])
    if a and a[0]=='fern':fern(a[1:])
