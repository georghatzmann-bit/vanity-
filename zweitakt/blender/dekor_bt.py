#!/usr/bin/env python3
"""Dekorsaetze der Beta (bt_des_kit, bt_des_kit2): tex/design_beta_<id>.png, 1024 x 768. Schwarz = Lack des Mopeds, R = Farbe 1, G = Farbe 2 (shaders/moped_lack.gdshader).
Muster frei entworfen. Lage der Felder wie im Dekorbogen: moped_beta_plastik.uv_*"""
import os,sys,numpy as np
from PIL import Image,ImageDraw
import moped_beta_tex as T
from moped_beta_tex import Feld,zeichen,balken,BW,BH,PX,KL,PK,FB,FX
from moped_lib import spline
T.SS=SS=1;L=(0,0,0,255);A=(255,0,0,255);B=(0,255,0,255)
def zug(P,W,n=40):
    """geschwungenes Band: P = Mittellinie, W = Breiten an den Stuetzpunkten"""
    c=spline([(*p,0.) for p in P],n)[:,:2];t=np.gradient(c,axis=0);t/=np.linalg.norm(t,axis=1)[:,None];q=np.stack([-t[:,1],t[:,0]],1);w=np.interp(np.linspace(0,1,len(c)),np.linspace(0,1,len(W)),W)[:,None]/2;return [tuple(v) for v in np.r_[c+q*w,(c-q*w)[::-1]]]
# ---------------------------------------------------------------- Satz 1: ruhige grosse Schwuenge, helles Zahlenfeld, dunkle Unterkante
def s1(F,li):
    p=F.poly;Z=lambda c,P,W:F.poly(zug(P,W),c)
    p([(470,560),(470,752),(300,741),(196,738),(150,560)],B);Z(A,[(330,560),(262,640),(236,700),(228,752)],[10,9,8,4]);Z(L,[(300,560),(238,640),(214,700),(206,752)],[5,4,4,2])   # Schenkel vorn dunkel, zwei feine Linien
    Z(B,[(420,800),(330,828),(262,812),(200,786),(150,775)],[34,26,20,12,2]);Z(A,[(420,842),(330,858),(262,842),(196,808),(150,792)],[12,14,12,8,1])
    Z(A,[(214,842),(100,880),(-60,872),(-230,838),(-330,820)],[2,22,30,20,4]);Z(B,[(214,866),(100,908),(-60,900),(-240,858),(-420,880)],[2,20,28,24,10]);Z(L,[(150,884),(60,894),(-60,886),(-200,856)],[1,3,4,2])
    Z(B,[(150,560),(60,700),(-60,744),(-200,740),(-330,700)],[60,50,40,26,30]);Z(A,[(190,700),(90,736),(-60,776),(-180,770),(-300,740)],[2,10,14,12,3])
    p([(-150,620),(-360,620),(-356,742),(-300,752),(-236,716),(-150,722)],B);Z(A,[(-150,690),(-230,684),(-300,712),(-360,752)],[14,12,10,5]);Z(L,[(-150,664),(-230,656),(-320,680),(-366,710)],[6,6,5,3])
    p([(-268,806),(-360,760),(-430,742),(-560,820),(-660,900),(-720,960),(-560,926),(-400,866)],A);p([(-300,610),(-356,736),(-428,724),(-560,800),(-660,880),(-660,760),(-440,600)],B);Z(L,[(-330,742),(-428,732),(-556,810),(-680,914)],[5,6,6,3])
    Z(L,[(-268,816),(-400,872),(-560,931),(-700,956)],[2,7,7,2])
    if li:zeichen(F,'BETA',(243,752),(-1.03,.15),(-.62,.90),A,h=43,rand=B,randb=5.,luecke=9)
    else:zeichen(F,'BETA',(-94,793.),(1.03,-.15),(.52,.90),A,h=43,rand=B,randb=5.,luecke=9)
    a=(-462,812);F.text('RR 50',FB,50,a,(a[0]-9,a[1]+3.9) if li else (a[0]+9,a[1]-3.9),B,None,0,.25,1.12,2.)
def k1(F):
    p=F.poly;p([(-10,-105),(KL+10,-105),(KL+10,105),(-10,105)],L)
    for s in(1,-1):
        q=lambda *P:[(x,s*y) for x,y in P];p(q((-10,105),(-10,60),(250,58),(420,30),(KL-60,16),(KL+10,14),(KL+10,30),(KL-60,34),(440,56),(300,105)),A);p(q((300,105),(440,62),(KL-60,40),(KL+10,36),(KL+10,105)),B);p(q((-10,46),(230,46),(400,22),(KL-120,8),(400,16),(230,39),(-10,39)),B)
def m1(F):
    p=F.poly;p([(-130,-8),(130,-8),(130,200),(-130,200)],L);p([(-84,24),(84,24),(100,78),(-100,78)],A)
    for s in(1,-1):p([(s*x,y) for x,y in((130,-8),(92,-8),(108,60),(112,100),(130,100))],B);p([(s*x,y) for x,y in((130,112),(60,104),(20,120),(60,128),(130,140))],A);p([(s*x,y) for x,y in((130,146),(70,134),(40,150),(80,200),(130,200))],B)
    F.text('RR',FB,30,(0,51),(9,51),B,None,0,.2,1.15,2.)
def w1(F):
    p=F.poly;p([(-5,-32),(445,-32),(445,32),(-5,32)],B);p([(-5,-10),(120,-10),(300,8),(445,8),(445,14),(290,14),(110,-4),(-5,-4)],A);p([(-5,2),(100,2),(280,20),(445,20),(445,23),(276,23),(96,5),(-5,5)],L)
# ---------------------------------------------------------------- Satz 2: rote Flaechen, breite schraege Balken
def s2(F,li):
    p=F.poly;p([(470,540),(470,1000),(-960,1000),(-960,540)],A);S=lambda x,b,c:p([(x,540),(x-b,540),(x-b-250,1000),(x-250,1000)],c)              # Balken von vorn unten nach hinten oben
    S(330,30,L);S(292,16,B);S(268,7,L)
    S(-4,60,L);S(-72,44,B);S(-126,14,L);S(-150,8,B)
    p([(-300,560),(-300,800),(-420,742),(-440,560)],L);p([(-286,812),(-376,768),(-430,752),(-560,826),(-660,904),(-740,966),(-560,934),(-400,876)],B);p([(-300,784),(-376,752),(-430,738),(-560,812),(-700,920),(-700,908),(-560,798),(-430,726),(-376,740),(-300,770)],L)
    p([(214,858),(110,930),(-230,880),(-230,866),(90,912),(180,850)],B)
    if li:zeichen(F,'BETA',(243,752),(-1.03,.15),(-.62,.90),B,h=43,rand=L,randb=6.,luecke=9)
    else:zeichen(F,'BETA',(-94,793.),(1.03,-.15),(.52,.90),B,h=43,rand=L,randb=6.,luecke=9)
    a=(-470,818);F.text('50',FB,58,a,(a[0]-9,a[1]+3.9) if li else (a[0]+9,a[1]-3.9),A,None,0,.25,1.3,3.)
def k2(F):
    p=F.poly;p([(-10,-105),(KL+10,-105),(KL+10,105),(-10,105)],A)
    for s in(1,-1):
        for x,b,c in((120,50,L),(182,26,B),(220,10,L),(KL-210,46,B),(KL-154,16,L)):p([(x,0),(x+b,0),(x+b-90,s*105),(x-90,s*105)],c)
def m2(F):
    p=F.poly;p([(-130,-8),(130,-8),(130,200),(-130,200)],A);p([(-92,20),(92,20),(106,80),(-106,80)],L);p([(-84,25),(84,25),(97,75),(-97,75)],B)
    for s in(1,-1):p([(s*x,y) for x,y in((130,100),(40,108),(0,126),(0,134),(44,116),(130,110))],B);p([(s*x,y) for x,y in((130,118),(50,124),(0,144),(0,200),(130,200))],L)
    F.text('50',FB,34,(0,50),(9,50),A,None,0,.2,1.25,3.)
def w2(F):
    p=F.poly;p([(-5,-32),(445,-32),(445,32),(-5,32)],A)
    for x,b,c in((40,60,L),(110,30,B),(148,8,L),(330,50,B),(390,14,L)):p([(x,-32),(x+b,-32),(x+b+34,32),(x+34,32)],c)
def bogen(s,k,m,w,name):
    im=Image.new('RGBA',(BW,BH),L)
    def feld(box,f,mal,*a,vorn=False):
        x0,y0,x1,y1=box;t=Image.new('RGBA',(x1-x0,y1-y0),L);mal(Feld(t,lambda u,v:tuple(np.array(f(u,v))-[x0,y0])),*a);im.paste(t.transpose(Image.FLIP_LEFT_RIGHT) if vorn else t,(x0,y0))       # vorn = auf der Maske liest man von vorn, dort laeuft die Abwicklung andersherum
    feld((0,6,BW,1196),lambda y,z:(20+(440-y)*PX,20+(985-z)*PX),s,True);feld((0,1198,BW,2388),lambda y,z:(20+(y+945)*PX,1210+(985-z)*PX),s,False);feld((0,2390,1846,BH),lambda q,x:(20+q*PK,2400+(x+105)*PX),k);feld((1850,2390,2620,BH),lambda x,t:(1860+(x+130)*PX,2420+t*PX),m,vorn=True)
    feld((2640,2404,BW,2580),lambda a,h:(2660+a*PX,2410+(28-h)*PX),w);feld((2640,2604,BW,2780),lambda a,h:(2660+(440-a)*PX,2610+(28-h)*PX),w)
    ImageDraw.Draw(im).rectangle((2660,2800,3060,3060),fill=A)
    o=T.OUT+'design_beta_%s.png'%name;im.convert('RGB').resize((1024,768),Image.BOX).save(o+'.neu','PNG',optimize=True);os.replace(o+'.neu',o);print(o,os.path.getsize(o)//1024,'KB')
if __name__=='__main__':bogen(s1,k1,m1,w1,'bt_des_kit');bogen(s2,k2,m2,w2,'bt_des_kit2')
