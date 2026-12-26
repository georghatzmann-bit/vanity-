"""Esso-Tankstelle (Vordach, Shop, Glasdach, Zapfsaeulen, Preismast) und tankpool24. Lokal: x quer (Osten), y nach Norden entlang Vordach."""
from wz_teile import *
EB=srgb('#0a3d91');ER=srgb('#e3001b');WE=srgb('#eceef0');GR=srgb('#8c9094');STAHL=srgb('#b8bcc0')
def zapfsaeule(b,x,y,nr):
    """Zapfsaeule, Bedienseiten +-x"""
    with b.at(T(x,y,.17,90)):
        b.box(-.62,.62,-.29,.29,0,.95,'lack',WE,bev=.02);b.box(-.60,.60,-.27,.27,.95,1.78,'lack',srgb('#d7dade'),bev=.02);b.box(-.66,.66,-.31,.31,1.78,2.12,'lack',EB,bev=.03);b.box(-.665,.665,-.315,.315,1.80,1.84,'lack',ER)
        for rz in(0,180):
            with b.at(T(0,0,0,rz)):
                tafel(b,'esso_saeule',-.36,.36,.80,1.75,-.294,'schilder_an');b.box(-.38,.38,-.29,-.265,.78,1.77,'lack',ANT2);tafel(b,'esso_oval',-.27,.27,1.81,2.10,-.314,'schilder_licht')
                for s in(-1,1):
                    for k in range(2):
                        cx=s*(.46+.0*k);cz=.62+k*.42;c=[srgb('#1c1c1c'),srgb('#2f8f46'),srgb('#0f6bb5')][(k+(s>0))%3]
                        b.box(cx-.06,cx+.06,-.36,-.28,cz-.09,cz+.13,'lack',ANT2,bev=.01)
                        if s>0 and k:continue      # diese Pistole ist echt: world/zapfsaeule.gd
                        b.box(cx-.035,cx+.035,-.43,-.35,cz-.04,cz+.16,'kunststoff',c,bev=.012);b.rohr((cx,-.40,cz-.03),(cx,-.36,cz-.17),.012,'metall');
                        zx=s*(.60);b.zug([V(cx,-.38,cz-.14),V(cx+s*.05,-.42,cz-.36),V(cx+s*.12,-.40,.30),V(zx+s*.06,-.28,.22),V(zx+s*.075,-.1,.6),V(zx+s*.06,-.02,1.7)],.014,'gummi',None,6)
                b.box(-.10,.10,-.33,-.29,.55,.72,'lack',ANT2,bev=.006)
    for s in(-1,1):
        with b.at(T(x+s*.05,y+1.0*0,0)):pass
def regal(b,x,y,rz,l,h,r,tief=.42,seiten=2,boeden=5,k0=.12,kuehl=False):
    """Verkaufsregal voller bunter Ware"""
    PAL=[srgb(c) for c in('#c8102e','#ffbc0d','#0a5aa8','#2f8f46','#f1f0ea','#e86a10','#6b2d7a','#161616','#d9b98a','#4bb3d9')]
    with b.at(T(x,y,0,rz)):
        b.box(-l/2,l/2,-.02,.02,0,h,'lack',WE)
        for s in([-1,1] if seiten==2 else [-1]):
            for j in range(boeden):
                z=k0+j*(h-k0-.1)/boeden;b.box(-l/2,l/2,min(0,s*tief),max(0,s*tief),z-.03,z,'metall' if kuehl else 'lack',None if kuehl else WE,ohne='')
                u=-l/2+.04;hz=(h-k0-.1)/boeden
                while u<l/2-.1:
                    w=r.uniform(.10,.34);n=max(1,int(w/.085));c=PAL[r.randrange(10)];hh=hz*r.uniform(.5,.82);fl=kuehl or r.random()<.35
                    for i in range(n):
                        cx=u+(i+.5)*w/n
                        if cx>l/2-.05:break
                        if fl:b.dreh([(.033,0),(.033,hh*.62),(.014,hh*.8),(.014,hh)],'kunststoff',c,7,(cx,s*(tief-.07),z))
                        else:b.box(cx-w/n*.44,cx+w/n*.44,s*(tief-.18),s*(tief-.02),z,z+hh,'kunststoff',c,ohne='z'+('y' if s>0 else 'Y'))
                    u+=w+.02
def platte(b,P,hz,c,o,w,kante=0.):
    """Betonplatten mit dunklen Dehnfugen"""
    belag(b,P,'beton',hz,c,kante=kante);x0,y0,x1,y1=P.bounds;L=[]
    for i in range(1,int((x1-o[0])/w[0])+1):L.append(LineString([(o[0]+i*w[0],y0),(o[0]+i*w[0],y1)]))
    for i in range(1,int((y1-o[1])/w[1])+1):L.append(LineString([(x0,o[1]+i*w[1]),(x1,o[1]+i*w[1])]))
    belag(b,unary_union(L).buffer(.014,cap_style=2).intersection(P.buffer(-.02)),'gummi',hz,srgb('#2b2b2a'),dz=.004)
def esso():
    o=(412.82,57.0,-1188.15);b=Bau(o);M0=frame((0,0,0),(.961,-.2754,0));C={}
    def hz(x,y):
        k=(round(x,3),round(y,3))
        if k not in C:q=M0@V(x,y,0,1);C[k]=float(hoehe(q[0]+o[0],-q[1]+o[2]))-o[1]+.07
        return C[k]
    r=random.Random(3)
    with b.at(M0):
        # Platz
        HOF=Polygon([(-29.,-1.),(-26.5,-6.5),(-17,-7.8),(8.,-8.5),(20.,-9.),(27.,-3.),(24.,14.),(17.8,27.),(13.,39.5),(-6.,41.5),(-24,41.5),(-29.,36.)])
        INS=[sbox(4.35,y-2.6,6.15,y+2.6) for y in(4.6,12.9,21.3,29.6)];LAD=sbox(-24.5,4.2,-10.6,30.);dach=sbox(-1.2,-1.4,11.7,35.8)
        belag(b,HOF.difference(dach).difference(LAD),'asphalt',hz,kante=.4);platte(b,dach.difference(unary_union(INS)),hz,srgb('#9c9b97'),(-1.2,-1.4),(4.3,4.65))
        b.frei(HOF.buffer(1.,join_style=2))
        with b.at(None,'kol_asphalt'):belag(b,HOF,'k',hz,raster=4.,kante=.4)
        hg=lambda x,y:max(hz(x,y)+.12,.0)
        z0=.62                                                              # Shop-Fussboden (57.6)
        hs=lambda x,y:max(hz(x,y)+.03,.52+.0*x) if x<-10.6 else hz(x,y)+.10
        GW=sbox(-12.55,4.2,-10.6,30.);belag(b,GW,'platten',lambda x,y:max(hz(x,y)+.04,z0-.04),srgb('#a9a49b'),kante=.35)
        with b.at(None,'kol_concrete'):belag(b,GW,'k',lambda x,y:max(hz(x,y)+.04,z0-.04),kante=.35)
        bord(b,[(-10.6,30.),(-10.6,4.2)][::-1],lambda x,y:max(hz(x,y)+.04,z0-.04)-.12,.12,.122,c=srgb('#b0ada6'))
        # Vordach
        Z=5.5;b.box(-.0,10.53,0,34.37,Z-.55,Z,'lack',WE,ohne='zZ')
        b.poly([(0,0,Z-.14),(10.53,0,Z-.14),(10.53,34.37,Z-.14),(0,34.37,Z-.14)],'lack_matt',srgb('#dfe3e4'))
        for i in range(12):y=.6+i*3.;b.box(.15,10.38,y-.06,y+.06,Z-.14,Z-.05,'lack',srgb('#c9ced0'))
        for x in(2.6,5.26,7.9):b.box(x-.06,x+.06,.2,34.2,Z-.14,Z-.04,'lack',srgb('#c9ced0'))
        b.poly([(0,34.37,Z-.45),(10.53,34.37,Z-.45),(10.53,0,Z-.45),(0,0,Z-.45)],'trapez_licht',srgb('#e4e7e9'))
        # Blende rundum: weiss, blau, rote Linie
        R_=[(-.12,-.12,Z),(10.65,-.12,Z),(10.65,34.49,Z),(-.12,34.49,Z)]          # Hoehe Z: sonst liegt die blaue Blende auf dem Boden
        b.profil([(0,-.72),(.05,-.72),(.05,.22),(0,.22)],R_,'lack',EB,zu=True);b.profil([(.05,-.70),(.062,-.70),(.062,-.60),(.05,-.60)],R_,'plastik_licht',ER,zu=True);b.profil([(.05,.10),(.062,.10),(.062,.20),(.05,.20)],R_,'leucht_weich',(1,1,1),zu=True)
        with b.at(T(0,0,0)):pass
        for M in(T(5.26,-.18,0),T(10.71,4.5,0,90),T(10.71,29.9,0,90),T(5.26,34.55,0,180),T(-.18,2.6,0,-90)):
            with b.at(M@T(0,0,Z)):
                S_=sbox(-1.34,-.88,1.34,.40).buffer(.04,quad_segs=4);b.platte(S_,.10,'lack',srgb('#b9bdc1'))                    # schlichter Leuchtkasten mit dem Namen
                with b.at(T(0,-.014,0)):b.platte(S_.buffer(-.05),.014,'leucht_weich',srgb('#f4f6f8'),rueck=False)
                b.text('Esso',.66,'plastik_licht',EB,.03,'Inter-Bold',y=-.014,z=-.57,seite='lack')
        # Vier Inseln mit Stuetze, zwei Saeulen je Insel
        nr=0
        for y in(4.6,12.9,21.3,29.6):
            z=min(hz(4.4,y-2.5),hz(6.1,y+2.5),hz(5.2,y))
            with b.at(T(0,0,z)):
                ring=[(5.25+.8*math.cos(t),y+1.8+.8*math.sin(t)) for t in np.linspace(0,np.pi,9)]+[(5.25+.8*math.cos(t),y-1.8+.8*math.sin(t)) for t in np.linspace(np.pi,2*np.pi,9)]
                b.prisma(ring,-.3,.17,'bordstein',srgb('#c9c6bf'),oben='platten');b.prisma([(5.25+(p[0]-5.25)*1.02,y+(p[1]-y)*1.01) for p in ring],.02,.12,'lack',GOLD) if 0 else None
                for s in(-1,1):
                    zapfsaeule(b,5.25,y+s*.0+s*1.15 if 0 else y+s*1.12,nr);nr+=1
                    for sx in(-1,1):
                        with b.at(T(5.25,y+s*1.95,0)):b.box(-.03,.03,-.03,.03,.17,2.5,'lack',ANT)
                    kol(b,4.95,5.55,y+s*1.12-.65,y+s*1.12+.65,0,2.1)
                b.box(5.05,5.45,y-.2,y+.2,.1,Z-.45-z,'lack',EB,bev=.02);b.box(5.04,5.46,y-.21,y+.21,.17,1.1,'lack',WE,bev=.02);kol(b,5.05,5.45,y-.2,y+.2,0,5)
                for s in(-1,1):
                    with b.at(T(5.25,y,3.05,90*s)):tafel(b,f'zahl{int((y-4)//8)*2+(1 if s<0 else 2)}',-.32,.32,0,.64,-.215,'schilder_licht')
                muelleimer(b,5.25,y+2.28,0,.17,ANT,.9,'esso_blau');b.box(5.05,5.45,y-2.42,y-2.15,.17,.42,'kunststoff',srgb('#e6b400'),bev=.03)
                for sy in(-2.62,2.62):b.zug(rund([V(4.75,y+sy,0),V(4.75,y+sy,.75),V(5.75,y+sy,.75),V(5.75,y+sy,0)],.18),.045,'lack',GOLD,10);kol(b,4.7,5.8,y+sy-.06,y+sy+.06,0,.8)
            for x in(2.4,8.1):
                b.box(x-.45,x+.45,y-.9,y+.9,Z-.475,Z-.45,'lack',(1,1,1));b.poly([(x-.4,y+.85,Z-.478),(x+.4,y+.85,Z-.478),(x+.4,y-.85,Z-.478),(x-.4,y-.85,Z-.478)],'leucht_nacht',srgb('#f2f6ff'))
                b.licht((x,y,Z-.7),'#eef3ff',12,5.5,'spot',(x,y,0),66,'dach')
        # Glas-Sheddach zwischen Shop und Vordach
        for x in(-10.3,-.35):b.box(x-.08,x+.08,11.57,26.9,5.0,5.25,'lack',STAHL)
        for y in(11.7,16.7,21.8,26.8):
            b.box(-12.4,0,y-.08,y+.08,5.0,5.2,'lack',STAHL)
            for x in(-10.3,):b.box(x-.07,x+.07,y-.07,y+.07,hg(x,y)-.2,5.05,'lack',STAHL);kol(b,x-.07,x+.07,y-.07,y+.07,0,5)
        for i in range(6):
            y=11.6+i*2.55;P=[(-12.4,y,5.25),(0,y,5.25),(0,y+2.0,5.85),(-12.4,y+2.0,5.85)];b.poly(P,'glas_klar');b.poly([(0,y+2.55,5.25),(-12.4,y+2.55,5.25),(-12.4,y+2.,5.85),(0,y+2.,5.85)],'glas_klar')
            for x in np.linspace(-12.4,0,9):b.zug([V(x,y,5.25),V(x,y+2.,5.85),V(x,y+2.55,5.25)],.03,'lack',STAHL,5)
            b.box(-12.4,0,y-.05,y+.05,5.2,5.3,'lack',STAHL)
        # Shop
        SX0,SX1,SY0,SY1=-24.2,-12.5,4.45,29.7;h=z0+3.98
        def wa(M,L):
            with b.at(M):b.poly([(0,0,-.6),(L,0,-.6),(L,0,h),(0,0,h)],'putz',srgb('#e6e6e2'))
        wa(T(SX0,SY1,0,-90),SY1-SY0);wa(T(SX1,SY1,0,180),SX1-SX0);b.poly([(SX0,SY0,h-.12),(SX1,SY0,h-.12),(SX1,SY1,h-.12),(SX0,SY1,h-.12)],'kies',srgb('#b4b2ac'))
        for M,L in((T(SX0,SY0,0),SX1-SX0),(T(SX1,SY0,0,90),SY1-SY0),(T(SX1,SY1,0,180),SX1-SX0),(T(SX0,SY1,0,-90),SY1-SY0)):
            with b.at(M):b.box(-.1,L+.1,-.28,.25,h-.95,h+.1,'lack',EB,bev=.02);b.box(-.105,L+.105,-.29,.0,h-.93,h-.84,'plastik_licht',ER)
        with b.at(T(SX1,SY0,0,90)):                                  # Front nach Osten; x'=0..25.25
            verglasung(b,1.0,17.2,z0,h-.95,.02,teil=1.35,kaempfer=(z0+2.35,),tuer=(7.75,10.45,z0+2.35));b.poly([(0,0.02,-.6),(1.,.02,-.6),(1.,.02,h),(0,.02,h)],'putz',srgb('#e6e6e2'));b.poly([(17.2,.02,-.6),(25.25,.02,-.6),(25.25,.02,h),(17.2,.02,h)],'putz',srgb('#e6e6e2'));b.poly([(1.,.02,-.6),(17.2,.02,-.6),(17.2,.02,z0),(1.,.02,z0)],'beton')
            for xa in(7.8,9.12):b.box(xa,xa+1.28,.10,.13,z0+2.25,z0+2.33,'lack',EB);b.box(xa,xa+1.28,.10,.13,z0,z0+.1,'lack',EB);b.box(xa,xa+.06,.10,.13,z0,z0+2.3,'lack',EB);b.box(xa+1.22,xa+1.28,.10,.13,z0,z0+2.3,'lack',EB);b.poly([(xa,.115,z0),(xa+1.28,.115,z0),(xa+1.28,.115,z0+2.3),(xa,.115,z0+2.3)],'glas_klar')
            tafel(b,'esso_shop',1.2,6.0,h-.74,h+.0,-.284,'schilder_licht');b.text('Esso Shop',.42,'leucht_weich',(1,1,1),.04,'Inter-Bold',x=9.1,y=-.28,z=h-.62,seite='lack')
            for k,x in enumerate((18.6,20.4,22.2)):b.box(x-.55,x+.55,-.09,.02,z0+.75,z0+2.25,'lack',ANT2,bev=.01);tafel(b,['mcd_plakat1','hd_oel','l_baecker'][k],x-.5,x+.5,z0+.8 if k!=2 else z0+1.4,z0+2.2 if k!=2 else z0+1.56,-.094,'schilder_licht') if k==1 else tafel(b,['aushang','','stadtplan'][k],x-.5,x+.5,z0+1.1,z0+1.9,-.094,'schilder_licht')
            b.box(23.6,24.7,-.04,.02,z0,z0+2.2,'lack',GR,bev=.01)
            # Gasflaschen-Kaefig, Brennholz, Eimer
            with b.at(T(19.6,-.75,z0-.04)):
                for i in range(5):b.dreh([(.0,.05),(.15,.05),(.155,.1),(.155,.5),(.10,.6),(.05,.63),(.05,.70),(0,.70)],'lack',[srgb('#c43a20'),srgb('#7d8389')][i%2],14,(-.72+i*.36,.12,.02));b.dreh([(.0,.05),(.15,.05),(.155,.1),(.155,.5),(.10,.6),(.05,.63),(.05,.70),(0,.70)],'lack',[srgb('#7d8389'),srgb('#c43a20')][i%2],14,(-.72+i*.36,.12,.82))
                for z in(0,.78,1.6):b.box(-.98,.98,-.12,.36,z,z+.03,'metall')
                for i in range(21):b.rohr((-.96+i*.096,-.12,0),(-.96+i*.096,-.12,1.62),.006,'metall',None,4,deckel=False)
                kol(b,-.98,.98,-.12,.36,0,1.6)
            for i in range(2):kuebel(b,6.7+i*4.9,-.7,z0-.04,.5,.55,EB,'buchs',i+4,'lack')
            muelleimer(b,12.6,-.6,0,z0-.04,ANT,1.1,'esso_blau',False);b.box(13.4,14.6,-.75,-.25,z0-.04,z0+.95,'lack',srgb('#c43333'),bev=.03);b.box(13.45,14.55,-.7,-.3,z0+.95,z0+1.0,'glas_klar')
        # Innenraum Shop
        with b.at(None,'innen'):
            f=srgb('#e8e6e0');b.poly([(SX0,SY0,z0),(SX1,SY0,z0),(SX1,SY1,z0),(SX0,SY1,z0)],'fliesen',srgb('#b9b6b0'));b.poly([(SX0,SY1,h-.96),(SX1,SY1,h-.96),(SX1,SY0,h-.96),(SX0,SY0,h-.96)],'lack_matt',f)
            b.poly([(-20.6,SY0+.1,z0),(-20.6,21.6,z0),(-20.6,21.6,h),(-20.6,SY0+.1,h)][::-1],'putz',f);b.poly([(-20.6,21.6,z0),(SX1,21.6,z0),(SX1,21.6,h),(-20.6,21.6,h)],'putz',f);b.poly([(SX1,SY0+.12,z0),(-20.6,SY0+.12,z0),(-20.6,SY0+.12,h),(SX1,SY0+.12,h)],'putz',f)
            for y in(6.4,9.,11.8,14.6,17.4,20.):b.box(-19.6,-13.6,y-.07,y+.07,h-1.0,h-.965,'leucht',srgb('#f4f7ff'))
            for y in(7.2,9.4,17.6):
                with b.at(T(0,0,z0)):regal(b,-16.4,y,0,4.6,1.45,r)
            with b.at(T(0,0,z0)):
                regal(b,-20.35,8.2,90,6.6,2.1,r,.5,1,5,.12,True);b.box(-19.86,-19.80,4.9,11.5,0,2.2,'glas_klar');b.box(-20.55,-19.8,4.85,11.55,2.2,2.55,'leucht',srgb('#dff1ff'));regal(b,-16.5,21.3,0,6.,2.0,r,.42,1,5)
                b.box(-19.0,-14.4,13.1,13.8,0,1.05,'holz_glatt',srgb('#c7a06b'));b.box(-19.05,-14.35,13.02,13.85,1.05,1.10,'granit',srgb('#3a3c40'),bev=.01);b.box(-19,-14.4,13.08,13.1,.4,.5,'plastik_licht',ER)
                for x in(-17.8,-15.6):b.box(x-.2,x+.2,13.35,13.4,1.15,1.45,'lack',ANT2,bev=.01);b.box(x-.16,x+.16,13.345,13.35,1.18,1.42,'leucht',srgb('#6fb0e8'))
                regal(b,-16.7,15.9,0,4.6,2.2,r,.38,1,6,.9);b.box(-19.6,-19.1,13.0,14.6,0,.95,'lack',ANT2);b.box(-19.55,-19.15,13.1,13.6,.95,1.5,'metall');b.box(-19.55,-19.15,13.8,14.4,.95,1.6,'lack',ANT2,bev=.02)
        for y in(7.,12.5,18.):b.licht((-16.2,y,z0+2.6),'#f3f4ff',8.,1.4,name='innen',tag=.7)
        kol(b,SX0,SX1,SY0,SY1,-.6,h);kol(b,0,10.53,0,34.37,Z-.7,Z)
        # Preismast an der Strasse (sichtbar aus beiden Fahrtrichtungen)
        x,y=-27.4,-7.2;z=hz(x,y)-.05
        with b.at(T(x,y,z)):
            b.cbox(0,0,-.4,1.2,2.4,.55,'beton',bev=.03)
            for s in(-1,1):b.box(-.12,.12,s*.95-.1,s*.95+.1,.1,6.7,'lack',STAHL,bev=.02)
            b.box(-.2,.2,-1.15,1.15,1.6,7.4,'lack',EB,bev=.04)
            for rz in(90,-90):
                with b.at(T(0,0,0,rz)):
                    tafel(b,'esso_preise',-1.05,1.05,1.7,4.97,-.206,'schilder_an');tafel(b,'esso_oval',-1.02,1.02,5.85,6.98,-.206,'schilder_licht');tafel(b,'esso_shop',-1.04,1.04,5.1,5.45,-.206,'schilder_licht')
            zylkol(b,0,0,0,1.1,7);b.licht((-1.6,0,4.5),'#dfe8ff',7,1.,name='mast');b.licht((1.6,0,4.5),'#dfe8ff',7,1.,name='mast')
        # Luft und Wasser, Staubsauger
        for x,y in((13.4,36.2),(15.2,31.8)):
            z=hz(x,y)
            with b.at(T(x,y,z,-70)):b.cbox(0,0,0,1.6,.9,.12,'bordstein');b.box(-.3,.3,-.22,.22,.12,1.55,'lack',EB,bev=.03);tafel(b,'esso_luft',-.27,.27,1.15,1.386,-.224);b.box(-.15,.15,-.23,-.22,.7,1.0,'lack',ANT2);b.zug([V(.32,0,1.2),V(.55,-.1,.9),V(.5,-.15,.4),V(.3,-.2,.3),V(.36,-.1,.9)],.014,'gummi',None,6);kol(b,-.35,.35,-.25,.25,0,1.6)
        with b.at(T(-13.3,33.2,hz(-13.3,33.2),20)):b.box(-1.1,1.1,-.05,.05,.9,1.4,'lack',EB);tafel(b,'esso_waesche',-1.05,1.05,.91,1.39,-.054,'schilder_licht');b.box(-.9,-.8,-.04,.04,0,.9,'lack',STAHL);b.box(.8,.9,-.04,.04,0,.9,'lack',STAHL)
        # Markierungen
        with b.at(None,'nah'):
            for y in(-3.4,):
                for x in(1.9,8.6):pfeil(b,x,y,90,hz,2.8)
            for i in range(6):linie(b,[(-9.6+0*i,5.2+i*2.4),(-4.8,5.2+i*2.4)],.1,hz) if i<3 else None
            r2=random.Random(8);h2=lambda x,y:hz(x,y)
            hecke(b,[(-22.,-8.6),(12.,-9.6)],.9,.72,h2,'laub',.9,9,.24)
            for x,y in((-12.,-8.9),(17.,-8.2)):lampe(b,x,y,hz(x,y),6.5,180,1,name='platz',e=14.,r=19.)
        b.spot('tankstelle',(2.0,8.8,hz(2.0,8.8)),(0,1));b.spot('tankstelle_2',(8.6,8.8,hz(8.6,8.8)),(0,1))
    b.extra['sonde']=None;q=M0@V(-16.4,13.,z0+1.7,1);b.extra['sonde']=[round(q[0],2),round(q[2],2),round(-q[1],2),8.4,3.6,17.6,round(-math.atan2(.2754,.961),4)]
    return schreibe(b,'3616')
def tankpool():
    o=(564.27,57.47,-1442.98);b=Bau(o);M0=frame((0,0,0),(.786,.6186,0));C={};GN=srgb('#1d7a3c')
    def hz(x,y):q=M0@V(x,y,0,1);x_,z_=q[0]+o[0],-q[1]+o[2];return float(hoehe(x_,z_))-o[1]+.14+beule(x_,z_,[(572.6,-1452.4,4.,.24),(568.,-1448.,3.5,.08)])
    with b.at(M0):
        HOF=sbox(-6.5,-6.2,15.,7.);INS=sbox(-1.6,-.95,9.8,.95);platte(b,HOF.difference(INS),hz,srgb('#98978f'),(-6.5,-6.2),(4.3,4.4),.4)
        b.frei(HOF.buffer(.6,join_style=2))
        with b.at(None,'kol_concrete'):belag(b,HOF,'k',hz,raster=4.,kante=.4)
        ring=[(9.+.9*math.cos(t),.9*math.sin(t)) for t in np.linspace(-np.pi/2,np.pi/2,9)]+[(-.8+.9*math.cos(t),.9*math.sin(t)) for t in np.linspace(np.pi/2,1.5*np.pi,9)];z=max(hz(4,0),hz(-1,0),hz(9,0));b.prisma(ring,-.6,z+.17,'bordstein',srgb('#bdbab3'),oben='platten');b.prisma([(x*1.004,y*1.02) for x,y in ring],z-.02,z+.10,'lack',GOLD);kol(b,-1.5,9.7,-.9,.9,-.5,z+.17)
        with b.at(T(0,0,z+.15)):
            for x in(.6,4.1,7.6):b.box(x-.1,x+.1,-.1,.1,0,4.75,'lack',WE,bev=.02);kol(b,x-.1,x+.1,-.1,.1,0,4.7)
            b.box(-.8,9.,-2.4,2.4,4.75,5.2,'lack',WE,bev=.04);b.box(-.82,9.02,-2.42,2.42,4.80,5.05,'lack',GN,bev=.02)
            for rz,x0 in((0,4.1),(180,4.1)):
                with b.at(T(x0,0,0,rz)):b.text('tankpool24',.20,'leucht_weich',(1,1,1),.02,'Inter-Bold',y=-2.42,z=4.83,seite='lack')
            for x in(2.2,6.):b.poly([(x-.6,.3,4.747),(x+.6,.3,4.747),(x+.6,-.3,4.747),(x-.6,-.3,4.747)],'leucht_nacht',srgb('#f2f6ff'));b.licht((x,0,4.6),'#eef3ff',12,5.,'spot',(x,0,0),70,'dach')
            for x in(2.3,5.8):
                with b.at(T(x,0,0)):
                    b.box(-.5,.5,-.32,.32,0,1.95,'lack',WE,bev=.03);b.box(-.51,.51,-.33,.33,1.62,1.95,'lack',GN,bev=.02);kol(b,-.5,.5,-.32,.32,0,2)
                    for rz in(0,180):
                        with b.at(T(0,0,0,rz)):tafel(b,'esso_saeule',-.24,.24,.92,1.57,-.325,'schilder_an');b.box(-.24,.24,-.330,-.32,1.484,1.574,'lack',GN);tafel(b,'tp_logo',-.235,.235,1.485,1.573,-.332,'schilder_an');b.box(.32,.44,-.42,-.31,.75,1.0,'kunststoff',ANT2,bev=.01);b.zug([V(.38,-.4,.8),V(.45,-.5,.5),V(.55,-.4,.2),V(.6,-.2,.5),V(.55,-.1,1.6)],.02,'gummi',None,7)
            with b.at(T(-.6,0,0,-90)):b.box(-.4,.4,-.3,.3,0,1.9,'lack',GN,bev=.03);b.box(-.3,.3,-.31,-.30,1.0,1.65,'lack',ANT2);tafel(b,'tp_lkw',-.26,.26,1.38,1.519,-.314,'schilder_an');b.box(-.17,.17,-.316,-.30,1.16,1.34,'leucht',srgb('#cfe6d8'));b.box(-.12,.12,-.33,-.30,.95,1.12,'metall');kol(b,-.4,.4,-.3,.3,0,1.9)
            for x in(-1.35,9.55):
                for y in(-.5,.5):poller(b,x,y,0,1.,.08)
        x,y=-4.6,-7.4;zz=hz(x,y)
        with b.at(T(x,y,zz-.1)):
            b.box(-.09,.09,-1.1,-.9,0,8.2,'lack',WE);b.box(-.09,.09,.9,1.1,0,8.2,'lack',WE);b.box(-.16,.16,-1.3,1.3,4.2,8.4,'lack',WE,bev=.03);zylkol(b,0,-1.,0,.2,6);zylkol(b,0,1.,0,.2,6)
            for rz in(90,-90):
                with b.at(T(0,0,0,rz)):tafel(b,'tp_logo',-1.25,1.25,7.75,8.22,-.164,'schilder_licht');tafel(b,'tp_preise',-1.0,1.0,4.4,7.5,-.164,'schilder_an')
            b.licht((-1.5,0,6),'#dfffe8',7,.8,name='mast')
        b.spot('tankpool',(2.3,-2.6,hz(2.3,-2.6)),(1,0))
    return schreibe(b,'3679')
if __name__=='__main__':esso();tankpool()
