#!/usr/bin/env python3
"""Zubehoer fuer Jetforce und Ninja, Teil 3: Griffe, Hebel, Spiegel, Heck, Licht, Schutz, Verkleidung, Sitz, Gabel (Ninja auch Raeder, Bremsen, Auspuff)"""
from teile_zub_allg import *
from teile_zub_jet import Birne,topf,auslass,nietring,halter,klemme,topfhalter,weg,AW,SCHN,PROF,anlauf,Bahn,rohrb,schelle
JN=['jet','ninja'];ALU=['#c9ccd0',1.,.24];ROT=['#b01216',.75,.28];BLAU=['#1445b8',.75,.28];GOLD=['#c79a3c',.85,.28];SCHW=['#141416',.5,.32];ORANGE=['#e0600a',.7,.3];GRUEN=['#3fa81c',.6,.3]
XZ=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)                                 # Umriss (x,z), Dicke nach hinten
# ---------------------------------------------------------------- Griffe und Hebel
@teil('griffe','jt_gri_domino','jet',farbe=['#c4141a',0.,.6])
def _(B):griffe(B,'zwei')
@teil('griffe','jt_gri_progrip',JN,farbe=['#1c56c8',0.,.5])
def _(B):griffe(B,'renn')
@teil('griffe','jt_gri_enden',JN+['beta'],farbe=ALU)
def _(B):griffe(B,'rille','rille')
@teil('griffe','ri_gri_gewicht','ninja',farbe=ROT)
def _(B):griffe(B,'rille','ring')
@teil('armaturen','jt_arm_cnc','jet',farbe=ROT)
def _(B):hebel(B,.84,blatt='rot',wurzel='schwarz',rad='gefraest')
@teil('armaturen','ni_heb_klapp','ninja',farbe=ROT)
def _(B):hebel(B,.95,blatt='schwarz',wurzel='schwarz',rad='rot')
@teil('armaturen','ni_heb_farbe','ninja',farbe=GOLD)
def _(B):hebel(B,.78,blatt='rot',wurzel='rot',rad='schwarz')
# ---------------------------------------------------------------- Spiegel
F11=[(-66,-4),(-52,30),(30,37),(74,20),(80,2),(62,-26),(-30,-33)]
@teil('spiegel','jt_spi_f11',['jet','beta'])
def _(B):spiegel_paar(B,fillet(F11,[7,6,9,6,6,10,9],22,True),[(0,0,0),(14,8,46),(52,10,92)],(104,-4,118))
@teil('spiegel','jt_spi_carbon','jet')
def _(B):spiegel_paar(B,fillet(F11,[7,6,9,6,6,10,9],22,True),[(0,0,0),(14,8,46),(52,10,92)],(104,-4,118),'carbon')
@teil('spiegel','jt_spi_neon','jet',farbe=['#ff5a00',0.,.38])
def _(B):spiegel_paar(B,fillet([(-58,-20),(-62,16),(-20,34),(46,30),(66,2),(40,-30),(-24,-34)],[16,18,26,20,16,20,22],14,True),[(0,0,0),(12,6,50),(46,8,96)],(98,-4,120),'rot','rot')
@teil('spiegel','jt_spi_enden',JN,farbe=ALU)
def _(B):spiegel_enden(B,39.,'rot')
# ---------------------------------------------------------------- Schildhalter
def ken_flach(B,ort,neig,befestigung,licht=False,breit=112,hoch=138,carbon=False):
    """Halter mit einem Arm vom Unterboden des Hecks zum Tragblech (Schrauben von hinten, sonst stechen sie durch das Schild)"""
    M=schild_marken(B,ort,neig,tiefer=35.);o=V3(ort,float);p=schildtraeger(breit,hoch,m='carbon' if carbon else 'schwarz').xf(M,o+M@V3([0,3.5,0]))
    ob=o+M@V3([0,5,hoch/2-6]);p.add(band([ob+M@V3([0,1.5,-34]),ob+M@V3([0,1.5,0]),V3(befestigung,float)],34,2.6,(1,0,0),9),'schwarz')
    for x in(-10,10):p+=bolt(5,typ='inbus').xf(aim(M[:,1]),ob+M@V3([x,2.8,-14]));p+=bolt(6).xf(aim((0,0,-1)),V3(befestigung,float)+V3([x,6,-2]))
    l=max(hoch/2+9,76.);kennleuchte(p,M,o+M@V3([0,-12,l]),66 if licht else 50);p.add(band([o+M@V3([0,5,hoch/2-4]),o+M@V3([0,5,max(hoch/2-3,l-10)]),o+M@V3([0,-8,l+1])],20,2,(1,0,0),4),'schwarz');return p      # Leuchte ueber der Oberkante beider Schilder (65 mm)
@teil('kennzeichen','jt_ken_univ',['jet','beta'])
def _(B):o,b=((0,-826,676),(0,-768,778)) if B.bike=='jet' else ((0, -950, 836),(0, -868, 923));B.an('frame',ken_flach(B,o,20 if B.bike=='jet' else 24,b,breit=120,hoch=150))
@teil('kennzeichen','jt_ken_lampe',['jet','beta'])
def _(B):o,b,w=((0,-826,676),(0,-768,778),20) if B.bike=='jet' else ((0,-950,836),(0,-868,923),24);B.an('frame',ken_flach(B,o,w,b,True,116,144,carbon=True))
@teil('kennzeichen','jt_ken_kurz','jet')
def _(B):B.an('frame',ken_flach(B,(0,-848,700),42,(0,-790,785),breit=98,hoch=112))
@teil('kennzeichen','ni_ken_kurz','ninja')
def _(B):
    """schlanker Arm unter dem Heck, V-foermiger Halter, kleine LED-Leuchte"""
    o=V3([0,-806,798.]);M=schild_marken(B,o,38);p=P();A=V3([0,-672,838.]);z=o+M@V3([0,4,34.]);l=unit(z-A);n=np.cross((-1.,0,0),l)
    p.add(ext(ccw(fillet([(-34,0),(34,0),(26,52),(15,109),(-15,109),(-26,52)],[5,5,12,5,5,12],20,True)),-1.6,1.6,.6,[ccw(fillet([(-14,18),(14,18),(8,92),(-8,92)],5,20,True))],k=1).xf(np.stack([(-1,0,0),l,n],1),A),'schwarz')
    v=fillet([(-46,46),(-30,52),(0,30),(30,52),(46,46),(46,34),(16,6),(16,-52),(-16,-52),(-16,6),(-46,34)],[4,6,14,6,4,6,10,4,4,10,6],20,True);p.add(ext(ccw(v),0,3,.7,[circle(3,10,(x,42)) for x in(-37,37)]+[rr(6,30,2.8,(0,-24))],k=1).xf(XZ).xf(M,o+M@V3([0,4,0])),'schwarz')
    for x in(-20,20):p+=bolt(6,typ='inbus').xf(aim(n),A+l*9+V3([x,0,0])+n*1.6)
    kennleuchte(p,M,o+M@V3([0,-12,74]),48);p.add(band([o+M@V3([0,5,30]),o+M@V3([0,5,66]),o+M@V3([0,-8,74])],16,2,(1,0,0),5),'schwarz');B.an('frame',p)
@teil('kennzeichen','er_ken_schnell',['ninja','beta'])
def _(B):
    """Schnellwechsler: Grundplatte mit zwei Raendelbolzen, Schild klickt auf"""
    o,be,*rest=dict(ninja=([0,-812,782.],(0,-700,846)),eride=((0, -880, 770),(0, -812, 868),24),beta=((0, -950, 836),(0, -868, 923),24))[B.bike];w0=(rest or [34])[0];o=V3(o);p=ken_flach(B,o,w0,be,breit=104,hoch=118);w=rad(w0);M=dirR((0,math.cos(w),-math.sin(w)),(0,math.sin(w),math.cos(w)))
    for x in(-34,34):p.add(rev([(0,0),(8,0),(8.6,1),(8.6,9),(8,10),(0,10)],16).xf(aim(M[:,1]),o+M@V3([x,6,34])),'gefraest');p.add(rev([(0,0),(5,0),(5,5),(0,5)],14).xf(aim(M[:,1]),o+M@V3([x,16,34])),'stahl')
    B.an('frame',p)
# ---------------------------------------------------------------- Blinker, Licht
@teil('blinker','er_bli_mini','ninja')
def _(B):
    for q,sg in(('l',-1),('r',1)):
        blinker_an(B,'__v'+q,(sg*172,492,649),(sg,.0,0),1);blinker_an(B,'__h'+q,(sg*66,-676,856),(sg,-.2,0),-1)
@teil('blinker','bli_mini','ninja',bau='jn')
def _(B):
    """Mini-Blinker: kurzer Gummistiel, schwarzes Gehaeuse wie eine kleine Patrone, davor eine gewoelbte gelbe Linse (24 mm)"""
    for q,sg in(('l',-1),('r',1)):
        for n,ort,vorn in(('__v'+q,(sg*172,492,649),1.),('__h'+q,(sg*66,-676,856),-1.)):
            x=V3([sg,0,0.]) if vorn>0 else unit(V3([sg,-.2,0]));y=V3([0,vorn,0.]);y=unit(y-x*(x@y));p=P();o=V3(ort,float)
            p.add(rev([(7.2,-3),(7.2,2),(5.4,5),(4.4,9),(4.4,20)],18).xf(aim(x),o),'gummi');c=o+x*29
            p.add(rev([(0,-20),(3.4,-19.2),(7.6,-14.5),(10.6,-7),(12,1),(12,6),(11,6.6),(10.4,6.6)],28).xf(aim(y),c),'schwarz');p.add(rev([(10.6,5),(10.2,7.6),(8,10),(4.4,11.4),(0,11.9)],28).xf(aim(y),c),'blinker')
            B.an('frame',p,n)
@teil('blinker','jt_bli_enden','jet',mit=['blinker__stock__vr','blinker__stock__vl'])
def _(B):
    for s,sg in(('l',-1),('r',1)):
        a,d,L=griff_achse(B,s);p=P((rev([(0,0),(14.5,0),(15.6,1),(15.6,7),(14.6,8)],36),'schwarz',None),(rev([(14.4,8),(14.4,21),(12.6,25.5),(8,28),(0,28.6)],36),'blinker',None))
        for i in range(8):w=i*math.pi/4;p.add(ext(rrect(2.4,14,1),14.0,15.6,.4,k=1).xf(np.stack([(-math.sin(w),math.cos(w),0),(0,0,1),(math.cos(w),math.sin(w),0)],1),(0,0,15)),'schwarz')
        B.an('steer',p.xf(aim(d,(0,0,1)),a+d*(L+5.2)),'__v'+s)
@teil('tacho','jt_tac_temp','jet',mit=['tacho__stock'])
def _(B):
    """runde Zusatzanzeige fuer die Wassertemperatur in einem Alugehaeuse, rechts neben den Instrumenten (links sitzt der Handyhalter)"""
    n=unit(V3([0,-.82,.57]));o=V3([112,178,1092.]);M=aim(n);p=P((rev([(0,-20),(19,-20),(22,-17),(24.5,-4),(26,0),(26,5),(24.6,6.2),(22.6,6.2),(22.6,4)],44).xf(M,o),'schwarz',None),(rev([(26.1,-1),(26.9,0),(26.9,4),(26.1,5)],44).xf(M,o),'gefraest',None));p.add(rev([(22.6,3.4),(0,3.4)],30).xf(M,o),'plastik')
    r=V3([1.,0,0]);u=np.cross(n,r)
    for i in range(9):
        w=rad(215-i*31.25);q=unit(r*math.cos(w)+u*math.sin(w));p.add(ext(rrect(1.6,5.5,.5),0,.5,.1,k=1).xf(np.stack([np.cross(q,n),q,n],1),o+n*3.6+q*17.5),'rot' if i>6 else 'dekorw')
    w=rad(110);q=r*math.cos(w)+u*math.sin(w);p.add(ext([(-1.6,-4),(1.6,-4),(.5,15),(-.5,15)],0,1,.2,k=1).xf(np.stack([np.cross(q,n),q,n],1),o+n*4.2),'zeiger');p.add(rev([(0,0),(3.4,0),(3.4,2),(0,2.4)],16).xf(M,o+n*4.2),'schwarz')
    p.add(text_geo('H2O',FB,5.5,.3,.3,0,True,seg=3).xf(np.stack([r,u,n],1),o+n*3.7-u*9),'dekorw');p.add(rev([(22.7,5.6),(0,5.6)],30).xf(M,o),'glas');p.add(tube([o-n*18,o-n*30+V3([10,18,-14])],7,14),'schwarz');B.an('steer',p)
# ---------------------------------------------------------------- Spoiler am Heck der Jetforce
def fluegel(b,t,d,zug=0.,k=0.,n=26,ny=9):
    """Tragflaeche: Spannweite b, Tiefe t, Dicke d; zug = Enden nach vorn, k = Mitte hoeher. Lokal x quer, y vorn, z oben"""
    X=np.linspace(-1,1,n);s=np.r_[np.linspace(1,0,ny)**1.4,np.linspace(0,1,ny)[1:-1]**1.4];o=np.r_[np.ones(ny),-np.ones(ny-2)];Q=[]
    for x in X:
        e=1-abs(x)**5*.55;Q.append(np.stack([np.full(len(s),x*b/2),(.5-s)*t*e+abs(x)**2.4*zug,o*np.sqrt(np.clip(s,0,1))*(1-s)*d*1.3*e+k*(1-abs(x)**2.2)+s*d*.35],1))
    return aussen(loft(np.stack(Q),True,(True,True)))
@teil('spoiler','jt_spo_heck','jet')
def _(B):
    """Spoiler vom Sondermodell: breite Tragflaeche in Wagenfarbe auf zwei Stegen ueber dem Haltegriff"""
    p=P((fluegel(292,118,26,34,10.).xf(rotm((1,0,0),7),(0,-850,985)),'lack',None))
    for sg in(-1,1):
        o=fillet([(-46,-62),(20,-62),(30,2),(-34,6)],[6,10,3,3],24,True);p.add(ext(ccw(o),-4,4,1.6,k=2).xf(YZ,(sg*62,-838,978)),'lack2');p+=bolt(6,typ='inbus').xf(aim((sg,0,0)),(sg*66,-846,926))
    x=np.linspace(-.52,.52,15);c=np.stack([x*146,-59*(1-np.abs(x)**5*.55)+np.abs(x)**2.4*34+1.,10*(1-np.abs(x)**2.2)+9.1],1)@rotm((1,0,0),7).T+V3([0,-850,985]);p.add(tube(c,2.4,10),'licht_hinten');B.an('frame',p)   # Leuchtstreifen auf der Hinterkante
@teil('spoiler','jt_gep_spoiler','jet')
def _(B):
    """kleiner schwarzer Fluegel mit Endscheiben"""
    p=P((fluegel(230,72,17).xf(rotm((1,0,0),10),(0,-858,966)),'schwarz',None))
    for sg in(-1,1):
        p.add(ext(ccw(fillet([(-52,-16),(40,-20),(44,8),(-30,34),(-54,30)],[5,8,8,10,6],24,True)),-1.6,1.6,.6,k=1).xf(YZ,(sg*112,-858,968)),'schwarz');p.add(ext(ccw(fillet([(-24,-46),(10,-46),(16,0),(-18,0)],4,20,True)),-3,3,1,k=1).xf(YZ,(sg*54,-856,964)),'schwarz');p+=bolt(5,typ='inbus').xf(aim((sg,0,0)),(sg*57,-862,926))
    B.an('frame',p)
