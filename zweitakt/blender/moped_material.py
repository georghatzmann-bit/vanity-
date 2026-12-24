#!/usr/bin/env python3
"""Detail- und Zustandstexturen der Mopeds (alles selbst gerechnet): tex/material.png, 8 Lagen je 1024 x 1024, 2 x 4 Kacheln.
Aufruf: python3 blender/moped_material.py            danach tools/import.sh          (Schau: --bogen=/pfad/x.jpg)
Eine Kachel = 100 mm (0,1 mm je Bildpunkt), nahtlos. Benutzt von shaders/moped_zustand.gdshaderinc (LAGE_*).
 0 Guss      RG Normale  B Rauheit (Flecken 5-20 mm)  A Poren (0 = Loch)
 1 Leder     RG Normale  B Rauheit                    A Narbentiefe (0 = Furche)
 2 Gummi     RG Normale  B Rauheit                    A Alterungsrisse (0 = Riss)
 3 Kratzer   RG Normale  B truebe Flecken             A Kratzer (0 = Kratzer)
 4 Riefen    RG Normale  B Rauheit                    A tiefe Riefen (0 = Riefe), Riefen laufen entlang U
 5 Lack      RG Orangenhaut (2-4 mm)                  B Falten (Leder, laengs V)  A Wischkratzer (0 = Kratzer)
 6 Schmutz   R Staubwolken  G Spritzer (Schwelle)     B Laufspuren (laengs V)     A Rostpunkte (Schwelle)
 7 Abnutzung R Abplatzer 1-4 mm (Schwelle)  G Steinschlag 0,4-1 mm (Schwelle)  B Wasserflecken  A grobes Rauschen 5-30 mm
Schwelle: jeder Fleck traegt seine eigene Hoehe; smoothstep(T, T + w, Wert) zeigt alle Flecken, die hoeher als T liegen, mit scharfem Rand."""
import os,sys,math,shutil,numpy as np
from PIL import Image,ImageDraw
from scipy import ndimage as ni
from scipy.spatial import cKDTree
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/mopeds/tex/';n=1024
r=np.random.default_rng(1951);yy,xx=np.mgrid[0:n,0:n].astype(np.float32)
def bl(a,s):return ni.gaussian_filter(a,s,mode='wrap')
def no(a):a=a-a.mean();return a/(a.std()+1e-9)
def w(s):return no(bl(r.standard_normal((n,n)).astype(np.float32),s))
def band(a,b):return no(w(a)-0*w(1)) if b is None else no(bl(x:=r.standard_normal((n,n)).astype(np.float32),a)/bl(x,a).std()-bl(x,b)/bl(x,b).std()*.55)
def frak(s,k=5,g=.62):return no(sum(w(max(.8,s/2**i))*g**i for i in range(k)))
def rang(a):
    """auf 0..1 gleichverteilen (Schwellen lassen sich dann als Flaechenanteil lesen)"""
    o=np.argsort(a.ravel());q=np.empty(n*n,np.float32);q[o]=np.linspace(0,1,n*n);return q.reshape(n,n)
def normale(h,st):
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*.5*st;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*.5*st;l=np.sqrt(gx*gx+gy*gy+1);return -gx/l*.5+.5,gy/l*.5+.5
def lage(a,b,c,d):return (np.clip(np.stack([a,b,c,d],2),0,1)*255+.5).astype(np.uint8)
def kachel(p):return np.concatenate([p+[a*n,b*n] for a in(-1,0,1) for b in(-1,0,1)])
def flecken(m,r0,r1,zack=.35,pot=1.6):
    """m unregelmaessige Flecken (Radius r0..r1 Punkte): Wert = Schwelle des Flecks, zum Rand steil abfallend"""
    p=r.random((m,2))*n;R=r0+(r1-r0)*r.random(m)**2.2;S=.12+.88*r.random(m)**(1/pot);wx=xx+w(R.mean()*.45)*R.mean()*zack;wy=yy+w(R.mean()*.45)*R.mean()*zack
    t=cKDTree(kachel(p));d,i=t.query(np.stack([wx.ravel(),wy.ravel()],1),k=5,workers=2);i%=m;v=S[i]*np.clip((R[i]-d)/np.maximum(1.2,R[i]*.22)+.5,0,1);return v.max(1).reshape(n,n).astype(np.float32)
def striche(m,laenge,ri,streu,dicke=1,kurve=0.0):
    im=Image.new('F',(n*3,n*3));d=ImageDraw.Draw(im)
    for i in range(m):
        x,y=r.random(2)*n+n;a=r.normal(ri,streu);l=r.exponential(laenge)+8;v=float(.25+.75*r.random()**1.5);k=r.normal(0,kurve);P=[];s=np.linspace(0,l,max(2,int(l/14)));A=a+k*s/100;P=np.stack([x+np.cumsum(np.cos(A))*(s[1] if len(s)>1 else 0),y+np.cumsum(np.sin(A))*(s[1] if len(s)>1 else 0)],1)
        for ox in(-n,0,n):
            for oy in(-n,0,n):d.line([(q[0]+ox,q[1]+oy) for q in P],fill=v,width=dicke)
    return np.asarray(im)[n:2*n,n:2*n].astype(np.float32)
def bauen():
    L=[]
    # 0 Sandguss: koernige Haut 0,3-1 mm, einzelne Poren 0,3-0,8 mm, flache Beulen
    k=band(1.5,4.5)*.62+band(3.0,9)*.55;k=np.where(k>0,k*.8,k*1.15);po=flecken(110,2.0,5.0,.5);h=k*.55+w(16)*.20-bl(po,.8)*3.2;a,b=normale(h,.62)
    L.append(lage(a,b,.5+.11*w(70)+.09*w(28)+.05*w(4),1-bl(np.clip(po*1.6,0,1),.6)*.95-.16*np.clip(-k,0,2)))
    # 1 Kunstleder: Narben 0,6-1,1 mm, dazwischen schmale Furchen, vereinzelt laengere Knicklinien
    m=15500;p=r.random((m,2))*n
    for _ in range(3):                                       # Punkte gleichmaessiger verteilen
        d,i=cKDTree(kachel(p)).query(p,k=4);q=kachel(p)[i[:,1:]];v=(p[:,None]-q)/np.maximum(d[:,1:,None],.5);p=(p+(v*np.clip(7.5-d[:,1:,None],0,4)*.35).sum(1))%n
    wx=xx+w(7)*1.6;wy=yy+w(7)*1.6;d,_=cKDTree(kachel(p)).query(np.stack([wx.ravel(),wy.ravel()],1),k=2,workers=2);e=(d[:,1]-d[:,0]).reshape(n,n);g=1-np.exp(-(e/2.4)**2);kn=np.exp(-((np.abs(band(34,90)+.25*w(9)))/.10)**2)*np.clip(w(60)*.8,0,1)
    h=bl(g,.9)*2.6+w(2.2)*.10+w(22)*.35-bl(kn,1.2)*1.6;a,b=normale(h,.70);L.append(lage(a,b,.5+.10*w(80)+.06*w(20)+.10*(1-g),.25+.75*np.clip(g-.5*kn,0,1)))
    # 2 Gummi: feine Haut, Alterungsrisse quer
    f=no(ni.gaussian_filter(r.standard_normal((n,n)),(6.5,30),mode='wrap'));gy,gx=np.gradient(f);ri=np.exp(-(f/np.maximum(np.hypot(gx,gy),.02)/.85)**2)*np.clip(w(34)*1.0+.05,0,1)*np.clip(w(9)*.8+.75,0,1);h=band(1.4,5)*.40+w(7)*.35-bl(ri,.7)*2.2;a,b=normale(h,.42);L.append(lage(a,b,.5+.12*w(75)+.07*w(12)+.04*w(3),1-bl(ri,.6)))
    # 3 Kratzer: Haarkratzer in alle Richtungen, Vorzugsrichtung schraeg; truebe Flecken auf rund 15 % der Flaeche
    s=np.maximum(striche(900,95,.35,.6,1,.12),striche(500,60,1.2,2.2,1,.35)*.8);tr=np.clip((rang(frak(60,4))-.80)/.12,0,1);a,b=normale(-bl(s,.7)*1.4,1.0);L.append(lage(a,b,.18+.72*tr+.05*w(10)+.10*bl(s,1.0),1-np.clip(bl(s,.55)*1.35,0,1)))
    # 4 Riefen entlang U: Drehspuren 0,2 mm, ungleich tief, laufen leicht aus
    ln=lambda s,l:no(ni.gaussian_filter(r.standard_normal((n,n)),(s,l),mode='wrap'));z=ln(.75,140)*.75+ln(1.8,220)*.55;t=np.clip(ln(1.1,90)-1.7,0,2);h=z*.42-t*.9;a,b=normale(h,.55);L.append(lage(a,b,.5+.10*ln(9,200)+.08*w(60)+.06*z,1-np.clip(t*.75,0,1)))
    # 5 Orangenhaut + Falten (laengs V, fuer Leder) + Wischkratzer
    h=band(6.5,20)*.8+band(11,30)*.6;a,b=normale(no(h)*3.4,.62);f=no(ni.gaussian_filter(r.standard_normal((n,n)),(85,10),mode='wrap')-ni.gaussian_filter(r.standard_normal((n,n)),(85,26),mode='wrap')*.4);f=np.clip(f*.8,-2,2.4);fl=.5+.2*bl(np.sign(f)*np.abs(f)**1.35,2);wi=np.maximum(striche(420,170,.2,.30,1,.25),striche(260,120,1.45,.5,1,.45)*.7);L.append(lage(a,b,fl,1-np.clip(bl(wi,.6)*1.2,0,1)))
    # 6 Schmutz
    st=rang(frak(110,7,.60)+.35*no(np.clip(band(2,7),-1.5,1.5)));sp=np.maximum(flecken(170,6,26,.55,.30),np.maximum(flecken(1100,2.5,9,.5,.32),flecken(5200,1.1,3.2,.4,.34)))
    q=ni.gaussian_filter(r.standard_normal((n,n)),(150,3.2),mode='wrap');q=no(q)+.6*no(ni.gaussian_filter(r.standard_normal((n,n)),(230,11),mode='wrap'))+.25*w(3);lf=rang(q)
    ro=np.maximum(flecken(520,3,13,.7,.40),flecken(3800,1.2,4.2,.6,.36));L.append(lage(st,sp,lf,ro))
    # 7 Abnutzung
    ab=np.maximum(flecken(420,6,20,.8,.42),flecken(1300,3,9,.8,.36));fe=flecken(2600,2.0,5.2,.45,.25)
    p=r.random((520,2))*n;R=5+26*r.random(520)**2.2;S=.3+.7*r.random(520);d,i=cKDTree(kachel(p)).query(np.stack([(xx+w(12)*2.5).ravel(),(yy+w(12)*2.5).ravel()],1),k=4,workers=2);i%=520;u=d/R[i];wa=(S[i]*(np.exp(-((u-.93)/.075)**2)+.30*(u<.93)*(.5+.5*u**3))).max(1).reshape(n,n);L.append(lage(ab,fe,wa,rang(frak(75,4,.55))))
    return L
def importdatei(ziel):
    if os.path.exists(ziel+'.import') and '2d_array_texture' in open(ziel+'.import').read():return
    open(ziel+'.import','w').write('[remap]\n\nimporter="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="res://assets/models/mopeds/tex/'+os.path.basename(ziel)+'"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=1\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal=2\nslices/vertical=4\n')
if __name__=='__main__':
    L=bauen();im=np.concatenate([np.concatenate(L[i:i+2],1) for i in range(0,8,2)],0);importdatei(OUT+'material.png');Image.fromarray(im).save('/tmp/material_neu.png');shutil.move('/tmp/material_neu.png',OUT+'material.png');print('material.png',im.shape,os.path.getsize(OUT+'material.png')//1024,'KB')
    print('Neigung RMS (Grad):',[round(math.degrees(float(np.sqrt((((l[...,:2]/255.-.5)*2)**2).sum(2).mean()))),1) for l in L[:6]])
    for a in sys.argv[1:]:
        if a.startswith('--bogen='):
            z=[]
            for l in L:
                m=l[:512,:512];nx,ny=(m[...,0]/255.-.5)*2,(m[...,1]/255.-.5)*2;li=np.clip(.5+nx*.9+ny*.9,0,1)*255;z.append(np.concatenate([li if len(z)<6 else m[...,0].astype(float),m[...,1].astype(float) if len(z)>=6 else m[...,2].astype(float),m[...,2].astype(float) if len(z)>=6 else m[...,3].astype(float),m[...,3].astype(float)][:4 if len(z)>=6 else 3]+([np.zeros((512,512))] if len(z)<6 else []),1))
            Image.fromarray(np.concatenate(z,0).clip(0,255).astype(np.uint8)).resize((1200,2400),Image.LANCZOS).save(a[8:],quality=88)
