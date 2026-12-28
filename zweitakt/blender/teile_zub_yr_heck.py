#!/usr/bin/env python3
"""Zubehoer Yamaha R125, Teil 4: Fussrasten, Kennzeichenhalter, Ruecklicht, Blinker, Sitze.
Die hinteren Blinker sitzen am Kennzeichenhalter: jeder Halter bringt die Marken anb_blinker_hl/hr__<id> mit, bike_visual.gd (_heckblinker_setzen) stellt die Blinker dorthin."""
from teile_zub_yr_lenk import *
from teile_zub_allg import schild_marken,schildtraeger,kennleuchte,pfeilblinker,blinker_an,gummi_rohr
from teile_zub_nx import _sst,raste_n
# ================================================================ Rasten
T0_=V3([-453,422.])
def y_platte(p,g,form,H,x0,x1,m,bev=1.4):
    """Platte in der Ebene y,z zwischen |x| = x0..x1; hinter y=-300 laeuft sie wie der Guss der Serie nach aussen"""
    a=form.buffer(6,quad_segs=6).buffer(-6,quad_segs=6).simplify(.25);a=a.difference(UU([PT(y,z).buffer(r,quad_segs=5) for r,y,z in H])) if H else a
    for hinten in(0,1):
        t=a.intersection(PG([(-900,0),(-300,0),(-300,900),(-900,900)]) if hinten else PG([(-300,0),(900,0),(900,900),(-300,900)]))
        for q in getattr(t,'geoms',[t]):
            if q.area<30:continue
            l=ext(rand_(q),x0,x1,bev,[ccw(V3(h.coords)[:-1]) for h in q.interiors if PG(h).area>12],k=2 if bev>1 else 1).xf(YZ);V=np.array(l.V,float);V[:,0]+=np.clip((-300-V[:,1])/150,0,1.1)*16 if hinten else 0
            if g<0:V[:,0]*=-1
            p.add(Geo(V,l.T) if g>0 else Geo(V,l.T).flip(),m)
def y_rasten(B,art):
    for s,g in(('l',-1),('r',1)):
        A1,A2=(V3([-218,371]),V3([-195.5,313.5])) if g>0 else (V3([-218,371.5]),V3([-196,315]));Q=V3([-289,351]);F=V3([-300,456.]);p=P();lin=lambda a,b,r:LS([tuple(a),tuple(b)]).buffer(r,quad_segs=8);n=V3([g,0,0.])
        f=[lin(A1,A2,14),lin(A2,Q,12 if art=='cnc' else 14),lin(A1,Q,12),lin(Q,F,10),lin(A1,F,9)]
        if g>0:f+=[lin(F,T0_,10),lin(Q,T0_,8.5),PT(*T0_).buffer(14)]
        H=[(3.4,Q[0]+u,Q[1]+v) for u,v in((-14,15),(0,20),(14,15))]+[(4.2,F[0]+4,F[1]-26)]+([(6.4,*T0_)] if g>0 else [])
        y_platte(p,g,UU(f),H,146.5,154.5 if art=='race' else 152.5,'kasten' if art=='cnc' else 'gefraest')
        for q in(A1,A2):p.add(rev([(0,134),(12.2,134),(12.8,135),(12.8,146.8),(0,146.8)],28).xf(aim(n),(0,*q)),'gefraest');p.add(rev([(4,0),(10,0),(10.6,.6),(10.6,2),(10,2.6),(4,2.6)],28).xf(aim(n),(g*(154.4 if art=='race' else 152.4),*q)),'rot');p+=bolt(8,typ='inbus',washer=False).xf(aim(n),(g*(157 if art=='race' else 155),*q))
        x1,h=(162.4,5.) if g>0 else (154.6 if art=='race' else 152.6,2.2 if art=='race' else 4.2)        # links dreht der Schalthebel (x 157..175) auf dem Bolzen, rechts sitzt das Bremspedal (x 134..162) dahinter
        p.add(ext(circle(27 if art=='cnc' else 21,48),0,h,1. if h>3 else .6,[circle(3.1,12,(21.5*math.cos(rad(60*i+30)),21.5*math.sin(rad(60*i+30)))) for i in range(6)] if art=='cnc' else [],k=2).xf(aim(n),(g*x1,*Q)),'rot')
        p.add(rev([(0,0),(12.6,0),(13.4,1),(13.4,6 if g<0 else 9),(12,8 if g<0 else 11),(0,8 if g<0 else 11)],32).xf(aim(n),(g*(169.6 if g<0 else 166.),*Q)),'gefraest');p+=raste_n(B,s,72.)
        f=UU([LS([(-270,428),(-368,470)]).buffer(17,quad_segs=8),LS([(-300,456),(-350,434)]).buffer(16,quad_segs=8)]).buffer(-3).buffer(3)      # Fersenschutz
        y_platte(p,g,f,[(6,-330,457),(6,-348,464),(6,-312,449)],156.6 if art=='race' else 154.6,159. if art=='race' else 156.6,'carbon' if art=='race' else 'gefraest',.6)
        for y,z in((-281,436),(-300,456)):p+=bolt(5,typ='inbus').xf(aim(n),(g*(159 if art=='race' else 156.6),y,z))
        if g>0:p+=kopie(B,'rastenplatte_serie',None,[((1,0,0),0.)],nur=('kasten','edelstahl','gummi'))                                      # Hauptbremszylinder, Leitung und Gummi am Topfhalter bleiben
        B.an('frame',p,'__'+s)
@teil('fussrasten','yr_fus_cnc',R_,farbe=['#c79a3c',.85,.27],aus=['rastenplatte_serie'])
def _(B):y_rasten(B,'cnc')
@teil('fussrasten','yr_fus_race',R_,farbe=['#1b1c1f',.7,.34],aus=['rastenplatte_serie'])
def _(B):y_rasten(B,'race')
@teil('fussrasten','yr_fus_grip',R_,farbe=['#c5c8cc',.9,.28])
def _(B):
    """breite Raste aus dem Vollen: Rahmen mit Fenstern, zwei Reihen grobe Zacken; das Gelenk der Serie bleibt"""
    for s,g in(('l',-1),('r',1)):
        p=kopie(B,'fussrasten__stock__'+s,None,[((-g,0,0),-195.5)]);o=ccw(fillet([(190,-10),(204,-15.5),(262,-15.5),(270,-8),(270,8),(262,15.5),(204,15.5),(190,10)],[2,6,5,4,4,5,6,2],20,True));H=[ccw(fillet([(x,-7.5),(x+15,-7.5),(x+15,7.5),(x,7.5)],3,16,True)) for x in(208,228,248)]
        q=P((ext(o,-6,4.5,1.4,H,k=2),'rot',None))
        for x in np.arange(205,268,7.6):
            for y in(-11.4,11.4):q.add(rev([(0,0),(3.6,0),(2.6,2.6),(.8,5.),(0,5.)][1:],6).xf(t=(x,y,4.3)),'rot')
        for x in(225.5,245.5):q.add(rev([(3.2,0),(2.4,2.6),(.8,4.6),(0,4.6)],6).xf(t=(x,0,4.3)),'rot')
        q=q.xf(rotm((0,1,0),-1.5),(0,-289,350.));p+=q if g>0 else q.mir();B.an('frame',p,'__'+s)
# ================================================================ Kennzeichenhalter
AO=V3([0,-740,840.]);AL_=unit(V3([0,-.9496,.3134]));AM=np.stack([V3([1.,0,0]),AL_,np.cross(V3([1.,0,0]),AL_)],1)      # Flaeche unter dem Heck: x, nach hinten, nach unten
KO=V3([0,-868,782.]);KW=30.
def y_fuss(p,b=58.,l=88.,m='kasten'):
    p.add(ext(rrect(b,l,8),-1.,3.,1.,k=1).xf(AM,AO),m)
    for x in(-1,1):
        for y in(-1,1):p+=bolt(5,typ='inbus').xf(AM,AO+AM@V3([x*(b/2-9),y*(l/2-10),3.]))
def y_ohren(B,p,y,z,x=44.,h=20.,m='kasten',mitte=True):
    """Quertraeger fuer die Blinker mit zwei Augen; setzt die Marken"""
    p.add(ext(rrect(2*x,h,6),-1.6,1.6,.7,[circle(5,16,(q,0)) for q in(-x*.45,x*.45)],k=1).xf(np.stack([V3([1.,0,0]),V3([0,.3134,.9496]),np.cross(V3([1.,0,0]),V3([0,.3134,.9496]))],1),(0,y,z)),m)
    for q,g in(('l',-1),('r',1)):p.add(rev([(0,-7),(9,-7),(9.6,-6.4),(9.6,-.6),(9,0),(0,0)],26).xf(aim((g,0,0)),(g*x,y,z)),m);B.mk('anb_blinker_h'+q,'frame',(g*(x+36.),y,z),(g*1.,-.27,0))
def y_schild(B,p,o=KO,w=KW,b=112,h=138,m='kasten',licht=62):
    M=schild_marken(B,o,w,tiefer=35.);p+=schildtraeger(b,h,m=m).xf(M,o+M@V3([0,3.5,0]));k=h/2+9
    if licht:kennleuchte(p,M,o+M@V3([0,-12,k]),licht);p.add(band([o+M@V3([0,5,h/2-6]),o+M@V3([0,5,k-9]),o+M@V3([0,-7,k+1])],20,2,(1,0,0),4),m)
    p.add(rev([(0,0),(12.6,0),(13.4,.8),(13.4,3.),(12.4,3.8),(0,4.2)],32).xf(aim(-M[:,1]),o+M@V3([0,3.4,-h/2-10])),'licht_hinten');p.add(ext(rrect(20,30,4),0,2.4,.5,k=1).xf(np.stack([M[:,0],M[:,2],-M[:,1]],1),o+M@V3([0,5.8,-h/2-2])),m);return M
@teil('kennzeichen','yr_ken_kurz',R_)
def _(B):
    """gekantetes Blech: unter dem Heck angeschraubt, ein Knick, unten das Tragblech"""
    p=P();y_fuss(p);M=y_schild(B,p);u=KO+M@V3([0,6.2,58]);p.add(band([AO+AM@V3([0,-20,4.4]),AO+AM@V3([0,62,4.4]),u,KO+M@V3([0,6.2,6])],40,3.,(1,0,0),14),'kasten')
    for z in(18,44):
        for x in(-11,11):p+=bolt(5,typ='inbus').xf(aim(M[:,1]),KO+M@V3([x,7.6,z]))
    y_ohren(B,p,-806,844.,51);B.an('frame',p)
@teil('kennzeichen','yr_ken_stahl',R_)
def _(B):
    """zwei Stahlrohre in einem Bogen, Querstrebe, Knotenbleche; die Kabel laufen in den Rohren"""
    p=P();y_fuss(p,62,88);o=V3([0,-884,772.]);M=y_schild(B,p,o,32.)
    for g in(1,-1):
        c=[AO+AM@V3([g*21,-30,9]),AO+AM@V3([g*21,58,9]),V3([g*21,-850,838]),o+M@V3([g*21,11,40]),o+M@V3([g*21,11,-20])];p.add(tube(c,6.4,14,fil=26),'kasten')
        p.add(ext(ccw(fillet([(-772,844),(-826,850),(-832,832),(-790,828)],3,14,True)),-1.3,1.3,.5,k=1).xf(YZ,(g*21,0,0)),'kasten')
        for z in(30,-12):p.add(ext(rrect(17,14,3),0,8,1,k=1).xf(aim(M[:,1],(0,0,1)),o+M@V3([g*21,5,z])),'kasten')
    p.add(tube([o+M@V3([-21,11,12]),o+M@V3([21,11,12])],5,12),'kasten');y_ohren(B,p,-818,840.,46);B.an('frame',p)
@teil('kennzeichen','yr_ken_alu',R_,farbe=['#c5c8cc',.9,.28])
def _(B):
    """verstellbarer Halter aus gefraestem Alu: zwei Arme mit Gelenk und Skala (Vorbild: einstellbarer Halter von LighTech)"""
    p=P();y_fuss(p,64,84);o=V3([0,-878,776.]);M=y_schild(B,p,o,32.,licht=70);J=V3([0,-812,832.]);K=o+M@V3([0,20,34]);A=AO+AM@V3([0,6,13]);n=V3([1.,0,0])
    p.add(ext(rrect(48,20,3),-3,14,1.4,k=2).xf(AM,AO+AM@V3([0,6,2])),'rot');p.add(ext(rrect(36,28,4),-8,7,1.4,k=2).xf(aim(M[:,1],(0,0,1)),o+M@V3([0,13,34])),'rot')
    for g in(1,-1):
        for a,b,x in((A,J,g*19.),(J,K,g*13.)):
            d=unit(b-a);m=(a+b)/2;p.add(ext(rand_(LS([tuple(a[1:]),tuple(b[1:])]).buffer(9.5,quad_segs=8)),x-2.5,x+2.5,1.,[circle(3.4,14,tuple((m+d*k)[1:])) for k in(-11,3)],k=2).xf(YZ),'rot')
        for q,R in((J,12.5),(K,10.)):p.add(rev([(4,0),(R,0),(R+.6,.6),(R+.6,3),(R,3.6),(4,3.6)],32).xf(aim(n*g),q+n*g*21.6),'kasten');p+=bolt(6,typ='inbus',washer=False).xf(aim(n*g),q+n*g*25)
        for i in range(-3,4):w=rad(i*14+90);p.add(ext(rrect(.7,2.4,.2),0,.3,.05,k=1).xf(aim(n*g,(0,math.cos(w),math.sin(w))),J+V3([g*25.2,10*math.cos(w),10*math.sin(w)])),'dekorw')
    for q in(J,K,A):p.add(tube([q-n*24,q+n*24],5,16),'schraube')
    y_ohren(B,p,-790,838.,46,16);B.an('frame',p)
@teil('kennzeichen','yr_ken_tidy',R_)
def _(B):
    """ganz kurz: schmales Gehaeuse direkt unter dem Heck, Schild haengt daran, Leuchte im Gehaeuse"""
    p=P();o=V3([0,-854,779.]);y_fuss(p,60,90);M=y_schild(B,p,o,24.,116,132,licht=0);s=ccw(fillet([(-716,828),(-806,858),(-838,850),(-840,838),(-822,812),(-808,812),(-776,826)],[4,5,6,4,5,5,14],18,True))
    for g in(1,-1):p.add(ext(s,24,27.6,1.,k=1).xf(YZ) if g>0 else ext(s,24,27.6,1.,k=1).xf(YZ).xf(S=(-1,1,1)),'kasten')
    p.add(band([(0,-716,829.5),(0,-804,859),(0,-837,850.5),(0,-838.6,840)],52,2.4,(1,0,0),6),'kasten');p.add(ext(rrect(56,34,4),-3,3,1,k=1).xf(aim(M[:,1],(0,0,1)),o+M@V3([0,9,44])),'kasten');q=P((ext(rrect(44,13,4),-5,3,1.4,k=1),'schwarz',None));q.add(ext(rrect(36,7,2.4),-6.2,-4.8,.4,k=1),'glas');p+=q.xf(None,(0,-834,836))
    for x in(-18,18):p+=bolt(5,typ='inbus').xf(aim(M[:,1]),o+M@V3([x,12,44]))
    y_ohren(B,p,-790,843.,60,14);B.an('frame',p)
@teil('kennzeichen','er_ken_schnell',R_,bau='yr',farbe=['#c01818',.8,.28])
def _(B):
    """Schnellwechsler: Grundplatte mit Schiene, zwei Raendelschrauben, das Schild geht mit einem Griff ab"""
    p=P();y_fuss(p);M=y_schild(B,p,KO,KW,104,118);p.add(band([AO+AM@V3([0,-20,4.4]),AO+AM@V3([0,62,4.4]),KO+M@V3([0,6.2,50]),KO+M@V3([0,6.2,0])],34,3.,(1,0,0),14),'kasten');p.add(ext(rrect(96,16,3),0,5,1,k=1).xf(aim(M[:,1],(0,0,1)),KO+M@V3([0,6,28])),'gefraest')
    for x in(-36,36):
        w=np.arange(36)*TAU/36;r=8.6+.5*(np.arange(36)%2);c=KO+M@V3([x,11,28]);p.add(ext(np.stack([r*np.cos(w),r*np.sin(w)],1),0,10,1.2,k=1).xf(aim(M[:,1]),c),'rot');p.add(rev([(0,10),(3,10),(3,13),(2.4,14),(0,14)],14).xf(aim(M[:,1]),c),'stahl')
    y_ohren(B,p,-806,844.,51);B.an('frame',p)
# ================================================================ Ruecklicht
@teil('ruecklicht','yr_rue_dunkel',R_,farbe=['#0b0b0d',0.,.08,.62])
def _(B):
    """Rauchglas ueber dem ganzen Licht, die Blinker leuchten aussen im selben Glas"""
    q='ruecklicht__stock';A=np.concatenate([d['V'][np.unique(d['T'])] for d in B.M[q].surf if d['mat']=='licht_hinten']);b=float(A[:,0].max())*.62;p=P()
    for g in(1,-1):p+=kopie(B,q,{'licht_hinten':'blinker'},[((g*1.,0,0),b)],nur=('licht_hinten',))
    p+=kopie(B,q,None,[((1.,0,0),-b),((-1.,0,0),-b)],nur=('licht_hinten',));p+=kopie(B,q,{'licht_hinten':None});p+=kopie(B,q,{'licht_hinten':'plexi'},nur=('licht_hinten',),dick=.4);B.an('frame',p)
@teil('ruecklicht','yr_rue_regen',R_,mit=['ruecklicht__stock'])
def _(B):
    """Regenlicht: flache rote LED-Leiste unter dem Ruecklicht, auf einem Blechwinkel am Heckboden"""
    c=V3([0,-834,868.]);M=np.stack([V3([1.,0,0]),V3([0,.20,.98]),np.cross(V3([1.,0,0]),V3([0,.20,.98]))],1);p=P((ext(rrect(76,19,5),-13,3,2.,k=2).xf(M,c),'kasten',None));p.add(ext(rrect(70,13,3),2.6,4.6,1.,k=1).xf(M,c),'licht_hinten')
    for i in range(8):p.add(rev([(0,4.5),(3.2,4.5),(2.6,5.8),(0,6.3)],14).xf(M,c+M@V3([(i-3.5)*8.6,0,0])),'licht_hinten')
    p.add(band([c+M@V3([0,5,-13]),V3([0,-812,868.]),V3([0,-796,859.]),V3([0,-778,854.])],30,2.4,(1,0,0),6),'kasten');B.an('frame',p)
# ================================================================ Blinker: gebaut an den Plaetzen der Serie, hinten stellt sie das Spiel zum Halter
def y_vorn(B):return [float(strahl(dreiecke(B,['seiten_serie','nase_serie','frame']),(400,y,562),(-1,0,0))[0]) for y in(400,)][0]
def y_paar(B,f):
    """f(vorn) -> P: Fuss bei 0, zeigt nach +x, leuchtet nach +y"""
    x=y_vorn(B)
    for q,g in(('l',-1),('r',1)):
        for n,o,v,a in(('__v'+q,(x-1.5,400,562),1,.27),('__h'+q,(76.,-946,774),-1,-.10)):
            X=unit(V3([1.,a,0]));Y=V3([0,v,0.]);Y=unit(Y-X*(X@Y));Z=np.cross(X,Y);p=f(v>0)
            if Z[2]<0:p=p.xf(S=(1,1,-1));Z=-Z;R=np.stack([X,Y,np.cross(X,Y)],1)
            else:R=np.stack([X,Y,Z],1)
            p=p.xf(R,o);B.an('frame',p if g>0 else p.mir(),n)
def bl_fuss(r=5.,l=16.):p=P((rev([(0,-4),(9.4,-4),(10.,-3),(10.,.6),(8,3),(r,4.4),(r,l),(0,l)],24).xf(AX),'gummi',None));return p
def bl_dot(vorn):
    p=bl_fuss(4.4,13);p.add(tube([(11,0,0),(20,0,0)],[4.2,6.4],16),'kasten');K=aim((0,1.,0));p.add(rev(fillet([(0,-12),(6,-12),(9.6,-8),(9.6,3),(8.4,3.6),(0,3.6)],[0,2,2,.6,.4,0],14),32).xf(K,(25,0,0)),'kasten');p.add(rev([(0,3.4),(8.2,3.4),(8.,5.),(5.6,6.6),(0,7.4)],28).xf(K,(25,0,0)),'blinker');return p
def bl_patrone(vorn):
    p=bl_fuss(5.2,24);K=aim((0,1.,0));p.add(rev(fillet([(0,-30),(5,-29),(11,-20),(13,-8),(13,4),(12,5),(0,5)],[0,3,6,6,.8,.4,0],14),36).xf(K,(34,0,0)),'kasten');p.add(rev([(0,4.8),(11.6,4.8),(11.2,7.6),(8,10.4),(3.6,11.8),(0,12)],32).xf(K,(34,0,0)),'blinker');return p
def bl_pfeil(L,h):return lambda vorn:pfeilblinker(L,h).re(schwarz='kasten')
@teil('blinker','yr_bli_jet',R_)
def _(B):y_paar(B,bl_pfeil(66.,17.))
@teil('blinker','er_bli_mini',R_,bau='yr')
def _(B):y_paar(B,bl_pfeil(46.,13.))
@teil('blinker','yr_bli_dot',R_)
def _(B):y_paar(B,bl_dot)
@teil('blinker','bli_mini',R_,bau='yr')
def _(B):y_paar(B,bl_patrone)
@teil('blinker','yr_bli_rauch',R_)
def _(B):
    for q in('vl','vr','hl','hr'):B.an('frame',kopie(B,'blinker__stock__'+q,{'glas':'scheibe','alu':'bruenier','gefraest':'bruenier'}),'__'+q)
# ================================================================ Sitze
def y_hoecker(m):
    """Deckel statt Soziussitz: vorn die Rueckenlehne, oben flach nach hinten auslaufend; die Unterkante folgt dem Rand der Serie"""
    def f(B):
        D=dreiecke(B,['sitzbank__stock'],('sitz',));D2=dreiecke(B,['sitzbank__stock','heck_serie','frame'],('sitz','lack','plastik'));Y=np.r_[np.linspace(-546,-600,10),np.linspace(-612,-832,20)];R=[]
        def weite(y):
            y=min(max(y,-822),-590);x=[q for q in np.arange(0,112,1.5) if strahl(D,(q,y,1300),(0,0,-1)) is not None];return max(x) if x else 40.
        W=np.array([weite(y) for y in Y]);W=np.convolve(np.r_[W[:1]*np.ones(3),W,W[-1:]*np.ones(3)],np.ones(7)/7,'valid')
        for y,w in zip(Y,W):
            oben=np.interp(-y,[546,556,572,594,620,700,780,832],[884,940,984,1003,1007,1000,989,981]);b=w+1.5+2.5*(y>-590);z0=strahl(D2,(b+1.,y,1300),(0,0,-1));zr=float(np.clip(z0[2] if z0 is not None else 940,850,952))-6;zr=zr if y<-575 else min(zr,np.interp(-y,[546,575],[852,900]));t=np.linspace(-1,1,33);x=np.sin(t*math.pi/2)*b;u=np.abs(x/b);k=(1-u**3.2)**.55
            R.append(np.c_[x,np.full(33,y),zr+(oben-zr)*k])
        R=np.stack(R);Rz=R[:,:,2].copy()
        for i in range(1,len(R)-1):Rz[i]=(R[i-1,:,2]+2*R[i,:,2]+R[i+1,:,2])/4
        R[:,:,2]=Rz;vorn=R[0].copy();vorn[:,2]=np.minimum(vorn[:,2],850);hint=R[-1].copy();hint[:,1]-=3;hint[:,2]=R[-1][:,2].min()-4;g=grid(np.concatenate([vorn[None],R,hint[None]]));n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if n[:,2].sum()>0 else g.flip();p=P((g,m,None))
        q=R[4];q=q[(np.abs(q[:,0])<62)];p.add(ext(ccw(fillet([(-52,-20),(52,-20),(46,18),(-46,18)],[8,8,10,10],16,True)),-2,5.,2.,k=2).xf(aim(unit(V3([0,.62,.30])),(0,0,1)),V3([0,-566,958.])),'sitz')       # kleines Polster an der Lehne
        B.an('frame',p)
    return f
teil('sitzbank','yr_sit_hoecker',R_)(y_hoecker('lack'))
teil('sitzbank','yr_sit_hoecker2',R_)(y_hoecker('carbon'))
def y_naht(B,D,pts,r=1.1,h=.6):
    """Naht als Reihe kurzer Stiche auf der Flaeche"""
    c=spline(V3([[x,y,0] for x,y in pts]),int(sum(math.dist(a,b) for a,b in zip(pts[:-1],pts[1:]))/7));p=P();Z=[strahl(D,(x,y,1300),(0,0,-1)) for x,y,_ in c]
    for i in range(0,len(c)-1):
        a,b=Z[i],Z[i+1]
        if a is None or b is None or np.linalg.norm(b-a)>14:continue
        p.add(tube([a+(b-a)*.12+[0,0,h],a+(b-a)*.80+[0,0,h]],r,5),'rot')
    return p
SX=[(-66,-500),(-70,-440),(-62,-360),(-52,-300),(-46,-236)]
def y_bezug(B,mitte,dick,xf=None):
    t=lambda C,m:np.where((np.abs(C[:,0])<np.interp(-C[:,1],[230,300,360,440,500,560,800],[46,52,62,70,66,70,58])),mitte,'sitz').astype(object)
    p=kopie(B,'frame',None,nur=('sitz',),dick=dick,teilen=t,xf=xf);p+=kopie(B,'sitzbank__stock',None,nur=('sitz',),teilen=t,xf=(lambda V:xf(V)) if xf else None);p+=kopie(B,'sitzbank__stock',{'sitz':None});return p
@teil('sitzbank','yr_sit_grip',R_,farbe=['#1f3fd0',0.,.6])
def _(B):
    """rauer Bezug in der Mitte, glatte Wangen, farbige Naht dazwischen (Vorbild: Bezug fuer 2023+ von Tappezzeria Italia)"""
    p=y_bezug(B,'gummi',1.2);D=dreiecke(B,['frame'],('sitz',))
    for g in(1,-1):p+=y_naht(B,D,[(x*g,y) for x,y in SX],h=1.8)
    for y in(-470,-420,-370,-320):p+=y_naht(B,D,[(-44,y),(0,y+9),(44,y)],.8,1.6)
    B.an('frame',p)
@teil('sitzbank','yr_sit_komfort',R_,farbe=['#8a8d92',0.,.6])
def _(B):
    """mehr Schaum: das Polster steht in der Mitte 15 mm hoeher, zwei Quernaehte"""
    def h(V):x,y=V[:,0],V[:,1];return 15*np.clip(1-(np.abs(x)/88)**2.4,0,1)*_sst(222,262,-y)*(1-_sst(476,512,-y))+9*np.clip(1-(np.abs(x)/90)**3,0,1)*_sst(585,620,-y)*(1-_sst(790,826,-y))
    f=lambda V:V+V3([0,0,1.])*h(V)[:,None];p=y_bezug(B,'sitz',1.,f);D=np.concatenate([g.V[g.T] for g,m,_ in p.it if m=='sitz'])
    for g in(1,-1):p+=y_naht(B,D,[(x*g*.9,y) for x,y in SX])
    for y in(-450,-385,-320):p+=y_naht(B,D,[(-52,y),(0,y+8),(52,y)],.8)
    B.an('frame',p)
