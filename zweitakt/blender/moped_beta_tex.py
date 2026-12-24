#!/usr/bin/env python3
"""Beta 50 Supermoto: Dekorbogen (tex/dekor_beta.png) und Anzeige (tex/tacho_beta.png). Muster frei entworfen: dunkles Lila mit vielen kleinen scharfen Zacken, dazwischen Weiß und Flieder.
Durchsichtig = Lackfarbe des Mopeds (kräftiges Lila), dadurch bleibt das Moped umlackierbar. Lage der Felder: moped_beta_plastik.uv_*"""
import os,math,numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from moped_beta_plastik import BW,BH,PX,SHR,SEI,EIN,KL,ML,MT,PK
from moped_lib import FB,FX,FS
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/mopeds/tex/'
W=(240,240,246,255);P=(84,30,196,0);M=(118,62,208,255);D=(38,22,94,255);L=(214,194,238,255);L2=(186,170,232,255);PV=P      # PV = durchsichtig: dort scheint die Lackfarbe durch, umlackieren bleibt möglich
SS=2
class Feld:
    """Zeichenfeld: f(x,y in mm) -> Bildpunkte (überabgetastet)"""
    def __init__(s,im,f):s.im=im;s.d=ImageDraw.Draw(im);s.f=f
    def k(s,q):return [tuple(float(v)*SS for v in s.f(*p)) for p in q]
    def poly(s,q,c):s.d.polygon(s.k(q),fill=c)
    def linie(s,q,b,c):s.d.line(s.k(q),fill=c,width=max(1,int(b*PX*SS)),joint='curve')
    def verlauf(s,umriss,a,b,c0,c1,hart=0):
        """Fläche mit Farbverlauf von Punkt a (c0) nach b (c1); hart > 0 rastert in Splitterstufen"""
        k=np.array(s.k(umriss));x0,y0=np.floor(k.min(0)).astype(int);x1,y1=np.ceil(k.max(0)).astype(int);x0,y0=max(x0,0),max(y0,0);x1,y1=min(x1,s.im.width),min(y1,s.im.height);A,B_=np.array(s.k([a,b]));d=B_-A;X,Y=np.meshgrid(np.arange(x0,x1),np.arange(y0,y1));t=np.clip(((X-A[0])*d[0]+(Y-A[1])*d[1])/(d@d),0,1).astype(np.float32);t=t*t*(3-2*t);c=(np.array(c0,np.float32)*(1-t[...,None])+np.array(c1,np.float32)*t[...,None]).astype(np.uint8);m=Image.new('L',(x1-x0,y1-y0),0);ImageDraw.Draw(m).polygon([(px-x0,py-y0) for px,py in k],fill=255);s.im.paste(Image.fromarray(c,'RGBA'),(x0,y0),m)
    def text(s,txt,font,hoehe,a,b,farbe,rand=None,randb=0.,scher=0.,breite=1.,sperr=0.):
        """Text mit Versalhöhe hoehe (mm); Mitte a, Leserichtung nach b (beides mm im Feld); breite = Streckung, scher = Neigung"""
        q=8;px=hoehe*PX*SS;f=ImageFont.truetype(font,int(px*1.38));w=[f.getlength(ch) for ch in txt];sp_=sperr*PX*SS/max(breite,.01);tw=sum(w)+sp_*(len(txt)-1);r=int(randb*PX*SS)+2;Wd,Hd=int(tw+px*1.2+2*r),int(px*2+2*r);m=Image.new('L',(Wd,Hd),0);d=ImageDraw.Draw(m);bb=f.getbbox('E');x=px*.6+r;y=(Hd-(bb[3]-bb[1]))/2-bb[1]
        for ch,ww in zip(txt,w):d.text((x,y),ch,fill=255,font=f);x+=ww+sp_
        A,B_=np.array(s.k([a,b]));e=(B_-A)/np.linalg.norm(B_-A);n=np.array([-e[1],e[0]]);T_=np.stack([e*breite,n-e*scher],1);I=np.linalg.inv(T_);O=A-T_@np.array([Wd/2,Hd/2]);c=-I@O
        def leg(mm,col):
            z=mm.transform(s.im.size,Image.AFFINE,(I[0,0],I[0,1],c[0],I[1,0],I[1,1],c[1]),Image.BILINEAR);s.im.paste(Image.new('RGBA',s.im.size,col),(0,0),z)
        k=np.array([T_@np.array(v)+O for v in((0,0),(Wd,0),(Wd,Hd),(0,Hd))]);x0,y0=np.maximum(np.floor(k.min(0)).astype(int)-r-2,0);x1,y1=np.ceil(k.max(0)).astype(int)+r+2;sz=(int(x1-x0),int(y1-y0));cc=c+I@np.array([x0,y0]);z=m.transform(sz,Image.AFFINE,(I[0,0],I[0,1],cc[0],I[1,0],I[1,1],cc[1]),Image.BILINEAR)
        if rand:
            g=z
            for _ in range(max(1,r//4)):g=g.filter(ImageFilter.MaxFilter(9))
            s.im.paste(Image.new('RGBA',sz,rand),(int(x0),int(y0)),g)
        s.im.paste(Image.new('RGBA',sz,farbe),(int(x0),int(y0)),z)
# ---------------------------------------------------------------- Bausteine des Musters: wenige große Keile und Blitze mit geraden Schnitten
def blitz(a,b,w,v=1,k=.10):
    """klassischer Blitz aus zwei Keilen: a und b sind die Spitzen, w = Breite, v = Drehsinn"""
    a=np.array(a,float);b=np.array(b,float);d=b-a;l=np.hypot(*d);e=d/l;n=np.array([-e[1],e[0]])*v;q=lambda t,h:tuple(a+e*l*t+n*w*h);return [tuple(a),q(.56,.5),q(.47,k),tuple(b),q(.44,-.5),q(.53,-k)]
def balken(a,b,w0,w1=None,s0=0.,s1=0.):
    """Balken von a nach b, an den Enden schräg geschnitten (s = Versatz der oberen Ecke in mm)"""
    w1=w0 if w1 is None else w1;a=np.array(a,float);b=np.array(b,float);e=(b-a)/np.hypot(*(b-a));n=np.array([-e[1],e[0]]);return [tuple(a+n*w0/2+e*s0),tuple(b+n*w1/2+e*s1),tuple(b-n*w1/2-e*s1),tuple(a-n*w0/2-e*s0)]
# Eigene kantige Blockbuchstaben (Einheit mm, Grundlinie v = 0, Höhe 43): Umriss und Löcher
ABC={'B':(72,[[(0,0),(62,0),(72,9),(72,17),(66,21.5),(72,26),(72,34),(62,43),(0,43)]],[[(19,9.5),(51,9.5),(53,11.5),(53,16),(51,17.5),(19,17.5)],[(19,26),(51,26),(53,27.5),(53,32),(51,33.8),(19,33.8)]]),
     'E':(69,[[(0,0),(66,0),(69,10),(19,10),(19,17),(56,17),(59,26),(19,26),(19,33),(66,33),(69,43),(9,43),(0,35)]],[]),
     'T':(70,[[(0,33),(26,33),(26,0),(45,0),(45,33),(67,33),(70,43),(0,43)]],[]),
     'A':(72,[[(0,0),(19,0),(19,11),(53,11),(53,0),(72,0),(72,35),(63,43),(13,43),(0,31)]],[[(19,20.5),(53,20.5),(53,31.5),(51,33.5),(24,33.5),(19,29)]]),
     '1':(66,[[(0,99),(0,78),(22,86),(22,0),(66,0),(66,119),(52,119)]],[])}
def zeichen(F,txt,o,e,m,farbe,h=43.,rand=None,randb=0.,luecke=9.,hoch=None):
    """Zeichenkette aus ABC: o = linkes unteres Eck, e = Leserichtung (Einheitsvektor), m = Richtung nach oben (je mm Höhe), beides (y,z)"""
    o=np.array(o,float);e=np.array(e,float);m=np.array(m,float);u=0.
    im=Image.new('L',F.im.size,0);d=ImageDraw.Draw(im)
    for ch in txt:
        b,U,H=ABC[ch];f=lambda q:[tuple(o+e*(x+u)+m*y) for x,y in q]
        for q in U:d.polygon(F.k(f(q)),fill=255)
        for q in H:d.polygon(F.k(f(q)),fill=0)
        u+=b+luecke
    if rand:
        from scipy.ndimage import distance_transform_edt
        bb=im.getbbox();e=17*PX*SS;r=int(randb*PX*SS+e)+3;bx=(max(bb[0]-r,0),max(bb[1]-r,0),min(bb[2]+r,im.width),min(bb[3]+r,im.height));a=np.asarray(im.crop(bx))>127;g=distance_transform_edt(distance_transform_edt(~a)<=e+randb*PX*SS)>e      # Rand, schmale Lücken zwischen den Buchstaben mit gefüllt
        F.im.paste(Image.new('RGBA',(bx[2]-bx[0],bx[3]-bx[1]),rand),bx[:2],Image.fromarray((g*255).astype(np.uint8)))
    F.im.paste(Image.new('RGBA',F.im.size,farbe),(0,0),im)
def glut(F,umriss,c,r,farbe):
    """weicher runder Farbfleck innerhalb eines Umrisses"""
    k=np.array(F.k(umriss));x0,y0=np.maximum(np.floor(k.min(0)).astype(int),0);x1,y1=np.ceil(k.max(0)).astype(int);x1,y1=min(x1,F.im.width),min(y1,F.im.height);C=np.array(F.k([c])[0]);X,Y=np.meshgrid(np.arange(x0,x1),np.arange(y0,y1));q=np.clip(1-np.hypot(X-C[0],Y-C[1])/(r*PX*SS),0,1);q=q*q*(3-2*q);m=Image.new('L',(x1-x0,y1-y0),0);ImageDraw.Draw(m).polygon([(a-x0,b-y0) for a,b in k],fill=255)
    F.im.paste(Image.new('RGBA',m.size,farbe),(int(x0),int(y0)),Image.fromarray((np.asarray(m)/255.*q*farbe[3]).astype(np.uint8)) if farbe[3] else m)
G=(58,50,92,255);RS=(164,110,212,255);BL=(50,28,132,255);DL=(66,32,158,255);VI=(140,70,220,255)                                             # feine dunkle Linien, rosiges Flieder
def zack(a,b,w,k=3,v=1,s=.55,r=0):
    """scharfer Blitz mit k Zacken je Seite: Spitzen a und b, w = größte Breite, v = Drehsinn, r = Zufallszahl für ungleiche Zähne"""
    q=np.random.default_rng(r+7);a=np.array(a,float);b=np.array(b,float);d=b-a;l=np.hypot(*d);e=d/l;n=np.array([-e[1],e[0]])*v;p=lambda x,h:tuple(a+e*l*x+n*w*h);o=[p(0,0)];u=[];m=k+1.
    for i in range(k):
        x=(i+1)/m+q.uniform(-.22,.22)/m;h=.5*(1-.55*abs(2*x-1))*q.uniform(.8,1.15);g=s*q.uniform(.8,1.2)/m;o+=[p(x+g*.80,h),p(x-g*.62,h*q.uniform(-.10,.30))]
        x=(i+.65)/m+q.uniform(-.22,.22)/m;h=.5*(1-.55*abs(2*x-1))*q.uniform(.8,1.15);g=s*q.uniform(.8,1.2)/m;u+=[p(x+g*.62,-h*q.uniform(-.10,.30)),p(x-g*.80,-h)]
    return o+[p(1,0)]+[c for i in range(k-1,-1,-1) for c in(u[2*i],u[2*i+1])]
def nadel(a,b,w):
    """langer Splitter: Breite w bei a, Spitze b"""
    a=np.array(a,float);b=np.array(b,float);e=(b-a)/np.hypot(*(b-a));n=np.array([-e[1],e[0]]);return [tuple(a+n*w*.5+e*w*.7),tuple(b),tuple(a-n*w*.5-e*w*.7)]
def splitter(F,L,c):
    """viele Zacken einer Farbe: (a, b, Breite, Zähne[, Drehsinn]); 0 Zähne = Nadel"""
    for i,q in enumerate(L):F.poly(nadel(*q[:3]) if q[3]==0 else zack(*q[:4],q[4] if len(q)>4 else 1,r=i*13+int(abs(q[0][0]))),c)
def seite(F,li):
    """eine Fahrzeugseite in Fahrzeugmaßen (y,z); beide Seiten gleich aufgebaut, nur Schrift und Zahl laufen in Leserichtung"""
    p=F.poly;v=F.verlauf;S=lambda c,*L:splitter(F,L,c)
    p([(470,560),(470,1000),(-960,1000),(-960,560)],W)
    # ---- Nase: oben weiß, nach unten Flieder, davor dunkles Lila mit Zacken bis an den Schriftzug
    v([(440,838),(330,872),(262,851),(183,803),(180,738),(290,730),(350,776)],(336,850),(286,776),W,RS)
    v([(322,752),(300,780),(276,790),(286,796),(244,812),(252,817),(214,828),(192,806),(196,792),(228,766),(262,738)],(306,770),(214,806),PV,BL)
    p([(300,752),(268,778),(274,782),(240,798),(247,789),(222,796),(246,764),(262,742)],D)
    S(D,((352,800),(238,838),23,3,-1),((338,784),(262,806),11,2))
    S(W,((318,786),(238,816),9,3),((292,764),(236,790),6,2,-1),((372,806),(306,824),7,2))
    S(PV,((372,820),(300,836),8,2),((306,824),(250,846),6,0),((392,828),(348,838),5,0));S(VI,((330,772),(284,782),6,0),((262,802),(222,812),5,0))
    p([(300,862),(262,861),(205,881),(196,879),(256,853.5),(188,812),(192,809)],G);p([(284,874),(240,882),(150,890),(104,884),(150,884.5),(238,877)],G);S(PV,((340,872),(268,880),5,0))
    # ---- Schulter und Fläche hinter dem Fenster: kräftig lila, nach hinten fast schwarzlila, helle Splitter
    v([(136,866),(112,928),(40,930),(-60,900),(-230,870),(-230,796),(-150,809),(-60,790),(26,769),(20,790),(4,798),(26,808),(-6,818),(12,829),(-14,836),(12,842),(50,850),(100,864)],(112,880),(-46,842),PV,BL)
    v([(-46,872),(-230,846),(-230,800),(-168,808),(-100,822),(-130,828),(-60,846),(-82,850),(-40,858)],(-60,850),(-190,826),BL,D)
    p([(94,880),(20,867),(34,863),(-26,850),(48,855),(38,860)],W);S(M,((86,898),(-20,874),15,3),((-6,866),(-110,842),9,2,-1),((-96,846),(-196,832),7,2))
    S(BL,((104,908),(36,884),13,2),((60,874),(6,862),6,0));S(L2,((40,890),(-30,874),4,0),((-120,852),(-204,838),4,0),((-70,838),(-150,828),3.4,0))
    S(W,((16,846),(-92,840),3.6,0),((-24,802),(-150,824),5,0),((-118,836),(-186,826),6,2))
    # ---- weißes Band mit Schriftzug, zur Bank hin ins Lila gezackt, darunter eine feine Kante
    v([(296,743.5),(236,750),(214,758),(120,772),(30,790),(40,768),(100,748),(186,734)],(250,740),(90,775),L,W)
    p([(236,738),(192,734),(100,752),(0,774.5),(-168,817),(-150,815.5),(-90,804.5),(-96,808),(0,786),(100,764),(192,746)],W)
    p([(276,744.5),(190,741.5),(100,758.5),(0,781),(-100,803.5),(-158,819),(-158,816.5),(-100,800),(0,777.6),(100,755.4),(190,738.5),(276,741)],G)
    p([(214,747),(150,755),(60,775),(78,768),(66,768),(150,752)],M)
    p([(52,766),(52,792),(-4,801),(-4,778)] if li else [(-18,781),(-18,801),(-52,808),(-52,789)],W)      # ruhiger Grund unter der Schrift
    if li:zeichen(F,'BETA',(243,750),(-1.055,.168),(-.70,.93),BL,rand=W,randb=5.4,luecke=9)
    else:zeichen(F,'BETA',(-104,797.),(1.055,-.168),(.60,.93),BL,rand=W,randb=5.4,luecke=9)
    for a,b in(((270,858),(192,809)),((284,853),(203,800))):p(balken(a,b,2.6),G)
    # ---- Schenkel: oben Flieder, darunter Lila bis Dunkellila, weiße und dunkle Splitter
    v([(300,560),(300,741),(180,738),(180,560)],(246,740),(232,672),RS,PV);v([(300,560),(300,664),(262,650),(270,644),(226,632),(234,626),(180,612),(180,560)],(250,656),(226,596),PV,D)
    S(BL,((292,730),(196,712),18,3),((290,700),(182,694),10,2,-1),((286,668),(214,648),12,2));S(W,((282,700),(184,730),15,3),((276,664),(188,706),19,3,-1),((262,628),(206,662),9,3));S(L,((284,722),(214,738),5,0),((268,612),(214,632),4,0));S(M,((276,640),(206,610),7,2),((262,606),(222,590),5,0))
    # ---- Tankeinsatz: Flieder, ein weißer Keil quer, dunkle Zacken unter der Kante und eine lange Spitze
    v([(178,732),(178,752),(100,756),(58,764),(104,672),(124,676)],(150,756),(98,694),RS,L);v([(84,700),(20,742),(-40,722),(10,680),(60,680)],(78,694),(-10,726),RS,L);p([(48,768),(84,722),(76,718),(108,672),(90,672),(48,722),(56,725),(20,760)],W)
    S(BL,((160,744),(66,759),12,4),((78,752),(8,772),10,3,-1));S(PV,((52,722),(-66,772),17,3,-1),((26,706),(-34,726),9,2),((146,726),(92,742),8,2));S(D,((20,746),(-84,786),18,4),((-30,734),(-74,756),7,2));S(W,((132,700),(100,730),6,2),((12,716),(-36,740),5,0))
    # ---- Luftkasten: vorn dunkle Zacken, große dunkle Spitze von oben, Mitte violett, unten dunkel mit weißem Balken
    LK=[(-150,626),(-150,790),(-197,799),(-250,787),(-300,777.5),(-341,765),(-356,750),(-352,732),(-332,694),(-309,646),(-300,626)]
    v(LK,(-236,776),(-256,680),L,M);glut(F,LK,(-336,712),66,VI);glut(F,LK,(-212,700),64,BL)
    p([(-150,804),(-222,800),(-208,790),(-240,780),(-206,774),(-222,764),(-186,756),(-196,748),(-150,736)],BL);p([(-150,776),(-190,788),(-182,778),(-206,774),(-178,764),(-150,752)],D)
    S(W,((-158,762),(-262,792),16,3),((-168,742),(-240,772),13,3,-1),((-178,722),(-216,750),8,2));S(M,((-170,750),(-214,764),5,0))
    p([(-262,794),(-296,786),(-276,764),(-284,763),(-254,722),(-262,722),(-226,676),(-244,722),(-236,722),(-256,764),(-247,764)],BL);S(PV,((-226,752),(-214,692),13,2),((-300,770),(-268,722),8,2),((-322,762),(-290,726),7,0));S(D,((-272,784),(-240,716),7,2))
    S(W,((-236,692),(-322,730),24,3),((-248,672),(-314,702),13,2,-1),((-222,704),(-262,730),7,2));S(L,((-276,752),(-322,740),4,0))
    p([(-240,630),(-246,652),(-262,662),(-258,668),(-296,680),(-290,686),(-326,700),(-344,664),(-300,626)],PV);p([(-256,636),(-264,656),(-292,668),(-286,674),(-324,690),(-332,660),(-300,626)],BL);S(D,((-262,644),(-316,668),13,3));p(balken((-250,657),(-354,705),6.5),W)
    # ---- Seitenteil: weißes Feld für die Zahl, unten lila nach dunkel, Zacken an der Kante zur Zahl
    v([(-300,626),(-309,650),(-352,732),(-358,722),(-416,747),(-456,768),(-520,804),(-610,900),(-600,820),(-440,680),(-340,620)],(-420,750),(-392,700),L,PV);p([(-309,640),(-346,700),(-352,697),(-404,722),(-440,732),(-480,760),(-600,880),(-600,800),(-440,660)],PV)
    v([(-309,630),(-332,686),(-372,690),(-364,696),(-412,712),(-404,718),(-456,742),(-448,748),(-506,790),(-600,858),(-600,780),(-440,650)],(-424,724),(-392,676),PV,BL);S(D,((-318,660),(-400,692),15,3),((-398,690),(-470,742),9,3,-1))
    p(balken((-346,700),(-418,739),6.5,2.),W);S(W,((-346,664),(-398,722),19,3),((-394,696),(-446,738),8,3,-1),((-452,734),(-500,778),6,2));S(M,((-334,664),(-372,674),6,0),((-420,706),(-478,752),5,0))
    # ---- oberer Rand zur Bank: Keile und lange Nadeln
    v([(-172,800),(-172,822),(-250,838),(-240,832),(-300,846),(-256,822),(-268,820),(-206,796)],(-180,808),(-290,838),D,PV);S(PV,((-212,842),(-330,862),17,3),((-226,806),(-318,800),13,3),((-246,790),(-330,786),9,2));S(BL,((-322,858),(-464,902),19,4,-1),((-300,836),(-352,846),7,2),((-440,892),(-556,922),9,3))
    p([(-190,824),(-238,832),(-206,836)],G);p([(-296,834),(-380,856),(-560,921),(-640,944),(-560,917.5),(-380,852)],G);p([(-262,806),(-330,826),(-420,868),(-330,823.5)],G)
    v([(-424,876),(-520,908),(-620,938),(-700,949),(-700,946),(-620,929),(-524,896)],(-430,880),(-690,948),D,PV)
    # ---- Zahl 11 und Name
    s=0. if li else 9.;p([(-290,793+s),(-345,827+s),(-478,890+s),(-590,934),(-478,874+s),(-345,811+s)],L);p([(-300,800+s),(-345,827+s),(-478,890+s),(-590,934),(-478,886.5+s),(-345,823.5+s)],L2)
    # Ziffern: kantige 1 mit spitzer Kerbe unter der Fahne; u = Leserichtung, v = Höhe über der Grundlinie (Steigung .424)
    Z=[(16.5,75.),(47,88.),(89,84.5),(54,-3.),(5,0.),(30.5,57.5),(37,61.),(11,55.)]
    for k in(0,1):
        q=[(-357.8-(u+k*105.4),722+.424*(u+k*105.4)+h) for u,h in Z] if li else [(-492+.92*(u+k*100),788-.424*.92*(u+k*100)+.9*h) for u,h in Z]
        c=np.mean(q,0);p_=np.array(F.k(q));F.d.line([tuple(a) for a in p_]+[tuple(p_[0]),tuple(p_[1])],fill=W,width=int(9*PX*SS),joint='curve');p(q,PV)
    a=(-411.5,852.5+s);F.text('JXLUYAN',FX,11.5,a,(a[0]-9,a[1]+4.25) if li else (a[0]+9,a[1]-4.25),D,None,0,.32,1.28,3.4)
def kotfluegel(F):
    """Draufsicht: x = Weg vom hinteren Ende, y = quer. Mitte weiß bis Flieder, Flanken und Spitze lila bis dunkel, viele Zacken"""
    F.poly([(-10,-105),(KL+10,-105),(KL+10,105),(-10,105)],W);F.verlauf([(-10,-105),(200,-105),(200,105),(-10,105)],(190,0),(20,0),W,L2);F.verlauf([(KL-330,-105),(KL+10,-105),(KL+10,105),(KL-330,105)],(KL-320,0),(KL-172,0),W,RS);F.verlauf([(KL-175,-105),(KL+10,-105),(KL+10,105),(KL-175,105)],(KL-172,0),(KL-4,0),RS,M)
    for s in(1,-1):
        q=lambda *P_:[(x,s*y) for x,y in P_];Z=lambda c,*L:splitter(F,[((a[0],s*a[1]),(b[0],s*b[1]),w,k,s*(o[0] if o else 1)) for a,b,w,k,*o in L],c)
        F.poly(q((230,104),(352,66),(338,60),(462,28),(404,54),(418,60),(330,104)),PV);F.poly(q((352,86),(418,64),(404,58),(480,34),(436,62),(446,68),(396,92)),D)
        F.verlauf(q((400,105),(500,56),(488,50),(600,18),(548,44),(560,50),(KL-60,34),(KL+10,30),(KL+10,105)),(500,s*50),(KL-20,s*80),PV,BL);F.poly(q((520,105),(588,70),(578,64),(KL-20,48),(KL+10,54),(KL+10,105)),DL);F.poly(q((560,92),(610,64),(604,58),(KL-8,50),(KL-30,70),(KL-22,76),(600,100)),D)
        Z(W,((470,92),(596,46),15,3),((560,54),(KL-6,20),13,3,-1),((420,84),(492,58),8,2),((610,84),(KL-10,62),7,2));Z(M,((520,80),(640,58),9,2),((380,58),(470,30),7,2));Z(BL,((600,40),(KL-30,8),10,3),((480,36),(566,12),9,2),((300,60),(372,38),8,2))
        F.poly(q((60,104),(150,60),(140,54),(232,30),(120,38),(130,46),(20,104)),PV);Z(D,((140,84),(250,52),10,3));F.poly(q((236,60),(300,36),(292,31),(372,10),(306,24),(314,29),(250,48)),L2)
def maske(F):
    """x quer (rechts = +), y = Weg von oben. Große schräge dunkle Felder oben, über dem Glas Lila mit dunklen Streifen"""
    p=lambda q,c:F.poly([(-x,y) for x,y in q],c);Z=lambda c,*L:splitter(F,[((-a[0],a[1]),(-b[0],b[1]),*o) for a,b,*o in L],c)
    F.poly([(-130,-8),(130,-8),(130,200),(-130,200)],W);F.verlauf([(-130,74),(130,74),(130,200),(-130,200)],(0,78),(0,126),L,(146,96,206,255))
    p([(-116,88),(-56,18),(8,12),(-10,36),(-2,38),(-34,76),(-40,70),(-50,84)],BL);p([(-108,78),(-58,24),(-8,17),(-30,40),(-22,42),(-52,68),(-60,62)],PV);p([(-116,90),(-88,58),(-62,66),(-72,72),(-58,76),(-50,86)],D)
    p([(4,76),(50,14),(110,6),(92,34),(102,36),(66,70),(62,62),(48,76)],BL);p([(18,60),(56,20),(96,14),(74,34),(82,36),(58,56),(50,50)],PV);p([(4,76),(26,48),(52,58),(42,63),(54,66),(48,76)],D)
    Z(W,((-92,64),(-14,24),8,2),((26,58),(92,18),7,2,-1));Z(PV,((-124,36),(-86,8),12,2),((126,34),(98,10),10,2),((-130,74),(-100,48),9,2),((-20,8),(36,22),8,2))
    p([(-124,114),(-70,92),(-74,99),(20,86),(-40,104),(-34,110)],BL);p([(122,96),(76,102),(82,108),(6,117),(64,122),(60,127),(116,118)],BL);p([(-20,112),(34,100),(28,106),(70,104),(10,118)],W)
    Z(D,((-118,122),(-30,112),8,3),((110,106),(40,116),6,2));Z(PV,((-128,96),(-60,84),9,3),((128,88),(70,92),8,2),((-20,126),(60,130),6,2));Z(W,((-112,104),(-58,98),5,0),((120,112),(80,114),4,0))
def schwinge(F):
    """x = Weg nach hinten 0…440, y = Höhe -28…28: durchgehend dunkles Lila, scharfe weiße und fliederne Zacken, hinten schräge Keile, ohne Wort"""
    p=F.poly;Z=lambda c,*L:splitter(F,L,c);p([(-5,-32),(445,-32),(445,32),(-5,32)],BL);F.verlauf([(-5,-32),(150,-32),(190,32),(-5,32)],(0,0),(160,0),D,BL);F.verlauf([(150,-32),(340,-32),(376,32),(190,32)],(170,0),(330,0),BL,DL)
    p([(-5,-32),(180,-32),(70,-25),(80,-21),(-5,-14)],D);p([(130,32),(300,32),(210,24),(222,20),(120,22)],D)
    Z(M,((30,16),(190,24),9,3),((160,-20),(330,-14),12,3,-1),((210,14),(340,22),8,2));Z(L2,((70,-14),(214,-22),6,0),((236,20),(330,10),5,0),((10,22),(64,16),5,0))
    Z(W,((24,-8),(126,12),17,2),((132,-12),(262,12),20,3,-1),((250,-16),(322,0),9,2));Z(L,((108,8),(170,16),5,0),((96,-12),(150,-20),4,0))
    for x,b,c in((318,12,W),(338,30,D),(376,10,L),(396,60,PV)):p([(x,32),(x+b,32),(x+b+34,-32),(x+34,-32)],c)
def dekor():
    im=Image.new('RGBA',(BW*SS,BH*SS),P);q=lambda y0,y1:im
    def feld(box,f,mal,*a):
        """jedes Feld einzeln malen, damit nichts ins Nachbarfeld läuft"""
        x0,y0,x1,y1=box;t=Image.new('RGBA',((x1-x0)*SS,(y1-y0)*SS),P);mal(Feld(t,lambda u,v:tuple(np.array(f(u,v))-[x0,y0])),*a);im.paste(t,(x0*SS,y0*SS))
    feld((0,6,BW,1196),lambda y,z:(20+(440-y)*PX,20+(985-z)*PX),seite,True)
    feld((0,1198,BW,2388),lambda y,z:(20+(y+945)*PX,1210+(985-z)*PX),seite,False)
    feld((0,2390,1846,BH),lambda s,x:(20+s*PK,2400+(x+105)*PX),kotfluegel)
    feld((1850,2390,2620,BH),lambda x,t:(1860+(x+130)*PX,2420+t*PX),maske)
    feld((2640,2404,BW,2580),lambda a,h:(2660+a*PX,2410+(28-h)*PX),schwinge);feld((2640,2604,BW,2780),lambda a,h:(2660+(440-a)*PX,2610+(28-h)*PX),schwinge)
    ImageDraw.Draw(im).rectangle((2660*SS,2800*SS,3060*SS,3060*SS),fill=(196,78,24,255))                        # Rückstrahler (dunkles Orange)
    im=im.resize((BW,BH),Image.BOX);os.makedirs(OUT,exist_ok=True);im.save(OUT+'dekor_beta.png',optimize=True);return im
def tacho():
    """LCD im Ruhezustand: Felder und unbeleuchtete Segmente, keine festen Messwerte"""
    w,h=1024,488;im=Image.new('RGB',(w,h),(150,162,140));d=ImageDraw.Draw(im);y=np.linspace(0,1,h)[:,None,None];im=Image.fromarray((np.asarray(im,float)*(1.06-.14*y)).astype(np.uint8));d=ImageDraw.Draw(im);g=(134,146,126);s=(28,32,28);f=lambda p,q:ImageFont.truetype(p,q)
    def seg(x,y,b,l,t,c):
        for (a0,b0,a1,b1) in((0,0,1,0),(0,.5,1,.5),(0,1,1,1),(0,0,0,.5),(1,0,1,.5),(0,.5,0,1),(1,.5,1,1)):
            X0,Y0,X1,Y1=x+a0*b,y+b0*l,x+a1*b,y+b1*l;e=t*.62;k=t/2
            if b0==b1:d.polygon([(X0+e*.3,Y0),(X0+e,Y0-k),(X1-e,Y0-k),(X1-e*.3,Y0),(X1-e,Y0+k),(X0+e,Y0+k)],fill=c)
            else:d.polygon([(X0,Y0+e*.3),(X0+k,Y0+e),(X0+k,Y1-e),(X0,Y1-e*.3),(X0-k,Y1-e),(X0-k,Y0+e)],fill=c)
    for i in range(3):seg(330+i*150,96,96,196,26,g)
    d.text((800,226),'km/h',fill=s,font=f(FX,54));d.line([(40,346),(984,346)],fill=s,width=4);d.text((44,366),'ODO',fill=s,font=f(FX,34))
    for i in range(6):seg(160+i*62,374,36,76,10,g)
    d.text((560,366),'TRIP',fill=s,font=f(FX,34))
    for i in range(4):seg(690+i*62,374,36,76,10,g)
    d.text((944,414),'km',fill=s,font=f(FX,30));d.rounded_rectangle((44,40,276,96),10,outline=s,width=4)
    for i in range(12):d.rectangle((54+i*18.4,50,54+i*18.4+12,86),fill=g)
    d.text((44,108),'BATT',fill=s,font=f(FX,32));d.text((44,232),'BETA',fill=s,font=f(FB,58));im.save(OUT+'tacho_beta.png',optimize=True);return im
def alles():dekor();tacho();print('Dekor und Tacho geschrieben:',OUT)
if __name__=='__main__':alles()
