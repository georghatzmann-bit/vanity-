#!/usr/bin/env python3
"""Zubehoer Yamaha R125, Teil 2: Zylinder, Kettenraeder, Raeder, Gabel, Federbeine, Bremsen, Kuehlung, Motorschutz, Kotfluegel"""
from teile_zub_yr import *
import hashlib,moped_r125_rad as RD,moped_r125_cockpit as CP,moped_r125_mass as MA
from teile_zub_rad import *
from teile_zub_allg import dreiecke,strahl,kopie,aussen
import moped_r125_technik as TY                                                            # nach den Sternen: ein gleicher Name dort waere sonst staerker
from shapely.geometry import Point as PT,LineString as LS,Polygon as PG
from shapely.ops import unary_union as UU
def rand_(g):return ccw(V3(g.exterior.coords)[:-1])
BLAU_=['#1f1b9c',.45,.28];GOLD_=['#c79a3c',.85,.27];ROT_=['#b01216',.75,.28];LILA_=['#5b2a86',.2,.34]
# ================================================================ Zylinder: gleiche Bauhoehe und gleiche Anschluesse wie Serie
def y_zyl(st):
    p=P();g=lambda b,t,z0,z1,r,m,bev=1.6,k=1,dy=0,dx=0:p.add(ext(rrect(b,t,r),z0,z1,bev,k=k).xf(TY.ZM,TY.ZC+TY.ZM@V3([dx,dy,0])),m)
    ko={'155':'gabelalu','183':'gefraest','195':'gefraest'}[st];kf={'155':'bruenier','183':'gabelalu','195':'bruenier'}[st];de={'155':'kasten','183':'rot','195':'rot'}[st];w={'155':0,'183':4,'195':7}[st]
    g(112,94,-6,86,16,ko);g(127+w,108,-4,3.4,14,'gefraest');n={'155':6,'183':8,'195':4}[st];h=3. if st!='195' else 6.
    for i in range(n):z=9+i*(68/(n-1));g(121+w,103+w,z,z+h,15,ko,.9)
    g(134+w*.4,113,83.4,86.6,12,'messing',.6);g(132+w*.4,112,86.6,98,12,kf,2.);g(122,106,97,150,14,kf,3.,k=2);g(131,114,147,154,12,kf,2.);g(114,100,153,182,20,de,9.,k=3)
    for i in range(-2,3):
        if st!='155':g(70,2.8,181.4,183.4,1.1,'gefraest',.6,dy=i*9.)
    for x in(-1,1):
        p.add(ext(rrect(40,40,10),0,7,2,k=1).xf(aim((x,0,0),tuple(TY.ZD)),TY.ZC+TY.ZM@V3([x*60,0,122])),kf)
        for y in(-1,1):p+=bolt(6,10,6,washer=False).xf(aim((x,0,0)),TY.ZC+TY.ZM@V3([x*67,y*15,122+y*10]));p+=bolt(6,10,5,typ='inbus' if st!='155' else 'hex').xf(TY.ZM,TY.ZC+TY.ZM@V3([x*44,y*50,154]))
    p.add(rev(fillet([(0,-20),(24,-20),(25,-18),(25,8),(23,10),(0,10)],1.6,40),22).xf(aim(unit((0,-1,.3))),TY.ZC+TY.ZM@V3([0,-56,124])),kf);return p
for s_,f_ in(('155',None),('183',['#b01216',.55,.32]),('195',['#c08a24',.85,.28])):
    @teil('zylinder','yr_zyl_'+s_,R_,**({'farbe':f_} if f_ else {}))
    def _(B,s=s_):B.an('frame',y_zyl(s))
# ================================================================ Kette und Kettenrad: Glieder neu abgelaengt fuer jede Zaehnezahl
def y_kette(z):
    """Kette der Serie auf einem anderen Kettenrad; die Glieder werden so verschoben, dass sie am Ritzel in den Zaehnen liegen wie ab Werk"""
    from scipy.spatial import cKDTree
    o=RD.RI['o'][1:];alt=RD.kettenbahn();nah=lambda c:c[np.linalg.norm(c-o,axis=1)<RD.RI['r']+1.];K=cKDTree(nah(alt));a,f=dict(RD.KR),RD.kettenbahn;RD.KR.update(z=z,r=RD.KT/2/math.sin(math.pi/z))
    try:
        c=f()
        if z<47:
            o_=(c[:,1]>o[1]+15)&(c[:,0]<-80)&(c[:,0]>-420);c=c.copy();c[o_,1]+=2.6*np.sin((c[o_,0]+80)/-340*math.pi)**2      # flacher Lauf: das obere Trum liegt auf der Gleitschiene der Schwinge auf statt darin
        b=min((float(K.query(nah(q))[0].mean()),t) for t in np.linspace(0,1,41)[:-1] for q in[c+(np.roll(c,-1,0)-c)*t])[1];c=c+(np.roll(c,-1,0)-c)*b;RD.kettenbahn=lambda:c;return RD.kette('%d %s'%(z,hashlib.md5(np.round(c,2).tobytes()).hexdigest()[:10]))      # kette() ist gemerkt: die Bahn gehoert in den Schluessel
    finally:RD.KR.update(a);RD.kettenbahn=f
def y_krad(z,m,st):
    """Kettenrad 428 auf dem Sechsloch-Flansch der Serie: st = stahl (runde Taschen) | zwei (Stahlkranz, bunter Alustern) | voll"""
    r=RD.KT/2/math.sin(math.pi/z);o=[];k=52./z
    for i in range(z):
        a=TAU*(i+.5)/z
        for da,q in((-.039*k,r-3.8),(-.008*k,r+4.2),(.008*k,r+4.2),(.039*k,r-3.8)):o.append((q*math.cos(a+da),q*math.sin(a+da)))
    kl=[RD._fenster(51,60,30+i*60,22,24,4.2) for i in range(6)];p=P();fe=RD._fenster
    if st=='zwei':
        p.add(ext(V3(o),-2.6,2.6,0,[circle(r-15.,72)]),'kette');H=[]
        for i in range(6):
            for s in(-1,1):H.append(fe(70.,r-19.,30+i*60+s*12.5,9,15,2.6))
            H.append(circle(4.2,14,RD._pk(r-20.,i*60)))
        p.add(ext(circle(r-10.5,96),-3.3,2.6,.6,[circle(39,40)]+H+kl,k=1),'rot')
        for i in range(12):p.add(rev([(0,-4.4),(2.6,-4.4),(3.2,-3.6),(3.2,3.6),(2.6,4.4),(0,4.4)],12).xf(t=(*RD._pk(r-13.,i*30+15),0)),'edelstahl')
    elif st=='stahl':p.add(ext(V3(o),-2.6,2.6,.0,[circle(39,40)]+[circle(9.4,22,RD._pk(80.,15+i*30)) for i in range(12)]+kl),m)
    else:p.add(ext(V3(o),-2.6,2.6,.0,[circle(39,40)]+[circle(5.,14,RD._pk(74.5,30+i*60+s*11)) for i in range(6) for s in(-1,1)]+kl),m)
    p.add(ext(circle(66.5,52),2.5,4.9,.5,[circle(40.5,40)]+kl,k=1,bot=False).xf(np.diag([1.,-1.,-1.])),'grauguss')
    for i in range(6):p.add(rev([(0,0),(8,0),(8.2,1.),(6.6,1.4),(6.2,3.8),(4.6,5.4),(0,6.2)],14).xf(aim((0,0,-1)),(*RD._pk(55.5,i*60),-4.8)),'schraube')
    return p
for i_,z_,m_,s_,f_ in(('50',50,'kette','stahl',None),('48',48,'rot','zwei',['#1b1c1f',.7,.34]),('52a',52,'rot','zwei',GOLD_),('44',44,'bruenier','voll',None)):
    @teil('kettenrad','yr_kra_'+i_,R_,aus=['kette__'],**({'farbe':f_} if f_ else {}))
    def _(B,z=z_,m=m_,s=s_):B.an('wheel_r',y_krad(z,m,s).xf(AX,RD.AR+[RD.KR['x'],0,0]));B.an('swingarm',y_kette(z),'__kette')
ohne_netz('kette','yr_ket_verst',R_,wie='stock',kette=[['#c3c6ca',1.,.24],['#6a6c70',.9,.34]])
ohne_netz('kette','yr_ket_gold',R_,wie='stock',kette=[['#f0b428',1.,.16],['#26272a',.8,.35]])
# ================================================================ Raeder
FV,FH=37.1,49.1
def bogenfolie(prof,a0,a1,n=20,h=.3):
    """duenne Folie auf einer Drehflaeche (Profil r,z), Winkel a0..a1"""
    q=V3(prof,float);d=np.gradient(q,axis=0);nn=np.stack([-d[:,1],d[:,0]],1);nn/=np.linalg.norm(nn,axis=1)[:,None];nn=nn if nn[:,1].sum()>0 else -nn;L=np.concatenate([q[:1],q+nn*h,q[-1:]]);a=np.radians(np.linspace(a0,a1,n))
    g=grid(np.stack([np.stack([L[:,0]*math.cos(t),L[:,0]*math.sin(t),L[:,1]],1) for t in a]));w=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);return g if w[:,2].sum()>0 else g.flip()
def y_folie(B,n,luecke):
    for s,o,f,na in(('v',RD.AF,38.5,'wheel_f'),('h',RD.AR,50.5,'wheel_r')):
        p=P();pr=[(221.6,f+4.9),(222.8,f+5.5),(226.8,f+6.),(228.6,f+5.4)]
        for g in(1,-1):
            for i in range(n):p.add(bogenfolie(pr,360/n*i+luecke/2,360/n*(i+1)-luecke/2,max(4,int(60/n)+2)).xf(M_s(g)),'rot')
        B.an(na,ans_rad(p,o),'__'+s)
@teil('felgen','yr_fel_streifen',R_,farbe=['#e8e8e4',0.,.3],mit=['felgen__stock__v','felgen__stock__h'])
def _(B):y_folie(B,6,3.)
@teil('felgen','ni_fel_reflex',R_,bau='yr',farbe=['#f2f2ee',0.,.18],mit=['felgen__stock__v','felgen__stock__h'])
def _(B):y_folie(B,12,8.)
@teil('felgen','yr_fel_ventil',R_,farbe=ROT_,mit=['felgen__stock__v','felgen__stock__h'])
def _(B):
    """gefraeste Ventilkappen, sechseckig mit Rille"""
    for s,o,na in(('v',RD.AF,'wheel_f'),('h',RD.AR,'wheel_r')):
        a=rad(RD.RAD[s]['ventil']);M=aim((-math.cos(a),-math.sin(a),0),(0,0,1));q=(196*math.cos(a),196*math.sin(a),0);p=P((rev([(3.9,21.6),(5.6,21.6),(6,22.2),(6,24.4),(5.2,25),(5.2,26),(6,26.6),(6,33),(5,36.6),(3,37.6),(0,37.8)],18).xf(M,q),'rot',None));p.add(ext(circle(6.6,6),27.4,32.,.8,k=1).xf(M,q),'rot');B.an(na,ans_rad(p,o),'__'+s)
def y_rad(B,m):
    """Schmiederad: sechs Paare schmaler Speichen, Nabe und Scheibenaufnahme an den Punkten der Serie, Horn blank gedreht"""
    for s,o,f,na in(('v',RD.AF,FV,'wheel_f'),('h',RD.AR,FH,'wheel_r')):
        w0=RD.RAD[s]['w0'];p=P((felgenbett(f,229.8),m,None))
        def arm(i):
            d=rad(5.5 if i%2==0 else -5.5);q=[(30,-7),(60,-7),(120,-5.2),(196,-5.6),(222,-13),(222,13),(196,5.6),(120,5.2),(60,7),(30,7)];return [(x*math.cos(d)-y*math.sin(d),x*math.sin(d)+y*math.cos(d)) for x,y in q]
        A,F=speichen(12,46,198,0,0,arm,rk=5.,nabe=40.,ring=206.,innen=22.);H=(lambda r:np.interp(r,[0,40,70,120,180,200,214],[22,22,19,13.5,11.5,18,FV-3])) if s=='v' else (lambda r:np.interp(r,[0,40,70,120,180,200,214],[28,28,24,17,14,26,FH-3]))
        q=P((guss(A,F,H,2.6,(34.,34.),14.),m,None));p+=q.xf(rotm((0,0,1),w0-15.));p+=ventil(w0+30.,200.)
        for g in(1,-1):p.add(rev([(216.8,f+5.6),(218.7,f+7.05),(225.7,f+7.75),(228.1,f+7.2)],72).flip().xf(M_s(g)),'gefraest')
        B.an(na,ans_rad(p,o),'__'+s)
@teil('felgen','yr_fel_schmiede',R_,farbe=['#1c22b4',.55,.26],farben=dict(yr_fel_schmiede_gold=['#c79a3c',.85,.27]))
def _(B):y_rad(B,'rot')
# ================================================================ Schutz fuer die obere Gabelbruecke
@teil('gabel','yr_gab_bruecke',R_,mit=['gabel__stock__o','gabel__stock__u'])
def _(B):
    """dickes Harzkissen in Carbon auf der Bruecke, ausgespart um Rohre, Mutter, Schloss und Schrauben (Vorbild: Yoke Protector von Puig)"""
    HX,f0=CP.HX,CP.RV;A=lambda x,y,r:PT(x,y).buffer(r,quad_segs=12);T=[A(0,0,20),A(0,f0+24,21)]
    for s in(1,-1):T+=[A(s*HX,f0,31.),PG([(0,f0+20),(s*46,f0+25),(s*78,f0+25),(s*78,f0-22),(s*40,f0-29),(s*14,-12),(0,-12)])]
    o=UU(T).buffer(-5).buffer(8,quad_segs=5).buffer(-6);o=o.difference(UU([A(0,0,20.5),A(0,f0+24,23.6)]+[A(s*HX,f0,28.) for s in(1,-1)]+[A(s*54,f0+20,8.6) for s in(1,-1)])).buffer(-1.5).buffer(1.5,quad_segs=5);G=list(o.geoms) if hasattr(o,'geoms') else [o];p=P()
    for g in G:
        if g.area<60:continue
        p.add(ext(rand_(g.simplify(.2)),.15,2.3,.9,[ccw(V3(h.coords)[:-1]) for h in g.interiors],k=2),'carbon')
    for s in(1,-1):p.add(ext(rrect(20,3.2,1.4),2.2,2.7,.2,k=1).xf(rotm((0,0,1),-18*s),(s*52,f0-10,0)),'rot')
    B.an('steer',p.xf(CP.FR,CP.BR))
# ================================================================ Federbeine
def y_fb(B,ob,fa,fm,beh=None,**k):federbein(B,'frame','swingarm',None,None,None,dict(unten=52.,rk=17.,kopf=58.,gew=74.),ob,fa,fm,behaelter=beh,augen=(13.,14.4),**k)
@teil('daempfer','yr_dae_sport',R_,farbe=ROT_)
def _(B):y_fb(B,'schwarz','gefraest','rot',n=6.,draht=8.2,Rf=25.)
@teil('daempfer','yr_dae_gas',R_,farbe=GOLD_)
def _(B):y_fb(B,'gefraest','rot','schwarz',n=7.,draht=7.6,Rf=25.)
@teil('daempfer','yr_dae_renn',R_,farbe=GOLD_)
def _(B):y_fb(B,'gefraest','rot','dekorw',(74.,(-46.,8.,-4.),17.),n=6.5,draht=8.2,Rf=25.)
@teil('daempfer','yr_dae_feder',R_,farbe=LILA_)
def _(B):
    """Serienbein mit neuer Feder: unten enge Windungen, oben weite"""
    ko,ku,kf=[B.M['daempfer__stock'+q] for q in('','__u','__f')];n=B.pre;B.an('frame',kopie(B,'daempfer__stock'),o=ko.o,R=ko.R);B.unter(n,kopie(B,'daempfer__stock__u'),n+'__u',ku.o,ku.R)
    d=unit(ku.o-ko.o);a,b=kf.o,ku.o-d*57.5;L=float(np.linalg.norm(b-a));Q=aim(d,(1,0,0));t=np.linspace(0,1,150);w=t*TAU*8.6;h=np.interp(t,[0,.10,.62,.92,1.],[3.6,9,L*.80,L-6,L-3.4]);q=np.stack([26.5*np.cos(w),26.5*np.sin(w),h],1)@Q.T+a;B.unter(n,P((tube(q,3.6,8),'rot',None)),n+'__f',kf.o,kf.R)
# ================================================================ Bremsen
def y_wv():
    """Scheibe 292 mit welligem Rand, Schlitze statt Loecher, schwimmend auf dem bunten Traegerring; z = Mitte, +z = aussen"""
    w0=RD.RAD['v']['w0'];b0=180-w0;pk=RD._pk;t=np.linspace(0,TAU,288)[:-1];r=146-6.*(.5+.5*np.cos(t*12))**1.8;ri=PG(np.stack([r*np.cos(t),r*np.sin(t)],1));r=112.+4.*(.5+.5*np.cos(t*12+math.pi))**1.8;ri=ri.difference(PG(np.stack([r*np.cos(t),r*np.sin(t)],1)))
    la=[PG([pk(118,b0+30+i*60-7.5),pk(118,b0+30+i*60+7.5),pk(97,b0+30+i*60+5.2),pk(97,b0+30+i*60-5.2)]) for i in range(6)];f=lambda l:ccw(V3(l.coords)[:-1]);Bz=lambda ra,k=6.2:UU([PT(pk(100,b0+30+i*60)).buffer(k,quad_segs=4) for i in range(6)])
    q=UU([ri]+la).buffer(3,quad_segs=4).buffer(-3,quad_segs=4).difference(Bz(6.2));H=[]
    for i in range(24):a=i*15+3.;H.append(LS([pk(120.5,a),pk(126,a+3.),pk(133,a+5.)]).buffer(2.7,quad_segs=4))
    q=q.difference(UU(H)).simplify(.06);p=P((ext(f(q.exterior),-2.2,2.2,0,[f(h) for h in q.interiors]),'stahl',dict(b=.05,oel=0.)))
    t=PG(circle(95,60)).difference(PG(circle(85,60)));t=UU([t]+[PT(pk(89.5,b0+i*60)).buffer(9.5,quad_segs=5) for i in range(6)]+[PT(pk(100,b0+30+i*60)).buffer(9.2,quad_segs=5) for i in range(6)]).buffer(3,quad_segs=3).buffer(-3,quad_segs=3).difference(Bz(6.2)).simplify(.2);p.add(ext(f(t.exterior),-3.4,1.4,.4,[f(h) for h in t.interiors],k=1),'rot')
    for i in range(6):p.add(lathe([(5.7,-4.2),(8.2,-4.2),(8.2,3.2),(5.7,3.2)],18,.5).xf(t=(*pk(100,b0+30+i*60),0)),'edelstahl');p+=bolt(8,13.,4.2,typ='inbus',washer=False).xf(t=(*pk(89.5,b0+i*60),1.4))
    Z=[circle(36,36)]+[V3([(x*math.cos(a)-y*math.sin(a),x*math.sin(a)+y*math.cos(a)) for x,y in((39.5,-1.4),(48.5,-1.6),(48.5,1.6),(39.5,1.4))]) for a in np.radians(np.arange(48)*7.5)];p.add(ext(circle(51.5,64),-1.6,.8,0,Z),'bruenier');p.add(rev([(27,-12),(36.5,-12),(36.5,-1),(27,-1)],36),'kasten');return p
def y_wh():
    """hinten 220 mit welligem Rand"""
    pk=RD._pk;t=np.linspace(0,TAU,240)[:-1];r=110-5.*(.5+.5*np.cos(t*10))**1.8;q=PG(np.stack([r*np.cos(t),r*np.sin(t)],1)).difference(PT(0,0).buffer(48,quad_segs=12)).difference(UU([LS([pk(86,i*18+4),pk(92,i*18+7.5),pk(98,i*18+9.5)]).buffer(2.7,quad_segs=4) for i in range(20)]+[LS([pk(70,65+36+i*72-9),pk(70,65+36+i*72+9)]).buffer(5,quad_segs=5) for i in range(5)])).simplify(.06);f=lambda l:ccw(V3(l.coords)[:-1])
    p=P((ext(f(q.exterior),-2.2,2.2,0,[f(h) for h in q.interiors]),'stahl',dict(b=.05,oel=0.)))
    for i in range(5):p+=bolt(8,14,4.4,typ='inbus').xf(t=(*pk(59,65+i*72),2.2))
    Z=[circle(31,32)]+[V3([(x*math.cos(a)-y*math.sin(a),x*math.sin(a)+y*math.cos(a)) for x,y in((34.5,-1.2),(42.5,-1.5),(42.5,1.5),(34.5,1.2))]) for a in np.radians(np.arange(40)*9)];p.add(ext(circle(45.5,56),-2,.8,0,Z),'bruenier');return p
@teil('bremsen','yr_bre_wave',R_,farbe=['#141416',.5,.34],mit=['bremsen__stock__v','bremsen__stock__h'])
def _(B):B.an('wheel_f',RD.onx(y_wv(),RD.AF+[RD.XV,0,0],-1),'__rv');B.an('wheel_r',RD.onx(y_wh(),RD.AR+[RD.XH,0,0]),'__rh')
SBR=['bremsen__stock__rv','bremsen__stock__v','bremsen__stock__rh','bremsen__stock__h']
def presse(p,c,i,d,m='gefraest'):p.add(rev([(4.7,-15),(6.4,-15),(7,-14),(7,-4),(6.2,-3),(4.7,-3)],18).xf(aim(unit(c[i]-c[i+d])),c[i]),m)
@teil('bremsen','yr_bre_stahl',R_,mit=SBR,farbe=['#1f1b9c',.6,.3])
def _(B):
    """Stahlgeflecht ueber den Leitungen vorn und hinten, farbige Pressfittings (Vorbild: Stahlflex von Spiegler)"""
    m='edelstahl';u=spline([(-92,530,392),(-100,512,416),(-104,480,420),(-104,456,424),(-103,436,448),(-101,418,484)],26);w=spline([(-101,418,484),(-97,421,530),(-86,430,584),(-72,440,630),(-62,446,664)],26);p=P((tube(u,5.1,12),m,None))
    p.add(tube(w[:13],5.2,12),m);presse(p,u,0,1,'rot');B.an('fork_lower',p,'__v');p=P((tube(w[11:],4.9,12),m,None));B.an('steer',p,'__o')
    h=spline([(116,-203,414),(110,-238,430),(112,-300,462),(112,-380,482),(108,-450,466),(102,-520,436),(96,-580,420),(90,-606,418)],34);p=P((tube(h,4.8,12),m,None));presse(p,h,0,1,'rot');presse(p,h,-1,-1,'rot');B.an('swingarm',p,'__h')
@teil('bremsen','yr_bre_rcs',R_,mit=SBR,aus=['bremspumpe_serie'],farbe=ROT_,folgt='griff')
def _(B):
    """radiale Bremspumpe: Schelle, langer geschmiedeter Koerper, Kolben quer zum Lenker, runder Behaelter am Schlauch, roter Umschalter (Vorbild: 17 RCS)"""
    lok,GI,MR=CP.lok,CP.GI,CP.MR;o=lok((194,441.5,913.2));q=lok((147,449,932));p=P()
    def fn(x,y,z):
        d=s_cyl(x,y,z,(0,0,-85),(0,0,-65),17.6,1.6);d=smin(d,s_box(x,y,z,(-18,0,-75),(7,15,9),2.),3);d=smin(d,s_cap(x,y,z,(15,2,-75),(o[0]-16,o[1]+1,o[2]-3),11,10.5),5)
        for k in(-1,1):d=smin(d,s_cyl(x,y,z,o+V3([0,k*9-1.9,0]),o+V3([0,k*9+1.9,0]),12,1.),3)
        d=smin(d,s_cyl(x,y,z,(o[0]-34,o[1]+2,o[2]-24),(o[0]+14,o[1]+2,o[2]-24),13.4,2.),5);d=smin(d,s_cap(x,y,z,(o[0]-14,o[1]+2,o[2]-26),q,11,8.5),6);return smax(d,-s_cyl(x,y,z,(0,0,-110),(0,0,-40),11.2,.4),.5)
    p.add(sdf_geo(fn,(-34,-30,-160),(130,60,-34),2.4,tris=1500),'bruenier')
    for k in(-1,1):p+=bolt(5,9,3.6,typ='inbus',washer=False).xf(aim((-1,0,0)),(-25,k*9.5,-75))
    e=V3([o[0]+14,o[1]+2,o[2]-24]);p.add(rev([(0,0),(11,0),(11.6,.8),(11.6,4),(10.4,5),(0,5)],30).xf(aim((1,0,0)),e),'gefraest');p.add(ext(rrect(3,13,1),5,6.6,.4,k=1).xf(aim((1,0,0)),e),'kasten')
    p.add(rev([(0,0),(7,0),(7.4,.6),(7.4,5),(6.4,6),(0,6)],22).xf(aim((0,1,0)),o+V3([-6,11.6,-14])),'rot');p.add(ext(rrect(2,10,.8),6,7,.3,k=1).xf(aim((0,1,0)),o+V3([-6,11.6,-14])),'dekorw');p=p.xf(MR,GI)
    c=CP.RB+V3([4,8,2]);p.add(rev(fillet([(0,-22),(19,-22),(20.5,-20),(20.5,15),(0,15)],1.4,40),40).xf(None,c),'plexi');p.add(rev([(0,-21),(18.6,-21),(18.6,6),(0,6)],30).xf(None,c),'gelbzink');p.add(rev(fillet([(0,15),(22.6,15),(22.6,25),(21,27),(0,27)],1.2,40),40).xf(None,c),'plastik')
    a=MR@V3([o[0]-8,o[1]+10,o[2]-30])+GI;p.add(tube(spline([c+V3([4,-2,-22]),c+V3([8,6,-32]),a+V3([-4,2,12]),a],14),5.2,12),'gummi');p.add(band([c+V3([-20.5,4,-4]),c+V3([-26,10,-14]),MR@V3([o[0]-26,o[1]+4,o[2]-40])+GI],12,2.4,(0,.4,1),10),'edelstahl')
    d=unit(V3([-.62,.77,.12]));f=V3([136,455,935]);p.add(rev([(0,-14),(8.6,-14),(8.6,-2),(10.6,-1.4),(10.6,4.4),(7,5),(7,11),(5.8,12),(5.6,30),(0,30)],24).xf(aim(d),f),'gefraest');B.an('steer',p,'__r')
# ================================================================ Kuehlung
@teil('kuehlung','yr_kue_gitter',R_,farbe=['#111113',.3,.42],mit=['kuehlung__stock'])
def _(B):
    """Schutzgitter mit Waben, schwarzes Alu, vier Schrauben auf den Kuehlerkaesten (Vorbild: Radiator Guard von R&G)"""
    M,H,C=TY.KM,TY.KL,TY.KC;w,s=13.2,2.3;r=(w-s)/2/math.cos(math.pi/6);L=[];b,h=224.,H-2
    for j in range(-10,11):
        for i in range(-10,11):
            c=(i*w+(w/2 if j%2 else 0),j*w*.866)
            if abs(c[0])<b/2-15 and abs(c[1])<h/2-9.5:L.append([(c[0]+r*math.cos(rad(60*k+30)),c[1]+r*math.sin(rad(60*k+30))) for k in range(6)])
    o=fillet([(-b/2,-h/2),(b/2,-h/2),(b/2,h/2),(-b/2,h/2)],13,20,True);z=26.;p=P((ext(ccw(o),z,z+1.6,.4,L,k=1).xf(M,C),'rot',None));q=np.c_[inset(ccw(o),1.2),np.full(len(o),z+.8)];q=np.r_[q,q[:1]];p.add(tube((M@q.T).T+C,2.2,8),'rot')
    for x in(-1,1):
        for y in(-1,1):c=C+M@V3([x*104,y*(h/2-14),0]);p.add(rev([(3,19.4),(6.5,19.4),(6.5,z),(3,z)],16).xf(M,c),'gummi');p+=bolt(6,typ='inbus').xf(M,c+M[:,2]*(z+1.7))
    B.an('frame',p)
@teil('kuehlung','yr_kue_schlauch',R_,farbe=['#b01216',0.,.36],mit=['kuehlung__stock'])
def _(B):
    """Silikonschlaeuche in Farbe genau auf dem Weg der Serie, blanke Schellen"""
    p=P();H=[([TY.KC+TY.KM@V3([106,-70,-16]),(112,290,498),(122,250,440),(124,196,384),(124,140,342),(122,116,330)],13.6),([TY.KC+TY.KM@V3([-106,66,-16]),(-108,290,640),(-96,240,628),(-72,190,600),(-62,168,572)],13.6),([(62,176,566),(88,216,520),(104,222,450),(112,190,398),(112,150,360)],11.1)]
    for h,r in H:
        c=spline(h,40);p.add(tube(c,r,18),'rot')
        for a,b in((c[1],c[3]),(c[-2],c[-4])):d=unit(b-a);p.add(rev([(r-.2,-5),(r+1.7,-5),(r+1.7,5),(r-.2,5)],26).xf(aim(d),a+d*9),'edelstahl')
    B.an('frame',p)
@teil('kuehlung','yr_kue_zusatz',R_,farbe=['#1f1b9c',.6,.3],mit=['kuehlung__stock'])
def _(B):
    """Kuehlrohr mit Rippen, das in den Wasserschlauch gesetzt wird (Vorbild: Water Line Cooler)"""
    c=spline([TY.KC+TY.KM@V3([106,-70,-16]),(112,290,498),(122,250,440),(124,196,384),(124,140,342),(122,116,330)],41);p=P();a,b=c[14],c[26];d=unit(b-a);m=(a+b)/2;L=37.
    pr=[(12.8,-L-8),(14.6,-L-8),(15,-L-7),(15,-L)]
    for i in range(10):z=-L+2+i*(2*L-7)/9;pr+=[(15.4,z),(23.5,z+.3),(23.5,z+2.7),(15.4,z+3)]
    p.add(rev(pr+[(15,L),(15,L+7),(14.6,L+8),(12.8,L+8)],40).xf(aim(d),m),'rot')
    for g in(-1,1):p.add(rev([(15.2,-4.5),(16.8,-4.5),(16.8,4.5),(15.2,4.5)],30).xf(aim(d),m+d*g*(L+5)),'edelstahl')
    B.an('frame',p)
# ================================================================ Motordeckel
def y_schoner_r(p):
    c=V3([0,-33,392.]);p.add(rev([(69.4,117),(73.4,117),(74.2,118),(74.2,126),(72.4,129.6),(66.6,131.4),(64.6,133),(62.8,141),(59.4,145),(54,146.8),(40,147.4),(39,147.0),(29,147.0),(28,147.4),(0,147.8)],84).xf(YZ,c),'kasten')
    for w in(0,120,240):
        for i in(-1,0,1):a=rad(w+30+i*13);p.add(ext(rrect(17,4.2,2),-1.4,2.2,1.,k=2).xf(YZ@rotm((0,0,1),math.degrees(a)),c+V3([145.8,50*math.cos(a),50*math.sin(a)])),'kasten')
    p.add(rev([(29.6,146.8),(38.4,146.8),(38.4,147.8),(37.8,148.4),(30.2,148.4),(29.6,147.8)],60).xf(YZ,c),'rot')
    for a in(100,150,215,282):y,z=c[1]+72*math.cos(rad(a)),c[2]+72*math.sin(rad(a));p.add(rev([(0,114),(9,114),(9.6,115),(9.6,130),(8.8,131),(0,131)],24).xf(YZ,(0,y,z)),'kasten');p+=bolt(6,typ='inbus').xf(AX,(131,y,z))
    c=V3([0,94,326.]);p.add(rev([(42.6,117),(46,117),(46.8,118),(46.8,139),(44.6,144),(39,146.4),(28,148),(25,151.6),(22,153),(0,153.4)],64).xf(YZ,c),'kasten');p.add(rev([(26,-1),(33,-1),(33,.8),(32.2,1.6),(26.8,1.6),(26,.8)],48).xf(AX,c+V3([147.8,0,0])),'rot')
def y_schoner_l(p):
    Ml=np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([-1.,0,0])],1);c=V3([0,96,368.]);p.add(rev([(70.6,103),(74.8,103),(75.6,104),(75.6,111),(73.8,114),(67,115.4),(64.6,118),(62.6,124),(58,127.4),(38,129.6),(37,129.2),(28,129.2),(27,129.6),(0,130)],84).xf(Ml,c),'kasten')
    p.add(rev([(28.6,129),(36.4,129),(36.4,130),(35.8,130.6),(29.2,130.6),(28.6,130)],60).xf(Ml,c),'rot')
    for a in(20,75,130,300):y,z=c[1]+73*math.cos(rad(a)),c[2]+73*math.sin(rad(a));p.add(rev([(0,100),(9,100),(9.6,101),(9.6,115),(8.8,116),(0,116)],24).xf(Ml,(0,y,z)),'kasten');p+=bolt(6,typ='inbus').xf(aim((-1,0,0)),(-116,y,z))
@teil('motordeckel','yr_mdk_schoner',R_,farbe=['#c5c8cc',.9,.3])
def _(B):p=P();y_schoner_r(p);y_schoner_l(p);B.an('frame',p)
@teil('motordeckel','yr_mdk_rechts',R_,farbe=['#1f1b9c',.6,.3])
def _(B):p=P();y_schoner_r(p);B.an('frame',p)
@teil('motordeckel','yr_mdk_oel',R_,farbe=ROT_)
def _(B):
    """Oeleinfuelldeckel: dicker gefraester Knopf mit sechs Griffmulden"""
    o=V3([124,26,436.]);n=unit(V3([1.,.12,.28]));M=aim(n,(0,0,1));a=np.linspace(0,TAU,73)[:-1];R=17-2.6*np.clip(np.cos(a*6),0,1)**2;p=P((rev([(0,-26),(16,-26),(16,-1),(0,-1)],28).xf(M,o),'bruenier',None));p.add(rev([(15.6,-1.2),(17,-1.2),(17,1),(15.6,1)],28).xf(M,o),'gummi')
    p.add(rev([(0,.6),(19,.6),(19.8,1.4),(19.8,4),(19,4.8),(0,4.8)],40).xf(M,o),'rot');p.add(ext(ccw(np.stack([R*np.cos(a),R*np.sin(a)],1)),4.4,15,1.6,k=2).xf(M,o),'rot');p.add(rev([(0,14.8),(9.4,14.8),(9.4,15.6),(8.8,16),(0,16)],32).xf(M,o),'gefraest');B.an('frame',p)
# ================================================================ Kotfluegel
@teil('kotfluegel','yr_kot_verl',R_,mit=['kotfluegel__stock__v'])
def _(B):
    """Verlaengerung hinten unten am Schutzblech: dieselbe Rundung geht 60 mm weiter, vier Nieten"""
    A=RD.AF;w=rad(12.5);c,s=math.cos(w),math.sin(w);q=kopie(B,'kotfluegel__stock__v',{'schwarz':'plastik','stahl':None,'dekorw':None},[((0,-1,0),-452.),((0,0,-1),-478.)],xf=lambda V:np.stack([V[:,0]*1.012,A[1]+(V[:,1]-A[1])*c-(V[:,2]-A[2])*s,A[2]+(V[:,1]-A[1])*s+(V[:,2]-A[2])*c],1),nur=('schwarz','plastik'),dick=1.)
    B.an('fork_lower',q,'__v')
# ================================================================ Reifen: gleicher Reifen wie Serie, eigenes Profil
def y_reifen(art):
    def f(B):
        for q,e,o in(('v','wheel_f',RD.AF),('h','wheel_r',RD.AR)):B.an(e,ans_rad(RD.reifen(q,art),o),'__'+q)
    return f
teil('reifen','yr_rei_sport',R_)(y_reifen('sport'))
teil('reifen','yr_rei_weich',R_)(y_reifen('weich'))
