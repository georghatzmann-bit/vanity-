#!/usr/bin/env python3
"""S51: Rahmen (Zentralrohr, Oberzuege, Knotenbleche, Schweissnaehte), Kleinteile am Rahmen, Haltebuegel mit Gepaecktraeger, Lampenhalter hinten.
Lage aller Teile aus den Fotos links/rechts/schraeg vorn gemittelt (Genauigkeit 2-4 mm)."""
from moped_s51_blech import *
SX=V3([[0,0,1.],[1,0,0],[0,1,0]])                                                # Profil (y,z) -> quer durch das Fahrzeug
PIV=V3([0,-205,307.])                                                            # Schwingenlager
SHO=V3([104,-475,640.]);SHU=V3([104,-529,300.]);SHR=aim(SHO-SHU,(0,1,0));SHL=float(np.linalg.norm(SHO-SHU))        # Federbein oben / unten
RX=66.0
RASTE_H=V3([118,-418,298.])                                                     # Gelenk der Beifahrerrasten (am Rastenausleger)
def nahtrost(V):return np.clip(.25+.35*np.sin(V[:,0]*.31+V[:,1]*.17+V[:,2]*.23),0,1)
def oel_platte(V,N):return .35+.45*(1-sstep(385,420,V[:,2]))
def raupe(q,k=1.0,m='naht',offen=False):
    """Schweissraupe laengs der Punkte q: 5 mm breit, 1,5 mm hoch, Schuppen alle 2,6 mm"""
    q=np.asarray(q,float);L=float(np.sum(np.linalg.norm(np.diff(q,axis=0),axis=1)));n=max(4,int(L/5.0))*2;c=resample(q,n+1);r=2.35*k*np.choose(np.arange(n+1)%2,[1.10,.74]);z=np.random.default_rng(int(L*10)).normal(0,.10,n+1);r=r*(1+z);r[-1]=r[0] if not offen else .8;r[0]=r[0] if not offen else .8
    return P((tube(c,r,4,caps='flat' if offen else None,exakt=True),m,nahtrost))
def stoss(p0,d,r,ziel,n=40,k=1.0,von=0,bis=360):
    """Naht rund um ein Rohr (Punkt p0, Richtung d, Radius r), wo es auf ziel trifft: ('eb',Punkt,Normale) oder ('ro',A,B,R)"""
    p0=V3(p0);d=unit(V3(d));M=aim(d);a=np.radians(np.linspace(von,bis,n));q=p0+(M@np.stack([np.cos(a)*r,np.sin(a)*r,a*0])).T
    if ziel[0]=='eb':t=((V3(ziel[1])-q)@V3(ziel[2]))/(d@V3(ziel[2]))
    else:
        A,B,R=V3(ziel[1]),V3(ziel[2]),ziel[3];u=unit(B-A);lo=np.zeros(n)-80;hi=np.zeros(n)+80
        ab=lambda t:np.linalg.norm(np.cross(q+d*t[:,None]-A,u),axis=1)-R
        for _ in range(26):m=(lo+hi)/2;i=ab(m)>0;lo=np.where(i,m,lo);hi=np.where(i,hi,m)
        t=(lo+hi)/2
    return raupe(q+d*t[:,None],k,offen=bis-von<360)
HK=[(0,252,797),(0,120,702),(0,-10,607),(0,-72,560),(0,-122,496),(0,-150,424),(0,-163,352)]                       # Zentralrohr D 48
@cached
def frame_tubes():
    p=P();m='schwarz';H0=fp(0,-OFF,540);H1=fp(0,-OFF,686);ax=unit(H1-H0);l=np.linalg.norm(H1-H0);hr=spline(HK,34)
    p.add(lathe([(27,0),(27,l)],36,0).xf(aim(ax),H0),m)
    for q,s in((H0,1),(H1,-1)):p.add(lathe([(25,-3),(31,-3),(31,13),(27,16)],36,1).xf(aim(ax*s),q),m)
    p.add(tube(hr,24,24),m);d=unit(hr[2]-hr[0]);p+=stoss(hr[0]-d*40,d*-1,24,('ro',H0,H1,27),60)
    for s in(1,-1):                                                              # Knotenbleche am Lenkkopf, unten offen, rundum geheftet
        o=fillet([(246,724),(251,772),(222,776),(150,722),(158,706)],[6,6,16,10,8],16,True);p.add(ext(o,-1.5,1.5,.6).xf(SX,(s*21.5,0,0)),m)
        p+=raupe([(s*23.5,249,734),(s*23.5,250.5,768)],.85,offen=True);p+=raupe([(s*23.5,214,766),(s*23.5,160,726)],.85,offen=True)
        # Oberzug: vorn am Zentralrohr verschraubt, nach hinten breiter
        ob=fillet([(s*31,-52,664),(s*46,-120,671),(s*61,-205,670.5),(s*RX,-330,664.5),(s*RX,-560,662),(s*RX,-776,663)],[0,60,60,60,60,0],8);p.add(tube(ob,9.2,18),m)
        p.add(ext(fillet([(-66,678),(-28,640),(-20,592),(-36,584),(-60,612),(-84,656)],[10,16,8,8,30,10],16,True),-2,2,.8,[circle(5,16,(-46,646))]).xf(SX,(s*27.5,0,0)),m);p+=bolt(8,13,5.5).xf(aim((s,0,0)),(s*30,-32,606))
        # Hauptstrebe Oberzug -> Schwingenlager: unten flachgedrueckt
        a=V3([s*62,-458,655]);b=V3([s*60,-205,307]);e=unit(b-a);c=b-e*58;p.add(tube([a,c],9.6,20,caps='flat'),m);pl=lambda x,y,z:smin(s_cap(x*1.0,y,z,c-e*4,c+e*6,9.6,8.5),smax(s_cap(x,y,z,c+e*26,b,15.5,16.5),np.abs(x-b[0])-3.4,1.6),13)
        p.add(sdf_geo(pl,V3([b[0]-13,-262,286]),V3([b[0]+13,-184,382]),2.0,tris=1500),m);p+=stoss(a+e*30,-e,9.6,('ro',V3([s*RX,-560,662]),V3([s*RX,-330,664.5]),9.2),40)
        # Federbeinaufnahme: Buchse mit Knotenblech am Oberzug
        o=fillet([(-512,661),(-500,634),(-488,626),(-462,626),(-450,636),(-436,661)],[6,16,12,12,12,6],16,True);p.add(ext(o,-2.6,2.6,1.1).xf(SX,(s*70,0,0)),m);p.add(lathe([(7,68),(14.5,68),(14.5,89),(7,89)],26,1).xf(aim((s,0,0)),(0,SHO[1],SHO[2])),m);p+=stoss((s*60,SHO[1],SHO[2]),(s,0,0),14.5,('eb',(s*72.6,0,0),(1,0,0)),36);p+=raupe([(s*72,-507,655),(s*72,-441,655)],1,offen=True)
        p+=bolt(10,17,7,dreh=20).xf(aim((s,0,0)),(s*121,SHO[1],SHO[2]));p.add(rev([(6,70),(6,121)],14).xf(aim((s,0,0)),(0,SHO[1],SHO[2])),'schraube')
        # Rastenausleger mit Gabelkopf
        r0=V3([s*62,-311,435]);r1=V3([s*102,-402,362]);p.add(tube([r0,r1,(s*117,-409,322),(s*118,-417,300)],8.6,18,fil=[0,24,20,0]),m);p+=stoss(r0+(r1-r0)*.5,r0-r1,8.6,('ro',a,b,9.6),36)
        # Traegerplatten hinter dem Motor (4 mm, Loecher und Langloch)
        A=fillet([(-226,300),(-216,328),(-190,346),(-156,397),(-138,400),(-127,386),(-146,352),(-154,318),(-154,284),(-136,270),(-142,252),(-166,250),(-190,280),(-214,284)],[10,12,20,10,9,9,40,30,14,9,9,14,20,12],12,True)
        p.add(ext(A,-2,2,.9).xf(SX,(s*51,0,0)),m)
        U=fillet([(-272,222),(-272,200),(-244,192),(-200,197),(-128,184),(-70,190),(-60,212),(-86,236),(-150,241),(-166,262),(-192,262),(-206,238)],[12,12,12,30,20,12,12,16,14,10,10,16],12,True)
        p.add(ext(U,-2,2,.9,[circle(6,16,(-196,222)),V3([(-128+9*math.cos(t)*(1 if abs(math.cos(t))<.99 else 1),214+5*math.sin(t)) for t in np.linspace(0,2*math.pi,18,endpoint=False)])]).xf(SX,(s*56,0,0)),m)
        for y,z,g in((-142,385,8),(-148,267.5,8),(-225,214,8),(-174,209,10),(-104,207.5,8)):p+=bolt(g).xf(aim((s,0,0)),(s*(53 if z>250 else 58),y,z))
        p+=bolt(12,19,8,typ='mutter' if s>0 else 'hex').xf(aim((s,0,0)),(s*64,*PIV[1:]));p+=raupe([(s*58,-90,236),(s*58,-146,241)],.9,offen=True)
        p.add(tube([(0,-127,226),(s*62,-127,226),(s*82,-127,249),(s*92,-127,252)],9,18,fil=[0,16,16,0]),m)                          # Fussrastenrohr, gekroepft
    p.add(rev([(15.5,-57),(15.5,57)],24).xf(AX,PIV),m);p.add(rev([(10.5,-RX),(10.5,RX)],18).xf(AX,(0,-475,655)),m);p.add(rev([(8,-62),(8,62)],16).xf(AX,(0,-311,435)),m);p.add(rev([(14,-54),(14,54)],20).xf(AX,(0,-150,200)),m);p.add(rev([(8.5,-RX),(8.5,RX)],16).xf(AX,(0,-776,663)),m)
    p.add(ext(rrect(112,54,8),-1.2,1.2,.6).xf(t=(0,-742,655)),m)
    # Halteblech ueber dem Motor, oelig
    T=fillet([(-132,372),(-114,414),(-98,428),(-62,428),(18,421),(44,410),(46,392),(24,384),(-60,380)],[8,14,12,20,20,12,10,20,30],14,True);p.add(ext(T,-2,2,.9,[circle(6,18,(-96,416)),circle(3.4,12,(23,414)),V3([(-8+10*math.cos(t),392+4*math.sin(t)) for t in np.linspace(0,2*math.pi,18,endpoint=False)])]).xf(SX,(-24,0,0)),m,dict(oel=oel_platte));p+=bolt(8,13,5.5).xf(AX,(-22,-62,405))
    return p
def _spule():
    c=V3([-14,176,638]);d=unit((0,.853,.522));q=P((lathe([(0,-45),(18.5,-45),(20.5,-43),(20.5,-14),(23.6,-12.4),(23.6,-7.6),(20.8,-6),(20.8,8),(23.6,9.6),(23.6,14.4),(20.8,16),(20.8,48),(19.6,49),(18.9,47),(0,46)],32,1),'alu',None));q.add(lathe([(12,-44),(12,-52),(9,-55),(8,-66),(5.2,-69)][::-1],22,1),'gummi');q.add(lathe([(0,-52),(3.4,-52),(3.4,-44),(0,-44)][::1],10,.4).xf(t=(0,13,0)),'messing')
    return q.xf(aim(d),c),c,d
def frame_bits():
    """Zuendspule, Hupe, Benzinhahn, Kabelbaum, Bowdenzuege, Typenschild"""
    q,c,d=_spule();p=q;e=EN
    p.add(ext(rrect(20,54,3),-1.5,1.5,.6).xf(aim((-.6,-.45,.66),(0,.853,.522)),(-6,164,660)),'schwarz')
    pe,pd=plug_end('stock');a=c-d*69;b=pe+e;p.add(tube(spline([a,a-d*22+[0,0,-3],(-22,66,588),(-30,34,570),(-28,62,540),b+pd*30,b],40),3.6,8,caps=None),'kabel')
    # Hupe: Schale mit Membranrand, hinten Magnetgehaeuse, Buegel aus Bandstahl
    q=P((lathe([(0,-40),(15,-40),(16,-39),(16,-26),(29,-24),(30,-22),(30,-10),(42,-7),(44.5,-3),(47.5,-2),(47.5,1.2),(46.5,2),(44,2.4),(40,1.2),(36,2.8),(24,4.6),(18,4.0),(15,5.2),(8,6),(0,6)],40,.9),'alu',None));q.add(lathe([(46.4,2.2),(48.4,2.2),(48.4,4.2),(46.4,4.2)],40,.5),'schwarz');q+=bolt(6,10,4).xf(t=(0,0,5.6))
    for w in(20,110,200,290):q+=bolt(4,7,2.6,washer=False,typ='slot').xf(t=(43.2*math.cos(rad(w)),43.2*math.sin(rad(w)),2))
    h=V3([22,62,563]);hd=unit((.13,.985,-.07));p+=q.xf(aim(hd),h);g=h-hd*41;p.add(sweep(fillet([g+[0,0,-12],g+[0,-1,10],g+[-2,-3,46],(8,2,622)],[0,6,14,0],10),rrect(16,2.2,.8,30),up=(1,0,0)),'stahl');p+=bolt(6,10,5,typ='mutter').xf(aim(-hd),g)
    for i in(-1,1):p.add(ext(rrect(6.3,14,.6),-.4,.4,.2).xf(aim((1,0,0),-hd),h-hd*36+[i*8,0,-20]),'messing');p.add(tube(spline([h-hd*46+[i*8,0,-20],h-hd*66+[i*6,0,-14],(10+i*5,-24,596),(12+i*4,-60,620)],20),1.7,6,caps=None),'kabel')
    # Benzinhahn + Schlauch
    t=V3([-34,17,609]);q=P((ext(hexa_(17),-12,0,.8),'zinkguss',None));q.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,(0,0,-10),(0,0,-37),10.5,2),s_cyl(x,y,z,(-14,0,-23),(4,0,-23),9,1.6),3),(-17,-13,-40),(13,13,-6),1.8,tris=900),'zinkguss');q.add(lathe([(0,-61),(8,-61),(10.8,-58),(10.8,-46),(12,-45),(12,-38),(9,-36)],26,1),'messing');q.add(rev([(3,-5),(3,5)],10).xf(aim((-1,0,0)),(-15,0,-23)),'stahl')
    q.add(sdf_geo(lambda x,y,z:smin(smax(s_cap(x,y,z,(-20,0,-23),(-20,-19,-30),4.8,3.8),np.abs(x+20)-2.6,1.4),s_cyl(x,y,z,(-23.5,0,-23),(-15,0,-23),7.5,1.5),3),(-28,-28,-38),(-12,10,-12),1.6,tris=500),'plastik');p+=q.xf(t=t)
    ca=e+[0,-68,144];s2=carb_top()[2]+ca;p.add(tube(spline([t+[0,0,-60],t+[0,-3,-74],(t+s2)/2+[-3,2,-24],s2+[2,1,16],s2],36),4.3,12,caps=None),'schlauch')
    for z,r in((-69,5.4),):p.add(lathe([(r-1,-3),(r,-3),(r,3),(r-1,3)],16,.4).xf(t=t+[0,-2,z]),'stahl')
    # Bowdenzuege Rahmen
    g0,ch,_=carb_top();hub_=lambda x:fp(x,-OFF-4,560);p.add(tube(spline([hub_(-14)+[0,8,-10],(-26,190,676),(-22,70,618),ca+g0+[0,14,62],ca+g0],30),2.7,8,caps=None),'kabel');p.add(tube(spline([hub_(-26)+[0,8,-12],(-34,180,660),(-26,50,608),ca+ch+[0,-4,54],ca+ch],30),2.4,8,caps=None),'kabel')
    kq=ph((52,369),60);p.add(tube(spline([fp(16,-OFF+22,525),(26,322,640),(60,262,480),(70,196,412),e+[56,kq[0]+36,kq[1]+22],e+[56,kq[0]+2,kq[1]+1]],30),2.9,8,caps=None),'kabel');w=V3([62,232,446]);p.add(tube([(63,238,452),(67,214,428)],4.2,10),'gummi')
    q=ph((-79,302),70);p.add(tube(spline([e+[62,q[0],q[1]+58],e+[58,q[0]-6,q[1]+130],(46,-34,540),(44,10,592),(30,190,682),fp(20,-OFF,560)],34),3.0,8,caps=None),'kabel')
    # Kabelbaum: haengt zwischen den Schellen leicht durch, Abzweig zum Ruecklicht am linken Oberzug mit zwei Kabelbindern
    for i,(x,z0) in enumerate(((8,0),(-4,-6),(2,7))):p.add(tube(spline([fp(x*2,-OFF+6,600)+[0,-20,0],(x+22,205,722+z0*.6),(x+28,40,640+z0*.6),(x+26,-60,618+z0*.5),(x+20,-140,630)],30),2.3+i*.4,6,caps=None),'kabel')
    x=-(RX+9);y=np.linspace(-196,-770,40);zb=np.interp(y,[-770,-560,-330,-205],[663,662,664.5,670.5])-9;zb-=5.5*np.sin(np.pi*np.clip((y+596)/182,0,1))**2+4*np.sin(np.pi*np.clip((y+414)/218,0,1))**2;p.add(tube(np.stack([x+3+0*y+1.2*np.sin(y*.03),y,zb],1),2.6,8,caps=None),'kabel')
    for yy in(-414,-596):
        o=[(0,10.4),(8,8),(11,1),(10,-8),(4,-14),(-4,-13.6),(-9.6,-6),(-10.4,2),(-6,9)];k=spline(o,18,True);zz=np.interp(yy,[-770,-560,-330,-205],[663,662,664.5,670.5]);p.add(sweep(np.stack([-RX-k[:,0]*1.04,np.full(len(k),yy),zz+k[:,1]],1),V3([(-.6,-2.1),(.6,-2.1),(.6,2.1),(-.6,2.1)]),closed=True,up=(0,1,0)),'dekorw');p.add(ext(rrect(5,5,.8),0,4,.5).xf(aim((-.6,0,.8),(0,1,0)),(-RX-8.4,yy,zz+7.4)),'dekorw')
    # Typenschild am Lenkkopf rechts, mit vier Kerbnaegeln
    H0=fp(0,-OFF,540);H1=fp(0,-OFF,686);ax=unit(H1-H0);o=(H0+H1)/2-ax*4;n=unit(np.cross([0,1,0],ax))*1.;n=n if n[0]>0 else -n;M=aim(n,ax);q=P((ext(rrect(20,52,2),0,1,.35),'alu',None));q.add(ext(rrect(17,46,1.5),.9,1.12,.05),'schwarz')
    for i,(s_,h_) in enumerate((('SIMSON',4.4),('TYP S51 B1-3',2.6),('50 cm³  2,7 kW',2.2))):
        g=text_geo(s_,FB,h_,.25,1,0,seg=1);p_=g.xf(rotm((0,0,1),90),(5.4-i*4.2,0,1.05));q.add(p_,'alu')
    for u in(-7.6,7.6):
        for v in(-24.2,24.2):q.add(lathe([(1.5,0),(1.4,.8),(0,1.2)],10,.2).xf(t=(u,v,.8)),'stahl')
    p+=q.xf(M,o+n*26.6);return p
def hexa_(w):a=w/math.sqrt(3);return V3([(a*math.cos(i*math.pi/3),a*math.sin(i*math.pi/3)) for i in range(6)])
def rack():
    """Haltebuegel und Heckgepaecktraeger mit Klemmplatten und Traegerbock"""
    p=P();c='chrom';X=77.
    p.add(tube([(-X,-834,690),(-X,-806.5,852.5),(X,-806.5,852.5),(X,-834,690)],6.7,22,fil=[0,27,27,0]),c)
    q=[(X,-846,669),(X,-980,687),(46,-984,696),(0,-974,704.5)];h=fillet(q,[0,20,34,0],8);h=np.concatenate([h,(h*[-1,1,1])[::-1][1:]]);p.add(tube(h,6.7,20),c)
    for s in(1,-1):
        f=lambda x,y,z:smin(s_cap(x,y,z,(s*X,-833,696),(s*X,-836.5,680),6.8,7),smax(s_cap(x,y,z,(s*X,-836.5,684),(s*X,-841,664),9.5,11),np.abs(x-s*(X+1))-2.2,1.5),5);p.add(sdf_geo(f,(s*X-14,-856,648),(s*X+14,-818,706),1.8,tris=900),c)                                 # flachgedruecktes Rohrende
        o=fillet([(-862,672),(-851,678.5),(-832,679.5),(-822,669),(-816,652),(-833,650),(-866,659)],[4,7,9,16,3,30,4],14,True);p.add(ext(o,-1.8,1.8,.9).xf(SX,(s*(X+6),0,0)),'grauguss');p.add(ext(o,-1.6,1.6,.8).xf(SX,(s*(X-9),0,0)),'grauguss')
        p+=bolt(8,13,5.5).xf(aim((s,0,0)),(s*(X+7.8),-842,664.5));p+=bolt(8,13,5.5,typ='mutter').xf(aim((-s,0,0)),(s*(X-10.6),-842,664.5))
        o=fillet([(-866,668),(-846,677),(-812,690),(-787,697),(-772,688),(-770,668),(-790,655),(-826,650),(-860,654)],[6,14,30,12,10,12,24,30,8],14,True);p.add(ext(o,-1.6,1.6,.8,[circle(5,14,(-802,672))]).xf(SX,(s*(X-13),0,0)),'schwarz')
    p.add(rev([(8,-66),(8,66)],16).xf(AX,(0,-842,664.5)),'schwarz')
    return p
def rackgurt():
    """Gummigurt: zwei Lagen vom Traeger zur Schnalle, Haken in den Buegel (Knoten extra__ohne: weg, sobald etwas auf dem Traeger steht)"""
    p=P()
    def gurt(q,w=19,t=3.2,n=18,sp=True):c=spline(q,n) if sp else V3(q);return sweep(c,rrect(t,w,1.2,90),up=(1,0,0))
    t0=V3([0,-974,704.5]);b0=V3([0,-894,786]);k=unit(b0-t0);nn=V3([0,-k[2],k[1]]);w=[t0+nn*-1+k*-8.4,t0+nn*-9-k*2,t0-nn*9+k*10,(t0+b0)/2-nn*8.5+[0,3,-6],b0-nn*4.5];u=[t0+nn*1-k*8.4,t0+nn*9-k*2,t0+nn*8.6+k*10,(t0+b0)/2+nn*3+[0,3,-6],b0+nn*3.5]
    p.add(gurt(w),'gummi');p.add(gurt(u),'gummi');p.add(gurt([b0+[0,-6,-9],b0+[0,2,2],b0+[0,14,12],b0+[0,26,20]]),'gummi')
    def rahmen(m,d,l,b=27,r=1.7):M=np.stack([V3([1,0,0]),d,np.cross([1,0,0],d)],1);o=fillet([(-b/2,0),(b/2,0),(b/2,l),(-b/2,l)],4,30,True);o=np.concatenate([o,o[:1]]);return tube((M@np.c_[o,o[:,0]*0].T).T+m,r,8,caps=None)
    p.add(rahmen(b0+[0,-9,-3],unit((0,.86,.50)),34),'stahl');p.add(rahmen(b0+[0,20,14],unit((0,.52,.86)),30,24),'stahl');p.add(gurt([b0+[0,33,37],b0+[0,44,46],(0,-826,846),(0,-812,858.5),(0,-800,860),(0,-798.6,852),(0,-806,844.6),(0,-826,838),b0+[0,46,42]],n=32),'gummi');return p
TL=V3([0,-922,572.])                                                             # Rueckseite Ruecklicht
def heckbock():
    """Haltearme fuer Ruecklicht und Blinker (eigener Knoten: verschwindet mit Ruecklicht und Blinkern)"""
    p=P();m='schwarz'
    for s in(1,-1):
        c=[(s*49,-779,618),(s*44,-796,626),(s*34,-840,607),(s*30,-872,607),(s*28,-896,616)];p.add(sweep(spline(c,16),rrect(2.6,15,1,90),up=(0,.25,1)),m);p.add(sweep(spline([(s*30,-846,604),(s*28,-880,592),(s*27,-906,580)],14),rrect(2.4,11,.9,90),up=(0,.3,1)),m)
        p.add(tube(spline([(s*24,-800,616),(s*22,-840,596),(s*18,-880,596),(s*12,-916,582)],18),2.4,8,caps=None),'kabel');p.add(tube(spline([(s*32,-806,614),(s*38,-846,596),(s*40,-880,598),(s*54,-900,600)],18),2.2,8,caps=None),'kabel')
        p.add(lathe([(6.2,0),(9.5,0),(9.5,7),(6.2,7)],22,.7).xf(aim((s,-.58,-.2)),(s*28,-892,603)),'stahl');p+=bolt(5,8,3.4,washer=False,typ='mutter').xf(aim((0,1,0)),(s*16,-TL[1]*-1+3,598))
    p.add(tube([(-34,-894,603),(34,-894,603)],6,16),m);return p
def heckplatte():
    """Blech hinter dem Ruecklicht (gehoert zum Ruecklicht)"""
    return P((ext(rrect(60,58,6),-1.3,1.3,.6).xf(aim((0,-1,0)),(0,TL[1]+1.4,592)),'schwarz',None))
def laschen_heck():
    """Laschen vom Rahmenende zum hinteren Schutzblech (bleiben immer am Rahmen)"""
    p=P()
    for s in(1,-1):
        L=[(s*50,-768,668),(s*52,-770,650),(s*56,-776,630),(s*57,-780,618),(s*57.5,-782,607)];p.add(sweep(spline(L,14),rrect(2.6,24,1,90),up=(0,1,0.1)),'schwarz');p.add(lathe([(0,-1.3),(12,-1.3),(12,1.3),(0,1.3)],24,.7).xf(aim((s*.97,0,.24)),(s*57.4,-781,612)),'schwarz');p+=bolt(6,11,4.5).xf(aim((s*.97,0,.24)),(s*58.6,-781,613))
    return p
