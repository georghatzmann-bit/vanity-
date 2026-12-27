"""Hornung-Turm an der Wendeschleife (Gebaeude 2187, Jakob-Hornung-Strasse): weisser Putzbau mit drei Vollgeschossen, oben ein zurueckgesetztes, schraeg geschnittenes Glasgeschoss.
Belege: Foto 3818297_6990 (Suedseite: drei Rolladen oben, ein zweiteiliges Fenster in der Mitte, ein kleines dunkles unten, Fuge ueber dem Sockelgeschoss, Fallrohr an der Suedwestecke),
Luftbild 05/2026 (Umriss des Glasgeschosses), LoD2 (Umriss, Gesamthoehe 13,8 m). Ost- und Westseite sind auf keinem Foto zu sehen: gleiche Fensterachsen wie Sueden; Nordseite ohne Fenster (Anbau davor)."""
from wz_alt import *
PU=srgb('#dcdad3');PS=srgb('#d2d0c8');RL=srgb('#e9e9e6');BR=srgb('#6b5a4c');GR=srgb('#8f8f8c')
def hornung():
    o=(-79.38,34.84,-98.74);b=Bau(o);r=random.Random(3);W=lambda x,z:V(x-o[0],-(z-o[2]))
    SW,SO,NO,NW=W(-87.03,-94.18),W(-75.39,-90.75),W(-71.69,-103.27),W(-83.43,-106.73);H,Z1,TOP=11.35,4.55,13.78
    oben=lambda u,w=1.25:dict(u=u,z=H-2.75,w=w,h=1.4,zu=1)
    fs=dict(S=[oben(2.05),oben(5.1),oben(8.15),dict(u=4.35,z=H-5.6,w=2.0,h=1.4,zu=.42),dict(u=5.6,z=2.95,w=.95,h=1.3)],
            O=[oben(2.4),oben(6.4),oben(10.4),dict(u=4.,z=H-5.6,w=2.,h=1.4),dict(u=9.,z=H-5.6,w=2.,h=1.4)],W=[oben(2.4),oben(6.4),oben(10.4),dict(u=4.,z=H-5.6,w=2.,h=1.4),dict(u=9.,z=H-5.6,w=2.,h=1.4)],N=[])
    for k,p,q in(('S',SW,SO),('O',SO,NO),('N',NO,NW),('W',NW,SW)):
        l=float(np.hypot(*(q-p)))
        with b.at(frame((*p,0),(*(q-p),0))):
            F=fs[k];U=[f for f in F if f['z']<Z1];O=[f for f in F if f['z']>=Z1]
            b.wand([(0,-1.2),(l,-1.2),(l,Z1),(0,Z1)],[ring(f) for f in U],'putz',.16,'putz',PS)
            with b.at(T(0,-.05,0)):b.wand([(-.05,Z1),(l+.05,Z1),(l+.05,H),(-.05,H)],[ring(f) for f in O],'putz',.2,'putz',PU)
            b.poly([(-.05,-.05,Z1),(-.05,.02,Z1),(l+.05,.02,Z1),(l+.05,-.05,Z1)],'putz',PS)          # Unterkante der oberen Geschosse
            b.box(-.09,l+.09,-.10,.30,H-.02,H+.07,'metall_matt',GR)                                    # Blech auf der Bruestung
            for f in F:
                a,e=f['u']-f['w']/2,f['u']+f['w']/2;z0,z1=f['z'],f['z']+f['h'];y=.10
                rahmen(b,off(ring(f),-.06),.06,y,.05,'lack',srgb('#f4f4f2'))
                if f['w']>1.6:b.box(f['u']-.045,f['u']+.045,y-.01,y+.05,z0+.05,z1-.05,'lack',srgb('#f4f4f2'))
                scheibe(b,ring(f),y+.05,r)
                m=z1-f['h']*f.get('zu',0)
                if m<z1:                                                                               # Rolladen, so weit unten wie auf dem Foto
                    n=max(3,int((z1-m)/.16))
                    for i in range(n):c=z1-(i+1)*(z1-m)/n;b.box(a+.02,e-.02,y-.045,y-.02,c+.006,c+(z1-m)/n-.004,'lack_matt',RL,ohne='Y')
                    b.box(a+.01,e-.01,y-.03,y-.018,m,z1,'lack_matt',srgb('#b9b9b5'),ohne='Y')
                b.box(a-.05,e+.05,-.11 if z0>Z1 else -.05,.10,z0-.04,z0,'metall_matt',GR)
    with b.at(frame((*SW,0),(*(SO-SW),0))):b.rohr((.55,-.13,.0),(.55,-.13,H-.35),.05,'metall_matt',BR,10);b.box(.43,.67,-.24,-.05,H-.42,H-.14,'metall_matt',BR)
    b.poly([(*SW,H-.12),(*SO,H-.12),(*NO,H-.12),(*NW,H-.12)],'kies')
    for p,q in((SW,SO),(SO,NO),(NO,NW),(NW,SW)):                                                       # Bruestung innen
        d=unit(q-p);n=V(-d[1],d[0])*.3;b.poly([(*(q+n),H-.12),(*(p+n),H-.12),(*(p+n),H+.02),(*(q+n),H+.02)],'putz',PU)
    # Glasgeschoss: Dachkante aus dem Luftbild (um die Neigung des Bildes berichtigt), Waende 0,55 m dahinter
    D=[W(*q) for q in((-82.2,-106.2),(-84.7,-99.4),(-82.5,-94.9),(-79.0,-94.1),(-74.4,-96.6),(-72.9,-103.4))];D=D if Polygon(D).exterior.is_ccw else D[::-1]
    I=[np.array(q) for q in Polygon(D).buffer(-.55,join_style=2).exterior.coords[:-1]];I=I if Polygon(I).exterior.is_ccw else I[::-1];zb,zt=H-.12,TOP-.42
    for i in range(len(I)):
        p,q=I[i],I[(i+1)%len(I)];l=float(np.hypot(*(q-p)));m=(p+q)/2;nord=float(unit(V(q[1]-p[1],-(q[0]-p[0])))[1])>.6
        with b.at(frame((*p,0),(*(q-p),0))):
            if nord:b.poly([(0,0,zb),(l,0,zb),(l,0,zt),(0,0,zt)],'putz',PU);continue
            b.box(0,l,-.03,.06,zb,H+.55,'putz',PU);k=max(1,int(round(l/1.15)))                          # Bruestung, darueber Glas zwischen weissen Pfosten
            b.poly([(0,.03,H+.55),(l,.03,H+.55),(l,.03,zt),(0,.03,zt)],'glas_fern',(.9,.93,.95))
            for j in range(k+1):x=min(max(j*l/k,.05),l-.05);b.box(x-.05,x+.05,-.05,.05,H+.55,zt,'lack',srgb('#f1f1ee'))
            b.box(0,l,-.04,.05,zt-.10,zt,'lack',srgb('#f1f1ee'))
    b.prisma(D,zt,TOP,'lack_matt',srgb('#e6e6e2'),oben='kies',unten='lack_matt')
    with b.at(None,'kol'):b.prisma([SW,SO,NO,NW],-1.2,H,'k');b.prisma(I,H-.2,TOP,'k')
    return schreibe(b,'hornung')
if __name__=='__main__':hornung()
