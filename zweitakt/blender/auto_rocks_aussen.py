#!/usr/bin/env python3
"""OPEL ROCKS außen: Karosserie, Türen, Scheiben, Dach, Schürzen, Leuchten, Radlaufleisten, Spiegel, Wischer. Zusammenbau: auto_rocks.py
Maße mm, x = rechts, y = vorn, z = oben. Aufbau: zwei glatte Grundflächen mit genauer Formel, daraus werden alle Teile ausgeschnitten.
  K(s,t)  Unterteil (Viertel vorn rechts, hinten und links gespiegelt): s = Weg um die Ecke (0 = Bugmitte, SY(y) an der Seite), t = Höhe z, ab Z0 weiter über die Schulter bis zum Fensterfuß
  G(d)    Glashaus: konvexer Körper aus Seiten, Frontscheibe, Dach, Heck, weich verschnitten; Karte = Richtung vom Mittelpunkt
Die Normalen kommen aus der Formel, nicht aus den Dreiecken: Spiegelungen bleiben ohne Beulen."""
from moped_kit import *
from scipy.interpolate import CubicSpline,PchipInterpolator
from shapely.geometry import Polygon,LineString,Point,box
import shapely,triangle,os,sys
def dirR(d,u=(0,0,1)):
    """Knotendrehung: Godot -Z zeigt nach d, +Y nach u (wie moped_bau.dirR)"""
    d=unit(d);u=np.asarray(u,float);u=unit(u-d*np.dot(u,d));return np.stack([np.cross(d,u),d,u],1)
def sp(L,k=1):L=V3(L,float);L=L[np.argsort(L[:,0])];return CubicSpline(L[:,0],L[:,k],bc_type='natural')
def st5(t):t=np.clip(t,0,1);return t*t*t*(t*(6*t-15)+10)
# ================================================================ Unterteil
Z0=840.;YC=700.
_a=sp([(150,670),(303,676.5),(402,683.5),(520,688.5),(650,690.5),(760,689),(840,684.5),(900,676)])
_yf=sp([(150,1172),(200,1186),(263,1194),(360,1199),(473,1195),(560,1190),(657,1180),(765,1157),(850,1138),(900,1122)])
_nz=sp([(150,11.5),(250,10.5),(430,6.6),(560,4.2),(650,3.05),(760,2.85),(850,2.8),(900,2.8)])
def _r(th,n):c,s=np.abs(np.cos(th)),np.abs(np.sin(th));return (c**n+s**n)**(-1/n)
_th=np.linspace(np.pi/2,0,2001);_rr=_r(_th,3.05);_px=690.5*_rr*np.cos(_th);_py=YC+480*_rr*np.sin(_th)
_sl=np.concatenate([[0],np.cumsum(np.hypot(np.diff(_px),np.diff(_py)))]);S0=float(_sl[-1]);SM=S0+YC       # S0: y=700, SM: y=0
_ths=CubicSpline(_sl,_th)
def SY(y):return S0+YC-y
def _unten(s,z):
    s=np.abs(s);th=_ths(np.minimum(s,S0));n=_nz(z);r=_r(th,n);x=_a(z)*r*np.cos(th);y=YC+(_yf(z)-YC)*r*np.sin(th);return np.stack([x,y-np.maximum(s-S0,0),z*np.ones_like(x)],-1)
# Fensterfuß (Linie, an der Lack und Glashaus zusammentreffen) über s
_WP=V3([(-300,-303,905,950),(0,0,925,943),(300,303,905,950),(470,458,880,957),(600,548,861,963.5),(700,573,832,971),(800,584.5,784,977.5),(S0,597,700,981.5),(SY(600),611,600,983.5),(SY(506),622.5,506,984),(SY(430),624.5,430,984.5),(SY(300),625,300,985),(SM,625,0,985),(SM+300,625,-300,985)],float)
_w=CubicSpline(_WP[:,0],_WP[:,1:],bc_type='natural')
_h0=sp([(-300,86),(0,87),(300,86),(520,74),(700,62),(S0,58),(SM,58)]);_ho=CubicSpline([-300,0,300,520,700,S0,SM],V3([(-12,150,-25),(0,156,-25),(12,150,-25),(48,98,-27),(50,34,-30),(40,8,-36),(38,0,-38)],float),bc_type='natural')
TL=190.                                                 # t-Länge der Schulter
def K(s,t):
    """Grundfläche Unterteil, Viertel vorn rechts (s<0: Spiegelbild links)"""
    s,t=np.broadcast_arrays(np.asarray(s,float),np.asarray(t,float));q=np.abs(s);P0=_unten(q,np.minimum(t,Z0));o=t>Z0
    if o.any():
        so=q[o];u=((t[o]-Z0)/TL)[:,None];A=_unten(so,np.full(so.shape,Z0));T=(A-_unten(so,np.full(so.shape,Z0-1.)));T/=np.linalg.norm(T,axis=1,keepdims=True);W=_w(np.minimum(so,SM));B=A+T*_h0(np.minimum(so,SM))[:,None];C=W+_ho(np.minimum(so,SM));P0[o]=(1-u)**3*A+3*u*(1-u)**2*B+3*u*u*(1-u)*C+u**3*W
    P0[...,0]*=np.where(s<0,-1,1);return P0
TW=Z0+TL                                                # t am Fensterfuß
# ================================================================ Glashaus (konvex, z oberhalb Fensterfuß)
C0=V3([0,-60,1040.]);RK=700.                             # Mittelpunkt und Maßstab der Karte
def smx(a,b,k):h=np.clip(.5+.5*(a-b)/k,0,1);return b+(a-b)*h+k*h*(1-h)
_xg=sp([(940,634),(984,624.6),(1090,601.5),(1185,580.5),(1280,559.5),(1372,539.5),(1450,521),(1540,498)])
def ye(z):return 506-(z-984)*.2268                      # Türkante im Fensterbereich
def x_glas(y,z):
    """halbe Breite außen: Tür leicht gewölbt, Eckfenster schräg dazu"""
    d=np.abs(y)-ye(z);D=np.maximum(d,0);x=_xg(z)-1.5*(np.clip(np.abs(y),0,520)/506)**2;return x-np.where(y>0,.160*D-.00006*D*D,.130*D+.00033*D*D)
def _runde(p,r):return Polygon(fillet(p,r,6,True))
def _sd(poly,x0,x1,z0,z1,h=6.):
    """Vorzeichenabstand zur Kontur als glatte Fläche (innen negativ); x wird als Betrag genommen"""
    from scipy.interpolate import RectBivariateSpline
    X=np.arange(x0,x1+h,h);Z=np.arange(z0,z1+h,h);a,b=np.meshgrid(X,Z,indexing='ij');q=shapely.points(a.ravel(),b.ravel());d=shapely.distance(poly.exterior,q);d=np.where(shapely.contains(poly,q),-d,d).reshape(a.shape);f=RectBivariateSpline(X,Z,d,s=0);return lambda x,z:f.ev(np.clip(np.abs(x),x0,x1),np.clip(z,z0,z1))
def spg(L):L=[tuple(q) for q in L];return L+[(-x,z) for x,z in L[::-1] if x>1e-6]          # rechte Hälfte (von unten Mitte nach oben Mitte) spiegeln
_ycw=sp([(900,942),(943,925),(1125,845),(1282,757),(1436,655),(1540,575)]);_kw=sp([(900,1.95e-4),(950,2.0e-4),(1125,2.45e-4),(1282,3.3e-4),(1400,4.1e-4),(1500,4.4e-4)])
def y_front(x,z):return _ycw(z)-_kw(z)*x*x
_ych=sp([(960,-1022),(1010,-1000),(1100,-957),(1211,-896),(1312,-838),(1400,-782)]);_kh=sp([(960,.9e-4),(1030,1.3e-4),(1100,2.2e-4),(1211,3.2e-4),(1300,3.3e-4),(1420,3.3e-4)])
def y_heck(x,z):return _ych(z)+_kh(z)*x*x
WS=[(0,951),(300,957),(545,973),(505,1160),(466,1352),(300,1400),(0,1416)];WS_R=[0,0,42,900,78,500,0]                     # Frontscheibe (x,z)
HS=[(0,1010),(300,1014),(478,1030),(460,1165),(436,1284),(280,1303),(0,1312)];HS_R=[0,0,46,700,70,500,0]                 # Heckscheibe (x,z)
def _pol(L,R):
    p=spg(L);r=list(R)+[q for (x,z),q in zip(L[::-1],R[::-1]) if x>1e-6];return Polygon(fillet(p,r,5,True))
PWS=_pol(WS,WS_R);PHS=_pol(HS,HS_R);_sw=_sd(PWS,0,700,860,1600);_sh=_sd(PHS,0,700,880,1500)
_zc=sp([(700,1418),(662,1430),(561,1460),(394,1486),(208,1507),(84,1519),(-101,1525),(-267,1523),(-450,1516),(-579,1496),(-725,1450),(-834,1404),(-900,1373),(-960,1343)])
_ab=sp([(-1000,60),(-800,95),(-600,120),(0,132),(400,112),(600,88),(700,70)]);PW=3.6
def pad(x,y):
    """zwei flache Beulen im Dach beiderseits der Quernaht"""
    u=np.abs(x)-300;v=y+588;r=45.;a=np.abs(u)-96+r;b=np.abs(v)-120+r;d=np.hypot(np.maximum(a,0),np.maximum(b,0))+np.minimum(np.maximum(a,b),0)-r;return 11*st5((-d+4)/46)
def z_dach(x,y):q=np.abs(x)/540;return _zc(y)-_ab(y)*(.16*q*q+.84*q**PW)+pad(x,y)
def F(P):
    """<0 innen"""
    x,y,z=P[...,0],P[...,1],P[...,2];xa=np.abs(x);y_=np.clip(y,-1150,800);zz=np.clip(z,900,1540)
    a=(xa-x_glas(y_,zz))*.965;sw=_sw(xa,zz);b=(y-y_front(x,zz)-7*st5(sw/16))*.86;c=(z-z_dach(np.clip(x,-700,700),y_))*.97
    sh=_sh(xa,zz);ob=st5((zz-1235)/80);C=(1-ob)*24*st5((sh+3)/30)+ob*np.maximum(1.5*(sh+0),0);h=(y_heck(x,zz)-C-y)*.88
    return smx(smx(smx(a,c,26.),b,24.),h,14.)
def richtung(q):
    """Kartenpunkt (mm) -> Richtung"""
    q=np.asarray(q,float);r=np.hypot(q[...,0],q[...,1]);w=r/RK;k=np.where(r>1e-6,np.sin(w)/np.maximum(r,1e-6),1/RK);return np.stack([q[...,0]*k,q[...,1]*k,np.cos(w)],-1)
def karte(P):
    """Raumpunkt -> Kartenpunkt"""
    d=np.asarray(P,float)-C0;d=d/np.linalg.norm(d,axis=-1,keepdims=True);w=np.arccos(np.clip(d[...,2],-1,1));h=np.hypot(d[...,0],d[...,1]);k=RK*w/np.maximum(h,1e-9);return np.stack([d[...,0]*k,d[...,1]*k],-1)
def G(px,py,tief=0.):
    d=richtung(np.stack([np.asarray(px,float),np.asarray(py,float)],-1));lo=np.full(d.shape[:-1],60.);hi=np.full(d.shape[:-1],1500.)
    for _ in range(17):m=(lo+hi)/2;i=F(C0+d*m[...,None])<tief;lo=np.where(i,m,lo);hi=np.where(i,hi,m)
    fa=F(C0+d*lo[...,None])-tief;fb=F(C0+d*hi[...,None])-tief;r=lo+(hi-lo)*np.clip(-fa/np.where(np.abs(fb-fa)<1e-12,1,fb-fa),0,1);return C0+d*r[...,None]
# ================================================================ Netz: Karte (Polygon) + Formel -> glatte Haut mit gerundeten Kanten
def nrm(f,a,b,sg=1,e=.5):
    n=np.cross(f(a+e,b)-f(a-e,b),f(a,b+e)-f(a,b-e))*sg;return n/(np.linalg.norm(n,axis=-1,keepdims=True)+1e-12)
GROB=1.6;KANTE=1.;FASE=3;FERN=False                                                # >1: gröberes Netz
def dichter(q,f,hb,tol=.4,zu=True):
    """Randlinie nach Länge und Pfeilhöhe im Raum unterteilen"""
    q=V3(q,float);hb=hb*GROB;tol=tol*GROB
    for _ in range(2):
        a=q;b=np.roll(q,-1,0) if zu else q[1:];a=a if zu else q[:-1];m=(a+b)/2;A=f(a[:,0],a[:,1]);B=f(b[:,0],b[:,1]);M=f(m[:,0],m[:,1]);L=np.linalg.norm(B-A,axis=1);s=np.linalg.norm(M-(A+B)/2,axis=1);n=np.ceil(np.maximum(L/hb,np.sqrt(s/tol))).clip(1,60).astype(int)
        o=[a[i]+(b[i]-a[i])*np.linspace(0,1,n[i],endpoint=False)[:,None] for i in range(len(a))];q=np.concatenate(o+([] if zu else [q[-1:]]))
    return q
def _ring(c):
    c=V3(c.coords)[:-1,:2];o=[c[0]]
    for q in c[1:]:
        if math.hypot(*(q-o[-1]))>.45:o.append(q)
    if len(o)>3 and math.hypot(*(o[0]-o[-1]))<.45:o.pop()
    return V3(o)
def _tri(d,s):
    """Dreiecksnetz in einem Kindprozess: die Bibliothek verdirbt nach vielen Aufrufen ihren Speicher"""
    import pickle
    r,w=os.pipe();pid=os.fork()
    if pid==0:
        try:
            os.close(r);m=triangle.triangulate(d,s)
            with os.fdopen(w,'wb') as h:pickle.dump({k:np.asarray(v) for k,v in m.items()},h,4)
        finally:os._exit(0)
    os.close(w)
    with os.fdopen(r,'rb') as h:b=h.read()
    os.waitpid(pid,0)
    if not b:raise RuntimeError('Netz: Eingabe unbrauchbar')
    return pickle.loads(b)
def netz(fl,f,tol=.35,hmax=65.,hb=24.,linien=(),runden=6,nw=0,nmin=7.):
    """-> V2,T,[Randringe als Punktfolgen]. Innen verfeinert, bis die Pfeilhöhe unter tol liegt"""
    tol=tol*GROB;hmax=hmax*GROB;hb=hb*KANTE;s_=fl.simplify(tol*.45);fl=shapely.geometry.polygon.orient(s_ if s_.geom_type=='Polygon' and s_.is_valid else fl);linien=[l.simplify(tol*.45) for l in linien];linien=[q for l in linien for q in [l.intersection(fl.buffer(-1.))] if not q.is_empty];R=[dichter(_ring(c),f,hb) for c in(fl.exterior,*fl.interiors)];P_=list(R);S=[];o=0
    for q in R:n=len(q);i=np.arange(n);S.append(np.stack([i,(i+1)%n],1)+o);o+=n
    for l in linien:
        for g in(l.geoms if hasattr(l,'geoms') else [l]):
            c=V3(g.coords)[:,:2]
            if len(c)<2:continue
            z=np.linalg.norm(c[0]-c[-1])<1e-6;q=dichter(c[:-1] if z else c,f,hb,zu=z);n=len(q);i=np.arange(n);S.append((np.stack([i,(i+1)%n],1) if z else np.stack([i[:-1],i[1:]],1))+o);P_.append(q);o+=n
    PV=np.concatenate(P_);SG=np.concatenate(S);_,i1,iv=np.unique(np.round(PV,2),axis=0,return_index=True,return_inverse=True);iv=iv.ravel();o_=np.argsort(i1);r_=np.empty(len(i1),int);r_[o_]=np.arange(len(i1));SG=r_[iv[SG]];SG=np.unique(np.sort(SG[SG[:,0]!=SG[:,1]],1),axis=0);PV=PV[i1[o_]]        # doppelte Punkte zusammenlegen, sonst stürzt das Netzprogramm ab
    d=dict(vertices=PV,segments=SG)
    if fl.interiors:d['holes']=V3([Polygon(c).representative_point().coords[0] for c in fl.interiors])
    m=_tri(d,'pYYq16')
    for _ in range(runden):
        V=m['vertices'];T=m['triangles'];X=f(V[:,0],V[:,1]);e=np.zeros(len(T));lg=np.zeros(len(T))
        for i,j in((0,1),(1,2),(2,0)):a,b=T[:,i],T[:,j];c=(V[a]+V[b])/2;Y=f(c[:,0],c[:,1]);e=np.maximum(e,np.linalg.norm(Y-(X[a]+X[b])/2,axis=1));lg=np.maximum(lg,np.linalg.norm(X[a]-X[b],axis=1))
        c=V[T].mean(1);e=np.maximum(e,np.linalg.norm(f(c[:,0],c[:,1])-X[T].mean(1),axis=1));w=(e>tol)|(lg>hmax)
        if nw:                                              # Spiegelnde Teile: auch verfeinern, wo die Richtung der Fläche zu stark springt
            NV=nrm(f,V[:,0],V[:,1]);ni=NV[T].sum(1);ni/=np.linalg.norm(ni,axis=1,keepdims=True);wi=np.degrees(np.arccos(np.clip(np.min(np.stack([np.sum(ni*NV[T[:,i]],1) for i in range(3)]),0),-1,1)));wj=np.degrees(np.arccos(np.clip(np.sum(ni*nrm(f,c[:,0],c[:,1]),1),-1,1)));wx=((wj>nw)|(wi>nw*3.5))&(lg>nmin);w|=wx;e=np.where(wx,np.maximum(e,tol*3),e)
        if not w.any():break
        q=V[T];ar=np.abs((q[:,1,0]-q[:,0,0])*(q[:,2,1]-q[:,0,1])-(q[:,1,1]-q[:,0,1])*(q[:,2,0]-q[:,0,0]))/2;k=np.maximum(e/tol,(lg/hmax)**2).clip(1,7);z=dict(vertices=V,triangles=T,triangle_max_area=np.where(w,ar/k,-1.)[:,None])
        for s in('segments','vertex_markers','segment_markers','holes'):
            if s in m:z[s]=m[s]
        m=_tri(z,'prYYq16a')
    return m['vertices'],m['triangles'],R
def _geo(V,T,N,UV):
    """Geo mit Normalen je Ecke; Dreiecke so drehen, dass sie zur Normale passen"""
    q=V[T];w=np.sum(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])*N[T].sum(1),1)<0;T=T.copy();T[w]=T[w][:,::-1];return Geo(V,T,UV[T],N[T])
def flaeche(fl,f,sg=1,**k):
    """nur die Haut ohne Kante"""
    g=[]
    for q in(fl.geoms if hasattr(fl,'geoms') else [fl]):
        if q.is_empty or q.area<4:continue
        V,T,_=netz(q,f,**k);g.append(_geo(f(V[:,0],V[:,1]),T,nrm(f,V[:,0],V[:,1],sg),V/TILE))
    return join(g)
def saum(q,f,sg,r,tief,k=3):
    """gerundete Kante + Falz nach innen entlang eines Randrings (Panel liegt links)"""
    X=f(q[:,0],q[:,1]);n=nrm(f,q[:,0],q[:,1],sg);t=np.roll(X,-1,0)-np.roll(X,1,0);t/=np.linalg.norm(t,axis=1,keepdims=True)+1e-12;o=np.cross(t,n)*sg;o/=np.linalg.norm(o,axis=1,keepdims=True)+1e-12;A=[];B=[]
    for a in np.linspace(0,np.pi/2,k+1):A.append(X+o*r*np.sin(a)-n*r*(1-np.cos(a)));B.append(n*np.cos(a)+o*np.sin(a))
    if tief>0:A+=[X+o*r-n*(r+tief)];B+=[o]
    A,B=np.stack(A,1),np.stack(B,1);m=len(q);w=A.shape[1];I,J=np.meshgrid(np.arange(m),np.arange(w-1),indexing='ij');I=I.ravel();J=J.ravel();a=I*w+J;b=((I+1)%m)*w+J;T=np.concatenate([np.stack([a,b,b+1],1),np.stack([a,b+1,a+1],1)])
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(X,axis=0),axis=1))]);UV=np.stack([np.repeat(L[:,None],w,1),np.repeat(np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(A,axis=1),axis=2).mean(0))])[None],m,0)],2).reshape(-1,2)/TILE;return _geo(A.reshape(-1,3),T,B.reshape(-1,3),UV)
def haut(fl,f,mat,sg=1,r=2.5,tief=14.,falz=None,k=3,maske=None,**kw):
    """Blech/Kunststoffteil: Haut + Rundung + Falz. fl = Sollkontur (Fuge schon abgezogen)"""
    if FERN:return P((flaeche(fl.buffer(3.4,join_style=2),f,sg,**{k:v for k,v in kw.items() if k!='linien'}),mat,maske))
    p=P();i=fl.buffer(-r,join_style=1,quad_segs=3) if r>0 else fl
    for q in(i.geoms if hasattr(i,'geoms') else [i]):
        if q.is_empty or q.area<9:continue
        q=q.simplify(.04);V,T,R=netz(q,f,**kw);p.add(_geo(f(V[:,0],V[:,1]),T,nrm(f,V[:,0],V[:,1],sg),V/TILE),mat,maske)
        if r>0:
            for c in R:p.add(saum(c,f,sg,r,tief,min(k,FASE)),falz or mat,maske)
    return p
def versetzt(f,d,sg=1):
    """Fläche f um d(a,b) mm nach außen"""
    def h(a,b):
        a,b=np.broadcast_arrays(np.asarray(a,float),np.asarray(b,float));w=d(a,b) if callable(d) else d;return f(a,b)+nrm(f,a,b,sg)*np.asarray(w,float)[...,None]
    return h
def sdp(pts):
    """Vorzeichenabstand zu einem Polygon in der Karte"""
    pol=pts if isinstance(pts,Polygon) else Polygon(pts);L=V3(pol.exterior.coords)[:-1]
    def d(a,b):a,b=np.broadcast_arrays(np.asarray(a,float),np.asarray(b,float));q=shapely.points(a.ravel(),b.ravel());w=shapely.distance(pol.exterior,q);return np.where(shapely.contains(pol,q),-w,w).reshape(a.shape)
    return d
# ================================================================ Teile des Unterteils (Karte K, hinten = vorn gespiegelt)
FU=3.                                                   # halbe Fugenbreite
def glatt(L,n=90,zu=False):return spline(V3([tuple(q) for q in L],float),n,zu)
def pol(*L):q=np.concatenate([V3(l,float).reshape(-1,2) for l in L]);p=Polygon(q);return p if p.is_valid else p.buffer(0)
def rueck(f,P,ab,ach,it=14):
    """Kartenpunkt zu einem Raumpunkt: f(a,b)[ach] = P[ach] (Newton)"""
    P=np.atleast_2d(V3(P,float));u=np.broadcast_to(V3(ab,float),(len(P),2)).copy();i,j=['xyz'.index(c) for c in ach]
    for _ in range(it):
        X=f(u[:,0],u[:,1]);A=(f(u[:,0]+.5,u[:,1])-f(u[:,0]-.5,u[:,1]));B=(f(u[:,0],u[:,1]+.5)-f(u[:,0],u[:,1]-.5));r=P-X;D=A[:,i]*B[:,j]-A[:,j]*B[:,i];u+=np.clip(np.stack([(r[:,i]*B[:,j]-r[:,j]*B[:,i])/D,(A[:,i]*r[:,j]-A[:,j]*r[:,i])/D],1),-60,60)
    return u
def ell(c,a,b,n=48,e=2.):w=np.linspace(0,2*np.pi,n,endpoint=False);return np.stack([c[0]+a*np.sign(np.cos(w))*np.abs(np.cos(w))**(2/e),c[1]+b*np.sign(np.sin(w))*np.abs(np.sin(w))**(2/e)],1)
def rr(y0,y1,z0,z1,r,st=9):return fillet([(y0,z0),(y1,z0),(y1,z1),(y0,z1)],r,st,True)
def tyz(z):return _tf(z)
_tf=sp([(290,495.5),(303,497),(470,513),(640,528),(760,528.5),(858,526),(930,515.5),(984,506),(1000,502)])          # Türfuge: y über z
_zt=np.linspace(150,TW,400);_zz=K(np.full(400,SM),_zt)[:,2]
def z_t(t):return np.interp(t,_zt,_zz)
def t_z(z):return np.interp(z,_zz,_zt)
def fT(y,t):
    """Türkarte: y statt s (rechts, beide Hälften)"""
    y,t=np.broadcast_arrays(np.asarray(y,float),np.asarray(t,float));P=K(SY(np.abs(y)),t);P[...,1]=y;return P
# ---------------------------------------------------------------- Umrisse
E_BUG=glatt([(766,650),(772,692),(782,712),(787,751),(804,807),(826,853),(838,900),(839,953),(839,TW+4)],60)       # Fuge der Eckhaube
E_BL=glatt([(0,924),(120,924),(240,925),(355,929),(470,935),(545,936),(588,931),(620,917),(641,892),(649,862),(642,840),(615,826),(560,818),(480,806),(400,796),(300,785),(180,780),(80,779),(0,779)],120)
E_EI=np.concatenate([[(0,473),(303,473)],glatt([(360,473.5),(399,472),(427,463),(443,445),(452,418),(461,357),(470,300),(477,250),(482,219)],50)])
E_AR=glatt([(543,215),(547,250),(551,297),(556,340),(564,398),(574,463),(589,524),(613,578),(647,622),(704,665),(756,692),(813,702),(878,702.5),(948,697),(1022,682),(1074,658),(1113,621),(1138,575),(1152,522)],140)                                        # Radlauf außen
E_IN=glatt([(596,192),(604,259),(613,340),(630,430),(656,503),(695,564),(752,611),(813,630),(874,636),(948,627),(1013,602),(1065,561),(1104,505),(1133,431),(1152,340),(1158,250),(1159,147)],140)       # Radlauf innen (Öffnung)
def spiegelS(L):L=V3(L,float);return np.concatenate([L,(L*[-1,1])[::-1]])
P_BL=pol(spiegelS(E_BL));P_EI=pol(spiegelS(E_EI));P_BLK=P_BL.buffer(0)
_dbl=sdp(P_BL);_dei=sdp(P_EI)
# Scheinwerfermulde: Boden = Ebene quer zur Lampenachse, läuft außen in die Haut aus
L_MU=fillet([(320,550),(527,552),(567,672),(554,744),(317,744)],[66,70,170,64,66],3,True);_dmu=sdp(L_MU)
LAMPE=V3([437,1116.3,645.3]);LA=unit((math.sin(rad(1)),math.cos(rad(1))*math.cos(rad(9)),math.sin(rad(9))))      # aus sechs Fotos zurückgerechnet
def mulde(P,s,t):
    """Tiefe (entlang y): außen eine weiche Fase, innen eine Stufe auf den Boden. Boden = Ebene quer zur Lampenachse; wo die Haut außen zurückweicht, bleibt nur ein Kragen um die Leuchte stehen"""
    d=-_dmu(np.abs(s),t);X=np.abs(P[...,0])-LAMPE[0];Z=P[...,2]-LAMPE[2];e=P[...,1]-LAMPE[1]-(15.6-X*LA[0]-Z*LA[2])/LA[1];b=smax(e,15.,8);r=np.hypot(X,Z*1.01);w=st5((r-63)/20);b=e*(1-w)+b*w
    x=st5((d+3)/20);y=st5((d-12)/17);return np.where(d<-3,0.,5.5*x*(1-y)+b*y)
def fB(s,t):
    P=K(s,t);u=np.asarray(t,float)-655.;P[...,1]+=2.6*np.exp(-(np.sqrt(u*u+20)-4.47)/62)*st5((415-np.abs(s))/140)-mulde(P,s,t);return P          # weiche Querkante zwischen den Scheinwerfern
def lampen_loch(f,R,c=LAMPE,ax=LA,ab=(447,647),n=56):
    e1=unit(np.cross((0,0,1),ax));e2=np.cross(ax,e1);w=np.linspace(0,2*np.pi,n,endpoint=False);q=c+R*(np.cos(w)[:,None]*e1+np.sin(w)[:,None]*e2);return rueck(f,q,ab,'xz')
_w8=np.linspace(0,2*np.pi,41)
def bug():
    """Bugverkleidung (Lack) mit Löchern für Blende, Einsatz, Scheinwerfer"""
    unten=glatt([(482,219),(500,224),(525,235),(549,250)],10);mitte=(E_AR[4:]*.55+resample(E_IN,140)[4:]*.45)
    i=np.argmin(np.linalg.norm(mitte-E_BUG[2],axis=1));r=np.concatenate([E_EI[2:-1],unten,[(575,262)],mitte[8:i],E_BUG[1:-1],[(839,TW-1.5)]]);fl=pol(spiegelS(np.concatenate([[(0,473)],r,[(0,TW-1.5)]])))
    fl=fl.buffer(-FU,join_style=1).difference(P_BL.buffer(1.5));L=lampen_loch(fB,58.5);fl=fl.difference(Polygon(L)).difference(Polygon(L*[-1,1]))
    lin=[LineString(np.concatenate([q*[a,1],q[:1]*[a,1]])) for a in(1,-1) for q in(inset(ccw(L_MU),d) for d in(-3,4,11,16,20.5,25,30))]+[LineString(np.stack([a*(437+R*np.cos(_w8)),647+R*np.sin(_w8)],1)) for a in(1,-1) for R in(64,69,74,79,84)]+[LineString([(-330,655),(330,655)])]
    return haut(fl,fB,'lack',sg=-1,r=3,tief=16,tol=.3,hmax=70,hb=26,linien=lin)
# ---------------------------------------------------------------- Tür, Eckteil, Schweller, Radlauf
_tt=np.linspace(t_z(303.),TW,60);_dt=np.stack([tyz(z_t(_tt)),_tt],1)
D_T=Polygon(fillet(np.concatenate([_dt,(_dt*[-1,1])[::-1]]),[26]+[0]*118+[26],8,True))        # Türkarte (y,t): Mitte der Fuge
_bl=[(470,t_z(303.)),(351,284),(332,272),(310,262),(243,251),(130,247),(0,246)]
D_BLENDE=pol(np.concatenate([glatt(_bl[1:],40),(glatt(_bl[1:],40)*[-1,1])[::-1]]),[(-352,284),(-352,320),(352,320),(352,284)])   # graue Schwellerblende
D_STREIF=D_T.buffer(12,quad_segs=8).intersection(box(-700,280,700,TW)).union(D_T.buffer(12,quad_segs=8).intersection(box(-700,150,700,300))).union(D_BLENDE)
def nach_s(pg):return shapely.transform(pg,lambda q:np.stack([SM-q[:,0],q[:,1]],1))
L_GR=rr(439,636,803,913,46,6);_dgr=sdp(L_GR);L_FE=rr(404,503,808,905,44,6);_dfe=sdp(L_FE);L_MD=rr(10,322,325,487,62,9);_dmd=sdp(L_MD);L_MI=rr(45,268,349,463,40,8);_dmi=sdp(L_MI)          # ovales Feld: äußere Rille und innerer Boden (Schräge vorn breiter)
L_FA=glatt([(-385,150),(-384,300),(-379,400),(-361,470),(-322,514),(-262,533),(-180,539),(-60,541),(100,540),(200,536),(268,527),(316,506),(349,467),(367,400),(375,300),(376,150)],90);_dfa=sdp(L_FA)
def fD(y,t):
    """rechte Tür: Facette, Mulde, ovales Feld am Scharnier (vorn), halbe Griffmulde hinten"""
    D=np.maximum(.5*(-_dfa(y,t)+np.sqrt(_dfa(y,t)**2+5)),0)/62;m=_dmd(y,t);mi=_dmi(y,t);h=-6.2*D*np.exp(1-D)*st5((505-np.abs(y))/150)-9.5*st5(np.clip((-1-m)/np.maximum(-1-m+np.maximum(mi,0),1e-6),0,1))*(m<-1)-2.0*np.maximum(0,1-np.abs(m)/2.1)-2.4*st5((1-_dfe(y,t))/7)-2.6*st5((1-_dgr(-np.asarray(y,float),t))/14);P=fT(y,t);P[...,0]+=h;return P
def tuerhaut():
    fl=D_T.buffer(-FU,join_style=1).intersection(box(-700,100,700,TW-1.));ln=[LineString(np.concatenate([q,q[:1]])).intersection(fl.buffer(-4)) for q in(L_MD,inset(ccw(L_MD),2.1),inset(ccw(L_MD),-2.1),inset(ccw(L_MD),-6.5),inset(ccw(L_MD),6),inset(ccw(L_MD),11),L_MI,inset(ccw(L_MI),-6),L_FE,inset(ccw(L_FE),6),L_GR*[-1,1],inset(ccw(L_GR),4)*[-1,1],inset(ccw(L_GR),9)*[-1,1],inset(ccw(L_GR),-3)*[-1,1],inset(ccw(L_FE),3),L_FA,inset(ccw(L_FA),5),inset(ccw(L_FA),-5))]
    return haut(fl,fD,'lack',r=3,tief=40,tol=.3,hmax=90,hb=30,linien=[l for l in ln if not l.is_empty])
def fG(s,t):
    """Eckteil mit halber Griffmulde (nur hinten rechts und vorn links)"""
    P=K(s,t);y=SM-np.asarray(s,float);P[...,0]-=27*st5((3-_dgr(y,t))/24);return P
def eckteil(griff):
    m=(E_AR*.55+resample(E_IN,140)*.45);i=np.argmin(np.abs(m[:70,0]-770));j=np.argmin(np.abs(m[70:,0]-1118))+70
    A_=pol(E_BUG[2:-1],[(839,TW-1.5),(SM-450,TW-1.5),(SM-450,520),(1140,500)],m[i:j][::-1]).buffer(-FU,join_style=1);A_=A_.union(pol([(800,TW-1.5-FU*2),(SM-450,TW-1.5-FU*2),(SM-450,TW-1),(842+FU,TW-1)]))
    B_=nach_s(D_STREIF.intersection(box(1.2,150,700,TW-1)));fl=A_.union(B_).difference(nach_s(D_T.buffer(FU,join_style=1)));fl=max(fl.geoms,key=lambda g:g.area) if hasattr(fl,'geoms') else fl
    ln=[];q0=SM-L_GR[:,0]
    if griff:
        for d in(-2,6,14,22):q=inset(ccw(L_GR),d);l=LineString(np.stack([SM-q[:,0],q[:,1]],1)).intersection(fl.buffer(-5));ln+=[l] if not l.is_empty else []
    return haut(fl,fG if griff else K,'lack',sg=-1,r=3,tief=16,tol=.3,hmax=80,hb=26,linien=ln)
_dar=sdp(pol(E_AR,[(1190,522),(1190,100),(500,100)]))
_KA=rueck(K,np.stack([np.zeros(4),[897.,789,789,897],[643.,643,680,680]],1),(840,660),'yz');L_KA=fillet(_KA,9,10,True);_dka=sdp(L_KA)
def fA(s,t):
    """Radlaufleiste: liegt 3-9 mm auf, mit Kasten"""
    h=1.5+7*st5(-_dar(s,t)/34)*(1-.55*st5((np.asarray(s,float)-1080)/60)*0)+9*st5((1.5-_dka(s,t))/7);s,t=np.broadcast_arrays(s,t);return K(s,t)+nrm(K,s,t,-1)*h[...,None]
D_FUSS=451.
def radlauf():
    fl=pol(E_AR,[(1150,560),(SY(D_FUSS+1.2),560),(SY(D_FUSS+1.2),151),(1159,151)],E_IN[::-1]).difference(nach_s(D_STREIF.buffer(1.5)))
    fl=max(fl.geoms,key=lambda g:g.area) if hasattr(fl,'geoms') else fl;q=np.concatenate([L_KA,L_KA[:1]]);a_,b_=resample(E_AR,70),resample(E_IN,70);ll=[l.difference(Polygon(q).buffer(5)) for l in(LineString(a_*(1-w)+b_*w).intersection(fl.buffer(-8)) for w in(.25,.5,.75))];return haut(fl,fA,'plastik',sg=-1,r=4,tief=24,tol=.35,hmax=70,hb=24,linien=ll+[LineString(q),LineString(np.concatenate([a:=inset(ccw(L_KA),6),a[:1]]))])
def fS(y,t):
    P=fT(y,t);z=np.asarray(P[...,2]);w=st5((408-np.abs(P[...,1]))/50);P[...,0]+=1.5+w*(11*np.exp(-((z-219)/13.)**2)-7*st5((208-z)/10)-5*np.exp(-((z-246)/16)**2));return P
def schweller():
    fl=pol([(-449.5,160),(-401,163),(-340,184),(340,184),(401,163),(449.5,160),(449.5,320),(-449.5,320)]).difference(D_STREIF.buffer(1.5));fl=max(fl.geoms,key=lambda g:g.area) if hasattr(fl,'geoms') else fl
    return haut(fl,fS,'plastik',r=4,tief=30,tol=.35,hmax=70,hb=26,linien=[LineString([(-395,z),(395,z)]) for z in(206,213,219,225,232)])
# ---------------------------------------------------------------- Stoßfängereinsatz und Blende
# Kissen im Stoßfänger: aus fünf Fotos ausgemessen (|s|, t, Höhe über der Grundfläche)
_PK=V3([(182,387,9),(403,387,9),(214,340,38),(380,340,38),(221,275,37),(380,273,36.5),(178,212,5),(441,210,3.5)],float)
_PT=[(0,1,3),(0,3,2),(2,3,5),(2,5,4),(1,3,5),(1,5,7),(0,2,4),(0,4,6),(4,5,7),(4,7,6)]                         # oben, Stirn, Seite außen, Seite innen, Kinn
_EA=np.concatenate([E_EI[1:],[(500,110)]]);_dea=sdp(np.concatenate([[(-700,473)],[(303,473)],_EA[1:],[(-700,110)]]))    # Umriss, unten offen
L_KI=[(182,387),(403,387),(441,210),(446,186),(175,186),(178,212)];_dki=sdp(fillet(L_KI,[8,16,0,0,0,0],20,True))
L_TA=[(-400,560),(152,560),(156.5,466),(162,437),(162,252),(-400,252)];_dta=sdp(fillet(L_TA,[0,0,0,0,18,0],20,True))
def _hE(a,t):
    d=-_dea(a,t);w=26+12*st5((t-395)/45);h=18*np.clip(d/w,0,1)-.04*np.maximum(d-w,0)-10*np.clip((244-t)/36,0,1)*(a<176)          # Rahmen: Schräge außen, dann flach
    b=np.full(a.shape,-1e9);k=np.zeros(a.shape)
    for q in _PT:
        A,B,C=_PK[list(q)];D=(B[0]-A[0])*(C[1]-A[1])-(C[0]-A[0])*(B[1]-A[1]);v=((a-A[0])*(C[1]-A[1])-(C[0]-A[0])*(t-A[1]))/D;w_=((B[0]-A[0])*(t-A[1])-(a-A[0])*(B[1]-A[1]))/D;u=1-v-w_;m=np.minimum(np.minimum(u,v),w_);z=u*A[2]+v*B[2]+w_*C[2]-(1.6 if 4 in q and (7 in q) and 0 not in q else 0);o=m>b;b=np.where(o,m,b);k=np.where(o,z,k)
    x=np.clip(_dki(a,t)/3.5,0,1);h=k*(1-x)+h*x;return h-np.clip(-_dta(a,t)/19,0,1)*43                                          # Tasche fürs Schild
_WE=[(0,0,2.)]+[(1.7*math.cos(w),1.7*math.sin(w),1.) for w in np.arange(6)*np.pi/3]+[(3.*math.cos(w),3.*math.sin(w),.7) for w in(np.arange(8)+.5)*np.pi/4]
def fE(s,t):
    """Stoßfängereinsatz: Körper mit ebenen Flächen, Kanten 3 mm gerundet (Mittel über eine kleine Scheibe)"""
    s,t=np.broadcast_arrays(np.asarray(s,float),np.asarray(t,float));a=np.abs(s);h=sum(w*_hE(np.abs(a+x),t+y) for x,y,w in _WE)/sum(w for _,_,w in _WE);return K(s,t)+nrm(K,s,t,-1)*h[...,None]
def beiderseits(ln,w):
    """statt einer Netzlinie auf der Kante je eine links und rechts davon: ebene Flächen bleiben eben, nur die Kante ist rund"""
    u=shapely.unary_union([l.buffer(w,cap_style=2,join_style=1,quad_segs=2) for l in ln]);return [LineString(r.coords) for g in getattr(u,'geoms',[u]) for r in(g.exterior,*g.interiors)]
def einsatz():
    fl=P_EI.buffer(0);u=glatt([(482,219),(450,211),(325,207),(160,208),(0,210)],30);fl=pol(spiegelS(np.concatenate([E_EI,u[1:]]))).buffer(-2,join_style=1);ln=[];g=np.concatenate([[(170,473),(303,473)],E_EI[2:],[(486,190)]]);n=np.stack([np.gradient(g[:,1]),-np.gradient(g[:,0])],1);n/=np.linalg.norm(n,axis=1,keepdims=True);w=26+12*st5((g[:,1]-395)/45);c1=g+n*w[:,None];c1=c1 if c1[0,1]<473 else g-n*w[:,None]
    pk=lambda *i:[tuple(_PK[k][:2]) for k in i];ta=fillet(L_TA[1:5]+[(0,252)],[0,0,0,18,0],20);ti=[(133,480),(143,437),(143,271),(0,271)]
    for a in(1,-1):ln+=[LineString(V3(q)*[a,1]) for q in(c1,pk(2,3),pk(4,5),pk(0,2,4,6),pk(1,3,5,7),L_KI+L_KI[:1],ta,ti)]
    ln=beiderseits(ln,4.);p=haut(fl,fE,'plastik',sg=-1,r=2.5,tief=30,tol=.3,hmax=60,hb=15,nw=8,nmin=11.,linien=ln);q=P_EI.buffer(13).intersection(box(-700,206,700,520)).difference(P_EI.buffer(-9));p.add(flaeche(q,versetzt(K,lambda s,t:-15.-14*st5((180-np.abs(np.asarray(s,float)))/12),-1),-1,tol=.8,hmax=90,hb=40),'plastik');return p
TAG=V3([550,1007,881.]);TA=unit((math.sin(rad(24)),math.cos(rad(24)),.10));TAG_ST=rueck(K,[TAG],(590,880),'xz')[0]
L_TR=fillet([(608,850),(630,888),(606,918),(530,917),(479,903),(511,840)],[30,30,26,30,7,9],8,True);_dtr=sdp(L_TR)
P_BA=pol(spiegelS([(0,922)]+list(E_BL[2:70])+list(glatt([(646,845),(614,832),(558,826),(480,816),(400,808),(300,799),(180,795),(80,794),(0,794)],40)))).buffer(-3.5)      # Blendenplatte
def fV(s,t):
    a=np.abs(np.asarray(s,float));t=np.asarray(t,float);P=K(s,t);d=2+15*st5((918-t)/125)*st5((640-a)/160)+st5((640-a)/600)*0+st5((3-_dtr(a,t))/(8+9*st5((a-505)/30)))*(2.5+11*st5((a-478)/95))+2.6*st5((t-(909-.012*(a-240)))/2.5)*st5((a-232)/4)*st5((566-a)/4)
    return P-nrm(K,s,t,-1)*d[...,None]
def blende():
    L=lampen_loch(fV,25.5,TAG,TA,TAG_ST,40);fl=P_BA.difference(Polygon(L)).difference(Polygon(L*[-1,1]));ln=[]
    for a in(1,-1):ln+=[LineString(np.concatenate([q,q[:1]])*[a,1]).intersection(fl.buffer(-4)) for q in(inset(ccw(L_TR),-4.5),inset(ccw(L_TR),-1),inset(ccw(L_TR),2.8))]
    ln+=[l for l in(LineString([(-468,z),(468,z)]).intersection(fl.buffer(-6)) for z in(822,846,870,890,902)) if not l.is_empty]
    p=haut(fl,fV,'schwarz',sg=-1,r=2.5,tief=20,tol=.4,hmax=75,hb=23,nw=6,nmin=11.,linien=[l for l in ln if not l.is_empty]);p=P(*[(g,'feder' if m=='schwarz' else m,b_) for g,m,b_ in p.it])          # 'feder' = seidenmattes Schwarz (rocks_palette.json)
    f=versetzt(K,lambda s,t:-19.-0*np.asarray(s),-1);q=P_BL.buffer(8);p.add(flaeche(q.difference(P_BA.buffer(-14)),f,-1,tol=.5,hmax=80,hb=36),'plastik');return p
# ================================================================ Teile des Glashauses (Karte G)
def k3(L,n=0):
    """Raumpunkte -> Kartenlinie; n>0: vorher als glatte Kurve mit n Punkten"""
    L=V3([tuple(q) for q in L],float);L=spline(L,n) if n else np.concatenate([a+(b-a)*np.linspace(0,1,9,endpoint=False)[:,None] for a,b in zip(L[:-1],L[1:])]+[L[-1:]]);return karte(L)
def fuss(s0,s1,dz=0.,n=40):s=np.linspace(s0,s1,n);return karte(np.stack([_w(q)*[1,1,1] for q in s])+[0,0,dz])
_SP=770.                                                # s der Säule am Fensterfuß
_Sv=float(np.argmin(np.linalg.norm(np.stack([_w(q) for q in np.arange(300,1300)])-[583,803,977],axis=1))+300)
_Sh=float(np.argmin(np.linalg.norm(np.stack([_w(q) for q in np.arange(300,1300)])-[566,786,979],axis=1))+300)
V_SAE=[tuple(_w(_Sv)),(562,747,1087),(539,672,1219),(514,601,1354)]                       # Außenlinie der vorderen Säule
H_SAE=[tuple(_w(_Sh)*[1,-1,1]),(547,-709,1113),(529,-647,1239),(512,-592,1352)]            # hintere
T_OBEN=[(538,418,1372.5),(541,210,1378),(541,0,1380.5),(541,-210,1378),(538,-416,1372)]
def _tk(z,s=1):return (_xg(z),s*ye(z),z)
_L=lambda a:LineString(a)
K_VS=k3(V_SAE,40);K_HS=k3(H_SAE,40);K_TO=k3(T_OBEN,40);K_TV=k3([_tk(z) for z in np.linspace(984,1372.5,12)]);K_TH=k3([_tk(z,-1) for z in np.linspace(984,1372,12)])
_F_v=fuss(0,_Sv);_F_ev=fuss(_Sv,SY(506),n=20);_F_t=fuss(SY(506),SM,n=30);_F_t=np.concatenate([_F_t,(_F_t*[1,-1])[::-1][1:]]) if False else np.concatenate([_F_t,karte(np.stack([_w(q)*[1,-1,1] for q in np.linspace(SM,SY(506),30)[1:]]))])
_F_eh=karte(np.stack([_w(q)*[1,-1,1] for q in np.linspace(SY(506),_Sh,20)]))
K_VO=k3([V_SAE[-1],(527,512,1364),T_OBEN[0]],16);K_HO=k3([T_OBEN[-1],(526,-506,1362),H_SAE[-1]],16)          # Oberkanten der Eckfenster
def rund(pg,r):return pg.buffer(-r,quad_segs=8).buffer(r,quad_segs=8)
D_TO=rund(pol(_F_t,K_TH,K_TO[::-1],K_TV[::-1]),18).union(pol(_F_t,K_TH[:12],K_TV[:12][::-1]).intersection(pol(_F_t,K_TH,K_TO[::-1],K_TV[::-1])))          # Türoberteil
D_EV=pol(_F_ev,K_TV,K_VO[::-1],K_VS[::-1]);D_EH=pol(_F_eh,K_HS,K_HO[::-1],K_TH[::-1])
def spk(L):return V3(L)*[-1,1]
D_NAHT=k3([(512,-592,1352),(501,-601,1381),(478,-606,1408),(431,-597,1437),(389,-590,1458),(300,-600,1478),(200,-618,1492),(100,-624,1499),(0,-625,1500)],60)
D_NAHT=karte(G(*D_NAHT.T))
D_VORN=pol(spiegelS(np.concatenate([_F_v,K_VS[1:],K_VO[1:],K_TO[1:],K_HO[1:],D_NAHT[1:]])))
def scheibe3(pg,yf):q=V3(pg.exterior.coords)[:-1];q=np.concatenate([a+(b-a)*np.linspace(0,1,max(2,int(np.hypot(*(b-a))/30)),endpoint=False)[:,None] for a,b in zip(q,np.roll(q,-1,0))]);return pol(karte(np.stack([q[:,0],yf(q[:,0],q[:,1]),q[:,1]],1)))
D_FS=scheibe3(PWS,y_front);D_HS=scheibe3(PHS,y_heck)
D_DG=pol(fillet(k3([(395,602,1420),(395,300,1458),(393,-70,1480),(130,-52,1521),(-130,-52,1521),(-393,-70,1480),(-395,300,1458),(-395,602,1420),(-150,617,1440),(150,617,1440),(395,602,1420)])[:-1],0,9,True));D_DG=rund(D_DG,48)
RAND_U=[(tuple(_w(_Sh)*[1,-1,1])),(557,-840,969),(536,-905,964),(495,-960,966),(400,-1003,973),(200,-1027,981),(0,-1034,984)]                                # Unterkante Heckrahmen
K_RU=k3(RAND_U,60)
def _lippe(q,W):
    """gerundete Unterkante des Heckrahmens: Kante auf G, Richtung nach oben, Rundungslänge (läuft am Eckfenster aus)"""
    C=G(q[:,0],q[:,1]);n=nrm(G,q[:,0],q[:,1],1);u=V3([0,0,1.])-n*n[:,2:3];u/=np.linalg.norm(u,axis=1,keepdims=True);return C,n,u,np.minimum(15.,.42*np.linalg.norm(W-C,axis=1))[:,None]
def _fusslinie(n):s=np.linspace(-_Sh,_Sh,n);return np.stack([_w(abs(q))*[np.sign(q) if q else 1,-1,1] for q in s])+[0,0,1.]
def _rand_unten(n):return resample(np.concatenate([spk(K_RU),K_RU[::-1][1:]]),n)
_q=_rand_unten(121);_C,_n,_u,_l=_lippe(_q,_fusslinie(121));K_RU2=karte(_C+_u*_l)[60:]                       # Haut endet an der Rundung (Mitte -> rechts)
D_HECK=pol(spiegelS(np.concatenate([K_RU2,[K_RU[0]],K_HS[1:],D_NAHT[1:]])))
def _oeff(L):return rund(pol(karte(G(*karte(V3(L,float)).T)*1.)),30)
FE_T=[(616,394,1012),(618,351,1000),(621,0,997),(618,-351,1000),(616,-394,1012),(607,-424,1056),(579,-434,1187),(564,-429,1256),(555,-406,1300),(552,-357,1315),(551,0,1319),(552,357,1315),(555,406,1300),(564,429,1256),(579,434,1187),(607,424,1056)]
FE_T=[(x,y*.985,z) for x,y,z in FE_T]
D_FT=rund(pol(k3(FE_T+FE_T[:1],220)[:-1]),20)                                           # Öffnung im Türglas
D_GV=rund(pol(k3([(601,548,1026),(549,468,1302),(538,496,1334),(534,540,1328),(575,722,1024),(601,548,1026)])),14)
D_GH=rund(pol(k3([(603,-548,1026),(569,-478,1214),(541,-458,1338),(526,-556,1327),(547,-694,1129),(562,-737,1024),(603,-548,1026)])),16)
def ring_innen(pg,b):return pg.difference(pg.buffer(-b))
def klar(fl,mat='glas',tief=-.4,beide=True,**k):
    fl=fl.buffer(4.,join_style=1)                       # 4 mm unter den schwarzen Rand, sonst blitzt an der Kante Licht durch
    k={**dict(tol=.45,hmax=110,hb=40),**k};f=lambda a,b:G(a,b,tief);g=flaeche(fl,f,1,**k);p=P((g,mat,None))
    if beide:h=flaeche(fl,lambda a,b:G(a,b,tief-3.),1,**k).flip();p.add(h,mat)
    return p
def fritte(fl,offen,r=1.6,tief=9.,tol=.4):
    """lackierter Glasrand rund um die klare Öffnung: vorne glänzend, hinten matt"""
    p=P();a=fl.buffer(-r,join_style=1).difference(offen);p.add(flaeche(a,G,1,tol=tol,hmax=90,hb=30),'schwarz');p.add(flaeche(fl.difference(offen),lambda x,y:G(x,y,-4.),1,tol=.7,hmax=110,hb=40).flip(),'plastik')
    for c in(fl.buffer(-r,join_style=1).exterior,):
        q=dichter(shapely_ring(c),G,26);p.add(saum(q,G,1,r,tief,2),'schwarz')
    for c in(offen.geoms if hasattr(offen,'geoms') else [offen]):
        q=dichter(shapely_ring(c.exterior),G,40);A_=np.stack([G(q[:,0],q[:,1],0.),G(q[:,0],q[:,1],-4.)],1);g=grid(A_,True,False);m=A_.mean((0,1));z=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);p.add(g if np.sum(z*(m-g.V[g.T].mean(1)))>0 else g.flip(),'schwarz')
    return p
def shapely_ring(c):return _ring(shapely.geometry.polygon.orient(Polygon(c)).exterior)
def dach():
    """Dach vorn mit Säulen, Heckrahmen (mattschwarz)"""
    v=D_VORN.buffer(-2.5,join_style=1).difference(D_FS.buffer(2.)).difference(D_DG.buffer(2.5));h=D_HECK.buffer(-2.5,join_style=1).difference(D_HS.buffer(1.))
    pl=[]
    for sx in(-1,1):
        for d in(5,-14,-28,-42):
            e=fillet([(sx*300-96-d*0,-588-120),(sx*300+96,-588-120),(sx*300+96,-588+120),(sx*300-96,-588+120)],45,10,True);e=V3(Polygon(e).buffer(d,quad_segs=6).exterior.coords)[:,:2];pl.append(LineString(karte(np.stack([e[:,0],e[:,1],z_dach(e[:,0],e[:,1])],1))))
    vl=[D_FS.buffer(d,quad_segs=6).exterior for d in(6,11,17)]+pl;hl=[D_HS.buffer(d,quad_segs=6).exterior for d in(9,18,28)]+pl
    def in_(L,f):return [q for q in(l.intersection(f.buffer(-6)) for l in L) if not q.is_empty]
    p=haut(v,G,'lack2',1,3.,12,tol=.45,hmax=95,hb=34,linien=in_(vl,v));p+=haut(h,G,'lack2',1,4.,26,tol=.45,hmax=95,hb=30,linien=in_(hl,h));return p
def fugengrund():
    """schwarzes Dichtungsband 6 mm unter allen Fugen des Glashauses: ohne das sieht man durch die Fugen ins Freie (unter dem Dachueberstand hinten ist die Fuge auf der Karte 1, in echt aber 10 mm breit)"""
    b=unary(*[shapely.geometry.LineString(D.exterior.coords).buffer(13.,quad_segs=3) for D in(D_FS,D_HS,D_DG,D_VORN,D_HECK,D_EV,D_EH,spm(D_EV),spm(D_EH))]);w=b.intersection(unary(D_VORN,D_HECK,D_EV,D_EH,spm(D_EV),spm(D_EH),D_FS,D_HS,D_DG).buffer(-1.)).difference(unary(*[q.buffer(1.5) for q in(D_TO,spm(D_TO),D_GV,D_GH,spm(D_GV),spm(D_GH))]))
    return P((flaeche(w.simplify(.8),lambda x,y:G(x,y,-6.),1,tol=1.6,hmax=240,hb=110),'gummi',None))
def heckboden():
    """Unterkante des Heckrahmens: Rundung von etwa 12 mm, darunter die Schräge bis zur Lackkante"""
    n=57;W=_fusslinie(n);q=_rand_unten(n);C,nn,u,l=_lippe(q,W);d=W-C;d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9;S=C+u*l;E=C+d*l;Q=[S+u*l*.75+nn*.35,S+nn*.35]
    for a in(.2,.4,.6,.8,1.):Q.append(S*(1-a)**2+C*2*a*(1-a)+E*a*a)
    Q+=[W*[.99,.995,1]+[0,0,4],W+[0,0,-3]];g=grid(np.stack(Q,1));z=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);g=g if np.sum(z*np.repeat(nn,len(Q),0)[g.T[:,0]])>0 else g.flip();return P((g,'lack2',None))
def g_n(g):
    n=np.zeros_like(g.V);np.add.at(n,g.T.ravel(),g.N.reshape(-1,3));return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-9)
def innenschale():
    """schwarzer Grund hinter den Fugen der Rahmen (innen liegt der Himmel davor)"""
    al=unary(D_VORN,D_HECK,D_EV,D_EH,spm(D_EV),spm(D_EH));w=al.difference(unary(D_FS.buffer(-34),D_HS.buffer(-26),D_DG.buffer(-42),D_GV.buffer(-1),D_GH.buffer(-1),spm(D_GV.buffer(-1)),spm(D_GH.buffer(-1))));return P((flaeche(w,lambda a,b:G(a,b,-11.),1,tol=3.,hmax=260,hb=90),'plastik',None))
def unary(*a):return shapely.unary_union([q.buffer(.05) for q in a])
def spm(pg):return shapely.transform(pg,lambda q:q*[-1,1])
def scheibe_vorn():o=rund(D_FS.buffer(-36),30);return fritte(D_FS,o)+klar(o)
def scheibe_heck():o=rund(D_HS.buffer(-26),30);return fritte(D_HS,o),klar(o)
def dachglas():o=rund(D_DG.buffer(-44),30);return fritte(D_DG,o)+klar(o,'glas_dunkel')
def eckscheiben():
    a=fritte(D_EV.buffer(-2.5,join_style=1),D_GV);b=fritte(D_EH.buffer(-2.5,join_style=1),D_GH);return a.both()+klar(D_GV).both(),b.both(),klar(D_GH).both()
def tueroberteil():
    """Türoberteil: glänzend schwarzer Rand 45 tief, feste Scheibe oben"""
    fl=D_TO.buffer(-2.5,join_style=1);p=haut(fl.difference(D_FT),G,'schwarz',1,2.2,40,tol=.4,hmax=90,hb=30);return p
# ================================================================ Kleinteile
HIER=os.path.dirname(os.path.abspath(__file__))
SCHRIFT='/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf';SCHRIFT=SCHRIFT if os.path.exists(SCHRIFT) else HIER+'/autos_schrift.ttf'
H_=lambda p:p.xf(S=(1,-1,1))                            # vorn -> hinten
D180=lambda p:p.xf(rotm((0,0,1),180))                   # rechte Tür -> linke Tür
def rahmen_an(o,ax,up=(0,0,1)):
    """Lagematrix: lokale Z-Achse = ax, Y etwa nach oben"""
    ax=unit(ax);e1=unit(np.cross(up,ax));return dict(R=np.stack([e1,np.cross(ax,e1),ax],1),t=o)
def auf(f,a,b,sg):
    p=f(np.array([float(a)]),np.array([float(b)]))[0];return rahmen_an(p,nrm(f,np.array([float(a)]),np.array([float(b)]),sg)[0])
LP=dict(rahmen_an(LAMPE+LA*15,LA),S=(1.14,1.14,1));TP=rahmen_an(TAG+TA*3,TA)       # die Gläser stehen etwas aus der Mulde heraus (ae_14)
def halb(prof,oben,n=20,sp=1.2):
    """halbe Drehform, um sp mm von der Mitte weggerückt"""
    g=rev(prof,n,0,180);g=g if oben else g.xf(rotm((0,0,1),180));return g.xf(t=(0,sp if oben else -sp,0))
def lampentopf():
    """Einfassung und Rückwand der großen runden Leuchte (rechts vorn)"""
    p=P((lathe([(52.3,-46),(52.3,-1),(51.4,1.4),(50.2,1.4),(50.2,-23)],44,.8),'schwarz',None),(rev([(50.4,-22.5),(0,-22.5)],16),'plastik',None),(rev([(50.1,-20),(49.9,-.6)],44).flip(),'chrom',None));return p.xf(**LP)
def scheinwerfer(oben,mat='licht_vorn'):
    """halber Freiflächenspiegel: viele kleine ebene Felder, dazu eine Birne. oben Standlicht, unten Abblendlicht; mat 'licht_hinten' = Rückleuchte (gleiche Leuchte in Rot)"""
    rg=np.random.default_rng(7+oben);p=P();ri=[0,10,19,28,36,43,49.4];nn=[3,5,7,9,11,13];z=lambda r:-20+17*(r/49.4)**2;A=[]
    for i in range(6):
        n=nn[i];w=np.linspace(0,np.pi,n+1);w[1:-1]+=rg.uniform(-.25,.25,n-1)*np.pi/n
        for j in range(n):
            q=[]
            for r,a in((ri[i],w[j]),(ri[i+1],w[j]),(ri[i+1],w[j+1]),(ri[i],w[j+1])):q.append([r*math.cos(a),r*math.sin(a),z(r)])
            q=V3(q);m=q.mean(0);k=V3([rg.uniform(-.34,.34),rg.uniform(-.34,.34)]);q[:,2]+=(q[:,:2]-m[:2])@k;A.append(q)
    V=np.concatenate(A);T=np.concatenate([[[4*i,4*i+1,4*i+2],[4*i,4*i+2,4*i+3]] for i in range(len(A))]);e=np.linalg.norm(np.cross(V[T][:,1]-V[T][:,0],V[T][:,2]-V[T][:,0]),axis=1);T=T[e>1e-3];n=np.cross(V[T][:,1]-V[T][:,0],V[T][:,2]-V[T][:,0]);n/=np.linalg.norm(n,axis=1,keepdims=True);g=Geo(V,T,V[T][:,:,:2]/TILE,np.repeat(n[:,None],3,1))
    if not oben:g=g.xf(rotm((0,0,1),180))
    m=1 if oben else -1;p.add(g.xf(t=(0,m*.8,0)),mat);p.add(rev([(r,z(r)-3.6) for r in(49.4,36,19,0)],16,0,180).xf(rotm((0,0,1),0 if oben else 180)),mat);   # Schale dahinter: keine dunklen Spalten zwischen den Feldern
    p.add(rev([(49.3,-3.2),(50.1,2.4)],14,0,180).flip().xf(rotm((0,0,1),0 if oben else 180)),mat);p.add(rev([(6,-19),(6,-10),(4.4,-7.4),(0,-6.6)],10).xf(t=(0,m*17,0)),mat,1.);return p.xf(**LP)
def rueckleuchte(oben):return scheinwerfer(oben,'licht_hinten')
def lampensteg(hinten):
    if hinten:return P((ext(rrect(97,2.4,.8),-19,-5,.5,k=1),'rot',None)).xf(**LP)
    m='chrom';p=P((ext(rrect(98,1.8,.7),-19,-7,.5,k=1),m,None),(ext(rrect(22,7,1.6),-14,-4.5,.9,k=1),m,None),(ext(rrect(12,3.6,1.),-6,-4.1,.3,k=1,bot=False),'schwarz',None))
    return p.xf(**LP)
def lampenglas():return P((rev([(50.4,-2),(50.2,1.8),(48.4,3.6),(38,5.8),(20,7.4),(0,8.)],32),'glas',None)).xf(**LP)
def blinkertopf():return P((lathe([(26.,-14),(25.7,-3),(25.6,1.8),(24.7,1.8),(24.7,-3)],32,.3),'schwarz',None),(rev([(24.7,-1),(20,-7),(12,-11),(0,-12)],24),'chrom',None)).xf(**TP)
def blinkerbirne():
    """helle Streuscheibe mit Noppenmuster (Werkstoff 'blinker': in Ruhe matt weiß wie auf den Fotos, leuchtet orange)"""
    e=4.1;R=24.3;a=np.arange(-6,7)*e;X,Y=np.meshgrid(a,a,indexing='ij');q=np.stack([X.ravel(),Y.ravel()],1);r=np.linalg.norm(q,axis=1);k=np.where(r>R,R/np.maximum(r,1e-6),1.);q=q*k[:,None];i,j=np.indices(X.shape);h=(-1.2+1.7*((i+j)%2)).ravel()*np.where(r>R-3,0,1)-1.5*(np.linalg.norm(q,axis=1)/R)**2-.6;V=np.c_[q,h];n=len(a);T=[]
    for x in range(n-1):
        for y in range(n-1):
            c=[x*n+y,(x+1)*n+y,(x+1)*n+y+1,x*n+y+1]
            if min(r[c])<R+1:T+=[[c[0],c[1],c[2]],[c[0],c[2],c[3]]] if (x+y)%2 else [[c[0],c[1],c[3]],[c[1],c[2],c[3]]]
    V=V[np.array(T)].reshape(-1,3);T=np.arange(len(V)).reshape(-1,3);c=np.cross(V[T][:,1]-V[T][:,0],V[T][:,2]-V[T][:,0]);l=np.linalg.norm(c,axis=1);w=l>1e-4;T=T[w];c=c[w]/l[w][:,None];return P((Geo(V,T,V[T][:,:,:2]/TILE,np.repeat(c[:,None],3,1)),'blinker',None)).xf(**TP)
def blinkerglas():return P((rev([(24.6,-1.5),(24.6,2.6),(23,4.),(12,5.),(0,5.4)],26),'glas',1.)).xf(**TP)
# ---------------------------------------------------------------- Spiegel, Stange, Klappfenster
STANGE=V3([_xg(1152.)+13.5,0,1152.])
def spiegel():
    """rechter Außenspiegel am Türrahmen"""
    ax=unit((-.10,1,.04));o=V3([717,440,1031]);M=rahmen_an(o,ax);p=P((lathe([(50.5,-1.5),(53.6,-1.5),(54.6,2),(53.4,10),(49.6,20),(43,30),(33.5,39.5),(22,48),(12.5,54),(8,57),(6,58),(0,58)],32,[0,1.2,1.2,0,0,0,0,0,0,0,1.5,0],step=30),'plastik',None),(rev([(50.7,-1.4),(0,.6)],28).flip(),'spiegel',None)).xf(**M)
    a=o+ax*52;p.add(tube([a,a+ax*14+V3([-6,0,-3]),(660,470,1026),(630,455,1025)],5.2,8,fil=12,step=24),'plastik')
    y,z=452.,1026.;q=V3([float(_xg(z))-.5,y,z]);n=unit((1,0,.2));B=rahmen_an(q,n);p.add(ext(rrect(40,54,8,24),0,9,2.,k=2,bot=False).xf(rotm((0,0,1),-10)).xf(**B),'plastik');p.add(ext(rrect(24,34,6,24),8,17,2.5,k=2,bot=False).xf(rotm((0,0,1),-10)).xf(**B),'plastik');p.add(rev([(6,-4),(8,4),(8,14),(6,17),(0,17)],14).xf(**rahmen_an(q+n*13+V3([0,8,0]),(.6,.8,.02))),'plastik');return p
def stange(s=1):
    """Halter mit Schrauben an der Tür (die Stange selbst gehört zum Klappfenster)"""
    p=P()
    for sy in(1,-1):
        y=sy*428.;n=unit((1,0,.2045));M=lambda z:rahmen_an((float(_xg(z)),y+sy*(1152-z)*.21,z),n)
        p.add(ext(fillet([(-13,-46),(13,-46),(15,-6),(13,42),(-13,42),(-15,-6)],[10,10,8,10,10,8],30,True),0,9,2.,k=2,bot=False).xf(**M(1160)),'plastik');p.add(rev([(9.5,8),(9.5,12),(7.5,15),(3,16.4),(0,16.6)],16).xf(**M(1190)),'schwarz');p.add(rev([(7.5,8),(7.5,12),(6,13.4),(0,13.6)],12).xf(**M(1125)),'schwarz')
        o=STANGE+V3([0,y,0]);p.add(rev([(12,-13),(13,-11.5),(13,11.5),(12,13),(0,13)],18).xf(**rahmen_an(o,(0,1,0))),'plastik');p.add(rev([(12,-13),(0,-13)],18).flip().xf(**rahmen_an(o,(0,1,0))),'plastik')
    return p
def _yz_feld(z0,z1,y=560):
    n=24;Y=np.linspace(-y,y,n);Z=np.linspace(z0,z1,12);w=lambda Y,Z:np.stack([x_glas(Y,Z),Y+0*Z,Z+0*Y],1);return pol(karte(np.concatenate([w(Y,np.full(n,z0)),w(np.full(12,y),Z)[1:],w(Y[::-1],np.full(n,z1))[1:],w(np.full(12,-y),Z[::-1])[1:]])))
def klappscheibe():
    """untere Scheibe außen auf dem Rahmen, hängt an der Stange (rechts)"""
    a=rund(D_FT.buffer(7),14).intersection(_yz_feld(960,1141));o=rund(a.buffer(-15),10);f=lambda x,y:G(x,y,5.);p=P();k=dict(tol=.5,hmax=130,hb=44)
    g=o.buffer(4.,join_style=1);p.add(flaeche(g,lambda x,y:G(x,y,4.6),1,**k),'glas');p.add(flaeche(g,lambda x,y:G(x,y,1.5),1,**k).flip(),'glas');r=a.buffer(-1.2,join_style=1).difference(o);p.add(flaeche(r,f,1,**k),'schwarz');p.add(flaeche(a.difference(o),lambda x,y:G(x,y,.8),1,**k).flip(),'schwarz');p.add(saum(dichter(shapely_ring(a.buffer(-1.2,join_style=1).exterior),f,34),f,1,1.2,2.6,2),'schwarz')
    p.add(tube([STANGE+[0,-424,0],STANGE+[0,424,0]],7,12),'plastik');q=V3([_xg(1141.)+3.5,0,1141.]);p.add(ext(rrect(806,11,3,30),0,6.5,1.4,k=1).xf(**rahmen_an(q,unit((1,0,.2045)))),'plastik');return p
def _klappfenster(s):p=klappscheibe();return p if s>0 else p.mir()
def oberfenster():
    """feste obere Türscheibe und Gummi um die ganze Öffnung"""
    o=D_FT.intersection(_yz_feld(1144,1400));k=dict(tol=.5,hmax=130,hb=44);p=P((flaeche(o,lambda x,y:G(x,y,-1.),1,**k),'glas',None),(flaeche(o,lambda x,y:G(x,y,-4.5),1,**k).flip(),'glas',None));q=dichter(shapely_ring(D_FT.buffer(1.).simplify(.15).exterior),lambda x,y:G(x,y,0.),36);X=G(q[:,0],q[:,1],.4);n=nrm(lambda x,y:G(x,y,0.),q[:,0],q[:,1],1);t=np.roll(X,-1,0)-np.roll(X,1,0);t/=np.linalg.norm(t,axis=1,keepdims=True);e=np.cross(t,n);w=np.linspace(-.3,np.pi+.3,5);Q=np.stack([X+5.5*(np.cos(a)*e+np.sin(a)*.72*n) for a in w],1);g=grid(Q,True,False);z=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);p.add(g if np.sum(z*n[np.minimum(g.T[:,0]//5,len(n)-1)])>0 else g.flip(),'gummi');return p
def fensterfuss(s0,s1,n=40):
    """dunkle Dichtlippe zwischen Karosserie und Glashaus: schließt den Spalt unter Scheibe und Türrahmen"""
    s=np.linspace(s0,s1,n);p=K(s,np.full(n,TW));h=nrm(K,s,np.full(n,TW-40.),-1)*[1,1,0];h/=np.linalg.norm(h,axis=1,keepdims=True);w=np.abs(h[:,1:2])**2;Q=[]
    for i,k,za,zb in((.5,-15.,-9,-10),(4,-12.,-5,-5.5),(11,0,-4,-1),(28,0,-4,2),(46,0,-9,0)):Q.append(p-h*(i+k*w)+V3([0,0,1])*(za+(zb-za)*w))
    g=grid(np.stack(Q,1),False,False);z=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);return P((g if z[:,2].sum()>0 else g.flip(),'plastik',None))
def reflektor(hinten_y=-456.):
    """roter Rückstrahler auf der Tür hinten (rechts)"""
    M=auf(fD,hinten_y,t_z(842.),1);o=ell((0,0),33,21.5,36,2.6);p=P((cover(o,[(0,-5),(0,4.4),(.8,5.6),(3.4,5.8),(4.2,4.6)],0),'rot',.5))
    for s in(1,-1):q=pol(ell((0,0),28.8,17.3,36,2.6)).intersection(box(1.1,-30,40,30));q=V3(q.exterior.coords)[:-1]*[s,1];p.add(ext(ccw(q),3.5,5.1,.6,k=1,bot=False),'rot',.5)
    return p.xf(**M)
def griffspalt():
    """dunkler Schlitz in der Griffmulde: hier greift man hinter die Türkante (hinten rechts)"""
    q=[(531,818),(546,824),(552,842),(553,860),(551,878),(543,894),(531,900)];o=pol([(SM-y,t_z(z)) for y,z in glatt(q,24)]);return flaeche(o,versetzt(fG,lambda s,t:.7+0*np.asarray(s),-1),-1,tol=.5,hmax=40,hb=16).xf(S=(1,-1,1))
def schloss():
    """Türschloss in der Griffmulde (hinten rechts)"""
    p=P((lathe([(23,-22),(23,2),(20,5),(12.5,5),(11,3.5),(11,-4)],28,.8),'plastik',None),(rev([(11,2.2),(10,3.2),(0,3.2)],20),'stahl',None),(ext(rrect(2,9,.6),3.1,3.5,0,k=1,bot=False),'schwarz',None));s=SM-598.;return p.xf(**auf(fG,s,t_z(860.),-1)).xf(S=(1,-1,1))
def tuer(s):return aussen_schwarz(fein(_tuer)(s))
def klappfenster(s):return aussen_schwarz(fein(_klappfenster)(s))
def _tuer(s):
    f=fensterfuss(SY(D_T.bounds[2]-3),SM,14);p=tuerhaut();o=f+H_(f)+tueroberteil()+oberfenster()+stange()+spiegel();return p+o+reflektor() if s>0 else D180(p)+o.mir()+reflektor().mir()
# ---------------------------------------------------------------- Wischer, Schrift, Schild, Halter
WI_O=V3([-104,938,946.])
def wischer():
    f=lambda x,z,h:V3([x,float(y_front(x,z))+h,z+h*.45]);B=[f(332,965,16),f(200,973,17),f(60,977,18),(f(-60,972,17)),f(-178,960,16)];p=P();c=spline(B,15);sec=rrect(5,14,1.5,30);p.add(sweep(c,sec,up=(0,.9,.45)),'plastik');c2=c-V3([0,9,4.5]);p.add(sweep(c2,rrect(2.2,9,.6,30),up=(0,.9,.45)),'gummi')
    m=f(60,977,24);p.add(sweep(spline([f(170,975,25),f(110,977,29),m+V3([0,2,1]),f(10,976,29),f(-50,973,25)],11),rrect(9,9,2,30),up=(0,.9,.45)),'schwarz');p.add(sweep(spline([m+V3([0,8,3]),f(20,972,36),(-60,962,958),WI_O+[0,6,3]],10),rrect(11,6,2,30),up=(0,.9,.45)),'schwarz');p.add(ext(rrect(34,17,4,24),0,14,2.,k=1).xf(**rahmen_an(m+V3([0,-1,-1]),(0,.9,.45))),'schwarz');p.add(lathe([(13,-34),(13,8),(10,12),(0,12)],16,1.5).xf(**rahmen_an(WI_O,(0,.86,.5))),'schwarz');return p
def schrift_heck():
    ps,w=text_polys('ROCKS',SCHRIFT,31.,3.5,4);k=222./w;p=P();o=shapely.unary_union([Polygon(a*[k,1],[q*[k,1] for q in h]) for a,h in ps])
    z0=1045.;f=lambda x,h:np.stack([x-151.,y_heck(x-151.,z0+h*.86)-1.1,z0+h*.86],-1);return P((flaeche(o,f,1,tol=.6,hmax=60,hb=30),'dekorw',None))
def wort_vorn():
    """schlichtes Wort OPEL statt des Firmenzeichens"""
    ps,w=text_polys('OPEL',SCHRIFT,46.,12.,4);o=shapely.unary_union([Polygon(a,h) for a,h in ps]);return P((flaeche(shapely.transform(o,lambda q:q*[-1,1]+[w/2,849.]),versetzt(fV,lambda s,t:.5+0*np.asarray(s),-1),-1,tol=.5,hmax=60,hb=30),'dekorw',None))
def schild_vorn():
    """weiße Tafel mit dem Wort ROCKS im vorderen Feld (kein Kennzeichen)"""
    M=rahmen_an((0,float(K(0,360)[1])-23.,361.),(0,1,.0));p=P((ext(rrect(268,196,9,18),0,3,.8,k=1),'dekorw',None),(ext(rrect(262,190,7,18),2.9,3.3,0,[rrect(258,186,6,18)],k=1,bot=False),'plastik',None));g=text_geo('ROCKS',SCHRIFT.replace('-Bold','-Regular'),62.,.7,1.5,0,True,seg=4);p.add(g.xf(t=(0,0,2.9)),'schwarz');return p.xf(rotm((0,0,1),0)).xf(**M)
def schildlampe():
    """Kennzeichenleuchte hinten über dem Feld (vorn gezeichnet, wird gespiegelt)"""
    M=rahmen_an((0,float(K(0,455)[1])-20,457.),(0,1,0));return P((ext(rrect(70,16,4,24),0,16,2.,k=1,bot=False),'plastik',None),(ext(rrect(46,8,2,24).copy(),0,1.2,.3,k=1,bot=False).xf(rotm((1,0,0),90)).xf(t=(0,-8,8)),'dekorw',None)).xf(**M)
def halter_unten():
    """Querblech mit Schrauben unter dem Einsatz"""
    p=P((ext(fillet([(-105,-16),(105,-16),(120,14),(-120,14)],5,30,True),0,5,1.,k=1).xf(**rahmen_an((10,1141,196),(0,1,0))),'plastik',None),(ext(rrect(52,30,5,30),0,5,1.,k=1).xf(**rahmen_an((235,1141,194),(0,1,0))),'plastik',None))
    for x in(235,79,21,-64):p.add(bolt(8,13,6,True,dreh=x*7%60).xf(**rahmen_an((x,1146,196),(0,1,0))).re(schraube='bruenier',stahl='bruenier'),None)
    return p
def reifenfrei(p):
    """Radlauf und Blech weich vom Reifen wegdrücken (Radius 278, dazu etwas Federweg): vorn unten lag die Kante sonst 20 mm im Reifen"""
    r=[]
    for g,m,b in p.it:
        V=g.V.copy();a=np.abs(V);y,z=a[:,1]-864,V[:,2]-280;d=np.hypot(y,z);k=(a[:,0]>480)&(d>235)&(d<340)
        if k.any():f=(287+8*np.log1p(np.exp((d[k]-287)/8)))/d[k];V[k,1]=np.sign(V[k,1])*(864+y[k]*f);V[k,2]=280+z[k]*f;g=Geo(V,g.T,g.UV,g.N)
        r.append((g,m,b))
    return P(*r)
def radkragen():
    """schließt den Spalt zwischen Radlaufkante und Halbrohr (Radius 330 um y 864, z 290) rechts vorn"""
    q=resample(np.asarray(E_IN,float),44);X=np.asarray(fA(q[:,0],q[:,1]));X=reifenfrei(P((Geo(X,np.array([[0,1,2]])),'x',None))).it[0][0].V;y,z=X[:,1]-864,X[:,2]-290;d=np.hypot(y,z);w=np.arctan2(z,y)
    def drin(x,r):
        yy=np.abs(864+r*np.cos(w))+5;zz=np.clip(290+r*np.sin(w),150,840);a,b,n=_a(zz),_yf(zz),_nz(zz);u=np.maximum(yy-YC,0)/(b-YC);return ((np.abs(x)+5)/a)**n+u**n<1
    def reihe(dx,ziel):
        x=X[:,0]-dx;r=ziel.copy()
        for _ in range(60):r=np.where(drin(x,r)|(r<=d+1),r,r-1.5)
        return np.stack([x,864+r*np.cos(w),290+r*np.sin(w)],1)
    Q=np.stack([reihe(17,d+1.5),reihe(34,d+1.5+(331.5-d)*.55),reihe(62,0*d+331.5),reihe(110,0*d+331.5)],1);g=grid(Q);t=g.V[g.T];n=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);c=t.mean(1);v=V3([0,864,290])-c;v[:,0]=0
    return P((g if np.sum(n*v)>0 else g.flip(),'kasten',None))
def leistenschrauben():
    p=P()
    for a,b in((SM-499.,193.),(585.,307.)):M=auf(fA,a,b,-1);p.add(rev([(8.2,.25),(5.5,-.0),(5.5,-1.5)],14).xf(**M),'schwarz');p.add(rev([(5.2,-.6),(4.6,1.3),(0,2.)],12).xf(**M),'schwarz')
    return p
# ================================================================ Knoten
def _karosse():
    b=bug();b+=H_(b);g=eckteil(True);o=eckteil(False);b+=o+H_(g)+g.mir()+H_(o).mir();return reifenfrei(b)
def _anbau():
    v=blende();e=einsatz();r=reifenfrei(radlauf()+leistenschrauben())+radkragen();r+=r.mir();s=schweller();f=fensterfuss(0,SY(D_T.bounds[2]+1),44);f+=f.mir();l=lampentopf()+blinkertopf();l+=l.mir();lh=P(*[(g,'rot' if q=='chrom' else q,b) for g,q,b in lampentopf().it])+blinkertopf();lh+=lh.mir();p=v+H_(v)+e+H_(e)+r+H_(r)+s+s.mir()+l+H_(lh)+lampensteg(0).both()+H_(lampensteg(1).both())+wort_vorn()+halter_unten()+H_(halter_unten())+H_(schildlampe())+f+H_(f);k=schloss();k.add(griffspalt(),'schwarz');return p+k+D180(k)
def _dach():return dach()+heckboden()+fugengrund()                       # (die alte innenschale ist weg: innen liegt der Himmel aus auto_rocks_innen davor, und sie schnitt durch die Heckscheibe)
def _scheiben():
    a,b,c=eckscheiben();h,k=scheibe_heck();r=flaeche(D_HS.buffer(-4).difference(rund(D_HS.buffer(-31),24)),lambda x,y:G(x,y,-7.),1,tol=1.2,hmax=160,hb=40).flip()          # schwarzer Rand der Heckscheibe auch von innen
    return scheibe_vorn()+a+h+schrift_heck()+P((r,'plastik',None))
def _scheiben_hinten():a,b,c=eckscheiben();h,k=scheibe_heck();return b+c+k
def _toenung():
    """dunkle Folie hinter der Tür: zwei dunkle Schichten übereinander, etwa 80 % dunkel"""
    p=_scheiben_hinten();q=P(*[(g,'glas_dunkel',b) for g,m,b in p.it if m=='glas']);i=P(*[(Geo(g.V-g_n(g)*1.2,g.T,g.UV,g.N),m,b) for g,m,b in q.it]);return q+i
def streifen():
    """zwei Streifen 90 mm, 60 mm Abstand, über Haube, Dach und Heck (Folie 0,8 dick)"""
    p=P()
    for s in(1,-1):
        L=lambda z0,z1:box(min(s*30,s*120),z0,max(s*30,s*120),z1);p.add(flaeche(L(482,652),versetzt(fB,lambda a,b:.8+0*a,-1),-1,tol=.3,hmax=60,hb=30),'dekor2');p.add(flaeche(L(657,787),versetzt(fB,lambda a,b:.8+0*a,-1),-1,tol=.3,hmax=60,hb=30),'dekor2');p.add(flaeche(L(931,TW-20),versetzt(fB,lambda a,b:.8+0*a,-1),-1,tol=.3,hmax=60,hb=30),'dekor2')
    q=p+H_(p);x=np.linspace(-620,1000,60);f=[]
    for s in(1,-1):
        a=V3([[s*30,y] for y in x]+[[s*120,y] for y in x[::-1]]);f.append(pol(karte(np.stack([a[:,0],a[:,1],z_dach(a[:,0],a[:,1])],1))))
    g=lambda a,b:G(a,b,.8);D=unary(D_VORN.buffer(-6).difference(D_FS.buffer(5)).difference(D_DG.buffer(6)),D_HECK.buffer(-8).difference(D_HS.buffer(4)))
    for a in f:q.add(flaeche(a.intersection(D),g,1,tol=.4,hmax=80,hb=30),'dekor2')
    return q
def balken():
    """LED-Balken 900 mm auf der vorderen Dachkante"""
    o=V3([0,612,1478.]);M=rahmen_an(o,(0,.996,-.087));p=P((ext(rrect(900,58,9,24),-46,0,2.5,k=2),'schwarz',None),(ext(rrect(900,62,10,24),-4,4,1.5,[rrect(872,38,6,24)],k=1),'schwarz',None))
    for i in range(18):
        x=-416+i*49.;p.add(rev([(20,1.5),(12,-7),(6,-9.5),(0,-10)],14).xf(t=(x,0,0)),'licht_zusatz');p.add(rev([(4.5,-9.5),(4.5,-7),(0,-6)],8).xf(t=(x,0,0)),'licht_zusatz',1.)
    for i in range(-15,16):p.add(ext(rrect(3,44,.6),-62,-45,.4,k=1).xf(t=(i*28.,0,0)),'schwarz')
    p.add(flaeche(box(-436,-19,436,19),lambda a,b:np.stack([a,b,2.6+0*a],-1),1,tol=1,hmax=400,hb=300),'glas');p=p.xf(**M)
    for x in(-380,380):
        z=float(z_dach(np.array([float(x)]),np.array([590.]))[0]);p.add(ext(rrect(46,70,6,24),0,4,1.,k=1).xf(t=(x,575,z-1.)),'schwarz');p.add(ext(rrect(36,6,1.5),0,max(1478-z,20),.8,k=1,bot=False).xf(t=(x,586,z)),'schwarz');p.add(bolt(8,13,6).xf(t=(x,560,z+3)),None)
    return p
def buegel():
    """Überrollbügel: Rohr 48 mm außen um das Glashaus"""
    p=P();R_=24.;a=lambda y,z,d:float(x_glas(np.array([float(y)]),np.array([float(z)]))[0])+d;A_=[]
    for y0,y1,yo in((640,560,455),(-700,-640,-520)):
        L=[(a(y0,1000,58)+18,y0,905),(a(y0,1000,58),y0,1010),(a(y1,1200,52),y1,1200),(a(y1,1360,50),yo,1385)];zt=float(z_dach(np.array([0.]),np.array([float(yo)]))[0])+46;L+=[(430,yo,zt+4),(0,yo,zt+16)];r_=L+[(-x,y,z) for x,y,z in L[-2::-1]];p.add(tube(r_,R_,14,fil=70,step=30),'schwarz');A_.append((yo,zt))
        for s in(1,-1):p.add(rev([(44,-6),(44,4),(26,7)],20).xf(**rahmen_an((s*(a(y0,1000,58)+18),y0,905),(0,0,1),(0,1,0))),'schwarz')
    for x in(445,-445):p.add(tube([(x,A_[0][0],A_[0][1]+4),(x,A_[1][0],A_[1][1]+4)],R_,14),'schwarz')
    return p
def fein(f):
    """eigene Netzdichte nur für die Außenteile (der Innenteil benutzt dieselben Werkzeuge mit den Grundwerten)"""
    def g(*a,**k):
        global GROB,KANTE,FASE
        m=GROB,KANTE,FASE;GROB,KANTE,FASE=2.1,1.35,2
        try:return f(*a,**k)
        finally:GROB,KANTE,FASE=m
    return g
def fern():
    """ferne Stufe der Außenhaut: nur Flächen, ohne Falze und Kleinteile"""
    global GROB,KANTE,FERN
    m=GROB,KANTE;GROB,KANTE,FERN=9.,4.,True
    try:
        b=_karosse();T=tuerhaut();b+=T+D180(T);v=blende();v=P(*[x for x in v.it if x[1]=='feder']);b+=v+H_(v);e=einsatz();e=P(*e.it[:1]);b+=e+H_(e);r=reifenfrei(radlauf());r+=r.mir();b+=r+H_(r);s=schweller();b+=s+s.mir();b+=dach();T=tueroberteil();b+=T+T.mir()
        for q in(D_FS,D_HS,D_DG,D_EV,D_EH,spm(D_EV),spm(D_EH),D_FT,spm(D_FT)):b.add(flaeche(q.buffer(2),lambda x,y:G(x,y,-2.),1,tol=4.,hmax=300,hb=60),'glas_dunkel')
        L=P((rev([(50,2),(0,8)],-10),'licht_vorn',None)).xf(**LP);R=P((rev([(50,2),(0,8)],-10),'licht_hinten',None)).xf(**LP);b+=L.both()+H_(R.both())
        for s in(1,-1):b.add(rev([(54,-2),(54,10),(8,56),(0,57)],-10).xf(**rahmen_an((s*717,440,1031),(-.1*s,1,.04))),'plastik')
    finally:GROB,KANTE=m;FERN=False
    return aussen_schwarz(P(*[(sparsam(g,2.6 if q=='plastik' else 1.3),q,w) for g,q,w in b.it]))
def sparsam(g,fehler):
    """Kantenreduktion (meshoptimizer, wie autos_netz.py) mit höchstens fehler mm Abweichung, nur für die ferne Stufe"""
    sys.path[:0]=[p for p in(os.environ.get('ZT_MESHOPT',''),'/tmp/claude-0/s/774785565310/scratchpad/leben_whl/mo') if p and p not in sys.path]
    try:import meshoptimizer as mo
    except ImportError:return g
    if len(g.T)<150:return g
    _,i,k=np.unique(np.round(g.V,2),axis=0,return_index=True,return_inverse=True);k=k.reshape(-1);V=np.ascontiguousarray(g.V[i].astype(np.float32));T=k[g.T];ok=(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2]);T=T[ok]
    a=np.ascontiguousarray(T.reshape(-1).astype(np.uint32));d=np.zeros_like(a);n=mo.simplify(d,a,V,target_index_count=0,target_error=float(fehler/np.ptp(V,0).max()));D=d[:n].reshape(-1,3).astype(np.int64);N=None
    if g.N is not None:
        q=np.zeros((len(V),3));np.add.at(q,T.reshape(-1),g.N[ok].reshape(-1,3));q/=np.linalg.norm(q,axis=1,keepdims=True)+1e-9;f=np.cross(V[D[:,1]]-V[D[:,0]],V[D[:,2]]-V[D[:,0]]);f/=np.linalg.norm(f,axis=1,keepdims=True)+1e-9;N=q[D];N=np.where((np.sum(N*f[:,None],2)<.72)[...,None],f[:,None],N)
    return Geo(V.astype(float),D,None,N)
def aussen_schwarz(p):
    """Außen liegende schwarze Kunststoffteile bekommen ein eigenes Schwarz ('kabel' in rocks_palette.json): 'plastik' ist beim Rocks das hellere Grau des Armaturenbretts"""
    return P(*[(g,'kabel' if m=='plastik' else m,b) for g,m,b in p.it])
def knoten(B):
    nd=lambda n,e,f,*a,**k:B.node(n,e,lambda:aussen_schwarz(fein(f)()),*a,**k);nd('karosse','rahmen',_karosse);nd('anbau','rahmen',_anbau);nd('dach','rahmen',_dach);nd('scheiben','rahmen',_scheiben);nd('dachscheibe','rahmen',dachglas)
    nd('scheiben__stock','rahmen',_scheiben_hinten);nd('scheiben__toenung','rahmen',_toenung);nd('wischer','rahmen',wischer,WI_O,dirR((0,.86,.5),(0,-.5,.86)));nd('schild_vorn','rahmen',schild_vorn)
    nd('lampenglas','rahmen',lambda:lampenglas().both()+blinkerglas().both()+H_(blinkerglas().both())+H_(P(*[(g,'glas_rot',b) for g,m,b in lampenglas().both().it])))
    nd('dekor__streifen','rahmen',streifen);nd('licht__balken','rahmen',balken,(0,612,1478));nd('extra__buegel','rahmen',buegel)
    for q,s in(('l',-1),('r',1)):
        m=(lambda p:p) if s>0 else (lambda p:p.mir());o=LAMPE*[s,1,1];h=LAMPE*[s,-1,1]
        nd('licht_stand_v'+q,'rahmen',lambda m=m:m(scheinwerfer(1)),o);nd('licht_abblend_'+q,'rahmen',lambda m=m:m(scheinwerfer(0)),o)
        nd('licht_rueck_'+q,'rahmen',lambda m=m:H_(m(rueckleuchte(1))),h);nd('licht_brems_'+q,'rahmen',lambda m=m:H_(m(rueckleuchte(0))),h)
        nd('blinker_v'+q,'rahmen',lambda m=m:m(blinkerbirne()),TAG*[s,1,1]);nd('blinker_h'+q,'rahmen',lambda m=m:H_(m(blinkerbirne())),TAG*[s,-1,1])
MATS_ROCKS={'blinker':((.60,.60,.61,1),0,.32),'licht_hinten':((.42,.008,.01,1),.35,.16),'glas_dunkel':((.02,.022,.026,.5),0,.03),'glas_rot':((.20,.004,.006,.45),0,.03),'licht_zusatz':((.85,.87,.9,1),.6,.12)}
