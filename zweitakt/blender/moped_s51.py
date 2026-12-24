#!/usr/bin/env python3
"""SIMSON S51 B2-4 – nach Massen und entzerrten Referenzfotos (docs: siehe QUELLEN). Aufruf:
  python3 blender/moped_s51.py            -> game/assets/models/mopeds/s51.glb
  python3 blender/moped_s51.py --bild=v34,heck [--v=auspuff:hoch] [--teile=frame,steer] -> Schnellbilder (Entwicklung), Schalter: moped_bau.hauptprogramm
Andere Mopeds bauen darauf auf (Anleitung: blender/MOPED_BAUEN.md): build(only,tausch) nimmt eigene Teile statt der hiesigen."""
import os,sys,time
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_bau import *
import moped_auspuff as AP
from moped_s51_blech import *                                                     # Masse, Tank, Seitendeckel, Sitzbank, Kotfluegel
from moped_s51_rahmen import *                                                    # Rahmen, Kleinteile, Traeger, Lampenhalter
@cached
def airbox():
    """Luftberuhigungskasten zwischen den Deckeln"""
    p=P();o=ccw(inset(ccw(COd),9))
    def f(x,y,z):d=s_ext(s_poly(y,z,o),x,-59,59,5);d=smin(d,s_cyl(x,y,z,(0,-110,452),(0,-70,449),23,3),8);return smin(d,s_box(x,y,z,(0,-215,636),(40,70,9),4),5)
    p.add(sdf_geo(f,(-62,-362,366),(62,-62,650),3.4,tris=1800),'plastik');return p

# ---------------------------------------------------------------- Kleinteile
def flap(yc,zc,R,a,hw,L,dirn):
    """Gummi-Spritzlappen am Kotfluegelende"""
    n=9;m=13;Q=np.empty((n,m,3));Q2=Q.copy();base=fpt(yc,zc,R,a);b=rad(a);tan=V3([0,math.cos(b),-math.sin(b)])*(1 if dirn>0 else -1);rd=V3([0,math.sin(b),math.cos(b)])
    for i in range(n):
        s=i/(n-1);w=hw*(1.02-.10*s+.16*s*s)
        for j in range(m):t=j/(m-1)*2-1;e=abs(t);k=26*(1-.75*s)*(1-(1-e**2.4)**.6);c=base+tan*(-18+L*s)+rd*(2.4+L*.42*s**1.8-k);Q[i,j]=c+[w*t*(1-.06*s*0),0,0];Q2[i,j]=Q[i,j]-rd*3.2-tan*1.5*0
        if s>.8:Q[i,:,:]-=tan*0
    g=grid(Q);h=grid(Q2);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);up=np.sum(f@rd)>0;g=g if up else g.flip();h=h.flip() if up else h;ed=np.concatenate([Q[:,0],Q[-1,1:-1],Q[::-1,-1],Q[0,::-1][1:-1]])-rd*1.6
    p=P((g,'gummi',None),(h,'gummi',None),(tube(np.concatenate([ed,ed[:1]]),1.75,7,caps=None),'gummi',None))
    for s in(1,-1):q=base+tan*-9+[s*hw*.62,0,0];p+=bolt(5,9,3).xf(aim(rd),q+rd*(2.4-26*(1-(1-.62**2.4)**.6)+2.2))
    return p
def intake_hose():
    ca=EN+[0,-68,144];a=ca+[0,-26.5,0];b=V3([0,-86,449.]);n=36;r=[(0,19.5),(.18,19.5),(.22,17)]
    for k in range(3):s=.26+k*.2;r+=[(s,17),(s+.05,21),(s+.10,21),(s+.15,17)]
    r+=[(.9,17.5),(1,21)];p=P((tube(spline([a,(a+b)/2,b],n),V3(r),24,caps=None),'gummi',None));p.add(lathe([(18.6,-4.5),(21.6,-4.5),(21.6,4.5),(18.6,4.5)],36,.7).xf(aim((0,-1,0)),a+[0,-7,0]),'stahl');return p
def rear_blinker(s):b=V3([s*142,-958,586]);return blinker().xf(aim((0,-1,0)),b)+stalk((s*40,-894,600),b+[-s*16,30,2])
KM=V3([0,-915,380.])                                                             # Kennzeichenlage bei kurzem Schutzblech
def kennzeichen_arm():
    """Ausleger fuer den Serienhalter, wenn das Schutzblech gekuerzt ist"""
    p=P()
    for s in(1,-1):
        c=fillet([(s*52,-792,646),(s*55,-850,622),(s*65,-880,560),(s*65.5,KM[1]+34,KM[2]-9)],[18,40,60]);p.add(sweep(c,rrect(3,17,1.2,20),up=(0,1,.2)),'schwarz');p+=bolt(6,10,4).xf(aim((s,0,0)),(s*54.6,-812,639));p+=bolt(6,10,4).xf(aim((s,0,0)),(s*67.2,KM[1]+34,KM[2]+3))
    p.add(tube([(-65,-880,560),(65,-880,560)],5,12),'schwarz');return p
def extra_brk(k):
    """Halterung auf dem Gepaecktraeger (steht wie die Buegel 7,6 Grad nach hinten oben)"""
    p=P()
    if k==0:
        for s in(1,-1):
            p.add(ext(rrect(16,96,4),0,3,.8).xf(t=(s*62,-926,673)),'alu');p.add(ext(fillet([(-34,0),(34,0),(30,24),(18,10),(-18,10),(-30,24)],[2,2,2,10,10,2],20,True),-7,7,1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*62,-926,674)),'schwarz')
            for y in(-972,-880):p+=bolt(6,10,4).xf(t=(s*62,y,676))
    else:
        p.add(ext(rrect(168,18,4),0,4,1).xf(t=(0,-884,672)),'schwarz');p.add(ext(rrect(156,18,4),0,4,1).xf(t=(0,-974,674)),'schwarz');p.add(lathe([(28,0),(34,0),(36,3),(36,20),(32,22),(28,20)],40,.8,closed_prof=True).xf(aim((0,.2,.98)),(0,-931,674)),'alu')
        for x in(-68,68):
            for y in(-884,-974):p+=bolt(6,10,4).xf(t=(x,y,677))
    R=rotm((1,0,0),-7.6);c=V3([0,-926,673]);return p.xf(R,c-R@c+[0,0,14.])
# ---------------------------------------------------------------- Schwinge
def swingarm():
    p=P();m='schwarz';p.add(rev(fillet([(17,-57),(20,-57),(20,57),(17,57)],.8,40),26).xf(AX,PIV),m)
    for s in(1,-1):
        pts=[PIV+[s*50,-4,0],PIV+[s*70,-40,0],(s*82,-420,280),(s*82,-556,274)];p.add(sweep(fillet(pts,45),rrect(20,30,8,20),up=(0,0,1)),m)
        o=fillet([(-548,290),(-548,256),(-640,256),(-646,262),(-646,280),(-640,286)],[6,6,5,3,3,5],20,True);p.add(ext(o,-3.4,3.4,1.2).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*80,0,0)),m)
        p+=onx(bolt(12,19,9,typ='hex' if s>0 else 'mutter'),(s*84,-WB,ZA),s);sp=P((lathe([(6.6,0),(12,0),(12,2.4),(6.6,2.4)],20,.4),'stahl',None));p+=onx(sp,(s*83,-WB,ZA),s)
        # Kettenspanner
        p.add(tube([(s*88,-WB,ZA),(s*88,-652,ZA)],3,10),'stahl');p.add(ext(rrect(16,20,3),-2,2,.6).xf(aim((0,-1,0)),(s*84,-648,ZA)),'stahl');p+=bolt(6,10,5,washer=False).xf(aim((0,-1,0)),(s*88,-650,ZA))
        # Federbeinaufnahme
        p.add(lathe([(13,76),(13,90),(9,91)],20,1).xf(aim((s,0,0)),(0,SHU[1],SHU[2])),m)
    p.add(rev([(6,-84),(6,84)],14).xf(AX,AR),'stahl')
    for s in(1,-1):p.add(lathe([(9,33.5),(9,76)],20,0).xf(aim((s,0,0)),AR),'stahl')
    p+=chaincase().xf(t=AR);p+=chainhose((50,-WB+108,ZA+52),(46,-138,322),-4);p+=chainhose((50,-WB+108,ZA-55),(46,-150,262),2)
    # Bremsgestaenge links
    p.add(tube([(-74,-212,296),(-74,-226,292),(-80,-660,216),(-80,-692,212)],2.8,9,fil=14),'stahl');p.add(spring((-80,-690,212.5),(-80,-655,217),5,1.1,7,6,10),'stahl');p.add(lathe([(0,0),(6,0),(6,14),(0,14)],12,.6).xf(aim((0,-1,-.1)),(-80,-690,212)),'stahl');return p

# ---------------------------------------------------------------- Auspuff
PORT=EN+zp(0,64,93);PF=ZF[:,1]                                                  # Auslass, Richtung
HDR=[PORT-PF*6,PORT+PF*18,RP(178,322,4),RP(186,286,12),RP(181,247,30),RP(160,214,56),RP(126,192,88),RP(84,179,114),RP(40,171,130),RP(8,166,136)]
FL=HDR[-1]                                                                       # Punkt "flansch"
def halter_s51(art,b,x,r):
    """Aufhaengung am Rahmen fuer die Schelle bei Weg x (Rohrradius r)"""
    p=P();m='schwarz'
    if art=='_spule':                                                            # Zuendspule der Flammenanlage am Rastenausleger
        c=V3([130,-398,344]);d=unit((.12,.42,.9));p.add(lathe([(0,-32),(14,-32),(15.5,-30),(15.5,24),(12,28),(7,29),(7,40),(4.6,42)],28,1).xf(aim(d),c),'schwarz');p.add(lathe([(15.2,-8),(16.8,-8),(16.8,4),(15.2,4)],28,.5).xf(aim(d),c),'stahl');p.add(ext(rrect(26,12,3),-1.5,1.5,.5).xf(aim((0,.9,-.4)),(118,-400,341)),'stahl');return p,c+d*40,d
    k=-1 if b.p(x)[0]<0 else 1;q=b.p(x)*[k,1,1]
    if art in('kurz','flammen'):
        xk=q[0];p.add(tube([(114,-428,318),(130,-424,318),(xk,-420,312),(xk,q[1],q[2]+r+44),(xk,q[1],q[2]+r+8)],6.5,14,fil=[0,10,16,30,0]),m)
    else:                                                                        # vom oberen Daempferbolzen waagerecht nach hinten, runder Bogen, fast senkrecht zur Schelle
        xk=min(max(q[0],134.),162.);w=q[1]<-540;yb=-556. if w else -540.;p.add(tube([(112,-474,644.5),(119,-498,649),(127,yb,647),(xk,q[1]+(6 if w else 0),q[2]+r+40),(xk,q[1],q[2]+r+8)],7,16,fil=[0,14,42,30,0]),m)
        p.add(sdf_geo(lambda x,y,z:smin(smax(s_cap(x,y,z,(112,-475,644),(114,-486,646.5),11.5,9.5),np.abs(x-(112+(-475-y)*.2))-2.2,1.5),s_cap(x,y,z,(115.4,-488,647),(119,-499,649),4.6,6.9),7),(100,-510,630),(130,-460,664),1.8,tris=700),m)   # flachgedruecktes Auge
    p.add(ext(rrect(26,38,3),-1.8,1.8,.7).xf(aim((1,0,0)),(xk+5.4,q[1],q[2]+r+15)),'chrom');p+=bolt(8,13,5).xf(aim((1,0,0)),(xk+7.2,q[1],q[2]+r+15));p+=bolt(8,13,5,typ='mutter').xf(aim((-1,0,0)),(xk-7.2,q[1],q[2]+r+15));return p if k>0 else p.mir()
_S1=[RP(-110,173,136),RP(-330,177,136),RP(-620,190,136),RP(-900,203,136)];_L=lambda q:q*[-1,1,1]
WEGE={'stock':[FL]+_S1,'doppel':[FL]+_S1,'_links':[(-141,-122,144),(-141,-200,146),_L(_S1[1])+[0,-20,0],_L(_S1[2]),_L(_S1[3])],'_bruecke':[(135,-12,177),(134,-36,174),(118,-61,166),(84,-74,157),(0,-77,150),(-84,-74,145),(-126,-92,143.5),(-140,-126,144)],
'sport':[FL,RP(-110,178,142),RP(-330,206,150),RP(-620,268,156),RP(-840,322,158)],'resonanz':[FL,RP(-110,176,146),RP(-300,192,158),RP(-470,214,158),RP(-640,236,152),RP(-890,262,150)],'titan':[FL,(142,-110,178),(156,-300,190),(159,-470,208),(155,-640,234),(152,-905,286)],
'hoch':[FL,(138,-90,175),(142,-190,180),(150,-272,222),(158,-335,310),(164,-405,394),(167,-500,436),(168,-640,468),(168,-860,510)],'kurz':[FL,(140,-60,174),(152,-150,166),(158,-300,176),(164,-420,194)],'flammen':[FL,(140,-100,178),(148,-280,186),(156,-450,210),(168,-600,258)]}
ABGAS=AP.Abgas(HDR,WEGE,halter_s51,PORT)

# ---------------------------------------------------------------- Lenker
BC=fp(0,-40,745)                                                                  # Klemmpunkt Lenkermitte
FORMEN={}                                                                        # Serienlenker anderer Mopeds: {name:(Punkte linke Haelfte, Biegeradien[, Hoehe der Querstrebe])}
def bar(kind='stock'):
    """-> (P, Griffpunkte links {pos,out})"""
    p=P();C=BC
    if kind=='stock':half=[(0,0,0),(-52,0,0),(-100,6,20),(-146,8,52),(-196,-6,62),(-240,-28,62),(-352,-92,58)];fil=[0,40,55,50,60,60,0];r=11
    elif kind=='enduro':half=[(0,0,0),(-58,0,0),(-140,4,104),(-190,-4,118),(-246,-22,120),(-372,-66,116)];fil=[0,34,45,60,60,0];r=11
    elif kind in FORMEN:half,fil=FORMEN[kind][:2];r=11
    else:half=None;r=11
    serie=kind=='stock' or kind in FORMEN
    if half:
        h=V3(half);R=(h*[-1,1,1])[1:];pts=np.concatenate([h[::-1],R])+C;p.add(tube(pts,r,20,fil=fil[::-1]+fil[1:]),'chrom' if serie else 'alu');e=pts[0];o=unit(pts[0]-pts[1]);gi=e-o*121
        for s in(1,-1):   # Lenkerboecke
            f=lambda x,y,z:smax(smin(s_cap(x,y,z,(0,0,-48),(0,0,-10),12.5,13.5),s_box(x,y,z,(0,0,2),(12,17,16),4),6),-(np.sqrt(y*y+z*z)-10.8),.6);g=sdf_geo(f,(-18,-20,-64),(18,20,22),1.8,tris=1000);p.add(g.xf(FR,C+[s*42,0,0]),'motor')
            for dy in(-1,1):p+=bolt(6,10,6,typ='inbus' if not serie else 'hex').xf(FR,C+[s*42,0,0]+FR@V3([0,dy*11.5,18]))
        if serie and kind!='stock' and len(FORMEN[kind])>2:                       # verschraubte Querstrebe
            zq=FORMEN[kind][2];b=[(a,c) for a,c in zip(h[:-1],h[1:]) if a[2]<zq<=c[2]][0];k=(zq-b[0][2])/(b[1][2]-b[0][2]);q=b[0]+(b[1]-b[0])*k;d=unit(b[1]-b[0]);p.add(tube([C+q,C+q*[-1,1,1]],6.5,16),'chrom')
            for s in(1,-1):e1=C+q*[-s,1,1];p.add(lathe([(11,-9),(14.5,-9),(14.5,9),(11,9)],28,1).xf(aim(d*[-s,1,1]),e1),'stahl');p+=bolt(6,10,5).xf(aim((0,1,0)),e1+[0,14,0])
        if kind=='enduro':p.add(tube([C+[-118,3,76],C+[118,3,76]],7,14),'alu');p.add(tube([C+[-70,3,76],C+[70,3,76]],17,22,bev=5),'rot');p.add(text_geo('SIMSON',FB,17,.5,1,0).xf(aim((0,1,.25),(0,0,1)),C+[0,20.6,80]),'dekorw')
    else:                    # Stummel an den Standrohren
        z0=676;q=fp(-HX,0,z0);o=unit((-1,-.36,-.16));e=q+o*205+[0,10,0];p.add(tube([q+[0,8,0],e],r,20),'rot');p.add(tube([q*[-1,1,1]+[0,8,0],e*[-1,1,1]],r,20),'rot')
        for s in(1,-1):
            f=lambda x,y,z:smax(smin(smax(np.sqrt(x*x+y*y)-23,np.abs(z)-15,3),s_cap(x,y,z,(0,8,0),(-30,-1,-4),14.5,13.5),6),-(np.sqrt(x*x+y*y)-16),.6);g=sdf_geo(f,(-50,-26,-20),(26,28,20),1.8,tris=1100).xf(FR,q);p.add(g if s<0 else g.mir(),'rot')
        gi=e-o*121
    return p,gi,o
def bar_controls(kind):
    p,gi,o=bar(kind);fw=unit((0,1,-.28 if kind!='stummel' else -.12));M,t=bar_frame(gi,o,fw)
    serie=kind=='stock' or kind in FORMEN;L=lever('schwarz' if serie else 'rot',1.0 if kind!='stummel' else .82)+switch_left();R=lever('schwarz' if serie else 'rot',1.0 if kind!='stummel' else .82)+throttle_right();p+=L.xf(M,t)+R.xf(M,t).mir()
    if not serie:p.add(lathe([(0,0),(17,0),(17,4),(12,7),(12,13),(0,14)][::1],24,1).xf(M,t+M@V3([0,0,121.])),'rot');p.add(lathe([(0,0),(17,0),(17,4),(12,7),(12,13),(0,14)],24,1).xf(M,t+M@V3([0,0,121.])).mir(),'rot')
    # Zuege
    a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1];mi=V3([-1,1,1.]);st=fp(16,-OFF+22,528)
    mid=[a+d*36+[0,12,6],V3([a[0]*.42,BC[1]+66,BC[2]-6]),fp(-18,-6,632)] if kind!='stummel' else [a+d*20+[0,8,-10],fp(-46,24,640)]
    p.add(tube(spline([a,a+d*12]+mid+[st],52),2.9,-8,caps=None),'gummi')                                       # Kupplung
    b=a*mi;e=d*mi;T=t+M@THR_CABLE[0];T=T*mi;Td=(M@THR_CABLE[1])*mi;p.add(tube(spline([T,T+Td*14,V3([T[0]*.5,BC[1]+44,BC[2]-22 if kind!='stummel' else BC[2]-60]),fp(20,-16,640),fp(-14,-OFF+12,556)],44),2.7,-8,caps=None),'gummi')
    lm=[b+e*36+[0,12,4],V3([b[0]*.5,BC[1]+72,BC[2]-20]),fp(66,30,640)] if kind!='stummel' else [b+e*20+[0,8,-10],fp(60,34,640)];p.add(tube(spline([b,b+e*12]+lm+[fp(62,34,560)],52),2.9,-8,caps=None),'gummi')     # Bremse oben (bis untere Bruecke)
    p.add(tube(spline([gi+o*(-54)+[0,8,-20],V3([gi[0]*.6,BC[1]+34,BC[2]-24]),fp(-26,-4,650),fp(-22,-4,560)],16),3.2,6,caps=None),'gummi')
    return p,gi,o,M,t
def brake_cable():
    """Vorderbremszug untere Gabelbruecke -> Ankerplatte; Maske B = 1 unten (Shader schiebt mit der Einfederung)"""
    a=fp(62,34,560);b=fp(58,18,24);c=spline([a,fp(56,30,500),fp(66,-34,340),fp(72,-52,210),fp(64,-20,80),b],60);L=np.linspace(0,1,60);p=P();p.add(tube(c,2.9,8,caps=None),'gummi_flex',lambda V:sstep(0,.85,np.clip(((fp(0,0,560)-V)@FR[:,2])/536,0,1)));return p

# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    """-> Knotenliste. tausch ersetzt/entfernt Knoten ('sitzbank__stock') oder Bloecke ('frame.tank'); so entstehen S50 und Enduro"""
    B=Bau(only,tausch);node,mk=B.node,B.mk;en=lambda p:p.xf(t=EN);gt=lambda k:B.tausch.get(k)
    # ---- Rahmen, Motor, Abgas
    B.bloecke('frame',{'rahmen':frame_tubes,'tank':tank,'seitendeckel':lambda:side_cover(1)+side_cover(-1),'kasten':airbox,'motor':lambda:en(engine_case()),'kleinteile':frame_bits,'heckbock':laschen_heck})
    B.motor(EN);node('luftfilter__stock','frame',intake_hose);B.abgas(gt('abgas') or ABGAS);B.benutzt.add('abgas')
    for v in('stock','hoecker','lang'):node('sitzbank__'+v,'frame',lambda v=v:seat(v))
    for v in('stock','kurz','enduro'):node(f'kotfluegel__{v}__h','frame',lambda v=v:fender_rear(v))
    node('extra__nitro','frame',lambda:nitro().xf(aim((-1,0,0),(0,-.5,1)),(150,-926,741))+extra_brk(0))
    node('extra__rakete','frame',lambda:rocket().xf(aim((0,.2,.98),(0,1,0)),(0,-929,714),.9)+extra_brk(1))
    node('unterlicht__led','frame',lambda:ledstrip([(-52,120,214),(-52,-60,196),(-52,-190,182)]).both())
    B.federbeine(SHO,SHU)
    # ---- Serienteile, die der Bausatz teile.glb ersetzen kann
    node('heckbock','frame',heckbock)                                             # Arme fuer Ruecklicht und Blinker: bike_visual blendet sie aus, wenn beides ab ist
    node('gepaeck__stock','frame',rack,(0,-842,668));node('extra__ohne','gepaeck__stock',rackgurt,(0,-842,668));node('ruecklicht__stock','frame',lambda:taillight().xf(aim((0,-1,-.03)),TL)+heckplatte(),TL);node('kennzeichen__stock__arm','frame',kennzeichen_arm,KM)
    for q,s in(('l',-1),('r',1)):
        node('blinker__stock__h'+q,'frame',lambda s=s:rear_blinker(s),(s*40,-894,600));node('blinker__stock__v'+q,'steer',lambda s=s:front_blinker(s),BV*[s,1,1],FR);node('fussrasten__stock__'+q,'frame',lambda s=s:footpeg(100).xf(aim((s,0,.035)),(s*88,-127,252)),(s*88,-127,252));node('fussraster_'+q,'frame',lambda s=s:passpeg(s),RASTE_H*[s,1,1])
    # ---- Lenkung
    B.bloecke('steer',{'bruecken':lambda:fk(fork_bridges()),'lampenhalter':headlight_brk,'tachohalter':speedo_brk,'bremszug':brake_cable},None,ST,FR)
    for v in('stock','sport'):node(f'gabel__{v}__o','steer',lambda v=v:fk(fork_uppers(v)),ST,FR)
    bars={v:bar_controls(v) for v in('stock','enduro','stummel')} if tausch is None or 'lenker' not in B.tausch else B.tausch['lenker'];B.benutzt.add('lenker')
    for v,q in bars.items():node('lenker__'+v,'steer',q[0],ST,FR)
    B.haende({v:q[1:] for v,q in bars.items()},'steer',FR);sp=bars['stock'][1]+bars['stock'][3]@V3([14,20,-30.])
    node('scheinwerfer__stock','steer',lambda:headlight().xf(aim(HLN),HLC),ST,FR);node('scheinwerfer__led','steer',lambda:headlight('led').xf(aim(HLN),HLC),ST,FR);node('scheinwerfer__maske','steer',lambda:headlight_mask().xf(aim((0,1,.02)),HLC+[0,22,0]),ST,FR)
    node('tacho__stock','steer',lambda:speedo_pod().xf(aim(SPN,SPU),SPC),SPC,FR);node('kotfluegel__enduro__v','steer',fender_enduro,ST,FR)
    node('spiegel__stock','steer',lambda:mirror_round().xf(t=sp),sp,FR);node('spiegel__sport','steer',lambda:mirror_sport().xf(t=sp),sp,FR);node('spiegel__sport__r','steer',lambda:mirror_sport().mir().xf(t=sp*[-1,1,1]),sp*[-1,1,1],FR)
    # ---- Gabel unten, Raeder, Bremsen, Schwinge
    node('fork_lower','steer',None,AF,FR)
    for v in('stock','sport'):node(f'gabel__{v}__u','fork_lower',lambda v=v:fk(fork_lowers(v)),AF,FR)
    for v in('stock','kurz'):node(f'kotfluegel__{v}__v','fork_lower',lambda v=v:fender_front(v),AF,FR)
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),30),AF+[33,0,0]);bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0])
    node('swingarm',None,swingarm,PIV)
    for v in('stock','renn'):node(f'bremsen__{v}__v','fork_lower',lambda v=v:bv(brake_plate(v)),AF,FR);node(f'bremsen__{v}__h','swingarm',lambda v=v:bh(brake_plate(v)),AR)
    node('bremsen__scheibe__v','fork_lower',lambda:fk(onx(caliper(),(36,0,0)))+caliper_brk(),AF,FR);node('bremsen__scheibe__h','swingarm',lambda:bh(brake_plate('renn')),AR)
    node('wheel_f','fork_lower',lambda:onx(hub(),AF),AF);B.rad('v','wheel_f',AF,scheibe=True);node('wheel_r','swingarm',lambda:onx(hub(),AR),AR);B.rad('h','wheel_r',AR)
    # ---- Bedienteile
    SWB=V3([0,*(SW+EN[1:])]);node('kickstarter','frame',lambda:kickstarter(SWB),SWB);node('gear_lever','frame',lambda:gearlever(SWB),SWB);node('brake_pedal','frame',brakepedal,V3([0,-168,204]));node('kickstand','frame',mainstand,V3([0,-150,196]))
    # ---- Marker: Fahrer, Licht, Anbauteile (Lage der Anbauteile: docs/ARCHITEKTUR.md, ERWEITERUNG 1)
    m={'ik_seat':('frame',(0,-342,773)),'ik_pass_seat':('frame',(0,-636,776)),'fx_rakete':('frame',(0,-936,683),(0,-.2,-.98),(0,1,0)),'light_head':('steer',HLC+[0,14,0],(0,1,-.055)),'light_tail':('frame',TL+[0,-96,0],(0,-1,0)),'cam_fp':('frame',(0,-205,1405),(0,1,-.10)),
       'anb_kennzeichen':('frame',fpt(*FH,-74.3)),'anb_kennzeichen__kurz':('frame',KM),'anb_kennzeichen__enduro':('frame',KM),'anb_kennzeichen_seite':('swingarm',AR+[-92,0,0]),'anb_ruecklicht':('frame',TL),'anb_gepaeck':('frame',(0,-842,668)),'anb_spoiler':('frame',(0,-840,657)),'anb_extra':('frame',(0,-926,691)),'anb_deko':('frame',(0,-981,701)),
       'anb_bug':('frame',(0,40,190)),'anb_buegel':('frame',(0,60,330)),'anb_verkleidung':('steer',HLC),'anb_verkleidung_rahmen':('frame',(0,287,796)),'anb_tacho':('steer',SPC)}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*138,-127,271)),'ik_pass_foot_'+q:('frame',(s*172,-420,314)),'ik_pass_hand_'+q:('frame',(s*77,-815,828)),'anb_raste_'+q:('frame',(s*88,-127,252)),'anb_blinker_v'+q:('steer',BV*[s,1,1]),'anb_blinker_h'+q:('frame',(s*40,-894,600),(0,-1,0))})
    B.marken(m)
    for n,e in(('speedo','steer'),('speedo_nadel','speedo')):node(n,e,(lambda:needle().xf(np.stack([np.cross(SPU,SPN),SPU,SPN],1),SPC)) if n!='speedo' else None,SPC,dirR(SPU,SPN))
    return B.fertig()
SPC=V3([74,331,978.]);SPN=unit((0,-.40,.917));SPU=unit(np.cross(SPN,[1,0,0]) if np.cross(SPN,[1,0,0])[1]>0 else -np.cross(SPN,[1,0,0]))
HLC=V3([0,446,842.]);HLN=unit((0,1,-.035))
def speedo_brk():
    p=P();a=SPC-SPN*64;p.add(tube([a+SPN*4,a-SPN*12+[-6,-8,0],fp(48,-34,712)],6,12,fil=8),'schwarz');p.add(tube(spline([SPC-SPN*86,SPC-SPN*120+[0,6,0],fp(46,30,620),fp(26,6,560)],30),3,8,caps=None),'gummi')
    for i in(-1,0,1):p.add(tube(spline([SPC-SPN*60+[i*9,14,0],SPC-SPN*92+[i*7-10,18,0],HLC+[20+i*6,-88,24]],12),1.7,6,caps=None),'gummi')
    return p
def headlight_brk():
    p=P()
    for s in(1,-1):
        a=fp(s*(HX-10),24,566);p.add(tube([fp(s*66,14,524),fp(s*66,42,540),HLC+[s*70,-34,-26],HLC+[s*72,-26,0]],6,12,fil=20),'schwarz');p.add(lathe([(0,0),(9,0),(9,4),(6,6),(0,6)],18,.8).xf(aim((s,0,0)),HLC+[s*71,-26,0]),'schwarz');p+=bolt(8,13,5).xf(aim((s,0,0)),HLC+[s*77,-26,0])
    for i in range(4):p.add(tube(spline([HLC+[-14+i*9,-90,-4],HLC+[-12+i*8,-116,-20-i*8],fp(-12+i*7,-14,560)],14),1.8+.3*(i%2),6,caps=None),'gummi')
    return p
BV=fp(HX+18,10,528)                                                              # Blinkerfuss vorn rechts (an der unteren Gabelbruecke)
def front_blinker(s):b=V3([s*180,401,733]);return blinker().xf(aim((0,1,0)),b)+stalk(BV*[s,1,1],b+[-s*17,-34,0])
def caliper_brk():
    p=P();q=fp(0,0,0);p.add(ext(fillet([(-16,20),(16,20),(-22,96),(-52,86)],[8,8,8,8],20,True),-3,3,1.2).xf(V3([FR@V3([0,1,0]),FR@V3([0,0,1]),[1,0,0]]).T,fp(66,-14,0)),'schwarz');b=fp(62,34,560);c=spline([b,fp(60,36,480),fp(70,-40,330),fp(66,-60,180),fp(58,-58,112)],50);p.add(tube(c,3.6,9,caps=None),'gummi_flex',lambda V:sstep(0,.85,np.clip(((fp(0,0,560)-V)@FR[:,2])/450,0,1)));return p
def kickstarter(o):
    p=P();Q=lambda y,z,x:V3([-abs(x),*RP(y,z,x)[1:]]);p.add(sdf_geo(lambda x,y,z:smin(smax(np.sqrt((y-o[1])**2+(z-o[2])**2)-14.5,np.abs(x+111)-9,2.5),s_cap(x,y,z,(-112,o[1],o[2]),(-113,o[1]+9,o[2]+32),9,10.6),5),(-124,o[1]-18,o[2]-18),(-98,o[1]+24,o[2]+48),1.9,tris=1000),'alu')
    p.add(tube([Q(-106,300,113),Q(-97,352,117),Q(-112,389,124),Q(-160,393,128),Q(-262,397,130)],[(0,7.5),(.6,7.2),(1,6.4)],16,fil=[0,60,30,60,0]),'chrom');p.add(lathe([(0,0),(9,0),(9,3),(11.5,4),(11.5,46),(8,49),(0,49)],20,1.5).xf(aim((-1,0,0)),Q(-272,396,122)),'gummi');p.add(lathe([(7,-8),(9,-8),(9,0)],18,.5).xf(aim((-1,0,0)),Q(-272,396,122)),'stahl');p+=bolt(6,10,5).xf(aim((0,.3,1)),(-111,o[1]-2,o[2]+14));p+=bolt(8,13,4).xf(aim((-1,0,0)),(-120,o[1],o[2]));return p
def gearlever(o):
    p=P();Q=lambda y,z,x:V3([-abs(x),*RP(y,z,x)[1:]]);a=V3([-104,o[1]+4,o[2]-4]);b=Q(-66,263,112);c=Q(-10,247,116);e=Q(26,239,118)
    def f(x,y,z):
        d=s_cap(x*1.5-a[0]*.5,y,z,a,b,10,8.5);d=np.minimum(d,s_cap(x*1.5-b[0]*.5,y,z,b,c,8.5,7));d=np.minimum(d,s_cap(x*1.5-c[0]*.5,y,z,c,e,7,7.5));d=smin(d*.7,smax(np.sqrt((y-o[1])**2+(z-o[2])**2)-16,np.abs(x+103)-7,2),5);return d
    p.add(sdf_geo(f,(-128,o[1]-20,o[2]-60),(-94,e[1]+12,o[2]+20),2.0,tris=1500),'alu');p.add(lathe([(0,0),(9,0),(9,2),(11.5,3),(11.5,16),(10.4,17),(10.4,19),(11.5,20),(11.5,34),(9,37),(0,37)],20,.8).xf(aim((-1,0,0)),e+[-5,0,0]),'gummi');return p
def brakepedal():
    p=P();q=[(84,-168,204),(100,-150,204),(118,-110,206),(142,-46,210),(146,-10,222),(146,14,232)];p.add(tube(q,[(0,7.5),(1,6.2)],14,fil=[0,12,30,20,14,0]),'schwarz');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(146,8,235),(17,13,4),2.5),(126,-8,228),(166,24,242),1.8,tris=300),'stahl')
    for i in range(4):p.add(ext(rrect(30,2.4,.8),0,1.8,.4,k=1).xf(t=(146,-1+i*6,238.6)),'gummi')
    p.add(rev([(9,-70),(9,96)],18).xf(AX,(0,-168,204)),'schwarz');p.add(sdf_geo(lambda x,y,z:s_cap(x,y,z,(-72,-168,204),(-74,-206,292),8,6.5),(-84,-216,192),(-60,-156,302),2.2,tris=300),'schwarz');p.add(spring((-66,-196,206),(-66,-216,262),6,1.3,9,6,10),'stahl');return p
@cached
def mainstand():
    p=P();O=V3([0,-150,196.])
    def f(x,y,z):
        X=np.abs(x);d=s_cyl(x,y,z,O+[-50,0,0],O+[50,0,0],15,3);k=V3([40,-140,150.]);e=V3([98,-92,8.]);l=s_cap(X,y*1.0,z,O+[34,2,-8],e,15,10.5);l=smax(l,np.abs((y-O[1])*.955+(z-O[2])*.30)*1-9,4);d=smin(d,l,10);d=smin(d,s_box(X,y,z,(101,-84,6),(10,17,6),3),6);d=smin(d,s_cap(x,y,z,(-46,-140,128),(46,-140,128),7.5),8);return d
    p.add(sdf_geo(f,(-118,-172,-3),(118,-60,216),2.6,tris=1700),'motor');p.add(tube([(-62,-150,196),(-96,-160,196),(-128,-214,196)],6.5,12,fil=16),'schwarz');p.add(tube([(-124,-206,196),(-134,-224,196)],9.5,14,bev=2),'gummi');return p
def passpeg(s,L=100):
    """Beifahrerraste, hochgeklappt; Ursprung = Gelenk"""
    p=P();h=RASTE_H*[s,1,1];d=unit((s*.10,.30,.95));p.add(sdf_geo(lambda x,y,z:smax(smin(s_box(x,y,z,(h[0],h[1],h[2]-4),(12,11,16),3),s_cap(x,y,z,h,h+d*22,11,10),5),-s_box(x,y,z,(h[0],h[1],h[2]-14),(6,20,10),1),1),(h[0]-18,h[1]-18,h[2]-26),(h[0]+20,h[1]+26,h[2]+34),1.9,tris=800),'alu');p+=footpeg(L).xf(aim(d),h+d*20);p+=bolt(8,13,5).xf(aim((0,-1,0)),h+[0,-11,-2]);return p

if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)),'moped_technik.py')):                          # Technikteile (Lenker, Halter, Bedienteile, Abgasweg) kommen aus moped_technik.py
    import moped_technik as TK
    if hasattr(TK,'s51'):TK.s51(globals())
if __name__=='__main__':hauptprogramm('s51',build)
