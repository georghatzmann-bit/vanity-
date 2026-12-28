#!/usr/bin/env python3
"""Opel Rocks (Leichtfahrzeug L6e): Innenraum (Brett, Anzeige, Lenkrad, Sitze, Türen innen, Boden, Himmel) und Fahrwerk (Räder, Reifen, Bremsen, Federung, Akku, Motor).
Zusammenbau, Marker und Außenhaut: auto_rocks.py, auto_rocks_aussen.py. Aufruf dort: import auto_rocks_innen as I; I.knoten(B,'frame')
mm, x = rechts, y = vorn, z = oben, Nullpunkt am Boden zwischen den vier Rädern; Maßblatt rocks_soll.md, Innenraum aus vier Fotos gemeinsam vermessen (±15 mm).
Farben: Palettennamen aus moped_kit.PAL, für den Rocks umgefärbt in auto_rocks_tex.PALETTE. Kein Firmenzeichen, glatte Flächen an seiner Stelle."""
from moped_lib import *
from moped_kit import rrect as MK_rrect,ext as MK_ext
FL='/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf'
PL,TIEF,WEISS,GRAUF,NAHTF,HV='plastik','kasten','dekorw','dekor','keramik','schlauch'      # Innenkunststoff genarbt, tiefes Schwarz, helle Kleinteile, graues Türfeld, Nähte und Paspeln, Hochvoltkabel orange
RX,RY,RZ=605.,864.,268.                                                                     # Radmitten
RADK={'vl':(-1,1),'vr':(1,1),'hl':(-1,-1),'hr':(1,-1)}
def radort(k):s,v=RADK[k];return V3([s*RX,v*RY,RZ])
def rrect(w,h,r,step=None,c=(0,0)):                                                          # sparsamer als im Baukasten: Eckteilung nach Radius
    return MK_rrect(w,h,r,step or (45 if r<3.2 else 30 if r<9 else 22.5 if r<20 else 15),c)
def leiste(w,h,c,z0,z1,b=.8):
    """schmale Rippe mit wenig Dreiecken"""
    x,y=c;w/=2;h/=2;return MK_ext(V3([(x-w,y-h),(x+w,y-h),(x+w,y+h),(x-w,y+h)]),z0,z1,b,(),1,False)
def ext(o,h0,h1,bev=1.,holes=(),k=1,bot=True,bevb=None):return MK_ext(o,h0,h1,bev,holes,min(k,1 if bev<2.4 else 2),bot,bevb)
# ================================================================ Räder (lokal: Achse z, außen +z, y = hoch)
def _lauffl(w):return 278.6-w*w/900.                                                        # Lauffläche leicht gewölbt
FLANKE=[(272.8,66.5),(266,71.),(257,74.2),(246,76.6),(233,77.5),(222,76.8),(212,74.4),(203,70.6),(195,66.),(189,62.),(181,59.)]
def _drehrichtig(g):
    """Drehkörper so drehen, dass die Normalen von der Ringmitte (r 230) weg zeigen"""
    q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);r=np.hypot(c[:,0],c[:,1]);d=np.stack([c[:,0]/r*(r-230),c[:,1]/r*(r-230),c[:,2]],1);return g if np.sum(n*d)>0 else g.flip()
@cached
def reifen(kind='stock',n=54):
    """155/65 R14: vier Längsrillen, Schulterblöcke mit Querrillen, Schrift erhaben"""
    p=P();r=_lauffl;pr=[]
    for c in(-40,-15,15,40):pr+=[(r(c-4),c-4),(r(c)-7,c-3.),(r(c)-7,c+3.),(r(c+4),c+4)]
    p.add(_drehrichtig(rev(pr,-n)),'reifen')
    o=[(r(44),44.),(r(56),56.)]+FLANKE[:3];t=V3([0.,5.,2.6,.7,0.]);R=V3([q[0] for q in o]);W=V3([q[1] for q in o]);b=3.2/270/2;P_=2*math.pi/n;zeilen=[]
    for i in range(n):
        for d,tief in((-b,0),(-b*.8,1),(b*.8,1),(b,0)):a=i*P_+d+(W-44)*.0011;q=R-t*tief;zeilen.append(np.stack([q*np.cos(a),q*np.sin(a),W-(t*tief*.35)],1))
    g=_drehrichtig(grid(np.stack(zeilen),True,False));p.add(g,'reifen');q=_drehrichtig(rev([(R[i],W[i]) for i in(0,1,3,4)],-n));p.add(Geo(q.V*[1,-1,-1],q.T,q.UV),'reifen')
    p.add(_drehrichtig(rev(FLANKE[2:5]+[(226,77.9),(225,77.2)]+FLANKE[5:],-n)),'reifen');p.add(_drehrichtig(rev([(x,-y) for x,y in FLANKE[2::2]],-36)),'reifen')
    w=lambda q:np.interp(q,[x[0] for x in FLANKE[::-1]],[x[1] for x in FLANKE[::-1]])
    for a0 in(math.pi/2,):
        g=text_geo('155/65 R14',FS,11.,.7,1.2,0,True,seg=2);x,y,z=g.V.T;an=a0-x/212.;rr=214+y;p.add(Geo(np.stack([rr*np.cos(an),rr*np.sin(an),w(rr)+z-.15],1),g.T),'reifen')
    return p
RBL=198.                                                                                     # Radblende: Halbmesser (deckt das Felgenhorn ab)
def _dom(g,k=3.6):
    """Blende leicht wölben"""
    return Geo(g.V-np.c_[g.V[:,:2]*0,k*(g.V[:,0]**2+g.V[:,1]**2)/RBL**2],g.T,g.UV)
@cached
def blende():
    """Radblende: vier hellgraue Felder in einer Ebene, dazwischen ein schwarz glänzendes Kreuz, das zur Mitte hin wie eine Schüssel einsinkt; schräg über jede Feldecke läuft ein heller Steg im schwarzen Rahmen nach innen und taucht mit ab. Glatter Deckel ohne Zeichen. Maße aus drei Fotos"""
    from shapely.geometry import Polygon,LineString,Point
    from shapely.ops import unary_union
    from shapely import affinity
    p=P();R=RBL;ZP=73.;dreh=lambda q,w:affinity.rotate(q,w,origin=(0,0));s2=math.sqrt(.5);kreis=Point(0,0).buffer(R,quad_segs=22)
    a=np.radians(np.linspace(8,82,15));feld=Polygon([(51,51),(R+6,38)]+[((R+20)*math.cos(w),(R+20)*math.sin(w)) for w in a]+[(38,R+6)]).buffer(-2,join_style=1,quad_segs=3).buffer(2,join_style=1,quad_segs=3)
    nut=LineString([(30*s2,30*s2),(137.5*s2,137.5*s2)]).buffer(11.2,cap_style=2,join_style=2);F1=kreis.buffer(-.4).intersection(feld).difference(nut);F1=[q for q in(F1.geoms if hasattr(F1,'geoms') else [F1]) if q.area>80]
    hell=unary_union([dreh(q,90*i) for i in range(4) for q in F1]);fen=Polygon(fillet([(139,-17),(180,-22),(180,22),(139,17)],[7,8,8,7],30,True));fens=[dreh(fen,90*i) for i in range(4)];dh=A.sdp(V3(kreis.exterior.coords)[:-1])
    import shapely
    def hoehe(x,y):
        d=shapely.distance(shapely.points(x,y),hell);r=np.hypot(x,y);T=2.5+25*np.clip(1-r/186,0,1)**.85;q=smin(d*1.05+1.,T,5);return ZP-q+3.*glatt(34,30,r)
    f=lambda x,y:np.stack([np.asarray(x,float),np.asarray(y,float),hoehe(np.asarray(x,float),np.asarray(y,float))],-1)
    K=kreis.difference(hell.buffer(-1.)).difference(unary_union(fens));L=[LineString(np.c_[r*np.cos(b),r*np.sin(b)]) for r in(30,34) for b in(np.linspace(0,2*np.pi,33),)]
    for w in(4,11,20):
        q=hell.buffer(w,join_style=1,quad_segs=3)
        for g in(q.geoms if hasattr(q,'geoms') else [q]):L.append(LineString(g.exterior.coords).simplify(.4).intersection(kreis.buffer(-3).difference(unary_union(fens).buffer(2))))
    L=[g for q in L for g in(q.geoms if hasattr(q,'geoms') else [q]) if g.geom_type=='LineString' and g.length>3];g0=A.GROB;A.GROB=1.
    try:
        for q in(K.geoms if hasattr(K,'geoms') else [K]):
            if q.area<30:continue
            g=A.flaeche(q,f,1,tol=.6,hmax=50,hb=14.5,linien=L);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=Geo(g.V,g.T) if n[:,2].sum()>0 else Geo(g.V,g.T[:,::-1]);p.add(_dom(g),'schwarz')
    finally:A.GROB=g0
    for q in fens:                                                                                                               # Schacht der Durchbrüche
        c=ccw(V3(q.exterior.coords)[:-1]);p.add(_dom(grid(np.stack([np.c_[c,hoehe(c[:,0],c[:,1])],np.c_[c*.985,np.full(len(c),42.)]],1),True,False)),'schwarz')
    c=ccw(V3(kreis.exterior.coords)[:-1]);p.add(_dom(grid(np.stack([np.c_[c,hoehe(c[:,0],c[:,1])],np.c_[c*1.002,np.full(len(c),ZP-5)],np.c_[c*.985,np.full(len(c),ZP-14.)]],1),True,False).flip()),'schwarz')
    h=lambda r:float(hoehe(V3([r*s2]),V3([r*s2]))[0]);S=[(135,ZP-6),(135,ZP-.4),(110,ZP-.4),(84,ZP-.4),(77,ZP-1.6)]+[(r,h(r)+3.2) for r in(66,58,55)]+[(54.6,h(55)-2)];ux=V3([s2,s2,0]);uy=V3([-s2,s2,0])
    Q=[[ux*r+uy*w+[0,0,z+dz] for w,dz in((-6.4,-6),(-6.4,-.7),(-5.7,0),(5.7,0),(6.4,-.7),(6.4,-6))] for r,z in S];g=grid(np.stack(Q),False,False);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if n[:,2].sum()>0 else g.flip()
    for i in range(4):
        M=rotm((0,0,1),90*i)
        for q in F1:p.add(_dom(platte(V3(q.simplify(.1).exterior.coords)[:-1],ZP-7,ZP,1.1,2,(),19.)).xf(M),'felge')
        p.add(_dom(g).xf(M),'felge')
    z=float(hoehe(V3([20.]),V3([0.]))[0]);p.add(rev([(28,z-1.),(27.4,z+1.2),(26,z+1.8),(12,z+2.6),(0,z+2.8)],-24),'schwarz');return p
@cached
def stahlrad():
    """Stahlfelge 14 Zoll hinter der Blende: Bett mit Hörnern, Schüssel mit Löchern"""
    h=[(178,60),(184,63.5),(190,65.5),(189.5,68.2),(183,67),(175,60),(170,36),(158,24),(157,-24),(170,-36),(175,-60),(183,-67),(189.5,-68.2),(190,-65.5)]
    g=rev(h[4:12],-36);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);p=P((g if np.sum(n[:,:2]*c[:,:2])<0 else g.flip(),'schwarz',None))                 # Innenseite des Betts
    for k in(1,-1):
        q=_drehrichtig(rev([(174,58),(178,63.),(184,66.4),(190,67.6),(192,65.)],-48 if k>0 else -24));p.add(q if k>0 else Geo(q.V*[1,-1,-1],q.T,q.UV),'schwarz')
    L=[circle(17,10,(118*math.cos(t),118*math.sin(t))) for t in np.linspace(0,2*np.pi,9)[:-1]];g=ext(circle(163,32),14,18,0,[circle(29,16)]+L);r=np.hypot(g.V[:,0],g.V[:,1]);g=Geo(g.V+np.c_[g.V[:,:2]*0,np.interp(r,[29,70,95,140,163],[2,4,20,12,-6])],g.T);p.add(g,'schwarz')
    p.add(lathe([(0,8),(29,8),(29,30),(27,33),(0,33)],20),'grauguss');return p
@cached
def bremsscheibe():
    """vorn: Scheibe Ø 220, 10 dick, mit Topf"""
    p=P((lathe([(62,-32),(110,-32),(110,-22),(62,-22)],48,.6,closed_prof=True),'stahl',None));p.add(lathe([(0,-22),(62,-24),(64,-22),(64,4),(60,8),(0,8)],36,1.5),'grauguss');return p
@cached
def trommel():
    """hinten: Trommel Ø 180, 60 breit, mit Verstärkungsring"""
    p=P((lathe([(0,-52),(90,-52),(90,-44),(86,-42),(86,-14),(90,-12),(90,-4),(84,4),(58,8),(0,8)],48,2.),'grauguss',None));return p
def sattel():
    """Bremssattel vorn, sitzt hinter der Achse"""
    def f(x,y,z):
        r=np.sqrt(x*x+y*y);a=np.arctan2(y,x)-math.pi;a=np.where(a<-math.pi,a+2*math.pi,a);v=a*95;d=smax(np.abs(r-96)-27,np.abs(v)-58,10);d=smax(d,np.abs(z+30)-32,8);d=smax(d,-smax(np.abs(z+27)-9,r-112,2),2);return smin(d,s_cyl(x,y,z,(-92,0,-70),(-92,0,-30),26,4),6)
    return P((sdf_geo(f,(-128,-66,-76),(-60,66,6),4.,tris=1500),'grauguss',None))
# ================================================================ Bezug zur Außenhaut (auto_rocks_aussen): gleiche Formeln, nur weiter innen
import auto_rocks_aussen as A
from scipy.interpolate import interp1d
STAND=hashlib.md5(np.round(np.concatenate([A.K(np.linspace(0,A.SM,40),np.linspace(200,1000,40)).ravel(),A.G(np.linspace(-700,700,40),np.linspace(-900,900,40)).ravel()]),0).tobytes()).hexdigest()[:10]      # ändert sich, wenn der Kollege die Außenform ändert
def achse(n,oben=(0,0,1)):
    """Bezug mit z = n (zum Betrachter), y = oben, x = rechts im Bild"""
    n=unit(n);y=unit(V3(oben,float)-n*np.dot(oben,n));return np.stack([np.cross(y,n),y,n],1)
def kissen(u,v,w,eu,ev,r):
    """2D-Abstand zu einem Rechteck mit runden Ecken: |u|<eu, |v|<ev"""
    a=np.abs(u)-eu+r;b=np.abs(v)-ev+r;return np.sqrt(np.maximum(a,0)**2+np.maximum(b,0)**2)+np.minimum(np.maximum(a,b),0)-r
def glatt(a,b,t):t=np.clip((t-a)/(b-a),0,1);return t*t*(3-2*t)
# ================================================================ Armaturenbrett
TACHO_O=V3([-222,277,985.]);TACHO_R=achse((0,-.974,.226));TACHO_B,TACHO_H=152.,76.                                 # Anzeigefläche: Mitte, Richtung, Größe
LR_O=V3([-207,107,920.]);LR=achse((0,-.87,.49))                                              # Schalterblock, Lenkrad
STEG=236.
@cached
def _brett(stand):
    """tragender Körper: Balken zum Fahrer, Ablagetrog mit zwei Querstegen, Ablage bis zur Scheibe mit Entfrosterschlitz, Verkleidung der Lenksäule, Mulde hinter der Anzeige"""
    from shapely.geometry import Polygon
    pr=V3(Polygon([(470,872),(457,889),(454,914),(461,937),(478,950),(520,953.5),(592,954),(745,957),(800,974),(850,980),(892,981),(916,968),(918,930),(790,826),(560,826),(520,858)]).buffer(-8).exterior.coords)[:-1]
    y=np.linspace(400,930,60);wy=np.where(y<508,556.,0)+np.where(y>=508,556+(np.minimum(A.x_glas(np.maximum(y,520),955.)-25,602)-556)*glatt(508,522,y),0);xf=np.linspace(0,640,50);yf=A.y_front(xf,955.)-15
    ell=lambda x,y,z,c,h:(np.sqrt(((x-c[0])/h[0])**2+((y-c[1])/h[1])**2+((z-c[2])/h[2])**2)-1)*min(h)
    def f(x,yy,z):
        ax=np.abs(x);d=s_poly(yy,z,pr)-8;d=smax(d,ax-np.interp(yy,y,wy),12);d=smax(d,yy-np.interp(ax,xf,yf),10)
        d=smax(smin(d,s_box(ax,yy,z,(596,700,880),(52,172,112),34),26),np.maximum(ax-np.interp(yy,y,wy),yy-np.interp(ax,xf,yf)),10)    # Mulde um den Trog: seitlich hochgezogen
        d=smin(d,s_box(x,yy,z,(-207,385,858),(140,134,82),58),66)                                                # Lenksäule
        d=smax(d,-ell(x,yy,z,(-226,478,966),(104,62,34)),7);d=smax(d,-s_cyl(x,yy,z,(-222,472,876),(-222,472,1010),44,3),4)      # Mulde und Becher hinter der Anzeige
        k=(952-z)*.06;t=smax(smax(ax-532+k,594+k-yy,18),yy-(734-40*(ax/530)**2)+k,18);t=smax(t,848-z,9)
        st=smax(np.abs(ax-STEG)-17-k*.8,z-951.5,7);d=smax(d,-smax(t,-st,4),4)
        for yk in(590.,731.):d=smax(d,-smax(np.hypot(ax-STEG,yy-yk)-16.5,926-z,8),4)                              # halbrunde Taschen an den Stegenden
        d=smax(d,-smax(kissen(x,yy-843,0,153,11,10),948-z,3),3.5);return d
    return sdf_geo(f,(-606,240,768),(606,934,1000),4.4,tris=17000)
@cached
def _einsaetze():
    """fünf helle Einsätze im Trog, von rechts nach links: Fach mit fünf Haltenoppen, Gitter, Deckel mit Griffschlitz, flache Schale mit Rillen, Becherring"""
    p=P();yv=lambda x:730-40*(x/530)**2
    def wanne(x0,x1,z0,wand=3.,rand=950.,rippen=False):
        n=9;xs=np.linspace(x0,x1,n);o=np.concatenate([np.c_[xs,np.full(n,598.)],np.c_[xs[::-1],[yv(x) for x in xs[::-1]]]]);o=ccw(fillet(o,[12 if i in(0,n-1,n,2*n-1) else 0 for i in range(2*n)],14,True));R=[(0,rand-14),(0,rand-1.2),(1.2,rand),(wand,rand),(wand+1.2,rand-1.2),(wand+(rand-z0)*.09,z0+10),(wand+(rand-z0)*.09+3,z0+3),(wand+(rand-z0)*.09+10,z0)]
        g=grid(np.stack([np.c_[inset(o,d),np.full(len(o),h)] for d,h in R],1),True,False);q=inset(o,R[-1][0]);return join([g,fluche(q,z0,(),40.)]),q
    g,q=wanne(258,527,868);p.add(g,WEISS)
    for x,y in((312,700),(382,696),(452,688),(347,640),(417,638)):p.add(lathe([(19,867),(17,872),(16.5,886),(13,891.5),(0,893)],16,2.).xf(t=(x,y,0)),WEISS)
    # Gitter: Rahmen, links Querstäbe, rechts schräge Lamellen; darunter dunkler Kanal
    x0,x1=15.,214.;o=ccw(fillet([(x0,598),(x1,598),(x1,yv(x1)),(x0,yv(x0))],14,10,True));p.add(ext(o,936,949,1.2,[inset(o,9)],1,False),WEISS);p.add(cap(inset(o,4),900,True),TIEF)
    from shapely.geometry import Polygon,LineString
    inn=Polygon(o).buffer(-8)
    for i in range(7):
        l=LineString([(x0,616+i*18.5),(230,616+i*18.5)]).buffer(4.2,cap_style=2).intersection(inn);l=l.intersection(Polygon([(x1+5,590),(41,590),(143,750),(x1+5,750)]))
        for q in(l.geoms if hasattr(l,'geoms') else [l]):
            if q.geom_type=='Polygon' and q.area>60:p.add(ext(V3(q.exterior.coords)[:-1],934,948,1.,(),1),WEISS)
    for i in range(5):
        l=LineString([(135-i*25,752),(29-i*25,592)]).buffer(6.5 if i==0 else 5.,cap_style=2).intersection(inn)
        for q in(l.geoms if hasattr(l,'geoms') else [l]):
            if q.geom_type=='Polygon' and q.area>60:p.add(ext(V3(q.exterior.coords)[:-1],932,949,1.,(),1),WEISS)
    # Deckel mit Griffschlitz
    x0,x1=-215.,11.;o=ccw(fillet([(x0,598),(x1,598),(x1,yv(0)),(-100,yv(100)),(x0,yv(x0))],[8,8,8,0,8],10,True));sl=rrect(116,13,6,c=(-102,622));p.add(platte(o,930,949.5,2.,2,[sl],36.),WEISS);p.add(ext(rrect(118,15,7,c=(-102,622)),930,941,0,bot=False),TIEF)
    g,q=wanne(-372,-258,914);p.add(g,WEISS)
    for i in range(6):p.add(tube([(-352+i*12,612+i*3,914.5),(-300+i*9,690-i*2-6,914.5)],1.8,6,caps='round'),WEISS)
    # Becherhalter: Ring steht 22 über dem Rand
    g,q=wanne(-527,-376,900);p.add(g,WEISS);c=(-436,646,0);p.add(rev([(57,900),(57.5,944),(56,966),(54,970.5),(50,972.5),(46.5,971),(45,966),(41,892),(38,888),(0,888)],44).xf(t=c),WEISS);return p
@cached
def _anzeige_gehaeuse():
    """Anzeige: Sockel auf dem Brett, achteckig gerundetes Gehäuse, schwarzer Glasrahmen, Schirm oben"""
    p=P();O,R=TACHO_O,TACHO_R;um=lambda k:ccw(fillet([(-62-k,-44-k),(62+k,-44-k),(86+k,-13),(86+k,16),(64+k,44+k),(-64-k,44+k),(-86-k,16),(-86-k,-13)],[26,26,24,24,30,30,24,24],22,True)) 
    o=um(0);p.add(grid(np.stack([np.c_[inset(o,d)*[1,1],np.full(len(o),h)] for d,h in((22,-46),(12,-44),(4,-34),(1,-18),(0,-2),(0,3),(1.4,5.),(3.4,5.6),(5.4,4.6),(6.4,2.4),(6.4,-1))],1),True,False).xf(R,O),PL);p.add(cap(inset(o,22),-46,False).xf(R,O),PL)
    g=cap(inset(o,6.2),-.6);p.add(g.xf(R,O),'schwarz')
    # Schirm: gewölbtes Blatt über der oberen Kante, ragt zum Fahrer
    u=np.linspace(-1,1,17);q=[]
    for a,h in((44.5,-40),(47,-22),(48.5,6),(46.8,22),(44.6,23.4),(43.2,21.4),(43.4,4)):q.append(np.c_[u*(66 if h>10 else 70),a-10.*np.abs(u)**4,h-6*u**4*(h>0)])
    g=grid(np.stack(q,1),False,False);p.add(g.xf(R,O),PL)
    n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1)
    if np.sum(n[:,1]*(c[:,1]>45))<0:p.it[-1]=(p.it[-1][0].flip(),PL,None)
    pr=V3([(279,912),(297,1002),(306,1008),(312,1006),(352,974),(392,948),(396,912)])
    p.add(sdf_geo(lambda x,y,z:smax(s_poly(y,z,pr)-3,np.abs(x+222)-61+(z-950)*.05,14),(-300,258,905),(-140,404,1018),4.,tris=1500),PL);return p
def anzeige():
    """Bildfläche der Anzeige (eigener Knoten): Material tacho, Bild tex/rocks_tacho.png, UV 0..1 über 152 x 76 mm"""
    o=ccw(fillet([(-52,-38),(52,-38),(76,-12),(76,13),(55,38),(-55,38),(-76,13),(-76,-12)],[20,20,18,18,26,26,18,18],18,True));g=cap(o,0.);g.UV=g.V[g.T][:,:,:2]/[TACHO_B,-TACHO_H]+.5;return P((g.xf(TACHO_R,TACHO_O),'tacho',None))
# ---------------------------------------------------------------- Schalterblock rechts neben dem Lenkrad
SBR=achse((0,-.994,.11));SBF=V3([50,230.6,903.])                                                                     # Tastenfläche: Richtung, Mitte
def _sb(u,v,h=0):return SBF+SBR@V3([u,v,h])
@cached
def _schalterblock():
    """haubenförmiger Block: oben USB und R N D, darunter schmale Leiste mit Lüfter, Warnblinker, Scheibe; oben Mulde, Handyhalter und Rückwand"""
    from shapely.geometry import Polygon
    oben=V3(Polygon([(231,886),(235.4,924),(252,934),(300,941),(352,945),(470,946),(470,868),(300,866),(246,872),(234,878)]).buffer(-7).exterior.coords)[:-1];unten=V3([(252,880),(249,862),(256,852),(330,846),(440,850),(470,872),(440,884)])
    def f(x,y,z):
        d=s_poly(y,z,oben)-7;d=smax(d,kissen(x-50,y-400,0,100,170,40),9);e=smax(s_poly(y,z,unten)-4,kissen(x-52,y-420,0,78,172,22),6);d=smin(d,e,5)
        w=smax(s_poly(y,z,[(340,930),(352,968),(366,972),(384,950),(400,930)])-4,kissen(x-46,z-930,0,78,46,16),4);d=smin(d,w,7)                           # Rückwand
        return smax(d,-s_box(x,y,z,(44,318,944),(21,13,16),5),3)                                                         # Mulde vor der Rückwand
    p=P();p.add(sdf_geo(f,(-54,226,842),(174,474,978),3.,tris=4300),PL)
    pl=lambda q,h0,h1,m,b=.6,L=():p.add(ext(q,h0,h1,b,L,1,False).xf(SBR,SBF),m)
    # obere Reihe: schwarze Blende bündig, USB-Buchse, drei Tasten; untere Leiste: vier Tasten
    R=(24,47,70);rn=(-2.);pl(ccw(rrect(140,29,6,c=(13,rn))),-3,1.9,'schwarz',.5)
    for x in R:pl(ccw(rrect(21.6,24,2.2,c=(x,rn))),1.5,3.6,'plastik',.7)
    u=(-32,rn);pl(ccw(rrect(24,16,3,c=u)),1.5,3.,'alu',.6,[rrect(18,10.5,1.6,c=u)]);p.add(cap(ccw(rrect(18.4,11,1.6,c=u)),1.9).xf(SBR,SBF),'schwarz');pl(ccw(rrect(12,3.2,.6,c=(u[0],u[1]-.6))),1.9,2.7,'keramik',.2)
    for ch,x in zip('RND',R):g=text_geo(ch,FL,11.5,.35,0,0,True,seg=3);p.add(g.xf(t=(x,rn,3.6)).xf(SBR,SBF),WEISS)
    LO=V3([56,246.6,866.]);z2=lambda q,h0,h1,m,b=.5,L=():p.add(ext(q,h0,h1,b,L,1,False).xf(SBR,LO),m);X=(-31.5,-10.5,10.5,31.5);z2(ccw(rrect(90,21,4)),-4,1.6,'schwarz')
    for x in X:z2(ccw(rrect(19.8,17.6,1.8,c=(x,0))),1.2,3.,'plastik',.6)
    h=lambda q,L=():p.add(ext(ccw(V3(q)),0,.35,0,L,1,False).xf(t=(0,0,3.)).xf(SBR,LO),WEISS)
    for a in range(4):                                                                                                    # Lüfter: vier Flügel
        t=np.linspace(0,2*np.pi,11)[:-1];q=np.stack([3.2+2.6*np.cos(t),1.3*np.sin(t)+.6],1)@rotm((0,0,1),90*a)[:2,:2].T;h(q+[X[0],0])
    tri=lambda r,c:V3([(c[0]+r*math.cos(rad(90+120*i)),c[1]+r*math.sin(rad(90+120*i))) for i in range(3)]);c=(X[1],-1.);h(tri(6.6,c),[tri(4.7,c)]);h(rrect(1.,2.8,.2,c=(X[1],-.2)));h(circle(.6,6,(X[1],-2.6)))
    c=X[2];h([(c-6,3.6),(c-3,4.6),(c+3,4.6),(c+6,3.6),(c+4.6,-1.6),(c-4.6,-1.6)],[ccw(V3([(c-4.8,2.9),(c-2.6,3.7),(c+2.6,3.7),(c+4.8,2.9),(c+3.8,-.7),(c-3.8,-.7)]))])
    for i in(-1,0,1):h([(c+i*2.6-.4,-5.),(c+i*2.6+.4,-5.),(c+i*2.6+1.,-2.6),(c+i*2.6+.3,.6),(c+i*2.6-.5,.6),(c+i*2.6+.2,-2.6)])
    # Handyhalter: Schiene mit zwei Backen, davor Auflage
    M=achse((0,-.94,.34));o=V3([30,342,963.]);t=lambda q,h0,h1,m='plastik',b=1.2:p.add(ext(ccw(V3(q)),h0,h1,b,(),2,True).xf(M,o),m)
    t(rrect(66,28,4),-4,6);t(rrect(9,30,3,c=(-35,0)),-4,22);t(rrect(10,34,3,c=(36,0)),-4,24);t(rrect(3,26,1.2,c=(-31.6,0)),8,20,'gummi',.6);t(rrect(3,28,1.2,c=(30.6,0)),8,22,'gummi',.6);t(rrect(46,18,2.5),6,7.2,'gummi',.5);t(rrect(30,7,2,c=(0,-19)),-10,14);p.add(tube([o+M@V3([0,-4,-4]),o+M@V3([0,-14,-22])],8,12),'plastik');return p
# ---------------------------------------------------------------- Lenkrad (lokal: x rechts, y hoch in der Radebene, z zum Fahrer)
@cached
def _lenkrad_lokal():
    """Kranz Ø 400 unten abgeflacht mit Griffmulden und Absätzen, Nabe mit sechseckiger glatter Fläche, zwei Seitenarme, breite untere Speiche mit kleinem Schild ROCKS"""
    p=P();Rm=184.;vb=-165.;a=np.radians(np.linspace(-90,270,145)[:-1]);c=[]
    al=math.acos(-vb/Rm)
    bog=np.linspace(-np.pi/2+al+.16,3*np.pi/2-al-.16,104);kr=[(Rm*math.cos(t),Rm*math.sin(t)) for t in bog];ub=math.sin(al)*Rm
    ecke=lambda s:[(s*(ub+14),vb+9),(s*(ub-6),vb+1.4),(s*(ub-26),vb)]
    pts=V3([(x,y,0) for x,y in kr]+[(x,y,0) for x,y in ecke(-1)]+[(x,vb,0) for x in(-45,-20,0,20,45)]+[(x,y,0) for x,y in ecke(1)[::-1]]);w=resample(pts,112,True);an=np.degrees(np.arctan2(w[:,1],w[:,0]));sk=np.ones((112,2))
    dick=lambda m,b,h:h*np.exp(-((((an-m+180)%360)-180)/b)**2)
    for m in(35,145):sk[:,0]+=dick(m,12,.10);sk[:,1]+=dick(m,12,.06)                                                       # Daumenauflagen
    ker=[24,156,-14,194,-56,236]
    for k in ker:i=np.argmin(np.abs(((an-k+180)%360)-180));sk[i]-=.085
    sec=superell(15.2,17.,2.5,12);d,X,Y=frames(np.concatenate([w[-1:],w,w[:1]]),(0,0,1.));X,Y=X[1:-1],Y[1:-1];Q=w[:,None]+X[:,None]*(sec[None,:,0:1]*sk[:,None,0:1])+Y[:,None]*(sec[None,:,1:2]*sk[:,None,1:2]);g=grid(Q,True,True);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);p.add(g if np.sum(n*(g.V[g.T].mean(1)-0)*[0,0,1])>0 else g.flip(),'gummi')
    six=V3([(-129,22),(-104,40),(-50,50),(0,52.5),(50,50),(104,40),(129,22),(120,-14),(66,-62),(-66,-62),(-120,-14)]);feld=V3([(-112,14),(-92,25),(-45,34),(0,36),(45,34),(92,25),(112,14),(104,-13),(54,-42),(-54,-42),(-104,-13)]);sp_=V3([(-56,-40),(56,-40),(47,-112),(37,-168),(-37,-168),(-47,-112)])
    arm=[V3([(s*96,30),(s*184,20),(s*186,-34),(s*150,-40),(s*96,-22)]) for s in(1,-1)]
    def f(x,y,z):
        k=(np.hypot(x,y)/200)**2;d=s_ext(s_poly(x,y,six)-3,z+(x/129)**2*10,-16,34,9);d=smax(d,s_poly(x,y,feld*1.08)*0+z-24+(x/129)**2*10,4)
        for q in arm:d=smin(d,s_ext(s_poly(x,y,q)-2,z,-9,11,7),12)
        b=s_ext(s_poly(x,y,sp_)-2,z,-11,10,6);b=smax(b,-smax(kissen(x,y+138,0,15,25,6),3-z,2.),2.);d=smin(d,b,10)
        return smin(d,s_cyl(x,y,z,(0,-4,-64),(0,-4,0),52,8),12)
    p.add(sdf_geo(f,(-190,-176,-68),(190,60,34),3.4,tris=4600),PL)
    # Rahmen der Nabe mit scharfer Kante, darin die glatte Fläche (kein Zeichen); Schild an der unteren Speiche
    def strahl(q,n=64):
        """Umriss auf gleiche Winkel abtasten: Ringe verschiedener Umrisse passen zusammen"""
        from shapely.geometry import Polygon,LineString
        g=Polygon(q).exterior;o=[]
        for t in np.linspace(0,2*np.pi,n,endpoint=False):
            i=LineString([(0,0),(400*math.cos(t),400*math.sin(t))]).intersection(g);i=i if i.geom_type=='Point' else max(i.geoms,key=lambda k:k.x**2+k.y**2);o.append((i.x,i.y))
        return V3(o)
    from shapely.geometry import Polygon
    v=lambda q,d:strahl(V3(Polygon(q).buffer(d,quad_segs=5).buffer(-4,quad_segs=5).buffer(4,quad_segs=5).exterior.coords));wo=lambda g:Geo(g.V-np.c_[g.V[:,:2]*0,(g.V[:,0]/129)**2*10*glatt(8,22,g.V[:,2])],g.T,g.UV)
    ri=[(v(six,3.),4),(v(six,4.),16),(v(six,3.6),25),(v(six,.5),30.5),(v(six,-5),33),(v(feld,4.5),33.4),(v(feld,2.2),32.2),(v(feld,.6),29.),(v(feld,0.),25)]
    p.add(wo(grid(np.stack([np.c_[q,np.full(len(q),h)] for q,h in ri],1),True,False)),PL);p.add(wo(platte(v(feld,-1.4),24,30.4,2.2,2,(),18.)),'plastik')
    p.add(ext(rrect(56,17,4,c=(0,-88)),8,11.4,1.,(),2,False),'schwarz');p.add(text_geo('ROCKS',FS,9.5,.5,1.4,0,True,seg=2).xf(t=(0,-88,11.4)),'keramik')
    return p
def lenkrad():return _lenkrad_lokal().xf(LR,LR_O)
# ---------------------------------------------------------------- Haken, Zündschloss, Blinkerhebel, untere Leiste, Lüftungsgitter, Mittelkasten
def _haken():
    """runder Taschenhaken, weiß: Teller mit Griffmulde, Hals zum Brett"""
    c=(257,395,874)
    def f(x,y,z):
        r=np.hypot(x-c[0],z-c[2]);d=smax(r-44,np.abs(y-412)-17,4);m=smax(smax(r-35,z-c[2]+1,2),y-419,2);d=smax(d,-m,2)
        return smin(d,smax(kissen(x-c[0],z-858,0,34,22,10),np.abs(y-465)-42,3),4)
    return P((sdf_geo(f,(209,392,826),(305,508,922),2.4,tris=2000),WEISS,None))
@cached
def _kleinteile(stand):
    p=P()
    # untere Leiste des Balkens, etwas zurückgesetzt
    pr=ccw(fillet([(503,792),(500,868),(506,874),(560,876),(760,868),(760,812),(560,788),(516,786)],[8,3,2,0,0,0,30,8],6,True));R=np.stack([V3([0,1,0]),V3([0,0,1]),V3([1,0,0])],1);n=3
    xs=np.linspace(-556,556,n);g=grid(np.stack([np.c_[np.full(len(pr),x),pr] for x in xs]),False,True);q=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);g=g if np.sum(q[:,1]*(c[:,1]<510))<0 else g.flip();p.add(g,PL)
    for s in(1,-1):
        k=cap(pr,0,s>0);p.add(k.xf(R,(s*556,0,0)),PL)
    # Zündschloss mit Schlüssel
    M=achse((.12,-1,.10));o=V3([-104,238,817.]);p.add(rev([(27,-14),(26,-2),(24.5,1.5),(22.5,2.6),(21,1.4),(20.6,-1)],32).xf(M,o),PL);p.add(lathe([(20.8,-2),(20.8,.6),(17,2.4),(0,2.4)],32,.6).xf(M,o),'chrom');p.add(ext(rrect(3.,13,1.2),2.4,3.,0,bot=False).xf(M,o),'schwarz')
    p.add(ext(rrect(2.2,8,.6),2.4,17,.3,k=1).xf(M,o),'stahl');p.add(ext(ccw(fillet([(-3,15),(3,15),(3,24),(11,30),(11,44),(-11,44),(-11,30),(-3,24)],[1,1,2,5,6,6,5,2],6,True)),-2.6,2.6,1.2,[circle(3.2,10,(0,38))],1).xf(np.array([[0,0,1.],[1,0,0],[0,1,0]])).xf(M,o),'gummi')
    # Blinkerhebel links, Lichtzeichen am Ende; Lenksäulenrohr zum Rad
    a,b=V3([-300,222,908]),V3([-420,196,934]);p.add(tube([a,a+(b-a)*.35,b],[[0,8],[.3,9],[.55,13],[.93,14.5],[1.,14]],18,caps='round'),PL);p.add(tube([a+(b-a)*.80,a+(b-a)*.805,a+(b-a)*.83,a+(b-a)*.835],[14.2,15,15,14.2],18,caps=None),'schwarz')
    n=LR[:,2];p.add(rev([(62,-150),(60,-60),(56,-42),(50,-38),(0,-38)],32).xf(LR,LR_O),PL)
    return p
def _mittelkasten():
    """gerundeter Kasten unter dem Brett (Heizung, Pedalbock) und das Seitenteil zum Radhaus"""
    def f(x,y,z):
        d=s_box(x,y,z,(16,600,720),(94,170,106),44);return smin(d,s_box(x,y,z,(40,680,620),(66,96,60),30),30)
    return P((sdf_geo(f,(-82,426,556),(114,774,830),6.,tris=1900),TIEF,None))
# ================================================================ Sitze (Maße für den Fahrersitz, x von der Sitzmitte; Beifahrer 480 rechts und 75 weiter hinten)
SITZ_L,SITZ_R=V3([-240.,0,0]),V3([240.,-75.,0])
_li=lambda L:(lambda z:np.interp(z,[q[0] for q in L],[q[1] for q in L]))
_yc=interp1d([400,440,500,553,640,760,880,974,1050,1110,1180,1266,1300],[-560,-598,-655,-689,-701,-711,-722,-731,-734,-721,-700,-684,-682],kind='cubic',bounds_error=False,fill_value='extrapolate')      # Polsterfläche in der Mitte
_wl=interp1d([400,450,530,620,700,770,835,900,960,1005,1045,1085,1125,1200,1266,1300],[203,203,194,170,158,168,190,201,199,184,150,110,92,88,84,84],kind='linear',bounds_error=False,fill_value='extrapolate')
def _wang(x,z):
    """Seitenwangen: Rand steht vor der Mitte"""
    return np.interp(z,[400,480,620,780,900,990,1060,1120],[60,72,78,80,62,34,8,0])*(np.abs(x)/195.)**2.6
def _zs(x,y):
    """Oberfläche der Sitzfläche"""
    return 440+(np.clip(y,-600,-40)+560)*.08+26*(np.abs(x)/190.)**2.4-10*np.exp(-((y+430)/130.)**2)-26*np.clip((y+140)/90,0,1)**2
@cached
def _sitz_schale():
    """dünne schwarze Schale mit Loch in der Lehne, Sockel bis zum Boden, schmale Kopfstütze"""
    def f(x,y,z):
        ax=np.abs(x);w=_wl(z);b=smax(ax-w+4,np.abs(y-(_yc(z)+_wang(x,z)-23))-13,13);b=smax(b,z-1262-(-ax*ax/260.),14);b=smax(b,430-z,6);b=smax(b,-kissen(x,z-668,0,71,76,30),5)
        k=np.interp(z,[270,400,480],[26,8,0]);s=smax(kissen(x,y+330,0,203-k,282-k*.6,96),z-(_zs(x,y)-14),12);s=smax(s,266-z,4);s=smax(s,-s_box(x,y,z,(0,-410,300),(158,316,78),26),8)       # unten hohl
        return smin(b,s,26)
    return sdf_geo(f,(-212,-775,262),(212,-40,1272),5.6,tris=4600)
@cached
def _sitz_polster():
    """Polster vorn aufgesetzt: Sitzfläche, Lehne um das Loch herum, Kopfstütze"""
    def f(x,y,z):
        ax=np.abs(x);s=smax(kissen(x,y+318,0,172,232,78),np.abs(z-(_zs(x,y)-16))-20,17)
        w=_wl(z)-23;t=_yc(z)+_wang(x,z);b=smax(ax-w,np.abs(y-t+3)-16,14);b=smax(b,np.abs(z-770)-268,30);b=smax(b,-kissen(x,z-668,0,83,88,38),10)
        h=smax(smax(ax-72,np.abs(z-1180)-66,26),np.abs(y-t+2)-17,14);return np.minimum(np.minimum(s,b),h)
    return sdf_geo(f,(-190,-760,380),(190,-70,1262),5.,tris=4000)
def _naht(L,n,lang=8.,luecke=5.,b=.9,h=1.1,zu=True):
    """Steppnaht: kleine Stiche entlang der Punktfolge L mit Flächennormalen n"""
    L=V3(L);n=V3(n);k=np.arange(len(L)+(1 if zu else 0))%len(L);P_=L[k];M=n[k];s=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(P_,axis=0),axis=1))]);a=np.arange(0,s[-1]-lang,lang+luecke);V=[];T=[]
    q=lambda t,A_:np.stack([np.interp(t,s,A_[:,i]) for i in range(3)],1);A0,A1,N0=q(a,P_),q(a+lang,P_),q(a+lang/2,M);N0/=np.linalg.norm(N0,axis=1,keepdims=True)+1e-9;d=A1-A0;d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9;S_=np.cross(d,N0)*b;m=(A0+A1)/2+N0*h
    V=np.stack([A0-S_+N0*h*.4,A0+S_+N0*h*.4,A1+S_+N0*h*.4,A1-S_+N0*h*.4],1).reshape(-1,3);T=(np.arange(len(a))[:,None,None]*4+V3([(0,1,2),(0,2,3)],int)[None]).reshape(-1,3);g=Geo(V,T);q=V[T];w=np.sum(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])*np.repeat(N0,2,0),1)
    return g if np.median(w)>0 else g.flip()
@cached
def _sitz_naehte():
    p=P();e=.6
    def nm(f,a,b):
        X=f(a,b);n=np.cross(f(a+e,b)-X,f(a,b+e)-X);return n/np.linalg.norm(n,axis=1,keepdims=True)
    ob=lambda a,b:np.stack([a,b,_zs(a,b)+4.3],1);le=lambda a,b:np.stack([a,_yc(b)+_wang(a,b)+13.2,b],1)
    for d in(26,33):
        c=resample(fillet([(-172+d,-550+d),(172-d,-550+d),(172-d,-86-d),(-172+d,-86-d)],78-d*.8,10,True),110,True);n=nm(ob,c[:,0],c[:,1]);p.add(_naht(ob(c[:,0],c[:,1]),n*np.sign(n[:,2:])),NAHTF)
        z=np.linspace(502+d+14,1038-d-14,42);w=_wl(z)-23-d;o=np.concatenate([np.c_[w,z],[[w[-1]-16,z[-1]+13],[-w[-1]+16,z[-1]+13]],np.c_[-w[::-1],z[::-1]],[[-w[0]+16,z[0]-13],[w[0]-16,z[0]-13]]]);c=resample(o,120,True);n=nm(le,c[:,0],c[:,1]);p.add(_naht(le(c[:,0],c[:,1]),n*np.sign(n[:,1:2])),NAHTF)
    return p
def sitze():
    q=P((_sitz_schale(),PL,None),(_sitz_polster(),'sitz',None))+_sitz_naehte();return q.xf(t=SITZ_L)+q.xf(t=SITZ_R)
def handbremse():
    """Hebel zwischen den Sitzen: Griff mit Rändelung und Knopf"""
    a,b=V3([0,-198,500]),V3([0,52,484]);d=unit(b-a);p=P();p.add(tube([a+d*6,a+d*118],[9,10.5],14,caps='flat'),'schwarz');gr=[(0,14),(.03,16),(.90,16),(.93,15.2),(.935,13.4),(.95,13.4),(.955,15.6),(.985,15.6),(1,13.4)];p.add(tube([a+d*104,b],gr,22,caps='flat',bev=1.5),'gummi')
    for i in range(9):c=a+d*(122+i*12.5);p.add(rev([(15.6,-2.2),(17.1,-1.4),(17.1,1.4),(15.6,2.2)],14).xf(aim(d),c),'gummi')
    p.add(tube([b-d*2,b+d*5.5],[9,8.4],16,caps='flat',bev=2.),WEISS);return p
def _hebelbock():
    """Verkleidung um den Hebel und zwei rote Gurtschlösser an schwarzen Stielen"""
    f=lambda x,y,z:smax(np.abs(x)-np.interp(z,[280,470,520],[56,40,34]),s_poly(y,z,[(-470,270),(-462,440),(-430,462),(-262,514),(-206,520),(-178,504),(-164,470),(-150,270)])-6,16)
    p=P((sdf_geo(f,(-66,-480,270),(66,-140,530),5.,tris=1300),PL,None))
    for x,y,z,n in((-34,-452,538,(.10,.35,.93)),(34,-520,520,(-.10,.35,.93))):
        n=unit(n);o=V3([x,y,z]);R=achse(n,(0,1,0));p.add(tube([V3([x*.8,y-52,400]),o-n*56,o-n*34],10,8,fil=16),'schwarz');p.add(ext(rrect(46,27,6),-60,0,3.,k=2).xf(R,o),'schwarz');p.add(ext(rrect(36,17,4),0,2.6,1.2,k=2,bot=False).xf(R,o+R@V3([0,-1.5,-.4])),'rot');p.add(cap(ccw(rrect(30,2.6,.6,c=(0,10.4))),.25).xf(R,o),'kasten')
    return p
# ================================================================ Pedale (Drehpunkt oben am Bock)
PB,PG=V3([-185,560,560.]),V3([-86,610,520.])                                                                       # Drehpunkte Bremse, Gas
def _pedal(o,c,n,w,h):
    n=unit(n);R=achse(n);c=V3(c);p=P();p.add(ext(rrect(w,h,10),-9,-1,2.,k=1).xf(R,c),'schwarz');g=ext(rrect(w-1,h-1,9),-1.5,3.,1.4,k=2,bot=False).xf(R,c);p.add(g,'gummi')
    k=int(h/9)
    for i in range(k):v=(i-(k-1)/2)*8.6;p.add(ext(rrect(w-13,4.2,2.),2.6,5.4,1.1,k=1,bot=False).xf(R,c+R@V3([0,v,0])),'gummi')
    hi=c-n*9;p.add(sweep(fillet([hi+R@V3([0,-6,0]),hi+R@V3([0,h*.45,-16]),V3(o)*[1,.6,.45]+hi*[0,.4,.55],V3(o)],40,14),rrect(8,24,3),up=(1,0,0)),'schwarz');p.add(lathe([(0,-20),(12,-20),(12,20),(0,20)],14,1.5).xf(AX,V3(o)),'schwarz');return p
def pedal_bremse():return _pedal(PB,(-185,474,378),(0,-.80,.60),72,62)
def pedal_gas():return _pedal(PG,(-86,540,338),(0,-.74,.67),58,74)
# ================================================================ Türen innen (gebaut für rechts; links = rechts um 180 Grad gedreht)
_kz=A.K(np.full(80,A.SM),np.linspace(180,A.TW,80));_KZ,_KX=_kz[:,2],_kz[:,0]                                       # Außenhaut an der Tür: Breite über Höhe
def x_aus(z):return np.interp(z,_KZ,_KX)
def _xi(z):return np.interp(z,[300,420,700,815,880,940,970,990,1000],[600,598,590,579,572,567,563,562,566])         # Innenseite der Verkleidung
MULDE=ccw(fillet([(-436,372),(436,372),(438,806),(-438,806)],[150,150,44,44],16,True))
@cached
def _tuer_platte(stand):
    def f(x,y,z):
        a=x_aus(z)-45;d=smax(_xi(z)-x,x-np.maximum(a,_xi(z)+7),3);d=smax(d,kissen(y,z-670,0,489,350,46),7);d=smax(d,z-992-28*glatt(372,436,np.abs(y)),6)
        tief=np.minimum(_xi(z)+34,a-8);m=smax(s_poly(y,z,MULDE),x-tief,8);return smax(d,-m,6)
    return sdf_geo(f,(556,-492,316),(662,492,1024),6.4,tris=6000)
@cached
def _netz_waben(stand):
    """Netzfach: flaches Wabennetz, oben am grauen Saum, unten in der Mulde; nur von innen zu sehen"""
    from shapely.geometry import Polygon
    from shapely import contains_xy
    fl=Polygon(MULDE).buffer(-5);s=11.4;b=1.7;nx=lambda y,z:590+22*(1-glatt(385,560,z))-9*np.sin(np.clip((y+430)/860,0,1)*np.pi)*glatt(380,500,z);V=[];T=[];k=0
    def stab(p,q):
        nonlocal k
        d=(q-p)/np.linalg.norm(q-p);n=V3([-d[1],d[0]])*b;pts=[p+n,q+n,q-n,p-n];V.extend([(nx(*r),r[0],r[1]) for r in pts]);T.extend([(k,k+1,k+2),(k,k+2,k+3)]);k+=4
    h=s*math.sqrt(3)
    for i in range(-26,27):
        for j in range(-1,12):
            c=V3([i*1.5*s,392+j*h+(h/2 if i%2 else 0)]);e=[c+s*V3([math.cos(rad(60*m)),math.sin(rad(60*m))]) for m in range(4)]
            for a,z in((0,1),(1,2),(2,3)):
                m=(e[a]+e[z])/2
                if contains_xy(fl,m[0],m[1]) and m[1]<566:stab(e[a],e[z])
    g=Geo(V,T);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);T=g.T.copy();w=n[:,0]>0;T[w]=T[w][:,::-1];return Geo(g.V,T)
def _tuer_teile():
    """hellgraues Feld, Netz mit Saum, Stoffschlaufe, Fensterverriegelung, Schrauben"""
    p=P();x=lambda z:np.minimum(_xi(z)+34,x_aus(z)-53);y=np.linspace(-428,428,19);Q=[]
    for z,d in((588,9),(589.5,11),(670,12),(750,11.5),(752,9)):Q.append(np.stack([x(np.full(19,z*1.))-d,y,np.full(19,z*1.)],1))
    g=grid(np.stack(Q,1));n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);p.add(g if n[:,0].sum()<0 else g.flip(),GRAUF);p.add(_netz_waben(STAND),'gummi')
    sx=lambda t:590-10*np.sin(np.clip((t+430)/860,0,1)*np.pi)-1;t=np.linspace(-430,430,15);p.add(sweep(np.stack([sx(t),t,np.full(15,568.)],1),ccw(V3([(-2,-10),(-1,-11.5),(1,-11.5),(2,-10),(2,10),(1,11.5),(-1,11.5),(-2,10)])),up=(0,0,1)),NAHTF);p.add(sweep(np.stack([sx(t)-2.2,t,np.full(15,577.5)],1),ccw(V3([(-.7,-.6),(.7,-.6),(.7,.6),(-.7,.6)])),up=(0,0,1)),'gummi')
    # Schlaufe an ovalem Beschlag
    p.add(ext(rrect(54,24,11),0,5,2.,k=2,bot=False).xf(achse((-1,0,0)),(_xi(822)-.4,-18,822)),PL);w=spline([(_xi(822)-3,-18,822),(_xi(815)-17,-18,812),(_xi(780)-24,-18,776),(_xi(720)-25,-18,712),(_xi(680)-22,-18,676),(_xi(664)-12,-18,662),(_xi(676)+0,-18,676),(_xi(720)+4,-18,722),(_xi(800)+2,-18,806)],26);p.add(sweep(w,rrect(2.6,25,1.),up=(0,1,0)),NAHTF)
    # Verriegelung des Klappfensters: Klemmbügel oben, Griff nach unten
    R=achse((-1,0,0));o=V3([_xi(960)-1,-9,0.]);u=lambda q:V3(q)*[-1,1]
    p.add(ext(ccw(fillet(u([(-24,1030),(24,1030),(21,985),(17,946),(10,936),(-10,936),(-17,946),(-21,985)]),[4,4,20,8,7,7,8,20],6,True)),0,17,3.5,k=2).xf(R,o),'schwarz');p.add(ext(ccw(fillet(u([(-46,1026),(46,1026),(48,1040),(40,1052),(-40,1052),(-48,1040)]),[4,4,5,5,5,5],6,True)),-26,21,4.,k=2).xf(R,o),PL);p.add(ext(rrect(70,7,3,c=(0,1040)),20.4,23,1.,k=1,bot=False).xf(R,o),'schwarz');p.add(rev([(6,16.8),(6,18),(4.6,18.6),(4.2,17.4),(0,17.4)],14).xf(R,o+[0,0,972]),'schwarz')
    for yy in(-462,462):
        for z in(372,640,880):p.add(rev([(7,-1),(6.6,1.),(4,1.9),(3,.6),(0,.6)],12).xf(R,(_xi(z),yy,z)),'schwarz')
    return p
@cached
def _tuer_rahmen(stand):
    """Rahmen um das Fenster, auf der Innenseite"""
    f=lambda a,b:A.G(a,b,-44.);w=A.D_TO.buffer(-3,join_style=1).difference(A.D_FT.buffer(-1));return A.haut(w,f,PL,-1,r=2.5,tief=34,k=2,tol=.9,hmax=150,hb=46)
def _dreh(g,wohin):
    """Dreiecke so drehen, dass die Mehrheit in Richtung wohin (Punkt oder Funktion) zeigt"""
    q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);v=wohin(c) if callable(wohin) else V3(wohin,float)-c;return g if np.sum(n*v)>0 else g.flip()
def _flansch():
    a=_tuerlinie(-3,96);a=a[a[:,2]<988];i=np.argmax(np.linalg.norm(np.roll(a,-1,0)-a,axis=1));a=np.roll(a,-i-1,0);k=lambda d,f:np.stack([a[:,0]-d,a[:,1]*f,np.where(a[:,2]<500,a[:,2]+(1-f)*300,a[:,2])],1);return _dreh(grid(np.stack([k(12,1.),k(43,1.),k(46,.9)],1)),lambda c:np.tile([-1.,0,0],(len(c),1)))
def _flansch_oben():
    """schließt oben zwischen Türrahmen und Türkante (nach innen gesehen)"""
    c=A.dichter(A.shapely_ring(A.D_TO.buffer(-2.5,join_style=1).simplify(1.).exterior),A.G,60);i=V3(A.D_TO.buffer(-14,join_style=1).simplify(1.).exterior.coords);from shapely.geometry import LineString,Point
    l=LineString(i);k=V3([l.interpolate(l.project(Point(q))).coords[0] for q in c]);n=A.nrm(A.G,c[:,0],c[:,1],1);X=A.G(*c.T);return _dreh(grid(np.stack([X-n*4,X-n*46,A.G(*k.T,-47.)],1),True,False),lambda q:V3([0,0,1050.])-q)
def tuer_innen(s):
    p=P((_tuer_platte(STAND),PL,None))+_tuer_teile();p=p if s>0 else p.xf(rotm((0,0,1),180))          # wie in echt: gleiche Verkleidung links und rechts, nur gedreht
    q=P()+_tuer_rahmen(STAND);q.add(_flansch(),TIEF);q.add(_flansch_oben(),PL);p+=q if s>0 else q.mir();return p
# ================================================================ Laibung und Dichtung der Türöffnung
def _tuerlinie(d,n=84):
    """geschlossene Linie um die Tür, d nach außen; -> (x außen, y, z)"""
    from shapely.geometry import Polygon
    q=Polygon([(-497,303),(497,303),(528,640),(526,858),(506,984),(418,1372),(-416,1372),(-506,984),(-526,858),(-528,640)]).buffer(-28).buffer(28+d,quad_segs=6);c=resample(V3(q.exterior.coords)[:-1],n,True);y,z=c.T;x=np.where(z<984,x_aus(np.minimum(z,984)),np.minimum(A.x_glas(np.clip(y,-505,505),np.maximum(z,984)),x_aus(984)));return np.stack([x,y,z],1)
def laibung():
    a=_tuerlinie(4);b=_tuerlinie(36);g=grid(np.stack([a-[d,0,0] for d in(12,58)]+[b-[26,0,0]],1),True,False);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);g=g if np.sum(n[:,1]*c[:,1]+n[:,2]*(c[:,2]-800))<0 else g.flip();p=P((g,TIEF,None))
    b=_tuerlinie(-1,72)-[54,0,0];d,X,Y=frames(np.concatenate([b[-1:],b,b[:1]]),(1.,0,0));s=superell(6.2,7.2,2.2,6);Q=b[:,None]+X[1:-1,None]*s[None,:,0:1]+Y[1:-1,None]*s[None,:,1:2];h=grid(Q,True,True);n=np.cross(h.V[h.T[:,1]]-h.V[h.T[:,0]],h.V[h.T[:,2]]-h.V[h.T[:,0]]);m=np.repeat(b,1,0);c=h.V[h.T].mean(1);from_=c-m[np.argmin(((c[:,None]-m[None])**2).sum(2),1)];p.add(h if np.sum(n*from_)>0 else h.flip(),'gummi')
    # Dichtungsflansch oben am Türrahmen, hinter dem Falz der Tür: schließt die Fuge zwischen Türoberkante und Dach gegen Durchblick
    a=_tuerlinie(8);b=_tuerlinie(-13);k=a[:,2]>1015;i=np.flatnonzero(k&~np.roll(k,1))[0];o=(np.arange(k.sum())+i)%len(k);g=grid(np.stack([a[o]-[46,0,0],b[o]-[48,0,0]],1),False,False);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);p.add(g if n[:,0].sum()>0 else g.flip(),'gummi');return p
# ================================================================ Innenschale: Säulen, Himmel, Seitenwände, Radhäuser, Boden, Heckfach
def _himmelflaeche():
    """22 unter der Außenhaut; der Dachüberstand über der Heckscheibe wird innen glatt überspannt"""
    import shapely
    R=A.D_HS.buffer(120,quad_segs=12);LV=R.exterior;O=A.rund(A.D_HS.buffer(-29),30).exterior;rad=lambda q:np.linalg.norm(A.G(q[...,0],q[...,1],-22.)-A.C0,axis=-1)
    def f(a,b):
        a,b=np.broadcast_arrays(np.asarray(a,float),np.asarray(b,float));X=A.G(a,b,-22.);d=X-A.C0;l=np.linalg.norm(d,axis=-1);z=l.ravel().copy();p=shapely.points(a.ravel(),b.ravel());i=np.where(shapely.contains(R,p)&(b.ravel()>-1000))[0]
        if len(i):
            p=p[i];c=lambda S:shapely.get_coordinates(shapely.line_interpolate_point(S,shapely.line_locate_point(S,p)));dn=shapely.distance(LV,p);do=shapely.distance(O,p);t=dn/(dn+do+1e-6);w=glatt(-1000,-930,b.ravel()[i]);z[i]=np.minimum(z[i],(1-t)*rad(c(LV))+t*rad(c(O)))*w+z[i]*(1-w)
        return z.reshape(l.shape)
    # Abstand vom Innenpunkt auf einem Raster glätten: keine Knicke und Zacken im Himmel
    from scipy.ndimage import gaussian_filter
    from scipy.interpolate import RectBivariateSpline
    u=np.arange(-1450,1451,14.);X_,Y_=np.meshgrid(u,u,indexing='ij');Z=gaussian_filter(f(X_,Y_),1.9);sp=RectBivariateSpline(u,u,(Z+Z[::-1])/2)
    def g(a,b):
        a,b=np.broadcast_arrays(np.asarray(a,float),np.asarray(b,float));d=A.richtung(np.stack([a,b],-1));return A.C0+d*(sp.ev(a,b)-2.)[...,None]
    return g
import inspect;HIMMEL_Q=inspect.getsource(_himmelflaeche)          # Vorrat verwerfen, wenn sich die Flächenformel ändert
@cached
def _himmel(stand):
    """Säulenverkleidung und Himmel, 22 unter der Außenhaut, offen an Scheiben und Glasdach"""
    al=A.unary(A.D_VORN,A.D_HECK,A.D_EV,A.D_EH,A.spm(A.D_EV),A.spm(A.D_EH));w=al.difference(A.unary(A.rund(A.D_FS.buffer(-39),30),A.rund(A.D_HS.buffer(-29),30),A.rund(A.D_DG.buffer(-47),30),A.D_GV.buffer(-3),A.D_GH.buffer(-3),A.spm(A.D_GV.buffer(-3)),A.spm(A.D_GH.buffer(-3))))
    w=w.buffer(8,join_style=2).buffer(-16,join_style=2).buffer(7,join_style=2).simplify(1.)
    return A.haut(w,_himmelflaeche(),PL,-1,r=5,tief=16,k=2,tol=2.,hmax=200,hb=72)
_sy=np.linspace(0,A.SM,400);_yy=A.K(_sy,np.full(400,600.))[:,1]
def s_von_y(y):return np.interp(-np.asarray(y,float),-_yy,_sy)
@cached
def _seitenwand(stand):
    """hinter der Tür (rechts hinten): Fläche 32 innerhalb der Außenhaut, um das Radhaus ausgespart; dazu das kleine Feld vorn neben dem Brett"""
    from shapely.geometry import Polygon,Point,box
    f=A.versetzt(A.K,-32.,-1);a=s_von_y(1035);b=float(A.SY(507));Y=lambda s:np.interp(s,_sy,_yy);c=np.radians(np.linspace(0,360,49)[:-1]);rad_=Polygon(np.stack([s_von_y(864+352*np.cos(c)),286+352*np.sin(c)],1)).buffer(0)
    h=box(a,284,b,A.TW-3).difference(rad_).difference(box(s_von_y(1300),0,s_von_y(520),286));h=max(h.geoms,key=lambda g:g.area) if hasattr(h,'geoms') else h;g=A.flaeche(h,f,1,tol=.7,hmax=110,hb=45);v=A.flaeche(box(s_von_y(846),770,b,A.TW-3),f,1,tol=.7,hmax=110,hb=45)
    n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);q=g.V[g.T].mean(1);k=1 if np.sum(n[:,0]*np.sign(q[:,0]))<0 else -1
    if k<0:g=g.flip();v=v.flip()
    return join([g.xf(S=(1,-1,1)),v])
_KTAB=[A.K(_sy,np.full(400,z*1.)) for z in(300,450,600,750,840)]
def _kx(y,z):
    """halbe Breite der Karosserie an der Stelle y (Betrag), z"""
    y=-np.abs(np.asarray(y,float));t=np.stack([np.interp(y,-q[:,1],q[:,0]) for q in _KTAB]);z=np.broadcast_to(np.clip(z,300,840),y.shape);j=np.clip(np.searchsorted([300,450,600,750,840],z)-1,0,3);a=np.array([300,450,600,750,840.]);w=(z-a[j])/(a[j+1]-a[j]);i=np.indices(y.shape);return t[(j,*i)]*(1-w)+t[(j+1,*i)]*w
def _innerhalb(P_,rand=8.):
    """liegt der Punkt im Unterteil (|y| gespiegelt)?"""
    x,y,z=np.abs(P_[:,0])+rand,np.abs(P_[:,1])+rand,np.clip(P_[:,2],150,840);a,b,n=A._a(z),A._yf(z),A._nz(z);u=np.maximum(y-A.YC,0)/(b-A.YC);return (x/a)**n+u**n<1
def radhaus(vorn=True):
    """Halbrohr über dem Rad (rechts), zum Rad hin sichtbar; Innenwand schließt zum Innenraum"""
    xi=346. if vorn else 474.;R=330.;w=np.radians(np.linspace(-22,206,27));pr=np.stack([864+R*np.cos(w),290+R*np.sin(w)],1);pr[:,0]=np.minimum(pr[:,0],1170);xs=np.linspace(xi+22,684,9);ra=np.linspace(0,np.pi/2,4);Q=[]
    ring=[(xi,120.),(xi,220.)]+[(xi+22*(1-math.sin(t)),R-22*(1-math.cos(t))) for t in(0,)]
    zeilen=[(xi,.02),(xi,.45),(xi,.80)]+[(xi+22*(1-math.cos(t)),(R-22+22*math.sin(t))/R) for t in ra]+[(x,1.) for x in xs[1:]]
    for x,k in zeilen:Q.append(np.stack([np.full(len(w),x),864+(pr[:,0]-864)*k,290+(pr[:,1]-290)*k],1))
    g=grid(np.stack(Q,1));q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);v=V3([620,864,290])-c
    g=g if np.sum(n*v)>0 else g.flip();ok=_innerhalb(g.V,4.)[g.T].all(1)|(g.V[g.T][:,:,0].max(1)<420);g=Geo(g.V,g.T[ok]);return g if vorn else g.xf(S=(1,-1,1))
def _radhaus_deckel():
    """hinteres Radhaus von innen gesehen (rechts): Kasten mit gerundeter Kante"""
    w=np.radians(np.linspace(0,200,25));R=348.;Q=[]
    for x,k in((456,.02),(456,.86),(461,.95),(474,.99),(492,1.),(540,1.),(700,1.)):
        q=np.stack([np.full(25,x*1.),-864+R*k*np.cos(w),290+R*k*np.sin(w)],1);q[:,1]=np.maximum(q[:,1],-990);q[:,0]=np.minimum(q[:,0],np.maximum(_kx(q[:,1],q[:,2])-24,456));Q.append(q)
    g=_dreh(grid(np.stack(Q,1)),lambda c:c-V3([560,-864,290.]));return g
def _bruestung():
    """Leiste hinten herum von Tür zu Tür: schließt zwischen Seitenwand, Ablage und Fensterrahmen"""
    s=np.linspace(float(A.SY(507)),A._Sh,9);W=np.stack([A._w(q)*[1,-1,1] for q in s]);R=np.asarray(A.G(*V3(A.K_RU).T))[2:];U=np.concatenate([W,R]);U=np.concatenate([U,U[::-1][1:]*[-1,1,1]]);U=resample(U,61);m=V3([0,-420,0]);d=(m-U)*[1,1,0];d/=np.linalg.norm(d,axis=1,keepdims=True)
    # hinten liegt der Blechabsatz unter der Heckscheibe höher als die Ablage: dort läuft die Leiste als Stufe darüber hinweg
    h=np.clip((-U[:,1]-740)/110,0,1)[:,None];tz=lambda z:np.concatenate([U[:,:2]*0,z],1);ab=[U+d*(38+12*h)+tz(-84+58*h),U+d*(38.5+78*h)+tz(-85+42*h),U+d*(39+82*h)+tz(-86-24*h)]
    k=V3(A.karte(U));mi=k*(1-15/np.linalg.norm(k,axis=1,keepdims=True));O=V3(A.G(*mi.T,-29.));Q=np.stack([O,(O+U+d*31)/2+[0,0,0],U+d*36+[0,0,-10],*ab],1);return _dreh(grid(Q),[0,-420,900])
def _fussraum(s=1):
    """Verkleidung der vorderen Radhäuser im Fußraum (rechts)"""
    k=lambda y:np.where(y<508,600.,x_aus(500)-36)
    def f(x,y,z):
        pr=[(436,250),(446,360),(478,560),(520,800),(520,842),(940,842),(940,250)];d=smax(s_poly(y,z,pr),np.interp(z,[270,600,680,800],[334,340,352,372])-x,46);return smax(d,x-k(y),4)
    g=sdf_geo(f,(326,430,262),(660,900,838),8.,tris=2100)
    # die Rückseite des Blocks lag im Radhaus: dort steckte beim Lenken das Rad drin
    m=(np.hypot(g.V[:,1]-864,g.V[:,2]-290)<333)&(g.V[:,0]>344.5);k=~m[g.T].any(1);return Geo(g.V,g.T[k],None if g.UV is None else g.UV[k],None if g.N is None else g.N[k])
def _boden():
    """Innenboden, schräge Stirnwand, Matten mit hellem Rand, Einstiegsleisten, Heckfach mit Ablagebalken"""
    p=P();xs=np.linspace(-352,352,9)
    fl=lambda Q,m,ziel:(lambda g:p.add(g if np.sum(np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])*V3(ziel,float))>0 else g.flip(),m))(grid(np.stack(Q,1)))
    fl([np.stack([np.linspace(-604,604,13),np.full(13,y),np.full(13,274.)],1) for y in np.linspace(-770,470,12)],TIEF,(0,0,1))
    fl([np.stack([xs,np.full(9,y),np.full(9,z)],1) for y,z in((440,274),(630,274),(668,281),(700,304),(748,400),(792,560),(806,700),(806,840))],TIEF,(0,-1,.4))
    for s in(1,-1):
        o=fillet([(498,-52),(498,398),(478,420),(336,434),(326,452),(326,644),(12,644),(12,-52)],[20,22,20,16,16,26,26,20],14,True)*[s,1];o=ccw(o);p.add(platte(o,274.5,279.5,1.6,1,(),70.),TIEF);L=[q for q in resample(fillet([(500,120),(500,399),(479,422),(337,436),(328,453),(328,646),(12,646)],[0,22,20,16,16,26,0],12),44)];p.add(tube([(x*s,y,278.6) for x,y in L],1.7,5,caps='flat'),NAHTF)
        for i in range(9):p.add(leiste(250,4,(s*170,470+i*17),279,281.4),TIEF)
        p.add(ext(ccw(rrect(66,1044,10,c=(s*618,0))),262,308,5.,k=2),PL)
        for i in range(5):p.add(leiste(5,700,(s*(604+i*9),0),307,309.2),TIEF)
    # Heckfach: Stirnseite, Boden, Rückwand, Ablagebalken oben
    n=13;x=np.linspace(-476,476,n);fl([np.stack([x,np.full(n,y),np.full(n,z)],1) for y,z in((-768,270),(-768,508),(-771,517),(-780,520),(-900,520),(-945,522),(-958,532),(-962,560),(-974,900))],TIEF,(0,.5,1))
    xb=np.linspace(-1,1,n);fl([np.stack([xb*(_kx(y,z)-27),np.full(n,y),np.full(n,z)],1) for y,z in((-966,612),(-975,900))],TIEF,(0,1,0))
    pr=ccw(fillet([(-866,842),(-858,858),(-856,890),(-868,906),(-900,910),(-1000,914),(-1000,838),(-900,834)],[8,8,14,12,0,0,0,10],8,True));w=np.linspace(-1,1,13)
    bb=_kx(pr[:,0],pr[:,1])-34;Q=np.stack([np.c_[t*bb,pr] for t in w]);g=grid(Q,False,True);nn=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1)-[0,-930,874];p.add(g if np.sum(nn[:,1:]*c[:,1:])>0 else g.flip(),PL)
    for i in range(4):p.add(leiste(300,5,(0,-800-i*32),519.6,522.4),TIEF)
    return p
def _gurt(s,dy=0.):
    """Dreipunktgurt: Umlenker an der Säule, Band nach unten, Endbeschlag am Boden"""
    p=P();a=V3([s*546,-566,1136]);M=achse((-s,.25,0));p.add(ext(rrect(62,26,9,30),-9,0,2.,k=1).xf(M,a),'schwarz');p.add(ext(rrect(54,8,3),0,2.,.8,k=1,bot=False).xf(M,a+M@V3([0,-3,0])),'stahl');b=[a+[-s*5,4,-4],(s*553,-566,1080),(s*566,-566,900),(s*588,-560,640),(s*592,-556,400),(s*592,-552,306)];p.add(sweep(spline(b,10),rrect(2.2,47,.9,90),up=(0,1,0)),'gummi')
    c=[a+[-s*9,8,-2],(s*540,-552,1040),(s*556,-548,800),(s*566,-540,520),(s*560,-520,420),(s*545,-500,330)];p.add(sweep(spline(c,10),rrect(2.2,47,.9,90),up=(0,1,0)),'gummi');p.add(ext(rrect(52,74,8,30),-5,5,2.,k=1).xf(achse((-s,0,0)),(s*564,-541,560)),'schwarz');p.add(ext(rrect(40,14,3),4.6,6.4,.6,k=1,bot=False).xf(achse((-s,0,0)),(s*564,-541,540)),'stahl')
    p.add(ext(rrect(80,96,12,30),-24,0,5.,k=1).xf(achse((-s,0,0)),(s*584,-556,322)),PL);return p
def _fensterbank():
    """gestufte Fensterbank unter den vorderen Eckfenstern"""
    p=P();y=np.linspace(516,770,5)
    for i,(z,e) in enumerate(((966,26),(980,22),(994,20))):x=A.x_glas(y,np.maximum(z,985.))-e;p.add(sweep(np.stack([x-i*1.,y,np.full(5,z*1.)],1),rrect(10,9,2.6,45),up=(0,0,1)),PL)
    return p.both()
def _radhaus_frei(p):
    """nichts vom Innenraum darf im Radhaus liegen, dort dreht, lenkt und federt das Rad (die Halbrohre selbst liegen auf Radius 330)"""
    r=[]
    for g,m,b in p.it:
        a=np.abs(g.V);y,z=a[:,1]-864,g.V[:,2]-290;d=np.hypot(y,z);hin=g.V[:,1]<0;drin=(d<325)&(a[:,0]>np.where(hin,478,356))
        if m==PL and (drin&hin).any():                         # Seitenwand hinten: Ecken auf das Halbrohr hinausschieben, sonst klafft dort ein Loch
            k=drin&hin&(d>200);V=g.V.copy();f=331/d[k];V[k,1]=-(864+y[k]*f);V[k,2]=290+z[k]*f;g=Geo(V,g.T,g.UV,g.N);drin&=~k
        weg=drin[g.T].all(1)|(g.V[g.T][:,:,1]<-989.5).all(1)&(a[g.T][:,:,0]>450).all(1)&(d[g.T]<349).all(1);r.append((g if not weg.any() else Geo(g.V,g.T[~weg],None if g.UV is None else g.UV[~weg],None if g.N is None else g.N[~weg]),m,b))
    return P(*[z for z in r if len(z[0].T)])
def _einziehen(p,rand=5.):
    """Innenteile, die durch Dach oder Scheiben nach außen stechen würden, bis rand mm unter die Außenhaut schieben (die Haut ist konvex, also bleiben auch die Dreiecke dazwischen drin)"""
    for g,_,_ in p.it:
        V=g.V;i=np.flatnonzero((V[:,2]>992)&(np.linalg.norm(V-A.C0,axis=1)>1));q=V[i]
        for _ in range(4):
            f=A.F(q)+rand;k=f>0
            if not k.any():break
            n=np.stack([A.F(q[k]+e)-A.F(q[k]-e) for e in np.eye(3)],1);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;q[k]-=n*(f[k]*1.05)[:,None]
        V[i]=q
    return p
def innenraum():
    B1=P((_brett(STAND),PL,None));p=B1+_einsaetze()+_anzeige_gehaeuse()+_schalterblock()+_haken()+_kleinteile(STAND)+_mittelkasten()+_hebelbock()+_boden()+_himmel(STAND+HIMMEL_Q)+laibung()+laibung().mir()+_gurt(1)+_gurt(-1)+_fensterbank()
    p.add(_bruestung(),PL);w=_seitenwand(STAND);f=_fussraum()
    for g,m in((w,PL),(f,TIEF),(radhaus(True),TIEF),(radhaus(False),TIEF),(_radhaus_deckel(),TIEF)):p.add(g,m);p.add(g.mir(),m)
    return _radhaus_frei(_einziehen(p))
# ================================================================ Unterboden, Akku, Motor, Federung (g = nach Maßblatt geschätzt, von außen kaum zu sehen)
def _feder(a,b,R,r,win,per=9,n=4):
    """einfache Schraubenfeder mit wenig Dreiecken"""
    a,b=V3(a),V3(b);M=aim(b-a);t=np.linspace(0,1,int(win*per)+1);w=t*win*2*np.pi;return tube(np.stack([R*np.cos(w),R*np.sin(w),t*np.linalg.norm(b-a)],1)@M.T+a,r,n,caps='flat')
def _rohr(q,r,n=10,fil=26,m='schwarz'):p=P();p.add(tube([V3(k) for k in q],r,n,fil=fil,step=45,caps='flat'),m);return p
def _kasten(x0,x1,y0,y1,z0,z1,r=8.,b=3.,m='schwarz'):p=P();o=V3([(x0,y0),(x1,y0),(x1,y1),(x0,y1)]) if r<9 else rrect(x1-x0,y1-y0,r,45,((x0+x1)/2,(y0+y1)/2));p.add(MK_ext(o,z0,z1,b,(),1),m);return p
def unterboden():
    p=P();h=[(0,1128),(318,1128),(338,1100),(338,560),(372,520),(604,520),(604,-520),(500,-520),(462,-566),(462,-1100),(430,-1128),(0,-1128)];o=ccw(np.concatenate([V3(h),(V3(h)*[-1,1])[::-1][1:-1]]));p.add(ext(o,188,204,4.,k=1),TIEF)
    for s in(1,-1):
        p+=_kasten(*sorted((s*282,s*326)),-1090,1090,170,192);p+=_kasten(*sorted((s*560,s*600)),-500,500,176,192)
        for i in range(5):p+=_kasten(*sorted((s*346,s*540)),-430+i*200,-418+i*200,183,190,5,2,TIEF)                         # Sicken
    for y in(-1040,-560,470,1040):p+=_kasten(-282,282,y-20,y+20,172,192)
    # Akku: flacher Kasten zwischen den Längsträgern unter den Sitzen, mit Rippen, Haltern und Hochvoltkabel nach vorn
    p+=_kasten(-262,262,-500,60,160,192,22,6,'alu')
    for i in range(9):p+=_kasten(-236,236,-466+i*61,-454+i*61,155.5,161,4,1.6,'alu')
    for s in(1,-1):
        for y in(-430,-220,-10):p+=_kasten(*sorted((s*256,s*300)),y-18,y+18,164,171,5,1.5,'stahl');p.add(ext(circle(7,6,(s*286,y)),158,164,0),'stahl')
    p+=_kasten(-56,56,54,92,164,190,6,3,'schwarz');p+=_rohr([(-26,88,178),(-26,300,176),(-60,470,166),(-60,640,176),(-40,760,226)],9,8,40,HV)+_rohr([(26,88,178),(26,300,176),(-10,470,166),(-10,640,176),(-10,760,226)],9,8,40,HV)
    # Elektromotor quer vor der Vorderachse, Getriebe, Halbwellen mit Faltenbälgen
    q=P();q.add(lathe([(30,-150),(84,-150),(85,-146),(85,40),(92,44),(92,58),(40,58)],20,3.),'motor')
    for i in range(6):q.add(rev([(85,-128+i*28),(89.5,-127+i*28),(89.5,-121+i*28),(85,-120+i*28)],20),'motor')
    p+=onx(q,(-40,930,258));g=ext(ccw(fillet([(1035,190),(1035,320),(980,356),(880,352),(800,310),(800,215),(850,176),(980,172)],[30,30,40,40,30,30,30,40],15,True)),16,88,7.,k=2);p.add(g.xf(np.array([[0,0,1.],[1,0,0],[0,1,0]])),'motor')
    p+=_kasten(-150,-20,850,1010,344,410,10,4,'alu')
    for i in range(6):p+=_kasten(-142,-28,862+i*26,872+i*26,409,424,3,1,'alu')                                           # Steuergerät mit Kühlrippen
    for s,a in((1,88),(-1,-190)):
        p+=_rohr([(a,864,RZ),(s*548,864,RZ)],12,10,0,'stahl');k=lambda x0,x1:P((rev([(14,0)]+[v for i in range(4) for v in((40-i*5,8+i*12),(31-i*5,14+i*12))]+[(14,60)],10),'gummi',None)).xf(AX if x1>x0 else aim((-1,0,0)),(x0,864,RZ));p+=k(a+s*2,a+s*60);p+=k(s*548,s*480)
        # Vorn: Federbein oben fest, Querlenker, Lenkstange; hinten: Feder und Dämpferrohr
        o=V3([s*436,850,628]);u=V3([s*492,864,344]);d=unit(o-u);p.add(_feder(u+d*92,o-d*12,40,5.6,5.2),'schwarz');p+=_rohr([u+d*120,o],9,10,0,'stahl');p.add(lathe([(0,0),(50,0),(52,4),(50,9),(24,18),(0,18)],14,1.5).xf(aim(d),o-d*12),'schwarz')
        for y in(990,770):p+=_rohr([(s*300,y,206),(s*420,(y+864)/2+8*np.sign(y-864),200),(s*536,864+6*np.sign(y-864),200)],11,8,60)
        p+=_rohr([(s*300,748,262),(s*520,752,262)],7,8,0,'stahl')
        o=V3([s*446,-842,566]);u=V3([s*452,-836,312]);p.add(_feder(u+[0,0,14],o-[0,0,6],44,6.2,5.5),'schwarz');p.add(lathe([(0,0),(52,0),(54,4),(52,9),(0,12)],14,1.5).xf(t=o-[0,0,6]),'schwarz');p+=_rohr([(s*446,-930,320),(s*442,-940,560)],16,12,0)
    p+=_rohr([(-300,748,262),(300,748,262)],17,12,0,'alu')+_rohr([(-440,-660,254),(440,-660,254)],21,12,0)               # Lenkgetriebe, Verbundlenkerachse
    return p
def feder(k):
    """mitfederndes Teil: vorn Dämpferrohr und Achsträger, hinten Längslenker mit Nabenträger"""
    s,v=RADK[k];p=P()
    if v>0:
        o=V3([s*436,850,628]);u=V3([s*492,864,344]);d=unit(o-u);p+=_rohr([u-d*30,u+d*150],21,14,0);p.add(lathe([(0,0),(44,0),(48,5),(48,8),(22,12),(0,12)],20,1.5).xf(aim(d),u+d*84),'schwarz')
        p.add(ext(ccw(fillet([(-34,-78),(34,-78),(44,-10),(30,70),(-30,70),(-44,-10)],[12,12,20,10,10,20],20,True)),-16,14,4.,k=2).xf(AX if s>0 else aim((-1,0,0)),(s*534,RY,RZ)),'grauguss');return p
    p+=_rohr([(s*400,-500,256),(s*446,-640,250),(s*470,-790,252),(s*478,-868,262)],24,12,70);p.add(ext(rrect(120,108,20,c=(0,0)),-9,9,2.5,k=1).xf(AX if s>0 else aim((-1,0,0)),(s*508,-RY,RZ)),'grauguss')
    p+=_kasten(*sorted((s*400,s*504)),-892,-790,296,312,20,3);p.add(rev([(34,-26),(36,-24),(36,24),(34,26),(14,26),(14,-26)],16,closed_prof=True).xf(AX,(s*400,-500,256)),'gummi');return p
def rad_felge(k):s,v=RADK[k];return onx(stahlrad()+blende(),radort(k),s)          # Kreuz steht in Ruhe senkrecht wie auf den Fotos
def rad_reifen(k):s,v=RADK[k];return onx(reifen(),radort(k),s)
# ================================================================ Knoten für auto_rocks.py
def _an(B,name,eltern,f,o=None):
    """Geometrie an einen vorhandenen Grundknoten hängen (und ihn an seine gemessene Drehachse setzen) oder neuen Knoten anlegen"""
    n=next((q for q in B.N if q.name==name),None)
    if n is None:return B.node(name,eltern,f,(0,0,0) if o is None else o)
    if o is not None:n.o=np.asarray(o,float)
    if f is not None and B.an(name):n.add(f())
    return n
HB_O=(0,-198,500)
def knoten(B):
    _an(B,'innenraum','rahmen',innenraum);_an(B,'tacho','innenraum',anzeige,TACHO_O);_an(B,'sitzbank__stock','rahmen',sitze);_an(B,'unterboden','rahmen',unterboden)
    _an(B,'lenkrad','rahmen',None,LR_O);R=next((q.R for q in B.N if q.name=='lenkrad'),None);n=_an(B,'lenkrad__stock','lenkrad',lenkrad,LR_O)
    if n is not None and R is not None:n.R=R
    _an(B,'handbremse','rahmen',handbremse,HB_O);_an(B,'pedal_bremse','rahmen',pedal_bremse,PB);_an(B,'pedal_gas','rahmen',pedal_gas,PG)
    for s,q in((-1,'l'),(1,'r')):_an(B,'tuer_innen_'+q,'tuer_'+q,lambda s=s:tuer_innen(s),(s*665,s*505,640))
    for k in RADK:
        o=radort(k);s,v=RADK[k];_an(B,'feder_'+k,'rahmen',lambda k=k:feder(k),o);w=('steer_' if v>0 else 'feder_')+k
        if v>0:_an(B,'steer_'+k,'feder_'+k,None,o);_an(B,'sattel__stock__'+k,'steer_'+k,lambda s=s,o=o:onx(sattel(),o,s),o)
        _an(B,'wheel_'+k,w,None,o);_an(B,'felgen__stock__'+k,'wheel_'+k,lambda k=k:rad_felge(k),o);_an(B,'reifen__stock__'+k,'wheel_'+k,lambda k=k:rad_reifen(k),o)
        _an(B,'bremsen__stock__'+k,'wheel_'+k,lambda s=s,v=v,o=o:onx(bremsscheibe() if v>0 else trommel(),o,s),o)
def marker():
    h=lambda x:tuple(LR_O+LR@V3([x,46,0]));m={'speedo':('innenraum',tuple(TACHO_O),tuple(-TACHO_R[:,2]),tuple(TACHO_R[:,1])),'ik_hand_l':('lenkrad',h(-178)),'ik_hand_r':('lenkrad',h(178)),'ik_fuss_l':('rahmen',(-296,470,300)),'ik_fuss_r':('rahmen',(-88,500,318)),'anb_musik':('rahmen',(0,-866,520))}
    return m
def _radfelder(z=78.):
    """die vier hellen Felder der Radblende als flache Vielecke (nur ferne Stufe)"""
    from shapely.geometry import MultiPoint
    W=np.concatenate([g.V[:,:2] for g,m,_ in blende().it if m=='felge']);o=[]
    for i in range(4):
        a=np.deg2rad(45+90*i);k=(W@[np.cos(a),np.sin(a)]>0)&(np.abs(W@[-np.sin(a),np.cos(a)])<W@[np.cos(a),np.sin(a)]*.98)
        c=np.asarray(MultiPoint(W[k]).convex_hull.simplify(2.).exterior.coords)[:-1];c=c if ccw_flaeche(c)>0 else c[::-1];n=len(c)
        o.append(Geo(np.c_[c,np.full(n,z)],np.array([[0,j,j+1] for j in range(1,n-1)])))
    return o
def ccw_flaeche(c):return float(np.sum(c[:,0]*np.roll(c[:,1],-1)-np.roll(c[:,0],-1)*c[:,1]))
def fern():
    """einfache Fassung für die ferne Stufe: Räder, Sitze, Brett, Lenkrad"""
    p=P()
    for k in RADK:
        s,v=RADK[k];q=P((_drehrichtig(rev([(190,-60),(212,-74),(262,-72),(277,-50),(277,50),(262,72),(212,74),(190,66)],-20)),'reifen',None));q.add(_dreh(rev([(190,64),(120,70),(0,74)],-20),lambda c:np.tile([0,0,1.],(len(c),1))),'schwarz')
        w=np.linspace(0,2*np.pi,21)[:-1];q.add(Geo(np.stack([192*np.cos(w),192*np.sin(w),0*w-58],1),np.array([[0,j+1,j] for j in range(1,19)])),'schwarz')   # innen zu, sonst sieht man durchs Rad
        for f in _radfelder():q.add(f,'felge')                                    # helle Felder zwischen dem schwarzen Kreuz, sonst springt das Rad beim Umschalten
        p+=onx(q,radort(k),s)
        o=radort(k);w=np.linspace(0,np.pi,13);c=np.stack([0*w,o[1]+326*np.cos(w),290+326*np.sin(w)],1);c=np.concatenate([c[:1]-[0,0,90],c,c[-1:]-[0,0,90]]);n=len(c)   # Radhaus: Halbrohr und Innenwand, sonst sieht man über dem Rad hindurch
        b=np.interp((np.abs(c[:,1])-864)/326,[-1,.26,.5,.707,.866,.966,1],[676,682,653,622,598,566,526]);V=np.concatenate([c+[s*430,0,0],c+np.stack([s*b,0*b,0*b],1),[[s*430,o[1],290]]]);T=[q for i in range(n-1) for q in([i,i+1,n+i+1],[i,n+i+1,n+i])]+[[2*n,i+1,i] for i in range(n-1)];T=np.array(T);T=T[:,::-1] if s<0 else T
        z=np.cross(V[T[:,1]]-V[T[:,0]],V[T[:,2]]-V[T[:,0]]);m=V[T].mean(1);T=np.where((np.sum(z*(V3([s*573,o[1],290])-m),1)>0)[:,None],T,T[:,::-1]);p.add(Geo(V,T),TIEF)
    for L in(SITZ_L,SITZ_R):
        p.add(ext(rrect(360,440,40,45,(L[0],-300+L[1])),380,560,20,k=1),'sitz');g=ext(rrect(330,620,60,45,(0,790)),0,70,16,k=1).xf(np.array([[1,0,0],[0,0,-1.],[0,1,0]]),(L[0],-500+L[1],0));p.add(g.xf(rotm((1,0,0),9),(0,130,60)),'sitz');p.add(ext(rrect(170,200,30,45,(0,1170)),0,60,14,k=1).xf(np.array([[1,0,0],[0,0,-1.],[0,1,0]]),(L[0],-640+L[1],0)),'sitz')
    pr=ccw(V3([(470,940),(470,800),(800,780),(920,960),(880,985),(560,960)]));x=np.linspace(-560,560,3);R=np.stack([V3([0,1,0]),V3([0,0,1]),V3([1,0,0])],1);p.add(ext(pr,-560,560,0).xf(R),PL)
    p.add(tube([LR_O+LR@V3([184*math.cos(a),184*math.sin(a),0]) for a in np.linspace(0,2*np.pi,17)],16,5,caps=None),'gummi');p.add(ext(rrect(200,60,20,45),-10,20,4,k=1).xf(LR,LR_O),PL);p.add(ext(rrect(1240,1540,30,45,(0,-160)),262,274,0),TIEF);return p
