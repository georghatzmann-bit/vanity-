#!/usr/bin/env python3
"""ZWEITAKT - misst Daecher aus dem amtlichen Hoehenmodell 2025 nach und schreibt daten/gebaeude_korrektur.json (nur Geometrie und Nummern).
Nur noetig, wenn neu gemessen wird; der Bau auf GitHub braucht das Ergebnis, nicht dieses Skript.
Braucht $ZT_NDOM (Ordner mit ndom25.npy, exg26.npy: 1 m, Zeile 0 = Nord), $ZT_ROH/out/dgm.npy, $ZT_SOLL (Bestandsaufnahme stadt_soll.json) $ZT_LOD2 (Ordner mit der unveraenderten buildings_meta.json aus dem LoD2, Stand Version 0.1) und daten/gebaeude_von_hand.json.
Neigung: an 178 unveraenderten Satteldaechern geeicht, das Hoehenmodell zeigt sie nur zu 82 Prozent, der First stimmt.
Aufruf: python3 tools/gebaeude_messen.py   danach tools/gebaeude_korrektur.py"""
import json,math,os,sys,numpy as np,shapely
from shapely.geometry import Polygon,MultiPolygon,Point,LineString,box
from shapely.ops import unary_union
from shapely.strtree import STRtree
W_=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));DATA=W_+'/game/data/';ROH=os.environ.get('ZT_ROH','.');NDP=os.environ['ZT_NDOM'];G=json.load(open(os.environ['ZT_SOLL']))['gebaeude'];HAND=json.load(open(W_+'/daten/gebaeude_von_hand.json'))
M=json.load(open(os.environ['ZT_LOD2']+'/buildings_meta.json'))[:3756];ND=np.load(NDP+'/ndom25.npy',mmap_mode='r');EX=np.load(NDP+'/exg26.npy',mmap_mode='r');DG=np.load(ROH+'/out/dgm.npy',mmap_mode='r');HG=np.fromfile(DATA+'height.r32',np.float32).reshape(2049,1537)
WOHN=(1010,1020,1122,1123,1131,1222);DAEMPF=.82
def poly(p):
    P=Polygon(p).buffer(0);return P if P.geom_type=='Polygon' else max(P.geoms,key=lambda q:q.area)
def H(x,z):
    fx=min(max((x+1536)*.5,0),1535.999);fz=min(max((z+2048)*.5,0),2047.999);i=int(fx);j=int(fz);a=fx-i;b=fz-j;h=HG
    return float((h[j,i]*(1-a)+h[j,i+1]*a)*(1-b)+(h[j+1,i]*(1-a)+h[j+1,i+1]*a)*b)
FP={m['i']:poly(m['p']) for m in M if len(m['p'])>2};IDS=list(FP);TR=STRtree([FP[i] for i in IDS])
def zellen(P,rand=.7,gruen=True):
    """Hoehen (y wie im Spiel) der 1-m-Zellen im Umriss, ohne Baumkronen"""
    x0,z0,x1,z1=P.bounds;i0,j0,i1,j1=int(np.floor(x0+1536)),int(np.floor(z0+2048)),int(np.ceil(x1+1536)),int(np.ceil(z1+2048));X,Z=np.meshgrid(np.arange(i0,i1)-1535.5,np.arange(j0,j1)-2047.5);s=slice(j0,j1),slice(i0,i1)
    for r in(rand,rand*.6,.25,0):
        q=P.buffer(-r)
        if q.is_empty:continue
        k=shapely.contains_xy(q,X,Z)
        if k.sum()>=4:break
    else:return None
    h=(np.nan_to_num(np.asarray(ND[s]))+np.asarray(DG[s])-380)[k];e=np.asarray(EX[s],float)[k];x,z=X[k],Z[k];b=(np.asarray(DG[s])-380)[k]
    if gruen and (e<16).sum()>=max(4,.5*len(e)):q=e<16;return x[q],z[q],h[q],b[q]
    return x,z,h,b
def rob(A,z):
    w=np.ones(len(z))
    for _ in range(5):
        s=np.sqrt(w);c=np.linalg.lstsq(A*s[:,None],z*s,rcond=None)[0];r=np.abs(z-A@c);k=1.4826*np.median(r)+.08;w=np.where(r<1.5*k,1,1.5*k/np.maximum(r,1e-6))**1.5
    return c,float(np.mean(np.minimum(np.abs(z-A@c),1.2)))
def achse(P):
    """Hauptrichtung aus den Kanten (laengengewichtet, modulo 90 Grad): Einheitsvektor der laengeren Seite"""
    e=np.asarray(P.exterior.coords);d=np.diff(e,axis=0);l=np.hypot(*d.T);a=np.arctan2(d[:,1],d[:,0]);a0=np.angle((l**1.5*np.exp(4j*a)).sum())/4;u=np.array([math.cos(a0),math.sin(a0)]);v=np.array([-u[1],u[0]]);c=np.asarray(P.exterior.coords)
    return (u,v) if np.ptp(c@u)>=np.ptp(c@v) else (v,-u)
def sattel(x,z,h,q,W0,W1):
    """First quer zu q: h = a - t*|w-w0|; liefert (rest, a, t, w0)"""
    w=x*q[0]+z*q[1];m=(W0+W1)/2;l=W1-W0;B=None
    for w0 in np.arange(m-.24*l,m+.241*l,.15):
        c,r=rob(np.c_[np.ones(len(h)),-np.abs(w-w0)],h);r+=.02*abs(w0-m)/l
        if c[1]>.1 and (B is None or r<B[0]):B=(r,c[0],c[1],w0)
    return B
def ebenen_sattel(a,t,w0,q):return [(a+t*w0,-t*q[0],-t*q[1]),(a-t*w0,t*q[0],t*q[1])]          # y = A + B*x + C*z, Dach = kleinste Ebene
def tiefe(P,q,w0,seite):
    """Abstand First - Traufe je Seite: haeufigste Lage der Kanten laengs zum First"""
    e=np.asarray(P.exterior.coords);d=np.diff(e,axis=0);l=np.hypot(*d.T);w=((e[:-1]+e[1:])/2)@q-w0;k=(np.abs(d@q)<.17*l)&(w*seite>1.0);w=np.abs(w)
    if not k.any():return max((e@q-w0)*seite)
    W=w[k];L=l[k];return float(max(((L[np.abs(W-x)<.35].sum(),x) for x in W))[1])
def anbauten(P,q,u,a,t,w0,boden,E,wohn):
    """Vorspruenge ueber die Traufe hinaus: Dach weiterziehen, Quergiebel oder Flachdach - je nach gemessener Hoehe"""
    T=[];rest=P;m_=u*float(np.array(P.centroid.coords[0])@u)
    for sg in(1,-1):
        d=tiefe(P,q,w0,sg);n=q*sg;o=q*w0;far=300.;tv=u*far;s=o+m_+n*(d+.12);Q=P.intersection(Polygon([s-tv,s+tv,s+tv+n*far,s-tv+n*far]))
        for R in(Q.geoms if hasattr(Q,'geoms') else [Q]):
            if R.is_empty or R.geom_type!='Polygon' or R.area<2.2:continue
            c=np.asarray(R.exterior.coords);w=np.ptp(c@q);b=np.ptp(c@u)
            if w<.7 or b<1.:continue
            z=zellen(R,.35,False)
            if z is None:continue
            y=float(np.median(z[2]));cy=np.array(R.centroid.coords[0]);dach=a-t*abs(cy@q-w0);tr=a-t*d
            if abs(y-dach)<.75 and dach>boden+2.2:continue
            um=float((c@u).max()+(c@u).min())/2;hb=b/2
            if y>dach+.75 and 2.4<b<9 and wohn:       # Quergiebel: First quer, gleiche Neigung, bis er ans Hauptdach stoesst
                yf=min(float(np.percentile(z[2],85))+.25,a-.15);yt=yf-t*hb
                if yf>tr+.6:
                    K=[]
                    for g in(1,-1):
                        # Ebene y = yf - t*|U-um|, sichtbar wo sie ueber dem Hauptdach liegt
                        dm=(a-yf)/t;D1=dm if dm>0 else 0.;A=Polygon([o+n*D1+u*um,o+n*(D1+hb)+u*(um+g*hb),o+n*far+u*(um+g*hb),o+n*far+u*um]).buffer(0).intersection(P);A=max(A.geoms,key=lambda k:k.area) if hasattr(A,'geoms') and len(A.geoms) else A
                        if A.geom_type=='Polygon' and A.area>1:K.append((A,(yf+t*g*um,-t*g*u[0],-t*g*u[1])))
                    if len(K)==2:
                        for A,e in K:T.append((A,[e]));rest=rest.difference(A.buffer(1e-6))
                        E['quergiebel']=E.get('quergiebel',0)+1;continue
            y=min(max(y,boden+2.3),max(tr+.0,boden+2.6)) if y<dach+.75 else y
            T.append((R,[(y,0.,0.)]));rest=rest.difference(R.buffer(1e-6));E['anbau']=E.get('anbau',0)+1
    # Dach liefe fast bis zum Boden: ab der letzten Laengskante davor niedriger Anbau statt Dachflaeche
    for sg in(1,-1):
        n=q*sg;o=q*w0;d0=(a-boden-2.3)/t
        if ((np.asarray(rest.exterior.coords)@q-w0)*sg).max()<d0+.3:continue
        e=np.asarray(P.exterior.coords);k=np.diff(e,axis=0);l=np.hypot(*k.T);w=(((e[:-1]+e[1:])/2)@q-w0)*sg;c=[x for x,kk,ll in zip(w,k,l) if abs(kk@q)<.2*ll and ll>1.2 and .35*d0<x<=d0];s=o+m_+n*(max(c) if c else d0);tv=u*300.;Q=rest.intersection(Polygon([s-tv,s+tv,s+tv+n*300,s-tv+n*300]))
        for R in(Q.geoms if hasattr(Q,'geoms') else [Q]):
            if R.geom_type!='Polygon' or R.area<.6:continue
            z=zellen(R,.35,False);y=boden+2.6 if z is None else min(max(float(np.median(z[2])),boden+2.3),max(a-t*abs(np.array(R.centroid.coords[0])@q-w0)+1.2,boden+3.2));T.append((R,[(y,0.,0.)]));rest=rest.difference(R.buffer(1e-6));E['tief']=E.get('tief',0)+1
    rest=max(rest.geoms,key=lambda k:k.area) if hasattr(rest,'geoms') else rest
    return rest,T
def rechteck(P,rnd=2):return [[round(float(x),rnd),round(float(z),rnd)] for x,z in np.asarray(P.exterior.coords)[:-1]]
ST={};O={}
def boden_y(P):
    c=np.asarray(P.exterior.coords);q=[H(*(c[i]*(1-k/4)+c[i+1]*k/4)) for i in range(len(c)-1) for k in range(4)];return min(q),max(q)
def ablegen(i,P,T,form,ueber,rest,**k):
    """T = [(Polygon oder None, Ebenen)]; Ebenen bezogen auf die Hausmitte"""
    c=P.centroid;cx,cz=round(c.x,2),round(c.y,2);lo,hi=boden_y(P);yb=M[i]['y'] if i<len(M) and not k.get('neu') else lo-.05;yb=min(yb,lo) if yb<lo+1. else lo;L=[]
    for p,E in T:
        L.append(dict(e=[[round(A+B*cx+C*cz,2),round(B,4),round(C,4)] for A,B,C in E]));
        if p is not None:L[-1]['p']=rechteck(p,3)
    k.pop('neu',None);O[i]=dict(form=form,y=round(yb,2),c=[cx,cz],teile=L,ueber=ueber,rest=round(rest,2),**k)
def farbe(P):
    """mittlere Dachfarbe (R,G,B) aus dem Luftbild"""
    import cv2
    Q=P.buffer(-.6) if not P.buffer(-.6).is_empty else P;x0,z0,x1,z1=Q.bounds;C=[]
    for x in np.linspace(x0,x1,12):
        for z in np.linspace(z0,z1,12):
            if not Q.contains(Point(x,z)):continue
            a,b=int((x+1536)*4),int((z+2048)*4);k=(a//2048,b//2048)
            if k not in _T:_T[k]=cv2.imread(ROH+'/dop/t_%d_%d.jpg'%(k[0],7-k[1]))
            C.append(_T[k][b%2048,a%2048][::-1])
    return [int(q) for q in np.median(C,0)]
_T={}
def ueberstand(i):
    a=ALT.get(i);return .35 if a=='ab2011' else .55 if a=='1969_1990' else .42
B_=json.load(open(os.environ['ZT_BELEGE']))['hausalter']['haeuser'] if os.environ.get('ZT_BELEGE') else [];ALT={h['nr']:h['klasse'] for h in B_}
PL={p['i']:p for p in G['dach_platzhalter']}
# ---- Doppel- und Reihenhaeuser: gemeinsam messen
def haus_fit(P,Ps,p):
    z=zellen(P);x,zz,h,b=z;u,v=achse(P);c=np.asarray(P.exterior.coords);R=[]
    for q,uu in((v,u),(u,v)):
        s=sattel(x,zz,h,q,(c@q).min(),(c@q).max())
        if s:R.append((*s,q,uu))
    return R,float(np.median(b))
def lailberg(i):return PL.get(i,{}).get('gebiet')=='Lailberg II'
def neig(t,lb):
    t=t/DAEMPF;return min(max(t,math.tan(math.radians(30))),math.tan(math.radians(42))) if lb else min(max(t,math.tan(math.radians(14))),math.tan(math.radians(50)))
SAT=[i for i,p in PL.items() if p['dach'] in('sattel','pult','walm') and p['guete']!='unsicher' and p['funktion'] in WOHN];SAT+=[i for i in HAND['neu_messen'] if i not in SAT];FIT={}
for i in SAT:FIT[i]=haus_fit(FP[i],[FP[i]],PL.get(i))
def beste(i,lb=False):
    L=sorted(FIT[i][0],key=lambda q:q[0]);p=PL.get(i)
    if p and p['dach']=='sattel' and p['firstrichtung'] is not None:         # Firstrichtung der Bestandsaufnahme (Kompass)
        f=p['firstrichtung'];g=lambda q:abs((math.degrees(math.atan2(q[5][0],-q[5][1]))-f+90)%180-90);L=[q for q in L if g(q)<30] or L
    return L[0] if L else None
grp={i:i for i in SAT}
def w_(i):
    while grp[i]!=i:i=grp[i]
    return i
paare=[]
for a in range(len(SAT)):
    for b in range(a+1,len(SAT)):
        i,j=SAT[a],SAT[b];d=FP[i].distance(FP[j])
        if d>.25:continue
        s=FP[i].buffer(.2).intersection(FP[j].buffer(.2)).area/.4
        if s>3.5:paare.append((i,j))
GEM={}
def versuch(I):
    U=unary_union([FP[i].buffer(.15,join_style=2) for i in I]).buffer(-.15,join_style=2)
    if U.geom_type!='Polygon':return None
    R,_=haus_fit(U,[FP[i] for i in I],None)
    if not R:return None
    r=min(R,key=lambda q:q[0]);e=[];ev=[]
    for i in I:                                      # Rest je Haus unter dem gemeinsamen Dach
        x,z,h,b=zellen(FP[i]);w=np.abs(x*r[4][0]+z*r[4][1]-r[3]);d=h-(r[1]-r[2]*w);e.append(float(np.mean(np.minimum(np.abs(d),1.2))));ev.append(float(np.median(d)))
    return r,U,e,ev
for i,j in sorted(paare):
    I=sorted({k for k in SAT if w_(k) in(w_(i),w_(j))})
    if w_(i)==w_(j) or len(I)>8:continue
    v=versuch(I)
    if not v:continue
    r,U,e,ev=v;ein=[min((q[0] for q in FIT[k][0]),default=.6) for k in I]
    if max(abs(q) for q in ev)<.40 and np.mean(e)<max(.42,np.mean(ein)+.10) and max(e)<.55:
        grp[w_(j)]=w_(i)
        for k in I:GEM[k]=(r,U,I)
n_g=0;FLACH=set()
for i in [i for i in GEM if PL.get(i,{}).get('dach')=='pult' and GEM[i][0][2]/DAEMPF<.36]:GEM.pop(i)          # flach geneigt: kein Satteldach
PG={}
for a,b in sorted(paare):          # Doppelhaus unter einem Pultdach: eine gemeinsame Ebene
    if a in GEM or b in GEM or any(PL.get(k,{}).get('dach')!='pult' for k in(a,b)) or a in PG or b in PG:continue
    Za,Zb=zellen(FP[a]),zellen(FP[b]);x,z,h=[np.r_[p,q] for p,q in zip(Za[:3],Zb[:3])];A,_=rob(np.c_[np.ones(len(h)),x,z],h)
    if max(abs(float(np.median(q[2]-A@np.array([np.ones(len(q[0])),q[0],q[1]])))) for q in(Za,Zb))<.3:PG[a]=PG[b]=(A,min(a,b))
for i in SAT:
    P=FP[i];p=PL.get(i);lb=lailberg(i);bod=boden_y(P)[0]
    if i in GEM:
        r,U,I=GEM[i];k=min(I);n_g+=1
        if r[2]/DAEMPF<.135:FLACH.add(i);continue          # unter 8 Grad: Flachdach
        rest,a,t,w0,q,u=r;t=neig(t,lb);T=[];E={}
        hp,T=anbauten(P,q,u,a,t,w0,bod,E,True);T=[(hp if T else None,ebenen_sattel(a,t,w0,q)),*T];ablegen(i,P,T,'sattel',ueberstand(i),rest,gruppe=k,**E);ST['gemeinsam']=ST.get('gemeinsam',0)+1;continue
    x,z,h,b=zellen(P);c=np.asarray(P.exterior.coords);d=p['dach'] if p else 'sattel'
    if i in PG:A,k=PG[i];g=A[1:]/.9;m_=np.array(unary_union([FP[j] for j in PG if PG[j][1]==k]).centroid.coords[0]);ablegen(i,P,[(None,[(float(A[0]+A[1:]@m_-g@m_),float(g[0]),float(g[1]))])],'pult',ueberstand(i),0.,gruppe=k);ST['pult']=ST.get('pult',0)+1;continue
    if d=='pult' and i not in HAND['neu_messen']:
        A,r=rob(np.c_[np.ones(len(h)),x-P.centroid.x,z-P.centroid.y],h);g=A[1:];n=np.hypot(*g);ax=max((s*q for q in achse(P) for s in(1,-1)),key=lambda q:q@g);s=beste(i)
        if s and s[0]<r-.04 and s[2]/DAEMPF>.36:d='sattel'
        else:
            if os.environ.get('ZT_REDE'):print('Pult',i,'n %.3f rest %.2f'%(n,r),'sattel',None if s is None else (round(s[2],2),round(s[0],2)),'Hoehe %.2f'%A[0])
            if n<.075:FLACH.add(i);continue
            n=min(n/.9,.7);g=ax*n if ax@g>.9*np.hypot(*g) else g/np.hypot(*g)*n;cc=np.array([P.centroid.x,P.centroid.y]);ablegen(i,P,[(None,[(float(A[0]-g@cc),float(g[0]),float(g[1]))])],'pult',ueberstand(i),r);ST['pult']=ST.get('pult',0)+1;continue
    s=beste(i)
    if s is None:print('kein Dach',i);continue
    rest,a,t,w0,q,u=s;E={}
    if t/DAEMPF<.135:FLACH.add(i);continue
    t=neig(t,lb)
    if d=='walm':
        lu=np.ptp(c@u);dq=tiefe(P,q,w0,1);um=(c@u).max()/2+(c@u).min()/2;hl=max(lu/2,.1);ablegen(i,P,[(None,ebenen_sattel(a,t,w0,q)+[(a-t*dq+t*(hl+sg*um)*1.0,-sg*t*u[0],-sg*t*u[1]) for sg in(1,-1)])],'walm',ueberstand(i),rest);ST['walm']=ST.get('walm',0)+1;continue
    hp,T=anbauten(P,q,u,a,t,w0,bod,E,True);T=[(hp if T else None,ebenen_sattel(a,t,w0,q)),*T];ablegen(i,P,T,'sattel',ueberstand(i),rest,**E);ST['einzeln']=ST.get('einzeln',0)+1
# ---- uebrige Platzhalter: Flachdach, Staffel, Garagen, Hallen, Schuppen
gross={g['i']:g['echt'] for g in G['platzhalter_gross']}
def staffel(P,x,z,h):
    """zwei Ebenen: oberes Rechteck in Hausrichtung"""
    t=np.sort(h);B=None
    for m in range(int(len(t)*.12),int(len(t)*.88)):
        lo,hi=np.median(t[:m]),np.median(t[m:]);r=np.minimum(np.abs(np.r_[t[:m]-lo,t[m:]-hi]),1.2).mean()
        if hi-lo>1.7 and (B is None or r<B[0]):B=(r,lo,hi)
    if B is None:return None
    _,lo,hi=B;u,v=achse(P);U,V=x*u[0]+z*u[1],x*v[0]+z*v[1];ob=h>(lo+hi)/2;c=np.asarray(P.exterior.coords);best=None;gu=np.quantile(c@u,[0,1]);gv=np.quantile(c@v,[0,1]);su=np.arange(gu[0],gu[1]+.01,max(1.,np.ptp(gu)/16));sv=np.arange(gv[0],gv[1]+.01,max(1.,np.ptp(gv)/16));su=np.r_[su,gu[1]];sv=np.r_[sv,gv[1]]
    for a in su[:-1]:
        for b in su[su>a+2.4]:
            ku=(U>=a)&(U<=b)
            for e in sv[:-1]:
                for f in sv[sv>e+2.4]:
                    s=np.mean((ku&(V>=e)&(V<=f))==ob)
                    if best is None or s>best[0]+1e-6:best=(s,a,b,e,f)
    if best is None or best[0]<.86:return None
    _,a,b,e,f=best;R=Polygon([u*a+v*e,u*b+v*e,u*b+v*f,u*a+v*f]).intersection(P)
    if R.geom_type!='Polygon' or R.area<.12*P.area or R.area>.9*P.area:return None
    k=shapely.contains_xy(R,x,z);return R,float(np.median(h[k])),float(np.median(h[~k])),float(np.mean(np.minimum(np.abs(h-np.where(k,np.median(h[k]),np.median(h[~k]))),1.2)))
FL={}
for i in [*PL,*[g for g in gross if g not in PL],*HAND['nur_hoehe'],*[i for i in FLACH if i not in PL]]:
    if i in O or i in HAND['weg'] or str(i) in HAND['von_hand']:continue
    P=FP[i];p=PL.get(i) or dict(dach='flach',guete='sicher',funktion=M[i]['f'],steht2019=True);z=zellen(P);lo,hi=boden_y(P)
    if z is None:continue
    x,zz,h,b=z;f=p['funktion'];alt=M[i]['y']+M[i]['h'];y=float(np.median(h))
    if p['dach'] in('sattel','walm') and p['guete']!='unsicher' and P.area>24 and i not in FLACH:
        s=min((q for q in haus_fit(P,None,None)[0]),key=lambda q:q[0],default=None)
        if s and s[0]<.4:
            rest,a,t,w0,q,u=s;t=max(t/DAEMPF,.05) if P.area>90 else neig(t,lailberg(i));t=min(t,max(.12,(a-(lo+1.9))/max(tiefe(P,q,w0,1),tiefe(P,q,w0,-1))));ablegen(i,P,[(None,ebenen_sattel(a,t,w0,q))],'sattel',.25 if P.area<90 else .4,rest);ST['neben_sattel']=ST.get('neben_sattel',0)+1;continue
    if p['dach']=='pult' and p['guete']!='unsicher' and P.area>38:
        A,r=rob(np.c_[np.ones(len(h)),x-P.centroid.x,zz-P.centroid.y],h);g=A[1:]
        if .06<np.hypot(*g)<.8 and r<.45:cc=np.array([P.centroid.x,P.centroid.y]);A0=float(A[0]-g@cc);A0+=max(0,lo+2.1-min(A0+g@k for k in np.asarray(P.exterior.coords)));ablegen(i,P,[(None,[(A0,float(g[0]),float(g[1]))])],'pult',.2,r);ST['neben_pult']=ST.get('neben_pult',0)+1;continue
    if P.area>70 and (p['dach']=='staffel' or i in gross or f in WOHN):
        s=staffel(P,x,zz,h)
        if s:R,yo,yu,r=s;yu=max(yu,lo+2.4);D=P.difference(R.buffer(1e-6));D=[q for q in(D.geoms if hasattr(D,'geoms') else [D]) if q.area>.5];ablegen(i,P,[(R,[(yo,0.,0.)]),*[(q,[(yu,0.,0.)]) for q in D]],'staffel',0,r);ST['staffel']=ST.get('staffel',0)+1;continue
    FL[i]=(y,float(np.percentile(h,30)),lo,hi,alt,f,p['guete'],float(np.mean(np.minimum(np.abs(h-y),1.2))),float(np.median(b)))
# Garagen: Nachbarhaeuser verschmieren ins Dach. Unteres Drittel, glaubhafte Hoehe ueber der Einfahrt; Reihen bekommen eine Hoehe
for i,(y,y3,lo,hi,alt,f,gu,r,bm) in FL.items():
    klein=f in(2463,2723,2724,2729,2523,2513,2501) and FP[i].area<75
    if klein and i in HAND['nur_hoehe']:y=max(y,lo+2.0,hi+.1 if y>hi-1.2 else 0)          # einzeln angesehen; Hanggaragen: Oberkante nicht unter dem Gelaende der Bergseite
    elif klein:
        y=y3+.1 if r>.25 else y
        if gu=='unsicher' and not lo+2.0<y<hi+3.6:y=alt
        y=min(max(y,lo+(2.2 if f==2463 else 1.9)),max(hi+3.1,lo+3.2) if f==2463 else lo+4.2)
        if abs(y-alt)<.25:y=alt
    elif f in(1312,1313):y=min(max(y,lo+2.3),hi+3.4)          # Gartenhaeuser stehen unter Baeumen: nie hoeher als ein Geschoss
    elif i in gross and abs(y-bm-gross[i])>1.5:y=bm+gross[i]
    FL[i]=[y,lo,klein,r]
g_=[i for i in FL if FL[i][2]];done=set()
for i in g_:
    if i in done:continue
    R=[i];q=[i];done.add(i)
    while q:
        a=q.pop()
        for j in g_:
            if j not in done and FP[a].distance(FP[j])<.15 and abs(FL[a][0]-FL[j][0])<.45:done.add(j);R.append(j);q.append(j)
    if len(R)>1:
        y=float(np.median([FL[k][0] for k in R]))
        for k in R:FL[k][0]=y
for i,(y,lo,kl,r) in FL.items():ablegen(i,FP[i],[(None,[(y,0.,0.)])],'flach',0,r);ST['flach']=ST.get('flach',0)+1
print(ST,'gemeinsame Daecher',n_g)
if __name__=='__main__':
    # Fahrsilos: nur dort eine Wand, wo das Hoehenmodell an der Kante eine zeigt
    WD=[];SI={int(k) for k in HAND['fahrsilo']}
    for nr,v in HAND['fahrsilo'].items():
        i=int(nr);P=FP[i];c=np.asarray(P.exterior.coords);lo,hi=boden_y(P);S=[]
        for k,(a,b) in enumerate(zip(c,c[1:])):
            l=np.hypot(*(b-a));m=Point((a+b)/2)
            if l<2 or k in v.get('offen',[]):continue
            q=a+(b-a)*np.linspace(.04,.96,max(4,int(l)))[:,None];o=np.array([-(b-a)[1],(b-a)[0]])/l;h=float(np.median(np.max([[float(np.nan_to_num(ND[int(x[1]+2048),int(x[0]+1536)])) for x in q+o*d] for d in(-.7,0,.7)],0)))
            if h<.6 or any(w.distance(m)<.5 for w in WD):continue
            if any(j!=i and j not in SI and M[j]['h']>2.4 and FP[j].distance(m)<.35 for j in(IDS[t] for t in TR.query(m.buffer(1)))):continue          # Nachbarhalle ist schon die Wand
            h=min(max(h,1.0),v.get('max',2.8));g=[max(H(*a),lo),max(H(*b),lo)];S.append([*np.round(a,2).tolist(),*np.round(b,2).tolist(),round(g[0]+h,2),round(g[1]+h,2)]);WD.append(LineString([a,b]))
        print('Fahrsilo',i,len(S),'Waende',[round(w[4]-lo,1) for w in S]);O[i]=dict(form='fahrsilo',y=round(lo-.1,2),c=M[i]['c'],waende=S)
    # von Hand: neue Haeuser und Sonderfaelle (Umriss aus Kataster oder Luftbild, Dach gemessen oder gesetzt)
    NEU=[]
    def bauen(P,v,i=None):
        z=zellen(P,.7,False);lo,hi=boden_y(P);x,zz,h,b=z if z else (np.zeros(1),)*4;f=v['form'];T=None;r=0.;E={}
        if 'y' in v:yh=v['y']
        elif 'hoehe' in v:yh=(float(np.median(b)) if z else lo)+v['hoehe'];yh=max(yh,hi+2.4) if v.get('f') in(1610,2463) else yh
        else:yh=float(np.median(h))
        if f=='flach':T=[(None,[(yh,0.,0.)])]
        elif f=='pult':
            q=np.array(v['auf'],float);q/=np.hypot(*q);t=v.get('neigung',.09);w=np.asarray(P.exterior.coords)@q;m=(w.min()+w.max())/2;A=yh-t*m;T=[(None,[(A,t*q[0],t*q[1])])]
            if 'hoehe' not in v and z:
                c_,r=rob(np.c_[np.ones(len(h)),x*q[0]+zz*q[1]],h);t=float(np.clip(c_[1],.03,.5));T=[(None,[(float(np.median(h-t*(x*q[0]+zz*q[1]))),t*q[0],t*q[1])])]
        elif f=='sattel' and 'first' in v:
            g=np.array(v['first'],float);u=g[1]-g[0];u/=np.hypot(*u);q=np.array([-u[1],u[0]]);w0=float(g[0]@q);R=P;T=[]
            if 'niedrig' in v:N=P.intersection(poly(v['niedrig']['p']));R=P.difference(N.buffer(1e-6));T=[(N,ebenen_sattel(lo+v['niedrig']['hoehe'],v['niedrig']['neigung'],w0,q))]
            T=[(R if T else None,ebenen_sattel(lo+v['hoehe'],v['neigung'],w0,q)),*T]
        elif f=='sattel':
            R=haus_fit(poly(v['mit']) if 'mit' in v else P,None,None)[0];s=R[0] if v.get('laengs') else min(R,key=lambda q:q[0]);r,a,t,w0,q,u=s
            t=neig(t,False);t=v.get('neigung',t);a=lo+v['hoehe'] if 'hoehe' in v else a;t=min(t,(a-lo-1.9)/max(tiefe(P,q,w0,1),tiefe(P,q,w0,-1)));hp,Q=anbauten(P,q,u,a,t,w0,lo,E,True);T=[(hp if Q else None,ebenen_sattel(a,t,w0,q)),*Q]
        if 'heben' in v:T=[(p,[(A+v['heben'],B,C) for A,B,C in e]) for p,e in T]
        return T,r,E
    for nr,v in HAND['von_hand'].items():
        i=int(nr);P=poly(v['p']) if 'p' in v else FP[i];T,r,E=bauen(P,v);k={q:v[q] for q in('f','solar') if q in v}|(dict(farbe=farbe(P)) if 'p' in v else {})
        ablegen(i,P,T,v['form'],v.get('ueber',.35 if v['form']=='sattel' else .12 if v['form']=='pult' else 0),r,**E,**k)
        if 'p' in v:O[i]['p']=rechteck(P)
    nr=len(M)
    for v in HAND['neu']:
        P=poly(v['p']);T,r,E=bauen(P,v);k={q:v[q] for q in('solar',) if q in v}|dict(farbe=farbe(P));ablegen(nr,P,T,v['form'],v.get('ueber',.35 if v['form']=='sattel' else .12 if v['form']=='pult' else 0),r,neu=True,f=v['f'],p=rechteck(P),**E,**k);nr+=1
    D=dict(stand='2026-12-24',quellen=['LGL Baden-Wuerttemberg (www.lgl-bw.de), dl-de/by-2-0, bearbeitet: Hoehenmodell nDOM1 (Bildflug 11.08.2025), Luftbild DOP20 (Flug 24.05.2026), ALKIS-Gebaeudeumrisse (Abruf 24.12.2026)','Bebauungsplan Lailberg II der Stadt Heimsheim (Dachneigung 30 bis 42 Grad)'],
        hinweis='Nur Geometrie und Nummern. Koordinaten wie im Spiel (x Ost, z Sued, y Meter ueber 380 m NN). Dach = kleinste Ebene y = e0 + e1*(x-cx) + e2*(z-cz). Erzeugt von tools/gebaeude_messen.py, angewendet von tools/gebaeude_korrektur.py.',
        anzahl_lod2=len(M),weg={str(i):M[i]['p'] for i in HAND['weg']},gebaeude={str(k):v for k,v in sorted(O.items())})
    s=json.dumps(D,ensure_ascii=False,separators=(',',':')).replace('"gebaeude":{','"gebaeude":{\n').replace('},"','},\n"');open(W_+'/daten/gebaeude_korrektur.json','w').write(s+'\n');print('daten/gebaeude_korrektur.json',len(s),'Zeichen,',len(O),'Gebaeude')
