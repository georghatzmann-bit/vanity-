#!/usr/bin/env python3
"""E Ride Pro SR, ganz schwarz, lange Bank: prozedurales Modell -> game/assets/models/mopeds/eride.glb
Elektrisch: kein Zylinder, Vergaser, Auspuff, Kickhebel, Schalthebel und Fussbremshebel. Aufbau: moped_eride_rad / _rahmen / _front / _heck, Texturen: moped_eride_tex."""
import moped_bau
from moped_eride_heck import *
OHNE=('kickstarter','gear_lever','brake_pedal','flansch','auslass','fx_exhaust','blinker','gepaeck')
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node;M_=V3([-1,1,1.])
    B.bloecke('frame',{'rahmen':rahmen,'akku':akkufach,'heckrahmen':heckrahmen,'ritzel':lambda:ritzel(PIV,28.5),'kabel':kabel_rahmen,'raste':lambda:rastenhalter(1)+rastenhalter(-1),'feder':staenderfeder})
    # eigene Knoten fuer alles, was man tauschen kann (Zubehoer blendet sie mit "aus" weg): Akkudeckel, Unterfahrschutz, Maske, Umlenkung, Gabelbruecken, Lenkerklemmung; Motor, Steuergeraet, Riemenantrieb, Kettenrad, Kette, Scheiben und Hebel sind Serienteile ihres Platzes
    nd('akkudeckel','frame',akkudeckel);nd('unterfahrschutz','frame',unterfahrschutz,MOT);nd('motor__stock','frame',lambda:motor()+motor_schrift()+motorkabel(),MOT);nd('controller__stock','frame',steuergeraet,SGM);nd('primaer__stock','frame',riemenkasten,PIV)
    nd('sitzbank__stock','frame',bank_lang);nd('sitzbank__kurz','frame',bank_kurz);nd('kotfluegel__stock__h','frame',kotfluegel_hinten);nd('ruecklicht__stock','frame',ruecklicht,TL);nd('akku__stock','frame',lambda:akku()+seitendeckel(),AKK);nd('kennzeichen__stock','frame',kennzeichenhalter,(0,-790,888))
    for q,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+q,'frame',lambda s=s:raste(s),(s*122,-170,305))
    nd('kickstand','frame',None,ST_D);nd('staender__stock','kickstand',staender,ST_D);federbein_knoten(B)
    # ---- Lenkung
    nd('steer',None,None,ST,FR);nd('leitungen','steer',lambda:kabel_lenker()+leitung_oben(),ST,FR);nd('bruecken','steer',lambda:fk(bruecken()),ST,FR);nd('klemmung','steer',klemmung,ST,FR)
    nd('gabel__stock__o','steer',lambda:fk(gabel_oben()),ST,FR);nd('maske','steer',maske,ST,FR);nd('lenker__stock','steer',lambda:lenker()+gl(schalter_l())+gl(gasgriff()).mir(),ST,FR)
    for q,s in(('l',1),('r',-1)):nd('armaturen__stock__'+q,'steer',lambda s=s:(lambda p:p if s>0 else p.mir())(gl(bremshebel())+behaelter()),GI*[s,1,1],FR)
    B.tausch.setdefault('griffe__stock__l',lambda:gl(griff()));B.tausch.setdefault('griffe__stock__r',lambda:gl(griff()).mir());B.haende({'stock':(GI,GO,GM,GI)},'steer',FR)
    nd('kotfluegel__stock__v','steer',kotfluegel_vorn,ST,FR);nd('scheinwerfer__stock','steer',scheinwerfer,ST,FR);nd('scheinwerfer__balken','steer',scheinwerfer_balken,ST,FR);nd('tacho__stock','steer',anzeige,SPC,FR);nd('spiegel__stock','steer',spiegel,SPF,FR)
    # ---- unten: federt
    nd('fork_lower','steer',None,AF,FR);nd('gabel__stock__u','fork_lower',lambda:gabel_unten()+leitung_unten(),AF,FR);nd('bremsen__stock__v','fork_lower',zange_v,AF,FR)
    nd('swingarm',None,None,PIV);nd('schwinge__stock','swingarm',lambda:schwinge()+leitung_schwinge(),PIV);nd('umlenkung','swingarm',umlenkung,FU);nd('kette__stock','swingarm',lambda:kette(AR,PIV,28.5),PIV);nd('bremsen__stock__h','swingarm',zange_h,AR)
    nd('wheel_f','fork_lower',None,AF);nd('wheel_r','swingarm',None,AR);nd('bremsen__stock__rv','wheel_f',lambda:onx(scheibe(VO),AF),AF);nd('bremsen__stock__rh','wheel_r',lambda:onx(scheibe(HI),AR),AR);nd('kettenrad__stock','wheel_r',lambda:onx(kettenrad(),AR),AR);raeder(B,VO,'wheel_f',AF);raeder(B,HI,'wheel_r',AR)
    m={'ik_seat':('frame',(0,-230,848)),'ik_pass_seat':('frame',(0,-470,879)),'light_head':('steer',LH+[0,42,-4],(0,1,-.06)),'light_tail':('frame',TL+[0,-10,0],(0,-1,0)),'cam_fp':('frame',(0,-190,1480),(0,1,-.12)),'speedo':('steer',SPC,-DN,DU),
       'kennzeichen__stock__schild':('frame',KEN_O,KEN_V,KEN_U),'kennzeichen__stock__schild_gross':('frame',KEN_O-KEN_U*26,KEN_V,KEN_U),
       'anb_kennzeichen':('frame',(0,-858,759),(0,1,0),(0,0,1)),'anb_kennzeichen_seite':('swingarm',AR+[-112,0,0]),'anb_ruecklicht':('frame',TL),'anb_gepaeck':('frame',(0,-600,898)),'anb_spoiler':('frame',(0,-640,905)),'anb_extra':('frame',(0,-620,900)),'anb_deko':('frame',(0,-692,902)),
       'anb_bug':('frame',(0,190,300)),'anb_buegel':('frame',(0,40,300)),'anb_verkleidung':('steer',LH),'anb_verkleidung_rahmen':('frame',(0,230,820)),'anb_tacho':('steer',SPC),'anb_sponsor':('frame',(0,-420,860))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*190,-170,318)),'ik_pass_foot_'+q:('frame',(s*150,-330,400)),'ik_pass_hand_'+q:('frame',(s*70,-640,880)),'anb_raste_'+q:('frame',(s*122,-170,305)),'anb_blinker_v'+q:('steer',(s*112,370,880)),'anb_blinker_h'+q:('frame',(s*60,-600,860))})
    B.marken(m);return B.fertig(ohne=OHNE)
if __name__=='__main__':
    moped_bau.GRUND['reifen']='gelaende'
    if len(sys.argv)<2:import moped_eride_tex;moped_eride_tex.alle()
    hauptprogramm('eride',build,{'v34':dict(cam=(2.1,2.6,1.2),look=(0,.02,.55),lens=54),'front':dict(cam=(-.5,3.4,.95),look=(0,.3,.58),lens=70),'heckn':dict(cam=(.9,-1.9,1.2),look=(0,-.45,.75),lens=62)})
