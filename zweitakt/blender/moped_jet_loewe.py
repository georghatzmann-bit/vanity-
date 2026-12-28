#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech: silberner Wappenlöwe vorn oben auf dem schwarzen Frontschild. Eigene Zeichnung eines steigenden Löwen (altes allgemeines Wappentier),
gezeichnet auf einem Blatt 100 x 100 (x nach rechts, y nach oben, Blick nach links), dann auf die gewölbte Schildfläche gelegt. Maße mm. Zwei Fassungen, beide -> P in Fahrzeugkoordinaten:
loewe(F) = eingebaut: ruhig und modern, gerade Kanten, ebene Deckfläche mit drei Knicken, dicker Rand;  loewe_wappen(F) = verziert mit Locken und Muskelrelief (nicht eingebaut)."""
import functools,shapely
from moped_jet_haut import *
from shapely.ops import unary_union
from scipy.interpolate import CubicSpline,RectBivariateSpline
from scipy.ndimage import gaussian_filter
from scipy.sparse.linalg import spsolve
# ================================================================ Zeichnung der verzierten Fassung
def _kurve(p,n,zu=False):
    """glatte Kurve (stetig gekrümmt) genau durch die Punkte"""
    p=np.asarray(p,float);p=np.concatenate([p,p[:1]]) if zu else p;s=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(p[:,:2],axis=0),axis=1)**.6)])
    return CubicSpline(s,p,bc_type='periodic' if zu else 'natural')(np.linspace(0,s[-1],n))
def _zug(p,n=60):
    """Glied: Punkte (x,y,halbe Breite), dazwischen glatte Kurve mit weich wechselnder Breite"""
    q=_kurve(p,n);k=[Point(a[0],a[1]).buffer(max(a[2],.05),quad_segs=16) for a in q];return unary_union([unary_union([a,b]).convex_hull for a,b in zip(k[:-1],k[1:])])
def _form(p):return Polygon(_kurve(p,16*len(p),True)).buffer(0)
def _locke(a,m,b,w):return _zug([(*a,w),(*m,w*.80),(*b,.2)],40)
def _pranke(x,y,w,r=4.3,sp=40):
    """Pranke mit drei runden Zehen und kurzen Krallen; w = Richtung in Grad"""
    c=np.array([x,y],float);o=[Point(c).buffer(r*1.02)]
    for d in(-sp,0,sp):
        e=np.array([math.cos(rad(w+d*1.25)),math.sin(rad(w+d*1.25))]);k=np.array([math.cos(rad(w+d*.8)),math.sin(rad(w+d*.8))]);z=c+e*r*1.02;o+=[Point(z).buffer(r*.56,quad_segs=12),_zug([(*z,r*.50),(*(z+k*r*.72),r*.26),(*(z+k*r*1.12),.1)],14)]
    return unary_union(o)
KOPF=[(50,97),(45.5,101.5),(41.5,98.2),(36.5,99.2),(31.6,97.2),(28.4,94.0),(23.6,93.6),(19.4,92.4),(18.2,89.4),(19.6,87.0),(19.2,84.6),(21.8,83.2),(26,84.4),(31.6,83.4),(29.2,80.4),(25.2,81.0),(22.0,80.2),(21.6,77.2),(24.4,74.4),(29.5,72.6),(36,68),(46,68),(54,76),(55,90)]
def teile_():
    T={}
    T['kopf']=_form(KOPF)
    T['maehne']=unary_union([_form([(40,94),(48,97),(56,91),(59.5,80),(58.5,68),(51,58),(41,56),(34,62),(32,72),(35,84)])]+[_locke(*l) for l in(
        ((48,95.6),(55,99.6),(62.5,97.0),3.3),((53,89.4),(61,91.6),(68.4,87.0),3.5),((55,82),(63.5,83.0),(70.6,76.6),3.7),((55,74),(63.5,73.6),(69.6,66.0),3.7),((52,66),(60,64.2),(64.4,56.5),3.8),
        ((35,73),(29.5,70.5),(25.0,65.5),3.0),((37,66),(32,62),(30.5,55.5),3.4),((44,60),(41,54),(42,47),3.6))])
    T['rumpf']=_zug([(46,68,13.),(49,57,12.2),(56.5,45,8.2),(61.5,36,10.0)])
    T['arm_o']=_zug([(40,66,7.4),(28,63,5.6),(18.0,64.5,4.2),(11.5,70.5,3.5),(9.0,77.5,3.4)]);T['pranke_o']=_pranke(8.2,81,100)
    T['arm_u']=_zug([(44,57,7.6),(32,49,5.7),(22,44.0,4.2),(14,45.5,3.5),(8.5,48.0,3.4)]);T['pranke_u']=_pranke(6.6,48.8,168)
    T['bein_h']=unary_union([_zug([(62,37,11.2),(63,27,9.0),(57.5,18.5,5.8)]),_zug([(58,18.8,5.0),(65.4,14.4,3.9),(68.2,8.8,3.7),(64.2,4.4,3.5),(56,4.0,3.4)])]);T['fuss_h']=_pranke(53.5,4.6,180,4.0)
    T['bein_v']=unary_union([_zug([(58,38,10.),(47.5,31.5,7.8),(38,28,5.4)]),_zug([(38.5,28.4,5.0),(41.2,21,4.0),(39.4,15.4,3.7),(33,13.4,3.5),(28,14.0,3.4)])]);T['fuss_v']=_pranke(25.5,14.2,174,3.9)
    T['schwanz']=unary_union([_zug([(65,36,5.0),(75,31,3.6),(84,34,3.1),(87.5,43,2.9),(82.5,52,2.8),(77.5,60,2.7),(79.5,69,2.6),(86,75,2.8)]),_zug([(84,73,2.6),(89.2,78.5,4.5),(91.6,86.5,3.7),(87.5,97.5,.2)],50),_locke((86.5,76),(84.2,82.5),(78.5,87),3.0),_locke((89.5,77),(95.6,80.5),(98.5,88.5),3.2)])
    return T
def umriss():
    T=teile_();g=unary_union(list(T.values())).buffer(1.25).buffer(-1.75).buffer(.5);g=max(g.geoms,key=lambda a:a.area) if g.geom_type!='Polygon' else g
    return Polygon(g.exterior,[i for i in g.interiors if Polygon(i).area>6]).simplify(.03)
# Rillen des Reliefs: (Punkte, Tiefe mm, halbe Breite mm)
RILLEN=[([(27.6,89.0),(30.6,91.0),(34.8,89.4)],1.0,.62),([(31.8,82.6),(35.0,84.6),(35.6,87.4)],.55,.55),([(44.6,99.5),(42.4,95),(41.6,87),(38.6,79),(33.4,72.2)],1.05,.75),
 ([(53.6,94.6),(49.6,93.4),(46.0,90.4)],.95,.62),([(60.4,88.0),(53.6,87.8),(46.4,83.6)],.95,.62),([(60.4,79.2),(53.0,79.8),(45.4,76.4)],.95,.62),([(58.4,69.8),(51.0,72.4),(43.0,69.6)],.95,.62),
 ([(59.6,58.6),(53.4,58.8),(47.6,63.2),(40.6,63.0)],1.0,.75),([(31.4,55.6),(37.2,58.0),(41.8,57.2)],.95,.62),([(51.4,57.4),(51.4,50.6),(46.0,46.8),(40.2,47.4)],.95,.75),
 ([(53.0,25.4),(51.6,31.6),(54.2,39.8),(61.0,44.6),(68.4,42.8)],1.05,.75),([(73.0,35.4),(70.2,32.6),(71.4,29.0)],.6,.6),([(86.2,75.6),(89.0,81.0),(88.6,88.0)],.6,.6)]
# ================================================================ Lage auf dem Schild (gemessen aus Foto 2 und Foto 4, Rahmen der Schildfläche: u waagerecht, v nach oben, mm)
LAGE=(-32.,23.4,133.4,194.8);WERK='alu';RAND=.55;DICK=2.9;BAUCH=1.0;SINK=.35
@functools.lru_cache(None)
def _blatt():
    """Umriss der Deckfläche und Rillen in mm auf der Schildebene, dazu die Reliefhöhe als glattes Feld: gewölbt wie ein Kissen (dicke Teile höher als dünne), Rillen eingetieft"""
    g=umriss();a=g.bounds;k=np.array([(LAGE[1]-LAGE[0])/(a[2]-a[0]),(LAGE[3]-LAGE[2])/(a[3]-a[1])]);o=np.array([LAGE[0]-a[0]*k[0],LAGE[2]-a[1]*k[1]]);ab=lambda c:np.asarray(c)[:,:2]*k+o
    G=Polygon(ab(g.exterior.coords)).buffer(-RAND,quad_segs=3);G=max(G.geoms,key=lambda a:a.area) if G.geom_type!='Polygon' else G;rl=[(LineString(ab(_kurve(l,40))),t,b) for l,t,b in RILLEN]
    s=.25;x=np.arange(LAGE[0]-2,LAGE[1]+2,s);y=np.arange(LAGE[2]-2,LAGE[3]+2,s);Y,X=np.meshgrid(y,x);q=np.stack([X.ravel(),Y.ravel()],1);inn=shapely.contains_xy(G,q[:,0],q[:,1]);nr=np.full(len(q),-1);nr[inn]=np.arange(inn.sum());i=np.flatnonzero(inn);m=len(i);A=4.*identity(m,format='csr')
    for d in(1,-1,len(y),-len(y)):j=nr[i+d];w=j>=0;A=A-csr_matrix((np.ones(w.sum()),(np.flatnonzero(w),j[w])),shape=(m,m))
    h=np.zeros(len(q));h[inn]=np.sqrt(np.maximum(spsolve(A.tocsc(),np.full(m,s*s)),0));h=h/1.7;h=h/(1+h**4)**.25                      # dünne Glieder flacher, Rumpf voll
    H=DICK+BAUCH*h;P_=shapely.points(q)
    for l,t,b in rl:e=shapely.distance(l,P_);H-=t*np.exp(-(e/b)**2)*np.clip(h*1.8,0,1)
    return G,rl,RectBivariateSpline(x,y,gaussian_filter(H.reshape(len(x),len(y)),1.2),s=0)
def loewe_wappen(F=None,mat=None,du=4.2):
    """verzierter Wappenlöwe auf der Fläche F (Form) -> P"""
    if F is None:from moped_jet_vorn import F_schild;F=F_schild()
    G,rl,H=_blatt();G=G.simplify(.135);li=[]
    for l,t,b in rl:li+=[np.array(m.simplify(.12).coords) for m in(l,l.offset_curve(b*1.25),l.offset_curve(-b*1.25)) if m.geom_type=='LineString' and len(m.coords)>1]
    q,T_=dreiecke(G,du,li,8);f=lambda p:F.xyz(p)+F.n(p)*H(p[:,0],p[:,1],grid=False)[:,None];X=f(q);m=q[T_];a2=(m[:,1,0]-m[:,0,0])*(m[:,2,1]-m[:,0,1])-(m[:,1,1]-m[:,0,1])*(m[:,2,0]-m[:,0,0]);T_=np.where(a2[:,None]>0,T_,T_[:,::-1])
    e=.15;n=unit_(np.cross(f(q+[e,0])-f(q-[e,0]),f(q+[0,e])-f(q-[0,e])));p=P((Geo(X,T_,None,n[T_]),mat or WERK,None))
    ed=np.concatenate([T_[:,[0,1]],T_[:,[1,2]],T_[:,[2,0]]]);kk=set(map(tuple,ed.tolist()))
    for L in schleifen([c for c in ed.tolist() if (c[1],c[0]) not in kk]):                       # Fase und Flanke bis knapp unter die Schildfläche
        L=np.array(L);x=q[L];d=unit_(np.roll(x,-1,0)-np.roll(x,1,0));a=np.stack([d[:,1],-d[:,0]],1);N=F.n(x);R=[X[L]]
        for w,h in((RAND,DICK-RAND),(RAND+.12,-SINK)):y=x+a*w;R.append(F.xyz(y)+F.n(y)*h)
        A=np.concatenate([a,np.zeros((len(a),1))],1)@F.M;A=unit_(A-N*np.sum(A*N,1,keepdims=True));s=unit_(A+N);p.add(grid_n(np.stack(R[:2]),np.stack([s,s])),mat or WERK);p.add(grid_n(np.stack(R[1:]),np.stack([A,A])),mat or WERK)
    return p
def unit_(v):return v/(np.linalg.norm(v,axis=1,keepdims=True)+1e-12)
# ================================================================ ruhige Fassung: gerade Kanten, große Formen, drei Knicke
def _tatze(x,y,w,k=1.):
    """Pranke mit drei kantigen Zehen; w = Richtung in Grad"""
    c,s=math.cos(rad(w)),math.sin(rad(w));return Polygon([(x+(a*c-b*s)*k,y+(a*s+b*c)*k) for a,b in((-3,-4.2),(4,-6.4),(10.2,-6.0),(7.4,-2.3),(11.6,0),(7.4,2.3),(10.2,6.0),(4,6.4),(-3,4.2))])
# kompakt und kräftig: breite Brust mit Mittelknick, zwei dicke, weit gespreizte Beine, kurzer Schwanz als Haken nah am Rücken
FORM2=dict(kopf=[(45,101),(36,99),(30,95.4),(21,93),(18,89.4),(19.4,85.4),(27.5,84.8),(33.5,82),(26,79.6),(24,75.6),(29,71),(38,67),(52,66),(60,80),(56,99)],
 maehne=[(38,99),(47,103),(59,101),(69,94),(66.4,89.6),(75,82),(69.4,78),(74.6,67),(64,62),(48,58),(37,66),(40,84)],
 rumpf=[(36,72),(66,72),(71.5,58),(72,44),(64,33),(49,33),(43.6,46),(38.6,58)],
 arm_o=[(42,76),(27,70.6),(16,75),(5.6,72.4),(6.6,63),(20,59.6),(42,58)],arm_u=[(44,60),(28,53.4),(13,54),(11.6,44.6),(28,40.6),(48,42)],
 bein_v=[(45,48),(66,42),(51.6,25),(38,11.6),(38,0),(12.6,0),(13.4,8.2),(23.6,11),(33,27.6),(39,40)],
 bein_h=[(55,44),(73,48),(78.4,36),(74.4,22.6),(83,11),(81,0),(56,0),(56.4,8.2),(64.4,10.6),(60.4,23)])
AUGE=[(28.6,89.4),(35.4,92.2),(34.6,88.8)];KNICKE=[[(47,105),(46,86),(53,66),(58,46),(57,31),(64,20)],[(53,66),(76,65)]]
LAGE2=(-30.6,23.6,132.7,194.0);DICK2=4.0;FASE2=.4;FIRST=.6;NEIGUNG=((-.07,.05),(.09,.12),(.13,.0));EBEN=.85      # Neigung der drei Felder (vorn, Mähne, Rücken) und wie eben sie glänzen (0 = wie der Schild gewölbt, 1 = ganz plan)
def umriss2():
    g=unary_union([Polygon(p).buffer(0) for p in FORM2.values()]+[_tatze(7.6,67.6,176,1.04),_tatze(12.,49.2,182,1.04),_zug([(68,40,5.6),(78,37,4.4),(85.6,43,3.9),(85.4,53,3.6),(82,62,3.4),(84,71,3.4),(91,74.4,3.6),(96,69,3.6),(94.4,62.4,3.)],22)])
    return g.buffer(1.0,quad_segs=2).buffer(-1.5,quad_segs=2).buffer(.5,quad_segs=1).simplify(.16).difference(Polygon(AUGE))
def _kante(F,X,q,L,dick,fase,p,mat):
    """Fase und senkrechte Flanke um den Umriss L bis knapp unter die Schildfläche, Kanten bleiben klar"""
    L=np.array(L);x=q[L];d=unit_(np.roll(x,-1,0)-np.roll(x,1,0));e=unit_(np.roll(x,-1,0)-x);a=np.stack([d[:,1],-d[:,0]],1)/np.maximum(np.sum(d*e,1,keepdims=True),.6);R=[X[L]]
    for w,h in((fase,dick-fase),(fase+.10,-SINK)):y=x+a*w;R.append(F.xyz(y)+F.n(y)*h)
    for o,u in((0,1),(1,2)):
        A,B=R[o],R[u];n=len(L);i=np.arange(n);j=(i+1)%n;p.add(Geo(np.concatenate([A,B]),np.concatenate([np.stack([i,n+i,n+j],1),np.stack([i,n+j,j],1)])),mat)
def loewe(F=None,mat=None,du=12.):
    """ruhiger Löwe auf der Fläche F (Form) -> P"""
    if F is None:from moped_jet_vorn import F_schild;F=F_schild()
    mat=mat or WERK;g=umriss2();b=g.bounds;k=np.array([(LAGE2[1]-LAGE2[0])/(b[2]-b[0]),(LAGE2[3]-LAGE2[2])/(b[3]-b[1])]);o=np.array([LAGE2[0]-b[0]*k[0],LAGE2[2]-b[1]*k[1]]);ab=lambda c:np.asarray(c,float)*k+o
    G=Polygon(ab(g.exterior.coords),[ab(i.coords) for i in g.interiors]).buffer(-FASE2,join_style=2,mitre_limit=2.5);kn=[ab(l) for l in KNICKE];q,T_=dreiecke(G,du,kn,4);m=q[T_];a2=(m[:,1,0]-m[:,0,0])*(m[:,2,1]-m[:,0,1])-(m[:,1,1]-m[:,0,1])*(m[:,2,0]-m[:,0,0]);T_=np.where(a2[:,None]>0,T_,T_[:,::-1])
    P_=shapely.points(q);h=DICK2+FIRST*np.max([np.clip(1-shapely.distance(LineString(l),P_)/7.,0,1) for l in kn],0);n=F.n(q);X=F.xyz(q)+n*h[:,None]
    c=q[T_].mean(1);sm=Polygon(ab([(47,105),(46,86),(53,66),(76,65),(78,70),(78,110)]));sr=Polygon(ab([(53,66),(76,65),(78,70),(78,110),(110,110),(110,-10),(47,-10),(50,10),(64,20),(57,31),(58,46)]));C=shapely.points(c);feld=np.where(shapely.contains(sm,C),1,np.where(shapely.contains(sr,C),2,0))
    w=np.array(NEIGUNG)[feld];N=n[T_]*(1-EBEN)+n.mean(0)*EBEN+(w@F.M[:2])[:,None];N/=np.linalg.norm(N,axis=2,keepdims=True);p=P((Geo(X,T_,None,N),mat,None))
    ed=np.concatenate([T_[:,[0,1]],T_[:,[1,2]],T_[:,[2,0]]]);kk=set(map(tuple,ed.tolist()))
    for L in schleifen([c for c in ed.tolist() if (c[1],c[0]) not in kk]):X[L]=F.xyz(q[L])+n[L]*DICK2;_kante(F,X,q,L,DICK2,FASE2,p,mat)
    return p
