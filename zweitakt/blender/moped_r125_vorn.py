#!/usr/bin/env python3
"""Yamaha R125 (Modell 2025, Icon Blue, Serie): Vorderteil. Kanzel mit Lampenschacht und Tagfahrlicht, Scheibe, Innenblende, Oberteil und Flanken, Bug, Schutzblech, obere Bruecke, Stummel, Griffe, Hebel, Schalter, Anzeige, Spiegel, Blinker.
Alle Punkte aus kalibrierten Fotos geschnitten (Masse mm, x rechts, y vorn, z oben, Baulage). Werkzeug: moped_r125_flaeche.Haut (gewoelbte Flaeche durch benannte Punkte, Knicke mit Rundung).
Schnittstelle fuer moped_r125: RAHMEN, LENKER, GABEL, FARBEN, MARKEN, knoten(B). Werkstoffe: lack = blau (Dekor ueber uv2), schwarz = glaenzend schwarz (Schutzblech, Lampenschacht, Anzeigerahmen), plastik = matt schwarz."""
from moped_r125_cockpit import *
from moped_r125_cockpit import _rand
import functools
FARBEN={'scheibe':((.05,.055,.06,.16),0,.03)}
# ================================================================ Kanzel
K_=dict(I0=(127,391,1081.),I1=(114.2,466.4,1050.8),I2=(103.3,515.7,1028.7),I3=(90,553.5,1008.1),I4=(77.4,593.5,987.3),I5=(63.3,632,967.9),I6=(38,659,954),M1=(0,671,943),
    Bi0=(149,379,1076),Bi1=(136.5,460.5,1043),Bi2=(127,509.5,1020.5),Bi3=(117,553,997.5),Bi4=(110,607.5,961),Bi5=(100,640,935),Bi6=(88,666,910),Bi7=(76,701,872),Bi8=(66,724.5,839),
    Bo0=(163,372,1066),Bo1=(155,458,1029),Bo2=(148.5,505.5,1009.),Bo3=(145.5,553,984.5),Bo4=(142.,590.5,962),Bo5=(131,623,934),Bo6=(118.5,654,910),Bo7=(104,687.5,876),Bo8=(92,709,848),
    U0=(181,374,1056),U1=(179,408,1028),U2=(170,464,1014),U3=(158.5,508,998.5),U3b=(157.,533,987.5),U4=(161,556,970.5),U5=(169,574,946),U6=(184,589,919),U7=(200,606,887),U8=(208,618,859),
    M2=(0,697,909),M3=(0,727,869),M4=(0,746,836),M5=(0,759,810),H2=(48,682,912),H3=(45,713.5,872),H4=(41,734,839),N1=(41,748,815.5),L1=(78.5,730,821.5),L2=(82.5,729,809),L3=(65,752,766),CH=(46.5,775,716),
    W5=(149,606,928),W6=(138,647,893),W7=(122,682,857),W8=(104,709,829),
    u0=(214,624,850),u1=(188,661,826),u2=(145,696,799),u3=(102,731,769),u4=(74,755,741),kA=(213,624.5,841),kB=(184,650,819),kC=(138,675,794),kD=(105,713,765),kE=(80,735,735),kF=(70,741,715.5))
def kanzel():
    k=Haut(K_,r=6.,luft=.6,sym=True,weg=(0,520,860),glatt=.05,h=17.)
    k.f('I0 Bi0 Bi1 I1').f('I1 Bi1 Bi2 I2').f('I2 Bi2 Bi3 I3').f('I3 Bi3 Bi4 I4').f('I4 Bi4 Bi5 I5').f('I5 Bi5 Bi6 H2 I6').f('M1 I6 H2 M2').f('H2 Bi6 Bi7 H3').f('M2 H2 H3 M3').f('H3 Bi7 Bi8 H4').f('M3 H3 H4 M4').f('H4 Bi8 L1 N1').f('M4 H4 N1 M5')
    for i in range(8):k.f(f'Bi{i} Bo{i} Bo{i+1} Bi{i+1}')
    k.f('Bi8 Bo8 L1').f('Bo0 U0 U1 U2 Bo1').f('Bo1 U2 U3 Bo2').f('Bo2 U3 U3b Bo3').f('Bo3 U3b U4 Bo4').f('Bo4 U4 U5 W5 Bo5').f('U5 U6 W6 W5').f('Bo5 W5 W6 Bo6').f('U6 U7 U8 W7 W6').f('Bo6 W6 W7 Bo7').f('U8 u0 u1 W8 W7').f('Bo7 W7 W8 Bo8').f('Bo8 W8 L2 L1')
    k.f('W8 u1 u2 u3 L2').f('L2 u3 u4 L3').f('L3 u4 CH').f('u0 kA kB u1').f('u1 kB kC u2').f('u2 kC kD u3').f('u3 kD kE u4').f('u4 kE kF CH')
    k.kante('Bi0 Bi1 Bi2 Bi3',3.2).kante('Bo0 Bo1 Bo2 Bo3 Bo4 Bo5 Bo6 Bo7 Bo8 L1',2.2).kante('u0 u1 u2 u3 u4 CH',2.6).ecke('I0 U0',7).ecke('L1 L2',6).ecke('M5',3).rund('I1 I2 I3 I4 I5 U3 U3b U4 kB kC kD L2').gewicht('W5 W6 W7 W8 u4 Bi4 Bi5 Bi6 Bi7 Bi8',.5).gewicht('H2 H3 H4',.6)
    k.spar=1.9;return k
def kanzelteil():return schale(kanzel(),'lack',uv2=MA.uv_kanzel_l,umbug=9,t=3.)
# ================================================================ Oberteil und Flanke (rechts; links gespiegelt)
A_=dict(T0=(225,622,833),T1=(236,588,817),T2=(232,553,804),T3=(229,512,793),T4=(225,466,788),T5=(221,410,784),T6=(217,353,780),
    t1=(208,648,814),t2=(195,661,794.5),t3=(184,675,774),t4=(166,693.5,759),t5=(145,711,750),t6=(123,729,741),t7=(103,745,733),t8=(88,752,714),
    a1=(195,652,772),a2=(204,622,776),a3=(209,588,779),a4=(216,530,783),b1=(121,726,736),b2=(146,703,743),b3=(172,670,752),b4=(189,635,757),b5=(199,590,760),b6=(211,530,763),b7=(219,466,765),b8=(222,410,766),
    c1=(119,728,730),c2=(143,703,734),c3=(166,668,740),c4=(183,634,744),c5=(196,590,746),c6=(209,530,748),c7=(219,466,749),c8=(225,408,748),S05=(221,358,766),S1=(229,367,745),
    d1=(145,704,715),d2=(173,668,715),d3=(195,635,716),d4=(211,589,717),d5=(227,530,719),d6=(235,466,721),d7=(240,405,722),S2=(241.5,376,726),S3=(241,371,715),S4=(239,354,702),S5=(237,319,679),S6=(238,284,659),S7=(234.5,214,615),S8=(231,134,572),S9=(228,60,556),S10=(219,20,547),S11=(208,-22,523),S12=(187,-65,491),
    e1=(134,707.5,697),e2=(158,670.5,684),e3=(179,638,672),e4=(183,602.5,651),e5=(189,554,619),e6=(195,505,588.5),e7=(195,450,538),e8=(189,410,503),e9=(186,396,489),e10=(174,378,460),e11=(162,361,431),e12=(150,352,391),e13=(132,346,351),h3=(115,340,309),h2=(140,290,326),h1=(156,258,339),
    p3=(207,589,676),p4=(217,530,640),p5=(220,480,600),p6=(217,436,560),p7=(210,396,520),p8=(199,362,478),p9=(185,337,438),p10=(170,320,396),p11=(155,306,354),
    q4=(224,532,688),q5=(233,466,691),q6=(239,400,694),k5=(230,455,645),k6=(236,385,650),k7=(237.5,320,630),n5=(226,415,598),n6=(232,350,600),n7=(234.5,275,592),u5=(223,380,556),u6=(228,315,556),u7=(230.5,240,556),u8=(229.5,155,552),
    w5=(214,335,508),w6=(220,270,512),w7=(222,195,512),w8=(221.5,115,512),w9=(216,45,512),w10=(207,0,506),x5=(204,300,460),x6=(207,232,462),x7=(205,165,458),y5=(183,283,408),g0=(194,-33,475),g1=(195,43,456),g2=(192,117,432),g3=(188,168,415),g4=(182,187,405),g5=(173,217,374),g6=(166,239,351))
def oberteil():
    k=Haut(A_,r=4.,luft=1.3,weg=(60,300,600),glatt=.06,h=21.)
    k.f('t3 t2 a1').f('t2 t1 a2 a1').f('t1 T0 T1 a3 a2').f('T1 T2 a4 a3').f('T2 T3 T4 a4').f('t4 t3 a1 b3').f('t5 t4 b3 b2').f('t6 t5 b2 b1').f('t7 t6 b1').f('a1 a2 b4 b3').f('a2 a3 b5 b4').f('a3 a4 b6 b5').f('a4 T4 b7 b6').f('T4 T5 b8 b7').f('T5 T6 S05 b8')
    k.f('t7 b1 c1').f('b1 b2 c2 c1').f('b2 b3 c3 c2').f('b3 b4 c4 c3').f('b4 b5 c5 c4').f('b5 b6 c6 c5').f('b6 b7 c7 c6').f('b7 b8 c8 c7').f('b8 S05 S1 c8')
    k.f('t8 t7 c1 c2 d1').f('c2 c3 d2 d1').f('c3 c4 d3 d2').f('c4 c5 d4 d3').f('c5 c6 d5 d4').f('c6 c7 d6 d5').f('c7 c8 d7 d6').f('c8 S1 S2 d7')
    k.f('t8 d1 e1').f('d1 d2 e2 e1').f('d2 d3 e3 e2').f('d3 d4 p3 e4 e3').f('d4 d5 q4 p3').f('d5 d6 q5 q4').f('d6 d7 q6 q5').f('d7 S2 S3 S4 q6')
    k.f('p3 p4 e5 e4').f('p4 p5 e6 e5').f('p5 p6 e7 e6').f('p6 p7 e8 e7').f('p7 p8 e10 e9 e8').f('p8 p9 e11 e10').f('p9 p10 e12 e11').f('p10 p11 e13 e12').f('p11 h2 h3 e13')
    k.f('p3 q4 q5 k5 p4').f('q5 q6 k6 k5').f('q6 S4 S5 k7 k6').f('S5 S6 n7 k7').f('p4 k5 n5 p5').f('k5 k6 n6 n5').f('k6 k7 n7 n6').f('S6 S7 u7 n7').f('p5 n5 u5 p6').f('n5 n6 u6 u5').f('n6 n7 u7 u6').f('S7 S8 u8 u7')
    k.f('p6 u5 w5 p7').f('u5 u6 w6 w5').f('u6 u7 w7 w6').f('u7 u8 w8 w7').f('u8 S8 S9 w9 w8').f('w9 S9 S10 S11 w10').f('S11 S12 g0 w10').f('p7 w5 x5 p8').f('w5 w6 x6 x5').f('w6 w7 x7 x6').f('w7 w8 g2 x7').f('w8 w9 g1 g2').f('w9 w10 g0 g1').f('x7 g2 g3').f('x6 x7 g3 g4 g5').f('p8 x5 y5 p9').f('x5 x6 g5 y5').f('p9 y5 p10').f('y5 g5 g6 p11 p10').f('g6 h1 h2 p11')
    k.kante('t3 a1 a2 a3 a4 T4',3.5).kante('t7 b1 b2 b3 b4 b5 b6 b7',3.).kante('t8 d1 d2 d3 d4 d5 d6 d7 S2',5.).rund('T1 T2 T3 T4 T5 t1 t2 t3 t4 t5 t6 e1 e2 e3 e4 e5 e6 e7 e8 e9 e10 e11 e12 e13 g1 g2 g5 h1 h2 S05 S1 S4 S5 S6 S7 S8 S9 S10 S11').ecke('T0 S2 S3',4)
    k.gewicht('a1 a2 a3 a4 b1 b2 b3 b4 b5 b6 b7 b8 c1 c2 c3 c4 c5 c6 c7 c8 d1 d2 d3 q4 q5 q6 k5 k6 k7 n5 n6 n7 u5 u6 u7 u8 w5 w6 w7 w8 w9 w10 x5 x6 x7 y5 p3 p4 p5 p6 p7 p8 p9 p10 p11',.3);k.spar=3.0;return k
B_=dict({q:A_[q] for q in('T6','S05','S1','S2','S3','S4')},K0=(140,-110,505),K1=(146,-77,530),K2=(154,-23,566),K3=(163,13,578),K4=(177,49,593),K5=(188,78,609),K6=(201,131,640),K7=(206,171,675),K8=(203,202,707),
    z1=(196,330,783),z2=(162,300,789),z3=(124,263,798),z4=(145,232,789),z5=(155,200,773),z6=(156,151,734),z7=(170,150,724),v1=(225,306,752),v2=(204,240,756),v3=(184,186,737),dd1=(238,287,723),dd2=(233,234,722),
    rA=(231.5,216,698),rB=(230.5,191,677),rC=(227,156,651),rD=(220,121,625),rE=(212,87,601),rF=(204,55,579),rG=(195,14,550),rH=(189,-44,507),TP=(184,-68,490),q2=(184,20,571),q3=(180,-16,545),q4=(166,-82,498),t1=(147,-97,480),t2=(175,-58,467),t3=(182,-30,466),
    m0=(236.5,292,675),mA=(233,235,647),mB=(228,200,634),mC=(221,165,620),mD=(214,138,607),mE=(207,111,592),mF=(201,90,576),wB=(217,213,626),wC=(208,181,609),wD=(202,155,595),wE=(198,130,582),wF=(196,109,570),
    Q5=(230,323,673),Q6=(222,289,652),Q7=(214,219,607),Qm=(210,170,580),Q8=(206,138,564),Q9=(204,62,548),Q10=(200,24,538),Q11=(196,-17,515),Q12=(182,-52,482))
def klinge():
    """Tankfuss, erhabener Blaustreifen (K aussen am schwarzen Blech, r = scharfe Stufe), darunter die Mulde: Grat m, Kehle w, Boden Q laeuft hinter die Flankenkante. Gemessen am Seitenbild (8-fach), Tiefe aus Schraeg- und Heckbild"""
    k=Haut(B_,r=3.,luft=0.,weg=(60,200,600),glatt=.03,h=17.)
    k.f('T6 z1 v1 S1 S05').f('S1 v1 dd1 S2').f('z1 z2 v2 v1').f('z2 z3 z4 v2').f('z4 z5 v3 v2').f('z5 z6 z7 v3').f('v1 v2 dd2 dd1').f('v3 z7 K8 dd2 v2')
    k.f('dd1 S2 S3 S4 Q5 m0').f('dd2 dd1 m0 mA rA').f('m0 Q5 Q6 wB mA').f('rA mA mB rB').f('mA wB wC mB').f('wB Q6 Q7 wC').f('rB mB mC rC').f('mB wC wD mC').f('wC Q7 Qm wD').f('wD Qm Q8 wE').f('rC mC mD rD').f('mC wD wE mD').f('rD mD mE rE').f('mD wE wF mE').f('wE Q8 Q9 wF').f('rE mE mF rF').f('mE wF Q9 mF').f('mF Q9 Q10 rG rF').f('rG Q10 Q11 rH').f('rH Q11 Q12 TP')
    k.f('K8 K7 rB rA dd2').f('K7 K6 rC rB').f('K6 K5 rD rC').f('K5 K4 rF rE rD').f('K4 K3 q2').f('K4 q2 rG rF').f('K3 K2 q3 q2').f('q2 q3 rH rG').f('K2 K1 q4 q3').f('q3 q4 TP rH').f('K1 K0 q4').f('q4 K0 t1 t2 TP').f('TP t2 t3 Q12')
    k.kante('S2 dd1 dd2',4.).kante('dd2 rA rB rC rD rE rF rG rH TP',1.5).kante('Q5 m0 mA mB mC mD mE mF',4.5).kante('Q6 wB wC wD wE wF',4.).kante('K4 q2 q3 q4',2.2).kante('K0 q4 TP Q12',2.)
    k.rund('S05 S1 S4 Q5 Q6 Q7 Qm Q8 Q9 Q10 Q11 K1 K2 K3 K4 K5 K6 K7 z1 z2 z4').gewicht('v1 v2 v3',.35);k.spar=2.7;return k
def _fuge(d,h=5.):
    """Oberkante des Bugs: laeuft einige mm unter die Flankenlippe"""
    r={}
    for a,(dx,dy,dz) in dict(g0=(-3,-1,4),g1=(-3,1,5),g2=(-3,1.5,5),g3=(-3,2,5),g4=(-3,3,4),g5=(-3,4,3),g6=(-4,4,3),h1=(-3.5,2,4),h2=(-3,1,4),h3=(-2.5,0,4)).items():x,y,z=A_[a];r[a]=(x+dx,y+dy*h/5,z+dz*h/5)
    r.update(d);return r
C_=_fuge(dict(s0=(176,-22,456),s1=(173,13,444),s2=(175,80,426),s3=(170,114,412),o0=(176,-8,314),o1=(178,13,341),o2=(178,47,369),o3=(174,80,391),o4=(168,111,397),o5=(165,138,401),o6=(161,164,390),o7=(152,191,362),o8=(144,207,338),o9=(141,192,322),o10=(138,163,305),o11=(137,136,291),o12=(139,112,289),o13=(156,62,293),o14=(172,13,298),o15=(175,-2,305),T=(160,252,332),l1=(164,218,305),l2=(164,185,285),l3=(163,147,285),l4=(162.5,93,288),
    r9=(181,-10,441),r8=(188,11,410),r7=(189,14,396),r6=(190,8,381),r5=(180,-51,330),r4=(166,-71,323),r3=(153,-90,318),r2=(147,-93,285),r1=(147,-119,261),b0=(148,-147,233),f0=(166,-45,314),f1=(162,-52,297),f2=(156,-90,262),f3=(145,-125,230),
    m1=(156,1,254),m2=(153,68,255),m3=(150,130,255),m4=(140,200,256),m5=(116,274,258),b2=(109,-4,222),b3=(107,68,217),b4=(104,125,208),b5=(104,139,203),b6=(95,162,190),b7=(81,206,187),b8=(33,336,186),b9=(34,354,196),v12=(97,349,259),bn=(96,300,212),bm=(110,210,214)))
CL_=_fuge(dict(s0=(168,-26,452),s1=(169,24,440),s2=(172,92,422),s3=(166,139,403),s4=(158,164,389),o0=(158,35,314),o1=(155,51,332),o2=(151,74,349),o3=(146,101,366),o4=(143,125,375),o5=(142,155,375),o6=(144,179,370),o7=(141,193,354),o8=(139.5,199,338),o9=(142,193,320),o10=(147,182,302),o11=(148,162,297),o12=(152,91,301),o13=(157,38,306),
    T=(158,249,332),l1=(162,227,309),l2=(163,206,297),l3=(163,180,293),l4=(162.5,92,298),l5=(163,6,310),n1=(172,58,388),r9=(178,-2,437),r8=(183,21,406),r7=(182,13,392),r6=(180,-9,370),r5=(177,-43,343),r4=(174,-81,318),r3=(173,-94,302),r2=(170,-89,287),r1=(163,-57,279),b0=(156,-34,268),b1=(139,-11,242),b2=(118,3,213),f1=(172,-67,289),f2=(166,-40,276),
    m1=(158,18,262),m2=(153,80,256),m3=(150,140,257),m4=(140,205,256),m5=(116,274,258),b3=(105,55,210),b4=(92,92,207),b5=(83,123,203),b6=(70,139,195),b7=(57,156,186),c7=(45,258,185),b8=(35,337,186),b9=(31,352,194),v12=(97,349,259),bn=(92,300,212),bm=(104,205,214)))
def bugteil(links=False):
    """unteres Verkleidungsteil. Rechts lange Spitze nach hinten unten, links kurz mit Ecke hinten (Bilder rechts/links einzeln gemessen); links in gespiegelten Koordinaten"""
    k=Haut(CL_ if links else C_,r=4.,luft=0.,weg=(20,60,330),glatt=.03,h=18.)
    if links:
        for q in('g0 s0 s1 g1','g1 s1 s2 g2','g2 s2 s3 g3','g3 s3 s4 g4','g4 s4 o6 o7 g5','g5 o7 o8 T','g5 T h1 g6','s0 r9 r8 s1','s1 r8 r7 n1','s1 n1 o3 s2','r7 r6 o1 o2 n1','n1 o2 o3','s2 o3 o4 s3','s3 o4 o5 s4','s4 o5 o6','r6 r5 l5 o0 o1','r5 r4 f1 f2 l5','r4 r3 f1','r3 r2 f1','r2 r1 f2 f1','r1 b0 f2',
            'o0 l5 o13','o13 l5 l4 o12','o12 l4 l3 o11','o11 l3 l2 o10','o10 l2 l1 o9','o9 l1 T o8','l5 f2 b0 b1 m1','m1 b1 b2 b3 m2','l5 m1 m2 l4','l4 m2 m3 l3','l3 m3 m4 l2','l2 m4 m5 l1','l1 m5 h2 h1 T','h2 m5 v12 h3','m2 b3 b4 b5 m3','m3 b5 b6 b7 bm m4','bm b7 c7 b8 bn','m4 bm bn m5','m5 bn b8 b9 v12'):k.f(q)
        k.kante('s0 s1 s2 s3 s4 o6',2.4).kante('g5 T',3.).kante('T o8',2.2).kante('T l1 l2 l3 l4 l5',2.4).kante('r3 f1 f2 b0',2.2);k.rund('g1 g2 g3 g4 g5 g6 h1 h2 r7 o1 o3 o7 o9 o11 b0 b1 b3 b4 b6 c7').ecke('o0 o13',3.).ecke('r8 r3',5.).ecke('o6 o10',6.)
    else:
        for q in('g0 s0 s1 g1','g1 s1 s2 g2','g2 s2 s3 o5 g3','g3 o5 o6 g4','g4 o6 o7 g5','g5 o7 o8 T','g5 T h1 g6','s0 r9 r8 s1','s1 r8 r7 o3 s2','r7 r6 o2 o3','r6 r5 o1 o2','r5 r4 f0 o0 o1','r4 r3 f1 f0','r3 r2 f2 f1','r2 r1 f2','r1 b0 f3 f2','s2 o3 o4 s3','s3 o4 o5','o0 f0 f1 o15','f1 f2 m1 o14 o15','f2 f3 b2 m1','o14 m1 m2 o13',
            'o13 l4 o12','o12 l4 l3 o11','o11 l3 l2 o10','o10 l2 l1 o9','o9 l1 T o8','o13 m2 m3 l3 l4','l3 m3 m4 l2','l2 m4 m5 l1','l1 m5 h2 h1 T','h2 m5 v12 h3','m1 b2 b3 m2','m2 b3 b4 b5 m3','m3 b5 b6 bm m4','bm b6 b7 b8 bn','m4 bm bn m5','m5 bn b8 b9 v12'):k.f(q)
        k.kante('s0 s1 s2 s3 o5',2.4).kante('g5 T',3.).kante('T o8',2.2).kante('T l1 l2 l3 l4 o13',2.4).kante('f0 f1 f2 f3',2.6);k.rund('g1 g2 g3 g4 g5 g6 h1 h2 r1 r6 r9 o2 o6 o11 o13 o14 o15 b2 b3 b4 b5 b6 f3').ecke('o0 o8',4.).ecke('o5 r7 r8',6.)
    k.gewicht('m1 m2 m3 m4 m5 bn bm',.4);k.spar=2.8;return k
def flanke():return schale(oberteil(),'lack',uv2=MA.uv_flanke,umbug=8,t=3.)+schale(klinge(),'lack',uv2=MA.uv_flanke,umbug=8,t=3.)
def leer(V,N):return np.tile([[.95,.95]],(len(V),1))
def bug():return schale(bugteil(),'lack',uv2=leer,umbug=9,t=3.)
def bug_l():return schale(bugteil(True),'lack',uv2=leer,umbug=9,t=3.)                       # noch gespiegelt (x rechts)

# ================================================================ Punkt auf einer Haut suchen (fuer Schrauben, Fuesse)
@functools.lru_cache(None)
def _blech(n):
    g=[q for q in {'kanzel':kanzelteil,'flanke':flanke,'bug':bug,'bug_l':bug_l}[n]().it if q[1]=='lack'];V=np.concatenate([a.V[a.T].mean(1) for a,_,_ in g]);N=np.concatenate([np.asarray(a.N).reshape(-1,3,3).mean(1) for a,_,_ in g]);return V,N/np.linalg.norm(N,axis=1,keepdims=True)
def auf(n,p):
    """naechster Punkt der Aussenhaut und ihre Normale (Mittel ueber wenige Felder)"""
    V,N=_blech(n);p=V3(p,float);d=np.linalg.norm(V-p,axis=1);i=np.argsort(d)[:6];w=np.exp(-(d[i]/max(d[i[0]]+4,6))**2);q=unit((N[i]*w[:,None]).sum(0));o=(V[i]*w[:,None]).sum(0)/w.sum();return p-q*((p-o)@q),q
# ================================================================ Scheibe: leicht getoent, quer wie eine Parabel gewoelbt, unten spitz, liegt unter dem Rand der Kanzel
SM=V3([(0,464,1150),(0,494,1122),(0,530,1087),(0,562,1057),(0,584,1033),(0,609,1008),(0,638,976),(0,669,942.5)])
SR=V3([(131,394,1081.5),(121.5,466,1049.5),(110.5,515,1026.5),(97,554,1005.5),(84.5,594,984.5),(70,633,965),(42,662,950.5),(3,670.5,943)])
def scheibe():
    n=14;m=30;w=np.linspace(0,1,m);sr=np.stack([np.interp(w,_bl(SR),SR[:,i]) for i in range(3)],1);ce=np.stack([np.interp(w,_bl(SR),np.interp(_bl(SR),_bl(SR),np.interp(_bl(SR),_bl(SM),SM[:,i]))) for i in range(3)],1)
    from scipy.ndimage import gaussian_filter1d as G
    gl=lambda Y:np.stack([G(np.r_[2*Y[0,i]-Y[5:0:-1,i],Y[:,i],2*Y[-1,i]-Y[-2:-7:-1,i]],1.1)[5:-5] for i in range(3)],1);sr,ce=gl(sr),gl(ce);ce[:,0]=0;q=np.sin(np.linspace(-1,1,2*n+1)*math.pi/2*.92)/math.sin(math.pi/2*.92);aq=np.abs(q)**1.9
    g=grid(np.stack([np.stack([q*e[0],c[1]+(e[1]-c[1])*aq,c[2]+(e[2]-c[2])*aq],1) for e,c in zip(sr,ce)]));Q=g.V[g.T];n_=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);T=g.T if n_[:,1].sum()>0 else g.T[:,::-1];V,T,N=duenn(g.V,T,None,.12,24.);t=3.;p=P()
    p.add(Geo(V,T,None,N[T]),'scheibe');p.add(Geo(V-N*t,T[:,::-1],None,-N[T[:,::-1]]),'scheibe')
    for l in schleifen(_rand(T)):l=np.array(l);p.add(streif([V[l]-N[l]*t,V[l]]),'scheibe')
    return p
def _bl(Q):d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(Q,axis=0),axis=1))];return d/d[-1]
def scheibenschrauben():
    p=P()
    for q in(MA.PUNKTE['kanzel_schraube_1'],MA.PUNKTE['kanzel_schraube_2'],MA.PUNKTE['kanzel_schraube_3']):
        o,n=auf('kanzel',q);p.add(rev([(5.6,-1),(5.6,.5),(4.8,1.)],16).xf(aim(n),o),'gummi');p+=schr(5,o+n*.7,n,9,k=2.2,washer=False,m='stahl')
    p=p.both();p.add(ext(ccw(fillet(sym_([(0,7),(8,9),(10,2),(5,-7),(0,-9)]),2.5,20,True)),-6,.9,.8,k=1).xf(aim((0,.80,.60),(0,-.6,.8)),(0,667,946)),'gummi');return p
# ================================================================ Scheinwerfer: schwarzer Trichter in der Nase, eine kleine runde Linse in hellem Rahmen, darunter die Lippe des Kinns
H_=dict(N0=(0,756,808),N1=(41,745.5,813),L1=(76.5,727.5,818.5),L2=(80,726.5,808.5),L3=(63.5,748.5,766),CH=(45.5,771.5,717),KI=(0,781,714),i0=(0,714,808),i1=(29,713,806),i2=(27.5,718,778),i3=(23.5,730,745),i4=(0,731.5,743))
def lampenhaus():
    k=Haut(H_,r=3.,sym=True,weg=(0,600,760),glatt=.02,h=15.).f('N0 N1 i1 i0').f('N1 L1 L2 i2 i1').f('L2 L3 i3 i2').f('L3 CH KI i4 i3')
    k.kante('i0 i1 i2 i3 i4',2.6).rund('N1 L3 i2').ecke('L1 L2',5).ecke('i1 i3',4);k.spar=1.8;p=schale(k,'plastik',umbug=5,t=2.4)
    n=unit((0,.965,.26));M=aim(n,(0,-.26,.965));o=LI;hin=lambda g:g.xf(M,o)
    q=ccw(fillet(sym_([(0,33),(30,31),(25.5,-36),(0,-37)]),4,16,True));p.add(hin(ext(q,-14,-11.5,.8,k=1)),'kasten')                                    # Grund der Tasche
    p.add(hin(lathe([(21.6,-12),(24.6,-12),(24.6,-2.4),(23.8,-1.4),(22.4,-1.4),(21.6,-2.6)],44,.5,closed_prof=True)),'plastik')
    for s in(1,-1):p.add(hin(sweep(V3([(s*28.4,24,4),(s*27.6,4,1),(s*25.6,-16,-1.),(s*23.6,-31,-1.6)]),rrect(3.4,2.2,.8,45),up=(0,0,1),scale=np.array([.35,1,1,.9]))),'plastik')
    p.add(hin(sweep(V3([(-20,-30,-1.6),(-18,-34.5,-1.6),(0,-35.2,-1.6),(18,-34.5,-1.6),(20,-30,-1.6)]),rrect(3.,2.4,.8,45),up=(0,0,1))),'plastik');p.add(hin(ext(rrect(40,1.8,.6),-1.,1.4,.4,k=1).xf(None,(0,-39.5,-1.5))),'plastik')
    p.add(hin(lathe([(0,-52),(20,-52),(26,-40),(26,-13.5),(0,-13.5)],30,2.)),'kasten');return p
LI=V3([0,726,780.])
def linse():
    """klares Glas, dahinter dunkler Topf mit der kleinen Linse"""
    n=unit((0,.965,.26));M=aim(n,(0,-.26,.965));p=P();a=np.linspace(0,1,9);p.add(rev([(21.4*math.sin(x*math.pi/2*.98),-3+8*math.cos(x*math.pi/2*.98)) for x in a[::-1]],40).xf(M,LI),'glas')
    p.add(rev([(21.5,-3.2),(20.6,-6),(17.4,-9.4),(16.2,-9.6),(15.6,-8.6),(14.8,-8.2)],40).xf(M,LI),'schwarz');p.add(rev([(14.9,-8.3),(12.6,-5.6),(8.4,-3.6),(4,-2.8),(0,-2.6)],32).xf(M,LI),'licht_vorn');return p
def kinn():
    """Lippe unter der Lampe und flacher Boden der Nase bis vor die Gabel (dunkel, matt)"""
    k=Haut(dict(a0=(0,784,713),a1=(27,781.5,713.5),a2=(46,774.5,715),a3=(69,756,714),a4=(87,751,712.5),a5=(121,716,702),a6=(133,704,701),a7=(156,669,686),a8=(177,638,671),a9=(181,603,654),b0=(0,773,708),b1=(28,770,708.5),b2=(48,762,708.5),b3=(70,745,707),c0=(0,700,722),c1=(40,700,722),c2=(80,694,716),c3=(116,676,699),c4=(150,634,686),d0=(0,590,733),d1=(46,588,731),d2=(92,584,722),d3=(134,574,704),d4=(160,560,676)),r=3.,sym=True,weg=(0,640,900),glatt=.03,h=20.)
    k.f('a0 b0 b1 a1').f('a1 b1 b2 a2').f('a2 b2 b3 a3').f('b0 c0 c1 b1').f('b1 c1 c2 b2').f('b2 c2 b3').f('a3 b3 c2 a4').f('a4 c2 c3 a5').f('a5 c3 a6').f('a6 c3 c4 a7').f('a7 c4 a8').f('a8 c4 d4 a9').f('c0 d0 d1 c1').f('c1 d1 d2 c2').f('c2 d2 d3 c3').f('c3 d3 d4 c4')
    k.kante('b0 b1 b2 b3',4.).rund('a0 a1 a2 a3 a4 a5 a6 a7 a8 d1 d2 d3').gewicht('c0 c1 c2 c3 c4 d0 d1 d2 d3 d4',.4);k.spar=3.2;return schale(k,'plastik',umbug=3,t=2.4)
# ================================================================ Tagfahrlicht: geknickter Leuchtstab im schwarzen Schlitz zwischen Kanzel und Oberteil
TU_=V3([(196.3,650,806.3),(192.3,658.1,800.3),(185.7,670.4,789),(177.3,682.7,775.2),(170.9,690,766.3),(163.4,698.7,759.9),(150.8,712.6,754.3),(132.3,728.2,748.2),(113.9,737.6,741.4),(101.8,740.7,736.2),(95.7,740.1,735.3)])
TO_=V3([(196.3,649.2,807.5),(193.3,649.7,810),(189.5,653.6,808.9),(183,664.6,802.4),(177.8,673.6,796.5),(175.1,680.2,790.5),(170.5,689.1,781.5),(164.8,697,774.4),(157.3,705.2,769.2),(144.8,716,763.5),(126.4,727.1,755.5),(111.1,731.4,749.7),(105,733.6,745.6),(98.9,736,740.9),(95.7,739.5,735.9)])
def _tf(n=40):
    """Leuchtstab: Unterkante, Oberkante, Laengsrichtung, Querrichtung, Breite, Normale nach vorn"""
    u=_glatt(TU_,n);o=_glatt(TO_,n);t=np.gradient((u+o)/2,axis=0);t/=np.linalg.norm(t,axis=1,keepdims=True);h=o-u;b=np.linalg.norm(h,axis=1);i=np.arange(n);g=(i>2)&(i<n-3);h=np.stack([np.interp(i,i[g],(h[g]/b[g][:,None])[:,k]) for k in range(3)],1);h/=np.linalg.norm(h,axis=1,keepdims=True);m=np.cross(h,t);m/=np.linalg.norm(m,axis=1,keepdims=True);m*=np.sign(m[:,1:2]);return u,o,t,h,b,m
def _glatt(Q,n):
    from scipy.ndimage import gaussian_filter1d as G
    R=resample(Q,n*3);R=np.stack([G(R[:,i],2.2,mode='nearest') for i in range(3)],1);R[0],R[-1]=Q[0],Q[-1];return resample(R,n)
def tagfahrlicht():
    """glatter Umriss, nur die Vorderseite ist fein gerippt"""
    N=79;u,o,t,h,b,n=_tf(N);p=P();R=[]
    for i in range(N):
        f=min(1.,b[i]/6);z=2.7*f+(.55 if i%2 else 0.)*f;e=min(1.3,b[i]*.3);a,c=u[i],o[i];R.append([a-n[i]*5,a+n[i]*.2*f,a+h[i]*e+n[i]*z,(a+c)/2+n[i]*(z+.5*f),c-h[i]*e+n[i]*z,c+n[i]*.2*f,c-n[i]*5])
    g=grid(np.array(R),False,False);p.add(nach(g,(.4,.9,.1)),'licht_vorn');return p
def aussen2(g,M):
    q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);from scipy.spatial import cKDTree
    c=q.mean(1);return g if np.sum(n*(c-M[cKDTree(M).query(c)[1]]))>0 else g.flip()
def lichtschacht():
    n_=46;w=np.linspace(-.03,1.,n_);s=np.linspace(0,1,60);ku=lambda D,q:resample(V3([D[i] for i in q.split()]),60);K=ku(K_,'kA kB kC kD kE kF');T=ku(A_,'t1 t2 t3 t4 t5 t6 t7 t8');u,o,t,h,b,n=_tf(40);in_=V3([-.42,-.86,-.28]);sb=np.r_[0,.075+.80*np.linspace(0,1,40),1.]
    l=lambda r:np.concatenate([[(K[0]*.5+T[0]*.5)+in_*6],r,[(K[-1]*.5+T[-1]*.5)+in_*7]]);L=[(s,K+[-3,-3,2]+in_*2),(s,None),(sb,l(o+h*1.9-n*2.6)),(sb,l(o-h*1.5-n*4.5)),(sb,l(u+h*1.5-n*4.5)),(sb,l(u-h*1.5-n*2.6)),(s,T+[-3,-4,1.5]),(s,T+[-5,-9,-7])]
    I=lambda a,r:np.stack([np.interp(w,a,r[:,i])+np.where(w<0,w*(r[2,i]-r[0,i])/(a[2]-a[0]),0) for i in range(3)],1);R=[I(a,r) if r is not None else None for a,r in L];R[1]=R[0]*.5+R[2]*.5+in_*8.
    R=[np.stack([np.convolve(np.pad(q[:,i],3,mode='reflect',reflect_type='odd'),np.ones(7)/7,'valid') for i in range(3)],1) for q in R];g=nach(grid(np.stack(R)),(.5,.8,.1));V,T_,N=duenn(g.V,g.T,None,.35,32.);q=V[T_];m=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9;T_=T_[(m@unit([.5,.8,.1])>.02)&(np.einsum('ij,ikj->ik',m,N[T_]).min(1)>.2)]
    p=P((Geo(V,T_,None,N[T_]),'schwarz',None));v,t_,m=duenn(V-N*2.,T_[:,::-1],-N,1.2,60.);p.add(Geo(v,t_,None,m[t_]),'plastik')
    for l in schleifen(_rand(T_)):l=np.array(l);q=streif([V[l]-N[l]*2.,V[l]]);p.add(q,'schwarz');q=q.flip();Q=q.V[q.T];m=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);m/=np.linalg.norm(m,axis=1,keepdims=True)+1e-9;p.add(Geo((Q+m[:,None]*.06).reshape(-1,3),np.arange(3*len(Q)).reshape(-1,3)),'schwarz')
    e=o[2:-2]+h[2:-2]*2.6-n[2:-2]*.6;p.add(sweep(e,rrect(1.2,3.6,.4,45),up=(.3,.9,.1)),'schwarz');e=u[2:-2]-h[2:-2]*1.6-n[2:-2]*1.;p.add(sweep(e,rrect(1.2,3.2,.4,45),up=(.3,.9,.1)),'schwarz')      # Fassung um den Leuchtstab
    return p
# ================================================================ Spiegel (rechts): flacher Fuss mit zwei Schrauben auf der Nase, duenner Arm, Gehaeuse innen tief, aussen flach
SPG=V3([(235,1037),(247,1083),(259,1102),(369,1103.5),(371,1091.5),(343,1043.6),(327.5,1026.6),(312.5,1021.4),(243,1026.)])
SPD=V3([113,641,965.])
def _oval(C,A,B,n=20,e=1.):
    """Rohr mit ovalem Querschnitt: Bahn C, halbe Breite A (waagrecht), halbe Hoehe B"""
    C=V3(C);t=np.gradient(C,axis=0);t/=np.linalg.norm(t,axis=1)[:,None];h=np.cross(t,[0,0,1.]);h/=np.linalg.norm(h,axis=1)[:,None];v=np.cross(h,t);w=np.arange(n)*2*math.pi/n;c,s_=np.cos(w),np.sin(w);c=np.sign(c)*np.abs(c)**e;s_=np.sign(s_)*np.abs(s_)**e
    return grid(C[:,None]+np.asarray(A)[:,None,None]*c[None,:,None]*h[:,None]+np.asarray(B)[:,None,None]*s_[None,:,None]*v[:,None],False,True)
def spiegel():
    y0=lambda z:589+(z-1015)*.172;n=56;o=resample(ccw(fillet(SPG,[9,20,14,8,8,46,20,14,9],12,True)),n,True);A,B=V3([258,1047.]),V3([350,1093.5]);d=B-A;u=np.clip((o-A)@d/(d@d),0,1);u=np.convolve(np.r_[u[-4:],u,u[:4]],np.ones(9)/9,'valid');q=A+d*u[:,None];Dq=74-56*u;p=P();R=[]
    v=lambda x,f:np.c_[x[:,0],y0(x[:,1])+f,x[:,1]];c0=o.mean(0)
    for k,f in((1.,0.),(1.014,1.6),(1.016,5.),(1.006,8.5)):R.append(v(c0+(o-c0)*k,f))
    x,z=o[:,0],o[:,1];zu=1044+(x-245)*.40;unten=np.clip((zu-z)/14+.35,0,1);ex=1.6+2.9*np.clip((365-x)/85,0,1)+12*unten*np.clip((350-x)/45,.05,1);ex=np.convolve(np.r_[ex[-6:],ex,ex[:6]],np.ones(13)/13,'valid')      # unten steile Wand, oben schraeges Dach
    for k in(.99,.965,.925,.86,.76,.62,.44,.25,.08):R.append(v(q+(o-q)*k,8.5+(Dq-8.5)*np.minimum(1-(k*k+.02*(1-k))**(ex/2),1.)))
    p.add(aussen(grid(np.stack(R),False,True),(295,600,1065)),'plastik');k=np.arange(n);z=R[-1];h=n//2;g=Geo(z,[[i,(i+1)%n,(-i)%n] for i in range(1,h)]+[[(i+1)%n,(-i-1)%n,(-i)%n] for i in range(1,h-1)]);p.add(nach(g,(0,1,0)),'plastik')
    i1,i2=inset(o,2.),inset(o,2.9);ein=lambda q,d:np.c_[q[:,0],y0(q[:,1])+d,q[:,1]];g=grid(np.stack([ein(o,0),ein(i1,-.6),ein(i2,1.4)]),False,True);p.add(nach(g,(0,-1,.1)),'plastik')
    c=cap(i2,0.);V=np.c_[c.V[:,0],y0(c.V[:,1])+1.4,c.V[:,1]];p.add(nach(Geo(V,c.T),(0,-1,.1)),'spiegel')
    C=[(288,604,1061),(277,634,1055.5),(266,643,1050),(250,650,1043),(236,655.5,1036.5),(227,660,1032.5),(226,660,1032),(224.6,660,1031.2),(223.8,660,1030.8),(214,659.4,1026),(205,658.4,1021.5),(197,658,1017.5),(186,658,1012),(172,658.6,1005),(155,659.6,997),(140,660.4,990),(127,661.2,984.4),(116,661.6,980)]
    p.add(_oval(C,[9,19.5,20.,17.5,16,14.,12.7,12.7,13.6,12,10.4,9.4,9.2,9.6,10.4,11.4,12.,12.2],[9,20.,21.,18.5,17,14.,12.7,12.7,13.6,10,6.6,4.6,4.2,4.4,4.9,5.4,5.8,5.6],16,.92),'plastik')
    return p+spiegelfuss()
def spiegelfuss():
    a,b=V3([128,625,980]),V3([93,660,957]);oa,na=auf('kanzel',a);ob,nb=auf('kanzel',b);n=unit(na+nb);e=unit(ob-oa);e=unit(e-n*(e@n));M=np.stack([e,np.cross(n,e),n],1);mi=(oa+ob)/2;L=np.linalg.norm(ob-oa)/2+13;p=P();o=ccw(resample(rrect(2*L,31,15.4),40,True))
    ring=lambda s,h:np.c_[o*[1-(1-s)*31/(2*L)*1.6,s],np.full(len(o),h)]
    p.add(aussen(grid(np.stack([ring(.02,-15.5),ring(1.05,-15),ring(1.05,2.),ring(1.03,3.),ring(.98,3.)]),False,True),(0,0,-30)).xf(M,mi),'gummi');R=[ring(*q) for q in((1.,1.5),(1.,7.),(.985,9.),(.93,11.),(.84,12.2),(.7,12.6))];p.add(aussen(grid(np.stack(R),False,True),(0,0,-30)).xf(M,mi),'plastik');p.add(cap(R[-1][:,:2],12.6).xf(M,mi),'plastik')
    for q in(-1,1):c=mi+e*q*(L-14.5);p.add(lathe([(7.6,11.8),(7.6,12.9),(6.4,13.3),(5.,13.3),(5.,10)],14,.3).xf(M,c),'plastik');p+=schr(5,c+n*9.6,n,8.2,k=3.6,washer=False)
    N=unit([-.62,.2,.76]);O=V3([115.,661.5,979.]);q0=M.T@(O-N*13-mi);k_=26;u=np.arange(k_)*2*math.pi/k_;S_=[]        # Drehachse N: oben Auge und Deckel des Arms, unten versenkte Schraube; Sockel waechst aus der Platte in das Drehlager
    for t,rx,ry,ex in((0,28,14.9,.9),(.25,26,14.9,.9),(.5,23,14.8,.93),(.75,19.4,14.6,1.),(.93,16.,13.6,1.),(1.05,12.4,10.8,1.),(1.1,8.,7.,1.),(1.11,.4,.3,1.)):
        c=np.array([q0[0]*(.2+.8*min(t,1.)**1.2),q0[1]*(.2+.8*min(t,1.)),8+(q0[2]-8)*t]);x,y=np.cos(u),np.sin(u);S_.append(np.stack([c[0]+rx*np.sign(x)*np.abs(x)**ex,c[1]+ry*np.sign(y)*np.abs(y)**ex,np.full(k_,c[2])],1))
    p.add(aussen(grid(np.stack(S_),False,True),q0*[.6,.6,.5]).xf(M,mi),'plastik')
    p.add(lathe([(0,-7),(11.6,-7),(13.3,-5.6),(13.3,4.),(12.2,5.6),(11.2,5.6),(11.2,4.6),(10.4,4.6),(10.4,6.4),(9.4,7.2),(0,7.4)],30,.35).xf(aim(N),O),'plastik')      # Gelenkauge des Arms mit Deckel
    p.add(lathe([(0,7.8),(12.4,7.8),(13.2,8.8),(13.2,22.8),(12.2,24.),(11.,24.),(11.,22.4),(9.8,22.4),(9.8,23.4),(4.4,23.4),(3.6,20.8),(0,20.8)],30,.35).xf(aim(-N),O),'plastik');return p      # Drehlager mit versenkter Schraube
# ================================================================ Blinker vorn (rechts, links gespiegelt): grauer Tropfen nach hinten, klares Glas nach vorn, schwarzer Gummistiel
def blinker():
    n=24;w=np.arange(n)*2*math.pi/n;S_=[(358.6,297,2.5,2.2),(361,296,9,5.),(367,295,17,9.6),(377,294.5,24.5,14.4),(390,294.5,30,18.4),(400,295,32.6,20.3),(404,295,32.6,20.5),(404,295,31.8,19.8),(405.5,295,32.2,20.2),(413,294.5,31.4,19.4),(420,293.5,27.8,16.8),(426,292.5,20.5,12),(429.6,292,10.5,6),(430.6,291.7,1.5,1.)]
    def ring(y,cx,a,b):c,s=np.cos(w),np.sin(w);r=np.where(c>0,1.18,.86);return np.stack([cx+a*np.sign(c)*np.abs(c)**(.86 if a>9 else 1),np.full(n,float(y)),558+b*np.sign(s)*np.abs(s)**r],1)
    Q=[ring(*s) for s in S_];p=P();p.add(aussen(grid(np.stack(Q[:7]),False,True),(294,395,558)),'plastik');p.add(aussen(grid(np.stack(Q[7:]),False,True),(294,395,558)),'glas')
    R=[ring(404,295,32.6,20.5),ring(405.6,295,31.6,19.6),ring(406,295,31.,19.),ring(414.5,294.6,29.8,18.2),ring(414.2,294.6,28.4,17.),ring(401,294.8,23.5,13.4),ring(394.5,294.5,14.,8.4),ring(393.,294.5,7.,5.4)];k=lambda q:nach(grid(np.stack(q),False,True),(0,1,0));p.add(k(R[:3]),'plastik');p.add(aussen(grid(np.stack(R[2:4]),False,True),(294,395,558)),'alu');p.add(k(R[3:]),'alu')      # Fassung und Spiegelschale
    p.add(rev([(6.9,391.5),(6.9,401),(5.8,405.5),(3.2,408),(0,408.8)],14).xf(aim((0,1,0)),(294.5,0,558)),'blinker')                                                          # orange Lampe hinter klarem Glas
    p.add(sweep(V3([(208,401,556),(222,401,556.5),(240,402,557.3),(262,403,558),(270,403,558)]),superell(12.4,11.,2.6,18),up=(0,0,1),scale=np.array([1.22,1.12,1.,1.,1.])),'plastik');return p
# ================================================================ Schutzblech vorn: Kuppel ueber dem Reifen, vorn flacher Schnabel mit Knick am Scheitel, vor den Rohren zwei kantige Blaetter, hinten Seitenlappen zum Sattel (glaenzend schwarz)
def _bx(y,z):return 126.-.33*(y-np.interp(z,[349,370,419,479,522,548],[667,666,637,606,590,587]))   # Blatt: hinten senkrecht, nach vorn einwaerts
SB=dict(m0=(0,823,569.5),m1=(0,697,617),m2=(0,640,613.5),m3=(0,570,600),m4=(0,520,580),m5=(0,452,536),m6=(0,401.5,478),m7=(0,368.5,407),
    c0=(32,797,570),c1=(44,697,612.5),c2=(45,640,608.5),c3=(46,570,592.5),c4=(46,516,574),c5=(46,446,528),c6=(39,399,470),c7=(26,370,409.5),
    s0=(60,770,570.6),s1=(61.5,697,593.5),s2=(62.5,642,598),k1=(63,600,590),s3=(64,558,581),s4=(62.5,503,551),s5=(61.5,437,494),s6=(54,393,450),s7=(43,374.5,414.5),
    e1=(66,695,562.5),kn=(71,619,574.5),km=(84.5,641,561),a=(83,668,547),k2=(106,648,531.5),k3=(127,587,548),kc=(99,573,567.5),
    g0=(66,562,508),g1=(66.5,558,450),g2=(67.5,538,414),g3=(67,520,438),e5=(66,488,458),e6=(65,446,461),e7=(58,404,441),
    i0=(87.5,667,527),i1=(94,681.5,471),i2=(99,695.5,427),iu=(116.5,689.5,350))
SB.update({n:(_bx(y,z),y,z) for n,(y,z) in dict(f1=(676,474),f2=(696,421),fu=(686,348),r1=(589,522),r2=(606,479),r3=(637,419),r4=(666,370)).items()})
@functools.lru_cache(None)
def _schutz():
    k=Haut(SB,r=3.,sym=True,weg=(0,600,430),glatt=.06,h=13.,eck=2.4,lang=60.)
    for q in('m0 c0 c1 m1','c0 s0 s1 c1','s0 e1 s1','m1 c1 c2 m2','c1 s1 s2 c2','s1 e1 a km s2','s2 km kn k1','m2 c2 c3 m3','c2 s2 k1 s3 c3','k1 kn km a k2 k3 kc s3','m3 c3 c4 m4','c3 s3 s4 c4','m4 c4 c5 m5','c4 s4 s5 c5','m5 c5 c6 m6','c5 s5 s6 c6','m6 c6 c7 m7','c6 s6 s7 c7',
        's3 g0 e5 s4','g0 g1 g2 g3 e5','s4 e5 e6 s5','s5 e6 e7 s6','s6 e7 s7','k2 k3 r1 r2 f1','f1 r2 r3 f2','f2 r3 r4 fu','a k2 f1 i1 i0','f1 f2 i2 i1','f2 fu iu i2'):k.f(q)
    k.kante('m1 c1',5.).kante('c1 s1',5.).kante('s0 s1 s2 k1',2.6).kante('s4 s5 s6 s7',3.).kante('k1 kn km a',2.4).kante('a k2 k3',2.2).kante('k2 f1 f2 fu',2.);k.rund('m0 c0 m7 c7 g0 e5 e6 e7 g3 r1 r2 r3 r4 kc i1 e1').ecke('g2 g1',7.).ecke('fu iu',3.).ecke('s0',4.);k.gewicht('e1 kn c1 c2 c3 s3',.4);k.spar=3.7;return k
def schutzblech():
    p=schale(_schutz(),'schwarz',innen='plastik',umbug=6.,t=2.4,rand=.8)
    for q in(MA.PUNKTE['kotfl_schraube_o'],MA.PUNKTE['kotfl_schraube_u']):
        y,z=q[1],q[2];n=unit([1,.3265,.199]);o=V3([_bx(y,z),y,z])
        for M,w in((np.eye(3),1),(np.diag([-1.,1,1]),-1)):
            v=P();v+=schr(6,o+n*1.4,n,12.5,k=3.6,m='stahl');v.add(rev([(11.6,-1),(11.6,.9),(10.4,1.5),(6,1.5)],24).xf(aim(n),o),'schwarz');p+=v if w>0 else v.mir()
    return p+schutzblechschrift()
def schutzblechschrift():
    """YAMAHA auf dem Schnabel: Buchstaben als duenne Flaeche, von vorn auf die Haut gelegt"""
    import moped_r125_tex as X
    z=zellen(X.yamaha(),np.linspace(-46,46,20),np.linspace(560,605,8));V,N,T,*_=_schutz().netz();t=T[(V[T][...,1].min(1)>690)&(N[T][...,1].mean(1)>.1)];A=V[t];a,b,c=A[:,0],A[:,1],A[:,2];O=[]
    d=(b[:,0]-a[:,0])*(c[:,2]-a[:,2])-(c[:,0]-a[:,0])*(b[:,2]-a[:,2]);d=np.where(np.abs(d)<1e-9,1e-9,d)
    for x,h in z.V[:,:2]-[0,3.6]:
        u=((x-a[:,0])*(c[:,2]-a[:,2])-(c[:,0]-a[:,0])*(h-a[:,2]))/d;v=((b[:,0]-a[:,0])*(h-a[:,2])-(x-a[:,0])*(b[:,2]-a[:,2]))/d;m=np.minimum(np.minimum(u,v),1-u-v);i=int(np.argmax(m));y=a[i,1]+u[i]*(b[i,1]-a[i,1])+v[i]*(c[i,1]-a[i,1]);O.append((x,y+.5,h+.35))
    return P((nach(Geo(V3(O),z.T),(0,.5,.8)),'dekorw',None))
def _silber(n,q):
    """silberner Linsenkopf in runder Mulde: dunkler Grund, schmaler blauer Rand"""
    p=P();o,a=auf(n,q);M=aim(a);p.add(lathe([(14.2,-1.),(13.2,.7),(11.8,.75),(10.4,-.6)],26,.0).xf(M,o),'lack',dict(uv2=leer));p.add(lathe([(11.2,-1.),(11.1,.35),(6.,.35)],22,.0).xf(M,o),'schwarz')
    p.add(lathe([(0,1.4),(2.7,1.4),(3.,3.7),(4.4,3.9),(6.6,2.8),(7.4,1.),(7.4,-1.)][::-1],20,.0).xf(M,o),'schraube');p.add(lathe([(2.8,1.6),(0,1.6)],6,.0).xf(M,o),'bruenier');return p
def verkleidungsschrauben():
    """je Seite zwei auf der Klinge/Flanke und eine unten am Bug (links hoeher als rechts)"""
    return (_silber('flanke',(172,-62,505))+_silber('flanke',(208,10,508.6))).both()+_silber('bug',(155,2,251.5))+_silber('bug_l',(161,3,289.5)).mir()
# ================================================================ schwarze Innenwand: schließt den Spalt zwischen Flanke und Kühler und liegt dunkel hinter dem Fenster
@functools.lru_cache(None)
def _netz(links):
    g=[q[0] for f in((flanke,bug_l) if links else (flanke,bug)) for q in f().it if q[1]=='lack'];return np.concatenate([a.V[a.T] for a in g])
def _x_haut(links,y,z):
    """innerste Lage der Verkleidung (x) am Punkt y, z oder None"""
    D=_netz(links);a,b,c=D[:,0],D[:,1],D[:,2];d=(b[:,1]-a[:,1])*(c[:,2]-a[:,2])-(c[:,1]-a[:,1])*(b[:,2]-a[:,2]);d=np.where(np.abs(d)<1e-9,1e-9,d);u=((y-a[:,1])*(c[:,2]-a[:,2])-(c[:,1]-a[:,1])*(z-a[:,2]))/d;v=((b[:,1]-a[:,1])*(z-a[:,2])-(y-a[:,1])*(b[:,2]-a[:,2]))/d;m=(u>=-1e-6)&(v>=-1e-6)&(u+v<=1+1e-6)
    return float((a[:,0]+u*(b[:,0]-a[:,0])+v*(c[:,0]-a[:,0]))[m].min()) if m.any() else None
def innenwand(links=False):
    K=V3(MA.LINIEN['flanke_vorderkante'] if hasattr(MA,'LINIEN') else MA.flanke_vorderkante,float);K=K[np.argsort(K[:,2])];Z=[232,250,285,320,355,390,425,455,485,520,560,600,640,668,684,698];Q=[]
    for z in Z:
        xe=np.interp(z,K[:,2],K[:,0]);ye=np.interp(z,K[:,2],K[:,1]);R=[]
        for y in(ye-7,ye-16,(ye+344)/2,346.) if ye>375 else (ye-7,ye-12,ye-17,ye-22):
            h=_x_haut(links,y,z);R.append((min(h-3.5 if h else xe-6,xe+22),y,z))
        x=R[-1][0];y=R[-1][1];w=np.clip((z-430)/50,0,1);xi=100+16*w;R.append((max(x-9,xi+4),y-6,z))
        for s in(.5,1.):R.append((x+(xi-x)*s if x>xi else xi,y-8-4*s,z))
        for yb in(250,150,40,-40):R.append((97. if z<430 else 97+19*w,yb if z<430 else yb+(335-yb)*w*.0,z))
        Q.append([(min(x,(lambda h:h-4 if h else 999)(_x_haut(links,y,z))),y,z) for x,y,z in R])
    Q=V3(Q,float);n=len(Z)
    g=grid(Q);v=g.V[g.T];N=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);g=g if (N[:,0]+N[:,1]).sum()>0 else g.flip();from moped_r125_hflaeche import normalen;return P((g,'plastik',None),(Geo(g.V-normalen(g.V,g.T)*1.2,g.T[:,::-1]),'plastik',None))
# ================================================================ Schnittstelle
def knoten(B):
    nd=B.node
    nd('scheibe__stock','frame',scheibe,(0,640,975));nd('spiegel__stock','frame',lambda:spiegel().both(),SPD*[0,1,1]);nd('tacho__stock','frame',anzeige,TO,TM);nd('lenker__stock','steer',lenker,ST,FR)
    for q,s in(('l',-1),('r',1)):
        nd('blinker__stock__v'+q,'frame',lambda s=s:blinker() if s>0 else blinker().mir(),V3([s*223,401,557]))
        ax=GR if s>0 else -(GR*M1);d=unit(np.cross([0,0,1],ax));H=np.stack([ax,d,np.cross(ax,d)],1);pos=HAND if s>0 else HAND*M1
        for m in('ik_hand_','anb_griff_'):B.N.append(Node(m+q,'steer',pos,H))                 # Haende und Griffe stehen in derselben Lage, sonst rutscht der Griff im Spiel vom Rohr
        nd('griffe__stock__'+q,'steer',lambda s=s:griff().xf(MR,GI) if s>0 else griff().xf(MR,GI).mir(),pos,H)
RAHMEN={'kanzel':lambda:kanzelteil()+scheibenschrauben(),'lampe':lambda:lampenhaus()+linse()+kinn(),'tagfahrlicht':lambda:(lichtschacht()+tagfahrlicht()).both(),'flanke':lambda:flanke().both(),'bug':lambda:bug()+bug_l().mir(),'innenblende':lambda:(innenblende()+deckel()).both()+anzeigehalter(),'schrauben_v':verkleidungsschrauben,'innenwand':lambda:innenwand()+innenwand(True).mir()}
LENKER={'bruecke_oben':bruecke,'zuege':zuege}
GABEL={'schutzblech':schutzblech}
MARKEN={'light_head':('frame',tuple(LI+[0,12,0]),(0,1,-.06)),'speedo':('frame',tuple(TO+TN*.5),tuple(-TN),tuple(TU)),'anb_tacho':('frame',tuple(TO+TN*.5),tuple(-TN),tuple(TU))}
