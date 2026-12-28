#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech: Werkzeug für die Schalen (von moped_jet_vorn UND moped_jet_hinten benutzt). Maße mm, Fahrzeugkoordinaten (x rechts, y vorn, z oben).
Die Schalen sind Unterteilungsflächen (Catmull-Clark mit Knickkanten): Kafig = grobes Netz aus gemessenen Punkten, die fertige Fläche läuft genau durch diese Punkte,
bleibt dazwischen glatt und knickt nur dort, wo eine Kante eingetragen ist."""
from moped_lib import *
import moped_teile_lib as T
from scipy.interpolate import PchipInterpolator
from scipy.sparse import csr_matrix,identity
from scipy.sparse.csgraph import connected_components as _zus
INF=99
# ================================================================ Unterteilungsflächen
def _kanten(Q):
    a=Q.ravel();b=np.roll(Q,-1,1).ravel();E=np.sort(np.stack([a,b],1),1);U,inv,cnt=np.unique(E,axis=0,return_inverse=True,return_counts=True);return U,np.asarray(inv).reshape(-1,4),cnt
def _teilen(n,Q,S,ecke):
    """eine Stufe: Matrix alt->neu, neue Vierecke, neue Kantenschärfen, Eckenliste. S = {(a,b):Schärfe}"""
    U,EI,cnt=_kanten(Q);m,k=len(Q),len(U);s=np.array([S.get((a,b),0) for a,b in U.tolist()],float);s[cnt==1]=INF
    F=csr_matrix((np.full(4*m,.25),(np.repeat(np.arange(m),4),Q.ravel())),shape=(m,n))
    Mi=csr_matrix((np.full(2*k,.5),(np.repeat(np.arange(k),2),U.ravel())),shape=(k,n))
    EF=csr_matrix((np.full(4*m,.5),(EI.ravel(),np.repeat(np.arange(m),4))),shape=(k,m))@F
    w=(s>=1).astype(float);D=csr_matrix((w,(np.arange(k),np.arange(k))),shape=(k,k));En=D@Mi+(identity(k)-D)@((Mi+EF)*.5)
    VE=csr_matrix((np.ones(2*k),(U.ravel(),np.repeat(np.arange(k),2))),shape=(n,k));VF=csr_matrix((np.ones(4*m),(Q.ravel(),np.repeat(np.arange(m),4))),shape=(n,m));val=np.asarray(VE.sum(1)).ravel();fz=np.asarray(VF.sum(1)).ravel();dg=lambda a:csr_matrix((a,(np.arange(n),np.arange(n))),shape=(n,n))
    glatt=dg(1/np.maximum(val,1))@(dg(1/np.maximum(fz,1))@VF@F+2*dg(1/np.maximum(val,1))@VE@Mi)+dg((val-3)/np.maximum(val,1));ns=np.asarray(VE@w).ravel();kn=.5*identity(n)+.25*(VE@D@Mi);fest=(ns>2)|np.isin(np.arange(n),list(ecke));kn_=(ns==2)&~fest
    Vn=dg((~fest&~kn_).astype(float))@glatt+dg(kn_.astype(float))@kn+dg(fest.astype(float));A=csr_matrix(np.concatenate([[0]])) if 0 else None
    from scipy.sparse import vstack
    A=vstack([Vn,F,En]).tocsr();f=n+np.arange(m);e=n+m+EI;Qn=np.concatenate([np.stack([Q[:,i],e[:,i],f,e[:,(i-1)%4]],1) for i in range(4)])
    Sn={}
    for i in np.flatnonzero(s>=1):
        r=s[i] if s[i]>=INF else s[i]-1
        if r>=1 or s[i]>=INF:c=n+m+i;Sn[(int(U[i,0]),int(c))]=r;Sn[(int(U[i,1]),int(c))]=r
    return A,Qn,Sn
class Kafig:
    """grobes Netz: gitter() legt Punktreihen an (gleiche Punkte verschmelzen), kante() macht Knicke, sym spiegelt an x=0"""
    def __init__(s,sym=False,glatt=.05):s.V=[];s.ix={};s.Q=[];s.S={};s.w=[];s.ecke=set();s.weich=set();s.sym=sym;s.glatt=glatt
    def pt(s,p,w=1.):
        p=tuple(round(float(v),3)+0. for v in p[:3]);w=w if len(p)<4 else p[3]
        if p not in s.ix:s.ix[p]=len(s.V);s.V.append(p);s.w.append(w)
        return s.ix[p]
    def gitter(s,R,w=1.):
        """R = Reihen gleicher Länge aus Punkten oder None (Loch)"""
        I=[[None if p is None else s.pt(p,w) for p in r] for r in R]
        for a,b in zip(I[:-1],I[1:]):
            for i in range(len(a)-1):
                q=[a[i],a[i+1],b[i+1],b[i]]
                if None not in q and len(set(q))==4:s.Q.append(q)
        return s
    def viereck(s,*p):s.Q.append([s.pt(q) for q in p]);return s
    def kante(s,p,sch=INF):
        i=[s.pt(q) for q in p]
        for a,b in zip(i[:-1],i[1:]):s.S[(min(a,b),max(a,b))]=sch
        return s
    def spitz(s,*p):s.ecke|={s.pt(q) for q in p};return s
    def rund(s,*p):s.weich|={s.pt(q) for q in p};return s
    def netz(s,stufe=3):
        """-> Punkte, Vierecke, Knickkanten, Matrix"""
        V=np.array(s.V,float);Q=[list(q) for q in s.Q];S=dict(s.S);w=np.array(s.w,float);ec=set(s.ecke);we=set(s.weich)
        if s.sym:
            n=len(V);m=np.where(np.abs(V[:,0])<1e-6,np.arange(n),n+np.arange(n));V=np.concatenate([V,V*[-1,1,1]]);w=np.concatenate([w,w]);Q+=[[int(m[i]) for i in q[::-1]] for q in s.Q];S.update({(min(m[a],m[b]),max(m[a],m[b])):v for (a,b),v in s.S.items()});ec|={int(m[i]) for i in ec};we|={int(m[i]) for i in we}
            be=np.unique(np.array(Q));z=np.full(len(V),-1);z[be]=np.arange(len(be));V=V[be];w=w[be];Q=[[int(z[i]) for i in q] for q in Q];S={(min(z[a],z[b]),max(z[a],z[b])):v for (a,b),v in S.items() if z[a]>=0 and z[b]>=0};ec={int(z[i]) for i in ec if z[i]>=0};we={int(z[i]) for i in we if z[i]>=0}
        Q=np.array(Q)
        # Umlaufsinn angleichen
        U,EI,cnt=_kanten(Q)
        if cnt.max()>2:b=U[cnt>2][0];raise ValueError(f'Kante mit {cnt.max()} Flächen: {V[b[0]]} {V[b[1]]}')
        nb=[[] for _ in Q]
        for e in range(len(U)):
            f=np.argwhere(EI==e)
            if len(f)==2:nb[f[0][0]].append((f[1][0],f[0][1],f[1][1]));nb[f[1][0]].append((f[0][0],f[1][1],f[0][1]))
        dreh=np.full(len(Q),-1);Q0=Q.copy()
        for st in range(len(Q)):
            if dreh[st]>=0:continue
            dreh[st]=0;L=[st]
            while L:
                a=L.pop()
                for b,i,j in nb[a]:
                    if dreh[b]<0:dreh[b]=dreh[a]^(1 if Q0[a][i]==Q0[b][j] else 0);L.append(b)
        Q=np.where(dreh[:,None]==1,Q[:,::-1],Q)
        # Ecken: Randpunkte mit nur einer Fläche bleiben spitz, außer sie sind weich
        vz=np.bincount(Q.ravel(),minlength=len(V));ec|={int(i) for i in np.flatnonzero(vz==1) if i not in we};n=len(V);M=identity(n).tocsr();Qk,Sk=Q,S;A2=None
        for l in range(stufe):
            A,Qk,Sk=_teilen(M.shape[0],Qk,Sk,ec);M=(A@M).tocsr()
            if l==min(2,stufe)-1:Q2,S2,M2=Qk,Sk,M
            if l==2 or l==stufe-1 and stufe<3:Mf=M
        G=Mf[:n].toarray();U,EI,cnt=_kanten(Q2);N2=M2.shape[0];sh=np.array([S2.get((a,b),0) for a,b in U.tolist()])>=1;sh|=cnt==1;an=np.zeros(N2);np.add.at(an,U[sh].ravel(),1);use=np.where(an[U[:,0]]>0,1,0);r=[];c=[];d=[]
        for (a,b),h in zip(U.tolist(),sh):
            for i,j in((a,b),(b,a)):
                if an[i]==0 or(an[i]==2 and h and i not in ec):r.append(i);c.append(j);d.append(1.)
        L=csr_matrix((d,(r,c)),shape=(N2,N2));g=np.asarray(L.sum(1)).ravel();L=csr_matrix((1/np.maximum(g,1),(np.arange(N2),np.arange(N2))))@L-csr_matrix(((g>0)*1.,(np.arange(N2),np.arange(N2))));K=(L@M2).toarray()*s.glatt*4
        X=np.linalg.lstsq(np.concatenate([G*w[:,None],K]),np.concatenate([V*w[:,None],np.zeros((N2,3))]),rcond=None)[0];s.fehler=np.linalg.norm(G@X-V,axis=1).max();return M@X,Qk,Sk
def ecknormalen(V,Q,S):
    """Normale je Viereck-Ecke, getrennt an Knickkanten; dazu Randkanten (a,b) in Umlaufrichtung"""
    U,EI,cnt=_kanten(Q);m=len(Q);p=V[Q];fn=np.cross(p[:,2]-p[:,0],p[:,3]-p[:,1]);sh=np.array([(a,b) in S for a,b in U.tolist()]);ok=(cnt==2)&~sh;o=np.argsort(EI.ravel(),kind='stable');e=EI.ravel()[o];i=np.flatnonzero(e[1:]==e[:-1]);a,b=o[i],o[i+1];k=ok[e[i]];a,b=a[k],b[k];na=(a//4)*4+(a%4+1)%4;nb=(b//4)*4+(b%4+1)%4
    A=np.concatenate([a,na]);B=np.concatenate([nb,b]);_,l=_zus(csr_matrix((np.ones(len(A)),(A,B)),shape=(4*m,4*m)),directed=False);N=np.zeros((l.max()+1,3));fl=np.repeat(fn,4,0)
    q=p;e1=np.roll(q,-1,1)-q;e2=np.roll(q,1,1)-q;w=np.arccos(np.clip(np.sum(e1*e2,2)/(np.linalg.norm(e1,axis=2)*np.linalg.norm(e2,axis=2)+1e-12),-1,1)).ravel();fu=fl/(np.linalg.norm(fl,axis=1,keepdims=True)+1e-12);np.add.at(N,l,fu*w[:,None]);N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-12
    r=np.flatnonzero(cnt[EI].ravel()==1);return N[l].reshape(m,4,3),np.stack([Q.ravel()[r],np.roll(Q,-1,1).ravel()[r]],1),l.reshape(m,4),r
def _drei(Q,N,V):
    T_=np.concatenate([Q[:,[0,1,2]],Q[:,[0,2,3]]]);n=np.concatenate([N[:,[0,1,2]],N[:,[0,2,3]]]);return Geo(V,T_,None,n)
def schleifen(E):
    nx={int(a):int(b) for a,b in E};L=[]
    while nx:
        a=next(iter(nx));l=[a];b=nx.pop(a)
        while b!=l[0]:
            l.append(b)
            if b not in nx:break
            b=nx.pop(b)
        L.append(l)
    return L
def haut(k,mat='lack',innen='plastik',t=2.6,weg=(0,0,600),stufe=3,rand=1.2,flansch=5.,uv2=None,inn=True,rmat=None):
    """fertige Schale: Außenhaut, gerundete Kante mit Rücksprung (flansch) und Innenhaut. weg = Punkt im Inneren"""
    V,Q,S=k.netz(stufe);N,E,l,r=ecknormalen(V,Q,S);c=V[Q].mean(1)
    if np.sum(N.mean(1)*(c-np.asarray(weg,float)),1).mean()<0:Q=Q[:,::-1];N=N[:,::-1]*-1;E=E[:,::-1]
    b=dict(uv2=uv2) if uv2 else None;p=P((_drei(Q,N,V),mat,b))
    nv=np.zeros_like(V);np.add.at(nv,Q.ravel(),N.reshape(-1,3));nv/=np.linalg.norm(nv,axis=1,keepdims=True)+1e-12
    for L in schleifen(E):
        L=np.array(L);x=V[L];n=nv[L];d=np.roll(x,-1,0)-np.roll(x,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-12;a=np.cross(d,n);a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-12;R=[x];M_=[n]
        for w in(.25,.5,.75,1.) if rand>.9 else(.5,1.):u=w*math.pi/2;R.append(x+a*rand*math.sin(u)-n*rand*(1-math.cos(u)));M_.append(n*math.cos(u)+a*math.sin(u))
        R+=[x+a*rand-n*flansch];M_+=[a];g=grid_n(np.stack(R),np.stack(M_));p.add(g,rmat or mat,b if (rmat or mat)==mat else None)
        if inn:R=[x+a*rand-n*flansch,x-a*(t-rand)-n*flansch,x-a*(t-rand)-n*t,x-n*t];p.add(grid(np.stack(R),False,True).flip() if richtig(R,-n) else grid(np.stack(R),False,True),innen)
    if inn:
        gr=inn=='grob';s2=1 if gr else max(1,stufe-1);W,Qi,Si=k.netz(s2);Ni,*_=ecknormalen(W,Qi,Si);ci=W[Qi].mean(1);ni=np.zeros_like(W);np.add.at(ni,Qi.ravel(),Ni.reshape(-1,3));ni/=np.linalg.norm(ni,axis=1,keepdims=True)+1e-12
        if np.sum(Ni.mean(1)*(ci-np.asarray(weg,float)),1).mean()<0:Qi=Qi[:,::-1];ni=-ni
        Qr=Qi[:,::-1];p.add(Geo(W-ni*(t+(4 if gr else 0)),np.concatenate([Qr[:,[0,1,2]],Qr[:,[0,2,3]]])),innen)
    return p
def richtig(R,n):
    g=grid(np.stack(R),False,True);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);u=R[-1]-R[0];return np.sum(f,0)@np.sum(-0*u+n,0)<0 if 0 else _ausw(R,n)
def _ausw(R,n):
    """zeigt grid(R) mit seinem ersten Streifen (Unterkante des Flansches) nach -n?"""
    a,b=R[0],R[1];f=np.cross(np.roll(a,-1,0)-a,b-a);return np.sum(f*n)<0 if False else np.sum(np.cross(b-a,np.roll(a,-1,0)-a)*n)<0
def grid_n(R,M_):
    """geschlossener Streifen mit vorgegebenen Normalen: R, M_ = (Reihen, Umfang, 3)"""
    a,n=R.shape[:2];I,J=np.meshgrid(np.arange(a-1),np.arange(n),indexing='ij');I=I.ravel();J=J.ravel();K=(J+1)%n;q=np.stack([I*n+J,I*n+K,(I+1)*n+K,(I+1)*n+J],1);V=R.reshape(-1,3);N=M_.reshape(-1,3);T_=np.concatenate([q[:,[0,1,2]],q[:,[0,2,3]]]);g=Geo(V,T_,None,N[T_]);p=V[T_];f=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0])
    return g if np.sum(f*N[T_].mean(1))>0 else Geo(V,T_[:,::-1],None,N[T_][:,::-1])

# ================================================================ Tafeln: glatte Höhenfläche über einer schrägen Ebene, genau auf einen Umriss zugeschnitten
from scipy.interpolate import RBFInterpolator
from shapely.geometry import Polygon,LineString,Point
def abst(L,q,zu=False):
    """vorzeichenbehafteter Abstand der Punkte q (n,2) vom Linienzug L (links positiv) und Weg entlang der Linie"""
    L=np.asarray(L,float);L=np.concatenate([L,L[:1]]) if zu else L;q=np.asarray(q,float);a=L[:-1];d=np.diff(L,axis=0);l2=(d**2).sum(1)+1e-12;w=np.concatenate([[0],np.cumsum(np.sqrt(l2))]);D=np.full(len(q),1e9);S_=np.zeros(len(q));V_=np.ones(len(q))
    for i in range(len(a)):
        p=q-a[i];t=np.clip(p@d[i]/l2[i],0,1);e=np.linalg.norm(p-t[:,None]*d[i],axis=1);c=d[i][0]*p[:,1]-d[i][1]*p[:,0];m=(e<D-1e-9)|((e<D+1e-9)&(np.abs(c)/np.sqrt(l2[i])>np.abs(V_)));D=np.where(m,e,D);S_=np.where(m,w[i]+t*np.sqrt(l2[i]),S_);V_=np.where(m,c/np.sqrt(l2[i]),V_)
    return D*np.sign(V_),S_
def rein(L,q):
    """Abstand vom geschlossenen Umriss L, innen positiv, außen negativ"""
    import shapely
    q=np.asarray(q,float);p=Polygon(L).buffer(0);d=shapely.distance(p.boundary,shapely.points(q));return np.where(shapely.contains_xy(p,q[:,0],q[:,1]),d,-d)
def stufe_(x,b):t=np.clip(x/b,0,1);return t*t*(3-2*t)
def bogen(P,schritt=12.,ecken=()):
    """glatte Raumkurve durch Punkte; an den Nummern in ecken bleibt ein Knick"""
    P=np.asarray(P,float);n=len(P);k=[0]+sorted(e for e in ecken if 0<e<n-1)+[n-1];o=[]
    for a,b in zip(k[:-1],k[1:]):
        q=P[a:b+1];L=np.linalg.norm(np.diff(q,axis=0),axis=1).sum();m=max(2,int(L/schritt)+1)
        c=resample(spline(q,max(40,m*4)),m) if len(q)>2 else q[0]+(q[1]-q[0])*np.linspace(0,1,m)[:,None];o.append(c[:-1])
    return np.concatenate(o+[P[-1:]])
class Form:
    """Höhenfläche: Ebene durch o mit Normale w (zeigt nach außen), U waagerecht, V nach oben. pts = Raumpunkte, durch die die Fläche läuft (glatt = erlaubte Glättung),
    extra(uv) = Zusatzhöhe (Stufen, Rillen, Beulen), schon in den Punkten enthalten, wenn abzug=True"""
    def __init__(s,o,w,pts,glatt=2.,extra=None,sym=False,abzug=True,up=(0,0,1),kern='thin_plate_spline',weich=(),lam=4000.):
        # weich = Stützpunkte, die nur ungefähr gelten (Glättung lam), pts gelten genau
        W=unit(w);U=unit(np.cross(up,W));V=np.cross(W,U);s.M=np.stack([U,V,W]);s.o=np.asarray(o,float);p=np.asarray(list(pts)+list(weich),float);g=np.concatenate([np.full(len(pts),float(glatt)),np.full(len(weich),float(lam))])
        if sym:k=np.abs(p[:,0])>.5;p=np.concatenate([p,p[k]*[-1,1,1]]);g=np.concatenate([g,g[k]])
        q=(p-s.o)@s.M.T;_,i=np.unique(np.round(q[:,:2],1),axis=0,return_index=True);q=q[i];g=g[i];s.extra=extra;h=q[:,2]-(extra(q[:,:2]) if extra and abzug else 0);s.f=RBFInterpolator(q[:,:2],h,kernel=kern,smoothing=g,degree=1);s.fehler=float(np.abs(s.f(q[:,:2])-h).max())
    def uv(s,p):return ((np.asarray(p,float).reshape(-1,3)-s.o)@s.M.T)[:,:2]
    def h(s,q):q=np.asarray(q,float);return s.f(q)+(s.extra(q) if s.extra else 0)
    def xyz(s,q,d=0.):q=np.asarray(q,float);return s.o+np.concatenate([q,(s.h(q)+d)[:,None]],1)@s.M
    def n(s,q,e=.6):
        q=np.asarray(q,float);a=(s.h(q+[e,0])-s.h(q-[e,0]))/(2*e);b=(s.h(q+[0,e])-s.h(q-[0,e]))/(2*e);n=np.stack([-a,-b,np.ones_like(a)],1);n/=np.linalg.norm(n,axis=1,keepdims=True);return n@s.M
    def auf(s,p,d=0.):q=s.uv(p);return s.xyz(q)+s.n(q)*d                              # Raumpunkt senkrecht zur Ebene auf die Fläche setzen
def dreiecke(poly,du,linien=(),guete=24,fest=False):
    """gutes Dreiecksnetz im Umriss (shapely, uv); linien = Züge, an denen Netzkanten liegen sollen. Alle Kanten werden vorher sauber verknotet (sonst stürzt triangle ab)"""
    import triangle,shapely
    from shapely.geometry import MultiLineString
    from shapely.ops import unary_union
    polys=[poly] if poly.geom_type=='Polygon' else [g for g in poly.geoms if g.area>1e-3];Z=[];H=[]
    for q in polys:
        Z.append(LineString(q.exterior.coords))
        for i in q.interiors:Z.append(LineString(i.coords));H.append(Polygon(i).representative_point().coords[0])
    kl=[]
    for l in linien:
        g=LineString(np.asarray(l,float)).intersection(poly);kl+=[g] if g.geom_type=='LineString' else [x for x in getattr(g,'geoms',[]) if x.geom_type=='LineString']
    g=shapely.set_precision(unary_union(Z+[x for x in kl if x.length>du*.5]),.01);V=[];nr={};S_=set()
    def pk(p):
        k=(round(p[0]*50),round(p[1]*50))
        if k not in nr:nr[k]=len(V);V.append(p)
        return nr[k]
    for l in([g] if g.geom_type=='LineString' else g.geoms):
        c=np.array(l.coords)
        for a,b in zip(c[:-1],c[1:]):
            m=max(1,int(np.linalg.norm(b-a)/(du*.8)+.5));r=[pk(a+(b-a)*j/m) for j in range(m)]+[pk(b)]
            for i,j in zip(r[:-1],r[1:]):
                if i!=j:S_.add((min(i,j),max(i,j)))
    d=dict(vertices=np.array(V,dtype=np.float64),segments=np.array(sorted(S_),dtype=np.int32))
    if H:d['holes']=np.array(H,dtype=np.float64)
    r=triangle.triangulate(d,('pq%da%.3f'%(guete,du*du*.5))+('Y' if fest else ''));return np.array(r['vertices']),np.array(r['triangles'])
def tafel(F,poly,du=9.,t=2.6,mat='lack',innen='plastik',fuge=0.,rand=1.2,flansch=6.,linien=(),b=None,rmat=None,inn=True,ecke=0.,tief=0.,scharf=False,guete=24,dunkel=0.,fest=False):
    """Schalenteil: Form F, Umriss poly (shapely oder uv-Punkte). fuge = halber Spalt, um den der Umriss schrumpft. Runde Außenkante mit Rücksprung nach innen, Innenhaut.
    Material und Maske b wie bei P.add. Rückgabe P in Fahrzeugkoordinaten"""
    poly=poly if hasattr(poly,'geom_type') else Polygon(np.asarray(poly,float)).buffer(0);k=fuge+rand
    if k:poly=poly.buffer(-k,join_style=2,mitre_limit=3)
    if ecke:poly=poly.buffer(-ecke).buffer(ecke,quad_segs=6)
    poly=poly.simplify(.08);q,T_=dreiecke(poly,du,linien,guete,fest);X=F.xyz(q);N=F.n(q);m=q[T_];a2=(m[:,1,0]-m[:,0,0])*(m[:,2,1]-m[:,0,1])-(m[:,1,1]-m[:,0,1])*(m[:,2,0]-m[:,0,0]);T_=np.where(a2[:,None]>0,T_,T_[:,::-1]);NC=N[T_]
    if scharf and len(linien):                                                     # an Falzkanten zählt die Seite, auf der das Dreieck liegt
        d=np.min([abst(np.asarray(l,float),q)[0].__abs__() for l in linien],0);k=np.where((d[T_]<.4).any(1))[0]
        if len(k):c=m[k].mean(1,keepdims=True);v=c-m[k];le=np.linalg.norm(v,axis=2,keepdims=True);z=(m[k]+v*np.minimum(.5,1.1/np.maximum(le,1e-6))).reshape(-1,2);NC[k]=F.n(z,.25).reshape(-1,3,3)
    p=P((Geo(X,T_,None,NC),mat,b))
    e=np.concatenate([T_[:,[0,1]],T_[:,[1,2]],T_[:,[2,0]]]);kk=set(map(tuple,e.tolist()));E=[c for c in e.tolist() if (c[1],c[0]) not in kk]
    for L in schleifen(E):
        L=np.array(L)
        if len(L)<3:continue
        x=X[L];n=N[L];d=np.roll(x,-1,0)-np.roll(x,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-12;a=np.cross(d,n);a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-12;R=[x];M_=[n]
        if rand:
            for w in((1/3.,2/3.,1.) if rand>.9 else(.5,1.)):u=w*math.pi/2;R.append(x+a*rand*math.sin(u)-n*rand*(1-math.cos(u)));M_.append(n*math.cos(u)+a*math.sin(u))
        if flansch:R+=[x+a*rand-n*(dunkel or flansch)];M_+=[a]
        if len(R)>1:p.add(grid_n(np.stack(R),np.stack(M_)),rmat or mat,b if (rmat or mat)==mat else None)
        if dunkel:                                                                 # ab dieser Tiefe ist die Kante dunkel, damit der Spalt schwarz bleibt
            Q_=np.stack([x+a*rand-n*dunkel,x+a*rand-n*flansch]);g=grid_n(Q_,np.stack([a,a]));p.add(g,innen);p.add(g.flip(),innen)
        if inn and flansch:
            Q_=np.stack([x+a*rand-n*flansch,x-a*(t-rand)-n*flansch]+([x-a*(t-rand)-n*t] if t+tief<flansch-1.5 else []));g=grid(Q_,False,True);f=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);v=np.cross(Q_[1]-Q_[0],np.roll(Q_[0],-1,0)-Q_[0]);p.add(g if np.sum(np.cross(Q_[1]-Q_[0],np.roll(Q_[0],-1,0)-Q_[0])*-n)>0 else g.flip(),innen)
    if inn:
        ex=F.extra;F.extra=None;qi,Ti=dreiecke(poly.buffer(-t).simplify(.4),du*2.);Xi=F.xyz(qi);ni=F.n(qi);F.extra=ex;m=qi[Ti];a2=(m[:,1,0]-m[:,0,0])*(m[:,2,1]-m[:,0,1])-(m[:,1,1]-m[:,0,1])*(m[:,2,0]-m[:,0,0]);Ti=np.where(a2[:,None]>0,Ti[:,::-1],Ti);p.add(Geo(Xi-ni*(t+tief),Ti),innen)
    return p
def fugenband(F,linie,b=12.,t=9.,mat='plastik',seite=0.):
    """dunkles Band unter einem Spalt: linie = Raumkurve auf der Fläche F, b = halbe Breite, t = Tiefe unter der Fläche"""
    L=F.uv(linie);tt=np.linspace(0,1,len(L));b=b*np.clip(np.minimum(tt,1-tt)/.12+.15,0,1)[:,None];d=np.gradient(L,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9;n=np.stack([-d[:,1],d[:,0]],1);K=[F.o+np.concatenate([L+n*(w*b+seite),(F.h(L)-t)[:,None]],1)@F.M for w in(-1.,1.)];g=grid(np.stack(K));q=g.V[g.T];return P((g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)@F.M[2]>0 else g.flip(),mat,None))
def strich(F,linie,breiten,mat='schwarz',d=.4,schritt=7.):
    """dünner Farbstreifen auf der Fläche F entlang einer Raumkurve, Breiten in mm (Stützwerte, gleichmäßig verteilt)"""
    L=F.uv(bogen(linie,schritt));e=np.gradient(L,axis=0);e/=np.linalg.norm(e,axis=1,keepdims=True)+1e-9;n=np.stack([-e[:,1],e[:,0]],1);t=np.linspace(0,1,len(L));b=np.interp(t,np.linspace(0,1,len(breiten)),breiten)[:,None]/2;K=[L-n*b,L,L+n*b];X=np.stack([F.xyz(k)+F.n(k)*d for k in K]);g=grid(X);q=g.V[g.T];return P((g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)@F.M[2]>0 else g.flip(),mat,None))
def wort(F,s_,ort,richtung,hoehe,mat='schwarz',schraeg=0.,d=.4,font=None,sperr=0.,du=6.,spiegel=False,dick=0.):
    """Schriftzug als dünne Folie auf der Fläche F: ort = Raumpunkt der Mitte, richtung = Raumrichtung der Zeile (Leserichtung), schraeg = Neigung nach vorn"""
    q,w=text_polys(s_,font or FB,hoehe/.73,sperr,3);c=F.uv(ort)[0];e=F.uv(np.asarray(ort,float)+np.asarray(richtung,float))[0]-c;e/=np.linalg.norm(e);f=V3([-e[1],e[0]])*(1 if not spiegel else -1);p=P()
    def ab(k):k=np.asarray(k,float);y=k[:,1]-hoehe/2;x=k[:,0]-w/2+y*schraeg;return c+x[:,None]*e+y[:,None]*f
    for o,h in q:
        g=Polygon(ab(o),[ab(k) for k in h]).buffer(0).buffer(dick,quad_segs=3).simplify(.05)
        if g.area<.5:continue
        a,T_=dreiecke(g,du);X=F.xyz(a)+F.n(a)*d;m=a[T_];a2=(m[:,1,0]-m[:,0,0])*(m[:,2,1]-m[:,0,1])-(m[:,1,1]-m[:,0,1])*(m[:,2,0]-m[:,0,0]);T_=np.where(a2[:,None]>0,T_,T_[:,::-1]);p.add(Geo(X,T_,None,F.n(a)[T_]),mat)
    return p.mir() if spiegel else p
def trenn(p,d=.12):
    """zwei gleiche Flächen mit umgekehrter Richtung liegen genau aufeinander: die zweite rückt um d nach ihrer eigenen Außenseite, damit jede Seite eindeutig ist"""
    da={}
    for i,(g,m,b) in enumerate(p.it):
        q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);k=(len(g.T),)+tuple(np.round(q.mean((0,1)),2)+0.);j=da.get(k)
        if j is None:da[k]=f;continue
        if np.sum(j*f)>=0 or len(j)!=len(f):continue
        n=np.zeros_like(g.V,dtype=float)
        for c in range(3):np.add.at(n,g.T[:,c],f)
        n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12;p.it[i]=(Geo(g.V+n*d,g.T,g.UV,g.N),m,b)
    return p
