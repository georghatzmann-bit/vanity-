"""Lidl (LoD2 1803), dm (2229) und die drei Werbetafeln an der Moensheimer Strasse.
Grundriss: LoD2. Hoehen: Oberflaechenmodell (Lidl 6,3 m, Vorbau 3,95 m; dm 5,9 m, beide flach). Aussehen: KartaView 08/2020 (6855-6903), Foto Sommer 2025. Orte der Masten: Luftbild (Schatten und Oberkante, +-0,5 m).
Marken nur als einfaches Wort auf farbiger Flaeche, keine Firmenzeichen."""
from wz_teile import *
from wz_garten import *
import shapely.geometry
WE=srgb('#eceae5');GR=srgb('#9aa1a7');GRD=srgb('#737a80');HG=srgb('#b9bfc3');BLAU=srgb('#0a4c9c');GELB=srgb('#ffd90f');DUN=srgb('#22252a');DMB=srgb('#1d2a63');EDB=srgb('#1b4a96');BET=srgb('#b7b4ac');EDEL=srgb('#c6cacc')
def lage(b,s0,ex,z0=0.):
    """Rahmen an einem Weltpunkt: x laengs ex (Welt), -y zeigt nach aussen"""
    p=b.W(*s0);e=unit((ex[0],ex[1]));return frame((p[0],p[1],z0),(e[0],-e[1],0))
def rippen(b,x0,x1,z0,z1,y,c=GR,n=None,feld=4.6):
    """Waagrecht geripptes Metallband mit senkrechten Fugen"""
    n=n or max(3,int((z1-z0)/.29));h=(z1-z0)/n;b.poly([(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)],'lack_matt',[v*.55 for v in c])
    for k in range(n):
        a=z0+k*h;b.poly([(x0,y-.012,a),(x1,y-.012,a),(x1,y-.065,a+h*.30),(x0,y-.065,a+h*.30)],'lack_matt',c);b.poly([(x0,y-.065,a+h*.30),(x1,y-.065,a+h*.30),(x1,y-.065,a+h*.74),(x0,y-.065,a+h*.74)],'lack_matt',c);b.poly([(x0,y-.065,a+h*.74),(x1,y-.065,a+h*.74),(x1,y-.012,a+h),(x0,y-.012,a+h)],'lack_matt',c)
    m=max(1,round((x1-x0)/feld))
    for i in range(1,m):x=x0+(x1-x0)*i/m;b.box(x-.03,x+.03,y-.075,y,z0,z1,'lack_matt',[v*.72 for v in c],ohne='Yz')
def band_oben(b,x0,x1,y,z,c=HG):b.box(x0,x1,y-.10,y+.22,z-.02,z+.09,'lack_matt',c,bev=.012)
def wort(b,x,z,w,h,txt,grund,schrift,y=0.,k=.52,tiefe=.10):
    """Schild: Flaeche in Hausfarbe, Name als Wort (nachts hinterleuchtet)"""
    b.box(x-w/2,x+w/2,y-tiefe,y,z,z+h,'leucht_weich',grund,bev=.018);b.box(x-w/2-.03,x+w/2+.03,y-tiefe+.03,y+.01,z-.03,z+h+.03,'lack_matt',HG)
    b.text(txt,h*k,'leucht_weich',schrift,.012,'Inter-Bold',x=x,y=y-tiefe,z=z+h*(1-k*.73)/2)
def fenster(b,x0,x1,z0,z1,y,teil=1.3,c=DUN):b.box(x0-.05,x1+.05,y-.03,y+.02,z0-.05,z1+.05,'lack',c);[b.poly([(a+.035,y-.034,z0+.035),(e-.035,y-.034,z0+.035),(e-.035,y-.034,z1-.035),(a+.035,y-.034,z1-.035)],'glas_fern',(.55,.6,.64)) for n in [max(1,round((x1-x0)/teil))] for a,e in [(x0+(x1-x0)*i/n,x0+(x1-x0)*(i+1)/n) for i in range(n)]]
def lidl():
    b=Bau((-213.,28.15,365.));r=random.Random(18);S0=np.array([-178.19,454.25]);EX=np.array([-.2965093,-.95502996]);H,HV=6.3,3.95;XS,XN=72.02,116.7
    with b.at(lage(b,S0,EX)):
        # Vorbau: weiss verputzt, Blechkante, Schaufenster rechts
        with b.at(T(0,-3.95,0)):
            b.poly([(92.,0,-.8),(XN,0,-.8),(XN,0,HV-.42),(92.,0,HV-.42)],'putz',WE);b.box(92.,XN,-.012,.0,-.8,.28,'betonwand',srgb('#9b9d9c'),ohne='Y')
            fenster(b,94.6,97.6,1.15,2.55,-.0,1.5);fenster(b,98.4,99.5,.08,2.55,0.,1.1)
            b.box(103.6,107.9,-.06,.0,.95,3.15,'lack',HG,bev=.012);b.poly([(103.7,-.064,1.05),(107.8,-.064,1.05),(107.8,-.064,3.05),(103.7,-.064,3.05)],'leucht_weich',srgb('#7f9a3c'));b.box(104.0,105.7,-.07,-.064,1.35,2.75,'leucht_weich',GELB);b.text('Frisch und',.24,'leucht_weich',srgb('#ffffff'),.008,'Inter-Bold',x=106.7,y=-.066,z=2.2);b.text('gut.',.24,'leucht_weich',srgb('#ffffff'),.008,'Inter-Bold',x=106.7,y=-.066,z=1.75)
            b.text('Heute',.30,'leucht_weich',DUN,.008,'Inter-Bold',x=104.85,y=-.072,z=2.2);b.text('günstig',.30,'leucht_weich',DUN,.008,'Inter-Bold',x=104.85,y=-.072,z=1.75)
            for x in(96.,101.5,110.5,114.8):b.box(x-.10,x+.10,-.16,0,2.95,3.2,'lack',HG,bev=.012);b.poly([(x-.07,-.14,2.948),(x-.07,-.02,2.948),(x+.07,-.02,2.948),(x+.07,-.14,2.948)],'leucht_nacht',srgb('#ffe6c4'))
            for x in(96.,110.5):b.licht((x,-.5,2.8),'#ffe2b8',7.,1.8,name='lidl')
        b.box(91.95,XN+.06,-4.07,-3.95,HV-.42,HV+.04,'lack_matt',GR,bev=.02)                                              # Blechkante des Vorbaus
        b.poly([(91.95,-4.0,HV),(XN,-4.0,HV),(XN,.55,HV),(91.95,.55,HV)],'beton',srgb('#aeb0ae'))
        # Eingang: zurueckgesetzt unter dem Vordach, Glas und Plakate
        b.poly([(92.,-2.58,-.8),(92.,-3.95,-.8),(92.,-3.95,HV),(92.,-2.58,HV)][::-1],'putz',WE)
        with b.at(T(0,-2.58,0)):
            verglasung(b,78.85,84.0,.04,2.75,0.,1.29,(2.25,),DUN,.06,.10);b.box(78.8,84.05,.35,.40,0,2.75,'putz',srgb('#c9c6be'),ohne='YzXx');b.box(78.8,92.,-.02,.0,2.75,HV+.1,'lack_matt',GRD,ohne='Y');b.poly([(84.05,0,-.8),(92.,0,-.8),(92.,0,2.75),(84.05,0,2.75)],'putz',WE)
            for x,c,t in((85.4,srgb('#c62a1d'),'Obst'),(87.6,srgb('#e07a1f'),'Brot'),(89.8,srgb('#c62a1d'),'Fleisch')):b.box(x-.85,x+.85,-.05,0,.55,2.45,'lack',HG,bev=.01);b.poly([(x-.78,-.054,.62),(x+.78,-.054,.62),(x+.78,-.054,2.38),(x-.78,-.054,2.38)],'leucht_weich',c);b.text(t,.30,'leucht_weich',(1,1,1),.008,'Inter-Bold',x=x,y=-.056,z=1.75);b.text('jeden Tag frisch',.12,'leucht_weich',(1,1,1),.006,'Inter-Medium',x=x,y=-.056,z=1.42)
            b.licht((81.4,-1.2,2.9),'#fff0d8',7.,2.2,name='lidl')
        for x0,y0,x1,y1 in((78.83,-2.58,77.05,-.57),(77.05,-.57,72.02,.0)):
            with b.at(frame((x1,y1,0),(x0-x1,y0-y1,0))):L=math.hypot(x1-x0,y1-y0);b.poly([(0,0,-.8),(L,0,-.8),(L,0,HV),(0,0,HV)],'putz',WE);fenster(b,.35,L-.35,.3,2.5,0.,1.4)
        b.box(71.95,79.2,-3.95,-.0,HV+.17,HV+.52,'lack_matt',HG,bev=.02);b.poly([(72.,-3.9,HV+.165),(72.,-.1,HV+.165),(79.1,-.1,HV+.165),(79.1,-3.9,HV+.165)],'lack_matt',srgb('#d9dbda'))      # Vordach, laeuft vom Edeka herueber
        for x in(75.2,78.8):b.dreh([(.12,0),(.12,.02),(.06,.03),(.06,HV+.17)],'lack',HG,14,(x,-3.55,0));zylkol(b,x,-3.55,-.3,.09,4.)
        # Hauptbau mit breitem geripptem Band
        rippen(b,XS,XN,HV-.05,H,.55,GR);band_oben(b,XS-.02,XN+.08,.55,H);b.poly([(XS,.55,H),(XN,.55,H),(XN,31.4,H),(XS,31.4,H)],'trapez',srgb('#aeb6bd'))
        wort(b,82.2,H-1.85,2.0,1.75,'Lidl',BLAU,GELB,.44,.50)
        for x,y,l,w,h in((78.,12.,1.3,1.1,.8),(83.5,18.,1.0,1.0,.5),(97.,9.5,1.4,1.1,.6),(108.,6.,1.0,1.,.9)):b.cbox(x,y,H,l,w,h,'lack_matt',GR,bev=.02)
        # Nordseite (zum Kreisel): vorn dunkles Blech bis zum Boden, dahinter weiss mit Band
        with b.at(frame((XN,-3.95,0),(0,1,0))):                             # x = nach hinten (Westen)
            b.poly([(0,0,-1.2),(3.95,0,-1.2),(3.95,0,HV-.42),(0,0,HV-.42)],'putz',WE);b.box(-.12,4.5,-.06,.0,HV-.42,HV+.04,'lack_matt',GR,ohne='Y')
            rippen(b,4.5,10.6,-1.0,H,-.0,GRD);rippen(b,10.6,28.55,HV-.4,H,0.,GRD);b.poly([(10.6,-.005,-1.4),(28.55,-.005,-1.4),(28.55,-.005,HV-.4),(10.6,-.005,HV-.4)],'putz',WE);band_oben(b,4.4,35.4,0.,H);wort(b,7.5,H-2.15,2.0,1.8,'Lidl',BLAU,GELB,-.06,.50)
            fenster(b,20.,22.4,2.2,3.0,-.006,1.2)
            b.licht((7.5,-1.2,H-2.6),'#d8e4ff',6.,1.3,name='lidl')
        # Anlieferung an der Nordwest-Ecke
        b.box(XN,121.75,24.6,30.1,-1.4,3.9,'putz',WE);b.box(XN,121.85,24.5,30.2,3.9,4.05,'lack_matt',GRD);b.box(121.75,121.80,25.4,29.2,-.6,3.1,'lack_matt',srgb('#9aa0a4'))
        for z in np.linspace(-.3,2.8,7):b.box(121.80,121.82,25.45,29.15,z,z+.03,'lack_matt',srgb('#6f767b'),ohne='X')
        # Rueckseite Westen
        with b.at(frame((XN,31.45,0),(-1,0,0))):b.poly([(0,0,-2.),(XN-XS,0,-2.),(XN-XS,0,HV),(0,0,HV)],'putz',WE);rippen(b,0,XN-XS,HV,H,0.,GR,6);band_oben(b,0,XN-XS,0.,H)
        b.poly([(XN,24.6,3.9),(XN,31.45,3.9),(XN,31.45,H),(XN,24.6,H)],'lack_matt',GRD)
        b.box(75.5,76.6,-3.1,-2.6,0,1.1,'metall',EDEL,bev=.02);kol(b,75.5,76.6,-3.1,-2.6,-.2,1.1)                                  # Abfall am Eingang
        kol(b,92.,XN,-3.95,.6,-1.5,HV);kol(b,XS,XN,.0,31.4,-2.,H);kol(b,78.8,92.,-2.58,.2,-1.,HV);kol(b,XN,121.75,24.6,30.1,-1.5,3.9);kol(b,71.95,79.2,-3.95,0,HV+.17,HV+.5)
        b.frei(sbox(XS-1.,-4.4,122.5,32.))
    mast(b,-160.8,393.6,(1.,-.12),[('Edeka',GELB,EDB,1.45,.27),('Lidl',BLAU,GELB,1.45,.36),('Einkaufen',WE,DUN,.8,.24)],6.5,1.75)
    return schreibe(b,'lidl')
def mast(b,x,z,ex,felder,h,w):
    """Schmaler Werbemast: zwei graue Pfosten, darauf die Felder, beidseitig"""
    p=b.W(x,z);g_=float(b.boden(p[:2]))
    with b.at(lage(b,(x,z),ex,g_)):
        b.box(-w/2-.15,w/2+.15,-.30,.30,-.5,.08,'beton',BET,bev=.02)
        for q in(-1,1):b.box(q*(w/2-.12)-.06,q*(w/2-.12)+.06,-.08,.08,.0,h,'lack_matt',HG,bev=.008)
        zz=h
        for t,gr,sc,hh,k in felder:
            zz-=hh+.04;b.box(-w/2+.02,w/2-.02,-.13,.13,zz,zz+hh,'leucht_weich',gr,bev=.015)
            for s in(0,180):
                with b.at(T(0,0,0,s)):b.text(t,min(hh*k*1.05,(w-.3)/(len(t)*.62)),'leucht_weich',sc,.01,'Inter-Bold',x=0,y=-.132,z=zz+hh*.5-min(hh*k*1.05,(w-.3)/(len(t)*.62))*.36)
        b.box(-w/2,w/2,-.14,.14,h-.02,h+.05,'lack_matt',HG,bev=.01);kol(b,-w/2,w/2,-.14,.14,-.4,h)
        for s in(-1,1):b.licht((0,s*1.3,h-1.4),'#fff2c8',6.,1.1,name='mast')
def dm():
    b=Bau((-145.,27.5,490.));r=random.Random(22);A=np.array([-140.7,515.1]);E=np.array([-160.6,474.1]);L=float(np.hypot(*(E-A)));H,HV=5.95,4.25;D=18.35
    with b.at(lage(b,A,E-A,.12)):
        # Front zum Parkplatz: weiss, Schaufenster rechts, Eingang unter dem Vordach ganz rechts
        X0,X1=20.6,44.6;F=[Polygon([(X0,.10),(33.6,.10),(33.6,3.0),(X0,3.0)]),Polygon([(34.6,.10),(X1,.10),(X1,3.0),(34.6,3.0)])]
        W_=Polygon([(0,-1.),(L,-1.),(L,H),(0,H)]).difference(unary_union(F))
        for g_ in [shapely.geometry.polygon.orient(q,1.) for q in geoms(W_)]:b.poly([(x,0,z) for x,z in list(g_.exterior.coords)[:-1]],'putz',WE,holes=[[(x,0,z) for x,z in list(i.coords)[:-1]] for i in g_.interiors])
        verglasung(b,X0,33.6,.10,3.0,.02,1.62,(2.35,),DUN,.06,.12);verglasung(b,34.6,X1,.10,3.0,.02,1.66,(2.35,),DUN,.06,.12)
        b.box(X0-.02,X1+.02,.5,.55,0,3.0,'putz',srgb('#d7cfd0'),ohne='YXxzZ')
        for x0,x1,c in((X0+.05,26.,srgb('#d8a9ae')),(27.,33.5,srgb('#e6d2c6')),(34.7,37.6,srgb('#c23a4a')),(41.8,X1-.05,srgb('#d8a9ae'))):b.poly([(x0,.10,.35),(x1,.10,.35),(x1,.10,2.25),(x0,.10,2.25)],'leucht_weich',c)
        for i in range(9):b.box(22.+i*2.6,23.8+i*2.6,.25,.3,2.7,2.76,'leucht_warm',srgb('#fff1dc'))
        b.box(0,L,-.03,.0,-1.,.10,'betonwand',srgb('#8f918f'),ohne='Y')
        for x in np.arange(4.1,20.,4.1):b.box(x-.012,x+.012,-.004,.0,.10,H-.35,'lack_matt',srgb('#c9c7c1'),ohne='Y')
        b.box(-.06,L+.06,-.10,.25,H-.34,H+.08,'lack_matt',srgb('#e3e4e2'),bev=.015)
        # Vordaecher
        for x0,x1,t in((33.9,L+.02,4.05),(2.4,5.8,1.9)):
            b.box(x0,x1,-t,.0,HV-.34,HV+.10,'lack',srgb('#e9e9e6'),bev=.02);b.poly([(x0+.05,-t+.05,HV-.345),(x0+.05,-.02,HV-.345),(x1-.05,-.02,HV-.345),(x1-.05,-t+.05,HV-.345)],'lack_matt',srgb('#cfd1d0'))
            if t>3:
                for x in(x0+.35,(x0+x1)/2,x1-.35):b.dreh([(.13,0),(.13,.02),(.07,.03),(.07,HV-.34)],'lack',srgb('#c9ccce'),14,(x,-t+.4,0));zylkol(b,x,-t+.4,-.3,.1,3.9)
                for x in(36.,39.7,43.4):b.poly([(x-.12,-2.1,HV-.35),(x-.12,-1.86,HV-.35),(x+.12,-1.86,HV-.35),(x+.12,-2.1,HV-.35)],'leucht_nacht',srgb('#fff0d6'));b.licht((x,-2.,HV-.6),'#fff0d6',6.,1.4,name='dm') if x!=39.7 else None
        b.box(3.,5.2,-.05,.0,0,2.3,'lack_matt',srgb('#8f959a'),bev=.01)
        wort(b,39.6,H-1.42,3.0,1.5,'dm',srgb('#fbfaf6'),DMB,-.10,.60);b.text('Drogerie',.15,'leucht_weich',srgb('#b03040'),.008,'Inter-Medium',x=39.6,y=-.20,z=H-1.36)
        # Seiten, Rueckseite, Dach
        for p,q in(((L,0),(L,D)),((L,D),(0,D)),((0,D),(0,0))):
            with b.at(frame((*p,0),(q[0]-p[0],q[1]-p[1],0))):l=math.hypot(q[0]-p[0],q[1]-p[1]);b.poly([(0,0,-1.6),(l,0,-1.6),(l,0,H-.3),(0,0,H-.3)],'putz',WE);b.box(-.06,l+.06,-.08,.2,H-.34,H+.08,'lack_matt',srgb('#e3e4e2'),bev=.015)
        with b.at(frame((L,0,0),(0,1,0))):
            wort(b,3.0,H-1.5,2.4,1.2,'dm',srgb('#fbfaf6'),DMB,0.,.60)
        b.poly([(0,0,H-.12),(L,0,H-.12),(L,D,H-.12),(0,D,H-.12)],'kies',srgb('#7c5448'))                                          # begruentes Flachdach, rotbraun (Luftbild)
        for x,y,h in((9.,13.5,.7),(4.6,14.6,.5),(30.,9.,.4)):b.cbox(x,y,H-.12,1.2,1.1,h,'lack_matt',HG,bev=.02)
        kol(b,0,L,0,D,-1.6,H);b.frei(sbox(-1.,-4.6,L+1.,D+1.))
    with b.at(None,'nah'):treppe(b,r)
    einfahrt(b);dm_mast(b);ortsplan(b)
    return schreibe(b,'dm')
def treppe(b,r):
    """Betontreppe vom Gehweg zum Parkplatz, abgetreppte Winkelsteine, Edelstahl-Handlauf, Rosenbeet"""
    F_=np.array([-127.75,465.05]);t=unit((-.438,-.899));w=np.array([-.899,.438]);wx=lambda x,y:F_+t[:2]*x+w*y;bh=lambda x,y:float(hoehe(*wx(x,y)))-b.o[1]+min(.48,max(0.,.48-.16*y));z0=bh(0,0)-.02;bz=lambda x,y:bh(x,y)-z0
    # bh = gebauter Boden: Gehweg an der Mauer 48 cm ueber dem DGM, 3 m dahinter gleich (gemessen in t_11_19). Frueher rief bz() b.boden() im gedrehten Rahmen auf: das Rosenbeet hing 2 m hoch in der Luft
    with b.at(lage(b,F_,t,z0)):
        zt=max(.5,bz(0,2.1));n=max(4,int(round(zt/.155)));h=zt/n;tr=.31;B=.78
        for i in range(n):b.box(-B,B,.06+i*tr,.06+n*tr+.5 if i==n-1 else .06+(i+1)*tr+.02,-.5,(i+1)*h,'beton',srgb('#aaa79f'),bev=.012);b.box(-B,B,.055+i*tr,.10+i*tr,(i+1)*h-.004,(i+1)*h+.003,'lack_matt',srgb('#6d6b66'))
        # Wangen und Winkelsteine zur Strasse, nach aussen niedriger
        Lx=.06+n*tr
        for s in(-1,1):
            for y0,y1,q in((.0,Lx*.5,.52),(Lx*.5,Lx+.35,1.)):b.box(s*(B+.07)-.07,s*(B+.07)+.07,y0,y1,-.5,zt*q+.12,'beton',BET,bev=.012)
            for k,hh in enumerate((.60,.60,.44,.44) if s<0 else (.52,.52,.42)):x0=s*(B+.14)+s*k*1.0;b.box(min(x0,x0+s*.985),max(x0,x0+s*.985),.0,.13,-.5,min(zt+.05,hh),'beton',[v*r.uniform(.95,1.04) for v in BET],bev=.014);kol(b,min(x0,x0+s),max(x0,x0+s),0,.13,-.3,min(zt+.05,hh))
            b.zug(rund([V(s*(B-.06),.02,0),V(s*(B-.06),.02,.92),V(s*(B-.06),Lx,zt+.92),V(s*(B-.06),Lx+.45,zt+.92),V(s*(B-.06),Lx+.45,zt)],.10,4),.021,'metall',EDEL,8)
        # zweites Rohr am oberen Teil der Handlaeufe (Foto 6858)
        for s in(-1,1):b.rohr((s*(B-.06),Lx*.45,zt*.45+.50),(s*(B-.06),Lx+.45,zt+.50),.014,'metall',EDEL,7)
        # Rundrohr-Gelaender mit senkrechten Staeben oben am Parkplatz, laeuft hinter dem Wartehaus weiter (Foto 6855, 6858; Luftbild 05/2026)
        yg=lambda x:Lx+.35+max(0.,-1.-x)*.115;z=lambda x:max(bz(x,yg(x)),0.);XG=np.linspace(-11.6,-1.0,8)
        for x0,x1 in zip(XG,XG[1:]):
            b.rohr((x0,yg(x0),z(x0)+1.05),(x1,yg(x1),z(x1)+1.05),.024,'metall_matt',HG,8);b.rohr((x0,yg(x0),z(x0)+.86),(x1,yg(x1),z(x1)+.86),.014,'metall_matt',HG,6);b.rohr((x0,yg(x0),z(x0)+.12),(x1,yg(x1),z(x1)+.12),.014,'metall_matt',HG,6)
            b.rohr((x0,yg(x0),z(x0)-.1),(x0,yg(x0),z(x0)+1.05),.024,'metall_matt',HG,7,deckel=False)
            for i in range(1,12):x=x0+(x1-x0)*i/12;b.rohr((x,yg(x),z(x)+.12),(x,yg(x),z(x)+.86),.0065,'metall_matt',HG,4,deckel=False)
            kol(b,x0,x1,min(yg(x0),yg(x1))-.03,max(yg(x0),yg(x1))+.03,0,1.6)
        # Rosenbeet: dichte Straeucher vom Gehweg bis ans Gelaender, hinter den Winkelsteinen und suedlich davon bis zum Wartehaus (Fotos 6855, 6858)
        BE=[Polygon([(-8.3,.06),(-4.95,.06),(-4.95,.20),(-1.0,.20),(-1.0,Lx+.28),(-4.95,yg(-4.95)-.08),(-8.3,yg(-8.3)-.08)]),Polygon([(1.0,.20),(3.95,.20),(4.5,.4),(5.0,2.2),(1.0,2.2)])]
        for k,Q in enumerate(BE):
            ye=lambda x:Lx+.35 if k else yg(x);be=lambda x,y:bz(x,y)+.07+.16*math.sin(math.pi*min(1.,max(0.,y/ye(x))));belag(b,Q,'erde',be,srgb('#6d5a48'),raster=.9,kante=.1);x0,y0,x1,y1=Q.bounds
            for j,y in enumerate(np.arange(y0+.22,y1,.47)):
                for x in np.arange(x0+.2+(j%2)*.27,x1,.54):
                    p=(x+r.uniform(-.1,.1),y+r.uniform(-.09,.09))
                    if not Q.buffer(-.1).contains(Point(p)):continue
                    q=r.uniform(.37,.50);strauch(b,*p,be(*p)-.06,q,r,c=(.70,.52,.92))      # stumpfes Olivgruen wie auf Foto 6858, nicht rasengruen
                    if r.random()<(.62 if k==0 else .25):
                        for _ in range(r.choice((2,3,5))):n=unit((r.gauss(0,1),r.gauss(-.6,.7),r.gauss(.7,.5)));bluete(b,V(*p,be(*p)-.06+q*.62)+n*q*r.uniform(1.05,1.35),n,r.uniform(.07,.105),srgb(r.choice(('#e7b3ae','#dc949a','#f0d2c8','#e2a3a0'))))
        b.frei(sbox(-8.6,-.05,5.1,Lx+.9));b.frei(sbox(-1.1,-.4,1.1,Lx+1.2))
        with b.at(None,'kol_concrete'):b.poly([(-B,.0,0),(B,.0,0),(B,Lx,zt),(-B,Lx,zt)],'k')                                           # als Rampe befahrbar
def ortsplan(b):
    """Ortsplan-Tafel auf dem Gruenstreifen suedlich der Einfahrt (OSM: Karte der Gemeinde). Foto 6858 zeigt die Rueckseite: grauer Metallrahmen mit Querlatten. Lage aus dem Foto (rechte Kante 5 Grad, linke 14 Grad links der Bildmitte) und dem Luftbild 05/2026: 2,6 m breit, Latten von 1,15 bis 2,45 m, weit neben dem Radweg"""
    x,z=-132.7,459.6;p=b.W(x,z);g_=float(b.boden(p[:2]));w=2.6;GR_=srgb('#7f868d');GH=srgb('#a9b0b6')
    with b.at(lage(b,(x,z),(-1.,0.),g_)),b.at(None,'nah'):
        for u in(-w/2,w/2):b.box(u-.05,u+.05,-.05,.05,-.4,2.52,'lack_matt',GR_,bev=.008)
        b.box(-w/2,w/2,-.075,-.05,1.12,2.45,'lack_matt',srgb('#e7e8e4'),bev=.005);b.box(-w/2-.04,w/2+.04,-.09,.03,2.45,2.52,'lack_matt',GR_,bev=.006)
        for i in range(6):v=1.15+i*.215;b.box(-w/2,w/2,-.05,-.02,v,v+.165,'lack_matt',GH,bev=.004)
        tafel(b,'stadtplan',-.64,.64,1.17,2.40,-.080)
        kol(b,-w/2,w/2,-.12,.08,0,2.5)
    b.frei(shapely.geometry.Point(p[0],p[1]).buffer(1.2))
def einfahrt(b):
    """Breite Tafel am Hang vor dem Edeka: drei Felder, darunter Einfahrt (Foto 6862)"""
    x,z=-137.9,449.6;p=b.W(x,z);g_=float(b.boden(p[:2]))-.25;w=5.0   # Lage und Drehung aus Foto 6862 zurueckgerechnet: rechter Pfosten naeher an der Strasse, Tafel quer zum Radweg
    with b.at(lage(b,(x,z),(.996,-.087),g_)):
        zl=[float(hoehe(x+.996*u,z-.087*u))-b.o[1]-g_ for u in(-2.2,2.2)]   # nicht b.boden(): das rechnet im gedrehten Rahmen
        for u,zz in zip((-2.2,2.2),zl):b.box(u-.06,u+.06,-.06,.06,zz-.4,3.55,'lack_matt',HG,bev=.008);kol(b,u-.1,u+.1,-.1,.1,zz-.3,2.)
        b.box(-w/2,w/2,-.09,.05,1.62,3.55,'lack_matt',srgb('#c9cccd'),bev=.015);b.poly([(-w/2+.05,-.092,1.67),(w/2-.05,-.092,1.67),(w/2-.05,-.092,2.18),(-w/2+.05,-.092,2.18)],'lack_matt',srgb('#b9bdc1'));b.poly([(-w/2+.05,-.092,2.2),(w/2-.05,-.092,2.2),(w/2-.05,-.092,3.5),(-w/2+.05,-.092,3.5)],'lack_matt',srgb('#dfe1e2'))
        for u,t,gr,sc,k in((-1.55,'Edeka',GELB,EDB,.235),(0.,'Lidl',BLAU,GELB,.36),(1.55,'dm',srgb('#dfe1e2'),DMB,.52)):b.box(u-.48,u+.48,-.105,-.09,2.37,3.33,'leucht_weich',gr);b.text(t,k,'lack_matt',sc,.008,'Inter-Bold',x=u,y=-.106,z=2.85-k*.36)
        b.text('Einfahrt',.27,'lack_matt',srgb('#33383d'),.006,'Inter-Medium',x=-.95,y=-.094,z=1.82);b.text('Herzlich willkommen',.13,'lack_matt',srgb('#33383d'),.006,'Inter-Medium',x=.95,y=-.094,z=1.86)
        for k in(0,1):u=-2.2+k*.26;b.poly([(u,-.095,1.925),(u+.20,-.095,1.80),(u+.20,-.095,2.05)],'lack_matt',srgb('#33383d'))
        b.box(2.0,2.36,-.10,-.09,1.74,2.10,'lack_matt',srgb('#1a56a8'));b.text('P',.26,'lack_matt',(1,1,1),.006,'Inter-Bold',x=2.18,y=-.101,z=1.83)
def dm_mast(b):
    """Weisser Mast an der Treppe: schmaler geschwungener Schaft, oben breiter (Fotos 6849-6858, 2025)"""
    x,z=-130.5,463.3;p=b.W(x,z);g_=float(b.boden(p[:2]));RO=srgb('#e9cfca')
    with b.at(lage(b,(x,z),(.83,-.56),g_)):
        Z=np.linspace(0,7.4,22);br=lambda q:.46+.50*max(0,(q-3.6)/3.8)**1.7 if q>3.6 else .46+.12*((3.6-q)/3.6)**2;ver=lambda q:.16*math.sin(q/7.4*math.pi)
        P=Polygon([(ver(q)-br(q),q) for q in Z]+[(ver(q)+br(q)*1.0,q) for q in Z[::-1]])
        with b.at(T(0,-.16,0)):b.platte(P,.32,'lack',RO)
        b.box(-.8,.8,-.35,.35,-.5,.06,'beton',BET,bev=.02)
        for s in(0,180):
            with b.at(T(0,0,0,s)):v=ver(6.4)*(1 if s==0 else -1);b.box(v-.80,v+.80,-.19,-.16,5.55,7.1,'leucht_weich',srgb('#fbfaf6'),bev=.02);b.text('dm',.80,'leucht_weich',DMB,.012,'Inter-Bold',x=v,y=-.192,z=6.05);b.box(v-.55,v+.55,-.195,-.19,5.78,5.84,'lack',srgb('#b03040'))
        zylkol(b,0,0,-.3,.5,7.);b.licht((0,-1.4,6.2),'#ffffff',6.,1.,name='dm')
if __name__=='__main__':
    import sys
    for n in(sys.argv[1:] or ['lidl','dm']):dict(lidl=lidl,dm=dm)[n]()
