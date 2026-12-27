"""Eigene Texturen der Wahrzeichen (numpy/opencv): Buntsandstein-Bruchstein, Biberschwanz-Dach, Solar, Bleiglas, Kupferblech, Rauschen, Blattwerk, Wasser."""
import os,json,urllib.request
import numpy as np,cv2
from scipy import ndimage as nd
from wz_lib import OUT,RAW
D=OUT+'/tex';W=RAW+'/wz_raw';K=W+'/kacheln';os.makedirs(D,exist_ok=True);os.makedirs(K,exist_ok=True);os.makedirs(W,exist_ok=True)
def holen(n,res='2k'):
    UA={'User-Agent':'game-asset-builder/1.0'};o={}
    for k,q in(('Diffuse','diff'),('nor_gl','nor_gl'),('arm','arm'),('Displacement','disp')):
        f=f'{W}/{n}_{q}.jpg'
        if not os.path.exists(f):
            F=json.load(urllib.request.urlopen(urllib.request.Request('https://api.polyhaven.com/files/'+n,headers=UA)));open(f,'wb').write(urllib.request.urlopen(urllib.request.Request(F[k][res]['jpg']['url'],headers=UA)).read())
        o[q]=cv2.imread(f).astype(np.float32)/255
    return o
def spei(n,im,q=92):
    im=np.clip(im*255+.5,0,255).astype(np.uint8);cv2.imwrite(f"{D if n.split('_')[0].split('.')[0] in('blatt','rauschen','wasser') else K}/{n}",im,[cv2.IMWRITE_JPEG_QUALITY,q] if n.endswith('jpg') else [cv2.IMWRITE_PNG_COMPRESSION,9])
def noise(n,s,seed,okt=4,rauh=.5):
    """nahtloses Rauschen 0..1"""
    r=np.random.default_rng(seed);o=np.zeros((n,n),np.float32);a=1.
    for k in range(okt):
        m=max(2,int(n/s*2**k));g=r.random((m,m)).astype(np.float32);g=np.pad(g,2,mode='wrap');e=cv2.resize(g,None,fx=n/m,fy=n/m,interpolation=cv2.INTER_CUBIC);p=int(round(2*n/m));o+=a*e[p:p+n,p:p+n];a*=rauh
    o-=o.min();return o/o.max()
def normal(h,staerke):
    """Normalkarte (OpenGL) aus Hoehe; h in Pixeln"""
    gx=(np.roll(h,-1,1)-np.roll(h,1,1))*staerke/2;gy=(np.roll(h,-1,0)-np.roll(h,1,0))*staerke/2;L=np.sqrt(gx**2+gy**2+1);return np.stack([(1/L)*.5+.5,(gy/L)*.5+.5,(-gx/L)*.5+.5],2)  # BGR
def bgr(h):h=h.lstrip('#');return np.array([int(h[i:i+2],16)/255 for i in(4,2,0)],np.float32)
def bruchstein(N=1024,m=3.0,name='bruchstein',farben=('#8b5147','#9a6153','#a97264','#7a453e','#b58a79','#6c4540','#a0786c','#8d5a4c','#c09a85','#7d5450','#94503f'),moertel='#c3ad8d',fuge=(.009,.017),lagen=((.055,.07,.085,.11,.15,.20),(.20,.25,.22,.16,.11,.06)),lang=(1.3,4.2),rau=0.):
    """Lagiges Buntsandstein-Bruchsteinmauerwerk mit hellem Kalkmoertel (3 m Kachel), frei erzeugt nach dem Muster des Schleglerschlosses"""
    S=2;W=N*S;px=W/m;r=np.random.default_rng(42);co=np.zeros((W,W,3),np.float32);H=np.zeros((W,W),np.float32);ID=np.zeros((W,W),np.int32)
    PAL=[bgr(q) for q in farben];wx=(noise(W,190,5,3)-.5)*.085*px;wy=(noise(W,150,6,3)-.5)*.06*px;yy,xx=np.mgrid[0:W,0:W].astype(np.float32)
    # Lagen mit wechselnder Hoehe
    hs=[]
    while sum(hs)<m:hs.append(r.choice(list(lagen[0]),p=list(lagen[1]))*r.uniform(.85,1.15))
    hs=np.array(hs)*m/sum(hs);z=0;B=[]
    for h in hs:
        x=r.uniform(0,.4);x0=x
        while x<x0+m-.02:
            l=min(h*r.uniform(*lang) if h<.12 else h*r.uniform(1.0,2.0),x0+m-x)
            if x0+m-x-l<.07:l=x0+m-x
            if h>.13 and r.random()<.3:B+=[(x,z,l,h*.5),(x,z+h*.5,l*.55,h*.5),(x+l*.55,z+h*.5,l*.45,h*.5)]
            else:B.append((x,z,l,h))
            x+=l
        z+=h
    n=0
    for x,y,l,h in B:
        n+=1;f=r.uniform(*fuge);c=PAL[r.integers(len(PAL))]*r.uniform(.72,1.18);hh=r.uniform(.55,1.);rad=min(l,h)*.30
        mk=np.zeros((W,W),np.uint8);q=[]
        for ex,ey in((x+f,y+f),(x+l-f,y+f),(x+l-f,y+h-f),(x+f,y+h-f)):q.append((ex+r.uniform(-.012,.012)*min(1,h/.08),ey+r.uniform(-.010,.010)*min(1,h/.08)))
        q=np.array(q)*px
        x0,y0=np.floor(q.min(0)-8).astype(int);x1,y1=np.ceil(q.max(0)+8).astype(int);w,k=x1-x0,y1-y0;t=np.zeros((k,w),np.uint8);cv2.fillPoly(t,[((q-[x0,y0])*16).astype(np.int32)],255,cv2.LINE_AA,4);R_=max(3,int(rad*px)|1);t=cv2.GaussianBlur(t,(R_,R_),0);d=np.clip((t.astype(np.float32)/255-.42)/.30,0,1)
        iy=np.arange(y0,y1)%W;ix=np.arange(x0,x1)%W;g=np.ix_(iy,ix);gr=(r.random()-.5)*.35;ramp=(np.linspace(-.5,.5,w)*gr+(np.linspace(-.5,.5,k)*r.uniform(-.4,.4))[:,None]);v=d*(hh+ramp*.5);alt=H[g];M_=v>alt;ID[g]=np.where(M_&(d>.3),n,ID[g]);H[g]=np.maximum(alt,v);cc=co[g];co[g]=np.where((d>.02)[...,None],cc*(1-d[...,None])+c*d[...,None],cc)
    # Verzug fuer natuerliche Kanten
    mx=(xx+wx)%W;my=(yy+wy)%W;w3=lambda a:cv2.remap(np.pad(a,((0,2),(0,2))+((0,0),)*(a.ndim-2),mode='wrap'),mx,my,cv2.INTER_LINEAR);H=w3(H);co=w3(co);fein=noise(W,14,11,3);mit=noise(W,60,12,4);gro=noise(W,420,13,3)
    st=np.clip(H*3.2,0,1);sc=co*(.72+.34*fein+.26*mit)[...,None]*(1+.10*(noise(W,40,17,2)-.5))[...,None];mo=bgr(moertel)*(.74+.26*fein+.22*mit)[...,None]*(.80+.35*gro)[...,None];ver=np.clip((gro-.55)*2.2,0,.45)[...,None]
    if rau:            # verwittert: helle Flechten in Flecken, dunkle Laufspuren, abgeplatzte Stellen
        fl=np.clip((noise(W,110,31,4)-.56)*5,0,1)*np.clip((noise(W,22,32,3)-.36)*3,0,1)*rau;dk=np.clip((noise(W,150,33,4)-.52)*4,0,1)*rau;sc=sc*(1-.42*dk[...,None]);sc=sc*(1-.5*fl[...,None])+bgr('#a59c8b')*.5*fl[...,None];H=H*(1-.30*rau*np.clip((noise(W,30,34,3)-.45)*4,0,1))+.10*rau*(noise(W,9,35,2)-.5)*st
    c=mo*(1-st[...,None])+sc*st[...,None];c=c*(1-ver*.6)+mo*ver*.6;hh=np.clip(H,0,1)*.75+.16*mit*st+.07*fein;ao=np.clip(1-(cv2.GaussianBlur(np.pad(hh,64,mode='wrap'),(0,0),14)[64:-64,64:-64]-hh)*2.2,.45,1);k=lambda a:cv2.resize(a,(N,N),interpolation=cv2.INTER_AREA)
    spei(name+'_diff.jpg',k(np.clip(c,0,1)));spei(name+'_nor.jpg',normal(k(hh)*26,1.));spei(name+'_arm.jpg',np.stack([np.zeros((N,N),np.float32),k(.86+.10*fein-.08*st),k(ao)],2))
def bruch_dunkel():
    """Mauer am Marktplatz (Foto 2025): verwitterter graubrauner Sandstein in kleinen, duennen Schichten (4 bis 9 cm hoch, 8 bis 30 cm lang), dicht gesetzt, rau, helle Flechten"""
    bruchstein(name='bruch_dunkel',farben=('#645b50','#72685b','#57504a','#7d7263','#6c5f51','#605a53','#857a6b','#69604f','#544c44','#77695a'),moertel='#474139',fuge=(.003,.006),lagen=((.038,.048,.058,.07,.09),(.22,.27,.25,.17,.09)),lang=(1.9,4.6),rau=1.)
def putz(N=1024):
    """Feiner Reibeputz ohne auffaellige Wiederholung"""
    f=noise(N,5,21,3,.7);m=noise(N,22,22,3);g=noise(N,300,23,4);h=f*.75+m*.45;d=np.clip(.50+.055*(f-.5)+.05*(m-.5)+.05*(g-.5),0,1);spei('putz_diff.jpg',np.repeat(d[...,None],3,2)**.45455 if 0 else np.repeat(np.where(d>0,1.055*d**(1/2.4)-.055,0)[...,None],3,2));spei('putz_nor.jpg',normal(h*3.4,1.));spei('putz_arm.jpg',np.stack([np.zeros_like(h),.86+.08*f,np.clip(.90+.10*(h-h.mean())/h.std()*.6,.6,1)],2))
def biber():
    """Biberschwanz-Doppeldeckung: 16 Ziegel (18 cm) x 16 Reihen (16,5 cm) = 2,88 x 2,64 m"""
    N=2048;nx,ny=16,16;y,x=np.mgrid[0:N,0:N].astype(np.float32);r=np.random.default_rng(3);bw=N/nx;bh=N/ny;H=np.zeros((N,N),np.float32)-9;I=np.zeros((N,N),int);E_=np.zeros((N,N),np.float32)
    # Reihe j liegt ueber Reihe darunter (j+1 im Bild weiter unten); sichtbares Ende unten abgerundet
    for j in range(-1,ny+1):
        off=(j%2)*.5;yo=(j+1)*bh
        u=(x/bw+off)%nx;i=np.floor(u).astype(int);f=u-i-.5
        dx=r.uniform(-.018,.018,(nx,));dy=r.uniform(-.05,.05,(nx,));kip=r.uniform(-.25,.25,(nx,));hh=r.uniform(-.25,.25,(nx,))
        jj=j%ny;rs=np.random.default_rng(100+jj);dx=rs.uniform(-.018,.018,nx);dy=rs.uniform(-.05,.05,nx);kip=rs.uniform(-.3,.3,nx);hh=rs.uniform(-.3,.3,nx)
        ff=f-dx[i];rund=.30*(1-np.sqrt(np.clip(1-(np.abs(ff)/.5)**2.4,0,1)));ende=yo+bh*(.28+dy[i]-rund)*1.  # Unterkante
        v=(ende-y)/bh                                        # 0 an Unterkante, positiv nach oben
        m=(v>0)&(v<1.9)&(np.abs(ff)<.487)
        h=2.2*(1.55-v)+hh[i]+kip[i]*ff*2-6*np.clip((.05-v)/.05,0,1)**2*.25-.35*(np.abs(ff)*2)**6
        m&=h>H;H=np.where(m,h,H);I=np.where(m,jj*nx+i%nx,I);E_=np.where(m,v,E_)
    H=np.where(H<-5,-1.2,H);n1=noise(N,60,5,3);n2=noise(N,16,6,2);H+=n1*.25+n2*.12
    PAL=np.stack([bgr(c) for c in('#a4553b','#b0603f','#96492f','#8a4433','#b46b4b','#7c4236','#a85c42','#9b5038','#bd7a58','#6f4038')]);w=np.array([16,14,14,10,10,7,12,12,5,4.]);w/=w.sum()
    ton=PAL[r.choice(10,nx*ny,p=w)]*r.uniform(.86,1.12,(nx*ny,1));c=ton[I]
    c=c*(.80+.35*n1[...,None]);c=c*(1-.35*np.clip((.09-E_)/.09,0,1)[...,None])*(1-.42*np.clip((E_-.78)/.35,0,1)[...,None])
    moos=np.clip((noise(N,420,9,4)-.60)/.25,0,1)*np.clip(n2*1.6-.35,0,1);c=c*(1-moos[...,None]*.55)+bgr('#4e5138')*moos[...,None]*.55
    dreck=noise(N,700,10,4)[...,None];c*=.78+.4*dreck
    spei('biber_diff.jpg',c);spei('biber_nor.jpg',cv2.GaussianBlur(normal(cv2.GaussianBlur(H,(0,0),1.2)*3.4,1.),(0,0),.6))
    lo=cv2.GaussianBlur(np.pad(H,60,mode='wrap'),(0,0),14)[60:-60,60:-60];ao=np.clip(1-(lo-H)*.28,.35,1);ro=.80+.15*n2-.1*moos*0;spei('biber_arm.jpg',np.stack([np.zeros_like(ao),ro,ao],2),88)
def solar():
    """Solarmodul: 1,0 x 1,7 m, 6 x 10 Zellen, monokristallin"""
    w,h=512,872;c=np.zeros((h,w,3),np.float32)+bgr('#0d1016');y,x=np.mgrid[0:h,0:w];m=14;cw=(w-2*m)/6;ch=(h-2*m)/10;u=((x-m)/cw)%1;v=((y-m)/ch)%1;inn=(x>=m)&(x<w-m)&(y>=m)&(y<h-m)
    ecke=np.minimum(u,1-u)+np.minimum(v,1-v);z=inn&(u>.02)&(u<.98)&(v>.02)&(v<.98)&(ecke>.12);r=np.random.default_rng(1);iu=np.clip(((x-m)//cw).astype(int),0,5);iv=np.clip(((y-m)//ch).astype(int),0,9);k=r.uniform(.85,1.15,(10,6))[iv,iu]
    c[z]=(bgr('#141c33')[None]*k[z][:,None]);bus=z&((np.abs(u-.25)<.012)|(np.abs(u-.5)<.012)|(np.abs(u-.75)<.012));c[bus]=bgr('#5b6270');fein=z&(np.abs((v*40)%1-.5)<.07);c[fein]=c[fein]*1.25
    c[inn&~z]=bgr('#c5cad2')*.8;c[~inn]=bgr('#9aa0a6');ro=np.where(z,.12,.35).astype(np.float32);me=np.where(~inn,.9,0.).astype(np.float32);spei('solar_diff.png',c);spei('solar_arm.png',np.stack([me,ro,np.ones_like(ro)],2))
def bleiglas():
    N=512;y,x=np.mgrid[0:N,0:N].astype(np.float32)/N;a=(x*4+y*3)%1;b=(x*4-y*3)%1;d=np.minimum(np.minimum(a,1-a),np.minimum(b,1-b));blei=np.clip((.07-d)/.03,0,1);i=(np.floor(x*4+y*3)*7+np.floor(x*4-y*3)*13).astype(int)%64;r=np.random.default_rng(2)
    t=r.uniform(.6,1.4,64)[i];c=bgr('#1b232b')*t[...,None]*(1-blei[...,None])+bgr('#3b3c3b')*blei[...,None];kx=r.uniform(-.10,.10,64)[i];ky=r.uniform(-.10,.10,64)[i]
    n=normal(cv2.GaussianBlur(blei,(0,0),1.5)*3,1.);g=(1-blei)*1.;n[...,2]+=kx*g;n[...,1]+=ky*g;spei('bleiglas_diff.png',c);spei('bleiglas_nor.png',n);spei('bleiglas_arm.png',np.stack([blei*.6,.08+.5*blei,np.ones_like(blei)],2))
def rausch():
    N=512;spei('rauschen.png',np.stack([noise(N,60,31,4),noise(N,200,32,5),noise(N,480,33,5)],2))
def kupfer():
    """Dunkles, angelaufenes Kupferblech mit gruenlichen Laeufern"""
    N=1024;a=noise(N,300,41,5);y=noise(N,80,42,4);l=cv2.resize(cv2.resize(noise(N,24,43,3),(N,24)),(N,N));p=np.clip((a*.6+l*.6-.55)*2.2,0,1)[...,None];c=bgr('#39423f')*(1-p)+bgr('#5f7f74')*p;c*=(.75+.5*y[...,None]);spei('kupfer_diff.jpg',c);spei('kupfer_nor.jpg',normal(cv2.GaussianBlur(a*8+y*2,(0,0),2),1.2));spei('kupfer_arm.jpg',np.stack([.55*(1-p[...,0]),.42+.4*p[...,0]+.1*y,np.ones_like(a)],2))
def _laub(n,N,cs,lg,br,seed,rand=True,blu=None):
    """Viele kleine Blaetter uebereinander; Rueckgabe RGBA 0..1 und Hoehe"""
    r=np.random.default_rng(seed);im=np.zeros((N,N,4),np.uint8);H=np.zeros((N,N),np.float32)
    for k in range(n):
        t=k/n
        if rand:
            x,y=r.uniform(.03,.97,2);d=max(abs(x-.5),abs(y-.5))*2;rr=np.hypot(x-.5,y-.5)*2
            if r.random()<np.clip((rr-.22)/.66,0,1)**.55:continue      # nach aussen ausgeduennt = fransiger Umriss
        else:x,y=r.uniform(0,1,2)
        w=r.uniform(0,360);L=lg*r.uniform(.6,1.25);B=br*r.uniform(.75,1.2);c=bgr(cs[r.integers(len(cs))])*r.uniform(.75,1.2)*(.30+.80*t);ist=blu and t>.55 and r.random()<.15
        if ist:
            c=bgr(blu[r.integers(len(blu))]);
            for _ in range(16):
                a,q=r.uniform(0,6.28),r.uniform(0,1)**.5*B*1.25;cc=c*r.uniform(.6,1.15);cv2.circle(im,(int((x*N+np.cos(a)*q)*8),int((y*N+np.sin(a)*q)*8)),int(B*.42*8),(*[float(min(255,v*255)) for v in cc],255),-1,cv2.LINE_AA,3);cv2.circle(im,(int((x*N+np.cos(a)*q)*8),int((y*N+np.sin(a)*q)*8)),int(B*.12*8),(*[float(min(255,v*330)) for v in cc],255),-1,cv2.LINE_AA,3)
            continue
        dx,dy=np.cos(np.radians(w)),np.sin(np.radians(w));u=np.linspace(-1,1,9);bb=B*(1-np.abs(u)**2.2)*(1-.25*u);pr=np.r_[np.c_[u*L,bb],np.c_[u*L,-bb][::-1]] if not ist else np.c_[np.cos(np.linspace(0,6.2,11)),np.sin(np.linspace(0,6.2,11))]*B*1.5
        P=np.c_[pr[:,0]*dx-pr[:,1]*dy,pr[:,0]*dy+pr[:,1]*dx]
        for ox in((0,) if rand else (-N,0,N)):
            for oy in((0,) if rand else (-N,0,N)):
                q=P+[x*N+ox,y*N+oy]
                if q.max()<-5 or q.min()>N+5 and not rand:continue
                qi=(q*8).astype(np.int32);c8=[float(min(255,v*255)) for v in c];cv2.fillPoly(im,[qi],(*c8,255),cv2.LINE_AA,3);h2=qi[:len(qi)//2+1] if not ist else qi[:6];cv2.fillPoly(im,[h2],(*[v*.80 for v in c8],255),cv2.LINE_AA,3);cv2.fillPoly(H,[qi],float(t),cv2.LINE_AA,3)
                if not ist:cv2.line(im,(int(q[0][0]),int(q[0][1])),(int(q[8][0]),int(q[8][1])),(*[min(255,v*1.25) for v in c8],255),1,cv2.LINE_AA)
    return im.astype(np.float32)/255,H
def blatt():
    """Blattwerk-Karten (Alpha): 4 Felder: Laub, Buchs, Geranie, Gras; dazu dichte Laubwand als Kachel"""
    N=1024;im=np.zeros((N,N,4),np.float32);r=np.random.default_rng(5)
    im[:512,:512]=_laub(2600,512,['#3f6328','#547a35','#66883d','#34541f'],24,10,1)[0];im[:512,512:]=_laub(5200,512,['#4a6b2c','#5d8038','#6f9145','#3b5a22'],13,7,2)[0]
    im[512:,:512]=_laub(1900,512,['#4a7a34','#5c8c40','#3a6428'],26,19,3,True,['#c8203f','#dd3f63','#f0e8ec','#b3183a'])[0];tmp=np.zeros((512,512,4),np.uint8)
    for k in range(420):
        x=r.uniform(60,452);h=r.uniform(180,470);b=r.normal(0,70);c=bgr(['#66854a','#8a9a58','#b3a76c','#587840'][r.integers(4)])*r.uniform(.6,1.2);p=[(int(256+(x-256)*.45+b*t*t+(x-256)*.6*t),int(505-h*t)) for t in np.linspace(0,1,9)]
        cv2.polylines(tmp,[np.array(p)],False,tuple(int(min(255,q*255)) for q in c)+(255,),3,cv2.LINE_AA)
    im[512:,512:]=tmp.astype(np.float32)/255
    a=im[...,3];idx=nd.distance_transform_edt(a<.5,return_distances=False,return_indices=True);im[...,:3]=im[...,:3][tuple(idx)];spei('blatt.png',im)
    q,H=_laub(9000,1024,['#4a6b2c','#5d8038','#6f9145','#3b5a22'],16,8,7,False);c=np.where(q[...,3:]>.5,q[...,:3],.03);spei('laubwand_diff.jpg',c);lo=cv2.GaussianBlur(np.pad(H,60,mode='wrap'),(0,0),12)[60:-60,60:-60];spei('laubwand_nor.jpg',normal(cv2.GaussianBlur(H,(0,0),1.5)*9,1.));spei('laubwand_arm.jpg',np.stack([np.zeros_like(H),np.full_like(H,.62),np.clip(1-(lo-H)*1.6,.3,1)],2))
def wasser():
    N=512;spei('wasser_nor.jpg',normal(cv2.GaussianBlur(noise(N,64,51,4,.6),(0,0),1.5)*26,1.))
def alle():
    for f in(bruchstein,bruch_dunkel,putz,biber,solar,bleiglas,rausch,kupfer,blatt,wasser):f();print('Textur',f.__name__,flush=True)
if __name__=='__main__':alle()
