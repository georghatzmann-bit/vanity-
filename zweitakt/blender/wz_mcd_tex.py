"""McDonald's innen: TEXTUREN. Alles selbst gerechnet; einzige Quelle: Eichenfurnier Poly Haven oak_veneer_01 (CC0), Ordner per ZT_MCD_QUELLE.
python3 blender/wz_mcd_tex.py [boden|eiche|lagen|bilder]     schreibt game/assets/models/mcd/*.jpg|webp (nie an Ort und Stelle, immer .neu und umbenennen)
boden   Fischgraet-Fliesen 0,165 x 0,99 m, 45 Grad zu den Waenden, Kachel 2,8 m       eiche  Furnier, Kachel 1,83 m, Maserung = v
lagen   8 Lagen je 1024 (4 x 2) als Texture2DArray, Reihenfolge LAGEN                 bilder eigene Bilder: Streifenbilder, Preistafeln, Schilder (Atlas, Lage in wz_mcd_bilder.json)
*_nr = Normale xy, Rauheit in b"""
import os,sys,json,math
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=R+'/game/assets/models/mcd'
Q=os.environ.get('ZT_MCD_QUELLE','/tmp/claude-0/s/774785565310/scratchpad/werk/mcd_innen/quellen_raum')
# Name -> (Kachel in m x, y)
LAGEN=[('glatt',(1.,1.)),('creme',(1.2,1.2)),('dunkel',(1.2,1.2)),('riemchen',(.96,1.0)),('raster',(1.25,1.25)),('strich',(.64,.64)),('matte',(.32,.32)),('schicht',(.5,.5))]
def lin(h):h=h.lstrip('#');return np.array([int(h[i:i+2],16)/255 for i in(0,2,4)],np.float32)
def sichern(a,name,q=93):
    os.makedirs(OUT,exist_ok=True);im=a if isinstance(a,Image.Image) else Image.fromarray((np.clip(a,0,1)*255+.5).astype(np.uint8));p=f'{OUT}/{name}'
    im.save(p+'.neu',format='JPEG' if name.endswith('jpg') else 'WEBP' if name.endswith('webp') else 'PNG',quality=q,**({'subsampling':0} if name.endswith('jpg') else {'method':4} if name.endswith('webp') else {}));os.replace(p+'.neu',p);print(name,im.size,os.path.getsize(p)//1024,'KB')
def nr(h,m,rauh):
    """Hoehe (m) mit Pixelbreite m -> Normale xy + Rauheit"""
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))/(2*m);gy=(np.roll(h,-1,0)-np.roll(h,1,0))/(2*m);n=np.sqrt(gx*gx+gy*gy+1)
    return np.stack([.5-.5*gx/n,.5+.5*gy/n,np.broadcast_to(rauh,h.shape)],-1)       # Bild nach unten = -v, Gruen = +v
def rausch(n,k,seed,okt=4,per=.5):
    r=np.random.default_rng(seed);a=np.zeros((n,n),np.float32);s=0;w=1.
    for o in range(okt):
        g=k*2**o
        if g>n:break
        q=Image.fromarray(r.random((g,g)).astype(np.float32));q=np.asarray(q);q=np.pad(q,2,mode='wrap');b=Image.fromarray(q).resize((n*(g+4)//g,)*2,Image.BICUBIC);e=2*n//g;a+=w*np.asarray(b)[e:e+n,e:e+n];s+=w;w*=per
    return a/s
_e=None
def eichenbild():
    global _e
    if _e is None:_e=np.asarray(Image.open(Q+'/oak_veneer_01_diff.jpg').convert('RGB'),np.float32)/255
    return _e
def probe(im,u,v):
    """bilinear, gekachelt; u,v in Bildpunkten"""
    h,w=im.shape[:2];x=np.floor(u).astype(int);y=np.floor(v).astype(int);a=(u-x)[...,None];b=(v-y)[...,None];x0,x1=x%w,(x+1)%w;y0,y1=y%h,(y+1)%h
    return (im[y0,x0]*(1-a)+im[y0,x1]*a)*(1-b)+(im[y1,x0]*(1-a)+im[y1,x1]*a)*b
def boden():
    n=2048;K=2.8;m=K/n;w=.7*math.sqrt(2)/6;L=6*w                # w = 0,165
    x,y=np.meshgrid((np.arange(n)+.5)*m,(np.arange(n)+.5)*m);u=(x+y)/math.sqrt(2);v=(y-x)/math.sqrt(2)+20*L
    r=np.floor(v/w).astype(int);c=np.floor(u/w).astype(int);d=(c-r)%12;q=(c-r)//12;H=d<6;fu=u/w-c;fv=v/w-r
    lang=np.where(H,(d+fu)*w,(11-d+fv)*w);quer=np.where(H,fv,fu)*w;idx=np.where(H,(r%12)*2+(q%2),24+(c%12)*2+(((c-r)-6)//12%2)).astype(int)
    rg=np.random.default_rng(5);ox=rg.random(48)*2048;oy=rg.random(48)*2048;sp=rg.choice([-1,1],48);hell=rg.normal(0,1,48);ton=rg.normal(0,1,48)
    E=eichenbild();px=2048/1.83*1.12;p=probe(E,quer*px*sp[idx]+ox[idx],lang*px+oy[idx]);mitte=E.mean((0,1));g=(p/mitte).mean(-1)
    fein=(probe(np.asarray(Image.fromarray((E.mean(-1)*255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(9)),np.float32)[...,None]/255,quer*px*sp[idx]+ox[idx],lang*px+oy[idx])[...,0])/E.mean()
    g=1+(g-fein)*.62+(fein-1)*.75
    basis=lin('#c0b094')**2.2;f=basis*(np.clip(g,.4,1.6)[...,None]**1.35);f*=(1+.075*np.clip(hell[idx],-1.8,1.8))[...,None];t=np.clip(ton[idx],-1.6,1.6)[...,None];f*=1+t*np.array([.018,.0,-.035])
    k=np.minimum(np.minimum(quer,w-quer),np.minimum(lang,L-lang));fuge=np.clip((k-.0017)/m+.5,0,1)
    f*=(.90+.10*np.clip((k-.0017)/.006,0,1))[...,None];f=f*fuge[...,None]+(lin('#3a342c')**2.2)*(1-fuge[...,None]);f*=(1+.05*(rausch(n,6,3)-.5))[...,None]
    h=-.0016*(1-np.clip((k-.0012)/.0022,0,1))+ .00016*(g-1);ra=.47+.10*(rausch(n,10,8)-.5)-.07*(g-1);ra=ra*fuge+.92*(1-fuge)
    sichern(np.clip(f,0,1)**(1/2.2),'mcd_boden.jpg',92);sichern(nr(h,m,np.clip(ra,.2,1)),'mcd_boden_nr.webp',90)
def eiche():
    E=eichenbild();mitte=E.mean((0,1));f=(E/mitte);g=f.mean(-1,keepdims=True);f=(g*.75+f*.25)**.86*lin('#b99b78')         # Ton wie auf den Fotos, Maserung etwas ruhiger
    sichern(f,'mcd_eiche.jpg',91);N=np.asarray(Image.open(Q+'/oak_veneer_01_nor_gl.jpg').convert('RGB'),np.float32)/255;ro=np.asarray(Image.open(Q+'/oak_veneer_01_rough.jpg').convert('L'),np.float32)/255
    N=N.copy();N[...,:2]=.5+(N[...,:2]-.5)*1.6;N[...,2]=.52+(ro-ro.mean())*.45;sichern(N,'mcd_eiche_nr.webp',86)
def fliesen(n,K,b,h,fuge,farben,ffarbe,seed,kissen,welle,streu,rauh,rand=.0022,versatz=.5,schief=.006):
    m=K[0]/n;my=K[1]/n;x,y=np.meshgrid((np.arange(n)+.5)*m,(np.arange(n)+.5)*my);r=np.floor(y/h).astype(int);xx=x+(r%2)*b*versatz;c=np.floor(xx/b).astype(int)%round(K[0]/b)
    fx=xx%b;fy=y%h;k=np.minimum(np.minimum(fx,b-fx),np.minimum(fy,h-fy))-fuge/2;rg=np.random.default_rng(seed);N=(r.max()+1,c.max()+1);w=rg.integers(0,len(farben),N)[r,c];he=rg.normal(0,1,N)[r,c]
    F=np.stack([lin(q)**2.2 for q in farben])[w]*(1+streu*np.clip(he,-2,2))[...,None];fu=np.clip(k/m+.5,0,1)
    F=F*fu[...,None]+(lin(ffarbe)**2.2)*(1-fu[...,None]);nx=rg.normal(0,1,N)[r,c];ny=rg.normal(0,1,N)[r,c]
    H=-kissen*np.exp(-np.maximum(k,0)/rand)+(-.0022)*(1-fu)+welle*(rausch(n,8,seed+1)-.5)+((fx-b/2)*nx+(fy-h/2)*ny)*schief*fu
    return np.clip(F,0,1)**(1/2.2),nr(H,m,rauh*fu+.9*(1-fu))
def strichbild(n,K,s=3):
    """Muster der Schalen wie auf Foto 3: von Hand gezogene Striche in Baendern von 16 cm, je Band andersherum schraeg, dazwischen eine leicht krumme Linie; nahtlos in beide Richtungen"""
    from PIL import ImageDraw
    N=n*s;px=N/K;I=Image.new('L',(N,N),0);D=ImageDraw.Draw(I);rg=np.random.default_rng(23);B=4;H=K/B;w=lambda x,k:.006*np.sin(2*np.pi*(x/K+k*.31))+.0025*np.sin(2*np.pi*(2*x/K+k*.57))
    def zug(P,b):
        P=np.asarray(P);br=b*(1+.18*rg.normal(size=len(P)));t=np.gradient(P,axis=0);t/=np.linalg.norm(t,axis=1)[:,None];q=np.c_[-t[:,1],t[:,0]]*br[:,None]/2;G=np.r_[P+q,(P-q)[::-1]]
        for dx in(-K,0,K):
            for dy in(-K,0,K):D.polygon([((a+dx)*px,(b_+dy)*px) for a,b_ in G],fill=255)
    xs=np.linspace(0,K,65)
    for k in range(B):
        zug(np.c_[xs,k*H+w(xs,k)],.0072);n_=26;ri=1 if k%2 else -1
        for i in range(n_):
            x0=(i+.5+rg.uniform(-.17,.17))*K/n_;nei=ri*(.064+rg.uniform(-.008,.008));t=np.linspace(0,1,7);x=x0+nei*(t-.5)+ri*.004*np.sin(t*np.pi);y0=k*H+w(x[0],k)+.0015;y1=(k+1)*H+w(x[-1],k+1)-.0015;zug(np.c_[x,y0+(y1-y0)*t],.0062*rg.uniform(.85,1.2))
    return np.asarray(I.resize((n,n),Image.LANCZOS),np.float32)/255
def lagen():
    n=1024;A=[];B=[]
    # glatt
    r=rausch(n,64,1,3);A.append(np.repeat((.985+.03*(r-.5))[...,None],3,-1));B.append(nr(.00012*(rausch(n,90,2,3)-.5),1/n,.5+.12*(rausch(n,5,4)-.5)))
    # creme: Welligkeit der Glasur und schiefer Sitz jeder Fliese rechnet mcd_raum.gdshader (in 8 Bit bekaeme die Spiegelung Treppen)
    a,b=fliesen(n,(1.2,1.2),.15,.15,.004,['#efebe4'],'#2a2b2e',7,.0007,0.,.03,.12,schief=0.);A.append(a);B.append(b)
    a,b=fliesen(n,(1.2,1.2),.20,.10,.003,['#4c494b','#5c5a60','#36343a'],'#232225',9,.0004,.0004,.06,.34);A.append(a);B.append(b)
    a,b=fliesen(n,(.96,1.0),.24,.05,.0035,['#343335','#2f2e30','#2b2a2c'],'#1b1b1d',11,.0005,.0008,.10,.42);A.append(a*(1+.10*(rausch(n,40,12)-.5))[...,None]);B.append(b)
    # Rasterdecke: 2 x 2 Platten 0,625, rau, Schiene 24 mm
    m=1.25/n;x,y=np.meshgrid((np.arange(n)+.5)*m,(np.arange(n)+.5)*m);fx=x%.625;fy=y%.625;k=np.minimum(np.minimum(fx,.625-fx),np.minimum(fy,.625-fy));s=np.clip((.012-k)/m+.5,0,1);r=rausch(n,128,21,3,.8);r2=rausch(n,12,22,3);loch=np.clip((r-.60)*7,0,1)
    F=(lin('#7a7f84')**2.2)*(1+.22*(r-.5)+.10*(r2-.5)-.35*loch)[...,None];F=F*(1-s[...,None])+(lin('#909498')**2.2)*s[...,None];sch=np.exp(-np.maximum(k-.012,0)/.004)*(1-s);F*=(1-.35*sch)[...,None]
    A.append(np.clip(F,0,1)**(1/2.2));B.append(nr(.0016*(r-.5)*(1-s)-.0008*loch*(1-s)+.004*s,m,.95*(1-s)+.6*s))
    # Strichmuster der Schalen: Fischgraet aus schwarzen Strichen auf Weiss (F3)
    K=.64;m=K/n;F=np.repeat(strichbild(n,K)[...,None],3,-1);F=(lin('#e8e6e0')**2.2)*(1-F)+(lin('#1c1c1e')**2.2)*F;A.append(F**(1/2.2));B.append(nr(np.zeros((n,n),np.float32),m,.38))
    # Rippenmatte: Buerstenstreifen, alle 4 cm eine helle Aluleiste, laengs u
    r=rausch(n,256,31,2);fy=y%.04;al=np.clip((.0045-np.abs(fy-.02))/m+.5,0,1);F=(lin('#38383a')**2.2)*(.55+.9*r)[...,None];F=F*(1-al[...,None])+(lin('#8b8985')**2.2)*al[...,None]*(1-.25*(np.abs(fy-.02)<.0012))[...,None]
    A.append(np.clip(F,0,1)**(1/2.2));B.append(nr(.0022*(r-.5)*(1-al)+.002*al,m,.95*(1-al)+.38*al))
    # Schichtholz-Kante: Lagen laengs u, v = Dicke (0,5 m Kachel, Lage 1,5 mm)
    m=.5/n;y=(np.arange(n)+.5)*m;kk=np.floor(y/.0025).astype(int);rg=np.random.default_rng(4);he=np.where(kk%2==0,1.05,.80)*(1+.10*rg.normal(0,1,kk.max()+1)[kk]);fa=np.repeat(he[:,None],n,1)*(1+.16*(np.asarray(Image.fromarray(rausch(n,64,41,3)).resize((n,n)))-.5));A.append(np.clip(lin('#ab8b66')*fa[...,None],0,1));B.append(nr(np.zeros((n,n),np.float32),m,.55))
    def bogen(L):return np.concatenate([np.concatenate(L[:4],1),np.concatenate(L[4:],1)],0)
    sichern(bogen(A),'mcd_lagen.jpg',92);sichern(bogen(B),'mcd_lagen_nr.webp',90)
if __name__=='__main__':
    import time;W=sys.argv[1:] or['boden','eiche','lagen','bilder']
    for q in W:
        t=time.time()
        if q=='bilder':import wz_mcd_bilder;wz_mcd_bilder.bauen()
        else:globals()[q]()
        print(q,'%.0f s'%(time.time()-t))
