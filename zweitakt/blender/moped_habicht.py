#!/usr/bin/env python3
"""SIMSON HABICHT SR4-4 – baut auf moped_star.py auf (gleicher Rahmen, gleiches Heck, gleicher Motor); eigen sind nur die getauschten Bloecke:
grosser kantiger Tank bis an die Bank, zweites Rahmenrohr, lange Bank, verchromte Federbeine, Beifahrerrasten am Rahmen, Zuendspule, Schmutzfaenger, Typschild, Abziehbilder.
  python3 blender/moped_habicht.py [--bild=v34,heck] [--v=slot:variante] [--loecher]     |  python3 blender/moped_habicht.py --dekor   (nur tex/dekor_habicht.png; wird beim Backen sonst mitgemalt)
Masse aus entzerrten Fotos, FOTOKOORDINATEN wie moped_star.py."""
import os,sys,functools
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_star import *
import moped_star as T
abschnitt=abschnitte(__file__)
# ================================================================ Tank: kantiger Umriss, senkrechter Knick vor den Knien, Schweissnaht unten, vorn im Lampengehaeuse
TH=fillet([(-151,708),(-122,792),(-80,829),(91,853),(238,866),(300,832),(325,742),(320,692),(280,660),(238,641),(116,613),(-40,622),(-118,654)],[30,30,46,400,44,50,60,34,44,90,90,90,34],6,True)
_kn=glatt([600,641,686,749,812,870],[92,109,124,129,124,112])
def tank_f(x,y,z):
    X=np.abs(x);k=s_poly(y+X*0,z+X*X*.0009*sstep(770,840,z),TH);c=y-_kn(z);b=4.5*((z-738)/90.)**2;v=X-(114.5-.00052*np.maximum(c,0)**2)+b;h=X-(114.5+np.minimum(c,0)*.105-.00016*np.minimum(c,0)**2)+b
    return rmax(rmax(v,h,5),k,29)
@abschnitt
def tank(q=0):
    g=sdf_geo(tank_f,(-124,-158,606),(124,332,872),2.8,tris=6400);p=P((g,'lack2',None));p+=tankdeckel(122,856.,33)
    y=np.linspace(-104,268,44);u=TH[(TH[:,1]<700)&(TH[:,0]>-135)&(TH[:,0]<290)];u=u[np.argsort(u[:,0])];z=np.interp(y,u[:,0],u[:,1])+10
    for s in(1,-1):
        x=S.surf_x(tank_f,y,z,20,130);p.add(tube(np.stack([s*(x-.5),y,z],1),1.9,6,caps='round'),'lack2')                                # Schweissnaht
    p+=benzinhahn(112,612,(-8,24,506))
    for s in(1,-1):p.add(ext(fillet([(228,618),(262,630),(258,662),(226,656)],6,20,True),-2,2,.8).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*25,0,0)),'lack2');p+=onx(bolt(8,13,6),(s*27,245,631),s)      # Haltelasche
    return p
# ================================================================ Sitzbank: lang, hinten hoeher, beruehrt den Tank
BKH=fillet([(-140,789),(-163,804),(-251,800),(-378,802),(-474,811),(-570,820),(-678,824),(-737,819),(-757,803),(-751,745),(-742,703),(-574,703),(-381,694),(-245,694),(-160,722),(-140,762)],[14,24,90,120,120,120,90,26,16,40,12,90,90,60,30,30],10,True)
_bh=glatt([-760,-720,-640,-480,-340,-240,-170,-136],[108,119,124,125,119,107,93,82]);_zo=glatt([-760,-660,-560,-460,-370,-250,-140],[823,824,820,811,803,800,800])
def bank_hf(x,y,z):return T.bank_f(x,y,z,BKH,_bh,_zo(y))
@abschnitt
def bank(q=0):return sitzbank(bank_hf,-140,-757,694,(-455,-486),zc=742.)
# ================================================================ Anbauten: Rahmenrohr zum Tank, Zuendspule, Rastenrohre, Schmutzfaenger, Typschild
TYP=(-366,660)
def beifahrerrohr(s):
    """gebogenes Rohr vom Koerper hinter dem Deckel nach unten, Gummiraste am Ende (fest am Rahmen)"""
    p=P();x=float(S.surf_x(heck_f,-322,534,10,120)[0]);R=aim((s,0,.12));p.add(tube([V3([s*(x-2),-318,537]),V3([s*(x+15),-327,532]),V3([s*113,-358,508]),V3([s*113,-404,476]),V3([s*113,-425,403]),V3([s*113,-453,303])],8.5,14,fil=[0,10,26,34,60,0]),'lack')
    p.add(lathe([(0,-3),(17,-3),(17,1.8),(14,4),(0,4)],26,.8).xf(R,(s*x,-319,536)),'lack');h=V3([s*113,-454,298]);p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,h+[s*4,0,-2],(15,13,17),4),-s_box(x,y,z,h+[s*8,0,-4],(12,40,11),4),1),h-[24,16,24],h+[24,16,24],2.,tris=520),'lack')
    p+=bolt(8,13,6).xf(t=h+[s*10,0,15]);p+=footpeg(82).xf(aim((s,0,.04)),h+[s*12,0,-4]);return p
def zuendspule():
    p=P();c=V3([31,262,611.]);d=unit((0,.93,.37));R=aim(d);p.add(lathe([(0,-34),(16.5,-34),(18.5,-32),(18.5,-14),(17.8,-13),(17.8,-10),(18.5,-9),(18.5,30),(17,33),(0,33)],30,.8).xf(R,c),'alu');p.add(rev(fillet([(18,-33),(18,-40),(10,-46),(8,-62),(0,-62)],[0,3,4,2,0],20),26).xf(R,c),'schwarz')
    for t in(-3,16):p.add(lathe([(18.4,-5),(20.4,-5),(20.4,5),(18.4,5)],30,.6).xf(R,c+d*t),'stahl')
    a=c+d*6;p.add(tube([a+[-6,0,17],a+[-14,0,30],a+[-31,0,44]],[(0,5),(1,5)],10,fil=8),'stahl');p+=bolt(6,10,5).xf(aim((1,0,.2)),a+[18,0,8]);return p
@abschnitt
def zusatz(q=0):
    n=unit((0,92,37.));p=P((sweep(np.stack([V3([0,-286,638]),V3([0,-235,658.5]),V3([0,-190,676.6]),V3([0,-118,705.5])]),superell(27,20,5.,32),up=(0,0,1)),'lack',None))                  # Kastenrohr Koerper -> Tank
    p+=zuendspule()+beifahrerrohr(1)+beifahrerrohr(-1)
    # Schmutzfaenger: gebogene Gummiplatte am Kotfluegelende
    x=np.linspace(-58,58,17);sec=np.concatenate([np.stack([x,x*x*.0032-1.5],1),np.stack([x[::-1],x[::-1]**2*.0032+1.5],1)]);w=spline(V3([(0,-922,318),(0,-924,288),(0,-925,248),(0,-930,198)]),12);p.add(sweep(w,sec,up=(0,1,0),scale=np.stack([np.linspace(1,1.10,12),np.ones(12)],1)),'gummi')
    for s in(1,-1):p+=bolt(6,11,3.4).xf(aim((s*.24,-1,0)),(s*42,-926.5,300))
    # Typschild rechts unter der Bank
    m=TYP;p+=auflegen(heck_f,flach(rrect(58,27,2.5)),m,1,'alu',.5,fein=12.)                                                   # Schildrand mit Nieten; das bedruckte Feld kommt in typschild() darauf
    for u in(-26,26):p+=bolt(3,4.4,1.2,washer=False).xf(AX,(float(S.surf_x(heck_f,m[0]+u,m[1],10,120)[0])+.6,m[0]+u,m[1]))
    return p
# ================================================================ Abziehbilder (tex/dekor_habicht.png): Schwinge auf dem Koerper, Werkszeichen am Tank, Druck des Typschilds; alles auf dem Blech abgewickelt
BLATT=SV.Blatt(2048,1280,6.6).feld('KR',1,1,152.5,102,19.2,-3.5).feld('KL',155,1,152.5,102,19.2,-3.5).feld('E',1,106,150,84,-75,-42).feld('T',154,106,130,62,-65,-31)      # Zeichen im Massstab 1,5, Typschild doppelt so gross gemalt
def bilder(ziel=None):
    """Abziehbild-Blatt malen. Gehoert zum gleichzeitig gebackenen Modell: Lage der Felder steht im zweiten UV-Satz"""
    import moped_tex as X
    f=ziel or X.OUT+'dekor_habicht.png';g=lambda L,k:[(c,SV.af.scale(q,k,k,origin=(0,0))) for c,q in L];BLATT.malen({'KR':SV.schwinge(),'KL':SV.schwinge(True),'E':g(SV.tankzeichen('habicht'),1.5),'T':g(SV.typschild(),2.)},f)
    if not ziel:X.stub('dekor_habicht.png')
    print(f)
@functools.lru_cache(None)
def heck_bild():
    b=SV.schwinge()[0][1].bounds;return SV.Bildlage(heck_f,(-250,560),BLATT,{1:('KR',(95,47.8)),-1:('KL',(b[0]+b[2]-95,47.8))},ry=(-92,92),rz=(-62,62),lo=10,hi=120).trennen(T.heck(),K)
@functools.lru_cache(None)
def tank_bild():return SV.Bildlage(tank_f,(195,802),BLATT,{1:('E',(0,0)),-1:('E',(0,0))},dreh=2.6,massstab=1.5,ry=(-70,70),rz=(-44,44),lo=20,hi=150).trennen(tank(),K)
def typschild():
    p=auflegen(heck_f,flach(rrect(55.4,24.4,1.8)),TYP,1,'lack2',.8,fein=9.);g=p.it[0][0];return P((g,'lack2',dict(uv2=SV.Bildlage(heck_f,TYP,BLATT,{1:('T',(0,0))},massstab=2.,ry=(-40,40),rz=(-20,20),lo=10,hi=120).uv(K))))
# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    t={'huelse':'chrom','frame.tank':lambda:tank_bild()[0].xf(t=K),'frame.heck':lambda:heck_bild()[0].xf(t=K),'frame.zusatz':lambda:zusatz().xf(t=K),'frame_bilder':lambda:(heck_bild()[1]+tank_bild()[1]+typschild()).xf(t=K),'frame.kabel':lambda:zuendkabel(((4,163,588),(24,182,590),(31,204,588))).xf(t=K),'swingarm.rasten':None,'gepaeck__stock':lambda:gepaeck(True).xf(t=K),
       'sitzbank__stock':lambda:bank().xf(t=K),'sitzbank__hoecker':lambda:bank_v('hoecker').xf(t=K+[0,-32,0]),'sitzbank__lang':lambda:bank_v('lang').xf(t=K+[0,-32,0]),'ik_seat':('frame',(0,-352,803)),'ik_pass_seat':('frame',(0,-646,804)),'anb_deko':('frame',(0,-1010,618))}
    for q,s in(('l',-1),('r',1)):t['ik_pass_foot_'+q]=('frame',(s*166,-454,314))
    t.update(tausch or {});return T.build(only,t)
ANSICHT=dict(T.ANSICHT)
if __name__=='__main__':T.backen('habicht',build,ANSICHT,bilder)
