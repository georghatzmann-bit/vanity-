#!/usr/bin/env python3
"""Beta 50 Supermoto (Zweitakt, wassergekühlt, lila/weiß, Startnummer 11) als Moped für das Spiel. Zusammenbau; Teile in moped_beta_*.py.
Aufrufe siehe MOPED_BAUEN.md. Ohne Angabe: Dekor- und Tachobild schreiben, beta.glb backen."""
from moped_bau import *
from moped_beta_motor import *
M_=V3([-1,1,1.])
ACHS=np.eye(3)
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node
    B.bloecke('frame',{'rahmen':rahmen,'motorblock':motorblock,'ritzel':ritzel,'tank':tank,'verkleidung':verkleidung,'einsatz':einsatz,'seitenteile':seitenteile,'heck':heck,'traeger':traeger,'luftkasten':luftkasten,'kuehler':kuehler,'schlaeuche':wasserschlaeuche,'raum':raumfuellung,'zuendung':zuendung,'geber_hinten':geber_hinten,'staenderhalter':staenderhalter})
    for v in('stock','60','70','90','125'):nd('zylinder__'+v,'frame',lambda v=v:zylinder(v))
    for v in('stock','19','21','28'):nd('vergaser__'+v,'frame',lambda v=v:vergaser(v))
    nd('luftfilter__stock','frame',lambda:P());nd('luftfilter__sport','frame',sportfilter)
    nd('kruemmer__stock','frame',kruemmer);nd('auspuff__stock','frame',bauch);B.mk('auslass','frame',AUS,AB.d(4));B.mk('flansch','frame',AB.p(KN),AB.d(KN));B.mk('fx_exhaust','frame',ET1,ED)
    nd('sitzbank__stock','frame',bank);nd('ruecklicht__stock','frame',ruecklicht,(0,-936,944));nd('gepaeck__stock','frame',lambda:P(),(0,-770,960))      # Serie ohne Gepäckträger
    # ---- Federbein mittig: gleiche Knoten wie bei den anderen (oben, __u unteres Auge, __f Feder)
    z=aim(FBO-FBU,(0,1,0))[:,2];L=float(np.linalg.norm(FBO-FBU));RM=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);f=federbein() if B.an('daempfer') else dict(o=P(),u=P(),f=P(),zf=(-60,-L+28));q=lambda p:(lambda:p.xf(RM,FBO))
    nd('daempfer__stock','frame',q(f['o']),FBO,RM);nd('daempfer__stock__u','daempfer__stock',q(f['u']),FBU,RM);nd('daempfer__stock__f','daempfer__stock',q(f['f']),FBO+RM@V3([0,0,f['zf'][0]]),RM)
    for q,s in(('l',-1),('r',1)):
        nd('fussrasten__stock__'+q,'frame',lambda s=s:raste(s),(s*112,-135,372));nd('fussraster_'+q,'frame',lambda s=s:soziusraste(s),SOZ[s])
        nd('blinker__stock__h'+q,'frame',lambda s=s:blinker_(s,BHO*[s,1,1],(s*62,-838,948)),BHO*[s,1,1]);nd('blinker__stock__v'+q,'steer',lambda s=s:blinker_(s,BVO*[s,1,1],(s*98,392,1012)),BVO*[s,1,1],FR)
    # ---- Lenkung: Brücken, Lenker, Lampe, Kotflügel
    B.bloecke('steer',{'bruecken':bruecken,'geber':geber_vorn,'bremsschlauch':bremsschlauch_v,'kotbolzen':kotbolzen},None,fp(0,-OFF,0),FR)
    nd('gabel__stock__o','steer',gabel_oben,fp(0,-OFF,0),FR)
    lk=lenker();nd('lenker__stock','steer',lk[0],BK,FR);gr=lambda:grip().re(gummi='kasten').xf(lk[3],lk[4]);B.tausch.setdefault('griffe__stock__l',gr);B.tausch.setdefault('griffe__stock__r',lambda:gr().mir())      # Griffe dunkelgrau
    B.haende({'stock':lk[1:]},'steer',FR,V3([14,20,-64.]))
    nd('scheinwerfer__stock','steer',lambda:maske()+maskendekor()+lampe(),(0,440,1010),MR);nd('kotfluegel__stock__v','steer',kotfluegel,(0,520,880),KR_);nd('tacho__stock','steer',tacho_lcd,TA['o'],FR)
    sp_,sa=spiegel_l();nd('spiegel__stock','steer',sp_,sa,FR)
    # ---- Gabel unten, Räder, Bremsen, Schwinge
    nd('fork_lower','steer',None,AF,FR);nd('gabel__stock__u','fork_lower',lambda:gabel_unten()+schlauchende_v(),AF,FR);nd('wheel_f','fork_lower',lambda:onx(nabe_v(),AF),AF)
    nd('swingarm',None,lambda:schwinge()+schlauch_h()+kette(),PIV);nd('wheel_r','swingarm',lambda:onx(nabe_h(),AR)+onx(kettenrad(),AR+[KR['x'],0,0]),AR)
    nd('bremsen__stock__v','fork_lower',sattel_v,AF,FR);nd('bremsen__stock__h','swingarm',sattel_h,AR);nd('bremsen__stock__rv','wheel_f',lambda:onx(scheibe_v(),AF+[-55,0,0],-1),AF);nd('bremsen__stock__rh','wheel_r',lambda:onx(scheibe_h(),AR+[62,0,0]),AR)
    for s,A,w in(('v',AF,'wheel_f'),('h',AR,'wheel_r')):
        nd('felgen__stock__'+s,w,lambda s=s,A=A:onx(felge_beta(s),A),A)
        for v in('strasse','slick'):nd(f'reifen__{v}__{s}',w,lambda v=v,s=s,A=A:onx(reifen_beta(s,v),A),A)
    # ---- Bedienteile
    nd('kickstarter','frame',kickstarter,KW,np.diag([-1.,-1,1]));nd('gear_lever','frame',schalthebel,GH);nd('brake_pedal','frame',bremspedal,BPO);nd('kickstand','frame',staender,SPO)
    # ---- Marker
    m={'ik_seat':('frame',(0,-170,913)),'ik_pass_seat':('frame',(0,-450,937)),'light_head':('steer',(0,512,985),(0,1,-.05)),'light_tail':('frame',(0,-945,944),(0,-1,0)),'cam_fp':('frame',(0,-60,1500),(0,1,-.12)),'speedo':('steer',TA['o'],-TA['R'][:,2],TA['R'][:,1]),
       'anb_kennzeichen':('frame',KZ),'anb_kennzeichen_seite':('swingarm',AR+[-126,-20,60]),'anb_ruecklicht':('frame',(0,-938,944)),'anb_gepaeck':('frame',(0,-770,960)),'anb_spoiler':('frame',(0,-900,966)),'anb_extra':('frame',(0,-860,962)),'anb_deko':('frame',(0,-700,955)),
       'anb_bug':('frame',(0,60,300)),'anb_buegel':('frame',(0,120,300)),'anb_verkleidung':('steer',(0,470,1010)),'anb_verkleidung_rahmen':('frame',(0,300,880)),'anb_tacho':('steer',TA['o']),'anb_sponsor':('frame',(-134,-470,812))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*186,-120,390)),'ik_pass_foot_'+q:('frame',(s*140,-320,606) if s<0 else (140,-345,532)),'ik_pass_hand_'+q:('frame',(s*88,-600,930)),'anb_raste_'+q:('frame',(s*112,-135,372)),'anb_blinker_v'+q:('steer',BVO*[s,1,1]),'anb_blinker_h'+q:('frame',BHO*[s,1,1],(0,-1,0))})
    B.marken(m);return B.fertig()
if __name__=='__main__':
    if len(sys.argv)<2:
        import moped_beta_tex;moped_beta_tex.alles()
    hauptprogramm('beta',build,{'fl':dict(cam=(-1.77,.084,.775),look=(0,.084,.775),lens=26,w=1300,h=900),'h34l':dict(cam=(-1.9,-2.5,1.2),look=(0,-.05,.55),lens=52)})
