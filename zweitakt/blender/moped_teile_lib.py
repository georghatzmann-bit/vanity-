#!/usr/bin/env python3
"""Gemeinsames fuer den Teile-Bausatz (teile.glb): Bleche, Baender, Freiformflaechen. Masse in mm, x = rechts, y = vorwaerts, z = hoch.
Jedes Teil liegt so, dass der Befestigungspunkt (anb_-Marker) der Ursprung ist. Geometriekern: moped_kit / moped_lib (S51)."""
from moped_lib import *
from scipy.interpolate import CubicSpline,PchipInterpolator
_rr=rrect
def rrect(w,h,r,step=30,c=(0,0)):return _rr(w,h,r,step,c)     # Kleinteile: groebere Rundungen als am Motor
YZ=V3([[0,0,1.],[1,0,0],[0,1,0]])                      # Zeichnung (y,z) -> Platte quer zu x   (lokal x->y, y->z, z->x)
HINT=aim((0,-1,0));VORN=aim((0,1,0))                    # Zeichnung (x,z), Aussenseite nach hinten bzw. vorn
sstep=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def platte(o,t,x=0,bev=.7,holes=(),R=YZ,k=1):
    """Blech mit Fasen, mittig um x (Achse = 3. Spalte von R)"""
    return ext(o,-t/2,t/2,min(bev,t*.42),holes,k=k).xf(R,R[:,2]*x)
def band(path,w,t,up=(0,0,1),r=5,step=22):
    """Flachstahl hochkant: Breite w entlang up, Dicke t"""
    return sweep(fillet(path,r,step),rrect(t,w,min(t,w)*.32,45),up=up)
def buchse(p,d,r,h,m='stahl'):
    return P((lathe([(0,0),(r,0),(r,h),(0,h)],18,.5).xf(aim(d),p),m,None))
def schraube(pos,d,typ='hex',n=6,mat=None,**k):
    b=bolt(n,typ=typ,**k).xf(aim(d),pos);return b.re(stahl=mat) if mat else b
def netz(C,nu,nv,art='cubic',su=None,sv=None):
    """glatte Flaeche durch ein Kontrollnetz C (a,b,3) -> Punktgitter (nu,nv,3)"""
    C=np.asarray(C,float);f=(lambda t,y:CubicSpline(t,y,axis=0,bc_type='natural')) if art=='cubic' else (lambda t,y:PchipInterpolator(t,y,axis=0))
    def par(D):l=np.linalg.norm(np.diff(D,axis=0),axis=2).mean(1)+1e-3;return np.concatenate([[0],np.cumsum(l)])/l.sum()
    tu=par(C);tv=par(np.swapaxes(C,0,1));u=np.linspace(0,1,nu) if su is None else np.interp(np.linspace(0,1,nu),np.linspace(0,1,len(su)),su);v=np.linspace(0,1,nv) if sv is None else np.interp(np.linspace(0,1,nv),np.linspace(0,1,len(sv)),sv)
    A=f(tu,C)(u);return np.swapaxes(f(tv,np.swapaxes(A,0,1))(v),0,1)
def normalen(Q,cu=False,cv=False):
    du=np.gradient(Q,axis=0);dv=np.gradient(Q,axis=1);n=np.cross(du,dv);return n/(np.linalg.norm(n,axis=2,keepdims=True)+1e-9)
def schale(Q,t=3.0,aussen='lack',innen='plastik',weg=None,rand=1.0,offen=(1,1,1,1),wulst=True):
    """Formteil aus Punktgitter: Aussenhaut, Innenhaut (Dicke t), gerundete Kante. weg = Punkt im Inneren (legt fest, wo aussen ist).
    offen = (u0,u1,v0,v1): 0 = Naht (z. B. Fahrzeugmitte), dort keine Kante"""
    n=normalen(Q);c=np.asarray(weg if weg is not None else Q.reshape(-1,3).mean(0),float)
    if np.sum(n*(Q-c))<0:n=-n;fl=True
    else:fl=False
    if not offen[2] and np.abs(Q[:,0,0]).max()<1e-6:n[:,0,0]=0
    if not offen[3] and np.abs(Q[:,-1,0]).max()<1e-6:n[:,-1,0]=0
    n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;I=Q-n*t;p=P();g=grid(Q);h=grid(I)
    if fl:g=g.flip()
    else:h=h.flip()
    p.add(g,aussen);p.add(h,innen)
    M=Q-n*t*.5;L=[]
    e=[M[0,:],M[1:,-1],M[-1,::-1][1:],M[::-1,0][1:]];o=[offen[0],offen[3],offen[1],offen[2]]
    if all(o):L=[np.concatenate([e[0],e[1],e[2],e[3]])]
    else:
        cur=None;st=[i for i in range(4) if not o[i]][0]
        for k in range(1,5):
            i=(st+k)%4
            if o[i]:cur=e[i] if cur is None else np.concatenate([cur,e[i] if i else e[0][1:] if len(cur) else e[0]])
            elif cur is not None:L.append(cur);cur=None
        if cur is not None:L.append(cur)
    if wulst:
        for l in L:
            keep=np.concatenate([[True],np.linalg.norm(np.diff(l,axis=0),axis=1)>1e-3]);p.add(tube(l[keep],t*.5+.35,7,caps=None),aussen)
    return p
def spiegel(p):return p+p.mir()
def naht(path,r=1.6,n=6,amp=.35,per=5.0):
    """Schweissraupe entlang eines Weges"""
    c=np.asarray(path,float);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);m=max(8,int(L[-1]/2.4));q=resample(c,m);R=r*(1+amp*np.sin(np.linspace(0,L[-1]/per*2*np.pi,m)));return tube(q,R,n,caps='flat')
def ring(c,d,R,r,n=28,m=8):
    a=np.linspace(0,2*np.pi,n,endpoint=False);b=np.linspace(0,2*np.pi,m,endpoint=False);Q=np.stack([np.cos(a)[:,None]*(R+r*np.cos(b)[None]),np.sin(a)[:,None]*(R+r*np.cos(b)[None]),np.repeat(r*np.sin(b)[None],n,0)],2);return grid(Q,True,True).xf(aim(d),c)
def uvrect(g,o,ux,uy,r):
    """ebene Bild-Koordinaten: Punkt o = linke obere Ecke, ux/uy = Kanten (mm-Vektoren), r = (u0,v0,u1,v1) im Bild"""
    q=g.V[g.T]-np.asarray(o,float);ux=np.asarray(ux,float);uy=np.asarray(uy,float);a=q@ux/np.dot(ux,ux);b=q@uy/np.dot(uy,uy);g.UV=np.stack([r[0]+(r[2]-r[0])*a,r[1]+(r[3]-r[1])*b],2);return g
def haut(fl,fn,du,dv,t=3.0,aussen='lack',innen='plastik',weg=(0,0,0),kante=None,rk=None,naht=None,uvb=None,rand=True):
    """Schalenteil aus einer ebenen Zeichnung fl (shapely, Koordinaten u,v) und der Raumform fn(u,v)->(n,3).
    du/dv = Maschenweite. weg = Punkt im Inneren. naht = u-Wert der Fahrzeugmitte (dort keine Kante). t=0: einfache Scheibe."""
    from shapely.geometry import box,Polygon
    from shapely.strtree import STRtree
    fl=fl.simplify(.10)
    polys=[fl] if fl.geom_type=='Polygon' else list(fl.geoms)
    def netz_(fl,du,dv):
        G=[]
        x0,y0,x1,y1=fl.bounds;X=np.arange(math.floor(x0/du),math.ceil(x1/du)+1)*du;Y=np.arange(math.floor(y0/dv),math.ceil(y1/dv)+1)*dv
        for i in range(len(X)-1):
            st=fl.intersection(box(X[i],y0-1,X[i+1],y1+1))
            if st.is_empty:continue
            for j in range(len(Y)-1):
                c=st.intersection(box(X[i],Y[j],X[i+1],Y[j+1]))
                for q in ([c] if c.geom_type=='Polygon' else [k for k in getattr(c,'geoms',[]) if k.geom_type=='Polygon']):
                    if q.area<du*dv*1e-4:continue
                    if len(q.exterior.coords)==5 and not q.interiors and abs(q.area-du*dv)<1e-3*du*dv:
                        k=V3([(X[i],Y[j]),(X[i+1],Y[j]),(X[i+1],Y[j+1]),(X[i],Y[j+1])]);G.append(Geo(np.concatenate([k,np.zeros((4,1))],1),V3([[0,1,2],[0,2,3]]) if (i+j)%2 else V3([[0,1,3],[1,2,3]])));continue
                    q=q.simplify(1e-6);e=ccw(V3(q.exterior.coords)[:-1]);G.append(cap(e,0.,True,[ccw(V3(h.coords)[:-1])[::-1] for h in q.interiors]))
        g=join(G);return clean(Geo(g.V,g.T.astype(np.int64)),1e-3)
    g=netz_(fl,du,dv);uv=g.V[:,:2];V=fn(uv[:,0],uv[:,1]);e=1e-3*du;f=1e-3*dv
    def dp(w):
        from shapely.geometry import LineString
        return V3(LineString(w).simplify(.45).coords)
    def norm(uv):
        a=fn(uv[:,0]+e,uv[:,1])-fn(uv[:,0]-e,uv[:,1]);b=fn(uv[:,0],uv[:,1]+f)-fn(uv[:,0],uv[:,1]-f);n=np.cross(a,b);return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-12)
    n=norm(uv);s=1.0
    if np.sum(n*(V-V3(weg,float)))<0:s=-1.0
    n*=s;m=np.abs(uv[:,0]-naht)<1e-6 if naht is not None else np.zeros(len(uv),bool);n[m,0]=0;n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12
    p=P();T=g.T
    q=V[T];fn_=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);
    if np.sum(fn_*n[T[:,0]])<0:T=T[:,::-1]
    a=Geo(V,T,None if uvb is None else uvb(uv[T]))
    p.add(a,aussen)
    if not t and aussen not in('glas','plexi','netz','blinker','licht_hinten'):p.add(a.flip(),aussen)      # einfache Bleche von beiden Seiten sichtbar
    if t:
        gi=netz_(fl.simplify(.3),du*2,dv*2);ui=gi.V[:,:2];Vi=fn(ui[:,0],ui[:,1]);ni=norm(ui)*s;m=np.abs(ui[:,0]-naht)<1e-6 if naht is not None else np.zeros(len(ui),bool);ni[m,0]=0;ni/=np.linalg.norm(ni,axis=1,keepdims=True)+1e-12;Ti=gi.T;q=Vi[Ti]
        if np.sum(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])*ni[Ti[:,0]])>0:Ti=Ti[:,::-1]
        p.add(Geo(Vi-ni*t,Ti),innen)
    if rand:
        r=(rk or (t*.5+.35));
        for q in polys:
            for l in[q.exterior]+list(q.interiors):
                c=V3(l.coords)[:-1];seg=[];on=np.abs(c[:,0]-naht)<1e-6 if naht is not None else np.zeros(len(c),bool)
                # Kante verdichten
                d=[];
                for k in range(len(c)):
                    a0,b0=c[k],c[(k+1)%len(c)];d.append(a0)
                    if on[k] and on[(k+1)%len(c)]:d.append(V3([np.nan,np.nan]));continue
                    m_=max(1,int(math.ceil(max(abs(b0[0]-a0[0])/(du*.5),abs(b0[1]-a0[1])/(dv*.5)))));d+=[a0+(b0-a0)*w/m_ for w in range(1,m_)]
                d=V3(d);bad=np.isnan(d[:,0])
                if bad.any():
                    k=np.flatnonzero(bad)[0];d=np.concatenate([d[k+1:],d[:k]]);parts=[];cur=[]
                    for z in d:
                        if np.isnan(z[0]):
                            if len(cur)>1:parts.append(V3(cur))
                            cur=[]
                        else:cur.append(z)
                    if len(cur)>1:parts.append(V3(cur))
                    for z in parts:
                        nn=norm(z)*s;w=fn(z[:,0],z[:,1])-nn*t*.5;k=np.concatenate([[True],np.linalg.norm(np.diff(w,axis=0),axis=1)>.3]);p.add(tube(dp(w[k]),r,5,caps=None),kante or aussen)
                else:
                    nn=norm(d)*s;w=fn(d[:,0],d[:,1])-nn*t*.5;k=np.concatenate([[True],np.linalg.norm(np.diff(w,axis=0),axis=1)>.3]);w=dp(np.concatenate([w[k],w[k][:1]]))[:-1];p.add(sweep(w,circle(r,5),closed=True),kante or aussen)
    return p
def flaeche(pts,holes=()):
    from shapely.geometry import Polygon
    return Polygon(np.asarray(pts,float),[np.asarray(h,float) for h in holes]).buffer(0)
def gridq(Q,W):
    """Gitter (a,b,3) mit Bildkoordinaten W (a,b,2); geschlossene Formen doppelt gelegte Naht"""
    a,b=Q.shape[:2];i=np.arange(a*b).reshape(a,b);q=np.stack([i[:-1,:-1],i[1:,:-1],i[1:,1:],i[:-1,1:]],2).reshape(-1,4);T=np.concatenate([q[:,[0,1,2]],q[:,[0,2,3]]]);return Geo(Q.reshape(-1,3),T,W.reshape(-1,2)[T])
def rutenachse(g,c=(0,0,0)):
    """dreht ein Netz so, dass die Flaechen von der Achse z durch c weg zeigen"""
    q=g.V[g.T]-np.asarray(c,float);f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);return g if np.sum(f[:,:2]*q.mean(1)[:,:2])>0 else g.flip()
