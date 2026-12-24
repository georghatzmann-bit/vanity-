#!/usr/bin/env python3
"""Texturen der Mopeds (alles selbst erzeugt): Abziehbild-Atlas, Tacho, Kennzeichen, Detail-Normalen. Aufruf: python3 blender/moped_tex.py"""
import os,math,numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from scipy import ndimage as ni
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=ROOT+'/game/assets/models/mopeds/tex/';os.makedirs(OUT,exist_ok=True)
FI='/usr/share/fonts/opentype/inter/';BLACK=FI+'InterDisplay-Black.otf';BLI=FI+'InterDisplay-BlackItalic.otf';XB=FI+'Inter-ExtraBold.otf';SB=FI+'Inter-SemiBold.otf'
def stub(name,kind='farbe',slices=None):
    """Importvorgabe neben die Datei legen (Mipmaps, BC7), falls noch keine da ist"""
    p=OUT+name+'.import'
    if os.path.exists(p):return
    if slices:body=f'importer="2d_array_texture"\ntype="CompressedTexture2DArray"\n\n[deps]\n\nsource_file="res://assets/models/mopeds/tex/{name}"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/channel_pack=1\nmipmaps/generate=true\nmipmaps/limit=-1\nslices/horizontal={slices[0]}\nslices/vertical={slices[1]}\n'
    else:body=f'importer="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/models/mopeds/tex/{name}"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/normal_map=2\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\nroughness/mode=0\nprocess/fix_alpha_border=true\ndetect_3d/compress_to=0\n'
    open(p,'w').write('[remap]\n\n'+body)
# ---------------------------------------------------------------- Abziehbilder: 526 x 526 mm; oben Tank (z 856..593), unten Seitendeckel (z 640..377)
def dekor(name,stil='s51',tank='S51',deckel='S51',zeile='4-GANG · 50 ccm'):
    """stil 's51' = Tank/Seitendeckel der S-Reihe (auch S50 und Enduro: nur Texte tauschen); andere Formen: eigener Zweig mit eigener Lage"""
    S=2;N=2048*S;k=N/526.;im=Image.new('RGBA',(N,N),(255,255,255,0));W=(238,238,232,255);D=(12,12,13,255)
    def layer():return Image.new('RGBA',(N,N),(0,0,0,0))
    def comp(l):nonlocal im;im=Image.alpha_composite(im,l)
    def text(t,font,h,x,y,rot,fill,edge=None,ew=0,streifen=None,sp=0):
        """Text mittig um (x,y) mm im Bildraum (v nach unten)"""
        f=ImageFont.truetype(font,int(h*k*1.38));l=layer();d=ImageDraw.Draw(l);w=sum(f.getlength(c) for c in t)+sp*k*(len(t)-1);cx=x*k-w/2;cy=y*k
        for c in t:
            d.text((cx,cy),c,font=f,fill=fill,anchor='lm',stroke_width=int(ew*k) if edge else 0,stroke_fill=edge);cx+=f.getlength(c)+sp*k
        if streifen:   # Geschwindigkeitslinien herausschneiden
            a=np.asarray(l).copy();yy=np.arange(N)/k-y
            for y0,hh in streifen:m=(yy>y0)&(yy<y0+hh);a[m,:,3]=0
            l=Image.fromarray(a)
        comp(l.rotate(rot,Image.BICUBIC,center=(x*k,y*k)))
    if stil=='s51':
        T=lambda y,z:((y+210),(856-z))
        # Zierlinie folgt der Sicke des Tanks
        import moped_s51 as m;from moped_kit import inset,ccw
        q=inset(ccw(np.array(m.PANEL)),7.5);P=np.stack([(q[:,0]+210)*k,(856-q[:,1])*k],1);l=layer();d=ImageDraw.Draw(l);d.line([tuple(p) for p in np.concatenate([P,P[:2]])],fill=W,width=int(2.0*k),joint='curve')
        q=inset(ccw(np.array(m.PANEL)),11.2);P=np.stack([(q[:,0]+210)*k,(856-q[:,1])*k],1);d.line([tuple(p) for p in np.concatenate([P,P[:2]])],fill=W,width=int(.7*k),joint='curve');comp(l)
        x,y=T(76,752);text(tank,BLI,52,x,y,7.4,W,D,1.5,[(4.5,2.0),(10.6,2.0),(16.7,2.0)],sp=-1.5);x,y=T(-58,711);text('ZWEITAKT',BLI,15.5,x,y,7.4,W,D,.8,None,.6)
        # Seitendeckel: Motorkennung + rundes Kolbenzeichen
        C=lambda y,z:((y+365),263+(640-z));x,y=C(-162,476);text(deckel,BLI,38,x,y,0,W,D,1.3,[(3.4,1.5),(8.0,1.5),(12.6,1.5)],sp=-1);x,y=C(-168,440);text(zeile,XB,8.0,x,y,0,W,None,0,None,.4)
        l=layer();d=ImageDraw.Draw(l);x,y=C(-280,512);R=26
        def el(r,f,w=0):b=[(x-r)*k,(y-r)*k,(x+r)*k,(y+r)*k];d.ellipse(b,fill=f if not w else None,outline=f if w else None,width=int(w*k) if w else 0)
        el(R,D);el(R-1.6,W,1.5);px=lambda u,v:((x+u)*k,(y+v)*k)
        d.rounded_rectangle([*px(-11,-15),*px(11,4)],int(2.4*k),fill=W)
        for v in(-10.6,-6.8):d.rectangle([*px(-11,v),*px(11,v+1.5)],fill=D)
        d.ellipse([*px(-3.2,-3.4),*px(3.2,3.0)],fill=D);d.polygon([px(-3,3),px(3,3),px(4.6,18),px(-4.6,18)],fill=W);d.ellipse([*px(-6.4,11.6),*px(6.4,24.4-3.4)],fill=W);d.ellipse([*px(-3,13.4),*px(3,19.4)],fill=D);comp(l)
    if stil=='schwalbe':                                                        # Atlas 1300 mm: rechte Seite oben, linke unten (moped_schwalbe.uv_seite)
        import moped_schwalbe as m;from moped_kit import inset,ccw
        k=N/1300.;pan=ccw(np.array(m.PAN));l=layer();d=ImageDraw.Draw(l)
        for b,e in((13.5,2.6),(18.6,1.2)):
            q=inset(pan,b);q=q[q[:,1]>322]
            q=np.roll(q,-int(np.argmax(np.linalg.norm(np.diff(np.concatenate([q,q[:1]]),axis=0),axis=1)))-1,0)      # offene Linie: Luecke unten
            for T in(lambda y,z:((y+960)*k,(935-z)*k),lambda y,z:((340-y)*k,N/2+(935-z)*k)):d.line([T(*p) for p in q],fill=W,width=max(1,int(e*k)),joint='curve')
        comp(l)
        for x,y in((-566+960,935-404),(340+566,650+935-404)):text(tank,BLI,19,x,y,0,W,None,0,[(1.6,1.2),(4.6,1.2)],sp=-.3)
    # ---- S50 und Enduro: Atlas 526 x 789 mm = Tank rechts, Seitendeckel, Tank links (eigene Zeile, damit die Schrift auch links mit der Tanklinie laeuft); UV: moped_s50.uv_tank/uv_deckel
    if stil in('s50','s51e'):
        C=lambda y,z:((y+365),263+(640-z));px_=lambda q:[(u*k,v*k) for u,v in q];BL=(112,178,232,255);teil=[]
        def kontur(t,font,h,x,y,rot,fuell,lagen,sp=0):
            """Schrift mit mehreren Umrissen: lagen = [(Farbe, Breite mm)] von aussen nach innen"""
            for f_,b in lagen:text(t,font,h,x,y,rot,f_,f_,b,None,sp)
            text(t,font,h,x,y,rot,fuell,None,0,None,sp)
        for sg in(1,-1):
            im=Image.new('RGBA',(N,N),(255,255,255,0));T=lambda y,z:((y+210) if sg>0 else (290-y),(856-z))
            if stil=='s50':                                                    # siebziger Jahre: blaue Blockschrift mit doppeltem Rand, Raute, Aufkleber "S50 B"
                x,y=T(112,712);kontur(tank,BLACK,33,x,y,7.6*sg,BL,[(W,3.9),(D,1.6)],1.2);l=layer();d=ImageDraw.Draw(l);x,y=T(214,772)
                for r_,f_ in((17,D),(15.4,W),(13.6,D)):d.polygon(px_([(x,y-r_),(x+r_,y),(x,y+r_),(x-r_,y)]),fill=f_)
                comp(l);text('ZWT',BLACK,7.2,x,y,0,W)
                if sg>0:x,y=C(-222,447);kontur('B',BLI,44,x,y,0,BL,[(W,3.2),(D,1.7)]);x,y=C(-191,462);kontur(deckel,BLI,15,x,y,0,W,[(D,1.5)],-.2)
            else:                                                              # achtziger Jahre: Streifenpaket und grosse Schraegschrift
                l=layer();d=ImageDraw.Draw(l);n=7.4*math.pi/180;g=lambda y,z:T(76+(y-76)*math.cos(n)-(z-742)*math.sin(n),742+(y-76)*math.sin(n)+(z-742)*math.cos(n))
                for z0,hh,f_ in((722,7.5,D),(711.5,5.5,W),(703,3.6,D),(696.8,2.2,W)):d.polygon(px_([g(-300,z0),g(300,z0),g(300,z0-hh),g(-300,z0-hh)]),fill=f_)
                comp(l);x,y=T(66,752);kontur(tank,BLI,36,x,y,7.4*sg,W,[(D,1.9)],.2)
                if sg>0:
                    l=layer();d=ImageDraw.Draw(l);x,y=C(-200,512);d.polygon(px_([(x-46,y-9),(x+52,y-9),(x+47,y+9),(x-51,y+9)]),fill=D);d.polygon(px_([(x-44.4,y-7.6),(x+50.2,y-7.6),(x+45.8,y+7.6),(x-48.8,y+7.6)]),outline=W,width=int(.7*k));comp(l)
                    text('ENDURO',BLI,12.6,x,y,0,W,None,0,None,1.5);x,y=C(-200,477);kontur(deckel,BLI,42,x,y,0,W,[(D,1.6)],-.6);x,y=C(-203,448);text(zeile,XB,6.4,x,y,0,W,None,0,None,.3)
            a=np.asarray(im).copy();a[int(262*k):int(264*k)]=0;teil.append(Image.fromarray(a))
        im=Image.new('RGBA',(N,N*3//2),(255,255,255,0));im.paste(teil[0],(0,0));im.paste(teil[1].crop((0,0,N,N//2)),(0,N))
    a=np.asarray(im.resize((2048,2048*im.height//N),Image.LANCZOS)).copy();a[-8:,2040:]=0;a[-6:,:,3]=0;a[:,-6:,3]=0
    # Farbsaum: Farbe unter durchsichtige Punkte ziehen
    m=a[...,3]>8;idx=ni.distance_transform_edt(~m,return_distances=False,return_indices=True);a[...,:3]=a[...,:3][tuple(idx)];Image.fromarray(a).save(OUT+name);stub(name)
# ---------------------------------------------------------------- Tacho: links bis 100, rechts bis 160 km/h
def tacho():
    S=2;N=1024*S;im=Image.new('RGB',(2*N,N),(9,9,10))
    for j,(vm,st) in enumerate(((100,10),(160,20))):
        l=Image.new('RGB',(N,N),(9,9,10));d=ImageDraw.Draw(l);c=N/2;R=N/2;W=(232,232,222);G=(90,200,140)
        P=lambda r,a:(c+r*R*math.sin(rad_(a)),c-r*R*math.cos(rad_(a)));rad_=math.radians
        d.ellipse([c-.985*R,c-.985*R,c+.985*R,c+.985*R],outline=(70,70,70),width=int(.008*R));A=lambda v:-130+260*v/vm
        for v in range(0,vm+1,2 if vm==100 else 5):
            big=v%st==0;mid=v%(st//2)==0;a=A(v);d.line([P(.94,a),P(.80 if big else .85 if mid else .885,a)],fill=(225,60,30) if v in(50,) and big else W,width=int((.022 if big else .013 if mid else .008)*R))
        f=ImageFont.truetype(BLACK,int(.135*R))
        for v in range(0,vm+1,st):d.text(P(.67,A(v)),str(v),font=f,fill=W,anchor='mm')
        d.text((c,c-.30*R),'km/h',font=ImageFont.truetype(XB,int(.088*R)),fill=W,anchor='mm');d.text((c,c+.66*R),'ZWEITAKT',font=ImageFont.truetype(BLI,int(.082*R)),fill=(190,190,182),anchor='mm')
        # Zaehlwerk
        b=[c-.27*R,c+.30*R,c+.27*R,c+.46*R];d.rounded_rectangle(b,int(.02*R),fill=(3,3,3),outline=(120,120,115),width=int(.008*R));z='07129'
        for i,q in enumerate(z+'6'):x=c-.27*R+(i+.5)*.09*R;d.rectangle([x-.040*R,c+.318*R,x+.040*R,c+.442*R],fill=(22,22,22) if i<5 else (222,222,212));d.text((x,c+.38*R),q,font=ImageFont.truetype(XB,int(.105*R)),fill=W if i<5 else (190,30,20),anchor='mm')
        d.ellipse([c-.05*R,c-.52*R,c+.05*R,c-.42*R],fill=(20,60,150));im.paste(l,(j*N,0))
    im.resize((2048,1024),Image.LANCZOS).save(OUT+'tacho.png');stub('tacho.png')
def schild():
    S=2;N=512*S;im=Image.new('RGB',(N,N),(226,226,220));d=ImageDraw.Draw(im);B=(14,14,16);d.rounded_rectangle([N*.025,N*.025,N*.975,N*.975],int(N*.055),outline=B,width=int(N*.018))
    def fit(t,y,w,h):
        f=ImageFont.truetype(FI+'InterDisplay-ExtraBold.otf',400);b=f.getbbox(t);l=Image.new('L',(b[2]-b[0],b[3]-b[1]));ImageDraw.Draw(l).text((-b[0],-b[1]),t,font=f,fill=255);l=l.resize((int(w*N),int(h*N)),Image.LANCZOS);im.paste(B,(int(N*(1-w)/2),int(y*N)),l)
    fit('071',.155,.76,.30);fit('ZWT',.50,.80,.30);d.text((N/2,N*.875),'MOPED  2026',font=ImageFont.truetype(XB,int(N*.048)),fill=B,anchor='mm');im.resize((512,512),Image.LANCZOS).save(OUT+'schild.png');stub('schild.png')
# ---------------------------------------------------------------- Detail: RG = Normale, B = Rauheitsabweichung, A = Hoehe/Fuge. 4 Lagen: Guss, Leder, Gummi, Kratzer/Buerste
def blur(a,s):return ni.gaussian_filter(a,s,mode='wrap')
def norm01(a):a=a-a.mean();return a/(a.std()+1e-9)
def pack(h,st,rough,cav):
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*st;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*st;l=np.sqrt(gx*gx+gy*gy+1);return (np.clip(np.stack([-gx/l*.5+.5,gy/l*.5+.5,rough,cav],2),0,1)*255+.5).astype(np.uint8)
def detail():
    n=512;r=np.random.default_rng(51);w=lambda s:norm01(blur(r.standard_normal((n,n)),s));L=[]
    # Guss: feine Koernung, einzelne Poren
    h=w(1.3)*.55+w(2.6)*.5+w(7)*.35;po=np.clip(w(1.6)-2.4,0,1.5);h=h-po*1.6;L.append(pack(h,.16,.5+.10*w(9)+.06*w(2),1-np.clip(po,0,1)))
    # Leder: Zellen
    m=620;p=r.random((m,2))*n;yy,xx=np.mgrid[0:n,0:n];from scipy.spatial import cKDTree
    q=np.concatenate([p+[a*n,b*n] for a in(-1,0,1) for b in(-1,0,1)]);t=cKDTree(q);wx=xx+w(9)*2.5;wy=yy+w(9)*2.5;ds,_=t.query(np.stack([wy.ravel(),wx.ravel()],1),k=2);e=(ds[:,1]-ds[:,0]).reshape(n,n);g=1-np.exp(-(e/3.2)**2);h=blur(g,.8)*3+w(2)*.12+w(14)*.3;L.append(pack(h,.42,.5+.12*(1-g)+.05*w(12),.45+.55*g))
    # Gummi: feines Rauschen + Wolken
    h=w(1.0)*.5+w(3.5)*.4;L.append(pack(h,.10,.5+.09*w(16)+.05*w(3),1+0*h))
    # Kratzer: feine Wischspuren + Fingerflecken
    im=Image.new('F',(n*3,n*3));d=ImageDraw.Draw(im)
    for i in range(520):
        x,y=r.random(2)*n+n;a=r.normal(.3,.55) if i%3 else r.random()*6.28;l=r.exponential(34)+6;v=r.random()*.9
        for ox in(-n,0,n):
            for oy in(-n,0,n):d.line([(x+ox,y+oy),(x+ox+l*math.cos(a),y+oy+l*math.sin(a))],fill=v,width=1)
    s=np.asarray(im)[n:2*n,n:2*n];h=-blur(s,.6);fl=np.clip(w(26)*.5+w(9)*.2,-1,1);L.append(pack(h,.5,.5+.17*fl+.25*blur(s,.7),1-blur(s,.8)))
    im=np.concatenate([np.concatenate(L[:2],1),np.concatenate(L[2:],1)],0);Image.fromarray(im).save(OUT+'detail.png');stub('detail.png',slices=(2,2))
def kegel():
    """Lichtkegel des Scheinwerfers (Abblendlicht mit weicher Hell-Dunkel-Grenze)"""
    n=256;y,x=np.mgrid[0:n,0:n]/(n-1)*2-1;r=np.sqrt(x*x+y*y);cut=1/(1+np.exp(-(y+.10+.10*np.clip(-x,0,1)-.0)*16));I=np.exp(-(x/.62)**2*1.3)*np.exp(-((y-.10)/.42)**2)*1.0+.35*np.exp(-(r/.75)**2);st=1+.10*np.sin(x*60)*np.exp(-r);I=I*(cut*.92+.08)*st*(1-np.clip((r-.8)/.19,0,1))
    v=np.clip(I/I.max(),0,1)**.9;Image.fromarray((np.stack([v,v*.97,v*.90],2)*255).astype(np.uint8)).save(OUT+'kegel.png');stub('kegel.png')
if __name__=='__main__':
    kegel();detail();tacho();schild();dekor('dekor_s51.png');dekor('dekor_s50.png','s50','SIMSON','S50');dekor('dekor_s51e.png','s51e',tank='ENDURO',zeile='4-GANG · 50 ccm');dekor('dekor_schwalbe.png','schwalbe','KR51/2');print(os.listdir(OUT))
