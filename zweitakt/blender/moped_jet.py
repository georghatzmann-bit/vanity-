#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech (weiß/schwarz, 70 cm³) als Moped für das Spiel. Zusammenbau; Teile in moped_jet_rad / _technik / _plastik, Bilder in moped_jet_tex.
Aufrufe siehe MOPED_BAUEN.md. Ohne Angabe: Dekor- und Tachobild schreiben, jet.glb backen.
moped_jet_plastik liefert (alles freiwillig): RAHMEN={'block':f} am Rahmen, LENKER={'block':f} am Lenker, knoten(B), MARKEN={name:(eltern,ort,vorn,oben)}"""
import importlib.util,moped_bau
from moped_bau import *
from moped_jet_rad import *
from moped_jet_rad import _vol
def _da(n):return importlib.util.find_spec(n) is not None
TECH=None;KLEID=None
if _da('moped_jet_technik'):import moped_jet_technik as TECH
if _da('moped_jet_plastik'):import moped_jet_plastik as KLEID
elif _da('moped_jet_kleid'):import moped_jet_kleid as KLEID
OHNE=('gear_lever','brake_pedal')                                                 # Automatik, zwei Handbremsen
SERIE_=dict(lack=((.82,.787,.71,1),0,.22),lack2=((.012,.012,.014,1),0,.10),felge=((.86,.855,.825,1),0,.28),sitz=((.022,.023,.024,1),0,.55))
VORSCHAU_=dict(gelbzink=((.62,.50,.26,1),1,.35),schraube=((.60,.60,.58,1),1,.35),grauguss=((.22,.22,.22,1),.7,.5),bruenier=((.045,.04,.036,1),.6,.4),kasten=((.016,.016,.017,1),0,.52),kabel=((.012,.012,.012,1),0,.4),gefraest=((.55,.56,.57,1),1,.27),zinkguss=((.24,.25,.26,1),.75,.5),gabelalu=((.38,.39,.40,1),.85,.42),naht=((.02,.02,.02,1),0,.4))
for k_,v_ in VORSCHAU_.items():MATS.setdefault(k_,v_)                                        # Werkstoffe, die das Schnellbild sonst nicht kennt
MATS.update(SERIE_)                                                               # nur für diesen Lauf: Perlweiß, Schwarz glänzend, weiße Räder
moped_bau.VIEWS.update({'fr':dict(cam=(5.2,.0,.62),look=(0,.0,.58),lens=86),'fl':dict(cam=(-5.2,.0,.62),look=(0,.0,.58),lens=86)})
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node;M_=V3([-1,1,1.]);hat=lambda n:TECH is not None and hasattr(TECH,n);T=lambda n:getattr(TECH,n)
    # ---- Rahmen: Technik und Verkleidung
    bl={k:T(k) for k in('rahmen','kuehler','trittbrett','rahmenguss','kabel','staenderfeder') if hat(k)}
    if KLEID:bl.update(getattr(KLEID,'RAHMEN',{}))
    B.bloecke('frame',bl)
    # ---- Lenkung
    st={'lenkrohr':lenkrohr,'zuege':bremszuege}
    if KLEID:st.update(getattr(KLEID,'LENKER',{}))
    B.bloecke('steer',st,None,ST,FR);nd('gabel__stock__o','steer',gabel_oben,ST,FR);nd('lenker__stock','steer',lambda:lenker()+hebel().both(),ST,FR)
    M=aim(-GO_*M_,(0,0,1));B.tausch.setdefault('griffe__stock__r',griff_r);B.tausch.setdefault('griffe__stock__l',lambda:griff_r().mir())
    gi=GI*M_;o=GO_*M_;pos=V3([-298,180,1047.])
    for q,k in(('l',-1),('r',1)):
        ps=pos if k<0 else pos*M_;ax=-o if k<0 else o*M_;d=unit(np.cross([0,0,1],ax));H=np.stack([ax,d,np.cross(ax,d)],1)
        for m in('ik_hand_','anb_griff_'):B.N.append(Node(m+q,'steer',ps,H))
        nd('griffe__stock__'+q,'steer',lambda:P(),ps,H);B.N.append(Node('anb_spiegel_'+q,'steer',V3([k*150,215,1095]),FR))
    # ---- unten, federt
    nd('fork_lower','steer',None,AF,FR);nd('gabel__stock__u','fork_lower',lambda:gabel_unten()+(T('leitung_vorn')() if hat('leitung_vorn') else P()),AF,FR);nd('kotfluegel__stock__v','fork_lower',kotfluegel,AF,FR)
    nd('bremsen__stock__v','fork_lower',bremse_v,AF,FR);nd('wheel_f','fork_lower',lambda:onx(nabe_v(),AF),AF)
    # ---- Triebsatz schwingt mit dem Hinterrad
    sw={k:T(k) for k in('gehaeuse','variodeckel','luftkasten','motor_rechts','leitung_hinten','innenkotfluegel') if hat(k)}
    B.bloecke('swingarm',sw,None,PIV);nd('wheel_r','swingarm',lambda:onx(nabe_h(),AR),AR);nd('bremsen__stock__h','swingarm',bremse_h,AR)
    nd('bremsen__stock__rv','wheel_f',lambda:onx(scheibe_v(),AF+[XV,0,0],-1),AF);nd('bremsen__stock__rh','wheel_r',lambda:onx(scheibe_h(),AR+[XH,0,0],-1),AR)
    for s,A,w in(('v',AF,'wheel_f'),('h',AR,'wheel_r')):
        W=rotm((0,0,1),{'v':16,'h':28}[s]);nd('felgen__stock__'+s,w,lambda s=s,A=A,W=W:onx(felge(s).xf(W),A),A)
        for v in('strasse','slick'):nd(f'reifen__{v}__{s}',w,lambda v=v,s=s,A=A:onx(reifen(s,v),A),A)
    if TECH is not None and hasattr(TECH,'knoten'):TECH.knoten(B)
    if KLEID is not None and hasattr(KLEID,'knoten'):KLEID.knoten(B)
    # ---- Marker
    t35=unit((0,-math.sin(rad(35)),math.cos(rad(35))));m={'ik_seat':('frame',(0,-290,838)),'ik_pass_seat':('frame',(0,-440,878)),'light_head':('frame',(-121,590,772),(0,1,-.06)),'light_tail':('frame',(0,-865,845),(0,-1,0)),'cam_fp':('frame',(0,-150,1465),(0,1,-.10)),
       'speedo':('steer',(0,205,1098),-t35,(0,math.cos(rad(35)),math.sin(rad(35)))),'anb_tacho':('steer',(0,205,1098),-t35,(0,math.cos(rad(35)),math.sin(rad(35)))),'anb_kennzeichen':('frame',(0,-804,656),(0,.93,-.37)),'anb_kennzeichen_seite':('swingarm',AR+[-150,-40,40]),'anb_ruecklicht':('frame',(0,-865,845)),
       'anb_gepaeck':('frame',(0,-790,925)),'anb_spoiler':('frame',(0,-760,908)),'anb_bug':('frame',(0,349,197)),'anb_buegel':('frame',(0,0,228)),'anb_verkleidung':('steer',(0,300,1090)),'anb_verkleidung_rahmen':('frame',(0,500,930)),'anb_deko':('frame',(0,-700,906)),'anb_extra':('frame',(0,-650,905))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*155,40,344)),'ik_pass_foot_'+q:('frame',(s*225,-385,512)),'ik_pass_hand_'+q:('frame',(s*90,-800,912)),'anb_raste_'+q:('frame',(s*199,-377,505)),'anb_blinker_v'+q:('frame',(s*182,520,580),(s*.5,1,0)),'anb_blinker_h'+q:('frame',(s*88,-800,810),(s*.4,-1,0))})
    if TECH is not None:m.update(getattr(TECH,'MARKEN',{}))
    if KLEID is not None:m.update(getattr(KLEID,'MARKEN',{}))
    da={n.name for n in B.N};B.marken({k:v for k,v in m.items() if k not in da});N=B.fertig(ohne=OHNE);import os
    return KLEID.ruecken(KLEID.verdeckt(N)) if KLEID is not None and hasattr(KLEID,'ruecken') and not os.environ.get('JET_SCHNELL') else N
if __name__=='__main__':
    if len(sys.argv)<2 and _da('moped_jet_tex'):
        import moped_jet_tex;(getattr(moped_jet_tex,'alles',None) or moped_jet_tex.alle)()
    hauptprogramm('jet',build)
