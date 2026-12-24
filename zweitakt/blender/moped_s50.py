#!/usr/bin/env python3
"""SIMSON S50 B2 – baut auf moped_s51.build(only,tausch) auf und ersetzt, was am Vorbild anders ist: rundlicher Tank mit Kniemulde,
Zuendschloss ohne Hebel, Strebe am vorderen Schutzblech, Motor M53 (eifoermiger Deckel, 3 Gaenge, kastiger Zylinder), verkleidete Federbeine,
flacher Lenker, Blinker direkt an der Lampe, Tacho in der Mitte, blaue Schrift und Zeichen "B S50" (tex/dekor_s50.png).
  python3 blender/moped_s50.py [Schalter wie moped_s51.py]"""
import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_bau import *
import moped_s51 as S
import moped_s51_blech as BL
FR,AF,EN,fp,ytab,sstep,surf_x=S.FR,S.AF,S.EN,S.fp,S.ytab,S.sstep,S.surf_x
SX=V3([[0,0,1.],[1,0,0],[0,1,0]])                                                # Profil (y,z) -> quer durch das Fahrzeug
# ================================================================ Gemeinsames fuer S50 und Enduro
uv_tank,uv_deckel=S.uv_tank,S.uv_deckel                                           # gemeinsamer Atlas 526 x 789 mm (moped_tex.dekor_sreihe)
def federbein(q,teil):
    """Bauteil aus shock() an die Aufhaengung der S-Reihe setzen (Fahrzeuglage wie Bau.federbeine)"""
    z=aim(S.SHO-S.SHU,(0,1,0))[:,2];return q[teil].xf(np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1),S.SHO*[0,1,1])
def strahl(fn,o,d,hi=420.):
    """Schnittpunkte der Strahlen o+t*d (von innen) mit der Flaeche fn=0"""
    o=V3(o,float);d=V3(d,float);d/=np.linalg.norm(d,axis=1,keepdims=True);a=np.zeros(len(o));b=np.full(len(o),hi)
    for _ in range(28):m=(a+b)/2;q=o+d*m[:,None];i=fn(q[:,0],q[:,1],q[:,2])<0;a=np.where(i,m,a);b=np.where(i,b,m)
    return o+d*((a+b)/2)[:,None]
# ================================================================ Tank: hoeher und rundlicher als bei der S51 (Form aus ref/s51/s50.jpg eingemessen), hinten eine flache Kniemulde mit weicher Kante
TS=[(-173,682),(-174,790),(-160,822),(-131,845),(-84,859),(-22,867),(40,864.5),(115,856),(165,851),(205,842),(232,822),(246,792),(252,760),(245,739),(200,719),(150,697),(90,672),(20,650),(-40,644),(-96,660),(-150,684)]
TR=[10,40,40,60,0,60,60,0,60,40,30,40,30,16,60,60,60,60,60,60,20]
_TU=S.Umriss(TS,TR)
UY=[-170,-150,-96,-40,20,90,150,200,245];UZ=[688,684,660,644,650,672,697,719,739]                                                 # Unterkante
KY=[-174,-119,-82,-23,20,58,122,176,215,250];KZ=[716,704,696,690,696,708,732,752,765,774]                                        # Umlenkung Flanke/untere Schraege
ZO=lambda y:ytab(y,[-174,-160,-131,-84,-22,40,115,165,205],[800,820,843,857,866,863.5,855.5,850.5,842])                             # Oberkante
tank_w=lambda y:ytab(y,[-187,-150,-60,40,120,200,260],[100,106,112,115,113,107,96])
tank_xf=lambda y:ytab(y,[-174,-60,60,250],[46,50,30,30])
def tank_sdf(x,y,z,rec=True):
    X=np.abs(x);W=tank_w(y);zc=ytab(y,KY,KZ);zb=ytab(y,UY,UZ);zz=z+X*X*.0012*sstep(720,820,z)
    d=S.rmax(_TU(y+X*0,zz),X-(W-7.*np.clip((z-752)/90.,-1,1)**2),12+20*sstep(750,820,z));s=(W-tank_xf(y))/np.maximum(zc-zb,20);d=smax(d,(X-(W-(zc-z)*s))/np.sqrt(1+s*s),34)     # bauchige Flanke, rund nach unten eingezogen
    d=smax(d,((X-W)+(y-(188+(822-z)*.36)))/1.4142,26);d=smax(d,((X-W)-(y+174)*.9+34)/1.345,26)                                    # vorn und hinten rund
    yk=ytab(z,[690,697,721,762,794,820,846],[-18,-14,-1,15,22,18,4]);t=W-X;m=smax(smax(W-9.5-X,(y-yk+t*1.7)/1.97,14),(z-(ZO(y)-21)+t*1.1)/1.49,12)
    d=smax(d,-m,4.+9.*(1-np.exp(-((y-4)**2+(z-838)**2)/1500.)))                                                                   # Kniemulde: vorn oben scharf, sonst weich
    if rec:d=d+1.2*(1-sstep(12,17,X))*sstep(806,826,zz)*sstep(-150,-120,y)*(1-sstep(190,206,y))                                # Rinne mit der Naht oben
    return S.stutzen(d,x,y,z,861.,-.06)
@S.cached
def tank():
    p=P((S.hautuv(sdf_geo(tank_sdf,(-122,-182,600),(122,262,884),2.2,tris=9300),tank_w,ZO,-176,254),'lack',dict(uv2=uv_tank)));p.add(S.tank_naht(tank_sdf,lambda y:ytab(y,UY,UZ),cy=40.,y0=-174,y1=250,hoch=3.4),'lack',dict(uv2=uv_tank));p.add(S.tankhals(861.,-.06),'lack',dict(uv2=uv_tank));p+=S.tankdeckel(875.,neig=-3.4);return p
def deckel():
    """Deckel wie bei der S51, links ohne Schalthebel: das Zuendschloss ist hier nur ein Schluesselloch"""
    return S.side_cover(1)+BL._deckel(-1,False).mir()
def bank():return S.seat('stock',None)
def strebe():
    """Rundstab D 9 schraeg durch das vordere Schutzblech, Enden flachgedrueckt und genietet, in der Mitte am Gusshalter"""
    p=P();m='lack2'
    for s in(1,-1):
        a=V3([s*53.4,724,505]);b=V3([s*55.2,300,309]);k=a+(b-a)*.48;k[0]=s*61;e=unit(b-a);p.add(tube(spline([a+e*16,(a+k)/2+[s*2.5,0,0],k,(b+k)/2+[s*2,0,0],b-e*16],14),4.5,9,caps=None),m)
        for q,d in((a,e),(b,-e)):p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,q+d*19,q+d*13,4.6,4.4),smax(s_cap(x,y,z,q+d*10,q-d*3,7.6,7.6),np.abs(x-q[0]-s*.4)-1.5,1),5),q-20,q+20,1.7,tris=260),m);p+=S.niet(q+[s*2.0,0,0],(s,0,0),4.4)
        p+=bolt(6,10,4).xf(aim((s,0,0)),k+[s*4.2,0,0]);p.add(ext(rrect(16,26,4),-1.3,1.3,.6).xf(aim((s,0,0),e),k-[s*4.6,0,0]),m)
    return p
# ================================================================ Motor M53: eifoermiges Gehaeuse, glatter Lichtmaschinendeckel, 3 Gaenge
def _ei(rand=0):
    from shapely.geometry import Point
    from shapely.ops import unary_union
    g=unary_union([Point(12,0).buffer(65),Point(-62,22).buffer(63),Point(*SW).buffer(29)]).convex_hull.buffer(rand);return ccw(V3(g.exterior.simplify(.35).coords)[:-1])
@cached
def motor_m53():
    p=P();ax=ZF[:,2];LG=ph((-64,388));LU=ph((-150,250));E=_ei();cy=lambda y,z,c,r:np.sqrt((y-c[0])**2+(z-c[1])**2)-r
    def case(x,y,z):
        d=s_ext(s_poly(y,z,E)+2.5,x,-52,38,4);d=smin(d,s_ext(cy(y,z,(0,0),71),x,-50,48,4),6);w=y*ax[1]+z*ax[2];v=y*ZF[1,1]+z*ZF[2,1];d=smin(d,s_box(x,v,w,(0,0,56),(50,50,22),7),9)
        d=smin(d,smin(s_cyl(x,y,z,(-20,*LG),(20,*LG),12,2),s_box(x,y,z,(0,LG[0]+6,LG[1]-22),(7,14,20),3),6),7);return smin(d,s_cyl(x,y,z,(-24,*LU),(24,*LU),12,2),8)-2
    p.add(sdf_geo(case,(-58,-216,-82),(56,92,114),2.4,tris=4200),'motor');p.add(ext(inset(E,1.2),-1.0,.4,0,k=1).xf(aim((1,0,0))),'schwarz')
    scr=[(66,34),(58,-42),(-20,-58),(-10,74),(-96,72),(-120,-40)]                                                    # Deckelschrauben links
    def links(x,y,z):
        X=-x;st=sstep(0,14,(-112-(y-.12*z)));d2=s_poly(y,z,E);d=s_ext(d2,X,49,80-12*st,13)                             # weich gerundeter Deckel
        for s in scr:d=smin(d,s_ext(cy(y,z,s,8),X,49,79,2),5)
        r=cy(y,z,KW,0);d=smin(d,s_ext(r-51,X,60,87,3),4);d=smax(d,-s_ext(r-44.5,X,83.6,120,1.5),1.2);d=smin(d,s_ext(r-21,X,60,89.5,3),3)
        return smin(d,s_ext(cy(y,z,SW,17),X,55,97,3),10)
    p.add(sdf_geo(links,(-101,-206,-70),(-48,86,92),1.9,tris=6200),'motor')
    L=aim((-1,0,0),(0,0,1))
    for s in scr:p+=bolt(6,10,3.6,washer=False,typ='slot').xf(L,(-79,*s))
    p+=bolt(14,21,4.5,washer=True,typ='slot').xf(aim((-1,0,0),(0,.6,1)),(-80,28,46));p.add(lathe([(0,0),(12,0),(12,1.4),(9.5,2.6),(0,2.6)],28,.5).xf(L,(-89.2,*KW)),'gummi')
    p.add(text_geo('SIMSON',FB,11.5,2.2,.8,.35).xf(L,(-80,24,-20)),'alu');o=V3([(0,-13),(13,0),(0,13),(-13,0)]);p.add(ext(o,0,1.3,.4,[o*.80],k=1,bot=False).xf(L,(-80,40,11)),'alu')
    for g,m,b in engine_case(3).it[1:]:                                                                             # rechte Seite und Anschluesse wie M541, aber glatter Deckel
        V=g.V
        if V[:,0].max()<-46 or V[:,0].min()>86 or np.ptp(V[:,0])<2 or np.allclose(V.mean(0)[0],0,atol=1.):continue
        p.add(g,m,b)
    p.add(lathe([(0,0),(60.5,0),(62,1.4),(62,3.4),(60,4.6),(56,4.9),(54.6,4.1),(0,4.6)],72,.9).xf(AX,(88.6,0,0)),'motor');p.add(text_geo('SIMSON',FB,13,1.8,.9,.4).xf(aim((1,0,0)),(93,-6,-25)),'alu')
    for a in(35,155,275):p+=bolt(5,9,3,washer=False,typ='slot').xf(aim((1,0,0),(0,math.cos(a),math.sin(a))),(93,48*math.cos(rad(a)),48*math.sin(rad(a))))
    return p
def zylinder_m53():
    """Zylinder und Kopf als kantiger Block: eng stehende, vorn abgeschraegte Rippen, oben Laengsrippen"""
    p=P();o=fillet([(-58,-62),(58,-62),(58,44),(43,63),(-43,63),(-58,44)],[4,4,7,7,7,7],22,True);m='motor'
    p.add(lathe([(0,60),(41,60),(41,150),(0,150)],40,1),m);p.add(ext(rrect(94,94,10),72,79,1.2),m);p.add(ext(rrect(58,84,8),62,146,1),m);p.add(ext(rrect(46,58,8),80,112,2).xf(t=(0,36,0)),m);p.add(ext(rrect(48,50,8),104,128,2).xf(t=(0,-42,0)),m)
    for i in range(9):s=1-.05*max(0,2-i)/2;z=84+i*7.6;p.add(ext(o*s,z-1.25,z+1.25,.7,k=1),m)
    p=zy(p);c=zp(0,-66,116);p.add(ext(fillet([(-30,-9),(-20,-15),(20,-15),(30,-9),(30,9),(20,15),(-20,15),(-30,9)],4,30,True),0,6,1).xf(aim(-ZF[:,1],ZF[:,2]),c),'motor')
    for s in(1,-1):p+=bolt(6,typ='mutter').xf(aim(-ZF[:,1]),c+[s*24,0,0]-ZF[:,1]*6)
    c=zp(0,60,93);p.add(ext(V3([((23+(2.2 if (i//2)%2 else 0))*math.cos(2*math.pi*i/48),(23+(2.2 if (i//2)%2 else 0))*math.sin(2*math.pi*i/48)) for i in range(48)]),0,13,1,k=1).xf(aim(ZF[:,1]),c),'stahl')
    h=P();h.add(ext(rrect(92,100,10),146,182,2),m);h.add(ext(o,150.6,158.0,1.4,k=1),m)
    for z in(166,175.4):h.add(ext(o*[1,1],z-1.4,z+1.4,.8,k=1),m)
    from shapely.geometry import Polygon,box
    pr=Polygon(fillet([(-61,182),(61,182),(61,189),(34,209),(-50,213),(-61,204)],[1,1,3,6,6,5],25,True));h.add(ext(o,182,185.4,1.0,k=1),m);fx=V3([[0,0,1.],[1,0,0],[0,1,0]])
    for i in range(-4,5):
        x=i*13.2;q=pr if abs(i)>1 else pr.difference(Polygon(circle(24,24,(2,200)))).difference(box(-22,196,26,260))
        for g in(q.geoms if hasattr(q,'geoms') else [q]):
            if g.area>50:h.add(ext(V3(g.exterior.coords)[:-1],x-1.5,x+1.5,.9,k=1).xf(fx),m)
    for sx in(1,-1):
        for sy in(-38,34):h+=bolt(8,13,6.5).xf(t=(sx*33,sy,185))
    pl=P((lathe([(12,-4),(12,2),(9,3),(9,5),(7,6)],20,.5),'stahl',None));pl.add(hexa(20.8,11).xf(t=(0,0,4)),'stahl');pl.add(lathe([(6.4,14),(6.2,20),(5.2,22),(5.2,40),(3,42)],16,.8),'keramik')
    pl.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,(0,0,20),(0,0,49),10.5,3),smin(s_cap(x,y,z,(0,0,46),(0,-24,56),9.4,8.4),s_cap(x,y,z,(0,0,24),(0,0,30),12),3),6),(-15,-36,14),(15,14,68),1.6,tris=1100),'plastik');pl.add(lathe([(8.6,0),(9,2),(9,8),(7,10),(6.6,20),(4.6,24),(3.6,26)],16,.6).xf(aim((0,-24,10)),(0,-24,56)),'gummi')
    h+=pl.xf(rotm((0,0,1),-28)@rotm((1,0,0),-8),(0,2,178+6));return p+zy(h)
# ================================================================ Federbeine mit Chromhuelse, Lampe, Blinker
def federbein_o():
    q=shock('stock',S.SHL,S.SHO[0]);L=S.SHL;h=lathe([(26.4,-L*.53),(27.6,-L*.53-1.2),(28.6,-L*.53),(28.6,-L*.53+5),(27.4,-L*.53+7),(27.4,-24),(25.5,-15),(19,-10.5),(12,-10.5)],40,1.0);i=rev([(26.2,-L*.53),(26.2,-24)],40).flip();e=P((h,'chrom',None),(i,'plastik',None));q['o']+=e.xf(t=(S.SHO[0],0,0))+e.xf(t=(-S.SHO[0],0,0));return federbein(q,'o')
SPC=V3([0,336,986.]);BV=S.HLC+V3([77,-26,0])                                      # Tacho mittig; Blinkerfuss am Lampenbolzen
def blinker_v(s):b=V3([s*133,S.HLC[1]-10,S.HLC[2]+2]);return blinker().xf(aim((0,1,0)),b)+stalk(BV*[s,1,1],b+[-s*15,-22,0])
def lampe():
    p=headlight('stock',78);p.add(ext(fillet([(-9,0),(9,0),(5,22),(-5,22)],[1,1,3,3],20,True),0,1.4,.5).xf(aim((0,1,.25),(0,0,-1)),(0,80,-4)),'chrom');return p.xf(aim(S.HLN),S.HLC)
S.FORMEN['s50']=([(0,0,0),(-56,0,0),(-104,3,18),(-150,2,34),(-206,-14,38),(-346,-86,32)],[0,40,50,55,60,0])
def lenker():return {'stock':S.bar_controls('s50'),'enduro':S.bar_controls('enduro'),'stummel':S.bar_controls('stummel')}
def build(only=None,tausch=None):
    t={'frame.tank':tank,'frame.seitendeckel':deckel,'kotfluegel__stock__v':lambda:S.fender_front('stock')+strebe(),'frame.motor':lambda:motor_m53().xf(t=EN),'zylinder__stock':lambda:zylinder_m53().xf(t=EN),'sitzbank__stock':bank,
       'daempfer__stock':federbein_o,'scheinwerfer__stock':lampe,'blinker__stock__vl':lambda:blinker_v(-1),'blinker__stock__vr':lambda:blinker_v(1),'anb_blinker_vl':BV*[-1,1,1],'anb_blinker_vr':BV}
    if only is None or any(k.startswith(('steer','lenker','griffe','spiegel')) or 'lenker'.startswith(k) for k in only):t['lenker']=lenker()
    t.update(tausch or {});alt=S.SPC;S.SPC=SPC
    try:return S.build(only,t)
    finally:S.SPC=alt
if __name__=='__main__':hauptprogramm('s50',build)
