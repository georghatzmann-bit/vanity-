#!/usr/bin/env python3
"""Kawasaki Ninja 125: Gitterrohrrahmen, Motor, Kühler, Krümmer mit offenem Rohr, Serien-Endtopf, Gabel unten, untere Brücke, Schwinge, Kettenschutz, Federbein, Rasten, Hebel, Ständer, Behälter.
Maße mm, ausgefedert. Farbe 'schwarz' = Rahmenlack (colors.rahmen, lindgrün). Alles Schwarze ist 'kasten' oder 'plastik'."""
from moped_ninja_rad import *
from moped_ninja_rad import _vol
import moped_teile_lib as T
from moped_teile_lib import YZ
from moped_technik import zug,kabelbinder
from moped_auspuff import Bahn,rohr
from moped_ninja_blech import Falz,schale as schale_falz
from shapely.geometry import Point
SILB=dict(b=None,abrieb=-.1)
def fein(p,mx=60.):
    """große ebene Dreiecke teilen (Kanten halbieren), sonst zieht die Verschattung Streifen"""
    def g1(g):
        V=[tuple(v) for v in np.asarray(g.V,float)];T=[tuple(t) for t in g.T]
        for _ in range(4):
            M={};N=[];n0=len(T)
            def m(a,b):
                k=(min(a,b),max(a,b))
                if k not in M:
                    A,B=V3(V[a]),V3(V[b]);M[k]=None if np.linalg.norm(A-B)<=mx else len(V)
                    if M[k] is not None:V.append(tuple((A+B)/2))
                return M[k]
            for t in T:
                e=[m(t[i],t[(i+1)%3]) for i in range(3)];c=sum(x is not None for x in e)
                if c==0:N.append(t)
                elif c==3:N+=[(t[0],e[0],e[2]),(e[0],t[1],e[1]),(e[2],e[1],t[2]),(e[0],e[1],e[2])]
                elif c==1:i=[x is not None for x in e].index(True);a,b,d=t[i],t[(i+1)%3],t[(i+2)%3];N+=[(a,e[i],d),(e[i],b,d)]
                else:i=[x is None for x in e].index(True);a,b,d=t[i],t[(i+1)%3],t[(i+2)%3];u,w=e[(i+1)%3],e[(i+2)%3];N+=[(u,d,w),(a,b,u),(a,u,w)]
            T=N
            if len(T)==n0:break
        return Geo(V3(V),np.asarray(T,int))
    return P(*[(g1(g),m,b) for g,m,b in p.it])
def wig(b,s,r,k=1.):
    """geschuppte Schweißraupe um die Bahn, sparsam"""
    m=int(max(14,min(30,2*math.pi*r/5.2)));n=m*2;a=np.arange(n+1)*2*math.pi/n;R=1.6*k*np.where(np.arange(n+1)%2,.72,1.12);return tube(np.stack([r*np.cos(a),r*np.sin(a),.3*np.sin(a*3)],1),R,4,caps=None,exakt=True).xf(b.M(s),b.p(s))
def sp(p):return p+p.mir()
def rund(pts,r,step=20):return fillet([V3(p,float) for p in pts],r,step,True)
def plz(o,x,t,m='schwarz',bev=.8,h=(),r=0,k=1):
    """Blech in der y-z-Ebene bei x (Mitte), Dicke t"""
    return P((T.platte(rund(o,r) if np.ndim(r)>0 or r else V3(o),t,x,bev,h,k=k),m,None))
def sbolt(x,y,z,d=8,typ='hex',s=1,**k):return bolt(d,typ=typ,**k).xf(aim((s,0,0)),(x,y,z))
def schale(Q,d=2.4):
    """Punktgitter der Außenhaut (außen = du x dv) -> geschlossene Schale der Dicke d"""
    Q=np.asarray(Q,float);a=np.gradient(Q,axis=0);b=np.gradient(Q,axis=1);n=np.cross(a,b);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;I=Q-n*d
    def r(A,B,w):
        g=grid(np.stack([A,B],1));v=g.V[g.T];return g if np.sum(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])*w[g.T[:,0]//2])>0 else g.flip()
    return voll(clean(join([grid(Q),grid(I).flip(),r(I[0],Q[0],Q[0]-Q[1]),r(Q[-1],I[-1],Q[-1]-Q[-2]),r(Q[:,0],I[:,0],Q[:,0]-Q[:,1]),r(I[:,-1],Q[:,-1],Q[:,-1]-Q[:,-2])])))
def facette(aussen,innen,x0,x1,x2,m='kasten'):
    """Formstück mit geraden Flächen: Rand bei x0..x1, kleinere Kuppe bei x2 (Punkte paarweise)"""
    A=V3(aussen);I=V3(innen);R=[np.c_[np.full(len(A),x),q] for x,q in((x0,A),(x1-1.2,A),(x1,A+(I-A)*.04),(x2-.7,A+(I-A)*.94),(x2,A+(I-A)*1.04))];return P((voll(loft(R)),m,None))
def huellen(H,r,m='gummi',klemm=True,n=40):
    c=spline(H,max(8,int(n*.9)));p=P((tube(c,r,12,exakt=False),m,None))
    if klemm:
        c=spline(H,n)
        for a,b in((c[1],c[3]),(c[-2],c[-4])):p.add(rev([(r-.4,-4),(r+1.4,-4),(r+1.4,4),(r-.4,4)],18).xf(aim(b-a),a+unit(b-a)*7),'edelstahl')
    return p
# ================================================================ Rahmen: Gitterrohr
OR=[(-40,345,832),(-73,316,811),(-111,266,783.5),(-138,216,757.5),(-145,164,735.5),(-141,112,712.5),(-132,75,702),(-122,37,689),(-127,-26,643),(-126,-107,571)]                                        # hinten nach v1_0053 + foto_heck geschnitten
UR=[(-40,396,776),(-85,278,663),(-105,197,623),(-118,34,578),(-120,-75,551)]
ST_=[((-111,264,783),(-105,192,623),11.5),((-128,70,696),(-108,171,623),11.5),((-103,223,630),(-95,161,455),11.5),((-112,118,597),(-97.5,177,501),11.),((-98,-262,700),(-110,-204,592),12.)]
HO=[(-125,-20,655),(-90,-258,708),(-93,-366,746),(-78,-440,752),(-74,-500,770),(-72,-545,804),(-72,-590,844),(-72,-620,868)];HU=[(-110,-183,561),(-110,-226,594),(-110,-366,648),(-105,-437,746),(-92,-560,846)]
PL=[(-60,535),(-64,566),(-77,593),(-99,615),(-118,581),(-136,571),(-164,571),(-184,583),(-214,609),(-236,612),(-243,588),(-222,568),(-197,547),(-183,525),(-178,490),(-173,455),(-171,432),(-169,412),(-166,386),(-162,352),(-157,330),(-153,312),(-146,293),(-136,290),(-124,306),(-121,330),(-120,380),(-118,440),(-112,480),(-104,516),(-88,533)]
def rahmen():
    """Lenkkopf mit Knotenblechen, zwei Hauptrohre je Seite, Streben, Gussplatten am Schwingenlager, Heckrahmen, Laschen"""
    L0,L1=fp(0,-OFF,494),fp(0,-OFF,618);a=lambda t:L0+(L1-L0)*t;c2=[(a(.875),V3([56,307,818]),22.,16.5),(a(.27),V3([56,354,736]),21.,14.5)]
    def kopf(x,y,z):
        ax=np.abs(x);d=s_cyl(x,y,z,tuple(L0),tuple(L1),29.5,2.)
        for p0,p1,r0,r1 in c2:d=smin(d,s_cap(ax,y,z,tuple(p0),tuple(p1),r0,r1),9)
        w=smax(np.abs(ax-14-(400-y)*.26)-3.2,s_poly(y,z,V3([(402,800),(330,822),(300,792),(352,736),(420,760)])),2.);d=smin(d,w,6)
        q=V3([x*0,y-L0[1],z-L0[2]]) if 0 else None;u=(y-L0[1])*FU[1]+(z-L0[2])*FU[2];s=np.sqrt(x*x+(y-L0[1]-u*FU[1])**2+(z-L0[2]-u*FU[2])**2);return smax(d,21.5-s,1.)
    p=P((sdf_geo(kopf,(-86,280,700),(86,470,886),3.2,tris=3300),'schwarz',None))
    for u in(498,616):p.add(rev(fillet([(21.4,-5),(33,-5),(33.6,-4),(33.6,4),(33,5),(21.4,5)],.6,60),32).xf(FR,fp(0,-OFF,u)),'schwarz')
    q=P();q.add(tube(spline(OR,24)[2:],12.7,14),'schwarz');q.add(tube(spline(UR,15)[1:],14,14),'schwarz')
    for s0,s1,r in ST_:q.add(tube([s0,s1],r,12),'schwarz')
    h=spline(HO[:4],14);k=int(np.argmax(h[:,1]<-200));q.add(tube(h[:k+1],11,12),'schwarz');q.add(tube(np.r_[h[k:],[V3(e) for e in HO[4:]]],10.8,12,caps='round'),'kasten');h=spline(HU,18);k=int(np.argmax(h[:,1]<-398));q.add(tube(h[:k+1],12,12),'schwarz');q.add(tube(h[k:],11.8,12),'kasten')
    for c,s,r in((spline(OR,30),.905,14.8),(spline(UR,30),.93,16.)):
        i=int(s*29);d=unit(c[i+1]-c[i]);q.add(rev(fillet([(r-3,-9),(r,-8),(r+.6,-6),(r+.6,14),(r-2,16)],1.,40),20).xf(aim(d),c[i]),'schwarz')
    # Schweißraupen an den Knoten
    for k,(s0,s1,r) in enumerate(ST_):
        for e,f in((V3(s0),V3(s1)),(V3(s1),V3(s0))):
            if (k,f[2]>e[2]) in((2,True),):continue
            d=unit(f-e);q.add(rev([(r-.6,15),(r+1.5,17),(r-.6,19.5)],-10).xf(aim(d),e),'schwarz')
    q+=plz(PL,-116,21,'schwarz',4.5,[circle(15,22,(-145,512))],r=[6,5,6,10,14,12,12,12,8,8,8,14,16,18,18,20,18,12,14,14,12,12,8,8,8,14,20,20,20,16,12],k=1);q.add(ext(circle(14.6,26,(-145,512)),-7,-3,.5,k=1).xf(YZ,(-116,0,0)),'schwarz')
    p+=plz([(-108,440),(-110,500),(-104,552),(-116,574),(-164,566),(-184,578),(-214,604),(-234,606),(-238,588),(-216,564),(-190,540),(-178,505),(-172,452),(-168,440)],-103.4,1.8,'kasten',.4,r=6)      # links innen schwarz: im Video schimmert hinter der Feder nichts gruen
    for y,z in((-191,416),(-181,347)):q.add(tube([(-108,y+12,z),(-122,y+3,z),(-131,y,z)],[14,13,11.5],16),'kasten')
    q.add(rev(fillet([(9,103),(22,103),(24,105),(24,127.6),(21,129),(9,129)],1.,40),30).xf(aim((-1,0,0)),PIV*[0,1,1]),'schwarz')
    # Motorhalter vorn, geschlitzte Haltelaschen der Verkleidung, Klemmlasche am Unterrohr
    q.add(rev(fillet([(5,-12),(14,-12),(15,-11),(15,11),(14,12),(5,12)],.8,60),24).xf(AX,(-95,160,433)),'schwarz');q+=sbolt(-107,160,433,10,'hex',-1);q.add(tube([(-108,160,433),(-60,160,433)],5,10),'stahl')
    q+=plz([(204,586),(216,578),(262,530),(252,520),(206,562)],-119,3,'schwarz',.6,[rund([(c+a*.69+b*.72,e-a*.72+b*.69) for a,b in((-9,-3),(-9,3),(9,3),(9,-3))],2.2) for c,e in((221,561),(241,540.5))],r=4);q.add(rev([(0,-6),(7,-6),(7,5),(6,6),(0,6)],18).xf(AX,(-121,253,531)),'gummi')
    q+=plz([(-68,582),(-92,580),(-96,556),(-84,546),(-66,556)],-130,4,'schwarz',.7,[circle(4,12,(-79,565))],r=4);q.add(rev([(4,-4),(8,-4),(8,4),(4,4)][::1],16).xf(AX,(-133,-79,565)),'gummi')
    q.add(tube([(-116,50,582),(-132,50,592),(-145,50,597)],6,10),'schwarz');q.add(ext(rrect(16,18,4),-1.5,1.5,.5,k=1).xf(YZ,(-146,50,597)),'kasten')
    q.add(tube([(-104,-66,292),(-112,-58,270)],6,10),'kasten');q.add(ext(rrect(22,24,4),-1.5,1.5,.5,[circle(3.2,10)],k=1).xf(YZ,(-115.5,-58,270)),'kasten')
    # Laschen der Soziusraste: Blech mit zwei Ohren unter dem Heckrohr, Löcher frei
    q+=plz([(-371,622),(-363,604),(-345,600),(-333,608),(-290,585),(-285,566),(-268,559),(-254,566),(-252,586),(-262,602),(-338,634),(-362,640)],-126,5,'schwarz',.8,[circle(5,14,(-353,617)),circle(5,14,(-270,574)),rund([(-334,626),(-330,615),(-287,594),(-283,604)],3)],r=[8,9,8,8,8,8,9,9,8,10,8,8])
    # Unterteil unter dem Motor: Laschen der Umlenkung
    q+=plz([(-122,304),(-168,304),(-172,262),(-168,206),(-150,196),(-133,208),(-124,262)],-46,8,'kasten',1.,[circle(6,14,(-150,215))],r=[4,4,20,14,16,14,20])
    p+=sp(q)
    for y,z,x,r in((-262,684,105,9),(-68,664,120,10),(-140,300,116,12),(-150,540,116,12),(176,742,144,9)):p.add(tube([(-x,y,z),(x,y,z)],r,12),'kasten' if z<400 else 'schwarz')
    for y,z,x,r in((-446,753,77,9),(-604,856,71,8)):p.add(tube([(-x,y,z),(x,y,z)],r,12),'kasten')
    p.add(tube([(-64,-227,555),(64,-227,555)],10,14),'schwarz');p+=sp(plz([(-150,556),(-150,526),(-206,540),(-240,544),(-240,568),(-206,572)],-34,8,'schwarz',1.,r=[4,4,12,10,10,12]))
    # Tankhalter mit Gummiringen
    p.add(ext(circle(25,30),-15,15,2,k=1).xf(AX,(0,-46,690)),'schwarz')
    return p
def nasenhalter():
    """Rohrgestell vorn am Lenkkopf für Nase und Tacho (T11)"""
    p=P((tube([(0,441,784),(0,484,801)],10,14),'kasten',None));p.add(tube([(-52,470,850),(52,470,850)],7.5,12),'kasten')
    for s in(1,-1):p.add(tube([(0,480,798),(s*40,470,850)],7,12),'kasten')
    p.add(ext(rrect(44,34,5),-3,3,1,k=1).xf(aim((0,.9,.42)),(0,440.5,784)),'kasten');return p
# ================================================================ Motor
def polar(prof,sek,ph=11.,fein=.7):
    """runder Deckel um z: prof = [(r,h)...] von außen nach innen, sek = [(r0,r1,a0,a1,dh)] erhabene Felder mit weichem Rand"""
    pr=V3(prof,float);A=set(np.arange(0,360,ph));R=[]
    for r0,r1,a0,a1,_ in sek:
        for a in(a0,a1):A|={(a-fein)%360,(a+fein)%360}
    for i in range(len(pr)-1):
        a,b=pr[i],pr[i+1];t={0.}
        for r0,r1,*_ in sek:
            for r in(r0,r1):
                for q in(r-.5,r+.5):
                    if min(a[0],b[0])<q<max(a[0],b[0]):t.add((q-a[0])/(b[0]-a[0]))
        R+=[a+(b-a)*k for k in sorted(t)]
    R=V3(R+[pr[-1]]);A=np.array(sorted(A));Q=np.empty((len(R),len(A),3))
    for i,(r,h) in enumerate(R):
        d=np.zeros(len(A))
        for r0,r1,a0,a1,dh in sek:m=(A-a0)%360;d+=dh*(np.where((r>r0)&(r<r1),1.,0.))*(m<(a1-a0)%360)
        Q[i]=np.stack([r*np.cos(np.radians(A)),r*np.sin(np.radians(A)),h+d],1)
    g=grid(Q,False,True);v=g.V[g.T];n=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])[:,2].sum();return clean(g if n>0 else g.flip())
KG=[(150,452),(177,420),(172,372),(140,316),(92,294),(-70,288),(-96,312),(-100,420),(-92,474),(-58,486),(-34,508),(18,505),(52,472),(112,458)]
@cached
def _gehaeuse(ver=6):
    def fn(x,y,z):
        l=np.interp(y,[-28,-16],[72.,92.]);d=smax(s_poly(y,z,V3(KG))+6,smax(x-88,-x-l,3),8)
        d=smin(d,s_cyl(x,y,z,(60,-15,417),(116,-15,417),81,3),5);d=smin(d,s_cyl(x,y,z,(-60,58,386),(-112,58,386),72,3),5);d=smin(d,s_cyl(x,y,z,(-60,-2,481),(-98,-2,481),43,3),5)
        d=smin(d,s_cyl(x,y,z,(60,66,325),(104,66,325),32,3),7);d=smin(d,s_cyl(x,y,z,(60,-46,331),(106,-46,331),25,3),6);d=smin(d,s_cyl(x,y,z,(60,62,437),(104,62,437),30,3),6);d=smin(d,s_cyl(x,y,z,(-70,150,392),(70,150,392),34,4),8)
        r=np.abs(((y+300)*1.0)%17-8.5)-1.6;return smax(d,-smax(smax(r,z-300,1.),-(z-293),1.),1.)
    return sdf_geo(fn,(-118,-108,276),(122,190,530),4.2,tris=2800)
ZC=V3([0,96,440]);ZD=unit((0,.055,1));ZM=np.stack([V3([1.,0,0]),np.cross(ZD,[1.,0,0]),ZD],1)
def zylinder():
    """Zylinder, Kopf und Deckel, leicht nach vorn: saubere Gussplatten mit sechs Rippen, Stehbolzenaugen, Kettenschacht rechts"""
    p=P();g=lambda b,t,z0,z1,r,bev=1.6,m='motor',dy=0,k=1:p.add(ext(rrect(b,t,r),z0,z1,bev,k=k).xf(ZM,ZC+ZM@V3([0,dy,0])),m)
    g(112,94,-6,108,16);g(126,108,-4,10,14)
    for i in range(2):g(122,104,44+i*30,48+i*30,16,1.2)
    for x in(-1,1):
        for y in(-34,-12,12,34):p.add(ext(rrect(5,98,2),0,5,1,k=1).xf(aim((x,0,0),(0,.055,1)),ZC+ZM@V3([x*55,y,55])),'motor')
    g(132,114,104,120,12,2.);g(122,106,119,188,14,3.,k=2);g(133,118,185,194,12,2.);g(116,104,193,236,22,10.,k=3);g(70,64,234,246,16,4.,k=2)
    for x in(-1,1):
        for y in(-1,1):p.add(rev(fillet([(9,100),(9,116),(8,118),(0,118)],1.2,40),16).xf(ZM,ZC+ZM@V3([x*55,y*45,4])),'motor')
        p.add(ext(rrect(40,46,10),0,7,2,k=1).xf(aim((x,0,0),(0,0,1)),ZC+ZM@V3([x*60,0,152])),'motor')
        for y in(-1,1):p+=bolt(6,10,6,washer=False).xf(aim((x,0,0)),ZC+ZM@V3([x*67,y*17,152+y*12]))
    for y in(-1,1):
        for x in(-44,0,44):p+=bolt(6,10,6,typ='hex').xf(ZM,ZC+ZM@V3([x,y*52,194]))
    p.add(rev(fillet([(16,-60),(30,-58),(30,-2),(28,0),(16,0)],2.,40),26).xf(aim((0,1,0)),(0,176,541)),'motor');p.add(rev(fillet([(16,-60),(30,-58),(30,-2),(28,0),(16,0)],2.,40),26).xf(aim((0,-1,0)),(0,26,612)),'motor');return p
def motorblock():
    """Einzylinder-Viertakter: Gehäuse, Kupplungsdeckel rechts, Lichtmaschine links, Wasserpumpe, Einfüllschraube, Zylinder, Drosselklappe, Anlasser"""
    p=P((_gehaeuse(),'motor',dict(b=None,oel=.12)))+zylinder()
    # Kupplungsdeckel: breiter Kegelrand mit Feldern, flache Mitte, Dom oben
    s=[(46.5,66,4,72,1.6),(46.5,66,108,176,1.6),(46.5,66,186,240,1.6),(46.5,66,300,354,1.6),(47,62,248,292,-1.8)]
    p.add(polar([(79,113),(79,119),(77,121),(73.5,121.5),(72.5,123),(71,134),(68,140),(45,148.4),(43,148.6),(41.5,147.4),(39,147.2),(37.5,148.4),(0,149)],s).xf(YZ,(0,-15,417)),'motor');p.add(ext(rrect(17,30,5),108,141,3,k=2).xf(YZ,(0,-15,498)),'motor')
    for a in(20,64,116,160,205,250,335):p+=sbolt(121,-15+75.6*math.cos(rad(a)),417+75.6*math.sin(rad(a)),6,'inbus',washer=False)
    # Lichtmaschinendeckel links (Spiegel: Winkel von links gesehen)
    M=np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([-1.,0,0])],1);s=[(31,45,20,64,2.),(31,45,116,164,2.),(31,45,238,302,2.),(48,50,0,359.9,-.0)]
    p.add(polar([(71,108),(71,113),(69,114.5),(66.5,115),(65.5,116),(64,122.5),(61,126.5),(47,131.5),(45.5,131.7),(30,132.1),(27.5,131.7),(26.5,130.6),(25.2,130.6),(24.6,134),(23,135),(0,135.4)],s[:3]).xf(M,(0,58,386)),'motor');p.add(ext(rrect(16,2.6,1),134.8,135.7,.3,k=1).xf(M,(0,58,386)),'kasten');p.add(ext(circle(15,26),114,129.5,1.6,k=2).xf(M,(0,57,440)),'motor')
    p.add(polar([(43,94),(43,101),(41.5,103),(39.5,103.4),(38.5,105),(37,117),(34.5,119.4),(0,120)],[]).xf(M,(0,-2,481)),'motor')
    for y,z in((42,493),(-32,511),(-14,431),(130,440),(128,366),(9,340),(-46,302)):p+=sbolt(-100 if y<100 else -93,y,z,6,'hex',-1,washer=False)
    # rechts: Wasserpumpe, kleiner Deckel, Einfüllschraube
    p.add(polar([(34,102),(34,108),(32,110),(27,111),(25.5,118),(22,121),(0,122)],[(10,20,30,110,1.2),(10,20,150,230,1.2),(10,20,270,350,1.2)],12).xf(YZ,(0,66,325)),'motor');p.add(polar([(29,102),(29,112),(27.5,114),(0,114.6)],[],12).xf(YZ,(0,62,437)),'motor')
    p.add(polar([(25,104),(25,108),(23,110),(15.5,110.4),(15,109),(13.6,109),(13.2,114),(12,115.4),(0,115.4)],[],12).xf(YZ,(0,-46,331)),'motor');p.add(ext(rrect(3.4,23,.6),114.6,116.6,.3,k=1).xf(YZ,(0,-46,331)),'gefraest')
    for y,z in((94,342),(66,358),(42,306),(88,300),(62,404),(88,452),(38,456)):p+=sbolt(106,y,z,6,'hex',washer=False)
    # Kettenritzel-Deckel links (Kunststoff mit Dreiecksfeld)
    p+=plz([(-26,452),(-96,458),(-104,430),(-106,356),(-86,342),(-14,352),(-6,372),(-14,418)],-102,3.4,'plastik',1.,r=[8,8,12,12,10,10,14,20])+plz([(-34,424),(-88,446),(-92,392),(-60,398)],-104.4,3,'plastik',1.2,r=5)+plz([(-20,392),(-52,388),(-88,372),(-84,352),(-22,362)],-104.4,3,'plastik',1.2,r=6)
    p.add(ext(rund([(-98,-88),(-98,88),(70,88),(70,-88)],10),-11,11,3,k=1).xf(aim((0,1,0),(0,0,1)),(0,-107,386)),'motor')                    # hintere Motoraufnahme
    # Halter unten am Motor, Kabelschutz
    p+=plz([(4,322),(108,318),(108,276),(2,276)],-84,3,'plastik',.8,r=4)+plz([(4,280),(108,280),(108,276),(2,276)],-90,12,'plastik',.8,r=1.5)
    # Anlasser, Drosselklappe mit Gummi, Einspritzdüse
    p.add(rev(fillet([(0,-82),(22,-82),(24,-80),(24,-30),(26,-28),(26,18),(23,20),(0,20)],1.4,40),28).xf(AX,(0,-22,520)),'grauguss')
    p.add(tube([(0,30,612),(0,4,613)],[25,27],24),'gummi');p.add(tube([(0,6,613),(0,-34,615)],23,26),'gabelalu');p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(-30,-14,613),(14,14,18),4),s_box(x,y,z,(28,-14,624),(10,12,12),3),2),(-48,-32,590),(42,4,640),3.4,tris=420),'kasten');p.add(tube([(0,-32,615),(0,-62,622),(0,-86,632)],[27,29,32],24),'gummi')
    for y in(4,-34):p.add(rev([(26.6,-4),(28.6,-4),(28.6,4),(26.6,4)],26).xf(aim((0,-1,.03)),(0,y,613.5)),'edelstahl')
    p.add(tube([(0,40,640),(0,22,664)],9,14),'kasten');p.add(tube([(-34,60,690),(-34,20,716),(-60,-10,720)],6,10,fil=16),'gummi')
    # Flansch am Auslass, zwei Muttern
    p.add(ext(rund([(-34,-8),(-34,8),(-12,20),(12,20),(34,8),(34,-8),(12,-20),(-12,-20)],6),0,8,1.2,[circle(15.5,24)],k=1).xf(aim((0,1,0),(0,0,1)),(0,177,541)),'stahl')
    for s in(1,-1):p+=bolt(8,13,7,typ='mutter',ueber=6).xf(aim((0,1,0)),(s*25,185,541))
    return p
def raum():
    """schwarzer Kasten unter Tank und Sitz (Luftfilter, Batterie), Horn, Steckerleiste: füllt die Durchblicke wie auf dem Werksbild"""
    p=P();A=lambda x,y,z:smax(s_poly(y,z,V3([(-72,610),(-70,690),(-110,742),(-250,738),(-318,742),(-342,700),(-330,628),(-262,622),(-214,632),(-184,600),(-120,596)]))+8,np.abs(x)-np.interp(y,[-330,-120,-70],[84,88,74]),10)
    p.add(sdf_geo(A,(-94,-348,588),(94,-64,750),5.,tris=1100),'plastik')
    for s in(1,-1):p+=plz([(-128,672),(-236,668),(-240,640),(-196,646),(-170,612),(-134,612)],s*88,3,'plastik',1.,r=8)
    c=V3([-20,398,690]);M=aim((-.1,1,-.05));p.add(rev(fillet([(0,-22),(20,-22),(24,-16),(34,-6),(35,0),(33,5),(28,6),(26,2),(0,2)],1.2,30),30).xf(M,c),'plastik') if 0 else None
    p.add(ext(rrect(92,66,6),0,30,3,k=1).xf(aim((0,.2,1)),(0,238,716)),'plastik');p.add(ext(rrect(44,60,4),0,44,2,k=1).xf(t=(20,205,735)),'gabelalu')
    return p
# ================================================================ Kühler und Schläuche
KO_,KU=V3([0,364,658]),V3([0,275,527]);KD=unit(KO_-KU);KN=unit(np.cross([1.,0,0],KD));KN=KN if KN[1]>0 else -KN;KM=np.stack([np.cross(KD,KN),KD,KN],1);KL=float(np.linalg.norm(KO_-KU));KC=(KO_+KU)/2
def radhaus():
    """schwarze Radhausschale vom Heckunterteil bis hinter das Federbein (umgekehrtes U, Unterkante nach Video und Werksbild Seite)"""
    H=[((-534,757),(-521,740),97),((-520,749),(-508,722),97),((-498,743),(-482,700),96),((-458,739),(-437,665),92.5),((-414,729),(-400,632),92),((-380,712),(-368,600),92),((-360,684),(-326,577),92),((-354,650),(-300,567),92)];Q=[]
    for (y,z),(u,v),x in H:
        o,n=V3([x,u,v]),V3([x,y,z]);e=unit(n-o);l=np.linalg.norm(n-o);r=min(15.,l*.45);c=n-e*r-V3([r,0,0]);a=np.radians(np.linspace(0,90,5))
        h=[o,o+e*(l-r)*.5]+[c+V3([r,0,0])*math.cos(w)+e*r*math.sin(w) for w in a];Q.append(h+[V3([0,y,z])]+[q*[-1,1,1] for q in h[::-1]])
    return P((schale(np.array(Q)[:,::-1],2.4),'plastik',None))+sp(plz([(-356,668),(-356,600),(-326,582),(-306,570),(-250,556),(-222,566),(-232,640),(-250,668)],90.7,1.8,'plastik',.5,r=[4,4,20,10,10,10,14,8]))
def kuehler():
    """Wasserkühler: Lamellennetz mit waagrechten Flachrohren, silberne Seitenkästen, Rahmen, Lüfterhaube, Gummilager"""
    p=P();M=KM;q=lambda a,b,c:KC+M@V3([a,b,c]);p.add(ext(rrect(194,KL-12,2),-12,12,1,k=1).xf(M,KC),'kasten')
    v=np.linspace(-KL/2+10,KL/2-10,47);zz=12.6+2.0*(np.arange(47)%2)
    for s in(1,-1):
        g=grid(np.stack([np.stack([np.full(47,x),v,s*zz],1) for x in(-96,96)]));w=g.V[g.T];n=np.cross(w[:,1]-w[:,0],w[:,2]-w[:,0])[:,2].sum();p.add((g if n*s>0 else g.flip()).xf(M,KC),'stahl')
    for i in range(13):b=-KL/2+14+i*(KL-28)/12;p.add(ext(rrect(194,3.4,1.2,45),-15.4,15.4,.8,k=1).xf(M,q(0,b,0)),'gabelalu')
    for s in(1,-1):p.add(ext(rrect(24,KL+8,9),-23,23,4,k=2).xf(M,q(s*108,0,0)),'gabelalu');p.add(ext(rrect(17,KL-14,6),22.6,24,.8,k=1).xf(M,q(s*108,0,0)),'gabelalu')
    for b in(-1,1):p.add(ext(rrect(196,7,2),-17,17,1,k=1).xf(M,q(0,b*(KL/2-4),0)),'gabelalu')
    p.add(ext(rrect(150,124,16),-38,-12,4,k=1).xf(M,KC),'plastik');p.add(ext(circle(34,30),-52,-37,2,k=1).xf(M,KC),'plastik')
    p.add(tube([q(96,KL/2+2,0),q(96,KL/2+18,0)],13,18),'gabelalu');p.add(rev(fillet([(0,0),(17,0),(18,2),(18,8),(14,11),(0,11)],1,40),22).xf(aim(KD),q(96,KL/2+17,0)),'gabelalu')
    for s in(1,-1):
        a=V3([s*108,363,690]);p.add(tube([q(s*108,KL/2,0),a],7,10),'gabelalu');p.add(rev([(4,-7),(11,-7),(12,-5),(12,5),(11,7),(4,7)],20).xf(AX,a),'gummi');p.add(tube([a,V3([s*92,322,701])],7,10),'schwarz')
        b=V3([s*110,280,498]);p.add(tube([q(s*108,-KL/2,0),b],6,10),'gabelalu');p.add(rev([(0,-6),(10,-6),(11,-4),(11,4),(10,6),(0,6)],20).xf(AX,b),'gummi');p+=sbolt(s*116,280,498,8,'hex',s,washer=False);p.add(sweep([b,V3([s*102,232,452]),V3([s*96,178,398])],rrect(4,13,1.4,45),up=(1,0,0)),'kasten')
    return p
def schlaeuche():
    """Wasserschläuche rechts zur Pumpe, links vom Kühler in den Kopf; Entlüftungen"""
    p=P((tube(spline([(112,300,546),(116,284,524),(120,264,508)],8),12,16),'gabelalu',None));p+=huellen([(120,268,512),(121,244,488),(121,204,446),(120,150,388),(119,110,346),(118,84,330)],13)
    p.add(tube(spline([(-106,322,645),(-112,302,650),(-113,286,640),(-112,276,622)],12),11,16),'gabelalu');p+=huellen([(-112,280,628),(-108,262,606),(-92,226,592),(-72,180,574),(-66,150,560)],12.6)
    p+=huellen([(60,150,560),(84,196,520),(96,214,460),(98,190,392),(104,120,336),(108,92,318)],10.5,klemm=False);return p
def kabel():
    """Kabelstränge und Schläuche zwischen Rahmen und Motor"""
    p=P();L=[([(-28,350,786),(-62,316,752),(-84,250,700),(-88,150,650),(-86,40,612),(-94,-60,580),(-96,-100,520)],6.5),([(-27,350,764),(-62,280,712),(-70,240,690),(-76,120,652),(-60,20,650),(-20,-20,670)],5),([(28,350,782),(64,318,752),(84,230,690),(90,120,652),(92,20,640),(80,-60,660)],5.5),([(96,60,640),(100,-20,636),(98,-70,600),(86,-90,520),(80,-96,440)],4.),([(60,-40,560),(88,-20,540),(100,-15,520)],4.5),([(76,-70,700),(92,-120,680),(98,-160,640),(94,-186,590),(70,-216,560)],4.),([(110,-92,318),(108,-20,276),(104,70,272),(100,130,300)],4.)]
    for q,r in L:p.add(tube(spline(q,18),r,7),'gummi')
    p.add(tube(spline([(98,-262,430),(100,-284,458),(101,-306,503),(100,-297,532),(100,-262,560),(98,-190,600)],20),5,8),'gummi')      # dunkler Schlauch hinter dem Behaelter (foto_heck)
    for q in((-87,90,631),(90,60,645),(-86,20,609)):p.add(rev([(6.2,-1.4),(7.7,-1.4),(7.7,1.4),(6.2,1.4)],10).xf(aim((0,1,.25)),V3(q,float)),'plastik')
    return p
# ================================================================ Krümmer, offenes Rohr, Serientopf
KRP=[(0,172,541),(0,216,541),(0,248,524),(1,252,470),(4,224,378),(12,190,290),(32,142,243),(52,60,231),(62,-50,231),(72,-122,232),(98,-192,235),(134,-262,250),(156,-313,284)]
AB=Bahn(KRP,glatt=9);KE=AB.l;AUS=V3([0,217,540.]);ENDE=V3([156,-313,284.]);ED=AB.d(KE-3)
def _sy(y):return float(AB.L[np.argmin(np.abs(AB.c[:,1]-y)+(AB.c[:,2]>300)*999)])
def kruemmer():
    """Auspuffrohr matt graubraun angelaufen (nach vorn zum Motor braeunlicher), Katalysator unter dem Motor, Naehte, Lambdasonde; endet als offenes Rohr mit kraeftigem hellem Rand, innen tiefschwarz (v1_0053, foto_heck)"""
    b=AB;L=KE;w=b.weg;s0,s1=_sy(70),_sy(-128);p=P();r=16.;ri=16.2
    hz=lambda V:np.clip(.07+.30*np.exp(-(w(V)/210.)**1.3)+.05*np.exp(-((w(V)-s0)/40.)**2),0,1);oe=lambda V,N:np.clip(.10+.35*np.clip((w(V)-(L-60))/40,0,1),0,1);m='grauguss'
    p.add(rohr(b,[(0,r),(s0-20,r),(s0-6,r+.5),(s0+26,24.5),(s0+34,25),(s1-34,25),(s1-26,24.5),(s1+4,18.5),(s1+14,17.8),(L-37,17.8),(L-33,19.2),(L-3,19.8)],20,19,caps=None),m,dict(b=hz,oel=oe))
    for s,rr in((22,r),(s0-6,r+.4),(s0+30,24.8),(s1-30,24.8),(s1+8,18.2)):p.add(wig(b,s,rr,.8),m,.22)
    p.add(rev([(15,-4),(21,-4),(21,3),(16,4)],22).xf(b.M(10),b.p(10)),m,.3)
    # offenes Ende: breiter heller Rand, dahinter die gebogene Innenwand bis tief hinein, fast schwarz
    M,o=b.M(L-1),b.p(L);p.add(rev(fillet([(ri-.3,-5),(ri-.3,.6),(17.2,1.6),(20.2,1.6),(21.2,.6),(21.2,-4.6),(20.4,-5.4),(18.6,-5.4)],.5,40),32).flip().xf(M,o),'stahl',dict(b=.10,oel=.25))
    q=tube([b.p(s) for s in np.linspace(L-120,L-1.2,9)],ri,20,caps=None);p.add(q.flip(),'kasten',dict(oel=1.));p.add(rev([(0,0),(ri+.4,0)],20).xf(b.M(L-118),b.p(L-118)),'kasten',dict(oel=1.))
    u,n=b.lage(s0-42,118,r);p.add(rev([(0,0),(8,0),(8,6),(6,7),(6,18),(4,20),(0,20)],14).xf(aim(n),u-n*1.5),'stahl');p.add(tube(spline([u+n*18,u+n*34,V3([30,60,276]),V3([44,-10,282])],14),2.6,8),'gummi')
    for a in(-20,60,140,-60):
        q=V3([b.lage(x,a,24.4)[0] for x in np.linspace(s0+44,s1-44,6)]);p.add(tube(q,2.2,6,caps='round'),m,.15)
    c=V3(b.p(_sy(-70)));p.add(tube([c+[2,0,20],c+[4,4,60]],6,10),'stahl');return p
TX=V3([.031,-.779,.626]);TX=unit(TX);TV=unit(np.cross(TX,[1.,0,0]));TV=TV if TV[2]>0 else -TV;TU=np.cross(TV,TX);TU=TU if TU[0]>0 else -TU
TS=[(-20,57),(16,57),(43,35),(51,-2),(42,-36),(15,-57),(-24,-57),(-48,-24),(-50,30)]                                              # Querschnitt (nach außen, nach oben)
TA0,TA1=V3([207,-440,378.]),V3([217,-731,612.])
TR=rund(TS,[6]*9,24)
def _tr(c,k,dx=0,kv=None):s=TR*[k,kv or k]+[dx,0];return V3(c)+s[:,:1]*TU+s[:,1:]*TV
def endtopf():
    """Serien-Endtopf: silberne Schürze vorn, langer schwarzer Körper mit Kanten, silberner Abschluss mit dreieckigem Fenster; dazu die Haltestrebe an den Rahmenlaschen"""
    p=P();L=float(np.linalg.norm(TA1-TA0));q=lambda s:TA0+(TA1-TA0)*(s/L);p.add(voll(loft([_tr(q(k),.955) for k in(-26,60,146,232,L-4)])),'plastik')
    # Schürze
    p.add(voll(loft([_tr(q(-30),.98),_tr(q(6),1.09,2,1.03),_tr(q(-14),1.13,3,1.05),_tr(q(-40),1.09,2,1.045),_tr((188,-342,326),.80),_tr((168,-262,268),.44,0,.40),_tr((160,-172,228),.20,0,.17),_tr((158,-160,226),.14,0,.12)])),'edelstahl',.12)
    # Abschluss: Kegel mit Kante, schräger Kragen, Stirnfläche mit dreieckigem Fenster (Maße vom Werksbild Seite)
    M=np.stack([TU,TV,TX],1);M=M if np.linalg.det(M)>0 else np.stack([-TU,TV,TX],1);sg=1 if np.dot(M[:,0],TU)>0 else -1;o=ccw(np.asarray(TR)[:,:2]*[sg,1]);f=ccw(rund([(-23*sg,31),(5*sg,33),(20*sg,9),(-6*sg,-25),(-23*sg,-21)],[7,8,7,8,7],24))
    r=lambda c,z,k:np.c_[c*k,np.full(len(c),float(z))];w=lambda R:(lambda g:g if _vol(g)>0 else g.flip())(grid(np.stack(R),False,True))
    p.add(w([r(o,-8,.94),r(o,-8,1.0),r(o,-7,1.018),r(o,25,1.0),r(o,27,.985),r(o,37,.815),r(o,38.4,.78)]).xf(M,TA1),'edelstahl',.06);p.add(cap(ccw(o*.78),38.4,True,[f[::-1]]).xf(M,TA1),'edelstahl',.06)
    p.add(w([r(f,38.4,1.),r(f,36.4,.95),r(f,14,.80)]).flip().xf(M,TA1),'edelstahl',.3);p.add(cap(ccw(f*.80),14.).xf(M,TA1),'plastik');p.add(rev([(12.5,10),(14,10),(14,29),(12.5,29),(12.5,10)],24).xf(M,TA1+M@V3([-5*sg,6,0])),'stahl')
    for a,b in((25,22),(9,-32)):p+=bolt(6,10,3.4,typ='inbus').xf(M,TA1+M@V3([a*sg,b,38.2]))
    # Halterung: zwei Rohre von den Laschen, Platte, Bolzen
    for a in([(136,-353,617),(148,-392,584),(156,-436,540)],[(136,-270,574),(150,-346,566),(156,-398,548),(156,-440,528)]):p.add(tube(spline(a,12),9,14),'kasten')
    p+=plz([(-418,560),(-440,516),(-478,508),(-506,528),(-498,552),(-452,566)],158,6,'kasten',1.,r=10);p.add(tube([(156,-490,535),(178,-490,535)],12,20),'gummi');p+=sbolt(143,-353,617,8,'inbus')+sbolt(143,-270,574,8,'inbus');p.add(rev([(0,-4),(16,-4),(17,-2),(17,2),(16,4),(0,4)],24).xf(AX,(168,-490,535)),'gummi');return p
def ohne_topf():
    """ohne Endtopf bleibt nur die lose Schelle auf dem Rohr"""
    b=AB;s=KE-46;p=P((lathe([(17.6,-7),(19.2,-7),(19.2,7),(17.6,7)],30,.5).xf(b.M(s),b.p(s)),'stahl',.2));u,n=b.lage(s,60,19);t=unit(np.cross(b.d(s),n))
    for k in(-1,1):p.add(ext(rrect(13,12,2.5),-1.2,1.2,.5,k=1).xf(aim(t,n),u+n*5+t*k*4),'stahl')
    p+=bolt(6,10,5,washer=False).xf(aim(t),u+n*6+t*5.4);p.add(tube([u+n*6-t*12,u+n*6+t*6],3,8),'stahl');return p
# ================================================================ Gabel unten, untere Brücke
def gabel_oben():
    p=P()
    for s in(1,-1):p.add(tube([fp(s*HX,GF,288),fp(s*HX,GF,638)],18.5,22,bev=1.2),'chrom')
    return p
def untere_bruecke():
    """schwarze untere Gabelbrücke: Klemmaugen, Steg, Klemmschrauben, Anschlag"""
    U=477.
    def f(x,y,z):
        ax=np.abs(x);d=np.sqrt((ax-HX)**2+(y-GF)**2)-26.;d=smin(d,np.sqrt(x*x+(y+OFF)**2)-29,14);d=smin(d,s_poly(ax,y,V3([(0,-OFF-18),(HX-18,GF-19),(HX,GF-19),(HX,GF+18),(HX-26,GF+16),(40,-4),(0,-6)])),10);q=smax(d,np.abs(z)-13,2.);return smax(q,18.8-np.sqrt((ax-HX)**2+(y-GF)**2),.5)
    p=P((sdf_geo(f,(-122,-70,-16),(122,30,16),3.2,tris=1500).xf(FR,fp(0,0,U)),'kasten',None))
    for s in(1,-1):
        p.add(ext(rrect(24,18,5),-9,9,2,k=1).xf(FR,fp(s*(HX-16),GF+21,U)),'kasten')
        p+=bolt(8,13,6,typ='inbus').xf(FR@aim((0,1,0)),fp(s*(HX-19),GF+30,U))
        p.add(rev([(18.6,-7),(24.6,-7),(25.4,-5),(25.4,5),(24.6,7),(18.6,7)],30).xf(FR,fp(s*HX,GF,U-22)),'gummi')
    return p
def lenkrohr():return P((tube([fp(0,-OFF,466),fp(0,-OFF,648)],15,20),'stahl',None))
GP=[(0,-24),(10,-24),(17,-21),(21.5,-12),(23,0),(23,46),(24.6,54),(24.6,196),(26.2,214),(26.6,262),(26.6,276),(29.6,284),(30.2,288),(30.2,302),(29.2,305),(20,306)]
def gabel_unten():
    """Tauchrohre dunkelgrau mit Absatz, Bund und halbrundem Rohrschutz vorn, Achsaugen, Achse mit Muttern, Sattelhalter rechts, Bolzen für den Kotflügel"""
    p=P()
    for s in(1,-1):
        x=s*HX;p.add(rev(fillet(GP,[0,3,6,6,6,6,6,10,10,3,2,2,1.5,1.5,1,0],24),28).xf(FR,fp(x,GF,0)),'kasten');p.add(rev([(18.6,305),(24,305),(24.6,307),(23,311),(18.6,313)],30).xf(FR,fp(x,GF,0)),'gummi')
        # Rohrschutz: vorn und aussen hoch (im Video ist unter der Flanke kein Chrom zu sehen), hinten innen offen
        w=np.linspace(-82,172,27)[::s];a=np.radians(w if s>0 else 180-w);h=np.interp(w[::s],[-82,-66,-50,122,150,172],[306,318,372,372,312,306])[::s];Q=np.stack([np.stack([30.6*np.cos(a),30.6*np.sin(a),np.full(27,300.)],1)]+[np.stack([30.6*np.cos(a),30.6*np.sin(a),300+(h-300)*k],1) for k in(.33,.66,1.)]);p.add(schale(Q,3.4).xf(FR,fp(x,GF,0)),'kasten')
        q=lambda X,y,z,s=s:smax(smin(s_cyl(X,y,z,(s*67,0,0),(s*111,0,0),21.5,2.5),s_box(X,y,z,(s*(HX+1),GF-4,-8),(17,20,16),5),6),9.6-np.sqrt(y*y+z*z),.6);lo,hi=sorted((s*64,s*114));p.add(sdf_geo(q,(lo,-36,-32),(hi,26,26),2.4,tris=900).xf(FR,AF),'kasten')
        # Halter des Kotflügels: vorn zwei Augen
        for y,z in((596,544),(635,470)):
            u=((V3([0,y,z])-AF)@FU);m=fp(x-s*2,GF+20,u);e=V3([s*92.5,y,z]);p.add(tube([m,e],[9,8],12),'kasten');p.add(rev([(0,-5),(9,-5),(9.6,-4),(9.6,2.6),(0,2.6)],18).xf(aim((s,0,0)),e),'kasten')
        p.add(tube([fp(x,GF-22,232),fp(x-s*2,GF-40,232)],8,12),'kasten');p+=bolt(8,14,5,typ='inbus').xf(FR@aim((s,0,0)),fp(x+s*7,GF-40,232))
    p.add(tube([(-112,665,285),(114,665,285)],8.6,16),'stahl')
    p.add(rev([(9,0),(16,0),(16.6,1),(16.6,3),(9,3)],28).xf(AX,(111,665,285)),'gefraest');p+=bolt(16,25,10,typ='mutter',ueber=3).xf(AX,(114,665,285));p.add(rev([(9,0),(16,0),(16.6,1),(16.6,3),(9,3)],28).xf(aim((-1,0,0)),(-111,665,285)),'gefraest');p+=bolt(14,24,8,typ='hex').xf(aim((-1,0,0)),(-114,665,285))
    # Sattelhalter rechts: Guss vom Tauchrohr nach hinten
    b=lambda a:AF+V3([0,131*math.cos(rad(a)),131*math.sin(rad(a))]);e0,e1=b(170),b(136);k=lambda x,y,z:smax(smin(smin(s_cap(x,y,z,(HX,628,322),(HX-2,563,331),11,9),s_cap(x,y,z,(HX-4,598,392),(HX-2,583,399),11,9),7),s_cap(x,y,z,(HX-2,563,331),(HX-2,583,399),7,7),8),np.abs(x-87)-8,2)
    p.add(sdf_geo(k,(74,548,308),(100,640,414),2.8,tris=900),'kasten')
    # ABS-Fühler mit Kabel
    p.add(tube([(74,640,330),(66,632,322)],6,12),'kasten');p.add(tube(spline([(74,642,332),(84,620,372),(80,596,430),(78,574,500)],16),2.4,8),'gummi');return p
def leitung_vorn():
    """bewegtes Ende der vorderen Bremsleitung: Klammer am Tauchrohr, Schlauch bis zum Sattel"""
    p=P((tube(spline([(92,528,492),(90,522,456),(86,520,420),(80,528,392),(70,540,372)],18),4.,10),'gummi',None));p.add(rev([(4.2,-6),(6.4,-6),(6.4,6),(4.2,6)],14).xf(aim((-.05,-.1,-1)),(91.5,526,484)),'edelstahl');p.add(rev([(9,-4),(9,4)],14).xf(AX,(76,540,370)),'edelstahl');p+=sbolt(80,540,370,10,'hex');return p
def zuege():
    """Bremsleitung vorn (vom Behälter am Lenker) und Kupplungszug bis in den Rahmen"""
    m=lambda V:sstep_(0,1,np.clip((650-V[:,2])/150.,0,1));p=P((tube(spline([(149,460,931),(137,452,900),(118,436,856),(112,424,790),(112,436,705),(114,466,612),(106,500,540),(92,528,492)],46),4.,10),'gummi_flex',m))
    p+=zug([(-136,467,929),(-124,482,892),(-108,440,830),(-68,398,784),(-56,357,738)],3.4,30,'gummi',False);p+=zug([(160,360,888),(128,436,862),(96,436,812),(64,398,780),(56,357,738)],3.4,28,'gummi',False);return p
# ================================================================ Schwinge
AZ=lambda y:389+(y+150)*.1772
def _arm(s):
    st=[(-128,74,54,32),(-190,80,64,32),(-218,92,70,32),(-250,111,70,32),(-300,118,68,33),(-335,118,64,33),(-344,118,60,32),(-520,118,60,32),(-722,118,58,32)];t=np.linspace(0,1,len(st));K=V3([(y,AZ(y),x,h,w) for y,x,h,w in st]);R=[]
    for y,z,x,h,w in[*(PchipInterpolator(t[:6],K[:6],axis=0)(np.linspace(0,t[5],20))),K[6],K[7],K[8]]:s_=fillet([(-w/2,-h/2),(w/2,-h/2),(w/2,h/2),(-w/2,h/2)],5,30,True);R.append(np.stack([s*(x+s_[:,0]),y-s_[:,1]*.17,z+s_[:,1]*.98],1))
    return voll(loft(R))
from scipy.interpolate import PchipInterpolator
AW=math.degrees(math.atan(.1772));AMR=np.stack([V3([0,-math.cos(rad(AW)),-math.sin(rad(AW))]),V3([0,-math.sin(rad(AW)),math.cos(rad(AW))]),V3([1.,0,0])],1)      # entlang des Arms nach hinten, hoch, rechts (linkshändig -> s. ap)
def ap(o,x,t,m='kasten',bev=.8,h=(),r=0,s=1):
    """Blech seitlich am Arm: Zeichnung (Weg nach hinten ab Achse, Höhe) auf der Außenfläche x"""
    f=lambda q:V3([(AR[1]-a*math.cos(rad(AW))-b*math.sin(rad(AW)),AZ(AR[1])-a*math.sin(rad(AW))+b*math.cos(rad(AW))) for a,b in np.asarray(q,float)]);q=rund(o,r) if np.ndim(r)>0 or r else V3(o);return P((T.platte(ccw(f(q)),t,s*x,bev,[ccw(f(k)) for k in h]),m,None))
def schwinge():
    """Kastenarme mit Endkappen und Kettenspannern, Lagerrohr, Querkasten, Federbeinaufnahme, Kettenschleifer"""
    p=P((_arm(1),'kasten',None),(_arm(-1),'kasten',None));p.add(tube([(-100,-148,389),(100,-148,389)],25,28,bev=2),'kasten');p.add(tube([(-130,-148,389),(130,-148,389)],8,14),'stahl')
    p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(0,-312,360),(104,20,26),7),-1e3+0*x,.1),(-108,-336,330),(108,-288,390),5,tris=500),'kasten')
    for x in(11,-23):p+=plz([(-292,380),(-256,364),(-222,357),(-206,346),(-210,328),(-232,322),(-262,330),(-292,336)],x,6,'kasten',1.,[circle(5.2,14,(-222,340))],r=[4,14,14,12,12,12,14,4])
    p+=sbolt(14.4,-222,340,10)+sbolt(-26.4,-222,340,10,'mutter',-1,washer=False)
    for s in(1,-1):
        o=[(-28,-28),(-22,-12),(-30,4),(-34,18),(-22,30),(-6,30.6),(-3,27),(24,27),(28,30.6),(58,30.6),(58,-31),(26,-31),(23,-27),(-4,-27),(-7,-31),(-22,-31)];p+=ap(o,134.6,2.6,'kasten',.8,[rund([(22,-9),(28,-9),(28,9),(22,9)],2.9)],r=[4,7,7,7,5,3,2,2,3,4,4,3,2,2,3,5],s=s);p+=P() if s<0 else ap(o,101.4,2.6,'kasten',.8,r=[4,7,7,7,5,3,2,2,3,4,4,3,2,2,3,5],s=s)
        e=V3([s*118,-724.5,AZ(-722)-.6]);d=-V3([0,math.cos(rad(AW)),math.sin(rad(AW))]);p.add(ext(rrect(38,64,3),-14,5,1.6,k=1).xf(aim(d),e),'kasten');p.add(tube([e,e+d*27],4.2,12),'stahl');p+=bolt(8,14,7,typ='mutter').xf(aim(d),e+d*5);p.add(ext(circle(7.6,6),13.,18.,.8,k=1).xf(aim(d),e),'stahl');p.add(ext(rrect(30,15,2),0,2.6,.6,k=1).xf(np.stack([V3([0,s*math.cos(rad(AW)),s*math.sin(rad(AW))]),V3([0,-math.sin(rad(AW)),math.cos(rad(AW))]),V3([s,0,0])],1),(s*135.6,-700,AZ(-700)+17)),'kasten')
        x=136;p.add(rev(fillet([(9,0),(18,0),(19,1),(19,3.4),(16,5),(9,5)],.6,40),32).xf(aim((s,0,0)),(s*x,-665,300)),'gefraest');p+=(P((rev(fillet([(9,0),(19.6,0),(20.4,.8),(20.4,2.6),(19.6,3.4),(9,3.4)],.5,40),30).xf(AX,(141,-665,300)),'gefraest',None),(voll(loft([np.c_[circle(q,6)@rotm((0,0,1),12)[:2,:2],np.full(6,float(z))] for q,z in((13.4,3.4),(15.,4.6),(15.,14.6),(13.2,16.2))])).xf(AX,(141,-665,300)),'stahl',None),(rev([(0,3),(8,3),(8,20),(6.8,21.4),(0,21.4)],18).xf(AX,(141,-665,300)),'stahl',None)) if s>0 else bolt(14,21,3.5,typ='hex',washer=False).xf(aim((-1,0,0)),(-140,-665,300)))
    p+=sbolt(-134.4,-300,AZ(-300),8,'inbus',-1)
    p.add(tube([(-138,-665,300),(142,-665,300)],8.2,14),'stahl')
    p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(-86,-196,410),(15,46,12),5),5-np.sqrt((x+89)**2+(z-424)**2),1),(-104,-246,394),(-68,-146,428),3.,tris=360),'gummi')
    # Bremsanker und Halter des hinteren Sattels
    k=lambda x,y,z:smax(smin(smin(s_cap(x,y,z,(88,-665,300),(88,-644,352),20,11),s_cap(x,y,z,(88,-655,384),(88,-590,366),9,11),9),s_cap(x,y,z,(88,-644,352),(88,-618,366),12,12),9),np.abs(x-88)-5,1.5);p.add(sdf_geo(k,(80,-690,276),(96,-574,398),2.8,tris=900),'zinkguss');p.add(tube([(88,-590,366),(100,-590,360)],7,12),'zinkguss')
    # Umlenkung: Stange von der Schwinge zum Hebel
    for x in(34,-42):p.add(sweep([V3([x,-262,350]),V3([x,-226,226])],rrect(6,20,2.4,45),up=(1,0,0)),'kasten')
    return p
def umlenkung():
    """schwarzer Umlenkhebel (Video) unter dem Motor mit zwei dicken Lagern"""
    p=P()
    for s in(1,-1):p+=plz([(-138,226),(-162,232),(-230,240),(-242,224),(-228,208),(-160,198),(-138,204)],s*26,7,'kasten',1.4,[circle(6,14,(-150,215)),circle(6,14,(-224,223))],r=10)
    for y,z,r in((-150,215,17),(-224,223,14)):p.add(tube([(-56,y,z),(56,y,z)],6,12),'stahl');p.add(tube([(-22,y,z),(22,y,z)],r,20),'kasten');p+=sbolt(51 if y>-200 else 38,y,z,10,'hex')+sbolt(-51 if y>-200 else -38,y,z,10,'mutter',-1)
    p.add(ext(rrect(50,60,6),-5,5,2,k=1).xf(aim((0,-.1,1)),(0,-188,212)),'kasten');return p
def _band(a,b,d=2.4,seite=1,n=14):
    """Steg zwischen zwei Linien (gleich viele Punkte)"""
    a,b=spline(a,n),spline(b,n);return schale(np.stack([a+(b-a)*t for t in np.linspace(0,1,5)]),d)
FK=[(-511,559),(-480,547),(-445,531),(-428,521),(-410,505),(-396,489),(-352,463),(-322,437)]                                    # Knickkante des rechten Fluegels (y,z), aus Foto und Video geschnitten
def radschutz():
    """Bogen ueber dem Reifen mit gerader Hinterkante; rechts laeuft er breit aus, knickt und faellt als Fluegel mit Schlitz auf den Schild, der buendig auf dem Schwingarm sitzt"""
    p=P();fx=lambda z:97.5-.045*(z-490.);K=V3([(math.degrees(math.atan2(z-300.,y+665.)),math.hypot(y+665.,z-300.)) for y,z in FK])[::-1];rk=PchipInterpolator(K[:,0],K[:,1]);S=[]
    for x,r,f,e in((-71,284,10,70),(-70.4,300,10,70),(-65,306.5,10,70),(-53,309,10,70),(-35,310,10,70),(-6,310.6,10,70),(0,312,10,70),(6,310.6,10,70),(30,310,10,69.6),(52,309.4,10.5,67.6),(66,None,13,65.8),(78,None,16,63.8),(88,None,19,61.8),(None,None,21.8,59.3)):
        th=np.linspace(f,e,17);R=np.full(17,float(r or 0));X=np.full(17,float(x or 0))
        if r is None:
            q=np.clip(th,K[0,0],K[-1,0]);kr=rk(q);w=1. if x is None else ((x-56)/40.)**1.6;R=309.2+(kr-309.2)*w
            if x is None:X=fx(300+R*np.sin(np.radians(th)))+1.5
        S.append(np.stack([X,-665+R*np.cos(np.radians(th)),300+R*np.sin(np.radians(th))],1))
    p.add(schale(np.stack(S,1),2.6),'plastik')
    # Fluegel: ebenes Feld unter der Knickkante, Schlitz
    o=[(y,z-1.2) for y,z in FK]+[(-316,419),(-328,401),(-388,416),(-425,426),(-443,423),(-465,475)];h=rund([(-488,541),(-446,515),(-417,472),(-438,474),(-463,506)],[5,10,3,4,16])
    p+=plz(o,0,2.8,'plastik',.8,[h],r=[2,60,30,20,20,30,40,12,8,10,30,10,6,60]).xf(np.array([[1,0,-.045],[0,1,0],[0,0,1.]]),(fx(0.),0,0))
    # Schild auf dem Arm: ebenes kantiges Blech, unten senkrecht auf dem Arm, an einer geraden Kante nach innen geknickt; Praegung nur angedeutet
    q=lambda y,h:(137.4-max(0.,h-24)*.56,y-h*.17,AZ(y)+h*.98);k=Falz(dict(a=q(-566,9),b=q(-352,9),c=q(-334,24),d=q(-588,24),e=q(-350,47),f=q(-376,72),g=q(-412,86),h=q(-428,85),i=q(-545,34)),r=1.6,weg=(-200,-450,340),weich=0).f('a b c d').f('d c e f g h i');k.kante('c d',1.4);k.spar=4.;k.lang=110;p+=schale_falz(k,'plastik',t=2.2,umbug=3)
    for i in range(4):p.add(ext(rrect(3.2,15 if i<3 else 9,1.,60),0,.9,.4,k=1,bot=False).xf((AMR*[-1,1,1])@rotm((0,0,1),24),(134.4,-492-i*8.,AZ(-492-i*8.)-7)),'kasten')
    p+=sbolt(137.6,-540,AZ(-540)+16,6,'inbus');return p
def kettenschutz():
    """langer Kettenschutz links, rechts das Gegenstück, dazwischen der Spritzschutz über dem Reifen mit Dreiecksfenster"""
    p=P();o=[(-321,393),(-323,440),(-373,470),(-439,473.5),(-482,452),(-600,449),(-716,445),(-712,438),(-608,425),(-552,412),(-548,398),(-590,376),(-636,349),(-633,340),(-586,341),(-535,368),(-517,404),(-482,418),(-419,418),(-393,388),(-360,384)];r=[8,14,26,26,20,60,1,2,60,14,12,40,4,4,10,30,20,16,16,14,10]
    fx=lambda y,z:-116-.065*(y+373)+.14*(z-470);p+=plz(o,0,2.8,'plastik',.9,r=r).xf(np.array([[1,-.065,.14],[0,1,0],[0,0,1.]]),(fx(0,0),0,0))
    k=[(-326,441.5,-83),(-350,457,-83),(-373,467,-82),(-405,472,-79),(-439,471,-76),(-462,461,-75),(-484,449.5,-74),(-540,448,-73),(-600,446.8,-69),(-655,445,-64),(-712,443,-61)]           # breite Deckflaeche ueber der Kette (Video und Werksbild hinten)
    p.add(_band([(x,y,z) for y,z,x in k],[(fx(y,z),y,z) for y,z,x in k],2.6,n=20),'plastik')
    for y,z in((-366,398),(-558,364)):p+=sbolt(fx(y,z)-1.6,y,z,6,'inbus',-1);p.add(tube([(fx(y,z)+1,y,z),(-118,y,AZ(y)+26)],6,10),'plastik')
    p+=radschutz()
    # Streben links mit Dreiecksfenster und rechts, Verbindung nach außen
    p+=plz([(-416,466),(-420,500),(-534,560),(-548,556),(-520,520),(-470,448)],-104,2.8,'plastik',.9,[rund([(-434,492),(-516,540),(-478,476)],[5,4,5])],r=[8,14,8,4,40,10])
    z=lambda y,r=307.:300+math.sqrt(r*r-(y+665)**2)
    for s,x,y0,y1 in((-1,104,-416,-536),):
        Y=np.linspace(y0,y1,6);i=[(s*66,y,z(y)) for y in Y];a=[(s*x,y,np.interp(y,[-534,-420],[558,498])) for y in Y];p.add(_band(a,i),'plastik')
    p.add(ext(rrect(40,120,5),-1.5,1.5,.6,k=1).xf(aim((0,-.55,.84),(1,0,0)),(0,-333,388)),'plastik');return p
def leitung_hinten():
    """Bremsschlauch und Fühlerkabel innen hinter dem Schild des rechten Arms"""
    p=P((tube(spline([(108,-240,414),(110,-300,404),(110,-380,384),(108,-460,369),(104,-530,361),(100,-576,378),(94,-606,402),(92,-622,412)],34),4,9),'gummi',None));p.add(rev([(9,-4),(9,4)],14).xf(AX,(92,-624,412)),'edelstahl');p+=sbolt(96,-624,412,10,'hex')
    p.add(tube(spline([(104,-300,398),(104,-460,370),(100,-570,344),(92,-630,330)],20),2.4,7),'gummi')
    return p
# ================================================================ Federbein
FBO,FBU=V3([-6,-229,555.]),V3([-6,-222,340.])                                                     # Feder 523..399, Video: Federfuss erst hinter dem Radschutzbogen, 6 mm links
def federbein():
    """weiße Feder, vier Windungen, schwarzer Dämpfer; o/u/f wie moped_lib.shock (oberes Auge = Ursprung, entlang -z)"""
    L=float(np.linalg.norm(FBO-FBU));o,u,f=P(),P(),P();A=aim((1,0,0),(0,1,0));o.add(rev(fillet([(0,-12),(16,-13),(21,-18),(23,-24),(23,-26),(31,-26),(32,-27),(32,-30),(31,-31),(0,-31)][::-1],1.,40),30),'kasten');o.add(rev([(7,-L*.86),(7,-28)],16),'chrom');o.add(rev([(0,-60),(15,-58),(14,-40),(10,-31)],20),'gummi')
    u.add(rev(fillet([(0,-L+12),(16,-L+12),(19,-L+18),(20.5,-L+26),(20.5,-L+50),(31,-L+52),(32,-L+54),(32,-L+56),(31,-L+58),(20.5,-L+58),(20.5,-L+96),(18,-L+100),(7.4,-L+101)],1.,40),30),'kasten')
    f.add(feder_(-L+59,-31.5,26,5.2,4.4,9,22),'feder')
    eye=lambda z:P((lathe([(6,-13.5),(14,-13.5),(14,13.5),(6,13.5)],26,1.2).xf(A,(0,0,z)),'kasten',None),(tube([(-17,0,z),(17,0,z)],6.2,14),'stahl',None))
    o+=eye(0);u+=eye(-L);return dict(o=o,u=u,f=f,zf=(-31.5,-L+59))
# ================================================================ Blende über dem Schwingenlager
BL=[(-224,533),(-212,551),(-164,572),(-146,588),(-131,604),(-110,600),(-101,560),(-99,528),(-97,505),(-101,470),(-101,425),(-95,375),(-82,334),(-82,306),(-100,288),(-140,287),(-156,300),(-166,330),(-172,375),(-181,430),(-188,447),(-190,478)]
WI=[(-126,545),(-118,583),(-73,618),(-61,604),(-43,573),(-51,550),(-108,518)];WA=[(-142,556),(-128,592),(-76,630),(-51,611),(-31,571),(-42,538),(-110,500)]
MAN=[((112,-203,522),17,15,.15),((112,-201,543),21,17,.25),((114,-207,563),29,22,.45),((114,-222,590),38,27,.56),((114,-222.6,591.6),37,26,.56),((114,-222,590),34.5,23.6,.56),((113,-216,578),31,20,.5)]      # Manschette: Mitte, halbe Breite laengs/quer, Neigung
def schwingenblende():
    """schwarze Kunststoffblenden beidseits: Hauptteil, kantiger Flügel vorn, kleine Kappe hinten oben, Deckel über der Schwingenachse"""
    p=fein(mx=110.,p=plz(BL,133.5,11,'kasten',3.6,r=[4,8,6,6,6,10,12,8,14,20,20,20,10,10,14,14,12,14,20,14,8,14],k=1));p+=facette(WA,WI,124,140.,152)
    R=[]                                                                                                                         # Manschette: oben offen, eng um das gruene Heckrohr, unten in die Blende
    for c,a,b,n in MAN:u=unit(V3([0,1.,n]));o=rrect(2*b,2*a,min(a,b)*.62,30);R.append(V3(c)+o[:,:1]*V3([1.,0,0])+o[:,1:]*u)
    p.add(voll(loft(R)),'kasten')
    p+=plz([(-204,556),(-200,598),(-174,626),(-154,650),(-98,648),(-108,622),(-112,580),(-170,556)],125.,3,'kasten',1.,r=[4,4,20,14,6,20,10,12]);p.add(tube(spline([(130,-168,592),(132,-140,605),(131,-116,611),(118,-96,616),(100,-60,622)],14),4.4,8),'gummi')      # dunkle Abdeckung mit Leitung ueber dem Rahmenknoten
    c=(0,-137,400);p.add(rev(fillet([(0,137),(31,137),(32,138),(32,141.4),(31,142.4),(23,142.4),(22,140.6),(17.4,140.6),(16.4,142.4),(0,142.8)],.5,40),36).xf(AX,(0,c[1],c[2])),'kasten')
    for i in range(6):a=i*60+30;p.add(ext(rrect(6.4,9,1.2,45),139.6,142.2,.5,k=1).xf(YZ@rotm((0,0,1),a),V3([0,c[1]+20*math.cos(rad(a)),c[2]+20*math.sin(rad(a))])),'kasten')
    for y,z in((-189,532),(-145,326)):p.add(rev([(4.2,138.4),(7.4,138.4),(7.8,139),(7.4,140.6),(4.2,140.6)],20).xf(AX,(0,y,z)),'kasten');p+=sbolt(137.6,y,z,5,'inbus',washer=False)
    return p+p.mir()
# ================================================================ Rasten, Hebel, Ständer
RB=V3([0,-231,335.])
@cached
def _rastguss(ver=4):
    def fn(x,y,z):
        c=lambda a,b,r0,r1:s_cap(x*0,y,z,(0,*a),(0,*b),r0,r1);d=smin(c((-191,416),(-306,389),11,9.5),c((-181,347),(-262,392),10.5,9),12);d=smin(d,c((-181,347),(-194,302),9,8.5),8);d=smin(d,c((-236,362),(-236,376),18,14),10);d=smin(d,c((-306,389),(-328,417),9,9),6);q=smax(d,np.abs(x-155)-np.interp(z,[330,360],[8.,5.5]),2.6)
        for a in((-191,416),(-181,347)):q=smin(q,s_cyl(x,y,z,(146,*a),(163,*a),13.4,2),2)
        q=smin(q,smax(s_box(x,y,z,(158,-235,340),(13,19,17),4),-s_box(x,y,z,(170,-235,337),(10,13,30),1),1),4);return q
    return sdf_geo(fn,(138,-342,288),(174,-160,434),2.4,tris=2000)
def rastenplatte():
    """silberne Rastenhalter mit Fersenblech und vier Bolzen, beidseits"""
    p=P((_rastguss().xf(t=(-7,0,0)),'zinkguss',SILB))
    for y,z,x in((-191,416,156),(-181,347,156),(-306,389,153.4),(-328,417,153.4)):p+=sbolt(x,y,z,8,'inbus')
    # Fersenblech: zwei Flächen mit Knick, vier schräge Schlitze
    A=[(-347,487),(-252,447),(-221,417),(-231,410),(-292,398),(-318,405)];I=[(-338,474),(-254,438),(-240,420),(-246,414),(-291,405),(-314,412)];p+=facette(A,I,151.4,154.4,158,'zinkguss')
    for i in range(4):y=-300+i*12.5;p.add(ext(rrect(4.2,15,1.8,45),0,1.1,.4,k=1).xf(YZ@rotm((0,0,1),-20),(157.6,y,416+i*3.4)),'kasten')
    q=p+p.mir()
    # hinterer Bremszylinder mit Druckstange, rechts
    a=V3([143,-264,352]);b=V3([143,-300,470]);d=unit(b-a);q.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,tuple(a+d*62),tuple(b),8.4,2),s_box(x,y,z,tuple(a+d*92),(7,15,8),3),4),(130,-324,400),(156,-262,478),2.8,tris=600),'kasten');q.add(tube([a,a+d*64],3.4,8),'edelstahl');q.add(ext(rrect(15,20,3),-7,7,1.4,k=1).xf(aim((1,0,0)),a),'edelstahl');q.add(rev([(4,50),(6,52),(8,62),(4,64)],16).xf(aim(d),a),'gummi')
    q.add(tube(spline([V3(b)+d*2,(140,-300,482),(124,-280,470),(108,-240,416)],14),4,9),'gummi');return q
def raste(s):
    """Fußraste: Gelenkstück, geriffelter Gummi, silberner Fühler unten am Ende"""
    p=P((sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(163,-235,336),(9,11.5,11),3),s_cap(x,y,z,(166,-232,335),(182,-231,335),10,9),4),(150,-252,320),(194,-218,350),2.6,tris=420),'zinkguss',SILB));p.add(tube([(163,-254,337),(163,-216,337)],4.4,10),'edelstahl');S=[(0,176),(11.5,176),(13.6,178)]
    for i in range(14):x=179+i*5.;S+=[(14.2,x+.6),(14.2,x+3.0),(12.8,x+3.7),(12.8,x+4.5)]
    p.add(rev(S+[(14.2,250),(13.4,253),(11,254),(0,254)],22).xf(AX,(0,RB[1],RB[2])),'gummi');p.add(tube([(240,-233,325),(250,-234,318),(257,-235,300)],[5,4.4,3.2],10),'edelstahl');return p if s>0 else p.mir()
BPO=V3([156,-196,296.]);GH=V3([-156,-190,312.])
def _hebel(o,h,x,t,r):return plz(o,x,t,'gefraest',1.6,[rund(h,2.4,20)],r=r)
def bremspedal():
    """silberner Bremshebel mit Schlitz, geprägte Trittfläche weit außen"""
    p=_hebel([(-211,300),(-206,316),(-188,326),(-176,318),(-100,301),(-94,296),(-100,289),(-180,288),(-194,281),(-208,286)],[(-172,312),(-134,303.6),(-137,298),(-172,298)],155.5,8,[10,8,5,14,5,3,5,20,12,10]);p.add(rev(fillet([(0,150.6),(15,150.6),(16,151.6),(16,160.6),(15,161.6),(0,161.6)],.8,40),26).xf(AX,BPO*[0,1,1]),'zinkguss',SILB);p+=sbolt(161.6,-196,296,10,'inbus')
    p.add(tube(spline([(155,-112,295),(162,-105,295),(172,-104,295)],8),[6,6,6,6,6,6,6,6],12),'gefraest');M=rotm((1,0,0),-8);p.add(ext(rrect(50,27,4),-3.5,3,1.4,k=1).xf(M,(179,-104,296)),'gefraest')
    for i in range(4):p.add(ext(rrect(5.4,18,2.4,40),2.6,5.4,.9,k=1).xf(M@rotm((0,0,1),18),V3([179,-104,296])+M@V3([-17+i*11.4,0,0])),'gefraest')
    p.add(tube([(151,-208,306),(144,-250,336),(140,-264,348)],[5,4.5,4.5],10,fil=12),'gefraest');return p
def schalthebel():
    """silberner Schalthebel mit Schlitz, Gummitritt, Umlenkung zur Schaltwelle"""
    p=_hebel([(-206,316),(-196,328),(-182,322),(-150,302),(-104,284),(-96,274),(-104,266),(-150,284),(-178,292),(-186,262),(-196,262),(-198,290)],[(-160,300),(-126,288),(-128,282),(-160,292)],-155.5,7,[9,9,8,20,8,7,8,20,8,6,6,14]);p.add(rev(fillet([(0,150.6),(14,150.6),(15,151.6),(15,160),(14,161),(0,161)],.8,40),26).xf(aim((-1,0,0)),(0,-190,312)),'zinkguss',SILB);p+=sbolt(-161,-190,312,10,'inbus',-1)
    p.add(tube([(-154,-98,273),(-214,-98,273)],5,12),'gefraest');S=[(0,160),(8,160),(9.4,162)]
    for i in range(8):x=164+i*6;S+=[(10,x),(10,x+3.4),(8.8,x+4.2),(8.8,x+5.2)]
    p.add(rev(S+[(10,213),(9,215),(0,215)],18).xf(aim((-1,0,0)),(0,-98,273)),'gummi');p.add(tube([(-155.5,-190,268),(-150,-96,270)],3.4,10),'edelstahl');p.add(rev([(0,-6),(7,-6),(7,6),(0,6)],14).xf(AX,(-155.5,-190,268)),'edelstahl')
    p+=plz([(-82,330),(-98,328),(-104,270),(-96,262),(-86,268)],-147,5,'gefraest',1.,r=6);p.add(tube([(-153,-90,320),(-96,-90,320)],7,12),'stahl');return p
SPO=V3([-120,-129,230.])
SE,SF=unit(V3([-.602,.144,-.785])),unit(V3([-.339,-.920,-.199]));SX=unit(np.cross(SF,SE));SR=np.stack([SX,unit(np.cross([0,0,1.],SX)),np.cross(SX,unit(np.cross([0,0,1.],SX)))],1)      # ausgeklappt nach Video (weit nach links), eingeklappt nach hinten am Rahmen; das Spiel dreht um die X-Achse des Knotens
def staender():
    """Seitenständer schwarz, ausgeklappt gebaut (das Spiel klappt ihn um 76 Grad ein, Achse schräg = SR)"""
    q=unit(np.cross(SE,[0,1.,0]));q=q if q[2]>0 else -q;w=lambda s,b=0:SPO+SE*s+q*b;p=P();c=spline([w(-6),w(70,-3),w(150,-5),w(238,0)],22);p.add(tube(c,np.interp(np.linspace(0,1,22),[0,.1,1],[12,10.5,9.5]),14,exakt=True),'kasten')
    o=w(243);p.add(ext(superell(30,18,2.6,26),-4,3,1.4,k=1).xf(aim(unit((.14,0,1.)),(0,1,0)),V3([o[0]-6,o[1],o[2]-2])),'kasten');p.add(rev(fillet([(0,-10),(15,-10),(16,-9),(16,9),(15,10),(0,10)],1,40),24).xf(aim(-SX),SPO),'kasten');p+=sbolt(-130,-129,230,10,'hex',-1)
    p.add(ext(superell(16,12.5,2.2,22),-1,12,2.5,k=2).xf(aim(unit((.14,0,1.)),(0,1,0)),V3([o[0]+3,o[1],o[2]+0.])),'kasten')      # Schweißkragen am Fuß
    v=unit(np.cross(SX,SE));v=v if v[1]>0 else -v;f=lambda s,b:SPO+SE*s+v*b                      # Rückholfeder vorn neben dem Bein, schwenkt mit
    p.add(spring(f(16,22),f(78,19),5.2,1.4,9,5,9),'edelstahl');p.add(tube([f(82,0),f(82,24)],3,8),'kasten');p.add(tube([f(12,8),f(12,26)],3,8),'kasten')
    p.add(tube([w(96),w(100)+V3([18,-26,4])],4.5,8),'kasten');return p
def staenderhalter():
    p=plz([(-96,262),(-150,262),(-152,222),(-136,212),(-112,214),(-98,230)],-106,8,'kasten',1.2,r=8);p.add(tube([(-50,-126,262),(-106,-126,250)],10,12),'kasten');p.add(tube([(-50,-146,236),(-106,-138,236)],9,12),'kasten');p.add(ext(rrect(26,34,4),-8,8,2,k=1).xf(YZ,(-118,-100,236)),'plastik');return p
# ================================================================ Bremsflüssigkeitsbehälter hinten
def behaelter_hinten():
    """runder Behaelter rechts am Heckrohr: schwarzer Rillendeckel, milchiger Becher, darin blass strohgelbe Fluessigkeit, Schraube, Schlauch"""
    from moped_ninja_kleid import uv_fleck
    o=V3([118,-336,0.]);p=P();M=np.eye(3);p.add(rev(fillet([(0,526),(6,526),(6,522),(16.4,522),(18.,524.5),(18.5,548)],.8,40),26).xf(M,o),'lack',dict(uv2=uv_fleck('stroh')));p.add(rev([(18.5,548),(18.9,548.4),(19.4,563),(19.4,565)],26).xf(M,o),'keramik')
    a=np.linspace(0,2*math.pi,61)[:-1];q=lambda z,r,d=0.:np.c_[(r+d*np.where(np.arange(60)%3==0,-.9,0))*np.cos(a),(r+d*np.where(np.arange(60)%3==0,-.9,0))*np.sin(a),np.full(60,float(z))]
    p.add(rev([(18.6,564),(21.4,564),(21.4,568.4),(20.9,569)],26).xf(M,o),'plastik');p.add(voll(loft([q(566,20.9),q(569,20.9),q(570,20.9,1),q(586,20.7,1),q(587.4,19.6)])).xf(M,o),'plastik')
    p.add(tube([(110,-312,556),(110,-316,580),(112,-316,612)],6,10,fil=10),'schwarz');p.add(tube([(118,-318,549),(118,-306,549)],6,12),'keramik');p+=bolt(6,11,5,typ='hex').xf(aim((.6,.8,0)),(125,-316,549))
    p.add(tube(spline([o+[0,0,524],o+[1,2,500],(122,-326,476),(128,-312,484),(138,-300,474)],16),5.6,10),'gummi');return p
# ================================================================ Knoten
MARKEN={}
def knoten(B):
    nd=B.node
    nd('kruemmer__stock','frame',kruemmer);nd('auspuff__stock','frame',endtopf);nd('auspuff__ohne','frame',ohne_topf)
    B.mk('auslass','frame',AUS,(0,1,-.15));B.mk('flansch','frame',AB.p(KE-46),AB.d(KE-46));B.mk('fx_exhaust','frame',TA1+TX*36,TX);B.mk('fx_exhaust__ohne','frame',ENDE,ED)
    z=aim(FBO-FBU,(0,1,0))[:,2];L=float(np.linalg.norm(FBO-FBU));RM=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);f=federbein() if B.an('daempfer') else dict(o=P(),u=P(),f=P(),zf=(-31.5,-L+59));q=lambda p:(lambda:p.xf(RM,FBO))
    nd('daempfer__stock','frame',q(f['o']),FBO,RM);nd('daempfer__stock__u','daempfer__stock',q(f['u']),FBU,RM);nd('daempfer__stock__f','daempfer__stock',q(f['f']),FBO+RM@V3([0,0,f['zf'][0]]),RM)
    for n,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+n,'frame',lambda s=s:raste(s),(s*163,-235,337))
    nd('gepaeck__stock','frame',lambda:P(),(0,-640,965))                             # Serie ohne Gepäckträger
    nd('gear_lever','frame',schalthebel,GH);nd('brake_pedal','frame',bremspedal,BPO);nd('kickstand','frame',staender,SPO,SR)
