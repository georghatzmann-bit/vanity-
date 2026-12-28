#!/usr/bin/env python3
"""Geometriekern fuer die Mopeds: alles in MILLIMETERN, x = rechts, y = vorwaerts, z = hoch.
Bausteine liefern Geo (geschweisste Punkte + Dreiecke + UV je Ecke), daraus macht finish() saubere
Glaettungsgruppen mit flaechengewichteten Normalen. AO wird mit Embree-Strahlen gebacken (Vertexfarbe),
geschrieben wird direkt GLB (Blender +Y vorwaerts -> glTF/Godot -Z vorwaerts)."""
import json,math,struct
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import mapbox_earcut as earcut
V3=np.array
UV2MATS={'lack'}                              # Materialien mit Abziehbild-UV (UV2)
TILE=100.0                                   # 1 UV-Einheit = 100 mm (Detailtexturen)
def nauto(R,n):
    """Umfangsteilung nach sichtbarer Groesse begrenzen"""
    return -n if n<0 else int(min(n,max(6,round(3+3.75*math.sqrt(max(R,.1))))))      # n<0: genau |n|
def rad(a):return math.radians(a)
def unit(v):v=np.asarray(v,float);return v/max(np.linalg.norm(v),1e-12)
def rotm(axis,deg):
    a=unit(axis);t=rad(deg);c,s=math.cos(t),math.sin(t);x,y,z=a;C=1-c
    return V3([[c+x*x*C,x*y*C-z*s,x*z*C+y*s],[y*x*C+z*s,c+y*y*C,y*z*C-x*s],[z*x*C-y*s,z*y*C+x*s,c+z*z*C]])
def aim(d,up=(0,0,1)):
    """Matrix, die lokal +Z auf d dreht; lokal +Y zeigt moeglichst nach up."""
    z=unit(d);u=np.asarray(up,float)
    if abs(np.dot(unit(u),z))>.98:u=V3([0,1,0]) if abs(z[1])<.9 else V3([1,0,0])
    x=unit(np.cross(u,z));y=np.cross(z,x);return np.stack([x,y,z],1)

class Geo:
    """V (n,3), T (m,3), UV (m,3,2) optional, N (m,3,3) optional (je Ecke)"""
    def __init__(s,V,T,UV=None,N=None):
        s.V=np.asarray(V,float).reshape(-1,3);s.T=np.asarray(T,np.int64).reshape(-1,3);s.UV=UV;s.N=N
    def xf(s,R=None,t=(0,0,0),S=None):
        V=s.V if S is None else s.V*np.asarray(S,float);R=np.eye(3) if R is None else np.asarray(R,float)
        N=s.N;T=s.T;UV=s.UV
        if S is not None and np.ndim(S)>0:
            if N is not None:N=N/np.asarray(S,float);N=N/np.linalg.norm(N,axis=2,keepdims=True)
            if np.prod(np.sign(S))<0:T=T[:,::-1];UV=None if UV is None else UV[:,::-1];N=None if N is None else N[:,::-1]
        return Geo(V@R.T+np.asarray(t,float),T,UV,None if N is None else N@R.T)
    def mir(s):return s.xf(S=(-1,1,1))
    def flip(s):return Geo(s.V,s.T[:,::-1],None if s.UV is None else s.UV[:,::-1],None if s.N is None else -s.N[:,::-1])
    @property
    def tris(s):return len(s.T)

def join(gs):
    gs=[g for g in gs if g is not None and len(g.T)]
    V=[];T=[];UV=[];N=[];o=0;hasN=any(g.N is not None for g in gs)
    for g in gs:
        V.append(g.V);T.append(g.T+o);o+=len(g.V);UV.append(g.UV if g.UV is not None else boxuv(g));N.append(g.N if g.N is not None else np.full((len(g.T),3,3),np.nan))
    return Geo(np.concatenate(V),np.concatenate(T),np.concatenate(UV),np.concatenate(N) if hasN else None)

def boxuv(g,s=TILE):
    P=g.V[g.T];n=np.cross(P[:,1]-P[:,0],P[:,2]-P[:,0]);a=np.abs(n).argmax(1);UV=np.empty((len(g.T),3,2))
    for k,(i,j) in enumerate(((1,2),(0,2),(0,1))):m=a==k;UV[m]=P[m][:,:,(i,j)]/s
    return UV

class P:
    """Baugruppe: Liste (Geo, Material, Maske) – Maske = Farbkanal B (z.B. Anlassfarben)"""
    def __init__(s,*it):s.it=list(it)
    def add(s,g,mat,b=None):
        if isinstance(g,P):s.it+=g.it
        elif g is not None:s.it.append((g,mat,b))
        return s
    def __iadd__(s,o):s.it+=o.it;return s
    def __add__(s,o):return P(*(s.it+o.it))
    def xf(s,R=None,t=(0,0,0),S=None):return P(*[(g.xf(R,t,S),m,b) for g,m,b in s.it])
    def mir(s):return P(*[(g.mir(),m,b) for g,m,b in s.it])
    def both(s):return s+s.mir()
    def re(s,**k):                                                      # wer 'stahl' umfaerbt, meint auch die Schrauben von bolt()
        if 'stahl' in k:k.setdefault('schraube',k['stahl'])
        return P(*[(g,k.get(m,m),b) for g,m,b in s.it])
    @property
    def tris(s):return sum(g.tris for g,_,_ in s.it)

# ---------------------------------------------------------------- Kurven
def fillet(pts,r=0,step=9.0,closed=False):
    """Polylinie (2D/3D) mit Eckradien ausrunden. r = Zahl oder Liste je Punkt."""
    p=[np.asarray(q,float) for q in pts];n=len(p);R=list(r) if np.ndim(r)>0 else [r]*n;out=[]
    for i in range(n):
        if not closed and i in(0,n-1) or R[i]<=0:out.append(p[i]);continue
        a,b,c=p[i-1],p[i],p[(i+1)%n];u=a-b;v=c-b;lu,lv=np.linalg.norm(u),np.linalg.norm(v)
        if lu<1e-6 or lv<1e-6:continue
        u/=lu;v/=lv;th=math.acos(np.clip(np.dot(u,v),-1,1));turn=math.pi-th
        if turn<.02:out.append(b);continue
        d=min(R[i]/math.tan(th/2),lu*.499,lv*.499);rr=d*math.tan(th/2);w=unit(u+v);ce=b+w*(rr/math.sin(th/2));st=max(step,min(30.,math.degrees(2*math.acos(1-min(.045/max(rr,1e-6),1)))));k=max(1,int(math.ceil(math.degrees(turn)/st-.05)))       # kleine Radien: Teilung nach 0,045 mm Sehnenfehler
        s=b+u*d-ce;e=b+v*d-ce
        for j in range(k+1):t=j/k;out.append(ce+(math.sin((1-t)*turn)*s+math.sin(t*turn)*e)/math.sin(turn))
    q=[out[0]]
    for x in out[1:]:
        if np.linalg.norm(x-q[-1])>1e-4:q.append(x)
    if closed and np.linalg.norm(q[0]-q[-1])<1e-4:q.pop()
    return V3(q)
def spline(pts,n=40,closed=False,alpha=.5):
    """Zentripetale Catmull-Rom-Kurve, danach gleichmaessig nach Bogenlaenge abgetastet"""
    p=np.asarray(pts,float)
    if closed:q=np.concatenate([p[-1:],p,p[:2]])
    else:q=np.concatenate([2*p[:1]-p[1:2],p,2*p[-1:]-p[-2:-1]])
    out=[]
    for i in range(1,len(q)-2):
        a,b,c,d=q[i-1],q[i],q[i+1],q[i+2];t0=0;t1=t0+max(np.linalg.norm(b-a),1e-6)**alpha;t2=t1+max(np.linalg.norm(c-b),1e-6)**alpha;t3=t2+max(np.linalg.norm(d-c),1e-6)**alpha
        t=np.linspace(t1,t2,24,endpoint=False)[:,None];A1=(t1-t)/(t1-t0)*a+(t-t0)/(t1-t0)*b;A2=(t2-t)/(t2-t1)*b+(t-t1)/(t2-t1)*c;A3=(t3-t)/(t3-t2)*c+(t-t2)/(t3-t2)*d
        B1=(t2-t)/(t2-t0)*A1+(t-t0)/(t2-t0)*A2;B2=(t3-t)/(t3-t1)*A2+(t-t1)/(t3-t1)*A3;out.append((t2-t)/(t2-t1)*B1+(t-t1)/(t2-t1)*B2)
    c=np.concatenate(out+[q[-2:-1]]);return resample(c,n,closed)
def resample(c,n,closed=False):
    c=np.asarray(c,float)
    if closed and np.linalg.norm(c[0]-c[-1])>1e-6:c=np.concatenate([c,c[:1]])
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);s=np.linspace(0,L[-1],n+1 if closed else n)
    r=np.stack([np.interp(s,L,c[:,k]) for k in range(c.shape[1])],1);return r[:-1] if closed else r
def circle(r,n,c=(0,0),a0=0):a=np.linspace(0,2*np.pi,n,endpoint=False)+a0;return np.stack([c[0]+r*np.cos(a),c[1]+r*np.sin(a)],1)
def rrect(w,h,r,step=15,c=(0,0)):
    w/=2;h/=2;return fillet([(-w,-h),(w,-h),(w,h),(-w,h)],r,step,True)+np.asarray(c,float)
def superell(a,b,e,n):
    t=np.linspace(0,2*np.pi,n,endpoint=False);c,s=np.cos(t),np.sin(t);return np.stack([a*np.sign(c)*np.abs(c)**(2/e),b*np.sign(s)*np.abs(s)**(2/e)],1)
def area2(p):x,y=p[:,0],p[:,1];return .5*np.sum(x*np.roll(y,-1)-np.roll(x,-1)*y)
def ccw(p):p=np.asarray(p,float);return p if area2(p)>0 else p[::-1]
def inset(p,d):
    """Kontur (CCW) um d nach innen versetzen, Gehrung je Punkt (fuer kleine d)"""
    a=np.roll(p,1,0);b=np.roll(p,-1,0);e1=p-a;e2=b-p;e1/=np.linalg.norm(e1,axis=1,keepdims=True)+1e-12;e2/=np.linalg.norm(e2,axis=1,keepdims=True)+1e-12
    n1=np.stack([-e1[:,1],e1[:,0]],1);n2=np.stack([-e2[:,1],e2[:,0]],1);m=n1+n2;m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-12;c=np.clip(np.sum(m*n1,1),.35,1);return p+m*(d/c)[:,None]

# ---------------------------------------------------------------- Flaechen
def grid(Q,cu=False,cv=False,uv=None):
    """Punktgitter (nu,nv,3) -> Geo. cu/cv = geschlossen. Normale = du x dv"""
    nu,nv=Q.shape[:2];iu=np.arange(nu if cu else nu-1);iv=np.arange(nv if cv else nv-1);I,J=np.meshgrid(iu,iv,indexing='ij');I=I.ravel();J=J.ravel();I1=(I+1)%nu;J1=(J+1)%nv
    a=I*nv+J;b=I1*nv+J;c=I1*nv+J1;d=I*nv+J1;T=np.concatenate([np.stack([a,b,c],1),np.stack([a,c,d],1)])
    if uv is None:
        Lu=np.linalg.norm(np.diff(np.concatenate([Q,Q[:1]]) if cu else Q,axis=0),axis=2).mean(1);Lv=np.linalg.norm(np.diff(np.concatenate([Q,Q[:,:1]],1) if cv else Q,axis=1),axis=2)
        Lv=np.median(Lv,0);U=np.concatenate([[0],np.cumsum(Lu)])/TILE;W=np.concatenate([[0],np.cumsum(Lv)])/TILE
    else:U,W=uv
    e=lambda i,j:np.stack([U[i],W[j]],1)
    UV=np.concatenate([np.stack([e(I,J),e(I+1,J),e(I+1,J+1)],1),np.stack([e(I,J),e(I+1,J+1),e(I,J+1)],1)]);return clean(Geo(Q.reshape(-1,3),T,UV))
def clean(g,tol=1e-4):
    k=np.round(g.V/tol).astype(np.int64);_,i,inv=np.unique(k,axis=0,return_index=True,return_inverse=True);T=inv.ravel()[g.T];ok=(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,2]!=T[:,0])
    V=g.V[i];Q=V[T];ar=np.linalg.norm(np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]),axis=1);ok&=ar>1e-7
    return Geo(V,T[ok],None if g.UV is None else g.UV[ok],None if g.N is None else g.N[ok])
def tri2(p,holes=()):
    ps=[np.asarray(p,float)]+[np.asarray(h,float) for h in holes];V=np.concatenate(ps);e=np.cumsum([len(q) for q in ps]).astype(np.uint32);return V,earcut.triangulate_float64(V,e).reshape(-1,3).astype(np.int64)
def cap(p,h,up=True,holes=()):
    V,T=tri2(p,holes);
    if len(T):
        a,b,c=V[T[0,0]],V[T[0,1]],V[T[0,2]]
        s=np.sum([(V[t[1]][0]-V[t[0]][0])*(V[t[2]][1]-V[t[0]][1])-(V[t[1]][1]-V[t[0]][1])*(V[t[2]][0]-V[t[0]][0]) for t in T[:50]])
        if (s>0)!=up:T=T[:,::-1]
    return Geo(np.concatenate([V,np.full((len(V),1),h)],1),T)
def laengs(p,ab=70.,st=55.):
    """lange Profilstuecke unterteilen, damit bake_ao Zwischenpunkte hat (sonst zieht sich die Verschattung der Enden ueber das ganze Rohr)"""
    D=np.linalg.norm(np.diff(p,axis=0),axis=1);D=np.where(np.abs(np.diff(p[:,1]))>ab,D,0)
    if not len(D) or D.max()<=ab:return p
    t=np.concatenate([np.linspace(i,i+1,math.ceil(q/st),endpoint=False) if q>ab else [i] for i,q in enumerate(D)]+[[len(D)]]);z=np.arange(len(p));return np.stack([np.interp(t,z,p[:,k]) for k in range(p.shape[1])],1)
def rev(prof,n=48,a0=0,a1=360,closed_prof=False):
    """Rotationskoerper um lokale Z-Achse. prof = [(r,h)...]; aussen liegt links der Laufrichtung (h steigend = Normale nach aussen)"""
    p=laengs(np.asarray(prof,float));full=abs(a1-a0)>=359.99;n=nauto(p[:,0].max(),n) if full else n;a=np.linspace(rad(a0),rad(a1),n,endpoint=False) if full else np.linspace(rad(a0),rad(a1),n+1)
    Q=np.stack([np.cos(a)[:,None]*p[None,:,0],np.sin(a)[:,None]*p[None,:,0],np.repeat(p[None,:,1],len(a),0)],2);R=p[:,0].max();q=np.concatenate([p,p[:1]]) if closed_prof else p
    U=np.arange(len(a)+1)*(rad(a1-a0)/n)*R/TILE;W=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))])/TILE;return grid(Q,full,closed_prof,(U,W))
def lathe(prof,n=48,r=.6,step=None,**k):
    """rev mit gerundeten Profilkanten"""
    if step is None:step=95 if np.ndim(r)==0 and r<=.8 else 48
    return rev(fillet(prof,r,step,k.get('closed_prof',False)),n,**k)
def frames(p,up=None):
    d=np.gradient(p,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-12;X=np.empty_like(p);Y=np.empty_like(p)
    if up is not None:
        for i in range(len(p)):X[i]=unit(np.cross(d[i],up));Y[i]=np.cross(X[i],d[i])
        return d,X,Y
    u=V3([0,0,1.]) if abs(d[0][2])<.9 else V3([0,1.,0]);x=unit(np.cross(d[0],u))
    for i in range(len(p)):x=unit(x-d[i]*np.dot(x,d[i]));X[i]=x;Y[i]=np.cross(x,d[i])
    return d,X,Y
def sweep(path,sec,closed=False,caps=True,up=None,scale=None):
    """Profil sec (k,2) entlang path. Profilachsen: X = d x up, Y = up-aehnlich"""
    p=np.asarray(path,float);d,X,Y=frames(p,up);s=np.asarray(sec,float);s=ccw(s);sc=np.ones((len(p),2)) if scale is None else np.asarray(scale,float)
    if sc.ndim==1:sc=np.stack([sc,sc],1)
    Q=p[:,None]+X[:,None]*(s[None,:,0:1]*sc[:,None,0:1])+Y[:,None]*(s[None,:,1:2]*sc[:,None,1:2]);g=grid(Q,closed,True)
    if closed or not caps:return g
    a=cap(s*sc[0],0,False);b=cap(s*sc[-1],0,True);R0=np.stack([X[0],Y[0],d[0]],1);R1=np.stack([X[-1],Y[-1],d[-1]],1)
    # X x Y = -d -> Orientierung drehen
    if np.dot(np.cross(X[0],Y[0]),d[0])<0:a=a.flip();b=b.flip()
    return clean(join([g,a.xf(R0,p[0]),b.xf(R1,p[-1])]))
def tube(pts,r,n=16,fil=0,caps='flat',step=12,bev=.6,sp=0,exakt=False):
    """Rohr entlang Polylinie; fil = Biegeradius, sp>0 = Spline mit sp Punkten; r Zahl oder Liste (je Punkt nach Verrundung interpoliert)"""
    p=spline(pts,sp) if sp else fillet(pts,fil,step)
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))]);L/=L[-1]
    if exakt and len(r)==len(p):R=np.asarray(r,float)          # Radius je Bahnpunkt, keine Zwischenringe
    elif np.ndim(r)>0:
        r=np.asarray(r,float);R=np.interp(L,r[:,0],r[:,1]) if r.ndim==2 else np.interp(L,np.linspace(0,1,len(r)),r)
        if r.ndim==2:   # Zwischenpunkte an den Radiuswechseln einfuegen
            t=np.unique(np.round(np.concatenate([L,r[:,0]]),6));p=np.stack([np.interp(t,L,p[:,k]) for k in range(3)],1);R=np.interp(t,r[:,0],r[:,1])
    else:R=np.full(len(p),float(r))
    if R.max()>=1.2:                                           # lange gerade Stuecke unterteilen: sonst liegt die Verschattung nur an den Enden und zieht sich ueber das ganze Rohr
        D=np.linalg.norm(np.diff(p,axis=0),axis=1)
        if len(D) and D.max()>70:
            t=np.concatenate([np.linspace(i,i+1,max(1,math.ceil(q/(55 if R.max()>=5 else 70))),endpoint=False) if q>70 else [i] for i,q in enumerate(D)]+[[len(D)]]);z=np.arange(len(p));p=np.stack([np.interp(t,z,p[:,k]) for k in range(3)],1);R=np.interp(t,z,R)
    n=nauto(R.max(),n);d,X,Y=frames(p);a=np.linspace(0,2*np.pi,n,endpoint=False);C=np.cos(a)[None,:,None];S=np.sin(a)[None,:,None];rows=[(p,R,d,X,Y)]
    def endrows(i,sg):
        o=[]
        if caps=='round':
            for k in range(1,4):t=k/3*math.pi/2;o.append((p[i]+sg*d[i]*R[i]*math.sin(t),R[i]*math.cos(t),i))
        elif caps=='flat':
            b=min(bev,R[i]*.4);o=[(p[i]+sg*d[i]*b,R[i]-b,i),(p[i]+sg*d[i]*b,0,i)]
        return o
    A=[] if not caps else endrows(0,-1)[::-1];B=[] if not caps else endrows(len(p)-1,1)
    pp=V3([q[0] for q in A]+list(p)+[q[0] for q in B]);rr=V3([q[1] for q in A]+list(R)+[q[1] for q in B]);ix=[0]*len(A)+list(range(len(p)))+[len(p)-1]*len(B)
    Q=pp[:,None]+(X[ix][:,None]*C+Y[ix][:,None]*S)*rr[:,None,None]
    U=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(pp,axis=0),axis=1)+np.abs(np.diff(rr))*.5)])/TILE;W=np.arange(n+1)/n*2*np.pi*R.max()/TILE;return grid(Q,False,True,(U,W))
def ext(outline,h0,h1,bev=1.0,holes=(),k=1,bot=True,bevb=None,glatt=()):
    """2D-Kontur extrudieren, Kanten oben/unten gerundet. glatt = Loecher ohne Fase (viele kleine Bohrungen: ein Drittel der Dreiecke)"""
    o=ccw(outline);H=[ccw(h) for h in holes];Hg=[ccw(h) for h in glatt];bb=bev if bevb is None else bevb;gs=[]
    def ring(d):return inset(o,d),[inset(h,-d) for h in H]+Hg
    lv=[]
    if bot:
        for j in range(k+1):t=j/k*math.pi/2;lv.append((bb*(1-math.sin(t)),h0+bb*(1-math.cos(t))))
    else:lv.append((0,h0))
    if bev>0:
        for j in range(k+1):t=j/k*math.pi/2;lv.append((bev*(1-math.cos(t)),h1-bev*(1-math.sin(t))))
    else:lv.append((0,h1))
    if bb<=0 and bot:lv=[(0,h0)]+lv[k+1:]
    lv=[l for i,l in enumerate(lv) if i==0 or abs(l[0]-lv[i-1][0])+abs(l[1]-lv[i-1][1])>1e-6]
    R=[ring(d) for d,_ in lv]
    for c in range(1+len(H)):
        rows=[r[0] if c==0 else r[1][c-1] for r in R];Q=np.stack([np.concatenate([q,np.full((len(q),1),h)],1) for q,(_,h) in zip(rows,lv)],1);g=grid(Q,True,False);gs.append(g if c==0 else g.flip())
    for h in Hg:gs.append(grid(np.stack([np.c_[h,np.full(len(h),lv[0][1])],np.c_[h,np.full(len(h),lv[-1][1])]],1),True,False).flip())
    if bot:gs.append(cap(R[0][0],lv[0][1],False,R[0][1]))
    gs.append(cap(R[-1][0],lv[-1][1],True,R[-1][1]));return clean(join(gs))
def cover(outline,prof,dome=0,bottom=False):
    """Gewoelbter Deckel: prof = [(Einzug,Hoehe)...]; dome = zusaetzliche Kuppe der Innenflaeche"""
    o=ccw(outline);R=[inset(o,d) if d else o for d,_ in prof];Q=np.stack([np.concatenate([q,np.full((len(q),1),h)],1) for q,(_,h) in zip(R,prof)],1);gs=[grid(Q,True,False)];h=prof[-1][1];q=R[-1]
    if dome:
        c=q.mean(0);m=6;rows=[np.concatenate([c+(q-c)*s,np.full((len(q),1),h+dome*(1-s*s))],1) for s in np.linspace(1,0,m+1)];gs.append(grid(np.stack(rows,1),True,False))
    else:gs.append(cap(q,h,True))
    if bottom:gs.append(cap(R[0],prof[0][1],False))
    return clean(join(gs))
def loft(rings,closed=True,caps=(True,True)):
    """Ringe (n,k,3) verbinden; Ringe gegen den Uhrzeigersinn gesehen entlang Laufrichtung"""
    Q=np.asarray(rings,float);g=grid(Q,False,closed).flip();gs=[g]
    for i,c in((0,caps[0]),(-1,caps[1])):
        if not c:continue
        r=Q[i];m=r.mean(0);k=len(r);V=np.concatenate([r,m[None]]);T=np.stack([np.arange(k),(np.arange(k)+1)%k,np.full(k,k)],1);gs.append(Geo(V,T if i else T[:,::-1]))
    return clean(join(gs))
def spring(p0,p1,R,r,turns,n=8,per=20,flat=1.0):
    per=min(per,18);n=min(n,6)
    if 1:pass
    """Schraubenfeder von p0 nach p1, angelegte Endwindungen"""
    p0=np.asarray(p0,float);p1=np.asarray(p1,float);L=np.linalg.norm(p1-p0);M=aim(p1-p0);k=int(turns*per)+1;t=np.linspace(0,1,k);a=t*turns*2*np.pi
    e=1.0/turns;f=np.where(t<e,.5*t*t/e*1.0,np.where(t>1-e,1-.5*(1-t)**2/e-(e),t-.5*e));f=(f-f[0])/(f[-1]-f[0]);h=r+(L-2*r)*f
    c=np.stack([R*np.cos(a),R*np.sin(a),h],1);return tube(c,r,n,caps='flat').xf(M,p0)

# ---------------------------------------------------------------- Kleinteile
def hexa(w,h,ch=.7,hole=0,beide=False):
    """Sechskant mit gedrehter Kegelfase: Ecken sind abgerundet wie an einer echten Schraube (ch<=0: glattes Prisma). beide = Fase auch unten (Mutter)"""
    a=w/2/math.cos(math.pi/6);n=np.arange(12);r=np.where(n%2==0,a,w/2);c,s=np.cos(n*math.pi/6),np.sin(n*math.pi/6)
    if ch<=0:o=np.stack([a*np.cos(np.arange(6)*math.pi/3),a*np.sin(np.arange(6)*math.pi/3)],1);return ext(o,0,h,0,k=1,bot=False)
    k=min((a-w/2)*.62+.16*ch,h*.3);kk=.12*ch;rs=lambda R,z:np.stack([R*c,R*s,np.broadcast_to(z,(12,)).astype(float)],1);eck=np.where(n%2==0,1.,0.)
    L=[rs(r*(.985 if beide else 1),0. if not beide else eck*k+(1-eck)*kk)]
    if beide:L=[rs(np.full(12,w/2*.955),0.)]+L
    L+=[rs(r,h-eck*k-(1-eck)*kk),rs(np.full(12,w/2*.955),h)];return clean(join([grid(np.stack(L,1),True,False),cap(np.stack([w/2*.955*c,w/2*.955*s],1),h,True)]))
_drall=[0]
def zufallswinkel():
    """jede Schraube steht anders: goldener Winkel, je Aufruf weiter"""
    _drall[0]+=1;return (_drall[0]*137.508)%360.
def gewinde(d,l,n=8):
    """Gewindeende: Rillen statt glattem Zapfen, Kuppe oben; Achse +z ab 0"""
    g=max(1,min(2,int(l/(d*.17)+.3)));st=l/g;pr=[]
    for i in range(g):pr+=[(d*.5,i*st+st*.12),(d*.5,i*st+st*.45),(d*.435,i*st+st*.72),(d*.435,i*st+st*.9)]
    return rev([(d*.45,0)]+pr+[(d*.40,l+d*.03),(0,l+d*.06)],n)
def bolt(d=6,head=None,k=None,washer=True,shaft=0,typ='hex',dreh=None,ueber=None,m='schraube',ms=None):
    """Schraubenkopf auf z=0, Achse +Z. typ hex|slot|inbus|mutter. dreh = Verdrehung in Grad (None: jede anders), ueber = Gewindeueberstand der Mutter in mm, m/ms = Material Kopf/Scheibe"""
    head=head or d*1.67;k=k or d*.68;p=P();z=0;ms=ms or m
    if washer:
        r=max(d*1.02,head*.60);t=max(.8,d*.16);p.add(rev([(r,0),(r*.985,t),(d*.5,t)],12),ms);z=t
    q=P()
    if typ in('hex','mutter'):
        q.add(hexa(head,k,1.0,beide=typ=='mutter').xf(t=(0,0,z)),m)
        if typ=='mutter':q.add(gewinde(d,d*.34 if ueber is None else ueber).xf(t=(0,0,z+k-.2)),m)
        elif k>3:q.add(rev([(head*.30,z+k-.01),(head*.27,z+k+.28),(0,z+k+.3)],10),m)                                      # Praegung auf dem Kopf (Guetezeichen als flacher Teller)
    elif typ=='slot':
        r=head*.5;w=max(.9,d*.17);dp=k*.45;th=math.asin(w/2/r);wo=k*.16
        for s in(0,math.pi):
            a=np.linspace(th,math.pi-th,9)+s;o=np.stack([r*np.cos(a),r*np.sin(a)],1);b=o*.80;b[:,1]=np.where(s==0,np.maximum(b[:,1],w/2),np.minimum(b[:,1],-w/2))
            q.add(clean(join([grid(np.stack([np.c_[o,np.full(9,z+k-dp)],np.c_[o,np.full(9,z+k-wo*1.6)],np.c_[o*[.985,.985],np.full(9,z+k-wo*.8)],np.c_[b,np.full(9,z+k)]],1),True,False),cap(b,z+k,True)])),m)   # Linsenkopf, Kanten gebrochen
        q.add(rev([(r*.985,z),(r,z+k*.12),(r,z+k-dp+.01),(0,z+k-dp+.01)],16),m)
    else:
        r=head*.5;hx=np.stack([d*.45*np.cos(np.arange(6)*math.pi/3),d*.45*np.sin(np.arange(6)*math.pi/3)],1);q.add(ext(circle(r,16),z,z+k,.5,[hx],k=1,bot=False),m);q.add(cap(hx,z+k*.4),'schwarz')
    if shaft:q.add(rev([(d/2,-shaft),(d/2,0)],14),m)
    p+=q.xf(rotm((0,0,1),zufallswinkel() if dreh is None else dreh))
    if 'schraube' in(m,ms):b=.86*((_drall[0]*.6180339+.13)%1.)**1.3;p=P(*[(g,w,b if w=='schraube' and x is None else x) for g,w,x in p.it])                  # Zustand je Schraube: 45 % blank, 40 % matt grau, 15 % rostig
    return p
def at(p,pos,d,up=(0,0,1)):return p.xf(aim(d,up),pos)

# ---------------------------------------------------------------- Schrift (fontTools -> Polygone)
_fonts={}
def text_polys(s,font,size,spacing=0,seg=5):
    """Liste (Aussenkontur, [Loecher]) in mm, Grundlinie y=0, links x=0. Rueckgabe zusaetzlich Breite"""
    from fontTools.ttLib import TTFont
    from fontTools.pens.recordingPen import DecomposingRecordingPen
    from shapely.geometry import Polygon
    from shapely.ops import unary_union
    if font not in _fonts:_fonts[font]=TTFont(font,fontNumber=0)
    f=_fonts[font];gs=f.getGlyphSet();cm=f.getBestCmap();k=size/f['head'].unitsPerEm;x=0;out=[]
    for ch in s:
        gn=cm.get(ord(ch),'.notdef');pen=DecomposingRecordingPen(gs);gs[gn].draw(pen);cur=[];cs=[]
        for op,a in pen.value:
            if op=='moveTo':cur=[a[0]]
            elif op=='lineTo':cur.append(a[0])
            elif op=='qCurveTo':
                q=[cur[-1]]+list(a);
                for i in range(1,len(q)-1):
                    p0=cur[-1];c=q[i];e=q[i+1] if i==len(q)-2 else ((q[i][0]+q[i+1][0])/2,(q[i][1]+q[i+1][1])/2)
                    for t in np.linspace(0,1,seg+1)[1:]:cur.append(((1-t)**2*p0[0]+2*t*(1-t)*c[0]+t*t*e[0],(1-t)**2*p0[1]+2*t*(1-t)*c[1]+t*t*e[1]))
            elif op=='curveTo':
                p0=cur[-1];c1,c2,e=a
                for t in np.linspace(0,1,seg+1)[1:]:u=1-t;cur.append((u**3*p0[0]+3*u*u*t*c1[0]+3*u*t*t*c2[0]+t**3*e[0],u**3*p0[1]+3*u*u*t*c1[1]+3*u*t*t*c2[1]+t**3*e[1]))
            elif op in('closePath','endPath'):
                if len(cur)>2:cs.append(V3(cur)*k+[x,0])
        pol=None
        for c in sorted(cs,key=lambda c:-abs(area2(c))):
            q=Polygon(c).buffer(0);pol=q if pol is None else pol.symmetric_difference(q)
        if pol is not None:
            for g in(pol.geoms if hasattr(pol,'geoms') else [pol]):
                if g.area>.001:out.append((V3(g.exterior.coords)[:-1],[V3(i.coords)[:-1] for i in g.interiors]))
        x+=gs[gn].width*k+spacing
    return out,x-spacing
def text_geo(s,font,size,depth,spacing=0,bev=.15,center=True,warp=None,seg=4):
    ps,w=text_polys(s,font,size,spacing,seg);gs=[]
    for o,h in ps:
        g=ext(o,0,depth,bev,h,k=1,bot=False);gs.append(g)
    g=join(gs)
    if center:g=g.xf(t=(-w/2,-size*.36,0))
    if warp:g=Geo(warp(g.V),g.T,g.UV)
    return g

# ---------------------------------------------------------------- Boolesche Operationen (manifold)
def _man(g):
    import manifold3d as m
    g=clean(Geo(g.V,g.T),1e-4);return m.Manifold(m.Mesh(np.asarray(g.V,np.float32),np.asarray(g.T,np.uint32)))
def bsub(a,*bs):
    M=_man(a)
    for b in bs:M=M-_man(b)
    r=M.to_mesh();return clean(Geo(np.asarray(r.vert_properties,float)[:,:3],np.asarray(r.tri_verts,np.int64)),1e-3)

# ---------------------------------------------------------------- SDF-Guss
def smin(a,b,k):h=np.clip(.5+.5*(b-a)/k,0,1);return b*(1-h)+a*h-k*h*(1-h)
def smax(a,b,k):return -smin(-a,-b,k)
def s_box(x,y,z,c,h,r=0):
    qx=np.abs(x-c[0])-h[0]+r;qy=np.abs(y-c[1])-h[1]+r;qz=np.abs(z-c[2])-h[2]+r;return np.sqrt(np.maximum(qx,0)**2+np.maximum(qy,0)**2+np.maximum(qz,0)**2)+np.minimum(np.maximum(qx,np.maximum(qy,qz)),0)-r
def s_cap(x,y,z,a,b,ra,rb=None):
    rb=ra if rb is None else rb;a=np.asarray(a,float);d=np.asarray(b,float)-a;t=np.clip(((x-a[0])*d[0]+(y-a[1])*d[1]+(z-a[2])*d[2])/np.dot(d,d),0,1);return np.sqrt((x-a[0]-d[0]*t)**2+(y-a[1]-d[1]*t)**2+(z-a[2]-d[2]*t)**2)-(ra+(rb-ra)*t)
def s_cyl(x,y,z,a,b,r,e=1.0):
    """Zylinder a->b mit Kantenradius e"""
    a=np.asarray(a,float);b=np.asarray(b,float);L=np.linalg.norm(b-a);d=(b-a)/L;h=(x-a[0])*d[0]+(y-a[1])*d[1]+(z-a[2])*d[2];q=np.sqrt(np.maximum((x-a[0]-d[0]*h)**2+(y-a[1]-d[1]*h)**2+(z-a[2]-d[2]*h)**2,0));u=q-r+e;v=np.abs(h-L/2)-L/2+e
    return np.sqrt(np.maximum(u,0)**2+np.maximum(v,0)**2)+np.minimum(np.maximum(u,v),0)-e
def s_poly(u,v,pts):
    """2D-Abstand zu Polygon (negativ innen), u,v beliebig rundsendbar"""
    p=np.asarray(pts,float);u,v=np.broadcast_arrays(u,v);d=np.full(u.shape,1e18);s=np.ones(u.shape);n=len(p)
    for i in range(n):
        a=p[i];b=p[i-1];ex,ey=b-a;wx=u-a[0];wy=v-a[1];t=np.clip((wx*ex+wy*ey)/(ex*ex+ey*ey+1e-12),0,1);d=np.minimum(d,(wx-ex*t)**2+(wy-ey*t)**2)
        c1=v>=a[1];c2=v<b[1];c3=ex*wy>ey*wx;f=(c1&c2&c3)|(~c1&~c2&~c3);s=np.where(f,-s,s)
    return s*np.sqrt(d)
def s_ext(d2,w,w0,w1,e=1.5):
    """2D-Abstand d2 zu Platte w0..w1 mit Kantenradius e"""
    a=d2+e;b=np.abs(w-(w0+w1)/2)-(w1-w0)/2+e;return np.sqrt(np.maximum(a,0)**2+np.maximum(b,0)**2)+np.minimum(np.maximum(a,b),0)-e
SPAR=.67                                                                          # Anteil der angefragten Dreiecke bei SDF-Teilen (Punkte und Normalen liegen genau auf der Flaeche, der Unterschied ist erst aus wenigen cm zu sehen)
def _kanten_teilen(V,T,L):
    """Kanten laenger als L halbieren, je Dreieck zuerst die laengste (luecken- und T-Stoss-frei)"""
    E=np.sort(np.stack([T,np.roll(T,-1,1)],2).reshape(-1,2),1);U,inv=np.unique(E,axis=0,return_inverse=True);inv=np.asarray(inv).reshape(-1,3);le=np.linalg.norm(V[U[:,0]]-V[U[:,1]],axis=1);erst=np.zeros(len(U),bool);erst[inv[np.arange(len(T)),le[inv].argmax(1)]]=True;lang=(le>L)&erst
    if not lang.any():return V,T,False
    nr=np.full(len(U),-1);nr[lang]=len(V)+np.arange(lang.sum());W=np.concatenate([V,(V[U[lang,0]]+V[U[lang,1]])/2]);M=nr[inv];z=(M>=0).sum(1);out=[T[z==0]]
    for k in range(3):
        a,b,c=(T[:,(k+i)%3] for i in range(3));m0,m1,m2=(M[:,(k+i)%3] for i in range(3))
        s=(z==1)&(m0>=0);out+=[np.stack([a,m0,c],1)[s],np.stack([m0,b,c],1)[s]]
        s=(z==2)&(m2<0);out+=[np.stack([m0,b,m1],1)[s],np.stack([a,m0,m1],1)[s],np.stack([a,m1,c],1)[s]]
    s=z==3;a,b,c=T[s].T;x,y,w=M[s].T;out+=[np.stack(q,1) for q in((a,x,w),(x,b,y),(w,y,c),(x,y,w))];return W,np.concatenate(out),True
def sdf_geo(fn,lo,hi,h=2.0,tris=None,keep=None,kante=None):
    """fn(x,y,z)->Abstand; Marching Cubes, Punkte exakt auf die Flaeche ziehen, ausduennen, Normalen aus dem Gradienten. kante = laengste erlaubte Kante in mm (grosse Gussflaechen: sonst zieht sich die Verschattung ueber lange Dreiecke)"""
    from skimage.measure import marching_cubes
    ax=[np.arange(lo[i]-h,hi[i]+2*h,h) for i in range(3)];F=np.broadcast_to(fn(ax[0][:,None,None],ax[1][None,:,None],ax[2][None,None,:]),tuple(len(a) for a in ax)).astype(np.float32)
    V,T,_,_=marching_cubes(F,0.0,spacing=(h,h,h));V=V+[a[0] for a in ax];del F
    def gradf(V,e=.25):
        g=np.stack([fn(V[:,0]+e*(i==0),V[:,1]+e*(i==1),V[:,2]+e*(i==2))-fn(V[:,0]-e*(i==0),V[:,1]-e*(i==1),V[:,2]-e*(i==2)) for i in range(3)],1);return g/(np.linalg.norm(g,axis=1,keepdims=True)+1e-9)
    def proj(V,k):
        for _ in range(k):V=V-gradf(V)*np.clip(fn(V[:,0],V[:,1],V[:,2]),-h,h)[:,None]
        return V
    V=proj(V,2)
    tris=tris and max(260,int(tris*SPAR))
    if tris and len(T)>tris:
        import fast_simplification as fs
        V,T=fs.simplify(np.asarray(V,np.float32),np.asarray(T,np.int32),target_count=int(tris),agg=6);V=proj(np.asarray(V,float),2);T=T.astype(np.int64)
    if kante:
        for _ in range(7):
            V,T,n_=_kanten_teilen(V,T,kante)
            if not n_:break
        V=proj(V,2)
    n=gradf(V);Q=V[T];fnm=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0])
    if np.mean(np.sum(fnm*n[T].mean(1),1))<0:T=T[:,::-1]
    g=clean(Geo(V,T,None,n[T]));
    # Normalen, die stark von der Flaeche abweichen (scharfe Kanten) auf Flaechennormale ziehen
    Q=g.V[g.T];f=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);f/=np.linalg.norm(f,axis=1,keepdims=True)+1e-12;c=np.sum(g.N*f[:,None],2);bad=c<.35;g.N[bad]=np.repeat(f[:,None],3,1)[bad];return g

# ---------------------------------------------------------------- Normalen / Zusammenbau
def finish(g,ang=38):
    """-> dict V,N,UV,T mit aufgetrennten Ecken"""
    g=clean(g);T=g.T;m=len(T);UV=g.UV if g.UV is not None else boxuv(g);Q=g.V[T];fn=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);ar=np.linalg.norm(fn,axis=1,keepdims=True);f=fn/(ar+1e-15)
    e0=T.ravel();e1=np.roll(T,-1,1).ravel();c0=np.arange(3*m);c1=(np.arange(3*m)//3)*3+(np.arange(3*m)+1)%3
    lo=np.minimum(e0,e1);hi=np.maximum(e0,e1);key=lo*len(g.V)+hi;o=np.argsort(key,kind='stable');k=key[o];same=np.flatnonzero(k[1:]==k[:-1]);a=o[same];b=o[same+1]
    ok=np.sum(f[a//3]*f[b//3],1)>math.cos(rad(ang));a=a[ok];b=b[ok];sd=e0[a]==e0[b]
    # Ecke am gleichen Punkt verbinden
    A=np.concatenate([c0[a],c1[a]]);B=np.concatenate([np.where(sd,c0[b],c1[b]),np.where(sd,c1[b],c0[b])])
    _,lab=connected_components(coo_matrix((np.ones(len(A)),(A,B)),shape=(3*m,3*m)),directed=False)
    # Winkelgewicht * Flaeche
    w=[]
    for i in range(3):
        u=Q[:,(i+1)%3]-Q[:,i];v=Q[:,(i+2)%3]-Q[:,i];c=np.sum(u*v,1)/(np.linalg.norm(u,axis=1)*np.linalg.norm(v,axis=1)+1e-12);w.append(np.arccos(np.clip(c,-1,1)))
    W=np.stack(w,1).ravel()[:,None]*np.repeat(ar,3,0)**.75;acc=np.zeros((lab.max()+1,3));np.add.at(acc,lab,np.repeat(f,3,0)*W);N=acc[lab];N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-15
    if g.N is not None:gn=g.N.reshape(-1,3);h=~np.isnan(gn[:,0]);N=np.where(h[:,None],gn,N)
    uv=UV.reshape(-1,2);vi=T.ravel();K=np.concatenate([vi[:,None],np.round(N*400).astype(np.int64),np.round(uv*4000).astype(np.int64)],1);_,idx,inv=np.unique(K,axis=0,return_index=True,return_inverse=True)
    return dict(V=g.V[vi[idx]],N=N[idx],UV=uv[idx],T=inv.ravel().reshape(-1,3))

class Node:
    """Knoten; Geometrie wird in Fahrzeugkoordinaten (mm) hinzugefuegt, Ursprung/Drehung hier hinterlegt"""
    def __init__(s,name,parent=None,o=(0,0,0),R=None,ang=38,group=None):s.name=name;s.parent=parent;s.o=np.asarray(o,float);s.R=np.eye(3) if R is None else np.asarray(R,float);s.p=P();s.ang=ang;s.surf=[];s.uv2=None
    def add(s,p,mat=None,b=None):
        if isinstance(p,P):s.p+=p
        else:s.p.add(p,mat,b)
        return s
    def build(s):
        """je Material eine Flaeche"""
        by={}
        for g,m,b in s.p.it:by.setdefault(m,[]).append((g,b))
        s.surf=[]
        for m,l in by.items():
            parts=[]
            for g,b in l:
                if len(g.T)==0 or len(clean(g).T)==0:print('LEER',s.name,m,g.V.min(0) if len(g.V) else '',g.V.max(0) if len(g.V) else '');continue
                d=finish(g,s.ang);n=len(d['V']);f2=None;zu=[0,0]
                if isinstance(b,dict):f2=b.get('uv2');zu=[b.get('abrieb') or 0,b.get('oel') or 0];b=b.get('b')
                d['ZU']=None if zu==[0,0] else np.stack([np.broadcast_to(np.asarray(q(d['V'],d['N']) if callable(q) else q,float),(n,)) for q in zu],1).clip(-1,1)
                d['B']=np.zeros(n) if b is None else (np.asarray(b(d['V']),float) if callable(b) else np.full(n,float(b)));d['UV2']=f2(d['V'],d['N']) if f2 else None;parts.append(d)
            if not parts:continue
            o=np.cumsum([0]+[len(d['V']) for d in parts]);D={k:np.concatenate([d[k] for d in parts]) for k in('V','N','UV','B')};D['T']=np.concatenate([d['T']+o[i] for i,d in enumerate(parts)]);D['mat']=m
            if m in UV2MATS or any(d['UV2'] is not None for d in parts):D['UV2']=np.concatenate([d['UV2'] if d['UV2'] is not None else np.full((len(d['V']),2),.9985) for d in parts])
            if any(d['ZU'] is not None for d in parts):D['ZU']=np.concatenate([d['ZU'] if d['ZU'] is not None else np.zeros((len(d['V']),2)) for d in parts])   # Abrieb, Oel -> TEXCOORD_2 -> CUSTOM0 (moped_zustand.gdshaderinc)
            s.surf.append(D)
        s.p=P();return s
    @property
    def tris(s):return sum(len(d['T']) for d in s.surf)

# ---------------------------------------------------------------- AO (Embree)
def bake_ao(targets,occluders,dist=220.,near=14.,rays=96,seed=1,ground=None):
    """targets/occluders: Listen von Node (build() vorher). Schreibt D['AO'] (weit) und D['CV'] (nah/Hohlkehlen) je Punkt."""
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    VV=[];TT=[];o=0
    for n in occluders:
        for d in n.surf:
            if d['mat'] in('glas','deko'):continue
            VV.append(d['V']);TT.append(d['T']+o);o+=len(d['V'])
    if ground is not None:s=4000.;VV.append(V3([[-s,-s,ground],[s,-s,ground],[s,s,ground],[-s,s,ground]]));TT.append(V3([[0,1,2],[0,2,3]])+o)
    F=np.concatenate(VV)[np.concatenate(TT)].astype(np.float32);sc=rs.EmbreeScene();TriangleMesh(sc,F);rng=np.random.default_rng(seed);FN=np.cross(F[:,1]-F[:,0],F[:,2]-F[:,0])
    # Rueckseiten naeher als 3 mm zaehlen nicht: Punkte unter aufgesetzten Teilen (Praegung, Niet, Schild) wuerden sonst schwarze Hoefe in die grossen Dreiecke daneben ziehen
    # Kosinus-Verteilung (Fibonacci)
    i=np.arange(rays)+.5;r=np.sqrt(i/rays);ph=i*2.399963;L=np.stack([r*np.cos(ph),r*np.sin(ph),np.sqrt(1-r*r)],1)
    for n in targets:
        for d in n.surf:
            V=d['V'];N=d['N'];m=len(V);t=np.where(np.abs(N[:,2:3])<.9,V3([[0,0,1.]]),V3([[1.,0,0]]));X=np.cross(t,N);X/=np.linalg.norm(X,axis=1,keepdims=True)+1e-9;Y=np.cross(N,X);far=np.zeros(m);nr=np.zeros(m);ro=rng.random(m)*2*np.pi;c,s=np.cos(ro)[:,None],np.sin(ro)[:,None];X,Y=X*c+Y*s,-X*s+Y*c
            O=(V+N*.6).astype(np.float32)
            for l in L:
                D=(X*l[0]+Y*l[1]+N*l[2]).astype(np.float32);q=sc.run(O,D,output=1);h=np.where(q['primID']<0,1e6,np.minimum(q['tfar'],1e6));k=(q['primID']>=0)&(h<3.);k[k]=np.sum(FN[q['primID'][k]]*D[k],1)>0;h=np.where(k,1e6,h);far+=np.clip(h/dist,0,1)**.6;nr+=np.clip(h/near,0,1)
            d['AO']=far/rays;d['CV']=nr/rays
    return targets

# ---------------------------------------------------------------- GLB
G2=V3([[1,0,0],[0,0,1],[0,-1,0]],float)     # (x,y,z)->(x,z,-y)
def quat(R):
    t=np.trace(R)
    if t>0:s=math.sqrt(t+1)*2;q=[(R[2,1]-R[1,2])/s,(R[0,2]-R[2,0])/s,(R[1,0]-R[0,1])/s,s/4]
    else:
        i=int(np.argmax(np.diag(R)));j=(i+1)%3;k=(i+2)%3;s=math.sqrt(1+R[i,i]-R[j,j]-R[k,k])*2;q=[0,0,0,(R[k,j]-R[j,k])/s];q[i]=s/4;q[j]=(R[j,i]+R[i,j])/s;q[k]=(R[k,i]+R[i,k])/s
    return [float(v) for v in q]
PAL=['chrom','motor','alu','stahl','schwarz','plastik','gummi','reifen','sitz','felge','feder','rot','keramik','messing','heiss','schlauch','spiegel','dekorw','nitro','dekor','dekor2','zeiger','glas2','gummi_flex','edelstahl','titan','hitzeband',
     'schraube','gelbzink','zinkguss','gabelalu','gefraest','rippen','grauguss','bruenier','kette','kasten','kabel','naht']   # Reihenfolge = PALETTE in bike_visual.gd (nur hinten anhaengen, moped_teil.gdshader: N)
def pack_pal(surf):
    """Alle Palettenmaterialien eines Knotens zu EINER Flaeche 'teil' verschmelzen (Palettennummer in COLOR.a) -> wenige Zeichenaufrufe"""
    A=[d for d in surf if d['mat'] in PAL];B=[d for d in surf if d['mat'] not in PAL]
    if not A:return B
    o=np.cumsum([0]+[len(d['V']) for d in A]);k={q:np.concatenate([d[q] for d in A]) for q in('V','N','UV','B')};k['T']=np.concatenate([d['T']+o[i] for i,d in enumerate(A)]);k['mat']='teil';k['ID']=np.concatenate([np.full(len(d['V']),PAL.index(d['mat'])) for d in A])
    for q in('AO','CV'):k[q]=np.concatenate([d.get(q,np.ones(len(d['V']))) for d in A])
    if any('ZU' in d for d in A):k['ZU']=np.concatenate([d['ZU'] if 'ZU' in d else np.zeros((len(d['V']),2)) for d in A])
    return [k]+B
def write_glb(path,nodes,mats,alias={}):
    """nodes: Liste Node (Eltern vor Kindern egal). mats: name->(rgba,metal,rough,emissive). Knotenachsen: lokale Y = Hoch-Achse des Knotens"""
    bufs=[];views=[];accs=[];off=0
    def push(a,target,ct,ty,mm=False,norm=False):
        nonlocal off
        b=a.tobytes();b+=b'\0'*(-len(b)%4);bufs.append(b);v=dict(buffer=0,byteOffset=off,byteLength=len(b));
        if target:v['target']=target
        views.append(v);off+=len(b);A=dict(bufferView=len(views)-1,componentType=ct,count=len(a) if a.ndim>1 else a.size,type=ty)
        if norm:A['normalized']=True
        if mm:A['min']=[float(x) for x in a.min(0)];A['max']=[float(x) for x in a.max(0)]
        accs.append(A);return len(accs)-1
    names=[n.name for n in nodes];assert len(set(names))==len(names),[x for x in names if names.count(x)>1]
    ix={n.name:i for i,n in enumerate(nodes)};used=[];J=[];M=[]
    # Weltmatrix je Knoten in glTF-Achsen: Ro = G2*R*G2^T
    W={n.name:(G2@n.R@G2.T,G2@n.o*.001) for n in nodes}
    for n in nodes:
        R,t=W[n.name]
        if n.parent:Rp,tp=W[n.parent];Rl=Rp.T@R;tl=Rp.T@(t-tp)
        else:Rl,tl=R,t
        d=dict(name=n.name);
        if np.linalg.norm(tl)>1e-7:d['translation']=[float(x) for x in tl]
        if np.linalg.norm(Rl-np.eye(3))>1e-6:d['rotation']=quat(Rl)
        ch=[ix[c.name] for c in nodes if c.parent==n.name]
        if ch:d['children']=ch
        if n.surf:
            pr=[]
            for D in pack_pal(n.surf):
                v=(((D['V']-n.o)@n.R)@G2.T*.001).astype(np.float32);nn=((D['N']@n.R)@G2.T).astype(np.float32);nn/=np.linalg.norm(nn,axis=1,keepdims=True)+1e-9;uv=D['UV'].astype(np.float32)
                col=np.stack([D.get('AO',np.ones(len(v))),D.get('CV',np.ones(len(v))),D['B'],D['ID']/255. if 'ID' in D else np.ones(len(v))],1);col=(np.clip(col,0,1)*255+.5).astype(np.uint8)
                at=dict(POSITION=push(v,34962,5126,'VEC3',True),NORMAL=push(nn,34962,5126,'VEC3'),TEXCOORD_0=push(uv,34962,5126,'VEC2'))
                if 'UV2' in D:at['TEXCOORD_1']=push(D['UV2'].astype(np.float32),34962,5126,'VEC2')
                if 'ZU' in D:at['TEXCOORD_2']=push(D['ZU'].astype(np.float32),34962,5126,'VEC2')
                at['COLOR_0']=push(col,34962,5121,'VEC4',norm=True)
                if D['mat'] not in used:used.append(D['mat'])
                pr.append(dict(attributes=at,indices=push(D['T'].astype(np.uint32).ravel(),34963,5125,'SCALAR'),material=used.index(D['mat'])))
            M.append(dict(name=n.name,primitives=pr));d['mesh']=len(M)-1
        J.append(d)
    mm=[]
    for u in used:
        c,me,ro,em=(list(mats.get(u,((.5,.5,.5,1),0,.6,None)))+[None]*4)[:4];x=dict(name=u,pbrMetallicRoughness=dict(baseColorFactor=[float(v) for v in c],metallicFactor=float(me),roughnessFactor=float(ro)))
        if em:x['emissiveFactor']=[float(v) for v in em]
        if c[3]<1:x['alphaMode']='BLEND'
        mm.append(x)
    js=dict(asset=dict(version='2.0',generator='zweitakt moped_kit'),scene=0,scenes=[dict(nodes=[i for i,n in enumerate(nodes) if not n.parent])],nodes=J,meshes=M,materials=mm,accessors=accs,bufferViews=views,buffers=[dict(byteLength=off)])
    s=json.dumps(js,separators=(',',':')).encode();s+=b' '*(-len(s)%4);b=b''.join(bufs)
    with open(path,'wb') as f:f.write(struct.pack('<4sII',b'glTF',2,28+len(s)+len(b))+struct.pack('<I4s',len(s),b'JSON')+s+struct.pack('<I4s',len(b),b'BIN\0')+b)
    return off
