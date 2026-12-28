#!/usr/bin/env python3
"""ZWEITAKT - baut aus den amtlichen LoD2-Koerpern echte Haeuser (Fassaden, Fachwerk, Daecher, Gauben, Kamine, Solar ...).
Eingang: game/data/{buildings.bin,buildings_meta.json,map.json,height.r32}; Rohdaten $ZT_ROH (Luftbild dop/, Oberflaechenmodell out/dom.npy).
Ausgang: game/baked/bld_raw/{netze.bin,netze.json,teile_lage.bin,dachatlas.png,schilder.png}  -> danach game/dev/bake_buildings.gd.
Aufruf: python3 tools/bake_buildings.py [--nur x,z,r;x,z,r] [--prozesse 3]"""
import os,sys,json,math,struct,time,numpy as np,cv2,shapely
from shapely.geometry import Polygon,box,Point,LineString,MultiPolygon
from shapely.ops import unary_union
from shapely.strtree import STRtree
from shapely import affinity
import mapbox_earcut as ec
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));DATA=ROOT+'/game/data/';RAW=os.environ.get('ZT_BLD') or ROOT+'/game/baked/bld_raw';ROH=os.environ.get('ZT_ROH','/tmp/claude-0/s/774785565310/scratchpad')
os.makedirs(RAW,exist_ok=True);open(RAW+'/.gdignore','w').close()
# Eigene Zellen ('S<index>', zur Laufzeit einzeln ausblendbar): alles, was 'wahrzeichen' ersetzt (ersetzt.json) + Edeka (1805, 2215) und der Werkstatt-Schuppen (3614)
SONDER={146,204,225,281,287,288,289,824,994,1281,3592,3613,3616,3617,3679,1805,2215,3614}
if os.path.exists(ROOT+'/game/assets/models/wahrzeichen/ersetzt.json'):
    q=json.load(open(ROOT+'/game/assets/models/wahrzeichen/ersetzt.json'));SONDER|={int(i) for L in(q.values() if isinstance(q,dict) else [q]) for i in L}
MARKT=np.array([15.,975.]);SCHLEG=np.array([-100.,925.])
NAH,FERN,TEIL=64.,128.,32.
# Materialschichten (tools/bake_buildings_tex.py)
KRATZ,GLATT,QUADER,BRUCH,BRETT_S,BRETT_W,TRAPEZ,BETON,BALKEN,PANEEL,SCHINDEL,PFANNE,BIBER,FALZ,KIES,FOLIE=range(16);FARBE=16;FENSTER_FERN=17
# Teile (Reihenfolge = blender/fenster.py)
TN=['fenster','haustuer','alttuer','garagentor','scheunentor','schaufenster','industrietor','dachfenster','balkon','traufe_pfanne','traufe_biber','traufe_falz','first','ortgang','solar','kamin','lichtkuppel','klima','schuessel','bogenfenster','schild','nebentuer']
TI={n:i for i,n in enumerate(TN)}
def hx(s):return tuple(int(s[i:i+2],16) for i in(0,2,4))
# Haeuser haben ihr Baualter aus daten/haus_klassen.json (belegt), KEIN Wuerfel fuer alt oder neu. Klassen: 0 alter Kern, 1 bis 1968, 2 1969-1990, 3 1991-2010, 4 ab 2011.
# Farbanteile je Klasse: uebergabe stadt_soll.json 'fassaden' (geschaetzt an Fotos): fast alles Weiss und Creme
PUTZ_K=[[(40,'E3D8BE'),(32,'E5E2DA'),(12,'DFCD9E'),(6,'E0CFC4')],
        [(46,'E6E4DD'),(33,'E4DAC5'),(7,'E3D7B4'),(10,'D6D6D1'),(4,'E1D2C7')],
        [(60,'E7E5DF'),(29,'E3DAC6'),(11,'D5D5D0')],
        [(65,'E9E8E3'),(20,'E6DFCB'),(8,'E6DBB8'),(7,'D9D9D5')],
        [(74,'EAEAE7'),(20,'D4D6D5'),(6,'E4E0D5')]]
RAHMEN_P=['ECECEA','6B4630','3A3D40','8A6A4A','D8D2C2','4B5A4C']          # 0 weiss 1 braun 2 anthrazit 3 hellbraun 4 creme 5 gruen
AKZENT=['3B4E49','5A3A28','6B2C26','55646F','3A3D40','7A5A3C','DADAD6','8B8D8E','4A3020','2F4A63','A08A66','C7C9C8','7C2F22','E3DFD4','2F6F9A','B0471F']  # Laeden/Tueren/Tore
class R:
    """kleiner stabiler Zufall je Haus"""
    def __init__(s,i):s.g=np.random.default_rng(i*7919+13)
    def __call__(s,a=0.,b=1.):return float(s.g.uniform(a,b))
    def p(s,x):return s.g.random()<x
    def c(s,L):return L[int(s.g.integers(len(L)))]
    def w(s,L):
        t=sum(x[0] for x in L);q=s.g.random()*t
        for a,b in L:
            q-=a
            if q<=0:return b
        return L[-1][1]
    def i(s,a,b):return int(s.g.integers(a,b))
# ------------------------------------------------------------------ Grundlagen
class Welt:nst=0
W=Welt()
def laden():
    b=open(DATA+'buildings.bin','rb').read();n,=struct.unpack_from('<I',b,0);o=4;L=[]
    for i in range(n):
        ox,oz,gz,f,r,h,e,ns=struct.unpack_from('<iiiHHHHH',b,o);o+=22;S_=[]
        for k in range(ns):
            ty,cr,cg,cb,v,t=struct.unpack_from('<BBBBBB',b,o);o+=6
            V=np.frombuffer(b,'<i2',v*3,o).reshape(-1,3).astype(np.float64)/100;o+=v*6;T=np.frombuffer(b,np.uint8,t*3,o).reshape(-1,3).astype(int);o+=t*3
            S_.append((ty,(cr,cg,cb),V+[ox/100,gz/100-380,oz/100],T))
        L.append(dict(i=i,o=np.array([ox/100,gz/100-380,oz/100]),f=f,rt=r,h=h/100,e=e/100,s=S_))
    W.B=L;W.M=json.load(open(DATA+'buildings_meta.json'));W.map=json.load(open(DATA+'map.json'));W.hgt=np.fromfile(DATA+'height.r32',np.float32).reshape(2049,1537).astype(np.float64)
    W.dom=np.load(ROH+'/out/dom.npy',mmap_mode='r');W.exg=np.load(ROH+'/out/exg.npy',mmap_mode='r')
    k=ROOT+'/daten/gebaeude_korrektur.json';W.korr={int(i):g for i,g in json.load(open(k))['gebaeude'].items()} if os.path.exists(k) else {}      # nach Luftbild und Hoehenmodell 2025 neu geformte Haeuser
    W.solar={int(i):g for i,g in json.load(open(ROOT+'/daten/dach_solar.json'))['felder'].items()}      # Solarfelder, am Luftbild abgelesen
    k=json.load(open(ROOT+'/daten/haus_klassen.json'));W.kla,W.sic=k['klasse'],k['sicher'];W.fachw={int(i):g for i,g in k['fachwerk'].items()};W.foto={int(i):g for i,g in k['foto'].items()}
    W.fp=[Polygon(m['p']).buffer(0) for m in W.M];W.fpt=STRtree(W.fp);W.fpp=[shapely.prepare(p) for p in W.fp]
    nd=W.map['nodes'];seg=[];inf=[]
    for r in W.map['roads']:
        if r['k'] in('path','footway','steps','track','cycleway','bridleway','motorway','motorway_link','construction','proposed'):continue
        p=[nd[q] for q in r['p']]
        for a,c in zip(p,p[1:]):
            if a!=c:seg.append(LineString([a,c]));inf.append((r.get('n',''),r['w'],r['k']))
    W.st=STRtree(seg);W.seg=seg;W.sinf=inf;gruppen()
def gruppen():
    """W.kl = Hausklasse, W.gr = Stilgruppe je Gebaeude: Reihenhauszeilen und Doppelhaeuser sehen gleich aus, Garagen passen zum Haus daneben"""
    n=len(W.M);A=[art(b,m) for b,m in zip(W.B,W.M)];g=list(range(n))
    # Unsicheres Alter = schlichtes heutiges Putzhaus (3), nie ein Altbau
    kl=[int(k) if k!='-' and s=='h' else 3 for k,s in zip(W.kla.ljust(n,'4'),W.sic.ljust(n,'h'))]
    def w(i):
        while g[i]!=i:g[i]=g[g[i]];i=g[i]
        return i
    for i in range(n):
        if A[i] not in('haus','garage') or not W.M[i]['p']:continue
        a,b=W.M[i],W.B[i]
        for j in W.fpt.query(W.fp[i].buffer(.3)):
            j=int(j)
            if j<=i or A[j]!=A[i] or W.fp[i].distance(W.fp[j])>.3:continue
            c,d=W.M[j],W.B[j]
            if A[i]=='garage' or (max(a['a'],c['a'])<1.3*min(a['a'],c['a']) and abs(b['h']-d['h'])<1.2 and abs(b['e']-d['e'])<1.2 and (W.kla+'4'*n)[i]!='0' and (W.kla+'4'*n)[j]!='0'):g[w(j)]=w(i)
    G={}
    for i in range(n):G.setdefault(w(i),[]).append(i)
    for L in G.values():
        if len(L)>1 and A[L[0]]=='haus':
            q=[kl[i] for i in L if W.sic[i:i+1] in('h','')] or [3];z=max(set(q),key=lambda k:(q.count(k),k))
            for i in L:kl[i]=z
    W.kl=kl;W.gr=[w(i) for i in range(n)];W.art_=A;W.hz={}
    for L in G.values():         # Garagen: Farbe und Klasse vom naechsten Wohnhaus
        if A[L[0]]!='garage':continue
        P=unary_union([W.fp[i] for i in L]);q=[(W.fp[j].distance(P),int(j)) for j in W.fpt.query(P.buffer(14)) if A[j]=='haus' and W.M[j]['a']>45]
        if q:
            j=min(q)[1]
            for i in L:kl[i]=kl[j];W.hz[i]=j
def H(x,z):
    fx=min(max((x+1536)*.5,0),1535.999);fz=min(max((z+2048)*.5,0),2047.999);i=int(fx);j=int(fz);a=fx-i;b=fz-j;h=W.hgt
    return (h[j,i]*(1-a)+h[j,i+1]*a)*(1-b)+(h[j+1,i]*(1-a)+h[j+1,i+1]*a)*b
_t={}
def kachel(i,j):
    if (i,j) not in _t:
        if len(_t)>14:_t.pop(next(iter(_t)))
        _t[i,j]=cv2.imread(ROH+f'/dop/t_{i}_{j}.jpg')
    return _t[i,j]
NAHT_G=np.array([1.42,1.28,1.08]);NAHT_O=np.array([-51.,-37.,-11.])        # Suedbefliegung an Nordbefliegung angleichen (B,G,R)
def luft(x0,z0,w,h):
    """Luftbild-Ausschnitt BGR float, 0.25 m, w x h Pixel ab Weltpunkt"""
    l=int(round((x0+1536)*4));t=int(round((z0+2048)*4));im=np.zeros((h,w,3),np.float32)
    for i in range(max(0,l//2048),min(5,(l+w-1)//2048)+1):
        for jj in range(max(0,t//2048),min(7,(t+h-1)//2048)+1):
            T=kachel(i,7-jj);a=max(l,i*2048);b=min(l+w,i*2048+2048);c=max(t,jj*2048);d=min(t+h,jj*2048+2048)
            if a<b and c<d:im[c-t:d-t,a-l:b-l]=T[c-jj*2048:d-jj*2048,a-i*2048:b-i*2048]
    rows=(np.arange(h)+t)/4-2048>-252
    im[rows]=im[rows]*NAHT_G.astype(np.float32)+NAHT_O.astype(np.float32)
    return im,(l/4-1536,t/4-2048)
SONNE=np.array([math.cos(math.radians(35.3))*math.sin(math.radians(114.3)),math.sin(math.radians(35.3)),-math.cos(math.radians(35.3))*math.cos(math.radians(114.3))]);AMB=.385
lin=lambda a:np.where(a<=.04045,a/12.92,((np.maximum(a,0)+.055)/1.055)**2.4)
srgb=lambda a:np.where(a<=.0031308,a*12.92,1.055*np.maximum(a,1e-6)**(1/2.4)-.055)
def albedo(bgr,n):
    """Luftbildfarbe -> Albedo (linear RGB): Dunst abziehen, Sonnenstand herausrechnen, Saettigung anheben"""
    c=lin(np.clip((bgr[...,::-1]/255-.10)/.90,.004,1.2));c=c/(max(0,float(n@SONNE))+AMB)*.62
    r,b=c[...,:1],c[...,2:];w=np.clip((1-b/np.maximum(r,1e-4)-.10)/.25,0,1) if n[1]<.985 else 0.      # rote/braune Ziegel: Blaustich der Luftschicht heraus, kraeftiger
    c=c*(1-w*np.array([-.10,.02,.14]));l=c.mean(-1,keepdims=True);return np.clip(l+(c-l)*(1.18+.40*w),.012,.80)
def tri2(poly):
    """Polygon mit Loechern -> (Punkte, Dreiecke CCW)"""
    if poly.is_empty or poly.geom_type!='Polygon' or poly.area<2e-4:return None
    poly=shapely.geometry.polygon.orient(poly);rg=[np.asarray(r.coords)[:-1] for r in [poly.exterior,*poly.interiors]];v=np.vstack(rg);t=ec.triangulate_float64(v,np.cumsum([len(r) for r in rg]).astype(np.uint32)).reshape(-1,3)
    if len(t)==0:return None
    a,b,c=v[t[:,0]],v[t[:,1]],v[t[:,2]];s=(b[:,0]-a[:,0])*(c[:,1]-a[:,1])-(b[:,1]-a[:,1])*(c[:,0]-a[:,0]);t[s<0]=t[s<0][:,::-1];return v,t[np.abs(s)>1e-7]
def polys(g):
    if g.is_empty:return []
    if g.geom_type=='Polygon':return [g]
    return [q for q in getattr(g,'geoms',[]) if q.geom_type=='Polygon']
class Buf:
    def __init__(s):s.L=[];s.n=0
    def add(s,P,N,uv,uv2,col,cus,I):
        n=len(P)
        if n==0 or len(I)==0:return
        P=np.asarray(P,np.float64);s.L.append((P,np.broadcast_to(np.asarray(N,np.float32),(n,3)),np.asarray(uv,np.float32),np.broadcast_to(np.asarray(uv2,np.float32),(n,2)),np.broadcast_to(np.asarray(col,np.uint8),(n,4)),np.broadcast_to(np.asarray(cus,np.uint8),(n,4)),np.asarray(I,np.int32).reshape(-1,3)+s.n));s.n+=n
    def quad(s,q,n,uv,col,cus=(255,128,0,0),uv2=(9,9)):s.add(q,n,uv,uv2,col,cus,[[0,1,2],[0,2,3]])
    def box(s,c,ax,ay,az,hx_,hy,hz,col,cus=(255,128,0,0),uv2=(9,9),skip=''):
        """Quader um Mittelpunkt c mit Achsen ax,ay,az (Einheitsvektoren) und Halbmassen"""
        c=np.asarray(c,float);D=[(ax,ay,az,hx_,hy,hz,'z'),(-ax,ay,-az,hx_,hy,hz,'Z'),(-az,ay,ax,hz,hy,hx_,'x'),(az,ay,-ax,hz,hy,hx_,'X'),(ax,-az,ay,hx_,hz,hy,'y'),(ax,az,-ay,hx_,hz,hy,'Y')]
        for u,v,n,a,b,d,k in D:
            if k in skip:continue
            m=c+n*d;s.quad([m-u*a-v*b,m+u*a-v*b,m+u*a+v*b,m-u*a+v*b],n,[(0,0),(2*a,0),(2*a,2*b),(0,2*b)],col,cus,uv2)
    def out(s):
        if not s.L:return None
        return tuple(np.concatenate([l[k] for l in s.L]) for k in range(7))
UP=np.array([0.,1.,0.])
class Fac:
    """Fassade: Ebene mit (u,v); u = rechts von aussen, v = Hoehe"""
    def __init__(s,n,d,P):
        s.n=np.array([n[0],0.,n[1]]);s.T=np.array([n[1],0.,-n[0]]);s.d=d;s.P=P;s.u0,s.v0,s.u1,s.v1=P.bounds;s.W=s.u1-s.u0;s.op=[];s.dach=False
    def p(s,u,v,o=0.):return s.T*u+s.n*(s.d+o)+UP*v
    def pp(s,uv,o=0.):uv=np.asarray(uv);return uv[:,:1]*s.T+s.n*(s.d+o)+uv[:,1:]*UP
    def xz(s,u,o=0.):q=s.T*u+s.n*(s.d+o);return q[0],q[2]
    def gnd(s,u,o=.3):return H(*s.xz(u,o))
def schnitt(P,v):
    """u-Intervalle des Polygons auf Hoehe v"""
    X=[]
    for r in [P.exterior,*P.interiors]:
        a=np.asarray(r.coords);y0,y1=a[:-1,1],a[1:,1];k=(y0<=v)!=(y1<=v)
        if k.any():X+=list(a[:-1,0][k]+(v-y0[k])/(y1[k]-y0[k])*(a[1:,0][k]-a[:-1,0][k]))
    X.sort();return [(X[i],X[i+1]) for i in range(0,len(X)-1,2) if X[i+1]-X[i]>.05]
def fassaden(b):
    G=[]
    for ty,_,V,T in b['s']:
        if ty:continue
        q=V[T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0);l=math.hypot(n[0],n[2])
        if l<1e-4:continue
        n=n[[0,2]]/l;Tn=np.array([n[1],-n[0]]);d=float((V[:,[0,2]]@n).mean());uv=np.c_[V[:,[0,2]]@Tn,V[:,1]]
        try:P=unary_union([Polygon(uv[t]).buffer(.004,join_style=2) for t in T])
        except Exception:continue
        for g in G:
            if g[0]@n>.9994 and abs(g[1]-d)<.06:
                uv2=np.c_[V[:,[0,2]]@np.array([g[0][1],-g[0][0]]),V[:,1]];g[2].append(unary_union([Polygon(uv2[t]).buffer(.004,join_style=2) for t in T]));break
        else:G.append([n,d,[P]])
    F=[]
    for n,d,L in G:
        P=unary_union(L).buffer(-.0038,join_style=2).simplify(.006)
        for q in polys(P):
            if q.area>.08:F.append(Fac(n,d,Polygon(q.exterior,[h for h in q.interiors if Polygon(h).area>.05])))
    return F
def ringe(T):
    """Randlinien (Punktfolgen) aus den Dreiecken"""
    E={}
    for t in T:
        for a,e in((t[0],t[1]),(t[1],t[2]),(t[2],t[0])):
            if (e,a) in E:del E[e,a]
            else:E[a,e]=1
    left={a:e for a,e in E};rings=[]
    while left:
        a0=next(iter(left));r=[a0];a=left.pop(a0)
        while a!=a0 and a in left:r.append(a);a=left.pop(a)
        if len(r)>2:rings.append(r)
    return rings
def first_stutzen(F):
    """Dachflaechen, die sich am First ueberkreuzen (Ueberstand ueber den First hinaus), auf die Schnittlinie kuerzen"""
    weg={};dazu={}
    for i,f in enumerate(F):
        for j in range(i+1,len(F)):
            g=F[j]
            if f['ty']!=2 or g['ty']!=2 or f['pl'].distance(g['pl'])>.03:continue
            A=f['n'][[0,2]]/f['n'][1]-g['n'][[0,2]]/g['n'][1];d=f['d']/f['n'][1]-g['d']/g['n'][1];l=math.hypot(*A)     # y_f - y_g = d - A.x
            if l<.08:continue
            c=np.array(f['pl'].centroid.coords[0]);c2=np.array(g['pl'].centroid.coords[0])
            if d-c@A>0 or d-c2@A<0:continue       # Kehle oder gestaffelte Daecher
            n=A/l;t=np.array([-n[1],n[0]]);m=n*(d/l);m=m+t*((c-m)@t);H_=Polygon([m+t*200,m-t*200,m-t*200-n*200,m+t*200-n*200])      # Seite mit y_f > y_g
            for p,q,P in((i,j,f['pl'].intersection(H_)),(j,i,g['pl'].difference(H_))):
                for e in polys(P):
                    k=np.abs((np.asarray(e.exterior.coords)-m)@n).max()
                    if .03<k<.75 and e.area>.01:weg.setdefault(p,[]).append(e.buffer(.002));dazu.setdefault(q,[]).append(e.buffer(.004,join_style=2))
    for i,L in weg.items():
        f=F[i];P=unary_union([f['pl'].buffer(.003,join_style=2).difference(unary_union(L)),*dazu.get(i,[])]).buffer(-.004,join_style=2).buffer(.002,join_style=2).simplify(.006);P=max(polys(P),key=lambda q:q.area,default=None)
        if P is None or P.area<.3:continue
        t=tri2(P)
        if t is None:continue
        v,T=t;f['V']=np.c_[v[:,0],[f['y'](*q) for q in v],v[:,1]];f['T']=T[:,::-1];f['rings']=ringe(f['T']);f['pl']=P;f['ar']=P.area/f['n'][1]
    return len(weg)
def verschmelzen(F):
    """Dachflaechen, die im LoD2 zerstueckelt sind, aber in einer Ebene liegen, zu einer Flaeche vereinen (sonst Haarrisse und Stufen)"""
    n=len(F);g=list(range(n))
    def w(i):
        while g[i]!=i:i=g[i]
        return i
    for i in range(n):
        for j in range(i+1,n):
            a,b=F[i],F[j]
            if a['ty']!=b['ty'] or a['n']@b['n']<.9985 or w(i)==w(j) or a['pl'].distance(b['pl'])>.05:continue
            S=a['pl'].buffer(.06).intersection(b['pl'].buffer(.06))
            if S.length<.6:continue
            q=S.centroid.coords[0]
            if abs(a['y'](*q)-b['y'](*q))<.2:g[w(j)]=w(i)
    R=[]
    for i in range(n):
        if w(i)!=i:continue
        L=[F[j] for j in range(n) if w(j)==i]
        if len(L)<2:R.append(F[i]);continue
        P=unary_union([f['pl'].buffer(.03,join_style=2) for f in L]).buffer(-.03,join_style=2).simplify(.012);P=[q for q in polys(P) if q.area>.05]
        A=sum(f['ar'] for f in L);m=sum(f['n']*f['ar'] for f in L);m/=np.linalg.norm(m);c=sum(np.array([f['pl'].centroid.x,f['y'](f['pl'].centroid.x,f['pl'].centroid.y),f['pl'].centroid.y])*f['ar'] for f in L)/A;d=float(m@c)
        y=lambda x,z,n=m,d=d:(d-n[0]*x-n[2]*z)/n[1];tr=tri2(P[0]) if len(P)==1 else None
        if tr is None or max(abs(f['y'](*q)-y(*q)) for f in L for q in f['pl'].exterior.coords)>.16:R+=L;continue
        v,T=tr;f=dict(max(L,key=lambda f:f['ar']));V=np.c_[v[:,0],[y(*q) for q in v],v[:,1]];h=math.hypot(m[0],m[2]);f.update(V=V,T=T[:,::-1],n=m,d=d,y=y,pl=P[0],ar=P[0].area/m[1])
        if h>.02:f['s']=np.array([-m[0]/h,0,-m[2]/h]);f['t']=np.array([m[2]/h,0,-m[0]/h]);f['tan']=h/m[1]
        f['b']=np.cross(m,f['t']);f['rings']=ringe(f['T']);R.append(f)
    return R
def dachflaechen(b):
    F=[]
    for ty,c,V,T in b['s']:
        if ty==0:continue
        q=V[T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0);l=np.linalg.norm(n)
        if l<1e-5:continue
        n/=l
        if n[1]<0:n=-n;T=T[:,::-1]
        rings=ringe(T)
        if not rings:continue
        try:pl=unary_union([Polygon(V[t][:,[0,2]]).buffer(1e-4) for t in T])
        except Exception:continue
        d=float(n@V[T[0,0]]);f=dict(ty=ty,col=c,V=V,T=T,n=n,d=d,rings=rings,pl=pl,y=lambda x,z,n=n,d=d:(d-n[0]*x-n[2]*z)/n[1],ar=pl.area/n[1]);h=math.hypot(n[0],n[2])
        if h>.02:f['s']=np.array([-n[0]/h,0,-n[2]/h]);f['t']=np.array([n[2]/h,0,-n[0]/h]);f['tan']=h/n[1]      # s = Grundriss-Richtung dachaufwaerts, t = entlang Traufe (rechts von aussen)
        else:f['s']=np.array([0,0,-1.]);f['t']=np.array([1.,0,0]);f['tan']=0.
        f['b']=np.cross(n,f['t']);F.append(f)
    F=verschmelzen(F);first_stutzen(F)
    return F
def dachhoehe(bi,x,z):
    best=None
    for f in W.dach(bi):
        if f['pl'].contains(Point(x,z)):
            y=f['y'](x,z);best=y if best is None else max(best,y)
    return best
_dc={}
def _dach(bi):
    if bi not in _dc:
        if len(_dc)>400:_dc.clear()
        _dc[bi]=dachflaechen(W.B[bi])
    return _dc[bi]
W.dach=_dach
# ------------------------------------------------------------------ Einordnung
LADEN_POI={'supermarket','chemist','pharmacy','butcher','bakery','hairdresser','florist','convenience','post_office','toys','bank','travel_agency','medical_supply','fast_food','restaurant','bar','car','car_parts','trade','sports','gift','garden_centre','gambling','physiotherapist','doctors','dentist','veterinary','alternative','library','police'}
def art(b,m):
    f=b['f'];a=m['a'];h=b['h'];k='haus'
    if f==1800:return 'nix'
    if W.korr.get(b['i'],{}).get('form')=='fahrsilo':return 'fahrsilo'
    if f in(1610,):return 'dach'
    if f==2463:k='garage'
    elif f in(2721,2723,2724,2726,2729):k='scheune' if a>38 and h>4 else 'schuppen'
    elif f in(1312,1313):k='huette' if a<70 else 'haus'
    elif f in(2112,2111,2140,2120,2130,2055):k='halle' if a>90 else ('garage' if a<45 and h<4 else 'halle')
    elif f in(2020,2050,3010,3012,3021,3062,3065,3075,3072,2071,3210,3211,3220,3090):k='zweck' if a>130 else 'haus'
    elif f in(1201,1205,1260,1008):k='silo'
    elif f in(2523,2501,2513,3080) and a<60:k='technik'
    elif f==3041:k='kirche'
    if k=='haus' and h<3.4 and a<45:k='schuppen'
    return k
def stil(b,m,F,D):
    """Aussehen eines Hauses nach Klasse. Fachwerk, Klapplaeden, Sprossen, Sandstein nur mit Beleg (daten/haus_klassen.json)"""
    i=b['i'];s=Welt();s.r=R(i);s.i=i;h=W.hz.get(i,i);fo=dict(W.foto.get(h,{}));fo=fo if h==i else {k:v for k,v in fo.items() if k in('putz','tor')};s.fo=fo;s.k=fo.get('art') or art(b,m);c=np.array(m['c']);s.c=c;s.poi=m.get('poi',[]);k=s.kl=W.kl[i];r=R(200000+W.gr[h])
    s.gew=c[1]<-1050 and c[0]>300 and s.k in('halle','zweck','haus','silo','technik');s.ort=min(np.hypot(*(c-MARKT)),np.hypot(*(c-SCHLEG)))<230;s.laeden=False
    s.putz=hx(fo.get('putz') or r.w(PUTZ_K[k]));m_=sum(s.putz)/3
    if m_>198:s.putz=tuple((m_+(x-m_)*1.22)*.925 for x in s.putz)      # Fassadenweiss ist draussen nie reinweiss: sonst laufen Wand, Rahmen und Rollladen in der Sonne zu einer weissen Flaeche zusammen
    j=r(.965,1.02);s.putz=tuple(int(min(238,x*j)) for x in s.putz);s.seed=r.i(0,256)
    if s.k in('halle','zweck'):g=sum(s.putz)/3;s.putz=tuple(int(.28*x+.72*min(230,g*1.03+d)) for x,d in zip(s.putz,(2,0,-4)))      # Maerkte, Schulen, Hallen: gebrochenes Weiss oder Grau
    steil=any(f['ty']==2 and f['tan']>.6 for f in D);s.steil=steil
    q=r();s.rahmen=[0 if q<.85 else 1,0 if q<.84 else 1,0 if q<.52 else 1,0 if q<.87 else 1 if q<.95 else 2,2 if q<.65 else 0][k];s.rahmen=fo.get('rahmen',s.rahmen)
    s.fach=i in W.fachw;s.balken=hx(W.fachw[i][1]) if s.fach else (60,42,32)
    if s.fach:s.putz=hx(W.fachw[i][0])
    if 'laden' in fo:s.laeden=True;s.laden=fo['laden']
    s.rollo=not s.laeden and not s.fach
    s.sockel=hx(fo.get('sockel') or r.c([['8C8880','9A8F7E'],['8C8880','A09B90','938E84'],['857D72','8C8880','77716A'],['A3A19B','B4B0A6','8F8E8A'],['8E9092','74787B','B4B6B5']][k]))
    s.tuer=r.w([[(5,1),(3,8),(2,5)],[(4,6),(3,1),(2,7),(2,5)],[(5,1),(3,5),(2,6),(1,7)],[(5,6),(2,4),(2,7),(1,1)],[(6,4),(3,7),(2,6)]][k])
    s.tor=fo.get('tor',r.w([[(5,1),(3,8)],[(4,6),(3,7),(3,1)],[(6,1),(2,5),(4,6)],[(7,6),(2,7),(1,1)],[(5,7),(4,4),(3,6)]][k]));s.sek=r.p([.0,.35,.25,.75,1.][k])
    s.rolloc=r.w([[(4,13),(2,11)],[(5,6),(4,13),(2,7)],[(4,13),(3,6),(3,10)],[(6,6),(3,13),(1,7)],[(5,7),(3,4),(2,11)]][k]) if s.rahmen!=1 or k in(3,4) else r.w([(4,13),(2,10),(1,5)])
    s.holz=hx(r.w([[(5,'5B4636'),(3,'6E5540')],[(5,'5B4636'),(4,'DEDBD2'),(2,'7D6A55')],[(6,'4F3626'),(3,'6A4830'),(1,'DEDBD2')],[(6,'E2E0D8'),(2,'7D6A55'),(1,'4A4E50')],[(6,'E4E3DE'),(3,'5E6466')]][k]))
    s.rinne=hx(r.w([(5,'8D9294'),(2,'7A4B34'),(2,'5E6466')] if k<3 else [(6,'8D9294'),(2,'5E6466'),(1,'7A4B34')] if k==3 else [(6,'9A9FA1'),(4,'4A4E50')]));s.blechrohr=s.rinne
    # Masse der Fassade: Achsabstand, Fensterbreite und -hoehe, breites Wohnzimmerfenster, Bruestung
    s.sp=r(*[(2.2,2.6),(2.3,2.8),(2.6,3.2),(2.4,2.9),(2.4,3.0)][k]);s.mg=r(*[(1.,1.3),(1.1,1.5),(1.2,1.6),(1.1,1.5),(1.,1.5)][k]);s.bw=r.c([[1.0,1.05],[1.2,1.3,1.4],[1.4,1.5,1.7],[1.2,1.3,1.45],[1.1,1.3,1.45]][k]);s.bh=r.c([[1.35,1.4],[1.32,1.38],[1.3,1.38],[1.35,1.4,1.45],[1.45,1.5]][k]);s.ww=r.c([[1.4],[1.7,1.9],[2.0,2.2,2.4],[1.8,2.0],[1.9,2.3]][k]);s.zb=[.88,.90,.88,.88,.80][k]
    s.tuerglas=r.c([2,3]) if k in(1,2,3) else 2 if k==4 else 3;s.seitl=r.p([0,.10,.40,.35,.45][k]);s.vord=0 if s.fach else r.w([[(1,0)],[(5,0),(4,5),(2,6)],[(3,0),(4,6),(3,5)],[(2,0),(5,5),(2,6)],[(3,0),(6,5)]][k]);s.stu=r.w([(3,1),(4,2),(2,3)]) if k<4 else r.i(0,2)
    s.pt=r();s.balkart=fo.get('balkon') or r.w([[(1,1)],[(5,1),(2,2)],[(1,3),(6,1),(3,2)],[(6,1),(3,2)],[(5,2),(5,1)]][k]);s.breitw=r.p([0,.35,.75,.5,.55][k]);s.boden=k==4 and r.p(.75)
    s.fuge=r();s.mat=r();s.gau=r()
    return s
# ------------------------------------------------------------------ Teile-Ablage
class Lage:
    def __init__(s):s.D={}
    def add(s,name,o,X,Y_,Z,w=1.,h=1.,bits=0,st=0.,seed=.5,col=(200,200,200),a1=0,a2=0):
        """o = Ursprung, X/Y/Z = Achsen (ggf. skaliert); bits = Gruppen (Bit g-1 -> g), st 0..0.99; a1 = Rahmenfarbe, a2 = Akzentfarbe"""
        s.D.setdefault(TI[name],[]).append([X[0],Y_[0],Z[0],o[0],X[1],Y_[1],Z[1],o[1],X[2],Y_[2],Z[2],o[2],col[0]/255,col[1]/255,col[2]/255,float(a1),w,h,float(int(bits))+min(max(st,0),.99),float(a2)+min(max(seed,0),.99)])
    def fac(s,name,F,u,v,w,h,**k):s.add(name,F.p(u,v),F.T,UP,F.n,w,h,**k)
def bit(*g):return sum(1<<(x-1) for x in g)
# ------------------------------------------------------------------ Fassaden planen
def strasse(p,name=''):
    """naechste Fahrstrasse: (Abstand, Punkt); bevorzugt Strasse der Anschrift"""
    P=Point(p);best=None
    for q in W.st.query(P.buffer(70)):
        d=W.seg[q].distance(P);n,w,k=W.sinf[q];e=d-w/2-(12 if name and n==name else 0)+(7 if k=='service' and name else 0)
        if best is None or e<best[0]:best=(e,d,W.seg[q])
    if best is None:return 99.,None
    return best[1],np.asarray(best[2].interpolate(best[2].project(P)).coords[0])
def verdeckt(b,F):
    """Bereiche, vor denen direkt ein Nachbar steht: Liste (u0,u1,v_oben); setzt F.weg wenn ganz verdeckt"""
    L=[];c=F.xz((F.u0+F.u1)/2,.6);r=F.W/2+1.8;cand=[q for q in W.fpt.query(box(c[0]-r,c[1]-r,c[0]+r,c[1]+r)) if q!=b['i']]
    F.weg=False;F.eng=[]
    if not cand:return L
    n=max(2,int(F.W/.45)+1);us=np.linspace(F.u0+.08,F.u1-.08,n);du=(us[1]-us[0])/2+.02 if n>1 else F.W/2;zu=0
    for u in us:
        top=-99;tf=-99;frei=True
        for o in(.25,1.4):
            P=Point(F.xz(u,o))
            for q in cand:
                if W.fp[q].contains(P):
                    y=dachhoehe(int(q),*F.xz(u,o));y=W.B[q]['o'][1]+W.B[q]['h']*.7 if y is None else y
                    if o<1:top=max(top,y);frei=frei and int(q) not in SONDER
                    else:tf=max(tf,y)
        if top>-90:L.append((u-du,u+du,top))
        if tf>-90:F.eng.append((u-du,u+du,tf))
        iv=[a for a in schnitt(F.P,min(max(top,F.v0+.02),F.v1-.02)) if a[0]<=u<=a[1]]
        if top>F.v0+.5 and frei and (top>F.v1-.02 or not iv):zu+=1
    F.weg=zu==n;return L
EINGANG={234:(-61.75,970.52)}                                     # Haus -> Punkt (x,z) der Haustuer; 234 = Polizeiposten (Schild und Vordach: wz_edeka.py polizei)
SCHAUFENSTER_POI={'supermarket','chemist','pharmacy','butcher','bakery','hairdresser','florist','convenience','post_office','toys','bank','travel_agency','medical_supply','car','car_parts','trade','sports','gift','garden_centre'}      # Wirtshaus, Praxis, Buecherei: normale Fenster
def geschosse(b,m,s,F,D):
    """z0 (Fussboden EG), fh, n; Strassen- und Gartenseite, Tuer"""
    name=m.get('str','');r=s.r;best=None
    for f in F:
        f.zu=verdeckt(b,f);f.g0,f.g1=f.gnd(f.u0),f.gnd(f.u1);f.gm=(f.g0+f.g1)/2;uu=(f.u0+f.u1)/2;pm=np.array(f.xz(uu,.5));d,q=strasse(pm,name);f.str=d;f.rolle='seite'
        f.breit=max((x[1]-x[0] for x in schnitt(f.P,max(f.gm,f.v0)+1.2)),default=0);f.uq=uu
        face=0 if q is None else float(f.n[[0,2]]@((q-pm)/(np.hypot(*(q-pm))+1e-6)));f.face=face;f.gruen=0.
        off=sum(1 for u in np.linspace(f.u0+.3,f.u1-.3,5) if f.P.contains(box(u-.2,max(f.gm,f.v0)+.3,u+.2,max(f.gm,f.v0)+1.9)) and not any(a<=u<=c and t>f.gm+1 for a,c,t in f.zu+f.eng))/5
        f.off=off;tief=f.v0<f.gm+1.0;sc=(face*1.3-d/45+min(f.breit,9)/16+(.25 if tief else -3)+off*1.2-(1 if f.breit<1.5 else 0)) if off>0 and f.breit>1.2 else -9;f.sc=sc
        if best is None or sc>best.sc:best=f
    if b['i'] in EINGANG:                                        # Eingang von Hand auf die richtige Seite legen
        w=np.array(EINGANG[b['i']]);best=min((f for f in F if f.breit>3),key=lambda f:min(np.hypot(*(np.array(f.xz(u,0.))-w)) for u in np.linspace(f.u0,f.u1,60)),default=best)
    s.front=best
    if best is None:return
    best.rolle='strasse'
    for f in F:
        if f is not best and f.n@best.n<-.8 and f.breit>3:f.rolle='garten'
    e=[(f.breit,min(schnitt_top(f))) for f in F if f.breit>2.5 and f.v0<f.gm+1];s.zt=np.average([x[1] for x in e],weights=[x[0] for x in e]) if e else b['o'][1]+b['e'];s.steps=0
def schnitt_top(f):
    """Oberkante der Fassade an 3 Stellen"""
    O=[]
    for t in(.06,.5,.94):
        u=f.u0+f.W*t;l=[y for y in _vschnitt(f.P,u)];O.append(max(l) if l else f.v1)
    return O
def _vschnitt(P,u):
    X=[];a=np.asarray(P.exterior.coords);x0,x1=a[:-1,0],a[1:,0];k=(x0<=u)!=(x1<=u);return list(a[:-1,1][k]+(u-x0[k])/(x1[k]-x0[k])*(a[1:,1][k]-a[:-1,1][k]))
def frei(f,u,v,w,h,mg=.0,gnd=.2,seit=.30,oben=.25):
    """passt Rechteck (Mitte u, unten v) in die Fassade, ohne Nachbarn/Gelaende/andere Oeffnungen zu beruehren?"""
    if not f.P.contains(box(u-w/2-seit,v+.02,u+w/2+seit,v+h+oben)):return False
    if gnd is not None and v<max(f.gnd(u-w/2),f.gnd(u+w/2))+gnd:return False
    for a,c,t in f.zu:
        if a<u+w/2+.12 and c>u-w/2-.12 and t>v-.25:return False
    if mg<1:
        for a,c,t in f.eng:
            if a<u+w/2 and c>u-w/2 and t>v+.2:return False
    for q in f.op:
        if abs(q['u']-u)<(q['w']+w)/2+.16+q.get('sx',0) and v<q['v']+q['h']+.15 and v+h>q['v']-.15:return False
    return True
def achsen(L,W_,sp,mg):
    a=W_-2*mg
    if a<.05:return [L+W_/2]
    n=max(1,int(round(a/sp))+1)
    if n>1 and a/(n-1)<sp*.72:n-=1
    return [L+W_/2] if n==1 else list(np.linspace(L+mg,L+W_-mg,n))
def oeffne(f,t,u,v,w,h,**k):f.op.append(dict(t=t,u=u,v=v,w=w,h=h,**k))
def plane_haus(b,m,s,F,D):
    r=s.r;st=s.front
    if st is None:return
    laden=[p for p in s.poi if p[1] in LADEN_POI];s.laden_=(any(p[1] in SCHAUFENSTER_POI for p in laden) or b['f'] in(1123,2050,1121)) and b['i'] not in EINGANG and not s.fo.get('ohne_laden')
    # Tuer auf der Strassenseite; Bodenhoehe
    iv=max(schnitt(st.P,max(st.gm,st.v0)+1.2),key=lambda x:x[1]-x[0],default=(st.u0,st.u1))
    ax=achsen(iv[0],iv[1]-iv[0],s.sp,s.mg);fr=[j for j,u in enumerate(ax) if not any(a<=u<=c and t>st.gm+1.4 for a,c,t in st.zu+st.eng)] or list(range(len(ax)))
    ti=min(fr,key=lambda j:abs(j-(len(ax)-1)/2+(s.pt-.5)*1.6));s.tu=ax[ti];hand=EINGANG.get(b['i']);s.tu=min(np.linspace(st.u0+1,st.u1-1,200),key=lambda u:np.hypot(*(np.array(st.xz(u,0.))-hand))) if hand else s.tu;g=st.gnd(s.tu,.6);hoch=s.zt-g
    nst=2 if hand else 0 if s.laden_ else (s.stu if hoch>3.2 else min(s.stu,1));s.steps=nst;s.z0=g+.06+nst*.17
    ho=s.zt-s.z0;s.n=max(1,int((ho+.30)/2.70));s.fh=min(max(ho/s.n if ho/s.n<3.05 else 2.78,2.35),3.1)
    if ho<2.0:s.n=1;s.fh=2.5
    bw,bh=s.bw,s.bh;fas=5 if s.fo.get('ecken') else 0;s.fas=fas;ZB=s.zb;fg=2.2;s.balkone=[]
    bas=bit(*[g for g,c in((2,s.fo.get('sprossen') or s.fach),(3,s.rollo),(4,s.laeden),(5,fas)) if c])
    lok=s.laden_ and hoch>2.9
    def win(f,u,v,w,h,ex=0,**k):
        z=1 if w>=.92 else 0;b_=bas|ex|z
        if s.laeden:
            if w>1.6 or w<.6 or not f.P.contains(box(u-w*1.02-.06,v,u+w*1.02+.06,v+h)):b_&=~bit(4)
            else:k['sx']=w*.52
        q=r();sta=0. if not s.rollo else (r(0,.10) if q<.70 else r(.2,.72) if q<.92 else .985);k.setdefault('st',sta);oeffne(f,'fenster',u,v,w,h,b=b_,a1=s.rahmen,a2=s.laden if s.laeden else s.rolloc,**k)
        if ex and v>f.gnd(u)+.9:f.op[-1]['gel']=1        # Fenstertuer im Obergeschoss: Gelaender davor
    s.bas=bas;s.win=win
    for f in F:
        if f.weg or f.breit<1.3:continue
        ivs=schnitt(f.P,max(f.gm,f.v0)+1.2) or [(f.u0,f.u1)];Lu,Ru=max(ivs,key=lambda x:x[1]-x[0]);Wd=Ru-Lu;axf=ax if f is st else achsen(Lu,Wd,s.sp*(1.12 if f.rolle=='seite' else 1.),s.mg)
        top=schnitt_top(f);gieb=max(top)>min(top[0],top[2])+.9
        if f is st:
            tw=1.0
            if lok:
                # Laden: Schaufenster + Eingang
                n=max(1,int((Wd-.5)/3.1));wd=min(3.4,(Wd-.6)/n-.25)
                mk=bool(laden) and r.p(.35);mc=r.c([0,2,9,12,3]);mr=2 if r.p(.6) else 0;s.markise=mk
                if wd>1.2:
                    for q in range(n):
                        u=Lu+Wd*(q+.5)/n;gg=max(f.gnd(u-wd/2),f.gnd(u+wd/2))+.04;hh=min(2.62,s.fh-.30,s.zt-gg-.35);tr=q==n//2
                        if frei(f,u,gg,wd,hh,gnd=None,oben=.1):oeffne(f,'schaufenster',u,gg,wd,hh,b=bit(*[g for g,c in((1,tr),(3,mk)) if c]),a1=mr,a2=mc,st=0)
                    if laden:s.schild=(f,Lu+Wd/2,min(max(f.gnd(Lu),f.gnd(Ru))+.04+min(2.62,s.fh-.3)+(.74 if mk else .42),s.zt-.35),schildtext(laden[0],b['i']),min(Wd-.8,.34*len(schildtext(laden[0],b['i']))+.5))
            if 'tor_vorn' in s.fo:
                e,tb,thh,tn_,ta=s.fo['tor_vorn'];u=Lu+Wd*e;gg=max(f.gnd(u-tb/2),f.gnd(u+tb/2))+.04
                if frei(f,u,gg,tb,thh,gnd=None,mg=1,seit=.1,oben=.1):oeffne(f,tn_,u,gg,tb,thh,b=0,a1=1,a2=ta,st=0)
            if not any(q['t']=='schaufenster' for q in f.op):
                th=min(2.12,s.zt-s.z0-.35);seitl=bool(hand) or s.seitl and Wd>4;tw=1.5 if seitl else (1.15 if s.kl==0 else 1.02)
                if th>1.75:
                    u=min(max(s.tu,Lu+tw/2+.3),Ru-tw/2-.3)
                    if s.kl==0 and s.zt-s.z0>2.9 and not hand:
                        hh=2.55
                        if frei(f,u,s.z0,1.25,hh,gnd=None,mg=1,seit=.12,oben=.1):oeffne(f,'alttuer',u,s.z0,1.25,hh,b=bit(4),a1=s.rahmen,a2=s.tuer,st=0,tuer=1)
                    elif frei(f,u,s.z0,tw,th,gnd=None,mg=1,seit=.12,oben=.1):
                        vd=0
                        if s.zt-s.z0>3 and not hand:vd=s.vord
                        oeffne(f,'haustuer',u,s.z0,tw,th,b=bit(*[g for g,c in((1,seitl),(s.tuerglas,1),(4,fas),(vd,vd)) if c]),a1=s.rahmen if s.rahmen!=4 else 0,a2=s.tuer,st=0,tuer=1)
        # Hanggeschoss: Garage/Fenster im UG auf der Talseite
        for k in range(-1,7):
            v=s.z0+k*s.fh
            if v>f.v1-.8 and v>f.v0:break
            voll=v+ZB+bh+.32<min(top)        # hohe Seite am Pultdach / Turmteil: ganz normales Geschoss mehr
            if (k>=s.n and not (voll and not gieb)) or (gieb and v+ZB+bh+.3>max(min(top[0],top[2]),s.zt-.1)):
                # Giebel-/Dachgeschoss: Fenster mittig im verfuegbaren Streifen
                if not gieb and k>=s.n:continue
                Hh=bh*(1. if k<=s.n else .8);wv=v+ZB*(.95 if k<=s.n else .8);wv=max(wv,f.v0+.30) if f.v0>s.z0+1.5 else wv;Hh=min(Hh,max(f.v1-wv-1.2,.6)) if f.v1-wv>1.9 else Hh;a=[x for x in schnitt(f.P,wv+Hh+.28)];lo=schnitt(f.P,wv)      # oberer Giebelteil ist im LoD2 oft eine eigene Flaeche
                if not a or not lo:continue
                aL,aR=max(a,key=lambda x:x[1]-x[0]);av=aR-aL-.7
                if av<.55:continue
                nn=max(1,min(4,int((av-bw)/(s.sp*.82))+1));ww=min(bw,av);dg=0
                if nn==1 and s.kl in(3,4) and k==s.n and av>2.6 and f.rolle!='strasse':ww=min(s.ww,av-.4)
                if nn==1 and s.kl==4 and k==s.n and s.boden and f.rolle!='seite' and frei(f,(aL+aR)/2,v+.05,ww,2.15,seit=.25):dg=1
                if av<1.0:ww,Hh=min(.7,av),min(Hh,.8)
                for u in ([(aL+aR)/2] if nn==1 else np.linspace((aL+aR)/2-(nn-1)*s.sp*.42,(aL+aR)/2+(nn-1)*s.sp*.42,nn)):
                    if dg:win(f,u,v+.05,ww,2.15,bit(6))
                    elif frei(f,u,wv,ww,Hh,seit=.25):win(f,u,wv,ww,Hh)
                continue
            if k==-1:
                for j,u in enumerate(axf):
                    g_=max(f.gnd(u-.7),f.gnd(u+.7))
                    if s.z0-g_>2.15:
                        if f is st and b['f'] in(1010,1131) and j==0 and Wd>5 and s.fuge<.6 and frei(f,u+.7,g_+.03,2.45,2.05,gnd=None):oeffne(f,'garagentor',u+.7,g_+.03,2.45,2.05,b=bit(1) if s.sek else 0,a1=0,a2=s.tor,st=0)
                        elif frei(f,u,v+ZB,bw,bh-.1):win(f,u,v+ZB,bw,bh-.1)
                    elif s.z0-g_>.62 and r.p(.45) and not (f is st and abs(u-s.tu)<1.6) and frei(f,u,s.z0-.60,.8,.42,gnd=.05):oeffne(f,'fenster',u,s.z0-.60,.8,.42,b=0,a1=s.rahmen,a2=0,st=0)
                continue
            for j,u in enumerate(axf):
                w,h,zb,ex=masse(s,f,k,j,axf,Wd,abs(u-s.tu)<.4 if f is st else False,ti)
                vv=v+zb;h=min(h,f.v1-vv-.25)
                if h<.4:continue
                if frei(f,u,vv,w,h):win(f,u,vv,w,h,ex)
                elif ex and frei(f,u,v+ZB,bw,bh):win(f,u,v+ZB,bw,bh)
                elif w>bw+.1 and frei(f,u,v+ZB,bw,min(h,bh)):win(f,u,v+ZB,bw,min(h,bh))
                elif w>.8 and frei(f,u,v+ZB,.7,min(h,1.1),seit=.2):win(f,u,v+ZB,.7,min(h,1.1))
        balkone_messen(f,s,Lu,Ru)
def masse(s,f,k,j,ax,Wd,tuer,ti):
    """Fenster in Achse j, Geschoss k: Breite, Hoehe, Bruestung, Zusatzgruppen. Uebereinander gleich, unten Wohnen, oben Schlafen und Bad"""
    n=len(ax);bw,bh,zb=s.bw,s.bh,s.zb;K=s.kl;q=s.fuge;breit=min(s.ww,(ax[1]-ax[0] if n>1 else Wd)-.75);klein=(.62,.95,zb+.40,0);oben=bh+zb
    if s.fach or K==0:return bw,bh,zb,0
    if tuer and k>0:return (klein if q<.35 else (.95,bh,zb,0) if K<4 else (.75,1.9,.35,0))          # Treppenhaus oder Bad ueber der Tuer
    if f.rolle=='garten':
        mitte=j==(n-1)//2 or (n>3 and j==n//2)
        if k==0 and mitte and s.z0-f.gnd(ax[j])<.8:return min(max(breit,1.5),2.4),2.15,.03,bit(6)      # Terrassentuer
        if K>=3 and k>0 and mitte:return (min(1.9,breit+.1) if K==4 else 1.1),2.15,.03,bit(6)
        return (max(bw,breit),bh,zb,0) if k==0 and s.breitw else (bw,bh,zb,0)
    if f.rolle=='strasse':
        if k==0 and n>2 and j==(ti+1 if ti+1<n else ti-1) and q<.6:return klein        # Gaeste-WC neben der Tuer
        if s.boden and j==(0 if ti>=n/2 else n-1):return 1.05,2.15,.03,bit(6)
        if s.breitw and j==(n-1 if ti<n/2 else 0):return max(bw,breit),bh,zb,0
        return bw,bh,zb,0
    # Seitenwand: wenige, aber gleichmaessige Fenster
    if n>1 and j==(0 if q<.5 else n-1):return (1.7,.65,oben-.65,0) if K==4 else klein if K<3 or k else (.9,bh,zb,0)
    return bw if n<3 or j%2==0 else .95,bh,zb,0
def balkone_messen(f,s,Lu,Ru):
    """Balkone NUR, wo das Hoehenmodell vor der Wand einen Vorsprung auf Gelaenderhoehe zeigt (1 m Raster): mindestens 2,5 m lang, davor frei"""
    if s.fach or s.kl==0 or f.weg or Ru-Lu<3.:return
    us=np.arange(Lu+.3,Ru-.25,.5);D_=lambda u,o:float(W.dom[int(f.xz(u,o)[1]+2048),int(f.xz(u,o)[0]+1536)])-380;ex=lambda u,o:float(W.exg[int(f.xz(u,o)[1]+2048),int(f.xz(u,o)[0]+1536)])
    M=[(u,D_(u,.95),D_(u,1.35),D_(u,3.),ex(u,1.1),f.gnd(u,1.)) for u in us]
    for k in range(1,s.n+1):
        v=s.z0+k*s.fh;L=[u for u,a,c,d,e,g in M if any(v+.35<x<v+1.5 for x in(a,c)) and max(a,c)<v+2. and d<v-.9 and e<.09 and v-g>1.9 and not any(p<=u<=q and t>v-1.5 for p,q,t in f.zu+f.eng)];run=[]
        for u in L:
            if run and u-run[-1][-1]<=1.05:run[-1].append(u)
            else:run.append([u])
        for q in run:
            a,c=max(q[0]-.35,Lu+.05),min(q[-1]+.35,Ru-.05)
            um=(a+c)/2;Z_=Polygon([f.xz(a,.35),f.xz(c,.35),f.xz(c,1.9),f.xz(a,1.9)])
            if c-a<2.4 or f.v1<v+1.9 or any(W.fp[e].intersection(Z_).area>.15 for e in W.fpt.query(Z_)):continue      # Anbau davor: das Hoehenmodell sieht dessen Dach, keinen Balkon
            vor=[o for o in f.op if a-.2<o['u']<c+.2 and o['v']<v+2.2 and o['v']+o['h']>v+.05]
            if any(o['t']!='fenster' for o in vor) or not f.P.contains(box(um-1.0,v+.05,um+1.0,v+2.35)):continue
            ziel=min(vor,key=lambda o:abs(o['u']-um),default=None);u=um if ziel is None else min(max(ziel['u'],a+.95),c-.95);alt=list(f.op);f.op=[o for o in f.op if o not in vor or abs(o['u']-u)>(o['w']+1.7)/2+.3]
            if frei(f,u,v+.03,1.7,2.12,gnd=None,seit=.1,oben=.05):
                s.win(f,u,v+.03,1.7,2.12,bit(6));f.op[-1].pop('gel',None)
                for o in f.op:
                    if o in vor:o.pop('gel',None)
                s.balkone.append((f,um,v,min(c-a,7.),s.balkart));W.nbalk=getattr(W,'nbalk',0)+1;break
            f.op=alt
def schild_ruecken(s):
    """Ladenschild zwischen Schaufenster und Fensterbank des naechsten Geschosses einpassen (Laeden zaehlen mit)"""
    if not getattr(s,'schild',None):return
    f,u,v,txt,w=s.schild;sf=[q for q in f.op if q['t']=='schaufenster'];hin=[q['v'] for q in f.op if q['t'] not in('schaufenster','haustuer','alttuer') and q['v']>v-1.3 and abs(q['u']-u)<(w+q['w'])/2+q.get('sx',0)+.05]
    if not sf or not hin or min(hin)-.06>v+.27:return
    lo=max(q['v']+q['h'] for q in sf)+.06;hi=min(hin)-.08
    if hi-lo<.78:
        for q in sf:q['b']&=~bit(3)        # kein Platz fuer Markise und Schild: Markise weg
    else:lo+=.36
    h=min(.54,hi-lo)
    if h<.24:s.schild=None;return
    s.schild=(f,u,hi-h/2,txt,min(w,w*h/.54+.6),h)
def bestes_tor(F,s,br=2.3):
    """Fassade fuer Tore: strassenseitig/befestigte Flaeche davor, frei anfahrbar"""
    B=None
    for f in F:
        if f.weg or f.breit<br or f.v0>f.gm+1:continue
        c=f.xz((f.u0+f.u1)/2,3.2);i,j=int(c[0]+1536),int(c[1]+2048);ex=W.exg[max(0,j-1):j+2,max(0,i-1):i+2];gr=float(np.mean(ex)) if ex.size else .1
        P=box(-1.2,0,1.2,1);bl=any(W.fp[q].intersects(LineString([f.xz((f.u0+f.u1)/2,.6),f.xz((f.u0+f.u1)/2,5)])) for q in W.fpt.query(LineString([f.xz((f.u0+f.u1)/2,.6),f.xz((f.u0+f.u1)/2,5)])) if q!=s.i)
        sc=f.face*1.1-f.str/35-max(0,gr-.02)*9-(1.6 if bl else 0)+f.off*.8+(.15 if f.breit<8 else .35)
        if B is None or sc>B[0]:B=(sc,f)
    return B[1] if B else None
def plane_garage(b,m,s,F,D):
    r=s.r;f=bestes_tor(F,s,2.0);s.z0=b['o'][1];s.n=1;s.fh=2.6;s.zt=min((min(schnitt_top(q)) for q in F),default=s.z0+2.5)
    if f is None:return
    iv=max(schnitt(f.P,max(f.gm,f.v0)+1.),key=lambda x:x[1]-x[0],default=(f.u0,f.u1));Wd=iv[1]-iv[0];n=max(1,int((Wd-.1)/2.95));sek=bit(1) if s.sek else 0
    if Wd<2.4:
        u=sum(iv)/2;g=f.gnd(u)+.05;h=min(2.0,min(schnitt_top(f))-g-.2)
        if h>1.6 and frei(f,u,g,.95,h,gnd=None,seit=.08,oben=.08):oeffne(f,'nebentuer',u,g,.95,h,b=bit(1) if r.p(.4) else 0,a1=0,a2=s.tor,st=0)
        return
    doppel=5.0<Wd<6.9 and s.fuge<(.55 if s.kl>2 else .3);n=1 if doppel else n
    for q in range(n):
        u=iv[0]+Wd*(q+.5)/n;w=min(4.8,Wd-.7) if doppel else min(2.5,Wd/n-.36);g=max(f.gnd(u-w/2),f.gnd(u+w/2))+.03;h=min(2.15,max(_vschnitt(f.P,u) or [f.v1])-g-.28)
        if h>1.5 and frei(f,u,g,w,h,gnd=None,seit=.08,oben=.1,mg=1):oeffne(f,'garagentor',u,g,w,h,b=sek,a1=0,a2=s.tor,st=0)
    for q in F:
        if q is not f and not q.weg and q.breit>4 and r.p(.30):
            u=(q.u0+q.u1)/2+r(-1,1);v=q.gnd(u)+1.35
            if frei(q,u,v,.8,.55):oeffne(q,'fenster',u,v,.8,.55,b=0,a1=0,a2=0,st=0)
def plane_scheune(b,m,s,F,D):
    r=s.r;f=bestes_tor(F,s,2.8);s.z0=b['o'][1] if f is None else f.gm+.05;s.zt=np.median([min(schnitt_top(q)) for q in F]) if F else s.z0+3;s.n=max(1,int((s.zt-s.z0+.3)/2.75));s.fh=2.75
    klein=s.k in('schuppen','huette')
    if f is not None:
        iv=max(schnitt(f.P,max(f.gm,f.v0)+1.),key=lambda x:x[1]-x[0],default=(f.u0,f.u1));Wd=iv[1]-iv[0];top=max(_vschnitt(f.P,sum(iv)/2) or [f.v1])
        if klein or Wd<3.6:
            u=sum(iv)/2+r(-.3,.3)*(Wd>2.4);g=f.gnd(u)+.06;h=min(1.98,top-g-.2)
            if h>1.5 and frei(f,u,g,.95,h,gnd=None,seit=.06,oben=.05,mg=1):oeffne(f,'nebentuer',u,g,.95,h,b=bit(1) if r.p(.75) else 0,a1=1,a2=s.tor,st=0)
        else:
            n=1 if Wd<11 else 2
            for q in range(n):
                u=iv[0]+Wd*(q+.5)/n+r(-.8,.8);w=min(r(3.0,3.8),Wd-.9);g=max(f.gnd(u-w/2),f.gnd(u+w/2))+.04;h=min(r(3.0,3.6),min(schnitt_top(f))-g-.35 if Wd<7 else top-g-.5)
                if h>2 and frei(f,u,g,w,h,gnd=None,seit=.2,oben=.2,mg=1):oeffne(f,'scheunentor',u,g,w,h,b=0,a1=1,a2=s.fo.get('tor',r.c([7,8,5,7])),st=0)
                elif h>1.9 and frei(f,u,g,2.4,2.2,gnd=None,seit=.1,mg=1):oeffne(f,'scheunentor',u,g,2.4,2.2,b=0,a1=1,a2=s.fo.get('tor',r.c([7,8,5,7])),st=0)
    for q in F:
        if q.weg or q.breit<2.2:continue
        n=max(1,int(q.breit/4.2))
        for e in range(n):
            for k in range(0,4):
                if r.p(.5 if not klein else .55):
                    u=q.u0+q.W*(e+.5)/n+r(-.3,.3);v=q.gnd(u)+1.35+k*2.6;w,h=(.75,.6) if r.p(.6) else (.9,.95)
                    if k and not frei(q,u,v,w,h,seit=.5,oben=.5):continue
                    if frei(q,u,v,w,h):oeffne(q,'fenster',u,v,w,h,b=(1 if w>.8 else 0),a1=r.c([1,0,0]),a2=0,st=0)
                if klein:break
def plane_halle(b,m,s,F,D):
    r=s.r;st=s.front
    if st is None:return
    s.z0=st.gm+.08;s.n=max(1,int((s.zt-s.z0-.4)/3.3));s.fh=3.3;zweck=s.k=='zweck';tf=None if zweck else bestes_tor(F,s,4.5)
    toroben=[f for f in F if not f.weg and f.breit>7 and f.v0<f.gm+1]
    for f in F:
        if f.weg or f.breit<2.4 or f.v0>f.gm+2.5:continue
        ivs=schnitt(f.P,max(f.gm,f.v0)+1.2) or [(f.u0,f.u1)];Lu,Ru=max(ivs,key=lambda x:x[1]-x[0]);Wd=Ru-Lu;hf=min(schnitt_top(f))-f.gm
        nt=0
        if not zweck and (f is tf or (f in toroben and r.p(.30))) and hf>3.2:
            tw=r.c([3.2,3.6,4.0]);th=min(r.c([3.4,4.0,4.4]),hf-.7);nt=min(r.i(1,4),int(Wd/(tw+1.6))) if f is tf else 1
            st_=r(.15,.35)
            for q in range(nt):
                u=Lu+Wd*st_+q*(tw+1.5) if nt>1 else Lu+Wd*r(.3,.7);g=max(f.gnd(u-tw/2),f.gnd(u+tw/2))+.03
                if frei(f,u,g,tw,th,gnd=None,seit=.25,oben=.3,mg=1):oeffne(f,'industrietor',u,g,tw,th,b=bit(2) if r.p(.75) else 0,a1=2,a2=s.torh,st=0)
        if f is st:
            shop=[p for p in s.poi if p[1] in('supermarket','chemist','trade','sports','fuel','fast_food','garden_centre','gambling','car')]
            if shop or b['f']==2050 or s.markt:
                n=max(1,int(min(Wd*.6,16)/3.3));u0=Lu+Wd/2-(n-1)*1.68
                for q in range(n):
                    u=u0+q*3.36;g=f.gnd(u)+.04
                    if frei(f,u,g,3.2,min(2.9,hf-.7),gnd=None,seit=.05,oben=.3,mg=1):oeffne(f,'schaufenster',u,g,3.2,min(2.9,hf-.7),b=bit(1) if q==n//2 else 0,a1=2,a2=9,st=0)
                if shop:
                    tx=schildtext(shop[0],b['i']);oben=min(schnitt_top(f))-f.gm;hs=min(1.3,oben-3.7) if s.markt else .54          # Maerkte: grosses Schild ueber dem Eingang, von der Strasse lesbar
                    s.schild=(f,Lu+Wd/2,f.gm+min(2.9,hf-.7)+(.85 if hs<.7 else .35+hs/2),tx,min(Wd-1,max(hs,.54)*(.62*len(tx)+1.2)),max(hs,.54))
            u=Lu+Wd*r(.42,.58);g=f.gnd(u)+.06
            if not shop and frei(f,u,g,1.9,2.3,gnd=None,seit=.2,mg=1):oeffne(f,'haustuer',u,g,1.9,2.3,b=bit(1,2,5),a1=2,a2=r.c([4,11,7]),st=0,tuer=1)
        if s.markt:continue
        band=zweck or f is st or r.p(.35);ww=r.c([1.6,1.8,2.2]);sp=ww+(.12 if s.bandf else r(.8,1.2))
        for k in range(0,s.n):
            v=s.z0+k*s.fh+(.95 if zweck or k else 1.1);hh=1.45 if zweck else 1.2
            if not zweck and k==0 and f is not st and not r.p(.5):v=f.gm+max(2.6,hf-2.1);hh=.9
            if not band and k>0:continue
            n=int((Wd-1.2)/sp)
            if n<1:continue
            for q in range(n):
                u=Lu+Wd/2+(q-(n-1)/2)*sp
                if frei(f,u,v,ww,hh,seit=.01 if s.bandf else .2,oben=.4) :oeffne(f,'fenster',u,v,ww,hh,b=bit(1)|(bit(3) if zweck and r.p(.25) else 0),a1=2 if s.gew else s.rahmen,a2=11,st=0 if r.p(.8) else r(.2,.9))
        if f is not st and r.p(.5) and not zweck:
            u=Lu+Wd*r(.1,.9);g=f.gnd(u)+.05
            if frei(f,u,g,1.0,2.1,gnd=None,seit=.2,mg=1):oeffne(f,'nebentuer',u,g,1.0,2.1,b=0,a1=2,a2=r.c([7,4,11]),st=0)
def plane_kirche(b,m,s,F,D):
    r=s.r;s.z0=s.front.gm+.3 if s.front else b['o'][1];s.n=1;s.fh=4
    for f in F:
        if f.weg or f.breit<2.6:continue
        top=min(schnitt_top(f));h=top-f.gm
        if h<3.5:continue
        n=max(1,int(f.breit/3.4));w=1.15
        if f is s.front and f.breit>3.5:
            u=(f.u0+f.u1)/2;g=f.gnd(u)+.1
            if frei(f,u,g,1.7,2.7,gnd=None,mg=1):oeffne(f,'alttuer',u,g,1.7,2.7,b=bit(4),a1=1,a2=8,st=0,tuer=1)
        for q in range(n):
            u=f.u0+f.W*(q+.5)/n;hh=min(h-2.2,4.2)
            if hh>1.4 and frei(f,u,f.gm+1.5,w,hh):oeffne(f,'bogenfenster',u,f.gm+1.5,w,hh,b=0,a1=1,a2=0,st=0)
# ------------------------------------------------------------------ Fassaden-Netze
def baender(b,m,s,f,ez):
    """waagrechte Materialbaender je Fassade: (v0,v1,Schicht,Farbe)"""
    r=s.r;k=s.k;lo,hi=f.v0-1,f.v1+1;g=f.gm
    if k in('haus','kirche') or (k=='zweck' and not s.gew and s.wmat in(KRATZ,GLATT)):
        pt=s.z0-.04 if s.z0-min(f.g0,f.g1)<1.4 else max(f.g0,f.g1)+.35;pt=max(pt,min(f.g0,f.g1)+.15);L=[(lo,pt,GLATT,s.sockel)] if s.sockelart==0 else [(lo,pt,s.sockelart,s.sockel2)]
        if s.fach:e=s.z0+s.fh-.02;L+=[(pt,e,s.egmat,s.egcol),(e,hi,GLATT,s.putz)]
        elif s.og:e=s.z0+s.fh-.02;L+=[(pt,e,s.wmat,s.putz),(e,hi,*s.og)]
        elif 'giebel' in s.fo and f.v1>ez+1.4:e=s.z0+s.fh-.02;L+=[(pt,e,s.wmat,s.putz),(e,hi,KRATZ,hx(s.fo['giebel']))]
        elif s.gieb and f.v1>ez+1.4:L+=[(pt,ez+.05,s.wmat,s.putz),(ez+.05,hi,s.gieb[0],s.gieb[1])]
        else:L+=[(pt,hi,s.wmat,s.putz)]
        return L
    if k=='scheune':
        e=min(max(g+s.basis,f.v0),f.v1);L=[(lo,e,s.egmat,s.egcol)];return L+[(e,hi,GLATT,s.putz)] if s.fach else L+[(e,hi,s.wmat,s.wcol)]
    if k in('halle','zweck') and s.markt:return [(lo,g+.25,BETON,(150,148,142)),(g+.25,g+s.markt[2],GLATT,hx(s.markt[0])),(g+s.markt[2],hi,TRAPEZ,hx(s.markt[1]))]
    if k in('halle','zweck','silo','technik'):return [(lo,g+.38,BETON,(150,148,142)),(g+.38,hi,s.wmat,s.wcol)]
    if k=='garage':return [(lo,g+.22,GLATT,s.sockel),(g+.22,hi,s.wmat,s.putz)]
    return [(lo,g+.18,BETON,(140,138,132)),(g+.18,hi,s.wmat,s.wcol)]
def netz_poly(buf,f,P,lay,col,cus,o=0.,ez=99.,uvk=1.):
    for q in polys(P):
        t=tri2(q)
        if t is None:continue
        v,I=t;g=f.g0+(f.g1-f.g0)*(v[:,0]-f.u0)/max(f.W,.01);buf.add(f.pp(v,o),f.n,v*uvk,np.c_[v[:,1]-g,np.minimum(ez-v[:,1],20)],(*col,lay),cus,I)
BANK_T=1.3
def bankfahnen(buf,f,P,lay,col,s,ez,lo):
    """Wandstueck unter jeder Fensterbank einzeln vernetzen: dort laeuft das Regenwasser ab (bld_wand.gdshader). CUSTOM0 = (quer 0..1, Hausseed, Tiefe 0..1 auf BANK_T, 128 + Alterung). Gibt die restliche Wand zurueck"""
    for q in sorted(f.op,key=lambda e:-e['v']):
        if q['t'] not in('fenster','bogenfenster','schaufenster') or q['v']<f.gnd(q['u'])+.35:continue
        a,c=q['u']-q['w']/2-.10,q['u']+q['w']/2+.10;y1=q['v'];y0=max(y1-BANK_T,lo+.03)
        if y1-y0<.12:continue
        z=P.intersection(box(a,y0,c,y1));z=[e for e in polys(z) if e.area>.02]
        if not z:continue
        P=P.difference(unary_union(z))
        for e in z:
            t=tri2(e)
            if t is None:continue
            v,I=t;g=f.g0+(f.g1-f.g0)*(v[:,0]-f.u0)/max(f.W,.01);cu=np.zeros((len(v),4),np.uint8);cu[:,0]=np.clip((v[:,0]-a)/(c-a)*255+.5,0,255);cu[:,1]=s.seed;cu[:,2]=np.clip((y1-v[:,1])/BANK_T*255+.5,0,255);cu[:,3]=128
            buf.add(f.pp(v,0.),f.n,v,np.c_[v[:,1]-g,np.minimum(ez-v[:,1],20)],(*col,lay),cu,I);W.nbank=getattr(W,'nbank',0)+1
    return P
def alterung(s,bi):
    """0..127: wie stark Regen, Russ und Moos dem Haus anzusehen sind. Eigener Zufall, damit die Reihenfolge von s.r gleich bleibt"""
    r=np.random.default_rng(770000+bi).random(2);k=s.kl if s.k in('haus','kirche','zweck') else 2
    a,c=[(.40,1.),(.32,.95),(.24,.85),(.12,.55),(.0,.10)][min(k,4)]
    if s.k in('garage','schuppen','huette','scheune'):a,c=.35,1.
    v=a+(c-a)*r[0]
    if r[1]<.17:v*=.25          # frisch gestrichen
    return int(127*min(v*(.7 if s.fach else 1.),1.))
def leiste(buf,f,u0,u1,v0,v1,o0,o1,lay,col,cus,oben=True,unten=True,seiten=True):
    """vorspringende Leiste (Gesims, Sockelprofil)"""
    a,b_,c,d=f.p(u0,v0,o1),f.p(u1,v0,o1),f.p(u1,v1,o1),f.p(u0,v1,o1);e,g,h,i=f.p(u0,v0,o0),f.p(u1,v0,o0),f.p(u1,v1,o0),f.p(u0,v1,o0);L=u1-u0;hh=v1-v0;t=o1-o0;C=(*col,lay)
    buf.quad([a,b_,c,d],f.n,[(u0,v0),(u1,v0),(u1,v1),(u0,v1)],C,cus)
    if oben:buf.quad([d,c,h,i],UP,[(0,0),(L,0),(L,t),(0,t)],C,cus)
    if unten:buf.quad([e,g,b_,a],-UP,[(0,0),(L,0),(L,t),(0,t)],C,(max(60,cus[0]-110),*cus[1:]))
    if seiten:buf.quad([e,a,d,i],-f.T,[(0,0),(t,0),(t,hh),(0,hh)],C,cus);buf.quad([b_,g,h,c],f.T,[(0,0),(t,0),(t,hh),(0,hh)],C,cus)
def balken(buf,f,P,o,col,seed,ax=(1.,0.),clip=None,r=None,fernbuf=None):
    if clip is not None:P=P.intersection(clip)
    j=r(.82,1.16) if r else 1.;C=(*[int(min(255,x*j)) for x in col],BALKEN);ax=np.array(ax)/math.hypot(*ax);ay=np.array([-ax[1],ax[0]]);w=int((math.atan2(ax[1],ax[0])%math.pi)/math.pi*254);cus=(255,seed,w,0);off=np.array([r(0,5),r(0,5)]) if r else 0
    for q in polys(P):
        if q.area<.004:continue
        q=q.simplify(.004);t=tri2(q)
        if t is None:continue
        v,I=t;buf.add(f.pp(v,o),f.n,np.c_[v@ax,v@ay]+off,(5,9),C,cus,I)
        if fernbuf is not None and q.area>.10:fernbuf.add(f.pp(v,.03),f.n,np.c_[v@ax,v@ay],(5,9),(*C[:3],FARBE),cus,I)
        e=np.asarray(shapely.geometry.polygon.orient(q).exterior.coords)
        for a,c in zip(e,e[1:]):
            l=math.hypot(*(c-a))
            if l<.02:continue
            n=f.T*(c[1]-a[1])/l-UP*(c[0]-a[0])/l;buf.quad([f.p(*a,0),f.p(*c,0),f.p(*c,o),f.p(*a,o)],n,[(0,0),(l,0),(l,o),(0,o)],C,(205,seed,0,0))
def fachwerk(buf,fern,f,s,ez):
    r=s.r;P=f.Pn;vE=s.z0+s.fh if s.k=='haus' else f.gm+s.basis;clip=P.buffer(-.012);hol=unary_union([box(q['u']-q['w']/2-.005,q['v']-.005,q['u']+q['w']/2+.005,q['v']+q['h']+.005) for q in f.op]) if f.op else Polygon();clip=clip.difference(hol);O_,D_=.026,.021;c=s.balken;sd=s.seed;muster=s.fmuster
    if f.v1-vE<1.1:return
    k=0
    while True:
        v0=vE+k*s.fh
        if v0>f.v1-.55:break
        v1=v0+s.fh;iv=schnitt(P,v0+.12)
        if not iv:break
        for a,b_ in iv:
            if b_-a<.5:continue
            top=min(v1-.30,f.v1);B=lambda P_,ax=(1,0),o=O_:balken(buf,f,P_,o,c,sd,ax,clip,r,fern)
            B(box(a,v0-.03,b_,v0+.19));
            if k:B(box(a,v0-.29,b_,v0-.13))
            # Balkenkoepfe
            n=max(2,int((b_-a)/.82));xs=np.linspace(a+.16,b_-.16,n)
            for x in xs:
                w_=.075;balken(buf,f,box(x-w_,v0-.135,x+w_,v0-.025),.05,c,sd,(1,0),clip,r)
            wi=sorted([q for q in f.op if q['v']+.3>v0 and q['v']<v1-.3 and a<q['u']<b_],key=lambda q:q['u']);ps=[a+.10,b_-.10];fest=[]
            for q in wi:ps+=[q['u']-q['w']/2-.085,q['u']+q['w']/2+.085];fest.append((q['u']-q['w']/2-.085,q['u']+q['w']/2+.085,q))
            ps=sorted(ps);z=[ps[0]]
            for x in ps[1:]:
                if x-z[-1]>.24:z.append(x)
                elif not any(abs(z[-1]-e)<.01 for q in fest for e in q[:2]):z[-1]=x if x<b_-.12 else z[-1]
            ps=z;ne=[]
            for x,y in zip(ps,ps[1:]):
                if any(abs(x-q[0])<.12 and abs(y-q[1])<.12 for q in fest):continue
                n=int((y-x)/1.25)
                ne+=[x+(y-x)*(e+1)/(n+1) for e in range(n)] if n else []
            ps=sorted(ps+ne);sb=wi[0]['v'] if wi else v0+.95;hd=min(wi[0]['v']+wi[0]['h'] if wi else v0+2.1,v1-.45)
            for x in ps:w_=.105 if x in(ps[0],ps[-1]) else .072;B(box(x-w_,v0+.19,x+w_,top),(0,1))
            for j,(x,y) in enumerate(zip(ps,ps[1:])):
                q=[e for e in fest if abs(x-e[0])<.13 and abs(y-e[1])<.13];xa,ya=x+.07,y-.07
                if ya-xa<.12:continue
                if q:
                    e=q[0][2];B(box(xa,e['v']-.15,ya,e['v']-.01));B(box(xa,e['v']+e['h']+.01,ya,e['v']+e['h']+.14))
                    y0,y1=v0+.19,e['v']-.15
                    if y1-y0>.35 and muster!=0:
                        for q0,q1 in(((xa,y0),(ya,y1)),((ya,y0),(xa,y1))):
                            d=np.array(q1)-q0;l=math.hypot(*d);nn=np.array([-d[1],d[0]])/l*.052;B(Polygon([np.array(q0)-nn,np.array(q1)-nn,np.array(q1)+nn,np.array(q0)+nn]).intersection(box(xa,y0,ya,y1)),tuple(d),D_)
                            if muster==2:break
                    continue
                rand_=j==0 or j==len(ps)-2;y0,y1=v0+.19,top
                if ya-xa>.42 and (rand_ or r.p(.22)) and y1-y0>1.2:
                    li=j<(len(ps)-1)/2;q0,q1=((xa,y1),(ya,y0)) if not li else ((ya,y1),(xa,y0))
                    if muster==1:q1=(q1[0],y0);q0=(q0[0],y0+(y1-y0)*.72)
                    d=np.array(q1,float)-q0;l=math.hypot(*d);nn=np.array([-d[1],d[0]])/l*.07;B(Polygon([np.array(q0)-nn,np.array(q1)-nn,np.array(q1)+nn,np.array(q0)+nn]).buffer(.0).intersection(box(xa,y0,ya,y1)),tuple(d),D_)
                    if muster==1:B(box(xa,hd-.06,ya,hd+.06),(1,0),D_-.004)
                    else:B(box(xa,(y0+y1)/2-.06,ya,(y0+y1)/2+.06),(1,0),D_-.004)
                else:
                    for h_ in((sb-.08,hd+.07) if ya-xa>.3 else ()):
                        if h_<y1-.2:B(box(xa,h_-.065,ya,h_+.065))
        k+=1
    # Sparren am Giebelrand
    if f.v1>ez+1:
        R_=P.intersection(box(f.u0-1,ez+.1,f.u1+1,f.v1+1));fr=R_.difference(P.buffer(-.15,join_style=2))
        e=np.asarray(P.exterior.coords)
        for a,c_ in zip(e,e[1:]):
            d=c_-a
            if abs(d[0])>.5 and abs(d[1])>.4:
                l=math.hypot(*d);nn=np.array([-d[1],d[0]])/l*.17;balken(buf,f,Polygon([a,c_,c_+nn,a+nn]).buffer(0),O_+.004,s.balken,sd,tuple(d),P.buffer(-.004).difference(hol),r,fern)
def kasten(ty,q):return 128 if ty==0 and q['b']&4 and sum(hx(AKZENT[q['a2']]))<330 else 0      # dunkler Rollladenkasten, fuer die Fernstufe
def fassadennetz(b,m,s,F,nah,fern,lage,ez):
    # Wandloch 4 mm kleiner als das Fenster: die Wand deckt die Kante der Laibung, sonst blitzen dort einzelne schwarze Punkte durch
    for f in F:
        f.Pn=f.P.intersection(affinity.translate(f.P,0,-.075));f.Pn=max(polys(f.Pn),key=lambda q:q.area,default=f.P)
        f.stoss=[]
        for g in F:   # Wandteil darueber in (fast) gleicher Ebene: dort nicht kuerzen, Versatz mit Gesims schliessen
            if g is f or g.n@f.n<.998 or abs(g.d-f.d)>.35 or g.v1<f.v0 or g.v0>f.v1+.15:continue
            q=f.P.intersection(affinity.translate(g.P,0,-.16)).difference(affinity.translate(f.P,0,-.08))
            if q.area<.03:continue
            u=unary_union([f.Pn,q.buffer(.004,join_style=2)]);f.Pn=max(polys(u),key=lambda q:q.area)
            for z in polys(q):
                x0,y0,x1,y1=z.bounds
                if x1-x0>.6 and y1-y0<.2 and abs(g.d-f.d)>.025:f.stoss.append((x0,x1,y1,g.d-f.d))
        if f.v0<min(f.g0,f.g1)+.7:   # Schuerze unter Gelaende: kein Spalt, wo Hof oder Strasse tiefer liegt als die LoD2-Grundflaeche
            q=unary_union([f.Pn,*[box(a,f.v0-.7,c,f.v0+.02) for a,c in schnitt(f.Pn,f.v0+.01)]]);f.Pn=q if q.geom_type=='Polygon' else f.Pn
        if f.weg:continue
        L=baender(b,m,s,f,ez);hol=unary_union([box(q['u']-q['w']/2+.004,q['v']+.003,q['u']+q['w']/2-.004,q['v']+q['h']-.004) for q in f.op]) if f.op else None;et=min(schnitt_top(f));ob=et if f.v1<et+.6 else 99
        for v0,v1,lay,col in L:
            q=f.Pn.intersection(box(f.u0-1,v0,f.u1+1,v1)) if v0>f.v0 or v1<f.v1 else f.Pn;cus=(255,s.seed,0,0)
            if q.is_empty:continue
            netz_poly(fern,f,q,lay,col,cus,ez=ob);wq=q.difference(hol) if hol is not None else q;wq=bankfahnen(nah,f,wq,lay,col,s,ob,v0) if lay in(KRATZ,GLATT,QUADER,BRUCH,BETON) else wq;netz_poly(nah,f,wq,lay,col,cus,ez=ob)
        # Sockelabschluss
        if s.k in('haus','kirche') and len(L)>1:
            pt=L[0][1]
            for a,c in schnitt(f.P,pt+.01):
                tu=sorted([(q['u']-q['w']/2-.15,q['u']+q['w']/2+.15) for q in f.op if q['v']<pt+.05 and q['v']+q['h']>pt]);x=a
                for t0,t1 in tu+[(c,c)]:
                    if t0-x>.15:leiste(nah,f,x,t0,pt-.03,pt+.012,0,.018,FARBE,tuple(int(q*.8) for q in s.sockel),(235,s.seed,0,0))
                    x=max(x,t1)
            if s.gesims and s.n>1:
                v=s.z0+s.fh-.12
                for a,c in schnitt(f.P,v):
                    if c-a>1.5 and not any(q['v']<v+.1 and q['v']+q['h']>v-.05 for q in f.op):leiste(nah,f,a,c,v-.05,v+.07,0,.045,GLATT,s.gescol,(255,s.seed,0,0))
        for x0,x1,y1,dd in f.stoss:
            if not any(q['v']<y1+.1 and q['v']+q['h']>y1-.1 and x0<q['u']+q['w']/2 and x1>q['u']-q['w']/2 for q in f.op):leiste(nah,f,x0,x1,y1-.09,y1+.05,min(0,dd)-.02,max(0,dd)+.035,GLATT,getattr(s,'gescol',s.putz),(255,s.seed,0,0));W.nst+=1
        if s.fach:fachwerk(nah,fern,f,s,ez)
        # Eckprofile / Attikablenden bei Blechfassaden
        if s.k in('halle',) and s.wmat in(TRAPEZ,PANEEL):
            for u in(f.u0,f.u1):
                t=_vschnitt(f.P,min(max(u,f.u0+.03),f.u1-.03))
                if t and max(t)-min(t)>2:leiste(nah,f,u-.0 if u==f.u0 else u-.12,u+.12 if u==f.u0 else u,max(min(t),f.gm+.3),max(t),0,.035,FARBE,s.eckcol,(255,s.seed,0,0),seiten=True)
        for q in f.op:
            ex=(q['b']&bit(4) and q['t']=='fenster');sd=int(s.r()*252)/255;lage.fac(q['t'],f,q['u'],q['v'],q['w'],q['h'],bits=q['b'],st=q['st'],seed=sd,col=s.egcol if s.fach and q['v']<s.z0+s.fh-.5 and s.k=='haus' and s.egmat in(KRATZ,GLATT) else (s.putz if s.k in('haus','garage','kirche','zweck') or s.fach else s.wcol),a1=q['a1'],a2=q['a2'])
            u0,u1,v0,v1=q['u']-q['w']/2,q['u']+q['w']/2,q['v'],q['v']+q['h'];ty={'fenster':0,'schaufenster':1,'bogenfenster':0,'haustuer':2,'alttuer':2,'garagentor':3,'industrietor':3,'scheunentor':4,'nebentuer':2}[q['t']];C=hx(RAHMEN_P[q['a1']] if ty<2 else AKZENT[q['a2']])
            fern.add([f.p(u0,v0,.03),f.p(u1,v0,.03),f.p(u1,v1,.03),f.p(u0,v1,.03)],f.n,[(0,0),(1,0),(1,1),(0,1)],(q['w'],q['h']),(*C,FENSTER_FERN),(int(round(sd*255)),s.seed,ty*16+(q['b']&15)+kasten(ty,q),int((q['st'] if s.k!='x' else 0)*255)),[[0,1,2],[0,2,3]])
            if ex:
                for e in(-1,1):
                    c0,c1=(u0-q['w']*.5,u0-.02) if e<0 else (u1+.02,u1+q['w']*.5);fern.add([f.p(c0,v0,.04),f.p(c1,v0,.04),f.p(c1,v1,.04),f.p(c0,v1,.04)],f.n,[(0,0)]*4,(5,9),(*hx(AKZENT[q['a2']]),FARBE),(255,s.seed,0,0),[[0,1,2],[0,2,3]])
            if q.get('tuer') and s.steps:
                n=s.steps;w=q['w']/2+.32;g=f.gnd(q['u'],.9)
                for e in range(n):
                    y1=s.z0-.015-.17*e;d1=.42+.30*e;c=f.p(q['u'],(y1+g-.25)/2,d1/2);nah.box(c,f.T,UP,f.n,w+.0*e,(y1-g+.25)/2,d1/2,(*s.stein,BETON),(235,s.seed,0,0),skip='YZ')
            if q.get('tuer'):s.tuerpos=(f.p(q['u'],s.z0,1.2),f.n)
    gr=2 if s.rahmen==2 or s.kl==4 else 0
    for f,u,v,w,t in getattr(s,'balkone',[]):
        lage.fac('balkon',f,u,v,w,1,bits=bit(t),seed=s.r(),col=(176,172,165),a1=gr if t<3 else 2,a2=[1,8,5][int(s.gau*2.99)] if t==3 else 7);C_=(*(hx(AKZENT[1]) if t==3 else (150,152,152)),FARBE);fern.box(f.p(u,v-.085,.775),f.T,UP,f.n,w/2,.085,.775,(150,148,142,FARBE),(220,s.seed,0,0),skip='Z')
        fern.box(f.p(u,v+(.45 if t>1 else 1.),1.52),f.T,UP,f.n,w/2,.45 if t>1 else .03,.03,C_,(235,s.seed,0,0),skip='xXY' if t>1 else 'xX')
    for f in F:
        for q in f.op:
            if q.get('gel') and not f.weg:lage.add('balkon',f.p(q['u'],q['v']-.02),f.T,UP,f.n*.085,q['w']+.10,1,bits=bit(1),seed=.5,col=(176,172,165),a1=gr,a2=7);fern.box(f.p(q['u'],q['v']+.98,.12),f.T,UP,f.n,q['w']/2+.05,.025,.02,((60,64,66) if gr else (150,152,152))+(FARBE,),(235,s.seed,0,0),skip='xXZ')
    if s.fo.get('ecken'):          # Eckquader aus Sandstein, abwechselnd lang und kurz
        for f in F:
            if f.weg or f.breit<3 or f.v1-f.gm<4:continue
            for sg,u in((1,f.u0),(-1,f.u1)):
                y=max(f.gm,f.v0)+.1;e=0
                while y<min(min(schnitt_top(f)),s.zt)-.45:
                    l=(.46,.28)[e%2];a,c=sorted((u,u+sg*l))
                    if not any(q['u']-q['w']/2-q.get('sx',0)<c and q['u']+q['w']/2+q.get('sx',0)>a and q['v']<y+.36 and q['v']+q['h']>y for q in f.op):leiste(nah,f,a,c,y+.006,y+.354,0,.022,GLATT,hx(s.fo['ecken']),(255,s.seed,0,0))
                    y+=.36;e+=1
    if getattr(s,'schild',None):
        f,u,v,txt,w=s.schild[:5];sh=s.schild[5] if len(s.schild)>5 else .54
        if v+.3<f.v1:lage.fac('schild',f,u,v-sh/2,w,sh,bits=1 if txt=='Lidl' else 0,st=(W.txt.index(txt)%64)/64+.003 if txt in W.txt else 0,seed=s.r(),col=hx(SCHILD_F.get(txt) or s.r.c(['2F4A63','7C2F22','3E5A45','ECECEA','3A3D40','C9A14A'])),a1=0,a2=0)
# ------------------------------------------------------------------ Daecher
def kanten(b,D,s):
    """Dachraender einordnen; je Flaeche Liste (a,b,art,partner)"""
    fp=W.fp[b['i']];nb=[W.fp[q] for q in W.fpt.query(fp.buffer(1.2)) if q!=b['i']]
    for fi,f in enumerate(D):
        E=[]
        for rg in f['rings']:
            P=f['V'][rg];n=len(P)
            for j in range(n):
                a,c=P[j],P[(j+1)%n];d=c-a;l=math.hypot(d[0],d[2])
                if l<.04:continue
                o=np.array([-d[2],0,d[0]])/l;m=(a+c)/2;art_=None;pt=None
                for t in(.5,.2,.8):
                    q=a+d*t
                    for gi,g in enumerate(D):
                        if gi==fi:continue
                        x,z=q[0]+o[0]*.07,q[2]+o[2]*.07
                        if g['pl'].contains(Point(x,z)):
                            y=g['y'](x,z)
                            if abs(y-f['y'](x,z))<.30:
                                s1=q[1]-f['y'](q[0]-o[0]*.5,q[2]-o[2]*.5);s2=f['y'](q[0],q[2])-g['y'](q[0]+o[0]*.5,q[2]+o[2]*.5)
                                art_='grat' if s1+s2>.06 else 'kehle' if s1+s2<-.06 else 'eben';pt=gi
                                if art_=='grat' and abs(d[1])/l<.06:art_='first'
                            elif y>f['y'](x,z):art_='wand'
                            break
                    if art_:break
                if art_ is None:
                    x,z=m[0]+o[0]*.12,m[2]+o[2]*.12;p=Point(x,z)
                    if any(g.contains(p) for g in nb):art_='nachbar'
                    elif f['tan']<.05:art_='flachrand'
                    else:
                        k=float(o@f['s'])
                        art_='traufe' if k<-.80 else 'pult' if k>.80 else 'ortgang'
                E.append([a,c,art_,pt,o])
        # gleiche Richtung zusammenfassen
        G=[]
        for e in E:
            if G and G[-1][2]==e[2] and np.linalg.norm(G[-1][1]-e[0])<.05:
                d0,d1=G[-1][1]-G[-1][0],e[1]-e[0]
                if d0@d1/(np.linalg.norm(d0)*np.linalg.norm(d1))>.9995:G[-1][1]=e[1];continue
            G.append(list(e))
        f['E']=G
def registrierung(D,im,o0):
    """kleiner Lageversatz Luftbild <-> Dach (Pixel) ueber Kantenstaerke"""
    g=cv2.GaussianBlur(im.mean(2),(0,0),1.);gx,gy=cv2.Sobel(g,cv2.CV_32F,1,0),cv2.Sobel(g,cv2.CV_32F,0,1);M=np.minimum(np.hypot(gx,gy),90);P=[]
    for f in D:
        for a,c,t,_,o in f['E']:
            if t in('traufe','ortgang','pult','flachrand'):
                l=np.linalg.norm(c-a);n=max(2,int(l*2));q=a+(c-a)*np.linspace(.05,.95,n)[:,None]-o*(.35 if f['ty']==2 else 0);P.append(q[:,[0,2]])
    if not P:return 0,0
    P=(np.vstack(P)-o0)*4;best=(-1,0,0);h,w=M.shape
    for dy in range(-6,7):
        for dx in range(-6,7):
            x=np.clip((P[:,0]+dx).astype(int),0,w-1);y=np.clip((P[:,1]+dy).astype(int),0,h-1);sc=M[y,x].mean()*(1-.012*(dx*dx+dy*dy)**.5)
            if sc>best[0]:best=(sc,dx,dy)
    return best[1],best[2]
def dachbild(b,m,D,s):
    """gedrehter Atlas-Ausschnitt mit entzerrten, ent-beleuchteten Dachfarben. Liefert Bild (RGB u8) und Abbildung Welt->Pixel"""
    P=unary_union([f['pl'] for f in D]);rc=np.asarray(P.minimum_rotated_rectangle.exterior.coords)[:4] if P.area>.5 else None
    if rc is None or len(rc)<4:return None
    e0,e1=rc[1]-rc[0],rc[2]-rc[1]
    if np.hypot(*e0)<np.hypot(*e1):e0,e1=e1,e0;rc=np.roll(rc,-1,0)
    lx,lz=np.hypot(*e0),np.hypot(*e1);ux,uz=e0/lx,e1/lz;o=min(rc,key=lambda q:q@ux+q@uz)
    mg=.5;w=max(4,int(math.ceil((lx+2*mg)*4)));h=max(4,int(math.ceil((lz+2*mg)*4)));org=o-ux*mg-uz*mg
    x0,z0,x1,z1=P.bounds;im,o0=luft(x0-3.5,z0-3.5,int((x1-x0+7)*4),int((z1-z0+7)*4));dx,dy=registrierung(D,im,np.array(o0));s.im,s.o0,s.dv=im,np.array(o0),(dx,dy)
    # Ausgabe-Pixel -> Quellpixel
    A=np.array([[ux[0],uz[0],(org[0]-o0[0])*4+dx+.0],[ux[1],uz[1],(org[1]-o0[1])*4+dy+.0]],np.float32);src=cv2.warpAffine(im,A,(w,h),flags=cv2.INTER_CUBIC|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE)
    out=np.zeros((h,w,3),np.float32);val=np.zeros((h,w),np.uint8)
    px=lambda V:np.c_[(V-org)@ux,(V-org)@uz]*4
    for f in sorted(D,key=lambda f:f['V'][:,1].mean()):
        mk=np.zeros((h,w),np.uint8)
        for t in f['T']:cv2.fillPoly(mk,[np.round(px(f['V'][t][:,[0,2]])*16).astype(np.int32)],1,shift=4)
        in_=cv2.erode(cv2.copyMakeBorder(mk,1,1,1,1,cv2.BORDER_CONSTANT),np.ones((5,5),np.uint8) if f['ar']>14 else np.ones((3,3),np.uint8))[1:-1,1:-1]
        if in_.sum()<6:in_=mk
        if in_.sum()==0:continue
        al=albedo(src,f['n']);md=np.median(al[in_>0],0);f['alb']=md;l=al.mean(2,keepdims=True)/md.mean()
        lo,hi=(.62,1.5) if f['ty']==2 else (.45,2.3);k=np.clip(l,lo,hi);al=al*k/np.maximum(l,1e-3)
        # Farbtonausreisser (Schatten, Baeume) Richtung Median ziehen
        if f['ty']==2:k2=np.clip(k,.72,1.36)**.8;al=.28*al*k2/k+.72*md*k2      # Farbton fast ganz vom Median: Nachbardaecher, Fenster und Baeume gaben orange Flecken
        else:
            # Flachdach: Autos, Baumkronen und Bildrauschen nicht als Farbkleckse uebernehmen
            q=.35 if f['ar']<60 else .55;gr=lambda a:a.mean(-1,keepdims=True);k=np.clip(k,.6,1.6)**.55;al=(q*al/np.maximum(al.mean(2,keepdims=True),1e-3)*md.mean()+(1-q)*md)*k;al=gr(al)+(al-gr(al))*(.45 if f['ar']<60 else .65);f['alb']=gr(md)+(md-gr(md))*.5
            if f['ar']<60:al=cv2.GaussianBlur(al.astype(np.float32),(0,0),1.2)
        out[mk>0]=al[mk>0];val[mk>0]=0;val[in_>0]=1
    if val.sum()==0:return None
    from scipy import ndimage as nd
    ix=nd.distance_transform_edt(val==0,return_distances=False,return_indices=True);out=out[ix[0],ix[1]];s.px=px;s.val=val;gl=cv2.GaussianBlur(out,(0,0),1.3)
    def lokal(p,al):
        x,y=px(np.array([[p[0],p[2]]]))[0];c=gl[min(max(int(y),0),h-1),min(max(int(x),0),w-1)];return tuple(int(v) for v in np.clip(srgb(.75*c+.25*al)*255,8,240))
    s.lokal=lokal
    return out,px
def groesstes_rechteck(M):
    """groesstes Rechteck aus Einsen: (Flaeche,x0,y0,x1,y1)"""
    h,w=len(M),len(M[0]);H_=[0]*(w+1);best=(0,0,0,0,0)
    for y in range(h):
        z=M[y];
        for x in range(w):H_[x]=H_[x]+1 if z[x] else 0
        st=[]
        for x in range(w+1):
            a=x
            while st and st[-1][1]>=H_[x]:
                a,hh=st.pop();q=hh*(x-a)
                if q>best[0]:best=(q,a,y-hh+1,x,y+1)
            st.append((a,H_[x]))
    return best
def solar_vom_blatt(b,D,s,lage):
    """Solarfelder aus daten/dach_solar.json (am Luftbild abgelesen, Anteile im Umrissrechteck) auf die passende Dachflaeche legen, nichts wird geraten"""
    s.gefunden=[];P=np.asarray(W.M[b['i']]['p'],float)
    if b['i'] not in W.solar or len(P)<3:return
    e=np.asarray(Polygon(P).minimum_rotated_rectangle.exterior.coords);d=np.diff(e,axis=0);l=np.hypot(*d.T);k=0 if l[0]>=l[1] else 1;u=d[k]/l[k];u=u*np.sign(u[0] if abs(u[0])>=abs(u[1]) else u[1]);v=np.array([-u[1],u[0]]);a,c=P@u,P@v;dv=np.array(s.dv)/4.
    for k,(x0,x1,y0,y1) in enumerate(W.solar[b['i']]):
        R0=Polygon([u*(a.min()+i*np.ptp(a))+v*(c.min()+j*np.ptp(c))-dv for i,j in((x0,y0),(x1,y0),(x1,y1),(x0,y1))]);ganz=R0.area
        for f in sorted((f for f in D if f['tan']<2.2),key=lambda f:-f['V'][:,1].max()):
            X=R0.intersection(f['pl']);R0=R0.difference(f['pl'])
            if X.area<max(2.5,.2*ganz):continue
            flach=f['tan']<.03;T,S=(u,-v) if flach else (f['t'][[0,2]],f['s'][[0,2]]);t,bb=(np.array([u[0],0,u[1]]),np.array([-v[0],0,-v[1]])) if flach else (f['t'],f['b']);c_=1/math.sqrt(1+f['tan']**2)
            e=np.vstack([np.asarray(g.exterior.coords) for g in getattr(X,'geoms',[X]) if g.geom_type=='Polygon']);xt,xs=e@T,e@S;w,h=np.ptp(xt),np.ptp(xs)/c_;q=T*(xt.min()+w/2)+S*(xs.min()+h*c_/2);K=[]
            for qr,pw,ph in((0,1.02,1.70),(1,1.70,1.02)):      # ganze Module hochkant oder quer, notfalls etwas kleiner oder verschoben
                nx,ny=max(1,round(w/pw)),max(1,round(h/ph));K+=[(abs(i*pw*j*ph-X.area/c_)+abs(i*pw-w)*h+abs(j*ph-h)*w+.3*(abs(dx)+abs(dy)),qr,i*pw,j*ph,dx,dy) for i in range(nx,nx//3,-max(1,nx//9)) for j in range(ny,ny//3,-max(1,ny//9)) for dx in(0,-.3,.3,-.6,.6,-1.,1.) for dy in(0,-.3,.3,-.6,.6,-1.,1.)]
            pl=f['pl'].buffer(-.02)
            N=[];eck=lambda o,W_,H_:Polygon([o-T*W_/2,o+T*W_/2,o+T*W_/2+S*H_*c_,o-T*W_/2+S*H_*c_])
            for _,qr,W_,H_,dx,dy in sorted(K):
                o=q+T*dx+S*(dy-H_/2)*c_;R=eck(o,W_,H_)
                if pl.contains(R) and not any(g.intersection(R).area>.05 for g in s.gefunden):N=[(o,W_,H_,qr,R)];break
            if not N or N[0][4].area<.65*X.area:      # verwinkelte Dachflaeche: in bis zu drei groesste Rechtecke zerlegen
                Y=X.intersection(pl);N=[]
                for g in s.gefunden:Y=Y.difference(g)
                n0,m0=int(w/.2)+1,int(h/.2)+1;A,C=np.meshgrid((np.arange(n0)+.5)*.2,(np.arange(m0)+.5)*.2);G=xt.min()*T+xs.min()*S+A[...,None]*T+C[...,None]*c_*S;M=shapely.contains_xy(Y,G[...,0],G[...,1]).astype(np.uint8)
                for _ in range(3):
                    ar_,xa,ya,xb,yb=groesstes_rechteck(M.tolist())
                    if ar_*.04<3.2:break
                    M[ya:yb,xa:xb]=0;w1,h1=(xb-xa)*.2+.15,(yb-ya)*.2+.15;qr,W_,H_=max(((r_,int(w1/pw)*pw,int(h1/ph)*ph) for r_,pw,ph in((0,1.02,1.70),(1,1.70,1.02))),key=lambda k:k[1]*k[2])
                    if W_*H_>3.:o=T*(xt.min()+(xa+xb)*.1)+S*(xs.min()+((ya+yb)*.1-H_/2)*c_);N.append((o,W_,H_,qr,eck(o,W_,H_)))
            for o,W_,H_,qr,R in N:
                x,y=((o+S*H_*c_/2+dv-s.o0)*4).astype(int);m=s.im[max(0,y-4):y+5,max(0,x-4):x+5].reshape(-1,3).mean(0);n=max(1,round(W_/16.));z=round(W_/(1.70 if qr else 1.02));i=0
                for j in range(n):      # lange Felder in Stuecke bis 16 m teilen
                    g=(z*(j+1)//n-z*j//n)*(1.70 if qr else 1.02);p=o+T*(i+g/2-W_/2);i+=g;lage.add('solar',np.array([p[0],f['y'](*p),p[1]])+f['n']*(.14 if flach else 0),t,bb,f['n'],g,H_,bits=bit(1) if qr else 0,seed=((b['i']*37+k*53+j*11)%97)/97.,col=(34,44,70) if m[2]-m[0]>12 else (30,34,44))
                s.gefunden.append(R);f.setdefault('uebermalen',[]).append([np.array([p[0],0,p[1]]) for p in R.exterior.coords[:4]])
def dachfenster_suchen(D,s):
    """Dachfenster auf Schraegdaechern im Luftbild finden und im Atlas uebermalen"""
    im=s.im
    for f in D:
        if f['ty']!=2 or f['ar']<16 or f['tan']>2.2 or 'alb' not in f:continue
        T,S=f['t'][[0,2]],f['s'][[0,2]];V=f['V'][:,[0,2]];u=V@T;v=V@S;c_=1/math.sqrt(1+f['tan']**2);u0,v0=u.min(),v.min();st=.2;w=int((u.max()-u0)/st)+1;h=int((v.max()-v0)/c_/st)+1
        if w<8 or h<8 or w*h>90000:continue
        A=np.array([[T[0]*st*4,S[0]*st*c_*4,(u0*T[0]+v0*S[0]-s.o0[0])*4+s.dv[0]],[T[1]*st*4,S[1]*st*c_*4,(u0*T[1]+v0*S[1]-s.o0[1])*4+s.dv[1]]],np.float32)
        r_=cv2.warpAffine(im,A,(w,h),flags=cv2.INTER_LINEAR|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE);mk=np.zeros((h,w),np.uint8)
        for t in f['T']:cv2.fillPoly(mk,[np.round(np.c_[(u[t]-u0)/st,(v[t]-v0)/c_/st]*16).astype(np.int32)],1,shift=4)
        mk=cv2.erode(mk,np.ones((5,5),np.uint8))
        if mk.sum()<60:continue
        L=cv2.GaussianBlur(r_,(0,0),.9).mean(2);mL=np.median(L[mk>0]);sl=1.4826*np.median(np.abs(L[mk>0]-mL))+3
        def welt(x,y):q=T*(u0+x*st)+S*(v0+y*st*c_);return np.array([q[0],f['y'](*q),q[1]])
        belegt=np.zeros((h,w),np.uint8)
        for P in f.get('uebermalen',[]):cv2.fillPoly(belegt,[np.round([((p[[0,2]]@T-u0)/st,(p[[0,2]]@S-v0)/c_/st) for p in P]).astype(np.int32)],1)
        belegt=cv2.dilate(belegt,np.ones((9,9),np.uint8))
        if s.k in('haus','zweck') and f['tan']>.3:
            # Dachfenster: kleine, klar abgesetzte helle oder dunkle Rechtecke
            g2=cv2.GaussianBlur(r_,(0,0),.7).mean(2);loc=cv2.medianBlur(np.clip(g2,0,255).astype(np.uint8),15).astype(np.float32);df=g2-loc;K=0
            for M in(((df>max(26,3.2*sl))&(mk>0)&(belegt==0)).astype(np.uint8),((df<-max(24,2.8*sl))&(mk>0)&(belegt==0)).astype(np.uint8)):
                n,lab,sta,cen=cv2.connectedComponentsWithStats(M,connectivity=4)
                for i in sorted(range(1,n),key=lambda i:-sta[i][4]):
                    x,y,ww,hh,a=sta[i];Wm,Hm=ww*st,hh*st
                    if not(.45<a*st*st<2.6 and .55<Wm<1.7 and .6<Hm<2.1 and a/(ww*hh)>.6) or K>=6:continue
                    w_=.94 if Wm<1.15 else 1.14;h_=1.18 if Hm<1.35 else 1.40;o=welt(x+ww/2,y+hh/2-h_/2/st);C_=welt(x+ww/2,y+hh/2)[[0,2]];Q=Polygon([welt(x+ww/2+i_*w_/2/st,y+hh/2+j_*h_/2/st)[[0,2]] for i_,j_ in((-1,-1),(1,-1),(1,1),(-1,1))]).buffer(.3)
                    if not f['pl'].contains(Q) or any(Q.intersects(g_) for g_ in s.gefunden):continue
                    s.gefunden.append(Q);f.setdefault('df',[]).append((o,w_,h_,Q));f.setdefault('uebermalen',[]).append([np.array([p[0],0,p[1]]) for p in Q.exterior.coords[:4]]);K+=1
def solar_fest(b,D,s,lage):
    """Solardaecher ueber Stellplaetzen und auf Flachdaechern: Felder stehen im Korrekturblatt (Anteile laengs, quer), nichts wird geraten"""
    q=W.korr.get(b['i'],{}).get('solar')
    if not q:return
    for f in sorted((f for f in D if f['ty']==1),key=lambda f:-f['ar'])[:1]:
        e=np.asarray(f['pl'].minimum_rotated_rectangle.exterior.coords);L=np.hypot(*(e[1]-e[0])),np.hypot(*(e[2]-e[1]));i=int(L[1]>L[0]);u=(e[i+1]-e[i])/L[i];u=u*(np.sign(u[1]) if abs(u[1])>abs(u[0]) else np.sign(u[0]));v=np.array([-u[1],u[0]]);c=(e[0]+e[2])/2;l,w=L[i],L[1-i];a0,a1,b0,b1=q if isinstance(q,list) else (.35/l,1-.35/l,.35/w,1-.35/w)
        y=lambda p:np.array([p[0],f['y'](*p),p[1]]);t=y(c+u)-y(c);t/=np.linalg.norm(t);n=f['n'];bb=np.cross(n,t);bb=bb if bb[[0,2]]@v>0 else -bb;t=np.cross(bb,n);k=max(1,round((a1-a0)*l/16.));ln=(a1-a0)*l/k;sg=np.sign(t[[0,2]]@u)
        for j in range(k):
            p=c+u*((a0-.5)*l+ln*(j+.5))+v*((b0-.5)*w);W_=max(1,math.floor((ln-.15)/1.02))*1.02;H_=max(1,math.floor((b1-b0)*w/1.7))*1.7
            lage.add('solar',y(p)+n*.14,t,bb,n,W_,H_,bits=0,seed=s.r(),col=(30,34,44));s.gefunden.append(Polygon([p+u*W_/2,p-u*W_/2,p-u*W_/2+v*H_,p+u*W_/2+v*H_]))
def dom_aufbauten(b,D,s):
    """Gauben und Kamine aus dem amtlichen Oberflaechenmodell (1 m)"""
    s.kamine=[];s.gauben=[]
    if s.k not in('haus','zweck','scheune') :return
    for f in D:
        if f['ty']!=2 or f['ar']<14 or f['tan']<.25:continue
        x0,z0,x1,z1=f['pl'].bounds;i0,j0,i1,j1=int(x0)+1536-1,int(z0)+2048-1,int(x1)+1536+2,int(z1)+2048+2
        if i0<0 or j0<0 or i1>3071 or j1>4095:continue
        dm=np.asarray(W.dom[j0:j1,i0:i1],float)-380;ex=np.asarray(W.exg[j0:j1,i0:i1]);X,Z=np.meshgrid(np.arange(i0,i1)-1535.5,np.arange(j0,j1)-2047.5);inn=shapely.contains_xy(f['pl'].buffer(-.45),X,Z)
        if inn.sum()<8:continue
        res=np.where(inn,dm-f['y'](X,Z),0)
        if b['i'] in W.korr and abs(np.median(res[inn]))>.6:continue          # Hoehenmodell aelter als das Haus
        res=res-np.median(res[inn])*(abs(np.median(res[inn]))<.5);M=((res>.48)&(res<3.6)&(ex<.075)).astype(np.uint8);n,lab,sta,cen=cv2.connectedComponentsWithStats(M,connectivity=8);T,S=f['t'][[0,2]],f['s'][[0,2]];V=f['V'][:,[0,2]];sv=V@S;su=V@T
        for i in range(1,n):
            q=lab==i;a=int(q.sum());mx=float(res[q].max());U=X[q]*T[0]+Z[q]*T[1];Sv=X[q]*S[0]+Z[q]*S[1]
            wu,ws=np.ptp(U)+1,np.ptp(Sv)+1
            if a<=3 and mx>.55 and wu<2.3:s.kamine.append((float((U*res[q]).sum()/res[q].sum()),float((Sv*res[q]).sum()/res[q].sum()),float(dm[q].max()),f))
            elif a>=4 and 1.6<wu and wu<np.ptp(su)*.86 and ws>1.4 and a/(wu*ws)>.42 and s.k!='scheune':
                wu=min(wu+.1,np.ptp(su)-1.2);um=(U.min()+U.max())/2;sf=max(Sv.min()-.4,sv.min()+.75);top=float(np.percentile(dm[q],75));s.gauben.append((um,wu,sf,top,f,float(np.median(res[q]))))
def gaube(b,s,um,w,sf,top,f,nah,dachbuf,fern,lage,uv2):
    """Gaube auf Dachflaeche f: um = Mitte laengs, w = Breite, sf = Vorderkante (Grundriss dachaufwaerts), top = Hoehe"""
    T,S,tn=f['t'],f['s'],f['tan'];Pt=lambda u,v,y:T*u+S*v+UP*y;yr=lambda v:f['y'](*(T*0+S*v+T*um)[[0,2]]);V=f['V'];smax=(V@S).max();y0=yr(sf);H_=min(max(top-y0-.05,1.05),2.0);r=s.r
    lauf=smax-sf-.25
    if lauf<1.0:return False
    sattel=w<2.7 and r.p(.45 if s.kl>1 else .65);td=0. if sattel else min(tn*.42,.42);H_=min(H_,(tn-td)*lauf-.05 if not sattel else tn*lauf-.05)
    if H_<.85:return False
    n=-S;F=Fac((n[0],n[2]),float((Pt(um,sf,0))@n),box(0,0,1,1));q0=Pt(um-w/2,sf,0)@F.T;q1=Pt(um+w/2,sf,0)@F.T;a,c=min(q0,q1),max(q0,q1);yb=y0-.05;yt=y0+H_;gr=w/2*math.tan(math.radians(40)) if sattel else 0
    P=Polygon([(a,yb),(c,yb),(c,yt),((a+c)/2,yt+gr),(a,yt)]) if sattel else box(a,yb,c,yt);F=Fac((n[0],n[2]),F.d,P);F.g0=F.g1=F.gm=yb-5;F.zu=[];F.eng=[];nw=max(1,int((w-.3)/1.25));ww=min(1.1,(w-.3)/nw-.2);hh=min(H_-.42,1.2)
    if ww>.45 and hh>.45:
        for q in range(nw):
            u=a+w*(q+.5)/nw;oeffne(F,'fenster',u,yt-.20-hh,ww,hh,b=(1 if ww>.92 else 0)|(s.bas&bit(2,3) if hasattr(s,'bas') else 0),a1=s.rahmen,a2=s.rolloc,st=0 if r.p(.75) else r(.2,.9))
    hol=unary_union([box(q['u']-q['w']/2,q['v'],q['u']+q['w']/2,q['v']+q['h']) for q in F.op]) if F.op else None;lay,col=s.gaubmat;cus=(255,s.seed,0,0)
    netz_poly(nah,F,P.difference(hol) if hol is not None else P,lay,col,cus);netz_poly(fern,F,P,lay,col,cus)
    for q in F.op:
        sd=r();lage.fac('fenster',F,q['u'],q['v'],q['w'],q['h'],bits=q['b'],st=q['st'],seed=sd,col=col,a1=q['a1'],a2=q['a2']);u0,u1,v0,v1=q['u']-q['w']/2,q['u']+q['w']/2,q['v'],q['v']+q['h']
        fern.add([F.p(u0,v0,.03),F.p(u1,v0,.03),F.p(u1,v1,.03),F.p(u0,v1,.03)],F.n,[(0,0),(1,0),(1,1),(0,1)],(q['w'],q['h']),(*hx(RAHMEN_P[q['a1']]),FENSTER_FERN),(int(sd*255),s.seed,(q['b']&15)+kasten(0,q),int(q['st']*255)),[[0,1,2],[0,2,3]])
    # Wangen
    De=H_/(tn-td);C=(*col,lay)
    for sg in(-1,1):
        u=um+sg*w/2;A,B,C_=Pt(u,sf,y0-.05),Pt(u,sf+De,y0+tn*De),Pt(u,sf,yt);N=T*sg;q=[A,B,C_]
        if np.cross(q[1]-q[0],q[2]-q[0])@N<0:q=[A,C_,B]
        for bf in(nah,fern):bf.add(q,N,[(0,0),(De,0),(0,H_)],(5,9),C,cus,[[0,1,2]])
    # Dachflaechen
    ov,sd=.22,.18;col2=(*s.dachcol(f),f['lay'])
    def flaeche(Q,N):
        Q=[np.asarray(x) for x in Q]
        if np.cross(Q[1]-Q[0],Q[2]-Q[0])@N<0:Q=Q[::-1]
        t=np.array([N[2],0,-N[0]]);t/=np.linalg.norm(t)+1e-9;bb=np.cross(N,t);uv=np.array([(p@t,p@bb) for p in Q]);uv-=uv.min(0);I=[[0,i,i+1] for i in range(1,len(Q)-1)];U2=uv2(np.array(Q)*0+Pt(um,min(sf+.8,smax),0))
        for bf in(dachbuf,fern):bf.add(Q,N,uv,U2,col2,(255,s.seed,1,0),I)
        # Unterseite + Stirn
        L=[p-UP*.10 for p in Q][::-1];nah.add(L,-N,uv,(5,9),(*s.holz,FARBE),(150,s.seed,0,0),I);k=len(Q)
        for i in range(k):
            p0,p1=Q[i],Q[(i+1)%k];d=p1-p0;l=np.linalg.norm(d)
            if l>.05:e=np.cross(d,N);e/=np.linalg.norm(e);nah.quad([p0-UP*.10,p1-UP*.10,p1,p0],e,[(0,0),(l,0),(l,.1),(0,.1)],(*s.holz,FARBE),(240,s.seed,0,0))
    if sattel:
        tg=math.tan(math.radians(40));yk=yt+gr+.06
        for sg in(-1,1):
            ue=um+sg*(w/2+sd);ye=yt-sd*tg+.06;Dk=(yk-y0)/tn+.05;Dr=(ye-y0)/tn+.05;N=T*sg*tg+UP;N/=np.linalg.norm(N);flaeche([Pt(um,sf-ov,yk),Pt(ue,sf-ov,ye),Pt(ue,sf+Dr,ye),Pt(um,sf+Dk,yk)],N)
        ff=Pt(um,sf-ov,yk);L_=Dk+ov;k=max(1,round(L_/1.2))
        for i in range(k):lage.add('first',ff+S*(i+.5)*L_/k-UP*.004,S*(L_/k/1.2),np.cross(UP,S),UP*1.28,col=s.dachcol(f),seed=r())
    else:
        De2=De+.1;N=UP-S*td;N/=np.linalg.norm(N);flaeche([Pt(um-w/2-sd,sf-ov,yt+.05-ov*td),Pt(um+w/2+sd,sf-ov,yt+.05-ov*td),Pt(um+w/2+sd,sf+De2,yt+.05+De2*td),Pt(um-w/2-sd,sf+De2,yt+.05+De2*td)],N)
    return Polygon([(p[0],p[2]) for p in(Pt(um-w/2-.1,sf-.1,0),Pt(um+w/2+.1,sf-.1,0),Pt(um+w/2+.1,sf+De,0),Pt(um-w/2-.1,sf+De,0))])
def fern_teile(lage,fern,s):
    """Solarmodule, Dachfenster, Kamine, Lichtkuppeln und Klimageraete vereinfacht in die Fernstufe - sonst verschwinden sie beim Wechsel"""
    ls=lambda c,k,o=0.:tuple(int(x) for x in np.clip(srgb(((np.array(c)/255+.055)/1.055)**2.4*k+o)*255,0,255))
    for name in('solar','dachfenster','kamin','lichtkuppel','klima'):
        for e in lage.D.get(TI[name],[]):
            e=np.asarray(e,float);X,Y_,Z,o=e[[0,4,8]],e[[1,5,9]],e[[2,6,10]],e[[3,7,11]];w,h=e[16],e[17];col=e[12:15]*255;sd=int(round((e[19]%1)*255));flip=np.cross(X,Y_)@Z<0
            if name in('solar','dachfenster'):
                q=[o+X*(a*w/2)+Y_*(c*h)+Z*.10 for a,c in((-1,0),(1,0),(1,1),(-1,1))];I=[[0,1,2],[0,2,3]];I=[x[::-1] for x in I] if flip else I
                fern.add(q,Z,[(0,0),(1,0),(1,1),(0,1)],(w,h),(*(ls(col,.62,.012) if name=='solar' else hx(RAHMEN_P[2])),FENSTER_FERN),(sd,s.seed,80 if name=='solar' else 0,0),I)
            else:
                a_,b_,c_,z0={'kamin':(w/2,.25,h,0),'lichtkuppel':(w*.47,h*.47,.44,0),'klima':(w/2,h/2,1.25,0)}[name]
                if name=='kamin':fern.box(o+Y_*(h/2),X,Y_,Z,a_,h/2,b_,(*(int(x) for x in col),FARBE),(235,s.seed,0,0),skip='y');fern.box(o+Y_*(h-.03),X,Y_,Z,a_+.05,.03,.30,(150,148,140,FARBE),(235,s.seed,0,0))
                else:
                    ct=o+Y_*(h/2)+Z*(c_/2);fern.box(ct,X,Y_,Z,a_,b_,c_/2,(*((146,152,152) if name=='lichtkuppel' else (int(x) for x in col)),FARBE),(235,s.seed,0,0),skip='Z')
def rohr(buf,pts,r,n,col,cus=(255,128,0,0)):
    """Rohr entlang Punkten"""
    P=np.asarray(pts,float);R_=[]
    for i in range(len(P)):
        d=(P[min(i+1,len(P)-1)]-P[max(i-1,0)]);d/=np.linalg.norm(d)+1e-9;h=np.array([1.,0,0]) if abs(d[0])<.9 else np.array([0,0,1.]);e=np.cross(d,h);e/=np.linalg.norm(e);g=np.cross(d,e);a=np.linspace(0,2*math.pi,n+1);R_.append((P[i]+r*(np.cos(a)[:,None]*e+np.sin(a)[:,None]*g),np.cos(a)[:,None]*e+np.sin(a)[:,None]*g))
    for i in range(len(P)-1):
        V=np.vstack([R_[i][0],R_[i+1][0]]);N=np.vstack([R_[i][1],R_[i+1][1]]);l=np.linalg.norm(P[i+1]-P[i]);a=np.linspace(0,2*math.pi*r,n+1);I=[]
        for k in range(n):I+=[[k,k+1,n+2+k],[k,n+2+k,n+1+k]]
        buf.add(V,N,np.r_[np.c_[a,a*0],np.c_[a,a*0+l]],(9,9),col,cus,I)
def rinne(buf,a,c,o,col,seed):
    """halbrunde Dachrinne von a nach c, o = nach aussen"""
    d=c-a;l=np.linalg.norm(d);d/=l;r=.066;k=7;w=np.linspace(math.pi,2*math.pi,k);ct=o*(.075)+UP*(-.045);A=[];N=[]
    for t in w:n=o*math.cos(t)+UP*math.sin(t);A.append(ct+n*r);N.append(n)
    A=np.array(A);N=np.array(N);u=np.linspace(0,math.pi*r,k)
    for sg in(1,-1):
        rr=1. if sg>0 else .955;V=np.vstack([a+ct*(1-rr)*0+A*1.-N*r*(1-rr),c+A-N*r*(1-rr)]);I=[]
        for i in range(k-1):q=[[i,k+i,k+i+1],[i,k+i+1,i+1]];I+=q if sg>0 else [x[::-1] for x in q]
        # Drehsinn sichern
        p=V[I[0]];nn=np.cross(p[1]-p[0],p[2]-p[0])
        if nn@(N[0]*sg)<0:I=[x[::-1] for x in I]
        buf.add(V,np.vstack([N,N])*sg,np.r_[np.c_[u*0,u],np.c_[u*0+l,u]],(9,9),(*col,FARBE),(255 if sg>0 else 150,seed,0,200),I)
    # Wulst vorn, Endkappen
    q=ct+o*(r+.004);buf.box((a+c)/2+q,d,UP,np.cross(d,UP),l/2,.008,.008,(*col,FARBE),(255,seed,0,200))
    for p,sg in((a,-1),(c,1)):
        V=[p+x for x in A];I=[[0,i,i+1] for i in range(1,k-1)];nn=np.cross(V[1]-V[0],V[2]-V[0])
        if nn@(d*sg)<0:I=[x[::-1] for x in I]
        buf.add(V,d*sg,[(0,0)]*k,(9,9),(*col,FARBE),(220,seed,0,200),I)
def dachnetz(b,m,s,F,D,nah,dach,fern,lage,uv2,koll):
    r=s.r;rohre=[];lok=(lambda p,f:s.lokal(p,f['alb'])) if hasattr(s,'lokal') else (lambda p,f:s.dachcol(f))
    for fi,f in enumerate(D):
        T,n=f['T'],f['n'];V=f['V'];t,bb=f['t'],f['b'];uv=np.c_[V@t,V@bb];eav=[e for e in f['E'] if e[2]=='traufe'];vb=uv[:,1].min();uv[:,1]-=vb;u00=(min(eav,key=lambda e:-np.linalg.norm(e[1]-e[0]))[0]@t if eav else uv[:,0].min());uv[:,0]-=u00;ziegel=f['lay'] in(PFANNE,BIBER,FALZ);sk=1.
        if ziegel and eav:
            tw={PFANNE:.30,BIBER:.18,FALZ:.30}[f['lay']];l=max(np.linalg.norm(e[1]-e[0]) for e in eav);sk=round(l/(tw*4))*(tw*4)/l if l>tw*8 else 1.
            if f['lay']==BIBER:st=tw*7;sk=round(l/st)*st/l if l>st*2 else 1.
            uv[:,0]*=sk
        U2=uv2(V);C=(*s.dachcol(f),f['lay']);cus=(255,s.seed,1 if f['bild'] else 0,0);dach.add(V,n,uv,U2,C,cus,T);fern.add(V,n,uv,U2,C,cus,T);koll.append(V[T])
        dick=.17 if f['ty']==2 else .0
        if f['ty']==2:
            fb=s.holz if s.k!='halle' else s.eckcol;nah.add(V-UP*dick/max(n[1],.5),-n,uv,(5,9),(*fb,FARBE if s.k=='halle' else BRETT_W),(150,s.seed,0,0),T[:,::-1])
        elif s.k=='dach':        # Untersicht flacher Vordaecher und Carports (sonst sieht man von unten den Himmel)
            holz=m['a']<45;nah.add(V-UP*.20,-n,uv,(5,9),(*(hx('7A5F44') if holz else hx('C4C6C3')),BRETT_W if holz else TRAPEZ),(165,s.seed,0,0),T[:,::-1])
        for a,c,art_,pt,o in f['E']:
            d=c-a;l=np.linalg.norm(d);
            if l<.05:continue
            dn=d/l;rand_=art_ in('traufe','ortgang','pult')
            if rand_ and f['ty']==2:
                hh=dick/max(n[1],.5);q=o*(-.045 if art_=='traufe' and ziegel else -.004);col=(*(s.holz if s.k!='halle' else s.eckcol),FARBE);nah.quad([a-UP*hh+q,c-UP*hh+q,c+q-UP*.012,a+q-UP*.012],o,[(0,0),(l,0),(l,hh),(0,hh)],col,(235,s.seed,0,0))
                fern.quad([a-UP*hh,c-UP*hh,c,a],o,[(0,0)]*4,col,(235,s.seed,0,0),(5,9))
            if art_=='traufe':
                if ziegel and l>.5:
                    nm={PFANNE:'traufe_pfanne',BIBER:'traufe_biber',FALZ:'traufe_falz'}[f['lay']];lw={PFANNE:1.2,BIBER:1.26,FALZ:1.2}[f['lay']]
                    if a@t>c@t:a,c=c,a;d=-d;dn=-dn
                    k=max(1,round(l/lw))
                    for i in range(k):q=a+d*(i+.5)/k;lage.add(nm,q+n*.004,dn*(l/k/lw),bb,n,((q@t-u00)*sk)%(5*(1.08 if f['lay']==BIBER else 1.2)),q@bb-vb,a1=f['lay'],seed=r(),col=lok(q-o*.5,f))
                if l>1.2 and s.k not in('dach',) and (s.k!='schuppen' or r.p(.5)):
                    rinne(nah,a,c,o,s.rinne,s.seed)
                    if s.k!='schuppen' or l>3:
                        ends=[(a,dn),(c,-dn)] if l>13 else ([(a,dn)] if r.p(.5) else [(c,-dn)])
                        for p,dd in ends:rohre.append((p+dd*.62,o,f))
            elif art_=='ortgang':
                if ziegel and l>.8:
                    lo,hi=(a,c) if a[1]<c[1] else (c,a);e=hi-lo;L=np.linalg.norm(e);e/=L;k=max(1,round(L/1.02))
                    for i in range(k):lage.add('ortgang',lo+e*L*(i+.5)/k,o,e*(L/k/1.02),n,1,1,seed=r(),col=lok(lo+e*L*(i+.5)/k-o*.5,f))
                elif s.k=='halle':nah.box((a+c)/2+n*.03,dn,n,np.cross(dn,n),l/2,.02,.10,(*s.eckcol,FARBE),(255,s.seed,0,0))
            elif art_ in('first','grat') and pt is not None and fi<pt:
                if ziegel and l>.6:
                    m2=n+D[pt]['n'];m2/=np.linalg.norm(m2);k=max(1,round(l/1.2));y=np.cross(m2,dn);co=float(n@m2);sz=min(max((.132*math.sqrt(max(0,1-co*co))/co+.035)/.115,.62),2.4)
                    for i in range(k):lage.add('first',a+d*(i+.5)/k+m2*(.058-.046*sz),dn*(l/k/1.2),y,m2*sz,1,1,seed=r(),col=lok(a+d*(i+.5)/k-o*.5,f))
                elif l>1:m2=n+D[pt]['n'];m2/=np.linalg.norm(m2);nah.box((a+c)/2+m2*.02,dn,m2,np.cross(dn,m2),l/2,.02,.16,(*s.eckcol,FARBE),(255,s.seed,0,0))
            elif art_=='pult' and l>.5:nah.box((a+c)/2+n*.02,dn,n,np.cross(dn,n),l/2,.022,.10,(*s.rinne,FARBE),(255,s.seed,0,200))
    # Fallrohre
    for p,o,f in rohre:
        wd=None
        for q in F:
            if q.n@o>.9:
                u=p@q.T;dst=(p-q.n*q.d)@q.n
                if q.u0+.05<u<q.u1-.05 and -.05<dst<1.0 and not q.weg and (wd is None or dst<wd[1]):wd=(q,dst,u)
        if wd is None:continue
        q,dst,u=wd;u=min(max(u,q.u0+.16),q.u1-.16)
        if min(schnitt_top(q))<p[1]-1.2:continue        # kurze Traufe am Krueppelwalm: laeuft aufs Hauptdach, kein Rohr quer ueber den Giebel
        li=lambda u:any(abs(e['u']-u)<e['w']/2+(.62 if e['b']&bit(5,6) and e['t']=='haustuer' else .12+e.get('sx',0)) for e in q.op) or any(g[0] is q and abs(g[1]-u)<g[3]/2+.1 for g in getattr(s,'balkone',[]))
        if li(u):
            for dl in np.arange(.1,4.,.1):
                z=[x for x in(u+dl,u-dl) if q.u0+.15<x<q.u1-.15 and abs(x-wd[2])<2.6 and not li(x)]
                if z:u=z[0];break
        y=p[1]-.09;g=q.gnd(u,.1)-.05;yb=max(g,min(_vschnitt(q.P,u) or [g]));zu=[t_ for a,c,t_ in q.zu if a<=u<=c]
        if zu:yb=max(yb,max(zu))
        if y-yb<1.2:continue
        P0=q.p(u,y,dst+.07);P1=q.p(u,y-.10,dst+.05);P2=q.p(u,y-.10-max(.12,dst*.8),.075);P3=q.p(u,yb+.02,.075);rohr(nah,[P0,P1,P2,P3],.044,7,(*s.blechrohr,FARBE),(245,s.seed,0,200))
        for h_ in np.arange(yb+1.0,P2[1]-.3,1.9):nah.box(q.p(u,h_,.05),q.T,UP,q.n,.055,.012,.05,(*s.blechrohr,FARBE),(230,s.seed,0,200),skip='Z')
    # Flachdach: Attika / Randblende
    fl=[f for f in D if f['ty']==1 and s.k!='fahrsilo']
    for f in [f for f in fl if np.ptp(f['V'][:,1])>.3]:          # flach geneigtes Hallendach: Randblende laeuft mit der Neigung (eine waagrechte Attika schwebte ueber der Wand)
        for a,c,art_,pt,o in f['E']:
            d=c-a;l=np.linalg.norm(d)
            if art_ not in('traufe','ortgang','pult') or l<.3:continue
            C_=(*s.attika,FARBE);q=[a+o*.06-UP*.30,c+o*.06-UP*.30,c+o*.06+UP*.12,a+o*.06+UP*.12];q=q if np.cross(q[1]-q[0],q[2]-q[0])@o>0 else [q[1],q[0],q[3],q[2]]
            for bf in(nah,fern):bf.quad(q,o,[(0,0),(l,0),(l,.42),(0,.42)],C_,(250,s.seed,0,200))
            q=[q[3],q[2],q[2]-o*.26,q[3]-o*.26];q=q if np.cross(q[1]-q[0],q[2]-q[0])[1]>0 else q[::-1];nah.quad(q,UP,[(0,0),(l,0),(l,.26),(0,.26)],C_,(255,s.seed,0,200));q=[q[0]-UP*.42,q[1]-UP*.42,q[2]-UP*.42,q[3]-UP*.42][::-1];nah.quad(q,-UP,[(0,0),(l,0),(l,.26),(0,.26)],C_,(150,s.seed,0,200))
    fl=[f for f in fl if np.ptp(f['V'][:,1])<=.3]
    if fl:
        ys=[]
        for f in fl:
            y=f['V'][:,1].mean()
            for g in ys:
                if abs(g[0]-y)<.12:g[1].append(f['pl']);break
            else:ys.append([y,[f['pl']]])
        for y,L in ys:
            P=unary_union([p.buffer(.01) for p in L]).buffer(-.01).simplify(.03);hoch=m['a']>110 or s.k=='halle';ho=.34 if hoch else .10;au=.05 if hoch else .12;st_=.24 if hoch else .16;ho=.12 if s.k=='dach' else ho
            for q in polys(P):
                if q.area<1.5:continue
                aus=q.buffer(au,join_style=2,mitre_limit=2);inn=q.buffer(-st_,join_style=2,mitre_limit=2)
                nbr=[W.fp[e] for e in W.fpt.query(aus) if e!=b['i']];hoeher=[f['pl'] for f in D if f['V'][:,1].min()>y+.4]
                if nbr or hoeher:aus=aus.difference(unary_union(nbr+hoeher)).union(q).buffer(0);aus=max(polys(aus),key=lambda e:e.area)
                col=(*s.attika,FARBE);unt=y-(.30 if hoch else .24)
                for e in polys(aus.difference(inn)):
                    t=tri2(e)
                    if t is None:continue
                    v,I=t;nah.add(np.c_[v[:,0],np.full(len(v),y+ho),v[:,1]],UP,v,(9,9),col,(255,s.seed,0,200),I[:,::-1])
                    if not hoch:nah.add(np.c_[v[:,0],np.full(len(v),unt),v[:,1]],-UP,v,(9,9),col,(140,s.seed,0,0),I)
                for ring,sg,y0_,bufs in((aus,1,unt,(nah,fern)),(inn,-1,y,(nah,))):
                    for g in polys(ring):
                        e=np.asarray(shapely.geometry.polygon.orient(g,-1).exterior.coords)      # in (x,z): im UZS -> von oben CCW
                        for a,c in zip(e,e[1:]):
                            l=math.hypot(*(c-a))
                            if l<.03:continue
                            o=np.array([-(c[1]-a[1]),0,c[0]-a[0]])/l*sg;A,C_=np.array([a[0],0,a[1]]),np.array([c[0],0,c[1]]);Q=[A+UP*y0_,C_+UP*y0_,C_+UP*(y+ho),A+UP*(y+ho)];Q=Q if np.cross(Q[1]-Q[0],Q[2]-Q[0])@o>0 else Q[::-1]
                            for bf in bufs:bf.quad(Q,o,[(0,0),(l,0),(l,ho),(0,ho)],col,(250,s.seed,0,200))
            # Aufbauten
            if s.k in('halle','zweck') and hoch:
                for q in polys(P):
                    if q.area<140:continue
                    rc=np.asarray(q.minimum_rotated_rectangle.exterior.coords);e0=rc[1]-rc[0];e0=e0/np.hypot(*e0);X=np.array([e0[0],0,e0[1]]);Y_=np.cross(UP,X)*1.;Y_=np.array([-X[2],0,X[0]])*-1;c0=q.centroid;k=min(6,int(q.area/220)+1);inn=q.buffer(-2.2)
                    for i in range(k*3):
                        x0,z0,x1,z1=q.bounds;p=Point(r(x0,x1),r(z0,z1))
                        if k<=0:break
                        if inn.contains(p) and not any(p.distance(g)<3.2 for g in s.gefunden):
                            s.gefunden.append(p.buffer(.5));k-=1
                            if r.p(.62):lage.add('lichtkuppel',(p.x,y,p.y),X,Y_,UP,1.2,1.2,seed=r(),col=(190,190,190))
                            else:lage.add('klima',(p.x,y,p.y),X,Y_,UP,r(1.6,2.6),r(1.1,1.5),seed=r(),col=(188,190,190))
def haus(bi):
    """ein Gebaeude komplett -> dict"""
    b=W.B[bi];m=W.M[bi];D=[dict(f) for f in dachflaechen(b)];F=fassaden(b);s=stil(b,m,F,D);r=s.r
    if s.k=='nix' or not D:return None
    nah,dach,fern=Buf(),Buf(),Buf();lage=Lage();koll=[];s.z0=b['o'][1];s.n=1;s.fh=2.7;s.basis=99;s.gieb=None;s.gesims=False;s.sockelart=0;s.sockel2=s.sockel;s.egmat,s.egcol=KRATZ,s.putz;s.wmat,s.wcol=KRATZ,s.putz;s.stein=(150,146,138);s.eckcol=(120,124,126);s.fmuster=r.i(0,4) if s.fach else 0;s.torh=r.w([(4,11),(3,7),(2,4)]);s.bandf=r.p(.7);s.og=None;s.markt=s.fo.get('halle');s.gescol=tuple(min(235,int(x*1.05)) for x in s.putz);s.attika=hx(r.c(['6E7476','8D9294','4A4E50','A7ABAC','5E6466'] if s.kl>2 else ['6E7476','8D9294','6A4A36','A7ABAC','5E6466']));s.gaubmat=(KRATZ,s.putz)
    geschosse(b,m,s,F,D)
    # Materialwahl
    if s.k=='haus':
        s.wmat=KRATZ if s.mat<[.0,.75,.8,.55,.3][s.kl] else GLATT;fo=s.fo
        if s.fach:s.egmat,s.egcol=(KRATZ,s.putz)
        elif 'og' in fo:s.og=(globals()[fo['og'][0]],hx(fo['og'][1]))
        elif s.kl==2 and s.steil and s.fuge<.45:s.gieb=(BRETT_S,hx(['5A3F2C','6B4A31','49342A','7A5638'][int(s.gau*3.99)]))      # braunes Holz im Giebel: Kennzeichen der 70er und 80er
        if fo.get('ecken'):s.sockelart=QUADER;s.sockel2=hx(fo['sockel'])
        s.gaubmat=(BRETT_S,s.gieb[1]) if s.gieb else (globals()[fo['gaube'][0]],hx(fo['gaube'][1])) if 'gaube' in fo else (KRATZ,s.putz) if s.gau<[.8,.6,.3,.6,.4][s.kl] else (TRAPEZ,hx('6E7476')) if s.kl>2 else (SCHINDEL,hx(['6F6A64','5A4A40','8E9090'][int(s.mat*2.99)]))
        plane_haus(b,m,s,F,D);schild_ruecken(s)
    elif s.k=='garage':s.wmat=KRATZ if r.p(.7) else GLATT;plane_garage(b,m,s,F,D)
    elif s.k=='scheune':
        s.basis=r.c([.9,2.6,2.7,3.0]) if not s.fach else r.c([2.6,2.8]);ort=s.ort or 'putz' in s.fo or m.get('str');s.egmat,s.egcol=(GLATT,s.putz) if ort or r.p(.4) else (BETON,(150,148,142));s.wmat,s.wcol=(GLATT,s.putz) if ort and ('putz' in s.fo or r.p(.7)) else (BRETT_S,hx(r.c(['6B5644','5A4636','4F4034','4A3A2E','5E4C3C'])));plane_scheune(b,m,s,F,D)
    elif s.k in('schuppen','huette'):s.wmat,s.wcol=r.w([(5,(BRETT_S,hx('6B5644'))),(3,(BRETT_W,hx('7A5A3E'))),(2,(BRETT_W,hx('5A3B28'))),(3,(KRATZ,s.putz)),(1,(TRAPEZ,(140,150,140)))]);plane_scheune(b,m,s,F,D)
    elif s.k in('halle','zweck'):
        if s.k=='halle' or s.gew:s.wmat,s.wcol=r.w([(5,(TRAPEZ,hx('CFD1CF'))),(4,(PANEEL,hx('DADBD8'))),(2,(PANEEL,hx('9BA1A4'))),(2,(TRAPEZ,hx('A3A9AB'))),(1,(PANEEL,hx('6C7377'))),(1,(BETON,hx('A9A69E'))),(2,(KRATZ,s.putz))])
        else:s.wmat,s.wcol=(KRATZ,s.putz) if r.p(.7) else (GLATT,s.putz)
        s.eckcol=tuple(int(x*.62) for x in s.wcol) if r.p(.6) else hx('5E6466');s.attika=s.eckcol;s.laden_=False;plane_halle(b,m,s,F,D)
    elif s.k=='kirche':s.wmat=GLATT;s.sockelart=QUADER;s.sockel2=(170,150,120);plane_kirche(b,m,s,F,D)
    elif s.k=='fahrsilo':s.wmat,s.wcol=BETON,hx('A9A69E')
    elif s.k=='silo':s.wmat,s.wcol=(TRAPEZ,hx('C9CCCB')) if r.p(.5) else (BETON,hx('A9A69E'))
    elif s.k=='technik':
        s.wmat,s.wcol=(KRATZ,s.putz) if r.p(.6) else (BETON,hx('A9A69E'));f=bestes_tor(F,s,1.4)
        if f is not None:
            u=(f.u0+f.u1)/2;g=f.gnd(u)+.05
            if frei(f,u,g,1.1,2.0,gnd=None,seit=.05,oben=.05,mg=1):oeffne(f,'nebentuer',u,g,1.1,2.0,b=0,a1=2,a2=r.c([7,4,0]),st=0)
    tor=None          # Torseite fuer Spielergaragen: Mitte des Tors und Blickrichtung nach aussen (Drehung um die Hochachse, 0 = Sueden)
    if s.k=='garage' or b['f'] in(1010,1020,1122,1123,1131):
        q=next(((f,e['u']) for f in F for e in f.op if e['t']=='garagentor'),None)
        if q is None:f=bestes_tor([f for f in F if not W.fp[b['i']].contains(Point(f.xz((f.u0+f.u1)/2,.6)))],s,2.);q=None if f is None else (f,sum(max(schnitt(f.P,max(f.gm,f.v0)+1.),key=lambda x:x[1]-x[0],default=(f.u0,f.u1)))/2)
        if q:p=q[0].xz(q[1],0.);tor=[round(float(p[0]),2),round(float(p[1]),2),round(math.atan2(q[0].n[0],q[0].n[2]),3)]
    kanten(b,D,s);ez=s.zt if hasattr(s,'zt') else b['o'][1]+b['e']
    # Dachmaterial
    bild=dachbild(b,m,D,s) if s.k!='silo' or True else None
    for f in D:
        a=f.get('alb');a=albedo(np.array(f['col'],float)[::-1],f['n']) if a is None else a;f['alb']=a;f['bild']=bild is not None;grau=(a.max()-a.min())/(a.max()+1e-3)<.30
        if s.k=='fahrsilo':f['lay']=FOLIE;f['alb']=albedo(np.array([158.,166.,169.]),f['n'])
        elif f['ty']==1:f['lay']=KIES if (m['a']>60 and r.p(.6)) and a.mean()<.45 else FOLIE
        elif s.k in('halle','silo','dach') or (f['tan']<.20):f['lay']=TRAPEZ
        elif grau and a.mean()>.33:f['lay']=TRAPEZ
        elif s.k=='zweck' and f['tan']<.3:f['lay']=TRAPEZ
        else:f['lay']=s.ziegel if hasattr(s,'ziegel') else (BIBER if s.kl==0 or s.kl==1 and s.ort and s.mat<.35 else PFANNE if s.gau<.55 else FALZ);s.ziegel=f['lay']
    s.dachcol=lambda f:tuple(int(x) for x in np.clip(srgb(f['alb'])*255,8,240))
    if bild is not None:
        out,px=bild;solar_vom_blatt(b,D,s,lage);dachfenster_suchen(D,s)
        dom_aufbauten(b,D,s);solar_fest(b,D,s,lage)
    else:s.gauben=[];s.kamine=[];s.gefunden=[]
    PX=(lambda V:np.asarray(px(np.atleast_2d(V)[:,[0,2]]),np.float64)) if bild is not None else (lambda V:np.zeros((len(np.atleast_2d(V)),2)))
    # Gauben
    for um,w,sf,top,f,re in s.gauben[:6]:
        T,S=f['t'][[0,2]],f['s'][[0,2]];Q=Polygon([T*(um+i*w/2)+S*(sf+j*1.4) for i,j in((-1,0),(1,0),(1,1),(-1,1))])
        if not f['pl'].buffer(-.25).contains(Q) or any(Q.intersects(g) for g in s.gefunden if hasattr(g,'exterior') and g.area>3):continue
        g=gaube(b,s,um,w,sf,top,f,nah,dach,fern,lage,PX)
        if g:s.gefunden=[q for q in s.gefunden if not q.intersects(g)];f['df']=[q for q in f.get('df',[]) if not q[3].intersects(g)];s.gefunden.append(g);f.setdefault('uebermalen',[]).append([np.array([p[0],0,p[1]]) for p in g.exterior.coords[:4]])
    # Kamine
    kam=0
    for u,v,top,f in sorted(s.kamine,key=lambda q:-q[2]):
        p=f['t']*u+f['s']*v
        if kam>=2 or any(Point(p[0],p[2]).distance(g)<.5 for g in s.gefunden):continue
        yr=f['y'](p[0],p[2]);fy=max(g['V'][:,1].max() for g in D);h=min(max(top+.35,min(fy+.55,yr+2.2)),yr+3.2)-(yr-.45);p[1]=yr-.45;lage.add('kamin',p,f['t'],UP,np.cross(f['t'],UP),r(.55,.85),h,bits=bit(1) if r.p(.45) else 0,seed=r(),col=s.putz if r.p(.6) else hx('8A5A46'),a2=r.c([4,1,7]));kam+=1;s.gefunden.append(Point(p[0],p[2]).buffer(.6));f['df']=[q for q in f.get('df',[]) if not q[3].buffer(.3).contains(Point(p[0],p[2]))]
    if kam==0 and s.k=='haus' and m['a']>65 and b['i'] not in W.korr and r.p(.5 if s.kl<4 else .15):
        fs=[(f,e) for f in D for e in f['E'] if e[2]=='first' and np.linalg.norm(e[1]-e[0])>3]
        if fs:
            f,e=fs[0];p=e[0]+(e[1]-e[0])*r(.22,.78)-e[4]*r(.3,.9);yr=f['y'](p[0],p[2]);h=e[0][1]+.75-(yr-.45);p=np.array([p[0],yr-.45,p[2]])
            if not any(Point(p[0],p[2]).distance(g)<.6 for g in s.gefunden):lage.add('kamin',p,f['t'],UP,np.cross(f['t'],UP),r(.5,.75),h,bits=bit(1) if r.p(.45) else 0,seed=r(),col=s.putz if r.p(.6) else hx('8A5A46'),a2=r.c([4,1,7]))
    for f in D:
        for o,w_,h_,Q in f.get('df',[]):lage.add('dachfenster',o,f['t'],f['b'],f['n'],w_,h_,bits=bit(1) if r.p(.22) else 0,seed=r(),col=(66,68,70),a1=2,a2=11 if r.p(.5) else 4)
        if bild is not None and f.get('uebermalen'):
            cs=(np.clip(srgb(f['alb'])*255,0,255));
            for P in f['uebermalen']:
                q=np.round(px(np.array(P)[:,[0,2]])*16).astype(np.int32);mk=np.zeros(out.shape[:2],np.uint8);cv2.fillPoly(mk,[q],1,shift=4);mk=cv2.dilate(mk,np.ones((5,5),np.uint8))
                out[mk>0]=f['alb']*(.94+.12*np.random.default_rng(bi).random((int(mk.sum()),1)))
    if s.k=='dach':
        # Ueberdachung: Pfosten statt Waende
        P=W.fp[bi].buffer(-.18,join_style=2)
        if b['e']>4.2 and any(W.fp[j].distance(W.fp[bi])<.4 and W.M[j]['a']>40 for j in W.fpt.query(W.fp[bi].buffer(.5)) if j!=bi):P=Polygon()      # hohes Dach am Haus: angehaengt, zwei Stockwerke hohe Pfosten gibt es dort nicht
        for q in polys(P):
            e=np.asarray(q.simplify(.2).exterior.coords)
            for a,c in zip(e,e[1:]):
                l=math.hypot(*(c-a));k=max(1,int(l/4.6))
                for i in range(k):
                    p=a+(c-a)*i/k;y=dachhoehe(bi,p[0],p[1]);g=H(*p)
                    if y is None or y-g<1.2:continue
                    hz=m['a']<45 and s.kl<=2 and y-g<3.3;dd=np.array([c[0]-a[0],0,c[1]-a[1]])/max(l,.01);nah.box((p[0],(y+g)/2-.15,p[1]),dd,UP,np.cross(dd,UP),.07 if hz else .10,(y-g)/2+.02,.07 if hz else .10,(*((110,84,60) if hz else (138,142,144)),BALKEN if hz else FARBE),(255,s.seed,127 if hz else 0,0));h_=(y+g)/2;w_=.12
                    for n_ in(np.array([1.,0,0]),np.array([0,0,1.])):
                        for sg in(-1,1):
                            t_=np.cross(UP,n_*sg);o_=np.array([p[0],0,p[1]])+n_*sg*w_;A,B_,C_,D_=o_-t_*w_+UP*g,o_+t_*w_+UP*g,o_+t_*w_+UP*y,o_-t_*w_+UP*y;koll.append(np.array([[A,B_,C_],[A,C_,D_]]))
        F=[]
    fassadennetz(b,m,s,F,nah,fern,lage,ez);dachnetz(b,m,s,F,D,nah,dach,fern,lage,PX,koll);fern_teile(lage,fern,s)
    for f in F:
        t=tri2(f.P) if f.P.geom_type=='Polygon' else None
        if t is not None:koll.append(f.pp(t[0])[t[1]])
    if s.k=='haus' and F and s.kl in(1,2,3) and r.p(.07):
        cand=[f for f in F if not f.weg and f.n[2]>.3 and f.breit>3]
        if cand:
            f=cand[0];u=f.u0+.75;v=min(schnitt_top(f))-1.1
            if frei(f,u,v,.7,.6,seit=.2,oben=.1):lage.fac('schuessel',f,u,v,1,1,seed=r(),col=(205,205,202))
    # Verdeckungskoerper
    occ=None
    if m['a']>45 and s.k not in('dach','fahrsilo'):
        q=W.fp[bi].buffer(-.35,join_style=2).simplify(.4);q=max(polys(q),key=lambda e:e.area,default=None)
        if q is not None and q.area>25:occ=(np.asarray(shapely.geometry.polygon.orient(q,-1).exterior.coords)[:-1],b['o'][1]-1.,b['o'][1]+max(b['e'],1.5)-.35)
    al=None
    if bild is not None:al=(np.clip(srgb(np.clip(out,0,1))*255+.5,0,255)).astype(np.uint8)
    al_=alterung(s,bi);aus=[nah.out(),dach.out(),fern.out()]
    for M in(aus[0],aus[2]):          # Farbschicht < 16 = Wand: Alterung in CUSTOM0.a, Bit 7 (unter einer Fensterbank) bleibt stehen
        if M is not None:
            w=(M[4][:,3]<16)&~((M[4][:,3]>=PFANNE)&(M[4][:,3]<=FOLIE));M[5][w,3]=(M[5][w,3]&128)|al_
    tp=getattr(s,'tuerpos',None);return dict(i=bi,putz=[int(x) for x in(s.putz if s.k in('haus','garage','kirche') else s.wcol)[:3]],nah=aus[0],dach=aus[1],fern=aus[2],lage={k:np.array(v,np.float32) for k,v in lage.D.items()},koll=np.concatenate(koll).astype(np.float32) if koll else None,occ=occ,atlas=al,k=s.k,tuer=None if tp is None else [round(float(x),2) for x in (*tp[0],tp[1][0],tp[1][2])],fach=s.fach,tor=tor,stat=(len(s.gauben),kam,sum(len(f.get('df',[])) for f in D),len(lage.D.get(TI['solar'],[]))))
# Ladenschilder: echte Namen bekannter Ketten und Wirtshaeuser, sonst schlicht die Art des Ladens. Nichts Erfundenes, NIE Namen echter Leute aus der Karte
SCHILD_OK=['Lidl','dm','Edeka','Sparkasse','Volksbank','Polizei','Stadtbücherei','Gasthaus Lamm','Restaurant Hirsch','Waldhorn','Adler',"McDonald's"]
SCHILD_ART=dict(doctors=['Arztpraxis'],dentist=['Zahnarzt'],physiotherapist=['Physiotherapie'],veterinary=['Tierarzt'],alternative=['Naturheilpraxis'],pharmacy=['Apotheke'],bakery=['Bäckerei'],butcher=['Metzgerei'],hairdresser=['Friseur'],florist=['Blumen'],convenience=['Lebensmittel'],
    supermarket=['Supermarkt'],chemist=['Drogerie'],post_office=['Post'],toys=['Spielwaren'],bank=['Bank'],travel_agency=['Reisebüro'],medical_supply=['Sanitätshaus'],fast_food=['Imbiss'],restaurant=['Restaurant'],bar=['Bar'],car=['Autohaus'],car_parts=['Autoteile'],trade=['Baustoffe','Fachhandel'],sports=['Reitsport'],gift=['Geschenke'],garden_centre=['Gärtnerei'],gambling=['Spielhalle'],library=['Stadtbücherei'],police=['Polizei'])
SCHILD_F={'Lidl':'1F4FA0','Edeka':'F2CE1B','dm':'ECECEA'}          # Grundfarbe bekannter Laeden, nur das Wort, kein Zeichen (Lidl: gelbe Schrift, Bit 1)
def schildtext(p,i):
    n,a=p[0],p[1]
    for q in SCHILD_OK:
        if n.lower().startswith(q.lower()) or (len(q)>4 and q.lower() in n.lower()):return q
    L=SCHILD_ART.get(a,['Laden']);return L[i%len(L)]
def schilder():
    N=sorted({*SCHILD_OK,'Laden',*(t for L in SCHILD_ART.values() for t in L)});assert len(N)<=64;return N
def arbeit(ids):
    O=[]
    for i in ids:
        try:q=haus(i)
        except Exception as e:
            import traceback;print('FEHLER',i,repr(e));traceback.print_exc(limit=4);q=None
        if q:O.append(q)
    return O
def packen(imgs,B):
    """einfache Regal-Packung"""
    o=sorted(imgs,key=lambda k:-imgs[k].shape[0]);x=y=rh=0;pos={}
    for k in o:
        h,w=imgs[k].shape[:2]
        if x+w>B:x=0;y+=rh;rh=0
        pos[k]=(x,y);x+=w;rh=max(rh,h)
    return pos,y+rh
def main():
    t0=time.time();W.txt=schilder();laden();n=len(W.B);ids=list(range(n))
    if '--nur' in sys.argv:
        K=[list(map(float,q.split(','))) for q in sys.argv[sys.argv.index('--nur')+1].split(';')];ids=[i for i in ids if any(np.hypot(W.M[i]['c'][0]-x,W.M[i]['c'][1]-z)<r for x,z,r in K)]
    np_=int(sys.argv[sys.argv.index('--prozesse')+1]) if '--prozesse' in sys.argv else 3
    ids.sort(key=lambda i:(int((W.M[i]['c'][1]+2048)//512),int((W.M[i]['c'][0]+1536)//512)))
    if np_>1 and len(ids)>60:
        import multiprocessing as mp
        ch=[ids[i:i+40] for i in range(0,len(ids),40)]
        with mp.get_context('fork').Pool(np_) as p:G=[q for L in p.imap(arbeit,ch) for q in L]
    else:G=arbeit(ids)
    print(f'{len(G)} Gebaeude in {time.time()-t0:.0f} s; Fachwerk {sum(q["fach"] for q in G)}; Gauben/Kamine/Dachfenster/Solar',np.sum([q['stat'] for q in G],0))
    if '--nur' not in sys.argv:open(DATA+'tore.json.neu','w').write(json.dumps({str(q['i']):q['tor'] for q in sorted(G,key=lambda q:q['i']) if q['tor']},separators=(',',':')));os.replace(DATA+'tore.json.neu',DATA+'tore.json')
    # Atlas
    im={q['i']:q['atlas'] for q in G if q['atlas'] is not None};B=4096;pos,hh=packen(im,B);Hh=1
    Hh=(hh+255)//256*256
    Hh=min(max(Hh,256),8192);A=np.zeros((Hh,B,3),np.uint8);A[:]=(110,80,66)
    for k,(x,y) in pos.items():h,w=im[k].shape[:2];A[y:y+h,x:x+w]=im[k][:max(0,Hh-y)]
    cv2.imwrite(RAW+'/dachatlas.neu.png',A[:,:,::-1]);os.replace(RAW+'/dachatlas.neu.png',RAW+'/dachatlas.png');print('Dachatlas',A.shape,hh)
    # Zellen sammeln
    Z={}
    def zelle(q,g,art_):
        if q['i'] in SONDER:return (art_,'S%d'%q['i'],0,W.M[q['i']]['c'])
        c=W.M[q['i']]['c'];i,j=int((c[0]+1536)//g),int((c[1]+2048)//g);return (art_,i,j,((i+.5)*g-1536,(j+.5)*g-2048))
    for q in G:
        for a_,g in(('nah',NAH),('dach',NAH),('fern',FERN)):
            if q[a_] is None:continue
            M=list(q[a_]);M[3]=M[3].copy()
            if q['i'] in pos:
                x,y=pos[q['i']];layer=M[4][:,3];dm=((layer>=TRAPEZ)&(M[5][:,2]==1)&(layer!=BETON)&(layer!=BALKEN)&(layer!=PANEEL)&(layer!=FARBE)&(layer!=FENSTER_FERN)) if a_!='nah' else np.zeros(len(layer),bool);M[3][dm]=(M[3][dm]+[x,y])/[B,Hh]
            k=zelle(q,g,a_);Z.setdefault(k[:3],[k[3],[]])[1].append(M)
    blob=open(RAW+'/netze.bin.neu','wb');meta=[];tot={}
    for k,(o,L) in sorted(Z.items(),key=lambda e:str(e[0])):
        nv=np.cumsum([0]+[len(M[0]) for M in L]);P=np.concatenate([M[0] for M in L]);o3=np.array([o[0],0,o[1]]);y=np.median(P[:,1]);o3[1]=round(y,1);arr=[(P-o3).astype('<f4'),*[np.concatenate([M[i] for M in L]) for i in(1,2,3)],*[np.concatenate([M[i] for M in L]) for i in(4,5)],np.concatenate([M[6]+nv[i] for i,M in enumerate(L)])[:,::-1].astype('<i4')]
        if k[0]=='fern':arr[6]=arr[6][::-1]        # Balken/Fenster vor den Waenden zeichnen: beim Ueberblenden (Tiefe wird geschrieben) deckt dann jede Stelle nur einmal
        meta.append(dict(art=k[0],i=k[1],j=k[2],o=[float(x) for x in o3],off=blob.tell(),nv=int(nv[-1]),ni=int(arr[6].size)));tot[k[0]]=tot.get(k[0],np.zeros(3))+[1,nv[-1],arr[6].size//3]
        for a in arr[:4]:blob.write(np.ascontiguousarray(a,'<f4').tobytes())
        for a in arr[4:6]:blob.write(np.ascontiguousarray(a,np.uint8).tobytes())
        blob.write(np.ascontiguousarray(arr[6]).tobytes())
    print('Netze (Zellen, Punkte, Dreiecke)',{k:v.astype(int).tolist() for k,v in tot.items()})
    # Kollision + Verdeckung je 128-m-Kachel
    K={};OC={}
    for q in G:
        k=zelle(q,FERN,'koll')
        if q['koll'] is not None:K.setdefault(k[:3],[k[3],[]])[1].append(q['koll'])
        if q['occ']:OC.setdefault(k[:3],[k[3],[]])[1].append(q['occ'])
    for k,(o,L) in sorted(K.items(),key=lambda e:str(e[0])):
        P=(np.concatenate(L).reshape(-1,3)-np.array([o[0],0,o[1]])).astype('<f4').reshape(-1,3,3);P=P[:,::-1].reshape(-1,3);vv,ii=[],[];nb=0
        for e,y0,y1 in OC.get(k,[None,[]])[1]:
            n=len(e);e=e-np.array(o);vv+=[(x,y0,z) for x,z in e]+[(x,y1,z) for x,z in e];t=ec.triangulate_float64(np.ascontiguousarray(e,np.float64),np.array([n],np.uint32)).reshape(-1,3)
            for i in range(n):j=(i+1)%n;ii+=[nb+i,nb+j,nb+n+j,nb+i,nb+n+j,nb+n+i]
            ii+=(t+nb+n).ravel().tolist();nb+=2*n
        meta.append(dict(art='koll',i=k[1],j=k[2],o=[float(o[0]),0.,float(o[1])],off=blob.tell(),nv=len(P),ni=len(ii),nocc=len(vv)));blob.write(P.astype('<f4').tobytes());blob.write(np.array(vv,'<f4').tobytes());blob.write(np.array(ii,'<i4').tobytes())
    blob.close();os.replace(RAW+'/netze.bin.neu',RAW+'/netze.bin')
    # Teile je 32-m-Zelle
    TZ={}
    for q in G:
        for t,a in q['lage'].items():
            if q['i'] in SONDER:
                TZ.setdefault((t,'S%d'%q['i'],0),[]).append(a);continue
            c=W.M[q['i']]['c'];TZ.setdefault((t,int((c[0]+1536)//TEIL),int((c[1]+2048)//TEIL)),[]).append(a)      # nach Hausmitte, damit Nah-/Fernstufe zusammenpassen
    tl=[];fb=open(RAW+'/teile_lage.bin.neu','wb');cnt={}
    for (t,i,j),L in sorted(TZ.items(),key=lambda e:str(e[0])):
        a=np.concatenate(L).astype('<f4');lo=a[:,[3,7,11]].min(0)-a[:,16:18].max()-1.7;hi=a[:,[3,7,11]].max(0)+a[:,16:18].max()+1.7;o=[float(round(x,1)) for x in((lo+hi)/2)];a=a.copy();a[:,[3,7,11]]-=np.array(o,np.float32);tl.append(dict(t=t,i=i,j=j,o=o,n=len(a),off=fb.tell(),e=[float(round(x,2)) for x in((hi-lo)/2)]));fb.write(a.tobytes());cnt[TN[t]]=cnt.get(TN[t],0)+len(a)
    fb.close();os.replace(RAW+'/teile_lage.bin.neu',RAW+'/teile_lage.bin');print('Teile',cnt,'Zellen',len(tl))
    json.dump(dict(netze=meta,teile=tl,namen=TN,rahmen=RAHMEN_P,akzent=AKZENT,atlas=[B,Hh],tueren={q['i']:q['tuer'] for q in G if q['tuer']},texte=W.txt),open(RAW+'/netze.json.neu','w'));os.replace(RAW+'/netze.json.neu',RAW+'/netze.json')
    # Schilder-Atlas: 64 Zeilen (4 Spalten x 16) weisse Schrift auf schwarz
    from PIL import Image,ImageDraw,ImageFont
    fn=next((f for f in('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf','/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf') if os.path.exists(f)),None);I=Image.new('L',(2048,1024),0);dr=ImageDraw.Draw(I)
    for k,t in enumerate(W.txt+['']*0):
        x,y=(k%4)*512,(k//4)*64;fs=46
        while fs>12:
            ft=ImageFont.truetype(fn,fs) if fn else ImageFont.load_default();bb=dr.textbbox((0,0),t,font=ft)
            if bb[2]-bb[0]<492:break
            fs-=2
        dr.text((x+256-(bb[0]+bb[2])/2,y+32-(bb[1]+bb[3])/2),t,font=ft,fill=255)
    I.save(RAW+'/schilder.neu.png');os.replace(RAW+'/schilder.neu.png',RAW+'/schilder.png')
    if '--nur' not in sys.argv:          # Umfeldkarte fuer Spiegelungen in Scheiben (shaders/spiegel.gdshaderinc)
        import bake_buildings_umfeld as bu;bu.bauen(W,sys.modules[__name__],{q['i']:q['putz'] for q in G})
    print(f'fertig in {time.time()-t0:.0f} s')
if __name__=='__main__':main()
