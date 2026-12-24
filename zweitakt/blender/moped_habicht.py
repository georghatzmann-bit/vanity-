#!/usr/bin/env python3
"""SIMSON HABICHT SR4-4 – baut auf moped_star.py auf (gleicher Rahmen, gleiches Heck, gleicher Motor); eigen sind nur die getauschten Bloecke:
grosser kantiger Tank bis an die Bank, zweites Rahmenrohr, lange Bank, verchromte Federbeine, Beifahrerrasten am Rahmen, Zuendspule, Schmutzfaenger, Typschild, Abziehbild.
  python3 blender/moped_habicht.py [--bild=v34,heck] [--v=slot:variante] [--loecher]     |  python3 blender/moped_habicht.py --dekor   (nur tex/dekor_habicht.png)
Masse aus entzerrten Fotos, FOTOKOORDINATEN wie moped_star.py."""
import os,sys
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
        m=(194,801);p+=zeichen(tank_f,m,s,1.08);[fluegel(p,tank_f,m,s,e,(17,14.5,12)) for e in(1,-1)]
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
    m=(-366,660);p+=auflegen(heck_f,flach(rrect(58,27,2.5)),m,1,'alu',.5,fein=12.);p+=auflegen(heck_f,flach(rrect(55.4,24.4,1.8)),m,1,'schwarz',.8,fein=12.);t=flachtext('SIMSON',BLI,6.2,.5);p+=auflegen(heck_f,t.xf(t=(-9,6.4,0)),m,1,'alu',1.05,fein=20.)
    for a,b,v in((-24,24,1.4),(-24,-4,-3.2),(1,24,-3.2),(-24,8,-7.8),(13,24,-7.8)):p+=auflegen(heck_f,flach([(a,v-.55),(b,v-.55),(b,v+.55),(a,v+.55)]),m,1,'alu',1.05,fein=20.)
    for u in(-26,26):p+=bolt(3,4.4,1.2,washer=False).xf(AX,(float(S.surf_x(heck_f,m[0]+u,m[1],10,120)[0])+.6,m[0]+u,m[1]))
    return p
# ================================================================ Abziehbild auf dem Koerper (Atlas 1300 mm wie moped_schwalbe.uv_seite)
def dekor(name='dekor_habicht.png'):
    """selbst gezeichnet: Schwinge schwarz/rot mit gelbem Rand, Wortzug in Wagenfarbe ausgespart"""
    import moped_tex as X;from PIL import Image,ImageDraw,ImageFont,ImageChops
    N=6144;k=N/1300.;im=Image.new('RGBA',(N,N),(236,196,40,0));G=(236,196,40,255);D=(24,26,34,255);RO=(196,30,34,255);W=(250,236,150,255)
    def kurve(q,ecken):
        """geschlossene Linie durch die Punkte, an den genannten Punkten eckig"""
        q=V3(q,float);n=len(q);e=sorted(ecken);o=[]
        for a,b in zip(e,e[1:]+[e[0]+n]):s_=q[[i%n for i in range(a,b+1)]];o.append(spline(s_,max(2,(b-a)*14)) if b-a>1 else s_)
        return np.concatenate(o)
    RAND=kurve([(104,250),(150,239),(205,238),(300,252),(400,298),(500,378),(596,452),(672,496),(676,548),(756,556),(768,584),(752,650),(738,662),(392,662),(372,654),(382,598),(326,596),(288,535),(228,462),(158,362)],[0,7,8,9,10,11,12,13,14,15,16])
    FELD=kurve([(128,263),(205,257),(292,272),(392,322),(490,403),(580,467),(650,505),(560,536),(470,562),(395,577),(326,578),(284,508),(236,456),(175,362)],[0,6,10])
    AUGE=kurve([(262,472),(330,466),(400,468),(470,480),(532,500),(470,521),(400,530),(340,523),(283,508)],[0,4,8]);ROT=kurve([(128,263),(165,259),(205,257),(236,340),(270,410),(326,464),(262,468),(236,456),(175,362)],[0,2,5])
    for s in(1,-1):
        A=(lambda q:[((y+960)*k,(935-z)*k) for y,z in q]) if s>0 else (lambda q:[((340-y)*k,N/2+(935-z)*k) for y,z in q]);d=ImageDraw.Draw(im);L=lambda q:A(np.stack([-345+q[:,0]*.2188,660-q[:,1]*.2233],1))
        d.polygon(L(RAND),fill=G);d.polygon(L(FELD),fill=D);d.polygon(L(ROT),fill=RO);q=L(FELD);d.line(q+q[:2],fill=W,width=int(1.0*k),joint='curve');d.polygon(L(AUGE),fill=G);q=L(AUGE);d.line(q+q[:2],fill=W,width=int(.7*k),joint='curve');q=L(RAND);d.line(q+q[:2],fill=(150,120,24,255),width=int(.5*k),joint='curve')
        f=ImageFont.truetype(BLI,int(17.6*k));m=Image.new('L',(N,N),255);(u,v),=A([(-345+566*.2188,660-644*.2233)]);ImageDraw.Draw(m).text((u,v),'habicht',font=f,fill=0,anchor='ms');im.putalpha(ImageChops.multiply(im.getchannel('A'),m))      # Schrift = Wagenfarbe
    a=np.asarray(im.resize((3072,3072),Image.LANCZOS)).copy();a[-8:,:,3]=0;a[:,-8:,3]=0;q=a[...,3]>8;idx=X.ni.distance_transform_edt(~q,return_distances=False,return_indices=True);a[...,:3]=a[...,:3][tuple(idx)];Image.fromarray(a).save(X.OUT+name,optimize=True);X.stub(name);print(X.OUT+name)
# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    t={'huelse':'chrom','frame.tank':lambda:tank().xf(t=K),'frame.zusatz':lambda:zusatz().xf(t=K),'frame.kabel':lambda:zuendkabel(((4,163,588),(24,182,590),(31,204,588))).xf(t=K),'swingarm.rasten':None,'gepaeck__stock':lambda:gepaeck(True).xf(t=K),
       'sitzbank__stock':lambda:bank().xf(t=K),'sitzbank__hoecker':lambda:bank_v('hoecker').xf(t=K+[0,-32,0]),'sitzbank__lang':lambda:bank_v('lang').xf(t=K+[0,-32,0]),'ik_seat':('frame',(0,-352,803)),'ik_pass_seat':('frame',(0,-646,804)),'anb_deko':('frame',(0,-1010,618))}
    for q,s in(('l',-1),('r',1)):t['ik_pass_foot_'+q]=('frame',(s*166,-454,314))
    t.update(tausch or {});return T.build(only,t)
ANSICHT=dict(T.ANSICHT)
if __name__=='__main__':dekor() if '--dekor' in sys.argv else hauptprogramm('habicht',build,ANSICHT)
