#!/usr/bin/env python3
"""SIMSON STAR SR4-2 – nach entzerrten Fotos (Kamera ueber die Raeder eingemessen). Gemeinsame Bauteile: moped_vogel.py, Lenker und Kleinteile: moped_schwalbe.py
  python3 blender/moped_star.py [--bild=v34,heck] [--v=slot:variante] [--teile=frame] [--loecher]     (Schalter: moped_bau.hauptprogramm)
Der Habicht (moped_habicht.py) ist dieses Moped mit getauschten Bloecken: build(only,tausch).
Karosserie-Masse stehen in FOTOKOORDINATEN (ausgefedert auf dem Staender); K senkt alles Gefederte um 20 mm auf Fahrlage ab. Raeder/Achsen: Fahrlage."""
import os,sys,functools
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_vogel import *
from shapely.geometry import Polygon,Point
import moped_s50 as S50
import moped_s51 as S
import moped_schwalbe as Q
import moped_auspuff as AP
import moped_schrift_vogel as SV
SVQ=hashlib.md5(open(SV.__file__,'rb').read()).hexdigest()[:8]
def abschnitte(pfad):
    """wie @cached, aber neu gebaut, sobald sich der ganze Datei-Abschnitt (zwischen zwei # =====-Zeilen) oder moped_vogel.py / moped_schrift_vogel.py aendert"""
    T=open(os.path.abspath(pfad),encoding='utf8').read().split('\n# =====')
    def deko(f):
        k=hashlib.md5((T[0]+next(t for t in T if '\ndef '+f.__name__+'(' in t)).encode()).hexdigest()+QV+SVQ;g=cached(f);return lambda *a:g(*a,q=k)
    return deko
abschnitt=abschnitte(__file__)
K=Q.K;FR=Q.FR;achse=Q.achse;WB,ZA,RAKE=600.,270.,26.;AF=V3([0,WB,ZA]);AR=V3([0,-WB,ZA]);
EN=V3([0,60,321.]);PIV=V3([0,-196,312.]);PV=V3([0,298,272.])                      # Kurbelwelle, Schwingenlager hinten / vorn (Foto)
FO=V3([100,-438,639.]);FU=V3([100,-535,351.])                                     # Federbein hinten (Foto)
DO=V3([62,421,552.]);DU=AF+V3([61,-92,24.])                                       # Federbein vorn
def auflegen(fn,g,mitte,s,mat,h=.2,lo=20,hi=150,fein=7.):
    """flaches Teil (lokal u nach rechts im Bild, v hoch, w Dicke) auf die Seitenflaeche fn=0 legen; mitte=(y,z), s=+1 rechte, -1 linke Fahrzeugseite. Schrift bleibt beidseits lesbar"""
    for a in(0,1):
        for t in np.arange(g.V[:,a].min()+fein*.7,g.V[:,a].max()-1,fein):g=randreihe(g,lambda V:V[:,a]-t,0.);g.N=None
    y=mitte[0]+s*g.V[:,0];z=mitte[1]+g.V[:,1];x=S.surf_x(fn,y,z,lo,hi);e=.5;n=np.stack([(fn(x+a*e,y+b*e,z+c*e)-fn(x-a*e,y-b*e,z-c*e)) for a,b,c in((1,0,0),(0,1,0),(0,0,1))],1);n/=np.linalg.norm(n,axis=1,keepdims=True)
    V=np.stack([x,y,z],1)+n*(g.V[:,2:3]+h);return P((Geo(V*[s,1,1],g.T),mat,None))
# ================================================================ Lampengehaeuse mit Hals: umschliesst den Steuerkopf, steht fest
_zt=glatt([200,232,262,300,470],[874,885,892,896,899]);_wl=glatt([200,250,330,400,462],[105,103,98,90,83]);_wn=glatt([280,310,345,385,420,445],[99,97,87,66,54,51]);_yn=glatt([590,640,658,700,742,790],[372,398,413,427,437,446])
LC=V3([0,460,825.]);LN=unit((0,1,-.085))
YWZ=V3([(635,282),(652,283),(661,288),(667,302),(682,318),(709,332),(735,337),(758,334),(782,322),(802,299),(814,269),(829,234),(846,217),(858,209),(872,206),(885,206),(900,206)])
def YW(z):return ytab(z,YWZ[:,0],YWZ[:,1])
def lampe_f(x,y,z):
    X=np.abs(x);a=X-_wl(y);b=(z-_zt(y))*.99+X*X*.0004;c=747+(462-y)*.05-z;d=(y-458-(825-z)*-.085)*.996;f=rmax(rmax(a,b,27),c,10+52*sstep(300,440,y));f=rmax(f,d,4)
    g=rmax(X-_wn(y),(y-_yn(z))*.97,25);return smin(f,rmax(g,z-815,8),16)
@abschnitt
def lampengehaeuse(q=0):
    zu=lambda V:np.where(V[:,1]<400,ytab(V[:,1],[284,302,341,393,417,445],[664,655,622,636,650,657])-V[:,2],648-V[:,2]);saeule=lambda V:np.where(V[:,2]>850,33-np.linalg.norm(np.cross(V-achse(890),FR[:,2]),axis=1),-1.);loch=lambda V:15.5-np.hypot(V[:,1]-350,V[:,2]-699)
    p=blech(lampe_f,(-112,196,600),(112,478,905),[lambda V:YW(V[:,2])-V[:,1],zu,saeule,loch,lambda V:np.where(V[:,1]>420,np.minimum(77-np.linalg.norm(np.cross(V-LC,LN),axis=1),_zt(V[:,1])-9-V[:,2]),-1.)],h=2.8,tris=4400,innen=1300,rand=0,teiler=[(lambda V,c=c:V[:,2]-c) for c in range(658,870,24)]);g=[a for a,m,_ in p.it if m=='lack'][0]
    an=lambda V:np.abs(V[:,1]-YW(V[:,2]))<5;p+=rollrand(g,4.6,9,wo=lambda V:an(V)&(V[:,2]>655),mat='gummi');p+=rollrand(g,2.2,wo=lambda V:~an(V)&(V[:,2]<670))
    zh=703.;y=float(_yn(zh));p+=hupe_gitter(26).xf(aim((0,1,-.16)),(0,y+2.5,zh))
    for s in(1,-1):
        x=float(S.surf_x(lampe_f,350,699,30,120)[0]);R=aim((s,.22,-.02));p.add(rev(fillet([(18.5,-2),(18.5,1.6),(15.5,3),(12.5,1.6),(12.5,-7),(0,-7)],.8,30),36).xf(R,(s*x,350,699)),'schwarz');p.add(ext(circle(4,20,(0,3)),-6.8,-5.6,.3,k=1).xf(R,(s*x,350,699)),'plastik')
        x=float(S.surf_x(lampe_f,336,651,30,120)[0]);p+=bolt(8,14,5.5).xf(R,(s*x,336,651))
        for z in(764,):x=float(S.surf_x(lampe_f,452,840,30,120)[0])
    # Zuendschloss: verchromte Rosette, schwarzer Schluesselknebel; Kontrollleuchte
    c=V3([-35,352,float(_zt(352))]);R=aim((0,.02,1));p.add(lathe([(33,-22),(33,1.6),(30.5,4),(22,6.4),(12,7.2)],48,1).xf(R,c),'chrom');p.add(lathe([(13,6),(13,10),(11,12),(0,12)],30,1).xf(R,c),'schwarz');p.add(ext(fillet([(-5.5,-14),(5.5,-14),(6.5,0),(0,20),(-6.5,0)],[3,3,4,2,4],20,True),10,23,1.8).xf(R@rotm((0,0,1),-62),c),'schwarz')
    c=V3([0,322,float(_zt(322))]);p.add(lathe([(7.4,-1),(7.4,1.6),(4.4,3.2),(0,3.8)],22,.6).xf(t=c),'blinker')
    a=achse(889);p.add(lathe([(19,-14),(35,-12),(38,-2),(37,3),(30,6),(26,11),(27,15),(22,21),(19,21)],36,1.6).xf(FR,a),'gummi');p.add(lathe([(17,18),(24,18),(24,24),(20,30),(17,30)],30,1).xf(FR,a),'stahl');return p
def scheinwerfer(kind):
    p=lampenrahmen(170,162)                                                     # der Topf hinter dem Ring wird oben flacher, das Blech laeuft dort knapp darueber
    for g,m,b in headlight(kind).xf(S=(.985,.985,.85),t=(0,0,2)).it:
        if m in('plastik','gummi'):V=g.V.copy();V[:,1]-=.13*np.maximum(V[:,1],0)*np.clip((-6-V[:,2])/5,0,1);g=Geo(V,g.T,g.UV,g.N)
        p.add(g,m,b)
    return p.xf(aim(LN),LC)
SPC=V3([35,350,903.5]);SPN=unit((0,-.10,.995));SPU=unit((0,.995,.10));SPS=.84
def zeiger():
    """Tachozeiger endet vor den Zahlen: im Stand bleibt die 0 ganz lesbar"""
    p=needle();g,m,b=p.it[0];V=g.V.copy();V[:,1]=np.where(V[:,1]>0,V[:,1]*.72,V[:,1]);p.it[0]=(Geo(V,g.T,g.UV,g.N),m,b);return p
# ================================================================ Tank: Ei mit rundem Querschnitt, vorn in das Lampengehaeuse geschoben
class Hohlform:
    """glatte Seitenansicht aus Umrisspunkten (Fourier um die Mitte), Querschnitt Superellipse: fn(x,y,z) ~ Abstand in mm"""
    def __init__(s,pts,c,W,n=2.4,ordnung=6,flach=None):
        p=V3(pts,float)-V3([*c,0])[:2];p=resample(np.concatenate([p,p[:1]]),160)[:-1];t=np.arctan2(p[:,1],p[:,0]);r=np.hypot(p[:,0],p[:,1]);A=np.stack([np.ones_like(t)]+[f(k*t) for k in range(1,ordnung+1) for f in(np.cos,np.sin)],1);s.k=np.linalg.lstsq(A,1/r,rcond=None)[0];s.o=ordnung;s.c=c;s.W=W;s.n=n;s.rest=float(np.abs(1/(A@s.k)-r).max())
    def phi(s,y,z):
        a=y-s.c[0];b=z-s.c[1];t=np.arctan2(b,a);q=s.k[0]+sum(s.k[2*k-1]*np.cos(k*t)+s.k[2*k]*np.sin(k*t) for k in range(1,s.o+1));return np.hypot(a,b)*q
    def __call__(s,x,y,z):
        w=s.W(y);u=np.abs(x)/w;v=s.phi(y,z);n=s.n;return ((u**n+v**n+1e-12)**(1/n)-1)*95.
TANK=Hohlform([(372,728),(366,770),(343,805),(305,828),(262,838),(214,840),(161,839),(120,836),(73,829),(32,816),(3,799),(-18,775),(-28,746),(-27,716),(-17,689),(4,666),(39,646),(80,636),(133,632),(192,633),(240,638),(290,650),(335,672),(362,698)],(165,735),glatt([-40,40,150,260,380],[100,109,113,111,101]))
def tankdeckel(y,z,r=32):
    p=P();p.add(lathe([(r-7,-16),(r-7,6),(r-9,6)],40,1),'lack2');n=28;o=V3([((r+(1.1 if (i//2)%2 else 0))*math.cos(math.pi*i/n),(r+(1.1 if (i//2)%2 else 0))*math.sin(math.pi*i/n)) for i in range(2*n)]);p.add(ext(o,4,16,1.6,k=2),'chrom');p.add(rev(fillet([(r-2,15),(r-4,19),(r*.55,23),(0,24.5)],[0,4,20,0],20),44),'chrom');return p.xf(t=(0,y,z))
def benzinhahn(y,z,ziel):
    """Hahn unter dem Tank mit Schlauch zum Vergaser"""
    p=P();o=V3([-30,y,z]);p.add(lathe([(0,8),(10,8),(10,-4),(13,-4),(13,-14),(8,-16),(8,-30),(10.5,-31),(10.5,-46),(6,-50),(4,-50),(4,-62),(0,-62)],20,.8).xf(t=o),'stahl');p.add(lathe([(0,0),(7,0),(7,12),(5,14),(0,14)],20,.8).xf(aim((-1,0,0)),o+[-8,0,-38]),'stahl');p.add(tube([o+[-20,0,-38],o+[-23,-10,-38],o+[-25,-40,-34]],[(0,4.4),(1,3)],10,fil=6),'stahl');e=V3(ziel,float);p.add(tube(spline([o+[0,0,-56],o+[0,-2,-76],(o+e)/2+[0,-6,-26],e],30),4.2,10,caps=None),'schlauch');return p
def flach(o,loch=()):return cap(ccw(V3(o,float)),0.,True,[ccw(V3(q,float))[::-1] for q in loch])
@abschnitt
def tank(q=0):
    fn=TANK;g=sdf_geo(fn,(-122,-40,622),(122,384,850),2.6,tris=5200);p=P((g,'lack2',None));p+=tankdeckel(160,float(838))
    p+=benzinhahn(118,634,(-8,24,506))
    for y,z in((246,628),(22,642)):                                              # Haltelaschen zum Rahmenrohr
        for s in(1,-1):p.add(ext(fillet([(y-17,z-26),(y+17,z-20),(y+14,z+12),(y-14,z+12)],6,20,True),-2,2,.8).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*25,0,0)),'lack2');p+=onx(bolt(8,13,6),(s*27,y,z-9),s)
    return p
# ================================================================ Tankzeichen als Abziehbild (tex/dekor_star.png): Lage, Groesse und Neigung am Foto gemessen, auf dem Blech abgewickelt statt aufprojiziert
BLATT=SV.Blatt(2048,1024,8).feld('L',2,1,252,62,-62,-31).feld('R',2,65,252,62,-190,-31)
def bilder(ziel=None):
    """Abziehbild-Blatt malen. Gehoert zum gleichzeitig gebackenen Modell: Lage der Felder steht im zweiten UV-Satz"""
    import moped_tex as X
    f=ziel or X.OUT+'dekor_star.png';BLATT.malen({'L':SV.tankzeichen('star'),'R':SV.tankzeichen('star',True)},f)
    if not ziel:X.stub('dekor_star.png')
    print(f)
@functools.lru_cache(None)
def tank_bild():
    """-> (Tank ohne Bildfeld, Bildfeld)"""
    return SV.Bildlage(TANK,(203,738.5),BLATT,{-1:('L',(0,0)),1:('R',(0,0))},dreh=2.3,ry=(-215,95),rz=(-46,46),lo=20,hi=150).trennen(tank(),K)
# ================================================================ Heck: Koerper unter der Bank und Kotfluegel mit zwei umlaufenden Rippen, ein gemeinsames Feld
MO=(-600.,270.);_rc=glatt([-.40,-.10,.17,.33,.50,.73,.94,1.20,1.45,1.70,2.2,3.0],[302,318,338,350,363,381,394,404,409,408,404,398])     # Ruecken: Radius ueber dem Winkel (0 = nach hinten, pi/2 = oben)
KO=spline(V3([(-20,551),(-49,551),(-80,551),(-107,557),(-139,574),(-172,606),(-205,644),(-233,683),(-252,712)]),40)
KO=ccw(np.concatenate([KO,V3([(-262,730),(-566,730),(-566,300),(-20,300)])]));_wk=glatt([-620,-400,-280,-200,-140,-90,-49,-20],[69,68.5,66,61,51,36,26,23])
BOGEN=spline(V3([(-333,487),(-368,484),(-394,487),(-412,500),(-440,519),(-500,545),(-559,557),(-611,555),(-670,542),(-729,516),(-775,483),(-814,436),(-838,390),(-853,340),(-861,308),(-864,292)]),70)
HRAND=ccw(np.concatenate([V3([(0,760),(0,524),(-51,524),(-94,503),(-140,492),(-300,488)]),BOGEN,V3([(-990,292),(-990,760)])]))
NAHT=spline(V3([(-333,489),(-350,527),(-369,561),(-409,597),(-461,627),(-526,645),(-556,664),(-560,680)]),60)
def heck_f(x,y,z,praeg=True):
    X=np.abs(x);y,z=np.broadcast_arrays(np.asarray(y,float),np.asarray(z,float));r=np.hypot(y-MO[0],z-MO[1]);t=np.arctan2(z-MO[1],MO[0]-y);t=np.where(t<-1.8,t+2*math.pi,t);d=_rc(t)-r;fl=70.5+1.5*np.clip(d/110,0,1)-X
    f=rmax(-fl,X*X*.0034-d,40)
    if praeg:s=sstep(40,58,X);f=f-s*(2.6*np.exp(-((d-47)/7.)**2)+3.0*np.exp(-((d-98)/6.)**2)+1.0*np.exp(-((d-62)/5.)**2))
    k=s_poly(y,z,KO);b=rmax(X-_wk(y),k,24);b=rmax(b,z-683,10)
    if praeg:b=b+1.5*sstep(0,12,-k-27)*sstep(-120,-200,y)*sstep(0,10,683-22-z)*sstep(24,46,X)
    return smin(b,f,14)
def _hr(V):return s_poly(V[:,1],V[:,2],HRAND)
@abschnitt
def heck(q=0):
    rip=[lambda V,c=c:_rc(np.arctan2(V[:,2]-MO[1],MO[0]-V[:,1]))-np.hypot(V[:,1]-MO[0],V[:,2]-MO[1])-c for c in(42,52,92,104)]
    p=blech(heck_f,(-80,-935,284),(80,-16,700),[_hr],h=3.0,tris=6400,innen=1500,rand=2.4,wo=lambda V:~((V[:,1]>-296)&(V[:,1]<-150)&(V[:,2]<503)),linien=[(lambda V,f=f:np.where(np.abs(V[:,0])>34,f(V),9.)) for f in rip]+[(lambda V,c=c:np.where((np.abs(V[:,0])>20)&(V[:,1]>-425),V[:,2]-_do(V[:,1])-c,9.)) for c in(3,13)])      # c: Netzkanten dicht ueber dem Seitendeckel, sonst laeuft dessen Schatten in grosse Dreiecke aus
    x=S.surf_x(heck_f,NAHT[:,0],NAHT[:,1],20,120)
    for s in(1,-1):
        p.add(tube(np.stack([s*(x-.4),NAHT[:,0],NAHT[:,1]],1)[::2],2.2,7,caps='round'),'lack')
        for y,z in((-409,590),(-534,641),(-664,651)):q=float(S.surf_x(heck_f,y,z,10,120)[0]);p+=bolt(6,11,4).xf(aim((s,0,.25)),(s*(q-.4),y,z))
        q=float(S.surf_x(heck_f,-316,640,10,120)[0]);p+=bolt(5,8,2.4,typ='slot').xf(aim((s,0,.05)),(s*q,-316,640))
        R=aim((s,0,0));o=FO*[s,1,1];q=float(S.surf_x(heck_f,FO[1],FO[2],10,120)[0]);p.add(rev(fillet([(16,-6),(16,5),(11,8),(11,100-q-13),(0,100-q-13)],[0,4,2,1,0],20),28).xf(R,(s*q,FO[1],FO[2])),'lack')      # Federbeinaufnahme
        for y,z in((-268,694),(-560,697)):p.add(sdf_geo(lambda x,y_,z_:s_box(x,y_,z_,(s*46,y,z),(18,13,13),4),(s*46-20,y-15,z-15),(s*46+20,y+15,z+15),2.4,tris=220),'lack')      # Bankhalter
    q=float(S.surf_x(heck_f,-466,667,10,120)[0]);p.add(lathe([(12,-4),(12,2.4),(10,4),(6.4,3.4),(0,3.4)],30,.8).xf(aim((-1,0,.1)),(-q,-466,667)),'chrom');p.add(ext(rrect(2,8,.6),3.2,3.9,.2,k=1).xf(aim((-1,0,.1)),(-q,-466,667)),'schwarz');return p      # Bankschloss links
# ================================================================ Rahmen: ein Rohr vom Steuerkopf zum Heck, Schwingenplatten, Rastenrohr
def rahmen():
    p=P();m='lack';p.add(tube([achse(870),achse(708)],24,28),m);p.add(lathe([(18,-4),(28,-4),(28,6),(25,8),(25,16),(28,18),(28,24),(18,24)],32,1).xf(FR,achse(688)),'alu')
    p.add(sweep(spline(V3([(0,352,682),(0,240,636),(0,88,575),(0,-40,524),(0,-130,496)]),36),superell(20,23.5,2.0,28),up=(0,0,1)),m);p.add(sdf_geo(lambda x,y,z:s_cap(x,y,z,(0,300,662),(0,346,684),27,30),(-32,268,630),(32,380,716),3,tris=700),m)
    for x,z in((-15,-23),(-5,-28),(7,-27)):p.add(tube(spline(V3([(x,330,674+z),(x,240,637+z),(x,88,576+z),(x*2,20,545+z),(x*3,-30,500)]),24),4.2 if x else 3,8,caps=None),'gummi')           # Kabelbaum und Zuege unter dem Rohr
    for y,z in((205,622),(140,596),(74,570)):p.add(sweep(np.array([[25*math.cos(t),y,z+30*math.sin(t)-4] for t in np.linspace(0,2*math.pi,21)[:-1]]),rrect(1.6,6,.6,45),closed=True,up=(0,1,0)),'stahl')
    p.add(tube([(0,44,556),(0,24,600),(0,22,634)],11,16,fil=18),m);p.add(tube([(-24,22,633),(24,22,633)],7,12),m)
    o=fillet([(-100,480),(-140,480),(-152,420),(-168,345),(-172,292),(-190,232),(-226,232),(-232,300),(-222,390),(-250,470),(-330,484),(-330,498),(-200,498)],[2,10,30,30,20,12,14,30,40,20,2,2,2],14,True)
    for s in(1,-1):
        p.add(ext(o,-2.4,2.4,.9).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*62,0,0)),m);p.add(rev([(8,57),(19,57),(19,70),(16,72),(8,72)],26).xf(aim((s,0,0)),PIV),m);p+=onx(bolt(12,19,8),PIV+[s*72,0,0],s)
        p.add(ext(fillet([(-19,-22),(19,-22),(15,44),(-15,44)],[9,9,5,5],20,True),-1.8,1.8,.7).xf(V3([[0,0,s*1.],[1.,0,0],[0,1.,0]]) if s>0 else V3([[0,0,-1.],[-1.,0,0],[0,1.,0]]),(s*90,PIV[1]+6,PIV[2])),'stahl');p.add(rev([(9,72),(13,72),(13,89),(9,89)],20).xf(aim((s,0,0)),PIV),'stahl');p+=onx(bolt(10,17,7),PIV+[s*91.6,6,0],s)      # Haltelasche des Deckels
        p.add(tube([V3([s*60,-206,262]),V3([s*70,-300,246]),V3([s*88,-400,238]),V3([s*88,-486,240])],8.5,14,fil=50),m);p.add(tube([V3([s*60,-196,262]),V3([s*66,-150,256]),V3([s*70,-120,251])],10,14,fil=20),m)
    p.add(tube([(-112,-120,251),(112,-120,251)],10.5,18),m);p.add(tube([(-60,-226,262),(60,-226,262)],9,14),m);p.add(tube([(-60,-320,512),(60,-320,512)],8,12),m)
    for s in(1,-1):p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(s*105,-120,251),(9,14,14),4),(s*105-11,-136,235),(s*105+11,-104,267),2.4,tris=260),m)
    p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(4,-222,434),(78,104,56),16),(-78,-330,374),(86,-114,494),4.2,tris=700),'plastik');return p           # Luftberuhigungskasten zwischen den Deckeln
# ================================================================ Seitendeckel (zweite Lackfarbe): oben breit gerundet, Sternknopf
DL=[(67,589),(104,512),(101,492),(41,392),(-48,387),(-111,372),(-145,352),(-165,347),(-351,349),(-359,356),(-367,392),(-392,446),(-419,480),(-414,485),(-363,486),(-329,491),(-262,495),(-180,497),(-136,501),(-98,513),(-59,533),(18,568)]
DR=[(67,589),(96,530),(84,488),(61,458),(30,446),(-13,424),(-57,411),(-71,397),(-150,361),(-190,354),(-348,350),(-358,364),(-374,412),(-396,452),(-419,480),(-414,485),(-363,486),(-329,491),(-262,495),(-180,497),(-136,501),(-98,513),(-59,533),(18,568)]
_do=glatt([-420,-329,-262,-180,-136,-98,-59,18,67,110],[484,491,495,497,501,513,533,568,589,606])
def deckel_f(o):
    def fn(x,y,z):
        y,z=np.broadcast_arrays(np.asarray(y,float),np.asarray(z,float));k=_do(y)-z;W=101.5-9*np.clip((y+170)/270,-1.2,1.2)**2-4*np.clip((z-430)/90,-1.4,1.4)**2;r=np.hypot(y+165,z-414);W=W+1.2*(1-sstep(30,58,r));return rmax(x-W,s_poly(y,z,o),7+20*(1-sstep(24,44,k)))
    return fn
@abschnitt
def deckel(s,q=0):
    o=fillet(DR if s>0 else DL,[7,16,22,30,40,30,24,14,14,14,30,30,5,4,60,60,90,90,60,60,90,90] if s<0 else [7,16,20,22,30,34,20,16,40,22,14,20,30,30,5,4,60,60,90,90,60,60,90,90],9,True);fn=deckel_f(o)
    p=blech(fn,(60,-424,340),(108,112,596),[lambda V:73-V[:,0]],h=2.6,tris=3800,innen=1000,rand=1.8,mat='lack2');X=aim((1,0,0))
    c=V3([float(S.surf_x(fn,-165,414,60,130)[0]),-165,414]);n=7;st=V3([((18.5+1.9*math.cos(n*t))*math.cos(t),(18.5+1.9*math.cos(n*t))*math.sin(t)) for t in np.linspace(0,2*math.pi,73)[:-1]]);p.add(ext(st,3,17,2.6,k=2).xf(X,c),'schwarz');p.add(lathe([(0,-4),(11,-4),(11,4),(0,4)],22,.6).xf(X,c),'stahl');p.add(lathe([(7,16),(7,17.8),(5,18.6),(0,18.6)],20,.6).xf(X,c),'stahl')
    for y,z in((70,541),(60,521)):p.add(lathe([(0,-2),(5,-2),(5,1),(3,2.4),(0,2.6)],18,.6).xf(X,(float(S.surf_x(fn,y,z,60,130)[0]),y,z)),'stahl')
    return p if s>0 else p.mir()
# ================================================================ Motor M53 mit Geblaese: links glatter Deckel mit Schriftzug, rechts Luefterdeckel mit Gitter
ML=fillet([(127,318),(113,353),(79,376),(30,384),(-48,380),(-108,364),(-135,340),(-141,318),(-132,290),(-108,271),(-62,258),(-8,251),(56,256),(101,280)],26,10,True)
MR=fillet([(55,448),(97,441),(135,422),(153,394),(156,357),(142,313),(117,272),(82,247),(49,243),(15,254),(-15,268),(-52,275),(-84,291),(-95,312),(-93,335),(-80,356),(-52,371),(-30,387),(-20,406),(0,430),(28,445)],24,10,True)
MC=fillet([(122,318),(108,360),(70,392),(0,398),(-62,392),(-122,372),(-150,336),(-146,300),(-112,272),(-60,256),(50,252),(98,277)],24,10,True)
SH=fillet([(88,500),(108,505),(146,492),(180,473),(190,454),(186,430),(157,379),(128,340),(60,360),(40,430),(60,480)],[10,10,20,16,14,20,30,30,30,30,20],12,True)
# Gusszeichen am linken Deckel, am Foto abgenommen: Tropfen vorn rund, hinten spitz um die Scheibe; Schreibschrift mit Schwung davor, laeuft nach hinten hoch
TROPFEN=spline(V3([(98.1,308.5),(95.2,318.5),(87.4,326.8),(76.5,332.2),(62,334.4),(41.2,333.8),(12.5,329.8),(-20,325.2),(-35,321.6),(-45.5,315.2),(-53.4,304.6),(-45.5,294.4),(-34,287.4),(-20,282.2),(10.4,276.8),(39.2,274.6),(62,275.2),(78.5,279.8),(90,288.6),(96.4,298.2),(98.1,308.5)]),200)[:-1]
SCHEIBE=(-4.1,303.6)
def _gussname():
    g=SV.af.scale(SV.gussschrift(),1.1,1.07,origin=(0,0));b=g.bounds;c=((b[0]+b[2])/2,(b[1]+b[3])/2);return SV.af.scale(SV.af.translate(g,-c[0]-54.8,-c[1]+305.6),-1,1,origin=(0,0))      # u = -y (von links gesehen)
GUSSNAME=_gussname()
@abschnitt
def motor(q=0):
    p=P();cy=lambda y,z,c:np.hypot(y-c[0],z-c[1]);C=lambda *a:EN+zp(*a)
    def case(x,y,z):
        d=s_ext(s_poly(y,z,MC),x,-50,44,5);w=(y-EN[1])*ZF[1,2]+(z-EN[2])*ZF[2,2];v=(y-EN[1])*ZF[1,1]+(z-EN[2])*ZF[2,1];d=smin(d,s_box(x,v,w,(0,0,56),(50,50,22),7),9);d=smin(d,s_cyl(x,y,z,(-24,-130,384),(24,-130,384),13,2),9);return smin(d,s_cyl(x,y,z,(-24,-152,286),(24,-152,286),13,2),9)
    p.add(sdf_geo(case,(-54,-170,246),(54,142,424),2.6,tris=2000),'motor');p.add(ext(inset(ccw(ML),-1.),49,50.6,0,k=1).xf(V3([[0,0,-1.],[1,0,0],[0,1,0]])),'schwarz')
    scr=[(36,370),(113,316),(66,266),(-66,270),(-118,344)]
    def links(x,y,z):
        X=-x;W=90-.0011*((y-12)**2+1.6*(z-318)**2);d=s_ext(s_poly(y,z,ML),X,48,W,15)
        for s in scr:d=smin(d,s_ext(cy(y,z,s)-8.5,X,50,W+.8,2),5)
        return smin(d,s_ext(cy(y,z,(-102,308))-19,X,60,W+7,4),9)
    TR=Polygon(TROPFEN);rand=TR.buffer(4.2);R_=ccw(np.array(rand.exterior.coords)[:-1]);g=schneide(sdf_geo(links,(-102,-146,246),(-46,132,390),1.7,tris=4400),lambda V:np.where(V[:,0]<-62,-s_poly(V[:,1],V[:,2],R_),-20.));p.add(g,'motor')
    p_=[(TR.buffer(1.5).difference(TR.buffer(-1.5)),SV.WULST,1.5),(Point(*SCHEIBE).buffer(21.2,64),SV.TELLER,1.5),(GUSSNAME,SV.RUND,.6)];p.it+=SV.guss(rand,p_,lambda x,y,z:links(-x,y,z),-1,60,130,verschub=K);L=aim((-1,0,0),(0,0,1))
    for y,z in scr:p+=bolt(6,10,3.4,washer=False,typ='slot').xf(L,(-90.6+.0011*((y-12)**2+1.6*(z-318)**2),y,z))
    for d in(16.2,-16.4):y,z=SCHEIBE[0]+d,SCHEIBE[1]-.4;p+=bolt(5,7.4,1.8,washer=False,typ='slot').xf(L,(-(90-.0011*((y-12)**2+1.6*(z-318)**2))-1.2,y,z))
    # rechts: Luefterdeckel, Gitter, Luefterrad
    gm=(58,321)
    def rechts(x,y,z):
        W=74+12*sstep(-34,34,y)-.0012*((y-52)**2+(z-345)**2)*sstep(-34,34,y);d=s_ext(s_poly(y,z,MR),x,42,W,15)
        for s in((-66,322),(144,384),(22,262)):d=smin(d,s_ext(cy(y,z,s)-9,x,44,W+1,2),6)
        d=smin(d,s_cap(x,y,z,(66,-58,342),(66,-40,384),9,7),9)                                                     # Zugeingang der Kupplung
        return smax(d,-s_ext(cy(y,z,gm)-44.5,x,60,140,1),3)
    p.add(sdf_geo(rechts,(40,-100,238),(92,164,454),1.9,tris=4200),'motor');fan=P();fan.add(rev([(0,64),(45,64)],40),'schwarz');fan.add(lathe([(0,60),(15,60),(15,72),(11,75),(0,75)],30,1),'alu')
    for i in range(14):fan.add(ext(fillet([(15,-1.2),(41,3.8),(41,6.2),(15,1.2)],.6,20,True),64,73,.6,k=1).xf(rotm((0,0,1),i*360/14)),'alu')
    p+=fan.xf(aim((1,0,0)),(0,*gm));gz=lambda y,z:74+12*sstep(-34,34,y)-.0012*((y-52)**2+(z-345)**2)
    for v in(-28,-16.8,-5.6,5.6,16.8,28):l=math.sqrt(47**2-v*v)+9;yy=np.linspace(gm[0]-l,gm[0]+l,13);p.add(sweep(np.stack([gz(yy,gm[1]+v)-.4,yy,yy*0+gm[1]+v],1),rrect(6.4,2.6,1.1,30),up=(0,0,1)),'motor')
    zz=np.linspace(gm[1]-50,gm[1]+50,9);p.add(sweep(np.stack([gz(zz*0+gm[0],zz)-1.4,zz*0+gm[0],zz],1),rrect(2.6,5,1,30),up=(1,0,0)),'motor')
    for y,z,x in((-66,322,72.5),(144,384,74),(22,262,76)):p+=bolt(6,10,4,washer=True,typ='slot').xf(AX,(x,y,z))
    p.add(lathe([(0,0),(5.5,0),(5.5,14),(3.4,17),(3.4,26)],18,.6).xf(aim((0,.40,.92)),(66,-41,383)),'stahl');p.add(tube(spline(V3([(66,-30,408),(64,-14,446),(46,2,500),(20,30,538)]),20),2.8,8,caps=None),'gummi')
    # Luftfuehrung aus Guss rechts am Zylinder
    p.add(sdf_geo(lambda x,y,z:s_ext(s_poly(y,z,SH),x,55,78-.0009*((y-120)**2+(z-430)**2),13),(48,34,334),(82,196,510),2.4,tris=2600),'motor')
    for y,z in((112,488),(172,447)):p+=bolt(6,10,4,typ='slot').xf(AX,(76.5-.0009*((y-120)**2+(z-430)**2),y,z))
    return p
def leitblech():
    """Luftleitblech links und vorn um die Zylinderrippen (Zylinderkoordinaten: x, f vorwaerts, a entlang der Achse)"""
    w=resample(fillet([(34,68),(-66,68),(-66,-24)],[0,14,0],10),46);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(w,axis=0),axis=1))]);n=np.gradient(w,axis=0);n/=np.linalg.norm(n,axis=1,keepdims=True);n=np.stack([-n[:,1],n[:,0]],1);n*=np.sign(np.sum(n*(w-[0,0]),1))[:,None];a0=84.;a1=np.interp(L,[0,60,92,112,150,190],[118,118,128,160,178,180]);a1=np.convolve(np.pad(a1,4,'edge'),np.ones(9)/9,'valid');q=[]
    for o,h in((0,0),(1.8,0),(1.8,1),(0,1)):r=w+n*o;q.append(np.stack([r[:,0],r[:,1],a0+(a1-a0)*h],1))
    Qd=np.stack(q,1);g=grid(Qd,False,True);v=g.V[g.T];f=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);g=g if np.sum(f[:,:2]*v.mean(1)[:,:2])*1.>0 or False else g.flip();p=P((g,'stahl',None))
    for i in(0,-1):e=Qd[i];p.add(Geo(e,V3([[0,1,2],[0,2,3]],int)),'stahl');p.add(Geo(e,V3([[0,2,1],[0,3,2]],int)),'stahl')
    p+=bolt(8,14,4,typ='slot').xf(aim((-1,0,0)),(-68,10,134));return zy(p)
def zylinder():return S50.zylinder_m53()+leitblech()
# ================================================================ Sitzbank, Gepaecktraeger, Rueckleuchte
BKO=fillet([(-138,792),(-158,803),(-212,800),(-304,797),(-460,796),(-597,799),(-700,803),(-719,794),(-723,762),(-717,713),(-474,703),(-238,701),(-189,718),(-150,760)],[16,26,90,120,120,120,30,14,40,10,90,60,50,40],10,True);_bw=glatt([-725,-690,-620,-470,-330,-230,-165,-130],[106,117,122,124,119,107,92,78])
def bank_f(x,y,z,o=BKO,w=_bw,zo=800):
    X=np.abs(x);zz=z+X*X*.0008*sstep(zo-58,zo-6,z);d=s_poly(y+X*0,zz,o);return smax(d,(X-w(y)+np.maximum(zo-70-z,0)*.10)*.98,13+21*sstep(zo-66,zo-8,z)*(1-.35*sstep(-240,-150,y)))
def sitzbank(fn,ya,yb,zu,riemen,hinten=-728,zc=742.):
    """Bezug, Naht vorn und hinten, Chromleiste, Halteriemen"""
    p=P((randreihe(sdf_geo(fn,(-130,yb-8,zu-6),(130,ya+8,zu+140),3.0,tris=4600),lambda V:V[:,2]-(zu+25),0.),'sitz',None));y=np.concatenate([np.linspace(ya-66,yb+26,40)]);x=S.surf_x(lambda x,y,z:fn(x,y,z),y,y*0+zu+13,30,140)
    r=np.stack([x+.6,y,y*0+zu+13],1);xb=float(x[-1]);t=np.linspace(0,1,13)[1:];c=np.stack([xb*np.cos(t*math.pi/2)**.55,yb+26-26*np.sin(t*math.pi/2)**.7,t*0+zu+13],1);ring=np.concatenate([(r*[-1,1,1]),(c*[-1,1,1])[:-1],c[::-1],r[::-1]]);p.add(sweep(resample(ring,120),V3([(-1.4,-6.5),(1.4,-6.5),(2.4,0),(1.4,6.5),(-1.4,6.5)]),up=(0,0,1)),'chrom')
    for Y in((ya-150,ya-32),(yb+72,yb+22)):p.add(tube(S.seat_line(fn,Y,zu+20,64,zc=zc,off=.25),1.4,6,caps=None),'sitz')
    p.add(S.band(S.seat_line(fn,riemen,zu+2,72,zc=zc,off=.3),26,2.8),'sitz');p.add(ext(fillet([(-70,ya-82),(-94,ya-200),(-106,ya-420),(-94,yb+20),(94,yb+20),(106,ya-420),(94,ya-200),(70,ya-82)],20,20,True),zu-4,zu+10,2,k=1),'schwarz');return p
@abschnitt
def bank(q=0):return sitzbank(bank_f,-138,-723,701,(-455,-470))
def bank_v(v):return Q.bank(v).xf(t=(0,-14,-30))
GA=V3([54,-742,672.]);GB=V3([54,-984,563.])
def gepaeck(flach_=False):
    """zwei Rippengummirohre, vorn und hinten verchromte Buegel, Klemmbuegel obenauf; flach_ = Bug bleibt unter der langen Bank"""
    p=P();a,b=GA,GB;d=unit(b-a);n=np.cross(d,[1,0,0]);n=n if n[2]>0 else -n
    for s in(1,-1):
        M=V3([s,1,1.]);p.add(tube([a*M-d*6,b*M+d*6],8,16),'schwarz');X=V3([1,0,0]);Y=np.cross(d,X)
        for i in range(8):w=i/8*2*math.pi;o=(X*math.cos(w)+Y*math.sin(w))*7.8;p.add(tube([a*M+o,b*M+o],1.2,5,caps=None),'schwarz')
        for t,z in((.05,0),(.90,0)):p.add(tube([a*M+d*np.linalg.norm(b-a)*t-d*8,a*M+d*np.linalg.norm(b-a)*t+d*8],9.6,16,bev=1.5),'chrom')
        for t,(y,zz) in((.02,(-722,630)),(.60,(-846,572))):                     # Laschen auf dem Kotfluegel
            q=a*M+d*np.linalg.norm(b-a)*t;x=float(S.surf_x(heck_f,y,zz,10,120)[0]);p.add(tube([q-n*4,V3([s*(x+6),y,zz+16]),V3([s*(x+4),y,zz-4])],[(0,5),(.75,5),(1,5)],10,fil=8),'chrom');p.add(lathe([(0,-1),(11,-1),(11,1.6),(0,1.6)],24,.5).xf(aim((s,0,.12)),(s*(x+1),y,zz-2)),'chrom');p+=bolt(6,11,4).xf(aim((s,0,.12)),(s*(x+2.4),y,zz-2))
    vh=[a+d*4,a+[0,10,9],a+[-3,22,16],a+[-26,24,17]] if flach_ else [a+d*4,a+[0,14,14],a+[-2,24,58],a+[-26,24,78]];p.add(tube(vh+[q*[-1,1,1] for q in vh[::-1]],7,16,fil=[0,6,7,0,0,7,6,0] if flach_ else [0,14,18,0,0,18,14,0]),'chrom');hh=[b-d*4,b+d*34+[0,-6,0],b+[-2,-54,46],b+[-26,-34,64]];p.add(tube(hh+[q*[-1,1,1] for q in hh[::-1]],7,16,fil=[0,18,18,0,0,18,18,0]),'chrom')
    for x in(-26,26):p.add(tube([V3([x,a[1]+24,a[2]+17]),V3([x,a[1]-24,a[2]+14]),V3([x,-846,663]),V3([x,b[1]-34,b[2]+64])] if flach_ else [V3([x,a[1]+20,a[2]+66]),V3([x,a[1]-24,a[2]+22]),V3([x,-846,663]),V3([x,b[1]-34,b[2]+64])],4.2,10,fil=[0,26,40,0]),'chrom')
    for t in(.14,.62):c=a+(b-a)*t;p.add(sweep(np.stack([V3([-56,c[1],c[2]])+n*8,V3([56,c[1],c[2]])+n*8]),rrect(3,20,1.2,30),up=(0,1,0)),'chrom')
    return p
TL=V3([0,-931,507.]);KM=V3([0,-935,328.])      # Schild haengt ganz unter der Rueckleuchte (Unterkante 456, Schild klein bis KM+116)
@abschnitt
def leuchtenkasten(q=0):
    """lackierter Kasten auf dem Kotfluegel, traegt die Rueckleuchte"""
    def fn(x,y,z):t=np.clip((-931-y)/-70,0,1.2);return np.maximum(s_box(x,y,z,(0,-893,507),(47-3*t,38.5,52-2*t),8),-(heck_f(x,y,z,False)+3))
    return P((sdf_geo(fn,(-52,-934,450),(52,-850,564),2.4,tris=1500),'lack2',None))
def ruecklicht():
    """eckige Rueckleuchte, zwei Felder"""
    p=P();o=fillet([(-46,-51),(46,-51),(46,51),(-46,51)],9,20,True);p.add(ext(o,-3,3,.8),'schwarz')
    for z0,z1 in((-50,-1),(1,50)):
        q=fillet([(-44.5,z0),(44.5,z0),(44.5,z1),(-44.5,z1)],[8 if z0<-9 else 1.5]*2+[8 if z1>9 else 1.5]*2,20,True);p.add(cover(q,[(0,2),(0,36),(1.6,42),(5,45),(11,45.6)],0,False),'licht_hinten')
        for x in range(-32,33,8):p.add(ext(rrect(2,z1-z0-16,.9,20,(x,(z0+z1)/2)),45.2,46.6,.5,k=1),'licht_hinten')
    for x in(-36,36):p+=bolt(4,7,1.6,washer=False,typ='slot').xf(t=(x,0,45.6))
    return p.xf(aim((0,-1,0),(0,0,1)),TL)
def kennzeichen_arm():
    p=P();p.add(ext(rrect(64,92,8),0,2.4,.8,k=1).xf(aim((0,-1,.02),(0,0,1)),KM+[0,3,0]),'schwarz')
    for z in(-28,28):p.add(tube([KM+[0,2,z],KM+[0,26,z]],6,12),'schwarz');p+=bolt(5,9,3).xf(aim((0,-1,0)),KM+[0,.4,z])
    return p
def zuendkabel(weg=((-22,206,604),(-31,262,630),(-34,318,668))):
    return P((tube(spline([V3(q) for q in((-11,168,545),(-11,159,566),*weg)],34),3.6,8,caps=None),'gummi',None))
def haltegriff():
    """verchromter Haltebuegel links: Koerper -> oberer Federbeinbolzen"""
    p=P();y,z=-336,628;x=float(S.surf_x(heck_f,y,z,10,120)[0]);p.add(tube([V3([-x-3,y,z]),V3([-x-20,y-6,z+4]),V3([-118,y-28,z+6]),V3([-120,FO[1]+22,FO[2]-4]),V3([-117,FO[1]+2,FO[2]])],6,14,fil=[0,12,16,30,0]),'chrom');p.add(lathe([(0,-2),(13,-2),(13,1.6),(9,3.4),(0,3.4)],28,.8).xf(aim((-1,0,.1)),(-x,y,z)),'chrom');p+=bolt(6,10,4).xf(aim((-1,0,.1)),(-x-8,y+7,z-8));return p
# ================================================================ Lenker: Schale wie Schwalbe, aber flacher nach hinten gezogen (Fotos: Enden 9 cm weiter vorn)
_ls=glatt([0,40,118,192,260,310,360],[0,0,18,55,77,92,107]);GI=Q.GI+[0,float(_ls(190)),0];GO=unit((-132,-21,18.))
def lenker(kind):
    """-> P, Griffanfang innen links, Richtung, Rahmen (wie moped_schwalbe.lenker; andere Lenker von dort)"""
    if kind!='stock':return Q.lenker(kind)
    p=P();h=[Q.BC+V3([x,y+float(_ls(-x)),z]) for x,y,z in((0,0,0),(-60,-4,4),(-118,-32,13),(-192,-101,24))]+[GI+GO*134];BC=Q.BC;p.add(tube(fillet([q*[-1,1,1] for q in h[:0:-1]]+h,[0,70,60,60,0,60,60,70,0],10),11,18),'chrom');M,t=bar_frame(GI,GO,unit((0,1,-.24)));p+=(lever('schwarz',1.0)+switch_left()).xf(M,t)+(lever('schwarz',1.0)+throttle_right()).xf(M,t).mir()
    p.add(tube([achse(880),achse(952)],[(0,17),(1,17)],26),'schwarz');p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,BC[1],BC[2]-3),(30,17,19),5),s_cap(x,y,z,achse(940),(0,BC[1]+4,BC[2]-16),18,19),9),(-34,BC[1]-22,915),(34,BC[1]+40,BC[2]+20),2.6,tris=600),'schwarz')
    for g,m,b in Q.schale().it:                                                 # Schale mitziehen, Normalen passend kippen
        X=np.abs(g.V[:,0]);V=g.V+np.stack([X*0,_ls(X),X*0],1);N=None
        if g.N is not None:N=g.N.copy();N[...,0]-=((_ls(X+.5)-_ls(X-.5))*np.sign(g.V[:,0]))*g.N[...,1] if g.N.ndim==2 else ((_ls(X+.5)-_ls(X-.5))*np.sign(g.V[:,0]))[g.T]*g.N[...,1];N/=np.linalg.norm(N,axis=-1,keepdims=True)
        p.add(Geo(V,g.T,g.uv if hasattr(g,'uv') else None,N) if m=='lack2' else g,m,b)
    mi=V3([-1,1,1.]);a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1]
    for q,w,x in((a,d,-16),(a*mi,d*mi,20)):e=V3([x,248,896]);p.add(tube(spline([q,q+w*14,q*[.62,1,1]+w*20+[0,14,-2],V3([x*2.6,254,932]),e,e+[0,-6,-26]],34),2.9,8,caps=None),'gummi')
    T_=(t+M@THR_CABLE[0])*mi;w=(M@THR_CABLE[1])*mi;p.add(tube(spline([T_,T_+w*14,V3([T_[0]*.52,240,940]),V3([34,244,900]),V3([32,232,872])],30),2.7,8,caps=None),'gummi');return p,GI,GO,M,t
def blinker_(s):return ochsenauge().xf(aim(GO*[-s,1,1],(0,1,0)),(GI+GO*150)*[-s,1,1])
# ================================================================ Kleinteile: Hebel, Pedale, Spiegel, Rasten
WS=V3([0,-102,308.]);_sw=V3([0,*(S.SW+S.EN[1:])])                                 # Kick-/Schaltwelle
def kickstarter():return S.kickstarter(_sw).xf(t=-_sw).xf(rotm((1,0,0),6.5),WS+[-3,0,0])
def schalthebel():return S.gearlever(_sw).xf(t=WS-_sw+[-1,0,0])
def bremspedal():
    p=P();o=V3([96,-172,238]);p.add(tube([o+[4,6,-2],V3([112,-150,230]),V3([128,-104,232]),V3([146,-56,244]),V3([150,-26,262])],[(0,9),(.6,7.4),(1,6.6)],14,fil=[0,20,30,26,0]),'lack');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(150,-12,269),(17,16,4),2.5),(130,-32,262),(170,8,276),1.8,tris=320),'lack')
    for i in range(5):p.add(ext(rrect(29,2.4,.8),0,1.8,.4,k=1).xf(t=(150,-24+i*6,272.6)),'gummi')
    p.add(rev([(9,-36),(14,-36),(14,10),(9,10)],20).xf(AX,o),'lack');p.add(tube([o+[-24,0,0],o+[-26,4,-34],o+[-20,-60,-46],V3([92,-552,222])],3,8,fil=14),'stahl');p.add(spring(o+[-18,-6,-28],o+[-24,-34,40],6,1.3,10,6,10),'stahl');return p
def staender():
    q=S.mainstand();r=P(*q.it[:1]);h=P(*q.it[1:]);return (r+h.mir()).xf(t=(0,-62,0))
def soziusraste(s):
    """Beifahrerraste am Schwingenrohr (schwingt mit), Fahrlage"""
    p=P();h=V3([s*82,-452,285]);p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,h+[s*2,0,0],(17,13,20),4),-s_box(x,y,z,h,(11,40,16),6),1),h-[24,16,24],h+[24,16,24],2.,tris=700),'stahl');p+=onx(bolt(8,13,6),h+[s*19,0,8],s);p+=footpeg(78).xf(aim((s,0,.03)),h+[s*17,0,-4]);return p
def spiegel():
    """eckiger Rueckspiegel links; lokal: Fuss = Ursprung, Stange hoch, Glas nach -y"""
    p=P(*mirror_round().it[:2]);c=V3([-74,8,156]);M=aim((.10,-1,-.06));o=fillet([(-59,-37),(59,-37),(62,0),(59,37),(-59,37),(-62,0)],[13,13,80,13,13,80],14,True);p.add(cover(o,[(9,-15),(3,-12),(0,-4),(0,4.5),(.8,6),(2.4,6)],0,True).xf(M,c),'plastik');p.add(cap(inset(ccw(o),2.6),6.0).xf(M,c),'spiegel');return p
def federbein(L,x,huelle='lack2'):
    """hinteres Federbein mit glatter Huelse, Paar; Achse z, oberes Auge 0 -> dict(o,u,f,zf)"""
    o=P();u=P();f=P();o.add(rev(fillet([(17,-L*.56),(22,-L*.56),(23,-L*.555),(23,-26),(19,-17),(9,-12),(0,-12)],[.4,.8,.8,9,6,3,0],20),40),huelle);o.add(rev([(21,-L*.555),(21,-30)],30).flip(),'plastik');u.add(lathe([(0,-L+10),(13,-L+10),(16,-L+16),(17,-L*.60),(17,-L*.40),(0,-L*.40)],34,1),'schwarz' if huelle!='chrom' else 'schwarz');u.add(lathe([(17.1,-L*.92),(19.2,-L*.92),(19.2,-L*.875),(17.1,-L*.875)],32,.8),'stahl');zf=(-30,-L*.52);f.add(spring((0,0,zf[1]),(0,0,zf[0]),18.4,2.6,11,7,16),'feder')
    for z,q in((0,o),(-L,u)):q.add(lathe([(7,-13),(13.5,-13),(13.5,13),(7,13)],26,1).xf(AX,(0,0,z)),huelle if z==0 else 'schwarz');q.add(rev([(4.8,-14),(10,-14),(10,14),(4.8,14)],20).xf(AX,(0,0,z)),'gummi')
    def paar(p,z=None):
        r=P()
        for s in(1,-1):
            r+=p.xf(t=(s*x,0,0))
            if z is not None:r+=onx(P((lathe([(0,0),(11,0),(11,2),(8.6,3),(8.6,8),(6,12),(0,13.4)],24,.8),'chrom',None)),(s*(x+14),0,z),s)
        return r
    return dict(o=paar(o,0),u=paar(u,-L),f=paar(f),zf=zf)
def daempfer_tausch(huelle,FO_,FU_):
    A=FO_*[0,1,1];z=aim(FO_-FU_,(0,1,0))[:,2];L=float(np.linalg.norm(FO_-FU_));R=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);q=federbein(L,FO_[0],huelle);return {'daempfer__stock'+e:(lambda k=k:q[k].xf(R,A)) for e,k in(('','o'),('__u','u'),('__f','f'))}
# ================================================================ Auspuff: Auslass vorn, Kruemmer links herum, Topf links tief
d_=lambda L:[V3(q)+K for q in L];PORT=EN+K+zp(0,64,93);PF=ZF[:,1]
HDR=[PORT-PF*6,PORT+PF*15]+d_([(-14,192,334),(-32,195,294),(-56,183,250),(-84,150,220),(-104,102,207),(-114,48,207)]);FL=HDR[-1]
def halter(art,b,x,r):
    p=P();q=b.p(x)
    if art=='_spule':
        e=V3([-88,-262,246]);p.add(tube([V3([-60,-226,242]),e+[0,12,0]],7,10),'schwarz');p.add(tube([e+[0,12,0],e+[0,-52,4]],15,18,bev=2),'schwarz');return p,e+[0,-54,4],V3([0,-1,.05])
    s=1 if q[0]>0 else -1;y=float(np.clip(q[1]+10,-478,-240));o=V3([s*88,y,219.]);p.add(tube([q+[-s*4,0,r-3] if q[2]+r<o[2]+4 else q+[-s*(r-3),0,2],q*[1,.5,.5]+o*[0,.5,.5]+[-s*(r*.7 if q[2]+r>o[2]+4 else 0),0,0],o+[s*9,0,0]],6,10,fil=12),'schwarz');p+=onx(bolt(8,13,6),o+[s*10,0,0],s);return p
_l=lambda q:V3(q)*[-1,1,1];_st=d_([(-120,-90,210),(-125,-252,215),(-128,-540,216),(-128,-815,217)])
WEGE={'stock':[FL]+_st,'doppel':[FL]+_st,'_links':[(126,-104,166),(126,-190,176)]+[_l(q) for q in _st[1:]],'_bruecke':[(-114,6,186),(-106,-58,176),(-82,-92,168),(0,-100,164),(84,-104,163),(112,-98,164),(126,-106,166)],
'sport':[FL]+d_([(-120,-110,206),(-128,-330,218),(-134,-620,250),(-136,-850,288)]),'resonanz':[FL]+d_([(-120,-110,204),(-131,-300,214),(-134,-470,226),(-134,-640,240),(-134,-900,266)]),'titan':[FL]+d_([(-120,-110,204),(-132,-300,216),(-137,-470,228),(-138,-640,246),(-138,-905,288)]),
'kurz':[FL]+d_([(-116,-60,204),(-124,-150,200),(-134,-300,204),(-140,-420,214)]),'flammen':[FL]+d_([(-118,-100,205),(-128,-280,210),(-138,-450,226),(-150,-620,262)])}
ABGAS=AP.Abgas(HDR,AP.raus(WEGE,{'': 8, 'stock': 2, 'leer': 2, 'doppel': 2, 'gp': 20, 'gp130': 20, 'resonanz': 12, 'reso2': 11, 'titan': 12, '_links': 5}),halter,PORT)
# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    t=dict(tausch or {});FO_=t.pop('FO',FO);FU_=t.pop('FU',FU);H_=t.pop('huelse','lack2');B=Bau(only,t);k=lambda f:(lambda:f().xf(t=K));nd=lambda n,e,f=None,o=(0,0,0),R=None:B.node(n,e,k(f) if f else None,V3(o,float)+K,R);ca=V3([0,-68,144.])
    B.bloecke('frame',{'heck':k(heck),'griff':k(haltegriff),'kabel':k(zuendkabel),'lampe':k(lampengehaeuse),'tank':k(lambda:tank_bild()[0]),'rahmen':k(rahmen),'deckel_l':k(lambda:deckel(-1)),'deckel_r':k(lambda:deckel(1)),'motor':k(motor),'leuchtenkasten':k(leuchtenkasten),'zusatz':None})
    nd('frame_bilder','frame',lambda:tank_bild()[1])                                # Blechfelder mit Abziehbild (zweiter UV-Satz)
    for v in('stock','60'):B.tausch.setdefault('zylinder__'+v,lambda:zylinder().xf(t=EN+K))
    for v in('stock','19','21','28'):B.tausch.setdefault('vergaser__'+v,lambda v=v:(manifold()+carb(v).xf(rotm((0,1,0),122),ca)).xf(t=EN+K))
    B.tausch.setdefault('luftfilter__sport',lambda:cone_filter().xf(S=.86).xf(rotm((1,0,0),4),(ca[0],ca[1]-32,ca[2]-10)).xf(t=EN+K).re());B.motor(EN+K,zylinder_=('stock','60','70','90','125'))
    nd('luftfilter__stock','frame',lambda:P((tube([EN+ca+[0,-34,0],EN+ca+[2,-80,-4],V3([6,-140,452])],[(0,19),(.3,22),(1,24)],22,fil=50),'gummi',None)))
    B.abgas(ABGAS)
    for v,f in(('stock',bank),('hoecker',lambda:bank_v('hoecker')),('lang',lambda:bank_v('lang'))):nd('sitzbank__'+v,'frame',f)
    nd('extra__nitro','frame',lambda:nitro().xf(aim((-1,0,0),(0,-.4,1)),(150,-868,694))+P(*[(tube([(x,-866,684),(x*.74,-862,634)],7,12),'schwarz',None) for x in(-70,70)]))
    nd('extra__rakete','frame',lambda:rocket().xf(aim((0,.2,.98),(0,1,0)),(0,-1012,672),.9)+P(*[(tube([(x*.5,-1004,690),(x,-976,592),(x,-900,560)],6.5,12,fil=20),'schwarz',None) for x in(-52,52)]))
    nd('unterlicht__led','frame',lambda:ledstrip([(64,120,250),(74,0,246),(66,-190,238)]).both())
    for n,f in daempfer_tausch(H_,FO_+K,FU_+K).items():B.tausch.setdefault(n,f)
    B.federbeine(FO_+K,FU_+K)
    nd('gepaeck__stock','frame',gepaeck,(0,-860,630));nd('ruecklicht__stock','frame',ruecklicht,TL);nd('kennzeichen__stock__arm','frame',kennzeichen_arm,KM);nd('scheinwerfer__stock','frame',lambda:scheinwerfer('stock'),LC);nd('scheinwerfer__led','frame',lambda:scheinwerfer('led'),LC)
    nd('tacho__stock','frame',lambda:speedo_pod().xf(S=(SPS,SPS,SPS)).xf(aim(SPN,SPU),SPC),SPC)
    for q,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+q,'frame',lambda s=s:footpeg(98).xf(aim((s,0,.03)),(s*113,-120,251)),(s*113,-120,251));nd('blinker__stock__v'+q,'steer',lambda s=s:blinker_(s),(GI+GO*150)*[-s,1,1],FR)
    # ---- Lenkung: Kotfluegel und Schwingentraeger drehen mit, Lampe und Hals stehen fest
    ST=achse(880);nd('steer',None,None,ST,FR);KFS=[((a[0],a[1]-6),(b[0],b[1]-6),w) for a,b,w in KF_SCHWALBE]
    def kotfluegel():
        p=kotfluegel_vorn(KFS,80,22)
        for y,z,x in((416,574,67),(303,288,71)):
            for s in(1,-1):p+=gummilager((x-1,y,z),s,16 if z>400 else 14)
        return p
    def kot_kurz():
        """gekuerzter Kotfluegel: Nase und Schuerze abgetrennt, Flanken knapp ueber dem Reifen, Enden rund"""
        A=np.array([[*a,*b,w] for a,b,w in KFS],float);t=np.linspace(0,1,len(A));C=PchipInterpolator(t,A);o=[]
        for q in np.linspace(0,1,13):
            e=C(t[4]+(t[13]-t[4])*q);h=max(1-abs(2*q-1)**3.2,0.)**.5;w=e[4]*(.30+.70*h);b_=e[2:4]-e[:2];o.append((tuple(e[:2]),tuple(e[:2]+b_*(.05+.60*h)),w))
        p=kotfluegel_vorn(o,64,22,.7)
        for s_ in(1,-1):p+=gummilager((66,416,574),s_,16)
        return p
    nd('kotfluegel__stock__v','steer',kotfluegel,ST,FR);nd('kotfluegel__kurz__v','steer',kot_kurz,ST,FR)
    for v in('stock','sport'):nd(f'gabel__{v}__o','steer',lambda v=v:traeger(PV,achse(700),RAKE,DO-[14,0,0]).re(**({'schwarz':'chrom'} if v=='sport' else {})),ST,FR)
    bars={v:lenker(v) for v in('stock','enduro','stummel')};B.benutzt.add('lenker')
    for v,q in bars.items():nd('lenker__'+v,'steer',lambda q=q:q[0],ST,FR)
    for v,q in bars.items():                                                    # Lenkerendenblinker wandern mit dem Lenker (bike_visual._lenker_setzen)
        for c,z in(('l',-1),('r',1)):m=V3([-z,1,1]);B.N.append(Node('anb_blinker_v'+c+('' if v=='stock' else '__'+v),'steer',(q[1]+q[2]*150)*m+K,aim(q[2]*m,(0,1,0))@aim(GO*m,(0,1,0)).T@FR))
    B.haende({v:(q[1]+K,q[2],q[3],q[4]+K) for v,q in bars.items()},'steer',FR);sp=bars['stock'][1]+bars['stock'][3]@V3([14,20,-30.])
    nd('spiegel__stock','steer',lambda:spiegel().xf(t=sp),sp,FR);nd('spiegel__sport','steer',lambda:mirror_sport().xf(t=sp),sp,FR);nd('spiegel__sport__r','steer',lambda:mirror_sport().mir().xf(t=sp*[-1,1,1]),sp*[-1,1,1],FR)
    B.node('fork_lower','steer',None,AF,FR);e=unit(AF-PV-K);RS=np.stack([V3([1,0,0]),e,np.cross([1,0,0],e)],1);B.node('swing_f','steer',None,PV+K,RS)
    for v in('stock','sport'):B.node(f'gabel__{v}__u','swing_f',lambda v=v:langschwinge(PV+K,AF,versteift=v=='sport').re(schwarz='lack'),PV+K,RS)
    federbeine_vorn(B,DO+K,AF-e*92+np.cross([1,0,0],e)*30+[61,0,0])
    # ---- Raeder, Bremsen, Schwinge mit Beifahrerrasten
    for q,o in(('v',AF),('h',AR)):B.tausch.setdefault('reifen__strasse__'+q,lambda o=o:onx(SV.reifen(),o))      # Marke auf der Flanke gut lesbar
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),30),AF+[33,0,0]);bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0]);kn=EN+K
    B.bloecke('swingarm',{'arm':lambda:schwinge_hinten(PIV+K,AR,FU_+K,(V3([46,kn[1]-150,kn[2]+31]),V3([46,kn[1]-152,kn[2]-22]))).re(schwarz='lack'),'rasten':lambda:soziusraste(1)+soziusraste(-1)},None,PIV+K)
    zug=lambda:P((tube(spline([PV+K+[40,20,-34],PV+K+[52,70,-52],AF+[58,-128,-62],AF+[60,-70,-70],AF+[56,-30,-58]],34),3.2,8,caps=None),'gummi',None))
    for v in('stock','renn'):B.node(f'bremsen__{v}__v','swing_f',lambda v=v:bv(brake_plate(v))+zug(),AF,RS);B.node(f'bremsen__{v}__h','swingarm',lambda v=v:bh(brake_plate(v)),AR)
    B.node('bremsen__scheibe__v','swing_f',lambda:onx(caliper(),(36,0,0)).xf(FR,AF)+zug(),AF,RS);B.node('bremsen__scheibe__h','swingarm',lambda:bh(brake_plate('renn')),AR)
    B.node('wheel_f','swing_f',lambda:onx(hub(),AF),AF);B.rad('v','wheel_f',AF,scheibe=True);B.node('wheel_r','swingarm',lambda:onx(hub(),AR),AR);B.rad('h','wheel_r',AR)
    # ---- Bedienteile
    nd('kickstarter','frame',kickstarter,WS);nd('gear_lever','frame',schalthebel,WS);nd('brake_pedal','frame',bremspedal,(0,-172,238));B.node('kickstand','frame',staender,V3([0,-212,196]))
    # ---- Marker (docs/ARCHITEKTUR.md, ERWEITERUNG 1)
    m={'ik_seat':('frame',(0,-345,801)),'ik_pass_seat':('frame',(0,-642,793)),'fx_rakete':('frame',(0,-1019,642),(0,-.2,-.98),(0,1,0)),'light_head':('frame',LC+[0,16,0],(0,1,-.055)),'light_tail':('frame',TL+[0,-52,0],(0,-1,0)),'cam_fp':('frame',(0,-196,1440),(0,1,-.10)),
       'anb_kennzeichen':('frame',KM),'anb_kennzeichen_gross':('frame',KM+[0,0,-53]),'anb_kennzeichen_seite':('swingarm',AR-K+[-92,0,0]),'anb_ruecklicht':('frame',TL),'anb_gepaeck':('frame',(0,-852,640)),'anb_spoiler':('frame',(0,-842,646)),'anb_extra':('frame',(0,-1000,600)),'anb_deko':('frame',(0,-1010,618)),
       'anb_bug':('frame',(0,70,232)),'anb_buegel':('frame',(0,60,330)),'anb_verkleidung':('steer',(0,262,952)),'anb_verkleidung_rahmen':('frame',(0,320,850)),'anb_tacho':('frame',SPC),'anb_sponsor':('frame',(0,-300,560))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*166,-120,269)),'ik_pass_foot_'+q:('swingarm',(s*140,-452,320)),'ik_pass_hand_'+q:('frame',(s*66,-738,754)),'anb_raste_'+q:('frame',(s*113,-120,251)),'anb_blinker_h'+q:('frame',(s*60,-900,560),(0,-1,0))})
    for n,v in t.items():
        if n in m:m[n]=((v if isinstance(v,tuple) and isinstance(v[0],str) else (m[n][0],v))+m[n][2:]);B.tausch.pop(n,None)       # Marker-Tausch: Fotokoordinaten, wahlweise (Eltern,Ort)
    B.marken({n:(w[0],V3(w[1],float)+K,*w[2:]) for n,w in m.items()})
    for n,e_ in(('speedo','frame'),('speedo_nadel','speedo')):nd(n,e_,(lambda:zeiger().xf(S=(SPS,SPS,SPS)).xf(np.stack([np.cross(SPU,SPN),SPU,SPN],1),SPC)) if n!='speedo' else None,SPC,dirR(SPU,SPN))
    return B.fertig()
ANSICHT={'seite':dict(cam=(6.5,0,.75),look=(0,-.05,.55),lens=105),'seitel':dict(cam=(-6.5,0,.75),look=(0,-.05,.55),lens=105),'vl':dict(cam=(-1.45,2.0,1.05),look=(-.02,.16,.58),lens=58),'nah':dict(cam=(-1.1,1.15,1.05),look=(0,.24,.72),lens=58),'heckn':dict(cam=(-1.15,-1.5,.95),look=(0,-.62,.52),lens=58),'oben':dict(cam=(-.02,-.35,1.95),look=(0,.12,.8),lens=48),'front':dict(cam=(-.5,3.4,.95),look=(0,.3,.58),lens=70)}
def backen(name,build,ansicht,bilder):
    """Kommandozeile; beim echten Backen wird das Abziehbild mitgemalt, damit Bild und Modell immer zusammenpassen"""
    if '--dekor' in sys.argv:return bilder()
    hauptprogramm(name,build,ansicht);aus=[x[6:] for x in sys.argv if x.startswith('--aus=')]
    if not any(x.startswith(('--bild','--loecher')) for x in sys.argv):bilder(aus[0].replace('.glb','_dekor.png') if aus else None)
if __name__=='__main__':backen('star',build,ANSICHT,bilder)
