#!/usr/bin/env python3
"""Raeder, Bremsscheiben, Kettenrad und Kette des E Ride Pro SR (80/100-19 vorn auf 1.40x19, 100/90-18 hinten auf 1.85x18).
Lokal wie in moped_lib: Achse = z, rechts = +z. onx(p,A) legt das Rad ins Fahrzeug.
  reifen(art,seite)  gelaende (Serie, grobe Stollen) | strasse | slick      felge(seite)  Felge, 36 gerade Speichen, Nippel, Ventil
  nabe(seite)        Nabe mit 9 Kloetzen je Seite (Scheibe und Kettenrad sind eigene Knoten)      kette(...)  428er Kette im Fahrzeug"""
from moped_bau import *
from shapely.geometry import Polygon,Point,LineString,box
from shapely.ops import unary_union
from shapely import affinity
VO,HI='v','h'
#            Reifen aussen, halbe Karkasse [(r,w)..]
KARK={VO:[(243,20.5),(249.5,24.5),(256,29.5),(264,34),(275,37.6),(286,38.2),(297,36),(305.5,30),(311.5,21.5),(315.2,11),(316.4,0)],
      HI:[(231,26.5),(238,30),(245,33.6),(254,36.8),(267,39.2),(280,39.4),(291,37),(300,31.6),(306.4,23.4),(310.6,12.4),(312,0)]}
RA={VO:328.,HI:324.};FEL={VO:dict(RB=241.3,RF=251.,WI=17.8,ST=230.),HI:dict(RB=228.6,RF=238.5,WI=23.5,ST=214.)}
SX={VO:-49.,HI:-58.};KX=63.;R1=117.3;ZK=58;TEIL=12.7                                # Scheibenebene links, Kettenebene rechts, Teilkreis Kettenrad
def _lauf(s):
    """Querschnitt des Laufstreifens: Punkt und Normale zur Bogenlaenge q ab Scheitel"""
    k=V3(KARK[s][::-1],float);c=spline(k,160);d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))])
    def f(q):
        r,w=np.interp(q,d,c[:,0]),np.interp(q,d,c[:,1]);t=V3([np.interp(q+1,d,c[:,0])-np.interp(max(q-1,0),d,c[:,0]),np.interp(q+1,d,c[:,1])-np.interp(max(q-1,0),d,c[:,1])]);t=t/np.linalg.norm(t);return r,w,V3([t[1],-t[0]])
    return f
def _acht(a,b,e):return V3([(a-e,-b),(a,-b+e),(a,b-e),(a-e,b),(-a+e,b),(-a,b-e),(-a,-b+e),(-a+e,-b)])   # Rechteck mit gebrochenen Ecken
def _stollen(a,b,h,mulde=0.,schraeg=0.,fuss=2.4,knapp=False):
    """ein Profilblock: u = Umfang, v = quer, w = Hoehe. mulde = Tiefe des Rechtecks obendrauf"""
    R=[(_acht(a+fuss,b+fuss*.8,2.6),-3.),(_acht(a+.5,b+.4,2.2),h*.45),(_acht(a,b,1.8),h-.9),(_acht(a-.9,b-.9,1.5),h)]
    if knapp:R=[R[0],R[2],R[3]] if h>3 else [R[0],(_acht(a-.6,b-.6,1.6),h)]
    if knapp and mulde:                                                                    # Mulde mit vier statt acht Ecken
        Q=np.stack([np.c_[q[:,0]+schraeg*z,q[:,1],np.full(8,z)] for q,z in R],1);m=lambda x,y:V3([(-x,-y),(x,-y),(x,y),(-x,y)]);o,u=m(a*.55,b*.48),m(a*.50,b*.42)
        return clean(join([grid(Q,True,False),cap(R[-1][0],h,True,[o]),grid(np.stack([np.c_[o,np.full(4,h)],np.c_[u,np.full(4,h-mulde)]],1),True,False),cap(u,h-mulde,True)]))
    if mulde:R+=[(_acht(a*.56,b*.50,.9),h),(_acht(a*.50,b*.42,.8),h-mulde)]
    Q=np.stack([np.c_[q[:,0]+schraeg*z,q[:,1],np.full(8,z)] for q,z in R],1);return clean(join([grid(Q,True,False),cap(R[-1][0]+[schraeg*R[-1][1],0],R[-1][1],True)]))
@cached
def reifen(kind='gelaende',s=VO):
    """gelaende: 32 Teilungen, Bloecke im Wechsel (Mitte + Schulter | Zwischenreihe), Gummihaerchen, echte Flankenschrift"""
    f=_lauf(s);k=RA[s]-KARK[s][-1][0];p=P();half=V3(KARK[s],float);b=1. if s==VO else 1.07
    if kind!='gelaende':half=half+np.where((half[:,1:]<34*b)&(half[:,:1]>half[:,0].max()-24),1.,0)*np.c_[np.interp(half[:,1],[0,34*b],[k-.2,3]),np.zeros(len(half))]
    kn=s not in(VO,HI);seg=-80 if kn else -104                                             # Zubehoersaetze (v17, h17, v21) sparsamer (Stand 2, Stollen knapp): 80 statt 104 Ecken weichen 0,2 mm vom Kreis ab
    c=spline(half,13 if kn else 17);c=fillet(c,0);q=np.concatenate([c,(c*[1,-1])[-2::-1]])
    # Zierrippen auf der Flanke
    g=rev(q[::-1],seg);r=np.hypot(g.V[:,0],g.V[:,1]);p.add(g,'reifen')
    r0=FEL[s]['RF'];fl=spline(V3(KARK[s],float),80);wfl=lambda r:np.interp(r,fl[:55,0],fl[:55,1])
    for rr in(r0+8,r0+11.5,r0+36*(1 if s==VO else .95)):
        for sg in(1,-1):p.add((lambda w:rev([(rr-1.1,w-.4),(rr,w+.75),(rr+1.1,w-.2)][::-1],seg))(wfl(rr)).xf(S=(1,1,sg)),'reifen')
    N=32;h=k;gs=[]
    if kind=='gelaende':
        #        Bogenlaenge q, halbe Laenge Umfang, halbe Breite, Phase, Mulde
        R=[(10.6*b,9.6,8.0*b,0.,0),(26.5*b,9.8,7.2*b,.5,0),(43.5*b if s==VO else 45*b,10.8,8.6*b,0.,1.8)]
        for i in range(N):
            for q_,a,bb,ph,mu in R:
                for sg in(1,-1):
                    r,w,n=f(q_);th=2*math.pi*(i+ph+(.06*sg if ph else 0))/N;hh=h*(1.0 if q_<30*b else .92);nr=V3([n[0]*math.cos(th),n[0]*math.sin(th),n[1]*sg]);u=V3([-math.sin(th),math.cos(th),0]);v=np.cross(nr,u)
                    gs.append(_stollen(a,bb,hh,mu,knapp=kn).xf(np.stack([u,v,nr],1),V3([r*math.cos(th),r*math.sin(th),w*sg])))
        # Stuetzrippe am Schulterblock (laeuft die Flanke hinunter)
        for i in range(N):
            for sg in(1,-1):
                r,w,n=f(58*b);th=2*math.pi*i/N;nr=V3([n[0]*math.cos(th),n[0]*math.sin(th),n[1]*sg]);u=V3([-math.sin(th),math.cos(th),0]);gs.append(_stollen(6.6,9.*b,2.1,knapp=kn).xf(np.stack([u,np.cross(nr,u),nr],1),V3([r*math.cos(th),r*math.sin(th),w*sg])))
        p.add(join(gs),'reifen');rng=np.random.default_rng(7);ha=[]
        for i in range(N):                                                             # Gummihaerchen neuer Reifen
            for sg in(1,-1):
                if rng.random()<.72:
                    r,w,n=f(43.5*b);th=2*math.pi*(i+rng.uniform(-.12,.12))/N;nr=unit(V3([n[0]*math.cos(th),n[0]*math.sin(th),n[1]*sg]));o=V3([r*math.cos(th),r*math.sin(th),w*sg])+nr*(h-1.2);ha.append(tube([o,o+nr*rng.uniform(4,8)*(1 if s==VO else .45)+rng.normal(0,.9,3)],.45,-3,caps=None))
        p.add(join(ha),'reifen')
    elif kind=='strasse':
        for i in range(44):
            for q_,a,bb,ph in((8*b,17,5.6*b,0),(22*b,15,5.4*b,.5),(35*b,12,5.0*b,.1)):
                for sg in(1,-1):
                    r,w,n=f(q_);th=2*math.pi*(i+ph)/44;nr=V3([n[0]*math.cos(th),n[0]*math.sin(th),n[1]*sg]);u=V3([-math.sin(th),math.cos(th),0]);gs.append(_stollen(a,bb,np.interp(q_,[0,36*b],[k,k*.5]),0,.25*sg,.8,knapp=kn).xf(np.stack([u,np.cross(nr,u),nr],1),V3([r*math.cos(th),r*math.sin(th),w*sg])))
        p.add(join(gs),'reifen')
    t={'gelaende':'80/100-19' if s==VO else '100/90-18','strasse':'STRASSE','slick':'RACE'}[kind];r1=r0+22.
    for sg in(1,-1):
        for a0 in(math.pi*.55,-math.pi*.45):
            g=text_geo(t,FX,12.,1.15,1.1,.15,True,seg=2);x,y,z=g.V.T;a=a0-x/r1;R=r1+y;w=wfl(R)+z-.15;a=a if sg>0 else -a;p.add(Geo(np.stack([R*np.cos(a),R*np.sin(a),sg*w],1),g.T,g.UV),'reifen',.35)
    return p
# ---------------------------------------------------------------- Felge und Speichen
def _loecher(s):
    """36 gerade Speichen: (Seite, Drehsinn, Klotzmitte, Felgenloch). 9 Kloetze je Seite mit je zwei Speichen -> alle 10 Grad ein Felgenloch"""
    o=[];R=FEL[s]['ST']
    for sd in(1,-1):
        for k in range(9):
            for d in(1,-1):
                a=rad(40*k+(20 if sd<0 else 0));e=a+d*rad(75);o.append((sd,d,a,V3([R*math.cos(e),R*math.sin(e),sd*4.])))
    return o
RK={VO:36.5,HI:38.5};ZKL={VO:31.,HI:29.}                                             # Klotzlochkreis, Klotzmitte ab Radmitte
def felge(s=VO):
    q=FEL[s];RB,RF,WI,ST=q['RB'],q['RF'],q['WI'],q['ST'];p=P()
    H=[(ST+2.6,5),(ST+(RB-ST)*.42,WI-8.4),(RB-4.2,WI-4),(RB,WI-.6),(RB+4,WI+.2),(RF-1.6,WI+1.2),(RF-.3,WI+2.4),(RF,WI+3.8),(RF-.9,WI+5.2),(RF-3,WI+5.4),(RF-6,WI+4.2),(RB+1,WI+3.2),(RB-3,WI+2.6),(RB-5.4,WI+.6),(RB-7,WI-3),(ST+3,WI-7.5),(ST+.8,WI-10.5),(ST,5.5),(ST-.6,0)]
    p.add(rev([(r,-w) for r,w in H[:1]]+H+[(r,-w) for r,w in H[-2:0:-1]],-72,closed_prof=True),'felge')
    sp=[];ni=[];hd=[];se=[];nip=rev([(3.0,-1.5),(3.1,1.4),(2.7,2.2),(2.5,13.),(1.9,13.6)],7);sitz=lathe([(6.0,-2.),(6.0,.4),(5.0,1.3),(3.0,1.3)],10,.4)
    for sd,d,a,F in _loecher(s):
        r=RK[s];zc=sd*(ZKL[s]+d*4.2);u=V3([-math.sin(a),math.cos(a),0])*d;m=V3([math.cos(a)*r,math.sin(a)*r,zc]);b=m+u*6.5;e=unit(F-b);k=m-u*8.7
        sp.append(tube([k,b,F-e*3],1.75,-6,caps=None,fil=0));hd.append(rev([(3.4,0),(3.3,1.3),(1.6,2.2),(0,2.3)],8).xf(aim(-u),k));ni.append(nip.xf(aim(-e),F));se.append(sitz.xf(aim(-unit(V3([F[0],F[1],0]))),V3([F[0],F[1],F[2]])*[1,1,1]))
    p.add(join(sp),'feder');p.add(join(hd),SCHR,.5);p.add(join(ni),'bruenier');p.add(join(se),'felge')
    p+=valve(97,ST-1);return p
# ---------------------------------------------------------------- Nabe, Scheibe, Kettenrad
def _nabenring(s):
    """Kontur eines Klotzkranzes: Ring mit 9 rechteckigen Kloetzen"""
    r=RK[s];g=Point(0,0).buffer(r-9,quad_segs=10)
    for k in range(9):g=g.union(affinity.rotate(box(r-13,-7.6,r+5.2,7.6),40*k,origin=(0,0)))
    return rundum(g,0,1.4,2)
def nabe(s=VO):
    p=P();o=_nabenring(s);z=ZKL[s];k=20
    for sd in(1,-1):p.add(ext(o,-9.5,9.5,1.1,k=1).xf(None if sd>0 else rotm((0,0,1),k),(0,0,sd*z)),'kasten')
    e=52. if s==VO else 56.
    p.add(rev(fillet([(13,-e),(24,-e),(26,-e+2),(26,-z-9),(27.5,-z-7),(27.5,-z+8),(23.5,-z+14),(22.5,-8),(22.5,8),(23.5,z-14),(27.5,z-8),(27.5,z+7),(26,z+9),(26,e-6),(22,e-2),(13,e)],[0,1,1,2,0,2,5,8,8,5,2,0,2,2,1,0],14),40),'kasten')
    for sd in(1,-1):
        p.add(rev([(9.5,e-3.4),(22,e-3.4)] if sd>0 else [(22,-e+3.4),(9.5,-e+3.4)],28).flip() if 0 else (rev([(22,e-1.8),(10,e-1.8)],28) if sd>0 else rev([(10,-e+1.8),(22,-e+1.8)],28)),'gummi')
        p.add(rev([(10.2,e-1.6),(10.2,e+1.2),(6,e+1.2)],20).xf(S=(1,1,sd)),'gabelalu')
    # Scheibenflansch links mit 6 Lappen
    zs=SX[s];g=Point(0,0).buffer(29,quad_segs=8)
    for k in range(6):g=g.union(LineString([(0,0),(35*math.cos(rad(60*k+15)),35*math.sin(rad(60*k+15)))]).buffer(7.5,quad_segs=5))
    p.add(ext(rundum(g,0,4,3),zs+1.2,zs+9.,1.,k=1),'kasten')
    if s==HI:
        g=Point(0,0).buffer(30,quad_segs=8)
        for k in range(5):g=g.union(LineString([(0,0),(38*math.cos(rad(72*k+90)),38*math.sin(rad(72*k+90)))]).buffer(9,quad_segs=5))
        p.add(ext(rundum(g,0,5,3),46,59.4,1.2,k=1),'kasten')
    return p
def _anlauf(V):return np.clip((np.hypot(V[:,0],V[:,1])-100)/9,0,1)*.38                    # Rand leicht braeunlich
@cached
def scheibe(s=VO):
    """Bremsscheibe D 220 x 2,3: Wellenrand, sechs geschwungene Arme, zwei Reihen schraege Langloecher"""
    n=126;a=np.arange(n)*2*math.pi/n;ra=109.+1.0*np.cos(a*18);g=Polygon(np.c_[ra*np.cos(a),ra*np.sin(a)]);inn=Point(0,0).buffer(81.5,quad_segs=20);ker=Point(0,0).buffer(34,quad_segs=10).difference(Point(0,0).buffer(24.6,quad_segs=10));arme=[]
    for k in range(6):
        w=rad(60*k+15);r=np.linspace(33,84,9);t=w-.62*((r-33)/51)**1.1;m=np.c_[r*np.cos(t),r*np.sin(t)];arme.append(LineString(m).buffer(5.2,quad_segs=4));t2=t+.36*np.sin((r-33)/51*math.pi*.5);arme.append(LineString(np.c_[r*np.cos(t2),r*np.sin(t2)]).buffer(3.0,quad_segs=3))
    g=g.difference(inn).union(unary_union([ker]+arme))
    for k in range(6):w=rad(60*k+15);g=g.union(Point(35*math.cos(w),35*math.sin(w)).buffer(7.4,quad_segs=5)).difference(Point(35*math.cos(w),35*math.sin(w)).buffer(3.2,quad_segs=3))
    L=[]
    for k in range(36):
        w=rad(10*k+2.5);r0,r1,dr=((87,96,.10) if k%2 else (94,103.5,.10));L.append(LineString([(r0*math.cos(w),r0*math.sin(w)),(r1*math.cos(w+dr*.75),r1*math.sin(w+dr*.75))]).buffer(1.9,quad_segs=2))
        if k%2==0:L.append(Point(86.5*math.cos(w+.03),86.5*math.sin(w+.03)).buffer(1.9,quad_segs=2))
    g=g.difference(unary_union(L)).buffer(-.8,quad_segs=2).buffer(.8,quad_segs=2).simplify(.2);g=max(g.geoms,key=lambda q:q.area) if hasattr(g,'geoms') else g
    p=P();z=SX[s]
    p.add(ext(V3(g.exterior.coords)[:-1],z-1.15,z+1.15,0,[V3(i.coords)[:-1] for i in g.interiors],k=1),'gefraest',_anlauf)
    for k in range(6):w=rad(60*k+15);p+=bolt(5,9.5,3,typ='inbus',washer=False).xf(aim((0,0,-1)),(35*math.cos(w),35*math.sin(w),z-1.1))
    return p
@cached
def kettenrad(m='gefraest'):
    """58 Zaehne, gefraest, fuenf Doppelarme, 5 Flachkopfschrauben"""
    pt=[]
    for i in range(ZK):
        a=2*math.pi*(i+.5)/ZK;s=2*math.pi/ZK
        for t,r in((-.5,R1-3.6),(-.27,R1-2.6),(-.07,R1+3.4),(.07,R1+3.4),(.27,R1-2.6)):pt.append((r*math.cos(a+t*s),r*math.sin(a+t*s)))
    g=Polygon(pt);L=[]
    for k in range(5):
        c=72*k+90;q=lambda r,w:(r*math.cos(rad(c+w)),r*math.sin(rad(c+w)));e=lambda x,r:(x*-math.sin(rad(c))+r*math.cos(rad(c)),x*math.cos(rad(c))+r*math.sin(rad(c)))
        L.append(Polygon([e(-8.5,55),e(-11.5,96),e(-6,97.6),e(0,98.2),e(6,97.6),e(11.5,96),e(8.5,55)]).buffer(-4,quad_segs=3).buffer(4,quad_segs=3))          # Fenster mit fast geraden Seiten im Doppelarm
        b=[q(98.5,w) for w in np.linspace(15.5,56.5,9)];L.append(Polygon([q(48,42),q(48,30)]+b).buffer(-4,quad_segs=3).buffer(4,quad_segs=3))
    g=g.difference(unary_union(L)).difference(Point(0,0).buffer(27,quad_segs=10))
    for k in range(5):c=rad(72*k+90+36*0);g=g.difference(Point(38*math.cos(c),38*math.sin(c)).buffer(4,quad_segs=3))
    p=P();p.add(ext(V3(g.exterior.coords)[:-1],KX-3.2,KX+3.2,.7,[V3(i.coords)[:-1] for i in g.interiors],k=1),m);p.add(rev([(107.4,KX+3.22),(106.6,KX+3.9),(105.4,KX+3.9),(104.6,KX+3.22)],-72),m)
    for k in range(5):c=rad(72*k+90);p+=bolt(8,15,3.2,typ='inbus',washer=False).xf(t=(38*math.cos(c),38*math.sin(c),KX+3.2))
    return p
def kette(A,B,r2,x=KX):
    """428er Kette um Kettenrad (Achse A, Radius R1) und Ritzel (Achse B, Radius r2) im Fahrzeug, goldfarbene Laschen"""
    a,b=V3(A)[1:],V3(B)[1:];d=b-a;L=np.linalg.norm(d);d/=L;n=V3([-d[1],d[0]]);s=(R1-r2)/L;c=math.sqrt(1-s*s)
    if n[1]<0:n=-n
    o1=d*s+n*c;o2=d*s-n*c;pts=[]
    w=lambda v:math.atan2(v[1],v[0])
    a0,a1=w(o1),w(o2);a1=a1+2*math.pi if a1<a0 else a1;sp=(a1-a0);up=[a+R1*V3([math.cos(t),math.sin(t)]) for t in np.linspace(a0,a1,60)]
    b0,b1=w(o2),w(o1);b1=b1+2*math.pi if b1<b0 else b1;lo=[b+r2*V3([math.cos(t),math.sin(t)]) for t in np.linspace(b0,b1,30)]
    durch=lambda p,q,h:[p+(q-p)*t+V3([0,-h*4*t*(1-t)]) for t in np.linspace(0,1,14)[1:-1]]
    c=V3(up+durch(up[-1],lo[0],5.)+lo+durch(lo[-1],up[0],2.));l=np.linalg.norm(np.diff(np.r_[c,c[:1]],axis=0),axis=1).sum();N=int(round(l/TEIL/2))*2;c=resample(c,N,True)
    o=V3([[4.35*math.cos(t)-0,4.35*math.sin(t)] for t in np.linspace(math.pi*.5,math.pi*1.5,4)]);T=TEIL
    la=np.concatenate([o,[(T*.5,-3.1)],o*[-1,-1]+[T,0],[(T*.5,3.1)]]);aussen=innen=ext(la,0,1.3,0,k=1);ro=rev([(4.1,-4.1),(4.1,4.1)],8);bo=rev([(2.0,0),(2.0,1.2),(0,1.5)],6);A_=[];I=[];R=[];Bo=[]
    for i in range(N):
        p,q=c[i],c[(i+1)%N];e=unit(q-p);M=np.stack([V3([0,e[0],e[1]]),V3([0,-e[1],e[0]]),V3([1,0,0])],1);O=V3([x,p[0],p[1]])
        if np.linalg.det(M)<0:M=np.stack([V3([0,e[0],e[1]]),V3([0,e[1],-e[0]]),V3([1,0,0])],1)
        for sd in(1,-1):
            (A_ if i%2 else I).append((aussen if i%2 else innen).xf(M,O+[(6.6 if i%2 else 4.7)*sd-(0 if sd>0 else 1.3)+(0),0,0]))
            if i%2:
                for t in(0,TEIL):Bo.append(bo.xf(M if sd>0 else M@rotm((1,0,0),180),O+M@V3([t,0,0])+[sd*7.9,0,0]))
        R.append(ro.xf(M,O))
    p=P();p.add(join(A_),'messing');p.add(join(I),'messing');p.add(join(R),'stahl',.4);p.add(join(Bo),'bruenier');return p
def ritzel(B,r2,x=KX,z=14):
    pt=[]
    for i in range(z):
        s=2*math.pi/z
        for t,r in((-.5,r2-4.2),(-.26,r2-2.6),(-.10,r2+3.4),(.10,r2+3.4),(.26,r2-2.6)):a=s*(i+t);pt.append((r*math.cos(a),r*math.sin(a)))
    p=P();p.add(ext(V3(pt),-3.2,3.2,.6,k=1),'stahl');p.add(lathe([(17,3),(17,6.4),(12,8.6),(0,8.6)],20,.6),'bruenier');return onx(p,V3(B)+[x,0,0])
def raeder(B,seite,eltern,A):
    B.node(f'felgen__stock__{seite}',eltern,lambda:onx(felge(seite)+nabe(seite),A),A)
    for v in('gelaende','strasse','slick'):B.node(f'reifen__{v}__{seite}',eltern,lambda v=v:onx(reifen(v,seite),A),A)
