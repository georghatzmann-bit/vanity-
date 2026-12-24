#!/usr/bin/env python3
"""Gemeinsame Bauteile der Simson-"Vogelserie" (Schwalbe, Star, Habicht ...). Alles in Millimetern, x rechts, y vorn, z oben, Ursprung Boden Mitte.
Blechtechnik: Ein Blech ist die Nullflaeche eines glatten Feldes fn(x,y,z) (negativ innen). blech() zieht die Netzpunkte exakt auf die Flaeche, nimmt die
Normalen aus dem Gradienten (keine Beulen in der Spiegelung), schneidet an Kurven ab, setzt die Innenseite dahinter und legt den Rollrand um.
  Kotfluegel  kotfluegel_vorn(KF)            Rundbug mit zwei Laengssicken, KF = Tabelle Ruecken/Rand/Breite
  Gabel       traeger(PV,...), langschwinge(PV,A), federbeine_vorn(B,oben,unten)   Knoten nach Vertrag (docs/ARCHITEKTUR.md, ERWEITERUNG 1)
  Beinschild  Beinschild(EBENEN)             Blechflaeche aus Hoehenschnitten: .netz .y(x,z) .blech(...) .auf(...) fuer Schriftzuege
  Trittbrett  trittbrett(umriss,...)         Alu-Wanne mit Riefengummi
  Hinten      schwinge_hinten(PV,AR,FU,KETTE), Kleinteile ochsenauge(), hupe_gitter(), lampenrahmen(), lampenrahmen()"""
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
def sicke(y,z,a,b,r0,r1,h):
    """gepraegte Laengssicke in der Seitenansicht: Hoehe h, Breite laeuft von r0 (bei a) auf r1 (bei b)"""
    ax,ay=a;bx,by=b;ex,ey=bx-ax,by-ay;t=np.clip(((y-ax)*ex+(z-ay)*ey)/(ex*ex+ey*ey),0,1);r=r0+(r1-r0)*t;d=np.sqrt((y-ax-ex*t)**2+(z-ay-ey*t)**2)/r;return h*(r/r0)**.7*np.maximum(1-d*d,0)**2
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
def blech(fn,lo,hi,schnitte=(),h=4.,tris=12000,innen=2600,rand=2.4,dicke=1.8,uv2=None,mat='lack',wo=None,halb=False,linien=(),teiler=()):
    """linien = Funktionen(V), an deren Nullstellen eine Netzkante liegen soll (Praegungen). teiler = Funktionen(V), die das Netz schon VOR dem Schnitt teilen (enge Schnittkurven auf flachem Blech). -> P: Aussenhaut, Innenhaut, Rollrand. halb=True: nur x>0 rechnen und spiegeln (Mittelnaht deckungsgleich)"""
    lo=V3(lo,float);hi=V3(hi,float)
    def haut(f,t,hh):
        g=ziehen(sdf_geo(f,lo,hi,hh,tris=t),f)
        for s in teiler:g=randreihe(g,s,0.)
        if len(teiler):g=ziehen(g,f)
        for s in schnitte:g=schneide(g,s)
        if halb:g=schneide(g,lambda V:-V[:,0]);g=join([g,g.mir()]);g=clean(g,5e-3)
        return g
    a=haut(fn,tris,h);kante=a
    for s in schnitte:a=randreihe(a,s)
    for s in linien:a=randreihe(a,s,0.)
    if len(linien):a=ziehen(a,fn)
    p=P();p.add(a,mat,dict(uv2=uv2) if uv2 else None)
    if rand:p+=rollrand(kante,rand,wo=wo,mat=mat)
    if innen:p.add(haut(lambda x,y,z:fn(x,y,z)+dicke,innen,h*1.5).flip(),mat)
    return p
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
def gummilager(ort,s=1,r=15):
    """Gummitopf mit Scheibe und Mutter an der Kotfluegelflanke"""
    p=P();p.add(lathe([(0,-3),(r,-3),(r,4),(r-3,7),(8,7.5),(0,7.5)],28,1.4),'gummi');p.add(rev([(10.5,7),(10.5,9),(5,9)],24),'stahl');p+=bolt(6,10,5).xf(t=(0,0,9));return p.xf(aim((s,0,0)),V3(ort,float)*[s,1,1])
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
    """Blechflaeche aus waagerechten Schnitten: EB={z:[(x,y)...]} von der Mitte (x=0) bis zur Aussenkante, je Ebene gleich viele Punkte. Beide Richtungen C2-glatt"""
    def __init__(s,EB,ns=38,nz=60):
        z=np.array(sorted(EB));K=np.array([EB[k] for k in z],float);M=np.concatenate([K[:,:0:-1]*[-1,1],K],1);t=np.arange(-(K.shape[1]-1),K.shape[1],dtype=float);s.fs=CubicSpline(t,M,axis=1);s.z0,s.z1=z[0],z[-1];s.zc=z;s.t1=t[-1]
        s.fein=lambda tt,zz:CubicSpline(z,s.fs(tt),axis=0)(zz);T=np.linspace(-s.t1,s.t1,2*ns+1);Z=np.linspace(z[0],z[-1],nz);Q=s.fein(T,Z);s.netz=np.concatenate([Q,np.repeat(Z[:,None,None],len(T),1)],2)
        F=s.fein(np.linspace(-s.t1,s.t1,321),np.linspace(z[0],z[-1],241));ZZ=np.repeat(np.linspace(z[0],z[-1],241)[:,None],321,1);s.X=np.stack([F[...,0].ravel(),ZZ.ravel()],1);s.Y=F[...,1].ravel();s.kd=cKDTree(s.X)
    def y(s,x,z):
        """y der Flaeche ueber (x,z)"""
        x,z=np.broadcast_arrays(np.asarray(x,float),np.asarray(z,float));d,i=s.kd.query(np.stack([x.ravel(),z.ravel()],1),k=4);w=1/(d+1e-3)**2;return (np.sum(s.Y[i]*w,1)/w.sum(1)).reshape(x.shape)
    def haut(s,versatz=0.):
        Q=s.netz;n=np.cross(np.gradient(Q,axis=1),np.gradient(Q,axis=0));n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;n*=np.where(n[...,1:2]>0,1,-1);g=grid(Q+n*versatz);k=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);g=g if np.sum(k[:,1])>0 else g.flip()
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
    """Lenkerendenblinker: Achse z nach aussen, Ursprung = Lenkerende. Leuchtet nach vorn und hinten"""
    p=P();n=28;zs=np.linspace(-12,54,18);t=(zs-21)/33;w=np.sqrt(np.maximum(1-np.abs(t)**2.5,0));p.add(rev([(0,-20),(12.5,-20),(13.5,-16),(15,-10)],n),'schwarz')
    a=np.linspace(0,2*np.pi,41);Q=np.stack([np.stack([30.*q*np.cos(a),24.*q*np.sin(a),np.full(41,z)],1) for q,z in zip(np.maximum(w,.02),zs)]);k=np.cos(a)[None,:,None]
    g=grid(Q);f=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);m=g.V[g.T].mean(1)-[0,0,21];g=g if np.sum(f*m)>0 else g.flip()
    for f,m,s in((lambda V:9.5-np.abs(V[:,1]),'blinker',V3([1,1,1.])),(lambda V:np.abs(V[:,1])-9.7,'dekorw',V3([1.02,1,1.02]))):t=schneide(g,f);p.add(Geo((t.V-[0,0,21])*s+[0,0,21],t.T),m)
    for e in(1,-1):
        for z in range(2,42,5):x=28*math.sqrt(max(1-abs((z-21)/33)**2.5,0))*.62;yy=24*math.sqrt(max(1-abs((z-21)/33)**2.5,0))*.8;p.add(tube([(-x,e*yy,z),(0,e*(yy+4.6),z),(x,e*yy,z)],.9,5,fil=18,caps=None),'blinker')
    return p
def hupe_gitter(r=27):
    """verchromtes Rundgitter unter dem Scheinwerfer, Achse z nach vorn"""
    p=P();p.add(lathe([(r-3,-14),(r+3.6,-14),(r+3.6,-2),(r,2.4),(r-3,3)],40,1),'schwarz');p.add(rev(fillet([(r-1,0),(r-3,4.5),(r-8,7),(0,9)],[0,2,8,0],20),40),'chrom')
    for x in(-10,0,10):p.add(ext(rrect(5,2*math.sqrt((r-5)**2-x*x)*.8,2.4),7.4-abs(x)*.05,9.6-abs(x)*.12,.3).xf(t=(x,0,-.4)),'schwarz')
    return p
def lampenrahmen(b=166,h=160,r=74,tief=11):
    """schwarzer Rahmen mit Sonnenrand um den runden Scheinwerfer, Achse z nach vorn, y oben"""
    o=fillet([(-b/2,-h/2),(b/2,-h/2),(b/2,h/2),(-b/2,h/2)],[70,70,40,40],16,True);p=P();c=circle(r,64);n=96;aussen=resample(np.concatenate([o,o[:1]]),n,False)[:-1] if False else resample(o,n,True);w=np.arctan2(aussen[:,1],aussen[:,0]);ci=np.stack([np.cos(w),np.sin(w)],1)
    vor=lambda y:tief+10*sstep(-.1,1,y/(h/2));rows=[np.concatenate([aussen,np.full((n,1),-6.)],1),np.concatenate([aussen*1.012,vor(aussen[:,1])[:,None]-2.4],1),np.concatenate([aussen*.996,vor(aussen[:,1])[:,None]],1),np.concatenate([aussen*.972,vor(aussen[:,1])[:,None]-1.2],1)]
    q=aussen*.94;inn=np.where((np.linalg.norm(q,axis=1)<r+6)[:,None],ci*(r+2.5),q);rows+=[np.concatenate([inn*.5+q*.5,vor(aussen[:,1])[:,None]*.72],1),np.concatenate([ci*(r+1.5),np.full((n,1),8.)],1),np.concatenate([ci*r,np.full((n,1),2.)],1),np.concatenate([ci*r,np.full((n,1),-6.)],1)];g=grid(np.stack(rows),False,True);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);v=k.mean(1);aus=np.linalg.norm(v[:,:2],axis=1)>r+12;g=g if np.sum(f[aus][:,2])>0 else g.flip();p.add(g,'schwarz')
    for x,y in((-b/2+16,h/2-16),(b/2-16,h/2-16)):p+=bolt(5,8,2.,typ='slot').xf(t=(x,y,tief*.86))
    return p
