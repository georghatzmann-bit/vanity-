#!/usr/bin/env python3
"""Bilder fuer Teile-Bausatz und Lackdesigns -> game/assets/models/mopeds/tex/{teile_*,schild_*}.png
  python3 blender/moped_teile_tex.py [name ...]     (ohne Namen: alles)
Designs (teile_dsg_*.png, 2048x1024 = 1300 x 650 mm): Abstandsfelder +-16 mm. R = Flaeche Farbe 1, G = Flaeche Farbe 2, B = dunkle Linie, A = Verlauf.
Der Lackkasten einer S51 (650 x 480 mm) liegt in der Mitte: Tank x -149..325, y -9..241 · Seitendeckel x -325..-3, y -241..31; +x = vorwaerts."""
import sys,os,math,json,glob
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from scipy import ndimage as nd
import moped_tex as mt
OUT=mt.OUT
SC=os.environ.get('ZT_SCRATCH','/tmp/claude-0/s/774785565310/scratchpad')
def fnt(*n):
    for f in n:
        if os.path.exists(f):return f
    return n[-1]
IB='/usr/share/fonts/opentype/inter/InterDisplay-Black.otf';IX='/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf';IM='/usr/share/fonts/opentype/inter/Inter-Medium.otf'
DIN=fnt(SC+'/fonts/ddin/D-DINCondensed-Bold.otf',IX)
def sichern(im,name):im.save(OUT+name,optimize=True);mt.stub(name);print(name,im.size,os.path.getsize(OUT+name)//1024,'KB')
def feld(m,r,ss):
    """Maske (bool) -> Abstand in Pixeln/ss auf +-r begrenzt, 0..1"""
    d=nd.distance_transform_edt(m)-nd.distance_transform_edt(~m);d=np.clip(d/ss/r*.5+.5,0,1);h,w=m.shape;return d.reshape(h//ss,ss,w//ss,ss).mean((1,3))
# ================================================================ Schriftfeld fuer Kennzeichen und Startnummern
ZEICHEN='0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-.'
def glyphen():
    """8 x 5 Zellen zu 128 px. Versalhoehe 92 px, Mitte = Zellmitte; Abstand +-10 px. Breiten -> Ausgabe fuer bike_anbau.gd"""
    S=4;Z=128;im=np.zeros((5*Z,8*Z));f=ImageFont.truetype(DIN,100*S);b=f.getbbox('H');f=ImageFont.truetype(DIN,int(100*S*92*S/(b[3]-b[1])));B=[]
    for i,c in enumerate(ZEICHEN):
        q=Image.new('L',(Z*S,Z*S),0);d=ImageDraw.Draw(q);h=f.getbbox('H');w=f.getbbox(c);d.text((Z*S/2-(w[0]+w[2])/2,Z*S/2-(h[1]+h[3])/2),c,font=f,fill=255);B.append(round(f.getlength(c)/S/92,3));m=np.asarray(q)>127;im[i//8*Z:i//8*Z+Z,i%8*Z:i%8*Z+Z]=feld(m,10,S)
    sichern(Image.fromarray((im*255).astype(np.uint8)),'schild_glyphen.png');print('BREITEN',B)
def burg(d,x,y,h,fill,loch=None):
    """Schloss-Silhouette (frei gezeichnet), Fuss bei y, Hoehe h. loch = Farbe fuer Fenster und Tor"""
    k=h/100.;P=lambda l:[(x+a*k,y-b*k) for a,b in l];Q=lambda l:d.polygon(P(l),fill=fill)
    def turm(c,b,h0,h1,ue=3.0):Q([(c-b,0),(c-b,h0),(c+b,h0),(c+b,0)]);Q([(c-b-ue,h0),(c-b*.35,h0+(h1-h0)*.62),(c,h1),(c+b*.35,h0+(h1-h0)*.62),(c+b+ue,h0)]);d.line(P([(c,h1-1),(c,h1+6)]),fill=fill,width=max(1,int(.9*k)))
    def zinnen(x0,x1,hh,n):Q([(x0,0),(x0,hh),(x1,hh),(x1,0)]);w=(x1-x0)/(2*n-1);[Q([(x0+2*i*w,hh-.5),(x0+2*i*w,hh+4.6),(x0+(2*i+1)*w,hh+4.6),(x0+(2*i+1)*w,hh-.5)]) for i in range(n)]
    g=[(-46,0),(-46,44)]                                      # Palas mit Treppengiebel
    for i in range(5):g+=[(-46+i*6.4,44+i*7.0+7.0),(-46+(i+1)*6.4,44+i*7.0+7.0)]
    g+=[(-14,83),(-10,83)]
    for i in range(5):q=4-i;g+=[(-10+i*6.4,44+q*7.0+7.0),(-10+(i+1)*6.4,44+q*7.0+7.0)]
    Q(g+[(22,44),(22,0)]);turm(35,12.5,58,100);turm(-58,9,46,76);zinnen(-92,-64,26,5);zinnen(45,88,30,7);turm(88,7,38,62,2.4)
    if loch is not None:
        F=lambda cx,cy,w,hh:(d.rectangle([P([(cx-w/2,cy+hh/2)])[0],P([(cx+w/2,cy-hh/2)])[0]],fill=loch),d.ellipse([P([(cx-w/2,cy+hh/2+w/2)])[0],P([(cx+w/2,cy+hh/2-w/2)])[0]],fill=loch))
        for cx in(-34,-20,-6,8):F(cx,34,4.2,7);F(cx,52,4.2,7) if abs(cx+12)<16 else None
        F(-12,68,4.2,6);F(-12,7,11,14);F(35,44,3.6,8);F(35,26,3.6,8);F(-58,34,3.0,6);F(88,28,2.6,5)
def schild_druck():
    """Kleindruck der Kennzeichen: R = Zusatztext in Schriftfarbe. schild_klein 101 x 130, schild_gross 180 x 200 (RGB-Marken + Alpha)"""
    S=8;k=512/101.
    w,h=512,int(round(512*130/101/4)*4);im=Image.new('L',(w,h),0);d=ImageDraw.Draw(im)
    def t(s,x,y,g,font=IX):d.text((x*k,y*k),s,font=ImageFont.truetype(font,int(g*k*1.38)),fill=255,anchor='mm')
    t('2027',50.5,63.6,4.6);t('ZWEITAKT VERSICHERUNG',50.5,121.3,3.0);d.line([(10*k,63.6*k),(40*k,63.6*k)],fill=255,width=int(.7*k));d.line([(61*k,63.6*k),(91*k,63.6*k)],fill=255,width=int(.7*k));sichern(im,'schild_klein.png')
    k=1024/180.;h=int(round(1024*200/180/4)*4);im=Image.new('RGBA',(1024,h),(0,0,0,0));d=ImageDraw.Draw(im)
    # Euroband links in Zeile 1, Plaketten
    d.rounded_rectangle([5*k,5*k,27*k,92*k],3*k,fill=(16,52,150,255));
    for i in range(12):
        a=i*np.pi/6;cx,cy=(16+7.2*math.sin(a))*k,(21-7.2*math.cos(a))*k;r=1.35*k;p=[(cx+(r if j%2==0 else r*.42)*math.sin(j*np.pi/5),cy-(r if j%2==0 else r*.42)*math.cos(j*np.pi/5)) for j in range(10)];d.polygon(p,fill=(250,204,20,255))
    d.text((16*k,74*k),'D',font=ImageFont.truetype(IX,int(17*k)),fill=(245,245,245,255),anchor='mm')
    def ring(x,y,r,c,rand):d.ellipse([(x-r)*k,(y-r)*k,(x+r)*k,(y+r)*k],fill=rand);r-=1.1;d.ellipse([(x-r)*k,(y-r)*k,(x+r)*k,(y+r)*k],fill=c)
    ring(152,30,14,(232,170,40,255),(40,40,42,255));ring(152,30,5.2,(232,170,40,255),(40,40,42,255))
    for i in range(12):a=i*np.pi/6;d.text(((152+9.4*math.sin(a))*k,(30-9.4*math.cos(a))*k),str((i+11)%12+1),font=ImageFont.truetype(IX,int(3.4*k)),fill=(30,30,32,255),anchor='mm')
    d.text((152*k,30*k),'29',font=ImageFont.truetype(IX,int(6.0*k)),fill=(30,30,32,255),anchor='mm')
    ring(152,68,14,(214,216,220,255),(150,152,156,255));burg(d,152*k,74*k,12*k,(30,30,34,255));d.text((152*k,60.5*k),'ENZKREIS',font=ImageFont.truetype(IX,int(3.1*k)),fill=(30,30,34,255),anchor='mm');sichern(im,'schild_gross.png')
# ================================================================ Lieferbox, Wimpel, Zifferblatt, Haare
OR=(226,74,20);CR=(247,240,224);DK=(30,26,24)
def text(d,s,x,y,g,font,fill,sp=0,anchor='m',stroke=0,sf=None):
    f=ImageFont.truetype(font,int(g));w=sum(f.getlength(c) for c in s)+sp*(len(s)-1);cx=x-w/2 if anchor=='m' else x
    for c in s:d.text((cx,y),c,font=f,fill=fill,anchor='lm',stroke_width=stroke,stroke_fill=sf);cx+=f.getlength(c)+sp
    return w
def druck():
    """2048er Bogen: links oben Seite, rechts oben Tuer, links unten Deckel, rechts unten Front"""
    N=2048;S=2;H=N*S//2;im=Image.new('RGB',(N*S,N*S),OR)
    def seite(gross=True):
        q=Image.new('RGB',(H,H),OR);d=ImageDraw.Draw(q);k=H/100.
        for i in range(-4,14):   # Sonnenstrahlen, Ton in Ton
            a0=i*13.;d.polygon([(50*k,64*k),(50*k+200*k*math.cos(math.radians(180+a0)),64*k+200*k*math.sin(math.radians(180+a0))),(50*k+200*k*math.cos(math.radians(186.5+a0)),64*k+200*k*math.sin(math.radians(186.5+a0)))],fill=(236,92,30))
        d.rectangle([0,64*k,H,H],fill=CR);d.rectangle([0,64*k,H,65.6*k],fill=DK);burg(d,24*k,64*k,25*k,DK,(250,196,70))
        # kleines Dorf rechts davon
        for x,w,h,g in((47,9,9,6),(57,8,12,6),(66,10,8,7),(77,8,11,6),(86,9,9,6)):d.polygon([((x-.8)*k,(64-h)*k),((x+w/2)*k,(64-h-g)*k),((x+w+.8)*k,(64-h)*k),((x+w)*k,(64-h)*k),((x+w)*k,64*k),(x*k,64*k),(x*k,(64-h)*k)],fill=DK);[d.rectangle([(x+w*f_-.9)*k,(64-h*.62)*k,(x+w*f_+.9)*k,(64-h*.62+2.4)*k],fill=(250,196,70)) for f_ in(.3,.7)]
        # Flammender Topf = Moped-Tempo-Linien
        text(d,'HEIMSHEIM',50*k,16*k,15.6*k,IB,CR,.1*k,stroke=int(.7*k),sf=DK);text(d,'LIEFERT',50*k,78.6*k,17*k,IB,OR,.2*k)
        text(d,'heiß · schnell · knattert',50*k,92.4*k,5.2*k,IX,DK,.1*k)
        for i,(y,l) in enumerate(((73.4,8),(78.6,11),(83.8,6))):d.rounded_rectangle([3*k,(y-.7)*k,(3+l)*k,(y+.7)*k],.7*k,fill=DK);d.rounded_rectangle([(97-l)*k,(y-.7)*k,97*k,(y+.7)*k],.7*k,fill=DK)
        return q
    a=seite();im.paste(a,(0,0))
    q=Image.new('RGB',(H,H),OR);d=ImageDraw.Draw(q);k=H/100.;d.rectangle([0,0,H,30*k],fill=CR);d.rectangle([0,30*k,H,31.4*k],fill=DK);text(d,'HEIMSHEIM',48*k,10.4*k,12.6*k,IB,OR,0);text(d,'LIEFERT',48*k,22.4*k,11.2*k,IB,DK,.5*k);burg(d,47*k,72*k,31*k,DK,(250,196,70));d.rectangle([12*k,72*k,82*k,73.2*k],fill=DK);text(d,'Bitte Abstand.',47*k,79*k,6.4*k,IX,CR);text(d,'Hier riecht’s nach Zweitakt.',47*k,86.4*k,4.4*k,IX,CR);im.paste(q,(H,0))
    q=Image.new('RGB',(H,H),CR);d=ImageDraw.Draw(q);d.ellipse([12*k,12*k,88*k,88*k],fill=OR);d.ellipse([15*k,15*k,85*k,85*k],outline=CR,width=int(.9*k));burg(d,50*k,58*k,30*k,CR,OR);text(d,'HEIMSHEIM',50*k,65*k,8.4*k,IB,CR);text(d,'LIEFERT',50*k,73*k,6.6*k,IB,DK);im.paste(q,(0,H))
    q=Image.new('RGB',(H,H),OR);d=ImageDraw.Draw(q);d.rectangle([0,70*k,H,H],fill=CR);d.rectangle([0,70*k,H,71.4*k],fill=DK);text(d,'HEIMSHEIM',50*k,30*k,15*k,IB,CR);text(d,'LIEFERT',50*k,48*k,15*k,IB,DK);im.paste(q,(H,H))
    im=im.resize((N,N),Image.LANCZOS);sichern(im,'teile_druck.png')
def fahne():
    S=2;W,H=1024*S,640*S;im=Image.new('RGB',(W,H),(24,24,26));d=ImageDraw.Draw(im);c=H/8
    d.polygon([(0,0),(W,0),(W,H),(0,H)],fill=OR)
    for i in range(3):
        for j in range(8):d.rectangle([i*c,j*c,(i+1)*c,(j+1)*c],fill=(24,24,26) if (i+j)%2 else (242,242,238))
    text(d,'ZWEITAKT',W*.60,H*.5,H*.205,IB,CR,H*.004,stroke=int(H*.012),sf=(24,24,26));sichern(im.resize((1024,640),Image.LANCZOS),'teile_fahne.png')
def zifferblatt():
    S=4;N=512;M=N*S;im=Image.new('RGB',(M,M),(240,239,233));d=ImageDraw.Draw(im);c=M/2;R=M/2;A=lambda v:math.radians(225-270*v/12.)      # 0..12 x 1000
    P=lambda v,r:(c+r*R*math.cos(A(v)),c-r*R*math.sin(A(v)))
    d.arc([c-.90*R,c-.90*R,c+.90*R,c+.90*R],-math.degrees(A(9.5)),-math.degrees(A(12)),fill=(206,28,18),width=int(.09*R))
    for i in range(61):
        v=i*.2;g=i%5==0;m=i%5==0 or False;d.line([P(v,.93),P(v,.80 if g else .87)],fill=(24,24,26) if v<9.5 or g else (240,239,233),width=int((.022 if g else .010)*R))
    for v in range(13):d.text(P(v,.665),str(v),font=ImageFont.truetype(IX,int(.155*R)),fill=(24,24,26) if v<10 else (190,24,16),anchor='mm')
    d.text((c,c+.36*R),'1/min × 1000',font=ImageFont.truetype(IM,int(.078*R)),fill=(60,60,62),anchor='mm');d.text((c,c-.30*R),'ZWEITAKT',font=ImageFont.truetype(IB,int(.088*R)),fill=(24,24,26),anchor='mm');sichern(im.resize((N,N),Image.LANCZOS),'teile_zifferblatt.png')
def haar():
    """R = Haarpunkte fuer Fellhuellen (Hoehe je Haar), G = Toenung, B = Straehnenkarte (4 Karten nebeneinander, Wurzel oben), A = Laengston"""
    N=512;rng=np.random.default_rng(3);h=np.zeros((N,N));t=np.zeros((N,N));yy,xx=np.mgrid[0:N,0:N];n=2600;P=rng.uniform(0,N,(n,2));H=rng.uniform(.35,1,n)**.8;G=rng.uniform(0,1,n)
    from scipy.spatial import cKDTree
    Q=np.concatenate([P+[a*N,b*N] for a in(-1,0,1) for b in(-1,0,1)]);d,i=cKDTree(Q).query(np.stack([yy.ravel()+.5,xx.ravel()+.5],1));i%=n;d=d.reshape(N,N);i=i.reshape(N,N);h=H[i]*np.clip(1-(d/6.4)**1.5,0,1);t=G[i]
    S=4;k=Image.new('L',(N*S,N*S),0);dr=ImageDraw.Draw(k);ton=Image.new('L',(N*S,N*S),128);dt=ImageDraw.Draw(ton)
    for c in range(4):
        x0=(c*128+64)*S
        for j in range(34):
            a=rng.normal(0,15)*S;b=a*rng.uniform(.6,1.9)+rng.normal(0,9)*S;L=rng.uniform(.62,1.0)*N*S*.985;m=22;pts=[]
            for q in range(m+1):s=q/m;pts.append((x0+np.clip(a+(b-a)*s**1.6+math.sin(s*5+j)*2.0*S,-60*S,60*S),s*L))
            g=int(rng.uniform(60,220))
            for q in range(m):s=q/m;w=max(1,int((3.0*(1-s)**.55+.55)*S));dr.line([pts[q],pts[q+1]],fill=255,width=w);dt.line([pts[q],pts[q+1]],fill=g,width=w)
    k=np.asarray(k.resize((N,N),Image.LANCZOS))/255.;ton=np.asarray(ton.resize((N,N),Image.LANCZOS))/255.;sichern(Image.fromarray((np.stack([h,t,k,ton],2)*255).astype(np.uint8),'RGBA'),'teile_haar.png')
def rost():
    """R = Rostton, G = Punktrost, B = Abplatzer, A = Hoehe (aus Poly-Haven-CC0-Bildern rust_coarse_01, rusty_metal_02, rusty_metal_04)"""
    D=SC+'/teile/ph/';o=lambda n:np.asarray(Image.open(glob.glob(D+n+'.*')[0]).convert('RGB').resize((1024,1024),Image.LANCZOS)).astype(float)/255.;g=lambda n:np.asarray(Image.open(glob.glob(D+n+'.*')[0]).convert('L').resize((1024,1024),Image.LANCZOS)).astype(float)/255.
    nn=lambda a,lo=1,hi=99:np.clip((a-np.percentile(a,lo))/(np.percentile(a,hi)-np.percentile(a,lo)),0,1);a=o('rust_coarse_01_Diff');b=o('rusty_metal_02_Diff');c=o('rusty_metal_04_Diff')
    G=nn((b[...,0]-b[...,2])/(b.sum(2)+.05),20,99.5);B=nn((c[...,0]-c[...,2])/(c.sum(2)+.05),4,92);B=nd.gaussian_filter(B,.7,mode='wrap');R=nn(a.mean(2));A=np.clip(.55*nn(g('rusty_metal_04_Disp'))+.45*nn(g('rust_coarse_01_Disp')),0,1);sichern(Image.fromarray((np.stack([R,G,B,A],2)*255).astype(np.uint8),'RGBA'),'teile_rost.png')
# ================================================================ Lackdesigns
CW,CH=1300.,650.;PX=4096                                  # Zeichenflaeche mm / Arbeitsaufloesung (halb = 2048)
K=PX/CW
class Bild:
    def __init__(s):s.im=Image.new('L',(PX,PX//2),0);s.d=ImageDraw.Draw(s.im)
    def p(s,l):return [((x+CW/2)*K,(CH/2-y)*K) for x,y in l]
    def poly(s,l,f=255):s.d.polygon(s.p(l),fill=f);return s
    def band(s,w,b,f=255):
        from shapely.geometry import LineString
        g=LineString(w).buffer(b/2,cap_style=2,join_style=2)
        for q in getattr(g,'geoms',[g]):s.poly(list(q.exterior.coords),f);[s.poly(list(h.coords),255-f) for h in q.interiors]
        return s
    def geo(s,g,f=255):
        for q in getattr(g,'geoms',[g]):
            if q.geom_type=='Polygon':s.poly(list(q.exterior.coords),f);[s.poly(list(h.coords),255-f) for h in q.interiors]
        return s
    def kreis(s,x,y,r,f=255):s.d.ellipse([s.p([(x-r,y+r)])[0],s.p([(x+r,y-r)])[0]],fill=f);return s
    def m(s):return np.asarray(s.im)>127
def rund(p,r,st=6):
    from moped_kit import fillet
    return fillet(p,r,st)
def bez(a,b,c,d,n=24):t=np.linspace(0,1,n)[:,None];a,b,c,d=[np.asarray(q,float) for q in(a,b,c,d)];return (1-t)**3*a+3*(1-t)**2*t*b+3*(1-t)*t*t*c+t**3*d
def dsg(name,r=None,g=None,b=None,a=None):
    N=PX//2;L=[]
    for q in(r,g,b):L.append(feld(q,16*N/CW,2) if q is not None else np.zeros((N//2,N)))
    L.append(np.clip(a,0,1) if a is not None else np.full((N//2,N),.5));sichern(Image.fromarray((np.stack(L,2)*255+.5).astype(np.uint8),'RGBA'),f'teile_dsg_{name}.png')
def achsen():N=PX//2;x=(np.arange(N)+.5)/N*CW-CW/2;y=CH/2-(np.arange(N//2)+.5)/(N//2)*CH;return x[None],y[:,None]
def xy():x=(np.arange(PX)+.5)/PX*CW-CW/2;y=CH/2-(np.arange(PX//2)+.5)/(PX//2)*CH;return x[None],y[:,None]
def streifen():
    """70er-Dreifachstreifen: laeuft waagrecht ueber den Tank, faellt schraeg ab und laeuft ueber den Seitendeckel aus"""
    from shapely.geometry import LineString
    w=LineString(rund([(900,158),(78,158),(-112,-96),(-900,-96)],[0,92,92,0],5));B=lambda o,b:w.offset_curve(o).buffer(b/2,cap_style=2)
    r=Bild().geo(B(-30,40)).geo(B(40,9));g=Bild().geo(B(9,20));dsg('streifen',r.m(),g.m())
def _zungen(T,x0,ymin,ymax,xv=1000):
    """Flammenrand von oben nach unten. T = Spitze (x,y,Schwung), Kehle (x,y,r), Spitze ... ; vorn alles gefuellt"""
    p=[(xv,ymax)]
    for i in range(0,len(T),2):
        tx,ty,sw=T[i];ob=(T[i-1][0],T[i-1][1]-T[i-1][2]) if i else (x0+40,ymax);un=(T[i+1][0],T[i+1][1]+T[i+1][2]) if i+1<len(T) else (x0+40,ymin);L=ob[0]-tx;M=un[0]-tx;rt=T[i-1][2] if i else 0
        # Oberkante der Zunge: aus der Kehle zurueck, bauchig, dann zur Spitze geschwungen
        p+=list(bez(ob,(ob[0]-.62*L,ob[1]+sw*.25),(tx+.30*L,ty+.22*(ob[1]-ty)-sw*.75),(tx,ty),34))[1:]
        p+=list(bez((tx,ty),(tx+.26*M,ty+.20*(un[1]-ty)-sw*.95),(un[0]-.60*M,un[1]+sw*.10),un,34))[1:]
        if i+1<len(T):cx,cy,r=T[i+1];a=np.linspace(np.pi/2,-np.pi/2,22);p+=[(cx+r*1.5*math.cos(q),cy+r*math.sin(q)) for q in a][1:]
    return p+[(xv,ymin)]
def flammen():
    from shapely.geometry import Polygon
    A=_zungen([(-20,318,18),(206,268,9),(-128,214,34),(146,178,11),(-52,140,-20),(190,112,9),(-172,66,36),(112,34,10),(-30,20,-14)],260,-40,400)
    B=_zungen([(-172,34,16),(-86,6,8),(-326,-44,30),(-128,-76,10),(-232,-108,-16),(-72,-130,9),(-352,-184,34),(-120,-214,10),(-236,-236,-10)],-20,-420,30)
    P=Polygon(A).buffer(0).union(Polygon(B).buffer(0)).buffer(-1.2).buffer(1.2);Q=P.buffer(-8,join_style=1).buffer(-4).buffer(4);R=P.buffer(5.4,join_style=1).difference(P.buffer(2.6))
    X,Y=achsen();V=np.where(Y>16,(X-(-40))/300.,(X-(-300))/280.);dsg('flammen',Bild().geo(P).m(),Bild().geo(Q).m(),Bild().geo(R).m(),np.clip(V,0,1)*np.ones_like(Y))
def jt_renn():
    """Jetforce: Schwung von der Nase ueber die Flanke in die Trittbrettkante, Keil im Heck, dazu Nadelstreifen (Farbe 1 breit, Farbe 2 schmal)"""
    from shapely.geometry import Polygon,LineString
    o=np.concatenate([[(790,134)],bez((680,128),(470,116),(372,20),(356,-110)),bez((356,-110),(346,-206),(270,-262),(150,-262))[1:],bez((150,-262),(60,-262),(-40,-246),(-160,-216))[1:]])
    u=np.concatenate([[(790,82)],bez((680,64),(540,40),(446,-40),(420,-130)),bez((420,-130),(392,-236),(300,-300),(150,-300))[1:],bez((150,-300),(60,-300),(-40,-292),(-160,-262))[1:]])
    A=Polygon(np.r_[o,u[::-1]]).buffer(0);h=Polygon(np.r_[bez((-100,92),(-250,108),(-420,176),(-700,350)),bez((-700,272),(-430,120),(-330,72),(-100,72))]).buffer(0)
    l=LineString(o);n=l.offset_curve(13).buffer(5,cap_style=2).union(l.offset_curve(25).buffer(2.5,cap_style=2)) if l.offset_curve(13).distance(A)>9 else l.offset_curve(-13).buffer(5,cap_style=2).union(l.offset_curve(-25).buffer(2.5,cap_style=2))
    k=LineString(bez((-100,92),(-250,108),(-420,176),(-700,350)));m=[k.offset_curve(q).buffer(b,cap_style=2) for s in(1,-1) for q,b in((13*s,5),(25*s,2.5)) if k.offset_curve(13*s).distance(h)>9]
    from shapely.affinity import scale;q_=lambda G:scale(G,.6282,.6282,origin=(0,0))                          # im Spiel hat der Lackkasten der Jetforce den Massstab 0,55 (gezeichnet mit 0,8755)
    r=Bild().geo(q_(A)).geo(q_(h));g=Bild().geo(q_(n));[g.geo(q_(q)) for q in m];dsg('jt_renn',r.m(),g.m())
def blitz():
    """grosser Blitz von vorn oben nach hinten unten, mit Schlagschatten"""
    from shapely.geometry import Polygon
    from shapely.affinity import translate
    p=[(700,330),(96,232),(132,186),(-40,150),(6,98),(-146,62),(-92,6),(-226,-34),(-176,-82),(-620,-232),(-96,-128),(-134,-86),(8,-44),(-34,4),(112,44),(66,98),(214,128),(168,180),(700,276)]
    P=Polygon(p);S=translate(P,-13,-17).difference(P.buffer(3.2,join_style=2));dsg('blitz',Bild().geo(P).m(),Bild().geo(S).m())
def karo():
    """Rennkaro: hinten volle Felder, nach vorn schrumpfend"""
    r=Bild();g=Bild();q=37.5
    for i in range(-18,18):
        for j in range(-9,10):
            x=(i+.5)*q;y=(j+.5)*q-4;f=np.clip((190-x-.30*(y))/330.,0,1);f=1.0 if f>.86 else f/.86
            if f<.09:continue
            h=q/2*f*(1.0 if f<1 else 1.004);(r if (i+j)%2 else g).poly([(x-h,y-h),(x+h,y-h),(x+h,y+h),(x-h,y+h)])
    dsg('karo',r.m(),g.m())
def camo():
    """Tarnflecken, kachelbar"""
    N=PX//4;rng=np.random.default_rng(11)
    def feld_(s,e=1.0):
        a=rng.normal(size=(N//2,N));a=nd.gaussian_filter(a,(s,s*1.75),mode='wrap');a/=a.std();b=rng.normal(size=(N//2,N));b=nd.gaussian_filter(b,(s*.38,s*.7),mode='wrap');b/=b.std();return a+b*.34
    G=lambda f,q:np.asarray(Image.fromarray(((nd.gaussian_filter(f,2.0,mode='wrap')>np.quantile(f,q))*255).astype(np.uint8)).resize((PX,PX//2),Image.LANCZOS))>127
    a,b,c=feld_(21),feld_(19),feld_(14);R=G(a,.60);g=G(b,.66)&~G(a,.72);B=G(c,.80);
    dsg('camo',R,g,B)
def rallye():
    """80er-Rallye: schraege Farbflaechen hinten, Nadelstreifen, breites Band"""
    s=.62;q=lambda x,y:(x+y*s,y);r=Bild();g=Bild()
    def schr(b,x0,x1,y0=-400,y1=400):b.poly([q(x0,y0),q(x1,y0),q(x1,y1),q(x0,y1)])
    schr(r,-900,-196);schr(g,-186,-128);schr(r,-118,-104);schr(g,-94,-86)
    r.poly([(-110+.62*96,96),(900,150),(900,190),(-110+.62*134,134)]);g.poly([(-110+.62*78,78),(900,126),(900,140),(-110+.62*88,88)]);r.poly([(-110+.62*66,66),(900,110),(900,116),(-110+.62*71,71)]);dsg('rallye',r.m(),g.m())
def neon():
    """Leuchtlinien mit Knicken und Knoten"""
    r=Bild();g=Bild()
    W=[[(760,196),(226,196),(176,146),(20,146),(-34,92),(-34,60),(-120,-26),(-280,-26),(-330,-76),(-760,-76)],[(760,96),(282,96),(232,46),(96,46),(60,10),(-60,-110),(-228,-110),(-262,-144),(-262,-206),(-300,-244),(-760,-244)]]
    r.band(W[0],7.5);g.band(W[1],7.5);r.band([(140,122),(44,122),(12,90),(12,58)],4.5);g.band([(-70,-60),(-206,-60),(-236,-78),(-292,-78)],4.5);r.band([(-110,-150),(-196,-150),(-226,-180)],4.5);g.band([(300,168),(206,168),(188,150)],4.5)
    for b,(x,y) in((r,(12,58)),(r,(140,122)),(g,(-292,-78)),(g,(-70,-60)),(r,(-110,-150)),(r,(-226,-180)),(g,(300,168))):b.kreis(x,y,8.5)
    for b,(x,y) in((r,(12,58)),(r,(140,122)),(g,(-292,-78)),(g,(-70,-60)),(r,(-110,-150)),(r,(-226,-180)),(g,(300,168))):b.kreis(x,y,4.2,0)
    dsg('neon',r.m(),g.m())
def heimsheim():
    """Schriftzug auf dem Tank, Dorf mit Schloss auf dem Seitendeckel. Schrift liegt bei x 88 +-175, y 128 +-36 (wird links gespiegelt)"""
    r=Bild();g=Bild();S='HEIMSHEIM';SP=4.2*K;h=56.
    for _ in range(4):f=ImageFont.truetype(IB,int(h*K*1.375));w=sum(f.getlength(c) for c in S)+8*SP;h*=344*K/w      # Laufweite so gross, dass die Buchstaben im Abstandsfeld getrennt bleiben
    t=Image.new('L',(int(w+8*K),int(110*K)),0);d=ImageDraw.Draw(t);cx=4*K
    for c in S:d.text((cx,t.height/2),c,font=f,fill=255,anchor='lm');cx+=f.getlength(c)+SP
    o=r.p([(88-t.width/K/2,128+55)])[0];r.im.paste(255,(int(o[0]),int(o[1])),t)
    g.band([(760,82),(250,82),(-150,82)],7);g.band([(760,70),(250,70),(-150,70)],2.6)
    # Dorf: Haeuser, Schloss, Kirche; unten durchlaufende Flaeche
    y0=-150;D=g.d;o=g.p([(-148,y0)])[0];burg(D,o[0],o[1],122*K,255,0)
    for x,w,h,gi in((-330,34,30,22),(-292,30,40,20),(-258,36,26,24),(-46,34,34,22),(-10,30,26,20),(24,40,36,24),(68,34,28,20),(106,38,40,24),(148,34,28,22),(-400,40,34,24),(-366,34,24,20),(186,40,36,22),(230,34,26,20)):g.poly([(x,y0),(x,y0+h),(x-3,y0+h),(x+w/2,y0+h+gi),(x+w+3,y0+h),(x+w,y0+h),(x+w,y0)])
    x=-222;g.poly([(x-9,y0),(x-9,y0+64),(x-12,y0+64),(x,y0+118),(x+12,y0+64),(x+9,y0+64),(x+9,y0)])
    g.poly([(-900,y0+1),(900,y0+1),(900,y0-9),(-900,y0-9)]);r.poly([(-900,y0-15),(900,y0-15),(900,y0-21),(-900,y0-21)])
    F=g.m().copy()
    q=Bild()
    for hx in(-322,-306,-284,-272,-250,-234,-38,-24,-2,10,34,50,76,90,116,132,156,170):q.poly([(hx,y0+12),(hx+5.5,y0+12),(hx+5.5,y0+20),(hx,y0+20)])
    dsg('heimsheim',r.m(),F&~q.m())
ALLE=dict(jt_renn=jt_renn,glyphen=glyphen,schild=schild_druck,druck=druck,fahne=fahne,zifferblatt=zifferblatt,haar=haar,rost=rost,streifen=streifen,flammen=flammen,blitz=blitz,karo=karo,camo=camo,rallye=rallye,neon=neon,heimsheim=heimsheim)
if __name__=='__main__':
    for n in (sys.argv[1:] or ALLE):ALLE[n]()
