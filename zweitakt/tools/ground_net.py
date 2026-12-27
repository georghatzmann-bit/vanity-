"""BODEN: Strassennetz -> saubere Flaechen, Bordsteine, Markierungen (nur von bake_ground.py benutzt)."""
import json,math,os,pickle,re
import numpy as np,shapely
from shapely import LineString,Polygon,MultiPolygon,Point,box
from shapely.ops import unary_union,linemerge
from scipy.spatial import cKDTree
W,H,X0,Y0=3072,4096,488400,5404700
BOX=box(-W/2,-H/2,W/2,H/2)
VEH=('motorway','motorway_link','secondary','tertiary','residential','living_street','unclassified','service','busway','rest_area')
RANK=dict(motorway=9,motorway_link=8,secondary=7,tertiary=6,residential=5,unclassified=5,living_street=4,busway=4,rest_area=3,service=2,track=1,footway=0,path=0,steps=0)
# Flaechenklassen
ASPH,HWY,PAVE,GRAV,DIRT,WALK,PARKA,PARKP,FOOTA,FOOTG,ISLG,ISLP,DRIVE,CONC,TERR=1,2,3,4,5,6,7,8,9,10,11,12,15,14,0
BELEGT=json.load(open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'daten','boden.json')))      # von Hand belegt: fehlende Gehwege, Pflaster, Parkplaetze
# Gassen im Ortskern ohne eigenen Gehweg. Bis 0.2.1 lag hier ueberall Kopfstein, in echt ist es rotgrauer Asphalt mit Granitstreifen (Strassenfotos 2020)
GASSEN={'Marktstraße','Kirchstraße','Schloßhof','Marktplatz','Kirchgässle','Schleglerstraße','Hirschgasse','Lerchenrain'}
# Plaetze auf Fahrbahnhoehe (x,z), seit 0.2.2 Asphalt
PLAZAS=[
 [(-51.4,986.9),(-19.7,986.5),(-8.6,993.3),(-3.4,999.5),(-9.4,1003.3),(-9.3,1013.6),(-20.4,1014.8),(-21.6,1010),(-24.2,1006.4),(-35.1,1005.7),(-53.4,1006.6),(-53.9,1004.5),(-56.35,988.7),(-57.4,987.7)],      # Marktplatz mit Brunnen, bis an den Parkplatz
 [(-90,812),(-57,800),(-55,812),(-61,830),(-62,856),(-52,857),(-52,875),(-70,872),(-76,869),(-84,872),(-93,865),(-100,859),(-94,846)], # Schlosshof
 [(-64.5,812.4),(-36,810.6),(-34.5,818),(-40,834),(-52,834),(-62,835),(-62,828)],                                                      # Hof vor der Zehntscheune
 [(-82,934),(-78,934),(-76,950),(-82,951)],
]
STELL=[[(-25.5,938),(-8,934.5),(-8,955.5),(-24,957)]]                                                                                    # Parkplatz Marktstrasse, Betonstein
def log(*a):print('   ',*a,flush=True)
def geoms(g):
    if g is None or g.is_empty:return []
    return [p for p in getattr(g,'geoms',[g])]
def polys(g,amin=0.):return [p for p in geoms(g) for p in geoms(p) if p.geom_type=='Polygon' and p.area>amin]
def lines_(g,lmin=0.):
    o=[]
    for p in geoms(g):
        if p.geom_type in('LineString','LinearRing'):
            if p.length>lmin:o.append(LineString(p.coords))
        elif p.geom_type.startswith('Multi') or p.geom_type=='GeometryCollection':o+=lines_(p,lmin)
    return o
def U(l):
    l=[x for x in l if x is not None and not x.is_empty]
    return unary_union(l) if l else Polygon()
def opening(g,r):return g.buffer(-r,join_style=2,mitre_limit=2).buffer(r,join_style=1,quad_segs=4) if not g.is_empty else g
def unit(v):
    n=math.hypot(*v);return (v[0]/n,v[1]/n) if n>1e-9 else (0.,0.)

def load_osm(S):
    """OSM-Zusatzdaten (Verkehrsinseln, Sperrflaechen, Parkplatz-Belag, Bach-Verrohrung, Abbiegepfeile)"""
    src=open(f'{S}/tools/roads.py').read().split('E=json.load')[0].replace("OUT='","OUT_='");g={};exec(src,g)
    E=json.load(open(f'{S}/osm/osm.json'));N={x['id']:x for x in E if x['type']=='node'}
    def xz(n):
        e,no=g['utm'](n['lat'],n['lon']);return (round(e-X0-W/2,2),round(-(no-Y0-H/2),2))
    o=dict(island=[],hatch=[],park=[],stream=[],turn=[],cross=[])
    for x in E:
        t=x.get('tags',{})
        if x['type']=='node':
            if t.get('highway')=='crossing':o['cross'].append((*xz(x),t.get('crossing',''),t.get('crossing:markings','')))
            continue
        if x['type']!='way' or not t:continue
        p=[xz(N[i]) for i in x['nodes'] if i in N]
        if len(p)<2 or not any(abs(a)<W/2+30 and abs(b)<H/2+30 for a,b in p):continue
        ah=t.get('area:highway')
        if ah in('traffic_island','emergency') and len(p)>3:o['island' if ah=='traffic_island' else 'hatch'].append(p)
        if t.get('amenity') in('parking','parking_space') and len(p)>3:o['park'].append((p,t.get('parking',''),t.get('surface','')))
        if 'waterway' in t:o['stream'].append((p,t.get('tunnel','no')!='no',t['waterway']))
        if any(k.startswith('turn:lanes') for k in t):o['turn'].append((p,{k:v for k,v in t.items() if k.startswith('turn:lanes') or k=='lanes'}))
    return o

# ------------------------------------------------------------------ Ketten (durchgehende Strassenzuege) + Glaettung
def chains(m,town):
    N=np.array(m['nodes'],float);RD=m['roads'];ends={}
    for i,r in enumerate(RD):
        if r['k']=='steps':continue
        p=r['p']
        if p[0]==p[-1] and r.get('j'):continue
        d0=unit(N[p[1]]-N[p[0]]);d1=unit(N[p[-2]]-N[p[-1]])
        ends.setdefault(p[0],[]).append((i,0,d0));ends.setdefault(p[-1],[]).append((i,1,d1))
    link={}
    for n,L in ends.items():
        C=[]
        for a in range(len(L)):
            for b in range(a+1,len(L)):
                (i,e,d),(j,f,q)=L[a],L[b]
                if i==j:continue
                c=-(d[0]*q[0]+d[1]*q[1]);ra,rb=RD[i],RD[j]
                same=abs(RANK[ra['k']]-RANK[rb['k']])
                veh=(ra['k'] in VEH)==(rb['k'] in VEH)
                if c<.72 and not(ra.get('j') and rb.get('j') and c>.5):continue
                if not veh and ra['k']!='track' and rb['k']!='track':continue
                C.append((c-same*.12+(.25 if ra.get('n') and ra.get('n')==rb.get('n') else 0)-(.6 if bool(ra.get('j'))!=bool(rb.get('j')) else 0)-(.3 if ra['f']!=rb['f'] else 0),(i,e),(j,f)))
        C.sort(reverse=True)
        for s,x,y in C:
            if s<.55 or x in link or y in link:continue
            link[x]=y;link[y]=x
    out=[];seen=set()
    for i,r in enumerate(RD):
        if i in seen or r['k']=='steps':continue
        # an den Anfang laufen
        cur=(i,0);g=0;S0=i
        while cur in link and g<400:
            j,e=link[cur];cur=(j,1-e);g+=1
            if j==i:break
        i0,e0=cur;seq=[];cur=(i0,e0);g=0
        while g<400:
            j,e=cur
            if j in seen:break
            seen.add(j);seq.append((j,e==1));nx=(j,1-e)
            if nx not in link:break
            cur=link[nx];g+=1
        nd=[];sg=[]
        for j,rev in seq:
            p=RD[j]['p'][::-1] if rev else RD[j]['p']
            if nd and nd[-1]==p[0]:p=p[1:];
            elif nd:pass
            nd+=p;sg+=[(j,rev)]*(len(nd)-1-len(sg))
        if len(nd)<2:continue
        keep=[0]+[k for k in range(1,len(nd)) if np.hypot(*(N[nd[k]]-N[nd[k-1]]))>.05]
        sg=[sg[k-1] for k in keep[1:]];nd=[nd[k] for k in keep]
        if len(nd)<2:continue
        out.append(smooth(N[nd],sg,RD,nd))
    return out
def smooth(P,sg,RD,nd,ds=2.4,ab=.45):
    """Strassenzug runden, ohne die kartierte Mitte zu verlassen (hoechstens rund 0,7 m daneben). Bis 0.2.1 schwang die Kurve auf langen Stuecken bis 8 m aus und lief durch Haeuser (Uhuweg, Steinkauzweg,
    Falkenweg, Adlerweg, Schmale Strasse): lange Stuecke bekommen darum Stuetzpunkte, gerundet wird nur nahe am Knick. ab = Meter, um die ein Bogenstueck von der Geraden abweichen darf"""
    n=len(P);closed=n>3 and nd[0]==nd[-1];D=np.diff(P,axis=0);L=np.hypot(*D.T);d=D/L[:,None]
    T=np.zeros_like(P);T[0]=d[0];T[-1]=d[-1]
    for i in range(1,n-1):
        t=d[i-1]+d[i] if d[i-1]@d[i]>-.9 else d[i];T[i]=t/max(np.hypot(*t),1e-6)          # Winkelhalbierende
    if closed:t=d[-1]+d[0];T[0]=T[-1]=t/max(np.hypot(*t),1e-6)
    pts=[P[0]];ri=[];nodes=[(nd[0],0)]
    def bogen(A,B,Ta,Tb):
        l=float(np.hypot(*(B-A)));e=(B-A)/l;c0=float(np.clip(Ta@e,-1,1));c1=float(np.clip(Tb@e,-1,1))
        # bei scharfen Knicken Tangente abschwaechen -> kein Ueberschwingen
        m0=Ta*l*(1 if c0>.8 else max(.0,c0)*.6);m1=Tb*l*(1 if c1>.8 else max(.0,c1)*.6)
        k=max(1,int(math.ceil(l/ds)));t=np.arange(1,k+1)[:,None]/k
        return list((2*t**3-3*t**2+1)*A+(t**3-2*t**2+t)*m0+(-2*t**3+3*t**2)*B+(t**3-t**2)*m1)
    for i in range(n-1):
        # so lang darf der Bogen an jedem Ende werden (groesste Abweichung eines Hermite-Bogens: 4/27 Laenge mal Sinus)
        w=[min(L[i],max(6.,ab*6.75/max(abs(q[0]*d[i][1]-q[1]*d[i][0]),1e-4))) for q in(T[i],T[i+1])];A,E=P[i],P[i+1]
        if w[0]+w[1]<L[i]-2.:S=[(A,T[i]),(A+d[i]*w[0],d[i]),(E-d[i]*w[1],d[i]),(E,T[i+1])]
        elif L[i]>5. and min(w)<L[i]*.98:S=[(A,T[i]),(A+d[i]*L[i]*w[0]/(w[0]+w[1]),d[i]),(E,T[i+1])]
        else:S=[(A,T[i]),(E,T[i+1])]
        for (a,ta),(b,tb) in zip(S,S[1:]):q=bogen(a,b,ta,tb);pts+=q;ri+=[sg[i]]*len(q)
        nodes.append((nd[i+1],len(pts)-1))
    pts=np.array(pts);s=np.r_[0,np.cumsum(np.hypot(*np.diff(pts,axis=0).T))]
    w=np.array([RD[j]['w'] for j,_ in ri],float);wp=np.r_[w[:1],(w[1:]+w[:-1])/2,w[-1:]]
    if len(set(w))>1:
        u=np.arange(0,s[-1]+1,1.);v=np.interp(u,s,wp);k=15;v=np.convolve(np.pad(v,k//2,mode='edge'),np.ones(k)/k,'valid');wp=np.interp(s,u,v[:len(u)])
    j0=max((RANK[RD[j]['k']],j) for j,_ in ri)[1]
    return dict(p=pts,s=s,w=wp,seg=ri,k=RD[j0]['k'],closed=closed,nodes=nodes,ids=sorted(set(j for j,_ in ri)))
def stuecke(g,gross=256):
    """grosse Flaeche in handliche Stuecke schneiden (Viertelteilung, bis ein Stueck unter 200 Punkte hat)"""
    o=[]
    def teil(g,x0,z0,k):
        g=shapely.clip_by_rect(g,x0,z0,x0+k,z0+k)
        if g.is_empty:return
        if k<=16 or shapely.get_num_coordinates(g)<200:o.extend(p for p in geoms(g) if p.geom_type=='Polygon' and p.area>0);return
        for a in(0,1):
            for b in(0,1):teil(g,x0+a*k/2,z0+b*k/2,k/2)
    x0,z0,x1,z1=g.bounds
    for z in np.arange(math.floor(z0/gross)*gross,z1,gross):
        h=shapely.clip_by_rect(g,x0-1,z,x1+1,z+gross)
        for x in np.arange(math.floor(x0/gross)*gross,x1,gross):teil(h,float(x),float(z),gross)
    return o
def enger(ch,RD,bld):
    """Die Breite kommt aus der Strassenklasse. Wo eine Hauswand naeher steht, ist die Strasse dort schmaler (Altstadt, Hofzufahrten): 30 cm Abstand zur Wand, nie unter 2,6 m, sanfter Uebergang"""
    P=[Polygon(b['p']).buffer(0) for b in bld if len(b['p'])>2 and b.get('f') not in(1610,1800)];T=shapely.STRtree(P);n=0      # 1610 offenes Dach, 1800 Bruecke
    for c in ch:
        if c['k'] not in VEH or c['k'] in('motorway','motorway_link'):continue
        q=shapely.points(c['p']);i,k=T.query(q,predicate='dwithin',distance=float(c['w'].max())/2+.3)
        if not len(i):continue
        d=np.full(len(q),99.);np.minimum.at(d,i,shapely.distance(q[i],np.array(P,object)[k]));w=np.where(d>.6,np.minimum(c['w'],np.maximum(2.6,2*(d-.3))),c['w'])
        for a in range(1,len(w)):w[a]=min(w[a],w[a-1]+.3*(c['s'][a]-c['s'][a-1]))
        for a in range(len(w)-2,-1,-1):w[a]=min(w[a],w[a+1]+.3*(c['s'][a+1]-c['s'][a]))
        n+=bool((w<c['w']-.05).any());c['w']=w
    log('schmaler an Hauswaenden:',n,'Zuege')
def glaetten(g,fest=None,sig=2.2,mx=.2):
    """Kleine Stufen aus dem Fahrbahnrand nehmen: Die Baender aus Stuecken mit fester Breite stossen mit 5 bis 30 cm Versatz aneinander, im Spiel zittert dann der Bordstein (B9).
    Tiefpass ueber rund 2 m, der Boegen nicht schrumpft (2G-G*G); Ecken und alles, was sich mehr als mx Meter bewegen wuerde, bleiben stehen. fest = Flaeche, an der nichts wandern darf (Autobahn)"""
    from scipy.ndimage import gaussian_filter1d as gf,maximum_filter1d as mf
    if fest is not None:shapely.prepare(fest)
    def ring(r):
        if r.length<30:return r
        a=shapely.get_coordinates(shapely.segmentize(r.simplify(.004),1.))[:-1];u=np.r_[0,np.cumsum(np.hypot(*np.diff(np.r_[a,a[:1]],axis=0).T))];n=max(24,int(round(u[-1])));q=np.arange(n)*u[-1]/n
        A=np.c_[[np.interp(q,u,np.r_[a[:,k],a[0,k]]) for k in(0,1)]].T;h=sig*n/u[-1];G=gf(A,h,axis=0,mode='wrap');Z=2*G-gf(G,h,axis=0,mode='wrap');d=np.hypot(*(Z-A).T)
        w=1-np.clip(gf(mf((d>mx).astype(float),7,mode='wrap'),1.5,mode='wrap')*1.6,0,1)
        if fest is not None:w=w*(1-np.clip(gf(mf(shapely.dwithin(shapely.points(A),fest,1.).astype(float),5,mode='wrap'),1.,mode='wrap')*1.6,0,1))
        # Punkte, die stehen bleiben, kommen aus dem alten Ring (Ecken bleiben scharf)
        V=(Z-A)*w[:,None];V*=np.minimum(1,mx/np.maximum(np.hypot(*V.T),1e-9))[:,None];kk=np.interp(u[:-1],q,w,period=u[-1])<=.05;k=w>.05
        if kk.any():k&=np.abs((q[:,None]-u[:-1][kk][None]+u[-1]/2)%u[-1]-u[-1]/2).min(1)>.45
        o=[(x,tuple(p)) for x,p in zip(q[k],(A+V)[k])];o+=[(x,tuple(p)) for x,p in zip(u[:-1][kk],a[kk])];o.sort();o=[p for _,p in o]
        return shapely.LinearRing(o) if len(o)>3 else r
    out=[]
    for p in polys(g):
        z=Polygon(ring(p.exterior),[ring(i) for i in p.interiors]);z=(z if z.is_valid else z.buffer(0)).simplify(.008);out.append(z if abs(z.area-p.area)<.01*p.area+3 else p)
    return U(out)
def normals(p):
    t=np.gradient(p,axis=0) if len(p)>2 else np.repeat(np.diff(p,axis=0),2,0)
    t/=np.maximum(np.hypot(*t.T),1e-9)[:,None];return np.c_[t[:,1],-t[:,0]]      # links (dz,-dx)
def strip(p,a,b):
    """Flaeche zwischen den Versaetzen a und b (links +) als Vereinigung kurzer, sicher einfacher Stuecke"""
    n=normals(p);A=p+n*np.broadcast_to(a,len(p))[:,None];Q=p+n*np.broadcast_to(b,len(p))[:,None]
    q=np.stack([A[:-1],A[1:],Q[1:],Q[:-1]],1);g=shapely.make_valid(shapely.polygons(q))
    return unary_union([x for x in g if x.geom_type.endswith('olygon')]).buffer(.01,join_style=2).buffer(-.01,join_style=2)
def ribbon(c,sel=None):
    """Fahrbahnband einer Kette mit laufender Breite; runde Fugen, stumpfe Enden"""
    p,w=c['p'],c['w'];out=[]
    idx=np.arange(len(p)-1) if sel is None else np.nonzero(sel)[0]
    if not len(idx):return Polygon()
    if np.ptp(w[idx])<.05 and len(idx)==idx[-1]-idx[0]+1:return LineString(p[idx[0]:idx[-1]+2]).buffer(w[idx].mean()/2,cap_style='flat',join_style='round',quad_segs=6)
    k=0
    while k<len(idx):
        e=k
        while e+1<len(idx) and idx[e+1]==idx[e]+1 and abs(w[idx[e+1]]-w[idx[k]])<.12:e+=1
        a,b=idx[k],idx[e]+1;out.append(LineString(p[a:b+1]).buffer(w[a:b+1].mean()/2,cap_style='flat',quad_segs=6));k=e+1
        if k<len(idx):out.append(Point(p[b]).buffer(w[b]/2*.999,quad_segs=8))
    return U(out)

def gehweg_fehlt(RD,N):
    """{(Strassennummer, Seite)} der Gehwege, die es laut Stadtplan nicht gibt (Seite 1 links, 2 rechts, wie das Feld s in map.json)"""
    o=set()
    for na,x,z,sd in BELEGT['gehweg_fehlt']['liste']:
        c=[(LineString(N[r['p']]).distance(Point(x,z)),j) for j,r in enumerate(RD) if r.get('n')==na and len(r['p'])>1]
        if c and min(c)[0]<6:o.add((min(c)[1],sd))
        else:log('Gehweg-Eintrag passt zu keiner Strasse',na,x,z)
    return o
def gehweg_bits(RD,N):
    """dieselben Gehwege aus dem Feld s nehmen: fuer bake_life.py (Laufwege) und bake_props.py (Masten), damit niemand auf einem geloeschten Gehweg geht"""
    for j,sd in gehweg_fehlt(RD,N):s=RD[j].get('s');RD[j]['s']=(3 if s is None else s)&~sd
def altstadt(R_,bld,BU,BEET,log):
    """Altstadt: Grasstreifen unter 1,1 m zwischen Belag und Hauswand gibt es dort nicht, der Belag geht bis an die Wand"""
    KL=json.load(open(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),'daten','haus_klassen.json')))['klasse'];H_=[(KL[i],Polygon(b['p']).buffer(0)) for i,b in enumerate(bld) if len(b['p'])>2];K0=unary_union([h.buffer(18,quad_segs=2) for k,h in H_ if k=='0']);shapely.prepare(K0);AW=shapely.union_all([h for k,h in H_ if K0.intersects(h)],grid_size=.002)      # alter Kern und was dazwischen steht
    NA=AW.buffer(9.);da=[(k,q) for k,g,_ in R_ if g is not None for q in polys(g) if q.intersects(NA)]
    v=lambda L:shapely.union_all([q.buffer(0) for q in L],grid_size=.002);hart=v([q for k,q in da if k in(ASPH,PAVE,WALK,PARKA,PARKP,DRIVE,FOOTA)]);alles=v([q for _,q in da]+[p for p in polys(BU) if p.intersects(NA)]+polys(BEET))
    ST=shapely.difference(shapely.intersection(hart.buffer(1.1,quad_segs=3),AW.buffer(1.1,quad_segs=3),grid_size=.002),alles,grid_size=.002)
    ST=[p.simplify(.01) for p in polys(ST.buffer(-.04).buffer(.04)) if p.area>.35];ST=shapely.difference(v(ST),alles,grid_size=.002);log('Altstadt: Belag bis an die Wand',len(polys(ST)),'Streifen m2',round(ST.area));return ST
def luecken(R_,BU,BEET,HOF,town,B,S,log):
    """Schmale Streifen (bis 3 m) zwischen Fahrbahn, Gehweg, Radweg, Hof und Hauswand, die in keiner Karte stehen: Im Spiel waren sie Rasen.
    Zeigt das Luftbild dort Grau statt Gruen, geht der Belag durch (neben einem Gehweg als Gehweg, sonst buendig als Hof oder Asphalt). Im Zweifel (Schatten, Baumkrone, blasser Rasen) bleibt es Rasen."""
    import cv2;HA=(ASPH,PAVE,WALK,PARKA,PARKP,DRIVE,FOOTA,ISLP);hart=[p for k,g,*_ in R_ if k in HA for p in polys(g)];HT=shapely.STRtree(hart);HK=np.array([k for k,g,*_ in R_ if k in HA for p in polys(g)]);HC=np.array([bool(c) for k,g,c in R_ if k in HA for p in polys(g)]);sonst=[p for k,g,*_ in R_ if k not in HA for p in polys(g)]+polys(BEET);NT=shapely.STRtree(sonst);bu=polys(BU);HU=shapely.STRtree(bu)
    chm=np.load(S+'/out/chm.npy',mmap_mode='r');aus={WALK:[],DRIVE:[]};n=[0,0];C=128.
    def tex(col,row,_c={}):
        if (col,row) not in _c:
            if len(_c)>3:_c.clear()
            f=cv2.imread(f'{B}/ortho/{row*6+col:02d}.png').astype(np.float32)/255;_c[col,row]=f
        return _c[col,row]
    for r in range(int(H/C)):
        for c in range(int(W/C)):
            x0,z0=c*C-W/2,r*C-H/2;K_=shapely.box(x0,z0,x0+C,z0+C);Z=K_.buffer(4,join_style=2);ih=HT.query(Z);iu=HU.query(Z)
            if len(iu)<2 or not HC[ih].any():continue
            v=lambda L:shapely.union_all([shapely.intersection(q,Z).buffer(0) for q in L],grid_size=.002);A=v([hart[i] for i in ih]);st=v([hart[i] for i in ih if HC[i] or HK[i] in(WALK,FOOTA)]);wk=v([hart[i] for i in ih if HK[i]==WALK]);U_=v([bu[i] for i in iu]);al=shapely.union_all([A,U_],grid_size=.002);ns=v([sonst[i] for i in NT.query(Z)])
            g=al.buffer(1.5,quad_segs=3).buffer(-1.5,quad_segs=3).difference(al.buffer(.01)).difference(ns).intersection(st.buffer(3.2)).intersection(K_)
            if g.is_empty:continue
            f=tex(c//4,r//4);ox,oz=(c//4)*512-W/2,(r//4)*512-H/2
            for p in polys(opening(g,.2),1.5):
                a,b,d,e=p.bounds
                for i in range(int((d-a)//10)+1):
                    for j in range(int((e-b)//10)+1):
                        for q in polys(p.intersection(shapely.box(a+i*10,b+j*10,a+i*10+10,b+j*10+10)),.8):
                            if not town(np.array([q.representative_point().coords[0]]))[0]:continue
                            w=q.buffer(-.18);w=w if not w.is_empty else q;l,t,m,o=w.bounds;X,Y=np.meshgrid(np.arange(l,m+.2,.2),np.arange(t,o+.2,.2));s=shapely.contains_xy(w,X,Y);X,Y=X[s],Y[s]
                            if len(X)<8:continue
                            h=chm[np.clip((Y+H/2).astype(int),0,H-1),np.clip((X+W/2).astype(int),0,W-1)];P_=f[np.clip(((Y-oz)*4).astype(int),0,2047),np.clip(((X-ox)*4).astype(int),0,2047)];mx=P_.max(1);ok=(h<1.3)&(mx>.38);n[0]+=1
                            if ok.sum()<8 or ok.mean()<.5:continue
                            P_,mx=P_[ok],mx[ok];ex=(2*P_[:,1]-P_[:,0]-P_[:,2])/(P_.sum(1)+.02);wa=(P_[:,2]-P_[:,0])/(mx+.01);gr=(ex<.045)&(wa<.17)
                            if gr.mean()<.8 or np.median(ex)>.03:continue
                            n[1]+=1;aus[WALK if q.distance(wk)<.05 else DRIVE].append(q)
    G={k:shapely.union_all([q.buffer(.012,join_style=2) for q in v],grid_size=.002) for k,v in aus.items()};ne=shapely.STRtree([g for g,*_ in HOF]) if HOF else None;HOF+=[(q,4,0.) for q in aus[DRIVE] if ne is None or not len(ne.query(q,predicate='dwithin',distance=1.))];log('Streifen am Weg laut Luftbild befestigt',{int(k):(len(v),round(G[k].area)) for k,v in aus.items()},'geprueft',n[0]);return G
def schlitze(R_,log):
    """Haarrisse und schmale Grasstreifen (bis 0,6 m) zwischen Gehweg und Fahrbahn, Hof oder Asphalt: dort wuchs ein Grasstreifen quer ueber den Weg (Radfurt am Edeka). Sie gehoeren zum Gehweg."""
    HA=(ASPH,PAVE,WALK,PARKA,PARKP,DRIVE,CONC);wk=[p for k,g,*_ in R_ if k==WALK for p in polys(g)];ha=[p for k,g,*_ in R_ if k in HA for p in polys(g)];al=[p for k,g,*_ in R_ for p in polys(g)]
    TW,TH,TA=shapely.STRtree(wk),shapely.STRtree(ha),shapely.STRtree(al);aus=[];C=128.
    for r in range(int(H/C)):
        for c in range(int(W/C)):
            K_=shapely.box(c*C-W/2,r*C-H/2,(c+1)*C-W/2,(r+1)*C-H/2);Z=K_.buffer(3,join_style=2);iw=TW.query(Z)
            if not len(iw):continue
            v=lambda T,L,i:shapely.union_all([shapely.intersection(L[j],Z).buffer(0) for j in i],grid_size=.002)
            w=v(TW,wk,iw);o=v(TH,ha,TH.query(Z));g=o.buffer(.3,join_style=2).buffer(-.3,join_style=2).difference(v(TA,al,TA.query(Z)).buffer(.001)).intersection(w.buffer(.65)).intersection(K_)
            aus+=[p for p in polys(g) if p.area>.01 and p.distance(w)<.02]
    log('Schlitze am Gehweg zu',len(aus),'m2',round(sum(p.area for p in aus),1))
    return shapely.union_all([p.buffer(.004,join_style=2) for p in aus],grid_size=.002) if aus else None
def tief_furt(R_,UE):
    """Radfurt an den Einfahrten der Moensheimer Strasse: Der Weg laeuft dort abgesenkt in den Asphalt (Foto), sonst endet er als 10 cm hohe Stufe. Punkte (x,z,Radius) fuer die Absenkung."""
    if UE is None or UE.is_empty:return []
    w=shapely.union_all([p for k,g,*_ in R_ if k==WALK for p in polys(g) if p.distance(UE)<.1],grid_size=.002);L=shapely.intersection(UE.boundary,w.buffer(.12));L=shapely.line_merge(L) if L.geom_type=='MultiLineString' else L
    return [(q.x,q.y,.9) for l in getattr(L,'geoms',[L]) if l.length>.3 for q in (l.interpolate(s) for s in np.arange(0,l.length+.01,.5))]
def laengs(p):
    """Laengsrichtung einer Pflasterflaeche in Grad (lange Seite des kleinsten umschliessenden Rechtecks): alle Steine einer Flaeche liegen gleich"""
    r=np.array(Polygon(p).minimum_rotated_rectangle.exterior.coords);e=np.diff(r,axis=0)[:2];e=e[np.argmax(np.hypot(e[:,0],e[:,1]))];return float(np.degrees(np.arctan2(e[1],e[0]))%180)
def build(m,bld,S,cache,hof=None):
    osm=load_osm(S);RD=m['roads'];N=np.array(m['nodes'],float)
    bc=np.array([b['c'] for b in bld]);bt=cKDTree(bc);BP=[Polygon(b['p']) for b in bld];BP=[b if b.is_valid else b.buffer(0) for b in BP]
    BT=shapely.STRtree(BP)
    town=lambda p:np.array([len(q) for q in bt.query_ball_point(p,48)])>=4
    ch=chains(m,town);log('Ketten',len(ch));enger(ch,RD,bld)
    fi=lambda r:r['f']
    # ---- Klassen je Kettensegment
    G={}  # klasse -> Liste Flaechen
    prim=[];deg={}
    for i,r in enumerate(RD):
        if r['k'] in VEH or r['k']=='track':
            for q,n in enumerate(r['p']):deg[n]=deg.get(n,0)+(1 if q in(0,len(r['p'])-1) else 2)
    def scls(r):
        k=r['k'];f=fi(r)
        if k in('motorway','motorway_link'):return HWY
        if k in('footway','path'):return {0:FOOTA,1:FOOTA,2:FOOTG,3:FOOTG}[f] if k=='footway' or f<2 else DIRT
        if k=='track':return {0:ASPH,1:PAVE,2:GRAV,3:DIRT}[f]
        return {0:ASPH,1:PAVE,2:GRAV,3:DIRT}[f]
    lay={}
    for ci,c in enumerate(ch):
        cl=np.array([scls(RD[j]) for j,_ in c['seg']]);pr=np.array([RD[j]['k'] in VEH and RD[j]['k'] not in('service','busway','rest_area') or (RD[j]['k']=='busway') for j,_ in c['seg']])
        c['cl']=cl;c['pr']=pr;c['town']=town(c['p'])
        # Streckenweise "innerorts" glaetten
        q=np.array([len(x) for x in bt.query_ball_point(c['p'],45)])>=11;c['dense']=np.convolve(np.pad(q.astype(float),10,mode='edge'),np.ones(21)/21,'valid')>.6
        t=np.convolve(np.pad(c['town'].astype(float),6,mode='edge'),np.ones(13)/13,'valid')>.5;c['town']=t
        c['br']=np.array([bool(RD[j].get('b')) for j,_ in c['seg']]);c['tu']=np.array([bool(RD[j].get('t')) for j,_ in c['seg']])
        for k in set(cl):
            for q in(True,False):
                sel=(cl==k)&(pr==q)&~c['tu']
                if sel.any():lay.setdefault((k,q),[]).append(ribbon(c,sel))
        for n,i in c['nodes']:
            if deg.get(n,0)>1 or c['closed']:
                k=max(0,min(i,len(cl)-1));k2=max(0,i-1)
                lay.setdefault((max(cl[k],0),bool(pr[k])),[]).append(Point(c['p'][i]).buffer(min(c['w'][i],c['w'][max(0,i-1)])/2*.999,quad_segs=8))
    L={k:U(v) for k,v in lay.items()};log('Baender',{k:round(v.area) for k,v in L.items()})
    # ---- Unterfuehrung L1134 unter der A8
    cu=min((c for c in ch if c['k']=='secondary'),key=lambda c:np.hypot(*(c['p']-[470,-1708]).T).min())
    A8=U([L.get((HWY,q)) for q in(True,False)]).intersection(Point(470,-1708).buffer(70)).buffer(4,join_style=2).buffer(-4,join_style=2)
    A8=max(polys(A8),key=lambda p:p.intersection(LineString(cu['p'])).length)
    cl=LineString(cu['p']);inn=cl.intersection(A8);s0,s1=sorted(cl.project(Point(q)) for q in(inn.coords[0],inn.coords[-1]));hwU=float(np.interp((s0+s1)/2,cu['s'],cu['w']))/2
    from shapely.ops import substring
    wd=[hwU+1.7,hwU+1.7]                                                                          # links/rechts; begleitender Fussweg gehoert mit unter die Bruecke
    for c in ch:
        if c is cu or c['k']=='motorway':continue
        l=LineString(c['p']);m_=cl.interpolate((s0+s1)/2);e_=np.array(cl.interpolate((s0+s1)/2+1).coords[0])-np.array(m_.coords[0])
        if l.distance(m_)>hwU+5:continue
        q=np.array(l.interpolate(l.project(m_)).coords[0])-np.array(m_.coords[0]);o=q[0]*-e_[1]+q[1]*e_[0];w_=float(np.interp(l.project(m_),c['s'],c['w']))/2+.55
        i_=0 if o>0 else 1;wd[i_]=max(wd[i_],abs(o)+w_)
    cor_=lambda a:U([substring(cl,s0-a,s1+a).buffer(x,cap_style='flat',single_sided=True) for x in(wd[0],-wd[1])]).buffer(.02,join_style=2)
    COR=cor_(9);CORD=cor_(3)
    DECK=A8.intersection(CORD.buffer(1.4,join_style=2));log('Unterfuehrung s',round(s0),round(s1),'Breite',round(sum(wd),1),'Deck m2',round(DECK.area))
    for q in(True,False):
        if (HWY,q) in L:L[HWY,q]=L[HWY,q].difference(CORD)
    # ---- Hauptfahrbahn (mit Bordstein) + Ausrundungen an Einmuendungen
    P1=U([L.get((k,True)) for k in(ASPH,PAVE)]);HW=U([L.get((HWY,q)) for q in(True,False)]).difference(L.get((ASPH,True)).buffer(.01));P2=U([L.get((k,False)) for k in(ASPH,PAVE)])
    jn=[(n,N[n]) for n,d in deg.items() if d>2]
    # Auch in scharfen Kurven ohne Einmuendung wird die Innenecke ausgerundet (sonst steht dort ein rechter Winkel aus Randstein, z. B. im Uhuweg)
    kn=[]
    for r in RD:
        if r['k'] not in VEH or r['k'] in('motorway','motorway_link'):continue
        q=N[r['p']];v=np.diff(q,axis=0);v/=np.maximum(np.hypot(*v.T),1e-6)[:,None];kn+=[(n,N[n]) for n,c_ in zip(r['p'][1:-1],(v[1:]*v[:-1]).sum(1)) if c_<.82 and deg.get(n,0)<=2]
    jd=jn+kn;jq=[p for _,p in jd];jd=shapely.STRtree([Point(p) for p in jq])
    def fillet(A,r,R,amax):
        f=A.buffer(r,quad_segs=10).buffer(-r,quad_segs=10).difference(A);o=[]
        for p in polys(f,.05):
            i=jd.query(p,predicate='dwithin',distance=R*.6)
            if not len(i):continue
            q=p.intersection(U([Point(jq[k]).buffer(R) for k in i]))
            o+=[x for x in polys(q,.05) if x.area<amax]
        return U(o)
    allv=U([P1,HW]);F1=fillet(allv,5.5,15,75);F2=fillet(U([P1,HW,F1,P2,L.get((GRAV,False),Polygon())]),3.2,9,25).difference(U([P1,F1,HW]))
    P1=glaetten(U([P1,F1.difference(HW)]).buffer(.02).buffer(-.02),HW);P2=U([P2,F2.difference(U([L.get((GRAV,False)),L.get((DIRT,False))]))])
    # Ausrundungen schnitten an Ecken durch Haeuser: die Wand bleibt 25 cm frei (Durchfahrten unter einem Haus, also grosse Ueberlappungen, bleiben)
    HA=[BP[i].buffer(.25,join_style=2) for i in shapely.STRtree(BP).query(P1,predicate='intersects') if bld[i].get('f') not in(1610,1800) and BP[i].intersection(P1).area<8]
    if HA:P1=P1.difference(U(HA));log('Haeuser an der Fahrbahnkante freigestellt',len(HA))
    # ---- von Hand gezeichnete Strassenabschnitte (daten/boden.json "umbau"): im Bereich zaehlt nur die Zeichnung, nicht Mittellinie mal Breite
    pz=lambda L_:U([Polygon(a).buffer(0) for a in L_]);UL=BELEGT['umbau']['liste'];UB,UF,UE,UW,UG=pz([u['bereich'] for u in UL]),*[pz([a for u in UL for a in u[k]]) for k in('fahrbahn','einfahrt','gehweg','gruen')]
    P1=U([P1.difference(UB),UF]).buffer(.02).buffer(-.02);UE=UE.difference(P1);P2=U([P2.difference(UB),UE]);log('von Hand gezeichnet m2',round(UB.area))
    # ---- Parkplaetze
    ps=[];pf=[];pp=[];pg=[]
    for q,kind,sf in osm['park']:
        g=Polygon(q).buffer(0)
        if g.is_empty or g.area<8:continue
        if kind in('street_side','lane'):ps.append((g,sf));continue
        (pp if sf in('paving_stones','sett') else pg if sf in('gravel','fine_gravel','unpaved','compacted') else pf).append(g)
    SSA=U([g for g,s in ps if s!='paving_stones']);SSP=U([g for g,s in ps if s=='paving_stones'])
    # Luecke zwischen Laengsparkern und Fahrbahn schliessen
    SS=U([SSA,SSP]);gap=U([SS,P1]).buffer(1.1).buffer(-1.1).difference(U([SS,P1])).intersection(SS.buffer(1.6)) if not SS.is_empty else SS
    SSA=U([SSA,gap]);CL=U([P1,SSA,SSP])                                      # alles auf Fahrbahnniveau
    # Kerben, die enger sind als ein Bordstein breit ist, zufuellen: dort faltete sich der Stein und stand als Spitze in der Luft (B5, Esso)
    KB=CL.buffer(.22,quad_segs=4).buffer(-.22,quad_segs=4).difference(CL);P1=U([P1,KB.difference(HW)]);CL=U([CL,KB]);log('Kerben im Randstein m2',round(KB.area,1))
    # ---- Verkehrsinseln
    isl=[Polygon(p).buffer(0) for p in osm['island']];isl=[p for p in isl if p.area>1.5];hatch=[Polygon(p).buffer(0) for p in osm['hatch']];hatch=[p for p in hatch if not p.intersects(UB)];isl=[p for p in isl if p.intersection(UG).area<.1*p.area]
    ISG=[];ISP=[]
    for r in RD:
        if r.get('j') and r['p'][0]==r['p'][-1]:
            q=N[r['p']];c=q.mean(0);ra=np.hypot(*(q-c).T).mean()-r['w']/2
            if ra>1:ISG.append((c,ra))
    rb=[]
    # Kreisel aus mehreren Boegen
    arcs=[N[r['p']] for r in RD if r.get('j') and r['p'][0]!=r['p'][-1]];wr=[r['w'] for r in RD if r.get('j') and r['p'][0]!=r['p'][-1]]
    if arcs:
        mid=np.array([a.mean(0) for a in arcs]);t=cKDTree(mid);used=set()
        for i in range(len(arcs)):
            if i in used:continue
            g=t.query_ball_point(mid[i],45);used|=set(g);q=np.vstack([arcs[k] for k in g]);A=np.c_[2*q,np.ones(len(q))];s=np.linalg.lstsq(A,(q**2).sum(1),rcond=None)[0];c=s[:2];ra=math.sqrt(s[2]+c@c)-wr[i]/2;ISG.append((c,ra))
    ring=[];disc=[]
    for c,ra in ISG:
        d=Point(c).buffer(ra,quad_segs=24)
        if ra>5.5:
            fl=any(math.hypot(c[0]-x,c[1]-z)<6 for x,z in BELEGT['kreisel_flach']['liste']);m_=Point(c).buffer(ra-.5,quad_segs=24)      # flacher Betonstreifen, dahinter dunkler Asphalt
            ring+=[d.difference(m_),m_.difference(Point(c).buffer(ra-1.9,quad_segs=24))] if fl else [d.difference(Point(c).buffer(ra-1.9,quad_segs=24))];disc.append(Point(c).buffer(ra-1.9,quad_segs=24))
        else:disc.append(d)
    log('Kreisel',[(c.round(1).tolist(),round(ra,1)) for c,ra in ISG])
    RING=U(ring);DISC=U(disc);RAB=U([RING,DISC])
    small=[p for p in isl if p.area<45];big=[p for p in isl if p.area>=45]
    ISLP_=U(small).difference(RAB);ISLG_=U(big).difference(RAB)
    # Furten: Fuss-/Radwege queren die Inseln ebenerdig
    FURT=U([LineString(c['p']).buffer(max(1.3,float(c['w'].mean())/2+.25),cap_style='flat') for c in ch if not c['pr'].any() and len(c['p'])>1 and LineString(c['p']).intersects(U([ISLP_,ISLG_]))])
    ISLP_=U([p for p in polys(ISLP_.difference(FURT)) if p.area>.6]);ISLG_=U([p for p in polys(ISLG_.difference(FURT)) if p.area>.6])
    ISLG_=U([ISLG_,UG]);ISL=U([ISLP_,ISLG_,DISC])
    P1=P1.difference(RAB);CL=CL.difference(RAB)
    # ---- Gehwege
    raw=[];FEHLT=gehweg_fehlt(RD,N)                                              # (Strasse, Seite), wo es laut Stadtplan keinen gibt
    for c in ch:
        if not c['pr'].any():continue
        sw=np.zeros((2,len(c['seg'])))
        for i,(j,rev) in enumerate(c['seg']):
            r=RD[j];k=r['k']
            if not c['pr'][i] or k in('motorway','motorway_link','living_street'):continue
            s=r.get('s');t=c['town'][i] or c['town'][i+1];wd=2.0 if k=='secondary' else 1.55
            if s is None:
                if not t or r['w']<4.2 or r.get('n') in GASSEN:continue
                if k=='secondary' and (r.get('v',50)>50 or not c['dense'][i]):continue
                s=3
            if r.get('n')=='Schleglerstraße' and s==0:continue
            l=bool(s&1);rr=bool(s&2)
            if rev:l,rr=rr,l
            if r['w']<=4.2:wd=1.25
            if (j,1) in FEHLT:l,rr=(l,False) if rev else (False,rr)
            if (j,2) in FEHLT:l,rr=(False,rr) if rev else (l,False)
            sw[0,i]=wd*l;sw[1,i]=wd*rr
        for sd in(0,1):
            v=sw[sd];i=0
            while i<len(v):
                if v[i]<=0:i+=1;continue
                e=i
                while e+1<len(v) and v[e+1]==v[i]:e+=1
                g=(1 if sd==0 else -1);hw=c['w'][i:e+2]/2
                raw.append((v[i],strip(c['p'][i:e+2],g*(hw-.6),g*(hw+v[i]+.9))));i=e+1
    SW=[]
    for wd in sorted({w for w,_ in raw}):
        mask=U([g for w,g in raw if w==wd]).buffer(2.2);SW.append(CL.buffer(wd,quad_segs=8).difference(CL).intersection(mask))
    SW=U(SW).difference(U([HW,RAB]))
    # separat kartierte Gehwege, die direkt an der Strasse liegen, dazunehmen
    fa=L.get((FOOTA,False),Polygon()).difference(UB);near=fa.intersection(CL.buffer(3.2));SW=U([SW,near.difference(CL)]).buffer(.45).buffer(-.45).difference(CL) if not SW.is_empty else SW
    cand=BT.query(SW);BU=U([BP[i].buffer(.03,join_style=2) for i in range(len(BP))]);cache['BU']=BU
    KG=[Polygon(q).buffer(0) for q in BELEGT['kein_gehweg']['flaechen']];PZ=U([Polygon(p).buffer(0) for p in PLAZAS+STELL]+KG);PA=U([Polygon(p).buffer(0) for p in PLAZAS]+KG);PF=[(q['art'],Polygon(q['p']).buffer(0),q['w'] if 'w' in q else laengs(q['p'])) for q in BELEGT['pflaster']['liste']];PFU=U([g for _,g,_ in PF]);PN=U([Polygon(q['p']).buffer(0) for q in BELEGT['parkplatz']['liste']])
    SW=SW.difference(BU).difference(PZ).difference(L.get((PAVE,True),Polygon()).buffer(.3))
    SW=U([p for p in polys(opening(SW,.38)) if p.area>2.5])
    # belegte Bordsteine ohne kartierten Gehweg: dahinter Rasen oder ein schmaler Asphaltstreifen; dazu gezeichnete Gehwege und Einzelflaechen
    FL=BELEGT['flaechen']['liste'];BG=[];BA=[]
    BUE=[]                                                                     # 'an': 'einfahrt' = der Bordstein steht an der buendigen Einfahrt (Asphalt ohne eigenen Bord), nicht an der Fahrbahn
    for q in BELEGT['bord']['liste']:
        mk=Polygon(q['maske']).buffer(0);an=CL
        if q.get('an')=='einfahrt':an=UE;BUE.append(UE.intersection(mk.buffer(1.5)))
        (BG if q['art']=='gras' else BA).append(an.buffer(q['breite'],quad_segs=8).difference(U([CL,an])).intersection(mk))
    BUE=U(BUE)
    SW=U([SW.difference(UB),UW,U(BA)]+[Polygon(q['p']).buffer(0) for q in FL if q['k']==WALK]).difference(U([CL,HW,RAB,UE,BU]));BG=opening(U(BG).difference(U([SW,UE,BU,P2])),.2);ISLG_=U([ISLG_,BG]);log('Gehweg m2',round(SW.area),'Bordstein mit Rasen m2',round(BG.area))
    # ---- Absenkungen (x,z,r)
    low=[]
    CB=CL.boundary
    for c in ch:
        for a,b in((0,1),(1,0)):pass
        minor=~c['pr']
        if minor.any():
            i=0;v=minor
            while i<len(v):
                if not v[i]:i+=1;continue
                e=i
                while e+1<len(v) and v[e+1]:e+=1
                ln=LineString(c['p'][i:e+2]);x=ln.intersection(CB)
                for q in geoms(x):
                    q=q.centroid if q.geom_type!='Point' else q;w=c['w'][i];low.append((q.x,q.y,w/2+(.5 if w>2.2 else .2)))
                if c['k'] not in('footway','path','steps','cycleway'):                                   # Fahrweg quert den Gehweg: ganze Tiefe absenken
                    for g_ in geoms(ln.intersection(SW)):
                        if g_.geom_type=='LineString':
                            for q in shapely.get_coordinates(shapely.segmentize(g_,1.)):low.append((q[0],q[1],c['w'][i]/2+.5))
                i=e+1
    for x,z,a,b in osm['cross']:
        q=Point(x,z);
        if CL.distance(q)>3:continue
        # senkrecht zur naechsten Strasse beide Raender
        best=None
        for c in ch:
            if not c['pr'].any():continue
            d=np.hypot(*(c['p']-[x,z]).T);i=int(d.argmin())
            if best is None or d[i]<best[0]:best=(d[i],c,i)
        if best and best[0]<4:
            n=normals(best[1]['p'])[best[2]];hw=best[1]['w'][best[2]]/2
            for sg_ in(1,-1):low.append((x+n[0]*sg_*hw,z+n[1]*sg_*hw,1.6))
    # Ecken an Einmuendungen: Fussgaenger queren die Nebenstrasse
    for n,p in jn:
        inc=[]
        for c in ch:pass
    ndx={}
    for ci,c in enumerate(ch):
        for n,i in c['nodes']:ndx.setdefault(n,[]).append((ci,i))
    for n,p in jn:
        L_=[(RANK[ch[ci]['k']],ch[ci]['w'][i],ci,i) for ci,i in ndx.get(n,[]) if ch[ci]['pr'].any()]
        if len(L_)<2:continue
        L_.sort(reverse=True);hm=L_[0][1]/2
        for _,w,ci,i in L_[1:]:
            c=ch[ci]
            for di in(1,-1):
                k=i;need=hm+2.6
                while 0<=k<len(c['p']) and abs(c['s'][k]-c['s'][i])<need:k+=di
                if 0<=k<len(c['p']):
                    q=c['p'][k];nn=normals(c['p'])[k]
                    for sg_ in(1,-1):
                        z=q+nn*sg_*(c['w'][k]/2);low.append((z[0],z[1],1.0))
    # Garagen: Einfahrt pflastern + Bordstein absenken
    # Ein Strahl gegen das ganze Strassennetz dauert 20 ms, bei 1500 Garagen Minuten: darum in kleine Stuecke geschnitten und nur die am Haus gefragt
    DR=[];TG=stuecke(U([CL,SW,P2]));TT=shapely.STRtree(TG);BS=np.array([LineString(q) for g in geoms(CB) for q in zip(g.coords,g.coords[1:])],object);BB=shapely.STRtree(BS);TGA=np.array(TG,object)
    for bi,b in enumerate(bld):
        if b['f'] not in(2463,2461,2465) or not 10<b['a']<90:continue
        P=BP[bi]
        if P.geom_type!='Polygon' or not len(TT.query(P,predicate='dwithin',distance=13.)):continue
        co=np.array(P.exterior.coords);best=None;area2=np.sum(co[:-1,0]*co[1:,1]-co[1:,0]*co[:-1,1])
        for a,e in zip(co[:-1],co[1:]):
            l=np.hypot(*(e-a))
            if l<2.2 or l>14:continue
            t=(e-a)/l;n=np.array([t[1],-t[0]])*(1 if area2>0 else -1);mid=(a+e)/2;ray=LineString([mid+n*.05,mid+n*14]);x=TT.query(ray,predicate='intersects')
            if not len(x):continue
            d=float(shapely.distance(Point(mid),shapely.intersection(ray,TGA[x])).min())
            if best is None or d<best[0]:best=(d,a,e,n,l,mid)
        if best is None:continue
        d,a,e,n,l,mid=best;ins=min(.25,l*.05);t=(e-a)/l
        hits=BT.query(LineString([mid+n*.3,mid+n*max(.35,d)]),predicate='intersects')
        if len([h for h in hits if h!=bi]):continue
        q=Polygon([a+t*ins,e-t*ins,e-t*ins+n*(d+1.5),a+t*ins+n*(d+1.5)]);DR.append(q)
        z=mid+n*(d+.0);
        # Punkt auf Bordsteinkante
        ray=LineString([mid,mid+n*18]);x=BB.query(ray,predicate='intersects')
        if len(x):x=min((ray.intersection(BS[j]).centroid for j in x),key=lambda g:g.distance(Point(mid)));low.append((x.x,x.y,min(l/2,4.5)))
    # Wo ein Gehweg an der Fahrbahn aufhoert, laeuft sein Randstein auf rund 1,4 m aus (Absenkstein) statt als Rampe in der Luft zu enden
    n_=0;lt=shapely.STRtree([Point(q[:2]) for q in low])
    for l in geoms(shapely.line_merge(SW.boundary.intersection(CL.buffer(.06)))):
        if l.geom_type!='LineString' or l.length<1.2 or l.is_ring:continue
        for e in(l.coords[0],l.coords[-1]):
            j=lt.nearest(Point(e[:2]))
            if np.hypot(low[j][0]-e[0],low[j][1]-e[1])>low[j][2]+.4:low.append((e[0],e[1],.3));n_+=1
    log('Gehwegenden abgesenkt',n_)
    DR=U(DR);log('Einfahrten m2',round(DR.area),'Absenkungen',len(low))
    # ---- Prioritaeten -> disjunkte Flaechen
    TR=L.get((GRAV,False),Polygon());TD=L.get((DIRT,False),Polygon());order=[   # (Klasse, Flaeche, gehoert zur Fahrbahn = liegt unter Bordsteinniveau)
        (ISLP,ISLP_),(ISLG,U([ISLG_,DISC])),*[(ISLP,g) for g in ring],
        (HWY,HW,1),(PAVE,U([PFU.difference(BU).intersection(U([PZ,P1,P2])),L.get((PAVE,True),Polygon()).intersection(CL)]),1),(PARKP,U([Polygon(p).buffer(0) for p in STELL]),1),
        (ASPH,U([P1,PA]),1),(PARKP,SSP,1),(PARKA,SSA,1),(WALK,SW),*[(q['k'],Polygon(q['p']).buffer(0).difference(BU)) for q in FL if q['k']!=WALK],
        (PARKP,U(pp)),(PAVE,L.get((PAVE,False))),(ASPH,U([P2,PN.difference(BU)])),(PARKA,U(pf)),(GRAV,TR),(GRAV,U(pg)),(DRIVE,DR),(FOOTA,fa),(DIRT,TD),(FOOTG,L.get((FOOTG,False)))]
    BEET=U([Polygon(q).buffer(0) for q in BELEGT['beet']['flaechen']]);CAR={id(x) for x in()};done=Polygon();R_=[];SEC=U([ribbon(c,(c['cl']==ASPH)&np.array([RD[j]['k']=='secondary' for j,_ in c['seg']])) for c in ch if c['k']=='secondary']).difference(U([RAB,UB]))
    order.insert(5,(ASPH,SEC.difference(PFU),1))
    HOF=[];HOFG=Polygon()
    if hof:                                                                     # Einfahrten und Hoefe je Grundstueck; die Garageneinfahrten von oben gehen darin auf
        HOF,HOFG=hof(dict(fest=U([g for k,g,*_ in order if k!=DRIVE and g is not None and not g.is_empty])));order.append((DRIVE,U([g for g,*_ in HOF])))
    for k,g,*cf in order:
        if g is None or g.is_empty:continue
        g=g.intersection(BOX).difference(done).difference(BEET)
        if k in(WALK,DRIVE,PARKA,PARKP,FOOTA,FOOTG,DIRT,GRAV,PAVE) :g=opening(g,.12)
        g=U([p for p in polys(g) if p.area>(1.2 if k not in(ISLP,) else .5)]).simplify(.015)
        if k not in(ISLP,ISLG):g=g.difference(done)
        R_.append((k,g,bool(cf)));done=U([done,g]).buffer(.004,join_style=2).buffer(-.004,join_style=2)
    # Uebrig gebliebene Ecken in der Fahrbahn (gerundete Parkbuchten, Splitter unter 1,2 m2): zu Asphalt. Sonst schaut dort das Gelaende durch, und der Randstein laeuft um die Luecke herum
    RE=U([p for p in polys(shapely.difference(CL.intersection(BOX).buffer(0),done.buffer(0),grid_size=.002)) if p.area>3e-4])
    if not RE.is_empty:R_.append((ASPH,RE,True));log('Luecken in der Fahrbahn zu',len(polys(RE)),'m2',round(RE.area,1))
    alt=altstadt(R_,bld,BU,BEET,log)
    if not alt.is_empty:R_.append((DRIVE,alt,False))
    if cache.get('B'):
        for k,g in luecken(R_,BU,BEET,HOF,town,cache['B'],S,log).items():
            if g.is_empty:continue
            R_.append((k,g,False))
            if k==WALK:SW=U([SW,g])
    sl=schlitze(R_,log)
    if sl is not None:R_.append((WALK,sl,False));SW=U([SW,sl])
    out={}
    for k,g,_ in R_:out.setdefault(k,[]).append(g)
    return dict(ch=ch,reg=R_,CL=CL,bue=BUE,SW=SW,HW=HW,low=np.array(list(low)+tief_furt(R_,UE)),isl=ISL,ring=RING,disc=ISG,hatch=hatch,osm=osm,jn=[(n,tuple(p),deg[n]) for n,p in jn],ndx=ndx,cor=dict(COR=COR,CORD=CORD,DECK=DECK,A8=A8,line=cu['p'],s=cu['s'],s0=s0,s1=s1,hw=hwU),park=[(g,'') for g in pf+pp+pg]+[(g,'ss') for g,_ in ps],P2=P2,hof=HOF,hofg=HOFG,pflaster=PF)
