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
def dekor_sreihe(name,zahl='51',b='B',fassung='87',farbe=(122,204,224),wort2=None,saat=7):
    """S50 / S51 / Enduro: Atlas 526 x 789 mm (moped_s51_blech.uv_tank/uv_deckel): Tank rechts oben, Seitendeckel in der Mitte, Tank links unten.
    Schrift und Zeichen kommen als Flaechen aus moped_schrift, nur verschoben, gedreht und gleichmaessig vergroessert (nie verzerrt); Lage und Drehung aus den
    entzerrten Fotos (Rest unter 2,5 mm). Blatt 3072 x 4608 px = 5,8 px je mm: aus 30 cm Abstand noch scharf.
    fassung '87': grosse weisse Schrift mit Schlagschatten und hellem Folienrand; '80': kleinere Schrift mit schwarzem Rand und gelber Linie;
    'S50': blau mit schwarzem und weissem Rand; 'E' (Enduro): weiss mit Schatten, ohne Folienrand"""
    import moped_schrift as SC
    from shapely import affinity as af
    from shapely.ops import transform,unary_union
    S=2;N=2048*S;M=N*3//2;k=N/526.;im=Image.new('RGBA',(N,M),(0,0,0,0));d=ImageDraw.Draw(im);W=(243,243,239,255);D=(21,21,23,255);F=(203,208,216,255)
    def male(g,f,u0,v0):
        """Flaeche in Bild-mm (u nach rechts, w nach oben) malen; Loecher bleiben, was schon da ist"""
        for q in(g.geoms if hasattr(g,'geoms') else [g]):
            if q.is_empty or q.geom_type!='Polygon':continue
            x0,y0,x1,y1=q.bounds;ox,oy=int((u0+x0)*k)-3,int((v0-y1)*k)-3;w,h=int((x1-x0)*k)+7,int((y1-y0)*k)+7;m=Image.new('L',(w,h),0);e=ImageDraw.Draw(m);z=lambda c:[((u0+x)*k-ox,(v0-y)*k-oy) for x,y in c.coords]
            e.polygon(z(q.exterior),fill=255)
            for r in q.interiors:e.polygon(z(r),fill=0)
            im.paste(Image.new('RGBA',(w,h),f),(ox,oy),m)
    def setz(g,rot,k_=1.,wa=0.,sh=0.):return af.rotate(transform(lambda u,v:(np.asarray(u)*k_+sh*np.asarray(v),np.asarray(v)*k_*(1-wa+2*wa*np.asarray(u)/207.)),g),rot,origin=(0,0))
    for li in(0,1):
        if fassung=='87':w,s_,f=SC.wort_folie();y,z,rot,sk,wa,sh=(-17.5,723.2,8.0,1.03,0,0) if not li else (199.6,738.2,-7.4,1.03,0,0);L=[(f,F),(s_,D),(w,W)]
        elif fassung=='S50':w=af.scale(unary_union(SC.wort()),1.,.89,origin=(0,0));y,z,rot,sk,wa,sh=(62,778,5.2,.70,0,0) if not li else (206,791,-5.2,.70,0,0);L=[(w.buffer(5.4),W),(w.buffer(2.7),(18,26,70,255)),(w,farbe+(255,))]
        elif fassung=='E':w,s_,f=SC.wort_folie();y,z,rot,sk,wa,sh=(-17.5,723.2,8.0,1.03,0,0) if not li else (199.6,738.2,-7.4,1.03,0,0);L=[(s_,D),(w,W)]
        else:w=unary_union(SC.wort());y,z,rot,sk,wa,sh=(-15,703.5,7.6,.70,0,.10) if not li else (147,725,-7.6,.70,0,.10);L=[(w.buffer(7.2),(226,186,60,255)),(w.buffer(3.6),D),(w,W)]
        u,v=((y+210) if not li else (290-y)),856-z+526*li
        for g,c in L:male(setz(g,rot,sk,wa,sh),c,u,v)
    if b=='S50':q=SC.zeichen_s50();u,v=141.2,903-444.5;L=((q['feld'],D),(q['weiss'],W),(q['farbe'],farbe+(255,)))
    elif wort2:q=SC.zeichen_wort(zahl);u,v=-225.6+365,903-439.3;L=((q['feld'],D),(q['weiss'],farbe+(255,)))
    else:q=SC.zeichen(b,zahl);u,v=-225.6+365,903-439.3;L=((q['feld'],D),(q['weiss'],W),(q['farbe'],farbe+(255,)))
    for g,c in L:male(setz(g,.6 if b!='S50' else -1.2,1. if b!='S50' else 1.06,0,.085),c,u,v)
    if wort2:                                                                   # rotes Wort im schwarzen Balken
        gr=wort2.isupper();f=ImageFont.truetype(BLI,int((11.8 if gr else 10.6)*k*1.38));w_=f.getlength(wort2)/k;b_=81./w_;h=int(20*k);l=Image.new('L',(int(w_*k)+int(8*k),h),0);ImageDraw.Draw(l).text((4*k,15.2*k),wort2,font=f,fill=255,anchor='ls');l=l.resize((int(l.width*b_),h),Image.LANCZOS)
        l=l.rotate(.6,Image.BICUBIC,center=(0,h/2));im.paste(Image.new('RGBA',l.size,(206,44,30,255)),(int((u+8.8+(76*.285)-4*b_+0.)*k),int((v-76.6-15.2)*k)),l)
    # ---- Gebrauch: Folienrand abgestossen, Fehlstellen im Druck, feine Kratzer (nichts davon gleichmaessig)
    a=np.asarray(im).astype(np.float32);r=np.random.default_rng(saat);al=a[...,3]>127;t=ni.distance_transform_edt(al)/k;ra=lambda s_:(lambda g:(g-g.mean())/g.std())(ni.zoom(ni.gaussian_filter(r.standard_normal((M//4,N//4)).astype(np.float32),s_*k/4),4,order=1))
    gross=ra(14.);fein=ra(.45)+.6*ra(1.3);weg=(t<np.clip(.55+.75*gross+.0*fein,0,2.4))&(fein>1.7);loch=(fein+.55*gross>5.0)&(t>.4);a[...,3]=np.where(weg|loch,0,a[...,3])
    hell=a[...,:3].min(2)>170;punkt=hell&(ra(.22)+.35*gross>3.9);a[punkt,:3]=a[punkt,:3]*.35+np.array([70,66,60])*.65;a[...,:3]*=(1-.035*np.clip(ra(5.)+.4*gross,0,3))[...,None]*np.array([1.,.997,.985])
    kr=Image.new('L',(N,M),0);e=ImageDraw.Draw(kr);ys,xs=np.nonzero(al[::16,::16])
    for i in range(70):j=r.integers(len(ys));x0,y0=xs[j]*16.,ys[j]*16.;w_=r.normal(.15,.5);l_=r.exponential(9)*k+2*k;e.line([(x0,y0),(x0+l_*.5*math.cos(w_),y0+l_*.5*math.sin(w_)+r.normal(0,3)),(x0+l_*math.cos(w_),y0+l_*math.sin(w_))],fill=int(60+110*r.random()),width=int(r.choice([1,1,2,2,3])))
    m=(np.asarray(kr)/255.)[...,None]*(np.where(a[...,:3].mean(2)<90,1.,.55))[...,None];a[...,:3]=a[...,:3]*(1-m)+np.where(a[...,:3].mean(2)[...,None]<90,np.array([120.,120,122]),np.array([140.,136,130]))*m
    a=np.asarray(Image.fromarray(np.clip(a,0,255).astype(np.uint8)).resize((3072,4608),Image.LANCZOS)).copy();a[-8:,:,3]=0;a[:,-8:,3]=0;a[:8,:,3]=0
    m=a[...,3]>8;idx=ni.distance_transform_edt(~m,return_distances=False,return_indices=True);a[...,:3]=a[...,:3][tuple(idx)];Image.fromarray(a).save(OUT+name);stub(name)
def dekor(name):
    """leeres Abziehbild-Blatt der Schwalbe: Die KR51/2 traegt ab Werk weder Zierlinie noch Typschrift auf dem Blech
    (Schriftzug = Aluteil am Schild, 'simson' = Druck auf der Bank). Zierlinien gibt es als Design in der Werkstatt."""
    Image.new('RGBA',(256,256),(255,255,255,0)).save(OUT+name);stub(name)
def sreihe():dekor_sreihe('dekor_s51.png');dekor_sreihe('dekor_s50.png','50','S50','S50',(84,150,228),saat=11);dekor_sreihe('dekor_s51e.png','51','E','E',(240,226,158),'ENDURO',saat=19)
# ---------------------------------------------------------------- Tacho: links bis 100, rechts bis 160 km/h
def tacho(name='tacho.png',hell=False):
    """hell = elfenbeinfarbenes Zifferblatt mit schwarzer Teilung (Schwalbe), ohne Schriftzug"""
    S=2;N=1024*S;GR=(226,219,197) if hell else (9,9,10);im=Image.new('RGB',(2*N,N),GR)
    for j,(vm,st) in enumerate(((100,10),(160,20))):
        l=Image.new('RGB',(N,N),GR);d=ImageDraw.Draw(l);c=N/2;R=N/2;W=(24,23,21) if hell else (232,232,222);G=(90,200,140)
        P=lambda r,a:(c+r*R*math.sin(rad_(a)),c-r*R*math.cos(rad_(a)));rad_=math.radians
        d.ellipse([c-.985*R,c-.985*R,c+.985*R,c+.985*R],outline=(70,70,70),width=int(.008*R));A=lambda v:-130+260*v/vm
        for v in range(0,vm+1,2 if vm==100 else 5):
            big=v%st==0;mid=v%(st//2)==0;a=A(v);d.line([P(.94,a),P(.80 if big else .85 if mid else .885,a)],fill=(225,60,30) if v in(50,) and big else W,width=int((.022 if big else .013 if mid else .008)*R))
        f=ImageFont.truetype(BLACK,int(.135*R))
        for v in range(0,vm+1,st):d.text(P(.67,A(v)),str(v),font=f,fill=W,anchor='mm')
        d.text((c,c-.30*R),'km/h',font=ImageFont.truetype(XB,int(.088*R)),fill=W,anchor='mm')
        if not hell:d.text((c,c+.66*R),'ZWEITAKT',font=ImageFont.truetype(BLI,int(.082*R)),fill=(190,190,182),anchor='mm')
        # Zaehlwerk
        b=[c-.27*R,c+.30*R,c+.27*R,c+.46*R];d.rounded_rectangle(b,int(.02*R),fill=(3,3,3),outline=(120,120,115),width=int(.008*R));z='07129'
        for i,q in enumerate(z+'6'):x=c-.27*R+(i+.5)*.09*R;d.rectangle([x-.040*R,c+.318*R,x+.040*R,c+.442*R],fill=(22,22,22) if i<5 else (222,222,212));d.text((x,c+.38*R),q,font=ImageFont.truetype(XB,int(.105*R)),fill=(232,232,222) if i<5 else (190,30,20),anchor='mm')
        d.ellipse([c-.05*R,c-.52*R,c+.05*R,c-.42*R],fill=(20,60,150));im.paste(l,(j*N,0))
    im.resize((2048,1024),Image.LANCZOS).save(OUT+name);stub(name)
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
    kegel();detail();tacho();tacho('tacho_hell.png',True);schild();sreihe();dekor('dekor_schwalbe.png');print(os.listdir(OUT))
