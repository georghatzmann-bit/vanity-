#!/usr/bin/env python3
"""LEBEN backen: Fahrspurnetz, Kreuzungsregeln, parkende Autos, Gehwege, Buslinie, Blitzer.
   python3 tools/bake_life.py            -> game/baked/leben/{netz.json, netz.bin, parkend.bin}      (~40 s)
   python3 tools/bake_life.py --bild X   -> zusaetzlich Uebersichtsbild (Ausschnitt x,z,radius,datei)
Braucht: game/data/{map,buildings_meta}.json, game/baked/props.json (Ampeln, freiwillig), game/assets/models/wahrzeichen/freiflaechen.json, game/assets/models/autos/autos.json"""
import json,math,sys,os,collections,heapq,numpy as np,shapely
from shapely import LineString,Polygon,Point,STRtree,box
from shapely.affinity import rotate,translate
from shapely.ops import unary_union
R_=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/game/';OUT=R_+'baked/leben/';os.makedirs(OUT,exist_ok=True)
MAP=json.load(open(R_+'data/map.json'));N=np.array(MAP['nodes'],float);RD=MAP['roads'];BM=json.load(open(R_+'data/buildings_meta.json'));rng=np.random.default_rng(71296)
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import ground_net;ground_net.gehweg_bits(RD,N)                    # Gehwege, die es laut Stadtplan nicht gibt
# DIE GEBAUTE FAHRBAHN: der Bodenbauer rundet Kurven (ground_net.smooth), die Rohpunkte der Karte liegen dort bis 8 m daneben. Spuren, Gehwege und Parker laufen darum
# auf derselben Linie wie die gebaute Strasse. Vorher fuhren Autos und Streife in Kurven neben der Fahrbahn durch Zaeune (Adlerweg, Falkenweg, Uhuweg, Am Klaffstein ...).
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));import bake_linie
bake_linie.FAHRBAR=('motorway','motorway_link','secondary','tertiary','residential','living_street','unclassified','service','busway','rest_area','track');BOGEN=bake_linie.linie(MAP)
def gebaut(kn):
    """Knotenliste -> Punkte auf der gebauten Fahrbahn und zu jedem Teilstueck die Nummer der Kante"""
    p=[N[kn[0]]];e=[]
    for i,(a,b) in enumerate(zip(kn,kn[1:])):
        z=np.array(BOGEN.get('%d,%d'%(min(a,b),max(a,b)),[])).reshape(-1,2);z=z if a<b else z[::-1]
        for q in [*z,N[b]]:p.append(np.asarray(q,float));e.append(i)
    return np.array(p),np.array(e,int)
GB=lambda r:gebaut(r['p'])[0]
hyp=lambda v:float(np.hypot(*v))
rechts=lambda d:np.stack([-d[...,1],d[...,0]],-1)
RANG=dict(motorway=8,motorway_link=4,secondary=5,tertiary=4,residential=2,living_street=1,busway=1,service=0)
# ================================================================ Strassen, die der Verkehr nutzt
BLD=[Polygon(b['p']).buffer(0) for b in BM];BT=STRtree(BLD);BC=np.array([[*b['c']] for b in BM],float)
from scipy.spatial import cKDTree
BK=cKDTree(BC);innen=lambda p:len(BK.query_ball_point(p,96))>=12
def nutzt(r):
    k=r['k']
    if k not in RANG or r.get('pr') and k!='busway':return False
    if k=='service':return 'n' in r and r['w']>=3.5 and not r.get('sv')
    return bool(r.get('o')) or r['w']>=4.2
def tempo(r,p):
    if r.get('v'):return float(r['v'])
    k=r['k'];return dict(motorway=125.,motorway_link=62.,residential=30. if innen(p) else 50.,living_street=12.,service=25.,busway=30.).get(k) or (50. if innen(p) else 90.)
def spuren(r):
    """seitlicher Versatz je Spur (rechts +) in Fahrtrichtung vorwaerts / rueckwaerts; aeusserste rechte Spur zuerst"""
    w,l,o,k=r['w'],r.get('l') or 0,r.get('o') or 0,r['k'];h=w/2
    if 'sp' in r:return [r['sp']]                                  # Haeuser stehen in echt so eng, dass die Spuren zur Mitte ruecken (daten/boden.json strassen)
    if k=='motorway':return [-(h-1-3.6*(i+.5)) for i in range(l or 3)][::-1]
    if o:return [w/4,-w/4] if l>=2 and w>=5.8 else [0.]
    if k=='secondary' and l==3:return [h*.67]
    if l==4:return [h*.74]
    return [max(0,min(w*.25 if w<9 else h-1.9,h-1.12))]
nb=collections.defaultdict(dict)                                   # Knoten -> Nachbar -> (Strasse, vorwaerts?)
for ri,r in enumerate(RD):
    if not nutzt(r):continue
    for a,b in zip(r['p'],r['p'][1:]):
        if a!=b:nb[a][b]=(ri,1);nb[b][a]=(ri,-1)
def darf(a,b):
    ri,s=nb[a][b];o=RD[ri].get('o') or 0;return o==0 or o==s
def sig(a,b):
    ri,s=nb[a][b];r=RD[ri];o=(r.get('o') or 0)*s;return (o,r['k'].startswith('motorway'),bool(r.get('j')),len(spuren(r)))
def kreuz(n):
    if len(nb[n])!=2:return True
    a,b=nb[n];s1,s2=sig(a,n),sig(n,b);return s1!=s2
KN={n for n in list(nb) if kreuz(n)}
ZUEGE=[];ges=set()
for n in KN:
    for m in nb[n]:
        if (n,m) in ges:continue
        k=[n,m]
        while k[-1] not in KN:
            x=[q for q in nb[k[-1]] if q!=k[-2]]
            if not x:break
            k.append(x[0])
        ges.add((k[0],k[1]));ges.add((k[-1],k[-2]));ZUEGE.append(k)
print('Kreuzungen',len(KN),'Zuege',len(ZUEGE))
# ================================================================ Spuren
def raster(p,ab=1.):
    s=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))];n=max(2,int(round(s[-1]/ab))+1);u=np.linspace(0,s[-1],n);return np.c_[np.interp(u,s,p[:,0]),np.interp(u,s,p[:,1])],u,s
def glatt(p,k):
    p=p.copy()
    for _ in range(k):p[1:-1]=(p[:-2]+2*p[1:-1]+p[2:])/4
    return p
def lang(p):return float(np.hypot(*np.diff(p,axis=0).T).sum())
def richt(p,i):
    d=(p[min(len(p)-1,3)]-p[0]) if i==0 else (p[-1]-p[max(0,len(p)-4)]);return d/max(hyp(d),1e-6)
class S:pass
SP=[];EIN=collections.defaultdict(list);AUS=collections.defaultdict(list);zug_info={}
def beim(n):                                                       # Halbbreiten der anderen Strassen an n
    return {m:RD[nb[n][m][0]]['w']/2 for m in nb[n]}
def kuerzen(n,m,p_ab,laenge):
    """Wie weit endet die Spur vor dem Knoten n (Zug laeuft von n nach m)"""
    r=RD[nb[n][m][0]]
    if len(nb[n])<2:return 0.
    if r['k']=='motorway':t=32.
    elif len(nb[n])==2:t=5.
    else:
        t=2.5
        for q,h in beim(n).items():
            if q==m:continue
            d=N[q]-N[n];d/=max(hyp(d),1e-6);c=abs(float(d[0]*p_ab[1]-d[1]*p_ab[0]))
            if c>.35:t=max(t,min(14.,h/max(c,.4)+(2.2 if not r.get('j') else .8)))
            elif float(d@p_ab)>.7:t=max(t,min(16.,h*2.2))
        if r.get('j'):t=min(t,4.5)
    return min(t,laenge*(.40 if r['k']!='motorway' else .30))
for z in ZUEGE:
    P,kn_=gebaut(z);keep=np.r_[True,np.hypot(*np.diff(P,axis=0).T)>.05];P=P[keep];kn_=kn_[keep[1:]]
    if len(P)<2:continue
    L=lang(P);p,u,s=raster(P,1.);p=glatt(p,6 if L>12 else 2)
    if len(p)<2:continue
    seg=np.clip(np.searchsorted(s,u,'right')-1,0,len(P)-2);segr=[nb[z[i]][z[i+1]][0] for i in kn_]
    d0=richt(p,0);d1=-richt(p,1)
    for vor in (1,-1):
        a,b=(z[0],z[1]) if vor==1 else (z[-1],z[-2])
        if not darf(a,b):continue
        q=p if vor==1 else p[::-1];g=seg if vor==1 else seg[::-1];d=np.gradient(q,axis=0) if len(q)>2 else np.repeat(np.diff(q,axis=0),2,0);d/=np.maximum(np.hypot(*d.T),1e-6)[:,None];nr=rechts(d)
        rr=[RD[segr[i]] for i in g];off=[spuren(r) for r in rr];ns=min(len(o) for o in off)
        t0=kuerzen(a,b,d0 if vor==1 else d1,L);e,f=(z[-1],z[-2]) if vor==1 else (z[0],z[1]);t1=kuerzen(e,f,d1 if vor==1 else d0,L)
        for li in range(ns):
            o=np.array([x[li] for x in off]);
            if len(o)>12:o=np.convolve(np.pad(o,6,'edge'),np.ones(13)/13,'valid')
            q2=q+nr*o[:,None]
            if len(q2)>8:q2=glatt(q2,4)
            i0=int(round(t0*(len(q)-1)/L));i1=len(q)-1-int(round(t1*(len(q)-1)/L));i1=max(i1,i0+1);x=S();x.p=q2[i0:i1+1]
            if len(x.p)<2:continue
            x.von,x.nach,x.li,x.ns=a,e,li,ns;x.r=[segr[i] for i in g[i0:i1+1]];r=RD[x.r[len(x.r)//2]];x.r1=RD[x.r[-1]];x.k=r['k'];x.j=bool(r.get('j'));x.name=r.get('n') or r.get('r') or '';x.w=float(r['w']);x.v=[tempo(RD[i],y) for i,y in zip(x.r,x.p)];x.art=0;x.bus=x.k=='busway';x.schmal=not r.get('o') and r['w']<4.9
            x.id=len(SP);SP.append(x);EIN[e].append(x);AUS[a].append(x);zug_info.setdefault((a,b),[]).append(x)
print('Spuren',len(SP),'km',round(sum(lang(x.p) for x in SP)/1000,1))
# ================================================================ Verbindungen ueber Kreuzungen
def bogen(a,b):
    p0,p1=a.p[-1],b.p[0];d0,d1=richt(a.p,1),richt(b.p,0);D=hyp(p1-p0)
    if D<.05:return None
    c=D*(.36+.05*(1-float(d0@d1)));n=max(3,int(D*1.2)+2);t=np.linspace(0,1,n)[:,None];P=((1-t)**3)*p0+3*((1-t)**2)*t*(p0+d0*c)+3*(1-t)*t*t*(p1-d1*c)+t**3*p1;return raster(P,1.)[0]
VB=[]
for n in KN:
    for a in EIN[n]:
        da=richt(a.p,1);az={x.von for x in [a]}
        zurueck=None
        for b in AUS[n]:
            # nicht wenden (gleiche Strasse zurueck)
            if a.von==b.nach and not (a.j or b.j) and len(nb[n])>1 and float(da@richt(b.p,0))<-.6:continue
            if a.von==b.nach and float(da@richt(b.p,0))<-.85:continue
            db=richt(b.p,0);w=float(da@db)
            if w<-.80 or (a.j and b.j and w<-.2):continue
            if a.k=='motorway' and b.k=='motorway':
                # Spuren von links zaehlen; aeusserste rechte darf ein-/ausfaedeln
                l0,l1=a.ns-1-a.li,b.ns-1-b.li
                if l0!=l1 and not (l0==l1+1 and l0==a.ns-1 and a.ns>b.ns) and not (l1==l0+1 and l0==a.ns-1 and b.ns>a.ns):continue
            elif 'motorway' in (a.k,b.k):
                if (a if a.k=='motorway' else b).li!=0 or w<.6:continue
            elif a.ns>1 and b.ns>1 and a.li!=b.li:continue
            elif a.ns>1 and b.ns==1 and w>.8 and a.li!=0:continue
            p=bogen(a,b)
            if p is None:continue
            v=S();v.p=p;v.a,v.b=a,b;v.w=float(np.degrees(np.arctan2(da[0]*db[1]-da[1]*db[0],w)));v.id=len(SP)+len(VB);v.konf=[];v.n=n;VB.append(v)   # w > 0: nach rechts (z nach Sueden)
print('Verbindungen',len(VB))
def entspannen():
    """Fahrlinien ueber die Knoten hinweg ausrunden: Die Karte knickt an Knoten und Inseln um 5 bis 30 Grad hin und wieder zurueck, ein Fahrer faehrt dort glatt durch.
    Zusammenhaengende Spuren (geradeaus) werden als eine Linie geglaettet, seitlich hoechstens 0,3 bis 0,5 m neben der alten. Alle anderen Verbindungen werden neu gezogen."""
    gerad=[v for v in VB if abs(v.w)<38 and 'motorway' not in (v.a.k,v.b.k) and not v.a.j and not v.b.j]
    note=lambda v:abs(v.w)+(0 if v.a.name==v.b.name else 25)+12*abs(RANG[v.a.k]-RANG[v.b.k])
    vor={};nach={}
    for v in gerad:
        if v.a.id not in nach or note(v)<note(nach[v.a.id]):nach[v.a.id]=v
        if v.b.id not in vor or note(v)<note(vor[v.b.id]):vor[v.b.id]=v
    paar={i:v for i,v in nach.items() if vor.get(v.b.id) is v};hinten={v.b.id for v in paar.values()};fest=set();groesste=0.;n=0
    ringe=[];offen=[a for a in SP if a.id in paar and a.id not in hinten];gesehen=set()
    for a in offen+[a for a in SP if a.id in paar]:
        if a.id in gesehen:continue
        k=[a];gesehen.add(a.id)
        while k[-1].id in paar and paar[k[-1].id].b.id not in gesehen:v=paar[k[-1].id];k+=[v,v.b];gesehen.add(v.b.id)
        if len(k)>1:ringe.append(k)
    for k in ringe:
        O=np.vstack([k[0].p]+[x.p[1:] for x in k[1:]]);u=np.r_[0,np.cumsum(np.hypot(*np.diff(O,axis=0).T))]
        if u[-1]<12:continue
        m=int(u[-1]/.5)+1;t=np.linspace(0,u[-1],m);R=np.stack([np.interp(t,u,O[:,0]),np.interp(t,u,O[:,1])],1)
        w=np.concatenate([np.full(len(x.p)-(i>0),min(x.a.w,x.b.w) if hasattr(x,'a') else x.w) for i,x in enumerate(k)]);g=np.interp(t,u,np.clip((w-4.6)*.18,.12,.5))
        g=np.minimum(g,np.minimum(t,u[-1]-t)*.08);kern=np.exp(-.5*(np.arange(-24,25)*.5/4.)**2);kern/=kern.sum();X=R.copy()
        for _ in range(40):
            Y=np.pad(X,((24,24),(0,0)),'reflect',reflect_type='odd') if m>25 else np.pad(X,((24,24),(0,0)),'edge');Y=np.stack([np.convolve(Y[:,i],kern,'valid') for i in(0,1)],1)
            D=Y-R;l=np.hypot(*D.T);X=R+D*np.minimum(1.,g/np.maximum(l,1e-9))[:,None]
        for _ in range(12):X[1:-1]=(X[:-2]+2*X[1:-1]+X[2:])/4
        groesste=max(groesste,float(np.hypot(*(X-R).T).max()));P=np.stack([np.interp(u,t,X[:,0]),np.interp(u,t,X[:,1])],1);i=0
        for x in k:x.p=P[i:i+len(x.p)].copy();i+=len(x.p)-1;n+=1
        fest|={id(x) for x in k if hasattr(x,'a')}
    for v in VB:
        if id(v) in fest:continue
        q=bogen(v.a,v.b)
        if q is not None:v.p=q
    for x in SP+VB:                                                # Punkte wieder in gleichem Abstand: innen und aussen in Kurven lagen sie enger oder weiter, die Wagen wurden dort scheinbar ploetzlich 6 % schneller
        u=np.r_[0,np.cumsum(np.hypot(*np.diff(x.p,axis=0).T))];t=np.linspace(0,u[-1],len(x.p));x.p=np.stack([np.interp(t,u,x.p[:,0]),np.interp(t,u,x.p[:,1])],1)
    print('Entspannt',len(ringe),'Zuege aus',n,'Teilen, seitlich hoechstens',round(groesste,2),'m')
entspannen()
# ================================================================ Vorfahrt
neg=[(q[0],np.array(q[1:3],float)) for q in MAP['pts'] if q[0] in('give_way','stop','sign:205')]
for a in SP:a.rang=10 if a.j else RANG[a.r1['k']];a.neben=False
for art,p in neg:
    best=None
    for a in SP:
        if hyp(a.p[-1]-p)>34 or len(nb[a.nach])<3 and not any(b.k!=a.k for b in AUS[a.nach]):continue
        d=np.hypot(*(a.p-p).T);i=int(d.argmin());rest=(len(a.p)-1-i);dd=d.min()+rest*.25
        if d.min()<4.2 and (best is None or dd<best[0]):best=(dd,a)
    if best:
        for a in SP:
            if a.nach==best[1].nach and a.von==best[1].von:a.rang=-1;a.neben=True
AMP=[]
if os.path.exists(R_+'baked/props.json'):AMP=json.load(open(R_+'baked/props.json')).get('ampeln',[])
for a in SP:a.amp=None
for ai,A in enumerate(AMP):
    p,d=np.array(A['p']),np.array(A['d'])
    for a in SP:
        q=np.hypot(*(a.p-p).T);i=int(q.argmin())
        if q[i]>5.5:continue
        t=a.p[min(i+1,len(a.p)-1)]-a.p[max(0,i-1)];t/=max(hyp(t),1e-6)
        if float(t@d)>.72:a.amp=[ai,max(.5,i-1.2)];a.rang=7
print('Ampelspuren',[(a.id,a.amp,a.name) for a in SP if a.amp])
T=STRtree([LineString(v.p) for v in VB]);nk=0
for v in VB:
    L=LineString(v.p)
    for j in T.query(L.buffer(2.3)):
        o=VB[j]
        if o.id<=v.id or o.a is v.a:continue
        if ('motorway' in (v.a.k,v.b.k))!=('motorway' in (o.a.k,o.b.k)):continue
        if v.b is not o.b and (v.b is o.a or o.b is v.a):continue
        D=np.hypot(v.p[:,None,0]-o.p[None,:,0],v.p[:,None,1]-o.p[None,:,1]);m=D<2.35
        if v.a.k=='motorway' and o.a.k=='motorway' and v.b is not o.b:continue
        if not m.any():continue
        i=np.nonzero(m.any(1))[0];k=np.nonzero(m.any(0))[0];da,do=richt(v.a.p,1),richt(o.a.p,1);c=float(da@do);ra=float(do@rechts(da))
        # wer wartet? 1 = v wartet, 2 = o wartet, 0 = keiner (nur nicht hineinfahren, wenn belegt)
        rv,ro=v.a.rang,o.a.rang;w=0
        if v.n==o.n and rv!=ro:w=1 if rv<ro else 2
        elif v.n!=o.n:w=1 if rv<ro else (2 if ro<rv else 0)
        elif c<-.5:                                                # Gegenverkehr: Linksabbieger warten
            vl,ol=v.w<-35,o.w<-35
            w=1 if vl and not ol else (2 if ol and not vl else 0)
        elif c>.7 and v.b is o.b:                                  # Reissverschluss: wer die Spur wechselt, wartet
            vw,ow=abs(v.w)+hyp(v.p[-1]-v.p[0]-da*float((v.p[-1]-v.p[0])@da))*4,abs(o.w)+hyp(o.p[-1]-o.p[0]-do*float((o.p[-1]-o.p[0])@do))*4;w=1 if vw>ow else 2
        elif rv==7:w=0
        elif ra<-.35:w=1                                           # o kommt von rechts
        elif ra>.35:w=2
        n_=(len(v.p)-1)/max(L.length,.01);n2=(len(o.p)-1)/max(lang(o.p),.01)
        a0,a1,b0,b1=i[0]/n_,i[-1]/n_,k[0]/n2,k[-1]/n2;nk+=1
        v.konf.append([o.id,round(a0,1),round(a1,1),round(b0,1),round(b1,1),1 if w==1 else (2 if w==2 else 0)]);o.konf.append([v.id,round(b0,1),round(b1,1),round(a0,1),round(a1,1),1 if w==2 else (2 if w==1 else 0)])
# Haltelinie zurueckversetzen, wenn der wartende Wagen sonst in die Fahrlinie des Vorfahrtberechtigten ragt
for v in VB:
    v.hl=0.
    for f in v.konf:
        if f[5]!=1:continue
        # nur Fahrlinien zaehlen, die quer zu unserer Spur laufen (die Gegenspur daneben nicht)
        o=VB[f[0]-len(SP)];Q=np.vstack([o.a.p[-12:],o.p,o.b.p[:12]]);R=np.gradient(Q,axis=0);R/=np.maximum(np.hypot(*R.T),1e-6)[:,None];da=richt(v.a.p,1);Q=Q[R@da>-.86];k=0
        if not len(Q):continue
        while k<min(16,len(v.a.p)-4) and np.hypot(*(Q-v.a.p[-1-k]).T).min()<2.6:k+=1
        v.hl=max(v.hl,k*lang(v.a.p)/max(1,len(v.a.p)-1))
print('Konflikte',nk,'versetzte Haltelinien',sum(1 for v in VB if v.hl>.5),'hoechstens',max(v.hl for v in VB))
# ================================================================ Tempo aus Kurven, Sackgassen aussortieren
def profil(p,v):
    v=np.array(v,float)/3.6;n=len(p)
    if n>4:
        k=np.zeros(n);h=3 if n>8 else 1
        for i in range(h,n-h):
            a,b=p[i]-p[i-h],p[i+h]-p[i];l=(hyp(a)+hyp(b))/2;k[i]=abs(math.atan2(a[0]*b[1]-a[1]*b[0],float(a@b)))/max(l,.3)
        k[:h]=k[h];k[n-h:]=k[n-h-1];k=np.convolve(np.pad(k,1,'edge'),np.ones(3)/3,'valid');v=np.minimum(v,np.sqrt(2.3/np.maximum(k,1e-4)))
    ds=lang(p)/max(1,n-1);v=np.maximum(v,2.2)
    for i in range(n-2,-1,-1):v[i]=min(v[i],math.sqrt(v[i+1]**2+2*1.7*ds))
    return v
nx=collections.defaultdict(list)
for v in VB:nx[v.a.id].append(v)
TOR={n for n in nb if len(nb[n])==1 and (abs(N[n][0])>1380 or abs(N[n][1])>1950) and RD[list(nb[n].values())[0][0]]['k'] in('secondary','tertiary','motorway')}   # hier geht die Strasse am Kartenrand weiter
gut={a.id for a in SP if not a.bus}
aus={a.id for a in SP if a.nach in TOR}
while True:                                                        # Spuren ohne Fortsetzung raus, ausser am Kartenrand
    weg={i for i in gut if i not in aus and not any(v.b.id in gut for v in nx[i])}
    if not weg:break
    gut-=weg
pre=collections.defaultdict(list)
for v in VB:pre[v.b.id].append(v.a.id)
ein={a.id for a in SP if a.von in TOR}
while True:
    weg={i for i in gut if i not in ein and not any(q in gut for q in pre[i])}
    if not weg:break
    gut-=weg
for a in SP:
    if a.k=='motorway_link' and a.id not in gut:print('  Rampe ohne Verkehr',a.id,a.p[0].round().tolist(),a.p[-1].round().tolist(),'nach',[(v.b.k,round(v.w)) for v in nx[a.id]],'von',[SP[i].k for i in pre[a.id]],'aus',[(b.k,round(float(richt(a.p,1)@richt(b.p,0)),2)) for b in AUS[a.nach]])
print('Verkehrsspuren',len(gut),'km',round(sum(lang(a.p) for a in SP if a.id in gut)/1000,1),'Rand aus/ein',len(aus&gut),len(ein&gut))
alle=SP+VB;buf=[];off=0;js=[]
for x in alle:
    q=x.p;l=lang(q)
    if isinstance(x,S) and x in VB if False else hasattr(x,'konf'):v=np.linspace(x.a.v[-1],x.b.v[0],len(q))
    else:v=np.array(x.v)
    vp=profil(q,v);x.l=l;x.vp=vp
    buf.append(np.c_[q,vp].astype('f4'));x.o=off;off+=len(q)
# ================================================================ Bus: Haltestellen auf Spuren legen, Linie als Rundkurs
def naechste(p,seite=True,R=9.,nur=None):
    best=None
    for a in SP:
        if nur and a.k not in nur:continue
        if np.abs(a.p-p).max(1).min()>R+4:continue
        d=np.hypot(*(a.p-p).T);i=int(d.argmin());t=a.p[min(i+1,len(a.p)-1)]-a.p[max(0,i-1)];t/=max(hyp(t),1e-6);s=float((p-a.p[i])@rechts(t));e=d[i]+(0 if s>-.6 or not seite else 9)
        if d[i]<R and (best is None or e<best[0]):best=(e,a,i,t)
    return best
halte=[]
for q in MAP['pts']:
    if q[0]!='bus_stop':continue
    b=naechste(np.array(q[1:3],float),nur=('secondary','tertiary','residential','busway'))
    if b:halte.append([b[1].id,round(b[2]*b[1].l/max(1,len(b[1].p)-1),1),q[3] if len(q)>3 else ''])
adj=collections.defaultdict(list)
for v in VB:adj[v.a.id].append((v.b.id,v.id,SP[v.b.id].l+v.l+(40 if abs(v.w)>120 else 0)))
def suche(a,z):
    q=[(0,a,None)];von={}
    while q:
        d,x,v=heapq.heappop(q)
        if x in von:continue
        von[x]=v
        if x==z and d>0:break
        for y,vi,c in adj[x]:
            if y not in von:heapq.heappush(q,(d+c*(1.6 if SP[y].schmal else 1.),y,(x,vi)))
    if z not in von:return None
    o=[];x=z
    while von[x]:y,vi=von[x];o+=[x,vi];x=y
    return o[::-1]
folge=['Egelsee','Schafwäsche','See','Ludwig-Uhland-Schule','Brunnenstraße','Marktplatz','Leonberger Straße','Marktplatz','See','Schafwäsche','Egelsee'];linie=[];erst=None;akt=None
hs=collections.defaultdict(list)
for h in halte:hs[h[2]].append(h)
benutzt=set()
for nme in folge:
    c=[h for h in hs[nme] if SP[h[0]].k!='busway'];best=None
    for h in c:
        if akt is None:best=(0,h,[]);break
        w=suche(akt,h[0]) if akt!=h[0] else []
        if w is None:continue
        l=sum(alle[i].l for i in w)+(400 if tuple(h) in benutzt else 0)
        if best is None or l<best[0]:best=(l,h,w)
    if best is None:continue
    benutzt.add(tuple(best[1]));linie+=best[2]
    if akt is None:erst=best[1][0]
    akt=best[1][0]
w=suche(akt,erst) if erst is not None else None
linie=[erst]+linie+(w[:-1] if w else []) if erst is not None else []
print('Buslinie',len(linie),'Stuecke',round(sum(alle[i].l for i in linie)/1000,2),'km, Halte',len(benutzt),'geschlossen',w is not None)
# ================================================================ Blitzer (fest: 5 Saeulen, 1 mobil) – Mast rechts der Fahrbahn, blickt dem Verkehr entgegen
WUNSCH=[('Leonberger Straße',560,865,50),('Mönsheimer Straße',-560,250,50),('Pforzheimer Straße',-250,968,50),('L1134',150,-600,70),('Ortseingang Nord',-85,-60,50),('mobil Schulstraße',-330,560,30)]
blitz=[]
for name,x,z,lim in WUNSCH:
    b=naechste(np.array([x,z],float),False,60.,('secondary','tertiary') if 'mobil' not in name else ('residential','secondary'))
    if not b:print('kein Platz fuer',name);continue
    e,a,i,t=b;i=min(max(i,6),len(a.p)-3);best=None
    for j in range(max(4,i-60),min(len(a.p)-2,i+60)):                 # freie Stelle am Rand: nicht im Gebaeude, nicht auf einer anderen Fahrbahn
        t=a.p[j+1]-a.p[j-1];t/=hyp(t);q=a.p[j]+rechts(t)*(a.w/2-spuren(RD[a.r[j]])[0]+(2.2 if a.k=='secondary' else 1.6));P=Point(q)
        if any(BLD[k].distance(P)<.8 for k in BT.query(P.buffer(2))):continue
        if min(float(np.hypot(*(o.p-q).T).min()) for o in SP if o is not a and np.abs(o.p[0]-q).max()<400)<2.6:continue
        if best is None or abs(j-i)<best[0]:best=(abs(j-i),q,t,j)
    if best:v=max(a.v) if a.v else lim;blitz.append(dict(n=a.name or name,x=round(float(best[1][0]),2),z=round(float(best[1][1]),2),d=[round(float(c),3) for c in best[2]],spur=a.id,s=round(best[3]*a.l/(len(a.p)-1),1),limit=v,mobil='mobil' in name))
print('Blitzer',[(b['n'],b['x'],b['z'],b['limit']) for b in blitz])
for x in SP:
    js.append(dict(o=x.o,n=len(x.p),l=round(x.l,2),k=x.k,w=x.w,j=int(x.j),li=x.li,ns=x.ns,g=int(x.id in gut),nm=x.name,nx=[v.id for v in nx[x.id]],amp=x.amp,schmal=int(x.schmal),rang=x.rang,rand=int(x.id in aus),ein=int(x.id in ein),bus=int(x.bus)))
for v in VB:js.append(dict(o=v.o,n=len(v.p),l=round(v.l,2),a=v.a.id,b=v.b.id,w=round(v.w,1),h=round(v.hl,1),kf=v.konf))
F=np.vstack(buf)
# ================================================================ Parkende Autos
SWATH=unary_union([LineString(x.p).buffer(1.12,cap_style='flat') for x in alle if len(x.p)>1 and x.l>.3 and not(hasattr(x,'k') and x.k.startswith('motorway'))]);shapely.prepare(SWATH)
FB=unary_union([LineString(GB(r)).buffer(r['w']/2-.12) for r in RD if r['k'] in('secondary','tertiary','residential','motorway_link','busway') and not r.get('pr')]);shapely.prepare(FB)
AB=unary_union([LineString(GB(r)).buffer(r['w']/2+3) for r in RD if r['k'].startswith('motorway')]);shapely.prepare(AB)
A_=collections.defaultdict(list)
for k,p in MAP['areas']:
    if len(p)>3:A_[k.split(':')[0]].append(Polygon(p).buffer(0))
nein=unary_union(A_['F']+A_['A']+A_['W']+A_['S']+A_['Y']+A_['O']+A_['C']);shapely.prepare(nein);PA=A_['P'];PT=STRtree(PA);BU=shapely.prepared if False else None
WALD=nein
FREI={k:unary_union([Polygon(q).buffer(0) for q in v]) for k,v in json.load(open(R_+'assets/models/wahrzeichen/freiflaechen.json')).items()} if os.path.exists(R_+'assets/models/wahrzeichen/freiflaechen.json') else {}
FF=unary_union(list(FREI.values())) if FREI else Polygon();shapely.prepare(FF)
SG=[];SGr=[]
for ri,r in enumerate(RD):
    if r['k'] in RANG or r['k']=='track' and r['w']>=2.5:
        for a,b in zip(r['p'],r['p'][1:]):
            for x,y in zip(*(lambda q:(q[:-1],q[1:]))(gebaut([a,b])[0])):
                if hyp(x-y)>.3:SG.append(LineString([x,y]));SGr.append(ri)
ST=STRtree(SG)
AU=json.load(open(R_+'assets/models/autos/autos.json'));TYP=['klein','kompakt','kombi','suv','limo','transporter','oldie'];MASS={t:(AU[t]['L'],AU[t]['B'],AU[t]['bug'],AU[t]['heck']) for t in TYP+['zugmaschine','auflieger','anhaenger','traktor']}
def kiste(x,z,h,l,b):
    """h = Richtungsvektor nach vorn"""
    f=np.array(h)*l/2;q=np.array([-h[1],h[0]])*b/2;p=np.array([x,z]);return Polygon([p+f+q,p+f-q,p-f-q,p-f+q])
belegt=[];gitter=collections.defaultdict(list);PK=[];grund=collections.Counter()
def zelle(p):return int(p[0]//12),int(p[1]//12)
def kollidiert(K):
    c=zelle(K.centroid.coords[0])
    for i in range(-2,3):
        for j in range(-2,3):
            for o in gitter[c[0]+i,c[1]+j]:
                if o.distance(K)<.28:return True
    return False
DAT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/daten/';BEW=unary_union([shapely.Polygon(q).buffer(0) for q in json.load(open(DAT+'boden.json'))['beet']['flaechen']+[g['flaeche'] for g in json.load(open(DAT+'baeume_fest.json'))['gebuesch']]]);shapely.prepare(BEW)
def rein(x,z,h,t,strasse=0):
    l,b=MASS[t][0]+.1,MASS[t][1]+.06;K=kiste(x,z,h,l,b)
    if kollidiert(K) or strasse!=2 and BEW.intersects(K):return False                     # nie im Beet oder in belegten Straeuchern
    PK.append((x,z,math.atan2(-h[0],-h[1]),TYP.index(t) if t in TYP else len(TYP)+['zugmaschine','auflieger','anhaenger','traktor'].index(t),strasse));gitter[zelle((x,z))].append(K);return True
def wahl(q):return TYP[int(q.choice(7,p=[.20,.24,.20,.17,.10,.075,.015]))]
# --- Buchten der Parkplaetze (gleiches Raster wie die gemalten Linien in ground_marks.py)
BU=[]
for g in PA:
    if g.area<40 or FF.intersects(g.buffer(-1)) if FREI else False:continue
    r=g.minimum_rotated_rectangle
    if r.area<1 or g.area/r.area<.62:continue
    co=shapely.get_coordinates(r)[:4];e,f=co[1]-co[0],co[2]-co[1]
    if hyp(e)<hyp(f):co=np.roll(co,-1,0);e,f=co[1]-co[0],co[2]-co[1]
    a,b=hyp(e),hyp(f);e/=a;f/=b
    if b<3.3:
        n=max(1,round(a/5.8));BU+=[(co[0]+e*(a*(i+.5)/n)+f*b/2,e,g) for i in range(n)];continue
    rows=[(0,b,0)] if b<7.5 else [(0,b/2,-1),(b/2,b,1)] if b<13 else [(0,5,-1),(b-5,b,1)]+([(b/2-5,b/2,1),(b/2,b/2+5,-1)] if b>27 else []);n=max(1,round(a/2.5))
    for u,v,s in rows:
        for i in range(n):BU.append((co[0]+e*(a*(i+.5)/n)+f*(u+v)/2,f*(s if s else 1),g))
# Fahrgassen grosser Parkplaetze: beidseitig Senkrechtparker
GAS=unary_union([LineString(GB(r)).buffer(max(2.6,r['w']/2),cap_style='flat') for r in RD if r['k']=='service' and len(r['p'])>1]);shapely.prepare(GAS)
ng=0;RADW=unary_union([LineString(GB(r)).buffer(r['w']/2+.3) for r in RD if r['k'] in('footway','cycleway','path','pedestrian') and len(r['p'])>1]);MUEND=unary_union([LineString(GB(r)).buffer(r['w']/2+11.) for r in RD if r['k'] in('primary','secondary','tertiary') and len(r['p'])>1]);shapely.prepare(RADW);shapely.prepare(MUEND)      # vor der Radfurt und in der Einmuendung parkt niemand (Edeka-Einfahrt)
for r in RD:
    if r.get('sv')!='parking_aisle' or r.get('pr'):continue
    p,u,_=raster(GB(r),.5)
    if len(p)<8:continue
    for sd in(1,-1):
        i=3
        while i<len(p)-3:
            d=p[i+2]-p[i-2];d/=max(hyp(d),1e-6);h=rechts(d)*sd;c=p[i]+h*(2.75+2.35);K=kiste(*c,h,4.7,2.4)
            if not RADW.intersects(K) and not MUEND.intersects(K) and GAS.intersection(K).area<.4 and FB.intersection(K).area<.3 and SWATH.intersection(K).area<.01 and not FF.intersects(K) and not any(BLD[k].distance(K)<.4 for k in BT.query(K.buffer(.5))) and not nein.intersects(K) and not any(kiste(*o[0],o[1],4.6,2.3).intersects(K) for o in BU[-90:]):BU.append((c,h,None));ng+=1;i+=5
            else:i+=1
# McDonald's: gebaute Buchten (Lage und Raster wie blender/wz_mcd.py). Am Eingang bleiben Plaetze frei.
mc=lambda x,y:np.array([476.98+.785*x-.6194*y,-1194.3-(.6194*x+.785*y)]);md=lambda x,y:mc(x,y)-mc(0,0);MB=[]
for i in range(-2,19):
    x=-7.6+i*2.5+1.25
    if x+1.25<=43:MB.append((mc(x,-4.4),md(0,1.),4<x<16 if i>0 else None))      # None = immer besetzt: die Ecke am Beet (Foto 05/2023)
    if not any(w-.2<x<w+2.3 for w in(11.55,26.65)):MB.append((mc(x,-14.8),md(0,-1.),False))
q_=np.random.default_rng(24)
for c,h,fr in MB:
    h=h/hyp(h)
    if fr or fr is not None and q_.random()>.58:continue
    if q_.random()<.3:h=-h
    rein(*(c+h*q_.uniform(-.2,.2)+rechts(h)*q_.uniform(-.1,.1)),h,TYP[int(q_.choice(7,p=[.2,.24,.2,.17,.1,.075,.015]))],2)
# Einzeln belegte Autos (daten/boden.json 'autos', Luftbild): Parkplaetze ohne eigene Buchten, zum Beispiel rechts der Schlosshof-Einfahrt
q_=np.random.default_rng(31);A_=json.load(open(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))+'/daten/boden.json'))['autos']['liste']
print('Autos vom Luftbild',sum(rein(x,z,np.array([math.sin(math.radians(w)),-math.cos(math.radians(w))]),TYP[int(q_.choice(7,p=[.2,.24,.2,.17,.1,.075,.015]))],2) for x,z,w in A_),'von',len(A_))
# Lkw auf dem grossen Parkplatz am Motel und an der Tankstelle: Sattelzuege in einer Reihe
nl=0
for x,z in((848,-1371),(412,-1650)):
    g=[q for q in PA if q.distance(Point(x,z))<12]
    if not g:continue
    g=max(g,key=lambda q:q.area);r=shapely.get_coordinates(g.minimum_rotated_rectangle)[:4];e,f=r[1]-r[0],r[2]-r[1]
    if hyp(e)<hyp(f):r=np.roll(r,-1,0);e,f=r[1]-r[0],r[2]-r[1]
    a_,b_=hyp(e),hyp(f);e/=a_;f/=b_;print('Lkw-Platz',round(a_),round(b_),round(g.area));k=0
    for j in range(int(b_//19)):
        for i in range(int(a_//4.0)):
            c=r[0]+e*(4.0*(i+.5))+f*(19*j+1.);K=kiste(*(c+f*8.6),f,17.,2.8)
            if not g.buffer(.3).contains(K) or GAS.intersects(K) or FF.intersects(K) or any(BLD[k].distance(K)<1 for k in BT.query(K.buffer(1))) or kollidiert(K) or q_.random()<.3:continue
            PK.append((*(c+f*3.2),math.atan2(f[0],f[1]),7,3));PK.append((*(c+f*4.8),math.atan2(f[0],f[1]),8,3));nl+=1;k+=1
            for u in(2,8,14):gitter[zelle(c+f*u)].append(K)
            if k>=12:break
        if k>=12:break
print('Buchten an Fahrgassen',ng,'Lkw',nl)
bk=cKDTree(np.array([b[0] for b in BU])) if BU else None;bfrei=[True]*len(BU)
zfall=np.random.default_rng(5)
for x,z,yaw in MAP['cars']:
    p=np.array([x,z],float);P=Point(p)
    if abs(x)>1520 or abs(z)>2030:grund['rand']+=1;continue
    if AB.contains(P):grund['autobahn']+=1;continue
    if FF.contains(P):grund['wahrzeichen']+=1;continue
    # Bucht?
    if bk is not None:
        d,i=bk.query(p,k=6);ok=False
        for dd,ii in zip(d,i):
            if dd<(3.4 if BU[ii][2] is not None else 5.) and bfrei[ii]:
                c,h,_=BU[ii];h=h*(1 if zfall.random()<.62 else -1);t=wahl(zfall);q=c+h*zfall.uniform(-.25,.25)+rechts(h)*zfall.uniform(-.12,.12);w=zfall.normal(0,.022);h=np.array([h[0]*math.cos(w)-h[1]*math.sin(w),h[0]*math.sin(w)+h[1]*math.cos(w)]);K=kiste(*q,h,4.4,1.8)
                if SWATH.intersects(K) or FB.intersection(K).area>.5 or any(BLD[k].intersects(K) for k in BT.query(K)):continue
                if rein(*q,h,t,2):bfrei[ii]=False;ok=True;grund['bucht']+=1
                break
        if ok:continue
        if d[0]<4.5:grund['bucht belegt']+=1;continue
    if nein.contains(P):grund['wald/feld']+=1;continue
    if GAS.contains(P) and any(PA[k].contains(P) for k in PT.query(P)):grund['gasse']+=1;continue
    b=[BLD[k] for k in BT.query(P.buffer(16))]
    if any(q.contains(P) for q in b):grund['gebaeude']+=1;continue
    ks=ST.query(P.buffer(16));best=None
    for k in ks:
        d=SG[k].distance(P)
        if best is None or d<best[0]:best=(d,k)
    if best is None or best[0]>14 and not any(q.distance(P)<8 for q in b) and not any(PA[k].contains(P) for k in PT.query(P)):grund['abseits']+=1;continue
    h=np.array([-math.sin(yaw),-math.cos(yaw)]);r=RD[SGr[best[1]]];s=np.array(SG[best[1]].coords);t=s[1]-s[0];t/=hyp(t);typ=wahl(zfall);l,br=MASS[typ][0],MASS[typ][1];am=0
    if best[0]<r['w']/2+2.6 and r['k'] in('residential','secondary','tertiary','living_street','service'):
        c=s[0]+t*float((p-s[0])@t);q=p-c;sd=1. if float(q@rechts(t))>0 else -1.;off=max(abs(float(q@rechts(t))),r['w']/2-br/2-.15);laengs=abs(float(h@t))>.55 or r['w']>=5
        if laengs:
            h=t*sd;ho=None
            for ex in np.arange(0,1.7,.15):                               # vom Fahrstreifen wegruecken, notfalls halb auf den Gehweg
                y=c+rechts(t)*sd*(off+ex);K=kiste(*y,h,l,br)
                if not SWATH.intersects(K):ho=y;break
            if ho is None or r['k'] in('secondary','tertiary') and (r.get('o') or r.get('j') or r.get('l',2)>2 or not innen(p) or FB.intersection(kiste(*ho,h,l,br)).area>5.) or r.get('j'):grund['fahrbahn']+=1;continue
            p=ho;am=1 if zfall.random()<.9 else 1
            if zfall.random()<.12:h=-h
    if not am:
        kand=[]                                                        # an Hauswand oder Strasse ausrichten
        for q in b:
            if q.distance(P)<9:
                co=shapely.get_coordinates(q);e=np.diff(co,axis=0);le=np.hypot(*e.T);i=int(le.argmax());kand.append(e[i]/le[i])
        kand.append(t);bw=None
        for e in kand:
            for u in(e,rechts(e),-e,-rechts(e)):
                w=float(u@h)
                if bw is None or w>bw[0]:bw=(w,u)
        if bw[0]>math.cos(math.radians(24)):h=np.array(bw[1])
        if zfall.random()<.4:h=-h
        ho=None
        for dx,dz in [(0,0)]+[(m*math.cos(w),m*math.sin(w)) for m in(.5,1.,1.5) for w in np.arange(0,6.2,.785)]:
            y=p+(dx,dz);K=kiste(*y,h,l+.3,br+.3)
            if SWATH.intersects(K) or FB.intersection(K).area>.6 or GAS.intersection(K).area>1.2 or any(q.intersects(K) for q in b):continue
            ho=y;break
        if ho is None:grund['kein Platz']+=1;continue
        p=ho
    K=kiste(*p,h,l,br)
    if any(q.intersects(K) for q in b):grund['wand']+=1;continue
    if WALD.contains(Point(p)):grund['wald/feld']+=1;continue
    if rein(*p,h,typ,am):grund['strasse' if am else 'hof']+=1
    else:grund['doppelt']+=1
for ii,(c,h,g) in enumerate(BU):                                       # Laeden: etwa 45 % der Buchten belegt
    if bfrei[ii] and g is None and zfall.random()<.36:
        h=h*(1 if zfall.random()<.7 else -1)
        if rein(*(c+h*zfall.uniform(-.2,.2)),h,wahl(zfall),2):bfrei[ii]=False;grund['Laden']+=1
print('Parkend',len(PK),dict(grund))
# ================================================================ Gehwege fuer Passanten: Linien am Strassenrand und Fusswege im Ort
def ort(p):return len(BK.query_ball_point(p,70))>=6
PKK=STRtree([kiste(a[0],a[1],(-math.sin(a[2]),-math.cos(a[2])),4.6,1.9) for a in PK]);PKG=PKK.geometries
WEG=[]
def schieben(p,seite):
    """Punkte aus Haeusern und parkenden Autos schieben"""
    q=p.copy();gut_=np.ones(len(p),bool);d=np.gradient(p,axis=0) if len(p)>2 else np.repeat(np.diff(p,axis=0),2,0);d/=np.maximum(np.hypot(*d.T),1e-6)[:,None];nr=rechts(d)
    for i in range(len(p)):
        for o in (0,.35,.7,1.05,-.35,-.7,1.4,-1.05,1.8):
            x=p[i]+nr[i]*o*seite;P=Point(x)
            if any(BLD[k].distance(P)<.32 for k in BT.query(P.buffer(.4))) or any(PKG[k].distance(P)<.28 for k in PKK.query(P.buffer(.3))):continue
            q[i]=x;break
        else:gut_[i]=False
    return q,gut_
def weg_rein(p,art,knoten):
    st=0;m=[]
    for i,g in enumerate(knoten[2]):
        if g:m.append(p[i])
        if (not g or i==len(p)-1):
            if len(m)>=5:x=glatt(np.array(m),3);WEG.append((x,art))
            m=[]
for r in RD:
    k=r['k'];P=GB(r)
    if r.get('pr') or k not in('residential','secondary','tertiary','living_street','footway','steps','path'):continue
    if k in('footway','path','living_street') or r['w']<4.2 and k=='residential':ofs=[(0,1,1 if k!='living_street' else 2)] if k in('footway','path') else [(.8,1,2),(-.8,1,2)]
    elif k=='steps':continue
    else:
        s=r.get('s');s=3 if s is None else s;ofs=([(r['w']/2+.85,1,0)] if s&2 else [])+([(-(r['w']/2+.85),-1,0)] if s&1 else [])
    if lang(P)<5:continue
    p,u,_=raster(P,1.5);p=glatt(p,3)
    d=np.gradient(p,axis=0) if len(p)>2 else np.repeat(np.diff(p,axis=0),2,0);d/=np.maximum(np.hypot(*d.T),1e-6)[:,None]
    for o,seite,art in ofs:
        q=p+rechts(d)*o;m=np.array([ort(x) for x in q[::4]]).repeat(4)[:len(q)]
        if len(m)<len(q):m=np.r_[m,np.full(len(q)-len(m),m[-1] if len(m) else False)]
        if not m.any():continue
        q,g=schieben(q,seite)
        if art==0:g&=~np.array([SWATH.contains(Point(x)) for x in q])   # nicht auf der Fahrbahn anderer Strassen
        weg_rein(q,art,(0,0,g&m))
# Rundweg vor dem McDonald's und Marktplatz kommt aus Fusswegen; Anschluesse: Enden, die nah beieinander liegen
EN=np.array([x[0][0] for x in WEG]+[x[0][-1] for x in WEG]);ek=cKDTree(EN);nW=len(WEG);an=[]
for i in range(2*nW):
    c=[]
    for j in ek.query_ball_point(EN[i],15.):
        if j%nW==i%nW:continue
        s=LineString([EN[i],EN[j]])
        if any(BLD[k].intersection(s).length>.2 for k in BT.query(s)):continue
        c.append((s.length,j))
    an.append([int(j) for _,j in sorted(c)[:4]])
wl=[];wb=[];wo=0
for (p,art) in WEG:wl.append([wo,len(p),art]);wb.append(p.astype('f4'));wo+=len(p)
print('Gehwege',nW,'km',round(sum(lang(p) for p,_ in WEG)/1000,1),'ohne Anschluss',sum(1 for a in an if not a))
G=np.vstack(wb)
json.dump(dict(spuren=len(SP),teile=js,bus=dict(linie=linie,halte=halte),blitzer=blitz,wege=wl,an=an,fahr=len(F),gang=len(G)),open(OUT+'netz.json','w'),separators=(',',':'),default=lambda o:o.item() if hasattr(o,'item') else str(o))
open(OUT+'netz.bin','wb').write(F.astype('<f4').tobytes()+G.astype('<f4').tobytes())
# FESTE REGEL (tools/freiflaechen.py): neben geparkten Autos bleiben auf jeder Fahrbahn 2,2 m am Stueck frei
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));from freiflaechen import Fahrspur
_n=TYP+['zugmaschine','auflieger','anhaenger','traktor'];eng=Fahrspur().engstellen(np.array([kiste(a[0],a[1],(-math.sin(a[2]),-math.cos(a[2])),MASS[_n[a[3]]][0],MASS[_n[a[3]]][1]) for a in PK],object));print('Parkende Autos zu eng auf der Fahrbahn, weggenommen:',len(eng));PK=[a for i,a in enumerate(PK) if i not in eng]
Q=np.array(PK,'f4');open(OUT+'parkend.bin','wb').write(Q.astype('<f4').tobytes())
print({f:os.path.getsize(OUT+f)//1024 for f in('netz.json','netz.bin','parkend.bin')},'KB')
# ================================================================ Bild
if '--bild' in sys.argv:
    import cv2
    x0,z0,R,f=sys.argv[sys.argv.index('--bild')+1].split(',');x0,z0,R=float(x0),float(z0),float(R);M=1400;k=M/(2*R);im=np.full((M,M,3),245,np.uint8);t=lambda p:((np.asarray(p,float)-(x0-R,z0-R))*k*16).astype(np.int32)
    for r in RD:
        if r['k'] in RANG:cv2.polylines(im,[t(N[r['p']])],False,(205,205,205),max(1,int(r['w']*k)),cv2.LINE_AA,4)
    for b in BLD:
        for g in (b.geoms if hasattr(b,'geoms') else [b]):cv2.fillPoly(im,[t(shapely.get_coordinates(g.exterior))],(170,190,205),cv2.LINE_AA,4)
    for i,x in enumerate(SP):cv2.polylines(im,[t(x.p)],False,(200,90,20) if i in gut else (210,170,150),2,cv2.LINE_AA,4)
    for v in VB:cv2.polylines(im,[t(v.p)],False,(40,150,40) if v.a.rang>=5 else (30,30,220),1,cv2.LINE_AA,4)
    for x,_ in WEG:cv2.polylines(im,[t(x)],False,(200,60,200),1,cv2.LINE_AA,4)
    for a in PK:cv2.fillPoly(im,[t(shapely.get_coordinates(kiste(a[0],a[1],(-math.sin(a[2]),-math.cos(a[2])),4.4,1.8)))],{0:(40,40,40),1:(0,110,255),2:(0,160,120)}[a[4]],cv2.LINE_AA,4)
    for b in blitz:cv2.circle(im,tuple((t((b['x'],b['z']))//16).tolist()),9,(0,0,255),3)
    cv2.imwrite(f,im)
