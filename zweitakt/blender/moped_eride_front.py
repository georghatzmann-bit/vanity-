#!/usr/bin/env python3
"""Gabel (umgedreht gebaut), Bruecken, Lenker, Hebel, Schalter, Anzeige, Lampen, Frontmaske, Kotfluegel vorn, Spiegel und Leitungen des E Ride Pro SR.
Gabelsystem (x, n, t): x rechts, n nach vorn, t entlang der Lenkachse nach oben; Ursprung F0 = Fusspunkt der Rohrachse unter der Radachse."""
from moped_eride_rahmen import *
from moped_eride_rahmen import _netz2d
from moped_technik import kabelbinder
NF=V3([0,math.cos(rad(25)),math.sin(rad(25))]);UF=V3([0,-math.sin(rad(25)),math.cos(rad(25))]);FR=np.stack([V3([1.,0,0]),NF,UF],1);F0=V3([0,600.8,314.4]);SN=-29.1                    # SN = Lenkachse im Gabelsystem
ST=F0+NF*SN+UF*602.
def fk(p):return p.xf(FR,F0)
def fp(x,n,t):return V3([x,0,0])+F0+NF*n+UF*t
XT=V3([[1.,0,0],[0,1,0],[0,0,1]])
def nt(geo):
    """ext-Teil mit Umriss (n,t) und Hoehe in x ins Gabelsystem"""
    return geo.xf(V3([[0,0,1.],[1,0,0],[0,1,0]]))
# ---------------------------------------------------------------- Gabel oben (dreht mit, federt nicht)
@cached
def gabel_oben():
    p=P();p.add(lathe([(18.8,265),(23.6,265),(25.7,267),(25.7,273),(23.8,275),(23,277),(23,281),(24.5,282.4),(24.5,285.6),(23,287),(23,703),(18,703)],38,.5).xf(t=(80,0,0)),'schwarz');p.add(rev([(18.2,262.5),(22.6,262.5),(23,265.2),(18.2,265.4)],36).xf(t=(80,0,0)),'gummi')
    o=V3([(25.4*math.cos(rad(k*30+15)),25.4*math.sin(rad(k*30+15))) for k in range(12)]);p.add(ext(o,702,711.5,1.6,k=1).xf(t=(80,0,0)),'schwarz');p.add(lathe([(22,711),(22,713),(20.4,714.4),(17.6,714.4),(17.2,712)],40,.5).xf(t=(80,0,0)),'schwarz')
    p.add(rev([(17.2,711.8),(17,712.4),(0,712.4)],32).xf(t=(80,0,0)),'plastik')
    for k in range(3):p.add(ext(rrect(12,5.4,1.6,24,(9.4,0)),712,717,1.1,k=1,bot=False).xf(rotm((0,0,1),120*k+20),(80,0,0)),'plastik')
    p.add(lathe([(7,712),(7,717.4),(5.6,718.4),(0,718.4)],22,.5).xf(t=(80,0,0)),'plastik');p+=bolt(4,7,1.6,typ='inbus',washer=False).xf(t=(80,0,718.2))
    # Gummischellen der Frontmaske mit Lasche
    for t0 in(600,560):
        p.add(lathe([(23.2,t0),(24.8,t0),(25.4,t0+1),(25.4,t0+21),(24.8,t0+22),(23.2,t0+22)],30,.6).xf(t=(80,0,0)),'gummi');p.add(ext(fillet([(20,-17),(28,-13),(31,8),(27,17),(24,8),(22,-6)],[4,6,6,3,2,6],24,True),t0+3,t0+19,1.2,k=1).xf(t=(80,0,0)),'gummi');p.add(ext(rrect(7,20,2.4),0,4,1,k=1).xf(aim((1,0,0),(0,1,0)),(106.4,4,t0+11)),'plastik')
    return p.both()
def _hsym(o):o=V3(o,float);return np.concatenate([o,(o*[-1,1])[::-1]])
BO=_hsym([(16,18),(40,8),(56,16),(80,20),(84,-18),(60,-22),(40,-32),(24,-58),(8,-62)]);BU=_hsym([(20,24),(44,14),(80,24),(84,-22),(58,-26),(40,-36),(26,-62),(8,-66)])
@cached
def _bruecke(oben=True,stand=4):
    """gefraeste Gabelbruecke aus sauberen Konturen: Platte mit Fase und Frästaschen, hohe Klemmaugen, je Seite ein Klemmschlitz"""
    kr=lambda x,y,r,q=14:Point(x,y).buffer(r,quad_segs=q);K=Polygon(V3(BO if oben else BU));z0,z1,a0,a1=(674.,698.,671.,701.) if oben else (498.,526.,488.,535.);te=6.;ny=-35. if oben else -36.
    rund_=lambda g,r:g.buffer(-r).buffer(2*r,quad_segs=6).buffer(-r,quad_segs=6);pl=unary_union([K]+[kr(s*80,0,31.) for s in(1,-1)]+[kr(0,SN,27.)]);pl=pl.buffer(7,quad_segs=5).buffer(-7,quad_segs=5).buffer(-4).buffer(4,quad_segs=5)
    co=lambda r:V3(r.coords)[:-1];p=P();schl=[box(s*80-1.4,-70,s*80+1.4,-15) for s in(1,-1)];pl=pl.difference(unary_union([kr(s*80,0,26.) for s in(1,-1)]+[box(s*80-20,-70,s*80+20,-24) for s in(1,-1)])).simplify(.2);pl=max(pl.geoms,key=lambda g:g.area) if hasattr(pl,'geoms') else pl
    ta=pl.buffer(-6.5).difference(unary_union([kr(s*80,0,37.) for s in(1,-1)]+[kr(0,SN,35.),box(-9,-90,9,90)])).buffer(-3).buffer(3,quad_segs=3).simplify(.12);L=[co(g.exterior) for g in(ta.geoms if hasattr(ta,'geoms') else [ta]) if g.area>120];o=co(pl.exterior);H=[co(r) for r in pl.interiors]
    if oben:p.add(ext(o,z0,z1-te,1.5,H,k=1),'lack');p.add(ext(o,z1-te-.01,z1,1.5,H+L,k=1,bot=False),'lack')
    else:
        p.add(ext(o,z0+te,z1,1.5,H,k=1),'lack');m=ext(o*[1,-1],-z0-te-.01,-z0,1.5,[h*[1,-1] for h in H+L],k=1,bot=False);p.add(m.xf(rotm((1,0,0),180)),'lack')
    for s in(1,-1):                                                                    # Klemmaugen mit geschlitztem Ohr
        g=unary_union([kr(s*80,0,31.5),box(s*80-14,ny-7,s*80+14,-10)]);g=g.buffer(5).buffer(-5,quad_segs=5).buffer(-2.5).buffer(2.5,quad_segs=4).difference(kr(s*80,0,23.1)).difference(schl[s<0]).simplify(.13);g=max(g.geoms,key=lambda q:q.area) if hasattr(g,'geoms') else g;p.add(ext(co(g.exterior),a0,a1,1.5,[co(r) for r in g.interiors],k=1),'lack')
    return p
def bruecken():
    p=_bruecke(True)+_bruecke(False);s=P()
    for a,b,q in((525.,535.,0),(675.,669.,1)):p.add(lathe([(27,-9),(27,-1.4),(25.6,0),(12,0)],40,.5).xf(aim((0,0,1 if b>a else -1)),(0,SN,b)),'lack')      # Bund am Lenkschaft
    for t in(679,693):s+=bolt(6,10.5,5,typ='inbus',washer=False).xf(aim((1,0,0)),(94,-35,t))
    for t in(496,511.5,527):s+=bolt(6,10.5,5,typ='inbus',washer=False).xf(aim((1,0,0)),(94,-36,t))
    p+=s.both()
    # Lenkschaft: Staubringe oben und unten, Mutter, glaenzende Kappe ueber der Achse
    for a,b in((535,539.3),(664.7,669)):p.add(rev([(26,a),(29.5,a+1),(29.5,b-1),(26,b)],36).xf(t=(0,SN,0)),'gummi')
    p.add(rev([(15,480),(15,496)],24).xf(t=(0,SN,0)),'bruenier');p.add(lathe([(0,480),(13,480),(15,482)],24,.6).xf(t=(0,SN,0)),'bruenier');return p
# ---------------------------------------------------------------- Lenker
BC=V3([0,303,1021.]);BN,BT=28.7,766.
GI=V3([-285,243,1045.]);GO=unit(V3([-395,212,1040.])-GI);GF=unit(V3([0,1.,0])-GO*GO[1]);GM=np.stack([np.cross(GF,GO),GF,GO],1)                                                            # Griffsystem links: x oben, y vorn, z nach aussen
gl=lambda p:p.xf(GM,GI)
def stange():
    L=[V3([-396,0,0])*[1,0,0]+[0,211.8,1040.],GI-GO*78,V3([-150,284,1047]),V3([-98,302,1024]),V3([-58,303,1021])];c=np.array(L+[q*[-1,1,1] for q in L[::-1]]);p=P();q=[V3(k) for k in c];g=tube(q,1.,24,fil=46,caps='flat')
    V=g.V.copy();return q
def lenker():
    q=stange();c=_weich(q);d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);L=d[-1];s=np.abs(d-L/2);r=np.interp(s,[0,62,150,400],[17.4,17.4,11.2,11.2]);n=22;a=np.arange(n)*2*math.pi/n
    p=P();p.add(sweep(c,np.stack([np.cos(a),np.sin(a)],1),up=V3([0,1.,0]),scale=np.stack([r,r],1)),'plastik');return p
def _weich(q):
    """Polygonzug mit Bogen R etwa 60 in 3D"""
    o=[q[0]]
    for a,b,c in zip(q[:-2],q[1:-1],q[2:]):
        u,v=unit(a-b),unit(c-b);w=math.acos(np.clip(u@v,-1,1));t=min(56/math.tan(w/2) if w<3.1 else 0,.46*min(np.linalg.norm(a-b),np.linalg.norm(c-b)));A,C=b+u*t,b+v*t
        for k in np.linspace(0,1,7):o.append(A*(1-k)**2+b*2*k*(1-k)+C*k*k)
    o.append(q[-1]);return V3(o)
def klemmung():
    """hoher Klotz auf der oberen Bruecke, zwei Halbschalen, vier silberne Schrauben oben, vier schwarze unten, runde Kappe hinten"""
    p=P();U=fillet([(-18,701),(40,701),(43,714),(36,730),(50,746),(51.2,765.4),(6.2,765.4),(3,746),(-14,734),(-22,718)],[3,3,8,10,8,1,1,8,8,8],20,True);O=fillet([(6.2,767.4),(51.2,767.4),(51,778),(44,788),(36,791),(21,791),(13,788),(6.4,778)],[1,1,4,5,8,8,5,4],20,True)
    p.add(nt(ext(U,-29,29,3.4,k=2)),'kasten');p.add(nt(ext(O,-29,29,2.6,k=2)),'kasten')
    for x in(-19,19):
        for n in(11.5,45.8):p.add(rev([(6.2,775),(6.2,787),(4.8,787.6)],18).xf(t=(x,n,0)),'kasten');p+=bolt(6,10,4,typ='inbus',washer=False).xf(t=(x,n,787.2))
    for s in(1,-1):
        p.add(ext(rrect(15,34,5),700,711,2,k=1).xf(t=(s*35.5,12,0)),'kasten')
        for n in(3,21):p+=bolt(6,10.5,6,typ='inbus',washer=False).re(schraube='bruenier').xf(t=(s*36,n,711))
    p.add(lathe([(24,701),(24,711),(21,716),(12,719),(0,719.6)],40,3).xf(t=(0,SN,0)),'schwarz');return fk(p)
def griff():
    """Gummigriff D 34: Rautenfeld, zwei Laengsstege, vier Querstege, 1,3 mm erhaben; grosse runde Scheibe innen; Achse z nach aussen, x oben"""
    n=40;a=np.arange(n)*2*math.pi/n;S=[(0,11.4),(0,31),(1.4,32.5),(3.6,32.5),(5,31),(6,21),(8,17.4),(11,16.6),(14,15.7)];Q=[np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1) for z,r in S];st=(33.,57.,81.,105.);k=0
    lang=np.isin(np.arange(n),(5,6,25,26));zs=[]
    for u,o in zip((16.,)+tuple(c+2.4 for c in st),st+(110.8,)):
        if o in st:zs+=[(z,0) for z in np.linspace(u,o-2.4,5 if u<17 else 6)]+[(o-1.,1),(o+1.,1)]
    for z,q in zs:
        k+=1;r=15.7+1.15*((np.arange(n)+k)%2)*(q==0);r=np.where(lang,17.0,r);r=np.full(n,17.1) if q else r;Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    for z,r in((107.6,15.8),(111.4,15.8),(112.4,17.9),(116,17.9),(117.6,16.4),(117.8,0)):Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    Q=np.stack(Q);nz=len(Q);T=[]                                                       # Vierecke so teilen, dass echte Rauten (kleine Pyramiden) entstehen
    for j in range(nz-1):
        for i in range(n):
            e=[j*n+i,j*n+(i+1)%n,(j+1)*n+(i+1)%n,(j+1)*n+i];h=[np.hypot(*Q[q//n,q%n,:2]) for q in e];T+=[(e[0],e[1],e[2]),(e[0],e[2],e[3])] if h[0]+h[2]<=h[1]+h[3] else [(e[0],e[1],e[3]),(e[1],e[2],e[3])]
    g=clean(Geo(Q.reshape(-1,3),V3(T).astype(int)));c=g.V[g.T];f=np.cross(c[:,1]-c[:,0],c[:,2]-c[:,0]);g=g if np.einsum('ij,ij->',f[:,:2],c.mean(1)[:,:2])>0 else g.flip();p=P((g,'gummi',None))
    for k in range(6):p.add(rev([(2.2,5.0),(1.8,5.6),(0,5.7)],8).xf(t=(26.5*math.cos(rad(60*k)),26.5*math.sin(rad(60*k)),-.2)),'gummi')
    return p
HA=20                                                                                      # Grad, um die Hebel und Pumpe nach unten gedreht sind (Foto des Auftraggebers: flacher als im Handbuch)
@cached
def _pumpe():
    def fn(x,y,z):
        d=smax(np.sqrt(x*x+y*y)-16.5,np.abs(z+42)-9,2.);d=smin(d,s_cap(x,y,z,(-2,27,-84),(-2,27,-26),9.2),5);d=smin(d,s_box(x,y,z,(-3,33,-24),(7.6,12,9),3),5);d=smin(d,s_box(x,y,z,(0,-18,-42),(8.6,4.4,8.4),2),2);d=smax(d,-s_box(x,y,z,(0,-22,-42),(1.,9,20),.2),.5);return smax(d,-s_box(x,y,z,(-3,38,-18),(4.2,16,13),.6),.6)
    return sdf_geo(fn,(-20,-28,-98),(20,50,-6),1.9,tris=1900)
def bremshebel():
    """hydraulische Pumpe mit Hebel (Griffsystem links, schon um HA nach unten gedreht)"""
    p=P();p.add(_pumpe(),'bruenier');q=V3([(-3,34,-24),(-3,43,-12),(-3,50,4),(-3,54,26),(-3,53,48),(-2,50,66),(-2,51,78)],float);c=spline(q,24);t=np.linspace(0,1,24);p.add(flachstab(c,np.interp(t,[0,.15,.5,.9,1],[7.,6.,5.8,5.2,4.6]),np.interp(t,[0,.2,1],[4.,3.8,3.6]),12),'bruenier')
    p.add(rev(fillet([(0,-6.4)]+[(6.4*math.cos(x),6.4*math.sin(x)) for x in np.linspace(-1.3,1.3,7)]+[(0,6.4)],0),16).xf(t=c[-1]+[0,.6,4]),'bruenier')
    for x in(2.,-8.):p.add(rev([(2.4,38),(2.4,38.1)],8).xf(t=(x,0,0)),'bruenier') if 0 else None
    p+=bolt(6,10,3,typ='inbus',washer=False).xf(aim((1,0,0)),(4.4,34,-24))
    for z in(-46,-38):p+=bolt(4,7,2.6,typ='inbus',washer=False).xf(aim((-1,0,0)),(-8.6,-18.6,z))
    for i in range(6):p.add(rev([(7.2-i*.5,-93-i*3.8),(8.6-i*.55,-92-i*3.8),(8.6-i*.55,-90.4-i*3.8),(7.2-i*.5,-89.2-i*3.8)],14).xf(t=(-2,27,0)),'gummi')
    p.add(rev([(4.4,-114),(7.,-90)],14).xf(t=(-2,27,0)),'gummi');return p.xf(rotm((0,0,1),HA))
HP=rotm((0,0,1),HA)@V3([-2,27,-112.]);HD=V3([0,0,-1.])
def behaelter():
    """flacher Kasten der Bremspumpe, ohne Stiel auf dem Hebelblock, vorn rundes Schauglas (Fahrzeugsystem, linke Seite)"""
    d=V3([0,.9925,.122]);u=V3([0,-.122,.9925]);M=np.stack([V3([1.,0,0]),d,u],1);c=V3([-239,292.5,1050.]);p=P()
    p.add(ext(rrect(56,42,8,18),0,24.4,1.6,k=2).xf(M,c),'plastik');p.add(ext(rrect(60,45,9,18),24.6,29.4,1.7,k=1).xf(M,c),'plastik')
    for x in(-1,1):p+=bolt(4,7,1.3,typ='inbus',washer=False).xf(M,c+M@V3([x*22,x*13,29.3]))
    p.add(lathe([(9.4,0),(9.4,2.),(8.4,3.),(7.4,3.),(7.,1.6),(0,1.6)],26,.4).xf(aim(d,u),c+d*20.9+u*12.6),'bruenier');p.add(rev([(6.9,1.7),(4,2.5),(0,2.8)],20).xf(aim(d,u),c+d*20.9+u*12.6),'gabelalu')
    # flacher Fuss, der den Kasten mit der Pumpe verbindet
    p.add(ext(fillet([(270.5,1050),(268.5,1036),(276,1029),(294,1030),(303,1041),(304,1053),(288,1052)],[3,4,6,6,3,3,4],20,True),-258,-222,3.,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'plastik');return p
def schalter_l():
    """zwei Knoepfe (Fahrstufe, Warnblinker), Rueckwaertsknopf, Daumenhebel der Motorbremse"""
    p=P();p.add(lathe([(11.4,-78),(16.4,-78),(17,-77),(17,-62),(16.4,-61),(11.4,-61)],28,.8),'plastik');M=aim((.35,-1,0),(0,0,-1));o=ccw(rrect(17,40,8.4));c=V3([4,-13,-69.5]);p.add(ext(o,-6,11,2.6,k=2).xf(M,c),'plastik')
    A=np.stack([M[:,1],M[:,0]*-1,M[:,2]],1)
    for i,s in enumerate((9,-9)):
        e=M@V3([0,1.,0]);k=s if e[0]>0 else -s;q=c+M@V3([0,k,0]);p.add(ext(rrect(12.6,15,4.4),10.6,13.2,1.1,k=1,bot=False).xf(M,q),'gummi')
        rr=V3([0,0,-1.]);n=M[:,2];h=np.cross(n,rr);h=h if h[0]>0 else -h;rr=np.cross(h,n)
        if i==0:p+=schrift('M',6.4,np.stack([rr,h,n],1),q+n*13.1,tiefe=.25)
        else:
            t=V3([(3.6*math.cos(rad(90+120*j)),3.6*math.sin(rad(90+120*j))-.4) for j in range(3)]);p.add(ext(t,0,.25,.05,[t*.62],k=1,bot=False).xf(np.stack([rr,h,n],1),q+n*13.1),'dekorw')
    p.add(ext(rrect(13,13,3.4),0,9,1.6,k=1).xf(M,(-24,-9,-74)),'plastik');p.add(ext(rrect(8.6,8.6,2.2),8.8,11,.9,k=1,bot=False).xf(M,(-24,-9,-74)),'gummi');p.add(ext(rrect(7,20,3),0,5,1,k=1).xf(aim((0,-1,0),(1,0,0)),(-14,-6,-74)),'plastik')
    # Daumenhebel unter dem Bund
    p.add(lathe([(11.4,-60),(15.4,-60),(15.8,-59),(15.8,-53),(15.4,-52),(11.4,-52)],26,.6),'plastik') ;p.add(ext(fillet([(-6,-14),(-22,-16),(-27,-26),(-20,-30),(-10,-24),(2,-16)],[4,8,4,5,6,4],20,True),-60,-52,1.4,k=1),'plastik');p.add(ext(rrect(24,12,4.4),0,5,1.8,k=1).xf(aim((-.3,-1,0),(1,0,0)),(-23,-24,-47)),'gummi');return p
def gasgriff():
    """rechts (wird gespiegelt gebaut): rundes Gehaeuse mit Deckel und Schraube, unten Block mit Licht- und Parkknopf"""
    p=P();p.add(lathe([(11.4,-32),(24,-32),(27,-29),(27.6,-24),(27.6,-10),(26,-6),(20,-5),(17,-3.6),(11.4,-3.6)],40,1.6),'plastik');p.add(rev([(27.7,-19.4),(27.0,-19),(27.0,-18.2),(27.7,-17.8)],40),'plastik');p+=bolt(5,8.6,3,typ='inbus',washer=False).xf(aim((.7,.7,0)),(18.8,18.8,-26))
    p.add(ext(rrect(19,30,3.4),0,22,2,k=1).xf(aim((-1,0,0),(0,0,1)),(-22,-3,-20)),'plastik');M=aim((0,-1,0),(1,0,0));p.add(ext(rrect(17,12,2),0,2.4,.9,k=1,bot=False).xf(M,(-34,-12.4,-20)),'gummi')
    for k in range(3):p.add(ext(rrect(3.4,.7,.2,24),0,.3,.05,k=1,bot=False).xf(M,(-36.6+k*2.2,-14.7,-22.6)),'dekorw')
    p.add(ext(V3([(-1.2,-3),(1.6,-2.4),(3,0),(1.6,2.4),(-1.2,3)]),0,.3,.05,k=1,bot=False).xf(M,(-34.4,-14.7,-17.6)),'dekorw');p.add(rev([(5.4,0),(5.4,6),(4.4,7.4),(0,7.4)],18).xf(aim((0,0,-1)),(-34,-3,-34.4)),'gummi');return p
# ---------------------------------------------------------------- Anzeige
SPC=V3([0,253,1063.]);DN=unit(V3([0,-.62,.785]));DU=unit(np.cross(DN,[1.,0,0]));DM=np.stack([V3([1.,0,0]),DU,DN],1)                                              # Mitte des Glases, Blickrichtung, oben
def anzeige():
    p=P();p.add(ext(rrect(104,68,5),-15,-.4,2.4,k=2).xf(DM,SPC),'plastik');p.add(ext(rrect(98,62,4),-.6,.4,.5,[rrect(84,48,1.6)],k=1).xf(DM,SPC),'schwarz');g=cap(ccw(rrect(84.4,48.4,1.6)),.05);g.UV=g.V[g.T][:,:,:2]/[84.4,-48.4]+.5;p.add(g.xf(DM,SPC),'tacho')
    for k in(-14,0,14):p.add(rev([(2.3,-.5),(2.3,1),(1.8,1.5),(0,1.6)],12).xf(DM,SPC+DM@V3([46.6,k,0])),'gummi')
    # zwei Haltearme von Schellen am Lenkerrohr
    for x in(-42,42):
        p.add(lathe([(17.6,-5),(21.4,-5),(22,-4.4),(22,4.4),(21.4,5),(17.6,5)],30,.5).xf(AX,BC+[x,0,0]),'plastik');b=BC[1:];h=(SPC+DN*-15)[1:];a=unit(h-b);n=V3([-a[1],a[0],0])[:2];o=[b+a*17+n*9,h+n*13,h-n*13,b+a*17-n*9];p.add(ext(fillet(V3([q for q in o]),3,24,True),x-3,x+3,.9,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'plastik');p+=onx(bolt(5,8.6,3,typ='inbus',washer=False),(x+(5.2 if x>0 else -5.2),b[0]+16.5*a[0]*-1,b[1]-16.5*a[1]),1 if x>0 else -1)
    return p
# ---------------------------------------------------------------- Lampen
LH=V3([0,356,990.]);LM=np.stack([V3([-1.,0,0]),V3([0,.10,1.]) /math.hypot(1,.1),V3([0,1.,-.10])/math.hypot(1,.1)],1)                                                 # x links, y oben, z vorwaerts
def halter():
    p=P()
    for s in(1,-1):p.add(tube([fp(s*30,27,694),V3([s*34,338,952]),V3([s*34,346,978])],[(0,5),(1,5)],10,fil=14),'plastik') if 0 else p.add(ext(fillet([(312,944),(332,946),(352,968),(354,982),(342,984),(330,966),(312,956)],[3,8,8,3,3,8,3],20,True),s*30-2.2 if s>0 else -32.2,s*30+2.2 if s>0 else -27.8,.8,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'plastik')
    return p
def scheinwerfer():
    """flacher Kasten mit zwei runden Linsen (Umbau des Auftraggebers)"""
    p=P();o=rrect(98,54,7);L=[V3([(sx*21+17.4*math.cos(a),17.4*math.sin(a)) for a in np.linspace(0,2*math.pi,29)[:-1]]) for sx in(-1,1)];q=P();q.add(ext(rrect(94,50,6),-2,28,2,k=1),'bruenier');q.add(ext(o,26,38,2.4,L,k=2),'bruenier')
    for i in range(5):q.add(ext(rrect(80,3,1),-12,0,.8,k=1).xf(t=(0,-18+9*i,0)),'bruenier')
    for sx in(-1,1):
        c=(sx*21,0,0);q.add(rev([(17.4,33),(15.5,30.4),(11.5,27.6),(7,26.2),(0,26)],28).xf(t=c),'chrom');q.add(ext(rrect(9,9,1.6),26,27.6,.5,k=1,bot=False).xf(t=c),'licht_vorn');q.add(rev([(17.4,33.6),(12,35.6),(6,36.6),(0,36.9)],28).xf(t=c),'glas');q.add(rev([(17.4,32.6),(17.4,37.4)],28).flip().xf(t=c),'bruenier')
    for x in(-43.4,43.4):
        for y in(-21.4,21.4):q+=bolt(3,5.4,1.6,typ='inbus',washer=False).xf(t=(x,y,37.8))
    for x in(-1,1):q+=bolt(5,9,3,typ='inbus',washer=False).xf(aim((x,0,0)),(x*46.6,-14,12))
    p+=q.xf(LM,LH);return p+halter()
def scheinwerfer_balken():
    """LED-Balken der Serie: 150 breit, acht Reflektoren, klares Mittelfeld"""
    p=P();q=P();q.add(ext(fillet([(-17,-4),(-17,24),(-14,30),(14,30),(17,24),(17,-4)],[4,4,2,2,4,4],20,True)[:,::1],-75,75,1.6,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'bruenier')
    for y in(-1,1):q.add(ext(rrect(156,42,1.2),0,2.2,.6,k=1).xf(aim((0,y,0),(0,0,1)),(0,y*17,18)),'plastik')
    for x in(-61,-46,-31,-16,16,31,46,61):
        n=14;q.add(rev([(7.2,33.4),(5,30.9),(2,30.4),(0,30.4)],n).xf(S=(1,1.6,1)).xf(t=(x,0,0)),'chrom');q.add(ext(rrect(3.4,3.4,.6,24),30.4,31.6,.4,k=1,bot=False).xf(t=(x,0,0)),'licht_vorn')
    q.add(ext(rrect(12,20,1),30,31.4,.4,k=1,bot=False),'licht_vorn');q.add(ext(rrect(148,29,2),30,36,1.4,k=1,bot=False),'glas');p+=q.xf(LM,LH+[0,0,-3]);return p+halter()
# ---------------------------------------------------------------- Frontmaske und Kotfluegel
MA=[(-66,684),(66,684),(78,670),(92,662),(95,640),(91,606),(76,566),(50,532),(-50,532),(-76,566),(-91,606),(-95,640),(-92,662),(-78,670)]
def _mk(t):return np.interp(t,[532,684],[41.,80.])                                       # schraege Knicklinie: halbe Breite des flachen Mittelfelds
def _mn(x,t):return 58.-.70*np.maximum(np.abs(x)-_mk(t),0.)
def maske():
    """mattes glattes Schild: ebene Mitte, zwei scharfe schraege Kanten, Seiten eben nach hinten gezogen, gerade Unterkante; Halter nur seitlich"""
    import shapely
    p=P();A=Polygon(fillet(MA,[7,7,9,8,20,40,20,9,9,20,40,20,8,9],12,True)).buffer(0);mi=Polygon([(-41,532),(41,532),(80,684),(-80,684)]).union(box(-41,500,41,532.01))
    def bahn(r):
        c=ccw(V3(shapely.segmentize(r,12.).coords)[:-1]);o=[]
        for a,b in zip(c,np.roll(c,-1,0)):
            o.append(a);ga,gb=(abs(q[0])-float(_mk(q[1])) for q in(a,b))
            if ga*gb<0:o.append(a+(b-a)*ga/(ga-gb))
        return V3(o)
    I=A.buffer(-1.3,join_style='mitre');gs=[]
    for h,g,v in((0.,I,1),(-3.4,A,-1)):
        for q in(g.intersection(mi),g.difference(mi)):
            V,T=_netz2d(q);k=Geo(np.c_[V[:,0],_mn(V[:,0],V[:,1])+h,V[:,1]],T);gs.append(k.flip() if v>0 else k)
    ci=bahn(I.exterior);d=np.roll(ci,-1,0)-np.roll(ci,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9;co=ci+np.c_[d[:,1],-d[:,0]]*1.3;gs.append(grid(np.stack([np.c_[c[:,0],_mn(c[:,0],c[:,1])+h,c[:,1]] for c,h in((ci,0.),(co,-1.3),(co,-3.4))]),False,True));g=gs[-1];z=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);gs[-1]=g if np.einsum('ij,ij->',z,g.V[g.T[:,0]]-V3([0,0,608]))>0 else g.flip();p.add(kanten(join([Geo(g.V,g.T) for g in gs]),20),'plastik')
    for sx in(-1,1):                                                                   # Halter: Klotz an der Gummischelle, dahinter Lasche mit Schraube
        for t0 in(602.,562.):
            nb=lambda x:float(_mn(x,t0+9))-3.5;o=[(66,nb(66)),(72,nb(72)),(80,nb(80)),(86,min(nb(86),27.)),(90,16),(70,16),(64,24)];g=ext(V3(o),t0,t0+18,1.2,k=1);p.add((g if sx>0 else g.mir()),'gummi')
    return fk(p)
KV_Y=np.array([783,772,745,700,640,580,520,460,410,378.]);KV_Z=np.interp(KV_Y,[378,410,460,520,560,580,640,700,745,783],[786,790,792,799,803,803,790,766,746,722]);KV_W=np.interp(KV_Y,[378,410,460,520,580,665,700,745,772,783],[46,47,52,58,62,66,62,48,30,16])
KV_H=np.interp(KV_Y,[378,460,520,600,665,745,783],[44,42,38,34,28,14,3.])
def kotfluegel_vorn():
    """lang und schmal: Mittelgrat, zwei Laengskanten, heruntergezogene Seiten; hinten zweites Teil nach unten"""
    def quer(y,z,w,h,m=17):
        v=np.array([-1,-.985,-.96,-.9,-.80,-.74,-.45,-.12,0,.12,.45,.74,.80,.9,.96,.985,1]);a=np.abs(v);d=np.interp(a,[0,.12,.45,.74,.80,.9,.96,1],[0,.03,.12,.24,.30,.62,.84,1.0])*h;return np.c_[v*w,np.full(m,y),z-d]
    from scipy.interpolate import PchipInterpolator as PC
    yy=np.concatenate([np.linspace(378,745,22),[757,768,777,783]]);f=lambda A:PC(KV_Y[::-1],A[::-1])(yy);Q=np.stack([quer(y,z,w,h) for y,z,w,h in zip(yy,f(KV_Z),f(KV_W),f(KV_H))]);p=P();p.add(schale(Q[::-1],3.),'lack2')
    # hinterer Teil: matter Kanal mit hohen Seitenwaenden, Ruecken gewoelbt, Vorderkante gerade, Spitze stumpf
    n=15;c=spline([(392,756),(345,744),(297,690),(274,655),(252,612)],n);e=spline([(402,724),(386,714),(326,667),(290,638),(258,609)],n);u=np.r_[np.linspace(0,.8,n-5),.86,.91,.95,.98,1.];c,e=[np.stack([np.interp(u,np.linspace(0,1,n),q[:,k]) for k in(0,1)],1) for q in(c,e)];w=np.interp(u,[0,.3,.6,.8,1],[45,46,42,36,33])*np.sqrt(1-np.clip((u-.78)/.225,0,1)**2);pr=V3([(0,0),(.40,.03),(.72,.14),(.80,.25),(.90,.62),(.985,.94),(1.,1.)]);pr=np.concatenate([(pr*[-1,1])[::-1][:-1],pr]);R=[]
    for (y,z),(ye,ze),b in zip(c,e,w):R.append(np.c_[pr[:,0]*b,y+(ye-y)*pr[:,1],z+(ze-z)*pr[:,1]])
    p.add(schale(V3(R),2.8),'plastik');s=P()
    for y,z,x in((434,768,50.5),(404,766,47.5)):s+=onx(bolt(6,11,3.2,typ='inbus'),(x,y,z-6))
    p+=s.both()
    for x in(-30,30):p.add(rev([(8,498.4),(8,474)][::-1],18).xf(FR,fp(x,6,0)),'bruenier')
    p.add(ext(rrect(84,56,8),0,3,1,k=1).xf(aim((0,-.02,1),(0,1,0)),(0,410,770)),'plastik') if 0 else None;return p
# ---------------------------------------------------------------- Gabel unten
@cached
def _fuss():
    def fn(x,y,z):
        d=s_cyl(x,y,z,(80,0,14),(80,0,62),24.5,3);d=smin(d,s_cyl(x,y,z,(58,32.2,0),(102,32.2,0),19,2),10);d=smin(d,s_box(x,y,z,(81,14,8),(20,18,15),4),8);d=smin(d,s_box(x,y,z,(80,34,-17),(17,8,9),2.5),5);d=smax(d,-s_box(x,y,z,(80,34,-22),(40,1.1,22),.1),.5);d=smax(d,-s_cyl(x,y,z,(80,0,46),(80,0,80),18.2,.2),.5);return smax(d,-s_box(x,y,z,(80,-22,34),(9,5,12),3),1.5)
    return sdf_geo(fn,(54,-30,-30),(108,56,66),2.1,tris=3200)
@cached
def schuetzer(stand=3):
    """schmale glaenzende Rinne: flache Aussenseite und Vorderseite, hinten offen (bronzenes Rohr sichtbar), oben runde Zunge ueber dem Aussenrohr, unten am Fuss verschraubt"""
    t=np.array([319,317.6,314,308,300,289,276,230,180,130,92,72,58,46.]);Q=[]
    for k in t:
        f=float(np.interp(k,[46,72,92],[33.4,31.4,29.4]));w=[(f,-8),(f,f-9.5),(f-2.8,f-2.8),(f-9.5,f),(-13,f),(-19,f-4)];w=fillet(w,[0,6,5,6,6,0],4);w=resample(w,40);L=39.;e=0. if k<=276 else 1-math.sqrt(max(0.,1-((k-276)/43.4)**2))
        m=.44*L;a,b=m*e,L-(L-m)*e;u=np.linspace(a,b,15);w=np.stack([np.interp(u,np.arange(40),w[:,j]) for j in(0,1)],1);Q.append(np.c_[80+w[:,0],w[:,1],np.full(15,k)])
    p=P();g=schale(V3(Q),2.6);c=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);r=g.V[g.T[:,0]]-V3([80,0,0]);n=len(g.T)//2;p.add(g,'lack2');return p
def _schuetzer_oft(t):return float(np.interp(t,[46,72,92],[33.4,31.4,29.4]))
def gabel_unten():
    p=P();p.add(rev([(18,30),(18,400)],36).xf(t=(80,0,0)),'edelstahl',.43);q=P();q.add(_fuss(),'kasten');q+=schuetzer();p+=q
    s=P()
    for k in(-24,24):s+=bolt(6,10.5,5,typ='inbus',washer=False).xf(aim((0,1,0)),(80+k*.42,42,-17))
    s+=bolt(5,9.5,3,typ='inbus').xf(aim((1,0,0)),(80+_schuetzer_oft(62)-.1,7,62));s+=bolt(5,9.5,3,typ='inbus').xf(aim((0,1,0)),(82,_schuetzer_oft(62)-.1,62));p+=s
    p+=schrift('E RIDE PRO',10.5,V3([[0,0,1.],[0,1.,0],[1.,0,0]])@np.diag([1.,1.,1.]) if 0 else np.stack([V3([0,0,1.]),V3([0,-1.,0]),V3([1.,0,0])],1),(80+29.35,6.5,132),'lack2',.45)
    p=p.both();p.add(rev([(6,-107),(6,-62)],20).xf(AX,(0,32.2,0)),'stahl');p.add(rev([(6,62),(6,105)],20).xf(AX,(0,32.2,0)),'stahl');p.add(lathe([(9.6,0),(9.6,5),(8.4,6),(5,6),(5,2),(0,2)],26,.5).xf(aim((1,0,0)),(102.4,32.2,0)),'gabelalu');p+=bolt(12,19,8,typ='mutter').xf(aim((-1,0,0)),(-102.4,32.2,0));return fk(p)
def zange_v():
    """links hinter dem Gabelfuss, zwei Schrauben, Halter am Fuss"""
    a=rad(196);d=V3([0,math.cos(a),math.sin(a)]);c=AF+[SX[VO],0,0]+d*97;n=V3([-1.,0,0]);M=np.stack([np.cross(d,n),d,n],1);p=zange().xf(M,c);p.add(ext(fillet([(596,372),(590,300),(566,262),(546,262),(540,276),(556,300),(552,330),(536,352),(540,366),(560,362)],[6,14,10,6,6,10,14,8,6,14],20,True),-79,-67,1.6,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'bruenier');return p
def leitung_unten():
    """Bremsleitung am linken Bein, unten beweglich: Huelse, in der das obere Stueck gleitet"""
    a=rad(196);d=V3([0,math.cos(a),math.sin(a)]);c=AF+[-72,0,0]+d*122;p=P();p.add(tube([c+[0,2,6],c+[2,-26,14],fp(-60,-58,40),fp(-58,-36,84),fp(-58,-24.6,130),fp(-58,-24.6,292)],3.4,12,fil=26),'kabel')
    for t in(150,282):p.add(ext(rrect(14,11,3),t-4,t+4,1,k=1).xf(FR,F0).xf(t=V3([-58.5,0,0])+NF*-25),'gummi')
    return p
def leitung_oben():
    """vom rechten Hebel im Bogen vor der Klemmung nach links, am linken Bein hinunter in die Huelse"""
    a=(GI+GM@HP)*[-1,1,1];d=(GM@HD)*[-1,1,1];p=P();q=[a,a+d*26,V3([74,338,1058]),V3([0,350,1078]),V3([-58,356,1062]),V3([-104,344,1010]),fp(-114,8,640),fp(-111,6,560),fp(-113,-10,520),fp(-104,-34,470),fp(-66,-32,400),fp(-58,-24.6,340),fp(-58,-24.6,205)];c=spline(q[:-2],54);c=np.concatenate([c,[q[-2],q[-1]]]);p.add(tube(c,np.interp(np.arange(len(c)),[0,38,44],[3.3,3.3,2.6]),9,caps='flat'),'kabel')
    p.add(tube([c[19],c[20],c[21],c[22]],4.3,12),'gabelalu');p.add(lathe([(3.2,-3),(4.8,-3),(4.8,3),(3.2,3)],16,.5).xf(aim(unit(c[15]-c[13])),c[14]),'gummi')
    for t in(648,):p.add(lathe([(23.1,t),(25,t),(25,t+7),(23.1,t+7)],30,.5).xf(t=(-80,0,0)).xf(FR,F0),'gummi');p.add(ext(rrect(12,12,4),t-1,t+8,1,k=1).xf(FR,fp(-110,4,0)),'gummi')
    return p
def kabel_lenker():
    """fuenf schwarze Leitungen (mit der vorderen Bremsleitung): im Bogen vor der Klemmung hinunter, durch den Spalt hinter dem Scheinwerfer, gebuendelt hinter der Maske, Ende vorn am Lenkrohr (dreht dort spurlos mit)"""
    p=P();a=GI+GM@HP;d=GM@HD;m=V3([-1.,1,1])
    b=GI+GM@V3([-10,8,-76.]);r=(GI+GM@V3([-22,4,-33.]))*m;e=SPC-DN*14+DU*4
    W=[([a,a+d*24,V3([-128,334,1064]),V3([-76,349,1083]),V3([-40,351,1070])],-21.,3.0),
       ([b,b-GO*22+[0,14,-8],V3([-150,318,1046]),V3([-92,345,1066]),V3([-52,349,1058]),V3([-30,346,1042])],-11.,2.5),
       ([e,e-DN*14+[0,12,-1],V3([-2,336,1066]),V3([0,345,1050])],0.,2.4),
       ([r,r-(GO*m)*26+[0,10,-6],V3([130,318,1046]),V3([74,347,1078]),V3([32,350,1066])],11.,2.5)]
    for i,(k,x,rr) in enumerate(W):
        y=[(-24,38,590),(-28,38,590),(-18,43,590),(-13,39,590)][i];p.add(tube(spline(k+[V3([x,338.6,1020]),V3([x,338.4,986]),V3([x*.95,345,952]),fp(-9+x*.62,40.5,645),fp(*y),fp(-13+6*i,14,566),fp(-9+5*i,SN+18,556)],44),rr,7),'kabel')
    for t in(604,):p+=kabelbinder(fp(-20,39.5,t),UF,9.5,m='gummi')
    p+=kabelbinder(V3([-5,338.5,1003]),V3([0,0,1.]),0.,m='gummi') if 0 else P((ext(rrect(31,9.4,4.4),-2.6,2.6,.7,k=1).xf(t=(-5,338.5,1026)),'gummi',None));return p
# ---------------------------------------------------------------- Spiegel (rund, rechts, haengt unter dem Lenker)
SPF=V3([208.,262,1049.])
def spiegel():
    c=V3([290,242,953.]);p=P();p.add(lathe([(11.4,-6),(15.6,-6),(16.2,-5),(16.2,5),(15.6,6),(11.4,6)],26,.6).xf(aim(GO*[-1,1,1]),SPF),'plastik');p+=bolt(5,9,3,typ='inbus',washer=False).xf(aim((0,1,0)),SPF+[0,15.6,-4]);p.add(tube(spline([SPF+[1,0,-13],SPF+[8,-2,-40],SPF+[32,2,-70],c+[-30,19,24],c+[-5,18.5,3],c+[1,14.5,-2]],20),4.,12),'plastik')
    M=aim(unit(V3([-.24,-1,.20])),(0,0,1));p.add(lathe([(0,-18),(5,-17.4),(7.6,-14.5),(8,-11.5),(11,-8.4)],24,.8).xf(M,c),'plastik');p.add(lathe([(0,-9),(30,-9),(41,-6.6),(48,-1),(49.4,4),(49,6.4),(48.2,6.9),(47.8,6.2)],52,2.).xf(M,c),'plastik');p.add(rev([(48,6.1),(26,6.8),(0,7)],52).xf(M,c),'spiegel');return p
