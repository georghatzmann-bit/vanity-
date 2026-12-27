"""Gemeinsame Einzelteile der Wahrzeichen: Bodenbelaege, Moebel, Gruen, Lampen, Fahnen, Fenster."""
import json,math,random
import numpy as np
from shapely.geometry import Polygon,LineString,box as sbox,MultiPolygon,Point
from shapely.ops import unary_union
from shapely.affinity import affine_transform
from shapely.prepared import prep
from wz_lib import *
SD=json.load(open(OUT+'/tex/schilder.json'))
ANT=srgb('#2b2d30');ANT2=srgb('#1c1d1f');GOLD=srgb('#ffa900');ROT=srgb('#c00d26')
def geoms(P):return [q for q in (P.geoms if hasattr(P,'geoms') else [P]) if q.geom_type=='Polygon' and q.area>1e-6] if not P.is_empty else []
def tafel(b,n,x0,x1,z0,z1,y=0.,mat='schilder',c=None,sp=False):
    """Bild aus dem Atlas, Vorderseite -Y"""
    u0,v0,u1,v1,_=SD[n]
    if sp:u0,u1=u1,u0
    b.poly([(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)],mat,c,uv=[(u0,-v1),(u1,-v1),(u1,-v0),(u0,-v0)])
def tafelb(b,n,w,z0,x=0.,y=0.,mat='schilder',rahmen=.02,cr=ANT,tief=.05,c=None,h=None):
    """Tafel mit Rahmenkasten, Breite w, mittig um x, Unterkante z0"""
    h=h or w/SD[n][4];b.box(x-w/2-rahmen,x+w/2+rahmen,y,y+tief,z0-rahmen,z0+h+rahmen,'lack',cr,bev=min(.008,tief*.2));tafel(b,n,x-w/2,x+w/2,z0,z0+h,y-.004,mat,c);return h
# --- Boden
def belag(b,poly,mat,hz,c=None,dz=0.,raster=2.,uvs=1.,kante=0.,ck=None,rot=0.):
    """Flaeche auf dem Gelaende: poly in lokalen XY, hz(x,y)=Hoehe; kante>0: senkrechte/geneigte Schuerze nach unten"""
    P=poly if hasattr(poly,'geom_type') else Polygon(poly);P=P.buffer(0);x0,y0,x1,y1=P.bounds;pp=prep(P);co,si=math.cos(rot),math.sin(rot)
    for i in range(int(math.floor(x0/raster)),int(math.ceil(x1/raster))):
        for j in range(int(math.floor(y0/raster)),int(math.ceil(y1/raster))):
            q=sbox(i*raster,j*raster,(i+1)*raster,(j+1)*raster)
            if not pp.intersects(q):continue
            for g_ in geoms(q if pp.contains(q) else P.intersection(q)):
                e=np.array(g_.exterior.coords)[:-1];e=e if g_.exterior.is_ccw else e[::-1];hs=[np.array(h.coords)[:-1] for h in g_.interiors]
                A=np.concatenate([e]+hs);z=np.array([hz(*p) for p in A])+dz;V3=np.c_[A,z];n=len(e)
                U=np.c_[A[:,0]*co-A[:,1]*si,A[:,0]*si+A[:,1]*co]*uvs
                if len(A)==4:F=np.array([[0,1,2],[0,2,3]])
                elif len(A)==3:F=np.array([[0,1,2]])
                else:
                    F=earcut.triangulate_float64(A,np.cumsum([len(r) for r in [e]+hs]).astype(np.uint32)).reshape(-1,3).astype(int)
                    d1=A[F[:,1]]-A[F[:,0]];d2=A[F[:,2]]-A[F[:,0]];k=d1[:,0]*d2[:,1]-d1[:,1]*d2[:,0];F=np.where((k<0)[:,None],F[:,::-1],F)
                d=.15;N=np.array([unit((-(hz(p[0]+d,p[1])-hz(p[0]-d,p[1]))/(2*d),-(hz(p[0],p[1]+d)-hz(p[0],p[1]-d))/(2*d),1)) for p in A]);b.tris(V3,N,U,col(c),F,mat)
    if kante:
        for g_ in geoms(P):
            for r in [g_.exterior]+list(g_.interiors):
                q=np.array(LineString(r.coords).segmentize(raster).coords);q=q if r.is_ccw else q[::-1]
                if r is not g_.exterior:q=q[::-1]
                for a,e in zip(q[:-1],q[1:]):
                    za,ze=hz(*a)+dz,hz(*e)+dz;t=unit(e-a);o=np.array([t[1],-t[0]])*kante*.6;b.poly([(*(a+o),za-kante),(*(e+o),ze-kante),(*e,ze),(*a,za)],mat,ck or c)
def linie(b,pf,w,hz,dz=.012,mat='markierung',c=None,strich=None):
    """Bodenmarkierung entlang Pfad; strich=(an,aus) gestrichelt"""
    L=LineString(pf);S=[L]
    if strich:
        from shapely.ops import substring
        a,o=strich;S=[substring(L,k*(a+o),min(k*(a+o)+a,L.length)) for k in range(int(L.length/(a+o))+1) if k*(a+o)<L.length-.05]
    for s in S:belag(b,s.buffer(w/2,cap_style=2,join_style=2),mat,hz,c,dz)
def bodentext(b,txt,h,M2,hz,dz=.012,font='Inter-Bold',strecken=1.,mat='markierung',c=None):
    """Schrift auf dem Boden; M2=(x,y,winkel Grad) der Grundlinienmitte"""
    F,(w,cap)=schrift(txt,font);k=h/cap;a=math.radians(M2[2]);ca,sa=math.cos(a),math.sin(a);kx=k/strecken
    for g_ in F:belag(b,affine_transform(affine_transform(g_,[kx,0,0,k,-w*kx/2,0]),[ca,-sa,sa,ca,M2[0],M2[1]]),mat,hz,c,dz)
def pfeil(b,x,y,w,hz,l=2.6,dz=.012,art='g',mat='markierung',c=None):
    """Fahrbahnpfeil, zeigt in Richtung w (Grad, 0=+X)"""
    P=Polygon([(0,-.075),(l*.6,-.075),(l*.6,-.32),(l,0),(l*.6,.32),(l*.6,.075),(0,.075)]);a=math.radians(w);belag(b,affine_transform(P,[math.cos(a),-math.sin(a),math.sin(a),math.cos(a),x,y]),mat,hz,c,dz)
def rund(pf,r,n=6):
    """Ecken eines Pfads ausrunden"""
    P=[np.asarray(p,float) for p in pf];o=[P[0]]
    for i in range(1,len(P)-1):
        a,p,e=P[i-1],P[i],P[i+1];d1,d2=np.linalg.norm(a-p),np.linalg.norm(e-p);k=min(r,d1*.49,d2*.49);s,t=p+(a-p)/d1*k,p+(e-p)/d2*k
        for j in range(n+1):u=j/n;o.append((1-u)**2*s+2*u*(1-u)*p+u*u*t)
    return o+[P[-1]]
def bord(b,pf,hz,w=.12,h=.12,mat='bordstein',c=None,teil=1.0,zu=False,kol=None):
    """Bordstein (Oberkante h ueber hz) mit Fuge je Stein; Vorderkante (Fase) rechts vom Pfad"""
    L=LineString(list(pf)+([pf[0]] if zu else []));C=np.array(L.coords);C=C[np.r_[True,np.linalg.norm(np.diff(C,axis=0),axis=1)>1e-4]];u=np.r_[0,np.cumsum(np.linalg.norm(np.diff(C,axis=0),axis=1))];v=np.diff(C,axis=0)
    # Fuge an jeder Ecke ab 14 Grad: sonst kuerzt ein gerader Stein die Ecke ab und das Beet schaut aussen heraus
    K=[0.]+[u[i] for i in range(1,len(C)-1) if abs(math.atan2(v[i-1][0]*v[i][1]-v[i-1][1]*v[i][0],v[i-1]@v[i]))>.24]+[u[-1]];D=np.concatenate([[0.]]+[np.linspace(a,e,max(1,round((e-a)/teil))+1)[1:] for a,e in zip(K,K[1:])]);n=len(D)-1;r=random.Random(int(L.length*100))
    for i in range(n):
        a=np.array(L.interpolate(D[i]).coords[0]);e=np.array(L.interpolate(D[i+1]).coords[0]);l=np.linalg.norm(e-a)
        if l<.02:continue
        t=(e-a)/l;nn=np.array([t[1],-t[0]]);za,ze=hz(*a),hz(*e);k=r.uniform(.86,1.06);cc=[q*k for q in (c or (1,1,1))[:3]];f=.004
        pr=[(-w,-.25),(0,-.25),(0,h-.025),(-.022,h),(-w,h)];A=[(*(a+t*f+nn*u),za+v) for u,v in pr];E_=[(*(e-t*f+nn*u),ze+v) for u,v in pr]
        for j in range(1,5):
            q=(j+1)%5
            if j==4:q=0
            b.poly([A[j],E_[j],E_[q],A[q]],mat,cc)
        b.poly(A,mat,cc);b.poly(E_[::-1],mat,cc)
        if kol:
            with b.at(None,kol):
                for j in range(1,5):q=(j+1)%5 if j<4 else 0;b.poly([A[j],E_[j],E_[q],A[q]],'k')
# --- Gruen
BL={'laub':(0,0),'buchs':(.5,0),'bluete':(0,.5),'gras':(.5,.5)}
def karte(b,p,n,g_,art,r,c=None,auf=None):
    """Blattkarte an p, Normale n, Groesse g_"""
    n=unit(n);t=unit(np.cross((0,0,1),n)) if abs(n[2])<.95 else V(1,0,0);a=r.uniform(0,6.28) if art!='gras' else 0;q=np.cross(n,t);tx=t*math.cos(a)+q*math.sin(a);ty=np.cross(n,tx);u,v=BL[art];h=g_/2;p=np.asarray(p,float)
    P=[p-tx*h-ty*h,p+tx*h-ty*h,p+tx*h+ty*h,p-tx*h+ty*h];k=r.uniform(.75,1.15);cc=[q_*k for q_ in (c or (1,1,1))];N=np.tile(unit(n*.7+V(0,0,.6)) if auf is None else auf,(4,1))
    b.tris(P,N,[(u+.01,-v-.49),(u+.49,-v-.49),(u+.49,-v-.01),(u+.01,-v-.01)],col(cc),[(0,1,2),(0,2,3)],'blatt')
def hecke(b,pf,w,h,hz,art='buchs',dichte=1.,seed=1,g_=.21,kern=(.92,.92,.92)):
    """Formhecke: Koerper mit Laubwand-Kachel (gewoelbt, unregelmaessig), Umriss durch viele kleine Blattkarten mit der Normale der Hecke"""
    r=random.Random(seed);L=LineString(pf);n=max(2,int(L.length/.55)+1);S=np.linspace(0,L.length,n);rg=[]
    prof=((-.50,-.1),(-.52,.12),(-.53,.45),(-.51,.78),(-.44,.93),(-.28,1.),(0,1.02),(.28,1.),(.44,.93),(.51,.78),(.53,.45),(.52,.12),(.50,-.1))
    for q in S:
        p=np.array(L.interpolate(q).coords[0]);e=np.array(L.interpolate(min(q+.15,L.length)).coords[0]);a=np.array(L.interpolate(max(q-.15,0)).coords[0]);t=unit(e-a);nn=np.array([t[1],-t[0]]);z=hz(*p);wl=.5*math.sin(q*1.9+seed)+.3*math.sin(q*4.3+seed*2.1)+.2*math.sin(q*9.1+seed*.7);k=1+.07*wl+r.uniform(-.05,.05);kh=1+.055*(.6*math.sin(q*1.3+seed*1.7)+.4*math.sin(q*5.2+seed))
        rg.append((p,nn,z,t,[V(*(p+nn*y*(w-.1)*(k+r.uniform(-.05,.05))),z+(h-.05)*u*(kh+r.uniform(-.03,.03) if u>.5 else 1)) for y,u in prof]))
    m=len(prof);P=np.array([v for g in rg for v in g[4]]);N=[];U=[]
    for i,g in enumerate(rg):
        for k in range(m):
            a_,e_=prof[max(k-1,0)],prof[min(k+1,m-1)];ty,tz=(e_[0]-a_[0])*w,(e_[1]-a_[1])*h;N.append(unit(V(*(g[1]*-tz),ty) if 1 else 0));U.append((S[i],sum(math.hypot((prof[x+1][0]-prof[x][0])*w,(prof[x+1][1]-prof[x][1])*h) for x in range(k))))
    N=np.array(N);F=[];mi=6;N=-N if N[mi][2]<0 else N
    for i in range(len(rg)-1):
        for k in range(m-1):
            q=(i*m+k,i*m+k+1,(i+1)*m+k+1,(i+1)*m+k);f=np.cross(P[q[1]]-P[q[0]],P[q[3]]-P[q[0]])@N[q[0]]
            F+=[(q[0],q[1],q[2]),(q[0],q[2],q[3])] if f>0 else [(q[2],q[1],q[0]),(q[3],q[2],q[0])]
    b.tris(P,N,np.array(U),col(kern),F,'pflanze')
    for g,s_ in((rg[0],-1),(rg[-1],1)):
        Q=np.array(g[4]);nn=V(*(g[3]*s_),0);c=Q.mean(0);Q=np.r_[Q,[c]];f=[(k,(k+1)%m,m) for k in range(m)];f=f if np.cross(Q[1]-Q[0],c-Q[0])@nn>0 else [(y,x,z) for x,y,z in f];b.tris(Q,np.tile(nn,(m+1,1)),np.c_[Q[:,:2]@g[1],Q[:,2]],col(kern),f,'pflanze')
    for _ in range(int(L.length*(w+2*h)*24*dichte)):
        i=r.uniform(0,len(rg)-1.001);k=r.uniform(.6,m-1.6);i0,k0=int(i),int(k);p=P[i0*m+k0]*(1-i%1)*(1-k%1)+P[i0*m+k0+1]*(1-i%1)*(k%1)+P[(i0+1)*m+k0]*(i%1)*(1-k%1)+P[(i0+1)*m+k0+1]*(i%1)*(k%1);nr=unit(N[i0*m+k0]*(1-k%1)+N[i0*m+k0+1]*(k%1))
        karte(b,p+nr*r.uniform(-.035,.035),nr+V(r.gauss(0,.45),r.gauss(0,.45),r.gauss(0,.45)),g_*r.uniform(.7,1.25),art,r,(.66,.74,.60),unit(nr+V(0,0,.25)))
    for _ in range(int(L.length*w*9*dichte)):                                    # Triebe oben: bricht die gerade Kante
        i=r.uniform(0,len(rg)-1.001);k=r.uniform(m*.36,m*.60);i0,k0=int(i),int(k);p=P[i0*m+k0]*(1-i%1)+P[(i0+1)*m+k0]*(i%1);karte(b,p+V(r.gauss(0,.05),r.gauss(0,.05),r.uniform(.02,.11)),V(r.gauss(0,1),r.gauss(0,1),.35),g_*r.uniform(.6,1.0),art,r,(.74,.84,.62),V(0,0,1))
def bluete(b,p,n,d,c):
    """Einzelne offene Bluete (fuenf Blaetter, 5 Dreiecke), Durchmesser d"""
    n=unit(n);t=unit(np.cross((0,0,1),n)) if abs(n[2])<.95 else V(1,0,0);q=np.cross(n,t);p=np.asarray(p,float);P=[p-n*d*.18]+[p+(t*math.cos(a)+q*math.sin(a))*d*.5 for a in np.arange(5)*1.2566]
    b.tris(P,np.tile(unit(n*.8+V(0,0,.35)),(6,1)),np.zeros((6,2)),col(c),[(0,1+i,1+(i+1)%5) for i in range(5)],'lack_matt')
def grasbusch(b,x,y,z,h,r,n=5,art='gras'):
    for i in range(n):
        a=i*math.pi/n+r.uniform(-.2,.2);N=V(math.cos(a),math.sin(a),0);t=V(-N[1],N[0],0);w=h*.95;p=V(x+r.uniform(-.06,.06),y+r.uniform(-.06,.06),z);u,v=BL[art];k=r.uniform(.8,1.1);le=N*r.uniform(-.12,.12)*h
        b.tris([p-t*w/2,p+t*w/2,p+t*w/2+V(0,0,h)+le,p-t*w/2+V(0,0,h)+le],np.tile(unit(N*.3+V(0,0,1)),(4,1)),[(u+.01,-v-.49),(u+.49,-v-.49),(u+.49,-v-.01),(u+.01,-v-.01)],col((k,k,k)),[(0,1,2),(0,2,3)],'blatt')
def busch(b,x,y,z,rad,r,art='buchs',n=None,flach=1.):
    b.dreh([(rad*.86*math.cos(t),rad*.86*flach*(1+math.sin(t))) for t in np.linspace(-1.5,1.5,8)],'pflanze',(.9,.9,.9),14,(x,y,z))
    g_=max(.17,min(.30,rad*.5))
    for _ in range(n or int(6.5*rad*rad*4/(g_*g_)*.55)):
        N=unit((r.gauss(0,1),r.gauss(0,1),r.gauss(.35,1)));p=V(x,y,z+rad*.88*flach)+N*V(rad,rad,rad*flach)*r.uniform(.84,.97)
        if p[2]<z+.03:continue
        karte(b,p,N+V(r.gauss(0,.45),r.gauss(0,.45),r.gauss(0,.3)),g_*r.uniform(.75,1.25),art,r,(.8,.86,.76) if art!='bluete' else None,unit(N+V(0,0,.25)))
def strauch(b,x,y,z,rad,r,art='laub',c=(.72,.82,.66)):
    """Lockerer Strauch ohne geschnittene Form (Rosen, Wildwuchs): kleiner dunkler Kern, Blattkarten in ungleichen Trieben bis ueber den Umriss hinaus"""
    b.dreh([(rad*.6*math.cos(t),rad*.75*(1+math.sin(t))) for t in np.linspace(-1.3,1.3,4)],'pflanze',(.55,.6,.5),7,(x,y,z));T_=[(unit((r.gauss(0,1),r.gauss(0,1),r.uniform(.1,1.3))),r.uniform(.85,1.4)) for _ in range(9)]
    for i in range(int(20+90*rad)):
        d,l=T_[i%9];N=unit(d+V(r.gauss(0,.3),r.gauss(0,.3),r.gauss(0,.25)));p=V(x,y,z+rad*.62)+N*rad*l*r.uniform(.55,1.);p[2]=max(p[2],z+.05)
        karte(b,p,N+V(r.gauss(0,.6),r.gauss(0,.6),r.gauss(.2,.4)),r.uniform(.17,.29),art,r,c,unit(N+V(0,0,.4)))
def kuebel(b,x,y,z,s=.5,h=.55,c=ANT,art='buchs',seed=1,mat='lack_matt'):
    with b.at(T(x,y,z)):
        b.cbox(0,0,0,s,s,h,mat,c,bev=.02,matt='erde');b.box(-s/2+.04,s/2-.04,-s/2+.04,s/2-.04,h-.02,h+.004,'erde',(1,1,1),ohne='z');r=random.Random(seed)
        if art=='gras':
            for i in range(3):grasbusch(b,r.uniform(-.12,.12)*s*2,r.uniform(-.12,.12)*s*2,h,r.uniform(.6,.85),r)
        else:busch(b,0,0,h-.05,s*.52,r,art)
# --- Moebel (nah/innen)
def tischbein(b,h,r=.03,c=ANT2):b.dreh([(.23,0),(.23,.012),(.05,.03),(r,.05),(r,h-.03),(.12,h-.012)],'lack',c,16)
def tisch(b,x,y,rz=0,l=.7,w=.7,h=.74,c=srgb('#c7a06b'),mat='holz_glatt',rund_=False,z=0.):
    with b.at(T(x,y,z,rz)):
        if rund_:b.dreh([(.0,h-.028),(l/2-.01,h-.028),(l/2,h-.02),(l/2,h-.006),(l/2-.006,h),(0,h)],mat,c,28)
        else:b.cbox(0,0,h-.03,l,w,.03,mat,c,bev=.006)
        for k in((0,) if l<1. else (-l*.32,l*.32)):
            with b.at(T(k,0,0)):tischbein(b,h-.02)
def stuhl(b,x,y,rz=0,c=srgb('#d9a227'),z=0.,bein=ANT2,mat='kunststoff'):
    """Schalenstuhl, Blick nach +Y"""
    with b.at(T(x,y,z,rz)):
        n=9;S=[]
        for i,(yy,zz,w) in enumerate(((.22,.445,.40),(.10,.440,.44),(-.08,.435,.45),(-.17,.455,.45),(-.215,.53,.44),(-.235,.64,.42),(-.25,.76,.38),(-.262,.82,.32))):
            S.append([(w/2*u,yy+.05*(u*u)*(1 if i>3 else 0),zz+.035*u*u*(1 if i<4 else .3)) for u in np.linspace(-1,1,n)])
        P=np.array(S);N=np.zeros_like(P);du=np.gradient(P,axis=1);dv=np.gradient(P,axis=0);N=np.cross(du,-dv);N/=np.linalg.norm(N,axis=2,keepdims=True)+1e-9
        F=[];m=len(S)
        for i in range(m-1):
            for j in range(n-1):a=i*n+j;F+=[(a,a+n,a+n+1),(a,a+n+1,a+1)]
        F=np.array(F);A=P.reshape(-1,3);nn=N.reshape(-1,3);q=A[F[0]];sg=np.cross(q[1]-q[0],q[2]-q[0])@nn[F[0][0]];F=F if sg>0 else F[:,::-1];U=A[:,:2]
        b.tris(A,nn,U,col(c),F,mat);b.tris(A-nn*.012,-nn,U,col(c),F[:,::-1],mat)
        for sx in(-1,1):
            for y0,y1 in((.14,.21),(-.12,-.22)):b.rohr((sx*.15,y0,.435),(sx*.20,y1,0),.011,'metall_matt',bein,6)
def hocker(b,x,y,h=.76,c=srgb('#33363a'),z=0.):
    with b.at(T(x,y,z)):b.dreh([(.20,0),(.20,.012),(.03,.03),(.024,.05),(.024,h-.05),(.17,h-.04),(.185,h-.02),(.18,h),(0,h+.004)],'lack',c,18);b.dreh([(.13,.27),(.14,.28),(.13,.29)],'chrom',None,16)
def sitzbank(b,x,y,l,rz=0,c=srgb('#7a3b22'),cs=srgb('#c7a06b'),z=0.,hoch=1.05):
    """Polsterbank mit Rueckenlehne, Sitz nach -Y"""
    with b.at(T(x,y,z,rz)):
        b.box(-l/2,l/2,-.46,.10,0,.36,'holz_glatt',cs,bev=.01);n=max(1,round(l/.62));w=l/n
        for i in range(n):
            a=-l/2+i*w;b.box(a+.006,a+w-.006,-.49,.0,.36,.46,'stoff',c,bev=.03)
            with b.at(T(0,.0,.46,0,-7)):b.box(a+.006,a+w-.006,-.045,.045,0,hoch-.52,'stoff',c,bev=.03)
        b.box(-l/2,l/2,.05,.12,.36,hoch,'holz_glatt',cs,bev=.008)
def pendel(b,x,y,zd,zl,c=srgb('#1c1d1f'),r=.17,art=0):
    b.rohr((x,y,zl),(x,y,zd),.004,'lack_matt',ANT2,5,deckel=False)
    if art==0:b.dreh([(r,0),(r*.96,.06),(r*.6,.17),(.03,.22),(.02,.27)],'lack',c,22,(x,y,zl-.2));b.dreh([(0,.075),(r*.62,.075),(r*.66,.09)][::1],'leucht_warm',None,18,(x,y,zl-.2));b.poly([(x+r*.93*math.cos(t),y+r*.93*math.sin(t),zl-.185) for t in np.linspace(0,-2*math.pi,19)[:-1]],'leucht_warm')
    else:b.dreh([(.02,-.11),(.10,-.09),(.14,-.02),(.14,.03),(.09,.10),(.02,.12)],'leucht_warm',None,18,(x,y,zl-.1))
def schirm(b,x,y,z,c,r=1.6,h=2.45,n=8,offen=True):
    """Sonnenschirm mit Volant"""
    with b.at(T(x,y,z)):
        b.dreh([(.32,0),(.32,.05),(.06,.09),(.026,.10),(.026,h+.05),(0,h+.12)],'lack',srgb('#c9ccce'),16)
        t=np.linspace(0,2*np.pi,n+1)+math.pi/n;m=6
        for k in range(n):
            a,e=t[k],t[k+1];g_=[]
            for i in range(m+1):
                f=i/m;zz=h-.62*f-.07*math.sin(math.pi*f)*1;row=[]
                for j in range(5):
                    u=j/4;p=V(math.cos(a),math.sin(a),0)*(1-u)+V(math.cos(e),math.sin(e),0)*u;q=p*r*f;row.append((q[0],q[1],zz-.05*math.sin(math.pi*u)*f))
                g_.append(row)
            q=p=None;g2=np.array(g_);lo=g2[-1]+[0,0,-.17];lo[:,2]+=.03*np.array([0,1,0,1,0]);P=np.concatenate([g2,lo[None]]).reshape(-1,3);du=np.gradient(P.reshape(m+2,5,3),axis=1);dv=np.gradient(P.reshape(m+2,5,3),axis=0);N=np.cross(dv,du);N/=np.linalg.norm(N,axis=2,keepdims=True)+1e-9;N[0]=(0,0,1);N*=np.sign(N[...,2:3]+1e-3);F=[]
            for i in range(m+1):
                for j in range(4):o=i*5+j;F+=[(o,o+5,o+6),(o,o+6,o+1)]
            F=np.array(F)[1:];nn=N.reshape(-1,3);T_=P[F];cr=np.cross(T_[:,1]-T_[:,0],T_[:,2]-T_[:,0]);rad=T_.mean(1);rad=np.c_[rad[:,:2],np.full(len(rad),.8)];F=np.where((np.einsum('ij,ij->i',cr,rad)<0)[:,None],F[:,::-1],F);nn=np.where((np.einsum('ij,ij->i',nn,np.c_[P[:,:2],np.full(len(P),1.)])<0)[:,None],-nn,nn)
            cc=[v*(1. if k%2 else .93) for v in c];b.tris(P,nn,P[:,:2],col(cc),F,'stoff_d');b.rohr((math.cos(a)*.05,math.sin(a)*.05,h-.03),(math.cos(a)*r*.99,math.sin(a)*r*.99,h-.66),.008,'lack',srgb('#c9ccce'),4,deckel=False);b.rohr((0,0,h-.75),(math.cos(a)*r*.52,math.sin(a)*r*.52,h-.41),.007,'lack',srgb('#c9ccce'),4,deckel=False)
def aussentisch(b,x,y,rz,hz,cs=srgb('#8a5c36'),l=1.5):
    """Holz-Stahl-Garnitur: Tisch mit zwei Baenken"""
    with b.at(T(x,y,hz(x,y),rz)):
        for k in range(5):b.box(-l/2,l/2,-.36+k*.145,-.225+k*.145,.72,.755,'holz',cs,bev=.006)
        for s in(-1,1):
            for k in range(2):b.box(-l/2,l/2,s*.70-.14+k*.145,s*.70-.005+k*.145,.42,.455,'holz',cs,bev=.006)
        for sx in(-l*.36,l*.36):
            b.box(sx-.03,sx+.03,-.34,.34,.685,.72,'lack',ANT);b.zug(rund([V(sx,-.84,.41),V(sx,-.42,.41),V(sx,-.30,.70)],.1),.022,'lack',ANT,7);b.zug(rund([V(sx,.84,.41),V(sx,.42,.41),V(sx,.30,.70)],.1),.022,'lack',ANT,7)
            for s in(-1,1):b.rohr((sx,s*.60,.42),(sx,s*.62,0),.022,'lack',ANT,7);b.box(sx-.05,sx+.05,s*.62-.05,s*.62+.05,0,.012,'lack',ANT)
def muelleimer(b,x,y,rz,z,c=ANT,h=1.18,schrift_='mcd_danke',innen=False):
    """Moderner Abfallbehaelter mit Klappe, Front -Y"""
    with b.at(T(x,y,z,rz)):
        b.box(-.27,.27,-.27,.27,.04,h,'lack_matt',c,bev=.02);b.box(-.23,.23,-.23,.23,0,.05,'lack_matt',ANT2);b.box(-.18,.18,-.285,-.262,h-.36,h-.16,'lack',srgb('#0e0e0f'));b.box(-.165,.165,-.292,-.283,h-.35,h-.17,'metall',(.8,.8,.8),bev=.003);b.box(-.29,.29,-.29,.29,h,h+.035,'holz_glatt' if innen else 'lack',srgb('#c7a06b') if innen else GOLD,bev=.008);tafel(b,schrift_,-.22,.22,h-.56,h-.475,-.274)
def poller(b,x,y,z,h=1.,r=.06,c=GOLD,band=True):b.dreh([(r*1.6,0),(r*1.6,.02),(r,.03),(r,h-.03),(r*.7,h),(0,h+.008)],'lack',c,14,(x,y,z));band and b.dreh([(r+.003,h-.28),(r+.003,h-.16)],'lack',ANT2,14,(x,y,z))
def lampe(b,x,y,z,h,rz=0,arme=1,c=ANT,name='mast',farbe='#fff0da',r=17.,e=12.,aus=.9):
    """Parkplatzleuchte: konischer Mast mit flachem LED-Kopf"""
    with b.at(T(x,y,z,rz)):
        b.dreh([(.13,0),(.13,.02),(.075,.03),(.068,.9),(.045,h)],'lack',c,12);b.box(-.05,.05,-.075,-.066,.45,.85,'lack',c)
        for k in range(arme):
            with b.at(T(0,0,0,180*k)):
                b.box(-.035,.035,-aus,0,h-.05,h+.01,'lack',c,bev=.008);b.box(-.15,.15,-aus-.42,-aus+.12,h-.035,h+.035,'lack',c,bev=.02);b.poly([(-.11,-aus+.06,h-.037),(.11,-aus+.06,h-.037),(.11,-aus-.36,h-.037),(-.11,-aus-.36,h-.037)],'leucht_nacht',(1,1,1),flip=False);b.licht((0,-aus-.15,h-.10),farbe,r,e,'spot',(0,-aus-.15,0),68,name)
def fahne(b,x,y,z,h,n,w=1.2,hf=2.4,c=srgb('#d6d8da'),rz=0):
    """Fahnenmast mit Hochformat-Fahne (Material weht im Wind: UV2 = u in COLOR.a)"""
    with b.at(T(x,y,z,rz)):
        b.dreh([(.11,0),(.11,.03),(.05,.04),(.045,1.),(.028,h),(.04,h+.02),(.04,h+.07),(0,h+.09)],'metall',c,12);b.rohr((0,0,h-.12),(w+.05,0,h-.12),.012,'metall',c,6);u0,v0,u1,v1,_=SD[n];nx,nz=12,8;P=[];U=[];C=[];F=[]
        for i in range(nz+1):
            for j in range(nx+1):u,v=j/nx,i/nz;P.append((.05+w*u,0,h-.14-hf*v));U.append((u0+(u1-u0)*u,-(v0+(v1-v0)*v)));C.append((1,1,1,max(0,u*.25+v*.75*u)))
        for i in range(nz):
            for j in range(nx):a=i*(nx+1)+j;F+=[(a,a+nx+1,a+nx+2),(a,a+nx+2,a+1)]
        N=np.tile((0,-1.,0),(len(P),1));b.tris(P,N,U,np.array(C),F,'fahne')
def lamellen(b,x0,x1,z0,z1,y,c,abst=.10,br=.045,tief=.06,hor=False,hinter=ANT2,mat='holz_lamelle',r=None):
    """Holzlamellen-Feld vor dunkler Wand (Vorderkante y-tief)"""
    r=r or random.Random(int(x0*97+z0*13))
    if hinter is not None:b.poly([(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)],'lack_matt',hinter)
    L=(z1-z0) if hor else (x1-x0);n=max(1,int(round(L/abst)));d=L/n
    for i in range(n):
        k=r.uniform(.78,1.12);cc=[q*k for q in c];a=(i+.5)*d
        if hor:b.box(x0,x1,y-tief,y,z0+a-br/2,z0+a+br/2,mat,cc,ohne='Y')
        else:b.box(x0+a-br/2,x0+a+br/2,y-tief,y,z0,z1,mat,cc,ohne='Y')
def verglasung(b,x0,x1,z0,z1,y,teil=1.5,kaempfer=(),c=ANT,pr=.06,t=.10,mat='glas_klar',fern=True,tuer=None,rand=True):
    """Pfosten-Riegel-Fassade, Glasebene y+t/2; tuer=(xa,xb,h)"""
    n=max(1,round((x1-x0)/teil));xs=[x0+(x1-x0)*i/n for i in range(n+1)]
    for i,x in enumerate(xs):
        if tuer and tuer[0]+.05<x<tuer[1]-.05:b.box(x-pr/2,x+pr/2,y,y+t,tuer[2],z1,'lack',c)
        else:b.box(max(x0,x-pr/2) if i else x0,min(x1,x+pr/2) if i<n else x1,y,y+t,z0,z1,'lack',c)
    for z in [z0+pr/2,z1-pr/2]+list(kaempfer):
        S=[(x0,x1)]
        if tuer and z<tuer[2]:S=[(x0,tuer[0]),(tuer[1],x1)]
        for a,e in S:b.box(a,e,y+.005,y+t-.005,z-pr/2,z+pr/2,'lack',c)
    g_=[(x0,x1,z0,z1)] if not tuer else [(x0,tuer[0],z0,z1),(tuer[1],x1,z0,z1),(tuer[0],tuer[1],tuer[2],z1)]
    for a,e,u,o in g_:
        if e-a<.05:continue
        b.poly([(a,y+t*.45,u),(e,y+t*.45,u),(e,y+t*.45,o),(a,y+t*.45,o)],mat)
        if fern:
            with b.at(None,'fern'):b.poly([(a,y+t*.4,u),(e,y+t*.4,u),(e,y+t*.4,o),(a,y+t*.4,o)],'glas_fern')
def kol(b,x0,x1,y0,y1,z0,z1,teil='kol'):
    with b.at(None,teil):b.box(x0,x1,y0,y1,z0,z1,'k')
def zylkol(b,x,y,z,r,h):
    with b.at(None,'kol'):b.prisma([(x+r*math.cos(t),y+r*math.sin(t)) for t in np.linspace(0,2*np.pi,7)[:-1]],z,z+h,'k',oben='k')
