"""McDonald's Heimsheim: Gebaeude (Gastraum: wz_mcd_innen.py), McDrive, Terrasse, Parkplatz, 60-m-Pylon. Lokal: x entlang Parkplatzseite (SW->NO), Front = -y."""
from wz_mcd_huelle import *
def verschluss(b):
    """Was man durch Fenster sieht, die NICHT zum Gastraum gehoeren: dunkle Rollos und zwei flache Nischen hinter den McDrive-Schaltern. Der Gastraum selbst ist ein eigenes Modell (wz_mcd_innen.py, geladen von scripts/shop/mcd.gd)"""
    RO=srgb('#3d3e41');KA=srgb('#c9c6bf')
    with b.at(None,'innen'):
        def rollo(a,e,y,s):                                         # s=+1: Raum liegt bei +y (Front), -1: Rueckseite
            n=max(1,round((e-a)/1.25))
            for i in range(n):
                x0,x1=a+(e-a)*i/n+.012,a+(e-a)*(i+1)/n-.012
                b.poly([(x0,y,F0+.03),(x1,y,F0+.03),(x1,y,3.02),(x0,y,3.02)][::1 if s>0 else -1],'stoff',RO);b.box(x0,x1,y-.012,y+.012,F0+.01,F0+.04,'lack_matt',ANT2)
            b.box(a-.05,e+.05,y-.05,y+.05,3.0,3.10,'lack_matt',ANT2);b.box(a-.05,e+.05,y+.02*s,y+.06*s,F0-.02,3.1,'lack_matt',ANT2)
        rollo(20.7,24.6,.24,1);rollo(25.3,29.,.24,1);rollo(.55,4.15,11.94,-1);rollo(5.75,8.95,11.94,-1);rollo(9.55,12.75,11.94,-1)
        for xa,xe in((17.42,20.1),(27.6,30.6)):                      # Nische hinter dem Schalter: helle Fliesen, Regal, Deckenlicht
            y0,y1,zo=11.05,12.06,3.2;W=srgb('#dcdad4')
            b.poly([(xa,y0,.9),(xe,y0,.9),(xe,y0,zo),(xa,y0,zo)][::-1],'lack',W);b.poly([(xa,y1,.9),(xa,y0,.9),(xa,y0,zo),(xa,y1,zo)][::-1],'lack',W);b.poly([(xe,y0,.9),(xe,y1,.9),(xe,y1,zo),(xe,y0,zo)][::-1],'lack',W)
            b.poly([(xa,y0,1.0),(xe,y0,1.0),(xe,y1,1.0),(xa,y1,1.0)],'metall',KA);b.poly([(xa,y1,zo-.05),(xe,y1,zo-.05),(xe,y0,zo-.05),(xa,y0,zo-.05)],'lack_matt',srgb('#8b8d92'));b.box((xa+xe)/2-.5,(xa+xe)/2+.5,11.35,11.75,zo-.075,zo-.05,'leucht',srgb('#fff0dc'))
            for z in(1.55,1.95):b.box(xa+.1,xe-.1,y0+.01,y0+.28,z,z+.025,'metall')
        b.box(17.08,17.42,11.9,12.05,.9,3.25,'lack_matt',ANT2)
def gelaende(b,hz):
    r=random.Random(5);Bx=sbox(0,0,41.65,12.2)
    spur=LineString(rund([(41.,-9.3),(44.2,-9.1),(48.1,-4.3),(47.4,16.3),(38.5,16.3),(-11.,16.3)],4.2,8))
    # Luftbild: Spur laeuft aussen um die Ecke; hinten nur 3,5 m breit, weil dahinter gleich die Boeschung ansteigt
    SL=[];SR=[]
    for d in np.linspace(0,spur.length,160):
        p,q,e=(np.array(spur.interpolate(np.clip(d+k,0,spur.length)).coords[0]) for k in(0,-.05,.05));t=unit(e-q);k=np.clip((d-27.)/7.,0,1);w=2.1-.35*k*k*(3-2*k);SL.append(p+w*np.array([-t[1],t[0]]));SR.append(p-w*np.array([-t[1],t[0]]))
    LANE=Polygon([*SL,*SR[::-1]]).buffer(0)
    SCHUPPEN=Polygon([(45.5,-6.6),(51.62,-5.4),(51.62,7.6),(46.5,9.6)])                    # Vorfeld bis ans Tor des Schuppens 3614 (x 51,7..54,4 / y -4..6,5): Eingang der Spaetschicht
    HOF=unary_union([sbox(-12.72,-17.4,42.6,-1.85),sbox(-18.,-12.3,-12.,-6.5),LANE,Polygon([(42.,-13.5),(45.5,-13.0),(48.,-8.),(47.,-3.),(42.,-1.85)]),SCHUPPEN])
    # Ecke Einfahrt/Parkplatz (Foto 05/2023, Luftbild 05/2026): Beet aus groben hellen Brocken mit Bordstein, dahinter der Plattenweg vom Gehweg zur Terrasse
    BEET_S=Polygon([(-12.84,-1.95),(-12.84,-6.3),(-13.4,-6.75),(-14.85,-6.7),(-16.,-4.8),(-15.3,-1.95)]).buffer(-.55).buffer(.55,quad_segs=3);WEG_T=Polygon([(-15.3,-1.85),(-15.05,-.3),(-10.3,-.3),(-10.3,-1.75),(-12.8,-1.75),(-12.8,-1.85)])
    HOF=HOF.difference(BEET_S)
    GEH=unary_union([sbox(TX-.25,-1.75,43.6,14.75),]).difference(HOF.buffer(.12)).difference(Bx.buffer(-.05))
    BEET_W=Polygon([(-10.35,13.9),(-10.9,13.9),(-13.3,-.2),(-10.35,-.2)]);BEET_N=Polygon([(-9.,19.1),(38.,19.1),(38.,22.2),(-9.,22.2)])      # Schotterbeete: zur Strasse, hinter der McDrive-Spur
    WEGE=[sbox(11.55,-17.4,13.65,-12.2),sbox(26.65,-17.4,28.75,-12.2)]
    # Stellplaetze nach Luftbild 05/2026: am Haus 10 Buchten, dann der helle Platz vor dem Eingang, dann 7; gegenueber eine Reihe mit zwei Gehwegen
    PLATZ=sbox(12.4,-6.95,22.4,-1.8);buchten=[]
    for i in range(-2,20):
        x=-7.6+i*2.5
        if x+2.5<=40.2 and not 12.3<x+1.25<22.4:buchten.append((x,-6.9,-1.95,1))
    for i in range(-2,19):
        x=-7.6+i*2.5
        if any(w.bounds[0]-.2<x+1.25<w.bounds[2]+.2 for w in WEGE):continue
        buchten.append((x,-17.3,-12.3,-1))
    PF=unary_union([sbox(x,y0,x+2.5,y1) for x,y0,y1,_ in buchten]).buffer(.01);W=unary_union(WEGE+[PLATZ])
    belag(b,HOF.difference(PF).difference(W),'asphalt',hz,srgb('#837e77'),kante=.5);belag(b,PF.difference(W),'pflaster',hz,srgb('#4c4b4b'))      # Fahrgasse heller Asphalt, Stellplaetze dunkles Pflaster (Foto 05/2023)
    belag(b,W,'platten',hz,srgb('#b3aea5'),dz=.02)
    b.frei(unary_union([HOF,GEH,Bx,sbox(TX-.25,-1.85,48.,14.75),BEET_W,BEET_N,BEET_S,WEG_T]).buffer(1.2,join_style=2))
    with b.at(None,'kol_asphalt'):belag(b,HOF,'k',hz,raster=4.,kante=.5)
    # Spitze suedlich vom Steinbeet: Asphalt bis ans Beet, kein Gras (Foto 05/2023, Luftbild 05/2026). Welt wie in daten/boden.json 'Spitze am Steinbeet'; hier nur der Streifen, den b.frei aus dem Boden schneidet
    SP_=Polygon([(.785*(X-476.98)-.6194*(Z+1194.3),-.6194*(X-476.98)-.785*(Z+1194.3)) for X,Z in((463.6,-1187.4),(464.6,-1182.6),(466.4,-1177.6),(470.4,-1177.),(473.6,-1180.4),(468.4,-1186.6),(466.2,-1187.9))])
    SPITZE=BEET_S.buffer(1.45,join_style=2).intersection(SP_).difference(unary_union([HOF,BEET_S,WEG_T]))
    belag(b,SPITZE,'asphalt',hz,srgb('#837e77'))
    with b.at(None,'kol_asphalt'):belag(b,SPITZE,'k',hz,raster=4.)
    hg=lambda x,y:hz(x,y)+.12
    TER=sbox(TX-.25,-.9,-.05,13.6).difference(HOF.buffer(.12));GEH=GEH.union(TER);belag(b,GEH,'platten',hg,srgb('#a8a298'))
    with b.at(None,'kol_concrete'):belag(b,GEH,'k',hg,raster=4.,kante=.3)
    # Eingang 1: Pflaster steigt auf 1,4 m sanft bis zum Fussboden (kein Absatz), auch fuer die Fuesse
    for tl,mt in((None,'platten'),('kol_concrete','k')):
        with b.at(None,tl):
            y0,y1=-1.45,.165;z0=hg(4.9,y0)-.004;z1=F0-.006;zs=lambda y:z0+(z1-z0)*min(1.,(y-y0)/1.35);YY=[y0,-.10,y1]
            for ya,ye in zip(YY[:-1],YY[1:]):b.poly([(3.0,ya,zs(ya)),(6.8,ya,zs(ya)),(6.8,ye,zs(ye)),(3.0,ye,zs(ye))],mt,srgb('#a8a298'))
            b.poly([(3.0,-.10,z1),(3.0,y0,z0),(2.72,y0,z0-.01),(2.72,-.10,hg(2.72,-.1)-.004)],mt,srgb('#a8a298'));b.poly([(6.8,y0,z0),(6.8,-.10,z1),(7.08,-.10,hg(7.08,-.1)-.004),(7.08,y0,z0-.01)],mt,srgb('#a8a298'))
    b.teil='nah'
    for g_ in geoms(GEH):
        q=[p for p in np.array(g_.exterior.coords)[:-1]];q=q if not g_.exterior.is_ccw else q[::-1];bord(b,[p for p in q][::-1],lambda x,y:hz(x,y),.13,.122,'bordstein',srgb('#b0ada6'),1.0,zu=True)
    # Kanten der Fahrspur, Hof
    aus=HOF.buffer(.0)
    for g_ in geoms(aus):
        L=np.array(g_.exterior.coords)
        for a,e in zip(L[:-1],L[1:]):
            m=(a+e)/2
            if GEH.distance(Point(m))<.3 or BEET_S.distance(Point(m))<.15 or SP_.distance(Point(m))<.2 or m[0]>51.3 or m[0]<-17.9 or (m[0]<-10.9 and m[1]>10):continue
            if np.linalg.norm(e-a)>.05:bord(b,[e,a],lambda x,y:hz(x,y),.12,.10,'bordstein',srgb('#a8a59e'),1.0)
    b.teil='haupt'
    # Markierungen
    with b.at(None,'nah'):
        for x,y0,y1,s in buchten:linie(b,[(x,y0+.05),(x,y1-.05)],.11,hz,mat='pflaster',c=srgb('#7d4a3e'))
        for x,y0,y1,s in buchten:
            nb=[q for q in buchten if q[1]==y0 and abs(q[0]-x-2.5)<.1]
            if not nb:linie(b,[(x+2.5,y0+.05),(x+2.5,y1-.05)],.11,hz,mat='pflaster',c=srgb('#7d4a3e'))
        for xa,xe,y in((-12.6,12.4,-6.95),(22.4,39.9,-6.95),(-12.6,11.5,-12.25),(13.7,26.6,-12.25),(28.8,39.9,-12.25)):linie(b,[(xa,y),(xe,y)],.14,hz,mat='beton',c=srgb('#b5b0a6'))      # helle Einfassung zur Fahrgasse
        linie(b,[(-13.1,-12.1),(-13.1,-6.7)],.16,hz,mat='lack_matt',c=ANT2)                                      # Entwaesserungsrinne an der Einfahrt
        for x,w in((2.,0),(16.,0),(30.,0),(38.,0)):pfeil(b,x,-8.1,w,hz)
        for x in(8.,23.,35.):pfeil(b,x,-10.9,180,hz)
        for x in(34.,24.5,14.,2.,-8.):pfeil(b,x,16.3,180,hz,l=2.8)
        pfeil(b,47.75,-1.5,93,hz,l=2.8);bodentext(b,'McDrive',.95,(47.55,3.2,3),hz,strecken=1.35)
        linie(b,[(-9.8,14.75),(-9.8,17.85)],.45,hz,strich=None);linie(b,[(-17.,-9.4),(-17.,-6.7)],.45,hz)
        for i in range(5):linie(b,[(42.2+i*.62,-2.0),(43.3+i*.62,-5.0+i*.35)],.22,hz)
        for i in(1,2):                                                                                      # Behinderten-/Lade-Plaetze
            x=-7.6+(7+i)*2.5
        
        for x in(9.9,):bodentext(b,'Moped',.40,(x+1.25,-3.1,0),hz);bodentext(b,'& Roller',.36,(x+1.25,-3.75,0),hz)
    # Radbuegel und Mopedplatz
    with b.at(None,'nah'):
        for i in range(4):
            x=21.8+i*.95;b.zug(rund([V(x,-1.55,F0-.02),V(x,-1.55,1.0),V(x,-.75,1.0),V(x,-.75,F0-.02)],.18),.024,'metall',None,9)
    # ---- Gruen
    with b.at(None,'nah'):
        HG=lambda x,y:hz(x,y)-.02
        steinbeet(b,BEET_W,hz,r,9.,.05,1.1)
        belag(b,WEG_T,'platten',hz,srgb('#c3beb4'),dz=.05,kante=.2)
        steinbeet(b,BEET_S,hz,r,56.,.17,.5,dz=.04,frei=((-14.4,-3.5,.22),),brocken=(.27,.42),halm=(.2,.38),farben=[srgb(q) for q in('#9d9a93','#87847e','#696763','#575550','#aaa69d','#77736d','#8e867b')],kies='#6f6b65',bruch=True)   # viele kantige Bruchbrocken von 10 bis 42 cm, hell und dunkel gemischt (Foto 05/2023), keine runden Kugeln
        q=[tuple(p) for p in np.array(BEET_S.exterior.coords)[:-1]];bord(b,q if BEET_S.exterior.is_ccw else q[::-1],lambda x,y:hz(x,y),.10,.075,'bordstein',srgb('#9d9a93'),1.0,zu=True)
        jungbaum(b,-14.4,-3.5,hz(-14.4,-3.5)+.05,4.1,.8,131,(1.05,1.05,.52),n=105)
        for x,y,q in((-13.6,-2.7,.30),(-15.0,-4.9,.24),(-13.7,-5.6,.27)):strauch(b,x,y,hz(x,y)+.05,q,r)
        for x,y,q in((-11.9,.9,.62),(-11.3,2.2,.5),(-11.5,8.6,.7)):strauch(b,x,y,hz(x,y),q,r)
        for i in range(5):x,y=-11.4+r.uniform(-.4,.4),2.2+i*2.3;strauch(b,x,y,hz(x,y),r.uniform(.28,.42),r)
        steinbeet(b,BEET_N,HG,r,.55,.02,.55)
        for x,y,h in((-6.,21.2,5.2),(12.7,21.2,5.0),(27.6,21.3,5.4)):jungbaum(b,x,y,HG(x,y),h,1.35,int(x+30),(.72,.85,.55))
        for i in range(13):x=r.uniform(10.,37.5);y=r.uniform(20.2,21.8);strauch(b,x,y,HG(x,y),r.uniform(.35,.7),r)
        for i,(xa,xe) in enumerate(((-12.6,11.2),(14.,26.3),(29.1,42.))):
            steinbeet(b,sbox(xa,-20.4,xe,-17.5),hz,r,4.2 if i==0 else 3.,.05,.45)
            for k in range(int((xe-xa)/3.6)):
                x,y=r.uniform(xa+.5,xe-.5),r.uniform(-19.8,-18.4);busch(b,x,y,hz(x,y)+.03,r.uniform(.22,.40),r,r.choice(['laub','buchs','laub']),flach=.8)
            for x in((-9.5,1.5) if i==0 else (17.5,) if i==1 else (35.8,)):jungbaum(b,x,-19.,hz(x,-19.),r.uniform(3.7,4.5),.85,int(x*3+60),(1.05,1.1,.6),n=95)
    # ---- Terrasse
    with b.at(None,'nah'):
        terrasse(b,r)
        muelleimer(b,-.75,11.2,-90,F0);muelleimer(b,12.75,-.55,0,F0);muelleimer(b,30.,-.7,0,F0)
        b.box(23.6,24.1,-3.2,-2.7,0+hz(23.8,-3.),hz(23.8,-3.)+1.05,'metall',srgb('#a9a7a0'),bev=.02);kol(b,23.6,24.1,-3.2,-2.7,-.2,1.05)      # Abfallbehaelter aus Edelstahl vor dem Eingang
    # ---- McDrive-Technik
    st(b,hz,r)
    # Poller vor Fenstern und Portal
    for x in(17.0,20.3,27.5,30.8):poller(b,x,13.75,F0-.02,.95)
    for x in(13.0,14.4,15.9,17.4,3.6,6.1):poller(b,x,-2.05+.45,F0-.02,.85,.045,ANT,False)
    # Leuchten
    for x,y,rz,a in((3.,-19.2,180,1),(20.2,-19.2,180,1),(37.5,-19.2,180,1),(-13.3,-1.5,90,1),(50.9,8.5,-90,1),(50.2,-8.6,-90,1)):
        z=hz(x,y);lampe(b,x,y,z,6.5,rz,a,srgb('#8d9396'),name='parkplatz',e=38.,r=22.);zylkol(b,x,y,z,.12,5.)
    for x in(-4.,10.,36.):z=hz(x,19.4);lampe(b,x,19.4,z,4.6,0,1,srgb('#8d9396'),name='spur',e=20.,r=15.);zylkol(b,x,19.4,z,.12,4.)
    spots={'mcdonalds':(6.15,-4.3,(0,1)),'mcdonalds_2':(3.65,-4.3,(0,1)),'mcdonalds_3':(8.65,-4.3,(0,1)),'mcdrive':(33.,16.3,(-1,0)),'schuppen':(48.6,1.3,(1,0))}
    for k,(x,y,d) in spots.items():b.spot(k,(x,y,hz(x,y)),d)
def leiter(b):
    for k in range(105):
        zz=2.8+k*.5;R_=np.interp(zz,[0,18,18.1,38,38.1,56],[.78,.74,.66,.62,.55,.50])
        if k%2==0:b.rohr((-.2,R_+.20,zz),(.2,R_+.20,zz),.014,'metall',None,4,deckel=False)
        if k%6==0:b.zug([V(.36*math.cos(t),R_+.48+.36*math.sin(t),zz) for t in np.linspace(-.7,math.pi+.7,9)],.012,'metall',None,4)
def pylon(b,hz):
    """60 m hoher Autobahn-Pylon: Leuchtkasten mit Namen, darunter Kasten "McDrive 24 h", von beiden Seiten lesbar"""
    x,y=-3.2,19.6;z=hz(x,y)-.05
    with b.at(T(x,y,z)):
        b.cbox(0,0,-.6,3.2,3.2,.85,'beton',srgb('#9b9890'),bev=.05);b.dreh([(1.05,.25),(1.05,.33),(.78,.35),(.74,18.),(.735,18.05),(.66,18.1),(.62,38.),(.55,38.05),(.50,56.)],'lack_matt',srgb('#9a9c9b'),28)
        for i in range(16):a=i*math.pi/8;b.dreh([(.035,.33),(.035,.40),(0,.41)],'metall',None,6,(.92*math.cos(a),.92*math.sin(a),0))
        for zz,rr in((18.05,.80),(38.03,.70)):b.dreh([(rr-.1,zz-.12),(rr+.08,zz-.10),(rr+.08,zz+.10),(rr-.1,zz+.12)],'lack',srgb('#c2c5c8'),28)
        b.box(-.42,.42,-.80,-.70,.5,2.4,'lack',srgb('#b9bcbf'),bev=.02)
        with b.at(None,'nah'):leiter(b)
        for k in range(0):                                        # Steigleiter mit Rueckenschutz
            zz=2.8+k*.5;R_=np.interp(zz,[0,18,18.1,38,38.1,56],[.78,.74,.66,.62,.55,.50])
            if k%2==0:b.rohr((-.2,R_+.20,zz),(.2,R_+.20,zz),.014,'metall',None,5,deckel=False)
            if k%6==0:
                b.zug([V(.36*math.cos(t),R_+.48+.36*math.sin(t),zz) for t in np.linspace(-.7,math.pi+.7,9)],.012,'metall',None,4)
        for s in(-.2,.2):b.rohr((s,.99,2.6),(s,.71,55.),.02,'metall',None,5)
        # Kopf: unten Kasten "McDrive", oben breiter Leuchtkasten mit dem Namen (Hoehe wie der echte Kopf)
        b.cbox(0,0,48.2,7.0,.95,2.3,'lack',srgb('#b8101f'),bev=.06)
        b.cbox(0,0,50.45,1.6,.7,.75,'lack',srgb('#c2c5c8'))
        b.cbox(0,0,51.1,10.4,1.05,4.6,'lack',srgb('#34373a'),bev=.08);b.cbox(0,0,51.32,9.96,1.13,4.16,'leucht_weich',srgb('#a30f1b'),bev=.03)
        for rz in(0,180):
            with b.at(T(0,0,0,rz)):
                b.text('McDrive',.98,'leucht_weich',(1,1,1),.06,'Inter-Bold',y=-.475,z=48.86,x=-1.0,seite='lack');b.text('24 h',.72,'leucht_weich',(1,1,1),.06,'Inter-Medium',y=-.475,z=48.86,x=2.35,seite='lack')
                b.text("McDonald's",1.22,'leucht_weich',(1,1,1),.08,'Inter-Bold',y=-.565,z=52.79,x=0,seite='lack')
        for q in(-2.6,2.6):b.box(q-.12,q+.12,-.18,.18,50.4,51.2,'lack',srgb('#c2c5c8'))
        for q in(-1.5,1.5):b.dreh([(.10,56.9),(.10,57.05),(.07,57.18),(0,57.2)],'leucht_nacht',(1.,.02,.01),12,(q,0,0)) if 0 else None
        b.dreh([(.12,56.),(.12,56.3),(.09,56.5),(0,56.55)],'leucht_nacht',(1.,.03,.02),12)
        kol(b,-1.6,1.6,-1.6,1.6,-.5,.25);zylkol(b,0,0,.2,.8,12.)
        b.licht((0,-4.5,53.5),'#ffd9d0',12,2.,name='pylon')
def bauen():
    b=Bau((476.98,55.4,-1194.3));M0=frame((0,0,0),(.785,.6194,0));o=b.o;m=M0
    C={}
    def hz(x,y):
        k=(round(x,3),round(y,3))
        if k not in C:q=m@V(x,y,0,1);x_,z_=q[0]+o[0],-q[1]+o[2];C[k]=float(hoehe(x_,z_))-o[1]+.07+beule(x_,z_,[(470.6,-1213.4,7.,.19),(500.,-1232.8,6.,.05)])
        return C[k]
    with b.at(M0):gebaeude(b);verschluss(b);gelaende(b,hz);pylon(b,hz)
    return schreibe(b,'3613')
if __name__=='__main__':
    import time;t=time.time();bauen();print('%.0f s'%(time.time()-t))
