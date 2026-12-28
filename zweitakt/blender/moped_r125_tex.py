#!/usr/bin/env python3
"""Yamaha R125 (2025, blau): Dekorbogen tex/dekor_r125.png (4096 x 2048, durchsichtig = Lack) und Grund der Anzeige tex/tacho_r125.png (1024 x 532, ohne Messwerte).
Lage im Bogen: moped_r125_mass.uv_flanke / uv_kotfluegel / uv_kanzel_l. Alle Formen in mm am Rad gerechnet, Schriften sind schlichte eigene Blockbuchstaben oder eine normale Groteske, keine Firmenzeichen."""
import os,sys,math,numpy as np
from PIL import Image,ImageDraw,ImageFont
from shapely.geometry import Polygon,LineString,box
from shapely.affinity import affine_transform
from shapely.ops import unary_union
import moped_r125_mass as M
from moped_lib import FB,FX,FS
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/mopeds/tex/'
rgb=lambda n:tuple(int(M.HEX[n][i:i+2],16) for i in(1,3,5))
WEISS,FELD,CYAN,LACK=rgb('weiss'),rgb('feld'),rgb('cyan'),rgb('lack');SS=3
def _lw(L,b,**k):return LineString(L).buffer(b/2,cap_style='flat',join_style='mitre',mitre_limit=4,**k)
def r125():
    """R125 als breite schraege Blockschrift (eigene schlichte Buchstaben) in mm: Grundlinie z=0, R 18,5 hoch, Ziffern 14 hoch, Grundlinie 131 lang, Neigung .83"""
    R=unary_union([box(0,0,12,18.5),box(0,14.2,45,18.5),Polygon([(37,7.4),(45,7.4),(48.5,10),(48.5,18.5),(37,18.5)]),box(15.5,7.4,45,11.2),Polygon([(16.5,7.4),(29,7.4),(56.5,0),(38,0)])])
    h=14.;q=3.5;m=h/2-q/2;o=h-q;one=unary_union([box(60.5,0,70.7,h),box(55.5,o,62,h)])
    two=unary_union([box(74.,o,100.5,h),box(91.5,m,100.5,h),box(74.,m,100.5,m+q),box(74.,0,83.,m+q),box(74.,0,100.5,q)]);five=unary_union([box(104,o,131.5,h),box(104,m,113.,h),box(104,m,131,m+q),box(122.,0,131,m+q),box(104,0,131,q)])
    return affine_transform(unary_union([R,one,two,five]),[1,.83,0,1,0,0])
def setzen(g,a,e):
    """Schrift (Grundlinie 131 lang) auf die Strecke a-e (y,z) setzen; oben bleibt oben"""
    a,e=np.array(a,float),np.array(e,float);d=(e-a);k=np.linalg.norm(d)/131.;d/=np.linalg.norm(d);n=np.array([-d[1],d[0]])
    if n[1]<0:n=-n
    return affine_transform(g,[d[0]*k,n[0]*k,d[1]*k,n[1]*k,a[0],a[1]])
def _weiss():
    ob=[(228,726),(232.5,724.5),(370,722.4),(588.7,714.4),(640,668.4),(700,668.4),(700,560),(462.3,560),(588.7,671),(560,701.2),(229,713.3),(222,713.6)];return Polygon(ob).buffer(0)
def _schwarz():return Polygon([(150,713.4),(229,713.4),(560,701.3),(588.8,671),(462.2,559.9),(522.5,637.4),(510,648),(285,656),(150,659.6)]).buffer(0)
def flanke(s):
    """Farbflaechen in mm (y,z); s = Seite"""
    w,k=_weiss(),_schwarz();c=[]
    if s>0:t=setzen(r125(),(421.4,681.8),(552.4,677.6));L=[(258,705.2),(445,698.)];ab=258;st=lambda y:705.2-(y-258)*.0278
    else:t=setzen(r125(),(558.,673.4),(426.,679.9));L=[(255,699.7),(450,691.3)];ab=255;st=lambda y:699.7-(y-255)*.0253
    c.append(_lw(L,4.5));c.append(t)
    for i in range(11):
        y=ab-3.-2.8*i;z=st(y);b=1.75-.1*i;c.append(Polygon([(y-b/2-1.4*s*1,z-2.25),(y+b/2-1.4*s*1,z-2.25),(y+b/2+1.4*s*1,z+2.25),(y-b/2+1.4*s*1,z+2.25)]))
    return [(w,WEISS),(k.difference(w),FELD),(Polygon([(588.4,670.6),(522.5,637.4),(462.6,560.4)]).intersection(k).difference(w),(40,40,42)),(unary_union(c).intersection(k.buffer(-1.)),CYAN)]
def yamaha():
    """YAMAHA vorn auf dem Schutzblech, Bogen wie am Foto: (x,z) in mm, von vorn lesbar (Leserichtung -x)"""
    from moped_kit import text_polys
    ps,w=text_polys('YAMAHA',FX,13.2,1.0);g=[Polygon(o,h).buffer(.22,join_style='mitre') for o,h in ps];g=unary_union(g);x0,y0,x1,y1=g.bounds;k=83./(x1-x0);h=9.6/(y1-y0);o=[]
    for q in g.geoms:
        c=(q.bounds[0]+q.bounds[2])/2;u=(c-(x0+x1)/2)*k;a=-math.atan(2*7.4*u/42.**2*.95);co,si=math.cos(a),math.sin(a);z=590.6-7.4*(u/42.)**2;o.append(affine_transform(q,[k*co,-h*si,k*si,h*co,u-c*k*co+y0*h*si,z-c*k*si-y0*h*co]))
    return unary_union([affine_transform(q,[-1,0,0,1,0,0]) for q in o])
def balken():
    """schraege Balken an der linken Nasenseite: einer gross, drei nach oben kleiner werdend, dazu ein grauer Schatten (x,z)"""
    w=unary_union([Polygon(q) for q in([(-109.5,809.5),(-122.5,835.3),(-148,848.6),(-135.4,826.4)],[(-139.2,828.8),(-148.6,843.6),(-163.4,851.4),(-156.4,840.2)],[(-159.8,843.2),(-165.8,852.5),(-178.4,858.9),(-172.8,850.2)],[(-176.8,854.),(-180.8,860.8),(-193.,866.8),(-183.,858.4)])])
    g=unary_union([Polygon([(-147.,845.),(-165,854.),(-178.5,861.6),(-201,873.),(-193,866.),(-178,856.),(-160,847.)]),Polygon([(-124.5,807.),(-139.2,827.),(-160.,842.),(-178.,853.6),(-177.,850.6),(-161,837.),(-139,819.)])]).buffer(0)
    return [(g.difference(w.buffer(.9,join_style='mitre')),(104,108,138)),(w,WEISS)]
def _mal(D,g,f,uv):
    for q in getattr(g,'geoms',[g]):
        if q.geom_type!='Polygon' or q.area<.02:continue
        D.polygon([tuple(p) for p in uv(np.array(q.exterior.coords)[:,:2])],fill=f+(255,))
        for h in q.interiors:D.polygon([tuple(p) for p in uv(np.array(h.coords)[:,:2])],fill=(0,0,0,0))
def _feld(im,lagen,ecke,groesse,uv,saum):
    """Lagen uebermalt zeichnen (SS-fach), klein rechnen; unter durchsichtigen Raendern laeuft die Farbe weiter (kein Saum beim Verkleinern)"""
    from scipy.ndimage import distance_transform_edt as edt
    W,H=groesse;f=lambda q:(uv(q)-np.array(ecke))*SS;C=np.zeros((H,W,3));A=np.zeros((H,W))
    for g,c in lagen:
        m=Image.new('RGBA',(W*SS,H*SS),(0,0,0,0));_mal(ImageDraw.Draw(m),g,c,f);a=np.asarray(m.getchannel('A').resize((W,H),Image.BOX),float)/255;C=C*(1-a[...,None])+np.array(c,float)*a[...,None];A=a+A*(1-a)
    ok=A>.02;C[ok]/=np.maximum(A[ok],.02)[...,None]
    if ok.any() and not ok.all():ix=edt(~ok,return_distances=False,return_indices=True);C=C[tuple(ix)]
    im[ecke[1]:ecke[1]+H,ecke[0]:ecke[0]+W]=np.dstack([C.clip(0,255),A*255]).round().astype(np.uint8)
def dekor():
    im=np.zeros((M.BH,M.BW,4),np.uint8);im[...,:3]=LACK;px=lambda f:(lambda q:f(q)*[M.BW,M.BH])
    _feld(im,flanke(1),(0,0),(2570,970),px(lambda q:M.uv_flanke(np.c_[np.full(len(q),220.),q])),0)
    _feld(im,flanke(-1),(0,970),(2570,970),px(lambda q:M.uv_flanke(np.c_[np.full(len(q),-220.),q])),0)
    _feld(im,[(yamaha(),WEISS)],(2690,10),(664,388),px(lambda q:M.uv_kotfluegel(np.c_[q[:,0],np.zeros(len(q)),q[:,1]])),0)
    _feld(im,balken(),(2690,970),(600,526),px(lambda q:M.uv_kanzel_l(np.c_[q[:,0],np.zeros(len(q)),q[:,1]])),0)
    os.makedirs(OUT,exist_ok=True);i=Image.fromarray(im);t=OUT+f'.dekor_r125.{os.getpid()}.png';i.save(t,optimize=True);os.replace(t,OUT+'dekor_r125.png');return i
# ---------------------------------------------------------------- Anzeige (Strassenansicht nach Foto: Bogen 0..13, Tempo gross, Gang, Tank)
BOGEN=[(0,(66,338)),(1,(80,316)),(2,(98,290)),(3,(119,266)),(4,(147,239)),(5,(181,211)),(6,(226,184)),(7,(284,158)),(8,(376,135)),(9,(474,122)),(10,(580,115)),(11,(682,112)),(12,(738,112)),(13,(790,112))]
def _bogen(n,ab=0.):
    """Punkt der Skala bei n (x1000/min), ab = Abstand nach innen"""
    from scipy.interpolate import PchipInterpolator as F
    k=[a for a,_ in BOGEN];x,y=F(k,[p[0] for _,p in BOGEN]),F(k,[p[1] for _,p in BOGEN]);n=np.atleast_1d(np.asarray(n,float));d=np.stack([x(n,1),y(n,1)],1);d/=np.linalg.norm(d,axis=1,keepdims=True);return np.stack([x(n),y(n)],1)+np.stack([-d[:,1],d[:,0]],1)*ab
def tacho():
    s=2;w,h=1024,532;im=Image.new('RGB',(w*s,h*s),(9,9,11));d=ImageDraw.Draw(im);Wt=(238,240,242);G=(120,124,128);D=(38,40,43);R=(232,44,34);f=lambda p,q:ImageFont.truetype(p,int(q*s));P=lambda L:[tuple(np.asarray(p,float)*s) for p in L];T=lambda x,y,t,c,q,a='mm',p=FB:d.text((x*s,y*s),t,fill=c,font=f(p,q),anchor=a)
    d.rectangle(P([(0,0),(w,h)]),fill=(9,9,11));d.line(P([(56,74),(830,74)]),fill=(70,74,78),width=3);d.line(P([(56,472),(830,472)]),fill=(70,74,78),width=3)
    for a,b in zip(range(13),range(1,14)):
        t=np.linspace(a+.035,b-.035,14);tief=lambda n:np.interp(n,[0,7,13],[46,38,34]);A=_bogen(t,7.);B=np.stack([_bogen(q,float(tief(q)))[0] for q in t]);d.polygon(P(np.r_[A,B[::-1]]),fill=D);d.line(P(_bogen(np.linspace(a+.02,b-.02,14))),fill=R if a>=11 else Wt,width=9,joint='curve')
    for n in range(14):q=_bogen(n,-22. if n<8 else -20.)[0];T(q[0],q[1],str(n),R if n>=11 else Wt,26 if n<11 else 25)
    T(664,168,'x1000 r/min',Wt,19,'mm',FS)
    T(560,330,'km/h',Wt,34,'lm')                                                                            # davor schreibt das Spiel das Tempo (Mitte 455,300, 120 hoch)
    T(706,358,'QS',(74,78,82),27,'rm');d.line(P([(714,372),(724,344)]),fill=G,width=4);T(732,358,'TCS',Wt,27,'lm')
    d.line(P([(866,196),(866,452)]),fill=Wt,width=5);T(842,198,'F',Wt,28);T(842,448,'E',Wt,28)
    for i in range(8):y=200+i*31.5;d.polygon(P([(876,y),(912,y),(912,y+28),(876,y+28)]),fill=D);d.line(P([(860,y),(866,y)]),fill=Wt,width=4)
    x,y=834,322;d.rounded_rectangle(P([(x-13,y-16),(x+5,y+16)]),6,outline=Wt,width=5);d.rectangle(P([(x-8,y-11),(x,y-2)]),outline=Wt,width=4);d.line(P([(x+5,y-10),(x+12,y-4),(x+12,y+9),(x+6,y+9)]),fill=Wt,width=4)
    d.ellipse(P([(672,30),(692,50)]),outline=Wt,width=4);d.line(P([(682,34),(682,41),(687,41)]),fill=Wt,width=3)
    T(60,440,'ODO',Wt,28,'lm');T(420,440,'km',Wt,28,'lm')
    im=im.resize((w,h),Image.LANCZOS);t=OUT+f'.tacho_r125.{os.getpid()}.png';im.save(t,optimize=True);os.replace(t,OUT+'tacho_r125.png');return im
def alles():dekor();tacho();print('Dekor und Tacho geschrieben:',OUT)
if __name__=='__main__':alles()
