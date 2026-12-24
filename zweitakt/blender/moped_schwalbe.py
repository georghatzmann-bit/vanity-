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
_zt=glatt([-520,-300,-157,-80,-24,17,50,83,116,150,200,260],[512,514,514,509,515,532,552,581,614,650,706,775]);_wt=glatt([-520,-157,0,100,170,260],[112,123,128,134,140,146])
def tunnel_f(x,y,z):
    X=np.abs(x);w=_wt(y);zt=_zt(y);h=152.;Z=np.maximum(z-(zt-h),0)/h;q=np.sqrt((X/w)**2+Z**2+1e-9);return (q-1)*(w+(h-w)*Z*Z/(q*q))
HO=fillet([(-184,60),(-184,700),(-190,732),(-420,736),(-560,735),(-640,729),(-1040,690),(-1040,60)],[0,60,20,300,300,400,0,0],10,True)      # Stirnwand und Oberkante von der Seite; der Ruecken kommt aus RUE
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
RIP=[((-352,532),(-722,513),13,8),((-368,461),(-756,443),13,8)]
def haube_f(x,y,z,praeg=True):
    X=np.abs(x);y,z=np.broadcast_arrays(y,z);b=s_poly(y,z,HO);d=RUE(y,z);W=139-10*sstep(560,745,z)-5*np.clip((540-z)/240,0,1.4)**2
    e=np.exp(-np.maximum(d,-90)/125);q=X/W;g=e-1+q*q;f=g/np.sqrt((2*q/W)**2+(e/125)**2+.0036**2)                                  # bugfoermiger, geschlossener Heckquerschnitt
    v=sstep(-340,-190,y);r=15+29*sstep(20,240,d)+70*v*(1-sstep(560,740,z)*.55);f=rmax(f,b,r);f=smin(f,smax(tunnel_f(x,y,z),-430-y,50),64)      # Tunnel endet unter der Haube
    if praeg:
        s=sstep(45,75,X);f=f-6.5*sstep(0,15,-s_poly(y,z,PAN))*s-sum(sicke(y,z,*q,8) for q in RIP)*s
    return f
def ueber(V):return s_poly(V[:,1],V[:,2],RAND)
@abschnitt
def haube(q=0):
    p=blech(haube_f,(-160,-960,240),(160,-140,760),[ueber,lambda V:V[:,1]+157],h=3.3,tris=21000,innen=3000,rand=3.0,uv2=uv_seite,linien=[(lambda V,t=t:s_poly(V[:,1],V[:,2],PAN)+t) for t in(0,3.8,7.5,11.2,15)]+sum([sickenlinien(*q) for q in RIP],[]),wo=lambda V:V[:,1]<-160,halb=False)
    for s in(1,-1):                                                             # Schraube an der Naht, Fuehrungshaken
        x=float(S.surf_x(haube_f,-176,349,60,200)[0]);p+=onx(bolt(8,14,5),(s*x,-176,349),s)
    x=float(S.surf_x(haube_f,-478,712,60,200)[0]);p.add(rev(fillet([(17,-3),(17,2.5),(14,3.5),(9.5,1.5),(9.5,-6),(0,-6)],.8,40),30).xf(aim((-1,0,.12)),(-x,-478,712)),'gummi');p.add(lathe([(0,-6),(8.5,-6),(8.5,2),(7,3.2),(0,3.2)],24,.8).xf(aim((-1,0,.12)),(-x,-478,712)),'chrom');return p   # Bankschloss links
YV=glatt([290,363,427,505,547,581,614,634,652],[152,155,160,163,164,162,158,153,147]) # Vorderkante des Tunnels ueber z
@abschnitt
def tunnel(q=0):
    f=lambda x,y,z:tunnel_f(x,y,z);p=blech(tunnel_f,(-160,-162,290),(160,178,690),[lambda V:-157-V[:,1],lambda V:V[:,1]-YV(V[:,2]),lambda V:(314+(V[:,1]+157)*.045)-V[:,2]],h=4.2,tris=8000,innen=2400,rand=0,uv2=uv_seite)
    g=[q for q,m,_ in p.it if m=='lack'][0]
    vorn=lambda V:V[:,1]>YV(V[:,2])-1.5;hint=lambda V:V[:,1]<-155.5;p+=rollrand(g,3.0,wo=lambda V:vorn(V)&(V[:,2]>318),mat='gummi');p+=rollrand(g,2.0,wo=lambda V:hint(V)&(V[:,2]>312),mat='gummi');p+=rollrand(g,2.2,wo=lambda V:~vorn(V)&~hint(V))
    for s in(1,-1):                                                             # Trittleiste mit Langloch
        def leiste(gg):
            V=gg.V.copy();y=V[:,0];z=V[:,1]+331+(y+157)*.045;x=_wt(y);return Geo(np.stack([s*(x+V[:,2]),y,z],1),gg.T if s<0 else gg.T[:,::-1],gg.UV)
        o=fillet([(-153,-17),(143,-17),(147,17),(-153,17)],[3,3,3,3],20,True);o=resample(np.concatenate([o,o[:1]]),150)[:-1];l=rrect(92,12,5.8,12,(72,2));a=ext(o,.4,2.6,.5,[l],k=1);a.V=a.V;p.add(leiste(a),'alu')
        for h in(-14,12):p.add(leiste(sweep(np.stack([np.linspace(-150,142,40),np.full(40,h),np.full(40,2.6)],1),circle(1.5,8),up=(0,0,1))),'alu')
        for y in(-128,-20,128):p+=onx(bolt(5,9,2.2,typ='slot'),(s*(float(_wt(y))+2.6),y,331+(y+157)*.045),s)
    zt=float(_zt(-24));p.add(lathe([(17,-4),(17,3),(12,6),(9,8),(9,14),(0,14)],28,1.5).xf(t=(0,-24,zt)),'gummi');p.add(ext(fillet([(-17,-6),(17,-6),(17,6),(-17,6)],5,20,True),12,24,2).xf(rotm((0,0,1),25),(0,-24,zt)),'plastik')      # Benzinhahn
    x=float(S.surf_x(tunnel_f,-86,313,60,200)[0]);p.add(rev(fillet([(37,-3),(37,2),(33,4),(20,3),(20,-8)],[1,2,3,2,0],20),36).xf(aim((-1,0,0)),(-x,-86,316)),'gummi');return p      # Gummitopf der Kick-/Schaltwelle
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
SCH=Beinschild(EB)
def _unter_tunnel(V):
    """neg = bleibt: alles ausserhalb der Tunneloeffnung"""
    return -1.5-tunnel_f(V[:,0],np.full(len(V),152.),V[:,2])
@abschnitt
def schild(q=0):
    p=SCH.blech([_unter_tunnel],rand=2.8,uv2=uv_seite)
    # Praegung des Deckels rechts, Schrauben
    t=fillet([(1.55,664),(2.9,664),(3.05,800),(1.7,800)],0,20,True);o=rrect(1.45,140,.45,15,(2.35,730));o=np.stack([o[:,0],o[:,1]],1);o=V3([(2.35+math.copysign(min(abs(a),1)**.45,a)*.72,730+math.copysign(min(abs(b),1)**.62,b)*70) for a,b in circle(1,72)])
    c=V3([[*SCH.fein(np.array([a]),np.array([b]))[0,0],b] for a,b in o])-[0,1.2,0];p.add(tube(np.concatenate([c,c[:1]]),1.9,7,caps=None),'lack')
    for z,tt in((700,8.4),(560,8.45)):
        for s in(1,-1):
            xy=SCH.fein(np.array([s*tt]),np.array([z]))[0,0];p+=bolt(5,10,2.6,typ='slot').xf(aim((s*.55,.83,0)),(xy[0],xy[1]+.5,z))
    # Schriftzug: Schreibschrift, steigt nach hinten an (links) bzw. nach vorn (rechts)
    g=text_geo('Schwalbe',FB,26,1.8,-.9,.35,seg=3);g=Geo(np.stack([g.V[:,0]+g.V[:,1]*.30,g.V[:,1],g.V[:,2]],1),g.T,g.UV);w=np.ptp(g.V[:,0]);k_=82/w;g=Geo(g.V*[k_,k_,1]-[k_*(g.V[:,0].min()+g.V[:,0].max())/2,0,0],g.T,g.UV);b=ext(fillet([(-34,-12.6),(41,-12.6),(38,-9.6),(-37,-9.6)],1,20,True),0,1.8,.3,k=1)
    for s in(1,-1):
        for G in(g,b):p+=SCH.auf(G,(s*224,744),V3([-.62,.36]),V3([.06*-s,.95]),'chrom',.2)
    return p
# ================================================================ Lampengehaeuse (fest am Schild)
_yf=glatt([540,600,650,700,745,800,920],[372,396,412,419,415,413,417]);_wf=glatt([540,600,650,700,750,800,920],[40,50,60,71,79,81,81])
_xs=glatt([540,581,640,700,760,800,845,881,905],[176,180,186,191,192,190,183,160,140]);_zn=np.array([540,581,610,640,670,700,730,760,790,820,845,868]);_ys=glatt([*_zn,881,899,915],[*(SCH.y(_xs(_zn),_zn)+3.8+2.6*sstep(800,868,_zn)),*(np.array([249,236,222])+6)])     # Naht liegt auf dem Beinschild auf
_zt2=glatt([200,235,288,368,440,470],[884,889,899,908,909,909])
def lampe_f(x,y,z):
    X=np.abs(x);yf=_yf(z);wf=_wf(z);xs=_xs(z);ys=_ys(z);u=np.clip((yf-14-y)/(yf-14-ys),0,1.5);W=wf+(xs-wf)*u**2.6;r=(36+24*np.clip((760-z)/140,0,1));a=rmax(X-W,(y-yf)*.98,r);return rmax(a,(z-_zt2(y))*.99,26+36*np.clip((430-y)/170,0,1)**1.2)
LC=V3([0,411,833.]);LN=unit((0,1,-.055))
_lip=glatt([0,50,90,130,172,200],[668,640,618,597,581,574])
@abschnitt
def lampengehaeuse(q=0):
    p=blech(lampe_f,(-215,215,540),(215,470,925),[lambda V:_lip(np.abs(V[:,0]))-V[:,2],lambda V:_ys(V[:,2])-V[:,1],lambda V:np.where(V[:,1]>400,76-np.linalg.norm(np.cross(V-LC,LN),axis=1),-1.)],h=3.6,tris=11000,innen=2200,rand=0,uv2=uv_seite);g=[a for a,m,_ in p.it if m=='lack'][0]
    na=lambda V:V[:,1]<_ys(V[:,2])+4;p+=rollrand(g,3.,wo=na,mat='gummi');p+=rollrand(g,2.6,wo=lambda V:~na(V)&(V[:,2]<700))
    zh=711.;y=float(_yf(zh));p+=hupe_gitter().xf(aim((0,1,.02)),(0,y+1,zh))
    for s in(1,-1):
        z=838.;yy=296.;x=float(S.surf_x(lampe_f,yy,z,40,215)[0]);p+=bolt(6,12,5).xf(aim((s*.80,.55,.24)),(s*x,yy,z))
    # Zuendschloss mit verchromter Rosette
    c=V3([-37,352,float(_zt2(352))]);R=aim((0,-.06,1));p.add(lathe([(31,-22),(31,1),(29,3.4),(22,5.6),(12,6.4)],44,1).xf(R,c),'chrom');p.add(lathe([(13,5),(13,9),(11,11),(0,11)],30,1).xf(R,c),'schwarz');p.add(ext(fillet([(-5,-14),(5,-14),(6,0),(0,19),(-6,0)],[3,3,4,2,4],20,True),9,21,1.6).xf(R@rotm((0,0,1),-28),c),'schwarz');c=V3([6,372,float(_zt2(372))]);p.add(lathe([(7,-1),(7,1.4),(4,3),(0,3.4)],20,.6).xf(t=c),'blinker');return p
def scheinwerfer(kind):
    p=(lampenrahmen()+headlight(kind).xf(S=(.985,.985,.85),t=(0,0,2))).xf(aim(LN),LC);return p
SPC=V3([38,326,907.]);SPN=unit((0,-.20,.98));SPU=unit((0,.98,.20));SPS=.80
def abdeckung():
    """Blechblende ueber der Lenkkopfoeffnung mit Gummitülle"""
    p=P();n=41;m=17;Q=np.empty((n,m,3))
    for i,x in enumerate(np.linspace(-1,1,n)):
        X=abs(x);xx=x*146;yv=238-9*X**2;yh=150+76*X**2.2-6*math.cos(min(X*2.2,1)*math.pi/2)
        for j,t in enumerate(np.linspace(0,1,m)):y=yv+(yh-yv)*t;Q[i,j]=[xx,y,898-3*X*X-13*t**2.4*(1-X**3)-4*max(X-.86,0)/.14]
    g=grid(Q);k=np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0]);g=g if k[:,2].sum()>0 else g.flip();p.add(g,'schwarz');p.add(grid(Q-[0,0,2.4]) if k[:,2].sum()<0 else grid(Q-[0,0,2.4]).flip(),'schwarz');ed=np.concatenate([Q[:,0],Q[-1,1:-1],Q[::-1,-1],Q[0,::-1][1:-1]])-[0,0,1.2];p.add(tube(np.concatenate([ed,ed[:1]]),2.1,7,caps=None),'schwarz')
    for s in(1,-1):p+=bolt(5,10,2.4,typ='slot').xf(t=(s*118,222,896.4))
    a=achse(897);p.add(lathe([(18,-10),(31,-8),(33,0),(27,6),(23,10),(24,14),(20,20),(18,20)],32,1.5).xf(FR,a),'gummi');return p
# ================================================================ Kotfluegel, Lenkung
def kotfluegel():
    p=kotfluegel_vorn()
    for y,z,x in((388,583,68),(297,291,71)):
        for s in(1,-1):p+=gummilager((x-1,y,z),s,16 if z>400 else 14)
    return p
BC=V3([0,200,968.]);GI=V3([-190,99,997.]);GO=unit((-132,-62,18.))
def lenker(kind):
    """-> P, Griffanfang innen links, Richtung, Rahmen"""
    p=P()
    if kind=='stock':h=[(0,0,0),(-60,-4,4),(-118,-32,13),(-192,-101,24),(-324,-163,42)];r=[0,60,60,70,0]
    elif kind=='enduro':h=[(0,0,0),(-52,0,2),(-112,-10,62),(-184,-46,96),(-352,-104,100)];r=[0,40,46,60,0]
    else:h=[(0,0,0),(-60,16,2),(-120,22,-6),(-310,-52,-16)];r=[0,40,40,0]
    H=[BC+V3(q) for q in h];g=fillet([q*[-1,1,1] for q in H[:0:-1]]+H,r[:0:-1]+[0]+r[1:],10);p.add(tube(g,11,18),'chrom' if kind!='stummel' else 'schwarz');gi=H[-2] if kind!='stock' else GI;o=unit(H[-1]-H[-2]) if kind!='stock' else GO
    if kind=='enduro':gi=H[-1]-o*128
    if kind=='stummel':gi=H[-1]-o*128
    fw=unit((0,1,-.24 if kind!='stummel' else -.1));M,t=bar_frame(gi,o,fw);h='schwarz' if kind=='stock' else 'rot';L=lever(h,1.0)+switch_left();Rr=lever(h,1.0)+throttle_right();p+=L.xf(M,t)+Rr.xf(M,t).mir()
    # Klemmbock auf dem Steuerrohr
    a=achse(905);p.add(tube([achse(880),achse(952)],[(0,17),(1,17)],26),'schwarz');p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,BC[1],BC[2]-3),(30,17,19),5),s_cap(x,y,z,achse(940),(0,BC[1]+4,BC[2]-16),18,19),9),(-34,BC[1]-22,915),(34,BC[1]+40,BC[2]+20),2.6,tris=900),'alu' if kind!='stock' else 'schwarz')
    for s in(1,-1):
        for e in(1,-1):p+=bolt(7,11,6,typ='inbus').xf(t=(s*20,BC[1]+e*10,BC[2]+15.6))
    if kind=='stock':p+=schale()
    # Zuege: vom Griff in die Schale bzw. ins Lampengehaeuse
    mi=V3([-1,1,1.]);a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1]
    for q,w,x in((a,d,-16),(a*mi,d*mi,20)):e=V3([x,248,896]);p.add(tube(spline([q,q+w*14,q*[.62,1,1]+w*20+[0,26,4 if kind!='enduro' else -14],V3([x*2.6,250,936]),e,e+[0,-6,-26]],34),2.9,8,caps=None),'gummi')
    T=(t+M@THR_CABLE[0])*mi;w=(M@THR_CABLE[1])*mi;p.add(tube(spline([T,T+w*14,V3([T[0]*.52,238,944]),V3([34,240,900]),V3([32,232,872])],30),2.7,8,caps=None),'gummi');return p,gi,o,M,t
_by=glatt([0,60,118,192,230],[200,196,168,99,82]);_bz=glatt([0,60,118,192,230],[968,972,981,992,997]);_bu=glatt([0,40,80,120,190,230],[64,56,37,24,17,17]);_bt=glatt([0,60,120,190,230],[37,33,24,18,18])
@abschnitt
def schale(q=0):
    """Lenkerverkleidung (zweite Lackfarbe) mit Standlicht"""
    def fn(x,y,z):
        X=np.abs(x);u=y-_by(X);v=z-_bz(X);b=_bu(X);w=_bt(X)*(1-.34*np.clip(-v/np.maximum(b,30),0,1)**1.5);f=rmax(np.abs(u-3)-w,np.abs(v-(17-b)/2)-(17+b)/2,14);return rmax(f,X-190,7)
    p=P();p.add(sdf_geo(fn,(-196,60,890),(196,246,1020),3.0,tris=7000),'lack2');z=985.
    p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(0,200,988),(25,11,6),3),(-30,186,980),(30,214,998),2,tris=300),'chrom');a=sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(0,200,998),(21+(998-z)*.12,8.5,11),4),-(y-200),.6),(-28,190,986),(28,212,1012),1.8,tris=360);p.add(a,'dekorw');p.add(a.xf(t=(0,-400,0)).xf(S=(1,-1,1)).xf(t=(0,0,0)) if False else Geo(a.V*[1,-1,1]+[0,400,0],a.T[:,::-1],None,None if a.N is None else a.N[:,::-1]*[1,-1,1]),'licht_hinten')
    c=V3([0,239.6,948]);R=aim((0,.96,-.28));p.add(lathe([(0,0),(17,0),(17,2),(14.5,3.2),(13.6,2.4),(0,2.4)],40,.7).xf(R,c),'chrom')
    for q in(1,-1):p.add(ext(fillet([(q*12,-8),(q*25,-7),(q*31,0),(q*25,7),(q*12,8)],[0,3,2,3,0],20,True)[::q],0,1.8,.5,k=1).xf(R,c),'chrom');p+=P(*[(ext(rrect(9,1.1,.4,30,(q*21,e)),1.5,2.3,.2,k=1).xf(R,c),'schwarz',None) for e in(-3,0,3)])
    p.add(text_geo('S',FB,17,.7).xf(R,c+R@V3([0,0,2.3])),'dekor');return p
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
    """hochgeklappte Beifahrerraste, lehnt aussen an der Haube"""
    p=P();h=V3([s*128,-468,288]);d=unit((s*.33,.32,.89));p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(h[0]-s*3,h[1],h[2]-3),(11,12,15),3),s_cap(x,y,z,h,h+d*22,10.5,10),5),(h[0]-18,h[1]-18,h[2]-24),(h[0]+24,h[1]+28,h[2]+36),2.,tris=700),'alu');p+=footpeg(96).xf(aim(d),h+d*20);p+=bolt(8,13,5).xf(aim((0,-1,0)),h+[-s*2,-12,-2]);p.add(tube([V3([s*60,-440,292]),V3([s*96,-466,286]),h+[-s*8,0,-3]],8,12,fil=14),'schwarz');return p
FO=V3([88,-497,588.]);FU=V3([88,-546,326.])
def blinker_(s):return ochsenauge().xf(aim(GO*[-s,1,1],(0,1,0)),(GI+GO*150)*[-s,1,1])
def gepaeck():
    p=P();a=V3([54,-706,762.]);b=V3([54,-896,582.])
    for s in(1,-1):
        M=V3([s,1,1.]);p.add(tube([a*M+(b-a)*-.02,b*M+(b-a)*.02],8,16),'schwarz')
        for i in range(8):w=i/8*2*math.pi;d=unit(b-a);X=V3([1,0,0]);Y=np.cross(d,X);o=(X*math.cos(w)+Y*math.sin(w))*7.8;p.add(tube([a*M+o,b*M+o],1.2,5,caps=None),'schwarz')
        for q,y,z in((a+(b-a)*.12,-728,712),(a+(b-a)*.80,-872,556)):
            q=q*M;p.add(tube([q+[0,0,0],V3([s*50,y,z])],7,14),'gummi')
    d=unit(b-a);vh=[a-d*2,a+[0,16,22],a+[-6,22,52],a+[-30,24,58]];p.add(tube([q for q in vh]+[q*[-1,1,1] for q in vh[::-1]],7,16,fil=[0,14,16,0,0,16,14,0]),'chrom');hh=[b+d*2,b+[0,-46,-20],b+[-6,-82,20],b+[-26,-88,30]];p.add(tube(hh+[q*[-1,1,1] for q in hh[::-1]],7,16,fil=[0,22,18,0,0,18,22,0]),'chrom')
    n=np.cross(d,[1,0,0]);n=n if n[2]>0 else -n
    for t in(.12,.80):
        c=a+(b-a)*t;R=np.stack([V3([1,0,0]),n,np.cross([1,0,0],n)],1);p.add(ext(fillet([(-66,-3),(66,-3),(66,3),(-66,3)],2,20,True),-11,11,1).xf(R,V3([0,c[1],c[2]])+n*9),'chrom')
        for s in(1,-1):p+=bolt(6,10,5).xf(aim(n),V3([s*54,c[1],c[2]])+n*12)
    for x in(-24,0,24):p.add(tube([V3([x,a[1],a[2]])+(b-a)*.12+n*4,V3([x,b[1],b[2]])-(b-a)*.18+n*4],5,12),'schwarz')
    return p
TL=V3([0,-920,486.])
def ruecklicht():
    p=taillight().xf(aim((0,-1,-.02)),TL);p.add(sdf_geo(lambda x,y,z:smax(smax(np.sqrt(x*x+(z-486)**2)-42-(y+920)*.25,-y-922,1),y+862,2),(-70,-928,410),(70,-858,550),3.4,tris=700),'schwarz');return p
KM=V3([0,-950,340.])
def kennzeichen_arm():
    p=P();p.add(ext(rrect(64,86,8),0,2.4,.8,k=1).xf(aim((0,-1,.03),(0,0,1)),KM+[0,3,0]),'schwarz')
    for z in(-26,26):p.add(tube([KM+[0,2,z],KM+[0,28,z]],6,12),'schwarz');p+=bolt(5,9,3).xf(aim((0,-1,0)),KM+[0,.4,z])
    return p
TB=[(134,180),(240,182),(238,110),(230,20),(218,-70),(207,-116),(186,-142),(152,-138),(136,-108)]
@abschnitt
def brett(s,q=0):return trittbrett(TB,296,309,s)
def bremspedal():
    p=P();q=[V3([100,60,276]),V3([150,60,276]),V3([172,84,284]),V3([176,136,294]),V3([170,128,336]),V3([164,112,366])];p.add(tube(q,[(0,8),(1,6)],14,fil=[0,14,22,16,24,0]),'stahl');R=aim(unit((0,-.62,.78)),(0,1,0));p.add(ext(rrect(46,30,10),0,6,1.6).xf(R,V3([164,112,366])),'schwarz')
    for i in range(4):p.add(ext(rrect(36,3,1.2),0,2,.4,k=1).xf(R,V3([164,112,366])+R@V3([0,-9+i*6,6])),'gummi')
    p.add(rev([(8,-20),(12,-20),(12,20),(8,20)],18).xf(AX,(104,60,276)),'schwarz');p.add(tube([V3([92,60,276]),V3([92,40,262]),V3([92,-150,262]),V3([98,-560,232])],3,8,fil=16),'stahl');return p
WS=V3([0,*(S.SW+EN[1:])])                                                          # Kick-/Schaltwelle
XK=-27.
def kickstarter():return S.kickstarter(V3([0,*(S.SW+S.EN[1:])])).xf(t=WS-V3([0,*(S.SW+S.EN[1:])])+[XK,0,0])+P((tube([WS+[-92,0,0],WS+[-132,0,0]],9,18),'stahl',None))
def schalthebel():
    p=P();o=WS+[XK-104,0,0];a=o+[-30,150,72];b=o+[-26,-74,8];q=[a,o+[-20,60,34],o+[-2,8,4],o+[-8,-34,0],b]
    p.add(sweep(spline(q,46),rrect(7,17,3,20),up=(1,0,0)),'chrom');p.add(lathe([(0,-9),(15,-9),(15,9),(0,9)],28,1.5).xf(aim((-1,0,0)),o),'chrom');p+=bolt(6,10,5).xf(aim((0,1,.2)),o+[0,14,4])
    p.add(ext(rrect(34,22,8),-4,4,1.6).xf(aim((0,.35,.94),(1,0,0)),a+[-4,2,4]),'chrom');p.add(ext(rrect(30,18,7),3.6,8,1.4).xf(aim((0,.35,.94),(1,0,0)),a+[-4,2,4]),'gummi');p.add(ext(rrect(26,18,7),-3.5,3.5,1.4).xf(aim((0,-.2,.98),(1,0,0)),b+[-4,-2,2]),'chrom');return p
def staender():return S.mainstand().xf(t=(0,38,0))
# ================================================================ Sitzbank
BO=fillet([(-104,802),(-110,842),(-134,863),(-182,868),(-260,862),(-360,851),(-470,844),(-600,844),(-664,848),(-702,854),(-715,838),(-718,804),(-709,762),(-688,734),(-645,722),(-541,719),(-461,720),(-350,724),(-233,732),(-166,748),(-116,775)],[18,20,26,40,90,120,120,120,60,14,14,40,26,30,60,60,60,90,90,60,20],10,True)
_bw=glatt([-725,-680,-600,-470,-430,-350,-250,-170,-100],[88,105,114,116,116,113,104,93,74])
def bank_f(x,y,z,extra=0):
    X=np.abs(x);zz=z+X*X*.00095*sstep(790,850,z);d=s_poly(y+X*0,zz,BO);W=_bw(y);return smax(d,(X-W+np.maximum(z-775,0)*.05+np.maximum(775-z,0)*.16)*.98,14+22*sstep(780,845,z)+12*(sstep(-190,-120,y)+1.4*(1-sstep(-712,-660,y))))
@abschnitt
def bank(kind='stock',q=0):
    p=P();N=lambda c,r=1.4:p.add(tube(c,r,6,caps=None),'sitz')
    if kind=='hoecker':
        yb=-560;SO=fillet([(-104,800),(-112,824),(-140,842),(-230,836),(-360,824),(-470,824),(-530,836),(-548,850),(-556,780),(-552,738),(-461,738),(-350,744),(-233,752),(-166,765),(-116,784)],[14,18,26,60,90,60,20,8,8,8,60,90,90,60,18],10,True)
        def fn(x,y,z):
            X=np.abs(x);q=np.abs(((y+240)/31.)%1-.5)*2;return smax(s_poly(y+X*0,z+X*X*.0009*sstep(780,840,z),SO),(X-_bw(y)+np.maximum(775-z,0)*.16)*.98,10+20*sstep(770,830,z))+sstep(800,822,z)*3.2*np.where((y<-226)&(y>-520)&(X<74),q**5,0)
        p.add(sdf_geo(fn,(-124,-566,728),(124,-98,858),2.8,tris=11000),'sitz');HH=fillet([(-534,738),(-538,862),(-560,892),(-600,896),(-680,868),(-742,812),(-752,780),(-738,752),(-700,738)],[3,20,22,50,80,30,14,20,20],10,True)
        fh=lambda x,y,z:smax(s_poly(y+np.abs(x)*0,z+x*x*.0012*sstep(780,880,z),HH),(np.abs(x)-ytab(y,[-760,-730,-680,-600,-530],[56,78,100,113,116])+np.clip((z-775)/110,0,1)**2*12)*.97,28-16*(1-sstep(745,790,z)));p.add(sdf_geo(fh,(-124,-762,730),(124,-526,904),3.0,tris=6500),'lack');p.add(sdf_geo(lambda x,y,z:smax(smax(np.abs(y+532)-9,np.abs(z-846)-32,7),np.abs(x)-84,14),(-92,-548,806),(92,-516,886),3,tris=900),'sitz');return p
    fn=bank_f if kind=='stock' else (lambda x,y,z:bank_f(x,y,z)+sstep(808,846,z)*4.2*np.where((y<-170)&(y>-700),(np.abs(((y+170)/34.)%1-.5)*2)**5,0))
    p.add(sdf_geo(fn,(-128,-748,726),(128,-96,884),3.0,tris=5200 if kind=='stock' else 17000),'sitz')
    for Y in((-262,-128),(-648,-694)):N(S.seat_line(bank_f,Y,738,64,off=.25))
    c=S.seat_line(bank_f,(-452,-436),726,72,off=.3);p.add(S.band(c,25,2.8),'plastik');p.add(ext(fillet([(-96,-190),(-106,-330),(-106,-640),(-92,-706),(92,-706),(106,-640),(106,-330),(96,-190)],[20,30,30,20,20,30,30,20],20,True),716,728,2,k=1),'schwarz');return p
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
ABGAS=AP.Abgas(HDR,WEGE,halter,PORT)
# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    B=Bau(only,tausch);k=lambda f:(lambda:f().xf(t=K));nd=lambda n,e,f=None,o=(0,0,0),R=None:B.node(n,e,k(f) if f else None,V3(o,float)+K,R);ca=V3([0,-68,144.])
    B.bloecke('frame',{'haube':k(haube),'tunnel':k(tunnel),'schild':k(schild),'lampe':k(lampengehaeuse),'blende':k(abdeckung),'rahmen':k(rahmen),'motor':lambda:engine_case().xf(t=EN+K)})
    for v in('stock','19','21','28'):B.tausch.setdefault('vergaser__'+v,lambda v=v:(manifold()+carb(v).xf(rotm((0,1,0),122),ca)).xf(t=EN+K))
    B.tausch.setdefault('luftfilter__sport',lambda:cone_filter().xf(S=.86).xf(rotm((1,0,0),4),(ca[0],ca[1]-32,ca[2]-10)).xf(t=EN+K).re());B.motor(EN+K)
    nd('luftfilter__stock','frame',lambda:P((tube([EN+ca+[0,-34,0],EN+ca+[4,-110,2],EN+ca+[8,-210,14]],[(0,19),(.2,22),(1,24)],22,fil=60),'gummi',None),(sdf_geo(lambda x,y,z:s_box(x,y,z,(8,-262,482),(46,52,40),12),(-44,-320,436),(60,-206,528),4,tris=500),'plastik',None)))
    B.abgas(B.tausch.get('abgas') or ABGAS);B.benutzt.add('abgas')
    for v in('stock','hoecker','lang'):nd('sitzbank__'+v,'frame',lambda v=v:bank(v))
    nd('extra__nitro','frame',lambda:nitro().xf(aim((-1,0,0),(0,-.5,1)),(150,-850,722))+P(*[(tube([(x,-846,712),(x*.72,-838,668)],7,12),'schwarz',None) for x in(-70,70)]))
    nd('extra__rakete','frame',lambda:rocket().xf(aim((0,.2,.98),(0,1,0)),(0,-972,714),.9)+P(*[(tube([(x*.5,-964,730),(x,-930,632),(x,-900,592)],6.5,12,fil=20),'schwarz',None) for x in(-52,52)]))
    nd('unterlicht__led','frame',lambda:ledstrip([(196,150,284),(192,0,272),(178,-118,272)]).both())
    B.federbeine(FO+K,FU+K)
    nd('gepaeck__stock','frame',gepaeck,(0,-810,672));nd('ruecklicht__stock','frame',ruecklicht,TL);nd('kennzeichen__stock__arm','frame',kennzeichen_arm,KM);nd('scheinwerfer__stock','frame',lambda:scheinwerfer('stock'),LC);nd('scheinwerfer__led','frame',lambda:scheinwerfer('led'),LC)
    nd('tacho__stock','frame',lambda:speedo_pod().xf(S=(SPS,SPS,SPS)).xf(aim(SPN,SPU),SPC),SPC)
    for q,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+q,'frame',lambda s=s:brett(s),(s*185,20,300));nd('blinker__stock__v'+q,'steer',lambda s=s:blinker_(s),(GI+GO*150)*[-s,1,1],FR)
    # ---- Lenkung: Kotfluegel und Schwingentraeger drehen mit, Lampe und Schild stehen fest
    ST=achse(880);nd('steer',None,None,ST,FR);nd('kotfluegel__stock__v','steer',kotfluegel,ST,FR);DO=V3([62,421,552.]);DU=AF+V3([61,-92,24.])
    for v in('stock','sport'):nd(f'gabel__{v}__o','steer',lambda v=v:traeger(PV,achse(870),RAKE,DO-[14,0,0]).re(**({'schwarz':'chrom'} if v=='sport' else {})),ST,FR)
    bars={v:lenker(v) for v in('stock','enduro','stummel')} if tausch is None or 'lenker' not in B.tausch else B.tausch['lenker'];B.benutzt.add('lenker')
    for v,q in bars.items():nd('lenker__'+v,'steer',lambda q=q:q[0],ST,FR)
    for v,q in bars.items():                                                    # Lenkerendenblinker wandern mit dem Lenker (bike_visual._lenker_setzen)
        for c,z in(('l',-1),('r',1)):m=V3([-z,1,1]);B.N.append(Node('anb_blinker_v'+c+('' if v=='stock' else '__'+v),'steer',(q[1]+q[2]*150)*m+K,aim(q[2]*m,(0,1,0))@aim(GO*m,(0,1,0)).T@FR))
    B.haende({v:(q[1]+K,q[2],q[3],q[4]+K) for v,q in bars.items()},'steer',FR);sp=bars['stock'][1]+bars['stock'][3]@V3([14,20,-30.])
    nd('spiegel__stock','steer',lambda:mirror_round().xf(t=sp),sp,FR);nd('spiegel__sport','steer',lambda:mirror_sport().xf(t=sp),sp,FR);nd('spiegel__sport__r','steer',lambda:mirror_sport().mir().xf(t=sp*[-1,1,1]),sp*[-1,1,1],FR)
    B.node('fork_lower','steer',None,AF,FR);e=unit(AF-PV-K);RS=np.stack([V3([1,0,0]),e,np.cross([1,0,0],e)],1);B.node('swing_f','steer',None,PV+K,RS)
    for v in('stock','sport'):B.node(f'gabel__{v}__u','swing_f',lambda v=v:langschwinge(PV+K,AF,versteift=v=='sport'),PV+K,RS)
    federbeine_vorn(B,DO+K,AF-e*92+np.cross([1,0,0],e)*30+[61,0,0])
    # ---- Raeder, Bremsen, Schwinge
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),30),AF+[33,0,0]);bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0]);kn=EN+K
    B.node('swingarm',None,lambda:schwinge_hinten(PIV+K,AR,FU+K,(V3([46,kn[1]-186,kn[2]+29]),V3([46,kn[1]-198,kn[2]-31]))),PIV+K)
    zug=lambda:P((tube(spline([PV+K+[40,20,-34],PV+K+[52,70,-52],AF+[58,-128,-62],AF+[60,-70,-70],AF+[56,-30,-58]],34),3.2,8,caps=None),'gummi',None))
    for v in('stock','renn'):B.node(f'bremsen__{v}__v','swing_f',lambda v=v:bv(brake_plate(v))+zug(),AF,RS);B.node(f'bremsen__{v}__h','swingarm',lambda v=v:bh(brake_plate(v)),AR)
    B.node('bremsen__scheibe__v','swing_f',lambda:onx(caliper(),(36,0,0)).xf(FR,AF)+S.caliper_brk().xf(t=AF-S.AF)+zug() if False else onx(caliper(),(36,0,0)).xf(FR,AF)+zug(),AF,RS);B.node('bremsen__scheibe__h','swingarm',lambda:bh(brake_plate('renn')),AR)
    B.node('wheel_f','swing_f',lambda:onx(hub(),AF),AF);B.rad('v','wheel_f',AF,scheibe=True);B.node('wheel_r','swingarm',lambda:onx(hub(),AR),AR);B.rad('h','wheel_r',AR)
    # ---- Bedienteile
    nd('kickstarter','frame',kickstarter,WS);nd('gear_lever','frame',schalthebel,WS);nd('brake_pedal','frame',bremspedal,(0,60,276));B.node('kickstand','frame',staender,V3([0,-112,196]))
    # ---- Marker (docs/ARCHITEKTUR.md, ERWEITERUNG 1)
    m={'ik_seat':('frame',(0,-320,856)),'ik_pass_seat':('frame',(0,-590,826)),'fx_rakete':('frame',(0,-979,684),(0,-.2,-.98),(0,1,0)),'light_head':('frame',LC+[0,16,0],(0,1,-.055)),'light_tail':('frame',TL+[0,-96,0],(0,-1,0)),'cam_fp':('frame',(0,-212,1486),(0,1,-.10)),
       'anb_kennzeichen':('frame',KM),'anb_kennzeichen_seite':('swingarm',AR-K+[-92,0,0]),'anb_ruecklicht':('frame',TL),'anb_gepaeck':('frame',(0,-812,690)),'anb_spoiler':('frame',(0,-800,690)),'anb_extra':('frame',(0,-960,640)),'anb_deko':('frame',(0,-990,612)),
       'anb_bug':('frame',(0,150,215)),'anb_buegel':('frame',(0,80,330)),'anb_verkleidung':('steer',(0,262,952)),'anb_verkleidung_rahmen':('frame',(0,300,870)),'anb_tacho':('frame',SPC),'anb_sponsor':('frame',(0,-420,560))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*182,24,309)),'ik_pass_foot_'+q:('frame',(s*174,-455,308)),'ik_pass_hand_'+q:('frame',(s*66,-722,822)),'anb_raste_'+q:('frame',(s*128,-6,296)),'anb_blinker_h'+q:('frame',(s*66,-880,560),(0,-1,0))})
    B.marken({n:(w[0],V3(w[1],float)+K,*w[2:]) for n,w in m.items()})
    for n,e_ in(('speedo','frame'),('speedo_nadel','speedo')):nd(n,e_,(lambda:needle().xf(S=(SPS,SPS,SPS)).xf(np.stack([np.cross(SPU,SPN),SPU,SPN],1),SPC)) if n!='speedo' else None,SPC,dirR(SPU,SPN))
    return B.fertig()
if __name__=='__main__':hauptprogramm('schwalbe',build,{'schild':dict(cam=(-.75,-1.5,1.35),look=(0,.12,.62),lens=48),'vl':dict(cam=(-1.2,1.9,1.0),look=(-.05,.35,.6),lens=60),'hinten':dict(cam=(.35,-3.2,1.0),look=(0,-.4,.5),lens=80),'front':dict(cam=(-.5,3.4,.95),look=(0,.3,.58),lens=70),'seite':dict(cam=(6.5,0,.75),look=(0,-.05,.55),lens=105)})
