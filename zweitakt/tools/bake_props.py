#!/usr/bin/env python3
"""KLEINKRAM-Platzierung: Laternen, Schilder, Zaeune, Moebel ... -> game/baked/props.bin + props.json
Braucht game/data/*, das Strassennetz des Boden-Moduls (tools/ground_net.py) und die Rohdaten ($ZT_RAW).
Aufruf: python3 tools/bake_props.py      (Probe daneben: ZT_PROPS_NACH=<ordner> python3 tools/bake_props.py)
Grundsatz: nichts wuerfeln, was es dort nicht gibt. Zaeune, Mauern, Becken, Spielgeraete kommen nur aus daten/ausstattung.json"""
import os,sys,json,math,pickle,random,collections,time
import numpy as np,cv2,shapely
from shapely import LineString,Polygon,Point,box,STRtree
from shapely.ops import unary_union
from scipy.spatial import cKDTree
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));sys.path.insert(0,R+'/tools')
S=os.environ.get('ZT_RAW','/tmp/claude-0/s/774785565310/scratchpad');G=R+'/game';AS=G+'/assets/models/kleinkram/';BK=G+'/baked'
W,H,X0,Y0=3072,4096,488400,5404700;CELL=32;T0=time.time();PI=math.pi
def log(*a):print(f'[{time.time()-T0:5.1f}s]',*a,flush=True)
m=json.load(open(G+'/data/map.json'));BM=json.load(open(G+'/data/buildings_meta.json'));N=np.array(m['nodes'],float);RD=m['roads']
import ground_net as gn;gn.gehweg_bits(RD,N)                    # Gehwege, die es laut Stadtplan nicht gibt
def netz():
    f=S+'/boden/net.pkl'
    if os.path.exists(f):return pickle.load(open(f,'rb'))
    c={};n=gn.build(m,BM,S,c);n['BU']=c['BU'];return n
net=netz();net['reg']=[(r[0],r[1]) for r in net['reg']];CH=net['ch'];CL=net['CL'];SW=net['SW'];HW=net['HW'];log('Netz',len(CH))
ATL=json.load(open(AS+'schilder.json'));Z,NAM=ATL['zeichen'],ATL['namen'];MOD=json.load(open(AS+'kleinkram.json'));AUS=json.load(open(R+'/daten/ausstattung.json'))   # nur Belegtes: Zaeune, Mauern, Becken, Spielgeraete, Leuchtentypen
f=S+'/boden/fields.npz'
if os.path.exists(f):_f=np.load(f);TT=_f['T'];FD=_f['D'] if 'D' in _f else None;_s,_o=1.,.5
else:TT=np.fromfile(G+'/data/height.r32',np.float32).reshape(2049,1537);FD=None;_s,_o=2.,0.
def hoehe(x,z):
    u=np.clip((np.asarray(x,float)+W/2)/_s-_o,0,TT.shape[1]-1.001);v=np.clip((np.asarray(z,float)+H/2)/_s-_o,0,TT.shape[0]-1.001);i=u.astype(int);j=v.astype(int);a=u-i;b=v-j
    return (TT[j,i]*(1-a)+TT[j,i+1]*a)*(1-b)+(TT[j+1,i]*(1-a)+TT[j+1,i+1]*a)*b
from ground_netz import Netz
BN=Netz(S+'/boden',T=TT,D=FD)
def stand(x,z):
    """Hoehe, auf der etwas wirklich steht (fertiges Bodennetz, auf GitHub immer da); ohne Netz das Hoehenraster"""
    return BN.hoehe(float(x),float(z),float(hoehe(x,z)))
# ------------------------------------------------------------ OSM-Zusatz (Schildrichtungen, Beleuchtung, Namen ...)
def osm():
    f=AS+'osm_extra.json'
    if os.path.exists(f):return json.load(open(f))
    src=open(f'{S}/tools/roads.py').read().split('E=json.load')[0].replace("OUT='","OUT_='");g={};exec(src,g);E=json.load(open(f'{S}/osm/osm.json'));K={x['id']:x for x in E if x['type']=='node'}
    def xz(n):e,no=g['utm'](n['lat'],n['lon']);return [round(e-X0-W/2,2),round(-(no-Y0-H/2),2)]
    P=[];L=[]
    keep=('highway','traffic_sign','amenity','barrier','man_made','tourism','information','historic','emergency','power','leisure','shop','vending','recycling_type','public_transport','railway','natural','board_type')
    drop=('source','note','created_by','addr:','wheelchair','website','phone','opening','contact','operator','fixme','check_date','survey','ref:','image','wikidata','wikipedia','description','inscription')
    for x in E:
        t=x.get('tags',{})
        if x['type']=='node' and any(k in t for k in keep):
            p=xz(x)
            if abs(p[0])<W/2 and abs(p[1])<H/2:P.append([*p,{k:v for k,v in t.items() if not k.startswith(drop)}])
        elif x['type']=='way' and t:
            q=[xz(K[i]) for i in x['nodes'] if i in K]
            if len(q)<2 or not any(abs(a)<W/2 and abs(b)<H/2 for a,b in q):continue
            if 'highway' in t and t.get('lit') in('yes','no'):L.append(['lit',t['lit'],q])
            elif t.get('barrier') in('fence','wall','retaining_wall','guard_rail') or t.get('amenity') in('shelter','bicycle_parking') or t.get('power')=='generator' or t.get('power')=='plant' or t.get('leisure') in('playground','pitch'):L.append([t.get('barrier') or t.get('amenity') or t.get('power') or t.get('leisure'),{k:v for k,v in t.items() if not k.startswith(drop) and k!='name'},q])
    for q in P:                                                   # Praxen tragen in OSM Namen echter Leute: neutral benennen
        t=q[2];n={'doctors':'Arztpraxis','dentist':'Zahnarztpraxis','veterinary':'Tierarztpraxis'}.get(t.get('amenity')) or ('Sanitätshaus' if t.get('shop')=='medical_supply' else 'Praxis' if 'healthcare' in t else None)
        if n and 'name' in t:t['name']=n
    o=dict(p=P,l=L);json.dump(o,open(f,'w'),ensure_ascii=False,separators=(',',':'));return o
OSM=osm();log('OSM-Punkte',len(OSM['p']),'Linien',len(OSM['l']))
# ------------------------------------------------------------ Belegungsraster 4 px/m
Q=4;ROAD,BLD,DRV,WALK,PARK,PROP,CAR,PATH=1,2,4,8,16,32,64,128;OCC=np.zeros((H*Q,W*Q),np.uint8)
def ring(c):return np.round((np.asarray(c)[:,:2]+[W/2,H/2])*Q*16-8).astype(np.int32).reshape(-1,1,2)
def geoms(g):return [p for q in getattr(g,'geoms',[g]) for p in getattr(q,'geoms',[q]) if p.geom_type=='Polygon' and not p.is_empty]
def paint(g,b):
    t=np.zeros_like(OCC)
    for p in geoms(g):cv2.fillPoly(t,[ring(p.exterior.coords)]+[ring(i.coords) for i in p.interiors],1,cv2.LINE_8,4)
    np.bitwise_or(OCC,t*np.uint8(b),out=OCC)
KL={1:ROAD,2:ROAD,3:ROAD,7:PARK,8:PARK,6:WALK,15:DRV,9:PATH,10:PATH,4:PATH,5:PATH,11:ROAD,12:ROAD}
grp=collections.defaultdict(list)
for k,g in net['reg']:
    if k in KL:grp[KL[k]].append(g)
grp[ROAD]+=[CL,HW,net['P2']]
for b,g in grp.items():
    for x in g:paint(x,b)
# Fahrgassen: jede befahrbare Strasse in voller Breite, auch ueber Hof- und Parkflaechen. Dort steht nie ein Pfosten
KERN=np.zeros((H*Q,W*Q),np.uint8)
for r in RD:
    if r['k'] in('secondary','tertiary','residential','unclassified','living_street','service','motorway_link','motorway','busway','track') and len(r['p'])>1:cv2.polylines(KERN,[ring(N[r['p']])],False,1,max(1,int(round(r['w']*Q))-1),cv2.LINE_8,4)
OCC|=KERN*np.uint8(ROAD)
def im_kern(M,r=.8):
    a,b,k=int((M[0]+W/2)*Q),int((M[1]+H/2)*Q),int(r*Q);return bool(cv2.erode(KERN[max(b-k,0):b+k+1,max(a-k,0):a+k+1],np.ones((2*k+1,2*k+1),np.uint8),borderValue=0)[min(k,b),min(k,a)])
paint(net['BU'],BLD)
# Laufweg der Fussgaenger (gleiche Linien wie tools/bake_life.py: 0,85 m neben der Fahrbahn, Mitte der Fusswege): Masten weichen ihm aus, wo daneben Platz ist
LAUF=np.zeros((H*Q,W*Q),np.uint8)
for r in RD:
    if len(r['p'])<2 or r.get('pr') or r['k'] not in('residential','secondary','tertiary','living_street','footway','path'):continue
    s_=r.get('s');s_=3 if s_ is None else s_;o_=r['w']/2+.85
    for o in([0.] if r['k'] in('footway','path') else [.8,-.8] if r['k']=='living_street' or r['w']<4.2 else [o_]*(s_&2>0)+[-o_]*(s_&1)):
        g=LineString(N[r['p']]);g=g.offset_curve(o) if o else g
        for q in getattr(g,'geoms',[g]):
            if len(q.coords)>1:cv2.polylines(LAUF,[ring(q.coords)],False,1,1,cv2.LINE_8,4)
def im_lauf(x,z,r=.33):
    a,b,k=int((x+W/2)*Q),int((z+H/2)*Q),int(math.ceil(r*Q));t=LAUF[max(b-k,0):b+k+1,max(a-k,0):a+k+1];j,i=np.nonzero(t);return bool(len(j) and (np.hypot((i+max(a-k,0)+.5)/Q-W/2-x,(j+max(b-k,0)+.5)/Q-H/2-z)<r).any())
def kasten(x,z,yaw,w,d,b=PROP):
    c,s=math.cos(yaw),math.sin(yaw);P=[(x+a*c+e*s,z-a*s+e*c) for a,e in((w/2,d/2),(-w/2,d/2),(-w/2,-d/2),(w/2,-d/2))];p=ring(np.array(P));mn=(p.min(0)[0]>>4)-1;mx=(p.max(0)[0]>>4)+2
    a,b0=max(mn[0],0),max(mn[1],0);w_=OCC[b0:mx[1]+1,a:mx[0]+1]
    if not w_.size:return
    t=np.zeros_like(w_);cv2.fillPoly(t,[p-np.array([a*16,b0*16])],1,cv2.LINE_8,4);w_|=t*np.uint8(b)
for c in m['cars']:kasten(c[0],c[1],c[2],1.9,4.5,CAR);kasten(c[0],c[1],c[2]+PI/2,1.9,4.5,CAR) if len(c)<3 else None
def frei(x,z,r,mask=ROAD|BLD|DRV|PROP|CAR):
    a,b,k=int((x+W/2)*Q),int((z+H/2)*Q),max(1,int(r*Q+.5))
    if a<k or b<k or a>=W*Q-k or b>=H*Q-k:return False
    return not (OCC[b-k:b+k+1,a-k:a+k+1]&mask).any()
def ist(x,z,mask):
    a,b=int((x+W/2)*Q),int((z+H/2)*Q);return 0<=a<W*Q and 0<=b<H*Q and bool(OCC[b,a]&mask)
def linie_frei(a,b,mask,r=.12):
    n=max(2,int(math.dist(a,b)/.3));return all(frei(a[0]+(b[0]-a[0])*i/n,a[1]+(b[1]-a[1])*i/n,r,mask) for i in range(n+1))
log('Raster');rnd=random.Random(71206)
# ------------------------------------------------------------ Ausgabe
INST=collections.defaultdict(list);GID=[0];LICHT=[];AMP=[]
def gid():GID[0]+=1;return GID[0]
yawf=lambda fx,fz:math.atan2(-fx,-fz)      # Drehung, damit Vorderseite (-Z) nach (fx,fz) zeigt
def lin(h):return tuple(((c/255+.055)/1.055)**2.4 if c>10 else c/255/12.92 for c in(int(h[1:3],16),int(h[3:5],16),int(h[5:7],16)))
# Grundstuecke der Wahrzeichen (docs/ARCHITEKTUR.md, "Freiflaechen"): dort steht nichts aus diesem Modul
try:import freiflaechen as _ff;WZF=_ff.flaeche().buffer(.3);shapely.prepare(WZF)
except ImportError:WZF=Polygon()
if not WZF.is_empty:paint(WZF,BLD);log('Freiflaechen m2',round(WZF.area))
NWZ=collections.Counter()
def gesperrt(t,x,z,yaw):
    if WZF.is_empty:return False
    e=1.2 if t.startswith(('zaun','mauer','gabione','gartentor','planke','bauzaun')) else 0.
    return any(shapely.contains_xy(WZF,x+math.cos(yaw)*a,z-math.sin(yaw)*a) for a in((-e,0,e) if e else (0,)))
def put(t,x,z,yaw,y=0.,s=(1,1,1),cu=(0,0,0,0),g=None,shear=0.,basis=None,roll=0.,pitch=0.,h=None,slope=None):
    """basis = Bezugspunkt fuer Hoehe und Zelle; shear = Steigung entlang lokaler X-Achse"""
    if t not in MOD:raise KeyError(t)
    if isinstance(s,(int,float)):s=(s,s,s)
    bx,bz=basis or (x,z)
    if abs(bx)>W/2-1 or abs(bz)>H/2-1:return None
    if gesperrt(t,x,z,yaw):NWZ[t]+=1;return None
    c,q=math.cos(yaw),math.sin(yaw);X=np.array([c,shear,-q]);Y=np.array([0,1.,0]);ZZ=np.array([q,0,c])
    if MOD[t]['art']=='lose' and h is None:           # lose Teile stehen auf dem Hang, nicht im Lot
        e=.45;Y=np.array([hoehe(x-e,z)-hoehe(x+e,z),2*e,hoehe(x,z-e)-hoehe(x,z+e)],float);Y/=np.linalg.norm(Y)
        k_=np.hypot(Y[0],Y[2])                        # hoechstens 5 Grad Neigung (Kanten am Haus und Bordstein nicht mitnehmen)
        if k_>.087:Y=np.array([Y[0]*.087/k_,1.,Y[2]*.087/k_]);Y/=np.linalg.norm(Y)
        X=X-Y*(X@Y);X/=np.linalg.norm(X);ZZ=np.cross(X,Y)
    if roll or pitch:
        cr,sr,cp,sp=math.cos(roll),math.sin(roll),math.cos(pitch),math.sin(pitch);X,Y=X*cr+Y*sr,Y*cr-X*sr;Y,ZZ=Y*cp+ZZ*sp,ZZ*cp-Y*sp
    X,Y,ZZ=X*s[0],Y*s[1],ZZ*s[2];gy=stand(bx,bz) if h is None else h;g=gid() if g is None else g
    INST[t].append((X[0],Y[0],ZZ[0],x,X[1],Y[1],ZZ[1],gy+y,X[2],Y[2],ZZ[2],z,*cu,bx,bz,gy,g));return g
def rand_weg(x,z,h,ab=.45,start=0.,maxi=14.,mask=ROAD|DRV):
    """von der Fahrbahnmitte nach rechts (Fahrtrichtung h) bis neben die Fahrbahn"""
    r=(-h[1],h[0]);d=start
    while d<maxi:
        if frei(x+r[0]*d,z+r[1]*d,.12,ROAD|BLD):break
        d+=.2
    else:return None
    if ab<=.8 and ist(x+r[0]*(d+.3),z+r[1]*(d+.3),WALK):          # schmaler Gehweg: Pfosten an die Hinterkante statt in die Mitte
        e=d
        while e<d+3 and ist(x+r[0]*e,z+r[1]*e,WALK):e+=.1
        for u in(.22,-.05):
            if e-d<2.6 and frei(x+r[0]*(e+u),z+r[1]*(e+u),.1,ROAD|BLD|DRV|PROP|PARK):return x+r[0]*(e+u),z+r[1]*(e+u)
    if ab<=.8:ab=next((a for a in(ab,.3,.95,1.2) if not im_lauf(x+r[0]*(d+a),z+r[1]*(d+a)) and (a==ab or frei(x+r[0]*(d+a),z+r[1]*(d+a),.15,ROAD|BLD|DRV|PROP|PARK))),ab)
    d+=ab;return x+r[0]*d,z+r[1]*d
def schild(x,z,face,namen,unten=2.05,skal=1.,g=None,kopf=.12,doppel=None,rueck=None):
    """face = Richtung, in die das Schild zeigt. namen von oben nach unten. doppel = Pfostenabstand fuer 2 Pfosten. rueck = Liste Rueckseite"""
    g=gid() if g is None else g;fl=math.hypot(*face);fx,fz=face[0]/fl,face[1]/fl;yaw=yawf(fx,fz);hs=[Z[n][5]*skal for n in namen];y=unten;pos=[]
    for n,h in zip(namen[::-1],hs[::-1]):pos.append((n,y+h/2));y+=h+.03
    top=y-.03+.05;rx,rz=math.cos(yaw),-math.sin(yaw)
    for o in((0,) if not doppel else(-doppel/2,doppel/2)):put('rohr',x+rx*o,z+rz*o,yaw,s=(1,top,1),g=g,basis=(x,z))
    dick=.036
    for lst,sg in((pos,1),(rueck or [],-1)):
        for it in lst:
            n,yy=it if isinstance(it,tuple) else (it,pos[0][1]);a=Z[n];b,h=a[4]*skal,a[5]*skal;yw=yaw if sg>0 else yaw+PI
            put('schild_'+a[6],x+fx*dick*sg,z+fz*dick*sg,yw,y=yy,s=(b,h,1),cu=a[:4],g=g,basis=(x,z))
            if sg>0:
                for o in((0,) if not doppel else(-doppel/2,doppel/2)):put('schelle',x+rx*o,z+rz*o,yaw,y=yy,g=g,basis=(x,z))
    kasten(x,z,yaw,.5,.5);return g
def kette_bei(x,z,klassen=None,maxd=12.):
    b=None
    for ci,c in enumerate(CH):
        if klassen and c['k'] not in klassen:continue
        d=np.hypot(c['p'][:,0]-x,c['p'][:,1]-z);i=int(d.argmin())
        if d[i]<maxd and (b is None or d[i]<b[0]):b=(d[i],ci,i)
    return b
def tang(c,i):
    p=c['p'];a,b=p[max(i-1,0)],p[min(i+1,len(p)-1)];d=b-a;return d/max(np.hypot(*d),1e-6)
# ============================================================ 1 Laternen
def nah_index(pts,r):
    return cKDTree(np.array(pts)) if len(pts) else None
LQ=[];LV=[]
for a,b,q in OSM['l']:
    if a!='lit':continue
    q=np.array(q);n=np.maximum(1,(np.hypot(*np.diff(q,axis=0).T)/3).astype(int))
    for i in range(len(q)-1):
        for t in range(n[i]+1):LQ.append(q[i]+(q[i+1]-q[i])*t/n[i]);LV.append(b=='yes')
LT=cKDTree(np.array(LQ));LV=np.array(LV)
ALT=Polygon([(-120,790),(-10,780),(60,880),(75,1000),(40,1060),(-80,1040),(-130,930)])
def beleuchtet(p,k,town):
    d,i=LT.query(p)
    if d<3.5:return bool(LV[i])
    return bool(town) and k in('secondary','tertiary','residential','living_street','unclassified')
LAMP=[];KUGEL=[Polygon(p) for p in AUS['leuchten']['kugel']]      # Markt und Schlosshof: Doppelkugeln
def lampe_ok(x,z,mind):
    return all((x-a)**2+(z-b)**2>mind*mind for a,b in LAMP[-400:]) and (len(LAMP)<400 or cKDTree(np.array(LAMP)).query((x,z))[0]>mind)
def laterne(t,x,z,yaw,g=None):
    put(t,x,z,yaw,g=g);LAMP.append((x,z));kasten(x,z,0,.5,.5)
def baumstaemme():
    """Staemme aus bake_nature.py (falls schon gebacken) freihalten: keine Laterne, kein Zaun im Baum"""
    f=BK+'/natur/staemme.bin'
    if not os.path.exists(f):log('Baumstaemme: noch nicht gebacken');return
    B=np.fromfile(f,np.float32)[96*128+1:].reshape(-1,4)
    for x,_,z,r in B:
        if abs(x)<W/2-2 and abs(z)<H/2-2:kasten(x,z,0,2*max(r,.15),2*max(r,.15))
    log('Baumstaemme',len(B))
baumstaemme()
for _a,_h,_P in AUS['linien']:                               # belegte Zaeune, Mauern und Hecken freihalten: kein Mast darin
    for u in np.arange(0,LineString(_P).length,.8):_q=LineString(_P).interpolate(u);kasten(_q.x,_q.y,0,.5,.5)
def laternen():
    order=sorted(range(len(CH)),key=lambda i:-gn.RANK[CH[i]['k']]);n=collections.Counter()
    for ci in order:
        c=CH[ci];k=c['k'];p,s=c['p'],c['s']
        if k in('motorway','motorway_link','track') or s[-1]<16:continue
        fuss=k in('footway','path','steps','service','busway');nm=[RD[j].get('n') for j,_ in c['seg']]
        typ='lamp_glocke' if any(a in AUS['leuchten']['glocke'] for a in nm) else 'lamp_peitsche' if k=='secondary' or (k in('tertiary','unclassified') and c['w'].mean()>5.4) else 'lamp_led';step=dict(lamp_glocke=28,lamp_peitsche=34,lamp_led=30)[typ]
        q=random.Random(ci);side=1;best=None      # ohne Gehweg: rechte Seite
        for sd in(1,-1):
            w=0
            for u in np.arange(4,s[-1],8):
                i=int(np.searchsorted(s,u));i=min(i,len(p)-1);t=tang(c,i);nn=np.array([-t[1],t[0]])*sd;o=p[i]+nn*(c['w'][i]/2+1.);w+=ist(o[0],o[1],WALK)
            if best is None or w>best[0]:best=(w,sd)
        if best[0]>0:side=best[1]
        u=q.uniform(7,13);alt_=0
        while u<s[-1]-5:
            ok=False
            for du in(0,2.5,-2.5,5,-5,7.5):
                v=u+du
                if v<4 or v>s[-1]-4:continue
                i=min(int(np.searchsorted(s,v)),len(p)-1)
                if not beleuchtet(p[i],k,c['town'][i]) or c['br'][min(i,len(c['br'])-1)] or c['tu'][min(i,len(c['tu'])-1)]:continue
                t=tang(c,i)
                for sd in((side,-side) if not(typ=='lamp_peitsche' and alt_%2 and c['w'][i]>7.5) else(-side,side)):
                    nn=np.array([-t[1],t[0]])*sd;hw=c['w'][i]/2;d=hw+.15
                    while d<hw+4 and ist(*(p[i]+nn*d),ROAD|PARK):d+=.15
                    d0=d
                    while d<d0+2.6 and ist(*(p[i]+nn*d),WALK):d+=.15
                    A_=(d0+.45-d,) if d>d0+2.55 else (.20,-.05,-.28) if d>d0+.4 else (.45,);B_=(d0+.25-d,d0+1.5-d,.2) if d>d0+2.55 else (.4,.6) if d>d0+.4 else (.3,.6)      # Hinterkante des Gehwegs, moeglichst neben der Lauflinie
                    x,z=next((q for w,l in((A_+B_,1),(A_,0)) for q in(p[i]+nn*(d+a) for a in w) if frei(*q,.2,ROAD|BLD|DRV|CAR|PROP|PARK) and not(l and im_lauf(*q))),(None,None))
                    if x is not None and lampe_ok(x,z,step*.62):
                        ty_='lamp_kugel2' if any(g.contains(Point(x,z)) for g in KUGEL) else typ;laterne(ty_,round(x,2),round(z,2),yawf(-nn[0],-nn[1]));n[ty_]+=1;ok=True;break
                if ok:break
            u+=step*(1 if ok else .35);alt_+=1
    # Parkplaetze
    for a,P in m['areas']:
        if a!='P':continue
        g=Polygon(P).buffer(0)
        if g.area<900 or g.is_empty:continue
        e=g.buffer(1.2).exterior if g.buffer(1.2).geom_type=='Polygon' else None
        if e is None:continue
        for u in np.arange(6,e.length,27.):
            q=e.interpolate(u);b=g.centroid
            if frei(q.x,q.y,.3) and lampe_ok(q.x,q.y,19):laterne('lamp_led',round(q.x,2),round(q.y,2),yawf(b.x-q.x,b.y-q.y));n['parkplatz']+=1
    log('Laternen',dict(n))
for _t,_x,_z,_a,_b,_h in AUS.get('masten',{}).get('liste',[]):put(_t,_x,_z,yawf(_a,_b),s=(1,_h/MOD[_t]['aabb'][4],1));LAMP.append((_x,_z));kasten(_x,_z,0,.5,.5)       # Laternen laut Foto zuerst, gerechnete halten Abstand
laternen()
# ============================================================ 2 Schilder
HEAD=lambda deg:(math.sin(math.radians(deg)),-math.cos(math.radians(deg)))
KFZ=('secondary','tertiary','residential','unclassified','living_street','service','motorway_link','motorway','busway','track')
def an_strasse(x,z,face,namen,ab=.45,**k):
    b=kette_bei(x,z,KFZ)
    if b is None:q=(x,z)
    else:
        c=CH[b[1]];t=tang(c,b[2]);t=t if t@np.array([-face[0],-face[1]])>0 else -t;q=None
        for du in(0,1.5,-1.5,3,-3,5):
            q=rand_weg(*(c['p'][b[2]]+t*du),t,ab)
            if q and frei(*q,.18,ROAD|BLD|DRV|PROP):break
        if q is None:return None
    return schild(*q,face,namen,**k)
SCHON=[]
def signs():
    n=collections.Counter()
    # Schilder mit bekannter Richtung aus OSM
    for x,z,t in OSM['p']:
        ts=t.get('traffic_sign','');hw=t.get('highway','');d=t.get('direction') or t.get('traffic_sign:direction')
        try:d=float(d)
        except:d={'forward':None,'backward':None}.get(d,None)
        c=[]
        if hw=='give_way' or '205' in ts:c=['205']
        if hw=='stop' or '206' in ts:c=['206']
        for a,b in(('274-50','50'),('274-70','70'),('274-100','100'),('274.1','zone30'),('274.2','zone30e'),('306','306'),('222','222'),('250','250'),('260','260'),('239','239'),('240','240'),('237','237'),('267','267'),('220','220'),('357','357'),('325.1','325'),('283','283'),('286','286'),('314','p')):
            if a in ts and b not in c:c.append(b)
        if 'maxspeed' in ts and t.get('maxspeed') in Z:c.append(t['maxspeed'])
        if '260' in c or '250' in c:
            if '1026-36' in ts or '1026-38' in ts:c.append('z_landw')
            elif '1020-30' in ts:c.append('z_anl')
        if not c:continue
        if d is None:
            b=kette_bei(x,z,KFZ)
            if b is None:continue
            tg=tang(CH[b[1]],b[2]);j=min(((abs(x-a[0])+abs(z-a[1]),k) for k,a in [(q[0],q[1]) for q in net['jn']]),default=(99,0)) if 0 else None
            f_=(-tg[0],-tg[1]) if t.get('direction')!='backward' else tuple(tg)
        else:f_=HEAD(d)
        if an_strasse(x,z,f_,c):n['osm']+=1;SCHON.append((x,z))
    st=lambda:cKDTree(np.array(SCHON)) if SCHON else None
    # Knoten mit Klassen/Tempo
    inc=collections.defaultdict(list)
    for ri,r in enumerate(RD):
        if r['k'] not in KFZ:continue
        for i,q in enumerate(r['p']):
            if i>0:inc[q].append((ri,i,-1))
            if i<len(r['p'])-1:inc[q].append((ri,i,1))
    def weg(ri,i,di,L):
        """Punkt L m entlang, Richtung vom Knoten weg"""
        p=RD[ri]['p'];a=N[p[i]];k=i
        while 0<=k+di<len(p):
            b=N[p[k+di]];l=np.hypot(*(b-a))
            if l>=L:return a+(b-a)*L/l,(b-a)/max(l,1e-6)
            L-=l;a=b;k+=di
        return None
    for nd,I in inc.items():
        x,z=N[nd]
        if len(I)<3:continue
        ks=[RD[r]['k'] for r,_,_ in I];vs=[RD[r].get('v') for r,_,_ in I];gr=[a for a in I if RD[a[0]]['k'] in('secondary','tertiary')];kl=[a for a in I if RD[a[0]]['k'] in('residential','living_street','unclassified')]
        if not gr or not kl or RD[gr[0][0]].get('j'):continue
        for ri,i,di in kl:
            v=RD[ri].get('v');w=RD[gr[0][0]]['w']/2
            q=weg(ri,i,di,w+7.)
            if q is None:continue
            (px,pz),h=q
            if v==30:
                e=rand_weg(px,pz,h,.4)
                if e and frei(*e,.2):schild(*e,(-h[0],-h[1]),['zone30']);n['zone30']+=1
                e=rand_weg(px,pz,-h,.4)
                if e and frei(*e,.2):schild(*e,tuple(h),['zone30e']);n['zone30e']+=1
            if not SCHON or st().query((x,z))[0]>22:
                q=weg(ri,i,di,w+2.6);(px,pz),h=q;e=rand_weg(px,pz,-h,.4)
                if e and frei(*e,.2,ROAD|BLD|PROP):schild(*e,tuple(h),['205']);n['205']+=1
        SCHON.append((x,z))
    # Tempowechsel auf durchgehenden Strassen
    for nd,I in inc.items():
        if len(I)!=2 or RD[I[0][0]]['k'] not in('secondary','tertiary'):continue
        a,b=RD[I[0][0]].get('v'),RD[I[1][0]].get('v')
        if a==b or not a or not b or (SCHON and st().query(N[nd])[0]<30):continue
        for (ri,i,di),v in((I[0],a),(I[1],b)):
            q=weg(ri,i,di,4.)
            if q is None or str(v) not in Z:continue
            (px,pz),h=q;e=rand_weg(px,pz,h,.6)
            if e and frei(*e,.2):schild(*e,(-h[0],-h[1]),[str(v)]);n['tempo']+=1
        SCHON.append(tuple(N[nd]))
    # Zebrastreifen
    for x,z,t in OSM['p']:
        if t.get('highway')=='crossing' and (t.get('crossing') in('zebra','marked','uncontrolled') or t.get('crossing:markings')=='zebra' or t.get('crossing_ref')=='zebra'):
            b=kette_bei(x,z,KFZ,6)
            if b is None:continue
            h=tang(CH[b[1]],b[2])
            for sg in(1,-1):
                for du in(2.2,3.2,1.4,4.2,5.2):
                    e=next((q for q in(rand_weg(x-h[0]*sg*du,z-h[1]*sg*du,h*sg,ab) for ab in(.4,.25,.8,1.3)) if q and frei(*q,.12,ROAD|BLD|PROP)),None)
                    if e:schild(*e,tuple(-h*sg),['350'],rueck=['350']);n['zebra']+=1;break
                else:print('      Zebra ohne Platz',x,z,sg)
                if sg<0 or not e or not any(math.dist((x,z),a)<4 for a in AUS['zebra_ausleger']):continue
                q=next((q for q in(rand_weg(x-h[0]*du,z-h[1]*du,h,.7) for du in(3.2,4.,5.,6.,1.)) if q and frei(*q,.2,ROAD|BLD|DRV|PROP)),None)      # Schild haengt am Ausleger ueber der Fahrbahn
                if q is None:print('      Ausleger ohne Platz',x,z);continue
                g=gid();yaw=yawf(-h[0],-h[1]);rx,rz=math.cos(yaw),-math.sin(yaw);a=Z['350'];put('ampelausleger',*q,yaw,g=g,s=(.9,.9,.9));kasten(*q,0,.6,.6);n['ausleger']+=1
                for f in(1,-1):put('schild_'+a[6],q[0]-rx*3.8-h[0]*.07*f,q[1]-rz*3.8-h[1]*.07*f,yaw if f>0 else yaw+PI,y=4.88,s=(a[4]*1.2,a[5]*1.2,1),cu=a[:4],g=g,basis=q)
    # Kreisel: 205+215 an jeder Zufahrt. Rote Richtungstafeln gibt es hier nicht: auf keinem der Strassenfotos (Kreisel Nord, Edeka, Lidl, August 2020) steht eine
    for nd,I in inc.items():
        J=[a for a in I if RD[a[0]].get('j')];K=[a for a in I if not RD[a[0]].get('j') and RD[a[0]]['k'] in('secondary','tertiary','residential','unclassified')]
        if not J or not K:continue
        for ri,i,di in K:
            o=RD[ri].get('o',0)
            if o and o*di>0:continue
            q=weg(ri,i,di,RD[J[0][0]]['w']/2+3.2)
            if q is None:continue
            (px,pz),h=q;e=rand_weg(px,pz,-h,.45)
            if e and frei(*e,.2):schild(*e,tuple(h),['215','205']);n['215']+=1
    log('Schilder',dict(n))
def ortstafeln():
    # x,z, Richtung in die die Vorderseite zeigt (= Verkehr, der ankommt), Rueckseite
    for x,z,d,b in((-86.5,-42.8,104,'Mönsheim'),(-146.3,244,8,'Mönsheim'),(-260.3,330.2,275,'Friolzheim'),(-247.1,1282.4,190,'Hausen'),(-672,452,232,'Friolzheim'),(648,846,95,'Perouse')):
        k=kette_bei(x,z,('secondary','tertiary','residential','unclassified'),40);c=CH[k[1]];t=tang(c,k[2]);f=np.array(HEAD(d));t=t if t@-f>0 else -t
        for du in(0,2,-2,4,-4,7,-7,10):
            q=rand_weg(*(c['p'][k[2]]+t*du),t,.95)
            if q and frei(*q,.6,ROAD|BLD|DRV|PROP|PARK):break
        schild(*q,tuple(-t),['ort'],unten=1.25 if d!=275 else 2.0,doppel=.95,rueck=['orte_'+b]);print('      Ortstafel',b,[round(float(v),1) for v in q],flush=True);ORT.append((*q,*t,b))
        q2=rand_weg(*(c['p'][k[2]]+t*9),t,.6)
        if b in('Mönsheim','Hausen') and q2 and frei(*q2,.3):schild(*q2,tuple(-t),['50'])
ORT=[]
def strassennamen():
    inc=collections.defaultdict(list);n=0
    for ri,r in enumerate(RD):
        if not r.get('n') or r['n'] not in NAM or r['k'] in('motorway','motorway_link'):continue
        for i,q in enumerate(r['p']):
            if i>0:inc[q].append((ri,i,-1))
            if i<len(r['p'])-1:inc[q].append((ri,i,1))
    da=[]
    for nd,I in sorted(inc.items(),key=lambda a:-len(a[1])):
        nm=collections.OrderedDict()
        for a in I:nm.setdefault(RD[a[0]]['n'],[]).append(a)
        if len(nm)<2:continue
        x,z=N[nd]
        if any((x-a)**2+(z-b)**2<18**2 and c==set(nm) for a,b,c in da):continue
        D=[]
        for ri,i,di in I:
            p=RD[ri]['p'];q=N[p[i+di]];v=q-N[nd];l=np.hypot(*v);D.append((v/l if l>0 else v,RD[ri]['w']/2,RD[ri]['n']))
        D.sort(key=lambda a:math.atan2(a[0][1],a[0][0]));pl=[]
        for a,b in zip(D,D[1:]+D[:1]):
            if a[2]==b[2]:continue
            w=(math.atan2(b[0][1],b[0][0])-math.atan2(a[0][1],a[0][0]))%(2*PI)
            if not .5<w<2.9:continue
            for e in(1.0,1.6,2.4,3.4,4.6):
                A=np.array([a[0],b[0]]).T
                try:k=np.array([a[0]*(b[1]+e)/abs(math.sin(w)),b[0]*(a[1]+e)/abs(math.sin(w))]).sum(0)
                except Exception:break
                q=(x+k[0],z+k[1])
                if math.hypot(*k)<16 and frei(*q,.25,ROAD|BLD|DRV|PROP|PARK):pl.append((e+abs(w-PI/2),q,a,b));break
        pl.sort(key=lambda a:a[0])
        for _,q,a,b in pl[:2 if len(D)>3 and len(pl)>2 else 1]:
            g=gid();y=2.35;put('rohr',*q,0.,s=(1,2.78,1),g=g)
            for k_,(d,_,nam) in enumerate((a,b)):
                u=NAM[nam];
                # Tafel laeuft vom Pfosten weg entlang der Strasse
                yw=math.atan2(-d[1],d[0]);put('namensschild',*q,yw,y=y+k_*.2,s=(u[4],u[5],1),cu=u[:4],g=g)
            kasten(*q,0,.4,.4);n+=1
        da.append((x,z,set(nm)))
    log('Strassennamen',n)
# ============================================================ 3 Autobahn, Wegweiser
def grosstafel(x,z,face,name,unten,pf=2,h=None,trag=True):
    a=Z[name];g=gid();fl=math.hypot(*face);f_=(face[0]/fl,face[1]/fl);yaw=yawf(*f_);rx_,rz_=math.cos(yaw),-math.sin(yaw);hh=unten+a[5]
    if trag:
        for i in range(pf):o=(i/(pf-1)-.5)*a[4]*.62;put('traeger',x+rx_*o,z+rz_*o,yaw,s=(1.2,hh-.05,1.2),g=g,basis=(x,z),h=h)
        kasten(x,z,yaw,a[4],.4)
    put('schild_rect',x+f_[0]*.03,z+f_[1]*.03,yaw,y=unten+a[5]/2,s=(a[4],a[5],1.6),cu=a[:4],g=g,basis=(x,z),h=h);return g
def autobahn():
    n=collections.Counter();MW=[c for c in CH if c['k']=='motorway' and c['s'][-1]>300]
    LK=[c for c in CH if c['k']=='motorway_link']
    for c in MW:
        j,rev=c['seg'][0];o=RD[j].get('o',1);d=c['p'][-1]-c['p'][0];fwd=(o>=0)!=bool(rev);p=c['p'] if fwd else c['p'][::-1];w=c['w'] if fwd else c['w'][::-1];s=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))];d=p[-1]-p[0];ka=d[0]<0
        at=lambda u:(np.array([np.interp(u,s,p[:,0]),np.interp(u,s,p[:,1])]),(lambda v:v/np.hypot(*v))(np.array([np.interp(u+2,s,p[:,0])-np.interp(u-2,s,p[:,0]),np.interp(u+2,s,p[:,1])-np.interp(u-2,s,p[:,1])])),float(np.interp(u,s,w)))
        ex=[];en=[]
        for l in LK:
            for e in(0,-1):
                dd=np.hypot(*(p-l['p'][e]).T);i=int(dd.argmin())
                if dd[i]<9:
                    jl,rl=l['seg'][0];ol=RD[jl].get('o',1);lf=(ol>=0)!=bool(rl);start=(e==0)==lf;q=l['p'][min(12,len(l['p'])-1)] if e==0 else l['p'][max(-13,-len(l['p']))];r=np.array([-(p[min(i+1,len(p)-1)]-p[i-1])[1],(p[min(i+1,len(p)-1)]-p[i-1])[0]])
                    if (q-p[i])@r>0:(ex if start else en).append(s[i])
        print('      A8','Karlsruhe' if ka else 'Stuttgart','Laenge',round(s[-1]),'Ausfahrt',[round(v) for v in ex],'Einfahrt',[round(v) for v in en],flush=True);k='ka' if ka else 's'
        def seite(u,ab):
            P,h,b=at(u);r=np.array([-h[1],h[0]]);d_=b/2+.1
            while d_<b/2+9 and ist(*(P+r*d_),ROAD):d_+=.25
            return P+r*(d_+ab),h
        if ex:
            e0=min(ex) if not ka else min(ex)
            for du,nm,un,pf in((1000,'a_ank',1.8,2),(500,'a_vor_'+k,1.6,3),(300,'bk3',.9,2),(200,'bk2',.9,2),(100,'bk1',.9,2),(-14,'ausfahrt',1.5,2)):
                u=e0-du
                if u<8 and nm in('a_ank','a_vor_'+k):u=max(u,12) if u>-420 else -1
                if u<8:continue
                q,h=seite(u,2.6 if nm[0]=='a' else 1.1);grosstafel(*q,tuple(-h),nm,un,pf);n[nm]+=1
        for u in np.arange(20,s[-1],50.):
            q,h=seite(u,.7);
            if frei(*q,.1,ROAD|PROP):put('leitpfosten',*q,yawf(*-h));n['leit']+=1
        if en:
            for u in(max(en)+160,):
                if u<s[-1]-20:q,h=seite(u,1.6);schild(*q,tuple(-h),['120'],unten=1.7,skal=1.35);n['120']+=1
    # Schilderbruecken aus den Kartendaten
    for a,h_,P in m['lines']:
        if a!='gantry':continue
        P=np.array(P);A,B=P[0],P[-1];mid=(A+B)/2;b=None
        for c in MW:
            d=np.hypot(*(c['p']-mid).T);i=int(d.argmin())
            if b is None or d[i]<b[0]:b=(d[i],c,i)
        c=b[1];j,rev=c['seg'][min(b[2],len(c['seg'])-1)];fwd=(RD[j].get('o',1)>=0)!=bool(rev);t=tang(c,b[2]);t=t if fwd else -t;ka=t[0]<0;nn=np.array([-t[1],t[0]]);off=(mid-c['p'][b[2]])@nn;C=c['p'][b[2]];hw=c['w'][b[2]]/2;h0=float(hoehe(*C));g=gid();e0,e1=-hw-1.6,hw+3.2
        while e1<hw+8 and ist(*(C+nn*(e1-.6)),ROAD):e1+=.25
        # Stiele neben die Fahrbahn; ist der Mittelstreifen zu schmal, spannt die Bruecke ueber beide Richtungen
        drin=lambda e:SPUR.abstand([Point(C+nn*e).buffer(.45)],1.)[0]<.2
        for _ in range(100):
            if not drin(e0):break
            e0-=.25
        for _ in range(100):
            if not drin(e1):break
            e1+=.25
        yaw=yawf(-t[0],-t[1]);L=e1-e0;k_=int(round(L))
        for e in(e0,e1):q=C+nn*e;put('gantry_stiel',*q,yaw,h=h0-.1,g=g,s=(1,1.05,1))
        for i in range(k_):q=C+nn*(e0+(i+.5)*L/k_);put('gantry_traverse',*q,yaw,y=7.25,s=(L/k_,1,1),h=h0,g=g,basis=tuple(C))
        k='ka' if ka else 's';vor=0
        for nm,o in(('b_'+k,-hw*.36),('b_ab_'+k,hw*.62)):a_=Z[nm];q=C+nn*o-t*.52;put('schild_rect',*q,yaw,y=7.25,s=(a_[4],a_[5],1.6),cu=a_[:4],g=g,basis=tuple(C),h=h0)
        n['bruecke']+=1
    # Kilometertafeln, Notrufsaeulen
    for x,z,km in((1523.2,-1238,'225,0'),(1527.8,-1252.4,'225,0'),(1085.9,-1448.5,'225,5'),(1080.2,-1434,'225,5'),(632.4,-1648,'226,0'),(626.1,-1633.6,'226,0'),(106.4,-1869.1,'226,5'),(114.2,-1882.7,'226,5')):
        b=kette_bei(x,z,('motorway',),60)
        if b is None:continue
        C=CH[b[1]]['p'][b[2]];v=np.array([x,z])-C;v/=np.hypot(*v);d=CH[b[1]]['w'][b[2]]/2
        while d<30 and not frei(*(C+v*d),.3,ROAD):d+=.25
        if im_kern(C+v*(d+.5),0.):continue
        schild(*(C+v*(d+.5)),(.4,.9) if hash((x,z))%2 else(-.4,-.9),['km'+km],unten=1.1)
    for x,z in((618.2,-1625),(646.1,-1653.9)):b=kette_bei(x,z,('motorway',),40);v=CH[b[1]]['p'][b[2]]-[x,z];put('notruf',x,z,yawf(*v))
    # Wegweiser auf den Zubringern
    def tafel_an(x,z,face,nm,un=1.6,ab=2.2,pf=2):
        b=kette_bei(x,z,('secondary','tertiary','motorway_link','residential'),30);c=CH[b[1]];t=tang(c,b[2]);t=t if t@np.array([-face[0],-face[1]])>0 else -t
        for du in(0,3,-3,6,-6,10,-10,15):
            q=rand_weg(*(c['p'][b[2]]+t*du),t,ab)
            if q and frei(*q,1.1,ROAD|BLD|DRV|PROP):grosstafel(*q,tuple(-t),nm,un,pf);n[nm]+=1;print('      Tafel',nm,[round(float(v),1) for v in q]);return
        print('      kein Platz fuer',nm)
    tafel_an(395,-1490,(-.2,.98),'vw_nord');tafel_an(528,-1880,(0,-1),'vw_sued')
    for (cx,cz),ra in net['disc']:
        if math.dist((cx,cz),(-162,313))<60:tafel_an(-158,390,(0,1),'vw_kreisel');
        if math.dist((cx,cz),(-693,438))<80:tafel_an(-512.4,563.6,(.8,.6),'vw_west')      # steht laut Foto M52 (Fussverkehrskonzept 09/2025) gleich hinter der Einmuendung Jahnstrasse, rechts der Fahrbahn
    def pfeile(x,z,face,L,un=1.7,ra=.5):
        for r in(0,1,1.8,2.6,3.6,5):
            for a in range(0,360,45):
                q=(x+math.cos(math.radians(a))*r,z+math.sin(math.radians(a))*r)
                if frei(*q,ra,ROAD|BLD|DRV|PROP):schild(*q,face,L,unten=un,doppel=.9);n['pfeile']+=1;return
        print('      kein Platz fuer Pfeile',x,z,L)
    pfeile(426,-1570.25,(-.35,.93),['a8_Stuttgart_r'],2.2,.25);pfeile(446,-1622,(.4,-.9),['a8_Stuttgart_l']);pfeile(520,-1772,(-.35,.93),['a8_Karlsruhe_r']);pfeile(497,-1812,(.35,-.93),['a8_Karlsruhe_l'])
    pfeile(411,-1606,(1,.2),['w_Mönsheim4_r','w_Heimsheim3_l','w_Weil der Stadt9_l'],1.4);pfeile(492,-1786,(1,.3),['w_Mönsheim4_r','w_Friolzheim4_r','w_Heimsheim3_l'],1.4)
    log('Autobahn/Wegweiser',dict(n))
def ampeln():
    P=[(p[1],p[2]) for p in m['pts'] if p[0]=='traffic_signals'];OD={(round(x,1),round(z,1)):t for x,z,t in OSM['p'] if t.get('highway')=='traffic_signals'}
    for x,z in P:
        i=len(AMP);b=kette_bei(x,z,KFZ,8)                       # i = Platz in der Liste: Lampenkopf, Verkehr und signal_state() zaehlen gleich
        if b is None:AMP.append(dict(i=i,p=[x,z],d=[0,-1],g=0));continue
        c=CH[b[1]];t=tang(c,b[2]);j,rev=c['seg'][min(b[2],len(c['seg'])-1)];o=RD[j].get('o',0);tg=OD.get((round(x,1),round(z,1)),{});d=tg.get('traffic_signals:direction') or tg.get('direction') or 'forward';f=1 if d!='backward' else -1
        if rev:f=-f
        if o:f=(1 if o>0 else -1)*(-1 if rev else 1)
        h=t*f;q=None
        for du in(0,-1.2,1.2,-2.5,2.5,-4,-6,4,-8,6,-10,-13,-16):
            q=rand_weg(x+h[0]*du,z+h[1]*du,h,.6 if du>-9 else .35)
            if q and frei(*q,.3 if du>-9 else .15,ROAD|BLD|DRV|PROP):break
            q=None
        if q is None:print('      Ampel ohne Platz',x,z);continue
        gross=RD[j]['k'] in('secondary','tertiary');g=gid();f_=(-h[0],-h[1]);yaw=yawf(*f_);rx_,rz_=math.cos(yaw),-math.sin(yaw)
        # Gruppe: Hauptrichtung 0, Rampe 1 (je Kreuzung), Zuflussregelung 2
        grp=2 if RD[j]['k']=='motorway' or z<-1950 else(0 if gross else 1);kz=0 if z>-1700 else 1;AMP.append(dict(i=i,p=[round(float(x),2),round(float(z),2)],d=[round(float(h[0]),3),round(float(h[1]),3)],g=grp,k=kz))
        put('ampelausleger' if gross else 'ampelmast',*q,yaw,g=g)
        kopf=[(0,2.72,.16)]+([(-4.3 if 1 else 0,5.55,.14)] if gross else [])
        for ox,yy,vo in kopf:put('ampelkopf',q[0]+rx_*ox+f_[0]*vo,q[1]+rz_*ox+f_[1]*vo,yaw,y=yy,cu=(1,i,0,0),g=g,basis=q)
        kasten(*q,0,.6,.6)
    # Fussgaengerampeln (OSM crossing=traffic_signals im Ort): je Fahrtrichtung ein Eintrag mit Haltelinie, Gruppe 3
    for x,z,t in OSM['p']:
        if t.get('highway')!='crossing' or t.get('crossing')!='traffic_signals' or z<-1000:continue
        b=kette_bei(x,z,('secondary','tertiary','residential'),8);c=CH[b[1]];tg=tang(c,b[2]);k_=round((x*7+z)%62/21.,2)
        for sg in(1,-1):
            h=tg*sg;i=len(AMP);r=np.array([-h[1],h[0]]);q=None
            for du in(3.2,2.4,4.,5.,1.6,6.):
                for ab in(.45,.3,.8,1.2):
                    q=rand_weg(x-h[0]*du,z-h[1]*du,h,ab)
                    if q and frei(*q,.15,ROAD|BLD|DRV|PROP):break
                    q=None
                if q:break
            if q is None:print('      Fussgaengerampel ohne Platz',x,z,sg);continue
            st=c['p'][b[2]]-h*4.6+r*c['w'][b[2]]/4;AMP.append(dict(i=i,p=[round(float(v),2) for v in st],d=[round(float(v),3) for v in h],g=3,k=k_))
            g=gid();yaw=yawf(-h[0],-h[1]);put('ampelmast',*q,yaw,g=g);put('ampelkopf',q[0]-h[0]*.16,q[1]-h[1]*.16,yaw,y=2.72,cu=(1,i,0,0),g=g,basis=q)
            put('fussampel',q[0]-r[0]*.13,q[1]-r[1]*.13,yawf(*(-r)),y=2.45,cu=(4,i,0,0),g=g,basis=q);kasten(*q,0,.6,.6)      # zeigt quer ueber die Strasse
    log('Ampeln',len(AMP))
# ============================================================ 4 Leitpfosten, Planken, Zaeune
def leitpfosten():
    """ausserorts alle 50 m; wo eine Schutzplanke laeuft, steht der Pfosten dicht dahinter und schaut oben heraus (Strassenfotos Nordtangente)"""
    n=0;L=[LineString(P) for a,h,P in m['lines'] if a in('guard_rail','cable_barrier')]+[LineString(P) for a,h,P in AUS['linien'] if a=='schutzplanke'];T=STRtree(L)
    for x,z,dx,dz in AUS.get('leitpfosten',{}).get('liste',[]):put('leitpfosten',x,z,yawf(dx,dz));PF.append((x,z));n+=1       # laut Foto
    for c in CH:
        if c['k'] not in('secondary','tertiary','unclassified','motorway_link') or c['s'][-1]<40:continue
        p,s=c['p'],c['s']
        for u in np.arange(12,s[-1]-8,50. if c['k']!='motorway_link' else 25.):
            i=min(int(np.searchsorted(s,u)),len(p)-1)
            if c['town'][i] or c['br'][min(i,len(c['br'])-1)] or c['tu'][min(i,len(c['tu'])-1)]:continue
            t=tang(c,i)
            for sd in(1,-1):
                nn=np.array([-t[1],t[0]])*sd;x,z=p[i]+nn*(c['w'][i]/2+.6);k=T.query(Point(x,z),predicate='dwithin',distance=4.);mk=ROAD|BLD|DRV|PATH|WALK|PROP|PARK
                if len(k):
                    l=min((L[j] for j in k),key=lambda l:l.distance(Point(x,z)));e=l.interpolate(l.project(Point(x,z)));w=np.array([e.x,e.y])-p[i];w/=np.hypot(*w);x,z=np.array([e.x,e.y])+w*.45;mk=ROAD|BLD|DRV|PROP
                    if any(math.dist((x,z),q)<18 for q in PF):continue
                if frei(x,z,.15,mk):put('leitpfosten',x,z,yawf(*(-t*sd)));PF.append((x,z));n+=1
    log('Leitpfosten',n)
PF=[]                                   # wo schon Leitpfosten stehen
def modul(t,P,L,face=None,cu=(0,0,0,0),ende=None,luecke=None,y=0.,maxs=1.12,letzter=None,anfang=True,strang=None,hoch=1.):
    """Zaun-/Plankenmodule entlang Linie P (Liste xz); L Modullaenge; face: Punktfunktion -> Richtung nach vorne; Hangneigung per Scherung"""
    P=np.asarray(P,float);l=np.r_[0,np.cumsum(np.hypot(*np.diff(P,axis=0).T))];n=0
    # an Ecken trennen
    k=[0]
    for i in range(1,len(P)-1):
        a,b=P[i]-P[i-1],P[i+1]-P[i]
        if abs(math.atan2(a[0]*b[1]-a[1]*b[0],a@b))>.20:k.append(i)
    k.append(len(P)-1)
    for a,b in zip(k,k[1:]):
        D=l[b]-l[a]
        if D<.35:continue
        c=max(1,round(D/L));sc=D/c/L
        if sc>maxs:c+=1;sc=D/c/L
        for i in range(c):
            u0,u1=l[a]+D*i/c,l[a]+D*(i+1)/c;A=np.array([np.interp(u0,l,P[:,0]),np.interp(u0,l,P[:,1])]);B=np.array([np.interp(u1,l,P[:,0]),np.interp(u1,l,P[:,1])]);M=(A+B)/2;d=B-A;q=np.hypot(*d)
            if q<.05:continue
            if luecke and luecke(M,A,B):continue
            d/=q;f=np.array([d[1],-d[0]])            # lokale -Z bei X=d
            if face is not None and f@face(M)<0:d=-d;A,B=B,A;f=-f
            yw=math.atan2(-d[1],d[0]);w_=np.linspace(0,1,9);G_=np.array([stand(*(A+(B-A)*e)) for e in w_]);k_,h_=np.polyfit(w_,G_,1);h_-=max(0.,float((h_+k_*w_-G_).max())-.03)       # Ausgleichsgerade auf dem Boden, dann so weit herunter, dass nirgends mehr als 3 cm Luft bleibt
            put(t,*M,yw,y=y,s=(q/L,hoch,1),cu=cu,shear=float(k_/q),h=float(h_+k_/2));n+=1
    return n
def planken():
    n=0;zur=lambda M:(lambda b:CH[b[1]]['p'][b[2]]-M if b else np.array([0,1.]))(kette_bei(*M,('motorway','motorway_link','secondary','tertiary'),60))
    for a,h,P in m['lines']:
        if a=='guard_rail':n+=modul('planke',P,4.,zur,luecke=lambda M,A,B:im_kern(M) or im_kern(A) or im_kern(B))
        # Seilsperren gibt es bei uns nur an der Autobahn. Im Ort und an der Nordtangente sind es auf den Fotos Schutzplanken aus Blech
        if a=='cable_barrier':n+=modul('seilsperre',P,2.5) if any(kette_bei(*q,('motorway','motorway_link'),40) for q in P) else modul('planke',P,4.,zur)
        if a=='jersey_barrier':n+=modul('betonwand',P,4.,luecke=lambda M,A,B:im_kern(M))
    for art,h,P in AUS['linien']:      # laut Foto: Planke am Strassenrand, dahinter alle rund 25 m ein Leitpfosten
        if art!='schutzplanke':continue
        n+=modul('planke',P,4.,zur);l=LineString(P)
        for u in np.arange(6.,l.length-2,25.):
            a,b=l.interpolate(u),l.interpolate(u+.5);t=np.array([b.x-a.x,b.y-a.y])/.5;f=zur(np.array([a.x,a.y]));q=np.array([-t[1],t[0]]);q=q if q@f<0 else -q;q=(a.x+q[0]*.45,a.y+q[1]*.45)
            if not any(math.dist(q,w)<18 for w in PF):put('leitpfosten',*q,yawf(*(-t)));PF.append(q)
    # Mittelstreifen und Aussenrand der A8, soweit nicht kartiert
    GR=[LineString(P) for a,h,P in m['lines'] if a in('guard_rail','cable_barrier','jersey_barrier')];GRU=unary_union(GR).buffer(3.5) if GR else Polygon();lk=unary_union([LineString(c['p']) for c in CH if c['k']=='motorway_link']).buffer(9)
    for c in CH:
        if c['k']!='motorway' or c['s'][-1]<300:continue
        j,rev=c['seg'][0];fwd=(RD[j].get('o',1)>=0)!=bool(rev);p=c['p'] if fwd else c['p'][::-1];w=c['w'] if fwd else c['w'][::-1];d=np.gradient(p,axis=0);d/=np.hypot(*d.T)[:,None];r=np.c_[-d[:,1],d[:,0]];s=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))]
        for sd,ab in((1,1.0),(-1,.55)):
            L=[]
            for i in range(0,len(p)):
                b=w[i]/2
                while b<w[i]/2+6 and ist(*(p[i]+r[i]*sd*b),ROAD) and sd>0:b+=.25
                L.append(p[i]+r[i]*sd*(b+ab))
            L=np.array(L);sm=np.arange(0,s[-1],8.);L=np.c_[np.interp(sm,s,cv2.GaussianBlur(L[:,0:1],(1,21),0)[:,0]),np.interp(sm,s,cv2.GaussianBlur(L[:,1:2],(1,21),0)[:,0])];g=LineString(L).difference(GRU)
            if sd>0:g=g.difference(lk)
            for e in getattr(g,'geoms',[g]):
                if e.length>16:n+=modul('planke',np.array(e.coords),4.,zur,luecke=lambda M,A,B:ist(*A,ROAD) or ist(*B,ROAD))
    log('Schutzplanken-Module',n)
# Belegliste (daten/ausstattung.json) -> Bauteil, Modullaenge, Farbe. 'hecke' und 'strauchreihe' setzt tools/bake_nature.py
BAUT=dict(zaun_masche=('zaun_masche',2.5),zaun_draht=('zaun_masche',2.5),zaun_draht_niedrig=('zaun_masche',2.5),zaun_metall=('zaun_metall',2.4),gelaender_metall=('zaun_metall',2.4),zaun_jaeger=('zaun_jaeger',2.5,'#8a7258'),zaun_latten=('zaun_latten',2.,'#8f897c'),zaun_latten_dunkel=('zaun_latten',2.,'#4d4238'),mauer_alt=('mauer_putz',2.,'#8e7d68'),zaun_bretter=('zaun_sicht',1.8,'#94785a'),zaun_latten_weiss=('zaun_latten',2.,'#dcdcd6'),mauer_gelb=('mauer_putz',2.,'#c9b873'),
    mauer_quader=('mauer_quader',2.),mauer_naturstein=('mauer_stein',2.),mauer_bruchstein=('mauer_stein',2.),mauer_formstein=('mauer_beton',2.),mauer_beton=('mauer_beton',2.),mauer_putz=('mauer_putz',2.,'#d8d2c2'),mauer_sockel=('mauer_beton',2.))
def zaeune():
    """nur Abschnitte mit Beleg, genau auf ihrer Lage und in ihrer Hoehe; nichts wird gewuerfelt"""
    n=collections.Counter()
    # Das Raster zaehlt ganze Plaetze als Strasse: Mauer und Baumbeet am Schlossplatz fehlten deshalb. Belegt ist belegt: es zaehlt nur die genaue Fahrspur
    st=lambda P:ist(*P,ROAD) and float(SPUR.abstand([Point(P)],1.)[0])<.25
    lu=lambda M,A,B:ist(*M,BLD) or st(M) or st(A) or st(B)
    def setze(b,P,h,y=0.):
        t=b[0];v=modul(t,P,b[1],cu=(*lin(b[2]),0) if len(b)>2 else (0,0,0,0),luecke=lu,y=y,hoch=max(.3,min(7.,h/MOD[t]['aabb'][4])));n[t]+=v
    for art,h,P in AUS['linien']:
        T=[t for t in art.split('+') if t not in('hecke','strauchreihe','schutzplanke')];l=LineString(P).length
        if not T:continue
        if art=='zaun':setze(('zaun_masche',2.5) if l>60 or (h or 0)>1.5 else ('zaun_stab',2.5),P,h or 1.4)
        elif art=='mauer':setze(('mauer_stein',2.) if ALT.buffer(120).contains(Point(P[0])) and (h or 1)<3 else ('mauer_beton',2.),P,h or 1.)
        elif len(T)==2:s=.45*h;setze(BAUT[T[0]],P,s);setze(BAUT[T[1]],P,h-s,s)      # Mauer mit Zaun darauf
        else:setze(BAUT[T[0]],P,h*(.5 if '+hecke' in art and T[0][:5]=='mauer' else 1.))
    log('Zaeune, Mauern mit Beleg',dict(n))
def becken():
    """Schwimmbecken aus dem Luftbild: Rand steht auf dem hoechsten Punkt des Gelaendes, Schuerze reicht darunter"""
    for x,z,l,b,w,rund in AUS['becken']:
        c,s=math.cos(math.radians(w)),math.sin(math.radians(w));h=max(float(hoehe(x+c*a*l-s*e*b,z+s*a*l+c*e*b)) for a in np.linspace(-.56,.56,13) for e in np.linspace(-.56,.56,9));put('becken_rund' if rund else 'becken',x,z,math.atan2(-s,c),s=(l,1,b),y=h+.17-float(hoehe(x,z)));kasten(x,z,math.atan2(-s,c),l+.4,b+.4)      # Wasser liegt ueber dem hoechsten Punkt (als y, weil props.gd die Bezugshoehe an den Boden angleicht)
    log('Schwimmbecken',len(AUS['becken']))
# ============================================================ 5 Moebel, Sport
def moebel():
    n=collections.Counter();Pt=collections.defaultdict(list)
    for p in m['pts']:Pt[p[0]].append(p)
    zurstr=lambda x,z,kl=None:(lambda b:CH[b[1]]['p'][b[2]]-[x,z] if b else np.array([0,1.]))(kette_bei(x,z,kl,60))
    def such(x,z,r,mask=ROAD|BLD|DRV|PROP,mx=5):
        for d in np.arange(0,mx,.5):
            for a in range(0,360,45 if d else 360):
                q=(x+math.cos(math.radians(a))*d,z+math.sin(math.radians(a))*d)
                if frei(*q,r,mask):return q
        return None
    # Haltestellen
    unter=[(x,z) for x,z,t in OSM['p'] if t.get('amenity')=='shelter' or (t.get('highway')=='bus_stop' and t.get('shelter')=='yes')]+[tuple(np.mean(q,0)) for a,t,q in OSM['l'] if a=='shelter']
    UT=cKDTree(np.array(unter)) if unter else None;W_=[]
    for p in Pt['bus_stop']:
        x,z=p[1],p[2];b=kette_bei(x,z,('secondary','tertiary','residential','unclassified','busway','service'),16)
        if b is None:continue
        c=CH[b[1]];C=c['p'][b[2]];t=tang(c,b[2]);nn=np.array([x,z])-C;sg=1 if nn@np.array([-t[1],t[0]])>=0 else -1;r=np.array([-t[1],t[0]])*sg;h=t*sg
        q=None
        for du in(0,1,-1,2,-2,3,-3):
            q=rand_weg(*(C+h*du),h,.55)
            if q and frei(*q,.25,ROAD|BLD|PROP):break
        if q is None:continue
        nm='hs_'+p[3];L=['h']+([nm] if nm in Z else []);schild(*q,(-h[0],-h[1]),L,unten=1.75,skal=1.);n['haltestelle']+=1
        if UT is not None and UT.query((x,z))[0]<16:
            for du in(-5,-6.5,-4,5,6.5,-8,8):
                for ab in(1.9,2.4,3.0,1.5):
                    v=rand_weg(*(C+h*du),h,ab)
                    if v is None or any(math.dist(v,w)<9 for w in W_):continue
                    if all(frei(*(np.array(v)+h*a+r*e),.35,ROAD|BLD|DRV|PROP) for a in(-1.9,-1,0,1,1.9) for e in(-.55,.6)):put('wartehaus',*v,yawf(*-r));kasten(*v,yawf(*-r),4.6,1.9);W_.append(v);n['wartehaus']+=1;break
                else:continue
                break
    for a,t in(('bench','bank'),('waste_basket','papierkorb'),('post_box','briefkasten'),('bollard','poller')):
        for p in Pt[a]:
            x,z=p[1],p[2]
            if a=='bollard' and KERN[int((z+H/2)*Q),int((x+W/2)*Q)]:continue      # Poller mitten auf einer befahrenen Gasse des Verkehrsnetzes
            if ist(x,z,ROAD) and a!='bollard':q=such(x,z,.35)
            else:q=(such(x,z,.3,ROAD|BLD|PROP|WALK|PATH,2.6) or such(x,z,.3,ROAD|BLD|PROP,3)) if a!='bollard' else (x,z)
            if q is None:continue
            put(t,*q,yawf(*zurstr(*q)),cu=(0,0,0,0));kasten(*q,0,1.2 if t=='bank' else .5,.6);n[t]+=1
    for x,z,t in OSM['p']:
        b=t.get('barrier')
        if b=='block':put('steinblock',x,z,rnd.uniform(0,6.28),s=rnd.uniform(.75,1.15));n['block']+=1
        elif b=='lift_gate' or b=='swing_gate':
            k=kette_bei(x,z,None,8)
            if k:
                tg=tang(CH[k[1]],k[2]);r=np.array([-tg[1],tg[0]]);hw=CH[k[1]]['w'][k[2]]/2;q=CH[k[1]]['p'][k[2]]-r*(hw+.7);put('schranke',*q,math.atan2(-tg[1],tg[0]),s=(max(.7,min(1.4,hw*2/3.7)),1,1));n['schranke']+=1   # steht offen, der Baum liegt neben dem Weg
        elif t.get('amenity')=='hunting_stand':put('hochsitz',x,z,rnd.uniform(0,6.28));kasten(x,z,0,2.6,3.6);n['hochsitz']+=1
        elif t.get('amenity')=='recycling':
            q=such(x,z,1.,mx=8) or (x,z);v=zurstr(*q);yw=yawf(*v);u=np.array([math.cos(yw),-math.sin(yw)])
            for j,cl in enumerate(('#2f6b45','#e8e6de','#6b4a24','#2f6b45')):
                e=np.array(q)+u*(j-1.5)*1.85
                if frei(*e,.7,ROAD|BLD|PROP):put('altglas',*e,yw,cu=(*lin(cl),0));kasten(*e,yw,1.7,1.6);n['altglas']+=1
            e=np.array(q)+u*4.4
            if frei(*e,.6,ROAD|BLD|PROP):put('altkleider',*e,yw,cu=(*lin('#e4e6e2'),0));kasten(*e,yw,1.3,1.2)
        elif t.get('information') in('board','map','guidepost') or t.get('tourism')=='information':
            if t.get('information')=='guidepost':q=such(x,z,.3);q and put('wegweiserpfahl',*q,rnd.uniform(0,6.28));n['wegweiser']+=1;continue
            if t.get('information')=='map' and t.get('operator')=='Gemeinde Heimsheim' and abs(x+131)<14 and abs(z-457)<14:continue      # grosse Ortsplan-Tafel an der Edeka-Einfahrt: steht in dm.glb (blender/wz_einkauf.py)
            q=such(x,z,.6)
            if q:put('infotafel',*q,yawf(*zurstr(*q)));kasten(*q,0,1.2,1.2);n['infotafel']+=1
        elif t.get('historic')=='boundary_stone':put('grenzstein',x,z,rnd.uniform(0,3));n['grenzstein']+=1
        elif t.get('historic') in('wayside_cross','wayside_shrine'):q=such(x,z,.6);q and put('wegkreuz',*q,yawf(*zurstr(*q)));n['wegkreuz']+=1
        elif t.get('leisure')=='picnic_table':q=such(x,z,1.);q and put('picknick',*q,rnd.uniform(0,6.28));n['picknick']+=1
        elif t.get('amenity')=='bicycle_parking':
            q=such(x,z,.8,mx=6)
            if q:
                yw=yawf(*zurstr(*q));u=np.array([math.cos(yw),-math.sin(yw)])
                for j in range(4):
                    e=np.array(q)+u*(j-1.5)*.95
                    if frei(*e,.25,ROAD|BLD|PROP):put('fahrradbuegel',*e,yw+PI/2);n['radbuegel']+=1
        elif t.get('man_made') in('street_cabinet',):q=such(x,z,.5);q and put('stromkasten',*q,yawf(*zurstr(*q)));n['kasten']+=1
    log('Moebel',dict(n))
def sport():
    n=collections.Counter()
    def rect(P):
        r=np.array(Polygon(P).minimum_rotated_rectangle.exterior.coords)[:4];a,b=r[1]-r[0],r[2]-r[1]
        if np.hypot(*a)<np.hypot(*b):a,b,r=b,a,np.roll(r,-1,0)
        c=r.mean(0);return c,a/np.hypot(*a),np.hypot(*a),np.hypot(*b)
    for k,P in m['areas']:
        if k=='S:soccer' or k=='S:multi':
            c,u,l,w=rect(P);t='fussballtor' if l>60 else 'jugendtor'
            if l<14:continue
            for sg in(1,-1):q=c+u*sg*(l/2-(2.2 if l>60 else 1.4));put(t,*q,yawf(*(-u*sg)));n[t]+=1
            if l>60:
                v=np.array([-u[1],u[0]])
                for a in(-.42,0.,.42):
                    for sg in(1,-1):
                        q=c+u*a*l+v*sg*(w/2+3.5)
                        if frei(*q,.4,ROAD|BLD|PROP) and lampe_ok(*q,30):laterne('lamp_flut',*q,yawf(*(-v*sg)));n['flut']+=1
        if k=='S:tennis':c,u,l,w=rect(P);put('tennisnetz',*c,yawf(*u));n['tennisnetz']+=1
    for g in geoms(unary_union([Polygon(P).buffer(1.5,join_style=2) for k,P in m['areas'] if k=='S:tennis'])):n['zaun']+=modul('zaun_masche',np.array(g.simplify(.3).exterior.coords),2.5,luecke=lambda M,A,B:ist(*M,BLD|ROAD|PROP))   # je Block ein Zaun aussen (Luftbild)
    for t,x,z,w in AUS['spiel']:put(t,x,z,-math.radians(w));kasten(x,z,0,2.,2.);n[t]+=1
    # Solarpark an der A8: Zaunlinie aus OSM umschliesst ihn
    SP=None
    for a,h,P in m['lines']:
        if a=='fence' and len(P)>10:
            g=Polygon(P).buffer(0)
            if g.area>4000 and g.distance(Point(205,-1792))<120:SP=g
    if SP is None:SP=Polygon([(35,-1870),(330,-1745),(300,-1650),(150,-1650),(35,-1705)])
    I=SP.buffer(-4);x0,y0,x1,y1=I.bounds
    for z in np.arange(y0+2,y1,6.1):
        for x in np.arange(x0+3,x1,6.16):
            if I.contains(box(x-3,z-1.6,x+3,z+1.6)) and not 70<x-x0<75:put('solartisch',x,z,PI);n['solar']+=1   # Front nach Sueden
    log('Sport/Spiel/Solar',dict(n))
def grosses():
    n=collections.Counter()
    put('werbemast',432.6,-1454.2,.35);put('funkmast',613.8,410.9,.4);put('funkmast',-162.9,-1541.1,1.2);n['gross']=3
    log('Grosses',dict(n))
# ============================================================ 6 FESTE REGEL: nichts Festes in der Fahrspur
from freiflaechen import Fahrspur
SPUR=Fahrspur(CH)
BAU=('absperrung','warnbake','bauzaun','pylon','palette','kiste')                       # Baustellen und Paletten duerfen direkt am Rand stehen
RANDZEILE=('planke','seilsperre','betonwand','leitpfosten')                             # gehoeren an den Rand
ZEILE=('zaun','mauer','gabione','gartentor')                                            # Zaunfelder: nur ein wenig ruecken, sonst faellt das Feld weg
def grundriss(t,a):
    """Kollisionsflaechen eines Teils von oben (Modelle in kleinkram.json: x, y nach hinten, z hoch)"""
    o=[]
    for c in MOD[t]['col']:
        b=c[0]=='b'
        if c[3]-(c[6] if b else c[5])/2>1.9:continue                                    # haengt ueber Kopf (Querlatte vom Tor)
        L=np.array([(c[1]+u*c[4]/2,c[2]+v*c[5]/2) for u,v in((1,1),(-1,1),(-1,-1),(1,-1))] if b else [(c[1]+c[4]*math.cos(w),c[2]+c[4]*math.sin(w)) for w in np.arange(8)*PI/4])
        o.append(Polygon(np.c_[a[0]*L[:,0]-a[2]*L[:,1]+a[3],a[8]*L[:,0]-a[10]*L[:,1]+a[11]]))
    return o
def spur_raeumen():
    """letzter Schritt vor dem Schreiben: was in der Fahrspur steht (oder naeher als der Randabstand), rueckt als ganze Gruppe zur Seite; ohne Platz faellt es weg"""
    G=collections.defaultdict(list)
    for t in INST:
        for i,a in enumerate(INST[t]):G[a[19]].append((t,i))
    F={}
    for g,L in G.items():
        if any(t.startswith('gantry') for t,_ in L):continue                            # Schilderbruecken: autobahn() stellt die Stiele frei
        P=[p for t,i in L for p in grundriss(t,INST[t][i])]
        if not P:P=[Point(INST[t][i][3],INST[t][i][11]).buffer(.05) for t,i in L if MOD[t]['art']!='deko'][:1]
        if P:F[g]=unary_union(P)
    K=list(F);A=np.array([F[g] for g in K],object);AT=STRtree(A);D=SPUR.abstand(A);ge=collections.Counter();we=collections.Counter();tot=set();neu=[]
    RI=[(math.cos(w),math.sin(w)) for w in np.arange(32)*PI/16]
    for i in np.argsort(D,kind='stable'):
        g=K[i];t=max((t for t,_ in G[g]),key=lambda q:len(MOD[q]['col']));z=t.startswith(ZEILE);rz=t in RANDZEILE;m=.05 if t in BAU else .15 if rz else .5
        if D[i]>=m:continue
        weit=.7 if z or rz else 5.;p=A[i];q=None
        for d in np.arange(.1,weit,.1 if weit<1 else .15):
            V=np.array([shapely.transform(p,lambda c,u=u:c+np.array(u)*d) for u in RI],object);ab=SPUR.abstand(V,1.)
            for j in np.argsort(-ab):
                if ab[j]<m:break
                v=V[j];e=shapely.get_coordinates(v.buffer(.1))
                if any(ist(x,y,BLD|(0 if z or rz else DRV|CAR)) for x,y in e) or not WZF.is_empty and WZF.intersects(v):continue
                if not(z or rz) and (any(K[n]!=g and K[n] not in tot for n in AT.query(v.buffer(.08),predicate='intersects')) or any(n.distance(v)<.08 for n in neu)):continue
                q=np.array(RI[j])*d;break
            if q is not None:break
        if q is None:
            if D[i]>(.25 if z else 0.):continue                                         # steht neben der Fahrbahn, nur knapp: bleibt
            tot.add(g);we[t]+=1;continue
        neu.append(shapely.transform(p,lambda c:c+q));tot.add(g);ge[t]+=1               # alter Platz ist frei
        for t_,k in G[g]:
            a=list(INST[t_][k]);h=float(hoehe(a[16]+q[0],a[17]+q[1]))-float(hoehe(a[16],a[17]));a[3]+=q[0];a[11]+=q[1];a[16]+=q[0];a[17]+=q[1];a[7]+=h;a[18]+=h;INST[t_][k]=tuple(a)
        G[g]=[]
    raus={(t,k) for g in tot for t,k in G[g]}
    for t in list(INST):
        INST[t]=[a for k,a in enumerate(INST[t]) if (t,k) not in raus]
        if not INST[t]:del INST[t]
    log('Fahrspur: zur Seite',sum(ge.values()),dict(ge));log('Fahrspur: weggenommen',sum(we.values()),dict(we))
    rest=collections.Counter(t for t in INST for a in INST[t] for p in grundriss(t,a) if SPUR.abstand([p],.1)[0]<=0);log('Fahrspur: noch darin',sum(rest.values()),dict(rest))
signs();ortstafeln();strassennamen();autobahn();ampeln();zaeune();becken();leitpfosten();planken();sport();moebel();grosses();spur_raeumen()
# ============================================================ Schreiben
ty=sorted(INST);bufs=[];cells=[];gids=[];off=0;head={}
for t in ty:
    a=np.array(INST[t],np.float64);cx=np.floor((a[:,16]+W/2)/CELL).astype(int);cz=np.floor((a[:,17]+H/2)/CELL).astype(int);k=cz*(W//CELL)+cx;o=np.argsort(k,kind='stable');a,k=a[o],k[o];u,st,cn=np.unique(k,return_index=True,return_counts=True)
    head[t]=dict(n=len(a),o=off,c=len(cells));cells+=[(int(x),int(s),int(c)) for x,s,c in zip(u,st,cn)];head[t]['cn']=len(cells)-head[t]['c']
    bufs.append(a[:,:16].astype(np.float32));gids.append(np.c_[a[:,18],a[:,19]]);bs=a[:,[16,17]].astype(np.float32);bufs[-1]=bufs[-1];gids[-1]=np.c_[a[:,16],a[:,17],a[:,18],a[:,19]].astype(np.float32);off+=len(a)
BZ=os.environ.get('ZT_PROPS_NACH',BK);os.makedirs(BZ,exist_ok=True);A=np.vstack(bufs);Gd=np.vstack(gids);C=np.array(cells,np.int32)
with open(BZ+'/props.bin.neu','wb') as f:f.write(A.tobytes());f.write(Gd.tobytes());f.write(C.tobytes())
json.dump(dict(cell=CELL,nx=W//CELL,nz=H//CELL,n=len(A),cells=len(C),types=head,ampeln=AMP,ort=[[round(float(v),2) if not isinstance(v,str) else v for v in o] for o in ORT]),open(BZ+'/props.json.neu','w'),ensure_ascii=False,separators=(',',':'))
for f in('props.bin','props.json'):os.replace(f'{BZ}/{f}.neu',f'{BZ}/{f}')
tris=sum(head[t]['n']*MOD[t]['tris'][2] for t in ty);log('auf Wahrzeichen-Grundstuecken weggelassen:',dict(NWZ));log('fertig:',len(A),'Teile,',len(ty),'Arten,',os.path.getsize(BZ+'/props.bin')//1024,'KB, alles in LOD2:',tris,'Dreiecke');print({t:head[t]['n'] for t in ty})
