#!/usr/bin/env python3
"""Fantic Caballero Motard 125 (weiß/rot/blau) als Moped für das Spiel. Zusammenbau; Teile in moped_fantic_rad (Fahrwerk), _technik (Rahmen, Motor, Auspuff), _plastik (Kleid, Dekor), Bilder in moped_fantic_tex.
Aufrufe siehe MOPED_BAUEN.md. Ohne Angabe: Dekorbild schreiben, fantic.glb backen.
moped_fantic_technik und moped_fantic_plastik werden nur geladen, wenn sie da sind. Jedes darf liefern (alles freiwillig):
  RAHMEN={'block':f} fest am Rahmen (frame) | LENKER={...} lenkt mit (steer) | GABEL={...} unteres Gabelteil (fork_lower) | SCHWINGE={...} Schwinge (swingarm) | RAD_H={...} dreht mit dem Hinterrad (wheel_r)
  knoten(B) eigene Knoten mit B.node(name,eltern,f,ursprung,drehung) / B.mk | MARKEN={name:(eltern,ort,vorn,oben)} überschreibt meine Marker"""
import importlib.util,moped_bau
from moped_bau import *
from moped_fantic_rad import *
def _da(n):return importlib.util.find_spec(n) is not None
OHNE_MODUL=os.environ.get('FANTIC_OHNE','').split(',')                              # zum Prüfen einzelner Teile: FANTIC_OHNE=technik,plastik
TECH=KLEID=None
if _da('moped_fantic_technik') and 'technik' not in OHNE_MODUL:import moped_fantic_technik as TECH
if _da('moped_fantic_plastik') and 'plastik' not in OHNE_MODUL:import moped_fantic_plastik as KLEID
MATS.update(dict(lack=((.88,.88,.84,1),0,.25),lack2=((.238,.0075,.0137,1),.5,.24),felge=((.006,.006,.007,1),0,.18),sitz=((.0123,.118,.319,1),0,.5)))     # nur für diesen Lauf
moped_bau.VIEWS.update({'fr':dict(cam=(5.2,.0,.62),look=(0,.0,.58),lens=86),'fl':dict(cam=(-5.2,.0,.62),look=(0,.0,.58),lens=86)})
M_=V3([-1,1,1.])
if any('bild' in a for a in sys.argv):                                             # nur Vorschau: Grundfarben der Palette, die moped_bau.MATS nicht kennt
    for k,c,me,ro in(('gefraest',(.60,.61,.62),1,.25),('gabelalu',(.40,.42,.43),.85,.42),('bruenier',(.02,.02,.021),.55,.42),('schraube',(.5,.5,.49),1,.32),('kette',(.11,.10,.09),.9,.36),('kasten',(.014,.014,.015),0,.52),('kabel',(.011,.011,.011),0,.4),('naht',(.6,.6,.58),0,.34),('zinkguss',(.24,.25,.26),.74,.52),('grauguss',(.21,.21,.21),.66,.54),('rippen',(.39,.4,.41),.74,.56),('gelbzink',(.5,.35,.11),1,.36)):MATS.setdefault(k,((*c,1),me,ro))
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node;mod=[m for m in(TECH,KLEID) if m is not None];samm=lambda n:{k:f for m in mod if isinstance(getattr(m,n,None),dict) for k,f in getattr(m,n).items()}   # moped_lib kennt selbst ein GABEL (Text)
    B.bloecke('frame',samm('RAHMEN'))
    # ---- Lenkung
    B.bloecke('steer',{'bruecken':bruecken,'pumpe':pumpe_v,'bremsschlauch':schlauch_v,**samm('LENKER')},None,ST,FR);nd('gabel__stock__o','steer',gabel_oben,ST,FR)
    lk=lenker() if B.an('lenker') or B.an('griffe') else (P(),GI,GO,*bar_frame(GI,GO,unit((0,1,-.30))));nd('lenker__stock','steer',lk[0],BK,FR)
    gr=lambda:griff().xf(lk[3],lk[4]);B.tausch.setdefault('griffe__stock__l',gr);B.tausch.setdefault('griffe__stock__r',lambda:gr().mir());B.haende({'stock':lk[1:]},'steer',FR,V3([14,20,-64.]))
    # ---- unten, federt
    B.bloecke('fork_lower',samm('GABEL'),'steer',AF,FR);nd('gabel__stock__u','fork_lower',lambda:gabel_unten()+schlauchende_v(),AF,FR);nd('bremsen__stock__v','fork_lower',sattel_v,AF,FR);nd('wheel_f','fork_lower',lambda:onx(nabe_v(),AF),AF)
    # ---- Schwinge, Hinterrad
    B.bloecke('swingarm',{'schwinge':schwinge,**samm('SCHWINGE')},None,PIV);B.bloecke('wheel_r',{'nabe':lambda:onx(nabe_h(),AR),**samm('RAD_H')},'swingarm',AR);nd('bremsen__stock__h','swingarm',sattel_h,AR)
    nd('bremsen__stock__rv','wheel_f',lambda:onx(scheibe_v(),AF+[SXV,0,0],-1),AF);nd('bremsen__stock__rh','wheel_r',lambda:onx(scheibe_h(),AR+[SXH,0,0]),AR)
    for s,A,w in(('v',AF,'wheel_f'),('h',AR,'wheel_r')):
        nd('felgen__stock__'+s,w,lambda s=s,A=A:onx(felge(s),A),A)
        for v in('strasse','slick'):nd(f'reifen__{v}__{s}',w,lambda v=v,s=s,A=A:onx(reifen(s,v),A),A)
    for m in mod:
        if hasattr(m,'knoten'):m.knoten(B)
    hat=lambda n:any(k.name==n for k in B.N)                                         # Spiegel und Anzeige: liefert das Kleid eigene, gelten die
    if not hat('spiegel__stock'):nd('spiegel__stock','steer',spiegel,next(k.o for k in B.N if k.name=='anb_spiegel_l'),FR)      # Ursprung = Marker: das Spiel setzt den Spiegel genau dorthin (bike_visual._lenker_setzen)
    if not hat('tacho__stock'):nd('tacho__stock','steer',tacho,TA['o'],FR)
    # ---- Marker (Baulage)
    A=MA;d=lambda q:V3(q,float);tn=TA['R'];ap=d([q[:3] for q in A.AUSPUFF]);te=unit(d(A.TOPF_HINTEN)-d(A.TOPF_VORN))
    m={'ik_seat':('frame',A.IK_SEAT),'ik_pass_seat':('frame',A.IK_PASS_SEAT),'light_head':('steer',A.LICHT_VORN,(0,1,-.05)),'light_tail':('frame',A.LICHT_HINTEN,(0,-1,0)),'cam_fp':('frame',(0,-30,1520),(0,1,-.12)),'speedo':('steer',TA['o'],-tn[:,2],tn[:,1]),'anb_tacho':('steer',TA['o'],-tn[:,2],tn[:,1]),
       'anb_kennzeichen':('frame',A.KENNZEICHEN,(0,1,0)),'anb_kennzeichen_seite':('swingarm',AR+[-126,-20,60]),'anb_ruecklicht':('frame',A.LICHT_HINTEN),'anb_gepaeck':('frame',A.TASCHE),'anb_spoiler':('frame',(0,-900,975)),'anb_extra':('frame',(0,-860,972)),'anb_deko':('frame',(0,-700,962)),
       'anb_bug':('frame',(0,60,300)),'anb_buegel':('frame',(0,120,320)),'anb_verkleidung':('steer',(0,470,1010)),'anb_verkleidung_rahmen':('frame',(0,300,880)),'auslass':('frame',ap[0],ap[1]-ap[0]),'flansch':('frame',ap[1],ap[2]-ap[1]),'fx_exhaust':('frame',A.TOPF_HINTEN,te)}
    for q,s in(('l',-1),('r',1)):
        S=V3([s,1,1.]);m.update({'ik_foot_'+q:('frame',S*A.IK_FOOT),'ik_pass_foot_'+q:('frame',S*A.IK_PASS_FOOT),'ik_pass_hand_'+q:('frame',(s*88,-600,930)),'anb_raste_'+q:('frame',(s*130,-143,392)),'anb_blinker_v'+q:('steer',S*A.BLINKER_VORN),'anb_blinker_h'+q:('frame',S*A.BLINKER_HINTEN,(0,-1,0))})
    for g in mod:m.update(getattr(g,'MARKEN',{}))
    da={n.name for n in B.N};B.marken({k:v for k,v in m.items() if k not in da});return B.fertig()
if __name__=='__main__':
    if len(sys.argv)<2 and _da('moped_fantic_tex'):import moped_fantic_tex;moped_fantic_tex.alles()
    hauptprogramm('fantic',build)
