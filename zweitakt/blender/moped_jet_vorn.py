#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech, vordere Hälfte: Frontschild mit V-Falz, weiße Seitenschalen, Scheinwerfer unter Klarglas, Schnabel mit zwei Lufteinlässen, Blinker mit Riffeln,
Lenkerverkleidung mit Backen, Cockpit, Knieschild, Mittelbuckel. Maße mm, Fahrzeugkoordinaten (x rechts, y vorn, z oben). Gebaut wird die rechte Seite, links ist gespiegelt.
Alle Schalen sind Höhenflächen (moped_jet_haut.Form) durch gemessene Punkte, zugeschnitten auf gemessene Kanten: keine Facetten, echte Spalte."""
import functools
from moped_jet_haut import *
from moped_jet_rad import ST,FR,FU,FF
from moped_bau import dirR
SW='lack2'                                                                        # Schwarz glänzend
# ================================================================ gemessene Kanten (rechts)
GRENZE=[(164,299,954),(150,350,932),(128,415,902),(114,470,878),(98,522,846),(81,565,814),(57,612,771),(34,654,724),(15,688,685)]
LAMPE_H=[(170,452,888),(170,480,864),(168,507,839),(167,533,815),(166,555,789),(165,569,763),(164,573,736)]
LAMPE_U=[(164,573,736),(155,588,732),(140,602,726),(120,623,719),(100,638,711),(80,652,704),(60,665,697),(40,674,691),(25,681,687),(15,688,685)]
MASKE=[(170,452,888),(140,458,885),(114,470,878)]
INNEN=[(164,299,954),(166,340,920),(169,380,886),(177,420,850),(186,452,816),(190,465,791),(188,455,771),(182,424,752),(181,379,731),(189,320,710),(202,262,688),(213,205,665),(220,171,641),(225,146,614),(227,132,590)]
STIEG=[(227,132,590),(226,162,532),(222,200,455),(219,229,392),(214,239,357),(207,228,325),(202,205,307),(200,170,302),(205,110,311),(209,40,327),(208,-30,345),(203,-100,364),(194,-170,382),(184,-224,396)]
HINTEN=[(184,-224,396),(184,-206,353),(173,-221,300),(161,-229,262),(150,-235,238)]
UNTEN=[(150,-235,238),(149,-185,232),(148,-124,230),(143,-60,227),(130,10,223),(112,80,216),(86,160,208),(62,250,203),(45,346,208)]
VORN=[(45,346,208),(64,342,238),(84,338,273),(108,338,304),(130,344,336),(153,361,381),(167,384,421),(178,410,455),(183,434,486)]
BLI_H=[(183,434,486),(196,416,495),(205,401,507)];BLI_E=[(171,439,485)]+BLI_H
RAND=[(108,338,304),(121,330,333),(132,338,356),(145,357,381),(154,374,404),(159,387,426),(162,402,447),(163,416,468),(170,437,485)]   # innere Kante des weißen Umschlags, aus drei Fotos gerechnet
BLI_A=[(205,401,507),(197,424,526),(188,460,556),(177,505,585),(160,552,610),(137,597,621)]
BLI_I=[(137,597,621),(152,570,600),(162,536,569),(170,494,532),(174,462,506),(171,439,485)]
OEFF=[(137,597,621),(120,623,633),(95,646,647),(67,665,660),(40,678,670),(14,687,677)]
MITTE_S=[(0,367,1040),(0,408,1014),(0,445,984),(0,482,949),(0,514,915),(0,545,879),(0,577,841),(0,609,801),(0,647,748),(0,691,682)]
FALZ=[(110,268,1012),(109,300,996),(106,375,952),(96,432,919),(80,494,881),(54,562,834),(31,607,803),(13,630,788),(0,636,784)]
OBEN_S=[(0,371,1041),(30,362,1037),(62,334,1029),(88,300,1016),(116,274,1004),(150,254,991),(160,259,985),(168,280,966),(164,299,954)]
def zug(*L,schritt=11.):
    """Umriss aus Teilkurven (Enden fallen zusammen)"""
    o=[]
    for l in L:c=bogen(l,schritt);o+=list(c[:-1])
    return np.array(o)
def m(L):return [(-x,y,z) for x,y,z in L]
# ================================================================ Frontschild
WS=(0,.741,.671);OS=(0,530,860.)
def _falz(q):
    """eine feine Kante: das innere V liegt etwas höher; oben fast glatt, nur unten an der Spitze deutlich"""
    q=np.asarray(q,float);d=rein(_FU(),q);H=np.interp(q[:,1],[-80,-40,20,90,170],[8.5,7.,4.2,3.,2.2]);return H*np.clip(d/3.2,0,1)
@functools.lru_cache(None)
def _FU():
    M_=np.stack([V3([1.,0,0])*-1 if 0 else V3([1,0,0]),np.cross(unit(WS),[1,0,0]),unit(WS)]);W=unit(WS);U=unit(np.cross((0,0,1),W));V=np.cross(W,U);q=bogen([(110,240,1027)]+FALZ[1:],8.)[:-1];q=np.concatenate([q,[(0,636,784)],(q*[-1,1,1])[::-1]]);return ((q-V3(OS))@np.stack([U,V,W]).T)[:,:2]
@functools.lru_cache(None)
def F_schild():
    W=unit(WS);inn=[p for p in MITTE_S if p[2]>800]
    P_=[tuple(p) for p in bogen(GRENZE,28.)]+[tuple(p) for p in bogen(OBEN_S[5:],20.)]
    r=[p for p in MITTE_S]+[p for p in OBEN_S[1:5]]+[(x,y-10*.741*0,z) for x,y,z in FALZ[2:-1]]
    return Form(OS,WS,P_,60.,_falz,sym=True,weich=r,lam=1500.)
def schild():
    F=F_schild();o=zug(OBEN_S,GRENZE);o=np.concatenate([o,[GRENZE[-1]],[(0,692,682)],(np.concatenate([o,[GRENZE[-1]]])*[-1,1,1])[::-1]]);L=_FU();po=Polygon(F.uv(o)).buffer(0)
    li=[np.array(Polygon(L).buffer(w).simplify(.12).exterior.coords) for w in(0.,-3.2)]
    from moped_jet_loewe import loewe                                              # silberner Löwe oben auf dem Schild, eigene Zeichnung
    a,b=(107,92),(141,208);j,k=(91.5,87),(107,139)
    return loewe(F)+tafel(F,po,15.,mat=SW,fuge=1.4,rand=.9,linien=li,scharf=True,flansch=9.,tief=6.5,guete=12,fest=True)+fugenband(F,bogen(GRENZE,12.),11.,9.5).both()+ctech(F,a,b,15.5,.5,'dekorw',SW,1.45,-.1)+schrift(F,'Jet',j,k,8.,.5,FK,'dekorw',.95,du=5.)+schrift(F,'Jet',j,k,8.,.5,FK,SW,-.25,.8,du=5.)
def ctech(F,a,b,h,s,aussen,innen,dick,duenn,du=5.):
    """das Wort C Tech: großes C, dann die kleineren Buchstaben, außen Rand, innen Füllung"""
    a,b=np.asarray(a,float),np.asarray(b,float);p=P();e=(b-a)/np.linalg.norm(b-a);n=np.array([-e[1],e[0]]);n*=np.sign(n[1])
    for w,u,v,k in(('C',0.,.26,1.22),('Tech',.31,1.,.94)):
        q=a+(b-a)*u-n*(h*.12 if w=='C' else 0);r=a+(b-a)*v-n*(h*.12 if w=='C' else 0)
        p+=schrift(F,w,q,r,h*k,s,FK,aussen,dick,.35 if dick<2 else 1.1,du=du)+schrift(F,w,q,r,h*k,s,FK,innen,duenn,.8 if dick<2 else 1.5,du=du)
    return p
# ================================================================ weiße Seitenschale
# Falze und Aufkleber sind in den entzerrten Nutzerfotos abgelesen: Millimeter (u nach vorn, v nach oben) auf der Ebene durch OW mit der Normalen WW
WW=(.88,.46,.06);OW=(200,250,560.)
Q_BOGEN=[(32,-26),(36,-14),(40,-4),(50,6),(66,18),(80,28),(100,42),(120,53),(140,60),(170,71),(210,82),(250,88.5)]      # Kante der vorderen Schale (Stufe)
Q_OBEN=[(-120,66),(-85,81),(-60,88),(0,92),(50,93),(100,95),(150,95),(200,93),(250,89)]                                  # weiche obere Falzlinie der Mulde
Q_GRAT=[(-150,40),(-115,33),(-95,33),(-70,17),(-50,6),(-20,-8),(20,-21),(60,-36),(100,-50),(125,-58),(150,-66)]           # Grat von der hinteren Ecke zum Blinker
Q_TAL=[(-150,44),(-115,37),(-95,37),(-60,24),(-20,16),(20,13),(50,12),(58,13)]                                           # tiefste Linie der Mulde
Q_KNIE=[(110,164),(150,159),(200,152),(245,135),(275,108),(300,80),(322,58),(340,44)]                                     # Schulter unter dem Scheinwerfer
Q_SCHULTER=[(100,166),(130,165),(180,168),(250,164),(320,150),(400,130),(470,113)]
Q_SCHW=[(-430,-184),(-397,-195),(-350,-205),(-300,-225),(-250,-247),(-200,-280),(-168,-297)]                              # scharfe Kante im Schweller bis zum Loch
Q_LIPPE=[(-440,-302),(-395,-299),(-300,-285),(-200,-276),(-168,-284)]
Q_LOCH=[(-170,-296),(-155,-287),(-138,-283),(-115,-294),(-125,-307),(-145,-311),(-160,-305)]
Q_FUGE=[(-84,-44),(-30,-72),(30,-98),(70,-116),(136,-140)]
@functools.lru_cache(None)
def _LW():
    W=unit(WW);U=unit(np.cross((0,0,1),W));V=np.cross(W,U);f=lambda L,s=6.:((bogen(L,s)-V3(OW))@np.stack([U,V,W]).T)[:,:2];z=lambda L,s=9.,e=():bogen([(u,v,0) for u,v in L],s,e)[:,:2]
    B=z(Q_BOGEN,8.);tal=np.concatenate([z(Q_TAL,12.),B[B[:,0]>62]])
    return dict(bogen=B,oben=z(Q_OBEN,14.),grat=z(Q_GRAT,12.),tal=tal,knie=z(Q_KNIE,11.),schulter=z(Q_SCHULTER,14.),schw=z(Q_SCHW,12.),lippe=z(Q_LIPPE,16.),fuge=z([(-96,-39)]+Q_FUGE[1:-1]+[(150,-146)],14.),innen=f(INNEN),stieg=f(STIEG[:-1],10.),vorn=f(VORN[:-1]))
def _laenge(L):return np.linalg.norm(np.diff(L,axis=0),axis=1).sum()
def _rampe(x,w,r=3.):
    """1 an der Linie, fällt gerade auf 0 in der Entfernung w; r = Rundung am Fuß"""
    x=np.abs(x);y=np.clip(1-x/w,0,1);k=r/w;return np.where(y<2*k,y*y/(4*k),y-k)/(1-k)
def _weiss(q):
    """Relief: Mulde hinter dem Bogen (die vordere Schale steht als Stufe davor), Grat von der hinteren Ecke, Schulter unter dem Scheinwerfer, Falz und Lippe am Schweller; Kanten nach innen umgelegt"""
    D=_LW();q=np.asarray(q,float);dB,_=abst(D['bogen'],q);dV,_=abst(D['tal'],q);dA=-abst(D['oben'],q)[0];dC,sC=abst(D['grat'],q)
    u=q[:,0];T=np.interp(u,[-150,-100,-40,20,60,120,170,210,238,250],[2.2,2.8,4.6,7.6,9.4,10.,9.4,7.2,3.,0.])
    t=np.where(dV>=0,np.clip(dA,0,None)/(np.clip(dA,0,None)+np.abs(dV)+1e-6),np.clip(dC,0,None)/(np.clip(dC,0,None)+np.abs(dV)+1e-6));t=np.where(dV>=0,t*np.clip(t*3.,0,1)**.5,t)
    h=-T*t*np.clip(dB/1.5,0,1)
    g=np.interp(u,[-125,-90,60,150],[1.,2.6,2.6,1.2]);h=h+g*np.where(dC>0,_rampe(dC,30.)*(dB<=0),_rampe(dC,46.,5.))+g*(dC>0)*(dB>0)*(1-np.clip(dC/12.,0,1))
    dK,sK=abst(D['knie'],q);dS,_=abst(D['schulter'],q);H=np.interp(sK/_laenge(D['knie']),[0,.18,.42,.7,1],[0,3.4,7.8,7.8,5.]);oben=dK>0
    r=np.clip(-dS,0,None);h=h+H*np.where(oben,np.where(dS<0,r/(r+np.abs(dK)+1e-6),0.),_rampe(dK,64.,9.))
    # Schweller: oben zieht die Fläche nach innen, unter der Kante steht die untere Platte wieder vor; ganz unten eine Lippe nach außen
    dE,sE=abst(D['schw'],q);m=np.clip((-120-u)/40.,0,1)*(q[:,1]<-60);tE=np.interp(sE/_laenge(D['schw']),[0,.15,.6,1.],[1.2,2.,5.5,10.])
    # unter der scharfen Kante läuft die Platte nach unten immer weiter nach innen, die Lippe unten steht wieder vor
    dT=np.abs(abst(D['stieg'],q)[0]);G=np.interp(sE/_laenge(D['schw']),[0,.2,.5,.85,1.],[3.,8.,12.,12.,9.])
    h=h+m*np.where(dE>=0,G*np.clip(dT-3,0,None)/(np.clip(dT-3,0,None)+np.abs(dE)+1e-6),G-1.4*np.clip(-dE/1.3,0,1)-(G/45.+np.interp(u,[-420,-330,-170],[.06,.14,.20]))*np.minimum(-dE,62.))
    dL,_=abst(D['lippe'],q);h=h+m*np.where(dL<0,np.interp(u,[-400,-200],[.62,.45])*np.minimum(-dL,16.),0.)
    dF,sF=abst(D['fuge'],q);lF=_laenge(D['fuge']);h=h-1.7*(dF<=0)*np.clip(-dF/1.2,0,1)*np.clip(1+dF/34.,0,1)**1.5*np.clip(np.minimum(sF,lF-sF)/16.,0,1)          # untere Platte liegt an der Fuge etwas tiefer
    for n in('innen','stieg','vorn'):d=np.abs(abst(D[n],q)[0]);h=h-6.*np.clip(1-d/13.,0,1)**2
    return h
STUETZ=[(226,208,472),(182,365,430),(222,172,520),(214,167,639),(217,249,611),(207,385,490),(199,538,656),(190,556,718),(219,250,430),(166,100,262),(178,30,268),(180,-40,276),(178,-130,300),(120,265,262)]
BOGENP=[(205,480,652),(214,416,627),(218,350,588),(219,300,545)]
@functools.lru_cache(None)
def F_weiss():
    k=[LAMPE_U,LAMPE_H,MASKE,GRENZE[:4],INNEN,STIEG,HINTEN,UNTEN,VORN,BLI_A,OEFF];P_=[tuple(p) for l in k for p in bogen(l,30.)];return Form(OW,WW,P_,60.,_weiss,weich=STUETZ+BOGENP,lam=6000.)
def weiss_umriss():return zug(LAMPE_U[::-1],LAMPE_H[::-1],MASKE,GRENZE[:4][::-1],INNEN,STIEG,HINTEN,UNTEN,VORN,BLI_H,BLI_A,OEFF,schritt=14.)
def umschlag():
    """weißer Rand, der am Grill nach innen umgelegt ist; dahinter dunkel"""
    F=F_weiss();n=24;a=gleich(VORN[3:],n);b=gleich(RAND,n);q=F.uv(a);nn=nn_(q);nn=nn*np.sign(np.sum(nn*(F.uv([(214,330,480)])-q),1))[:,None];W=F.M[2];f=np.clip(np.linspace(0,1,n)*5,0,1)[:,None]
    r0=F.xyz(q+nn*2.4)-W*1.;r1=F.xyz(q+nn*.6)-W*1.6;d=b-a;v=V3([.35,.94,0]);R=[r0,r1]+[a+d*s-W*2.2*(1-s)+v*(3.2*math.sin(math.pi*s)*f) for s in(.2,.45,.7,.9)]+[b,b+V3([1.2,-2.2,0])]
    p=gitter(R,(-.5,.85,0),'lack');return p+gitter([R[-1],R[-1]+V3([3,-14,0])],(-1,0,0),'plastik')+gitter([R[-1],R[-1]+V3([3,-14,0])],(1,0,0),'plastik')
def folie(F,g,mat='schwarz',d=.35,du=16.):
    """flaches Klebebild: g = shapely-Fläche in uv"""
    p=P()
    for k in([g] if g.geom_type=='Polygon' else getattr(g,'geoms',[])):
        if k.geom_type!='Polygon' or k.area<.4:continue
        a,T_=dreiecke(k.simplify(.09),du);X=F.xyz(a)+F.n(a)*d;m=a[T_];a2=(m[:,1,0]-m[:,0,0])*(m[:,2,1]-m[:,0,1])-(m[:,1,1]-m[:,0,1])*(m[:,2,0]-m[:,0,0]);T_=np.where(a2[:,None]>0,T_,T_[:,::-1]);p.add(Geo(X,T_,None,F.n(a)[T_]),mat)
    return p
def schrift(F,s_,a,b,hoehe,schraeg=0.,font=None,mat='schwarz',dick=0.,d=.35,du=18.,sperr=0.,res=2):
    """einfaches Wort zwischen den Grundlinienpunkten a und b (uv, Leserichtung), genau auf diese Länge gestreckt; hoehe = Versalhöhe, schraeg = Neigung (mm je mm Höhe)"""
    from shapely.ops import unary_union
    q,w=text_polys(s_,font or FB,hoehe/.73,sperr,res);A=np.concatenate([np.asarray(o,float) for o,h in q]);x0,x1=A[:,0].min(),A[:,0].max();a=np.asarray(a,float);e=np.asarray(b,float)-a;L=np.linalg.norm(e);e/=L;f=np.array([-e[1],e[0]]);f*=np.sign(f[1])
    def ab(k):k=np.asarray(k,float);return a+((k[:,0]-x0)/(x1-x0)*L+k[:,1]*schraeg)[:,None]*e+k[:,1:2]*f
    g=unary_union([Polygon(ab(o),[ab(k) for k in h]).buffer(0).buffer(dick,quad_segs=2) for o,h in q]);return folie(F,g,mat,d,du)
def stern(m,r,w=0.):
    a=np.radians(90+w+np.arange(10)*36);R=np.where(np.arange(10)%2==0,r,r*.42);return np.stack([m[0]+R*np.cos(a),m[1]+R*np.sin(a)],1)
def aufkleber():
    """rechte Seite; Wörter und Farbstreifen an den Stellen aus den Fotos"""
    F=F_weiss();kl=lambda L:[tuple(x) for x in F.xyz(np.array(L,float))];p=P()
    p+=strich(F,kl([(-82,82),(-60,72),(-40,61),(-20,50),(-4,43),(10,35),(30,26),(50,17),(61,12.5)]),[2.4,4.,5.,6.4,10.,8.,7.6,7.4,7.],schritt=6.)+strich(F,kl([(-8,46.5),(20,42),(40,38),(70,30.5)]),[3.4,3.4,3.,2.],schritt=9.)
    p+=strich(F,kl([(63,-49),(90,-64),(116,-79),(136,-89)]),[11.,7.6,4.2,.8],schritt=9.)
    return p
def seite():
    F=F_weiss();o=weiss_umriss();D=_LW();B=D['bogen'];nB=nn_(B);s=Polygon(bogen([(u,v,0) for u,v in Q_LOCH+Q_LOCH[:1]],3.,(0,3))[:,:2]).buffer(0)
    li=[B,B+nB*1.5,D['oben'],D['grat'],D['tal'][D['tal'][:,0]<63],D['knie'],D['schulter'],D['schw'],D['schw']-nn_(D['schw'])*1.3,D['fuge'],D['fuge']-nn_(D['fuge'])*1.2,D['lippe'],D['lippe']-nn_(D['lippe'])*16.]+[D['stieg'][3:-3]+nn_(D['stieg'])[3:-3]*w for w in(-13.,-6.5,6.5,13.)]
    p=tafel(F,Polygon(F.uv(o)).buffer(0).difference(s),18.,fuge=1.4,rand=.9,flansch=12.,linien=li,scharf=True,tief=9.,dunkel=4.,fest=True,guete=18)+umschlag()
    q=tafel(F,s.buffer(10),12.,mat='plastik',fuge=0,flansch=0,inn=False,rand=0);g_=[Geo(x.V-F.M[2]*13.,x.T,None,x.N) for x,mm,b in q.it];p+=P(*[(y,'plastik',None) for x in g_ for y in(x,x.flip())])
    for l in(LAMPE_H,LAMPE_U,MASKE):p+=fugenband(F_glas(),bogen(l,10.),6.,5.5)
    for c in((-43,-87),(102,-150)):q=np.array([c],float);x=F.xyz(q)[0];n=F.n(q)[0];p.add(rev([(7.2,-.4),(6.9,.4),(6.2,.55),(4.6,.4),(0,.36)],20).xf(aim(n,(0,0,1)),x),'kasten')
    p=(p+aufkleber()).both();r=P();l=P()
    # rechts liest sich die Zeile von hinten nach vorn, links von vorn nach hinten
    r+=schrift(F,'R',(-64,-37),(-6,-64),22.,.85,FX,dick=1.5)+schrift(F,'C',(10,-79),(68,-98),22.5,.65,FX,dick=.6)+schrift(F,'UP',(73,-97),(114,-109),11.5,.8,FX,dick=.35)
    l+=schrift(F,'R',(97,-109),(41,-89),23.5,1.05,FX,dick=1.4)+schrift(F,'C',(16,-82),(-31,-60),22.,.85,FX,dick=.6)+schrift(F,'UP',(-41,-50),(-73,-30),11.,.8,FX,dick=.35)
    e=lambda a,b,o:tuple(np.array(a,float)+(np.array(b,float)-a)*o)
    r+=schrift(F,'MAGNETI',(-10,-146),(73,-182),14.5,.12,FX)+schrift(F,'MARELLI',(-7,-164.5),(67,-196.5),13.,.12,FX)+schrift(F,'domino',(3,-213),(70,-236),15.,.12,FM)
    l+=schrift(F,'MAGNETI',(69,-179),(-9,-149),14.5,.12,FX)+schrift(F,'MARELLI',(68,-196.5),(-2,-166.5),13.,.12,FX)+schrift(F,'domino',(68,-229),(6,-203),15.,.12,FM)
    r+=schrift(F,'NGK',(-373,-232),(-308,-247),18.,.05,FB,d=.9,du=6.)+folie(F,Polygon([(-374,-238),(-305,-253.6),(-305.4,-255.2),(-374.4,-239.6)]),d=.9,du=6.)
    l+=schrift(F,'NGK',(-308,-247),(-373,-232),18.,.05,FB,d=.9,du=6.)+folie(F,Polygon([(-374,-238),(-305,-253.6),(-305.4,-255.2),(-374.4,-239.6)]),d=.9,du=6.)
    l+=schrift(F,'Stage6',(417,107),(366,116),13.5,.12,FK,du=5.)
    for x,y in((333,121),(347.6,119)):
        g=Polygon([(x,y),(x+14,y-1.6),(x+17.4,y+11),(x+3.4,y+12.6)]);l+=folie(F,g.buffer(.3).difference(g.buffer(-.8)),du=5.)+folie(F,Polygon(stern((x+8.7,y+5.4),4.6,8)),du=5.)
    l+=folie(F,Polygon([(344,115.6),(400,105.4),(400,106.8),(344,117.)]))
    return p+r+l.mir()
import os as _os
FK=_os.path.join(_os.path.dirname(_os.path.abspath(__file__)),'schriften/KaushanScript-Regular.ttf');FM='/usr/share/fonts/opentype/inter/Inter-MediumItalic.otf'
def nn_(L):d=np.gradient(L,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True);return np.stack([-d[:,1],d[:,0]],1)
# ================================================================ Scheinwerfer
WL=(.42,.72,.55);OL=(110,570,785.)
@functools.lru_cache(None)
def F_glas():
    P_=[tuple(p) for l in(LAMPE_H,LAMPE_U,MASKE,GRENZE[3:]) for p in bogen(l,30.)];return Form(OL,WL,P_,60.,weich=[(150,556,812),(130,592,778),(110,560,825),(90,615,765)])
def lampen_umriss():return zug(LAMPE_U[::-1],LAMPE_H[::-1],MASKE,GRENZE[3:])
FOLIE=[(170,452,888),(170,493,858),(168,514,843),(162,531,832),(155,541,824),(146,551,818),(132,559,813),(118,565,808),(103,580,795),(92,592,782),(78,607,768),(62,630,745),(40,667,707),(20,688,687)]
def gitter(K,n,mat,b=None,cu=False):
    """Fläche über Kurven (Liste gleich langer Punktreihen), Vorderseite nach n"""
    g=grid(np.stack([np.asarray(k,float) for k in K]),False,cu);q=g.V[g.T];w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0);return P((g if w@V3(n,float)>0 else g.flip(),mat,b))
def gleich(L,n,ecken=()):
    """Kurve mit n gleich weit entfernten Punkten"""
    c=bogen(L,3.,ecken);s=np.r_[0,np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))];w=np.linspace(0,s[-1],n);return np.stack([np.interp(w,s,c[:,i]) for i in range(3)],1)
LC=V3([117,556,773.]);LZ=unit((.12,1,.02));LC2=V3([66,591,736.]);LZ2=unit((.10,1,.05))                                       # Linse
def lampe():
    F=F_glas();o=Polygon(F.uv(lampen_umriss())).buffer(0);W=F.M[2];p=tafel(F,o,13.,mat='glas',fuge=1.4,flansch=0,inn=False,rand=0)
    f=Polygon(F.uv(np.concatenate([bogen(FOLIE,7.,(5,)),bogen(GRENZE[3:],11.)[::-1],bogen(MASKE,11.)[::-1]]))).buffer(0).intersection(o.buffer(-1.6))
    q=tafel(F,f,12.,mat='plastik',fuge=0,flansch=0,inn=False,rand=0);p+=P(*[(Geo(g.V-W*1.2,g.T,None,g.N),a,b) for g,a,b in q.it])
    # Gehäuse: ruhige helle Mulde, unten der graue Dichtstreifen
    kr=lambda c,z,r:Polygon(F.uv(c+np.stack([np.cos(np.linspace(0,2*np.pi,40,False)),np.sin(np.linspace(0,2*np.pi,40,False)),np.zeros(40)],1)@aim(z,(0,0,1)).T*r))
    inn=o.buffer(-1.6).difference(kr(LC,LZ,46.)).difference(kr(LC2,LZ2,26.6));uv,T_=dreiecke(inn,12.);d=np.array([o.exterior.distance(Point(*k)) for k in uv])-1.6;X=F.xyz(uv)-W*(2.+30*stufe_(d,40.))[:,None];t=X[T_];s=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])@W;T_=np.where(s[:,None]>0,T_,T_[:,::-1]);t=X[T_];fn=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);N=np.zeros_like(X);[np.add.at(N,T_[:,i],fn) for i in range(3)];N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9;N=N*.35+W*.65;N/=np.linalg.norm(N,axis=1,keepdims=True);p.add(Geo(X,T_,None,N[T_]),'dekor2')
    u=bogen(LAMPE_U,9.);st=Polygon(np.concatenate([F.uv(u),F.uv(u+V3([-2,0,9.])*np.sin(np.linspace(.25,1,len(u))*np.pi)[:,None]**.5)[::-1]])).buffer(0).intersection(o.buffer(-1.8));q=tafel(F,st,9.,mat='gummi',fuge=0,flansch=0,inn=False,rand=0);p+=P(*[(Geo(g.V-W*1.4,g.T,None,g.N),a,b) for g,a,b in q.it])
    # Hauptlicht: breiter silberner Ring mit kleinen Schrauben, dunkle Fase, darin eine klare, ruhige Linse vor mattem Silber
    A=aim(LZ,(0,0,1));c=LC-LZ*1.5
    p.add(rev([(48.3,-34),(48.,-4),(47.2,-2.2),(45.6,-1.6),(37.4,-1.6),(36.6,-2.4)],48).xf(A,c),'alu');p.add(rev([(36.6,-2.4),(34.2,-6.5),(33.4,-9)],44).xf(A,c),'schwarz')
    p.add(rev([(35.,-5),(33.6,-1.),(29.6,3.4),(23,7.2),(16,9.6),(8,11.),(0,11.4)],40).xf(A,c),'glas')
    p.add(rev([(33.4,-9),(30,-10.8),(25.5,-12.6),(21,-14.)],40).xf(A,c),'dekor2');p.add(rev([(21,-14.),(15,-15.2),(8,-16.),(0,-16.3)],40).xf(A,c),'licht_vorn')      # glatt durchgehend, kein Knopf in der Mitte
    for a in range(20,380,45):p.add(rev([(1.6,-1.7),(1.5,-1.1),(.9,-.7),(0,-.6)],8).xf(A@rotm((0,0,1),a),c+A@V3([41.4*math.cos(rad(a)),41.4*math.sin(rad(a)),0])),'schwarz')
    # Nebenlicht: kleine glatte Schale
    c2=LC2;A=aim(LZ2,(0,0,1));p.add(rev([(28.4,-14),(28,.2),(27.2,1.),(26.,.6),(24.6,-2.6)],34).xf(A,c2),'alu');p.add(rev([(24.6,-2.6),(21.,-8.),(15,-12.),(8,-14.),(0,-14.6)],34).xf(A,c2),'dekor2')
    return p.both()
# ================================================================ Schnabel mit Lufteinlass
LIPPE=[(14,684,673),(15,682,655),(18,680,634),(22,679,624.5),(32,678,620.5),(60,669,619.5),(80,656,619),(98,639,618),(115,621,618),(128,606,619),(135,598,622)]
def schnabel():
    """Einlass als weiße Mulde: dicke klare Lippe unten und innen, der Boden läuft glatt nach hinten oben aus"""
    ob=[(x,y-1.,z-3.) for x,y,z in OEFF][1:-1];lo=np.concatenate([bogen(LIPPE,6.),bogen([(134,599,621.5)]+ob+[(14,684,674)],9.)[1:-1]]);n=len(lo)
    d=np.roll(lo,-1,0)-np.roll(lo,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True);f=V3([0,1,0]);a=np.cross(d,f);a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-9
    if np.sum(a*(lo-lo.mean(0)))<0:a=-a
    k=V3(OEFF[::-1]);zt=np.interp(lo[:,0],k[:,0],k[:,2])-4;zu=lo[:,2]-zt;R=[];w_=np.clip(-zu/18,0,1)      # nur Unterlippe und Innenwand sind dick, oben schließt die Schale an
    for w,h in((5.6,-70),(5.8,-34),(5.6,-7),(5.2,-1.6),(4.2,-.2),(1.4,0),(.4,-.6),(0,-2.4)):R.append(lo+a*((w-5.4)*w_+.6*(w>3))[:,None]+f*h)
    for s in(.1,.24,.4,.56,.72,.86,1.):
        q=lo-a*(5.4*w_)[:,None];u=np.clip(-zu/54.,0,1);q[:,1]-=58*s;q[:,2]=np.where(zu<0,q[:,2]+(zt-3-q[:,2])*(s**2.1)*.93,q[:,2]);q[:,0]+=9*s*np.clip((42-lo[:,0])/28.,0,1);R.append(q)
    K=gitter(R,(0,0,0),'lack',None,True).it[0][0];q=K.V[K.T];m=q.mean(1);w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=K if np.sum(w*(m-lo.mean(0)),1)[:n*2].sum()>0 else K.flip()
    p=P((g,'lack',None));p.add(flach(R[-1],(0,1,0)),'lack');p.add(Geo(np.concatenate([R[1],R[0]]),_ringe(n)),'plastik');p.add(Geo(np.concatenate([R[1],R[0]]),_ringe(n)[:,::-1]),'plastik');return p.both()
def _ringe(n):
    i=np.arange(n);j=(i+1)%n;return np.concatenate([np.stack([i,j,j+n],1),np.stack([i,j+n,i+n],1)])
def decke():
    """dunkle Decke über den Einlässen, damit man von unten nicht in die Scheinwerfer sieht"""
    a=gleich([(x*1.,y-9,z+3) for x,y,z in [(0,691,679)]+OEFF[:0:-1]],19);return gitter([a,a*[1,0,1]+V3([0,1,0])*(a[:,1:2]*.55+480*.45)+V3([0,0,9.]),a*[1,0,.35]+V3([0,480,.65*700.])],(0,0,-1),'plastik').both()
def flach(r,n):
    """Deckel über eine Punktreihe, Vorderseite nach n"""
    r=np.asarray(r);c=r.mean(0);T_=np.array([(i,(i+1)%len(r),len(r)) for i in range(len(r))]);V=np.concatenate([r,[c]]);q=V[T_];w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0);return Geo(V,T_ if w@V3(n,float)>0 else T_[:,::-1])
# ================================================================ Blinker vorn
def _ebene(L):
    q=np.array(L,float);c=q.mean(0);w=np.linalg.svd(q-c)[2][2];return c,w*np.sign(w@V3([.7,.6,-.2]))
@functools.lru_cache(None)
def F_bli():
    c,w=_ebene(BLI_A+BLI_I+BLI_H);return Form(c,w,[tuple(p) for l in(BLI_A,BLI_I,BLI_E) for p in bogen(l,25.)]+[tuple(V3(a)*.5+V3(b)*.5+w*7) for a,b in((BLI_A[2],BLI_I[3]),(BLI_A[3],BLI_I[2]))],8.)
def blinker(k=1):
    """klares Glas rundum, dahinter helles Blech mit feinen weichen Riffeln quer zur Länge; die orange Birne nur ein Fleck an der hinteren Spitze"""
    F=F_bli();o=Polygon(F.uv(zug(BLI_A,BLI_I,BLI_E,schritt=8.))).buffer(0);W=F.M[2];p=tafel(F,o,11.,mat='glas',fuge=1.2,flansch=0,inn=False,rand=0)
    n=113;A=gleich(BLI_A,n);I=gleich(BLI_I[::-1],n);t=np.linspace(0,1,n);w=np.sin(np.pi*np.clip(t*.86+.12,0,1))**.6;s=np.array([.025,.27,.5,.74,.975]);ua,ui=F.uv(A),F.uv(I);rz=np.array([0.,1,0,-1])[np.arange(n)%4]*np.clip(np.minimum(t-.05,1-t)*14,0,1)
    X=np.stack([F.xyz(ua*(1-c)+ui*c)-W*(5.+4.6*(1-abs(2*c-1))**1.-.46*rz*(1-.5*abs(2*c-1)))[:,None] for c in s])
    for e_ in(X[0],):
        for v in(1,-1):p+=gitter([e_[::4],e_[::4]-W*13],V3([.7,-.6,.3])*v,'alu')
    g=grid(X);q=g.V[g.T];g=g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)@W>0 else g.flip()
    uv=F.uv(g.V[g.T].mean(1));m0=ua*.62+ui*.38;z=np.tile(np.arange(n-1),len(g.T)//(n-1));i0=int(.17*(n-1));c0=m0[i0];ax=ua[i0+6]-ua[i0-6];ax/=np.linalg.norm(ax);ay=np.array([-ax[1],ax[0]]);d=uv-c0;br=(d@ax/13.)**2+(d@ay/8.)**2;o_=(br<1)&(z%4<2)
    hl=np.isin(z%4,(0,3));p.add(Geo(g.V,g.T[~o_&hl]),'dekor2');p.add(Geo(g.V,g.T[~o_&~hl]),'alu');p.add(Geo(g.V,g.T[o_]),'blinker')
    K=I+V3([-24,-26,3.])*w[:,None];m_=I*.5+K*.5+V3([-3,6,-2.])*w[:,None];q=slice(None,None,4);p+=gitter([I[q],m_[q],K[q]],(-.6,.5,-.6),'glas')
    I2=I-W*4.6;m2=I2*.5+K*.5+V3([-1,3,-1.])*w[:,None];A2=A-W*16;rp=(V3([-.6,.5,-.6])*(.3*rz)[:,None])*w[:,None]
    for v in(1,-1):
        for i in(0,-1):e_=np.stack([A[i]-W*2,I[i]-W*2,K[i],A2[i]]);p.add(flach(e_,V3([-.3,.4,-1.])*(v if i==0 else -v)),'alu')
    for v in(1,-1):p+=gitter([X[-1][::4],I2[::4]],V3([-.6,.5,-.6])*v,'alu')
    # die zum Grill zeigende Seite: dasselbe helle Blech mit Riffeln, der orange Fleck am unteren Ende
    g=grid(np.stack([I2,m2*.5+I2*.5+rp*.7,m2+rp,m2*.5+K*.5+rp*.7,K]));q=g.V[g.T];g=g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)@V3([-.6,.5,-.6])>0 else g.flip()
    z=np.tile(np.arange(n-1),len(g.T)//(n-1));m=g.V[g.T].mean(1);c0=(m2*.6+K*.4)[int(.15*(n-1))];o_=(np.linalg.norm(m-c0,axis=1)<9.)&(z%4<2);hl=np.isin(z%4,(0,3))
    q=g.V[g.T];fn=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);fn/=np.linalg.norm(fn,axis=1,keepdims=True)+1e-9;fn=fn*.42+unit((-.35,.72,.60))*.58;fn/=np.linalg.norm(fn,axis=1,keepdims=True);NN=np.repeat(fn[:,None],3,1)      # Klarglas: Licht fällt auch von oben durch
    hl|=z%4==1
    p.add(Geo(g.V-unit((-.6,.5,-.6))*.5,g.T[:,::-1]),'alu')
    for w_,mt in((~o_&hl,'dekor2'),(~o_&~hl,'alu'),(o_,'blinker')):p.add(Geo(g.V,g.T[w_],None,NN[w_]),mt)
    q=slice(None,None,4)
    for v in(1,-1):p+=gitter([K[q],A2[q]],V3([-.3,-1,0])*v,'alu')+gitter([A2[q],A[q]-W*3.],V3([.9,0,.3])*v,'plastik')
    p=trenn(p);return p if k>0 else p.mir()
# ================================================================ Lenkerverkleidung
HK=(113,250,1108)                                                                 # Knick der Haubenkante
H_SEITE=[(116,223,1113),HK,(100,296,1070),(84,322,1039)]
H_OBEN=[(0,222,1160),(38,223,1155),(81,223,1137),(116,223,1113)];H_UNTEN=[(84,322,1039),(46,343,1040),(0,351,1041)]
H_MITTE=[(0,223,1159),(0,255,1133),(0,292,1101),(0,322,1073),(0,350,1041)]
def _grat(q):s=np.clip(np.sqrt(np.asarray(q,float)[:,0]**2+1.5)/84.,0,1);return -12.5*s*(1-s)**2
@functools.lru_cache(None)
def F_haube():
    """zwei fast ebene Hälften, dazwischen ein klarer Grat von oben bis unten (in allen Fotos zu sehen)"""
    return Form((0,290,1100),(0,.68,.733),[tuple(p) for l in(H_SEITE,H_OBEN,H_UNTEN,H_MITTE) for p in bogen(l,22.)],500.,_grat,sym=True)
def haube():
    F=F_haube();o=zug(H_OBEN,H_SEITE,H_UNTEN);o=np.concatenate([o,(o[1:]*[-1,1,1])[::-1]]);return tafel(F,Polygon(F.uv(o)).buffer(0),10.,mat=SW,fuge=1.3,flansch=5.,tief=2.,linien=[np.array([(x,-110.),(x,110.)]) for x in(-3.,0.,3.)])
WB=(.263,.545,.797)
B_OBEN=[(93,336,1044),(150,316,1045),(190,294,1048),(219,268,1053),(228,242,1062),(222,210,1076),(203,193,1087),(170,196,1096),(134,216,1106),(114,240,1110),(100,296,1072),(93,336,1044)]
FENSTER=[(121,263,1093),(177,227,1086),(176,270,1065),(106,309,1066)]                # dunkles, fast bündiges Feld oben auf der Backe
@functools.lru_cache(None)
def F_backe():
    """kantiger Keil: gerade Vorderkante, oben hinten eine Fase, das Feld nur 2 mm eingelassen"""
    W=unit(WB);U=unit(np.cross((0,0,1),W));V=np.cross(W,U);O=V3([160,270,1080.]);uv=lambda L:((V3(L,float)-O)@np.stack([U,V,W]).T)[:,:2]
    r=np.array(ccw(np.array(Polygon(uv(FENSTER)).buffer(-4).buffer(4,quad_segs=4).exterior.coords)[:-1]));vk=uv(bogen(B_OBEN[:4],8.));hk=uv(bogen(B_OBEN[6:10],8.))
    def ex(q):return -2.2*stufe_(rein(r,q),1.6)-.55*np.clip(9.-np.abs(abst(vk,q)[0]),0,None)-.42*np.clip(13.-np.abs(abst(hk,q)[0]),0,None)
    return Form(O,WB,[tuple(p) for p in bogen(B_OBEN,22.,(3,6,9))],120.,ex),r,vk,hk
def backe():
    F,r,vk,hk=F_backe();o=Polygon(F.uv(np.concatenate([bogen(B_OBEN[:4],9.)[:-1],bogen(B_OBEN[3:7],7.)[:-1],bogen(B_OBEN[6:10],9.)[:-1],bogen(B_OBEN[9:],9.)[:-1]]))).buffer(0);ring=lambda w:np.array(Polygon(r).buffer(w,join_style=2).exterior.coords)
    s=lambda L,w:max((L+nn_(L)*w,L-nn_(L)*w),key=lambda K:rein(np.array(o.exterior.coords),K).sum())
    p=tafel(F,o,13.,mat=SW,fuge=1.2,rand=.9,linien=[ring(0.),ring(-1.6),s(vk,9.),s(hk,13.)],flansch=9.,inn=False,scharf=True);p.it+=[(g.flip(),'plastik',None) for g,m,b in p.it[1:]];p+=folie(F,Polygon(r).buffer(-2.2),'schwarz',.3,14.)
    for w in(1.1,):L=ring(w);p+=P(*[(g,'plastik',None) for g in(strich_uv(F,np.concatenate([L,L[:1]]),1.1,.2),)])
    # dunkler Grund im Spalt zur Haube
    n=9;f=F_haube();a=gleich(H_SEITE,n);a=f.xyz(f.uv(a));c=gleich(B_OBEN[9:][::1],n);l=lambda q:np.concatenate([[q[0]*1.35-q[1]*.35],q[1:-1],[q[-1]*1.3-q[-2]*.3]]);a,c=l(a),l(c);W=F.M[2];K=[a-W*4.6+V3([-9,-1,1.]),a*.5+c*.5-W*8.5,c-W*7.+V3([8,0,-2.6])];p+=gitter(K,W,'plastik')+gitter(K,-W,'plastik')
    return p+gehaeuse_u()
def strich_uv(F,L,b,d):
    e=np.gradient(L,axis=0);e[0]=e[-1]=L[1]-L[-2];e/=np.linalg.norm(e,axis=1,keepdims=True)+1e-9;n=np.stack([-e[:,1],e[:,0]],1);g=grid(np.stack([F.xyz(k)+F.n(k)*d for k in(L-n*b/2,L+n*b/2)]));q=g.V[g.T];return g if np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]).sum(0)@F.M[2]>0 else g.flip()
def gehaeuse_u():
    """schwarzes Gehäuse unter der Backe bis knapp über den Schild: Ringe von oben nach unten, harte Längskanten"""
    R=[[(97,326,1041),(150,311,1041),(189,290,1043),(214,266,1050),(224,241,1061),(218,211,1073),(201,196,1083),(165,199,1088),(128,212,1090),(101,272,1062)],
       [(104,320,1034),(151,307,1033),(189,287,1034),(212,265,1036),(219,241,1040),(213,212,1046),(198,196,1050),(163,196,1052),(126,205,1052),(102,262,1042)],
       [(112,306,1027),(152,297,1026),(186,281,1026),(206,263,1026),(212,240,1027),(207,212,1029),(195,195,1030),(161,192,1030),(128,199,1030),(110,250,1028)],
       [(126,284,1016),(153,282,1015),(181,270,1014),(199,256,1013),(204,236,1012),(200,212,1012),(189,197,1012),(160,194,1012),(133,200,1012),(121,245,1014)],
       [(143,238,1000),(156,240,999),(174,239,998),(187,234,997),(192,225,997),(190,212,997),(182,201,997),(160,198,997),(145,203,997),(140,222,998)]]
    p=P()
    for a,b in zip(R[:-1],R[1:]):
        a,b=V3(a),V3(b);n=len(a);m=np.concatenate([a,b]).mean(0)
        for i in range(n):
            j=(i+1)%n;q=np.stack([a[i],a[j],b[j],b[i]]);T_=np.array([(0,1,2),(0,2,3)]);f=np.cross(q[1]-q[0],q[2]-q[0])+np.cross(q[2]-q[0],q[3]-q[0]);p.add(Geo(q,T_ if f@(q.mean(0)-m)>0 else T_[:,::-1]),SW if a[0][2]>1027 else 'plastik')
    p.add(flach(R[-1],(0,0,-1)),'plastik');return p
# ================================================================ Cockpit (Fahrerseite)
SPC=V3([0,205,1098.]);SPN=unit((0,-math.sin(rad(35)),math.cos(rad(35))));SPU=unit((0,math.cos(rad(35)),math.sin(rad(35))));SPR=np.stack([V3([1.,0,0]),SPU,SPN],1)
def boden():
    """Unterseite der Lenkerverkleidung"""
    n=21;a=gleich([(0,149,1044),(60,150,1044),(118,157,1046),(156,170,1050),(188,186,1058),(203,195,1068)],n);b=gleich([(0,347,1039),(46,340,1039),(84,317,1039),(143,316,1037),(184,296,1038),(213,262,1044)],n);k=np.sin(np.linspace(0,1,7)[1:-1]*np.pi)
    K=[a]+[a*(1-s)+b*s+V3([0,0,-3.])*k_ for s,k_ in zip(np.linspace(0,1,7)[1:-1],k)]+[b]
    return (gitter(K,(0,0,-1),'plastik')+gitter(K,(0,0,1),'plastik')).both()
def cockpit():
    """Blende um die Uhren, darüber die Innenseite der Haube, unten der Rand zum Fahrer"""
    ob=[(0,241,1123),(50,240.5,1122.5),(82,236,1119),(104,226,1111),(122,217,1106)];se=[(122,217,1106),(150,204,1098),(176,192,1090),(199,186,1082),(208,186,1076)];un=[(208,186,1076),(192,176,1064),(160,160,1056),(120,148,1052),(60,141,1050),(0,140,1050)]
    F=Form(SPC-SPN*2,SPN,[tuple(p) for l in(ob,se,un) for p in bogen(l,20.)]+[(0,205,1096.4),(50,205,1096.4),(80,205,1096.4),(40,170,1072)],60.,sym=True);o=np.concatenate([bogen(ob,10.)[:-1],bogen(se,10.)[:-1],bogen(un,10.)]);o=np.concatenate([o,(o[1:-1]*[-1,1,1])[::-1]]);p=tafel(F,Polygon(F.uv(o)).buffer(0),14.,mat='plastik',rand=2.,flansch=11.,inn=False);p.it+=[(g.flip(),m,b) for g,m,b in p.it[1:]]   # Rand auch von vorn dicht
    n=19;H_=gleich(H_OBEN,n)+V3([0,1.5,-3.]);T_=gleich([(0,241,1123),(50,240.5,1122.5),(82,236,1119),(104,226,1111),(117,219.5,1107)],n);m_=H_*.45+T_*.55+V3([0,7,3.])*np.sin(np.linspace(1,.0,n)*np.pi/2)[:,None];return p+gitter([H_,m_,T_],(0,-1,.1),'plastik').both()
def rundinstrument(r,wink,n,rot=()):
    """kleine Uhr: schwarzes Blatt, helle Striche, Zeiger; Ursprung Blattmitte"""
    p=P();p.add(rev([(r+3.4,-3),(r+3.2,2.2),(r+2.2,3.6),(r+.8,3.2),(r,1),(r-.2,.1)],40),'schwarz');p.add(cap(circle(r,36),.12),'schwarz')
    for i in range(n):
        a=rad(wink[0]+(wink[1]-wink[0])*i/(n-1));g=i%2==0;d=V3([math.sin(a),math.cos(a),0]);s=V3([d[1],-d[0],0])*(.55 if g else .32);x0,x1=d*(r*(.68 if g else .78)),d*(r*.92);q=V3([x0-s,x0+s,x1+s,x1-s])+V3([0,0,.3]);gg=Geo(q,np.array([(0,1,2),(0,2,3)]));f=np.cross(q[1]-q[0],q[2]-q[0])[2];p.add(gg if f>0 else gg.flip(),'rot' if i in rot else 'dekorw')
    p.add(rev([(r-.1,2.6),(r*.6,3.6),(0,4.)],30),'glas');return p
def zeiger_klein(r,w):return P((ext(V3([(-.8,-3),(.8,-3),(.35,r*.78),(-.35,r*.78)]),.9,1.5,.1,k=1),'zeiger',None),(rev([(2.6,.5),(2.5,2),(0,2.3)],14),'plastik',None)).xf(rotm((0,0,1),-w))
def tacho():
    """runde Uhr in der Mitte (Blatt rechnet das Spiel), links Wassertemperatur, rechts Tank, unten kleine Anzeige"""
    p=P();p.add(rev([(43,-14),(42.6,3.5),(41,6.6),(38.6,7.2),(36.8,6),(36.,1),(35.9,-.2)],64),'schwarz');d=cap(circle(36,52),0);d.UV=(d.V[d.T][:,:,:2]/72+.5)*[1,-1]+[0,1];p.add(d,'tacho');p.add(rev([(36,5.2),(28,6.6),(18,7.7),(8,8.4),(0,8.6)],48),'glas')
    p+=(rundinstrument(15.5,(-110,110),9,(8,))+zeiger_klein(15.5,-38)).xf(t=(-64,4,.6))+(rundinstrument(15.5,(-110,110),9,(0,))+zeiger_klein(15.5,46)).xf(t=(64,4,.6))
    for x,s_ in((-64,'C      H'),(64,'E      F')):p.add(text_geo(s_,FB,4.6,.25,0,0).xf(t=(x,-6.2,.7)),'dekorw')
    p.add(ext(rrect(34,13,2.4),-3,1.6,.9,[rrect(29,8.6,1.)],k=2).xf(t=(0,-51,2.)),'schwarz');p.add(cap(ccw(rrect(29,8.6,1.)),2.3).xf(t=(0,-51,0)),'gabelalu');p.add(text_geo('12:45',FB,6.4,.2,.4,0).xf(t=(0,-51,2.4)),'schwarz')
    for i,x in enumerate((-31,-24,24,31)):p.add(rev([(2.4,1.4),(2.2,2.4),(1.4,2.8),(0,2.9)],14).xf(t=(x*1.15,-49,.4)),('blinker','rot','blinker','spiegel')[i])
    return p.xf(SPR,SPC)
# ================================================================ Knieschild und Mittelbuckel
KNIE=[(0,294,756),(0,285,779),(0,247,856),(0,209,925),(0,193,945),(0,171,996)]
def knieschild():
    r=[(x-3,y-3,z) for x,y,z in INNEN[:12]];ob=[(0,171,998),(60,178,996),(120,215,988),(150,250,980),(161,296,954)];un=[(210,168,641),(180,220,668),(120,280,715),(60,296,745),(0,294,756)]
    F=Form((0,250,860),(0,-.88,.475),[tuple(p) for l in(r,ob,un,KNIE) for p in bogen(l,30.)]+[(80,262,856),(80,228,930),(110,330,800),(150,392,800)],40.,sym=True);o=zug(ob,r[0:],un);o=np.concatenate([o,(o[1:]*[-1,1,1])[::-1]]);return tafel(F,Polygon(F.uv(o)).buffer(0),14.,mat='plastik',flansch=6.,rand=1.)
def buckel():
    mi=[(0,55,670),(0,91,684),(0,163,712),(0,214,734),(0,300,760)];se=[(95,55,655),(118,91,664),(150,163,676),(170,214,690),(185,300,715)];hi=[(0,45,666),(60,46,662),(97,50,650)];un=[(150,40,612),(180,80,622),(214,172,652)]
    F=Form((60,170,700),(.3,-.25,.92),[tuple(p) for l in(mi,se,hi,un) for p in bogen(l,25.)]+[(200,240,690)],25.,sym=False);o=zug(hi,[(97,50,650),(150,40,612)],un,[(214,172,652),(205,240,690),(188,305,716)],[(188,305,716),(90,310,745),(0,302,760)]);o=np.concatenate([o,[(0,302,760)]]);return tafel(F,Polygon(F.uv(o)).buffer(0),12.,mat=SW,flansch=6.).both()
def zuendschloss():
    n=unit((.10,-.88,.44));A=aim(n,(0,0,1));c=V3([62,216,906.]);p=P();p.add(rev([(0,-60),(22,-56),(30,-40),(31,-16),(29,-6),(25,-1)],40).xf(A,c),'plastik');p.add(rev([(27,-14),(25,-1),(23.4,4),(20.5,6.4),(17.6,6.6),(16.6,5),(16.4,-1)],44).xf(A,c),'plastik');p.add(rev([(16.4,-2),(16.2,4.4),(15.4,5.6),(13,6.),(9.4,5.),(9.2,2.)],40).xf(A,c),'alu');p.add(rev([(9.3,2.4),(0,2.4)],24).xf(A,c),'schwarz')
    p.add(ext(rrect(8.4,2.2,.6),1,18,.4,k=1).xf(A,c),'stahl');p.add(ext(rrect(20,3.8,1.6),16,42,1.4,k=2).xf(A,c),'plastik');return p
def kragen():
    """schließt oben zwischen Knieschild und Frontschild, das Lenkrohr geht hindurch"""
    n=17;a=gleich([(0,172,994),(60,179,992),(120,216,984),(148,250,977)],n);b=gleich([(x,y-4,z-8) for x,y,z in OBEN_S[:6]],n);return gitter([a,a*.6+b*.4+V3([0,0,-5.]),b],(0,-.2,1),'plastik').both()
def tankdeckel():
    """runder Klappdeckel auf dem Mittelbuckel"""
    n=unit((0,-.40,.92));A=aim(n,(0,0,1));c=V3([0,176,717.]);p=P();p.add(rev([(43,-6),(42.6,1.6),(41,3.2),(38.4,3.4),(37.4,2.),(37.2,-1.)],56).xf(A,c),SW);p.add(rev([(36.6,-2),(36.4,1.8),(34.8,3.6),(24,5.),(10,5.6),(0,5.7)],56).xf(A,c),SW);p.add(rev([(9,5.2),(8.8,6.8),(7.8,7.6),(5.4,7.6),(5,6.8),(0,6.8)],28).xf(A,c+A@V3([0,-20,-.6])),'chrom');p.add(ext(rrect(6,1.4,.5),6.4,6.9,.1,k=1).xf(A,c+A@V3([0,-20,-.4])),'schwarz');return p
def seite_dicht():
    """seite(), dazu an der Unterkante neben dem Grill die Innenhaut von beiden Seiten"""
    p=seite();neu=[]
    for g,m,b in p.it:
        if m!='plastik':continue
        c=g.V[g.T].mean(1);w=(abs(c[:,0])<150)&(c[:,1]>285)&(c[:,2]<375)
        if w.any():neu.append((Geo(g.V,g.T[w][:,::-1]),m,b))
    p.it+=neu;return p

RAHMEN={'schild':schild,'seite':seite_dicht,'lampe':lampe,'schnabel':schnabel,'decke':decke,'knieschild':knieschild,'buckel':buckel,'zuendschloss':zuendschloss,'tankdeckel':tankdeckel,'kragen':kragen}
def spaltblende():
    """dunkle Wand auf dem Lenkkopf, schließt den Spalt zwischen Haube und Schild nach hinten; dreht mit"""
    w=np.linspace(-105,105,22);q=lambda r,h:np.stack([V3(ST)+FR@V3([r*math.sin(rad(a)),r*math.cos(rad(a)),h]) for a in w]);K=[q(101,80),q(101,99),q(60,104)];return gitter(K,(0,1,.2),'plastik')+gitter(K,(0,-1,-.2),'plastik')
def lenkkragen():
    """dunkler Kragen unter Haube und Backen bis hinter die Oberkante des Schilds"""
    n=15;a=gleich([(0,338,1037),(46,331,1036),(86,306,1035),(112,287,1034),(140,262,1033),(150,232,1033)],n);b=gleich([(0,326,1012),(44,318,1010),(80,294,1007),(104,270,1004),(126,246,1002),(134,222,1002)],n);c=b*[.8,1,1]+V3([0,-26,-1.]);return (gitter([a,b,c],(.3,1,-.2),'plastik')+gitter([a,b,c],(-.3,-1,.2),'plastik')).both()
LENKER={'spaltblende':spaltblende,'lenkkragen':lenkkragen,'haube':haube,'boden':boden,'backen':lambda:backe().both(),'cockpit':cockpit}
MARKEN={}
def knoten(B):
    B.node('tacho__stock','steer',tacho,SPC,FR)
    for n,e in(('speedo','steer'),('speedo_nadel','speedo')):B.node(n,e,(lambda:needle().xf(SPR,SPC)) if n!='speedo' else None,SPC,dirR(SPU,SPN))
    for q,k in(('r',1),('l',-1)):B.node('blinker__stock__v'+q,'frame',lambda k=k:blinker(k),(k*185,480,550))
