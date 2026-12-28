#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech: Technik. Rahmen, Kühler und Grill, Trittbrett-Unterbau, Triebsatz (Variodeckel mit Kickstarter links, Wasserpumpendeckel rechts), Luftfilterkasten,
Rennauspuff mit Endtopf rechts, Innenkotflügel, Federbein, Hauptständer, Kabel, Soziusrasten. Maße in mm (x rechts, y vorn, z oben), aus den Fotos zurückgerechnet.
moped_jet.py holt sich die Blöcke über ihre Namen; eigene Knoten legt knoten(B) an."""
from moped_jet_rad import *
from moped_jet_rad import _vol
from moped_auspuff import Bahn,rohr,naht,schelle,blech
YZ=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)                              # Umriss (y,z) -> Dicke entlang x
LI=V3([-1.,1,1])
def pl(o,x0,x1,m='schwarz',bev=1.2,r=0,h=(),k=2,b=None):
    """Platte aus einem (y,z)-Umriss zwischen x0 und x1; links: x0 > x1 angeben ist nicht nötig, mir() benutzen"""
    o=ccw(V3(o,float));o=fillet(o,r,18,True) if np.any(r) else o;return P((platte(o,x0,x1,bev,k,h,14.,True).xf(YZ),m,b))
def sb(x,y,z,d=8,typ='hex',s=1,**k):return bolt(d,typ=typ,**k).xf(aim((s,0,0)),(x,y,z))
def beide(p):return p+p.mir()
def nur(f,lo,hi,h,t,m,b=None,**k):return P((sdf_geo(f,lo,hi,h,tris=t,**k),m,b))
GUSS=dict(b=None,abrieb=.15)
# ================================================================ Rahmen
PST=V3([163,-180,468.])
def rahmen():
    """Lenkkopf, zwei Holme durchs Trittbrett, Aufstieg zum Schwingenlager, Heckrahmen; alles schwarz lackiert"""
    p=P();a,b=V3([0,410,640.]),V3([0,279,900.]);d=unit(b-a);p.add(tube([a,b],25,14),'schwarz')
    for q in(a,b):p.add(rev(fillet([(16,-7),(28.5,-7),(28.5,7),(16,7)],1.5,30),30).xf(aim(d),q),'schwarz')
    H=[V3([22,352,752]),V3([46,322,640]),V3([64,300,470]),V3([84,266,322]),V3([96,170,278]),V3([98,0,284]),V3([98,-130,296]),V3([98,-186,340]),V3([96,-190,480]),V3([95,-190,560])]
    p.add(tube(H,16,8,fil=[0,60,60,70,60,40,40,40,40,0]),'schwarz');h=[V3([95,-176,548]),V3([95,-300,617]),V3([95,-430,690]),V3([60,-740,790])];p.add(tube(h,13,8,fil=[0,60,90,0]),'schwarz')
    s=[V3([97,-186,452]),V3([96,-262,470]),V3([95,-400,520]),V3([95,-420,684])]
    q=P();q.it=p.it[3:];p+=q.mir()
    for y,z,x in((300,470,64),(170,278,96),(-130,296,98),(-190,540,95),(-430,690,95),(-640,756,72)):p.add(tube([(-x,y,z),(x,y,z)],11,10),'schwarz')
    p.add(tube([V3([0,352,752]),V3([0,334,600]),V3([0,310,480])],14,10,fil=60),'schwarz')
    # Schwingenlager: Querrohr und Stopfen außen im schwarzen Rahmendeckel (Punkt 48)
    p.add(tube([(-148,-180,468),(148,-180,468)],20,22),'schwarz')
    q=P((rev(fillet([(21,-26),(21,-3),(19.5,-1),(17.5,-1),(17,-3),(13.5,-3),(13,-1.6),(9,-1.2),(0,-.8)],.5,60),30).xf(AX,PST),'plastik',None))
    for i in range(6):a=rad(i*60+30);q.add(ext(circle(1.9,10,(10.8*math.cos(a),10.8*math.sin(a))),-3,-.6,.3,k=1).xf(AX,PST),'gummi')
    p+=q+q.mir();return p
# ================================================================ Kühler, Grill, Wand hinter dem Vorderrad
def _wand(t):return np.interp(t,[196,214,230,330,460,520,640],[318,330,338,356,375,352,326])
def kuehler():
    """neun schräg gestellte Querlamellen, darunter glatte Fläche, darüber die Innenwand bis unter den Schnabel; Kühler dahinter"""
    p=P();z=np.array([207,216,230,250,280,310,322.]);x=np.linspace(-1,1,25);wx=lambda t:np.interp(t,[198,220,235,250,280,310,325,340,370,400,430,470,560,640],[38,49,57,66,82,104,121,137,151,160,165,170,160,150]);ka=lambda t:np.interp(t,[198,220,250,310,340,370,400,430,460,520,640],[-14,-16,-16,-24,-26,-20,-8,4,13,16,16])                 # Rand: folgt der Innenseite der weißen Schale
    def gitter(zz,vor=0.):
        Q=np.empty((len(zz),len(x),3))
        for i,t in enumerate(zz):b=wx(t);Q[i]=np.stack([x*b,_wand(t)+vor+ka(t)*np.abs(x)**5,np.full(len(x),t)],1)
        return Q
    for zz,m in((np.concatenate([z,[326.]]),'plastik'),(np.array([512,515,522,545,580,612,640.]),'plastik')):
        p.add(voll(schale(gitter(zz),3.)),m)
    for i in range(12):                                                        # Lamellen: Fläche nach vorn unten geneigt
        t=332+i*16.;b=wx(t)-1;xs=np.linspace(-b,b,15);y=_wand(t)+ka(t)*np.abs(xs/b)**5;o=V3([(-13,-5.6),(2.2,3.6),(3.6,2.8),(3.2,1.2),(-12,-8)]);R=[np.stack([np.full(len(o),a),c+o[:,0],t+o[:,1]],1) for a,c in zip(xs,y)];p.add(voll(loft(R)),'plastik')
    for s in(1,-1):                                                            # seitliche Stege des Grills
        for a in(.36,.72):zs=np.linspace(324,514,10);p.add(tube([V3([s*a*wx(t),_wand(t)+ka(t)*a**5-8,t]) for t in zs],4,8),'plastik')
    # Rückwand hinter dem Kühler: schließt den Blick vom Trittbrett nach vorn durch den Grill
    zz=np.array([300,322,350,385,420,455,490,540.]);xx=np.linspace(-1,1,9);p.add(voll(schale(np.stack([np.stack([xx*(wx(t)-9),_wand(t)-64+ka(t)*np.abs(xx)**5*.5,np.full(9,t)],1) for t in zz]),3.)),'plastik')
    c=V3([0,330,398]);d=unit(V3([0,19,130]));n=unit(np.cross([1.,0,0],d));M=np.stack([V3([1.,0,0]),d,np.cross([1.,0,0],d)],1)
    p.add(ext(rrect(206,150,4),-15,15,1.5,k=1).xf(M,c),'gummi')
    for s in(1,-1):p.add(ext(rrect(26,156,8),-20,20,3,k=2).xf(M,c+[s*108,0,2]),'plastik')
    # Hupe rechts hinter der Gabel, sichtbar zwischen den Rohren
    p.add(rev(fillet([(0,-14),(20,-14),(31,-6),(31,3),(27,6),(20,4),(8,9),(0,9)],2,30),30).xf(aim((0,.94,-.34)),V3([42,352,572])),'schwarz');p.add(ext(rrect(16,34,4),-2,2,.8,k=1).xf(aim((0,1,0)),V3([42,338,598])),'stahl');return p
# ================================================================ Trittbrett
TY=[-205,-126,-15,86,150,187,230];TZ=[400,385,367,341,324,320,323]
def trittbrett():
    """schwarze Bodenwanne zwischen den weißen Schalen; Trittfläche und Boden darüber macht moped_jet_hinten, hinter y -60 steht der Zylinder"""
    p=P()
    yy=np.linspace(-58,330,11);R=[]
    for a in yy:t=(a+246)/576;b=float(np.interp(a,[80,120,160,200,230,260,290,320,335],[146,139,130,117,105,91,77,65,60]));h=236+10*max(0,(t-.8)/.2);R.append(np.array([[-b,a,h+22],[-b+10,a,h+3],[-b+20,a,h],[b-20,a,h],[b-10,a,h+3],[b,a,h+22],[b-3,a,h+22],[b-13,a,h+6],[b-21,a,h+3],[-b+21,a,h+3],[-b+13,a,h+6],[-b+3,a,h+22]]))
    g=voll(loft(R,caps=(False,True)));p.add(g,'plastik');e=np.stack([R[0][:6],R[0][11:5:-1]])-[0,.4,0];e=grid(e);p.add(e if np.cross(e.V[e.T[:,1]]-e.V[e.T[:,0]],e.V[e.T[:,2]]-e.V[e.T[:,0]])[:,1].sum()<0 else e.flip(),'plastik');q=pl([(-140,430),(52,430),(52,528),(-140,528)],68.5,71.5,'plastik',.6,r=[6,6,6,6],k=1);p+=q;p+=q.mir()   # Tunnel innen geschlossen: hinter dem Fenster der Seitenwand kein Durchblick
    return p
# ================================================================ Halter der Soziusrasten (Alu-Guss, sitzt am Rahmen)
SH=[(-217,450),(-226,436),(-238,429),(-296,423),(-322,432),(-352,464),(-352,480),(-330,503),(-312,511),(-240,508),(-232,500)]
SG=V3([171,-326,474.])                                                            # Gelenk der Raste
def rahmenguss():
    """drei Schrauben, Tasche für die Raste, Rippen; roh"""
    def f(x,y,z):
        o=s_poly(y,z,V3(SH));d=s_ext(o+1,x,152,161,1.6);d=smin(d,s_ext(s_poly(y,z,V3([(-300,500),(-352,482),(-352,462),(-300,446)])),x,156,181,2),3);d=smax(d,-s_box(x,y,z,(176,-330,473),(12,34,10.5),2),1.2)
        for a,b in((-242,497),(-228,446),(-318,434)):d=smin(d,s_cyl(x,y,z,(150,a,b),(165,a,b),9.6,1.2),3)
        d=smin(d,s_cap(x,y,z,(160,-242,497),(160,-296,488),4.2),4);d=smin(d,s_cap(x,y,z,(160,-228,446),(160,-300,452),4.2),4);return smax(d,-s_cyl(x,y,z,(156,-262,472),(170,-262,472),9.5,1),2)
    q=nur(f,(146,-362,416),(188,-206,520),2.3,1900,'grauguss',GUSS,kante=30)
    for a,b,m in((-242,497,'inbus'),(-228,446,'inbus'),(-318,434,'hex')):q+=sb(165,a,b,8,m)
    q.add(tube([(160,SG[1],SG[2]+12),(160,SG[1],SG[2]+12.1)],1,6),'stahl') if 0 else None;q.add(tube([(96,-250,470),(152,-250,470)],14,16),'schwarz');q.add(tube([(96,-300,455),(152,-300,455)],12,14),'schwarz');return q+q.mir()
def raste(s,aus):
    """Sozius-Raste geriffelt; aus=True ausgeklappt (quer), sonst nach hinten angelegt"""
    a=SG*[s,1,1];d=unit(V3([s*1.,-.20,.05])) if aus else unit(V3([s*.13,-.99,.20]));u=V3([0,0,1.]);M=aim(d,u);p=P();n=15;R=[]
    for i in range(n*2+1):t=20+i*2.15;k=7.3 if i%2 else 6.3;R.append((k,t))
    prof=[(0,6),(6.2,6),(6.4,18)]+R+[(7.7,86),(8.1,87.5),(8.1,95),(6.6,97.5),(0,97.5)];g=rev(prof,14).xf(M@np.diag([.92,1.08,1.]),a);p.add(g,'gefraest',dict(b=None,abrieb=.1))
    p.add(ext(fillet([(-9,-10),(9,-10),(8.4,16),(-8.4,16)],[5,5,3,3],20,True),-7,7,1.4,k=1).xf(M@aim((0,1,0),(0,0,1)),a+d*2),'gefraest');p.add(tube([a+V3([0,0,-13]),a+V3([0,0,13])],3.6,12),'stahl');return p
# ================================================================ Triebsatz
VD=[(-262,322),(-268,345),(-290,366),(-330,374),(-400,366),(-489,348),(-599,333),(-660,322),(-704,296),(-724,262),(-722,224),(-700,188),(-662,168),(-610,164),(-561,180),(-473,200),(-371,216),(-313,224),(-280,250),(-266,284)]
KM=V3([0,-600,258.])                                                              # Kupplungsdeckel Mitte
def _vd(e=0.):return resample(spline(V3(VD),160,True)[:-1],72,True) if e==0 else inset(resample(spline(V3(VD),160,True)[:-1],72,True),e)
def _reifenraum(x,y,z):
    """negativ außerhalb des Raums, den das Hinterrad braucht (Reifen Radius 253, Breite 140, 5 mm Luft)"""
    q=np.sqrt((y+657.)**2+(z-253.)**2);return np.minimum(np.minimum(258.5-q,74.5-np.abs(x)),q-170.)
@cached
def _variodeckel(ver=7):
    """Deckel links, gebaut bei +x: Flansch, weich gerundeter Kasten, Buckel vorn mit scharfem Absatz, Rücken über dem Kickstarter, runder Kupplungsdeckel"""
    A=ccw(_vd());B=ccw(inset(A,5.5))
    def fn(x,y,z):
        a=s_poly(y,z,A);b=s_poly(y,z,B);d=s_ext(a,x,72,86,1.4);w=126-.055*np.maximum(-b,0)*0;k=s_ext(b,x,80,128,15);d=smin(d,k,2.5)
        # Buckel vorn (Kurbelwelle), endet nach hinten mit einer Kante
        e=(np.sqrt(((y+352)/62)**2+((z-298)/36)**2+((x-118)/27)**2)-1)*26;e=smax(e,-(y+362),1.4);d=smin(d,e,3.5)
        # Rücken: steigt vom Kickstarter nach hinten oben, läuft am Kupplungsdeckel aus
        zr=np.interp(-y,[372,400,440,490,548,600],[292,316,330,338,342,340]);r=smax(smax((z-zr)*.8,x-133.5,6),smax(-(y+372)-190,(y+372),6),3);r=smax(r,b+7,2);r=smax(r,206-z+.0*y,8);d=smin(d,r,6)
        # Kupplungsdeckel mit Rille
        q=np.sqrt((y-KM[1])**2+(z-KM[2])**2);d=smin(d,s_ext(q-69,x,90,133.5,3),4)
        return smax(d,_reifenraum(x,y,z),1.5)
    return sdf_geo(fn,(70,-732,156),(150,-254,384),2.7,tris=5400,kante=42)
KW=V3([-152,-392,287.])                                                           # Kickstarterwelle
def variodeckel():
    q=P((_variodeckel(),'schwarz',dict(b=None,abrieb=.12,oel=.10)))
    for y,z in((-370,379),(-587,344),(-665,328),(-445,199),(-609,160),(-530,184),(-307,222),(-284,360)):q.add(rev([(9.5,70),(9.5,86),(8.6,87),(0,87)],18).xf(AX,(0,y,z)),'schwarz');q+=sb(86.6,y,z,6,'hex')
    q.add(rev(fillet([(66.5,128),(66.5,136.4),(61,138),(60.4,136.4),(58.4,136.4),(57.8,138.4),(47,140.6),(36,142.6),(24,144),(12,144.8),(0,145)],[0,2,1.2,.4,.4,1.2,0,0,0,0,0],30),44).xf(AX,KM),'schwarz',dict(b=None,abrieb=.10,oel=.08))
    for i in range(5):a=rad(90+72*i+2);q+=sb(139.2,KM[1]+52*math.cos(a),KM[2]+52*math.sin(a),5,'inbus',washer=False)
    for i,(g,m,b) in enumerate(q.it):V=np.array(g.V,float);V[:,0]=np.where(V[:,0]>88,88+(V[:,0]-88)*1.30,V[:,0]);q.it[i]=(Geo(V,g.T,g.UV),m,b)   # Deckel steht nach Foto 2 und 6 weiter außen
    return q.mir()
@cached
def _gehaeuse(ver=4):
    """Motorgehäuse zwischen den Deckeln, Schwingenarm links am Rad vorbei, Arm nach oben zum Lager; Zylinder liegt nach vorn"""
    A=ccw(inset(_vd(),3))
    def fn(x,y,z):
        d=s_cyl(x,y,z,(-62,-343,283),(66,-343,283),82,5);d=smin(d,s_ext(s_poly(-y*-1,z,A),-x,56,74,2),6);d=smin(d,s_box(x,y,z,(-4,-300,240),(54,52,34),10),12)
        for s in(-1,1):d=smin(d,s_cap(x,y,z,(s*44,-332,360),(s*50,-300,424),17,13),12)
        d=smin(d,s_cyl(x,y,z,(-66,-306,428),(66,-306,428),15,2),5);d=smin(d,s_cyl(x,y,z,(-90,-657,253),(-58,-657,253),40,4),8);d=smin(d,s_cyl(x,y,z,(-64,-281,212),(64,-281,212),17,2),8);return smax(d,_reifenraum(x,y,z),4)
    return sdf_geo(fn,(-96,-722,158),(74,-214,448),3.6,tris=2800,kante=42)
def gehaeuse():
    p=P((_gehaeuse(),'grauguss',GUSS));e=unit((0,1,-.09));o=V3([0,-262,276]);M=aim(e,(0,0,1))
    # Zylinder und Kopf (wassergekühlt, glatter Mantel), Zündkerze; liegt unter dem Trittbrett
    p.add(rev(fillet([(0,-30),(50,-30),(50,-8),(44,-6),(44,52),(49,54),(49,64),(47,66),(47,92),(40,98),(0,98)],2,30),40).xf(M,o),'zinkguss')
    p.add(rev([(6.4,96),(10.4,97),(10.4,106),(7,107),(7,120),(9,121),(9,140),(0,142)],18).xf(M,o),'gummi')
    for s in(1,-1):p+=sb(s*67,-306,428,12,'hex',s,ueber=4)
    p.add(tube([(-60,-306,428),(-60,-230,452),(-60,-180,468)],[15,13,17],18,fil=30),'schwarz');p.add(tube([(60,-306,428),(60,-230,452),(60,-180,468)],[15,13,17],18,fil=30),'schwarz');p.add(tube([(-70,-180,468),(70,-180,468)],24,24),'schwarz')
    p.add(rev(fillet([(0,-88),(11,-88),(11,-96),(0,-96)],.5,60),6).xf(AX,V3([0,-657,253])),'stahl') if 0 else None
    # Ansaugrohr zum Luftfilterkasten, Vergaser halb verdeckt
    p.add(tube(spline([V3([-10,-352,366]),V3([-14,-384,404]),V3([-34,-404,430]),V3([-62,-420,440])],14),21,18),'gummi');p.add(rev(fillet([(0,-22),(24,-22),(27,-16),(27,14),(24,20),(0,20)],3,30),26).xf(aim((0,-.55,.84)),V3([-10,-366,384])),'zinkguss');return p
MRX=20.                                                                           # Deckel rechts sitzt nach Foto 4 weiter außen als im Blatt
def motor_rechts():
    p=_motor_rechts().xf(t=(MRX,0,0));p.add(rev([(70,58),(78,60),(78,86)],40).xf(AX,V3([0,-318,303])),'grauguss',GUSS);return p
def _motor_rechts():
    """runder Deckel mit Wasserpumpe, zwei Schlauchstutzen, sechs Schrauben; davor läuft das Auspuffrohr"""
    O=[(-408,284),(-402,328),(-388,360),(-363,382),(-320,389),(-262,388),(-228,366),(-216,327),(-224,283),(-251,242),(-285,220),(-324,218),(-362,228),(-391,250)];A=ccw(resample(spline(V3(O),120,True)[:-1],56,True))
    def fn(x,y,z):
        a=s_poly(y,z,A);d=s_ext(a,x,60,98,7);q=np.sqrt((y+343)**2+(z-289)**2);d=smin(d,s_ext(q-70,x,70,108,3),2);d=d
        # Pumpenspirale
        d=smin(d,s_cyl(x,y,z,(100,-347,289),(130,-347,289),17,5),6);t=np.sqrt((np.sqrt((y+343)**2+(z-289)**2)-26)**2+(x-110)**2)-11.5;d=smin(d,t,5);d=smin(d,s_cap(x,y,z,(114,-338,316),(118,-292,336),13,12.4),4);d=smin(d,s_cap(x,y,z,(114,-318,284),(118,-282,302),12,11.6),4);return d
    p=nur(fn,(56,-414,208),(142,-206,396),2.6,4000,'schwarz',dict(b=None,abrieb=.12,oel=.10),kante=28)
    p.add(rev(fillet([(50.5,106.5),(50.5,110),(46.5,110),(46.5,106.5)],1.2,40),48).xf(AX,V3([0,-343,289])),'schwarz')
    for y,z in((-346,340),(-392,306),(-371,248),(-313,246),(-296,312)):p+=sb(107.6,y,z,6,'inbus',washer=False)
    for y,z in((-388,346),(-240,372),(-262,236)):p.add(rev([(9,84),(9,97),(8,98),(0,98)],16).xf(AX,(0,y,z)),'schwarz');p+=sb(98,y,z,6,'inbus',washer=False)
    for H in([V3([118,-290,337]),V3([121,-262,342]),V3([122,-220,338]),V3([115,-170,326]),V3([104,-90,322]),V3([96,40,322])],[V3([118,-284,301]),V3([121,-262,305]),V3([122,-222,300]),V3([117,-170,294]),V3([108,-90,294]),V3([102,40,296])]):
        c=spline(H,26);p.add(tube(c,11.4,12),'gummi');p.add(rev([(11.2,-4.5),(12.8,-4.5),(12.8,4.5),(11.2,4.5)],20).xf(aim(c[4]-c[2]),c[3]),'stahl')
    # schwarze Flanke dahinter mit zwei Schrauben, trägt den Auspuffhalter
    p+=pl([(-392,384),(-436,366),(-454,346),(-450,318),(-432,288),(-430,250),(-450,226),(-442,204),(-402,200),(-372,216)],78,92,'schwarz',2.,r=[6,8,8,8,16,16,8,8,8,6],k=2);p+=sb(92,-434,344,8,'hex');p+=sb(92,-432,219,8,'inbus');return p
# ================================================================ Luftfilterkasten
LK=[(-372,440),(-376,466),(-392,486),(-420,503),(-470,520),(-505,523),(-530,517),(-545,500),(-566,448),(-583,395),(-584,378),(-568,350),(-555,344),(-480,355),(-402,374),(-382,390),(-370,418)]
def _zl(y):return 437+(np.asarray(y,float)+470)*.12                                  # Trennebene, nach hinten leicht fallend
_LA=ccw(resample(spline(V3(LK),200,True)[:-1],96,True))
def _fkasten(x,y,z):
    a=s_poly(y,z,_LA);h=z-_zl(y);u=smax(smax(a+3,x-(170-.14*np.maximum(-h-30,0)),9),h+2,1.);o=smax(smax(a-1,x-(175-.13*np.maximum(h,0)),34),-h-2,1.);f=smax(smax(a-4.5,x-180,14),np.abs(h)-5.,1.6)
    return smin(smin(u,o,1.5),f,2.)
@cached
def _kasten(ver=10):
    """große matte Dose links über dem Variodeckel, gebaut bei +x"""
    return sdf_geo(lambda x,y,z:smax(_fkasten(x,y,z),76-x,.8),(70,-600,334),(192,-358,540),3.,tris=3000,kante=32)
def _haube_z(x,y):
    lo,hi=float(_zl(y))+8,545.
    for _ in range(22):
        m=(lo+hi)/2;lo,hi=(m,hi) if float(_fkasten(np.array([x]),np.array([y]),np.array([m]))[0])<0 else (lo,m)
    return lo
def luftkasten():
    q=P((_kasten(),'kasten',dict(b=None,abrieb=.1)))
    for x,y0,y1 in((104,-420,-536),(122,-424,-538),(140,-430,-538),(156,-442,-532)):
        y=np.linspace(y0,y1,9);q.add(tube(np.stack([np.full(9,x),y,[_haube_z(x,b)+.2 for b in y]],1),[.8]+[2.]*7+[.8],6,exakt=True),'kasten')
    for y in(-420,-490,-552):q+=bolt(6,10,4,typ='hex').xf(aim((0,0,1)),V3([174.,y,float(_zl(y))+4.])) if y==-490 else P()
    for y,z in((-560,352),(-392,388)):q.add(ext(rrect(16,20,4),70,76,1,k=1).xf(YZ,(0,y,z-8)),'plastik');q+=sb(76,y,z-13,6,'hex')
    q=q.mir();q.add(tube(spline([V3([-84,-436,506]),V3([-66,-404,534]),V3([-40,-366,536]),V3([-18,-334,506]),V3([-10,-322,440])],18),15,14),'gummi');return q
# ================================================================ Innenkotflügel
IK=V3([(-798,499),(-790,505),(-762,520),(-712,534),(-655,540),(-600,537),(-545,524),(-490,503),(-440,481),(-376,447)])
def innenkotfluegel():
    """schwarze Schale dicht über dem Reifen: hinten spitz, seitlich gerundete Schultern mit Knick, links Strebe zum Variodeckel, rechts Seitenwand bis zum Motor"""
    s=np.linspace(0,1,28);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(IK,axis=0),axis=1))];L/=L[-1];Y=pch(L,IK[:,0])(s);Z=pch(L,IK[:,1])(s);w=pch([0,.05,.2,.45,.75,1],[14,30,58,72,84,88])(s);h=pch([0,.05,.2,.45,.75,1],[7,14,34,56,58,54])(s)
    k=V3([(0,0),(.22,.012),(.44,.055),(.62,.13),(.76,.23),(.86,.35),(.915,.45),(.93,.475),(.945,.52),(.965,.70),(.985,.86),(1.,1.)]);T=np.stack([np.gradient(Y),np.gradient(Z)],1);T/=np.linalg.norm(T,axis=1,keepdims=True);N=np.stack([T[:,1],-T[:,0]],1);N=np.where(N[:,1:]<0,-N,N);Q=[]
    for i in range(28):
        r=[(a*w[i],Y[i]-N[i,0]*b*h[i],Z[i]-N[i,1]*b*h[i]) for a,b in k];Q.append([(-a,b,c) for a,b,c in r[:0:-1]]+r)
    p=P((voll(schale(V3(Q),2.8)),'schwarz',dict(b=None,abrieb=.1)))
    # rechte Seitenwand: füllt zwischen Schale und Motorflanke
    o=[(-650,492),(-520,478),(-410,444),(-364,424),(-362,392),(-384,376),(-436,370),(-505,398),(-585,434),(-640,462)];p+=pl(o,83,86.4,'schwarz',.8,r=[6,20,30,8,8,8,16,30,20,10],k=1)
    # linke Seitenwand hinter dem Luftfilterkasten
    p+=pl([(-650,486),(-540,470),(-520,400),(-540,346),(-596,340),(-604,430)],80,83,'schwarz',.8,r=[6,20,10,8,8,14],k=1).mir()
    # Strebe links zum Variodeckel
    def st(x,y,z):
        a=s_poly(y,z,V3([(-716,472),(-606,478),(-613,420),(-606,338),(-667,321),(-680,372),(-700,440)]));d=s_ext(a+2,x,79,86,2);return smin(smax(d,-smax(s_poly(y,z,V3([(-684,452),(-630,446),(-622,360),(-652,352)]))+3,83-x,1),1.5),1e3+0*x,.1)
    q=nur(st,(75,-744,316),(90,-598,516),2.6,1000,'schwarz',dict(b=None),kante=30);q+=sb(86,-656,332,8,'hex');p+=q.mir();return p
# ================================================================ Rennauspuff
AW=[V3([38,-96,246]),V3([44,-84,224]),V3([72,-72,209]),V3([112,-84,206]),V3([143,-118,206]),V3([152,-170,203]),V3([156,-254,196]),V3([160,-338,189]),V3([158,-403,200]),V3([160,-489,224]),V3([161,-586,262]),V3([161,-686,322]),V3([163,-756,373]),V3([165,-812,415]),V3([172,-843,446]),V3([180,-840,472]),V3([185,-806,461]),V3([186,-764,441])]
AB=Bahn(AW,glatt=9)
def _aw(i):return float(AB.weg(V3([AW[i]]))[0])
SF=_aw(7)-8                                                                        # Flansch: Rohr -> Kegel
_AR=[(0,16.5),(SF-12,16.5),(SF+4,17.5),(_aw(8),30),(_aw(9)-26,42.5),(_aw(9)+22,50.),(_aw(10)-8,52.),(_aw(10)+42,50.),(_aw(11),43.),(_aw(11)+44,33),(_aw(12)+2,25.5),(_aw(12)+34,21.5),(AB.l-30,20.5),(AB.l,20.5)]
_ap=PchipInterpolator([q[0] for q in _AR],[q[1] for q in _AR])
def ar(x):return float(_ap(np.clip(x,0,AB.l)))
ET0,ET1=V3([186,-770,443.5]),V3([190,-474,318.]);ED=unit(ET1-ET0);EL=float(np.linalg.norm(ET1-ET0))  # Endtopf hinten -> vorn
AE=[ET1+ED*2,ET1+ED*16+V3([1,0,-1]),ET1+ED*25+V3([3,2,-14]),V3([196,-456,276]),V3([197,-462,258])];AU,AD=AE[-1],unit(AE[-1]-AE[-2])
def _st(s0,s1,n,ds):s_=np.unique(np.r_[np.arange(s0,s1,ds),s1]);return tube(V3([AB.p(x) for x in s_]),[ar(x) for x in s_],n,caps='flat',exakt=True)
def wig(b,s,r,k=1.):
    """geschuppte Rundnaht, sparsam vernetzt (aus der Beta)"""
    n=max(14,min(36,int(round(2*math.pi*r/7.))))*2;a=np.arange(n+1)*2*math.pi/n;R=np.where(np.arange(n+1)%2,1.15,1.9)*k;return tube(np.stack([r*np.cos(a),r*np.sin(a),0*a],1),R,4,caps=None,exakt=True).xf(b.M(s),b.p(s))
def _wolk(lo,hi):return lambda V:np.clip(lo+(hi-lo)*(.5+.5*np.sin(V[:,0]*.055+1.3)*np.sin(V[:,1]*.041+V[:,2]*.05))+.04*np.sin(V[:,1]*.23+V[:,2]*.19),0,.9)
def _russ(lo,hi):
    f=_wolk(lo,hi);return lambda V,N=None:f(V)
def kruemmer():
    """Rohr unter dem Trittbrett: dunkler glatter Stahl, Schelle am Übergang"""
    p=P((_st(0,SF,26,16.),'bruenier',dict(b=None,oel=_russ(.10,.30))));p.add(ext(fillet([(-30,-14),(30,-14),(30,14),(-30,14)],8,20,True),-6,1,1,[circle(14,20)],k=1).xf(aim(AB.d(4),(1,0,0)),AB.p(2)),'stahl')
    p.add(rohr(AB,[(_aw(5)-6,18.6),(_aw(5)+24,18.6)],26,10,'flat'),'bruenier');p.add(wig(AB,_aw(5)+25,16.8,.8),'grauguss',dict(b=.6,oel=.3));return p
def auspuff():
    """Rohstahl-Birne in Schüssen mit Rundnähten, enger Bogen hinten, matter schwarzer Endtopf nach vorn mit zwei silbernen Bändern, blanker Stahlbogen als Auslass"""
    J=[SF,_aw(8)-4,_aw(9)-30,_aw(9)+20,_aw(10)-10,_aw(10)+40,_aw(11)-2,_aw(11)+46,_aw(12)+8];p=P();dk=dict(b=_wolk(.20,.44),oel=_russ(.42,.72))
    for i,(a,b) in enumerate(zip(J[:-1],J[1:])):p.add(_st(a-.6,b,26,20.),'grauguss',dk)
    p.add(_st(J[-1]-1,AB.l,26,8.),'grauguss',dict(b=_wolk(.62,.88),oel=_russ(.45,.72)))
    for x in J[1:]:p.add(wig(AB,x,ar(x)+.1),'grauguss',dict(b=.75,oel=.30))
    p.add(rohr(AB,[(SF-16,17.4),(SF-14,20.2),(SF+3,20.2),(SF+6,18.2)],30,8,None),'bruenier')
    # Endtopf
    M=aim(ED,(1,0,0));R=32.;pr=[(0,-1),(20,-1),(21.5,0),(27,3),(30.4,8),(R+.6,13),(R+.6,24),(R,25)]+[(R,t) for t in np.linspace(60,EL-60,5)]+[(R,EL-20),(R+.6,EL-19),(R+.6,EL-8),(R-1,EL-6)];p.add(rev(pr,48).xf(M,ET0),'kasten')
    p.add(rev([(R-1,EL-6),(R-1.4,EL-2),(R-4,EL+.6),(18,EL+1.6),(15,EL+3),(13.4,EL+3)],44).xf(M,ET0),'heiss',dict(b=.30,oel=.25))
    for t in(EL-72,EL-46):p.add(rev(fillet([(R-.4,t-6.5),(R+1.5,t-6.5),(R+1.7,t),(R+1.5,t+6.5),(R-.4,t+6.5)],.5,60),48).xf(M,ET0),'gefraest')
    for i in range(10):a=2*math.pi*i/10;c=ET0+M@V3([(R+.4)*math.cos(a),(R+.4)*math.sin(a),18.5]);p.add(rev([(2.4,0),(2.0,.9),(0,1.2)],8).xf(M@aim((math.cos(a),math.sin(a),0)),c),'schwarz')
    # weißer Schriftzug auf dem Topf, dazu ein Kästchen
    n=V3([1.,0,.34]);n=unit(n-ED*(n@ED));o=unit(np.cross(ED,n));o=o if o[2]>0 else -o
    def druck(g,s):
        x,y,z=g.V.T;w=y/R;V=ET0+ED*(s+x)[:,None]+(n*np.cos(w)[:,None]+o*np.sin(w)[:,None])*(R+.05+z)[:,None];return Geo(V,g.T if np.linalg.det(np.stack([ED,o,n]))>0 else g.T[:,::-1])
    g=text_geo('STAGE6',FB,15.5,.45,1.,0,True,seg=2);p.add(druck(g,100),'dekorw');b_=float(g.V[:,0].max());p.add(druck(ext(rrect(30,12.5,2),0,.45,0,[rrect(26.8,9.3,1.2)],k=1,bot=False).xf(t=(b_+21,0,0)),100),'dekorw')
    p.add(druck(text_geo('R',FB,9.,.45,0,0,True,seg=2).xf(t=(b_+21,0,0)),100),'dekorw') if 0 else None
    b=Bahn(AE);p.add(rohr(b,[(0,13.2),(b.l,13.2)],24,6,None),'edelstahl',.22);p.add(rohr(b,[(b.l-40,11.7),(b.l+.2,11.7)],22,8,None).flip(),'bruenier');p.add(rev([(11.6,-.4),(13.3,-.3),(13.4,.3),(11.7,.4)],24).xf(aim(AD),AU),'edelstahl');p.add(wig(b,2,13.3,.8),'heiss',.4);p.add(rev([(0,-38),(11.7,-38)],20).xf(aim(AD),AU),'gummi')
    # Halter: Lasche oben am Kegel mit Mutter, Flacheisenwinkel zur Motorflanke, Brücke zwischen Kegel und Topf
    x=_aw(9)+8;q=AB.p(x);l=V3([152,-520,285]);p+=schelle(AB,x,ar(x),14,'bruenier',kopf=False);o=V3([213,-537,293.]);p.add(tube([q+unit(o-q)*(ar(x)-3),o],[13,10],16),'grauguss',dict(b=.5,oel=.4));p+=bolt(8,13,7,typ='mutter',ueber=5).xf(aim(unit(o-q)),o)
    p+=pl([(-428,366),(-574,372),(-578,350),(-516,346),(-510,264),(-488,264),(-486,346),(-428,340)],118,122,'gabelalu',.8,r=[6,6,6,12,6,6,12,6],k=1);p.add(tube([(100,-434,350),(118,-434,350)],9,16),'stahl');p+=sb(122,-436,353,8,'hex');p.add(tube([(120,-499,276),q+V3([-18,22,38])],9,14),'grauguss',dict(b=.4))
    e=ET0+ED*(EL-59);p.add(tube([(120,-566,361),e+V3([-R+2,0,6])],7,14),'grauguss');return p
# ================================================================ Kickstarter, Ständer, Federbein
def kickstarter():
    """liegt am Deckel an, zeigt nach hinten oben; Trittstück quer mit Gummirippen"""
    p=P();p.add(rev(fillet([(0,-16),(13.5,-16),(13.5,10),(11,12),(0,12)],1.4,30),26).xf(aim((-1,0,0)),KW),'schwarz');p+=bolt(6,10,5,typ='hex').xf(aim((-1,0,0)),KW+[-12,0,0]);c=spline([KW+[-5,-8,4],KW+[-7,-42,27],KW+[-8,-92,32],KW+[-9,-142,15]],24)
    R=[]
    for i,q in enumerate(c):
        t=i/23;h=np.interp(t,[0,.2,.8,1],[10.5,8,7,9]);d=np.interp(t,[0,1],[5.4,5.]);T_=unit(c[min(i+1,23)]-c[max(i-1,0)]);n=unit(np.cross([1.,0,0],T_));a=np.arange(14)*2*np.pi/14;R.append(q+V3([1.,0,0])*(np.sign(np.cos(a))*np.abs(np.cos(a))**.6*d)[:,None]+n*(np.sign(np.sin(a))*np.abs(np.sin(a))**.6*h)[:,None])
    p.add(voll(loft(R)),'schwarz');e=KW+V3([-9,-146,13]);d=unit(V3([-1,-.05,.10]));p.add(tube([e+[6,0,0],e+d*8],10,16),'schwarz');p.add(rev([(0,6)]+[(7.4 if i%2 else 6.6,8+i*2.9) for i in range(13)]+[(6.8,46),(5.4,47.6),(0,47.6)],14).xf(aim(d),e),'gummi');return p
SP=V3([0,-281,212.])
def staender():
    """Hauptständer ausgeklappt nach Foto 1: ein gebogenes Stück, oben enger Bogen, Beine laufen nach außen zu flachen Füßen; links der Trittbügel, rechts die lange Zugfeder"""
    p=P();H=[V3([-122,-257,16]),V3([-104,-262,58]),V3([-80,-268,108]),V3([-57,-273,146]),V3([-30,-277,168]),V3([0,-278,174])];H=H+[q*[-1,1,1] for q in H[-2::-1]];c=spline(H,41)
    d=np.gradient(c,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True);v=V3([0,1.,0]);k=np.abs(np.linspace(-1,1,41));a=np.linspace(0,2*np.pi,12,endpoint=False);Q=[]
    for i,(q,e) in enumerate(zip(c,d)):
        n=unit(np.cross(e,v));w=unit(np.cross(n,e));ra,rb=np.interp(k[i],[0,.35,.6,.92,1],[9.5,11,11,8.6,7.6]),np.interp(k[i],[0,.35,.6,.92,1],[11,12,11,9.,10.5]);Q.append(q+np.cos(a)[:,None]*ra*n+np.sin(a)[:,None]*rb*w)
    p.add(voll(loft(Q)),'schwarz')
    for s in(1,-1):
        p+=pl([(-262,222),(-262,204),(-268,156),(-290,156),(-300,204),(-298,224),(-281,232)],-4.5,4.5,'schwarz',.9,r=[8,8,5,5,8,10,14],k=1).xf(rotm((0,1,0),-s*8.),V3([s*56,0,0]) if s>0 else V3([s*56,0,0])) if 0 else P()
        p.add(ext(fillet([(-14,-60),(14,-60),(16,-8),(13,10),(0,18),(-13,10),(-16,-8)],[3,3,14,10,12,10,14],25,True),-4.5,4.5,1.,k=1).xf(np.stack([V3([0,1.,0]),unit(V3([s*.10,0,1.])),np.cross([0,1.,0],unit(V3([s*.10,0,1.])))],1),V3([s*57,-280,212])),'schwarz')
        p.add(rev(fillet([(0,-10),(15,-10),(15,10),(0,10)],1.5,30),20).xf(AX,V3([s*57,-281,212])),'schwarz')
        # Fuß: flacher, vorn hochgebogener Schuh
        L=[V3([s*119,-222,17]),V3([s*122,-238,9]),V3([s*124,-258,6.4]),V3([s*126,-280,6.4]),V3([s*128,-292,9])];p.add(voll(loft([np.stack([q+[x,0,z] for x,z in((-9.5,-4.6),(9.5,-4.6),(11,-2),(11,2.4),(8,5),(-8,5),(-11,2.4),(-11,-2))]) for q in L])),'schwarz')
    p.add(tube([V3([-124,-272,14]),V3([-168,-338,18]),V3([-206,-402,30]),V3([-228,-432,40]),V3([-250,-438,42])],[8,8,7.4,7,7],12,fil=[0,40,40,14,0],caps='round'),'schwarz');p.add(tube([V3([-88,-270,96]),V3([-140,-330,62]),V3([-196,-388,30])],[7,6.6,6.6],12,fil=40),'schwarz')
    # lange Zugfeder rechts außen am Bein, unten im Haken der Lasche
    e,g=V3([84,-312,196]),V3([98,-290,92]);p.add(spring(e,g,7.,1.9,11,5,8),'stahl');p.add(tube([V3([98,-264,72]),V3([99,-284,76]),V3([98,-291,86]),g],3.2,8,fil=[0,6,4,0]),'stahl');p.add(tube([e,e+V3([-2,8,13]),V3([64,-288,214])],2.6,8,fil=[0,5,0]),'stahl');return p
def staenderfeder():
    """Lagerachse des Ständers am Gehäuse"""
    p=P()
    for s in(1,-1):p.add(tube([(s*44,-281,212),(s*76,-281,212)],9,16),'stahl');p+=sb(s*76,-281,212,8,'hex',s)
    return p
FO,FU_=V3([0,12,566.]),V3([0,-22,372.])
def federbein():
    """sechs helle Windungen im Fenster über dem Trittbrett; Ursprung oben, lokal nach unten"""
    L=float(np.linalg.norm(FO-FU_));o=P();u=P();f=P();zf=(-26,-L+30);o.add(rev(fillet([(0,-10),(18,-10),(24,-14),(24,-24),(20,-27),(6,-28)],1.5,30),32).flip(),'schwarz');o.add(rev([(6.4,-L*.8),(6.4,-24)],16),'chrom')
    u.add(rev(fillet([(0,-L+10),(16,-L+10),(24,-L+20),(24,-L+28),(17,-L+31),(17,-L*.52),(14,-L*.50),(6.5,-L*.5)],1.5,30),32),'schwarz');f.add(feder_(zf[1],zf[0],20.,4.4,7.2,7,16),'gabelalu')
    for q,z in((o,0),(u,-L)):q.add(tube([(-17,0,z),(17,0,z)],13,20),'schwarz');q.add(tube([(-20,0,z),(20,0,z)],6,14),'stahl')
    return dict(o=o,u=u,f=f,zf=zf,L=L)
# ================================================================ Leitungen
def leitung_vorn():
    """rechts Tachowelle im Bogen zur Dose an der Achse, links Bremsleitung am Tauchrohr zum Sattel"""
    p=P();p.add(tube(spline([V3([122,420,575]),V3([131,430,500]),V3([136,436,420]),V3([134,470,330]),V3([118,540,272]),V3([84,600,268]),AF+[63,-34,40]],40),4.4,10,caps='flat'),'kabel')
    p.add(tube(spline([V3([-122,420,575]),V3([-133,436,500]),V3([-134,474,410]),V3([-124,512,350]),V3([-104,538,330]),V3([-88,556,336])],34),3.6,10,caps='flat'),'kabel');return p
def leitung_hinten():
    """Bremsleitung vom Sattel unter dem Variodeckel nach vorn"""
    p=P((tube(spline([V3([-86,-742,300]),V3([-92,-752,262]),V3([-94,-738,208]),V3([-92,-694,168]),V3([-90,-620,152]),V3([-90,-520,172]),V3([-84,-400,190]),V3([-70,-300,196]),V3([-62,-240,222]),V3([-58,-190,244]),V3([-54,-120,262])],56),3.6,10,caps='flat'),'kabel',None))
    for y,z in((-620,152),(-440,184)):p.add(rev([(3.4,-4),(5.4,-4),(5.4,4),(3.4,4)],12).xf(aim((0,1,.1)),V3([-90 if y<-500 else -86,y,z])),'stahl')
    return p
def kabel():
    """Kabelbaum, Kraftstoff- und Unterdruckschlauch über dem Motor, Kühlschläuche nach vorn"""
    p=P()
    for q,r,m in(([(60,-196,540),(66,-250,520),(60,-310,500),(30,-350,470),(16,-352,420)],5,'gummi'),([(-70,-200,556),(-78,-260,540),(-76,-320,522),(-52,-372,500),(-30,-380,450)],4,'gummi'),([(84,-210,520),(92,-270,506),(88,-330,470),(80,-352,420),(70,-346,384)],4.4,'kabel'),([(-88,-214,470),(-104,-254,414),(-98,-280,350),(-84,-268,300)],5,'gummi'),([(96,40,300),(92,160,298),(100,250,320),(112,310,342)],11.4,'gummi'),([(104,40,272),(96,170,262),(70,262,290),(60,316,340)],11.4,'gummi')):p.add(tube(spline(V3(q),24),r,10 if r<9 else 14,caps=None),m)
    p.add(tube(spline([V3([10,-352,420]),V3([4,-358,404]),V3([-4,-362,396])],8),2.4,8),'zeiger') if 0 else None;return p
# ================================================================ Knoten und Marker
def knoten(B):
    nd=B.node;S_='swingarm'
    nd('kickstand','frame',staender,SP);nd('kickstarter',S_,kickstarter,KW,V3([[-1.,0,0],[0,-1,0],[0,0,1]]))
    nd('kruemmer__stock',S_,kruemmer);nd('auspuff__stock',S_,auspuff);B.mk('auslass',S_,AB.p(0),AB.d(4));B.mk('flansch',S_,AB.p(SF),AB.d(SF));B.mk('fx_exhaust',S_,AU,AD)
    for s,q in((-1,'l'),(1,'r')):nd('fussrasten__stock__'+q,'frame',lambda s=s:raste(s,s<0),SG*[s,1,1])
    z=aim(FO-FU_,(0,1,0))[:,2];RM=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);f=federbein() if B.an('daempfer') else dict(o=P(),u=P(),f=P(),zf=(-26,-160));w=lambda p:(lambda:p.xf(RM,FO))
    nd('daempfer__stock','frame',w(f['o']),FO,RM);nd('daempfer__stock__u','daempfer__stock',w(f['u']),FU_,RM);nd('daempfer__stock__f','daempfer__stock',w(f['f']),FO+RM@V3([0,0,f['zf'][0]]),RM)
MARKEN={'ik_pass_foot_l':('frame',(-232,-338,486)),'ik_pass_foot_r':('frame',(232,-338,486)),'anb_raste_l':('frame',(-171,-326,474)),'anb_raste_r':('frame',(171,-326,474))}
