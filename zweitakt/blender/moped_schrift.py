#!/usr/bin/env python3
"""Schriftzuege der S-Reihe, selbst aus Flaechen gezeichnet (keine Bild- oder Logodatei): Tankschrift, Kennzeichen am Seitendeckel.
Masse in mm, u nach rechts (Leserichtung), w nach oben. Liefert shapely-Flaechen: moped_tex.dekor malt sie, moped_s51_blech setzt sie als Relief auf.
  wort() -> (Buchstaben, Umrissflaeche)   zeichen('B') -> {'feld','weiss','farbe'}   relief(flaeche,hoehe,tiefe) -> Geo"""
import math,numpy as np
from shapely.geometry import Polygon,LineString,Point,box,MultiPolygon
from shapely.ops import unary_union
from shapely import affinity as af
def _bogen(P,n=90):
    """weiche Kurve durch Punkte"""
    from scipy.interpolate import splprep,splev
    P=np.asarray(P,float);t,_=splprep(P.T,s=0,k=3);return np.stack(splev(np.linspace(0,1,n),t),1)
def _rund(g,r):return g.buffer(-r).buffer(2*r).buffer(-r) if r>0 else g
def _ei(cx,cy,a,b,n=2.35):
    t=np.linspace(0,2*math.pi,96,endpoint=False);c,s=np.cos(t),np.sin(t);return Polygon(np.stack([cx+a*np.sign(c)*np.abs(c)**(2/n),cy+b*np.sign(s)*np.abs(s)**(2/n)],1))
def _s(x):
    c=_bogen([(32.6,28.4),(30.6,33.4),(25.6,36.6),(18.0,37.2),(11.4,35.8),(7.4,31.6),(8.6,26.4),(14.0,23.4),(21.0,21.2),(27.6,18.2),(30.6,13.0),(28.2,8.0),(21.6,5.4),(14.6,5.2),(9.4,6.8),(6.4,10.4)])
    d=LineString(c).buffer(6.6,cap_style=2,resolution=12);return af.translate(_rund(d,.5),x,0)
def _stamm(x,b,h,fahne=3.0):
    g=box(x,0,x+b,h);return unary_union([g,Polygon([(x-fahne,h),(x+1,h),(x+1,h-10.5),(x-fahne,h-9)])]) if fahne else g
def _boegen(x,staemme,b,h,r):
    """m und n: Staemme x+i, oben mit Schultern verbunden"""
    g=[_stamm(x,b,h)]
    for i in range(1,len(staemme)):
        a,e=x+staemme[i-1],x+staemme[i]+b;o=box(a+b*.4,0,e,h+.8);k=box(e-r,h+.8-r,e+1,h+2).difference(_ei(e-r,h+.8-r,r,r,2.1));o=o.difference(k);l=a+b;w=x+staemme[i]-l;loch=unary_union([box(l,-1,l+w,h-11.5),_ei(l+w/2,h-11.5,w/2,w*.62,2.1)]);g.append(o.difference(loch))
        if i>1:pass
    lo=unary_union([unary_union([box(x+staemme[i-1]+b,-1,x+staemme[i],h-11.5),_ei((x+staemme[i-1]+b+x+staemme[i])/2,h-11.5,(staemme[i]-staemme[i-1]-b)/2,(staemme[i]-staemme[i-1]-b)*.62,2.1)]) for i in range(1,len(staemme))])
    return unary_union(g).difference(lo)
def wort():
    """'simson' in fetter runder Kleinschrift, x-Hoehe 42, Breite 207: Liste der Buchstabenflaechen"""
    i=_stamm(39.5,10.6,42.2);m=_boegen(57.2,(0,18.1,36.2),10.4,41.6,10.5);n=_boegen(177.0,(0,20.0),10.8,41.6,12);o=_ei(155.4,21.0,18.9,22.6).difference(_ei(155.4,21.0,5.7,11.6,2.2));return [_s(0),i,m,_s(101.2),o,n]
def wort_folie(v=(7.4,-6.8),rand=2.9):
    """-> (weisse Schrift, schwarzer Schlagschatten, heller Folienrand)"""
    w=unary_union(wort());s=af.translate(w,*v);f=unary_union([w,s]).buffer(rand,resolution=10);f=Polygon(max(f.geoms,key=lambda q:q.area).exterior) if f.geom_type!='Polygon' else Polygon(f.exterior);return w,s.difference(w),_rund(f,1.2)
def _linie(P,b,r):
    """Band der Breite b mit Eckradius r, Enden gerade"""
    from moped_kit import fillet
    return LineString(fillet(P,r,8)).buffer(b/2,cap_style=2,resolution=8)
def _ziffer(t,h):
    if t=='5':return _rund(unary_union([box(1.5,h-4.6,12.6,h),box(1.5,h*.46,5.6,h),_linie([(1.5,h*.46+2.0),(10.4,h*.46+2.0),(10.4,2.1),(0,2.1)],4.3,3.4)]),.25)
    if t=='0':return _linie([(6.5,2.1),(10.6,2.1),(10.6,h-2.1),(2.1,h-2.1),(2.1,2.1),(6.5,2.1)],4.3,3.2)
    return unary_union([box(4.6,0,9.0,h),Polygon([(0,h-6.6),(0,h-3.2),(4.6,h),(6,h),(6,h-6.6)])])                         # 1
def _kopf(t,b=25.,h=25.5,s=6.0):
    """grosser Buchstabe rechts oben: B oder E"""
    if t=='E':return unary_union([box(0,0,s,h),box(0,0,b-2,s*.86),box(0,h/2-s*.40,b-4,h/2+s*.40),box(0,h-s*.86,b-1,h)])
    a=_rund(Polygon([(0,0),(b-3.4,0),(b,3.4),(b,h*.44),(b-2.2,h*.52),(b-.6,h*.58),(b-.6,h-3),(b-3.6,h),(0,h)]),1.0);return a.difference(_rund(box(s,s*.80,b-s*.95,h*.40),1.4)).difference(_rund(box(s,h*.60,b-s*1.05,h-s*.76),1.3))
def zeichen(b='B',zahl='51',neig=.20):
    """Aufkleber am Seitendeckel: grosses S aus zwei Linien, Zahl, Querstrich, Buchstabe. Ursprung: Fusspunkt des S links unten"""
    A=_linie([(57.5,52.6),(12.6,52.6),(12.6,23.4),(48.2,23.4),(48.2,12.0),(8.4,12.0)],4.9,7.2);B=_linie([(57.0,43.0),(22.0,43.0),(22.0,33.0),(58.0,33.0),(58.0,2.5),(7.6,2.5)],4.9,6.6)
    z=unary_union([af.translate(_ziffer(zahl[0],25.4),61.5,40.6),af.translate(_ziffer(zahl[1],25.4),76.4 if zahl[1]=='1' else 77.6,40.6)]);q=box(8.6,71.4,96.6,75.4);k=af.translate(_kopf(b),63.5,78.6)
    w=unary_union([A,B,z,q,k.buffer(1.5,join_style=2)]);f=k
    feld=unary_union([unary_union([A,B]).buffer(3.6,join_style=1),Polygon([(6,0),(60,0),(60,30),(58,55),(12,55),(11,20)]),box(8.6,71.4,96.6,75.4).buffer(2.8),box(33,36,95.5,76),k.buffer(4.6,join_style=1),box(62,70,92,82)]).buffer(1.6).buffer(-1.6)
    s=lambda g:af.affine_transform(g,[1,neig,0,1,0,0]);return dict(feld=s(feld),weiss=s(w.difference(f)),farbe=s(f))
def zeichen_wort(zahl='51',neig=.20):
    """Fassung mit Wortzeile (electronic / ENDURO) auf schwarzem Balken ueber dem weissen Strich; das Wort selbst malt moped_tex"""
    z=zeichen('B',zahl,0.);w=unary_union([z['weiss']]).difference(box(-5,77,130,120)).difference(box(-5,68,130,120));l=box(8.2,70.2,97.5,73.4);w=unary_union([w,l])
    A=w.intersection(box(-5,-5,61,68)).buffer(3.6,join_style=1);feld=unary_union([A,Polygon([(6,0),(60,0),(60,30),(58,55),(12,55),(11,20)]),box(33,34.5,97.5,72),box(5.6,67.6,100,90.4)]).buffer(1.2).buffer(-1.2)
    s=lambda g:af.affine_transform(g,[1,neig,0,1,0,0]);return dict(feld=s(feld),weiss=s(w),farbe=Polygon())
def zeichen_s50(neig=.17):
    """grosses blaues B, rechts oben klein S50; Ursprung Fusspunkt des B links unten"""
    k=_kopf('B',46.,41.,10.);k=af.translate(k,5.5,5.5);d=lambda t,x:af.translate(af.scale(_ziffer(t,25.4),.60,.64,origin=(0,0)),x,38.5)
    s_=af.translate(af.scale(unary_union([_linie([(13,22.2),(2.1,22.2),(2.1,13.0),(11.2,13.0),(11.2,2.1),(0,2.1)],4.3,3.2)]),.80,.44,origin=(0,0)),52.6,43.4);s=unary_union([s_,d('5',64.6),d('0',74.4)]);r=k.buffer(2.4,join_style=2,mitre_limit=2.)
    r=Polygon(r.exterior,[h for h in r.interiors]);feld=unary_union([Polygon(r.exterior).buffer(3.0,join_style=1),box(49.5,35.4,85.6,58.0).buffer(1.2)]).buffer(1.5).buffer(-1.5);w=unary_union([r.difference(k),s]);g=lambda q:af.affine_transform(q,[1,neig,0,1,0,0]);return dict(feld=g(feld),weiss=g(w),farbe=g(k))
def relief(g,hoehe,tiefe,bev=.25,mitte=True):
    """Flaeche (x-Hoehe 42) auf Schrifthoehe skalieren und als erhabene Platte ausziehen; lokale Ebene xy, Achse +z"""
    from moped_kit import ext,join,ccw
    s=hoehe/42.;g=af.scale(g,s,s,origin=(0,0));b=g.bounds
    if mitte:g=af.translate(g,-(b[0]+b[2])/2,-(b[1]+b[3])/2)
    o=[]
    for q in(g.geoms if hasattr(g,'geoms') else [g]):
        q=q.simplify(.05*max(1,hoehe/12.)*42/42);q=q if q.geom_type=='Polygon' else max(q.geoms,key=lambda t:t.area)
        if q.area<.02:continue
        o.append(ext(np.array(q.exterior.coords)[:-1],0,tiefe,bev,[np.array(h.coords)[:-1] for h in q.interiors],k=1,bot=False))
    return join(o)
def abrieb(g,menge=.1,seed=3,korn=1.6):
    """Abnutzung: kleine Fehlstellen aus der Flaeche schneiden, am Rand mehr als innen"""
    r=np.random.default_rng(seed);x0,y0,x1,y1=g.bounds;n=int(menge*(x1-x0)*(y1-y0)/korn**2);rand=g.boundary;L=[]
    for _ in range(n):
        p=Point(r.uniform(x0,x1),r.uniform(y0,y1));k=korn*r.lognormal(-.7,.55)*(1.5 if rand.distance(p)<korn else .7)
        a=np.sort(r.uniform(0,2*math.pi,7));L.append(Polygon(np.stack([p.x+k*np.cos(a)*r.uniform(.5,1.4,7),p.y+k*np.sin(a)*r.uniform(.4,1.,7)],1)).buffer(0))
    return g.difference(unary_union(L)) if L else g
if __name__=='__main__':
    from PIL import Image,ImageDraw
    k=6;im=Image.new('RGB',(1500,900),(232,69,42));d=ImageDraw.Draw(im)
    def mal(g,f,x,y,k=k):
        for q in(g.geoms if hasattr(g,'geoms') else [g]):
            d.polygon([(x+a*k,y-b*k) for a,b in q.exterior.coords],fill=f)
            for h in q.interiors:d.polygon([(x+a*k,y-b*k) for a,b in h.coords],fill=(28,28,30))
    w,s,f=wort_folie();mal(f,(200,206,216),60,340);mal(s,(26,26,28),60,340);mal(w,(246,247,248),60,340)
    for i,(b,z) in enumerate((('B','51'),('E','51'),('B','50'))):
        q=zeichen(b,z);mal(q['feld'],(26,26,28),40+i*480,860,3.6);mal(q['weiss'],(244,244,240),40+i*480,860,3.6);mal(q['farbe'],(120,205,225),40+i*480,860,3.6)
    im.save('/tmp/claude-0/s/774785565310/scratchpad/shots/real_s51/schrift.png')
