#!/usr/bin/env python3
"""Beta 50 Supermoto: wassergekühlter Zweitakter (Zylinder nach vorn geneigt), Vergaser, Schläuche, Rennauspuff. Maße mm, ausgefedert."""
from moped_beta_technik import *
KWm=V3([0,58,437]);ZA=unit((0,.5,.866));ZQ=V3([0,ZA[2],-ZA[1]]);ZR=np.stack([V3([-1.,0,0]),ZQ,ZA],1)                   # Kurbelwelle, Zylinderachse, quer nach vorn unten
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
def zp(x,q,s):return KWm+ZA*s+ZQ*q+V3([x,0,0])
def zy_(p):return p.mir().xf(ZR*V3([-1,1,1]),KWm)
GEH=[(-134,462),(-128,512),(-92,532),(-20,540),(40,536),(92,510),(130,470),(130,424),(108,390),(84,362),(24,344),(-62,348),(-122,384)]
KUP=[(-122,470),(-92,512),(-20,520),(56,512),(92,482),(112,436),(98,392),(50,362),(-30,360),(-96,388)]
RID=[(-146,440),(-138,486),(-104,506),(-62,498),(-44,470),(-46,404),(-70,382),(-118,384)]
@cached
def gehaeuse():
    """Motorgehäuse aus zwei Hälften mit Trennfuge, Verschraubung, Kupplungsraum rechts, Zündungsdeckel links"""
    G,K,R=V3(GEH),V3(KUP),V3(RID)
    def fn(x,y,z):
        a=np.abs(x);d=smax(s_poly(y,z,G)+6,a-52,7)-0;d=smin(d,smax(s_poly(y,z,G)+1.5,a-8,3),3)                       # Flansch an der Trennfuge
        d=smin(d,smax(s_poly(y,z,K)+3,np.abs(x-68)-33,6),6)                                                             # Kupplungsgehäuse rechts
        r=np.sqrt((y-56)**2+(z-446)**2);d=smin(d,smax(r-70,np.abs(x+66)-30,5),7);d=smin(d,smax(np.sqrt((y-29)**2+(z-363)**2)-22,np.abs(x+62)-26,4),9)                                          # Zündung links
        d=smin(d,smax(np.sqrt((y+97)**2+(z-486)**2)-17,np.abs(x-86)-30,3),6);d=smin(d,smax(np.sqrt((y+85)**2+(z-352)**2)-15,np.abs(x+60)-44,2),8)          # Kickstarter- und Schaltwelle
        d=smin(d,s_cyl(x,y,z,tuple(zp(0,0,46)),tuple(zp(0,0,71)),44,3),12);d=smin(d,s_box(x,y,z,(0,-16,536),(30,24,20),6),12)                              # Zylinderfuß, Ansaugflansch
        d=smin(d,s_cap(x,y,z,(-40,166,412),(40,166,412),13,13),14);d=smin(d,s_cap(x,y,z,(-46,-128,418),(46,-128,418),13,13),8)
        for s in range(-2,4):d=smin(d,smax(np.abs(y-s*26)-2.2,np.maximum(np.abs(x)-44,np.abs(z-352)-12),1.),3)             # Rippen unten
        return d
    return sdf_geo(fn,(-112,-160,322),(122,190,574),3.1,tris=4100,kante=None)
def motorblock():
    p=P((gehaeuse(),'schwarz',dict(b=None,abrieb=.12,oel=.25)))
    G=V3(GEH);c=G.mean(0)
    for i,q in enumerate(G):
        r=c+(q-c)*.93
        if i in(0,1,4,6,8,10,11):p+=bolt(6,10,5,typ='inbus').xf(aim((-1,0,0)),(-8.5,r[0],r[1]))
    # rechter Deckel: runder Kupplungsdeckel mit Schriftfeld, Schrauben
    o=circle(66,72);p.add(ext(o,0,11,3.5,k=2).xf(YZ,(101,-25,437)),'schwarz');p.add(ext(circle(60,64),10.6,13.2,1.4,k=2).xf(YZ,(101,-25,437)),'schwarz');g=text_geo('BETA',FB,21,.9,1.2,.2,True,seg=4);p.add(g.xf(YZ,(114.0,-25,446)),'gefraest');g=text_geo('MOTARD 50',FX,8.4,.7,1.4,0,True,seg=2);p.add(g.xf(YZ,(114.0,-25,428)),'gefraest');p+=sbolt(114,-25,408,8,'inbus')
    for a in(18,75,140,200,262,318):q=V3([-10,438])+V3([math.cos(rad(a))*101,math.sin(rad(a))*70]);p+=sbolt(100.8,q[0],q[1],6,'inbus')
    # Wasserpumpe rechts vorn
    W=V3([100,67,414]);p.add(lathe([(0,0),(33,0),(34,2),(34,14),(28,20),(12,24),(0,24)][1:],36,2.4).xf(aim((1,0,0)),W),'schwarz')
    for a in(20,110,200,290):p+=P((lathe([(6,0),(6,15),(0,15)],12,.6).xf(aim((1,0,0)),W+[0,35*math.cos(rad(a)),35*math.sin(rad(a))]),'schwarz',None))+sbolt(115,67+35*math.cos(rad(a)),414+35*math.sin(rad(a)),5,'inbus')
    p.add(tube([W+[17,0,0],W+[17,22,14],W+[17,52,34]],12,16,fil=12),'schwarz')
    # Kickstarterwelle, Öleinfüllschraube
    p.add(tube([(110,-97,486),(136,-97,486)],8,14),'stahl');p.add(lathe([(0,0),(13,0),(13,8),(11,10),(0,10)][1:],8,.8).xf(aim((1,0,.15)),(99,44,494)),'plastik')
    # links: glatt gewölbter Zündungsdeckel, unten runder Auslauf, Schrauben nur außen herum; flache Kunststofffinne über dem Ritzel
    M=aim((-1,0,0));D=(-95.5,55,446);p.add(rev([(68,0),(68,5.2),(67.2,7),(63,10.6),(54,14.6),(40,18),(22,20.2),(0,20.8)],60).xf(M,D),'schwarz')
    p.add(rev([(21,0),(21,14),(19,17.6),(12,20),(0,20.6)],30).xf(M,(-92,29,363)),'schwarz');p.add(sdf_geo(lambda x,y,z:smax(s_poly(y,z,V3([(14,392),(74,384),(52,358),(10,358)])),np.abs(x+94)-7,3),(-103,2,350),(-85,82,400),3,tris=260),'schwarz')
    g=text_geo('BETA',FB,15,3.0,1.4,.2,True,seg=4);p.add(g.xf(M,(-113.6,48,461)),'gabelalu');g=text_geo('50 SM',FX,7.4,2.2,2.6,0,True,seg=2);p.add(g.xf(M,(-114.4,47,447)),'gabelalu')
    for y,z,x in((117,478,-88),(88,389,-91),(-8,493,-90),(118,452,-50),(-13,412,-88),(40,515,-84)):
        p.add(rev([(7.5,-22),(7.5,0),(6.4,1.2),(0,1.2)],16).xf(M,(x,y,z)),'schwarz');p+=sbolt(x-1.2,y,z,6,'inbus',-1)
    FI=rund([(-130,504),(-138,496),(-117,463),(-94,430),(-69,410),(-49,411),(-37,437),(-40,458),(-57,480)],[5,5,14,14,8,9,14,12,16])
    S_=[rund(q,1.9,30) for q in([(-85,467),(-83,474),(-115,488),(-119,480)],[(-69,456),(-67,462.5),(-101,474),(-104,467)],[(-61,443),(-59,450),(-82,458),(-85,450)],[(-61,428),(-59,435),(-82,442),(-85,434)])]
    p.add(T.platte(FI,3.6,-101,1.3,S_),'plastik');R=V3(FI);p.add(tube(np.stack([np.full(len(R),-99.2),R[:,0]*.985-1.2,R[:,1]*.985+6.9],1)[6:],2.6,8,caps='round'),'plastik')
    for y,z in((-52,424),(-60,472)):p.add(tube([(-52,y,z),(-99.4,y,z)],5.5,12),'schwarz');p+=sbolt(-102.8,y,z,5,'inbus',-1)
    p.add(tube([(-50,-92,440),(-90,-92,440)],9,16),'stahl');p.add(tube([(-96,-85,352),(-122,-85,352)],8,14),'stahl')
    # Ablassschraube, Halteohren
    p+=bolt(14,20,8).xf(aim((0,0,-1)),(20,-20,341));p.add(rev([(13,-46),(16,-46),(16,46),(13,46)],20).xf(aim((1,0,0)),(0,166,412)),'gummi');p.add(tube([(-60,166,412),(60,166,412)],6,12),'stahl');return p
@cached
def _zylinder(b):
    """glatter Wassermantel mit Fußflansch, Auslassstutzen und kleinem Schild links; lokal z = Zylinderachse, y = vorn unten"""
    def fn(x,y,z):
        d=smax(s_box(x,y,z,(0,0,104),(44.5*b,42.5*b,38),17),np.abs(z-104)-36,3);d=smin(d,s_box(x,y,z,(0,0,74.5),(48,46,4.5),5),5);d=smin(d,s_cyl(x,y,z,(0,34,92),(0,62,90),21,3),9);d=smin(d,s_box(x,y,z,(0,58,90),(29,4,17),4),3);d=smin(d,s_cyl(x,y,z,(0,0,134),(0,0,140),49*b,2),7)
        d=smin(d,s_box(x,y,z,(44.6*b,-4,108),(1.9,17,13),1.6),1.)
        return smax(d,-s_cyl(x,y,z,(0,40,91),(0,70,90),13.6,.5),.6)
    return sdf_geo(fn,(-62,-60,66),(62,70,144),2.8,tris=2300)
@cached
def _kopf_(b):
    """großer runder Kopf mit einer Stufe, Kerzendom und zwei Wasserstutzen"""
    def fn(x,y,z):
        r=np.sqrt(x*x+y*y);d=smax(r-49*b,np.abs(z-150)-9,3.5);d=smin(d,smax(r-40*b+np.clip(z-158,0,20)*.55,np.abs(z-163)-8,4),5);d=smin(d,s_cyl(x,y,z,(0,0,165),(0,0,178),17,3),6);d=smin(d,s_cyl(x,y,z,(20,24,162),(26,34,180),12,2),5);return smin(d,s_cyl(x,y,z,(-24,-20,162),(-30,-24,178),12,2),5)
    return sdf_geo(fn,(-60,-60,138),(60,60,190),2.7,tris=1900)
def zylinder(v='stock'):
    b={'stock':1.,'60':1.02,'70':1.05,'90':1.08,'125':1.11}[v];m,k={'stock':('zinkguss','zinkguss'),'60':('motor','zinkguss'),'70':('motor','motor'),'90':('motor','gefraest'),'125':('motor','rot')}[v];p=P((_zylinder(b),m,dict(b=None,oel=.2)),(_kopf_(b),k,None),(rev([(48.6*b,140),(49.8*b,140.3),(49.8*b,141.4),(48.6*b,141.7)],40),'stahl',None))
    for i in range(6):a=rad(i*60+30);p+=bolt(7,11,6,typ='mutter',ueber=3).xf(t=(44.4*b*math.cos(a),44.4*b*math.sin(a),158.6))
    for x in(-20,20):p+=bolt(7,11,6,typ='mutter',ueber=4).xf(aim((0,1,-.06)),(x,61.6,102 if x>0 else 78))
    for x in(-38,38):p+=bolt(7,11,6,typ='mutter',ueber=3).xf(t=(x,-39,79))
    p.add(lathe([(12,177),(12,183),(10,184),(8,186),(8,198),(0,198)],6,.5),'stahl');q=zy_(p)
    e=zp(0,0,192);d=ZA;q.add(tube([e,e+d*30],[10,9],16),'gummi');q.add(tube(spline([e+d*26,e+d*40+[4,-4,4],e+[26,-24,66],V3([34,118,704])],20),4,10),'gummi');q.add(rev([(9,24),(11.5,26),(11.5,38),(8,41),(0,41)],18).xf(aim(ZA),e),'gummi')
    if v!='stock':q.add(text_geo({'60':'60','70':'70 CUP','90':'90','125':'125'}[v],FB,13,1.,.6,.2,True).xf(np.stack([V3([0,.743,-.669]),ZA,V3([1.,0,0])],1),zp(46*b+1.6,2,108)),'gefraest')
    return q
VA,VE=V3([0,-24,556]),V3([4,-70,630])
def vergaser(v='stock'):
    """Flachstromvergaser am Membrankasten, Achse steigt nach hinten; Gummiflansch, Schwimmerkammer, Schieberdeckel mit Zug"""
    k={'stock':1.,'19':1.08,'21':1.16,'28':1.32}[v];m={'stock':'bruenier','19':'motor','21':'gefraest','28':'schwarz'}[v];d=unit(VE-VA);u=unit(np.cross([1.,0,0],d));u=u if u[2]>0 else -u;R=np.stack([V3([1.,0,0]),u,d],1);R=R if np.linalg.det(R)>0 else np.stack([V3([-1.,0,0]),u,d],1);c=VA+d*46;p=P();r0=13*k
    def fn(x,y,z):
        a=s_cyl(x,y,z,(0,0,-28),(0,0,30),17*k,2);a=smin(a,s_cyl(x,y,z,(0,-6*k,0),(0,40*k,0),16.5*k,2),5);a=smin(a,s_box(x,y,z,(0,-26*k,0),(21*k,16*k,22),5),6);a=smin(a,s_box(x,y,z,(0,-9*k,0),(23*k,3,24),3),2);a=smin(a,s_cyl(x,y,z,(18*k,4,8),(28*k,4,8),5,1),3);return smax(a,r0-np.sqrt(x*x+y*y)-0*z,.6)
    p.add(sdf_geo(fn,(-34*k,-46*k,-32),(34*k,44*k,34),2.5,tris=2600),m);p.add(lathe([(17.6*k,38*k),(18.4*k,38*k),(18.4*k,47*k),(12,50*k),(5,51*k),(5,57*k),(0,57*k)],8 if v=='stock' else 30,.8).xf(aim((0,1,0))),'schwarz')
    for x in(-15,15):p+=bolt(4,7,3,typ='slot',washer=False).xf(aim((0,-1,0)),(x*k,-41.6*k,12))
    p.add(rev([(0,-49*k),(6,-49*k),(6,-41*k)],8).xf(aim((0,1,0))),'messing');q=p.xf(R,c)
    q+=huellen([VA-d*8,VA+d*2,c-d*22],19*max(1,k*.9),'gummi',True,8);e=c+u*56*k
    q+=zug([e,e+u*22,V3([20,-26,706]),V3([30,40,712])],2.6,20,'gummi',False);q.add(tube(spline([c+R@V3([24*k,4,8]),c+R@V3([40*k,0,0]),V3([52,-90,640]),V3([48,-60,712])],20),3.4,9,caps=None),'gummi');q.add(tube(spline([c+R@V3([0,-46*k,0]),V3([30,-62,566]),V3([38,-112,534]),V3([42,-128,498])],18),2.6,8),'gummi');return q
def sportfilter():
    d=unit(VE-VA);c=VA+d*76;p=P((tube(spline([c,c+d*24,c+d*44+[26,-12,0]],14),[(0,19),(1,22)],20),'gummi',None));return p+cone_filter().xf(rotm((0,0,1),32),c+d*44+[30,-10,2]).re()
def wasserschlaeuche():
    """Schläuche: Kopf - Kühler oben (beide Seiten), Kühler unten - Pumpe, Überlauf"""
    p=P()
    A=zp(-26,34,179);da=unit(ZA*18+ZQ*10+V3([-6,0,0]));p+=huellen([A-da*4,A+da*22,V3([-46,214,650]),V3([-58,240,720]),V3([-66,266,806]),V3([-66,290,826])],12.4,'gummi',True,28)
    B_=zp(30,-24,177);db=unit(ZA*16+ZQ*-4+V3([6,0,0]));p+=huellen([B_-db*4,B_+db*22,V3([48,170,672]),V3([62,216,740]),V3([70,268,810]),V3([70,292,826])],12.4,'gummi',True,28)
    b=V3([117,119,448]);p+=huellen([b-[0,10,7],b+[-6,14,12],V3([92,165,488]),V3([82,196,522]),V3([82,238,596]),V3([78,268,650]),V3([76,276,668])],11.5,'gummi',True,31)
    p+=huellen([V3([-72,276,668]),V3([-70,268,646]),V3([-58,256,612]),V3([-20,248,596]),V3([30,252,612]),V3([66,264,640]),V3([74,276,668])],12.4,'gummi',True,31)
    p+=huellen([V3([-60,306,843]),V3([-60,296,864]),V3([-60,284,882])],14,'schwarz',False,6);p.add(tube(spline([V3([-66,262,884]),V3([-84,248,850]),V3([-92,252,700]),V3([-82,230,570]),V3([-76,196,470])],36),3.,8),'gummi')
    for y,z,x in((252,700,-89),(238,604,-81)):p+=kabelbinder((x,y,z),(0,.1,1),4.,2.2,'plastik',(-1,0,0))
    return p
def raumfuellung():
    """zwischen Motor und Tank: stehender schwarzer Zylinder, Steuergerät, Halter, Kabel und dünne Schläuche"""
    p=P();a,b=V3([-40,13,584]),V3([-40,4,691]);d=unit(b-a);M=aim(d);L=float(np.linalg.norm(b-a));p.add(rev([(0,0),(17,0),(20.6,2.6),(21,6),(21,24),(22.6,25),(22.6,31),(21.6,32),(21.6,L-20),(20,L-17),(20,L-9),(17,L-5),(0,L-5)],32).xf(M,a),'schwarz')
    p.add(rev([(9.5,L-6),(9.5,L+8),(8,L+10),(0,L+10)],18).xf(M,a),'motor');p.add(ext(rrect(46,17,3),-1.6,1.6,.7,k=1).xf(np.stack([V3([0,1.,0]),V3([1.,0,0])*-1,V3([0,0,1.])],1),(-42,6,705)),'gabelalu')
    for y in(-12,24):p+=bolt(6,10,4,typ='inbus').xf(t=(-42,y,706.6));p.add(tube([(-42,y,703.4),(-50,y,722),(-62,y-8,738)],4,8,fil=8),'schwarz')
    p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(22,54,640),(22,27,40),5),s_box(x,y,z,(22,54,604),(17,20,9),2),3),(-4,22,590),(48,86,684),3.4,tris=520),'plastik')
    for i in range(5):p.add(ext(rrect(3,62,1),0,1.8,.5,k=1).xf(aim((-1,0,0)),(.2,36+i*9,642)),'plastik')
    for x,y in((12,46),(24,56),(32,64)):p.add(tube(spline([V3([x,y,598]),V3([x-4,y-2,578]),V3([x-30,y-18,566]),V3([-60,2,566])],16),2.2,7),'gummi')
    p.add(tube([(10,82,662),(4,108,690),(4,118,722)],5,8,fil=10),'schwarz')
    p.add(tube(spline([V3([-40,16,590]),V3([-38,22,572]),V3([-24,34,562]),V3([-10,12,566]),V3([0,-14,566])],24),5,10),'gummi');p.add(tube(spline([V3([-45,20,704]),V3([-58,60,690]),V3([-54,96,640]),V3([-40,128,612]),V3([-36,150,604])],26),2.6,7),'gummi')
    p.add(tube(spline([V3([-30,-14,706]),V3([-26,-40,694]),V3([-30,-66,668]),V3([-36,-70,640]),V3([-30,-62,612])],24),2.2,7),'gummi');p.add(ext(rrect(16,12,2),-9,9,1,k=1).xf(aim((0,.5,.86)),(-34,-70,650)),'dekorw')
    for q,d,r in((V3([-74,-10,560]),(-26,-90,120),5.),(V3([-58,60,690]),(-2,68,-60),3.)):p+=kabelbinder(q,unit(d),r,2.4,'plastik',(-1,0,0))
    return p
def zuendung():
    """Zündspule, Regler, Kabelbaum entlang des Rahmens"""
    p=P();p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(34,86,706),(11,26,14),4),s_cyl(x,y,z,(34,96,706),(34,120,700),7,1),3),(20,56,688),(50,126,724),2.8,tris=500),'schwarz');p.add(ext(rrect(40,34,4),0,16,1.4,k=1).xf(aim((-1,0,0)),(-93,-212,622)),'plastik');p+=plz([(-128,626),(-150,588),(-236,598),(-236,642),(-176,648)],-91,3,'schwarz',.7,r=6);p+=bolt(5,9,3,typ='inbus').xf(aim((-1,0,0)),(-109,-212,622))
    p.add(tube(spline([V3([-52,30,520]),V3([-74,-10,560]),V3([-78,-60,640]),V3([-58,-52,700]),V3([-40,60,722]),V3([-34,240,800]),V3([-30,330,940]),V3([-22,356,1010])],44),4.6,8),'gummi')
    p.add(tube(spline([V3([-60,-140,470]),V3([-86,-170,570]),V3([-90,-230,660]),V3([-80,-300,810]),V3([-60,-560,884]),V3([-20,-800,918])],32),3.8,8),'gummi');return p
# ================================================================ Rennauspuff: roher Stahl, Schweißringe, Anlassfarben, kurzer schwarzer Endtopf
AUS=zp(0,62,90)                                                                   # Weg und Radien aus beiden Fotos gerechnet
AW=[AUS,AUS+ZQ*16,V3([-31,226,474]),V3([-110,256,474]),V3([-147,258,402]),V3([-89,259,340]),V3([-21,260,344]),V3([15,259,361]),V3([48,254,383]),V3([85,249,415]),V3([130,235,466]),V3([153,196,517]),V3([147,124,565]),V3([134,80,588]),V3([112,30,599]),V3([82,-30,607]),V3([60,-80,610]),V3([54,-118,610]),V3([54,-152,614]),V3([60,-196,613]),V3([92,-236,609]),V3([124,-264,599]),V3([144,-292,596]),V3([150,-318,604]),V3([150,-346,628])]
AB=Bahn(AW,glatt=9)
ET0,ET1=V3([150,-322,608]),V3([150,-594,835]);ED=unit(ET1-ET0)
def hitze(b,lo,hi,J=(),k=.0):
    def f(V):
        x=b.weg(V);t=np.clip(x/b.l,0,1);h=lo+(hi-lo)*t
        if len(J):h=np.maximum(h,(.62-.25*t)*np.exp(-(np.min(np.abs(x[:,None]-V3(J)[None]),1)/8.)**2))
        return np.clip(h+.05*np.sin(V[:,0]*.13+V[:,2]*.09)+.03*np.sin(V[:,1]*.21),0,.95)
    return f
def wig(b,s,r):
    """geschuppte Rundnaht, sparsam vernetzt"""
    n=max(14,min(36,int(round(2*math.pi*r/7.))))*2;a=np.arange(n+1)*2*math.pi/n;R=np.where(np.arange(n+1)%2,1.15,1.9);return tube(np.stack([r*np.cos(a),r*np.sin(a),0*a],1),R,4,caps=None,exakt=True).xf(b.M(s),b.p(s))
def _aw(i):return float(AB.weg(V3([AW[i]]))[0])
AS=[_aw(8),_aw(10),_aw(11),_aw(12),_aw(13)]                                                        # Ende Bogen, Bauch vorn, dickste Stelle, Gegenkonus, Rohr
APR=[(0,15.5),(_aw(3),17.),(_aw(5),20.),(_aw(6),25.),(_aw(7),29.),(AS[0],34.),(_aw(9),42.),(AS[1],53.),(AS[2]-14,57.),(AS[2]+16,57.),(AS[3],50.),(AS[4]-14,40.),(AS[4]+12,22.),(AS[4]+34,13.4),(AB.l,13.4)]
_apk=PchipInterpolator([q[0] for q in APR],[q[1] for q in APR])
def ar(x):return float(_apk(np.clip(x,0,AB.l)))
def _rohrs(s0,s1,n,ds):
    s_=np.unique(np.concatenate([np.arange(s0,s1,ds),[s1]]));return tube(V3([AB.p(x) for x in s_]),[ar(x) for x in s_],n,caps='flat',exakt=True)
def _dreck(V,N=None):
    """Schmutz: unten und vorn am Bogen dunkel"""
    x=AB.weg(V);c=np.stack([np.interp(x,AB.L,AB.c[:,k]) for k in range(3)],1);n=V-c;n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;return np.clip(.24-.42*n[:,2]+.22*np.clip((430-V[:,2])/130,0,1)+.10*np.sin(V[:,0]*.07+V[:,1]*.05)*np.sin(V[:,2]*.09),.06,.92)
def _russ(V,N=None):
    """eingebrannter Ruß und Öl: wolkig über den ganzen Auspuff, unten dichter, über 0,5 fast schwarz"""
    x=AB.weg(V);c=np.stack([np.interp(x,AB.L,AB.c[:,k]) for k in range(3)],1);n=V-c;n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;return np.clip(.52-.18*n[:,2]+.17*np.sin(V[:,0]*.052+V[:,1]*.031+.8)*np.sin(V[:,2]*.061+V[:,1]*.027)+.06*np.sin(V[:,1]*.13+V[:,2]*.17),.20,.95)
def _anlauf(lo,hi,J=(),k=.34):
    """bronzener Anlauf, zu den Nähten J (Weg in mm) hin rostiger"""
    f=_rost(lo,hi)
    def g(V):x=AB.weg(V);return np.clip(f(V)+(k*np.exp(-(np.min(np.abs(x[:,None]-V3(J)[None]),1)/11.)**2) if len(J) else 0),0,.95)
    return g
def _rost(lo,hi):return lambda V:np.clip(lo+(hi-lo)*(.5+.5*np.sin(V[:,0]*.055+1.3)*np.sin(V[:,1]*.047+V[:,2]*.06))+.05*np.sin(V[:,0]*.31+V[:,2]*.27),0,.8)
KN=AS[0]-6.
def kruemmer():
    """Bogen vorn herum: fast schwarz verbrannt, eine Längsnaht mit etwas Rost, Schelle am Zylinder; geht glatt in den Kegel über"""
    p=P((_rohrs(0,KN,24,13.),'bruenier',dict(b=None,oel=lambda V,N=None:np.clip(_russ(V)-.10,0,.9))))
    p.add(ext(rund([(-31,-15),(31,-15),(31,15),(-31,15)],9,20),0,7,1,[circle(13,20)],k=1).xf(aim(ZQ,(1,0,0))@rotm((0,0,1),0),AUS+ZQ*1),'stahl')
    x=np.linspace(40,KN,44);p.add(T.naht(V3([AB.lage(t,205,ar(t)+.1)[0] for t in x]),1.1,5,.3,8.),'grauguss',dict(b=.9,oel=.30));return p
def flachring(x,b=3.4,h=.9,n=44):
    r=ar(x);return rev([(r-.8,-b),(r+h*.4,-b),(r+h,-b*.5),(r+h,b*.5),(r+h*.4,b),(r-.8,b)],n).xf(AB.M(x),AB.p(x))
def bauch():
    """Resonanzkörper dunkel anthrazitbraun verbrannt mit bronzenem Anlauf, Rost an den Nähten, drei flache Ringe in der Mitte; Rohr innen am Rahmen vorbei zum kurzen mattschwarzen Endtopf"""
    J=[AS[1]+6,(AS[1]+AS[2])/2+8,AS[2]+18];p=P();dk=dict(b=_anlauf(.22,.55,[KN,J[0]]),oel=_russ)
    p.add(_rohrs(KN-3,J[0],36,11.),'grauguss',dk);p.add(_rohrs(J[0],J[2],36,11.),'heiss',dict(b=lambda V:_rost(.42,.58)(V),oel=lambda V,N=None:np.clip(_russ(V)+.12,.46,.9)));p.add(_rohrs(J[2],AS[4]+30,34,10.),'grauguss',dict(b=_anlauf(.30,.62,[J[2],AS[4]+12]),oel=lambda V,N=None:np.clip(_russ(V)-.04,.2,.9)));p.add(_rohrs(AS[4]+28,AB.l-4,16,14.),'bruenier')
    for x in J:p.add(flachring(x,n=40),'grauguss',dict(b=.85,oel=.30))
    p.add(flachring(KN,1.6,1.0,26),'grauguss',dict(b=.9,oel=.34))
    x=np.linspace(KN+20,AS[4]-10,44);p.add(T.naht(V3([AB.lage(t,165,ar(t)+.1)[0] for t in x]),1.3,5,.3,8.),'grauguss',dict(b=.9,oel=.28))
    # Gummilager zwischen Bauch und linkem/rechtem Rahmenrohr
    a=V3([62,181,466]);q=AB.p(AS[1]);d=unit(a-q);e=q+d*(ar(AS[1])-2);p.add(tube([e,e+d*7],[13,11],18),'grauguss',dict(b=.5,oel=.5));p.add(tube([e+d*5,a],8.5,16),'gummi');p.add(rev([(12,-1.6),(12,1.6),(5,1.6)],18).xf(aim(d),e+d*7),'stahl')
    # Endtopf: glatt, mattschwarz, leicht kantig, ohne Schellen
    M=aim(ED,(1,0,0));L=float(np.linalg.norm(ET1-ET0));sec=lambda k,t:np.concatenate([superell(37.5*k,36.5*k,2.75,40),np.full((40,1),t)],1)
    G=grid(np.stack([sec(.40,-9),sec(.46,-5),sec(.80,2),sec(.93,8),sec(1.0,16),sec(1.0,30),sec(.985,31.2),sec(.985,33),sec(1.0,34.2)]+[sec(1.0,t) for t in np.linspace(60,L-34,5)]+[sec(1.0,L-24),sec(.96,L-14),sec(.84,L-5),sec(.70,L-1),sec(.55,L)]),False,True);G=G if _vol(G)>0 else G.flip();p.add(G.xf(M,ET0),'kasten')
    p.add(rev([(21.4,L-.4),(18.4,L+1.2),(17.4,L+9),(16.2,L+9),(15.8,L),(15.8,L-60)],30).xf(M,ET0),'schwarz');p.add(rev([(15.9,L-60),(0,L-60)],24).xf(M,ET0),'gummi')
    for w in(20,200):c=ET0+ED*22+M@V3([37.4*math.cos(rad(w)),36.6*math.sin(rad(w)),0]);p+=bolt(5,8.6,2.6,typ='inbus',washer=False).xf(aim(M@V3([math.cos(rad(w)),math.sin(rad(w)),0])),c)
    # zwei Halter nach innen zum Heckrahmen
    for t,b in((112,V3([87,-368,690])),(L-52,V3([79,-512,806]))):
        a=ET0+ED*t+V3([-36,0,0]);m=(a+b)/2;p.add(tube([a,m,b],[8,7,7],12),'schwarz');p.add(rev([(12,-3),(12,3),(6,3)],18).xf(aim((1,0,0)),a+V3([-2,0,0])),'plastik');p+=bolt(8,13,6,typ='hex').xf(aim(unit(a-b)),b+unit(a-b)*2)
    return p
def auspuff_ende():return ET1,ED
