#!/usr/bin/env python3
"""Raeder, Bremsscheiben, Saettel und Federbeine fuer Jetforce und Ninja (Zubehoer). Radteile werden um die z-Achse gebaut und mit AX auf die Radachse gestellt: lokal z = rechts."""
from teile_zub_lib import *
from shapely.geometry import Polygon,Point,LineString
from shapely.ops import unary_union
AX=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)                               # lokal (x,y,z) -> (y,z,x)
def rad(w):return math.radians(w)
def pol(r,w):return V3([r*math.cos(rad(w)),r*math.sin(rad(w))])
def rand(g,n=0,tol=.05):
    o=ccw(V3(g.simplify(tol).exterior.coords)[:-1]);return resample(o,n,True) if n else o
def guss(aussen,fenster,H,fase=2.4,teil=(18.,18.),ds=6.5,getrennt=False):
    """beidseitiges Gussteil: Umriss mit Fenstern, halbe Dicke H(r); Kanten gebrochen. Rueckgabe Geo um z; getrennt=True: (Stirnflaechen, Flanken)"""
    L=[]
    for k,o in enumerate([aussen]+list(fenster)):
        o=ccw(V3(o,float)[:,:2]);l=np.linalg.norm(np.diff(np.r_[o,o[:1]],axis=0),axis=1).sum();o=resample(o,max(16,int(l/ds)),True);L.append((o,inset(o,fase if k==0 else -fase)))
    f=lambda x,y,h:np.stack([x,y,H(np.hypot(x,y))+h],1);deck=formblech(L[0][1],[q[1] for q in L[1:]],f,0.,teil,rand=False);T=deck.T
    nz=np.cross(deck.V[T[:,1]]-deck.V[T[:,0]],deck.V[T[:,2]]-deck.V[T[:,0]])[:,2]
    if nz.sum()<0:deck=deck.flip()
    gs=[deck]
    for k,(o,i) in enumerate(L):
        h=lambda q:H(np.hypot(q[:,0],q[:,1]));R=[np.c_[o,0*o[:,0]],np.c_[o,h(o)-fase],np.c_[i,h(i)]];g=grid(np.stack(R,0),False,True);v=g.V[g.T];n=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);m=n[:,2].sum();gs.append(g if m>0 else g.flip())
    zwei=lambda x:clean(join([x,Geo(x.V*[1,1,-1.],x.T[:,::-1])]),1e-3)
    return (zwei(gs[0]),zwei(join(gs[1:]))) if getrennt else zwei(join(gs))
def felgenbett(f,Ra=180.9,m='felge',tief=1.):
    """Felgenbett 13 Zoll (Jetforce, belegt): Horn, Schulter, Stufe; f = halbe Maulweite"""
    d=Ra-180.9;hf=[(165,f-2),(176,f+.4),(179.6,f+1.8),(180.9,f+4.2),(180.0,f+6.6),(177,f+7.4),(170.5,f+6.8),(168.6,f+5.4),(167.6,f+1.5),(161.5,f-1.5),(158.6,f-3.6),(157.6,f-13),(153.5,f-19),(151.6,f-26)];hf=[(r+d,z) for r,z in hf]
    pf=[(165+d,-f+2)]+hf+[(r,-z) for r,z in hf[::-1][:-1]];return rev(fillet(pf,[.7 if abs(z)>f-4 and r<181+d and r>165+d else 0. for r,z in pf],100,True),56,closed_prof=True)
def ventil(w,r):
    a=V3([*pol(r,w),0]);d=unit(-a);M=aim(d);return P((rev([(4.6,-3),(4.8,3),(3.4,7),(3.1,22),(0,22)],12).xf(M,a),'gummi',None))+P((rev([(3.4,21),(3.6,22),(3.6,30),(2.8,31.5),(0,31.5)],10).xf(M,a),'messing',None))
def speichen(n,r0,r1,b0,b1,w=None,versatz=0.,rk=9.,nabe=52.,ring=157.,innen=30.):
    """Fenster zwischen n Speichen (jede ein Polygon). Rueckgabe: (Aussenkreis, Fensterliste)"""
    S=[]
    for i in range(n):
        a=360./n*i;q=[(0,-b0),(r0,-b0),(r1,-b1),(r1+12,-b1*1.35),(r1+12,b1*1.35),(r1,b1),(r0,b0),(0,b0)] if w is None else w(i);c,s=math.cos(rad(a)),math.sin(rad(a));v=lambda r:versatz*max(0.,(r-r0)/(r1-r0));S.append(Polygon([(x*c-(y+v(x))*s,x*s+(y+v(x))*c) for x,y in q]).buffer(0))
    voll=unary_union(S+[Point(0,0).buffer(nabe,quad_segs=24)]);A=Point(0,0).buffer(ring,quad_segs=48);loch=A.buffer(-6).difference(voll);F=[]
    for g in(loch.geoms if hasattr(loch,'geoms') else [loch]):
        g=g.buffer(-rk,quad_segs=8).buffer(rk,quad_segs=8)
        for q in(g.geoms if hasattr(g,'geoms') else [g]):
            if q.area>60:F.append(rand(q))
    return circle(ring,120),F+([circle(innen,40)] if innen else [])
def scheibe(R,innen,wellen=0,tiefe=5.,loecher=(),dick=4.,arme=None,ring=None,m='grauguss',stern=None,nieten=0,nr=0.,mast='schwarz',schn=(),seg=9):
    """Bremsscheibe um z=0. loecher = [(r,n,radius,versatz)], schn = Langloecher [(r0,r1,n,breite,schraeg,versatz)], stern = (n Arme, r innen, Breite) fuer einen schwimmenden Innenstern"""
    n=max(96,wellen*seg);a=np.linspace(0,2*np.pi,n,endpoint=False);r=np.full(n,R)
    if wellen:f=(a*wellen/(2*np.pi))%1.;r=R-tiefe*(.5+.5*np.cos(2*np.pi*f))**1.8
    o=np.stack([r*np.cos(a),r*np.sin(a)],1);H=[];n2=wellen or 0
    if ring:
        q=np.full(n,ring)
        if wellen:f=(a*wellen/(2*np.pi)+.5)%1.;q=ring-tiefe*.6*(.5+.5*np.cos(2*np.pi*f))
        H.append(np.stack([q*np.cos(a),q*np.sin(a)],1))
    elif innen:H.append(circle(innen,48))
    G_=[];viel=sum(q[1] for q in loecher)>50                                               # viele kleine Bohrungen: ohne Fase, 8 Ecken
    for rr_,k,rl,v in loecher:
        for i in range(k):(G_ if viel and rl<4 else H).append(circle(rl,(8 if viel else 9) if rl<4 else 14,pol(rr_,360./k*i+v)))
    for r0,r1,k,b,s,v in schn:
        for i in range(k):
            w=360./k*i+v;H.append(ccw(V3(LineString([pol(r0,w),pol(r1,w+s)]).buffer(b/2,quad_segs=4).exterior.coords)[:-1]))
    p=P((ext(o,-dick/2,dick/2,.5,H,k=1,glatt=G_),m,dict(b=None,abrieb=.35)))
    if stern:
        k,ri,b,dz=stern;S=[Point(0,0).buffer(ri+13,quad_segs=20)]
        for i in range(k):S.append(LineString([pol(ri,360./k*i),pol(nr,360./k*i)]).buffer(b/2,quad_segs=6))
        g=unary_union(S);g=g.buffer(7,quad_segs=6).buffer(-7,quad_segs=6);p.add(ext(rand(g),-dz/2,dz/2,.8,[circle(ri,40)]+[circle(3.2,10,pol(ri+22,360./k*(i+.5))) for i in range(0)],k=1),mast)
        for i in range(k):                                                               # schwimmende Nieten
            c=V3([*pol(nr,360./k*i),0]);p.add(rev([(0,-dz/2-1.3),(5.6,-dz/2-1.3),(6.6,-dz/2-.4),(6.6,dz/2+.4),(5.6,dz/2+1.3),(0,dz/2+1.3)],16).xf(t=c),'stahl');p.add(rev([(2.6,dz/2+1.35),(2.6,dz/2+.2),(0,dz/2+.2)],10).xf(t=c),'schwarz')
    return p
def ansatz(p,ri,dz,n,lk,m='schraube'):
    for i in range(n):p+=bolt(8,13,5,typ='inbus').xf(t=(*pol(lk,360./n*i),dz))
def zange(R,winkel,m='rot',kolben=2,seite=-1,L=None,tief=34.,wort_=None,innen=30.,dick=5.,spalt=11.,radial=True):
    """Festsattel (radial verschraubt): Aussenkoerper mit Kolbendeckeln, Bruecke mit Fenster, Belaege, Entluefter, Schlauchanschluss. Lokal: Scheibe bei z=0, +z = Radmitte. seite=-1: aussen ist links"""
    L=L or (52.+26*kolben);h=L/2;p=P();g=26.                                              # g = Hoehe der Zange radial
    # Umriss (tangential, radial) leicht gebogen um die Radachse
    bog=lambda x,y,z:np.stack([(R+y)*np.sin(x/R),(R+y)*np.cos(x/R)-R,z],1)
    u=fillet([(-h,-g),(h,-g),(h+3,-6),(h-6,g-3),(h-18,g),(-h+18,g),(-h+6,g-3),(-h-3,-6)],[8,8,9,9,14,14,9,9],24,True)
    def block(o,z0,z1,bev,loch=()):
        n=ext(o,z0,z1,bev,loch,k=2);V=n.V;return Geo(bog(V[:,0],V[:,1],V[:,2]),n.T,n.UV)
    p.add(block(u,spalt/2,spalt/2+innen*.62,2.6),m,.0);p.add(block(u,-spalt/2-innen*.62,-spalt/2,2.6),m,.0)
    # Bruecke ueber der Scheibe mit offenem Fenster
    br=[fillet([(-h+4,g-15),(-h*.42,g-15),(-h*.42,g),(-h+16,g),(-h+5,g-4)],[2,3,3,8,6],30,True),fillet([(h*.42,g-15),(h-4,g-15),(h-5,g-4),(h-16,g),(h*.42,g)],[2,3,6,8,3],30,True)]
    for o in br:p.add(block(o,-spalt/2-3,spalt/2+3,.8),m)
    # Kolbendeckel mit Rille auf beiden Seiten
    for i in range(kolben):
        x=(i-(kolben-1)/2)*26.;x*=(L-30)/max(26.*kolben,1)
        for s in(1,-1):
            z=spalt/2+innen*.62;c=bog(V3([x]),V3([-3.]),V3([0.]))[0];g_=rev([(11.6,-1),(11.6,1.6),(10.4,2.6),(8.6,2.6),(8.0,1.4),(0,1.4)],26);p.add(Geo(g_.V*[1,1,s],g_.T if s>0 else g_.T[:,::-1]).xf(t=c+V3([0,0,s*z])),m if i%2 else m)
            p.add(rev([(3.2,1.45),(3.2,.2),(0,.2)],6).xf(M_s(s),c+V3([0,0,s*z])),'schwarz')
    # Belaege mit Rueckenplatte
    for s in(1,-1):
        o=fillet([(-h+14,-g-3),(h-14,-g-3),(h-16,8),(-h+16,8)],3,30,True);a,b=sorted((s*2.4,s*(spalt/2+.2)));p.add(block(o,a,b,.4),'heiss')
    # Trennschrauben, Entluefter, Anschluss
    for x in(-h+9,h-9):
        for s in(1,-1):p+=bolt(6,typ='inbus',washer=False).xf(M_s(s),bog(V3([x]),V3([6.]),V3([0.]))[0]+V3([0,0,s*(spalt/2+innen*.62)]))
    e=bog(V3([-h+16.]),V3([g-4.]),V3([seite*(spalt/2+9)]))[0];p.add(rev([(4,0),(4,5),(3,6),(3,11),(0,11.5)],10).xf(aim((-.3,1,0)),e),'stahl');p.add(rev([(4.4,4),(4.6,9),(3.4,13.5),(0,14)],10).xf(aim((-.3,1,0)),e),'gummi')
    if radial:                                                                             # zwei Ohren nach hinten zur Aufnahme am Gabelrohr
        for x in(-h-5,h+5):
            c=bog(V3([x]),V3([-8.]),V3([seite*(spalt/2+innen*.40)]))[0];p.add(tube([c+[0,14,0],c-[0,15,0]],9.5,16),m);p+=bolt(8,typ='inbus').xf(aim((0,1,0)),c+V3([0,14,0]))
    if wort_:
        t=text_geo(wort_,FB,9.,.5,.6,0,True,seg=2);x,y,z=t.V.T;x=x*(-seite);V=bog(-x if False else x,y-g*.0+11.,seite*(spalt/2+innen*.62+.05+z));f=t.T if seite>0 else t.T;gg=Geo(V,f);n=np.cross(V[f[:,1]]-V[f[:,0]],V[f[:,2]]-V[f[:,0]])[:,2].sum();p.add(gg if n*seite>0 else gg.flip(),'dekorw')
    a=rad(winkel);er=V3([math.cos(a),math.sin(a),0]);et=V3([er[1],-er[0],0]);M=np.stack([et,er,np.cross(et,er)],1);return p.xf(M,er*R)
def M_s(s):return np.eye(3) if s>0 else np.diag([1.,-1.,-1.])
def ans_rad(p,o):return p.xf(AX,V3(o,float))
# ---------------------------------------------------------------- Federbeine
def federbein(B,slotname,unten_eltern,oben,unten,feder,masse,ob='schwarz',farbe='rot',fmat='schwarz',behaelter=None,augen=(12.,22.),n=6.5,draht=5.2,Rf=24.):
    """Federbein in drei Knoten (oben, __u, __f) genau in den Lagen des Serienteils, damit das Einfedern stimmt. unten/oben = Augenmitten"""
    M=B.M;ko,ku,kf=M['daempfer__stock'],M['daempfer__stock__u'],M['daempfer__stock__f'];a,b=ko.o,ku.o;d=unit(b-a);L=float(np.linalg.norm(b-a));Q=aim(d,(1,0,0));q=lambda pr,k=30:rev(pr,k).xf(Q,a);r,w=augen
    o=P();o.add(tube([a-V3([w,0,0]),a+V3([w,0,0])],r,22),ob);o.add(tube([a-V3([w+1,0,0]),a+V3([w+1,0,0])],r*.62,18),'gummi');o.add(tube([a-V3([w+1.6,0,0]),a+V3([w+1.6,0,0])],r*.4,14),'stahl')
    zf=float((kf.o-a)@d);fu=L-masse['unten'];o.add(q([(0,4),(11,6),(masse['rk']-1,14),(masse['rk'],18),(masse['rk'],masse['kopf']),(masse['rk']-1.5,masse['kopf']+1.5),(0,masse['kopf']+1.5)]),ob,.0)
    zt=max(zf,masse['kopf']-12);nz=int((masse['gew']-zt)/2.)
    o.add(q([(masse['rk']+.2,masse['kopf']-14)]+[(masse['rk']+(.2 if i%2 else .9),masse['kopf']-14+i*1.6) for i in range(1,10)]),ob);R_=Rf+draht*.5+1.5                      # Gewinde
    o.add(q([(masse['rk'],zf-11),(R_-3,zf-11),(R_,zf-9.6),(R_,zf-1.4),(R_-1.5,zf),(masse['rk']-2,zf)],36),farbe,.0)                                                         # Federteller oben mit Kerben
    for i in range(6):t=2*math.pi*i/6;o.add(ext(rrect(7,5,1),0,3.2,.4,k=1).xf(Q@aim((math.cos(t),math.sin(t),0)),a+Q@V3([(R_-2.6)*math.cos(t),(R_-2.6)*math.sin(t),zf-5.5])),'schwarz')
    if behaelter:
        l,off,rb=behaelter;c=a+d*20+V3(off,float);e=c+unit(V3([0,-.25,1.]) if False else -d*0+V3([0,1.,0.])*0+d)*l;MM,dd,LL=achse(c,e);o.add(rev([(0,0),(rb-4,0),(rb-1,1),(rb,3)]+[(rb,z) for z in np.linspace(12,l-14,3)]+[(rb,l-3),(rb-1,l-1),(rb-5,l),(0,l)],34).xf(MM,c),farbe if behaelter[2]>16 else ob)
        for z in(14,l-14):o.add(rev([(rb-.2,z-3),(rb+1.2,z-2.6),(rb+1.2,z+2.6),(rb-.2,z+3)],34).xf(MM,c),'gefraest')
        o.add(rev([(6,l-.2),(6,l+2.4),(4.6,l+3.4),(0,l+3.4)],16).xf(MM,c),'gefraest');h=c+dd*6;o.add(tube(fillet([a+d*16,(a+d*16+h)/2+V3([0,0,6]),h],14,14),7.5,14),ob)
    u=P();u.add(tube([b-V3([w,0,0]),b+V3([w,0,0])],r,22),ob);u.add(tube([b-V3([w+1,0,0]),b+V3([w+1,0,0])],r*.62,18),'gummi');u.add(tube([b-V3([w+1.6,0,0]),b+V3([w+1.6,0,0])],r*.4,14),'stahl')
    u.add(q([(0,masse['kopf']-6),(6.2,masse['kopf']-6),(6.2,fu-14)],22),'chrom');u.add(q([(6,fu-15),(15,fu-14),(16.5,fu-10),(16.5,fu),(R_-1,fu+.2),(R_,fu+1.5),(R_,fu+8),(R_-2,fu+9.5),(19,fu+10.5),(18.4,L-r-6),(12,L-r+3),(0,L-r+4)],36),ob)
    u.add(q([(18.6,fu+13),(20.8,fu+14),(20.8,fu+19),(18.6,fu+20)],36),farbe)                                                                                          # Zugstufe
    f=P();c0,c1=a+d*(zf+draht*.5),a+d*(fu-draht*.5);f.add(spring(c0,c1,Rf,draht*.5,n,6,16),fmat)
    nm=B.pre;B.an(slotname,o,o=ko.o,R=ko.R);B.unter(nm,u,nm+'__u',ku.o,ku.R);B.unter(nm,f,nm+'__f',kf.o,kf.R)
