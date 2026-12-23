#!/usr/bin/env python3
"""Schilder-Atlanten backen -> game/assets/models/kleinkram/{schilder,namen}.png + schilder.json
Amtliche Zeichen (gemeinfrei, § 5 UrhG; SVG-Fassungen Wikimedia "Public Domain") + eigene Tafeln in D-DIN (SIL OFL, nur gerendert).
schilder.json: {"zeichen":{name:[u,v,w,h, breite_m, hoehe_m, form]}, "namen":{Strasse:[u,v,w,h,b,h]}}"""
import os,io,re,json,glob,tarfile,zipfile,urllib.request
from PIL import Image,ImageDraw,ImageFont
import resvg_py
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=R+'/game/assets/models/kleinkram/'
C=os.environ.get('ZT_SCRATCH','/tmp/claude-0/s/774785565310/scratchpad')+'/signs/';UA={'User-Agent':'game-asset-builder/1.0'}
def get(u):return urllib.request.urlopen(urllib.request.Request(u,headers=UA),timeout=120).read()
SV=C+'pk/converter-0.9.0/package/dist/data-svgs/DE/svgs/'
if not os.path.isdir(SV):tarfile.open(fileobj=io.BytesIO(get('https://registry.npmjs.org/@osm-traffic-signs/converter/-/converter-0.9.0.tgz'))).extractall(C+'pk/converter-0.9.0',filter='data')
FD=C+'ddin/'
if not os.path.exists(FD+'D-DIN.otf'):zipfile.ZipFile(io.BytesIO(get('https://www.fontsquirrel.com/fonts/download/d-din'))).extractall(FD)
F=lambda n,s:ImageFont.truetype(FD+{'b':'D-DIN-Bold','r':'D-DIN','c':'D-DINCondensed-Bold','cr':'D-DINCondensed'}[n]+'.otf',int(s))
GELB,BLAU,ROT,SW,WS,GRAU=(243,198,12),(20,72,137),(193,18,28),(12,12,13),(250,250,248),(120,122,124)
Z={}  # name -> (Bild, b, h, form)
SS=3
class T:
    """Zeichenflaeche in Metern, SS-fach ueberabgetastet"""
    def __init__(s,b,h,ppm,bg,rad=.05,rand=None,rb=.012):
        s.b,s.h,s.p=b,h,ppm*SS;s.im=Image.new('RGB',(round(b*ppm)*SS,round(h*ppm)*SS),bg);s.d=ImageDraw.Draw(s.im);s.bg=bg
        if rand:s.rr(0.004,.004,b-.004,h-.004,rad,None,rand,rb)
    def rr(s,x0,y0,x1,y1,r,fill=None,rand=None,rb=.012):s.d.rounded_rectangle([x0*s.p,y0*s.p,x1*s.p,y1*s.p],r*s.p,fill=fill,outline=rand,width=max(1,round(rb*s.p)))
    def tx(s,x,y,t,g,f='b',c=SW,a='mm',mw=None):
        """g = Versalhoehe in m"""
        q=g/.70*s.p;fo=F(f,q)
        if mw:
            w=fo.getlength(t)
            if w>mw*s.p:q*=mw*s.p/w;fo=F(f,q)
        s.d.text((x*s.p,y*s.p),t,font=fo,fill=c,anchor=a);return fo.getlength(t)/s.p
    def poly(s,P,c):s.d.polygon([(x*s.p,y*s.p) for x,y in P],fill=c)
    def line(s,P,w,c):s.d.line([(x*s.p,y*s.p) for x,y in P],fill=c,width=round(w*s.p),joint='curve')
    def pfeil(s,x,y,l,w,c,rich=0):
        """Pfeil: rich 0 = hoch, 90 = rechts, Spitze bei Mitte + l/2"""
        import math
        P=[(-w/2,l/2),(-w/2,-l/2+w*1.0),(-w*1.5,-l/2+w*2.0),(-w*1.5,-l/2+w*1.0),(0,-l/2-w*.5),(w*1.5,-l/2+w*1.0),(w*1.5,-l/2+w*2.0),(w/2,-l/2+w*1.0),(w/2,l/2)];r=math.radians(rich);s.poly([(x+a*math.cos(r)-b*math.sin(r),y+a*math.sin(r)+b*math.cos(r)) for a,b in P],c)
    def out(s,n,form='rect'):Z[n]=(s.im.resize((s.im.width//SS,s.im.height//SS),Image.LANCZOS),s.b,s.h,form)
# --- amtliche Zeichen aus SVG -------------------------------------------------
def svg(n,f,b,form,ppm=480):
    s=open(SV+f'DE_{f}.svg').read();k=1100
    im=Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_string=s,width=k)))).convert('RGBA');bb=im.getbbox();im=im.crop(bb);w=round(b*ppm);h=round(im.height*w/im.width)
    # Rand nach aussen ziehen, damit beim Verkleinern nichts blutet
    im=im.resize((w,h),Image.LANCZOS);a=im.getchannel('A');bg=Image.new('RGB',im.size,(238,238,236));base=im.convert('RGB');bg.paste(base,(0,0),a.point(lambda v:255 if v>200 else v));Z[n]=(bg,b,b*h/w,form)
D='dreieck';D2='dreieck_u';K='rund';Q='quadrat'
for n,f,b,fo in [('205','205',.9,D2),('206','206',.9,'acht'),('306','306',.72,'raute'),('307','307',.72,'raute'),('301','301',.9,D),('215','215',.6,K),('222','222',.6,K),('220','220_20',.8,'rect'),
  ('250','250',.6,K),('253','253',.6,K),('260','260',.6,K),('262','262__5_5__',.6,K),('267','267',.6,K),('30','274_30',.6,K),('50','274_50',.6,K),('70','274_70',.6,K),('80','274_80',.6,K),('100','274_100',.6,K),('120','274_120',.75,K),
  ('zone30','274_1',.84,Q),('zone30e','274_2',.84,Q),('276','276',.6,K),('283','283',.6,K),('286','286',.6,K),('p','314',.6,Q),('325','325_1',.92,'rect'),('325e','325_2',.92,'rect'),('350','350_10',.6,Q),
  ('237','237',.6,K),('239','239',.6,K),('240','240',.6,K),('101','101',.9,D),('102','102',.9,D),('103l','103_10',.9,D),('103r','103_20',.9,D),('108','108__10__',.9,D),('110','110__10__',.9,D),('136','136_10',.9,D),('138','138_10',.9,D),('142','142_10',.9,D),
  ('z_landw','1026_36',.6,'rect'),('z_anl','1020_30',.6,'rect'),('z_rad','1022_10',.6,'rect'),('z_7_5','1053_33',.42,'rect'),('330','330_1',.84,Q),('330e','330_2',.84,Q),('357','357',.6,Q),('u_hoch','460_10',.45,'rect'),('p_r','316',.6,Q),
  ('bake_r','626_10',.5,'rect'),('bake_l','626_20',.5,'rect'),('leit','626_30',.75,'rect'),('schranke','600',1.0,'rect'),('800m','1001_30__800__',.6,'rect'),('100m','1004_30__100__',.6,'rect'),('259','259',.6,K),('354','354',.42,'rect')]:
    if not os.path.exists(SV+f'DE_{f}.svg'):print('fehlt',f);continue
    svg(n,f,b,fo,400 if b<.8 else 340)
def haltestelle():
    t=T(.44,.44,520,(238,238,236));t.d.ellipse([0,0,t.im.width-1,t.im.height-1],fill=GELB);r=t.im.width;t.d.ellipse([r*.035,r*.035,r*.965,r*.965],fill=(0,122,72));t.d.ellipse([r*.17,r*.17,r*.83,r*.83],fill=GELB);t.tx(.22,.222,'H',.205,'b',(0,122,72));t.out('h',K)
haltestelle()
def ort():
    t=T(1.25,.83,380,GELB,.05,SW,.014);t.tx(.625,.36,'Heimsheim',.165,mw=1.1);t.tx(.625,.62,'Enzkreis',.09,'b');t.out('ort')
    for o,km,ri in [('Mönsheim','7 km',0),('Friolzheim','4 km',0),('Perouse','4 km',0),('Hausen','4 km',0),('Malmsheim','6 km',0),('Merklingen','5 km',0),('Kammertal','',0)]:
        t=T(1.25,.83,380,GELB,.05,SW,.014);t.line([(0,.415),(1.25,.415)],.014,SW);t.tx(.545,.16 if km else .21,o,.125,mw=.9)
        if km:t.tx(.545,.325,km,.075)
        t.pfeil(1.10,.215,.24,.03,SW,ri);t.tx(.625,.625,'Heimsheim',.15,mw=1.1);t.line([(.035,.795),(1.215,.45)],.075,ROT);t.out('orte_'+o)
ort()
def pfeilw(n,txt,km,bg,c,links,sym=None,b=1.5,h=.35):
    """Pfeilwegweiser Zeichen 415/430"""
    t=T(b,h,250,bg);s=.17
    P=[(0,h/2),(s,0),(b,0),(b,h),(s,h)] if links else [(b,h/2),(b-s,0),(0,0),(0,h),(b-s,h)]
    t.d.rectangle([0,0,t.im.width,t.im.height],fill=(225,226,226));t.poly(P,c);m=.016
    Pi=[(m*2.2,h/2),(s+m*.4,m),(b-m,m),(b-m,h-m),(s+m*.4,h-m)] if links else [(b-m*2.2,h/2),(b-s-m*.4,m),(m,m),(m,h-m),(b-s-m*.4,h-m)];t.poly(Pi,bg)
    x=s+.04 if links else .06;xe=b-.06 if links else b-s-.04
    if sym:
        t.rr(x,h*.2,x+.25,h*.8,.05,BLAU if bg!=BLAU else None,WS,.014);t.tx(x+.125,h/2,sym,.10,'b',WS);x+=.31
    if km:t.tx(xe,h/2,km,.115,'b',c,'rm');xe-=.05+.075*len(km)
    t.tx(x,h/2,txt,.125,'b',c,'lm',mw=xe-x);t.out(n,'pfeil_l' if links else 'pfeil_r')
for o,km in [('Mönsheim','7'),('Friolzheim','4'),('Pforzheim','20'),('Perouse','4'),('Leonberg','14'),('Hausen','4'),('Weil der Stadt','9'),('Malmsheim','6'),('Heimsheim',''),('Heimsheim','3'),('Mönsheim','4'),('Tiefenbronn','8'),('Zentrum',''),('Merklingen','5')]:
    for l in(0,1):pfeilw(f'w_{o}{km}_{"lr"[1-l]}',o,km,GELB if o!='Zentrum' else WS,SW,bool(l))
for o in('Stuttgart','Karlsruhe'):
    for l in(0,1):pfeilw(f'a8_{o}_{"lr"[1-l]}',o,'',BLAU,WS,bool(l),'A 8',1.75,.42)
for o in('Schloss','Stadthalle','Marktplatz','Schule','Sportzentrum','Friedhof'):
    for l in(0,1):pfeilw(f'i_{o}_{"lr"[1-l]}',o,'',WS,SW,bool(l),None,1.0,.22)
def tafel(n,b,h,bg,c,fn,ppm=200,rad=.09,rb=.03):
    t=T(b,h,ppm,bg,rad,c,rb);fn(t);t.out(n)
# Vorwegweiser zur Autobahn an der L1134 (Zeichen 439/440)
def vw_nord(t): # Fahrtrichtung Norden, vor der Auffahrt Sued
    t.line([(.62,2.35),(.62,.62)],.10,SW);t.pfeil(.62,.62,.5,.10,SW);t.line([(.62,1.95),(1.05,1.55)],.10,SW);t.pfeil(1.10,1.50,.42,.10,SW,50)
    t.tx(1.0,.36,'Mönsheim',.17,'b',SW,'lm',2.1);t.tx(1.0,.68,'Friolzheim',.17,'b',SW,'lm',2.1);t.rr(1.42,1.05,3.05,2.05,.07,BLAU,WS,.02);t.rr(1.52,1.15,1.98,1.45,.06,None,WS,.018);t.tx(1.75,1.30,'8',.17,'b',WS);t.tx(2.07,1.30,'46',.13,'b',WS,'lm');t.tx(1.52,1.76,'Stuttgart',.18,'b',WS,'lm',1.45)
tafel('vw_nord',3.2,2.5,GELB,SW,vw_nord)
def vw_sued(t):
    t.line([(.62,2.35),(.62,.62)],.10,SW);t.pfeil(.62,.62,.5,.10,SW);t.line([(.62,1.95),(1.05,1.55)],.10,SW);t.pfeil(1.10,1.50,.42,.10,SW,50)
    t.tx(1.0,.36,'Heimsheim',.17,'b',SW,'lm',2.1);t.tx(1.0,.68,'Weil der Stadt',.17,'b',SW,'lm',2.1);t.rr(1.42,1.05,3.05,2.05,.07,BLAU,WS,.02);t.rr(1.52,1.15,1.98,1.45,.06,None,WS,.018);t.tx(1.75,1.30,'8',.17,'b',WS);t.tx(2.07,1.30,'46',.13,'b',WS,'lm');t.tx(1.52,1.76,'Karlsruhe',.18,'b',WS,'lm',1.45)
tafel('vw_sued',3.2,2.5,GELB,SW,vw_sued)
def kreisel(t,cy=1.35):
    import math
    cx=1.45;t.d.ellipse([(cx-.42)*t.p,(cy-.42)*t.p,(cx+.42)*t.p,(cy+.42)*t.p],outline=SW,width=round(.10*t.p));t.line([(cx,t.h-.15),(cx,cy+.4)],.10,SW);t.line([(cx,cy-.4),(cx,cy-.6)],.10,SW);t.pfeil(cx,cy-.63,.4,.10,SW);t.line([(cx+.4,cy),(cx+.72,cy)],.10,SW);t.pfeil(cx+.78,cy,.36,.10,SW,90);t.line([(cx-.4,cy),(cx-.72,cy)],.10,SW);t.pfeil(cx-.78,cy,.36,.10,SW,-90)
def vw_gew(t):
    kreisel(t);t.tx(1.45,.30,'Mönsheim',.15,mw=1.3);t.rr(1.98,.42,2.78,.98,.05,BLAU,WS,.016);t.tx(2.38,.70,'A 8',.18,'b',WS);t.tx(2.42,1.62,'Gewerbe-',.09,'b',SW);t.tx(2.42,1.76,'gebiet',.09,'b',SW);t.tx(.5,1.62,'JVA',.12)
tafel('vw_kreisel',2.9,2.5,GELB,SW,vw_gew)
def vw_west(t):
    kreisel(t,1.58);t.tx(1.45,.28,'Friolzheim',.15,mw=1.6);t.tx(1.45,.55,'Pforzheim',.15,mw=1.6);t.rr(1.98,.78,2.78,1.30,.05,BLAU,WS,.016);t.tx(2.38,1.04,'A 8',.18,'b',WS);t.tx(2.36,1.95,'Mönsheim',.12,mw=.9)
tafel('vw_west',2.9,2.7,GELB,SW,vw_west)
# Autobahn
def ab_ank(t):t.tx(1.35,.40,'46',.24,'b',WS,'lm');t.d.rounded_rectangle([.30*t.p,.18*t.p,1.10*t.p,.62*t.p],.06*t.p,outline=WS,width=round(.028*t.p));t.tx(.70,.40,'A 8',.22,'b',WS);t.tx(.3,1.05,'Heimsheim',.32,'b',WS,'lm',2.9);t.tx(.3,1.62,'1000 m',.26,'b',WS,'lm')
tafel('a_ank',3.5,2.0,BLAU,WS,ab_ank,150)
def ab_vor(ziele,ab):
    def f(t):
        t.line([(.75,3.6),(.75,.9)],.16,WS);t.pfeil(.75,.75,.6,.16,WS);t.line([(.75,2.9),(1.35,2.3)],.16,WS);t.pfeil(1.40,2.25,.55,.16,WS,45);t.rr(1.5,.25,2.25,.72,.07,None,WS,.03);t.tx(1.87,.485,'A 8',.24,'b',WS)
        for i,z in enumerate(ziele):t.tx(1.5,1.02+i*.42,z,.27,'b',WS,'lm',2.9)
        for i,z in enumerate(ab):t.tx(1.95,2.05+i*.40,z,.25,'b',WS,'lm',2.5)
        t.tx(1.95,2.05+len(ab)*.40+.06,'500 m',.20,'b',WS,'lm')
    return f
tafel('a_vor_ka',4.6,3.7,BLAU,WS,ab_vor(['Karlsruhe','Pforzheim-Süd'],['Heimsheim','Mönsheim']),150)
tafel('a_vor_s',4.6,3.7,BLAU,WS,ab_vor(['München','Stuttgart'],['Heimsheim','Weil d. Stadt','Mönsheim']),150)
def br_g(ziele):
    def f(t):
        t.rr(.3,.25,1.15,.78,.07,None,WS,.03);t.tx(.725,.515,'A 8',.27,'b',WS);t.d.ellipse([1.35*t.p,.30*t.p,2.25*t.p,.73*t.p],fill=(0,122,72));t.tx(1.80,.515,'E 52',.18,'b',WS)
        for i,z in enumerate(ziele):t.tx(.3,1.22+i*.52,z,.32,'b',WS,'lm',5.6)
        for x in(1.1,3.2,5.3):t.pfeil(x,2.72,.55,.13,WS,180)
    return f
tafel('b_ka',6.4,3.2,BLAU,WS,br_g(['Karlsruhe','Basel · Pforzheim-Süd']),130)
tafel('b_s',6.4,3.2,BLAU,WS,br_g(['München · Stuttgart','Rutesheim']),130)
def br_a(ziele):
    def f(t):
        t.rr(.25,.25,1.0,.78,.07,WS,WS,.03);t.tx(.625,.515,'46',.27,'b',BLAU)
        for i,z in enumerate(ziele):t.tx(.25,1.15+i*.44,z,.27,'b',WS,'lm',2.9)
        t.pfeil(2.75,.72,.62,.14,WS,45)
    return f
tafel('b_ab_ka',3.4,3.2,BLAU,WS,br_a(['Heimsheim','Mönsheim']),130)
tafel('b_ab_s',3.4,3.2,BLAU,WS,br_a(['Heimsheim','Weil d. Stadt','Mönsheim']),130)
def ausf(t):t.tx(1.1,.42,'Ausfahrt',.24,'b',WS,mw=1.95);t.pfeil(1.1,.98,.62,.14,WS,45)
tafel('ausfahrt',2.2,1.45,BLAU,WS,ausf,170)
for q,ri in(('l',-1),('r',1)):
    t=T(1.5,.5,300,ROT,.0)
    for i in range(3):
        x=.25+i*.5;t.poly([(x-.13*ri,.02),(x+.09*ri,.25),(x-.13*ri,.48),(x-.13*ri+.13*ri-.0,.48),(x+.22*ri,.25),(x,.02)],WS)
        if i:t.line([(i*.5,0),(i*.5,.5)],.012,(230,230,228))
    t.out('kurve_'+q)
def blk(n):
    def f(t):
        y0=.62 if n==3 else .32
        for i in range(n):
            y=1.72-i*.38;t.poly([(.10,y),(.10,y-.22),(.80,y-.52),(.80,y-.30)],WS)
        if n==3:t.tx(.45,.32,'46',.24,'b',WS)
    return f
for n in(1,2,3):tafel(f'bk{n}',.9,2.0,BLAU,WS,blk(n),170,.07,.025)
for km in('225,0','225,5','226,0','226,5'):
    t=T(.62,.40,320,BLAU,.03,WS,.012);t.tx(.31,.125,'A 8',.10,'b',WS);t.tx(.31,.275,km,.125,'b',WS);t.out('km'+km)
t=T(.32,.20,560,WS,.02,ROT,.012);t.tx(.055,.10,'H',.075,'b',SW,'lm');t.tx(.275,.058,'100',.045,'b',SW,'rm');t.tx(.11,.145,'2,4',.036,'b',SW,'lm');t.tx(.275,.145,'5,1',.036,'b',SW,'rm');t.line([(.11,.10),(.28,.10)],.005,SW);t.out('hydrant')
t=T(.40,.12,560,(236,196,20),.01);t.tx(.2,.06,'Gelber Diamant',.0,'b') if 0 else None;t.out('gelb')
# Haltestellen
for n,li in {'See':('652','653','762'),'Ludwig-Uhland-Schule':('652','762','952'),'Schafwäsche':('652','653','762'),'Marktplatz':('652','653','762'),'Brunnenstraße':('762',),'Justizvollzugsanstalt':('652','653','762'),'Egelsee':('761',),'Kammertal':('653',),'Leonberger Straße':('652','653','762')}.items():
    t=T(.50,.62,400,WS,.02,(0,122,72),.008);t.d.rectangle([.0*t.p,.0*t.p,.5*t.p,.13*t.p],fill=(0,122,72));t.tx(.25,.066,'Heimsheim',.055,'b',WS);t.tx(.25,.205,n,.05,'b',SW,mw=.44)
    for i,l in enumerate(li):t.rr(.04+i*.145,.27,.165+i*.145,.36,.012,(226,120,20),None);t.tx(.1025+i*.145,.315,l,.042,'b',WS)
    for i in range(9):t.line([(.04,.40+i*.022),(.18+.03*((i*7)%5),.40+i*.022)],.006,GRAU);t.line([(.30,.40+i*.022),(.40+.012*((i*5)%5),.40+i*.022)],.006,GRAU)
    t.out('hs_'+n)
def absatz(t,x,y,b,z,g=.016,c=(60,60,62),seed=1):
    import random
    r=random.Random(seed)
    for i in range(z):
        q=x
        e=x+b*(1 if i%6!=5 else .55)
        while q<e:w=r.uniform(.02,.075);t.line([(q,y+i*g*1.9),(min(q+w,e),y+i*g*1.9)],g*.55,c);q+=w+.012
def info(n,titel,unter,farbe,seed):
    import random
    t=T(1.0,.75,440,(244,241,230),.01);t.d.rectangle([0,0,t.im.width,.15*t.p],fill=farbe);t.tx(.04,.066,titel,.050,'b',WS,'lm',.92);t.tx(.04,.123,unter,.022,'r',WS,'lm',.9);absatz(t,.04,.20,.40,15,.0155,seed=seed);r=random.Random(seed)
    t.d.rectangle([.50*t.p,.19*t.p,.96*t.p,.50*t.p],fill=(178,200,214));P=[(.50,.50)]+[(.50+.46*i/12,.36+.05*r.random()+.03*((i*5)%3)) for i in range(13)]+[(.96,.50)];t.poly(P,(112,140,84));P=[(.50,.50)]+[(.50+.46*i/12,.42+.04*r.random()) for i in range(13)]+[(.96,.50)];t.poly(P,(146,150,92));t.line([(.70,.50),(.735,.44),(.72,.41)],.018,(210,196,160));absatz(t,.50,.54,.46,6,.0145,seed=seed+3);t.out('info_'+n)
info('roemer','Römerstraße','Vom Neckar zum Rhein, erbaut um 90 n. Chr.',(120,60,34),3);info('bibel','Bibelweg','Tiere der Bibel',(58,92,52),5);info('natur','Natur in Heimsheim','Ein Bach ohne Barrieren',(40,104,120),8);info('stadt','Stadt Heimsheim','Willkommen in der Schleglerstadt',(20,72,137),11)
# Plakate (frei erfunden)
def plakat(n,bg,fn):
    t=T(1.18,1.74,250,bg);fn(t);t.out('plakat_'+n)
def pl1(t):
    for i in range(18):t.poly([(.59,.95),(.59+3*__import__('math').cos(i*.349),.95+3*__import__('math').sin(i*.349)),(.59+3*__import__('math').cos(i*.349+.17),.95+3*__import__('math').sin(i*.349+.17))],(224,92,32))
    t.tx(.59,.24,'ZWEITAKT',.17,'c',WS,mw=1.05);t.tx(.59,.46,'TREFFEN',.17,'c',(255,220,60),mw=1.05);r=t.p
    for x in(.33,.87):t.d.ellipse([(x-.17)*r,.93*r,(x+.17)*r,1.27*r],outline=(20,20,22),width=round(.035*r));t.d.ellipse([(x-.03)*r,1.07*r,(x+.03)*r,1.13*r],fill=(20,20,22))
    t.line([(.33,1.10),(.52,.86),(.80,.86),(.87,1.10)],.035,(20,20,22));t.line([(.80,.86),(.76,.74),(.70,.72)],.028,(20,20,22));t.poly([(.42,.83),(.58,.78),(.62,.86),(.44,.88)],(20,20,22));t.poly([(.60,.78),(.78,.80),(.77,.90),(.60,.90)],(240,236,220));t.tx(.59,1.46,'Marktplatz Heimsheim',.062,'b',WS,mw=1.05);t.tx(.59,1.60,'Samstag · 14 Uhr',.055,'r',WS)
plakat('treffen',(200,60,24),pl1)
def pl2(t):
    r=t.p
    for i,c in enumerate([(24,40,84),(38,62,120),(70,96,150)]):t.poly([(0,1.74),(0,1.0+i*.16),(.3,.85+i*.2),(.6,1.05+i*.16),(.9,.88+i*.2),(1.18,1.02+i*.16),(1.18,1.74)],c)
    t.poly([(.38,1.18),(.38,.74),(.44,.68),(.59,.56),(.74,.68),(.80,.74),(.80,1.18)],(238,214,150));t.poly([(.36,.76),(.59,.52),(.82,.76)],(150,52,40))
    for x in(.47,.59,.71):t.d.rectangle([(x-.025)*r,.84*r,(x+.025)*r,.93*r],fill=(60,48,40))
    t.tx(.59,.20,'STADTFEST',.15,'c',WS,mw=1.05);t.tx(.59,.38,'Musik · Essen · Mopeds',.055,'b',(255,214,90),mw=1.0);t.tx(.59,1.55,'Heimsheim feiert',.075,'b',WS,mw=1.0)
plakat('fest',(12,22,52),pl2)
def pl3(t):
    t.tx(.59,.30,'FLOHMARKT',.15,'c',(30,60,44),mw=1.05);t.tx(.59,.50,'rund um das Schloss',.06,'b',(30,60,44));import random;q=random.Random(4)
    for i in range(26):x,y,s=q.uniform(.12,1.06),q.uniform(.68,1.42),q.uniform(.03,.09);c=q.choice([(214,84,54),(50,120,130),(236,180,60),(120,74,120),(70,120,70)]);t.rr(x-s,y-s*.7,x+s,y+s*.7,.015,c)
    t.tx(.59,1.58,'Jeden 1. Sonntag',.07,'b',(30,60,44))
plakat('floh',(240,230,196),pl3)
def mega(t):t.tx(1.5,.52,'HUFWERK',.46,'c',(250,232,190),mw=2.7);t.tx(1.5,1.12,'Alles rund um Pferd und Weide',.15,'b',WS,mw=2.8)
tafel('mega',3.0,1.5,(22,74,66),WS,mega,130,.02,.03)
t=T(.36,.24,520,GELB);t.tx(.18,.12,'Briefe',.075,'b',SW);t.out('brief')
t=T(1.6,.30,240,(238,238,236));t.tx(.8,.15,'GLAS   bitte nach Farben trennen',.09,'b',(20,80,50),mw=1.5);t.out('glas')
# --- packen -----------------------------------------------------------------------
def pack(items,W,H,pad=6):
    im=Image.new('RGB',(W,H),(180,182,184));x=y=pad;rh=0;pos={}
    for n,i in sorted(items,key=lambda t:(-t[1].height,-t[1].width)):
        if x+i.width+pad>W:x=pad;y+=rh+pad*2;rh=0
        assert y+i.height+pad<=H,(n,y,i.height,'Atlas voll')
        # Rand verlaengern
        e=i.resize((i.width+2*pad,i.height+2*pad),Image.NEAREST,box=(0,0,i.width,i.height));im.paste(e,(x-pad,y-pad));im.paste(i.crop((0,0,i.width,1)).resize((i.width,pad)),(x,y-pad));im.paste(i.crop((0,i.height-1,i.width,i.height)).resize((i.width,pad)),(x,y+i.height));im.paste(i.crop((0,0,1,i.height)).resize((pad,i.height)),(x-pad,y));im.paste(i.crop((i.width-1,0,i.width,i.height)).resize((pad,i.height)),(x+i.width,y));im.paste(i,(x,y))
        pos[n]=[x/W,y/H,i.width/W,i.height/H];x+=i.width+pad*2;rh=max(rh,i.height)
    print('belegt bis',y+rh,'/',H);return im,pos
A,P=pack([(n,z[0]) for n,z in Z.items()],4096,4096)
J={'zeichen':{n:[round(v,6) for v in P[n]]+[round(Z[n][1],3),round(Z[n][2],3),Z[n][3]] for n in Z},'namen':{}}
names=sorted({r['n'] for r in json.load(open(R+'/game/data/map.json'))['roads'] if 'n' in r});I=[]
for n in names:
    zeig=n.replace('Verlängergung','Verlängerung');h=.17;fo=F('b',.092/.70*520*SS);w=fo.getlength(zeig)/520/SS;b=min(1.18,max(.60,w+.11));t=T(b,h,520,(16,58,122),.016,WS,.007);t.tx(b/2,h/2+.002,zeig,.092,'b',WS,mw=b-.08);I.append((n,t.im.resize((t.im.width//SS,t.im.height//SS),Image.LANCZOS)));J['namen'][n]=[0,0,0,0,round(b,3),h]
B,P=pack(I,4096,2048)
for n in names:J['namen'][n][:4]=[round(v,6) for v in P[n]]
IMP='''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/models/kleinkram/%s.png"

[params]

compress/mode=2
compress/high_quality=true
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=2
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=false
process/size_limit=0
detect_3d/compress_to=0
'''
for n,i in(('schilder',A),('namen',B)):
    i.save(OUT+n+'.png',optimize=True);print(n,os.path.getsize(OUT+n+'.png')//1024,'KB',i.size)
    if not os.path.exists(OUT+n+'.png.import'):open(OUT+n+'.png.import','w').write(IMP%n)
json.dump(J,open(OUT+'schilder.json','w'),ensure_ascii=False,separators=(',',':'));print(len(Z),'Zeichen',len(names),'Namen')
