#!/usr/bin/env python3
"""Teile-Bausatz, vorn und Mitte: Verkleidungen, Griffe, Fussrasten, Sturzbuegel, Instrumente."""
from moped_teile_lib import *
# ================================================================ Verkleidungen
def _kant(o,n=0):return fillet(o,[q[2] if len(q)>2 else 0 for q in o],7,True) if 0 else fillet([q[:2] for q in o],[q[2] for q in o],9,True)
def _sym(o):   # rechte Haelfte (x>=0, von unten Mitte nach oben Mitte) -> ganzer Umriss
    o=V3(o,float);l=o[::-1]*[-1,1];return np.concatenate([o[(o[:,0]>1e-6)|(np.arange(len(o))==0)|(np.arange(len(o))==len(o)-1)],l[(l[:,0]<-1e-6)]])
def windschild():
    """Hohe Tourenscheibe wie zu DDR-Zeiten: klare Scheibe, unten lackierter Knieteil mit Ausschnitt fuer die Lampe, Chromleiste, zwei Halter an der Gabel"""
    R=430.;k=.30
    def f(x,z):a=x/R;return np.stack([R*np.sin(a),24-z*k-np.maximum(z-250,0)**2*.00035-R*(1-np.cos(a))*1.05,z*1.0],1)
    half=[(0,470,0),(120,462,80),(214,420,110),(262,300,120),(272,120,60),(262,56,30),(196,-20,60),(150,-150,40),(128,-176,20),(84,-176,20),(84,-120,30)]
    h=fillet([q[:2] for q in half],[q[2] for q in half],10);a=np.linspace(math.asin(84/98) if 0 else 0,1,2)
    o=np.concatenate([h[::-1],h[1:]*[-1,1]]);t=np.linspace(-np.pi/2,np.pi/2,22)
    bogen=np.stack([-84*np.sin(t),-20+0*t+92*np.cos(t)],1)[::-1]   # Bogen ueber der Lampe
    fl=flaeche(np.concatenate([h[:-1],[(84,4)],np.stack([84*np.cos(np.linspace(0,np.pi,24)[1:-1]),4+84*np.sin(np.linspace(0,np.pi,24)[1:-1])],1),[(-84,4)],(h[:-1]*[-1,1])[::-1][:-1]]))
    from shapely.geometry import box
    zl=114.;o_=fl.intersection(box(-400,zl,400,800));u_=fl.intersection(box(-400,-400,400,zl));p=haut(o_,f,20,24,0,'plexi',weg=(0,-900,0),rand=True,rk=2.2,kante='plastik');p+=haut(u_,f,20,24,2.6,'lack','plastik',weg=(0,-900,0),kante='gummi',rk=2.6)
    # Chromleiste mit Schrauben
    xs=np.linspace(-264,264,41);L=f(xs,np.full(41,zl));nn=np.stack([np.sin(xs/R),np.cos(xs/R),np.full(41,.3)],1);p.add(sweep(L+nn*1.5,V3([(-2.0,-11),(1.5,-11),(3.2,-8),(3.2,8),(1.5,11),(-2.0,11)]),up=(0,0,1)),'chrom')
    for x in(-225,-135,-45,45,135,225):
        q=f(V3([x]),V3([zl]))[0];d=unit((math.sin(x/R),math.cos(x/R),.3));p+=schraube(q+d*4,d,'slot',n=5,washer=False)
    for x in(-190,0,190):   # Aufkleber-freie Nieten am Knieteil
        pass
    # Halter: Schellen an den Standrohren (Gabel) + Strebe nach oben
    for s in(-1,1):
        q=f(V3([s*112.]),V3([-60.]))[0];g=V3([s*100,-66,-58]);p.add(tube([q+[0,-4,0],q+[-s*2,-30,0],g+[s*22,0,0]],5.5,12,fil=20),'chrom');p+=schraube(q+[0,3,0],unit((s*.26,1,.3)),n=6);p.add(lathe([(17,-13),(23,-13),(23,13),(17,13)],26,1.2,closed_prof=True).xf(aim((0,-.454,.891)),g),'schwarz')
        q=f(V3([s*168.]),V3([150.]))[0];g=V3([s*168,-196,150]);p.add(tube([q+[0,-3,0],q+[0,-50,-2],g+[0,24,4],g+[0,6,0]],5,12,fil=30),'chrom');p+=schraube(q+[0,3,0],unit((s*.4,1,.3)),n=6,mat='chrom');p.add(lathe([(11,-11),(17,-11),(17,11),(11,11)],24,1,closed_prof=True).xf(AX,g),'chrom')
    return p
def cockpit():
    """Halbschale (Cafe Racer): lackierte Schale um die Lampe, getoente Scheibe, zwei Haltestangen zur Gabelbruecke"""
    W=196.;e=2.7
    def f(x,z):
        ax=np.abs(x);w=W*(1-.16*np.clip((-z)/150,0,1)**1.6-.20*np.clip((z-60)/230,0,1)**1.5);q=np.minimum(ax/w,1.15);return np.stack([x,34-np.abs(z+5)**1.7*.0062-150*q**e-np.where(z>0,z*.22,0),z],1)
    h=[(0,262,0),(70,255,60),(116,205,60),(150,120,60),(178,96,14),(186,20,60),(172,-70,60),(122,-138,30),(64,-122,50),(0,-114,0)];o=fillet([q[:2] for q in h],[q[2] for q in h],8);ring=np.concatenate([o,(o[1:-1]*[-1,1])[::-1]]);fl=flaeche(ring,[circle(82.,44)])
    from shapely.geometry import Polygon,box
    zz=np.linspace(-220,220,45);tr=Polygon(np.concatenate([np.stack([zz,104+26*np.cos(zz/188*np.pi/2)],1),[(220,400),(-220,400)]]));lo=fl.difference(tr.buffer(0));hi=fl.intersection(tr.buffer(9))
    p=haut(lo,f,14,14,3,'lack','plastik',weg=(0,-400,0));g=lambda x,z:f(x,z)-[0,4.5,0];p+=haut(hi,g,16,16,0,'plexi',weg=(0,-400,0),kante='plastik',rk=1.7)
    p.add(sweep(np.stack([84*np.cos(np.linspace(0,2*np.pi,48,endpoint=False)),f(84*np.cos(np.linspace(0,2*np.pi,48,endpoint=False)),84*np.sin(np.linspace(0,2*np.pi,48,endpoint=False)))[:,1],84*np.sin(np.linspace(0,2*np.pi,48,endpoint=False))],1),circle(3.2,8),closed=True),'gummi')
    for x in(-128,-72,72,128):
        z=104+26*math.cos(x/188*np.pi/2)-9 if 0 else 104+26*math.cos(x/188*np.pi/2)+2;q=f(V3([x]),V3([z]))[0];b=(f(V3([x+1.]),V3([z]))[0]-q);c=(f(V3([x]),V3([z+1.]))[0]-q);d=unit(np.cross(c,b));d=d if d[1]>0 else -d;p+=schraube(q+d*.2,d,'inbus',n=5,mat='alu')
    # Lufteinlaesse unten + Haltestangen
    for s in(-1,1):
        p.add(tube([f(V3([s*150.]),V3([10.]))[0]+[-s*4,-4,0],V3([s*124,-120,-6]),V3([s*104,-122,20])],5,12,fil=22),'schwarz');p.add(lathe([(17,-11),(22,-11),(22,11),(17,11)],26,1.2,closed_prof=True).xf(aim((0,-.454,.891)),(s*92,-128,20)),'alu')
        q=f(V3([s*150.]),V3([10.]))[0];p+=schraube(q+[s*1.5,1,0],unit((s*.86,.5,0)),'inbus',n=6,mat='alu')
        p.add(tube([f(V3([s*118.]),V3([-90.]))[0]+[0,-4,0],V3([s*106,-90,-86]),V3([s*98,-88,-86])],4.5,10,fil=12),'schwarz')
        q=f(V3([s*118.]),V3([-90.]))[0];p+=schraube(q+[0,1.5,0],unit((s*.6,.7,-.2)),'inbus',n=6,mat='alu')
    return p
# ---- Rennverkleidung: rahmenfest, Ursprung = Lenkkopf (0,287,796)
_Z=[-660,-640,-600,-500,-380,-250,-150,-60,20,90,150]
_YN=[ 60,  90, 130, 158, 168, 196, 268, 338, 352, 322, 276]     # Nase / Vorderkante (y)
_WB=[ 96, 140, 186, 222, 236, 240, 238, 230, 216, 196, 172]     # halbe Breite
_YR=[-330,-330,-330,-330,-330,-320,-280,-220,-170,-130,-100]    # Bezug hinten (y)
_fy,_fw,_fr=[PchipInterpolator(_Z,q) for q in(_YN,_WB,_YR)]
_NX=2.45
def _voll_f(t,z):
    """t = 0 (Fahrzeugmitte/Nase) .. 90 (Seite) in Grad"""
    a=np.radians(np.clip(t,-20,110));c=np.cos(a);s=np.sin(a);zc=np.clip(z,-664,156);w,yn,yr=_fw(zc),_fy(zc),_fr(zc);n=_NX;x=np.sign(s)*np.abs(s)**(2/n)*w;y=yr+(yn-yr)*np.sign(c)*np.abs(c)**(2/n)
    bauch=7*np.exp(-((z+262)/26.)**2)*np.clip(np.abs(s),0,1)**2;return np.stack([x-np.sign(s)*bauch,y,np.asarray(z,float)],1)
def _voll_t(y,z):
    zc=np.clip(z,-664,156);yn,yr=_fy(zc),_fr(zc);c=np.clip((np.asarray(y,float)-yr)/(yn-yr),0,1)**(_NX/2);return np.degrees(np.arccos(np.clip(c,0,1)))
def _voll_t(y,z):
    zc=np.clip(np.asarray(z,float),-664,156);yn,yr=_fy(zc),_fr(zc);c=np.clip((np.asarray(y,float)-yr)/(yn-yr),-1,1);return np.degrees(np.arccos(np.sign(c)*np.abs(c)**(_NX/2)))
def _seite(o,r,st=9):
    q=fillet(o,r,st,True);return np.stack([_voll_t(q[:,0],q[:,1]),q[:,1]],1)
def voll():
    """Rennverkleidung (80er Rundstrecke): grosse Nase, seitlich bis unter den Motor, Kiemen, Plexischeibe, Zweifach-Scheinwerfer, Rohrrahmen"""
    from shapely.geometry import Polygon,box
    from shapely.ops import unary_union
    # Umriss der Haelfte in Zeichenkoordinaten (t,z): Nase t=0 ab z=-92 bis Scheibenkante
    vr=fillet([(238,-58),(228,-100),(192,-150),(170,-204),(92,-268),(34,-370),(-4,-480),(-24,-600),(-28,-641)],[0,34,60,60,110,160,120,60,0],16);v=np.stack([_voll_t(vr[:,0],vr[:,1]),vr[:,1]],1)
    a=np.linspace(0,1,14)[:-1];v=np.concatenate([np.stack([a*(v[0,0]-9),-60-2*a**3],1),fillet([(v[0,0]-9,-62),(v[0,0],-63),tuple(v[2])],[0,5,0],8),v[3:]])      # Bogen ueber dem Schutzblech: Platz fuer Volleinschlag bei voll eingefederter Gabel
    hinten=_seite([(-226,-641),(-256,-560),(-246,-400),(-214,-236),(-112,-104),(-6,-22),(84,56),(128,99),(200,99),(200,-641)],[14,60,120,60,120,120,60,14,2,2])
    hp=Polygon(np.stack([np.clip(hinten[:,0],0,100),hinten[:,1]],1)).buffer(0);fr=Polygon(np.concatenate([v,[(100,-641),(100,140),(0,140)]])).buffer(0)
    def rueck(z):return None
    S=unary_union([hp,box(0,-641,_voll_t(V3([196.]),V3([-300.]))[0] if 0 else 40,99)]).buffer(.01).buffer(-.01);fl=fr.intersection(S)
    zo=lambda t:96-14*np.sin(np.radians(np.clip(t*1.6,0,180)));tt=np.linspace(0,100,60);oben=Polygon(np.concatenate([np.stack([tt,zo(tt)],1),[(100,-900),(0,-900)]]));fl=fl.intersection(oben)
    # Ausschnitte: Lampe, Kiemen, Fenster
    a=np.linspace(0,np.pi,30);R=62;lampe=Polygon(np.concatenate([np.stack([np.sin(a)*0,0*a],1)[:0],[(0,-6+44)],np.stack([_voll_t_x(np.minimum(116,q[0]),q[1]) for q in fillet([(0,38),(118,30),(108,-36),(0,-50)],[0,22,26,0],8)]) if 0 else np.zeros((0,2)),[(0,-6-44)]])) if 0 else None
    lq=fillet([(0,34),(112,28),(120,0),(102,-38),(0,-50)],[0,24,24,24,0],7);lt=np.stack([[_tx(x,z),z] for x,z in lq]);lampe=Polygon(np.concatenate([lt,[(0,-50),(0,34)]])).buffer(0);fl=fl.difference(lampe)
    K=[]
    for i in range(4):
        y0=44-i*50;K.append(Polygon(_seite([(y0,-290),(y0-28,-286),(y0-74,-420),(y0-46,-428)],[8,8,8,8],14)).buffer(0))
    K.append(Polygon(_seite([(-34,-470),(-166,-470),(-200,-540),(-56,-540)],[16,20,16,20],14)).buffer(0));fl=fl.difference(unary_union(K))
    H=P();H+=haut(fl,_voll_f,6,20,3,'lack','plastik',weg=(0,-400,-200),naht=0.)
    # Kiemen: eingezogene Lamellen, Gitter im unteren Ausschnitt
    for i,k in enumerate(K):
        c=V3(k.exterior.coords)
        g=lambda u,v:_voll_f(u,v)-np.stack([np.full(len(u),15.),0*u,0*u],1);b=k.buffer(1.2);H+=haut(b,g,6,20,0,'schwarz' if i<4 else 'netz',weg=(0,-400,-200),rand=False)
        w=c[:-1];A=_voll_f(w[:,0],w[:,1]);B=A-[15,0,0];Q=np.stack([A,B],1);gg=grid(np.concatenate([Q,Q[:1]]),False,False);qv=gg.V[gg.T];nn=np.cross(qv[:,1]-qv[:,0],qv[:,2]-qv[:,0]);cc=A.mean(0);H.add(gg,'plastik');H.add(gg.flip(),'plastik')
    # Trennfuge und Schnellverschluesse
    fz=-232;q=np.stack([np.linspace(_voll_t(V3([108.]),V3([fz]))[0],_voll_t(V3([-208.]),V3([fz]))[0],26),np.full(26,fz)],1);w=_voll_f(q[:,0],q[:,1]);H.add(tube(w+unit((1,.2,0))*.2,1.5,6,caps=None),'schwarz')
    def dzus(y,z):
        t=_voll_t(V3([y]),V3([z]));c=_voll_f(t,V3([z]))[0];a_=_voll_f(t+.5,V3([z]))[0]-c;b_=_voll_f(t,V3([z+2.]))[0]-c;d=unit(np.cross(b_,a_));d=d if d[0]>0 else -d;H.add(rev([(9.5,-.5),(9.0,1.6),(0,2.0)],12).xf(aim(d),c),'alu');H.add(ext(V3([(-5.5,-1.1),(5.5,-1.1),(5.5,1.1),(-5.5,1.1)]),2.0,2.4,0,bot=False).xf(aim(d),c),'schwarz')
    for y,z in((90,-216),(-40,-216),(-170,-216),(80,-250),(-50,-250),(-180,-250),(-40,-600),(-200,-600),(120,40),(-60,-84)):dzus(y,z)
    # Scheinwerferkasten: zwei Linsen hinter klarer Abdeckung
    c=lt;g=lambda u,v:_voll_f(u,v)*[1,1,1]-np.stack([0*u,np.full(len(u),1.5),0*u],1);H+=haut(lampe.buffer(.2).intersection(box(0,-200,90,200)),g,6,16,0,'glas',weg=(0,-400,-200),rand=False)
    w=_voll_f(lt[:,0],lt[:,1]);H.add(tube(w,2.6,7,caps=None),'gummi');H.add(cap(ccw(V3(lq.tolist()+[(0,-50),(0,34)])*[1.0,1.0]),0).xf(VORN,(0,268,0)),'plastik')
    Q=np.stack([w-[0,1,0],np.stack([lq[:,0],np.full(len(lq),268.),lq[:,1]],1)],1);gg=grid(Q);H.add(gg,'plastik');H.add(gg.flip(),'plastik')
    l=P((rev([(35,-30),(35,4),(33.6,6.4),(31,7),(28,2)],32),'chrom',None));l.add(rev([(29,4),(26,11),(18,17),(9,20),(0,21)],28),'licht_vorn',1.0);l.add(rev([(34,-28),(20,-26),(0,-26)],24),'licht_vorn',.4);l.add(rev([(0,-31),(36,-31),(36,-28)],24),'plastik');H+=l.xf(VORN,(60,272,-6))
    bq=_seite([(190,-62),(120,-62),(86,-88),(158,-88)],[9,9,9,9],12);H+=haut(Polygon(bq).buffer(0),lambda u,v:_voll_f(u,v)+np.stack([np.full(len(u),1.6),np.full(len(u),1.6),0*u],1),6,14,0,'blinker',weg=(0,-400,-200),kante='schwarz',rk=1.8)
    p=H+H.mir()
    # Rohrrahmen innen
    for s in(-1,1):
        p.add(tube([(s*13,44,-39),(s*15,158,-32),(s*76,212,0),(s*146,216,26),(s*180,146,0)],7,12,fil=34),'schwarz');p.add(tube([(s*16,-20,-74),(s*66,-26,-90),(s*150,-40,-130),(s*204,-20,-216)],6,12,fil=40),'schwarz');p.add(tube([(s*30,-120,-300),(s*140,-60,-330),(s*211,-90,-300)],6,12,fil=40),'schwarz')
    p.add(tube([(-150,228,30),(0,262,36),(150,228,30)],6,12,fil=60),'schwarz');p.add(ext(rrect(46,17,5),-10,5,1.2).xf(aim((0,.891,.454)),(0,46,-39)),'alu')
    # Bugboden zwischen den Seiten
    b=[(-1,)]
    x=np.linspace(-1,1,15);Yb=np.linspace(-30,-262,12);Q=np.stack([np.stack([np.clip(q_,-1,1)*(_voll_f(_voll_t(V3([y]),V3([-638.])),V3([-638.]))[0][0]-2)*np.ones(1) if 0 else V3([(_voll_f(_voll_t(V3([y]),V3([-638.])),V3([-638.]))[0][0]-1)*s,y,-638-26*(1-s*s)]) for s in x]) for y in Yb]);p+=schale(Q,3,'lack','plastik',weg=(0,-100,0))
    # Scheibe
    def sch(x,z):
        u=(z-82)/232.;w=184-52*np.clip(u,0,1.2)**1.7;q=np.abs(x)/np.maximum(w,30);yo=326-172*u-34*np.sin(np.pi*np.clip(u,0,1))*-1;return np.stack([x,yo-(150-44*u)*np.clip(q,0,1.1)**2.6,z],1)
    zu=lambda x:86-30*(np.abs(x)/184.)**2.2;xs=np.linspace(-182,182,41);ob=fillet([(-182,56),(-176,96),(-150,214),(-96,292),(0,308),(96,292),(150,214),(176,96),(182,56)],[0,30,90,90,0,90,90,30,0],10);fl=Polygon(np.concatenate([np.stack([xs,zu(xs)],1)[::-1],ob[1:-1]])).buffer(0);p+=haut(fl,sch,16,16,0,'plexi',weg=(0,-500,0),kante='plastik',rk=1.9)
    for x in(-160,-100,-38,38,100,160):
        z=zu(V3([abs(x)]))[0]+11;c=sch(V3([x*1.]),V3([z]))[0];a_=sch(V3([x+1.]),V3([z]))[0]-c;b_=sch(V3([x*1.]),V3([z+1.]))[0]-c;d=unit(np.cross(b_,a_));d=d if d[1]>0 else -d;p+=schraube(c+d*.2,d,'inbus',n=5,mat='alu')
    return p
def _tx(x,z):   # Breite x -> t
    w=float(_fw(z));return math.degrees(math.asin(min(1,(min(x,w*.999)/w)**(_NX/2))))
def bugspoiler():
    """Bugspoiler: Ursprung = Motorunterseite vorn (0,40,190). Keil zwischen Vorderrad und Motor, Kiemen, vier Halteschrauben"""
    from shapely.geometry import Polygon,box
    from shapely.ops import unary_union
    Z=[-62,-52,-30,20,90,170,215];yn=PchipInterpolator(Z,[118,150,172,183,186,170,146]);wb=PchipInterpolator(Z,[100,152,190,204,190,152,126]);yr=PchipInterpolator(Z,[-190,-190,-190,-190,-190,-160,-120]);n=1.72
    def f(t,z):
        a=np.radians(t);c,s=np.cos(a),np.sin(a);zc=np.clip(z,-64,217);sp=lambda v:np.sign(v)*np.abs(v)**(2/n);return np.stack([sp(s)*wb(zc),yr(zc)+(yn(zc)-yr(zc))*sp(c),np.asarray(z,float)],1)
    def T(y,z):zc=np.clip(np.asarray(z,float),-64,217);c=(np.asarray(y,float)-yr(zc))/(yn(zc)-yr(zc));return np.degrees(np.arccos(np.clip(c,-1,1)**(n/2)))
    q=fillet([(-24,-54),(-46,-8),(-28,26),(70,78),(100,150),(160,150),(150,-54)],[10,20,30,60,24,2,2],9,True);hp=Polygon(np.stack([T(q[:,0],q[:,1]),q[:,1]],1)).buffer(0);fl=unary_union([hp,box(0,-54,T(V3([140.]),V3([0.]))[0]+4,150)]).buffer(.01).buffer(-.01)
    tt=np.linspace(0,60,30);fl=fl.intersection(Polygon(np.concatenate([np.stack([tt,150-18*np.cos(np.radians(tt*3))*(tt<30)],1),[(120,150),(120,-60),(0,-60)]])).buffer(0))
    K=[]
    for i in range(3):
        y0=122-i*40;k=fillet([(y0,58-i*13),(y0-24,58-i*13),(y0-48,-8),(y0-24,-10)],[7,7,7,7],14,True);K.append(Polygon(np.stack([T(k[:,0],k[:,1]),k[:,1]],1)).buffer(0))
    e=fillet([(0,84),(19,82),(17,-2),(0,-6)],[0,6,6,0],10);maul=Polygon(np.concatenate([e])).buffer(0);fl=fl.difference(unary_union(K+[maul]));H=haut(fl,f,6,16,3,'lack','plastik',weg=(0,-60,60),naht=0.)
    for k in K:
        g=lambda u,v:f(u,v)-np.stack([np.full(len(u),10.),np.full(len(u),4.),0*u],1);H+=haut(k.buffer(1),g,6,20,0,'schwarz',weg=(0,-60,60),rand=False)
    g=lambda u,v:f(u,v)-np.stack([0*u,np.full(len(u),14.),0*u],1);H+=haut(maul.buffer(1.2).intersection(box(0,-99,99,999)),g,6,16,0,'netz',weg=(0,-60,60),rand=False)
    for y,z in((106,126),(-6,-24)):
        t=T(V3([y]),V3([z]));c=f(t,V3([z]))[0];a_=f(t+.5,V3([z]))[0]-c;b_=f(t,V3([z+2.]))[0]-c;d=unit(np.cross(b_,a_));d=d if d[0]>0 else -d;H+=schraube(c+d*.2,d,'inbus',n=6,mat='alu')
    p=H+H.mir();x=np.linspace(-1,1,13);Q=np.stack([np.stack([V3([(f(T(V3([y]),V3([-52.])),V3([-52.]))[0][0]-1)*s,y,-52-14*(1-s*s)]) for s in x]) for y in np.linspace(112,-22,8)]);p+=schale(Q,3,'lack','plastik',weg=(0,0,100))
    rand=lambda y,z:f(T(V3([y*1.]),V3([z*1.])),V3([z*1.]))[0][0]
    for s in(-1,1):p.add(tube([(s*52,60,120),(s*(rand(84,126)-4),84,126)],5,10),'schwarz');p.add(tube([(s*40,4,-34),(s*(rand(2,-36)-4),2,-36)],5,10),'schwarz')
    return p

# ================================================================ Griffe (Ursprung = Griffmitte, z = nach aussen)
def griff_sport():
    """Zweifarbiger Renngriff mit Waffelprofil und Alu-Lenkergewicht (deckt den Seriengriff ab)"""
    L=124;n=24;m=26;a=np.arange(n)*2*np.pi/n;rows=[(0,-L/2),(20,-L/2),(26,-L/2),(27,-L/2+2),(27,-L/2+4.5),(25,-L/2+6),(20.4,-L/2+7)];Q=[np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1) for r,z in rows]
    for i in range(m+1):
        t=i/m;z=-L/2+8+t*(L-16);r=19.6+.7*math.sin(t*np.pi);w=(np.sin(a*5+t*9*np.pi)*np.sin(a*5-t*9*np.pi));h=1.1*np.clip(w*2.2,-.4,1)*sstep(0,.05,t)*(1-sstep(.93,1,t))*(.35+.65*(np.cos(a)>-.75));Q.append(np.stack([(r+h)*np.cos(a),(r+h)*np.sin(a),np.full(n,z)],1))
    for r,z in((20.5,L/2-6),(21.2,L/2-4),(21.2,L/2),(19,L/2+.6),(0,L/2+.6)):Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    p=P((grid(np.stack(Q),False,True).flip(),'gummi',None))
    for z in(-L/2+12,L/2-10):p.add(ring((0,0,z),(0,0,1),20.2,1.1,24,5),'rot')
    p.add(lathe([(0,L/2-1),(14,L/2-1),(20.5,L/2+4),(21.5,L/2+10),(21.5,L/2+26),(19,L/2+30),(11,L/2+31),(9,L/2+29),(0,L/2+29)],26,.9,45),'alu');p.add(ring((0,0,L/2+17),(0,0,1),21.3,1.0,26,5),'schwarz');return p
def griff_chrom():
    """Chromgriff mit fuenf Gummiringen und gewoelbter Kappe"""
    L=124;pr=[(0,-L/2),(18,-L/2),(26.5,-L/2+1),(27.5,-L/2+3.5),(26.5,-L/2+6),(20,-L/2+8)]
    for i in range(6):z=-L/2+10+i*18.6;pr+=[(20.8,z),(20.8,z+12.6),(17.8,z+13.4),(17.8,z+17.8)]
    pr=pr[:-2]+[(21.5,L/2-3),(23,L/2),(22.5,L/2+6),(18,L/2+11),(9,L/2+14),(0,L/2+15)];p=P((rev(pr,24),'chrom',None))
    for i in range(5):z=-L/2+10+i*18.6+15.6;p.add(ring((0,0,z),(0,0,1),18.6,2.5,22,6),'gummi')
    return p
# ================================================================ Fussrasten (links: Ursprung = inneres Ende, Achse nach -x)
def raste_alu():
    """Breite gefraeste Cross-Raste mit Zaehnen und Schraubpins"""
    p=P();o=ccw(rrect(66,92,9,14));H=[rrect(15,30,5,20,(x,y)) for x in(-20,0,20) for y in(-22,20)];b=ext(o,-7,5,1.6,[ccw(h) for h in H],k=1).xf(V3([[0,-1,0],[1,0,0],[0,0,1.]]),(-60,9,4));p.add(b,'alu')
    for i in range(7):
        x=-20-i*13.4
        for y in(-30,30):p.add(rev([(3.4,0),(2.4,4.4),(0,5.0)],6).xf(t=(x,y+9,9)),'stahl')
    for x in(-15.5,-60,-104.5):
        for y in((-15,0,15) if x!=-60 else (-31,31)):p.add(rev([(3.2,0),(2.2,4.0),(0,4.6)],6).xf(t=(x,y+9,9)),'stahl') if x!=-60 else None
    p.add(ext(rrect(26,24,6),-14,0,1.6,k=1).xf(aim((1,0,0)),(-12,0,2)),'alu');p.add(rev([(6,-17),(6,17)],16).xf(aim((0,1,0)),(-5,0,1)),'stahl');p+=bolt(6,10,4,typ='inbus').xf(aim((0,1,0)),(-5,17,1));p.add(spring((-5,-16,1),(-5,-23,1),8.5,1.2,3,n=5,per=12),'stahl');return p
def raste_renn():
    """Rennraste: geraendelter Alu-Dorn mit Endkugel und Fersenblech aus gelochtem Alu"""
    L=86;n=24;a=np.arange(n)*2*np.pi/n;Q=[];pr=[(0,0),(13,0),(13,5),(10.5,8)]
    for r,z in pr:Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    for i in range(20):
        z=10+i*3.5;r=11.3+.8*np.sign(np.sin(a*14/2+i*np.pi/1))*(i%2*2-1)*(np.arange(n)%2*2-1)*.6;Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    for r,z in((10,L-6),(15,L-5),(16,L-2),(15,L+3),(9,L+6),(0,L+6.5)):Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    p=P((grid(np.stack(Q),False,True).flip().xf(aim((-1,0,.05)),(-4,0,0)),'alu',None))
    o=fillet([(22,-20),(22,12),(-30,34),(-92,74),(-106,58),(-98,14),(-40,-24)],[14,14,40,12,12,24,20],12,True);H=[circle(r,16,c) for r,c in((8,(-26,4)),(9,(-50,16)),(10,(-76,32)),(5,(-90,54)))];p.add(platte(o,4,-2,1.1,[ccw(h) for h in H]),'alu');p+=bolt(8,14,6,typ='inbus').xf(aim((1,0,0)),(1,0,0));return p
# ================================================================ Sturzbuegel (Ursprung (0,60,330) im Motorraum)
def buegel(m):
    """Sturzbuegel: ein Bogen je Seite. Oben laufen beide Rohre in den Tanktunnel an das Rahmenrohr (Klemmplatte), unten tragen sie unter dem Motorgehaeuse in zwei Gummilagern"""
    p=P()
    for s in(-1,1):
        L=[(s*22,56,318),(s*24,66,262),(s*110,92,226),(s*226,96,176),(s*250,86,60),(s*236,60,-60),(s*150,34,-104),(s*70,12,-109),(0,12,-112)];p.add(tube(L,11,16,fil=[0,34,60,70,90,80,70,40,0],caps=None),m)
        c=V3([(s*250.6,84,86),(s*251.5,85,60),(s*249,82,30)]);p.add(tube(spline(c,8),14.5,14,caps='flat',bev=3),'gummi')
        p.add(rev([(11,-13),(14.2,-12),(14.2,12),(11,13)],20).xf(AX,(s*30,12,-111.2)),'gummi')
        p+=schraube((s*34,72,276),(0,1,0),n=8);p.add(naht([(s*13,17,286),(s*22,76,286),(s*32,70,286)],1.6),m) if 0 else None
    p.add(ext(rrect(84,30,6),-5,3,1.2).xf(aim((0,1,0)),(0,68,276)),'schwarz');p.add(rev([(13,-5),(15,-4),(15,4),(13,5)],20).xf(AX,(0,12,-112)),'stahl');return p
# ================================================================ Instrumente (Ursprung = Mitte Zifferblatt, z = Blick, y = oben)
def tacho_digital():
    """Farbdisplay im Alurahmen mit zwei Tasten; Anzeige kommt aus dem Shader (Material display)"""
    p=P();o=ccw(rrect(118,74,11,14));p.add(cover(o,[(9,-30),(3,-26),(0,-18),(0,5),(1.4,6.6),(4.5,6.6),(5.6,4)],0,True),'schwarz');p.add(sweep(np.concatenate([rrect(116.6,72.6,10.6,14),np.full((len(rrect(116.6,72.6,10.6,14)),1),2.)],1),V3([(-1,-5),(1.6,-5),(1.6,3),(-1,3)]),closed=True,up=(0,0,1)),'alu')
    g=cap(ccw(rrect(107,63,6,14)),4.6);q=g.V[g.T];g.UV=np.stack([q[:,:,0]/107+.5,.5-q[:,:,1]/63],2);p.add(g,'display')
    for s in(-1,1):p.add(ext(rrect(20,8,3),-3,5,1.2,k=1).xf(t=(s*30,-41,0)),'gummi')
    p.add(ext(rrect(76,12,5),-6,3,1.4).xf(t=(0,-40,0)),'schwarz');p.add(tube([(0,-10,-28),(0,-20,-52),(0,-83,-72)],7,12,fil=16),'schwarz');p.add(rev([(7,-9),(13,-8),(14,-5),(14,3),(12,5),(7,6)],18).xf(aim((0,-.953,-.303)),(0,-77,-70.5)),'alu');p.add(tube(spline([(26,-8,-28),(27,-22,-60),(20,-36,-92),(10,-54,-120)],12),3.4,8,caps=None),'gummi');p.add(ext(rrect(70,34,6),-34,-29,1).xf(t=(0,-6,0)),'alu')
    for x in(-24,24):p+=bolt(5,8.5,4,typ='inbus').xf(aim((0,0,-1)),(x,-6,-34))
    return p
def tacho_dzm():
    """Zusatz-Drehzahlmesser: weisses Zifferblatt im Chrombecher, Schaltblitz oben, Schelle zum Lenker. Nadel separat"""
    p=P();R=39;p.add(lathe([(0,-58),(20,-58),(33,-52),(R-1,-40),(R,-30),(R,-2),(R-1,0)],44,2,30),'schwarz');p.add(lathe([(R-1,-5),(R+3,-5),(R+4.2,-2),(R+4,6),(R+1,9.5),(R-3.5,9.5),(R-4,3)],48,1.4),'chrom')
    g=cap(circle(R-3.4,48),0.);q=g.V[g.T];g.UV=np.stack([q[:,:,0]/(2*(R-3.4))+.5,.5-q[:,:,1]/(2*(R-3.4))],2);p.add(g,'zifferblatt')
    ds=[((R-3.6)*t,7.4+2.2*(1-t*t)) for t in np.linspace(1,0,6)];p.add(rev(ds,40),'glas')
    b=P((rev([(9,-10),(9,6),(7,9)],20),'schwarz',None));b.add(rev([(7.2,7),(6.6,11),(4,13.6),(0,14.4)],18),'blitz');p+=b.xf(t=(0,R+13,0));p.add(ext(rrect(12,14,3),-7,-2,1).xf(t=(0,R+4,0)),'schwarz')
    p.add(band([(0,-R-1,-30),(0,-R-1,-6),(0,-R-12,-6)],20,3,(1,0,0),4) if 0 else tube([(0,-36,-27),(0,-98,-10)],6,12),'chrom');p.add(lathe([(11.2,-12),(17,-12),(17,12),(11.2,12)],26,1.2,closed_prof=True).xf(AX,(0,-108.7,-8.5)),'chrom');p+=bolt(5,9,4,typ='inbus').xf(aim((0,-.8,.6)),(0,-122.5,1.8));p.add(tube(spline([(0,0,-58),(10,-14,-84),(34,-34,-108),(54,-52,-128)],14),3.6,8,caps=None),'gummi');return p
def dzm_nadel():
    p=P();p.add(ext(ccw(V3([(-1.7,-9),(1.7,-9),(.55,29),(-.55,29)])),1.8,3.0,.3),'rot');p.add(lathe([(0,1),(5.4,1),(5.4,4.4),(4,5.4),(0,5.4)],22,.6),'schwarz');return p
