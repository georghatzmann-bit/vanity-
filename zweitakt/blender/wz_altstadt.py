"""Altstadt: Schleglerschloss, Graevenitz'sches Schloss (Rathaus), Stadtkirche, Zehntscheune, Backhaeuser, Friedhoftuermle."""
from wz_alt import *
def schlegler():
    o=(-102.73,34.42,848.78);b=Bau(o);r=random.Random(3);SO=np.array([4.4,-9.6]);NO=np.array([11.4,11.]);NW=np.array([-2.1,15.5]);SW=np.array([-9.4,-4.9]);Q=srgb('#a2685a');OCK=srgb('#cab18d')
    ZF=16.7;ZO=20.35
    g2=lambda u,z,w=1.0,h=1.55,n=2:dict(u=u,z=z,w=w,h=h,art='gotik',n=n)
    sl=lambda u,z,h=1.2:dict(u=u,z=z,w=.26,h=h,art='gotik',n=1,band=.2)
    ost=[sl(5.1,2.2),g2(15.3,2.4,1.05,1.0),g2(3.4,6.,1.5,1.7,3),g2(5.75,6.,1.5,1.7,3),dict(u=10.2,z=6.1,w=.72,h=1.8,form='b',art='gotik',n=1),g2(13.4,6.,1.55,1.7,3),g2(4.5,10.2,1.05,1.8),sl(8.7,10.4,1.3),g2(11.6,10.2,1.6,1.8,3),g2(17.2,10.2,1.05,1.8),g2(7.7,14.1,1.05,1.6),g2(15.2,14.1,1.05,1.6),dict(u=10.3,z=-.02,w=1.85,h=5.5,form='k',st=.12)]
    sued=[g2(3.,2.4,.42,1.05,1),g2(7.3,2.4,.42,1.05,1),g2(11.6,2.4,.42,1.05,1)]+[g2(u,z,1.05,1.65) for u in(4.2,10.3) for z in(6.,10.2,13.9)]
    west=[g2(u,z,1.05,1.65) for u in(4.,10.6,17.2) for z in(6.,10.2,13.9)]+[sl(7.3,2.4),sl(14.2,2.4)]
    nord=[g2(u,z,1.05,1.65) for u in(4.3,10.4) for z in(6.,10.2,13.9)]+[sl(7.3,2.6)]
    U=dict(o=(SO,NO,ost),n=(NO,NW,nord),w=(NW,SW,west),s=(SW,SO,sued))
    for k,(A,B,F) in U.items():
        L=fassade(b,A,B,-2.5,ZF,'bruchstein',F,r,None,.38,'sandstein',Q);d=(B-A)/L
        with b.at(frame((*A,0),(*d,0))):
            # Rundbogenfries und Gesims
            n=round(L/.62);w=L/n;P=sbox(-.0,ZF-.50,L,ZF+.02)
            for i in range(n):P=P.difference(Point((i+.5)*w,ZF-.42).buffer(w*.36,8)).difference(sbox((i+.5)*w-w*.36,ZF-.6,(i+.5)*w+w*.36,ZF-.42))
            for i in range(n):P=P.union(sbox(0,0,.0,.0))
            with b.at(T(0,-.13,0)):b.platte(P.intersection(sbox(0,ZF-.6,L,ZF-.02)),.14,'sandstein',srgb('#b08573'),rueck=False)
            b.box(-.0,L,-.055,.0,ZF-.44,ZF,'putz_alt',OCK,ohne='YZ')
            # ausgekragtes Putzband mit Klapplaeden
            us=(2.1,6.1,10.1,14.,18.1) if k in'ow' else (2.9,7.3,11.7);FL=[dict(u=u,z=18.1,w=.86,h=1.55,art='laden') for u in us]
            with b.at(T(0,-.13,0)):
                b.wand([(-.13,ZF-.02),(L+.13,ZF-.02),(L+.13,ZO),(-.13,ZO)],[ring(f) for f in FL],'putz_alt',.12,'putz_alt',OCK)
                for f in FL:laden(b,f,r,.12)
        eckquader(b,A,B-A,{'o':SW-SO,'n':SO-NO,'w':NO-NW,'s':NW-SW}[k],-1.2,ZF-.5,r,Q,.42,.78,.42,.03)
    with b.at(frame((*SO,0),(*(NO-SO),0))):                          # Ostseite: Portal, Erker, Wappen
        with b.at(T(0,.38,0)):
            b.wand([(9.2,-.6),(11.4,-.6),(11.4,5.6),(9.2,5.6)],[ring(dict(u=10.3,z=0,w=1.55,h=2.5,form='b'))],'bruchstein',.35,'sandstein',None,Q);tuer(b,dict(u=10.3,z=0,w=1.55,h=2.5,form='b'),r,.35,srgb('#5b3b22'),8,Q,.22)
            for i in range(7):b.box(9.52+i*.26-.035,9.52+i*.26+.035,-.20,-.12,2.72,5.1,'holz_alt',srgb('#6a4a30'))       # Fallgitter
            for zz in(3.,3.6,4.2,4.8):b.box(9.42,11.18,-.165,-.10,zz-.035,zz+.035,'holz_alt',srgb('#6a4a30'))
        rahmen(b,ring(dict(u=10.3,z=-.02,w=1.85,h=5.5,form='k',st=.12)),.30,-.06,.12,'sandstein',Q,False)
        for u,n in((8.35,'wappen0'),(12.2,'wappen1')):b.box(u-.56,u+.56,-.10,.05,2.86,4.32,'sandstein',Q,bev=.03);tafel(b,n,u-.5,u+.5,2.93,4.22,-.104)
        for k in range(3):b.box(9.3-.25*k,11.3+.25*k,-.5-.32*k,.4 if k==0 else -.5-.32*(k-1),-.5,-.02-.15*k,'sandstein',srgb('#9b7f70'),bev=.015)
        # Erker (dreiseitig) auf Konsole
        E_=[(2.95,0),(2.55,-.85),(1.45,-.85),(1.05,0)]
        for a,e in zip(E_[:-1],E_[1:]):
            A2,B2=np.array(e,float),np.array(a,float);L=np.hypot(*(B2-A2));fassade(b,A2,B2,13.4,16.,'sandstein',[dict(u=L/2,z=14.2,w=min(.5,L-.42),h=1.15,art='gotik',n=1,band=.08)],r,Q,.12)
            b.poly([(*A2,16.),(*B2,16.),(2.,0,16.75)],'biber')
            for (z0,k0),(z1,k1) in zip(((13.4,1.),(13.1,.86),(12.8,.6),(12.5,.3)),((13.1,.86),(12.8,.6),(12.5,.3),(12.3,.05))):f=lambda p,k,z:(2.+(p[0]-2.)*k,p[1]*k,z);b.poly([f(A2,k1,z1),f(B2,k1,z1),f(B2,k0,z0),f(A2,k0,z0)],'sandstein',Q)
        for u in(7.6,13.):                                              # Wandlaternen
            b.zug(rund([V(u,0,3.1),V(u,-.45,3.2),V(u,-.45,3.0)],.15),.018,'lack',EI,6);b.dreh([(.02,-.42),(.09,-.40),(.13,-.12),(.15,-.10),(.04,0),(0,.03)],'lack',EI,6,(u,-.45,3.0),eckig=True);b.dreh([(.085,-.38),(.12,-.13)],'leucht_nacht',srgb('#ffc98a'),6,(u,-.45,3.001),eckig=True);b.licht((u,-.6,2.75),'#ffbf7a',9,1.8,name='laterne')
        with b.at(T(5.,-3.2,b.boden((5.,-3.2)),12)):
            for s in(-.55,.55):b.box(s-.03,s+.03,-.03,.03,0,1.6,'lack',EI)
            b.box(-.62,.62,-.035,.035,.92,1.62,'lack',EI,bev=.01);tafel(b,'tafel_schloss',-.58,.58,.95,1.59,-.04)
        b.licht((3.,-5.5,.4),'#ffc685',18,4.5,'spot',(6.,0,9.),55,'strahler');b.licht((16.5,-5.5,.4),'#ffc685',18,4.5,'spot',(14.,0,9.),55,'strahler')
    # Strebepfeiler an der SW-Ecke
    for P,d in((SW,unit((-1,-.4))),(SW+unit(NW-SW)*7.,unit((-1.,.36))*-1*-1)):
        n=V(-d[1],d[0]);
        with b.at(frame((*P,0),(*d,0))):
            q=[(-.4,-2.5),(2.3,-2.5),(2.3,3.2),(1.35,5.4),(1.35,6.3),(-.4,8.2)]
            for s,fl in((-.62,False),(.62,True)):b.poly([(x,s,z) for x,z in q][::-1 if fl else 1],'bruchstein')
            for (x0,z0),(x1,z1) in zip(q[1:],q[2:]):b.poly([(x0,-.66,z0),(x0,.66,z0),(x1,.66,z1),(x1,-.66,z1)],'sandstein' if z1>3.5 else 'bruchstein',Q if z1>3.5 else None)
            kol(b,0,2.3,-.62,.62,-2,6)
    # Dach: Achsen laengs (Sued->Nord) und quer
    ex=unit(NO-SO);ey=unit(SW-SO);L=np.linalg.norm(NO-SO);W=np.linalg.norm(SW-SO);M=frame((*SO,0),(*ex,0))
    with b.at(M):                                                       # x: Sued->Nord, y: Ost->West (nach innen)
        u=.62;zw=20.4;R_=29.4;s=(R_-zw)/(W/2);e=zw-u*s;hs=5.6;x1=L-5.;zk=23.2;yk=(zk-zw)/s;o_=.28;sl2=(R_-zk)/(5.);
        xe=L+o_;zk2=zk-o_*sl2;yk2=(zk2-zw)/s;xs=-u;S_=hs
        S1=[(xs,-u,e),(xe,-u,e),(xe,yk2,zk2),(x1,W/2,R_),(S_,W/2,R_)];S2=[(xe,W+u,e),(xs,W+u,e),(S_,W/2,R_),(x1,W/2,R_),(xe,W-yk2,zk2)]
        H=[(xs,W+u,e),(xs,-u,e),(S_,W/2,R_)];K=[(xe,yk2,zk2),(xe,W-yk2,zk2),(x1,W/2,R_)];dach(b,[S1,S2,H,K],.16)
        saum(b,[(xs,-u,e),(xe,-u,e)],.2);saum(b,[(xe,W+u,e),(xs,W+u,e),(xs,-u,e)],.2);saum(b,[(xe,-u,e),(xe,yk2,zk2),(xe,W-yk2,zk2),(xe,W+u,e)],.2)
        b.poly([(-.13,-.13,ZO),(L+.13,-.13,ZO),(L+.13,W+.13,ZO),(-.13,W+.13,ZO)][::-1],'holz_alt',srgb('#3a2a1e'))
        for a,q in(((xs,-u,e),(S_,W/2,R_)),((xs,W+u,e),(S_,W/2,R_)),((S_,W/2,R_),(x1,W/2,R_)),((x1,W/2,R_),(xe,yk2,zk2)),((x1,W/2,R_),(xe,W-yk2,zk2))):first(b,q if a[2]>q[2] else a,a if a[2]>q[2] else q,.14)
        with b.at(frame((L+.13,-.13,0),(0,1,0))):                       # Nordgiebel unter dem Krueppelwalm
            WW=W+.26;F=[dict(u=WW/2-1.5,z=21.3,w=.8,h=1.2,art='laden'),dict(u=WW/2+1.5,z=21.3,w=.8,h=1.2,art='laden')]
            b.wand([(0,ZO),(WW,ZO),(WW-yk-.12,zk),(yk+.12,zk)],[ring(f) for f in F],'putz_alt',.12,'putz_alt',OCK)
            for f in F:laden(b,f,r,.12)
        for x,y in((12.,W/2+1.),):kamin(b,x,y,26.5,30.6)
        rinne(b,(L+.1,-u-.07,e+.02)[:3],(-u,-u-.07,e+.02),fall=((.02,.2,.52),)) if 0 else rinne(b,(-u,-u-.07,e-.02),(L+.1,-u-.07,e-.02),fall=((.985,.0,.62),))
    with b.at(None,'kol'):b.prisma([SO,NO,NW,SW],-2.5,20.4,'k')
    weltspot(b,'schloss',-88.,846.,(-.3,-.95));return schreibe(b,'994')
def graevenitz():
    # Farben nach Foto: cremeweiss, breite rosa Sandsteinrahmen, Portal beige, Tuer graugruen
    o=(-89.68,34.82,814.67);b=Bau(o);r=random.Random(8);B=np.array([.4,-21.4]);A=np.array([9.5,6.5]);E=np.array([8.7,16.2]);D=np.array([-4.2,15.4]);C=np.array([-14.5,-16.6]);PU=srgb('#f0ece1');Q=srgb('#bd8474');RO=srgb('#c48c7d');PO=srgb('#cdc2ac');ZT=9.8
    S=[(B,A,'o'),(A,E,'n1'),(E,D,'n'),(D,C,'w'),(C,B,'s')]
    for A_,B_,k in S:
        L=float(np.hypot(*(B_-A_)));n={'o':9,'n1':3,'n':4,'w':10,'s':5}[k];d=(L-4.5)/(n-1);F=[]
        for i in range(n):
            u=2.25+i*d;po=k=='o' and i==4
            F.append(dict(u=u,z=6.1,w=1.22,h=2.15,art='barock',cs=RO))
            if not po:F.append(dict(u=u,z=2.25,w=1.22,h=2.2,art='barock',cs=RO));
            if not po and not(k=='o' and i==1):F.append(dict(u=u,z=.35,w=.75,h=.5,art='gotik',n=1,cs=RO,band=.10))
        if k=='o':F+=[dict(u=2.25+4*d,z=1.55,w=1.5,h=3.05,form='b'),dict(u=2.25+d,z=-.1,w=1.05,h=1.75,form='k')]
        if k=='w':F=[f for f in F if not(abs(f['u']-(2.25+4*d))<.1 and f['z']<3)]+[dict(u=2.25+4*d,z=0,w=1.3,h=2.4,art='tuer',form='k',c=srgb('#2f5a45'),cs=RO,mat='lack')]
        fassade(b,A_,B_,-1.5,ZT,'putz',F,r,PU,.22,'putz',PU)
        with b.at(frame((*A_,0),(*(B_-A_),0))):
            b.box(-.05,L+.05,-.05,.02,.83,.95,'sandstein',Q,ohne='Y') if k!='o' else None
            b.box(-.10,L+.10,-.10,.02,5.18,5.36,'sandstein',RO,bev=.02) if 0 else None
            for j,(v,z0,z1) in enumerate(((.10,9.35,9.5),(.18,9.5,9.66),(.28,9.66,9.84))):b.box(-v,L+v,-v,.02,z0,z1,'sandstein',srgb('#a9695b'),ohne='Y')
        i=[q[2] for q in S].index(k);P0=S[i-1][0];eckquader(b,A_,B_-A_,P0-A_,.95 if k!='n1' else -1.,9.35,r,Q,.38,.72,.42,.035)
        eckquader(b,A_,B_-A_,P0-A_,-1.2,.95,r,Q,.42,.8,.5,.07) if k!='n1' else None
    with b.at(frame((*B,0),(*(A-B),0))):                                # Ostfront
        L=float(np.hypot(*(A-B)));d=(L-4.5)/8;u=2.25+4*d
        for a,e in((0,2.25+d-.75),(2.25+d+.75,u-3.6),(u+3.6,L)):b.box(a,e,-.05,.02,.83,.95,'sandstein',Q,ohne='Y')
        # Kellertuer
        f=dict(u=2.25+d,z=-.1,w=1.05,h=1.75,form='k');rahmen(b,ring(f),.2,-.08,.12,'sandstein',RO,False);tuer(b,f,r,.2,srgb('#2f5a45'),6,RO,0,'lack')
        # Portal
        f=dict(u=u,z=1.55,w=1.5,h=3.05,form='b');R_=ring(f);rahmen(b,R_,.20,-.16,.2,'sandstein',PO,False);y=.14
        for s in(-1,1):
            x=u+s*1.18;b.box(x-.2,x+.2,-.30,.02,1.55,1.95,'sandstein',PO,bev=.02);b.box(x-.15,x+.15,-.24,.02,1.95,4.55,'sandstein',PO,bev=.03);b.box(x-.22,x+.22,-.32,.02,4.55,4.80,'sandstein',PO,bev=.03);b.box(x-.10,x+.10,-.262,-.2,2.15,4.35,'sandstein',srgb('#d8cfbb'),bev=.02)
        b.box(u-1.55,u+1.55,-.38,.02,4.80,5.02,'sandstein',PO,bev=.03);b.box(u-1.42,u+1.42,-.28,.02,5.02,5.14,'sandstein',PO);b.box(u-.16,u+.16,-.36,-.1,4.42,4.85,'sandstein',PO,bev=.03)
        for i in range(11):x=u-1.25+i*.25;b.dreh([(.05,0),(.05,.04),(.025,.07),(.06,.20),(.03,.36),(.05,.40),(.05,.44)],'sandstein',PO,10,(x,-.2,5.14))
        for s in(-1,1):b.box(u+s*1.42-.12,u+s*1.42+.12,-.32,-.08,5.14,5.68,'sandstein',PO,bev=.02);b.dreh([(.07,0),(.13,.10),(.13,.18),(.05,.28),(0,.30)],'sandstein',PO,12,(u+s*1.42,-.2,5.68))
        b.box(u-1.45,u+1.45,-.32,-.08,5.56,5.68,'sandstein',PO,bev=.02)
        for s in(-1,1):
            a,e=(u-.74,u-.02) if s<0 else (u+.02,u+.74);b.box(a,e,y,y+.06,1.6,3.75,'lack',srgb('#5f8b79'),bev=.01)
            for z0,z1 in((1.75,2.35),(2.5,3.6)):b.box(a+.12,e-.12,y-.03,y,z0,z1,'lack',srgb('#6f9b88'),bev=.02)
        b.dreh([(.0,-.0)],'gold') if 0 else None;b.rohr((u+.10,y-.08,2.6),(u+.10,y,2.6),.025,'gold');b.poly([(p[0],y+.05,p[1]) for p in R_ if p[1]>3.75]+[(u-.75,y+.05,3.8),(u+.75,y+.05,3.8)][::1],'glas_fern',(.6,.6,.6)) if 0 else None
        q=[(u+.74*math.cos(t),y+.05,3.83+.74*math.sin(t)) for t in np.linspace(0,math.pi,13)];b.poly([(u+.74,y+.05,3.76)]+q+[(u-.74,y+.05,3.76)],'fenster',(.9,.4,.2),uv=[(p[0]-u+.8,p[2]-3.76) for p in [(u+.74,0,3.76)]+q+[(u-.74,0,3.76)]])
        for i in range(7):t=math.pi*(i+.5)/7;b.rohr((u,y,3.86),(u+.72*math.cos(t),y,3.86+.70*math.sin(t)),.013,'lack_matt',EI,5)
        for rr in(.28,.5):b.zug([V(u+rr*math.cos(t),y-.01,3.85+rr*math.sin(t)) for t in np.linspace(0,math.pi,12)],.013,'lack_matt',EI,5)
        # Doppeltreppe mit Podest
        g_=min(b.boden((u+dx,-6.5)) for dx in(-5,0,5));Y0,Y1=-1.75,-.06;n=10;h=(1.53-g_)/n;tr=.30;ST=srgb('#a8705f')
        b.box(u-1.15,u+1.15,Y0,.02,g_-.6,1.53,'sandstein',ST,ohne='z');b.box(u-1.2,u+1.2,Y0-.05,.02,1.45,1.54,'sandstein',RO,bev=.015)
        for s in(-1,1):
            for i in range(n-1):
                x0=u+s*(1.15+i*tr);x1=x0+s*(tr+.03);zt=1.53-(i+1)*h;b.box(min(x0,x1),max(x0,x1),Y0+.2,.02,g_-.6,zt,'sandstein',[v*r.uniform(.9,1.1) for v in ST],bev=.0)
            xe=u+s*(1.15+(n-1)*tr);P=[(u+s*1.15,g_-.6),(xe,g_-.6),(xe,g_+.25),(u+s*1.15,1.53+.12)];P=P if s>0 else P[::-1]
            with b.at(T(0,Y0,0)):b.platte(P,.2,'sandstein',RO)
            b.zug([V(u+s*1.15,Y0+.1,2.52),V(xe,Y0+.1,g_+1.12)],.022,'lack_matt',EI,7);b.zug([V(u+s*1.15,Y0+.1,1.85),V(xe,Y0+.1,g_+.45)],.012,'lack_matt',EI,5)
            for i in range(11):k=i/10;x=u+s*1.15+(xe-u-s*1.15)*k;zu=1.65+(g_+.25-1.65)*k;zo=2.52+(g_+1.12-2.52)*k;b.rohr((x,Y0+.1,zu),(x,Y0+.1,zo),.011,'lack_matt',EI,5,deckel=False)
            for k in range(3):
                x=u+s*(1.5+k*.85)
        for i in range(12):x=u-1.13+i*.2055;b.rohr((x,Y0+.05,1.54),(x,Y0+.05,2.5),.011,'lack_matt',EI,5,deckel=False)
        b.zug([V(u-1.15,Y0+.05,2.52),V(u+1.15,Y0+.05,2.52)],.022,'lack_matt',EI,7);b.zug([V(u-1.15,Y0+.05,1.62),V(u+1.15,Y0+.05,1.62)],.012,'lack_matt',EI,5)
        with b.at(None,'nah'):
            for i in range(3):                                          # Blumenkaesten am Gelaender
                x=u-.78+i*.78;b.box(x-.34,x+.34,Y0-.22,Y0+.0,2.18,2.38,'lack_matt',srgb('#4a3524'),bev=.01)
                for _ in range(16):karte(b,(x+r.uniform(-.32,.32),Y0-.12+r.uniform(-.1,.08),2.42+r.uniform(-.06,.14)),(r.uniform(-.4,.4),-1,r.uniform(.2,.9)),r.uniform(.24,.34),'bluete',r)
        kol(b,u-4.2,u+4.2,Y0,0,-1,.6);kol(b,u-1.2,u+1.2,Y0,0,-1,1.54)
        x=2.25+2*d+.0;b.box(x-.95,x+.95,-.10,-.0,.98,2.12,'lack',EI,bev=.01) if 0 else None
        with b.at(T(L-3.6,-2.6,b.boden((L-3.6,-2.6)),-8)):
            for s in(-.85,.85):b.box(s-.04,s+.04,-.04,.04,0,2.1,'lack',EI)
            b.box(-.95,.95,-.06,.06,.85,2.05,'lack',EI,bev=.015);tafel(b,'aushang',-.88,.88,.9,2.0,-.064);b.box(-1.05,1.05,-.2,.2,2.05,2.12,'lack',EI,bev=.01)
        b.text('RATHAUS',.30,'gold',None,.03,'Liberation Serif-Bold',x=u,y=-.28,z=5.22) if 0 else None
        for s in(-1,1):b.zug(rund([V(u+s*2.1,0,3.7),V(u+s*2.1,-.4,3.8),V(u+s*2.1,-.4,3.6)],.12),.016,'lack',EI,6);b.dreh([(.02,-.42),(.09,-.40),(.13,-.12),(.15,-.10),(.04,0),(0,.03)],'lack',EI,6,(u+s*2.1,-.4,3.6),eckig=True);b.dreh([(.085,-.38),(.12,-.13)],'leucht_nacht',srgb('#ffc98a'),6,(u+s*2.1,-.4,3.601),eckig=True);b.licht((u+s*2.1,-.65,3.3),'#ffbf7a',9,1.6,name='laterne')
        for x in(5.,24.):b.licht((x,-6.,.4),'#ffd29a',18,4.,'spot',(x+(2 if x<9 else -2),0,7.),58,'strahler')
        # Fahnen am Portal
        for s,n in((-1,'weiss'),(1,'weiss')):pass
    # Mansarddach
    P=Polygon([B,A,E,D,C]);ue=np.array(P.buffer(.34,join_style=2,mitre_limit=4).exterior.coords)[:-1];ue=ue if Polygon(ue).exterior.is_ccw else ue[::-1]
    def naechst(R_,K):return [min(R_,key=lambda q:np.hypot(*(np.array(q)-k))) for k in K]
    K=[B,A,E,D,C];U0=naechst(ue,K);I=np.array(P.buffer(-1.05,join_style=2,mitre_limit=4).exterior.coords)[:-1];I0=naechst(I,K);UK=np.array(P.buffer(-.80,join_style=2,mitre_limit=4).exterior.coords)[:-1];UK0=naechst(UK,K);z0,z1=9.72,13.6
    for i in range(5):
        j=(i+1)%5;dach(b,[[(*U0[i],z0),(*U0[j],z0),(*I0[j],z1),(*I0[i],z1)]],.1);saum(b,[(*U0[i],z0+.02),(*U0[j],z0+.02)],.18);first(b,(*U0[i],z0),(*I0[i],z1),.11)
        rinne(b,(*U0[i],z0),(*U0[j],z0),fall=((.02,.0,.30),) if i in(0,3) else ())
        saum(b,[(*UK0[i],z1+.10),(*UK0[j],z1+.10)],.18)
    Bi,Ai,Ei,Di,Ci=[np.array(q) for q in UK0];zf=19.4;m=lambda a,c:(a+c)/2;s0=m(Bi,Ci);n0=m(Ei,Di);t=unit(m(Ai,Di)-s0);R1=s0+t*5.2;R3=n0+unit(R1-n0)*4.6;R2=m(Ai+unit(Bi-Ai)*1.2,Di+unit(Ci-Di)*8.);R2=R1+(R3-R1)*np.clip(((R2-R1)@(R3-R1))/((R3-R1)@(R3-R1)),.2,.8)
    p=lambda q,z:(*q,z);Z=z1+.10;dach(b,[[p(Ci,Z),p(Bi,Z),p(R1,zf)],[p(Bi,Z),p(Ai,Z),p(R2,zf)],[p(Bi,Z),p(R2,zf),p(R1,zf)],[p(Ai,Z),p(Ei,Z),p(R3,zf)],[p(Ai,Z),p(R3,zf),p(R2,zf)],[p(Ei,Z),p(Di,Z),p(R3,zf)],[p(Di,Z),p(Ci,Z),p(R2,zf)],[p(Ci,Z),p(R1,zf),p(R2,zf)],[p(Di,Z),p(R2,zf),p(R3,zf)]],.1)
    for a,e in((p(Bi,Z),p(R1,zf)),(p(Ci,Z),p(R1,zf)),(p(R1,zf),p(R3,zf)),(p(Ai,Z),p(R3,zf)) if 0 else (p(Ei,Z),p(R3,zf)),(p(Di,Z),p(R3,zf))):first(b,a,e,.13)
    # Gauben auf der Mansarde
    for A_,B_,n in((B,A,9),(D,C,9),(A,E,2),(C,B,3)):
        L=np.hypot(*(B_-A_));d_=unit(B_-A_);nn=V(-d_[1],d_[0]);st=2.25+(0 if n==9 else 1.4)
        for i in range(n):q=A_+d_*(st+i*(L-2*st)/(n-1))+nn*.10;gaube(b,(*q,10.25),(*d_,),1.5,2.0,2.2,r,srgb('#355243'),None,dict(u=0,z=.22,w=1.0,h=1.6),.55)
    kamin(b,*(R3+(R1-R3)*.12),18.2,20.6,1.,.7);kamin(b,*(R1+(R3-R1)*.3),18.2,20.4)
    with b.at(None,'kol'):b.prisma(K,-1.5,13.6,'k')
    return schreibe(b,'281')
def zwiebel(b,m,r):pass
def kirche():
    o=(-47.07,31.89,891.55);b=Bau(o);r=random.Random(5);PU=srgb('#ead9b4');Q=srgb('#a4594c');RD=srgb('#7e2f28');DA=(.80,.66,.62)
    NW=np.array([-24.1,.2]);SW=np.array([-21.1,-11.6]);SO=np.array([1.8,-5.9]);NO=np.array([-.6,4.2]);ZT,ZF=7.55,16.9
    hf=lambda u,w=1.25,h=3.6,z=2.7:dict(u=u,z=z,w=w,h=h,form='s',art='gotik',n=2,cs=Q,band=.2)
    fassade(b,SW,SO,-1.5,ZT,'putz',[hf(3.2),hf(7.6),hf(12.),hf(16.4)],r,PU,.35,'sandstein',Q);fassade(b,NO,NW,-1.5,ZT,'putz',[hf(9.6),hf(14.),hf(18.4)]+[dict(u=22.,z=0,w=1.3,h=2.5,form='s',art='tuer',cs=Q)],r,PU,.35,'sandstein',Q)
    LW=float(np.hypot(*(SW-NW)));LO=float(np.hypot(*(NO-SO)))
    fassade(b,NW,SW,-1.5,ZT,'putz',[dict(u=LW/2,z=-.05,w=1.9,h=3.4,form='s'),hf(2.6,1.,2.6,2.9),hf(LW-2.6,1.,2.6,2.9),dict(u=LW/2,z=5.,w=1.5,h=1.5,form='b',art='gotik',n=2,cs=Q),dict(u=LW/2-1.6,z=9.,w=.7,h=1.3,form='b',art='gotik',n=1,cs=Q),dict(u=LW/2+1.6,z=9.,w=.7,h=1.3,form='b',art='gotik',n=1,cs=Q),dict(u=LW/2,z=12.2,w=.6,h=1.1,form='b',art='gotik',n=1,cs=Q)],r,PU,.35,'sandstein',Q,giebel=[(LW/2,ZF)])
    fassade(b,SO,NO,-1.5,ZT,'putz',[],r,PU,giebel=[(LO/2,ZF)])
    with b.at(frame((*NW,0),(*(SW-NW),0))):
        f=dict(u=LW/2,z=-.05,w=1.9,h=3.4,form='s');rahmen(b,ring(f),.28,-.12,.2,'sandstein',Q,False);rahmen(b,off(ring(f),-.14),.14,.02,.12,'sandstein',srgb('#b77a68'),False);tuer(b,dict(u=LW/2,z=-.05,w=1.62,h=3.2,form='s'),r,.36,srgb('#5a2f22'),8,Q,0)
        for k in range(3):b.box(LW/2-1.7-.3*k,LW/2+1.7+.3*k,-.6-.34*k,.3 if k==0 else -.6-.34*(k-1),-.8,-.05-.15*k,'sandstein',srgb('#a98577'),bev=.015)
        for s in(-1,1):x=LW/2+s*1.9;b.zug(rund([V(x,0,3.),V(x,-.4,3.1),V(x,-.4,2.9)],.12),.016,'lack',EI,6);b.dreh([(.085,-.38),(.13,-.12),(.15,-.10),(.04,0),(0,.03)],'lack',EI,6,(x,-.4,2.9),eckig=True);b.dreh([(.088,-.36),(.124,-.14)],'leucht_nacht',srgb('#ffc98a'),6,(x,-.4,2.902),eckig=True);b.licht((x,-.6,2.6),'#ffbf7a',9,1.6,name='laterne')
        b.licht((LW/2,-6.,.4),'#ffd29a',22,5.,'spot',(LW/2,0,9.),55,'strahler')
    for P_,a,e in((SW,SO-SW,NW-SW),(NW,SW-NW,NO-NW),(SO,NO-SO,SW-SO)):eckquader(b,P_,a,e,-1.2,ZT-.2,r,Q,.42,.75,.45,.03)
    # Strebepfeiler Suedseite
    with b.at(frame((*SW,0),(*(SO-SW),0))):
        for x in(5.4,9.8,14.2):
            q=[(0,-1.5),(-1.05,-1.5),(-1.05,3.4),(-.55,4.3),(-.55,5.4),(0,6.3)]
            for s,fl in((-.32,1),(.32,-1)):b.poly([(x+s,y,z) for y,z in q][::fl],'putz',PU)
            for (y0,z0),(y1,z1) in zip(q[1:],q[2:]):b.poly([(x-.36,y0,z0),(x+.36,y0,z0),(x+.36,y1,z1),(x-.36,y1,z1)],'sandstein',Q)
            kol(b,x-.32,x+.32,-1.05,0,-1,5)
    # Langhausdach (Biberschwanz, dunkelrot)
    def schiff(P1,P2,P3,P4,zt,zf,u=.45,g_=.35):                          # P1-P2 Traufe aussen rechts, P3-P4 gegenueber
        P1,P2,P3,P4=[np.asarray(p,float) for p in(P1,P2,P3,P4)];d=unit(P2-P1);F0=(P1+P4)/2-d*g_;F1=(P2+P3)/2+d*g_;hw=np.linalg.norm(P4-P1)/2;s=(zf-zt)/hw;n1=V(d[1],-d[0]);d2=unit(P4-P3);n2=V(d2[1],-d2[0]);A=P1-d*g_+n1*u;B_=P2+d*g_+n1*u;C_=P3-d2*g_*1+n2*u;D_=P4+d2*g_+n2*u;ze=zt-u*s
        dach(b,[[(*A,ze),(*B_,ze),(*F1,zf),(*F0,zf)],[(*C_,ze),(*D_,ze),(*F0,zf),(*F1,zf)]],.14,'biber',DA);saum(b,[(*A,ze),(*B_,ze)],.18);saum(b,[(*C_,ze),(*D_,ze)],.18);saum(b,[(*D_,ze),(*F0,zf),(*A,ze)],.2);saum(b,[(*B_,ze),(*F1,zf),(*C_,ze)],.2);first(b,(*F0,zf),(*F1,zf),.14,srgb('#7d3b2c'));return A,B_,C_,D_,ze
    A,B_,C_,D_,ze=schiff(SW,SO,NO,NW,ZT+.05,ZF+.15);rinne(b,(*A,ze),(*B_,ze),fall=((.02,.0,.45),(.98,.0,.45)));rinne(b,(*C_,ze),(*D_,ze),fall=((.98,.0,.45),))
    for x,y,s in((-18.,-6.,1),(-10.,-4.,1)):
        pass
    # Chor
    CP=[np.array(p) for p in((1.3,-4.3),(3.6,-3.7),(5.9,-.4),(5.2,2.6),(2.2,4.7),(-.6,4.2))];ZC=10.35;ap=np.array([2.9,.75]);a0=np.array([.4,-.05]);zc=16.6
    for i in range(5):
        L=float(np.hypot(*(CP[i+1]-CP[i])));fassade(b,CP[i],CP[i+1],-1.5,ZC,'putz',[dict(u=L/2,z=3.1,w=min(1.25,L-1.),h=5.4,form='s',art='gotik',n=2,cs=Q,band=.2)] if L>1.9 else [],r,PU,.35,'sandstein',Q)
    q=np.array(Polygon(CP).buffer(.45,join_style=2,mitre_limit=3).exterior.coords)[:-1];ue=[min(q,key=lambda t:np.hypot(*(t-p))) for p in CP];ze=9.75
    dach(b,[[(*ue[0],ze),(*ue[1],ze),(*ap,zc),(*a0,zc)]]+[[(*ue[i],ze),(*ue[i+1],ze),(*ap,zc)] for i in(1,2,3)]+[[(*ue[4],ze),(*ue[5],ze),(*a0,zc),(*ap,zc)]],.14,'biber',DA)
    for i in range(1,5):first(b,(*ue[i],ze),(*ap,zc),.12,srgb('#7d3b2c'))
    for i in range(5):saum(b,[(*ue[i],ze),(*ue[i+1],ze)],.18);rinne(b,(*ue[i],ze),(*ue[i+1],ze))
    first(b,(*a0,zc),(*ap,zc),.13,srgb('#7d3b2c'));b.rohr((*ap,zc),(*ap,zc+1.5),.03,'gold');b.dreh([(0,-.16),(.12,-.1),(.16,0),(.12,.1),(0,.16)],'gold',None,14,(*ap,zc+.7))
    ce=np.array([2.6,.3])
    for p in CP[1:5]:                                                   # Strebepfeiler am Chor
        d=unit(p-ce)
        with b.at(frame((*p,0),(*d,0))):
            q=[(-.2,-1.5),(1.05,-1.5),(1.05,4.),(.6,4.9),(.6,7.6),(-.2,8.8)]
            for s,fl in((-.33,1),(.33,-1)):b.poly([(x,s,z) for x,z in q][::fl],'putz',PU)
            for (x0,z0),(x1,z1) in zip(q[1:],q[2:]):b.poly([(x0,-.37,z0),(x0,.37,z0),(x1,.37,z1),(x1,-.37,z1)],'sandstein',Q)
            kol(b,0,1.05,-.33,.33,-1,7)
    # Suedlicher Anbau (Sakristei)
    S1,S2,S3,S4=[np.array(p) for p in((-3.1,-7.1),(-2.5,-9.3),(2.3,-8.1),(1.8,-5.9))];
    with b.at(None):
        fassade(b,S1,S2,-1.5,3.7,'putz',[],r,PU,giebel=None);fassade(b,S2,S3,-1.5,3.7,'putz',[dict(u=1.3,z=1.2,w=.8,h=1.4,form='b',art='gotik',n=1,cs=Q),dict(u=3.6,z=-.05,w=1.0,h=2.2,form='b',art='tuer',cs=Q)],r,PU);fassade(b,S3,S4,-1.5,3.7,'putz',[],r,PU)
        for P_,Q_ in((S1,S2),(S4,S3)):b.poly([(*P_,3.7),(*Q_,3.7),(*P_,6.3)] if P_ is S1 else [(*Q_,3.7),(*P_,3.7),(*P_,6.3)],'putz',PU)
        d=unit(S3-S2);n=V(d[1],-d[0]);dach(b,[[(*(S2-d*.25+n*.4),3.25),(*(S3+d*.25+n*.4),3.25),(*(S4+d*.25),6.35),(*(S1-d*.25),6.35)]],.12,'biber',DA);saum(b,[(*(S2-d*.25+n*.4),3.25),(*(S3+d*.25+n*.4),3.25)],.16)
    # ---- Turm
    d=unit(np.array([-1.7+7.5,8.7-7.1]));n=V(-d[1],d[0]);TM=(np.array([-7.5,7.1])+np.array([-1.7,8.7]))/2-n*2.95;h=2.98
    with b.at(frame((*TM,0),(*d,0))):
        K=[(-h,-h),(h,-h),(h,h),(-h,h)]
        for i in range(4):
            A_,B2=np.array(K[i],float),np.array(K[(i+1)%4],float);F=[dict(u=h,z=11.2,w=.5,h=1.3,form='b',art='gotik',n=1,cs=Q,band=.12)] if i!=0 else []
            if i in(1,2):F+=[dict(u=h,z=3.6,w=.5,h=1.5,form='b',art='gotik',n=1,cs=Q,band=.12)]
            if i==2:F+=[dict(u=h,z=0,w=1.1,h=2.3,form='s',art='tuer',cs=Q)]
            F+=[dict(u=h,z=13.6,w=1.0,h=2.0,form='s',art='schall')] if 0 else [];fassade(b,A_,B2,-1.5,16.2,'putz',F,r,PU,.35,'sandstein',Q);eckquader(b,A_,B2-A_,np.array(K[i-1],float)-A_,-1.2,16.,r,Q,.44,.82,.48,.035)
        b.prisma([(x*1.045,y*1.045) for x,y in K],8.0,8.2,'sandstein',Q,oben='sandstein',unten='sandstein')
        # Blechschuerze und Achteck
        Ro=2.98/math.cos(math.pi/8);b.prisma([(x*1.09,y*1.09) for x,y in K],16.1,16.32,'sandstein',RD,oben='sandstein',unten='sandstein')
        O=[(Ro*math.cos(math.pi/8+k*math.pi/4),Ro*math.sin(math.pi/8+k*math.pi/4)) for k in range(8)]
        for sx,sy,i0 in((1,1,0),(-1,1,2),(-1,-1,4),(1,-1,6)):p1,p2=O[i0],O[i0+1];e=(sx*h*1.09,sy*h*1.09);b.poly([(*p1,18.2),(e[0],e[1],16.32),(*p2,18.2)][::1],'kupfer');b.poly([(e[0],p1[1] if abs(p1[0])>abs(p1[1]) else e[1],16.32),(e[0],e[1],16.32),(*p1,18.2)],'kupfer');
        for i in range(8):
            A_,B2=np.array(O[i],float),np.array(O[(i+1)%8],float);L=float(np.hypot(*(B2-A_)));fassade(b,A_,B2,16.3,21.4,'putz',[dict(u=L/2,z=17.2,w=.95,h=2.0,form='s',art='schall')] ,r,PU,.3)
            m=(A_+B2)/2
            with b.at(frame((*A_,0),(*(B2-A_),0))):
                for s in(0,L):b.box(s-.13,s+.13,-.05,.05,16.3,21.0,'sandstein',Q)
                if i%2==1:                                               # Zifferblaetter auf den Hauptseiten
                    zu=19.42;b.box(L/2-.92,L/2+.92,-.12,.02,zu,zu+1.84,'lack',RD,bev=.02);tafel(b,'uhr',L/2-.86,L/2+.86,zu+.06,zu+1.78,-.124,'schilder_licht');ce_=len(b.extra.setdefault('uhren',[]));q=b.M@V(L/2,-.15,zu+.92,1);ax=b.M[:3,:3]@V(0,-1,0);b.extra['uhren'].append([round(float(v),4) for v in(q[0],q[2],-q[1],ax[0],ax[2],-ax[1])])
                    for t,l,w,bk in(('h',.46,.075,.14),('m',.70,.05,.18)):
                        with b.at(T(L/2,-.145 if t=='h' else -.165,zu+.92),f'zeiger_{ce_}_{t}'):b.platte([(-w*.5,-bk),(w*.5,-bk),(w*.7,l*.62),(0,l),(-w*.7,l*.62)],.012,'gold');b.platte([(w*1.3*math.cos(q_),w*1.3*math.sin(q_)) for q_ in np.linspace(0,6.283,13)[:-1]],.012,'gold')
        prof=[(Ro+.02,21.25),(Ro+.12,21.32),(Ro+.12,21.42),(Ro+.28,21.55),(Ro+.40,21.70),(Ro+.40,21.82)];b.dreh(prof,'sandstein',RD,8,winkel=22.5,eckig=True,hart=10)
        Z=[(3.62,21.82),(3.50,21.95),(3.05,22.15),(2.72,22.45),(2.66,22.85),(2.68,23.3),(2.55,23.8),(2.22,24.3),(1.75,24.72),(1.35,25.0),(1.22,25.18)];b.dreh(Z,'kupfer',None,8,winkel=22.5,eckig=True,hart=60)
        for k in range(8):t=math.pi/8+k*math.pi/4;b.zug([V(q*1.005*math.cos(t),q*1.005*math.sin(t),z) for q,z in Z],.04,'kupfer',(.85,.9,.9),6)
        b.dreh([(1.22,25.18),(1.30,25.2),(1.30,25.32),(1.10,25.34)],'sandstein',RD,8,winkel=22.5,eckig=True)
        for k in range(8):t=math.pi/8+k*math.pi/4;b.rohr((1.05*math.cos(t),1.05*math.sin(t),25.3),(1.05*math.cos(t),1.05*math.sin(t),26.85),.10,'sandstein',srgb('#d8c49a'),8)
        b.dreh([(.72,25.3),(.72,26.9)],'lack_matt',srgb('#1c1715'),8,winkel=22.5,eckig=True);b.dreh([(1.12,26.75),(1.22,26.85),(1.22,26.95),(1.42,27.08),(1.42,27.2)],'sandstein',RD,8,winkel=22.5,eckig=True)
        b.dreh([(1.42,27.2),(1.0,27.45),(.72,27.9),(.52,28.6),(.32,29.8),(.16,31.),(.05,32.)],'kupfer',None,8,winkel=22.5,eckig=True,hart=60)
        b.rohr((0,0,31.9),(0,0,33.0),.03,'gold');b.dreh([(0,-.24),(.17,-.17),(.24,0),(.17,.17),(0,.24)],'gold',None,18,(0,0,32.3))
        with b.at(T(0,-.015,33.0,25)):b.platte([(-.42,.05),(-.18,.10),(-.05,0),(.05,0),(.22,.12),(.34,.34),(.44,.36),(.36,.42),(.34,.52),(.24,.48),(.16,.26),(-.08,.22),(-.22,.34),(-.40,.50),(-.55,.42),(-.50,.24)],.03,'gold')
        b.licht((0,-9.,9.),'#ffd29a',24,6.,'spot',(0,0,20.),40,'strahler') if 0 else None
        for x,y in((7.5,7.),(-7.5,7.5)):b.licht((x,y,2.5),'#ffd29a',30,7.,'spot',(0,0,20.),32,'strahler')
        with b.at(None,'kol'):b.prisma(K,-1.5,21,'k')
    with b.at(None,'kol'):b.prisma([NW,SW,SO,NO],-1.5,8,'k');b.prisma(CP,-1.5,10,'k');b.prisma([S1,S2,S3,S4],-1.5,4,'k')
    p,d_=strasse(-70,880);weltspot(b,'kirche',*p,d_);return schreibe(b,'225')
def scheune():
    o=(-39.27,30.8,803.35);b=Bau(o);r=random.Random(12);W=lambda x,z:np.array([x-o[0],-(z-o[2])]);PU=srgb('#ece6d8');RO=srgb('#a8705f');HO=srgb('#6b4a30')
    SW,SO,NO,NW=W(-64.57,812.85),W(-30.05,810.2),W(-31.4,795.4),W(-65.85,797.75);ZT=10.7;ZF=19.55;lw=lambda u,z,w=1.,h=1.35:dict(u=u,z=z,w=w,h=h,art='barock',cs=RO,nz=3)
    tor=lambda u,g_:dict(u=u,z=g_,w=3.3,h=3.9,form='k',st=.28)
    # Platzseite nach dem Foto vom Schlosshof (heutiger Zustand): links ein Doppelfenster mit gruengrauen Laeden, drei hohe Rundbogen mit Glas und aufgeklappten Holztoren,
    # oben eine Reihe kleiner Luken mit Holzklappe, sonst glatte weisse Wand. Keine grossen Sprossenfenster
    LS=float(np.hypot(*(SO-SW)));gz=lambda p:float(hoehe(p[0]+o[0],-p[1]+o[2]))-o[1];LAD=srgb('#8f9a84');DU=srgb('#4d3626')
    luke=lambda u,z,w=.62,h=.78:dict(u=u,z=z,w=w,h=h,luke=1)
    Fs=[];tore=[]
    for u in(8.7,15.4,24.0):
        g_=gz(SW+unit(SO-SW)*u)-.03;f=dict(tor(u,g_),h=4.35);Fs.append(f);tore.append(f)
    Lu=[luke(u,7.75) for u in np.arange(7.2,LS-1.2,2.95)]+[luke(u,gz(SW+unit(SO-SW)*u)+1.75,.55,.85) for u in(12.1,19.7,28.6)]
    Fs+=Lu+[dict(u=u,z=4.15,w=.98,h=1.5,art='barock',cs=RO,nz=3,band=.10) for u in(3.05,4.2)]
    Fn=[lw(u,z) for z in(3.9,7.3) for u in np.linspace(2.4,LS-2.4,9)]
    fassade(b,SW,SO,-1.8,ZT,'putz',Fs,r,PU,.3,'putz',PU);fassade(b,NO,NW,-1.8,ZT,'putz',Fn,r,PU,.3)
    zk=16.9;WO=float(np.hypot(*(NO-SO)));s=(ZF-ZT)/(WO/2);yk=(zk-ZT)/s;gi=[(WO-yk,zk),(yk,zk)]
    Fg=[lw(u,z) for z in(3.9,7.3) for u in(2.6,WO/2,WO-2.6)]+[lw(WO/2-2.2,11.6,.9,1.2),lw(WO/2+2.2,11.6,.9,1.2),lw(WO/2,14.4,.8,1.0)]
    fassade(b,SO,NO,-1.8,ZT,'putz',Fg,r,PU,.3,giebel=gi);W2=float(np.hypot(*(SW-NW)));fassade(b,NW,SW,-1.8,ZT,'putz',[dict(f) for f in Fg],r,PU,.3,giebel=[(W2-yk,zk),(yk,zk)])
    with b.at(frame((*SW,0),(*(SO-SW),0))):
        for f in tore:
            rahmen(b,ring(f),.20,-.03,.14,'sandstein',RO,False);R_=ring(f);z=f['z'];scheibe(b,R_,.22,r);u=f['u'];k=z+2.35
            for x in(-1.62,-.58,.58,1.62):b.box(u+x-.035,u+x+.035,.12,.23,z,z+(f['h']-.42 if abs(x)>1. else f['h']-.06),'lack',ANT)
            b.box(u-1.65,u+1.65,.12,.23,k,k+.07,'lack',ANT);b.box(u-1.65,u+1.65,.12,.23,z,z+.10,'lack',ANT)
            for x in(-.10,.10):b.box(u+x-.012,u+x+.012,.08,.12,z+.9,z+1.35,'metall',srgb('#c9ccce'))
            for s_ in(-1,1):                                                   # Torfluegel, offen an die Wand geklappt, oben der Bogen
                X=lambda t:u+s_*(1.86+t);n=6
                for i in range(n):
                    a_,e_=1.62*i/n+.006,1.62*(i+1)/n-.006;h1=f['h']-.92*((a_+e_)/2/1.62)**2-.05;q=r.uniform(.78,1.15);x0,x1=sorted((X(a_),X(e_)));b.box(x0,x1,-.12,-.05,z+.06,z+h1,'holz_alt',[v*q for v in DU],bev=.008)
                for zz in(z+.55,z+3.0):x0,x1=sorted((X(.03),X(1.58)));b.box(x0,x1,-.05,.0,zz-.07,zz+.07,'holz_alt',[v*.8 for v in DU]);b.box(x0,x1,-.135,-.118,zz-.03,zz+.03,'lack_matt',EI)
            if f is tore[1]:tafel(b,'l_buecherei',u-1.0,u+1.0,k+.28,k+.60,.10)
        for f in Lu:                                                         # Luken: Sandsteinrahmen, dunkle Scheibe, Holzklappe steht nach rechts offen
            rahmen(b,ring(f),.10,-.02,.12,'sandstein',RO);scheibe(b,ring(f),.16,r);u,z,w,h=f['u'],f['z'],f['w'],f['h'];x=u+w/2+.10
            for i in range(3):q=r.uniform(.85,1.1);b.box(x+w*i/3+.004,x+w*(i+1)/3-.004,-.075,-.035,z-.02,z+h+.02,'holz_alt',[v*q for v in DU])
            for zz in(z+.14,z+h-.14):b.box(x-.03,x+w-.03,-.09,-.074,zz-.022,zz+.022,'lack_matt',EI)
        for u,s_ in((3.05,-1),(4.2,1)):x=u+s_*(.49+.10+.27);b.box(x-.25,x+.25,-.075,-.03,4.13,5.67,'laden_gruen' if 0 else 'lack_matt',LAD,bev=.01);[b.box(x-.20,x+.20,-.088,-.074,zz,zz+.035,'lack_matt',[v*.82 for v in LAD]) for zz in np.arange(4.24,5.55,.09)]
        b.box(-.05,LS+.05,-.05,.02,-1.8,-.1,'sandstein',RO,ohne='Yz') if 0 else None
        for x in(11.0,21.6):b.zug(rund([V(x,0,3.7),V(x,-.4,3.8),V(x,-.4,3.6)],.12),.016,'lack',EI,6);b.dreh([(.085,-.38),(.13,-.12),(.15,-.10),(.04,0),(0,.03)],'lack',EI,6,(x,-.4,3.6),eckig=True);b.dreh([(.088,-.36),(.124,-.14)],'leucht_nacht',srgb('#ffc98a'),6,(x,-.4,3.602),eckig=True);b.licht((x,-.7,3.3),'#ffbf7a',10,1.8,name='laterne')
    ex=unit(SO-SW);LL=(LS+float(np.hypot(*(NO-NW))))/2;M=frame((*SW,0),(*ex,0))
    with b.at(M):
        u=.6;e=ZT-u*s;g_=.4;W_=(WO+W2)/2;hk=(ZF-zk)/1.25
        def se(x,y,z):return (x,y,z)
        x0,x1=-g_,LL+g_;S1=[(x0,-u,e),(x1,-u,e),(x1,yk,zk),(x1-hk,W_/2,ZF),(x0+hk,W_/2,ZF),(x0,yk,zk)];S2=[(x1,W_+u,e),(x0,W_+u,e),(x0,W_-yk,zk),(x0+hk,W_/2,ZF),(x1-hk,W_/2,ZF),(x1,W_-yk,zk)]
        dach(b,[S1],.14,'biber',(1.0,1.10,1.06));dach(b,[S2],.14,'biber',(.86,.90,.90));dach(b,[[(x1,yk,zk),(x1,W_-yk,zk),(x1-hk,W_/2,ZF)],[(x0,W_-yk,zk),(x0,yk,zk),(x0+hk,W_/2,ZF)]],.14)
        saum(b,[(x0,-u,e),(x1,-u,e),(x1,yk,zk),(x1,W_-yk,zk),(x1,W_+u,e),(x0,W_+u,e),(x0,W_-yk,zk),(x0,yk,zk),(x0,-u,e)],.2);first(b,(x0+hk,W_/2,ZF),(x1-hk,W_/2,ZF),.14)
        for a,q in(((x1,yk,zk),(x1-hk,W_/2,ZF)),((x1,W_-yk,zk),(x1-hk,W_/2,ZF)),((x0,yk,zk),(x0+hk,W_/2,ZF)),((x0,W_-yk,zk),(x0+hk,W_/2,ZF))):first(b,a,q,.12)
        rinne(b,(x0,-u-.06,e),(x1,-u-.06,e),fall=((.03,-.6,.6),(.97,-.6,.6)))
        for x in np.linspace(4.,LL-4.,7):yy=2.6;gaube(b,(x,yy-.5,ZT+(yy-.5)*s+.03),(1,0),1.35,1.05,2.4,r,srgb('#7a5a42'),(1.12,1.,.94),None,.45)
        kamin(b,9.,W_/2+.9,17.6,20.6);kamin(b,25.,W_/2-.9,17.6,20.6)
    with b.at(None,'kol'):b.prisma([SW,SO,NO,NW],-1.8,14,'k')
    return schreibe(b,'289')
def backhaus(i,name,o,P,ZT,ZF,stein):
    b=Bau(o);r=random.Random(i);P=[np.array([x-o[0],-(z-o[2])]) for x,z in P];P=P if Polygon(P).exterior.is_ccw else P[::-1];L=[np.hypot(*(P[(k+1)%4]-P[k])) for k in range(4)];k0=int(np.argmax(L[:2]));P=P[k0:]+P[:k0];mat='bruchstein' if stein else 'putz';c=None if stein else srgb('#e8dcc2');W=float(np.hypot(*(P[2]-P[1])));LL=float(np.hypot(*(P[1]-P[0])));Q=srgb('#a8705f')
    fassade(b,P[0],P[1],-1.2,ZT,mat,[dict(u=LL*.3,z=0,w=1.05,h=2.1,form='b',art='tuer',cs=Q),dict(u=LL*.72,z=1.1,w=.8,h=.95,art='barock',cs=Q,nz=2)],r,c,.25,'sandstein',Q);fassade(b,P[2],P[3],-1.2,ZT,mat,[dict(u=LL*.5,z=1.2,w=.7,h=.9,art='barock',cs=Q,nz=2)],r,c,.25)
    fassade(b,P[1],P[2],-1.2,ZT,mat,[dict(u=W/2,z=ZT-.2,w=.6,h=.8,art='barock',cs=Q,nz=2)],r,c,.25,giebel=[(W/2,ZF)]);fassade(b,P[3],P[0],-1.2,ZT,mat,[dict(u=W/2,z=ZT-.2,w=.6,h=.8,art='barock',cs=Q,nz=2)],r,c,.25,giebel=[(W/2,ZF)])
    for k in range(4):eckquader(b,P[k],P[(k+1)%4]-P[k],P[k-1]-P[k],-.8,ZT-.25,r,Q,.34,.55,.34,.025)
    with b.at(frame((*P[0],0),(*(P[1]-P[0]),0))):
        s=(ZF-ZT)/(W/2);u=.42;g_=.35;e=ZT-u*s+.06;zf=ZF+.08;dach(b,[[(-g_,-u,e),(LL+g_,-u,e),(LL+g_,W/2,zf),(-g_,W/2,zf)],[(LL+g_,W+u,e),(-g_,W+u,e),(-g_,W/2,zf),(LL+g_,W/2,zf)]],.12);saum(b,[(-g_,-u,e),(LL+g_,-u,e),(LL+g_,W/2,zf),(LL+g_,W+u,e),(-g_,W+u,e),(-g_,W/2,zf),(-g_,-u,e)],.16);first(b,(-g_,W/2,zf),(LL+g_,W/2,zf));rinne(b,(-g_,-u-.05,e),(LL+g_,-u-.05,e),fall=((.96,.0,.42),));kamin(b,LL*.8,W/2+.35,ZF-.7,ZF+1.1,.7,.7,srgb('#a56a55'))
        with b.at(None,'nah'):                                           # Holzstapel und Bank
            for i_ in range(9):
                for j in range(6-(i_%2)*0):x=LL*.88+.02;b.rohr((LL-1.5+i_*.16,-.42,.08+j*.15+(i_%2)*.0),(LL-1.5+i_*.16,-.06,.08+j*.15),.072,'holz_alt',[v*r.uniform(.8,1.5) for v in srgb('#8a6a48')],7)
        b.text('Backhaus',.24,'lack_matt',srgb('#3b2417'),.02,'Liberation Serif-Bold',x=LL*.3,y=0,z=2.45) if ZT>2.9 else None
        b.zug(rund([V(LL*.5,0,2.3),V(LL*.5,-.3,2.4),V(LL*.5,-.3,2.25)],.1),.014,'lack',EI,6);b.dreh([(.07,-.3),(.11,-.10),(.12,-.08),(.03,0)],'leucht_nacht',srgb('#ffc98a'),6,(LL*.5,-.3,2.25),eckig=True);b.licht((LL*.5,-.55,2.0),'#ffbf7a',8,1.6,name='laterne')
    with b.at(None,'kol'):b.prisma(P,-1.2,ZT+1,'k')
    return schreibe(b,name)
def tuermle():
    o=(-297.54,26.51,966.97);b=Bau(o);r=random.Random(4);R_=2.43;Q=srgb('#a8705f')
    b.dreh([(R_+.10,-1.2),(R_+.08,.4),(R_,.5),(R_,4.3)],'bruchstein',None,40);b.dreh([(R_,4.3),(R_+.12,4.36),(R_+.16,4.5),(R_+.05,4.55)],'sandstein',Q,40)
    b.dreh([(R_+.42,4.32),(R_+.42,4.42),(R_+.05,5.05),(.9,7.0),(.03,8.1)][1:],'biber',None,40,hart=60);b.dreh([(R_,4.4),(R_+.42,4.30),(R_+.42,4.42)],'holz_alt',srgb('#4a3323'),40);b.dreh([(.0,-.1),(.07,0),(.12,.12),(.07,.24),(.02,.3),(.015,.75),(0,.76)],'kupfer',None,14,(0,0,8.05))
    for w,art in((90,'t'),(0,'f'),(180,'f'),(-90,'f')):
        a=math.radians(w)
        with b.at(frame(((R_-.06)*math.cos(a),(R_-.06)*math.sin(a),0),(-math.sin(a),math.cos(a),0))):
            if art=='t':f=dict(u=0,z=0,w=.95,h=2.05,form='b');b.platte(Polygon(off(ring(f),.2)),.1,'sandstein',Q) if 0 else None;rahmen(b,ring(f),.2,-.10,.3,'sandstein',Q,False);
            else:f=dict(u=0,z=2.4,w=.42,h=.85,form='b');rahmen(b,ring(f),.14,-.08,.25,'sandstein',Q)
            if art=='t':
                with b.at(T(0,-.075,0)):tuer(b,f,r,.08,srgb('#5a3b25'),5,Q,0)
            else:b.poly([(p[0],-.07,p[1]) for p in ring(f)],'bleiglas')
    with b.at(None,'kol'):b.prisma([(R_*math.cos(t),R_*math.sin(t)) for t in np.linspace(0,2*np.pi,17)[:-1]],-1.2,5,'k')
    return schreibe(b,'146')
def alle():
    schlegler();graevenitz();kirche();scheune()
    backhaus(204,'204',(-51.75,32.02,848.98),[(-55.08,847.67),(-49.07,846.6),(-48.42,850.24),(-54.43,851.4)],3.2,5.75,True);backhaus(824,'824',(-200.1,23.47,996.),[(-198.15,993.53),(-198.57,998.76),(-202.05,998.48),(-201.63,993.25)],3.3,6.0,False);tuermle()
if __name__=='__main__':
    import sys
    if len(sys.argv)>1:
        for n in sys.argv[1:]:globals()[n]()
    else:alle()
