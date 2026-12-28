#!/usr/bin/env python3
"""TUNINGTEILE FÜR DEN OPEL ROCKS -> game/assets/models/autos/rocks_teile.glb (vierrad_optik.gd hängt nur das ein, was verbaut ist).
Knoten heißen  <platz>__<aussehen>[__ecke]  und liegen unter einem leeren Knoten  an_<knoten des Autos>  (an_rahmen, an_wheel_vl, an_tuer_r ...).
Geometrie immer in Fahrzeugkoordinaten (mm, x rechts, y vorn, z oben, Türen zu, Räder geradeaus): das Spiel rechnet den Ort des Zielknotens heraus.
Räder und Bremsen gibt es nur einmal (Knoten  an_rad , um die Radmitte, rechte Seite).
  python3 blender/auto_rocks_teile.py [--nur=spoiler,deko] [--aus=/pfad.glb]      Maße gemessen an rocks.glb. Alles selbst gebaut, keine Firmenzeichen."""
from auto_rocks import *
import auto_rocks_innen as I
from auto_rocks_innen import kissen,ext,rrect,leiste,_rohr,_kasten,achse,reifen,stahlrad,sattel,FLANKE,_drehrichtig,radort,LR,LR_O,HB_O,SITZ_L,SITZ_R,_zs,_yc,_wang,_wl,_naht
from shapely.geometry import Polygon,LineString,Point,box
from shapely.ops import unary_union
from shapely import affinity
rng=np.random.default_rng(25);E=('vl','vr','hl','hr');K0=A.K;H_=A.H_;ra=A.rahmen_an
MB.MATS.update({'glas_blau':((.05,.2,.5,.6),.3,.05),'holz':((.25,.1,.04,1),0,.3),'cognac':((.36,.15,.05,1),0,.5),'leder':((.02,.02,.022,1),0,.45),'rosa':((.85,.25,.5,1),0,.95),'fell':((.8,.74,.62,1),0,1),'gelb':((.9,.65,.02,1),0,.4),'gruen':((.05,.35,.08,1),0,.7),'orange':((.85,.3,.03,1),0,.6),'schirm':((.03,.09,.14,1),0,.2),'unterlicht':((1,1,1,1),0,.3),'ambiente':((1,1,1,1),0,.3),'sterne':((1,1,1,1),0,.3),'kette_licht':((1,.8,.4,1),0,.3)})
def gz(g,b=None):n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);return g if n[:,2].sum()>=0 else g.flip()
def aussen(g,m):
    """Flächen so drehen, dass sie von Punkt m weg zeigen"""
    c=g.V[g.T].mean(1);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);return g if np.sum(n*(c-m))>0 else g.flip()
def rohr(q,r,m='schwarz',n=12,fil=40,step=30):p=P();p.add(tube([V3(k) for k in q],r,n,fil=fil,step=step,caps='flat'),m);return p
def kugel(c,r,m,n=16,s=(1,1,1)):return P((rev([(r*math.sin(t),-r*math.cos(t)) for t in np.linspace(math.pi,0,n//2+1)],n),m,None)).xf(S=s,t=c)
def sup(c,h,e,m,nu=28,nv=14):
    """weicher Kasten (Superellipsoid): Mitte, halbe Maße, Exponent"""
    a=np.linspace(0,2*np.pi,nu,endpoint=False);b=np.linspace(-np.pi/2,np.pi/2,nv);w=lambda t:np.sign(t)*np.abs(t)**(2/e);Q=np.stack([np.stack([h[0]*w(np.cos(q))*w(np.cos(a)),h[1]*w(np.cos(q))*w(np.sin(a)),np.full(nu,h[2]*w(np.sin(q)))],1) for q in b])+V3(c);g=clean(grid(Q,False,True));return P((aussen(g,V3(c)),m,None))
def pg(g):return [q for q in(g.geoms if hasattr(g,'geoms') else [g]) if q.geom_type=='Polygon' and q.area>1]
def loch(g):return V3(g.exterior.coords)[:-1]
# ================================================================ Reifen und Felgen (z = außen)
def reif(rillen,n,tief,schraeg,rad_=0.,quer=0,weiss=False):
    p=P();r=lambda w:I._lauffl(w)+rad_;pr=[]
    for c,b,t in rillen:pr+=[(r(c-b/2),c-b/2),(r(c)-t,c-b/2+1),(r(c)-t,c+b/2-1),(r(c+b/2),c+b/2)]
    pr=[(r(-46),-46.)]+pr+[(r(46),46.)];p.add(_drehrichtig(rev(pr,-54)),'reifen')
    o=[(r(46),46.),(r(57),57.)]+FLANKE[:3];t=V3([0.,tief,tief*.6,1.,0.]);R=V3([q[0] for q in o]);W=V3([q[1] for q in o]);b=quer/270/2;P_=2*math.pi/n;z=[]
    for i in range(n):
        for d,k in((-b,0),(-b*.7,1),(b*.7,1),(b,0)):a=i*P_+d+(W-46)*schraeg;q=R-t*k;z.append(np.stack([q*np.cos(a),q*np.sin(a),W-t*k*.35],1))
    g=_drehrichtig(grid(np.stack(z),True,False));p.add(g,'reifen');p.add(Geo(g.V*[1,-1,-1],g.T,g.UV),'reifen')
    f=[(q,w) for q,w in FLANKE[2:]];p.add(_drehrichtig(rev(f[:3]+[(226,77.9),(225,77.2)]+f[3:],-54)),'reifen');p.add(_drehrichtig(rev([(x,-y) for x,y in FLANKE[2::2]],-36)),'reifen')
    if weiss:w=lambda q:float(np.interp(q,[x[0] for x in FLANKE[::-1]],[x[1] for x in FLANKE[::-1]]));p.add(_drehrichtig(rev([(q,w(q)+.7) for q in np.linspace(238,205,6)],-60)),'dekorw')
    return p
def r_sport():return reif([(-26,9,7),(0,8,7),(26,9,7)],44,5,.0030,quer=6)
def r_semi():return reif([(-20,10,6),(20,10,6)],18,2.5,.0036,quer=5)
def r_winter():
    p=reif([(-34,7,8),(-17,5,8),(0,7,8),(17,5,8),(34,7,8)],78,6.5,.0012,quer=5);k=[]
    for i in range(96):                                   # feine Lamellen: dunkle Striche quer
        a=2*math.pi*i/96
        for w in(-25,-8,8,25):q=I._lauffl(w)+.25;k.append(gz(Geo(V3([(-1.,-6,0),(1.,-6,0),(1.,6,0),(-1.,6,0)]),V3([(0,1,2),(0,2,3)],int))).xf(np.stack([[-math.sin(a),math.cos(a),0],[0,0,1],[math.cos(a),math.sin(a),0]],1),(q*math.cos(a),q*math.sin(a),w)))
    p.add(join(k),'schwarz');return p
def r_gelaende():
    p=reif([(0,6,4)],36,4,.0,rad_=2.,quer=9);n=30
    for i in range(n):
        for s in(1,-1):
            a=2*math.pi*(i+(.5 if s<0 else 0))/n;q=277.;M=np.stack([[-math.sin(a),math.cos(a),0],[0,0,1],[math.cos(a),math.sin(a),0]],1);T=(q*math.cos(a),q*math.sin(a),0)
            p.add(ext(ccw(V3([(-17,s*4),(13,s*4),(20,s*34),(15,s*62),(-13,s*62),(-10,s*30)])),0,13,2.,k=1,bot=False).xf(M,T),'reifen');M2=np.stack([[-math.sin(a),math.cos(a),0],[-math.cos(a),-math.sin(a),0],[0,0,1.]],1)
            p.add(ext(rrect(26,30,4),0,5,1.5,k=1,bot=False).xf(M2 if s>0 else M2@np.diag([1,1,-1.])@np.diag([-1,1,1.]),((q-16)*math.cos(a),(q-16)*math.sin(a),s*73)),'reifen')
    return p
def r_weiss():return reifen()+P((_drehrichtig(rev([(q,float(np.interp(q,[x[0] for x in FLANKE[::-1]],[x[1] for x in FLANKE[::-1]]))+.8) for q in np.linspace(240,203,7)],-60)),'dekorw',None))
def bett(m,rand=None,tief=0.):
    """Felgenbett mit Hörnern"""
    h=[(190,65.5),(189.5,68.2),(183,67),(175,60),(170,36),(158,24),(157,-24),(170,-36),(175,-60),(183,-67),(189.5,-68.2),(190,-65.5)];g=rev(h[2:],-48);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);p=P((g if np.sum(n[:,:2]*c[:,:2])<0 else g.flip(),m,None))
    q=_drehrichtig(rev([(174,58),(178,63.),(184,66.4),(190,67.6),(192,65.)],-60));p.add(q,rand or m);p.add(Geo(q.V*[1,-1,-1],q.T,q.UV),m);return p
def nabe(m,z,r=30,loch_=4,mitte='schwarz'):
    p=P((lathe([(0,z-14),(r+22,z-14),(r+22,z-3),(r+19,z),(r,z+.5),(r-2,z+5),(0,z+6)],32,1.2),m,None));p.add(rev([(r-6,z+5.6),(r-9,z+7.4),(0,z+8.4)],24),mitte)
    for i in range(loch_):a=2*math.pi*i/loch_;p+=bolt(9,15,7).xf(t=((r+11)*math.cos(a),(r+11)*math.sin(a),z-.6))
    return p
def stern(flaeche2d,z,dick,m,form,bev=2.,step=16.,k=2,aussen_r=176.):
    """Radstern: 2D-Form (Speichen und Nabe) als Platte mit Löchern, danach nach form(r) gewölbt"""
    al=unary_union([flaeche2d,Point(0,0).buffer(aussen_r+3,quad_segs=20).difference(Point(0,0).buffer(aussen_r-6,quad_segs=20))]).intersection(Point(0,0).buffer(aussen_r,quad_segs=20));al=max(pg(al),key=lambda q:q.area);L=[V3(q.coords)[:-1] for q in al.interiors if Polygon(q).area>40]
    L=[V3(Polygon(q).simplify(.35).exterior.coords)[:-1] for q in L];g=platte(V3(al.exterior.coords)[:-1],z-dick,z,bev,k,L,step,True);r=np.hypot(g.V[:,0],g.V[:,1]);return P((Geo(g.V+np.c_[g.V[:,:2]*0,form(r)],g.T),m,None))
strahl=lambda a,r0,r1,b0,b1:Polygon([(r0,-b0),(r1,-b1),(r1,b1),(r0,b0)]) if a==0 else affinity.rotate(Polygon([(r0,-b0),(r1,-b1),(r1,b1),(r0,b0)]),a,origin=(0,0))
def weich(g,r):return g.buffer(r,quad_segs=4).buffer(-2*r,quad_segs=4).buffer(r,quad_segs=4)
def f_alu5(m,rand):
    q=unary_union([Point(0,0).buffer(50)]+[strahl(72*i+s*8.5+90,34,182,9,8) for i in range(5) for s in(1,-1)]);return bett(m,rand)+stern(q.buffer(7,quad_segs=4).buffer(-7,quad_segs=4),62,17,m,lambda r:-13*np.clip(1-r/150,0,1)**1.3+4*np.clip((r-140)/36,0,1),3.)+nabe(m,46)
def f_gitter():
    q=unary_union([Point(0,0).buffer(48)]+[LineString([(44*math.cos(a),44*math.sin(a)),(182*math.cos(a+s*.36),182*math.sin(a+s*.36))]).buffer(3.6,cap_style=2) for a in np.arange(16)*math.pi/8 for s in(1,-1)]);p=bett('messing','edelstahl')+stern(q.buffer(1.6,quad_segs=3).buffer(-1.6,quad_segs=3),58,13,'messing',lambda r:-16*np.clip(1-r/160,0,1)**1.2,1.6,18.,1,170.)+nabe('messing',36)
    for i in range(24):a=2*math.pi*(i+.5)/24;p.add(hexa(6,4).xf(t=(163*math.cos(a),163*math.sin(a),58)),'edelstahl')
    return p
def f_scheibe():
    q=Point(0,0).buffer(178,quad_segs=20).difference(unary_union([affinity.rotate(box(118,-5,164,5).buffer(3),360/20*i,origin=(0,0)) for i in range(20)]));p=bett('dekorw')+stern(q,66,6,'dekorw',lambda r:-22*np.exp(-((r-62)/34.)**2)-6*np.clip(1-r/40,0,1),2.,14.)+nabe('dekorw',50,26)
    p.add(gz(rev([(112,64.),(109,64.6),(100,62)],-48)),'rot');return p
def f_stern():
    q=unary_union([Point(0,0).buffer(46)]+[strahl(36*i+90,36,182,8,3.6) for i in range(10)]);return bett('chrom')+stern(q.buffer(5,quad_segs=4).buffer(-5,quad_segs=4),66,20,'chrom',lambda r:-9*np.clip(1-r/170,0,1),3.4)+nabe('chrom',55,28,5,'chrom')
def f_stahl():return stahlrad()+P((rev([(33,30),(33,41),(29,46),(12,50),(0,51)],28),'schwarz',None))
def f_kappe():
    p=stahlrad();pr=[(197,63),(198,67),(196,70.5),(186,72.5),(150,74),(146,70.5),(140,70.5),(136,75),(90,78),(60,79),(56,76),(48,76),(44,80),(20,82),(0,82.6)];p.add(gz(rev(pr,-60)),'schwarz')
    for i in range(12):a=2*math.pi*i/12;p.add(gz(rev([(15,.2),(12.6,.9),(11.6,-1.),(0,-1.)],14)).xf(t=(168*math.cos(a),168*math.sin(a),73.5)),'grauguss')
    return p
def f_tief():
    p=bett('edelstahl');p.add(gz(rev([(178,66),(172,60),(166,20),(150,10)],-60)),'edelstahl');L=[loch(affinity.rotate(Point(118,0).buffer(19,quad_segs=5),45*i,origin=(0,0))) for i in range(8)];g=platte(circle(158,56),0,8,1.6,1,L,18.,True);p.add(g,'schwarz');p+=nabe('schwarz',18,30)
    for i in range(20):a=2*math.pi*i/20;p.add(hexa(7,5).xf(t=(149*math.cos(a),149*math.sin(a),8)),'edelstahl')
    return p
def scheibe_gross(v=1):
    R=126. if v>0 else 112.;L=[circle(3.2,6,((R-10-(j%3)*11)*math.cos(a),(R-10-(j%3)*11)*math.sin(a))) for j,a in enumerate(np.linspace(0,2*np.pi,37)[:-1])];g=platte(circle(R,56),-22,-21,.5,1,[circle(66,36)]+L,30.);h=Geo(g.V*[1,-1,-1]+[0,0,-54],g.T);p=P((g,'stahl',None),(h,'stahl',None),(aussen(rev([(R,-32),(R,-22)],56),V3([0,0,-27])),'stahl',None));p.add(lathe([(0,-22),(66,-24),(68,-22),(68,4),(63,8),(0,8)],36,1.5),'schwarz');return p
def sattel_rot(k=1.14):q=sattel();return P(*[(Geo(g.V*[k,k,1.],g.T),'rot',b) for g,m,b in q.it])
# ================================================================ Karosserie
def leiste3(Q,sec,m,zu=(True,True)):
    """Querschnitt sec (n,2: quer, hoch) entlang Punkten Q mit Richtung quer q und Dicke je Punkt"""
    pts,quer,sk=Q;S_=np.stack([p+q*(sec[:,:1]*k)+V3([0,0,1.])*(sec[:,1:]*(.35+.65*k)) for p,q,k in zip(pts,quer,sk)]);g=grid(S_,False,True);p=P((g,m,None))
    n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);ax=V3(pts);d=np.array([ax[np.argmin(np.linalg.norm(ax-x,axis=1))] for x in c[::7]]);f=1 if np.sum(n[::7]*(c[::7]-d-quer[len(quer)//2]*sec[:,0].mean()))>0 else -1
    if f<0:p=P((g.flip(),m,None))
    for i,w in((0,1),(-1,-1)):e=S_[i];t=len(e);h=Geo(np.concatenate([e,[e.mean(0)]]),V3([(a,(a+1)%t,t) for a in range(t)],int));ri=(V3(pts[0])-V3(pts[1])) if i==0 else (V3(pts[-1])-V3(pts[-2]));p.add(aussen(h,e.mean(0)-ri*.2),m)
    return p
tropfen=lambda L,D,kick=0.,n=9:V3([(x*L,D*(.5*math.sin(math.pi*x**.6))+kick*x*x) for x in np.linspace(0,1,n)]+[(x*L,-D*.35*math.sin(math.pi*x)+kick*x*x) for x in np.linspace(1,0,n)[1:-1]])
DZ=lambda x,y:float(A.z_dach(np.array([float(x)]),np.array([float(y)]))[0])
def sp_dach():
    x=np.linspace(-452,452,31);y=-690+70*(np.abs(x)/452)**2.6;Z=V3([MESS('dach',(a,b,2500),(0,0,-1)) for a,b in zip(x,y)]);pts=np.c_[x,y,Z-1.];q=np.tile([0,-1,0.],(31,1));return leiste3((pts,q,1-.55*(np.abs(x)/452)**6),tropfen(165,17,30),'lack2')
def sp_buerzel():
    s=np.linspace(-520,520,41);z=952.;B_=V3([K0(abs(a),z)*[np.sign(a) if a else 1,-1,1] for a in s]);q=np.c_[B_[:,0]*.25/520,-np.ones(41)]
    q=np.c_[q,np.zeros(41)];q/=np.linalg.norm(q,axis=1,keepdims=True);return leiste3((B_-q*26+[0,0,2],q,1-.7*(np.abs(s)/520)**5),tropfen(92,14,34),'lack')
def sp_fluegel():
    p=P();n=33;x=np.linspace(-590,590,n);sec=tropfen(235,30,34,13);c=lambda x:np.c_[x,np.full(len(x),-985.),np.full(len(x),1592.)];p+=leiste3((c(x),np.tile([0,-1,0.],(n,1)),np.ones(n)),sec,'schwarz');p+=leiste3((c(x)+[0,-215,46],np.tile([0,-1,0.],(n,1)),np.ones(n)*.36),sec,'rot')
    for s in(1,-1):
        p.add(ext(ccw(fillet([(-960,1548),(-960,1640),(-1100,1672),(-1300,1700),(-1300,1560),(-1200,1530)],[20,30,40,20,20,30],15,True)),0,5,1.5,k=1).xf(np.array([[0,0,1.],[1,0,0],[0,1,0]]),(s*592-2.5,0,0)),'schwarz')
        o=ccw(fillet([(-1000,1010),(-1036,990),(-1062,985),(-1092,1230),(-1132,1594),(-1040,1594),(-1052,1500)],[4,6,6,120,8,8,80],20,True));L=[ccw(fillet([(-1052,1120),(-1068,1120),(-1090,1330),(-1072,1330)],7,20,True)),ccw(fillet([(-1070,1370),(-1096,1370),(-1112,1540),(-1072,1540)],9,20,True))]
        p.add(ext(o,0,9,1.6,L,k=1).xf(np.array([[0,0,1.],[1,0,0],[0,1,0]]),(s*300-4.5,0,0)),'gefraest');p.add(ext(rrect(64,110,8),0,7,2.,k=1).xf(**ra((s*300,-1032,992),(0,-.55,1))),'schwarz')
        for y in(-34,34):p+=P().__add__(bolt(8,13,6)).xf(**ra(V3([s*(300+20),-1032,998])+V3([0,1,.55])*y*.75,(0,-.55,1)))
    return p
def umriss(z,d,smax_=560,n=61,ymin=None):
    """Umriss des Stoßfängers in Höhe z, d nach außen (vorn)"""
    s=np.linspace(-smax_,smax_,n);q=V3([K0(abs(a),z)*[np.sign(a) if a else 1,1,1] for a in s])[:,:2];q[:,1]+=26*np.exp(-(q[:,0]/470)**8);t=np.gradient(q,axis=0);t/=np.linalg.norm(t,axis=1,keepdims=True);return q+np.stack([-t[:,1],t[:,0]],1)*d
def splitter(d=34.):
    a=umriss(230,d);b=umriss(230,-70);o=np.concatenate([a,b[::-1]]);o=ccw(V3(Polygon(o).buffer(0).buffer(-8).buffer(8).exterior.coords)[:-1]);p=P((ext(o,184,193,2.4,k=2),'schwarz',None));c=umriss(230,6);p.add(ext(ccw(np.concatenate([umriss(230,5),umriss(230,-9)[::-1]])),192,214,1.5,k=1),'schwarz')
    for x in(-300,300):q=umriss(230,d-12);y=float(np.interp(x,q[:,0],q[:,1]));p+=rohr([(x,y,193),(x*.985,y-24,262)],3.,'edelstahl',8,0)
    return p
def schweller_tief():
    p=P();y=np.linspace(-505,505,31);x=V3([float(A.fS(np.array([a]),np.array([205.]))[0][0]) for a in y]);f=1-.5*(np.abs(y)/505)**8;pts=np.c_[x-34,y,np.full(31,196.)];sec=ccw(fillet([(0,14),(26,14),(52,-8),(76,-14),(76,-22),(20,-26),(0,-22)],[2,8,10,3,3,8,2],20,True))
    r=leiste3((pts,np.tile([1.,0,0],(31,1)),f),sec,'schwarz');p+=r+r.mir();return p
def k_lippe():return splitter()
def k_satz():return splitter(40.)+schweller_tief()+H_(splitter(22.))
def k_diff():
    p=P();o=lambda x:ccw(fillet([(-1010,166),(-1090,176),(-1228,262),(-1232,250),(-1140,158),(-1100,140),(-1010,150)],[2,30,2,2,40,20,2],15,True));M=np.array([[0,0,1.],[1,0,0],[0,1,0]])
    pr=ccw(fillet([(-1010,166),(-1090,176),(-1228,262),(-1222,268),(-1086,184),(-1010,174)],[0,30,0,0,30,0],15,True));p.add(ext(pr,-330,330,1.,k=1).xf(M),'schwarz')
    for x in(-324,-162,0,162,324):p.add(ext(o(x),-3,3,1.2,k=1).xf(M,(x,0,0)),'schwarz')
    for x in(-243,243):p.add(ext(rrect(110,8,3),0,4,1.,k=1).xf(**ra((x,-1229,256),(0,-1,.1))),'rot')
    return p
def k_breit():
    ar=sdA(A.E_AR);fl=A.pol(A.E_AR,[(1190,560),(1190,151),(1159,151)],A.E_IN[::-1]).difference(A.nach_s(A.D_STREIF.buffer(3)));fl=max(pg(fl),key=lambda g:g.area).intersection(box(300,214,1165,900));fl=max(pg(fl),key=lambda g:g.area)
    f=A.versetzt(A.fA,lambda a,b:3+30*A.st5(ar(a,b)/42),-1);ll=[LineString(resample(A.E_AR,60)*(1-w)+resample(A.E_IN,60)*w).intersection(fl.buffer(-8)) for w in(.2,.4,.6,.8)];r=A.haut(fl.buffer(-1),f,'kabel',-1,r=4.,tief=30.,tol=1.2,hmax=90,hb=48,linien=[l for l in ll if not l.is_empty])
    M=resample(A.E_AR*.62+resample(A.E_IN,len(A.E_AR))*.38,60)
    for i in range(6,56,6):
        a,b=M[i]
        if fl.buffer(-14).contains(Point(a,b)):q=f(np.array([a]),np.array([b]))[0];n=A.nrm(f,np.array([a]),np.array([b]),-1)[0];r.add(rev([(7,0),(7,1.5),(5.5,4.5),(0,5.6)],14).xf(**ra(q,n)),'edelstahl')
    r+=r.mir();return r+H_(r)
def sdA(L):
    ln=LineString(L);import shapely
    return lambda a,b:shapely.distance(shapely.points(np.asarray(a,float),np.asarray(b,float)),ln)
def k_lappen():
    p=P()
    for v in(1,-1):
        for s in(1,-1):
            y=538. if v>0 else -1176.;o=ccw(fillet([(-74,0),(74,0),(80,-215),(-80,-215)],[6,6,18,18],20,True));z=330.;p.add(ext(o,-2,2,.8,k=1).xf(np.array([[1.,0,0],[0,0,-1],[0,1,0]]),(s*608,y,z)),'rot');p.add(ext(rrect(150,20,3),-4,4,1.,k=1).xf(np.array([[1.,0,0],[0,0,-1],[0,1,0]]),(s*608,y+4,z-6)),'schwarz')
            for x in(-55,0,55):p+=bolt(6,10,4).xf(**ra((s*608+x,y-1,z-6),(0,-1,0)))
    return p
def u_alu():
    o=ccw(fillet([(-330,-540),(330,-540),(330,900),(270,1070),(-270,1070),(-330,900)],[40,40,60,40,40,60],20,True));L=[ccw(fillet([(x-14,y-60),(x+14,y-60),(x+14,y+60),(x-14,y+60)],13,30,True)) for x in(-200,0,200) for y in(640,840)];g=ext(o,143,148,1.6,L,k=1);p=P((g,'gefraest',None))
    for x in(-240,-120,0,120,240):p.add(ext(ccw(fillet([(x-9,-480),(x+9,-480),(x+9,520),(x-9,520)],8,30,True)),139.5,143.5,2.,k=1),'gefraest')
    for x in(-306,306):
        for y in(-500,-200,100,400,700,900):p.add(rev([(9,0),(9,-2),(6,-5),(0,-6)],14).flip().xf(t=(x,y,143)),'edelstahl');p.add(tube([(x,y,147),(x,y,190)],5,8,caps='flat'),'schwarz')
    return p
def u_glatt():
    h=[(0,1090),(318,1090),(338,1060),(338,560),(372,520),(598,520),(598,-520),(500,-520),(448,-566),(448,-1090),(430,-1108),(0,-1108)];o=ccw(np.concatenate([V3(h),(V3(h)*[-1,1])[::-1][1:-1]]));p=P((ext(o,147,152,1.6,k=1),'kabel',None))
    for y in(-520,0,520):p.add(ext(ccw(V3([(-330,y-2),(330,y-2),(330,y+2),(-330,y+2)])),145.6,147.2,.3,k=1),'schwarz')
    for x in(-300,300):
        for y in range(-1040,1080,210):p.add(rev([(8,0),(8,-1.5),(0,-3)],12).flip().xf(t=(x,y,147)),'edelstahl');p.add(tube([(x,y,150),(x,y,190)],5,6,caps='flat'),'schwarz')
    return p
# ================================================================ Aufkleber (Folie .8 mm über dem Blech)
KW=dict(tol=.35,hmax=70,hb=30)
def folie(f,sg,fl,m,d=.8):
    p=P()
    for q in pg(fl):p.add(A.flaeche(q,A.versetzt(f,d,sg),sg,**KW),m)
    return p
TUERF=A.D_T.buffer(-10,join_style=1).intersection(box(-700,292,700,A.TW-8)).difference(Polygon(A.L_MD).buffer(14));_griff=Polygon(A.L_GR*[-1,1]).buffer(10).union(Polygon(A.L_FE).buffer(10))
def tuer_folie(fl,m):return folie(A.fD,1,fl.intersection(TUERF).difference(_griff),m)
def d_seite():
    return tuer_folie(box(-700,600,700,690),'dekor2')+tuer_folie(box(-700,701,700,712),'dekor2')
def d_karo():
    c=56;return tuer_folie(unary_union([box(-560+i*c,560+j*c,-560+(i+1)*c,560+(j+1)*c).buffer(.05) for i in range(20) for j in range(4) if (i+j)%2==0 and (i<8 or (i+j)%4==0 or i%5<3)]),'dekor2')
def zahl(t,h,f=A.SCHRIFT):
    g=text_polys(t,f,h)[0];r=[]
    for q in g:
        r.append(Polygon(q[0],q[1]))
    u=unary_union(r);x0,y0,x1,y1=u.bounds;return affinity.translate(u,-(x0+x1)/2,-(y0+y1)/2)
def d_nummer():
    c=Point(-60,640).buffer(150,quad_segs=20);z=affinity.translate(zahl('25',170),-60,640);r=c.difference(Point(-60,640).buffer(141,quad_segs=20));return tuer_folie(c.buffer(-10).difference(z.buffer(.2)),'dekor2')+tuer_folie(r.union(z),'schwarz')
def d_haube():
    fl=box(-640,A.TW-TWU,640,A.TW-12);fl=Polygon(A.spiegelS(np.concatenate([[(0,941)],V3(A.E_BL)[2:9],A.E_BUG[6:-1]-[12,0],[(827,A.TW-12),(0,A.TW-12)]]))).buffer(0);return folie(A.fB,-1,fl,'kabel')
TWU=60
def d_blitz():
    z=Polygon([(-480,560),(-190,640),(-215,586),(120,664),(92,610),(470,705),(150,770),(178,716),(-160,742),(-130,690),(-480,700)]);return tuer_folie(z,'dekor2')+tuer_folie(z.buffer(9,join_style=2).difference(z.buffer(.2)),'schwarz')
def d_punkte(teil):
    if teil=='tuer':return tuer_folie(unary_union([Point(x,y).buffer(r) for x,y,r in((-330,690,46),(-60,820,40),(-90,560,52),(170,690,44),(370,820,36),(-420,430,40),(300,575,40))]),'schwarz')
    return folie(A.fB,-1,unary_union([Point(s*x,y).buffer(r) for s in(1,-1) for x,y,r in((180,985,40),(470,1000,44),(250,585,34),(640,740,38))]+[Point(0,700).buffer(36)]).difference(A.P_BL.buffer(8)).difference(Polygon(A.L_MU).buffer(14)).difference(Polygon(A.L_MU*[-1,1]).buffer(14)).difference(A.P_EI.buffer(8)),'schwarz')
def s_keil():
    q=A.PWS.intersection(box(-700,1322,700,1450));return P(*[x for d in(.5,1.) for x in [(A.flaeche(A.scheibe3(q,A.y_front).buffer(-3),lambda a,b,d=d:A.G(a,b,d),1,tol=.4,hmax=90,hb=40),'glas_dunkel',None)]])
# ================================================================ Dach und Bügel
def traeger(ys=(380.,-330.)):
    p=P();r=[]
    for y in ys:
        zt=DZ(0,y)+46;x=np.linspace(-520,520,9);sec=ccw(rrect(46,20,9,30));p.add(ext(sec,-535,535,3.,k=2).xf(np.array([[0,0,1.],[1,0,0],[0,1,0]]),(0,y,zt)),'gefraest');r.append(zt)
        for s in(1,-1):
            z=MESS('dach',(s*452,y,2500),(0,0,-1));p.add(ext(rrect(70,84,12),0,9,3.,k=1).xf(**ra((s*452,y,z-2),(s*.22,0,1))),'gummi');p.add(ext(rrect(44,58,9),6,zt-z-6,4.,k=1).xf(t=(s*455,y,z)),'schwarz');p.add(rev([(9,0),(9,5),(7,9),(0,10)],14).xf(**ra((s*478,y,(z+zt)/2),(s,0,0))),'edelstahl')
    return p,max(r)+10
def gurt(pts,b=26.,m='rot'):p=P();p.add(sweep(spline(V3(pts),40),rrect(b,2.4,1.,90),up=(0,1,0)),m);return p
def g_traeger():return traeger()[0]
def g_korb():
    p,z=traeger();x,y0,y1=490,-560,560;r=11.
    for h in(14,120):q=fillet([(-x,y0,z+h),(x,y0,z+h),(x,y1,z+h),(-x,y1,z+h)],70,15,True);q=V3(q);p.add(tube(np.concatenate([q,q[:1]]),r,10),'schwarz')
    for i in range(9):yy=y0+70+(y1-y0-140)*i/8;p+=rohr([(-x,yy,z+14),(x,yy,z+14)],7,'schwarz',8,0)
    for s in(1,-1):
        for yy in np.linspace(y0+80,y1-80,6):p+=rohr([(s*x,yy,z+14),(s*x,yy,z+120)],7,'schwarz',8,0)
        for xx in(-330,-110,110,330):p+=rohr([(xx,y0 if s<0 else y1,z+14),(xx,y0 if s<0 else y1,z+120)],7,'schwarz',8,0)
    p.add(ext(ccw(V3([(-430,z+24),(430,z+24),(410,z+130),(300,z+158),(-300,z+158),(-410,z+130)])),-2,2,1.5,k=1).xf(np.array([[1.,0,0],[0,0,-1],[0,1,0]]),(0,y1+13,0)),'schwarz')
    return p
def g_box():
    p,z=traeger();n=31;y=np.linspace(-1,1,n);R=[];a=np.linspace(0,2*np.pi,40,endpoint=False);w=lambda t,e:np.sign(t)*np.abs(t)**(2/e)
    for q in y:k=(1-abs(q)**7)**(1/2.6);kh=(1-np.abs(q)**(5 if q<0 else 3))**.5;R.append(np.stack([355*k*w(np.cos(a),4.),np.full(40,-40+640*q),z+150+150*kh*w(np.sin(a),3.)*np.where(np.sin(a)>0,1.,.95)],1))
    g=grid(np.stack(R),False,True);p.add(clean(aussen(g,V3([0,-40,z+150]))),'schwarz')
    sm=np.stack([np.concatenate([356.5*(1-np.abs(y)**7)**(1/2.6),-356.5*(1-np.abs(y[::-1])**7)**(1/2.6)]),np.concatenate([-40+640*y,-40+640*y[::-1]]),np.full(2*n,z+122)],1);p.add(tube(sm[1:-1],4.,6),'gummi')
    for s in(1,-1):
        for yy in(-330,250):p.add(ext(rrect(60,22,5),0,6,2.,k=1).xf(**ra((s*355,yy,z+122),(s,0,0))),'gefraest')
    return p
def g_brett():
    p,z=traeger();n=61;L=2050.;t=np.linspace(0,1,n);b=255*np.sin(np.pi*np.clip(t,1e-4,1-1e-4)**.82)**.62;roc=70*np.clip((t-.72)/.28,0,1)**2+24*np.clip((.2-t)/.2,0,1)**2;a=np.linspace(0,2*np.pi,24,endpoint=False);R=[]
    for i in range(n):d=32*np.sin(np.pi*np.clip(t[i],.012,.988))**.5;R.append(np.stack([b[i]*np.sign(np.cos(a))*np.abs(np.cos(a))**.7,np.full(24,-1080+L*t[i]),z+38+roc[i]+d*np.sin(a)],1))
    g=aussen(grid(np.stack(R),False,True),V3([0,-60,z+38]));p.add(g,'dekorw');o=lambda x0,x1:grid(np.stack([np.stack([np.full(2,0.)+V3([x0,x1])*b[i]/255,np.full(2,-1080+L*t[i]),np.full(2,z+38+roc[i]+32*np.sin(np.pi*np.clip(t[i],.012,.988))**.5+1.2)],1) for i in range(4,n-3)]),False,False)
    for x0,x1,m in((-34,34,'orange'),(-58,-44,'nitro'),(44,58,'nitro')):p.add(gz(o(x0,x1)),m)
    for yy in(380,-330):h=z+38+33;p+=gurt([(-500,yy,z-14),(-300,yy,z+6),(-256,yy,h-30),(-180,yy,h),(180,yy,h),(256,yy,h-30),(300,yy,z+6),(500,yy,z-14)])
    return p
def g_ersatz():
    p,z=traeger();w=(reifen()+stahlrad()).xf(t=(0,25,z+78));p+=w;h=z+78+79;p+=gurt([(-500,25,z-10),(-330,25,z+20),(-288,25,h-30),(-240,25,h),(240,25,h),(288,25,h-30),(330,25,z+20),(500,25,z-10)],34)
    for s in(1,-1):p+=rohr([(s*300,-330,z+2),(s*300,380,z+2)],10,'schwarz',10,0);p+=rohr([(s*497,-330,z-14),(s*497,380,z-14)],7,'schwarz',8,0)
    return p
def b_front():
    p=P();r=24.
    for s in(1,-1):
        p+=rohr([(s*250,1100,205),(s*255,1252,225),(s*262,1272,420),(s*240,1262,640),(s*0,1268,700)],r,'edelstahl',16,70);p+=rohr([(s*262,1270,360),(s*430,1262,380),(s*452,1244,520),(s*245,1264,600)],17,'edelstahl',14,60);p.add(ext(rrect(70,60,8),0,8,2.,k=1).xf(**ra((s*250,1108,205),(0,1,0))),'schwarz')
    p+=rohr([(-256,1272,520),(256,1272,520)],17,'edelstahl',14,0);p+=rohr([(-262,1272,300),(262,1272,300)],17,'edelstahl',14,0);return p
# ================================================================ Licht, Spiegel, Schild
def l_rally():
    p=rohr([(-470,1115,742),(-440,1196,748),(440,1196,748),(470,1115,742)],15,'schwarz',12,50)
    for x in(-330,-112,112,330):
        o=V3([x,1222,836]);q=P((lathe([(0,-78),(30,-76),(58,-58),(74,-30),(80,-8),(80,4),(76,6),(74,-2)],36,2.),'schwarz',None),(gz(rev([(74,-4),(60,-18),(30,-30),(0,-34)],32)),'licht_zusatz',None),(gz(rev([(15,-32),(15,-12),(12,-8),(0,-8)],18)),'chrom',None),(gz(rev([(76,3.4),(50,7),(0,9)],32)),'glas',None),(lathe([(75,2),(82,2),(82,8),(75,8)],36,1.2,closed_prof=True),'chrom',None))
        for i in(-1,0,1):q.add(ext(rrect(2.4,150 if i==0 else 128,1),9.5,11.5,.4,k=1).xf(t=(i*38,0,0)),'schwarz')
        p+=q.xf(**ra(o,(0,1,-.03)));p+=rohr([(x,1196,748),(x,1200,770)],9,'edelstahl',10,0);p.add(ext(rrect(40,10,3),0,14,1.,k=1).xf(t=(x,1200,756)),'schwarz')
    return p
def l_wimpern():
    p=P()
    for s in(1,-1):
        c=A.LAMPE*[s,1,1]
        for i in range(8):
            a=math.radians(38+i*15);r0=60.;e=V3([math.cos(a),0,math.sin(a)]);o=c+e*r0+V3([0,-6,0]);L=52+14*math.sin(math.pi*i/7);pts=[o+V3([0,4,0]),o+e*L*.4+V3([0,24,-3]),o+e*L*.8+V3([0,36,6]),o+e*L*1.02+V3([0,38,16])]
            pts=[V3([q[0],max(q[1],MESSY(q[0],q[2])+3),q[2]]) for q in pts];q=spline(V3(pts),9);p.add(tube(q,[4.4,4.2,4,3.6,3.2,2.7,2.1,1.5,.8],7),'schwarz')
    return p
def l_dritte():
    z=1298.;M=achse((0,-1,.55),(0,0,1));o=V3([0,-MESSH(0,z)+16,z]);return P((ext(rrect(330,20,6),-12,0,2.,k=1),'schwarz',None),(ext(rrect(316,11,4),-1,2.4,1.,k=1,bot=False),'brems3',None)).xf(M,o)
def l_led(s):
    q=A.auf(A.versetzt(A.fD,0.,1),418,612,1);p=P((ext(rrect(20,58,9),-1,5,2.4,k=2,bot=False),'schwarz',None),(ext(rrect(12,48,6),4,7.4,2.,k=2,bot=False),'blinker_X',None)).xf(**q);return p
def unterlicht():
    p=P()
    for s in(1,-1):p.add(tube([(s*596,-470,170),(s*596,470,170)],6,8,caps='flat'),'unterlicht')
    for y in(1080,-1080):p.add(tube([(-300,y,176),(300,y,176)],6,8,caps='flat'),'unterlicht')
    return p
def sp_kappe(m):
    ax=unit((-.10,1,.04));return P((lathe([(54.9,1),(55.6,2),(54.4,10),(50.6,20),(44,30),(34.5,40),(23,48.8),(13.6,54.8),(9,58),(7,59),(0,59.2)],36,0),m,None)).xf(**ra(V3([717,440,1031]),ax))
def sp_pano():
    z=1338.;y=MESSI(0,z)-52;x=np.linspace(-150,150,17);r=np.stack([np.stack([x,np.full(17,y)-0.00055*x*x*-1*-1,z+h*np.sqrt(np.clip(1-(x/160)**6,0,1))],1) for h in np.linspace(-31,31,7)]);g=grid(r,False,False);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if n[:,1].sum()<0 else g.flip();p=P((g.xf(t=(0,-1.,0)),'spiegel',None));o=ccw(np.concatenate([np.c_[x,z+34*np.sqrt(np.clip(1-(x/162)**6,0,1))],np.c_[x[::-1],z-34*np.sqrt(np.clip(1-(x[::-1]/162)**6,0,1))]]))
    k=ext(ccw(rrect(312,70,26,c=(0,z))),0,20,5.,k=2).xf(np.array([[1.,0,0],[0,0,1],[0,1,0]]));k=aussen(Geo(k.V+np.c_[k.V[:,0]*0,y-.4-.00055*k.V[:,0]**2,k.V[:,0]*0],k.T),V3([0,y+10,z]));p.add(k,'schwarz');p+=rohr([(0,y+16,z+6),(0,y+44,z+16)],9,'schwarz',10,0);return p
def rahmen():
    p=P((ext(ccw(rrect(136,160,10)),-1,5,1.8,[rrect(112,136,5)],k=2),'schwarz',None));return p
# ================================================================ Innen
def nm(f,a,b,e=.6):X=f(a,b);n=np.cross(f(a+e,b)-X,f(a,b+e)-X);return n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-9)
OB=lambda a,b,d=4.3:np.stack([a,b,_zs(a,b)+d],1);LE=lambda a,b,d=13.2:np.stack([a,_yc(b)+_wang(a,b)+d,b],1)
def feld(f,x0,x1,b0,b1,m,sg,nx=7,nb=22,breit=None):
    a,b=np.meshgrid(np.linspace(-1,1,nx),np.linspace(b0,b1,nb),indexing='ij');w=breit(b) if breit else (x1-x0)/2;Q=f((x0+x1)/2+a.ravel()*np.ravel(w*np.ones_like(b)),b.ravel()).reshape(nx,nb,3);g=grid(Q,False,False);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);return P((g if np.sum(n*V3(sg))>0 else g.flip(),m,None))
def sitz2(mk):q=mk();return q.xf(t=SITZ_L)+q.xf(t=SITZ_R)
def s_bezug():
    def mk():
        q=P((I._sitz_schale(),'plastik',None),(I._sitz_polster(),'sitz',None))+I._sitz_naehte()
        for x in(-52,0,52):q+=feld(lambda a,b:OB(a,b,5.),x-13,x+13,-520,-110,'orange',(0,0,1),4,24);q+=feld(lambda a,b:LE(a,b,14.),x-13,x+13,545,572,'orange',(0,1,0),4,4);q+=feld(lambda a,b:LE(a,b,14.),x-13,x+13,770,1015,'orange',(0,1,0),4,16)
        return q
    return sitz2(mk)
def s_leder(m,naht):
    def mk():
        q=P((I._sitz_schale(),'plastik',None),(I._sitz_polster(),m,None));c=lambda q_,f,n:(lambda X:_naht(X,n,8,4,.8,.9,False))(f(q_[:,0],q_[:,1]));w=135
        def linien(f,b0,b1,sg,frei=None):
            for s in(1,-1):
                for k in np.arange(-900,900,58.):
                    t=np.linspace(b0,b1,60);x=s*(t-(b0+b1)/2)+k;ok=np.abs(x)<w
                    if frei is not None:ok&=~frei(x,t)
                    for g in np.split(np.flatnonzero(ok),np.flatnonzero(np.diff(np.flatnonzero(ok))>1)+1):
                        if len(g)>5:N_=nm(f,x[g],t[g]);N_=N_*np.sign(np.sum(N_*V3(sg),1,keepdims=True));q.add(_naht(f(x[g],t[g]),N_,8,4,.8,.9,False),naht)
        linien(OB,-520,-110,(0,0,1));linien(LE,770,1010,(0,1,0));return q+I._sitz_naehte()
    return sitz2(mk)
@cached
def _schale():
    """Schalensitz: hohe Wangen an Lehne und Sitz, zwei Gurtlöcher, dünne Schale"""
    def wa(x,z):return np.interp(z,[400,480,620,780,900,990,1060,1120],[86,104,118,122,96,56,16,0])*(np.abs(x)/195.)**3.2
    def wl(z):return np.interp(z,[400,500,620,770,900,1000,1060,1130,1200,1262],[205,206,200,198,212,214,176,128,112,96])
    def f(x,y,z):
        ax=np.abs(x);b=smax(ax-wl(z),np.abs(y-(_yc(z)+wa(x,z)-20))-10,10);b=smax(b,z-1262-(-ax*ax/200.),14);b=smax(b,430-z,6);b=smax(b,-kissen(ax-62,z-1086,0,34,17,15),4)
        zs=_zs(x,y)+30*(ax/200)**5;s=smax(kissen(x,y+330,0,208,282,96),np.abs(z-(zs-16))-12,10);k=smax(kissen(x,y+330,0,150,220,40),np.abs(z-345)-82,8);return smin(smin(b,s,30),k,10)
    return sdf_geo(f,(-222,-775,262),(222,-40,1272),6.,tris=5200)
@cached
def _schalenpolster():
    def f(x,y,z):
        ax=np.abs(x);s=smax(kissen(x,y+318,0,150,226,60),np.abs(z-(_zs(x,y)-12))-15,12);b=smax(kissen(x,z-750,0,126,190,50),np.abs(y-(_yc(z)+_wang(x,z)))-14,12);h=smax(kissen(x,z-1190,0,70,48,24),np.abs(y-(_yc(z)+2))-14,12);return np.minimum(np.minimum(s,b),h)
    return sdf_geo(f,(-190,-760,380),(190,-70,1262),5.4,tris=2600)
def s_schale():
    def mk():
        q=P((_schale(),'schwarz',None),(_schalenpolster(),'sitz',None));q+=feld(lambda a,b:LE(a,b,15.2),-40,40,600,900,'rot',(0,1,0),5,18);return q
    return sitz2(mk)
def s_fell():
    def mk():
        g=I._sitz_polster();g=finish_(g);V=g.V;n=A.g_n(g) if g.N is not None else None
        r=np.sin(V[:,0]*.21+V[:,2]*.13)*np.sin(V[:,1]*.19+1.3)*np.sin(V[:,2]*.23+.4);W=V+n*(6.5+3.2*r[:,None]+rng.normal(0,1.4,(len(V),1)));return P((I._sitz_schale(),'plastik',None),(Geo(W,g.T),'fell',None))
    return sitz2(mk)
def finish_(g):
    q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);N=np.zeros_like(g.V);np.add.at(N,g.T.ravel(),np.repeat(n,3,0));N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9;return Geo(g.V,g.T,g.UV,N[g.T])
def ring(Rm,r,m,z=0.,n=72,k=14,oval=1.):
    a=np.linspace(0,2*np.pi,n,endpoint=False);b=np.linspace(0,2*np.pi,k,endpoint=False);Q=np.stack([np.stack([(Rm+r*np.cos(b))*np.cos(t),(Rm+r*np.cos(b))*np.sin(t),z+r*oval*np.sin(b)],1) for t in a]);g=grid(Q,True,True);n_=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);d=np.hypot(c[:,0],c[:,1])[:,None];c=c-np.c_[c[:,:2]/d*Rm,np.full(len(c),z)];return P((g if np.sum(n_*c)>0 else g.flip(),m,None))
def lenk(kranz,tiefe,speiche,marke=False,mitte='schwarz',Rm=184.):
    """dreispeichiges Lenkrad, lokal: z zum Fahrer, y oben. tiefe = Schüssel"""
    p=ring(Rm,14.5,kranz,0.);al=[]
    for w in(0,180,270):al.append(strahl(w,20,Rm-4,20,13) if w else Polygon([(20,-20),(Rm-4,-13),(Rm-4,13),(20,20)]))
    q=unary_union([Point(0,0).buffer(48)]+al).buffer(8,quad_segs=4).buffer(-8,quad_segs=4);L=[loch(affinity.rotate(Point(r,0).buffer(b),w,origin=(0,0))) for w in(0,180,270) for r,b in((82,8.5),(112,7),(138,5.6))];g=platte(V3(q.exterior.coords)[:-1],-2.5,2.5,.8,1,L,14.,True);r=np.hypot(g.V[:,0],g.V[:,1]);p.add(Geo(g.V-np.c_[g.V[:,:2]*0,tiefe*np.interp(r,[52,150],[1,0])],g.T),speiche)
    p.add(lathe([(0,-64),(46,-64),(50,-58),(50,-tiefe-4),(44,-tiefe+2),(0,-tiefe+2)],36,1.5),'schwarz');p.add(gz(rev([(27,-tiefe+2),(27,-tiefe+9),(24,-tiefe+12),(0,-tiefe+13.5)],28)),mitte)
    for i in range(6):a=math.pi*(i/3+1/6);p.add(rev([(4.5,0),(4.5,2),(3,4),(0,4)],10).xf(t=(37*math.cos(a),37*math.sin(a),-tiefe+2)),'edelstahl')
    if marke:a=np.radians(np.linspace(82,98,5));p.add(tube(np.stack([Rm*np.cos(a),Rm*np.sin(a),a*0],1),15.4,14,caps='flat'),'rot')
    return p.xf(LR,LR_O)
def l_plusch():
    p=I._lenkrad_lokal();q=P(*[(g,m,b) for g,m,b in p.it]);Rm=184.;vb=-165.;al=math.acos(-vb/Rm);bog=np.linspace(-np.pi/2+al+.16,3*np.pi/2-al-.16,104);ub=math.sin(al)*Rm;ec=lambda s:[(s*(ub+14),vb+9),(s*(ub-6),vb+1.4),(s*(ub-26),vb)]
    w=resample(V3([(Rm*math.cos(t),Rm*math.sin(t),0) for t in bog]+[(x,y,0) for x,y in ec(-1)]+[(x,vb,0) for x in(-45,-20,0,20,45)]+[(x,y,0) for x,y in ec(1)[::-1]]),120,True);b=np.linspace(0,2*np.pi,16,endpoint=False);d,X,Y=frames(np.concatenate([w[-1:],w,w[:1]]),(0,0,1.));X,Y=X[1:-1],Y[1:-1];r=21.5+rng.normal(0,1.5,(120,16))+1.4*np.sin(np.arange(120)*1.1)[:,None]
    g=grid(w[:,None]+X[:,None]*(r*np.cos(b))[...,None]+Y[:,None]*(r*np.sin(b))[...,None],True,True);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);m=w[np.argmin(np.linalg.norm(c[:,None]-w[None],axis=2),1)];q.add(g if np.sum(n*(c-m))>0 else g.flip(),'rosa');return q.xf(LR,LR_O)
def hebel():
    a,b=V3([0,-198,500]),V3([0,52,484]);d=unit(b-a);M=achse(d);p=P();p.add(ext(rrect(20,30,5),0,130,3.,k=1).xf(M,a),'gefraest');gr=[(0,13),(.04,16.5),(.88,17.5),(.94,20),(1,18)];p.add(tube([a+d*112,b],gr,20,caps='flat',bev=1.5),'rot')
    for i in range(10):p.add(rev([(17,-1.6),(18.6,-1),(18.6,1),(17,1.6)],16).xf(aim(d),a+d*(130+i*10)),'schwarz')
    p.add(lathe([(0,0),(15,0),(15,70),(11,76),(0,76)],20,1.5).xf(aim(d),a+d*14+V3([0,0,31])),'edelstahl');p.add(lathe([(0,0),(18,0),(18,34),(12,38),(0,38)],18,2.).xf(t=a+d*40+V3([0,0,42])),'dekorw');p+=rohr([a+d*14+V3([0,0,31]),a+V3([0,-40,28]),a+V3([10,-70,-40]),a+V3([20,-60,-90])],4.5,'rot',8,20)
    p.add(tube([b-d*2,b+d*5.5],[12,11],16,caps='flat',bev=2.),'edelstahl');return p
def t_tablet():
    n=(0,-.965,.26);M=achse(n);o=V3([52,262,1046]);p=P((ext(rrect(252,166,12),-8,0,3.,k=2),'schwarz',None),(ext(rrect(236,150,5),-.5,.6,.3,k=1,bot=False),'schirm',None))
    li=lambda q,b,m:p.add(tube([(x,y,.9) for x,y in q],b/2,5),m)
    li([(-112,-30),(-60,-12),(-10,-20),(40,20),(112,28)],5,'dekorw');li([(-30,-72),(-22,-18),(10,40),(4,72)],4,'dekorw');li([(-22,-18),(-10,-20),(40,20),(62,24)],3.4,'orange');p.add(ext(ccw(V3([(0,12),(8,-8),(0,-3),(-8,-8)])),.8,2.,.3,k=1).xf(rotm((0,0,1),-40),(-22,-18,0)),'zeiger')
    p.add(ext(rrect(60,20,4,c=(-80,56)),.4,1.4,.3,k=1),'dekorw');p=p.xf(M,o);p+=rohr([o-V3(n)*10+V3([0,10,-20]),V3([52,330,1010]),V3([52,340,968])],13,'schwarz',12,20);p.add(lathe([(0,0),(44,0),(44,5),(36,11),(0,12)],26,2.).xf(t=(52,341,964)),'schwarz');return p
def t_uhren():
    p=P();b=P()
    for i,(x,w) in enumerate(((150,-30),(222,50),(294,10))):
        z=950.;o=V3([x,520,z+42]);q=P((lathe([(0,-46),(24,-44),(33,-30),(35,-4),(35,6),(31,8),(30,1)],32,1.5),'schwarz',None),(gz(rev([(30,0),(0,.6)],32)),'dekorw',None),(gz(rev([(30.5,3),(0,4.2)],24)),'glas',None))
        for k in range(9):a=math.radians(-220+k*32.5)*-1;q.add(ext(rrect(8 if k%4==0 else 5,1.6,.3),.6,1.2,.1,k=1).xf(rotm((0,0,1),math.degrees(a)),(24*math.cos(a),24*math.sin(a),0)),'schwarz')
        q.add(ext(ccw(V3([(-6,-1.6),(23,-.6),(23,.6),(-6,1.6)])),1.2,2.,.2,k=1).xf(rotm((0,0,1),90+w)),'zeiger');q.add(rev([(4,1),(4,3),(0,3.4)],12),'schwarz');p+=q.xf(achse((0,-.98,.2)),o);p.add(ext(rrect(30,40,6),-2,18,2.,k=1).xf(t=(x,528,z)),'schwarz')
    p.add(ext(rrect(212,46,14,c=(222,528)),946,953,2.,k=1),'schwarz');return p
def t_handy():
    n=(.25,-.93,.27);M=achse(n);o=V3([165,238,985]);p=P((ext(rrect(76,156,11),-8,0,2.5,k=2),'schwarz',None),(ext(rrect(69,148,8),-.4,.5,.2,k=1,bot=False),'schirm',None),(ext(rrect(30,30,7,c=(0,34)),.3,1.2,.3,k=1),'dekorw',None),(ext(rrect(54,8,3,c=(0,-8)),.3,1.1,.3,k=1),'dekorw',None),(ext(rrect(40,8,3,c=(-7,-24)),.3,1.1,.3,k=1),'dekorw',None))
    for s in(1,-1):p.add(ext(rrect(8,46,3),-12,5,1.6,k=1).xf(t=(s*42,0,0)),'gummi')
    p.add(ext(rrect(92,30,6),-18,-8,2.,k=1),'schwarz');p=p.xf(M,o);p+=rohr([o-V3(n)*17,V3([158,262,958]),V3([155,275,930])],8,'schwarz',10,12);p.add(ext(rrect(48,40,6),0,12,2.,k=1).xf(achse((0,-1,.1)),(155,252,925)),'schwarz');return p
def tief_(o,R,n,m='schwarz',ring_='edelstahl',oben=(0,0,1)):
    """Lautsprecher: Rand, Sicke, Membran, Staubkappe"""
    p=P((lathe([(R*.86,-3),(R,-3),(R,5),(R*.96,8),(R*.86,8)],40,1.,closed_prof=True),ring_,None),(gz(rev([(R*.88,5),(R*.84,9),(R*.76,9.5),(R*.72,5)],40)),'gummi',None),(gz(rev([(R*.73,5),(R*.32,-R*.26)],36)),m,None),(gz(rev([(R*.34,-R*.27),(R*.28,-R*.13),(R*.15,-R*.06),(0,-R*.04)],28)),ring_,None))
    for i in range(8):a=math.pi*(i/4+.125);p.add(rev([(4,7),(4,9),(0,10)],8).xf(t=(R*.93*math.cos(a),R*.93*math.sin(a),0)),'schwarz')
    return p.xf(achse(n,oben),V3(o))
def m_box():
    o=V3([250,-930,911]);p=P((lathe([(0,0),(36,0),(40,5),(40,150),(36,156),(0,156)],32,2.),'nitro',None))
    for i in range(14):p.add(rev([(40,-1.2),(41.6,0),(40,1.2)],30).xf(t=(0,0,18+i*9)),'schwarz')
    p.add(gz(rev([(33,156.4),(24,154),(0,156)],24)),'schwarz');p+=gurt([(0,-40,150),(0,-54,120),(0,-54,60),(0,-40,30)],12,'schwarz');return p.xf(rotm((0,0,1),0),o)
def m_tuer(s):
    q=P((ext(circle(92,40),0,14,5.,k=2,bot=False),'plastik',None))+P()
    q+=tief_((0,0,16),78,(0,0,1),oben=(0,1,0));return q.xf(achse((-1,0,.02)),(630,-90,408))
def kiste_(x0,x1,y0,y1,z0,z1,m='kasten'):p=P();o=ccw(rrect(x1-x0,y1-y0,12,30,((x0+x1)/2,(y0+y1)/2)));p.add(ext(o,z0,z1,5.,k=2),m);return p
def m_bass():
    p=kiste_(-300,300,-950,-836,523,800);p+=tief_((-150,-834,664),118,(0,1,0));p+=tief_((150,-834,664),118,(0,1,0))
    for x in(-420,420):p+=tief_((x*.86,-926,922),62,(0,.55,.83)).xf(t=(0,0,4));p.add(lathe([(0,0),(56,0),(60,6),(50,30),(0,30)],28,2.).xf(t=(x*.86,-928,908)),'kasten')
    p.add(ext(rrect(150,50,6),0,6,2.,k=1).xf(achse((0,1,0)),(0,-836,550)),'gefraest');return p
def m_wand():
    p=kiste_(-448,448,-950,-846,523,820);LX='ambiente'
    for x in(-333,-111,111,333):p+=tief_((x,-843,672),104,(0,1,0),'schwarz','chrom');p.add(lathe([(107,0),(112,0),(112,4),(107,4)],40,.6,closed_prof=True).xf(achse((0,1,0)),(x,-846,672)),LX)
    p+=kiste_(-430,430,-984,-884,912,1052)
    for x in(-330,-198,198,330):p+=tief_((x,-882,982),58,(0,1,0),'schwarz','chrom')
    for x in(-66,66):p+=tief_((x,-882,982),30,(0,1,0),'edelstahl','chrom')
    p.add(ext(rrect(120,22,4),0,3,1.,k=1).xf(achse((0,1,0)),(0,-884,930)),LX);return p
def i_matten():
    p=P()
    for s in(1,-1):
        o=ccw(V3(fillet([(480,60),(480,384),(466,402),(332,416),(318,436),(318,560),(40,560),(40,60)],[24,20,18,16,16,26,26,24],14,True))*[s,1]);p.add(ext(o,280.5,286,1.6,k=1,bot=False),'kasten');q=np.c_[inset(o,4),np.full(len(o),286.4)];p.add(tube(np.concatenate([q,q[:1]]),3.4,6),'rot');p.add(ext(rrect(110,46,8,c=(s*180,140)),285.6,288,.8,k=1,bot=False),'rot')
    return p
def i_licht():
    p=P()
    for a,b in(((-330,640,792),(-120,640,792)),((130,640,792),(330,640,792))):p.add(tube([a,b],5,8,caps='flat'),'ambiente');p.add(ext(rrect(16,10,2),0,abs(b[0]-a[0]),1.,k=1).xf(AX,V3(a)+[0,0,7]),'schwarz')
    return p
def i_stern():
    f=I._himmelflaeche();al=A.unary(A.D_VORN,A.D_HECK).difference(A.unary(A.D_FS.buffer(-10),A.D_HS.buffer(-6),A.D_DG.buffer(-22)));x0,y0,x1,y1=al.bounds;g=[];w=al.buffer(-40);k=0
    while k<220:
        a,b=rng.uniform(x0,x1),rng.uniform(y0,y1)
        if not w.contains(Point(a,b)):continue
        X=f(np.array([a]),np.array([b]))[0]
        if X[2]<1330:continue
        n=unit(A.C0-X);r=rng.choice([1.6,2.2,3.0],p=[.55,.33,.12]);g.append(ext(circle(r,6),-1.,1.6,.3,k=1).xf(achse(n,(0,1,.1)),X));k+=1
    return P((join(g),'sterne',None))
def i_kiste():
    x0,x1,y0,y1,z0,z1=-40,420,-952,-838,521,690;p=P();W=ccw(rrect(x1-x0,y1-y0,8,30,((x0+x1)/2,(y0+y1)/2)));p.add(ext(W,z0,z0+5,1.,k=1),'nitro')
    for h in(z0+4,z0+60,z0+112,z1-10):p.add(ext(W,h,h+10,1.5,[rrect(x1-x0-8,y1-y0-8,5,30,((x0+x1)/2,(y0+y1)/2))],k=1),'nitro')
    for i in range(20):
        x=x0+14+(x1-x0-28)*i/19
        for y in(y0+3,y1-3):p.add(ext(rrect(7,4,1,c=(x,y)),z0+4,z1-6,.5,k=1),'nitro')
    for i in range(1,5):
        for x in(x0+3,x1-3):p.add(ext(rrect(4,7,1,c=(x,y0+(y1-y0)*i/5)),z0+4,z1-6,.5,k=1),'nitro')
    p+=sup((90,-895,600),(56,40,66),3.,'orange')+sup((230,-895,585),(60,42,50),4.,'dekorw')+sup((340,-895,590),(44,40,58),2.6,'gruen');return p
def i_haken():
    c=V3([257,352,676]);p=sup(c,(98,48,112),2.8,'nitro',32,18);p+=sup(c+[0,-46,-34],(66,16,52),3.2,'nitro',24,12);p.add(tube([c+[-60,-62,8],c+[60,-62,8]],2.4,6,caps='flat'),'edelstahl')
    for s in(1,-1):p+=gurt([c+[s*34,18,92],c+[s*24,30,138],c+[s*8,46,184],c+[0,52,190]],18,'schwarz')
    p.add(tube([c+[-70,-6,92],c+[-30,-14,108],c+[30,-14,108],c+[70,-6,92]],2.6,6),'edelstahl');return p
SPIEGEL=V3([0,0,1330.])
def haenger():y=MESSI(0,1332)-34;return V3([0,y,1332.])
def d_wuerfel():
    o=haenger();p=rohr([o+[0,30,14],o],5,'schwarz',8,0)
    for s,h in((1,112),(-1,150)):
        c=o+[s*32,-6,-h];p.add(tube([o,o+[s*18,-4,-h*.5],c+[0,0,26]],1.4,5),'dekorw');R=rotm((0,0,1),s*24)@rotm((1,0,0),8);q=P((ext(rrect(52,52,11),-26,26,11.,k=3),'rot',None));A3=[((0,0,1),(1,0,0)),((1,0,0),(0,1,0)),((0,1,0),(0,0,1))]
        for k,(n,e) in enumerate(A3):
            for sg in(1,-1):
                z=[1,2,3][k] if sg>0 else 7-[1,2,3][k];pt={1:[(0,0)],2:[(-1,-1),(1,1)],3:[(-1,-1),(0,0),(1,1)],4:[(-1,-1),(1,1),(-1,1),(1,-1)],5:[(-1,-1),(1,1),(-1,1),(1,-1),(0,0)],6:[(-1,-1),(1,1),(-1,1),(1,-1),(-1,0),(1,0)]}[z];M=achse(V3(n)*sg,e)
                for a,b in pt:q.add(rev([(5,0),(4,1),(0,1.4)],10).xf(M,V3(n)*sg*25.6+M@V3([a*13.,b*13.,0])),'dekorw')
        p+=q.xf(R,c)
    return p
def d_duft():
    o=haenger();h=ccw(V3([(-6,-52),(6,-52),(6,-38),(36,-38),(16,-14),(28,-14),(10,8),(20,8),(0,38),(-20,8),(-10,8),(-28,-14),(-16,-14),(-36,-38),(-6,-38)]));p=rohr([o+[0,30,14],o],5,'schwarz',8,0);p.add(tube([o,o+[0,-2,-60]],1.2,5),'dekorw');p.add(ext(h,-1.4,1.4,.5,k=1).xf(achse((.25,-1,0)),o+[0,-3,-98]),'gruen');return p
def d_dackel():
    o=V3([300,585,954]);b='cognac';p=sup(o+[0,0,34],(20,62,19),2.3,b,20,12);p+=sup(o+[0,-62,66],(15,24,15),2.2,b,18,10)+sup(o+[0,-92,60],(8.5,24,8),2.2,b,14,8)+kugel(o+[0,-115,63],4.4,'schwarz',10)
    for s in(1,-1):
        p+=sup(o+[s*16,-54,56],(4,12,20),2.2,'holz',12,8);p+=kugel(o+[s*7.5,-80,74],2.6,'schwarz',8)
        for y in(-40,42):p+=sup(o+[s*12,y,12],(6,7,13),2.4,b,10,7)
    p.add(tube([o+[0,-46,42],o+[0,-58,58]],[13,11],10),b);p.add(tube([o+[0,58,44],o+[0,82,62],o+[0,92,78]],[5,3.6,2],8),b);p.add(rev([(13.4,-3),(14.2,0),(13.4,3)],16).xf(aim((0,-.5,.8)),o+[0,-50,47]),'rot');return p
def d_ente():
    o=V3([90,560,954]);p=sup(o+[0,0,24],(30,38,24),2.2,'gelb',22,14)+kugel(o+[0,-22,62],22,'gelb',18)+sup(o+[0,-46,58],(11,10,4),2.2,'orange',12,8)+sup(o+[0,36,38],(12,14,9),2.,'gelb',12,8)
    for s in(1,-1):p+=sup(o+[s*28,6,28],(5,22,13),2.1,'gelb',12,8);p+=sup(o+[s*9.5,-43,68],(8,2.2,6),3.4,'schwarz',12,8);p.add(tube([o+[s*17,-42,69],o+[s*22,-24,68]],1.3,6),'schwarz')
    p.add(tube([o+[-4,-44,69],o+[4,-44,69]],1.4,6,caps='flat'),'schwarz');return p
def d_kette():
    q=[];x=430.
    for y in np.linspace(560,-600,23):q.append((x,y))
    for a in np.linspace(330,-330,11):q.append((a,-655))
    for y in np.linspace(-600,560,23):q.append((-x,y))
    for a in np.linspace(-330,330,11):q.append((a,612))
    pts=V3([(a,b,MESS('dach',(a,b,2500),(0,0,-1))+5) for a,b in q]);p=P();p.add(tube(np.concatenate([pts,pts[:1]]),1.8,5),'schwarz')
    for i,c in enumerate(pts):p.add(rev([(3.2,0),(3.2,5),(5.4,9),(5.2,14),(3,17.6),(0,18.6)],8).xf(t=c),'kette_licht')
    return p
# ================================================================ Messen am fertigen Auto
_M=None
def _mess():
    global _M
    if _M is None:
        sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));from auto_rocks_messen import Auto;_M=Auto(ZIEL)
    return _M
def MESS(w,o,d):h=_mess().hit(o,d)[0];return o[2]-h[0]                       # Höhe der obersten Fläche unter o
def MESSY(x,z):h=_mess().hit((x,3000,z),(0,-1,0))[0];return 3000-h[0] if h else -1e4
def MESSI(x,z):h=_mess().hit((x,200,z),(0,1,0))[0];return 200+h[0]            # Frontscheibe von innen
def MESSH(x,z):h=_mess().hit((x,-300,z),(0,-1,0))[0];return 300+h[0]          # Heckscheibe von innen, positiv nach hinten
# ================================================================ Knotenliste
def tref(p):return P(*[(g,'kabel' if m=='plastik' else m,b) for g,m,b in p.it])
def liste():
    R=lambda n,f:(n,'rahmen',f);L=[]
    rad=lambda v,f,wo='rad':L.append((v+'__'+wo,'rad',lambda f=f:onx(f(),(0,0,0),1)))      # ein Rad (rechts, um die Radmitte); das Spiel nimmt es für alle Ecken: rad = alle, v = vorn, h = hinten
    for v,f in dict(sport=r_sport,semi=r_semi,winter=r_winter,gelaende=r_gelaende,weiss=r_weiss).items():rad('reifen__'+v,f)
    for v,f in dict(kappe=f_kappe,alu5=lambda:f_alu5('alu','alu'),alu5s=lambda:f_alu5('schwarz','edelstahl'),gitter=f_gitter,scheibe=f_scheibe,stern=f_stern,stahl=f_stahl,tief=f_tief).items():rad('felgen__'+v,f)
    rad('bremsen__gross',scheibe_gross,'v');rad('bremsen__rund',lambda:scheibe_gross(-1),'h');rad('sattel__gross',sattel_rot,'v');rad('sattel__rund',lambda:sattel_rot(1.02),'h')
    L+=[('handbremse__hydro','handbremse',hebel),R('spoiler__dach',sp_dach),R('spoiler__buerzel',sp_buerzel),R('spoiler__fluegel',sp_fluegel),R('verkleidung__lippe',k_lippe),R('verkleidung__satz',k_satz),R('verkleidung__diff',k_diff),R('kotfluegel__breit',k_breit),R('kotfluegel__lappen',k_lappen),R('unterboden__alu',u_alu),R('unterboden__glatt',u_glatt)]
    for v,f in dict(seite=d_seite,karo=d_karo,nummer=d_nummer,blitz=d_blitz,punkte=lambda:d_punkte('tuer')).items():
        for s,q in((1,'r'),(-1,'l')):L.append(('dekor__'+v+'__'+q,'tuer_'+q,lambda f=f,s=s,v=v:f() if s>0 else f().mir() if v in('blitz','karo') else A.D180(f())))
    L+=[R('dekor__haube',d_haube),R('dekor__punkte',lambda:(lambda p:p+H_(p))(d_punkte('bug'))),R('scheiben__keil',s_keil)]
    L+=[R('gepaeck__traeger',g_traeger),R('gepaeck__korb',g_korb),R('gepaeck__box',g_box),R('gepaeck__brett',g_brett),R('gepaeck__ersatz',g_ersatz),R('extra__front',b_front),R('licht__rally',l_rally),R('ruecklicht__dritte',l_dritte),R('unterlicht__an',unterlicht),R('spiegel__pano',sp_pano),R('kennzeichen__rahmen',lambda:rahmen().xf(**ra((0,-1198,363),(0,-1,0))))]
    for s,q in((1,'r'),(-1,'l')):
        m=(lambda p:p) if s>0 else (lambda p:p.mir())
        L+=[('spiegel__carbon__'+q,'tuer_'+q,lambda m=m:m(sp_kappe('schwarz'))),('spiegel__rot__'+q,'tuer_'+q,lambda m=m:m(sp_kappe('rot'))),('musik__tuer__'+q,'tuer_'+q,lambda m=m,s=s:m(m_tuer(s))),('blinker__led__'+q,'tuer_'+q,lambda m=m,s=s,q=q:P(*[(g,'blinker_'+q if k=='blinker_X' else k,b) for g,k,b in m(l_led(s)).it]))]
    L+=[R('sitzbank__bezug',s_bezug),R('sitzbank__leder',lambda:s_leder('leder','dekorw')),R('sitzbank__cognac',lambda:s_leder('cognac','keramik')),R('sitzbank__schale',s_schale),R('sitzbank__fell',s_fell)]
    L+=[('lenkrad__'+v,'lenkrad',f) for v,f in dict(holz=lambda:lenk('holz',14,'gefraest'),sport=lambda:lenk('leder',18,'schwarz',True,'rot'),rallye=lambda:lenk('leder',62,'gefraest',False,'orange'),plusch=l_plusch).items()]
    L+=[R('tacho__tablet',t_tablet),R('tacho__uhren',t_uhren),R('tacho__handy',t_handy),R('musik__box',m_box),R('musik__bass',m_bass),R('musik__wand',m_wand),R('innen__matten',i_matten),R('innen__blau',i_licht),R('innen__stern',i_stern),R('innen__kiste',i_kiste),R('innen__haken',i_haken)]
    L+=[R('deko__wuerfel',d_wuerfel),R('deko__duft',d_duft),R('deko__dackel',d_dackel),R('deko__wimpern',l_wimpern),R('deko__ente',d_ente),R('deko__kette',d_kette)];return L
if __name__=='__main__':
    opt={x.split('=')[0].lstrip('-'):x.split('=',1)[1] if '=' in x else '1' for x in sys.argv[1:]};nur=opt['nur'].split(',') if 'nur' in opt else None;t0=time.time();N=[];el={};fe=[]
    for n,e,f in liste():
        if nur and not any(n.startswith(k) for k in nur):continue
        if e not in el:el[e]=Node('an_'+e);N.append(el[e])
        k=Node(n,'an_'+e);t1=time.time()
        try:k.add(tref(A.fein(f)()) if not n.startswith(('sitzbank','lenkrad','innen','musik','tacho')) else f())
        except Exception as x:
            import traceback;fe.append(n);traceback.print_exc(limit=3);continue
        k.build();bake_ao([k],[k],rays=28);N.append(k);V=np.concatenate([d['V'] for d in k.surf]);print('%-24s %6d Dreiecke  %5.1fs  %s bis %s'%(n,k.tris,time.time()-t1,V.min(0).round(),V.max(0).round()),flush=True)
    import auto_rocks_sicht as Z;Z.duenn([n for n in N if n.surf]);out=opt.get('aus',ZIEL.replace('rocks.glb','rocks_teile.glb'));b=write_glb(out+'.neu',N,{k:v+(None,) if len(v)==3 else v for k,v in MATS.items()});os.replace(out+'.neu',out);print('fertig %.0fs'%(time.time()-t0),out,b//1024,'KB, Dreiecke',sum(n.tris for n in N),'Fehler',fe)
