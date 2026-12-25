"""Mitte der gebauten Fahrbahn fuer die Wegsuche -> game/data/strassen_linie.json   (nach jeder Aenderung an map.json oder an smooth() in ground_net.py neu rechnen: python3 tools/bake_linie.py)
Der Bodenbauer rundet Strassenkurven. Die Rohpunkte in map.json liegen in weiten Kurven bis 8 m neben der gebauten Fahrbahn, dort fuehrte die Weglinie in Zaeune (Steinkauzweg, Uhuweg, Falkenweg ...).
Stellenweise schwingt die gebaute Fahrbahn so weit aus, dass ein Haus darauf steht (Uhuweg, Steinkauzweg, Elfenweg). Dort biegt frei() die Weglinie um das Haus. Geht das nicht, meldet das Werkzeug "ZU": Stelle dann in ZUGEBAUT (strecke.gd) eintragen.
{"kleiner Knoten,grosser Knoten": [x, z, x, z, ...]}  Zwischenpunkte vom kleinen zum grossen Knoten, nur wo die gerade Verbindung mehr als AB Meter danebenliegt"""
import heapq,json,math,os
import numpy as np
from shapely import LineString,Point,Polygon,STRtree
import ground_net
AB=.35
FAHRBAR=('secondary','tertiary','residential','living_street','service','track')      # wie KLASSE in game/scripts/jobs/strecke.gd
G=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','game','data')
def linie(m):
    o={};gut={(min(a,b),max(a,b)) for r in m['roads'] if r['k'] in FAHRBAR for a,b in zip(r['p'],r['p'][1:])}
    for c in ground_net.chains(m,None):
        for (u,a),(v,b) in zip(c['nodes'],c['nodes'][1:]):
            q=c['p'][a:b+1]
            if len(q)<3 or (min(u,v),max(u,v)) not in gut:continue
            g=LineString([q[0],q[-1]])
            if max(g.distance(Point(p)) for p in q)<AB:continue
            z=[p for p in LineString(q).simplify(.06).coords][1:-1]
            if u>v:z=z[::-1]
            o['%d,%d'%(min(u,v),max(u,v))]=[round(float(w),2) for p in z for w in p]
    return o
HAUS,DING,RASTER,RAND=1.15,.75,.5,16.      # Abstand der Linie zu Hauswand bzw. Zaun, Tonne, Baum; Suchraster; so weit vor und nach dem Haus darf der Bogen anfangen
ENG=(1.,.75,.6)                            # geht es so nicht, dann naeher dran (Anteil der Abstaende)
def hindernisse():
    """Haeuser aus den Karten-Daten, dazu Zaeune, Tonnen und Baeume, wenn die Stadt schon gebacken ist"""
    o=[]
    for b in json.load(open(G+'/buildings_meta.json')):
        if len(b['p'])>2 and b.get('f') not in(1610,1800):o.append((Polygon(b['p']).buffer(0),HAUS))      # 1800 Bruecke, 1610 offenes Dach: da kommt man durch
    D=G+'/../baked'
    if os.path.exists(D+'/props.json'):
        k=json.load(open(D+'/props.json'));mod=json.load(open(G+'/../assets/models/kleinkram/kleinkram.json'));A=np.fromfile(D+'/props.bin','<f4',k['n']*16).reshape(-1,16)
        for t,h in k['types'].items():
            for c in mod[t]['col'] if t in mod else ():
                if c[3]-(c[6]if c[0]=='b' else c[5])/2>1.9:continue
                a,b=(c[4]/2,c[5]/2) if c[0]=='b' else (c[4],c[4]);L=np.array([(c[1]+x*a,c[2]+y*b) for x,y in((1,1),(-1,1),(-1,-1),(1,-1))])
                for M in A[h['o']:h['o']+h['n']]:o.append((Polygon(np.c_[M[0]*L[:,0]-M[2]*L[:,1]+M[3],M[8]*L[:,0]-M[10]*L[:,1]+M[11]]),DING))
    else:print('Hinweis: ohne gebackene Stadt nur Haeuser geprueft')
    if os.path.exists(D+'/natur/staemme.bin'):
        for x,_,z,r in np.fromfile(D+'/natur/staemme.bin',np.float32)[96*128+1:].reshape(-1,4):o.append((Point(x,z).buffer(max(float(r),.05),quad_segs=2),DING))
    return o
def suche(g,a,b,T,H,e=1.):
    """billigster Weg von a nach b (Meter auf der Linie g): kurz, nah an der Fahrbahn, frei"""
    A,B=np.array(g.interpolate(a).coords[0]),np.array(g.interpolate(b).coords[0]);teil=LineString([g.interpolate(a+(b-a)*i/40) for i in range(41)]);frei={}
    def kost(c):
        if c not in frei:
            p=Point(A[0]+c[0]*RASTER,A[1]+c[1]*RASTER);d=teil.distance(p);z=0. if d<14. else math.inf
            if z==0.:
                for i in T.query(p,predicate='dwithin',distance=HAUS):
                    if H[i][0].distance(p)<H[i][1]*e:z=math.inf;break
            frei[c]=z if z else 1.+.12*max(0.,d-1.)
        return frei[c]
    ziel=tuple(np.round((B-A)/RASTER).astype(int));q=[(0.,(0,0))];von={(0,0):None};best={(0,0):0.}
    while q:
        k,c=heapq.heappop(q)
        if c==ziel:
            w=[]
            while c is not None:w.append((A[0]+c[0]*RASTER,A[1]+c[1]*RASTER));c=von[c]
            return LineString([A,*w[::-1][1:-1],B]) if len(w)>2 else LineString([A,B])
        if k>best[c]:continue
        for dx in(-2,-1,0,1,2):
            for dy in(-2,-1,0,1,2):
                if math.gcd(dx,dy)!=1:continue
                n=(c[0]+dx,c[1]+dy);f=k+math.hypot(dx,dy)*RASTER*kost(n)
                if f<best.get(n,math.inf):best[n]=f;von[n]=c;heapq.heappush(q,(f,n))
def frei(m,o):
    """biegt die Linie um Haeuser, die auf der gebauten Fahrbahn stehen"""
    H=hindernisse();T=STRtree([h[0] for h in H]);fertig=set();n=[q[:2] for q in m['nodes']]
    for r in m['roads']:
        if r['k'] not in FAHRBAR or r.get('b') or r.get('t'):continue
        for u,v in zip(r['p'],r['p'][1:]):
            u,v=min(u,v),max(u,v)
            if (u,v) in fertig or u==v:continue
            fertig.add((u,v));k='%d,%d'%(u,v);z=o.get(k,[]);g=LineString([n[u],*zip(z[::2],z[1::2]),n[v]])
            s=[a for a in np.arange(0,g.length,.5) if any(H[i][1]==HAUS and H[i][0].distance(g.interpolate(a))<.6 for i in T.query(g.interpolate(a),predicate='dwithin',distance=.6))]
            if not s or min(H[i][0].distance(g.interpolate(a)) for a in s for i in T.query(g.interpolate(a),predicate='dwithin',distance=.6) if H[i][1]==HAUS)>.3 or abs(n[u][0])>1500 or abs(n[u][1])>2000:continue
            a,b=max(0.,s[0]-RAND),min(g.length,s[-1]+RAND);w=None
            for e in ENG:
                w=suche(g,a,b,T,H,e)
                if w is not None:break
            p=g.interpolate((s[0]+s[-1])/2);print('%-16s %s (%.0f, %.0f) %.0f m im Haus: %s'%(r.get('n') or r['k'],k,p.x,p.y,s[-1]-s[0]+.5,'ZU' if w is None else 'Umweg %.0f statt %.0f m, Platz %d %%'%(w.length,b-a,e*100)))
            if w is None:continue
            w=w.simplify(.3);c=np.array(w.coords)
            for _ in range(2):c=np.vstack([c[:1],np.stack([c[:-1]*.75+c[1:]*.25,c[:-1]*.25+c[1:]*.75],1).reshape(-1,2)[1:-1],c[-1:]])      # Ecken runden
            vor=[q for q in g.coords[1:-1] if g.project(Point(q))<a];nach=[q for q in g.coords[1:-1] if g.project(Point(q))>b]
            l=LineString([n[u],*vor,*(c if a>0. else c[1:]),*nach,n[v]]).simplify(.08);o[k]=[round(float(x),2) for q in l.coords[1:-1] for x in q]
if __name__=='__main__':
    m=json.load(open(G+'/map.json'));o=linie(m);frei(m,o)
    with open(G+'/strassen_linie.json','w') as f:json.dump(o,f,separators=(',',':'))
    print('%d Strassenstuecke mit Bogen, %d Punkte, %d kB'%(len(o),sum(len(q)//2 for q in o.values()),os.path.getsize(G+'/strassen_linie.json')//1024))
