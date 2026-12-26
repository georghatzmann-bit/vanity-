"""Feuerwehrhaus Heimsheim (Gebaeude 1281) mit Loeschfahrzeugen."""
from wz_alt import *
from wz_fahrzeug import loeschfahrzeug
RO=srgb('#b01513');GR=srgb('#8b9094');HE=srgb('#e9e6de');BL=srgb('#6f2f27')
def feuerwehr():
    o=(632.16,26.02,807.48);b=Bau(o);r=random.Random(6);W=lambda x,z:np.array([x-o[0],-(z-o[2])])
    A,B,C,D=W(604.24,817.54),W(635.13,813.91),W(637.97-2.8+2.8,795.62),W(602.21,799.85);B2=W(640.07,813.33);ZS,ZN,ZF=5.75,4.34,7.3
    d=unit(B-A);n=V(d[1],-d[0]);L=float(np.hypot(*(B-A)));M=frame((*A,0),(*d,0));T_=float((C-A)@-n)
    with b.at(M):                                                        # x laengs Suedfront, y nach innen
        g0=b.boden((L/2,-6.))-.02
        # Hallenfront: 6 Tore mit Stuetzen
        n_=6;bt=4.0;st=(L-n_*bt)/(n_+1);H=4.25;F=[]
        for i in range(n_):u=st+i*(bt+st)+bt/2;F.append(dict(u=u,z=0.,w=bt,h=H))
        b.wand([(0,-1.),(L,-1.),(L,ZS),(0,ZS)],[ring(f) for f in F],'putz',.35,'lack_matt',HE,ANT)
        off_=(2,)                                                        # ein Tor offen
        for i,f in enumerate(F):
            a,e=f['u']-bt/2,f['u']+bt/2;rahmen(b,ring(f),.10,-.02,.05,'lack_matt',ANT,False);y=.22
            if i in off_:
                b.box(a,e,.3,.42,H-.32,H,'lack',ANT)
                # Innenraum
                b.poly([(a-1,.36,.01),(e+1,.36,.01),(e+1,11.,.01),(a-1,11.,.01)],'beton',srgb('#9a9c9b'));b.poly([(a-1,11.,0),(e+1,11.,0),(e+1,11.,4.6),(a-1,11.,4.6)],'putz',HE);b.poly([(a-1,.36,4.5),(a-1,11.,4.5),(e+1,11.,4.5),(e+1,.36,4.5)],'putz',srgb('#c9c9c4'))
                b.poly([(a-1,11.,0),(a-1,11.,4.5),(a-1,.36,4.5),(a-1,.36,0)],'putz',HE);b.poly([(e+1,.36,0),(e+1,.36,4.5),(e+1,11.,4.5),(e+1,11.,0)],'putz',HE)
                for q in(3.,6.,9.):b.box(f['u']-.7,f['u']+.7,q-.06,q+.06,4.42,4.48,'leucht',srgb('#fff4e0'))
                for k in range(7):                                       # Spinde mit Jacken
                    x=a-.96;yy=2.2+k*.75;b.box(x,x+.05,yy-.34,yy+.34,.4,2.1,'lack',RO);b.box(x+.05,x+.28,yy-.24,yy+.24,.9,1.75,'stoff',srgb('#1c2233'),bev=.06);b.box(x+.27,x+.29,yy-.24,yy+.24,1.15,1.2,'lack',srgb('#d8e021'));b.dreh([(.15,0),(.16,.05),(.13,.14),(.06,.19),(0,.2)],'lack',srgb('#e3e0cf'),14,(x+.2,yy,1.95))
                b.licht((f['u'],4.,4.1),'#fff1d8',12,3.4,name='halle',tag=.8)
                loeschfahrzeug(b,T(f['u'],4.6,.01,-90)) if 0 else None
                continue
            m=5;h=(H-.0)/m
            for k in range(m):
                z0,z1=k*h,(k+1)*h
                if k>0:                                                  # Glas in dunklem Rahmen (Foto M9, Sommer 2025)
                    b.box(a,e,y,y+.05,z0+.005,z0+.07,'lack',ANT,ohne='Y');b.box(a,e,y,y+.05,z1-.07,z1-.005,'lack',ANT,ohne='Y')
                    for q in range(5):x=a+(bt/4)*q;b.box(max(a,x-.045),min(e,x+.045),y,y+.05,z0+.07,z1-.07,'lack',ANT,ohne='Y')
                    b.poly([(a,y+.03,z0+.07),(e,y+.03,z0+.07),(e,y+.03,z1-.07),(a,y+.03,z1-.07)],'glas_fern',(.8,.8,.8))
                else:
                    b.box(a,e,y,y+.05,z0+.005,z1-.005,'lack',ANT,ohne='Y')
                    for q in range(3):zz=z0+h*(q+.5)/3;b.box(a+.02,e-.02,y-.008,y,zz-.10,zz+.10,'lack',ANT,bev=.007)
            tafel(b,f'zahl{i+1}',f['u']-.35,f['u']+.35,H+.32,H+1.02,-.03)
        for i in range(n_+1):                                            # Rammschutz an den Pfeilern
            x=i*(bt+st)+st/2
            for s in(-1,1):b.dreh([(.09,-.4),(.09,.9),(.06,.96),(0,.97)],'lack',srgb('#e8b400'),12,(x+s*(st/2-.12),-.28,0)) if 0<i<n_ else None
        b.text('FEUERWEHR',.62,'lack',RO,.10,'Inter-Bold',x=L*.26,y=-.02,z=ZS-.98) if 0 else None
        # Attika-Band mit Schriftzug
        b.box(-.25,L+.25,-.45,.05,ZS-.05,ZS+.62,'metall_matt',srgb('#dfdeda'),bev=.02);b.text('FREIWILLIGE FEUERWEHR HEIMSHEIM',.34,'leucht_weich',RO,.05,'Inter-Bold',x=L/2,y=-.45,z=ZS+.12)
        for x in np.linspace(3.,L-3,6):b.box(x-.02,x+.02,-1.0,-.45,ZS+.5,ZS+.54,'lack_matt',ANT);b.box(x-.12,x+.12,-1.08,-.94,ZS+.44,ZS+.54,'lack_matt',ANT,bev=.01);b.box(x-.10,x+.10,-1.06,-.96,ZS+.43,ZS+.44,'leucht_nacht',srgb('#ffe9c6'));b.licht((x,-1.4,ZS+.2),'#ffe3ba',13,4.,'spot',(x,-1.6,0),70,'strahler')
        # Dach mit Solar (Suedseite flach), Nordseite
        yF=6.7;Ty=T_;W3=lambda x,y,z:(x,y,z);u=.35
        xL0,xL1=-.3,L+.0
        b.poly([(-.3,-.2,ZS+.35),(L+3.,-.2,ZS+.35),(L+4.4,yF,ZF),(-.3,yF,ZF)],'trapez',srgb('#8f4a3c'));b.poly([(L+4.4,yF,ZF),(L+4.6,Ty+.35,ZN-.02),(-.3,Ty+.35,ZN-.02),(-.3,yF,ZF)],'biber')
        s=(ZF-ZS-.35)/(yF+.2)
        for i in range(17):
            for j in range(3):x=1.2+i*1.72;y0=.6+j*1.95;P=[(x,y0,ZS+.35+(y0+.2)*s+.10),(x+1.66,y0,ZS+.35+(y0+.2)*s+.10),(x+1.66,y0+1.88,ZS+.35+(y0+2.08)*s+.10),(x,y0+1.88,ZS+.35+(y0+2.08)*s+.10)];b.poly(P,'solar',uv=[(0,0),(1,0),(1,1),(0,1)]);b.poly([(p[0],p[1],p[2]-.04) for p in P[::-1]],'lack_matt',ANT)
        # West-, Nord-, Ostwand
        for p,q,gi,Fe in(((0,Ty),(0,0),[(Ty-yF,ZF)],[dict(u=4,z=1.2,w=2.4,h=1.3,art='f'),dict(u=8.5,z=1.2,w=2.4,h=1.3,art='f'),dict(u=13.,z=1.2,w=2.4,h=1.3,art='f')]),((L+.0+4.4,Ty),(0,Ty),None,[dict(u=3.+i*4.6,z=1.6,w=3.,h=1.2,art='f') for i in range(7)])):
            p,q=np.array(p,float),np.array(q,float);l=float(np.hypot(*(q-p)))
            with b.at(frame((*p,0),(*(q-p),0))):
                z0,z1=(ZN,ZS) if gi else (ZN,ZN);b.wand([(0,-1.),(l,-1.),(l,z1)]+(gi or [])+[(0,z0)],[ring(f) for f in Fe],'putz',.2,'putz',HE)
                for f in Fe:
                    if f['u']+f['w']/2>l:continue
                    R_=ring(f);rahmen(b,off(R_,-.05),.05,.14,.06,'lack',srgb('#f2f2f0'));b.box(f['u']-.03,f['u']+.03,.13,.2,f['z'],f['z']+f['h'],'lack',srgb('#f2f2f0'));scheibe(b,R_,.18,r)
        # Freiwillige: Vorplatz
        PF=Polygon([(-2.5,-.02),(L+6.,-.02),(L+4.,-15.),(-6.,-9.)]);hz=lambda x,y:max(b.boden((x,y))+.05,-.02 if y>-2.5 else b.boden((x,y))+.05)
        FH=lambda x,y:max(b.boden((x,y))+.075+beule(*(lambda q:(q[0]+b.o[0],-q[1]+b.o[2]))(b.M@V(x,y,0,1)),[(601.6,827.2,5.,.14)]),-.01-(.0 if y>-3 else (-y-3)*.05));belag(b,PF,'asphalt',FH,None,0,2.)
        b.frei(PF.buffer(.5,join_style=2))
        with b.at(None,'kol_asphalt'):belag(b,PF,'k',FH,raster=4.,kante=.4)
        for i in range(n_):
            u=F[i]['u']
            for s in(-1,1):linie(b,[(u+s*1.6,-.4),(u+s*1.6,-8.)],.12,lambda x,y:max(b.boden((x,y))+.05,-.01-(.0 if y>-3 else (-y-3)*.05)),c=srgb('#e8e6df'))
        fz=lambda x,y:max(b.boden((x,y))+.05,-.01-(.0 if y>-3 else (-y-3)*.05))
        loeschfahrzeug(b,T(F[4]['u'],-5.4,fz(F[4]['u'],-5.4)+.01,-90));loeschfahrzeug(b,T(F[2]['u'],5.2,.01,-90))
        with b.at(None,'nah'):bodentext(b,'FEUERWEHR AUSFAHRT FREIHALTEN',.55,T(L/2,-10.6,0),fz,c=srgb('#e8b400')) if 0 else None
        # Schilder, Fahnen, Bank
        with b.at(T(-1.9,-1.2,fz(-1.9,-1.2),20)):
            for s in(-1.05,1.05):b.box(s-.04,s+.04,-.04,.04,0,2.2,'lack',ANT)
            b.box(-1.25,1.25,-.06,.06,1.65,2.12,'lack',ANT,bev=.01);tafel(b,'fw_tafel',-1.2,1.2,1.70,2.06,-.064)
        with b.at(T(L+.9,-.03,0)):tafelb(b,'fw_frei',.62,1.6)
        for x in(-3.2,-4.4):fahne(b,x,-4.,fz(x,-4.),8.,'weiss',1.2,2.8) if 0 else None
        # Verbindungsbau und Anbau Ost (LoD2-Umriss)
    P=[W(*q) for q in((635.13,813.91),(635.38,815.99),(637.65,817.83),(640.22,814.63),(640.11,813.67),(641.6,813.49),(641.93,816.32),(649.8,815.27),(649.27,809.5),(648.29,802.2),(640.83,803.1),(639.31,807.04))]
    b.prisma(P if Polygon(P).exterior.is_ccw else P[::-1],-1.,3.55,'putz',HE,oben='kies',seiten=True)
    Q=[W(*q) for q in((649.8,815.27),(650.08,817.37),(664.51,815.7),(662.41,798.03),(655.19,798.89),(653.01,801.65),(648.29,802.2))];Q=Q if Polygon(Q).exterior.is_ccw else Q[::-1]
    N1,N2,N3,N4=W(650.0,817.2),W(664.5,815.55),W(662.45,798.2),W(648.35,800.1)
    fe=lambda us,zs,w=1.5,h=1.3:[dict(u=u,z=z,w=w,h=h) for z in zs for u in us]
    for p,q,Fe,gi in((N1,N2,fe((2.2,5.4,8.6,12.),(.9,),1.7,1.4)+fe((2.2,5.4,8.6,12.),(3.35,),1.5,1.2),None),(N2,N3,fe((3.,8.6,14.),(.9,3.35)),1),(N3,N4,fe((2.5,7.,11.5),(.9,)),None),(N4,N1,fe((14.,),(.9,)),1)):
        l=float(np.hypot(*(q-p)))
        with b.at(frame((*p,0),(*(q-p),0))):
            b.wand([(0,-1.),(l,-1.),(l,5.35),*( [(l/2,7.6)] if gi else []),(0,5.35)],[ring(f) for f in Fe],'putz',.2,'putz',srgb('#e6dcc6'))
            for f in Fe:R_=ring(f);rahmen(b,off(R_,-.05),.05,.13,.06,'lack',srgb('#f2f2f0'));b.box(f['u']-.03,f['u']+.03,.12,.19,f['z'],f['z']+f['h'],'lack',srgb('#f2f2f0'));scheibe(b,R_,.17,r);b.box(f['u']-f['w']/2-.05,f['u']+f['w']/2+.05,-.05,.05,f['z']-.05,f['z'],'metall_matt',AL_ if 0 else srgb('#9b9d9e'))
    e=unit(N2-N1);m=V(e[1],-e[0]);k1=N1+m*.5-e*.4;k2=N2+m*.5+e*.4;k3=N3-m*.5+e*.4;k4=N4-m*.5-e*.4;f0=(N1+N4)/2-e*.4;f1=(N2+N3)/2+e*.4;dach(b,[[(*k1,5.1),(*k2,5.1),(*f1,7.72),(*f0,7.72)],[(*k3,5.1),(*k4,5.1),(*f0,7.72),(*f1,7.72)]],.14);saum(b,[(*k1,5.1),(*k2,5.1),(*f1,7.72),(*k3,5.1),(*k4,5.1),(*f0,7.72),(*k1,5.1)],.18);first(b,(*f0,7.72),(*f1,7.72))
    with b.at(frame((*W(641.93,816.32),0),(*(W(649.8,815.27)-W(641.93,816.32)),0))):   # Eingang mit Glas
        b.box(.6,7.3,-.03,.0,-.3,3.1,'lack_matt',ANT);verglasung(b,.8,7.1,.02,2.95,-.10,1.05,(2.2,),fern=False,mat='glas_fern') if 0 else [b.poly([(x0,-.035,.05),(x0+.96,-.035,.05),(x0+.96,-.035,2.95),(x0,-.035,2.95)],'glas_fern',(.9,.9,.9)) for x0 in np.arange(.75,7.,1.06)];b.box(.2,7.7,-1.4,.0,3.1,3.28,'lack',RO,bev=.02)
        tafel(b,'fw_112',2.8,5.0,3.62,4.3,-.06) if 0 else None;b.text('112',.55,'lack',RO,.06,x=4.,y=.0,z=3.35+.02) if 0 else None;b.licht((4.,-1.,2.8),'#ffe3ba',8,1.6,name='eingang');b.box(3.7,4.3,-.8,-.6,3.07,3.1,'leucht_nacht',srgb('#fff0d8'))
    with b.at(None,'kol'):b.prisma([A,B,C,D],-1.,5.,'k');b.prisma([N1,N2,N3,N4][::-1] if not Polygon([N1,N2,N3,N4]).exterior.is_ccw else [N1,N2,N3,N4],-1.,6.,'k');b.prisma(P if Polygon(P).exterior.is_ccw else P[::-1],-1.,3.5,'k')
    q=W(616.,825.5);b.spot('feuerwehr',q,(d[0],d[1]));return schreibe(b,'1281')
if __name__=='__main__':feuerwehr()
