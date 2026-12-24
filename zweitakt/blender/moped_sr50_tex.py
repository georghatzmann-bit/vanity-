#!/usr/bin/env python3
"""Schriften des SR50, selbst als Flaechen gezeichnet (keine Bild- oder Logodatei), dazu das Abziehbild game/assets/models/mopeds/tex/dekor_sr50.png.
Aufruf: python3 blender/moped_sr50_tex.py    (ZT_AUS=<ordner>/ schreibt woanders hin)
Alles in Blech-Millimetern, u in Leserichtung, v nach oben. Formen und Lage nach entzerrten Fotos beider Seiten und von vorn (Rest unter 1 mm):
  wort()  Wortzug "simson" (Grundlinie v=0, Hoehe 21.4, Breite 117)      rauten(x)  drei Rauten, die dritte offen mit IFA; x = Mitte des Paares
  typ()   "SR 50" in Schablonenschrift, kleines umrandetes B, Doppelstern (Folie 92.5 x 78)      ifa(h)  Buchstaben IFA
Atlas 2048 x 1024 = 256 x 128 mm, 8 Bildpunkte je mm: nur Schriftfelder, sonst leer. Jedes Feld hat eigene UV2 (uv(feld,u,v)); Blech ohne Schrift zeigt auf eine leere Ecke.
Weiss gemalt: der Lack-Shader macht daraus bei hellem Lack dunkle Schrift (dekor_dunkel)."""
import math,os,sys
import numpy as np
from shapely.geometry import Polygon,LineString,box
from shapely.ops import unary_union
from shapely import affinity as af
PX=8.;AW,AH=256.,128.
#      Feld: Lage der Zeichenflaeche (u0,v0,u1,v1) und Ablage links oben im Atlas (mm)
FELD={'typ':((3.,-1.,92.,77.),(5.,5.)),'links':((-4.,-11.,149.5,33.),(99.,5.)),'rechts':((-33.5,-11.,121.,33.),(99.,56.))}
def uv(feld,u,v):
    """Blech-mm im Feld -> UV2. Das ausgeschnittene Blech darf hoechstens 1 mm ueber das Feld reichen, sonst staucht die Klemmung die Schrift"""
    (u0,v0,u1,v1),(x,y)=FELD[feld];return np.stack([(np.clip(u,u0-1,u1+1)-u0+x)/AW,(v1-np.clip(v,v0-1,v1+1)+y)/AH],1)
# ---------------------------------------------------------------- Zeichnen
def _weich(P,n=40):
    """weiche Kurve durch Punkte (zwei Punkte: Gerade)"""
    P=np.asarray(P,float)
    if len(P)<3:return P
    from scipy.interpolate import CubicSpline
    t=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(P,axis=0),axis=1)**.5)]);return CubicSpline(t,P)(np.linspace(0,t[-1],n))
def form(*Z,r=.12):
    """geschlossene Flaeche aus Zuegen; an den Stossstellen Ecken (r = kleine Rundung wie bei gestanzter Folie)"""
    q=Polygon(np.concatenate([_weich(z)[:-1] for z in Z]));q=q if q.is_valid else q.buffer(0);return q.buffer(-r).buffer(2*r).buffer(-r) if r else q
def ei(cx,cy,a,b,n=2.35,schr=0.):
    t=np.linspace(0,2*math.pi,120,endpoint=False);c,s=np.cos(t),np.sin(t);y=b*np.sign(s)*np.abs(s)**(2/n);return Polygon(np.stack([cx+a*np.sign(c)*np.abs(c)**(2/n)+schr*y,cy+y],1))
def _s(x):
    U=(17.7,14.5);L=(0.,7.7);return af.translate(form([U,(17.6,17.4),(14.8,20.7),(9.2,21.9),(3.7,20.8),(.35,16.4),(1.5,12.4),(5.0,10.2),(9.2,8.8),(11.,7.3),(9.8,5.95),(6.8,6.2),(3.6,7.2),L],
        [L,(.3,4.3),(3.3,.75),(9.,-.45),(14.8,.75),(18.2,5.6),(16.9,10.2),(13.2,12.6),(9.,13.8),(7.2,15.),(8.3,16.4),(11.2,16.2),(14.,15.1),U],r=.25),x,0)
def _bein(x0,x1,v):
    """Zwischenraum zweier Staemme, oben rund"""
    r=(x1-x0)/2;return unary_union([box(x0,-2,x1,v-r),ei((x0+x1)/2,v-r,r,r,2.1)])
def _schulter(x0,x1,h,r):
    """Bogen, der rechts in den Stamm laeuft"""
    return unary_union([box(x0,0,x1-r,h),box(x0,0,x1,h-r),ei(x1-r,h-r,r,r,2.2)])
def wort():
    i=box(20.5,0,26.5,21.4);m=unary_union([box(29.4,0,35.6,21.4),_schulter(33.,45.2,21.9,4.6),_schulter(41.,55.9,21.9,5.2)]).difference(_bein(35.4,39.0,15.6)).difference(_bein(45.4,49.1,15.6))
    kerbe=lambda x:Polygon([(x-3.6,23.5),(x-2.5,21.9),(x,20.6),(x+2.5,21.9),(x+3.6,23.5)]);m=m.difference(kerbe(36.2)).difference(kerbe(45.8))
    n=unary_union([box(100.5,0,106.6,21.4),_schulter(104.,117.,21.9,5.4)]).difference(_bein(106.7,110.7,15.7)).difference(kerbe(107.2));o=ei(89.2,10.7,9.8,11.2,2.45).difference(ei(89.2,10.8,3.55,5.9,2.5));z=lambda g:g.buffer(-.25).buffer(.5).buffer(-.25)
    return unary_union([_s(0),z(i),z(m),_s(58.4),o,z(n)])
def ifa(h=3.6,b=.62):
    k=h/3.6;g=[LineString([(0,0),(0,3.6)]),LineString([(3.4,3.6),(1.5,3.6),(1.5,0)]),LineString([(1.5,1.9),(3.1,1.9)]),LineString([(4.0,0),(5.3,3.6),(6.6,0)]),LineString([(4.5,1.15),(6.1,1.15)])]
    g=unary_union([q.buffer(b/2/k,cap_style=2,join_style=2) for q in g]);g=af.translate(g,-3.3,-1.8);return af.scale(g,k,k,origin=(0,0))
def raute(x,y,r):return Polygon([(x,y-r),(x+r,y),(x,y+r),(x-r,y)])
def rauten(x):
    """volles Paar uebereinander, die dritte rechts davon als Rahmen mit IFA"""
    d=raute(x+9.9,11.2,8.3);return unary_union([raute(x,20.7,8.2),raute(x,1.7,8.2),d.difference(raute(x+9.9,11.2,7.3)).difference(unary_union([raute(x,20.7,8.9),raute(x,1.7,8.9)])),af.translate(ifa(3.5,.75),x+10.2,11.2)])
def typ():
    """Beinschild links vorn, Ursprung linke untere Ecke der Folie"""
    s1=form([(7.1,66.1),(8.2,69.),(10.4,71.2),(13.6,71.7)],[(13.6,71.7),(20.5,71.7)],[(20.5,71.7),(19.3,66.2)],[(19.3,66.2),(17.6,65.6),(14.,65.3)],[(14.,65.3),(7.1,65.2)],[(7.1,65.2),(7.1,66.1)])
    s2=form([(7.0,64.3),(14.6,64.5)],[(14.6,64.5),(18.4,63.6),(20.8,60.4),(20.5,57.2),(18.6,55.),(15.2,54.4)],[(15.2,54.4),(10.4,54.4)],[(10.4,54.4),(5.8,57.7)],[(5.8,57.7),(5.9,58.8)],[(5.9,58.8),(13.6,58.9)],[(13.6,58.9),(13.6,59.7)],[(13.6,59.7),(10.7,59.9)],[(10.7,59.9),(7.0,64.3)])
    r=form([(23.7,71.8),(31.6,71.8)],[(31.6,71.8),(35.2,70.2),(36.4,66.6),(35.6,63.),(32.8,60.8)],[(32.8,60.8),(37.9,55.2)],[(37.9,55.2),(28.0,55.2)],[(28.0,55.2),(22.9,60.4)],[(22.9,60.4),(23.2,64.9)],[(23.2,64.9),(29.2,65.0)],[(29.2,65.0),(29.2,65.75)],[(29.2,65.75),(23.3,65.7)],[(23.3,65.7),(23.7,71.8)])
    f1=form([(46.4,71.9),(58.4,71.9)],[(58.4,71.9),(57.5,66.0)],[(57.5,66.0),(55.4,66.55)],[(55.4,66.55),(45.6,66.75)],[(45.6,66.75),(46.4,71.9)])
    f2=form([(45.4,65.9),(53.,65.6)],[(53.,65.6),(57.0,64.2),(58.7,60.6),(57.8,57.),(55.2,55.3),(52.,55.)],[(52.,55.),(43.8,55.)],[(43.8,55.),(44.6,60.2)],[(44.6,60.2),(50.9,60.2)],[(50.9,60.2),(50.9,60.95)],[(50.9,60.95),(44.7,60.95)],[(44.7,60.95),(45.4,65.9)])
    o=ei(66.4,63.4,6.4,8.75,3.3,.10).difference(LineString([(65.9,60.1),(67.2,67.5)]).buffer(.62,cap_style=2))
    k=unary_union([box(0,0,6.,6.9),ei(5.2,5.05,2.5,1.85,2.6),ei(5.5,1.95,2.8,1.95,2.6)]).difference(unary_union([box(1.75,1.35,5.,2.65),ei(5.,2.,1.2,.65),box(1.75,4.35,4.8,5.55),ei(4.8,4.95,1.,.6)]));k=af.translate(af.affine_transform(k,[1,.10,0,1,0,0]),78.2,65.6);b=Polygon(k.buffer(1.15,join_style=2).exterior).difference(k)
    hohl=lambda P,r:Polygon(P).buffer(r,join_style=2,mitre_limit=20.).buffer(-r,resolution=24)                    # nur die einspringende Ecke runden
    a1=hohl([(16.7,41.9),(27.8,45.6),(37.6,40.2),(69.3,45.3),(78.0,38.2),(36.5,30.7)],2.5)
    a2=hohl([(7.0,37.1),(15.9,41.2),(34.7,30.0),(30.9,7.5),(23.2,12.1),(25.1,24.95),(7.0,36.4)],5.)
    a3=hohl([(36.,29.6),(79.0,37.1),(87.4,29.7),(43.1,21.7),(39.2,2.3),(32.0,6.8)],7.)
    return unary_union([s1,s2,r,f1,f2,o,b,a1,a2,a3])
def felder():return dict(typ=typ(),links=unary_union([wort(),rauten(128.6)]),rechts=unary_union([wort(),rauten(-21.6)]))
def relief(g,s,hoehe,bev=.35,mitte=True):
    """Flaeche mit Massstab s als erhabene Praegung: x Leserichtung, y hoch, z Hoehe -> Geo"""
    from moped_kit import ext,join
    g=af.scale(g,s,s,origin=(0,0));b=g.bounds;g=af.translate(g,-(b[0]+b[2])/2,-(b[1]+b[3])/2) if mitte else g;o=[]
    for q in(g.geoms if hasattr(g,'geoms') else [g]):q=q.simplify(.06);o.append(ext(np.array(q.exterior.coords)[:-1],-.6,hoehe,bev,[np.array(h.coords)[:-1] for h in q.interiors],k=1,bot=False))
    return join(o)
# ---------------------------------------------------------------- Abziehbild
def dekor_sr50(name='dekor_sr50.png'):
    import cv2;from PIL import Image;from scipy import ndimage as ni
    aus=os.environ.get('ZT_AUS')
    if not aus:from moped_tex import OUT as aus,stub
    K=4;W,H=int(AW*PX),int(AH*PX);A=np.zeros((H*K,W*K),np.uint8);F=16
    for n,g in felder().items():
        (u0,v0,u1,v1),(x,y)=FELD[n];b=g.bounds;assert b[0]>u0+1.5 and b[1]>v0+1.5 and b[2]<u1-1.5 and b[3]<v1-1.5,(n,b)      # Schrift bleibt mindestens 1.5 mm im Feld
        P=lambda c:np.round((np.stack([np.array(c)[:,0]-u0+x,v1-np.array(c)[:,1]+y],1)*PX*K-.5)*F).astype(np.int32)
        for q in(g.geoms if hasattr(g,'geoms') else [g]):cv2.fillPoly(A,[P(q.exterior.coords)]+[P(h.coords) for h in q.interiors],255,cv2.LINE_8,4)
    a=cv2.resize(A,(W,H),interpolation=cv2.INTER_AREA);a[:4]=a[-4:]=0;a[:,:4]=a[:,-4:]=0
    o=np.empty((H,W,4),np.uint8);o[...,:3]=(240,240,234);o[...,3]=a;Image.fromarray(o).save(aus+name,optimize=True)      # Farbe ueberall gleich: kein dunkler Saum in den Mipmaps
    if not os.environ.get('ZT_AUS'):stub(name)
if __name__=='__main__':sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));dekor_sr50()
