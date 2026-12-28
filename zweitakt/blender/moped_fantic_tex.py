#!/usr/bin/env python3
"""Fantic Caballero 125 Motard: Dekorbogen (tex/dekor_fantic.png) und Anzeige (tex/tacho_fantic.png). Rot und Blau auf Weiß, Lage der Formen vom Foto des echten Mopeds auf die Flächen zurückgerechnet.
Durchsichtig = Lackfarbe des Mopeds. Wörter schlicht gesetzt, beide Seiten einzeln und lesbar. Lage der Felder: moped_fantic_mass.uv_* und moped_fantic_plastik (Bank, Tank)."""
import os,math,numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from moped_fantic_mass import BW,BH,PX
from moped_fantic_plastik import TX,TY,TP,BX,BY,BP
from moped_lib import FB,FX,FS
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/mopeds/tex/'
FW='/usr/share/fonts/opentype/inter/InterDisplay-Medium.otf';FW=FW if os.path.exists(FW) else FS
R=(198,29,39,255);B=(22,84,166,255);BD=(31,58,154,255);N=(20,46,108,255);W=(244,244,238,255);G=(74,80,96,255);SS=2
_TK=dict(m=(1.5,[[(0,0),(0,1),(1.5,1),(1.5,0)],[(.75,1),(.75,0)]]),o=(.95,[[(0,.5),(0,1),(.95,1),(.95,0),(0,0),(0,.5)]]),t=(.7,[[(0,1.42),(0,0),(.7,0)],[(0,1),(.66,1)]]),r=(.7,[[(0,0),(0,1),(.7,1)]]),c=(.85,[[(.85,1),(0,1),(0,0),(.85,0)]]),a=(.9,[[(.05,1),(.9,1),(.9,0),(0,0),(0,.52),(.9,.52)]]),b=(.9,[[(0,1.45),(0,0),(.9,0),(.9,1),(0,1)]]),l=(0.,[[(0,1.45),(0,0)]]),e=(.9,[[(.9,0),(0,0),(0,1),(.9,1),(.9,.5),(0,.5)]]),d=(.9,[[(.9,1.45),(.9,0),(0,0),(0,1),(.9,1)]]))   # eigene duenne Strichbuchstaben fuer die kleinen Woerter
class Feld:
    """Zeichenfeld auf einem eigenen Ausschnitt: f(a,b in mm) -> Bildpunkte des Bogens"""
    def __init__(s,bogen,box,f):s.bogen=bogen;s.box=box;s.f=f;s.im=Image.new('RGBA',((box[2]-box[0])*SS,(box[3]-box[1])*SS),(0,0,0,0));s.d=ImageDraw.Draw(s.im)
    def k(s,q):return [((float(u)-s.box[0])*SS,(float(v)-s.box[1])*SS) for u,v in(s.f(*p) for p in q)]
    def poly(s,q,c):s.d.polygon(s.k(q),fill=c)
    def linie(s,q,b,c):s.d.line(s.k(q),fill=c,width=max(1,int(b*PX*SS)),joint='curve')
    def maske(s,q,weich=0.):
        m=Image.new('L',s.im.size,0);ImageDraw.Draw(m).polygon(s.k(q),fill=255);return m.filter(ImageFilter.GaussianBlur(weich*PX*SS)) if weich else m
    def farbe(s,m,c):s.im.paste(Image.new('RGBA',s.im.size,c),(0,0),m)
    def verlauf(s,q,a,b,c0,c1):
        """Fläche mit weichem Farbverlauf von Punkt a (c0) nach b (c1)"""
        A,E=np.array(s.k([a,b]));d=E-A;X,Y=np.meshgrid(np.arange(s.im.width),np.arange(s.im.height));t=np.clip(((X-A[0])*d[0]+(Y-A[1])*d[1])/(d@d),0,1)[...,None];t=t*t*(3-2*t);s.im.paste(Image.fromarray((np.array(c0)*(1-t)+np.array(c1)*t).astype(np.uint8),'RGBA'),(0,0),s.maske(q))
    def wort(s,txt,font,h,a,b,farbe,schraeg=.21,sperr=0.,rand=None,randb=0.,h1=None,gross=1.,dick=0):
        """Wort auf der Grundlinie a -> b (mm, wie man es liest), Versalhöhe h (am Ende h1), nach rechts geneigt; gross = erster Buchstabe so viel höher, dick = Strich fetter"""
        q=220;f=ImageFont.truetype(font,q);fg=ImageFont.truetype(font,int(q*gross));x=60.;m=Image.new('L',(int(fg.getlength(txt)+abs(sperr)*q*len(txt))+300,q*3),0);d=ImageDraw.Draw(m)
        for i,ch in enumerate(txt):
            k=fg if i==0 else f;d.text((x,q*2),ch,fill=255,font=k,anchor='ls',stroke_width=dick,stroke_fill=255);x+=k.getlength(ch)*(.86 if i==0 and gross>1.1 else 1.)+sperr*q
        m=m.crop(m.getbbox());w,g=m.size;A,E=np.array(s.k([a,b]));e=E-A;l=np.hypot(*e);e=e/l;o=np.array([e[1],-e[0]])*PX*SS;h1=h if h1 is None else h1;Z=[A,E,E+o*h1+e*h1*PX*SS*schraeg,A+o*h+e*h*PX*SS*schraeg];U=[(0,g),(w,g),(w,0),(0,0)]   # Ziel -> Quelle, perspektivisch
        M=[]
        for (X,Y),(u,v) in zip(Z,U):M+=[[X,Y,1,0,0,0,-u*X,-u*Y],[0,0,0,X,Y,1,-v*X,-v*Y]]
        c=np.linalg.solve(np.array(M,float),np.array(U,float).reshape(-1));z=m.transform(s.im.size,Image.PERSPECTIVE,tuple(c),Image.BICUBIC)
        if rand:
            r=max(1,int(randb*PX*SS));k=z
            while r>0:t=min(r,4);k=k.filter(ImageFilter.MaxFilter(2*t+1));r-=t
            s.farbe(k,rand)
        s.farbe(z,farbe)
    def klein(s,txt,h,a,b,farbe,strich=.31,schraeg=.12,luft=.42):
        """kleines Wort in dünnen eckig-runden Strichbuchstaben, h = Mittellänge in mm, Grundlinie a -> b"""
        A,E=np.array(s.k([a,b]));L=sum(_TK[c][0]+luft for c in txt)-luft;e=(E-A)/L;o=np.array([e[1],-e[0]]);o=o/np.hypot(*o)*h*PX*SS;x=0.;br=max(1,int(round(strich*h*PX*SS)))
        P=lambda u,v:A+e*u+o*v+e*(v*schraeg*np.hypot(*o)/np.hypot(*e))
        for c in txt:
            for z in _TK[c][1]:
                q=[P(x+z[0][0],z[0][1])]
                for i in range(1,len(z)-1):
                    m=np.array(z[i],float);u,v=np.array(z[i-1],float)-m,np.array(z[i+1],float)-m;u,v=[k/np.hypot(*k)*min(.24,np.hypot(*k)*.48) for k in(u,v)]
                    for w in np.linspace(0,1,5):p=(m+u)*(1-w)**2+m*2*w*(1-w)+(m+v)*w*w;q.append(P(x+p[0],p[1]))
                q.append(P(x+z[-1][0],z[-1][1]));s.d.line([tuple(k) for k in q],fill=farbe,width=br,joint='curve')
                for k in(q[0],q[-1]):s.d.ellipse([k[0]-br/2,k[1]-br/2,k[0]+br/2,k[1]+br/2],fill=farbe)
            x+=_TK[c][0]+luft
    def fertig(s):s.bogen.alpha_composite(s.im.resize((s.box[2]-s.box[0],s.box[3]-s.box[1]),Image.LANCZOS),(s.box[0],s.box[1]))
def rund(p,n=3):
    """Ecken eines offenen Zugs weich machen (Chaikin)"""
    q=np.array(p,float)
    for _ in range(n):a=q[:-1]*.75+q[1:]*.25;b=q[:-1]*.25+q[1:]*.75;q=np.concatenate([q[:1],np.stack([a,b],1).reshape(-1,2),q[-1:]])
    return [tuple(k) for k in q]
def seite(im,links):
    F=Feld(im,(0,980,4096,1985) if links else (0,0,4096,980),(lambda y,z:(20+(460-y)*PX,1000+(1020-z)*PX)) if links else (lambda y,z:(20+(y+1040)*PX,20+(1020-z)*PX)))
    lies=lambda a,b:(b,a) if links else (a,b)                                            # Leserichtung je Seite
    # ---------------- Tankspoiler: blaues Band oben, rotes Band unten, dazwischen Weiß
    o=rund([(20,884),(52,871),(112,861),(159,854),(206,847),(249,841),(299,832.5),(353,820)]);u=rund([(353,820),(299,829.5),(249,836),(232,838)],2)
    F.poly(o+u+[(190,844),(178,824),(150,815),(134,834),(124,830),(100,814),(62,818),(18,808),(-2,800),(-30,790)],B)
    for i in range(6):a=186+i*8.6;F.poly([(a,846-i*1.3),(a+3.6,845.4-i*1.3),(a-9.4,823),(a-13,823)],B)     # schräge Streifen zwischen Loch 2 und 3
    F.poly(rund([(-17,787),(-2,798),(18,807.5),(56,818),(90,824),(124,827),(150,820),(190,817.5),(206,814.5),(237,807.5),(294,801)],2)+rund([(294,801),(249,801.5),(206,803),(159,801.5),(96,796),(34,790.5),(-4,787.5),(-17,787)],2),R)
    F.linie(rund([(-6,797.5),(18,809.5),(56,820),(80,825)],2),1.6,W);F.linie([(4,802.5),(62,867)],1.0,W);F.linie([(121,829),(137,831)],1.8,W)
    F.wort('FANTIC',FB,23.,(246,809.5),(390.5,790),R,.5,-.02,h1=22.,gross=1.42,dick=5) if not links else F.wort('FANTIC',FB,22.,(390.5,790),(250,809.5),R,.5,-.02,h1=22.5,gross=1.42,dick=5)
    F.klein('motor',4.6,*lies((317,793.6),(384,784.4)),G)
    # Balken an der vorderen Unterkante, von den drei weißen Rippen getrennt
    F.poly([(332,784),(381,777.5),(360,765),(321.5,771.5)],R);F.poly([(317.5,767),(346.5,759),(318,743.5),(294.5,743.5)],R);F.poly([(288.5,739),(301,740.5),(273,729.5)],R)
    F.poly([(354.5,758),(324,738),(311,740.5),(334.5,750)],B);F.poly([(296,736),(314,732),(277.5,710),(255.5,711),(265.5,721)],B);F.poly([(249,705.5),(264,702),(220,677)],B)
    [F.klein(w,2.9,*( (p(a),p(b)) if not links else (p(1-a),p(1-b)) ),(176,48,50,255),.2) for p in[(lambda k:(217+44*k,684+81*k)) if not links else (lambda k:(221+43*k,682+80*k))] for w,a,b in(('caballero',.0,.56),('motard',.63,1.) )[::1]]
    # ---------------- Seitenteil: rotes Feld, unten und hinten weich blau gesäumt
    au=rund([(-592,917),(-649.6,902.5)],1)+rund([(-649.6,902.5),(-646,882.6),(-624,847),(-594,816),(-557,786),(-531,769.6),(-512.6,763.5),(-480,762.5)],3)+rund([(-480,762.5),(-446,764.5),(-350,768),(-287,767),(-244,768.5)],2);li=rund([(-242,769.6),(-301.5,805),(-349.6,827),(-394,845),(-438.5,866),(-483,885.5),(-546,904.5),(-592,917)],3)
    F.verlauf(au+li,(-380,820),(-290,780),B,N)
    ob=rund([(-592,917),(-546,899.5),(-501.5,884.4),(-461,864.5),(-401.5,837.5),(-377,827),(-342,799.5),(-305,772)],2);g=F.maske(ob+rund([(-305,772),(-400,772),(-483,774),(-501.5,776),(-522,786),(-546,811),(-579,842),(-609,871.5),(-634,902)],2),1.5);h=F.maske(ob+[(-300,700),(-760,700),(-760,905),(-634,905.5)]);F.farbe(Image.fromarray((np.asarray(g,np.float32)*np.asarray(h,np.float32)/255).astype(np.uint8)),R)
    F.linie(ob,1.7,W)
    st=rund([(-570,923),(-542,928.5),(-498,922.5),(-449.6,911),(-424,901),(-405,886.5),(-379,868),(-346,853),(-275.6,829),(-220,808.5),(-172,793)],3);en=rund([(-172,793),(-170,785),(-176,780),(-187,778),(-215,779),(-235,776)],2);su=rund([(-235,776),(-275.6,800),(-349.6,832.6),(-405,858.5),(-464,890),(-512.6,910),(-570,923)],3)
    F.verlauf(st+en+su,(-400,870),(-290,820),B,N);dz=rund([(-552,925),(-498,914.5),(-450,897),(-413,875),(-350,846),(-300,826)],3);du=rund([(-300,823),(-350,842),(-413,870),(-450,891.5),(-498,910),(-552,923)],3);F.poly(dz+du,N)
    F.klein('motard',6.6,*lies((-322,822.5),(-240,793.5)),(206,214,228,255),.21)
    # ---------------- roter Keil am Heck
    F.poly(rund([(-766,962),(-690,955.5),(-646,948),(-601.5,940),(-545,933)],2)+[(-545,932.5),(-583,922),(-592,928),(-603,934.5)]+rund([(-603,934.5),(-646,943.5),(-690,952),(-766,962)],2),R);F.fertig()
def maske(im):
    F=Feld(im,(0,1985,890,2815),lambda x,z:(20+(160-x)*PX,1990+(1190-z)*PX));q=lambda L:L+[(-a,b) for a,b in L[::-1]]
    rot=rund([(0,1129),(28,1130),(50,1136.5),(72,1143.5),(90,1144)],1)+rund([(90,1144),(98,1136),(122,1084),(145,1042),(145,1034)],2);bo=rund([(145,1034),(119,1033),(84,1024.5),(50,1012),(15,991.5),(0,984)],2);bu=rund([(0,984),(28,994),(50,1003),(78,1012),(118,1023),(143,1024)],2)
    F.poly(q(rot+bo),R);F.poly(bo+bu,(34,50,150,255));F.poly([(-a,b) for a,b in bo+bu],(34,50,150,255));F.wort('FANTIC',FB,14.6,(52,1018),(-50,1018),W,.5,-.02,gross=1.42,dick=5);F.klein('motor',4.6,(9,1009.6),(-48,1009.6),W,.30);F.klein('caballero',5.,(-26,985.5),(-122,1009),(40,42,48,255),.33);F.fertig()
def hand(im):
    for l in(False,True):
        F=Feld(im,(2655,1985,3315,2345) if l else (1985,1985,2645,2345),(lambda x,z:(2660+(x-240)*PX,1990+(1200-z)*PX)) if l else (lambda x,z:(1990+(480-x)*PX,1990+(1200-z)*PX)))
        if l:F.wort('FANTIC',FB,17.,(331,1117),(458,1121),R,.5,-.02,gross=1.42,dick=5);F.klein('motor',4.2,(392,1110),(455,1111.5),(170,50,50,255),.30)
        else:F.wort('FANTIC',FB,17.,(461,1122.5),(336,1117.5),R,.5,-.02,gross=1.42,dick=5);F.klein('motor',4.2,(398,1111),(337,1110),(170,50,50,255),.30)
        F.poly([(334,1105),(300,1112),(260,1122),(258,1117),(287,1104)],R);F.linie([(300,1108.6),(270,1115.5)],1.3,W);F.fertig()
KS=.76                                      # quer gestaucht: weiter vorn am Rohr blendet der Lackshader das Dekor aus
def schuetzer(im):
    """Gabelschützer: blauer Bogen und roter Keil hinten, Wort längs von oben nach unten"""
    for l in(False,True):
        F=Feld(im,(1225,1985,1562,3000) if l else (895,1985,1225,3000),(lambda w,s:(1230+(115-w*KS)*PX,1990+s*PX)) if l else (lambda w,s:(900+(w*KS+5)*PX,1990+s*PX)))
        F.poly(rund([(43,55),(26,79),(10,106),(6,124),(9,150),(13,175),(20,205),(29,245),(38,290),(46,350)],3)+rund([(62,350),(54,290),(45,245),(37.5,205),(31,170),(27,145),(28,116),(35.5,87),(43,55)],3),BD)
        F.poly(rund([(1,130),(8,160),(14.5,195),(22,240),(31,290),(40,352)],2)+[(-5,352),(-5,195),(-3,160)],R)
        F.wort('FANTIC',FB,38.,(31,132),(58,330),BD,.34,-.02,h1=36.,gross=1.42,dick=5) if not l else F.wort('FANTIC',FB,38.,(70,132),(97,330),BD,.34,-.02,h1=36.,gross=1.42,dick=5)
        F.fertig()
def schwinge(im):
    for l in(False,True):
        F=Feld(im,(2985,2365,3980,2775) if l else (1985,2365,2985,2775),(lambda y,z:(2990+(-330-y)*PX,2370+(430-z)*PX)) if l else (lambda y,z:(1990+(y+690)*PX,2370+(430-z)*PX)))
        g=lambda y:290.5+(y+674)*.3125;h=lambda y:23.+(y+440)*-.004   # Grundlinie und Hoehe der kleinen Buchstaben
        F.poly([(-436,g(-436)-1),(-332,g(-332)-1),(-332,g(-332)+h(-332)),(-436,g(-436)+h(-436))],B)
        if not l:F.wort('FANTIC',FB,40.,(-672,g(-672)),(-428,g(-428)),W,.62,-.02,rand=B,randb=1.5,h1=33.,gross=1.42,dick=5)
        else:F.wort('FANTIC',FB,33.,(-428,g(-428)),(-672,g(-672)),W,.62,-.02,rand=B,randb=1.5,h1=33.,gross=1.42,dick=5)
        F.fertig()
def bank(im):
    """Bankoberseite: schwarzes Gewebe mit feinen silbernen Rauten, am Rand glattes Schwarz"""
    w,h=int(780*BP)+8,256;X,Y=np.meshgrid(np.arange(w)+.5,np.arange(h)+.5);p=8.5;a=(X+Y*1.35)/p;b=(X-Y*1.35)/p;r=np.maximum(np.abs(a-np.round(a)),np.abs(b-np.round(b)));t=np.clip((.40-r)/.14,0,1)*np.random.default_rng(5).uniform(.88,1.,(h,w));wu=np.full((h,w),200.);t=t*np.clip((wu-Y/BP-3)/3,0,1)*np.clip((132-(180-X/BP))/5,0,1);c=np.array([34,34,36])*(1-t[...,None])+np.array([122,120,118])*t[...,None];im.paste(Image.fromarray(np.dstack([c,np.full((h,w),255.)]).astype(np.uint8),'RGBA'),(BX-4,BY-3))
def tank(im):
    """durchscheinender Tank: cremeweiß, bis zum Spritstand etwas dunkler"""
    w,h=int(380*TP)+20,356;Y=np.linspace(0,1,h)[:,None,None];z=1045-(np.arange(h)-6)/TP;t=np.clip((962-z)/5,0,1)[:,None,None];c=np.array([240,234,214.])*(1-t)+np.array([231,220,188.])*t;c=np.repeat(c-6*Y,w,1);im.paste(Image.fromarray(np.dstack([c,np.full((h,w),255.)]).astype(np.uint8),'RGBA'),(TX-10,TY-6))
def dekor():
    im=Image.new('RGBA',(BW,BH),(255,255,255,0));seite(im,False);seite(im,True);maske(im);hand(im);schuetzer(im);schwinge(im);bank(im);tank(im)
    a=np.asarray(im).copy();m=a[...,3]>0;k=np.asarray(Image.fromarray(a).filter(ImageFilter.GaussianBlur(3)));g=(~m)&(k[...,3]>0);a[g,:3]=k[g,:3]                                 # Farbe unter dem durchsichtigen Rand
    _ablegen(Image.fromarray(a),'dekor_fantic.png')
def _ablegen(im,n):t=OUT+'.'+n+'.neu';im.save(t,format='PNG',compress_level=6);os.replace(t,OUT+n)
def tacho():
    """LCD im Ruhezustand: Felder und unbeleuchtete Segmente, keine festen Messwerte"""
    w,h=1024,512;im=Image.new('RGB',(w,h),(146,158,140));y=np.linspace(0,1,h)[:,None,None];im=Image.fromarray((np.asarray(im,float)*(1.06-.14*y)).astype(np.uint8));d=ImageDraw.Draw(im);g=(131,143,126);s=(28,32,28);f=ImageFont.truetype
    def seg(x,y,b,l,t,c):
        for (a0,b0,a1,b1) in((0,0,1,0),(0,.5,1,.5),(0,1,1,1),(0,0,0,.5),(1,0,1,.5),(0,.5,0,1),(1,.5,1,1)):
            X0,Y0,X1,Y1=x+a0*b,y+b0*l,x+a1*b,y+b1*l;e=t*.62;k=t/2;d.polygon([(X0+e*.3,Y0),(X0+e,Y0-k),(X1-e,Y0-k),(X1-e*.3,Y0),(X1-e,Y0+k),(X0+e,Y0+k)] if b0==b1 else [(X0,Y0+e*.3),(X0+k,Y0+e),(X0+k,Y1-e),(X0,Y1-e*.3),(X0-k,Y1-e),(X0-k,Y0+e)],fill=c)
    for i in range(3):seg(300+i*150,110,96,196,26,g)
    d.text((780,250),'km/h',fill=s,font=f(FX,54));d.line([(40,372),(984,372)],fill=s,width=4);d.text((44,398),'ODO',fill=s,font=f(FX,36))
    for i in range(6):seg(160+i*62,402,36,76,10,g)
    d.text((560,398),'TRIP',fill=s,font=f(FX,36))
    for i in range(4):seg(690+i*62,402,36,76,10,g)
    d.text((44,60),'MOTARD',fill=s,font=f(FX,40));d.rounded_rectangle((44,130,190,176),8,outline=s,width=4);d.text((62,136),'TEMP',fill=s,font=f(FX,30));_ablegen(im,'tacho_fantic.png')
def alles():dekor();tacho();print('Dekor und Tacho geschrieben:',OUT)
if __name__=='__main__':alles()
