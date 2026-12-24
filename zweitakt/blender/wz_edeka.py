"""EDEKA an der Moensheimer Strasse (Gebaeude 1805 + 2215 des amtlichen LoD2). Grundriss, Hoehe, Lichtkuppeln und Vordach nach LoD2/Luftbild,
Fassade und Einrichtung frei entworfen (kein Foto als Vorlage). Name nur als schlichte Schrift, kein Firmenzeichen.
Aufruf: nice -n 10 python3 blender/wz_edeka.py -> wahrzeichen/edeka.{glb,daten.txt,kol.txt}"""
from wz_shop_lib import *
S0=np.array([-178.19,454.25]);EX=np.array([-.2965093,-.95502996]);EY=np.array([-.95502996,.2965093]);Y0=28.32
B_=72.1;TI=31.4;HO=6.05;DA=5.80;VY=-3.95;VX0,VX1=50.4,71.9;VH=4.15                 # Front, Tiefe, Attika, Dachhaut, Vordach
BLA=srgb('#1b4a96');GEL=srgb('#ffdd1a');PAN=srgb('#dcdcd6');PAN2=srgb('#c6c8c4');BODEN=srgb('#c4c1b8');NUSS=srgb('#9a6a40')
WF=(55.2,60.4,-2.35)                                                                # Windfang: x0,x1,y vorn
GL=(41.6,50.4)                                                                       # Kassenzone verglast
def paneele(b,x0,x1,z0,z1,y,c,h=1.0,r=None,mat='lack_matt'):
    """Waagerechte Sandwichpaneele mit Schattenfuge"""
    n=max(1,round((z1-z0)/h));d=(z1-z0)/n
    b.poly([(x0,y+.012,z0),(x1,y+.012,z0),(x1,y+.012,z1),(x0,y+.012,z1)],'lack_matt',srgb('#5d5f60'))
    for i in range(n):
        k=(r.uniform(.965,1.02) if r else 1.);b.box(x0,x1,y,y+.012,z0+i*d+.008,z0+(i+1)*d-.008,mat,[q*k for q in c],ohne='YxX')
def wagen(b,x,y,z,rz=0.,c=srgb('#c9ccce'),griff=None):
    """Einkaufswagen (Schieberichtung +X): Drahtkorb aus duennen Staeben, Gestell, Rollen"""
    griff=griff or BLA
    with b.at(T(x,y,z,rz)):
        u=[(-.42,-.27,.94),(.40,-.21,.88),(.40,.21,.88),(-.42,.27,.94)];o=[(-.30,-.22,.52),(.34,-.17,.56),(.34,.17,.56),(-.30,.22,.52)]
        for R_ in(u,o):
            for i in range(4):b.rohr(R_[i],R_[(i+1)%4],.007,'chrom',c,4,deckel=False)
        for i in range(4):
            a0,a1,b0,b1=(V(*q) for q in(o[i],o[(i+1)%4],u[i],u[(i+1)%4]));n=(7 if i%2==0 else 4)
            for k in range(n+1):t=k/n;b.rohr(a0+(a1-a0)*t,b0+(b1-b0)*t,.0032,'chrom',c,3,deckel=False)
            for k in(1,2):t=k/3;b.rohr(a0+(b0-a0)*t,a1+(b1-a1)*t,.0032,'chrom',c,3,deckel=False)
        b.poly([V(*q) for q in o],'metall_matt',c);b.rohr((-.48,-.27,1.0),(-.48,.27,1.0),.014,'kunststoff',griff,8);[b.rohr((-.42,s*.27,.94),(-.48,s*.27,1.0),.009,'chrom',c,5) for s in(-1,1)]
        for s in(-1,1):b.zug([V(-.36,s*.25,.90),V(-.40,s*.25,.22),V(-.36,s*.25,.15),V(.44,s*.18,.17)],.011,'chrom',c,5);[b.rohr((q,s*(.24 if q<0 else .18)-.012,.055),(q,s*(.24 if q<0 else .18)+.012,.055),.055,'gummi',srgb('#2a2a2a'),10) for q in(-.36,.42)]
def regalzeile(b,x0,x1,y,h=1.95,t=.9,n0=0,r=None,kopf=True):
    """Doppelregal entlang X mit Warenbildern vorn/hinten und echten Boeden als Kante"""
    r=r or random.Random(1);b.box(x0,x1,y-t/2+.16,y+t/2-.16,0,h,'lack_matt',srgb('#4a4d50'));b.box(x0,x1,y-t/2,y+t/2,0,.16,'lack',srgb('#d9dbdc'));n=max(1,round((x1-x0)/1.9));w=(x1-x0)/n
    for s in(-1,1):
        for i in range(n):
            k=(n0+i+(2 if s>0 else 0))%4
            with b.at(T(x0+(i+.5)*w,y+s*(t/2-.12),0,0 if s<0 else 180)):bild(b,f'e_ware{k}',-w/2,w/2,.17,h-.02,0)
        for k in range(5):b.box(x0,x1,y+s*(t/2)-.02,y+s*(t/2-.13),.16+k*(h-.2)/5-.012,.16+k*(h-.2)/5+.012,'lack',srgb('#e4e6e7'))
    if kopf:
        for s,x in((-1,x0),(1,x1)):
            with b.at(T(x+s*.02,y,0,-90 if s<0 else 90)):b.box(-t/2,t/2,-.30,0,0,.14,'lack',srgb('#d9dbdc'));bild(b,f'e_ware{(n0+1)%4}',-t/2+.02,t/2-.02,.16,1.55,-.26);b.box(-t/2,t/2,-.27,0,1.55,1.60,'lack',srgb('#d9dbdc'))
def obst(b,x,y,rz,r,art=0):
    """Obstauslage: schraege Holzkisten voller Fruechte"""
    with b.at(T(x,y,0,rz)):
        b.box(-1.25,1.25,-.02,.95,0,.55,'holz_glatt',NUSS);FR=(('#c8321f',.045),('#e6a417',.046),('#7fae3a',.043),('#d8622a',.05),('#5a8a35',.055),('#8c2342',.03),('#e8d04a',.05),('#9a5a2c',.05))
        for i in range(4):
            for j in range(2):
                cx=-.93+i*.62;y0=.02+j*.44;z0=.58+j*.22;c,rr=FR[(i*3+j*5+art)%8]
                with b.at(T(cx,y0,z0,0,18)):
                    b.box(-.29,.29,0,.40,-.12,-.10,'holz_glatt',EICHE)
                    for q in((-.29,-.275,0,.4),(.275,.29,0,.4),(-.29,.29,0,.015),(-.29,.29,.385,.40)):b.box(q[0],q[1],q[2],q[3],-.12,.03,'holz_glatt',EICHE)
                    b.poly([(-.27,.015,.0),(.27,.015,.0),(.27,.385,.0),(-.27,.385,.0)],'lack_matt',[q*.45 for q in srgb(c)]);nx,ny=int(.54/(rr*2)),int(.37/(rr*1.8))
                    for a in range(nx):
                        for e in range(ny):
                            k=r.uniform(.75,1.15);b.dreh([(rr*.8,-rr*.5),(rr,0),(rr*.72,rr*.7),(0,rr*.92)],'kunststoff',[q*k for q in srgb(c)],7,(-.27+(a+.5)*.54/nx+r.uniform(-.006,.006),.02+(e+.5)*.365/ny,.012+r.uniform(-.008,.012)))
                with b.at(T(cx,y0+.03,z0-.09)):b.box(-.10,.10,-.052,-.045,.0,.07,'lack',WEI if (i+j)%3 else GEL)
def kasse(b,x,y,k):
    """Kassentisch, Band laeuft nach -Y (zum Fenster hin bezahlt man)"""
    with b.at(T(x,y,0)):
        b.box(-.45,.15,-1.6,1.5,0,.78,'lack',srgb('#e9eaea'),bev=.01);b.box(-.45,.15,-1.6,1.5,.10,.16,'lack',BLA);b.box(-.42,.12,-.2,1.48,.78,.80,'gummi',srgb('#26282a'));b.box(-.47,-.42,-1.6,1.5,.78,.86,'metall');b.box(.12,.17,-1.6,1.5,.78,.86,'metall');b.box(-.42,.12,-1.58,-.25,.78,.79,'metall')
        b.box(.15,.75,-.95,-.1,0,.74,'lack',srgb('#d5d7d7'),bev=.01);drehstuhl(b,.62,.25,0,srgb('#33363a'));b.rohr((.25,-.55,.74),(.25,-.55,1.22),.02,'metall',None,8)
        with b.at(T(.25,-.52,1.12,-60)):b.box(-.18,.18,.0,.03,0,.28,'lack',ANT2,bev=.006);bild(b,'s_kassenbild',-.165,.165,.015,.265,-.003,SCHIRM)
        b.rohr((-.46,1.2,.8),(-.46,1.2,2.35),.022,'metall',None,8)
        for s in(0,180):
            with b.at(T(-.46,1.2,2.3,s)):b.box(-.17,.17,-.05,.05,0,.42,'lack',ANT2,bev=.01) if s==0 else None;bild(b,f'e_kasse{k}',-.155,.155,.02,.40,-.054,SCHIRM if k<2 else MATT)
        for i in range(5):b.cbox(-.3+.12*(i%3),.15+.22*i,.80,.10,.16,.05+.03*(i%4),'kunststoff',FARB[(i*3+k)%8],bev=.01)
def vorn(b,r):
    """Ostfassade"""
    Z_=[(0.,VX0),(VX0,B_)]
    b.box(0,GL[0],-.04,.0,-.6,.52,'betonwand',srgb('#77797a'),ohne='Y')
    # geschlossene Fassade: Felder aus Paneelen, Holz-Lamellen und Plakatkaesten, darueber Fensterband
    paneele(b,0,GL[0],.52,2.98 if 0 else 3.35,-.03,PAN,.94,r);paneele(b,0,GL[0],4.35,HO-.02,-.03,PAN,.84,r);paneele(b,GL[0],VX0,3.55,HO-.02,-.03,PAN,.84,r);paneele(b,VX0,B_,VH+.05,HO-.02,-.03,PAN,.84,r)
    b.box(0,GL[0],-.05,.0,3.35,3.42,'lack',ANT,ohne='Y');b.box(0,GL[0],-.05,.0,4.28,4.35,'lack',ANT,ohne='Y')
    n=26
    for i in range(n+1):x=GL[0]*i/n;b.box(max(0,x-.03),min(GL[0],x+.03),-.04,.05,3.42,4.28,'lack',ANT)
    b.poly([(0,.02,3.42),(GL[0],.02,3.42),(GL[0],.02,4.28),(0,.02,4.28)],'glas_fern',(.8,.85,.9))
    for i,x in enumerate((3.1,10.4,17.6,24.9,32.1,38.6)):
        with b.at(None,'haupt'):lamellen(b,x-2.35,x-1.05,.56,3.32,-.035,NUSS,.085,.05,.06);lamellen(b,x+1.05,x+2.35,.56,3.32,-.035,NUSS,.085,.05,.06)
        w=1.72;h=w/BD['e_plakat0'][4];b.box(x-w/2-.08,x+w/2+.08,-.14,-.02,.74,.90+h,'lack',ANT,bev=.012);bild(b,f'e_plakat{i%4}',x-w/2,x+w/2,.82,.82+h,-.146,KASTEN);b.poly([(x-w/2-.02,-.152,.80),(x+w/2+.02,-.152,.80),(x+w/2+.02,-.152,.84+h),(x-w/2-.02,-.152,.84+h)],'glas_klar')
    # Kassenzone: grosse Scheiben
    b.box(GL[0],VX0,-.04,.14,-.6,.12,'betonwand',srgb('#77797a'),ohne='z');verglasung(b,GL[0],VX0,.12,3.55,-.02,1.76,(2.75,),ANT,.065,.14)
    # Bereich unter dem Vordach: Scheiben, Windfang
    for a,e in((VX0,WF[0]),(WF[1],66.2)):b.box(a,e,-.04,.14,-.6,.12,'betonwand',srgb('#77797a'),ohne='z');verglasung(b,a,e,.12,3.55,-.02,1.6,(2.75,),ANT,.065,.14)
    b.box(VX0,B_,-.03,.0,3.55,VH+.05,'lack_matt',ANT,ohne='Y');lamellen(b,66.2,B_,.0,3.55,-.0,NUSS,.085,.05,.06)
    # Windfang mit Schiebetueren (vorn und innen offen stehend)
    x0,x1,y=WF;h=2.95;b.box(x0-.06,x1+.06,y-.06,.0,h,h+.34,'lack',ANT,bev=.012);b.box(x0,x1,y,.0,h-.02,h,'lack_matt',WEI,ohne='Z')
    for x in(x0,x1):
        with b.at(frame((x,0 if x==x0 else y,0),(0,-1 if x==x0 else 1,0))):verglasung(b,0,-y,.04,h,-.04,1.15,(),ANT,.06,.08)
    m=(x0+x1)/2
    for yy,k in((y,1),(.02,0)):
        with b.at(T(0,yy,0)):
            b.box(x0,x1,-.03,.09,2.42,2.62,'lack',ANT2,bev=.008);verglasung(b,x0,x1,2.62,h,0,1.7,(),ANT,.05,.06)
            for s in(-1,1):
                verglasung(b,min(m+s*1.05,m+s*2.6),max(m+s*1.05,m+s*2.6),.03,2.42,.0,1.55,(),ANT,.05,.05)
                verglasung(b,min(m+s*.98,m+s*1.9),max(m+s*.98,m+s*1.9),.03,2.42,.055,1.,(),ANT2,.045,.04)
            b.box(m-.16,m+.16,-.055,-.03,2.44,2.52,'lack',ANT2)
    tafl(b,'e_ein',1.05,m-1.1,h+.045,y-.075,KASTEN,.0,ANT,.01,.26);tafl(b,'e_aus',1.05,m+1.1,h+.045,y-.075,KASTEN,.0,ANT,.01,.26);b.box(m-1.6,m+1.6,y+.12,-.1,.004,.014,'stoff',srgb('#3a3c3e'))
    bild(b,'e_zeiten',x0+.20,x0+.72,1.15,1.15+.52/BD['e_zeiten'][4],y-.014)
    for s in(-1,1):b.box(m+s*1.35-.5,m+s*1.35+.5,y+.05,y+.055,.0,.0) if 0 else None
    # Vordach: schlanke Stuetzen, Holzuntersicht, blaue Blende mit Schrift
    b.box(VX0,VX1,VY,-.0,VH-.03,VH,'holz_lamelle',srgb('#a8784a'),ohne='ZY');b.box(VX0-.05,VX1+.05,VY-.05,-.03,VH,VH+.30,'lack',ANT,bev=.015)
    b.box(VX0-.02,VX1+.02,VY-.02,VY+.14,VH+.30,VH+1.42,'lack',BLA,bev=.02);b.box(VX0-.02,VX0+.14,VY+.14,-.03,VH+.30,VH+1.42,'lack',BLA);b.box(VX1-.14,VX1+.02,VY+.14,-.03,VH+.30,VH+1.42,'lack',BLA)
    b.box(VX0-.03,VX1+.03,VY-.045,VY+.16,VH+1.42,VH+1.47,'metall_matt',ANT);b.box(VX0,VX1,VY-.065,VY-.05,VH+.03,VH+.06,'leucht_nacht',srgb('#ffe3b8'))
    b.poly([(VX0,VY+.14,VH+.32),(VX1,VY+.14,VH+.32),(VX1,-.03,VH+.32),(VX0,-.03,VH+.32)],'beton',srgb('#a5a5a0'))
    for x in(51.0,54.6,61.0,66.0,71.3):b.dreh([(.13,0),(.13,.02),(.075,.03),(.075,VH-.03)],'lack',ANT,18,(x,VY+.35,0));zylkol(b,x,VY+.35,-.3,.1,4.2)
    w=b.text('EDEKA',.74,'leucht_nacht',GEL,.09,'Inter-Black',x=57.8,y=VY-.025,z=VH+.49,seite='lack',sp=1.08);b.text('Dein Markt in Heimsheim',.30,'leucht_nacht',srgb('#ffffff'),.05,'Inter-Bold',x=66.6,y=VY-.025,z=VH+.71,seite='lack')
    for i in range(7):
        x=52.3+i*3.05;b.dreh([(.085,-.006),(.095,-.008),(.095,.004)],'metall',(.8,.8,.8),16,(x,VY*.5,VH-.03));b.poly([(x+.08*math.cos(t),VY*.5+.08*math.sin(t),VH-.034) for t in np.linspace(0,-2*math.pi,15)[:-1]],'leucht_warm',srgb('#ffe6c6'))
    # Attika und Ecke zum Nachbarmarkt
    b.box(-.06,B_+.02,-.08,.24,HO-.02,HO+.06,'metall_matt',ANT,bev=.012);b.box(B_-.02,B_+.03,-.06,1.,-.4,HO,'lack_matt',PAN2,ohne='z')
    # Schrift am suedlichen Fassadenteil
    b.box(1.2,9.6,-.10,-.03,4.72,5.82,'lack',BLA,bev=.015);b.text('EDEKA',.62,'leucht_nacht',GEL,.07,'Inter-Black',x=5.4,y=-.105,z=4.96,seite='lack',sp=1.08)
def huelle(b,r):
    """Seiten, Rueckseite, Dach"""
    U=unary_union([sbox(0,0,B_,23.71),sbox(6.17,0,B_,TI),sbox(-6.47,27.2,B_,TI)]);R_=np.array(U.exterior.coords)[:-1];R_=R_ if U.exterior.is_ccw else R_[::-1]
    TORE=[(14.2,17.4,0.,3.5),(19.0,22.0,0.,3.5)]
    for i in range(len(R_)):
        p,q=R_[i],R_[(i+1)%len(R_)];d=q-p;W_=np.hypot(*d)
        if abs(p[1])<.01 and abs(q[1])<.01 or p[0]>B_-.1 and q[0]>B_-.1:continue                 # Front eigene Funktion; Nordwand = Nachbar
        with b.at(frame((*p,0),(d[0],d[1],0))):
            F_=[]
            if abs(p[0])<.05 and abs(q[0])<.05:                                                   # Suedwand Y 0..23.7, Laufrichtung?
                f=lambda y:(p[1]-y) if d[1]<0 else (y-p[1]);F_=[tuple(sorted((f(a),f(e))))+(u,o) for a,e,u,o in TORE]+[tuple(sorted((f(3.2),f(4.8))))+(0.,2.5)]
            zb=-1.0;loch(b,W_,zb+.0,HO,F_,'trapez',PAN2,.25,'lack',ANT);b.box(-.03,W_+.03,-.05,.0,zb,.46,'betonwand',srgb('#77797a'),ohne='Yz') if not F_ else None
            if F_:
                C=sorted([0.,W_]+[v for f_ in F_ for v in f_[:2]]);[b.box(a,e,-.05,.0,zb,.46,'betonwand',srgb('#77797a'),ohne='Yz') for a,e in zip(C[::2],C[1::2])]
                for a,e,u,o in F_:
                    if o>3:
                        for k in range(int(o/.42)):b.box(a+.02,e-.02,.14,.18,k*.42+.006,(k+1)*.42-.006,'lack',srgb('#b9bdbf'),ohne='Y',bev=0)
                        b.box(a-.35,e+.35,-1.25,.0,o+.16,o+.30,'lack',ANT,bev=.02);[b.rohr((x,-1.15,o+.28),(x,-.02,o+1.05),.018,'metall_matt',None,6) for x in(a-.2,e+.2)];[b.box(x-.10,x+.10,-.22,.0,.35,1.0,'gummi',srgb('#1c1c1c'),bev=.02) for x in(a-.25,e+.25)];[poller(b,x,-.8,0,1.05,.07,srgb('#f0b51e')) for x in(a-.35,e+.35)]
                    else:
                        b.box(a,e,.10,.16,0,o,'lack',ANT);b.poly([(a+.12,.095,1.0),(e-.12,.095,1.0),(e-.12,.095,o-.2),(a+.12,.095,o-.2)],'glas_fern',(.9,.9,.9));b.box(a-.5,e+.5,-1.3,.0,o+.2,o+.32,'lack',ANT,bev=.02);tafl(b,'e_pfand',2.2,(a+e)/2,o+.42,-.05,KASTEN,.03,ANT,.05);b.licht(((a+e)/2,-.8,o+.05),'#fff1da',7,3.,name='pfand')
                a,e=min(f(14.2),f(22.)),max(f(14.2),f(22.));tafl(b,'e_liefer',3.0,(a+e)/2,4.75,-.05,MATT,.03,ANT,.05);b.licht(((a+e)/2,-1.3,4.5),'#ffe9c8',14,8.,'spot',((a+e)/2,-3.4,0),68,'anlieferung')
            b.box(-.06,W_+.06,-.07,.2,HO-.02,HO+.06,'metall_matt',ANT,bev=.012)
            for k in range(1,int(W_/11)+1):x=k*W_/(int(W_/11)+1);b.rohr((x,-.09,HO-.1),(x,-.09,-.8),.055,'metall_matt',None,8);b.box(x-.12,x+.12,-.2,-.02,HO-.42,HO-.14,'metall_matt',None)
            if p[1]>TI-.1 and q[1]>TI-.1:
                for k in range(5):
                    x=9.+k*13.5;b.box(x-.55,x+.55,-.04,.0,0,2.1,'lack',ANT);b.box(x-.7,x+.7,-.12,.0,2.35,2.5,'lack',srgb('#e8efe9'));b.box(x+2.,x+4.4,-.55,-.02,3.6,4.4,'lack',srgb('#c6c9c9'),bev=.02)
            b.poly([(0,.22,DA),(W_,.22,DA),(W_,.22,HO),(0,.22,HO)][::-1],'trapez',PAN2)
    b.poly([(0,.24,DA),(B_,.24,DA),(B_,.24,HO),(0,.24,HO)][::-1],'lack_matt',PAN2);e=np.array(U.exterior.coords)[:-1];b.poly(np.c_[e,np.full(len(e),DA)],'beton',srgb('#c4c3bd'))
    for y in np.arange(4,TI-1,4.4):b.box(.4,B_-.2,y-.05,y+.05,DA,DA+.035,'beton',srgb('#aeada8'),ohne='z')
    # Lichtkuppeln nach Luftbild (Meter entlang Front, Tiefe)
    for x,y in((52.6,8.9),(51.5,26.2),(40.8,8.0),(34.0,25.4),(30.0,7.6),(17.6,7.0),(17.5,23.4)):
        b.box(x-1.0,x+1.0,y-.75,y+.75,DA,DA+.42,'lack_matt',srgb('#d4d5d2'),ohne='z');b.box(x-1.06,x+1.06,y-.81,y+.81,DA+.42,DA+.47,'metall_matt',None);nq=6
        for j in range(nq):
            f=lambda t:(y-.72+1.44*t,DA+.47+.26*math.sin(math.pi*t));(a,za),(e_,ze)=f(j/nq),f((j+1)/nq);b.poly([(x-.95,a,za),(x+.95,a,za),(x+.95,e_,ze),(x-.95,e_,ze)],'glas_fern',(.6,.6,.6))
    for x,y in((66.,12.),(64.5,22.),(9.,19.),(24.,15.5)):b.rohr((x,y,DA),(x,y,DA+.75),.24,'metall_matt',None,14);b.dreh([(.40,0),(.42,.12),(.1,.30),(0,.31)],'metall_matt',None,14,(x,y,DA+.72))
    b.cbox(58.,20.,DA,4.2,2.0,1.6,'lack',srgb('#bfc3c4'),bev=.03);b.box(56.2,59.8,18.97,18.99,DA+.3,DA+1.3,'lack_matt',ANT2);b.rohr((60.1,20.,DA+.9),(63.,20.,DA+.9),.35,'metall',None,16)
def innen(b,r):
    """Marktraum hinter den Scheiben (12 m tief sichtbar, dahinter Warenwand)"""
    X0,X1,Y1,HD=GL[0]-6.,B_-.3,13.2,4.6;b.poly([(X0,.14,.002),(X1,.14,.002),(X1,Y1,.002),(X0,Y1,.002)],'fliesen',BODEN);b.poly([(X0,.14,HD),(X0,Y1,HD),(X1,Y1,HD),(X1,.14,HD)],'lack_matt',srgb('#5a5d5f'))
    b.poly([(X0,.14,0),(X0,Y1,0),(X0,Y1,HD),(X0,.14,HD)][::-1],'putz',WEI);b.poly([(X1,.14,0),(X1,Y1,0),(X1,Y1,HD),(X1,.14,HD)],'putz',srgb('#d8c6a4'));b.poly([(X0,Y1,0),(X1,Y1,0),(X1,Y1,HD),(X0,Y1,HD)],'putz',srgb('#e4e2db'));b.poly([(X0,.15,3.55),(X1,.15,3.55),(X1,.15,HD),(X0,.15,HD)][::-1],'lack_matt',ANT);b.poly([(66.2,.15,0),(X1,.15,0),(X1,.15,3.6),(66.2,.15,3.6)][::-1],'putz',WEI)
    b.poly([(X0,.15,0),(GL[0],.15,0),(GL[0],.15,3.6),(X0,.15,3.6)][::-1],'putz',WEI)
    # Decke: Lichtbaender, Luftkanal
    for y in(1.9,4.4,6.9,9.4,11.9):b.box(X0+.5,X1-.5,y-.05,y+.05,4.02,4.07,'leucht',srgb('#fff6ea'));b.box(X0+.5,X1-.5,y-.07,y+.07,4.07,4.13,'lack_matt',ANT2);[b.rohr((x,y,4.1),(x,y,HD),.006,'metall_matt',None,4) for x in np.arange(X0+2,X1,4.)]
    b.rohr((X0,8.2,4.33),(X1,8.2,4.33),.22,'metall',None,16)
    # Rueckwand: Warenwand mit Bereichsschildern
    n=16
    for i in range(n):x=X0+.2+i*(X1-X0-.4)/n;bild(b,f'e_ware{(3,4,0,5,1,2,3,4)[i%8]}',x,x+(X1-X0-.4)/n-.02,.1,2.35,Y1-.5);b.box(x-.02,x+.01,Y1-.52,Y1,0,2.4,'lack',srgb('#d9dbdc'))
    b.box(X0,X1,Y1-.55,Y1,2.38,2.44,'lack',srgb('#d9dbdc'));b.box(X0,X1,Y1-.5,Y1-.44,2.44,3.1,'holz_glatt',EICHE,ohne='Y')
    for i,k in enumerate((2,3,4,5,1)):x=X0+3.4+i*7.3;bild(b,f'e_gang{k}',x-1.4,x+1.4,2.5,3.05,Y1-.51,KASTEN)
    # Regalzeilen quer (Gaenge laufen nach hinten)
    for i,x in enumerate((37.4,40.4,43.4,46.4,49.4)):
        with b.at(T(x,9.1,0,90)):regalzeile(b,-3.2,3.0,0,1.95,.95,i,r)
    for i,(x,k) in enumerate(((38.9,2),(44.9,5),(51.0,3))):
        with b.at(T(x,5.35,2.65)):b.box(-.95,.95,0,.04,0,.42,'lack',ANT2);bild(b,f'e_gang{k}',-.94,.94,.01,.41,-.003,KASTEN);[b.rohr((s*.8,.02,.42),(s*.8,.02,1.4),.005,'metall_matt',None,4) for s in(-1,1)]
    # Kassen
    for k in range(4):kasse(b,43.2+k*2.05,3.05,k)
    b.box(42.0,42.1,1.2,5.,.0,1.05,'metall_matt',None);b.box(51.2,51.26,1.0,4.9,.0,.95,'glas_fern',(.6,.6,.6)) if 0 else b.rohr((51.3,1.0,.95),(51.3,4.9,.95),.022,'chrom',None,8)
    # Obst und Gemuese gleich am Eingang
    for i,(x,y,rz) in enumerate(((55.2,5.0,0),(58.2,5.0,0),(61.2,5.0,0),(55.2,7.6,180),(58.2,7.6,180),(61.2,7.6,180))):obst(b,x,y,rz,r,i)
    with b.at(T(58.2,4.7,2.75)):b.box(-1.7,1.7,0,.05,0,.62,'holz_glatt',EICHE,bev=.01);bild(b,'e_gang0',-1.62,1.62,.0,.62,-.005,KASTEN,aus=(0,.04,1,.96));[b.rohr((s*1.4,.02,.62),(s*1.4,.02,1.3),.005,'metall_matt',None,4) for s in(-1,1)]
    # Baeckerei mit Theke und Sitzplaetzen
    b.box(64.2,71.4,5.2,5.95,0,.95,'holz_glatt',NUSS,bev=.01);b.box(64.2,71.4,5.15,5.2,.12,.86,'lack',srgb('#3a2a1e'));b.box(64.1,71.5,5.1,6.0,.95,.99,'granit',srgb('#4a4744'));b.box(64.3,71.3,5.25,5.28,.99,1.42,'glas_fern',(1.,.85,.6)) if 0 else b.poly([(64.3,5.26,.99),(71.3,5.26,.99),(71.3,5.36,1.42),(64.3,5.36,1.42)],'glas_klar')
    for i in range(3):bild(b,'e_ware5',64.4+i*2.3,66.6+i*2.3,1.0,2.5,7.3);b.box(64.3,71.3,5.4+0*i,5.9,1.03,1.05,'metall',None)
    b.box(64.1,71.5,7.32,7.4,0,3.4,'holz_glatt',EICHE);bild(b,'e_gang1',66.1,69.5,2.65,2.65+3.4/BD['e_gang1'][4],7.30,KASTEN)
    for i in range(9):
        for j in range(3):b.dreh([(.10,0),(.13,.03),(.09,.08),(0,.095)],'kunststoff',srgb(('#b9793a','#8f5526','#cf9a55')[(i+j)%3]),9,(64.7+i*.75+r.uniform(-.05,.05),5.45+j*.17,1.05))
    for x in(65.2,67.8,70.4):pendel(b,x,5.5,HD,2.35,srgb('#26282b'),.16)
    for x,y in((63.6,2.0),(65.6,1.5)):
        tisch(b,x,y,20,.7,.7,.74,EICHE,'holz_glatt',True);[stuhl(b,x+.62*math.cos(a),y+.62*math.sin(a),math.degrees(a)+90,srgb('#8a4a2c') if k else srgb('#33363a')) for k,a in enumerate((.3,2.4,4.5))]
    pflanze(b,62.4,1.0,0,1.7,4);pflanze(b,54.2,.9,0,1.6,6)
    for i in range(3):wagen(b,53.2,2.0+i*1.1,0,90+i*4)
def gelaende(b,r):
    gz=lambda x,y:b.boden((x,y))
    # Gehweg unter dem Vordach, sonst schmaler Streifen am Sockel
    PL=Polygon([(VX0-1.4,-.0),(VX0-1.4,VY-.55),(B_+1.5,VY-.55),(B_+1.5,-.0)]);ST=sbox(-.4,-.75,VX0-1.4,.0)
    def hz(x,y):t=np.clip((-y-2.5)/2.,0,1);return -.004*(1-t)+t*max(gz(x,VY-.55)+.09,-.02)
    belag(b,PL,'pflaster',hz,srgb('#a39e95'),0,1.0,kante=.3,ck=srgb('#777777'));belag(b,ST,'platten',lambda x,y:max(gz(x,-.8)+.06,-.10),srgb('#9c988f'),0,2.,kante=.25)
    bord(b,[(VX0-1.4,0),(VX0-1.4,VY-.55)],lambda x,y:hz(x,y)-.11,.12,.12);bord(b,[(VX0-1.4,VY-.55),(B_+1.5,VY-.55)],lambda x,y:hz(x,y)-.11,.12,.12)
    with b.at(None,'kol_concrete'):belag(b,PL,'k',hz,raster=2.,kante=.6);belag(b,ST,'k',lambda x,y:max(gz(x,-.8)+.06,-.10),raster=4.,kante=.3);b.box(X0k,B_,.0,13.,-.3,.0,'k')
    b.frei(PL.buffer(.3));b.frei(sbox(-7.,-1.,B_+.5,TI+.5));b.frei(sbox(-9.5,12.,0,24.))
    # Noppenplatten vor der Tuer
    m=(WF[0]+WF[1])/2;belag(b,sbox(m-1.5,WF[2]-.95,m+1.5,WF[2]-.35),'platten',hz,srgb('#e2dfd4'),.008,1.)
    return hz
X0k=GL[0]-6.
def aussen(b,r,hz):
    # Wagenstation unter dem Vordach (3 Reihen), Schild, Buegel
    for j,y in enumerate((-3.0,-2.25,-1.5)):
        n=(7,9,8)[j]
        for i in range(n):
            with b.at(None,'nah'):wagen(b,70.7-i*.27,y,hz(69,y),180)
        for s in(-1,1):b.zug(rund([V(71.5,y+s*.36,0),V(71.5,y+s*.36,.95),V(66.7,y+s*.36,.95),V(66.7,y+s*.36,0)],.2,4),.024,'metall',None,8)
    kol(b,66.7,71.5,-3.4,-1.1,-.2,1.05);tafl(b,'e_wagen',2.2,69.1,2.62,-.12,KASTEN,.03,ANT,.05)
    # Fahrradstaender mit Raedern-Buegeln, Bank, Abfall, schwarzes Brett, Pflanzkuebel
    for i in range(6):x=51.2+i*.62-.0;b.zug(rund([V(x,-1.0,0),V(x,-1.0,.78),V(x,-1.75,.78),V(x,-1.75,0)],.14,5),.021,'metall',None,8)
    kol(b,51.1,54.4,-1.8,-.95,-.2,.8);b.rohr((50.9,-1.2,0),(50.9,-1.2,2.1),.025,'metall',None,8)
    with b.at(T(50.9,-1.24,1.75)):tafl(b,'e_rad',.6,0,0,0)
    with b.at(T(63.6,-.55,hz(63.6,-.5))):
        [b.box(-.85,.85,-.24+k*.12,-.135+k*.12,.43,.465,'holz',NUSS,bev=.006) for k in range(4)];[b.box(s*.62-.03,s*.62+.03,-.24,.24,0,.43,'lack',ANT) for s in(-1,1)]
    muelleimer(b,61.7,-.5,0,hz(61.7,-.5),ANT,1.05,'weiss',False);muelleimer(b,65.6,-.5,0,hz(65.6,-.5),ANT,1.05,'weiss',False)
    for x,s in((51.6,1),(62.3,2)):kuebel(b,x,VY+.55-.75,hz(x,VY)-.0,.7,.62,ANT,'buchs',s);kol(b,x-.36,x+.36,VY-.58,VY+.18,-.2,.8)
    # Pflanzen- und Blumenregal links vom Eingang
    with b.at(T(48.3,-.62,hz(49.3,-1.))):
        for k in range(3):
            b.box(-1.3,1.3,-.30+k*.16,.04+k*.08,.22+k*.36,.25+k*.36,'holz_glatt',NUSS)
            for i in range(8):x=-1.14+i*.325;q=random.Random(i*7+k);b.dreh([(.055,0),(.075,.11),(0,.11)],'kunststoff',srgb('#8a4a30'),10,(x,-.13+k*.12,.25+k*.36));busch(b,x,-.13+k*.12,.33+k*.36,.115,q,'bluete' if (i+k)%2 else 'buchs',8)
        for s in(-1.28,1.28):b.box(s-.025,s+.025,-.30,.16,0,1.1,'holz_glatt',NUSS)
    kol(b,47.,49.6,-1.,-.4,-.2,1.)
    # Pfandraum/Leergut: Kistenstapel und Palette an der Suedseite
    for i,(x,y,n) in enumerate(((-.62,6.2,5),(-.62,6.75,4),(-1.1,6.4,3),(-.62,7.3,5))):
        for k in range(n):
            c=srgb(('#7a3b1e','#1f5a8a','#b3271f','#3d6b35')[(i+k//2)%4]);z=.0+k*.29;b.box(x-.20,x+.20,y-.15 if 0 else y-.26,y+.26,z+.015,z+.285,'kunststoff',c,bev=.015);[b.box(x-.203,x+.203,y-.20+q*.14,y-.12+q*.14,z+.10,z+.20,'lack_matt',ANT2) for q in range(3)]
    for k in range(6):b.box(-2.2,-1.0,10.6,11.4,.0+k*.145,.02+k*.145,'holz_alt',srgb('#a88455'));[b.box(-2.2+q*.55,-2.1+q*.55,10.6,11.4,.02+k*.145,.13+k*.145,'holz_alt',srgb('#8f6d42')) for q in range(3)]
    for x,y,c in((-1.6,24.6,'#2f5b39'),(-3.1,24.6,'#5a5d60'),(-4.6,24.6,'#2b4f8a')):
        with b.at(T(x,y,0)):b.box(-.62,.62,-.5,.5,.16,1.15,'kunststoff',srgb(c),bev=.04);b.box(-.66,.66,-.56,.54,1.15,1.24,'kunststoff',[q*.8 for q in srgb(c)],bev=.03);[b.rohr((s*.5,t-.03,.09),(s*.5,t+.03,.09),.09,'gummi',GU,10) for s in(-1,1) for t in(-.4,.4)];kol(b,-.65,.65,-.55,.55,-.1,1.24)
    kol(b,-1.3,-.4,5.9,7.6,-.2,1.4);kol(b,-2.2,-1.,10.6,11.4,-.2,.9)
    # Wandleuchten Suedfassade, Kundenschilder
    for x in(6.75,14.,21.25,28.5,35.4):
        b.box(x-.09,x+.09,-.20,-.03,2.62,2.94,'lack',ANT2,bev=.012);b.poly([(x-.07,-.18,2.618),(x-.07,-.05,2.618),(x+.07,-.05,2.618),(x+.07,-.18,2.618)],'leucht_nacht',srgb('#ffe0b0'));b.licht((x,-.55,2.5),'#ffd9a0',6.5,1.7,name='fassade')
    # Pylon an der Einfahrt
    x,y=39.86,-33.75;z=gz_(b,x,y)
    with b.at(T(x,y,z,90)):
        b.box(-1.05,1.05,-.20,.20,-.3,6.6,'lack',ANT,bev=.03);b.box(-1.25,1.25,-.28,.28,-.3,.32,'betonwand',srgb('#8a8883'),bev=.03)
        for s in(0,180):
            with b.at(T(0,0,0,s)):
                b.box(-.98,.98,-.235,-.20,4.55,6.45,'lack',BLA,bev=.015);b.text('EDEKA',.34,'leucht_nacht',GEL,.04,'Inter-Black',x=0,y=-.236,z=5.55,seite='lack',sp=1.05);b.text('7 – 21 Uhr',.17,'leucht_nacht',srgb('#ffffff'),.025,'Inter-Bold',x=0,y=-.236,z=4.95,seite='lack')
                w=1.3;bild(b,'e_plakat1' if s else 'e_plakat0',-w/2,w/2,2.45,2.45+w/BD['e_plakat0'][4],-.206,KASTEN);bild(b,'e_kunden',-.8,.8,1.25,1.25+1.6/BD['e_kunden'][4],-.206)
    b.frei(affine_transform(sbox(-1.4,-.6,1.4,.6),[0,-1,1,0,x,y]))
    with b.at(T(x,y,z,90)):kol(b,-1.25,1.25,-.28,.28,-.3,6.6)
def gz_(b,x,y):return b.boden((x,y))
def edeka():
    b=Bau((float(S0[0]),Y0,float(S0[1])));r=random.Random(9);M=frame((0,0,0),(EX[0],-EX[1],0))
    with b.at(M):
        hz=gelaende(b,r);vorn(b,r);huelle(b,r)
        with b.at(None,'innen'):innen(b,r)
        aussen(b,r,hz)
        import wz_edeka_park;wz_edeka_park.parkplatz(b,random.Random(21))
        for x in(52.5,57.8,63.,68.5):b.licht((x,VY*.5,VH-.25),'#ffe2bc',7.5,2.4,name='vordach')
        for x in(56.4,59.2,65.,68.2):b.licht((x,VY-.7,VH+.95),'#ffe9a8',4.,.9,name='schrift')
        for x,y,e in((44.5,3.2,3.4),(52.,4.4,3.2),(58.5,3.4,3.4),(66.5,3.4,3.0),(46.,9.,3.0),(58.,9.6,3.0)):b.licht((x,y,3.7),'#fff4e4',9.5,e,name='markt',tag=.85)
        # Kollision: Baukoerper, Windfang seitlich, Front mit Tueroeffnung
        m=(WF[0]+WF[1])/2
        kol(b,0,m-1.0,0,.3,-1.,HO);kol(b,m+1.0,B_,0,.3,-1.,HO);kol(b,m-1.,m+1.,0,.3,2.42,HO);kol(b,0,X0k,.3,TI,-1.,HO);kol(b,-6.47,6.2,27.2,TI,-1.,HO);kol(b,X0k,B_,12.6,TI,-1.,HO);kol(b,B_-.3,B_,0,13.,-1.,HO)
        for x in(WF[0],WF[1]):kol(b,x-.05,x+.05,WF[2],0,-.2,2.95)
        for s in(-1,1):kol(b,min(m+s*1.0,m+s*2.6),max(m+s*1.0,m+s*2.6),WF[2]-.03,WF[2]+.08,-.2,2.95)
        kol(b,VX0,VX1,VY,0,VH-.03,VH+1.4)
        for k in range(4):kol(b,42.75+k*2.05,43.95+k*2.05,1.45,4.55,0,.85)
        for x in(37.4,40.4,43.4,46.4,49.4):kol(b,x-.5,x+.5,5.8,12.2,0,1.95)
        kol(b,53.9,62.5,5.0,7.6,0,.8);kol(b,64.1,71.5,5.1,6.,0,1.)
        b.spot('edeka',(m-7.5,VY-3.2,gz_(b,m-7.5,VY-3.2)+.0),(1,0));b.spot('edeka_eingang',(m,VY-1.6,hz(m,VY-.4)),(0,1));b.spot('edeka_lieferung',(-5.,18.,gz_(b,-5.,18.)),(1,0))
        q=b.M@V((X0k+B_)/2,6.7,2.3,1);p=g(q[:3]);b.extra['sonde']=[*p,round(B_-X0k,2),4.6,13.,round(math.atan2(EX[1]*-1,EX[0]),4)]
    return schreibe(b,'edeka')
PBL=srgb('#12489c');PSI=srgb('#cfd4d8')
def polizei():
    """Polizeiposten an der Pforzheimer Strasse (Haus 234 bleibt stehen): Leuchtschild, blaue Lampe, Ausleger, Aushang, Stellplatz-Schild. Schlichte eigene Schilder ohne Hoheitszeichen."""
    A,B=np.array([-68.14,970.92]),np.array([-53.67,970.01]);h0=hoehe(-61.,973.);b=Bau((-61.,h0,970.6));d=B-A;L_=np.hypot(*d)
    with b.at(frame((A[0]+61.,-(A[1]-970.6),0),(d[0],-d[1],0))):
        x=6.4;b.box(x-2.35,x+2.35,-.20,-.02,3.20,3.90,'lack',PSI,bev=.015);b.box(x-2.29,x+2.29,-.215,-.19,3.26,3.84,'lack',PBL,bev=.008);b.text('POLIZEI',.36,'leucht_nacht',srgb('#ffffff'),.03,'Inter-Black',x=x,y=-.216,z=3.37,seite='lack',sp=1.12);b.box(x-2.29,x+2.29,-.222,-.214,3.26,3.295,'leucht_nacht',srgb('#d8ff3a'))
        b.licht((x,-1.3,3.4),'#dce8ff',5.5,1.3,name='posten')
        # Eingang: die Haustuer (1,5 m, zwei Stufen, Unterkante +0,60) kommt aus dem Haus 234 (tools/bake_buildings.py EINGANG). Hier: Vordach, Lichtleiste, Handlauf, Fussmatte
        b.box(x-1.30,x+1.30,-1.32,-.01,2.90,3.02,'lack',ANT,bev=.02);b.box(x-1.22,x+1.22,-1.24,-.05,2.885,2.90,'lack_matt',srgb('#e9e7e0'));b.box(x-1.30,x+1.30,-1.345,-1.315,2.86,3.06,'lack',PBL,bev=.006)
        b.box(x-.75,x+.75,-.72,-.60,2.868,2.886,'leucht_nacht',srgb('#fff0d2'))
        for s_ in(-1,1):b.zug([V(x+s_*1.18,-.02,2.42),V(x+s_*1.18,-.95,2.90)],.022,'lack',ANT,8);b.box(x+s_*1.18-.05,x+s_*1.18+.05,-.03,.0,2.34,2.50,'lack',ANT,bev=.008)
        xr=x+1.06;gr=b.boden((xr,-.2));gv=b.boden((xr,-1.05));b.zug(rund([V(xr,-.14,gr-.1),V(xr,-.14,1.52),V(xr,-1.02,gv+.98),V(xr,-1.02,gv-.1)],.07,4),.020,'metall',None,8);b.zug([V(xr,-.14,1.02),V(xr,-1.02,gv+.50)],.012,'metall',None,6)
        b.box(x+1.0,x+1.22,-.07,-.01,1.62,1.96,'lack',PSI,bev=.008);b.box(x+1.03,x+1.19,-.076,-.068,1.80,1.92,'lack_matt',SCHW);b.box(x+1.085,x+1.135,-.082,-.068,1.69,1.74,'leucht_nacht',srgb('#bfe0ff'))      # Klingel mit Sprechanlage
        b.licht((x,-.75,2.75),'#ffe9c8',4.6,1.5,name='eingang')
        # blaue Lampe auf Wandarm
        xl=x+2.72;b.box(xl-.07,xl+.07,-.05,-.01,3.05,3.55,'lack',ANT,bev=.01);b.zug(rund([V(xl,-.03,3.45),V(xl,-.62,3.45),V(xl,-.62,3.28)],.16,6),.018,'lack',ANT,8);b.dreh([(.05,.30),(.15,.27),(.17,.245),(.17,.225),(.0,.225)][::-1],'lack',ANT,20,(xl,-.62,2.98));b.dreh([(0,-.02),(.09,.0),(.145,.07),(.155,.13),(.14,.225)],'leucht_nacht',srgb('#2a62ff'),20,(xl,-.62,2.98))
        for k in range(6):
            t=k*math.pi/3;b.zug([V(xl+r_*math.cos(t),-.62+r_*math.sin(t),2.98+z) for r_,z in((.16,.225),(.17,.13),(.155,.05),(.10,-.02),(.0,-.035))],.006,'lack',ANT,5,deckel=False)
        b.licht((xl,-.95,3.0),'#3468ff',7.,2.6,name='blaulampe')
        # Ausleger quer zur Strasse, von beiden Seiten lesbar
        xa=.55;b.box(xa-.05,xa+.05,-1.05,-.02,3.60,3.64,'lack',ANT);b.box(xa-.06,xa+.06,-1.04,-.12,2.86,3.56,'lack',PBL,bev=.012);b.box(xa-.066,xa+.066,-1.00,-.16,2.90,2.94,'leucht_nacht',srgb('#d8ff3a'))
        for s_ in(-1,1):
            with b.at(T(xa+s_*.062,-.58,0,90*s_)):b.text('POLIZEI',.15,'leucht_nacht',srgb('#ffffff'),.012,'Inter-Black',x=0,y=0,z=3.20,sp=1.06);b.text('Posten',.10,'leucht_nacht',srgb('#cfe0ff'),.010,'Inter-Bold',x=0,y=0,z=3.02)
        # Aushang
        xh=x-1.74;b.box(xh-.36,xh+.36,-.09,-.01,1.45,2.35,'lack',ANT,bev=.01);b.box(xh-.31,xh+.31,-.096,-.088,1.50,2.30,'lack_matt',WEI)
        with b.at(None,'nah'):
         for k,(t,hh,c) in enumerate((('SPRECHZEITEN',.052,PBL),('Montag bis Freitag',.036,SCHW),('Wenn Licht brennt,',.036,SCHW),('ist jemand da.',.036,SCHW),('Sonst fahren wir',.036,SCHW),('gerade hinter dir.',.036,SCHW))):b.text(t,hh,'lack_matt',c,.004,'Inter-Bold',x=xh,y=-.097,z=2.18-k*.115)
        b.poly([(xh-.33,-.104,1.48),(xh+.33,-.104,1.48),(xh+.33,-.104,2.32),(xh-.33,-.104,2.32)],'glas_klar')
        # Fahrradbuegel und Poller
        for k in range(2):b.zug(rund([V(11.6+k*.8,-.7,0),V(11.6+k*.8,-.7,.8),V(11.6+k*.8,-1.4,.8),V(11.6+k*.8,-1.4,0)],.14,5),.021,'metall',None,8)
    # Stellplatz fuer den Streifenwagen gegenueber (Parkflaeche an der Kirchstrasse)
    X=lambda x,z:(x+61.,-(z-970.6));px,pz=X(-78.3,963.2);z0=hoehe(-78.3,963.2)-h0
    with b.at(T(px,pz,z0,90)):
        b.rohr((0,0,-.3),(0,0,2.75),.03,'metall',None,10);b.box(-.30,.30,-.05,-.03,2.02,2.62,'lack',PBL,bev=.004);b.text('P',.36,'lack',srgb('#ffffff'),.004,'Inter-Bold',x=0,y=-.051,z=2.14);b.box(-.30,.30,-.05,-.03,1.74,1.98,'lack',WEI,bev=.004);b.text('Nur Polizei',.075,'lack_matt',SCHW,.004,'Inter-Bold',x=0,y=-.051,z=1.825)
    cx,cz=-81.4,960.6;qx,qz=X(cx,cz);z1=max(hoehe(cx+a,cz+e) for a in(-1.4,0,1.4) for e in(-.6,0,.6))-h0
    with b.at(T(qx,qz,z1+.012,75,-90)):b.text('POLIZEI',.52,'markierung',srgb('#f2f2ee'),.003,'Inter-Bold',x=0,y=0,z=-.25,sp=1.05)
    q=X(-61.6,973.7);b.spot('polizei',(*q,hoehe(-61.6,973.7)-h0+.08),(.96,-.27));q=X(cx,cz);b.spot('polizei_platz',(*q,z1),(.25,.968))
    return schreibe(b,'polizei')
def rathaus():
    """Stele vor dem Rathaus im Schloss (Zone zum Anmelden); das Gebaeude selbst macht wz_281"""
    x,z=-79.2,815.6;h0=hoehe(x,z);b=Bau((x,h0,z))
    with b.at(T(0,0,0,82)):
        b.box(-.62,.62,-.16,.16,-.3,.16,'granit',srgb('#8d8a84'),bev=.02);b.box(-.52,.52,-.07,.07,.16,2.35,'lack',srgb('#2b3a34'),bev=.02);b.box(-.53,.53,-.075,.075,2.35,2.42,'gold',None,bev=.01)
        for s_ in(0,180):
            with b.at(T(0,0,0,s_)):
                b.text('RATHAUS',.155,'leucht_nacht',srgb('#fff4d8'),.008,'Inter-Black',x=0,y=-.071,z=2.02,sp=1.06);b.box(-.43,.43,-.074,-.068,1.93,1.945,'gold',None)
                with b.at(None,'nah'):
                  for k,t in enumerate(('Moped anmelden','Kennzeichen','Umbauten eintragen','Fundbüro (ohne Garantie)')):b.text(t,.062,'lack_matt',srgb('#efe8d6'),.004,'Inter-Bold',x=0,y=-.071,z=1.76-k*.14)
                  b.text('Bitte anklopfen.',.05,'lack_matt',srgb('#c9b98f'),.004,'Inter-Medium',x=0,y=-.071,z=1.12)
                b.box(-.40,.40,-.078,-.068,.55,.98,'lack',srgb('#e8e2d2'),bev=.004);b.box(-.34,-.02,-.082,-.076,.70,.88,'lack',WEI);b.stack.append(b.stack[-1]);t0=b.teil;b.teil='nah';b.text('071 ZWT',.055,'lack_matt',PBL,.003,'Inter-Bold',x=-.18,y=-.0825,z=.76);b.text('Schild dran?',.045,'lack_matt',SCHW,.003,'Inter-Bold',x=.21,y=-.079,z=.80);b.text('Dann legal.',.045,'lack_matt',SCHW,.003,'Inter-Bold',x=.21,y=-.079,z=.70);b.teil=t0;b.stack.pop()
        b.licht((0,-1.1,2.3),'#ffe9c4',4.5,1.1,name='stele')
    b.frei(sbox(-1.,-1.,1.,1.));q=(-76.2-x,-(821.5-z));b.spot('rathaus',(*q,hoehe(-76.2,821.5)-h0+.05),(-.2,-.98));kol(b,-.35,.35,-.62,.62,-.3,2.4)
    return schreibe(b,'rathaus')
if __name__=='__main__':
    import sys
    for k in(sys.argv[1:] or ['edeka','polizei','rathaus']):{'edeka':edeka,'polizei':polizei,'rathaus':rathaus}[k]()
