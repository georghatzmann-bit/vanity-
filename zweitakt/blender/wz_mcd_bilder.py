"""McDonald's innen: EIGENE Bilder (Atlas 2048 x 2048): Streifenbilder Moped, Helm, Zahnrad, Ortsturm; Preistafeln (nur Text, Preise aus game/data/mcd_karte.json); Schilder.
Moped und Turm sind Umrisse unserer eigenen Modelle (blender/mcd_formen). Lage der Bilder: blender/wz_mcd_bilder.json (u0,v0,u1,v1,Breite/Hoehe). Aufruf ueber wz_mcd_tex.py bilder"""
import os,json,math
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageChops
from wz_mcd_tex import sichern,R
N=2048;SS=3;WE=(243,239,230);SW=(43,44,50);RO=(214,58,42);GE=(233,178,42);GN=(74,130,84);BR=(120,78,48)
IN='/usr/share/fonts/opentype/inter/';HIER=os.path.dirname(os.path.abspath(__file__))
def F(n,g):return ImageFont.truetype(IN+f'Inter-{n}.otf',g)
def form(n,b,x,y,s=SS,B=512,H=720):
    m=Image.open(f'{HIER}/mcd_formen/{n}.png').convert('L');h=round(b*m.size[1]/m.size[0]);a=Image.new('L',(B*s,H*s),0);a.paste(m.resize((b*s,h*s),Image.LANCZOS),(x*s,y*s));return a
def bild(teile,B=512,H=720):
    """teile = [(Maske-Zeichner oder L-Bild, Farbe, Streifenmasse (Abstand, Breite, Versatz) oder None, quer)]; spaetere schneiden sich mit Rand aus den frueheren aus"""
    im=Image.new('RGB',(B*SS,H*SS),WE);Y,X=np.mgrid[0:H*SS,0:B*SS]/SS
    for z,f,st,quer in teile:
        if callable(z):m=Image.new('L',(B*SS,H*SS),0);z(ImageDraw.Draw(m))
        else:m=z
        a=np.asarray(m,np.float32)/255
        if st and st[0]:a=a*(((Y if quer else X)+st[2])%st[0]<st[1])
        im=Image.composite(Image.new('RGB',im.size,f),im,Image.fromarray((a*255).astype(np.uint8)))
    return im.resize((B,H),Image.LANCZOS)
def k(d,*p,f=255):d.rectangle([q*SS for q in p],fill=f)
def e(d,*p,f=255):d.ellipse([q*SS for q in p],fill=f)
def bogen(x0,x1,y0,y1):
    """Rundbogen: oben halbrund"""
    def z(d):r=(x1-x0)/2;e(d,x0,y0,x1,y0+2*r);k(d,x0,y0+r,x1,y1)
    return z
def minus(z,m,rand=9,B=512,H=720):
    from PIL import ImageFilter
    a=Image.new('L',(B*SS,H*SS),0);z(ImageDraw.Draw(a));k_=m
    if callable(m):k_=Image.new('L',(B*SS,H*SS),0);m(ImageDraw.Draw(k_))
    q=k_.resize((B,H)).filter(ImageFilter.MaxFilter(2*rand+1)).resize((B*SS,H*SS)).point(lambda v:255 if v>90 else 0);return ImageChops.subtract(a,q)
def fenster(m,x0,y0,x1,y1):a=Image.new('L',m.size,0);k(ImageDraw.Draw(a),x0,y0,x1,y1);return ImageChops.multiply(m,a)
def moped():
    m=form('moped',420,46,352);loch=lambda d:e(d,166,150,346,330)
    a=minus(bogen(70,442,80,625),m,12);a=ImageChops.subtract(a,minus(loch,lambda d:None,1))
    return bild([(a,SW,(28,14,3),0),(lambda d:e(d,178,162,334,318),GE,(26,15,8),1),(m,SW,None,0),(fenster(m,166,424,272,466),RO,None,0),(fenster(m,244,467,314,540),RO,None,0),(fenster(m,272,434,418,464),GE,None,0),
        (lambda d:[k(d,46+i*28,340,49+i*28,640) for i in range(16)],WE,None,0)])
def helm():
    def schale(d):e(d,96,190,420,520);k(d,96,350,250,560);d.polygon([(q[0]*SS,q[1]*SS) for q in((96,350),(420,350),(436,470),(420,560),(300,590),(130,590),(96,560))],fill=255)
    vis=lambda d:d.polygon([(q[0]*SS,q[1]*SS) for q in((262,318),(414,300),(432,400),(426,440),(286,440),(252,400))],fill=255)
    a=minus(bogen(70,442,80,650),schale,14);sch=Image.new('L',(512*SS,720*SS),0);schale(ImageDraw.Draw(sch))
    return bild([(a,SW,(28,14,3),0),(sch,RO,(20,14,2),0),(minus(vis,lambda d:None,1),WE,None,0),(lambda d:d.polygon([(q[0]*SS,q[1]*SS) for q in((270,326),(407,310),(423,400),(418,432),(292,432),(261,398))],fill=255),SW,(18,11,0),1),(fenster(sch,96,490,440,522),GE,None,0)])
def zahnrad():
    cx,cy=256,365
    def rad(d):
        P=[]
        for i in range(12):
            for r,w in((172,-.15),(214,-.085),(214,.085),(172,.15)):a=i*math.tau/12+w;P.append(((cx+r*math.cos(a))*SS,(cy+r*math.sin(a))*SS))
        d.polygon(P,fill=255);e(d,cx-174,cy-174,cx+174,cy+174)
        for i in range(6):a=i*math.tau/6+.26;e(d,cx+112*math.cos(a)-34,cy+112*math.sin(a)-34,cx+112*math.cos(a)+34,cy+112*math.sin(a)+34,f=0)
        e(d,cx-58,cy-58,cx+58,cy+58,f=0)
    g=Image.new('L',(512*SS,720*SS),0);rad(ImageDraw.Draw(g))
    from PIL import ImageFilter
    kl=g.resize((512,720)).filter(ImageFilter.MinFilter(13)).resize(g.size);ra=ImageChops.subtract(g,kl)
    return bild([(fenster(g,0,0,512,365),SW,(20,11,4),0),(fenster(g,0,365,512,720),RO,(20,11,4),0),(ra,SW,None,0),(lambda d:e(d,cx-40,cy-40,cx+40,cy+40),GE,(16,10,2),1)])
def turm():
    m=form('turm',236,150,84);h=Image.open(HIER+'/mcd_formen/turm.png').size;h=round(236*h[1]/h[0]);u=84+h
    def sonne(d):e(d,56,230,276,450)
    return bild([(minus(sonne,m,10),GE,(22,13,3),1),(m,SW,(20,14,5),0),(fenster(m,0,84,512,84+round(h*.40)),RO,(20,14,5),0),(lambda d:k(d,70,u-3,442,u+9),SW,None,0),(lambda d:e(d,244,84+h*.55,284,84+h*.55+40),WE,None,0),(lambda d:e(d,251,91+h*.55,277,91+h*.55+26),SW,None,0)])
def preis(spalten,B,H,bg=(214,236,240),kopf='McCafé'):
    im=Image.new('RGB',(B*2,H*2),bg);d=ImageDraw.Draw(im);d.text((40,26),kopf,font=F('ExtraBold',84),fill=(52,40,34));n=len(spalten);w=(B*2-60)/n
    for i,(t,L) in enumerate(spalten):
        x=44+i*w;y=150;d.text((x,y),t,font=F('Bold',52),fill=(52,40,34));y+=92;sch=(H*2-y-30)/max(len(L),1)
        for q,p in L:
            g=50;f=F('Medium',g)
            while d.textlength(q,font=f)>w-210 and g>24:g-=1;f=F('Medium',g)
            d.text((x,y+24),q,font=f,fill=(70,56,48),anchor='lm');d.text((x+w-44,y+24),p,font=F('Bold',50),fill=(52,40,34),anchor='rm');d.line([(x,y+sch*.5+24),(x+w-44,y+sch*.5+24)],fill=(186,208,214),width=3);y+=sch
    return im.resize((B,H),Image.LANCZOS)
def karte():
    K=json.load(open(R+'/game/data/mcd_karte.json'));f=lambda p:('%.2f'%p).replace('.',',');D={q['nr']:q for q in K['sachen']};g=lambda a:[(D[i]['name'].replace(' Regular','').replace(' Grande','').replace(' 0,4l','').replace('Heiße ',''),f(D[i]['ct']/100)) for i in a if i in D]
    return g
def schild(B,H,bg,zeilen,rand=None):
    im=Image.new('RGB',(B*2,H*2),bg);d=ImageDraw.Draw(im)
    if rand:d.rectangle([0,0,B*2-1,H*2-1],outline=rand[0],width=rand[1]*2)
    for t,(x,y),s,g,f in zeilen:d.text((x*2,y*2),t,font=F(s,g*2),fill=f,anchor='mm')
    return im.resize((B,H),Image.LANCZOS)
def bauen():
    A=Image.new('RGB',(N,N),(128,126,122));L={};g=karte()
    def leg(n,im,x,y,rand=0):
        b,h=im.size;A.paste(im,(x,y));q=.75;L[n]=[round((x+q)/N,5),round((y+q)/N,5),round((x+b-q)/N,5),round((y+h-q)/N,5),round(b/h,4)]
    leg('moped',moped(),0,0);leg('helm',helm(),512,0);leg('zahnrad',zahnrad(),1024,0);leg('turm',turm(),1536,0)
    leg('preis1',preis([('Klassiker',g([51,52,53,54,55]))],540,500),0,724);leg('preis2',preis([('Dazu',g([59,56,60,58])+g([50]))],540,500,kopf='Süßes'),544,724)
    # Werbeschirm: eigenes Streifenbild, warm
    w=Image.new('RGB',(600*2,500*2),(226,132,26));d=ImageDraw.Draw(w)
    for i in range(26):c=[(238,176,44),(214,96,24),(196,58,30)][i%3];d.polygon([(i*96-500,1000),(i*96-452,1000),(i*96+52,0),(i*96+4,0)],fill=c)
    d.rectangle([70,300,1130,700],fill=(60,34,22));d.text((600,430),'Kurze Pause,',font=F('ExtraBold',120),fill=(250,236,206),anchor='mm');d.text((600,580),'dann weiter.',font=F('ExtraBold',120),fill=(238,186,60),anchor='mm');leg('werbung',w.resize((600,500),Image.LANCZOS),1088,724)
    leg('abholung',schild(256,300,(244,240,230),[('ABHOLUNG',(128,56),'ExtraBold',38,(40,34,30)),('Mobile',(150,140),'Bold',30,(40,34,30)),('Bestellungen',(150,176),'Bold',26,(40,34,30))]),1692,724)
    q=ImageDraw.Draw(A);q.rounded_rectangle([1708,836,1750,920],8,fill=(40,34,30));q.rectangle([1713,846,1745,908],fill=(238,186,60))
    leg('rueckgabe',schild(400,150,(236,232,222),[('Danke fürs Abräumen!',(200,50),'ExtraBold',30,(40,36,34)),('Tablett oben, Rest in den Müll.',(200,100),'Medium',19,(80,74,70))]),0,1230)
    leg('ausgang',schild(256,170,(22,132,74),[]),410,1230);q=ImageDraw.Draw(A);x,y=410,1230;W=(240,250,244)     # Rettungszeichen: Tuer, Figur, Pfeil (Norm-Bild, selbst gezeichnet)
    q.rectangle([x+150,y+24,x+214,y+146],fill=W);q.rectangle([x+158,y+32,x+206,y+146],fill=(22,132,74));q.ellipse([x+176,y+40,x+192,y+56],fill=W);q.line([(x+182,y+60),(x+172,y+96)],fill=W,width=13);q.line([(x+180,y+66),(x+200,y+82)],fill=W,width=7);q.line([(x+178,y+68),(x+160,y+80)],fill=W,width=7);q.line([(x+173,y+96),(x+190,y+114),(x+188,y+138)],fill=W,width=8);q.line([(x+171,y+96),(x+160,y+122),(x+142,y+126)],fill=W,width=8)
    q.line([(x+36,y+84),(x+118,y+84)],fill=W,width=15);q.polygon([(x+22,y+84),(x+62,y+52),(x+62,y+116)],fill=W)
    leg('privat',schild(300,150,(46,47,51),[('privat',(150,70),'Medium',54,(214,212,206))]),676,1230)
    leg('karte',schild(170,240,(52,42,36),[('McCafé',(85,40),'ExtraBold',30,(244,238,226)),('Cappuccino',(85,110),'SemiBold',22,(244,238,226)),(g([52])[0][1]+' €',(85,150),'ExtraBold',38,(238,186,60)),('frisch gebrüht',(85,205),'Medium',17,(214,206,194))]),986,1230)
    leg('aushang',schild(200,280,(240,238,232),[('Hausordnung',(100,34),'ExtraBold',24,(40,38,36))]+[(t,(100,74+i*30),'Medium',15,(84,80,76)) for i,t in enumerate(['Bitte Tische sauber','verlassen.','','Helm ab am Tisch.','','Mopeds bleiben','draußen.'])]),1166,1230)
    leg('anzeige',schild(140,90,(30,96,176),[('Karte bereit',(70,34),'SemiBold',18,(236,244,252)),('))))',(70,62),'Bold',18,(236,244,252))]),1376,1230)
    leg('maschine',schild(200,130,(18,24,34),[('Kaffee',(52,34),'SemiBold',19,(240,240,236)),('Milch',(148,34),'SemiBold',19,(240,240,236)),('Espresso',(52,92),'SemiBold',19,(238,186,60)),('Tee',(148,92),'SemiBold',19,(238,186,60))]),1526,1230)
    leg('rund',schild(240,240,(38,44,40),[('Heute',(120,70),'Bold',34,(238,186,60)),('frisch',(120,118),'ExtraBold',50,(244,240,230)),('gebacken',(120,168),'Bold',34,(238,186,60))]),1736,1230)
    # Startbild der Saeulen (Ersatz, bis scripts/ui/mcd_saeule.gd seines liefert)
    s=Image.new('RGB',(450*2,800*2),(24,62,56));d=ImageDraw.Draw(s)
    for i in range(14):d.rectangle([30+i*62,120,58+i*62,820],fill=(34,82,72))
    d.text((450,300),'Hunger?',font=F('ExtraBold',150),fill=(246,240,226),anchor='mm');d.text((450,470),'Hier antippen',font=F('SemiBold',74),fill=(238,186,60),anchor='mm');d.rectangle([0,1000,900,1600],fill=(206,222,244));d.rectangle([60,1070,430,1520],fill=(238,196,60));d.text((245,1290),'Code',font=F('Bold',60),fill=(40,40,40),anchor='mm');d.rectangle([470,1070,840,1520],fill=(250,250,250));d.text((655,1260),'Jetzt',font=F('Bold',60),fill=(40,40,40),anchor='mm');d.text((655,1330),'bestellen',font=F('Bold',60),fill=(40,40,40),anchor='mm');leg('start',s.resize((360,640),Image.LANCZOS),0,1390)
    for i,n in enumerate((163,182,122,175,148,136,191,117)):
        im=Image.new('RGB',(220,330),(246,245,240));d=ImageDraw.Draw(im);d.text((110,110),str(n),font=F('ExtraBold',92),fill=(36,36,38),anchor='mm');d.text((110,214),'Bitte gut sichtbar',font=F('Medium',20),fill=(110,108,104),anchor='mm');d.text((110,240),'auf den Tisch stellen.',font=F('Medium',20),fill=(110,108,104),anchor='mm');leg(f'nr{i}',im.resize((110,165),Image.LANCZOS),370+i*116,1500)
    leg('streif',bild([(lambda d:k(d,0,0,256,128),SW,(16,8,0),0)],256,128),370,1680)
    im=Image.new('RGB',(512,300),(236,230,218));d=ImageDraw.Draw(im)       # Muster auf der Fliesenwand hinten: Hoehenlinien wie auf einer Karte
    for j in range(9):d.line([(x,150+(j-4)*26+34*math.sin(x/70+j*.35)*math.cos(j)) for x in range(0,513,6)],fill=(58,54,54),width=5)
    leg('linien',im,1320,1500)
    sichern(A,'mcd_bilder.jpg',93);p=HIER+'/wz_mcd_bilder.json';open(p+'.neu','w').write(json.dumps(L));os.replace(p+'.neu',p);return A
