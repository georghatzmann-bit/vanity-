#!/usr/bin/env python3
"""Gemeinsame Bauteile der Simson-"Vogelserie" (Schwalbe, Star, Habicht ...). Alles in Millimetern, x rechts, y vorn, z oben, Ursprung Boden Mitte.
Blechtechnik: Ein Blech ist die Nullflaeche eines glatten Feldes fn(x,y,z) (negativ innen). blech() zieht die Netzpunkte exakt auf die Flaeche, nimmt die
Normalen aus dem Gradienten (keine Beulen in der Spiegelung), schneidet an Kurven ab, setzt die Innenseite dahinter und legt den Rollrand um.
  Kotfluegel  kotfluegel_vorn(KF)            Rundbug mit zwei Laengssicken, KF = Tabelle Ruecken/Rand/Breite
  Gabel       traeger(PV,...), langschwinge(PV,A), federbeine_vorn(B,oben,unten)   Knoten nach Vertrag (docs/ARCHITEKTUR.md, ERWEITERUNG 1)
  Beinschild  Beinschild(EBENEN)             Blechflaeche aus Hoehenschnitten: .netz .y(x,z) .blech(...) .auf(...) fuer Schriftzuege
  Trittbrett  trittbrett(umriss,...)         Alu-Wanne mit Riefengummi
  Hinten      schwinge_hinten(PV,AR,FU,KETTE), Kleinteile ochsenauge(), hupe_gitter(), hupe_rund(), lampenrahmen(), gummilager(), sechskant(), linse()
  Linien      weich() glaettet Randkurven, bord() legt den Umbug, schiene() zieht ein Profil ueber Blech, anlegen() setzt Punkte aufs Blech
  Schrift     schrift_schwalbe(), schrift_simson(), feder_schrift() (eigene Zeichnung aus Strichen)"""
import hashlib
from moped_bau import *
from scipy.interpolate import CubicSpline,PchipInterpolator
from scipy.spatial import cKDTree
QV=hashlib.md5(open(os.path.abspath(__file__),'rb').read()).hexdigest()[:8]      # gehoert in den Zwischenspeicherschluessel teurer Teile
sstep=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def ytab(y,ys,vs):return PchipInterpolator(ys,vs)(np.clip(y,ys[0],ys[-1]))
def glatt(ys,vs,bc='natural'):
    """C2-glatte Kurve, ausserhalb festgehalten"""
    c=CubicSpline(ys,vs,bc_type=bc);return lambda y:c(np.clip(y,ys[0],ys[-1]))
def rmax(a,b,r):
    """Schnitt zweier Felder mit kreisrunder Kante r"""
    return np.minimum(np.maximum(a,b),-r)+np.sqrt(np.maximum(a+r,0)**2+np.maximum(b+r,0)**2)
def rmin(a,b,r):return -rmax(-a,-b,r)
def sicke(y,z,a,b,r0,r1,h,p=.7):
    """gepraegte Laengssicke in der Seitenansicht: Hoehe h, Breite laeuft von r0 (bei a) auf r1 (bei b), Hoehe faellt mit (r/r0)^p"""
    ax,ay=a;bx,by=b;ex,ey=bx-ax,by-ay;t=np.clip(((y-ax)*ex+(z-ay)*ey)/(ex*ex+ey*ey),0,1);r=r0+(r1-r0)*t;d=np.sqrt((y-ax-ex*t)**2+(z-ay-ey*t)**2)/r;return h*(r/r0)**p*np.maximum(1-d*d,0)**2
def sickenlinien(a,b,r0,r1,stufen=(0.,.34,.62,.82,1.)):
    """Netzlinien laengs einer Sicke (fuer blech(linien=...)): die Kanten der Praegung liegen dann genau auf Netzkanten"""
    def d(V):e=V3([b[0]-a[0],b[1]-a[1],0.])[:2];W=V[:,1:3]-np.asarray(a,float);t=np.clip(W@e/(e@e),0,1);return np.linalg.norm(W-t[:,None]*e,axis=1)/(r0+(r1-r0)*t)*r0
    e=V3([b[0]-a[0],b[1]-a[1],0.])[:2];e/=np.linalg.norm(e);return [(lambda V:(V[:,1]-a[0])*-e[1]+(V[:,2]-a[1])*e[0]) if s==0 else (lambda V,s=s:d(V)-s*r0) for s in stufen]
# ================================================================ Bleche aus Feldern
def ziehen(g,fn,k=4,hmax=4.):
    """Punkte auf die Flaeche ziehen (Newton mit echtem Gefaelle), Normalen aus dem Gradienten; Netzkanten bleiben"""
    def grad(V,e=.2):return np.stack([(fn(*(V+[e*(i==j) for j in range(3)]).T)-fn(*(V-[e*(i==j) for j in range(3)]).T))/(2*e) for i in range(3)],1)
    V=g.V.copy()
    for _ in range(k):G=grad(V);V-=np.clip(fn(*V.T)/(np.sum(G*G,1)+1e-6)*np.linalg.norm(G,axis=1),-hmax,hmax)[:,None]*G/(np.linalg.norm(G,axis=1,keepdims=True)+1e-9)
    n=grad(V,.35);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;return Geo(V,g.T,None,n[g.T])
def schneide(g,f):
    """Netz an f(V)=0 sauber abschneiden, f<0 bleibt"""
    s=np.asarray(f(g.V),float);s=np.where(np.abs(s)<1e-5,-1e-5,s);S=s[g.T];P_=g.V[g.T];N=g.N if g.N is not None else None
    if N is None:q=np.cross(P_[:,1]-P_[:,0],P_[:,2]-P_[:,0]);q/=np.linalg.norm(q,axis=1,keepdims=True)+1e-12;N=np.repeat(q[:,None],3,1)
    k=(S<0).sum(1);oP=[P_[k==3]];oN=[N[k==3]]
    for zahl in(1,2):
        m=k==zahl
        if not m.any():continue
        A=S[m];o=np.argmax((A<0) if zahl==1 else (A>=0),1);ix=(o[:,None]+np.arange(3))%3;r=np.arange(len(A))[:,None];p=P_[m][r,ix];n=N[m][r,ix];a=A[r,ix]
        t1=(a[:,0]/(a[:,0]-a[:,1]))[:,None];t2=(a[:,0]/(a[:,0]-a[:,2]))[:,None];p1=p[:,0]+(p[:,1]-p[:,0])*t1;p2=p[:,0]+(p[:,2]-p[:,0])*t2;u=lambda v:v/(np.linalg.norm(v,axis=1,keepdims=True)+1e-12);n1=u(n[:,0]+(n[:,1]-n[:,0])*t1);n2=u(n[:,0]+(n[:,2]-n[:,0])*t2)
        if zahl==1:oP.append(np.stack([p[:,0],p1,p2],1));oN.append(np.stack([n[:,0],n1,n2],1))
        else:oP+=[np.stack([p1,p[:,1],p[:,2]],1),np.stack([p1,p[:,2],p2],1)];oN+=[np.stack([n1,n[:,1],n[:,2]],1),np.stack([n1,n[:,2],n2],1)]
    Q=np.concatenate(oP);n=np.concatenate(oN);return clean(Geo(Q.reshape(-1,3),np.arange(len(Q)*3).reshape(-1,3),None,n),2e-3)
def teile_nahe(g,f,l=30.,runden=3):
    """lange Kanten in der Naehe der Schnittkante f=0 halbieren: sonst rutscht ein Bogen zwischen den Ecken eines grossen Dreiecks durch und wird nicht ausgeschnitten"""
    V,T=np.asarray(g.V,float),np.asarray(g.T)
    for _ in range(runden):
        s=np.abs(np.asarray(f(V),float));K=np.sort(np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]),1);u,i=np.unique(K,axis=0,return_inverse=True);i=np.asarray(i).ravel();L=np.linalg.norm(V[u[:,0]]-V[u[:,1]],axis=1);w=(L>l)&(np.minimum(s[u[:,0]],s[u[:,1]])<L*1.1)
        if not w.any():break
        m=np.full(len(u),-1);m[w]=len(V)+np.arange(w.sum());V=np.concatenate([V,(V[u[w,0]]+V[u[w,1]])/2]);n=len(T);M=m[i].reshape(3,n).T;o=[]
        for (a,b,c),(x,y,z) in zip(T,M):
            if x<0 and y<0 and z<0:o.append((a,b,c));continue
            while x<0:a,b,c,x,y,z=b,c,a,y,z,x                                       # drehen, bis die erste Kante geteilt ist
            if y>=0 and z>=0:o+=[(a,x,z),(x,b,y),(y,c,z),(x,y,z)]
            elif y>=0:o+=[(x,b,y),(a,x,y),(a,y,c)]
            elif z>=0:o+=[(a,x,z),(x,b,c),(x,c,z)]
            else:o+=[(a,x,c),(x,b,c)]
        T=np.array(o)
    return Geo(V,T)
def randreihe(g,f,b=7.):
    """zusaetzliche Punktreihe b mm neben der Schnittkante f=0: die Verschattung am Umbug laeuft nicht in die grossen Dreiecke"""
    h=lambda V:np.asarray(f(V),float)+b;return clean(join([schneide(g,h),schneide(g,lambda V:-h(V))]),2e-3)
def raender(g,lmin=60):
    """offene Raender als Punktketten"""
    T=g.T;e=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]);k=np.sort(e,1);k=k[:,0]*len(g.V)+k[:,1];_,i,c=np.unique(k,return_index=True,return_counts=True);e=e[i[c==1]];nx={}
    for a,b in e:nx.setdefault(a,[]).append(b)
    out=[]
    while nx:
        a=next(iter(nx));L=[a]
        while a in nx:
            b=nx[a].pop();
            if not nx[a]:del nx[a]
            L.append(b);a=b
            if b==L[0]:break
        q=g.V[L]
        if np.linalg.norm(np.diff(q,axis=0),axis=1).sum()>lmin:out.append(q)
    return out
def rollrand(g,r=2.4,n=7,step=9.,wo=None,mat='lack',lmin=60):
    """runder Umbug entlang der offenen Raender (wo(V)->bool waehlt aus)"""
    p=P()
    for q in raender(g,lmin):
        zu=np.linalg.norm(q[0]-q[-1])<1e-6;L=np.linalg.norm(np.diff(q,axis=0),axis=1).sum();q=resample(q,max(8,int(L/step)))
        for _ in range(2):
            m=q.copy();m[1:-1]=(q[:-2]+2*q[1:-1]+q[2:])/4;e=np.linalg.norm(np.cross(q[2:]-q[1:-1],q[1:-1]-q[:-2]),axis=1)/(np.linalg.norm(q[2:]-q[1:-1],axis=1)*np.linalg.norm(q[1:-1]-q[:-2],axis=1)+1e-9);m[1:-1]=np.where((e>.5)[:,None],q[1:-1],m[1:-1]);q=m
        w=np.ones(len(q),bool) if wo is None else np.asarray(wo(q));i=0
        if w.all():p.add(tube(q,r,n,caps=None if zu else 'round'),mat);continue
        while i<len(q):
            if not w[i]:i+=1;continue
            j=i
            while j+1<len(q) and w[j+1]:j+=1
            if j-i>=2:p.add(tube(q[i:j+1],r,n,caps='round'),mat)
            i=j+1
    return p
def blech(fn,lo,hi,schnitte=(),h=4.,tris=12000,innen=2600,rand=2.4,dicke=1.8,uv2=None,mat='lack',wo=None,halb=False,linien=(),teiler=(),fein=0):
    """linien = Funktionen(V), an deren Nullstellen eine Netzkante liegen soll (Praegungen). teiler = Funktionen(V), die das Netz schon VOR dem Schnitt teilen (enge Schnittkurven auf flachem Blech). -> P: Aussenhaut, Innenhaut, Rollrand. halb=True: nur x>0 rechnen und spiegeln (Mittelnaht deckungsgleich). fein = Dreiecke der Aussenhaut nach dem Ausduennen"""
    lo=V3(lo,float);hi=V3(hi,float)
    def haut(f,t,hh):
        g=ziehen(sdf_geo(f,lo,hi,hh,tris=t),f)
        for s in teiler:g=randreihe(g,s,0.)
        if len(teiler):g=ziehen(g,f)
        for s in schnitte:g=schneide(teile_nahe(g,s) if hh>h else g,s)
        if halb:g=schneide(g,lambda V:-V[:,0]);g=join([g,g.mir()]);g=clean(g,5e-3)
        return g
    a=haut(fn,tris,h);kante=a
    for s in schnitte:a=randreihe(a,s)
    for s in linien:a=randreihe(a,s,0.)
    if len(linien):a=ziehen(a,fn)
    if fein:a=leicht(a,fein,fn)
    p=P();p.add(a,mat,dict(uv2=uv2) if uv2 else None)
    if rand:p+=rollrand(kante,rand,wo=wo,mat=mat)
    if innen:                                                       # Innenhaut: am Schnittrand eine Blechdicke tief, sonst weiter innen (grobes Netz darf aussen nicht durchstechen)
        def tief(x,y,z):
            x,y,z=np.broadcast_arrays(x,y,z);V=np.stack([x.ravel(),y.ravel(),z.ravel()],1);m=np.full(len(V),-1e3)
            for s in schnitte:m=np.maximum(m,s(V))
            return fn(x,y,z)+dicke+5.*sstep(6,60,-m).reshape(x.shape)
        i=haut(tief if fein else lambda x,y,z:fn(x,y,z)+dicke,innen,h*1.5)
        if fein:                                                    # Sehnen grober Dreiecke in Hohlkehlen: Ecken so weit nach innen ruecken, bis auch die Flaechenmitten drunter liegen
            for _ in range(5):
                E=i.V[i.T];q=np.stack([E.mean(1),(E[:,0]+E[:,1])/2,(E[:,1]+E[:,2])/2,(E[:,2]+E[:,0])/2],1);u=np.clip(fn(*q.reshape(-1,3).T).reshape(-1,4).max(1)+1.5,0,6)
                if u.max()<.1:break
                w=np.zeros(len(i.V))
                for k in range(3):np.maximum.at(w,i.T[:,k],u)
                n=gefaelle(fn,i.V);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;i.V=i.V-n*w[:,None]
        p.add(i.flip(),mat)
    return p
# ================================================================ Linien, Wuelste und Kanten auf Blech
def gefaelle(fn,V,e=.35):return np.stack([(fn(*(V+[e*(i==j) for j in range(3)]).T)-fn(*(V-[e*(i==j) for j in range(3)]).T))/(2*e) for i in range(3)],1)
def anlegen(fn,V,k=10,auch=None):
    """Punkte auf die Flaeche fn=0 ziehen (auch = zweites Feld auch(V)=0, z.B. die Schnittkurve) -> Punkte, Normalen"""
    V=np.array(V,float)
    for _ in range(k):
        G=gefaelle(fn,V);V=V-np.clip(fn(*V.T)/(np.sum(G*G,1)+1e-6),-6,6)[:,None]*G
        if auch is not None:H=gefaelle(lambda x,y,z:auch(np.stack([x,y,z],1)),V);V=V-np.clip(auch(V)/(np.sum(H*H,1)+1e-6),-6,6)[:,None]*H
    n=gefaelle(fn,V);return V,n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-9)
def weich(q,s=8.,step=4.,zu=False):
    """Kurve gleichmaessig teilen und mit Gauss (s mm) glaetten; offene Enden bleiben liegen"""
    from scipy.ndimage import gaussian_filter1d as gf
    q=np.asarray(q,float);L=np.linalg.norm(np.diff(q,axis=0),axis=1).sum();r=resample(q,max(12,int(L/1.5)));k=max(1,len(r)-1)*s/L
    if zu:r=gf(r[:-1],k,axis=0,mode='wrap');r=np.concatenate([r,r[:1]])
    else:m=min(len(r)-1,int(4*k)+2);a=2*r[0]-r[m:0:-1];b=2*r[-1]-r[-2:-m-2:-1];r=gf(np.concatenate([a,r,b]),k,axis=0)[m:-m]
    return resample(r,max(4,int(L/step)+1))
def aussen(g):
    """geschlossenes Teil nach aussen drehen"""
    q=g.V[g.T]-g.V.mean(0);return g if np.sum(q[:,0]*np.cross(q[:,1],q[:,2]))>0 else g.flip()
def schiene(q,n,sec,zu=False,kappe=True):
    """Profil sec [(quer,hoch)...] entlang q; hoch zeigt in Richtung der Flaechennormalen n (eine je Punkt)"""
    q=np.asarray(q,float);n=np.broadcast_to(np.asarray(n,float),q.shape)
    if zu and np.linalg.norm(q[0]-q[-1])<1e-6:q=q[:-1];n=n[:-1]
    d=(np.roll(q,-1,0)-np.roll(q,1,0)) if zu else np.gradient(q,axis=0);d=d/(np.linalg.norm(d,axis=1,keepdims=True)+1e-9);n=n-d*np.sum(n*d,1,keepdims=True);n=n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-9);b=np.cross(d,n);s=ccw(np.asarray(sec,float))
    Q=q[:,None]+b[:,None]*s[None,:,0:1]+n[:,None]*s[None,:,1:2];G=[grid(Q,zu,True)]
    if kappe and not zu:
        k=len(s);i=np.arange(k)
        for e,f in((0,1),(-1,-1)):G.append(Geo(np.concatenate([Q[e],Q[e].mean(0)[None]]),np.stack([i,(i+1)%k,np.full(k,k)],1)[:,::-f]))
        g=clean(join(G));t=g.V[g.T]
        # Deckel passend zur Mantelrichtung drehen
        m=G[0];f=np.cross(m.V[m.T][:,1]-m.V[m.T][:,0],m.V[m.T][:,2]-m.V[m.T][:,0]);c=m.V[m.T].mean(1);j=np.argmin(np.linalg.norm(c[:,None]-q[None],axis=2),1);sg=np.sign(np.sum(np.sum(f*(c-q[j]-n[j]*s[:,1].mean()),1)));K=[]
        for e,o in((0,-1),(-1,1)):
            h=G[1 if e==0 else 2];f=np.cross(h.V[h.T][:,1]-h.V[h.T][:,0],h.V[h.T][:,2]-h.V[h.T][:,0]).sum(0);K.append(h if np.dot(f,d[e])*o>0 else h.flip())
        return clean(join([m if sg>0 else m.flip()]+K))
    return aussen(G[0])
def randkurven(g,wo=None,lmin=40):
    """offene Raender als zusammenhaengende Stuecke -> [(Punkte, geschlossen)]"""
    out=[]
    for q in raender(g,lmin):
        zu=np.linalg.norm(q[0]-q[-1])<1e-6;w=np.ones(len(q),bool) if wo is None else np.asarray(wo(q),bool)
        if w.all():out.append((q,zu));continue
        if zu:q=q[:-1];w=w[:-1];k=int(np.argmin(w));q=np.roll(q,-k,0);w=np.roll(w,-k)
        i=0
        while i<len(q):
            if not w[i]:i+=1;continue
            j=i
            while j+1<len(q) and w[j+1]:j+=1
            if j-i>=2 and np.linalg.norm(np.diff(q[i:j+1],axis=0),axis=1).sum()>lmin:out.append((q[i:j+1],False))
            i=j+1
    return out
def bord(g,r=1.,s=5.,step=3.5,wo=None,mat='lack',n=8,lmin=40,uv2=None):
    """glatt verlegter Umbug an den offenen Raendern (ersetzt rollrand, kein Zickzack)"""
    p=P();E=g.V[g.T];ec=E.reshape(-1,3);en=(g.N if g.N is not None else np.repeat(np.cross(E[:,1]-E[:,0],E[:,2]-E[:,0])[:,None],3,1)).reshape(-1,3);kd=cKDTree(ec);kv=cKDTree(E.mean(1))
    for q,zu in randkurven(g,wo,lmin):
        c=weich(q,s,step,zu);c=c[:-1] if zu and np.linalg.norm(c[0]-c[-1])<1e-6 else c
        d=(np.roll(c,-1,0)-np.roll(c,1,0)) if zu else np.gradient(c,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9
        m=en[kd.query(c,k=6)[1]].mean(1);m-=d*np.sum(m*d,1,keepdims=True);m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9;o=np.cross(d,m);i=E.mean(1)[kv.query(c,k=5)[1]].mean(1)-c;o=-o if np.sum(o*i)>0 else o
        # Halbrund aussen um die Blechkante: beginnt buendig auf der Aussenhaut, endet innen; so bleibt an der Kante keine dunkle Kehle
        w=np.linspace(np.pi/2,-np.pi/2,max(5,n));R=[(-1.2,-.35*r,0.,1.)]+[(r*math.cos(a),r*math.sin(a)-r+.04,math.cos(a),math.sin(a)) for a in w]+[(-1.2,-1.65*r,0.,-1.)]
        Q=np.stack([c+o*u+m*v for u,v,_,_ in R],1);N=np.stack([o*u+m*v for _,_,u,v in R],1);k=len(c);z=len(R);I,J=np.meshgrid(np.arange(k if zu else k-1),np.arange(z-1),indexing='ij');I=I.ravel();J=J.ravel();I1=(I+1)%k;a_,b_,c_,d_=I*z+J,I1*z+J,I1*z+J+1,I*z+J+1
        T=np.concatenate([np.stack([a_,b_,c_],1),np.stack([a_,c_,d_],1)]);V=Q.reshape(-1,3);N=N.reshape(-1,3);f=np.cross(V[T][:,1]-V[T][:,0],V[T][:,2]-V[T][:,0]);T=T if np.sum(f*N[T].mean(1))>0 else T[:,::-1];p.add(Geo(V,T,None,N[T]),mat,dict(uv2=uv2) if uv2 else None)
    return p
def welle(d,m,b):
    """Wulstprofil 0..1: Mitte m, Gesamtbreite b"""
    t=np.clip((d-m)/(b/2),-1,1);return np.cos(t*np.pi/2)**2
def stab(p0,p1,r,n=14,**k):return tube([V3(p0,float),V3(p1,float)],r,n,**k)
def linse(d=12,h=3.4,typ='slot',maske=.42):
    """Linsenkopfschraube, Achse z, Unterseite bei 0"""
    r=d/2;p=P((rev(fillet([(r,0),(r,h*.35),(r*.62,h*.9),(0,h)],[0,r*.25,r*.8,0],14),24),'schraube',maske))
    if typ=='slot':p.add(ext(rrect(d*.86,d*.13,.2),h*.35,h*1.0,.05,k=1,bot=False),'schwarz')
    return p
def sechskant(sw=13,h=5.5,scheibe=0,gummi=0,mat='schraube',maske=.55):
    """Sechskantschraube mit Fase, Achse z, Auflage bei 0; scheibe/gummi = Durchmesser"""
    p=P();z=0.
    if gummi:p.add(lathe([(4,-3),(gummi/2,-3),(gummi/2,2),(4,2)],28,.7),'gummi');z=2.
    if scheibe:p.add(lathe([(4,z),(scheibe/2,z),(scheibe/2,z+2),(4,z+2)],28,.4),mat,maske);z+=2
    o=circle(sw/2/math.cos(math.pi/6),6);p.add(ext(o,z,z+h,.7),mat,maske);p.add(rev([(sw*.44,z+h-.05),(sw*.40,z+h+.5),(0,z+h+.6)],20),mat,maske);return p
# ---------------------------------------------------------------- Schriften, selbst gezeichnet (Striche)
def striche(Z,w,rund=False,runter=None):
    """Polylinien Z mit Strichbreite w vereinigen -> [(Aussenkontur, [Loecher])]"""
    from shapely.geometry import LineString
    from shapely.ops import unary_union
    u=unary_union([LineString(q).buffer(w/2,cap_style=1 if rund else 2,join_style=1 if rund else 2,resolution=5) for q in Z]);u=u.simplify(.04);G=list(u.geoms) if u.geom_type!='Polygon' else [u];return [(V3(p.exterior.coords)[:-1],[V3(h.coords)[:-1] for h in p.interiors if h.length>.8]) for p in G]
def platte(K,h0,h1,bev=.3,M=None):
    """Konturen aus striche() zu einem Teil ausziehen; M = 2x2-Verzerrung (Schraege)"""
    f=(lambda q:np.asarray(q)@np.asarray(M,float).T) if M is not None else (lambda q:np.asarray(q));return join([ext(f(a),h0,h1,bev,[f(b) for b in l],k=1) for a,l in K])
def schrift_schwalbe(L=80.,h0=0.,h1=2.):
    """Emblem in einem Stueck, selbst gezeichnet: eckige Buchstaben, am Fuss mit kurzen Stegen verbunden; Laenge L, Mitte im Ursprung"""
    x,o=8.2,13.2;Z=[[(20,o),(1.5,o),(1.5,6.8),(7.5,6.8),(7.5,0),(-3.5,0)],[(16.4,x),(11,x),(11,0),(16.6,0)],[(20,o),(20,0)],[(20,x),(26,x),(26,0),(41,0)],[(30,x),(30,0)],[(35.2,6.6),(35.2,0)],[(40.4,x),(40.4,0),(44,0)],[(44,x),(50.4,x),(50.4,0),(44,0),(44,4.4),(50.4,4.4)],[(54.2,o),(54.2,0)],[(50.4,0),(58,0)],[(66.5,o),(58,o),(58,0),(64.4,0),(64.4,x),(58,x)],[(80,0),(68,0),(68,x),(74.4,x),(74.4,4.2),(68,4.2)]]
    k=L/89.;sh=.42;g_=platte(striche(Z,1.95),h0,h1,.28,[[k,k*sh],[0,k*1.12]]);c=(g_.V[:,:2].min(0)+g_.V[:,:2].max(0))/2;g_.V[:,:2]-=c;return g_
def schrift_simson(h=18.,h0=0.,h1=.5,rund=True):
    """Wortzug "simson" in breiten Kleinbuchstaben, Hoehe h ohne i-Punkt, Mitte im Ursprung"""
    s=lambda x:[(x+7.4,8.2),(x+1.2,8.2),(x,7.6),(x,5.3),(x+.8,4.6),(x+6.6,4.6),(x+7.4,3.9),(x+7.4,1.),(x+6.4,0),(x,0)];b=lambda x,w:[(x,0),(x,8.2),(x+w-1.4,8.2),(x+w,6.8),(x+w,0)]
    Z=[s(0),[(11.8,0),(11.8,8.2)],[(11.8,11.2),(11.8,11.9)],b(16.2,6.6),[(16.2+6.4,7.4),(16.2+7.4,8.2),(16.2+11.8,8.2),(16.2+13.2,6.8),(16.2+13.2,0)],s(33.6),[(45.4,1.4),(45.4,6.8),(46.8,8.2),(51.2,8.2),(52.6,6.8),(52.6,1.4),(51.2,0),(46.8,0),(45.4,1.4)],b(57,7.2)]
    k=h/10.8;g=platte(striche(Z,2.6,rund),h0,h1,min(.2,(h1-h0)*.4),[[k,0],[0,k]]);c=(g.V[:,:2].min(0)+g.V[:,:2].max(0))/2;g.V[:,0]-=c[0];g.V[:,1]-=k*4.1;return g
def feder_schrift(h0,h1,L=27.):
    """geschwungenes "Simson" fuer das runde Emblem"""
    Z=[spline([(7.5,9.5),(5,11.2),(2.4,9.6),(3.4,6.6),(6,4.4),(5.2,1.4),(2,.6),(-1,2.6),(-.4,4.6)],26),spline([(6.4,2.2),(8.4,4.6),(8.6,1.2),(10,1.4),(11,4.4),(11.6,1.),(12.4,4.),(14,4.2),(14.4,1.),(15.4,4),(17,4.1),(17.2,1.),(18.6,1.8),(19.8,4.6),(20.6,2.),(19,.8),(21.4,1.4),(23.4,4.2),(22.2,2.4),(23.6,.8),(25.2,2.6),(23.8,4.2),(26,3.6),(26.4,1.),(27,3.8),(28.8,4.2),(29,1.2),(31,1.6)],90),[(8.7,6.8),(9.2,7.4)],spline([(3,-1.6),(14,-.8),(29,-2.2)],12)]
    g=platte(striche(Z,.95,True),h0,h1,.12);c=(g.V[:,:2].min(0)+g.V[:,:2].max(0))/2;k=L/np.ptp(g.V[:,0]);g.V[:,:2]=(g.V[:,:2]-c)*k;return g
# ================================================================ Rundbug-Kotfluegel vorn (lenkt mit, deckt den Schwingentraeger ab)
#            Ruecken y,z     Rand y,z      halbe Breite
KF_SCHWALBE=[((817,574),(812,569),13),((809,582),(802,568),26),((792,596),(784,566),35),((763,614),(750,564),42),((707,643),(690,562),50),((641,666),(625,560),56),((580,675),(562,553),60),((512,674),(500,538),63),((448,663),(452,506),66),((386,637),(420,463),68.5),((329,592),(404,415),70.5),((289,524),(394,362),72),((264,440),(377,312),72.5),((251,352),(351,266),71.5),((245,274),(318,234),69),((243,210),(284,211),63)]
def kotfluegel_vorn(KF=KF_SCHWALBE,nu=105,nv=30,sicken=1.0,dicke=1.6,rand=2.6):
    """Blechhaut mit zwei Laengssicken je Seite; KF siehe oben -> P in Fahrzeugkoordinaten"""
    A=np.array([[*a,*b,w] for a,b,w in KF],float);t=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff((A[:,:2]+A[:,2:4])/2,axis=0),axis=1))]);t/=t[-1];C=CubicSpline(t,A,bc_type='natural');u=np.linspace(0,1,nu);S=C(u)
    # Querschnitt: Kopf rund, Kehle, Wulst, senkrechte Flanke
    g=V3([(0,0),(.20,.006),(.40,.028),(.565,.075),(.655,.145),(.715,.225),(.80,.295),(.905,.365),(.972,.455),(.995,.58),(1.0,.76),(1.0,1.0)]);gl=V3([(0,0),(.20,.012),(.40,.05),(.60,.12),(.755,.215),(.865,.32),(.935,.43),(.975,.54),(.99,.65),(1.0,.76),(1.0,.88),(1.0,1.0)])
    k=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(gl,axis=0),axis=1))]);k/=k[-1];v=np.linspace(0,1,nv+1);q=CubicSpline(k,g,bc_type=((1,V3([1.35,0])),'natural'))(v);ql=CubicSpline(k,gl,bc_type=((1,V3([1.35,0])),'natural'))(v)
    m=(sstep(.03,.20,u)*(1-sstep(.86,.985,u))*sicken)[:,None,None];q=ql[None]*(1-m)+q[None]*m;q[:,-1]=[1,1]
    def haut(o):
        X=q[...,0]*S[:,4:5];H=q[...,1:2]*(S[:,None,2:4]-S[:,None,0:2])+S[:,None,0:2];Q=np.concatenate([X[...,None],H],2);return Q
    R=haut(0);Q=np.concatenate([R[:,:0:-1]*[-1,1,1],R],1);du=np.gradient(Q,axis=0);dv=np.gradient(Q,axis=1);n=np.cross(du,dv);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9
    M=np.stack([np.zeros(nu),(S[:,0]+S[:,2])/2,(S[:,1]+S[:,3])/2],1);s=np.sign(np.sum(n[:,nv]*(Q[:,nv]-M)));n*=s;a=grid(Q);b=grid((Q-n*dicke)[::2,::2]);a,b=(a,b.flip()) if s>0 else (a.flip(),b)
    ed=np.concatenate([Q[:,0],Q[-1,1:-1],Q[::-1,-1],Q[0,::-1][1:-1]]);ed=np.concatenate([ed,ed[:1]]);p=P((a,'lack',None),(b,'lack',None));p.add(tube(ed-np.concatenate([n[:,0],n[-1,1:-1],n[::-1,-1],n[0,::-1][1:-1],n[:1,0]])*dicke*.5,rand,7,caps=None),'lack');return p
def _abl(Q,axis):
    """Ableitung laengs eines ungleich geteilten Netzes"""
    Q=np.moveaxis(Q,axis,0);h=np.linalg.norm(np.diff(Q,axis=0),axis=-1,keepdims=True)+1e-7;D=np.empty_like(Q);a,b=h[:-1],h[1:];D[1:-1]=(a*a*Q[2:]+(b*b-a*a)*Q[1:-1]-b*b*Q[:-2])/(a*b*(a+b));D[0]=(Q[1]-Q[0])/h[0];D[-1]=(Q[-1]-Q[-2])/h[-1];return np.moveaxis(D,0,axis)
def netz_normalen(Q):n=np.cross(_abl(Q,0),_abl(Q,1));return n/(np.linalg.norm(n,axis=2,keepdims=True)+1e-9)
def netzhaut(Q,n):
    """Netz mit vorgegebenen Punktnormalen (Flaechen drehen sich nach n)"""
    g=grid(Q);g.UV=None;_,i=cKDTree(Q.reshape(-1,3)).query(g.V);v=n.reshape(-1,3)[i];q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if np.sum(f*v[g.T].mean(1))>0 else g.flip();g.N=v[g.T];return g
def praegen(g,h,e=.5):
    """Blech laengs seiner Normalen um h(V) mm heben und die Normalen nachfuehren"""
    n=np.zeros_like(g.V)
    for k in range(3):np.add.at(n,g.T[:,k],g.N[:,k])
    n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;G=np.stack([(h(g.V+[e*(i==j) for j in range(3)])-h(g.V-[e*(i==j) for j in range(3)]))/(2*e) for i in range(3)],1);t=(G-n*np.sum(G*n,1,keepdims=True))[g.T];N=g.N-t;return Geo(g.V+n*np.asarray(h(g.V))[:,None],g.T,g.UV,N/(np.linalg.norm(N,axis=2,keepdims=True)+1e-9))
def leicht(g,ziel,fn=None,agg=4.):
    """glattes Netz auf ziel Dreiecke ausduennen: flache Zonen werden grob, Kuppen und Sicken bleiben fein. Normalen aus dem Feld fn oder von der Vorlage"""
    if len(g.T)<=ziel:return g
    import fast_simplification as fs
    q=clean(Geo(g.V,g.T,None,g.N),2e-3);V,T=fs.simplify(np.asarray(q.V,np.float32),np.asarray(q.T,np.int32),target_count=int(ziel),agg=agg);V=np.asarray(V,float);T=np.asarray(T,np.int64)
    if fn is not None:return ziehen(Geo(V,T),fn,3)
    m=np.zeros_like(q.V)
    for k in range(3):np.add.at(m,q.T[:,k],q.N[:,k])
    m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9;d,i=cKDTree(q.V).query(V,k=4);w=1/(d+.02)**2;n=np.einsum('ij,ijk->ik',w,m[i]);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;return Geo(V,T,None,n[T])
def duenner(knoten,plan):
    """fertige Knoten nachtraeglich ausduennen, wo Verkleidung davor sitzt. plan = {Namensanfang: (Anteil, {Materialien} oder None) oder Liste davon}; Knicke bleiben, weil jede Ecke die passende Normale der Vorlage bekommt"""
    import fast_simplification as fs
    for n in knoten:
        z=[w for k,w in plan.items() if n.name.startswith(k)]
        if not z:continue
        wahl=z[0] if isinstance(z[0],list) else [z[0]]
        for d in n.surf:
            an=[w for w,nur in wahl if not nur or d['mat'] in nur]
            if not an or len(d['T'])<900:continue
            an=an[0]
            q=clean(Geo(d['V'],d['T']),2e-3);V,T=fs.simplify(np.asarray(q.V,np.float32),np.asarray(q.T,np.int32),target_count=int(len(d['T'])*an),agg=5);V=np.asarray(V,float);T=np.asarray(T,np.int64);p=V[T];f=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]);l=np.linalg.norm(f,axis=1);g=l>1e-6;T,p,f=T[g],p[g],f[g]/l[g][:,None]
            dd,i=cKDTree(d['V']).query(p.reshape(-1,3),k=8);w=np.einsum('ijk,ik->ij',d['N'][i],np.repeat(f,3,0))-dd/6.;j=i[np.arange(len(i)),np.argmax(w,1)];nn=d['N'][j];s=np.sum(nn*np.repeat(f,3,0),1);nn=np.where((s<.2)[:,None],np.repeat(f,3,0),nn);K=np.concatenate([np.round(p.reshape(-1,3),3),np.round(nn,2)],1);_,e,inv=np.unique(K,axis=0,return_index=True,return_inverse=True);inv=np.asarray(inv).ravel()
            for k in list(d):
                if k in('V','N','T','mat'):continue
                if isinstance(d[k],np.ndarray) and len(d[k])==len(d['V']):d[k]=d[k][j][e]
            d['N']=nn[e];d['V']=p.reshape(-1,3)[e];d['T']=inv.reshape(-1,3)
    return knoten
def rundbug(KF,nu=170,nv=31,wulst=(12.,8.,4.),vorn=130.,mulden=(),naht=.6,dicke=1.2,sicken=1.,fein=7600):
    """Rundbug-Kotfluegel mit Randwulst (Abstand der Mitte vom Rand, Breite, Hoehe; beginnt vorn mm hinter der Spitze), weichen Laengsmulden
    [(Weg in (y,z), Breite, Tiefe, Auslauf Anfang, Auslauf Ende)] und Mittelnaht -> (P, auf) mit auf(y,z) = (Punkt, Normale) auf der rechten Flanke"""
    A=np.array([[*a,*b,w] for a,b,w in KF],float);t=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff((A[:,:2]+A[:,2:4])/2,axis=0),axis=1))]);t/=t[-1];u=np.linspace(0,1,nu);S=CubicSpline(t,A,bc_type='natural')(u)
    g=V3([(0,0),(.20,.006),(.40,.028),(.565,.075),(.655,.145),(.715,.225),(.80,.295),(.905,.365),(.972,.455),(.995,.58),(1.0,.76),(1.0,1.0)]);gl=V3([(0,0),(.20,.012),(.40,.05),(.60,.12),(.755,.215),(.865,.32),(.935,.43),(.975,.54),(.99,.65),(1.0,.76),(1.0,.88),(1.0,1.0)])
    k=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(gl,axis=0),axis=1))]);k/=k[-1];v=np.linspace(0,1,221);bc=((1,V3([1.35,0])),'natural');q=CubicSpline(k,g,bc_type=bc)(v);ql=CubicSpline(k,gl,bc_type=bc)(v);m=(sstep(.03,.20,u)*(1-sstep(.86,.985,u))*sicken)[:,None,None];q=ql[None]*(1-m)+q[None]*m;q[:,-1]=[1,1]
    F=np.concatenate([(q[...,0]*S[:,4:5])[...,None],q[...,1:2]*(S[:,None,2:4]-S[:,None,0:2])+S[:,None,0:2]],2)[:,::-1]      # vom Rand zum Ruecken
    fest=V3([0,3.,6.,8.,9.4,10.7,12.,13.3,14.6,16.,18.5,23.]);R=np.empty((nu,nv,3));sd=np.empty((nu,nv))
    for i in range(nu):
        s=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(F[i],axis=0),axis=1))]);L=s[-1];f=fest*min(1,.42*L/23.);d=np.concatenate([f,np.linspace(f[-1],L-min(1.6,L*.06),nv-len(f))[1:],[L]]);sd[i]=d;R[i]=np.stack([np.interp(d,s,F[i][:,c]) for c in range(3)],1)
    Q=np.concatenate([R,R[:,-2::-1]*[-1,1,1]],1);D=np.concatenate([sd,sd[:,-2::-1]],1);n=netz_normalen(Q);M=(S[:,:2]+S[:,2:4])/2;c=nv-1;z=np.sign(np.sum(n[:,c,1:]*(Q[:,c,1:]-M)));n*=z
    e=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(Q[:,0],axis=0),axis=1))]);h=wulst[2]*np.cos(np.clip((D-wulst[0])/(wulst[1]/2),-1,1)*np.pi/2)**2*sstep(vorn-7,vorn+7,e)[:,None]
    for weg,b,tief,a0,a1 in mulden:
        w=spline(weg,140);d,i=cKDTree(w).query(Q[...,1:3].reshape(-1,2));a=i/139.;h-=(tief*np.cos(np.clip(d/(b/2),0,1)*np.pi/2)**2*sstep(0,a0,a)*(1-sstep(1-a1,1,a))).reshape(h.shape)*sstep(.30,.62,np.abs(Q[...,0])/S[:,4:5])
    h[:,c]+=naht;Qi,ni=Q,n;Q=Q+n*h[...,None];n=netz_normalen(Q)*z;p=P((leicht(netzhaut(Q,n),fein) if fein else netzhaut(Q,n),'lack',None));i=np.r_[0:2*nv-1:4];i=np.unique(np.r_[i,c,2*nv-2]);j=np.unique(np.r_[0:nu:5,nu-1]);tief=dicke+4.5*sstep(3,26,D)*(sstep(3,26,e)*sstep(3,26,e[-1]-e))[:,None]       # Innenhaut ohne Praegung, zur Mitte hin tiefer: sticht nirgends durch
    p.add(netzhaut((Qi-ni*tief[...,None])[j][:,i],-ni[j][:,i]),'lack')
    ed=np.concatenate([Q[:,0],Q[-1,1:-1],Q[::-1,-1],Q[0,::-1][1:-1]]);en=np.concatenate([n[:,0],n[-1,1:-1],n[::-1,-1],n[0,::-1][1:-1]]);ed=ed-en*dicke/2;p.add(tube(np.concatenate([ed,ed[:1]])[::2] if len(ed)%2==0 else np.concatenate([ed,ed[:1]]),dicke/2+.15,-6,caps=None),'lack')
    H=Q[:,:c].reshape(-1,3);N=n[:,:c].reshape(-1,3);H,N=H[N[:,0]>.5],N[N[:,0]>.5];kd=cKDTree(H[:,1:])
    def auf(y,z):j=kd.query([y,z])[1];return H[j]*[1,0,0]+[0,y,z],N[j]
    return p,auf
def gummilager(ort,s=1,r=15):
    """Schraube SW 13 mit Scheibe auf Gummiteller an der Kotfluegelflanke (brueniert, leicht rostig)"""
    return sechskant(13,5.5,24,2*r,'schraube',.84).xf(t=(0,0,1)).xf(aim((s,0,0)),V3(ort,float)*[s,1,1])
# ================================================================ Langschwinge
def traeger(PV,kopf,rake,oben,yb=60):
    """Schwingentraeger (Pressrohr im Kotfluegel): Steuerrohr -> Bogen hinter dem Rad -> Schwingenlager. oben = Federbeinaufnahme (x,y,z)"""
    p=P();k=V3(kopf,float);d=V3([0,-math.sin(rad(rake)),math.cos(rad(rake))]);a=k-d*150;m='schwarz';o=V3(oben,float)
    p.add(tube([k,a],16,24),m);c=spline([a+d*8,a-d*46+[0,2,0],V3([0,PV[1]+18,PV[2]+190]),V3([0,PV[1]-12,PV[2]+88]),V3(PV)+[0,0,6]],34);p.add(tube(c,V3([(0,19),(.12,24),(.55,27),(.85,24),(1,21)]),22),m)
    p.add(rev([(8,-56),(17,-56),(17,56),(8,56)],26).xf(AX,PV),m)
    for s in(1,-1):q=o*[s,1,1];p.add(tube([V3([0,o[1]-34,o[2]+4]),q+[-s*18,-10,2],q+[-s*13,0,0]],8.5,14,fil=10),m)
    return p
def langschwinge(PV,A,xa=61,xl=52,r=11,versteift=False,auge=(92,30)):
    """geschobene Langschwinge: Lagerrohr PV, zwei Rohre um das Rad, Achslaschen bei A. auge = (Abstand hinter der Achse, Hoehe) der Federbeinaufnahme"""
    p=P();PV=V3(PV,float);A=V3(A,float);m='schwarz' if not versteift else 'rot';p.add(rev(fillet([(9,-xl+4),(18.5,-xl+4),(18.5,xl-4),(9,xl-4)],1,40),28).xf(AX,PV),m);e=unit(A-PV);h=unit(np.cross([1,0,0],e))
    for s in(1,-1):
        X=V3([s,0,0]);q=[PV+X*(xl-10),PV+X*(xa-4)+e*14,PV+X*xa+e*46,A+X*xa-e*52];p.add(tube(q,r,18,fil=[0,18,26,0]),m)
        # Achslasche mit Langloch-Auge
        o=fillet([(-62,-10.5),(-30,-13),(0,-16.5),(16,-11),(19,0),(16,11),(0,16.5),(-30,13),(-62,10.5)],[4,12,10,8,8,8,10,12,4],14,True);p.add(ext(o,-5,5,1.6).xf(np.stack([e,h,np.cross(e,h)],1),A+X*xa),m);p+=onx(bolt(12,19,10,typ='mutter' if s>0 else 'hex'),A+X*(xa+5),s)
        # Federbeinaufnahme
        f=A-e*auge[0]+h*auge[1]+X*xa;p.add(ext(fillet([(-24,-auge[1]+4),(24,-auge[1]+4),(12,8),(0,14),(-12,8)],[4,4,10,8,10],14,True),-3.4,3.4,1.2).xf(np.stack([e,h,np.cross(e,h)],1),f-X*12),m);p.add(ext(fillet([(-24,-auge[1]+4),(24,-auge[1]+4),(12,8),(0,14),(-12,8)],[4,4,10,8,10],14,True),-3.4,3.4,1.2).xf(np.stack([e,h,np.cross(e,h)],1),f+X*17),m)
        p+=onx(bolt(8,13,6),PV+X*(xl+4),s)
    p.add(rev([(6,-xa),(6,xa)],16).xf(AX,A),'stahl')
    if versteift:p.add(tube([PV+[xa-2,60*e[1],60*e[2]+0],PV+[0,30,-6],PV+[-xa+2,60*e[1],60*e[2]]],8,14,fil=26),m)
    return p
def federbein_huelse(L,art='stock'):
    """Schwingen-Federbein mit Blechhuelse, Achse z, oberes Auge bei 0, unteres bei -L -> dict(o,u,f,zf)"""
    o=P();u=P();f=P();h='schwarz' if art=='stock' else 'chrom';o.add(rev(fillet([(0,-20),(19,-22),(19,-L*.66),(20.5,-L*.66),(20.5,-15),(15,-9),(0,-9)],[0,2,.5,.5,5,4,0],20),36),h);u.add(lathe([(0,-L+10),(12,-L+10),(14.5,-L+15),(14.5,-L*.36),(12,-L*.34),(0,-L*.34)],32,1),'schwarz');u.add(lathe([(14.6,-L*.90),(17.4,-L*.90),(17.4,-L*.85),(14.6,-L*.85)],32,.8),'stahl');o.add(rev([(5,-L*.5),(5,-18)],14),'chrom')
    zf=(-22,-L*.62);f.add(spring((0,0,zf[1]),(0,0,zf[0]),16.6,2.6,13,7,18),'feder')
    for z,q in((0,o),(-L,u)):q.add(lathe([(6,-13),(12,-13),(12,13),(6,13)],26,1).xf(AX,(0,0,z)),'schwarz');q.add(rev([(4.5,-14),(9,-14),(9,14),(4.5,14)],20).xf(AX,(0,0,z)),'gummi');q+=onx(bolt(8,13,6,typ='mutter'),(14,0,z))+onx(bolt(8,13,6),(-14,0,z),-1)
    return dict(o=o,u=u,f=f,zf=zf)
def federbeine_vorn(B,oben,unten,eltern='steer',art='stock'):
    """Knoten daempfer_f__l/r mit Kindern __u und __f; oben/unten = rechte Augen (Fahrzeugkoordinaten)"""
    oben=V3(oben,float);unten=V3(unten,float);z=unit(oben-unten);L=float(np.linalg.norm(oben-unten));R=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);q=federbein_huelse(L,art)
    for k,s in(('l',-1),('r',1)):
        A=oben*[s,1,1];n='daempfer_f__'+k;pl=lambda p:(lambda:p.xf(R,A));B.node(n,eltern,q['o'].xf(R,A),A,R);B.node(n+'__u',n,q['u'].xf(R,A),A+R@V3([0,0,-L]),R);B.node(n+'__f',n,q['f'].xf(R,A),A+R@V3([0,0,q['zf'][0]]),R)
# ================================================================ Beinschild
class Beinschild:
    """Blechflaeche aus waagerechten Schnitten: EB={z:[(x,y)...]} von der Mitte (x=0) bis zur Aussenkante, je Ebene gleich viele Punkte. Beide Richtungen C2-glatt.
    rand=(Breite,Winkel): Aussenkante als eigene Flaeche nach hinten gekantet"""
    def __init__(s,EB,ns=38,nz=60,rand=None):
        z=np.array(sorted(EB));K=np.array([EB[k] for k in z],float);M=np.concatenate([K[:,:0:-1]*[-1,1],K],1);t=np.arange(-(K.shape[1]-1),K.shape[1],dtype=float);s.fs=CubicSpline(t,M,axis=1);s.z0,s.z1=z[0],z[-1];s.zc=z;s.t1=t[-1]
        s.fein=lambda tt,zz:CubicSpline(z,s.fs(tt),axis=0)(zz);T=np.linspace(-s.t1,s.t1,2*ns+1);Z=np.linspace(z[0],z[-1],nz);Q=s.fein(T,Z);s.netz=np.concatenate([Q,np.repeat(Z[:,None,None],len(T),1)],2);s.rand=rand
        F=s.fein(np.linspace(-s.t1,s.t1,321),np.linspace(z[0],z[-1],241));ZZ=np.repeat(np.linspace(z[0],z[-1],241)[:,None],321,1);s.X=np.stack([F[...,0].ravel(),ZZ.ravel()],1);s.Y=F[...,1].ravel();s.kd=cKDTree(s.X)
        if rand:
            b,w=rand;H=s.fein(np.linspace(0,s.t1,481),Z);R=[];D=[]
            for i in range(nz):
                q=H[i][::-1];l=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))]);d=np.concatenate([[0,5,10,15,19,b-2.6,b-.9,b+.9,b+2.6,b+8,b+15],np.linspace(b+24,l[-1],ns)]);R.append(np.stack([np.interp(d,l,q[:,0]),np.interp(d,l,q[:,1]),np.full(len(d),Z[i])],1));D.append(d)
            R=np.stack(R);D=np.stack(D);Q=np.concatenate([R,R[:,-2::-1]*[-1,1,1]],1);D=np.concatenate([D,D[:,-2::-1]],1);n=s._n(Q);s.netz=Q-n*(math.tan(rad(w))*1.5*np.log1p(np.exp((b-D)/1.5)))[...,None]
    def _n(s,Q):n=netz_normalen(Q);return n*np.where(n[...,1:2]>0,1,-1)
    def y(s,x,z):
        """y der Flaeche ueber (x,z)"""
        x,z=np.broadcast_arrays(np.asarray(x,float),np.asarray(z,float));d,i=s.kd.query(np.stack([x.ravel(),z.ravel()],1),k=4);w=1/(d+1e-3)**2;return (np.sum(s.Y[i]*w,1)/w.sum(1)).reshape(x.shape)
    def _tafel(s):
        if not hasattr(s,'_b'):
            T=np.linspace(-s.t1,s.t1,641);Z=np.linspace(s.z0,s.z1,181);F=s.fein(T,Z);A=np.concatenate([F,np.repeat(Z[:,None,None],641,1)],2);l=np.concatenate([np.zeros((181,1)),np.cumsum(np.linalg.norm(np.diff(F,axis=1),axis=2),axis=1)],1);a=l-l[:,320:321];t=_abl(A,1);t/=np.linalg.norm(t,axis=2,keepdims=True);L=a[:,-1]
            from scipy.interpolate import RegularGridInterpolator as RG
            B=np.arange(-float(L.max())-1,float(L.max())+2,1.);C=np.stack([np.stack([np.interp(B,a[i],A[i,:,k]) for k in range(3)],1) for i in range(181)]);s._b=(cKDTree(A.reshape(-1,3)),A.reshape(-1,3),a.ravel(),t.reshape(-1,3),Z,L,RG((Z,B),C,bounds_error=False,fill_value=None))
        return s._b
    def bogen(s,V):
        """(Bogenlaenge ab Mitte mit Vorzeichen von x, Abstand zur Aussenkante) je Punkt"""
        kd,A,a,t,Z,L,_=s._tafel();V=np.asarray(V,float);i=kd.query(V)[1];b=a[i]+np.sum((V-A[i])*t[i],1);return b,np.interp(V[:,2],Z,L)-np.abs(b)
    def punkt(s,b,z):return s._tafel()[6](np.stack([np.asarray(z,float),np.asarray(b,float)],1))
    def auflegen(s,g,mitte,winkel,mat='alu',h=0.):
        """Teil (x = Leserichtung, y hoch, z = Dicke) verzerrungsfrei auf die Vorderseite legen; mitte=(Bogenlaenge, z), winkel = Anstieg in Leserichtung"""
        for x0 in np.arange(g.V[:,0].min()+6,g.V[:,0].max()-1,11.):g=randreihe(g,lambda V:V[:,0]-x0,0.);g.N=None
        c,w=math.cos(rad(winkel)),math.sin(rad(winkel));V=g.V;f=lambda a,b:s.punkt(mitte[0]-(a*c-b*w),mitte[1]+a*w+b*c);q=f(V[:,0],V[:,1]);n=np.cross(f(V[:,0]+1,V[:,1])-f(V[:,0]-1,V[:,1]),f(V[:,0],V[:,1]+1)-f(V[:,0],V[:,1]-1));n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;o=np.sign(n[:,1].mean());n*=o;return P((Geo(q+n*(V[:,2:3]+h),g.T if o>0 else g.T[:,::-1],None if o<0 else g.UV),mat,None))
    def haut(s,versatz=0.):
        Q=s.netz
        if s.rand:n=s._n(Q);return netzhaut(Q+n*versatz,n)
        n=np.cross(np.gradient(Q,axis=1),np.gradient(Q,axis=0));n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;n*=np.where(n[...,1:2]>0,1,-1);g=grid(Q+n*versatz);k=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);g=g if np.sum(k[:,1])>0 else g.flip()
        kd=cKDTree((Q+n*versatz).reshape(-1,3));_,i=kd.query(g.V);g.N=n.reshape(-1,3)[i][g.T];g.UV=None;return g
    def blech(s,schnitte=(),dicke=1.8,rand=2.6,uv2=None,wo=None):
        """Vorderseite (+y), Rueckseite, Rollrand"""
        a=s.haut();b=s.haut(-dicke).flip()
        for f in schnitte:a=schneide(a,f);b=schneide(b,f)
        p=P();p.add(a,'lack',dict(uv2=uv2) if uv2 else None);p.add(b,'lack',dict(uv2=uv2) if uv2 else None);p+=rollrand(a,rand,wo=wo);return p
    def auf(s,g,mitte,quer,hoch,mat='chrom',h=0.):
        """flaches Teil (lokal x quer, y hoch, z = Abstand von der Flaeche, mm) auf die Vorderseite legen; mitte=(x,z), quer/hoch = 2D-Richtungen in (x,z)"""
        for x0 in np.arange(g.V[:,0].min()+7,g.V[:,0].max()-1,7.):g=randreihe(g,lambda V:V[:,0]-x0,0.);g.N=None       # fein genug teilen, damit sich das Teil ueber die Woelbung legt
        V=g.V;x=mitte[0]+V[:,0]*quer[0]+V[:,1]*hoch[0];z=mitte[1]+V[:,0]*quer[1]+V[:,1]*hoch[1];y=s.y(x,z);e=2.;nx=-(s.y(x+e,z)-s.y(x-e,z))/(2*e);nz=-(s.y(x,z+e)-s.y(x,z-e))/(2*e);n=np.stack([nx,np.ones_like(nx),nz],1);n/=np.linalg.norm(n,axis=1,keepdims=True)
        g=Geo(np.stack([x,y,z],1)+n*(V[:,2:3]+h),g.T,g.UV);k=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);q=n[g.T].mean(1);flip=quer[0]*hoch[1]-quer[1]*hoch[0]>0;return P((g.flip() if flip else g,mat,None))
def zierleiste(pts,b=5.,h=2.4,mat='chrom'):
    """gewoelbte Zierleiste entlang einer Kurve (Punkte liegen auf dem Blech)"""
    return P((tube(resample(V3(pts),max(12,int(len(pts)))),b/2,10,caps='round'),mat,None))
# ================================================================ Trittbrett
def trittbrett(umriss,z0,z1,s=1,rand=13.,riefen=9,d=8.):
    """Alu-Wanne mit Gummimatte. umriss = Draufsicht rechts (x,y), Hoehe z0 (hinten) .. z1 (vorn) linear ueber y"""
    o=ccw(np.asarray(umriss,float));ya,yb=o[:,1].min(),o[:,1].max();k=(z1-z0)/(yb-ya);p=P()
    def leg(g):V=g.V.copy();V[:,2]+=z0+(V[:,1]-ya)*k;return Geo(V,g.T,g.UV,g.N)
    f=fillet(o,18,14,True);i1=inset(f,3.);p.add(leg(ext(f,-rand,0,1.1,[i1],k=2)),'alu');p.add(leg(ext(inset(f,1),-rand*.62,-rand*.62+2,.4,k=1)),'alu')
    m=inset(f,3.4);p.add(leg(ext(m,-rand*.6,-2.4,.8,k=1)),'gummi');xa,xb=m[:,0].min(),m[:,0].max();n=int((xb-xa-8)/d)
    for j in range(n+1):                                                        # Laengsriefen, an den Umriss gekuerzt
        x=xa+4+(xb-xa-8)*j/max(n,1);t=np.linspace(ya,yb,160);q=s_poly(np.full(160,x),t,m)<-3.4;idx=np.flatnonzero(q)
        if len(idx)<8:continue
        a,b=t[idx[0]],t[idx[-1]];p.add(leg(sweep(np.stack([np.full(2,x),V3([a,b]),np.full(2,-2.2)],1),V3([(-2,0),(2,0),(1.2,1.9),(-1.2,1.9)]),up=(0,0,1))),'gummi')
    for y in(ya+32,yb-32):
        t=np.linspace(xa,xb,80);q=t[s_poly(t,np.full(80,y),m)<-14]
        if len(q):p+=bolt(6,11,2.4,typ='slot').xf(t=(q.mean(),y,z0+(y-ya)*k-1.6))
    return p if s>0 else p.mir()
# ================================================================ Schwinge hinten (Kette im Kasten, Schlaeuche zum Motor)
def schwinge_hinten(PV,AR,FU,KETTE,gestaenge=True):
    """PV Lager, AR Achse, FU unteres Federbeinauge (x,y,z), KETTE = (oben,unten) Schlauchenden am Motor"""
    p=P();m='schwarz';PV=V3(PV,float);AR=V3(AR,float);p.add(rev(fillet([(17,-57),(20,-57),(20,57),(17,57)],.8,40),26).xf(AX,PV),m);za,ya=AR[2],AR[1]
    for s in(1,-1):
        pts=[PV+[s*50,-4,0],PV+[s*70,-40,-2],V3([s*82,ya+185,(PV[2]+za)/2+2]),V3([s*82,ya+49,za+4])];p.add(sweep(fillet(pts,45),rrect(20,30,8,20),up=(0,0,1)),m)
        o=fillet([(ya+57,za+20),(ya+57,za-14),(ya-35,za-14),(ya-41,za-8),(ya-41,za+10),(ya-35,za+16)],[6,6,5,3,3,5],20,True);p.add(ext(o,-3.4,3.4,1.2).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*80,0,0)),m)
        p+=onx(bolt(12,19,9,typ='hex' if s>0 else 'mutter'),(s*84,ya,za),s);p+=onx(P((lathe([(6.6,0),(12,0),(12,2.4),(6.6,2.4)],20,.4),'stahl',None)),(s*83,ya,za),s)
        p.add(tube([(s*88,ya,za),(s*88,ya-47,za)],3,10),'stahl');p.add(ext(rrect(16,20,3),-2,2,.6).xf(aim((0,-1,0)),(s*84,ya-43,za)),'stahl');p+=bolt(6,10,5,washer=False).xf(aim((0,-1,0)),(s*88,ya-45,za))
        p.add(tube([(s*82,FU[1],za+8),(s*82,FU[1],FU[2])],10,14),m);x=FU[0]-14;p.add(lathe([(12,min(76,x-2)),(12,x),(8,x+1)],20,1).xf(aim((s,0,0)),(0,FU[1],FU[2])),m)
        p.add(lathe([(9,33.5),(9,76)],20,0).xf(aim((s,0,0)),AR),'stahl')
    p.add(rev([(6,-84),(6,84)],14).xf(AX,AR),'stahl');p+=chaincase().xf(t=AR);p+=chainhose((50,ya+108,za+52),KETTE[0],-4);p+=chainhose((50,ya+108,za-55),KETTE[1],2)
    return p
# ================================================================ Kleinteile
def ochsenauge(s=1):
    """Lenkerendenblinker: Achse z nach aussen, y in Fahrtrichtung, x hoch; Ursprung = Lenkerende. Elfenbeinfarbenes Gehaeuse, ovale Glaeser vorn und hinten"""
    p=P();n=34;a=np.linspace(0,2*np.pi,n,endpoint=False);zc=23.;ca,sa=np.cos(a),np.sin(a);X=32.5*ca;Z=36.*sa*(1+.05*sa)
    pr=V3([(-9,.90),(-12.2,.905),(-12.6,.945),(-11.9,.978),(-9.5,.997),(-4,1.012),(4,1.012),(9.5,.997),(11.9,.978),(12.6,.945),(12.2,.905),(9,.90)]);Q=np.stack([np.stack([X*k,np.full(n,y),zc+Z*k],1) for y,k in pr],1);p.add(aussen(grid(Q,True,False)),'dekorw')
    p.add(rev([(0,-24),(12.6,-24),(13.4,-22),(13.6,-16),(14.6,-12),(18,-7)],28),'dekorw')
    R=np.concatenate([[1.],np.linspace(.955,.10,13),[0.]]);H=26.5*np.maximum(1-R**4.2,0)**.52;H[1:-1]+=np.where(np.arange(13)%2==0,.45,-.35)*np.clip((1-R[1:-1])*8,0,1);D=np.stack([np.stack([X*.91*r,np.full(n,h),zc+Z*.91*r],1) for r,h in zip(R,H)],1)
    for e in(1,-1):
        g=grid(D*[1,e,1]+[0,e*11.6,0],True,False);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);p.add(g if np.sum(f[:,1])*e>0 else g.flip(),'blinker')
        for z in(zc-25.5,zc+26.5):p+=P((lathe([(3.4,-4),(3.4,1.2),(2.6,2.),(0,2.)],16,.4).xf(aim((0,e,0)),(0,e*(11.6+15.2),z)),'stahl',None),(ext(rrect(5.4,.9,.1),1.6,2.15,.05,k=1,bot=False).xf(aim((0,e,0)),(0,e*(11.6+15.2),z)),'schwarz',None))
    return p
def hupe_gitter(r=27):
    """verchromtes Rundgitter unter dem Scheinwerfer, Achse z nach vorn"""
    p=P();p.add(lathe([(r-3,-14),(r+3.6,-14),(r+3.6,-2),(r,2.4),(r-3,3)],40,1),'schwarz');p.add(rev(fillet([(r-1,0),(r-3,4.5),(r-8,7),(0,9)],[0,2,8,0],20),40),'chrom')
    for x in(-10,0,10):p.add(ext(rrect(5,2*math.sqrt((r-5)**2-x*x)*.8,2.4),7.4-abs(x)*.05,9.6-abs(x)*.12,.3).xf(t=(x,0,-.4)),'schwarz')
    return p
def lampenring(rc,ru,rn,a=93.,b=84.,n=3.2,lc=None,ln=None,rk=70.5,tief=9.,m=68):
    """Blechmaske der Vogelserie: 3 mm Lippe im Blechmund, glatter Trichter bis zum runden Chromring. rc/ru/rn = Mitte, hoch, nach vorn der Mundebene; lc/ln = Lampe; rk = Trichterende"""
    rc,ru,rn=V3(rc,float),V3(ru,float),V3(rn,float);X=V3([1,0,0]);t=np.linspace(0,2*np.pi,m,endpoint=False)
    # gleichmaessig ueber den Umfang verteilt, damit die Ecken rund bleiben
    w=np.linspace(0,2*np.pi,1441);q=np.stack([a*np.sign(np.cos(w))*np.abs(np.cos(w))**(2/n),b*np.sign(np.sin(w))*np.abs(np.sin(w))**(2/n)],1);q=resample(q,m+1)[:-1];N=np.roll(q,-1,0)-np.roll(q,1,0);N=np.stack([N[:,1],-N[:,0]],1);N/=np.linalg.norm(N,axis=1,keepdims=True)
    R=[rc+(q-N*e)[:,:1]*X+(q-N*e)[:,1:]*ru+(rn if s>-9 else V3([0,1,0]))*s for e,s in((3.2,-16),(2.6,-5.6),(-.5,-5.3),(-1.,-3.6),(-.5,-1.4),(.9,-.1),(2.6,-.1),(4.2,-1.4),(5.6,-3.8))]
    d=R[-1]-lc;d=d-ln*np.sum(d*ln,1,keepdims=True);d/=np.linalg.norm(d,axis=1,keepdims=True);E=lc+d*rk+ln*tief
    for k in(.12,.28,.46,.64,.82,.95,1.):R.append(R[8]+(E-R[8])*k+rn*(-7.*math.sin(math.pi*k)*(1-.35*k)))
    R+=[E-d*1.2-ln*1.2,E-d*1.4-ln*(tief+6)];g=grid(np.stack(R,1),True,False);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);v=k.mean(1)-rc;i=(v@rn>-2.5)&(v@rn<3);return P((g if np.sum(f[i]@rn)>0 else g.flip(),'schwarz',None))
def hupe_rund(d=62):
    """gewoelbte Alukappe mit sechs schraegen Schlitzen im Gummiring, Achse z nach vorn"""
    r=d/2;p=P();p.add(lathe([(r-3,-16),(r+4,-16),(r+4,-1.5),(r+2.2,2.2),(r-.6,2.6)],44,1.2),'gummi');q=[(r-.2,1.6),(r-.6,3.2),(r-2.2,4.4)];h=lambda x,y:4.4+5.6*(1-(x*x+y*y)/(r-2.2)**2);p.add(rev(q+[(t*(r-2.2),h(t*(r-2.2),0)) for t in(.85,.7,.55,.4,.25,.1,0)],44),'alu')
    for x,y0,y1 in((-17,-13,7),(-8.5,-3,22),(0,-1.5,25),(8.5,-3,22),(17,-9,13),(-12.5,-20,-9),(-4,-25,-7),(4.5,-25,-7),(13,-20,-13)):
        t=np.linspace(y0,y1,9);V=np.stack([np.full(9,x),t,h(x,t)],1);N=np.stack([np.full(9,x*11.2/(r-2.2)**2),t*11.2/(r-2.2)**2,np.ones(9)],1);p.add(schiene(V,N,[(-1.5,-.3),(1.5,-.3),(1.3,.22),(-1.3,.22)]),'schwarz');p.add(schiene(V+[-2.,0,0],N,[(-.8,-.4),(.8,-.4),(.3,.5),(-.4,.45)]),'alu')
    return p.xf(rotm((0,0,1),12))
def lampenrahmen(b=166,h=160,r=74,tief=11):
    """schwarzer Rahmen mit Sonnenrand um den runden Scheinwerfer, Achse z nach vorn, y oben"""
    o=fillet([(-b/2,-h/2),(b/2,-h/2),(b/2,h/2),(-b/2,h/2)],[70,70,40,40],16,True);p=P();c=circle(r,64);n=96;aussen=resample(o,n,True);w=np.arctan2(aussen[:,1],aussen[:,0]);ci=np.stack([np.cos(w),np.sin(w)],1)
    vor=lambda y:tief+10*sstep(-.1,1,y/(h/2));rows=[np.concatenate([aussen,np.full((n,1),-6.)],1),np.concatenate([aussen*1.012,vor(aussen[:,1])[:,None]-2.4],1),np.concatenate([aussen*.996,vor(aussen[:,1])[:,None]],1),np.concatenate([aussen*.972,vor(aussen[:,1])[:,None]-1.2],1)]
    q=aussen*.94;inn=np.where((np.linalg.norm(q,axis=1)<r+6)[:,None],ci*(r+2.5),q);rows+=[np.concatenate([inn*.5+q*.5,vor(aussen[:,1])[:,None]*.72],1),np.concatenate([ci*(r+1.5),np.full((n,1),8.)],1),np.concatenate([ci*r,np.full((n,1),2.)],1),np.concatenate([ci*r,np.full((n,1),-6.)],1)];g=grid(np.stack(rows),False,True);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);v=k.mean(1);aus=np.linalg.norm(v[:,:2],axis=1)>r+12;g=g if np.sum(f[aus][:,2])>0 else g.flip();p.add(g,'schwarz')
    for x,y in((-b/2+16,h/2-16),(b/2-16,h/2-16)):p+=bolt(5,8,2.,typ='slot').xf(t=(x,y,tief*.86))
    return p
