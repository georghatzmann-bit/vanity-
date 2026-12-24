#!/usr/bin/env python3
"""Beta 50 Supermoto: Kunststoffteile, Bank, Tank, Maske, Lampe, Kotflügel, Heck. Maße mm, Fahrzeugkoordinaten, ausgefedert.
Bildlage (UV2) im Dekorbogen tex/dekor_beta.png: linke und rechte Seite getrennt, dazu Kotflügel, Maske, Schwinge."""
from moped_beta_rad import *
import moped_teile_lib as T
from moped_teile_lib import haut,flaeche,YZ
from scipy.interpolate import RBFInterpolator,PchipInterpolator
BW,BH,PX=4096,3072,2.9                                                            # Dekorbogen in Bildpunkten, Punkte je mm
def uv_seite(V,N=None):
    """Seitenansicht: linke Hälfte vorn = links im Bild, rechte Hälfte vorn = rechts, also beidseitig lesbar"""
    y,z=V[:,1],V[:,2];l=V[:,0]<0;return np.stack([np.where(l,20+(440-y)*PX,20+(y+945)*PX)/BW,(np.where(l,20,1210)+(985-z)*PX)/BH],1)
def dp3(w,tol):
    """Stützpunkte ausdünnen (Douglas-Peucker im Raum)"""
    k=np.zeros(len(w),bool);k[[0,-1]]=True;S=[(0,len(w)-1)]
    while S:
        a,b=S.pop()
        if b-a<2:continue
        d=w[b]-w[a];q=w[a+1:b]-w[a];t=np.clip(q@d/max(d@d,1e-9),0,1);e=np.linalg.norm(q-t[:,None]*d,axis=1);m=int(e.argmax())
        if e[m]>tol:k[a+1+m]=True;S+=[(a,a+1+m),(a+1+m,b)]
    return w[k]
def haut2(fl,fn,du,dv,t,aussen,innen,weg,kante=None,rk=None):
    """wie haut, aber Innenhaut mit demselben Netz wie die Außenhaut und Randwulst, der der Kante im Raum folgt (keine Schlitze)"""
    r=rk or t*.617+.28;fl=fl.simplify(.10);g=haut(fl,fn,du,dv,t,aussen,innen,weg,rand=False).it[0][0];_,ein,iv=np.unique(np.round(g.V,3),axis=0,return_index=True,return_inverse=True);iv=iv.reshape(-1);T=iv[g.T];V=g.V[ein];q=V[T]
    n=np.zeros_like(V);w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);[np.add.at(n,T[:,i],w) for i in range(3)];n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;p=P((g,aussen,None),(Geo(V-n*(t*.5+r*.6),T[:,::-1]),innen,None))
    for l in[k for q in([fl] if fl.geom_type=='Polygon' else fl.geoms) for k in[q.exterior,*q.interiors]]:
        c=V3(l.coords);d=np.concatenate([a+(b-a)*np.linspace(0,1,max(1,math.ceil(max(abs(b[0]-a[0])/du,abs(b[1]-a[1])/dv)*3)),endpoint=False)[:,None] for a,b in zip(c[:-1],c[1:])]);e=1e-3*du
        N=np.cross(fn(d[:,0]+e,d[:,1])-fn(d[:,0]-e,d[:,1]),fn(d[:,0],d[:,1]+e)-fn(d[:,0],d[:,1]-e));N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-12;w=fn(d[:,0],d[:,1]);k=np.linalg.norm(w[:,None]-V[None],axis=2).argmin(1);N*=np.sign(np.einsum('ij,ij->i',N,n[k]))[:,None]
        w=w-N*t*.5;h=len(w)//2;w=np.concatenate([dp3(w[:h+1],.5)[:-1],dp3(np.concatenate([w[h:],w[:1]]),.5)[:-1]]);p.add(sweep(w,circle(r,5),closed=True),kante or aussen)
    return p
def dek(p,f=uv_seite):return P(*[(g,m,dict(b=None,uv2=f)) if m=='lack' else(g,m,b) for g,m,b in p.it])
def rbf(L,glatt=.6):
    L=V3(L,float);f=RBFInterpolator(L[:,:2],L[:,2],kernel='thin_plate_spline',smoothing=glatt,degree=1);return lambda y,z:f(np.stack([np.asarray(y,float).ravel(),np.asarray(z,float).ravel()],1))
def rund(pts,r,step=14):return fillet([V3(p,float) for p in pts],r,step,True)
def smn(a,b,k):h=np.clip(.5+.5*(b-a)/k,0,1);return b*(1-h)+a*h-k*h*(1-h)
# ================================================================ Tankverkleidung (Z-Form mit Fenster und Schenkel nach unten)
SHR=[(-212,837),(-150,851.5),(-100,862),(0,886),(58,901),(84,919),(104,920),(150,907),(200,899),(250,893),(300,882),(350,865),(400,844),(427,832),(400,814),(350,781),(312,756),(289,733),(277,700),(269,650),(262,618),(252,588),(238,591),(214,606),(204,620),(198,660),(192,700),(187,736),(150,744),(100,753),(50,764),(0,775.5),(-50,787),(-100,798),(-150,809),(-168,818)]
SHR_R=[4,20,20,20,14,8,10,20,20,20,20,20,10,7,14,20,16,26,40,40,20,6,8,9,14,30,20,9,20,20,20,20,20,20,14,10]
FEN=[(-11,833.5),(50,853),(100,866),(150,872),(186,872.5),(189,858),(199,853),(208,860),(211,868),(268,860),(262,851),(183,803),(100,814.5),(50,823)]
FEN_R=[3,30,30,20,3,5,7,5,3,5,5,10,20,20]
_ss=rbf([(-212,837,98),(-150,851,110),(-150,809,112),(-100,862,120),(-100,830,122),(-100,798,117),(0,886,136),(0,860,140),(0,830,145),(0,776,130),(60,900,140),(100,870,147),(100,815,155),(100,753,143),(150,744,147),(200,900,146),(200,800,160),(300,882,143),(300,830,153),(350,865,139),(350,790,150),(400,844,133),(427,832,130),(400,814,136),(310,757,158),(275,700,165),(252,588,169),(205,620,160),(192,700,152),(187,736,150),(235,650,168),(230,720,164)],4.)
_kn=PchipInterpolator([-215,-150,-60,30,100,180,260,340,430],[826,834,850,868,880,884,876,860,829]);_nk=PchipInterpolator([-215,-100,0,60,104,200,300,430],[1.3,1.3,1.6,2.0,1.75,1.5,1.0,.6])
def x_schild(y,z):
    """Raumform rechts: Seitenfläche mit durchlaufender Knickkante, darüber die zum Tank geneigte Schulter"""
    y=np.asarray(y,float);z=np.asarray(z,float);a=_ss(y,z);k=_kn(y);b=_ss(y,k)+2-(z-k)*_nk(y);return smn(a,b,5.)
def f_schild(y,z):return np.stack([x_schild(y,z)+13*sstep_(296,366,np.asarray(y,float))*(1-.45*sstep_(392,428,np.asarray(y,float))),y,z],1)
def verkleidung():
    """beide Tankverkleidungen mit Fenster, Tasche dahinter, Schrauben und Haltern"""
    F=flaeche(rund(SHR,SHR_R),[rund(FEN,FEN_R,8)]);p=dek(haut2(F,f_schild,20,20,3.0,'lack','plastik',(0,100,800),kante='dekorw'))
    # Tasche hinter dem Fenster (schwarzer Kunststoff mit Falte)
    G=flaeche(rund([(-22,832),(50,862),(150,882),(278,868),(268,846),(184,793),(50,813)],[4,20,20,6,8,12,20]));h=lambda y,z:np.stack([x_schild(y,z)-9-15*np.clip((y+15)/120,0,1)*np.clip((z-812+np.clip(y-190,0,80)*-.2)/16,-.4,1),y,z],1);p+=haut2(G,h,14,8,3.2,'plastik','plastik',(0,100,800))
    for y,z,d in((199,861,6),):x=float(x_schild([y],[z])[0]);p+=bolt(d,12,3.4,typ='inbus').xf(aim((1,.05,.25)),(x+.4,y,z-2))
    q=float(x_schild([238],[606])[0]);p+=bolt(5,9,2.6,typ='inbus').xf(aim((1,0,0)),(q+.4,232,604))
    return p.both()
# ================================================================ Tankeinsatz schwarz unter der Verkleidung
EIN=[(-116,799),(-98,781),(-62,746),(-31,712),(-8,701),(48,688),(82,679),(102,681),(118,697),(166,741),(150,748),(100,757),(50,768),(0,779),(-60,792)]
def einsatz():
    s=rbf([(-116,799,112),(-60,790,120),(0,777,126),(100,755,136),(160,742,138),(-62,746,108),(-30,712,96),(48,688,92),(90,680,94),(120,698,112)],1.);L=V3([(-100,786),(-20,748),(50,712),(100,684)]);r=lambda y:np.interp(y,L[:,0],L[:,1])
    def f(y,z):
        d=np.abs(z-(772-.30*(y+100)*.62));return np.stack([s(y,z)+7*np.exp(-(d/13.)**2)-2-1.5*np.exp(-((z-r(y))/3.)**2),y,z],1)
    p=haut2(flaeche(rund(EIN,[3,10,20,14,14,20,12,8,20,5,10,20,20,20,14])),f,14,12,3.,'lack','plastik',(0,20,760),kante='dekorw');p=dek(p);p+=bolt(6,11,3.4,typ='inbus').xf(aim((1,0,-.2)),(float(s([88],[690])[0])-3.4,90,692));return p.both()
# ================================================================ Tank, Deckel, Kühlerdeckel
def tank():
    """Kunststofftank zwischen den Kühlern, oben Abdeckung mit Rippen und Tankdeckel"""
    p=P();R=[]
    for y,w,zo,zu,e in((-150,54,846,776,4),(-90,76,868,752,4.2),(-20,92,892,734,4.4),(50,96,900,718,4.4),(120,92,902,712,4),(180,82,899,730,3.6),(230,62,890,768,3.2),(262,44,878,800,3)):
        s=superell(w,(zo-zu)/2,e,40);R.append(np.stack([s[:,0],np.full(40,float(y)),s[:,1]+(zo+zu)/2],1))
    p.add(loft(R[::-1]),'plastik')
    # Deckelabdeckung
    f=lambda x,y,z:smax(smax(np.abs(x)-np.interp(y,[86,120,190,226],[46,62,56,34]),z-np.interp(y,[84,104,150,200,240],[914,922,929,925,910])-0*x+np.abs(x)**2/260.,5),smax(86-y,y-232,3),6)
    p.add(sdf_geo(lambda x,y,z:smax(f(x,y,z),890-z,1),(-70,80,886),(70,240,950),3.2,tris=1500),'plastik')
    a=np.arange(72)*2*np.pi/72;rl=np.where(np.arange(72)%6<4,1.,.93);Q=[np.stack([r*k*np.cos(a),r*k*np.sin(a),np.full(72,h)],1) for r,h,k in((33,0,1),(33,3,1),(30.5,5,1),(30.5,5.2,rl),(30,17,rl),(28,19.5,rl),(26.5,20.2,1),(0,20.6,1))];g=grid(np.stack(Q),False,True).flip();M=aim((0,-.10,1));p.add(g.xf(M,(0,158,923)),'plastik');p.add(rev([(20,19.6),(20,20.8),(18,21.2),(0,21.2)],36).xf(M,(0,158,923)),'schwarz')
    p.add(tube(spline([(0,158,950),(5,170,958),(14,200,950),(17,236,925),(16,262,898),(12,286,850)],26),2.6,8),'gummi');p.add(rev([(4,0),(4,5),(2.8,6),(2.8,12)],12).xf(M,(0,158,943)),'schwarz')
    # Kühlerdeckel links auf dem Stutzen
    M=aim((-.10,-.12,1));o=(-60,279.4,885);p.add(rev([(15,-34),(15,-4),(19,-3),(19,0)],24).xf(M,o),'alu');a=np.arange(48)*2*np.pi/48;rl=1-.10*(np.cos(a*2)>.72);Q=[np.stack([r*k*np.cos(a),r*k*np.sin(a),np.full(48,h)],1) for r,h,k in((23,1,1),(26,0,rl),(27,1.5,rl),(27,7,rl),(25,9,rl),(19,10,1),(17,13.5,1),(0,14.5,1))];p.add(grid(np.stack(Q),False,True).flip().xf(M,o),'gefraest');p.add(cap(circle(11,24),14.7).xf(M,o),'messing');return p
# ================================================================ Seitenteile hinten (Startnummernfeld) und Heck
SEI=[(-196,794),(-250,788),(-300,779),(-341,766),(-357,750),(-351,732),(-330,694),(-309,655),(-316,648),(-346,655),(-384,670),(-408,692),(-450,740),(-500,794),(-560,856),(-614,903),(-700,928),(-800,945),(-905,955),(-934,957),(-930,964),(-800,959),(-700,951),(-640,945),(-578,935),(-500,913),(-400,887),(-300,861),(-250,848),(-204,838),(-172,819),(-172,804)]
SEI_R=[8,20,20,14,10,14,20,6,5,16,14,20,20,20,20,30,30,30,10,2,2,30,30,30,30,30,30,20,20,8,8,8]
_se=rbf([(-196,794,112),(-172,810,108),(-204,838,100),(-250,788,122),(-250,848,101),(-300,779,128),(-300,861,102),(-341,766,132),(-357,750,134),(-330,694,125),(-312,650,122),(-365,700,126),(-384,672,113),(-408,694,111),(-412,760,124),(-400,800,128),(-400,887,103),(-450,740,110),(-500,794,106),(-500,913,101),(-560,856,102),(-560,925,98),(-614,903,97),(-640,945,90),(-700,928,86),(-700,951,84),(-800,945,72),(-800,959,71),(-905,955,61),(-934,960,57)],3.)
_ks=PchipInterpolator([-940,-800,-640,-560,-460,-360,-260,-170],[950,942,922,900,868,838,818,808])                                                     # umlaufende Kante: darüber leicht zur Bank geneigt
def f_seite(y,z):
    a=_se(y,z);k=_ks(y);return np.stack([smn(a,_se(y,k)+1.5-(z-k)*.62,4.),y,z],1)
def seitenteile():
    from shapely.geometry import Polygon
    F=flaeche(rund(SEI,SEI_R));v=F.intersection(Polygon([(-618,850),(-657,980),(0,980),(0,600),(-618,600)]));h=F.intersection(Polygon([(-619.6,850),(-658.6,980),(-1000,980),(-1000,850)]));v,h=[q.buffer(-3,quad_segs=4).buffer(3,quad_segs=4) for q in(v,h)]
    p=dek(haut2(v,f_seite,22,20,3.0,'lack','plastik',(0,-400,800),kante='dekorw'))+haut2(h,f_seite,11,9,3.,'plastik','plastik',(0,-800,900))
    x=float(f_seite(V3([-366.]),V3([700.]))[0,0]);p.add(lathe([(14,-2),(14,1.2),(12.4,2.4),(8,2.4),(7.4,1.4),(0,1.4)],28,.4).xf(aim((1,0,0)),(x,-366,700)),'dekorw');p+=bolt(6,11,3,typ='inbus',washer=False).xf(aim((1,0,0)),(x+1.4,-366,700))
    x=float(f_seite(V3([-590.]),V3([912.]))[0,0]);p+=bolt(5,10,2.6,typ='inbus').xf(aim((1,0,.4)),(x+.3,-590,912));return p.both()
HK=dict(y=[-560,-620,-700,-780,-860,-936],w=[88,88,82,72,63,56],z=[941,947,952,958,962,965])
def heck():
    """Heckoberseite (blanker dunkler Kunststoff), Unterschale mit Rippen, Kennzeichenträger, Rückstrahler"""
    w=lambda y:np.interp(y,HK['y'][::-1],HK['w'][::-1]);zt=lambda y:np.interp(y,HK['y'][::-1],HK['z'][::-1]);p=P()
    def f(u,v):y=u;x=v;a=np.abs(v)/w(y);return np.stack([x,y,zt(y)-1.0-5.5*a**4-3.5*np.exp(-((a-.52)/.10)**2)*np.clip((y+936)/60,0,1)],1)
    o=[(y,-b) for y,b in zip(HK['y'],HK['w'])]+[(-942,-40),(-944,0),(-942,40)]+[(y,b) for y,b in zip(HK['y'][::-1],HK['w'][::-1])];p+=haut2(flaeche(fillet(o,[4,20,20,20,14,10,14,30,14,10,14,20,20,20,4],14,True)),f,24,9,3.,'plastik','plastik',(0,-760,900))
    # Unterschale
    R=[]
    for y,b,zo,zu in((-585,80,936,872),(-620,80,941,872),(-700,74,945,902),(-780,65,949,914),(-860,55,952,921),(-915,49,954,936)):
        s=superell(b,(zo-zu)/2,5,28);R.append(np.stack([s[:,0],np.full(28,float(y)),s[:,1]+(zo+zu)/2],1))
    p.add(loft(R),'plastik')
    for i in range(6):y=-640-i*26;b=np.interp(y,[-860,-700,-620],[55,74,80])+.6;zu=np.interp(y,[-860,-780,-700,-620],[921,914,902,872]);p.add(ext(rrect(2*b,11,4),-3,3,1.2,k=1).xf(V3([[1.,0,0],[0,0,-1],[0,1,0]]),(0,y,zu+2.5)),'plastik')
    return p
def traeger():
    """breite Kunststoffzunge von der Heckspitze hinter dem Kennzeichen hinab, unten als Ablage nach vorn gebogen; an ihren Wangen klemmen die Bügel des Serienhalters (Marker KZ)"""
    p=P();c=spline(V3([(0,-846,930),(0,-900,934),(0,-940,930),(0,-960,906),(0,-972,866),(0,-976,830),(0,-966,811),(0,-940,806),(0,-914,806)]),30);w=np.interp(np.linspace(0,1,30),[0,.30,.5,.7,1],[40,46,48,54,54.5]);v=np.linspace(-1,1,11);T_=np.gradient(c,axis=0);T_/=np.linalg.norm(T_,axis=1,keepdims=True);N=np.stack([0*T_[:,0],T_[:,2],-T_[:,1]],1);h=np.interp(np.linspace(0,1,30),[0,.55,.75,1],[1,1,.3,.3])
    e=lambda b:8*np.abs(v)**5*b+2.6*np.exp(-((np.abs(v)-.5)/.09)**2);Q=np.stack([np.stack([v*b,q[1]-n[1]*e(k),q[2]-n[2]*e(k)],1) for q,b,n,k in zip(c,w,N,h)]);p+=T.schale(Q,3.4,'plastik','plastik',(0,-925,866))
    for s in(-1,1):
        p.add(tube([(s*44,-836,944),(s*66,-838,949)],[12,9.5],16),'plastik');p.add(ext(rrect(40,17,4),-3,3,1,k=1).xf(YZ,(s*55,-826,943)),'plastik')
        p.add(T.platte(rund([(-908,801),(-976,801),(-982,808),(-980,830),(-968,834),(-908,826)],[4,8,5,6,8,5]),3.2,s*55.4,.7,()),'plastik')
    return p
KZ=V3([0,-958,817])                                     # Marker Serienhalter: Schildmitte liegt 40 mm weiter hinten und 51 mm höher (Foto: Mitte z 868, Unterkante 823)
def ruecklicht():
    o=[(-46,-9),(46,-9),(50,2),(44,10),(-44,10),(-50,2)];R=np.stack([V3([-1.,0,0]),V3([0,.10,.995]),V3([0,-.995,.10])],1);R=R if np.linalg.det(R)>0 else R*[-1,1,1];t=V3([0,-922,943]);p=P((ext(rund(o,4,20)*1.04,-14,2,1.,k=1).xf(R,t),'plastik',None));p.add(ext(rund(o,4,20),1,15,3.,k=2).xf(R,t),'licht_hinten')
    for i in range(7):p.add(ext(rrect(1.4,15,.6),14.6,15.6,.4,k=1).xf(R,t+V3([-36+i*12,0,0])),'licht_hinten',.5)
    return p
# ================================================================ Bank
def bank():
    Y=[74,62,40,0,-60,-130,-200,-270,-340,-420,-500,-560,-580,-586];zt=[916,924,928,922.5,915,908.5,906,907,911,919,929,938,937,928];zb=[911,903,894,884,871,856,842,853,868,887,906,918,921,922];wb=[30,46,58,72,86,95,99,101,102,101,98,90,78,60];wt=[20,36,47,58,68,76,82,87,90,91,88,78,62,30];R=[]
    for y,a,b,w,o in zip(Y,zt,zb,wb,wt):
        s=V3([(-w,b),(-w+.5,b+(a-b)*.35),(-(w*.55+o*.45),a-(a-b)*.26),(-o,a-6),(-o*.86,a-1.8),(-o*.5,a-.4),(0,a),(o*.5,a-.4),(o*.86,a-1.8),(o,a-6),((w*.55+o*.45),a-(a-b)*.26),(w-.5,b+(a-b)*.35),(w,b),(w-10,b-3),(0,b-4),(-w+10,b-3)]);c=np.concatenate([fillet(list(s[:13]),[0,8,6,6,8,20,30,20,8,6,6,8,0],30),s[13:]]);c=resample(np.concatenate([c,c[:1]]),57)[:-1];R.append(np.stack([c[:,0],np.full(56,float(y)),c[:,1]],1))
    R=V3(R);yy=np.linspace(0,1,28);t=np.linspace(0,1,len(Y));yq=np.interp(yy,[0,.03,.08,.2,.8,.92,.97,1],[0,.06,.16,.30,.80,.90,.96,1]);Q=PchipInterpolator(t,R,axis=0)(yq);p=P((loft(list(Q)).flip(),'sitz',None))
    # Ziernaht beidseitig entlang der oberen Kante
    for s in(1,-1):
        y=np.linspace(44,-566,70);o=np.interp(-y,-V3(Y),wt);z=np.interp(-y,-V3(Y),zt);p.add(tube(np.stack([s*(o*.985+.6),y,z-6.4],1)[::2],1.1,5,exakt=False),'naht')
    return p
# ================================================================ Vorderer Kotflügel: flache Oberseite, klare Längskanten, vorn Rechteck mit runden Ecken und niedriger Stirn
_kc=spline([(333,672),(343,708),(364,760),(399,809),(442,836),(478,858),(506,890),(544,908),(620,900),(700,883),(770,861),(812,845),(826,838.5),(831,834)],220);_kc[:,0]=np.maximum.accumulate(_kc[:,0]+np.arange(220)*1e-5);_kl=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(_kc,axis=0),axis=1))]);KL=float(_kl[-1])
KV=KL-float(_kl[np.argmin(np.abs(_kc[:,0]-826)+np.abs(_kc[:,1]-838.5))])                 # Länge der Stirn
_kyw=[0,30]+[KL-698+q for q in(120,210,285,330,380,440,520,600)]+[KL-KV-12,KL];_kw=[44,52,62,66,67,68,70,71,71,70,68.5,66];_kd=[6,8,11,15,20,24,27,28,26,20,11,6]
_ka=[0,.37,.6475,.74,.8325,1.];_kx=[0,.46,.80,.895,.95,1.];_kq=[0,.012,.05,.15,.42,1.]      # Querschnitt: flach, Fase, Flanke
def f_kot(s,v):
    """s = Weg vom unteren hinteren Ende, v = -100…100 quer"""
    s=np.clip(np.asarray(s,float),0,KL);a=np.abs(np.asarray(v,float))/100;c=np.stack([np.interp(s,_kl,_kc[:,0]),np.interp(s,_kl,_kc[:,1])],1);d=np.stack([np.interp(s+4,_kl,_kc[:,0])-np.interp(s-4,_kl,_kc[:,0]),np.interp(s+4,_kl,_kc[:,1])-np.interp(s-4,_kl,_kc[:,1])],1);d/=np.linalg.norm(d,axis=1,keepdims=True);n=np.stack([-d[:,1],d[:,0]],1)
    w=PchipInterpolator(_kyw,_kw)(s);h=PchipInterpolator(_kyw,_kd)(s);dr=h*np.interp(a,_ka,_kq);x=w*np.interp(a,_ka,_kx);P_=c-n*dr[:,None]-n*(3.2*np.exp(-((x-26)/7.)**2)*np.clip((s-330)/90,0,1)*np.clip((KL-KV-30-s)/60,0,1))[:,None];return np.stack([np.sign(v)*x,P_[:,0],P_[:,1]],1)
KN=unit((0,.42,.907));KR_=np.stack([KN,V3([-1.,0,0]),np.cross(KN,[-1.,0,0])],1)           # eigene Knotenachsen: lokale x-Achse = Flächennormale, damit der Lackshader das Dekor auch oben zeigt
PK=1800/KL                                                                       # Punkte je mm im Feld des Kotflügels
def uv_kot(V,N=None):
    q=np.interp(V[:,1],_kc[:,0],_kl);return np.stack([(20+q*PK)/BW,(2400+(V[:,0]*1.30+105)*PX)/BH],1)
def kotfluegel():
    o=[(0,-60),(4,-100),(KL-20,-100),(KL,-74),(KL,74),(KL-20,100),(4,100),(0,60)];p=dek(haut2(flaeche(fillet(o,[4,6,16,16,16,16,6,4],20,True)),f_kot,18,11.5,2.6,'lack','plastik',(0,640,700)),uv_kot)
    for x in(-34,34):
        for f in(-30,34):q=fp(x,f,604);z=f_kot(V3([float(np.interp(q[1],_kc[:,0],_kl))]),V3([x/68*62]))[0,2]-2.8;p+=bolt(6,11,3.4,typ='inbus').xf(aim(-FU),q+FU*(z-q[2])/FU[2])
    return p
def kotbolzen():
    """Böcke zwischen unterer Gabelbrücke und Kotflügel"""
    p=P()
    for x in(-34,34):
        for f in(-30,34):
            q=fp(x,f,611);s=float(np.interp(q[1],_kc[:,0],_kl));z=f_kot(V3([s]),V3([x/68*62]))[0,2];p.add(tube([V3([x,q[1],z-1]),q+FU*2],[9,8],16),'schwarz')
    return p
# ================================================================ Lampenmaske: 252 breit, kantiger dunkler Rahmen ums Glas, Stufe über dem Glas, Laschen zu den Gabelrohren
_mc=spline([(356,1169),(398,1125),(440,1088),(484,1052),(497,1004),(501,958),(508,928),(516,906)],160);_ml=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(_mc,axis=0),axis=1))]);ML=float(_ml[-1]);MT=float(np.interp(484,_mc[:90,0],_ml[:90]))
_mw=PchipInterpolator([0,60,120,MT,MT+45,MT+90,ML-20,ML],[76,95,114,127,122,100,68,52]);_mb=PchipInterpolator([0,60,120,MT,MT+45,MT+90,ML-20,ML],[12,30,54,84,88,70,40,28])
def _mq(a):return .30*a**2+.70*np.clip((a-.56)/.44,0,1.4)**1.35                       # vorn flach, ab gut der Hälfte klar nach hinten geknickt
def f_maske(x,t):
    x=np.asarray(x,float);t=np.asarray(t,float);y=np.interp(t,_ml,_mc[:,0]);z=np.interp(t,_ml,_mc[:,1]);b=_mb(t)*_mq(np.abs(x)/_mw(t));return np.stack([x,y-b,z-b*.10],1)
def n_maske(x,t,e=.8):
    a=f_maske(x+e,t)-f_maske(x-e,t);b=f_maske(x,t+e)-f_maske(x,t-e);m=np.cross(b,a);m/=np.linalg.norm(m,axis=1,keepdims=True);return m*np.sign(m[:,1:2]+m[:,2:3]*.4)
MN=unit((0,.70,.714));MR=np.stack([MN,V3([-1.,0,0]),np.cross(MN,[-1.,0,0])],1)
def uv_maske(V,N=None):
    a=np.abs(V[:,0]);z=V[:,2];t=np.interp(-z,-_mc[:,1],_ml)
    for _ in range(3):b=_mb(t)*_mq(a/_mw(t));t=np.interp(-(z+b*.10),-_mc[:,1],_ml)
    return np.stack([(1860+(V[:,0]+130)*PX)/BW,(2420+t*PX)/BH],1)
_zt=lambda z:float(np.interp(-z,-_mc[:,1],_ml))
def _mu(r=0.):
    """Umriss der Maske (x,t), oben zwei Hörner mit Mulde"""
    R=[(0,18),(38,15),(60,-2),(74,3),(92,62),(108,116),(123,MT-4),(126,MT+16),(116,MT+58),(94,MT+92),(66,ML-20),(44,ML)];return [(x-r*np.sign(x),t) for x,t in R]+[(-x+r*np.sign(x),t) for x,t in R[:0:-1]]
_gl=[(0,1044.5),(47,1042),(61,1032),(64.5,1009),(60,981),(43,952),(13,928.5)]
GLAS=[(x,_zt(z)) for x,z in _gl]+[(-x,_zt(z)) for x,z in _gl[:0:-1]];GLAS_R=[60,14,14,24,30,26,16]+[16,26,30,24,14,14]      # Streuscheibe: schmales Fünfeck, unten gerundete Spitze
_ra=[(0,MT+3.5),(70,MT+4),(99,MT+10),(103,MT+20),(94,MT+52),(70,MT+90),(38,ML-17)];RAHM=_ra[1:]+[(-x,t) for x,t in _ra[:0:-1]]
def _strahl(Q,c,w):
    """Schnitt des Umrisses Q mit Strahlen von c in Richtung w"""
    from shapely.geometry import LineString,Polygon
    G=Polygon(Q);o=[]
    for a in w:
        e=V3([math.cos(a),math.sin(a)]);l=G.exterior.intersection(LineString([c,c+e*400]));l=l if l.geom_type=='Point' else max(l.geoms,key=lambda q:np.hypot(q.x-c[0],q.y-c[1]));o.append((l.x,l.y))
    return V3(o)
def _rahmen(k=0):
    c=V3([0.,_zt(992)]);A=V3(rund(GLAS,GLAS_R,9));B=V3(rund(RAHM,[8,10,10,20,20,12]*2,12));w=np.unique(np.round(np.concatenate([np.arctan2(*(q-c).T[::-1]) for q in(A,B)]),3));return _strahl(A,c,w),_strahl(B,c,w),c
def maske():
    """dunkler Maskenkörper mit fünfeckigem Lampenausschnitt, Rahmen, Stufe und Laschen"""
    R=[30,16,6,5,30,30,8,8,16,16,16,8];o=rund(_mu(),R+R[:0:-1],12);A,B,c=_rahmen();H=(A-c)*1.10+c;SL=rund([(-40,94),(44,94),(56,109),(-50,109)],4,10);p=haut2(flaeche(o,[H,SL]),f_maske,12,14,3.,'plastik','plastik',(0,380,1010))
    p.add(ext(rrect(98,3,1),-7,7,.5,k=1).xf(np.stack([V3([1.,0,0]),MN,np.cross([1.,0,0],MN)],1),f_maske(V3([3.]),V3([111.]))[0]-MN*8),'plastik')
    # kantiger Rahmen: Kehle am Glas, Fase, ebene Fläche, Außenfase
    def lage(q,h):return f_maske(q[:,0],q[:,1])+n_maske(q[:,0],q[:,1])*h
    m=lambda u:A*(1-u)+B*u;w=np.linalg.norm(B-A,axis=1)[:,None];L=[lage(B+(B-A)*.01,-5.),lage((A-c)*1.03+c,-14.),lage((A-c)*.97+c,-13.),lage((A-c)*.985+c,1.),lage(A,2.2),lage(A+(B-A)*np.minimum(9/w,.4),7.5),lage(m(.80),7.5),lage(m(.93),6.4),lage(B,.6),lage(B+(B-A)*.02,-2.)]
    g=grid(np.stack(L),False,True);q=g.V[g.T];p.add(g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)[1]>0 else g.flip(),'plastik')
    # Stufe (Schirm) über dem Glas und umlaufende Dekorkante
    u=np.linspace(-122,122,41);tq=MT-3+np.clip(np.abs(u)-70,0,60)*.10;k=f_maske(u,tq);p.add(sweep(k+n_maske(u,tq)*.6+V3([0,.4,-1.]),rrect(10,6.5,2.4,30),up=(0,.55,.83)),'plastik')
    # Luftschlitz: erhabene dunkle Braue
    sp=spline([(-54,107),(-44,93),(-20,90),(20,90),(46,91),(60,112)],14);p.add(tube(f_maske(sp[:,0],sp[:,1])+n_maske(sp[:,0],sp[:,1])*1.2,3.0,8),'plastik')
    # Laschen zu den Gabelrohren, oben (z 1060) und unten (z 930), je mit Schelle und Schraube
    for s in(-1,1):
        for z,x,t in((1060,121,MT+5),(932,88,MT+92)):
            uu=(z-fp(0,0,0)[2])/FU[2];e=fp(s*HX,0,uu);a=f_maske(V3([s*x]),V3([t]))[0];r0=18.7
            p.add(lathe([(r0,-9),(r0+3.4,-9),(r0+3.4,9),(r0,9)],28,.8,closed_prof=True).xf(FR,e),'plastik')
            q=e+FF*(r0+5)+V3([s*6,0,0]);d=unit(a-q);p.add(sweep(np.stack([q-d*4,q+d*8,(q+a)/2+V3([s*3,0,0]),a-d*6+V3([-s*3,0,0]),a+d*2+V3([-s*4,0,0])]),rrect(4.2,17,1.4,30),up=(0,0,1)),'plastik')
            p.add(ext(rrect(16,16,4),-3.5,3.5,1,k=1).xf(aim((s,0,0)),e+FF*(r0+9)+V3([s*2,0,0])),'plastik');p+=bolt(5,10,3,typ='inbus',washer=False).xf(aim((s,0,0)),e+FF*(r0+9)+V3([s*5.4,0,0]))
        a=f_maske(V3([s*108.]),V3([MT+22.]))[0];p+=bolt(5,10,2.8,typ='inbus').xf(aim(n_maske(V3([s*108.]),V3([MT+22.]))[0]),a+n_maske(V3([s*108.]),V3([MT+22.]))[0]*.4)
    return p
def maskendekor():
    """Aufkleber auf dem Oberteil, liegt 0,9 mm auf"""
    Q=[(0,24),(37,21),(60,5),(70,10),(87,62),(102,114),(116,MT-16),(74,MT-14),(38,MT-13)];O=rund(Q+[(-x,t) for x,t in Q[:0:-1]],[30,14,5,4,30,30,5,20,30]+[30,20,5,30,30,4,5,14],12);SL=rund([(-46,87),(48,87),(63,115),(-57,115)],5,10)
    f=lambda x,t:f_maske(x,t)+n_maske(x,t)*.9
    p=haut(flaeche(O,[SL]),f,12,14,0,'lack',weg=(0,300,900),rand=False);return dek(P(p.it[0]),uv_maske)
def _zellen(O,xs,zs):
    """Rechteckraster, am Umriss O beschnitten; gemeinsame Ecken verschmolzen"""
    from shapely.geometry import box
    from shapely.geometry.polygon import orient
    V={};L=[];T_=[]
    def ix(q):
        k=(round(q[0],2),round(q[1],2))
        if k not in V:V[k]=len(L);L.append(k)
        return V[k]
    for i in range(len(xs)-1):
        for j in range(len(zs)-1):
            q=box(xs[i],zs[j],xs[i+1],zs[j+1])
            if not O.intersects(q):continue
            if not O.contains(q):q=O.intersection(q)
            if q.is_empty or q.geom_type!='Polygon' or q.area<.01:continue
            c=[ix(e) for e in list(orient(q,1.).exterior.coords)[:-1]];c=[e for n,e in enumerate(c) if e!=c[n-1]]
            for n in range(1,len(c)-1):T_.append((c[0],c[n],c[n+1]))
    return Geo(V3([(a,b,0.) for a,b in L]),T_)
def lampe():
    """heller Facettenspiegel (senkrechte Felder wie bei einer Klarglaslampe) mit kleiner Glühlampe, gewölbte Streuscheibe mit senkrechten Riffeln und milchiger Scheibe dahinter; Gehäuse hinten"""
    from shapely.geometry import Polygon
    A,B,c=_rahmen();p=P();n=64;w=np.linspace(-math.pi,math.pi,n,endpoint=False)+1e-4;K=_strahl(rund(GLAS,GLAS_R,9),c,w);k=f_maske(K[:,0],K[:,1]);m=f_maske(V3([0.]),V3([c[1]]))[0];ym=k[:,1].mean();R=[]
    for q,t in((1.0,3),(1.0,9),(.975,10)):r=(k-m)*V3([q,0,q])+m;r[:,1]=ym-t+(k[:,1]-ym)*(.9 if q>.99 else .6);R.append(r)
    g=grid(np.stack(R),False,True);q=g.V[g.T];p.add(g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)[1]>0 else g.flip(),'licht_vorn')
    O=Polygon(R[-1][:,[0,2]]);xs=np.arange(-65,65.1,13/3);zs=np.arange(920,1052.1,22/5);G=_zellen(O,xs,zs);x,z=G.V[:,0],G.V[:,1];d=np.hypot(x,z-m[2]);rand=np.hypot(R[-1][:,0],R[-1][:,2]-m[2]);wk=np.arctan2(R[-1][:,2]-m[2],R[-1][:,0]);o=np.argsort(wk);u=np.clip(d/np.interp(np.arctan2(z-m[2],x),wk[o],rand[o],period=2*np.pi),0,1)
    a=((x/13+.5)%1)*2-1;b=(((z-m[2])/22+.5)%1)*2-1;y=ym-34+24*u**2+(np.interp(np.arctan2(z-m[2],x),wk[o],R[-1][o,1],period=2*np.pi)-ym+10)*u+np.clip((d-15)/5,0,1)*(1.5*(1-a*a)+.9*(1-b*b))*np.clip((1-u)/.06,0,1);G=Geo(np.stack([x,y,z],1),G.T);q=G.V[G.T];p.add(G if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)[1]>0 else G.flip(),'licht_vorn')
    b=V3([0,ym-34.5,m[2]]);p.add(rev([(7.5,0),(7.5,5),(5.2,6.5),(5.2,17),(3.6,20),(0,21)],18).xf(aim((0,1,0)),b),'licht_vorn',1.0);p.add(rev([(8.6,0),(8.6,3.4),(7.5,4)],18).xf(aim((0,1,0)),b),'chrom')
    h=grid(np.stack([(R[1][::2]-m)*[z_,1,z_]+m-[0,y_,0] for z_,y_ in((1.0,.5),(.985,14),(.72,28),(.34,34))]),False,True);q=h.V[h.T];p.add(h if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)[1]<0 else h.flip(),'plastik')      # Lampentopf von hinten
    F=flaeche((K-c)*.995+c);f=lambda x,t:f_maske(x,t)+np.stack([0*x,9.5*np.clip(1-(x/66.)**2,0,1)**.8*np.clip(1-((t-c[1])/66.)**2,0,1)**.8+.6,0*x],1);
    for tief,ma,ph in((0.,13,0.),(4.5,15,1.3)):                                          # Riffelbild: x in mm, waagerechte Kante oben (Shader moped_glas, Maske B = 1)
        g=haut(F,lambda x,t:f(x,t)-[0,tief,0],ma,ma,0,'glas',weg=(0,300,980),rand=False).it[0][0];q=g.V[g.T];g.UV=np.stack([q[:,:,0]*(1 if tief==0 else .62)+ph,(1036-q[:,:,2])*.35],2)/100;p.add(g,'glas',1.0)
    G=lathe([(0,-34),(24,-34),(30,-31),(40,-22),(44,-6),(44,14),(0,14)],30,3).xf(aim((0,1,0)),(0,432,992));p.add(G,'plastik');p.add(rev([(13,-48),(15,-45),(15,-32)],16).xf(aim((0,1,0)),(0,432,992)),'gummi');p.add(rev([(0,-48),(13,-48)],16).flip().xf(aim((0,1,0)),(0,432,992)),'gummi');return p
