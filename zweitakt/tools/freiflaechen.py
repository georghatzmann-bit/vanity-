"""Grundstuecke der Wahrzeichen (McDonald's, Tankstellen, Haendler ...): dort stellen Kleinkram und Natur nichts auf.
Quelle: game/assets/models/wahrzeichen/freiflaechen.json = {name: [[[x,z],...], ...]} in Weltkoordinaten; wird bei jedem Aufruf frisch gelesen.
    from freiflaechen import belegt, linie_belegt
    maske = belegt(x, z, rand=.3)        # x, z Zahl oder Feld -> bool (True = nichts platzieren)
    linie_belegt((x0,z0),(x1,z1))        # Zaunfeld, Hecke, Leitplanke
"""
import json,os
import numpy as np,shapely
from shapely.geometry import LineString,Polygon
from shapely.ops import unary_union
PFAD=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','game','assets','models','wahrzeichen','freiflaechen.json')
_stand=None;_flaeche=None
def flaeche(ohne=()):
    """alle Freiflaechen als eine shapely-Flaeche (leer, falls die Datei fehlt)"""
    global _stand,_flaeche
    if not os.path.exists(PFAD):return Polygon()
    s=(os.path.getmtime(PFAD),tuple(ohne))
    if s!=_stand:
        d=json.load(open(PFAD,encoding='utf-8'))
        _flaeche=unary_union([Polygon(p).buffer(0) for k,v in d.items() if k not in ohne for p in v if len(p)>2]);_stand=s
    return _flaeche
def belegt(x,z,rand=.3,ohne=()):
    f=flaeche(ohne);f=f.buffer(rand) if rand else f;shapely.prepare(f)
    m=shapely.contains_xy(f,np.asarray(x,float),np.asarray(z,float));return bool(m) if np.ndim(x)==0 else m
def linie_belegt(a,b,rand=.3,ohne=()):return flaeche(ohne).buffer(rand).intersects(LineString([a,b]))
if __name__=='__main__':
    print('Flaeche m2',round(flaeche().area),'| Laterne Haendler',belegt(-246.3,1249.5),'| Baum Schmiede',belegt(-77.8,351.6),'| Marktplatz-Start frei',not belegt(15,975),'| Feld',belegt([-246.3,900.],[1249.5,-300.]))
