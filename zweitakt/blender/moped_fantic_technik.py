#!/usr/bin/env python3
"""Fantic Caballero Motard 125 (Zweitakt): Rahmen, Heckrahmen, Motor, Vergaser, Kühler, Schläuche, Auspuff, Kette, Federbein, Rasten, Hebel, Ständer, Kabel.
Maße mm, Fahrzeugkoordinaten, ausgefedert (Baulage); gemeinsame Punkte in moped_fantic_mass.py. Schnittstelle: RAHMEN, SCHWINGE, RAD_H, knoten(B), MARKEN (siehe moped_fantic.py)."""
from moped_lib import *
import moped_teile_lib as T
from moped_technik import zug,kabelbinder
from moped_auspuff import Bahn,schelle
from scipy.interpolate import PchipInterpolator
import moped_fantic_mass as M_
YZ=T.YZ                                                                           # Zeichnung (y,z) -> Platte quer zu x
L_=dict(b=None)                                                                   # Lack ohne Dekor
GUSS=dict(b=.05,oel=.30)
AF,AR,PIV=V3(M_.AF,float),V3(M_.AR,float),V3(M_.SCHWINGE,float)
# ================================================================ Helfer (aus der Beta übernommen)
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
_bolt=bolt
def bolt(d=6,head=None,k=None,washer=True,typ='hex',ueber=None,**kw):
    """wie moped_lib.bolt, Muttern ohne gerechnetes Gewinde (spart rund 170 Dreiecke je Stück)"""
    if typ!='mutter':return _bolt(d,head,k,washer,typ=typ,**kw)
    k=k or d*.68;u=d*.34 if ueber is None else ueber;p=_bolt(d,head,k,False,typ='hex',**kw);p.add(rev([(d/2,k-.2),(d/2,k+u-.7),(d/2-.7,k+u),(0,k+u)],9),'schraube');return p
def sp(p):return p+p.mir()
def rund(pts,r,step=14):return fillet([V3(p,float) for p in pts],r,step,True)
def plz(o,x,t,m='schwarz',bev=.8,h=(),r=0,b=None):
    """Blech in der y-z-Ebene bei x (Mitte), Dicke t"""
    return P((T.platte(rund(o,r) if np.ndim(r)>0 or r else o,t,x,bev,h),m,b))
def sbolt(x,y,z,d=8,typ='hex',s=1,**k):return bolt(d,typ=typ,**k).xf(aim((s,0,0)),(x,y,z))
def flachstab_x(c,b,d,n=14):
    c=V3(c);t=np.linspace(0,1,len(c));k=np.linspace(0,1,len(b));return flachstab(c,np.interp(t,k,b),np.interp(t,k,d),n)
def huellen(H,r,m='gummi',klemm=True,n=40):
    """Schlauch mit Schellen an beiden Enden"""
    c=spline([V3(q,float) for q in H],max(8,int(n*.7)));p=P((tube(c,r,16,exakt=False),m,None))
    if klemm:
        c=spline([V3(q,float) for q in H],n)
        for a,b in((c[1],c[3]),(c[-2],c[-4])):p.add(rev([(r-.4,-4.5),(r+1.5,-4.5),(r+1.5,4.5),(r-.4,4.5)],22).xf(aim(b-a),a+unit(b-a)*7),'edelstahl');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(0,0,0),(5,3.6,5.4),1),(-7,-6,-8),(7,6,8),2.4,tris=90).xf(aim(b-a),a+unit(b-a)*7+aim(b-a)[:,1]*(r+4)),'edelstahl')
    return p
# ================================================================ Rahmen
# Seitenholm: je Station Unter-/Vorderkante (y,z), Ober-/Hinterkante (y,z), Mitte x, Dicke
HOLM=[(356,884,322,952,33,20),(300,822,268,900,58,23),(222,771,200,842,82,25),(150,742,144,803,92,25),(65,738,62,793,95,25),(-4,737,-20,790,95,25),(-42,720,-86,782,95,25),(-72,698,-114,742,95,25),(-106,671,-136,705,95,25),(-129,636,-162,656,95,25),(-150,592,-184,604,95,25),(-172,556,-207,565,95,25),(-172,520,-222,528,95,25),(-170,482,-234,492,95,25)]
def _holm(s):
    st=V3(HOLM,float)
    if s<0:k=st[:,0]<-120;st[k,4]=100.5;st[k,5]=14                                    # links innen läuft die Kette
    t=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff((st[:,:2]+st[:,2:4])/2,axis=0),axis=1))]);q=PchipInterpolator(t,st,axis=0)(np.unique(np.concatenate([np.linspace(0,t[-1],30),t[5:8]])));R=[]
    for a,b,c,d,x,w in q:
        F,H=V3([0,a,b]),V3([0,c,d]);m=(F+H)/2+[x,0,0];h=np.linalg.norm(H-F);u=(H-F)/h;o=fillet([(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)],5.5,40,True);R.append((m+o[:,:1]*V3([1.,0,0])+o[:,1:2]*u)*[s,1,1])
    g=loft(R);return g if _vol(g)>0 else g.flip()
ZUG=[(22,350,900),(40,304,808),(56,268,710),(61.8,242,630),(62,188,556),(62,132.5,468),(62,86,395),(62,28,350),(68,-47,329),(83.5,-108,331),(104,-160,338),(109,-184,350)]   # aus beiden Kundenfotos gerechnet
PLA=[(-170,566),(-208,566),(-222,528),(-236,505),(-232,470),(-226,440),(-219,400),(-211,366),(-204,338),(-194,326),(-176,328),(-168,352),(-172,392),(-178,428),(-170,445),(-150,440),(-146,470),(-160,486),(-172,510)]
def kratzer():
    """schwarze Schrammen im weißen Lack unten an den Unterzügen, wie auf den Fotos"""
    c=spline(ZUG,400);z=np.random.default_rng(7);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);a0=L[np.argmin(np.abs(c[:,1]-95))];a1=L[-1]-8;V=[];T_=[];q=lambda x:V3([np.interp(x,L,c[:,k]) for k in range(3)])
    for s in(1,-1):
        for _ in range(38):
            x=a0+(a1-a0)*z.random()**.8;l=z.uniform(8,34)*(1 if z.random()<.45 else .5);w=z.uniform(.3,1.15)*(1 if l>14 else .8);phi=rad(z.uniform(-75,20));r=[]
            for t,h in((-1,0),(-.3,1),(.5,.8),(1,0),(.4,-.7),(-.4,-1)):
                p_=q(x+t*l/2);d=unit(q(x+t*l/2+2)-q(x+t*l/2-2));o=unit(np.cross(d,[0,0,1.]));o=o if o[0]>0 else -o;u=np.cross(o,d);u=u if u[2]>0 else -u;f=phi+h*w/12.5+t*.05;r.append(p_+(o*math.cos(f)+u*math.sin(f))*12.75)
            r=V3(r)*[s,1,1];m=r.mean(0);n=np.cross(r[1]-r[0],r[3]-r[0]);y=q(x)*[s,1,1];r=r if n@(m-y)>0 else r[::-1];b=len(V);V+=list(r);T_+=[(b,b+i,b+i+1) for i in range(1,5)]
    return Geo(V3(V),np.array(T_))
def rahmen():
    """weißer Rahmen: Lenkkopf, zwei flache Seitenholme bis zur Schwingenplatte, runde Unterzüge, Querrohre, Schweißnähte"""
    p=P();a,b=V3(M_.LK_UNTEN,float),V3(M_.LK_OBEN,float);d=unit(b-a);K=aim(d);LL=float(np.linalg.norm(b-a))
    p.add(rev([(0,-2),(26,-2),(27.5,2),(27.5,12),(25,16),(25,LL-16),(27.5,LL-12),(27.5,LL-2),(26,LL+2),(0,LL+2)],36).xf(K,a),'lack',L_)
    for e in(-9,LL+2):p.add(rev([(0,0),(25,0),(25.6,1.5),(25.6,5.5),(25,7),(0,7)],34).xf(K,a+d*e),'schwarz')
    p.add(_holm(1),'lack',L_);p.add(_holm(-1),'lack',L_)
    p.add(kratzer(),'plastik');c=spline(ZUG,36);p+=sp(P((tube(c,np.full(len(c),12.5),15,exakt=True),'lack',L_)))
    # Knotenbleche am Lenkkopf zwischen Holm und Unterzug
    p+=sp(plz([(352,890),(300,828),(238,772),(262,722),(300,806)],50,4,'lack',1.2,r=[4,30,10,8,20],b=L_))
    # Querrohre
    for y,z,x,r in((58,800,88,13),(-204,548,88,13),(-184,338,104,12.5),(286,850,54,14)):p.add(tube([(-x,y,z),(x,y,z)],r,18),'lack',L_)
    p.add(tube([(-88,-146,712),(88,-146,712)],13,18),'schwarz')
    # Schwingenplatten mit Lagerauge (Loch 34), innen Achse mit Mutter
    for s,x0 in((1,83),(-1,93)):                                                   # links innen Platz für die Kette
        g=ext(rund(PLA,[4,6,14,10,20,20,20,14,10,8,8,16,20,14,10,14,14,12,14]),x0,109,3.,[circle(17.5,26,(-171,454))],k=1).xf(YZ);p.add(g if s>0 else g.mir(),'lack',L_)
        g=lathe([(17,x0-1),(25,x0-1),(25,126),(23.5,132),(20,133.5),(17,133),(17,111)],40,1.).xf(aim((1,0,0)),PIV);p.add(g if s>0 else g.mir(),'lack',L_)
    for s in(1,-1):p.add(rev([(17.4,112),(0,112)],30).xf(aim((s,0,0)),PIV),'schwarz');p+=bolt(17,26,10,typ='mutter' if s<0 else 'hex').xf(aim((s,0,0)),PIV+[s*112,0,0])
    # Dekor auf der Platte: schwarzes Feld, das nach unten in schräge Streifen ausläuft
    def st(o):return T.platte(ccw(V3(o)),.7,109.4,.2)
    q=P((st(rund([(-182,556),(-203,556),(-216,528),(-222,512),(-184,536)],3)),'plastik',None))
    for i in range(9):z=530-i*7.6;h=5.2-i*.42;y0=-184+i*.3;y1=-222-min(i,2)*4+max(i-2,0)*1.6;q.add(st([(y0,z),(y1,z-24),(y1,z-24-h),(y0,z-h)]),'plastik')
    p+=sp(q)
    # Heckrahmen angeschraubt
    ob=[(77,-131,772),(76,-200,797),(74,-330,846),(72,-470,882),(70,-560,896),(70,-643,900)];p+=sp(P((tube(spline(ob,14),10,10),'alu',None),(tube([(74,-330,846),(78,-390,792),(98,-438,738)],9,9),'alu',None),(tube([(70,-600,896),(86,-520,800),(99,-446,742)],8,9),'alu',None)))
    for y,z,x in((-330,846,74),(-600,896,70)):p.add(tube([(-x,y,z),(x,y,z)],8,8),'alu')
    p+=sp(P((lathe([(0,92),(17,92),(17,107.5),(15,109.5),(0,109.5)],28,1.).xf(aim((1,0,0)),(0,-131,772)),'lack',L_))+sbolt(109.5,-131,772,8,'inbus'))
    # Streben aus Aluminium mit dunkler Hülse oben
    u,o=V3(M_.STREBE_UNTEN,float),V3([101,-436,732]);e=unit(o-u);o2=o+e*12;m=u+(o-u)*.30;S_=aim(e,(1,0,0))
    q=P((tube([u+e*22,m],10.6,20),'gabelalu',None),(tube([m-e*2,u+(o-u)*.80],11.8,20,bev=1),'bruenier',None),(tube([u+(o-u)*.79,o2],11,20),'bruenier',None),(tube([m-e*3.4,m-e*1.4],11.4,18),'bruenier',None),(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,tuple(u+[-3,0,0]),tuple(u+e*30),9,10.6),s_cyl(x,y,z,tuple(u-[10,0,0]),tuple(u+[6,0,0]),12,2),4),tuple(u-[22,20,20]),tuple(u+[18,26,44]),2.6,tris=520),'gabelalu',None));q+=sbolt(u[0]+6.5,u[1],u[2],8,'inbus')
    q.add(tube([(100,u[1],u[2]),(122,u[1],u[2])],11,16),'lack',L_);p+=sp(q)
    # Schweißraupen
    w=[((-168,566),(-190,574),(-208,570))]
    for l in w:p+=sp(P((T.naht([(106.2,y,z) for y,z in l],2.6,6,.1,7.),'lack',L_)))
    p+=sp(P((T.naht([(26+0*k,y,z) for k,(y,z) in enumerate(((352,962),(350,925),(364,888)))],1.8,5,.3,7.),'lack',L_)))
    # Motorhalter vorn: schwarze Platten
    p+=sp(plz([(192,548),(178,556),(160,536),(140,514),(112,508),(105,492),(116,480),(136,480),(146,460),(162,464),(172,500)],75,5,'schwarz',1.2,r=[9,9,14,16,9,9,9,14,9,9,14])+sbolt(77.9,179,541,8)+sbolt(77.9,152,474,8)+sbolt(77.9,120,494,8))
    # weißes Blech zwischen den Unterzügen
    c=spline([V3([0,198,567]),V3([0,222,601]),V3([0,247,640]),V3([0,263,694])],12)+[0,9,-4];v=np.linspace(-1,1,9);p+=T.schale(np.stack([np.stack([v*64,k[1]-3*v**2,k[2]+0*v],1) for k in c]),3,'zinkguss','zinkguss',(0,150,640),dict(b=None,oel=.42))
    return p
# ================================================================ Rastenträger, Rasten
def rastentraeger():
    """rechts Aluplatte mit Fenster (trägt den Hauptbremszylinder), links schwarzer Halter für Seitenständer; Rastenaufnahmen am Unterzug"""
    p=plz([(-299,488),(-285,494),(-270,489),(-222,453),(-223,440),(-230,428),(-232,414),(-241,390),(-250,389),(-291,419),(-302,434),(-299,460)],139,6,'alu',1.4,h=[rund([(-265,455),(-250,450),(-243,427),(-244,411),(-252,408),(-269,416),(-273,437)],3.)],r=[5,7,5,5,6,20,20,4,4,6,8,20])
    for y,z in((-287,479),(-291,431),(-230,444)):p+=sbolt(142.4,y,z,6,'inbus')
    p.add(tube([(108,-236,446),(137,-232,444)],8,12),'gabelalu');p.add(tube([(108,-246,398),(137,-246,398)],8,12),'gabelalu')
    p+=plz([(-196,436),(-238,430),(-262,382),(-280,346),(-262,322),(-236,332),(-206,356),(-196,392)],-122,7,'bruenier',1.4,r=[8,12,20,10,10,12,16,14]);p+=sbolt(-126,-216,420,8,'hex',-1)+sbolt(-126,-216,382,8,'hex',-1)
    for y,z in((-216,420),(-216,382)):p.add(tube([(-104,y,z),(-120,y,z)],9,12),'lack',L_)
    for s in(1,-1):
        p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(107,-172,326),(118,-186,352),14,12),s_box(x,y,z,(121,-186,352),(9,20,13),4),7),(88,-214,306),(134,-156,370),3.,tris=620).xf(S=(s,1,1)),'lack',L_)
    return p
def raste(s):
    """breite gezackte Stahlraste mit offenem Käfig, Bolzen und Feder"""
    p=P();o=V3([0,-186,360]);A=V3([(126,0),(134,2),(140,6),(222,7),(222,-6),(140,-9),(130,-9)])
    n=17;x=np.linspace(138,212,n);zz=np.where(np.arange(n)%2,8.,1.5)
    for y0,sg in((-25,-1),(25,1)):
        q=[(134,-9)]+[(134,2)]+[(a,3+h) for a,h in zip(x,zz)]+[(214,-6),(208,-10)];p.add(ext(ccw(V3(q)),-2.4,2.4,.6,k=1).xf(np.stack([V3([s,0,0.]),V3([0,0,1.]),np.cross([s,0,0.],[0,0,1.])],1),o+[0,y0,0]),'bruenier',dict(b=None,abrieb=.30))
    m=11;y=np.linspace(-27,27,m);q=[(-27,-9)]+[(a,3+h) for a,h in zip(y,np.where(np.arange(m)%2,8.,1.5))]+[(27,-9)];p.add(ext(ccw(V3(q)),-2.4,2.4,.6,k=1).xf(YZ,o+[s*211,0,0]) if s>0 else ext(ccw(V3(q)),-2.4,2.4,.6,k=1).xf(YZ,o+[-211,0,0]),'bruenier',dict(b=None,abrieb=.30))
    for a in(156,174,192):p.add(ext(ccw(V3([(-25,-8),(25,-8),(25,7),(16,3),(8,8),(0,3),(-8,8),(-16,3),(-25,7)])),-2.,2.,.5,k=1).xf(YZ,o+[s*a,0,0]),'bruenier',dict(b=None,abrieb=.30))
    p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(132,-186,354),(10,24,8),4),(118,-214,342),(146,-158,366),3.,tris=260).xf(S=(s,1,1)),'bruenier',dict(b=None,abrieb=.30));p.add(tube([o+[s*124,-28,-4],o+[s*124,28,-4]],5,12),'edelstahl');p.add(spring((s*124,-176,370),(s*124,-196,370),7,1.5,3),'edelstahl');return p
def soziusraste(s):
    """zusammengeklappte Sozius-Raste an der Strebe (schlicht, auf den Fotos kaum zu sehen)"""
    return P()
# ================================================================ Motor: Zweitakter 125, schwarzes Gehäuse, runder Kupplungsdeckel rechts, Kickstarter rechts
KW=V3(M_.KURBEL,float);ZA=unit(V3(M_.KOPF_OBEN,float)-KW);ZQ=V3([0,ZA[2],-ZA[1]]);ZR=np.stack([V3([-1.,0,0]),ZQ,ZA],1)       # Kurbelwelle, Zylinderachse, quer nach vorn
def zp(x,q,s):return KW+ZA*s+ZQ*q+V3([x,0,0])
def zy_(p):return p.mir().xf(ZR*V3([-1,1,1]),KW)
GEH=[(-140,420),(-144,474),(-134,520),(-96,540),(-30,540),(20,528),(84,506),(118,506),(134,494),(128,474),(108,452),(96,410),(70,372),(20,352),(-70,350),(-120,376)]
KUP=[(-142,474),(-136,520),(-96,534),(-20,530),(36,524),(74,500),(84,456),(74,408),(40,374),(-20,360),(-90,366),(-128,408)]
KD=V3(M_.KUPPLUNG,float)[1:]
@cached
def gehaeuse():
    """zwei Hälften mit Trennfuge, rechts Kupplungsraum, links Zündung, vorn Halteohr, unten Rippen"""
    G,K=V3(GEH),V3(KUP)
    def fn(x,y,z):
        a=np.abs(x);d=smax(s_poly(y,z,G)+6,a-56,7);d=smin(d,smax(s_poly(y,z,G)+1.,a-7,3),3)
        d=smin(d,smax(s_poly(y,z,K)+3,np.abs(x-88)-34,6),6);d=smin(d,smax(s_poly(y,z,K)-.5,np.abs(x-97)-5,2.5),2)                 # Kupplungsgehäuse, Flansch
        r=np.sqrt((y-37)**2+(z-437)**2);d=smin(d,smax(r-74,np.abs(x+72)-30,5),7)                                                  # Zündung links
        d=smin(d,smax(np.sqrt((y+120)**2+(z-501)**2)-21,np.abs(x-104)-26,3),7)                                                    # Kickwelle
        d=smin(d,smax(np.sqrt((y+92)**2+(z-386)**2)-15,np.abs(x+66)-40,2),8)                                                      # Schaltwelle links
        d=smin(d,s_cyl(x,y,z,tuple(zp(0,0,52)),tuple(zp(0,0,80)),51,3),12);d=smin(d,s_box(x,y,z,(0,-28,548),(36,26,18),6),12)      # Zylinderfuß, Ansaugkanal
        d=smin(d,s_cap(x,y,z,(-60,123,494),(60,123,494),14,14),10);d=smin(d,s_cap(x,y,z,(-48,-130,440),(60,-130,440),15,15),8)
        return d
    return sdf_geo(fn,(-108,-162,326),(132,150,580),3.2,tris=2700,kante=None)
DX=122.                                                                          # hier sitzt der runde Deckel auf, außen 173
def motorblock():
    p=P((gehaeuse(),'kasten',dict(b=None,abrieb=.06,oel=.18)))
    # runder Kupplungsdeckel: glatt, matt, flach gewölbt, eine Schraube
    k=aim((1,0,0));o=V3([DX,*KD]);p.add(rev([(71,-6),(71,3),(70,5),(66.5,6),(66.5,22),(65.4,29),(62,36),(55,42.5),(44,47),(30,49.8),(14,51),(0,51.2)],48).xf(k,o),'kasten',dict(b=None,abrieb=.05,oel=.08))
    p.add(lathe([(9,49.4),(9,52),(7.6,52.8),(5,52.8)],24,.4).xf(k,(DX,-40,452)),'kasten');p+=sbolt(DX+51.6,-40,452,6,'inbus',washer=False)
    # Schrauben am Gehäuserand
    for y,z,x in((-110,528,121),(-30,524,121),(34,516,121),(70,492,121),(76,440,121),(58,396,121),(12,372,121),(-62,366,121),(-122,404,121),(-134,456,121)):
        c=V3([y,z],float);e=V3([-20,448],float)-c;e/=np.linalg.norm(e);y,z=c+e*5.;p.add(rev([(0,-14),(7.6,-14),(7.6,0),(6.6,1.2),(0,1.2)],10).xf(k,(x,y,z)),'kasten');p+=sbolt(x+1.2,y,z,6,'inbus',washer=False)
    # Wasserpumpe vorn rechts: zwei runde Kappen
    for y,z,r,x0,x1 in((44,503,27,104,143),(46,463,30,104,136)):p.add(rev([(r+4,x0),(r+4,x0+16),(r+2.6,x0+18),(r,x0+18),(r,x1-10),(r*.86,x1-4),(r*.55,x1),(0,x1+1)],36).xf(k,(0,y,z)),'kasten')
    for a in(30,150,270):p+=sbolt(123,44+31*math.cos(rad(a)),503+31*math.sin(rad(a)),5,'inbus',washer=False)
    p.add(tube([(124,60,503),(124,78,498),(118,100,494)],[13,12.6,12],18,fil=18),'kasten')
    # Öleinfüllschraube, Kupplungshebel mit Zug, Entlüftung
    p.add(lathe([(0,0),(14,0),(14,7),(12,9.5),(0,9.5)][1:],8,.8).xf(aim((1,0,.3)),(121,-58,522)),'plastik');p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(98,-6,546),(100,-62,556),6,4.6),s_cyl(x,y,z,(98,-6,528),(98,-6,556),9,1.5),4),(84,-74,524),(112,8,566),2.4,tris=520),'gefraest')
    # links: Zündungsdeckel, Ritzeldeckel offen (Finne), Schaltwelle
    m=aim((-1,0,0));D=(-101,37,437);p.add(rev([(76,0),(76,5),(74.6,7),(69,9.6),(58,13.4),(42,16.6),(22,18.6),(0,19)],44).xf(m,D),'kasten',dict(b=None,abrieb=.05,oel=.08))
    for a in(20,92,164,236,308):y,z=37+79*math.cos(rad(a)),437+79*math.sin(rad(a));p.add(rev([(0,-20),(7.4,-20),(7.4,0),(6.4,1.2),(0,1.2)],10).xf(m,(-104,y,z)),'kasten');p+=sbolt(-105.2,y,z,6,'inbus',-1,washer=False)
    F=[(-134,522),(-150,500),(-150,432),(-136,412),(-104,408),(-62,412),(-48,430),(-56,478),(-66,506),(-104,520)];S_=[rund([(-132,470),(-84,470),(-84,477),(-132,477)],3,30),rund([(-140,452),(-76,452),(-76,459),(-140,459)],3,30),rund([(-134,434),(-82,434),(-82,441),(-134,441)],3,30)]
    p.add(T.platte(rund(F,[8,10,14,14,16,14,14,14,14,14]),4,-104,1.4,S_),'plastik')
    for y,z in((-133,511),(-59,426),(-73,500)):p.add(tube([(-54,y,z),(-103,y,z)],6,12),'kasten');p+=sbolt(-106.4,y,z,6,'inbus',-1)
    p.add(tube([(-100,-92,386),(-124,-92,386)],8,14),'stahl')
    p+=bolt(14,20,8).xf(aim((0,0,-1)),(20,-30,350));p.add(tube([(-66,123,494),(66,123,494)],6,12),'stahl');return p
@cached
def _zylinder(b,h):
    """Wassermantel mit Fußflansch und Auslassstutzen; lokal z = Zylinderachse, y = vorn"""
    def fn(x,y,z):
        d=smax(s_box(x,y,z,(0,0,h),(49*b,47*b,46),20),np.abs(z-h)-40,3);d=smin(d,s_box(x,y,z,(0,0,79),(54,52,5),6),5);d=smin(d,s_cyl(x,y,z,(0,36,94),(0,66,92),23,3),10);d=smin(d,s_box(x,y,z,(0,64,92),(33,4,19),4),3)
        d=smin(d,s_cyl(x,y,z,(0,0,h+36),(0,0,h+43),54*b,2),7);d=smin(d,s_box(x,y,z,(48*b,-4,h),(2.4,20,16),2),1.)
        return smax(d,-s_cyl(x,y,z,(0,42,94),(0,76,92),15,.5),.6)
    return sdf_geo(fn,(-68,-66,72),(68,76,h+48),3.,tris=2300)
@cached
def _kopf_(b,h):
    def fn(x,y,z):
        r=np.sqrt(x*x+y*y);d=smax(r-54*b,np.abs(z-h-52)-9,3.5);d=smin(d,smax(r-43*b+np.clip(z-h-60,0,20)*.6,np.abs(z-h-64)-9,4),5);d=smin(d,s_cyl(x,y,z,(0,0,h+66),(0,0,h+80),17,3),6);d=smin(d,s_cyl(x,y,z,(18,28,h+62),(26,46,h+80),13.5,2),5);return d
    return sdf_geo(fn,(-64,-64,h+40),(64,66,h+92),2.8,tris=1900)
def zylinder(v='stock'):
    b,m,k={'stock':(1.,'grauguss','schwarz'),'144':(1.05,'motor','gefraest')}[v];h=124;p=P((_zylinder(b,h),m,dict(b=None,oel=.2)),(_kopf_(b,h),k,None))
    for i in range(6):a=rad(i*60+30);p+=bolt(8,12,6.5,typ='mutter',ueber=3).xf(t=(48.6*b*math.cos(a),48.6*b*math.sin(a),h+61))
    for x in(-23,23):p+=bolt(8,12,6.5,typ='mutter',ueber=4).xf(aim((0,1,-.04)),(x,68.4,92))
    for x in(-43,43):p+=bolt(8,12,6.5,typ='mutter',ueber=3).xf(t=(x,-44,84.4))
    p.add(lathe([(12,h+79),(12,h+85),(10,h+86),(8,h+88),(8,h+100),(0,h+100)],6,.5),'stahl');q=zy_(p);e=zp(0,0,h+94);d=ZA
    q.add(tube([e,e+d*32],[10.5,9.4],18),'gummi');q.add(rev([(9.4,26),(12,28),(12,40),(8,43),(0,43)],18).xf(aim(ZA),e),'gummi');q.add(tube(spline([e+d*34,e+d*44+[-6,-6,2],V3([-30,40,735]),V3([-36,20,752])],20),4,10),'gummi')
    if v!='stock':q.add(text_geo(v,FB,14,1.,.6,.2,True).xf(np.stack([ZQ,ZA,V3([1.,0,0])],1),zp(51*b+1.4,0,h)),'gefraest')
    return q
VA,VE=V3([-6,-40,566]),V3([-20,-130,622])
def vergaser(v='stock'):
    """Flachschiebervergaser 36 mm am Membrankasten, Achse steigt nach hinten; Gummiflansch, Schwimmerkammer, Deckel mit Gaszug, Benzinschlauch"""
    k={'stock':1.28,'38':1.36}[v];m={'stock':'grauguss','38':'gefraest'}[v];d=unit(VE-VA);u=unit(np.cross([1.,0,0],d));u=u if u[2]>0 else -u;R=np.stack([np.cross(u,d),u,d],1);c=VA+d*48;p=P();r0=14*k
    def fn(x,y,z):
        a=s_cyl(x,y,z,(0,0,-28),(0,0,30),18*k,2);a=smin(a,s_box(x,y,z,(0,17*k,0),(17*k,24*k,13*k),6),5);a=smin(a,s_box(x,y,z,(0,-26*k,0),(20*k,15*k,20),5),6);a=smin(a,s_box(x,y,z,(0,-9*k,0),(22*k,3,22),3),2);a=smin(a,s_cyl(x,y,z,(18*k,4,8),(28*k,4,8),5,1),3);return smax(a,r0-np.sqrt(x*x+y*y)-0*z,.6)
    p.add(sdf_geo(fn,(-36*k,-46*k,-32),(36*k,46*k,34),2.8,tris=2400),m);p.add(ext(rrect(40*k,31*k,7),41*k,47*k,2,k=2).xf(np.stack([V3([1.,0,0]),V3([0,0,-1.]),V3([0,1.,0])],1)),'schwarz');p.add(rev([(8,46*k),(8,56*k),(5,58*k),(5,62*k),(0,62*k)],16).xf(aim((0,1,0))),'schwarz')
    for x in(-15,15):p+=bolt(4,7,3,typ='slot',washer=False).xf(aim((0,-1,0)),(x*k,-41.*k,12))
    p.add(rev([(0,-49*k),(7,-49*k),(7,-40*k)],8).xf(aim((0,1,0))),'messing');q=p.xf(R,c)
    q+=huellen([VA-d*10,VA+d*2,c-d*22],25,'gummi',True,8);e=c+u*62*k;q+=zug([e,e+u*20,V3([6,-60,742]),V3([24,60,800]),V3([30,200,880])],2.8,24,'gummi',False)
    q.add(tube(spline([c+R@V3([24*k,4,8]),c+R@V3([36*k,-2,16]),V3([52,-77,642]),V3([50,-58,660]),V3([46,-36,672]),V3([14,-30,680]),V3([-14,-14,683]),V3([-34,4,690]),V3([-39,8,697])],40),4.6,10,caps=None),'schlauch');q.add(tube([(-39,8,688),(-39,8,698)],6.4,12,caps='round'),'gummi')
    q.add(tube(spline([c+R@V3([0,-48*k,0]),V3([20,-92,540]),V3([34,-134,524]),V3([38,-144,500])],14),2.8,8),'gummi');return q
def luftkasten():
    """schwarzer Filterkasten hinter dem Federbein, Ansaugstutzen, Seitenwände im Spalt zwischen Rahmen und Dreieckplatte, Schmutzlappen vor dem Hinterrad"""
    p=P();K=[(-236,800),(-250,700),(-292,628),(-330,622),(-372,672),(-430,742),(-440,800)]
    p.add(sdf_geo(lambda x,y,z:smax(s_poly(y,z,V3(K))+6,np.abs(x)-96,8),(-102,-446,616),(102,-230,804),5,tris=900),'plastik')
    # Seitenwand: gewölbtes schwarzes Blatt
    o=[(-138,770),(-146,722),(-160,690),(-186,640),(-206,598),(-236,582),(-300,586),(-330,640),(-330,776)];q=plz(o,82,4,'plastik',1.2,r=[10,20,20,20,14,20,20,30,10]);p+=sp(q)
    v=np.linspace(-1,1,13);p+=T.schale(np.stack([np.stack([v*b_,y_-14*np.abs(v)**3,z_+0*v],1) for b_,y_,z_ in((80,-117,722),(80,-120,690),(79,-126,650),(77,-139,600),(74,-146,562),(70,-150,540))]),2.6,'gummi','gummi',(0,-300,640))
    b=V3([-46,-236,672]);d=unit(VE-VA);c=spline([b,b+[-1,34,-2],VE+d*18+[-10,-6,2],VE-d*4],28);r=np.interp(np.linspace(0,1,28),[0,.4,.8,1],[34,33,29,27])+1.6*np.sin(np.linspace(0,1,28)*2*np.pi*7);p.add(tube(c,r,16,exakt=True),"gummi")
    k=spline(V3([(0,-300,690),(0,-312,630),(0,-322,560),(0,-330,500),(0,-332,452)]),15);w=np.interp(k[:,2],[452,500,570,640,690],[34,46,58,66,68]);v=np.linspace(-1,1,13);Q=np.stack([np.stack([v*b_,q[1]+10*np.abs(v)**3,q[2]+0*v],1) for q,b_ in zip(k,w)]);p+=T.schale(Q,3.,'gummi','gummi',(0,-250,560));return p
# ================================================================ Kühler, Schläuche
KN_=unit(V3([0,-.36,.933]));KH=V3([0,KN_[2],-KN_[1]])                                    # Kühler nach vorn geneigt wie der Unterzug? -> Richtung nach oben (y nach vorn) wird unten gesetzt
def _kuehler_lage():
    u=unit(V3([0,.36,.933]));n=unit(np.cross([1.,0,0],u));n=n if n[1]>0 else -n;return u,n,np.stack([np.cross(u,n),u,n],1)
def kuehler():
    """zwei schwarze Wasserkühler neben den Unterzügen, unten je ein silberner Kasten mit Stutzen nach innen"""
    u,n,M=_kuehler_lage();p=P();L=196.
    for s in(1,-1):
        k=V3([s*120,245,663])+u*88;p.add(ext(rrect(100,L-36,2),-17,17,1,k=1).xf(M,k),'schwarz')
        p.add(ext(rrect(104,26,8),-21,21,3,k=2).xf(M,k+u*(L/2-8)),'schwarz')
        x=np.arange(-48,48.1,3.2);g=grid(np.stack([np.stack([x,np.full(len(x),y_),17.1+2.2*(np.arange(len(x))%2)],1) for y_ in(-L/2+18,L/2-18)]));q_=g.V[g.T];g=g if np.cross(q_[:,1]-q_[:,0],q_[:,2]-q_[:,0])[:,2].sum()>0 else g.flip();p.add(g.xf(M,k),'gummi');p.add(g.xf(M@np.diag([-1.,1,-1]),k),'gummi')
        for e in(-52,52):p.add(ext(rrect(5,L-20,2),14,30,1,k=1).xf(M,k+V3([e,0,0])),'plastik')
        c=k-u*(L/2-6);K_=np.stack([V3([1.,0,0]),u,n],1);K_=K_ if np.linalg.det(K_)>0 else K_*[1,1,-1];p.add(ext(rrect(100,24,6),-20,20,3,k=2).xf(M,c),'grauguss',dict(oel=.45))
        a=tuple(c+[0,-3,0]);p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,tuple(c+[10,-2,2]),tuple(c+[34,-2,2]),19,17),s_cap(x,y,z,tuple(c+[8,-10,-4]),tuple(c+[-14,-30,-34]),16,12.5),10),tuple(c-[36,54,56]),tuple(c+[60,30,30]),2.8,tris=900) if s>0 else sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(110,c[1]-2,c[2]+2),(154,c[1]-2,c[2]+2),19,17),s_cap(x,y,z,(128,c[1]-10,c[2]-4),(106,c[1]-30,c[2]-34),16,12.5),10),(84,c[1]-54,c[2]-56),(180,c[1]+30,c[2]+30),2.8,tris=900).mir(),'zinkguss')
        for e in(-60,60):
            q=k+V3([-s*52,0,0])+u*e;p.add(ext(rrect(20,22,4),-2.5,2.5,.8,k=1).xf(M,q),'schwarz');p+=bolt(6,11,4).xf(aim(n),q+n*3)
    p.add(rev([(12,-10),(12,8),(15,9),(15,12),(0,12)],24).xf(M@aim((0,1,0)),V3([-138,243,663])+u*187),'alu')
    return p
def schlaeuche():
    """dicke schwarze Kühlschläuche: Kopf - Kühler oben, Kühler unten - Pumpe, Querverbindung"""
    u,n,M=_kuehler_lage();p=P();A=zp(-26,46,204);da=unit(ZA*18+ZQ*18+V3([8,0,0]))
    p+=huellen([A-da*4,A+da*18,V3([34,122,690]),V3([52,150,742]),V3([90,196,752]),V3([112,250,744]),V3([118,268,742])],14,'gummi',True,22)
    p+=huellen([V3([-118,268,742]),V3([-100,220,752]),V3([-60,170,752]),V3([0,150,748]),V3([48,152,738])],13,'gummi',True,21)
    # rechts unten: Bogen vom silbernen Kasten nach innen zum Rohr der Pumpe (Schelle bei SCHELLE_UNTEN)
    b=V3([118,100,494]);p+=huellen([V3([110,222,630]),V3([102,214,618]),V3([82,196,602]),V3([72,176,586]),V3([92,140,540]),b+[2,14,8],b],13,'gummi',True,25)
    e=V3([78,188,594.4]);K_=aim(unit(V3([-10.,-20,-16])));p.add(rev([(13,-5),(14.6,-5),(14.9,-4.4),(14.9,4.4),(14.6,5),(13,5)],26).xf(K_,e),'edelstahl');p.add(ext(rrect(12,15,2),12,19,1.,k=1).xf(aim(unit(np.cross([-10.,-20,-16],[.2,.3,-1.])),unit(V3([-10.,-20,-16]))),e),'edelstahl')
    p+=huellen([V3([-110,222,630]),V3([-102,214,618]),V3([-70,192,600]),V3([-20,188,596]),V3([30,190,594]),V3([76,186,596])],12,'gummi',True,24)
    p.add(tube(spline([V3([-120,314,846]),V3([-104,290,866]),V3([-86,262,840]),V3([-84,232,700]),V3([-76,190,520]),V3([-74,170,440])],28),3.2,6),'gummi')
    return p
# ================================================================ Rennauspuff: roher Stahl aus zwei Schalen, Anlauffarben
AUSP=[(0,140,488,14),(-7.4,211.3,486,14.1),(-5.1,240.4,477.1,14.2),(5.4,258.2,427,14.4),(17.5,246.8,406.8,16.6),(48.2,218.9,381.7,23.6),(83.4,190.8,385.8,30.4),(108.5,170.5,412.4,35.9),(126.6,154.9,444.8,40.8),(139.1,143.1,479.4,44.7),(145.8,138.2,508.8,47.2),(151.1,134.9,537,48),(152.6,130.8,569.7,48),(150.3,120,597.6,46.7),(146.3,101.9,619.8,43.9),(138.9,77.8,635.2,40.1),(127,51,642,34),(108,15,642,26),(89,-41,625,18),(80,-96,610,14),(76,-200,606,13),(88,-290,602,12),(106,-355,608,12),(124,-405,627,12),(130,-443,650,12)]   # Lage und Dicke aus den Umrissen beider Kundenfotos gerechnet
AW=V3([q[:3] for q in AUSP],float);AB=Bahn(AW,glatt=9);_AS=[float(AB.weg(q[None])[0]) for q in AW];_AS[0],_AS[-1]=0.,AB.l
_apk=PchipInterpolator(_AS,[q[3] for q in AUSP])
def ar(x):return float(_apk(np.clip(x,0,AB.l)))
KNS,RG0,RG1=100.,477.,507.                                                       # Steckverbindung Krümmer - Auspuff, dunkles Band
SD=float(AB.weg(V3([[80,-96,610]]))[0])                                         # ab hier dünnes dunkles Rohr
def _quer():
    """Querrichtungen ohne Verdrehung entlang der Bahn"""
    x=np.arange(0,AB.l,3.);D=V3([AB.d(q) for q in x]);def_=V3([1.,0,0]);k=int(480/3);N=np.zeros_like(D);n=unit(def_-D[k]*(def_@D[k]));N[k]=n
    for a,b in((range(k+1,len(x)),-1),(range(k-1,-1,-1),1)):
        for i in a:n=N[i+b];N[i]=unit(n-D[i]*(n@D[i]))
    return x,D,N
_QX,_QD,_QN=_quer()
def lage(x,w,r):
    """Punkt auf der Rohraußenseite: w Grad um die Bahn, 0 = Seite, die in der Mitte des Auspuffs nach rechts außen zeigt"""
    i=int(np.clip(round(x/3.),0,len(_QX)-1));n=_QN[i];m=np.cross(_QD[i],n);o=n*math.cos(rad(w))+m*math.sin(rad(w));return AB.p(x)+o*r,o
def _rohrs(s0,s1,n,ds,dr=0.):
    s_=np.unique(np.concatenate([np.arange(s0,s1,ds),[s1]]));return tube(V3([AB.p(x) for x in s_]),[ar(x)+dr for x in s_],n,caps='flat',exakt=True)
def _anlauf(V):
    """Hitzemaske nach Foto 1: Krümmer und Bauch oliv-messing (0,31), über dem Band dunkel (0,6) auslaufend in Graubraun (0,42)"""
    x=AB.weg(V);m=np.interp(x,[0,60,140,260,430,RG0,RG1+4,RG1+40,600,680,SD,AB.l],[.36,.33,.31,.31,.31,.33,.46,.43,.42,.40,.42,.40]);return np.clip(m+.016*np.sin(V[:,0]*.045+V[:,2]*.03)*np.sin(V[:,1]*.05+1.)+.01*np.sin(V[:,2]*.17+V[:,0]*.11),0,.6)
def _russ(V,N=None):
    x=AB.weg(V);return np.clip(np.interp(x,[0,40,KNS,170,230,300,430,RG0+9,RG0+12,RG1+12,RG1+30,RG1+58,600,680,SD,SD+60,SD+210,SD+280,AB.l],[.72,.60,.52,.48,.46,.42,.42,.46,.97,.95,.80,.58,.50,.52,.6,.75,.7,.5,.45])+.05*np.sin(V[:,0]*.06+V[:,2]*.05),0,.98)
def flachring(x,b=3.4,h=.9,n=44):
    r=ar(x);return rev([(r-.8,-b),(r+h*.4,-b),(r+h,-b*.5),(r+h,b*.5),(r+h*.4,b),(r-.8,b)],n).xf(AB.M(x),AB.p(x))
def kruemmer():
    """Flansch am Zylinder mit zwei Muttern, kurzes Rohr bis zur Steckverbindung"""
    p=P((_rohrs(0,KNS+16,26,8.,-.6),'heiss',dict(b=_anlauf,oel=_russ)));f=AB.d(2)
    p.add(ext(rund([(-34,-13),(34,-13),(34,13),(-34,13)],11,20),-2,7,1.2,[circle(14,20)],k=1).xf(aim(f,(0,0,1)),AW[0]),'bruenier')
    for x in(-23,23):p+=bolt(8,12,7,typ='mutter',ueber=5).xf(aim(f),AW[0]+[x,0,0]+f*7)
    p.add(flachring(KNS-13,3,2.2,30),'bruenier');return p
ET0,ET1=V3(M_.TOPF_VORN,float),V3(M_.TOPF_HINTEN,float);ED=unit(ET1-ET0);RT=32.5
def _feder(s0,s1,w,r):
    """Zugfeder von s0 nach s1, so weit abgehoben, dass sie auch im Bogen außen am Rohr anliegt"""
    n=lage(s0,w,1)[1];m=lage(s1,w,1)[1]
    for h in np.arange(r-.4,40,.4):
        a,b=AB.p(s0)+n*(ar(s0)+h),AB.p(s1)+m*(ar(s1)+h);q=a+(b-a)*np.linspace(0,1,15)[:,None];x=np.linspace(s0-14,s1+14,60);A=V3([AB.p(k) for k in x])
        if min((np.linalg.norm(A-k,axis=1)-V3([ar(j) for j in x])).min() for k in q)>=r-.5:break
    return a,b,m
def auspuff():
    """Bogen, Gegenkonus und dünnes Rohr in einem Stück, Steckmuffe mit Federn, dunkles Band in der Mitte, Falznähte der Schalen, schwarzer Endtopf"""
    d=dict(b=_anlauf,oel=_russ);p=P((_rohrs(KNS-2,SD+4,30,10.5),'heiss',d),(_rohrs(SD,SD+212,18,12.),'bruenier',None),(_rohrs(SD+211,AB.l+4,18,12.),'heiss',d))
    x=V3([RG0,RG0+.8,RG0+14,RG1,RG1+18,RG1+40]);p.add(tube(V3([AB.p(t) for t in x]),V3([ar(t)+q for t,q in zip(x,(-.8,.55,.6,.6,.5,-.5))]),34,caps=None,exakt=True),'heiss',dict(b=_anlauf,oel=.97));p.add(flachring(RG0+9,2.6,1.5,34),'bruenier')
    p.add(rev([(ar(KNS)-.4,-9),(ar(KNS)+2,-9),(ar(KNS)+2.6,-7),(ar(KNS)+2.6,12),(ar(KNS)+.2,16)],32).xf(AB.M(KNS),AB.p(KNS)),'heiss',d)
    # Falznaht: unten außen (bis zum Band), darüber vorn oben
    for w,a,b in((-4,KNS+24,RG1),(72,RG1,SD-30),(176,KNS+24,SD-30)):
        x=np.arange(a,b,9.);h=np.clip(np.minimum(x-a,b-x)/30,.25,1);n=V3([lage(t,w,1)[1] for t in x]);c=V3([lage(t,w,ar(t)-.8+2.6*k)[0] for t,k in zip(x,h)]);q=[]
        for c_,n_,t in zip(c,n,x):e=np.cross(AB.d(t),n_);q.append(c_+np.outer([-2.2,-1.1,0,1.1,2.2],e)+np.outer([-3.,.6,1.,.6,-3.],n_))
        g=loft(np.stack(q));p.add(g if _vol(g)>0 else g.flip(),'heiss',dict(b=.42,oel=.86))
        if w==-4:p.add(tube(V3([lage(t,w+4.2*48/max(ar(t),20),ar(t)+.1)[0] for t in x]),1.2,4),'bruenier')
    a,n=lage(RG0+9,-6,ar(RG0+9)+2.);p.add(ext(rrect(8,15,2),-1.4,1.4,.5,k=1).xf(aim(n,AB.d(RG0+9)),a),'edelstahl');p+=bolt(5,8,4,typ='inbus',washer=False).xf(aim(n),a+n*1.2)
    # Zugfedern: Steckverbindung und Halter zum Unterzug
    for w in(110,290):
        a,b,m=_feder(KNS-13,KNS+34,w,3.5);p.add(spring(a,b,3.4,.9,8,4,7),'stahl');p.add(ext(rrect(10,12,3),-1.2,1.2,.4,[circle(2,8,(0,3))],k=1).xf(aim(np.cross(AB.d(KNS+36),m),m),lage(KNS+36,w,ar(KNS+36)+2.5)[0]),'heiss',d)
    q=AB.p(570);a=V3([112,60,560]);dd=unit(a-q);e=q+dd*(ar(570)-1);p.add(tube([e,e+dd*8],[12,10],16),'bruenier');p.add(tube([e+dd*6,e+dd*18],9,16),'gummi')
    return p+endtopf()
def endtopf():
    """runder schwarzer Endtopf, 295 lang, vorn Kegel, hinten Kappe mit Rohr; Schelle mit Halter zum Heckrahmen"""
    p=P();K=aim(ED,(1,0,0));L=float(np.linalg.norm(ET1-ET0));r=RT
    p.add(rev([(12.2,-13),(14.6,-13),(15.4,-5),(19,-2.5),(r-3,-.5),(r-.4,.8),(r+1.2,2.5),(r+1.2,15),(r,16.4),(r,17.6),(r,L-26),(r+1.2,L-24.6),(r+1.2,L-8),(r-.4,L-4),(r-4,L-.8),(20,L+1),(14.5,L+1.4),(14.2,L+9),(12.4,L+9),(12,L),(12,L-60)],44).xf(K,ET0),'schwarz');p.add(rev([(12.1,L-60),(0,L-60)],24).xf(K,ET0),'gummi')
    for z in(9,L-16):
        for i in range(8):a=2*math.pi*(i+.5)/8;p.add(rev([(2.6,0),(1.8,1.1),(0,1.3)],7).xf(K@aim((math.cos(a),math.sin(a),0)),ET0+K@V3([(r+1.2)*math.cos(a),(r+1.2)*math.sin(a),z])),'edelstahl')
    z=L-46;c=ET0+ED*z;p.add(rev([(r,-9),(r+1.6,-9),(r+1.6,-6),(r+2.6,-5),(r+2.6,5),(r+1.6,6),(r+1.6,9),(r,9)],48).xf(K,c),'edelstahl');b=V3([78,-600,884]);w=unit((b-c)-ED*((b-c)@ED));e=c+w*(r+1);p.add(sdf_geo(lambda x,y,z:s_cap(x,y,z,tuple(e),tuple(e+w*20),10,9),tuple(e+w*10-26),tuple(e+w*10+26),3.,tris=360),'edelstahl');p.add(tube([e+w*12,b],7,14),'schwarz');p+=bolt(8,13,6,typ='inbus').xf(aim((1,0,0)),e+w*16+[9.5,0,0])
    return p
# ================================================================ Kette, Kettenrad, Ritzel (Teilung 15,875; 14/42 Zähne; Kettenlinie links neben dem Reifen)
KX=-80.;TG=15.875;ZK,ZR_=42,14;RK,RR_=TG/2/math.sin(math.pi/ZK),TG/2/math.sin(math.pi/ZR_);RI=V3([KX,-109,455])
def _zaehne(n,r):
    o=[]
    for i in range(n):
        a=2*math.pi*(i+.5)/n;w=TG/r
        for f,h in((-.30,-4.6),(-.09,4.4),(.09,4.4),(.30,-4.6)):o.append(((r+h)*math.cos(a+f*w),(r+h)*math.sin(a+f*w)))
    return V3(o)
def _feld(r0,r1,m,b0,b1,r):
    f=lambda R,b:[(R*math.cos(rad(m+k)),R*math.sin(rad(m+k))) for k in np.linspace(-b/2,b/2,3)];return rund(f(r0,b0)+f(r1,b1)[::-1],r,40)
@cached
def kettenrad():
    H=[circle(33,28)]+[_feld(66,93,i*60+30,38,46,5) for i in range(6)]
    p=P((ext(_zaehne(ZK,RK),-3.2,3.2,.9,H,k=1),'bruenier',dict(b=None,abrieb=.35)))
    for i in range(6):a=rad(i*60);p+=bolt(8,13,5,typ='inbus').xf(aim((0,0,-1)),(56*math.cos(a),56*math.sin(a),-3.2))
    return p
def kettenrad_():return onx(kettenrad(),AR*[0,1,1]+[KX,0,0])
def ritzel():
    p=P((ext(_zaehne(ZR_,RR_),-3.2,3.2,.7,[circle(9,16)],k=1),'bruenier',None));p+=bolt(12,20,8,typ='mutter').xf(aim((0,0,-1)),(0,0,-3.2));p.add(rev([(10,-9),(10,34)],16),'stahl');return onx(p,RI)
def kettenbahn():
    A=AR[1:];B=RI[1:];ra,rb=RK,RR_;d=B-A;L=np.linalg.norm(d);w=math.atan2(d[1],d[0]);be=math.acos((ra-rb)/L);pa=lambda c,r,t:c+r*V3([math.cos(t),math.sin(t)])
    o1,o2=pa(A,ra,w+be),pa(B,rb,w+be);u1,u2=pa(A,ra,w-be),pa(B,rb,w-be);t=np.linspace(0,1,40)[:,None];q=[o1+(o2-o1)*t+V3([0,-2.])*np.sin(t*np.pi)]
    a=np.linspace(w+be,w-be,14)[1:-1];q.append(np.stack([B[0]+rb*np.cos(a),B[1]+rb*np.sin(a)],1));q.append(u2+(u1-u2)*t+V3([0,-13.])*np.sin(t*np.pi))
    a=np.linspace(w-be,w+be-2*np.pi,60)[1:-1];q.append(np.stack([A[0]+ra*np.cos(a),A[1]+ra*np.sin(a)],1));c=np.concatenate(q);l=np.linalg.norm(np.diff(np.concatenate([c,c[:1]]),axis=0),axis=1).sum();n=2*int(round(l/TG/2));return resample(c,n,True)
def _lasche(h):
    t=np.radians([115,155,205,245]);e=TG/2;q=np.stack([-e+h*np.cos(t),h*np.sin(t)],1);return ccw(np.concatenate([q,-q]))
@cached
def kette():
    """Kette als echte Glieder: außen/innen abwechselnd, Rollen, Bolzen"""
    c=kettenbahn();n=len(c);g=[];B=[];aus=ext(_lasche(7.),0,1.8,0);inn=ext(_lasche(6.6),0,1.6,0)
    for i in range(n):
        a=c[i];b=c[(i+1)%n];m=(a+b)/2;d=unit(b-a);M=np.stack([[0,d[0],d[1]],[0,-d[1],d[0]],[1.,0,0]],1);k=aus if i%2 else inn;x=(6.8 if i%2 else 4.8);t=1.8 if i%2 else 1.6
        g.append(k.xf(M,(KX+x,m[0],m[1])));g.append(k.xf(M,(KX-x-t,m[0],m[1])));g.append(rev([(5.,-4.8),(5.,4.8)],6).xf(M,(KX,a[0],a[1])));B.append(rev([(2.4,8.6),(0,9.5)],-6).xf(M,(KX,a[0],a[1])))
    return P((join(g),'kette',.55),(join(B),'kette',.2))
def kettenfuehrung():
    """Führung unten an der Schwinge, Schleifschiene oben"""
    p=plz([(-520,262),(-528,232),(-560,196),(-622,186),(-630,206),(-606,246),(-578,300),(-540,318),(-520,300)],KX-13,4,'plastik',1,r=[8,12,16,8,8,20,14,10,10],h=[_o for _o in[rund([(-556,232),(-596,214),(-588,238),(-566,262)],5)]])+plz([(-520,262),(-528,232),(-560,196),(-622,186),(-630,206),(-606,246),(-578,300),(-540,318),(-520,300)],KX+13,4,'plastik',1,r=[8,12,16,8,8,20,14,10,10])
    p+=sbolt(KX-15.4,-546,300,6,'inbus',-1)+sbolt(KX-15.4,-606,206,6,'inbus',-1);p.add(tube([(KX-12,-606,206),(KX+12,-606,206)],6,12),'plastik');p.add(tube([(KX-12,-546,300),(KX+12,-546,300)],6,12),'plastik')
    p.add(tube([(KX+10,-546,300),(-92,-548,322)],6,10),'gabelalu');return p
# ================================================================ Federbein
FBO,FBU=V3(M_.FB_OBEN,float),V3(M_.FB_UNTEN,float)
def federbein():
    """lokal: oberes Auge = Ursprung, entlang -z; o/u/f wie moped_lib.shock"""
    L=float(np.linalg.norm(FBO-FBU));o,u,f=P(),P(),P();X=aim((1,0,0),(0,1,0))
    o.add(tube([(0,0,-8),(0,0,-L*.52)],22,30,bev=2),'schwarz');o.add(lathe([(22,-54),(32,-54),(32,-47),(22,-47)],36,1),'gefraest');o.add(lathe([(22,-45),(30,-45),(30,-39),(22,-39)],36,1),'gefraest');o.add(rev([(8,-L*.88),(8,-L*.46)],16),'chrom');o.add(rev([(8,-L*.52),(22,-L*.52)],28).flip(),'schwarz')
    u.add(lathe([(0,-L+10),(17,-L+10),(19,-L+14),(33,-L+19),(33,-L+25),(20,-L+27),(12,-L+40),(9,-L+42)],36,1.2),'gefraest');u.add(rev([(9,-L*.78),(16,-L*.77),(16,-L*.68),(9,-L*.67)],20),'gummi');f.add(feder_(-L+25,-54,28,4.6,5.2,8,24),'feder')
    eye=lambda z:P((lathe([(8,-14),(14,-14),(14,14),(8,14)],28,1.4).xf(X,(0,0,z)),'schwarz',None),(tube([(-18,0,z),(18,0,z)],7.6,16),'stahl',None))
    o+=eye(0);u+=eye(-L);o+=bolt(10,17,7).xf(X,(19,0,0))+bolt(10,17,7,typ='mutter').xf(aim((-1,0,0)),(-19,0,0));return dict(o=o,u=u,f=f,zf=(-54,-L+25))
def federbeinhalter():
    p=P()
    for x in(4,46):p+=plz([(-128,700),(-140,690),(-156,694),(-164,712),(-156,728),(-134,730)],x,5,'lack',1,r=[6,8,8,10,8,8],b=L_)
    return p
def umlenkung():
    """Alu-Umlenkung unter dem Federbein (am Rahmen, schlicht)"""
    p=sp(plz([(-196,352),(-220,340),(-330,356),(-344,372),(-330,388),(-230,384),(-204,376)],46,7,'gabelalu',1.4,r=[8,8,12,12,12,20,10]));p.add(tube([(-56,-212,360),(56,-212,360)],9,14),'stahl');p.add(tube([(-54,-328,372),(54,-328,372)],8,14),'stahl')
    p+=sbolt(50,-212,360,8,'hex')+sbolt(50,-328,372,8,'hex')+sbolt(-50,-212,360,8,'mutter',-1)+sbolt(-50,-328,372,8,'mutter',-1);return p
# ================================================================ Bedienteile
KS=V3(M_.KICKWELLE,float)
def kickstarter():
    """angeklappt nach oben, unten schwarze Nabe, schlanker blanker Stab, oben eingeklapptes blankes Trittstück"""
    p=P();p.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,(134,-120,501),(156,-120,501),15,2.5),s_cap(x,y,z,(147,-120,503),(148,-117,532),10,7),6),(126,-142,480),(164,-98,548),2.6,tris=800),'schwarz');p+=bolt(8,13,5,typ='inbus').xf(aim((1,0,0)),(156,-120,501))
    c=spline([V3([148,-117,526]),V3([148,-111,560]),V3([146,-102,604]),V3([145,-95,634])],20);p.add(flachstab_x(c,[5.2,4.2,4,5],[5,4.2,4,5]),'bruenier');e=V3([145,-93,640]);p.add(sdf_geo(lambda x,y,z:s_cyl(x,y,z,tuple(e-[0,2,9]),tuple(e+[0,2,9]),8,2),tuple(e-14),tuple(e+14),2.2,tris=300),'bruenier');d=unit((.10,.96,.20));p.add(tube([e,e+d*50],[5.6,5.2],14,caps='round'),'bruenier')
    for i in range(4):p.add(rev([(5.2,-2.4),(6.6,-1.4),(6.6,1.4),(5.2,2.4)],14).xf(aim(d),e+d*(18+i*8)),'bruenier')
    return p
GH=V3([-112,-92,386])
def schalthebel():
    p=P();p.add(lathe([(0,-10),(13,-10),(13,8),(0,8)],22,1).xf(aim((-1,0,0)),GH),'gefraest');c=spline([GH+[-4,6,-2],V3([-122,-60,372]),V3([-134,-30,360]),V3([-140,-10,354])],20);p.add(flachstab_x(c,[10,8,7,8],[5,4.4,4.2,5]),'gefraest');p+=bolt(6,10,5,typ='inbus').xf(aim((0,.3,1)),GH+[0,0,12]);p.add(tube([(-138,-8,353),(-176,-8,353)],6.6,14),'gefraest')
    for i in range(6):p.add(rev([(6.6,-2.2),(9,-1.4),(9,1.4),(6.6,2.2)],14).xf(aim((-1,0,0)),(-145-i*5.4,-8,353)),'gummi')
    return p
BPO=V3([128,-230,358])
def bremspedal():
    """Alupedal: Lager hinter der Raste, Arm im Bogen darüber, vorn gezahnte Trittfläche"""
    p=P();p.add(lathe([(0,-12),(15,-12),(15,9),(0,9)],24,1).xf(aim((1,0,0)),BPO),'grauguss');p+=bolt(8,14,5,typ='inbus').xf(aim((1,0,0)),BPO+[9,0,0])
    c=spline([BPO+[2,6,4],V3([136,-206,391]),V3([143,-172,412]),V3([148,-141,412]),V3([151,-118,392]),V3([153,-98,375]),V3([156,-62,369])],34);p.add(flachstab_x(c,[11,12.5,13,13,12.5,11,9],[6,6,5.6,5.4,5,5,5]),'grauguss')
    n=13;o=np.concatenate([np.stack([np.linspace(-26,26,n),7+np.where(np.arange(n)%2,4.5,0)],1),[(26,-8),(-26,-8)]])
    for x in(146,166):p.add(ext(ccw(V3(o)),-2.4,2.4,.6,k=1).xf(YZ,(x,-46,376)),'grauguss')
    p.add(ext(rrect(24,52,4),-3,2,1,[circle(6,14,(0,-13)),circle(6,14,(0,13))],k=1).xf(t=(156,-46,374)),'grauguss');p.add(flachstab_x(spline([BPO+[-2,-6,-2],V3([128,-262,362]),V3([130,-300,372])],12),[10,8,8],[4,4,4]),'grauguss');return p
def geber_hinten():
    """Hauptbremszylinder hinten rechts an der Aluplatte, Behälter, Druckstange, Schlauch"""
    a=V3([134,-300,404]);b=V3([134,-296,506]);d=unit(b-a);p=P();p.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,tuple(a+d*10),tuple(a+d*92),14,2.5),s_box(x,y,z,(134,-284,456),(7,10,30),3),5),(112,-324,404),(156,-268,512),2.8,tris=900),'gefraest')
    for z in(436,476):p+=bolt(6,11,5,typ='inbus').xf(aim((1,0,0)),(141.4,-280,z))
    p.add(rev([(0,-6),(6,-6),(11,-2),(14,4),(13,8)],20).xf(aim(d),a),'gummi');p.add(tube([a-d*4,V3([131,-300,374])],3.4,8),'edelstahl');c=b+d*0;p.add(rev([(0,-4),(9,-4),(9,4),(0,4)],16).xf(aim((1,0,0)),c),'edelstahl');p.add(tube(spline([c,c+[-4,-4,18],V3([112,-306,560]),V3([92,-318,606])],20),5,10),'gummi');p.add(rev([(0,0),(14,0),(15.4,2),(15.4,32),(13.6,34),(0,34)],22).xf(t=(88,-322,606)),'plastik');return p
SPO=V3(M_.STAENDER,float)+V3([2,0,0])
def staender():
    """Seitenständer: verzinktes Rohr, ausgeklappt, kleiner flacher Fuß; Zugfeder daneben. Beim Fahren dreht ihn das Spiel nach hinten"""
    d=unit((-.20,-.40,-.895));L=326.;p=P();e=SPO+d*L;p.add(tube([SPO+d*8,e],[9.5,8.5],16),'edelstahl');p.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,tuple(SPO+[-10,0,0]),tuple(SPO+[9,0,0]),15,2),s_cap(x,y,z,tuple(SPO),tuple(SPO+d*40),11,10),6),tuple(SPO-[34,40,60]),tuple(SPO+[20,24,24]),2.8,tris=560),'gelbzink');p+=bolt(10,17,7).xf(aim((-1,0,0)),SPO-[10,0,0])
    p.add(ext(superell(26,17,2.6,28),-3,3,1.2,k=1).xf(aim(unit((-.24,0,1.)),(0,1,0)),e),'edelstahl');q=SPO+d*120+V3([0,-14,0]);p.add(tube([SPO+d*120,q],3.2,8),'edelstahl');return p
def staenderfeder():return P((spring((-131,-226,396),(-150,-318,250),6,1.5,13,5,10),'edelstahl',None))
# ================================================================ Kabel, Zündung, Kleinteile
def zuendung():
    """Zündspule, Regler, Kabelbaum, Benzinhahn, dünne Schläuche unter dem Tank"""
    p=P();p.add(spring((78,162,506),(66,176,462),5.4,1.3,10,4,8),'edelstahl')
    p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(-36,20,758),(12,28,15),4),s_cyl(x,y,z,(-36,30,758),(-36,58,752),7,1),3),(-54,-14,738),(-20,64,778),3.,tris=460),'schwarz')
    p.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,(42,-6,722),(42,-6,700),10,2),smin(s_cap(x,y,z,(42,-6,708),(62,-2,710),7,6),s_cap(x,y,z,(42,-6,708),(40,-30,704),5,4.5),3),3),(28,-40,690),(74,12,730),2.4,tris=520).xf(t=(-81,14,-8)),'schwarz');p.add(tube([(-39,8,710),(-39,16,800)],5,10),'schwarz')
    p.add(tube(spline([V3([-70,40,520]),V3([-84,-30,600]),V3([-80,-90,690]),V3([-70,0,756]),V3([-60,140,800]),V3([-40,270,880]),V3([-30,330,980])],32),4.8,7),'gummi');p.add(tube(spline([V3([-70,-90,690]),V3([-70,-200,800]),V3([-60,-420,876]),V3([-20,-700,926])],20),4,6),'gummi')
    # Kupplungszug vom Lenker zum Hebel am Motor, Sicherung am Rahmen
    p+=zug([V3([20,350,930]),V3([30,240,850]),V3([28,120,770]),V3([30,40,690]),V3([58,0,610]),V3([88,-26,572]),V3([100,-52,558])],3.,30,'gummi',False)
    for q,d,r in((V3([-84,-30,600]),(0,-.5,.85),5.),(V3([-60,140,800]),(0,.9,.4),5.)):p+=kabelbinder(q,unit(d),r,2.4,'plastik',(-1,0,0))
    return p
# ================================================================ Schnittstelle zum Zusammenbau
RAHMEN={'rahmen':rahmen,'rastentraeger':rastentraeger,'federbeinhalter':federbeinhalter,'umlenkung':umlenkung,'motorblock':motorblock,'ritzel':ritzel,'luftkasten':luftkasten,'kuehler':kuehler,'schlaeuche':schlaeuche,'zuendung':zuendung,'geber_hinten':geber_hinten,'staenderfeder':staenderfeder}
SCHWINGE={'kette':kette,'kettenfuehrung':kettenfuehrung}
RAD_H={'kettenrad':kettenrad_}
def knoten(B):
    nd=B.node
    for v in('stock','144'):nd('zylinder__'+v,'frame',lambda v=v:zylinder(v))
    for v in('stock','38'):nd('vergaser__'+v,'frame',lambda v=v:vergaser(v))
    nd('luftfilter__stock','frame',lambda:P());nd('kruemmer__stock','frame',kruemmer);nd('auspuff__stock','frame',auspuff);B.mk('auslass','frame',AW[0],AB.d(4));B.mk('flansch','frame',AB.p(KNS),AB.d(KNS));B.mk('fx_exhaust','frame',ET1+ED*9,ED)
    z=aim(FBO-FBU,(0,1,0))[:,2];L=float(np.linalg.norm(FBO-FBU));RM=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);f=federbein() if B.an('daempfer') else dict(o=P(),u=P(),f=P(),zf=(-54,-L+25));q=lambda p:(lambda:p.xf(RM,FBO))
    nd('daempfer__stock','frame',q(f['o']),FBO,RM);nd('daempfer__stock__u','daempfer__stock',q(f['u']),FBU,RM);nd('daempfer__stock__f','daempfer__stock',q(f['f']),FBO+RM@V3([0,0,f['zf'][0]]),RM)
    for k,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+k,'frame',lambda s=s:raste(s),(s*124,-186,356))
    nd('kickstarter','frame',kickstarter,KS,np.diag([-1.,-1,1]));nd('gear_lever','frame',schalthebel,GH);nd('brake_pedal','frame',bremspedal,BPO);nd('kickstand','frame',staender,SPO)
MARKEN={}
if __name__=='__main__':                                                          # nur dieses Teil als Schnellbild: python3 moped_fantic_technik.py --bild=motor
    import moped_bau as mb
    def build(only=None,tausch=None):
        B=mb.Bau(only,tausch);B.bloecke('frame',RAHMEN);B.bloecke('swingarm',SCHWINGE,None,PIV);B.bloecke('wheel_r',RAD_H,'swingarm',AR);knoten(B)
        for n in B.N:n.build()
        print('Dreiecke',{n.name:n.tris for n in B.N if n.tris});return B.N
    mb.hauptprogramm('fantic_technik',build)
