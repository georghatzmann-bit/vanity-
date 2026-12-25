#!/usr/bin/env python3
"""Kawasaki Ninja 125 (graphitgrau/schwarz, lindgrüner Rahmen) des Auftraggebers als Moped für das Spiel. Zusammenbau; Teile in moped_ninja_rad / _technik / _kleid, Bilder in moped_ninja_tex.
Aufrufe siehe MOPED_BAUEN.md. Ohne Angabe: Dekor- und Tachobild schreiben, ninja.glb backen.
Zustand des Auftraggebers: auspuff=ohne, blinker=ohne, sitzbank/spiegel/kennzeichen je nach Kleid (siehe moped_ninja_kleid)."""
import importlib.util,moped_bau
from moped_bau import *
from moped_ninja_rad import *
def _da(n):return importlib.util.find_spec(n) is not None
TECH=None;KLEID=None
if _da('moped_ninja_technik'):import moped_ninja_technik as TECH
if _da('moped_ninja_kleid'):import moped_ninja_kleid as KLEID
elif _da('moped_ninja_plastik'):import moped_ninja_plastik as KLEID
OHNE=('kickstarter','anb_kennzeichen')                                            # nur E-Starter; Kennzeichen liegt flach unterm Heck: eigenes Blech in kennzeichen__stock
SERIE_=dict(lack=((.107,.102,.098,1),.6,.38),lack2=((.0035,.0038,.0046,1),0,.08),felge=((.0130,.0137,.0144,1),0,.35),sitz=((.0168,.0168,.0168,1),0,.8),schwarz=((.337,.546,.0144,1),0,.30),motor=((.0242,.0242,.0262,1),.2,.5),kasten=((.0145,.015,.0155,1),0,.5),plastik=((.014,.0145,.015,1),0,.55),feder=((.79,.79,.75,1),0,.35),gabelalu=((.55,.55,.55,1),1,.3),bruenier=((.05,.05,.05,1),.8,.4),gefraest=((.72,.72,.73,1),1,.28),zinkguss=((.50,.49,.47,1),1,.36),stahl=((.52,.52,.52,1),1,.3),schraube=((.6,.6,.6,1),1,.28),grauguss=((.17,.145,.125,1),.66,.54),kabel=((.012,.012,.012,1),0,.6),schlauch=((.62,.36,.05,.9),0,.2),gelbzink=((.62,.5,.2,1),1,.3),rippen=((.03,.03,.03,1),.3,.5),naht=((.3,.5,.02,1),0,.4),kette=((.107,.102,.095,1),.9,.36))
MATS.update(SERIE_)                                                                # nur für diesen Lauf (Godot nimmt colors aus bikes.json)
if KLEID:MATS.update({k:v for k,v in getattr(KLEID,'FARBEN',{}).items() if isinstance(v,tuple) and len(v)==3})
moped_bau.VIEWS.update({'fr':dict(cam=(5.2,.0,.62),look=(0,.0,.56),lens=86),'fl':dict(cam=(-5.2,.0,.62),look=(0,.0,.56),lens=86),'unten':dict(cam=(1.3,.3,.12),look=(0,-.05,.38),lens=46),'rahmenr':dict(cam=(1.9,.9,1.1),look=(0,.05,.62),lens=60)})
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node;hat=lambda n:TECH is not None and hasattr(TECH,n);T=lambda n:getattr(TECH,n)
    bl={k:T(k) for k in('rahmen','motorblock','ritzel_deckel','kuehler','schlaeuche','schwingenblende','behaelter_hinten','kuehlbehaelter','nasenhalter','kabel','rastenplatte','raum','radhaus','umlenkung','staenderhalter') if hat(k)}
    if KLEID:bl.update(getattr(KLEID,'RAHMEN',{}))
    B.bloecke('frame',bl)
    st={k:T(k) for k in('untere_bruecke','lenkrohr','zuege') if hat(k)}
    if KLEID:st.update(getattr(KLEID,'LENKER',{}))
    B.bloecke('steer',st,None,ST,FR)
    if hat('gabel_oben'):nd('gabel__stock__o','steer',T('gabel_oben'),ST,FR)
    nd('fork_lower','steer',T('leitung_vorn') if hat('leitung_vorn') else None,AF,FR)
    if hat('gabel_unten'):nd('gabel__stock__u','fork_lower',T('gabel_unten'),AF,FR)
    nd('wheel_f','fork_lower',lambda:onx(nabe_v(),AF),AF)
    sw={k:T(k) for k in('schwinge','kettenschutz','leitung_hinten') if hat(k)};sw['kette']=kette
    B.bloecke('swingarm',sw,None,PIV);nd('wheel_r','swingarm',lambda:onx(nabe_h(),AR)+onx(kettenrad(),AR+[KR['x'],0,0]),AR)
    nd('bremsen__stock__v','fork_lower',lambda:onx(sattel(131,153),AF+[XV,0,0]),AF,FR);nd('bremsen__stock__h','swingarm',lambda:onx(sattel(98,66,1,'kasten',.86),AR+[XH,0,0]),AR)
    nd('bremsen__stock__rv','wheel_f',lambda:onx(scheibe_v(),AF+[XV,0,0]),AF);nd('bremsen__stock__rh','wheel_r',lambda:onx(scheibe_h(),AR+[XH,0,0]),AR)
    for s,A,w in(('v',AF,'wheel_f'),('h',AR,'wheel_r')):
        nd('felgen__stock__'+s,w,lambda s=s,A=A:onx(felge(s),A),A);nd('felgenstreifen__stock__'+s,w,lambda s=s,A=A:onx(streifen(s),A),A)
        for v in('strasse','slick'):nd(f'reifen__{v}__{s}',w,lambda v=v,s=s,A=A:onx(reifen_ninja(s,v),A),A)
    if hat('knoten'):TECH.knoten(B)
    if KLEID and hasattr(KLEID,'knoten'):KLEID.knoten(B)
    t40=unit((0,-math.sin(rad(40)),math.cos(rad(40))));o40=unit((0,math.cos(rad(40)),math.sin(rad(40))))
    m={'ik_seat':('frame',(0,-290,802)),'ik_pass_seat':('frame',(0,-560,945)),'light_head':('frame',(0,750,770),(0,1,-.06)),'light_tail':('frame',(0,-800,920),(0,-1,0)),'cam_fp':('frame',(0,-130,1330),(0,1,-.12)),
       'speedo':('frame',(0,495,965),-t40,o40),'anb_tacho':('frame',(0,495,965),-t40,o40),'anb_kennzeichen_seite':('swingarm',AR+[-150,-10,60]),'anb_ruecklicht':('frame',(0,-800,920)),
       'anb_gepaeck':('frame',(0,-640,965)),'anb_spoiler':('frame',(0,-780,978)),'anb_bug':('frame',(0,340,200)),'anb_buegel':('frame',(0,120,200)),'anb_verkleidung':('frame',(0,560,1010)),'anb_verkleidung_rahmen':('frame',(0,470,850)),'anb_deko':('frame',(0,-560,945)),'anb_extra':('frame',(0,-600,950))}
    for q,s in(('l',-1),('r',1)):
        m.update({'ik_foot_'+q:('frame',(s*205,-231,345)),'ik_pass_foot_'+q:('frame',(s*170,-400,480)),'ik_pass_hand_'+q:('frame',(s*95,-690,935)),'anb_raste_'+q:('frame',(s*148,-231,335)),'ik_hand_'+q:('steer',(s*263,290,858)),'anb_griff_'+q:('steer',(s*263,290,858)),'anb_spiegel_'+q:('frame',(s*109,626,928)),
                  'anb_blinker_v'+q:('frame',(s*174,492,649),(s*1.,.3,0)),'anb_blinker_h'+q:('frame',(s*75,-700,850),(s*1.,-.3,0))})
    for M in(TECH,KLEID):
        if M is not None:m.update(getattr(M,'MARKEN',{}))
    da={n.name for n in B.N};B.marken({k:v for k,v in m.items() if k not in da});return B.fertig(ohne=OHNE)
if __name__=='__main__':
    if len(sys.argv)<2 and _da('moped_ninja_tex'):
        import moped_ninja_tex as X;(getattr(X,'alles',None) or X.alle)()
    hauptprogramm('ninja',build)
