#!/usr/bin/env python3
"""Nachbesserung 0.2.4: Halter und Kleinteile, die an mehreren Mopeds gleich gebaut werden.
Antenne: Hier steht nur der HALTER (Flachstahl am Kotfluegel, am Heck oder ein Gummiblock) mit der Marke anb_deko__dek_antenne.
Die Antenne selbst (Fuss, Feder, schwingende Rute) kommt aus teile.glb und wird von bike_anbau.gd _deko an die Marke gesetzt; mit Koffer oder Kiste sitzt sie auf dem Deckel (Tabelle ANT dort) und der Halter faellt weg."""
from teile_zub_nin import *
Q_=lambda *a:V3(a,float)
NB=dict(bau='nb')
FUSS=5.7                                                                                  # so hoch steht der Nullpunkt der Antenne ueber der Flaeche (Gummiring 6 mm, 0,3 mm gedrueckt)
def winkel(B,knoten,y,z,tab,b=26.,t=2.6,h_=19.,neben=0.):
    """Flachstahl: zwei Schrauben an der rechten Flanke von knoten (Hoehe z; neben = Schrauben nebeneinander statt uebereinander), nach aussen gebogen, oben eine waagrechte Platte bei (x,y,z)=tab"""
    D=dreiecke(B,knoten);tr=[strahl(D,(400,y,h),(-1,0,0)) for h in(z-h_,z+h_)];U,O=[Q_(q[0],y,q[2]) for q in tr];e=unit(O-U);n=unit(Q_(e[2],0,-e[0]));n=n if n[0]>0 else -n
    s=max(max((strahl(D,(400,y+d,h),(-1,0,0))-U)@n for d in(-b/2,0,b/2) for h in(z-h_,z,z+h_) if strahl(D,(400,y+d,h),(-1,0,0)) is not None),0.);U=U+n*(s+t/2);O=O+n*(s+t/2);T=Q_(tab[0],y,tab[1]-t/2);p=P()
    p.add(band([U-e*(9 if not neben else 4),O+e*(8 if not neben else 0),T-Q_(30,0,0),T+Q_(12,0,0)],b,t,(0,1,0),7,14),'schwarz');p.add(ext(rrect(40,40,9),tab[1]-t,tab[1],.7,k=1).xf(t=Q_(tab[0],y,0)),'schwarz')
    for q in((U+e*1,O-e*1) if not neben else [(U+O)/2-e*2+Q_(0,g*neben,0) for g in(1,-1)]):p+=bolt(6).xf(aim(n),q+n*t/2);p.add(rev([(0,-s-t),(6.2,-s-t),(6.2,0),(0,0)],18).xf(aim(n),q),'gummi')
    B.an('frame',p);B.mk('anb_deko','frame',(tab[0],y,tab[1]+FUSS))
def halter_s51(B):winkel(B,'kotfluegel__stock__h',-772.,600.,(140.,664.))
def halter_star(B):winkel(B,'frame',-790.,522.,(126.,592.))
HALTER=dict(s51=halter_s51,s50=halter_s51,s51e=halter_s51,star=halter_star,habicht=halter_star,schwalbe=lambda B:winkel(B,'frame',-800.,466.,(146.,566.)),sr50=lambda B:winkel(B,'frame',-694.,589.,(152.,602.),b=38.,h_=6.,neben=10.),ninja=lambda B:winkel(B,'frame',-716.,884.,(108.,936.)))
@teil('deko','dek_antenne',list(HALTER)+['eride','beta'],**NB)
def _(B):
    b=B.bike
    if b in HALTER:return HALTER[b](B)
    p=P()
    if b=='eride':                                                                        # geschwungener Kotfluegel: Gummiblock, unten der Form nach, oben waagrecht
        y=-722.;D=dreiecke(B,'kotfluegel__stock__h');o=circle(20,40);h=np.array([strahl(D,(q[0],y+q[1],1200.),(0,0,-1))[2] for q in o]);m=h.max()+3.5
        r=[np.c_[o*f,g]+Q_(0,y,0) for f,g in((1.,h-1.5),(1.,np.full(40,m-1.)),(.95,np.full(40,m)),(.05,np.full(40,m)))];p.add(aussen(loft(np.stack(r),True,(False,True))),'gummi');B.an('kotfluegel__stock__h' if 0 else 'frame',p);B.mk('anb_deko','frame',(0,y,m+FUSS));return
    p.add(band([(54,-884,960.2),(55,-918,960.4),(60,-958,960.4),(66,-1002,959.6),(68,-1022,959.4)],24,2.6,(1,0,0),5),'schwarz');p.add(ext(rrect(40,40,9),957.2,960.8,.7,k=1).xf(t=Q_(66,-1002,0)),'schwarz')
    for y,x in((-892,54),(-912,54.6)):p+=bolt(5,typ='inbus').xf(aim((0,0,1)),(x,y,961.6))
    B.an('frame',p);B.mk('anb_deko','frame',(66,-1002,960.8+FUSS))
# ================================================================ Serienhalter fuer das Kennzeichen: eigene Modelle, damit kleines UND grosses Schild frei unter dem Ruecklicht haengen
BL_=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)                                   # flaches Blech in der Schildebene (x rechts, z oben)
@teil('kennzeichen','bt_ken_stock','beta',mit=['kennzeichen__stock__arm'])
def _(B):
    """Beta: Traegerplatte auf der langen Kunststoffzunge, vier Gummihuelsen mit Muttern, Oberkante beider Schilder 4 mm unter dem Ruecklicht"""
    D=dreiecke(B,'kennzeichen__stock__arm');o=Q_(0,-1000,862.6);M=schild_marken(B,o,8.);H=[(x,z) for x in(-28,28) for z in(34,-38)]
    f=lambda x,z:strahl(D,o+M@Q_(x,-60,z),M[:,1]);s=min((f(x,z)-o)@M[:,1] for x in(-44,-28,0,28,44) for z in range(-60,64,8) if f(x,z) is not None);o=o+M[:,1]*(s-9.);B.N[:]=[n for n in B.N if '__schild' not in n.name];M=schild_marken(B,o,8.,tiefer=35.);q=lambda x,y,z:o+M@Q_(x,y,z)
    p=schildtraeger(104,124).xf(M,q(0,3.5,0))
    for x,z in H:
        t=(f(x,z)-o)@M[:,1];p.add(rev([(4,0),(8.5,0),(8.5,t-5.6),(4,t-5.6)],20).xf(aim(M[:,1]),q(x,5.8,z)),'gummi')
    B.an('frame',p);r=P((ext(rrect(60,100,7),0,2.,.5,k=1).xf(BL_).xf(M,q(0,6.2,-80)),'schwarz',None))
    for x in(-18,18):r+=bolt(5,typ='mutter',washer=False).xf(aim(M[:,1]),q(x,8.2,-52))
    B.an('frame',r,'__nurgross')
@teil('kennzeichen','er_ken_stock','eride')
def _(B):
    """E Ride: Blecharm ab Werk, Grundplatte 9 mm tiefer, damit auch die flachen Ruecklichter frei bleiben. Der rote Rueckstrahler haengt immer unter der Unterkante des Schilds"""
    import moped_eride_heck as RH
    M=np.stack([V3([1.,0,0]),RH.KEN_V,RH.KEN_U],1);o=RH.KEN_O-RH.KEN_U*9.;q=lambda x,y,z:o+M@Q_(x,y,z);schild_marken(B,o,5.4,tiefer=35.);B.an('frame',kopie(B,'kennzeichen__stock',nur=('plastik','schraube')))
    H=[V3([(x+a,z+b) for a,b in((-9,-2.4),(9,-2.4),(11,0),(9,2.4),(-9,2.4),(-11,0))]) for x in(-32,32) for z in(-43,43)];B.an('frame',P((ext(rrect(108,128,9),0,2.5,.6,H,k=1).xf(BL_).xf(M,q(0,3.5,0)),'schwarz',None)),'__platte')
    for n,a,u in(('__nurklein',-57.,-79.),('__nurgross',-57.,-144.)):
        r=P((ext(rrect(46,a-u+4,4),0,2.5,.6,k=1).xf(BL_).xf(M,q(0,6.,(a+u)/2)),'schwarz',None));r.add(ext(rrect(72,19,5),0,5.4,1.2,k=2).xf(BL_).xf(M,q(0,1.,u)),'schwarz');r.add(ext(rrect(66,14,3.5),0,2.2,1.,k=2).xf(BL_).xf(M,q(0,-3.4,u)),'licht_hinten')
        for x in(-15,15):r+=bolt(5,typ='mutter',washer=False).xf(aim(M[:,1]),q(x,8.5,-50 if n=='__nurklein' else -52))
        B.an('frame',r,n)
@teil('kennzeichen','ni_ken_stock','ninja')
def _(B):
    """Ninja: Halter ab Werk, das Blech liegt jetzt auf vier Gummipuffern statt 8 mm frei darunter; Marken fuer beide Schilder an der hinteren Kante"""
    from moped_ninja_kleid import KZC,KZD,KZU
    B._kette('frame');R=dirR(KZD,KZU);o=KZC+KZU*21.
    for n,h in(('schild',35.),('schild_gross',0.)):B.N.append(Node(B.pre+'__'+n,'frame',o+KZU*h,R))
    p=kopie(B,'kennzeichen__stock',{'schild':None,'gefraest':None})
    for x,u in((-54,-58),(54,-58),(-42,104),(42,104)):p.add(rev([(0,.8),(8.4,.8),(9,1.6),(9,7.6),(8.4,8.4),(0,8.4)],20).xf(aim(KZD),KZC+KZU*u+V3([x,0,0])),'gummi')
    B.an('frame',p)
