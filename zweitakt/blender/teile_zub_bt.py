#!/usr/bin/env python3
"""Zubehoer Beta RR Motard 50 (Update 0.2.4), gebaut am fertigen beta.glb. Vorbilder: Produktbilder aus den Laeden (Adressen im Standblatt), Formen selbst gebaut, keine Firmenzeichen.
Teile, die es auch fuer andere Mopeds gibt, tragen bau='bt' (nur die Beta, Dateien <id>_bt_beta.glb)."""
from teile_zub_nin import *
from shapely.geometry import Point,LineString,Polygon
from shapely.ops import unary_union
from teile_zub_sim import kopie,strahler,lampe_mitte,tafel_vorn
BT=dict(bau='bt')
XZ_=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)                                # Umriss (x,z), Dicke nach hinten (-y)
Q_=lambda *a:V3(a,float)
# ---------------------------------------------------------------- Blinker
HST={-1:Q_(-66,-838,948),1:Q_(66,-838,948)};VST={-1:Q_(-99.5,394,1012),1:Q_(99.5,394,1012)}        # Stutzen am Heck und an der Gabelbruecke
def stiel(p,l0=0.,l1=26.):
    """Gummistiel mit Falten, innen Bund, aussen Mutter: Achse +x"""
    X=aim((1,0,0));p.add(rev([(0,l0),(8.2,l0),(9.2,l0+1),(9.2,l0+5),(7.2,l0+7)]+[(7.2-.9*(i%2),l0+7+i*(l1-l0-9)/6) for i in range(1,7)]+[(6.4,l1-1.5),(6.4,l1),(0,l1)],22).xf(X),'gummi')
    p.add(ext(circle(6.6,6),l1,l1+4.4,.5,k=1).xf(X),'schraube');p.add(rev([(0,l1+4),(4.2,l1+4),(4.2,l1+9),(0,l1+9)],14).xf(X),'schraube')
def huelse_(S_,n=26):
    """Koerper aus Superellipsen: S_ = (x, halbe Tiefe, halbe Hoehe, Mitte y, Mitte z)"""
    R=[np.stack([np.full(n,x),superell(a,b,2.6,n)[:,0]+y,superell(a,b,2.6,n)[:,1]+z],1) for x,a,b,y,z in S_];return aussen(loft(np.stack(R),True,(True,True)))
def blk_led(p,x0=30.):
    """Mini-LED: matter Tropfen, ovales Fenster mit drei LED hinter klarem Glas"""
    S_=[(x0,5.4,5.4,0,0),(x0+6,5.8,5.8,0,0),(x0+14,8.2,7.4,0,0),(x0+24,9.6,9.2,0,0),(x0+38,9.9,9.6,0,0),(x0+50,9.0,8.6,0,0),(x0+57,6.4,6.2,0,0),(x0+59.5,3.4,3.4,0,0)];p.add(huelse_(S_),'plastik')
    E=lambda a,b,n=40:np.stack([x0+36+a*np.cos(np.linspace(0,2*math.pi,n+1)[:-1]),b*np.sin(np.linspace(0,2*math.pi,n+1)[:-1])],1)
    p.add(ext(E(17.5,7.8),6.,11.4,1.1,[E(14.6,5.4)[::-1]],k=2).xf(XZ_),'schwarz');p.add(ext(E(14.8,5.6),6.,8.6,.2,k=1).xf(XZ_),'chrom')
    for i in(-1,0,1):p.add(ext(rrect(5.4,5.4,1.2,c=(x0+36+i*8,0)),8.4,9.8,.5,k=1).xf(XZ_),'blinker')
    p.add(ext(E(14.9,5.7),10.3,11.2,.5,k=2).xf(XZ_),'glas')
def blk_dreieck(p,x0=30.):
    """kleiner Dreieckblinker: spitz am Stiel, breite Kante aussen, orange geriffeltes Glas im schwarzen Rahmen"""
    o=ccw(fillet([(x0+2,-5),(x0+2,5),(x0+40,16),(x0+46,12),(x0+46,-12),(x0+40,-16)],[3,3,7,5,5,7],14,True));p.add(ext(o,-9,7.,2.6,k=3).xf(XZ_),'plastik');i=inset(o,2.2);p.add(ext(o,6.,8.6,.8,[i[::-1]],k=1).xf(XZ_),'schwarz')
    p.add(ext(i,5.,8.9,1.1,k=2).xf(XZ_),'blinker')
    for k in range(6):x=x0+10+k*6.2;h=np.interp(x,[x0+2,x0+40,x0+46],[4.,13.,11.])-1.4;p.add(tube([(x,-8.7,-h),(x,-8.7,h)],.8,6),'blinker')
def blk_lauf(p,x0=30.):
    """Lauflicht: flache Klinge, acht Felder in einer schwarzen Leiste, die sich nach aussen fuellen"""
    o=ccw(fillet([(x0,-5),(x0+8,-8.4),(x0+72,-6.2),(x0+88,.6),(x0+72,5.4),(x0+8,8.0),(x0,5)],[3,7,16,2.4,16,7,3],14,True));p.add(ext(o,-6.5,6.,2.4,k=3).xf(XZ_),'schwarz')
    p.add(ext(ccw(fillet([(x0+9,-5.8),(x0+71,-4.2),(x0+79,.2),(x0+71,3.8),(x0+9,5.4)],[1.6,6,1.4,6,1.6],14,True)),5.6,6.9,.4,k=1).xf(XZ_),'plastik')
    for i in range(8):
        a,b=x0+11.4+i*7.7,x0+17.9+i*7.7;h=lambda x:np.interp(x,[x0+9,x0+71,x0+80],[4.4,3.0,1.0]);p.add(ext(ccw(fillet([(a,-h(a)),(b,-h(b)),(b,h(b)-.3),(a,h(a)-.3)],.9,24,True)),6.4,8.1,.7,k=1).xf(XZ_),'lauf',(i+.5)/8)
MATS['lauf']=((.9,.4,.05,1),0,.2);VOR['lauf']=((.9,.4,.05,1),0,.2)
def lage(p,R,o):
    """Drehung oder Spiegelung: Flaechen bleiben aussen"""
    D=np.linalg.det(R);Q=P()
    for g,m,b in p.it:Q.add(Geo(g.V@R.T+o,g.T if D>0 else g.T[:,::-1],None if g.UV is None else(g.UV if D>0 else g.UV[:,::-1])),m,b)
    return Q
def blk(B,form):
    """vier Blinker auf Gummistielen an den Serienstellen; leuchtet nach hinten bzw. vorn"""
    for q,s in(('l',-1),('r',1)):
        for v,o,el in((0,HST[s],'frame'),(1,VST[s],'steer')):
            p=P();stiel(p,0.,26.);form(p,33.);x=unit(Q_(s,0,.10));y=Q_(0,-1. if v else 1.,0);z=Q_(-x[2]*s,0,abs(x[0]));B.an(el,lage(p,np.stack([x,y,z],1),o),('__v' if v else '__h')+q)
@teil('blinker','bli_mini','beta',**BT)
def _(B):blk(B,blk_dreieck)
@teil('blinker','er_bli_mini','beta',**BT)
def _(B):blk(B,blk_led)
@teil('blinker','bli_lauf','beta',**BT)
def _(B):blk(B,blk_lauf)
# ---------------------------------------------------------------- Ruecklichter: sitzen in der Aussparung unter der Heckspitze (x +-50, y -924..-940, z 933..954)
def led_reihe(p,xs,z,b,h,y,m='licht_hinten'):
    for x in xs:p.add(ext(rrect(b,h,min(b,h)*.25,c=(x,z)),-y-.2,-y+1.6,.5,k=1).xf(XZ_),m)
def rl_kasten(p,z=943.4,b=99.,h=20.6,y0=-922.,y1=-937.,r=5.,m='plastik'):
    o=rrect(b,h,r,c=(0,z));p.add(ext(o,-y0,-y1,.6,[inset(ccw(o),2.)],k=2).xf(XZ_),m);p.add(ext(inset(ccw(o),1.8),-y0,-y0+3.,.2,k=1).xf(XZ_),'schwarz');return inset(ccw(o),2.4)
def birne_unten(p,x=0.,y=-931.,z=933.4):p.add(ext(rrect(24,7,2),-1.2,.8,.4,k=1).xf(t=(x,y,z)),'glas')                 # weisses Fenster: beleuchtet das Schild
@teil('ruecklicht','rue_led','beta',**BT)
def _(B):
    """zwei Reihen LED im Spiegelbett hinter klarem Glas"""
    p=P();i=rl_kasten(p);p.add(ext(i,925.,926.4,.2,k=1).xf(XZ_),'chrom')
    for z in(939.,947.6):led_reihe(p,[-41.4+k*6.9 for k in range(13)],z,5.2,5.6,-926.4)
    for k in range(14):p.add(ext(rrect(1.1,15.4,.4,c=(-44.85+k*6.9,943.4)),926.2,929.6,.3,k=1).xf(XZ_),'chrom')
    p.add(ext(i,934.6,936.4,.6,k=2).xf(XZ_),'glas');birne_unten(p);B.an('frame',p)
@teil('ruecklicht','rue_infinity','beta',**BT)
def _(B):
    """flaches Sechseck: leuchtender Ring, dahinter dunkles Glas, Bremslicht als Balken in der Mitte"""
    p=P();z=943.4;p.add(ext(rrect(99,20.6,5,c=(0,z)),921,924,.4,k=1).xf(XZ_),'schwarz');s=lambda d:ccw(V3([(-50+d*1.12,z),(-41+d*.42,z-10.4+d),(41-d*.42,z-10.4+d),(50-d*1.12,z),(41-d*.42,z+10.4-d),(-41+d*.42,z+10.4-d)]))
    p.add(ext(fillet(s(0),1.6,30,True),922,938.5,.5,[s(1.8)],k=2).xf(XZ_),'plastik');p.add(ext(s(1.4),922,926,.2,k=1).xf(XZ_),'schwarz')
    p.add(ext(s(2.),930,937.4,.6,[s(5.)],k=2).xf(XZ_),'licht_hinten');p.add(ext(s(4.4),929,934.6,.4,k=1).xf(XZ_),'schwarz');p.add(ext(ccw(V3([(-26,z-1.6),(26,z-1.6),(28.4,z),(26,z+1.6),(-26,z+1.6),(-28.4,z)])),934.2,936.2,.6,k=1).xf(XZ_),'licht_hinten')
    birne_unten(p);B.an('frame',p)
@teil('ruecklicht','rue_eckig','beta',**BT)
def _(B):
    """grosser eckiger Kasten auf einem Blechwinkel hinter der Heckspitze: rotes Riffelglas, weisser Streifen fuers Schild, Chromrand"""
    p=P();rl_kasten(p,h=20.);p.add(ext(rrect(96,17,4,c=(0,943.4)),925,929,.8,k=1).xf(XZ_),'plastik');p.add(band([(0,-927,945),(0,-944,947),(0,-952,951),(0,-953,964),(0,-953,1006)],46,2.6,(1,0,0),5),'schwarz')
    for x in(-15,15):p+=bolt(5,typ='inbus').xf(aim((0,0,-1)),(x,-938,944.6))
    c=(0,985);p.add(ext(rrect(94,50,7,c=c),954,966,1.4,k=2).xf(XZ_),'schwarz');p.add(ext(rrect(96,52,8,c=c),964,969,1.2,[rrect(87,43,5,c=c)[::-1]],k=2).xf(XZ_),'chrom');p.add(ext(rrect(88,33,5,c=(0,990.4)),965,981,2.4,k=3).xf(XZ_),'licht_hinten')
    for x in range(-39,40,6):p.add(tube([(x,-980.6,976.5),(x,-980.6,1004.5)],1.1,6),'licht_hinten')
    p.add(ext(rrect(88,9.6,3,c=(0,968.6)),965,978,1.6,k=2).xf(XZ_),'glas');p.add(ext(rrect(80,6,2,c=(0,968.6)),965,969.4,.3,k=1).xf(XZ_),'spiegel')
    for x in(-36,36):p+=bolt(3.4,typ='inbus',washer=False).xf(aim((0,-1,0)),(x,-980.4,990.4))
    B.an('frame',p)
@teil('ruecklicht','jt_ken_licht','beta',**BT)
def _(B):
    """LED-Ruecklicht mit klarem Glas: links und rechts je acht rote LED im Spiegelbett, in der Mitte ein klares Feld"""
    p=P();i=rl_kasten(p,b=99.6,h=21.);z=943.4;p.add(ext(i,925.,926.2,.2,k=1).xf(XZ_),'spiegel')
    for g in(-1,1):
        p.add(ext(rrect(1.6,16,.5,c=(g*14.5,z)),925,933,.4,k=1).xf(XZ_),'schwarz')
        for x in(19.4,26.8,34.2,41.6):
            for d in(-4.,4.):p.add(rev([(3.2,0),(3.2,1.2),(2.5,3.),(1.3,4.),(0,4.4)],14).xf(aim((0,-1,0)),(g*x,-926.,z+d)),'licht_hinten')
    for d in(-4.4,0,4.4):p.add(ext(rrect(23,2.6,1.,c=(0,z+d)),926,928.4,.8,k=2).xf(XZ_),'licht_hinten')
    p.add(ext(inset(i,.3),933.6,936.,.8,k=2).xf(XZ_),'glas');birne_unten(p);B.an('frame',p)
# ---------------------------------------------------------------- Kennzeichenhalter: am Unterboden des Hecks (z 921..934) verschraubt
def ken_platte(B,ort,neig,breit=104,hoch=120,m='schwarz',eltern='frame'):
    M=schild_marken(B,ort,neig,eltern,tiefer=35.);o=V3(ort,float);return M,o,schildtraeger(breit,hoch,m=m).xf(M,o+M@V3([0,3.5,0]))
@teil('kennzeichen','ken_kurz','beta',**BT)
def _(B):
    """zwei gelochte Alustreben, kleiner Traeger ganz dicht unter dem Licht"""
    M,o,_=ken_platte(B,(0,-957,842),20);p=P((ext(rrect(100,46,7),0,2.6,.6,[rr(16,5.2,2.5,(x,z)) for x in(-34,34) for z in(-10,10)]+[rr(22,22,6)],k=1).xf(XZ_).xf(M,o+M@V3([0,3.4,34])),'schwarz',None))
    for x in(-20,20):
        a=o+M@V3([x,4.4,14]);b=o+M@V3([x,4.8,52]);p.add(band([a,b,(x,-918,926.5),(x,-874,921)],15,3.2,(1,0,0),7),'alu');p+=bolt(5,typ='mutter',washer=False).xf(aim(M[:,1]),o+M@V3([x,6.4,42]));p+=bolt(5,typ='inbus').xf(aim((0,.12,-1)),(x,-884,919.6))
    kennleuchte(p,M,o+M@V3([0,-7,76]),46);p.add(band([o+M@V3([0,4.6,40]),o+M@V3([0,4.6,67]),o+M@V3([0,-4,77])],18,2,(1,0,0),5),'schwarz');B.an('frame',p)
@teil('kennzeichen','ken_heck','beta',**BT)
def _(B):
    """Schild flach unter dem Heck: zwei gekantete Wangen aus schwarzem Blech hinter dem Schild, Querblech unters Heck geschraubt, kleine LED-Leuchte"""
    M,o,p=ken_platte(B,(0,-890,840),50,104,118);q=lambda s_,a:tuple((o+M@V3([0,a,s_]))[1:])
    w=ccw(fillet([q(-34,3.2),q(44,3.2),q(68,9.),(-822,918.4),(-772,911.8),(-784,884),q(-34,19)],[3,8,8,3,6,26,5],16,True))
    for x in(-40,40):
        p.add(ext(w,x-1.6,x+1.6,.6,[circle(7,18,(-814,893)),circle(4.5,16,(-842,862))],k=1).xf(np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float)),'schwarz')
        for t in(-20,34):c=o+M@V3([x-np.sign(x)*8,4,t]);p.add(ext(rrect(16,14,2.5),0,2.4,.5,k=1).xf(np.stack([(1,0,0),M[:,2],-M[:,1]],1)*V3([1,1,1]),o+M@V3([x-np.sign(x)*8,5.4,t])),'schwarz');p+=bolt(4,typ='inbus').xf(aim(M[:,1]),o+M@V3([x-np.sign(x)*8,5.4,t]))
    p.add(band([(0,-822,917.2),(0,-797,915.),(0,-772,910.6)],82,2.6,(1,0,0),2),'schwarz')
    for x in(-24,24):p+=bolt(5,typ='inbus').xf(aim((0,.12,-1)),(x,-797,913.6))
    kennleuchte(p,M,o+M@V3([0,-8,76]),54);p.add(band([o+M@V3([0,5,46]),o+M@V3([0,5,67]),o+M@V3([0,-4,77])],20,2,(1,0,0),5),'schwarz');B.an('frame',p)
@teil('kennzeichen','ken_seite','beta',**BT)
def _(B):
    """Halter an der Hinterachse links: gekantetes Stahlblech unter der Achsmutter, Schild steht neben dem Reifen und zeigt nach hinten"""
    n=Q_(-146,-705,307);o=Q_(-206,-812,392);w=math.radians(12);B._kette('swingarm');a=math.radians(9);v=unit(Q_(math.sin(w),math.cos(w),-math.sin(a)));u=unit(Q_(0,0,1)-v*v[2]);M=dirR(v,u)
    for k,h in(('schild',0.),('schild_gross',35.)):B.N.append(Node(B.pre+'__'+k,'swingarm',o-u*h,M))
    p=schildtraeger(104,120).xf(M,o+M@V3([0,3.5,0]));S_=[n+Q_(-1.5,0,0),n+Q_(-1.5,-46,30),o+M@V3([16,34,-16]),o+M@V3([4,7.4,-10]),o+M@V3([-24,7.4,-8])];p.add(band(S_,30,4,(0,.55,.83),9),'schwarz')
    p.add(rev([(8.6,-3.6),(17,-3.6),(17,.4),(8.6,.4)],28).xf(aim((-1,0,0)),n),'schwarz');p.add(ext(circle(13.4,6),0,9,1,k=1).xf(aim((-1,0,0)),n+Q_(-.4,0,0)),'schraube');p.add(rev([(0,8),(7.6,8),(7.6,13),(6.6,14),(0,14)],18).xf(aim((-1,0,0)),n),'stahl')
    for x in(-18,-2):p+=bolt(5,typ='mutter',washer=False).xf(aim(M[:,1]),o+M@V3([x,9.4,-9]))
    kennleuchte(p,M,o+M@V3([0,-7,76]),50);p.add(band([o+M@V3([0,4.6,52]),o+M@V3([0,4.6,67]),o+M@V3([0,-4,77])],18,2,M[:,0],4),'schwarz');B.an('swingarm',p)
# ---------------------------------------------------------------- Offene Luftfilter: gebogener Gummihals am Vergaser vorbei an der Federbeinaufnahme, Filter rechts hinter dem Rahmenrohr
FA,FE=Q_(5,-76,643),Q_(90,-149,701)
def filterhals(p,e):
    w=spline([FA+Q_(.4,5,-2.4),FA,Q_(12,-90,656),Q_(38,-112,676),Q_(66,-132,692),FE,FE+(e-FE)*.2],34);r=np.interp(np.linspace(0,1,len(w)),[0,.10,.2,.8,1],[21,20.5,15.2,15.2,20]);p.add(tube(w,r,24,caps='flat',exakt=True),'gummi')
    for a,b,q in((FA,Q_(.06,-.91,.41),21.6),(FE+(e-FE)*.06,e-FE,19.4)):p.add(rev([(q-1.2,-4),(q+.6,-4),(q+.6,4),(q-1.2,4)],36).xf(aim(unit(b)),a),'edelstahl');M=aim(unit(b));p.add(ext(rrect(12,9,2),q-1,q+6,.8,k=1).xf(np.stack([M[:,1],M[:,2],M[:,0]],1),a),'schraube')
@teil('luftfilter','bt_luf_sport','beta')
def _(B):
    """kegeliger Sportfilter: rote Baumwollfalten hinter Drahtgewebe, Gummifuss, Chromkappe"""
    e=Q_(146,-151,688);d=unit(e-FE);L=float(np.linalg.norm(e-FE));M=aim(d);p=P();filterhals(p,e);p.add(rev([(16,2),(30,4),(38.5,7),(39.5,9),(39.5,17),(37,18.5),(16,18.5)],52).xf(M,FE),'gummi')
    H=L-26;n=46;p.add(gummi_rohr(H,lambda a,z:36.4-z/H*5.+1.5*np.abs(((a*n/(2*math.pi))%1)*2-1)*2-1.5,None,n*4,H/2,m='licht_hinten' if False else 'rot').xf(M,FE+d*17),'rot')
    for k in range(5):z=6+k*(H-12)/4;p.add(rev([(37.5-z/H*5,-.7),(38.5-z/H*5,0),(37.5-z/H*5,.7),(36.6-z/H*5,0)],60,closed_prof=True).xf(M,FE+d*(17+z)),'edelstahl')
    p.add(rev([(20,0),(33.6,0),(34.6,1.2),(34.6,8),(32,12),(24,14.4),(0,15.4)],52).xf(M,FE+d*(L-10)),'chrom');B.an('frame',p)
@teil('luftfilter','bt_luf_renn','beta',farbe=['#c8a11a',0.,.95])
def _(B):
    """Rennfilter aus zwei Lagen Schaum: grobe gelbe Haube, schwarze Feinlage am Fuss, Spannband"""
    e=Q_(152,-152,686);d=unit(e-FE);L=float(np.linalg.norm(e-FE));M=aim(d);p=P();filterhals(p,e);rng=np.random.default_rng(3);nt=72
    def schaum(L_,R,r,m,o,dz=2.6,am=.55):
        nz=int(L_/dz);z=np.linspace(0,L_,nz+1);t=np.arange(nt)*2*math.pi/nt;q=np.array([R(v) for v in z])[:,None]+rng.uniform(-am,am,(nz+1,nt))+.5*np.sin(t*9+z[:,None]*.5);g=grid(np.stack([q*np.cos(t),q*np.sin(t),np.repeat(z[:,None],nt,1)],2),False,True);w=np.cross(g.V[g.T[0,1]]-g.V[g.T[0,0]],g.V[g.T[0,2]]-g.V[g.T[0,0]])@(g.V[g.T[0]].mean(0)*V3([1,1,0]));g=g if w>0 else g.flip();p.add(g.xf(M,o),m)
    schaum(22,lambda z:30+9*math.sin(min(z/14,1)*math.pi/2),0,'sitz',FE+d*4);p.add(rev([(16,3),(31,4)],40).xf(M,FE).flip(),'gummi')
    l=L-14;schaum(l,lambda z:40.5-3.*z/l if z<l-16 else max(1.,(40.5-3*z/l)*math.sqrt(max(1-((z-l+16)/16.2)**2,.0))),0,'rot',FE+d*22);p.add(rev([(39.6,-3.5),(41.6,-3.5),(41.6,3.5),(39.6,3.5)],56).xf(M,FE+d*25),'edelstahl');B.an('frame',p)
# ---------------------------------------------------------------- Griffe
def griff_bt(B,fr,fm=None,nt=44,dz=2.6,farbe='rot'):
    """Gummigriff mit eigenem Muster fr(Winkel, z, L); aussen eine Kappe, in der das Lenkerrohr endet"""
    for s in'lr':
        a,d,L=griff_achse(B,s);M=aim(d,(0,0,1));r0=15.6;st=lambda x,u,v:np.clip((x-u)/(v-u),0,1);bund=lambda z:7.5*(1-st(z,4.5,7.))+2.6*st(z,L-7,L-4)
        da,h=2*math.pi/nt,L/int(L/dz);p=gummi_rohr(L,lambda A,z:r0+bund(z)+fr(A,z,L),None if fm is None else(lambda A,z:fm((np.floor(A/da)+.5)*da,(np.floor(z/h)+.5)*h,L)),nt,dz,farbe);p.add(rev([(11.2,-.2),(r0+7.3,-.2),(r0+7.5,.4)],nt),'gummi');p.add(rev([(r0+2.6,L-.2),(r0+2.,L+2.5),(r0-1,L+9),(r0-3,L+10.6),(0,L+11)],nt),'gummi');B.an('steer',p.xf(M,a),'__'+s,ang=48)
@teil('griffe','gri_sport','beta',farbe=['#8a8d90',0.,.75],**BT)
def _(B):
    """Sportgriff aus zwei Gummisorten: schwarze Waffel, graue glatte Baender innen und aussen"""
    griff_bt(B,lambda a,z,L:1.35*np.clip(np.sin(a*11)*2.4,-.2,1)*np.clip(np.sin(z*2*math.pi/9.)*2.4,-.2,1)*(z>24)*(z<L-22)+.8*((z>9)&(z<=21)|(z>=L-20)&(z<L-9)),lambda a,z,L:((z>9)&(z<21))|((z>L-20)&(z<L-9)),66,2.5)
@teil('griffe','jt_gri_domino','beta',farbe=['#b01216',0.,.7],**BT)
def _(B):
    """zweifarbig: Rauten auf der Daumenseite, bunte Felder am Handballen"""
    I=lambda a,z,L:((np.abs(np.angle(np.exp(1j*(a-1.35))))<.95)&(z>13)&(z<L-12)&(((z-13)%19.6)<15.4));griff_bt(B,lambda a,z,L:np.where(I(a,z,L),1.1,1.2*np.clip(np.sin(a*9+z*.5)*2.2,-.2,1)*np.clip(np.sin(a*9-z*.5)*2.2,-.2,1)*(z>9)*(z<L-9)),I,64,2.4)
@teil('griffe','gri_chrom','beta',**BT)
def _(B):
    """polierte Rohre mit fuenf eingelegten Gummiringen"""
    for s in'lr':
        a,d,L=griff_achse(B,s);M=aim(d,(0,0,1));n=5;w=(L-26)/n;q=[(11.4,.4),(21.6,.4),(23.2,1.6),(23.2,4.8),(21.8,6),(17,6.6),(16.4,9)];r=[]
        for i in range(n):z=13+i*w;q+=[(16.4,z),(15.2,z+.8),(15.2,z+6.2),(16.4,z+7)];r.append(z)
        q+=[(16.4,L-6),(18.4,L-4.6),(18.4,L-.8),(16.8,L+.8),(15,L+1),(15,L+7),(12.4,L+10.4),(0,L+11.2)];p=P((rev(q,56).xf(M,a),'chrom',None))
        for z in r:p.add(rev([(15,z+.9),(16.9,z+1.3),(17.3,z+3.5),(16.9,z+5.7),(15,z+6.1)],48).xf(M,a),'gummi')
        p+=bolt(5,typ='inbus',washer=False).xf(M,a+d*(L+11));B.an('steer',p,'__'+s,ang=48)
# ---------------------------------------------------------------- Handschuetzer
def duenn(Q,d,n=None):
    """gewoelbte Schale aus einem Punktgitter (u laengs, v hoch) mit echter Dicke und geschlossenem Rand"""
    N=normalen(Q) if n is None else n;R=np.concatenate([Q+N*d/2,(Q-N*d/2)[:,::-1]],1);return loft(R,True,(True,True))
def schutz_schale(g,W,Zm,Hu,Ho,d=2.8,nu=41,nv=13,bauch=9.):
    """W = Verlauf (x,y) von innen nach aussen, Zm Mitte, Hu/Ho = Hoehe nach unten/oben entlang des Verlaufs (0..1)"""
    w=spline([(x*g,y,0) for x,y in W],nu);t=np.linspace(0,1,nu);v=np.linspace(-1,1,nv);T=np.gradient(w,axis=0);T/=np.linalg.norm(T,axis=1)[:,None];n=np.stack([T[:,1]*g,-T[:,0]*g,0*t],1);n=np.where(n[:,1:2]<0,-n,n) if n[nu//2,1]<0 else n
    Q=np.zeros((nu,nv,3));hu=np.interp(t,*Hu);ho=np.interp(t,*Ho)
    for i in range(nu):
        for j,q in enumerate(v):Q[i,j]=w[i]+[0,0,Zm+(q*ho[i] if q>0 else q*hu[i])]-n[i]*(bauch*q*q)
    p=aussen_(duenn(Q,d));return p,Q,n
def aussen_(g):
    """Vorzeichen des Rauminhalts bestimmt aussen"""
    a,b,c=[g.V[g.T[:,i]]-g.V.mean(0) for i in range(3)];return g if (np.cross(a,b)*c).sum()>0 else g.flip()
SW=[(204,368),(244,382),(302,387),(364,375),(410,340),(430,293)];SH=([0,.06,.22,.5,.78,.93,1],[14,24,40,46,38,24,12]);SO=([0,.06,.22,.5,.78,.93,1],[12,20,38,50,44,30,14])
def buegelweg(g):return [Q_(g*x,y,z) for x,y,z in((407,238,1119),(424,262,1117),(421,308,1115),(396,340,1113),(350,362,1111),(290,371,1106),(232,364,1086),(178,356,1076),(154,336,1074))]
def lenkerschelle(p,g,x=147.,m='schwarz'):
    """zweiteilige Schelle um das Lenkerrohr, innen neben dem Spiegelfuss"""
    c=Q_(g*x,302.,1096.8);a=unit(Q_(g*(200-150),294.5-302,1116-1097));p.add(rev([(10.9,-9),(18,-9),(18.6,-8),(18.6,8),(18,9),(10.9,9)],34).xf(aim(a),c),m);return c,a
@teil('griffe','bt_gri_schutz','beta',farbe=['#eeeeea',0.,.4],mit=['griffe__stock__l','griffe__stock__r'])
def _(B):
    """geschlossener Schutz: Alubuegel vom Lenkerende bis zur Schelle innen, davor die weisse Schale mit Rippen, Luftschlitzen und zwei Schrauben"""
    for s,g in(('l',-1),('r',1)):
        p=P();W=spline(buegelweg(g),44);p.add(band(W,17,5.,(0,0,1),4),'alu');c,a=lenkerschelle(p,g);p.add(band([W[-1]+Q_(g*3,2,0),c+Q_(g*8,12,-24),c+Q_(0,6,-21)],16,6,(0,0,1),5),'alu')
        p.add(rev([(0,0),(12.6,0),(13.6,1),(13.6,12),(12,14),(0,14)],30).xf(aim((g,-.12,0)),(g*399,236.5,1119)),'schwarz');p+=bolt(8,typ='inbus').xf(aim((g,-.12,0)),Q_(g*413,234.6,1119));p.add(band([Q_(g*404,232,1119),Q_(g*407,248,1118)],17,5,(0,0,1),3),'alu')
        G,Q,n=schutz_schale(g,SW,1108,SH,SO);p.add(G,'rot');nu=len(Q)
        for j,dz in((3,0),(9,0)):p.add(tube(Q[5:-5,j]+n[5:-5]*1.6,1.7,8),'rot')                                                             # zwei Sicken
        for i in(13,17,21):                                                                                                               # Luftschlitze
            a_,b_=Q[i,5]+n[i]*1.5,Q[i,8]+n[i]*1.5;p.add(tube([a_,b_],[2.6,2.6],10),'schwarz')
        for i in(11,29):
            o=Q[i,6];k=W[np.argmin(np.linalg.norm(W-o,axis=1))];p.add(tube([k,o],6.5,14),'schwarz');p+=bolt(6,typ='inbus').xf(aim(n[i]),o+n[i]*1.6)
        B.an('steer',p,'__'+s)
@teil('griffe','er_gri_schutz','beta',mit=['griffe__stock__l','griffe__stock__r'],**BT)
def _(B):
    """offener Schutz in Carbon-Optik: kleine Schale an einem Arm vom Lenker, aussen frei"""
    wg=[(202,368),(240,381),(294,386),(346,376),(386,352),(404,326)];hu=([0,.08,.3,.6,.85,1],[12,22,34,36,26,10]);ho=([0,.08,.3,.6,.85,1],[11,20,38,46,34,12])
    for s,g in(('l',-1),('r',1)):
        p=P();c,a=lenkerschelle(p,g);G,Q,n=schutz_schale(g,wg,1108,hu,ho,2.2,37,11,8.);p.add(G,'carbon');p.add(tube(np.r_[Q[1:-1,0],Q[-2:-1,5],Q[1:-1,-1][::-1],Q[1:2,5]],1.7,8),'schwarz')
        e=Q[13,5]-n[13]*2;p.add(band([c+Q_(0,6,-19),c+Q_(g*18,24,-23),Q_(g*222,356,1080),e+Q_(-g*14,-6,-8),e+Q_(g*8,-1,0)],16,5,(0,0,1),8),'schwarz')
        for i in(11,14):p+=bolt(6,typ='inbus').xf(aim(n[i]),Q[i,5]+n[i]*1.2)
        B.an('steer',p,'__'+s)
# ---------------------------------------------------------------- Fussrasten: Haltebock der Serie bleibt, neue Trittflaeche
def rastenbock(B,s,bis=101.):
    g=-1 if s=='l' else 1;return kopie(B,'fussrasten__stock__'+s,None,[((-g,0,0),-bis)])
def tritt(x0,x1,b,h,z,fenster,m,zahn=None):
    """Rahmen von x0 bis x1 (rechts), Breite b, Hoehe h; Oberkante z"""
    o=ccw(fillet([(x0,-b*.30),(x0+9,-b/2),(x1-8,-b/2),(x1,-b/2+8),(x1,b/2-8),(x1-8,b/2),(x0+9,b/2),(x0,b*.30)],[3,8,6,6,6,6,8,3],20,True));p=P((ext(o,z-h,z,1.1,fenster,k=2),m,None));p.o=o;return p
ZK=ccw(V3([(-2.9,-.6),(2.9,-.6),(0,5.2)]))
@teil('fussrasten','fus_alu','beta',**BT)
def _(B):
    """breite gefraeste Alurasten: Hals neben dem Bremspedal, offenes Fenster mit Steg, Saegezahnkanten"""
    XY_=np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float)
    for s,g in(('r',1),('l',-1)):
        x0,x1,z=97.,204.,383.;o=ccw(fillet([(x0,-27),(x0,-10),(138,-10),(146,29),(x1-3,29),(x1,22),(x1,-22),(x1-3,-29),(118,-29)],[4,6,10,7,5,5,5,5,12],18,True));f=[ccw(fillet([(152,-20),(171,-20),(171,20),(154,20)],[5,5,5,5],20,True)),ccw(fillet([(177,-20),(195,-20),(195,20),(177,20)],[5,5,5,5],20,True)),rrect(18,7,3,c=(127,-19))]
        p=P((ext(o,z-13,z,1.1,f,k=2),'gefraest',None))
        for y in(-25.4,25.4):
            for x in np.arange(120 if y<0 else 153,200,7.4):p.add(ext(ZK,-2.4,2.4,.3,k=1).xf(XZ_,(x,y,z)),'gefraest')
        for x in(174.,200.):
            for y in np.arange(-17,18,8.5):p.add(ext(ZK,-2.,2.,.3,k=1).xf(XY_,(x,y,z)),'gefraest')
        p.add(ext(rrect(12,20,3,c=(x0+3,-18.5)),z-26,z-6,1,k=1),'gefraest');p=p.xf(None,(0,-135,0));p=p if g>0 else lage(p,np.diag([-1.,1,1]),V3([0,0,0.]));p+=rastenbock(B,s);p+=bolt(8,typ='inbus').xf(aim((0,0,1)),(g*(x0+8),-153.5,z));B.an('frame',p,'__'+s)
@teil('fussrasten','fus_renn','beta',farbe=['#1a1b1d',.6,.35],**BT)
def _(B):
    """zurueckverlegte Rennrasten: gefraeste Halteplatte am Serienbock, Raste 4 cm weiter hinten und 4 cm hoeher"""
    for s,g in(('r',1),('l',-1)):
        a,b=Q_(0,-135,372),Q_(0,-181,415);x=148.;p=rastenbock(B,s,104.);p.add(tube([(g*96,a[1],a[2]),(g*(x-4),a[1],a[2])],10,20),'gefraest')
        o=ccw(fillet([(a[1]+17,a[2]-10),(a[1]+15,a[2]+14),(b[1]+19,b[2]+15),(b[1]-13,b[2]+16),(b[1]-17,b[2]-8),(a[1]-14,a[2]-16)],[9,14,9,9,9,12],16,True));YZ_=np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float)
        p.add(ext(o,g*x-4,g*x+4,1.2,[circle(6.5,20,((a[1]+b[1])/2+1,(a[2]+b[2])/2))],k=2).xf(YZ_),'rot')
        for q in(a,):p+=bolt(8,typ='inbus').xf(aim((g,0,0)),(g*(x+4),q[1],q[2]))
        R=aim((g,0,0),(0,0,1));p.add(gummi_rohr(66,lambda A,z:9.8+.9*np.clip(np.sin(A*10+z*.8)*1.6,-1,1)*np.clip(np.sin(A*10-z*.8)*1.6,-1,1)*(z>4),None,60,2.,m='gefraest').xf(R,(g*(x+9),b[1],b[2])),'gefraest');p.add(rev([(0,3.8),(15,3.8),(15,8),(11,10),(0,10)],30).xf(R,(g*x,b[1],b[2])),'rot');p.add(rev([(0,0),(12.4,0),(13,1),(13,6),(10,9),(0,10)],30).xf(R,(g*(x+74),b[1],b[2])),'rot');B.an('frame',p,'__'+s)
        if 'ik_foot_'+s in B.M:m=B.M['ik_foot_'+s];B.N.append(Node('ik_foot_%s__fus_renn'%s,m.parent,m.o+Q_(0,-46,43),m.R))                    # Fuesse stehen mit
# ---------------------------------------------------------------- Zusatzstrahler an den Gabelrohren
@teil('scheinwerfer','er_lic_s2','beta',mit=['scheinwerfer__stock','scheinwerfer__stock__maske'],**BT)
def _(B):
    """zwei kleine LED-Strahler aussen an den Gabelrohren: Rohrschelle, Buegel, eine Linse je Seite"""
    V=alle_punkte(B.M['gabel__stock__o'],('chrom',));p=P();FR=B.M['steer'].R
    for g in(-1,1):
        k=V[(V[:,0]*g>0)&(abs(V[:,2]-958)<30)];c=(k.min(0)+k.max(0))/2;A=V[V[:,0]*g>0];ax=unit((lambda a,b:a-b)(A[A[:,2]>A[:,2].max()-40].mean(0),A[A[:,2]<A[:,2].min()+60].mean(0))*V3([0,1,1]));r=(k[:,0].max()-k[:,0].min())/2
        p.add(rev([(r-.4,-10),(r+4.6,-10),(r+5.4,-9),(r+5.4,9),(r+4.6,10),(r-.4,10)],44).xf(aim(ax),c),'schwarz');o=c+Q_(g*(r+40),18,0);p+=strahler(54,46,42,1).xf(t=o)
        p.add(band([c+Q_(g*(r+3),0,-4),c+Q_(g*(r+12),4,-14),o+Q_(-g*16,0,-27),o+Q_(g*26,0,-27)],20,3,(0,1,0),6),'schwarz');p+=bolt(6,typ='inbus').xf(aim((0,0,-1)),o+Q_(0,0,-28.6));p.add(rev([(0,-27.6),(9,-27.6),(9,-22),(0,-22)],20).xf(t=o),'schwarz')
    B.an('steer',p)
# ---------------------------------------------------------------- Schwinge, Gabel
def kastenrohr(W,w,h,r=6.,aussen=(1,0,0),loch=None):
    """Kastenprofil entlang eines Weges: w quer (Richtung aussen), h hoch; w und h duerfen Listen sein (je Wegpunkt)"""
    W=np.asarray(W,float);T=np.gradient(W,axis=0);T/=np.linalg.norm(T,axis=1)[:,None];a=V3(aussen).astype(float);n=len(W);w=np.broadcast_to(np.asarray(w,float),n);h=np.broadcast_to(np.asarray(h,float),n);R=[]
    for i in range(n):s=unit(a-T[i]*a.dot(T[i]));u=np.cross(T[i],s);u=u if u[2]>=0 else -u;q=ccw(rrect(w[i],h[i],min(r,w[i]*.45,h[i]*.45),6));R.append(W[i]+q[:,:1]*s+q[:,1:]*u)
    return aussen_(loft(np.array(R),True,(True,True)))
SWM=[(58.5,-165,435),(63,-200,428),(69.5,-235,419),(75,-262,413),(82.5,-300,404),(90.5,-360,389),(97.5,-420,373.5),(101.7,-480,359),(102.4,-540,345),(102.4,-600,332.5),(102.4,-648,322)]
def raupl(W,r,per=4.):
    """Schweissraupe entlang eines Weges, geschuppt"""
    W=np.asarray(W,float);L=np.linalg.norm(np.diff(W,axis=0),axis=1).sum();n=max(4,int(L/per)*2);Q=spline(W,n+1);return tube(Q,np.where(np.arange(n+1)%2,r*.72,r),6)
@teil('schwinge','bt_schw_alu','beta')
def _(B):
    """Rennschwinge aus Alu: hohe Kastenholme, je ein geschweisster Oberzug mit Knotenblech, Querrohr vorn, Raupen an allen Naehten"""
    p=P()
    for g in(-1,1):
        W=spline([(g*x,y,z) for x,y,z in SWM],40);p.add(kastenrohr(W,29.5,np.interp(np.linspace(0,1,40),[0,.25,.6,.88,1],[53,58,60,56,50]),7),'gefraest')
        O=spline([(g*x,y,z) for x,y,z in((99,-352,413),(103,-392,437),(105.5,-440,438),(106.5,-500,416),(106.5,-560,386),(106,-612,352))],34);p.add(kastenrohr(O,17,[24]*30+[22,20,18,16],5),'gefraest')
        for y0,z0,y1,z1 in((-432,392,-440,430),(-505,374,-500,406)):p.add(kastenrohr([(g*104.5,y0,z0),(g*105,(y0+y1)/2,(z0+z1)/2),(g*105.5,y1,z1)],13,22,3),'gefraest')
        # Schweissnaehte: Oberzug vorn und hinten, Stege
        for a,b in((O[1],7.),(O[-2],7.)):p.add(raupl([a+Q_(g*8,b,-9),a+Q_(g*9.5,0,-12),a+Q_(g*8,-b*1.6,-12)],2.6),'alu')
        for y,z in((-432,404),(-505,385)):p.add(raupl([Q_(g*111.5,y+12,z-2),Q_(g*112.6,y,z),Q_(g*111.5,y-12,z-5)],2.2),'alu')
        # Schleifschutz links oben und unten, Typenplatte rechts
        i,j=9,15;m=W[i:j];d=unit(m[-1]-m[0]);n=unit(np.cross(d,(g,0,0)))
    p.add(tube([(-60,-186,431),(60,-186,431)],19,30),'gefraest')
    for g in(-1,1):p.add(raupl([Q_(g*43,-186+20.5*math.cos(t),431+20.5*math.sin(t)) for t in np.linspace(0,2*math.pi,34)],2.4),'alu')
    B.an('swingarm',p)
def gabellinie(B):
    """Achsen der beiden Gabelrohre aus dem Serienmodell: {g:(oben, unten, Richtung nach unten)}"""
    V=alle_punkte(B.M['gabel__stock__o'],('chrom',));r={}
    for g in(-1,1):
        A=V[V[:,0]*g>0];q=[]
        for z in(1040,640):k=A[np.argsort(abs(A[:,2]-z))[:60]];q.append((k.min(0)+k.max(0))/2)
        d=unit(q[1]-q[0]);r[g]=(q[0]+d*((q[0][2]-1058)/-d[2]*-1 if 0 else 0),q[1],d)
    return r
def auf(L,z):a,b,d=L;return a+d*((z-a[2])/d[2])
@teil('gabel','bt_gab_usd','beta',farbe=['#c08a24',.9,.26])
def _(B):
    """Upside-Down-Gabel: dicke goldene Tauchrohre oben, blanke Standrohre unten, Staubkappen, Verstellschrauben, lange schwarze Schuetzer"""
    G=gabellinie(B);o,u=P(),P()
    for g in(-1,1):
        L=G[g];a=auf(L,1061);d=L[2];M=aim(d);l=lambda z:(z-1061)/d[2]
        o.add(rev([(0,0),(22.9,0),(23.4,.8),(23.4,l(905)),(26.6,l(893)),(26.6,l(640)),(28.6,l(634)),(28.6,l(585)),(27.4,l(581)),(20.6,l(581))],52).xf(M,a),'rot');o.add(rev([(20.4,l(582)),(27.2,l(582)),(27.2,l(566)),(24.8,l(558)),(20.4,l(556))],44).xf(M,a),'gummi');o.add(rev([(28.55,l(622)),(29.5,l(620)),(29.5,l(606)),(28.55,l(604))],44).xf(M,a),'gefraest')
        o.add(rev([(0,-7),(8,-7),(9,-6),(9,-2.4),(17,-2.4),(18,-1.4),(18,.2),(0,.2)],36).xf(M,a),'schwarz');o.add(ext(circle(4.2,6),6.4,10.4,.5,k=1).xf(aim(-d),a),'gefraest')
        t=auf(L,652);u.add(rev([(0,0),(20.2,0),(20.2,(382-652)/d[2]),(0,(382-652)/d[2])],44).xf(M,t),'chrom');f=auf(L,392);u.add(rev([(20,-1),(25,-1),(26.5,1),(26.5,9),(25,24),(20,24)],40).xf(M,f),'gefraest')
        # Schuetzer: gewoelbte Schale vor dem Standrohr, unten am Gabelfuss verschraubt
        s=unit(Q_(g,0,0)-d*Q_(g,0,0).dot(d));v=np.cross(d,s);v=v if v[1]>0 else -v;Q=np.zeros((22,15,3))
        for i,z in enumerate(np.linspace(556,352,22)):
            c=auf(L,z);w=np.interp(z,[352,400,500,556],[.62,.95,1.,.86])*1.75
            for j,A in enumerate(np.linspace(-w*.62,w,15)):Q[i,j]=c+(v*math.cos(A)+s*math.sin(A))*np.interp(z,[352,420,556],[30.5,29.5,26.5])
        u.add(aussen_(duenn(Q,2.6)),'plastik')
        for z in(372,412):c=auf(L,z);n=unit(v*math.cos(.75)+s*math.sin(.75));u+=bolt(5,typ='inbus').xf(aim(n),c+n*31.4)
    B.an('steer',o,'__o');k=kopie(B,'gabel__stock__u',None,[((0,0,-1),-392.)]);u+=k;B.an('fork_lower',u,'__u')
# ---------------------------------------------------------------- Plastiksaetze: ersetzen die Serienteile, kein Ueberzug
PLA=dict(aus=['plastik_','kotfluegel__stock','scheinwerfer__stock__maske'])
def plastiksatz(B,st,num=None):
    """dieselbe Form wie ab Werk. 'lack' bleibt Lack (mit UV2 fuer Dekorsaetze und eigene Gestaltung), die Farbe des Satzes gibt bike_visual.gd farben() dem ganzen Moped: Schutzblech, Schwinge und Gabel gehen mit"""
    import moped_beta_plastik as Q
    k=lambda n,uv:Q.dek(kopie(B,n,st),uv)
    for s in'lr':B.an('frame',k('plastik_'+s,Q.uv_seite),'__'+s)
    B.an('steer',k('kotfluegel__stock__v',Q.uv_kot),'__kot');B.an('steer',k('scheinwerfer__stock__maske',Q.uv_maske),'__maske')
@teil('verkleidung','bt_vkl_kit','beta',farbe=['#f2f2ee',0.,.3],farben={'bt_vkl_schwarz':['#141517',0.,.34]},**PLA)
def _(B):plastiksatz(B,{'dekorw':'schwarz'})
@teil('verkleidung','bt_vkl_carbon','beta',**PLA)
def _(B):plastiksatz(B,{'lack':'carbon','dekorw':'schwarz','plastik':'carbon'})

# ---------------------------------------------------------------- Bremsen vorn
def _pol(r,w):return np.array([r*math.cos(rad(w)),r*math.sin(rad(w))])
def _fl(p,g,z0,z1,bev,m,k=1):
    """shapely-Flaeche mit allen Loechern als Platte"""
    for q in(g.geoms if hasattr(g,'geoms') else [g]):
        o=ccw(V3(q.exterior.coords)[:-1]);p.add(ext(o,z0,z1,bev,[ccw(V3(i.coords)[:-1]) for i in q.interiors],k=k),m)
def bscheibe(R,breit,n,m,wellen=0,tief=5.,loch=(),schlitz=(),dick=4.4,arm=(15.,8.5),gabelarm=True):
    """schwimmende Scheibe: Reibring mit Augen innen, eigener Stern (m), Nieten mit Scheiben. Lokal z=0"""
    nn=wellen*13 if wellen else 120;a=np.linspace(0,2*math.pi,nn,endpoint=False);w=(R-tief*(.5+.5*np.cos(a*wellen))**2) if wellen else np.full(nn,R);ri=R-breit;w2=(ri-tief*.5*(.5-.5*np.cos(a*wellen))**2) if wellen else np.full(nn,ri)
    ring=Polygon(np.c_[w*np.cos(a),w*np.sin(a)]).difference(Polygon(np.c_[w2*np.cos(a),w2*np.sin(a)]));rn=ri-3.5;ring=unary_union([ring]+[Point(*_pol(rn,360/n*(i+.5))).buffer(9.5,quad_segs=6) for i in range(n)]).buffer(-2.5,quad_segs=3).buffer(2.5,quad_segs=3)
    H=[Point(*_pol(r,360/k*i+v)).buffer(d,quad_segs=2) for r,k,d,v in loch for i in range(k)]+[LineString([_pol(r0,360/k*i+v),_pol(r1,360/k*i+v+sch)]).buffer(b,quad_segs=2) for r0,r1,k,b,sch,v in schlitz for i in range(k)]
    p=P();_fl(p,ring.difference(unary_union(H)),-dick/2,dick/2,.45,'edelstahl')
    G=[Point(0,0).buffer(50,quad_segs=20)]
    for i in range(n):
        e=_pol(rn,360/n*(i+.5))
        if gabelarm:G+=[Polygon([_pol(44,360/n*(i+.5)-24),_pol(44,360/n*(i+.5)+24),e+_pol(arm[1]*.8,360/n*(i+.5)+90),e+_pol(arm[1]*.8,360/n*(i+.5)-90)]),Point(*e).buffer(arm[1],quad_segs=6)]
        else:G+=[LineString([_pol(44,360/n*(i+.5)-16),e]).buffer(5.5,quad_segs=4),Point(*e).buffer(arm[1],quad_segs=6)]
    g=unary_union(G).buffer(5,quad_segs=4).buffer(-5,quad_segs=4);g=g.difference(Point(0,0).buffer(31,quad_segs=16))
    if gabelarm:g=g.difference(unary_union([Polygon([_pol(57,360/n*(i+.5)-9),_pol(57,360/n*(i+.5)+9),_pol(rn-17,360/n*(i+.5)+1.5),_pol(rn-17,360/n*(i+.5)-1.5)]).buffer(2.4,quad_segs=3) for i in range(n)]))
    _fl(p,g,-3.4,3.4,.8,m)
    for i in range(n):
        c=V3([*_pol(rn,360/n*(i+.5)),0]);p.add(rev([(2.4,-4.6),(5.4,-4.6),(6.2,-3.9),(6.2,3.9),(5.4,4.6),(2.4,4.6),(2.4,3.2),(0,3.2)],14).xf(t=c),'gefraest');p.add(rev([(0,3.25),(2.35,3.25)],10).xf(t=c),'schwarz')
    ansatz(p,0,3.4,6,41);return p
VR=V3([0,705,296.]);BO=((574.7,295.),(595.6,366.5));YZX=np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float)
def adapter(p,punkte,x0,x1,m='schwarz',r=11.):
    """Halteplatte in der Ebene x0..x1 ueber den beiden Gabelschrauben und den Punkten der Zange"""
    g=unary_union([LineString([a,b]).buffer(r,quad_segs=8) for a,b in zip(list(BO)+list(punkte),list(BO)[1:]+list(punkte)+[BO[0]])]+[Point(606.5,364.5).buffer(8.5)]).buffer(6,quad_segs=5).buffer(-6,quad_segs=5);_fl(p,g,x0,x1,1.,m)
    p.it[-1]=(p.it[-1][0].xf(YZX),)+tuple(p.it[-1][1:])
def radial(B,R,Rk,w,m,kolben,L=None,halt='schwarz'):
    """Radialzange auf einer Halteplatte am Gabelfuss"""
    L=L or (52.+26*kolben);p=ans_rad(zange(Rk,w,m,kolben,-1,L),VR+V3([-57.,0,0]));a=rad(w);h=L/2+5;Q=[]
    for s in(-1,1):
        t=a-s*h/Rk;r1=Rk-23.5;er=V3([0,math.cos(t),math.sin(t)]);c=VR+er*r1;Q.append((c[1]-er[1]*9,c[2]-er[2]*9));p.add(kastenrohr([c+er*1.-V3([75.5,0,0]),c-er*9-V3([75.5,0,0]),c-er*18-V3([75.5,0,0])],21,20,4,(1,0,0)),halt)
    adapter(p,Q,-91.2,-84.,halt)
    for y,z in BO:p+=bolt(8,typ='inbus').xf(aim((-1,0,0)),(-91.2,y,z))
    B.an('fork_lower',p,'__v')
BRE=dict(mit=['bremsen__stock__h','bremsen__stock__rh'])
@teil('bremsen','bt_bre_schwimm','beta',farbe=['#c08a2a',.85,.3],mit=['bremsen__stock__v','bremsen__stock__h','bremsen__stock__rh'])
def _(B):
    """runde schwimmende Scheibe, 260 mm, goldener Stern, zwei Lochreihen"""
    B.an('wheel_f',ans_rad(bscheibe(130.,30.,8,'rot',0,0.,((108,32,2.7,0.),(120,32,2.7,5.6))),VR+V3([-57.,0,0])),'__rv')
@teil('bremsen','bt_bre_300','beta',**BRE)
def _(B):
    """Wave-Scheibe 300 mm mit Langloechern; die Serienzange sitzt auf einem Adapter 20 mm weiter aussen"""
    B.an('wheel_f',ans_rad(bscheibe(150.,31.,6,'schwarz',12,6.,((139,36,2.4,5.),),((124.,133.,24,1.9,7.,2.),),arm=(16.,9.)),VR+V3([-57.,0,0])),'__rv')
    v=unit(V3([0,-111,36.]))*20;p=kopie(B,'bremsen__stock__v',xf=lambda V:V+v+V3([-.9,0,0]));adapter(p,[(y+v[1],z+v[2]) for y,z in BO],-85.2,-77.4,'gefraest',10.5);p.add(tube([(-91.4,606.5,364.5),(-84,606.5,364.5)],7.5,18),'gefraest')
    B.an('fork_lower',p,'__v')
@teil('bremsen','bt_bre_vier','beta',farbe=['#b01216',.55,.35],**BRE)
def _(B):
    """320er Scheibe mit rotem Stern und roter Vierkolbenzange, zweiteilig, auf schwarzem Halter"""
    B.an('wheel_f',ans_rad(bscheibe(160.,32.,8,'schwarz',0,0.,((136,40,2.8,0.),(144,40,2.8,3.),(152,40,2.8,6.))),VR+V3([-57.,0,0])),'__rv');radial(B,160,134.,163.,'rot',2,100.)
@teil('bremsen','bt_bre_renn','beta',farbe=['#b08a3a',.8,.3],**BRE)
def _(B):
    """Rennbremse: Wave-Scheibe mit offenem Stern, goldene Radialzange, am Lenker der kleine Ausgleichsbehaelter der Rennpumpe"""
    B.an('wheel_f',ans_rad(bscheibe(150.,29.,10,'rot',10,6.,((140,30,2.5,4.),),((126.,134.,20,1.8,-8.,0.),),gabelarm=False),VR+V3([-57.,0,0])),'__rv');radial(B,150,124.,163.,'rot',2,84.)
    c=Q_(166,330,1138);p=P();p.add(rev([(0,0),(10,0),(13.5,3),(14,6),(14,33),(0,33)],34).xf(t=c),'scheibe');p.add(rev([(0,33),(15.4,33),(16,34),(16,41),(14.6,43),(0,43)],34).xf(t=c),'rot');p.add(rev([(14.1,5),(15.2,5.4),(15.2,9),(14.1,9.4)],34).xf(t=c),'schwarz')
    p.add(band([c+Q_(13,-2,7),c+Q_(22,-3,7),c+Q_(30,-3,2),c+Q_(40,-3,-1.2)],13,2.6,(0,1,0),7),'schwarz');p+=bolt(5,typ='inbus').xf(aim((0,0,1)),c+Q_(38,-3,.4));p.add(tube(spline([c+Q_(0,0,1),c+Q_(1,0,-10),c+Q_(8,-4,-22),c+Q_(22,-6,-20)],14),3.6,10),'schlauch');B.an('steer',p,'__pumpe')

# ---------------------------------------------------------------- Spiegel, Gepaeck, Antenne
@teil('spiegel','jt_spi_f11','beta',folgt='spiegel',**BT)
def _(B):
    """kantige matte Sportspiegel; links im Spiegelgewinde, rechts auf einer eigenen Lenkerschelle neben dem Bremszylinder"""
    auge=B.ort('cam_fp');o=V3(fillet(F11,[7,6,9,6,6,10,9],22,True),float)
    for s,g in(('l',-1),('r',1)):
        A=B.ort('anb_spiegel_'+s)
        if g>0:
            q,a=Q_(175,297.8,1107.4),unit(Q_(50,-7.5,19));p=P((rev([(10.9,-8),(17.5,-8),(18,-7.2),(18,7.2),(17.5,8),(10.9,8)],34).xf(aim(a),q),'schwarz',None));A=Q_(175,297,1122)
        else:p=P()
        c=(B.ort('anb_spiegel_'+s)*V3([1,1,1]))+V3([g*104,-4,118]);R=blick(c,auge);p+=spiegelkopf(o*V3([g,1]),'schwarz',20.).xf(R,c);k=A+Q_(0,0,1.5 if g<0 else 0);W=[k,k+Q_(0,1,22),k+Q_(g*16,8,52),c-R[:,2]*26-V3([g*34,0,12]),c-R[:,2]*15];p.add(tube(W,4.6,14,fil=14),'schwarz')
        p.add(rev([(0,-9),(7.5,-9),(9.5,-3),(9.5,3),(7.5,9),(0,9)],20).xf(R,c-R[:,2]*21),'schwarz');p.add(rev([(4.2,-2),(11,-2),(11.6,0),(10.4,6),(7.4,13),(4.8,18)],24).xf(aim((0,.04,1)),k),'gummi');p.add(hexa(13,6).xf(aim((0,.04,1)),k+Q_(0,.7,17)),'schraube');B.an('steer',p,'__'+s)
def hecktraeger(p,breit=96.,h=0.):
    """gefraeste Traegerplatte auf dem Heck: vier Distanzhuelsen, Fenster. Oberseite z=986+h"""
    o=ccw(fillet([(-52,-930),(52,-930),(breit/2+14,-800),(breit/2+8,-640),(-breit/2-8,-640),(-breit/2-14,-800)],[18,18,30,16,16,30],16,True));p.add(ext(o,980,986,1.2,[rrect(26,90,9,c=(-24,-790)),rrect(26,90,9,c=(24,-790)),rrect(50,22,8,c=(0,-880)),rrect(60,20,8,c=(0,-690))],k=2).xf(t=(0,0,h)),'schwarz')
    for x,y,z in((-34,-905,960),(34,-905,960),(-40,-665,945),(40,-665,945)):p.add(rev([(0,0),(9,0),(9,986-z+h),(0,986-z+h)],20).xf(t=(x,y,z-5)),'gefraest');p+=bolt(6,typ='inbus').xf(aim((0,0,1)),(x,y,986+h))
@teil('gepaeck','gep_koffer','beta',**BT)
def _(B):
    """Topcase 32 Liter: Unterschale, gewoelbter Deckel mit Fuge und Gummi, Rueckstrahler, Schloss mit Griff"""
    p=P();hecktraeger(p);o=Q_(0,-790,987);u=ccw(fillet([(-150,-150),(150,-150),(188,-60),(180,110),(140,150),(-140,150),(-180,110),(-188,-60)],[50,50,60,40,40,40,40,60],12,True))
    R=lambda q:loft([np.c_[u*k,np.full(len(u),z)]+o for z,k in q]);p.add(aussen_(R([(0,.02),(0,.74),(4,.80),(50,.90),(118,.975),(124,.985),(124,.5)])),'plastik');p.add(aussen_(R([(122,.6),(122,.968),(130,.968),(130,.6)])),'gummi')
    p.add(aussen_(R([(128,.5),(128,.99),(136,1.),(170,.985),(212,.92),(246,.80),(266,.62),(275,.38),(278,.02)])),'plastik')
    p.add(ext(ccw(fillet([(-96,-52),(96,-52),(110,44),(-110,44)],22,14,True)),272,281,3,k=2).xf(np.eye(3),o),'schwarz')
    for g in(-1,1):p.add(ext(ccw(fillet([(-46,-15),(46,-15),(52,15),(-46,18)],7,18,True))*V3([g,1]) if g>0 else ccw(fillet([(-52,15),(-46,-15),(46,-15),(46,18)],7,18,True)),0,6,1.6,k=1).xf(np.stack([unit(Q_(1,g*-.30,0)),(0,0,1),unit(Q_(g*.30*-1*-1,-1,0)*V3([1,1,1]))],1) if 0 else XZ_,o+Q_(g*84,-146,82)),'licht_hinten')
    p.add(ext(rrect(58,34,8),0,9,2.4,k=2).xf(XZ_,o+Q_(0,-143,120)),'schwarz');p.add(rev([(0,0),(7.6,0),(8,1),(8,2.6),(0,2.6)],22).xf(aim((0,-1,0)),o+Q_(0,-152,112)),'gefraest');p.add(tube(spline([o+Q_(-34,-150,132),o+Q_(-24,-162,134),o+Q_(24,-162,134),o+Q_(34,-150,132)],14),5,12),'schwarz');B.an('frame',p)
@teil('gepaeck','gep_box','beta',farbe=['#d8541c',0.,.75],**BT)
def _(B):
    """Thermobox 40 x 38 x 38 aus Planenstoff: Deckel mit Reissverschluss, eingefasste Kanten, Leuchtstreifen, zwei Gurte um den Traeger"""
    p=P();hecktraeger(p,104.,28.);c=Q_(0,-800,1015);E=np.eye(3);q=ccw(rrect(400,376,18,10));p.add(ext(ccw(rrect(380,356,14)),0,6,2,k=1).xf(E,c),'plastik');p.add(ext(q,4,330,8,k=3).xf(E,c),'rot');p.add(ext(q*1.02,318,382,12,k=4).xf(E,c),'rot')
    for z,f in((10,1.0),(318,1.021),(376,1.0)):r=np.c_[q*f,np.full(len(q),float(z))]+c;p.add(tube(np.r_[r,r[:1]],3.2,8),'schwarz')
    for x in(-1,1):
        for y in(-1,1):p.add(tube([c+Q_(x*196,y*184,14),c+Q_(x*196,y*184,314)],3.2,8),'schwarz')
        p.add(band([c+Q_(x*110,-190.5,6),c+Q_(x*110,-190.5,312)],34,1.6,(1,0,0),2),'schwarz');p.add(band([c+Q_(x*110,-90,-9),c+Q_(x*110,-186,-9),c+Q_(x*110,-192,0),c+Q_(x*110,-190.5,10)],34,1.8,(1,0,0),6),'schwarz');p.add(ext(rrect(46,30,5),0,8,1.6,k=1).xf(XZ_,c+Q_(x*110,-191,150)),'plastik')
        p.add(ext(rrect(320,26,3),0,1.2,.3,k=1).xf(np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float),c+Q_(x*200.2-(1.2 if x<0 else 0),0,220)),'dekorw')
    p.add(ext(rrect(150,26,3),0,1.2,.3,k=1).xf(XZ_,c+Q_(0,-188,220)),'dekorw');p.add(band(spline([c+Q_(-60,0,381),c+Q_(-46,0,402),c+Q_(46,0,402),c+Q_(60,0,381)],14),30,3,(0,1,0),3),'schwarz');B.an('frame',p)
# dek_antenne: teile_zub_nb.py (Halter), die Antenne kommt aus teile.glb
# ---------------------------------------------------------------- Auspuffe: gleicher Weg wie die Serie, Birne und Topf eigen
import moped_beta_motor as BM, teile_zub_jet as JE
AB,AKN,AS_,AE0,AE1,AED=BM.AB,BM.KN,BM.AS,BM.ET0,BM.ET1,BM.ED
class BirneB:
    """Birne auf dem Serienweg; k = dicker im Bauch, S = Nahtstellen in mm Weg"""
    def __init__(s,k=1.,teilung=((0,26),(150,40),(330,30)),vorn=0.):
        w=[V3(q,float) for q in BM.AW];h=(k-1)*57 if k>1 else 0.
        for i,f in((9,.7),(10,1.35),(11,1.2),(12,.8)):w[i]=w[i]+V3([h*f,h*.25*f,0])
        s.b=BM.Bahn(w,glatt=9);s.a=AKN;s.e=AS_[4]+26;s.k=k;x=[s.a];t=np.array(teilung,float)
        while x[-1]<s.e-14:x.append(x[-1]+np.interp(x[-1]-s.a,t[:,0],t[:,1]))
        x=np.array(x);s.S=s.a+(x-s.a)*(s.e-s.a)/(x[-1]-s.a)
    def r(s,x):
        u=(x-s.a)/(s.e-s.a);return BM.ar(x)*(1+(s.k-1)*float(np.interp(u,[0,.25,.45,.72,.92,1],[0,.7,1,1,.3,0])))
    def koerper(s,p,m,mask,nm,nk=1.,n=40,glatt=False,nb=.8):
        for a,b in zip(s.S[:-1],s.S[1:]):
            q=[a-.5,b] if not glatt else list(np.linspace(a-.5,b,4));p.add(tube(V3([s.b.p(t) for t in q]),[s.r(t) for t in q],n,caps='flat',exakt=True),m,mask)
        if nm:
            for a in s.S[1:-1]:p.add(naht_b(a,s.r(a)+.1,nk,s.b),nm,nb)
        return s
def naht_b(s_,r,k=1.,b=AB):
    n=max(16,min(40,int(round(2*math.pi*r/7.))))*2;a=np.arange(n+1)*2*math.pi/n;R=np.where(np.arange(n+1)%2,1.0,1.7)*k;return tube(np.stack([r*np.cos(a),r*np.sin(a),0*a],1),R,4,caps=None,exakt=True).xf(b.M(s_),b.p(s_))
def anlass(D,lo=.08,hi=.75,nah=.45,b=6.):
    """Anlassfarben: vorn am Kruemmer stark, nach hinten weniger, dazu Hoefe an jeder Naht"""
    def f(V):x=D.b.weg(V);u=(x-D.a)/(D.e-D.a);k=np.min(np.abs(x[:,None]-D.S[None]),1);return np.clip(lo+(hi-lo)*np.clip(1-u*1.5,0,1)+nah*np.exp(-(k/b)**2),0,1)
    return f
def birne_rest(p,D,m_rohr,m_halt='edelstahl',kr=1.):
    """Steckbund vorn, duennes Rohr bis zum Topf, zwei Federn, Gummilager am Rahmenrohr"""
    p.add(rev([(D.r(D.a)-1.5,-7),(D.r(D.a)+1.6,-6),(D.r(D.a)+2.2,-3),(D.r(D.a)+2.2,5),(D.r(D.a)+.6,8)],40).xf(D.b.M(D.a),D.b.p(D.a)),m_rohr,.6)
    x=np.append(np.arange(D.e-4,D.b.l-6,13.),D.b.l-4);p.add(tube(V3([D.b.p(t) for t in x]),[max(13.4,D.r(t)) for t in x],22,caps='flat',exakt=True),m_rohr,.15)
    for w in(35,150):
        a,n=D.b.lage(D.a-15,w,D.r(D.a)+1);b,_=D.b.lage(D.a+30,w,D.r(D.a+30)+1);q=[a+n*0,a+n*7,b+n*7,b+n*0];t=np.linspace(0,1,64);c=(a+n*7)+(b-a)*t[:,None];M=D.b.M(D.a);ph=t*2*math.pi*9;p.add(tube(c+3.*(np.cos(ph)[:,None]*M[:,0]+np.sin(ph)[:,None]*M[:,1]),.85,5),'stahl')
        for u in(a,b):p.add(tube([u-n*3,u+n*8],2.6,8),m_rohr)
    a=V3([62,181,466]);q=D.b.p(AS_[1]);d=unit(a-q);e=q+d*(D.r(AS_[1])-2);p.add(tube([e,e+d*7],[13,11],18),m_rohr);p.add(tube([e+d*5,a],8.5,16),'gummi');p.add(rev([(12,-1.6),(12,1.6),(5,1.6)],18).xf(aim(d),e+d*7),'stahl')
def topfschellen(p,R,L,m='edelstahl',form=None):
    """zwei Baender um den Topf mit Gummi, Streben nach innen zum Heckrahmen"""
    M=aim(AED,(1,0,0))
    for t,b in((min(112,L*.40),V3([87,-368,690])),(L*.80,V3([79,-512,806]))):
        if form is None:p.add(rev([(R-.6,t-11),(R+1.2,t-11),(R+1.2,t+11),(R-.6,t+11)],56).xf(M,AE0),'gummi');p.add(rev([(R+1.1,t-9),(R+2.6,t-9),(R+2.8,t-8),(R+2.8,t+8),(R+2.6,t+9),(R+1.1,t+9)],56).xf(M,AE0),m)
        a=AE0+AED*t+V3([-R,0,0]);c=V3([b[0]+2,a[1]+(b[1]-a[1])*.35,a[2]+(b[2]-a[2])*.35]);p.add(band([a+V3([2,0,0]),a+V3([-5,0,0]),c,b],22,3.2,AED,8),m);p+=bolt(8,13,6,typ='hex').xf(aim((1,0,0)),b+V3([2.4,0,0]))
def topf_rund(B,p,R,L,m,vorn,hinten,spitz=0.,text=None,tm='dekorw',niet=0,aus=13.):
    M=aim(AED,(1,0,0));f=lambda q,mm,n=60,b=.05:p.add(rev(q,n).xf(M,AE0),mm,b);vl=24.;hl=22. if not spitz else spitz
    f([(R,vl-2)]+[(R,t) for t in np.linspace(vl+16,L-hl-16,5)]+[(R,L-hl+2)],m);f([(0,-7),(17,-7),(18,-2),(R*.62,2),(R*.86,8),(R+.6,17),(R+1.4,18),(R+1.4,vl-1),(R+.9,vl),(R-.6,vl)],vorn)
    if spitz:f([(R-.6,L-hl),(R+.9,L-hl),(R+1.4,L-hl+1),(R+1.4,L-hl+8),(R+.4,L-hl+10),(R*.93,L-hl*.62),(R*.66,L-5),(R*.60,L-1),(R*.56,L),(aus+4,L-2),(aus+3,L-4)],hinten,60,.2)
    else:f([(R-.6,L-hl),(R+.9,L-hl),(R+1.4,L-hl+1),(R+1.4,L-6),(R+.4,L-3.5),(R-5,L-1),(R-12,L),(aus+3,L)],hinten)
    f([(aus+4,L-4),(aus+4,L-1),(aus+.6,L+1),(aus+.6,L+14),(aus-.4,L+15),(aus-1.4,L+14),(aus-1.5,L-64)],hinten if spitz else 'edelstahl',34,.25);f([(0,L-64),(aus-1.4,L-64)],'gummi',24)
    if niet:JE.nietring(p,AE0,M,R+.1,vl+5,niet,'alu',2.3);JE.nietring(p,AE0,M,R+.1,L-hl-5,niet,'alu',2.3)
    if text:wort(p,AE0,AED,R+.05,L*.52,text,R*.52,tm,oben=.10)
    B.mk('fx_exhaust','frame',AE0+AED*(L+14),AED)
LT=float(np.linalg.norm(AE1-AE0))
@teil('auspuff','bt_aus_renn','beta',farbe=['#71839c',.75,.34])
def _(B):
    """rohe Stahlbirne mit wenigen sauberen Naehten, blaugrauer runder Alutopf, Edelstahlkegel hinten. Vorbild Malossi MHR"""
    p=P();D=BirneB(1.02,((0,34),(120,60),(300,46)));D.koerper(p,'stahl',dict(b=anlass(D,.10,.55,.35,8.),oel=.05),'edelstahl',1.,44,True);birne_rest(p,D,'stahl');topf_rund(B,p,35.5,LT+26,'rot','edelstahl','edelstahl',52.,'RACING');topfschellen(p,35.5,LT);B.an('frame',p)
@teil('auspuff','bt_aus_88','beta',farbe=['#17181b',.6,.32])
def _(B):
    """dicke Birne aus vielen Segmenten mit blauen und goldenen Anlassfarben, kurzer dicker schwarzer Topf. Vorbild Stage6 R/T"""
    p=P();D=BirneB(1.09,((0,17),(110,25),(320,19)));D.koerper(p,'titan',dict(b=anlass(D,.42,1.0,.55,5.),oel=.10),'stahl',1.15,40);birne_rest(p,D,'stahl');topf_rund(B,p,41.,238.,'rot','gefraest','gefraest',0.,'88','dekorw',0,15.);topfschellen(p,41.,238.);B.an('frame',p)
@teil('auspuff','bt_aus_tief','beta',farbe=['#b40f16',.7,.28])
def _(B):
    """verchromte Birne ohne sichtbare Naehte, roter Alutopf mit schwarzen Kappen und Nieten. Vorbild Tecnigas XS-2"""
    p=P();D=BirneB(.98,((0,60),(300,70)));D.koerper(p,'chrom',dict(b=anlass(D,.0,.25,.0),oel=0.),None,1.,48,True)
    for a in D.S[1:-1:2]:p.add(rev([(D.r(a)-.5,-2.),(D.r(a)+.9,-.8),(D.r(a)+.9,.8),(D.r(a)-.5,2.)],48).xf(D.b.M(a),D.b.p(a)),'chrom')
    birne_rest(p,D,'chrom');topf_rund(B,p,34.5,LT+8,'rot','schwarz','schwarz',0.,'XS','dekorw',14);topfschellen(p,34.5,LT);B.an('frame',p)
@teil('auspuff','bt_aus_95','beta')
def _(B):
    """handgerollte Titanbirne, sehr dicker Bauch, blau-goldene Naehte; dreikantiger Carbontopf mit Titankappen"""
    p=P();D=BirneB(1.13,((0,20),(110,31),(320,22)));D.koerper(p,'titan',dict(b=anlass(D,.05,.62,.60,5.),oel=0.),'titan',1.1,44);birne_rest(p,D,'titan');M=aim(AED,(1,0,0));L=LT+4;t=np.linspace(0,2*math.pi,73)[:-1]
    kx=lambda k,z:np.stack([k*(39+3.*np.cos(3*t+math.pi))*np.cos(t),k*(39+3.*np.cos(3*t+math.pi))*np.sin(t),np.full(72,z)],1);kz=lambda q:mantel(kx,q,M,AE0)
    p.add(kz([(1,24)]+[(1,z) for z in np.linspace(50,L-60,5)]+[(1,L-44)]),'carbon');p.add(kz([(.02,-6),(.40,-6),(.72,0),(.94,8),(1.035,14),(1.035,26),(.99,26.4)]),'titan',.35);p.add(kz([(.99,L-46.4),(1.035,L-46),(1.035,L-26),(.98,L-12),(.80,L-2),(.52,L),(.40,L)]),'titan',.55)
    for z in(20,L-36):JE.nietring(p,AE0,M,39.8,z,16,'titan',2.3)
    p.add(rev([(20,L-3),(17,L+.5),(16.6,L+16),(15.6,L+17),(14.6,L+16),(14.4,L-64)],34).xf(M,AE0),'titan',.6);p.add(rev([(0,L-64),(14.5,L-64)],24).xf(M,AE0),'gummi');topfschellen(p,39.,L,'titan','x')
    for q in(.40,.80):
        z=min(112,L*.40) if q<.5 else L*.8;p.add(kz([(1.0,z-10),(1.05,z-10),(1.055,z-9),(1.055,z+9),(1.05,z+10),(1.0,z+10)]),'gummi' if 0 else 'titan',.1)
    B.an('frame',p);B.mk('fx_exhaust','frame',AE0+AED*(L+16),AED)
# ---------------------------------------------------------------- Reifen, Kette, Hebel
import moped_beta_rad as BR
def reifen_bt(B,art):
    for k,e in(('v','wheel_f'),('h','wheel_r')):B.an(e,ans_rad(BR.reifen_beta(k,art),B.ort(e)),'__'+k,o=B.ort(e))
@teil('reifen','bt_rei_sport','beta')
def _(B):
    """weicher Sportreifen: Mitte und Schulter glatt, je Seite nur ein langer Bogen"""
    reifen_bt(B,'sport')
@teil('reifen','bt_rei_regen','beta')
def _(B):
    """Regenreifen: Mittelrille, dichte Pfeilrillen bis zur Kante"""
    reifen_bt(B,'regen')
ohne_netz('kette','bt_ket_renn','beta',wie='stock',kette=[['#f0b428',1.,.16],['#26272a',.8,.35]])
@teil('armaturen','bt_arm_cnc','beta',farbe=['#c01a1c',.75,.28])
def _(B):
    """schwarze gefraeste Klapphebel mit Taschen, Gelenk und rotem Stellrad"""
    for q in'lr':hebel(B,.90,'armaturen__stock__'+q,blatt='schwarz',wurzel='schwarz',rad='rot')
# ---------------------------------------------------------------- Federbeine
FBM=dict(unten=34.,rk=15.,kopf=60.,gew=78.)
@teil('daempfer','bt_dae_sport','beta',farbe=['#c4171b',.0,.30])
def _(B):
    """Sport-Federbein: rote Feder, blanker Alukoerper, Vorspannung mit Kontermutter"""
    federbein(B,'frame','swingarm',None,None,None,FBM,'gefraest','schwarz','rot',augen=(12.,14.4),n=7.5,draht=10.2,Rf=26.5)
@teil('daempfer','bt_dae_tief','beta',farbe=['#e8b200',.0,.32])
def _(B):
    """kurzes Federbein: gelbe Feder, schwarzer Koerper. Vorbild 280-mm-Federbein"""
    federbein(B,'frame','swingarm',None,None,None,dict(unten=36.,rk=17.,kopf=74.,gew=86.),'schwarz','gefraest','rot',augen=(12.5,14.4),n=6.5,draht=12.,Rf=26.)
@teil('daempfer','bt_dae_renn','beta',farbe=['#c79a3c',.85,.28])
def _(B):
    """Renn-Federbein: weisse Feder, goldener Koerper, Ausgleichsbehaelter links am Schlauch"""
    federbein(B,'frame','swingarm',None,None,None,FBM,'rot','gefraest','dekorw',augen=(12.,14.4),n=7.,draht=10.4,Rf=26.5)
    a,b=B.M['daempfer__stock'].o,B.M['daempfer__stock__u'].o;d=unit(b-a);c=a+d*30+V3([-52,12,0]);M=aim(d);p=P((rev([(0,0),(17,0),(19.5,2),(20,5),(20,16)],36).xf(M,c),'rot',None),(rev([(20,16),(20,92),(19.4,94)],36).xf(M,c),'rot',None),(rev([(20.6,84),(20.6,92),(18,97),(0,98)],36).xf(M,c),'schwarz',None),(rev([(20.05,22),(21.4,22.4),(21.4,30),(20.05,30.4)],36).xf(M,c),'gummi',None),(rev([(20.05,66),(21.4,66.4),(21.4,74),(20.05,74.4)],36).xf(M,c),'gummi',None))
    p.add(tube(spline([c-d*2,c-d*14+V3([4,0,0]),a+d*4+V3([-24,4,6]),a+d*10+V3([-15,2,0])],16),4.4,12),'edelstahl');p.add(rev([(0,-9),(7,-9),(7,-1),(0,-1)],6).xf(M,c),'schraube')
    q=c+d*26;p.add(band([q+V3([20,0,0]),q+V3([28,-2,0]),q+V3([37,-5,0])],16,3,d,4),'schwarz');p+=bolt(5,typ='inbus').xf(aim(-d),c+d*0+V3([9,9,0]));B.an('frame',p,'__b')
# ---------------------------------------------------------------- Kuehlung
KC=(V3([0,320,846])+V3([0,290,637]))/2;KD=unit(V3([0,320,846])-V3([0,290,637]));KN_=unit(np.cross([1.,0,0],KD));KN_=KN_ if KN_[1]>0 else -KN_
@teil('kuehlung','bt_kue_gross','beta',mit=['kuehlung__stock__pumpe'],farbe=['#1256c4',.0,.38])
def _(B):
    """zwei dicke Alukuehler mit geschweissten Wasserkaesten, blaue Silikonschlaeuche mit Schellen, roter Deckel"""
    def dick(V):
        q=(V-KC)@KN_;h=(V-KC)@KD;k=(q>11)&(abs(h)<112)&(V[:,1]>240);return V+np.where(k,11.,0)[:,None]*KN_
    def stoff(C,m):
        q=(C-KC)@KN_;h=np.abs((C-KC)@KD);z=(np.abs(q)<30)&(h<112)&(C[:,1]>240)
        if m=='gummi':return np.where(z&(q>12),'alu',np.where(z,'schwarz','rot'))
        if m=='schwarz':return np.where(z&(h>80),'gefraest','alu')
        if m=='plastik':return np.where(h>74,'gefraest','schwarz')
        if m=='gefraest':return np.full(len(C),'messing')
        return np.full(len(C),m)
    p=kopie(B,'kuehlung__stock__kuehler',teilen=stoff,xf=dick)
    for s in(-1,1):
        for e in(-1,1):p.add(raupl([KC+V3([s*70+x,0,0])+KD*e*(108.5-20.5)+KN_*30.6 for x in np.linspace(-46,46,9)],1.5,3.6),'alu')
    B.an('frame',p)
@teil('kuehlung','bt_kue_pumpe','beta',mit=['kuehlung__stock__kuehler'],farbe=['#15161a',.6,.3])
def _(B):
    """groessere Wasserpumpe: schwarze gefraeste Zwischenplatte, gerippter Aludeckel mit neuen Schrauben. Vorbild Stage6 Oversize"""
    from scipy.spatial import ConvexHull
    N_=B.M['kuehlung__stock__pumpe'];V=alle_punkte(N_)[:,1:];h=V[ConvexHull(V).vertices];o=ccw(h);c=o.mean(0);g=Polygon(o);YZ=YZX;p=P()
    a=ccw(V3(g.buffer(5,quad_segs=6).exterior.coords)[:-1]);p.add(ext(a,99,107.5,1.2,k=2).xf(YZ),'rot');p+=kopie(B,'kuehlung__stock__pumpe',{'schwarz':'gefraest'},xf=lambda V:V+V3([4.5,0,0]))
    B.an('frame',p)
@teil('kruemmer','bt_krm_renn','beta')
def _(B):
    """konischer Kruemmer aus Edelstahl: wird Stueck fuer Stueck dicker, Naht an jedem Stoss, vorn blau und golden angelaufen, gefraester Flansch, zwei Federn"""
    p=P();S_=[14,30,48,68,90,114,140,168,198,230,264,300];S_=[x for x in S_ if x<AKN-16]+[AKN+3];r=lambda x:max(15.2,float(np.interp(x,[14,AKN],[15.6,BM.ar(AKN)])));u=lambda V:np.clip(AB.weg(V)/AKN,0,1)
    def hz(V):x=AB.weg(V);k=np.min(np.abs(x[:,None]-np.array(S_)[None]),1);return np.clip(.95-.72*u(V)+.30*np.exp(-(k/5.)**2),0,1)
    for a,b in zip(S_[:-1],S_[1:]):p.add(tube(V3([AB.p(a-.5),AB.p((a+b)/2),AB.p(b)]),[r(a),r((a+b)/2),r(b)],34,caps='flat',exakt=True),'titan',dict(b=hz,oel=0.))
    for a in S_[1:-1]:p.add(naht_b(a,r(a)+.1,.9),'titan',1.)
    Zq=AB.d(4);A=AB.p(0);M=aim(Zq,(1,0,0));o=ccw(fillet([(-33,-13),(-14,-22),(14,-22),(33,-13),(33,13),(14,22),(-14,22),(-33,13)],[7,10,10,7,7,10,10,7],24,True));p.add(ext(o,-1,9,1.2,[circle(15,24)],k=2).xf(M,A),'gefraest');p.add(rev([(15.5,8),(19.5,8),(20,9),(20,17),(19,18.4),(15.5,18.4)],36).xf(M,A),'gefraest')
    for x in(-25,25):p+=bolt(7,typ='inbus').xf(M,A+M@V3([x,0,9]))
    B.an('frame',p)
# ---------------------------------------------------------------- Zylinder und Vergaser
def rennkopf(p,b,m,m2='gefraest',stufen=12,mutter='schraube'):
    """gedrehter und gefraester Rennkopf: Aussenring mit Kuehlnuten, zweiter Ring mit sechs Bundmuttern, blanke Kalotte, Stutzen wie Serie"""
    f=lambda q,mm,n=72:p.add(rev(q,n),mm);a=np.linspace(0,2*math.pi,stufen*8,endpoint=False);R=50.5*b;o=np.where(np.cos(a*stufen)>.55,R-3.2,R)[:,None]*np.stack([np.cos(a),np.sin(a)],1)
    for z0,z1 in((141.4,146.6),(148.2,153.4),(155.,160.)):p.add(ext(ccw(o),z0,z1,.7,k=1),m)
    f([(R-6,141.6),(R-5.6,141.6),(R-5.6,160),(R-6,160)],m);f([(0,159.8),(41*b,159.8),(41.6*b,160.6),(41.6*b,166.4),(40.4*b,167.6),(0,167.6)],m);f([(23,167.4),(23.6,168.2),(22.4,172),(17,175.4),(0,176)],m2,48);f([(28,167.5),(29,168.4),(30,167.5)],m2,60)
    for i in range(6):w=rad(i*60+30);p+=P((ext(circle(6.6,6),0,7.,.6,k=1),mutter,None),(rev([(0,0),(8.6,0),(8.6,1.2),(6,1.6)],20),mutter,None),(rev([(0,6.8),(3.3,6.8),(3.3,10),(0,10.4)],12),'stahl',None)).xf(t=(35.2*b*math.cos(w),35.2*b*math.sin(w),167.5))
    for x,y,X,Y,h in((20,24,26,34,180),(-24,-20,-30,-24,178)):e=V3([X,Y,h],);s_=V3([x,y,166.]);p.add(tube([s_,(s_+e)/2+V3([0,0,2]),e],[13,12.4,12],20),m2)
def zyl_bt(b,m,kopf,text,**k):
    p=P((BM._zylinder(b),m,dict(b=None,oel=.1)),(rev([(48.6*b,139.6),(50.2*b,140),(50.2*b,141.2),(48.6*b,141.5)],40),'stahl',None));rennkopf(p,b,kopf,**k)
    for x in(-20,20):p+=bolt(7,11,6,typ='mutter',ueber=4).xf(aim((0,1,-.06)),(x,61.6,102 if x>0 else 78))
    for x in(-38,38):p+=bolt(7,11,6,typ='mutter',ueber=3).xf(t=(x,-39,79))
    p.add(rev([(12,177),(12,183),(10,184),(8,186),(8,198),(0,198)],6),'stahl');q=BM.zy_(p);e=BM.zp(0,0,192);d=BM.ZA;q.add(tube([e,e+d*30],[10,9],16),'gummi');q.add(tube(spline([e+d*26,e+d*40+V3([4,-4,4]),e+V3([26,-24,66]),V3([34,118,704])],20),4,10),'gummi');q.add(rev([(9,24),(11.5,26),(11.5,38),(8,41),(0,41)],18).xf(aim(d),e),'gummi')
    q.add(text_geo(text,FB,13,1.,.6,.2,True).xf(np.stack([V3([0,.743,-.669]),d,V3([1.,0,0])],1),BM.zp(46*b+1.6,2,108)),'gefraest');return q
for _i,_b,_m,_k,_t,_f in(('bt_zyl_80',1.05,'motor','rot','80',['#b3151a',.75,.28]),('bt_zyl_77r',1.05,'schwarz','rot','77 R',['#c79a3c',.85,.28]),('bt_zyl_88r',1.08,'gefraest','rot','88 R',['#1550b8',.75,.26]),('bt_zyl_95',1.12,'schwarz','rot','95 R',['#23252a',.8,.3])):
    def _z(B,b=_b,m=_m,k=_k,t=_t):
        """Rennzylinder mit gefraestem Kopf"""
        B.an('frame',zyl_bt(b,m,k,t,**(dict(m2='titan',mutter='messing',stufen=16) if t=='95 R' else {})))
    teil('zylinder',_i,'beta',farbe=_f)(_z)
def verg_bt(B,k,art):
    VA,VE=BM.VA,BM.VE;d=unit(VE-VA);u=unit(np.cross([1.,0,0],d));u=u if u[2]>0 else -u;R=np.stack([V3([1.,0,0]),u,d],1);R=R if np.linalg.det(R)>0 else np.stack([V3([-1.,0,0]),u,d],1);c=VA+d*46;p=P();r0=13*k;flach=art=='flach'
    def fn(x,y,z):
        a=s_cyl(x,y,z,(0,0,-28),(0,0,26),16.6*k,2)
        a=smin(a,s_box(x,y,z,(0,20*k,0),(20*k,24*k,10.5),3),4) if flach else smin(a,s_cyl(x,y,z,(0,-6*k,0),(0,40*k,0),16.5*k,2),5)
        a=smin(a,s_box(x,y,z,(0,-25*k,0),(20*k,15*k,21),4),5);a=smin(a,s_box(x,y,z,(0,-10*k,0),(22.5*k,2.6,23),2),2);a=smin(a,s_cyl(x,y,z,(17*k,2,8),(26*k,2,8),5.4,1),3);return smax(a,r0-np.sqrt(x*x+y*y),.6)
    p.add(sdf_geo(fn,(-34*k,-46*k,-32),(34*k,48*k,34),2.4,tris=2600),'alu' if flach else 'schwarz')
    if flach:                                                                             # rechteckiger Schieberdeckel, zwei Schrauben, schwarzes Beschleunigerpumpengehaeuse
        X=aim((0,1,0),(1,0,0));s_=np.sign((X@V3([1,0,0]))[0]) or 1.;p.add(ext(rrect(24,44*k,4) if abs((X@V3([1,0,0]))[0])<.5 else rrect(44*k,24,4),43*k,52*k,1.6,k=2).xf(X),'schwarz')
        for x in(-15*k,15*k):p+=bolt(5,typ='inbus').xf(aim((0,1,0)),(x,52*k,0))
        p.add(rev([(0,51*k),(7,51*k),(7,57*k),(5,59*k),(5,66*k),(0,66*k)],20).xf(aim((0,1,0))),'gefraest');p.add(ext(rrect(20,22,4),0,9,1.6,k=2).xf(aim((-1,0,0)),(-18.5*k,-12*k,2)),'schwarz')
    else:p.add(rev([(17.2*k,37*k),(18.6*k,37.6*k),(18.6*k,46*k),(16*k,49*k),(6,50*k),(5.4,56*k),(4,58*k),(0,58*k)],30).xf(aim((0,1,0))),'rot')
    p.add(rev([(r0,23),(16.6*k,23),(17.4*k,24),(17.4*k,29),(16.8*k,30),(r0+1.6,28.4),(r0,23)],44),'gefraest')
    for x in(-14,14):p+=bolt(4,7,3,typ='inbus',washer=False).xf(aim((0,-1,0)),(x*k,-40.*k,11))
    p.add(ext(circle(8.4,6),40.*k,47*k,.8,k=1).xf(aim((0,-1,0))),'messing');p.add(rev([(0,0),(3.4,0),(3.4,9),(5.2,9.4),(5.2,14),(0,14)],16).xf(aim((-1,0,0)),(-18*k,6,8)),'messing');p.add(rev([(0,0),(4,0),(4,6),(6,6.4),(6,12),(5,13),(0,13)],16).xf(aim((-1,.0,0)),(-18*k,10,-8)),'rot')
    q=p.xf(R,c);H=lambda *a_:BM.huellen(*a_);q+=H([VA-d*8,VA+d*2,c-d*22],19*max(1,k*.9),'gummi',True,8);e=c+u*(66 if flach else 57)*k
    q+=BM.zug([e,e+u*20,V3([20,-26,706]),V3([30,40,712])],2.6,20,'gummi',False);hm='schlauch' if flach else 'rot2'
    q.add(tube(spline([c+R@V3([22*k,2,8]),c+R@V3([40*k,0,0]),V3([52,-90,640]),V3([48,-60,712])],20),3.6,9,caps=None),'gummi')
    for s_,z in((-1,498),(1,506)):q.add(tube(spline([c+R@V3([s_*15*k,-34*k,0]),c+R@V3([s_*24*k,-46*k,2]),V3([s_*30+6,-104,540]),V3([s_*24+14,-126,z])],18),2.6,8),'dekor2' if not flach else 'gummi')
    B.an('frame',q)
@teil('vergaser','bt_ver_28','beta',farbe=['#c89a34',.9,.25])
def _(B):
    """Rundschieber-Rennvergaser: schwarzer Koerper, goldene Kappe, blanker Trichter, helle Entlueftungsschlaeuche. Vorbild Stage6 PWK"""
    verg_bt(B,1.30,'pwk')
@teil('vergaser','bt_ver_30','beta',farbe=['#c4171b',.7,.3])
def _(B):
    """Flachschieber: heller Koerper, flacher rechteckiger Schieberturm mit schwarzem Deckel, seitliche Pumpe, breiter Trichter"""
    verg_bt(B,1.36,'flach')
# ---------------------------------------------------------------- Block 3: Schutzblech, Maske, Lenker, Bank, Raeder, Gabel
import moped_beta_plastik as PL
@teil('kotfluegel','bt_kot_sm','beta',aus=['verkleidung__bt_vkl_kit__kot','verkleidung__bt_vkl_carbon__kot','verkleidung__bt_vkl_schwarz__kot'],**BT)
def _(B):
    """kurzes spitzes Supermoto-Schutzblech: laeuft vorn schmal zu, liegt tiefer ueber dem Rad, zwei Luftschlitze je Seite"""
    KL=PL.KL;E_=KL-128
    def fn(s,v):q=PL.f_kot(s,v);k=np.clip((q[:,1]-545)/230,0,1.4);q=q.copy();q[:,2]-=46*k**1.7;return q
    from shapely.geometry import LineString
    o=Polygon(fillet([(0,-60),(4,-100),(300,-100),(400,-92),(E_-120,-72),(E_-24,-30),(E_,-12),(E_,12),(E_-24,30),(E_-120,72),(400,92),(300,100),(4,100),(0,60)],[4,6,60,60,60,16,8,8,16,60,60,60,6,4],20,True))
    for g in(1,-1):
        for a,b in((70,150),(178,258)):o=o.difference(LineString([(a,g*44),(b,g*52)]).buffer(6.5,quad_segs=6))
    p=PL.dek(PL.haut2(o,fn,18,11.5,2.6,'lack','plastik',(0,640,700)),PL.uv_kot)
    for x in(-34,34):
        for f in(-30,34):q=PL.fp(x,f,604);z=fn(V3([float(np.interp(q[1],PL._kc[:,0],PL._kl))]),V3([x/68*62]))[0,2]-2.8;p+=bolt(6,11,3.4,typ='inbus').xf(aim(-PL.FU),q+PL.FU*(z-q[2])/PL.FU[2])
    B.an('steer',p,'__v')
@teil('scheinwerfer','bt_lic_cross','beta',aus=['verkleidung__bt_vkl_kit__maske','verkleidung__bt_vkl_carbon__maske','verkleidung__bt_vkl_schwarz__maske'],**BT)
def _(B):
    """Startnummer-Tafel wie an der Crossmaschine: Mitte flach, Seiten nach hinten gezogen, unten Fenster mit LED-Lampe, Gummibaender um die Gabel"""
    from shapely.geometry import box
    c,r=lampe_mitte(B);yb=c[1]+16.;zb=c[2]-78.;H=262.;nei=.30
    def fn(u,v):
        u=np.atleast_1d(np.asarray(u,float));v=np.atleast_1d(np.asarray(v,float));k=np.clip(np.abs(u)-58,0,99);return np.stack([u,yb-nei*v-.0125*k**2-(.10*k),zb+v*.955-.10*k],1)
    U=Polygon(fillet([(-60,0),(60,0),(104,54),(122,150),(108,228),(74,H),(-74,H),(-108,228),(-122,150),(-104,54)],[16,16,26,40,26,20,20,26,40,26],16,True));F=box(-45,20,45,66).buffer(4,quad_segs=5)
    for g in(1,-1):U=U.difference(Polygon([(g*92,96),(g*100,96),(g*107,150),(g*99,150)]).buffer(2.5,quad_segs=4))
    p=PL.haut2(U.difference(F),fn,12,12,2.4,'dekorw','schwarz',(0,-400,zb));o=fn(0,154)[0];n=unit(V3([0,.955,nei]));u=unit(V3([0,-nei,.955]));R=np.stack([(-1,0,0),u,n],1);p.add(text_geo('50',FB,104,.5,.5,0,True,seg=5).xf(R,o+n*1.35),'schwarz')
    q=P();L=fn(0,43)[0]-n*2;q.add(ext(rrect(100,58,9),-34,-1.2,2.2,k=2).xf(R,L),'schwarz')if 0 else None
    q.add(ext(rrect(97,55,8),-30,2.6,1.6,[rrect(80,38,5)],k=2).xf(R,L),'schwarz');q.add(ext(rrect(97,55,8),-32,-28,1.,k=1).xf(R,L),'schwarz');q.add(ext(rrect(81,39,5),-22,-20,.4,k=1).xf(R,L),'chrom')
    for x in(-26,0,26):q.add(rev([(12.6,-20),(12.6,-8.4),(11.8,-8.4),(11.6,-9),(8,-17),(4,-20)],28).xf(R,L+R@V3([x,3,0])),'chrom');q.add(rev([(4.2,-20),(4.2,-16),(3,-14.4),(0,-14)],18).xf(R,L+R@V3([x,3,0])),'licht_vorn')
    q.add(ext(rrect(74,5,2.4),-20,-15,.8,k=1).xf(R,L+R@V3([0,-14,0])),'licht_vorn');q.add(ext(rrect(80.6,38.6,5),-1.4,.4,.5,k=1).xf(R,L),'glas')
    for x in(-20,20):q.add(ext(rrect(16,40,3),-46,-31,1.2,k=1).xf(R,L+R@V3([x,0,0])),'plastik')
    p+=q;G=gabellinie(B)
    for g in(-1,1):
        for v,z in((206,1015),(92,905)):
            A=auf(G[g],z);e=fn(g*84,v)[0]-n*2;d=G[g][2]
            p.add(rev([(27.4,-11),(30.4,-11),(30.4,11),(27.4,11)],40,closed_prof=True).xf(aim(d),A),'gummi');p.add(aussen_(band([e-n*1+V3([-g*8,0,0]),e-n*9,A+V3([0,34,0])+(e-A)*V3([.35,.3,0]),A+V3([0,29.4,0])],17,3.,d,6)),'gummi');p+=bolt(5,typ='inbus').xf(aim(n),fn(g*84,v)[0]+n*1.2)
    B.an('steer',p)
@teil('lenker','bt_len_cross','beta',farbe=['#c79a3c',.85,.27],**BT)
def _(B):
    """konischer Lenker: in der Klemmung 28,6 mm dick, laeuft zu den Griffen duenn aus, dicke schwarze Klemmboecke"""
    V=alle_punkte(B.M['lenker__stock']);r=V[(abs(V[:,2]-1110)<60)];X=np.arange(-250,251,10.);C=[]
    for x in X:
        k=r[(abs(r[:,0]-x)<9)];h=k[k[:,2]>k[:,2].max()-26] if len(k) else r[:1];C.append(((h.min(0)+h.max(0))/2)[1:])
    C=V3(C);ax=lambda x:np.stack([np.interp(x,X,C[:,0]),np.interp(x,X,C[:,1])],1)
    def xf(W):
        c=ax(W[:,0]);d=W[:,1:]-c;l=np.linalg.norm(d,axis=1);f=np.clip((205-np.abs(W[:,0]))/110,0,1);f=f*f*(3-2*f);g=np.clip((46-l)/18,0,1);W=W.copy();W[:,1:]+=d/np.maximum(l,1e-6)[:,None]*(4.*f*g)[:,None];return W
    B.an('steer',kopie(B,'lenker__stock',teilen=lambda C_,m:np.where(abs(C_[:,0])<205,'rot',m) if m in('alu','schwarz') else np.full(len(C_),{'rot':'licht_hinten'}.get(m,m),object),xf=xf))
@teil('sitzbank','er_sit_rippen','beta',farbe=['#1f55c8',0.,.62],**BT)
def _(B):
    """zweifarbiger Bezug: Flanken blau, oben schwarzer Griffstoff mit breiten Rippen und heller Naht"""
    V=alle_punkte(B.M['sitzbank__stock'],('sitz',));yy=np.arange(V[:,1].min(),V[:,1].max(),12.);oz=V3([V[(abs(V[:,1]-y)<26)][:,2].max(initial=-1) for y in yy]);yy,oz=yy[oz>0],oz[oz>0];bw=V3([abs(V[(abs(V[:,1]-y)<26)&(V[:,2]>z-9)][:,0]).max() for y,z in zip(yy,oz)]);ob=lambda y:np.interp(y,yy,oz)
    p=kopie(B,'sitzbank__stock',{'naht':'dekorw'},teilen=lambda C,m:np.where(C[:,2]>ob(C[:,1])-7.5,'gummi','rot') if m=='sitz' else np.full(len(C),m,object));D=np.concatenate([g.V[g.T] for g,m,_ in p.it if m in('rot','gummi')])
    for k in range(11):
        y=8-k*50.;b=float(np.interp(y,yy,bw))-9;q=[]
        for x in np.linspace(-b,b,15):
            z=strahl(D,(x,y-14*(1-(x/b)**2)+7,1300),(0,0,-1))
            if z is not None:q.append(z+V3([0,0,.6]))
        if len(q)==15:p.add(tube(q,np.r_[1.5,3.6,[4.6]*11,3.6,1.5],9),'gummi')
    B.an('frame',p)
@teil('felgen','bt_fel_farbe','beta',felge=['#c9973a',.85,.26],**BT)
def _(B):
    """Supermoto-Speichenraeder: goldene Alufelge, 36 Edelstahlspeichen mit Nippeln, gefraeste Nabe"""
    for s,k in(('v','wheel_f'),('h','wheel_r')):B.an(k,ans_rad(BR.felge_draht(s),B.ort(k)),'__'+s,o=B.ort(k))
@teil('gabel','bt_gab_sport','beta',mit=['gabel__stock__o','gabel__stock__u'],farbe=['#1550b8',.75,.26])
def _(B):
    """Sportfedern: blaue Vorspann-Einsteller oben auf beiden Rohren, blaue Staubkappen-Ringe am Tauchrohr"""
    V=alle_punkte(B.M['gabel__stock__o']);G=gabellinie(B);p=P()
    for g in(-1,1):
        d=-G[g][2];A=auf(G[g],1058);k=V[(V[:,0]*g>0)];h=float(((k-A)@d)[np.linalg.norm((k-A)-((k-A)@d)[:,None]*d,axis=1)<24].max());M=aim(d,(1,0,0))
        p.add(rev([(0,h-2),(16.4,h-2),(17.4,h-1),(17.4,h+5),(16.4,h+6),(12,h+6.4),(0,h+6.4)],44).xf(M,A),'rot');p.add(ext(circle(12.7,6),h+6,h+13,1.,k=2).xf(M,A),'rot');p.add(rev([(0,h+12.8),(6,h+12.8),(6,h+17),(5,h+18),(0,h+18)],20).xf(M,A),'gefraest');p.add(ext(rrect(8,1.6,.4),h+17.6,h+18.2,.1,k=1).xf(M,A),'schwarz')
    B.an('steer',p,'__e')
# ---------------------------------------------------------------- Block 4: neue Teile aus den Laeden
from shapely.geometry import Point
MASKAUS=dict(aus=['verkleidung__bt_vkl_kit__maske','verkleidung__bt_vkl_carbon__maske','verkleidung__bt_vkl_schwarz__maske'])
def gabelbaender(B,p,fn,n,L):
    """Gummibaender mit Schnalle von der Maske um die Gabelrohre: L = [(u, v, Hoehe am Rohr)] je Seite"""
    G=gabellinie(B)
    for g in(-1,1):
        for u,v,z in L:
            A=auf(G[g],z);e=fn(g*u,v)[0]-n*2;d=G[g][2];p.add(rev([(27.4,-11),(30.4,-11),(30.4,11),(27.4,11)],40,closed_prof=True).xf(aim(d),A),'gummi')
            p.add(aussen_(band([e-n*1+V3([-g*6,0,0]),e-n*9,A+V3([0,34,0])+(e-A)*V3([.35,.3,0]),A+V3([0,29.4,0])],17,3.,d,6)),'gummi');p+=bolt(5,typ='inbus').xf(aim(n),fn(g*u,v)[0]+n*1.2)
def strahl_rund(R,c,r,t=34.,led=False,m='schwarz'):
    """runder Einbaustrahler: Topf, Zierring, Spiegel, Birne, gewoelbtes Glas. +z = nach vorn"""
    q=P();q.add(rev([(0,-t),(r*.7,-t),(r+2,-t*.35),(r+2.4,0),(r+2,1.6),(r-1.2,1.8),(r-1.6,0)],40),m)
    q.add(rev([(r-1.6,-.4),(r*.86,-t*.28),(r*.52,-t*.58),(5,-t*.72),(0,-t*.72)],40),'chrom');q.add(rev([(4.6,-t*.72),(4.8,-t*.34),(3.4,-t*.27),(0,-t*.25)],18),'licht_vorn')
    if led:q.add(rev([(r*.80,-t*.24),(r*.94,-t*.05),(r*.94,-t*.10),(r*.80,-t*.30)],40,closed_prof=True),'licht_vorn')
    q.add(rev([(r-1.6,.6),(r*.7,2.6),(r*.35,3.6),(0,4.)],40),'glas');return q.xf(R,c)
@teil('scheinwerfer','bt_lic_spots','beta',**MASKAUS)
def _(B):
    """Supermoto-Maske mit zwei Strahlern: gewoelbtes Schild, darunter spitz zulaufende Oeffnung mit zwei runden Lampen, Kinn und offene Backen. Vorbild STR8 Supermoto"""
    c,r=lampe_mitte(B);yb=c[1]+26.;zb=c[2]-74.;nei=.30
    def fn(u,v):
        u=np.atleast_1d(np.asarray(u,float));v=np.atleast_1d(np.asarray(v,float));return np.stack([u,yb-nei*np.maximum(v-70,0)-.0052*u**2+20*np.exp(-(u/40.)**2)*np.exp(-((v-58)/62.)**2)-.16*np.maximum(60-v,0),zb+v*.955],1)
    U=Polygon(fillet([(-30,0),(30,0),(46,26),(84,22),(98,84),(112,166),(96,214),(82,262),(-82,262),(-96,214),(-112,166),(-98,84),(-84,22),(-46,26)],[10,10,10,16,30,30,30,26,26,30,30,30,16,10],14,True))
    M_=Polygon(fillet([(-100,176),(-60,154),(0,147),(60,154),(100,176),(86,120),(52,84),(0,68),(-52,84),(-86,120)],[4,30,40,30,4,26,30,40,30,26],10,True));U=U.difference(M_)
    for g in(1,-1):U=U.difference(Polygon(fillet([(g*54,38),(g*78,34),(g*86,78),(g*62,66)],[5,6,6,6],8,True)))
    p=PL.haut2(U,fn,11,11,2.6,'schwarz','plastik',(0,-400,zb));n=unit(V3([0,.955,nei]));u_=unit(V3([0,-nei,.955]));R=np.stack([(-1,0,0),u_,n],1)
    K=M_.buffer(5,quad_segs=4)                                                            # Lampenkoerper hinter der Oeffnung
    def fk(u,v):
        q=fn(u,v);q[:,1]=yb-nei*np.maximum(np.atleast_1d(v)-70,0)-24-.0052*np.atleast_1d(u)**2;return q
    LO=[Point(g*29,113).buffer(21.6,quad_segs=10) for g in(1,-1)];p+=PL.haut2(K.difference(LO[0]).difference(LO[1]),fk,14,14,2.,'plastik','plastik',(0,-400,zb))
    for g in(1,-1):p+=strahl_rund(R,fk(g*29,113)[0]+n*1.5,22.,36.)
    for g in(1,-1):p.add(band([fk(g*92,118)[0]-n*2,fk(g*92,118)[0]+n*10,fn(g*93,110)[0]-n*3],16,2.4,u_,4),'plastik')
    gabelbaender(B,p,fn,n,[(84,200,978),(74,54,905)]);B.an('steer',p)
@teil('scheinwerfer','bt_lic_duke','beta',**MASKAUS)
def _(B):
    """kantige Maske in Carbon-Optik mit einer grossen Linse und Leuchtring, Falz in der Mitte, zwei Luftschlitze. Vorbild TNT Duke"""
    c,r=lampe_mitte(B);yb=c[1]+30.;zb=c[2]-70.;nei=.26
    def fn(u,v):
        u=np.atleast_1d(np.asarray(u,float));v=np.atleast_1d(np.asarray(v,float));a=np.abs(u);return np.stack([u,yb-nei*np.maximum(v-96,0)-.10*a-.42*np.maximum(a-56,0)-.20*np.maximum(70-v,0),zb+v*.965],1)
    U=Polygon(fillet([(-30,0),(30,0),(74,40),(116,118),(108,164),(62,214),(50,286),(-50,286),(-62,214),(-108,164),(-116,118),(-74,40)],[8,8,8,10,10,14,12,12,14,10,10,8],10,True));Lo=Point(0,112).buffer(50,quad_segs=12);U=U.difference(Lo)
    for g in(1,-1):U=U.difference(Polygon([(g*66,150),(g*92,146),(g*86,158),(g*62,178)]).buffer(2.5,quad_segs=4)).difference(Polygon([(g*30,206),(g*42,206),(g*38,252),(g*28,252)]).buffer(2,quad_segs=4))
    p=PL.haut2(U,fn,10,10,2.8,'carbon','plastik',(0,-400,zb));n=unit(V3([0,1.,.10]));R=np.stack([(-1,0,0),unit(np.cross(n,(-1.,0,0))),n],1);o=fn(0,112)[0]+V3([0,-4,0])
    p.add(rev([(44,-30),(56,-30),(56,-3),(53.6,3.4),(50,5.6),(47.4,4.4),(46.4,0),(46.4,-10),(44,-30)],64).xf(R,o),'schwarz');p.add(rev([(0,-32),(56,-32),(56,-29),(0,-29)],48).xf(R,o),'schwarz')
    p.add(rev([(46.3,-9),(46.3,-3),(41.6,-6),(40.4,-9)],64,closed_prof=True).xf(R,o),'licht_vorn');p.add(rev([(46,-8.6),(41,-8.6),(33,-20),(20,-28.6),(0,-28.6)],56).xf(R,o),'chrom')
    p.add(rev([(27.4,-28),(29.6,-28),(29.6,-13),(27.4,-13)],48,closed_prof=True).xf(R,o),'schwarz')
    p.add(rev([(27.3,-19),(24,-14),(18,-9),(9,-5.2),(0,-4)],44).xf(R,o),'glas');p.add(rev([(0,-29),(14,-29),(14,-22),(0,-22)],28).xf(R,o),'licht_vorn');p.add(rev([(47,-1.4),(38,1.2),(20,2.8),(0,3.2)],56).xf(R,o),'glas')
    p.add(tube([o-n*30,o-n*52],[40,24],30),'schwarz');gabelbaender(B,p,fn,n,[(88,152,976),(66,50,905)]);B.an('steer',p)
from teile_zub_allg import griff_achse
@teil('spiegel','bt_spi_enden','beta',farbe=['#1a1b1e',.6,.3],folgt='griff')
def _(B):
    """runder gefraester Spiegel unter dem Lenkerende. Die Klemme sitzt auf einem 24 mm langen Zwischenstueck, so passen Handschuetzer und Griffgewichte dazwischen"""
    auge=B.ort('cam_fp')
    for s,sg in(('l',-1),('r',1)):
        a,d,L=griff_achse(B,s);z0=a+d*(L+1);e=a+d*(L+33);M=aim(d,(0,0,1));p=P((rev([(11.4,-7.5),(17.5,-7.5),(18.2,-6.6),(18.2,6.6),(17.5,7.5),(11.4,7.5)],40).xf(M,e),'schwarz',None),(rev([(0,0),(11.6,0),(11.6,8),(10.4,9),(10.4,20),(11.6,21),(11.6,38),(9,39.6),(0,39.6)],32).xf(M,z0),'gefraest',None))
        c=e+V3([sg*46,26.,-58.]);n=unit(c-e);R=blick(c,auge);p+=spiegelkopf(circle(40.,56),'rot',13.,2.2,((1,0),(1.02,-1.2),(1.02,-7),(.985,-8.5),(.80,-11),(.55,-16),(.30,-20.5),(.02,-21))).xf(R,c)
        w=unit(V3([0,1.,0]));arm=ext(fillet([(-7,8),(7,8),(6,58),(4.5,76),(-4.5,76),(-6,58)],2.5,30,True),-4,4,1.1,[ccw(fillet([(-3.2,24),(3.2,24),(2.4,52),(-2.4,52)],2,30,True))],k=2);z=c-R[:,2]*13;h=unit(z-e);x=unit(np.cross(h,w));p.add(arm.xf(np.stack([x,h,np.cross(x,h)],1),e+h*8.),'schwarz');p+=bolt(5,typ='inbus').xf(aim(w),z+w*4);p+=bolt(5,typ='inbus').xf(aim(-w),e+h*18.-w*5);B.an('steer',p,'__'+s)
EINTRAG['bt_fel_blau']=dict(slot='felgen',bikes={'beta':'bt_fel_farbe_bt_beta'},netz='bt_fel_farbe',felge=['#1746b8',.8,.26])
@teil('felgen','bt_fel_rand','beta',farbe=['#e01b1b',0.,.35])
def _(B):
    """Serienrad mit Klebestreifen auf dem Felgenhorn, beide Seiten"""
    for q,e in(('v','wheel_f'),('h','wheel_r')):
        o=B.ort(e);p=kopie(B,'felgen__stock__'+q);D=dreiecke(B,'felgen__stock__'+q)
        for g in(1,-1):
            f=[]
            for r in np.arange(219,233,.8):
                h=[strahl(D,(g*140,o[1]+r*math.cos(w),o[2]+r*math.sin(w)),(-g,0,0)) for w in(.35,1.4,2.45,3.5,4.55,5.6)];h=[abs(t[0]) for t in h if t is not None];f.append((r,float(np.median(h)) if len(h)>3 else np.nan))
            f=V3(f);f=f[np.isfinite(f[:,1])];rr_=np.linspace(222.5,229.5,5);x=np.interp(rr_,f[:,0],f[:,1])+.5;z=np.linspace(0,2*np.pi,97)[:-1]
            W_=np.stack([np.stack([np.full(96,g*a),o[1]+b*np.cos(z),o[2]+b*np.sin(z)],1) for a,b in zip(x,rr_)]);h=grid(W_,False,True);w=np.cross(h.V[h.T[0,1]]-h.V[h.T[0,0]],h.V[h.T[0,2]]-h.V[h.T[0,0]])[0]*g;p.add(h if w>0 else h.flip(),'rot')
        B.an(e,p,'__'+q,o=o)
@teil('kuehlung','bt_kue_schlauch','beta',mit=['kuehlung__stock__pumpe'],farbe=['#c4171b',0.,.36])
def _(B):
    """rote Silikonschlaeuche mit Edelstahlschellen, Kuehler bleibt Serie"""
    def stoff(C,m):
        q=(C-KC)@KN_;h=np.abs((C-KC)@KD);z=(np.abs(q)<30)&(h<112)&(C[:,1]>240);return np.where(z,m,'rot') if m=='gummi' else np.full(len(C),m)
    B.an('frame',kopie(B,'kuehlung__stock__kuehler',teilen=stoff))
@teil('kruemmer','bt_krm_band','beta')
def _(B):
    """Serienkruemmer mit Hitzeschutzband umwickelt, drei Edelstahlbinder, Enden bleiben blank"""
    p=kopie(B,'kruemmer__stock');a,b=26.,AKN-10;n=int((b-a)/2.6);X=np.linspace(a,b,n);C=V3([AB.p(x) for x in X]);T_=np.gradient(C,axis=0);T_/=np.linalg.norm(T_,axis=1)[:,None];u=unit(np.cross(T_[0],(1.,.3,0)));ph=np.linspace(0,2*np.pi,29)[:-1];R=[]
    for i in range(n):
        u=unit(u-T_[i]*(u@T_[i]));w=np.cross(T_[i],u);f=(X[i]/17.+ph/(2*np.pi))%1.;e=min(1.,(X[i]-a)/3.,(b-X[i])/3.);r=BM.ar(X[i])+.3+(1.1+1.5*f*np.clip((1-f)/.12,0,1))*max(e,0);R.append(C[i]+r[:,None]*(np.cos(ph)[:,None]*u+np.sin(ph)[:,None]*w))
    g=grid(V3(R),False,True);j=g.T[len(g.T)//2];q=np.cross(g.V[j[1]]-g.V[j[0]],g.V[j[2]]-g.V[j[0]]);m=g.V[j].mean(0);k=np.argmin(np.linalg.norm(C-m,axis=1));g=g if q@(m-C[k])>0 else g.flip();p.add(g,'hitzeband')
    for x in(a+7,(a+b)/2,b-7):
        r=BM.ar(x)+2.7;M=aim(AB.p(x+2)-AB.p(x-2),(1,0,0));p.add(rev([(r-.6,-3.2),(r+.6,-3.2),(r+.6,3.2),(r-.6,3.2)],36).xf(M,AB.p(x)),'edelstahl');p.add(ext(rrect(9,8,1.4),-.6,3.4,.7,k=1).xf(M@V3([[0,0,1],[0,1,0],[-1,0,0]]).T,AB.p(x)+M@V3([r,0,0])),'edelstahl')
    B.an('frame',p)
@teil('buegel','bt_bue_platte','beta')
def _(B):
    """Motorschutz aus 3 mm Alublech unter den Rahmenrohren: vorn hochgezogen, Seiten gekantet, Loecher, zwei Sicken, vier Klemmen am Rohr"""
    c=spline([(0,y,z) for y,z in((208,430),(174,381),(141,346),(108,312),(78,293.5),(40,283.5),(0,281.5),(-60,281.5),(-124,281.5))],160)[:,1:];l=np.r_[0,np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))];L_=float(l[-1]);t=np.gradient(c,axis=0);t/=np.linalg.norm(t,axis=1)[:,None];nn=np.stack([t[:,1],-t[:,0]],1);nn=nn*np.sign(-nn[-1,1])
    def fn(s,x):
        s=np.atleast_1d(np.asarray(s,float));x=np.atleast_1d(np.asarray(x,float));a=np.abs(x);o=np.stack([np.interp(s,l,c[:,0]),np.interp(s,l,c[:,1])],1);n_=np.stack([np.interp(s,l,nn[:,0]),np.interp(s,l,nn[:,1])],1);w=np.clip((a-82)/9.,0,np.pi/2);xx=np.where(a<82,a,82+9*np.sin(w));h=np.where(a<82,0,9*(1-np.cos(w)))+np.maximum(a-82-9*np.pi/2,0)
        h=h-2.6*np.exp(-((a-30)/6.)**2)*np.clip((s-24)/20,0,1)*np.clip((L_-24-s)/20,0,1);q=o-n_*h[:,None];return np.stack([np.sign(x)*xx,q[:,0],q[:,1]],1)
    U=Polygon(fillet([(0,-74),(12,-86),(70,-104),(120,-116),(L_-90,-116),(L_-30,-100),(L_,-78),(L_,78),(L_-30,100),(L_-90,116),(120,116),(70,104),(12,86),(0,74)],[8,12,30,30,20,16,10,10,16,20,30,30,12,8],16,True))
    for s in(34,64,94):U=U.difference(Point(s,0).buffer(9.5,quad_segs=8))
    for s in(48,78):
        for g in(-1,1):U=U.difference(Point(s,g*52).buffer(8,quad_segs=8))
    for s in(L_-150,L_-112,L_-74):U=U.difference(Point(s,0).buffer(1,quad_segs=8).union(Polygon([(s-6,-13),(s+6,-13),(s+6,13),(s-6,13)])).buffer(3,quad_segs=5))
    p=PL.haut2(U,fn,9,9,3.,'gefraest','gefraest',(0,40,900));FR=dreiecke(B,'frame')
    for s in(26,L_-46):
        for g in(-1,1):q=fn(s,g*70)[0];n_=V3([0,np.interp(s,l,nn[:,0]),np.interp(s,l,nn[:,1])]);p.add(rev([(0,1.4),(9,1.4),(10,2),(9.4,3.2),(0,3.4)],24).xf(aim(n_),q),'schwarz');p+=bolt(6,typ='inbus',washer=False).xf(aim(n_),q+n_*3.2);t_=strahl(FR,q-n_*2,-n_);h=float(np.linalg.norm(t_-q)) if t_ is not None else 7.;h=min(h,60.)+3;p.add(rev([(0,-h),(8,-h),(8,-1.4),(0,-1.4)],20).xf(aim(n_),q),'gummi' if h<14 else 'alu')
    B.an('frame',p)
@teil('sitzbank','bt_sit_stufe','beta',farbe=['#c4171b',0.,.55])
def _(B):
    """Rennbank mit Stufe: Hoecker hinten haelt den Fahrer, die Stufe als farbiges Feld mit Naht, Griffstoff in der Mulde"""
    V=alle_punkte(B.M['sitzbank__stock'],('sitz',));yy=np.arange(V[:,1].min(),V[:,1].max(),12.);oz=V3([V[(abs(V[:,1]-y)<26)][:,2].max(initial=-1) for y in yy]);yy,oz=yy[oz>0],oz[oz>0];ob=lambda y:np.interp(y,yy,oz)
    k_=lambda y:np.interp(-y,[0,60,200,330,352,372,392,430,540,575,590],[0,-3,-14,-14,-4,26,38,40,22,4,0])
    def xf(W):h=np.clip((W[:,2]-ob(W[:,1])+58)/40.,0,1);h=h*h*(3-2*h);W=W.copy();W[:,2]+=k_(W[:,1])*h;return W
    p=P();Y1,Y2=-338.,-412.;weg={'naht':None}
    p+=kopie(B,'sitzbank__stock',weg,[((0,1,0),Y1)],xf,lambda C,m:np.where(C[:,2]>ob(C[:,1])-9,'gummi',m) if m=='sitz' else np.full(len(C),m,object))
    p+=kopie(B,'sitzbank__stock',weg|{'sitz':'rot'},[((0,-1,0),-Y1),((0,1,0),Y2)],xf);p+=kopie(B,'sitzbank__stock',weg,[((0,-1,0),-Y2)],xf);D=np.concatenate([g.V[g.T] for g,m,_ in p.it if m in('sitz','gummi','rot')])
    for y in(Y1+4,Y2-4):                                                                  # helle Naht neben dem farbigen Feld
        q=[z for z in(strahl(D,(x,y,1300),(0,0,-1)) for x in np.linspace(-98,98,41)) if z is not None];p.add(tube(V3(q)+[0,0,.3],np.r_[.4,[1.]*(len(q)-2),.4],6),'dekorw')
    B.an('frame',p)
@teil('auspuff','bt_aus_carbon','beta')
def _(B):
    """Serienbirne mit Endtopf aus Carbon: sechseckig mit runden Kanten, Edelstahlkegel hinten, schwarze Kappe vorn. Vorbild LeoVince X-Fight"""
    w=float(AED@AE0)-2.;p=kopie(B,'auspuff__stock',None,[(-AED,-w)]);M=aim(AED,(1,0,0));L=LT-6;t=np.linspace(0,2*math.pi,97)[:-1];rk=36.5+1.9*np.cos(6*t)-.5*np.cos(12*t)
    kx=lambda k,z:np.stack([k*rk*np.cos(t),k*rk*np.sin(t),np.full(96,z)],1);kz=lambda q:mantel(kx,q,M,AE0)
    p.add(kz([(.02,-7),(.46,-7),(.50,-3),(.84,5),(1.0,15),(1.035,17),(1.035,30),(.99,30.6)]),'schwarz');p.add(kz([(1,28)]+[(1,z) for z in np.linspace(46,L-76,5)]+[(1,L-58)]),'carbon')
    p.add(kz([(.99,L-60.6),(1.035,L-60),(1.035,L-44),(1.0,L-42),(.80,L-14),(.62,L-2),(.56,L),(.50,L-1)]),'edelstahl',.25);p.add(rev([(19.4,L-3),(18.6,L+3),(17.6,L+4),(16.6,L+3),(16.2,L-64)],36).xf(M,AE0),'edelstahl',.4);p.add(rev([(16.3,L-64),(0,L-64)][::-1],24).xf(M,AE0),'gummi')
    for z in(23,L-52):JE.nietring(p,AE0,M,38.4,z,12,'edelstahl',2.2)
    p.add(rev([(27.5,-4.5),(17,-5.5),(16.5,-12),(13,-13)][::-1],30).xf(M,AE0),'edelstahl');topfschellen(p,36.5,L,'edelstahl','x')
    for q in(.40,.80):
        z=min(112,L*.40) if q<.5 else L*.8;p.add(kz([(1.0,z-10),(1.05,z-10),(1.055,z-9),(1.055,z+9),(1.05,z+10),(1.0,z+10)]),'edelstahl',.1)
    B.an('frame',p);B.mk('fx_exhaust','frame',AE0+AED*(L+4),AED)
@teil('tacho','bt_tac_temp','beta',mit=['tacho__stock'])
def _(B):
    """runde Zusatzanzeige fuer die Wassertemperatur, mit Schelle links neben dem Display am Lenkerrohr"""
    p=P();c=V3([-106,308.2,1081.2]);a=unit(V3([-50,-7.5,19]));p.add(rev([(10.9,-7),(16.5,-7),(17,-6),(17,6),(16.5,7),(10.9,7)],34,closed_prof=True).xf(aim(a),c),'schwarz');n=unit(V3([0,-.80,.60]));o=c+V3([-1,-16,45]);M=aim(n);r=V3([1.,0,0]);u=np.cross(n,r)
    p.add(rev([(0,-20),(19,-20),(22,-17),(24.5,-4),(26,0),(26,5),(24.6,6.2),(22.6,6.2),(22.6,3)],52).xf(M,o),'schwarz');p.add(rev([(26.1,-1),(26.9,0),(26.9,4),(26.1,5)],52).xf(M,o),'gefraest');p.add(rev([(22.8,3.4),(0,3.4)],44).xf(M,o),'plastik')
    for i in range(17):
        w=rad(215-i*15.6);q=unit(r*math.cos(w)+u*math.sin(w));g=i%2==0;p.add(ext(rrect(1.5 if g else .8,5.4 if g else 3.,.3),0,.5,.1,k=1).xf(np.stack([np.cross(q,n),q,n],1),o+n*3.5+q*(17.6 if g else 18.8)),'rot' if i>12 else 'dekorw')
    w=rad(128);q=r*math.cos(w)+u*math.sin(w);p.add(ext([(-1.5,-5),(1.5,-5),(.45,15),(-.45,15)],0,1,.2,k=1).xf(np.stack([np.cross(q,n),q,n],1),o+n*4.2),'zeiger');p.add(rev([(0,0),(3.4,0),(3.4,2),(0,2.4)],18).xf(M,o+n*4.2),'schwarz')
    p.add(text_geo('TEMP',FB,4.6,.3,.3,0,True,seg=3).xf(np.stack([r,u,n],1),o+n*3.6-u*10.5),'dekorw');p.add(rev([(22.7,5.6),(0,5.6)],36).xf(M,o),'glas')
    b=o-n*14;k=c+unit(b-c)*13;p.add(tube([k,(k+b)/2+V3([0,3,0]),b],[7,5.6,6.4],16),'schwarz');p+=bolt(5,typ='inbus').xf(aim(-a),c-a*7+V3([0,0,14]));e=o-n*20-u*6
    p.add(tube(spline([e,e-n*16-u*4,V3([-84,330,1098]),V3([-64,346,1072]),V3([-44,356,1040])],18),1.9,8),'kabel');B.an('steer',p)
def cnc_deckel(p,sg,c,R,x0,h,n=8,mitte=15.,text=''):
    """gefraester Deckel mit Taschen: sg=+1 rechts, c=(y,z) Mitte, x0 = Unterkante, h = Hoehe ueber x0. Fasen blank, Taschen in der Tiefe"""
    M=np.stack([(0,sg*1.,0),(0,0,1.),(sg*1.,0,0)],1);o=V3([sg*x0,c[0],c[1]]);f=lambda q,m,n_=72:p.add(rev(q,n_).xf(M,o),m)
    f([(R+.6,0),(R+.6,h-9),(R-.6,h-7.6)],'rot');f([(R-.6,h-7.6),(R-3.2,h-6.6)],'gefraest');f([(R-3.2,h-6.6),(R-9,h-6.4)],'rot');f([(R-9,h-6.4),(R-10.4,h-1.2)],'rot');f([(R-10.4,h-1.2),(R-11.6,h-.2)],'gefraest')
    r1,r0=R-11.6,mitte+5;H=[]
    for i in range(n):
        a=2*np.pi*i/n;b=np.pi/n-.10;t=np.linspace(-1,1,9);ra,rb=r1-5.,r0+3;q=[(ra*math.cos(a+u*(b-.02)),ra*math.sin(a+u*(b-.02))) for u in t]+[(rb*math.cos(a+u*(b-.12)),rb*math.sin(a+u*(b-.12))) for u in t[::-1]];H.append([tuple(z) for z in Polygon(q).buffer(-2.4).buffer(2.4,quad_segs=4).exterior.coords[:-1]])
    U=Point(0,0).buffer(r1,quad_segs=24)
    for q in H:U=U.difference(Polygon(q))
    U=U.difference(Point(0,0).buffer(mitte,quad_segs=12));fl=lambda z:(lambda u,v:np.stack([np.atleast_1d(np.asarray(u,float)),np.atleast_1d(np.asarray(v,float)),np.full(np.size(u),z)],1))
    p+=PL.haut2(U,fl(h-.2),9,9,3.2,'rot','rot',(0,0,-400)).xf(M,o);f([(r1+.4,h-3.3),(0,h-3.3)],'rot')
    for q in H:                                                                          # blanke Fase am Rand jeder Tasche
        z=np.r_[np.asarray(q),np.asarray(q)[:1]];p.add(tube(np.c_[z,np.full(len(z),h-.3)],.45,5,caps=None).xf(M,o),'gefraest')
    f([(mitte+1.4,h-3),(mitte+1.4,h+.4),(mitte+.4,h+1.2),(mitte-2.6,h+1.2)],'gefraest',48);f([(mitte-2.6,h+1.2),(mitte-3.4,h+.2),(0,h+.2)],'schwarz',48)
    if text:p.add(text_geo(text,FB,11.,.8,.3,0,True,seg=4).xf(M,o+V3([sg*(h+.1),0,0])-M@V3([0,0,0])),'gefraest')
@teil('motordeckel','bt_mdk_rot','beta',farbe=['#c1121b',.85,.24],farben={'bt_mdk_blau':['#1a4fd0',.85,.24]})
def _(B):
    """gefraeste und eloxierte Deckel fuer Kupplung (rechts) und Zuendung (links), Schrauben am Rand"""
    p=P();cnc_deckel(p,1,(-25.,437.),66.,99.,20.,8);cnc_deckel(p,-1,(55.,446.),68.,94.,26.,6,18.)
    for g,c,R,x in((1,(-25.,437.),61.5,112.8),(-1,(55.,446.),63.5,113.8)):
        for i in range(6):a=2*np.pi*(i+.5)/6;p+=bolt(5,typ='inbus',washer=False).xf(aim((g,0,0)),(g*x,c[0]+R*math.cos(a),c[1]+R*math.sin(a)))
    p.add(rev([(10.4,15),(10.4,20.6),(9.4,21.4),(0,21.4)],32).xf(aim((1,0,0)),(99.,-25.,408.)),'gefraest')                # Fassung der Oelschraube
    B.an('frame',p)
# Eintraege ohne eigenes Netz aus aelteren Dateien, die es jetzt als echtes Teil gibt
import teile_zub_lib as ZL_
for _k in [k.split('@')[0] for k,t in ZL_.TEILE.items() if t['k'].get('bau')=='bt' and t['mopeds']==['beta']]:
    if _k in EINTRAG and 'netz' not in EINTRAG[_k]:EINTRAG.pop(_k)
