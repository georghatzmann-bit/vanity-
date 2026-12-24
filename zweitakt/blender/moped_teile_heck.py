#!/usr/bin/env python3
"""Teile-Bausatz, Heck: Kennzeichenhalter, Kennzeichen, Ruecklichter, Blinker, Gepaecktraeger/Koffer, Spoiler."""
from moped_teile_lib import *
# ================================================================ Kennzeichen
KW_,KH=101.,130.                                        # Versicherungskennzeichen (B x H)
def schild_blech(w,h,r,lx,lz,bauch):
    """Kennzeichenblech: Mitte Vorderseite = Ursprung, Schrift nach hinten (-y), z oben. Schraubloecher bei (+-lx, lz)"""
    p=P();o=ccw(rrect(w,h,r,18));rnd=2.6
    # Vorderseite: aussen flacher Falz, dann gepraegter Rand (Rest der Praegung macht der Shader)
    ringe=[(0,-.9),(0,-.15),(.35,.10),(1.6,.10)];R=[inset(o,d) if d else o for d,_ in ringe]
    Q=np.stack([np.concatenate([q,np.full((len(q),1),z)],1) for q,(_,z) in zip(R,ringe)],1);g=grid(Q,True,False)
    m=11;xs=np.linspace(-w/2+1.6,w/2-1.6,m);f=[]
    def woelb(V):V=V.copy();V[:,2]+=bauch*(1-(V[:,0]/(w/2))**2);return V
    from shapely.geometry import Polygon,box
    pg=Polygon(R[-1])
    for i in range(m-1):
        s=pg.intersection(box(xs[i],-h,xs[i+1],h))
        if s.area>.1:f.append(cap(ccw(V3(s.exterior.coords)[:-1]),.10))
    fr=join([g]+f);fr=Geo(woelb(fr.V),fr.T);fr=clean(fr,1e-3);fr.UV=fr.V[fr.T][:,:,:2]*[1/w,-1/h]+.5;p.add(fr,'schild')
    b=cap(o,-.9,False);bb=[]
    for i in range(m-1):
        s=Polygon(o).intersection(box(-w/2+w*i/(m-1),-h,-w/2+w*(i+1)/(m-1),h))
        if s.area>.1:bb.append(cap(ccw(V3(s.exterior.coords)[:-1]),-.9,False))
    b=join(bb);b=Geo(woelb(b.V),b.T);p.add(b,'alu')
    for sx in(-1,1):
        z=bauch*(1-(lx/(w/2))**2);p+=bolt(5,10.5,2.6,typ='slot').xf(t=(sx*lx,lz,z+.1))
    return p.xf(HINT)
def kennzeichen_blech_klein():return schild_blech(KW_,KH,8,20,54,1.8)
def kennzeichen_blech_gross():return schild_blech(180.,200.,10,42,84,2.2)
def _traeger(b=60,zu=28,ho=58,rinne=True,m='schwarz',sicken=True):
    """T-foermiges Trageblech mit Rinne, Schweissmuttern und Sicken (Ebene des Kennzeichens; z=0 = Kennzeichenrueckseite, nach hinten offen)"""
    p=P();o=fillet([(-b,-68),(b,-68),(b,-42),(zu,-42),(zu,ho),(-zu,ho),(-zu,-42),(-b,-42)],[1.5,1.5,3,7,8,8,7,3],18,True)
    p.add(ext(o,-3.4,-1.9,.5,[circle(2.8,12,(s*20,54-1)) for s in(-1,1)] if ho>55 else (),k=1),m)
    if rinne:p.add(sweep(fillet([(0,-60,-2.65),(0,-69,-2.65),(0,-71.2,-.6),(0,-69,1.9),(0,-60.5,1.9)],2.4,20),rrect(b*2,1.5,.5,60),up=(1,0,0)).xf() if 0 else band([(0,-61,-2.65),(0,-71.6,-2.65),(0,-71.6,2.0),(0,-61,2.0)],b*2,1.5,(1,0,0),2.1),m)
    if ho>55:
        for s in(-1,1):p+=bolt(5,8.5,4,washer=False,typ='mutter').xf(aim((0,0,-1)),(s*20,53,-3.4))
    if sicken:
        for s in(-1,1):p.add(ext(rrect(6,min(ho,58)+22,2.9,20,(s*11,(ho-52)/2-4)),0,1.5,1.3,k=2,bot=False).xf(aim((0,0,-1)),(0,0,-3.3)).xf(V3([[-1,0,0],[0,1,0],[0,0,1.]]) if 0 else None),m)
    return p
def halter_stock():
    """Der echte Simson-Halter: Buegel aus Bandstahl greift seitlich um die Kotfluegelspitze (Schrauben des Spritzlappens),
    davor punktgeschweisst das T-Blech mit umgelegter Rinne; Kennzeichen steht in der Rinne und ist oben zweimal verschraubt."""
    p=P();n=unit((0,-1,.11));M=aim(n,(0,0,1));C=V3([0,-40,51.]);p+=_traeger().xf(M,C);z=C[2]-55
    yb=C[1]+(-n[1])*4.6 if 0 else C[1]+5.6-(z-C[2])*.11*-1
    yb=C[1]+4.6+.11*55*-1+1.2
    q=[(61,48,z+3),(61,18,z+3),(56.5,2,z),(56.5,yb,z)];w=[(-x,y,h) for x,y,h in q][::-1];p.add(band(q+w,22,2.0,(0,0,1),4.5),'schwarz')
    for s in(-1,1):
        a=V3([s*62,34,z+3]);p+=schraube(a,(s,0,0),n=6);p+=schraube(a-[s*7.5,0,0],(-s,0,0),'mutter',n=6)
        p.add(ext(circle(13.5,20,(0,0)),-1,1,.4).xf(aim((s,0,0)),(s*63.5,48,z+3)),'schwarz') if 0 else None
    for x in(-44,-22,0,22,44):p.add(rev([(3.4,0),(3.0,.55),(1.4,.35),(0,.3)],14).xf(aim((0,1,0)),(x,yb+1.0,z)),'schwarz')
    return p,C,n
def halter_kurz():
    """Kurzer gefraester Halter direkt unter dem Ruecklicht, Kennzeichen schraeg gestellt, eigene LED-Leuchte"""
    p=P();n=unit((0,-1,.50));M=aim(n,(0,0,1));C=V3([0,-96.5,-140.]);o=fillet([(20,-6),(20,-50),(-4,-84),(-30,-108),(-44,-160),(-60,-196),(-72,-190),(-58,-104),(-34,-78),(6,-60),(7,-6)],[4,14,22,30,30,6,6,24,20,6,4],12,True)
    for s in(-1,1):p.add(platte(o,5,s*20,1.1,[circle(4.6,16,(-24,-84)),circle(6.2,18,(-42,-112)),circle(4.8,16,(-51,-140))]),'alu')
    for y,z in((13,-16),(13,-40)):p.add(rev([(4,-18),(4,18)],14).xf(AX,(0,y,z)),'stahl')
    p.add(platte(rrect(50,52,5),4,-10,1,[circle(3.2,12,(s*15,v)) for s in(-1,1) for v in(-14,14)],aim((0,-1,0))).xf(t=(0,0,-22)) if 0 else ext(rrect(50,52,5),0,4,1).xf(aim((0,1,0)),(0,7,-26)),'schwarz')
    for s in(-1,1):
        for v in(-14,14):p+=schraube((s*9,11,-26+v),(0,1,0),n=5,typ='inbus')
        for (y,z) in((-16,-82),(-44,-126)):p+=schraube((s*22.6,y-6,z-4),(s,0,0),n=5,typ='inbus',washer=False)
    L=P();L.add(ext(rrect(86,122,9,18),-5.4,-1.9,1,[circle(3,12,(x,53)) for x in(-20,20)]+[rrect(9,44,4.4,20,(x,-14)) for x in(-26,0,26)],k=1),'schwarz')
    for x in(-20,20):L+=bolt(5,8.5,4,washer=False,typ='mutter').xf(aim((0,0,-1)),(x,53,-5.4))
    L.add(ext(rrect(58,13,5),-6,16,2,k=2).xf(t=(0,72,0)),'schwarz');L.add(ext(rrect(48,8,3),-1,1.4,.6,k=1).xf(aim((0,-1,0),(0,0,1)),(0,65,6)),'dekor');p+=L.xf(M,C);return p,C,n
def halter_seitlich():
    """Seitlich am linken Schwingenende: gefraester Alu-Ausleger unter der Achsmutter"""
    p=P();n=unit((0,-1,.14));M=aim(n,(0,0,1));C=V3([-68,-132,58.])
    o=fillet([(20,-17),(20,17),(-30,30),(-96,72),(-118,84),(-124,40),(-110,18),(-52,-6)],[17,17,30,20,8,8,24,30],12,True)
    p.add(platte(o,6,-15,1.4,[circle(6.4,18,(2,0)),fillet([(-34,2),(-30,18),(-62,38),(-74,34),(-56,10)],5,20,True),fillet([(-84,28),(-78,46),(-104,64),(-108,44)],5,20,True)]),'alu')
    p.add(lathe([(6.6,-11),(12,-11),(12,0),(6.6,0)],22,.6,closed_prof=True).xf(AX,(-0.5,2,0)),'stahl');p+=bolt(12,19,10,typ='mutter').xf(aim((-1,0,0)),(-18.5,2,0))
    T=P();T.add(ext(fillet([(-46,-50),(56,-50),(56,46),(30,58),(-46,58)],[8,4,4,14,8],18,True),-5.4,-1.9,1,[circle(3,12,(x,53)) for x in(-20,20)]+[rrect(44,9,4.4,20,(-4,v)) for v in(-26,-4,18)],k=1),'schwarz')
    for x in(-20,20):T+=bolt(5,8.5,4,washer=False,typ='mutter').xf(aim((0,0,-1)),(x,53,-5.4))
    T.add(ext(rrect(62,14,6),-6,17,2,k=2).xf(t=(0,75,0)),'alu');T.add(ext(rrect(50,9,3),-1,1.4,.6,k=1).xf(aim((0,-1,0),(0,0,1)),(0,67.6,6)),'dekor');p+=T.xf(M,C)
    w=[C+M@V3([54,-46,-6]),C+M@V3([54,46,-6])];p.add(ext(rrect(14,92,3),-3,3,1).xf(AX@rotm((0,0,1),0),(-15+6,-126,61)) if 0 else band([(-15,-112,60),(-15,-127,60),(-34,-127,60)],70,4,(0,.14,1),5),'alu')
    for v in(-20,20):p+=schraube((-11.6,-116,60+v),(1,0,0),n=5,typ='inbus')
    p.add(tube(spline([C+M@V3([0,80,-6]),(-60,-100,150),(-30,-70,60),(-14,10,24),(-4,60,18)],24),2.2,7,caps=None),'gummi');return p,C,n
def halter_heck():
    """Verzinkter Blechtraeger ueber dem Ruecklicht: vom Lampenhalter ueber die Leuchte nach hinten, Kennzeichen steht darueber"""
    p=P();n=unit((0,-1,.13));M=aim(n,(0,0,1));C=V3([0,-113,134.]);m='stahl';w=46
    p.add(band([(0,5,14),(0,5,44),(0,-14,67),(0,-100,72),(0,-107.5,78),(0,-100.2,140)],w,2,(1,0,0),7,14),m)
    for s in(-1,1):   # umgelegte Seitenkanten + Verstaerkungssicke
        p.add(band([(s*w/2,-8,62),(s*w/2,-14,69.5),(s*w/2,-98,74.5)],2,9,(1,0,0),5) if 0 else tube([(s*(w/2-.4),0,52),(s*(w/2-.4),-15,69),(s*(w/2-.4),-98,74)],2.0,8,fil=10),m)
        p+=schraube((s*13,6,26),(0,1,0),n=6);p+=schraube((s*13,3.8,26),(0,-1,0),n=6,typ='mutter',washer=False)
    for x in(-8,8):p.add(ext(rrect(5,62,2.4,20),0,1.5,1.2,k=2,bot=False).xf(aim((0,-.06,1),(0,1,0)),(x,-58,70.6)),m)
    T=P();T.add(ext(fillet([(-48,-64),(48,-64),(48,-20),(30,60),(-30,60),(-48,-20)],[6,6,20,8,8,20],18,True),-3.6,-1.9,.6,[circle(3,12,(x,53)) for x in(-20,20)]+[rrect(12,40,5,20,(x,-28)) for x in(-32,32)],k=1),m)
    for x in(-20,20):T+=bolt(5,8.5,4,washer=False,typ='mutter').xf(aim((0,0,-1)),(x,53,-3.6))
    for x in(-12,12):T.add(naht([(x*2,-40,-4.2),(x*.6,-40,-4.2)],1.5),m)
    p+=T.xf(M,C);return p,C,n

# ================================================================ Ruecklichter  (Ursprung = Rueckseite des Gehaeuses, Licht nach -y)
def licht_eckig():
    """Eckige Zweikammer-Leuchte: Gehaeuse, Chromrahmen, rotes Glas mit Rueckstrahler, unten Fenster fuers Kennzeichen"""
    p=P();q=P();o=rrect(118,86,13,14)
    q.add(cover(ccw(o),[(10,0),(3,2),(0,7),(0,30),(1,31)],0,True),'plastik');q.add(sweep(np.concatenate([rrect(116,84,12,14),np.full((len(rrect(116,84,12,14)),1),32.5)],1),V3([(-2.6,-3.4),(1.6,-3.4),(2.4,-1),(1.2,3.2),(-1.6,3.4),(-2.6,1.8)]),closed=True,up=(0,0,1)),'chrom')
    g=rrect(110,78,9,14);q.add(cover(ccw(g),[(0,31),(0,50),(.8,53),(3,55.5),(6,56.6)],3.2),'licht_hinten')
    q.add(ext(rrect(96,25,3),55,60.6,1.2,k=2,bot=False).xf(t=(0,4,0)),'licht_hinten')
    for i in range(11):q.add(ext(V3([(-.8,-11),(.8,-11),(.8,11),(-.8,11)]),60,61.3,.5,k=1,bot=False).xf(t=(-40+i*8,4,0)),'licht_hinten')
    for s in(-1,1):q+=bolt(4,8,2.4,typ='slot',washer=False).xf(t=(s*44,27,57.2));q.add(lathe([(6,54),(6,57.4),(4.6,58)],16,.4).xf(t=(s*44,27,0)),'licht_hinten')
    q.add(ext(rrect(52,6,2),-2.5,2.5,1).xf(aim((0,-1,0),(0,0,1)),(0,-41,40)),'dekor')                                  # Fenster zum Kennzeichen
    q.add(lathe([(7,-9),(7,2)],16,0),'gummi');p+=q.xf(HINT)
    p.add(band([(0,-1.2,-20),(0,-1.2,40),(0,18,52),(0,40,52)],44,2.4,(1,0,0),7),'schwarz')
    for s in(-1,1):p+=schraube((s*12,.2,-6),(0,1,0),n=6);p+=schraube((s*12,30,53.2),(0,0,1),n=6)
    p.add(tube(spline([(0,8,0),(4,26,8),(-4,40,34),(0,60,46)],14),3,7,caps=None),'gummi');return p
def licht_led():
    """Schmale LED-Leiste: gefraestes Gehaeuse mit Kuehlrippen, zwei Reihen Dioden unter Rauchglas"""
    p=P();q=P();o=fillet([(-84,-9),(-58,-15),(58,-15),(84,-9),(90,6),(78,14),(-78,14),(-90,6)],[6,10,10,6,6,8,8,6],16,True)
    def bieg(g):V=g.V.copy();V[:,2]-=(V[:,0]/90)**2*16;return Geo(V,g.T,g.UV,None)
    n=ccw(resample(o,64,True));q.add(bieg(cover(n,[(3,0),(0,3),(0,20),(1,21.4),(2.6,21.4),(2.6,17)],0,True)),'schwarz')
    for i in range(9):q.add(bieg(ext(V3([(-1.1,-12),(1.1,-12),(1.1,12),(-1.1,12)]),-7,1,.5,k=1).xf(t=(-60+i*15,0,0))),'schwarz')
    for r,(zz,m) in enumerate(((6.2,13),(-1.4,13),(-8.6,11))):
        for i in range(m):
            x=(i-(m-1)/2)*11.6;q.add(rev([(3.0,17),(3.0,18.0),(2.2,19.4),(0,20.1)],8).xf(t=(x,zz,-(x/90)**2*16)),'licht_hinten')
    q.add(bieg(cap(inset(n,2.6),20.8)),'plexi')
    for s in(-1,1):q+=bolt(4,7,2.6,typ='inbus',washer=False).xf(t=(s*78,2,21.2-12))
    p+=q.xf(HINT)
    for s in(-1,1):p.add(platte(fillet([(-3,-10),(-3,8),(16,24),(44,40),(50,30),(24,8),(12,-10)],[3,3,8,5,5,8,3],16,True),4,s*30,.9,[circle(3.2,12,(40,32))]),'alu')
    p.add(rev([(3,-34),(3,34)],12).xf(AX,(0,40,32)),'stahl');p.add(tube(spline([(0,6,0),(0,20,4),(6,34,22),(0,56,40)],12),2.4,7,caps=None),'gummi');return p

# ================================================================ Blinker (links vorn: Fuss = Ursprung, Arm nach -x, Licht nach +y)
def blinker_mini():
    """Geschossblinker aus Alu mit kleinem Glas"""
    p=P();p.add(lathe([(0,-6),(9,-6),(9,0),(7,4),(5.6,10),(5.6,26),(7.5,34),(0,34)],20,1.4).xf(aim((-1,0,0))),'gummi');c=V3([-44,4,0])
    q=P((rev(fillet([(0,-40),(5,-38),(12,-28),(16.2,-10),(17,6),(17,15),(15.8,16)],[0,6,18,20,4,1,0],14),30),'schwarz',None));q.add(lathe([(15.6,13),(17.9,13.4),(17.9,17.6),(15.4,18.2)],30,.6),'chrom')
    q.add(rev([(15.3,15),(15.6,18),(14.6,20.6),(11,23.4),(6,25),(0,25.6)],26),'blinker');p+=q.xf(VORN,c)
    for i in range(3):p.add(rev([(17.05,-2+i*4),(17.6,-1+i*4),(17.05,0+i*4)],28).xf(VORN,c),'alu')
    p.add(tube(spline([(0,-4,0),(6,-16,-3),(18,-26,-8)],8),2,6,caps=None),'gummi');return p
def blinker_lauf():
    """Flacher Klingenblinker; Lichtleiste aus 8 Feldern (Maske B = Feld) fuer das Lauflicht"""
    p=P();p.add(lathe([(0,-6),(8,-6),(8,0),(6,5),(5,12),(5,22),(0,22)],18,1.2).xf(aim((-1,0,0))),'gummi')
    o=fillet([(-14,-8),(-26,-9),(-92,-5),(-106,1),(-92,6),(-26,8.5),(-14,8)],[4,8,30,3,30,8,4],14,True)
    p.add(ext(o,-9,8.5,2.2,k=2).xf(VORN@V3([[-1,0,0],[0,1,0],[0,0,1.]]) if 0 else np.stack([[1,0,0],[0,0,1],[0,-1.,0]],1)).xf(S=(1,1,1)),'schwarz')
    for i in range(8):
        x0=-24-i*8.8;h0=5.6-i*.34;f=P((ext(fillet([(x0-7.6,-h0+.2),(x0,-h0),(x0,h0),(x0-7.6,h0-.2)],1.4,30,True),7.6,10.6,.9,k=1,bot=False),'lauf',(i+.5)/8));p+=f.xf(np.stack([[1,0,0],[0,0,1],[0,1.,0]],1).T if 0 else V3([[1,0,0],[0,0,1],[0,-1,0]]))
    p.add(tube(spline([(0,-4,0),(6,-14,-3),(18,-24,-8)],8),1.8,6,caps=None),'gummi');return p

# ================================================================ Gepaeck (Ursprung = Traegerbasis hinter der Bank)
def _grundtraeger(tief=150,b=74,m='chrom',mat2='stahl'):
    """Rohrrahmen auf Hoehe des Serientraegers (Oberkante z=+20) mit Laschen zum Rahmenrohr"""
    p=P();p.add(tube([(-b-4,8,4),(-b-2,-60,10),(-b+4,-tief,14),(b-4,-tief,14),(b+2,-60,10),(b+4,8,4)],6.5,14,fil=[0,50,26,26,50,0]),m)
    for y in(-44,-tief*.62):p.add(tube([(-b,y,10.5+y*-.02),(b,y,10.5+y*-.02)],5,12),m)
    for s in(-1,1):
        o=fillet([(26,12),(26,-12),(0,-24),(-42,-26),(-46,-12),(-20,12)],[6,10,10,8,8,10],20,True);p.add(platte(o,4,s*(b+2),.9),mat2)
        for y,z in((12,0),(-24,-10)):p+=schraube((s*(b+4),y,z),(s,0,0),n=8)
    return p
def sissybar():
    """Hohe Chromlehne im Chopper-Stil: Spitzbogen, gedrehter Vierkant, Knopfpolster, kleiner Traeger dahinter"""
    p=_grundtraeger(168,66);nb=math.tan(rad(9));f=lambda x,z:V3([x,14-z*nb,z])
    L=[f(-84,-14),f(-84,120),f(-86,400),f(-66,540),f(0,672)];R=[q*[-1,1,1] for q in L[:-1]][::-1];p.add(tube(L+R,8,18,fil=[0,80,120,120,9,120,120,80,0]),'chrom')
    I=[f(-50,150),f(-52,400),f(-38,500),f(0,580)];Rr=[q*[-1,1,1] for q in I[:-1]][::-1];p.add(tube(I+Rr,5,14,fil=[0,90,90,8,90,90,0]),'chrom')
    for z,b in((150,84),(414,86)):p.add(tube([f(-b,z),f(b,z)],6,14),'chrom')
    # gedrehter Vierkantstab in der Mitte
    n=40;z=np.linspace(414,604,n);a=np.linspace(0,3.2*np.pi,n);s=V3([(-1,-1),(1,-1),(1,1),(-1,1)])*4.6;Q=np.empty((n,4,3))
    for i in range(n):c=f(0,z[i]);r=s@V3([[math.cos(a[i]),math.sin(a[i])],[-math.sin(a[i]),math.cos(a[i])]]);Q[i]=c+np.stack([r[:,0],r[:,1],r[:,1]*-nb],1)
    p.add(grid(Q,False,True).flip(),'chrom')
    d,_=(f(0,672)-f(0,640)),0;p.add(lathe([(0,0),(9,0),(9,3),(6,6),(5,9),(9,14),(11,20),(9,26),(5,31),(0,36)],22,2).xf(aim(d),f(0,676)),'chrom')
    # Knopfpolster
    M=aim(unit((0,1,nb)),(0,0,1));w,h=150,226;K=[(0,0),(-42,58),(42,58),(-42,-58),(42,-58),(0,-88) if 0 else (0,1e4)];C=f(0,288)
    def pol(x,y,z):
        d=s_box(x,y,z,(0,0,16),(w/2,h/2,18),15);e=0
        for kx,ky in((0,0),(-44,58),(44,58),(-44,-58),(44,-58)):r=np.sqrt((x-kx)**2+(y-ky)**2);e=e+9*np.exp(-(r/11)**2)
        q=np.abs(np.abs(x)/44*58-np.abs(y));fal=3.2*np.exp(-(q/5.)**2)*(np.abs(x)<60)*(np.abs(y)<88)
        return d+(e+fal)*sstep(14,28,z)
    p.add(sdf_geo(pol,(-w/2,-h/2,-3),(w/2,h/2,35),2.6,tris=2000).xf(M,C+M[:,2]*6),'sitz')
    for kx,ky in((0,0),(-44,58),(44,58),(-44,-58),(44,-58)):p.add(rev([(6,0),(5.4,2),(3,3.4),(0,3.8)],14).xf(M,C+M@V3([kx,ky,30.])),'chrom')
    p.add(ext(rrect(w-14,h-14,12),0,3,1).xf(M,C+M[:,2]*2),'schwarz')
    for s in(-1,1):
        p.add(tube([f(s*85,236),V3([s*70,-64,60]),V3([s*63,-150,18])],5.5,14,fil=60),'chrom');p+=schraube(f(s*92,236),(s,0,0),n=8);p+=schraube(f(s*92,-6),(s,0,0),n=8,typ='mutter')
        p.add(naht([f(s*78,150)+[0,-6,2],f(s*76,150)+[0,0,7],f(s*78,150)+[0,6,2]],1.6),'chrom')
    return p
def koffer():
    """Topcase: zwei Schalen mit umlaufender Dichtung, Schloss, Griff, Reflektoren, Rueckenpolster"""
    p=_grundtraeger(230,72,'schwarz','schwarz');Y0,Y1=-26,-356;c=V3([0,(Y0+Y1)/2,0])
    def kontur(e):o=fillet([(-206+30,Y0),(206-30,Y0),(206,Y0-60),(196,Y1+46),(150,Y1),(-150,Y1),(-196,Y1+46),(-206,Y0-60)],[34,34,60,60,60,60,60,60],9,True);return inset(ccw(o),e)
    n=ccw(resample(kontur(0),96,True))
    def ins(d):   # grosse Einzuege schrumpfen zur Mitte (sonst ueberschlagen sich die Ecken)
        q=inset(n,min(d,26));m=q.mean(0);return q if d<=26 else m+(q-m)*(1-(d-26)/165)
    def ringe(l,m,dk):   # l = [(einzug, z)]
        R=[np.concatenate([ins(d) if d else n,np.full((len(n),1),z)],1) for d,z in l];return grid(np.stack(R,1),True,False)
    p.add(ringe([(46,36),(22,38),(8,46),(2,60),(0,90),(0,146),(-2.5,149),(-2.5,157)],0,0),'plastik');p.add(cap(ins(46),36,False),'plastik')
    p.add(ringe([(-1.2,157),(-1.2,161)],0,0),'gummi');D=[(-2.5,161),(-2.5,169),(0,172),(1,230),(5,268),(14,292),(30,306),(56,313)];p.add(ringe(D,0,0),'plastik')
    q=ins(56);m=q.mean(0);rows=[np.concatenate([m+(q-m)*s,np.full((len(q),1),313+7*(1-s*s))],1) for s in(1,.75,.5,.25,0)];p.add(grid(np.stack(rows,1),True,False),'plastik')
    # Sicken auf dem Deckel, Tragegriff, Schloss
    for x in(-70,0,70):p.add(ext(rrect(26,176,12,14),312,322,3,k=2,bot=False).xf(t=(x,c[1]-4,0)),'plastik')
    yb=Y1-1;p.add(ext(rrect(168,40,14,14),0,9,3,k=2,bot=False).xf(HINT,(0,yb+4,124)),'schwarz');p.add(tube([(-62,yb-6,136),(-62,yb-28,132),(62,yb-28,132),(62,yb-6,136)],7,14,fil=14),'plastik')
    p.add(ext(rrect(40,26,7,14),0,10,2,k=2,bot=False).xf(HINT,(0,yb-3,170)),'schwarz');p.add(lathe([(0,8),(8,8),(8,12),(6.5,13.5),(0,13.5)],22,.5).xf(HINT,(0,yb-3,170)),'chrom');p.add(ext(rrect(1.6,9,.6),13.4,13.8,0).xf(HINT,(0,yb-3,170)),'schwarz')
    for s in(-1,1):   # Reflektoren um die Ecke
        r=[];k=[i for i in range(len(n)) if s*n[i,0]>104 and n[i,1]<Y1+80];pts=n[k];o=np.argsort(np.arctan2(pts[:,1]-(Y1+80),s*pts[:,0]-104));pts=pts[o];rr=np.concatenate([inset(n,-1.6)[k][o],np.full((len(k),1),0.)],1)
        Q=np.stack([rr+[0,0,z]-np.concatenate([(inset(n,-1.6)[k]-n[k])[o]*d,np.zeros((len(k),1))],1) for z,d in((104,1),(106,-.8),(134,-.8),(136,1))],1);g=grid(Q);p.add(g if s<0 else g.flip(),'licht_hinten')
        g2=p.it[-1][0];qv=g2.V[g2.T];fn=np.cross(qv[:,1]-qv[:,0],qv[:,2]-qv[:,0]);
        if np.sum(fn[:,:2]*(qv.mean(1)[:,:2]-[0,c[1]]))<0:p.it[-1]=(g2.flip(),'licht_hinten',None)
        for z,y in((0,0),):p.add(ext(rrect(20,34,4,14),0,8,2,k=2,bot=False).xf(aim((s,0,0)),(s*203,c[1]+60,160)),'schwarz')
    pad=sdf_geo(lambda x,y,z:s_box(x,y,z,(0,0,8),(108,62,12),11)+2.4*np.exp(-((np.abs(x)-36)/3.)**2)*sstep(4,16,z),(-108,-62,-4),(108,62,20),2.8,tris=1300).xf(VORN,(0,Y0-3,222));p.add(pad,'sitz')
    p.add(ext(rrect(190,210,14),-3,3,1.2).xf(t=(0,-140,26)),'schwarz')
    for x in(-74,74):
        for y in(-70,-210):p+=schraube((x,y,29),(0,0,1),n=6,typ='inbus')
    t=text_geo('ZWEITAKT',FX,15,1.2,1.6,.2).xf(HINT,(0,yb+1.4,84));p.add(t,'alu');return p
LB=(440.,440.,410.)                                     # Lieferbox B x T x H
def lieferbox():
    """Lieferbox mit Alu-Kanten, Tuer hinten, Spannverschluss und Druck HEIMSHEIM LIEFERT (Bild teile_druck.png)"""
    p=_grundtraeger(260,72,'schwarz','schwarz');W,D,H=LB;y0=-18;y1=y0-D;z0=34;z1=z0+H;ym=(y0+y1)/2;e=7
    def feld(a,b,c,d,r,nx):   # a..d Ecken (oben links, oben rechts, unten rechts, unten links von aussen gesehen)
        a,b,c,d=[V3(q,float) for q in(a,b,c,d)];g=grid(np.stack([np.stack([a+(d-a)*t+((b+(c-b)*t)-(a+(d-a)*t))*s for t in np.linspace(0,1,7)]) for s in np.linspace(0,1,7)]));q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if np.sum(f@V3(nx,float))>0 else g.flip();return uvrect(g,a,b-a,d-a,r)
    w=W/2-1.5;S=.5
    p.add(feld((w,y0-e,z1-e),(w,y1+e,z1-e),(w,y1+e,z0+e),(w,y0-e,z0+e),(0,0,.5,.5) if 0 else (.002,.002,.498,.498),(1,0,0)),'druck')      # rechts: von aussen gesehen ist vorn rechts
    p.it[-1]=(feld((w,y1+e,z1-e),(w,y0-e,z1-e),(w,y0-e,z0+e),(w,y1+e,z0+e),(.002,.002,.498,.498),(1,0,0)),'druck',None)
    p.add(feld((-w,y0-e,z1-e),(-w,y1+e,z1-e),(-w,y1+e,z0+e),(-w,y0-e,z0+e),(.002,.002,.498,.498),(-1,0,0)),'druck')
    p.add(feld((-W/2+e,y1+1.5,z1-e),(W/2-e,y1+1.5,z1-e),(W/2-e,y1+1.5,z0+e),(-W/2+e,y1+1.5,z0+e),(.502,.002,.998,.498),(0,-1,0)),'druck')
    p.add(feld((W/2-e,y0-1.5,z1-1.5),(-W/2+e,y0-1.5,z1-1.5),(-W/2+e,y0-1.5,z0+e),(W/2-e,y0-1.5,z0+e),(.502,.502,.998,.998),(0,1,0)),'druck')
    p.add(feld((-W/2+e,y0-e,z1-1.5),(W/2-e,y0-e,z1-1.5),(W/2-e,y1+e,z1-1.5),(-W/2+e,y1+e,z1-1.5),(.002,.502,.498,.998),(0,0,1)),'druck');p.add(ext(rrect(W-8,D-8,8),0,4,1).xf(t=(0,ym,z0)),'schwarz')
    # Alu-Kantenprofile + Ecken
    k=e
    for sx in(-1,1):
        for y,sy in((y0,1),(y1,-1)):p.add(ext(rrect(17,17,4.5,30),z0+8,z1-8,.4,k=1).xf(t=(sx*(W/2-7.6),y-sy*7.6,0)),'alu')
        for z,sz in((z0,1),(z1,-1)):p.add(ext(rrect(17,17,4.5,30),-D/2+8,D/2-8,.4,k=1).xf(aim((0,1,0),(0,0,1)),(sx*(W/2-7.6),ym,z+sz*7.6)),'alu')
        for y,sy in((y0,1),(y1,-1)):
            for z,sz in((z0,1),(z1,-1)):
                b=sdf_geo(lambda x,yy,zz:s_box(x,yy,zz,(0,0,0),(15,15,15),8),(-15,-15,-15),(15,15,15),2.6,tris=150);p.add(b.xf(t=(sx*(W/2-11),y-sy*11,z+sz*11)),'plastik')
    for y,sy in((y0,1),(y1,-1)):
        for z,sz in((z0,1),(z1,-1)):p.add(ext(rrect(17,17,4.5,30),-W/2+8,W/2-8,.4,k=1).xf(AX,(0,y-sy*7.6,z+sz*7.6)),'alu')
    # Tuer hinten: Fuge, Scharniere, Verschluss
    dz=(z0+z1)/2;r=rrect(W-52,H-52,10,20);pf=np.concatenate([r,np.zeros((len(r),1))],1);p.add(tube(np.concatenate([pf,pf[:1]]),2.2,6,caps=None).xf(HINT,(0,y1+.6,dz)),'gummi')
    for z in(-110,110):
        h=P((lathe([(0,-26),(5.5,-26),(5.5,26),(0,26)],16,.8).xf(aim((0,0,1))),'stahl',None));h.add(ext(rrect(40,44,4),-1.4,1.4,.7).xf(HINT,(22,2,0)),'stahl');h.add(ext(rrect(24,44,4),-1.4,1.4,.7).xf(HINT,(-13,2,0)),'stahl')
        for x in(14,32):
            for v in(-13,13):h+=bolt(4,7,2,typ='slot',washer=False).xf(HINT,(x,.6,v))
        p+=h.xf(t=(-W/2+30,y1-3.4,dz+z))
    v=P((ext(rrect(74,30,6),0,4,1).xf(HINT),'schwarz',None));v.add(ext(rrect(20,22,4),4,16,2,k=2).xf(HINT,(-20,0,0)),'schwarz');v.add(tube([(-20,-12,0),(4,-20,0),(26,-12,0)],3.4,10,fil=12),'stahl');v.add(ext(rrect(16,24,3),4,10,1.5).xf(HINT,(26,0,0)),'stahl');p+=v.xf(t=(W/2-44,y1+1,dz))
    # Warnstreifen (Rueckstrahler) unten
    for s in(-1,1):p.add(ext(rrect(70,16,3),0,2.4,.8,k=1).xf(HINT,(s*138,y1+.4,z0+58)),'licht_hinten')
    # Spanngurte
    for s in(-1,1):p.add(band([(s*110,y0+3,z0-8),(s*110,y0+3,z1+3),(s*110,y1-3,z1+3),(s*110,y1-3,z0-8)],26,1.6,(1,0,0),9,18),'plastik') if 0 else None
    p.add(ext(rrect(180,250,10),-3,3,1).xf(t=(0,-150,z0-7)),'alu')
    for x in(-70,70):
        for y in(-60,-230):p.add(rev([(5,z0-14),(5,z0)],10).xf(t=(x,y,0)),'stahl')
    return p

# ================================================================ Spoiler
def fluegel(b,c,dicke=.12,woelb=.06,n=44,quer=9,pfeil=0,anst=0):
    """Tragflaechenprofil (Abtrieb): Spannweite b, Tiefe c; Nase vorn (+y). -> Geo, Unterseite gewoelbt"""
    t=(1-np.cos(np.linspace(0,np.pi,n//2)))/2;th=5*dicke*(.2969*np.sqrt(t)-.126*t-.3516*t**2+.2843*t**3-.1036*t**4);ca=-4*woelb*t*(1-t);up=np.stack([t,ca+th],1);lo=np.stack([t,ca-th],1);pr=np.concatenate([up,lo[::-1][1:-1]])
    a=rad(-anst);R=V3([[math.cos(a),-math.sin(a)],[math.sin(a),math.cos(a)]]);xs=np.linspace(-b/2,b/2,quer);Q=np.empty((quer,len(pr),3))
    for i,x in enumerate(xs):
        q=(pr-[.3,0])@R.T;Q[i]=np.stack([np.full(len(pr),x),-q[:,0]*c-abs(x)/(b/2)*pfeil,q[:,1]*c],1)
    g=grid(Q,False,True);qv=g.V[g.T];f=np.cross(qv[:,1]-qv[:,0],qv[:,2]-qv[:,0]);cen=V3([0,-.2*c,-.03*c]);g=g if np.sum(f[:,1:]*(qv.mean(1)-cen)[:,1:])>0 else g.flip();gs=[g]
    for i,s in((0,-1),(-1,1)):   # Enden zu (man sieht durch die Schlitze der Endplatten hinein)
        r=Q[i];c=Geo(np.concatenate([r,r.mean(0)[None]]),V3([[k,(k+1)%len(r),len(r)] for k in range(len(r))]));qv=c.V[c.T];gs.append(c if np.cross(qv[:,1]-qv[:,0],qv[:,2]-qv[:,0])[:,0].sum()*s>0 else c.flip())
    return join(gs)
def spoiler_klein():
    """Abrisskante hinter der Bank: kleiner lackierter Fluegel auf zwei gefraesten Streben (passt ueber den Serientraeger)"""
    p=P();C=V3([0,-96,248.]);b=330
    n=25;xs=np.linspace(-1,1,n);t=(1-np.cos(np.linspace(0,np.pi,16)))/2;th=5*.13*(.2969*np.sqrt(t)-.126*t-.3516*t**2+.2843*t**3-.1036*t**4);pr=np.concatenate([np.stack([t,th+.10*t*t],1),np.stack([t,-th+.10*t*t],1)[::-1][1:-1]]);Q=np.empty((n,len(pr),3))
    for i,x in enumerate(xs):c=118*(1-.45*abs(x)**4);Q[i]=C+np.stack([np.full(len(pr),x*b/2),34-pr[:,0]*c-22*abs(x)**2.2,pr[:,1]*c-30*abs(x)**2.6],1)
    g=grid(Q,False,True);qv=g.V[g.T];f=np.cross(qv[:,1]-qv[:,0],qv[:,2]-qv[:,0]);g=g if np.sum(f[:,1:]*(qv.mean(1)-(C+[0,-20,0]))[:,1:])>0 else g.flip();p.add(g,'lack')
    for s in(-1,1):
        r=Q[-1 if s>0 else 0];p.add(Geo(np.concatenate([r,r.mean(0)[None]]),V3([[k,(k+1)%len(r),len(r)] for k in range(len(r))])) if s>0 else Geo(np.concatenate([r,r.mean(0)[None]]),V3([[(k+1)%len(r),k,len(r)] for k in range(len(r))])),'lack')
        qv=p.it[-1][0].V[p.it[-1][0].T];f=np.cross(qv[:,1]-qv[:,0],qv[:,2]-qv[:,0])
        if f[:,0].sum()*s<0:p.it[-1]=(p.it[-1][0].flip(),'lack',None)
        o=fillet([(26,-14),(26,12),(8,30),(-22,150),(-64,246),(-122,246),(-112,232),(-62,150),(-22,20),(-6,-14)],[6,8,20,70,10,5,8,70,30,6],12,True);H=[fillet([(-6,40),(-27,120),(-44,126),(-20,44)],6,20,True),fillet([(-34,140),(-62,206),(-78,210),(-52,142)],6,20,True)]
        p.add(platte(o,6,s*101,1.3,H),'alu')
        for y,z in((14,0),(-12,-2)):p+=schraube((s*104,y,z),(s,0,0),n=8,typ='inbus')
        p.add(ext(rrect(46,16,4),-3,3,1).xf(t=(s*101,-93,247)),'alu')
        for y in(-108,-78):p+=schraube((s*101,y,264 if y>-90 else 262),(0,0,1),n=5,typ='inbus')
    Lp=[C+[x*b/2*.93,34-118*(1-.45*abs(x)**4)*.985-22*abs(x)**2.2,118*.10*(1-.45*abs(x)**4)-30*abs(x)**2.6+3] for x in np.linspace(-1,1,21)];p.add(sweep(V3(Lp),V3([(-1.6,-4),(1.6,-4),(1.2,8),(-1.2,8)]),up=(0,0,1)),'schwarz')
    p.add(rev([(5,-101),(5,101)],14).xf(AX,(0,4,20)),'stahl') if 0 else None;return p
def spoiler_riesig():
    """Uebertriebener GT-Fluegel: Carbonblatt mit Zusatzklappe, lackierte Endplatten, Schwanenhalsstreben"""
    p=P();B=920;C=V3([0,-236,566.]);p.add(fluegel(B,232,.125,.075,48,13,18,7).xf(t=C),'carbon');F=C+[0,-196,42];p.add(fluegel(B,82,.13,.09,30,13,18,24).xf(t=F),'carbon')
    g=[F+[x*B/2*.99,-62-18*abs(x),30] for x in np.linspace(-1,1,13)];p.add(sweep(V3(g),V3([(-1.4,-5),(1.4,-5),(1.2,9),(-1.2,9)]),up=(0,0,1)),'rot')
    o=fillet([(-116,430),(-96,640),(-180,676),(-420,690),(-446,650),(-430,520),(-350,452),(-190,418)],[24,40,40,30,24,60,60,60],9,True)
    for s in(-1,1):
        x=s*(B/2+3);p.add(platte(o,6,x,1.6,[fillet([(-400,612),(-300,596),(-300,604),(-402,622)],[4,3,3,4],20,True),fillet([(-404,632),(-290,614),(-290,622),(-406,642)],[4,3,3,4],20,True)],k=1),'lack')
        for y,z in((-196,574),(-300,586),(-256,566),(-420,602),(-452+20,622)):p+=schraube((x+s*3,y,z),(s,0,0),n=6,typ='inbus')
        t=text_geo('ZWEITAKT',FB,30,.8,.6,.1).xf(aim((s,0,0),(0,0,1))@rotm((0,0,1),-s*3),(x+s*3.0,-272,508));p.add(t,'dekorw')
        # Strebe: Ausleger unten, Schwanenhals bis ueber das Blatt
        xs=s*232;p.add(tube([(s*70,6,-2),(s*150,0,-8),(xs-s*4,-10,0)],10,16,fil=70),'schwarz');p.add(naht([(s*90,14,0),(s*90,6,9),(s*90,-3,0)],2),'schwarz') if 0 else None
        h=fillet([(24,-18),(28,16),(6,60),(-40,300),(-96,500),(-120,600),(-176,628),(-280,622),(-288,604),(-190,600),(-160,570),(-134,470),(-90,300),(-44,60),(-30,-18)],[10,12,40,200,120,40,40,8,8,30,40,120,200,60,10],10,True)
        H=[fillet([(-14,70),(-30,150),(-50,148),(-36,66)],8,18,True),fillet([(-36,172),(-52,250),(-72,248),(-56,170)],8,18,True),fillet([(-60,276),(-78,344),(-94,340),(-78,272)],8,18,True),fillet([(-86,370),(-106,440),(-120,432),(-102,364)],7,18,True)]
        p.add(platte(h,9,xs,1.6,H,k=1),'alu')
        for y,z in((10,0),(-14,0)):p+=schraube((xs+s*4.5,y,z),(s,0,0),n=8,typ='inbus')
        p.add(ext(rrect(30,120,5),-3,3,1.2).xf(aim((0,-.12,1),(0,1,0)),(xs,-222,602)),'alu')
        for y in(-262,-182):p+=schraube((xs,y,607 if y<-200 else 598),(0,-.12,1),n=6,typ='inbus')
        q=P((ext(fillet([(-22,16),(22,16),(22,-16),(-22,-16)],6,18,True),-5,5,1.2),'alu',None));p+=q.xf(YZ,(s*78,4,-2));p+=schraube((s*83,4,-2),(s,0,0),n=8,typ='inbus')
    p.add(tube([(-232,-52,300),(232,-52,300)],7,14),'alu') if 0 else None
    for a in((1,-1),(-1,1)):p.add(tube([(a[0]*228,-36,120),(a[1]*228,-90,392)],4,10),'stahl')
    p.add(lathe([(0,-5),(14,-5),(14,5),(0,5)],24,1).xf(aim((0,1,.2)),(0,-63,256)),'alu');return p
