#!/usr/bin/env python3
"""KLEINKRAM-Platzierung: Laternen, Schilder, Zaeune, Tonnen ... -> game/baked/props.bin + props.json
Braucht game/data/*, das Strassennetz des Boden-Moduls (tools/ground_net.py) und die Rohdaten ($ZT_RAW).
Aufruf: python3 tools/bake_props.py"""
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
import ground_net as gn
def netz():
    f=S+'/boden/net.pkl'
    if os.path.exists(f):return pickle.load(open(f,'rb'))
    c={};n=gn.build(m,BM,S,c);n['BU']=c['BU'];return n
net=netz();net['reg']=[(r[0],r[1]) for r in net['reg']];CH=net['ch'];CL=net['CL'];SW=net['SW'];HW=net['HW'];log('Netz',len(CH))
ATL=json.load(open(AS+'schilder.json'));Z,NAM=ATL['zeichen'],ATL['namen'];MOD=json.load(open(AS+'kleinkram.json'))
f=S+'/boden/fields.npz'
if os.path.exists(f):TT=np.load(f)['T'];_s,_o=1.,.5
else:TT=np.fromfile(G+'/data/height.r32',np.float32).reshape(2049,1537);_s,_o=2.,0.
def hoehe(x,z):
    u=np.clip((np.asarray(x,float)+W/2)/_s-_o,0,TT.shape[1]-1.001);v=np.clip((np.asarray(z,float)+H/2)/_s-_o,0,TT.shape[0]-1.001);i=u.astype(int);j=v.astype(int);a=u-i;b=v-j
    return (TT[j,i]*(1-a)+TT[j,i+1]*a)*(1-b)+(TT[j+1,i]*(1-a)+TT[j+1,i+1]*a)*b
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
paint(net['BU'],BLD)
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
EXG=np.load(S+'/out/exg.npy') if os.path.exists(S+'/out/exg.npy') else None;CHM=np.load(S+'/out/chm.npy') if os.path.exists(S+'/out/chm.npy') else None
def gruen(x,z):
    if EXG is None:return 1.
    a,b=int(x+W/2),int(z+H/2);return float(EXG[max(b-1,0):b+2,max(a-1,0):a+2].mean()) if 0<=a<W and 0<=b<H else 0.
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
    X,Y,ZZ=X*s[0],Y*s[1],ZZ*s[2];gy=float(hoehe(bx,bz)) if h is None else h;g=gid() if g is None else g
    INST[t].append((X[0],Y[0],ZZ[0],x,X[1],Y[1],ZZ[1],gy+y,X[2],Y[2],ZZ[2],z,*cu,bx,bz,gy,g));return g
def rand_weg(x,z,h,ab=.45,start=0.,maxi=14.,mask=ROAD|DRV):
    """von der Fahrbahnmitte nach rechts (Fahrtrichtung h) bis neben die Fahrbahn"""
    r=(-h[1],h[0]);d=start
    while d<maxi:
        if frei(x+r[0]*d,z+r[1]*d,.12,ROAD|BLD):break
        d+=.2
    else:return None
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
LAMP=[]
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
def laternen():
    order=sorted(range(len(CH)),key=lambda i:-gn.RANK[CH[i]['k']]);n=collections.Counter()
    for ci in order:
        c=CH[ci];k=c['k'];p,s=c['p'],c['s']
        if k in('motorway','motorway_link','track') or s[-1]<16:continue
        fuss=k in('footway','path','steps','service','busway');nm=[RD[j].get('n') for j,_ in c['seg']]
        alt=ALT.contains(Point(p[len(p)//2]));typ='lamp_altstadt' if alt else('lamp_peitsche' if k=='secondary' or (k in('tertiary','unclassified') and c['w'].mean()>5.4) else 'lamp_led');step=dict(lamp_altstadt=21,lamp_peitsche=34,lamp_led=30)[typ]
        q=random.Random(ci);side=q.choice((1,-1));best=None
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
                    d=d-.28 if d>d0+.4 else d0+.45
                    x,z=p[i]+nn*d
                    if frei(x,z,.22,ROAD|BLD|DRV|CAR|PROP|PARK) and lampe_ok(x,z,step*.62):
                        laterne(typ,round(x,2),round(z,2),yawf(-nn[0],-nn[1]));n[typ]+=1;ok=True;break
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
        if RD[gr[0][0]].get('v')in(50,None) and hash((nd,3))%2==0:
            for ri,i,di in gr:
                q=weg(ri,i,di,26.)
                if q is None:continue
                (px,pz),h=q;e=rand_weg(px,pz,-h,.45)
                if e and frei(*e,.2):schild(*e,tuple(h),['306']);n['306']+=1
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
        if t.get('highway')=='crossing' and (t.get('crossing')=='zebra' or t.get('crossing:markings')=='zebra' or t.get('crossing_ref')=='zebra'):
            b=kette_bei(x,z,KFZ,6)
            if b is None:continue
            h=tang(CH[b[1]],b[2])
            for sg in(1,-1):
                e=rand_weg(x-h[0]*sg*2.2,z-h[1]*sg*2.2,h*sg,.4)
                if e and frei(*e,.2):schild(*e,tuple(-h*sg),['350'],rueck=['350']);n['zebra']+=1
    # Kreisel: 205+215 an jeder Zufahrt, Richtungstafel auf der Insel
    for (cx,cz),ra in net['disc']:
        for u in range(4):
            a=u*PI/2+.4;x,z=cx+math.cos(a)*(ra-2.6),cz+math.sin(a)*(ra-2.6)
            if ra>5:schild(x,z,(math.cos(a),math.sin(a)),['kurve_r'],unten=.55,doppel=.9);n['kreisel']+=1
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
    # scharfe Kurven ausserorts
    for c in CH:
        if c['k'] not in('secondary','tertiary') or c['s'][-1]<60:continue
        p,s=c['p'],c['s'];u=np.arange(0,s[-1],4.);q=np.c_[np.interp(u,s,p[:,0]),np.interp(u,s,p[:,1])];d=np.diff(q,axis=0);an=np.unwrap(np.arctan2(d[:,1],d[:,0]));k=np.convolve(np.gradient(an)/4,np.ones(5)/5,'same');i=0
        while i<len(k):
            if abs(k[i])<1/75 or c['town'][min(int(np.searchsorted(s,u[i])),len(p)-1)]:i+=1;continue
            e=i
            while e+1<len(k) and abs(k[e+1])>1/75:e+=1
            if (e-i)*4>14 and abs(an[e]-an[i])>.35:
                sg=1 if k[i]>0 else -1            # + = Rechtskurve (z nach Sueden)
                for j in range(i,e+1,4):
                    nn=np.array([d[j][1],-d[j][0]])*sg/4;x,z=q[j]+nn*(np.interp(u[j],s,c['w'])/2+2.)
                    if frei(x,z,.4):schild(x,z,tuple(-nn-d[j]/4*.5),['kurve_r' if sg>0 else 'kurve_l'],unten=.7,doppel=.9,rueck=['kurve_l' if sg>0 else 'kurve_r']);n['kurve']+=1
            i=e+1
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
    for x,z,km in((1523.2,-1238,'225,0'),(1527.8,-1252.4,'225,0'),(1085.9,-1448.5,'225,5'),(1080.2,-1434,'225,5'),(632.4,-1648,'226,0'),(626.1,-1633.6,'226,0'),(106.4,-1869.1,'226,5'),(114.2,-1882.7,'226,5')):schild(x,z,(.4,.9) if hash((x,z))%2 else(-.4,-.9),['km'+km],unten=1.1)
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
        if math.dist((cx,cz),(-693,438))<80:tafel_an(-640,455,(1,0),'vw_west')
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
    for i,(x,z) in enumerate(P):
        b=kette_bei(x,z,KFZ,8)
        if b is None:AMP.append(dict(i=i,p=[x,z],d=[0,-1],g=0));continue
        c=CH[b[1]];t=tang(c,b[2]);j,rev=c['seg'][min(b[2],len(c['seg'])-1)];o=RD[j].get('o',0);tg=OD.get((round(x,1),round(z,1)),{});d=tg.get('traffic_signals:direction') or tg.get('direction') or 'forward';f=1 if d!='backward' else -1
        if rev:f=-f
        if o:f=(1 if o>0 else -1)*(-1 if rev else 1)
        h=t*f;q=None
        for du in(0,-1.2,1.2,-2.5,2.5,-4):
            q=rand_weg(x+h[0]*du,z+h[1]*du,h,.6)
            if q and frei(*q,.3,ROAD|BLD|DRV|PROP):break
        if q is None:continue
        gross=RD[j]['k'] in('secondary','tertiary');g=gid();f_=(-h[0],-h[1]);yaw=yawf(*f_);rx_,rz_=math.cos(yaw),-math.sin(yaw)
        # Gruppe: Hauptrichtung 0, Rampe 1 (je Kreuzung), Zuflussregelung 2
        grp=2 if RD[j]['k']=='motorway' or z<-1950 else(0 if gross else 1);kz=0 if z>-1700 else 1;AMP.append(dict(i=i,p=[round(float(x),2),round(float(z),2)],d=[round(float(h[0]),3),round(float(h[1]),3)],g=grp,k=kz))
        put('ampelausleger' if gross else 'ampelmast',*q,yaw,g=g)
        kopf=[(0,2.72,.16)]+([(-4.3 if 1 else 0,5.55,.14)] if gross else [])
        for ox,yy,vo in kopf:put('ampelkopf',q[0]+rx_*ox+f_[0]*vo,q[1]+rz_*ox+f_[1]*vo,yaw,y=yy,cu=(1,i,0,0),g=g,basis=q)
        kasten(*q,0,.6,.6)
    log('Ampeln',len(AMP))
# ============================================================ 4 Leitpfosten, Planken, Zaeune
def leitpfosten():
    n=0
    for c in CH:
        if c['k'] not in('secondary','tertiary','unclassified','motorway_link') or c['s'][-1]<40:continue
        p,s=c['p'],c['s']
        for u in np.arange(12,s[-1]-8,50. if c['k']!='motorway_link' else 25.):
            i=min(int(np.searchsorted(s,u)),len(p)-1)
            if c['town'][i] or c['br'][min(i,len(c['br'])-1)] or c['tu'][min(i,len(c['tu'])-1)]:continue
            t=tang(c,i)
            for sd in(1,-1):
                nn=np.array([-t[1],t[0]])*sd;x,z=p[i]+nn*(c['w'][i]/2+.6)
                if frei(x,z,.15,ROAD|BLD|DRV|PATH|WALK|PROP|PARK):put('leitpfosten',x,z,yawf(*(-t*sd)));n+=1
    log('Leitpfosten',n)
def modul(t,P,L,face=None,cu=(0,0,0,0),ende=None,luecke=None,y=0.,maxs=1.12,letzter=None,anfang=True,strang=None):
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
            yw=math.atan2(-d[1],d[0]);ha,hb=hoehe(*A),hoehe(*B);put(t,*M,yw,y=y,s=(q/L,1,1),cu=cu,shear=float((hb-ha)/q),h=float((ha+hb)/2));n+=1
    return n
def planken():
    n=0;zur=lambda M:(lambda b:CH[b[1]]['p'][b[2]]-M if b else np.array([0,1.]))(kette_bei(*M,('motorway','motorway_link','secondary','tertiary'),60))
    for a,h,P in m['lines']:
        if a=='guard_rail':n+=modul('planke',P,4.,zur)
        if a=='cable_barrier':n+=modul('seilsperre',P,2.5)
        if a=='jersey_barrier':n+=modul('betonwand',P,4.)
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
WOHN=(1010,1122,1123,1131,1222,1022,1312,1313);WB=[i for i,b in enumerate(BM) if b['f'] in WOHN and b['a']>45];BPG=[Polygon(BM[i]['p']).buffer(0) for i in WB];BT=STRtree(BPG);ALLP=[Polygon(b['p']).buffer(0) for b in BM];ALLT=STRtree(ALLP)
HOLZ=['#8a7258','#a58b66','#75614c','#8f897c','#b3a285','#665042'];LACK=['#2b2f31','#3b4a3c','#e6e4dc','#5a2f22']
STIL=[('zaun_stab',2.5,16),('zaun_latten',2.,15),('zaun_jaeger',2.5,8),('zaun_metall',2.4,13),('zaun_masche',2.5,14),('mauer_putz',2.,7),('mauer_stein',2.,7),('mauer_sockel',2.,8),('sockel+metall',2.4,6),('gabione',2.,2),('nix',1.,17)]
ZAUN=[]
def zaun_zeichnen(t,P,L,q,face=None,luecke=None):
    cu=(0,0,0,0)
    if t in('zaun_latten','zaun_jaeger','zaun_sicht'):cu=(*lin(q.choice(HOLZ)),0)
    if t=='mauer_putz':cu=(*lin(q.choice(['#d8d2c2','#e4dfd2','#c9b79a','#b8b6ae','#dcc9a4'])),0)
    if t=='sockel+metall':a=modul('mauer_sockel',P,2.,face,luecke=luecke);return a+modul('zaun_metall',P,2.4,face,y=.30,luecke=luecke)
    return modul(t,P,L,face,cu,luecke=luecke)
def zaeune():
    n=collections.Counter()
    # kartierte Zaeune und Mauern
    for a,h,P in m['lines']:
        if len(P)<2:continue
        L=LineString(P).length
        if a in('fence','wall','retaining_wall'):
            q=random.Random(int(L*10));alt=ALT.buffer(120).contains(Point(P[0]))
            lu=lambda M,A,B:ist(*M,ROAD|BLD) or ist(*A,ROAD) or ist(*B,ROAD)
            if a=='fence':n['karte']+=modul('zaun_masche' if L>120 or h>1.5 else 'zaun_stab',P,2.5,luecke=lu)
            else:n['karte']+=modul('mauer_stein' if alt or q.random()<.6 else 'mauer_beton',P,2.,luecke=lu)
    # Vorgaerten: Hinterkante Gehweg/Fahrbahn vor Wohnhaeusern
    base=unary_union([CL.buffer(.68,join_style=2),SW.buffer(.28,join_style=2)])   # ohne Gehweg bleibt ein halber Meter bis zur Fahrbahn
    bar=unary_union([g for k,g in net['reg'] if k in(15,3,7,8,1,9,4,5)]);bar=bar.difference(unary_union([CL,SW]).buffer(.6)).buffer(.35)
    bd=base.boundary;log('  Grundlinie',round(bd.length));haus=unary_union(BPG).buffer(16);bd=bd.intersection(haus)
    bd=bd.difference(bar).difference(unary_union(net['BU']).buffer(.45));LS=[g for g in getattr(shapely.line_merge(bd) if bd.geom_type!='LineString' else bd,'geoms',[bd]) if g.length>2.2];log('  Randstuecke',len(LS))
    for g in LS:
        k=max(2,int(g.length/.7)+1);u=np.linspace(0,g.length,k);P=np.array([g.interpolate(v).coords[0] for v in u]);d=np.gradient(P,axis=0);d/=np.maximum(np.hypot(*d.T),1e-6)[:,None];nn=np.c_[-d[:,1],d[:,0]]
        # Innenseite (Garten) bestimmen
        i=k//2;sg=1 if not ist(*(P[i]+nn[i]*1.0),ROAD|WALK) else -1;nn=nn*sg
        own=[];ok=[]
        for x,v in zip(P,nn):
            e=int(BT.nearest(Point(x+v*4)));own.append(e);gr=max(gruen(*(x+v*1.6)),gruen(*(x+v*2.8)),gruen(*(x+v*4.)));ok.append(BPG[e].distance(Point(x))<17 and gr>(.012 if WB[e]%5 else .05) and frei(*x,.1,BLD|DRV|PROP|CAR) and not ist(*(x+v*.8),ROAD|PARK|PATH) and not ALT.contains(Point(x)))
        a=0
        while a<k:
            if not ok[a]:a+=1;continue
            b=a
            while b+1<k and ok[b+1] and own[b+1]==own[a]:b+=1
            L=u[b]-u[a];e=own[a]
            if L>2.:
                q=random.Random(WB[e]*7+3);st=q.choices(STIL,[s[2] for s in STIL])[0];Px=P[a:b+1];hc=np.array(BM[WB[e]]['c'][:2] if len(BM[WB[e]]['c'])>1 else BPG[e].centroid.coords[0]);ins=nn[(a+b)//2]
                # Eingang: naechster Punkt zur Hausmitte
                tu_=TUER.get(WB[e]);hc=np.array([tu_[0]+tu_[3]*2.5,tu_[2]+tu_[4]*2.5]) if tu_ else hc
                ti=int(np.hypot(*(Px-hc).T).argmin());tor=None
                if L>5 and .9<ti*.7<L-.9 and q.random()<.8 and e not in TOR:tor=Px[ti];TOR.add(e)
                if st[0]!='nix':
                    lu=(lambda M,A,B,t=tor:t is not None and np.hypot(*(M-t))<1.3+0) if tor is not None else None
                    Pz=Px+ins*.10
                    if tor is not None and st[1]>1:
                        # Linie am Tor teilen, damit die Oeffnung exakt 1,2 m breit ist
                        dl=np.r_[0,np.cumsum(np.hypot(*np.diff(Pz,axis=0).T))];tu=dl[ti];w=.62
                        for x0,x1 in((0,tu-w),(tu+w,dl[-1])):
                            if x1-x0>.6:
                                uu=np.r_[x0,dl[(dl>x0)&(dl<x1)],x1];n[st[0]]+=zaun_zeichnen(st[0],np.c_[np.interp(uu,dl,Pz[:,0]),np.interp(uu,dl,Pz[:,1])],st[1],random.Random(WB[e]),lambda M,f=-ins:f)
                        yw=yawf(*-ins)
                        if st[0] not in('zaun_latten','zaun_jaeger') or 1:put('gartentor',*Pz[ti],yw);n['tor']+=1
                    else:n[st[0]]+=zaun_zeichnen(st[0],Pz,st[1],random.Random(WB[e]),lambda M,f=-ins:f)
                    for x in Pz[::2]:kasten(*x,0,.5,.5)
            a=b+1
    grenzen(n);log('Zaeune',dict(n))
WBI={i:k for k,i in enumerate(WB)};TOR=set();GRENZ=set();_tf=BK+'/bld_raw/netze.json';TUER={int(k):v for k,v in json.load(open(_tf)).get('tueren',{}).items() if v} if os.path.exists(_tf) else {}
def grenzen(n):
    """Grundstuecksgrenzen: Mittellinie zwischen Nachbarhaeusern (Garagen gehoeren zum naechsten Haus)"""
    from scipy.spatial import Voronoi
    P=[];O=[]
    for i,g in enumerate(ALLP):
        if g.is_empty or g.geom_type!='Polygon':continue
        f_=BM[i]['f'];c=g.centroid
        if i in WBI:o=WBI[i]
        elif f_ in(2463,2461,2465,2513,2523,1313,2723,1610) and g.area<90:
            o=int(BT.nearest(g))
            if BPG[o].distance(g)>14:o=-1-i
        else:o=-1-i
        e=g.exterior;k=max(4,int(e.length/2.2))
        for u in np.arange(k)/k*e.length:q=e.interpolate(u);P.append((q.x,q.y));O.append(o)
    P=np.array(P);O=np.array(O);V=Voronoi(P);R_=collections.defaultdict(list)
    for (a,b),(i,j) in zip(V.ridge_points,V.ridge_vertices):
        if i<0 or j<0 or O[a]==O[b] or O[a]<0 and O[b]<0:continue
        A,B=V.vertices[i],V.vertices[j];d=max(np.hypot(*(A-P[a])),np.hypot(*(B-P[a])))
        if d>19 or d<.9 or np.hypot(*(A-B))>25:continue
        R_[(min(O[a],O[b]),max(O[a],O[b]))].append(LineString([A,B]))
    for (a,b),L in sorted(R_.items()):
        q=random.Random(int(a*31+b*7))
        if q.random()<.22:continue
        g=shapely.line_merge(unary_union(L)).simplify(.7);st=q.choices([('zaun_masche',2.5),('zaun_stab',2.5),('zaun_latten',2.),('mauer_sockel',2.),('zaun_sicht',1.8),('zaun_jaeger',2.5)],[34,27,14,6,8,7])[0]
        for e in getattr(g,'geoms',[g]):
            if e.length<4:continue
            # nur freie Stuecke
            k=int(e.length/.5)+1;X=[e.interpolate(u).coords[0] for u in np.linspace(0,e.length,k)];ok=[frei(*x,.28,ROAD|BLD|DRV|WALK|PATH|PARK|CAR|PROP) and gruen(*x)>.0 for x in X]
            # laeuft die Grenze laenger dicht neben einem schon gesetzten Zaun her, faellt das Stueck weg (kein Doppelzaun)
            nb=[not frei(*x,1.5,PROP) for x in X];i=0
            while i<k:
                j=i
                while j<k and nb[j]:j+=1
                if j-i>5:
                    for h_ in range(i,j):ok[h_]=False
                i=max(j,i+1)
            i=0
            while i<k:
                if not ok[i]:i+=1;continue
                j=i
                while j+1<k and ok[j+1]:j+=1
                if j-i>7:
                    Q_=np.array(LineString(X[i:j+1]).simplify(.3).coords);s_=st
                    if st[0]=='zaun_sicht' and (j-i)*.5>9:zaun_zeichnen('zaun_masche',Q_,2.5,q);w=min(j,i+12);m_=np.array([X[i+3],X[w]]);s_=None;n['zaun_sicht']+=1
                    if s_:n[s_[0]]+=zaun_zeichnen(s_[0],Q_,s_[1],q)
                    for x in X[i:j+1:2]:kasten(*x,0,.45,.45)
                i=j+1
# ============================================================ 5 Tonnen, Kaesten, Moebel
TON=dict(schwarz='#2b2d2f',braun='#5a3b25',gruen='#2c5c3a',blau='#1d4b86');LOSE=collections.Counter()
def tonnen():
    n=0
    for i,t in TUER.items():
        for e in np.arange(.2,4.,.5):kasten(t[0]+t[3]*e,t[2]+t[4]*e,0,1.3,1.3)
    SCL=shapely.prepare(CL)
    for k,i in enumerate(WB):
        b=BM[i];q=random.Random(i*13+5);co=np.array(b['p'],float);P=BPG[k]
        if P.distance(Point(co[0]))>1 or CL.distance(P)>26 or q.random()<.22:continue
        e=[]
        for a,c in zip(co,np.roll(co,-1,0)):
            l=np.hypot(*(c-a))
            if l<2.6:continue
            t=(c-a)/l;nn=np.array([t[1],-t[0]]);mid=(a+c)/2
            if P.contains(Point(mid+nn*.3)):nn=-nn
            d=CL.distance(Point(mid+nn*2));e.append((d+q.uniform(0,3),a,t,nn,l))
        e.sort(key=lambda a:a[0]);ar=['schwarz','braun','gruen','blau'];q.shuffle(ar);ar=ar[:q.choice((2,3,3,4))];fertig=False
        for d,a,t,nn,l in e[:4]:
            for u0 in(.55,l-.55-.72*(len(ar)-1),l*.5):
                if u0<.4 or u0+.72*(len(ar)-1)>l-.3:continue
                pos=[a+t*(u0+.72*j)+nn*.52 for j in range(len(ar))]
                if all(frei(*p,.3,ROAD|BLD*0|DRV|WALK|PROP|CAR) and not ist(*p,BLD) for p in pos):
                    for p,f in zip(pos,ar):put('tonne_120' if q.random()<.7 else 'tonne_240',*p,yawf(*nn)+q.uniform(-.09,.09),cu=(*lin(TON[f]),0));kasten(*p,0,.6,.6);n+=1
                    fertig=True;break
            if fertig:break
    # Abfuhrtag: einzelne Strassen haben die Tonnen am Gehwegrand stehen
    m_=0
    for ci,c in enumerate(CH):
        if c['k'] not in('residential','living_street') or random.Random(ci*3+1).random()>.30:continue
        q=random.Random(ci);f=q.choice(('schwarz','blau','gruen','braun'))
        for u in np.arange(9,c['s'][-1]-8,15.):
            i=min(int(np.searchsorted(c['s'],u+q.uniform(-4,4))),len(c['p'])-1);t=tang(c,i)
            if not c['town'][i]:continue
            sd=q.choice((1,-1));nn=np.array([-t[1],t[0]])*sd;d=c['w'][i]/2
            while d<c['w'][i]/2+3 and ist(*(c['p'][i]+nn*d),ROAD|PARK):d+=.15
            for j in range(q.choice((1,1,2))):
                x=c['p'][i]+nn*(d+.42)+t*.7*j
                if frei(*x,.3,ROAD|BLD|DRV|PROP|CAR):put('tonne_120' if q.random()<.75 else 'tonne_240',*x,yawf(*-nn)+q.uniform(-.25,.25),cu=(*lin(TON[f]),0));kasten(*x,0,.6,.6);m_+=1
    log('Tonnen',n,'am Strassenrand',m_)
def an_wand(i,b_,off,q,breite=1.):
    """freier Platz an einer Aussenwand von Gebaeude i"""
    co=np.array(BM[i]['p'],float);P=ALLP[i];o=[]
    for a,c in zip(co,np.roll(co,-1,0)):
        l=np.hypot(*(c-a))
        if l<b_+1:continue
        t=(c-a)/l;nn=np.array([t[1],-t[0]])
        if P.contains(Point((a+c)/2+nn*.3)):nn=-nn
        o.append((a,t,nn,l))
    q.shuffle(o)
    for a,t,nn,l in o:
        for _ in range(3):
            u=q.uniform(b_/2+.3,l-b_/2-.3);x=a+t*u+nn*off
            if frei(*x,b_/2*breite,ROAD|PROP|CAR|WALK) and not ist(*x,BLD):return x,nn,t
    return None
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
            if ist(x,z,ROAD) and a!='bollard':q=such(x,z,.35)
            else:q=such(x,z,.3,ROAD|BLD|PROP,3) if a!='bollard' else (x,z)
            if q is None:continue
            put(t,*q,yawf(*zurstr(*q)),cu=(0,0,0,0));kasten(*q,0,1.2 if t=='bank' else .5,.6);n[t]+=1
            if t=='bank' and rnd.random()<.5:
                v=such(q[0]+1.4,q[1],.25)
                if v and math.dist(v,q)<3:put('papierkorb',*v,yawf(*zurstr(*v)));n['papierkorb']+=1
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
    # Stromverteiler, Telekom, Hydrantenschilder entlang der Ortsstrassen
    for ci,c in enumerate(CH):
        if c['k'] not in('residential','secondary','tertiary','living_street','unclassified') or c['s'][-1]<40:continue
        q=random.Random(ci*5+2);u=q.uniform(10,60)
        while u<c['s'][-1]-6:
            i=min(int(np.searchsorted(c['s'],u)),len(c['p'])-1);t=tang(c,i);ok=False
            if c['town'][i]:
                for sd in q.sample((1,-1),2):
                    nn=np.array([-t[1],t[0]])*sd;d=c['w'][i]/2
                    while d<c['w'][i]/2+6 and ist(*(c['p'][i]+nn*d),ROAD|PARK|WALK):d+=.15
                    typ=q.choices(('stromkasten','telekomkasten','hydrant'),(3,2,6))[0];r=dict(stromkasten=.6,telekomkasten=.45,hydrant=.15)[typ]
                    for e in(.32,.6):
                        x=c['p'][i]+nn*(d+e)
                        if frei(*x,r,ROAD|WALK*0|BLD|DRV|PROP):
                            yw=yawf(*-nn)
                            if typ=='hydrant':
                                g=gid();put('hydrantpfosten',*x,yw,s=(1,1.0,1),g=g);a=Z['hydrant'];put('schild_rect',x[0]-nn[0]*.03,x[1]-nn[1]*.03,yw,y=.86,s=(a[4],a[5],1),cu=a[:4],g=g,basis=tuple(x))
                                a=Z['gelb'];put('schild_rect',x[0]-nn[0]*.03,x[1]-nn[1]*.03,yw,y=.66,s=(a[4]*.5,a[5],1),cu=a[:4],g=g,basis=tuple(x)) if q.random()<.3 else None
                            else:put(typ,*x,yw);kasten(*x,yw,1.3,.6)
                            n[typ]+=1;ok=True;break
                    if ok:break
            u+=q.uniform(45,95) if ok else 14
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
        if k=='S:tennis':
            c,u,l,w=rect(P);put('tennisnetz',*c,yawf(*u));n['tennisnetz']+=1;e=LineString(Polygon(P).buffer(1.5,join_style=2).exterior.coords);n['zaun']+=modul('zaun_masche',np.array(e.coords),2.5,luecke=lambda M,A,B:ist(*M,BLD|ROAD|PROP))
        if k=='Y':
            g=Polygon(P).buffer(0);q=random.Random(int(g.area));I=g.buffer(-2.2);I=I if not I.is_empty else g;x0,y0,x1,y1=I.bounds;da=[]
            for t,r in(('spielturm',2.9),('schaukel',2.7),('sandkasten',2.),('wippe',1.9),('federtier',1.2),('federtier',1.2),('bank',1.),('bank',1.),('picknick',1.3),('papierkorb',.6)):
                for _ in range(160):
                    x=(q.uniform(x0,x1),q.uniform(y0,y1))
                    if I.contains(Point(x)) and all(math.dist(x,a)>r+s for a,s in da) and frei(*x,.8,ROAD|BLD|PROP):v=np.array(I.centroid.coords[0])-x;put(t,*x,yawf(*v) if t in('bank','papierkorb') else q.uniform(0,6.28));da.append((x,r));n[t]+=1;break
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
def feld_wald():
    n=collections.Counter();q=random.Random(9);RDG=unary_union([LineString(c['p']) for c in CH if c['k'] in('secondary','tertiary','residential','track','unclassified')])
    A=[Polygon(P).buffer(0) for k,P in m['areas'] if k in('A','M')];A=sorted([g for g in A if g.area>6000],key=lambda g:g.distance(Point(0,600)));cnt=0
    for i,g in enumerate(A):
        if q.random()>.34 or cnt>17:continue
        for p in geoms(g):
            if p.area<6000:continue
            r=np.array(p.minimum_rotated_rectangle.exterior.coords)[:4];a,b=r[1]-r[0],r[2]-r[1]
            if np.hypot(*a)<np.hypot(*b):a,b=b,a
            u,v=a/np.hypot(*a),b/np.hypot(*b);c=np.array(p.centroid.coords[0]);I=p.buffer(-7);sil=q.random()<.3;k=0;yw=math.atan2(-u[1],u[0])
            for e in np.arange(-q.choice((2,3))*21,64,21.):
                for d in np.arange(-150,150,q.uniform(24,34)):
                    x=c+u*(d+q.uniform(-4,4))+v*(e+q.uniform(-1.5,1.5))
                    if k<26 and I.contains(Point(x)) and frei(*x,.9,255) and (CHM is None or CHM[int(x[1]+H/2),int(x[0]+W/2)]<.8):put('siloballen' if sil else 'strohballen',*x,yw+PI/2+q.uniform(-.3,.3),cu=(*lin('#dfe6dc' if q.random()<.7 else '#b6cfb0'),0) if sil else(0,0,0,0));k+=1;n['ballen']+=1
            cnt+=k>3
    F=[Polygon(P).buffer(0) for k,P in m['areas'] if k=='F'];FU=unary_union(F)
    for ci,c in enumerate(CH):
        if c['k']!='track' or c['s'][-1]<80:continue
        for u in np.arange(25,c['s'][-1]-15,70.):
            i=min(int(np.searchsorted(c['s'],u)),len(c['p'])-1);x=c['p'][i]
            if not FU.contains(Point(x)) or q.random()>.16:continue
            t=tang(c,i);sd=q.choice((1,-1));nn=np.array([-t[1],t[0]])*sd;p=x+nn*(c['w'][i]/2+1.6)
            if all(frei(*(p+t*a),.6,ROAD|PATH|BLD|PROP) for a in(-1.8,0,1.8)):
                for j in range(q.choice((1,2,2,3))):
                    e=p+t*j*4.3
                    if frei(*e,.8,ROAD|PATH|BLD|PROP):put('holzstapel',*e,yawf(*-nn));kasten(*e,yawf(*-nn),4.4,1.2);n['holz']+=1
    # Brennholz an Haeusern
    for k,i in enumerate(WB):
        if q.random()<.10:
            w=an_wand(i,2.6,.62,q)
            if w:put('holzstapel',*w[0],yawf(*w[1]),s=(.55,.8,.7));kasten(*w[0],yawf(*w[1]),2.4,.9);n['brennholz']+=1
    log('Feld/Wald',dict(n))
def gewerbe():
    n=collections.Counter();q=random.Random(5)
    for i,b in enumerate(BM):
        if b['f'] in(2112,2111,2140,2120,2723,2721,2050,2130) and b['a']>150:
            for _ in range(q.choice((1,2,3)) if b['f'] not in(2723,2721) else q.choice((0,1))):
                w=an_wand(i,1.6,.95,q)
                if not w:continue
                x,nn,t=w;a=q.random()
                if a<.4:
                    for j in range(q.randint(2,7)):put('palette',x[0]+q.uniform(-.03,.03),x[1]+q.uniform(-.03,.03),yawf(*nn)+q.uniform(-.05,.05),y=j*.146);n['palette']+=1
                elif a<.7:
                    for j in range(q.randint(3,8)):put('kiste',*(x+t*((j%3)-1)*.44),yawf(*nn)+q.uniform(-.08,.08),y=(j//3)*.285,cu=(*lin(q.choice(['#b3201f','#1e4f8f','#d8a01c','#2f6b3f'])),0));n['kiste']+=1
                else:put('container_1100',*(x+nn*.1),yawf(*nn),cu=(*lin(q.choice(['#2b2d2f','#2b2d2f','#1d4b86','#5a3b25'])),0));n['container']+=1
                kasten(*x,yawf(*nn),1.6,1.4)
    # Supermaerkte
    for x,z,cl in((-222.5,363.4,'#1f57a6'),(-205.5,428.1,'#d8a01c'),(-155.3,499.1,'#b3201f')):
        i=min(range(len(BM)),key=lambda k:ALLP[k].distance(Point(x,z)));w=None
        for _ in range(12):
            w=an_wand(i,3.4,3.2,q,.9)
            if w and ist(*(w[0]+w[1]*4),PARK|ROAD):break
        if not w:continue
        p,nn,t=w;yw=yawf(*nn);put('wagenbox',*p,yw);kasten(*p,yw,3.2,5.);n['wagenbox']+=1
        for o in(-.62,.05,.7):put('wagenreihe',*(p+t*o*1.),yw,cu=(*lin(cl),0));n['wagenreihe']+=1
        PK=[(a,e) for a in np.arange(p[0]-38,p[0]+38,2.) for e in np.arange(p[1]-38,p[1]+38,2.) if ist(a,e,PARK) and frei(a,e,.4,BLD|PROP|CAR)]
        for a,e in q.sample(PK,min(9,len(PK))):put('einkaufswagen',a+q.uniform(-.5,.5),e+q.uniform(-.5,.5),q.uniform(0,6.28),cu=(*lin(cl),0));n['einkaufswagen']+=1
    # Slalom auf dem Mitfahrerparkplatz + Baustelle im Gewerbegebiet
    P=[Polygon(P).buffer(0) for k,P in m['areas'] if k=='P'];g=max((p for p in P if p.distance(Point(410,-1650))<40),key=lambda p:p.area,default=None)
    big=sorted(P,key=lambda p:-p.area)[:14]
    for p in big:
        c=np.array(p.representative_point().coords[0]);r=np.array(p.minimum_rotated_rectangle.exterior.coords)[:4];a,b=r[1]-r[0],r[2]-r[1]
        if np.hypot(*a)<np.hypot(*b):a,b=b,a
        u=a/np.hypot(*a);best=[]
        for off in np.arange(-24,25,3.):
            v=np.array([-u[1],u[0]]);L=[]
            for d in np.arange(-32,32,4.5):
                x=c+v*off+u*d
                if p.buffer(-1.5).contains(Point(x)) and frei(*x,1.6,BLD|PROP|CAR|DRV):L.append(x)
                elif len(L)>len(best):best=L;L=[]
                else:L=[]
            if len(L)>len(best):best=L
        if len(best)>=6 and n['slalom']<5:
            for x in best[:10]:put('pylon',*x,q.uniform(0,6.28));n['pylon']+=1
            n['slalom']+=1
    # kleine Baustellen am Fahrbahnrand (Gehwegseite)
    bs=0
    for ci in q.sample(range(len(CH)),len(CH)):
        c=CH[ci]
        if c['k'] not in('residential','secondary') or c['s'][-1]<70 or bs>=7:continue
        i=len(c['p'])//2;t=tang(c,i)
        if not c['town'][i]:continue
        for sd in(1,-1):
            nn=np.array([-t[1],t[0]])*sd;d=c['w'][i]/2+.1
            while d<c['w'][i]/2+4 and ist(*(c['p'][i]+nn*d),ROAD|PARK):d+=.15
            C=c['p'][i]+nn*(d+.75)
            if all(frei(*(C+t*a),.55,ROAD|BLD|DRV|PROP) for a in(-7,-4.5,-2,0,2,4.5,7)):
                for a in(-7,7):put('absperrung',*(C+t*a),yawf(*(t*np.sign(a))));n['absperrung']+=1
                for a in(-5,-1.5,2.,5.5):put('bauzaun',*(C+t*a*.95+nn*.55),yawf(*-nn));n['bauzaun']+=1
                for a in(-5.5,-2.7,0,2.7,5.5):put('warnbake',*(C+t*a-nn*.45),yawf(*-(t*1.)));n['warnbake']+=1
                for a in(-3.6,3.4):put('pylon',*(C+t*a),q.uniform(0,6.28));n['pylon']+=1
                put('palette',*(C+t*.8),yawf(*nn)+.2);put('palette',*(C+t*.8),yawf(*nn)+.26,y=.146);kasten(*C,yawf(*nn),15.6,2.5);bs+=1;break
    log('Gewerbe/Baustellen',dict(n),'Baustellen',bs)
def garten():
    n=collections.Counter()
    for k,i in enumerate(WB):
        q=random.Random(i*17+1)
        if q.random()>.42:continue
        P=BPG[k];c=np.array(P.centroid.coords[0]);b=kette_bei(*c,('residential','secondary','tertiary','living_street','unclassified'),45)
        if b is None:continue
        v=c-CH[b[1]]['p'][b[2]];v/=max(np.hypot(*v),1e-6);R0=math.sqrt(P.area)*.5
        for _ in range(14):
            a=q.uniform(-1.3,1.3);d=np.array([v[0]*math.cos(a)-v[1]*math.sin(a),v[0]*math.sin(a)+v[1]*math.cos(a)]);x=c+d*(R0+q.uniform(3,6.5))
            if frei(*x,1.7,255) and gruen(*x)>.03 and (CHM is None or CHM[int(x[1]+H/2),int(x[0]+W/2)]<1.):
                cl=q.choice(['#e9e7df','#3f5f45','#6e6a63','#7a2a22','#d9d4c4']);put('gartentisch',*x,q.uniform(0,6.28),cu=(*lin(cl),0));n['tisch']+=1
                for j in range(q.choice((2,3,4))):
                    f=j*PI/2+q.uniform(-.25,.25);e=x+np.array([math.cos(f),math.sin(f)])*q.uniform(.75,1.05);put('gartenstuhl',*e,yawf(*(x-e))+q.uniform(-.3,.3),cu=(*lin(cl),0));n['stuhl']+=1
                if q.random()<.45:e=x+np.array([.75,-.5]);put('sonnenschirm',*e,q.uniform(0,6.28),cu=(*lin(q.choice(['#b3282d','#2f6b45','#1d4b86','#d98c1c','#e6dfcc'])),0));n['schirm']+=1
                kasten(*x,0,3,3);break
    # Altstadt: Kuebel, Poller, Sitzbaenke rund um die Plaetze
    pl=[Polygon(p) for p in gn.PLAZAS]
    for g in pl:
        e=g.buffer(-1.4)
        if e.is_empty or e.geom_type!='Polygon':continue
        L=e.exterior;q=random.Random(int(g.area))
        for u in np.arange(2,L.length,6.5):
            x=L.interpolate(u);x=(x.x,x.y)
            if frei(*x,.55,BLD|PROP|CAR):
                r=q.random()
                if r<.55:put('blumenkuebel',*x,q.uniform(0,6.28),s=q.uniform(.85,1.1));kasten(*x,0,1,1);n['kuebel']+=1
                elif r<.75:v=np.array(g.centroid.coords[0])-x;put('bank',*x,yawf(*v));kasten(*x,0,1.8,1.);n['bank']+=1
    AR=ALT.buffer(10)
    for ci,c in enumerate(CH):
        if c['k'] not in('residential','living_street','secondary','footway'):continue
        q=random.Random(ci)
        for u in np.arange(5,c['s'][-1]-4,11.):
            i=min(int(np.searchsorted(c['s'],u)),len(c['p'])-1)
            if not AR.contains(Point(c['p'][i])) or q.random()>.55:continue
            t=tang(c,i);sd=q.choice((1,-1));nn=np.array([-t[1],t[0]])*sd;d=c['w'][i]/2+.3
            while d<c['w'][i]/2+3 and ist(*(c['p'][i]+nn*d),ROAD):d+=.15
            x=c['p'][i]+nn*(d+.55);ty=q.choice(('blumenkuebel','blumenkasten','poller_alt','poller_alt','blumenkuebel'))
            if frei(*x,.5,ROAD|BLD|DRV|PROP|CAR):put(ty,*x,yawf(*-nn),s=.8 if ty=='blumenkuebel' else 1.);kasten(*x,0,1,1);n[ty]+=1
    # Grosses
    put('werbemast',432.6,-1454.2,.35);put('funkmast',613.8,410.9,.4);put('funkmast',-162.9,-1541.1,1.2);n['gross']=3
    for x,z in((-96,846),(-71,868),(-18,942),(6,868)):
        for e in((0,0),(3,0),(0,3),(-3,0),(0,-3)):
            if frei(x+e[0],z+e[1],.3,ROAD|BLD|PROP|DRV):L=random.Random(int(x)).sample(['i_Schloss_l','i_Marktplatz_r','i_Stadthalle_r','i_Schule_l','i_Sportzentrum_r','i_Friedhof_l'],3);schild(x+e[0],z+e[1],(0,1),L,unten=2.1,doppel=.6);n['innenwegweiser']+=1;break
    log('Garten/Altstadt',dict(n))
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
signs();ortstafeln();strassennamen();autobahn();ampeln();leitpfosten();planken();sport();moebel();gewerbe();zaeune();tonnen();feld_wald();garten();spur_raeumen()
# ============================================================ Schreiben
ty=sorted(INST);bufs=[];cells=[];gids=[];off=0;head={}
for t in ty:
    a=np.array(INST[t],np.float64);cx=np.floor((a[:,16]+W/2)/CELL).astype(int);cz=np.floor((a[:,17]+H/2)/CELL).astype(int);k=cz*(W//CELL)+cx;o=np.argsort(k,kind='stable');a,k=a[o],k[o];u,st,cn=np.unique(k,return_index=True,return_counts=True)
    head[t]=dict(n=len(a),o=off,c=len(cells));cells+=[(int(x),int(s),int(c)) for x,s,c in zip(u,st,cn)];head[t]['cn']=len(cells)-head[t]['c']
    bufs.append(a[:,:16].astype(np.float32));gids.append(np.c_[a[:,18],a[:,19]]);bs=a[:,[16,17]].astype(np.float32);bufs[-1]=bufs[-1];gids[-1]=np.c_[a[:,16],a[:,17],a[:,18],a[:,19]].astype(np.float32);off+=len(a)
os.makedirs(BK,exist_ok=True);A=np.vstack(bufs);Gd=np.vstack(gids);C=np.array(cells,np.int32)
with open(BK+'/props.bin','wb') as f:f.write(A.tobytes());f.write(Gd.tobytes());f.write(C.tobytes())
json.dump(dict(cell=CELL,nx=W//CELL,nz=H//CELL,n=len(A),cells=len(C),types=head,ampeln=AMP,ort=[[round(float(v),2) if not isinstance(v,str) else v for v in o] for o in ORT]),open(BK+'/props.json','w'),ensure_ascii=False,separators=(',',':'))
tris=sum(head[t]['n']*MOD[t]['tris'][2] for t in ty);log('auf Wahrzeichen-Grundstuecken weggelassen:',dict(NWZ));log('fertig:',len(A),'Teile,',len(ty),'Arten,',os.path.getsize(BK+'/props.bin')//1024,'KB, alles in LOD2:',tris,'Dreiecke');print({t:head[t]['n'] for t in ty})
