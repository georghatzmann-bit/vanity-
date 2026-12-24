#!/usr/bin/env python3
"""Abziehbilder des SR50 (selbst gezeichnet): game/assets/models/mopeds/tex/dekor_sr50.png. Aufruf: python3 blender/moped_sr50_tex.py
Atlas 1300 x 1300 mm, Lage wie moped_sr50.uv_seite / uv_schild: links rechte und linke Seite, rechts Beinschild (oben Vorderseite)"""
from moped_tex import *
def dekor_sr50(name='dekor_sr50.png'):
    N=4096;k=N/1300.;im=Image.new('RGBA',(N,N),(255,255,255,0));W=(238,238,232,255);d=ImageDraw.Draw(im)
    def text(t,font,h,x,y,sp=0.):
        """mittig um (x,y) mm, liefert linke und rechte Kante"""
        f=ImageFont.truetype(font,int(h*k*1.38));w=sum(f.getlength(c) for c in t)+sp*k*(len(t)-1);cx=x*k-w/2;x0=cx
        for c in t:d.text((cx,y*k),c,font=f,fill=W,anchor='ls');cx+=f.getlength(c)+sp*k
        return x0/k,cx/k
    poly=lambda q,f=W:d.polygon([(u*k,v*k) for u,v in q],fill=f)
    for u,v in((520-190,905-393),(250+190,650+905-393)):                         # Seitenbleche: Wortzug und drei Rauten in der Sicke
        a,b=text('s\u0131mson',BLACK,25,u-9,v,-.2);x=b+10.5;r=8.2;m=v-9.6
        for i,(du,dv) in enumerate(((0,-9.1),(0,9.1),(9.1,0))):poly([(x+du,m+dv-r),(x+du+r,m+dv),(x+du,m+dv+r),(x+du-r,m+dv)]);i==2 and poly([(x+du,m+dv-r+1.6),(x+du+r-1.6,m+dv),(x+du,m+dv+r-1.6),(x+du-r+1.6,m+dv)],(0,0,0,0))
    # Beinschild links vorn: Typ und zwei eigene Schwingen
    u=1035+188;v=905-618;a,b=text('SR50',BLI,21,u,v,1.0);m=v+12;n=.30
    for i,(l,h) in enumerate(((70,6.6),(57,6.6),(43,6.6))):y=m+i*9.2;x=a+3+i*5.;poly([(x,y),(x+l,y-l*.10),(x+l-h*.55,y-l*.10+h),(x-h*.55,y+h)])
    a=np.asarray(im.resize((2048,2048),Image.LANCZOS)).copy();a[-6:,:,3]=0;a[:,-6:,3]=0;q=a[...,3]>8;idx=ni.distance_transform_edt(~q,return_distances=False,return_indices=True);a[...,:3]=a[...,:3][tuple(idx)];Image.fromarray(a).save(OUT+name,optimize=True);stub(name)
if __name__=='__main__':dekor_sr50()
