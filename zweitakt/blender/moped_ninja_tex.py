#!/usr/bin/env python3
"""Kawasaki Ninja 125: Dekorbogen (tex/dekor_ninja.png) und Grund der Anzeige (tex/tacho_ninja.png, ohne Messwerte: die rechnet das Spiel).
Durchsichtig = Lackfarbe. Lage der Felder: moped_ninja_kleid.DS (Seitendeckel, beide Seiten gleich) und DF (Flanke, je Seite eigenes Feld, Schrift beidseitig lesbar).
Streifen und Punktraster sind frei gerechnet, die Schrift ist eine schlichte Groteske, schraeg gestellt."""
import os,math,numpy as np
from PIL import Image,ImageDraw,ImageFont
from scipy.interpolate import PchipInterpolator
from moped_ninja_kleid import AT,DS,DF,FLECK
from moped_lib import FB,FX,FS
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/mopeds/tex/'
HELL,DUNKEL,TINTE=(201,201,198),(40,41,44),(36,37,40)
# (Farbe, halbe Breite, Beginn der Punkte, Beginn der vollen Flaeche, Hoehe der Mittellinie bei y = 0, Steigung): am Werksbild und am Foto auf dem Deckel gemessen, laufen bis unter das Rahmenrohr
STREIFEN=[(HELL,3.95,-140,-80,731.4,-.184),(HELL,3.75,-112,-50,748.6,-.183),(HELL,3.75,-79,-19,765.8,-.184),
          (DUNKEL,4.7,-58,-10,740.1,-.184),(DUNKEL,5.1,-21,27,757.2,-.184),(DUNKEL,4.7,13,62,774.2,-.184),(DUNKEL,8.3,42,112,796.8,-.160)]
PITCH,DREH=3.9,math.radians(19.)                                                         # Punktraster: quadratisch, um 19 Grad gedreht; Groesse waechst quer zu den Reihen
def streifen():
    """Feld des Seitendeckels: (h,w,4) 0..1; Kanten ueber Abstand geglaettet"""
    s=DS['s'];y0,y1,z0,z1=-150.,250.,676.,812.;w,h=int((y1-y0)*s),int((z1-z0)*s);y,z=np.meshgrid(y0+(np.arange(w)+.5)/s,z1-(np.arange(h)+.5)/s);C=np.zeros((h,w,3));A=np.zeros((h,w));co,si=math.cos(DREH),math.sin(DREH)
    p,q=(y*co+z*si)/PITCH,(-y*si+z*co)/PITCH;p,q=np.round(p)*PITCH,np.round(q)*PITCH;yc,zc=p*co-q*si,p*si+q*co;ab=np.hypot(y-yc,z-zc)                          # naechster Rasterpunkt
    for f,b,p0,p1,c0,g in sorted(STREIFEN,key=lambda q:q[0]!=DUNKEL):
        n=1/math.hypot(1,g);d=(z-c0-g*y)*n;dc=(zc-c0-g*yc)*n;lang=lambda y,z,d:(y+(z-c0)*g)*n*n-1.76*d*n                                                          # wo die Reihe die Mittellinie kreuzt
        t=np.clip((lang(yc,zc,dc)-p0)/(p1-p0),0,1.4);r=np.where(t>0,.55+(PITCH*.735-.55)*t**.9,-9.);r=np.where(t>=1,PITCH,r);a=np.clip((r-ab)*s+.5,0,1)*((np.abs(dc)<b+.35)|(t>.62))
        a=np.where(lang(y,z,d)>p1+4,1.,a)*np.clip((b-np.abs(d))*s+.5,0,1);C=C*(1-a[...,None])+np.array(f)/255*a[...,None];A=np.maximum(A,a)
    C/=np.maximum(A,1e-6)[...,None];return C,A,(int(DS['u0']+(y0-DS['y0'])*s),int(DS['v0']+(DS['z1']-z1)*s))
def wort(txt,laenge,hoehe,schraeg,px,font=FX,sperr=.05):
    """Wort als Maske, Laenge/Hoehe der Grossbuchstaben in mm, px je mm"""
    f=ImageFont.truetype(font,400);W=[f.getlength(c) for c in txt];sp=400*sperr;w=int(sum(W)+sp*(len(txt)-1));m=Image.new('L',(w+40,560),0);d=ImageDraw.Draw(m);x=20.
    for c,q in zip(txt,W):d.text((x,40),c,fill=255,font=f);x+=q+sp
    m=m.crop(m.getbbox());w,h=m.size;H,L=hoehe*px,laenge*px;k=schraeg*h/w;return m,L,H
def schrift(im,txt,a,e,hoehe,schraeg,feld,font=FX):
    """Wort von a nach e (Grundlinie, mm y/z) ins Flankenfeld; feld 'r' oder 'l' entscheidet, wie herum gelesen wird"""
    s=DF['s'];q=8;m,_,_=wort(txt,1,1,0,q,font);w,h=m.size;f=(lambda y,z:np.array([DF['ur']+(y-DF['y0'])*s,DF['v0']+(DF['z1']-z)*s])) if feld=='r' else (lambda y,z:np.array([DF['ul']+(DF['y1']-y)*s,DF['v0']+(DF['z1']-z)*s]))
    A,E=f(*a),f(*e);r=(E-A);n=np.array([r[1],-r[0]])/np.hypot(*r)*hoehe*s;n=n+r/np.hypot(*r)*hoehe*s*schraeg;SS=4;lo=np.floor(np.min([A,E,A+n,E+n],0)-3);hi=np.ceil(np.max([A,E,A+n,E+n],0)+3);W,H=(hi-lo).astype(int)
    M=np.stack([r/w,-n/h],1);o=(A+n-lo);I=np.linalg.inv(M*SS);t=-I@(o*SS);g=m.transform((W*SS,H*SS),Image.AFFINE,(I[0,0],I[0,1],t[0],I[1,0],I[1,1],t[1]),Image.BICUBIC).resize((W,H),Image.BOX);im.paste(Image.new('RGBA',(W,H),TINTE+(255,)),tuple(lo.astype(int)),g)
def dekor():
    W,H=AT;im=Image.new('RGBA',(W,H),TINTE+(0,));schrift(im,'NINJA',(456,757),(548,743.5),21,.42,'r');schrift(im,'NINJA',(548,743.5),(456,757),21,.42,'l')
    C,A,(u,v)=streifen();a=np.asarray(im).copy();h,w=A.shape;t=np.dstack([C*255,A*255]).round().astype(np.uint8);r=t[...,3]==0
    # Farbe unter den durchsichtigen Raendern fortsetzen, damit beim Verkleinern kein dunkler Saum entsteht
    from scipy.ndimage import distance_transform_edt as edt
    ix=edt(r,return_distances=False,return_indices=True);t[...,:3]=t[...,:3][tuple(ix)];a[v:v+h,u:u+w]=t
    for n,f in(('silberblau',(169,180,192)),('streifgrau',(128,132,133)),('stroh',(222,190,116)),('heckgrau',(84,80,75))):x,y=FLECK[n];a[y-18:y+18,x-18:x+18]=f+(255,)
    im=Image.fromarray(a);os.makedirs(OUT,exist_ok=True);im.save(OUT+'dekor_ninja.png',optimize=True);return im
def tacho():
    """LCD ohne Werte: Grund, Skala 1-12, Beschriftung, unbeleuchtete Segmente. Seiten wie das Glas 100 x 46 mm"""
    w,h=1024,472;g=np.linspace(0,1,h)[:,None,None];im=Image.fromarray((np.array([206,211,192])*(1.05-.10*g)*np.ones((h,w,1))).clip(0,255).astype(np.uint8));d=ImageDraw.Draw(im);S_=(58,62,60);U=(190,195,177);f=lambda p,q:ImageFont.truetype(p,q)
    def seg(x,y,b,l,t):
        for a0,b0,a1,b1 in((0,0,1,0),(0,.5,1,.5),(0,1,1,1),(0,0,0,.5),(1,0,1,.5),(0,.5,0,1),(1,.5,1,1)):
            X0,Y0,X1,Y1=x+a0*b,y+b0*l,x+a1*b,y+b1*l;e=t*.62;k=t/2;q=[(X0+e*.3,Y0),(X0+e,Y0-k),(X1-e,Y0-k),(X1-e*.3,Y0),(X1-e,Y0+k),(X0+e,Y0+k)] if b0==b1 else [(X0,Y0+e*.3),(X0+k,Y0+e),(X0+k,Y1-e),(X0,Y1-e*.3),(X0-k,Y1-e),(X0-k,Y0+e)];d.polygon([(p-(r-y)*.12+l*.06,r) for p,r in q],fill=U)
    for i in range(12):x=78+i*74;d.rectangle((x+3,118,x+71,132),fill=U);d.text((x+72,150),str(i+1),fill=S_,font=f(FX,30),anchor='mt')
    d.text((560,196),'x1000 r/min',fill=S_,font=f(FX,20));d.line([(548,212),(600,240),(600,440)],fill=S_,width=3);d.line([(600,330),(946,330)],fill=S_,width=3);d.line([(600,236),(990,236)],fill=S_,width=3)
    for i in range(3):seg(226+i*106,196,74,190,26)
    d.text((470,404),'km/h',fill=S_,font=f(FX,30));d.text((112,196),'F',fill=S_,font=f(FX,28));d.text((214,408),'E',fill=S_,font=f(FX,28))
    for i in range(6):q=i/6;d.polygon([(74+q*108,196+q*236),(98+q*108,196+q*236),(98+q*108+15,228+q*236),(74+q*108+15,228+q*236)],fill=U)
    d.text((622,254),'ODO',fill=S_,font=f(FX,24));d.text((622,292),'CLOCK',fill=S_,font=f(FX,24))
    for i in range(6):seg(738+i*36,252,20,28,6)
    for i in range(4):seg(738+i*36+(12 if i>1 else 0),292,20,28,6)
    d.text((960,258),'km',fill=S_,font=f(FX,20));d.text((640,352),'KAWASAKI',fill=S_,font=f(FB,52));im.save(OUT+'tacho_ninja.png',optimize=True);return im
def alles():dekor();tacho();print('Dekor und Tacho geschrieben:',OUT)
if __name__=='__main__':alles()
