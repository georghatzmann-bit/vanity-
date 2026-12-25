#!/usr/bin/env python3
"""Kawasaki Ninja 125 des Auftraggebers: Kleid und Cockpit (Kanzel, Lampe, Scheibe, Flanken, Bug, Tank, Seitendeckel, Sitz, Höcker, Heck, Rücklicht, Spiegel, Kotflügel vorn,
obere Gabelbrücke, Lenkerstummel, Hebel, Schalter, Tachogehäuse). Alle Eckpunkte sind aus den Werksbildern und den Videos mit den gerechneten Kameras geschnitten (Masse mm, x rechts, y vorn, z oben).
Werkzeug: moped_ninja_blech.Falz (ebene Felder, gerundete Kanten). Schnittstelle für moped_ninja: knoten(B), RAHMEN, LENKER, MARKEN, FARBEN.
Farben: lack = graphitgrau (trägt dekor_ninja), lack2 = glänzend schwarz, schwarz = Rahmenlack lindgrün (deshalb ist der Streifen auf der Kanzel aus 'schwarz'), scheibe = eigenes dunkles Glas."""
from moped_ninja_blech import *
from moped_ninja_blech import _rand
import functools
from moped_ninja_rad import AF,ST,FR,FF,FU,fp,voll
import moped_kit as _K
def rrect(w,h,r,step=None,c=(0,0)):return _K.rrect(w,h,r,step or (30 if r<=5 else 15),c)                 # kleine Ecken brauchen weniger Stufen (gilt nur in diesem Modul)
def rev(prof,n=48,*a,**k):r=float(np.asarray(prof,float)[:,0].max());return _K.rev(prof,min(n,14 if r<7 else 20 if r<12 else 28 if r<20 else 40),*a,**k)
def lathe(prof,n=48,r=.6,step=None,**k):return rev(fillet(prof,r,step or (95 if np.ndim(r)==0 and r<=.8 else 48),k.get('closed_prof',False)),n,**k)
FARBEN={'scheibe':((.012,.013,.015,.62),0,.04)}
M1=V3([-1,1,1.])
def schr(d,pos,n,kopf=None,typ='inbus',m='bruenier',**k):return bolt(d,kopf,typ=typ,**k).xf(aim(n),V3(pos,float)).re(schraube=m,schwarz='plastik')      # 'schwarz' ist hier lindgruen
# ================================================================ Dekor-Atlas (4096 x 2048): Ausschnitte, siehe moped_ninja_tex
AT=(4096,2048);DS=dict(y0=-500.,z1=870.,s=5.,u0=0,v0=0);DF=dict(y0=50.,y1=700.,z1=830.,s=1.9,v0=1204,ur=0,ul=1240)
def uv_seite(V,N):return np.stack([(DS['u0']+(V[:,1]-DS['y0'])*DS['s'])/AT[0],(DS['v0']+(DS['z1']-V[:,2])*DS['s'])/AT[1]],1)
def uv_flanke(V,N):
    r=V[:,0]>0;u=np.where(r,DF['ur']+(V[:,1]-DF['y0'])*DF['s'],DF['ul']+(DF['y1']-V[:,1])*DF['s']);return np.stack([u/AT[0],(DF['v0']+(DF['z1']-V[:,2])*DF['s'])/AT[1]],1)
# ================================================================ Seitendeckel
def seitendeckel():
    k=Falz(dict(a=(114,-486,705),b=(122,-355,733),c=(136,-302,738),d=(127,-256,727),e=(120,-193,724),e1=(124.7,-174,727.5),e2=(120.5,-159,741),e3=(109,-150.5,757),g=(95,-154,773),h=(112,-90,795),i=(131,-38,815),j=(156,55,850),k=(172,122,864),l=(133,201,847),m=(76,281,826),n=(70,298,816),
        o=(127,220,771),p=(140,182,757.5),q=(145,130,738),r=(144,79,719),s=(142,45,696),t=(140,3,683),u=(135,-69,686),v=(123,-207,638),w=(111,-256,668),x=(113,-360,668),y=(116,-407,662),
        F1=(128,-359,683),F2=(142,-203,682),G1=(146,-160,709),G2=(147,-100,700),H=(141,35,722)),r=4,luft=2.2,weg=(0,-60,740),weich=0)
    k.f('a y x F1').f('a F1 c b').f('F1 F2 d c').f('F2 G1 e d').f('x w F2 F1').f('w v F2').f('F2 v u G2').f('F2 G2 G1').f('G1 e1 e').f('G1 e2 e1').f('G1 G2 h g e3 e2').f('G2 u i h').f('u H j i').f('u t s r H').f('H r q k j').f('q p o k').f('o n m l k')
    # nur die echten Knicke sind scharf; dazwischen spannen sich ruhige Flaechen mit grossen Radien
    k.kante('F1 F2',14).kante('F1 c',40).kante('F2 d',40).kante('F2 w',5).kante('F2 v',5).kante('F2 G2',26).kante('F2 G1 e',30).kante('G1 e1',30).kante('G1 e2',30).kante('G1 e3',30).kante('G1 g',30).kante('G1 h',30).kante('G1 G2',30).kante('G2 h',60).kante('G2 u i',60).kante('H j',60).kante('u H r',50).kante('u s',50).kante('u r',50).kante('H q',60).kante('H k',60).kante('q k',60).kante('p k',60).kante('k o',3).kante('n k',40).kante('m k',40).ecke('h i j l',50).ecke('d',40).ecke('e e1 e2 e3',14)
    k.spar=2.9;k.lang=60;k.innf=6.5;return schale(k,'lack',uv2=uv_seite,umbug=9,t=4.4)
# ================================================================ Flanke (Seitenteil der Verkleidung)
BL=V3([176,492,649.])                                                               # Loch, in dem serienmaessig der Blinker sitzt
@functools.lru_cache(None)
def _flanke_loch():
    """sechs Ecken des Blinkerlochs genau auf der Flaeche der Flanke (gleiches Teil ohne Loch, dort durchgestochen)"""
    V,N,T,*_=_flanke_falz(False).netz();ex,ey=V3([0,1.,0]),V3([-.05,0,1.]);o=[]
    for i in range(6):
        h=BL+ex*13.5*math.cos(rad(60*i+30))+ey*13.5*math.sin(rad(60*i+30));Q=V[T][:,:,1:];a,b,c=Q[:,0],Q[:,1],Q[:,2];q=h[1:];d=lambda u,v:u[:,0]*v[:,1]-u[:,1]*v[:,0];f=d(b-a,c-a);f=np.where(np.abs(f)<1e-9,1e-9,f);w1=d(q-a,c-a)/f;w2=d(b-a,q-a)/f;m=(w1>=-1e-6)&(w2>=-1e-6)&(w1+w2<=1+1e-6);x=(V[T][:,0,0]*(1-w1-w2)+V[T][:,1,0]*w1+V[T][:,2,0]*w2)[m].max();o.append((x,h[1],h[2]))
    return o
def _flanke_falz(loch=True):
    pt=dict(A1=(155,63,678),A2=(163,153,723.5),A2b=(152,208,742),A3=(140,250,772),A3b=(124,292,789),A4=(150,372,805),A5=(196,456,813),A6=(172,582,772),A7=(146,640,741),A8=(109,690,711),K1=(177,101,659),K2=(205,190,688.5),K3=(215,288,721),K4=(212,369,745),K5=(203,452,794),
        T2=(183,207,721),T3=(194,312,766),T4=(200,375,786),N2=(186,467,737),N3=(166,551,725),N4=(152,626,706),M1=(184,313,649),M2=(181,389,664),M3=(172,469,679),M4=(162,560,691),
        B1=(178,71,452),B2=(165,133,384),B3=(180,272,450),E5=(150,368,450),E4=(161,407,486),E3=(160,462,541),E2=(149,521,600),E1=(141,614,662),U5=(190,365,521),U4=(192,436,572),U3=(183,519,639),U2=(172,571,672),
        L1=(205.6,397,757.5),Q2=(192,474,722.5),Q3=(172,557,711),N4b=(153,617,713.6),R6=(177.5,580,761),R7=(152.5,637,732.5))      # Schriftfeld liegt vertieft: Band darueber (R) und darunter (Q), Q ist zugleich der scharfe Knick bis zur Spitze
    if loch:pt.update({f'H{i}':h for i,h in enumerate(_flanke_loch())})
    k=Falz(pt,r=3.4,luft=2.2,weg=(0,350,600),weich=0)
    k.f('A1 K1 T2 A2').f('K1 K2 T2').f('K2 K3 T3 T2').f('A2 T2 T3 A2b').f('A2b T3 A3').f('K3 K4 T4 T3').f('A3 T3 A3b').f('A3b T3 T4 A4').f('T4 K5 A5 A4').f('K4 K5 T4')
    k.f('K4 L1 K5').f('K4 Q2 N2 L1').f('N2 Q2 Q3 N3').f('N3 Q3 N4 N4b').f('N4 A8 N4b').f('K5 R6 A6 A5').f('R6 R7 A7 A6').f('R7 A8 A7')
    k.f('L1 N2 K5').f('K5 N2 R6').f('N2 N3 R6').f('N3 N4b R7 R6').f('N4b A8 R7')
    k.f('K1 M1 K3 K2').f('M1 M2 K4 K3').f('M2 M3 Q2 K4').f('M3 M4 Q3 Q2').f('M4 N4 Q3')
    k.f('B1 B2 B3').f('B1 B3 U5').f('B1 U5 M1').f('M1 U5 M2').f('M2 U5 U4 M3').f('M4 U3 U2 N4').f('B3 E5 E4 U5').f('U5 E4 E3 U4').f('U4 E3 E2 U3').f('U3 E2 E1 U2').f('U2 E1 A8 N4')
    if loch:k.f('M3 H2 H1 M4').f('M4 H1 H0').f('M4 H0 H5 U3').f('U3 H5 H4').f('U3 H4 H3 U4').f('U4 H3 M3').f('M3 H3 H2')                               # Feld mit dem Blinkerloch (Sechseck)
    else:k.f('M3 U4 U3 M4')
    # scharf: Oberkante K1..K5, Absatz bei der Schrift, Unterkante bis zur Spitze; alles andere sind ruhige Flaechen mit grossen Radien
    k.kante('K1 K2 K3 K4 Q2 Q3 N4 A8',1.8).kante('K4 K5',2.6).kante('L1 K5',2.6).kante('L1 N2 N3 N4b A8',2.6).kante('K5 R6 R7 A8',2.2).kante('K4 L1',30).kante('N2 Q2',40).kante('N3 Q3',40).kante('N4 N4b',30).kante('R6 A6',30).kante('R7 A7',30).kante('K5 A5',20)
    k.kante('U4 U3 U2 N4',4).kante('U5 U4',9).kante('B1 U5',26).kante('B3 U5',50).kante('B1 B3',60).kante('T2 T3 T4 K5',26)
    k.kante('K2 T2',50).kante('K3 T3',50).kante('K4 T4',50).kante('K1 T2',40).kante('A2 T2',90).kante('A3 T3',90).kante('A3b T3',90).kante('A2b T3',90).kante('A4 T4',90).kante('M1 M2 M3 M4',15).kante('M4 N4',10).kante('K3 M1',60).kante('K4 M2',60).kante('Q2 M3',50).kante('Q3 M4',50).kante('K5 N2',40).kante('N2 R6',40).kante('N3 R6',40).kante('N4b R7',40)
    k.kante('M1 U5',60).kante('M2 U5',60).kante('M3 U4',60).kante('M4 U3',60).kante('U5 E4',60).kante('U4 E3',60).kante('U3 E2',60).kante('U2 E1',60).ecke('A4 A6 A7 E2 E3 A2 A2b A3 A3b',60)
    for a in(('M3 H2','M4 H1','M4 H0','U3 H5','U3 H4','U4 H3','M3 H3') if loch else ()):k.kante(a,60)
    return k
def flanke():
    k=_flanke_falz();k.spar=3.;k.lang=62;k.innf=6.5;p=schale(k,'lack',uv2=uv_flanke,umbug=9,t=4.4)
    n=V3([1.,0,.05]);M=aim(n,(0,0,1));hx=lambda r:V3([(r*math.cos(rad(60*i+30)),r*math.sin(rad(60*i+30))) for i in range(6)]);p.add(ext(hx(15.4),-9,-5.5,.6).xf(M,BL),'plastik');p.add(ext(circle(10.6,26),-6,-3.,.7,k=1,bot=False).xf(M,BL),'lack',dict(uv2=uv_fleck('streifgrau')))      # heller Stopfen im Blinkerloch (Video v3, v4)
    a=spline(V3([(155,62.7,678.3),(158,82.4,690.4),(160.5,105.8,702),(162.5,129.9,713.7),(163,152.6,723.6),(159,180.1,731.5),(152,208,742),(140,249,772)]),26);l=spline(V3([(148,66,692),(150.5,82.1,706),(153.5,102.8,715.3),(157.5,127.6,724.8),(159.5,148.3,732.8),(158.5,176,740.5),(153.5,203,751),(139.5,247,777)]),26)      # hochgezogener Rand am gruenen Rohr (v1, v2, v5)
    d=np.gradient(a,axis=0);w=l-a;w/=np.linalg.norm(w,axis=1,keepdims=True);d/=np.linalg.norm(d,axis=1,keepdims=True);q=np.cross(d,w);q/=np.linalg.norm(q,axis=1,keepdims=True);q*=np.sign(q[:,:1]);a_=a-w*3.5-q*.6
    p.add(voll(loft([V3([x+o,y+o-m*.3,y+o*.7,y-o*.2+m*.8,y-o*1.6+m*.8,y-o*2.4,x-o*2.2]) for x,y,o,m in zip(a_,l,q,w)])),'lack',dict(uv2=uv_flanke))
    return p
def luftkanal():
    """schwarzes Teil hinter der Flanke (Videos v1..v3, Werksbild Seite): Rand mit Spitze hinten, vertieftes Feld mit Schraube, Arm nach unten mit schraeger Innenflaeche, breite Kante nach innen"""
    k=Falz(dict(S=(152,-12,591),A=(174,92,662),F=(174,236,641),Si=(154,16,586),Ai=(173,86,638),Fi=(167,210,633),PU=(147,43,574),Pm=(158,150,612),G=(170,74,456),GV=(173,117,487),R=(167,60,505),KN=(141,97,528),KV=(148,133,512),A2=(134,90,668),S3=(126,-4,602)),r=3.,luft=.8,weg=(100,120,560),weich=0)
    k.f('S Si Ai A').f('Ai Fi F A').f('Si PU Pm Fi Ai').f('S G R Si').f('G GV R').f('Si R KN PU').f('R GV KV KN').f('S A A2 S3')
    k.kante('S A',2.).kante('Ai Si',2.).kante('Si R',6.).kante('R GV',6.).kante('KN R',90).kante('G R',90);k.matt=1;k.spar=3.2;k.innf=6.;k.lang=80
    p=schale(k,'plastik',umbug=7,t=4.);p+=schr(6,(161,48,600),(1,-.25,-.25),13,k=3.2);return p
def sturzpad():
    """grosses schwarzes Sturzpad im Fenster der Verkleidung (rechts; aus v1, v2, v3 und v5 vermessen): oben gewoelbte Dreiecksflaeche, schraege Aussenflaeche mit Schraube, steht 45 mm ueber"""
    k=Falz(dict(E=(166,46,582),N=(203,112,585),C=(243,170,561),M=(172,128,604),D=(163,196,584),e=(168,52,563),b=(212,114,547),b2=(236,146,547),c=(239,171,550),d=(160,200,560),Ei=(154,50,574),Mi=(153,126,592),Di=(151,196,573),Eb=(154,54,561),Bb=(152,120,545),Db=(150,200,556)),r=5,weich=0,weg=(180,125,572))
    k.f('E N M').f('N C D M').f('e b N E').f('b b2 C N').f('b2 c C').f('c d D C').f('e Eb Bb b').f('b Bb Db d c b2').f('E M Mi Ei').f('M D Di Mi').f('d Db Di D').f('Eb e E Ei').f('Db Bb Eb Ei Mi Di')
    k.kante('E N C',8).kante('N M',120).kante('E M D',9).kante('e b b2 c d',9).kante('C D',10).kante('b N',60).kante('b2 C',50);k.spar=2.4;p=schale(k,'plastik',inn=False)
    n=unit(np.cross(V3([203,112,585.])-V3([168,52,563.]),V3([0,0,1.])));c=V3([207,108,562.]);c=c+n*(np.dot(V3([203,112,585.])-c,n)+.6);M=aim(n,(0,0,1))
    p.add(ext(circle(10.5,26),-3,.3,.3,[],k=1).xf(M,c),'gummi');p.add(ext(circle(6.4,20),-3,2.4,.8,k=1).xf(M,c),'stahl');p.add(ext(circle(3,6),2.3,2.7,.1,k=1).xf(M,c),'gummi')
    p.add(tube([(104,128,563),(156,128,566)],14,20),'plastik');return p
def spiegeldreieck():
    """schwarzes Feld zwischen Kanzelkante, Flanke und Lenker (rechts)"""
    k=Falz(dict(a=(186,600,789),b=(166,584,776),c=(196,464,815),d=(168,440,820),e=(150,470,852),f=(162,520,900),g=(180,545,874),h=(196,512,834)),r=4,luft=1.,weg=(60,520,700),weich=.2).f('a b c h').f('a h g').f('g h e f').f('h c d e')
    return schale(k,'plastik',umbug=6)
# ================================================================ Bug
def bug():
    pt=dict(a=(163,131,385),b=(178,271,447),c=(149,366,447),d=(128,312,392),e=(116,333,352),f=(68,347,200),g=(84,113,201),h=(96,-49,215),i=(97,-125,218),j=(110,-194,274),k=(126,-95,274),l=(136,-49,303),m=(144,9,337),n=(150,65,363),o=(156,95,372),q=(157,115,371),
        r=(149,231,390),s=(150,160,352),S1=(147,137,341),S2=(147,163,342),S3=(127,229,268),W=(110,5,250),W2=(108,130,255),Z=(120,250,262))
    k=Falz(pt,r=3.6,luft=1.8,weg=(0,100,300),weich=.15);k.f('a b r s').f('b c d r').f('r d e').f('s r e Z').f('e f Z').f('Z f g W2').f('W2 g h W').f('W h i').f('W i j k').f('l W k').f('m W l').f('n S1 W m').f('o q S1 n').f('q a s S2').f('q S2 S1').f('S1 S3 W2 W').f('S2 s Z S3').f('S3 Z W2')
    k.kante('W2 S1 W',20).kante('Z W2 W i',14).kante('s r Z',18);p=schale(k,'lack2',umbug=7)
    p+=schr(6,(116,-58,270),(1,-.1,-.2),15,k=3);return p
def bugboden():
    """Querstueck, das die Bughaelften vorn unten verbindet (Rohr und Oelwanne bleiben frei)"""
    p=P();p.add(ext(V3([(-66,0),(66,0),(60,16),(-60,16)]),-1.4,1.4,1).xf(aim((0,.94,-.34),(0,.3,.95)),(0,338,212)),'plastik');return p

# ================================================================ Kanzel: Haube mit Lindgruen-Streifen, Lampe, Scheibe
def kanzel():
    k=Falz(dict(r1=(88,555,990),r2=(122,553,964),r3=(168,518,917),r5=(186,543,881),r6=(188,561,856),r7=(194,606,792),j1=(171,589,776),j2=(118,676,726),j3=(80,691,714),l5=(33,751,711),l4=(43,741,738),l3b=(86,725,779),l3a=(97,721,797),l1=(110,630,899),
        l2=(0,706,858),b=(0,676,900),c=(57,627,925),d=(72,587,954),s1=(137.5,662,814.4),s2=(160,634,813),gr=(183.2,539,886.8),gm=(130.5,665,819),gl=(97.7,717.3,800.8),ll=(91.8,722.9,788.4),e2=(116,678,782),e3=(70,716,757),t=(0,701,872),t2=(84,634,914),h1=(114,679,762),h2=(97,690,757),h2b=(84,701,745),h3=(77,703,730),h4=(108,681,723)),r=3.6,luft=1.4,sym=True,weg=(0,560,800),weich=.18,breit=26)
    k.f('r3 gr l1 r2').f('gr gm l1').f('gm gl l1').f('r2 l1 t2').f('r2 t2 d r1').f('t2 c d').f('t2 l1 t b').f('t2 b c').f('l1 l2 t')
    k.f('r6 s2 s1 r5','schwarz').f('s2 ll l3a s1','schwarz').f('gr r5 s1 gm','lack').f('s1 l3a gl gm','lack').f('s2 l3b ll').f('r7 e2 s2 r6').f('e2 l3b s2').f('e2 e3 l3b').f('e3 l4 l3b').f('r7 j1 e2').f('j1 j2 e2').f('e2 e3 h2 h1').f('e3 h2b h2').f('e3 j3 h3 h2b').f('j3 j2 h4 h3').f('j2 e2 h1 h4').f('j3 l5 l4 e3')
    k.kante('r5 s1 l3a',4).kante('gr gm gl',4).kante('r6 s2 ll',2.2).kante('s2 l3b',30).kante('s1 s2',30).kante('s1 gm',30).kante('r2 l1',26).kante('l1 gm',30).kante('gr l1',26).kante('r2 t2 l1',16).kante('l1 t',7).kante('t2 b',12).kante('b t l2',14).kante('s2 e2',14);k.innf=7.;k.spar=2.7;p=schale(k,'lack2',umbug=9,t=4.2);p.it=[(g,m,dict(uv2=uv_fleck('streifgrau')) if m=='lack' else b) for g,m,b in p.it];q=P()      # duenne graue Linie ueber dem Streifen: Farbfleck im Dekorbogen
    
    for g,m,b in p.it:                                                                                      # enge Ecke neben der Lampe: Umbug und Innenhaut dort beidseitig
        c=g.V[g.T].mean(1);w=np.max(np.abs(np.abs(c)-[105,681,724])/[17,14,12],1)<1
        if m=='plastik' and w.any():T=np.asarray(g.T)[w];q.add(Geo(g.V-normalen(g.V,g.T)*.06,T[:,::-1]),m)
    return p+q
LAMP=dict(l1=(108,632,896),l2=(0,708,855),l3a=(96,723,797),l3b=(85,727,779),l4=(42,743,738),l5=(31,753,712),u=(0,759,713))
def lampe_():
    """eine breite Lampe: klare Streuscheibe, dahinter schwarzer Rahmen mit Dreiecksfeldern aussen, Reflektor mit senkrechten Facetten, H4-Birne, unten das Standlicht"""
    p=P();L=LAMP
    k=Falz(dict(**L,m1=(0,741,800),m2=(0,759,748),q=(52,731,795)),r=7,luft=1.6,sym=True,weg=(0,600,800),weich=.5,breit=30).f('l1 l3a q l2').f('q m1 l2').f('l3a l3b l4 q').f('l4 m2 m1 q').f('l4 l5 u m2')
    g_=schale(k,'glas',inn=False,umbug=11,rmat='kasten');p+=g_+P(*[(Geo(g.V-normalen(g.V,g.T)*.06,g.T[:,::-1]),m,b) for g,m,b in g_.it if m=='kasten'])                     # Glasrand auch von innen sichtbar
    # Rahmen dahinter: schwarze Maske, folgt der Streuscheibe im Abstand von 12 mm
    from shapely.geometry import Polygon
    n=unit((0,.93,.36));up=unit((0,-.36,.93));C0=V3([0,700,790.]);R=np.stack([V3([-1.,0,0]),up,n],1);loc=lambda q:((np.atleast_2d(V3(q,float))-C0)@R);hin=lambda g:g.xf(R,C0)
    um=[L['l2'],L['l1'],L['l3a'],L['l3b'],L['l4'],L['l5'],L['u']];o=loc(um)[:,:2]*[-1,1];o=np.concatenate([o,(o*[-1,1])[1:-1][::-1]]);o=ccw(inset(ccw(o),2.5));zu=lambda g:ccw(np.asarray(g.exterior.coords)[:-1]);mk=Polygon(o)
    tf=lambda x,y:28-.15*np.abs(x)-np.maximum(y,0)*(.15+.0023*np.abs(x))
    halb=lambda q:V3(q+[(-x,y) for x,y in q[::-1] if abs(x)>1e-6])
    ref=halb([(0,-30),(19,-28),(75,-11),(80,39),(85,63),(64,87),(54,94),(23,100),(0,100)]);ref=zu(mk.buffer(-3.5).intersection(Polygon(ref)).buffer(-2.5).buffer(2.5))
    st=zu(mk.buffer(-3).intersection(Polygon(halb([(0,-78),(20,-70),(28,-58),(31,-34),(0,-37)]))))
    fl=mk.difference(Polygon(ref)).difference(Polygon(st));g=zellen(fl,np.linspace(-114,114,13),np.linspace(-110,130,11));V=g.V.copy();V[:,2]=tf(V[:,0],V[:,1]);p.add(hin(Geo(V,g.T)),'kasten');p.add(hin(Geo(V-[0,0,1.6],g.T[:,::-1])),'kasten')
    def topf(ko,tief,mi,k,mat,n=40,m=5):
        a=ccw(resample(ko,n,True));z=tf(a[:,0],a[:,1]);w=np.linspace(0,1,m);Q=np.stack([np.c_[mi+(a-mi)*(1-(t**2.2)*(1-k)),z*(1-math.sin(t*math.pi/2))+tief*math.sin(t*math.pi/2)] for t in w]);g=grid(Q,False,True);q=g.V[g.T];g=g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])[:,2].sum()>0 else g.flip();return P((g,mat,None),(cap(Q[-1][:,:2],tief,True),mat,None))
    for a in((ref,-52,V3([0,22.]),.72,'plastik'),(st,-18,V3([0,-54.]),.55,'plastik')):p+=P(*[(Geo(g.V-[0,0,1.6],g.T[:,::-1]),m,b) for g,m,b in topf(*a).it]).xf(R,C0)      # Rueckseite des Lampentopfs
    p+=topf(ref,-52,V3([0,22.]),.72,'licht_vorn').xf(R,C0);p+=topf(st,-18,V3([0,-54.]),.55,'licht_vorn').xf(R,C0)
    for x,o_,u_ in((16,14,-24),(36,30,-20),(54,38,-14)):                                                                          # Facetten: der Spiegel ist senkrecht geteilt, die Stege stehen vor
        for s in(-1,1):p.add(hin(ext(rrect(1.8,o_-u_,.6),-54,-26+x*.05,.5,k=1,bot=False).xf(None,(s*x,(o_+u_)/2,0))),'licht_vorn')
    for s in(-1,1):
        p.add(hin(ext(rrect(38,2.,.8),-54,-20,.5,k=1,bot=False).xf(None,(s*54,44,0))),'chrom')                                       # Absatz ueber den Facetten
        for i in range(5):p.add(hin(ext(rrect(1.3,20,.5),-50,-24-i*2.5,.4,k=1,bot=False).xf(rotm((0,0,1),-s*14),(s*(38+i*7.),57-i*1.5,0))),'licht_vorn')
    p.add(hin(lathe([(24,-50),(24,2),(22.6,3.6),(20.5,3.6),(19.4,1.5),(14.5,-1.),(14.,.4),(9.5,1.4),(0,2.)],40,.5).xf(None,(0,48,0))),'motor');p.add(hin(rev([(19.6+.9*math.cos(rad(a)),.9*math.sin(rad(a))) for a in range(0,360,60)],36,closed_prof=True).xf(None,(0,48,2.6))),'chrom')                # runde Blende vor der Birne
    for s in(-1,1):p.add(hin(ext(ccw(V3([(s*4,-42),(s*13,-40),(s*9,-68)])),-20,8,1.2,k=1,bot=False)),'chrom');p.add(hin(ext(ccw(V3([(s*17,-40),(s*25,-39),(s*21,-60)])),-20,2,1.2,k=1,bot=False)),'chrom')
    for s in(-1,1):                                                                                                              # Dreiecksfelder in den oberen Spitzen
        q=ccw(V3([(s*68,90),(s*98,114),(s*87,72)]));a=np.c_[inset(q,1.),tf(q[:,0],q[:,1])+.4];m=np.r_[q.mean(0),tf(q[:,0],q[:,1]).mean()-7];p.add(hin(Geo(np.r_[a,m[None]],[[0,1,3],[1,2,3],[2,0,3]])),'plastik')
    a=ccw(resample(o,56,True));z=tf(a[:,0],a[:,1]);Q=np.stack([np.c_[a*.7+[0,-4],z*0-112],np.c_[a*.8+[0,-3],z*0-92],np.c_[a,z-22],np.c_[a,z-.3]]);g=grid(Q,False,True);q=g.V[g.T];m=q.mean(1);g=g if np.sum(np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])[:,:2]*m[:,:2])>0 else g.flip();p.add(hin(g),'plastik');p.add(hin(cap(Q[0][:,:2],-112,False)),'plastik');return p
LICHT=('glas','licht_vorn')
def lampe():return P(*[q for q in lampe_().it if q[1] in LICHT])
def lampenrahmen():return P(*[q for q in lampe_().it if q[1] not in LICHT])
def scheibe():
    """hohe, dunkel getoente Scheibe: Kontur aus den Bildern, quer wie eine Parabel gewoelbt, drei Befestigungen"""
    E=V3([(2,506,1094),(40,503,1090),(71,491,1077),(100,478,1062),(121,470,1052),(121,477,1036),(111,494,1024),(98,517,1013),(89,541,1003),(85,557,990),(79,574,972),(71,590,954),(56,628,927),(30,662,911),(2,690,904)]);n=16;m=26
    ce=resample(V3([(0,506,1094),(0,580,1023),(0,628,978),(0,690,904)]),60);sr=resample(E[4:],m);sr=np.stack([bsp(np.arange(m),sr[:,i],np.arange(m),1.2) for i in range(3)],1);q=np.linspace(-1,1,2*n+1);aq=np.abs(q);rows=[]
    def reihe(e,c):return np.stack([q*e[0],c[1]+(e[1]-c[1])*aq**1.9,c[2]+(e[2]-c[2])*aq**1.9],1)
    g0=reihe(sr[0],ce[0]);x0=aq*sr[0][0];ob=np.stack([x0*0,np.interp(x0,E[:5,0],E[:5,1]),np.interp(x0,E[:5,0],E[:5,2])],1);ob=ob-g0*[0,1,1]
    for i,t in enumerate(np.linspace(0,1,m)):rows.append(reihe(sr[i],ce[int(round(t*59))])+ob*max(0.,1-t/.4)**2)
    g=grid(np.stack(rows));Q=g.V[g.T];n_=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);T=g.T if n_[:,1].sum()>0 else g.T[:,::-1];V,T,N=duenn(g.V,T);t=3.;p=P();p.add(Geo(V,T,None,N[T]),'scheibe');p.add(Geo(V-N*t,T[:,::-1],None,-N[T[:,::-1]]),'scheibe')
    for l in schleifen(_rand(T)):l=np.array(l);p.add(streif([V[l]-N[l]*t,V[l]]),'scheibe')
    return p
def scheibenschrauben():
    p=P()
    for q,nn in(((66,592,949),(.55,.55,.62)),((-66,592,949),(-.55,.55,.62)),((0,672,921),(0,.62,.78))):p+=schr(5,q,nn,10,k=2.4,washer=False);p.add(rev([(7,0),(7,.8),(5.2,1.4)],16).xf(aim(nn),V3(q,float)),'gummi')
    return p
def bsp(x,y,xn,s):
    from scipy.ndimage import gaussian_filter1d
    z=gaussian_filter1d(np.r_[2*y[0]-y[6:0:-1],y,2*y[-1]-y[-2:-8:-1]],s)[6:-6];return z
def innenblende():
    """schwarze Blende unter dem Tacho: Zunge zum Lenkkopf mit zwei Rippen, die unten zusammenlaufen, dazwischen eine Tasche (v4_0020); haengt an der Kanzel, bleibt beim Lenken stehen (Gabelrohr schwenkt bis y 487, die schmale Zunge laeuft dazwischen durch)"""
    k=Falz(dict(a0=(0,508,926),a1=(62,508,926),a2=(118,545,952),c0=(0,548,852),c1=(72,548,850),c2=(158,566,846),d2=(160,522,902)),r=5,sym=True,weg=(0,900,700),weich=.2).f('a0 c0 c1 a1').f('a1 c1 c2 d2').f('a1 d2 a2');p=schale(k,'plastik',umbug=5)
    M=np.stack([V3([1.,0,0]),V3([0,.475,.88]),V3([0,-.88,.475])],1);o=V3([0,473,864]);q=lambda h:ccw(fillet(sym_(h),3,20,True))
    p.add(ext(q([(0,-2),(27,-2),(34,8),(56,71),(0,71)]),-14,0,2.4,k=1).xf(M,o),'plastik')
    p.add(ext(q([(0,7),(13,7),(17,12),(37,70),(0,70)]),-1,10,2.6,[ccw(fillet([(-22,58),(-4,17),(4,17),(22,58)],2.5,20,True))],k=1,bot=False).xf(M,o),'plastik')
    p.add(ext(ccw([(-27,56),(27,56),(27,60),(-27,60)]),-1,4.5,1.,k=1,bot=False).xf(M,o),'plastik')
    for s in(1,-1):                                                                                                               # Taschenrahmen in den Seitenfeldern
        n=unit(np.cross(V3([72-62,40,-76]),V3([98,14,-24])));n=n if n[1]<0 else -n;u=unit(V3([98,14,-24]));v=np.cross(n,u);O=V3([112,535,885]);M2=np.stack([u,v,n],1);w=[(-30,20),(24,14),(34,-14),(-22,-22)]
        g=ext(ccw(fillet(w,4,20,True)),-2,4,1.4,[ccw(fillet([(-23,14),(20,9.5),(27,-9),(-17,-15.5)],3,20,True))],k=1,bot=False).xf(M2,O);p.add(g if s>0 else P((g,'plastik',None)).mir().it[0][0],'plastik')
    return p
# ================================================================ Haut aus Querschnitten (Tank, Sitz): y -> [(x,z)...], quer und laengs mit Splines
class Haut:
    def __init__(s,sec,unten):
        """unten(x,z,y) -> verdeckter Punkt unter der letzten Spalte"""
        from scipy.interpolate import CubicSpline
        ys=np.array(sorted(sec),float);C=V3([list(sec[int(y)])+[unten(*sec[int(y)][-1],y)] for y in ys]).astype(float);m=C.shape[1];M=np.concatenate([(C[:,1:]*[-1,1])[:,::-1],C],1)
        s.m=m-1;s.y0,s.y1=ys[0],ys[-1];s.f=CubicSpline(ys,M,axis=0,bc_type='natural');s.g=CubicSpline(np.arange(-s.m,s.m+1),np.eye(2*s.m+1),bc_type='natural');s.w=None
    def roh(s,y,v):y,v=np.atleast_1d(y).astype(float),np.atleast_1d(v).astype(float);q=np.einsum('ij,ijk->ik',s.g(v),s.f(y));return np.stack([q[:,0],y,q[:,1]],1)
    def n0(s,y,v):a=s.roh(y+.8,v)-s.roh(y-.8,v);b=s.roh(y,v+.02)-s.roh(y,v-.02);n=np.cross(b,a);return n/np.linalg.norm(n,axis=1,keepdims=True)
    def p(s,y,v,h=0.):y,v=np.atleast_1d(y).astype(float),np.atleast_1d(v).astype(float);return s.roh(y,v)+s.n0(y,v)*((s.w(y,v) if s.w else y*0)+h)[:,None] if s.w or np.any(h) else s.roh(y,v)
    def n(s,y,v):a=s.p(y+.8,v)-s.p(y-.8,v);b=s.p(y,v+.02)-s.p(y,v-.02);n=np.cross(b,a);return n/np.linalg.norm(n,axis=1,keepdims=True)
    def flaeche(s,pg,ys,vs,h=0.):
        """Stueck der Haut (Flaeche pg im Feld y,v), Schnittkanten genau auf pg"""
        from shapely.affinity import scale
        g=zellen(scale(pg,1,45,origin=(0,0)),ys,np.asarray(vs)*45);y,v=g.V[:,0],g.V[:,1]/45;V=s.p(y,v,h);N=s.n(y,v);T=g.T;q=s.roh(y,v)[T];w=np.einsum('ij,ij->i',np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]),s.n0(y,v)[T].mean(1))<0;T=T.copy();T[w]=T[w][:,::-1];return Geo(V,T,None,N[T])
    def v_z(s,y,z,a=1.,b=4.6):
        """v auf der rechten Seite, bei dem die Haut die Hoehe z hat"""
        t=np.linspace(a,b,60);o=[]
        for yy,zz in zip(np.atleast_1d(y),np.atleast_1d(z)):q=s.roh(np.full(60,yy),t)[:,2];o.append(np.interp(-zz,-q,t))
        return np.array(o)
TK_={-200:((0,795),(16,794.6),(30,792),(56,773),(72,752)),-178:((0,828),(18,827),(33,823),(62,800),(80,772)),-154:((0,860),(22,858),(41,853),(74,818),(92,776)),-101:((0,907),(48,902),(68,891),(97,848),(110,793)),-39:((0,938),(58,930),(97,911),(121,868),(130,814)),14:((0,964),(64,956),(122,926),(141,888),(143,834)),
     61:((0,977),(64,972),(145,931),(153,899),(150,852)),106:((0,973),(64,969),(140,933),(154,906),(155,862)),163:((0,959),(60,955),(122,927),(147,893),(150,857)),215:((0,934),(52,930),(100,908),(125,878),(122,846)),255:((0,912),(45,908),(85,885),(101,860),(94,834)),292:((0,888),(38,884),(66,867),(76,850),(71,824)),318:((0,857),(32,855),(55,843),(63,829),(62,812)),334:((0,826),(26,824),(44,816),(51,806),(50,794))}
class Tankhaut(Haut):
    """Haut mit Knicklinie bei |v| = 2 (von der Schulter vor dem Deckel schraeg nach hinten zum Sitz): oben Plateau, daneben Flanke; nach vorn laeuft der Knick in eine runde Schulter aus"""
    def __init__(s,sec,unten):
        from scipy.interpolate import CubicSpline
        super().__init__(sec,unten);m=s.m;n=2*m+1;A=CubicSpline(np.arange(-2,3),np.eye(5),bc_type='natural');C=CubicSpline(np.arange(2,m+1),np.eye(m-1),bc_type='natural')
        def g(v):
            W=np.zeros((len(v),n));i=np.abs(v)<=2;W[i,m-2:m+3]=A(v[i]);j=v>2;W[j,m+2:]=C(v[j]);j=v<-2;W[j,:m-1]=C(-v[j])[:,::-1];return W
        s.k=g
    def roh(s,y,v):
        y,v=np.atleast_1d(y).astype(float),np.atleast_1d(v).astype(float);t=np.clip((y-66)/80,0,1);f=t*t*(3-2*t);d=np.interp(y,[-120,40,66,146],[.10,.055,.06,.6]);W=np.zeros((len(v),2*s.m+1))
        for a,w in zip((-.861136,-.339981,.339981,.861136),(.173927,.326073,.326073,.173927)):W+=w*s.k(v+d*a)
        W=W*(1-f)[:,None]+s.g(v)*f[:,None];q=np.einsum('ij,ijk->ik',W,s.f(y));return np.stack([q[:,0],y,q[:,1]],1)
@functools.lru_cache(None)
def _tank():
    from shapely.geometry import Polygon,Point
    H=Tankhaut(TK_,lambda x,z,y:(x*.93,z-24));f=Polygon([(43,2.25),(68,3.1),(100,3.72),(126,4.1),(150,5.2),(360,5.2),(360,1.4),(255,1.55),(215,1.74),(163,1.93),(100,2.03),(60,2.09)]);sk=lambda pg,k:Polygon([(a,b*k) for a,b in pg.exterior.coords]);g=sk(f,45.);g=g.buffer(-8).buffer(8);H.feld=[sk(g,1/45.)]+[sk(g.buffer(k),1/45.) for k in(-1.,-2.4,2.,8.)]
    import shapely
    KN_=V3([(36,2.1),(68,3.1),(100,3.72),(126,4.1),(150,5.2)])
    def w(y,v):
        av=np.abs(v);q=shapely.points(y,av*45);h=np.clip(shapely.distance(q,g.boundary)/2.4,0,1)*shapely.contains(g,q);h=2.*h*h*(3-2*h)                       # Seitenfeld steht 2 mm vor, Kante scharf
        vk=np.interp(y,KN_[:,0],KN_[:,1],left=2.1);dv=np.interp(av,KN_[:,1],KN_[:,0],left=36,right=150)-y;t=np.clip(dv/7,0,1);fa=np.clip((av-2.15)/.9,0,1);h-=6.5*t*t*(3-2*t)*np.exp(-np.maximum(dv,0)/70)*fa*fa*(3-2*fa);return h     # Kniemulde hinter der Kante
    H.w=w;return H
FLECK={'silberblau':(4000,2000),'stroh':(4080,2000),'streifgrau':(4040,2000),'heckgrau':(3960,2000)}                                          # einfarbige Felder im Dekorbogen (Pixel), siehe moped_ninja_tex
def uv_fleck(n):return lambda V,N:np.tile(np.array(FLECK[n],float)/AT,(len(V),1))
DECK=V3([0,106,973.])
def tank():
    from shapely.geometry import box as kasten_,Polygon
    from shapely.affinity import scale
    H=_tank();p=P();ys=np.r_[np.linspace(-200,30,17),np.linspace(30,150,17)[1:],np.linspace(150,334,12)[1:]];r=np.r_[0,.45,.9,1.3,1.6,1.8,1.9,1.97,2.03,2.1,2.2,2.4,2.7,3.05,3.4,3.8,4.2,4.6,5.];vs=np.r_[-r[:0:-1],r];al=kasten_(-200,-5,334,5);al_=al;S_=[]
    for s in(1,-1):
        A,B,C,D_,E=((q if s>0 else scale(q,1,-1,origin=(0,0))).intersection(al) for q in H.feld);al_=al_.difference(E)
        for a,b,m in((A,B,1),(B,C,1),(D_,A,0),(E,D_,0)):S_.append((H.flaeche(a.difference(b),ys,vs),m))
        S_.append((H.flaeche(C,ys,vs),1))
    S_.append((H.flaeche(al_,ys,vs),0));V=np.concatenate([g.V for g,_ in S_]);N=np.zeros_like(V);o=0;T=[];L=[]
    for g,m in S_:N[np.asarray(g.T).ravel()+o]=np.asarray(g.N).reshape(-1,3);T.append(np.asarray(g.T)+o);L+=[m]*len(g.T);o+=len(g.V)
    T=np.concatenate(T);L=np.array(L);_,i,j=np.unique(np.round(V/.02).astype(np.int64),axis=0,return_index=True,return_inverse=True);j=np.asarray(j).ravel();V=V[i];N=N[i];T=j[T];k=(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,2]!=T[:,0]);T=T[k];L=L[k]
    V,N,T,L=sparen(V,N,T,L,L,.055,2.2,60.)                                                        # eben bleibt eben: nur Punkte weglassen, die man nicht sieht
    for m,q in((0,'lack2'),(1,'motor')):p.add(Geo(V,T[L==m],None,N[T[L==m]]),q)
    for y,vor in((-200,False),(334,True)):q=H.p(np.full(41,float(y)),np.linspace(-5,5,41));c=q.mean(0);T=[[i,i+1,41] for i in range(40)]+[[40,0,41]];g=Geo(np.r_[q,c[None]],T);e=g.V[g.T];g=g if (np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,1].sum()>0)==vor else g.flip();p.add(g,'plastik')
    yy=np.linspace(-200,334,24);L,R=H.p(yy,yy*0-5.),H.p(yy,yy*0+5.);m=(L+R)/2+[0,0,4];g=grid(np.stack([R,m,L],1));e=g.V[g.T];g=g if np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,2].sum()<0 else g.flip();p.add(g,'plastik')
    # Schriftzug auf dem Seitenfeld (schlichte Schrift, mattes Silberblau aus dem Dekorbogen), rechts nach vorn, links nach hinten zu lesen
    A,B=V3([126.,926.5]),V3([254.,877.]);d=(B-A)/np.linalg.norm(B-A);u=V3([-d[1],d[0]])
    for s in(1,-1):
        ps,w=text_polys('KAWASAKI',FX,20.5,1.2);k=139/w
        for o,l in ps:
            t=lambda q:np.c_[q[:,0]*k if s>0 else 139-q[:,0]*k,q[:,1]];P_=Polygon(t(o),[t(h) for h in l]);x0,y0,x1,y1=P_.bounds;g=zellen(P_,np.linspace(x0,x1,4),np.linspace(y0,y1,5));q=A+d*g.V[:,:1]+u*g.V[:,1:2];v=H.v_z(q[:,0],q[:,1],1.3);W=H.p(q[:,0],v,.3);N=H.n(q[:,0],v);p.add(Geo(W*[s,1,1],g.T if s*-1<0 else g.T[:,::-1],None,(N*[s,1,1])[g.T if s*-1<0 else g.T[:,::-1]]),'lack',dict(uv2=uv_fleck('silberblau')))
    # Deckel: eine silberne Scheibe mit breitem Rand, sechs Schrauben, nur um das Schloss dunkle Fugen
    D=P();D.add(lathe([(49,-6),(49,1.6),(47,3.6),(43.4,3.6),(42.8,2.9),(42.8,.6)],48,.7),'gefraest');D.add(lathe([(42.4,.6),(42.4,2.6),(41.6,3.3),(33,3.3),(31,4.7),(0,5.2)],48,.7),'gefraest')
    for i in range(6):w=rad(60*i+30);D+=bolt(5,6.6,1.4,typ='inbus',washer=False).re(schraube='gefraest',schwarz='plastik').xf(None,(37.6*math.cos(w),37.6*math.sin(w),3.2))
    fk=V3([(-13,-23),(13,-23),(16,-5),(10.5,20),(-10.5,20),(-16,-5)]);D.add(ext(ccw(fillet(fk*1.075,4,20,True)),4.3,5.35,.1,k=1,bot=False),'plastik');D.add(ext(ccw(fillet(fk,4,20,True)),4.5,6.6,.9,k=1,bot=False),'gefraest');D.add(ext(rrect(9,2.2,1),6.5,6.75,.05,k=1,bot=False).xf(None,(0,-12,0)),'plastik');D.add(ext(rrect(20,4.4,1.8),4,8,1.,k=1,bot=False).xf(None,(0,-20.5,0)),'gefraest');p+=D.xf(None,DECK)
    # Hinweisschilder zwischen Deckel und Polster: gemessen aus dem Video (ohne echten Text)
    def schild_(x,y,b,h,m,z=.35,o=None):
        q=ext(rrect(b,h,1.6) if o is None else o,0,z,.1,k=1,bot=False);V=q.V;yy=V[:,1]+y;v=np.interp(V[:,0]+x,np.linspace(-90,90,91),[np.interp(k,H.roh(np.full(60,float(y)),np.linspace(-2,2,60))[:,0],np.linspace(-2,2,60)) for k in np.linspace(-90,90,91)]);p.add(Geo(H.p(yy,v,V[:,2]+.02),q.T),m)
    schild_(10,51.4,78,5,'zeiger');schild_(-14,40,0,0,'dekor2',o=ccw(circle(6.4,16)*[1.25,1]));schild_(9,40.5,18,8.4,'grauguss');schild_(32,40,0,0,'grauguss',o=ccw(circle(6.2,16)*[1.3,1]));schild_(14,18,42,12.5,'dekor2')
    for x,y,b in((13,21.6,30),(15,18,34),(10,14.4,22)):schild_(x,y,b,.9,'motor',.5)
    return p
def tankpad():
    """schwarzes Polster nach dem Video: gerade Oberkante, spitz nach hinten, eine geknickte Querteilung, geschwungener Auslauf bis vor den Sitz; darauf silbergraue Umrisse und schraege Rillen"""
    from shapely.geometry import Polygon,LineString,box as kasten_
    from shapely.ops import unary_union
    H=_tank();vv=np.linspace(-3,3,121);p=P();gs=lambda g:[k for k in getattr(g,'geoms',[g]) if k.geom_type=='Polygon' and k.area>3]
    O=Polygon([(-62,-38),(66,-38),(58,-72),(30,-138),(27,-147),(11,-162),(21,-171),(8,-186),(-8,-186),(-20,-172),(-11,-162),(-25,-146),(-53,-71)]);sp=LineString([(-90,-69),(-53,-71),(-26,-75),(6,-95),(33,-82),(58,-72),(90,-60)]);HF=O.buffer(-2,quad_segs=2).buffer(2,quad_segs=2).difference(sp.buffer(1.9,cap_style='flat',join_style='mitre'))
    def lage(x,y,h):
        v=np.array([np.interp(a,H.roh(np.full(121,b),vv)[:,0],vv) for a,b in zip(x,y)]);return H.p(y,v,h)
    def auf(pg,h,m):
        x0,y0,x1,y1=pg.bounds;g=zellen(pg,np.linspace(x0,x1,max(2,int((x1-x0)/14)+1)),np.linspace(y0,y1,max(2,int((y1-y0)/11)+1)));p.add(Geo(lage(g.V[:,0],g.V[:,1],h),g.T),m)
    for q in gs(HF):                                                                                 # Polster 1,5 mm dick mit schraeger Kante
        i=q.buffer(-1.);auf(i,1.5,'gummi') if i.geom_type=='Polygon' else [auf(k,1.5,'gummi') for k in gs(i)]
        c=resample(ccw(np.asarray(q.exterior.coords)[:-1]),max(12,int(q.length/9)),True);n=np.roll(c,-1,0)-np.roll(c,1,0);n=np.stack([-n[:,1],n[:,0]],1);n/=np.linalg.norm(n,axis=1,keepdims=True);a=np.stack([lage(c[:,0],c[:,1],-.4),lage(*(c+n*1.15).T,1.5)]);g=grid(a,False,True).flip();p.add(g,'gummi')
    ob,un=sorted(gs(HF),key=lambda q:-q.centroid.y)[:2];L=[];lin=lambda q,w:LineString(q).buffer(w/2,cap_style='flat',join_style='mitre')
    for q in(ob,un):
        k=q if q is ob else q.intersection(kasten_(-90,-152,90,0));a=k.buffer(-2.);L+=[a.difference(a.buffer(-1.2)),k.buffer(-5.6).difference(k.buffer(-6.8))];kern=k.buffer(-8.6);d=V3([29.1,12.4]);d/=np.linalg.norm(d);n=V3([-d[1],d[0]])
        if q is ob:kern=kern.difference(unary_union([lin([(-24,-57),(30,-56)],7),lin([(47,-40),(42,-80)],6),lin([(-46,-42),(-34,-78)],6)]))
        L+=[lin([V3([0,-90.])+n*5.7*i-d*90,V3([0,-90.])+n*5.7*i+d*90],1.5).intersection(kern) for i in range(-16,17)]
    L+=[lin([(-24,-57),(30,-56)],2.4),lin([(48,-47),(43.5,-69)],2.2),lin([(-43,-47),(-35.5,-68)],2.2),lin([(-13.5,-141),(1.2,-150),(17,-142)],2.)]
    sch=O.buffer(-2.).intersection(kasten_(-90,-188,90,-150));L.append(sch.difference(sch.buffer(-1.6)).difference(kasten_(-90,-151.8,90,0)))
    for q in L:
        for k in gs(q.intersection(HF.buffer(-1.2))):auf(k,1.9,'zinkguss')
    return p
# ================================================================ Sitz, Hoecker, Heck
SZ_=dict(y=(-520,-478,-432,-391,-345,-300,-256,-215,-190,-170,-150),zc=(832,833,823,811,801,794.5,793.5,797,802,807,810),w=(101,108,113.5,120.5,130,134,130,124,123,122,121),zb=(801,793,781,759,743,740,733,729,729,731,734),n=(2.9,2.8,2.7,2.65,2.35,2.05,1.9,1.8,1.75,1.75,1.75))      # Hoehe Mitte, halbe Breite, Unterkante, Rundung der Schulter
@functools.lru_cache(None)
def _sitz_mass():
    """Masse laengs weich verlaufend (keine Wellen in der Spiegelung)"""
    from scipy.interpolate import PchipInterpolator as F
    from scipy.ndimage import gaussian_filter1d as G
    y=np.arange(-580,-88,2.);return y,{k:G(F(SZ_['y'],SZ_[k],extrapolate=False)(np.clip(y,-520,-150)),9.) for k in('zc','w','zb','n')}
def _sitz_schnitt(y):
    """halber Querschnitt des Polsters: gewoelbte Mitte, runde Schulter, unten eingerollte Kante; vorn rollt die Nase ueber den Seitendeckel ab"""
    from scipy.ndimage import gaussian_filter1d as G
    ym,M=_sitz_mass();zc,w,zb,n=(float(np.interp(y,ym,M[k])) for k in('zc','w','zb','n'));r=13.;q=min(max((y+190)/37.5,0),1);h=1-math.sqrt(max(1-q*q,0));w-=30*h;zb+=36*h;zc-=5*h*h;zs=zb+r;a=np.linspace(math.pi/2,0,90);x=w*np.cos(a)**(2/n);z=zs+(zc-zs)*np.sin(a)**(2/n);f=np.linspace(0,-1.9,14)[1:];x[0]=0
    q=np.r_[np.c_[x,z],np.c_[w-r+r*np.cos(f),zs+r*np.sin(f)]];q=resample(np.r_[(q*[-1,1])[:0:-1],q],99);q=np.stack([G(q[:,i],1.9,mode='nearest') for i in(0,1)],1);return q[49:]*[1,1]
def uv_wie(g,V):
    """Abwicklung des Punktgitters g auf ausgeduennte Punkte V uebertragen"""
    from scipy.spatial import cKDTree
    return np.asarray(g.UV).reshape(-1,2)[cKDTree(g.V[g.T].reshape(-1,3)).query(V)[1]]
def sitz():
    """dick gepolsterter Fahrersitz (Foto und Videos): Kante rollt rund unter, davor wulstige Nase; darunter schwarze Schuerze in der Schattenfuge"""
    ys=np.r_[np.linspace(-520,-190,34),-190+37.5*np.sin(np.linspace(0,math.pi/2,13))[1:]];S_=[_sitz_schnitt(y) for y in ys];R=np.stack([np.r_[(q*[-1,1])[:0:-1],q] for q in S_]);g=grid(np.stack([R[:,:,0],np.repeat(ys[:,None],R.shape[1],1),R[:,:,1]],2));q=g.V[g.T];N=normalen(g.V,g.T);T=g.T
    if N[:,2].sum()<0:N=-N;T=T[:,::-1]
    V_,T_,N_=duenn(g.V,T,N,.16,4.);p=P((Geo(V_,T_,uv_wie(g,V_)[T_],N_[T_]),'sitz',None))                # durchgehende Abwicklung: sonst laeuft ueber die 45-Grad-Schulter eine Punktlinie
    for i,s in((0,-1),(-1,1)):g=cap(ccw(R[i]),0.,True);g=Geo(np.c_[g.V[:,0],np.full(len(g.V),ys[i]),g.V[:,1]],g.T);e=g.V[g.T];g=g if np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,1].sum()*s>0 else g.flip();p.add(g,'plastik' if s<0 else 'sitz')
    k=np.r_[np.arange(0,34,3),np.arange(35,len(ys),3),len(ys)-1];k=np.unique(k);E=np.array([[S_[i][-1,0],ys[i],S_[i][-1,1]] for i in k]);g=grid(np.stack([E,E*[0,1,1],E*[-1,1,1]],1));e=g.V[g.T];g=g if np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,2].sum()<0 else g.flip();p.add(g,'plastik')
    I=E-[3.5,0,0];I[-1,1]-=3;I[:,2]+=1;U=I-[0,0,26.];U[:,0]-=2
    for s in(1,-1):g=grid(np.stack([I*[s,1,1],U*[s,1,1]],1));e=g.V[g.T];g=g if np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,0].sum()*s>0 else g.flip();p.add(g,'plastik')
    g=grid(np.stack([V3([I[-1],I[-1]*[-1,1,1]]),V3([U[-1],U[-1]*[-1,1,1]])]));e=g.V[g.T];g=g if np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,1].sum()>0 else g.flip();p.add(g,'plastik');return p
HU=dict(U0=(125,-354,733),V1=(126,-370,743),V2=(130,-401,767),V3=(136,-427,787),V4=(143,-443,806),V5=(145,-476,833),V6=(144,-504,857),V7=(137,-526,874),U5=(120,-553,893),U6=(90,-620,914.5),U7=(73,-673,930.5),t1=(43,-734,943),K0=(94,-672,921),K1=(135,-618,894),K2=(183,-549,864),K3=(181,-525,855),Ka=(176,-490,831),K4=(170,-471,815),Kb=(160,-446,793),Kc=(150,-431,776),K5=(140,-419,762),C1=(172,-536,827),C2=(160,-513,793),C3=(145,-492,757),C4=(117.5,-466,711.5),L2=(134,-586,866),L3=(136,-566,825),L4=(120,-536,765),L5=(103,-513,727),L6=(113,-489,705))
def heck():
    """graue Klinge vom Seitendeckel zur Hoeckerspitze (rechts): oben schmale helle Leiste (U-V innen, K aussen), Seite mit weichem Knick C (Werksbild Seite, foto_heck, v1)"""
    k=Falz(HU,r=2.4,luft=1.8,weg=(0,-600,840),weich=0).f('t1 K0 U7').f('U7 K0 K1 U6').f('U6 K1 K2 U5').f('U5 K2 V7').f('V7 K2 K4 V5').f('V5 K4 Kc V3').f('V3 Kc K5 V1').f('V1 K5 U0')
    k.f('K2 C1 K4').f('K4 C1 C2').f('K4 C2 Kc').f('Kc C2 C3').f('Kc C3 K5').f('K5 C3 C4 U0').f('K1 L2 K2').f('K2 L2 L3 C1').f('C1 L3 L4 C2').f('C2 L4 C3').f('C3 L4 L5 C4').f('C4 L5 L6')
    k.kante('K2 C1 C2 C3 C4',14).kante('C1 K4',60).kante('C2 K4',60).kante('C2 Kc',60).kante('C3 Kc',60).kante('C3 K5',60).kante('C1 L3',60).kante('C2 L4',60).kante('C3 L4',60).kante('C4 L5',40).kante('V7 K2',30).kante('V5 K4',50).kante('V3 Kc',50).kante('V1 K5',12).kante('U5 K2',20).kante('K5 U0',8).kante('L3 K2',60).kante('L2 K2',20)
    k.kante('K2 K4 Kc K5',2.2).ecke('K4 Kc',3).ecke('C1 C2 C3',60);k.spar=2.2;k.innf=4.5;return schale(k,'lack',umbug=7,t=4.)
def heckinnen():
    """schwarzes Innenblech zwischen Klinge, Hoecker und Sitz (rechts, reicht bis zur Mitte): grosse ruhige Flaeche wie auf foto_heck"""
    k=Falz(dict(a=(123,-360,730),b=(128,-399,761),d=(138,-437,794),e=(143,-475,827),g=(134,-527,869),h=(111,-553,886),h2=(98,-606,905),
        A=(107,-370,743),B=(102,-398,752),D=(95,-436,770),E=(91,-473,782),F=(88,-503,794),G=(80,-532,830),H=(66,-545,860),H2=(66,-606,892),I=(0,-524,796),J=(0,-545,832),L=(0,-556,866)),r=5,weich=0,weg=(150,-450,700))
    k.f('a b B A').f('b d D B').f('d e E D').f('e g F E').f('g G F').f('g h H G').f('h h2 H2 H').f('F G J I').f('G H L J')
    k.kante('b B',60).kante('d D',60).kante('e E',60).kante('g F',60).kante('g G',30);k.spar=3.;k.lang=70;return schale(k,'plastik',umbug=3,inn=False)
def heckfuge():
    """schwarzer Streifen hinter der Fuge zwischen Klinge und Heckunterteil, damit der gruene Rahmen dort nicht durchscheint (rechts)"""
    L=V3([(133.5,-588,869),(133.5,-586,865),(134.5,-566.5,825),(118.5,-537,765),(101.5,-512.5,728),(98,-506,716)]);A=V3([HU[q] for q in('K1','K2','K3','K4','K5','K5')]);W=V3([(85,-631,817)]*3+[(90,-560,765)]+[(100,-527,744)]*2);R=[];E=np.gradient(L,axis=0);inn=V3([85,-535,850.])
    for l,a,w,e,d in zip(L,A,W,E,(6,10,13,13,13,8)):                                  # beide Schenkel gleichlaufend 8 mm hinter ihrer Flaeche
        e=unit(e);a=unit(a-l-e*((a-l)@e));w=unit(w-l-e*((w-l)@e));na=np.cross(e,a);nw=np.cross(e,w);na=na if na@(inn-l)>0 else -na;nw=nw if nw@(inn-l)>0 else -nw
        R.append([l+a*d+na*8,l+unit(na+nw)*8/max(.5,unit(na+nw)@na),l+w*d+nw*8])
    g=grid(np.array(R));N=normalen(g.V,g.T)*.08;return P((Geo(g.V+N,g.T),'plastik',None),(Geo(g.V-N,g.T[:,::-1]),'plastik',None))
def heckunten():
    k=Falz(dict(r1=(60,-767,946),r2=(54,-750,905),u1=(53,-745,886),r3=(0,-748,880),w1=(70,-695,868),w2=(85,-631,817),w3=(100,-527,744),L5=(100,-512,729),L0=(93,-673,919),K1=(132,-618,892),L2=(131,-586,864),L3=(133,-567,825),L4=(117,-538,765),t1=(43,-735,942),c1=(0,-692,848),c2=(0,-605,792),c3=(0,-522,738)),r=3.6,luft=1.,sym=True,weg=(0,-600,870),weich=.15,breit=24)
    k_=Falz(dict(a=(0,-805,966.3),b=(58.5,-763,950.3),t=(44,-731,945),o=(0,-800,969.7)),r=2.,luft=.2,sym=True,weg=(0,-700,900)).f('b t o a');k_.matt=1;k_.innf=4.5      # Blende zwischen Leuchte und Hoecker
    k.f('r1 r2 u1 w1').f('r1 w1 L0').f('t1 r1 L0').f('L0 w1 w2 K1').f('K1 w2 L2').f('L2 w2 L3').f('L3 w2 w3 L4').f('L4 w3 L5').f('u1 r3 c1 w1').f('w1 c1 c2 w2').f('w2 c2 c3 w3');k.matt=1;k.spar=3.8;k.lang=70;return schale(k,'lack',t=4.,uv2=uv_fleck('heckgrau'),umbug=6)+schale(k_,'plastik',t=1.6,umbug=3)
def ruecklicht():
    r=dict(a=(0,-809,962),b=(59,-768,946),c=(53,-749,907),d=(0,-748,883),m=(0,-797,925),n=(57,-763,926));k=Falz(r,r=2.2,luft=1.2,sym=True,weg=(0,-700,920),weich=.2).f('a b n m').f('m n c d');p=schale(k,'licht_hinten','licht_hinten',umbug=9,rmat='licht_hinten')
    o=V3([(0,957),(50,942),(46,908),(0,890)]);o=ccw(np.r_[o,(o*[-1,1])[1:-1][::-1]]);n=V3([0,-.93,-.36]);M=np.stack([V3([1.,0,0]),V3([0,.36,-.93])*-1,V3([0,-.93,-.36])*-1],1)
    p.add(ext(ccw(V3([(-52,-34),(52,-34),(56,26),(0,36),(-56,26)])),-3,1.,.8,k=1).xf(aim((0,-1,-.1),(0,0,1)),(0,-744,918)),'kasten')
    for x in(-24,0,24):p.add(lathe([(10,0),(8.4,8),(5,12),(0,12.5)],20,.5).xf(aim((0,-1,0)),(x,-745,920)),'chrom')
    return p
HC=dict(o=(0,-809,971),n=(0,-793,983),e2=(35,-742,962),t1=(41,-735,947),h1=(77,-673,934),h2=(94,-620,918.5),h3=(106,-552,898),E=(55,-645,952),T=(71,-546,928),F=(55,-554,926),Q=(39,-629,943),M=(0,-640,951),g2=(66,-519,861),P3=(28,-509,840))
def hoecker():
    """Abdeckung statt Soziussitz: graue Haube, hinten Kerbe, vorn aufgesetztes schwarzes Polster (Punkte aus drei seiner Bilder)"""
    k=Falz(HC,r=3.2,luft=1.2,sym=True,weg=(0,-650,850),weich=.2,breit=24).f('o t1 e2 n').f('t1 h1 E e2').f('h1 h2 E').f('h2 h3 T E').f('e2 E F').f('E T F').f('e2 F Q n').f('n Q M').f('T h3 g2').f('F T g2 P3');k.innf=5.;k.spar=2.6;p=schale(k,'lack',umbug=7,t=4.)
    q=Falz(dict(q=(40,-630,946.5),f=(55.5,-555,930),m=(0,-641,954.5),c=(0,-558,935),p=(29,-505,839),b=(0,-489,828)),r=4,luft=.4,sym=True,weg=(0,-600,850),weich=.35,breit=24).f('m q f c','sitz').f('c f p b','sitz');return p+schale(q,'sitz',umbug=9)

def soziussitz():
    """Serie: schmales Polster fuer den Beifahrer an Stelle des Hoeckers"""
    k=Falz(dict(o=(0,-806,972),s=(0,-786,980),t1=(39,-737,948),h1=(78,-673,935),h2=(96,-620,919),h3=(110,-556,898),q1=(44,-657,954),q2=(56,-538,936),q3=(92,-545,908),b0=(0,-488,836),b1=(58,-492,837),b2=(94,-480,866),m1=(0,-657,959),m2=(0,-532,939)),r=11,luft=1.2,sym=True,weg=(0,-640,850),weich=.35,breit=30)
    k.f('o t1 s').f('s t1 q1 m1').f('t1 h1 q1').f('q1 h1 h2 q3').f('q1 q3 q2').f('m1 q1 q2 m2').f('h2 h3 q3').f('h3 b2 q3').f('q3 b2 b1 q2').f('q2 b1 b0 m2');return schale(k,'sitz',umbug=9)
# ================================================================ Kotfluegel vorn (Welle AF, Winkel von vorn ueber oben nach hinten)
def kotfluegel():
    """Kuppel ueber dem Reifen, vorn flach in eine Spitze auslaufend (die Schuerze verschwindet dort), seitlich Fluegel mit senkrechter Falte und zwei Schrauben an die Gabel; Winkel um die Welle AF von vorn nach hinten (Werksbilder seitlich und von vorn)"""
    from moped_ninja_rad import AF as A
    from scipy.interpolate import PchipInterpolator as F
    tw=np.r_[np.linspace(61.4,100,30),np.linspace(100,159,30)[1:]];t_=np.r_[np.linspace(0,1,15)];q_=np.linspace(0,1,5)[1:];rc=F([61.4,66,72,82,90,97,160],[314.4,312.2,311.5,313.5,317,318,318]);rf=F([61.4,65.3,76,88,97,106,160],[309.5,301.8,291.5,290,289,288,288]);rl=F([61.4,65.3,72,78,84,88,92,97,104,160],[309.,300.5,285,277,269,263,258,264,277,277]);dr=F([0,.3,.5,.683,.833,.933,1],[0,.047,.133,.3,.5,.733,1]);P_=[]
    for w in tw:
        h=np.clip((159-w)/14,0,1);k=1-.10*(1-h)**2;v=lambda x:w+3.4*(np.abs(x)/62)**1.5*max(0,(82-w)/20.6);c_,f_,l_=float(rc(w)),float(rf(w)),float(rl(w));x=np.r_[t_*61.5,61.5+1.5*q_];r=np.r_[c_-(c_-f_)*dr(t_),f_+(l_-f_)*q_];x=np.r_[-x[:0:-1],x]*k;r=np.r_[r[:0:-1],r]
        R_=np.interp(np.abs(x),[0,10,20,30,40,50,60],[285.5,284.3,282,277.5,269.8,257.1,240])+8;r=R_+np.logaddexp(0,(r-R_)/2.)*2.;a=np.radians(v(x));P_.append(np.stack([x,A[1]+r*np.cos(a),A[2]+r*np.sin(a)],1))
    g=grid(np.stack(P_));V=g.V;Q=V[g.T];f=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);m=Q.mean(1)-A;T=g.T if np.sum(f[:,1:]*m[:,1:])>0 else g.T[:,::-1];V,T,N=duenn(V,T,None,.22,5.);t=2.4;p=P((Geo(V,T,None,N[T]),'lack2',None),(lambda a,b,c:(Geo(a,b[:,::-1],None,-c[b[:,::-1]]),'plastik',None))(*duenn(V-N*t,T,N,.8,24.)))
    for l in schleifen(_rand(T)):l=np.array(l);p.add(streif([V[l]-N[l]*t,V[l]]),'lack2')
    k=Falz(dict(a=(98,583,553),b=(100,601,558.5),c=(100,655,519),d=(99.5,667,497),f=(91,694,409),g=(103,628,449),h=(103,613,499),i=(100,583,543),u=(61.5,622,571),c1=(62.5,655,540),d1=(73,673,468),f1=(73,697,406)),r=2.4,weg=(0,600,470),weich=0)
    k.f('g h i').f('g i a').f('g a b').f('g b c').f('g c d').f('g d f').f('b u c1 c').f('c c1 d1 d').f('d d1 f1 f');k.kante('g i',40).kante('g a',40).kante('g b',40).kante('g c',40).kante('g d',40).kante('c d f',2.).kante('b c',2.).kante('c c1',14).kante('d d1',20);k.spar=3.3;k.innf=7.
    q=schale(k,'lack2',umbug=6,t=3.4)
    for y,z,x in((600,538,101.6),(639,464,101.4)):q+=schr(6,(x,y,z),(1,.03,.02),13,k=3.2,m='stahl')
    q.add(ext(rrect(20,34,4),-14,0,1.4,k=1).xf(aim((1,0,0),(0,.4,.9)),(96,600,535)),'plastik');return p+q.both()
# ================================================================ Gabelbruecke oben, Stummel, Griffe, Hebel, Schalter
GI=V3([195,323,901.]);GE=V3([317,254,855.]);GR=unit(GE-GI);GU=unit(V3([0,0,1.])-GR*GR[2]);GF_=np.cross(GU,GR);MR=np.stack([GF_,GU,GR],1)                      # Griffsystem rechts: x vor, y oben, z nach aussen
lok=lambda q:(V3(q)-GI)@MR
HAND=GI+GR*56
def bruecke():
    """obere Gabelbruecke silbergrau (Video von oben): zwei Aermchen je Seite um ein dreieckiges Fenster, geschlitzte Klemmaugen, dunkle Verschluesse auf den Rohren, blanke Lenkkopfmutter, Zuendschloss"""
    from shapely.geometry import Point,Polygon,LineString
    from shapely.ops import unary_union
    A=lambda x,y,r:Point(x,y).buffer(r,12);T=[A(0,0,27.5),A(0,44,24.5)]
    for s in(1,-1):
        T+=[LineString([(s*4,-7),(s*52,3),(s*89,20)]).buffer(11.5,8),LineString([(s*6,45),(s*52,51),(s*89,44)]).buffer(10.5,8),A(s*89,33.4,28.5),Polygon([(s*72,14),(s*76,-6),(s*104,-6),(s*106,14)])]
    o=unary_union(T).buffer(-5).buffer(10,quad_segs=4).buffer(-5);fe=[Polygon([(s*23,29),(s*56,43),(s*64,38),(s*61,20),(s*31,9)]).buffer(-3).buffer(3,quad_segs=3) for s in(1,-1)]
    for s in(1,-1):o=o.difference(Polygon([(s*83,-9),(s*85.4,-9),(s*85.4,4),(s*89.2,4),(s*89.2,10),(s*86.8,10),(s*86.8,6.4),(s*83,6.4)]))                       # Klemmschlitz mit Versatz
    ko=lambda g:np.asarray(g.simplify(.25).exterior.coords)[:-1];p=P();p.add(ext(ccw(ko(o)),-23,-2.4,1.5,[ccw(ko(q)) for q in fe]+[circle(17.6,20,(0,44))],k=1),'gabelalu')
    for s in(1,-1):
        p.add(lathe([(28.2,-3.4),(28.2,.3),(27.2,1.3),(22.6,1.3),(22.2,.4)],36,.6).xf(None,(s*89,33.4,0)),'gabelalu');p.add(lathe([(22,-1),(22,2.2),(20.6,3.7),(13.4,3.7),(12.8,2.9),(0,2.9)],36,.5).xf(None,(s*89,33.4,0)),'kette')
        p+=bolt(8,13,6,typ='inbus',washer=False).re(schraube='bruenier',schwarz='plastik').xf(aim((s,0,0),(0,0,1)),(s*105.4,3,-12.5))
    p.add(lathe([(16.8,-3),(16.8,-.9),(0,-.9)],30,.5),'stahl');p.add(hexa_(27,-1.2,8.4),'chrom');p.add(lathe([(8.6,8.2),(8.6,10.6),(7,11.6),(0,11.6)],22,.5),'chrom')
    p.add(lathe([(17.3,-30),(17.3,3),(16,5),(11,5),(10.6,4),(0,4)],32,.8).xf(None,(0,44,0)),'bruenier');p.add(ext(rrect(3,9,.6),3.4,4.7,.3,k=1,bot=False).xf(None,(0,44,0)),'plastik')
    p.add(ext(rrect(2.2,9,.5),4,18,.4,k=1).xf(None,(0,44,0)),'stahl');p.add(ext(rrect(5.6,20,2.4),16,38,1.4,k=1).xf(None,(0,44,0)),'plastik');return p.xf(FR,ST)
def hexa_(sw,z0,z1):r=sw/math.sqrt(3);return ext(circle(r,6),z0,z1,1.,k=1)
def stummel():
    """Klemme auf dem Standrohr, Steg nach oben, Lenkerrohr mit Schelle (rechts)"""
    F0=ST+FF*33.4+V3([89,0,0]);b0,b1=GI-GR*140,GI-GR*103;mi=GI-GR*121.5
    def fn(x,y,z):
        d=s_cyl(x,y,z,F0+FU*5.5,F0+FU*23,25.5,3);d=smax(d,-s_cyl(x,y,z,F0+FU*18,F0+FU*30,17,1),1.);d=smin(d,s_cap(x,y,z,F0+FU*20+V3([0,14,0]),mi+V3([0,2,-6]),13,12),9);d=smin(d,s_cyl(x,y,z,b0,b1,17.5,2.4),6);u=s_box(x,y,z,mi+V3([0,21,2]),(15,9,12),3);d=smin(d,u,4);return smax(d,-s_box(x,y,z,mi+V3([0,26,2]),(30,10,1.1),.2),.6)
    p=P((sdf_geo(fn,(55,350,860),(135,450,968),2.2,tris=1200),'motor',None));p.add(tube([GI-GR*143,GI-GR*20,GI+GR*98],11,18),'motor')
    for x in(-7.5,7.5):p+=schr(6,mi+V3([x,21,14.2]),(0,0,1),10,k=5,washer=False)
    return p
def griff():
    """Gummigriff mit Querringen und schraegen Rillen, aussen schweres Endgewicht (Griffsystem rechts, z = 0 innen)"""
    n=18;a=np.arange(n)*2*math.pi/n;zs=[0,1.2,3.4,5,6.4];rs=[16,20.5,20.5,18.6,17.];R=[np.full(n,r) for r in rs]
    for z in np.linspace(9,99,31):
        q=abs((z-9)/18.%1-.5)<.06;ph=(np.degrees(a)+z*3.2)%90;r=np.full(n,17.);r=np.where((ph<16)&(((z-9)%18)>3)&(((z-9)%18)<15),16.1,r);r=np.where(((z-9)%18)<1.6,15.9,r);zs.append(z);R.append(r)
    zs+=[100.4,101.6,101.8];R+=[np.full(n,17.),np.full(n,16.4),np.full(n,11.)];Q=np.stack([np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1) for z,r in zip(zs,R)]);g=grid(Q,False,True);e=g.V[g.T];g=g if np.sum(np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0])[:,:2]*e.mean(1)[:,:2])>0 else g.flip();p=P((g,'gummi',None))
    p.add(lathe([(11,102.4),(15.4,102.4),(16.,103.6),(16.6,139),(15.4,142.6),(9,144),(8,143),(7.4,132),(0,132)],32,1.),'bruenier');return p
def hebel():
    """Hebel mit Kugelende (rechts), Drehpunkt mit Bolzen"""
    c=spline(V3([(163,424,926),(178,425,925),(194,417.5,916),(211,409,906.5),(238,401.5,893),(270,395,878.5),(300,391,865.5),(319,389.3,857)]),24);t=np.linspace(0,1,24);b=np.interp(t,[0,.12,.3,.6,1],[11,11.5,9.5,8.2,6.4]);h=np.interp(t,[0,.12,.3,.6,1],[10,11,13.5,12.5,9.5]);p=P((sweep(c,superell(.5,.5,2.8,14),up=(0,0,1),scale=np.stack([b,h],1)),'motor',None))
    p.add(rev([(9.4*math.cos(x),9.4*math.sin(x)) for x in np.linspace(-math.pi/2,math.pi/2,11)],20).xf(aim((1,0,0)),(324.3,389,854.7)),'motor')
    d=unit(V3([.1,-.12,1.]));M=aim(d);o=V3([165,423,925.6]);p.add(lathe([(11,-6),(11,6)],26,1.2).xf(M,o),'motor');p.add(cap(circle(9.9,22),6.01).xf(M,o),'motor');p.add(cap(circle(9.9,22),-6.01,False).xf(M,o),'motor');p+=bolt(6,11,4,typ='inbus',washer=False).re(schraube='bruenier',schwarz='plastik').xf(M,o+d*8.6);return p
def bock(brems):
    """Schelle am Lenkerrohr mit Lagergabel; rechts dazu Hauptzylinder"""
    o=lok((165,423,925.6));q=lok((154,453,931))
    def fn(x,y,z):
        d=s_cyl(x,y,z,(0,0,-74),(0,0,-55),17.5,2.4);d=smin(d,s_box(x,y,z,(3,0,-64.5),(24,7,8.6),2.5),4);d=smin(d,s_cap(x,y,z,(15,1,-64.5),(o[0]-13,o[1]-1,o[2]-1),10,8),6)
        for k in(-1,1):d=smin(d,s_cyl(x,y,z,o+V3([0,k*8.2-1.6,0]),o+V3([0,k*8.2+1.6,0]),11.6,1.),3)
        if brems:d=smin(d,s_cap(x,y,z,(18,8,-66),q-V3([6,0,0]),11.5,10.),5)
        return smax(d,-s_cyl(x,y,z,(0,0,-90),(0,0,-40),11.2,.4),.5)
    lo,hi=(-30,-24,-140),(150,34,-40);p=P((sdf_geo(fn,lo,hi,2.2,tris=1300 if brems else 950),'motor',None))
    for k in(-1,1):p+=schr(5,(-19+0*k,0,-64.5+k*0),(-1,0,0),9,k=4,washer=False) if k>0 else P()
    p=p.xf(MR,GI)
    if brems:
        d=unit(V3([-.55,.83,.05]));c=V3([152,456,931]);p.add(lathe([(0,-14),(9.5,-14),(9.5,-5),(12,-4),(12,1.),(10.4,2.),(10.4,4),(12,5),(12,7.5),(10,9),(0,9)],26,.7).xf(aim(d),c),'bruenier');p.add(hexa_(14,8.8,13).xf(aim(d),c),'bruenier')
        a1=unit(V3([.87,-.49,0]));a2=unit(V3([.49,.87,.12]));M=np.stack([a1,a2,np.cross(a1,a2)],1);b=V3([160,412,938.])                                                    # eckiger Behaelter
        p.add(ext(rrect(52,31,4.2),0,30.4,1.6,k=1).xf(M,b),'plastik');p.add(ext(rrect(55.5,34.5,5),30.8,37.6,1.5,k=1).xf(M,b),'plastik')
        for x in(-20,20):p+=bolt(4.4,8.6,1.4,typ='slot',washer=False).re(schraube='bruenier').xf(M,b+M@V3([x,0,37.4]))
        p.add(lathe([(10.8,-.6),(10.8,1.6),(9.6,2.6),(8.4,2.6),(8,1.2)],28,.4).xf(aim(-a2),b-a2*15.5+M@V3([-9,0,15.6])),'bruenier');p.add(cap(circle(8.2,24),1.1).xf(aim(-a2),b-a2*15.5+M@V3([-9,0,15.6])),'messing');p.add(ext(rrect(20,18,3),-10,2,1,k=1).xf(M,b),'plastik')
    return p
def _gehaeuse(o,z0,z1):return P((ext(ccw(fillet(o,7.5,22,True)),z0,z1,2.6,k=1),'motor',None))
def schalter_r():
    """Gasgehaeuse mit rotem Not-Aus oben hinten und Anlasserknopf unten"""
    p=_gehaeuse([(-23,18),(-9,29),(14,29),(28,17),(30,-10),(31,-30),(8,-41),(-20,-37),(-26,-16)],-45,-2.5);p.add(lathe([(17.4,-3),(23,-3),(23,.4),(21.6,1.4),(17.4,1.4)],36,.6),'motor')
    p.add(P((ext(ccw(fillet([(-23,18),(-9,29),(14,29),(28,17),(30,-10),(31,-30),(8,-41),(-20,-37),(-26,-16)],8,18,True))*1.004,-24.6,-23.8,.1,k=1),'plastik',None)).it[0][0],'plastik')
    n=unit(V3([-.70,.72,0]));M=aim(n,(0,0,1));c=V3([-16.6,24,-26]);p.add(ext(rrect(17,22,2.6),-3,2.4,1.2,k=1).xf(M,c),'plastik');r=ext(rrect(12.5,17,2),1.5,8.5,1.6,k=2,bot=False);V=r.V.copy();V[:,2]-=np.where(V[:,2]>4,(V[:,1]+8.5)*.22,0);p.add(Geo(V,r.T).xf(M,c),'rot')
    n=V3([-1.,.1,0]);M=aim(n,(0,1,0));c=V3([-24.6,-24,-24]);p.add(ext(rrect(24,15,3),-4,3,1.4,k=1).xf(M,c),'plastik');p.add(ext(rrect(17,10.5,2.6),2,5.6,1.4,k=1,bot=False).xf(M,c),'gabelalu');t=rev([(3.1,5.62),(2.5,5.8),(2.4,5.62)],18);p.add(t.xf(M,c),'plastik')
    p+=bolt(5,8.6,2.6,typ='slot',washer=False).re(schraube='bruenier').xf(aim((.72,.7,0)),(21.5,23.3,-14));p.add(tube([(18,-36,-30),(26,-48,-46),(20,-52,-66)],5.4,10,14),'gummi');return p.xf(MR,GI)
def schalter_l():
    """links (wird rechts gebaut und gespiegelt): Fernlicht, Blinkerschieber, Hupe, vorn Lichthupe"""
    o=[(-24,17),(-9,28),(14,28),(27,16),(29,-12),(27,-32),(6,-40),(-20,-37),(-27,-14)];p=_gehaeuse(o,-47,-3);p.add(lathe([(17.4,-3.4),(21.6,-3.4),(21.6,0),(17.4,0)],36,.6),'motor')
    n=unit(V3([-.72,.70,0]));M=aim(n,(0,0,1));c=V3([-17.5,22.5,-26]);p.add(ext(rrect(18,30,3),-3,1.6,1,k=1).xf(M,c),'plastik')
    r=ext(rrect(12.6,11,2),1,6.4,1.4,k=1,bot=False);p.add(r.xf(M,c+M@V3([0,7.6,0])),'gummi')
    n=V3([-1.,.05,0]);M=aim(n,(0,1,0));c=V3([-25.4,-7,-25]);p.add(ext(rrect(30,14,3),-3,1.4,1,k=1).xf(M,c),'plastik');p.add(ext(rrect(11,8.4,2.4),1,8.5,1.8,k=2,bot=False).xf(M,c),'gummi')
    for s in(-1,1):p.add(ext(ccw(V3([(s*8.6,2),(s*8.6,-2),(s*12.2,0)])),1.3,1.55,.05,k=1,bot=False).xf(M,c),'dekorw')
    c=V3([-24.,-26,-25]);p.add(ext(rrect(27,14,3),-3,1.6,1,k=1).xf(M,c),'plastik');p.add(ext(rrect(15,10,3),1.2,5.4,1.6,k=1,bot=False).xf(M,c),'gummi');p.add(rev([(2.4,5.42),(1.8,5.6),(1.7,5.42)],14).xf(M,c),'dekorw')
    p.add(ext(rrect(20,13,3),0,7,1.6,k=1).xf(aim((1,.1,0),(0,1,0)),(26,4,-26)),'gummi');p.add(tube([(18,-36,-30),(24,-48,-46),(18,-52,-66)],5.2,10,14),'gummi');return p.xf(MR,GI)
def kupplungsteil():
    """Kupplungszug am linken Bock (rechts gebaut): Einsteller mit Raendelmutter und Gummitulle"""
    d=unit(V3([-.62,.78,.03]));c=V3([157,441,928]);p=P();p.add(lathe([(0,-22),(7,-22),(7,-8),(5,-7),(5,2),(8.4,2.6),(8.4,7),(5,7.6),(4.4,14),(0,14)],22,.6).xf(aim(d),c),'bruenier');p.add(rev([(6,10),(6.6,13),(5,29),(3.6,34),(0,34)],14).xf(aim(d),c),'gummi');return p
def lenker():return stummel().both()+hebel().both()+bock(True)+bock(False).mir()+schalter_r()+schalter_l().mir()+kupplungsteil().mir()
# ================================================================ Tacho: Gehaeuse nach Werksbild, Glas lebt im Spiel (Material ANZEIGE, UV = ganzes Glas)
ANZEIGE='tacho'                                                                       # so heissen die Live-Anzeigen von E Ride und Beta im Spiel ('display' gibt es dort nur bei den Zubehoer-Tachos)
TO=V3([0,528,952.]);TN=unit(V3([0,-math.sin(rad(40)),math.cos(rad(40))]));TU=unit(V3([0,math.cos(rad(40)),math.sin(rad(40))]));TM=np.stack([V3([1.,0,0]),TU,TN],1);TW,TH=100.,46.;TS=.86                       # TS: Tacho im Ganzen auf sein Bild gemessen (Glas 86 x 40)
GLAS=V3([(-50,-3),(-40,-21.5),(40,-21.5),(50,-3),(46,17.5),(24,22.5),(-24,22.5),(-46,17.5)])
sym_=lambda q:ccw(V3(list(q)+[(-x,y) for x,y in q[::-1] if abs(x)>1e-6]))
def _stern(o,w):
    """Kontur vom Mittelpunkt aus auf feste Winkel w (rad) abtasten"""
    o=np.asarray(o,float);b=np.roll(o,-1,0);R=[]
    for a in w:
        d=V3([math.cos(a),math.sin(a)]);e=b-o;k=d[0]*e[:,1]-d[1]*e[:,0];k=np.where(np.abs(k)<1e-9,1e-9,k);t=(o[:,0]*e[:,1]-o[:,1]*e[:,0])/k;s=(o[:,0]*d[1]-o[:,1]*d[0])/k;m=(t>0)&(s>=-1e-6)&(s<=1+1e-6);R.append(d*(t[m].max() if m.any() else 1.))
    return V3(R)
def tacho():
    p=P();ho=lambda g:g.xf(TM,TO,TS);k=.95;rah=sym_([(0,42),(30,39.5),(60,24.5),(73.5,-11),(52,-44.5),(36,-31),(0,-31.5)])*k;w=np.unique(np.round(np.r_[np.linspace(0,2*math.pi,72,endpoint=False),*[np.arctan2(o[:,1],o[:,0])%(2*math.pi) for o in(rah,GLAS)]],5));A=_stern(rah,w);G=_stern(GLAS,w)
    z=lambda q,h:np.c_[q,np.full(len(q),h)];r=[z(A*.80,-36),z(A*.97,-14),z(A,2),z(A*.985,6),z(A+(G-A)*.16,13.4),z(A+(G-A)*.24,13.9),z(G*1.025,2.4),z(G*1.005,.3)];g=grid(np.stack(r),False,True);q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);o=q.mean(1)[:,2]<4;s=np.sum(n[o][:,:2]*q.mean(1)[o][:,:2]);g=g if s>0 else g.flip();p.add(ho(g),'kasten');p.add(ho(cap(A*.80,-36,False)),'kasten')
    g=cap(ccw(GLAS*1.01),.5);g.UV=g.V[g.T][:,:,:2]/[TW,-TH]+.5;p.add(ho(g),ANZEIGE)
    for s in(1,-1):                                                                                                               # zwei dreieckige Tasten
        t=ccw(V3([(s*66,-15.5),(s*37,-22.),(s*50,-36.)])*[k,k]);t=ccw(fillet(t,2.2,20,True));m=t.mean(0);tz=lambda q:np.interp(np.abs(q[:,0])*.35-q[:,1],[30,58],[10.5,5.]);R=[np.c_[t*1.0+0,tz(t)+1.2],np.c_[m+(t-m)*.9,tz(t)+.2],np.c_[m+(t-m)*.84,tz(t)+3.2],np.c_[m+(t-m)*.1,tz(t)*0+tz(m[None])[0]+7]]
        g=grid(np.stack(R),False,True);q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if n[:,2].sum()>0 else g.flip();p.add(ho(g),'gummi');p.add(ho(cap(R[-1][:,:2],R[-1][0,2],True)),'gummi')
    # Leuchtfelder links und rechts
    for s in(1,-1):
        o=ccw(V3([(s*62,20),(s*84,12),(s*96,2),(s*101,-19),(s*68,-62),(s*50,-52),(s*79,-19)])*k);p.add(ho(ext(o,-15,-1.6,1.6,[],k=1)),'kasten');i=ccw(inset(o,3.4));p.add(ho(ext(i,-2,-.8,.4,k=1,bot=False)),'motor')
        felder=[((s*88.5,-3),'plastik',12),((s*89,-19),'plastik',12),((s*78,-34),'plastik',-40),((s*65,-49),'plastik',-46)];
        zei=[[(-2.2,-1.6),(2.2,-1.6),(0,2.1)],[(-2.6,-.9),(1.2,-.9),(2.6,0),(1.2,.9),(-2.6,.9)],[(-2.5,-1.3),(2.5,-1.3),(2.5,1.),(-2.5,1.)],circle(1.7,10)]
        for i,(c,_,a) in enumerate(felder):
            R=rotm((0,0,1),-a*s if a<0 else 0)[:2,:2].T;p.add(ho(cap(ccw(rrect(14.6,12.6,1.2)@R+V3(c)*k),-.72)),'kasten')
            if s<0 and i==0:
                for q in([(-2.6,-3.2),(-1.3,-3.2),(-1.3,3.2),(-2.6,3.2)],[(1.3,-3.2),(2.6,-3.2),(2.6,3.2),(1.3,3.2)],[(-1.3,3.2),(-1.3,.9),(1.3,-3.2),(1.3,-.9)]):p.add(ho(cap(ccw(V3(q)*1.12+V3(c)*k),-.62)),'schwarz')
            else:p.add(ho(cap(ccw(V3(zei[i])@R+V3(c)*k),-.62)),'zinkguss')
    # Haube dahinter mit Schirm
    H=[(-107,6),(-104,14),(-80,32),(-42,56),(-16,58),(16,58),(42,56),(80,32),(104,14),(107,6)];I=[(-98,1),(-94,8),(-73,24),(-37,45),(-14,47),(14,47),(37,45),(73,24),(94,8),(98,1)];H,I=(resample(V3(q)*k,40) for q in(H,I));rows=[np.c_[H*[1.,1.],np.full(40,-34)],np.c_[H,np.full(40,-2.)],np.c_[H*.985,np.full(40,2.)],np.c_[I*1.01,np.full(40,3.)],np.c_[I,np.full(40,0.)],np.c_[I,np.full(40,-34)]]
    g=grid(np.stack(rows),True);q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);m=np.abs(q.mean(1)[:,2]-2.5)<.6;g=g if n[m][:,2].sum()>0 else g.flip();p.add(ho(g),'kasten')
    for e in(0,-1):R=np.stack([r_[e] for r_ in rows]);g=Geo(np.r_[R,R.mean(0)[None]],[[i,i+1,6] for i in range(5)]+[[5,0,6]]);q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0);g=g if n[0]*R[0,0]>0 else g.flip();p.add(ho(g),'kasten')
    p.add(ho(ext(rrect(120,40,8),-54,-34,3,k=1)),'plastik');p.add(ho(ext(rrect(30,18,3),-66,-52,2,k=1).xf(None,(0,-6,0))),'plastik');return p
def tachohalter():
    """Boden zwischen Tacho und Nase, damit man von oben nicht in die Lampe schaut"""
    k=Falz(dict(a=(0,592,942),b=(70,556,950),c=(112,540,962),d=(150,528,905),e=(96,560,882),f=(0,600,880)),r=8,sym=True,weg=(0,600,700),weich=.3).f('a f e b').f('b e d c');return schale(k,'plastik',umbug=4)
# ================================================================ Spiegel
def spiegel_klinge():
    """flache Fluegelspiegel (links gebaut wird gespiegelt): Blatt 146 x 44, Glas zum Fahrer, Arm mit Gelenk und Fuss auf der Kanzel (rechte Seite)"""
    a0,a1=V3([160,649,938.]),V3([275,586,993.]);a=unit(a1-a0);n=V3([-.30,-.90,.32]);n=unit(n-a*(n@a));M=np.stack([a,np.cross(n,a),n],1);p=P();o=ccw(fillet([(-6,-20),(124,-17),(142,9),(137,15),(2,22),(-6,14)],[5,9,4,5,5,4],20,True))
    p.add(ext(o,-3.4,3.2,1.5,[],k=1).xf(M,a0),'bruenier');p.add(ext(ccw(fillet([(21,-16.5),(121,-13.5),(136.5,9),(134,11.5),(17,17.5)],[4,7,2,3,4],20,True)),3.,3.5,.3,k=1,bot=False).xf(M,a0),'spiegel')
    c=a0+M@V3([9,-3,-7]);p.add(ext(ccw(fillet([(-9,-20),(20,-21),(24,16),(-6,16)],4,24,True)),-10,-2,1.6,k=1).xf(M,a0),'bruenier');p.add(tube([SH+SN*4,SH+(c-SH)*.30+SN*7,SH+(c-SH)*.68+SN*6,c],[8.6,7.4,6.8,7.6],12,12),'bruenier')      # Gelenkblock am Blatt, kurzer Arm
    return p+fuss_()
SH=V3([98.2,618.9,929.2]);SN=unit(V3([.47,.62,.63]))                                    # Spiegelgelenk aus zwei seiner Videos geschnitten, Flaechennormale der Kanzel dort
def fuss_():
    """schwarzer Keil auf der Kanzelflanke, laeuft neben der Scheibe spitz nach vorn aus; Gelenkzapfen fuer den Spiegelarm (rechts)"""
    st=[((109.8,589.9,932.7),(115.7,590.9,925.9),(121.2,591.4,918.6),4.),((101.5,598.9,930.8),(109.7,600.6,922.2),(117.4,601.7,913.),7.),((89.2,616.5,922.7),(97.9,618.9,914.7),(106.7,621.3,906.9),8.5),((77.3,635.2,910.8),(83.9,637.1,904.9),(90.2,638.6,898.7),6.5),((66.2,650.3,898.2),(70.1,651.2,894.4),(73.8,652.,890.4),4.2),((56.9,662.1,887.3),(58.6,662.4,885.4),(60.2,662.7,883.5),2.)]
    R=[]
    for a,c,b,h in st:
        a,c,b=V3(a),V3(c),V3(b);R.append([a-SN*3,a+SN*h*.55,a*.72+c*.28+SN*h,b*.72+c*.28+SN*h,b+SN*h*.55,b-SN*3])
    R=np.array(R);p=P();q=[]
    def fl(v):                                                                       # ebene Facette, von aussen gegen den Uhrzeigersinn
        v=np.array(v);m=R.mean((0,1))-SN*2;n=np.cross(v[1]-v[0],v[2]-v[0]);q.append(Geo(v if n@(v.mean(0)-m)>0 else v[::-1],[[0,1,2],[0,2,3]] if len(v)==4 else [[0,i,i+1] for i in range(1,len(v)-1)]))
    for s in range(len(R)-1):
        for t in range(5):fl([R[s,t],R[s+1,t],R[s+1,t+1],R[s,t+1]])
    fl(R[0]);fl(R[-1]);p.add(join(q),'bruenier')
    p.add(lathe([(11.5,-8),(11.5,9),(10.4,10.4),(0,10.4)],24,1.).xf(aim(SN),SH),'bruenier');p+=schr(6,SH+SN*10.2,SN,10,k=3.4,washer=False);return p
def spiegel_serie():
    """kantiger schwarzer Serienspiegel auf Stiel, Glas nach hinten (rechts)"""
    c=V3([327,652,1016.]);n=unit(V3([-.10,-.99,.08]));M=aim(n,(0,0,1));p=P();o=ccw(fillet(V3([(-52,-8),(-30,-30),(24,-34),(48,-14),(46,18),(8,33),(-40,24)])*[-1,1],[8]*7,24,True));R=[np.c_[o,np.zeros(len(o))],np.c_[inset(o,-2.6),np.full(len(o),-6.)],np.c_[o*.93,np.full(len(o),-20.)],np.c_[o*.62+[4,2],np.full(len(o),-34.)],np.c_[o*.2+[6,2],np.full(len(o),-40.)]]
    g=grid(np.stack(R[::-1]),False,True);q=g.V[g.T];e=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if np.sum(e*q.mean(1)*[1,1,.2])>0 else g.flip();p.add(g.xf(M,c),'plastik');p.add(cap(R[-1][:,:2],-40,False).xf(M,c),'plastik');p.add(cap(inset(o,2.4),-1.2).xf(M,c),'spiegel');i=inset(o,2.4);g=grid(np.stack([np.c_[o,np.zeros(len(o))],np.c_[i,np.full(len(o),-1.2)]]),False,True);q=g.V[g.T];g=g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0])[:,2].sum()>0 else g.flip();p.add(g.xf(M,c),'plastik')
    p.add(tube([SH+SN*5,SH+SN*17+V3([14,-2,8]),V3([222,642,984.]),c-n*22+V3([-28,0,-8])],[9.5,9,7.5,8.5],12,12),'plastik');return p+fuss_()
# ================================================================ Blinker (Serie, bei ihm ab), Kennzeichenarm
def blinker_serie(s,h):
    """Klarglas-Blinker auf flachem Stiel: s = Seite, h = hinten"""
    p=P();f=V3([178,492,649.]) if not h else V3([84,-694,846.]);l=V3([.99,.10,.03]) if not h else V3([.98,-.18,.02]);l=unit(l);M=np.stack([l,np.cross([0,0,1],l)/np.linalg.norm(np.cross([0,0,1],l)),[0,0,1.]],1);M[:,2]=np.cross(M[:,0],M[:,1]);L=64. if not h else 40.;q=sweep(np.stack([f+l*t for t in np.linspace(-8,L+8,6)] if not h else [V3([62,-664,864]),V3([77,-679,852])]+[f+l*t for t in(10,22,35,48)]),superell(9.5,7,2.6,16),up=(0,0,1),scale=np.linspace(1.15,.9,6));p.add(q,'plastik')
    c=f+l*(L+6);X=np.array([0,14,34,62,84,98.]);b=np.array([10,17,19,15,8,1.4]);t0=np.array([9,14,13,10,6,1.2]);w=np.linspace(0,2*math.pi,24,endpoint=False);vorn=-1 if h else 1
    Q=np.stack([np.stack([np.full(24,x),np.sign(np.cos(w))*np.abs(np.cos(w))**.7*u,np.sign(np.sin(w))*np.abs(np.sin(w))**.7*v],1) for x,u,v in zip(X,t0,b)]);g=grid(Q,False,True);e=g.V[g.T];n=np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0]);m=e.mean(1);g=g if np.sum(n[:,1:]*m[:,1:])>0 else g.flip();v=g.V[g.T].mean(1)[:,1]*vorn>1.
    g2=Geo(g.V,g.T[v]);g3=Geo(g.V,g.T[~v]);p.add(g2.xf(M,c),'blinker');p.add(g3.xf(M,c),'plastik');a=cap(ccw(np.stack([Q[0][:,1],Q[0][:,2]],1)),0);R0=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1);p.add(a.flip().xf(M@R0,c),'plastik')
    return p if s>0 else p.mir()
def blinkerstummel():
    """hinten: verschlossene Loecher, wo die Blinker sassen (rechts)"""
    p=P();p.add(lathe([(0,0),(11,0),(11,3),(9,5),(0,5)],20,.8).xf(aim((.80,-.49,-.35)),(75.,-673.4,857.5)),'gummi');return p
KZC,KZD,KZU=V3([0,-568,743.]),V3([0,.466,.885]),V3([0,-.885,.466])                    # Mitte des Blechs, Richtung hinter das Blech (nach oben), Oberkante (nach hinten): aus zwei Videobildern geschnitten
def kennzeichenarm():
    """flacher schwarzer Halter dicht unter dem Heck, Blech liegt fast waagrecht darunter; hinten Querstange mit den Winkeln der abgebauten Blinker, Kennzeichenleuchte"""
    p=P();M=np.stack([V3([-1.,0,0]),KZU,KZD],1);q=lambda x,u,d:KZC+M@V3([-x,u,d])
    p.add(ext(ccw(fillet([(-66,-76),(66,-76),(66,40),(52,80),(52,141),(-52,141),(-52,80),(-66,40)],[8,8,14,14,8,8,14,14],10,True)),8.,11.,1.,k=1).xf(M,KZC),'plastik')
    p.add(ext(ccw(fillet([(-88,-79),(88,-79),(88,-75.6),(-88,-75.6)],1,14,True)),2.,9.,.6,k=1).xf(M,KZC),'plastik');p.add(ext(rrect(146,40,5),10,30,3,k=1).xf(M,q(0,-54,0)),'plastik')
    o=ccw(fillet([(-90,-79),(90,-79),(90,121),(-90,121)],10,24,True));MS=np.stack([V3([1.,0,0]),KZU,-KZD],1);o_=o-[0,21.];g=cap(o_,0.,True);g.UV=g.V[g.T][:,:,:2]/[180.,-200.]+.5;p.add(g.xf(MS,q(0,21,0)),'schild');p.add(ext(ccw(fillet([(-91.5,-80.5),(91.5,-80.5),(91.5,122.5),(-91.5,122.5)],11,10,True)),-1.6,-.1,.5,k=1).xf(MS,KZC),'gefraest')      # Blech 180 x 200, Text druckt das Spiel (kein Marker anb_kennzeichen: der gemeinsame Halter steht immer senkrecht)
    for s in(1,-1):
        p.add(ext(ccw(fillet([(10,-6),(34,-10),(34,46),(10,62)],4,16,True)),-1.8,1.8,.8,k=1).xf(np.stack([KZD,KZU,V3([1.,0,0])],1),KZC+V3([s*40,0,0])),'plastik')
        p+=schr(6,q(s*27,24,11),KZD,11,k=3.4)
        p.add(sweep([q(s*30,131,13),q(s*62,131,15),q(s*92,131,17)],rrect(13,4,1.2,45),up=KZD),'plastik');p+=schr(6,q(s*44,131,16),KZD,10,k=3.2)
        p.add(ext(rrect(30,18,3),-1.6,1.6,.6,[circle(4.4,12,(6,0))],k=1).xf(np.stack([KZD,KZU,V3([1.,0,0])],1),q(s*92,131,28)),'plastik')
    p.add(tube([q(-91,131,20),q(91,131,20)],4,8),'plastik')
    for s in(1,-1):p+=bolt(8,13,6,typ='mutter',washer=False).xf(aim((s,0,0)),q(s*93.6,131,20))
    p.add(tube([q(56,131,20),q(90,131,20)],4.6,10),'edelstahl');p.add(ext(rrect(42,11,3.5),-13,9,2.4,k=1).xf(M,q(0,131.5,0)),'plastik');p.add(ext(rrect(32,6,2),0,1.2,.4,k=1).xf(aim(-KZU,(1,0,0)),q(0,126.,-8.5)),'dekor2');return p
# ================================================================ Schnittstelle
def knoten(B):
    nd=B.node;ML=np.diag([1.,1,1]);sp=V3([109,626,928.])
    nd('verkleidung__stock__r','frame',lambda:flanke()+luftkanal());nd('verkleidung__stock__l','frame',lambda:(flanke()+luftkanal()).mir());nd('verkleidung__stock__bug','frame',lambda:(bug().both()+bugboden()).re(plastik='lack2',bruenier='lack2'))
    nd('scheinwerfer__stock','frame',lampe,(0,750,770));nd('scheibe__stock','frame',scheibe,(0,628,978))
    nd('spiegel__stock','frame',lambda:spiegel_serie().both(),sp*M1);nd('spiegel__klinge','frame',lambda:spiegel_klinge().both(),sp*M1)
    nd('tankpad__stock','frame',tankpad,(0,-110,890));nd('sitzbank__stock','frame',soziussitz);nd('sitzbank__hoecker','frame',hoecker)
    nd('ruecklicht__stock','frame',lambda:P(*[q for q in ruecklicht().it if q[1]=='licht_hinten']),(0,-800,920));nd('kennzeichen__stock','frame',kennzeichenarm,KZC)
    nd('tacho__stock','frame',tacho,TO,TM)
    for q,s in(('l',-1),('r',1)):
        nd('blinker__stock__v'+q,'frame',lambda s=s:blinker_serie(s,False),V3([s*178,492,649]));nd('blinker__stock__h'+q,'frame',lambda s=s:blinker_serie(s,True),V3([s*84,-694,846]))
        ax=GR*[s,1,s] if s>0 else V3([GR[0],-GR[1],-GR[2]]);ax=unit(GR if s>0 else -(GR*M1));d=unit(np.cross([0,0,1],ax));H=np.stack([ax,d,np.cross(ax,d)],1);pos=HAND if s>0 else HAND*M1
        for m in('ik_hand_','anb_griff_'):B.N.append(Node(m+q,'steer',pos,H))
        nd('griffe__stock__'+q,'steer',lambda s=s:griff().xf(MR,GI) if s>0 else griff().xf(MR,GI).mir(),pos,H)
    nd('kotfluegel__stock__v','fork_lower',lambda:kotfluegel().re(plastik='lack2',bruenier='lack2'),AF,FR)
RAHMEN={'sturzpad':lambda:sturzpad().both(),'kanzel':lambda:kanzel()+spiegeldreieck().both()+innenblende()+tachohalter()+lampenrahmen()+scheibenschrauben(),'tank':tank,'sitz':sitz,'seitendeckel':lambda:seitendeckel().both(),'heck':lambda:heck().both()+heckinnen().both()+heckfuge().both()+heckunten()+blinkerstummel().both()+P(*[q for q in ruecklicht().it if q[1]!='licht_hinten'])}
LENKER={'bruecke_oben':bruecke,'lenker':lenker}
MARKEN={'light_head':('frame',(0,752,800),(0,1,-.06)),'light_tail':('frame',(0,-806,922),(0,-1,0)),'speedo':('frame',TO+TN*.5,-TN,TU),'anb_tacho':('frame',TO+TN*.5,-TN,TU)}
for q_,s_ in(('l',-1),('r',1)):MARKEN.update({'anb_spiegel_'+q_:('frame',(s_*98,619,929)),'anb_blinker_v'+q_:('frame',(s_*178,492,649),(s_*1.,.1,0)),'anb_blinker_h'+q_:('frame',(s_*77,-676,856),(s_*1.,-.18,0))})
