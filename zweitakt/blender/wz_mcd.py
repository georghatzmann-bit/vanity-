"""McDonald's Heimsheim: Gebaeude mit Innenraum, McDrive, Terrasse, Parkplatz, 60-m-Pylon. Lokal: x entlang Parkplatzseite (SW->NO), Front = -y."""
from wz_teile import *
WOOD=srgb('#b5803f');WOOD2=srgb('#a5713a');SOF=srgb('#c08a4c');PAN=srgb('#3b3e42');GRAU=srgb('#8d9094');WARM='#ffcf9a'
F0=.20                                                   # Oberkante Fussboden
zd=lambda x:5.7-1.2*x/13.5                               # Dachflaeche Pavillon
def paneel(b,x0,x1,z0,z1,y,br=1.2,ho=.62,c=PAN,mat='lack_matt',t=.05):
    """Kassettenfassade mit Schattenfugen"""
    b.poly([(x0,y,z0),(x1,y,z0),(x1,y,z1),(x0,y,z1)],'lack_matt',ANT2);nx=max(1,round((x1-x0)/br));nz=max(1,round((z1-z0)/ho));dx=(x1-x0)/nx;dz=(z1-z0)/nz;r=random.Random(int(x0*31+z0*7))
    for i in range(nx):
        for j in range(nz):k=r.uniform(.93,1.07);b.box(x0+i*dx+.006,x0+(i+1)*dx-.006,y-t,y,z0+j*dz+.006,z0+(j+1)*dz-.006,mat,[q*k for q in c],ohne='Y')
def schraegglas(b,x0,x1,zu,zo,teil=1.6,y=0.,t=.12,k1=2.75):
    """Glasfront mit schraeger Oberkante zo(x)"""
    n=round((x1-x0)/teil);xs=np.linspace(x0,x1,n+1)
    for i,x in enumerate(xs):
        a,e=max(x0,x-.035),min(x1,x+.035);b.poly([(a,y,zu),(e,y,zu),(e,y,zo(e)),(a,y,zo(a))],'lack',ANT);b.poly([(e,y+t,zu),(a,y+t,zu),(a,y+t,zo(a)),(e,y+t,zo(e))],'lack',ANT);b.poly([(a,y+t,zu),(a,y,zu),(a,y,zo(a)),(a,y+t,zo(a))],'lack',ANT);b.poly([(e,y,zu),(e,y+t,zu),(e,y+t,zo(e)),(e,y,zo(e))],'lack',ANT)
    b.box(x0,x1,y+.01,y+t-.01,zu,zu+.07,'lack',ANT);b.box(x0,x1,y+.01,y+t-.01,k1-.035,k1+.035,'lack',ANT)
    for i in range(n):
        a,e=xs[i],xs[i+1];b.poly([(a,y+.01,zo(a)-.08),(e,y+.01,zo(e)-.08),(e,y+.01,zo(e)),(a,y+.01,zo(a))],'lack',ANT);b.poly([(a,y+.05,zu),(e,y+.05,zu),(e,y+.05,zo(e)),(a,y+.05,zo(a))],'glas_klar')
        with b.at(None,'fern'):b.poly([(a,y+.045,zu),(e,y+.045,zu),(e,y+.045,zo(e)),(a,y+.045,zo(a))],'glas_fern')
def em(b,h,t=.14,licht=True):
    """Goldenes M als Leuchtkoerper"""
    M=bogen_m(h);b.platte(M,t*.25,'plastik_licht',GOLD,matr='lack');
    with b.at(T(0,t*.25,0)):b.platte(M.buffer(-.012*h),t*.75,'lack',srgb('#c98f00'),rueck=True)
def klima(b,x,y,z,l,w,h,r):
    with b.at(T(x,y,z)):
        b.box(-l/2,l/2,-w/2,w/2,.12,h,'lack_matt',GRAU,bev=.03);b.box(-l/2+.1,l/2-.1,-w/2+.1,w/2-.1,0,.12,'lack_matt',ANT2)
        for k in range(max(1,int(l/1.1))):
            cx=-l/2+(k+.5)*l/max(1,int(l/1.1));b.dreh([(.40,h),(.42,h+.10),(.36,h+.10),(.36,h+.03)],'lack_matt',ANT2,18,(cx,0,0));b.poly([(cx+.36*math.cos(t),.36*math.sin(t),h+.032) for t in np.linspace(0,2*np.pi,15)[:-1]],'lack_matt',ANT2)
        for i in range(8):b.box(-l/2-.012,-l/2,-w/2+.12,w/2-.12,.25+i*(h-.4)/8,.29+i*(h-.4)/8,'lack_matt',ANT2)
def gebaeude(b):
    r=random.Random(7)
    # Sockelplatte / Innenboden
    b.box(-.02,41.67,-.02,12.22,-.6,F0-.02,'beton',srgb('#6d6b67'))
    # ---- Pavillon: Dach mit Ueberstand, Holzuntersicht
    X0,X1,Y0,Y1=-1.25,13.55,-1.15,13.35;n=6
    P=lambda x,y,d=0:(x,y,zd(x)+d)
    b.poly([P(X0,Y0),P(X1,Y0),P(X1,Y1),P(X0,Y1)],'lack_matt',srgb('#3a3c3f'));
    for a,e in(((X0,Y0),(X1,Y0)),((X1,Y0),(X1,Y1)),((X1,Y1),(X0,Y1)),((X0,Y1),(X0,Y0))):
        o=unit(V(e[1]-a[1],a[0]-e[0]))*.0;b.poly([P(*a,-.36),P(*e,-.36),P(*e,.05),P(*a,.05)],'lack',PAN)
        q=unit(V(e[0]-a[0],e[1]-a[1]));nn=V(q[1],-q[0])*.012;b.poly([(a[0]+nn[0],a[1]+nn[1],zd(a[0])-.33),(e[0]+nn[0],e[1]+nn[1],zd(e[0])-.33),(e[0]+nn[0],e[1]+nn[1],zd(e[0])-.285),(a[0]+nn[0],a[1]+nn[1],zd(a[0])-.285)],'plastik_licht',GOLD)
    b.poly([P(X0+.1,Y0+.1,.05),P(X0,Y0,.05),P(X1,Y0,.05),P(X1,Y0+.1,.05)],'lack',PAN)
    b.poly([P(X0,Y1,-.36),P(X1,Y1,-.36),P(X1,Y0,-.36),P(X0,Y0,-.36)],'lack_matt',srgb('#2a2118'))
    nl=int((Y1-Y0)/.125)
    for i in range(nl):                                       # Holzlamellen-Untersicht laeuft von aussen nach innen durch
        y=Y0+.08+i*(Y1-Y0-.16)/(nl-1);k=r.uniform(.8,1.12);c=[q*k for q in SOF];a,e=y-.045,y+.045;z=lambda x:zd(x)-.40
        for xa,xe,t_ in((X0+.05,.0,None),(.12,13.4,'innen')) if .1<y<12.1 else ((X0+.05,X1-.05,None),):
            with b.at(None,t_):b.poly([(xa,e,z(xa)),(xe,e,z(xe)),(xe,a,z(xe)),(xa,a,z(xa))],'holz_lamelle',c);b.poly([(xa,a,z(xa)),(xe,a,z(xe)),(xe,a,z(xe)+.04),(xa,a,z(xa)+.04)],'holz_lamelle',c);b.poly([(xe,e,z(xe)),(xa,e,z(xa)),(xa,e,z(xa)+.04),(xe,e,z(xe)+.04)],'holz_lamelle',c)
    zo=lambda x:zd(x)-.37
    schraegglas(b,0,13.2,F0,zo)
    with b.at(T(13.2,12.2,0,180)):schraegglas(b,0,13.2,F0,lambda x:zo(13.2-x))
    with b.at(T(0,12.2,0,-90)):                               # Westseite, x' laeuft von Nord nach Sued
        schraegglas(b,.0,12.2,F0,lambda x:zo(0),teil=1.74)
        with b.at(T(6.1,-.42,2.98)):em(b,1.35)
        b.box(5.2,7.0,-.10,.0,3.1,3.16,'lack',ANT);b.box(5.2,7.0,-.10,.0,4.1,4.16,'lack',ANT)
    for x in(.35,6.4,12.7):
        for y in(.38,11.82):b.rohr((x,y,F0),(x,y,zo(x)),.085,'lack',ANT,14,deckel=False)
    # Solar auf dem Pavillon
    ph=math.degrees(math.atan2(1.2,13.5))
    for k in range(4):
        for j in range(5):
            x=.4+k*2.85;y=1.2+j*2.05
            with b.at(T(x,y,zd(x)+.10,0,0,ph)):b.poly([(0,0,.04),(1.7,0,.04),(1.7,1.0,.04),(0,1.0,.04)],'solar',uv=[(0,0),(0,1.7),(1,1.7),(1,0)]);b.box(0,1.7,0,1.,0,.036,'metall',ohne='Z')
            with b.at(T(x,y+1.01,zd(x)+.10,0,0,ph)):b.poly([(0,0,.04),(1.7,0,.04),(1.7,1.0,.04),(0,1.0,.04)],'solar',uv=[(0,0),(0,1.7),(1,1.7),(1,0)]);b.box(0,1.7,0,1.,0,.036,'metall',ohne='Z')
    # ---- Hauptbau: Attika, Dach
    A=5.1
    b.prisma([(13.5,0),(41.65,0),(41.65,12.2),(13.5,12.2)],4.3,4.35,'kies',srgb('#8f8a80'),oben='kies',seiten=False)
    def seite(M,L,z0,abz=()):
        with b.at(M):paneel(b,0,L,z0,A,0,1.35,.63);b.box(-.05,L+.05,-.10,.32,A,A+.05,'lack',ANT);b.poly([(L,.3,4.3),(0,.3,4.3),(0,.3,A),(L,.3,A)],'lack_matt',GRAU)
    seite(T(13.5,0,0),28.15,3.8);seite(T(41.65,0,0,90),12.2,3.8);seite(T(41.65,12.2,0,180),28.15,3.8);seite(T(13.5,12.2,0,-90),12.2,4.2)
    for y in range(4):
        for k in range(4):
            x=15.0+k*2.2
            with b.at(T(x,1.6+y*2.6,4.42,0,0,-12)):b.poly([(0,0,.10),(1.7,0,.10),(1.7,1.,.10),(0,1.,.10)],'solar',uv=[(0,0),(0,1.7),(1,1.7),(1,0)]);b.poly([(0,1.01,.10),(1.7,1.01,.10),(1.7,2.01,.10),(0,2.01,.10)],'solar',uv=[(0,0),(0,1.7),(1,1.7),(1,0)]);b.box(0,1.7,0,2.01,.03,.095,'metall',ohne='Z')
    for x,y,l,w,h in((33.5,3.,3.4,1.9,1.35),(37.8,3.2,2.4,2.2,1.5),(34.,8.6,2.2,1.6,1.1),(38.2,8.8,3.,2.,1.4)):klima(b,x,y,4.35,l,w,h,r)
    for x,y in((30.4,8.),(31.6,9.2)):b.dreh([(.35,4.35),(.35,5.2),(.5,5.25),(.52,5.55),(.3,5.62),(0,5.62)],'metall',None,18,(x,y,0))
    b.zug(rund([V(33.,5.5,4.7),V(31.,5.5,4.7),V(31.,7.8,4.7)],.4),.17,'metall',None,10)
    for M,L in((T(31.8,.55,5.1),9.5),(T(41.1,.55,5.1,90),11.1),(T(41.3,11.65,5.1,180),9.5),(T(31.8,11.6,5.1,-90),11.1)):
        with b.at(M):
            for i in range(9):b.box(0,L,-.03,.03,.08+i*.115,.145+i*.115,'lack_matt',ANT)
            for x in np.linspace(.05,L-.05,6):b.box(x-.03,x+.03,.03,.09,-.8,1.12,'lack_matt',ANT2)
    # ---- Front Hauptbau
    b.box(13.2,13.62,0,.35,F0-.5,4.3,'lack',ANT)
    # Eingangsportal aus Holz
    for xa,xe in((13.25,13.65),(16.6,17.0)):b.box(xa,xe,-1.75,.05,-.3,3.98,'holz_lamelle',WOOD,bev=.02)
    b.box(13.25,17.,-1.75,.05,3.55,3.98,'holz_lamelle',WOOD,bev=.02);b.box(13.7,16.55,-1.72,-1.66,3.52,3.555,'plastik_licht',GOLD)
    for x in(14.4,15.1,15.8):b.dreh([(.07,3.545),(.075,3.55)],'lack',ANT,14,(x,-.8,0));b.poly([(x+.06*math.cos(t),-.8+.06*math.sin(t),3.547) for t in np.linspace(0,-2*np.pi,13)[:-1]],'leucht_nacht',srgb('#ffe2b8'))
    verglasung(b,13.65,16.6,F0,3.55,.0,teil=.98,kaempfer=(2.45,),tuer=(14.15,16.1,2.45))
    for s,x in((-1,15.09),(1,15.16)):                          # Tuerfluegel
        xa,xe=(x-.93,x) if s<0 else (x,x+.93)
        for q in((xa,xa+.06,F0,2.42),(xe-.06,xe,F0,2.42),(xa,xe,F0,F0+.10),(xa,xe,2.34,2.42)):b.box(q[0],q[1],.10,.15,q[2],q[3],'lack',ANT)
        b.poly([(xa,.125,F0),(xe,.125,F0),(xe,.125,2.42),(xa,.125,2.42)],'glas_klar');gx=xe-.13 if s<0 else xa+.13;b.zug([V(gx,.04,1.0),V(gx,.04,1.75)],.016,'chrom',None,8);b.rohr((gx,.04,1.05),(gx,.11,1.05),.01,'chrom');b.rohr((gx,.04,1.7),(gx,.11,1.7),.01,'chrom')
        tafel(b,'mcd_zeiten',xa+.33,xa+.33+.33,1.35,1.79,.096)
    b.text("Willkommen",.16,'lack',(1,1,1),.012,'Inter-Bold',x=15.12,y=-1.75,z=3.69)
    # Holzturm mit M
    b.box(17.05,20.6,-.62,.6,-.4,6.7,'lack_matt',ANT2);lamellen(b,17.05,20.6,-.05,6.7,-.62,WOOD,.128,.062,.085,hinter=None,r=r)
    with b.at(T(20.6,-.62,0,90)):lamellen(b,0,1.22,-.05,6.7,0,WOOD,.128,.062,.085,hinter=None,r=r)
    with b.at(T(17.05,.6,0,-90)):lamellen(b,0,1.22,-.05,6.7,0,WOOD,.128,.062,.085,hinter=None,r=r)
    b.box(16.95,20.72,-.73,.70,6.7,6.76,'lack',ANT)
    with b.at(T(18.83,-.98,3.75)):em(b,2.15,.20)
    for z in(4.3,5.2):b.box(17.9,19.75,-.80,-.71,z,z+.05,'lack',ANT)
    b.licht((18.83,-1.7,4.7),'#ffb52e',7.,1.6,name='m')
    for x in(17.5,18.83,20.15):b.dreh([(.06,F0),(.07,F0+.03),(.05,F0+.05)],'lack',ANT2,12,(x,-1.0,0));b.poly([(x+.045*math.cos(t),-1.+.045*math.sin(t),F0+.052) for t in np.linspace(0,2*np.pi,11)[:-1]],'leucht_nacht',srgb('#ffdca8'))
    b.licht((18.83,-1.15,.4),'#ffd9a6',7.5,3.2,'spot',(18.83,-.7,5.),50,'turm')
    # Glasfront Theke
    verglasung(b,20.6,29.0,F0,3.5,.0,teil=1.4,kaempfer=(2.75,))
    # Metallteil mit Plakaten
    paneel(b,29.,41.65,-.4,3.8,0.,1.35,.60)
    for k,x in enumerate((30.7,33.1,35.5)):
        b.box(x-.68,x+.68,-.16,-.05,.95,2.80,'lack',ANT2,bev=.012);tafel(b,f'mcd_plakat{k}',x-.6,x+.6,1.035,2.715,-.164,'schilder_licht');b.box(x-.6,x+.6,-.30,-.10,2.86,2.90,'lack',ANT)
    b.box(38.1,39.2,-.075,-.045,F0,2.35,'lack',srgb('#3b3e42'),bev=.01);b.box(39.0,39.06,-.13,-.075,1.15,1.28,'chrom');b.box(37.95,39.35,-.55,-.05,2.5,2.56,'lack',ANT);b.box(38.5,38.8,-.12,-.05,2.62,2.70,'leucht_nacht',srgb('#fff0d8'))
    # Vordach mit Lichtkante
    b.box(16.9,41.75,-1.25,.0,3.52,3.80,'lack',PAN);b.box(20.7,41.75,-1.262,-1.25,3.545,3.585,'plastik_licht',GOLD);b.box(20.7,41.7,-1.18,-.05,3.505,3.52,'holz_lamelle',SOF)
    for x in np.arange(21.8,41,2.4):b.poly([(x+.07*math.cos(t),-.62+.07*math.sin(t),3.503) for t in np.linspace(0,-2*np.pi,13)[:-1]],'leucht_nacht',srgb('#ffe2b8'))
    for x in(23.,28.,33.,38.5):b.licht((x,-.62,3.45),WARM,8.,2.6,'spot',(x,-.9,0),62,'vordach')
    b.text("McDonald's",.62,'leucht_weich',(1,1,1),.07,'Inter-Bold',x=25.4,y=-.055,z=4.08,seite='lack',cs=None)
    b.text("McCafé",.42,'leucht_weich',srgb('#f1d6a8'),.06,'Lobster-Regular',x=38.6,y=-.055,z=4.14,seite='lack')
    # ---- Rueckseite (McDrive)
    with b.at(T(41.65,12.2,0,180)):                            # x' = 41.65-x
        fx=lambda x:41.65-x
        def erker(xa,xe,schild,nr):
            a,e=fx(xe),fx(xa)
            b.box(a,e,-1.25,0,-.4,.98,'lack_matt',PAN);b.box(a-.03,e+.03,-1.30,0,.98,1.04,'metall');b.box(a-.05,e+.05,-1.30,0,2.35,3.45,'lack_matt',PAN);b.box(a-.06,e+.06,-1.315,-1.30,2.37,2.41,'plastik_licht',GOLD)
            for x in(a+.03,e-.03,(a+e)/2):b.box(x-.03,x+.03,-1.25,-1.19,1.04,2.35,'lack',ANT)
            b.poly([(a,-1.22,1.04),(e,-1.22,1.04),(e,-1.22,2.35),(a,-1.22,2.35)],'glas_klar')
            for x,f in((a+.02,1),(e-.02,-1)):b.poly([(x,0,1.04),(x,-1.22,1.04),(x,-1.22,2.35),(x,0,2.35)][::f],'glas_klar')
            with b.at(None,'fern'):b.poly([(a,-1.21,1.04),(e,-1.21,1.04),(e,-1.21,2.35),(a,-1.21,2.35)],'glas_fern')
            tafel(b,schild,a+.45,a+.45+1.9,2.62,3.22,-1.304,'schilder_licht')
            b.box(a+.2,e-.2,-.85,-.25,1.02,1.06,'metall');b.box(a+.5,a+.95,-.8,-.72,1.06,1.42,'lack',ANT2);tafel(b,'mcd_terminal',a+.53,a+.92,1.09,1.39,-.81,'schilder_an')
            b.licht(((a+e)/2,-.4,2.2),'#ffe0b5',5.5,1.8,name='erker',tag=.5);b.licht(((a+e)/2,-1.6,2.9),WARM,7,2.2,'spot',((a+e)/2,-2.6,0),65,'fenster')
            kol(b,a,e,-1.25,0,0,3.4)
        erker(27.6,30.6,'mcd_f1',1);erker(17.1,20.1,'mcd_f2',2)
        A_=[(0,fx(30.6)),(fx(27.6),fx(20.1)),(fx(17.1),fx(13.5))]
        paneel(b,A_[0][0],A_[0][1],-.4,3.8,0,1.35,.60);paneel(b,A_[2][0],A_[2][1],-.4,3.8,0,1.35,.60);paneel(b,A_[1][0],A_[1][1],-.4,.95,0,1.35,.6);lamellen(b,A_[1][0],A_[1][1],.95,3.8,0,WOOD2,.12,.058,.07,r=r)
        for a,e in((fx(30.6),fx(27.6)),(fx(20.1),fx(17.1))):paneel(b,a,e,3.45,3.8,0,1.5,.35)
        with b.at(T((A_[1][0]+A_[1][1])/2-1.8,-.16,1.7)):em(b,1.25)
        b.text('McDrive',.46,'leucht_weich',(1,1,1),.06,'Inter-Bold',x=(A_[1][0]+A_[1][1])/2+1.1,y=-.10,z=2.05,seite='lack')
        b.licht(((A_[1][0]+A_[1][1])/2,-1.6,2.4),'#ffc864',7,1.2,name='m')
        b.box(1.6,2.7,-.075,-.04,F0,2.4,'lack',srgb('#3b3e42'),bev=.01);b.box(4.2,5.6,-.09,-.04,1.6,2.7,'lack_matt',ANT2)
        for i in range(12):b.box(4.25,5.55,-.12,-.05,1.65+i*.085,1.70+i*.085,'metall_matt',GRAU)
        b.zug([V(7.6,-.12,0),V(7.6,-.12,3.8)],.05,'metall_matt',ANT,8)
    # NO-Seite
    with b.at(T(41.65,0,0,90)):
        paneel(b,0,12.2,-.4,3.8,0,1.35,.60);b.box(3.,4.9,-.08,-.04,F0,2.5,'lack',srgb('#3b3e42'),bev=.01);b.box(3.94,3.96,-.085,-.07,F0,2.5,'lack',ANT2);b.box(3.75,3.80,-.14,-.08,1.1,1.25,'chrom');b.box(2.8,5.1,-.9,-.05,2.7,2.77,'lack',ANT);b.box(7.4,9.2,-.36,-.05,F0,1.9,'lack_matt',GRAU,bev=.015);tafel(b,'fw_frei',10.,11.5,1.7,2.2,-.075);b.licht((3.95,-1.2,2.6),WARM,7,2.2,'spot',(3.95,-1.6,0),65,'tuer')
    # Wand Pavillon/Hauptbau ueber Dach
    kol(b,0,41.65,0,.12,-.5,3.8);kol(b,0,41.65,12.08,12.2,-.5,3.8);kol(b,0,.12,0,12.2,-.5,3.8);kol(b,41.53,41.65,0,12.2,-.5,5.);kol(b,17.05,20.6,-.7,.6,-.4,6.7)
    for xa,xe in((13.25,13.65),(16.6,17.)):kol(b,xa,xe,-1.75,0,-.3,3.9)
    with b.at(None,'kol'):b.poly([P(X0,Y0),P(X1,Y0),P(X1,Y1),P(X0,Y1)],'k');b.poly([(13.5,-1.25,3.8),(41.7,-1.25,3.8),(41.7,0,3.8),(13.5,0,3.8)],'k');b.poly([(13.5,0,4.6),(41.65,0,4.6),(41.65,12.2,4.6),(13.5,12.2,4.6)],'k')
def innenraum(b):
    r=random.Random(11);W1=srgb('#e8e2d6');GR=srgb('#54575a')
    with b.at(None,'innen'):
        b.poly([(0.05,.08,F0),(27.,.08,F0),(27.,12.12,F0),(.05,12.12,F0)],'terrazzo',srgb('#a8a39a'))
        b.poly([(2.6,3.2,F0+.004),(10.8,3.2,F0+.004),(10.8,8.9,F0+.004),(2.6,8.9,F0+.004)],'parkett',srgb('#a87b4c'))
        # Waende
        zw=lambda x:zd(x)-.38
        def wa(p,q,z0,z1,mat,c):b.poly([(*p,z0),(*q,z0),(*q,z1),(*p,z1)],mat,c)
        wa((27.,3.),(27.,.1),F0,3.5,'putz',W1);wa((29.,.12),(20.6,.12),3.45,3.5,'lack_matt',ANT)
        wa((27.,8.2),(27.,3.),F0,3.5,'putz',W1)
        wa((16.5,8.2),(20.4,8.2),F0,3.5,'lack',srgb('#dedad2'));wa((23.8,8.2),(27.,8.2),F0,3.5,'lack',srgb('#dedad2'));wa((20.4,8.2),(23.8,8.2),2.35,3.5,'lack',srgb('#dedad2'))
        wa((20.4,10.6),(23.8,10.6),F0,2.6,'lack',srgb('#dedad2'));wa((20.4,8.2),(20.4,10.6),F0,2.6,'lack',srgb('#dedad2'));wa((23.8,10.6),(23.8,8.2),F0,2.6,'lack',srgb('#dedad2'));b.poly([(20.4,10.6,2.6),(23.8,10.6,2.6),(23.8,8.2,2.6),(20.4,8.2,2.6)],'leucht',srgb('#fff6e8'),flip=False)
        for i in range(3):b.box(20.7,23.5,10.1,10.55,.9+i*.5,.94+i*.5,'metall')
        for i in range(9):b.box(20.8+i*.3,21.02+i*.3,10.15,10.5,.94+(i%3)*.5,1.22+(i%3)*.5,'kunststoff',[srgb('#c9b38b'),srgb('#efeee9'),srgb('#b3262b')][i%3])
        # WC-Block mit Wandbild
        with b.at(T(13.45,12.1,0,-90)):b.poly([(0,0,F0),(4.6,0,F0),(4.6,0,4.12),(0,0,4.12)],'putz',W1);tafel(b,'mcd_wand',.35,4.35,1.05,2.72,-.02);b.box(.31,4.39,-.018,0,1.01,2.76,'holz_lamelle',WOOD)
        wa((13.45,7.5),(16.5,7.5),F0,3.5,'holz_lamelle',srgb('#c89a63'));wa((16.5,7.5),(16.5,8.2),F0,3.5,'putz',W1)
        for x in(14.2,15.5):b.box(x-.45,x+.45,7.44,7.5,F0,2.3,'lack',ANT,bev=.01);b.box(x+.30,x+.36,7.38,7.44,1.2,1.34,'chrom')
        # Decken
        b.poly([(13.45,12.1,3.5),(27.,12.1,3.5),(27.,.12,3.5),(13.45,.12,3.5)],'lack_matt',srgb('#dcd8d0'));wa((13.5,.15),(13.5,7.5),3.5,4.14,'lack_matt',srgb('#dcd8d0'))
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
    spur=LineString(rund([(41.,-9.3),(44.2,-9.1),(48.1,-4.3),(46.9,13.6),(38.5,16.8),(-11.,16.8)],5.5,8));LANE=spur.buffer(2.1,cap_style=2)
    HOF=unary_union([sbox(-12.2,-17.4,42.6,-1.85),sbox(-18.,-12.3,-12.,-6.5),LANE,Polygon([(42.,-13.5),(45.5,-13.0),(48.,-8.),(47.,-3.),(42.,-1.85)])])
    GEH=unary_union([sbox(-9.4,-1.75,43.6,14.75),]).difference(HOF.buffer(.12)).difference(Bx.buffer(-.05))
    WEGE=[sbox(11.55,-17.4,13.65,-12.2),sbox(26.65,-17.4,28.75,-12.2)]
    buchten=[];mark=[]
    for i in range(19):
        x=-7.6+i*2.5
        if x+2.5<=43 :buchten.append((x,-6.9,-1.95,1))
    for i in range(19):
        x=-7.6+i*2.5
        if any(w.bounds[0]-.2<x+1.25<w.bounds[2]+.2 for w in WEGE):continue
        buchten.append((x,-17.3,-12.3,-1))
    PF=unary_union([sbox(x,y0,x+2.5,y1) for x,y0,y1,_ in buchten]).buffer(.01);W=unary_union(WEGE)
    belag(b,HOF.difference(PF).difference(W),'asphalt',hz,None,kante=.5);belag(b,PF.difference(W),'pflaster',hz)
    belag(b,W,'platten',hz,srgb('#aaa59c'),dz=.02)
    b.frei(unary_union([HOF,GEH,Bx,sbox(-9.4,-1.85,48.,14.75)]).buffer(1.2,join_style=2))
    with b.at(None,'kol_asphalt'):belag(b,HOF,'k',hz,raster=4.,kante=.5)
    hg=lambda x,y:hz(x,y)+.12
    TER=sbox(-9.4,-.9,-.05,13.6).difference(HOF.buffer(.12));GEH=GEH.union(TER)
    HOLZ=sbox(-7.9,1.0,-1.5,11.2);belag(b,GEH.difference(HOLZ),'platten',hg,srgb('#a8a298'));
    for i in range(44):y=1.0+i*10.2/44;k=r.uniform(.8,1.1);b.box(-7.9,-1.5,y+.004,y+10.2/44-.004,.13,.215,'holz',[q*k for q in srgb('#8f6a48')],ohne='zY')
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
            if GEH.distance(Point(m))<.3 or m[0]<-17.9 or (m[0]<-10.9 and m[1]>10):continue
            if np.linalg.norm(e-a)>.05:bord(b,[e,a],lambda x,y:hz(x,y),.12,.10,'bordstein',srgb('#a8a59e'),1.0)
    b.teil='haupt'
    # Markierungen
    with b.at(None,'nah'):
        for x,y0,y1,s in buchten:linie(b,[(x,y0+.05),(x,y1-.05)],.10,hz)
        for x,y0,y1,s in buchten:
            nb=[q for q in buchten if q[1]==y0 and abs(q[0]-x-2.5)<.1]
            if not nb:linie(b,[(x+2.5,y0+.05),(x+2.5,y1-.05)],.10,hz)
        for x,w in((2.,0),(16.,0),(30.,0),(38.,0)):pfeil(b,x,-8.1,w,hz)
        for x in(8.,23.,35.):pfeil(b,x,-10.9,180,hz)
        for x in(34.,24.5,14.,2.,-8.):pfeil(b,x,16.8,180,hz,l=2.8)
        pfeil(b,47.75,-1.5,93,hz,l=2.8);bodentext(b,'McDrive',.95,(47.55,3.2,3),hz,strecken=1.35);bodentext(b,'M',.0001,(0,0,0),hz) if 0 else None
        gm=affine_transform(bogen_m(1.7),[1,0,0,1,45.2,-11.2]);belag(b,gm,'markierung',hz,srgb('#e0a400'),.013)
        linie(b,[(-9.8,14.8),(-9.8,18.8)],.45,hz,strich=None);linie(b,[(-17.,-9.4),(-17.,-6.7)],.45,hz)
        for x in np.arange(42.2,44.8,.5):linie(b,[(x,-1.95),(x+1.2,-5.2)],.14,hz) if x<43.6 else None
        for i in(1,2):                                                                                      # Behinderten-/Lade-Plaetze
            x=-7.6+(7+i)*2.5
        bodentext(b,'P',1.1,(-6.35,-5.2,0),hz);
        for x in(9.9,):bodentext(b,'Moped',.40,(x+1.25,-3.1,0),hz);bodentext(b,'& Roller',.36,(x+1.25,-3.75,0),hz)
    # Radbuegel und Mopedplatz
    with b.at(None,'nah'):
        for i in range(4):
            x=21.8+i*.95;b.zug(rund([V(x,-1.55,F0-.02),V(x,-1.55,1.0),V(x,-.75,1.0),V(x,-.75,F0-.02)],.18),.024,'metall',None,9)
    # ---- Gruen
    with b.at(None,'nah'):
        HG=lambda x,y:hz(x,y)-.02
        hecke(b,[(-11.5,20.2),(37.,20.2)],1.0,1.0,HG,'buchs',.75,3);hecke(b,[(49.9,12.),(50.8,-6.)],.9,1.0,HG,'buchs',.75,4);hecke(b,[(-9.7,-1.3),(-9.7,13.2)],.6,.85,HG,'buchs',1.,6)
        for xa,xe in((-11.6,11.2),(14.,26.3),(29.1,42.)):
            B_=sbox(xa,-20.4,xe,-17.5);belag(b,B_,'erde',hz,srgb('#a08a74'),dz=.03,kante=.25)
            for i in range(int((xe-xa)*2.6)):
                x,y=r.uniform(xa+.3,xe-.3),r.uniform(-20.1,-18.05);z=hz(x,y)+.03
                if r.random()<.55:grasbusch(b,x,y,z,r.uniform(.45,.95),r,4)
                else:busch(b,x,y,z,r.uniform(.22,.42),r,r.choice(['buchs','laub','bluete','buchs']))
    # ---- Terrasse
    with b.at(None,'nah'):
        G=srgb;h2=lambda x,y:.215
        for x,y,rz,c in((-6.2,2.7,0,'#d8641c'),(-3.1,2.7,0,'#4f7a3a'),(-6.2,6.1,0,'#d8641c'),(-3.1,6.1,0,'#d8641c'),(-6.2,9.5,0,'#4f7a3a'),(-3.1,9.5,0,'#d8641c')):aussentisch(b,x,y,rz,h2);schirm(b,x,y,.755,srgb(c),1.45,2.0)
        for x,y in((-8.35,.6),(-8.35,4.4),(-8.35,8.0),(-8.35,11.6),(-1.0,-.1)):kuebel(b,x,y,F0-.01,.6,.62,ANT,r.choice(['bluete','buchs','gras']),int(y*7+99))
        for y0,y1 in((1.2,3.9),(4.9,7.5),(8.5,11.1)):                                                     # Glas-Windschutz
            for y in(y0,y1):b.box(-8.38,-8.32,y-.03,y+.03,F0,1.25,'lack',ANT)
            b.poly([(-8.35,y1,.32),(-8.35,y0,.32),(-8.35,y0,1.2),(-8.35,y1,1.2)],'glas_klar');b.box(-8.38,-8.32,y0,y1,1.21,1.25,'lack',ANT)
        muelleimer(b,-.75,12.7,180,F0);muelleimer(b,11.9,-.55,0,F0);muelleimer(b,30.,-.7,0,F0)
        for x in(10.2,22.,36.8):kuebel(b,x,-.62,F0-.01,.62,.7,ANT,'gras' if x>30 else 'bluete',int(x))
        for x in(14.,16.2):kuebel(b,x,-2.25+.6,F0-.01,.0001,.0001) if 0 else None
    # ---- McDrive-Technik
    st(b,hz,r)
    # Poller vor Fenstern und Portal
    for x in(17.0,20.3,27.5,30.8):poller(b,x,13.75,F0-.02,.95)
    for x in(13.0,14.4,15.9,17.4):poller(b,x,-2.05+.45,F0-.02,.85,.045,ANT,False)
    # Leuchten
    for x,y,rz,a in((3.,-19.2,180,1),(20.2,-19.2,180,1),(37.5,-19.2,180,1),(-11.2,-.2,90,1),(44.6,-1.4+1.2,-90,1)):
        z=hz(x,y);lampe(b,x,y,z,6.5,rz,a,name='parkplatz',e=18.,r=20.);zylkol(b,x,y,z,.12,5.)
    for x in(-4.,10.,36.):z=hz(x,19.4);lampe(b,x,19.4,z,4.6,0,1,name='spur',e=9.,r=14.);zylkol(b,x,19.4,z,.12,4.)
    # Fahnen
    for x in(-10.6,-9.1,-7.6):z=hz(x,-19.);fahne(b,x,-19.,z,8.,'mcd_fahne');zylkol(b,x,-19.,z,.1,6.)
    # Hinweisschild Einfahrt
    for x,y,n,rz in((-13.2,-13.4,'mcd_einfahrt',-90),(-9.6,19.5,'mcd_ausfahrt',-90)):
        z=hz(x,y)
        with b.at(T(x,y,z,rz)):b.box(-.75,.75,-.06,.06,.45,.86,'lack',ANT,bev=.01);tafel(b,n,-.70,.70,.49,.81,-.064,'schilder_licht');b.box(-.6,-.5,-.04,.04,0,.45,'lack',ANT);b.box(.5,.6,-.04,.04,0,.45,'lack',ANT)
    # Container-Einhausung
    with b.at(T(44.4,7.,hz(44.4,7.))):lamellen(b,-1.5,.9,.1,1.9,-1.3,WOOD2,.14,.1,.04);kol(b,-1.5,.9,-1.36,1.3,0,1.9);
    with b.at(T(44.4,7.,hz(44.4,7.))):
        for M in(T(.9,-1.3,0,90),T(.9,1.3,0,180)):
            with b.at(M):lamellen(b,0,2.6 if M[0,3]>.8 and abs(M[0,0])<.1 else 2.4,.1,1.9,0,WOOD2,.14,.1,.04)
    spots={'mcdonalds':(11.2,-4.3,(0,1)),'mcdonalds_2':(13.7,-4.3,(0,1)),'mcdonalds_3':(8.7,-4.3,(0,1)),'mcdrive':(33.,16.8,(-1,0))}
    for k,(x,y,d) in spots.items():b.spot(k,(x,y,hz(x,y)),d)
def st(b,hz,r):
    """Hoehenbegrenzer, Bestellpunkt, Menuetafeln"""
    # Hoehenbegrenzer am Spurbeginn (quer zur Spur, Fahrtrichtung +y)
    z=hz(48,-2.6)
    with b.at(T(47.9,-3.2,z,3)):
        b.dreh([(.16,-.3),(.16,.06),(.11,.08),(.10,3.35),(0,3.36)],'lack',ANT,16,(2.75,0,0));b.box(-2.3,2.9,-.09,.09,3.1,3.34,'lack',ANT,bev=.02);tafel(b,'mcd_hoehe',-2.2,.9,3.115,3.325,-.094,'schilder_licht')
        for x in(-1.9,.6):b.rohr((x,0,3.1),(x,0,2.86),.008,'chrom');
        b.dreh([(.0,-2.2),(.055,-2.2),(.055,.8),(0,.8)],'lack',GOLD,14) if 0 else None
        b.rohr((-2.15,0,2.82),(.85,0,2.82),.055,'lack',GOLD,14)
        for i in range(6):a=-2.1+i*.5;b.rohr((a,0,2.82),(a+.22,0,2.82),.0565,'lack',ANT2,14,deckel=False)
        with b.at(T(2.75,-.02,3.36)):em(b,.8,.12)
        zylkol(b,2.75,0,0,.12,3.3)
    # Bestellinsel rechts der Spur (Fahrer sitzt links -> Station an der Innenseite)
    x0=44.05;y0=10.4;z=hz(x0,y0)
    with b.at(T(x0,y0,z,0)):
        b.box(-.55,.62,-2.6,2.6,-.2,.13,'bordstein',srgb('#b0ada6'),bev=.02);kol(b,-.45,.5,-.4,.5,0,2.2)
        with b.at(T(.32,0,.13,90)):                                 # Front zeigt zur Spur (+x)
            b.box(-.36,.36,0,.24,0,2.15,'lack',ANT,bev=.03);tafel(b,'mcd_hier',-.32,.32,1.86,2.04,-.004,'schilder_licht');tafel(b,'mcd_terminal',-.27,.27,1.06,1.735,-.004,'schilder_an');b.box(-.31,.31,-.01,0,1.02,1.78,'lack',ANT2);tafel(b,'mcd_terminal',-.27,.27,1.06,1.735,-.014,'schilder_an')
            for i in range(5):b.box(-.18,.18,-.008,0,.72+i*.04,.74+i*.04,'metall')
            b.box(-.36,.36,.0,.24,2.15,2.19,'plastik_licht',GOLD)
            b.box(-1.3,.9,-1.6,.5,2.86,3.02,'lack',PAN,bev=.03);b.box(-1.28,.88,-1.615,-1.6,2.88,2.93,'plastik_licht',GOLD);b.rohr((.1,.3,0),(.1,.3,2.9),.075,'lack',ANT,14);b.box(-1.2,.8,-1.5,.4,2.845,2.86,'holz_lamelle',SOF);b.poly([(-.6,-.4,2.843),(-.6,-1.1,2.843),(.3,-1.1,2.843),(.3,-.4,2.843)],'leucht_nacht',srgb('#fff0d8'),flip=False);b.licht((-.2,-.75,2.7),'#fff0d8',7,3.,'spot',(-.2,-1.2,0),65,'bestellen')
        with b.at(T(-.02,-1.95,.13,72)):                            # Vor-Menue
            pass
    for (x,y,rz,ns) in((44.25,14.15,58,(0,1,2)),(44.35,2.6,80,(2,))):    # digitale Tafeln
        z=hz(x,y)
        with b.at(T(x,y,z,rz)):
            n=len(ns);w=.86;L=n*w+.12;b.box(-L/2,L/2,0,.18,.72,2.42,'lack',ANT,bev=.02);b.box(-L/2,L/2,-.01,.19,2.42,2.47,'plastik_licht',GOLD)
            for i,k in enumerate(ns):tafel(b,f'mcd_drive{k}',-L/2+.06+i*w+.02,-L/2+.06+(i+1)*w-.02,.79,2.36-.0,-.004,'schilder_an')
            for q in((-L/2+.25,L/2-.25) if n>1 else (0,)):b.box(q-.06,q+.06,.04,.14,-.2,.72,'lack',ANT)
            kol(b,-L/2,L/2,0,.18,0,2.4)
    with b.at(T(40.2,14.6,hz(40.2,14.6),180)):b.box(-1.0,1.0,-.03,.03,1.5,1.94,'lack',ANT);tafel(b,'mcd_drivepfeil',-.97,.97,1.505,1.935,-.034,'schilder_licht') if 0 else None
    z=hz(-9.,14.1)
    with b.at(T(-7.8,14.6,z,180)):b.box(-1.05,1.05,0,.06,.55,.95,'lack',ANT);tafel(b,'mcd_danke',-1.02,1.02,.56,.94,-.004,'schilder_licht');b.box(-.9,-.82,0,.06,0,.55,'lack',ANT);b.box(.82,.9,0,.06,0,.55,'lack',ANT)
    # Wegweiser McDrive am Parkplatz-Ende
    z=hz(43.2,-15.)
    with b.at(T(44.,-14.6,z,0)):b.box(-1.25,1.25,-.09,.09,1.15,1.72,'lack',ANT,bev=.02);tafel(b,'mcd_drivepfeil',-1.2,1.2,1.17,1.70,-.094,'schilder_licht');b.rohr((-.8,0,-.2),(-.8,0,1.2),.05,'lack',ANT);b.rohr((.8,0,-.2),(.8,0,1.2),.05,'lack',ANT)
def leiter(b):
    for k in range(105):
        zz=2.8+k*.5;R_=np.interp(zz,[0,18,18.1,38,38.1,56],[.78,.74,.66,.62,.55,.50])
        if k%2==0:b.rohr((-.2,R_+.20,zz),(.2,R_+.20,zz),.014,'metall',None,4,deckel=False)
        if k%6==0:b.zug([V(.36*math.cos(t),R_+.48+.36*math.sin(t),zz) for t in np.linspace(-.7,math.pi+.7,9)],.012,'metall',None,4)
def pylon(b,hz):
    """60 m hoher Autobahn-Pylon mit zwei grossen M"""
    x,y=-3.2,19.6;z=hz(x,y)-.05
    with b.at(T(x,y,z)):
        b.cbox(0,0,-.6,3.2,3.2,.85,'beton',srgb('#9b9890'),bev=.05);b.dreh([(1.05,.25),(1.05,.33),(.78,.35),(.74,18.),(.735,18.05),(.66,18.1),(.62,38.),(.55,38.05),(.50,56.)],'lack',srgb('#d9dbdd'),28)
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
        # Kopf: Rahmen, Kasten "McDrive", grosses M beidseitig
        b.cbox(0,0,48.2,7.0,.95,2.3,'lack',srgb('#b8101f'),bev=.06)
        b.cbox(0,0,50.6,1.6,.7,.5,'lack',srgb('#c2c5c8'))
        for rz in(0,180):
            with b.at(T(0,0,0,rz)):
                b.text('McDrive',1.05,'leucht_weich',(1,1,1),.06,'Inter-Bold',y=-.475,z=48.75,x=-.9,seite='lack');b.text('24h',.72,'plastik_licht',GOLD,.06,'Inter-ExtraBold',y=-.475,z=48.78,x=2.45,seite='lack')
                with b.at(T(0,-.42,51.0)):b.platte(bogen_m(5.9),.10,'plastik_licht',GOLD,rueck=False,matr='lack')
        with b.at(T(0,-.32,51.0)):b.platte(bogen_m(5.9),.64,'lack',srgb('#c98f00'),rueck=False)
        for q in(-2.4,2.4):b.box(q-.1,q+.1,-.15,.15,50.4,52.,'lack',srgb('#c2c5c8'))
        for q in(-1.5,1.5):b.dreh([(.10,56.9),(.10,57.05),(.07,57.18),(0,57.2)],'leucht_nacht',(1.,.02,.01),12,(q,0,0)) if 0 else None
        b.dreh([(.12,56.),(.12,56.3),(.09,56.5),(0,56.55)],'leucht_nacht',(1.,.03,.02),12)
        kol(b,-1.6,1.6,-1.6,1.6,-.5,.25);zylkol(b,0,0,.2,.8,12.)
        b.licht((0,-4.5,53.5),'#ffb52e',12,2.,name='pylon')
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
