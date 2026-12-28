#!/usr/bin/env python3
"""Yamaha YZF-R125, Modell 2025, Icon Blue, Serie, als Moped für das Spiel. Zusammenbau; Teile in moped_r125_rad (Räder, Gabel, Schwinge) / _technik (Rahmen, Motor, Auspuff) / _vorn / _hinten, Bilder in moped_r125_tex, Maße in moped_r125_mass.
Aufrufe siehe MOPED_BAUEN.md. Ohne Angabe: Bilder schreiben, r125.glb backen. Nur einzelne Module: R125_OHNE=vorn,hinten,technik davor setzen.
Jedes Modul wird nur geladen, wenn die Datei da ist. Es darf liefern (alles freiwillig, Geometrie IMMER in Fahrzeugkoordinaten, Baulage = Fotolage):
  RAHMEN={'block':f} hängt am Rahmen (frame) | LENKER={'block':f} lenkt mit (steer) | GABEL={'block':f} federt mit dem Vorderrad (fork_lower) | SCHWINGE={'block':f} (swingarm)
  knoten(B) eigene tauschbare Knoten: B.node('<slot>__stock','frame'|'steer'|'fork_lower',f[,ursprung[,drehung]]) | MARKEN={name:(eltern,ort[,vorn[,oben]])} überschreibt meine Marker | FARBEN={werkstoff:((r,g,b,a),metall,rau)} nur Vorschau
Erwartete Knoten: vorn scheibe__stock, spiegel__stock, tacho__stock, blinker__stock__vl/__vr, griffe__stock__l/__r, lenker__stock; hinten sitzbank__stock, ruecklicht__stock, blinker__stock__hl/__hr, kennzeichen__stock; Technik gabel, bremsen, felgen, reifen, kruemmer, auspuff, daempfer, fussrasten, gear_lever, brake_pedal, kickstand.
Werkstoffe (Name im Maßblatt -> Name in p.add): lack->'lack' (mit Dekor über uv2) | gold->'lack2' (NUR Gabelrohre) | felge->'felge' | sitz->'sitz' | kotfluegel, feld, Glanzschwarz->'schwarz' | plastik->'plastik' | kasten, topf->'kasten' | gefraest, kappe->'gefraest'
  stahl->'stahl', Bremsscheiben->'titan' | haube->'motor' (im Spiel über colors.motor eingefärbt) | reflektor->'zeiger' | gummi->'gummi' | kette->'kette' | ruecklicht->'licht_hinten' | weiss ohne Bild->'dekorw' | Glas->'glas' | Schrauben: bolt()"""
import importlib.util,moped_bau
from moped_bau import *
from moped_r125_rad import *
OHNE_MODUL=os.environ.get('R125_OHNE','').split(',')
def _da(n):return importlib.util.find_spec(n) is not None
TECH=VORN=HINTEN=None
if _da('moped_r125_technik') and 'technik' not in OHNE_MODUL:import moped_r125_technik as TECH
if _da('moped_r125_vorn') and 'vorn' not in OHNE_MODUL:import moped_r125_vorn as VORN
if _da('moped_r125_hinten') and 'hinten' not in OHNE_MODUL:import moped_r125_hinten as HINTEN
OHNE=('kickstarter','anb_kennzeichen_seite','tacho','griffe','blinker','ruecklicht') if not(VORN and HINTEN) else ('kickstarter','anb_kennzeichen')          # nur E-Starter; Kennzeichen sitzt am eigenen Halter (schild unten)
F_=MA.FARBEN;MATS.update(dict(lack=F_['lack'],lack2=F_['gold'],felge=F_['felge'],sitz=F_['sitz'],schwarz=F_['kotfluegel'],plastik=F_['plastik'],kasten=F_['kasten'],gefraest=F_['gefraest'],stahl=F_['stahl'],titan=((.30,.30,.31,1),1,.32),motor=F_['haube'],zeiger=F_['reflektor'],gummi=F_['gummi'],reifen=((.016,.016,.016,1),0,.85),kette=F_['kette'],licht_hinten=F_['ruecklicht'],dekorw=F_['weiss'],
    feder=((.012,.012,.012,1),0,.3),gabelalu=((.38,.39,.40,1),.85,.42),bruenier=((.018,.018,.019,1),.55,.42),zinkguss=((.24,.25,.26,1),.74,.5),schraube=((.5,.5,.49,1),1,.32),grauguss=((.21,.21,.21,1),.66,.54),kabel=((.011,.011,.011,1),0,.4),gelbzink=((.5,.35,.11,1),1,.36),rippen=((.39,.4,.41,1),.74,.56),naht=((.007,.007,.007,1),0,.34),edelstahl=((.60,.58,.55,1),1,.22)))        # nur für diesen Lauf (Godot nimmt colors aus bikes.json)
for m_ in(VORN,HINTEN,TECH):
    if m_:MATS.update({k:v for k,v in getattr(m_,'FARBEN',{}).items() if isinstance(v,tuple) and len(v)==3})
FK_=int(os.environ.get('R125_GROSS','1'))
moped_bau.VIEWS.update({'fr':dict(cam=(8.242,.472,.923),look=(0,.0,.58),lens=128,w=1280*FK_,h=800*FK_),'fl':dict(cam=(-8.069,.403,.923),look=(0,.0,.58),lens=128,w=1280*FK_,h=800*FK_),'fv':dict(cam=(.019,10.9,1.05),look=(0,0,.6),lens=260,w=800,h=1000),'fh':dict(cam=(-.027,-9.57,1.01),look=(0,0,.6),lens=230,w=800,h=1000),'fd':dict(cam=(6.988,5.704,1.026),look=(0,0,.58),lens=138,w=1280,h=960),'fe':dict(cam=(-6.913,5.668,1.035),look=(0,0,.58),lens=138,w=1280,h=960),
    'radv':dict(cam=(1.5,1.7,.45),look=(0,.66,.3),lens=70),'radvl':dict(cam=(-1.5,1.5,.5),look=(0,.62,.34),lens=70),'radh':dict(cam=(1.6,-1.6,.6),look=(.05,-.55,.35),lens=64),'radhl':dict(cam=(-1.8,-1.2,.55),look=(0,-.5,.33),lens=64),'rast':dict(cam=(1.7,-.25,.5),look=(.1,-.28,.36),lens=80),'rastl':dict(cam=(-1.7,-.25,.5),look=(-.1,-.25,.36),lens=80)})
def schild():
    """leeres Kennzeichenblech 180 x 200 (Text druckt das Spiel) flach auf dem Gabelblech des Halters; kein Marker anb_kennzeichen, sonst tauscht das Spiel den ganzen Halter gegen den gemeinsamen"""
    e=unit((0,.47,.883));X=V3([1.,0,0]);R=np.stack([X,e,np.cross(X,e)],1);c=V3([0,-993,686.])+e*-84+R[:,2]*5.2;o=lambda b,h,r_:ccw(fillet([(-b,-h),(b,-h),(b,h),(-b,h)],r_,10,True))
    g=cap(o(90,100,10),0.,True);g.UV=g.V[g.T][:,:,:2]/[180.,-200.]+.5;p=P();p.add(g.xf(R,c),'schild');p.add(ext(o(91.5,101.5,11),-1.6,-.1,.5,k=1).xf(R,c),'gefraest');return p
MAGER=dict(plastik=(.12,5.8),kasten=(.12,5.8),bruenier=(.11,5.5),gummi=(.12,6.),schwarz=(.07,3.4),reifen=(.1,4.),zinkguss=(.1,5.),gefraest=(.08,4.),felge=(.06,3.),stahl=(.1,5.))
def mager(N):
    """matte Werkstoffe zum Schluss ausduennen: Punkte weg, wo Flaeche und Normalen auch ohne sie stimmen (Kanten, Naehte und Umrisse bleiben)"""
    from moped_r125_hflaeche import sparen
    v=n_=0
    for n in N:
        for D in n.surf:
            v+=len(D['T']);q=MAGER.get(D['mat'])
            if q and len(D['T'])>60:
                m=len(D['V']);z=np.zeros(len(D['T']),int);be,T=sparen(D['V'],D['N'],D['T'],z,z,q[0],q[1],45.,idx=True)
                if len(T):
                    for k in list(D):
                        if isinstance(D[k],np.ndarray) and k!='T' and len(D[k])==m:D[k]=D[k][be]
                    D['T']=T
            n_+=len(D['T'])
    print(f'ausgeduennt {v} -> {n_}')
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node;mod=[m for m in(TECH,VORN,HINTEN) if m is not None];samm=lambda n:{k:f for m in mod if isinstance(getattr(m,n,None),dict) for k,f in getattr(m,n).items()}       # moped_lib kennt selbst ein GABEL (Text)
    B.bloecke('frame',samm('RAHMEN'))
    # ---- Lenkung (Knoten steer auf der Lenkachse), unten federt fork_lower mit
    B.bloecke('steer',samm('LENKER'),None,ST,FR);nd('gabel__stock__o','steer',gabel_oben,ST,FR)
    B.bloecke('fork_lower',samm('GABEL'),'steer',AF,FR);nd('gabel__stock__u','fork_lower',gabel_unten,AF,FR);nd('wheel_f','fork_lower',lambda:onx(nabe_v(),AF),AF)
    nd('bremsen__stock__v','fork_lower',sattel_v,AF,FR);nd('bremsen__stock__rv','wheel_f',lambda:onx(scheibe_v(),AF+[XV,0,0],-1),AF)
    # ---- Schwinge, Hinterrad
    B.bloecke('swingarm',{'schwinge':schwinge,'kettenschutz':kettenschutz,'kette':kette,**samm('SCHWINGE')},None,PIV);nd('wheel_r','swingarm',lambda:onx(nabe_h(),AR)+onx(kettenrad(),AR+[KR['x'],0,0]),AR)
    nd('bremsen__stock__h','swingarm',sattel_h,AR);nd('bremsen__stock__rh','wheel_r',lambda:onx(scheibe_h(),AR+[XH,0,0]),AR)
    for s,A,w in(('v',AF,'wheel_f'),('h',AR,'wheel_r')):
        nd('felgen__stock__'+s,w,lambda s=s,A=A:onx(felge(s),A),A)
        for v in('strasse','slick'):nd(f'reifen__{v}__{s}',w,lambda v=v,s=s,A=A:onx(reifen(s,v),A),A)
    for m in mod:
        if hasattr(m,'knoten'):m.knoten(B)
    if HINTEN and not os.environ.get('R125_FOTO'):nd('kennzeichen__stock__blech','kennzeichen__stock',schild,(0,-1035,613))      # R125_FOTO=1: ohne Blech wie auf den Fotos
    # ---- Marker (Baulage). Module dürfen sie mit MARKEN überschreiben
    k=MA.ANZEIGE['kippen'];t=unit((0,math.cos(rad(k)),-math.sin(rad(k))*0-math.sin(rad(k))));t=unit((0,math.sin(rad(k))*0+math.cos(rad(k)),-math.sin(rad(k))));o=unit((0,math.sin(rad(k)),math.cos(rad(k))))
    m={'ik_seat':('frame',MA.IK_SEAT),'ik_pass_seat':('frame',MA.IK_PASS_SEAT),'light_head':('frame',MA.LICHT_VORN,(0,1,-.06)),'light_tail':('frame',MA.LICHT_HINTEN,(0,-1,0)),'cam_fp':('frame',MA.CAM_FP,(0,1,-.12)),'speedo':('frame',MA.TACHO,t,o),'anb_tacho':('frame',MA.TACHO,t,o),'anb_ruecklicht':('frame',MA.LICHT_HINTEN),
       'anb_kennzeichen':('frame',MA.KENNZEICHEN,(0,.93,-.37)),'anb_kennzeichen_seite':('swingarm',AR+[-150,-10,60]),'anb_gepaeck':('frame',(0,-690,965)),'anb_spoiler':('frame',(0,-890,982)),'anb_deko':('frame',(0,-690,965)),'anb_extra':('frame',(0,-690,965)),'anb_bug':('frame',(0,300,215)),'anb_buegel':('frame',(0,72,206)),'anb_verkleidung':('frame',(0,560,1010)),'anb_verkleidung_rahmen':('frame',(0,480,850))}
    for q,s in(('l',-1),('r',1)):
        S_=V3([s,1,1.]);m.update({'ik_foot_'+q:('frame',MA.IK_FOOT*S_),'ik_pass_foot_'+q:('frame',MA.IK_PASS_FOOT*S_),'ik_pass_hand_'+q:('frame',MA.IK_PASS_HAND*S_),'ik_hand_'+q:('steer',MA.IK_HAND*S_),'anb_griff_'+q:('steer',MA.IK_HAND*S_),'anb_raste_'+q:('frame',(s*177,-291,350)),'anb_spiegel_'+q:('frame',(s*97,650,953)),
                  'anb_blinker_v'+q:('frame',(s*223,400,562),(s*1.,.27,0)),'anb_blinker_h'+q:('frame',(s*112,-960,774),(s*1.,-.27,0))})
    for M_ in mod:m.update(getattr(M_,'MARKEN',{}))
    if HINTEN:m.pop('anb_kennzeichen',None)
    da={n.name for n in B.N};B.marken({k:v for k,v in m.items() if k not in da});N=B.fertig(ohne=OHNE);None if os.environ.get('R125_MAGER')=='0' else mager(N);return N
if __name__=='__main__':
    if len(sys.argv)<2 and _da('moped_r125_tex'):
        import moped_r125_tex as X;(getattr(X,'alles',None) or X.alle)()
    hauptprogramm('r125',build)
