"""McDonald's Heimsheim: Gebaeude mit Innenraum, McDrive, Terrasse, Parkplatz, 60-m-Pylon. Lokal: x entlang Parkplatzseite (SW->NO), Front = -y."""
from wz_mcd_huelle import *
def innenraum(b):
    r=random.Random(11);W1=srgb('#e8e2d6');GR=srgb('#54575a')
    with b.at(None,'innen'):
        b.poly([(0.05,.08,F0),(27.,.08,F0),(27.,12.12,F0),(.05,12.12,F0)],'parkett',srgb('#c7a47a'))
        b.poly([(2.6,3.2,F0+.004),(10.8,3.2,F0+.004),(10.8,8.9,F0+.004),(2.6,8.9,F0+.004)],'fliesen',srgb('#8d8a86'))
        # Waende
        zw=lambda x:zd(x)-.40
        def wa(p,q,z0,z1,mat,c):b.poly([(*p,z0),(*q,z0),(*q,z1),(*p,z1)],mat,c)
        wa((27.,3.),(27.,.1),F0,3.5,'putz',W1);wa((29.,.12),(20.6,.12),3.45,3.5,'lack_matt',ANT)
        wa((27.,8.2),(27.,3.),F0,3.5,'putz',W1)
        wa((16.5,8.2),(20.4,8.2),F0,3.5,'lack',srgb('#dedad2'));wa((23.8,8.2),(27.,8.2),F0,3.5,'lack',srgb('#dedad2'));wa((20.4,8.2),(23.8,8.2),2.35,3.5,'lack',srgb('#dedad2'))
        wa((20.4,10.6),(23.8,10.6),F0,2.6,'lack',srgb('#dedad2'));wa((20.4,8.2),(20.4,10.6),F0,2.6,'lack',srgb('#dedad2'));wa((23.8,10.6),(23.8,8.2),F0,2.6,'lack',srgb('#dedad2'));b.poly([(20.4,10.6,2.6),(23.8,10.6,2.6),(23.8,8.2,2.6),(20.4,8.2,2.6)],'leucht',srgb('#fff6e8'),flip=False)
        for i in range(3):b.box(20.7,23.5,10.1,10.55,.9+i*.5,.94+i*.5,'metall')
        for i in range(9):b.box(20.8+i*.3,21.02+i*.3,10.15,10.5,.94+(i%3)*.5,1.22+(i%3)*.5,'kunststoff',[srgb('#c9b38b'),srgb('#efeee9'),srgb('#b3262b')][i%3])
        # WC-Block mit Wandbild
        with b.at(T(13.45,12.1,0,-90)):b.poly([(0,0,F0),(4.6,0,F0),(4.6,0,4.05),(0,0,4.05)],'putz',W1);tafel(b,'mcd_wand',.35,4.35,1.05,2.72,-.02);b.box(.31,4.39,-.018,0,1.01,2.76,'holz_lamelle',WOOD)
        wa((13.45,7.5),(16.5,7.5),F0,3.5,'holz_lamelle',srgb('#c89a63'));wa((16.5,7.5),(16.5,8.2),F0,3.5,'putz',W1)
        for x in(14.2,15.5):b.box(x-.45,x+.45,7.44,7.5,F0,2.3,'lack',ANT,bev=.01);b.box(x+.30,x+.36,7.38,7.44,1.2,1.34,'chrom')
        # Decken
        b.poly([(13.45,12.1,3.5),(27.,12.1,3.5),(27.,.12,3.5),(13.45,.12,3.5)],'lack_matt',srgb('#dcd8d0'));wa((13.5,.15),(13.5,7.5),3.5,4.06,'lack_matt',srgb('#dcd8d0'))
        lamellen_y=np.arange(.6,6.0,.30)
        for y in lamellen_y:b.box(17.2,26.6,y-.03,y+.03,3.22,3.40,'holz_lamelle',[q*r.uniform(.85,1.1) for q in SOF],ohne='xX')
        for x in(18.6,21.4,24.2,26.):
            for y in(1.4,3.6):b.box(x-.55,x+.55,y+.10,y+.16,3.24,3.27,'leucht',srgb('#ffe9cc'))
        for x in(14.3,15.9):
            for y in(1.8,4.,6.2):b.poly([(x+.16*math.cos(t),y+.16*math.sin(t),3.49) for t in np.linspace(0,-2*np.pi,17)[:-1]],'leucht',srgb('#ffe9cc'))
        # Theke
        b.box(18.,26.2,6.0,6.62,F0,1.12,'holz_lamelle',WOOD);b.box(17.94,26.26,5.92,6.70,1.12,1.17,'granit',srgb('#e6e3dc'),bev=.01);b.box(18.,26.2,5.975,6.0,.30,.34,'leucht_warm',srgb('#ffc36a'));b.box(18.,26.2,5.985,6.,F0,F0+.10,'lack',ANT2)
        b.box(16.55,18.,6.0,6.62,F0,1.17,'lack_matt',ANT)
        for x in(19.2,21.4,23.6):
            b.box(x-.2,x+.2,6.42,6.46,1.22,1.52,'lack',ANT2,bev=.008)
            with b.at(T(x,6.47,1.24,180)):tafel(b,'mcd_terminal',-.18,.18,0,.26,-.003,'schilder_an')
            b.rohr((x,6.44,1.17),(x,6.44,1.25),.02,'metall');b.box(x+.35,x+.75,6.05,6.38,1.17,1.19,'kunststoff',srgb('#5b3a22'),bev=.006)
        b.box(24.7,25.9,6.12,6.55,1.17,1.62,'glas_klar');b.box(24.7,25.9,6.12,6.55,1.62,1.65,'metall')
        for i in range(8):b.dreh([(.0,.0),(.055,0),(.075,.035),(.05,.07),(0,.08)],'stoff',[srgb('#8a5426'),srgb('#4d2713'),srgb('#c98a4b')][i%3],10,(24.85+i%4*.28,6.22+i//4*.2,1.19))
        # Menuetafeln
        b.box(17.6,26.6,6.78,6.86,2.38,3.38,'lack',ANT2,bev=.01)
        for k in range(5):tafel(b,f'mcd_menu{k}',17.72+k*1.77,17.72+k*1.77+1.68,2.41,3.355,6.775,'schilder_an')
        # hinter der Theke: Waermeregal, Kaffee, Getraenke
        b.box(18.2,20.2,7.55,8.15,F0,.92,'metall');b.box(18.2,20.2,7.55,8.15,.92,.95,'metall',bev=.008);b.box(24.,26.6,7.55,8.15,F0,.92,'metall');b.box(24.,26.6,7.55,8.15,.92,.95,'metall')
        for x,w,h,c in((18.55,.55,.62,ANT2),(19.3,.6,.72,srgb('#b9bcc0')),(24.4,.7,.78,ANT2),(25.3,.7,.62,srgb('#b9bcc0')),(26.1,.6,.5,srgb('#9a1b20'))):b.box(x-w/2,x+w/2,7.62,8.08,.95,.95+h,'lack' if c is ANT2 else 'metall',c,bev=.02);b.box(x-w*.3,x+w*.3,7.608,7.62,.95+h*.62,.95+h*.85,'leucht',srgb('#8fd0ff') if c is ANT2 else srgb('#ffd9a0'))
        b.box(20.7,23.5,7.4,7.9,1.35,1.38,'metall');b.box(20.7,23.5,7.4,7.9,1.75,1.80,'metall');b.box(20.75,23.45,7.5,7.8,1.735,1.75,'leucht_warm',srgb('#ff9a3c'))
        for i in range(10):b.cbox(20.9+i*.27,7.62,1.38,.16,.16,.12,'kunststoff',[srgb('#d9b25f'),srgb('#efeee9'),srgb('#b3262b')][i%3],bev=.012)
        for x in(20.72,23.48):b.box(x-.02,x+.02,7.42,7.88,F0,1.8,'metall')
        # Bestellterminals
        for x in(18.8,20.7,22.6,24.5):
            with b.at(T(x,2.7,F0)):
                b.box(-.34,.34,-.09,.09,.0,2.05,'lack',srgb('#ece9e3'),bev=.02);b.box(-.36,.36,-.13,.13,0,.05,'lack',ANT)
                for rz in(0,180):
                    with b.at(T(0,0,0,rz)):tafel(b,'mcd_kiosk',-.30,.30,.78,1.846,-.094,'schilder_an');b.box(-.12,.12,-.16,-.09,.52,.70,'lack',ANT2,bev=.01)
                b.box(-.34,.34,-.085,.085,2.05,2.09,'plastik_licht',GOLD)
        # ---- Gastraum
        G=srgb('#d9a227');RO=srgb('#a63a2a');GN=srgb('#5f7350');BL=srgb('#3f5560');HO=srgb('#c7a06b');cs=[G,GN,BL,RO]
        b.box(1.4,11.4,.42,.86,1.08,1.13,'holz_glatt',HO,bev=.01)                                          # Hochtisch am Suedfenster
        for x in(1.7,4.9,8.1,11.1):b.box(x-.03,x+.03,.5,.8,F0,1.08,'lack',ANT2)
        for i in range(13):hocker(b,1.9+i*.75,1.22,.78,[BL,G,BL,GN][i%4],F0)
        for i in range(4):                                                                                 # Bankabteile Westseite
            y=2.2+i*2.45
            sitzbank(b,.85,y-.62,1.3,180,srgb('#7a3b22'),HO,F0,1.15) if i==0 else None
            sitzbank(b,1.05,y+.78,1.5,0,[srgb('#7a3b22'),srgb('#4a5a3a')][i%2],HO,F0,1.2)
            if i<3:sitzbank(b,1.05,y+1.02,1.5,180,[srgb('#4a5a3a'),srgb('#7a3b22')][i%2],HO,F0,1.2)
            tisch(b,1.05,y+(-.0 if i else .05),0,1.25,.72,.74,HO,z=F0)
        # Mitte: Lamellen-Insel
        b.box(4.2,8.6,5.92,6.18,F0,F0+.95,'holz_glatt',HO,bev=.01);b.box(4.24,8.56,5.95,6.15,F0+.95,F0+.955,'erde')
        for i in range(26):grasbusch(b,4.4+i*.16,6.05+r.uniform(-.05,.05),F0+.93,r.uniform(.32,.5),r,3,'laub')
        for x in(4.22,8.58):b.box(x-.04,x+.04,5.95,6.15,F0+.95,zw(x),'lack',ANT2)
        for i in range(20):b.box(4.35+i*.215,4.39+i*.215,5.98,6.12,F0+1.9,zw(6.4)-.02,'holz_lamelle',[q*r.uniform(.85,1.1) for q in WOOD],ohne='zZ')
        sitzbank(b,6.4,5.72,4.3,0,srgb('#7a3b22'),HO,F0,1.05);sitzbank(b,6.4,6.38,4.3,180,srgb('#4a5a3a'),HO,F0,1.05)
        for i in range(4):
            x=4.85+i*1.05
            tisch(b,x,4.72,0,.68,.68,.74,HO,z=F0);stuhl(b,x,4.02,0,cs[i%4],F0);tisch(b,x,7.4,0,.68,.68,.74,HO,z=F0);stuhl(b,x,8.1,180,cs[(i+2)%4],F0)
        for x,y in((10.6,3.4),(10.6,5.9),(10.6,8.6),(3.3,10.6),(6.1,10.6),(8.9,10.6)):
            tisch(b,x,y,0,.8,.8,.74,HO,rund_=True,z=F0)
            for k in range(3 if y<10 else 4):a=k*2*math.pi/(3 if y<10 else 4)+.4;stuhl(b,x+.78*math.cos(a),y+.78*math.sin(a),math.degrees(a)+90+r.uniform(-14,14),cs[(k+int(x))%4],F0)
        for x,y in((4.9,4.6),(6.4,4.6),(7.9,4.6),(4.9,7.5),(6.4,7.5),(7.9,7.5),(10.6,3.4),(10.6,5.9),(10.6,8.6),(3.3,10.6),(6.1,10.6),(8.9,10.6)):pendel(b,x,y,zw(x),2.35,ANT2 if y<9 else srgb('#8c2f22'),.2)
        for i in range(4):pendel(b,1.05,2.3+i*2.45,zw(1.),2.2,G,.16)
        for i in range(6):pendel(b,2.2+i*1.7,.64,zw(2.2+i*1.7),2.3,ANT2,.1,1)
        for y in(9.2,):muelleimer(b,12.75,y-1.9,-90,F0,ANT,1.3,innen=True);muelleimer(b,12.75,y-2.5,-90,F0,ANT,1.3,innen=True)
        # Sachen auf den Tischen: Tabletts, Becher
        for x,y,z in((1.05,2.25,.74),(1.05,7.1,.74),(5.9,4.72,.74),(6.95,7.4,.74),(10.6,5.9,.74),(6.1,10.6,.74),(4.2,.64,.93),(8.6,.64,.93)):
            with b.at(T(x,y,F0+z,r.uniform(-20,20))):
                b.box(-.21,.21,-.15,.15,0,.012,'kunststoff',srgb('#4a2d1a'),bev=.004);b.box(-.19,.19,-.13,.13,.012,.0135,'lack_matt',srgb('#e9e4d8'));b.dreh([(.032,.013),(.044,.15),(.046,.152),(0,.156)],'kunststoff',srgb('#c4121c'),12,(.13,.05,0));b.rohr((.13,.05,.15),(.145,.055,.22),.004,'kunststoff',(1,1,1),5);b.box(-.10,.0,-.09,.01,.013,.075,'kunststoff',srgb('#d9b25f'),bev=.012);b.box(-.02,.05,.05,.09,.013,.10,'kunststoff',srgb('#c4121c'))
    for x,y,z,rr,e in((3.4,3.,3.4,8.5,1.5),(3.4,9.2,3.4,8.5,1.5),(9.6,3.4,3.3,8.5,1.5),(9.6,9.,3.3,8.5,1.5),(15.2,4.,3.0,7.,1.2),(20.,3.4,3.0,8.5,1.7),(25.,3.4,3.0,8.5,1.7),(22.1,7.3,2.3,5.5,1.6)):b.licht((x,y,z),'#ffcf98',rr,e,name='innen',tag=.75)
    q=b.M@V(13.4,6.1,2.2,1);b.extra['sonde']=[round(q[0],2),round(q[2],2),round(-q[1],2),27.4,5.6,12.4,round(math.atan2(.6194,.785),4)]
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
    spots={'mcdonalds':(11.2,-4.3,(0,1)),'mcdonalds_2':(13.7,-4.3,(0,1)),'mcdonalds_3':(8.7,-4.3,(0,1)),'mcdrive':(33.,16.3,(-1,0)),'schuppen':(48.6,1.3,(1,0))}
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
    with b.at(M0):gebaeude(b);innenraum(b);gelaende(b,hz);pylon(b,hz)
    return schreibe(b,'3613')
if __name__=='__main__':
    import time;t=time.time();bauen();print('%.0f s'%(time.time()-t))
