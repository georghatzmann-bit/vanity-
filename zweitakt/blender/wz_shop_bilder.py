"""Bilder-Atlas fuer Moped-Shop und EDEKA (4096x2560): eigene Plakate, Schilder, Regalware. Alles selbst gezeichnet.
-> game/assets/models/wahrzeichen/shop_bilder.png + shop_bilder.json {name:[u0,v0,u1,v1,breite/hoehe]}
Aufruf: python3 blender/wz_shop_bilder.py"""
import os,sys,json,math,random,struct
import numpy as np
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageChops
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=R+'/game/assets/models/wahrzeichen'
I_='/usr/share/fonts/opentype/inter/';FN=dict(b='Inter-Bold',x='Inter-ExtraBold',k='Inter-Black',m='Inter-Medium',r='Inter-Regular',i='Inter-BlackItalic',d='InterDisplay-Black',s='Inter-SemiBold');FF={}
def F(s,px):
    k=(s,int(px))
    if k not in FF:FF[k]=ImageFont.truetype(I_+FN[s]+'.otf',int(px))
    return FF[k]
S=2                                                                    # Ueberabtastung
B={}
def bild(n,w,h):
    def f(fn):B[n]=(w,h,fn);return fn
    return f
def hx(c):c=c.lstrip('#');return tuple(int(c[i:i+2],16) for i in(0,2,4))
class Z:
    """Zeichenflaeche in Einheiten 0..w, 0..h"""
    def __init__(s,w,h,bg='#ffffff'):s.w,s.h=w,h;s.im=Image.new('RGB',(w*S,h*S),hx(bg));s.d=ImageDraw.Draw(s.im)
    def r(s,x0,y0,x1,y1,c,rad=0,rand=None,rw=1):
        s.d.rounded_rectangle((x0*S,y0*S,x1*S,y1*S),rad*S,fill=hx(c) if c else None,outline=hx(rand) if rand else None,width=int(rw*S))
    def p(s,P,c):s.d.polygon([(x*S,y*S) for x,y in P],fill=hx(c))
    def e(s,x,y,rx,ry,c,rand=None,rw=1):s.d.ellipse(((x-rx)*S,(y-ry)*S,(x+rx)*S,(y+ry)*S),fill=hx(c) if c else None,outline=hx(rand) if rand else None,width=int(rw*S))
    def l(s,P,c,w=1):s.d.line([(x*S,y*S) for x,y in P],fill=hx(c),width=int(w*S),joint='curve')
    def bogen(s,x,y,r,a0,a1,c,w):s.d.arc(((x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S),a0,a1,fill=hx(c),width=int(w*S))
    def t(s,x,y,txt,f,px,c='#ffffff',an='mm',mw=None,sp=0):
        px*=S;fo=F(f,px)
        while mw and px>8 and s.d.textlength(txt,font=fo)+sp*S*len(txt)>mw*S:px-=1;fo=F(f,px)
        if sp:
            W=sum(s.d.textlength(q,font=fo)+sp*S for q in txt)-sp*S;xx=x*S-(W/2 if an[0]=='m' else W if an[0]=='r' else 0)
            for q in txt:s.d.text((xx,y*S),q,font=fo,fill=hx(c),anchor='l'+an[1]);xx+=s.d.textlength(q,font=fo)+sp*S
        else:s.d.text((x*S,y*S),txt,font=fo,fill=hx(c),anchor=an)
        return px/S
    def verlauf(s,y0,y1,a,b):
        a,b=np.array(hx(a),float),np.array(hx(b),float);y0,y1=int(y0*S),int(y1*S);t=np.linspace(0,1,y1-y0)[:,None];s.im.paste(Image.fromarray(np.tile((a*(1-t)+b*t)[:,None],(1,s.w*S,1)).astype(np.uint8)),(0,y0));s.d=ImageDraw.Draw(s.im)
    def korn(s,k=6,seed=1,flecken=0.):
        """Papierkorn und leichte Alterung"""
        g=np.random.default_rng(seed);a=np.asarray(s.im).astype(np.float32);a+=g.normal(0,k,a.shape[:2])[...,None]
        if flecken:
            q=Image.fromarray((g.random((24,18))*255).astype(np.uint8)).resize(s.im.size,Image.BICUBIC);a*=1-flecken*(np.asarray(q)[...,None]/255.)
        s.im=Image.fromarray(np.clip(a,0,255).astype(np.uint8));s.d=ImageDraw.Draw(s.im)
# ---------------------------------------------------------------- Moped-Seitenansicht aus dem eigenen Spielmodell
_SI={}
def seite(name='s51',px=1100):
    """Seitenansicht (von rechts) als Graustufen + Maske; Lackteile getrennt. Rueckgabe (hell, maske, lack)"""
    if name in _SI:return _SI[name]
    p=R+f'/game/assets/models/mopeds/{name}.glb'
    if not os.path.exists(p):p=R+'/game/assets/models/mopeds/s51.glb'
    f=open(p,'rb').read();n=struct.unpack('<I',f[12:16])[0];J=json.loads(f[20:20+n]);bi=f[28+n:]
    CT={5120:'<i1',5121:'<u1',5122:'<i2',5123:'<u2',5125:'<u4',5126:'<f4'};NC=dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4)
    def acc(i):
        a=J['accessors'][i];v=J['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);dt=np.dtype(CT[a['componentType']]);k=NC[a['type']];st=v.get('byteStride',0) or dt.itemsize*k
        if st==dt.itemsize*k:return np.frombuffer(bi,dt,a['count']*k,o).reshape(-1,k)
        q=np.frombuffer(bi,np.uint8,st*(a['count']-1)+dt.itemsize*k,o);return np.stack([np.frombuffer(q[i_*st:i_*st+dt.itemsize*k].tobytes(),dt) for i_ in range(a['count'])])
    par={c:i for i,q in enumerate(J['nodes']) for c in q.get('children',[])}
    def loc(q):
        if 'matrix' in q:return np.array(q['matrix'],float).reshape(4,4).T
        M=np.eye(4);x,y,z,w=q.get('rotation',(0,0,0,1));Q=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]);M[:3,:3]=Q@np.diag(q.get('scale',(1,1,1)));M[:3,3]=q.get('translation',(0,0,0));return M
    def glob(i):
        M=loc(J['nodes'][i])
        while i in par:i=par[i];M=loc(J['nodes'][i])@M
        return M
    T=[];L=[];K=[]
    for i,q in enumerate(J['nodes']):
        if 'mesh' not in q:continue
        a=q['name'].split('__')
        if len(a)>1 and a[1] not in('stock','strasse') or q['name'] in('kickstand','speedo_nadel'):continue
        M=glob(i)
        for pr in J['meshes'][q['mesh']]['primitives']:
            P=acc(pr['attributes']['POSITION']).astype(float)@M[:3,:3].T+M[:3,3];I=acc(pr['indices']).reshape(-1,3).astype(int);t=P[I];nn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);l=np.linalg.norm(nn,axis=1);g=l>1e-12;t=t[g];nn=nn[g]/l[g][:,None]
            v=nn[:,0]>0;t=t[v];nn=nn[v];mn=J['materials'][pr['material']]['name'];h=np.clip(.30+.50*nn[:,1]+.35*nn[:,0]-.18*nn[:,2],0.02,1)
            c=acc(pr['attributes']['COLOR_0']).astype(float) if 'COLOR_0' in pr['attributes'] else None
            if mn=='teil' and c is not None:
                pal=np.round(c[I[g][v][:,0],3]/(65535 if c.max()>255 else 255)*255).astype(int);dunkel=np.isin(pal,(4,5,6,7,8,10,23));h=np.where(dunkel,h*.28,h)
            T.append(t);L.append(h);K.append(np.full(len(t),mn.startswith('lack')))
    T=np.concatenate(T);L=np.concatenate(L);K=np.concatenate(K);o=np.argsort(T[:,:,0].mean(1));z=T[:,:,2];y=T[:,:,1];x0,x1,y0,y1=z.min(),z.max(),y.min(),y.max();k=px/(x1-x0);H=int((y1-y0)*k)+1
    im=Image.new('L',(px,H),0);ma=Image.new('L',(px,H),0);la=Image.new('L',(px,H),0);d,dm,dl=ImageDraw.Draw(im),ImageDraw.Draw(ma),ImageDraw.Draw(la);X=(z-x0)*k;Y=(y1-y)*k
    for i in o:
        q=[(X[i,0],Y[i,0]),(X[i,1],Y[i,1]),(X[i,2],Y[i,2])];d.polygon(q,fill=int(L[i]*255));dm.polygon(q,fill=255);dl.polygon(q,fill=255 if K[i] else 0)
    _SI[name]=(im,ma,la);return _SI[name]
def moped(z,cx,unten,breite,farbe='#c8402a',dunkel='#1b1c1e',hell='#f2e9d6',stufen=4,name='s51',links=False):
    """Moped als Plakatdruck (wenige Tonstufen) einsetzen"""
    im,ma,la=seite(name);w=int(breite*S);h=int(im.height*w/im.width);q=lambda i:i.resize((w,h),Image.LANCZOS)
    g=np.asarray(q(im)).astype(float)/255;m=q(ma);l=np.asarray(q(la)).astype(float)/255;g=np.round(np.clip(g*1.15,0,1)*(stufen-1))/(stufen-1);D,H_,C=(np.array(hx(c),float) for c in(dunkel,hell,farbe))
    a=D*(1-g[...,None])+H_*g[...,None];f=C*(.45+.75*g[...,None]);a=a*(1-l[...,None])+np.clip(f,0,255)*l[...,None];o=Image.fromarray(np.clip(a,0,255).astype(np.uint8))
    if links:o=o.transpose(Image.FLIP_LEFT_RIGHT);m=m.transpose(Image.FLIP_LEFT_RIGHT)
    z.im.paste(o,(int(cx*S-w/2),int(unten*S-h)),m);z.d=ImageDraw.Draw(z.im);return h/S
def kolben(z,x,y,s,c='#e9e2d0',d='#22252a'):
    z.r(x-s*.5,y,x+s*.5,y+s*.95,c,s*.06)
    for i in range(3):z.r(x-s*.5,y+s*(.12+.11*i),x+s*.5,y+s*(.16+.11*i),d)
    z.e(x,y+s*.66,s*.13,s*.13,d);z.p([(x-s*.09,y+s*.7),(x+s*.09,y+s*.7),(x+s*.13,y+s*1.75),(x-s*.13,y+s*1.75)],c);z.e(x,y+s*1.85,s*.27,s*.27,c);z.e(x,y+s*1.85,s*.15,s*.15,d)
def zahnrad(z,x,y,r,c,n=14):z.p([(x+math.cos(a)*q,y+math.sin(a)*q) for i in range(n*4) for a,q in[(i*math.pi/(2*n),r if (i//2)%2 else r*.84)]],c)
# ---------------------------------------------------------------- Shop: Plakate (420x594, eigene Entwuerfe)
PW,PH=420,594
@bild('p_liebe',PW,PH)
def _(z):
    w,h=PW,PH;z.r(0,0,w,h,'#f0dcae');cx,cy=w/2,h*.56
    for i,c in enumerate(('#d8452b','#e8842c','#f0b440')):
        for k in range(24):
            if k%3!=i:continue
            a0,a1=k*math.pi/12,(k+1)*math.pi/12;z.p([(cx,cy),(cx+700*math.cos(a0),cy+700*math.sin(a0)),(cx+700*math.cos(a1),cy+700*math.sin(a1))],c)
    z.e(cx,cy,172,172,'#f0dcae');z.e(cx,cy,158,158,'#1f3a4a');moped(z,cx,cy+118,372,'#d8452b');z.r(0,0,w,132,'#1f3a4a');z.t(cx,50,'ZWEITAKT','k',68,'#f0dcae',mw=w-44);z.t(cx,103,'EINE LIEBE, EIN GERÄUSCH','b',20,'#f0b440',mw=w-60,sp=1);z.r(0,h-64,w,h,'#1f3a4a');z.t(cx,h-32,'seit immer · für immer','b',22,'#f0dcae');z.korn(5,1,.10)
@bild('p_land',PW,PH)
def _(z):
    w,h=PW,PH;z.verlauf(0,h*.55,'#f6b25a','#f8e2b0');z.e(w*.70,h*.30,52,52,'#fff3d0')
    for k,(c,b,a) in enumerate((('#a7a27a',.40,26),('#7f8f5c',.47,34),('#5c7a48',.55,30),('#3f5f3c',.66,22))):z.p([(0,h)]+[(x,h*b+a*math.sin(x*.012*(1+k*.4)+k*2.1)+a*.4*math.sin(x*.03+k)) for x in range(0,w+1,6)]+[(w,h)],c)
    z.p([(w*.50,h*.60),(w*.53,h*.60),(w*1.06,h*1.01),(w*.12,h*1.01)],'#4a4a4e')
    for i in range(6):t=i/6;y=h*(.62+.38*t**1.5);z.p([(w*.522-1-5*t,y),(w*.522+1+5*t,y),(w*.53+2+8*t,y+8+22*t),(w*.53-2-8*t,y+8+22*t)],'#f3e6c4')
    moped(z,w*.46,h*.90,330,'#2f7f86',links=True);z.t(w/2,54,'NUR NOCH','x',34,'#7a2f16');z.t(w/2,104,'EINE RUNDE','k',62,'#7a2f16',mw=w-50);z.t(w/2,h-24,'Heckengäu · Hügel · Heimweg','b',19,'#f8e2b0');z.korn(5,2,.08)
@bild('p_gemisch',PW,PH)
def _(z):
    w,h=PW,PH;z.r(0,0,w,h,'#16494b');z.r(18,18,w-18,h-18,None,6,'#e9dcb8',3);z.t(w/2,64,'DAS GEMISCH','k',46,'#e9dcb8',mw=w-80);P=[(w/2+math.sin(a)*(1-math.cos(a))*.62*118,h*.50-math.cos(a)*142+18) for a in np.linspace(0,2*math.pi,80)];z.p(P,'#e8a52c');z.p([(w/2-(w/2-x)*.55-22,h*.53-(h*.53-y)*.55+18) for x,y in P[40:]],'#f5cf74');z.t(w/2,h*.565,'1:50','k',66,'#16494b');z.t(w/2,h*.80,'49 Teile Benzin.','b',28,'#e9dcb8');z.t(w/2,h*.855,'1 Teil Öl.','b',28,'#e9dcb8');z.t(w/2,h*.92,'0 Teile Langeweile.','k',26,'#e8a52c');z.korn(5,3,.10)
@bild('p_treffen',PW,PH)
def _(z):
    w,h=PW,PH;z.r(0,0,w,h,'#c93a24');z.p([(0,h*.40),(w,h*.20),(w,h*.72),(0,h*.92)],'#f4e7c8');z.t(28,54,'MOPED','k',74,'#f4e7c8','lm');z.t(28,122,'TREFFEN','k',74,'#1d1d1f','lm',mw=w-50);moped(z,w*.52,h*.765,380,'#e0a326');z.r(24,h*.845,w-24,h*.965,'#1d1d1f',8);z.t(w/2,h*.88,'JEDEN SONNTAG · 11 UHR','x',24,'#f4e7c8',mw=w-80);z.t(w/2,h*.932,'MARKTPLATZ HEIMSHEIM','x',22,'#e0a326',mw=w-80);z.korn(5,4,.08)
@bild('p_kolben',PW,PH)
def _(z):
    w,h=PW,PH;z.r(0,0,w,h,'#23272c')
    for i in range(9):z.bogen(w/2,h*.44,70+i*34,0,360,'#2e343b',9)
    kolben(z,w/2,h*.20,150,'#e9e2d0','#23272c');z.t(w/2,h*.80,'HERZSTÜCK','k',58,'#ff7a1a',mw=w-50);z.t(w/2,h*.875,'Rauf. Runter. Glücklich.','b',24,'#e9e2d0');z.t(w/2,54,'50 ccm','x',30,'#8b949c');z.korn(4,5)
@bild('p_helm',PW,PH)
def _(z):
    w,h=PW,PH;z.r(0,0,w,h,'#e7b52f');cx,cy=w*.5,h*.43;z.e(cx,cy,150,150,'#1e2023');z.r(cx-150,cy,cx+150,cy+84,'#1e2023',26);z.p([(cx+6,cy-44),(cx+165,cy-44),(cx+165,cy+40),(cx+26,cy+40)],'#f3ead2');z.p([(cx+22,cy-30),(cx+152,cy-30),(cx+152,cy+26),(cx+38,cy+26)],'#5b8f9c');z.bogen(cx,cy,132,190,305,'#d8452b',16);z.bogen(cx,cy,112,190,300,'#f3ead2',8);z.t(w/2,h*.76,'HELM AUF.','k',66,'#1e2023',mw=w-50);z.t(w/2,h*.85,'Der Kopf ist kein Ersatzteil.','b',25,'#1e2023',mw=w-50);z.t(w/2,46,'ZWEIRAD-HÄNDLER RÄT','b',20,'#1e2023',sp=2);z.korn(5,6,.07)
@bild('p_tacho',PW,PH)
def _(z):
    w,h=PW,PH;z.r(0,0,w,h,'#ece2ca');cx,cy=w/2,h*.43;z.e(cx,cy,164,164,'#1c2b33');z.e(cx,cy,150,150,'#f6f0df')
    for i in range(0,101,5):
        a=math.radians(140+260*i/100);r=132 if i%10 else 120;z.l([(cx+math.cos(a)*142,cy+math.sin(a)*142),(cx+math.cos(a)*r,cy+math.sin(a)*r)],'#1c2b33' if i<60 else '#d23b22',5 if i%10==0 else 2)
        if i%20==0:z.t(cx+math.cos(a)*98,cy+math.sin(a)*98,str(i),'x',26,'#1c2b33' if i<60 else '#d23b22')
    a=math.radians(140+260*.63);z.p([(cx+math.cos(a)*124,cy+math.sin(a)*124),(cx+math.cos(a+1.57)*8,cy+math.sin(a+1.57)*8),(cx-math.cos(a)*26,cy-math.sin(a)*26),(cx+math.cos(a-1.57)*8,cy+math.sin(a-1.57)*8)],'#d23b22');z.e(cx,cy,17,17,'#1c2b33');z.t(cx,cy+62,'km/h','b',20,'#1c2b33');z.t(w/2,h*.80,'60 REICHT.','k',62,'#1c2b33',mw=w-50);z.t(w/2,h*.88,'(meistens)','b',28,'#d23b22');z.korn(5,7,.10)
@bild('p_nacht',PW,PH)
def _(z):
    w,h=PW,PH;z.verlauf(0,h,'#15112e','#5b2a5e');r=random.Random(4)
    for _ in range(90):q=r.uniform(.6,1.8);z.e(r.uniform(0,w),r.uniform(0,h*.55),q,q,'#d9cfe8')
    for k,(c,b) in enumerate((('#2b1c46',.60),('#1a1230',.68))):
        x=0
        while x<w:q=r.uniform(26,58);t=r.uniform(20,64);y=h*b-t;z.p([(x,h),(x,y),(x+q/2,y-q*.45),(x+q,y),(x+q,h)],c);[z.r(x+q*.25+i*13,y+12,x+q*.25+i*13+7,y+22,'#f2b84a') for i in range(int(q//20)) if r.random()<.6 and k];x+=q
    z.r(0,h*.80,w,h,'#0f0b1e');z.p([(w*.20,h*.69),(-40,h*.60),(-40,h*.86)],'#8a6a5e');moped(z,w*.56,h*.845,350,'#ff4d6d',links=True);z.t(w/2,60,'NACHTSCHICHT','k',50,'#ffd166',mw=w-46);z.t(w/2,h-44,'Licht an. Welt aus.','b',26,'#f2e6ff');z.korn(4,8)
# ---------------------------------------------------------------- Shop: Schilder
def schild(n,w,h,bg,t,c='#ffffff',f='x',px=.5,rand=None,sp=0,unter=None,uc=None):
    @bild(n,w,h)
    def _(z):
        z.r(0,0,w,h,bg)
        if rand:z.r(h*.06,h*.06,w-h*.06,h*.94,None,h*.10,rand,max(2,h*.03))
        if unter:z.t(w/2,h*.38,t,f,h*px,c,mw=w*.88,sp=sp);z.t(w/2,h*.76,unter,'b',h*.20,uc or c,mw=w*.88)
        else:z.t(w/2,h*.52,t,f,h*px,c,mw=w*.88,sp=sp)
OR_='#ff6a1a';DK='#202327';CR_='#f1e7d0'
schild('s_teile',420,96,DK,'TEILE & TUNING',CR_,'k',.46,OR_);schild('s_kasse',300,96,DK,'KASSE',CR_,'k',.50,OR_);schild('s_werkstatt',420,96,DK,'WERKSTATT',CR_,'k',.48,OR_);schild('s_gebraucht',420,96,'#7a3a1c','GEBRAUCHT, GEPFLEGT',CR_,'k',.40,CR_)
schild('s_probe',520,170,OR_,'PROBEFAHRT','#ffffff','k',.40,'#ffffff',unter='2 Minuten · gratis · einfach fragen');schild('s_anmelden',520,170,'#1d4f8c','ANMELDEN?','#ffffff','k',.40,'#ffffff',unter='Kennzeichen machen wir gleich mit.');schild('s_ankauf',520,170,'#2f6b45','WIR KAUFEN DEIN ALTES','#ffffff','k',.32,'#ffffff',unter='Auch wenn es nicht mehr läuft.')
schild('s_buero',240,72,DK,'BÜRO',CR_,'x',.5);schild('s_kaffee',300,84,CR_,'Kaffee geht aufs Haus','#5b3520','x',.40);schild('s_schritt',420,84,'#f2c230','Bitte Schritt fahren!','#1c1c1c','x',.46);schild('s_rein',420,84,DK,'Einfach reinfahren','#ffd27a','x',.44)
@bild('s_offen',360,200)
def _(z):
    w,h=360,200;z.r(0,0,w,h,'#12100f');z.r(12,12,w-12,h-12,None,26,'#ff5a2a',7);z.r(20,20,w-20,h-20,None,20,'#7a2410',2);z.t(w/2,h*.47,'OFFEN','k',84,'#ffb58a',mw=w*.8);z.t(w/2,h*.80,'komm rein','b',26,'#6fd3ff')
@bild('s_zeiten',260,340)
def _(z):
    w,h=260,340;z.r(0,0,w,h,CR_);z.r(0,0,w,64,DK);z.t(w/2,33,'GEÖFFNET','k',32,CR_)
    for i,(a,b_) in enumerate((('Mo – Fr','9 – 18.30'),('Samstag','9 – 16'),('Sonntag','nur gucken'))):z.t(22,108+i*50,a,'s',24,DK,'lm');z.t(w-22,108+i*50,b_,'x',24,DK,'rm')
    z.l([(22,252),(w-22,252)],OR_,3);z.t(w/2,282,'Klingeln hilft auch.','b',20,'#6b5a48');z.t(w/2,312,'Zweirad-Händler, Finkenweg','m',15,'#6b5a48')
@bild('s_mural',900,520)
def _(z):
    w,h=900,520;z.r(0,0,w,h,'#26323a');cx=w*.5
    for i,c in enumerate(('#c93a24','#e07a28','#efb23c','#f1e7d0')):z.bogen(cx,h*.90,330-i*34,180,360,c,30)
    z.r(0,h*.90,w,h,'#1b242a');moped(z,cx,h*.915,560,'#d7472c');z.t(cx,48,'ZWEIRÄDER AUS HEIMSHEIM','k',44,'#f1e7d0',mw=w*.8,sp=2);z.t(cx,h*.955,'GEBAUT ZUM FAHREN','x',26,'#efb23c',sp=6);z.korn(5,9,.12)
@bild('s_fahne',240,560)
def _(z):
    w,h=240,560;z.r(0,0,w,h,'#d2452a');z.p([(0,h*.62),(w,h*.50),(w,h*.60),(0,h*.72)],'#f1e7d0');z.p([(0,h*.73),(w,h*.61),(w,h*.645),(0,h*.765)],'#efb23c');z.r(0,h*.86,w,h,'#26323a');z.t(w/2,74,'ZWEI','k',84,'#f1e7d0',mw=w*.86);z.t(w/2,154,'RAD','k',94,'#f1e7d0',mw=w*.86);moped(z,w/2,h*.575,226,'#efb23c');z.t(w/2,h*.93,'HÄNDLER','k',40,'#f1e7d0',mw=w*.84)
@bild('s_fahne2',240,560)
def _(z):
    w,h=240,560;z.r(0,0,w,h,'#26323a');z.t(w/2,70,'PROBE','k',56,'#f1e7d0',mw=w*.86);z.t(w/2,128,'FAHRT','k',60,'#efb23c',mw=w*.86);zahnrad(z,w/2,h*.50,96,'#d2452a',12);z.e(w/2,h*.50,66,66,'#26323a');z.t(w/2,h*.485,'2','k',90,'#f1e7d0');z.t(w/2,h*.565,'MIN','x',22,'#efb23c');z.r(0,h*.80,w,h,'#d2452a');z.t(w/2,h*.86,'gratis','k',46,'#f1e7d0');z.t(w/2,h*.93,'jeden Tag','b',24,'#f1e7d0')
@bild('s_werkzeug',900,420)
def _(z):
    """Lochwand mit Werkzeugumrissen (Werkbank-Ecke)"""
    w,h=900,420;r=random.Random(3);z.r(0,0,w,h,'#c9bda4')
    for x in range(12,w,20):
        for y in range(12,h,20):z.e(x,y,2.1,2.1,'#6f6552')
    def schl(x,y,l,b,a,c='#aeb4b9'):
        co,si=math.cos(a),math.sin(a);T=lambda u,v:(x+u*co-v*si,y+u*si+v*co);z.p([T(-l/2,-b/2),T(l/2,-b/2),T(l/2,b/2),T(-l/2,b/2)],c)
        for s in(-1,1):
            P=[T(s*l/2+math.cos(q)*b*1.15,math.sin(q)*b*1.15) for q in np.linspace(0,6.28,20)];z.p(P,c);z.p([T(s*(l/2+b*.2),-b*.45),T(s*(l/2+b*1.5),-b*.55),T(s*(l/2+b*1.5),b*.55),T(s*(l/2+b*.2),b*.45)],'#c9bda4')
    for i in range(11):
        x=60+i*34;l=90+i*13;z.p([(x+4,60+4),(x+4+9,64),(x+9+4,64+l),(x+4,64+l)],'#8d826c');schl(x+4,60+l/2,l,11+i*.5,math.pi/2)
    for i in range(7):
        x=480+i*42;c=('#d2452a','#efb23c','#2f7f86','#26323a')[i%4];z.r(x-7,60,x+7,140,c,5);z.r(x-2.4,140,x+2.4,215+i*4,'#c3c8cc')
    for i in range(3):x=80+i*110;z.r(x-9,290,x+9,392,'#8a5a30',6);z.r(x-34,268,x+34,300,'#5b6166' if i else '#2b2d30',5)
    for i in range(4):x=430+i*90;z.e(x,330,34,34,'#53585d');z.e(x,330,25,25,'#c9bda4');z.r(x-5,362,x+5,404,'#d2452a',4)
    z.r(800,60,872,220,'#d2452a',8);z.r(808,72,864,120,'#f1e7d0',4);z.t(836,96,'1/2"','x',18,DK);[z.e(818+(i%3)*18,146+(i//3)*22,7,7,'#c3c8cc') for i in range(9)];z.korn(4,10)
@bild('s_bildschirm',640,360)
def _(z):
    w,h=640,360;z.verlauf(0,h,'#0f2230','#1d4457');z.p([(w*.52,0),(w,0),(w,h),(w*.36,h)],'#d2452a');z.p([(w*.50,0),(w*.52,0),(w*.36,h),(w*.34,h)],'#efb23c');moped(z,w*.66,h*.86,400,'#f1e7d0');z.t(28,56,'NEU IM LADEN','x',26,'#efb23c','lm');z.t(28,112,'AUSSUCHEN.','k',44,'#ffffff','lm',mw=w*.40);z.t(28,162,'FAHREN.','k',44,'#ffffff','lm');z.t(28,212,'MITNEHMEN.','k',44,'#ffffff','lm',mw=w*.40);z.r(28,h-92,220,h-40,'#ffffff',10);z.t(124,h-66,'Frag nach!','x',26,'#0f2230')
@bild('s_kassenbild',240,170)
def _(z):
    w,h=240,170;z.r(0,0,w,h,'#eef2f4');z.r(0,0,w,30,'#1d4457');z.t(10,15,'Kasse 1','b',16,'#ffffff','lm');[(z.r(10,42+i*22,140,58+i*22,'#ffffff',3,'#c8d0d6'),z.t(16,50+i*22,t,'m',12,DK,'lm')) for i,t in enumerate(('Moped','Helm','Öl 1 l','Kaffee'))];[z.r(152+(i%3)*28,42+(i//3)*28,176+(i%3)*28,66+(i//3)*28,('#d2452a','#efb23c','#3a7f4e','#8aa0ac')[i%4],4) for i in range(9)];z.r(10,136,230,162,'#3a7f4e',5);z.t(120,149,'BEZAHLEN','x',16)
@bild('s_kasten',480,360)
def _(z):
    """Etiketten fuer Teilekartons: 4x3"""
    r=random.Random(5);N=('KOLBEN 50','KETTE 428','KERZE','DICHTSATZ','VERGASER 19','BOWDENZUG','BREMSBACKEN','RITZEL 16','SCHLAUCH 2.75','LAGER 6303','ZÜNDSPULE','GRIFFE')
    for i,t in enumerate(N):
        x,y=(i%4)*120,(i//4)*120;c=('#c2935c','#b98852','#d8d3c6','#c2935c','#d2452a','#2f6f86')[r.randrange(6)];z.r(x,y,x+120,y+120,c);z.r(x+16,y+30,x+104,y+82,'#f6f1e4');z.t(x+60,y+49,t,'k',15,DK,mw=80);z.r(x+22,y+62,x+98,y+76,'#f6f1e4');[z.r(x+24+j*4,y+63,x+24+j*4+r.choice((1,2,3)),y+76,DK) for j in range(18)];z.r(x+56,y,x+64,y+22,'#e3cfa2')
@bild('s_boden',360,360)
def _(z):
    """Emblem fuer den Hallenboden"""
    w=360;z.r(0,0,w,w,'#a7a9a8');z.e(180,180,172,172,'#26282b');z.e(180,180,158,158,'#a7a9a8');zahnrad(z,180,180,140,'#d2452a',18);z.e(180,180,98,98,'#26282b');kolben(z,180,112,64,'#f1e7d0','#26282b')
# ---------------------------------------------------------------- EDEKA (Schrift als schlichter Text, kein Firmenzeichen)
BLAU='#1f4f9e';GELB='#fce000'
schild('e_name',640,150,BLAU,'EDEKA',GELB,'k',.66,sp=6);schild('e_pfand',420,110,BLAU,'PFANDRAUM',GELB,'x',.44);schild('e_wagen',420,96,BLAU,'Einkaufswagen','#ffffff','x',.44);schild('e_ein',300,96,'#2f8a4a','Eingang','#ffffff','x',.5);schild('e_aus',300,96,'#8c9399','Ausgang','#ffffff','x',.5);schild('e_liefer',480,110,'#ffffff','ANLIEFERUNG','#202327','k',.44,'#202327',unter=None);schild('e_kunden',340,170,'#ffffff','Parken für Kunden','#1c1c1c','x',.22,BLAU,unter='90 Minuten mit Parkscheibe');schild('e_rad',220,96,BLAU,'Fahrräder','#ffffff','x',.44)
for k_,t_ in enumerate(('OBST & GEMÜSE','BROT & BRÖTCHEN','GETRÄNKE','MOLKEREI','TIEFKÜHLKOST','SÜSSES & SALZIGES')):schild(f'e_gang{k_}',420,88,('#4f9a3a','#b5782c','#2f7fb0','#4b8fc7','#5aa7c9','#b8433a')[k_],t_,'#ffffff','k',.42)
for k_ in range(4):schild(f'e_kasse{k_}',90,110,GELB if k_<2 else '#c9ced2',str(k_+1),BLAU,'k',.66)
@bild('e_zeiten',240,330)
def _(z):
    w,h=240,330;z.r(0,0,w,h,'#ffffff');z.r(0,0,w,70,BLAU);z.t(w/2,36,'GEÖFFNET','k',32,GELB)
    for i,(a,b_) in enumerate((('Montag','bis'),('Samstag',''),('7 – 21','Uhr'))):z.t(w/2,(118,158,222)[i],('Montag bis','Samstag','7 – 21 Uhr')[i],'x' if i<2 else 'k',(26,26,40)[i],'#22262b',mw=w-40)
    z.t(w/2,286,'Sonntags zu','b',22,'#7a828a')
def frucht(z,x,y,s,a):
    if a=='apfel':z.e(x-s*.22,y,s*.42,s*.46,'#cf2f26');z.e(x+s*.22,y,s*.42,s*.46,'#d93a2c');z.e(x-s*.28,y-s*.16,s*.12,s*.10,'#ef8d7c');z.l([(x,y-s*.36),(x+s*.06,y-s*.66)],'#5b3a1e',s*.07);z.p([(x+s*.05,y-s*.52),(x+s*.30,y-s*.76),(x+s*.44,y-s*.56),(x+s*.20,y-s*.44)],'#4f9a3a')
    if a=='brezel':
        t=np.linspace(0,1,60);P=[(x+s*.62*math.sin(2*math.pi*q-.0)*(1-.18*math.cos(4*math.pi*q)),y-s*.05-s*.42*math.cos(2*math.pi*q)*(1.0)) for q in t];z.l(P,'#8a4a1c',s*.20);z.l(P,'#b9702c',s*.12);z.l([(x-s*.10,y+s*.33),(x+s*.34,y-s*.30)],'#8a4a1c',s*.15);z.l([(x+s*.10,y+s*.33),(x-s*.34,y-s*.30)],'#8a4a1c',s*.15);z.l([(x-s*.10,y+s*.33),(x+s*.34,y-s*.30)],'#b9702c',s*.09);z.l([(x+s*.10,y+s*.33),(x-s*.34,y-s*.30)],'#b9702c',s*.09);r=random.Random(1);[z.r(x+q-2,y+v-2,x+q+2,y+v+2,'#fff8ea') for q,v in((r.uniform(-.5,.5)*s,r.uniform(.28,.42)*s) for _ in range(14))]
    if a=='kaese':z.p([(x-s*.7,y+s*.05),(x+s*.6,y-s*.38),(x+s*.7,y+s*.05)],'#f7d774');z.p([(x-s*.7,y+s*.05),(x+s*.7,y+s*.05),(x+s*.7,y+s*.5),(x-s*.7,y+s*.5)],'#eebb3a');[z.e(x+q*s,y+v*s,r_*s,r_*s*.9,'#d79d22') for q,v,r_ in((-.35,.26,.10),(.05,.34,.07),(.35,.22,.12),(.55,.40,.06))]
    if a=='kaffee':z.r(x-s*.42,y-s*.25,x+s*.30,y+s*.42,'#f6f1e6',s*.12);z.bogen(x+s*.34,y+s*.06,s*.20,-90,90,'#f6f1e6',s*.09);z.e(x-s*.06,y-s*.22,s*.34,s*.09,'#5b3520');[z.l([(x+q*s+math.sin(v*6)*s*.04,y-s*(.36+v*.34)) for v in np.linspace(0,1,14)],'#d9cbb8',s*.045) for q in(-.18,0,.18)]
for k_,(a_,t_,u_,p_,c_) in enumerate((('apfel','Äpfel vom Bodensee','1 kg','1,99','#dff0d2'),('brezel','Butterbrezel','frisch vom Blech','1,29','#f6e3c4'),('kaese','Bergkäse am Stück','100 g','1,79','#fdf0c2'),('kaffee','Kaffee zum Mitnehmen','großer Becher','1,90','#e7d6c4'))):
    @bild(f'e_plakat{k_}',360,500)
    def _(z,a_=a_,t_=t_,u_=u_,p_=p_,c_=c_):
        w,h=360,500;z.r(0,0,w,h,c_);z.r(0,0,w,60,BLAU);z.t(w/2,31,'DIESE WOCHE','k',28,GELB);z.e(w/2,h*.40,136,122,'#ffffff');frucht(z,w/2,h*.40,150,a_);z.t(w/2,h*.70,t_,'x',30,'#20242a',mw=w-36);z.t(w/2,h*.76,u_,'m',20,'#5b626a');z.r(w*.16,h*.81,w*.84,h*.96,GELB,14);z.t(w/2,h*.887,p_+' €','k',56,'#c4261d',mw=w*.6)
def ware(n,w,h,reihen,seed,art):
    """Regalfront voller Packungen (erfundene, namenlose Ware)"""
    @bild(n,w,h)
    def _(z):
        r=random.Random(seed);z.r(0,0,w,h,'#2b2d30');H=h/reihen;P=('#c8332b','#e3b02e','#2f6fb0','#3f8f4c','#e8e4da','#7a4aa0','#d9772b','#8a5a36','#f0d9a8','#49a3a8','#d25b86','#22384f')
        if art=='molk':P=('#eef3f6','#dfeaf2','#4b8fc7','#f4f0e2','#8fc3dd','#e9c7cf','#cfe3c4','#2f6fb0')
        if art=='brot':P=('#b9793a','#8f5526','#cf9a55','#a8662c','#d8b47c')
        for j in range(reihen):
            y1=(j+1)*H-H*.13;z.r(0,j*H,w,y1,('#3c3f43','#4a3a2c')[art=='brot']);x=2
            while x<w-6:
                a=r.randrange(4) if art not in('getraenk','brot') else (4 if art=='getraenk' else 5);b_=r.uniform(.24,.50)*H if a!=4 else H*.24;q=r.uniform(.55,.80)*H;c=r.choice(P);c2=r.choice(P);n_=r.choice((2,3,4))
                for _ in range(n_):
                    if x+b_>w:break
                    if a in(0,1):z.r(x,y1-q,x+b_-1.5,y1,c,2);z.r(x+b_*.14,y1-q*.80,x+b_*.80,y1-q*.42,c2,3);z.r(x+b_*.2,y1-q*.70,x+b_*.72,y1-q*.62,'#ffffff');z.r(x+b_*.2,y1-q*.30,x+b_*.6,y1-q*.25,'#ffffff');z.r(x+b_*.88,y1-q,x+b_-1.5,y1,'#00000'+'0')
                    elif a==2:z.r(x,y1-q*.72,x+b_-1.5,y1,c,4);z.r(x+1,y1-q*.76,x+b_-2.5,y1-q*.66,'#d9dde0',2);z.r(x,y1-q*.52,x+b_-1.5,y1-q*.18,c2);z.e(x+b_*.46,y1-q*.35,b_*.22,q*.11,'#ffffff')
                    elif a==3:z.p([(x+1,y1),(x+b_-2,y1),(x+b_-3,y1-q*.9),(x+2,y1-q*.9)],c);z.r(x+b_*.18,y1-q*.72,x+b_*.76,y1-q*.30,c2,5);z.r(x+2,y1-q*.94,x+b_-3,y1-q*.88,'#ffffff')
                    elif a==4:c3=r.choice(('#5b2f18','#3f7f3f','#b9d7e4','#d98a2a','#c33a2a'));z.r(x+b_*.08,y1-q*.72,x+b_*.86,y1,c3,4);z.p([(x+b_*.10,y1-q*.70),(x+b_*.84,y1-q*.70),(x+b_*.60,y1-q*.94),(x+b_*.34,y1-q*.94)],c3);z.r(x+b_*.32,y1-q*1.02,x+b_*.62,y1-q*.92,c2,2);z.r(x+b_*.08,y1-q*.52,x+b_*.86,y1-q*.24,c)
                    else:z.e(x+b_*.5,y1-q*.24,b_*.52,q*.26,c);z.e(x+b_*.45,y1-q*.32,b_*.36,q*.12,c2);[z.l([(x+b_*(.25+.2*i),y1-q*.40),(x+b_*(.35+.2*i),y1-q*.20)],'#e8cfa0',1.6) for i in range(3)]
                    x+=b_+.6
                x+=r.uniform(0,3)
            z.r(0,y1,w,(j+1)*H,'#d9dcde');z.r(0,y1,w,y1+1.4,'#8c9196')
            for i in range(int(w/26)):
                u=i*26+r.uniform(2,8);z.r(u,y1+H*.03,u+17,(j+1)*H-H*.02,GELB if r.random()<.22 else '#ffffff',1);z.r(u+3,y1+H*.055,u+13,y1+H*.09,'#30343a')
for i_,(a_,s_) in enumerate((('misch',1),('misch',2),('misch',3),('molk',4),('getraenk',5),('brot',6))):ware(f'e_ware{i_}',512,384,5 if a_!='getraenk' else 4,s_,a_)
@bild('weiss',32,32)
def _(z):z.r(0,0,32,32,'#ffffff')
def bauen(N=4096):
    P=sorted(B.items(),key=lambda q:(-q[1][1],-q[1][0]));K=lambda n:1.22 if n.startswith(('p_','s_mural','s_bildschirm')) else .92
    NH=2560;im=Image.new('RGB',(N,NH),'#808080');reg={};g=6;sky=[(0,0,N)];mx=0                 # Umriss-Packer: [(x,y,breite)]
    for n,(w,h,fn) in P:
        W_,H_=int(w*K(n))//4*4,int(h*K(n))//4*4;bw,bh=W_+2*g,H_+2*g;best=None
        for i in range(len(sky)):
            x0=sky[i][0]
            if x0+bw>N:continue
            y=0;j=i;r_=bw
            while r_>0:y=max(y,sky[j][1]);r_-=sky[j][2];j+=1
            if best is None or y<best[1]:best=(x0,y)
        x,y=best;assert y+bh<=NH,'Atlas voll bei '+n;q=[]
        for a,b_,c in sky:
            if a+c<=x or a>=x+bw:q.append((a,b_,c));continue
            if a<x:q.append((a,b_,x-a))
            if a+c>x+bw:q.append((x+bw,b_,a+c-x-bw))
        sky=sorted(q+[(x,y+bh,bw)]);mx=max(mx,y+bh)
        z=Z(w,h);fn(z);t=z.im.resize((W_,H_),Image.LANCZOS);r=t.resize((bw,bh));r.paste(t,(g,g));im.paste(r,(x,y));reg[n]=[round((x+g)/N,6),round((y+g)/NH,6),round((x+g+W_)/N,6),round((y+g+H_)/NH,6),round(w/h,4)]
    im.save(OUT+'/shop_bilder.png',optimize=True);json.dump(reg,open(OUT+'/shop_bilder.json','w'));print(len(reg),'Bilder, Fuellung %.2f'%(mx/NH),'%.1f MB'%(os.path.getsize(OUT+'/shop_bilder.png')/1e6))
    p=OUT+'/shop_bilder.png.import'
    if not os.path.exists(p):open(p,'w').write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/models/wahrzeichen/shop_bilder.png"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\ncompress/normal_map=0\nmipmaps/generate=true\nmipmaps/limit=-1\nroughness/mode=0\nprocess/fix_alpha_border=true\nprocess/size_limit=0\ndetect_3d/compress_to=0\n')
if __name__=='__main__':bauen()
