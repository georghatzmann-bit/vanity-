#!/usr/bin/env python3
"""SIMSON SR50 (Roller, 12 Zoll) – nach Fotos beider Seiten, Kamera ueber Radstand und Raeder eingemessen. Alle Masse in Fahrlage, mm, x rechts, y vorn, z oben.
  python3 blender/moped_sr50.py [--bild=v34,heck] [--v=slot:variante] [--teile=frame] [--loecher]     (Schalter: moped_bau.hauptprogramm)
Raeder: moped_sr50_rad.py · Schriften (Formen, Abziehbild, eigene UV2-Felder): moped_sr50_tex.py · Motor, Gabel, Federbeine, Armaturen, Abgas: gemeinsame Bausteine
Aufbau: Beinschild mit zwei Buegen und Lenkkopf in der Mitte, Knieblech, Pressblech-Seiten mit umlaufender Sicke und Motorfenster, Trittbretter
(= Rasten in Serie), weisser Seitenkasten unter der Bank, Lampe/Armaturenbrett/Hupenkasten drehen mit dem Lenker, Schutzblech hinten sitzt auf der Schwinge."""
import os,sys
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_vogel import *
import moped_s51 as S
import moped_auspuff as AP
from moped_sr50_rad import *
import moped_sr50_tex as SX
WB=625.;ZA=226.;AF=V3([0,WB,ZA]);AR=V3([0,-WB,ZA]);RAKE=28.5
_ABS=open(os.path.abspath(__file__),encoding='utf8').read().split('\n# =====');_SXH=hashlib.md5(open(SX.__file__,'rb').read()).hexdigest()
def abschnitt(f):
    """wie @cached, aber neu gebaut, sobald sich der ganze Datei-Abschnitt (zwischen zwei # =====-Zeilen) oder moped_vogel.py aendert"""
    s=next(t for t in _ABS if '\ndef '+f.__name__+'(' in t);k=hashlib.md5((_ABS[0]+s+(_SXH if 'SX.' in s else '')).encode()).hexdigest()+QV;g=cached(f);return lambda *a:g(*a,q=k)
FR=V3([[1,0,0],[0,math.cos(rad(RAKE)),-math.sin(rad(RAKE))],[0,math.sin(rad(RAKE)),math.cos(rad(RAKE))]])
def fp(x,y,z):return AF+FR@V3([x,y,z],float)
def fk(p):return p.xf(FR,AF)
def gz(z):return (z-ZA+OFF*math.sin(rad(RAKE)))/math.cos(rad(RAKE))                # Hoehe -> Weg auf der Lenkachse
achse=lambda z:fp(0,-OFF,gz(z))                                                   # Punkt der Lenkachse in Hoehe z
ST=fp(0,-OFF,595);EN=V3([0,-76,238.]);DE=EN-S.EN                                 # Ursprung Lenkung; Kurbelwelle; Versatz fuer Teile aus der S51
PIV=V3([0,-322,262.]);FO=V3([122,-474,592.]);FU=V3([122,-525,275.])               # Schwingenlager, Federbeinaugen
M_=V3([-1,1,1.])
def teile_ab(g,F):
    """Netz entlang der Kurven F teilen -> (Feld mit allen F<0, Rest). Beide haben am Schnitt dieselben Punkte und Normalen: keine Naht, kein Flimmern"""
    for f in F:g=randreihe(g,f,0.)
    c=g.V[g.T].mean(1);m=np.all([np.asarray(f(c))<0 for f in F],0);q=lambda w:Geo(g.V,g.T[w],None,None if g.N is None else g.N[w]);return q(m),q(~m)
def aufsetzen(g,f,h=0.,schritt=9.5):
    """erhabene Schrift (x Leserichtung, y hoch, z Hoehe) Punkt fuer Punkt auf eine gewoelbte Flaeche f(x,y) -> (n,3) legen. Deckflaeche bekommt die Normalen der Flaeche (spiegelt ruhig), Flanken bleiben scharf"""
    for x0 in np.arange(g.V[:,0].min()+schritt/2,g.V[:,0].max()-1,schritt):g=randreihe(g,lambda V:V[:,0]-x0,0.);g.N=None
    fn=lambda P:(lambda n:n/(np.linalg.norm(n,axis=1,keepdims=True)+1e-12))(np.cross(P[:,1]-P[:,0],P[:,2]-P[:,0]))
    x,y=g.V[:,0],g.V[:,1];n=np.cross(f(x+1,y)-f(x-1,y),f(x,y+1)-f(x,y-1));n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-12;V=f(x,y)+n*(g.V[:,2:3]+h);oben=fn(g.V[g.T])[:,2]>.9;N=np.repeat(fn(V[g.T])[:,None],3,1);N[oben]=n[g.T][oben];return Geo(V,g.T,None,N)
def uv_wort(V,N):
    """"simson" auf den Seitenblechen (ebenes Feld): links Rauten hinter dem Wort, rechts davor; beide Seiten lesbar. Wort y -122..-240, Grundlinie z 387"""
    r=V[:,0]>0;return np.where(r[:,None],SX.uv('rechts',V[:,1]+240.7,V[:,2]-387),SX.uv('links',-122-V[:,1],V[:,2]-387))
WF=[lambda V:-272.4-V[:,1],lambda V:V[:,1]+118.8,lambda V:377-V[:,2],lambda V:V[:,2]-419]
# ================================================================ Beinschild: zwei gewoelbte Buege, dazwischen der Kanal fuer Gabel und Lenkkopf
_yk=glatt([240,255,284,327,388,443,500,560,620,684,746,800,815],[156,172,197,232,275,296,303,296,278,254,236,227,224])      # Kante (Keder)
_ym=glatt([240,255,284,327,388,443,500,560,620,684,746,800,815],[180,202,240,282,315,330,338,335,320,295,269,249,243])      # Scheitel der Buege
_yc=glatt([240,255,284,327,388,443,500,560,620,684,746,800,815],[162,180,210,243,271,284,289,283,267,245,222,202,196])      # Kanal
def _reihe(z):
    """halber waagerechter Schnitt. Kanal, Wand, weicher Knick bei |x| = 142, dahinter ein fast ebenes Feld bis zur Kante (Fotos w22, w20: die Folie liegt dort glatt auf)"""
    k,m,c=float(_yk(z)),float(_ym(z)),float(_yc(z));d=m-c;s1=.23*d/30.;s2=(m-k)/95.;kr=5.*min(1.,s2/.3);r=[(0,c),(30,c),(58,c+.05*d),(84,c+.36*d),(112,c+.77*d)]
    for x in(127,135,142,149,157,178,200,219):
        a=m-s1*(142-x);b=m-s2*(x-142)+1.2*math.sin(math.pi*min(1,max(0,(x-142)/95.)));q=min(a,b)-max(kr-abs(a-b),0)**2/(4*kr);r.append((x,q))
    return r+[(235,k+.4),(247,k-.15*(m-k)-1.5)]
_EB={z:_reihe(z) for z in(240,255,284,327,388,443,500,560,620,684,746,800,815)};SCH=Beinschild(_EB,ns=42,nz=38);SCHR=Beinschild(_EB,ns=26,nz=22)
UMR=fillet([(-90,251),(234,251),(234.5,330),(235,640),(233,803),(146,803),(92,776),(43,768),(-90,768)],[0,36,300,300,58,50,60,40,0],7,True)      # halbe Vorderansicht (|x|, z)
KUEHL=fillet([(-90,352),(47,352),(50,470),(43,506),(-90,506)],[0,16,60,18,0],8,True)                                               # Luftoeffnung vor dem Zylinder
MF=fillet([(-90,330),(67,330),(67,553),(-90,553)],[0,10,16,0],6,True)                                                                # gepraegtes Mittelfeld um die Luftoeffnung, darueber "simson"
# Folie "SR 50" (nur fahrzeuglinks, wie auf allen Fotos): rechte Folienkante 6 mm vor dem Keder, Unterkante z = 560. Gemessen wird auf dem Blech: u Bogenlaenge quer, v Bogenlaenge hoch
_ZT=np.linspace(500,700,401);_VT=SCH.punkt(np.full(401,-215.),_ZT);_VT=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(_VT,axis=0),axis=1))]);_VT-=np.interp(560,_ZT,_VT);B0=float(np.interp(600,SCH._tafel()[4],SCH._tafel()[5]))-20.5-92.5
def folie(V):return -SCH.bogen(V)[0]-B0,np.interp(V[:,2],_ZT,_VT)
def uv_folie(V,N):return SX.uv('typ',*folie(V))
FOL=[lambda V:2.4-folie(V)[0],lambda V:folie(V)[0]-92.6,lambda V:-1.6-folie(V)[1],lambda V:folie(V)[1]-77.6]
@abschnitt
def schild(q=0):
    X=lambda V:np.abs(V[:,0]);aus=lambda V:s_poly(X(V),V[:,2],UMR);kue=lambda V:-s_poly(X(V),V[:,2],KUEHL)
    g=SCH.haut();mf=lambda V:s_poly(X(V),V[:,2],MF)
    for r in(-2.6,-.9,.9,2.6):g=randreihe(g,lambda V:mf(V)-r,0.)
    hf=lambda V:1.7*(1-sstep(-2.2,2.2,mf(V)));e=.3;V=g.V;N=g.N;W=V[g.T].reshape(-1,3);gx=(hf(W+[e,0,0])-hf(W-[e,0,0]))/(2*e);gz_=(hf(W+[0,0,e])-hf(W-[0,0,e]))/(2*e);n=N.reshape(-1,3);n=n/np.maximum(n[:,1:2],.05)-np.stack([gx,0*gx,gz_],1);n/=np.linalg.norm(n,axis=1,keepdims=True);g=Geo(V+hf(V)[:,None]*[0,1.,0],g.T,None,n.reshape(-1,3,3))
    g=schneide(schneide(g,aus),kue);fl,rest=teile_ab(g,FOL);p=P();p.add(rest,'lack');p.add(fl,'lack',dict(uv2=uv_folie));p.add(schneide(schneide(SCHR.haut(-2.6).flip(),aus),kue),'lack');rand=lambda V:(X(V)>46)&(np.abs(aus(V))<4)
    p+=rollrand(g,3.3,6,12.,wo=rand,mat='gummi');p+=rollrand(g,2.4,5,12.,wo=lambda V:~rand(V));p.add(aufsetzen(SX.relief(SX.wort(),.80,1.0),lambda x,y:SCH.punkt(-x,529.5+y),1.7),'lack')
    for z,x in((742,196),(560,207),(330,200)):                                  # Senkschrauben der Buege
        for s in(1,-1):
            y=float(SCH.y(s*x,z));n=unit((-float(SCH.y(s*x+3,z)-SCH.y(s*x-3,z))/6,1,-float(SCH.y(s*x,z+3)-SCH.y(s*x,z-3))/6));p+=bolt(5,11,2.4,typ='slot').xf(aim(n),(s*x,y,z))
    return p
# ================================================================ Lenkkopf: Blechkasten um das Steuerrohr, laeuft unten in den Kanal aus
LK=fillet([(-17,694),(-128,692),(-160,560),(-150,452),(-126,452),(-96,520),(-80,566),(-19,566)],[10,0,0,0,30,40,14,10],10,True)
@abschnitt
def lenkkopf(q=0):
    def fn(x,y,z):
        dy=y-WB;dz=z-ZA;c,s=FR[1,1],FR[2,1];u=dy*c+dz*s;w=-dy*s+dz*c;b=47-6*sstep(-60,-17,u)+10*sstep(560,470,w);return smax(s_poly(u,w,LK),np.abs(x)-b,13)
    p=P();p.add(sdf_geo(lambda x,y,z:smax(fn(x,y,z),(float(0)+_yc(z)-8)-y,1),(-70,150,560),(70,345,860),2.8,tris=1100),'lack')
    a=fp(0,-OFF,0);d=FR[:,2]
    for z0,z1,r in((700,709,33),(560,570,31)):p.add(lathe([(18,z0),(r-1,z0),(r,z0+2),(r,z1-2),(r-2,z1),(18,z1)],40,1).xf(FR,a),'schwarz')
    p.add(tube([a+d*545,a+d*572],24,28),'schwarz')
    for s in(1,-1):p+=bolt(8,14,5).xf(aim((s,0,0)),V3([s*46.5,*fp(0,-88,640)[1:]]))
    return p
# ================================================================ Knieblech (Kunststoff) und Gummimatte
KB=fillet([(187,792),(158,790),(192,690),(196,640),(183,549),(179,478),(179,436),(262,436),(300,570),(290,620)],[9,8,50,70,80,12,0,0,30,20],10,True)
@abschnitt
def knieblech(q=0):
    def fn(x,y,z):
        X=np.abs(x);w=1-sstep(74,98,X);d=s_poly(y-13*w*sstep(792,740,z),z,KB);d=smax(d,X-117+5*sstep(700,792,z),9);g=_yc(z)+(_ym(z)-_yc(z))*.72*sstep(64,112,X)-7;return smax(d,(y-g)*.9,1.)
    p=P();p.add(sdf_geo(fn,(-122,150,430),(122,304,800),3.0,tris=2400),'plastik')
    for s in(1,-1):
        for z in(752,470):
            y=np.interp(z,[440,478,549,640,690,790],[179,179,183,196,192,158]);p+=bolt(5,11,2.6,typ='slot').xf(aim((0,-1,.12 if z>600 else 0)),(s*104,float(y)-.4,z))
    # Taschenhaken
    h=V3([0,175,752]);p.add(ext(rrect(30,34,7),-2,3,1.2).xf(aim((0,-1,.2)),h+[0,-2,0]),'schwarz');p.add(tube([h+[0,-3,6],h+[0,-20,2],h+[0,-31,8],h+[0,-34,24]],[(0,6),(.6,5),(1,4.4)],14,fil=[0,10,10,0],caps='round'),'schwarz');return p
MT=fillet([(184,521),(178,524),(143,499),(-101,499),(-120,525),(-126,526),(-151,494),(-104,440),(152,440),(180,440)],[2,3,16,14,3,3,6,6,0,0],10,True)
@abschnitt
def matte(q=0):
    p=P();p.add(sdf_geo(lambda x,y,z:smax(s_poly(y,z,MT),np.abs(x)-119,5),(-124,-156,436),(124,190,530),2.8,tris=1500),'gummi')
    rip=V3([(-6.4,0),(-4.8,3.0),(4.8,3.0),(6.4,0)]);
    for y in np.arange(-88,136,20.4):p.add(ext(rip,-111,111,1.0,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,y,498.8)),'gummi')
    for a,b in(((143,499),(180,522)),((-101,499),(-122,524))):                  # Schraegen vorn und hinten
        a=V3(a);b=V3(b);t=unit(b-a);n=V3([-t[1],t[0]]);n=n if n[1]>0 else -n
        for k in(.36,.80):c=a+(b-a)*k;M=np.stack([V3([0,t[0],t[1]]),V3([0,n[0],n[1]]),V3([1.,0,0])],1);M=M if np.linalg.det(M)>0 else M*[1,1,-1];p.add(ext(rip*[.7,.9],-111,111,.8,k=1).xf(M,(0,c[0]-n[0]*.3,c[1]-n[1]*.3)),'gummi')
    for s in(1,-1):
        for y in np.arange(-88,136,20.4):p.add(ext(V3([(-5.6,-46),(5.6,-46),(5.6,-2),(-5.6,-2)]),0,2.0,.7,k=1).xf(V3([[0,0,s],[s,0,0],[0,1.,0]]),(s*118.4,y,498)),'gummi')
    return p
# ================================================================ Seitenbleche: umlaufende Sicke, Motorfenster, hinterer Holm
_ks=lambda z:float(SCH.y(124.,z))-5
SE=fillet([(196,304),(_ks(304)-3,300),(_ks(340),340),(_ks(390),390),(_ks(446),446),(-104,446),(-132,466),(-158,479),(-177,473),(-218,466),(-257,474),(-295,507),(-366,588),(-376,611),(-498,615),(-509,603),(-503,583),(-462,577),(-324,397),(-328,331),(-329,214),(-264,214),(-264,300),(-262,336),(-236,361),(176,361),(196,350)],
 [3,8,60,60,6,10,14,14,20,40,40,40,14,8,12,8,10,30,40,20,8,10,60,26,30,14,10],8,True)
SW_=spline([(206,409),(100,409),(-40,409),(-150,410),(-215,421),(-275,453),(-330,503),(-385,560),(-440,616),(-470,646)],260);_sl=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(SW_,axis=0),axis=1))]);_sl/=_sl[-1]
def sicke_d(y,z):
    """Abstand zur Mittellinie der Sicke und Lage laengs (0 vorn .. 1 hinten)"""
    y,z=np.broadcast_arrays(np.asarray(y,float),np.asarray(z,float));d=np.full(y.shape,1e9);l=np.zeros(y.shape)
    for i in range(len(SW_)-1):
        a,b=SW_[i],SW_[i+1];e=b-a;t=np.clip(((y-a[0])*e[0]+(z-a[1])*e[1])/(e@e),0,1);q=np.hypot(y-a[0]-e[0]*t,z-a[1]-e[1]*t);m=q<d;d=np.where(m,q,d);l=np.where(m,_sl[i]+(_sl[i+1]-_sl[i])*t,l)
    return d,l
def sicke_b(l):return 27-6*sstep(.55,1,l)
# erhabenes Feld: oben die Sickenlinie, unten gerade ueber dem Motorfenster; hinten laeuft die Unterkante um die Fensterecke in das Standbein, das Feld bleibt bis zur Hinterkante offen (dort liegt der Schriftzug)
_n=np.gradient(SW_,axis=0);_n=np.stack([_n[:,1],-_n[:,0]],1)/np.linalg.norm(_n,axis=1,keepdims=True);_ob=(SW_+_n*(sicke_b(_sl)-3)[:,None])[6:]
SF=ccw(np.concatenate([_ob,V3([(-520,740),(-640,740),(-640,150)]),fillet([(-640,150),(-287,150),(-285,300),(-279,342),(-240,379),(231,379),(231,434),_ob[0]],[0,0,40,44,40,24,24,0],6)[1:-1]]))
SFG=lambda V:s_poly(V[:,1],V[:,2],SF)
def seite_x(y,z):
    h=7.5*(1-sstep(-6,6,s_poly(y,z,SF)))*sstep(292,350,z)*sstep(-474,-436,y);o=np.where(y>-100,s_poly(y,z,SE),-99.)
    f=5.5*np.clip(1+np.maximum(-s_poly(y,z,FENS),-14)/14.,0,1)**2                 # Blech zieht sich am Fenster nach innen
    return 124+h-f-4.5*sstep(434,447,z)*sstep(-150,-110,y)
FENS=fillet([(196,200),(196,361),(-236,361),(-264,334),(-264,200)],[0,10,30,26,0],10,True)                 # hintere Kante nicht weiter nach vorn: dort laufen Kickstarter und Sportluftfilter durch
@abschnitt
def seitenblech(q=0):
    fn=lambda x,y,z:(x-seite_x(y,z))*.96
    lin=[(lambda V,k=k:SFG(V)-k) for k in(-6.,6.4)]
    lo,hi=(108,-520,208),(140,_ks(446)+22,622);aus=[lambda V:s_poly(V[:,1],V[:,2],SE)];p=blech(fn,lo,hi,aus,h=3.4,tris=1700,innen=0,rand=0,linien=lin,teiler=[lambda V,z=z:V[:,2]-z for z in(595,570,540,510,482,463,425,400,357,333,309,285,262,243,226)]+[lambda V,y=y:V[:,1]-y for y in(-478,-450,-420,-385,-350,-323,-296,-180,-140,140,_ks(446)-22)]);g=p.it[0][0];wf,rest=teile_ab(g,WF);p.it[0]=(rest,'lack',None);p.add(wf,'lack',dict(uv2=uv_wort));p+=rollrand(g,2.5,5,9.,lmin=400)
    g=blech(lambda x,y,z:fn(x,y,z)+2.2,lo,hi,aus,h=5,tris=300,innen=0,rand=0,teiler=[lambda V,z=z:V[:,2]-z for z in(590,550,500,465,425,390,362,345,330,309)]+[lambda V,y=y:V[:,1]-y for y in(-470,-430,-380,-335,-296,-264,-236,-170,-110,140,176,_ks(446)-22)]).it[0][0].flip();p.add(g,'lack');return p
def seiten():
    p=seitenblech();p=p+p.mir()
    for s in(1,-1):
        for y,z in((-218,454),(275,398),(250,330)):p+=bolt(6,12,3,typ='slot').xf(aim((s,0,0)),(s*(float(seite_x(y,z))+.2),y,z))
        p+=bolt(10,17,7).xf(aim((s,0,0)),(s*(float(seite_x(-474,592))+.2),-474,592))
        # Zylinderabdeckung im Motorfenster (Blech, unten nach aussen gekantet)
        o=fillet([(116,-34),(110,18),(92,32),(-58,32),(-72,16),(-72,-34)],[4,14,14,16,14,4],14,True);c=V3([s*112,0 if s<0 else -32,318]);M=V3([[0,0,s],[s,0,0],[0,1.,0]]);p.add(ext(o if s>0 else o[::-1]*[-1,1],-1,1.2,.5,k=1).xf(M if s>0 else V3([[0,0,-1.],[-1,0,0],[0,1,0]]),c),'lack')
        for h in(-20,20):p.add(tube([c+[s*1.6,-58,h],c+[s*1.6,98,h]],2.2,6,caps='round'),'lack')
        p.add(ext(rrect(186,14,2),-1.2,1.2,.5,k=1).xf(V3([[0,1.,0],[1,0,0],[0,0,-1]]),c+[s*6,21,-34]),'lack')
        for y in(-60,102):p+=bolt(6,11,3,typ='slot').xf(aim((s,0,0)),c+[s*1.4,y,-6])
    return p
# ================================================================ Seitenkasten (Tank und Werkzeug) in der zweiten Farbe
KO=fillet([(-108,660),(-111,612),(-126,551),(-145,507),(-173,482),(-217,474),(-254,482),(-291,514),(-360,592),(-369,618),(-275,632),(-160,652)],[4,60,60,30,30,40,40,60,16,6,30,30],9,True)
@abschnitt
def kasten(q=0):
    p=P()
    def fn(x,y,z):X=np.abs(x);d=s_poly(y+X*0,z,KO);W=119.5-.00022*(y+225)**2+2.5*np.clip((z-480)/120,0,1);return smax(d+X*X*.00045*sstep(-190,-110,y),X-W,13)
    p.add(sdf_geo(fn,(-126,-376,468),(126,-100,664),3.0,tris=2300),'lack2')
    # Gummiwulst um den Kasten
    k=inset(ccw(KO),-1.6);k=k[k[:,1]<606];k=np.roll(k,-int(np.argmax(np.linalg.norm(np.diff(np.concatenate([k,k[:1]]),axis=0),axis=1)))-1,0)
    for s in(1,-1):p.add(tube(np.stack([np.full(len(k),s*112.),k[:,0],k[:,1]],1),2.4,5,caps='round'),'gummi')
    return p
# ================================================================ Rahmen, Innenteile, Heckbock
def rahmen():
    p=P();m='schwarz';a=achse(690)
    p.add(tube([a+[0,-26,-4],V3([0,262,560]),V3([0,250,470]),V3([0,226,420])],19,20,fil=60),m)
    for s in(1,-1):
        p.add(tube([V3([0,236,452]),V3([s*46,206,398]),V3([s*62,168,330]),V3([s*62,140,224]),V3([s*62,-300,212]),V3([s*66,-318,262]),V3([s*70,-300,420]),V3([s*70,-470,606]),V3([s*70,-520,622]),V3([s*66,-748,640])],13,11,fil=46),m)
        p.add(tube([(s*62,120,222),(s*216,120,272)],9,12),m);p.add(tube([(s*62,-214,212),(s*216,-214,282)],9,12),m);p.add(tube([(s*62,-300,212),(s*124,-300,226)],10,12),m)
        p.add(rev([(7,-46),(16,-46),(17,-45),(17,45),(16,46),(7,46)],18).xf(AX,PIV+[s*62,0,0]),m)
        p.add(tube([FO*[s,1,1]+[-s*16,0,0],V3([s*66,-474,604])],10,14),m);p+=soziusraste(s)
        p.add(tube([V3([s*70,-420,556]),V3([s*70,-318,262])],9,12),m)
    for y in(108,-140,-296):p.add(tube([(-62,y,216),(62,y,216)],11,14),m)
    # Unterfahrschiene mit Gummipuffern (traegt den Motor)
    c=spline([(-28,176,216),(-28,120,204),(-28,-30,170-14),(-28,-190,190-18),(-28,-236,196)],30);p.add(sweep(c,rrect(5,30,2,20),up=(1,0,0)),'stahl');p.add(sweep(c*[-1,1,1],rrect(5,30,2,20),up=(1,0,0)),'stahl')
    for y,z in((172,214),(-232,196)):p.add(rev(fillet([(5,-58),(12,-58),(12,58),(5,58)],2,45),14).xf(AX,(0,y,z)),'gummi');p+=onx(bolt(8,14,6),(58,y,z))+onx(bolt(8,14,6),(-58,y,z),-1)
    return p
def soziusraste(s):
    """hochgeklappte Beifahrerraste, bei bike_visual als fussraster_* beweglich; hier nur der Ausleger"""
    p=P();p.add(tube([V3([s*70,-352,300]),V3([s*92,-420,292]),V3([s*104,-430,294])],10,14,fil=20),'schwarz');return p
def innen():
    """Luftkasten und Spritzwand hinter dem Motor: schliesst den Durchblick unter der Bank"""
    p=P();p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(0,-292,562),(106,104,42),10),(-110,-400,516),(110,-184,608),4,tris=420),'plastik')
    o=fillet([(-468,596),(-440,596),(-330,470),(-318,404),(-322,316),(-316,300),(-332,300),(-338,396),(-352,428)],[4,20,60,40,20,2,2,60,40],10,True);p.add(ext(o,-117,117,1.5,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'plastik')
    for x in(-70,-35,0,35,70):p.add(tube([V3([x,-346,420]),V3([x,-446,572])],3.4,6,caps=None),'plastik')
    p.add(ext(rrect(96,64,8),0,18,3).xf(aim(unit((0,-.80,-.6)),(0,-.6,.8)),(22,-398,476)),'schwarz');return p     # Batteriedeckel
def heck():
    """Heckwanne unter der Bank mit Bankschloss, Haltebock fuer Ruecklicht"""
    p=P();o=fillet([(-512,616),(-520,590),(-600,574),(-690,576),(-742,606),(-768,652),(-744,660),(-690,622)],[6,20,60,60,40,8,8,30],12,True)
    p.add(sdf_geo(lambda x,y,z:smax(s_poly(y,z,o),np.abs(x)-(92-22*sstep(-640,-770,y)*0-20*sstep(640,770,-y)),14),(-98,-776,566),(98,-504,668),3.4,tris=1500),'plastik')
    c=V3([-90,-652,606]);R=aim((-1,0,0));p.add(lathe([(0,-4),(13,-4),(13,3),(11,5),(8,5),(7,3.6),(0,3.6)],30,.8).xf(R,c),'chrom');p.add(ext(rrect(1.6,8,.4),3.4,4.0,.1,k=1).xf(R,c),'schwarz')
    p.add(tube([V3([s*q[0],q[1],q[2]]) for s,Q in((1,[(66,-730,642),(60,-790,640),(40,-812,640)]),(-1,[(40,-812,640),(60,-790,640),(66,-730,642)])) for q in Q],8,14,fil=24),'schwarz')
    p.add(ext(rrect(70,58,8),-2,2,.8).xf(aim((0,-1,0)),TL+[0,3,0]),'schwarz');return p
TL=V3([0,-822,657.])
# ================================================================ Trittbretter: lackierte Wanne, Gummi mit runden Noppen (gleichzeitig Serienrasten)
def _tb():
    x=[127,150,176,200,218];v=[(a,min(268.,float(SCH.y(a,307.))-5)) for a in x];return [*v,(237,214),(238,-292),(208,-338),(127,-338)]
TB=_tb()
@abschnitt
def brett(matte=False,q=0):
    """rechtes Trittbrett: Blechwanne (fest am Rahmen) oder mit matte=True nur die Gummimatte darin (Slot fussrasten)"""
    o=ccw(V3(TB));z0,z1=325.,307.;ya,yb=-338.,262.;p=P()
    def leg(g):V=g.V.copy();V[:,1]+=np.minimum(V[:,2],0)*.95*sstep(110,185,V[:,1]);V[:,2]+=z0+(V[:,1]-ya)*(z1-z0)/(yb-ya);return Geo(V,g.T,g.UV,g.N)
    f=fillet(o,[6,20,20,20,20,24,22,22,6],12,True)
    if not matte:
        i1=inset(f,3.2);p.add(leg(ext(f,-27,0,1.4,[i1],k=2)),'lack');p.add(leg(ext(inset(f,1),-12,-9,.4,k=1)),'lack')
        return p
    m=inset(f,3.8);p.add(leg(ext(m,-9,-2.2,.9,k=1)),'gummi');n=rev([(11.2,-2.4),(11,.1),(9.7,.8),(0,.9)],8)
    for i,y in enumerate(np.arange(ya+17,yb,25.)):
        for j in range(5):
            x=139+j*23.4+(11.7 if i%2 else 0)
            if s_poly(np.array([x]),np.array([y]),m)[0]<-10.8:p.add(leg(n.xf(t=(x,y,0))),'gummi')
    for y in(ya+20,120):p+=bolt(6,12,2.4,typ='slot').xf(t=(134,y,z0+(y-ya)*(z1-z0)/(yb-ya)-1.6))
    return p
def trittbrett_(s,matte=False):p=brett(matte);return p if s>0 else p.mir()
# ================================================================ Sitzbank
BO=fillet([(-88,722),(-93,744),(-128,751),(-300,755),(-450,766),(-600,780),(-700,787),(-752,778),(-787,740),(-797,712),(-782,688),(-738,644),(-690,618),(-560,610),(-434,612),(-253,620),(-150,644),(-103,666)],[14,16,30,200,300,300,90,40,30,20,20,40,60,120,120,90,60,16],10,True)
_bw=glatt([-800,-770,-720,-650,-560,-430,-300,-200,-120,-85],[84,98,114,126,130,129,124,117,107,100])
def bank_f(x,y,z):
    X=np.abs(x);zz=z+X*X*.0011*sstep(700,765,z);e=X*X*(.0016*sstep(-180,-90,y)-.0030*(1-sstep(-800,-690,y)));d=s_poly(y+e,zz,BO);W=_bw(y);return smax(d,(X-W+np.maximum(z-690,0)*.05+np.maximum(668-z,0)*.13)*.98,15+17*sstep(690,770,z)+8*(1-sstep(-790,-700,y)))
def freiraum(g,C,fn,d=5.):
    """Netzpunkte unter einer Naht seitlich wegruecken: sonst backt die Verschattung dort dunkle Dreiecke"""
    from scipy.spatial import cKDTree
    q=np.concatenate([resample(c,max(4,int(np.linalg.norm(np.diff(c,axis=0),axis=1).sum()/1.5))) for c in C]);V=g.V.copy()
    for _ in range(2):a,i=cKDTree(q).query(V);m=(a<d)&(a>1e-4);V[m]=q[i[m]]+(V[m]-q[i[m]])*(d/a[m])[:,None]
    return ziehen(Geo(V,g.T,g.UV,g.N),fn)
@abschnitt
def bank(kind='stock',q=0):
    p=P();NC=[]
    def N(c,r=1.35):NC.append(V3(c));p.add(tube(c,r,4,caps=None),'sitz')
    boden=lambda yb:p.add(ext(fillet([(-92,-120),(-108,-300),(-112,-560),(-98,yb+10),(-80,yb),(80,yb),(98,yb+10),(112,-560),(108,-300),(92,-120)],[20,30,30,14,14,14,14,30,30,20],20,True),606,617,2,k=1),'schwarz')
    if kind=='hoecker':
        SO=fillet([(-88,712),(-98,730),(-130,735),(-300,728),(-450,730),(-530,742),(-548,758),(-556,690),(-552,618),(-434,618),(-253,628),(-150,648),(-103,668)],[12,14,30,120,90,30,8,8,6,90,90,60,16],10,True)
        def fn(x,y,z):
            X=np.abs(x);q=np.abs(((y+230)/31.)%1-.5)*2;return smax(s_poly(y+X*X*.0016*sstep(-180,-90,y),z+X*X*.001*sstep(690,740,z),SO),(X-_bw(y)+np.maximum(668-z,0)*.13)*.98,11+17*sstep(680,740,z))+sstep(698,718,z)*3.2*np.where((y<-216)&(y>-520)&(X<76),q**5,0)
        p.add(sdf_geo(fn,(-134,-562,606),(134,-80,764),2.8,tris=11000),'sitz');HH=fillet([(-534,612),(-538,772),(-562,802),(-606,806),(-690,784),(-762,732),(-782,694),(-764,660),(-712,622)],[3,20,22,50,90,40,16,26,30],10,True)
        fh=lambda x,y,z:smax(s_poly(y+np.abs(x)*0,z+x*x*.0012*sstep(690,790,z),HH),(np.abs(x)-ytab(y,[-790,-750,-690,-600,-530],[62,88,110,124,128])+np.clip((z-690)/110,0,1)**2*13)*.97,28-16*(1-sstep(630,690,z)));p.add(sdf_geo(fh,(-134,-792,604),(134,-526,814),3.0,tris=6500),'lack');p.add(sdf_geo(lambda x,y,z:smax(smax(np.abs(y+532)-9,np.abs(z-752)-34,7),np.abs(x)-88,14),(-96,-548,712),(96,-516,792),3,tris=900),'sitz');boden(-552);return p
    fn=bank_f if kind=='stock' else (lambda x,y,z:bank_f(x,y,z)+sstep(706,744,z)*4.4*np.where((y<-150)&(y>-720),(np.abs(((y+150)/35.6)%1-.5)*2)**5,0))
    if kind=='stock':                                                           # Quernaehte mit Bogenkante wie am Original
        for i,y in enumerate(np.arange(-206,-640,-47)):
            c=S.seat_line(bank_f,float(y),702,30,zc=690,off=.15);N(c,1.2)
        for s in(1,-1):
            q=[]
            for y in np.arange(-206,-630,-47.):
                for t in np.linspace(0,1,7)[:-1]:q.append((y-47*t,703-15*math.sin(math.pi*t)))
            q=V3(q);x=S.surf_x(bank_f,q[:,0],q[:,1],60,150);N(np.stack([s*(x+.15),q[:,0],q[:,1]],1),1.2)
    for Y in((-104,-112),(-742,-764)):c=S.seat_line(bank_f,Y,652,64,zc=690,off=.25);N(c)
    g=sdf_geo(fn,(-136,-804,606),(136,-80,796),3.0,tris=5200 if kind=='stock' else 15000);p.add(freiraum(g,NC,fn),'sitz')
    c=S.seat_line(bank_f,-432,622,72,zc=690,off=.3);p.add(S.band(c,25,2.8),'plastik');boden(-700);return p
# ================================================================ Schutzbleche, Kennzeichentraeger
FV=(609,241,258);FH=(-627,228,254)
def kotfluegel_v():
    p=P()
    for g in S.fender(*FV,39,-97,52,44,n=25):p.add(g,'schwarz')
    p+=S.flap(*FV,-97,46,128,-1)
    for s in(1,-1):
        o=fillet([(-36,-10),(36,-10),(30,24),(12,40),(-16,40),(-32,22)],5,20,True);p.add(ext(o,-1.3,1.3,.5,k=1).xf(V3([FR@V3([0,1,0]),FR@V3([0,0,1]),[1,0,0]]).T,fp(s*(HX-19),0,CZ)),'schwarz')
        for a in(16,-52):
            f=S.fpt(*FV,a,s*50,-42);m=fp(s*(HX-14),18 if a>0 else -20,CZ-4);p.add(tube([m,m*.5+f*.5+[s*4,0,0],f+[s*3,0,0]],4.4,10,fil=40),'schwarz');p+=bolt(5,9,3.4).xf(aim((s,0,0)),f+[s*5,0,0])
    return p
KA=-28.                                                                           # Winkel des Kennzeichens am hinteren Blech
def kotfluegel_h():
    p=P()
    for g in S.fender(*FH,64,-76,54,46,n=26,d0=8,d1=4):p.add(g,'schwarz')
    p+=S.flap(*FH,-76,50,150,-1)
    for i in range(7):                                                          # Laengsriefen im Spritzlappen
        x=-33+i*11.;c=[]
        for s_ in np.linspace(.12,.94,9):b=rad(-76.);t=V3([0,-math.cos(b),math.sin(b)]);rd=V3([0,math.sin(b),math.cos(b)]);e=abs(x)/50.;c.append(S.fpt(*FH,-76)+t*(-18+150*s_)+rd*(3.4+150*.42*s_**1.8-26*(1-.75*s_)*(1-(1-e**2.4)**.6))+[x,0,0])
        p.add(tube(V3(c),1.6,5,caps=None),'gummi')
    for s in(1,-1):                                                             # Haltebuegel von der Achse
        a=AR+[s*98,-30,4];b=S.fpt(*FH,-36,s*57.5,-24);t=unit((b-a)*[0,1,1]);p.add(sweep(fillet([a+[-s*6,24,-4],a,a+(b-a)*.62+[s*7,0,0],b,b+t*13],[0,8,60,30,0],8),rrect(4,20,1.8,20),up=(1,0,0)),'schwarz');p+=bolt(6,11,4).xf(aim((s,0,0)),b+[s*2,0,0])
        for a_ in(44,):f=S.fpt(*FH,a_,s*53,-30);p.add(tube([V3([s*80,-440,268]),f+[s*4,0,-4]],5,10),'schwarz');p+=bolt(5,9,4).xf(aim((s,0,0)),f+[s*4,0,0])
    n=KN;c=KM-n*7;p.add(ext(rrect(70,96,10),-1.4,1.4,.6,k=1).xf(aim(n,(0,.4,1)),c),'schwarz')
    for s in(1,-1):p.add(tube([c+[s*24,0,-14],S.fpt(*FH,-31,s*22,-4)],6,10),'schwarz');p.add(tube([c+[s*24,2,34],S.fpt(*FH,-20,s*22,-4)],5,10),'schwarz')
    return p
KN=unit((0,-.93,.37));KM=V3([0,-811,473.])
def kennzeichen_arm():
    p=P();c=V3([0,-812,596]);p.add(ext(rrect(64,60,8),-1.4,1.4,.6,k=1).xf(aim((0,-1,0)),c),'schwarz');p.add(tube([c+[0,2,20],TL+[0,6,-14]],7,12),'schwarz');return p
# ================================================================ Vorderbau (dreht mit): Lampentopf und Armaturenbrett in einem Stueck, Hupenkasten
LC=V3([0,384,902.]);LN=unit((0,1,-.06));LR=80.
_zt=glatt([118,137,190,251,300,340,372,384],[930,938,955,973,981,985,986,986]);_zb=glatt([118,150,200,262,300,340,372,384],[866,858,853,850,843,829,818,816]);_ab=glatt([118,160,220,262,310,350,372,384],[80,86,87,84,81,81,83.5,85])
@abschnitt
def cockpit(q=0):
    def fn(x,y,z):
        zt,zb,a=_zt(y),_zb(y),_ab(y);c=(zt+zb)/2;b=(zt-zb)/2;t=sstep(372,268,y);n=2+5.5*t**1.3;X=np.abs(x)/a;Z=np.abs(z-c)/b;r=(np.maximum(X,1e-4)**n+np.maximum(Z,1e-4)**n)**(1/n);d=(r-1)*np.minimum(a,b)*.92
        hint=(146-y)*.955-(z-930)*.30*0+(z-938)*.22;d=smax(d,hint*.96,9)
        kern=smax(smax((np.sqrt(x*x+(z-LC[2])**2)-77),-(y-300),2),zb+7-z,2);return smax(d,-kern,1)
    p=P();p.add(schneide(sdf_geo(fn,(-92,124,806),(92,396,992),2.9,tris=3200),lambda V:(V-LC)@LN+12.6),'plastik');p.add(rev([(83.6,-12.7),(76.6,-12.7)],52).xf(aim(LN),LC),'plastik')      # vorn glatt abgeschnitten: gerade Fuge zum Lampenring
    for z in np.arange(872,926,8.4):                                            # Griffrippen an der Rueckkante
        for s in(1,-1):p.add(tube([V3([s*86.4,168,z+2]),V3([s*85.5,226,z+2])],1.9,5,caps=None),'plastik')
    for x,y in((-72,152),(72,152),(-73,246),(73,246)):p+=bolt(5,10,2.2,typ='slot').xf(aim(DN),(x,y,float(_zt(y))-1.4 if abs(x)<60 else float(_zt(y))-4.2))
    # "simson" erhaben auf der Oberseite, von vorn lesbar (Foto w22), Punkt fuer Punkt auf die Woelbung gelegt
    def oben(x,y):zt,zb,a=_zt(y),_zb(y),_ab(y);b=(zt-zb)/2;n=2+5.5*sstep(372,268,y)**1.3;return (zt+zb)/2+b*(1-np.clip(np.abs(x)/a,0,.98)**n)**(1/n)
    p.add(aufsetzen(SX.relief(SX.wort(),.76,1.5,.35),lambda x,y:np.stack([-x,320-y,oben(-x,320-y)],1)),'schwarz')
    # Zuendschloss links mit Schluessel und Anhaenger
    c=V3([-85.5,200,892]);R=aim((-1,0,0),(0,0,1));p.add(lathe([(0,-4),(14,-4),(14,3),(12,5),(9,5),(8.4,4),(0,4)],32,.8).xf(R,c),'chrom');p.add(ext(rrect(2.4,9,.5),4,18,.4,k=1).xf(R,c),'messing');p.add(ext(V3(circle(9.5,24)),17,20,.8,[circle(2.2,10,(0,-5))],k=1).xf(R@rotm((0,1,0),0),c),'schwarz')
    a=np.linspace(0,2*np.pi,20);k=c+V3([-19,0,-17]);p.add(tube(np.stack([np.full(20,k[0]),k[1]+9*np.sin(a),k[2]+9*np.cos(a)],1),.9,6,caps=None),'stahl');p.add(ext(rrect(13,30,4),-1.4,1.4,.6,k=1).xf(aim((-1,.1,0),(0,.12,1)),k+[0,2,-24]),'rot')
    # Kontrollleuchten rechts
    for i,m in enumerate(('nitro','messing','rot')):
        y=260-i*24;q=V3([42,y,float(_zt(y))-1.6]);p.add(lathe([(8.6,-3),(8.6,1.6),(7.4,2.6),(6.4,2.0)],24,.5).xf(aim(DN),q),'schwarz');p.add(rev([(6.6,1.4),(5,2.8),(0,3.5)],20).xf(aim(DN),q),m)
    return p
DN=unit((0,-.29,.957));DU=unit((0,.957,.29));SPS=.88;SPC=V3([-36,236,float(_zt(236))+1.2])
def tacho():
    q=speedo_pod().it;p=P(*q[1:-1]).re(chrom='schwarz');p.add(rev([(39,-9),(42.5,-9),(42.5,1),(39,1)],52),'plastik');return p.xf(S=(SPS,SPS,SPS)).xf(aim(DN,DU),SPC)
def scheinwerfer(kind):
    p=headlight(kind,LR).re(chrom='schwarz');return p.xf(aim(LN),LC)
@abschnitt
def hupenkasten(q=0):
    """Kasten vor den Standrohren: Hupe hinter Schlitzen, Ladeanlage"""
    B=fillet([(14,524),(52,516),(72,532),(80,560),(78,640),(20,648)],[8,10,14,16,10,4],10,True);p=P()
    def fn(x,y,z):
        dy=y-WB;dz=z-ZA;c,s=FR[1,1],FR[2,1];u=dy*c+dz*s;w=-dy*s+dz*c;return smax(s_poly(u,w,B),np.abs(x)-67+3*sstep(20,80,u),8)
    p.add(sdf_geo(fn,(-70,300,672),(70,462,846),2.8,tris=1100),'plastik');n=FR@unit(V3([0,1,.02]));R=np.stack([V3([-1.,0,0]),FR[:,2],n],1);o=fp(0,79.2,592)
    for x in(-27,9):
        for i in range(8):p.add(ext(rrect(31,4.6,1.6,45),-1.5,.3,.2,k=1,bot=False).xf(R,o+R@V3([x,-29+i*8.4,0])),'schwarz');p.add(ext(rrect(33,2.0,.8,45),-.5,1.6,.5,k=1,bot=False).xf(R,o+R@V3([x,-24.8+i*8.4,0])),'plastik')
    rt=lambda r:V3([(0,-r),(r,0),(0,r),(-r,0)]);c=o+R@V3([44,-14,0]);p.add(ext(rt(12.),-.5,.8,.3,[rt(10.4)],k=1,bot=False).xf(R,c),'schwarz');p.add(SX.relief(SX.ifa(5.4,1.),1.,.7,.2).xf(R,c),'schwarz')
    for s in(1,-1):p+=bolt(6,11,4).xf(aim(n),fp(s*56,72,528));p.add(tube([fp(s*52,40,524),fp(s*66,14,530)],6,10),'schwarz')
    return p
def vorderbau_kabel():
    """Kabel von der Lampe bis zur Lenkachse (dreht mit); unten laufen sie als schmaler Strang weiter (kabel_unten), damit der gepraegte Wortzug im Schild frei bleibt"""
    p=P()
    for i in range(4):p.add(tube(spline([V3([-26+i*17,322,862]),V3([-28+i*17,334,818]),fp(-26+i*14,3,620),fp(-20+i*12.4,1,512),fp(-13+i*8.4,-16,489),achse(640)+[-9+i*6,0,0]],24),2.4+.4*(i%2),7,caps=None),'gummi')
    return p
def _strang(i):
    """Weg von Kabel i (0..3): Lenkachse, links neben dem Wortzug vorbei, um dessen Ecke in die Luftoeffnung"""
    x=-9+i*6;u,w=((-2.7,-2.6),(-2.7,2.6),(2.7,-2.6),(2.7,2.6))[i];a=achse(640);return spline([a+[x,0,0],V3([-22+x*.6,342,606]),V3([-49+u,315+w,572]),V3([-57+u,302+w,540]),V3([-54+u,303+w,518]),V3([-42+u,302+w,501]),V3([-33+u,291+w,486]),V3([-29+u,264+w,471]),V3([-27+u*2,238+w*2,452])],36)
def kabel_unten():
    """fest am Rahmen: Tuelle auf der Lenkachse, vier Kabel als Strang neben dem Wortzug in die Luftoeffnung (Wortzug bleibt frei), Kabelbinder"""
    p=P();a=achse(640);d=FR[:,2];p.add(tube([a+d*11,a-d*13],[(0,11.5),(.2,13.2),(.8,13.2),(1,10.5)],16),'gummi')
    for i in range(4):p.add(tube(_strang(i),2.4+.4*(i%2),7,caps=None),'gummi')
    c=np.mean([_strang(i) for i in range(4)],0);k=int(np.argmin(np.abs(c[:,2]-556)));e=unit(c[k+1]-c[k-1]);p.add(ext(rrect(12.6,12.6,3.6),-2.2,2.2,.5,[rrect(10,10,2.6)],k=1).xf(aim(e,(1,0,0)),c[k]),'schwarz')
    return p
# ================================================================ Gabel mit langen Faltenbaelgen, Lenker
CZ=246.
def gabel_o(kind):
    p=fork_uppers(kind,712,540)
    if kind=='stock':
        z0,z1=292.,534.;n=13;st=(z1-z0-44)/n;pr=[(23,z0-6),(28.2,z0-6),(28.6,z0+14),(27.6,z0+18)]
        for i in range(n):z=z0+20+i*st;R=29.4-1.8*i/n;pr+=[(R-6.6,z+st*.10),(R,z+st*.50),(R,z+st*.72)]
        pr+=[(21.5,z1-22),(24.4,z1-20),(24.4,z1-3),(22,z1),(16.4,z1)];g=rev(pr,26);mk=lambda V:np.clip((z1-20-(V-AF)@FR[:,2])/(z1-z0-44),0,1);b=P()
        for s in(1,-1):b.add(g.xf(FR,AF+FR@V3([s*HX,0,0])),'gummi_flex',mk)
        return fk(p)+b
    return fk(p)
def blinker_eckig():
    """rechteckiger Blinker: Achse z = Leuchtrichtung, x quer, Ursprung Mitte Gehaeuse"""
    p=P();o=fillet([(-39,-23),(34,-23),(40,-12),(40,12),(34,23),(-39,23)],[6,6,4,4,6,6],14,True);p.add(cover(o,[(9,-34),(3,-31),(.6,-20),(0,-6),(0,5),(1.6,6.2)],0,True),'plastik');q=inset(ccw(o),1.4)
    p.add(cover(q,[(0,4),(0,17),(2,22),(6,24.4)],1.2,False),'blinker')
    for x in range(-28,33,8):p.add(tube([(x,-18,23.4),(x,0,24.6),(x,18,23.4)],1.1,6,caps='round'),'blinker')
    for y in(-14,14):p+=bolt(4,7,1.8,typ='slot',washer=False).xf(t=(-33.5,y,20.5))
    return p
BVF=fp(HX+16,2,690);BVC=V3([186,322,884.])
def blinker_v(s):
    c=BVC*[s,1,1];R=np.stack([V3([-1.,0,0]),V3([0,0,1.]),V3([0,1.,0])],1);q=blinker_eckig();q=q if s<0 else q.xf(rotm((0,0,1),180));p=q.xf(R,c)
    p.add(tube([BVF*[s,1,1]+[-s*8,0,0],V3([s*128,306,886]),c+[-s*36,-14,0]],7,14,fil=14),'plastik');p.add(lathe([(15,-9),(23,-9),(23,9),(15,9)],28,1).xf(FR,fp(s*HX,0,690)),'schwarz');return p
BHC=V3([124,-812,660.])
def blinker_h(s):
    c=BHC*[s,1,1];R=np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1);q=blinker_eckig();q=q if s>0 else q.xf(rotm((0,0,1),180));p=q.xf(R,c);p.add(tube([V3([s*44,-806,648]),c+[-s*36,14,-4]],7,14),'plastik');return p
BC=V3([0,262,874.])
def lenker(kind):
    """-> P, Griffanfang innen links, Richtung, Rahmen"""
    p=P()
    if kind=='stock':h=[(0,0,0),(-64,0,0),(-112,-10,42),(-152,-26,64),(-232,-74,72),(-352,-129,74)];r=[0,40,46,50,60,0]
    elif kind=='enduro':h=[(0,0,0),(-64,0,0),(-122,2,86),(-172,-6,128),(-246,-32,140),(-372,-92,136)];r=[0,34,44,50,60,0]
    else:h=[(0,0,0),(-70,8,3),(-128,8,4),(-326,-66,-8)];r=[0,40,50,0]
    H=[BC+V3(q) for q in h];g=fillet([q*M_ for q in H[:0:-1]]+H,r[:0:-1]+[0]+r[1:],10);p.add(tube(g,11,18),{'stock':'schwarz','enduro':'alu','stummel':'schwarz'}[kind]);o=unit(H[-1]-H[-2]);gi=H[-1]-o*121
    serie=kind=='stock';fw=unit((0,1,-.30 if kind!='stummel' else -.14));M,t=bar_frame(gi,o,fw);m='schwarz' if serie else 'rot';p+=(lever(m,1.0)+switch_left()).xf(M,t)+(lever(m,1.0)+throttle_right()).xf(M,t).mir()
    if not serie:
        e=lathe([(0,0),(17,0),(17,4),(12,7),(12,13),(0,14)],24,1).xf(M,t+M@V3([0,0,121.]));p.add(e,'rot');p.add(e.mir(),'rot')
    # Lenkerboecke auf der oberen Gabelbruecke (unter dem Armaturenbrett sichtbar)
    for s in(1,-1):
        p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(s*42,BC[1]+8,846),(s*42,BC[1],BC[2]-8),13,13),s_box(x,y,z,(s*42,BC[1],BC[2]),(12,16,15),4),6),(s*42-18,BC[1]-22,828),(s*42+18,BC[1]+26,BC[2]+20),2.4,tris=500),'schwarz')
    a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1]
    for q,w,x in((a,d,-1),(a*M_,d*M_,1)):p.add(tube(spline([q,q+w*16,V3([x*max(120,abs(q[0])*.60),q[1]*.5+150,min(q[2],930)]),V3([x*76,268,868]),V3([x*58,262,812]),fp(x*54,3,600)],36),2.9,8,caps=None),'gummi')
    T=(t+M@THR_CABLE[0])*M_;w=(M@THR_CABLE[1])*M_;p.add(tube(spline([T,T+w*14,V3([T[0]*.66,232,892]),V3([74,240,862]),V3([40,238,830])],30),2.7,8,caps=None),'gummi');p.add(tube(spline([gi+o*-54+[0,6,-18],V3([gi[0]*.62,214,892]),V3([-80,232,872])],14),3.2,7,caps=None),'gummi');return p,gi,o,M,t
def bremszug():
    """Vorderbremszug Gabelbruecke -> Ankerplatte; Maske B: der Shader schiebt ihn mit der Einfederung"""
    c=spline([fp(54,3,600),fp(56,24,512),fp(62,-34,350),fp(68,-52,220),fp(62,-20,84),fp(58,18,24)],56);p=P();p.add(tube(c,2.9,8,caps=None),'gummi_flex',lambda V:sstep(0,.85,np.clip(((fp(0,0,600)-V)@FR[:,2])/576,0,1)));return p
# ================================================================ Bedienteile
WS=V3([0,*(S.SW+EN[1:])])                                                          # Kick-/Schaltwelle
def kickstarter():
    """verchromter Kickhebel nach hinten, Pedal mit Gummi quer"""
    p=P();o=WS;a=V3([-112,o[1],o[2]]);p.add(sdf_geo(lambda x,y,z:smin(smax(np.sqrt((y-a[1])**2+(z-a[2])**2)-15,np.abs(x+112)-9,2.5),s_cap(x,y,z,a,a+[-2,-34,2],9,9.5),5),(-124,a[1]-50,a[2]-18),(-100,a[1]+18,a[2]+18),1.9,tris=500),'alu');p+=bolt(8,13,4).xf(aim((-1,0,0)),a+[-9,0,0]);p+=bolt(6,10,5).xf(aim((0,0,1)),a+[0,-22,9])
    q=[a+[-2,-30,2],V3([-116,-310,236]),V3([-120,-372,246]),V3([-126,-398,262]),V3([-128,-404,284])];p.add(tube(q,[(0,8),(.7,7.4),(1,6.8)],14,fil=[0,50,40,20,0]),'chrom');h=V3([-128,-404,288]);d=unit((-.05,.93,.36))
    p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,h,(9,9,11),3),s_cap(x,y,z,h,h+d*14,8,8),4),h-[14,14,16],h+[14,28,24],1.8,tris=400),'alu');p+=bolt(6,11,4).xf(aim((-1,0,0)),h+[-9,0,0]);pr=[(8,0),(13,1)]
    for i in range(7):z=4+i*8;pr+=[(14.4,z),(14.4,z+4.6),(12,z+5.8),(12,z+7.4)]
    p.add(rev([(0,0)]+pr+[(14.4,61),(13,64),(0,64)],20).xf(aim(d),h+d*12),'gummi');p.add(tube([WS+[-90,0,0],WS+[-108,0,0]],9,18),'stahl');return p
GP=V3([-150,176,262.])
def schalthebel():
    p=P();a=GP;b=V3([-168,140,352]);p.add(sweep(spline([a+[0,0,-4],V3([-154,168,292]),V3([-162,152,326]),b+[2,2,-8]],24),rrect(8,20,3,20),up=(1,0,0)),'alu');p.add(lathe([(0,-10),(14,-10),(14,10),(0,10)],26,1.5).xf(aim((-1,0,0)),a),'alu');p+=bolt(8,13,5).xf(aim((-1,0,0)),a+[-10,0,0])
    p.add(lathe([(0,0),(9,0),(9,2),(12,3),(12,16),(10.6,17),(10.6,19),(12,20),(12,33),(9,36),(0,36)],20,.8).xf(aim((-1,0,0)),b+[8,0,0]),'gummi');p.add(tube([a+[6,0,-2],a+[10,-18,-34]],[(0,8),(1,6)],14),'alu');return p
def schaltstange():
    p=P();a=GP+V3([10,-18,-34]);b=WS+V3([-104,20,-38]);p.add(tube([a+[8,0,0],b+[8,0,0]],4,10),'stahl')
    for q in(a,b):p.add(lathe([(0,-6),(8,-6),(8,6),(0,6)],18,1).xf(AX,q+[8,0,0]),'stahl')
    p.add(tube([WS+[-98,0,0],b+[6,0,0]],[(0,9),(1,6)],12),'alu');p.add(tube([GP+[8,0,0],V3([-62,176,250])],8,12),'schwarz');return p
BP=V3([0,176,262.])
def bremspedal():
    p=P();a=BP+[150,0,0];b=V3([170,138,350]);p.add(sweep(spline([a+[0,0,-4],V3([154,168,292]),V3([162,152,326]),b+[0,2,-6]],24),rrect(8,20,3,20),up=(1,0,0)),'alu');p.add(lathe([(0,-10),(14,-10),(14,10),(0,10)],26,1.5).xf(AX,a),'alu');p+=bolt(8,13,5).xf(AX,a+[10,0,0])
    R=aim(unit((0,-.75,.66)),(0,1,0));p.add(ext(rrect(48,30,6),0,6,1.6).xf(R,b),'alu')
    for i in range(4):p.add(ext(rrect(40,3,1.2),0,1.8,.4,k=1).xf(R,b+R@V3([0,-9+i*6,6])),'gummi')
    p.add(tube([V3([62,176,250]),a+[-8,0,0]],8,12),'schwarz');p.add(tube(spline([a+[-6,-4,-20],V3([108,100,226]),V3([92,-120,206]),V3([88,-360,214]),AR+[72,120,-30]],40),3.2,8,caps=None),'gummi');return p
def staender():return S.mainstand().re(motor='schwarz').xf(t=(0,-150,0))
def gepaeck():
    """Haltebuegel hinter der Bank und schmaler Seitentraeger rechts"""
    p=P();q=[(76,-742,640),(80,-790,650),(80,-806,700),(74,-812,790),(58,-814,816),(0,-815,818)];h=[V3(a) for a in q];p.add(tube(h+[a*M_ for a in h[-2::-1]],8.5,16,fil=[0,26,40,24,16,0,16,24,40,26,0]),'schwarz')
    x=146.;r=6.5;o=[(-452,360),(-444,600),(-470,642),(-640,642),(-668,612),(-668,420),(-640,360)];c=[V3([x+14,*a]) for a in o];p.add(tube(c+[c[0]],r,12,fil=[0,34,30,30,30,34,0]),'schwarz')
    for z in(436,520):p.add(tube([V3([x+14,-448,z]),V3([x+14,-668,z])],5,10),'schwarz')
    for a,b in(((x+14,-486,642),(74,-520,630)),((x+14,-640,642),(74,-690,636)),((x+14,-460,372),(118,-420,330))):p.add(tube([a,V3([(a[0]+b[0])/2,(a[1]+b[1])/2,a[2]+2]),b],6,12,fil=20),'schwarz')
    return p
def ruecklicht():
    """rechteckiges Ruecklicht: oben klares Kennzeichenfenster nach unten, Glas mit Riefen"""
    p=P();y0=TL[1];o=rrect(98,118,10,15);R=aim((0,-1,-.06),(0,0,1));p.add(cover(ccw(o),[(12,0),(4,3),(.8,12),(0,30),(0,44),(1.6,45.2)],0,True).xf(R,TL),'plastik');q=ccw(rrect(94.6,114.6,8.6,15));p.add(cover(q,[(0,43),(0,58),(1.8,63),(5,65)],.8,False).xf(R,TL),'licht_hinten')
    for i in range(9):p.add(ext(rrect(80,2.2,1),64.2,66.2,.6,k=1).xf(R,TL+R@V3([0,-44+i*6.6,0])),'licht_hinten')
    p.add(ext(rrect(82,34,5),64.4,66.6,.8,k=1).xf(R,TL+R@V3([0,34,0])),'licht_hinten')
    for x in(-36,36):p+=bolt(4,8,2,typ='slot',washer=False).xf(R,TL+R@V3([x,9,65.4]))
    return p
# ================================================================ Auspuff: Kruemmer vorn unter dem Motor nach rechts, Topf tief unter dem rechten Trittbrett
PORT=S.PORT+DE;PF=S.PF
HDR=[PORT-PF*6,PORT+PF*16]+[V3(q) for q in((0,78,254),(5,126,228),(24,170,214),(62,200,211),(108,204,214),(148,180,219),(174,132,224),(186,76,228))];FL=HDR[-1]
def halter(art,b,x,r):
    p=P();q=b.p(x)
    if art=='_spule':
        e=V3([92,-300,244]);p.add(tube([V3([62,-280,222]),e+[0,12,0]],7,10),'schwarz');p.add(tube([e+[0,12,0],e+[0,-52,4]],15,18,bev=2),'schwarz');return p,e+[0,-54,4],V3([0,-1,.05])
    s=1 if q[0]>0 else -1;o=V3([s*74,-330,300.]) if q[1]>-430 else V3([s*70,-440,574.])
    if q[1]>-430:p.add(tube([q+[0,0,r+2],q+[-s*16,6,r+14],V3([s*104,-338,298]),o],[(0,5.5),(1,6.5)],10,fil=16),'schwarz')
    else:e=V3([s*100,-452,300]);p.add(tube([q+[-s*4,0,r+2],q+[-s*30,30,r+16],e,V3([s*70,-352,300])],[(0,5.5),(1,6.5)],10,fil=18),'schwarz')
    return p
_l=lambda q:V3(q)*M_
_st=[V3(q) for q in((190,-60,231),(192,-250,234),(194,-480,244),(196,-770,260))]
WEGE={'stock':[FL]+_st,'doppel':[FL]+_st,'_links':[(-118,30,170),(-150,-40,186),(-184,-120,214)]+[_l(q)+[0,0,-6] for q in _st[1:]],'_bruecke':[(172,-10,206),(120,30,164),(40,52,146),(-40,52,146),(-104,38,160),(-118,30,170)],
'sport':[FL]+[V3(q) for q in((191,-60,230),(196,-260,234),(200,-540,262),(202,-770,300))],'resonanz':[FL]+[V3(q) for q in((190,-20,224),(197,-190,217),(201,-380,222),(203,-560,244),(203,-830,282))],'titan':[FL]+[V3(q) for q in((190,-20,224),(198,-190,217),(203,-380,224),(205,-560,250),(204,-830,300))],
'kurz':[FL]+[V3(q) for q in((190,0,227),(193,-100,228),(196,-250,234),(198,-390,244))],'flammen':[FL]+[V3(q) for q in((191,-20,227),(196,-200,230),(201,-370,242),(208,-545,276))]}
ABGAS=AP.Abgas(HDR,AP.raus(WEGE,{'':(2,-16),'kurz':(4,-25),'resonanz':(2,-4),'titan':(2,-3),'gp':(5,0),'gp130':(5,0),'reso2':(5,0),'dreh':(6,-17),'flammen':0,'_links':(2,-6)},-60.,-215.),halter,PORT)
# ================================================================ Zusammenbau
def build(only=None,tausch=None):
    B=Bau(only,tausch);nd=B.node;ca=V3([0,-68,144.]);en=lambda p:p.xf(t=EN)
    B.bloecke('frame',{'schild':schild,'lenkkopf':lenkkopf,'knieblech':knieblech,'matte':matte,'seiten':seiten,'kasten':kasten,'rahmen':rahmen,'innen':innen,'heck':heck,'kabel_unten':kabel_unten,'schaltstange':schaltstange,'motor':lambda:en(engine_case())})
    for v in('70','90','125','130'):B.tausch.setdefault('zylinder__'+v,lambda v=v:cylinder_eng(v,(1,1,.95)).xf(t=EN))      # hoher Kopf bleibt unter der Trittmatte
    B.tausch.setdefault('luftfilter__sport',lambda:P((tube(spline([EN+ca+[0,-32,0],EN+ca+[18,-62,-8],EN+ca+[56,-84,-30]],14),[(0,20),(1,21)],20),'gummi',None))+cone_filter().xf(rotm((0,0,1),58)@rotm((1,0,0),24),EN+ca+[52,-82,-27]).re())
    B.motor(EN,ca)
    nd('luftfilter__stock','frame',lambda:P((tube([EN+ca+[0,-34,0],EN+ca+[2,-92,8],V3([4,-262,470]),V3([4,-282,540])],[(0,19),(.2,22),(1,25)],22,fil=50),'gummi',None)))
    B.abgas(B.tausch.get('abgas') or ABGAS);B.benutzt.add('abgas')
    for v in('stock','hoecker','lang'):nd('sitzbank__'+v,'frame',lambda v=v:bank(v))
    nd('extra__nitro','frame',lambda:nitro().xf(aim((-1,0,0),(0,-.5,1)),(150,-866,776))+P(*[(tube([(x,-856,744),(x*.95,-830,700),(x*.9,-812,664)],7,12,fil=16),'schwarz',None) for x in(-70,70)]))
    nd('extra__rakete','frame',lambda:rocket().xf(aim((0,.2,.98),(0,1,0)),(0,-896,728),.9)+P(*[(tube([(x*.5,-884,744),(x,-850,700),(x,-818,652)],6.5,12,fil=20),'schwarz',None) for x in(-46,46)]))
    nd('unterlicht__led','frame',lambda:ledstrip([(216,170,268),(224,0,276),(218,-280,284)]).both())
    B.federbeine(FO,FU)
    nd('gepaeck__stock','frame',gepaeck,(0,-806,660));nd('ruecklicht__stock','frame',ruecklicht,TL);nd('kennzeichen__stock__arm','frame',kennzeichen_arm,(0,-812,596))
    for q,s in(('l',-1),('r',1)):
        nd('trittbrett_'+q,'frame',lambda s=s:trittbrett_(s),(s*182,-30,312));nd('fussrasten__stock__'+q,'frame',lambda s=s:trittbrett_(s,True),(s*182,-30,312));nd('fussraster_'+q,'frame',lambda s=s:S.passpeg(s).xf(t=V3([s*113,-432,300])-V3([s*113,-437,250])),V3([s*113,-432,300]))
        nd('blinker__stock__h'+q,'frame',lambda s=s:blinker_h(s),BHC*[s,1,1]);nd('blinker__stock__v'+q,'steer',lambda s=s:blinker_v(s),BVF*[s,1,1],FR)
    # ---- Lenkung: Lampe, Armaturenbrett und Hupenkasten drehen mit
    B.bloecke('steer',{'bruecken':lambda:fk(fork_bridges(712,540)),'cockpit':cockpit,'hupenkasten':hupenkasten,'kabel':vorderbau_kabel,'bremszug':bremszug},None,ST,FR)
    for v in('stock','sport'):nd(f'gabel__{v}__o','steer',lambda v=v:gabel_o(v),ST,FR)
    bars={v:lenker(v) for v in('stock','enduro','stummel')} if tausch is None or 'lenker' not in B.tausch else B.tausch['lenker'];B.benutzt.add('lenker')
    for v,q in bars.items():nd('lenker__'+v,'steer',q[0],ST,FR)
    B.haende({v:q[1:] for v,q in bars.items()},'steer',FR);sp=bars['stock'][1]+bars['stock'][3]@V3([14,20,-30.])
    nd('scheinwerfer__stock','steer',lambda:scheinwerfer('stock'),ST,FR);nd('scheinwerfer__led','steer',lambda:scheinwerfer('led'),ST,FR);nd('tacho__stock','steer',tacho,SPC,FR)
    nd('spiegel__stock','steer',lambda:mirror_round().re(chrom='schwarz').xf(t=sp),sp,FR);nd('spiegel__sport','steer',lambda:mirror_sport().xf(t=sp),sp,FR);nd('spiegel__sport__r','steer',lambda:mirror_sport().mir().xf(t=sp*M_),sp*M_,FR)
    # ---- Gabel unten, Raeder, Bremsen, Schwinge
    nd('fork_lower','steer',None,AF,FR)
    for v in('stock','sport'):nd(f'gabel__{v}__u','fork_lower',lambda v=v:fk(fork_lowers(v,292,CZ)),AF,FR)
    nd('kotfluegel__stock__v','fork_lower',kotfluegel_v,AF,FR)
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),30),AF+[33,0,0]);bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0]);kn=EN
    nd('swingarm',None,lambda:schwinge_hinten(PIV,AR,FU,(V3([46,kn[1]-186,kn[2]+29]),V3([46,kn[1]-198,kn[2]-31]))),PIV);nd('kotfluegel__stock__h','swingarm',kotfluegel_h,AR)
    for v in('stock','renn'):nd(f'bremsen__{v}__v','fork_lower',lambda v=v:bv(brake_plate(v)),AF,FR);nd(f'bremsen__{v}__h','swingarm',lambda v=v:bh(brake_plate(v)),AR)
    nd('bremsen__scheibe__v','fork_lower',lambda:fk(onx(caliper(),(36,0,0)))+sattelhalter(),AF,FR);nd('bremsen__scheibe__h','swingarm',lambda:bh(brake_plate('renn')),AR)
    nd('wheel_f','fork_lower',lambda:onx(nabe12(),AF),AF);raeder(B,'v','wheel_f',AF,scheibe=True);nd('wheel_r','swingarm',lambda:onx(nabe12(),AR),AR);raeder(B,'h','wheel_r',AR)
    # ---- Bedienteile. Der Kickhebel zeigt nach hinten: sein Knoten ist um die Hochachse gedreht, damit die gemeinsame Bewegung ihn nach unten tritt
    nd('kickstarter','frame',kickstarter,WS,V3([[-1.,0,0],[0,-1,0],[0,0,1]]));nd('gear_lever','frame',schalthebel,GP);nd('brake_pedal','frame',bremspedal,BP);nd('kickstand','frame',staender,V3([0,-300,196]))
    # ---- Marker (docs/ARCHITEKTUR.md, ERWEITERUNG 1)
    m={'ik_seat':('frame',(0,-345,750)),'ik_pass_seat':('frame',(0,-636,745)),'fx_rakete':('frame',(0,-903,698),(0,-.2,-.98),(0,1,0)),'light_head':('steer',LC+[0,14,0],(0,1,-.055)),'light_tail':('frame',TL+[0,-70,0],(0,-1,0)),'cam_fp':('frame',(0,-196,1382),(0,1,-.10)),
       'anb_kennzeichen':('swingarm',KM,-KN,(0,.4,1)),'anb_kennzeichen_seite':('swingarm',AR+[-98,0,0]),'anb_ruecklicht':('frame',TL),'anb_gepaeck':('frame',(0,-796,722)),'anb_spoiler':('frame',(0,-790,664)),'anb_extra':('frame',(0,-884,694)),'anb_deko':('frame',(0,-838,700)),
       'anb_bug':('frame',(0,120,170)),'anb_buegel':('frame',(0,60,300)),'anb_verkleidung':('steer',LC),'anb_verkleidung_rahmen':('frame',(0,270,820)),'anb_tacho':('steer',SPC),'anb_sponsor':('frame',(0,-420,520))}
    for q,s in(('l',-1),('r',1)):m.update({'ik_foot_'+q:('frame',(s*178,62,318)),'ik_pass_foot_'+q:('frame',(s*168,-432,318)),'ik_pass_hand_'+q:('frame',(s*84,-812,800)),'anb_raste_'+q:('frame',(s*126,48,308)),'anb_blinker_v'+q:('steer',BVF*[s,1,1]),'anb_blinker_h'+q:('frame',(s*44,-806,648),(0,-1,0))})
    B.marken(m)
    for n,e in(('speedo','steer'),('speedo_nadel','speedo')):nd(n,e,(lambda:needle().xf(S=(SPS,SPS,SPS)).xf(np.stack([np.cross(DU,DN),DU,DN],1),SPC)) if n!='speedo' else None,SPC,dirR(DU,DN))
    return B.fertig()
def sattelhalter():
    p=P();p.add(ext(fillet([(-16,20),(16,20),(-22,96),(-52,86)],[8,8,8,8],20,True),-3,3,1.2).xf(V3([FR@V3([0,1,0]),FR@V3([0,0,1]),[1,0,0]]).T,fp(66,-14,0)),'schwarz');return p
if __name__=='__main__':
    if len(sys.argv)<2:import moped_sr50_tex;moped_sr50_tex.dekor_sr50()                # volles Backen: Abziehbilder gleich mit
    hauptprogramm('sr50',build,{'schild':dict(cam=(-.75,-1.5,1.35),look=(0,.12,.62),lens=48),'hinten':dict(cam=(.35,-3.2,1.0),look=(0,-.4,.5),lens=80),'front':dict(cam=(-.5,3.4,.95),look=(0,.3,.58),lens=70),'h34l':dict(cam=(-1.9,-2.5,1.2),look=(0,-.05,.5),lens=52),
 'fl':dict(cam=(-1.77,.084,.775),look=(0,.084,.775),lens=26,w=1300,h=900)})
