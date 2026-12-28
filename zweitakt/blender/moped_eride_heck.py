#!/usr/bin/env python3
"""Sitzbank (lang, kurz), Akkudeckel mit glaenzenden Blenden, Schluesselschalter, Ladebuchse, Heckkotfluegel und Ruecklicht des E Ride Pro SR."""
from moped_eride_front import *
from moped_eride_rahmen import _netz2d
from scipy.interpolate import PchipInterpolator
def kurve(pts):
    q=V3(sorted(pts),float);return PchipInterpolator(q[:,0],q[:,1],extrapolate=True)
# ---------------------------------------------------------------- Sitzbank: Schnitte quer (x) entlang y
SO=[(150,898),(144,896),(78,885),(30,869),(-65,858),(-162,849),(-259,850),(-356,860),(-455,877),(-555,892),(-622,903),(-652,905.5),(-657,904),(-660,900)]
SU=[(150,890),(144,884),(69,828),(-20,792),(-85,769),(-141,755),(-180,760),(-304,799),(-440,831),(-578,866),(-640,882),(-656,886),(-660,888)]
SW=[(150,50),(144,56),(130,62),(69,74),(0,82),(-70,87),(-141,88),(-304,85),(-440,78),(-578,65),(-625,57),(-648,50),(-657,43),(-660,36)]
QN=(81,6,-79,-155,-233,-311,-390)                                                     # Quernaehte der langen Bank (aus den Fotos)
def _rippe(y,z):
    """Quernaehte: 3 mm tiefe Rille, daneben wird der Bezug leicht hochgezogen"""
    r=0.
    for c in QN:r=r-3.1*np.exp(-((y-c)/3.4)**2)+.8*np.exp(-((abs(y-c)-19)/11.)**2)
    return r
def _bankschnitte(yy,o,u,w,rippen=True,z=0.):
    """je y ein geschlossener Halbschnitt: Unterkante aussen -> Flanke -> Schulter -> Mitte (x >= 0)"""
    Q=[]
    for y in yy:
        zo,zu,b=float(o(y)),float(u(y)),float(w(y));h=zo-zu;bt=b-min(24.,h*.30)-2;r=min(17.,h*.42);A=V3([(b-6,zu),(b-1.5,zu+1.5),(b,zu+min(7,h*.2))]);
        s1=V3([(b,zu+min(7,h*.2)),(bt+r*.55,zo-r-1.5)]);fl=np.stack([s1[0]*(1-t)+s1[1]*t+[2.4*math.sin(math.pi*t),0] for t in np.linspace(0,1,7)[1:]])
        aw=np.linspace(0,1,7)[1:];ec=np.stack([(1-t)**2*fl[-1]+2*t*(1-t)*V3([bt+r*.12,zo-2.2])+t*t*V3([bt-r,zo-1.2]) for t in aw]);k=_rippe(y,0) if rippen else 0.
        x=np.linspace(1,0,6)[1:]*(bt-r);mi=np.c_[x,zo-1.2*(x/(bt-r))**2+k]
        if rippen:                                                                     # Rille laeuft ueber die Schulter bis auf die Flanke aus
            ec=ec+np.c_[k*np.linspace(.75,.1,6),k*np.linspace(.5,1.,6)];fl=fl+np.c_[k*np.linspace(0,.8,6),0*fl[:,0]]
        c=np.concatenate([A,fl,ec,mi]);Q.append(np.c_[c[:,0],np.full(len(c),y),c[:,1]])
    return V3(Q)
def _bankkoerper(Q):
    """Halbschnitte spiegeln, Boden und Enden schliessen"""
    V=np.concatenate([Q[:,:],Q[:,::-1][:,1:]*[-1,1,1]],1);g=grid(V);n=len(V);b=grid(np.stack([V[:,-1],V[:,0]],1));e=[]
    for i,f in((0,False),(n-1,True)):
        c=V[i].mean(0);r=V[i];T=[[j,(j+1)%len(r),len(r)] for j in range(len(r))];k=Geo(np.vstack([r,c]),np.array(T));e.append(k.flip() if f else k)
    g=join([g,b]+e);v=g.V;t=g.T;a=np.einsum('ij,ij->i',v[t[:,0]],np.cross(v[t[:,1]],v[t[:,2]])).sum();return g if a>0 else g.flip()
def nahtlinie(Q,k,ab=8.,r=.9):
    """Stichreihe auf der Schulterkante beidseits"""
    c=Q[:,k]+[0,0,.3];return P(*[(tube(c*[s,1,1],r,5,caps=None),'sitz',None) for s in(1,-1)])
def quernaht(Q,yy):
    """Doppelnaht: zwei Fadenreihen neben jeder Rille, ueber die ganze Oberseite bis zur Kante"""
    p=P()
    for c in QN:
        for d in(-5.2,5.2):
            h=np.stack([np.interp(c+d,yy,Q[:,j,m]) for j in range(5,Q.shape[1]) for m in(0,1,2)]).reshape(-1,3);v=np.concatenate([h,h[::-1][1:]*[-1,1,1]]);l=np.linalg.norm(np.diff(v,axis=0),axis=1).sum();q=resample(v,int(l/5.5)|1);q[:,2]+=.12;p.add(tube(q,np.where(np.arange(len(q))%2,.66,.34),3,caps=None),'sitz')
    return p
def bank_lang():
    yy=np.concatenate([[c+d for d in(-12,-6.4,-3.4,-1.6,0,1.6,3.4,6.4,12)] for c in QN]+[np.arange(150,96,-9.),np.linspace(-420,-610,10),np.linspace(-625,-660,9)]+[[(a+b)/2] for a,b in zip(QN[:-1],QN[1:])]);yy=np.unique(np.round(yy,2));o,u,w=kurve(SO),kurve(SU),kurve(SW);Q=_bankschnitte(yy,o,u,w);p=P();p.add(_bankkoerper(Q),'sitz');i=np.unique(np.r_[0:len(Q):3]);p+=nahtlinie(Q[i],9)
    p+=quernaht(Q,yy);p+=bankschale(yy[::4],u,w);return p
SK=[(146,898),(140,896),(78,886),(30,871),(-65,858),(-162,850),(-240,851),(-300,858),(-345,872),(-372,884)]
def bank_kurz():
    """kurze Bank der Serie; dahinter bleibt der Heckrahmen mit Abdeckung frei"""
    o=kurve(SK);u=kurve([q for q in SU if q[0]>-200]+[(-304,801),(-350,824),(-372,850)]);w=kurve([q for q in SW if q[0]>-200]+[(-304,82),(-350,66),(-372,42)]);yy=np.unique(np.concatenate([np.linspace(146,-340,40),np.linspace(-340,-372,8)]))[::-1];Q=_bankschnitte(yy,o,u,w,False);p=P();p.add(_bankkoerper(Q),'sitz');p+=nahtlinie(Q[::2],9);p+=bankschale(yy[::4],u,w)
    y=np.linspace(-352,-600,16);zz=np.interp(y,[-600,-352],[872,815]);b=np.interp(y,[-600,-352],[50,68]);R=[np.c_[v*bb,np.full(9,yy_),z_+4*(1-v*v)] for yy_,z_,bb in zip(y,zz,b) for v in [np.linspace(-1,1,9)]];p.add(schale(V3(R)[::1],3.),'plastik');return p
def bankschale(yy,u,w):
    """schwarze Grundplatte, 4 mm Rand unter dem Bezug"""
    Q=[];yy=yy[(yy<120)]
    for y in yy:b=float(w(y))-3.;z=float(u(y))-3.4;v=np.linspace(-1,1,5);Q.append(np.c_[v*b,np.full(5,y),np.full(5,z)])
    Q=V3(Q);return P((schale(Q[::-1] if _hoch(Q)<0 else Q,3.4),'plastik',None))
def _hoch(Q):return float(np.cross(Q[1,0]-Q[0,0],Q[0,1]-Q[0,0])[2])
# ---------------------------------------------------------------- Akkudeckel
BL=[(262,850),(256,843),(205,824),(180,815),(115,789),(49,773),(-4,744),(-60,748),(-138,756),(-137,766),(-80,772),(-2,820),(74,858),(141,885),(196,882),(236,868)]
def _flanke(y,z):
    """Aussenkontur x der Sitzbank an der Stelle (y, z)"""
    o,u,w=kurve(SO)(y),kurve(SU)(y),kurve(SW)(y);h=o-u;bt=w-np.minimum(24.,h*.30)-2;r=np.minimum(17.,h*.42);za=u+np.minimum(7,h*.2);zb=o-r-1.5;t=np.clip((z-za)/np.maximum(zb-za,1e-3),0,1);return w+(bt+r*.55-w)*t
def _deck(y):return np.interp(y,[140,200,240,264],[74,68,60,50])
def _blendenkurven():
    """Verlaeufe der Seitenblende ueber y, einmal weich gezogen, damit der glaenzende Lack ohne Flecken spiegelt: Breite unten, Beginn der Woelbung, Oberkante, Breite an der Oberkante"""
    from scipy.ndimage import gaussian_filter1d
    y=np.arange(-170,291,2.);i=lambda a,b:np.interp(y,a,b);b=i([-140,-60,0,60,120,180,220,262],[89.5,91.5,93,93,89,80,70,57]);m=i([-140,-60,0,60,140,200,262],[752,750,770,790,822,836,846]);zo=i([-137,-80,-2,74,140,196,236,262],[766,772,820,858,888,884,868,850])
    k=np.clip((y-138)/26.,0,1);a=_flanke(np.clip(y,-140,149.),np.minimum(zo,884.))+2.8;c=i([60,104,140],[40,67,74.5]);xo=np.where(y<164,np.maximum(a,c),0)*(1-k)+(_deck(np.maximum(y,140.))+1.2)*k
    return (y,)+tuple(gaussian_filter1d(v,4.5,mode='nearest') for v in(b,m,zo,xo))
_BK=_blendenkurven()
def _bm(y,f=0.):return np.interp(y,_BK[0],_BK[2]+(_BK[3]-_BK[2])*f)                         # Hoehenlinien: 0 = Beginn der Woelbung, 1 = Oberkante
def _bx(y,z):
    """halbe Breite der Seitenblende: unten breit mit Woelbung, oben an die Bank bzw. an das Mittelteil angelegt"""
    y=np.asarray(y,float);z=np.asarray(z,float);b,m,zo,xo=(np.interp(y,_BK[0],v) for v in _BK[1:]);t=np.clip((z-m)/np.maximum(zo-m,6.),0,1.3);return b+(xo-b)*t**2+2.2*np.sin(t*math.pi)**2
FE=[(172,869),(123,847),(100,855),(150,876)]                                              # Fenster oben an der Kante
FU_=[(60,930),(64,902),(100,843),(111,799),(116,740)]                                   # Fuge zwischen vorderer Haube und Seitenblende
_KN=kurve([(40,846),(100,842),(160,835),(210,831),(240,840),(262,851)]);_XK=kurve([(40,101),(100,101),(135,99.6),(170,95.5),(205,87.5),(236,76),(262,60)]);_XO=kurve([(40,58),(70,58.5),(100,65),(140,73.5),(175,71.),(210,65.5),(240,60),(262,55)]);_ZO=kurve([(40,848),(74,858),(110,874),(140,886),(168,885),(196,882),(236,868),(262,852)]);_ZU=kurve([(40,771),(115,789),(180,815),(205,824),(256,843),(264,848)])
def _knick(y):return _KN(np.clip(y,40,262))
def _hx(y,z,teil=None):
    """vordere Haube wie eine Schaufel: am Knick am breitesten, darueber schraeg zur Oberkante, darunter eingezogen; nur ruhige Kurven, damit der Lack sauber spiegelt"""
    y=np.clip(np.asarray(y,float),40,262);z=np.asarray(z,float);xk=_XK(y);zk=_KN(y);zo=np.maximum(_ZO(y),zk+7);t=np.clip((z-zk)/(zo-zk),-.2,1.25);oben=xk+(_XO(y)-xk)*np.where(z>=zk,t,(z-zk)/(zo-zk));unten=xk-.36*(zk-z)
    if teil=='o':return oben
    d=oben-unten;k=5.5;return np.minimum(oben,unten)-np.maximum(k-np.abs(d),0)**2/(4*k)                                     # Knick mit weichem Radius
def tafel(g2,f,tief=4.2,step=11.,wand=1.,mat='lack2',teile=(None,),linien=()):
    """gewoelbte Kunststofftafel: ebene Flaeche g2 (y,z) auf x=f(y,z) gelegt, runde Kante und Rand nach innen; Normalen aus der Formel = ruhige Spiegelung"""
    import shapely
    p=P();kern=shapely.segmentize(g2.buffer(-1.8,join_style='mitre'),8.)                      # gleiche Randpunkte fuer Flaeche und Kante, sonst klaffen feine Spalten
    netz=kern
    if linien:                                                                            # Knicklinien als feste Netzkanten: die Facette darunter bleibt glatt
        li=shapely.MultiLineString([shapely.LineString(o) for o in linien]);kern=shapely.snap(kern,kern.boundary.intersection(li),1e-6);netz=shapely.MultiPolygon([q for q in shapely.get_parts(shapely.polygonize([shapely.unary_union([kern.boundary,li])])) if kern.contains(q.representative_point())])
    for tl in teile:
        k=netz
        if tl:o=[(y,float(_knick(y))) for y in np.arange(40,276,7.)];k=netz.intersection(Polygon(o+([(276,1000),(40,1000)] if tl=='o' else [(276,600),(40,600)])))
        fx=(lambda y,z:f(y,z,tl)) if tl else f
        for q in(k.geoms if hasattr(k,'geoms') else [k]):
            if q.geom_type!='Polygon' or q.area<4:continue
            g=fluche(V3(q.exterior.coords)[:-1],0.,[V3(u.coords)[:-1] for u in q.interiors],step);g=clean(Geo(np.c_[fx(g.V[:,0],g.V[:,1]),g.V[:,0],g.V[:,1]],g.T));y,z=g.V[g.T][...,1],g.V[g.T][...,2];N=np.stack([np.ones_like(y),-(fx(y+3,z)-fx(y-3,z))/6,-(fx(y,z+3)-fx(y,z-3))/6],-1);p.add(Geo(g.V,g.T,None,N/np.linalg.norm(N,axis=-1,keepdims=True)),mat)
    for ring,s in [(q.exterior,1) for q in(kern.geoms if hasattr(kern,'geoms') else [kern])]+[(u,-1) for q in(kern.geoms if hasattr(kern,'geoms') else [kern]) for u in q.interiors]:
        c=ccw(V3(ring.coords)[:-1]);d=np.roll(c,-1,0)-np.roll(c,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9;n=np.c_[d[:,1],-d[:,0]]*s;K=[]
        for a,h in((0,0),(1.1,-.5),(1.8,-1.8),(1.9,-tief),((1.9-2.9*wand,-tief-.2) if s>0 else (2.0,-9.5))):q=c+n*a;K.append(np.c_[f(q[:,0],q[:,1])+h,q])
        g=grid(np.stack(K),False,True);p.add(g if s>0 else g.flip(),mat)
    return p
@cached
def blende(stand=14):
    """rechts: hintere glatte Blende und davor, durch eine Fuge getrennt, die vorstehende kantige Haube mit eckigem Fenster (zwei Schlitze)"""
    import shapely
    A=Polygon(fillet(BL,[10,8,20,20,20,20,10,20,3,3,30,60,60,18,24,16],14,True)).buffer(0);l=shapely.LineString(FU_);vorn=Polygon(FU_+[(400,740),(400,930)]);F=Polygon(fillet(FE,2.5,14,True)).buffer(0);p=P()
    p+=tafel(A.difference(vorn.buffer(2.7,join_style='mitre')),_bx,4.2,step=60.,linien=[[(y,float(_bm(y,f))) for y in np.arange(-146,130,8.)] for f in(0.,.2,.38,.55,.71,.87)]);h=A.intersection(vorn.buffer(-2.7,join_style='mitre')).buffer(-3).buffer(3,quad_segs=3);p+=tafel(h.difference(F.buffer(1.8,join_style='mitre')),_hx,18.,step=9.5,linien=[[(y,float(_knick(y))+d) for y in np.arange(40,276,7.)] for d in(-5.,0.,5.)])
    # Fensterboden, Steg zwischen den beiden Schlitzen
    V,T=_netz2d(shapely.segmentize(F.buffer(3.),10.));p.add(Geo(np.c_[_hx(V[:,0],V[:,1],'o')-9.3,V],T),'plastik');a,b=V3(FE[0]),V3(FE[1]);c,d=V3(FE[3]),V3(FE[2]);s=shapely.LineString([(a+c)/2+(b-a)*.02,(b+d)/2]).buffer(2.,cap_style='flat').intersection(F.buffer(-1.));p+=tafel(s.buffer(1.8,join_style='mitre'),lambda y,z:_hx(y,z,'o')-1.6,7.6,mat='lack2')
    # dunkler Grund der Fuge
    q=resample(V3(l.intersection(A.buffer(-3.)).coords),9);t=np.c_[_bx(q[:,0],q[:,1])-3.2,q];p.add(schale(np.stack([t+[0,-9,0],t+[0,8,0]],1),1.),'plastik');return p
def akkudeckel():
    p=blende().both();q=P();q.add(yz(platte(fillet([(-132,744),(-60,730),(-4,716),(16,730),(90,768),(165,800),(160,832),(66,818),(-20,785),(-85,763),(-132,754)],[3,10,6,6,20,6,8,20,20,20,3],20,True),-1.2,1.2,.6,1,(),30.,True),76),'plastik');p+=q.both()
    # mattes Mittelteil vor der Bank, vorn abfallend
    y=np.array([160,150,140,150,170,190,210,230,246,258,264.])[2:];z=np.interp(y,[140,165,190,215,240,264],[890,893,887,876,862,845]);b=np.interp(y,[140,170,200,240,264],[71.5,70.2,68,60,50]);Q=[]
    for yy_,zz,bb in zip(y,z,b):v=np.linspace(-1,1,13);Q.append(np.c_[v*bb,yy_-10*v*v*(yy_>235),zz-9*np.abs(v)**3])
    p.add(schale(V3(Q) if _hoch(V3(Q))>0 else V3(Q)[::-1],3.),'plastik')
    c=V3([0,193,884.]);n=unit(V3([0,.44,.9]));M=aim(n);p.add(lathe([(25,-6),(25,2),(23.6,3.6),(17,3.6),(16,1.6),(12,1.6)],40,.8).xf(M,c),'bruenier');p.add(lathe([(12.4,1),(12.4,4.4),(11.4,5.4),(0,5.4)],30,.6).xf(M,c),'gabelalu');p.add(ext(rrect(3,11,1),5.3,5.7,.1,k=1,bot=False).xf(M,c),'plastik')
    c=V3([0,234,866.]);M=aim(unit(V3([0,.56,.83])));p.add(rev([(9,-3),(13,-3),(13.6,0),(13,3),(9,3.4),(8.4,0)],28,closed_prof=True).xf(M,c),'bruenier')
    return p
# ---------------------------------------------------------------- Heckkotfluegel, Ruecklicht
KO=[(-882,933),(-860,932),(-789,922),(-700,905),(-662,896),(-620,884),(-548,864)];KB=[(-882,7),(-872,20),(-850,31),(-800,41),(-720,50),(-640,56),(-548,58)]
def kotfluegel_hinten():
    """schmale lange Oberschale mit Mittelgrat, darunter der kurze innere Fluegel"""
    o,b=kurve(KO),kurve(KB);y=np.concatenate([np.linspace(-548,-850,16),[-862,-872,-882]]);v=np.array([-1,-.97,-.9,-.62,-.3,-.08,0,.08,.3,.62,.9,.97,1]);d=np.array([1,.8,.55,.32,.16,.05,0,.05,.16,.32,.55,.8,1]);p=P();Q=V3([np.c_[v*float(b(k)),np.full(13,k),float(o(k))-d*np.interp(k,[-882,-800,-548],[5,20,24])] for k in y]);p.add(schale(Q if _hoch(Q)>0 else Q[::-1],2.8),'lack2')
    o=kurve([(-846,905),(-823,901),(-720,881),(-602,850),(-518,828)]);b=kurve([(-846,22),(-823,34),(-720,42),(-602,46),(-518,48)]);y=np.linspace(-518,-846,14);d=np.abs(v)**2.2;Q=V3([np.c_[v*float(b(k)),np.full(13,k),float(o(k))-d*8] for k in y]);p.add(schale(Q if _hoch(Q)>0 else Q[::-1],2.6),'plastik')
    for x in(-30,30):p+=bolt(6,12,3,typ='inbus').xf(t=(x,-572,float(kurve(KO)(-572))-3.4))
    for x in(-20,20):p+=bolt(6,12,3,typ='inbus').xf(aim((0,.1,-1)),(x,-562,float(o(-562))-3.2))
    return p
TL=V3([0,-838,884.])
def ruecklicht():
    """schmale LED-Leiste unter dem Kotfluegel"""
    M=np.stack([V3([1.,0,0]),unit(V3([0,-.18,1.])),V3([0,0,0.])],1);M[:,2]=np.cross(M[:,0],M[:,1]);M[:,2]*=-1 if M[1,2]>0 else 1;M=np.stack([V3([1.,0,0]),M[:,1],M[:,2]],1);p=P();p.add(ext(rrect(88,20,5),-14,6,2,k=2).xf(M,TL),'plastik');p.add(ext(rrect(80,13,3.4),5,9,1.6,k=2,bot=False).xf(M,TL),'licht_hinten')
    for x in(-30,30):p.add(rev([(4,0),(4,17)],10).xf(t=TL+[x,8,4]),'schraube')
    return p
def kennzeichenarm():
    """gekanteter 3-mm-Blechstreifen: flach unter dem inneren Kotfluegel (zwei Schrauben), vor dem Ruecklicht hinunter, schraeg nach hinten und flach auf die Rueckseite des Kennzeichenhalters (zwei Schrauben); nur zu sehen, wenn der Serienhalter montiert ist"""
    c=fillet([(0,-756,882.),(0,-802,890.4),(0,-816,862),(0,-887.6,838),(0,-891.4,800)],[0,8,12,9,0],8);p=P();p.add(sweep(c,V3([(-1.5,-22),(1.5,-22),(1.5,22),(-1.5,22)]),up=V3([1.,0,0])),'plastik')
    for x in(-12,12):p+=bolt(6,11,3,typ='inbus').xf(aim((0,.18,-.98)),(x,-771,883.2));p+=bolt(6,11,3,typ='inbus').xf(aim((0,1,.1)),(x,-888.5,813))
    return p
KEN_O=V3([0,-896.,802.]);KEN_A=math.radians(5.4);KEN_V=V3([0,math.cos(KEN_A),-math.sin(KEN_A)]);KEN_U=V3([0,math.sin(KEN_A),math.cos(KEN_A)])
def kennzeichenhalter():
    """Serienhalter: Grundplatte mit Langloechern hinter dem Schild (Schildmitte KEN_O), unten eine Lasche mit rotem Rueckstrahler; haengt am gekanteten Blech unter dem Kotfluegel"""
    M=np.stack([V3([1.,0,0]),KEN_V,KEN_U],1);R=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float);w=lambda x,y,z:KEN_O+M@V3([x,y,z]);p=P()
    H=[V3([(x+a,z+b) for a,b in((-9,-2.4),(9,-2.4),(11,0),(9,2.4),(-9,2.4),(-11,0))]) for x in(-32,32) for z in(-43,43)]
    p.add(ext(rrect(108,128,9),0,2.5,.6,H,k=1).xf(M@R,w(0,3.5,0)),'schwarz')
    p.add(ext(rrect(46,30,4),0,2.5,.6,k=1).xf(M@R,w(0,3.5,-72)),'schwarz');p.add(ext(rrect(72,19,5),0,5.4,1.2,k=2).xf(M@R,w(0,1.,-79)),'schwarz');p.add(ext(rrect(66,14,3.5),0,2.2,1.,k=2).xf(M@R,w(0,-4.2,-79)),'licht_hinten')
    return p+kennzeichenarm()
def kabel_rahmen():
    """hintere Bremsleitung, Kabelbuendel links um den Lenkkopf und zwei dicke Motorkabel; alles beginnt im Rahmen, nichts kreuzt die Lenkung"""
    p=P();p.add(tube(spline([V3([-30,290,800]),V3([-33,287,762]),V3([-50,266,702]),V3([-64,232,628]),V3([-65,208,510]),V3([-62,182,420])],30),2.6,8),'kabel')
    # drei Leitungen: vom Akkudeckel um das Lenkrohr herum, vor dem Rahmenholm hinunter, hinter das Steuergeraet
    for i in range(3):
        o=V3([5.4*i,0,0]);p.add(tube(spline([V3([-22,249,845])+o*.8,V3([-25,247,872])+o*.8,V3([-31,266,893])+o+[0,0,1.5*(i==1)],V3([-36,296,891])+o,V3([-40,320,872])+o*.7,V3([-43,330,836])+o*.4,V3([-44,325,794])+o*.6,V3([-45,302,752])+o,V3([-46,264,716])+o,V3([-42,226,738])+o,V3([-30,190,770])+o],38),2.2,7),'kabel')
    p+=kabelbinder(V3([-28,281,895]),unit(V3([-5,30,-1.])),8.8,m='gummi')
    # zwei dicke Motorkabel links am Steuergeraet hinunter, unten hinter das Fachwerk
    K=[(-14,284,802),(-20,280,772),(-40,260,742),(-59,236,716),(-61,224,650),(-61.5,213,560),(-68,199,505),(-71.5,177,458),(-68,150,436),(-56,120,418),(-40,92,392)]
    for dy,dz,dx in((0,0,0),(-9.4,-1.6,1.5)):p.add(tube(spline([V3(k,float)+[dx if i<9 else 0,dy,dz*(1+.8*(i>6))] for i,k in enumerate(K)],34),4.,9),'kabel')
    for x,y,r in((-14,284,6.6),(-12.5,274.6,6.6),(-30,290,5.)):p.add(lathe([(r-2.4,-5),(r,-4),(r+2,-1.4),(r+2,1),(r-2.4,1)],16,.5).xf(t=(x,y,float(np.interp(y,[260,290,300],[799,791,794])))),'gummi')
    # Hupe unter dem Lenkkopf, Halter am Knotenblech
    c=V3([2,262,712.]);n=unit(V3([0,.76,-.65]));M=aim(n);p.add(lathe([(0,-20),(9,-20),(10,-15),(25,-12),(28.6,-9),(29,-4),(28,-1.6),(25.4,0),(23,-1.4),(12,1.2),(9,2.4),(0,2.6)],28,1.2).xf(M,c),'schwarz');p+=bolt(6,10,4,typ='mutter').xf(aim(-n),c-n*22.4)
    h=c-n*21.;p.add(sweep(np.stack([h+[0,-5,-7],h+[0,5,9],V3([2,257,775]),V3([2,257,800.5])]),V3([(-7,-1.2),(7,-1.2),(7,1.2),(-7,1.2)]),up=V3([1.,0,0])),'bruenier')
    for a,b in((4,5),(5,6)):c=(V3(K[a])+V3(K[b]))/2.+[.6,-4.8,-.8];d=unit(V3(K[b],float)-V3(K[a]));p.add(ext(rrect(21,10.6,5),-2.2,2.2,.6,k=1).xf(np.stack([unit(np.cross(d,[1.,0,0])),np.cross(d,unit(np.cross(d,[1.,0,0]))),d],1),c),'gummi')
    p+=kabelbinder(V3([-29,265.6,756]),unit(V3(K[2],float)-V3(K[1])),8.8,m='gummi')
    for z in(640,520):
        y=float(np.interp(z,[420,500,600,668],[182,205,226,258]));p.add(ext(rrect(14,12,3),-4,4,1,k=1).xf(t=(-63,y,z)),'gummi')
    p.add(rev([(5,-9),(5,9)],12).xf(t=(-62,181,412)),'gummi');return p
def leitung_schwinge():
    """Bremsleitung auf dem linken Schwingenarm bis zur Zange"""
    p=P();a=rad(74);q=[(-69.8,-158,446),(-69.8,-181,457),(-71.5,-199,474),(-86,-224,487),(-93,-290,512),(-93,-340,506),(-92,-440,452),(-92,-520,408),(-84,-566,404),(-80,-584,440),(-84,-592,452)];p.add(tube(spline([V3(k,float) for k in q],34),2.6,8),'kabel')
    for y,z in((-290,511),(-440,452)):p.add(ext(rrect(10,14,3),-4,4,1,k=1).xf(aim((0,-1,-.4)),(-92,y,z-1)),'gummi')
    return p
