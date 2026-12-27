# OSM -> map.json. (c) OpenStreetMap-Mitwirkende, ODbL
import json,math,re
X0,Y0,W,H=488400,5404700,3072,4096
OUT=__import__('os').environ.get('ZT_OUT','./out/alt/')
def utm(lat,lon,z=32):
    a=6378137;f=1/298.257222101;k=.9996;e2=f*(2-f);ep=e2/(1-e2)
    p=math.radians(lat);l=math.radians(lon-(z*6-183))
    N=a/math.sqrt(1-e2*math.sin(p)**2);T=math.tan(p)**2;C=ep*math.cos(p)**2;A=math.cos(p)*l
    M=a*((1-e2/4-3*e2**2/64-5*e2**3/256)*p-(3*e2/8+3*e2**2/32+45*e2**3/1024)*math.sin(2*p)+(15*e2**2/256+45*e2**3/1024)*math.sin(4*p)-(35*e2**3/3072)*math.sin(6*p))
    return 5e5+k*N*(A+(1-T+C)*A**3/6), k*(M+N*math.tan(p)*(A*A/2+(5-T+9*C+4*C*C)*A**4/24))
# Wohnstrassen ohne Tempoangabe in der Karte: laut Tempoplan im Fussverkehrskonzept der Stadt in der Tempo-30-Zone
ZONE30='Alemannenstraße,Frankenstraße,Habichtweg,Keltenstraße,Sperberweg,Untere Dickenbergstraße,Schmale Straße,Eulenstraße,Birkenstraße,Panoramastraße,Förichstraße,Rapunzelweg,Seitenstraße,Kirchstraße,Falkenweg,Bachstraße,Drosselweg,Grabenstraße'.split(',')
E=json.load(open('osm/osm.json'));N={x['id']:x for x in E if x['type']=='node'};Wy={x['id']:x for x in E if x['type']=='way'}
def xz(n):
    e,no=utm(n['lat'],n['lon']);return (round(e-X0-W/2,2),round(-(no-Y0-H/2),2))
def ins(p,m=-20):return abs(p[0])<W/2+m and abs(p[1])<H/2+m
def num(s,d=None):
    try:return float(re.match(r'[\d.]+',s.replace(',','.'))[0])
    except Exception:return d
WID=dict(motorway=11.5,motorway_link=6,secondary=7,tertiary=6,residential=5.4,living_street=5,unclassified=5,service=4,track=2.8,footway=1.8,path=1.4,steps=1.8,busway=4,rest_area=5)
nid={};nodes=[];roads=[]
def nn(i):
    if i not in nid:nid[i]=len(nodes);nodes.append(xz(N[i]))
    return nid[i]
for w in Wy.values():
    t=w.get('tags',{});hw=t.get('highway')
    if hw not in WID or t.get('area')=='yes':continue
    ns=[i for i in w['nodes'] if i in N];seg=[]
    def flush(seg):
        if len(seg)<2:return
        wd=num(t.get('width',''),None);d=WID[hw]
        if hw in('residential','secondary','tertiary','living_street','unclassified') and wd:wd=max(wd,3.6 if hw!='secondary' else 6)
        ln=num(t.get('lanes',''),None)
        if hw=='motorway' and ln:wd=ln*3.65+3.2
        if hw=='secondary' and ln and ln>2:wd=ln*3.2
        ow=1 if t.get('oneway')=='yes' or hw=='motorway' or t.get('junction')=='roundabout' else (-1 if t.get('oneway')=='-1' else 0)
        r=dict(k=hw,w=round(wd or d,1),p=[nn(i) for i in seg])
        if t.get('name'):r['n']=t['name']
        if t.get('ref'):r['r']=t['ref']
        if ow:r['o']=ow
        if ln:r['l']=int(ln)
        ms=num(t.get('maxspeed',''),None)
        if ms:r['v']=int(ms)
        elif hw=='residential' and t.get('name') in ZONE30:r['v']=30
        if t.get('bridge')=='yes':r['b']=1
        if t.get('tunnel')=='yes':r['t']=1
        if t.get('junction')=='roundabout':r['j']=1
        if t.get('sidewalk') in('both','left','right'):r['s']={'both':3,'left':1,'right':2}[t['sidewalk']]
        elif t.get('sidewalk')=='no':r['s']=0
        sf=t.get('surface','')
        r['f']={'asphalt':0,'concrete':0,'paved':0,'paving_stones':1,'sett':1,'cobblestone':1,'gravel':2,'fine_gravel':2,'compacted':2,'unpaved':2,'ground':3,'dirt':3,'grass':3,'earth':3}.get(sf,{'track':2,'path':3}.get(hw,0))
        if hw=='service' and t.get('service'):r['sv']=t['service']
        if t.get('access') in('private','no'):r['pr']=1
        roads.append(r)
    for i in ns:
        if ins(xz(N[i])):seg.append(i)
        else:flush(seg);seg=[]
    flush(seg)
def ring(w):return [xz(N[i]) for i in w['nodes'] if i in N]
areas=[];pois=[];addr=[];lines=[];pts=[]
KEEP={'amenity','shop','tourism','historic','leisure','healthcare'}
for x in E:
    t=x.get('tags',{})
    if not t:continue
    if x['type']=='node':c=xz(x)
    elif x['type']=='way':
        q=ring(x)
        if not q:continue
        c=(round(sum(a for a,b in q)/len(q),1),round(sum(b for a,b in q)/len(q),1))
    else:continue
    if not ins(c):continue
    if 'addr:housenumber' in t and 'addr:street' in t:addr.append([t['addr:street'],'',c[0],c[1]])      # Hausnummern kommen nicht ins Spiel
    if t.get('name') and KEEP&set(t) and t.get('leisure')!='nature_reserve' and t.get('tourism')!='information' or t.get('amenity') in('fire_station','police'):
        k=t.get('amenity') or t.get('shop') or t.get('tourism') or t.get('historic') or t.get('leisure') or t.get('healthcare')
        pois.append([t.get('name') or {'fire_station':'Feuerwehr Heimsheim','police':'Polizei'}[k],k,c[0],c[1]])
    if x['type']=='way' and len(x['nodes'])>3 and x['nodes'][0]==x['nodes'][-1]:
        k=None
        if t.get('amenity') in('parking','parking_space'):k='P'
        elif t.get('natural')=='water' or t.get('landuse')=='basin' or t.get('leisure')=='swimming_pool':k='W'
        elif t.get('leisure')=='pitch':k='S:'+t.get('sport','').split(';')[0]
        elif t.get('leisure')=='playground':k='Y'
        elif t.get('landuse')=='forest':k='F'
        elif t.get('landuse')=='farmland':k='A'
        elif t.get('landuse') in('meadow','orchard'):k='M'
        elif t.get('power')=='generator' or t.get('plant:source')=='solar':k='O'
        elif t.get('amenity')=='prison':k='J'
        elif t.get('landuse')=='cemetery':k='C'
        if k:areas.append([k,q])
    if x['type']=='way' and t.get('barrier') in('wall','fence','hedge','guard_rail','retaining_wall','cable_barrier','jersey_barrier','city_wall'):lines.append([t['barrier'],num(t.get('height',''),0) or 0,q])
    if x['type']=='way' and t.get('man_made')=='gantry':lines.append(['gantry',0,q])
    if x['type']=='way' and t.get('waterway')=='stream':lines.append(['stream',0,q])
    if x['type']=='node':
        k=None
        for a,b in(('highway','bus_stop'),('highway','crossing'),('highway','give_way'),('highway','traffic_signals'),('highway','stop'),('amenity','bench'),('amenity','waste_basket'),('amenity','fountain'),('amenity','post_box'),('barrier','bollard'),('traffic_sign','city_limit'),('man_made','mast'),('man_made','chimney'),('man_made','tower'),('amenity','charging_station'),('historic','wayside_shrine')):
            if t.get(a)==b:k=b
        if t.get('traffic_sign','').startswith('DE:') and not k:k='sign:'+t['traffic_sign'][3:]
        if k:pts.append([k,c[0],c[1]]+([t['name']] if t.get('name') else [])+([t.get('crossing','')] if k=='crossing' else []))
cars=[[round(a-W/2,1),round(b-H/2,1),c] for a,b,c in json.load(open('out/cars.json'))]
d=dict(size=[W,H],origin=[X0,Y0],nodes=nodes,roads=roads,areas=areas,pois=pois,addr=addr,lines=lines,pts=pts,cars=cars)
import strassen_korrektur as sk_                                       # von Hand berichtigte Strassen (daten/boden.json "strassen")
sk_.anwenden(d,json.load(open(sk_.os.path.join(sk_.W,'daten','boden.json')))['strassen'])
s=json.dumps(d,ensure_ascii=False,separators=(',',':'));open(OUT+'map.json','w').write(s)
import gzip;open(OUT+'buildings.bin.gz','wb').write(gzip.compress(open('out/buildings.bin','rb').read(),9))
print(len(s),len(roads),len(nodes),len(areas),len(pois),len(addr),len(lines),len(pts),len(cars))
import numpy as np
h=np.load('out/h2.npy')
def hy(x,z):return h[int(np.clip((z+H/2)/2,0,H/2)),int(np.clip((x+W/2)/2,0,W/2))]
for r in roads:
    if r.get('b') or r.get('t'):print(r['k'],r.get('n') or r.get('r'),'B' if r.get('b') else 'T',[(nodes[i],round(float(hy(*nodes[i])),1)) for i in r['p']])
