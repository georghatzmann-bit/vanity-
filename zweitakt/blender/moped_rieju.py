#!/usr/bin/env python3
"""Rieju MRT 125 Supermoto (schwarz, goldene Gabel, silberne Schwinge) nach dem Foto des Auftraggebers. Fahrwerk und Kleid haben dieselbe Bauart und fast dieselben Masse wie die Fantic,
darum kommt der Aufbau aus moped_fantic*; hier steht nur, was anders ist: Farben, Viertakter mit Ventildeckel, Kruemmer, dicker silberner Endtopf, Dekor.
Aufruf wie bei allen: ohne Angabe Dekor schreiben und rieju.glb backen, --bild=fr fuer eine Vorschau. Der Name steht als schlichtes Wort, kein Emblem."""
import sys,numpy as np
import moped_fantic as F,moped_fantic_rad as R,moped_fantic_technik as K,moped_fantic_plastik as C,moped_fantic_tex as X
from moped_bau import *
from moped_fantic_mass import BW,BH,PX
from PIL import Image,ImageDraw,ImageFont,ImageFilter
um=lambda p,**k:P(*[(g,k.get(q,q),b) for g,q,b in p.it])                                # Stoffe tauschen
MATS.update(dict(lack=((.012,.012,.013,1),0,.25),lack2=((.52,.30,.075,1),.8,.28),felge=((.006,.006,.007,1),0,.18),sitz=((.012,.012,.012,1),0,.6)))
# ================================================================ Gabel: goldenes Rohr ohne Schrift, schwarze Bruecken und Schuetzer; Schwinge blankes Alu
R.rohrschrift=lambda *a,**k:EINS()
def EINS():                                                                               # ein winziges Dreieck tief im Rohr statt der Schrift
    V=np.array([[R.HX,0,R.U0+40.],[R.HX+.1,0,R.U0+40.],[R.HX,.1,R.U0+40.]]);return Geo(V,np.array([[0,1,2]]))
R.GOLD=('schwarz',None)
_sw=R.schwinge
def schwinge():
    p=P()
    for i,(g,q,b) in enumerate(_sw().it):p.add(g,'alu' if q=='lack' and not (isinstance(b,dict) and 'uv2' in b) else q,None if q=='lack' and not (isinstance(b,dict) and 'uv2' in b) else b)
    return p
_fe=R.felge
def felge(s):
    """dazu ein schmaler heller Streifen aussen auf jedem Felgenhorn"""
    p=_fe(s);r=R.RAD[s]
    for x in(1,-1):p.add(rev([(214.2,x*(r['b']*.62)),(218.6,x*(r['b']*.62+.5))][::x],96),'dekorw')
    return p
R.schwinge=schwinge;F.schwinge=schwinge
# ================================================================ Kruemmer rechts am Motor vorbei nach oben, dicker silberner Endtopf
E0,E1=V3([134,-430,672.]),V3([146,-735,822.]);ED=unit(E1-E0)
W_=[(0,140,488,17),(-4,206,484,17),(10,236,452,17),(48,232,424,17),(98,190,432,17),(132,132,468,17),(147,66,516,17),(147,-10,560,17),(140,-96,592,17),(131,-190,612,17),(128,-290,630,17),(130,-370,650,17),(134,-430,672,17)]
K.AUSP=W_;K.AW=V3([q[:3] for q in W_],float);K.AB=K.Bahn(K.AW,glatt=14);K._AS=[float(K.AB.weg(q[None])[0]) for q in K.AW];K._AS[0],K._AS[-1]=0.,K.AB.l;K._apk=K.PchipInterpolator(K._AS,[q[3] for q in W_]);K.SD=K.AB.l-4;K._QX,K._QD,K._QN=K._quer();K.ET1=E1;K.ED=ED
_kr=K.kruemmer
K.kruemmer=lambda:um(_kr(),heiss='edelstahl')
def topf(m='alu',E1=E1):
    """ovaler Endtopf, Alu matt, schwarze Kappen vorn und hinten, Auslass unten versetzt"""
    p=P();M=aim(ED,(0,0,1));L=float(np.linalg.norm(E1-E0));w=np.linspace(0,2*np.pi,49)[:-1];o=lambda a,b,z,dx=0,dy=0:np.stack([a*np.cos(w)+dx,b*np.sin(w)+dy,np.full(48,float(z))],1)
    def huelle(Z,m,b=None):g=grid(np.stack([o(*z) for z in Z]),False,True);q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1)*[1,1,0];g=g if (n*c).sum()>0 else g.flip();p.add(g.xf(M,E0),m,b)
    huelle([(17,17,-16),(19,19,-12),(24,23,-2),(40,34,22),(47,40,40),(48,41,46),(48,41,52)],'schwarz')
    huelle([(47,40,50),(47.6,40.6,52),(47.6,40.6,L-50),(47,40,L-48)],m)
    huelle([(48,41,L-52),(48.6,41.6,L-50),(48.6,41.6,L-34),(45,38,L-12),(37,30,L),(30,24,L+2)],'schwarz')
    d=(o(30,24,L+2),o(17,17,L+2,0,-3),o(17,17,L+11,0,-3),o(14.6,14.6,L+11,0,-3),o(14.6,14.6,L-40,0,-3),o(.1,.1,L-40,0,-3))
    g=grid(np.stack(d[:2]),False,True);p.add((g if g.xf(M,E0) is not None and np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,2].sum()>0 else g.flip()).xf(M,E0),'schwarz');p.add(rev([(17,L+1),(17,L+11),(14.6,L+11),(14.6,L-40),(0,L-40)],32).xf(M,E0+M@V3([0,-3,0])),'edelstahl')
    for z in(46,L-42):
        for a in np.arange(8)*np.pi/4+.39:n=unit(V3([np.cos(a)/48,np.sin(a)/41,0]));p.add(rev([(2.8,0),(1.9,1.1),(0,1.4)],7).xf(M@aim(n),E0+M@V3([48.2*np.cos(a),41.2*np.sin(a),z])),'edelstahl')
    huelle([(48,41,150),(49.6,42.6,151),(49.6,42.6,167),(48,41,168)],'schwarz');c=E0+ED*159;b=V3([80,-600,884.]);k=unit((b-c)-ED*((b-c)@ED));p.add(tube([c+k*40,b],8,14),'schwarz');p+=bolt(8,13,6,typ='inbus').xf(aim((1,0,0)),b+[9,0,0])
    return p
def auspuff(**o):
    p=P((K._rohrs(K.KNS-2,K.AB.l+6,26,10.),'edelstahl',None));K_=K.KNS;p.add(rev([(16.6,-9),(20,-9),(20.6,-7),(20.6,12),(17.4,16)],32).xf(K.AB.M(K_),K.AB.p(K_)),'edelstahl')
    # Hitzeblech ueber dem Rohr, aussen
    x=np.arange(K.SD-330,K.SD-60,12.);q=[]
    for i,t in enumerate(x):
        n=int(np.clip(round(t/3.),0,len(K._QX)-1));dd=K._QD[n];a=unit(V3([1,0,0])-dd*dd[0]);b_=np.cross(dd,a);h=min(1.,(i+.6)/2.5,(len(x)-i-.4)/2.5)**.5;q.append(np.stack([K.AB.p(t)+(a*np.cos(k*h)+b_*np.sin(k*h))*22.5 for k in np.linspace(-1.05,1.05,11)]))
    g=grid(np.stack(q));t=g.V[g.T];nn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);g=g if nn[:,0].sum()>0 else g.flip();p.add(g,'schwarz');p.add(Geo(g.V-[1.6,0,0],g.T).flip(),'schwarz')
    for i in(2,len(q)-3):p+=bolt(5,8,3,typ='inbus').xf(aim((1,0,0)),q[i][5]+[.4,0,0])
    return p+topf(**o)
K.auspuff=auspuff;K.kickstarter=lambda:P()
# ================================================================ Motor: silberne Deckel, Ventildeckel obendrauf
_mb=K.motorblock;K.RAHMEN['motorblock']=lambda:um(_mb(),kasten='alu',plastik='schwarz')
_zy=K.zylinder
def zylinder(v='stock'):
    p=um(_zy('stock'),grauguss='alu',schwarz='alu',gummi='schwarz');q=P();h=124+46
    q.add(ext(rrect(112,104,16,24),h,h+30,3.,k=2),'alu');q.add(ext(rrect(100,92,18,24),h+30,h+46,7.,k=3),'schwarz')
    for x in(-44,44):
        for y in(-40,40):q+=bolt(6,10,5,typ='inbus').xf(t=(x*.92,y*.9,h+44))
    q.add(text_geo('125',FB,20,1.2,.6,.2,True).xf(t=(0,0,h+46)),'alu');return p+K.zy_(q)
K.zylinder=zylinder
# ================================================================ Kleid: keine Handschuetzer, keine Tasche
for k in('handbuegel',):C.LENKER.pop(k,None)
_kn=C.knoten
class Ohne:
    """nimmt Knoten entgegen wie B, laesst aber die abbestellten weg"""
    def __init__(s,B):s.B=B
    def node(s,n,*a):
        if n in('handschuetzer','gepaeck__stock','kickstarter'):return
        return s.B.node(n,*a)
    def __getattr__(s,n):return getattr(s.B,n)
C.knoten=lambda B:_kn(Ohne(B))
_kt=K.knoten
def knoten(B):
    _kt(Ohne(B));B.node('auspuff__rj_aus_schwarz','frame',lambda:auspuff(m='lack'));B.node('auspuff__rj_aus_kurz','frame',lambda:auspuff(E1=E1-ED*85))
K.knoten=knoten
F.felge=felge
for n_ in('nabe_v','scheibe_v'):setattr(F,n_,(lambda f:lambda:um(f(),lack2='schwarz',rot='schwarz'))(getattr(R,n_)))
# ================================================================ Dekor: Schwarz mit wenig Schrift, Bank mit roten Naehten, Schwinge silbern
RT_=(196,24,30,255);SI=(176,179,183,255);WS=(232,232,230,255);GR=(92,94,98,255)
def dekor():
    im=Image.new('RGBA',(BW,BH),(255,255,255,0));Fe=X.Feld
    for l in(False,True):
        f=Fe(im,(0,980,4096,1985) if l else (0,0,4096,980),(lambda y,z:(20+(460-y)*PX,1000+(1020-z)*PX)) if l else (lambda y,z:(20+(y+1040)*PX,20+(1020-z)*PX)));w=lambda a,b:(b,a) if l else (a,b)
        f.wort('RIEJU',FB,27.,*w((196,822),(352,797)),WS,.28,.02,gross=1.,dick=3);f.linie([(150,806),(196,790),(350,768)],2.2,RT_);f.linie([(140,799),(196,780),(340,759)],1.1,GR)
        f.wort('MRT 125',FB,24.,*w((-560,868),(-404,812)),WS,.28,.02,gross=1.,dick=2);f.linie([(-600,866),(-560,850),(-390,787)],2.2,RT_);f.wort('SUPERMOTO',X.FW,8.,*w((-556,838),(-446,798)),GR,.2,.06,gross=1.);f.fertig()
        f=Fe(im,(2985,2365,3980,2775) if l else (1985,2365,2985,2775),(lambda y,z:(2990+(-330-y)*PX,2370+(430-z)*PX)) if l else (lambda y,z:(1990+(y+690)*PX,2370+(430-z)*PX)))
        f.d.rectangle((0,0,f.im.width,f.im.height),fill=SI);g=lambda y:297+(y+674)*.3125;f.wort('RIEJU',FB,36.,*w((-640,g(-640)),(-440,g(-440))),(22,22,24,255),.3,.04,gross=1.,dick=3);f.linie([(-420,g(-420)+13),(-344,g(-344)+13)],3.,RT_);f.fertig()
    f=Fe(im,(0,1985,890,2815),lambda x,z:(20+(160-x)*PX,1990+(1190-z)*PX));f.wort('RIEJU',FB,15.,(40,1056),(-40,1056),WS,.2,.04,gross=1.,dick=2);f.linie([(96,1040),(60,1022),(0,1012),(-60,1022),(-96,1040)],2.,RT_);f.fertig()
    # Bank: schwarzer Bezug mit feinem Korn, rote Naehte laengs am Rand und quer, kleiner Schriftzug
    BP=C.BP;w,h=int(780*BP)+8,256;Y_,X_=np.mgrid[0:h,0:w];k=np.random.default_rng(7).uniform(.8,1.2,(h,w));c=np.full((h,w,3),(17.,17,18))*k[...,None];q=Y_/BP;le=180-X_/BP;n=np.abs(q-74)<.9
    for y in(-60,-180,-300,-420,-520):n|=(np.abs(le-y-(q-37)*.35)<.9)&(q<74)
    n&=((X_+Y_*2)%9)<6;c[n]=(188,26,30);im.paste(Image.fromarray(np.dstack([np.clip(c,0,255),np.full((h,w),255.)]).astype(np.uint8),'RGBA'),(C.BX-4,C.BY-4))
    a=np.asarray(im).copy();m=a[...,3]>0;k=np.asarray(Image.fromarray(a).filter(ImageFilter.GaussianBlur(3)));g=(~m)&(k[...,3]>0);a[g,:3]=k[g,:3];X._ablegen(Image.fromarray(a),'dekor_rieju.png')
def alles():
    dekor();X._ablegen(Image.open(X.OUT+'tacho_fantic.png').convert('RGB'),'tacho_rieju.png')
if __name__=='__main__':
    if len(sys.argv)<2:X.dekor();X.tacho();alles()
    hauptprogramm('rieju',F.build)
