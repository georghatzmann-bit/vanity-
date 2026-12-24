#!/usr/bin/env python3
"""Beta 50 Supermoto: Rahmen, Schwinge, Federbein, Gabel, Lenker, Bremsen, Bedienteile, Luftkasten, Kühler. Maße mm, ausgefedert."""
from moped_beta_plastik import *
from moped_technik import zug,kabelbinder
from moped_auspuff import Bahn,rohr,naht as wig,schelle
GUSS=dict(b=.05,oel=.42)                                                        # dunkler Guss (Rasten, Pedale)
YZR=YZ                                                                           # Zeichnung (y,z) -> Platte quer
def sp(p):return p+p.mir()
def plz(o,x,t,m='schwarz',bev=.8,h=(),r=0):
    """Blech in der y-z-Ebene bei x (Mitte), Dicke t"""
    return P((T.platte(rund(o,r) if np.ndim(r)>0 or r else o,t,x,bev,h),m,None))
def sbolt(x,y,z,d=8,typ='hex',s=1,**k):return bolt(d,typ=typ,**k).xf(aim((s,0,0)),(x,y,z))
# ================================================================ Rahmen
LK0,LK1=fp(0,-OFF,648),fp(0,-OFF,800)                                             # Lenkkopf unten/oben
BUG=[(52,28,742),(63,-14,731),(74,-68,697),(88,-130,611),(105,-168,540),(109,-172,470),(110,-167,420),(105,-146,352),(80,-116,309),(70,-60,308),(70,36,308),(70,76,328),(68,159,429),(46,229,551),(16,262,606)]
SOZ={-1:V3([-118,-265,582]),1:V3([118,-290,506])}
def rahmen():
    p=P();p.add(tube([LK0,LK1],31,30,bev=2),'schwarz')
    for u in(646,802):p.add(rev([(27,-6),(33.5,-6),(33.5,6),(27,6)],30).xf(FR,fp(0,-OFF,u)),'schwarz')
    c=spline(BUG,46);L=np.linspace(0,1,len(c));r=np.interp(L,[0,.10,.18,.42,.52,.60,1],[16,18,19,19,17,15.5,15]);p+=(sp(P((tube(c,r,14,exakt=True),'schwarz',None))))
    p.add(tube([fp(0,-OFF-18,690),V3([0,286,690]),V3([0,254,590])],[20,19,19],16,fil=40),'schwarz')                  # Unterzug bis zur Gabelung
    p.add(tube([fp(0,-OFF-14,770),V3([0,250,820]),V3([0,120,742]),V3([0,30,738])],[23,22,20,20],16,fil=60),'schwarz')      # Rückgratrohr
    for y,z,x,rr in((28,741,58,15),(-116,309,74,13),(36,308,68,13),(159,429,60,11),(-150,585,92,12)):p.add(tube([(-x,y,z),(x,y,z)],rr,14),'schwarz')
    p+=(sp(P((T.naht([(20,268,606),(33,250,590),(22,240,572)],2.6),'schwarz',None),(T.naht([(30,28,755),(46,30,752),(50,30,730)],2.6),'schwarz',None))))
    # Heckrahmen
    ob=[(50,-46,722),(74,-150,770),(80,-300,828),(80,-440,862),(66,-600,893),(48,-800,925)];st=[(100,-214,512),(96,-262,574),(88,-334,652),(84,-450,752),(72,-585,872)]
    p+=(sp(P((tube(spline(ob,22),11,12),'schwarz',None),(tube(spline(st,20),12.5,14),'schwarz',None),(tube([(84,-330,650),(70,-300,740),(78,-290,822)],10,12,fil=40),'schwarz',None))))
    for y,z,x in((-300,828,76),(-600,893,62),(-440,755,80)):p.add(tube([(-x,y,z),(x,y,z)],9,12),'schwarz')
    # Knotenbleche mit Schrauben
    g=[(-176,566),(-232,548),(-250,520),(-236,492),(-206,470),(-184,462)];p+=sp(plz(g,107,6,h=[circle(4.6,14,(-214,512)),circle(6,14,(-200,540))],r=[4,14,12,14,10,4])+plz(g,93,4,r=[4,14,12,14,10,4]))
    p+=sp(sbolt(110,-219,521,10,'hex'))
    # Schwingenlager
    for s in(1,-1):p+=P((lathe([(12,90.5),(29,90.5),(29,92),(29,124),(26,128),(12,128)],36,1.2).xf(aim((s,0,0)),(0,-149,442)),'schwarz',None));p+=bolt(16,27,11,typ='mutter' if s<0 else 'hex').xf(aim((s,0,0)),(s*128,-149,442))
    p.add(tube([(-126,-149,442),(126,-149,442)],8,14),'stahl')
    # Federbeinaufnahme oben, Motorhalter vorn und oben
    p.add(tube([(-84,-118,640),(84,-118,640)],13,16),'schwarz');p+=sp(plz([(-100,632),(-118,622),(-134,640),(-160,676),(-150,692),(-130,690)],22,6,r=[8,8,14,10,12,10]))
    p+=sp(plz([(150,432),(170,428),(178,408),(152,384),(118,394),(116,412)],56,6,r=5))
    for y,z in((166,414),(128,402)):p+=sbolt(59,y,z,8)+sbolt(-59,y,z,8,'mutter',-1)
    # Soziusrasten-Ausleger, rechts tiefer unter dem Endtopf
    p+=(plz([(-222,592),(-262,602),(-300,588),(-318,566),(-300,552),(-262,556),(-232,566)],107,6,h=[circle(5,14,(-265,578))],r=8)+sbolt(110,-240,580,8)).mir()
    p+=plz([(-216,530),(-236,556),(-262,550),(-304,524),(-314,504),(-298,490),(-272,494),(-244,514)],107,6,h=[circle(4.5,14,(-262,526))],r=8)+sbolt(110,-240,535,8)
    # Schweißraupen am Seitenbogen
    p+=(sp(P((T.naht([(127,-176,552),(120,-188,540),(112,-191,520)],2.2),'schwarz',None),(T.naht([(90,-150,600),(84,-166,590),(76,-160,575)],2.),'schwarz',None))));return p
# ================================================================ Schwinge
def _arm(s):
    st=[(-158,429,58,40,24),(-205,424,62,44,27),(-262,413,74,58,28),(-330,396,86,58,28),(-420,374,97,57,28),(-520,349.5,102,56,28),(-655,322,102,53,28)];c=[];R=[]
    t=np.linspace(0,1,len(st));q=PchipInterpolator(t,V3(st),axis=0)(np.linspace(0,1,26))
    for y,z,x,h,w in q:s_=fillet([(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)],5,30,True);R.append(np.stack([s*(x+s_[:,0]),y+s_[:,1]*.20,z+s_[:,1]*.98],1))
    g=loft(R);return g if _vol(g)>0 else g.flip()
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
AD=unit((0,-1,-.205));AH=V3([0,-AD[2],AD[1]])*-1.;AH=AH if AH[2]>0 else -AH                                    # Richtung des Holms nach hinten, senkrecht dazu
SVZ=[.5,3.6,7.1,11.1,11.]                                                         # Mittellinie des Holms unter der geraden Bezugslinie
def uv_schwinge(V,N=None):
    """Aufkleber der Schwinge: entlang des Holms; links vorn = links im Bild, rechts vorn = rechts"""
    o=V3([0,-250,416.]);d=V-o;a=d@AD;h=d@AH+np.interp(-V[:,1],[250,330,420,520,640],SVZ)*.98;l=V[:,0]<0;return np.stack([(2660+np.where(l,a,440-a)*PX)/BW,(np.where(l,2410,2610)+(28-h)*PX)/BH],1)
def schwinge():
    p=P((_arm(1),'schwarz',None),(_arm(-1),'schwarz',None))
    p.add(tube([(-84,-149,442),(84,-149,442)],25,28,bev=2),'schwarz');p+=(sp(P((sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(62,-166,434),(14,26,20),6),23-np.sqrt((y+149)**2+(z-442)**2),1),(42,-196,408),(82,-134,462),3.4,tris=500),'schwarz',None))))
    p.add(tube([(-70,-296,404),(70,-296,404)],19,22),'schwarz');p.add(tube([(-66,-226,420),(66,-226,420)],12,16),'schwarz')
    p+=sp(plz([(-272,412),(-284,452),(-296,464),(-308,452),(-322,408)],19,6,h=[circle(5,14,(-295,449))],r=[4,12,10,12,4]))+sbolt(22,-295,449,10)+sbolt(-22,-295,449,10,'mutter',-1)
    # Achsaufnahme, Kettenspanner, Achse
    for s in(1,-1):
        o=[(-640,350),(-640,296),(-742,275),(-742,331)];g=T.platte(rund(o,5),4,s*113.5,.8,[rund([(-664,331),(-664,299),(-730,285),(-730,317)],4)]);p.add(g,'schwarz');p.add(T.platte(rund(o,5),4,s*92.5,.8,[rund([(-664,331),(-664,299),(-730,285),(-730,317)],4)]),'schwarz')
        p.add(ext(rrect(58,50,3),-4,4,1.2,k=1).xf(YZR@rotm((0,0,1),-168),(s*118.5,-707,306)),'gefraest');p+=bolt(16,27,11,typ='mutter' if s<0 else 'hex',ueber=6 if s<0 else None).xf(aim((s,0,0)),(s*122.5,-705,307))
        a=V3([s*103,-742,303]);b=V3([s*103,-690,313.6]);p.add(tube([a,b],3.6,10),'edelstahl');p+=bolt(8,13,6,typ='mutter',washer=False).xf(aim(a-b),a);p.add(ext(rrect(25,48,3),-2.5,2.5,.8,k=1).xf(aim(a-b),a+unit(b-a)*2),'schwarz')
        p.add(T.naht([(s*103,-644,351),(s*117,-644,348),(s*117,-641,299)],1.8),'schwarz')
    p.add(tube([(-120,-705,307),(120,-705,307)],7.6,14),'stahl')
    for s,a,b in((1,18,92),(-1,18,92)):p.add(rev([(8,s*66 if s>0 else -91),(15,s*66 if s>0 else -91),(15,s*91 if s>0 else -80),(8,s*91 if s>0 else -80)],20).xf(np.stack([V3([0,1,0]),V3([0,0,1]),V3([1.,0,0])],1),AR),'gefraest')
    # Aufkleber
    for s in(1,-1):
        o=[(12,-20),(399,-20.5),(388,20.5),(-2,22)];F=flaeche(rund(o,4,12));c=PchipInterpolator([158,205,262,330,420,520,655],[72,76,88.4,100.4,111.4,116.4,116.4])
        def f(a,h,s=s):q=V3([0,-250,416.])+a[:,None]*AD+h[:,None]*AH;x=c(np.clip(-q[:,1],158,655));return np.stack([s*(x+.55),q[:,1],q[:,2]-np.interp(-q[:,1],[250,330,420,520,640],SVZ)],1)
        p+=dek(P(haut(F,f,26,14,0,'lack',weg=(0,-450,370),rand=False).it[0]),uv_schwinge)
    # Kettenschleifer, Kettenschutz, Kettenführung, Spritzschutz
    p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(-66,-206,447.5),(11,48,1.6),1.2),(-80,-258,442),(-50,-154,452),2.4,tris=240),'gummi')
    KS=[(-727,445),(-725,453),(-640,470),(-540,486),(-450,492),(-372,484),(-342,466),(-350,452),(-430,446),(-540,444),(-640,442)];HS=[rund(q,5,30) for q in([(-622,451),(-618,464),(-540,477),(-500,480),(-508,454)],[(-484,456),(-476,481),(-440,483),(-384,475),(-372,464),(-430,456)])]
    p.add(T.platte(rund(KS,[2,3,20,30,30,20,8,6,20,30,30]),3.2,-94.5,.9,HS),'plastik');k=V3([(-84,-723,450.4),(-84,-640,467.4),(-84,-540,483.4),(-84,-450,489.4),(-84,-372,481.4),(-84,-345,466)]);p.add(sweep(spline(k,26),rrect(22,3,1.2,30),up=(0,0,1)),'plastik')
    for y,z in((-560,447.5),(-400,450)):p+=sbolt(-96.6,y,z,6,'inbus',-1);p.add(tube([(-94,y,z),(-101,y+4,z-28),(-105,y+6,np.interp(y,[-560,-400],[366,398]))],4.6,10,fil=12),'schwarz')
    o=[(-548,236),(-606,196),(-628,186),(-618,232),(-590,262),(-560,300),(-520,318),(-506,300)];p+=plz(o,-90,4,'plastik',r=[6,6,4,14,14,14,8,8])+plz(o,-64,4,'plastik',r=[6,6,4,14,14,14,8,8]);p+=sbolt(-92,-524,302,6,'inbus',-1);p.add(tube([(-92,-524,302),(-96,-524,330)],7,10),'schwarz')
    return p
# ================================================================ Federbein (mittig, ein Knoten mit __u und __f)
FBO,FBU=V3([0,-140,675]),V3([0,-295,449])
def federbein():
    """lokal: oberes Auge = Ursprung, entlang -z; o/u/f wie moped_lib.shock"""
    L=float(np.linalg.norm(FBO-FBU));o,u,f=P(),P(),P();AXx=aim((1,0,0),(0,1,0))
    o.add(tube([(0,0,-10),(0,0,-L*.55)],23,28,bev=2),'schwarz');o.add(lathe([(23,-60),(33,-60),(33,-52),(23,-52)],36,1).xf(),'gefraest');o.add(lathe([(23,-50),(31,-50),(31,-43),(23,-43)],36,1),'gefraest');o.add(rev([(8,-L*.86),(8,-L*.5)],16),'chrom');o.add(rev([(8,-L*.55),(23,-L*.55)],28).flip(),'schwarz')
    o.add(tube([(0,0,-22),(0,30,-26),(0,40,-40),(0,40,-120)],[11,11,17,17],20,fil=10),'alu')
    u.add(lathe([(0,-L+12),(18,-L+12),(20,-L+16),(34,-L+22),(34,-L+28),(20,-L+30),(12,-L+44),(9,-L+46)],36,1.2),'gefraest');u.add(rev([(9,-L*.80),(16,-L*.79),(16,-L*.70),(9,-L*.69)],20),'gummi')
    f.add(feder_(-L+28,-60,29,4.6,6.5,8,24),'feder')
    eye=lambda z:P((lathe([(8,-15.5),(14.5,-15.5),(14.5,15.5),(8,15.5)],28,1.4).xf(AXx,(0,0,z)),'schwarz',None),(tube([(-18.5,0,z),(18.5,0,z)],7.8,16),'stahl',None))
    o+=eye(0);u+=eye(-L)
    o+=bolt(10,17,7).xf(AXx,(25.4,0,0))+bolt(10,17,7,typ='mutter').xf(aim((-1,0,0)),(-25.4,0,0));return dict(o=o,u=u,f=f,zf=(-60,-L+28))
# ================================================================ Gabel
def gabel_oben():
    p=P()
    for s in(1,-1):
        x=s*HX;p.add(tube([fp(x,0,360),fp(x,0,836)],18.5,30,bev=1.4),'chrom');p.add(lathe([(0,0),(18.4,0),(18.4,3),(16.5,6),(9,6),(8.4,4.6),(0,4.6)],30,.5).xf(FR,fp(x,0,835)),'gefraest');p+=bolt(8,12,4,typ='mutter',washer=False).xf(FR,fp(x,0,839.6))
    return p
def _bruecke(u,o,dz,m='gefraest'):
    """Gabelbrücke: gefräste Platte mit Klemmaugen, Taschen und Klemmschrauben"""
    def f(x,y,z):
        X,F,Z=x,y,z;ax=np.abs(X);d=np.sqrt((ax-HX)**2+F**2)-27;d=smin(d,np.sqrt(X**2+(F+OFF)**2)-30,14);k=s_poly(ax,F,V3([(0,-OFF-20),(HX-20,-22),(HX,-20),(HX,20),(HX-24,18),(44,o),(0,o)]));d=smin(d,k,10);q=smax(d,np.abs(Z)-dz,1.8);q=smax(q,-(smax(s_poly(ax,F,V3([(36,-22),(72,-10),(66,8),(38,8)]))-2,dz-7-Z,1.2)),1.);q=smax(q,18.9-np.sqrt((ax-HX)**2+F**2),.5);return smax(q,-(smax(np.abs(F+0)-1.2,HX+8-ax,.2)),.3)
    p=P((sdf_geo(f,(-130,-80,-dz-3),(130,48,dz+3),3.0,tris=1450).xf(FR,fp(0,0,u)),m,None))
    for s in(1,-1):
        for z in((-dz*.45,dz*.45) if dz>13 else (0,)):p+=bolt(8,13,6,typ='inbus').xf(FR@aim((0,-1,0)),fp(s*(HX+21),-15,u+z));p.add(tube([fp(s*(HX+21),-15,u+z),fp(s*(HX+21),15,u+z)],6.6,12),m)
    return p
def bruecken():
    p=_bruecke(815,20,13)+_bruecke(624,16,15);p.add(tube([fp(0,-OFF,606),fp(0,-OFF,646)],19,24),'gefraest');p.add(lathe([(0,0),(15,0),(17,2),(17,12),(14,14),(9,14),(9,8),(0,8)],8,.6).xf(FR,fp(0,-OFF,828)),'edelstahl');p.add(rev([(19,0),(19,2),(9,2)],26).xf(FR,fp(0,-OFF,828)),'stahl')
    for s in(1,-1):                                                                  # Anschlagnocken
        p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(s*30,-60,0),(7,9,9),2),(s*30-10,-72,-12),(s*30+10,-48,12),2.6,tris=160).xf(FR,fp(0,0,645)),'gefraest')
    return p
def gabel_unten():
    """Tauchrohre grau mit schwarzer Folie, Staubkappen, Achsklemmen, Bremssattelhalter links, Strahler, Achse"""
    p=P()
    for s in(1,-1):
        x=s*HX
        p.add(rev(fillet([(18.7,398),(21.5,397.6),(25.6,395),(27,391),(27,374),(25,369),(23.6,362),(23.4,30),(23.0,4),(20,-22),(14,-29),(0,-30)][::-1],[0,3,10,8,4,2,2,2,2,2,1,0],14),34).xf(FR,fp(x,0,0)),'gabelalu')
        p.add(rev([(18.6,398.5),(20.4,398.5),(23.8,402),(23.0,407),(18.6,408.5)],30).xf(FR,fp(x,0,0)),'gummi')
        p.add(rev([(23.45,118),(23.85,118.4),(23.85,300),(23.45,300.4)],34).xf(FR,fp(x,0,0)),'plastik')
        # Achsklemme innen
        p.add(sdf_geo(lambda a,b,c:smax(smin(s_cyl(a,b,c,(s*70,0,0),(s*(HX+14),0,0),21,2),s_box(a,b,c,(s*88,2,-20),(13,15,14),4),6),9.8-np.sqrt(b*b+c*c),.6),(min(s*66,s*116),-26,-40),(max(s*66,s*116),26,26),2.6,tris=900).xf(FR,AF),'gabelalu')
        for d in(-1,1):p+=bolt(6,10,5,typ='inbus').xf(FR@aim((0,1,0)),fp(s*88+d*6,16.8,-22+d*0))
        if s<0:
            R_=FR@aim((s*.72,-.70,0),(0,0,1));o_=fp(x+s*17,-17,340);p.add(ext(rrect(26,66,5),-2,2,.8).xf(R_,o_),'plastik');p.add(ext(rrect(20,60,4),0,5,1.2,k=2).xf(R_,o_),'lack',dict(b=None,uv2=lambda V,N=None,R_=R_,o_=o_:np.stack([(2860+((V-o_)@R_[:,0])*5)/BW,(2930-((V-o_)@R_[:,1])*3.4)/BH],1)))
    p.add(tube([fp(-HX-18,0,0),fp(HX+18,0,0)],9.6,18),'stahl');p+=bolt(14,24,9,typ='hex').xf(aim((1,0,0)),fp(HX+17,0,0))+bolt(14,24,10,typ='mutter',ueber=5).xf(aim((-1,0,0)),fp(-HX-17,0,0))
    for s,l in((1,(56,70)),(-1,(63,70))):p.add(rev([(10,l[0]),(16,l[0]),(16,l[1]),(10,l[1])],22).xf(aim((s,0,0)),AF),'gefraest')
    # Sattelhalter links
    o=[(-10,60),(12,64),(-60,112),(-84,104),(-90,82),(-64,64),(-26,28),(-8,34)];M=np.stack([FR[:,1],FR[:,2],V3([-1.,0,0])],1);p.add(ext(rund(o,6),0,7,1.2,[circle(9,20,(-52,86))],k=1).flip().xf(M,fp(-78,0,0)),'gabelalu')
    for a,b in((-74,100),(-78,80)):p+=bolt(8,13,6,typ='inbus').xf(aim((-1,0,0)),fp(-85,a,b))
    p.add(sdf_geo(lambda a,b,c:s_box(a,b,c,(-82,-10,60),(8,16,34),4),(-94,-32,20),(-70,12,100),3,tris=400).xf(FR,AF),'gabelalu');return p
def sattel_v():
    c=V3([0,591,329])-AF;R=math.hypot(c[1],c[2]);w=math.degrees(math.atan2(c[2],c[1]));return onx(sattel(R-4,w,-1),AF+[-55,0,0])
def sattel_h():
    c=V3([0,-636,390])-AR;R=math.hypot(c[1],c[2]);w=math.degrees(math.atan2(c[2],c[1]));p=onx(sattel(R+2,w,1).xf(S=(1,1,.86)),AR+[62,0,0]);p+=plz([(-664,350),(-600,364),(-596,384),(-612,398),(-600,418),(-640,424),(-690,402),(-684,352)],76,7,'gefraest',h=[circle(14,20,(-644,384))],r=5);p.add(tube([(76,-650,352),(92,-650,345)],7,12),'stahl');return p
# ================================================================ Lenker mit Armaturen
BK=fp(0,-2,868);KI=V3([-270,277,1117.]);KA=V3([-395,242,1119.]);KO=unit(KA-KI)
def hebel():
    """Schelle vom Kasten, dazu flaches poliertes Alublatt (18 hoch), geschwungen, Kugelende innerhalb des Griffs"""
    q=lever('schwarz',.62,7,7.,3.6);c=spline(V3([(-3,31,-27),(-3,38,-14),(-3,45,4),(-3.4,49,26),(-3.6,47,48),(-3.2,43,66),(-3,43.5,80)]),30);t=np.linspace(0,1,30);p=P(*([q.it[0]]+q.it[3:]))
    p.add(flachstab(c,np.interp(t,[0,.12,.3,.6,.9,1],[6.5,7,4.6,3.8,3.6,3.6]),np.interp(t,[0,.12,.28,.55,.88,1],[3.5,4.6,9.2,9.4,7.4,5.6]),16,3.4),'alu');e=c[-1]+unit(c[-1]-c[-3])*5.4;a=np.linspace(-1.45,1.45,11);p.add(rev([(0,-7.6)]+[(7.6*math.cos(x),7.6*math.sin(x)) for x in a]+[(0,7.6)],20).xf(aim(unit(c[-1]-c[-3])),e),'alu');return p
def lenker():
    """-> P, Griffanfang links, Richtung, Rahmen; schwarzes Rohr, silberne Klemmböcke, Hebel silber, Behälter rechts"""
    H=[BK,BK+[-78,0,0],V3([-150,302,1098]),V3([-196,297,1115]),KI,KA+KO*1];H=[V3(q) for q in H];p=P();M_=V3([-1,1,1.]);g=spline([q*M_ for q in H[:0:-1]]+H,38)
    p.add(tube(g,11.2,14),'schwarz');p.add(tube([BK+[-44,0,0],BK+[44,0,0]],14,22,bev=2),'schwarz')
    for s in(1,-1):
        o=fp(s*32,-2,0);B=lambda x,y,z:smax(s_box(x,y,z,(0,0,-9),(13,18,31),4),14.2-np.sqrt(y*y+z*z),.5);p.add(sdf_geo(lambda x,y,z:smax(smax(B(x,y,z),np.abs(z)*-1+.7,.3),-1e3+0*z,.1),(-16,-21,-42),(16,21,25),2.0,tris=1050).xf(FR,fp(s*32,-2,868)),'gefraest')
        for d in(-1,1):p+=bolt(8,13,7,typ='inbus').xf(FR,fp(s*32,-2+d*13,889.6))
    M,t=bar_frame(KI,KO,unit((0,1,-.22)))
    li=hebel()+switch_left();re=hebel()+throttle_right();p+=li.xf(M,t)+re.xf(M,t).mir()
    # Kupplungszug, Gaszug, Schalterkabel
    a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1];p+=zug([a,a+d*18,V3([-172,372,1128]),V3([-84,372,1066]),V3([-54,340,1000]),fp(-46,-46,700),fp(-40,-62,640)],3.,40,'gummi',False)
    q=(t+M@THR_CABLE[0])*M_;w=(M@THR_CABLE[1])*M_;p+=zug([q,q+w*16,V3([176,340,1080]),V3([88,340,1040]),V3([54,334,985]),fp(46,-50,690),fp(40,-58,640)],2.9,40,'gummi',False);p+=zug([V3([-236,280,1096]),V3([-160,296,1080]),V3([-84,318,1052]),V3([-30,350,1040])],3.2,24,'gummi',False)
    for x in(-128,128):y,z=np.interp(abs(x),[78,150],[BK[1],302]),np.interp(abs(x),[78,150],[BK[2],1098]);p+=kabelbinder((x,y,z),(1,0,.3),12.4,2.6,'plastik',(0,-1,0))
    return p,KI,KO,M,t
def geber_vorn():
    """Hauptbremszylinder rechts mit rechteckigem Behälter, Deckel mit zwei Schrauben, Schauglas"""
    o=V3([207,331,1112]);p=P();p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,0,8),(24,20,11),5),s_cyl(x,y,z,(-41,1,-7),(30,1,-7),10,1.5),5),(-46,-26,-22),(36,26,22),2.3,tris=1000).xf(t=o),'gabelalu');p.add(ext(rrect(50,42,6),18,23.5,1.6,k=2).xf(t=o),'gabelalu')
    for s in(-1,1):p+=bolt(4,7.5,2.2,typ='slot',washer=False).xf(t=o+[s*18,0,23.5])
    M=aim((0,1,0));c=o+[4,19.4,8];p.add(rev([(8.6,-1),(8.6,1.6),(7,2.2),(6.6,1)],22).xf(M,c),'schwarz');p.add(rev([(6.8,1),(0,1.1)],18).xf(M,c),'keramik')
    p.add(sdf_geo(lambda x,y,z:s_cap(x,y,z,(216,330,1106),(236,306,1112),10,11),(200,286,1090),(252,350,1128),3,tris=280),'gabelalu');b=o+V3([-41,1,-7]);p.add(rev([(9.8,-10.5),(9.8,0)],18).xf(aim((1,0,0)),b),'edelstahl');p+=bolt(10,15,6).xf(aim((-1,0,0)),b-[10.5,0,0]);return p
def bremsschlauch_v():
    """langer Bogen über der Maske, links an der Gabel hinab; Maske B = 1 am Sattel (Shader schiebt mit der Einfederung)"""
    b=V3([160.6,332,1105]);c=[b+[0,8,3],b+[-3,24,24],V3([120,362,1186]),V3([10,392,1232]),V3([-66,398,1206]),V3([-110,410,1120]),fp(-124,28,790),fp(-126,20,624),fp(-127,16,420),fp(-126,8,250),fp(-122,-14,130),fp(-110,-54,104)]
    m=lambda V:sstep_(0,1,np.clip((612-((V-AF)@FR[:,2]))/190.,0,1));p=zug(c,3.7,84,'gummi_flex',False,m);p+=huelse(11,16,16).xf(aim(V3([-.1,.72,.70])),b+[0,5,1])
    p.add(tube([fp(-116,6,630),fp(-126,20,630)],3,8),'edelstahl');p+=P((lathe([(3.8,-5),(6,-5),(6,5),(3.8,5)],16,.5).xf(FR,fp(-126,20,630)),'edelstahl',None));return p
def schlauchende_v():
    """bewegter Teil: Klammer am Tauchrohr und Ringanschluss am Sattel"""
    p=P((lathe([(3.9,-6),(6.2,-6),(6.2,6),(3.9,6)],16,.5).xf(FR,fp(-127,15.6,400)),'edelstahl',None));p.add(tube([fp(-118,4,400),fp(-127,16,400)],3,8),'edelstahl');q=fp(-106,-60,104);p.add(rev([(9.5,-4),(9.5,4)],16).xf(aim((-1,0,0)),q),'edelstahl');p+=bolt(10,14,6).xf(aim((-1,0,0)),q-[4,0,0]);p.add(tube([q+[14,0,0],q],6.5,12),'motor');return p
def spiegel_l():
    """runder Spiegel, nach unten geklappt unter dem linken Lenkerende"""
    p=P();a=V3([-171,299.6,1106.4]);k_=unit(V3([-196,297,1115])-V3([-150,302,1098]));p.add(rev([(11.3,-8),(16.4,-8),(17,-7),(17,7),(16.4,8),(11.3,8)],24).xf(aim(k_),a),'plastik');c=a+V3([-10,14,-92]);M=aim((-.08,-1,.10));d=108
    p.add(rev(fillet([(0,-15),(30,-14),(d/2-4,-7),(d/2+1.4,2),(d/2+1.6,7),(d/2-1,8.6)],[0,30,16,5,3,0],12),44).xf(M,c),'plastik');p.add(rev([(d/2-1,7.8),(d*.3,8.5),(0,8.7)],44).xf(M,c),'spiegel')
    # flacher geschlitzter Halter von der Schelle über die Rückseite
    b=c-M[:,2]*17.6;u=unit(a+[0,16,-14]-b);n=-M[:,2];n=unit(n-u*(n@u));H=np.stack([np.cross(u,n),u,n],1);L=float(np.linalg.norm(a+[0,16,-14]-b));o=rund([(-11,-26),(11,-26),(11,L-14),(8,L+4),(-8,L+4),(-11,L-14)],[9,9,14,5,5,14]);sl=[rund([(-3,-16),(3,-16),(3,L*.42),(-3,L*.42)],2.8,30)]
    p.add(ext(o,-2,2,.8,sl,k=1).xf(H,b),'schwarz');p.add(tube([b+u*(L+2),a+[0,11,-8]],6,12),'schwarz')
    for y in(-9,14):p+=bolt(6,11,4,typ='inbus').xf(aim(n),b+u*y+n*2);p.add(rev([(9,-6),(9,-2)],16).xf(aim(n),b+u*y),'plastik')
    p+=bolt(6,10,5,typ='inbus').xf(aim((0,1,.1)),a+[0,16,0]);return p,a
def tacho_lcd():
    """rechteckiges Anzeigegerät mit LCD (Bild tex/tacho_beta.png), Halter auf der oberen Brücke"""
    c=TA['o'];R=TA['R'];p=P();p.add(ext(rrect(112,62,12),-22,0,3.5,k=2).xf(R,c),'plastik');p.add(ext(rrect(104,54,9),0,2.4,1.2,[rrect(84,40,4)],k=2).xf(R,c),'schwarz');o=rrect(84,40,4);g=cap(ccw(o),.7);g.UV=g.V[g.T][:,:,:2]/[84,-40]+.5;p.add(g.xf(R,c),'tacho');q=cap(ccw(o),1.7);p.add(q.xf(R,c),'glas')
    for x in(-48,48):p.add(rev([(4.5,2),(4.5,4),(3.6,4.8),(0,4.8)],14).xf(R,c+R@V3([x,-22,0])),'gummi')
    p.add(ext(rrect(40,58,5),-3,0,.8,k=1).xf(aim((0,1,.42),(1,0,0)),c+[0,8,-42]),'schwarz')
    for s in(1,-1):p+=bolt(6,10,4,typ='inbus').xf(R@aim((0,0,-1)),c+R@V3([s*26,-10,-22]))
    p.add(tube([c+R@V3([0,-20,-20]),V3([0,366,1060]),V3([6,380,1024])],4,10,fil=20),'gummi');return p
_tn=unit((0,-.62,.78));TA=dict(o=V3([0,339,1127]),R=np.stack([V3([1.,0,0]),np.cross(_tn,[1.,0,0]),_tn],1))
def blinker_(s,o,stiel):
    """Spindelblinker orange mit schwarzem Fuß: o = Mitte, Stiel aus Richtung Fahrzeug"""
    p=P();d=V3([s,0,0]);h=o[1]<0;t=np.linspace(-1,1,25);pr=[(16.5*(1-abs(x)**1.75)**.86 if abs(x)<1 else 0.,37.5*x) for x in t];g=rev(pr,28).xf(aim(d),V3(o),(1,1,1));m='plastik' if h else 'blinker'
    if not h:g.UV=np.full((len(g.T),3,2),0.)+V3([.5/9,.97/30])          # Rand des Prismas: dunkleres Orange
    p.add(g,m);p.add(rev([(5.2,-38),(7,-31),(11.4,-26),(12.8,-20.5),(11.4,-19)],20).xf(aim(d),V3(o)),'plastik');p.add(tube([V3(stiel),V3(o)-d*34],[7,5.6],14),'gummi');return p
BVO=V3([150,396,1012]);BHO=V3([146,-845,962])
# ================================================================ Bedienteile, Rasten, Ständer
def raste(s):
    """Fußraste: gezahnter Käfig aus Guss mit Gelenkbolzen, Halter am Unterzug"""
    p=P();R0=V3([0,-135,372]);n=26;t=np.linspace(0,1,n);z=np.where(np.arange(n)%2,5.5,0.)
    for y0 in(-24,24):o=[(128,-6)]+[(130+62*k,10+h) for k,h in zip(t,z)]+[(196,-4),(190,-9),(134,-10)];p.add(ext(V3(o),-2.6,2.6,.7,k=1).xf(np.stack([V3([s,0,0.]),V3([0,0,1.]),np.cross([s,0,0.],[0,0,1.])],1),R0+[0,y0,0]),'grauguss',GUSS)
    o=[(192,-24),(196,24)];p.add(ext(V3([(0+a*1.,b) for a,b in zip(np.concatenate([np.linspace(-26,26,17),[26,-26]]),np.concatenate([10+np.where(np.arange(17)%2,5.5,0),[-8,-8]]))]),-2.6,2.6,.7,k=1).xf(np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1),R0+[s*193.5,0,0]),'grauguss',GUSS)
    for x in(150,172):p.add(tube([R0+[s*x,-24,1],R0+[s*x,24,1]],4,8),'grauguss',GUSS)
    p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(122,-135,368),(12,26,12),4),s_box(x,y,z,(0,0,0),(1,1,1))*0-1e3,.1),(106,-166,352),(138,-104,384),3,tris=400).xf(S=(s,1,1)),'grauguss',GUSS);p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(88,-134,336),(112,-134,360),10,10),s_box(x,y,z,(110,-135,356),(6,20,12),3),6),(72,-160,318),(124,-108,382),3.2,tris=600).xf(S=(s,1,1)),'schwarz');p.add(tube([V3([s*112,-166,374]),V3([s*112,-104,374])],5,12),'edelstahl');p.add(spring((s*121,-162,366),(s*121,-140,366),8,1.6,3),'edelstahl');return p
def soziusraste(s):
    o=SOZ[s]-V3([s*118,-265,582]);p=P((sdf_geo(lambda x,y,z:s_cap(x,y,z,(118,-265,582),(118,-352,606),9,7.5),(104,-368,568),(132,-250,620),2.6,tris=520).xf(S=(s,1,1)),'grauguss',GUSS));d=unit((0,-87,24))
    for i in range(5):p.add(rev([(8.6,-3),(10.6,-2),(10.6,2),(8.4,3)],16).xf(aim(d),V3([s*118,-285,587.5])+d*i*14),'gummi')
    p+=bolt(8,13,6,typ='hex').xf(aim((s,0,0)),(s*127,-265,582));return p.xf(t=o)
SPO=V3([-110,-201,404])
def staender():
    """Seitenständer Rundstahl, S-förmig, ausgeklappt; Fuß flach, zwei Federn"""
    d=unit((0,-.584,-.811));q=V3([0,d[2],-d[1]]);L=440.;p=P();w=lambda a,b,x=0:SPO+d*a+q*b+V3([x,0,0]);c=spline([w(0,0,-8),w(60,3,-13),w(150,-6,-16),w(270,8,-20),w(380,4,-26),w(L-6,0,-30)],50);p.add(tube(c,np.interp(np.linspace(0,1,50),[0,.1,1],[12,10,9]),14,exakt=True),'edelstahl')
    o=w(L,0,-32);p.add(ext(superell(30,17,2.6,28),-3.5,3.5,1.4,k=1).xf(aim(unit((-.24,0,1.)),(0,1,0)),V3([o[0],o[1],max(o[2],0)])),'edelstahl');p.add(sdf_geo(lambda x,y,z:smax(s_cyl(x,y,z,tuple(SPO+[-17,0,0]),tuple(SPO+[1,0,0]),16,2),-1e3+0*x,.1),tuple(SPO+[-24,-22,-22]),tuple(SPO+[8,22,22]),2.8,tris=500),'edelstahl');p+=bolt(10,17,7).xf(aim((-1,0,0)),SPO-[17,0,0])
    a=w(92,14,-14);p.add(tube([w(92,0,-14),a],3.4,8),'edelstahl');return p
def staenderhalter():
    p=plz([(-176,430),(-216,424),(-224,398),(-204,384),(-180,392)],-104,8,'schwarz',1.2,r=8);p.add(tube([(-95,-196,404),(-108,-196,404)],14,16),'schwarz');p.add(spring((-113,-176,430),(-121,-232,356),5.5,1.4,11,5,9),'edelstahl');return p
KW=V3([134,-97,486])
def kickstarter():
    """steht nach oben, wird nach hinten unten getreten (Knoten um die Hochachse gedreht)"""
    p=P();p.add(lathe([(0,-18),(13,-18),(13,8),(11,10),(0,10)],24,1).xf(aim((1,0,0)),KW),'schwarz');p+=bolt(8,13,5,typ='inbus').xf(aim((1,0,0)),KW+[10,0,0]);c=spline([KW+[-4,2,6],KW+[4,6,34],KW+[14,14,76],KW+[16,26,112],KW+[16,34,124]],26);p.add(flachstab_x(c,[9,8,7,8,9],[7,6,5.5,6,7]),'schwarz')
    e=KW+V3([16,36,128]);p.add(tube([e-[0,9,8],e+[0,9,8]],8.5,14),'schwarz');d=unit((.12,.98,.05));p.add(tube(spline([e+[2,0,0],e+d*26+[3,0,0],e+d*66+[7,0,-2]],14),6.4,12,caps='round'),'schwarz')
    for i in range(5):p.add(rev([(6.4,-2.6),(8,-1.6),(8,1.6),(6.4,2.6)],14).xf(aim(d),e+d*(28+i*8.5)+[4,0,-.6]),'gummi')
    return p
def flachstab_x(c,b,d,n=14):
    c=V3(c);t=np.linspace(0,1,len(c));k=np.linspace(0,1,len(b));return flachstab(c,np.interp(t,k,b),np.interp(t,k,d),n)
GH=V3([-112,-85,352])
def schalthebel():
    p=P();p.add(lathe([(0,-10),(12,-10),(12,8),(0,8)],22,1).xf(aim((-1,0,0)),GH),'gefraest');c=spline([GH+[-4,6,2],V3([-122,-46,338]),V3([-136,-8,330]),V3([-142,10,334])],20);p.add(flachstab_x(c,[9,7,6,7],[5,4.4,4.2,5]),'gefraest');p+=bolt(6,10,5,typ='inbus').xf(aim((0,.3,1)),GH+[0,0,12])
    p.add(tube([(-140,10,334),(-178,10,334)],6.4,14),'gefraest')
    for i in range(6):p.add(rev([(6.4,-2.2),(8.6,-1.4),(8.6,1.4),(6.4,2.2)],14).xf(aim((-1,0,0)),(-147-i*5.4,10,334)),'gummi')
    return p
BPO=V3([124,-122,398])
def bremspedal():
    """Alupedal rechts mit gezahnter Trittfläche, Rückarm zum Hauptzylinder"""
    p=P();p.add(lathe([(0,-10),(15,-10),(15,8),(0,8)],24,1).xf(aim((1,0,0)),BPO),'gefraest');p+=bolt(8,14,5,typ='inbus').xf(aim((1,0,0)),BPO+[8,0,0]);c=spline([BPO+[2,6,0],V3([128,-92,384]),V3([138,-52,362]),V3([146,-14,358]),V3([148,6,362])],24);p.add(flachstab_x(c,[13,10,8,8,10],[5,4.6,4.4,4.6,5]),'gefraest')
    n=11;o=np.concatenate([np.stack([np.linspace(-21,21,n),8+np.where(np.arange(n)%2,4.5,0)],1),[(21,-3),(-21,-3)]])
    for x in(142,160,176):p.add(ext(V3(o),-2.4,2.4,.6,k=1).xf(YZR,(x,2,366)),'gefraest')
    p.add(ext(rrect(40,38,4),-3,2,1,[circle(7,14,(-8,0)),circle(7,14,(9,0))],k=1).xf(t=(159,2,366)),'gefraest');p.add(flachstab_x(spline([BPO+[-2,-6,-4],V3([116,-168,382]),V3([113,-210,372])],12),[10,8,8],[4,4,4]),'gefraest');return p
def geber_hinten():
    """Hauptbremszylinder hinten rechts mit Druckstange, Schlauch zum Sattel"""
    a=V3([116,-214,398]);b=V3([116,-238,498]);d=unit(b-a);p=P();p.add(sdf_geo(lambda x,y,z:smin(smin(s_cyl(x,y,z,tuple(a+d*8),tuple(a+d*84),13.5,2),s_cap(x,y,z,tuple(a+d*78),tuple(a+d*96),10,8),5),smin(s_cyl(x,y,z,(112,-212,430),(122,-212,430),8.5,1.5),s_cyl(x,y,z,(112,-222,470),(122,-222,470),8.5,1.5),2),5),(96,-262,392),(136,-194,508),2.6,tris=950),'gefraest')
    for y,z in((-206,430),(-216,470)):p+=bolt(6,11,5,typ='inbus').xf(aim((1,0,0)),(122.4,y-4,z))
    p.add(rev([(13,8),(14,4),(11,-2),(6,-6)][::-1],20).xf(aim(d),a),'gummi');p.add(tube([a-d*4,V3([113,-210,378])],3.4,8),'edelstahl');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(113,-210,376),(8,7,9),2),(102,-220,364),(124,-200,388),2.6,tris=200),'edelstahl');p+=bolt(6,9,3).xf(aim((1,0,0)),(121,-210,374))
    c=b+d*2;p.add(tube(spline([c,c+[0,-8,24],V3([109,-286,562]),V3([90,-314,598]),V3([80,-330,632]),V3([86,-324,660])],26),5.4,10),'gummi');p.add(rev([(0,0),(14,0),(15.4,2),(15.4,32),(13.6,34),(0,34)],22).xf(t=(86,-324,658)),'plastik')
    return p
def schlauch_h():
    """Bremsschlauch hinten auf der Schwinge, an der Schwingenachse vorbei"""
    p=zug([V3([118,-226,446]),V3([122,-262,452]),V3([112,-330,440]),V3([112,-440,412]),V3([112,-540,392]),V3([98,-590,392]),V3([82,-606,392])],3.7,40,'gummi',False);p.add(rev([(9,-4),(9,4)],16).xf(aim((1,0,0)),(80,-610,392)),'edelstahl');p+=bolt(10,14,6).xf(aim((1,0,0)),(84,-610,392))
    for y in(-340,-460):p.add(ext(rrect(16,10,2),0,14,1,k=1).xf(t=(112,y,np.interp(y,[-460,-340],[393,423]))),'plastik')
    return p
# ================================================================ Luftkasten, Kühler, Kabel
LKA=[(-197,796),(-172,790),(-161,771),(-186,730),(-230,686),(-260,642),(-286,634),(-311,650),(-332,694),(-352,732),(-356,750),(-341,763),(-300,775),(-250,784)]
LKR=[5,8,8,20,16,14,10,8,20,8,6,8,20,20]
def luftkasten():
    """Kasten hinter dem Seitenteil, beide Seiten ganz beklebt (Fuge 2-3 mm), gerippter Ansaugstutzen zum Vergaser, Schmutzzunge vor dem Hinterrad"""
    s=rbf([(-197,796,112),(-165,780,106),(-161,771,102),(-230,686,108),(-262,642,104),(-311,650,122),(-352,740,131.5),(-300,775,128),(-260,730,122),(-300,700,125),(-341,763,130),(-250,784,120)],2.);f=lambda y,z:np.stack([s(y,z)-.7,y,z],1);F=flaeche(rund(LKA,LKR));a=haut(F,f,16,16,3.,'plastik','plastik',(0,-260,710));h=lambda y,z:np.stack([s(y,z),y,z],1)
    G=F.buffer(-.55);p=a+a.mir()+dek(P(haut(G,h,14,14,0,'lack',weg=(0,-260,710),rand=False).it[0]).both())
    p.add(sdf_geo(lambda x,y,z:smax(s_poly(y,z,V3(LKA))+4,np.abs(x)-98,8),(-104,-364,628),(104,-154,802),8,tris=800),'plastik')
    a_=V3([20,-206,690]);b=V3([4,-74,632]);d=unit(b-a_);c=spline([a_,a_+d*40,b-d*20,b],40);r=np.interp(np.linspace(0,1,40),[0,.5,.8,1],[46,42,33,27])+1.8*np.sin(np.linspace(0,1,40)*2*np.pi*8);p.add(tube(c,r,20,exakt=True),'gummi');p.add(rev([(27,-4),(29.4,-4),(29.4,4),(27,4)],28).xf(aim(d),b-d*8),'edelstahl')
    # Zunge: Kunststoffschale mit Mittelsicke, oben am Kasten, seitlich an den Heckstreben verschraubt
    k=spline(V3([(0,-318,676),(0,-338,622),(0,-362,556),(0,-386,494),(0,-403,440)]),17);w=np.interp(k[:,2],[440,470,560,640,676],[24,34,52,64,66]);v=np.linspace(-1,1,13);Q=np.stack([np.stack([v*b_,q[1]+9*np.abs(v)**3+3.4*np.exp(-(v*b_/9)**2),q[2]+0*v],1) for q,b_ in zip(k,w)]);p+=T.schale(Q,3.,'gummi','gummi',(0,-250,560))
    for e in(1,-1):p.add(ext(rrect(22,30,4),-2,2,.6,k=1).xf(aim((0,-.93,.36),(1,0,0)),(e*69,-329,634)),'gummi');p+=bolt(6,13,3.4,typ='inbus').xf(aim((0,-.93,.36)),(e*70,-331,634.6));p.add(tube([(e*70,-327,634),(e*88,-326,643)],6,10),'schwarz')
    return p
def kuehler():
    """zwei Wasserkühler mit Lamellengitter, Schlauch und Verschlussstutzen"""
    o,u=V3([0,320,846]),V3([0,290,637]);d=unit(o-u);n=unit(np.cross([1.,0,0],d));n=n if n[1]>0 else -n;L=np.linalg.norm(o-u);M=np.stack([V3([1.,0,0]),np.cross(n,[1.,0,0]),n],1);M=M if M[2,1]>0 else M@np.diag([-1.,-1,1]);c=(o+u)/2;p=P()
    for s in(1,-1):
        k=c+V3([s*70,0,0]);p.add(ext(rrect(94,L-34,2),-15,15,1,k=1).xf(M,k),'schwarz')
        for e in(1,-1):p.add(ext(rrect(97,20,5),-19,19,2.5,k=2).xf(M,k+d*e*(L/2-9)),'schwarz')
        x=np.arange(-45,45.1,3.);g=grid(np.stack([np.stack([x,np.full(len(x),y_),15.1+2.2*(np.arange(len(x))%2)],1) for y_ in(-L/2+20,L/2-20)]));q_=g.V[g.T];g=g if np.cross(q_[:,1]-q_[:,0],q_[:,2]-q_[:,0])[:,2].sum()>0 else g.flip();p.add(g.xf(M,k),'gummi')
        for i in range(9):p.add(ext(rrect(3.2,L-62,1.2,45),18.4,24.6,.8,k=1,bot=False).xf(M,k+V3([-42+i*10.5,0,0])+d*17),'plastik')      # senkrechte Lamellen
        for i in range(14):p.add(ext(rrect(3.0,24,1.,45),18.4,23.6,.6,k=1,bot=False).xf(M,k+V3([-42.9+i*6.6,0,0])-d*(L/2-25)),'plastik')      # kurze Schlitze unten
        for e,b_ in((L/2-12,8),(-(L/2-38.5),5),(-(L/2-11),7)):p.add(ext(rrect(98,b_,2.4),18.2,25,1.2,k=1).xf(M,k+d*e),'plastik')
        for e in(-1,1):q=k+V3([-s*50,0,0])+d*e*70;p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,tuple(q),(8,7,9),2),tuple(q-12),tuple(q+12),3.4,tris=140),'schwarz');p+=bolt(6,11,4,typ='hex').xf(aim(n),q+n*7.4)
    for e in(-46,44):
        p.add(ext(rrect(128,18,4),-19,-15.4,.8,k=1).xf(M,c+d*e),'schwarz')
        for x in(-52,52):p+=bolt(6,11,4).xf(aim(-n),c+d*e+[x,0,0]-n*19)
    p.add(tube([c+V3([-34,0,0])-d*(L/2-10)-n*18,c+V3([34,0,0])-d*(L/2-10)-n*18],8,14),'gummi');return p
def huellen(H,r,m='gummi',klemm=True,n=40):
    c=spline(H,max(8,int(n*.7)));p=P((tube(c,r,14,exakt=False),m,None))
    if klemm:
        c=spline(H,n)
        for a,b in((c[1],c[3]),(c[-2],c[-4])):p.add(rev([(r-.4,-4),(r+1.6,-4),(r+1.6,4),(r-.4,4)],18).xf(aim(b-a),a+unit(b-a)*7),'edelstahl');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(0,0,0),(4,3.4,5),1),(-6,-6,-7),(6,6,7),2.4,tris=90).xf(aim(b-a),a+unit(b-a)*7+aim(b-a)[:,1]*(r+4)),'edelstahl')
    return p
