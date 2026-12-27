"""Grosse Moped-Halle ZWEIRAD-HAENDLER am Finkenweg (ersetzt den kleinen Laden 'haendler'). Eigener Entwurf auf der echten freien Wiese.
Aufruf: nice -n 10 python3 blender/wz_shop.py   (vorher einmal: python3 blender/wz_shop_bilder.py)
-> wahrzeichen/shop.{glb,daten.txt,kol.txt} und shop_podest.{glb,...}. Mopeds, Preisschilder und Teile an der Wand setzt game/scripts/shop/showroom.gd zur Laufzeit."""
from wz_shop_lib import *
L,T_=21.,11.5;HG=4.30;HD=4.95;HR=5.45;HF=6.15                            # Halle; Glas oben, Decke innen, Attika hinten, Attika vorn
D_=np.array([.8827,-.4699]);N_=np.array([-.4699,-.8827]);P0=np.array([-248.,1254.3]);U0,V0=-2.4,10.5;Y0=18.34
TOR=(15.1,19.3,3.6);TUER=(12.4,14.2,2.45);TW=2.6
# Podeste (Reihenfolge = Kamerafahrt, nach Preis): x, y, Drehwinkel des Mopeds (Grad, 0 = Nase nach +X), gross
PLATZ=[(4.3,2.35,-70,0),(7.35,2.35,-70,0),(10.4,2.35,-70,0),(12.35,5.45,-110,0),(9.2,5.55,-70,0),(2.05,5.45,-60,0),(5.65,5.75,-70,1)]
MEHR=[(2.0,8.5,-60,0),(16.2,5.4,-120,0),(14.9,2.1,-120,0),(5.1,9.0,-70,0)]
def zahnrad_form(r,n=14,tief=.13,ri=None):
    P=[(math.cos(a)*q,math.sin(a)*q) for i in range(n*4) for a,q in[((i-.5)*math.pi/(2*n),r if (i//2)%2 else r*(1-tief))]];G=Polygon(P).buffer(0)
    return G.difference(Point(0,0).buffer(ri,32)) if ri else G
def emblem(b,x,y,z,s=1.):
    """Zahnrad mit Kolben, plastisch, nachts hinterleuchtet (Vorderseite -Y)"""
    with b.at(T(x,y,z,s=s)):
        with b.at(T(0,.10,0,0,90)):b.dreh([(.90,-.02),(.98,.0),(.90,.02)],'leucht_nacht',srgb('#ffd9a8'),40)
        b.platte(zahnrad_form(1.,16,.12,.66),.11,'lack',OG,fase=0);b.platte(Point(0,0).buffer(.70,32),.05,'lack',srgb('#191c1f'),rueck=False)
        with b.at(T(0,-.05,0)):
            K=sbox(-.27,.02,.27,.50).buffer(.02)
            for i in range(3):K=K.difference(sbox(-.3,.39-.075*i,.3,.415-.075*i))
            b.platte(K.difference(Point(0,.14).buffer(.065)),.06,'lack',CR);b.platte(Polygon([(-.05,.10),(.05,.10),(.075,-.36),(-.075,-.36)]).union(Point(0,-.42).buffer(.15,16)).difference(Point(0,-.42).buffer(.085,16)),.045,'lack',CR)
def huelle(b,r):
    """Aussenbau"""
    # Vorderseite: Klinkerturm | Glasfront | Pfeiler | Tor | Klinkerpfeiler
    G0,G1=TW,14.75;x0,x1,ht=TOR
    with b.at(None):
        # Klinkerturm (springt 70 cm vor, ragt ueber das Dach)
        b.box(-.12,TW,-.72,.30,-1.9,7.35,'ziegel',KLINK,ohne='Zz');b.box(-.17,TW+.05,-.77,.35,7.35,7.43,'metall_matt',ANT,bev=.012);b.box(-.14,TW+.02,-.745,.30,-1.9,.36,'betonwand',srgb('#6d6a66'),ohne='z')
        for k in range(3):b.box(-.125,TW+.005,-.745,-.70,4.62+k*.24,4.70+k*.24,'ziegel',srgb('#7a3d2c'))
        emblem(b,1.24,-.86,6.02,.92)
        h=1.42/BD['p_liebe'][4];b.box(.44,2.04,-.80,-.70,1.00,1.18+h+.09,'lack',ANT2,bev=.015);bild(b,'p_liebe',.53,1.95,1.10,1.10+h,-.806,KASTEN);b.poly([(.50,-.812,1.06),(1.98,-.812,1.06),(1.98,-.812,1.14+h),(.50,-.812,1.14+h)],'glas_klar')
        # Rechter Klinkerpfeiler
        b.box(x1,L+.12,-.12,.30,-1.9,HG,'ziegel',KLINK,ohne='Zz');b.box(x1-.0,L+.14,-.145,.30,-1.9,.36,'betonwand',srgb('#6d6a66'),ohne='z')
        # Pfeiler zwischen Glas und Tor
        b.box(G1,x0,-.06,.30,-.6,HG,'lack_matt',ANT,ohne='Zz')
        # Sockel unter dem Glas
        b.box(G0,G1,-.02,.24,-1.9,.0,'betonwand',srgb('#7a7773'),ohne='zZ');b.poly([(G0,-.02,.004),(G1,-.02,.004),(G1,.30,.004),(G0,.30,.004)],'granit',srgb('#5b5a58'))
        verglasung(b,G0,TUER[0],.02,HG,.10,1.62,(2.62,),ANT2,.055,.13);verglasung(b,TUER[1],G1,.02,HG,.10,1.6,(2.62,),ANT2,.055,.13);verglasung(b,TUER[0],TUER[1],TUER[2]+.17,HG,.10,1.8,(),ANT2,.055,.13)
        # Schwerttraeger hinter dem Glas
        for i in range(1,6):
            q=G0+(TUER[0]-G0)*i/6;b.box(q-.012,q+.012,.24,.42,.02,HG,'lack',ANT2)
        # Doppeltuer mit grossen Griffstangen
        a,e,th=TUER;b.box(a-.03,e+.03,.08,.26,th,th+.17,'lack',ANT2);m=(a+e)/2
        for s,(p,q) in((-1,(a+.03,m-.004)),(1,(m+.004,e-.03))):
            b.box(p,p+.07,.13,.18,.02,th,'lack',ANT2);b.box(q-.07,q,.13,.18,.02,th,'lack',ANT2);b.box(p,q,.13,.18,.02,.16,'lack',ANT2);b.box(p,q,.13,.18,th-.09,th,'lack',ANT2);b.poly([(p+.07,.155,.16),(q-.07,.155,.16),(q-.07,.155,th-.09),(p+.07,.155,th-.09)],'glas_klar')
            g_=m+s*.13
            for zz in(.75,1.75):b.rohr((g_,.13,zz),(g_,.06,zz),.010,'chrom',None,8)
            b.rohr((g_,.055,.55),(g_,.055,1.95),.017,'chrom',None,12)
        with b.at(None,'fern'):b.poly([(a,.15,.02),(e,.15,.02),(e,.15,th),(a,.15,th)],'glas_fern')
        bild(b,'s_zeiten',a-.62,a-.20,1.15,1.15+.42/BD['s_zeiten'][4],.094)
        # Tor: offen, Paneele liegen unter der Decke; Rahmen, Schienen, Anfahrschutz
        for q in(x0,x1):b.box(q-.09,q+.09,-.09,.34,0,ht+.06,'lack',ANT2,bev=.01)
        b.box(x0-.09,x1+.09,-.09,.34,ht,HG,'lack_matt',ANT2);tafl(b,'s_rein',2.3,(x0+x1)/2,ht+.13,-.10,KASTEN,.02,ANT2,.03)
        for q in(x0+.16,x1-.16):b.zug(rund([V(q,.30,.05),V(q,.30,ht-.10),V(q,3.9,ht+.22)],.5,6),.022,'metall_matt',None,6)
        for k in range(5):b.box(x0+.14,x1-.14,.72+k*.62,1.30+k*.62,ht+.09+k*.022,ht+.13+k*.022,'lack',srgb('#d9dad8'),bev=.006)
        for q in(x0-.02,x1+.02):poller(b,q+(-.22 if q<17 else .22),-.42,-.02,.95,.055,srgb('#f0b51e'))
        b.poly([(x0,-.12,.006),(x1,-.12,.006),(x1,.32,.006),(x0,.32,.006)],'metall',srgb('#8c9094'));b.box(x0,x1,.02,.07,.0,.012,'gummi',GU)
        with b.at(None,'fern'):b.poly([(x0,.5,0),(x1,.5,0),(x1,.5,ht),(x0,.5,ht)],'glas_fern')
    # Vordach mit Holzuntersicht und Leuchten, darueber Attika mit frei stehenden Leuchtbuchstaben
    VT=-1.75
    b.box(TW,L+.35,VT,.02,HG,HG+.05,'holz_lamelle',srgb('#a06a3c'),ohne='ZY');b.box(TW-.0,L+.38,VT-.04,.0,HG+.05,HG+.36,'lack',ANT2,bev=.014)
    b.box(TW,L+.36,VT-.055,VT-.035,HG+.03,HG+.055,'leucht_nacht',srgb('#ffcf96'));b.box(L+.375,L+.39,VT,.0,HG+.03,HG+.055,'leucht_nacht',srgb('#ffcf96'))
    for i in range(9):
        x=3.6+i*2.1;b.dreh([(.075,-.004),(.085,-.006),(.085,.004)],'metall',(.8,.8,.8),18,(x,VT*.55,HG));b.poly([(x+.07*math.cos(t),VT*.55+.07*math.sin(t),HG-.004) for t in np.linspace(0,-2*math.pi,17)[:-1]],'leucht_warm',srgb('#ffdcae'))
    b.box(TW,L+.10,.0,.22,HG+.36,HF,'trapez',srgb('#2c3135'),ohne='zYx');b.box(TW,L+.15,-.05,.27,HF,HF+.07,'metall_matt',ANT,bev=.01);b.box(L-.02,L+.10,.0,1.5,HG,HF,'trapez',srgb('#2c3135'),ohne='zYx');b.box(L-.05,L+.15,-.05,1.55,HF,HF+.07,'metall_matt',ANT,bev=.01)
    b.poly([(TW,.22,HR),(L,.22,HR),(L,.22,HF),(TW,.22,HF)][::-1],'trapez',srgb('#2c3135'));b.poly([(L-.02,1.5,HR),(L-.02,1.5,HF),(L+.10,1.5,HF),(L+.10,1.5,HR)][::-1],'trapez',srgb('#2c3135'))
    zt=HG+.50;yt=-.95;w=b.text('ZWEIRAD-HÄNDLER',.92,'leucht_nacht',srgb('#fff1da'),.13,'Inter-ExtraBold',x=11.9,y=yt,z=zt,seite='lack',sp=1.05)
    print('Schriftbreite %.2f'%w)
    for q in(-.02,.62):b.box(11.9-w/2-.1,11.9+w/2+.1,yt+.03,yt+.07,zt+q-.03,zt+q+.01,'lack',ANT2)
    for i in range(8):x=11.9-w/2+.2+i*(w-.4)/7;b.box(x-.02,x+.02,yt+.03,yt+.07,HG+.34,zt+.62,'lack',ANT2);b.rohr((x,yt+.05,zt+.55),(x,-.02,zt+.30),.012,'lack',ANT2,5)
    # Seiten und Rueckwand: Trapezblech, Betonsockel, Fensterbaender
    BL=srgb('#4a555c')
    for nm,o,ex,W_,F_ in(('ost',(L,0),(0,1),T_,[(1.2,5.2,2.55,3.95)]),('nord',(L,T_),(-1,0),L,[(1.2,4.2,2.8,3.9),(11.6,12.5,0.,2.1),(15.0,18.5,2.8,3.9)]),('west',(0,T_),(0,-1),T_,[(1.6,4.6,2.9,3.95),(6.0,9.0,2.9,3.95)])):
        with b.at(frame((*o,0),(*ex,0))):
            k=.30 if nm=='ost' else 0.
            loch(b,W_,.36,HR if nm!='ost' else HR,F_ if nm!='nord' else [f if f[2]>.1 else (f[0],f[1],.36,f[3]) for f in F_],'trapez',BL,.16,'lack',ANT2);b.box(0,W_,-.05,.0,-2.1,.36,'betonwand',srgb('#7a7773'),ohne='Yz') if nm!='nord' else [b.box(q0,q1,-.05,.0,-2.3,.36,'betonwand',srgb('#7a7773'),ohne='Yz') for q0,q1 in((0,11.6),(12.5,L))]
            b.box(-.04,W_+.04,-.06,.12,HR,HR+.08,'metall_matt',ANT,bev=.01);b.poly([(0,.2,HR-.35),(W_,.2,HR-.35),(W_,.2,HR),(0,.2,HR)][::-1],'trapez',BL)
            for a_,e_,u_,o_ in F_:
                if u_>.1:
                    n=max(1,round((e_-a_)/1.1))
                    for i in range(n+1):x=a_+(e_-a_)*i/n;b.box(max(a_,x-.03),min(e_,x+.03),.06,.13,u_,o_,'lack',ANT2)
                    for z in(u_,o_-.05):b.box(a_,e_,.06,.13,z,z+.05,'lack',ANT2)
                    b.box(a_-.03,e_+.03,-.05,.06,u_-.04,u_,'lack',ANT2);b.poly([(a_,.09,u_),(e_,.09,u_),(e_,.09,o_),(a_,.09,o_)],'glas_klar')
                    with b.at(None,'fern'):b.poly([(a_,.085,u_),(e_,.085,u_),(e_,.085,o_),(a_,.085,o_)],'glas_fern')
                else:
                    b.box(a_,e_,.05,.12,0,o_,'lack',ANT,bev=.01);b.rohr((a_+.12,.03,1.0),(a_+.24,.03,1.0),.011,'chrom',None,8);b.box(a_-.15,e_+.15,-1.1,.0,-.16,-.02,'metall_matt',ANT);[b.box(a_-.1,e_+.1,-1.1-.28*(i+1),-1.1-.28*i,-.36-.2*i,-.31-.2*i,'metall_matt',ANT) for i in range(5)]
            if nm=='ost':
                bild(b,'s_mural',5.75,10.35,.85,.85+4.6/BD['s_mural'][4],-.03);b.box(5.68,10.42,-.026,.0,.78,.92+4.6/BD['s_mural'][4],'lack_matt',ANT2,ohne='Y')
                for x in(2.0,4.4,6.9,9.2):
                    b.zug(rund([V(x,-.02,4.42),V(x,-.02,4.72),V(x,-.85,4.72),V(x,-.85,4.58)],.15,5),.014,'lack',ANT2,6);b.dreh([(.17,-.12),(.15,-.05),(.05,.0),(.03,.04)],'lack',OG,18,(x,-.85,4.56));b.dreh([(.0,-.10),(.05,-.085),(.055,-.05)],'leucht_warm',srgb('#ffc983'),10,(x,-.85,4.56))
            if nm=='nord':
                for x in(2.6,8.2):
                    b.cbox(x,-.42,-.1,.95,.38,.75,'lack',srgb('#d5d6d3'),bev=.02);b.poly([(x-.30+.28*math.cos(t),-.614,.28+.28*math.sin(t)) for t in np.linspace(0,2*math.pi,21)[:-1]],'lack_matt',ANT2);b.box(x-.45,x+.45,-.55,-.05,-.14,-.10,'metall_matt',ANT)
            for x in((.35,W_-.35) if nm!='ost' else (W_-.25,)):b.rohr((x,-.09,HR-.05),(x,-.09,-1.6),.045,'metall_matt',None,10);b.box(x-.09,x+.09,-.16,-.02,HR-.12,HR+.02,'metall_matt',None)
    # Dach: helle Bahn, Lichtkuppeln, Lueftung, Solar
    b.poly([(0,.2,HR-.35),(L,.2,HR-.35),(L,T_-.05,HR-.35),(0,T_-.05,HR-.35)],'beton',srgb('#9b9a96'))
    for x in(5.2,11.0):
        for y in(3.6,6.6):
            b.box(x-1.5,x+1.5,y-.75,y+.75,HR-.35,HR+.02,'lack_matt',srgb('#c9ccce'),ohne='zZ');S_=[[(x-1.42,y-.67+1.34*j/8,HR+.02+.24*math.sin(math.pi*j/8)) for j in range(9)],[(x+1.42,y-.67+1.34*j/8,HR+.02+.24*math.sin(math.pi*j/8)) for j in range(9)]]
            for j in range(8):b.poly([S_[0][j],S_[1][j],S_[1][j+1],S_[0][j+1]],'glas_fern',(.55,.55,.55))
            b.poly(S_[0][::-1],'lack',srgb('#c9ccce'));b.poly(S_[1],'lack',srgb('#c9ccce'));b.box(x-1.5,x+1.5,y-.75,y-.66,HR+.0,HR+.05,'lack',srgb('#c9ccce'));b.box(x-1.5,x+1.5,y+.66,y+.75,HR+.0,HR+.05,'lack',srgb('#c9ccce'))
    b.cbox(17.6,8.6,HR-.35,2.1,1.2,1.15,'lack',srgb('#b9bcbd'),bev=.03);b.box(16.7,18.5,7.98,8.0,HR-.1,HR+.6,'lack_matt',ANT2);b.rohr((16.5,8.6,HR+.25),(15.2,8.6,HR+.25),.22,'metall',None,16);b.rohr((15.2,8.6,HR-.35),(15.2,8.6,HR+.45),.22,'metall',None,16)
    for i in range(7):
        for j in range(2):
            with b.at(T(2.2+i*1.12,9.1+j*1.1,HR-.22,0,18)):b.box(-.52,.52,-.0,1.7*.62,0,.035,'solar',(1,1,1)) if 0 else (b.box(-.53,.53,0,1.0,0,.03,'metall_matt',ANT2),b.poly([(-.51,.02,.032),(.51,.02,.032),(.51,.98,.032),(-.51,.98,.032)],'solar',(1,1,1)))
def innen(b,r):
    """Verkaufshalle innen"""
    xi0,xi1,yi0,yi1=.22,L-.22,.30,T_-.22
    b.poly([(xi0-.02,yi0,.0),(xi1+.02,yi0,.0),(xi1+.02,yi1,.0),(xi0-.02,yi1,.0)],'shop_boden')
    # Waende
    WS=srgb('#e6e4de')
    lochwand(b,xi0,yi0,yi1,HD,[(T_-3.1,2.9,3.0,1.05),(T_-7.5,2.9,3.0,1.05)],1,'putz',PETR);lochwand(b,xi1,yi0,yi1,HD,[(3.2,2.55,4.0,1.4)],-1,'putz',WS)
    b.wand([(xi0,0),(xi1,0),(xi1,HD),(xi0,HD)],[[(L-4.2,2.8),(L-1.2,2.8),(L-1.2,3.9),(L-4.2,3.9)],[(L-18.5,2.8),(L-15.,2.8),(L-15.,3.9),(L-18.5,3.9)]],'putz',.001,'putz',WS) if 0 else None
    with b.at(T(0,yi1,0)):b.wand([(xi0,0),(xi1,0),(xi1,HD),(xi0,HD)],[[(L-4.2,2.8),(L-1.2,2.8),(L-1.2,3.9),(L-4.2,3.9)],[(L-18.5,2.8),(L-15.,2.8),(L-15.,3.9),(L-18.5,3.9)]],'putz',.10,'putz',WS)
    b.poly([(xi0,yi0,0),(TW+.0,yi0,0),(TW+.0,yi0,HD),(xi0,yi0,HD)][::-1],'ziegel',KLINK);b.poly([(TOR[1]+.09,.31,0),(xi1,.31,0),(xi1,.31,HD),(TOR[1]+.09,.31,HD)][::-1],'putz',WS);b.poly([(TW,yi0,HG),(TOR[1]+.1,yi0,HG),(TOR[1]+.1,yi0,HD),(TW,yi0,HD)][::-1],'lack_matt',ANT2);b.poly([(14.75,.305,0),(TOR[0]-.09,.305,0),(TOR[0]-.09,.305,HG),(14.75,.305,HG)][::-1],'lack_matt',ANT2)
    b.poly([(xi0,yi0,HD),(xi0,yi1,HD),(xi1,yi1,HD),(xi1,yi0,HD)],'trapez',srgb('#2a2e32'))
    for x in(xi0+.012,xi1-.012):b.box(x-.012,x+.012,yi0,yi1,0,.12,'lack',ANT2)
    b.box(xi0,xi1,yi1-.02,yi1,0,.12,'lack',ANT2)
    # Dachtraeger, Stuetzen, Rohre, Oberlichter
    for x in(3.4,7.0,10.6,14.6,18.0):
        fachwerk(b,x,yi0,yi1,HD-.46,.40);b.box(x-.07,x+.07,yi1-.14,yi1,0,HD,'lack',STAHL)
    b.rohr((xi0,8.05,4.62),(xi1,8.05,4.62),.17,'metall',(.72,.74,.76),20)
    for x in(2.,6.,10.,14.,18.):b.rohr((x-.02,8.05,4.62),(x+.02,8.05,4.62),.19,'metall',(.6,.62,.64),20);b.rohr((x+.6,7.86,4.62),(x+.6,7.80,4.62),.10,'lack_matt',ANT2,14)
    for y in(3.6,6.6):
        for x in(5.2,11.0):b.box(x-1.35,x+1.35,y-.6,y+.6,HD-.02,HD-.005,'leucht_weich',srgb('#eef4fb'),ohne='Z')
    waben(b,3.15,1.95,1.12,7,3,4.12,.05,.03,haenger=.36)
    for x in(16.2,18.2):leiste(b,(x,1.4,4.10),(x,6.6,4.10),.07)
    for y in(8.1,10.0):leiste(b,(15.9,y,3.7),(20.2,y,3.7),.06)
    # Fahrgasse vom Tor, Werkstattflaeche
    for x in(15.35,19.05):b.poly([(x-.05,.35,.003),(x+.05,.35,.003),(x+.05,6.9,.003),(x-.05,6.9,.003)],'markierung',OG)
    b.poly([(15.35,6.8,.003),(19.05,6.8,.003),(19.05,6.9,.003),(15.35,6.9,.003)],'markierung',OG);scheibe(b,'s_boden',17.2,3.6,1.0,.004,.95)
    b.poly([(15.45,7.35,.004),(xi1,7.35,.004),(xi1,yi1,.004),(15.45,yi1,.004)],'terrazzo',srgb('#5d6468'))
    for i in range(18):
        a=15.45+i*.3;e=min(a+.15,xi1);b.poly([(a,7.30,.005),(e,7.30,.005),(e+.08,7.42,.005),(a+.08,7.42,.005)],'markierung',srgb('#f0b51e') )
    # --- Teilewand (Rueckwand links): helle Paneele, Schienen, unten Regal mit Kartons; Teile haengt showroom.gd auf
    y=yi1;XA,XB=.55,6.55;b.box(XA,XB,y-.10,y,1.02,3.55,'lack_matt',srgb('#ece9e2'),ohne='Y');n=5
    for i in range(1,n):x=XA+(XB-XA)*i/n;b.box(x-.006,x+.006,y-.103,y-.098,1.02,3.55,'lack_matt',srgb('#a9a59c'))
    for z in(1.62,2.30,2.98):b.box(XA+.03,XB-.03,y-.125,y-.10,z-.014,z+.014,'metall_matt',None)
    for x0,x1,z0,z1 in((XA-.06,XB+.06,3.55,3.61),(XA-.06,XB+.06,.98,1.02)):b.box(x0,x1,y-.14,y,z0,z1,'lack',OG)
    for x in(XA-.06,XB):b.box(x,x+.06,y-.14,y,.98,3.61,'lack',OG)
    b.box(XA,XB,y-.42,y-.36,3.68,3.74,'lack_matt',ANT2);[b.rohr((x,y-.39,3.71),(x,y-.02,3.71),.012,'lack_matt',ANT2,5) for x in(1.,3.5,6.1)];[strahler(b,.95+i*.86,y-.39,3.70,0,-38) for i in range(7)]
    tafl(b,'s_teile',2.0,3.55,3.92,y-.06,KASTEN,.03,ANT2,.05)
    b.box(XA,XB,y-.46,y,.92,.98,'holz_glatt',EICHE,bev=.008);b.box(XA,XB,y-.44,y-.02,.04,.09,'lack_matt',ANT2);b.box(XA,XB,y-.42,y,.48,.505,'holz_glatt',EICHE)
    for i in range(6):x=XA+(XB-XA)*i/5;b.box(max(XA,x-.02),min(XB,x+.02),y-.44,y,.04,.92,'holz_glatt',EICHE)
    b.poly([(XA,y-.01,.05),(XB,y-.01,.05),(XB,y-.01,.92),(XA,y-.01,.92)],'lack_matt',ANT2)
    for i in range(5):
        for k in range(2):
            for q in range(3):
                x=XA+.22+i*1.2+q*.37
                if r.random()<.86:karton(b,x,y-.24,.09 if k==0 else .505,r.randrange(12),r.choice((.30,.32,.27)),r.uniform(-4,4))
    # --- Theke mit Kasse, dahinter Lamellenwand mit Bildschirm
    TX0,TX1,TY=7.05,10.55,8.35
    b.box(TX0,TX1,TY,TY+.62,.10,1.02,'holz_glatt',EICHE,ohne='Zz');b.box(TX0+.04,TX1-.04,TY+.04,TY+.6,0,.10,'lack_matt',ANT2);lamellen(b,TX0,TX1,.12,1.0,TY,EICHE,.085,.05,.03,hinter=ANT2);b.box(TX0-.05,TX1+.05,TY-.06,TY+.68,1.02,1.07,'granit',srgb('#3b3d40'),bev=.008);b.box(TX0+.02,TX1-.02,TY-.02,TY,.085,.105,'leucht',srgb('#ffc88c'))
    b.box(TX1-.62,TX1,TY+.6,TY+1.75,.0,1.02,'holz_glatt',EICHE,ohne='Zz');b.box(TX1-.68,TX1+.05,TY+.6,TY+1.8,1.02,1.07,'granit',srgb('#3b3d40'),bev=.008)
    tafl(b,'s_probe',1.45,8.05,.36,TY-.045,MATT,.015,ANT2,.012)
    with b.at(T(9.35,TY+.36,1.07,180)):b.cbox(0,0,0,.26,.22,.02,'lack',ANT2,bev=.005);b.rohr((0,.03,.02),(0,.03,.16),.018,'metall',None,10);b.box(-.19,.19,.0,.02,.13,.41,'lack',ANT2,bev=.006);bild(b,'s_kassenbild',-.175,.175,.145,.392,-.003,SCHIRM)
    b.cbox(9.9,TY+.30,1.07,.38,.40,.10,'lack',srgb('#26282b'),bev=.01);b.cbox(8.85,TY+.18,1.07,.09,.16,.035,'lack',ANT2,bev=.01);helm(b,7.5,TY+.32,1.07+.112,-20,OG,True,WEI)
    for i in range(3):b.cbox(8.35+i*.06,TY+.2,1.07+i*.0,.05,.22,.29,'lack',(RT,CR,PETR)[i],bev=.002) if 0 else None
    b.box(8.15,8.55,TY+.12,TY+.36,1.07,1.085,'lack',CR);[b.box(8.17+.0,8.36,TY+.14,TY+.34,1.085+.004*i,1.088+.004*i,'lack',(OG,CR,PETR,CR)[i%4]) for i in range(5)]
    y=yi1;b.box(6.95,10.75,y-.02,y,0,3.62,'lack_matt',ANT2,ohne='Y');lamellen(b,6.95,10.75,.0,3.62,y-.02,srgb('#b07f4a'),.10,.055,.045,hinter=None);h=2.55/BD['s_bildschirm'][4];b.box(7.55,10.15,y-.14,y-.05,1.72,1.80+h,'lack',ANT2,bev=.01);bild(b,'s_bildschirm',7.58,10.12,1.76,1.76+h,y-.145,SCHIRM);tafl(b,'s_kasse',1.05,8.85,3.92,y-.06,KASTEN,.03,ANT2,.05)
    for x in(7.4,8.8,10.2):pendel(b,x,TY+.3,HD-.05,2.55,OG,.17)
    # --- Buerotuer
    b.box(11.05,12.05,y-.03,y+.02,0,2.12,'lack',ANT2);b.box(11.10,12.0,y-.05,y-.02,.01,2.07,'holz_glatt',EICHE,bev=.004);b.poly([(11.25,y-.055,1.0),(11.85,y-.055,1.0),(11.85,y-.055,1.9),(11.25,y-.055,1.9)],'glas_fern',(.55,.55,.55));b.rohr((11.2,y-.09,1.02),(11.34,y-.09,1.02),.010,'chrom',None,8);tafl(b,'s_buero',.5,11.55,2.2,y-.03)
    # --- Gebraucht-Ecke: Ziegelwand, Holzpodest, Leuchtschild, Alt-Schilder
    GX0,GX1=12.35,15.15;b.box(GX0,GX1,y-.09,y,0,3.62,'ziegel',srgb('#9a5a42'),ohne='Yz');tafl(b,'s_gebraucht',2.1,(GX0+GX1)/2,2.92,y-.13,KASTEN,.03,ANT2,.05)
    for k in range(18):b.box(GX0+k*(GX1-GX0)/18+.004,GX0+(k+1)*(GX1-GX0)/18-.004,7.75,y-.12,.03,.14,'holz_alt',[q*r.uniform(.75,1.15) for q in srgb('#8a5c36')])
    b.box(GX0,GX1,7.78,y-.12,0,.03,'holz_alt',srgb('#4a3323'));poster(b,'p_gemisch',.62,12.95,1.52,y-.09);poster(b,'p_kolben',.62,14.55,1.52,y-.09)
    fass(b,14.78,y-.52,.14,srgb('#8b2f22'),'hd_oel',10);pflanze(b,12.62,y-.42,.14,1.1,5,srgb('#6b4a32'),.34)
    b.box(GX1+.02,GX1+.10,7.6,yi1,0,1.15,'holz_glatt',EICHE,bev=.01);b.box(GX1-.02,GX1+.14,7.56,yi1,1.15,1.19,'holz_glatt',srgb('#6b4427'),bev=.006)
    # --- Werkstatt-Ecke
    werkbank(b,16.6,20.65,y-.02,0,5,.65,srgb('#2f5d6b'));tw=3.3;th=tw/BD['s_werkzeug'][4];b.box(17.0,17.0+tw+.08,y-.05,y,1.14,1.22+th,'lack',ANT2);bild(b,'s_werkzeug',17.04,17.04+tw,1.18,1.18+th,y-.055);tafl(b,'s_werkstatt',1.9,18.7,3.98,y-.06,KASTEN,.03,ANT2,.05)
    buehne(b,17.5,8.75,.0,3,.58);kasten(b,20.1,8.55,0,-90,OG);drehstuhl(b,16.5,8.3,0,OG);reifen(b,16.0,y-.55,0,5,seed=4);reifen(b,16.02,y-1.2,0,4,seed=9)
    with b.at(T(20.2,7.75,0)):b.rohr((-.35,0,.40),(.35,0,.40),.19,'lack',OG,18);b.cbox(-.05,0,.58,.34,.22,.22,'metall_matt',AL,bev=.01);b.rohr((.18,0,.70),(.18,0,.72),.12,'lack',ANT2,14);[b.rohr((s*.24,q,.0),(s*.24,q,.24),.02,'lack',ANT2,6) for s in(-1,1) for q in(-.12,.12)]
    # Ostwand: Reifenregal und Raeder zwischen Fenster und Tor
    for i in range(3):
        with b.at(T(xi1-.09,5.9+i*.68,3.2,90)):rad(b,0,.285,.065)
    for z in(.35,1.05,1.75):
        for q in(-.10,.12):b.rohr((xi1-.28+q,1.0,z),(xi1-.28+q,5.1,z),.018,'metall_matt',None,6)
        for k in range(14):
            c=1.2+k*.285
            with b.at(T(xi1-.28,c,z+.31,90,0,90)):b.dreh([(.215,-.04),(.24,-.052),(.275,-.045),(.288,0),(.275,.045),(.24,.052),(.215,.04),(.205,0),(.215,-.04)],'gummi',srgb('#1b1b1b'),22,hart=60)
    for q in(1.0,3.05,5.1):[b.box(xi1-.28+s-.02,xi1-.28+s+.02,q-.02,q+.02,0,2.2,'metall_matt',ANT) for s in(-.12,.14)]
    # --- Westwand: Plakate, Helmregal
    with b.at(frame((xi0,0,0),(0,1,0))) if 0 else b.at(T(xi0,0,0,90)):
        # lokal: X = Hallentiefe (y), -Y = +x (in den Raum)
        for i,(n,x) in enumerate((('p_land',3.55),('p_treffen',4.75),('p_nacht',5.95),('p_tacho',7.15))):poster(b,n,.92,x,1.18,-.0);
        b.box(3.0,7.7,-.42,-.36,2.78,2.84,'lack_matt',ANT2);[strahler(b,3.3+i*.8,-.39,2.80,0,38) for i in range(6)]
        for k in range(3):
            z=1.0+k*.52;b.box(8.25,10.9,-.30,0,z-.03,z,'holz_glatt',EICHE,bev=.005);b.box(8.25,10.9,-.29,-.27,z-.045,z-.03,'leucht',srgb('#ffd7a6'))
            for i in range(7):helm(b,8.48+i*.365,-.155,z+.112,r.uniform(-12,12),(OG,CR,PETR,RT,srgb('#e6b52e'),SCHW,srgb('#7fae93'))[(i*3+k*2)%7],True,(WEI,RT,None,SCHW,None,OG)[(i+k)%6])
    # --- Sitzecke hinter dem Klinkerturm: Ledersofa, Tisch, Kaffeemaschine, Pflanze
    with b.at(T(1.35,.86,0,180)):
        Cs=srgb('#7a4626');b.box(-.85,.85,-.38,.40,.14,.40,'leder',Cs,bev=.05);[b.box(-.83+i*.83,-.02+i*.83,-.42,.22,.38,.52,'leder',Cs,bev=.045) for i in range(2)]
        with b.at(T(0,.36,.44,0,-9)):[b.box(-.83+i*.83,-.02+i*.83,-.10,.08,0,.46,'leder',Cs,bev=.05) for i in range(2)]
        for s in(-1,1):b.box(s*.98-.12,s*.98+.12,-.40,.42,.14,.62,'leder',Cs,bev=.05);[b.rohr((s*.9,q,0),(s*.9,q,.15),.016,'chrom',None,8) for q in(-.3,.3)]
    b.dreh([(.0,.36),(.33,.36),(.345,.375),(.345,.39),(.33,.40),(0,.40)],'holz_glatt',srgb('#8a5c36'),26,(1.35,2.05,0));[b.rohr((1.35+.09*math.cos(a),2.05+.09*math.sin(a),.36),(1.35+.27*math.cos(a),2.05+.27*math.sin(a),0),.012,'lack',ANT2,6) for a in np.arange(3)*2.094+.4];[b.cbox(1.28+.0*i,2.0,.40+.006*i,.21,.28,.005,'lack',(OG,CR,PETR)[i]) for i in range(3)];b.dreh([(.03,0),(.038,.08),(.034,.08),(.027,.01),(0,.01)],'kunststoff',WEI,14,(1.52,2.12,.40))
    poster(b,'p_helm',.80,1.35,1.55,yi0) if 0 else None
    with b.at(T(1.35,yi0,0,180)):poster(b,'p_helm',.84,0,1.42,-.0)
    b.box(.30,.86,3.0-.95,3.0-.15,0,.88,'holz_glatt',srgb('#6b4427'),bev=.01);b.box(.28,.88,2.03,2.87,.88,.92,'granit',srgb('#3b3d40'),bev=.006)
    with b.at(T(.55,2.42,.92,90)):b.cbox(0,0,0,.34,.36,.40,'metall',(.75,.76,.78),bev=.02);b.box(-.15,.15,-.185,-.178,.10,.26,'lack',ANT2);b.rohr((-.06,-.22,.20),(-.06,-.17,.20),.02,'chrom',None,8);b.rohr((.06,-.22,.20),(.06,-.17,.20),.02,'chrom',None,8);b.box(-.17,.17,-.26,-.18,.0,.03,'metall_matt',ANT);[b.dreh([(.028,0),(.036,.07),(.032,.07),(.026,.01),(0,.01)],'kunststoff',WEI,12,(-.10+.07*i,.05,.40)) for i in range(4)]
    pflanze(b,.80,.66,0,1.75,3);pflanze(b,14.45,.72,0,1.9,8);pflanze(b,6.8,yi1-.45,0,1.5,11)
    # Reifenspuren am Tor, kleine Matte
    b.box(TUER[0]+.1,TUER[1]-.1,.42,1.35,.002,.014,'stoff',srgb('#2d2f31'));bild(b,'s_offen',0,0,0,0) if 0 else None
    with b.at(T((TUER[1]+14.75)/2,.27,2.72,180)):pass
def hof(b,r):
    gz=lambda x,y:b.boden((x,y));YS=-7.72;XE=28.4
    HOF=Polygon([(-1.5,.0),(-1.5,YS),(XE,YS),(XE+.0,-1.0),(27.4,6.2),(L,6.2),(L,0)])
    def hz(x,y):
        t=np.clip(-y/7.5,0,1);ta=t*t*(3-2*t);k=np.clip((x-L)/3.,0,1);y_=max(y,YS);vorn=-.02*(1-ta)+(gz(x,YS)+.03)*ta
        return vorn if x<=L or y<=0 else (vorn*(1-min(1,y/6.))+(gz(x,y)+.04)*min(1,y/6.))
    belag(b,HOF,'pflaster',hz,srgb('#9a958c'),0,1.0,kante=.5,ck=srgb('#777777'));b.frei(HOF.union(sbox(-1.5,-1.,L+.5,T_+1.2)).buffer(1.,join_style=2))
    with b.at(None,'kol_concrete'):belag(b,HOF,'k',hz,raster=2.,kante=.5);b.box(0,L,.0,T_,-.3,.0,'k')
    bord(b,[(XE,YS),(XE,-1.0),(27.4,6.2),(L,6.2)],hz)
    # Fahrgasse und Laufstreifen in dunklem Pflaster
    for x in(15.35,19.05):belag(b,sbox(x-.09,YS+.1,x+.09,-.12),'pflaster',hz,srgb('#5a5856'),.006,1.)
    belag(b,sbox(TW,-1.85,L+.4,-1.65),'pflaster',hz,srgb('#5a5856'),.006,1.)
    return hz,HOF
def shop():
    FL=P0+D_*U0+N_*V0;b=Bau((float(FL[0]),Y0,float(FL[1])));r=random.Random(5);M=frame((0,0,0),(D_[0],-D_[1],0));TX0,TX1,TY=7.05,10.55,8.35
    with b.at(M):
        hz,HOF=hof(b,r);huelle(b,r)
        with b.at(None,'innen'):innen(b,r)
        # ---- Licht aussen
        for x in(5.,9.5,14.):b.licht((x,-1.05,HG-.15),'#ffcf98',7.5,2.0,name='vordach')
        b.licht((17.2,-1.6,HG-.1),'#ffd9ae',11,7.,'spot',(17.2,-3.2,0),62,'tor',schatten=True)
        for x in(6.4,11.9,17.4):b.licht((x,-.55,HG+1.0),'#ffdcb0',4.6,1.3,name='schrift')
        b.licht((1.24,-1.35,6.0),'#ffb070',4.,1.2,name='emblem')
        for y in(3.2,8.):b.licht((L+1.1,y,4.3),'#ffc98c',9,4.5,'spot',(L+1.6,y,0),66,'seite')
        # ---- Licht innen
        for x,y,e in((4.4,4.0,3.4),(9.8,4.0,3.4),(17.2,3.8,3.0)):b.licht((x,y,3.6),'#fff3e2',9.5,e,name='halle',tag=.75)
        b.licht((3.5,9.6,3.0),'#ffe2bd',6.5,2.6,name='teile',tag=.8);b.licht((8.8,8.7,2.5),'#ffc890',5.,1.8,name='theke',tag=.8);b.licht((18.,9.2,3.3),'#f2f5ff',6.5,2.8,name='werk',tag=.8);b.licht((13.7,9.6,2.6),'#ffc07e',5.,2.2,name='gebraucht',tag=.8)
        # ---- Aussen: Fahnen, Lichterkette, Kuebel, Bank, Aufsteller, Stellplatzlinien
        for i,x in enumerate((-.75,20.9,24.6)):flagge(b,('s_fahne','s_fahne2','s_fahne')[i],x,-7.0,hz(x,-7.0)-.05,6.6,1.12)
        for x in(-.75,20.9,24.6):zylkol(b,x,-7.0,-.6,.09,6.)
        A=lambda x,y,h=3.7:V(x,y,hz(x,y)+h)
        for x,y in((27.9,-7.3),(27.0,5.6)):b.rohr((x,y,hz(x,y)-.3),(x,y,hz(x,y)+3.8),.05,'holz_alt',HO,8);zylkol(b,x,y,-.6,.07,4.)
        lichterkette(b,V(L+.2,-.6,HG+.3),A(27.9,-7.3),16,.55);lichterkette(b,V(L+.15,5.8,HR-.2),A(27.0,5.6),12,.35);lichterkette(b,A(27.9,-7.3),A(27.0,5.6),22,.6);lichterkette(b,V(L+.2,1.0,HG+.2),A(27.45,-.8,3.35),12,.4);b.licht((24.2,-1.2,3.1),'#ffc98c',10,1.6,name='kette');b.licht((24.6,3.6,3.1),'#ffc98c',9,1.4,name='kette')
        for i in range(8):x=21.75+i*.78;belag(b,sbox(x-.03,1.05,x+.03,3.05),'markierung',hz,None,.012,1.)
        belag(b,sbox(21.7,3.02,27.25,3.10),'markierung',hz,None,.012,1.)
        # Bike-Reihe: Radstaender-Leiste
        b.box(21.8,27.0,3.25,3.31,hz(24,3.2)+.16,hz(24,3.2)+.21,'metall_matt',ANT);[b.rohr((x,3.28,hz(x,3.2)-.05),(x,3.28,hz(x,3.2)+.18),.02,'metall_matt',ANT,6) for x in(21.9,23.6,25.3,26.9)]
        for x,y,s in((3.2,-.65,1),(6.4,-.65,2),(9.6,-.65,3)):
            z=hz(x,y);b.cbox(x,y,z-.05,1.7,.5,.60,'lack_matt',ANT,bev=.02,matt='erde');q=random.Random(s)
            for i in range(4):busch(b,x-.62+i*.41,y,z+.50,.24,q,'bluete' if i%2 else 'buchs')
            kol(b,x-.85,x+.85,y-.25,y+.25,-.3,.6)
        with b.at(T(11.35,-.62,hz(11.35,-.6))):
            [b.box(-.72,.72,-.22+k*.115,-.125+k*.115,.43,.465,'holz',srgb('#a0703f'),bev=.006) for k in range(4)]
            for s in(-1,1):b.box(s*.55-.03,s*.55+.03,-.22,.23,0,.43,'betonwand',srgb('#8d8a85'))
        # Kundenstopper am Tor
        with b.at(T(14.4,-2.4,hz(14.4,-2.4),-14)):
            for s in(0,180):
                with b.at(T(0,0,0,s)):
                    with b.at(T(0,-.22,0,0,-12)):b.box(-.36,.36,.0,.03,.03,1.02,'lack',ANT2,bev=.006);bild(b,'s_ankauf' if s else 's_probe',-.33,.33,.62,.62+.66/BD['s_probe'][4],-.003);bild(b,'s_anmelden' if s==0 else 's_probe',-.33,.33,.34,.34+.66/BD['s_probe'][4],-.003)
        kol(b,14.05,14.75,-2.65,-2.15,-.3,1.)
        # Nostalgie-Zapfsaeule "Gemisch" vor dem Turm
        with b.at(T(3.0-.2,-2.5,hz(2.8,-2.5),0)) if 0 else b.at(T(-.35,-1.6,hz(-.35,-1.6),0)):
            loft(b,[[(x*k,y_*k,z) for x,y_ in((-.24,-.17),(.24,-.17),(.24,.17),(-.24,.17))] for z,k in((.0,1.),(1.18,1.),(1.24,.92))],'lack',OG,weich=False);loft(b,[[(x*k,y_,z) for x,y_ in((-.24,-.17),(.24,-.17),(.24,.17),(-.24,.17))] for z,k in((1.24,.9),(1.76,.9))],'lack',CR,weich=False)
            with b.at(T(0,-.172,1.51,0,90)):b.dreh([(.150,.0),(.155,.012),(.132,.014)],'chrom',None,24);b.poly([(.145*math.cos(t),.145*math.sin(t),.004) for t in np.linspace(0,6.283,25)[:-1]],'leucht_nacht',srgb('#fff3d2'));b.rohr((0,0,.012),(.05,.10,.012),.005,'lack',RT,4)
            b.dreh([(.05,1.76),(.09,1.79),(.14,1.88),(.15,1.96),(.12,2.06),(.05,2.11),(0,2.12)],'leucht_nacht',srgb('#ffe9b8'),20);b.zug(rund([V(.24,0,1.0),V(.35,0,1.0),V(.37,.05,.3),V(.31,.1,.25),V(.29,.05,1.1)],.08,4),.014,'gummi',GU,6);b.text('GEMISCH',.06,'lack',CR,.006,x=0,y=-.171,z=.95)
        zylkol(b,-.35,-1.6,-.3,.3,2.2)
        # ---- Kollision
        kol(b,-.12,TW,-.72,.30,-.4,7.3);kol(b,TW,TOR[0],-.02,.30,-.4,5.);kol(b,TOR[1],L+.12,-.12,.30,-.4,5.);kol(b,TOR[0],TOR[1],-.05,.30,TOR[2],5.);kol(b,-.0,.22,.3,T_,-1.,5.);kol(b,L-.22,L,.3,T_,-1.,5.);kol(b,0,L,T_-.22,T_,-1.,5.)
        kol(b,TX0,TX1,TY,TY+.65,0,1.07);kol(b,TX1-.65,TX1,TY+.6,TY+1.8,0,1.07);kol(b,.55,6.55,T_-.7,T_-.2,0,1.);kol(b,12.35,15.15,7.75,T_-.3,0,.14);kol(b,15.17,15.25,7.6,T_-.2,0,1.19);kol(b,16.6,20.7,T_-.9,T_-.2,0,1.);kol(b,17.0,19.3,8.4,9.1,0,.58);kol(b,.35,2.4,.35,1.3,0,.9);kol(b,.28,.88,2.0,2.9,0,1.3);kol(b,L-.55,L-.2,.95,5.15,0,2.2)
        # ---- Treffpunkte
        b.spot('haendler',(17.2,-4.6,hz(17.2,-4.6)),(0,1));b.spot('haendler_2',(9.0,-4.4,hz(9.,-4.4)),(1,0));b.spot('haendler_innen',(17.2,3.4,.0),(0,1));b.spot('haendler_probe',(17.2,-5.6,hz(17.2,-5.6)),(1.,0.))
        # ---- Angaben fuer showroom.gd (lokal zum Modell, Godot-Achsen)
        def g3(x,y,z=0.):q=b.M@V(x,y,z,1);return g(q[:3])
        def wink(a):v=b.M[:3,:3]@V(math.cos(math.radians(a)),math.sin(math.radians(a)),0);return round(math.degrees(math.atan2(-v[0],v[1])),2)     # Drehung um Y, damit -Z in Fahrtrichtung zeigt
        E=b.extra;E['platz']=[dict(p=g3(x,y),w=wink(a),g=gr) for x,y,a,gr in PLATZ];E['mehr']=[dict(p=g3(x,y),w=wink(a),g=gr) for x,y,a,gr in MEHR]
        E['draussen']=[dict(p=g3(22.14+i*.78,2.05,hz(22.14+i*.78,2.05)),w=wink(-90-8)) for i in range(6)];E['gebraucht']=[dict(p=g3(13.05,9.15,.14),w=wink(-52)),dict(p=g3(14.35,9.0,.14),w=wink(-52))];E['buehne']=dict(p=g3(17.55,8.78,.585),w=wink(3))
        E['wand']=dict(p=g3(.55,T_-.22-.13,1.02),x=g3(6.55,T_-.22-.13,1.02),h=2.53);E['achse']=dict(o=g3(0,0),x=g3(1,0),y=g3(0,1));E['halle']=dict(m=g3(L/2,T_/2+.1,HD/2),s=[L-.44,HD,T_-.52]);E['tor']=dict(p=g3(17.2,-5.6,hz(17.2,-5.6)));E['schirm']=dict(p=g3(8.85,T_-.22-.146,2.476),s=[2.54,2.54/BD['s_bildschirm'][4]],w=wink(90))
    b.extra['ersetzt']=[];return schreibe(b,'shop')
def podest():
    """Drehteller: flache Stufe mit Lichtring; Ursprung = Bodenmitte. Teil 'gross' fuer den Hauptplatz"""
    for nm,R_,h in(('shop_podest',1.2,.15),('shop_teller',1.48,.26)):
        b=Bau((0,0,0));n=56
        b.dreh([(R_-.05,0),(R_-.05,.045)],'lack_matt',ANT2,n);b.dreh([(R_-.045,.040),(R_-.03,.046),(R_-.03,.062),(R_-.045,.068)],'leucht',srgb('#ffb16a'),n);b.dreh([(R_-.05,.066),(R_,.070),(R_,h-.012),(R_-.012,h)],'lack',srgb('#ece8df'),n);b.dreh([(R_-.012,h),(R_-.075,h)],'metall',(.80,.81,.82),n);b.dreh([(R_-.075,h),(R_-.078,h-.006),(R_-.090,h-.006),(R_-.093,h)],'gummi',GU,n)
        b.dreh([(R_-.093,h),(R_*.62,h),(R_*.60,h+.0005),(0,h+.0005)],'terrazzo' if 0 else 'lack_matt',srgb('#2b2e31'),n);b.dreh([(R_*.80,h+.001),(R_*.785,h+.001)],'markierung',OG,n)
        for i in range(24):
            a=i*math.pi/12
            with b.at(T(0,0,0,math.degrees(a))):b.box(R_-.034,R_-.022,-.004,.004,h-.0005,h+.0015,'lack_matt',ANT2)
        with b.at(None,'kol_concrete'):b.dreh([(R_+.16,0),(R_,h),(0,h)],'k',None,20,eckig=True)
        schreibe(b,nm)
if __name__=='__main__':shop();podest()
