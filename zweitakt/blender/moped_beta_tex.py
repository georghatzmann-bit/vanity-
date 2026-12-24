#!/usr/bin/env python3
"""Beta 50 Supermoto: Dekorbogen (tex/dekor_beta.png) und Anzeige (tex/tacho_beta.png). Muster frei entworfen: wenige große Keile und Blitze, weiche Verläufe Weiß zu Flieder.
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
        bb=im.getbbox();r=int(randb*PX*SS)+3;bx=(max(bb[0]-r,0),max(bb[1]-r,0),min(bb[2]+r,im.width),min(bb[3]+r,im.height));a=np.asarray(im.crop(bx))>127;g=distance_transform_edt(~a)<=randb*PX*SS
        F.im.paste(Image.new('RGBA',(bx[2]-bx[0],bx[3]-bx[1]),rand),bx[:2],Image.fromarray((g*255).astype(np.uint8)))
    F.im.paste(Image.new('RGBA',F.im.size,farbe),(0,0),im)
def glut(F,umriss,c,r,farbe):
    """weicher runder Farbfleck innerhalb eines Umrisses"""
    k=np.array(F.k(umriss));x0,y0=np.maximum(np.floor(k.min(0)).astype(int),0);x1,y1=np.ceil(k.max(0)).astype(int);x1,y1=min(x1,F.im.width),min(y1,F.im.height);C=np.array(F.k([c])[0]);X,Y=np.meshgrid(np.arange(x0,x1),np.arange(y0,y1));q=np.clip(1-np.hypot(X-C[0],Y-C[1])/(r*PX*SS),0,1);q=q*q*(3-2*q);m=Image.new('L',(x1-x0,y1-y0),0);ImageDraw.Draw(m).polygon([(a-x0,b-y0) for a,b in k],fill=255)
    F.im.paste(Image.new('RGBA',m.size,farbe),(int(x0),int(y0)),Image.fromarray((np.asarray(m)/255.*q*farbe[3]).astype(np.uint8)) if farbe[3] else m)
G=(70,64,100,255);RS=(176,128,216,255);BL=(50,28,132,255)                                             # feine dunkle Linien, rosiges Flieder
def seite(F,li):
    """eine Fahrzeugseite in Fahrzeugmaßen (y,z); beide Seiten gleich aufgebaut, nur Schrift und Zahl laufen in Leserichtung"""
    p=F.poly;v=F.verlauf
    p([(470,560),(470,1000),(-960,1000),(-960,560)],W)
    # ---- Nase: oben weiß, nach unten Flieder, wenige dunkle Blitze vor dem Schriftzug
    v([(440,838),(300,885),(262,851),(183,803),(180,738),(290,730),(350,776)],(322,846),(282,764),W,RS)
    p([(330,772),(282,800),(290,804),(214,818),(252,794),(243,789),(300,748)],PV);p([(313,762),(262,787),(243,789),(272,768),(262,763),(296,741)],D)
    p(blitz((330,806),(214,820),22,-1),D);p(blitz((352,788),(300,802),9,1),W)
    p([(300,862),(262,861),(205,881),(196,879),(256,853.5),(188,812),(192,809)],G);p([(284,874),(240,882),(150,890),(104,884),(150,884.5),(238,877)],G)
    # ---- Schulter: ein lila Feld hinter dem Fenster, danach dunkel unter der Bank
    v([(124,866),(98,924),(56,904),(-46,880),(-34,858),(12,838),(50,850),(100,864)],(110,880),(-30,850),PV,M);p([(96,878),(20,868),(34,863),(-24,852),(48,856),(36,860)],W)
    v([(-22,884),(-216,842),(-216,816),(-172,814),(-96,834),(-30,852)],(-30,866),(-200,824),D,PV);p([(-52,874),(-128,858),(-112,854),(-168,840),(-92,850),(-106,853)],M)
    # ---- weißes Band mit Schriftzug, darunter eine feine Kante
    p([(262,740),(262,762),(214,812),(100,822),(0,842),(-104,856),(-150,820),(-120,802),(0,776),(100,750),(186,736)],W)
    v([(262,738),(262,756),(120,772),(30,790),(40,768),(100,748),(186,734)],(250,740),(90,775),L,W)
    p([(276,744.5),(190,741.5),(100,758.5),(0,781),(-100,803.5),(-158,819),(-158,816.5),(-100,800),(0,777.6),(100,755.4),(190,738.5),(276,741)],G)
    if li:zeichen(F,'BETA',(243,750),(-1.055,.168),(-.70,.93),BL,rand=W,randb=4.4,luecke=9)
    else:zeichen(F,'BETA',(-104,797.),(1.055,-.168),(.60,.93),BL,rand=W,randb=4.4,luecke=9)
    for a,b in(((270,858),(192,809)),((284,853),(203,800))):p(balken(a,b,2.6),G)
    p([(214,747),(150,755),(60,775),(78,768),(66,768),(150,752)],M)
    # ---- Schenkel: oben Flieder, unten kräftig lila, zwei weiße Blitze
    v([(300,560),(300,741),(180,738),(180,560)],(250,738),(228,648),L2,PV);p([(300,560),(300,612),(180,632),(180,560)],PV)
    p([(280,728),(238,734),(180,712),(180,722),(212,733),(280,736)],M);p([(272,690),(232,706),(240,711),(184,728),(206,700),(200,695)],W);p([(268,650),(236,680),(243,684),(196,712),(212,678),(205,674),(252,628),(238,652),(246,656)],W);p([(270,622),(232,650),(238,640),(196,664),(214,636),(208,632),(262,596)],D)
    # ---- Tankeinsatz: weiß und Flieder, drei schmale Blitze
    v([(178,732),(178,752),(100,756),(58,764),(104,672),(124,676)],(140,754),(92,700),L,RS);v([(80,700),(28,734),(-36,716),(10,680),(60,680)],(70,704),(0,716),L2,L);p([(58,764),(82,722),(74,718),(104,672),(92,672),(52,726),(60,729),(40,768)],W)
    p(blitz((44,728),(-62,768),17,-1),PV);p(blitz((150,747),(66,755),9,1),D);p(blitz((-8,756),(-88,786),13,-1),D)
    # ---- Luftkasten: vorn dunkle Zacken, Mitte Flieder, unten weiße Spitze
    LK=[(-150,626),(-150,790),(-197,799),(-250,787),(-300,777.5),(-341,765),(-356,750),(-352,732),(-332,694),(-309,646),(-300,626)]
    v(LK,(-210,770),(-300,664),L,M);glut(F,LK,(-330,724),52,RS);glut(F,LK,(-222,716),40,RS)
    p([(-150,800),(-206,798),(-196,786),(-214,776),(-184,772),(-150,752)],D);p([(-150,756),(-184,771),(-222,790),(-262,789),(-226,768),(-204,752),(-172,744)],W);p([(-190,726),(-214,742),(-208,722),(-226,730),(-236,694),(-226,676)],PV)
    p([(-246,790),(-262,787),(-284,781),(-262,752),(-268,776),(-250,744),(-254,768),(-236,722),(-240,760)],W);p([(-284,781),(-306,775),(-270,736),(-262,752)],M)
    p([(-236,700),(-272,722),(-266,708),(-300,716),(-280,700),(-288,694),(-254,676)],W);p([(-248,672),(-286,690),(-280,680),(-306,680),(-264,660)],W)
    p([(-252,640),(-262,656),(-318,684),(-332,650),(-300,626)],PV);p([(-262,640),(-268,650),(-296,662),(-300,626)],D);p(balken((-258,654),(-352,703),5.5),W)
    # ---- Seitenteil: weißes Feld für die Zahl, unten lila, oben schmale Keile zur Bank
    v([(-300,626),(-309,650),(-352,732),(-358,722),(-416,747),(-456,768),(-520,804),(-610,900),(-600,820),(-440,680),(-340,620)],(-420,748),(-388,692),L,PV);p([(-309,640),(-346,700),(-352,697),(-404,722),(-440,732),(-480,760),(-600,880),(-600,800),(-440,660)],PV)
    p(balken((-346,700),(-418,739),5.5,2.),W);p([(-352,700),(-386,722),(-376,708),(-398,712),(-348,668),(-360,690)],W)
    v([(-172,800),(-172,820),(-268,836),(-286,842),(-256,822),(-268,820),(-206,796)],(-180,808),(-280,834),D,PV);p([(-222,842),(-262,836),(-318,846),(-288,858),(-296,850)],PV);p([(-190,824),(-238,832),(-206,836)],G)
    p([(-330,866),(-398,876),(-388,881),(-456,902),(-420,885),(-430,880)],D);p([(-296,834),(-380,856),(-560,921),(-640,944),(-560,917.5),(-380,852)],G)
    v([(-424,876),(-520,908),(-620,938),(-700,949),(-700,946),(-620,929),(-524,896)],(-430,880),(-690,948),D,M)
    # ---- Zahl 11 und Name
    s=0. if li else 9.;p([(-290,793+s),(-345,827+s),(-478,890+s),(-590,934),(-478,874+s),(-345,811+s)],L);p([(-300,800+s),(-345,827+s),(-478,890+s),(-590,934),(-478,886.5+s),(-345,823.5+s)],L2)
    # Ziffern: kantige 1 mit spitzer Kerbe unter der Fahne; u = Leserichtung, v = Höhe über der Grundlinie (Steigung .424)
    Z=[(16.5,75.),(47,88.),(89,84.5),(54,-3.),(5,0.),(30.5,57.5),(37,61.),(11,55.)]
    for k in(0,1):
        q=[(-357.8-(u+k*105.4),722+.424*(u+k*105.4)+h) for u,h in Z] if li else [(-492+.92*(u+k*100),788-.424*.92*(u+k*100)+.9*h) for u,h in Z]
        c=np.mean(q,0);p_=np.array(F.k(q));F.d.line([tuple(a) for a in p_]+[tuple(p_[0]),tuple(p_[1])],fill=W,width=int(9*PX*SS),joint='curve');p(q,PV)
    a=(-411.5,852.5+s);F.text('JXLUYAN',FX,11.5,a,(a[0]-9,a[1]+4.25) if li else (a[0]+9,a[1]-4.25),D,None,0,.32,1.28,3.4)
def kotfluegel(F):
    """Draufsicht: x = Weg vom hinteren Ende, y = quer. Weiß und Flieder, an den Seiten lila und dunkle Zacken, vorn hell"""
    F.poly([(-10,-105),(KL+10,-105),(KL+10,105),(-10,105)],W);F.verlauf([(-10,-105),(200,-105),(200,105),(-10,105)],(190,0),(20,0),W,L2);F.verlauf([(KL-300,-105),(KL+10,-105),(KL+10,105),(KL-300,105)],(KL-270,0),(KL-40,0),W,RS)
    for s in(1,-1):
        q=lambda *P_:[(x,s*y) for x,y in P_]
        F.poly(q((250,104),(352,70),(338,64),(452,34),(404,58),(418,64),(330,104)),PV);F.poly(q((352,86),(418,64),(404,58),(470,40),(436,64),(446,70),(396,92)),D)
        F.poly(q((420,104),(512,58),(500,52),(596,20),(548,46),(560,52),(500,104)),PV);F.poly(q((520,104),(588,62),(578,56),(KL-6,36),(KL+10,44),(KL+10,105)),PV);F.poly(q((560,84),(610,56),(604,50),(KL-8,40),(KL-30,60),(KL-22,66)),D)
        F.poly(q((560,52),(600,34),(592,30),(KL-4,16),(620,32),(628,37)),W);F.poly(q((60,104),(150,60),(140,54),(232,30),(120,38),(130,46),(20,104)),PV);F.poly(q((236,60),(300,36),(292,31),(372,10),(306,24),(314,29),(250,48)),L2)
def maske(F):
    """x quer (rechts = +), y = Weg von oben. Zwei große schräge dunkel-lila Felder, darunter Fliederstreifen über dem Glas"""
    p=lambda q,c:F.poly([(-x,y) for x,y in q],c)
    F.poly([(-130,-8),(130,-8),(130,200),(-130,200)],W);F.verlauf([(-130,72),(130,72),(130,200),(-130,200)],(0,76),(0,128),L,(190,150,226,255))
    p([(-112,84),(-52,20),(6,14),(-10,36),(-2,38),(-34,74),(-40,68),(-50,80)],PV);p([(-112,84),(-86,56),(-62,64),(-72,70),(-58,74),(-50,80)],D)
    p([(6,72),(50,16),(108,8),(92,34),(100,36),(66,68),(62,60),(48,72)],PV);p([(6,72),(26,47),(50,56),(40,61),(52,64),(48,72)],D)
    p([(-122,112),(-70,92),(-74,99),(20,86),(-40,104),(-34,110)],PV);p([(122,96),(76,104),(82,109),(8,118),(64,122),(60,127),(116,118)],PV);p([(-20,112),(34,100),(28,106),(70,104),(10,118)],W)
    p([(-128,40),(-112,50),(-104,34),(-96,62),(-122,74)],L2);p([(126,44),(112,60),(114,46),(102,72),(124,78)],L2)
def schwinge(F):
    """x = Weg nach hinten 0…440, y = Höhe -28…28: vorn dunkel-lila, Mitte weiß/Flieder, hinten schräge Keile, ohne Wort"""
    p=F.poly;p([(-5,-32),(445,-32),(445,32),(-5,32)],W);F.verlauf([(90,-32),(300,-32),(300,32),(90,32)],(110,0),(290,0),L2,W)
    F.verlauf([(-5,-32),(96,-32),(122,6),(104,4),(136,32),(-5,32)],(0,0),(126,0),D,PV);p([(20,-6),(74,14),(66,4),(104,2),(48,-12),(56,-2)],W);p([(150,-18),(232,6),(222,-4),(284,-8),(196,-22),(206,-12)],L2)
    for x,b,c in((292,26,PV),(338,34,D),(392,60,PV)):p([(x,32),(x+b,32),(x+b+34,-32),(x+34,-32)],c)
    p([(236,32),(262,32),(214,-6),(224,-2),(196,-32),(180,-32),(208,4),(198,0)],L)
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
