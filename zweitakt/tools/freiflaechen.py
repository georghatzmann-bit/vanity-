"""Wo nichts stehen darf: Grundstuecke der Wahrzeichen (McDonald's, Tankstellen, Haendler ...) und die Fahrspur aller befahrbaren Strassen und Wege.
Kleinkram, Natur und parkende Autos fragen beides hier ab. FESTE REGEL: nichts Festes in der Fahrspur (class Fahrspur, unten).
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
# ---------------------------------------------------------------- Fahrspur
# Alles, worauf man mit dem Moped faehrt. Fussweg, Pfad und Treppe gehoeren nicht dazu.
STRASSEN=('motorway','motorway_link','secondary','tertiary','residential','unclassified','living_street','busway','service');WEGE=('track',)
class Fahrspur:
    """Fahrbahnflaechen Stueck fuer Stueck (Mittellinie, Breite aus dem Strassennetz). Bruecken und Tunnel fehlen, dort liegt etwas anderes darunter oder darueber.
    abstand(formen) -> Meter bis zur naechsten Fahrbahn, 0 = steht darin. Feldwege zaehlen .2 m schmaler (Baeume am Waldweg duerfen naeher stehen)"""
    def __init__(s,ch=None):
        if ch is None:
            f=os.path.join(os.environ.get('ZT_RAW','/tmp/claude-0/s/774785565310/scratchpad'),'boden','net.pkl')
            if os.path.exists(f):import pickle;ch=pickle.load(open(f,'rb'))['ch']
            else:
                m=json.load(open(os.path.join(os.path.dirname(PFAD),'..','..','..','data','map.json')));n=np.array(m['nodes'],float)[:,:2]
                ch=[dict(k=r['k'],p=n[r['p']],w=np.full(len(r['p']),float(r['w'])),br=[bool(r.get('b'))],tu=[bool(r.get('t'))]) for r in m['roads']]
        g=[];s.quer=[]
        for c in ch:
            if c['k'] not in STRASSEN+WEGE:continue
            p,w=c['p'],c['w']
            for i in range(len(p)-1):
                if c['br'][min(i,len(c['br'])-1)] or c['tu'][min(i,len(c['tu'])-1)]:continue
                b=max(w[i],w[i+1])/2-(.2 if c['k'] in WEGE else 0.);g.append(LineString(p[i:i+2]).buffer(b,quad_segs=4));l=float(np.hypot(*(p[i+1]-p[i])))
                if c['k'] in STRASSEN and l>.05:
                    t=(p[i+1]-p[i])/l
                    for u in np.arange(0,l,1.):s.quer.append((p[i]+t*u,np.array([-t[1],t[0]]),w[i]/2))
        s.g=np.array(g,object);s.T=shapely.STRtree(s.g)
    def abstand(s,formen,weit=6.):
        formen=np.atleast_1d(np.array(formen,object));o=np.full(len(formen),float(weit));a,b=s.T.query(formen,predicate='dwithin',distance=weit)
        np.minimum.at(o,a,shapely.distance(formen[a],s.g[b]));return o
    def engstellen(s,autos,frei=2.2):
        """Nummern der Autos, neben denen auf der Fahrbahn an einer Stelle weniger als `frei` Meter am Stueck bleiben"""
        T=shapely.STRtree(autos);weg=set();L=np.array([LineString([p-n*h,p+n*h]) for p,n,h in s.quer],object);a,b=T.query(L,predicate='intersects');je={}
        for i,j in zip(a,b):je.setdefault(int(i),[]).append(int(j))
        for i,js in je.items():
            js=[j for j in js if j not in weg]
            while js:
                p,n,h=s.quer[i];r=L[i].difference(unary_union([autos[j] for j in js]));m=max((q.length for q in getattr(r,'geoms',[r]) if not q.is_empty),default=0.)
                if m>=min(frei,2*h-.3):break
                j=max(js,key=lambda q:L[i].intersection(autos[q]).length);weg.add(j);js.remove(j)
        return weg
if __name__=='__main__':
    print('Flaeche m2',round(flaeche().area),'| Laterne Haendler',belegt(-246.3,1249.5),'| Baum Schmiede',belegt(-77.8,351.6),'| Marktplatz-Start frei',not belegt(15,975),'| Feld',belegt([-246.3,900.],[1249.5,-300.]))
