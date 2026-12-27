"""McDonald's Heimsheim, Huelle nach dem Foto vom 10.05.2023, Luftbild 05/2026 und Oberflaechenmodell (DOM 1 m). So sieht er laut Auftraggeber auch nach dem Umbau 09/2026 aus:
dunkles Braungrau mit duennen gelben Linien, geschwungenes Metalldach (Suedecke 5,85 m, laeuft wellenfoermig auf 3,9 m aus), zwei schlichte gelbe Rahmen durch das Vordach
(Platz, Farbe und Hoehe der echten Bauteile, eckig und ohne Bildmarke), Name ueberall als Wort in Inter, Holzblock an der Ecke ohne Schrift, gruener McDrive-Galgen "Autoschalter", rundes weisses Dach am Bestellpunkt. Lokal: x entlang Parkplatzseite (SW->NO), Front = -y."""
from wz_teile import *
from wz_garten import *
WAND='#7B6C5B'                                           # Wandfarbe: diese EINE Zeile aendern, wenn der Laden umgestrichen wird
from scipy.interpolate import PchipInterpolator
WOOD=srgb('#b5803f');WOOD2=srgb('#a5713a');SOF=srgb('#c08a4c');PAN=srgb('#4b4d4f');GRAU=srgb('#8d9094');WARM='#ffcf9a'
PUTZ=srgb(WAND);SOCKEL=[q*.62 for q in PUTZ];LINIE=srgb('#d9b04a');DACH=srgb('#c3c7ca');UNTER=srgb('#6f6d6a');HPL=srgb('#bd7a42');ALU=srgb('#7f8386');BRAUN=srgb('#7c4129');GRUEN=srgb('#1d4a36');PFOSTEN=srgb('#7a4332');RAHMEN=srgb('#f0b90c')
F0=.20                                                   # Oberkante Fussboden
_Z=PchipInterpolator([-4,0,4,6,8,10,12,14,16,18,21,25,60],[5.88,5.85,5.76,5.64,5.40,5.02,4.66,4.40,4.22,4.11,3.99,3.92,3.92])
zd=lambda x:float(_Z(x))                                 # Oberkante Dach, nur von x abhaengig (so auch im DOM)
DD=.38                                                   # Dachdicke am Rand
def paneel(b,x0,x1,z0,z1,y,br=1.2,ho=.62,c=PAN,mat='lack_matt',t=.05,zo=None):
    """Kassettenfassade mit Schattenfugen; zo(x) = schraege Oberkante"""
    zo=zo or (lambda x:z1);b.poly([(x0,y,z0),(x1,y,z0),(x1,y,zo(x1)),(x0,y,zo(x0))],'lack_matt',ANT2);nx=max(1,round((x1-x0)/br));nz=max(1,round((z1-z0)/ho));dx=(x1-x0)/nx;dz=(z1-z0)/nz;r=random.Random(int(x0*31+z0*7))
    for i in range(nx):
        for j in range(nz):k=r.uniform(.93,1.07);b.box(x0+i*dx+.006,x0+(i+1)*dx-.006,y-t,y,z0+j*dz+.006,z0+(j+1)*dz-.006,mat,[q*k for q in c],ohne='Y')
def klima(b,x,y,z,l,w,h,r):
    with b.at(T(x,y,z)):
        b.box(-l/2,l/2,-w/2,w/2,.12,h,'lack_matt',GRAU,bev=.03);b.box(-l/2+.1,l/2-.1,-w/2+.1,w/2-.1,0,.12,'lack_matt',ANT2)
        for k in range(max(1,int(l/1.1))):
            cx=-l/2+(k+.5)*l/max(1,int(l/1.1));b.dreh([(.40,h),(.42,h+.10),(.36,h+.10),(.36,h+.03)],'lack_matt',ANT2,18,(cx,0,0));b.poly([(cx+.36*math.cos(t),.36*math.sin(t),h+.032) for t in np.linspace(0,2*np.pi,15)[:-1]],'lack_matt',ANT2)
        for i in range(8):b.box(-l/2-.012,-l/2,-w/2+.12,w/2-.12,.25+i*(h-.4)/8,.29+i*(h-.4)/8,'lack_matt',ANT2)
# ---------------------------------------------------------------- Bausteine der Huelle
def fassade(b,x0,x1,oben,loecher=(),linien=(1.12,2.24,3.36),d=.14):
    """Putzwand in der XZ-Ebene mit Oeffnungen (xa,xe,za,ze), dunklem Sockel und gelben Linien; oben(x) = Oberkante"""
    xs=np.linspace(x0,x1,max(2,int((x1-x0)/.7)));W=Polygon([(x0,-.5),(x1,-.5)]+[(x,oben(x)) for x in xs[::-1]]);H=unary_union([sbox(a,u,e,o) for a,e,u,o in loecher]) if loecher else Polygon()
    b.platte(W.difference(H),d,'putz',PUTZ)
    with b.at(T(0,-.03,0)):b.platte(sbox(x0-.03,-.5,x1+.03,.36).difference(H),.03,'putz',SOCKEL,rueck=False)
    for z in linien:
        L=sbox(x0-.012,z,x1+.012,z+.035).difference(H.buffer(.10,join_style=2)).intersection(W.buffer(.02))
        with b.at(T(0,-.014,0)):b.platte(L,.014,'lack',LINIE,rueck=False)
def fenster(b,a,e,u,o,teil=1.35,k=(2.35,),tuer=None):
    """Alufenster in der Laibung, innen Lamellenrollo oben"""
    verglasung(b,a,e,u,o,.05,teil=teil,kaempfer=k,c=ALU,pr=.055,t=.09,tuer=tuer);b.box(a-.03,e+.03,-.035,.05,u-.035,u,'metall_matt',ALU) if u>F0+.1 else None
def blech(b,xs,y0,y1,dz,c,mat='lack_matt',unten=False):
    """Dachhaut ueber der Welle: Streifen je x, Kanten y0(x)..y1(x), Hoehe zd(x)+dz, weiche Normalen"""
    xs=np.asarray(xs,float);n=len(xs);s=-1. if unten else 1.;P=[];N=[]
    for x in xs:
        g_=(zd(x+.05)-zd(x-.05))/.1;q=unit(V(-g_,0,1))*s;P+=[(x,y0(x),zd(x)+dz),(x,y1(x),zd(x)+dz)];N+=[q,q]
    i=np.arange(n-1)*2;F=np.r_[np.c_[i,i+2,i+3],np.c_[i,i+3,i+1]];F=F[:,::-1] if unten else F;P=np.array(P);b.tris(P,np.array(N),P[:,:2].copy(),col(c),F,mat)
def blende(b,pf):
    """Dachrand entlang pf [(x,y)] (aussen = rechts der Laufrichtung): Blende, vorspringende Tropfkante, schmale Schattenfuge"""
    P=[V(*p) for p in pf]
    for i in range(len(P)-1):
        a,e=P[i],P[i+1]
        def nr(k):
            L=[]
            for q in(k-1,k):
                if 0<=q<len(P)-1:t=unit(P[q+1]-P[q]);L.append(V(t[1],-t[0]))
            m=unit(sum(L));return m/max(.5,float(m@L[0]))
        na,ne=nr(i),nr(i+1);q=lambda p,n_,o,z:(p[0]+n_[0]*o,p[1]+n_[1]*o,zd(p[0])+z)
        for (o0,z0),(o1,z1),m_,c_ in(((0,-DD),(0,-.12),'lack',DACH),((0,-.12),(.03,-.12),'lack_matt',ANT),((.03,-.12),(.035,.02),'lack',DACH),((.035,.02),(-.10,.035),'lack',DACH)):b.poly([q(a,na,o0,z0),q(e,ne,o0,z0),q(e,ne,o1,z1),q(a,na,o1,z1)],m_,c_)
def strahler(b,x,y,z=None,licht=None,ziel=None,w=62,e=2.6,r=8.):
    z=zd(x)-DD-.004 if z is None else z;b.dreh([(.105,z),(.11,z-.012),(.075,z-.012)],'metall',None,16,(x,y,0));b.poly([(x+.075*math.cos(t),y+.075*math.sin(t),z-.011) for t in np.linspace(0,-2*np.pi,13)[:-1]],'leucht_nacht',srgb('#ffe2b8'))
    if licht:b.licht((x,y,z-.08),WARM,r,e,'spot',ziel or (x,y,0),w,licht)
def portal(b,cx,cy,rz,H=7.35,z0=.12,d=.50):
    """Schlichter gelber Rahmen vor der Fassade, stoesst durch das Vordach: zwei schraeg stehende gerade Stuetzen, oben ein gerader Balken (Front -Y)"""
    XU,XO,B_,HB=2.62,1.55,.62,.62
    with b.at(T(cx,cy,z0,rz)@T(0,-d/2,0)):
        P=Polygon([(-XU-B_/2,-.1),(-XU+B_/2,-.1),(-XO+B_*.42,H-HB),(XO-B_*.42,H-HB),(XU-B_/2,-.1),(XU+B_/2,-.1),(XO+B_/2,H),(-XO-B_/2,H)]);b.platte(P,d,'lack',RAHMEN)
        for z in(1.55,3.05,4.55,6.05):                                       # Stossfugen der Bleche
            k=(z+.1)/(H+.1);xm=XU+(XO-XU)*k
            for q in(-1,1):b.box(q*xm-B_/2-.004,q*xm+B_/2+.004,-.003,d+.003,z,z+.012,'lack',[v*.72 for v in RAHMEN])
        for q in(-1,1):b.box(q*XU-B_/2-.05,q*XU+B_/2+.05,-.05,d+.05,-.3,.03,'beton',srgb('#8d8a85'),bev=.012);kol(b,q*(XU-.2)-B_/2-.1,q*(XU-.2)+B_/2+.1,0,d,-.12,3.2)
def schriftzug(b,x,y,z,h=.46):b.text('McCafé',h*.86,'leucht_weich',srgb('#fff3df'),.05,'Inter-Bold',x=x,y=y,z=z+.03,seite='lack',cs=ANT2)
# ---------------------------------------------------------------- Gebaeude
def gebaeude(b):
    r=random.Random(7);YV,YH=-1.90,14.2;A=4.95;L_=41.65;zo=lambda x:zd(x)-DD+.02;west=lambda y:-1.3-1.7*(y-YV)/(YH-YV)
    b.box(-.02,41.67,-.02,12.22,-.6,F0-.02,'beton',srgb('#6d6b67'))
    # ---- Welle: Pavillon ueber die ganze Tiefe, danach Vordachstreifen vorn (bis 25 m) und hinten (bis 32,5 m)
    X1=np.r_[0,np.arange(.5,13.6,.5)];X2=np.arange(13.5,25.01,.5);X3=np.r_[np.arange(13.5,25.,.5),25.,28.,32.5]
    for dz,un,c in((.03,0,srgb('#cfd2d3')),(-DD,1,UNTER)):
        t0=b.boden if 0 else None;P=[(west(YV),YV),(0,YV),(0,YH),(west(YH),YH)];Q=[(x,y,zd(x)+dz) for x,y in P];b.poly(Q[::-1] if un else Q,'lack_matt',c)
        blech(b,X1,lambda x:YV,lambda x:YH,dz,c,unten=un);blech(b,X2,lambda x:YV,lambda x:.05,dz,c,unten=un);blech(b,X3,lambda x:12.15,lambda x:YH,dz,c,unten=un)
    blende(b,[(32.5,12.2),(32.5,YH)]+[(x,YH) for x in(28.,25.)]+[(x,YH) for x in np.arange(24.,-.1,-1.)]+[(west(YH),YH),(west(YV),YV)]+[(x,YV) for x in np.arange(0,25.1,1.)]+[(25.,.05)])
    for x in np.arange(1.25,25,1.25):                                    # Fugen der Untersicht
        for ya,ye in((YV+.02,-.03),(12.23,YH-.02)):b.poly([(x-.008,ye,zd(x)-DD-.002),(x+.008,ye,zd(x)-DD-.002),(x+.008,ya,zd(x)-DD-.002),(x-.008,ya,zd(x)-DD-.002)],'lack_matt',ANT2)
    # flaches Vordach am Nordost-Ende (vorn ab 30,5 m, um die Ecke, hinten bis 39 m)
    D=unary_union([sbox(30.5,YV,43.05,.05),sbox(41.6,YV,43.05,YH),sbox(39.,12.15,43.05,YH)]);R_=np.array(D.exterior.coords)[:-1];R_=R_ if D.exterior.is_ccw else R_[::-1]
    b.poly([(*p,zd(40)+.03) for p in R_],'lack_matt',srgb('#cfd2d3'));b.poly([(*p,zd(40)-DD) for p in R_[::-1]],'lack_matt',UNTER);blende(b,[(30.5,.05),(30.5,YV),(43.05,YV),(43.05,YH),(39.,YH),(39.,12.2)])
    nl=int(12.0/.125)
    xs=[.14,1.6,3.2,4.8,6.4,7.6,8.8,10.,11.2,12.4,13.42]
    # ---- Front
    H=3.05;ob=lambda x:zo(x) if x<10.6 else A;V_=[(2.85,6.95,F0,H),(8.35,12.05,F0,H),(13.65,16.6,F0,H),(20.7,24.6,F0,H),(25.3,29.0,F0,H)]
    fassade(b,0,10.6,zo,[q for q in V_ if q[1]<10.6]+[(8.35,10.61,F0,H)]);fassade(b,10.6,L_,lambda x:A,[q for q in V_ if q[0]>11]+[(10.59,12.05,F0,H)])
    fenster(b,2.85,6.95,F0,H,1.02,(2.38,),(3.86,5.94,2.38));fenster(b,8.35,12.05,F0,H,1.24,(2.38,));fenster(b,20.7,24.6,F0,H,1.3);fenster(b,25.3,29.,F0,H,1.23)
    verglasung(b,13.65,16.6,F0,H,.0,teil=.98,kaempfer=(2.45,),tuer=(14.15,16.1,2.45),c=ALU)
    for a,e,z0,z1 in((13.40,13.65,-.2,H+.25),(16.6,16.85,-.2,H+.25)):b.box(a,e,-.42,.10,z0,z1,'holz_glatt',HPL,bev=.012)
    b.box(13.40,16.85,-.42,.10,H,H+.25,'holz_glatt',HPL,bev=.012);b.text('Willkommen',.13,'leucht_weich',(1,1,1),.012,'Inter-SemiBold',x=15.12,y=-.42,z=H+.06)
    for d in(-1,1):                                            # Eingang 2: feste Fluegel, bleibt zu
        m,s,h_=15.125,.97,2.42;xa,xe=(m-s+.03,m-.012) if d<0 else (m+.012,m+s-.03)
        for q in((xa,xa+.06,F0,h_-.03),(xe-.06,xe,F0,h_-.03),(xa,xe,F0,F0+.10),(xa,xe,h_-.11,h_-.03)):b.box(q[0],q[1],.10,.15,q[2],q[3],'lack',ALU)
        b.poly([(xa,.125,F0),(xe,.125,F0),(xe,.125,h_-.03),(xa,.125,h_-.03)],'glas_klar');gx=xe-.13 if d<0 else xa+.13;b.zug([V(gx,.04,1.0),V(gx,.04,1.75)],.016,'chrom',None,8);b.rohr((gx,.04,1.05),(gx,.11,1.05),.01,'chrom');b.rohr((gx,.04,1.7),(gx,.11,1.7),.01,'chrom')
        tafel(b,'mcd_zeiten',xa+.33,xa+.66,1.35,1.79,.096)
    for d,na in((-1,'nah_tuer1l'),(1,'nah_tuer1r')):             # Eingang 1: Schiebetuer, je Fluegel ein eigenes Teil (scripts/shop/mcd_tuer.gd schiebt es entlang x)
        with b.at(None,na):
            xa,xe=(3.84,4.895) if d<0 else (4.905,5.96);h_=2.36
            for q in((xa,xa+.055,F0+.015,h_),(xe-.055,xe,F0+.015,h_),(xa+.055,xe-.055,F0+.015,F0+.135),(xa+.055,xe-.055,h_-.075,h_)):b.box(q[0],q[1],.150,.198,q[2],q[3],'lack',ALU,bev=.004)
            b.box(xe-.004 if d<0 else xa-.005,xe+.005 if d<0 else xa+.004,.158,.190,F0+.02,h_-.005,'lack_matt',ANT2)
            b.poly([(xa+.05,.172,F0+.13),(xe-.05,.172,F0+.13),(xe-.05,.172,h_-.07),(xa+.05,.172,h_-.07)],'glas_klar');tafel(b,'mcd_zeiten',xa+.33,xa+.66,1.35,1.79,.166)
            for z in(1.02,1.06):b.box(xa+.06,xe-.06,.1700,.1712,F0+z,F0+z+.022,'lack',srgb('#d9d7d2'))       # Sichtstreifen
    # Holzblock an der Suedecke
    xa,xe,ya,ye=-.46,1.72,-.56,2.10;b.poly([(xa,ya,-.4),(xe,ya,-.4),(xe,ya,.12),(xa,ya,.12)],'lack_matt',ANT2);HB=zd(0)-DD
    for M,l in((T(xa,ya,0),xe-xa),(T(xa,ye,0,-90),ye-ya),(T(xe,ya,0,90),-ya),(T(0,ye,0,180),-xa)):
        with b.at(M):paneel(b,0,l,.12,HB-.02,0,.74 if l>1 else l,1.33,HPL,'holz_glatt',.035);b.box(0,l,-.02,0,-.3,.12,'lack_matt',ANT2)
    b.box(xa-.03,xe+.03,ya-.03,ye+.03,HB-.10,HB-.02,'metall_matt',srgb('#b9bdc0'))
    kol(b,xa,xe,ya,ye,-.4,4.5)
    portal(b,4.85,-.62,0);portal(b,2.35,12.98,180)
    # Wand zwischen Eingang und Theke: Plakate, Radnische; NO-Stueck mit Plakaten und Personaltuer
    for k,x in enumerate((17.9,19.5,31.6,34.0)):
        b.box(x-.60,x+.60,-.13,-.0,1.0,2.72,'lack',ALU,bev=.012);tafel(b,f'mcd_plakat{k%3}',x-.53,x+.53,1.10,2.584,-.134,'schilder_licht')
    b.box(38.1,39.2,-.05,-.01,F0,2.35,'lack',srgb('#7d7467'),bev=.01);b.box(39.0,39.06,-.13,-.05,1.15,1.28,'chrom');b.box(38.5,38.8,-.12,-.0,2.62,2.70,'leucht_nacht',srgb('#fff0d8'))
    schriftzug(b,10.2,-.02,3.42,.50)
    b.text("McDonald's",.62,'leucht_weich',(1,1,1),.07,'Inter-Bold',x=27.75,y=-.02,z=4.24,seite='lack')      # ueber der Sichtlinie der Vordachkante (3,95 m)
    for k in range(3):b.box(35.9+k*.7,36.35+k*.7,-.11,-.0,.62,1.42,'lack_matt',srgb('#a9acad'),bev=.01) if k<2 else None             # Zaehlerkaesten
    b.zug([V(41.5,-.09,0),V(41.5,-.09,3.5)],.055,'metall_matt',GRAU,10)
    # Attika, Flachdach, Aufbau
    b.prisma([(13.5,.14),(41.5,.14),(41.5,12.06),(13.5,12.06)],4.3,4.35,'lack_matt',srgb('#c9c9c4'),oben='kies',seiten=False)
    for q in((10.6,41.68,-.04,.36),(10.6,41.68,11.84,12.24),(41.29,41.69,-.04,12.24)):b.box(*q,A,A+.05,'lack',DACH)
    b.box(10.6,41.5,.14,.32,4.2,A,'lack_matt',GRAU,ohne='y');b.box(10.6,41.5,11.88,12.06,4.2,A,'lack_matt',GRAU,ohne='Y');b.box(41.33,41.51,.3,11.9,4.2,A,'lack_matt',GRAU,ohne='X')
    ax,bx,ay,by,ZT=33.2,41.0,.95,11.3,5.75
    for M,l in((T(ax,ay,0),bx-ax),(T(bx,ay,0,90),by-ay),(T(bx,by,0,180),bx-ax),(T(ax,by,0,-90),by-ay)):
        with b.at(M):b.poly([(0,0,4.3),(l,0,4.3),(l,0,ZT),(0,0,ZT)],'putz',PUTZ);b.poly([(l,.2,4.3),(0,.2,4.3),(0,.2,ZT),(l,.2,ZT)],'lack_matt',GRAU);b.box(-.05,l+.05,-.05,.25,ZT,ZT+.05,'lack',DACH)
    for x,y,l,w,h in((35.0,3.2,2.2,1.8,1.2),(34.9,8.8,1.9,1.6,1.1)):klima(b,x,y,4.35,l,w,h,r)
    for x,y in((29.4,8.),(30.8,9.2)):b.dreh([(.35,4.35),(.35,5.2),(.5,5.25),(.52,5.55),(.3,5.62),(0,5.62)],'metall',None,18,(x,y,0))
    def solar(x,y,z,ph):
        with b.at(T(x,y,z,0,0,ph)):b.poly([(0,0,.04),(1.7,0,.04),(1.7,1.0,.04),(0,1.0,.04)],'solar',uv=[(0,0),(0,1.7),(1,1.7),(1,0)]);b.box(0,1.7,0,1.,0,.036,'metall',ohne='Z')
    for k in range(4):
        for j in range(10):x=.4+k*2.35;solar(x,1.4+j*1.02,zd(x)+.12,math.degrees(math.atan2(zd(x)-zd(x+1.7),1.7)))
    for k in range(6):
        for j in range(8 if k<3 else 5):x=11.9+k*2.5;solar(x,1.9+j*1.02,max(4.44,zd(x)+.12),6 if k==0 else -10)
    for x0,y0 in((36.7,1.6),(37.0,7.9)):                                 # Aufbau
        for k in range(2):
            for j in range(3):solar(x0+k*1.95,y0+j*1.02,4.62,-10)
    # ---- Suedwest-Seite zur Terrasse (x' = 12.2-y)
    with b.at(T(0,12.2,0,-90)):
        S_=[(1.35,3.3,F0,H),(3.95,7.45,F0,H),(8.1,10.1,F0,H)];fassade(b,0,12.2,lambda x:zo(0),S_);fenster(b,1.35,3.3,F0,H,1.0);fenster(b,3.95,7.45,F0,H,1.17,(2.53,),(5.16,6.12,2.53));fenster(b,8.1,10.1,F0,H,1.0);schriftzug(b,3.3,-.02,3.75,.56)      # Lage nach Foto: drei Oeffnungen, Tuer in der mittleren
        for q in((5.19,5.25,F0+.01,2.50),(6.03,6.09,F0+.01,2.50),(5.25,6.03,F0+.01,F0+.13),(5.25,6.03,2.42,2.50)):b.box(q[0],q[1],.055,.125,q[2],q[3],'lack',ALU)
        b.poly([(5.24,.09,F0+.12),(6.04,.09,F0+.12),(6.04,.09,2.43),(5.24,.09,2.43)],'glas_klar')
        b.zug([V(5.99,-.02,1.0),V(5.99,-.02,1.7)],.016,'chrom',None,8);b.rohr((5.99,-.02,1.05),(5.99,.06,1.05),.01,'chrom');b.rohr((5.99,-.02,1.65),(5.99,.06,1.65),.01,'chrom')
    # ---- Rueckseite zur McDrive-Spur (x' = 41.65-x)
    with b.at(T(41.65,12.2,0,180)):
        fx=lambda x:41.65-x;E_=[(27.6,30.6),(17.1,20.1)];HF=[(.55,4.15),(5.75,8.95),(9.55,12.75)]
        def erker(xa,xe,schild,nr):
            a,e=fx(xe),fx(xa)
            b.box(a,e,-1.25,0,-.4,.98,'putz',PUTZ);b.box(a-.02,e+.02,-1.27,0,-.4,.34,'putz',SOCKEL);b.box(a-.03,e+.03,-1.30,0,.98,1.04,'metall');b.box(a-.05,e+.05,-1.30,0,2.35,3.30,'lack_matt',PAN);b.box(a-.06,e+.06,-1.315,-1.30,2.37,2.41,'plastik_licht',GOLD)
            for x in(a+.03,e-.03,(a+e)/2):b.box(x-.03,x+.03,-1.25,-1.19,1.04,2.35,'lack',ALU)
            b.poly([(a,-1.22,1.04),(e,-1.22,1.04),(e,-1.22,2.35),(a,-1.22,2.35)],'glas_klar')
            for x,f in((a+.02,1),(e-.02,-1)):b.poly([(x,0,1.04),(x,-1.22,1.04),(x,-1.22,2.35),(x,0,2.35)][::f],'glas_klar')
            with b.at(None,'fern'):b.poly([(a,-1.21,1.04),(e,-1.21,1.04),(e,-1.21,2.35),(a,-1.21,2.35)],'glas_fern')
            tafel(b,schild,a+.45,a+.45+1.9,2.60,3.20,-1.304,'schilder_licht')
            b.box(a+.2,e-.2,-.85,-.25,1.02,1.06,'metall');b.box(a+.5,a+.95,-.8,-.72,1.06,1.42,'lack',ANT2);tafel(b,'mcd_terminal',a+.53,a+.92,1.09,1.39,-.81,'schilder_an')
            b.licht(((a+e)/2,-.4,2.2),'#ffe0b5',5.5,1.8,name='erker',tag=.5);b.licht(((a+e)/2,-1.6,2.9),WARM,7,2.2,'spot',((a+e)/2,-2.6,0),65,'fenster')
            kol(b,a,e,-1.25,0,0,3.3)
        erker(27.6,30.6,'mcd_f1',1);erker(17.1,20.1,'mcd_f2',2)
        LO=[(fx(e),fx(a),F0,H) for a,e in HF];LE=[(fx(e),fx(a),1.0,3.2) for a,e in E_]
        fassade(b,0,fx(10.6),lambda x:A,LE+[(fx(12.75),fx(10.59),F0,H)],(1.12,2.24,3.36));fassade(b,fx(10.6),L_,lambda x:zo(fx(x)),[q for q in LO if q[0]>31.9]+[(fx(10.61),fx(9.55),F0,H)])
        for a,e,u,o in LO:fenster(b,a,e,u,o,1.1)
        b.box(fx(23.9)-2.35,fx(23.9)+2.35,-.09,0,1.52,2.72,'lack_matt',PAN,bev=.02)                       # Blende mit Schriftzug zwischen den Fenstern
        b.text('McDrive',.50,'leucht_weich',(1,1,1),.05,'Inter-Bold',x=fx(23.9),y=-.09,z=1.88,seite='lack');b.licht((fx(23.9),-1.6,2.4),'#ffe2bc',7,1.2,name='schrift')
        b.box(1.6,2.7,-.05,-.01,F0,2.4,'lack',srgb('#7d7467'),bev=.01);b.box(4.2,5.6,-.06,-.01,1.6,2.7,'lack_matt',ANT2)
        for i in range(12):b.box(4.25,5.55,-.09,-.02,1.65+i*.085,1.70+i*.085,'metall_matt',GRAU)
        b.zug([V(7.6,-.12,0),V(7.6,-.12,3.5)],.05,'metall_matt',GRAU,8)
    # ---- Nordost-Seite: Plakate wie auf dem Foto, Fallrohr, Leuchte
    with b.at(T(41.65,0,0,90)):
        fassade(b,0,12.2,lambda x:A)
        for x,w,z,k in((2.0,.95,1.05,0),(6.7,1.32,.62,2),(9.4,1.32,.62,1)):h=w/.7143;b.box(x-w/2-.05,x+w/2+.05,-.09,0,z-.05,z+h+.05,'lack',ALU,bev=.01);tafel(b,f'mcd_plakat{k}',x-w/2,x+w/2,z,z+h,-.094,'schilder_licht')
        b.zug(rund([V(8.05,0,2.62),V(8.05,-.42,2.80),V(8.05,-.42,2.62)],.12),.016,'lack',ANT,6);b.dreh([(.02,2.62),(.10,2.55),(.12,2.52)],'lack',ANT,12,(8.05,-.42,0));tafel(b,'fw_frei',10.7,11.8,1.75,2.117,-.03)
    # ---- Licht unter dem Dach
    for x in(-.6,2.8,6.9,9.4,12.2,15.1,18.6,22.):strahler(b,x,-1.25)
    for x in(31.8,34.2,37.,40.):strahler(b,x,-1.2)
    for x in(1.,5.6,9.2,15.,23.,28.8):strahler(b,x,13.45)
    for y in(2.4,5.6,8.8,11.8):strahler(b,-1.25,y);strahler(b,42.5,y)
    for x,e in((5.,3.4),(10.4,3.),(15.1,2.8),(21.4,2.8),(33.,2.6),(38.6,2.6)):b.licht((x,-1.6,zd(x)-.5),WARM,11.,e*2.1,'spot',(x,-1.7,0),72,'vordach')
    b.licht((-1.9,6.,5.2),WARM,10.,3.2,'spot',(-1.,6.,0),70,'vordach');b.licht((4.6,13.8,5.1),WARM,10.,3.0,'spot',(4.6,12.9,0),70,'vordach');b.licht((42.7,6.6,3.4),WARM,8.,2.6,'spot',(42.2,6.6,0),70,'vordach')
    b.licht((4.85,-2.3,1.0),WARM,8.,1.7,name='portal')
    # ---- Kollision
    kol(b,0,3.86,0,.12,-.5,3.8);kol(b,5.94,41.65,0,.12,-.5,3.8);kol(b,3.86,5.94,0,.12,2.38,3.8);kol(b,0,41.65,12.08,12.2,-.5,3.8);kol(b,0,.12,0,12.2,-.5,3.8);kol(b,41.53,41.65,0,12.2,-.5,5.)
    with b.at(None,'kol'):
        for xa,xe in((-2.2,4.),(4.,8.),(8.,12.),(12.,16.),(16.,25.)):b.poly([(xa,YV,zd(xa)),(xe,YV,zd(xe)),(xe,YH,zd(xe)),(xa,YH,zd(xa))],'k')
        b.poly([(25.,0,4.6),(41.65,0,4.6),(41.65,12.2,4.6),(25.,12.2,4.6)],'k');b.poly([(30.5,YV,3.92),(43.,YV,3.92),(43.,YH,3.92),(30.5,YH,3.92)],'k')
# ---------------------------------------------------------------- McDrive
def dreieckig(x0,x1,z0,z1,n=4,s=.35):
    """Schraege Warnstreifen als Polygone"""
    w=(x1-x0)/(2*n);return [Polygon([(x0+2*i*w,z0),(x0+(2*i+1)*w,z0),(x0+(2*i+1)*w+s,z1),(x0+2*i*w+s,z1)]).intersection(sbox(x0,z0,x1,z1)) for i in range(-2,n+1)]
def senkrecht(b,txt,h,x,y,z,c=(1,1,1),mat='leucht_weich',font='Inter-Bold'):
    with b.at(T(x,y,z)@T(0,0,0,0,0,-90)):b.text(txt,h,mat,c,.008,font,mitte=False)
def st(b,hz,r):
    """Galgen mit Hoehenbalken, Bestellpunkt mit rundem Dach, Menuetafeln"""
    z=hz(43.1,-1.2)+.12
    with b.at(T(43.1,-1.25,z)):
        b.box(-.42,.42,-.42,.42,-.2,.03,'granit',srgb('#8b8883'),bev=.01);b.box(-.24,.24,-.20,.20,.03,.10,'lack',GRUEN,bev=.01);b.box(-.17,.17,-.12,.12,.08,4.62,'lack',GRUEN,bev=.02);kol(b,-.2,.2,-.2,.2,-.3,4.6)
        for x in(-.18,.18):
            for y in(-.14,.14):b.dreh([(.022,.10),(.022,.13),(0,.135)],'metall',None,6,(x,y,0))
        b.box(-.17,6.55,-.13,.13,4.62,5.36,'lack',GRUEN,bev=.02)
        for rz,xm in((0,3.2),(180,3.2)):
            with b.at(T(xm,0,0,rz)):
                b.text('McDrive',.40,'leucht_weich',(1,1,1),.012,'Inter-Bold',x=0,y=-.13,z=4.80)
        # Balken "Autoschalter" haengt an drei Stangen
        for x in(1.0,2.6,4.6):b.rohr((x,0,3.24),(x,0,4.64),.012,'metall',None,6,deckel=False)
        b.box(.35,5.25,-.045,.045,2.86,3.26,'lack',srgb('#ffc400'),bev=.012)
        for rz in(0,180):
            with b.at(T(2.8,0,0,rz)):
                b.text('Autoschalter',.215,'lack',srgb('#141414'),.006,'Inter-Bold',y=-.045,z=2.955)
                for xa,xe in((-2.43,-1.62),(1.62,2.43)):
                    for P in dreieckig(xa,xe,2.875,3.245,2,.3):
                        if not P.is_empty:
                            with b.at(T(0,-.05,0)):b.platte(P,.004,'lack',srgb('#c8161d'),rueck=False)
        # Schild 2,8 m, Pfeil, Pictogramm-Feld am Pfosten
        with b.at(T(0,-.13,4.30)):
            for R_,c,d in((.165,'#f4f4f2',.0),(.165,'#c8161d',.004),(.125,'#f4f4f2',.008)):b.poly([(R_*math.cos(t),-d,R_*math.sin(t)) for t in np.linspace(0,2*np.pi,25)[:-1]],'lack',srgb(c))
            b.text('2,8 m',.075,'lack',srgb('#141414'),.004,'Inter-Bold',y=-.009,z=-.035)
        with b.at(T(0,-.128,3.55)):b.platte(Polygon([(-.03,0),(.03,0),(.03,.22),(.095,.22),(0,.36),(-.095,.22),(-.03,.22)]),.006,'lack',(1,1,1),rueck=False)
        senkrecht(b,'McDrive',.125,.055,-.128,1.75)
        b.licht((3.2,-.9,4.5),'#fff0d8',10.,4.5,'spot',(3.2,-1.6,0),70,'galgen')
    # Bestellinsel links der Spur (Fahrer sitzt links -> Station an der Innenseite)
    x0=44.05;y0=10.4;z=hz(x0,y0)
    with b.at(T(x0,y0,z,0)):
        b.box(-.55,.62,-2.6,2.6,-.2,.13,'bordstein',srgb('#b0ada6'),bev=.02);kol(b,-.45,.5,-.55,.5,0,2.4)
        # Saeule "BESTELLEN" traegt das runde Dach
        b.box(-.16,.16,-.62,-.24,.13,3.16,'lack',ANT2,bev=.02);senkrecht(b,'BESTELLEN',.155,.075,-.622,.62)
        with b.at(T(0,-.63,2.02)):b.platte(Polygon([(-.15,.26),(.15,.26),(0,0)]),.01,'plastik_licht',srgb('#e0101a'),rueck=False);b.text('1',.13,'lack',(1,1,1),.006,'Inter-Bold',y=-.0,z=.10)
        b.dreh([(0,3.14),(1.78,3.15),(2.02,3.20),(2.08,3.28),(2.02,3.35),(1.7,3.42),(0,3.52)],'lack',srgb('#eceeed'),48,(1.15,-.43,0),hart=50)
        b.dreh([(1.52,3.142),(1.44,3.139)][::-1],'leucht_nacht',srgb('#fff0d8'),48,(1.15,-.43,0))
        for a in np.linspace(0,2*np.pi,7)[:-1]:b.poly([(1.15+1.0*math.cos(a)+.08*math.cos(t),-.43+1.0*math.sin(a)+.08*math.sin(t),3.142) for t in np.linspace(0,-2*np.pi,13)[:-1]],'leucht_nacht',srgb('#fff0d8'))
        b.licht((1.3,-.43,3.0),'#fff0d8',7.5,3.4,'spot',(1.5,-.43,0),68,'bestellen')
        with b.at(T(.32,.12,.13,90)):                                 # Terminal zeigt zur Spur (+x)
            b.box(-.36,.36,0,.24,0,2.02,'lack',ANT,bev=.03);tafel(b,'mcd_hier',-.32,.32,1.79,1.973,-.004,'schilder_licht');b.box(-.31,.31,-.01,0,1.02,1.76,'lack',ANT2);tafel(b,'mcd_terminal',-.27,.27,1.05,1.725,-.014,'schilder_an')
            for i in range(5):b.box(-.18,.18,-.008,0,.72+i*.04,.74+i*.04,'metall')
            b.box(-.36,.36,.0,.24,2.02,2.05,'plastik_licht',GOLD)
    for (x,y,rz,ns) in((43.15,12.6,58,(0,1,2)),(44.35,4.6,72,(2,0)),(41.3,13.35,38,(1,))):    # Tafeln im braunen Holzrahmen
        z=hz(x,y)
        with b.at(T(x,y,z,rz)):
            n=len(ns);w=.86;L=n*w+.12;b.box(-L/2-.10,L/2+.10,.0,.26,.45,2.52,'holz_glatt',BRAUN,bev=.015);b.box(-L/2,L/2,-.012,.0,.72,2.42,'lack',ANT2);b.box(-L/2-.14,L/2+.14,-.10,.30,2.52,2.58,'lack',ANT,bev=.01);b.box(-L/2+.05,L/2-.05,-.085,-.055,2.505,2.52,'leucht_nacht',srgb('#fff0d8'))
            for i,k in enumerate(ns):tafel(b,f'mcd_drive{k}',-L/2+.06+i*w+.02,-L/2+.06+(i+1)*w-.02,.80,2.26+.0,-.016,'schilder_an')
            for q in((-L/2+.25,L/2-.25) if n>1 else (-.2,.2)):b.box(q-.06,q+.06,.07,.19,-.2,.45,'lack',ANT)
            kol(b,-L/2-.1,L/2+.1,0,.26,0,2.5)
    z=hz(-9.,14.1)
    with b.at(T(-7.8,14.2,z,180)):b.box(-1.05,1.05,0,.06,.55,.95,'lack',GRUEN);tafel(b,'mcd_danke',-1.02,1.02,.56,.94,-.004,'schilder_licht');b.box(-.9,-.82,0,.06,0,.55,'lack',GRUEN);b.box(.82,.9,0,.06,0,.55,'lack',GRUEN)
    z=hz(43.2,-15.)                                                    # Wegweiser McDrive am Parkplatz-Ende
    with b.at(T(44.,-14.6,z,0)):b.box(-1.25,1.25,-.09,.09,1.15,1.72,'lack',GRUEN,bev=.02);tafel(b,'mcd_drivepfeil',-1.2,1.2,1.17,1.70,-.094,'schilder_licht');b.rohr((-.8,0,-.2),(-.8,0,1.2),.05,'lack',GRUEN);b.rohr((.8,0,-.2),(.8,0,1.2),.05,'lack',GRUEN)
# ---------------------------------------------------------------- Terrasse
def gelaender(b,pf,z,h=.98):
    """Terrassen-Gelaender: rotbraune Pfosten, helle Blechfelder"""
    for a,e in zip(pf[:-1],pf[1:]):
        a,e=V(*a),V(*e);L=np.linalg.norm(e-a);n=max(1,round(L/1.75));t=math.degrees(math.atan2(*(e-a)[::-1]))
        with b.at(T(a[0],a[1],z,t)):
            for i in range(n+1):x=L*i/n;b.box(x-.035,x+.035,-.035,.035,0,h+.06,'lack',PFOSTEN,bev=.006)
            for i in range(n):
                x0,x1=L*i/n+.07,L*(i+1)/n-.07;b.box(x0,x1,-.012,.012,.16,h-.10,'metall_matt',srgb('#d6d9db'));b.box(x0-.03,x1+.03,-.025,.025,h-.10,h-.04,'lack',PFOSTEN);b.box(x0-.03,x1+.03,-.02,.02,.12,.16,'lack',PFOSTEN)
                for k in range(1,6):zz=.16+k*(h-.26)/6;b.box(x0+.02,x1-.02,-.0135,.0135,zz-.004,zz+.004,'lack_matt',GRAU)
            kol(b,0,L,-.05,.05,0,h)
TX=-9.95                                                  # Westkante der Terrasse (Zaun)
def terrasse(b,r):
    """Nach Luftbild 05/2026: Kletterwuerfel hinten (Nordwest), gruener Schirm vorn, beige Schirme geschlossen an der Wand"""
    h2=lambda x,y:.13;z=.13
    schirm(b,-7.5,3.4,z,srgb('#2f6147'),2.9,2.95,4)
    for x,y in((-3.5,2.6),(-3.5,7.4)):schirm(b,x,y,z,srgb('#c2a47c'),2.2,2.8,8,False)
    for x,y in((-8.7,2.1),(-6.2,2.1),(-8.7,4.9),(-6.2,4.9),(-3.4,1.2),(-3.4,4.9),(-3.4,9.4)):aussentisch(b,x,y,0,h2)
    kletterwuerfel(b,-7.45,10.5,z,0)
    gelaender(b,[(TX,13.3),(TX,-.75),(-1.9,-.75)],z)
    for i,(x,y) in enumerate(((TX,7.9),(TX,3.6),(TX,-.75),(-5.9,-.75))):gabelleuchte(b,x,y,z,3.0,PFOSTEN,licht=WARM if i%2==0 else None)
    # Banner am Zaun (auf dem Foto haengen dort zwei): nur einfache Worte
    with b.at(T(TX-.05,3.55,z,-90)):
        b.box(-1.85,1.85,-.012,.0,.98,1.86,'stoff',srgb('#efece6'));b.text('Jetzt bewerben.',.26,'lack_matt',srgb('#1d1d1d'),.006,'Inter-Bold',x=0,y=-.012,z=1.42);b.text('Wir suchen Leute',.13,'lack_matt',srgb('#5d5a55'),.006,'Inter-Medium',x=0,y=-.012,z=1.14)
    with b.at(T(-3.95,-.80,z,0)):b.box(-1.8,1.8,-.012,.0,.98,1.80,'stoff',srgb('#2a2726'));b.text('Frisch vom Grill',.25,'lack_matt',srgb('#e8b93a'),.006,'Inter-Bold',x=0,y=-.012,z=1.28)
