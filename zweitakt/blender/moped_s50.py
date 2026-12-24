#!/usr/bin/env python3
"""SIMSON S50 B2 – baut auf moped_s51.build(only,tausch) auf und ersetzt, was am Vorbild anders ist: kantiger Tank ohne Sicke, gewoelbte
Seitendeckel mit Falzrand und Praegung, Sitzbank mit hellem Keder, Motor M53 (eifoermiger Deckel, 3 Gaenge, kastiger Zylinder), verkleidete
Federbeine, flacher Lenker, Blinker direkt an der Lampe, Tacho in der Mitte, eigene Schriftzuege (tex/dekor_s50.png).
  python3 blender/moped_s50.py [Schalter wie moped_s51.py]"""
import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_bau import *
import moped_s51 as S
FR,AF,EN,fp,ytab,sstep,surf_x=S.FR,S.AF,S.EN,S.fp,S.ytab,S.sstep,S.surf_x
SX=V3([[0,0,1.],[1,0,0],[0,1,0]])                                                # Profil (y,z) -> quer durch das Fahrzeug
# ================================================================ Gemeinsames fuer S50 und Enduro
def uv_tank(V,N):
    """Atlas 526 x 789 mm (moped_tex.dekor, Stil s50/s51e): rechts oben, links in der untersten Zeile"""
    y=V[:,1];r=N[:,0]>=0;return np.stack([np.clip(np.where(r,(y+210)/526.,(290-y)/526.),0,.9985),np.clip((856-V[:,2]+np.where(r,0,526))/789.,0,.9985)],1)
def uv_deckel(V,N):y=V[:,1];return np.stack([np.clip(np.where(V[:,0]>=0,(y+365)/526.,(-45-y)/526.),0,.9985),np.clip((903-V[:,2])/789.,0,.9985)],1)
def tank_aus(TS,fn,tris=8600):
    """Tank aus Seitenprofil TS und Abstandsfunktion fn: Blech, umlaufende Falznaht, Tankdeckel der S51"""
    p=P((sdf_geo(fn,(-128,-196,582),(128,292,852),2.2,tris=tris),'lack',dict(uv2=uv_tank)));n=len(TS)
    ys=np.concatenate([np.linspace(-181,-60,14),np.linspace(-45,266,30)]);zb=np.array([min(TS[k][1]+(TS[(k+1)%n][1]-TS[k][1])*((y-TS[k][0])/(TS[(k+1)%n][0]-TS[k][0]+1e-9)) for k in range(n) if min(TS[k][0],TS[(k+1)%n][0])<=y<=max(TS[k][0],TS[(k+1)%n][0]) and abs(TS[k][0]-TS[(k+1)%n][0])>1e-6) for y in ys]);zz=zb+7
    xx=surf_x(fn,ys,zz,4,126);R=np.stack([xx+1.2,ys,zz],1);front=[V3([xx[-1]*math.cos(t),ys[-1]+10*math.sin(t),zz[-1]+7*math.sin(t)]) for t in np.linspace(.25,math.pi-.25,9)];back=[V3([-xx[0]*math.cos(t),ys[0]-3*math.sin(t),zz[0]]) for t in np.linspace(.15,math.pi-.15,9)]
    p.add(sweep(resample(np.concatenate([R,V3(front),(R*[-1,1,1])[::-1],V3(back)]),110,True),rrect(9,3.0,1.4,95),closed=True,up=(0,0,1)),'lack');p.it+=S.tank().it[2:];return p
def federbein(q,teil):
    """Bauteil aus shock() an die Aufhaengung der S-Reihe setzen (Fahrzeuglage wie Bau.federbeine)"""
    z=aim(S.SHO-S.SHU,(0,1,0))[:,2];return q[teil].xf(np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1),S.SHO*[0,1,1])
def strahl(fn,o,d,hi=420.):
    """Schnittpunkte der Strahlen o+t*d (von innen) mit der Flaeche fn=0"""
    o=V3(o,float);d=V3(d,float);d/=np.linalg.norm(d,axis=1,keepdims=True);a=np.zeros(len(o));b=np.full(len(o),hi)
    for _ in range(28):m=(a+b)/2;q=o+d*m[:,None];i=fn(q[:,0],q[:,1],q[:,2])<0;a=np.where(i,m,a);b=np.where(i,b,m)
    return o+d*((a+b)/2)[:,None]
def keder(fn,w,oben,y0,y1,zc=728.,r=2.6,m='keramik',ab=5.):
    """Keder auf der Oberkante der Bank: w(y) halbe Breite, oben(y) Hoehe"""
    y=np.linspace(y0,y1,46);s=strahl(fn,np.stack([y*0,y,y*0+zc],1),np.stack([w(y)-ab,y*0,oben(y)-ab-zc],1));t=np.linspace(-1,1,15)[1:-1]
    e=lambda yy,dy:strahl(fn,np.stack([t*(w(yy)-ab)*.97,t*0+(yy-dy*150),t*0+zc],1),np.stack([t*0,t*0+dy*150,t*0+oben(yy)-ab-zc],1))
    c=np.concatenate([s,e(y1,-1 if y1<y0 else 1)[::-1],(s*[-1,1,1])[::-1],e(y0,1 if y1<y0 else -1)]);c=resample(c,150,True);return tube(np.concatenate([c,c[:1]]),r,7,caps=None)
# ================================================================ Tank: gerade Flanken, 45-Grad-Fasen, scharfe Kanten
TS=fillet([(-187,684),(-187,786),(-166,809),(-130,816),(50,833),(150,842),(212,845),(240,834),(262,792),(283,742),(283,722),(262,703),(200,667),(100,622),(20,594),(-20,590),(-62,598),(-110,622),(-160,654)],[16,22,20,40,0,0,30,16,30,14,10,20,60,90,40,40,60,60,18],12,True)
def _poly(ys,vs,n):c=np.polyfit(np.asarray(ys,float)/100.,vs,n);return lambda y:np.polyval(c,np.clip(np.asarray(y,float),-200,296)/100.)
tank_w=_poly([-190,-150,-90,-20,60,130,200,245,285],[110,115,120,122.5,121.5,116.5,107.5,99.5,91],4)
tank_o=lambda y:817+(np.asarray(y,float)+130)*.0875-.00004*np.maximum(np.asarray(y,float)-60,0)**2*0
def tank_sdf(x,y,z,rec=True):
    X=np.abs(x);W=tank_w(y);zo=tank_o(y);zc=664+.262*np.sqrt((y+80.)**2+48**2)+.05*(y+80)*(y<-80)*0+np.where(y>-80,.02*(y+80),0);zz=z+X*X*.0005*sstep(720,800,z)
    d2=s_poly(y+X*0,zz,TS);sd=smax((X-(W-np.maximum(z-zc,0)*.055)),(X-(W-(zc-z)*1.0))*.707,17);f=(X-(W-27)+(zz-zo))*.70                   # f = Fase zwischen Flanke und Oberseite
    d=smax(smax(d2,sd,14),f,13);r=np.sqrt((x)**2+(y-80)**2);return smin(d,smax(r-26.5,np.abs(z-820)-26,2),9)
@cached
def tank():return tank_aus(TS,tank_sdf,9000)
# ================================================================ Seitendeckel: staerker gewoelbt, abgesetzter Falzrand, Praegung
CO=S.COd
def relief(y,z):
    """gepraegtes Luefterrad: Ring und drei gebogene Schaufeln, 2,4 mm hoch"""
    u=y+228.;w=z-514.;r=np.sqrt(u*u+w*w)+1e-6;ph_=np.arctan2(w,u);ring=1-sstep(1.0,5.0,np.abs(r-33));b=np.cos(3*(ph_-(r-6)*.050));fl=sstep(-.35,.65,b)*sstep(3,9,r)*(1-sstep(22,27,r));return 2.3*np.maximum(ring,fl)
def deckel_sdf(x,y,z,praeg=True):
    r=np.sqrt(((y+205)/150)**2+((z-510)/125)**2);f=106-13*r*r;d2=s_poly(y,z,CO);d=smin(smax(d2+8,x-f-(relief(y,z) if praeg else 0),20),s_ext(d2,x,50,66,2.5),3);q=np.sqrt((y+205)**2+(z-601)**2);d=d+7.5*(1-sstep(11,25,q))
    return smax(d,-(x-57),.5)
@cached
def deckel():
    p=P((sdf_geo(deckel_sdf,(56,-366,368),(112,-44,640),1.8,tris=10000),'lack',dict(uv2=uv_deckel)))
    p.add(lathe([(0,0),(10.6,0),(11.2,1),(11.2,3.4),(9.4,4.8),(0,4.8)],30,.5).xf(AX,(96.5,-205,601)),'chrom');p.add(ext(rrect(1.8,10,.6),0,.6,0).xf(AX@rotm((0,0,1),-20),(101.2,-205,601)),'schwarz');return p
# ================================================================ Sitzbank: flach, kantig, heller Keder auf der Oberkante, breiter Haltegurt
SS=fillet([(-812,652),(-400,650),(-330,654),(-224,690),(-205,714),(-201,744),(-206,771),(-228,784),(-275,783),(-360,775),(-460,771),(-560,772),(-660,777),(-745,785),(-800,790),(-830,780),(-836,752),(-832,700),(-824,666)],[12,90,60,40,20,20,14,16,60,120,120,120,120,60,24,14,20,60,14],10,True)
def bank_w(y):return ytab(y,[-836,-800,-740,-600,-470,-380,-300,-240,-200],[108,121,127,129,126,118,107,97,88])
def bank_o(y):return ytab(y,[-830,-800,-745,-660,-560,-460,-360,-275,-206],[786,790,785,777,772,771,775,783,778])
def bank_sdf(x,y,z):
    X=np.abs(x);W=bank_w(y);zz=z+X*X*.00035*sstep(700,765,z);d2=s_poly(y+X*0,zz,SS);s=(X-(W-2.6*np.clip((z-690)/80,-.4,1)**2-2.6*np.clip((694-z)/40,0,1)**2))*.99;return smax(d2,s,9+7*sstep(700,770,z))
@cached
def bank():
    fn=bank_sdf;p=P((sdf_geo(fn,(-133,-842,644),(133,-196,798),3.0,tris=4600),'sitz',None));p.add(keder(fn,bank_w,bank_o,-216,-822),'keramik')
    for y in(-478,-520):p.add(tube(S.seat_line(fn,y,660,56,off=.25),1.2,6,caps=None),'sitz')
    p.add(S.band(S.seat_line(fn,-499,653,72,off=.3),30,2.8),'plastik')
    for s in(1,-1):q=strahl(fn,[(0,-499,690)],[(s,0,-.06)])[0];p.add(ext(rrect(34,20,3),0,3.4,1).xf(aim((s,0,0)),q-[s*.4,0,0]),'chrom');p+=bolt(5,9,3,washer=False,typ='slot').xf(aim((s,0,0)),q+[s*3,0,0])
    p.add(text_geo('S50',FB,24,.5,1,0).xf(aim((0,-1,.12),(0,0,1)),(0,-837.2,738)),'dekorw');o=fillet([(-96,-330),(-104,-420),(-112,-776),(-90,-806),(90,-806),(112,-776),(104,-420),(96,-330)],[10,20,24,20,20,24,20,10],20,True);p.add(ext(o,641,652,1.5,k=1),'schwarz');return p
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
    t={'frame.tank':tank,'frame.seitendeckel':lambda:deckel().both(),'frame.motor':lambda:motor_m53().xf(t=EN),'zylinder__stock':lambda:zylinder_m53().xf(t=EN),'sitzbank__stock':bank,
       'daempfer__stock':federbein_o,'scheinwerfer__stock':lampe,'blinker__stock__vl':lambda:blinker_v(-1),'blinker__stock__vr':lambda:blinker_v(1),'anb_blinker_vl':BV*[-1,1,1],'anb_blinker_vr':BV}
    if only is None or any(k.startswith(('steer','lenker','griffe','spiegel')) or 'lenker'.startswith(k) for k in only):t['lenker']=lenker()
    t.update(tausch or {});alt=S.SPC;S.SPC=SPC
    try:return S.build(only,t)
    finally:S.SPC=alt
if __name__=='__main__':hauptprogramm('s50',build)
