#!/usr/bin/env python3
"""OPEL ROCKS (elektrisches Leichtfahrzeug, vier Räder, zwei Sitze) für das Spiel: Zusammenbau, Knoten, Marker, ferne Stufe.
Außen: auto_rocks_aussen.py   Innen, Räder, Unterbau: auto_rocks_innen.py   Bilder: auto_rocks_tex.py   Maße: uebergabe/rocks_soll.md
Maße in mm, x = rechts, y = vorn, z = oben, Nullpunkt am Boden mittig zwischen den Achsen. Im Spiel Meter, vorn = -Z.
  python3 blender/auto_rocks.py                         -> game/assets/models/autos/rocks.glb (mit ferner Stufe 'fern')
  --nur=aussen (ohne Innenteil)   --teile=karosse,tuer   --aus=/pfad/x.glb   --rays=72   --pkl=/pfad/x.pkl (nur bauen, für die Bildwerkzeuge)
  --loecher  verkehrte Flächen suchen (Serie)

VERTRAG MIT DEM INNENTEIL: auto_rocks_innen.py bietet eine Funktion   knoten(B)   an. Sie hängt ihre Knoten mit B.node(...) an die
Grundknoten unten (Geometrie immer in Fahrzeugkoordinaten, Türen geschlossen, Räder geradeaus). Optional   marker()  -> {name:(eltern,ort[,vorn[,oben]])}.
Grundknoten (hier angelegt, leer oder mit Außenhaut):  rahmen | feder_vl/vr/hl/hr -> steer_vl/vr -> wheel_vl/vr (hinten feder_* -> wheel_*) |
lenkrad, wischer, handbremse, pedal_gas, pedal_bremse (unter rahmen) | tuer_l, tuer_r (unter rahmen) -> fenster_l, fenster_r
Fahrerseite = l = x negativ."""
from moped_bau import *
from moped_kit import pack_pal,bake_ao,write_glb
import moped_bau as MB
import auto_rocks_aussen as A
try:import auto_rocks_innen as I
except ModuleNotFoundError as e:
    if e.name!='auto_rocks_innen':raise
    I=None
ZIEL=ROOT+'/game/assets/models/autos/rocks.glb'
RX,RY,RZ=605.,864.,268.                                 # Radmitte
SEI=(('l',-1),('r',1))
def grundknoten(B):
    nd=B.node;nd('rahmen')
    for q,s in SEI:
        nd('feder_v'+q,'rahmen',None,(s*RX,RY,RZ));nd('steer_v'+q,'feder_v'+q,None,(s*RX,RY,RZ));nd('wheel_v'+q,'steer_v'+q,None,(s*RX,RY,RZ))
        nd('feder_h'+q,'rahmen',None,(s*RX,-RY,RZ));nd('wheel_h'+q,'feder_h'+q,None,(s*RX,-RY,RZ))
        nd('tuer_'+q,'rahmen',lambda s=s:A.tuer(s),(s*665,s*505,640));nd('fenster_'+q,'tuer_'+q,lambda s=s:A.klappfenster(s),(s*A.STANGE[0],0,A.STANGE[2]))
    v=unit((0,-.87,.49));nd('lenkrad','rahmen',None,(-219,107,920),dirR(-v,(0,.49,.87)))          # +Z des Knotens (Spiel) zeigt zum Fahrer, also um die lokale Z-Achse drehen
    nd('handbremse','rahmen',None,(0,-198,500));nd('pedal_gas','rahmen',None,(-95,390,460));nd('pedal_bremse','rahmen',None,(-185,370,490))
def marker():
    m={'sitz_fahrer':('rahmen',(-240,-505,575)),'sitz_beifahrer':('rahmen',(240,-580,575)),'augen':('rahmen',(-240,-500,1215)),'ik_hand_l':('lenkrad',(-405,140,960)),'ik_hand_r':('lenkrad',(-33,140,960)),
       'ik_fuss_l':('rahmen',(-330,320,300)),'ik_fuss_r':('rahmen',(-95,350,340)),'aus_l':('rahmen',(-1150,250,0)),'aus_r':('rahmen',(1150,-250,0)),'anb_kennzeichen':('rahmen',(0,-1198,363),(0,1,0)),'laden':('rahmen',(640,-545,700),(1,0,0)),
       'anb_balken':('rahmen',(0,600,1475)),'anb_musik':('rahmen',(0,-850,540)),'speedo':('lenkrad',(-219,268,985),(0,.99,-.14)),'cam_fp':('rahmen',(-240,-500,1215))}
    m['speedo']=('rahmen',)+m['speedo'][1:]
    for q,s in SEI:
        m.update({'licht_v'+q:('rahmen',(s*436,1140,648),(0,1,-.035)),'licht_h'+q:('rahmen',(s*436,-1140,648),(0,-1,0)),'tag_v'+q:('rahmen',(s*544,1010,879)),'tag_h'+q:('rahmen',(s*544,-1010,879),(0,-1,0)),'anb_unterlicht_'+q:('rahmen',(s*640,0,185))})
    return m
PFL=('rahmen','karosse','dach','scheiben','tuer_l','tuer_r','fenster_l','fenster_r','wischer','lenkrad','handbremse','pedal_gas','pedal_bremse','wheel_vl','wheel_vr','wheel_hl','wheel_hr','steer_vl','steer_vr','feder_vl','feder_vr','feder_hl','feder_hr')
def build(only=None,tausch=None):
    B=Bau(only,tausch);grundknoten(B);A.knoten(B)
    m=marker()
    if I and hasattr(I,'knoten'):
        I.knoten(B)
        if hasattr(I,'marker'):m.update(I.marker())
    da={n.name for n in B.N};B.marken({k:v for k,v in m.items() if k not in da});N=B.fertig(ohne=PFLICHT+SERIE)
    if only is None:
        na={n.name for n in N};f=[x for x in PFL if x not in na]
        if f:print('!! FEHLT:',f)
    return N
MB.MATS.update(A.MATS_ROCKS)
def fern(N):
    """ein einziger grober Körper 'fern' für weite Entfernung (eigener Wurzelknoten, im Spiel statt 'rahmen' zeigen)"""
    p=A.fern()
    if I and hasattr(I,'fern'):p+=I.fern()
    n=Node('fern',None);n.add(p);n.build();print('ferne Stufe',n.tris,'Dreiecke');return n
def verschatten(N,rays):
    """AO: alles Feste mit Serienausstattung, Räder für sich (sie drehen sich), Tauschteile einzeln vor der Serie"""
    rad=[n for n in N if n.surf and any(k in n.name for k in('wheel_','felgen','reifen','bremsen__'))];base=[n for n in stockset(N,{"reifen":"stock"}) if n not in rad];bake_ao(base,base,rays=rays,ground=None)
    for sl,va in sorted({tuple(n.name.split('__')[:2]) for n in N if '__' in n.name}):
        T=[n for n in N if n.surf and n.name.split('__')[:2]==[sl,va] and n not in rad and 'AO' not in n.surf[0]]
        if T:bake_ao(T,[n for n in stockset(N,{sl:va}) if n not in rad and n not in T]+T,rays=rays)
    ecken=sorted({n.name.rsplit('__',1)[-1] for n in rad if '__' in n.name})
    for e in ecken:
        S=[n for n in rad if n.name.endswith('__'+e)];ser=[n for n in S if n.name.split('__')[1]=='stock']
        if ser:bake_ao(ser,ser,rays=rays)
        for n in S:
            if 'AO' not in n.surf[0]:bake_ao([n],[m for m in ser if m.name.split('__')[0]!=n.name.split('__')[0]]+[n],rays=rays)
    T=[n for n in N if n.surf and 'AO' not in n.surf[0]];bake_ao(T,T,rays=rays) if T else None;entflecken(N)
def entflecken(N,grenze=.72,rand=520.):
    """Blechpunkte, die unter dem Radlauf liegen, sind schwarz gebacken. Über die großen Dreiecke liefe das als Fleck auf das
    sichtbare Blech aus: dort die Werte der freien Nachbarn übernehmen (die Punkte selbst sieht niemand)."""
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    z=0;D=[s for n in N if n.name=='anbau' for s in n.surf]
    if not D:return
    sc=rs.EmbreeScene();TriangleMesh(sc,np.concatenate([np.asarray(s['V'])[np.asarray(s['T'])] for s in D]).astype(np.float32))
    for s in[s for n in N if n.name=='karosse' or n.name.startswith('tuer') for s in n.surf]:
        if s.get('mat',s.get('m'))!='lack' or 'AO' not in s:continue
        P=np.asarray(s['V'],float);A_=np.array(s['AO'],float);T=np.asarray(s['T']);b=(np.hypot(np.abs(P[:,1])-864,P[:,2]-280)<rand)&(np.abs(P[:,0])>540)&(A_<grenze)
        q=sc.run((P+np.asarray(s['N'])*.6).astype(np.float32),np.asarray(s['N']).astype(np.float32),output=1);b&=(q['primID']>=0)&(q['tfar']<70);z+=int(b.sum())                    # nur was der Radlauf wirklich verdeckt, Fugen bleiben dunkel
        if not b.any():continue
        _,j=np.unique(P.round(1),axis=0,return_inverse=True);j=j.ravel();m=j.max()+1;K=np.concatenate([T[:,[0,1]],T[:,[1,2]],T[:,[2,0]]]);K=j[np.concatenate([K,K[:,::-1]])]      # Kanten über gleiche Orte, Nähte trennen sonst
        c=np.zeros(m);np.add.at(c,j,(~b)*1.)
        for feld,ersatz in(('AO',.85),('CV',1.)):
            if feld not in s:continue
            X=np.array(s[feld],float);w=np.zeros(m);np.add.at(w,j,np.where(b,0,X));fest=c>0;w=np.where(fest,w/np.maximum(c,1),0.)
            while not fest.all():
                q=np.zeros(m);d=np.zeros(m);k=fest[K[:,1]];np.add.at(q,K[k,0],w[K[k,1]]);np.add.at(d,K[k,0],1.);neu=(~fest)&(d>0)
                if not neu.any():break
                w[neu]=q[neu]/d[neu];fest|=neu
            s[feld]=np.where(b,np.maximum(np.where(fest,w,ersatz)[j],X),X).astype(np.asarray(s[feld]).dtype)
    print('entfleckt',z,'Punkte')
def zaehlung(N):
    S=stockset(N,{"reifen":"stock"});fl=sum(len(pack_pal(n.surf)) for n in S);print('Serie sichtbar: %d Dreiecke, %d Flächen, %d Knoten mit Geometrie'%(sum(n.tris for n in S),fl,len(S)));return fl
if __name__=='__main__':
    opt={x.split('=')[0].lstrip('-'):x.split('=',1)[1] if '=' in x else '1' for x in sys.argv[1:]};teile=opt['teile'].split(',') if 'teile' in opt else None
    if opt.get('nur')=='aussen':I=None
    t0=time.time();N=build(teile);zaehlung(N)
    if 'pkl' in opt:
        import pickle;N.append(fern(N)) if teile is None else None;pickle.dump(N,open(opt['pkl'],'wb'))
    elif 'loecher' in opt:
        import moped_preview as pv
        for r in pv.rueckseiten(stockset(N,{"reifen":"stock"}),int(opt.get('blicke',24))):
            if r[0]>.06:print('%6.2f cm2  %-28s %-12s %s'%r)
    else:
        rays=int(opt.get('rays',64));verschatten(N,rays);import auto_rocks_sicht as Z;Z.weg(N);Z.duenn(N);zaehlung(N);F_=fern(N);bake_ao([F_],[F_],rays=24);out=opt.get('aus',ZIEL);os.makedirs(os.path.dirname(out),exist_ok=True);b=write_glb(out,N+[F_],{k:v+(None,) for k,v in MATS.items()});print('fertig %.0fs'%(time.time()-t0),out,b//1024,'KB')
