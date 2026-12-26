"""Gemeinsame Bausteine fuer die Wahrzeichen: Netzbauer (Meter, X=Ost, Y=Nord, Z=hoch), Fenster, Schrift, GLB-Ausgabe.
Farben kommen als Vertexfarbe (linear), Materialien nur als Name - die echten Materialien legt landmarks.gd an."""
import os,json,struct,math
import numpy as np
import mapbox_earcut as earcut
from shapely.geometry import Polygon,MultiPolygon,LineString,Point
from shapely.ops import unary_union
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT=os.environ.get('ZT_WZ_OUT',R+'/game/assets/models/wahrzeichen')      # anderer Ordner zum Ausprobieren
RAW=os.environ.get('ZT_RAW','/tmp/claude-0/s/774785565310/scratchpad')
_H=np.fromfile(R+'/game/data/height.r32','<f4').reshape(2049,1537)
def hoehe(x,z):
    fx=np.clip((np.asarray(x,float)+1536)/2,0,1535.99);fz=np.clip((np.asarray(z,float)+2048)/2,0,2047.99)
    i=fx.astype(int);j=fz.astype(int);a=fx-i;b=fz-j
    return (_H[j,i]*(1-a)+_H[j,i+1]*a)*(1-b)+(_H[j+1,i]*(1-a)+_H[j+1,i+1]*a)*b
def beule(x,z,L):
    """Platten dort anheben, wo das fertige Strassengelaende hoeher liegt als das DGM: L=[(x,z,r,dh)]"""
    return max([0.]+[d*float(np.exp(-((x-a)**2+(z-c)**2)/(r*r))) for a,c,r,d in L])
META={q['i']:q for q in json.load(open(R+'/game/data/buildings_meta.json'))}
MAP=json.load(open(R+'/game/data/map.json'))
def srgb(h):
    if isinstance(h,str):
        h=h.lstrip('#');c=np.array([int(h[i:i+2],16)/255 for i in(0,2,4)])
    else:c=np.array(h[:3],float)
    return tuple(np.where(c<=.04045,c/12.92,((c+.055)/1.055)**2.4))
WHITE=(1.,1.,1.)
def col(c,a=1.):
    if c is None:return (1,1,1,a)
    if isinstance(c,str):c=srgb(c)
    return (*c[:3],c[3] if len(c)>3 else a)
def V(*a):return np.array(a,float)
def unit(v):v=np.asarray(v,float);return v/max(np.linalg.norm(v),1e-12)
def T(x=0,y=0,z=0,rz=0,rx=0,ry=0,s=1):
    """4x4: erst skalieren, dann rx, ry, rz (Grad), dann verschieben"""
    M=np.eye(4);a,b,c=map(math.radians,(rx,ry,rz))
    X=np.array([[1,0,0],[0,math.cos(a),-math.sin(a)],[0,math.sin(a),math.cos(a)]])
    Y=np.array([[math.cos(b),0,math.sin(b)],[0,1,0],[-math.sin(b),0,math.cos(b)]])
    Z=np.array([[math.cos(c),-math.sin(c),0],[math.sin(c),math.cos(c),0],[0,0,1]])
    M[:3,:3]=Z@Y@X@np.diag([s,s,s] if np.isscalar(s) else s);M[:3,3]=(x,y,z);return M
def frame(o,ex,ey=None,ez=(0,0,1)):
    """Matrix aus Ursprung und Achsen (ex, ey, ez)"""
    ex=unit(ex);ez=unit(ez)
    if ey is None:ey=np.cross(ez,ex)
    M=np.eye(4);M[:3,0]=ex;M[:3,1]=unit(ey);M[:3,2]=ez;M[:3,3]=o;return M

def geoms_(P):P=P if hasattr(P,'geom_type') else Polygon(P);return [q for q in (P.geoms if hasattr(P,'geoms') else [P]) if q.geom_type=='Polygon']
class Bau:
    """Sammelt Dreiecke je (teil, material)."""
    def __init__(s,origin):
        s.o=tuple(origin);s.d={};s.stack=[np.eye(4)];s.teil='haupt';s.lichter=[];s.spots={};s.extra={}
    # -- Lage
    @property
    def M(s):return s.stack[-1]
    class _P:
        def __init__(p,b,M,teil):p.b=b;p.M=M;p.t=teil
        def __enter__(p):
            p.b.stack.append(p.b.M@p.M if p.M is not None else p.b.M);p.old=p.b.teil
            if p.t:p.b.teil=p.t
            return p.b
        def __exit__(p,*a):p.b.stack.pop();p.b.teil=p.old
    def at(s,M=None,teil=None):return Bau._P(s,M,teil)
    def W(s,x,z,y=0.):
        """Weltkoordinate (Godot x,z) -> lokale Blenderkoordinate"""
        return V(x-s.o[0],-(z-s.o[2]),y)
    def boden(s,p):
        """Gelaendehoehe (relativ zum Ursprung) an lokaler XY-Stelle im aktuellen Rahmen"""
        q=s.M@V(p[0],p[1],0,1);return float(hoehe(q[0]+s.o[0],-q[1]+s.o[2]))-s.o[1]
    # -- roh
    def tris(s,P,N,UV,C,F,mat,teil=None):
        P=np.asarray(P,float);N=np.asarray(N,float);F=np.asarray(F,int).reshape(-1,3);M=s.M
        P=P@M[:3,:3].T+M[:3,3];det=np.linalg.det(M[:3,:3])
        Ni=np.linalg.inv(M[:3,:3]);N=N@Ni;N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9)
        if det<0:F=F[:,::-1]
        C=np.asarray(C,float)
        if C.ndim==1:C=np.tile(C,(len(P),1))
        s.d.setdefault((teil or s.teil,mat),[]).append((P,N,np.asarray(UV,float),C,F))
    def poly(s,pts,mat,c=None,holes=(),uv=None,uvs=1.,flip=False):
        """Ebenes Vieleck (3D, gegen den Uhrzeigersinn von vorn). uv: None=Meter nach Lage, sonst Liste"""
        P=np.asarray(pts,float);n=np.zeros(3)
        for i in range(len(P)):n+=np.cross(P[i]-P[0],P[(i+1)%len(P)]-P[0])
        L=np.linalg.norm(n)
        if L<1e-10:return
        n/=L
        if flip:n=-n
        rings=[P]+[np.asarray(h,float) for h in holes];A=np.concatenate(rings)
        if len(A)==4 and not len(holes):
            F=np.array([[0,1,2],[0,2,3]])
            # konkav? dann andere Diagonale
            m0=np.cross(P[1]-P[0],P[2]-P[0])@n;m1=np.cross(P[2]-P[0],P[3]-P[0])@n
            if m0*m1<0:F=np.array([[1,2,3],[1,3,0]])
        elif len(A)==3:F=np.array([[0,1,2]])
        else:
            t=unit(np.cross(n,(0,0,1)) if abs(n[2])<.9 else (1,0,0));b=np.cross(n,t)
            e=np.cumsum([len(r) for r in rings]).astype(np.uint32)
            F=earcut.triangulate_float64(np.c_[A@t,A@b],e).reshape(-1,3).astype(int)
        q=A[F];nn=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])@n;F=np.where((nn<0)[:,None],F[:,::-1],F)
        if uv is None:U=s._uv(A,n)*uvs
        else:U=np.asarray(uv,float)
        s.tris(A,np.tile(n,(len(A),1)),U,col(c),F,mat)
    def _uv(s,A,n):
        if abs(n[2])>.97:return np.c_[A[:,0],A[:,1]]
        t=unit((-n[1],n[0],0));b=np.cross(n,t);return np.c_[A@t,A@b]
    def quad(s,a,b,c_,d,mat,c=None,uv=None,uvs=1.):s.poly([a,b,c_,d],mat,c,uv=uv,uvs=uvs)
    # -- Koerper
    def box(s,x0,x1,y0,y1,z0,z1,mat,c=None,bev=0.,ohne='',matt=None,uvs=1.):
        """Quader; bev = Fase; ohne = Seiten weglassen aus 'xXyYzZ' (klein=min, gross=max)"""
        x0,x1=min(x0,x1),max(x0,x1);y0,y1=min(y0,y1),max(y0,y1);z0,z1=min(z0,z1),max(z0,z1)
        if bev<=0 or ohne:
            Q={'x':[(x0,y1,z0),(x0,y0,z0),(x0,y0,z1),(x0,y1,z1)],'X':[(x1,y0,z0),(x1,y1,z0),(x1,y1,z1),(x1,y0,z1)],
               'y':[(x0,y0,z0),(x1,y0,z0),(x1,y0,z1),(x0,y0,z1)],'Y':[(x1,y1,z0),(x0,y1,z0),(x0,y1,z1),(x1,y1,z1)],
               'z':[(x0,y1,z0),(x1,y1,z0),(x1,y0,z0),(x0,y0,z0)],'Z':[(x0,y0,z1),(x1,y0,z1),(x1,y1,z1),(x0,y1,z1)]}
            for k,q in Q.items():
                if k not in ohne:s.poly(q,(matt or mat) if k=='Z' else mat,c,uvs=uvs)
            return
        b=min(bev,(x1-x0)*.49,(y1-y0)*.49,(z1-z0)*.49)
        lo=V(x0,y0,z0);hi=V(x1,y1,z1);ctr=(lo+hi)/2;h=(hi-lo)/2
        def p(sx,sy,sz,ax):
            q=np.array([sx,sy,sz])*(h-b);q[ax]=(sx,sy,sz)[ax]*h[ax];return ctr+q
        for ax in range(3):
            u,v=(ax+1)%3,(ax+2)%3
            for sg in(-1,1):
                r=[]
                for a_,b_ in((-1,-1),(1,-1),(1,1),(-1,1)):
                    k=[0,0,0];k[ax]=sg;k[u]=a_;k[v]=b_;r.append(p(*k,ax))
                if sg<0:r=r[::-1]
                s.poly(r,(matt or mat) if ax==2 and sg>0 else mat,c,uvs=uvs)
            for a_ in(-1,1):
                for b_ in(-1,1):
                    k0=[0,0,0];k1=[0,0,0];k0[ax]=-1;k1[ax]=1;k0[u]=k1[u]=a_;k0[v]=k1[v]=b_
                    r=[p(*k0,u),p(*k0,v),p(*k1,v),p(*k1,u)]
                    if a_*b_<0:r=r[::-1]
                    s.poly(r,mat,c,uvs=uvs)
        for sx in(-1,1):
            for sy in(-1,1):
                for sz in(-1,1):
                    r=[p(sx,sy,sz,0),p(sx,sy,sz,1),p(sx,sy,sz,2)]
                    if sx*sy*sz<0:r=r[::-1]
                    s.poly(r,mat,c,uvs=uvs)
    def cbox(s,cx,cy,z0,lx,ly,lz,mat,c=None,bev=0.,**k):s.box(cx-lx/2,cx+lx/2,cy-ly/2,cy+ly/2,z0,z0+lz,mat,c,bev,**k)
    def prisma(s,ring,z0,z1,mat,c=None,oben=None,unten=None,holes=(),co=None,seiten=True):
        """Senkrechtes Prisma ueber 2D-Ring (beliebige Richtung). oben/unten = Material oder None"""
        P=Polygon(ring,holes);P=P if P.is_valid else P.buffer(0)
        for g in (P.geoms if P.geom_type=='MultiPolygon' else [P]):
            if g.is_empty:continue
            e=np.array(g.exterior.coords)[:-1]
            if not g.exterior.is_ccw:e=e[::-1]
            hs=[]
            for h in g.interiors:
                q=np.array(h.coords)[:-1];hs.append(q[::-1] if h.is_ccw else q)
            z=lambda q,zz:np.c_[q,np.full(len(q),zz)]
            if oben:s.poly(z(e,z1),oben,co or c,[z(h,z1) for h in hs])
            if unten:s.poly(z(e,z0)[::-1],unten,c,[z(h,z0)[::-1] for h in hs])
            if seiten:
                for r in [e]+hs:
                    for i in range(len(r)):
                        a,b=r[i],r[(i+1)%len(r)]
                        if np.hypot(*(a-b))<1e-4:continue
                        s.poly([(*a,z0),(*b,z0),(*b,z1),(*a,z1)],mat,c)
    def platte(s,ring,dicke,mat,c=None,holes=(),fase=0.,rueck=True,matr=None):
        """Flache Form in der XZ-Ebene (u nach +X, v nach +Z), Vorderseite zeigt nach -Y, Dicke nach +Y."""
        P=ring if hasattr(ring,'geom_type') else Polygon(ring,holes);P=P.buffer(0)
        for g in (P.geoms if P.geom_type=='MultiPolygon' else [P]):
            if g.is_empty:continue
            def rings(gg):
                e=np.array(gg.exterior.coords)[:-1];e=e if gg.exterior.is_ccw else e[::-1];hs=[]
                for h in gg.interiors:
                    q=np.array(h.coords)[:-1];hs.append(q[::-1] if h.is_ccw else q)
                return e,hs
            e,hs=rings(g);y3=lambda q,y:np.c_[q[:,0],np.full(len(q),y),q[:,1]]
            s.poly(y3(e,0),mat,c,[y3(h,0) for h in hs])
            if rueck:s.poly(y3(e,dicke)[::-1],matr or mat,c,[y3(h,dicke)[::-1] for h in hs])
            for r in [e]+hs:s._band(r,0,dicke,mat if matr is None else matr,c)
    def _band(s,r,y0,y1,mat,c):
        """Seitenflaeche mit weichen Normalen bei flachen Knicken"""
        n=len(r);d=np.roll(r,-1,0)-r;L=np.maximum(np.linalg.norm(d,axis=1),1e-9);nn=np.c_[d[:,1],-d[:,0]]/L[:,None]
        P=[];N=[];U=[];F=[];u=0
        for i in range(n):
            j=(i+1)%n;na=nn[i].copy();nb=nn[i].copy()
            if nn[i]@nn[i-1]>.75:na=unit(nn[i]+nn[i-1])
            if nn[i]@nn[j]>.75:nb=unit(nn[i]+nn[j])
            k=len(P);a,b=r[i],r[j]
            P+=[(a[0],y0,a[1]),(b[0],y0,b[1]),(b[0],y1,b[1]),(a[0],y1,a[1])];N+=[(na[0],0,na[1]),(nb[0],0,nb[1]),(nb[0],0,nb[1]),(na[0],0,na[1])]
            U+=[(u,y0),(u+L[i],y0),(u+L[i],y1),(u,y1)];u+=L[i];F+=[(k,k+2,k+1),(k,k+3,k+2)]
        P=np.array(P);F=np.array(F);q=P[F[0]]
        if np.cross(q[1]-q[0],q[2]-q[0])@np.array(N[0])<0:F=F[:,::-1]
        s.tris(P,N,U,col(c),F,mat)
    def rohr(s,p0,p1,r,mat,c=None,n=12,r1=None,deckel=True):
        """Zylinder/Kegel zwischen zwei Punkten"""
        p0=np.asarray(p0,float);p1=np.asarray(p1,float);r1=r if r1 is None else r1;d=p1-p0;L=np.linalg.norm(d)
        if L<1e-6:return
        d/=L;a=unit(np.cross(d,(0,0,1)) if abs(d[2])<.95 else np.cross(d,(1,0,0)));b=np.cross(d,a)
        t=np.linspace(0,2*np.pi,n+1);e=np.outer(np.cos(t),a)+np.outer(np.sin(t),b);k=(r-r1)/L
        N=e+d*k;P=np.r_[p0+e*r,p1+e*r1];U=np.r_[np.c_[t*max(r,r1),np.zeros(n+1)],np.c_[t*max(r,r1),np.full(n+1,L)]]
        i=np.arange(n);F=np.r_[np.c_[i,i+1,i+n+2],np.c_[i,i+n+2,i+n+1]]
        s.tris(P,np.r_[N,N],U,col(c),F,mat)
        if deckel:
            if r>1e-4:s.poly((p0+e[:-1]*r)[::-1],mat,c)
            if r1>1e-4:s.poly(p1+e[:-1]*r1,mat,c)
    def dreh(s,profil,mat,c=None,n=24,mitte=(0,0,0),hart=35,winkel=0.,eckig=False):
        """Drehkoerper: profil = [(r,z)...] von unten nach oben (aussen). eckig = flache Seiten (Achteck usw.)"""
        pr=np.asarray(profil,float);t=np.linspace(0,2*np.pi,n+1)+math.radians(winkel);m=np.asarray(mitte,float)
        d=np.diff(pr,axis=0);L=np.maximum(np.linalg.norm(d,axis=1),1e-9);sn=np.c_[d[:,1],-d[:,0]]/L[:,None]
        vl=np.r_[0,np.cumsum(L)]
        for i in range(len(d)):
            if L[i]<1e-6:continue
            na=nb=sn[i]
            if i>0 and sn[i]@sn[i-1]>math.cos(math.radians(hart)):na=unit(sn[i]+sn[i-1])
            if i<len(d)-1 and sn[i]@sn[i+1]>math.cos(math.radians(hart)):nb=unit(sn[i]+sn[i+1])
            (r0,z0),(r1,z1)=pr[i],pr[i+1];rm=max(r0,r1)
            if eckig:
                for k in range(n):
                    a,b=t[k],t[k+1];tm=(a+b)/2;co=math.cos((b-a)/2)
                    q=lambda r,w,z:m+V(r*math.cos(w),r*math.sin(w),z);w=2*rm*math.sin((b-a)/2)
                    P=[q(r0,a,z0),q(r0,b,z0),q(r1,b,z1),q(r1,a,z1)]
                    N=[(nv[0]*math.cos(tm),nv[0]*math.sin(tm),nv[1]) for nv in(na,na,nb,nb)]
                    U=[(-r0/rm*w/2+k*w,vl[i]),(r0/rm*w/2+k*w,vl[i]),(r1/rm*w/2+k*w,vl[i+1]),(-r1/rm*w/2+k*w,vl[i+1])]
                    s.tris(P,N,U,col(c),[(0,1,2),(0,2,3)],mat)
                continue
            cs=np.c_[np.cos(t),np.sin(t)]
            P=np.r_[np.c_[cs*r0,np.full(n+1,z0)],np.c_[cs*r1,np.full(n+1,z1)]]+m
            N=np.r_[np.c_[cs*na[0],np.full(n+1,na[1])],np.c_[cs*nb[0],np.full(n+1,nb[1])]]
            U=np.r_[np.c_[(t-t[0])*rm,np.full(n+1,vl[i])],np.c_[(t-t[0])*rm,np.full(n+1,vl[i+1])]]
            k=np.arange(n);F=np.r_[np.c_[k,k+1,k+n+2],np.c_[k,k+n+2,k+n+1]];s.tris(P,N,U,col(c),F,mat)
    def zug(s,pfad,r,mat,c=None,n=8,zu=False,deckel=True):
        """Rundes Rohr entlang eines Pfads (weiche Biegung)"""
        P=np.asarray(pfad,float);m=len(P);tg=np.gradient(P,axis=0) if not zu else np.roll(P,-1,0)-np.roll(P,1,0)
        tg/=np.maximum(np.linalg.norm(tg,axis=1,keepdims=True),1e-9)
        a=np.cross(tg[0],(0,0,1));a=np.cross(tg[0],(1,0,0)) if np.linalg.norm(a)<.1 else a;a=unit(a);t=np.linspace(0,2*np.pi,n+1);A=[];NN=[];U=[];l=0
        for i in range(m):
            a=unit(a-tg[i]*(a@tg[i]));b=np.cross(tg[i],a);e=np.outer(np.cos(t),a)+np.outer(np.sin(t),b)
            if i:l+=np.linalg.norm(P[i]-P[i-1])
            A.append(P[i]+e*r);NN.append(e);U.append(np.c_[t*r,np.full(n+1,l)])
        F=[];w=n+1;g=m if zu else m-1
        for i in range(g):
            j=(i+1)%m;k=np.arange(n);F.append(np.c_[i*w+k,i*w+k+1,j*w+k+1]);F.append(np.c_[i*w+k,j*w+k+1,j*w+k])
        s.tris(np.concatenate(A),np.concatenate(NN),np.concatenate(U),col(c),np.concatenate(F),mat)
        if deckel and not zu:s.poly(A[0][:-1][::-1],mat,c);s.poly(A[-1][:-1],mat,c)
    def profil(s,prof,pfad,mat,c=None,zu=False,deckel=True):
        """Profil (Liste (aussen,hoch), gegen Uhrzeigersinn) entlang waagerechtem 2D-Pfad ziehen, Ecken auf Gehrung. pfad [(x,y,z?)...], aussen = rechts der Laufrichtung"""
        P=np.asarray(pfad,float);P=np.c_[P,np.zeros(len(P))] if P.shape[1]==2 else P;m=len(P);R_=[]
        for i in range(m):
            d1=unit((P[i]-P[i-1])[:2]) if (i or zu) else None;d2=unit((P[(i+1)%m]-P[i])[:2]) if (i<m-1 or zu) else None
            d1=d2 if d1 is None else d1;d2=d1 if d2 is None else d2;n1=V(d1[1],-d1[0]);n2=V(d2[1],-d2[0]);b=n1+n2;b=b/max(b@n1,.2)
            R_.append([(P[i][0]+b[0]*a,P[i][1]+b[1]*a,P[i][2]+h) for a,h in prof])
        k=len(prof)
        for i in range(m if zu else m-1):
            j=(i+1)%m
            for a in range(k):
                b=(a+1)%k;s.poly([R_[i][a],R_[j][a],R_[j][b],R_[i][b]],mat,c)
        if deckel and not zu:s.poly(R_[0],mat,c);s.poly(R_[-1][::-1],mat,c)
    # -- Wand mit Oeffnungen: lokaler Rahmen u=+X, hoch=+Z, aussen=-Y
    def wand(s,umriss,loecher,mat,tiefe=.18,laib=None,c=None,cl=None,rueck=False,dicke=.3):
        """umriss [(u,z)], loecher Liste von Ringen [(u,z)] ; Laibungen nach +Y"""
        U=np.array(umriss,float);U=U if Polygon(U).exterior.is_ccw else U[::-1];H=[]
        for h in loecher:
            h=np.array(h,float);h=h if Polygon(h).exterior.is_ccw else h[::-1];H.append(h)
        y=lambda q,v:np.c_[q[:,0],np.full(len(q),v),q[:,1]]
        s.poly(y(U,0),mat,c,[y(h[::-1],0) for h in H])
        if rueck:s.poly(y(U,dicke)[::-1],mat,c,[y(h,dicke) for h in H])
        for h in H:
            for i in range(len(h)):
                a,b=h[i],h[(i+1)%len(h)];s.poly([(a[0],0,a[1]),(a[0],tiefe,a[1]),(b[0],tiefe,b[1]),(b[0],0,b[1])],laib or mat,cl or c)
    # -- Licht, Schrift
    def licht(s,p,farbe,reichweite,energie,art='omni',ziel=None,winkel=45,name='',tag=0.,schatten=False):
        q=s.M@V(*p,1);d=dict(p=g(q[:3]),c=list(srgb(farbe)) if isinstance(farbe,str) else list(farbe),r=reichweite,e=energie,a=art,w=winkel,n=name,t=tag,s=schatten)
        if ziel is not None:d['z']=g((s.M@V(*ziel,1))[:3])
        s.lichter.append(d)
    def frei(s,poly):
        """Grundstueck, auf dem Natur/Kleinkram nichts abstellen soll (Weltkoordinaten)"""
        for q in geoms_(poly):s.extra.setdefault('frei',[]).append([[round(float(v[0])+s.o[0],2),round(-float(v[1])+s.o[2],2)] for v in (np.c_[np.array(q.exterior.coords)[:-1],np.zeros((len(q.exterior.coords)-1,1)),np.ones((len(q.exterior.coords)-1,1))]@s.M.T)])
    def spot(s,name,p,yaw_dir):
        """Stellplatz: Punkt und Blickrichtung (lokal)"""
        q=s.M@V(p[0],p[1],0,1);d=s.M[:3,:3]@V(*yaw_dir,0);x,z=q[0]+s.o[0],-q[1]+s.o[2]
        s.spots[name]=dict(x=round(x,2),z=round(z,2),dx=round(float(d[0]),4),dz=round(float(-d[1]),4))
        if len(p)>2:s.spots[name]['y']=round(float((s.M@V(*p[:3],1))[2])+s.o[1],2)   # Hoehe des eigenen Belags
    def text(s,txt,h,mat,c=None,tiefe=.04,font='Inter-Bold',fase=0.,mitte=True,sp=1.,x=0,z=0,y=0,seite=None,cs=None):
        """Plastische Schrift in der XZ-Ebene, liest sich von -Y; h = Versalhoehe; Rueckgabe Breite"""
        F,(w,hh)=schrift(txt,font,sp);k=h/hh;ox=-w*k/2 if mitte else 0
        from shapely.affinity import affine_transform
        for gg in F:
            q=affine_transform(gg,[k,0,0,k,ox+x,z])
            with s.at(T(0,y-tiefe,0)):s.platte(q,tiefe,mat,c,rueck=False,matr=seite)
        return w*k
def g(p):return [round(float(p[0]),3),round(float(p[2]),3),round(float(-p[1]),3)]

_F={}
def _fontfile(n):
    import subprocess
    e=os.path.join(os.path.dirname(os.path.abspath(__file__)),'schriften',n+'.ttf')      # mitgelieferte OFL-Schriften (docs/QUELLEN.md)
    if os.path.exists(e):return e
    fam,_,st=n.partition('-');return subprocess.run(['fc-match','-f','%{file}',f'{fam}:style={st or "Regular"}'],capture_output=True,text=True).stdout
def schrift(txt,font,sp=1.):
    """Schriftumrisse ueber Blender als shapely-Flaechen; Rueckgabe (Flaechen,(Breite,Versalhoehe))"""
    k=(txt,font,sp)
    if k in _F:return _F[k]
    import bpy
    def mesh(t):
        c=bpy.data.curves.new('t','FONT');c.body=t;c.size=1.;c.space_character=sp;c.resolution_u=5;c.font=_F.setdefault(font,None) or bpy.data.fonts.load(_fontfile(font),check_existing=True)
        o=bpy.data.objects.new('t',c);bpy.context.scene.collection.objects.link(o);bpy.context.view_layer.update()
        m=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh();P=np.array([v.co[:2] for v in m.vertices]);F=[list(p.vertices) for p in m.polygons]
        bpy.data.objects.remove(o);bpy.data.curves.remove(c);return P,F
    P,F=mesh('H');cap=P[:,1].max();P,F=mesh(txt)
    A=unary_union([q for q in (Polygon(P[f]) for f in F) if q.area>1e-9]).buffer(1e-4,join_style=2).buffer(-1e-4,join_style=2).simplify(.0015)
    G=list(A.geoms) if A.geom_type=='MultiPolygon' else [A];x0,x1=P[:,0].min(),P[:,0].max()
    from shapely.affinity import translate
    _F[k]=([translate(q,-x0,0) for q in G],(x1-x0,cap));return _F[k]

# ---------------------------------------------------------------- Ausgabe
from wz_lagen import LAGEN,LN
_GC={n:srgb(q[10]) for n,q in LAGEN.items()}
def _lagen(b):
    """Alle Lagen-Materialien zu einem einzigen Material 'flaeche' zusammenfassen: Farbe*Grundfarbe, Lage in COLOR.a, UV in Kacheln"""
    D={}
    for (t,m),L in b.d.items():
        if m in('schilder_licht','schilder_an'):
            for P,N,U,C,F in L:C=C.copy();C[:,3]=.5 if m=='schilder_licht' else .25;D.setdefault((t,'schilder'),[]).append((P,N,U,C,F))
            continue
        if m not in LAGEN or t.startswith('kol'):D.setdefault((t,m),[]).extend(L);continue
        mx,my=LAGEN[m][1];i=LN.index(m);gc=_GC[m]
        for P,N,U,C,F in L:
            C=C.copy();w=np.all(np.abs(C[:,:3]-1)<1e-6,axis=1);C[w,:3]=gc;C[:,3]=i/255
            D.setdefault((t,'flaeche'),[]).append((P,N,U/np.array([mx,my]),C,F))
    b.d=D
def schreibe(b,name):
    """GLB schreiben: je Teil ein Knoten, je Material eine Flaeche; Koordinaten -> glTF (Y hoch)"""
    _lagen(b);teile={}
    for (t,m),L in b.d.items():teile.setdefault(t,{})[m]=L
    mats=sorted({m for (t,m) in b.d if not t.startswith('kol')});bin_=bytearray();acc=[];views=[];meshes=[];nodes=[];stat={}
    def add(a,ty,ct,tgt,mm=False):
        while len(bin_)%4:bin_.append(0)
        views.append(dict(buffer=0,byteOffset=len(bin_),byteLength=a.nbytes,target=tgt));bin_.extend(a.tobytes())
        d=dict(bufferView=len(views)-1,componentType=ct,count=len(a),type=ty)
        if mm:d['min']=[float(q) for q in a.min(0)];d['max']=[float(q) for q in a.max(0)]
        acc.append(d);return len(acc)-1
    kol={}
    for t in sorted(teile):
        if t.startswith('kol'):
            tri=[]
            for L in teile[t].values():
                for P,N,U,C,F in L:tri.append(P[F[:,[0,2,1]]].reshape(-1,3))      # Godot-Kollision: Vorderseite im Uhrzeigersinn
            q=np.concatenate(tri);kol[t]=np.c_[q[:,0],q[:,2],-q[:,1]].astype('<f4');continue
        pr=[];n=0
        for m in sorted(teile[t]):
            L=teile[t][m];o=0;Ps=[];Ns=[];Us=[];Cs=[];Fs=[]
            for P,N,U,C,F in L:Ps.append(P);Ns.append(N);Us.append(U);Cs.append(C);Fs.append(F+o);o+=len(P)
            P=np.concatenate(Ps);N=np.concatenate(Ns);U=np.concatenate(Us);C=np.concatenate(Cs);F=np.concatenate(Fs)
            P=np.c_[P[:,0],P[:,2],-P[:,1]].astype('<f4');N=np.c_[N[:,0],N[:,2],-N[:,1]];N=(N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9)).astype('<f4')
            ar=np.linalg.norm(np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]),axis=1);F=F[ar>1e-9]
            # gleiche Ecken verschmelzen
            U=np.c_[U[:,0],-U[:,1]].astype('<f4');C=np.clip(C,0,1);C=np.round(C*65535).astype('<u2')
            key=np.c_[np.round(P*2000),np.round(N*200),np.round(U*2000),C[:,:3]//64,C[:,3]].astype(np.int64);_,ix,inv=np.unique(key,axis=0,return_index=True,return_inverse=True)
            P,N,U,C=P[ix],N[ix],U[ix],C[ix];F=inv.reshape(-1)[F].astype('<u4')
            pr.append(dict(attributes=dict(POSITION=add(P,'VEC3',5126,34962,True),NORMAL=add(N,'VEC3',5126,34962),TEXCOORD_0=add(U,'VEC2',5126,34962),COLOR_0=add(C,'VEC4',5123,34962)),indices=add(F.reshape(-1,1),'SCALAR',5125,34963),material=mats.index(m)))
            acc[pr[-1]['attributes']['COLOR_0']]['normalized']=True;n+=len(F)
        meshes.append(dict(name=t,primitives=pr));nodes.append(dict(name=t,mesh=len(meshes)-1));stat[t]=(n,len(pr))
    J=dict(asset=dict(version='2.0',generator='zweitakt wahrzeichen'),scene=0,scenes=[dict(nodes=list(range(len(nodes))))],nodes=nodes,meshes=meshes,
        materials=[dict(name=m,pbrMetallicRoughness=dict(baseColorFactor=[1,1,1,1],metallicFactor=0,roughnessFactor=.8)) for m in mats],accessors=acc,bufferViews=views,buffers=[dict(byteLength=len(bin_))])
    js=json.dumps(J,separators=(',',':')).encode();js+=b' '*(-len(js)%4);bin_+=b'\0'*(-len(bin_)%4)
    os.makedirs(OUT,exist_ok=True)
    # Nie an Ort und Stelle: Kopien des Projekts teilen sich die Dateien (Hardlinks). Erst .neu schreiben, dann umbenennen.
    with open(f'{OUT}/{name}.glb.neu','wb') as f:
        f.write(struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(bin_)));f.write(struct.pack('<II',len(js),0x4E4F534A)+js);f.write(struct.pack('<II',len(bin_),0x004E4942)+bin_)
    # Kollision: rohe Dreiecke (float32) je Ebene/Belag:  kol = Ebene 2, kol_<belag> = Ebene 1
    os.replace(f'{OUT}/{name}.glb.neu',f'{OUT}/{name}.glb');k=[]
    with open(f'{OUT}/{name}.kol.txt.neu','wb') as f:
        for t,q in kol.items():k.append([t,len(q)]);f.write(q.tobytes())
    im=f'{OUT}/{name}.glb.import'
    if not os.path.exists(im):open(im,'w').write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="res://assets/models/wahrzeichen/%s.glb"\n\n[params]\n\nmeshes/generate_lods=true\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=0\nmeshes/ensure_tangents=true\nanimation/import=false\n'%name)
    info=dict(name=name,o=[round(q,3) for q in b.o],lichter=b.lichter,kol=k,spots=b.spots,**b.extra);os.replace(f'{OUT}/{name}.kol.txt.neu',f'{OUT}/{name}.kol.txt')
    with open(f'{OUT}/{name}.daten.txt.neu','w') as f:json.dump(info,f,separators=(',',':'))
    os.replace(f'{OUT}/{name}.daten.txt.neu',f'{OUT}/{name}.daten.txt')
    print(f'{name}: '+', '.join(f'{t} {n} Dreiecke/{p} Mat' for t,(n,p) in stat.items()),'| kol',sum(q[1] for q in k)//3,'| %.1f MB'%(os.path.getsize(f"{OUT}/{name}.glb")/1e6));return stat
