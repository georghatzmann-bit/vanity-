#!/usr/bin/env python3
"""Zubehoer Simson S51, S50, S51 Enduro ohne Motor und Fahrwerk (Name sr): Lenker, Hebel, Spiegel, Uhren, Heck, Licht, Verkleidung, Schutz.
Vorbilder mit Adresse stehen bei jedem Teil. Aufruf: python3 blender/teile_zubehoer.py --mehr=sr --nur=len_evo --bild=cockpit,vornl --out=/pfad_
Alles am Lenker wird am SERIENlenker gebaut und wandert im Spiel mit dem gewaehlten Lenker mit (bike_visual.gd _lenker_setzen)."""
from teile_zub_sim import *
import moped_s51 as S5
import moped_technik as T5
MATS.setdefault('display',((.02,.03,.04,1),0,.15));MATS.setdefault('zifferblatt',((.85,.85,.82,1),0,.5));MATS.setdefault('blitz',((.6,.03,.02,1),0,.2))   # Stoffe aus bike_anbau.gd
SW=['#121214',.5,.32];ROTM=['#b01216',.75,.28]
def werk(B):
    """Serienlenker dieses Mopeds: Griffanfang links, Richtung, Lage der Hebel (aim-Rahmen: x etwa oben, y vorn, z nach aussen)"""
    b=B.bike
    if b!='s51':__import__('moped_'+b)
    _,gi,o=S5.bar('stock' if b=='s51' else b);M,t=S5.bar_frame(gi,o,unit((0,1,-.17 if b=='s51' else -.28)));return gi,o,M,t
def handlage(gi,o):
    """wie moped_bau.haende: Ort 62 mm im Griff, lokales x = Griffachse nach rechts"""
    ax=-o;d=unit(np.cross([0,0,1],ax));return gi+o*62,np.stack([ax,d,np.cross(ax,d)],1)
def stueck(p,von,nach):
    """Stoff tauschen: von -> nach"""
    q=P()
    for g,m,k in p.it:q.add(g,nach if m==von else m,k)
    return q
def kabel(B,A,M,hoch,strebe,vorn=0.):
    """Zuege und Schalterkabel vom neuen Lenker zum Steuerkopf. A,M = Hebelrahmen links, hoch = Hoehe des Lenkers innen ueber der Klemme"""
    BC=T5.BC;fp=S5.fp;p=P();mi=V3([-1,1,1.]);a=A+M@S5.LEVER_CABLE[0] if hasattr(S5,'LEVER_CABLE') else None;d=M@S5.LEVER_CABLE[1];T=(A+M@S5.THR_CABLE[0])*mi;Td=(M@S5.THR_CABLE[1])*mi;s51=B.bike=='s51';xa=abs(a[0])
    for s in(-1,1):
        q=a if s<0 else a*mi;e=d if s<0 else d*mi;w=[q+e*18,q+e*34]
        if strebe:w+=[(s*min(150.,xa*.72),BC[1]+58,BC[2]+hoch-6),(s*102,BC[1]+36,BC[2]+strebe-22),(s*66,BC[1]+4,BC[2]+38)]
        elif hoch>20:w+=[(s*min(128.,xa*.62),BC[1]+30,BC[2]+hoch+20),(s*80,BC[1]+6,BC[2]+46)]
        else:w+=[(s*min(120.,xa*.62),BC[1]+66+vorn,BC[2]+44),(s*70,BC[1]+22,BC[2]+52)]
        if s51:w+=[(s*36,BC[1]-14,BC[2]+28),(s*16,BC[1]-25,BC[2]+3),T5.STOPF+[s*6,-3,7],T5.STOPF+[s*4,0,-16]]
        else:w+=[(s*34,BC[1]-22,BC[2]+24),(s*24,BC[1]-34,BC[2]-22),fp(s*22,-8,650),fp(s*20,-6,590)] if False else [(s*40,BC[1]+28,BC[2]+20),fp(s*22,2,690),fp(s*20,-4,620),fp(s*16,-OFF_+22,540)]
        p+=T5.zug(w,2.9,46)
    x=T[0];p+=T5.zug([T,T+Td*16,(max(118.,x*.62),T[1]*.45+BC[1]*.55+30,BC[2]+min(hoch*.45,40)-14),(98,BC[1]+16,BC[2]-16),fp(64,-40,716) if s51 else fp(60,-26,700),fp(56,-34,664),fp(42,-22,604),fp(27,-16,560)],2.8,42)
    for s in(-1,1):                                                              # Schalterkabel mit Binder am Rohr
        q=A+M@V3([-10,4,-70.] if s<0 else [-16,2,-52.]);q=q if s<0 else q*mi;p.add(tube(spline([q,(s*max(112.,xa*.60),q[1]*.4+BC[1]*.6-12,BC[2]+hoch*.55-20),(s*88,BC[1]-10,BC[2]-20),fp(s*(66-3*(s>0)),-42,716),fp(s*60,-36,664),fp(s*46,-22,604),fp(s*27,-16,560)],38),3.5,-8,caps=None),'kabel')
    return p
OFF_=S5.OFF
def lenker(B,half,fil,m='chrom',strebe=None,sm=None,griffig=True,vorn=0.):
    """Rohr 22 mm durch die Serienklemmen. half = linke Haelfte ab Klemmpunkt, strebe = Hoehe der Querstrebe"""
    k='sr_'+B.t['id'];S5.FORMEN[k]=(half,fil)+((strebe,) if strebe else ());p,gi,o=S5.bar(k);q=P();hell=sm or m
    for i,(g,s,mk) in enumerate(p.it):q.add(g,m if s=='chrom' and i==0 else(hell if s=='chrom' else s),mk)
    p=q;BC=T5.BC
    if griffig:                                                                  # Raendelung zwischen den Klemmen
        n=40;z=np.linspace(-19,19,2);p.add(rev([(11.0,-20),(11.25,-19.6),(11.25,19.6),(11.0,20)],44).xf(aim((1,0,0)),BC),'gefraest' if m!='schwarz' else 'stahl')
    g0,o0,M0,t0=werk(B);p0,H0=handlage(g0,o0);p1,H1=handlage(gi,o);X=H1@H0.T;M=X@M0;A=p1+X@(t0-p0);hoch=float(np.interp(100,[-q_[0] for q_ in half],[q_[2] for q_ in half]))
    p+=kabel(B,A,M,hoch,strebe,vorn);id_=B.t['id'];B.an('steer',p)
    for s,k_ in(('l',-1),('r',1)):                                               # Marken: Haende, Griffe, Spiegel
        ps=p1 if k_<0 else p1*M1;ax=-o if k_<0 else o*M1;d=unit(np.cross([0,0,1],ax));H=np.stack([ax,d,np.cross(ax,d)],1);sp=B.ort('anb_spiegel_l')-p0;a=p1+X@sp;a=a if k_<0 else a*M1
        for n,po,R in(('ik_hand_',ps,H),('anb_griff_',ps,H),('anb_spiegel_',a,None)):B.N.append(Node(n+s+'__'+id_,'steer',po,np.eye(3) if R is None else R))
    return gi,o
# ================================================================ Lenker
CROSS=[(0,0,0),(-58,0,0),(-140,4,104),(-190,-4,118),(-246,-22,120),(-372,-66,116)],[0,34,45,60,60,0]
@teil('lenker','len_enduro',S5E[:2],bau='sr')
def _(B):
    """schwarzer Endurolenker, 740 breit, 120 hoch, verschraubte Strebe"""
    lenker(B,*CROSS,'schwarz',78.)
@teil('lenker','len_polster',S5E[:2],bau='sr',farbe=ROTM)
def _(B):
    """Alulenker mit Schaumrolle 200 x 45 auf der Strebe: Bezug schwarz mit Klettnaht und zwei farbigen Baendern. langtuning.de/LangTuning-Lenkerpolster"""
    lenker(B,*CROSS,'alu',78.,'alu');c=T5.BC+V3([0,3.4,78.]);R=22.5;L=100.;t=np.linspace(-math.pi*.5,math.pi*1.5,56);A=aim((1,0,0))
    prof=fillet([(6.6,-L),(R-1.5,-L),(R,-L+3),(R+.6,-L*.5),(R+.8,0),(R+.6,L*.5),(R,L-3),(R-1.5,L),(6.6,L)],[0,4,3,0,0,0,3,4,0],14);p=P((rev(prof,56).xf(A,c),'sitz',None))
    for x in(-70,70):p.add(rev([(R+.1,-7),(R+1.1,-6.6),(R+1.1,6.6),(R+.1,7)],56).xf(A,c+[x,0,0]),'rot')
    for x in(-86,86):p.add(rev([(R+.0,-1),(R+.7,-.6),(R+.7,.6),(R+.0,1)],56).xf(A,c+[x,0,0]),'schwarz')
    p.add(ext(rrect(2*L-10,9,2),R-.2,R+1.5,.5,k=1).xf(aim((0,.35,-1.),(1,0,0))@rotm((0,0,1),90),c),'schwarz');B.an('steer',p,'__polster')
@teil('lenker','len_strebe',S5E)
def _(B):
    """Chromlenker mit Querstrebe, 770 breit, 110 hoch. akf-shop.de/Lenker-mit-Querstrebe/10038782"""
    lenker(B,[(0,0,0),(-52,0,0),(-124,5,92),(-174,-2,108),(-234,-20,110),(-385,-80,100)],[0,32,40,60,60,0],'chrom',70.)
@teil('lenker','len_evo',S5E,farbe=ROTM)
def _(B):
    """flacher eloxierter Lenker ohne Strebe, 760 breit, 60 hoch, Enden leicht nach hinten. akf-shop.de/Lenkerrohr-GS-EVO-low/10083647"""
    lenker(B,[(0,0,0),(-58,0,0),(-122,5,48),(-172,0,59),(-236,-16,60),(-380,-76,54)],[0,46,60,70,70,0],'rot')
@teil('lenker','len_tief',S5E)
def _(B):
    """M-Lenker (Tieflenker), 22 mm, 575 breit: aus der Klemme schraeg nach vorn hoch, dann tief nach hinten. Fehling-Bauart 7040"""
    lenker(B,[(0,0,0),(-50,0,0),(-104,56,22),(-150,50,14),(-287,-48,-34)],[0,30,34,46,0],'chrom',vorn=30.)
@teil('lenker','len_stummel',S5E,bau='sr',farbe=SW)
def _(B):
    """Stummel: gefraeste Klemme um jedes Standrohr unter der oberen Bruecke, Rohrstueck einzeln verschraubt"""
    fp=S5.fp;HX=S5.HX;z0=672;q=fp(-HX,0,z0);o=unit((-1,-.36,-.16));vor=S5.FR@V3([0,1,0]);p=P();n=S5.FR[:,2]
    U=fillet(ccw([(23.5*math.cos(a),23.5*math.sin(a)) for a in np.linspace(math.radians(68),math.radians(412-20),30)]+[(26,34),(-8,34)]),0,40,True)
    for s in(1,-1):
        g=P((ext(ccw([(24*math.cos(a),24*math.sin(a)) for a in np.linspace(0,2*math.pi,44,endpoint=False)]),-14,14,1.4,[circle(16.05,40)],k=2),'rot',None))
        g.add(ext(rrect(30,20,5),-14,14,1.4,[]).xf(t=(-34,2,0)),'rot');c=V3([-58,2.,0]);D=S5.FR.T@o
        g.add(lathe([(11.05,-20),(17.5,-20),(17.5,20),(11.05,20)],36,1.2).xf(aim(D),c),'rot');g.add(ext(rrect(12,22,3),-14,14,1.2).xf(t=(2,-28,0)),'rot')
        for z in(-7,7):g+=bolt(5,typ='inbus').xf(aim((1,0,0)),(8.2,-32,z));g+=bolt(5,typ='inbus').xf(aim((-1,0,0)),(-4.2,-32,z))
        for w in(-9,9):g+=bolt(5,typ='inbus').xf(aim((0,1,.0)),c+D*w+V3([0,17.6,0]))
        g.add(ext(rrect(1.2,14,.3),-14.3,14.3,.1).xf(t=(2,-29,0)),'schwarz');b=g.xf(S5.FR,q);p+=b if s>0 else b.mir()
    a=q+S5.FR@V3([-58,2.,0]);e=a+o*196;p.add(tube([a-o*18,e],11,28),'alu');p.add(tube([(a-o*18)*M1,e*M1],11,28),'alu')
    for x in(a-o*18.2,(a-o*18.2)*M1):p.add(rev([(0,-1),(10.4,-1),(10.8,0)],24).xf(aim(-o if x[0]<0 else -o*M1),x),'plastik')
    gi=e-o*121;g0,o0,M0,t0=werk(B);p0,H0=handlage(g0,o0);p1,H1=handlage(gi,o);X=H1@H0.T;M=X@M0;A=p1+X@(t0-p0);BC=T5.BC;mi=V3([-1,1,1.])
    for s in(-1,1):                                                              # Zuege: vor dem Standrohr zur Mitte
        k=A+M@S5.LEVER_CABLE[0];d=M@S5.LEVER_CABLE[1]
        if s>0:k,d=k*mi,d*mi
        p+=T5.zug([k+d*16,k+d*30,fp(s*96,40,664),fp(s*52,36,660),fp(s*18,14,640),fp(s*10,-20,612),fp(s*8,-OFF_+16,560)],2.9,42)
        c=A+M@V3([-10,4,-70.] if s<0 else [-16,2,-52.]);c=c if s<0 else c*mi;p.add(tube(spline([c,fp(s*104,-34,676),fp(s*70,-42,664),fp(s*50,-30,610),fp(s*28,-16,560)],30),3.5,-8,caps=None),'kabel')
    T=(A+M@S5.THR_CABLE[0])*mi;Td=(M@S5.THR_CABLE[1])*mi;p+=T5.zug([T,T+Td*14,fp(104,-20,690),fp(66,-34,668),fp(44,-24,606),fp(26,-14,560)],2.8,36)
    for x in(-41,41):                                                            # Serienklemmen ohne Rohr: abgeschraubt, zwei Kappen in der oberen Bruecke
        p.add(rev([(0,0),(12,0),(13,1),(13,3),(11,5),(0,5.6)],30).xf(aim(n),BC+[x,0,0]+S5.FR@V3([0,0,-36.])),'plastik')
    id_=B.t['id'];B.an('steer',p)
    for s,k_ in(('l',-1),('r',1)):
        ps=p1 if k_<0 else p1*M1;ax=-o if k_<0 else o*M1;d=unit(np.cross([0,0,1],ax));H=np.stack([ax,d,np.cross(ax,d)],1);w=p1+X@(B.ort('anb_spiegel_l')-p0);w=w if k_<0 else w*M1
        for m_,po,R in(('ik_hand_',ps,H),('anb_griff_',ps,H),('anb_spiegel_',w,None)):B.N.append(Node(m_+s+'__'+id_,'steer',po,np.eye(3) if R is None else R))
# ================================================================ Hebel und Gasgriff (Knoten armaturen__<id>__l/r, wandern mit dem Griff)
def schelle(m,schlank=True):
    """gefraeste Klemme mit Gabel fuer den Hebel; Rahmen wie moped_lib.lever: x oben, y vorn, z aussen, Klemme bei z=-21"""
    def f(x,y,z):
        d=smax(np.sqrt(x*x+y*y)-15.4,np.abs(z+21)-7.5,1.2);d=smin(d,s_box(x,y,z,(-2.5,20,-22),(7.2,12,7.4),2),4);d=smin(d,s_cyl(x,y,z,(-10.6,33,-22),(5.6,33,-22),7.8,1.),2.5);d=smin(d,s_cap(x,y,z,(-2,28,-31),(-2,34,-45),5.6,5.2),3)
        d=smax(d,-s_box(x,y,z,(-3,37,-12),(4.1,15,15),.5),.5);d=smin(d,s_box(x,y,z,(0,-17,-21),(10.5,4.2,7.4),1.5),2);return smax(d,-s_box(x,y,z,(0,-18,-21),(.8,9,20),.2),.4)
    p=P((sdf_geo(f,(-18,-24,-56),(18,46,-6),1.5,tris=1300),m,None))
    for z in(-24.4,-17.6):p+=bolt(4,typ='inbus',washer=False).xf(aim((1,0,0)),(9.6,-16.6,z))
    for x,s in((5.9,1),(-10.9,-1)):p.add(rev([(0,-.4),(6.2,-.4),(6.6,.2),(6.6,2.0),(5.8,2.8),(2.6,2.8),(2.2,1.2),(0,1.2)],24).xf(aim((s,0,0)),(x,33,-22)),'schraube')
    M=aim((0,.45,-1));p.add(gewinde(6,9).xf(M,(-2,34,-45)),'gelbzink');p.add(ext(V3([((7.2+(.5 if i%2 else -.4))*math.cos(math.pi*i/10),(7.2+(.5 if i%2 else -.4))*math.sin(math.pi*i/10)) for i in range(20)]),2,9,.8,k=1).xf(M,(-2,34,-45)),'rot');p.add(lathe([(3.4,8),(3.9,8.6),(3.9,17.6),(3.2,18.4),(0,18.4)],14,.4).xf(M,(-2,34,-45)),'schraube');return p
def blatt(art,L,w,m,mw,rad):
    """Hebelblatt in der Ebene u (nach aussen), v (nach vorn) um den Drehpunkt; w = Abstand vom Griff in Grad"""
    c,s=math.cos(math.radians(w)),math.sin(math.radians(w));R=np.stack([(0,s,c),(0,c,-s),(-1,0,0)],1).astype(float);O=V3([-3,33,-22.]);q=P()
    k=L/154.;C=spline(V3([(-4,-2,0),(6,3,0),(24*k,13,0),(54*k,20.5,0),(92*k,19.5,0),(126*k,14,0),(150*k,14.5,0),(158*k,17.5,0)]),60)[:,:2];T=np.gradient(C,axis=0);N=np.stack([-T[:,1],T[:,0]],1)/np.linalg.norm(T,axis=1)[:,None]
    def st(i0,i1,b):
        i=np.linspace(i0,i1,26);cc=np.stack([np.interp(i,range(60),C[:,j]) for j in(0,1)],1);nn=np.stack([np.interp(i,range(60),N[:,j]) for j in(0,1)],1);bb=np.interp(np.linspace(0,1,26),np.linspace(0,1,len(b)),b);return ccw(np.r_[cc+nn*bb[:,None],(cc-nn*bb[:,None])[::-1]])
    if art=='klapp':                                                             # kurzes Wurzelstueck, Gelenk, klappbares Blatt mit Kugel
        o=st(1,19,[7.6,7.4,7,6.4]);q.add(ext(o,-3.6,3.6,1.2,[circle(3,14,C[3])],k=2),mw);j=C[18];q.add(rev([(0,-5.6),(6.8,-5.6),(7.4,-5),(7.4,5),(6.8,5.6),(0,5.6)],28).xf(t=(*j,0)),mw);q+=bolt(5,typ='inbus',washer=False).xf(t=(*j,5.6));q.add(rev([(0,0),(4.6,0),(4.8,.6),(4.2,1.8),(0,1.8)],20).xf(aim((0,0,-1)),(*j,-5.6)),'schraube')
        o=st(20.5,57,[5.6,6.2,5.6,5.2,5.2,5.4]);q.add(ext(o,-3.7,3.7,1.5,[st(27+7*x,31.6+7*x,[1.9,2.2,1.9]) for x in range(3)],k=3),m);e=C[58];q.add(lathe([(0,-5.2),(5.4,-5.2),(7.2,-3),(7.2,3),(5.4,5.2),(0,5.2)],26,1.6).xf(t=(*e,0)),m)
    else:                                                                        # schlank aus einem Stueck, Kante hohlgeschliffen, Stellrad an der Wurzel
        o=st(1,58.6,[7.4,7.2,6.4,6.6,6.2,5.8,5.8,6.6,5.6,2.4]);q.add(ext(o,-3.6,3.6,1.5,[circle(3,14,C[3])]+[st(22+8.4*x,27.6+8.4*x,[1.8,2.4,1.8]) for x in range(4)],k=3),m)
        g=C[10]+N[10]*6.5;q.add(ext(V3([((8.2+(.7 if i%2 else -.5))*math.cos(math.pi*i/12),(8.2+(.7 if i%2 else -.5))*math.sin(math.pi*i/12)) for i in range(24)]),-2.3,2.3,.6,k=1).xf(t=(*g,0)),rad);q.add(rev([(0,-4.6),(3.2,-4.6),(3.2,4.6),(0,4.6)],16).xf(t=(*g,0)),'schraube')
    return q.xf(R,O)
def gasgriff(m='rot'):
    """schmales gefraestes Gehaeuse mit Kerbe und Marke, Zug kommt aus einem Stahlrohr; Notaus als kleiner Schalter daneben. Rechte Seite, gebaut im linken Rahmen"""
    U=lambda r,n=44:circle(r,n);p=P()
    for z0,z1 in((-25.5,-15.2),(-14.8,-4.5)):                                    # zwei Haelften mit Fuge
        k=[circle(1.7,10,(0,-18.6))];o=ccw(V3([((20.6 if not -.32<a<.32 else 17.6)*math.cos(a),(20.6 if not -.32<a<.32 else 17.6)*math.sin(a)) for a in np.linspace(-math.pi,math.pi,72,endpoint=False)]));p.add(ext(o,z0,z1,1.2,[circle(11.05,40)],k=2),m)
    p.add(rev([(17.4,-22),(18.3,-21.6),(18.3,-8.4),(17.4,-8)],44).xf(np.eye(3)),'schwarz');p.add(ext(rrect(.9,9,.2),17.5,18.7,.15).xf(aim((1,0,0),(0,0,1)),(0,0,-15)),'dekorw')
    for a in(1.35,-1.35,2.6):p+=bolt(4,typ='inbus',washer=False).xf(aim((0,0,-1)),(15.6*math.cos(a),15.6*math.sin(a),-25.2))
    a,d=S5.THR_CABLE;p.add(tube(spline([(-14,14,-15),(-18,20,-15),(-19.5,26,-19),V3(a)+V3(d)*6],14),3.6,14),'schraube');p.add(hexa(9,5).xf(aim(unit((-.6,.8,0))),(-14.5,15,-15)),'schraube')
    p.add(sdf_geo(lambda x,y,z:smax(smin(smax(np.sqrt(x*x+y*y)-16.4,np.abs(z+42)-7,1.5),s_box(x,y,z,(13,3,-42),(8,11,7),2.5),3),11.-np.sqrt(x*x+y*y),.3),(-19,-19,-52),(25,19,-32),1.5,tris=900),'plastik');p.add(rev([(0,0),(5.4,0),(5.4,2.6),(4.4,3.6),(0,3.8)],24).xf(aim((1,0,0)),(20.8,3,-42)),'licht_hinten');return p
def armatur(B,li,re):
    _,_,M,t=werk(B);B.an('steer',li.xf(M,t),'__l');B.an('steer',re.xf(M,t).mir(),'__r')
def serienhebel(B,m):return S5.lever(m,.80,spreiz=20.) if B.bike=='s51' else S5.lever(m,1.0)
WINK=lambda B:19. if B.bike=='s51' else 3.
@teil('armaturen','arm_alu',S5E,bau='sr')
def _(B):
    """Serienform aus vollem Alu, blank. zt-tuning.de Handhebel mit ABE"""
    armatur(B,serienhebel(B,'alu')+S5.switch_left(),serienhebel(B,'alu')+S5.throttle_right())
@teil('armaturen','arm_gas',S5E,bau='sr',farbe=['#0e0e10',.6,.3])
def _(B):
    """Schnellgas: schmales schwarzes Alugehaeuse. zt-tuning.de/Schnellgasgriff-CNC-Alu-schwarz"""
    armatur(B,serienhebel(B,'schwarz')+S5.switch_left(),serienhebel(B,'schwarz')+gasgriff())
@teil('armaturen','heb_klapp',S5E,farbe=ORANGE)
def _(B):
    """Klapphebel: Wurzel schwarz, Gelenk, Blatt orange mit Kugel, Raendelschraube. zt-tuning.de Brems- und Kupplungsarmatur mit Klapphebel"""
    h=schelle('schwarz')+blatt('klapp',150.,WINK(B),'rot','schwarz','rot');armatur(B,h+S5.switch_left(),h+stueck(S5.throttle_right(),'rot','licht_hinten'))
@teil('armaturen','arm_cnc',S5E,bau='sr',farbe=ROTM)
def _(B):
    """schlanke gefraeste Hebel mit rotem Stellrad, dazu das schmale Gasgehaeuse. zt-tuning.de/ZT-CNC-Handhebel-Set"""
    h=schelle('schwarz')+blatt('cnc',150.,WINK(B),'schwarz','schwarz','rot');armatur(B,h+S5.switch_left(),h+gasgriff('schwarz'))
# ================================================================ Griffe
def gummigriff(B,muster,farbig=None,nt=60,dz=2.4):
    """Gummigriff mit Bund innen und rundem Ende; muster(a,z,L) = Hoehe ueber der Huelse, farbig(a,z,L) = wo der zweite Gummi liegt"""
    stufe=lambda x,a,b:np.clip((x-a)/(b-a),0,1)
    for s in'lr':
        a,d,L=griff_achse(B,s);r0=15.7;bund=lambda z:7.6*(1-stufe(z,4.5,7.))+2.6*stufe(z,L-7,L-4)
        p=gummi_rohr(L,lambda w,z:r0+bund(z)+muster(w,z,L)*(z>9)*(z<L-9),(lambda w,z:farbig(w,z,L)) if farbig else None,nt,dz)
        p.add(rev([(11.2,-.2),(r0+7.4,-.2),(r0+7.6,.4)],40),'gummi');p.add(rev([(r0+2.6,L-.2),(r0+2.2,L+2.6),(r0-1.5,L+5.2),(7,L+6.4),(0,L+6.6)],36),'gummi');B.an('steer',p.xf(aim(d,(0,0,1)),a),'__'+s,ang=48)
bahn=lambda a,z,L:(np.abs(np.angle(np.exp(1j*(a-.6-z*.022))))<.62)&(z>12)&(z<L-12)
@teil('griffe','jt_gri_domino',['s51'],bau='sr',farbe=['#c4141a',0.,.6])
def _(B):gummigriff(B,lambda a,z,L:np.where(bahn(a,z,L),1.0,1.25*np.clip(np.sin(a*12)*2.4,-.2,1)*np.clip(np.sin(z*2*math.pi/9.6)*2.4,-.2,1)),bahn,60,2.4)
@teil('griffe','gri_sport',S5E,bau='sr')
def _(B):gummigriff(B,lambda a,z,L:1.45*np.clip(np.sin(a*11)*2.4,-.2,1)*np.clip(np.sin(z*2*math.pi/10.4)*2.4,-.2,1),None,55,2.6)
@teil('griffe','gri_chrom',S5E,bau='sr')
def _(B):
    """polierte Huelsen mit drei Gummiringen und Kugelkappe"""
    for s in'lr':
        a,d,L=griff_achse(B,s);M=aim(d,(0,0,1));z=[(11.2,-.4),(21.6,-.4),(22.6,.6),(22.6,3.6),(21.4,4.8),(16.8,6.4)]
        for i in range(3):c=L*(.24+.26*i);z+=[(16.4,c-6.4),(16.4,c-4.6),(14.9,c-4.2),(14.9,c+4.2),(16.4,c+4.6),(16.4,c+6.4)]
        z+=[(16.6,L-9),(17.6,L-6),(17.8,L-1),(16.6,L+3),(12.6,L+6.4),(6,L+7.8),(0,L+8)];p=P((rev(z,48),'chrom',None))
        for i in range(3):c=L*(.24+.26*i);p.add(rev([(14.8,c-4.2),(16.6,c-3.8)]+[(16.6+(.7 if j%2 else 0),c-3.4+j*.85) for j in range(9)]+[(16.6,c+3.8),(14.8,c+4.2)],40),'gummi')
        B.an('steer',p.xf(M,a),'__'+s,ang=40)
# ================================================================ Spiegel
def nur_links(B):B.N=[n for n in B.N if not n.name.endswith('__r')]
@teil('spiegel','spi_oval',S5E)
def _(B):
    """liegendes Oval 130 x 80, Schale in Carbon-Optik, schwarzer Stiel, nur links wie im Laden. dumcke.de spiegel-links-oval-carbon"""
    o=np.stack([65*np.cos(t:=np.linspace(0,2*math.pi,60,endpoint=False)),40*np.sin(t)],1);spiegel_paar(B,o,[(0,0,0),(4,4,46),(28,8,104)],(74,-4,136),'carbon','schwarz',4.8,tief=26.);nur_links(B)
@teil('spiegel','spi_sport',S5E,bau='sr')
def _(B):
    """zwei kleine kantige Kunststoffspiegel auf kurzen Stielen"""
    spiegel_paar(B,fillet([(-56,-14),(-50,18),(-34,27),(36,31),(56,20),(58,-8),(44,-24),(-40,-27)],[9,12,9,10,10,10,10,10],20,True),[(0,0,0),(5,5,38),(22,8,84)],(62,-4,112),'plastik','schwarz',4.6,tief=22.)
@teil('spiegel','spi_eckig',S5E)
def _(B):
    """eckiger DDR-Spiegel, Glas 119 x 69, lange Chromstange, nur links. dumcke.de 6204"""
    spiegel_paar(B,rrect(124,74,11,9),[(0,0,0),(-6,6,60),(18,12,120)],(56,0,158),'plastik','chrom',4.2,tief=24.);nur_links(B)
# ================================================================ Uhren
def uhr_ein(r=26.):
    """Tacho der Serie in eigenen Koordinaten (z = Blick, y = oben), ohne Zifferblatt"""
    p=T5.tacho() if hasattr(T5,'tacho') else P();G=T5._G;R=aim(G['SPN'],G['SPU']);q=P()
    for g,m,k in p.it:
        if m=='tacho':continue
        g=Geo((g.V-G['SPC'])@R,g.T) if not hasattr(g,'N_') else g;q.add(g,m,k)
    return q
def blattflaeche(r,m):
    g=cap(circle(r,56),0.);q=g.V[g.T]
    g.UV=(q[:,:,:2]/(2*r)+.5)*[1,-1]+[0,1] if m=='tacho' else np.stack([q[:,:,0]/(2*r)+.5,.5-q[:,:,1]/(2*r)],2);return P((g,m,None))
def dzm_zeiger(k=.70):
    p=P();p.add(ext(ccw(V3([(-1.5,-8),(1.5,-8),(.5,22),(-.5,22)])),1.4,2.4,.25),'zeiger');p.add(lathe([(0,1),(4.4,1),(4.4,3.6),(3.2,4.4),(0,4.4)],22,.5),'plastik');return p
@teil('tacho','tac_drehzahl',S5E,bau='sr',mit=['tacho__stock'])
def _(B):
    """Drehzahlmesser 60 mm im Becher wie der Serientacho, Schaltblitz obenauf, Blechhalter an der Lenkerklemme"""
    G=T5._G;C=V3([-50,311.5,972.5]) if B.bike!='s50' else V3([-76,300,986.]);N=unit((0,-.316,.948));U=unit(np.cross(N,(1,0,0)));U=U if U[2]>0 or U[1]>0 else -U;R=aim(N,(0,1,0));p=uhr_ein()+blattflaeche(26.,'zifferblatt')
    b=P((rev([(8.4,-12),(8.4,4),(6.6,7)],22),'plastik',None),(rev([(6.8,5),(6.2,9),(3.8,11.4),(0,12.2)],20),'blitz',None));p+=b.xf(t=(0,38.6,-4));p.add(ext(rrect(11,12,3),-14,-9,1).xf(t=(0,31,0)),'plastik');p=p.xf(R,C)
    BC=T5.BC;k=C-N*64.;kx=-T5_KX(B);z=BC+V3([kx,0,0])+S5.FR@V3([0,11.8,26.]);p.add(band([z+[0,-6,0],z+[0,14,1],C-N*50+V3([0,-37,0])*.98,C-N*70+V3([0,-37,0])],20,2.4,(1,0,0),7),'stahl');p+=bolt(6,typ='inbus').xf(aim(S5.FR[:,2]),z+S5.FR@V3([0,0,1.4]))
    p.add(tube(spline([C-N*79,C-N*96+[0,4,0],S5.fp(-46,24,690),S5.fp(-38,18,620),S5.fp(-30,6,560)],24),3.2,8,caps=None),'gummi')
    B.an('steer',p);B.an('steer',dzm_zeiger().xf(R,C),'__nadel_n',o=C,R=R)
def T5_KX(B):return 37. if B.bike=='s51' else 41.
def fuesse(B,p,ziele,m='gefraest'):
    """Alustege von den Schrauben der Lenkerklemmen zu den Punkten ziele (links, rechts)"""
    BC=T5.BC
    for s,z in((-1,ziele[0]),(1,ziele[1])):
        a=BC+V3([s*T5_KX(B),0,0])+S5.FR@V3([0,11.8,25.4]);z=V3(z,float);n=S5.FR[:,2];p.add(band([a+[0,-7,-1],a+[0,9,1],z+[0,-14,-1],z],18,3.,(1,0,0),8),m);p+=bolt(6,typ='inbus').xf(aim(n),a+n*2.2)
@teil('tacho','tac_koso',S5E,aus=['speedo_nadel'],farbe=['#c4141a',0.,.35])
def _(B):
    """flaches breites Digitalgeraet 120 x 52 x 20 mit schraegen Seiten, roter Balken oben, zwei Tasten hinten. zt-tuning.de/DB01RN-KOSO-TACHO-mit-ABE"""
    C=V3([0,300,966.]) if B.bike!='s50' else V3([0,318,984.]);N=unit((0,-.50,.866));R=aim(N,(0,1,0));p=P()
    o=ccw(fillet([(-60,-6),(-50,-26),(50,-26),(60,-6),(52,26),(-52,26)],[7,6,6,7,8,8],20,True));p.add(cover(o,[(8,-20),(2.4,-17),(0,-12),(0,3),(1.6,5.4),(4.2,5.6),(5.2,4.6)],0,True),'plastik')
    i=ccw(fillet([(-51,-9),(-45,-20.5),(45,-20.5),(51,-9),(46,15),(-46,15)],[4,4,4,4,4,4],20,True));g=cap(i,4.7);q=g.V[g.T];g.UV=np.stack([q[:,:,0]/117+.5,.46-(q[:,:,1]+2)/46*.76],2);p.add(g,'display')
    p.add(ext(ccw(fillet([(-45,17.6),(45,17.6),(46,21.6),(-46,21.6)],1.2,20,True)),4.2,5.4,.5,k=2),'rot')
    for x in(-30,30):p.add(rev([(0,0),(5,0),(5,3),(4,4),(0,4.2)],24).xf(aim((0,-1,.0)),(x,-25.4,-6)),'gummi')
    p.add(ext(rrect(74,30,5),-24,-20,1.,k=1),'gefraest');p.add(tube(spline([(16,4,-22),(17,8,-40),(12,2,-62),(6,-14,-90)],16),4.2,10,caps=None),'gummi')
    for x in(-22,22):p+=bolt(5,typ='inbus').xf(aim((0,0,-1)),(x,-4,-24))
    p=p.xf(R,C);w=lambda x,y,z:C+R@V3([x,y,z]);fuesse(B,p,[w(-28,-12,-25.6),w(28,-12,-25.6)]);B.an('steer',p)
@teil('tacho','tac_traeger',S5E,aus=['speedo_nadel'],farbe=['#b9bcc0',.95,.24])
def _(B):
    """heller Alublock auf der Lenkerklemme, an den Ecken zwei offene Ringe 60 mm, in denen Tacho und Drehzahlmesser stecken; vier versenkte Schrauben. akf-shop.de 10030803 Armaturentraeger fuer Tacho/DZM 60 mm Aluminium Silber"""
    C=V3([0,302,966.]) if B.bike!='s50' else V3([0,316,984.]);N=unit((0,-.40,.917));R=aim(N,(0,1,0));p=P();X=48.
    p.add(ext(rrect(106,40,4.5),-24.,-5.,1.6,k=2).xf(t=(0,-44,0)),'rot')
    for x in(-43,43):
        for y in(-56,-32):p.add(rev([(6.6,-5.05),(6.6,-4.75),(5.6,-4.75),(5.4,-5.05)],26).xf(t=(x,y,0)),'gefraest');p+=bolt(6,typ='inbus',washer=False).xf(t=(x,y,-7.6))
    p.add(text_geo('SIMSON',FB,8.,.8,.6,0,True,seg=3).xf(t=(0,-44,-4.9)),'gefraest')
    for s in(-1,1):
        p.add(rev([(30.6,-21),(33.6,-21),(34.4,-20.2),(34.4,-4.8),(33.6,-4),(30.6,-4)],64,closed_prof=True).xf(t=(s*X,6,0)),'rot');p.add(ext(ccw(fillet([(s*22,-34),(s*51,-34),(s*56,-22),(s*30,-20)],[2,2,3,3],24,True)),-20.4,-5.6,.8,k=1),'rot')      # Ring und der Uebergang zum Block
        p+=uhr_ein().xf(t=(s*X,6,0));p.add(rev([(29.4,-3.9),(31.6,-3.9),(31.4,-2.6),(29.4,-2.4)],52).xf(t=(s*X,6,0)),'gummi')
    p+=blattflaeche(26.,'tacho').xf(t=(-X,6,0));p+=blattflaeche(26.,'zifferblatt').xf(t=(X,6,0))
    p=p.xf(R,C);w=lambda x,y,z:C+R@V3([x,y,z]);fuesse(B,p,[w(-30,-44,-25.5),w(30,-44,-25.5)])
    for s in(-1,1):p.add(tube(spline([w(s*X,8,-79),w(s*X,10,-94),S5.fp(s*46,24,690),S5.fp(s*36,18,620),S5.fp(s*30,6,560)],24),3.2,8,caps=None),'gummi')
    B.an('steer',p);n=kopie(B,'speedo_nadel');M_=B.M['speedo_nadel'];n=n.xf(M_.R.T,-M_.R.T@M_.o).xf(R,w(-X,6,0));B.an('steer',n,'__nadel_v',o=w(-X,6,0),R=R);B.an('steer',dzm_zeiger().xf(R,w(X,6,0)),'__nadel_n',o=w(X,6,0),R=R)
# ================================================================ Heck: Ruecklichter (alle am Haltewinkel der Serie, Knoten heckbock)
HR=aim((0,-1,0),(0,0,1));HO=V3([0,-922,572.])                                    # x rechts, y oben, z nach hinten
MATS['lauf']=((.9,.4,.05,1),0,.2)
def heckplatte(b=52,h=30,y=26):return P((ext(rrect(b,h,6),0,3,.6,k=1).xf(t=(0,y,0)),'schwarz',None))
def lichter(B,p,led):
    B.an('frame',p.xf(HR,HO));B.an('frame',led.xf(HR,HO),'__led')
@teil('ruecklicht','rue_led',S5E,bau='sr')
def _(B):
    """schmaler Balken 122 x 26, zwoelf rote Zellen, unten klares Fenster fuers Schild"""
    p=heckplatte();p.add(ext(rrect(40,20,5),2,12,1).xf(t=(0,26,0)),'schwarz');p.add(cover(ccw(rrect(122,26,12,7)),[(7,9),(1.6,11),(0,14),(0,24),(1.2,26),(3.2,26.4),(4.2,24.6)],0,True).xf(t=(0,26,0)),'plastik');p.add(ext(rrect(114,18,8,7),23,24.6,.3).xf(t=(0,26,0)),'schwarz')
    q=P()
    for i in range(12):
        x=(i-5.5)*9.1;h=16. if 0<i<11 else 13.;q.add(ext(rrect(8.3,h,2.2),24,27.6,1.1,k=2).xf(t=(x,26,0)),'licht_hinten')
    p.add(ext(rrect(34,8,2),-1.2,.4,.4).xf(aim((0,-1,0),(0,0,1)),(0,13.2,17)),'glas');lichter(B,p,q)
@teil('ruecklicht','rue_infinity',S5E)
def _(B):
    """flaches Sechseck 99,7 x 35 x 31,5: Leuchtreihe hinter Rauchglas, unten zwei weisse Punkte fuers Schild. zt-tuning.de/Koso-LED-Ruecklicht-Infinity-mit-Kennzeichenbeleuchtung"""
    o=ccw(fillet([(-49.8,2),(-38,17.5),(38,17.5),(49.8,2),(34,-17.5),(-34,-17.5)],[3,5,5,3,5,5],24,True));p=heckplatte(b=48);p.add(cover(o,[(12,2),(3,4),(0,9),(0,27),(1,29.4),(3,30),(4,28.4)],0,True).xf(t=(0,26,0)),'plastik')
    i=inset(o,3.6);p.add(ext(i,24,25,.2).xf(t=(0,26,0)),'schwarz');p.add(ext(i,27.4,30.6,1.,k=3).xf(t=(0,26,0)),'scheibe');q=P()
    for z,n,d in((5.4,15,5.4),(-3.6,13,5.4)):
        for k in range(n):q.add(rev([(2.1,0),(2.0,1),(1.2,1.9),(0,2.2)],10).xf(t=((k-(n-1)/2)*d,26+z,29.7)),'licht_hinten')
    q.add(tube([(-36,26+12.2,30.5),(36,26+12.2,30.5)],.8,8),'licht_hinten')
    for x in(-12,12):p.add(rev([(4,-.6),(4,.8),(2.6,1.8),(0,2)],16).xf(aim((0,-1,.25)),(x,8.8,17)),'glas');p.add(rev([(5.2,-1),(5.2,.4),(4,.6)],16).xf(aim((0,-1,.25)),(x,8.8,17)),'chrom')
    lichter(B,p,q)
@teil('ruecklicht','rue_eckig',S5E,bau='sr')
def _(B):
    """Kastenleuchte der 80er 112 x 80: schwarzer Topf, Chromrahmen, rote Haube mit Rillen und Rueckstrahlerfeld, unten klares Fenster"""
    p=heckplatte(60,58,20);o=ccw(rrect(112,80,9,8));p.add(cover(o,[(10,2),(3,3.4),(0,8),(-1,34),(-2.2,35),(-2.2,38),(1,38)],0,True),'plastik');p.add(ext(ccw(rrect(115,83,10,8)),36,41,1.4,[inset(o,1.6)],k=2),'chrom');i=ccw(rrect(107,75,7.5,8));q=P()
    q.add(ext(i,34,56,5.,k=4),'licht_hinten')
    for y in(25,18,-18,-25):q.add(ext(rrect(94,2.6,1.2),55.4,57.2,.8,k=1).xf(t=(0,y,0)),'licht_hinten')
    for x in range(-5,6):
        for y in(-9,0,9):q.add(ext(rrect(7.6,7.6,.8),55.6,57.4,1.2,k=1).xf(t=(x*8.4,y,0)),'licht_hinten')
    for x in(-46,46):p.add(rev([(0,57),(4,57),(4.4,56.4),(4.4,55)],18).xf(t=(x,0,0)),'schraube')
    p.add(ext(rrect(56,16,3),-1.4,.8,.5).xf(aim((0,-1,0),(0,0,1)),(0,-40.4,22)),'glas');B.an('frame',(p+q).xf(HR,HO))
# ================================================================ Blinker: Fusspunkte vorn an der Lampe, hinten am Haltewinkel
def bli_orte(B):
    s50=B.bike=='s50';v=(85.,405.,851.) if s50 else (105.,355.,758.)
    for g,s in((-1,'l'),(1,'r')):
        yield 'steer','__v'+s,V3([g*v[0],v[1],v[2]]),g,1
        yield 'frame','__h'+s,V3([g*39.,-895.5,602.]),g,-1
def gabelschelle(g):
    """geschlitzte Aluschelle am Gabelrohr (S51, Enduro)"""
    M=aim(unit((0,-.42,.907)),(0,1,0));p=P((rev([(16.2,-8),(20.4,-8),(21.2,-7.2),(21.2,7.2),(20.4,8),(16.2,8)],36,closed_prof=True),'gefraest',None));p.add(ext(rrect(11,14,2),18,30,.8,k=1).xf(aim((0,1,0),(0,0,1)),(0,0,0)),'gefraest');p.add(ext(rrect(1.6,15,.2),17,30.4,.1).xf(aim((0,1,0),(0,0,1)),(0,0,0)),'schwarz');p+=bolt(5,typ='inbus',washer=False).xf(aim((g,0,0)),(g*5.6,25,0));return p.xf(M,V3([g*85.,355.,758.]))
def blinker(B,f):
    """f() baut den Blinker im Rahmen x = nach aussen, y = Lichtrichtung, z oben; gespiegelt wird mit mir()"""
    for e,n,o,g,v in bli_orte(B):
        p=f().xf(np.diag([1.,1.,1.]))
        if g*v<0:p=p.mir().xf(np.diag([-1.,-1.,1.]) if v<0 else np.eye(3)) if g<0 else p.mir().xf(np.diag([-1.,-1.,1.]))
        elif g<0:p=p.xf(np.diag([-1.,-1.,1.]))
        p=p.xf(t=o);B.an(e,p+gabelschelle(g) if v>0 and B.bike!='s50' else p,n)
def stab(L,r=5.,m='schwarz'):
    """Gewindestab mit Kontermutter am Halter"""
    p=P((tube([(-9,0,0),(L,0,0)],r,14),m,None));p.add(hexa(11,5).xf(aim((1,0,0)),(1.,0,0)),'schraube');p.add(hexa(11,4.5).xf(aim((-1,0,0)),(-6.,0,0)),'schraube');return p
@teil('blinker','bli_mini',S5E,bau='sr')
def _(B):
    """kleiner Tropfen, 24 mm Durchmesser, auf kurzem Gummifuss"""
    def f():
        p=stab(10);p.add(rev([(0,8),(8.4,8),(9.2,9),(7.4,13),(6,17),(5.6,24),(6.4,30)],20).xf(aim((1,0,0))),'gummi');M=aim((0,1,0),(0,0,1));p.add(rev([(0,-25),(3,-24.4),(7,-20),(10,-12),(11.8,-3),(12.2,6),(12.2,8.6),(11.2,9)],30).xf(M,(38,0,0)),'schwarz');p.add(rev([(11.2,7.6),(11.2,10),(9.4,14),(5.6,16.6),(0,17.4)],30).xf(M,(38,0,0)),'blinker');return p
    blinker(B,f)
@teil('blinker','bli_led',S5E)
def _(B):
    """runde Serienform mit klarem Glas, dahinter orange Leuchtpunkte. mopedstore.de/Simson-S51-12V-LED-Blinker-im-Set-orange"""
    for q,e in(('vl','steer'),('vr','steer'),('hl','frame'),('hr','frame')):
        n='blinker__stock__'+q;K_=B.M[n];d=[x for x in K_.surf if x['mat']=='blinker'][0];V=d['V'];c=(V.min(0)+V.max(0))/2;v=1. if q[0]=='v' else -1.;t=V[:,1].min() if v>0 else V[:,1].max();O=V3([c[0],t,c[2]]);M=aim((0,v,0),(0,0,1));p=kopie(B,n,{'blinker':'glas'})
        s=P((rev([(0,.6),(37.4,.6),(37.4,3.6),(36,3.6),(35,1.6),(0,1.6)],44),'chrom',None))
        for r,k in((0,1),(12.5,6),(24,11),(33,15)):
            for i in range(k):a=i*2*math.pi/k;s.add(rev([(2.9,1.4),(2.7,4.6),(0,6.4)],7).xf(t=(r*math.cos(a),r*math.sin(a),0)),'blinker')
        p+=s.xf(M,O+V3([0,v*2.4,0]));B.an(e,p,'__'+q)
@teil('blinker','bli_lauf',S5E,bau='sr')
def _(B):
    """flacher Stab 88 x 14, acht Felder leuchten von innen nach aussen"""
    XZ_=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)
    def f():
        p=stab(8);p.add(rev([(0,6),(7.6,6),(8.2,7),(6.2,12),(5.4,20)],18).xf(aim((1,0,0))),'gummi');o=ccw(fillet([(16,-7),(92,-5.4),(104,0),(92,5.4),(16,7)],[4,6,3,6,4],20,True));p.add(ext(o,-7.4,8,2.2,k=2).xf(XZ_),'schwarz')
        for i in range(8):
            a,b=22+i*9.4,30.4+i*9.4;h=lambda x:np.interp(x,[18,92,102],[4.8,3.6,1.2]);p.add(ext(ccw(fillet([(a,-h(a)),(b,-h(b)),(b,h(b)),(a,h(a))],1.,24,True)),-10.2,-6.8,.9,k=1).xf(XZ_),'lauf',(i+.5)/8)
        return p
    blinker(B,f)
@teil('blinker','bli_enden',S5E,mit=['blinker__stock__hl','blinker__stock__hr'],folgt='griff',farbe=['#121214',.5,.3])
def _(B):
    """Blinker am Lenkerende: Alukopf 26 mm mit Leuchtring, hinten bleiben die Serienblinker. Bauart wie zt-tuning.de Koso Knight"""
    for s in'lr':
        a,d,L=griff_achse(B,s);p=P((rev([(10,-2),(12.6,-1.6),(13.4,-.6),(13.4,9),(12.4,9.8),(12.4,11)],40),'rot',None),(rev([(12.2,10.4),(13.2,11),(13.2,19),(12.2,19.8)],40),'blinker',None),(rev([(12.4,19.6),(13.4,20.4),(13.4,25),(11.4,28.4),(7,30),(0,30.4)],40),'rot',None))
        for i in range(3):p.add(rev([(13.2,2.2+i*2.4),(13.7,2.6+i*2.4),(13.7,3.4+i*2.4),(13.2,3.8+i*2.4)],40),'schraube')
        p.add(ext(circle(3.,6),29.8,30.8,.2),'schwarz');B.an('steer',p.xf(aim(d,(0,0,1)),a+d*(L+5.6)),'__v'+s)
# ================================================================ Schildhalter
def marken(B,o,v,u,eltern='frame',tiefer=26.):
    """Blech frei im Raum: v = Blickrichtung aufs Schild, u = oben. Rahmen fuer schildtraeger: x rechts, y = v, z = u"""
    B._kette(eltern);v=unit(V3(v,float));u=unit(V3(u,float)-v*(V3(u,float)@v));R=dirR(v,u)
    for n,q in(('schild',V3(o,float)),('schild_gross',V3(o,float)-u*tiefer)):B.N.append(Node(B.pre+'__'+n,eltern,q,R))
    return R
def senk(p,M,o,r=4.4):
    """Senkschraube zwischen Tragblech und Schild: flacher Teller, sonst schaut der Kopf durchs Schild; aussen sitzt die Mutter"""
    p.add(rev([(r,0),(r-.5,.35),(0,.4)],18).xf(aim(-M[:,1]),o),'schraube')
@teil('kennzeichen','ken_kurz',S5E,bau='sr')
def _(B):
    """kurzer Blechhalter: ein gekantetes Blech vom Haltewinkel hinter dem Ruecklicht nach unten"""
    o=V3([0,-962,440.]);M=schild_marken(B,o,14,tiefer=35.);p=schildtraeger(104,122).xf(M,o+M@V3([0,3.5,0]));w=lambda x,y,z:o+M@V3([x,y,z])
    p.add(band([w(0,6.4,-30),w(0,6.4,58),V3([0,-922,516]),V3([0,-914.6,556]),V3([0,-914.6,612])],44,2.2,(1,0,0),12),'schwarz')
    for z in(-20,34):
        for x in(-14,14):senk(p,M,w(x,1.,z));p+=bolt(5,typ='mutter').xf(aim(M[:,1]),w(x,7.5,z))
    for x in(-16,16):p+=bolt(6).xf(aim((0,1,0)),(x,-913.4,598))
    B.an('frame',p)
@teil('kennzeichen','ken_heck',S5E,bau='sr')
def _(B):
    """zwei gefraeste Arme schraeg nach hinten, Schild flach hinter dem Ruecklicht, eigene kleine Leuchte"""
    o=V3([0,-1006,418.]);M=schild_marken(B,o,34,tiefer=35.);p=schildtraeger(110,132).xf(M,o+M@V3([0,3.5,0]));w=lambda x,y,z:o+M@V3([x,y,z])
    for g in(-1,1):
        a=V3([g*27.,-896.,574.]);e=w(g*27,8,30);d=unit(e-a);n=np.cross((1.,0,0),d);L=np.linalg.norm(e-a);R=np.stack([d,n,np.cross(d,n)],1);k=[circle(4.6,16,(L*(.24+.19*i),0)) for i in range(4)]
        p.add(ext(ccw(fillet([(-9,-9),(L*.8,-6.5),(L+10,-6.5),(L+10,6.5),(L*.8,6.5),(-9,9)],[8,10,4,4,10,8],20,True)),-2.5,2.5,.6,k,k=1).xf(R,a),'schwarz');p+=bolt(6,typ='inbus').xf(aim((g,0,0)),a+V3([g*2.6,0,0]))
        f=w(g*22,5.2,30);p.add(ext(rrect(18,30,3),-1.2,1.2,.4).xf(np.stack([M[:,0],M[:,2],-M[:,1]],1),f),'schwarz')
        for z in(20,40):senk(p,M,w(g*20,1.,z));p+=bolt(4,typ='mutter',washer=False).xf(aim(M[:,1]),w(g*20,6.4,z))
    p.add(tube([(-26,-944,532),(26,-944,532)],5,14),'schwarz');kennleuchte(p,M,w(0,-12,75),58);p.add(band([w(0,5,60),w(0,5,72),w(0,-8,77)],18,2,(1,0,0),5),'schwarz');B.an('frame',p)
def am_traeger(B,m='schwarz'):
    """Mit Seitentraeger ist neben dem Reifen kein Platz (das Schild steckte im Koffer). Dafuer das zweite Blech: zwei Rohrschellen am hinteren Traegerrohr (x -186, y -812), Winkelblech, Schild hinter dem Koffer.
    bike_anbau.gd zeigt es statt des ersten, sobald gep_seite oder gep_seitenkoffer dran ist (Netz __traeger, Marken __traeger_schild...)"""
    o=V3([-186.,-872.,452.]);M=dirR((0,1,0),(0,0,1));B._kette('frame')
    for n,t in(('schild',0.),('schild_gross',35.)):B.N.append(Node(B.pre+'__traeger_'+n,'frame',o-V3([0,0,t]),M))
    p=schildtraeger(104,124,m=m).xf(M,o+M@V3([0,3.5,0]));x=-183.4;p.add(band([(x,-819,o[2]),(x,-863.6,o[2]),(x+48,-863.6,o[2])],96,2.4,(0,0,1),5),m)
    for z in(o[2]-34,o[2]+34):
        p.add(rev([(6.05,-7),(7.6,-7),(7.6,7),(6.05,7),(6.05,-7)],28).xf(aim((0,0,1)),(-186,-812,z)),'edelstahl');p.add(ext(rrect(20,14,3),-1.7,1.5,.5,k=1).xf(np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float),(-186.4,-827,z)),'edelstahl')
        p+=bolt(5,typ='mutter').xf(aim((1,0,0)),(x+1.2,-830,z));p+=bolt(5,typ='inbus',washer=False).xf(aim((-1,0,0)),(-188.1,-830,z));senk(p,M,(x+30,o[1]+1.,z));p+=bolt(5,typ='mutter').xf(aim((0,1,0)),(x+30,-862.4,z))
    B.an('frame',p,'__traeger')
@teil('kennzeichen','ken_seite',S5E,bau='sr')
def _(B):
    """Halter an der linken Achsmutter: Laserblech mit Langloechern, Schild steht neben dem Reifen und schaut schraeg nach hinten links"""
    A=B.ort('wheel_r');o=V3([-182,A[1]-86,A[2]+104]);v=unit(V3([.62,.78,-.10]));M=marken(B,o,v,(0,0,1),'swingarm',14.);p=schildtraeger(108,136).xf(M,o+M@V3([0,3.5,0]));w=lambda x,y,z:o+M@V3([x,y,z]);x0=-116.
    k=ccw(fillet([(-22,-22),(22,-22),(26,20),(-40,128),(-92,128),(-96,92),(-30,18)],[20,20,18,12,12,12,20],16,True));q=ext(k,0,4,.8,[circle(8,20),ccw(fillet([(-22,34),(-4,34),(-46,104),(-66,104)],6,18,True))],k=1);p.add(q.xf(np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float),(x0-4,A[1],A[2])),'schwarz')
    p.add(band([V3([x0-2,A[1]-66,A[2]+110]),V3([x0-3,A[1]-88,A[2]+110]),w(20,6.6,6),w(-26,6.6,6)],40,3,(0,0,1),8),'schwarz')
    for z in(-6,18):
        for x in(-16,10):senk(p,M,w(x,1.,z));p+=bolt(5,typ='mutter').xf(aim(M[:,1]),w(x,8.1,z))
    p+=bolt(14,typ='hex').xf(aim((-1,0,0)),(x0-4,A[1],A[2]));p.add(tube([(x0,A[1],A[2]),(-92,A[1],A[2])],10,20),'schraube');B.an('swingarm',p);am_traeger(B)
@teil('kennzeichen','ken_federbein',S5E)
def _(B):
    """Edelstahlblech hochkant hinter dem linken Federbein, Lasche unter der oberen Mutter. dumcke.de Kennzeichenhalter Federbeinaufnahme Edelstahl"""
    A=V3([-137.,-475,640]);o=V3([-172,-588,566.]);v=unit(V3([.86,.50,-.06]));M=marken(B,o,v,(0,0,1),'frame',10.);w=lambda x,y,z:o+M@V3([x,y,z]);p=P((ext(rrect(110,135,10),0,2,.5,[circle(3,10,(x,z)) for x in(-36,36) for z in(-54,54)],k=1).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)).xf(M,o+M@V3([0,3.5,0])),'edelstahl',None))
    p.add(band([A+[0,16,0],A+[0,-14,0],A+[-3,-40,-6],w(34,4.6,52),w(10,4.6,52)],30,2.4,(0,0,1),10),'edelstahl');p+=bolt(8).xf(aim((-1,0,0)),A+V3([-1.4,0,0]));p.add(rev([(4,0),(9,0),(9,3.2),(4,3.2)],24).xf(aim((-1,0,0)),A+V3([3.2,0,0])),'schraube')
    for x in(16,32):senk(p,M,w(x,1.5,52));p+=bolt(5,typ='mutter').xf(aim(M[:,1]),w(x,5.8,52))
    B.an('frame',p);am_traeger(B,'edelstahl')
# ================================================================ Gepaeck: alles steht auf den Bolzen der Serie (±75,-842,664) und den oberen Federbeinmuttern (±134,-475,640)
def lasche(p,g,x=74.):
    """unterer Fuss am Rahmenrohr hinten, dort sitzt sonst der Serientraeger"""
    p.add(rev([(4,-6),(13,-6),(13.6,-5.4),(13.6,5.4),(13,6),(4,6)],26,closed_prof=True).xf(aim((g,0,0)),(g*x,-842,664)),'chrom');p+=bolt(8).xf(aim((g,0,0)),(g*(x+6),-842,664));p.add(tube([(g*56,-842,664),(g*(x-5),-842,664)],8,16),'schwarz');p.add(tube([(g*60,-842,664),(g*60,-776,663)],7,14),'schwarz')
def traeger(p,z=812.,y0=-700.,y1=-1080.,b=104.,m='chrom'):
    """grosser Rohrtraeger ueber der Bank: Schleife, vier Stege, Streben aussen an der Bank vorbei zum Federbein und hinten zum Rahmen"""
    p.add(tube([(-b,y0,z),(-b,y1,z+6),(b,y1,z+6),(b,y0,z)],7,18,fil=48),m)
    for i in range(5):y=y0-34-i*(y0-y1-70)/4;q=z+(y0-y)*6/(y0-y1);p.add(tube([(-b,y,q),(b,y,q)],4.6,12),m)
    for g in(1,-1):
        p.add(tube([(g*b,y0+.5,z),(g*b,y0+26,z-2),(g*143,y0+66,z-34),(g*143,-520,676),(g*143,-475,640)],7,18,fil=30),m);p.add(rev([(4.2,-6),(12,-6),(12.6,-5.4),(12.6,5.4),(12,6),(4.2,6)],24,closed_prof=True).xf(aim((g,0,0)),(g*142,-475,640)),m);p+=bolt(8).xf(aim((g,0,0)),(g*148,-475,640));p.add(tube([(g*131,-475,640),(g*137,-475,640)],8,18),'schraube')
        p.add(tube([(g*b,-1000,z+4),(g*96,-930,z-50),(g*75,-842,664)],6,16,fil=40),m);lasche(p,g)
    return p
@teil('gepaeck','gep_sissy',S5E,bau='sr')
def _(B):
    """hohe Chromlehne mit Polster, steht auf den Bolzen des Serientraegers"""
    p=P();W=[(-77,-842,664),(-80,-846,700),(-98,-868,820),(-98,-925,1080),(98,-925,1080),(98,-868,820),(80,-846,700),(77,-842,664)];p.add(tube(W,8,20,fil=70),'chrom');p.add(tube([(-52,-874,845),(-52,-920,1040),(52,-920,1040),(52,-874,845)],6,16,fil=34),'chrom')
    for y,z,b in((-872.5,838,98),(-852,730,84)):p.add(tube([(-b,y,z),(b,y,z)],6,16),'chrom')
    for g in(1,-1):lasche(p,g,77.)
    n=unit((0,57,-260));R=aim(unit(np.cross((1.,0,0),n)),n);R=R if R[1,2]>0 else np.stack([-R[:,0],R[:,1],-R[:,2]],1);c=V3([0,-893,948.])
    p.add(ext(ccw(rrect(150,172,26,8)),8,42,13,k=6).xf(R,c),'sitz');p.add(ext(ccw(rrect(142,164,22,8)),5,9,1,k=1).xf(R,c),'plastik')
    for x in range(-2,3):p.add(tube(V3([(x*27,-74,41.2),(x*27,0,42.4),(x*27,74,41.2)])@R.T+c,1.1,6),'schwarz')
    p.add(tube([(-124,-820,668),(-116,-868,666),(-77,-842,664)],.01,3),'chrom') if False else None;B.an('frame',p)
def oben(B,o):B._kette('frame');B.N.append(Node(B.pre+'__oben','frame',V3(o,float)))   # Deckel: hierhin setzt bike_anbau.gd Antenne und Spoiler
def deckelschloss(p,x,y,z,b=54.):
    p.add(ext(ccw(rrect(b,34,6)),-1,6,1.6,k=2).xf(aim((0,-1,0),(0,0,1)),(x,y,z)),'schwarz');p.add(ext(ccw(rrect(b-18,9,3)),5,9,1.4,k=2).xf(aim((0,-1,0),(0,0,1)),(x,y,z+7)),'plastik');p.add(rev([(0,6),(4.4,6),(4.4,7.2),(0,7.4)],18).xf(aim((0,-1,0),(0,0,1)),(x,y,z-7)),'chrom')
@teil('gepaeck','gep_koffer',S5E,bau='sr')
def _(B):
    """Topcase 35 Liter auf langem Traeger: Unterschale, Deckel mit umlaufender Fuge, zwei Rueckstrahler, Schloss, Grundplatte"""
    p=traeger(P(),m='schwarz');o=V3([0,-915,822.]);p.add(ext(ccw(fillet([(-120,-128),(120,-128),(130,120),(-130,120)],26,12,True)),0,9,2,k=1).xf(np.eye(3),o),'plastik')
    u=ccw(fillet([(-176,-120),(-140,-166),(140,-166),(176,-120),(186,60),(150,150),(-150,150),(-186,60)],[40,40,40,40,60,50,50,60],12,True))
    def schale(H,m):
        p.add(loft([np.c_[u*k,np.full(len(u),z)] for z,k in H]).xf(np.eye(3),o),m)
    schale([(9,.80),(11,.86),(24,.94),(70,.985),(118,1.),(121,.99)],'plastik');schale([(121.6,.97),(127,.97)],'gummi');schale([(127.4,.995),(130,1.),(180,.985),(232,.93),(262,.83),(276,.66),(281,.40)],'plastik')
    for z,k in((112,1.012),(137,1.012)):q=np.c_[u*k,np.full(len(u),float(z))]+o;p.add(tube(np.r_[q,q[:1]],3.2,8),'schwarz')
    deckelschloss(p,0,o[1]-168,o[2]+122)
    for g in(-1,1):
        w=ccw(rrect(66,24,8));p.add(ext(w,-5,4.5,2,k=2).xf(aim(unit((g*.42,-1,0)),(0,0,1)),o+V3([g*112,-163,92])),'licht_hinten')
    p.add(tube([(-62,-1010,1098),(-58,-1010,1116),(58,-1010,1116),(62,-1010,1098)],5.5,12,fil=12),'schwarz') if False else None
    for x in(-70,70):
        for y in(-70,60):p+=bolt(6,typ='inbus').xf(np.eye(3),o+V3([x,y,9]))
    B.an('frame',p);oben(B,o+[0,-40,281])
@teil('gepaeck','gep_box',S5E,bau='sr',farbe=['#d8541c',0.,.75])
def _(B):
    """Thermobox 440 x 430 x 400 aus Planenstoff: Deckel mit Klett, eingefasste Kanten, Reflexstreifen, Griffschlaufen, Gurte um den Traeger"""
    p=traeger(P(),b=112.,y0=-690.,y1=-1100.,m='schwarz');c=V3([0,-932,828.]);k=np.eye(3);q=ccw(rrect(430,420,16,10));p.add(ext(ccw(rrect(400,380,12)),0,8,2,k=1).xf(k,c+[0,0,-3]),'plastik');p.add(ext(q,4,372,9,k=4).xf(k,c),'rot');p.add(ext(q*1.022,330,392,10,k=4).xf(k,c),'rot')
    for z,f in((9,1.0),(332,1.024),(388,1.012)):r=np.c_[q*f,np.full(len(q),float(z))]+c;p.add(tube(np.r_[r,r[:1]],3.4,8),'schwarz')
    for x in(-1,1):
        for y in(-1,1):p.add(tube([c+[x*212,y*207,14],c+[x*212,y*207,330]],3.2,8),'schwarz')
    for g,ax in((-1,0),(1,0),(-1,1)):
        d=(g,0,0) if ax==0 else (0,g,0);e=215. if ax==0 else 210.;M=aim(d,(0,0,1));p.add(ext(ccw(rrect(380,26,2)),-.6,.7,.2).xf(M,c+V3(d)*e+[0,0,84]),'dekorw')
    M=aim((0,-1,0),(0,0,1));p.add(ext(ccw(rrect(90,120,8)),-1,3.2,1.2,k=1).xf(M,c+[0,-214,318]),'schwarz')
    for g in(-1,1):
        p.add(band([c+[g*213,-60,262],c+[g*230,-52,238],c+[g*230,52,238],c+[g*213,60,262]],28,3,(0,0,1),10),'schwarz')
        for y in(-120,110):p.add(band([c+[g*200,y,3],c+[g*217.4,y,6],c+[g*217.4,y,330]],30,1.6,(0,1,0),2),'schwarz')
        p.add(band([c+[g*96,y_,3] if 0 else c+[g*96,-206,-2],c+[g*96,-213,6],c+[g*96,-213,322]],30,1.8,(1,0,0),2) if (y_:=0) is not None else None,'schwarz');p.add(ext(ccw(rrect(40,30,4)),0,6,1.6,k=1).xf(M,c+[g*96,-214,200]),'plastik')
    B.an('frame',p);oben(B,c+[0,0,392])
@teil('gepaeck','gep_kurz',S5E)
def _(B):
    """kurzer Enduro-Buegel in Chrom, 260 lang, zwei Querstreben. mopedstore.de/Kurzer-Enduro-Gepaecktraeger-verchromt-S50-S51"""
    p=P();p.add(tube([(-77,-842,664),(-79,-858,690),(-92,-884,708),(-92,-1040,722),(92,-1040,722),(92,-884,708),(79,-858,690),(77,-842,664)],7,18,fil=44),'chrom')
    for y in(-900,-965):z=708+(-884-y)*.09;p.add(tube([(-92,y,z),(92,y,z)],5,14),'chrom')
    for x in(-36,36):p.add(tube([(x,-900,710),(x,-1040,722)],4,12),'chrom')
    for g in(1,-1):lasche(p,g,77.)
    B.an('frame',p)
@teil('gepaeck','gep_sbag',S5E,mit=['gepaeck__stock'])
def _(B):
    """dreieckige Werkzeugtasche aus Kunstleder vor dem linken Federbein, zwei Riemen ums Rahmenrohr. akf-shop.de S-Bag Werkzeugtasche Kunstleder"""
    p=P();R=np.stack([(0,1,0),(0,0,1),(1,0,0)],1).astype(float);o=ccw(fillet([(-474,408),(-312,402),(-436,590),(-452,590)],[20,22,12,12],10,True));C=V3([o.mean(0)[0],o.mean(0)[1]]);x0,x1=-134.,-78.
    p.add(loft([np.c_[C+(o-C)*k,np.full(len(o),z)] for z,k in((x0,.80),(x0+3,.90),(x0+9,.965),(x0+18,.995),((x0+x1)/2,1.),(x1-12,.99),(x1-4,.95),(x1,.86))]).xf(R),'sitz')
    for z in(x0+17,x1-10):q=np.c_[C+(o-C)*1.004,np.full(len(o),z)]@R.T;p.add(tube(np.r_[q,q[:1]],1.7,7),'gummi')
    a,b=V3([0,-350,436.]),V3([0,-436,560.]);d=unit(b-a);p.add(ext(ccw(rrect(150,9,2)),0,1.8,.4).xf(np.stack([d,np.cross((-1,0,0),d),(-1,0,0)],1).astype(float),(a+b)/2+[x0-.6,-16,-8]),'schwarz');p.add(tube([(a+b)/2+[x0-3,-16,-8]-d*70,(a+b)/2+[x0-3,-16,-8]+d*70],1.5,8),'schraube');p.add(ext(rrect(7,20,2),0,1.6,.4).xf(np.stack([(0,1,0),(0,0,1),(-1,0,0)],1).astype(float).T.T if 0 else aim((-1,0,0),(0,0,1)),(a+b)/2+[x0-3,-16,-22]+d*66),'schraube')
    st=lambda t:V3([-84,-322,470.])*(1-t)+V3([-113,-430,606.])*t;ax=unit(st(1)-st(0));M=aim(ax,(1,0,0))
    for t in(.18,.66):p.add(rev([(11.4,-10),(13.6,-10),(13.6,10),(11.4,10)],24,closed_prof=True).xf(M,st(t)),'sitz');p.add(ext(rrect(16,24,2),0,3,.6).xf(aim((-1,0,0),ax),st(t)+[-12.6,0,0]),'schraube');p.add(band([st(t)+[0,0,-12.6],st(t)+[6,-24,-14]],20,2.4,ax,3),'sitz')
    B.an('frame',p)
@teil('spoiler','spo_klein',S5E,bau='sr')
def _(B):
    """kleine Lippe hinter der Bank auf zwei Blechhaltern, die am Rahmenende verschraubt sind"""
    p=P();n=25;Q=[]
    for i in range(n):
        x=(i/(n-1)*2-1)*104.;k=abs(x)/104.;h=10*k**3;t=1-.45*k**4;Q.append(np.c_[np.full(14,x),[(-824-26*0-a*86*t-6*k*k) for a in(0,.12,.35,.65,.9,1.,1.,.97,.88,.65,.4,.2,.05,0)],[814+h+b for b in(1,4,8,14,23,28,30,29.4,19,8.4,3,-.6,-2.4,-1.4)]])
    g=loft([q for q in Q]);p.add(g,'lack')
    for g in(-1,1):
        p.add(band([(g*68,-768,650),(g*68,-806,650),(g*68,-811,668),(g*68,-811,790),(g*68,-832,812),(g*68,-868,816)],16,2.6,(1,0,0),9),'schwarz');p+=bolt(6).xf(aim((0,0,-1)),(g*68,-778,648))
        for y in(-842,-862):p+=bolt(5,typ='inbus').xf(aim((0,0,-1)),(g*68,y,812.6))
    B.an('frame',p)
# ================================================================ Verkleidung: Schalen als dickes Blech aus einem Punktgitter
def haut(Q,d=3.,innen=None,ring=False):
    """Schale mit Dicke d aus Gitter Q (n,m,3); innen = Punkt oder Achse auf der Innenseite, ring = zweite Richtung geschlossen"""
    Q=np.asarray(Q,float);n,m=Q.shape[:2];du=np.gradient(Q,axis=0);dv=(np.roll(Q,-1,1)-np.roll(Q,1,1)) if ring else np.gradient(Q,axis=1);N=np.cross(du,dv);N/=np.maximum(np.linalg.norm(N,axis=2,keepdims=True),1e-9);C=Q.reshape(-1,3).mean(0) if innen is None else V3(innen,float)
    vor=((Q-C)*N).sum()>0;N=N if vor else -N;V=np.concatenate([Q.reshape(-1,3),(Q-N*d).reshape(-1,3)]);I=np.arange(n*m).reshape(n,m);M=m if ring else m-1;T=[]
    a,b,c,e=I[:-1,:][:,range(M)],I[1:,:][:,range(M)],I[1:,:][:,[(j+1)%m for j in range(M)]],I[:-1,:][:,[(j+1)%m for j in range(M)]]
    f=np.concatenate([np.stack([a,b,c],2).reshape(-1,3),np.stack([a,c,e],2).reshape(-1,3)]);f=f if vor else f[:,::-1];T+=[f,f[:,::-1]+n*m]
    def rand(L,zu):
        L=np.asarray(L);A,B_=(L,np.roll(L,-1)) if zu else (L[:-1],L[1:]);return np.concatenate([np.stack([A,A+n*m,B_+n*m],1),np.stack([A,B_+n*m,B_],1)])
    for L,zu,s_ in((I[0],ring,1),(I[-1],ring,-1))+(() if ring else ((I[:,0],False,-1),(I[:,-1],False,1))):r=rand(L,zu);T.append(r if (s_>0)==vor else r[:,::-1])
    return clean(Geo(V,np.concatenate(T)))
def randwulst(P_,r=2.2,m='schwarz',zu=False):P_=np.asarray(P_);return P((tube(np.r_[P_,P_[:1]] if zu else P_,r,8),m,None))
def lampenmitte(B):
    V=alle_punkte(B.M['scheinwerfer__stock'],('glas','licht_vorn','chrom'));V=V[abs(V[:,0])<76];return V3([0,V[:,1].max(),(V[:,2].min()+V[:,2].max())/2]),(V[:,2].max()-V[:,2].min())/2
def polar(c,rh,umriss,n=72,m=15,bauch=1.9,lippe=9.):
    """Schale um ein rundes Loch: c = Mitte, rh = Lochradius, umriss = Punkte (x,z zur Mitte, y absolut). Winkelrichtung geschlossen"""
    U=spline(V3(umriss),240,True);w=np.unwrap(np.arctan2(U[:,1],U[:,0]));w=w if w[-1]>w[0] else w[::-1];U=U if np.unwrap(np.arctan2(U[:,1],U[:,0]))[-1]>np.arctan2(U[0,1],U[0,0]) else U[::-1];t=np.linspace(w[0],w[0]+2*math.pi,n,endpoint=False);W=np.r_[w,w[0]+2*math.pi];K_=np.r_[U,U[:1]];u=np.stack([np.interp(t,W,K_[:,j]) for j in range(3)],1)
    Q=[np.stack([c[0]+rh*np.cos(t),np.full(n,c[1]-lippe),c[2]+rh*np.sin(t)],1)]
    for s_ in np.linspace(0,1,m):
        x=(rh+1.5)*np.cos(t)*(1-s_)+u[:,0]*s_;z=(rh+1.5)*np.sin(t)*(1-s_)+u[:,1]*s_;Q.append(np.stack([c[0]+x,c[1]+(u[:,2]-c[1])*s_**bauch,c[2]+z],1))
    return np.stack(Q,0)
@teil('verkleidung','vkl_cockpit',S5E,bau='sr',mit=['verkleidung__ohne'])
def _(B):
    """Lampenverkleidung in Tankfarbe mit rundem Ausschnitt und getoenter Scheibe, vier Alustreben an den Gabelrohren"""
    c,r=lampenmitte(B);c=c+V3([0,2,0]);rh=r+4;s50=B.bike=='s50';b=max(rh+26,118.);u=[(0,-rh-(8 if s50 else 24),402 if s50 else 392),(62,-rh-(6 if s50 else 18),399 if s50 else 389),(b-16,-rh+(12 if s50 else 6),386 if s50 else 378),(b+18,-26,350),(b+30,24,330 if s50 else 324),(b+27,66,336 if s50 else 315),(b+8,96,344 if s50 else 322),(74,112,370 if s50 else 362),(0,118,398)];lf=.45 if B.bike=='s51e' else .8
    u=u+[(-x,z,y) for x,z,y in u[-2:0:-1]];Q=polar(c,rh,u);p=P((haut(Q,3.2,(0,200,c[2]),True),'lack',None));p+=randwulst(Q[-1],2.4,zu=True);p.add(tube(np.r_[Q[1]+[0,1,0],Q[1][:1]+[0,1,0]],2.6,8),'schwarz')
    E_=Q[-1];o=E_[(E_[:,2]>c[2]+84)];o=o[np.argsort(o[:,0])];o=resample(o,27);k=np.linspace(-1,1,27);S_=[]
    for t in np.linspace(0,1,12):
        x=o[:,0]*(1-.24*t**1.8);z=o[:,2]-14*(1-t)+t*(146-34*k**2-40*k**8);y=o[:,1]+5-lf*(t*66+t*t*26)+26*np.sin(t*math.pi)*(1-k*k);S_.append(np.stack([x,y,z],1))
    S_=np.stack(S_,0);p.add(haut(S_,2.6,(0,150,c[2])),'plexi');p+=randwulst(np.r_[S_[:,0],S_[-1],S_[::-1,-1]],1.9)
    for i in(2,8,13,18,24):n=unit((0.,1.,.25));p+=bolt(5,typ='inbus').xf(aim(n),S_[1,i]+n*.6)
    for g in(-1,1):
        for z,za in((812.,-10.),(868.,46.)):
            a=gabelring(p,z,g,(g,.25,0));i=np.argmin(np.abs(Q[-3,:,2]-(c[2]+za))+1e3*(Q[-3,:,0]*g<0));e=Q[-3,i]-[g*4,2,0];p.add(tube([a-[g*3,0,0],a+(e-a)*.5+[0,6,0],e],4,12,fil=14),'gefraest');q=unit(V3([g*.75,.6,0]));p+=bolt(5,typ='inbus').xf(aim(q),Q[-3,i]+q*.4)
    B.an('steer',p)
@teil('verkleidung','vkl_windschild',S5E,bau='sr')
def _(B):
    """klare Tourenscheibe 430 breit, 400 hoch, unten Ausschnitt fuer die Lampe, zwei Chromstangen an Schellen am Gabelrohr"""
    c,r=lampenmitte(B);zu=c[2]+r+10;k=np.linspace(-1,1,37);Q=[];y0=c[1]+8
    for t in np.linspace(0,1,22):
        z=zu-46+t*430;w=np.interp(z-zu,[-46,0,70,180,300,384],[186,206,214,212,196,168]);x=k*w;aus=np.clip((r+26)**2-x**2,0,None)**.5;zz=z+(1-t)**2.2*np.maximum(0,aus-14)*1.0 if t<.999 else z;zz=zz-(np.abs(k)**5)*62*t**3;Q.append(np.stack([x,y0-(zz-zu)*.30-x*x/980.,zz],1))
    Q=np.stack(Q,0);p=P((haut(Q,3.4,(0,150,1000)),'glas',None));p+=randwulst(np.r_[Q[0],Q[1:,-1],Q[-1,::-1][1:],Q[::-1,0][1:-1]],2.5,zu=True)
    ort=lambda x,z:Q.reshape(-1,3)[np.argmin(((Q.reshape(-1,3)-[x,0,z])**2)[:,[0,2]].sum(1))]
    for g in(-1,1):
        a=gabelring(p,812.,g,(g,.5,0),'chrom');b=ort(g*120.,zu+34);d=ort(g*120.,zu+150);p.add(tube([a-[g*3,2,0],a+[g*10,22,6],b+[0,-20,-46],b+[0,-9,0],d+[0,-9,0],d+[0,-9,14]],5,14,fil=26),'chrom')
        for q in(b,d):n=unit((g*.24,1,.30));p.add(rev([(0,-9),(7,-9),(7,-3.6),(0,-3.6)],18).xf(aim(n),q),'gummi');p+=bolt(6).xf(aim(n),q+n*.6)
    B.an('steer',p)
@teil('scheinwerfer','lic_maske',S5E,bau='sr')
def _(B):
    """Supermoto-Maske mit eckiger Lampe, vier Gummibaender um die Gabelrohre"""
    s50=B.bike=='s50';c=V3([0,452,842.]);rx,rz=58.,36.;n=80;t=np.linspace(-math.pi/2,1.5*math.pi,n,endpoint=False)
    h=[(52,-70,398),(92,-46,380),(116,6,354),(121,60,340),(100,112,338),(66,148,346)];
    q=[(-52,-70)]+[(x,z) for x,z,_ in h]+[(-x,z) for x,z,_ in h[::-1]][:-1];o2=ccw(fillet(q,[14,20,26,30,22,16,16,22,30,26,20,14][:len(q)] if len(q)<13 else 20,8,True));o2=resample(np.r_[o2,o2[:1]],361)[:-1];yy=np.interp(o2[:,1],[-70,-46,6,60,112,148],[398,380,354,340,338,346])+np.clip(1-abs(o2[:,0])/70,0,1)**2*np.where(o2[:,1]>60,10,8)+(38*np.clip((o2[:,1]-88)/36,0,1)*np.clip((78-abs(o2[:,0]))/22,0,1) if s50 else 0);w=np.unwrap(np.arctan2(o2[:,1]-20,o2[:,0]));K_=np.c_[o2,yy];K_=np.r_[K_,K_[:1]];W=np.r_[w,w[0]+2*math.pi];w0=W[0];U=np.stack([np.interp((t+.013-w0)%(2*math.pi)+w0,W,K_[:,j]) for j in range(3)],1);t=t+.013
    e=4.;H=np.stack([rx*np.sign(np.cos(t))*abs(np.cos(t))**(2/e),rz*np.sign(np.sin(t))*abs(np.sin(t))**(2/e)],1);Q=[np.stack([H[:,0]*.97,np.full(n,c[1]-14),c[2]+H[:,1]*.97],1)]
    for s_ in np.linspace(0,1,15):Q.append(np.stack([H[:,0]*(1-s_)+U[:,0]*s_,c[1]-4*abs(H[:,0]/rx)**2*(1-s_)+(U[:,2]-c[1])*(.16*s_+.84*s_**3.0),c[2]+H[:,1]*(1-s_)+U[:,1]*s_],1))
    Q=np.stack(Q,0);p=P((haut(Q,3.,(0,250,c[2]+20),True),'lack',None));p+=randwulst(Q[-1],1.6,'plastik',zu=True)
    f=np.stack([H[:,0]*.965,H[:,1]*.965],1);M=aim((0,1,0),(0,0,1));q=f*[-1,1];p.add(ext(ccw(q),-46,-42,1.6,k=1).xf(M,c),'plastik');p.add(ext(ccw(q),-43,-11,.6,[ccw(q*.93)],k=1).xf(M,c),'plastik');p.add(ext(ccw(q*.93),-13,-6.,2.2,k=3).xf(M,c),'glas')
    for x in(-27.,27.):p.add(rev([(0,-40),(9,-38),(17,-33),(22.5,-24),(24,-14.6),(24.6,-14.6),(24.6,-12)][::-1],36).xf(M,c+[x,0,0]),'licht_vorn');p.add(rev([(5,-41),(5,-30),(8,-30),(11,-26),(11,-22),(7,-18),(0,-16.6)],26).xf(M,c+[x,0,0]),'glas')
    p.add(tube([c+[0,-44,0],c+[0,-70,-10],c+[0,-96,-40]],6,10),'gummi')
    for g in(-1,1):
        for z in(792.,846.):
            i=np.argmin(np.abs(Q[-2,:,2]-z)+1e3*(Q[-2,:,0]*g<0));k=Q[-2,i];o=gabel(z,g);d=unit((0,-.42,.907));R=aim(d,(0,1,0));
            e1=k+[g*1.,-6,0];ax=[o+V3([g*18.6*math.sin(w_),18.6*math.cos(w_)*.93,-18.6*math.cos(w_)*-.38*0]) for w_ in np.linspace(.35,2*math.pi-.35,26)];pf=np.r_[[e1],V3(ax),[k+[-g*16,-8,0]]];p.add(band([V3(x_) for x_ in pf],17,3,d,40),'gummi')
            n_=unit((g*.8,.6,0));p.add(rev([(0,-7),(5.6,-7),(5.6,1.4),(4.6,3),(0,3.2)],20).xf(aim(n_),k),'plastik')
    B.an('steer',p)
@teil('verkleidung','vkl_bug',S5E,bau='sr')
def _(B):
    """Bugspoiler: geschlossener Kiel unter dem Motor, Nase vor dem Kruemmer, zwei Lufteinlaesse mit Gitter, vier Halter am Motor"""
    E=B.bike=='s51e'      # hochgezogener Kruemmer: die Wanne bleibt darunter, ohne Lufteinlaesse
    p=P();h=spline(V3([(-176,-96,0),(-182,-20,0),(-176,60,0),(-152,140,0),(-104,198,0),(-46,222,0),(0,228,0),(46,222,0),(104,198,0),(152,140,0),(176,60,0),(182,-20,0),(176,-96,0)]),97);o=np.interp(h[:,1],[-96,-40,10,50,90,140,192,228],[200,202,206,212,219,224,227,227] if E else [200,204,212,238,300,342,356,358]);v=[(0,1.,1.,0),(.04,1.004,1.,.05),(.25,1.,.985,.30),(.45,.965,.955,.54),(.62,.90,.905,.74),(.76,.80,.83,.89),(.87,.66,.72,.97),(.95,.45,.52,1.),(1,.0,.30,1.)];w=np.linspace(0,1,21);f=[np.interp(w,[q[0] for q in v],[q[i] for q in v]) for i in(1,2,3)];Q=[]
    for i in range(21):
        k=158+18*np.clip((h[:,1]-60)/186,0,1)**2;Q.append(np.stack([h[:,0]*f[0][i],-96+(h[:,1]+96)*f[1][i],o+(k-o)*f[2][i]],1))
    Q=np.stack(Q,0)
    if E:Q[...,1]-=.17*np.maximum(Q[...,1]-60,0)      # Nase kuerzer: der Schmutzfaenger kommt beim Einfedern bis hierher
    p.add(haut(Q,3.2,(0,60,300)),'lack');p+=randwulst(Q[0],2.2)
    for g in() if E else(-1,1):
        i=48+g*11;m=Q[6,i];n=unit(np.cross(Q[6,i+2]-Q[6,i-2],Q[8,i]-Q[4,i]));n=n if n[1]>0 else -n;M=aim(n,(0,0,1));u=ccw(fillet([(-30*g,-20),(26*g,-20),(34*g,20),(-22*g,20)],7,20,True));p.add(ext(u,-5,2.0,.8,[ccw(fillet([(-25*g,-15.5),(23*g,-15.5),(28.6*g,15.5),(-18.6*g,15.5)],5,20,True))],k=2).xf(M,m),'plastik');p.add(ext(ccw(fillet([(-25*g,-15.5),(23*g,-15.5),(28.6*g,15.5),(-18.6*g,15.5)],5,20,True)),-1.6,.9,.2).xf(M,m),'schwarz')
        for x in range(-3,4):p.add(tube([m+M@V3([x*7+3*g,-15.5,1.4]),m+M@V3([x*7+3*g,15.5,1.4])],1.,6),'stahl')
        for z in(-7.,7.):p.add(tube([m+M@V3([-22*g-z*.1,z,1.4]),m+M@V3([26*g,z,1.4])],1.,6),'stahl')
    for g in(-1,1):
        for a,z in((V3([g*66,84,207]) if E else V3([g*80,108,312]),196. if E else 318.),(V3([g*54,-76,212]),178.)):
            j=np.argmin(((Q[:8]-[g*175,a[1],z])**2).sum(2));e=Q[:8].reshape(-1,3)[j];n=unit((g,.0 if a[1]<0 else .35,.1));p.add(band([a+[-g*2,0,0],a+[g*14,0,0],e-n*22,e-n*3.4] if a[1]>0 and not E else [a+[-g*2,0,0],a+[g*9,0,0],a+[g*15,0,-37],V3([g*140,a[1],172]),e-n*3.4],18,2.6,(0,1,0),10),'schwarz');p+=bolt(6,typ='inbus').xf(aim(n),e+n*.6);p+=bolt(8).xf(aim((0,0,-1)),a+[0,0,-2])
    B.an('frame',p)
KIEL=None
@teil('verkleidung','vkl_voll',S5E,bau='sr',aus=['scheinwerfer__']+['blinker__%s__v'%i for i in('stock','bli_mini','bli_led','bli_lauf','bli_rauch','bli_enden')])
def _(B):
    """Vollverkleidung fest am Rahmen: Kanzel mit eigenem Scheinwerfer, getoente Scheibe, zwei Seitenteile, Halterohr am Steuerkopf, Blinker buendig in den Flanken"""
    c=V3([0,506,846.]);rh=78.;u=[(0,-112,466),(66,-111,456),(128,-106,412),(164,-72,346),(174,-10,306),(168,46,296),(142,88,334),(84,112,388),(0,120,424)];u=u+[(-x,z,y) for x,z,y in u[-2:0:-1]]
    Q=polar(c,rh,u,n=72,m=9,bauch=2.5,lippe=10.);p=P((haut(Q,3.2,(0,240,c[2]),True),'lack',None));p+=randwulst(Q[-1],2.2,zu=True)
    M=aim((0,1,0),(0,0,1));p.add(rev([(0,-60),(30,-57),(58,-43),(73,-20),(76,-4),(76,2),(73,2),(71,-6),(55,-37),(28,-50),(0,-52)],28).xf(M,c-[0,8,0]),'licht_vorn');p.add(rev([(76,-6),(80,-6),(80,3),(77.5,5.5),(74,5.5),(74,2)],36,closed_prof=True).xf(M,c-[0,8,0]),'chrom');p.add(rev([(0,9),(40,7.2),(74,1.6),(74,-.6),(0,-.6)],36).xf(M,c-[0,8,0]),'glas');p.add(rev([(0,-62.4),(17,-62.2),(24,-61.4),(35,-59),(62,-46),(76.5,-23),(79,-5),(79,1)],26).xf(M,c-[0,8,0]),'plastik')      # Gehaeuse: der Fahrer schaut von hinten darauf
    E_=Q[-1];o=E_[E_[:,2]>c[2]+78];o=o[np.argsort(o[:,0])];o=resample(o,27);k=np.linspace(-1,1,27);S_=[]
    for t in np.linspace(0,1,13):S_.append(np.stack([o[:,0]*(1-.52*t),o[:,1]+5-(t*30+t*t*20)*(1-k**4)+30*t*k**6+22*np.sin(t*math.pi)*(1-k*k),o[:,2]-14*(1-t)+t*(172-40*k**2-60*k**8)],1))
    S_=np.stack(S_,0);p.add(haut(S_,2.6,(0,150,c[2])),'plexi');p+=randwulst(np.r_[S_[:,0],S_[-1],S_[::-1,-1]],1.9)
    for i in(2,8,13,18,24):n=unit((0.,1.,.3));p+=bolt(5,typ='inbus').xf(aim(n),S_[1,i]+n*.6)
    # Seitenteile: hinten senkrechte Kante, vorn der Bogen ums Vorderrad, unten eingezogen bis unter den Motor
    Z0=np.r_[np.linspace(806,372,14),356,np.linspace(330,158,8)];s_=np.linspace(0,1,15);bei=lambda z:int(np.argmin(abs(Z0-z)))
    for g in(-1,1):
        R=[]
        for z in Z0:
            yv=np.interp(z,[158,240,330,420,520,620,690,735,770,806],[222,240,262,284,308,346,386,398,380,350]);yh=np.interp(z,[158,188,226,262,300,400,520,620,700,760,806],[-76,-70,12,62,72,86,106,128,166,204,240]);x=np.interp(z,[158,172,196,240,330,470,600,700,770,812],[112,150,176,187,187,184,179,174,170,167])+6*np.exp(-((z-470)/30)**2)-5*np.exp(-((z-405)/34)**2);y=yh+(yv-yh)*s_;e=np.interp(z,[158,240,400,500,620,735,806],[50,58,50,38,24,44,6]);R.append(np.stack([g*(x-e*s_**2.6-5*(1-s_)**4),y,z+52*np.sin(math.pi*(806-z)/648)*(s_-.45)],1))
        R=np.stack(R,0);i=bei(372);p.add(haut(R[:i+1],3.2,(0,150,520)),'lack');p.add(haut(R[i:i+2],3.2,(0,150,520)),'dekorw');p.add(haut(R[i+1:],3.2,(0,150,520)),'plastik');p+=randwulst(np.r_[R[0],R[1:,-1],R[-1,::-1][1:],R[::-1,0][1:-1]],2.1,zu=True)
        for i,(t,q) in enumerate([(bei(q_),7) for q_ in(690,650,610,570)]):                                     # Kiemen: vier schwarze Schlitze mit Rand
            m=R[t,q];n=unit(np.cross(R[t,q+1]-R[t,q-1],R[t+1,q]-R[t-1,q]));n=n if n[0]*g>0 else -n;M2=aim(n,(0,0,1));w_=52.-i*3;f=ccw(fillet([(-w_,-6),(w_,-6),(w_-6,6),(-w_-4,6)],4.5,18,True));p.add(ext(f,-3.6,1.6,.7,[ccw(fillet([(-w_+4,-3.4),(w_-4,-3.4),(w_-8,3.4),(-w_,3.4)],2.4,14,True))],k=1).xf(M2,m),'plastik');p.add(ext(ccw(fillet([(-w_+4,-3.4),(w_-4,-3.4),(w_-8,3.4),(-w_,3.4)],2.4,14,True)),-1.6,.7,.2).xf(M2,m),'schwarz')
        for t,q in((1,3),(2,12),(bei(560),2),(bei(208),3),(bei(208),12),(bei(405),12)):
            m=R[t,q];n=unit(np.cross(R[t,q+1]-R[t,q-1],R[t+1,q]-R[t-1,q]));n=n if n[0]*g>0 else -n;p+=bolt(6,typ='inbus').xf(aim(n),m+n*.6)
        i_=int(np.argmin(((Q-[g*158,384,c[2]-6])**2).sum(2)));j_,k_=np.unravel_index(i_,Q.shape[:2]);j_=min(max(j_,1),8);m=Q[j_,k_];n=unit(np.cross(Q[j_,(k_+1)%72]-Q[j_,k_-1],Q[j_+1,k_]-Q[j_-1,k_]));n=n if n[0]*g>0 else -n
        t_=unit(V3([0,1,0])-n*n[1])*g;M3=np.stack([t_*g,np.cross(n,t_*g),n],1);f=ccw(fillet([(-34,-12),(26,-15),(38,0),(26,13),(-34,10)],6,24,True));M3=M3 if np.linalg.det(M3)>0 else np.stack([-t_*g,np.cross(n,-t_*g),n],1);p.add(ext(f,-5,2.2,.9,k=1).xf(M3,m),'plastik');p.add(ext(f*.86,1.4,6.4,2.4,k=3).xf(M3,m),'blinker')
        # Halterohre: Kanzel zum Steuerkopf, Seitenteil zum Rahmenrohr und zum Rastenrohr
        p.add(tube([V3([g*30,256,770]),V3([g*60,236,772]),V3([g*140,226,768]),R[2,2]-[g*3,0,0]],7,14,fil=24),'schwarz');p.add(tube([V3([g*26,-76,196]),V3([g*52,-70,172]),V3([g*110,-16,164]),R[-2,2]-[g*3,0,0]],6,12,fil=16),'schwarz')
        e=Q[5,int(np.argmin(((Q[5]-[g*96,440,790])**2).sum(1)))];p.add(tube([V3([0,444,772]),V3([g*50,446,772]),e-[g*2,3,0]],6,12,fil=20),'schwarz')
    p.add(rev([(31.5,-14),(35.5,-14),(36.5,-13),(36.5,13),(35.5,14),(31.5,14)],36,closed_prof=True).xf(aim((0,-.42,.907)),V3([0,268,768])),'schwarz')
    z=np.linspace(-1,1,25);U_=[]                                                                      # Kiel zwischen den Seitenteilen
    for q in np.linspace(0,1,14):U_.append(np.stack([z*(107+5*(1-(1-q)**4)-50*q**2.6),np.full(25,-76+316*q),158-8*(1-z*z)],1))
    p.add(haut(np.stack(U_,0),3.2,(0,100,400)),'plastik');B.an('frame',p)
@teil('kotfluegel','kot_enduro',S5E,bau='sr',mit=['kotfluegel__enduro__h'],farbe=['#d9d9d3',0.,.42])
def _(B):
    """hoher Kunststoff-Kotfluegel unter der unteren Gabelbruecke, Traegerblech mit vier Schrauben"""
    y=np.linspace(0,1,40);W=spline(V3([(0,222,634),(0,290,668),(0,356,682),(0,450,694),(0,560,698),(0,670,690),(0,775,672),(0,862,668)]),40);k=np.linspace(-1,1,29);Q=[]
    for i,t in enumerate(y):
        b=np.interp(t,[0,.12,.22,.37,.50,.62,.78,.93,1],[44,51,54,54,67,70,64,46,30]) if B.bike=='s51e' else np.interp(t,[0,.12,.3,.55,.78,.93,1],[44,56,66,70,64,46,30]);h=np.interp(t,[0,.15,.5,.8,.94,1],[20,30,34,26,12,6]);a=np.abs(k);d=unit(W[min(i+1,39)]-W[max(i-1,0)]);n=V3([0,-d[2],d[1]]);x=np.sign(k)*b*np.minimum(1,a/.80)**.95*(1+.05*np.clip((a-.8)/.2,0,1));z=-h*np.clip((a-.62)/.38,0,1)**1.5-4*a*a+5*np.exp(-(k/.16)**4)*np.interp(t,[0,.1,.9,1],[0,1,1,0]);Q.append(W[i]+np.outer(x,(1,0,0))+np.outer(z,n))
    Q=np.stack(Q,0);p=P((haut(Q,3.,(0,560,300)),'rot',None))
    p.add(ext(ccw(fillet([(-52,-26),(52,-26),(52,30),(-52,30)],8,20,True)),0,4,.8,k=1).xf(t=(0,352,690)),'schwarz')
    for g in(-1,1):
        for q in(334,372):p.add(rev([(0,0),(8,0),(8,18),(0,18)],18).xf(t=(g*40,q,692)),'schwarz');p+=bolt(6).xf(aim((0,0,-1)),(g*40,q,np.interp(q,[334,372],[676,681])-3.4))
    p.add(rev([(3.4,-5),(8.4,-5),(9.4,-2),(6.6,0),(9.4,2),(8.4,5),(3.4,5)],20,closed_prof=True).xf(aim((-.05,.42,.9)),(0,341,683)),'gummi')      # Tuelle fuer den Bremszug
    B.an('steer',p,'__v')
def sbuegel(B,m,r):
    """Sturzbuegel: je Seite ein gebogenes Rohr vom Rahmenrohr hinter dem Steuerkopf ums Knie bis zum Rastenrohr, Schellen, Querstrebe"""
    p=P()
    for g in(-1,1):
        p.add(tube(V3([(g*31,196,690),(g*62,214,680),(g*214,258,600),(g*222,250,300),(g*150,214,172),(g*47,60,168),(g*46,-60,172),(g*46,-76,178)]),r,22,fil=95),m)
        p.add(ext(rrect(34,30,6),-3,3,.8,k=1).xf(t=(g*44,-76,185.4)),m);p+=bolt(8).xf(aim((0,0,-1)),(g*44,-76,182));p.add(rev([(0,0),(r+.6,0),(r+.6,3),(0,3)],20).xf(aim((-g,0,0)),(g*31,196,690)),m)
    p.add(ext(rrect(70,24,5),-2.5,2.5,.8,k=1).xf(t=(0,196,664)),m)
    for g in(-1,1):p.add(ext(rrect(24,38,4),-2.5,2.5,.8,k=1).xf(aim((g,0,0),(0,0,1)),(g*30.5,196,681)),m);p+=bolt(8).xf(aim((0,0,-1)),(g*29,196,661))
    return p
@teil('buegel','bue_schwarz',S5E,bau='sr')
def _(B):B.an('frame',sbuegel(B,'schwarz',11.))
@teil('buegel','bue_chrom',S5E,bau='sr')
def _(B):
    p=sbuegel(B,'chrom',12.5)
    for g in(-1,1):p.add(rev([(12.6,-34),(15.6,-34),(16.4,-32),(16.4,32),(15.6,34),(12.6,34)],28,closed_prof=True).xf(aim(unit(V3([g*8,-8,-300]))),(g*217.2,254.9,480)),'gummi')
    B.an('frame',p)
@teil('buegel','sch_unterzug',S5E,farbe=['#141416',.3,.45])
def _(B):
    """Unterzugstreben: zwei Rohre vom Steuerkopf vor dem Zylinder hinunter zum Rastenrohr"""
    p=P()
    for g in(-1,1):
        en=B.bike=='s51e';p.add(tube(V3([(g*34,254,742),(g*36,254,716),(g*46,240 if en else 236,560),(g*48,234 if en else 218,300),(g*47,212 if en else 176,186),(g*46,96 if en else 60,173),(g*46,-52,180)]),7.,18,fil=48),'rot')
        p.add(ext(ccw(fillet([(-11,-16),(11,-16),(11,14),(4,22),(-4,22),(-11,14)],3,16,True)),-2.4,2.4,.7,k=1).xf(aim((g,0,0),(0,0,1)),(g*33.4,254,744)),'rot');p+=bolt(8).xf(aim((g,0,0)),(g*36,254,748))
        p.add(ext(ccw(fillet([(-13,-18),(13,-18),(13,10),(6,30),(-6,30),(-13,10)],4,16,True)),-2.4,2.4,.7,k=1).xf(t=(g*46,-78,184.5)),'rot');p+=bolt(8).xf(aim((0,0,-1)),(g*46,-78,182))
    B.an('frame',p)
# ================================================================ Rasten
def alurast(B,s,L=88.):
    """gefraeste Alu-Raste: gerade Leiste mit gezackter Trittflaeche und Laengsnut, Gabelgelenk auf dem Serienbolzen"""
    g=-1 if s=='l' else 1;o=B.ort('fussrasten__stock__'+s);R=np.stack([(g,0,0),(0,g,0),(0,0,1)],1).astype(float) if g>0 else np.stack([(-1,0,0),(0,-1,0),(0,0,1)],1).astype(float);p=P();n=int(L/7)
    u=[(14.,-9.),(20,-11.),(16+L,-11.),(19+L,-8.),(19+L,10.5)]
    for i in range(n):x=17+L-i*7.;u+=[(x-1.2,12.),(x-3.4,7.4),(x-5.8,7.4)]
    u+=[(14.,10.)];p.add(ext(ccw(u),-12,12,1.,k=1).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)).xf(R,o),'rot')
    for q in(-1,1):p.add(ext(rrect(L-22,7,3.4,c=(18+L/2,-1.5)),-.6,.35,.2).xf(np.stack([(q*1.,0,0),(0,0,1),(0,-q*1.,0)],1)@np.diag([1.,1.,1.])).xf(R,o+R@V3([0 if q>0 else 36+L,-q*12.,0])),'schwarz')
    p.add(ext(ccw(fillet([(-9,-9),(20,-9),(20,9),(-9,9)],8,18,True)),-9,9,1.,k=1).xf(np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)).xf(R,o),'gefraest');p+=bolt(8).xf(aim(R@V3([0,1.,0])),o+R@V3([0,9.4,0]));p.add(spring(o+R@V3([8,-14,3]),o+R@V3([8,-4,3]),6,1.2,4,10,6),'stahl');return p
@teil('fussrasten','fus_alu',S5E,bau='sr',farbe=['#c9ccd0',.85,.34])
def _(B):
    for s in'lr':B.an('frame',alurast(B,s),'__'+s)
RENN=V3([0,-62,40.])
@teil('fussrasten','fus_renn',S5E,bau='sr',farbe=['#141416',.6,.4])
def _(B):
    """zurueckverlegte Rasten: gefraeste Platte vom Serienbolzen nach hinten oben, geraendelter Zapfen; die Fuesse stehen mit (ik_foot_*__fus_renn)"""
    for s in'lr':
        g=-1 if s=='l' else 1;o=B.ort('fussrasten__stock__'+s);M=np.stack([(0,-1.,0),(0,0,1.),(-1.,0,0)],1);M=M if np.linalg.det(M)>0 else np.stack([(0,-1.,0),(0,0,1.),(1.,0,0)],1);x=g*8.;e=np.array([62.,40.]);u=ccw(fillet([(-15,-15),(14,-16),(76,24),(78,50),(58,58),(-8,17)],[13,12,14,14,14,13],36,True));lo=ccw(fillet([(16,2),(24,1),(46,17),(44,29),(36,29)],[4,4,5,5,5],20,True));p=P((ext(u,-4,4,1.1,[lo],k=2).xf(M,o+V3([x,0,0])),'rot',None))
        p+=bolt(10,typ='inbus').xf(aim((g,0,0)),o+V3([x+g*4.2,0,0]));p.add(rev([(0,-14),(9,-14),(9,6),(0,6)],24).xf(aim((g,0,0)),o+V3([0,0,0])),'stahl')
        z=o+V3([x,-62,40]);R=aim((g,0,0),(0,0,1));p.add(rev([(0,4),(15,4),(15.6,5),(15.6,12),(13,14.5),(0,14.5)],30).xf(R,z),'rot');p+=gummi_rohr(66.,lambda a,q:9.8+.9*np.clip(np.sin(a*10+q*.8)*1.6,-1,1)*np.clip(np.sin(a*10-q*.8)*1.6,-1,1),None,56,2.,m='gefraest').xf(R,z+[g*14,0,0]);p.add(rev([(0,0),(13.4,0),(14,1),(14,5),(11.5,8),(0,9)],30).xf(R,z+[g*80,0,0]),'rot');B.an('frame',p,'__'+s)
        m=B.M['ik_foot_'+s];B.N.append(Node('ik_foot_%s__%s'%(s,'fus_renn'),m.parent,m.o+RENN,m.R))
@teil('fussrasten','fus_sozius',S5E,bau='sr',mit=['fussrasten__stock__l','fussrasten__stock__r'],farbe=['#b01216',.8,.28],aus=['fussraster_'])
def _(B):
    """Soziusrasten: runde Gummirasten 100 x 28 mit Rillen, eloxierte Kappe, Klappgelenk am Serienpunkt der Schwinge"""
    for s in'lr':
        g=-1 if s=='l' else 1;o=B.M['fussraster_'+s].o.copy();R=aim((g,0,0),(0,0,1));p=P((ext(ccw(fillet([(-11,-11),(11,-11),(11,11),(-11,11)],3,14,True)),-12,12,1.2,k=2).xf(R,o),'rot',None));p+=bolt(8).xf(aim((0,1,0)),o+V3([0,11.4,0]))
        q=[(0,12),(11,12),(13.4,13.5)]
        for i in range(10):z=16+i*8.6;q+=[(14,z),(14,z+5.6),(12.4,z+6.4),(12.4,z+7.8)]
        q+=[(14,102),(14,106),(0,106)];p.add(rev(q,36).xf(R,o),'gummi');p.add(rev([(0,106),(14.6,106),(15,107),(15,113),(13,116),(5,116),(4,114.6),(0,114.6)],36).xf(R,o),'rot');B.an(B.M['fussraster_'+s].parent,p,'__s'+s)
# ================================================================ Weitere echte Teile
@teil('scheinwerfer','lic_klar',S5E)
def _(B):
    """flacher Klarglas-Scheinwerfer H4: Spiegel mit Facetten, Blende vor der Birne, Chromring, zwei Laschen an Schellen am Gabelrohr. zt-tuning.de"""
    c,r=lampenmitte(B);R=max(r,66.);o=V3([0,c[1]-14,c[2]]);A=aim((0,1,0),(0,0,1));p=P((rev([(0,-62),(22,-61),(42,-54),(R*.88,-30),(R*.97,-10),(R*.97,2)],56).xf(A,o),'schwarz',None))
    p.add(rev([(R-6,1),(R-1,-3),(R+2.6,-1),(R+3.4,3),(R+2.4,8),(R-1,10.6),(R-5,10),(R-6,7)],64,closed_prof=True).xf(A,o),'chrom');p.add(rev([(0,15),(R*.4,13.6),(R*.75,10),(R-5.4,6.4),(R-5.4,4.4),(R*.75,8),(0,13)],56).xf(A,o),'glas')
    q=np.linspace(0,1,7);h=lambda s:(12+(R-19)*s,-34+38*s**1.9);n=20;p.add(rev([(a+1.5,b-1.7) for a,b in map(h,q[::-1])],44).xf(A,o),'chrom')      # glatte Schale dahinter, schliesst die Spalte zwischen den Facetten
    for i in range(6):
        r0,z0=h(q[i]);r1,z1=h(q[i+1])
        for j in range(n):
            a,b=2*math.pi*(j+.5*(i%2))/n,2*math.pi*(j+1+.5*(i%2))/n;V=V3([(r0*math.cos(a),r0*math.sin(a),z0),(r0*math.cos(b),r0*math.sin(b),z0),(r1*math.cos(b),r1*math.sin(b),z1),(r1*math.cos(a),r1*math.sin(a),z1)]);m=(V[0]+V[2])/2;V=V-(m-V)*.0;p.add(Geo(np.r_[V,[m-[0,0,1.3]]],np.array([(1,0,4),(2,1,4),(3,2,4),(0,3,4)])).xf(A,o),'chrom')      # zeigt nach vorn (andersherum sah man durch die Lampe durch)
    p.add(rev([(0,-32),(11,-32),(11,-12),(9.6,-9),(0,-8)],28).xf(A,o),'licht_vorn');p.add(rev([(12.5,-10),(13.5,-10),(13.5,-4),(11,-1.4),(0,-1.),(0,-2.),(10.6,-2.4),(12.5,-4.6)],28).xf(A,o),'chrom')
    for g in(-1,1):
        a=gabelring(p,c[2]-6,g,(0,1,0),'schwarz');e=o+V3([g*(R*.97+3),-16,0]);p.add(band([a-[g*5,4,0],a+[-g*5,8,0],e+[g*1.5,-22,0],e+[g*1.5,12,0]],20,2.6,(0,0,1),14),'schwarz');p+=bolt(8).xf(aim((g,0,0)),e+[g*3,0,0])
    p.add(tube([o+[0,-60,0],o+[0,-84,-8],o+[0,-104,-34]],5,10),'gummi');B.an('steer',p)
@teil('tankdeckel','tnk_evo',S5E,farbe=['#1b3fae',.82,.24])
def _(B):
    """flacher runder Alu-Deckel: Rand mit flachen Griffkerben, oben ein Kranz kleiner Mulden, in der Mitte ein flacher Trichter mit Entlueftung. langtuning.de LT Tankdeckel EVO CNC"""
    from teile_zub_sim import deckel
    o,r=deckel(B);R=max(r+4.,35.);t=np.linspace(0,2*math.pi,169)[:-1];N=14;w=np.clip((np.cos(t*N)-.30)/.70,0,1)**.8;k=R-1.7*w;p=P()
    p.add(ext(np.stack([k*np.cos(t),k*np.sin(t)],1),-18.,-4.6,.7,k=1).xf(t=o),'rot');p.add(rev([(R-1.9,-4.7),(R-.2,-4.6),(R,-4.),(R,-1.2),(R-.3,-.5),(R-1.2,0),(R-1.8,0)],84).xf(t=o),'rot')         # Rand mit Kerben, darueber der glatte Ring mit Fase
    m=[circle(2.5,14,((R-5.6)*math.cos(a),(R-5.6)*math.sin(a))) for a in np.arange(N)*2*math.pi/N];p.add(ext(circle(R-1.7,84),-2.4,0.,.05,m+[circle(R*.40,48)],k=1,bot=False).xf(t=o),'rot');p.add(rev([(R-1.7,-2.2),(R*.38,-2.2)],84).xf(t=o),'rot')
    p.add(rev([(R*.402,0),(R*.36,-.5),(R*.17,-3.2),(R*.17,-3.6),(0,-3.6)],48).xf(t=o),'rot');p.add(rev([(4.6,-3.6),(4.6,-1.2),(3.0,-.4),(3.0,3.4),(3.6,4.),(3.6,5.2),(2.4,6.6),(1.3,6.6),(1.3,2),(0,2)],22).xf(t=o),'gefraest')
    g=text_geo('EVO',FB,4.6,.3,.3,0,True,seg=3);p.add(g.xf(t=o+[0,-R*.62,.02]),'dekorw')
    for a0,a1 in((-.95,.62),(2.55,4.05)):a=np.linspace(a0,a1,26);p.add(ext(ccw(np.r_[np.stack([np.cos(a),np.sin(a)],1)*R*.66,(np.stack([np.cos(a),np.sin(a)],1)*R*.60)[::-1]]),.0,.25,.05,k=1).xf(t=o),'dekorw')
    p.add(rev([(0,-19),(R-7.4,-19),(R-7.4,-15),(0,-15)],40).xf(t=o),'gummi');B.an('frame',p)
@teil('sitzbank','sit_alcantara',S5E,farbe=['#8f1318',0.,.55])
def _(B):
    """Serienbank neu bezogen: Mittelbahn matt und dunkel, Seiten in rotem Kunstleder, doppelte Naht an der Kante. dumcke.de 7670"""
    X=88.;V=alle_punkte(B.M['sitzbank__stock'],('sitz',));p=kopie(B,'sitzbank__stock',{'dekorw':None,'hitzeband':None})
    p=P(*[(g,m,ao) for g,m,ao in p.it if m!='sitz']);a=kopie(B,'sitzbank__stock',{k:None for k in('schwarz','plastik','gummi','dekorw','hitzeband')}|{'sitz':'gummi'},[((1,0,0),-X),((-1,0,0),-X)]);p+=a
    for g in(-1,1):p+=kopie(B,'sitzbank__stock',{k:None for k in('schwarz','plastik','gummi','dekorw','hitzeband')}|{'sitz':'rot'},[((g,0,0),X)])
    y=np.arange(V[:,1].min()+12,V[:,1].max()-10,13.);D_=dreiecke(B,'sitzbank__stock',('sitz',))
    for g in(-1,1):
        for d in(-3.2,3.2):
            L_=[]
            for q in y:
                h=strahl(D_,(g*(X+d),q,1200.),(0,0,-1))
                if h is not None:L_.append((g*(X+d),q,np.ravel(h)[2]))
            L_=V3(L_);L_=L_[L_[:,2]>L_[:,2].max()-60]
            for i in range(0,len(L_)-1):
                u,v=L_[i],L_[i+1]
                if np.linalg.norm(v-u)>17:continue
                p.add(tube([u+(v-u)*.12,u+(v-u)*.5+[0,0,.5],u+(v-u)*.78],.8,4),'dekorw')
    B.an('frame',p)
@teil('gepaeck','gep_griff',S5E,mit=['gepaeck__stock','extra__ohne'],farbe=['#c4141a',.82,.26])
def _(B):
    """Aufbockgriff: glatter eloxierter Rundstab 150 x 22 quer zwischen den Rohren des Serientraegers, zwei Inbusschrauben. zt-tuning.de 37032"""
    p=P();M=aim((1,0,0),(0,0,1));o=V3([0,-934,680.5]);p.add(rev([(0,-70),(4.4,-70),(4.4,-69.2),(9.6,-69.2),(11,-67.8),(11,67.8),(9.6,69.2),(4.4,69.2),(4.4,70),(0,70)],48).xf(M,o),'rot')
    for g in(-1,1):p.add(rev([(0,68),(6.2,68),(6.2,73),(0,73)],24).xf(aim((g,0,0)),o),'gefraest');p+=bolt(6,typ='inbus').xf(aim((g,0,0)),o+[g*84.6,0,0])
    B.an('frame',p)
