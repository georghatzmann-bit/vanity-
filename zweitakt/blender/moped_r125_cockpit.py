#!/usr/bin/env python3
"""Yamaha R125: Cockpit fuer moped_r125_vorn. Innenblende (steht am Rahmen), Anzeige, obere Gabelbruecke, Stummel, Griffe, Hebel, Schalter, Bremsbehaelter, Zuege.
Masse mm, x rechts, y vorn, z oben, Baulage. Lagen aus kalibrierten Fotos, Formen nach den Cockpitbildern. Gerundete Gussteile als sdf_geo, Aufbau nach moped_ninja_kleid (kopiert und angepasst)."""
import moped_kit as _K
from moped_r125_flaeche import *
from moped_r125_flaeche import _rand
import moped_r125_mass as MA
M1=V3([-1,1,1.]);AF=V3(MA.AF);ST=V3(MA.LK_OBEN,float);RAKE=MA.LENKWINKEL
FU=V3([0,-math.sin(rad(RAKE)),math.cos(rad(RAKE))]);FF=V3([0,math.cos(rad(RAKE)),math.sin(rad(RAKE))]);FR=np.stack([V3([1.,0,0]),FF,FU],1)      # Lenkachse, vor, rechts
def rrect(w,h,r,step=None,c=(0,0)):return _K.rrect(w,h,r,step or (30 if r<=5 else 15),c)
def rev(prof,n=48,*a,**k):r=float(np.asarray(prof,float)[:,0].max());return _K.rev(prof,min(n,14 if r<7 else 20 if r<12 else 28 if r<20 else 40),*a,**k)
def lathe(prof,n=48,r=.6,step=None,**k):return rev(fillet(prof,r,step or (95 if np.ndim(r)==0 and r<=.8 else 48),k.get('closed_prof',False)),n,**k)
def schr(d,pos,n,kopf=None,typ='inbus',m='bruenier',**k):return bolt(d,kopf,typ=typ,**k).xf(aim(n),V3(pos,float)).re(schraube=m,schwarz='plastik')
def aussen(g,mitte):
    """Umlaufsinn so, dass die Flaechen vom Punkt mitte wegzeigen"""
    q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);return g if np.sum(n*(q.mean(1)-V3(mitte)))>0 else g.flip()
def nach(g,d):
    q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0);return g if n@V3(d,float)>0 else g.flip()
def hexa_(sw,z0,z1,b=1.):r=sw/math.sqrt(3);return ext(circle(r,6),z0,z1,b,k=1)
sym_=lambda q:ccw(V3(list(q)+[(-x,y) for x,y in q[::-1] if abs(x)>1e-6]))
# ================================================================ Innenblende: schwarze Schale zwischen Kanzel, Oberteil und Anzeige (rechts, links gespiegelt)
I_=dict(b0=(167,574,946),c6=(183,588,919),c7=(199,605,887),c8=(207,617,859),c0=(212,623,840),T0=(224,620,832),T1=(234,587,816),T2=(230,553,803),T3=(227,512,792),T4=(223,466,787),T5=(219,410,783),T6=(215,356,781),
    b1=(248,577,866),b2=(238,554,851),b3=(228,531,837),b4=(223,507,822),b5=(222,484,807),b6=(217,462,796),b7=(210,410,789),b8=(204,357,787),
    i0=(148,556,930),i1=(214,556,848),i2=(205,532,832),i3=(198,508,816),i4=(192,484,800),i5=(178,452,790),i6=(168,408,786),i7=(160,357,784),
    j0=(118,560,915),j1=(120,545,868),j2=(124,525,838),j3=(130,502,810),j4=(136,478,792),
    n0=(112,572,890),n1=(108,560,850),n2=(108,545,815),n3=(110,520,785),n4=(116,490,770))
def innenblende():
    k=Haut(I_,r=3.,luft=0.,weg=(260,480,700),glatt=.05,h=20.)
    k.f('b0 c6 c7 c8 c0 b1').f('b1 c0 T0 T1 b2').f('b2 T1 T2 b3').f('b3 T2 T3 b4').f('b4 T3 T4 b6 b5').f('b6 T4 T5 b7').f('b7 T5 T6 b8')
    k.f('b0 b1 i1 i0').f('b1 b2 i2 i1').f('b2 b3 i3 i2').f('b3 b4 i4 i3').f('b4 b5 b6 i5 i4').f('b6 b7 i6 i5').f('b7 b8 i7 i6').f('i0 i1 j1 j0').f('i1 i2 j2 j1').f('i2 i3 j3 j2').f('i3 i4 j4 j3')
    k.kante('b0 b1 b2 b3 b4 b5 b6 b7 b8',2.2).kante('b1 c0',3.).kante('i1 i2 i3 i4',9.).kante('i0 i1',9.).rund('c6 c7 c8 T1 T2 T3 T4 T5 i5 i6 j1 j2 j3 b1 b6 b7 i0').gewicht('i0 i1 i2 i3 i4 i5 i6 i7 j0 j1 j2 j3 j4 b5 b6 b7 b8',.5);k.spar=3.8
    p=schale(k,'plastik',umbug=3,t=2.4);return p
def deckel():
    """schwarze Abdeckung hinter dem Gabelrohr: vom Rahmen unter die Tankspitze und an die Oberkante der Seitenverkleidung (bleibt beim Lenken 6 mm hinter dem Rohr)"""
    k=Haut(dict(u0=(92,313,834),u1=(103,290,819),u2=(118,264,803),w0=(176,315,775),w1=(152,288,779),w2=(127,256,786),d0=(92,310,782),d1=(141,311,762),a0=(143,317,797),e0=(147,364,776.5),e1=(203,364,776.5)),r=3.,weg=(120,250,640),glatt=.03,h=16.)
    k.f('u0 u1 u2 w2 w1 w0 a0').f('u0 a0 d1 d0').f('a0 w0 e1 e0').kante('u0 a0',5.).rund('u1 w1');k.spar=4.;return schale(k,'plastik',umbug=3,t=2.2)
# ================================================================ Anzeige: 5-Zoll-Bildschirm unter schwarzem Glas (Glasform aus dem Werksbild entzerrt), haengt am Rahmen
TO=V3(MA.ANZEIGE['mitte'],float);_w=rad(MA.ANZEIGE['kippen']);TN=V3([0,-math.cos(_w),math.sin(_w)]);TU=V3([0,math.sin(_w),math.cos(_w)]);TM=np.stack([V3([1.,0,0]),TU,TN],1)
GLAS=sym_([(0,54.5),(56,54.5),(77,42),(75,12),(62,-37),(49,-49.5),(0,-49.5)])
def _runden(o,r):return ccw(fillet(o,r,12,True))
def _ring(o,h,mat,p):
    """Mantel aus gleich langen Umrissen o[i] in Hoehe h[i]"""
    R=[np.c_[q,np.full(len(q),z)] for q,z in zip(o,h)];g=grid(np.stack(R),False,True);p.add(aussen(g,(0,0,-60)).xf(TM,TO),mat)
def anzeige():
    p=P();ho=lambda g:g.xf(TM,TO);r=[16,20,14,40,13,16];r=[1.]+[24,17,60,40,15]+[1.]+[15,40,60,17,24];o=_runden(GLAS,np.array(r)[:len(GLAS)]);o=ccw(resample(o,72,True));au=lambda d:inset(o,-d)
    p.add(ho(cap(o,0.)),'schwarz')
    q=ccw(V3([(-62.8,-32.65),(62.8,-32.65),(62.8,32.65),(-62.8,32.65)])+[1,8]);g=cap(q,.35);g.UV=(g.V[g.T][:,:,:2]-[1,8])/[125.6,-65.3]+.5;p.add(ho(g),'tacho')
    a,b,c,d=au(1.2),au(3.4),au(4.6),au(5.);e=au(1.);f=au(-9)
    _ring([o,a,b,c,d],[0,1.6,2.4,1.2,-3],'schwarz',p);_ring([d,au(5.),e,f],[-3,-12,-20,-34],'plastik',p);p.add(ho(cap(f,-34,False)),'plastik')
    g=lathe([(7.2,0.),(7.2,.5),(6.4,.8),(0,.8)],28,.3).xf(None,(66.5,36,0));p.add(ho(g),'dekorw') if 0 else None
    p.add(ho(ext(rrect(96,52,8),-58,-33,3,k=1)),'plastik');return p
def anzeigehalter():
    """Gehaeuse um die Anzeige: schraege Seitentaschen, Dach unter der Scheibe, Boden bis zum Lenkkopf (feststehend)"""
    k=Haut(dict(a0=(0,588,936),a1=(60,588,936),a2=(80,582,926),a3=(84,560,892),a4=(76,540,866),b1=(74,612,938),b2=(118,572,932),b3=(126,562,905),b4=(132,556,872),b5=(112,540,840),b0=(0,622,942),o5=(66,526,848),q5=(74,524,822),d2=(150,572,936)),r=3.,weg=(0,700,840),glatt=.03,h=16.)
    k.f('a0 a1 b1 b0').f('a1 a2 b2 b1').f('a2 a3 b3 b2').f('a3 a4 b4 b3').f('a4 o5 q5 b5 b4');k.kante('a1 a2 a3 a4 o5',2.2).kante('b1 b2 b3 b4 b5',5).rund('a2 a3 a4 b2 b3 b4').ecke('a1 b1',6);k.spar=3.;p=schale(k,'plastik',umbug=3,t=2.2).both()
    m=Haut(dict(a0=(0,520,850),a1=(64,522,846),a2=(108,538,838),a3=(112,525,788),b0=(0,505,812),b1=(44,505,812),b2=(66,512,806),c0=(0,525,770),c1=(48,525,768),c2=(80,525,768)),r=4.,sym=True,weg=(0,700,820),glatt=.03,h=18.)
    m.f('a0 a1 b2 b1 b0').f('a1 a2 a3 b2').f('b0 b1 c1 c0').f('b1 b2 a3 c2 c1');m.kante('a1 b2 b1 b0',5.).rund('a1 a2 c1 c2');m.spar=3.2;return p+schale(m,'plastik',umbug=3,t=2.2)
# ================================================================ Obere Gabelbruecke (lenkt), Kappen, Lenkkopfmutter, Zuendschloss
RV=(MA.gabel_y(872)-MA.achse_y(872))*math.cos(rad(RAKE));HX=float(MA.GABEL_X);BRZ=907.;BR=V3([0,MA.gabel_y(BRZ),BRZ],float)-FF*RV                          # Rohre um RV vor der Lenkachse; Oberseite der Bruecke an den Rohren z 907 (Fotos R, L, D: Goldrohr sichtbar bis 893, Sechskant der Kappe oben 935)
def br(x,f,u):return BR+V3([x,0,0])+FF*f+FU*u
def bruecke():
    from shapely.geometry import Point,Polygon,LineString,box
    from shapely.ops import unary_union
    A=lambda x,y,r:Point(x,y).buffer(r,12);f0=RV;T=[A(0,0,22),A(0,f0+24,23)]
    for s in(1,-1):T+=[A(s*HX,f0,32.5),Polygon([(0,f0+22),(s*46,f0+27),(s*78,f0+27),(s*78,f0-24),(s*40,f0-31),(s*14,-14),(0,-14)]),A(s*54,f0+20,9.5)]
    o=unary_union(T).buffer(-5).buffer(9,quad_segs=4).buffer(-4);ko=lambda g:np.asarray(g.simplify(.5).exterior.coords)[:-1];L=[];R=lambda q:ccw(fillet(V3(q),2.2,30,True))
    for s in(1,-1):
        L+=[R([(s*48,f0-16),(s*56,f0-13),(s*48,f0+9),(s*40,f0+13),(s*40,f0-19)]),R([(s*27,f0-23),(s*35,f0-20),(s*35,f0+15),(s*27,f0+17)]),R([(s*4,f0-7),(s*13,f0-7),(s*20,f0+6),(s*20,f0+9),(s*4,f0+3)])]
    p=P();p.add(ext(ccw(ko(o)),-17,0,2.2,[ccw(q) for q in L]+[circle(25.2,22,(s*HX,f0)) for s in(1,-1)],k=1),'bruenier')
    p.add(lathe([(16.5,-34),(16.5,4),(13,5),(0,5)],30,.8),'plastik');p.add(lathe([(17.6,4.6),(17.6,7.4),(16.4,8.4),(0,8.4)],36,.5),'gefraest');p.add(hexa_(25,8.2,17,1.6),'gefraest');p.add(cap(circle(9.8,24),17.02),'gefraest')
    p.add(lathe([(30,-56),(30,-47),(26,-45),(26,-38),(21,-37),(21,-30),(0,-30)],30,1.),'gummi')
    for s in(1,-1):
        c=(s*HX,f0,0);p.add(lathe([(25.1,-8),(25.1,20),(24.4,21.4),(23.5,22.2),(0,22.2)],40,.5).xf(None,c),'gefraest');p.add(hexa_(24,21.8,28.6,1.4).xf(rotm((0,0,1),12*s),c),'gefraest');p.add(cap(circle(10,24),28.62).xf(None,c),'gefraest')
        p+=bolt(6,11,4,typ='inbus',washer=False).re(schraube='bruenier',schwarz='plastik').xf(None,(s*54,f0+20,-.4))
    c=(0,f0+24,0);p.add(lathe([(21,-44),(21,9),(19.6,10.4),(15.5,10.4),(15,9.4),(9.6,9.4),(9.2,8.4),(0,8.4)],36,.7).xf(None,c),'plastik');p.add(lathe([(9,8.3),(9,9.2),(0,9.2)],24,.3).xf(None,c),'stahl')
    M=rotm((0,0,1),14);p.add(ext(rrect(2.2,8,.5),9,20,.3,k=1).xf(M,c),'stahl');g=ext(ccw(fillet(V3([(-5,0),(5,0),(11.5,9),(11.5,20),(6,27),(-6,27),(-11.5,20),(-11.5,9)]),4,18,True)),-3.2,3.2,1.4,[circle(3.2,14,(0,21))],k=1);p.add(g.xf(M@np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1),V3(c)+[0,0,18]),'gummi')
    return p.xf(FR,BR)
# ================================================================ Stummel, Griffe, Hebel, Schalter (Griffsystem: Ursprung GI, x vor, y oben, z nach aussen)
GI=V3(MA.PUNKTE['griff_innen'],float);GE=V3(MA.PUNKTE['griff_ende'],float);GR=unit(GE-GI);GU=unit(V3([0,0,1.])-GR*GR[2]);GF_=np.cross(GU,GR);MR=np.stack([GF_,GU,GR],1);GL=float(np.linalg.norm(GE-GI))
lok=lambda q:(V3(q,float)-GI)@MR
HAND=GI+GR*48
def stummel():
    """Klemmring auf dem Gabelrohr, kraeftiger Gussarm nach vorn aussen, Lenkerrohr (rechts)"""
    r0,r1=br(HX,RV,1),br(HX,RV,18);b0,b1=GI-GR*128,GI-GR*84;mi=GI-GR*106
    def fn(x,y,z):
        d=s_cyl(x,y,z,r0,r1,32.5,2.2);d=smin(d,s_cap(x,y,z,br(HX+14,RV+22,9),mi+V3([-4,-8,-9]),13.5,12.5),10);d=smin(d,s_cyl(x,y,z,b0,b1,17,2.6),6);e=br(HX+8,RV-33,9);d=smin(d,s_cap(x,y,z,e-V3([9,0,0]),e+V3([14,0,0]),9.5,9.5),4)
        d=smax(d,-s_cyl(x,y,z,r0-FU*20,r1+FU*20,25.3,.2),.8);q=br(HX+9,RV-33,9);return smax(d,-s_box(x,y,z,q,(1.1,20,40),.1),.5)
    p=P((sdf_geo(fn,(58,335,845),(196,470,955),2.5,tris=1150),'bruenier',None));p.add(tube([GI-GR*130,GI-GR*20,GI+GR*(GL-14)],11,16),'bruenier')
    e=br(HX+22,RV-33,9);p.add(lathe([(7,-3),(7,4),(6,5),(0,5)],20,.6).xf(aim((1,-.1,0)),e+V3([2,0,0])),'gefraest');return p
def griff():
    """Serien-Griff: Flansch innen, Rautenfeld, glatter Mittelteil mit Rillen, Endgewicht (Griffsystem rechts)"""
    n=20;a=np.arange(n)*2*math.pi/n;L=GL-13;zs=[-24,-23,-20.4,-19,-18];R=[np.full(n,r) for r in(12,23.6,23.6,21,17.4)]
    for z in np.linspace(-16,L-2,28):
        t=(z+16)/(L+14);r=np.full(n,17.2-1.0*math.sin(t*math.pi)*.8);i=int(round(t*27))
        if t<.22:r=r-np.where((np.arange(n)+i)%2==0,.9,0)
        elif t>.3 and t<.9:r=r-np.where(np.isin(np.arange(n)%10,(0,1)),1.1,0)
        zs.append(z);R.append(r)
    zs+=[L-1,L,L+.2];R+=[np.full(n,17.4),np.full(n,16.6),np.full(n,11.)];Q=np.stack([np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1) for z,r in zip(zs,R)]);g=grid(Q,False,True);p=P((aussen(g,(0,0,40)),'gummi',None))
    p.add(lathe([(11,L+.6),(15.2,L+.6),(15.8,L+1.8),(15.6,L+11.5),(14,L+13),(8.5,L+13),(7.6,L+12),(7.2,L+4),(0,L+4)],30,.8),'bruenier');return p
def hebel(brems=True):
    """Hebel mit Kugelende, liegt vor dem Griff (rechts)"""
    q=V3([(190,441,914),(204,443,911),(226,446,901.5),(250,441,891.5),(276,427,878),(306,418.5,861),(334,419.5,847.5),(344,420.6,842.5)]);dz=0 if brems else 14;q=q+[0,8 if not brems else 0,dz];c=spline(q,26);t=np.linspace(0,1,26);b=np.interp(t,[0,.12,.3,.6,1],[13,12.5,9.5,8.2,6.6]);h=np.interp(t,[0,.12,.3,.6,1],[11,12,13.5,12.8,9.5])
    p=P((sweep(c,superell(.5,.5,2.8,14),up=(0,0,1),scale=np.stack([b,h],1)),'bruenier',None));p.add(rev([(9.6*math.cos(x),9.6*math.sin(x)) for x in np.linspace(-math.pi/2,math.pi/2,11)],20).xf(aim((1,0,0)),q[-1]+V3([3.5,.4,-1.6])),'bruenier')
    d=unit(V3([.16,-.10,1.]));M=aim(d);o=q[0]+V3([4,.5,-.8]);p.add(lathe([(11.5,-6.4),(11.5,6.4)],26,1.2).xf(M,o),'bruenier');p.add(cap(circle(10.4,22),6.41).xf(M,o),'bruenier');p.add(cap(circle(10.4,22),-6.41,False).xf(M,o),'bruenier');p+=bolt(6,12,4,typ='inbus',washer=False).re(schraube='bruenier',schwarz='plastik').xf(M,o+d*9.4);return p
RB=V3([146.5,420.5,940.]);_a=unit(V3([.50,-.83,0]));_b=unit(V3([.83,.50,0]));RM=np.stack([_a,_b,V3([0,0,1.])],1);RM=rotm(_b,13)@RM                               # eckiger Bremsbehaelter, laeuft nach hinten leicht ab
def bock(brems):
    """Schelle am Lenkerrohr mit Lagergabel; rechts mit Hauptzylinder und Behaelter"""
    o=lok((194,441.5+(0 if brems else 8),913.2+(0 if brems else 14)));q=lok((139,452,934));w=lok(RB+V3([0,0,-6]))
    def fn(x,y,z):
        d=s_cyl(x,y,z,(0,0,-84),(0,0,-66),17.8,2.4);d=smin(d,s_cap(x,y,z,(13,2,-75),(o[0]-14,o[1],o[2]-2),10.5,8.5),6);d=smin(d,s_box(x,y,z,(-18,2,-75),(7,12,8),2.5),4)
        for k in(-1,1):d=smin(d,s_cyl(x,y,z,o+V3([0,k*9-1.7,0]),o+V3([0,k*9+1.7,0]),12,1.),3)
        if brems:d=smin(d,s_cap(x,y,z,o+V3([-10,4,-10]),q,11.5,10.5),6);d=smin(d,s_cap(x,y,z,(10,10,-80),w,10,9),7)
        return smax(d,-s_cyl(x,y,z,(0,0,-110),(0,0,-40),11.2,.4),.5)
    p=P((sdf_geo(fn,(-34,-30,-150),(120,60,-40),2.6,tris=1000 if brems else 650),'bruenier',None))
    for k in(-1,1):p+=schr(5,(-24.6,2+k*7.5,-75),(-1,0,0),9,k=3.6,washer=False)
    p=p.xf(MR,GI)
    if brems:
        g=ext(rrect(50,31,4.5),-24,20,2.2,k=1);V=g.V.copy();V[:,:2]*=(1+.05*(V[:,2:3]-20)/26);p.add(Geo(V,g.T).xf(RM,RB),'plastik');p.add(ext(rrect(56,35.5,5),20.5,27.5,1.6,k=1).xf(RM,RB),'plastik')
        for x,y in((-21,-11),(21,11)):p+=bolt(4,8,1.2,typ='slot',washer=False).re(schraube='bruenier').xf(RM,RB+RM@V3([x,y,27.4]))
        d=unit(V3([-.62,.77,.12]));c=V3([136,455,935]);p.add(lathe([(0,-12),(10.5,-12),(10.5,-6),(8,-5),(8,0),(12,.8),(12,6.),(9.4,7),(9.4,12),(6.5,13),(6.2,30),(0,30)],24,.7).xf(aim(d),c),'bruenier');p.add(hexa_(15,6,12).xf(aim(d),c),'bruenier')
    return p
def _gehaeuse(o,z0,z1,b=3.2):return P((ext(ccw(fillet(V3(o),9,20,True)),z0,z1,b,k=1),'plastik',None))
def schalter_r():
    """Gasgehaeuse mit rotem Schieber (Not-Aus und Anlasser) auf hohem Block, darunter Raendelrad"""
    p=_gehaeuse([(-24,14),(-14,24),(8,26),(24,14),(26,-12),(14,-28),(-8,-30),(-24,-20)],-48,-23);p+=_gehaeuse([(-52,30),(-42,48),(-22,49),(-6,30),(-2,4),(-22,-22),(-38,-20),(-50,0)],-66,-34,4.)
    n=unit(V3([-.80,.60,0]));M=aim(n,(0,0,1));c=V3([-49.6,39.5,-50]);p.add(ext(rrect(20,24,3),-6,1.8,1.4,k=1).xf(M,c),'plastik');g=ext(rrect(15.5,20,2.4),0,8,1.8,k=2,bot=False);V=g.V.copy();V[:,2]-=np.where(V[:,2]>4,2.4*np.cos(V[:,1]/10*math.pi/2)**2,0);p.add(Geo(V,g.T).xf(M,c),'rot')
    n=V3([-1.,.10,0]);M=aim(n,(0,0,1));c=V3([-50,8,-50]);p.add(ext(rrect(16,20,3),-4,1.6,1.2,k=1).xf(M,c),'plastik');w=np.arange(20)*2*math.pi/20;p.add(ext(ccw(np.stack([(6.6+.5*(np.arange(20)%2))*np.cos(w),(6.6+.5*(np.arange(20)%2))*np.sin(w)],1)),-4,4,.6,k=1).xf(np.stack([V3([0,1.,0]),V3([1.,0,0]),V3([0,0,-1.])],1),c+n*1.5),'gummi')
    for y,z in((40,-37),(-14,-37)):p+=bolt(4,7,1.6,typ='inbus',washer=False).re(schraube='bruenier',schwarz='plastik').xf(aim((-1,.2,0)),(-46 if y>0 else -34,y-4,z))
    p.add(tube([(4,-24,-40),(16,-38,-66),(24,-40,-96)],5.2,10,14),'gummi');return p.xf(MR,GI)
def schalter_l():
    """links (rechts gebaut, gespiegelt): Block mit Fernlicht, Blinkerschieber und Hupe, vorn Lichthupe"""
    p=_gehaeuse([(-24,14),(-14,24),(8,26),(24,14),(26,-12),(14,-28),(-8,-30),(-24,-20)],-40,-23);p+=_gehaeuse([(-46,26),(-34,42),(-10,42),(14,26),(20,-6),(6,-28),(-24,-32),(-44,-14)],-74,-36,4.)
    n=unit(V3([-.78,.62,0]));M=aim(n,(0,0,1));c=V3([-41.5,35,-54]);r=ext(rrect(11,16,3),-2,6.4,1.8,k=2,bot=False)
    for s in(-1,1):p.add(r.xf(M,c+M@V3([1,s*9.5,0])),'gummi')
    n=V3([-1.,-.05,0]);M=aim(n,(0,1,0));c=V3([-46,8,-55]);p.add(ext(rrect(30,14,4),-5,1.2,1.4,k=1).xf(M,c),'plastik');p.add(ext(rrect(12,9,2.6),0,9.5,2.,k=2,bot=False).xf(M,c),'gummi')
    c=V3([-41,-15,-55]);n=unit(V3([-1.,-.35,0]));M=aim(n,(0,1,0));p.add(lathe([(9.5,-4),(9.5,1.4),(7.6,2.),(7.6,5.4),(6.4,6.4),(0,6.8)],26,.7).xf(M,c),'gummi')
    p.add(ext(rrect(22,13,3.4),-2,8,2.,k=1).xf(aim((1,.1,0),(0,1,0)),(17,10,-56)),'gummi');p.add(tube([(0,-26,-60),(14,-40,-74),(24,-42,-100)],5.2,10,14),'gummi');return p.xf(MR,GI)
def kupplungsteil():
    """links: Kupplungszug mit Einsteller am Bock, Bogen zum Lenkkopf (Fahrzeugkoordinaten, links)"""
    o=V3([-152,452,934]);d=unit(V3([.62,.76,.18]));p=P();p.add(lathe([(0,-22),(7,-22),(7,-8),(5,-7),(5,1),(9,1.6),(9,6.4),(5,7),(5,13),(0,13)],22,.6).xf(aim(d),o),'bruenier');p.add(rev([(4.6,12),(4.6,26),(4,27),(0,27)],14).xf(aim(d),o),'stahl')
    p.add(tube(spline(V3([o+d*24,(-112,494,948),(-60,498,935),(-28,474,895),(-26,452,840),(-34,410,800),(-40,372,764)]),22),4.6,10),'gummi');return p
def kabel():
    """zwei Schaltkabel und Bremsschlauch vom rechten Lenker in weitem Bogen vor der Anzeige nach unten, Schlauch links herum"""
    p=P();p.add(tube(spline(V3([(150,398,922),(128,452,950),(92,486,945),(48,492,905),(20,470,850),(10,452,770)]),24),4.8,10),'gummi');p.add(tube(spline(V3([(152,392,915),(128,444,938),(94,476,932),(54,480,892),(28,462,845),(18,450,770)]),24),4.4,10),'gummi')
    d=unit(V3([-.62,.77,.12]));c=V3([136,455,935])+d*28;p.add(tube(spline(V3([c,(106,482,922),(84,474,880),(40,458,820),(-10,456,760),(-44,440,712),(-62,446,664)]),20),5.2,10),'gummi');p.add(rev([(0,0),(6.8,0),(6.8,16),(5.6,18),(0,18)],14).xf(aim((-.2,-.25,-1)),(87,477,888)),'bruenier');return p
def lenker():
    r=hebel(True)+bock(True)+schalter_r();l=(hebel(False)+bock(False)+schalter_l()).mir();return stummel().both()+r+l
def zuege():return kupplungsteil()+kabel()          # Teil der Lenkung, ersetzt die groben Zuege der Technik
