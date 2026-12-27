#!/usr/bin/env python3
"""SIMSON SCHWALBE KR51/2 – nach entzerrten Fotos beider Seiten (Kamera ueber die Raeder eingemessen). Gemeinsame Bauteile: moped_vogel.py
  python3 blender/moped_schwalbe.py [--bild=v34,heck] [--v=slot:variante] [--teile=frame] [--loecher]     (Schalter: moped_bau.hauptprogramm)
Karosserie-Masse stehen in FOTOKOORDINATEN (ausgefedert auf dem Staender); k() senkt alles Gefederte um 20 mm auf Fahrlage ab. Raeder/Achsen: Fahrlage."""
import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_vogel import *
import moped_s51 as S
import moped_auspuff as AP
K=V3([0,0,-20.]);WB=600.;ZA=270.;AF=V3([0,WB,ZA]);AR=V3([0,-WB,ZA]);RAKE=26.
_ABS=open(os.path.abspath(__file__),encoding='utf8').read().split('\n# =====')
def abschnitt(f):
    """wie @cached, aber neu gebaut, sobald sich der ganze Datei-Abschnitt (zwischen zwei # =====-Zeilen) oder moped_vogel.py aendert"""
    k=hashlib.md5((_ABS[0]+next(t for t in _ABS if '\ndef '+f.__name__+'(' in t)).encode()).hexdigest()+QV;g=cached(f);return lambda *a:g(*a,q=k)
FR=V3([[1,0,0],[0,math.cos(rad(RAKE)),-math.sin(rad(RAKE))],[0,math.sin(rad(RAKE)),math.cos(rad(RAKE))]])
achse=lambda z:V3([0,685-z*math.tan(rad(RAKE)),z])                                # Lenkachse (Foto)
EN=V3([0,74,322.]);DE=EN+K-S.EN                                                  # Kurbelwelle (Foto); Versatz fuer Teile aus der S51
PIV=V3([0,-196,312.]);PV=V3([0,298,272.])                                         # Schwingenlager hinten / vorn (Foto)
def uv_seite(V,N):
    """Seitenansicht: rechte Seite obere Haelfte, linke untere Haelfte des Atlas (1300 mm Kante), beide lesbar"""
    y=V[:,1];z=V[:,2]-K[2];r=V[:,0]>=0;u=np.where(r,(y+960)/1300,(340-y)/1300);v=np.where(r,(935-z)/1300,.5+(935-z)/1300);return np.stack([np.clip(u,0,.9985),np.clip(v,0,.9985)],1)
# ================================================================ Motortunnel und Haube: ein gemeinsames Feld, an der Naht y=-157 geteilt
_zt=glatt([-520,-300,-157,-80,-24,17,50,83,116,150,200,260],[512,514,512,509,515,532,552,581,614,650,706,775]);_wt=glatt([-520,-157,0,100,170,260],[112,123,128,134,140,146])
def tunnel_f(x,y,z):
    X=np.abs(x);w=_wt(y);zt=_zt(y);h=152.;Z=np.maximum(z-(zt-h),0)/h;q=np.sqrt((X/w)**2+Z**2+1e-9);return (q-1)*(w+(h-w)*Z*Z/(q*q))
HO=fillet([(-200,60),(-200,650),(-202,736),(-420,736),(-560,735),(-640,729),(-1040,690),(-1040,60)],[0,200,26,300,300,400,0,0],10,True)      # Stirnwand und Oberkante von der Seite; der Ruecken kommt aus RUE
_rs=CubicSpline(np.arange(10.),[(-630,752),(-690,707),(-750,657),(-812,594),(-860,528),(-890,464),(-910,396),(-926,330),(-939,284),(-952,230)])
class Ruecken:
    """Heckruecken als glatte Huelle seiner Tangenten: d(y,z) = Tiefe unter der Rueckenlinie, ueberall stetig gekruemmt (kein Grat in der Spiegelung)"""
    def __init__(s,k=34.,n=22):
        t=np.linspace(.35,8.6,n);s.P=_rs(t);T=_rs(t,1);T/=np.linalg.norm(T,axis=1,keepdims=True);s.N=np.stack([-T[:,1],T[:,0]],1);s.N*=np.sign(np.sum(s.N*(V3([-400,400,0])[:2]-s.P),1))[:,None];s.k=k;s.c=np.zeros(n)
        for _ in range(60):s.c-=.8*s(s.P[:,0],s.P[:,1])
    def __call__(s,y,z):
        y,z=np.broadcast_arrays(y,z);D=[(y-p[0])*n[0]+(z-p[1])*n[1]+c for p,n,c in zip(s.P,s.N,s.c)];m=np.min(D,0);return m-s.k*np.log(sum(np.exp(-(q-m)/s.k) for q in D))
RUE=Ruecken()
PAN=fillet([(-315,250),(-297,355),(-288,430),(-291,490),(-304,540),(-328,587),(-360,615),(-400,622),(-545,619),(-610,609),(-671,590),(-721,563),(-758,530),(-789,487),(-814,432),(-834,371),(-850,250)],[0,60,60,60,50,40,30,40,200,120,90,80,80,80,80,80,0],8,True)
RAND=fillet([(-120,303),(-240,302),(-406,298),(-438,304),(-458,325),(-472,352),(-487,374),(-512,387),(-552,391),(-600,389),(-660,378),(-738,347),(-823,312),(-870,298),(-960,293),(-960,900),(-120,900)],[0,60,10,22,20,20,20,26,60,60,120,160,120,60,0,0,0],8,True)
RIP=[((-354,532),(-727,516),8.5,2.4,6.,1.15),((-370,462),(-755,452),8.5,2.4,6.,1.15)]                      # gepraegte Laengssicken: vorn dicke Kuppe, hinten spitz
def korpus_f(x,y,z):
    """Grundkoerper von Haube und Motortunnel: Stirnwand laeuft in weitem Bogen in den Tunnel"""
    X=np.abs(x);y,z=np.broadcast_arrays(y,z);b=s_poly(y,z,HO);d=RUE(y,z);W=139-10*sstep(560,745,z)-5*np.clip((540-z)/240,0,1.4)**2
    e=np.exp(-np.maximum(d,-90)/125);q=X/W;g=e-1+q*q;f=g/np.sqrt((2*q/W)**2+(e/125)**2+.0036**2)                                  # bugfoermiger, geschlossener Heckquerschnitt
    f=rmax(f,(np.sqrt(X*X+13*13)-13-45-1.9*(d-26))/2.147-11*sstep(520,690,z)**1.5,5+14*sstep(540,650,z))                    # hintere Abkantung: 26 mm breiter ebener Streifen, Knick r 5; verliert sich nach oben
    v=sstep(-340,-215,y);r=15+20*sstep(20,240,d)+10*v;f=rmax(f,b,r);return smin(f,smax(tunnel_f(x,y,z),-430-y,50),96)      # Tunnel endet unter der Haube
WUL=(12.,7.,4.)                                                                    # Randwulst der Haube: Mitte ueber der Kante, Breite, Hoehe
def _sicke_rand(y,z):d=-s_poly(y,z,RAND);return WUL[2]*np.cos(np.clip((d-WUL[0])/(WUL[1]/2),-1,1)*np.pi/2)**2*sstep(-913,-907,y)*(1-sstep(-186,-172,y))*sstep(500,470,z)
def _umlauf(y,z):
    """Umlaufsicke: aussen steile 6-mm-Stufe, innen weich auslaufend; laeuft an beiden unteren Enden flach aus"""
    d=-s_poly(y,z,PAN);h=np.where(d<6,sstep(0,6.5,d),1-sstep(6,30,d));l=np.where(y>-450,sstep(425,515,z),sstep(330,440,z));return 6.*h*l
HS=V3([-176,361.])                                                                 # Haubenschraube unten
def haube_f(x,y,z,praeg=True):
    X=np.abs(x);y,z=np.broadcast_arrays(y,z);f=korpus_f(x,y,z)-1.4*sstep(-215,-165,y)                         # vorn ueberlappt die Haube den Tunnel
    if praeg:
        s=sstep(42,72,X);f=f-(_umlauf(y,z)+_sicke_rand(y,z)+sum(sicke(y,z,*q) for q in RIP)-2.6*(1-sstep(14,21,np.hypot(y-HS[0],z-HS[1]))))*s
    return f
def fuge(c,feld,b=2.2,h=.25,mat='gummi'):
    """dunkler Schlitz entlang einer Blechkante: flaches Band knapp ueber dem darunterliegenden Blech"""
    q=weich(c,5,4.);q,n=anlegen(feld,q,5);return P((schiene(q,n,[(-b/2,-1.),(b/2,-1.),(b/2,h),(-b/2,h)]),mat,None))
def ueber(V):return s_poly(V[:,1],V[:,2],RAND)
@abschnitt
def haube(q=0):
    rl=[(lambda V,t=t:-s_poly(V[:,1],V[:,2],RAND)-t) for t in(3.,8.3,10.2,12.,13.8,15.7)]
    p=blech(haube_f,(-160,-960,240),(160,-140,760),[ueber,lambda V:V[:,1]+157],h=3.3,tris=16000,innen=1500,fein=17500,rand=0,dicke=1.4,uv2=uv_seite,linien=[(lambda V,t=t:s_poly(V[:,1],V[:,2],PAN)+t) for t in(0,2.2,4.4,6.6,12,20,30)]+rl+sum([sickenlinien(*q[:4]) for q in RIP],[]),halb=False)
    g=[a for a,m,_ in p.it if m=='lack'][0];p+=bord(g,.8,3.,8.,wo=lambda V:V[:,1]>-160,n=5);p+=bord(g,.9,4.,7.,wo=lambda V:V[:,1]<=-160,n=5)
    for c,zu in randkurven(g,lambda V:V[:,1]>-160,120):p+=fuge(c+[0,1.5,0],korpus_f,2.6)
    for s in(1,-1):                                                             # Schraube SW 13 in flacher Praegung
        c,n=anlegen(haube_f,[[s*150.,HS[0],HS[1]]]);p+=sechskant(13,5.5,22,25,'schraube',.72).xf(aim(n[0]),c[0]-n[0]*.8)
    # Bankschloss links: Gummitrichter, Zylinder, Schluessel aus Messing
    c,n=anlegen(haube_f,[[-120.,-390.,713.]]);c=c[0];R=aim(n[0],(0,0,1));p.add(rev(fillet([(21.5,-3),(21.5,2.2),(18,4.2),(14.5,1.),(11,-8),(0,-9)],[0,1.6,2.4,4,1,0],14),36).xf(R,c),'gummi');p.add(lathe([(0,-9),(8,-9),(8,.5),(7,1.6),(0,1.6)],24,.6).xf(R,c),'chrom')
    k=ext(rrect(1.9,7,.3),-2,9,.3).xf(R@rotm((0,0,1),18),c+n[0]*1.);p.add(k,'messing');o=fillet([(-3,0),(3,0),(4,4),(10.5,8),(11,18),(6,24),(-6,24),(-11,18),(-10.5,8),(-4,4)],[0,0,2,4,5,6,6,5,4,2],20,True);p.add(ext(o,-1,1,.5,[circle(3.4,18,(0,18))]).xf(R@rotm((0,0,1),18)@rotm((1,0,0),90),c+n[0]*8),'messing');return p
def tunnel_h(x,y,z):
    """Tunnel samt dem Auslauf der Haubenstirn (gleiche Flaeche wie die Haube an der Naht)"""
    x,y,z=np.broadcast_arrays(x,y,z);f=tunnel_f(x,y,z);m=y<-95
    if not np.any(m):return f
    g=np.array(f);g[m]=korpus_f(x[m],y[m],z[m]);return g
KO=V3([-72.,347.])                                                                 # Ausschnitt fuer Kick- und Schaltwelle links (y,z)
LEI=(325.,360.)                                                                    # Trittleiste: Unter- und Oberkante
def trittleiste(s,ya,yb,loch=None):
    """blanke Aluwanne: Boden 1,2 mm ueber dem Blech, Rand 4 mm breit und 3,5 mm hochgestellt, Halbrundniete, schwarze Gummilippe darunter"""
    p=P();l,h=yb-ya,LEI[1]-LEI[0];c=((ya+yb)/2,(LEI[0]+LEI[1])/2);o=rrect(l,h,4,18,c);R=[(0,-.5),(.2,2.6),(.9,3.5),(3.0,3.5),(3.7,2.7),(4.4,1.3),(6.,1.2)];n=0
    def leg(g):V=g.V;return Geo(np.stack([s*(_wt(V[:,0])+.4+V[:,2]),V[:,0],V[:,1]],1),g.T if s>0 else g.T[:,::-1],g.UV)
    aus=[]
    for a,b in zip(o,np.roll(o,-1,0)):m=max(1,int(np.linalg.norm(b-a)/24));aus+=[a+(b-a)*k/m for k in range(m)]
    aus=V3(aus);n=len(aus);N=np.roll(aus,-1,0)-np.roll(aus,1,0);N=np.stack([N[:,1],-N[:,0]],1);N/=np.linalg.norm(N,axis=1,keepdims=True)
    q=np.stack([np.concatenate([aus-N*e,np.full((n,1),z)],1) for e,z in R]);g=grid(q,False,True);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);g=g if np.sum(f[:,2])>0 else g.flip();ring=g
    boden=inset(aus,6.);L=[rrect(loch[1]-loch[0],16,7.9,14,((loch[0]+loch[1])/2,c[1]))] if loch else [];b=ext(boden,.2,1.2,.05,L,k=1,bot=False)
    for y0 in np.arange(ya+18,yb-10,24.):b=randreihe(b,lambda V,y0=y0:V[:,0]-y0,0.)
    b.N=None;p.add(leg(ring),'alu');p.add(leg(b),'alu')
    if loch:
        w=resample(L[0],70,True);p.add(leg(tube(np.concatenate([np.concatenate([w,w[:1]]),np.full((71,1),1.2)],1),.9,6,caps=None)),'alu');p.add(leg(ext(inset(L[0],-1.),-.3,.25,.05,k=1,bot=False)),'schwarz')
    for y in ((ya+15,(ya+(loch[0] if loch else yb))/2+ (30 if loch else 0),yb-13) if loch else (ya+14,(ya+yb)/2,yb-14)):p.add(rev([(3.5,1.1),(3.3,2.1),(2.2,3.1),(0,3.5)],16).xf(aim((s,0,0)),(s*(float(_wt(y))+.4),y,c[1])),'alu')
    y=np.linspace(ya+2,yb-1,max(10,int(l/14)));p.add(schiene(np.stack([s*(_wt(y)+1.5),y,np.full(len(y),LEI[0]-6.)],1),V3([s,0,0]),[(-6,-2),(6,-2),(6,.6),(4.5,2.2),(-4.5,2.),(-6,.8)]),'gummi');return p
YV=glatt([290,363,427,505,547,581,614,634,652],[152,155,160,163,164,162,158,153,147]) # Vorderkante des Tunnels ueber z
@abschnitt
def tunnel(q=0):
    loch=lambda V:np.where(V[:,0]<0,36.-np.hypot(V[:,1]-KO[0],V[:,2]-KO[1]),-9.);unten=lambda V:LEI[0]-6.-V[:,2]
    p=blech(tunnel_h,(-160,-168,290),(160,178,690),[lambda V:-164-V[:,1],lambda V:V[:,1]-YV(V[:,2]),unten,loch],h=4.2,tris=9000,innen=1100,fein=7500,rand=0,dicke=1.4,uv2=uv_seite,teiler=[(lambda V,i=i,e=e:np.where(V[:,0]<0,V[:,i+1]-KO[i]-e,99.)) for i in(0,1) for e in(-40,-34,-26,-14,0,14,26,34,40)])
    g=[q for q,m,_ in p.it if m=='lack'][0];lo=lambda V:(V[:,0]<0)&(np.abs(np.hypot(V[:,1]-KO[0],V[:,2]-KO[1])-36)<1.2);p+=bord(g,.8,4,8.,wo=lambda V:~lo(V)&(V[:,1]>-160),n=5)
    for c,zu in randkurven(g,lambda V:(V[:,1]>YV(V[:,2])-1.5)&(V[:,2]>LEI[0]-2),120):p+=fuge(c+[0,.9,0],tunnel_f,2.)
    p+=trittleiste(1,-153,150,(10,117))+trittleiste(-1,-30,150)
    # Ausschnitt der Kickstarterwelle: 3 mm umgebordelt, Gummimanschette 15 mm tiefer
    w=np.linspace(0,2*np.pi,57);y=KO[0]+36*np.cos(w);z=KO[1]+36*np.sin(w);x=-S.surf_x(tunnel_f,y[0],KO[1],60,200)[0];r=np.stack([np.stack([np.full(57,x+a),KO[0]+b*np.cos(w),KO[1]+b*np.sin(w)],1) for a,b in((.1,37.2),(-.5,36.4),(-.3,35.2),(1.2,34.),(5,33.6),(13,33.4))]);m=grid(r);k=m.V[m.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);d=k.mean(1)-[x,*KO];d[:,0]=-2;m=m if np.sum(f*(d*[1,-1,-1]))>0 else m.flip();p.add(m,'lack',dict(uv2=uv_seite))
    p.add(rev(fillet([(35,-15),(29,-15),(25,-11),(22,-15),(18,-10),(15,-13),(10,-12)],[0,3,3,3,3,2,0],24),36).xf(aim((-1,0,0)),(x,*KO)),'gummi')
    # Benzinhahn: flacher Drehknopf mit Griffmulden oben, Drahthebel links an der Haubenfuge
    zt=float(_zt(-32));a=np.linspace(0,2*np.pi,72,endpoint=False);kn=lambda r:np.stack([(r-1.9*np.maximum(np.cos(6*a),0)**2)*np.cos(a),(r-1.9*np.maximum(np.cos(6*a),0)**2)*np.sin(a)],1);R=aim((0,.05,1));p.add(lathe([(15,-4),(20,-3),(20,1.),(17,2.4),(9,3)],32,1).xf(R,(0,-32,zt)),'gummi');p.add(ext(kn(17),3,12,2.2,k=2).xf(R,(0,-32,zt)),'plastik');p.add(ext(rrect(3,20,1.2),11.9,12.7,.3,k=1,bot=False).xf(R@rotm((0,0,1),25),(0,-32,zt)),'plastik')
    c,n=anlegen(korpus_f,[[-22,-151,540.]]);c=c[0];p.add(schiene(np.stack([c+V3([0,a_,0]) for a_ in(-9,0,9)]),n[0],[(-4,-1),(4,-1),(4,.4),(-4,.4)]),'gummi');h=[c-n[0]*14,c+n[0]*4,c+[0,-7,17],c+[-2,-14,26],c+[-14,-15,30],c+[-27,-13,30]];p.add(tube(spline(h,30),3,10,caps='round'),'schraube',.78);return p
# ================================================================ Beinschild
EB={300:[(0,146),(36,146),(74,147),(140,152),(153,173),(164,203),(175,224),(191,229),(215,212),(234,179)],
 350:[(0,147),(36,147),(74,148),(140,154),(153,180),(163,213),(175,239),(192,247),(221,232),(245,198)],
 420:[(0,148),(35,148),(73,149),(139,158),(152,192),(162,233),(175,262),(193,271),(227,256),(256,222)],
 500:[(0,149),(34,150),(70,151),(137,164),(150,208),(160,255),(174,287),(192,296),(229,281),(265,246)],
 580:[(0,149),(30,151),(60,154),(118,170),(136,222),(152,275),(170,305),(191,311),(231,293),(266,259)],
 650:[(0,149),(25,151),(50,157),(93,188),(118,244),(141,292),(166,315),(191,318),(231,298),(265,264)],
 730:[(0,148),(23,151),(45,158),(81,201),(107,251),(133,291),(160,311),(187,313),(228,290),(260,256)],
 800:[(0,152),(23,155),(45,163),(78,205),(101,245),(125,274),(150,288),(177,288),(215,267),(244,240)],
 850:[(0,163),(22,166),(43,173),(74,206),(95,233),(115,251),(136,259),(158,260),(188,250),(212,235)],
 880:[(0,173),(22,176),(43,182),(72,205),(91,222),(108,233),(125,239),(142,240),(163,236),(181,230)],
 895:[(0,179),(21,181),(41,186),(69,203),(86,215),(101,223),(115,228),(129,229),(145,228),(158,227)]}
SCH=Beinschild(EB,rand=(24.,13.))
def _bogen_bei(y,z,innen=False):
    """Bogenlaenge auf dem rechten Schild, an der die Flaeche in Hoehe z die Tiefe y hat (Aussen- oder Innenflanke)"""
    b=np.linspace(0,330,900);q=SCH.punkt(b,np.full(900,float(z)));k=int(np.argmax(q[:,1]));i=np.arange(0,k+1) if innen else np.arange(k,900);return float(b[i[np.argmin(np.abs(q[i,1]-y))]])
def _unter_tunnel(V):
    """neg = bleibt: alles ausserhalb der Tunneloeffnung"""
    return -1.5-tunnel_f(V[:,0],np.full(len(V),152.),V[:,2])
@abschnitt
def schild(q=0):
    ecke=lambda V:300+42*(1-SCH.bogen(V)[1]/30.)-V[:,2]                              # untere Ecke 30 x 42 abgeschraegt
    c=V3([-60,float(SCH.y(-60.,838.)),838.]);t=SCH.punkt(V3([-1.,1.])*0+SCH.bogen(c[None])[0]+[-2,2],V3([838.,838.]));n=unit(np.cross(t[1]-t[0],SCH.punkt(SCH.bogen(c[None])[0],V3([842.]))[0]-SCH.punkt(SCH.bogen(c[None])[0],V3([834.]))[0]));n=n if n[1]>0 else -n
    loch=lambda V:np.where(np.linalg.norm(V-c,axis=1)<45,17.8-np.linalg.norm(np.cross(V-c,n),axis=1),-9.)
    a=SCH.haut();b=SCH.haut(-1.4).flip()
    for f in(_unter_tunnel,ecke,loch):a=schneide(a,f);b=schneide(b,f)
    # Kniedeckel rechts innen: 90 x 146, 4 mm erhaben, zweite Linie 14 mm weiter innen
    zk=V3([640,690,730,770,815.]);bk=V3([_bogen_bei(y,z,True) for y,z in zip((217.5,219.5,221.5,223.5,225.5),zk)]);rk=rrect(90,146,28,9)
    def dk(V):b_=SCH.bogen(V)[0];return s_poly(b_-np.interp(V[:,2],zk,bk),V[:,2]-729.,rk)
    hk=lambda V:(lambda d:4.*sstep(0,-6,d)+1.1*np.cos(np.clip((d+20)/3.2,-1,1)*np.pi/2)**2)(dk(V))
    for e in(0,2.,4.,6.,16.8,20.,23.2):b=randreihe(b,lambda V,e=e:np.where(V[:,0]>8,dk(V)+e,9.),0.)
    b=leicht(praegen(b,lambda V:hk(V)+2.6*sstep(6,45,SCH.bogen(V)[1])*sstep(306,340,V[:,2])*sstep(892,870,V[:,2])*sstep(24,44,np.linalg.norm(V-c,axis=1))),6500);a=leicht(a,8200);hin=a;g=schrift_schwalbe(76);b0=_bogen_bei(296,745)+10;BM={-1:b0,1:b0+9.};wi=35.
    # feine Netzreihen neben Keder und Schriftzug: ihr Schatten bleibt eine schmale, ruhige Linie
    for e in(-5.,3.6,7.5,13.,22.):a=randreihe(a,lambda V,e=e:np.where((np.abs(V[:,0])>118)&(V[:,2]>560),V[:,1]-_ys(V[:,2]),99.),e)
    def feld(V,s,q):
        b_=SCH.bogen(V)[0];u,v=s*BM[s]-b_,V[:,2]-744.;c_,w=math.cos(rad(wi)),math.sin(rad(wi));return u*c_+v*w if q==0 else v*c_-u*w
    for s in(1,-1):
        rest=[];i=a                                                               # Rechteck um den Schriftzug herausloesen und nur dort fein teilen
        for q,r in((0,44.),(1,15.)):
            for k in(1,-1):f=lambda V:k*feld(V,s,q)-r;rest.append(schneide(i,lambda V:-f(V)));i=schneide(i,f)
        for q,r in((0,44.),(1,15.)):
            for e in np.linspace(-r,r,int(r/2.4)+1)[1:-1]:i=randreihe(i,lambda V:feld(V,s,q),float(e))
        a=join(rest+[i])
    p=P();p.add(a,'lack',dict(uv2=uv_seite));p.add(b,'lack',dict(uv2=uv_seite));p+=bord(hin,1.4,4,8.,wo=lambda V:SCH.bogen(V)[1]<34,n=6);p+=bord(hin,.8,3,6.,wo=lambda V:(SCH.bogen(V)[1]>=34)&(loch(V)<-3),n=6)
    # Lenkschloss: Gummiring, Zylinder 6 mm zurueckgesetzt
    R=aim(-n,(0,0,1));p.add(rev(fillet([(18.4,-4),(18.6,1),(22,1.2),(21.5,3.8),(18.5,5),(16.5,3.5),(16.5,-4)],[0,0,.6,1.4,1.6,1.2,0],12),40).xf(R,c),'dekorw');p.add(lathe([(0,-14),(17,-14),(17,-7),(9.2,-7),(9.2,-4),(8,-3),(0,-3)],32,.7).xf(R,c),'plastik');p.add(lathe([(0,-3.2),(7.6,-3.2),(7.6,-2.4),(0,-2.4)],26,.3).xf(R,c),'chrom');p.add(ext(rrect(1.4,8,.3),-2.6,-2.2,.05,k=1,bot=False).xf(R,c),'schwarz')
    # Blechlasche unten hinten mit Schraube (haelt das Trittbrett)
    for s in(1,-1):
        p.add(ext(rrect(20,38,3),0,1.6,.4,k=1).xf(t=(s*203,208,300)),'lack');p+=sechskant(10,4.5,14,maske=.7).xf(aim((0,0,-1)),(s*203,206,300))
    # Schriftzug aus einem Stueck Alu: steigt 34 Grad in Leserichtung, beginnt links am Keder
    for s in(1,-1):p+=SCH.auflegen(g,(s*BM[s],744.),wi,'alu',.1)
    return p
# ================================================================ Lampengehaeuse (fest am Schild)
RC=V3([0,427.,824.5]);RU=V3([0,.216,.9764]);RN=V3([0,.9764,-.216])              # Mundebene der Lampe, 12,5 Grad nach vorn geneigt (Mittel beider Fotos)
LC=V3([0,405,830.]);LN=unit((0,1,-.11));LS=.917;LMA=V3([0,430,832.])                     # Scheinwerfer im Trichter; LMA = Lichtmarker
_yf=glatt([540,600,650,700,722,734,744,752,780],[372,396,410,415,414,410,403.5,397,392]);_wf=glatt([540,600,650,700,740,760,790,820,840,905],[40,50,58,65,69,74,85,92,93,93])
_xs=glatt([540,581,640,700,760,800,845,881,905],[176,180,186,191,192,190,183,160,140]);_zn=np.array([540,581,610,640,670,700,730,760,790,820,845,868]);_ys=glatt([*_zn,881,899,915],[*(SCH.y(_xs(_zn),_zn)+3.8+2.6*sstep(800,868,_zn)),*(np.array([249,236,222])+6)])     # Naht liegt auf dem Beinschild auf
_zt2=glatt([200,235,288,340,400,449,480],[873,880.5,893,901,904.8,905,904])
def mund(x,z,a=93.,b=84.,n=3.2):
    """Abstand zum Umriss des Lampenmunds (negativ innen), in der Mundebene gemessen"""
    u=np.abs(x)/a;v=np.abs((z-RC[2])/RU[2])/b;q=(u**n+v**n+1e-9)**(1/n);return (q-1)/np.sqrt((u**(n-1)/a)**2+(v**(n-1)/b)**2+1e-9)*q**(n-1)
_lip=glatt([0,50,90,130,172,200],[668,640,618,597,581,574])
def lampe_f(x,y,z):
    X=np.abs(x);yf=_yf(z);wf=_wf(z);xs=_xs(z);ys=_ys(z);u=np.clip((yf-14-y)/(yf-14-ys),0,1.5);W=wf+(xs-wf)*u**2.6;r=(36+24*np.clip((760-z)/140,0,1))*(1-.72*sstep(735,775,z));a=rmax(X-W,(y-yf)*.98,r);f=rmax(a,(z-_zt2(y))*.99,26+36*np.clip((430-y)/170,0,1)**1.2)
    f=smin(f,smax(mund(x,z)*.985,335-y,24),11)                                     # vorn in den eckig-runden Mund auslaufen
    d=z-_lip(X);return f-5.5*(1-sstep(0,11,d))-1.2*np.exp(-((d-15)/5)**2)*0         # Unterkante nach aussen geboerdelt
def _mundschnitt(V):return np.minimum((V-RC)@RN+5.,(1.2+9*sstep(745,753,V[:,2])-mund(V[:,0],V[:,2]))*9)
def keder(kurve,feld):
    """glattes Gummiprofil 6 x 4 auf der Naht"""
    q=weich(kurve,14,6.);q,n=anlegen(feld,q,6);q=weich(q,9,6.);n=np.stack([np.convolve(np.pad(n[:,i],6,mode='edge'),np.ones(13)/13,'valid') for i in range(3)],1)[:len(q)] if len(n)==len(q) else resample(n,len(q))
    return P((schiene(q,n,[(-2.8,-2),(2.8,-2),(2.7,.9),(1.9,2.4),(.8,3.),(-.8,3.),(-1.9,2.4),(-2.7,.9)]),'gummi',None)),q
@abschnitt
def lampengehaeuse(q=0):
    p=blech(lampe_f,(-215,215,540),(215,470,925),[lambda V:_lip(np.abs(V[:,0]))-V[:,2],lambda V:_ys(V[:,2])-V[:,1],_mundschnitt],h=3.4,tris=14000,innen=900,fein=9500,rand=0,uv2=uv_seite,linien=[lambda V,t=t:V[:,2]-_lip(np.abs(V[:,0]))-t for t in(3.,7.,11.)]);g=[a for a,m,_ in p.it if m=='lack'][0]
    na=lambda V:V[:,1]<_ys(V[:,2])+4;a=g
    for e in(3.4,7.5,13.,22.):a=randreihe(a,lambda V,e=e:np.where(V[:,2]>560,_ys(V[:,2])-V[:,1],99.),e)       # ruhiger Schatten neben dem Keder
    p.it=[(a,m,b) if q is g else (q,m,b) for q,m,b in p.it]
    for c,zu in randkurven(g,na,120):
        k,q=keder(c,lampe_f);p+=k
        for e in(q[0],q[-1]):                                                      # Klammer mit umgelegter Nase am unteren Ende
            if e[2]>700:continue
            s=math.copysign(1,e[0]);c_=V3([[e[0]-s*1,e[1]-1,e[2]+3]]);c_,n=anlegen(lampe_f,c_,6);R=aim(n[0],(0,.25,1));o=fillet([(-8,-15),(8,-15),(8,4),(4.5,8),(-4.5,8),(-8,4)],[2,2,2,3,3,2],20,True);p.add(ext(o,3.6,4.8,.3,k=1).xf(R,c_[0]),'schraube',.72);p.add(ext(rrect(16,1.2,.4,20),-2,4.4,.3,k=1).xf(R@rotm((1,0,0),0),c_[0]+R@V3([0,-14.6,0])),'schraube',.72);p+=linse(12,3.2,maske=.7).xf(R,c_[0]+R@V3([0,-5.5,4.8]))
    p+=bord(g,1.5,6,6.,n=6,wo=lambda V:~na(V)&(V[:,2]<700))
    y=float(_yf(699));p+=hupe_rund().xf(aim((0,1,.01)),(0,y+1.5,699))
    for s in(1,-1):
        c,n=anlegen(lampe_f,[[s*177,272,842.]]);p+=linse(14,3.8,maske=.5).xf(aim(n[0],(0,.4,1)),c[0])
    # Zuendschloss: gewoelbte Chromrosette auf Gummi, geripptes Hebelchen; daneben Blindstopfen
    c=V3([-37,329,float(_zt2(329))+2.]);R=aim((-.03,-.185,1));p.add(lathe([(26,-6),(31.4,-6),(31.4,.9),(26,.9)],48,.5).xf(R,c),'gummi');p.add(rev(fillet([(31,-4),(31,3.2),(27,5.2),(18,6.8),(8,7.4),(0,7.4)],[0,1.6,6,10,6,0],12),52).xf(R,c),'chrom')
    for w in(-58,-20,20,58,180):                                                     # eingeschlagene Schaltstellungen
        a=rad(90-w);p.add(ext(rrect(1.1,5,.4,20),0,.35,.1,k=1,bot=False).xf(R@aim((math.cos(a)*.17,math.sin(a)*.17,1),(math.cos(a),math.sin(a),0)),c+R@V3([25*math.cos(a),25*math.sin(a),5.55])),'schwarz')
    p.add(lathe([(12,6),(12,10),(10,12),(0,12)],30,1).xf(R,c),'plastik');h=sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,5,14.5),(8.6-np.clip(y,0,30)*.17,20,7.5),4),s_cyl(x,y,z,(0,0,9),(0,0,21),11,2),4)+.9*np.where(np.abs(x)>4,np.abs(np.sin(y*.9)),0)*(y>3),(-14,-20,6),(14,30,27),1.3,tris=900);p.add(h.xf(R@rotm((0,0,1),-24),c),'plastik')
    c,n=anlegen(lampe_f,[[0,300,900.]]);p.add(lathe([(0,-2),(8,-2),(8,1.6),(6.6,2.4),(0,2.4)],28,.6).xf(aim(n[0]),c[0]),'plastik');return p
def scheinwerfer(kind):
    p=lampenring(RC,RU,RN,lc=LC,ln=LN,rk=71.8,tief=3.)+headlight(kind).xf(S=(LS,LS,LS*.9)).xf(aim(LN),LC)
    for s in(1,-1):                                                                 # Senkschrauben links und rechts im Trichter
        d=unit(V3([-s*.42,.9,-.1]));p+=P((rev([(4.6,-1),(4.6,.5),(0,.7)],20).xf(aim(d),(s*81.5,415.,826)),'schraube',.35),(ext(rrect(8,1.2,.2),.3,.85,.1,k=1,bot=False).xf(aim(d),(s*81.5,415.,826)),'schwarz',None))
    return p
SPC=V3([38,326,908.]);SPN=unit((0,-.12,.99));SPU=unit((0,.99,.12));SPS=.704
_ah=glatt([0,30,60,90,120,142],SCH.y(V3([0.,30,60,90,120,142]),np.full(6,893.))-1.5)
def _blende(x,t):
    """Verschlussblech zwischen Lampengehaeuse und Oberkante des Beinschilds (steht hinten nicht ueber)"""
    X=np.abs(x);v=glatt([0,60,110,142],[245,241,235,231])(X);y=v+(_ah(X)-v)*t;return y,901-9*np.clip((y-229)/16,0,1)**1.4-3.5*np.asarray(t,float)**2
def abdeckung():
    """Armaturenblech: 1,2 mm, seidenmatt dunkelgrau, schliesst buendig am Beinschild ab, Gummimanschette am Steuerrohr"""
    p=P();n=41;m=13;xs=np.linspace(-142,142,n);ts=np.linspace(0,1,m);Q=np.array([[[x,*_blende(np.array(x),np.array(t))] for t in ts] for x in xs]);g=grid(Q);k=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);u=grid(Q-[0,0,1.2])
    if k[:,2].sum()<0:g=g.flip()
    else:u=u.flip()
    p.add(g,'kasten');p.add(u,'kasten');h=Q[:,-1];d=np.gradient(h,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True);p.add(tube(h-[0,0,1.2],1.7,10,caps='round'),'kasten')
    for i in(0,-1):p.add(tube(Q[i]-[0,0,1.2],1.3,8,caps='round'),'kasten')
    p.add(tube(Q[:,0]-[0,0,.6],.75,8,caps='round'),'kasten')                                        # Vorderkante geschlossen
    for s in(1,-1):y,z=_blende(np.array(66.),np.array(.5));p+=linse(14,3.2,maske=.55).xf(aim((s*.05,-.12,1),(s*.8,.5,0)),(s*66,float(y),float(z)))
    a=achse(899);p.add(lathe([(17,-12),(29,-12),(29,-2),(27.5,1),(24.5,4),(25,6.4),(20.5,8),(18.6,10.5),(17,10.5)],36,1.5).xf(FR,a),'gummi');return p
# ================================================================ Kotfluegel, Lenkung
KFS=[((804,585),(790,562),13),((797,591.5),(780,561.5),26),((781,601),(764,560.5),36),((750,615),(738,559),45),((700,631.5),(684,556),54),((640,647.5),(622,555),62.5),((580,661.5),(562,552),70.5),((512,667),(500,537),77.5),((448,658.5),(452,506),82.5),((386,637),(420,463),85),((329,592),(404,415),84),((289,524),(394,362),79),((264,440),(377,312),74),((251,352),(351,266),71),((245,274),(318,234),69),((243,210),(284,211),63)]
def KFB():return rundbug(KFS,fein=8500,mulden=[([(404,604),(470,628),(550,630),(640,611),(730,580)],38,3.4,.14,.5),([(420,582),(490,590),(575,586),(660,570),(735,556)],36,3.,.14,.5),([(368,540),(338,470),(314,400),(300,325)],44,3.2,.35,.4)])
def kotfluegel():
    p,auf=KFB()
    for y,z in((396,573),(292,289)):
        q,n=auf(y,z)
        for s in(1,-1):p+=gummilager(q-n*.6,s,15)
    return p
BC=V3([0,200,968.]);GI=V3([-190,99,997.]);GO=unit((-132,-62,18.))                 # Bezug fuer Star/Habicht und die Umbaulenker
BCS=V3([0,200,957.]);GIS=V3([-178,124.5,991.]);GOS=unit((-.93,-.32,.17));BLE=133.   # Serienlenker der Schwalbe; BLE = Lenkerende ab Griffanfang
def schwinge_vorn(PV,A,versteift=False,xa=61,xl=52,auge=(92,30)):
    """Langschwinge: Rohr 25, vorn 70 mm flach auf 34 x 9 geschmiedet, Bund und Mutter SW 19, U-Halter der Federbeine"""
    if versteift:return langschwinge(PV,A,xa,xl,12.5,True,auge)
    p=P();PV=V3(PV,float);A=V3(A,float);m='schwarz';p.add(rev(fillet([(9,-xl+4),(19.5,-xl+4),(19.5,xl-4),(9,xl-4)],1.4,40),32).xf(AX,PV),m);e=unit(A-PV);h=unit(np.cross([1,0,0],e));L=float(np.linalg.norm(A-PV));w=np.linspace(0,2*np.pi,33)[:-1]
    for s in(1,-1):
        X=V3([s,0,0]);p.add(tube([PV+X*(xl-10),PV+X*(xa-4)+e*14,PV+X*xa+e*46,A+X*xa-e*84],12.5,22,fil=[0,20,28,0]),m)
        S=[(-84,12.5,12.5,2),(-78,12.6,12.3,2.05),(-72,13.3,10.6,2.3),(-65,14.7,7.6,2.8),(-58,16.1,5.4,3.8),(-50,16.8,4.6,5.5),(-42,17,4.5,7),(-14,17,4.5,7)]+[(17*math.sin(a),17*math.cos(a),4.5,7) for a in np.linspace(-.5,1.45,12)]
        Q=np.stack([np.stack([(A+X*xa+e*a+h*b*np.sign(math.cos(k))*abs(math.cos(k))**(2/n)+V3([1,0,0])*c*np.sign(math.sin(k))*abs(math.sin(k))**(2/n)) for k in w]) for a,b,c,n in S]);g=grid(Q,cv=True);p.add(g if np.sum(g.V[g.T].mean(1)[:,0]*0+np.einsum('ij,ij->i',np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]),g.V[g.T].mean(1)-(A+X*xa-e*30)))>0 else g.flip(),m,dict(b=.35))
        p+=onx(P((lathe([(6,0),(15,0),(15,2.6),(13.6,4),(6,4)],36,.8),'schraube',.35)),A+X*(xa+4.4),s);p+=onx(bolt(12,19,10,typ='mutter',washer=False,ueber=10),A+X*(xa+8.4),s)
        f=A-e*auge[0]+h*auge[1]+X*xa;M=np.stack([e,h,np.cross(e,h)],1);o=fillet([(-22.5,-auge[1]+9),(22.5,-auge[1]+9),(20,2),(11,13),(-11,13),(-20,2)],[3,3,14,9,9,14],16,True)                                                      # U-Halter 45 x 40, Blech 3 mm
        for u in(-15.,16.):p.add(ext(o,-1.5,1.5,.6).xf(M,f+X*u),m)
        p.add(ext(rrect(45,34,2),-1.5,1.5,.6).xf(np.stack([e,V3([1,0,0]),np.cross(e,[1,0,0])],1),f+X*.5-h*(auge[1]-10.5)),m)
        p+=onx(bolt(8,13,6),f+X*17.6,s);p+=onx(bolt(8,13,6.5,typ='mutter',ueber=3),f-X*16.6,-s);p+=onx(bolt(8,13,6),PV+X*(xl+4),s)
    p.add(rev([(6,-xa),(6,xa)],16).xf(AX,A),'stahl');return p
def lenker(kind):
    """-> P, Griffanfang innen links, Richtung, Rahmen"""
    p=P();ser=kind=='stock'
    if ser:h=[(0,0,0),(-52,-4,2),GIS-GOS*66-BCS,GIS+GOS*127-BCS];r=[0,60,60,0]
    elif kind=='enduro':h=[(0,0,0),(-52,0,2),(-112,-10,62),(-184,-46,96),(-352,-104,100)];r=[0,40,46,60,0]
    else:h=[(0,0,0),(-60,16,2),(-120,22,-6),(-310,-52,-16)];r=[0,40,40,0]
    B0=BCS if ser else BC;H=[B0+V3(q) for q in h];g=fillet([q*[-1,1,1] for q in H[:0:-1]]+H,r[:0:-1]+[0]+r[1:],10);p.add(tube(g,11,18),'chrom' if kind!='stummel' else 'schwarz');o=unit(H[-1]-H[-2]);gi=GIS if ser else H[-1]-o*128
    fw=unit((0,1,-.30 if ser else -.24 if kind!='stummel' else -.1));M,t=bar_frame(gi,o,fw);h='schwarz' if ser else 'rot';L=lever(h,1.12 if ser else 1.0)+switch_left().xf(t=(0,0,16 if ser else 0));Rr=lever(h,1.12 if ser else 1.0)+throttle_right();p+=L.xf(M,t)+Rr.xf(M,t).mir()
    # Steuerrohr, Klemmbock
    a=achse(905)
    if ser:
        p.add(tube([achse(872),achse(924)],[(0,17),(1,17)],30),'schwarz');p.add(sdf_geo(lambda x,y,z:smin(smin(s_box(x,y,z,(0,BCS[1],BCS[2]-2),(27,15,15),5),s_cap(x,y,z,achse(924),(0,BCS[1]+3,BCS[2]-12),18,18),8),s_box(x,y,z,(0,achse(921)[1]-20,921),(9,12,15),3),4),(-32,BCS[1]-26,896),(32,BCS[1]+50,BCS[2]+18),2.4,tris=1100),'schwarz')
        c=achse(921)+[0,-26,0]
        for s in(1,-1):p+=sechskant(10,4.5,16,maske=.5).xf(aim((s,0,0)),c+[s*9,2,0])                                                       # Klemmschraube am Steuerrohr
    else:
        p.add(tube([achse(880),achse(952)],[(0,17),(1,17)],26),'schwarz');p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,BC[1],BC[2]-3),(30,17,19),5),s_cap(x,y,z,achse(940),(0,BC[1]+4,BC[2]-16),18,19),9),(-34,BC[1]-22,915),(34,BC[1]+40,BC[2]+20),2.6,tris=900),'alu')
        for s in(1,-1):
            for e in(1,-1):p+=bolt(7,11,6,typ='inbus').xf(t=(s*20,BC[1]+e*10,BC[2]+15.6))
    mi=V3([-1,1,1.]);a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1];T=(t+M@THR_CABLE[0])*mi;w=(M@THR_CABLE[1])*mi;K_=lambda q,r=3.:p.add(tube(q,r,9,caps=None),'kabel')
    if ser:
        p+=abdeckblech()
        # Zuege haengen frei unter dem Blech und laufen in weichen Boegen am Steuerrohr entlang in die Oeffnung
        ziel=lambda x,y=0.:[V3([x*1.25,222+y,928]),V3([x,227+y,905]),V3([x*.8,236+y,872])]
        K_(spline([a,a+d*16,V3([a[0]*.62,a[1]+22,956])]+ziel(-23),44));K_(spline([a*mi,(a+d*16)*mi,V3([-a[0]*.62,a[1]+22,956])]+ziel(23),44));K_(spline([T,T+w*14,V3([T[0]*.6,176,962])]+ziel(30,-10),40),2.8);s0=t+M@V3([-14,0,-50]);K_(spline([s0,s0+V3([16,10,-14]),V3([-72,172,946])]+ziel(-31,-12),40),4.2);K_(spline([V3([-24,212,966]),V3([-34,206,944])]+ziel(-15,-16),24),2.2)
        for z in(912,):p.add(tube([V3([0,achse(z)[1]-6,z])+V3([31*math.cos(w),25*math.sin(w),-10*math.sin(w)]) for w in np.linspace(0,2*np.pi,25)],1.4,6,caps=None),'plastik')   # Kabelbinder
    else:
        for q,w_,x in((a,d,-16),(a*mi,d*mi,20)):e=V3([x,248,896]);K_(spline([q,q+w_*14,q*[.62,1,1]+w_*20+[0,26,4 if kind!='enduro' else -14],V3([x*2.6,250,936]),e,e+[0,-6,-26]],34),2.9)
        K_(spline([T,T+w*14,V3([T[0]*.52,238,944]),V3([34,240,900]),V3([32,232,872])],30),2.7)
    return p,gi,o,M,t
# Lenkerabdeckung KR51/2: 1 mm starkes Blech, unten offen. Mitte, halbe Tiefe oben, Hoehe, Schuerzentiefe vorn/hinten ueber |x|
_cy=glatt([0,50,105,150],[198,190,152,135]);_ch=glatt([0,55,110,150],[32,28,19,16]);_cz=glatt([0,45,105,150],[973,975.5,992,1001]);_cv=glatt([0,35,62,90,120,150],[53,50,38,27,22,20]);_cr=glatt([0,40,72,100,125,150],[59,55,39,27,22,20]);CB=146.
def _saum(V):X=np.abs(V[:,0]);a=V[:,1]-_cy(X);k=sstep(-9,9,a);return _cz(X)-(_cr(X)*(1-k)+_cv(X)*k)-V[:,2]
def abdeck_f(x,y,z):
    X=np.abs(x);a=y-_cy(X);h=_ch(X);t=_cz(X)-z;e=1-sstep(60,150,X)*.6;v=(a-h-t*.54*e+9*e*np.exp(-(t/16)**2))*.89;r=(-a-h-t*.32*e+6*e*np.exp(-(t/16)**2))*.95;return rmax(-t,rmax(v,r,3),13)-1.6*np.maximum(1-(np.sqrt((X-33)**2+((y-_cy(33.))*.55+11)**2)/19)**2,0)**2
def standlicht():
    p=P();c=V3([0,200,974.]);b=lambda x,y,z,q=0:s_box(x,y,z,(0,200,986),(29-(z-974)*.30-q,8.5-(z-974)*.10-q,12.5-q),6);p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(0,200,973.5),(33,11.5,3.4),2.4),(-36,186,968),(36,214,979),1.8,tris=500),'chrom');p.add(sdf_geo(lambda x,y,z:smax(b(x,y,z),np.abs(y-200)-1.6,.4),(-32,190,972),(32,210,1002),1.5,tris=500),'chrom')
    a=sdf_geo(lambda x,y,z:smax(b(x,y,z,.7)+.35*np.abs(np.sin(x*1.05)),200.8-y,.5),(-32,198,975),(32,212,1001),1.5,tris=900);p.add(a,'dekorw');p.add(Geo(a.V*[1,-1,1]+[0,400,0],a.T[:,::-1],None,None if a.N is None else a.N[:,::-1]*[1,-1,1]),'licht_hinten')
    for s in(1,-1):p+=linse(7,1.8,maske=.4).xf(t=(s*41,200,975.0))
    return p
def schriftzug_abdeckung(h=8.4,hoch=1.7):
    """nur das Wort simson aus blankem Alu, liegt vorn auf der Lenkerabdeckung und folgt der Woelbung"""
    g=schrift_simson(h,0,hoch);_,n=anlegen(abdeck_f,[[0,246,945.]]);n=n[0]/np.linalg.norm(n[0]);R=aim(n,(0,0,1));c,_=anlegen(abdeck_f,[[0,246,945.]])
    V=g.V.copy();u=V[:,2].copy();V[:,2]=0;q,m=anlegen(abdeck_f,V@R.T+c[0]);return Geo(q+m*(u-.25)[:,None],g.T)
@abschnitt
def abdeckblech(q=0):
    p=blech(abdeck_f,(-160,90,880),(160,290,1016),[_saum,lambda V:np.abs(V[:,0])-CB],h=2.6,tris=7000,innen=700,fein=4600,rand=0,dicke=1.2,mat='lack2');g=[a for a,m,_ in p.it if m=='lack2'][0];p+=bord(g,1.4,4,6.,mat='lack2',lmin=30,n=6);p+=standlicht()
    p.add(schriftzug_abdeckung(),'alu',.1)
    for s in(1,-1):
        c,n=anlegen(abdeck_f,[[s*(CB-13),float(_cy(CB-13)),1000.]]);p.add(lathe([(4,-2),(9.5,-2),(9.5,.7),(4,.7)],24,.4).xf(aim(n[0]),c[0]),'gummi');p+=linse(13,2.2,maske=.4).xf(aim(n[0],(s*.4,1,0)),c[0]+n[0]*.5)
    return p
# ---- Lenkerverkleidung der frueheren Bauart (Star, Habicht)
_by=glatt([0,60,118,192,230],[200,196,168,99,82]);_bz=glatt([0,60,118,192,230],[968,972,981,992,997]);_bu=glatt([0,40,80,120,190,230],[64,56,37,24,17,17]);_bt=glatt([0,60,120,190,230],[37,33,24,18,18])
@abschnitt
def schale(q=0):
    """Lenkerverkleidung (zweite Lackfarbe) mit Standlicht"""
    def fn(x,y,z):
        X=np.abs(x);u=y-_by(X);v=z-_bz(X);b=_bu(X);w=_bt(X)*(1-.34*np.clip(-v/np.maximum(b,30),0,1)**1.5);f=rmax(np.abs(u-3)-w,np.abs(v-(17-b)/2)-(17+b)/2,14);return rmax(f,X-190,7)
    p=P();p.add(sdf_geo(fn,(-196,60,890),(196,246,1020),3.0,tris=7000),'lack2');z=985.
    p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(0,200,988),(25,11,6),3),(-30,186,980),(30,214,998),2,tris=300),'chrom');a=sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(0,200,998),(21+(998-z)*.12,8.5,11),4),-(y-200),.6),(-28,190,986),(28,212,1012),1.8,tris=360);p.add(a,'dekorw');p.add(Geo(a.V*[1,-1,1]+[0,400,0],a.T[:,::-1],None,None if a.N is None else a.N[:,::-1]*[1,-1,1]),'licht_hinten')
    c=V3([0,239.6,948]);R=aim((0,.96,-.28));p.add(lathe([(0,0),(17,0),(17,2),(14.5,3.2),(13.6,2.4),(0,2.4)],40,.7).xf(R,c),'chrom')
    for q in(1,-1):p.add(ext(fillet([(q*12,-8),(q*25,-7),(q*31,0),(q*25,7),(q*12,8)],[0,3,2,3,0],20,True)[::q],0,1.8,.5,k=1).xf(R,c),'chrom');p+=P(*[(ext(rrect(9,1.1,.4,30,(q*21,e)),1.5,2.3,.2,k=1).xf(R,c),'schwarz',None) for e in(-3,0,3)])
    p.add(text_geo('S',FB,17,.7).xf(R,c+R@V3([0,0,2.3])),'dekor');return p
def spiegel_rund(d=95):
    """runder Spiegel der KR51/2: Fuss = Ursprung (auf der Hebelschelle), 34 mm senkrecht, Knick, 173 mm gerade; Glas nach hinten"""
    p=P();p+=sechskant(14,7,18,maske=.4).xf(t=(0,0,-9));p.add(lathe([(0,0),(6.4,0),(6.4,5),(4.6,7),(4,9)],20,.6),'schraube',.35);e=V3([-14,-93,181.]);p.add(tube([V3([0,0,2]),V3([0,13,31]),e+V3([0,8,0])],4,14,fil=[0,16,0]),'chrom');M=aim((.10,-1,.05));c=e+V3([0,0,2])
    p.add(rev(fillet([(0,-17),(13,-16.5),(30,-12),(d/2-2,-3),(d/2,3)],[0,8,40,14,0],12),52).xf(M,c),'plastik');p.add(lathe([(d/2-.5,1),(d/2+2.4,1.4),(d/2+2.8,4.5),(d/2+2,7.6),(d/2-3.4,7.9),(d/2-3.6,5.5)],56,1).xf(M,c),'gummi');p.add(rev([(d/2-3,5.8),(d*.3,6.6),(0,6.9)],56).xf(M,c),'spiegel');return p
# ================================================================ Rahmen, Kleinteile
def rahmen():
    p=P();m='schwarz';p.add(tube([achse(872),achse(716)],23,26),m)
    for s in(1,-1):
        p.add(tube([achse(724)+[s*10,-14,0],V3([s*34,236,640]),V3([s*70,150,560]),V3([s*88,40,452]),V3([s*88,-120,430]),V3([s*70,-250,430]),V3([s*62,-430,640]),V3([s*62,-590,664])],13,14,fil=70),m)
        p.add(tube([V3([s*88,-120,430]),V3([s*66,-190,380]),V3([s*62,-206,300]),V3([s*66,-150,262])],13,14,fil=30),m)
        p.add(tube([V3([s*104,-196,284]),V3([s*104,120,280]),V3([s*96,166,310]),V3([s*70,176,430])],11,14,fil=36),m)            # Laengsholm unter dem Trittbrett
        for y in(-104,96):p.add(tube([(s*104,y,282),(s*206,y,286 if y<0 else 291)],8,12),m)
        p.add(tube([V3([s*62,-206,300]),V3([s*104,-196,284])],10,12),m);o=ext(fillet([(-34,-34),(34,-34),(26,40),(-26,40)],[8,8,8,8],20,True),-3,3,1);p.add(o.xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*60,-112,240)),m)
        p.add(tube([V3([s*62,-430,640]),FO*[s,1,1]+[-s*16,0,0]],9,12),m);p.add(tube([V3([s*62,-206,300]),V3([s*60,-440,292]),V3([s*62,-500,470])],9,12,fil=30),m)
        p+=soziusraste(s)
    return p
def soziusraste(s):
    """hochgeklappte Beifahrerraste: gebogener Blechhalter mit zwei Laschen, gerilltes Gummi, flache Endkappe; lehnt aussen an der Haube"""
    p=P();h=V3([s*128,-468,288.]);d=unit((.33,.32,.89) if s>0 else (-.27,.46,.85));R=aim(d,(s,0,0));m='schraube'
    p.add(ext(fillet([(-15,-14),(15,-14),(15,14),(-15,14)],3,20,True),18,21,.9,k=1).xf(R,h),m,.62)
    for k in(-1,1):p.add(ext(fillet([(-12,-15),(12,-15),(13,20),(-13,20)],[11,11,2,2],20,True),-1.5,1.5,.8,k=1).xf(np.stack([np.cross(d,R[:,0]*1.),d,R[:,0]],1),h+R[:,0]*k*13.5),m,.55)
    p+=bolt(8,13,5.5).xf(aim(R[:,0]),h+R[:,0]*15);p+=bolt(8,13,6,typ='mutter').xf(aim(-R[:,0]),h-R[:,0]*15);p.add(tube([h-R[:,0]*13,h+R[:,0]*13],5,12),'stahl')
    n=12;L=100.;pr=[(9,0),(15,0),(16,1.4)]
    for i in range(n):z=6+i*(L-14)/n;t=(L-14)/n;pr+=[(16,z),(16,z+t*.55),(13.6,z+t*.64),(13.6,z+t*.92)]
    pr+=[(16,L-8),(17.6,L-6.6),(18,L-5.4),(18,L-1.6),(16.6,L),(0,L+.6)];p.add(rev(pr,24).xf(R,h+d*21),'gummi',dict(abrieb=.35))
    p.add(tube([V3([s*60,-440,292]),V3([s*96,-466,286]),h+[-s*16,0,-3]],8,12,fil=14),'schwarz');p.add(ext(rrect(22,26,4),-2,2,.8).xf(aim((s,0,0)),h+[-s*17,0,-3]),'schwarz');return p
GA=V3([50,-722,726.]);GB=V3([50,-905,556.]);GD=unit(GB-GA);GN=V3([0,-GD[2],GD[1]]);GN=GN if GN[2]>0 else -GN                    # Gepaecktraeger: Rohrbahn aussen (rechts), Laengs- und Hochrichtung
def rippenrohr(a,b,r,n=30,rillen=12):
    """Rohr mit laengsgerieftem Kunststoff"""
    a,b=V3(a),V3(b);w=np.linspace(0,2*np.pi,rillen*4,endpoint=False);k=np.tile([0,0,-.75,-.75],rillen);R=aim(unit(b-a),(0,0,1));L=np.linalg.norm(b-a);S=[(0,r-1.5),(.8,r-.4),(1.8,r),(L-1.8,r),(L-.8,r-.4),(L,r-1.5)];g=grid(np.stack([np.stack([(q+k*(q==r))*np.cos(w),(q+k*(q==r))*np.sin(w),np.full(len(w),z)],1) for z,q in S]),False,True);f=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);m=g.V[g.T].mean(1)*[1,1,0];g=g if np.sum(f*m)>0 else g.flip();return g.xf(R,a)
FO=V3([88,-497,588.]);FU=V3([88,-546,326.])
def blinker_(s):return ochsenauge().xf(aim(GOS*[-s,1,1],(0,1,0)),(GIS+GOS*BLE)*[-s,1,1])
def gepaeck():
    """Klapptraeger der KR51/2: vier geriefte Rohre, Aufbockgriff, hinterer Buegel, zwei gewickelte Chromlaschen, Gummipuffer, Gummiriemen mit Schnalle"""
    p=P();E=lambda t,x=50.,h=0.:V3([x,*(GA+(GB-GA)*t)[1:]])+GN*h
    for x in(-62,62):p.add(rippenrohr(E(-.01,x),E(1.0,x),7.),'plastik')
    for x in(-19,19):p.add(rippenrohr(E(.02,x),E(.97,x),6.),'plastik')
    g=[E(.05,62),GA+[8,-4,18],V3([53,-733,768]),V3([52,-737,797]),];p.add(tube(g+[q*[-1,1,1] for q in g[::-1]],6,14,fil=[0,26,18,17,17,18,26,0]),'chrom')          # Griff steht frei hinter der Bank
    h=[E(.93,62),E(1.06,62),V3([58,-962,540]),V3([48,-985,604])];p.add(tube(h+[q*[-1,1,1] for q in h[::-1]],6,14,fil=[0,26,24,20,20,24,26,0]),'chrom')
    for t,loch in((.10,False),(.74,True)):                                      # Laschen: 40 breit, aussen um die Rohre gerollt, Mitte tiefer
        r=7.9;a=np.linspace(rad(-60),rad(120),9);o=[(62+r*math.cos(w),r*math.sin(w)) for w in a];o=o+[(50,2.0),(41,-1.2)];o=V3(o+[(-x,y) for x,y in o[::-1]]);c=E(t,0);R=np.stack([V3([1,0,0]),GD,GN],1)
        q=resample(o,40);T=np.gradient(q,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True);N=np.stack([T[:,1],-T[:,0]],1);N*=np.sign(np.sum(N[len(N)//2]*[0,1])) or 1;ob=q+N*.8;un=q-N*.8;w=20.
        sc=[(ob,-w+.5),(ob,w-.5),(ob*1.-N*.5,w),(un+N*.5,w),(un,w-.5),(un,-w+.5),(un+N*.5,-w),(ob-N*.5,-w)];G=grid(np.stack([np.stack([u[:,0],np.full(len(u),v),u[:,1]],1) for u,v in sc]),True,False);G=G.xf(R,c);k=G.V[G.T]-c;p.add(G if np.sum(np.einsum('ij,ij->i',np.cross(k[:,0],k[:,1]),k[:,2]))>0 else G.flip(),'chrom')
        if loch:
            for x in(-24,0,24):p.add(ext(rrect(6,22,2.9),-.3,.25,.1,k=1,bot=False).xf(R*[-1,1,1],c+V3([x,0,0])+GN*(-1.2+.8)),'schwarz')
        for s in(1,-1):p+=bolt(6,10,4).xf(aim(GN),c+V3([s*39,0,0])+GN*(-.4))
    for t in(.10,.74):
        for s in(1,-1):
            a=E(t,s*46,-5);b=a.copy()
            for q in np.arange(4,70,1.):
                b=a-GN*q
                if korpus_f(*b[:,None])[0]<0:break
            p.add(tube([a,b],[(0,8),(.7,8),(1,9.5)],16),'gummi')
    # Gummiriemen: haengt 12 mm durch, Schnalle bei 55 Prozent, Drahthaken an beiden Enden
    a=V3([-37,-741,804.]);b=V3([-33,-988,611.]);t=np.linspace(0,1,24);q=a+(b-a)*t[:,None];q[:,2]-=12*4*t*(1-t);q[:,0]+=2.5*np.sin(t*5);T=np.gradient(q,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True);N=np.cross(np.broadcast_to(V3([1,.0,0]),T.shape),T);N/=np.linalg.norm(N,axis=1,keepdims=True);N*=np.where(N[:,2:]>0,1,-1);p.add(schiene(q,N,[(-10,-1.5),(10,-1.5),(10,1.1),(9.2,1.5),(-9.2,1.5),(-10,1.1)]),'gummi')
    i=13;R=np.stack([np.cross(T[i],N[i]),T[i],N[i]],1);rs=[(-13,-11),(13,-11),(13,11),(-13,11)];rs=np.c_[fillet(rs,3,20,True),np.full(len(fillet(rs,3,20,True)),2.4)];p.add(tube(np.concatenate([rs,rs[:1]]),1.5,8,caps=None).xf(R,q[i]),'schraube',.42);p.add(tube([(-13,0,3.4),(13,0,3.4)],1.4,8).xf(R,q[i]),'schraube',.42);p.add(schiene(q[i-2:i+3]+N[i-2:i+3]*3.2,N[i-2:i+3],[(-10,-1.3),(10,-1.3),(10,1.3),(-10,1.3)]),'gummi')
    for e,r0,k in((a,V3([-37,-737,797.]),-1),(b,V3([-33,-985,604.]),1)):
        w=np.linspace(rad(20),rad(290),12);o=np.stack([np.zeros(12),k*8.2*np.cos(w),8.2*np.sin(w)],1)+r0
        for x in(-6,6):p.add(tube(o+[x,0,0],1.5,7,caps='round'),'schraube',.6)
    return p
TL=V3([0,-920,486.])
def ruecklicht():
    """rundes Ruecklicht: schwarzer Boden 25 mm, verjuengtes dunkelrotes Glas mit feinen Ringen, waagerechter Rueckstrahler, zwei Schrauben. Ursprung TL, Licht nach hinten"""
    p=P();R=aim((0,-1,.0));o=TL+[0,8,4.];p.add(rev(fillet([(0,0),(52,0),(60,3.5),(61.5,8),(61.5,24.4),(60.6,25.4),(56,25.4)],[0,3,4,2,.6,.6,0],24),56).xf(R,o),'plastik');p.add(rev([(57,24.6),(62.2,25.),(62.2,27.2),(57,27.6)],56).xf(R,o),'gummi')
    pr=[(56,27.),(61.2,27.4),(61.4,29.6),(60.4,30.6)];n=9
    for i in range(n):z=33+i*7.1;r=60.2-(z-31)*.150;pr+=[(r,z-1.),(r-.35,z),(r-.35,z+.7),(r,z+1.4)] if i%3==0 else [(r,z)]
    pr+=[(50.6,97.),(49.2,99.6),(46.6,101.)];rg=[(44-i*3.,101.1+(.55 if i%2 else 0)) for i in range(14)];p.add(rev(pr+rg+[(0,101.3)],72).xf(R,o),'licht_hinten')
    B=[]                                                                             # Rueckstrahler 80 x 34 mit Pyramidenraster
    for i in range(13):
        for j in range(5):
            x,y=-34.8+i*5.8,-11.6+j*5.8;s=2.8;B.append(grid(np.stack([V3([(x-s,y-s,103.),(x+s,y-s,103.),(x+s,y+s,103.),(x-s,y+s,103.)]),V3([(x,y,104.7)]*4)],1),True,False))
    p.add(clean(join(B)).xf(R,o),'licht_hinten',.5);p.add(ext(rrect(80,34,4),100.4,103.05,.9,k=2,bot=False).xf(R,o),'licht_hinten',.3)
    for s in(1,-1):p.add(rev([(6.2,98.),(6.2,101.9),(5.2,102.7),(3.7,102.7),(3.6,101.4)],18).xf(R,o+[0,0,s*30.]),'licht_hinten');p+=bolt(4,6.8,2.2,typ='slot',washer=False).xf(aim((0,-1,0)),o+[0,-101.4,s*30.])
    return p
def lichthalter():
    """Z-Blech zwischen Haube und Ruecklicht (bleibt am Rahmen), Kabel daneben"""
    p=P();y0=float(anlegen(korpus_f,[[0.,-895.,522.]])[0][0][1]);q=fillet([(y0+14,522),(-893,522),(-893,455),(-911.4,455)],[0,5,5,0],20) if y0>-893+4 else fillet([(y0+10,522),(-900,522),(-900,455),(-911.4,455)],[0,5,5,0],20);q=np.stack([np.zeros(len(q)),q[:,0],q[:,1]],1)
    p.add(sweep(q,rrect(60,2.5,1.),up=(1,0,0)),'schwarz');p.add(ext(rrect(60,86,6),0,2.5,.9).xf(aim((0,-1,0)),V3([0,-908.9,488])),'schwarz')
    for s in(1,-1):p+=bolt(6,10,4).xf(aim((0,0,1)),V3([s*20,(y0-893)/2-2 if y0>-889 else y0-6,523.3]))
    p.add(tube(spline([V3([38,-906,498]),V3([42,-896,505]),V3([41,y0-8,506]),V3([38,y0+16,502])],16),2.5,10),'kabel');p.add(rev([(2.6,-2),(6,-2),(6.4,1),(4,3),(2.6,3)],16).xf(aim((0,-1,0)),(40.6,float(anlegen(korpus_f,[[40.,-890.,505.]])[0][0][1]),505)),'gummi');return p
KM=V3([0,-950,340.])
def kennzeichen_arm():
    p=P();p.add(ext(rrect(40,96,6),0,2.,.7,k=1).xf(aim((0,-1,.03),(0,0,1)),KM+[0,3,0]),'schwarz')
    for z in(-30,30):y=float(anlegen(korpus_f,[[0.,KM[1]+30,KM[2]+z]])[0][0][1]);p.add(tube([KM+[0,2,z],V3([0,y+6,KM[2]+z])],5,12),'schwarz');p.add(rev([(5,0),(9.5,0),(9,4),(5,5)],18).xf(aim((0,-1,0)),(0,y,KM[2]+z)),'gummi');p+=bolt(5,9,3).xf(aim((0,-1,0)),KM+[0,.4,z])
    return p
def _matte_blank(V,N):return .7*np.exp(-((V[:,1]-10)/75.)**2)
def brett_z(y):return 314.+(np.asarray(y,float)+142)/324.*4.
def bordrand(o,R,n=96):
    """umlaufendes Profil: R(k,y) -> Liste (Einzug, Hoehe) je Umrisspunkt; o = Umriss (x,y)"""
    a=resample(ccw(o),n,True);N=np.roll(a,-1,0)-np.roll(a,1,0);N=np.stack([N[:,1],-N[:,0]],1);N/=np.linalg.norm(N,axis=1,keepdims=True);r=R(a);Q=np.stack([np.concatenate([a-N*e[:,None] if np.ndim(e) else a-N*e,(np.broadcast_to(z,n))[:,None]],1) for e,z in r]);g=grid(Q,False,True);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);m=np.concatenate([a,np.zeros((n,1))],1);j=cKDTree(a).query(k.mean(1)[:,:2])[1];v=np.concatenate([N[j],np.zeros((len(j),1))],1);return g if np.sum(f*v)>0 else g.flip()
TB=[(134,180),(240,182),(238,110),(230,20),(218,-70),(207,-116),(186,-142),(152,-138),(136,-108)]
@abschnitt
def brett(s,q=0):
    """Trittbrett: Aluwanne mit rundem Randwulst und Schuerze, fein gerippte Gummimatte (Teilung 3,5 mm); rechts Durchbruch fuer das Bremspedal"""
    o=fillet(ccw(V3(TB,float)),[22,22,26,60,60,30,30,26,40],9,True);p=P();ya,yb=o[:,1].min(),o[:,1].max();leg=lambda g:Geo(g.V+np.stack([0*g.V[:,0],0*g.V[:,0],brett_z(g.V[:,1])],1),g.T,g.UV);w=np.linspace(rad(-10),rad(180),9)
    def prof(a):
        e=np.minimum(a[:,1]-ya,yb-a[:,1]);t=2.5+12.5*np.clip((e-14)/38,0,1)*np.where(a[:,0]>150,1,.35);z0=-5.
        return [(5+5*math.cos(b),z0+5*math.sin(b)) for b in w]+[(.15,z0-2.),(.3,z0-t*.6),(.3,z0-t),(1.5,z0-t),(1.6,z0-1)]
    p.add(leg(bordrand(o,prof)),'alu',dict(abrieb=.5));m=inset(o,8.6);oval=rrect(24,34,11.9,14,(156,160)) if s>0 else None;p.add(leg(ext(inset(o,1.45),-6.8,-5.8,.1,[oval] if oval is not None else [],k=1)),'alu')      # Wannenboden
    # Gummimatte
    xa,xb=m[:,0].min(),m[:,0].max();n=int((xb-xa)/3.5);x=np.concatenate([xa+3.5*i+V3([0,.6,1.4,2.1,2.9]) for i in range(n+1)]);z=np.tile([-2.2,-2.2,-1.55,-1.55,-2.2],n+1);y=np.linspace(ya+4,yb-4,5);Q=np.stack([np.repeat(x[None],5,0),np.repeat(y[:,None],len(x),1),np.repeat(z[None],5,0)],2);g=grid(Q);k=g.V[g.T];f=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);g=g if f[:,2].sum()>0 else g.flip();g=schneide(g,lambda V:s_poly(V[:,0],V[:,1],m)+.2)
    if oval is not None:g=schneide(g,lambda V:-(s_poly(V[:,0],V[:,1],oval)-2.))
    g.N=None;p.add(leg(g),'gummi',dict(abrieb=_matte_blank));p.add(leg(ext(inset(o,7.),-5.6,-2.7,.5,[oval] if oval is not None else [],k=1)),'gummi')
    if oval is not None:                                                              # Blechrand des Durchbruchs
        v=resample(oval,44,True);v=np.concatenate([v,v[:1]]);p.add(leg(tube(np.concatenate([v,np.full((45,1),-1.6)],1),1.7,8,caps=None)),'alu')
        p.add(leg(rev([(0,-14),(17.,-14)],24).xf(S=(.72,1,1),t=(156,160,0))),'schwarz')
    for x_,y_ in((156,-112),(212,150),(218,-70)) if s>0 else ((156,-112),(212,150),(150,150)):p+=linse(9,1.8,maske=.5).xf(t=(x_,y_,float(brett_z(y_))-1.5))
    # Winkel vorn innen: 12 mm hohe Stufe zur Trittleiste
    p.add(leg(ext(ccw(V3([(131.5,58),(134,58),(134,172),(131.5,172)])),-6,12,.6,k=1)),'alu');return p if s>0 else p.mir()
def bremspedal():
    """Stab kommt durch das Oval im Trittbrett und neigt sich nach hinten; oben geriffelte Raute"""
    p=P();a=V3([156,162,296.]);b=V3([160,127,386.]);q=[V3([100,60,276]),V3([146,60,276]),V3([156,96,274]),V3([156,166,276]),a,b];p.add(tube(q,[(0,7),(.7,5.6),(1,5)],14,fil=[0,16,20,18,20,0]),'schraube',.66);R=aim(unit(V3([0,-.32,.95])),(0,1,0))
    o=fillet([(-13,0),(0,-16),(13,0),(0,16)],[4,5,4,5],20,True);p.add(ext(o,-1,4.,1.1).xf(R,b),'schraube',.88)
    from shapely.geometry import Polygon,box
    pg=Polygon(inset(ccw(o),1.6))
    for i in range(-3,4):
        g=pg.intersection(box(i*3.6-.9,-20,i*3.6+.9,20))
        if g.geom_type=='Polygon' and g.area>4:p.add(ext(V3(g.exterior.coords)[:-1],3.8,5.2,.45,k=1,bot=False).xf(R,b),'schraube',.80)
    p.add(rev([(8,-20),(12,-20),(12,20),(8,20)],18).xf(AX,(104,60,276)),'schwarz');p.add(tube([V3([92,60,276]),V3([92,40,262]),V3([92,-150,262]),V3([98,-560,232])],3,8,fil=16),'stahl');return p
WS=V3([0,*(S.SW+EN[1:])])                                                          # Kick-/Schaltwelle
XK=-27.
def kickstarter():
    """Rohr 14 mit weitem Bogen (r 45), Klemmauge mit Schraube, Gummi mit neun Ringrillen; Verlauf nach dem Foto von links"""
    p=P();a=V3([-140,-74,352.]);q=[a+[-2,0,8],V3([-146,-60,414.]),V3([-152,-232,438.]),V3([-200,-234,433.])];p.add(tube(q,[(0,7.6),(.15,7),(1,6.6)],18,fil=[0,45,20,0],step=7),'chrom',dict(abrieb=.5));e=unit(q[-1]-q[-2])
    p.add(sdf_geo(lambda x,y,z:smin(smax(np.sqrt((y-a[1])**2+(z-a[2]+5)**2)-15.5,np.abs(x-a[0]+1)-10,3),s_cap(x,y,z,a+[-2,0,4],a+[-2.5,3,30],10,8.6),5),a-[14,18,24],a+[12,20,34],1.9,tris=900),'chrom');p+=bolt(7,11,5).xf(aim((0,1,.1)),a+[-2,14,-3]);p+=bolt(7,11,5,typ='mutter').xf(aim((0,-1,-.1)),a+[-2,-15,-6])
    p.add(tube([V3([WS[0]-80,WS[1],WS[2]]),V3([-131,WS[1],WS[2]])],9,18),'stahl',dict(oel=.6));n=9;L=65.;pr=[(6.8,0),(12.4,0),(13,1.2)]
    for i in range(n):t=(L-9)/n;z=3.5+i*t;pr+=[(13,z),(13,z+t*.55),(10.8,z+t*.66),(10.8,z+t*.92)]
    p.add(rev(pr+[(13,L-5),(13,L-1.8),(11.4,L),(0,L+.4)],26).xf(aim(e),q[-1]-e*4),'gummi',dict(abrieb=.4));return p
def schalthebel():
    """Schaltwippe aus Flachstahl 19 x 8, verchromt: vorn umgeschlagener Tritt, hinten Tritt mit Riffelgummi, Klemmschraube"""
    p=P();x=-152.;w=V3([x,WS[1],WS[2]]);b=V3([x-8,-156,324.]);q=[V3([x-6,60,389.]),V3([x-4,-10,362.]),V3([x-2,-46,340.]),V3([x-1,-74,336.]),V3([x-2,-104,340.]),V3([x-4,-126,330.]),b+[4,0,0]];p.add(sweep(spline(q,28),rrect(19,8,2.9,16),up=(1,0,0)),'chrom',dict(abrieb=.5))
    p.add(lathe([(0,-10),(15.5,-10),(15.5,9),(0,9)],30,1.8).xf(aim((-1,0,0)),w+[2,0,-3]),'chrom');p+=bolt(6,10,5).xf(aim((0,.2,1)),w+[0,3,11]);p.add(tube([V3([-96,WS[1],WS[2]]),w+[2,0,-3]],7.5,16),'stahl',dict(oel=.6))
    R=aim(unit(V3([-.10,-.36,.93])),(1,0,0));c=V3([x-14,77,396.]);p.add(ext(fillet([(-14,-17),(12,-17),(12,17),(-14,17)],[3,3,9,9],20,True),-3,3,1.8).xf(np.stack([V3([1,0,0]),unit(V3([0,.93,.36])),unit(V3([0,-.36,.93]))],1),c),'chrom',dict(abrieb=.6));p.add(tube([c+[-13,-13,-7],c+[-13,14,4]],3.4,10,caps='round'),'chrom')
    T=np.stack([V3([0,-1.,0]),V3([1.,0,0]),V3([0,0,1.])],1);p.add(ext(rrect(40,18,5),-4,0,1.6).xf(T,b+[-6,-4,2]),'chrom');p.add(ext(rrect(38,17,5),-.5,4.,1.4).xf(T,b+[-6,-4,2]),'gummi')
    for i in range(7):p.add(ext(rrect(2.6,14,1.1),3.6,5.4,.6,k=1,bot=False).xf(T,b+[-6,-4+(i-3)*4.8,2]),'gummi')
    return p
def staender():
    """Hauptstaender aus Aluguss in H-Form: Beine mit I-Profil (26 x 14, 4 mm tiefe Rinnen), S-foermig geschwungen, Quersteg, nach aussen gebogene Fuesse"""
    O=V3([0,-112,196.]);W=spline([O+[36,2,-4],V3([42,-106,160]),V3([58,-92,112]),V3([72,-88,66]),V3([82,-74,26]),V3([92,-58,8.])],40);T=np.gradient(W,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True);kd=cKDTree(W);S=np.linspace(0,1,40)
    def f(x,y,z):
        x,y,z=np.broadcast_arrays(x,y,z);X=np.abs(x);q=np.stack([X.ravel(),y.ravel(),z.ravel()],1);d0,i=kd.query(q);v=q-W[i];t=T[i];lg=np.sum(v*t,1);u=np.cross(t,np.broadcast_to(V3([1.,0,0]),t.shape));u/=np.linalg.norm(u,axis=1,keepdims=True);w_=np.cross(u,t);a=np.sum(v*u,1);b=np.sum(v*w_,1);s=S[i];br=np.interp(s,[0,.12,.8,1],[14,13,12,10.5]);di=np.interp(s,[0,1],[7.8,6.6])
        l=smax(np.abs(a)-br,np.abs(b)-di,3);tr=4.*np.clip(1-(np.abs(a)/(br-4.6))**6,0,1)*sstep(.10,.18,s)*(1-sstep(.80,.88,s))*(np.abs(b)>2.);l=l+tr*.9
        l=np.where(((i==0)|(i==39))&(np.abs(lg)>1),np.maximum(l,np.abs(lg)-2),l).reshape(X.shape)
        d=l;d=smin(d,s_cyl(x,y,z,O+[-46,0,0],O+[46,0,0],14,2.5),9);c=W[15];st=smax(smax(np.abs(z-c[2])-15,np.abs((y-c[1]))-5.5,3),X-c[0],1);st=st+3.2*np.clip(1-(np.abs(z-c[2])/10.5)**6,0,1)*(np.abs(y-c[1])>2);d=smin(d,st,7)
        e=W[-1];fu=s_cap(X,y*1.,z,e+[-4,-10,-1],e+[13,14,-1.5],9.5,8.5);fu=smax(fu,2.-z,4);return smin(d,fu,8)
    p=P();g=sdf_geo(f,(-122,-140,-4),(122,-30,214),2.3,tris=4200);p.add(ziehen(g,f,2),'motor',dict(oel=_staender_rinne));p.add(tube([(-52,-112,196),(52,-112,196)],6,14),'schraube',.7)
    for s in(1,-1):p+=bolt(10,16,6,typ='mutter' if s>0 else 'hex').xf(aim((s,0,0)),(s*48,-112,196))
    return p
def _staender_rinne(V,N):return -.8*np.clip(1-np.abs(N[:,1]),0,1)*(np.abs(N[:,0])>.7)-.15
def leitung():
    """graue Leitung und Bremszug im Spalt zwischen Kotfluegel und Beinschild links, mit Kabelbinder"""
    p=P();a=spline([V3([-78,340,640]),V3([-96,322,575]),V3([-108,288,490]),V3([-110,252,410]),V3([-106,212,330]),V3([-90,176,300])],36);p.add(tube(a,3.2,10,caps=None),'zinkguss');p.add(tube(a+[4.,5.,.5],2.8,9,caps=None),'kabel');i=int(np.argmin(np.abs(a[:,2]-450)));p.add(rev([(5.2,-2),(7.2,-2),(7.2,2),(5.2,2)],18).xf(aim(unit(a[i+1]-a[i-1])),a[i]+[2.,2.5,0],(.8,1,1)),'dekorw');return p
class Abgas_KR(AP.Abgas):
    """Serienkruemmer ohne Chrom: matt braungraues Stahlrohr mit Rost, schwarze Bandschelle am Topf"""
    def kruemmer(s,art='stock'):
        if art!='stock':return super().kruemmer(art)
        k=s.k;L=k.l;r=s.kr;w=k.weg;fl=lambda V:.5+.5*np.sin(V[:,0]*.13+V[:,2]*.19)*np.sin(V[:,1]*.11-V[:,2]*.07+1.3);p=P();p.add(AP.rohr(k,[(0,r),(L*.3,r),(L*.6,r),(L,r)],30,7),'heiss',dict(b=lambda V:.30+.16*fl(V),oel=lambda V,N:.62+.25*fl(V)));p+=s._bund(r,'heiss',9,dict(b=.42,oel=.8));p.add(AP.naht(k,L-22,r+.2,.55),'heiss',.4);p+=AP.schelle(k,14,r+4.,16,'schraube',70).re(schraube='schraube');return p
# ================================================================ Sitzbank
BO=fillet([(-71,796),(-69,826),(-90,847),(-141,861),(-200,856),(-270,845),(-335,836),(-430,831),(-540,830),(-610,834),(-660,840),(-700,845),(-729,842),(-727,800),(-712,752),(-694,730),(-640,732),(-560,738.5),(-420,739.5),(-300,739.5),(-210,741),(-160,754),(-103,768),(-82,778)],[9,16,26,60,120,150,200,200,200,150,90,60,9,60,24,30,120,200,200,120,70,90,30,14],10,True)
_bw=glatt([-740,-722,-680,-600,-470,-430,-350,-250,-170,-125,-92,-70],[93,98,107,114.5,117,117,113.5,105,94.5,85,72,57])
_ry=lambda z:np.interp(z,[715,745,790,845],[-424,-430,-441,-452])                    # Riemen laeuft seitlich schraeg nach vorn
def bank_roh(x,y,z):
    X=np.abs(x);h=.0040*X*X;yy=y-h*sstep(-520,-700,y)+.0030*X*X*sstep(-190,-90,y);d=s_poly(yy,z+X*X*.00085*sstep(790,850,z),BO);W=_bw(yy);return smax(d,(X-W+np.maximum(z-775,0)*.05+np.maximum(775-z,0)*.13)*.98,17+7*sstep(770,840,z)+26*sstep(-165,-95,y)+22*(1-sstep(-735,-670,y)))      # Heck und Nase auch von oben rund
def bank_f(x,y,z,extra=0):
    """Sitzbank mit Riemenmulde und leichten Falten im Bezug"""
    X=np.abs(x);f=bank_roh(x,y,z);v=y-_ry(z);s=np.sign(x)*.7;a=np.abs(v);w=np.exp(-((a-15)/20)**2)*(a>8)*(.7*np.sin(z*.40+X*.28+s)+.4*np.sin(z*.78-X*.45+2*s))*sstep(738,765,z)
    n=sstep(-250,-160,y)*(1-sstep(-100,-80,y));w=w+n*.55*np.sin(y*.21-z*.31+X*.05+1.3*s)*sstep(744,770,z)*(1-sstep(815,842,z));h=1-sstep(-712,-655,y);w=w+h*.55*np.sin(z*.27+y*.21+s)*sstep(735,755,z)*(1-sstep(815,840,z))
    w=w+.5*np.sin(y*.031+x*.045+.6)*np.sin(z*.05-y*.017+1.1);return f+w+3.*np.exp(-(v/12.5)**4)
def _bank_falten(V,N):
    """wo der Bezug Falten wirft: beiderseits des Riemens, an der Nase, am Heck (V in Fahrzeugkoordinaten)"""
    return np.clip(np.exp(-((np.abs(V[:,1]-_ry(V[:,2]-K[2]))-14)/16)**2)*.8+sstep(-180,-120,V[:,1])*.22+(1-sstep(-712,-670,V[:,1]))*.25,0,1)
def _bank_blank(V,N):return .55*sstep(.5,.95,N[:,2])*np.exp(-((V[:,1]+330)/150)**2)*np.exp(-(V[:,0]/75.)**2)
def bank_naht(seite,oben,p,feld,ab=6.2):
    """doppelte Steppnaht: seite = Weg [(y,z)] rechts von unten nach oben, oben = (y,z) des Querstuecks"""
    a=spline(seite,30);r=np.concatenate([np.stack([_bw(a[:,0])*1.02,a[:,0],a[:,1]],1),np.stack([np.linspace(_bw(oben[0])*.93,0,16),np.full(16,oben[0]),np.full(16,oben[1])],1)]);q=np.concatenate([r,r[-2::-1]*[-1,1,1]]);q=weich(q,10,3.);q,_=anlegen(feld,q,8);q=weich(q,5,3.);q,n=anlegen(feld,q,5);p.add(tube(q-n*.35,1.15,6,caps=None),'sitz')
    d=np.gradient(q,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True);b=np.cross(d,n);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))])
    for e in(-3.4,3.4):
        c,_=anlegen(feld,q+b*e,3);T=[];V=[]
        for s0 in np.arange(4,L[-1]-6,ab):
            s_=s0+np.array([0.,.55,3.55,4.1]);h_=np.array([-.35,.42,.42,-.35]);g=np.stack([np.interp(s_,L,c[:,k]) for k in range(3)],1);m=np.stack([np.interp(s_,L,n[:,k]) for k in range(3)],1);w=np.stack([np.interp(s_,L,b[:,k]) for k in range(3)],1)
            f=grid(np.stack([g+w*x+m*(h_+z)[:,None] for x,z in((-.55,-.3),(0,.12),(.55,-.3))],1));f=f if np.sum(np.cross(f.V[f.T][:,1]-f.V[f.T][:,0],f.V[f.T][:,2]-f.V[f.T][:,0])@m[1])>0 else f.flip();p.add(f,'gummi_flex')      # Garnstich: flach aufliegendes, leicht gewoelbtes Stueck
@abschnitt
def bank(kind='stock',q=0):
    p=P()
    if kind=='hoecker':
        yb=-560;SO=fillet([(-104,800),(-112,824),(-140,842),(-230,836),(-360,824),(-470,824),(-530,836),(-548,850),(-556,780),(-552,738),(-461,738),(-350,744),(-233,752),(-166,765),(-116,784)],[14,18,26,60,90,60,20,8,8,8,60,90,90,60,18],10,True)
        def fn(x,y,z):
            X=np.abs(x);q=np.abs(((y+240)/31.)%1-.5)*2;return smax(s_poly(y+X*0,z+X*X*.0009*sstep(780,840,z),SO),(X-_bw(y)+np.maximum(775-z,0)*.16)*.98,10+20*sstep(770,830,z))+sstep(800,822,z)*3.2*np.where((y<-226)&(y>-520)&(X<74),q**5,0)
        p.add(sdf_geo(fn,(-124,-566,728),(124,-98,858),2.8,tris=11000),'sitz');HH=fillet([(-534,738),(-538,862),(-560,892),(-600,896),(-680,868),(-742,812),(-752,780),(-738,752),(-700,738)],[3,20,22,50,80,30,14,20,20],10,True)
        fh=lambda x,y,z:smax(s_poly(y+np.abs(x)*0,z+x*x*.0012*sstep(780,880,z),HH),(np.abs(x)-ytab(y,[-760,-730,-680,-600,-530],[56,78,100,113,116])+np.clip((z-775)/110,0,1)**2*12)*.97,28-16*(1-sstep(745,790,z)));p.add(sdf_geo(fh,(-124,-762,730),(124,-526,904),3.0,tris=6500),'lack');p.add(sdf_geo(lambda x,y,z:smax(smax(np.abs(y+532)-9,np.abs(z-846)-32,7),np.abs(x)-84,14),(-92,-548,806),(92,-516,886),3,tris=900),'sitz');return p
    st=kind=='stock';fn=bank_f if st else (lambda x,y,z:bank_f(x,y,z)+sstep(808,836,z)*4.2*np.where((y<-170)&(y>-700),(np.abs(((y+170)/34.)%1-.5)*2)**5,0))
    g=sdf_geo(fn,(-128,-752,712),(128,-56,876),2.8,tris=9500 if st else 15000);p.add(ziehen(g,fn,3),'sitz',dict(oel=_bank_falten,abrieb=_bank_blank))
    bank_naht([(-640,735),(-664,754),(-690,783),(-711,814),(-720,836)],(-718,847),p,fn);bank_naht([(-236,743),(-192,764),(-142,793),(-104,818),(-82,838)],(-86,849),p,fn)
    # Halteriemen: 22 breit, verdickte Raender, liegt in seiner Mulde; Klemmen unten
    w=np.linspace(rad(-24),rad(204),90);z0=770.;c=np.stack([118*np.cos(w),0*w,z0+75*np.sin(w)],1);c[:,1]=_ry(c[:,2])
    for _ in range(3):c,n=anlegen(fn,c,8);c[:,1]=_ry(c[:,2])
    c=c[c[:,2]>737];c=weich(c,6,8.);c,n=anlegen(fn,c,4);p.add(schiene(c,n,[(-11,-1.2),(11,-1.2),(11,2.8),(10,3.9),(8.2,3.9),(7.2,2.7),(-7.2,2.7),(-8.2,3.9),(-10,3.9),(-11,2.8)]),'gummi')
    for e in(0,-1):R=aim(n[e],(0,0,1));p.add(ext(rrect(26,14,2),-1,4.8,.7).xf(R,c[e]+[0,0,5]),'schraube',.45)
    if st:                                                                          # Aufdruck auf der Heckseite, folgt dem Bezug; steht ueber dem Griffbuegel, damit Riemen und Buegel kein Zeichen verdecken
        g=schrift_simson(14.5,0,.35);V=g.V;x=V[:,0];zz=V[:,1]+814;lo=np.full(len(V),-770.);hi=np.full(len(V),-690.)
        for _ in range(24):m=(lo+hi)/2;i=fn(x,m,zz)<0;hi=np.where(i,m,hi);lo=np.where(i,lo,m)
        g=Geo(np.stack([x,(lo+hi)/2-.4-V[:,2],zz],1),g.T,g.UV);k=g.V[g.T]-g.V.mean(0);p.add(g if np.sum(np.einsum('ij,ij->i',np.cross(k[:,0],k[:,1]),k[:,2]))>0 else g.flip(),'dekorw')
    p.add(ext(fillet([(-70,-200),(-84,-330),(-84,-640),(-74,-690),(74,-690),(84,-640),(84,-330),(70,-200)],[20,30,30,20,20,30,30,20],20,True),741,746,1,k=1),'schwarz')
    for x in(-70,70):
        for y in(-260,-600):p.add(lathe([(0,-1),(9,-1),(8.4,8),(0,8)],18,1).xf(t=(x,y,732)),'gummi')
    return p
# ================================================================ Auspuff: Auslass vorn, unter dem Motor nach rechts, Topf rechts tief
d_=lambda L:[V3(q)+K for q in L];PORT=S.PORT+DE;PF=S.PF
HDR=[PORT-PF*6,PORT+PF*16]+d_([(6,206,332),(20,208,290),(46,196,246),(76,162,214),(98,104,195),(107,30,190)]);FL=HDR[-1]
def halter(art,b,x,r):
    p=P();q=b.p(x)
    if art=='_spule':
        e=V3([92,-232,252]);p.add(tube([V3([60,-206,262]),e+[0,12,0]],7,10),'schwarz');p.add(tube([e+[0,12,0],e+[0,-52,4]],15,18,bev=2),'schwarz');return p,e+[0,-54,4],V3([0,-1,.05])
    s=1 if q[0]>0 else -1;o=V3([s*92,q[1]+14,292.]);p.add(tube([q+[0,0,r+2],q+[-s*6,4,r+16],o],[(0,5.5),(1,6.5)],10,fil=16),'schwarz');p.add(tube([o,o+[-s*26,0,4]],6.5,10),'schwarz');p+=onx(bolt(8,13,6),o+[s*5,0,0],s);return p
_l=lambda q:V3(q)*[-1,1,1];_st=d_([(116,-90,199),(124,-294,214),(127,-594,226),(128,-866,237)])
WEGE={'stock':[FL]+_st,'doppel':[FL]+_st,'_links':[(-126,-104,166),(-126,-190,176)]+[_l(q) for q in _st[1:]],'_bruecke':[(110,0,172),(104,-60,170),(80,-92,166),(0,-100,163),(-84,-104,163),(-112,-98,164),(-126,-106,166)],
'sport':[FL]+d_([(116,-110,199),(128,-330,216),(134,-620,250),(136,-850,288)]),'resonanz':[FL]+d_([(118,-110,198),(131,-300,212),(134,-470,226),(134,-640,240),(134,-900,266)]),'titan':[FL]+d_([(118,-110,199),(132,-300,214),(137,-470,228),(138,-640,246),(138,-905,288)]),
'kurz':[FL]+d_([(113,-60,192),(124,-150,192),(134,-300,200),(140,-420,212)]),'flammen':[FL]+d_([(116,-100,197),(128,-280,208),(138,-450,226),(150,-620,262)])}
ABGAS=Abgas_KR(HDR,AP.raus(WEGE,{'':11,'stock':(13,-1),'leer':(13,-1),'sport':(11,-4),'resonanz':(15,-9),'reso2':(13,-8),'titan':(13,-8),'gp':(24,-13),'gp130':(24,-13)}),halter,PORT)
# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    B=Bau(only,tausch);k=lambda f:(lambda:f().xf(t=K));nd=lambda n,e,f=None,o=(0,0,0),R=None:B.node(n,e,k(f) if f else None,V3(o,float)+K,R);ca=V3([0,-68,144.])
    B.bloecke('frame',{'haube':lambda:(haube()+lichthalter()).xf(t=K),'tunnel':k(tunnel),'schild':k(schild),'lampe':k(lampengehaeuse),'blende':k(abdeckung),'rahmen':lambda:(rahmen()+leitung()).xf(t=K),'motor':lambda:engine_case().xf(t=EN+K)})
    for v in('stock','19','21','28'):B.tausch.setdefault('vergaser__'+v,lambda v=v:(manifold()+carb(v).xf(rotm((0,1,0),122),ca)).xf(t=EN+K))
    B.tausch.setdefault('luftfilter__sport',lambda:cone_filter().xf(S=.86).xf(rotm((1,0,0),4),(ca[0],ca[1]-32,ca[2]-10)).xf(t=EN+K).re())
    for v,b in(('90',.92),('125',.84),('130',.80)):B.tausch.setdefault('zylinder__'+v,lambda v=v,b=b:cylinder_eng(v,(b,1,1)).xf(t=EN+K))          # die Rahmenrohre stehen 60 mm neben der Mitte
    B.motor(EN+K)
    nd('luftfilter__stock','frame',lambda:P((tube([EN+ca+[0,-34,0],EN+ca+[4,-110,2],EN+ca+[8,-210,14]],[(0,19),(.2,22),(1,24)],22,fil=60),'gummi',None),(sdf_geo(lambda x,y,z:s_box(x,y,z,(8,-262,482),(46,52,40),12),(-44,-320,436),(60,-206,528),4,tris=500),'plastik',None)))
    B.abgas(B.tausch.get('abgas') or ABGAS);B.benutzt.add('abgas')
    for v in('stock','hoecker','lang'):nd('sitzbank__'+v,'frame',lambda v=v:bank(v))
    nd('extra__nitro','frame',lambda:nitro().xf(aim((-1,0,0),(0,-.5,1)),(150,-850,722))+P(*[(tube([(x,-846,712),(x*.72,-838,668)],7,12),'schwarz',None) for x in(-70,70)]))
    nd('extra__rakete','frame',lambda:rocket().xf(aim((0,.2,.98),(0,1,0)),(0,-972,714),.9)+P(*[(tube([(x*.5,-964,730),(x,-930,632),(x,-900,592)],6.5,12,fil=20),'schwarz',None) for x in(-52,52)]))
    nd('unterlicht__led','frame',lambda:ledstrip([(196,150,284),(192,0,272),(178,-118,272)]).both())
    B.federbeine(FO+K,FU+K)
    nd('gepaeck__stock','frame',gepaeck,(0,-810,672));nd('ruecklicht__stock','frame',ruecklicht,TL);nd('kennzeichen__stock__arm','frame',kennzeichen_arm,KM);nd('scheinwerfer__stock','frame',lambda:scheinwerfer('stock'),LC);nd('scheinwerfer__led','frame',lambda:scheinwerfer('led'),LC)
    nd('tacho__stock','frame',lambda:speedo_pod().xf(S=(SPS,SPS,SPS)).xf(aim(SPN,SPU),SPC),SPC)
    for q,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+q,'frame',lambda s=s:brett(s),(s*185,20,300));nd('blinker__stock__v'+q,'steer',lambda s=s:blinker_(s),(GIS+GOS*BLE)*[-s,1,1],FR)
    # ---- Lenkung: Kotfluegel und Schwingentraeger drehen mit, Lampe und Schild stehen fest
    ST=achse(880);nd('steer',None,None,ST,FR);nd('kotfluegel__stock__v','steer',kotfluegel,ST,FR);DO=V3([62,421,552.]);DU=AF+V3([61,-92,24.])
    for v in('stock','sport'):nd(f'gabel__{v}__o','steer',lambda v=v:traeger(PV,achse(870),RAKE,DO-[14,0,0]).re(**({'schwarz':'chrom'} if v=='sport' else {})),ST,FR)
    bars={v:lenker(v) for v in('stock','enduro','stummel')} if tausch is None or 'lenker' not in B.tausch else B.tausch['lenker'];B.benutzt.add('lenker')
    for v,q in bars.items():nd('lenker__'+v,'steer',lambda q=q:q[0],ST,FR)
    for v,q in bars.items():                                                    # Lenkerendenblinker wandern mit dem Lenker (bike_visual._lenker_setzen)
        for c,z in(('l',-1),('r',1)):m=V3([-z,1,1]);B.N.append(Node('anb_blinker_v'+c+('' if v=='stock' else '__'+v),'steer',(q[1]+q[2]*BLE)*m+K,aim(q[2]*m,(0,1,0))@aim(GOS*m,(0,1,0)).T@FR))
    B.haende({v:(q[1]+K,q[2],q[3],q[4]+K) for v,q in bars.items()},'steer',FR,griff='schwalbe');sp=bars['stock'][1]+bars['stock'][3]@V3([-2,20,-20.])+[0,0,14]
    nd('spiegel__stock','steer',lambda:spiegel_rund().xf(t=sp),sp,FR);nd('spiegel__sport','steer',lambda:mirror_sport().xf(t=sp),sp,FR);nd('spiegel__sport__r','steer',lambda:mirror_sport().mir().xf(t=sp*[-1,1,1]),sp*[-1,1,1],FR)
    B.node('fork_lower','steer',None,AF,FR);e=unit(AF-PV-K);RS=np.stack([V3([1,0,0]),e,np.cross([1,0,0],e)],1);B.node('swing_f','steer',None,PV+K,RS)
    for v in('stock','sport'):B.node(f'gabel__{v}__u','swing_f',lambda v=v:schwinge_vorn(PV+K,AF,v=='sport'),PV+K,RS)
    federbeine_vorn(B,DO+K,AF-e*92+np.cross([1,0,0],e)*30+[61,0,0])
    # ---- Raeder, Bremsen, Schwinge
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),30),AF+[33,0,0]);bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0]);kn=EN+K
    B.node('swingarm',None,lambda:schwinge_hinten(PIV+K,AR,FU+K,(V3([46,kn[1]-186,kn[2]+29]),V3([46,kn[1]-198,kn[2]-31]))),PIV+K)
    zug=lambda:P((tube(spline([PV+K+[41,-26,30],PV+K+[42,10,38],PV+K+[43,62,30],AF+[43,-196,22],AF+[45,-142,2],AF+[47.5,-108,-22]],40),3.2,10,caps=None),'kabel',None));grau=lambda p:p.re(grauguss='motor')
    for v in('stock','renn'):B.node(f'bremsen__{v}__v','swing_f',lambda v=v:grau(bv(brake_plate(v,'innen' if v=='stock' else 'stock')))+zug(),AF,RS);B.node(f'bremsen__{v}__h','swingarm',lambda v=v:grau(bh(brake_plate(v))),AR)
    B.node('bremsen__scheibe__v','swing_f',lambda:onx(caliper(),(36,0,0)).xf(FR,AF)+zug(),AF,RS);B.node('bremsen__scheibe__h','swingarm',lambda:bh(brake_plate('renn')),AR)
    B.node('wheel_f','swing_f',lambda:grau(onx(hub(),AF)),AF);B.rad('v','wheel_f',AF,scheibe=True);B.node('wheel_r','swingarm',lambda:grau(onx(hub(),AR)),AR);B.rad('h','wheel_r',AR)
    # ---- Bedienteile
    nd('kickstarter','frame',kickstarter,WS);nd('gear_lever','frame',schalthebel,WS);nd('brake_pedal','frame',bremspedal,(0,60,276));B.node('kickstand','frame',staender,V3([0,-112,196]))
    # ---- Marker (docs/ARCHITEKTUR.md, ERWEITERUNG 1)
    m={'ik_seat':('frame',(0,-320,856)),'ik_pass_seat':('frame',(0,-590,826)),'fx_rakete':('frame',(0,-979,684),(0,-.2,-.98),(0,1,0)),'light_head':('frame',LMA,(0,1,-.055)),'light_tail':('frame',TL+[0,-96,0],(0,-1,0)),'cam_fp':('frame',(0,-212,1486),(0,1,-.10)),
       'anb_kennzeichen':('frame',KM),'anb_kennzeichen_seite':('swingarm',AR-K+[-92,0,0]),'anb_ruecklicht':('frame',TL),'anb_gepaeck':('frame',(0,-812,690)),'anb_spoiler':('frame',(0,-800,690)),'anb_extra':('frame',(0,-960,640)),'anb_deko':('frame',(0,-990,612)),
       'anb_bug':('frame',(0,150,215)),'anb_buegel':('frame',(0,80,330)),'anb_verkleidung':('steer',(0,262,952)),'anb_verkleidung_rahmen':('frame',(0,300,870)),'anb_tacho':('frame',SPC),'anb_sponsor':('frame',(0,-420,560))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*182,24,309)),'ik_pass_foot_'+q:('frame',(s*174,-455,308)),'ik_pass_hand_'+q:('frame',(s*66,-722,822)),'anb_raste_'+q:('frame',(s*128,-6,296)),'anb_blinker_h'+q:('frame',(s*66,-880,560),(0,-1,0))})
    B.marken({n:(w[0],V3(w[1],float)+K,*w[2:]) for n,w in m.items()})
    for n,e_ in(('speedo','frame'),('speedo_nadel','speedo')):nd(n,e_,(lambda:needle().xf(S=(SPS,SPS,SPS)).xf(np.stack([np.cross(SPU,SPN),SPU,SPN],1),SPC)) if n!='speedo' else None,SPC,dirR(SPU,SPN))
    # Was hinter Haube, Tunnel und Raedern sitzt, wird sparsam gerechnet; Bleche bleiben fein
    return duenner(B.fertig(),{'frame':[(.62,{'motor'}),(.72,{'gummi','schwarz'})],'vergaser__':(.4,{'motor','schwarz'}),'daempfer__stock__f':(.35,None),'daempfer__sport__f':(.4,None),'daempfer__stock':(.6,None),'swingarm':(.45,{'gummi','kasten','schwarz'}),'gabel__stock':(.7,{'schwarz'})})
if __name__=='__main__':hauptprogramm('schwalbe',build,{'schild':dict(cam=(-.75,-1.5,1.35),look=(0,.12,.62),lens=48),'vl':dict(cam=(-1.2,1.9,1.0),look=(-.05,.35,.6),lens=60),'hinten':dict(cam=(.35,-3.2,1.0),look=(0,-.4,.5),lens=80),'front':dict(cam=(-.5,3.4,.95),look=(0,.3,.58),lens=70),'seite':dict(cam=(6.5,0,.75),look=(0,-.05,.55),lens=105)})
