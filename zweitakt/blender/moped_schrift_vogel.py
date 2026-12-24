#!/usr/bin/env python3
"""Schriften und Zeichen von Star und Habicht, selbst aus Flaechen gezeichnet (keine Bild- oder Logodatei).
Masse in mm, u nach rechts (Leserichtung), w nach oben, Ursprung = Mitte des Rings. Vorbild: entzerrte Fotos, Abweichung unter 0,5 mm.
  tankzeichen('star'|'habicht',spiegel) -> [(Farbe,Flaeche)...] von unten nach oben     schwinge(spiegel) -> dasselbe fuer das bunte Bild am Habicht-Koerper
  handschrift() -> 'Simson' im Tankzeichen   gussschrift() -> 'Simson' am Motordeckel           Blatt -> Abziehbild-Blatt malen und die passenden UV liefern
  guss(...) -> erhabene Gussschrift als eigenes Stueck Deckelflaeche
Schau: python3 blender/moped_schrift_vogel.py /pfad/schau.png"""
import math,os,numpy as np
from shapely.geometry import Polygon,LineString,Point,box,MultiPoint
from shapely.ops import unary_union
from shapely import affinity as af
from moped_kit import spline,V3
GOLD=(176,144,104);RAND=(66,47,28);WEISS=(247,246,240);KREM=(247,240,221);ROT=(196,36,38);GELB=(240,200,28);SCHWARZ=(34,36,46);GRUEN=(74,122,44)
BLI='/usr/share/fonts/opentype/inter/InterDisplay-BlackItalic.otf';XB='/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf';GRO='/usr/share/fonts/truetype/liberation/LiberationSans-BoldItalic.ttf'
def kurve(q,ecken=None):
    """geschlossene Flaeche durch die Punkte, an den genannten Punkten eckig, dazwischen geschwungen"""
    q=V3(q,float);n=len(q)
    if ecken is None:return Polygon(q).buffer(0)
    e=sorted(ecken);o=[]
    for a,b in zip(e,e[1:]+[e[0]+n]):s=q[[i%n for i in range(a,b+1)]];o.append((spline(s,max(2,(b-a)*12)) if b-a>1 else s)[:-1])
    return Polygon(np.concatenate(o)).buffer(0)
def strich(P,b,n=None):
    """Federstrich: weiche Linie durch P, Breite b (Zahl oder je Punkt eine)"""
    P=V3(P,float);b=np.broadcast_to(np.asarray(b,float),(len(P),));n=n or len(P)*9;Q=spline(P,n) if len(P)>2 else P;t=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(Q,axis=0),axis=1))]);i=[int(np.argmin(np.linalg.norm(Q-p,axis=1))) for p in P];i[0]=0;i[-1]=len(Q)-1
    r=np.interp(t,np.maximum.accumulate(t[i])+np.arange(len(i))*1e-6,b)/2;c=[Point(*q).buffer(max(k,.02),12) for q,k in zip(Q,r)];return unary_union([unary_union([a,e]).convex_hull for a,e in zip(c,c[1:])])
def rund(g,r):return g.buffer(-r).buffer(2*r).buffer(-r)
# ---------------------------------------------------------------- Schreibschrift 'Simson' mit grossem S und Schwung
def handschrift(fett=1.):
    """Flaeche im Massstab des Tankzeichens (Hoehe des S 15 mm); fett = Strichstaerke. Der Schwung am Ende laeuft in den Blitz"""
    f=fett;g=[strich([(-5.9,5.0),(-5.2,5.2),(-4.9,6.1),(-5.7,6.9),(-7.2,6.9),(-8.6,6.0),(-9.1,4.2),(-8.7,2.0),(-7.9,-.6),(-7.5,-3.0),(-8.2,-5.6),(-10.0,-7.5),(-12.4,-8.0),(-14.8,-7.0),(-16.2,-4.8),(-16.1,-2.4),(-14.6,-.4),(-12.2,.55),(-10.2,.0)],V3([1.2,.9,.8,.8,.85,1.3,1.95,2.1,2.0,1.7,1.15,.9,.85,.85,.85,.85,.85,.85,.85])*f),
       strich([(-10.2,.0),(-9.9,-1.7),(-10.4,-3.7),(-11.7,-4.9),(-13.0,-4.7),(-13.5,-3.3),(-12.7,-1.6),(-11.0,-.2),(-8.6,.9),(-6.4,1.9),(-4.9,2.9)],V3([.9,.95,.85,.8,.8,.8,.8,.8,.8,.7,.8])*f),Point(-3.1,5.4).buffer(.92*f**.5,16)]
    a=math.radians(17.5);c,s=math.cos(a),math.sin(a);k=1.045
    def z(P,b):
        """Buchstabenstrich: x laeuft auf der Schreiblinie, y Hoehe (3 = kleine Buchstaben), schraeg gestellt"""
        P=V3(P,float);x=(P[:,0]+.62*P[:,1])*k;y=P[:,1]*1.06;return strich(np.stack([-5.35+x*c-y*s,-.75+x*s+y*c],1),V3(b)*f)
    D,d=.98,.62                                                                 # Grundstrich, Haarstrich
    g+=[z([(-.1,2.9),(0,1.6),(.1,.55),(.55,.08),(1.15,.5),(1.75,1.7)],[D,D,D,.8,d,d]),
        z([(1.75,1.7),(2.2,2.7),(2.65,2.95),(2.85,2.5),(2.8,1.2),(2.75,.1)],[d,d,.75,D,D,D]),z([(2.8,1.2),(3.4,2.4),(4.1,3.0),(4.65,2.5),(4.65,1.2),(4.6,.1)],[d,d,.75,D,D,D]),z([(4.65,1.2),(5.3,2.4),(6.0,3.0),(6.5,2.5),(6.5,1.2),(6.6,.45),(7.1,.1),(7.8,.7),(8.6,2.1),(9.2,3.15)],[d,d,.75,D,D,D,.75,d,d,.7]),
        z([(9.2,3.15),(9.7,2.1),(10.1,1.1),(9.7,.25),(8.9,.12),(8.4,.6)],[.8,1.0,1.0,.85,.75,.95]),z([(9.9,.45),(10.7,.6),(11.4,1.4)],[d,d,d]),
        z([(13.1,2.6),(12.3,3.0),(11.5,2.5),(11.2,1.4),(11.6,.35),(12.4,.1),(13.2,.7),(13.5,1.8),(13.1,2.6),(13.9,2.45),(14.6,2.75)],[.8,.8,.95,1.0,.9,.75,.85,.95,.75,d,.7]),
        z([(14.6,2.95),(14.65,1.5),(14.6,.1)],[D,D,D]),z([(14.65,1.2),(15.3,2.4),(16.0,3.0),(16.5,2.5),(16.5,1.3),(16.7,.45),(17.3,.35),(18.0,.9)],[d,d,.75,D,D,D,.75,d])]
    g.append(strich([(14.9,5.95),(16.0,6.3),(16.8,6.0),(16.6,5.2),(15.0,4.1),(12.2,2.75),(9.4,1.75)],V3([.6,.7,.75,.7,.65,.8,1.1])*f))
    return unary_union(g)
def blitz():
    return kurve([(12.4,2.85),(8.0,1.55),(3.0,.05),(-3.55,-1.95),(-3.95,-4.45),(2.6,-4.45),(-2.6,-7.25),(-10.9,-11.55),(-3.2,-8.85),(3.6,-6.55),(12.3,-4.62),(4.75,-2.75),(8.6,.25)],[0,3,4,5,7,10,11])
# ---------------------------------------------------------------- Ring mit Fluegeln
RA,RI=25.5,20.9
def fluegel():
    """rechter Fluegel: drei gestufte Balken, innen an den Ring gerundet"""
    f=Polygon([(18,14.75),(39.9,13.1),(31.9,-11.6),(18,-13.6)]).difference(Point(0,0).buffer(27.15,96));return [f.intersection(box(0,a,60,b)) for a,b in((5.55,20),(-3.85,4.15),(-20,-5.25))]
def balken():
    """Star: langer spitzer Balken hinter dem Fluegel, darunter 'star' (t haengt am Balken)"""
    b=kurve([(41.4,13.75),(60,13.35),(80,13.0),(100,13.0),(120.6,13.35),(120.6,12.75),(100,10.9),(85,9.35),(71.9,8.35),(68.6,7.75),(55,7.1),(39.6,6.3)],[0,4,5,8,9,11])
    s=kurve([(61.8,5.6),(61.2,3.65),(53,3.25),(47.6,2.75),(47.4,1.95),(53,1.6),(59.4,1.3),(59.2,-.6),(61.4,-.25),(64,1.05),(67.6,3.5),(68.4,.4),(66.4,-.3),(63.4,-1.95),(60.4,-3.2),(56.5,-3.95),(50,-4.35),(39.7,-4.8),(40.7,-2.75),(48,-2.35),(55.4,-1.75),(50,-.75),(41.5,.3),(41.7,2.6),(42.5,3.85),(45,4.45),(52,5.0)],[0,1,6,7,10,11,17,18,20,22])
    t=kurve([(68.6,8.6),(68.5,5.95),(65.4,5.95),(65.3,4.05),(67.4,3.95),(66.9,1.4),(65.9,-2.95),(69.8,-2.95),(73.0,-2.35),(75.2,-1.6),(75.8,.65),(73.6,-.25),(71.4,-.75),(70.5,-.35),(70.5,2.2),(71.0,4.4),(76,4.75),(80.9,5.0),(79.0,1.4),(77.3,-2.25),(82.4,-2.0),(87.2,-1.0),(90.6,.55),(92.3,2.0),(91.8,-.75),(94.7,-.5),(98.4,.85),(101.2,2.6),(103.0,4.05),(102.3,.1),(104.9,.25),(106.4,2.4),(108.4,4.9),(111.1,7.0),(110.6,5.0),(113.2,5.25),(114.4,10.25),(111.3,9.35),(108.6,7.75),(106.2,6.3),(106.8,9.65),(104.7,9.4),(101.6,6.4),(98.6,4.05),(95.6,2.85),(96.2,8.35),(94.2,8.3),(91.3,4.95),(88.4,2.75),(85.4,1.35),(82.1,.9),(83.8,3.45),(86.2,5.15),(90.6,6.0),(91.0,8.05),(82,7.2),(71.7,6.3),(71.9,8.9)],
       [0,1,2,3,4,6,9,10,13,15,17,19,23,24,28,29,30,33,34,35,36,39,40,41,44,45,46,50,53,54,56,57])
    return [b,unary_union([s,t])]
def kontur(g,d):return g.buffer(d,join_style=1).simplify(.01)
def tankzeichen(art='star',spiegel=False):
    """Lagen von unten nach oben. spiegel = rechte Fahrzeugseite des Star: Aufbau gespiegelt, alle Woerter bleiben lesbar"""
    ring=Point(0,0).buffer(RA,128).difference(Point(0,0).buffer(RI,128));r=fluegel();l=[af.scale(q,-1,1,origin=(0,0)) for q in r];G=[ring]+r+l;W=[]
    if art=='star':
        b,w=balken()
        if spiegel:                                                             # Balken und Wort liegen links vom Ring
            b=af.scale(b,-1,1,origin=(0,0));l=lambda q,h=0.:af.translate(af.rotate(q,-8.6,origin=(77,0)),-157.2,h);steg=box(67.6,6.35,72.8,20);o=l(w.difference(steg));h=6.
            while o.distance(b)<.85:h-=.05;o=l(w.difference(steg),h)                 # Wort folgt der Unterkante des Balkens wie am Foto der rechten Seite
            t=l(Polygon([(68.55,5.6),(71.75,5.6),(71.95,20),(68.75,20)]),h);x=t.centroid.x;m=LineString([(x,0),(x,30)]).intersection(b).centroid.y;w=unary_union([o,t.intersection(box(-200,-30,0,m))])
        G+=[b];W=[w]
    gold=unary_union(G+W);feld=Point(0,0).buffer(RI+.1,128);h=handschrift(1.);bz=blitz()
    return [(KREM,kontur(gold,.95)),(WEISS,feld),(RAND,gold),(GOLD,gold.buffer(-.28)),(RAND,h),(ROT,bz),(GOLD,h.buffer(-.27).difference(box(8.,-20,30,3.2)))]
# ---------------------------------------------------------------- Habicht: Schwinge schwarz/rot auf gelber Folie, Wort gruen gedruckt. Blatt-mm: Ursprung links unten, 146 x 95
MU=95.7                                                                         # Spiegelachse des Blatts
def schwinge(spiegel=False):
    """am Foto der rechten Seite abgenommen (Bildpunkte -> mm). spiegel = linke Fahrzeugseite: Feder gespiegelt, der Kasten mit dem Wort bleibt schraeg in Leserichtung"""
    k,m=.2188,.2233;L=lambda q:np.stack([V3(q)[:,0]*k,(662-V3(q)[:,1])*m],1);f=(lambda g:af.scale(g,-1,1,origin=(MU,0))) if spiegel else (lambda g:g)
    feder=f(kurve(L([(104,250),(150,239),(205,238),(300,252),(400,298),(500,378),(596,452),(676,506),(690,560),(560,590),(395,597),(322,597),(288,535),(228,462),(158,362)]),[0,7,8,9,11]))
    kasten=Polygon(L([(120,553),(505,553),(484,662),(99,662)] if spiegel else [(394,553),(776,553),(752,662),(370,662)]));folie=unary_union([feder.buffer(-.9).buffer(.9,16),kasten.buffer(-2.6).buffer(2.6,16)]).buffer(2.).buffer(-2.,16)
    feld=kurve(L([(128,263),(165,258),(205,257),(292,272),(392,322),(490,403),(580,467),(652,506),(560,537),(470,562),(395,577),(326,578),(284,508),(236,456),(175,362)]),[0,7,11])
    auge=kurve(L([(205,452),(240,458),(326,465),(430,471),(484,483),(534,500),(470,521),(400,530),(340,523),(284,509),(225,496)]),[0,5,10])                 # laeuft zur Kante hin in den gelben Rand
    rot=Polygon(np.concatenate([L([(100,240),(205,240)]),spline(L([(205,257),(214,300),(236,345),(268,400),(300,440),(330,470)]),30),L([(330,530),(100,530)])])).buffer(0)
    feld=feld.difference(auge);feld=unary_union([q for q in(feld.geoms if hasattr(feld,'geoms') else [feld]) if q.area>4]);rot=rot.intersection(feld)
    rot=max(rot.geoms,key=lambda q:q.area) if hasattr(rot,'geoms') else rot
    w=text('habicht',13.6,GRO,-.2).buffer(.17,8);b=w.bounds;x0,x1=((99+20)*k,(505-25)*k) if spiegel else ((370+20)*k,(776-25)*k);w=af.translate(af.scale(w,(x1-x0)/(b[2]-b[0]),1,origin=(b[0],0)),x0-b[0],2.9)
    return [(tuple(int(q*.62) for q in GELB),folie),(GELB,folie.buffer(-.22)),(SCHWARZ,f(feld)),(ROT,f(rot)),(GRUEN,w)]
def text(t,hoehe,font=BLI,sperr=0.):
    """Druckschrift als Flaeche, Versalhoehe/Oberlaenge = hoehe, Grundlinie w=0, links u=0"""
    from moped_kit import text_polys
    ps,_=text_polys(t,font,100.,sperr*100./hoehe,6);g=unary_union([Polygon(o,h).buffer(0) for o,h in ps]);H=unary_union([Polygon(o,h).buffer(0) for o,h in text_polys('H',font,100.,0,6)[0]]);b0,b1=H.bounds[1],H.bounds[3];s=hoehe/(b1-b0);return af.translate(af.scale(g,s,s,origin=(0,b0)),-g.bounds[0]*0,-b0)
def typschild():
    """Schild am Koerper unter der Bank, 58 x 27 mm, Mitte = Ursprung (die Nieten sind Geometrie bei u = +-26). Felder mit Beschriftung und eingeschlagenen Werten, bis zum Rand gefuellt; Nummer frei erfunden"""
    r=lambda w,h,q:box(-w/2+q,-h/2+q,w/2-q,h/2-q).buffer(q);al=(196,197,196);d=(26,27,30);a=r(58,27,2.5);i=r(55.8,24.8,1.8);B=23.;y=[10.9,4.3,-.7,-5.8,-10.9];o=.32;T=[];F=[]
    def z(t,h,x0,x1,unten,f=XB,wo='l'):
        """Text in das Feld x0..x1 setzen, bei Bedarf schmaler; wo = l|m|r"""
        g=text(t,h,f);b=g.bounds;s=min(1.,(x1-x0)/(b[2]-b[0]));g=af.scale(g,s,1,origin=(b[0],0));w=(b[2]-b[0])*s;return af.translate(g,{'l':x0,'m':(x0+x1-w)/2,'r':x1-w}[wo]-b[0],unten)
    linie=lambda x0,y0,x1,y1:box(x0-o/2,y0-o/2,x1+o/2,y1+o/2)
    T+=[linie(-B,q,B,q) for q in y]+[linie(q,y[-1],q,y[0]) for q in(-B,B)]+[linie(1.4,y[2],1.4,y[1]),linie(-.8,y[4],-.8,y[3])]
    T+=[z('SIMSON',4.0,-B+1.3,4.4,y[1]+1.35,BLI),z('SR4-4',3.7,6.4,B-1.4,y[1]+1.45,XB,'r')]
    for t,w,x0,x1,q in(('BAUJAHR','1973',-B,1.4,y[2]),('HUBR.','50 ccm',1.4,B,y[2]),('FAHRGEST.-NR.','4 071 973',-B,B,y[3]),('LEERGEW.','80 kg',-B,-.8,y[4]),('ZUL. GES.','230 kg',-.8,B,y[4])):
        T.append(z(t,1.5,x0+1.1,x1-1.,q+1.75));b=T[-1].bounds[2];F.append(z(w,2.2,b+.9,x1-1.1,q+1.4,XB,'r'))
    return [((120,121,121),a),(al,a.buffer(-.25)),(d,i),((206,206,202),unary_union(T)),((236,236,230),unary_union(F))]
# ---------------------------------------------------------------- Abziehbild-Blatt
class Blatt:
    """Felder auf einem Blatt BxH (Bildpunkte), k Bildpunkte je mm. feld(name,x,y,b,h,u0,w0): Feld in Blatt-mm, (u0,w0) = Bildkoordinate der linken unteren Ecke"""
    def __init__(s,B,H,k):s.B,s.H,s.k=B,H,k;s.f={}
    def feld(s,n,x,y,b,h,u0,w0):s.f[n]=(x,y,b,h,u0,w0);return s
    def uv(s,n,u,w):x,y,b,h,u0,w0=s.f[n];p=np.clip(np.asarray(u)-u0,0,b)+x;q=y+h-np.clip(np.asarray(w)-w0,0,h);return np.stack([p*s.k/s.B,q*s.k/s.H],1)
    def malen(s,lagen,datei,S=4):
        """lagen: {feld:[(farbe,flaeche)...]} -> PNG mit Alpha, Farbe unter den durchsichtigen Stellen aufgefuellt (kein dunkler Saum in den Mipmaps)"""
        from PIL import Image,ImageDraw
        from scipy import ndimage as ni
        k=s.k*S;im=np.zeros((s.H,s.B,3),np.float32);al=np.zeros((s.H,s.B),np.float32)
        for n,L in lagen.items():
            x,y,b,h,u0,w0=s.f[n];X0,Y0=int(x*s.k),int(y*s.k);W,H=int(math.ceil(b*s.k)),int(math.ceil(h*s.k));W=min(W,s.B-X0);H=min(H,s.H-Y0);z=lambda c:[((x-X0/s.k+u-u0)*k,(y-Y0/s.k+h-(w-w0))*k) for u,w in c.coords]
            for f,g in L:
                m=Image.new('L',(W*S,H*S),0);d=ImageDraw.Draw(m)
                for q in(g.geoms if hasattr(g,'geoms') else [g]):
                    if q.geom_type!='Polygon' or q.area<1e-3:continue
                    e=Image.new('L',m.size,0) if q.interiors else None;t=ImageDraw.Draw(e) if e else d;t.polygon(z(q.exterior),fill=255)
                    if e:
                        for r in q.interiors:t.polygon(z(r),fill=0)
                        m.paste(255,(0,0),e)
                c=np.asarray(m.resize((W,H),Image.BOX),np.float32)/255.;A=al[Y0:Y0+H,X0:X0+W];I=im[Y0:Y0+H,X0:X0+W];o=c+A*(1-c);I[:]=np.where(o[...,None]>1e-4,(np.array(f,np.float32)*c[...,None]+I*(A*(1-c))[...,None])/np.maximum(o,1e-4)[...,None],I);A[:]=o
        idx=ni.distance_transform_edt(al<.02,return_distances=False,return_indices=True);im=np.where((al<.02)[...,None],im[tuple(idx)],im);al=ni.gaussian_filter(al,.8);al[:3]=0;al[-3:]=0;al[:,:3]=0;al[:,-3:]=0
        Image.fromarray(np.concatenate([im,al[...,None]*255],2).clip(0,255).round().astype(np.uint8)).save(datei,optimize=True);return datei
class Abwicklung:
    """Seitenflaeche fn=0 um den Punkt (y0,z0) in Blech-Millimetern ausrollen: a laengs, b hoch (Bogenlaengen auf dem Blech, keine Projektion)"""
    def __init__(s,surf_x,fn,mitte,ry=(-150,150),rz=(-60,60),lo=5,hi=160,st=2.):
        from scipy.interpolate import RegularGridInterpolator as I
        y=np.arange(ry[0],ry[1]+st,st)+mitte[0];z=np.arange(rz[0],rz[1]+st,st)+mitte[1];Y,Z=np.meshgrid(y,z,indexing='ij');X=np.nan_to_num(np.asarray(surf_x(fn,Y.ravel(),Z.ravel(),lo,hi),float).reshape(Y.shape),nan=lo)
        iy=int(np.argmin(np.abs(y-mitte[0])));iz=int(np.argmin(np.abs(z-mitte[1])));k=lambda d:np.minimum(np.hypot(d,st),st*3.);bog=lambda A,ax:np.concatenate([np.zeros_like(np.take(A,[0],ax)),np.cumsum(k(np.diff(A,axis=ax)),ax)],ax)
        a=bog(X[:,iz][:,None],0)[:,0];a-=np.interp(mitte[0],y,a);b=bog(X,1);b-=b[:,[iz]];b-=mitte[1]-z[iz];s.y=y;s.a=a;s.b=I((y,z),b,bounds_error=False,fill_value=None);s.lim=(y[0],y[-1],z[0],z[-1])
    def __call__(s,y,z):Y=np.clip(y,s.lim[0],s.lim[1]);Z=np.clip(z,s.lim[2],s.lim[3]);return np.interp(Y,s.y,s.a)+y-Y,s.b(np.stack([Y,Z],-1))+z-Z      # ausserhalb gerade weiter
# ---------------------------------------------------------------- Guss: erhabene Schrift als Hoehenlinien, zwischen denen vernetzt wird
def gussschrift(f=1.):
    """'Simson' fuer den Motordeckel in Deckel-mm (u nach rechts), eigene Zeichnung nach dem Foto des Gusses: schlanke, getrennte Buchstaben, das n laeuft in den Schwung, der das Wort unterstreicht. f = Strichstaerke"""
    S=lambda P:V3(P,float)*2.02
    g=[strich(S([(-5.7,4.9),(-5.0,5.4),(-5.0,6.3),(-5.8,6.95),(-7.2,6.95),(-8.6,6.0),(-9.1,4.2),(-8.7,2.0),(-7.9,-.6),(-7.5,-3.0),(-8.2,-5.6),(-10.0,-7.5),(-12.4,-8.0),(-14.8,-7.0),(-16.2,-4.8),(-16.1,-2.4),(-14.6,-.4),(-12.2,.55),(-10.4,-.1),(-9.85,-1.7),(-10.4,-3.7),(-11.7,-4.7),(-12.9,-4.4),(-13.2,-3.1),(-12.4,-1.7),(-10.9,-.35),(-8.6,.75)]),V3([1.35,1.25,1.2,1.2,1.3,1.7,2.4,2.7,2.6,2.2,1.6,1.3,1.25]+[1.2]*13+[1.1])*f)]
    a=math.radians(17.);c,s=math.cos(a),math.sin(a);D,d,H,p=1.22,1.0,7.4,4.75;ort=lambda x,y:((x+.6*y)*c-y*s-9.8,(x+.6*y)*s+y*c-3.3)
    def z(P,b=D):return strich(V3([ort(*q) for q in P]),np.broadcast_to(np.asarray(b,float),(len(P),))*f)
    bogen=lambda x:[(x,2.6),(x+p*.34,H-1.3),(x+p*.69,H),(x+p-.1,H-1.2),(x+p,H-2.6)];bb=[d,d,d,D,D]
    g+=[z([(-1.7,4.9),(-.6,6.4),(0,6.7)],[.95,.95,1.]),z([(0,H),(0,1.7),(.35,.45),(1.2,.35),(2.3,1.6)],[D,D,D,d,d]),Point(*ort(0,10.7)).buffer(1.05*f,20)];x=4.4                                 # i
    g+=[z([(1.2,.35),(2.3,1.6),(x-.9,H-.9),(x,H)],[d,d,d,D]),z([(x,H),(x,0)]),z(bogen(x)+[(x+p,0)],bb+[D])];x+=p                                                                                  # m
    g+=[z(bogen(x)+[(x+p,1.7),(x+p+.35,.45),(x+p+1.2,.35),(x+p+2.8,2.0),(x+p+4.9,H+.6)],bb+[D,D,d,d,d])];x+=p+4.9
    g+=[z([(x,H+.6),(x+.6,H-1.6),(x+1.55,3.2),(x+1.6,1.4),(x+.6,.25),(x-.9,.4)]),z([(x+1.2,.5),(x+2.9,.45),(x+4.6,1.6)],d)];x+=6.9;t=np.linspace(0,2*math.pi,25)                                 # s
    g+=[z(np.stack([x+2.4*np.cos(t),H/2+(H/2)*np.sin(t)],1)),z([(x+1.2,H-.5),(x+2.6,H-1.5),(x+4.,H-1.1),(x+4.8,H-.1)],d)];x+=4.9                                                                  # o
    g+=[z([(x,H),(x,0)]),z(bogen(x)+[(x+p,1.7),(x+p+.35,.45),(x+p+1.2,.4),(x+p+2.4,1.5)],bb+[D,D,d,d])];x+=p                                                                                       # n, dahinter der Schwung
    g+=[z([(x+2.4,1.5),(x+3.7,2.4),(x+4.7,2.0),(x+4.9,.2),(x+3.6,-1.7),(x+.2,-2.75),(x-7,-3.2),(x-18,-3.2),(x-28,-3.0)],[d,1.1,1.2,1.3,1.45,1.6,1.6,1.4,.8])];return unary_union(g)
RUND=[(1.3,0.),(.36,0.),(.12,.46),(-.12,.78),(-.36,.92)]                            # Querschnitt der Schrift: (Abstand vom Umriss nach aussen, Hoehe); erste Linie haelt den Kontaktschatten eng an der Schrift
WULST=[(.45,0.),(.05,.42),(-.45,.86),(-1.0,1.12),(-1.4,1.2)];TELLER=[(.55,0.),(.1,.62),(-.5,1.05),(-1.3,1.2),(-2.6,1.2)]
class Karte:
    """Wert je Netzpunkt, ueber den Ort wiedergefunden (Abrieb auf den Kuppen)"""
    def __init__(s,V,w):from scipy.spatial import cKDTree;s.b=cKDTree(V);s.w=w
    def __call__(s,V,N=None):return s.w[s.b.query(V)[1]]
def guss(rand,flaechen,fn,seite=-1,lo=40,hi=130,stuetz=5.,verschub=(0,0,0)):
    """eigenes Stueck Deckelflaeche mit erhabener Schrift, Grat und Scheibe als EIN Netz: unter den Buchstaben liegt nichts, was die Verschattung schwaerzt.
    rand = Umriss (y,z); flaechen = [(Flaeche,Stufen,Punktabstand)...], Stufen = Hoehenlinien wie RUND; fn(x,y,z)=0 Deckelflaeche fuer x>0 gerechnet; seite -1 = linke Fahrzeugseite.
    Jede Hoehenlinie ist eine feste Netzkante: Flanken bleiben auch in engen Buchstaben glatt. Kuppen tragen Abrieb (Shader reibt sie blank), kein zweites Material, keine Naht.
    -> [(Geo,'motor',Maske)]. Den Deckel vorher mit rand ausschneiden; das Stueck greift .9 mm unter dessen Kante."""
    import shapely,bpy                                                        # bpy bringt mathutils mit
    from mathutils import Vector
    from mathutils.geometry import delaunay_2d_cdt
    from moped_kit import Geo
    Q=[];E=[];H=[];W=[];M=[];A=[]
    def linie(g,st,h,w=0.,a=0.):
        """alle Umrisse von g gleichmaessig abtasten und als geschlossene Netzkanten ablegen; w = Neigung der Normale nach aussen (Bogenmass)"""
        for q in(g.geoms if hasattr(g,'geoms') else [g]):
            if q.is_empty or q.geom_type!='Polygon':continue
            for r,aussen in [(q.exterior,True)]+[(k,False) for k in q.interiors]:
                if r.length<1.2:continue
                n=max(6,int(r.length/st));c=V3([r.interpolate(i/n,normalized=True).coords[0] for i in range(n)],float);t=np.roll(c,-1,0)-np.roll(c,1,0);m=np.stack([t[:,1],-t[:,0]],1);m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9
                if r.is_ccw!=aussen:m=-m                              # zeigt aus der Flaeche heraus
                k=len(Q);Q.extend(c.tolist());M.extend(m.tolist());E.extend((k+i,k+(i+1)%n) for i in range(n));H.extend([h]*n);W.extend([w]*n);A.extend([a]*n)
    linie(rand,1.6,0.);linie(rand.buffer(.9),1.6,-.35)
    for f,S,st in flaechen:
        u=[math.atan2(b[1]-a[1],a[0]-b[0]) for a,b in zip(S,S[1:])];top=S[-1][1]
        for i,(d,h) in enumerate(S):linie(f.buffer(d,16).simplify(.008),st*(2.2 if h==0 and i==0 and S[1][1]==0 else 1.),h,0. if i==0 else u[-1]*.45 if i==len(S)-1 else (u[i-1]+u[i])/2,max(0.,(h/top-.45)/.55)*.8)
    x0,y0,x1,y1=rand.bounds;X,Y=np.meshgrid(np.arange(x0,x1,stuetz),np.arange(y0,y1,stuetz));q=np.stack([X.ravel(),Y.ravel()],1);frei=shapely.contains_xy(rand.buffer(-2.),q[:,0],q[:,1]);h=np.zeros(len(q));a=h.copy()
    for f,S,_ in flaechen:
        innen=shapely.contains_xy(f.buffer(S[-1][0]-1.8),q[:,0],q[:,1]);frei&=innen|~shapely.contains_xy(f.buffer(S[0][0]+1.8),q[:,0],q[:,1]);h[innen]=S[-1][1]
    Q.extend(q[frei].tolist());H.extend(h[frei].tolist());n=int(frei.sum());W.extend([0.]*n);M.extend([[0.,0.]]*n);A.extend([0.]*n)
    v,_,T,ov,_,_=delaunay_2d_cdt([Vector(c) for c in Q],E,[],0,1e-5,True);P=V3([(c.x,c.y) for c in v],float);assert all(len(o)>0 for o in ov),'Hoehenlinien kreuzen sich'
    i=np.array([o[0] for o in ov]);H,W,A=(np.array(k,float)[i] for k in(H,W,A));M=V3(M,float)[i];T=np.array([list(t) for t in T],int);c=P[T].mean(1);T=T[shapely.contains_xy(rand.buffer(.88),c[:,0],c[:,1])]
    a=P[T];f=(a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,1,1]-a[:,0,1])*(a[:,2,0]-a[:,0,0]);T=T[np.abs(f)>1e-6];f=f[np.abs(f)>1e-6];T=np.where(((f<0)!=(seite<0))[:,None],T[:,::-1],T)
    y,z=P.T;e=.5;x=_surf(fn,y,z,lo,hi);n=np.stack([fn(x+e*u,y+e*v_,z+e*w)-fn(x-e*u,y-e*v_,z-e*w) for u,v_,w in((1,0,0),(0,1,0),(0,0,1))],1);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9
    m=np.concatenate([np.zeros((len(P),1)),M],1);m-=n*np.sum(m*n,1)[:,None];N=n*np.cos(W)[:,None]+m*np.sin(W)[:,None];N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9;V=np.stack([x,y,z],1)+n*H[:,None];V[:,0]*=seite;N[:,0]*=seite
    return [(Geo(V,T,None,N[T]),'motor',dict(abrieb=Karte(V+V3(verschub,float),A)))]
def reifen(art='strasse'):
    """Reifen aus moped_lib mit gut lesbarer Marke: Schriftzug auf der Flanke neu gesetzt (sitzt zwischen den Zierringen, ausgelegte helle Oberseite wie am Foto), Groessenangabe bleibt Gummi in Gummi"""
    from moped_lib import tyre,_flanke
    from moped_kit import Geo,P
    p=tyre(art)
    if art!='strasse':return p
    alt=[i for i,(g,m,b) in enumerate(p.it) if isinstance(b,float) and .3<b<.4 and np.ptp(np.hypot(g.V[:,0],g.V[:,1]))>8]
    if len(alt)!=4:print('HINWEIS reifen(): Marke in moped_lib.tyre() geaendert, eigener Schriftzug entfaellt');return p
    p.it=[q for i,q in enumerate(p.it) if i not in alt];fl=_flanke(art)[0];w=lambda r:np.interp(r,fl[:,0],fl[:,1]);t=af.scale(text('HECKENG\u00c4U',7.6,XB,1.1),1.16,1.,origin=(0,0));b=t.bounds;t=af.translate(t,-(b[0]+b[2])/2,0);r0=232.9
    V2,T,H,k=relief(t,[(.16,-.15),(.12,.32),(-.12,.55)],4.)
    for sg in(1,-1):
        for q in(0,1):
            a=math.pi/2+q*math.pi-V2[:,0]/r0;r=r0+V2[:,1];X=np.stack([r*np.cos(a)*1.,r*np.sin(a)*sg,sg*(w(r)+H)],1);g=Geo(X,T);f=np.cross(X[T[:,1]]-X[T[:,0]],X[T[:,2]]-X[T[:,0]]);g=g if np.median(f[:,2]*sg)>0 else g.flip();p.add(g,'reifen',Karte(X,np.where(H>.4,.88,.35)))
    return p
def relief(g,stufen,st):
    """ebene Schrift als Netz mit Hoehenlinien: -> (Punkte uv, Dreiecke, Hoehe, Stufe). stufen = [(Abstand nach aussen, Hoehe)...] von aussen nach innen"""
    import shapely,bpy
    from mathutils import Vector
    from mathutils.geometry import delaunay_2d_cdt
    Q=[];E=[];H=[];K=[]
    for i,(d,h) in enumerate(stufen):
        q=g.buffer(d,join_style=2);q=q.segmentize(st)
        for f in(q.geoms if hasattr(q,'geoms') else [q]):
            for r in[f.exterior,*f.interiors]:c=list(r.coords)[:-1];n=len(c);k=len(Q);Q+=c;E+=[(k+j,k+(j+1)%n) for j in range(n)];H+=[h]*n;K+=[i]*n
    v,_,T,ov,_,_=delaunay_2d_cdt([Vector(c) for c in Q],E,[],0,1e-6,True);V=V3([(c.x,c.y) for c in v],float);i=[o[0] for o in ov];T=np.array([list(t) for t in T],int);c=V[T].mean(1);T=T[shapely.contains_xy(g.buffer(stufen[0][0],join_style=2),c[:,0],c[:,1])];return V,T,np.array(H)[i],np.array(K)[i]
def _surf(fn,y,z,lo,hi):
    a=np.full(y.shape,float(lo));b=np.full(y.shape,float(hi))
    for _ in range(26):m=(a+b)/2;i=fn(m,y,z)<0;a=np.where(i,m,a);b=np.where(i,b,m)
    return (a+b)/2
class Bildlage:
    """Abziehbild auf einer Seitenflaeche: seiten = {+1|-1:(Feld,(u,w) der Mitte)}, dreh = Grad vorn hoch, aus = 'mitte des Bildes' liegt auf (y0,z0) der Karosserie (Fotokoordinaten)"""
    def __init__(s,fn,mitte,blatt,seiten,dreh=0.,massstab=1.,ry=(-150,150),rz=(-60,60),lo=5,hi=160):s.fn,s.b,s.s,s.d,s.k=fn,blatt,seiten,math.radians(dreh),massstab;s.m=mitte;s.bereich=(ry,rz,lo,hi);s.ab=None
    def bild(s,V,sg):
        if s.ab is None:s.ab=Abwicklung(_x20,s.fn,s.m,*s.bereich)
        a,b=s.ab(V[:,1],V[:,2]);c,q=math.cos(s.d),math.sin(s.d);u=a*sg;w=b;o=s.s[sg][1];return (u*c+w*q*sg)*s.k+o[0],(w*c-u*q*sg)*s.k+o[1]
    def netz(s,g):
        """Netz an den vier Feldkanten teilen (je eine gerade Linie, damit auch riesige ebene Dreiecke genau an der Kante enden); Punkte bleiben auf der Flaeche"""
        from moped_vogel import randreihe,ziehen
        def linie(i,ende):
            def f(V):
                r=np.zeros(len(V))
                for sg,(n,_) in s.s.items():m=(V[:,0]>=0)==(sg>0);x,y,b,h,u0,w0=s.b.f[n];q=s.bild(V[m],sg);r[m]=(q[i]-(u0,w0)[i]-ende*(b,h)[i])/s.k
                return np.where(r==0,1e-3,r) if len(s.s)==2 else np.where((V[:,0]>=0)==(next(iter(s.s))>0),r,50.)
            return f
        for i in(0,1):
            for e in(0.,1.):g=randreihe(g,linie(i,e),0.)
        return ziehen(g,s.fn)
    def uv(s,verschub):
        def f(V,N):
            V=V-verschub;o=np.zeros((len(V),2))
            for sg,(n,_) in s.s.items():m=(V[:,0]>=0)==(sg>0);o[m]=s.b.uv(n,*s.bild(V[m],sg))
            return o
        return f
    def trennen(s,p,verschub):
        """-> (P ohne Bildfeld, P nur Bildfeld). p liegt in Fotokoordinaten, sein erstes Teil ist die Aussenhaut. Das Bildfeld wird ein eigenes Netz: Godot haelt beim Vereinfachen fuer die Ferne
        nur offene Raender fest; laege das Feld mitten im Blech, wuerden seine Eckpunkte wegfallen und die Schrift sich ab etwa 3 m verziehen"""
        from moped_kit import Geo,P
        g,m,_=p.it[0];g=s.netz(g);c=g.V[g.T].mean(1);o=np.zeros(len(c),bool)
        for sg,(n,_) in s.s.items():u,w=s.bild(c,sg);x,y,b,h,u0,w0=s.b.f[n];o|=((c[:,0]>=0)==(sg>0))&(np.abs(c[:,0])>8)&(u>u0)&(u<u0+b)&(w>w0)&(w<w0+h)
        def teil(q):i,t=np.unique(g.T[q],return_inverse=True);return Geo(g.V[i],t.reshape(-1,3),None,g.N[q])
        r=P();r.it=[(teil(~o),m,None)]+list(p.it[1:]);b=P();b.add(teil(o),m,dict(uv2=s.uv(verschub)));return r,b
def _x20(fn,y,z,lo,hi):
    """aeusserste Flaeche von der Seite gesehen (Hohlkehlen haben mehrere): von aussen nach innen tasten, dann halbieren"""
    y=np.asarray(y,float);z=np.asarray(z,float);b=np.full(y.shape,float(hi));a=np.full(y.shape,np.nan)
    for x in np.arange(hi,lo,-2.):i=np.isnan(a)&(fn(np.full(y.shape,x),y,z)<0);a[i]=x;b[i]=x+2.
    a=np.where(np.isnan(a),lo,a)
    for _ in range(18):m=(a+b)/2;i=fn(m,y,z)<0;a=np.where(i,m,a);b=np.where(i,b,m)
    return (a+b)/2
if __name__=='__main__':
    import sys
    B=Blatt(1700,1500,10).feld('star',0,0,170,58,-42,-29).feld('hab',0,60,84,58,-42,-29).feld('schw',86,60,84,95,20,0).feld('typ',0,120,60,29,-30,-14.5)
    B.malen({'star':tankzeichen('star'),'hab':tankzeichen('habicht'),'schw':schwinge(),'typ':typschild()},sys.argv[1]);print(sys.argv[1])
