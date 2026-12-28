#!/usr/bin/env python3
"""Yamaha R125 (2025): Deltabox-Rahmen, Lenkkopf, Heckrahmen, Halter, Motor (alles schwarz), Kühler, Krümmer mit Kasten, Endtopf mit grauem Schild und silberner Kappe, Federbein, Rastenanlagen, Hebel, Ständer, Behälter, Leitungen.
Fahrzeugkoordinaten in Baulage. Maße: moped_r125_mass (nur lesen) und Punkte aus den Seitenfotos."""
from moped_r125_rad import *
from moped_r125_rad import _vol
import moped_teile_lib as T
from moped_teile_lib import YZ
from moped_technik import zug
from moped_auspuff import Bahn,rohr
from scipy.interpolate import PchipInterpolator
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
def sp(p):return p+p.mir()
def rund(pts,r,step=20):return fillet([V3(p,float) for p in pts],r,step,True)
def plz(o,x,t,m='schwarz',bev=.8,h=(),r=0,k=1):
    """Blech in der y-z-Ebene bei x (Mitte), Dicke t"""
    return P((T.platte(rund(o,r) if np.ndim(r)>0 or r else V3(o),t,x,bev,h,k=k),m,None))
def sbolt(x,y,z,d=8,typ="hex",s=1,**k):return bolt(d,typ=typ,**k).xf(aim((s,0,0)),(x,y,z))
def vbolt(x,y,z,d=6,s=1):
    """verdeckte Schraube hinter der Verkleidung: nur runder Kopf (wenig Dreiecke)"""
    return P((rev([(d*.9,-1),(d*.9,d*.8),(d*.7,d),(0,d)],10).xf(aim((s,0,0)),(x,y,z)),"schraube",None))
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
# ================================================================ Rahmen: Deltabox, schwarz matt
HI=[(-134,238),(-149,240),(-157,260),(-178,310),(-188,342),(-212,404),(-213,428),(-180,512),(-163,527),(-109,567),(-52,606),(9,642),(64,684),(104,704),(140,690)]
VO=[(150,634),(96,600),(40,572),(-20,548),(-70,524),(-88,488),(-110,460),(-117,435),(-115,392),(-103,364),(-110,342),(-104,250),(-112,238)]
RX=(110.,135.)                                                                     # Platten innen/außen
def _balken(x,y,z,s=1):
    """Holm vom Lenkkopf bis über den Motor als weicher Balken"""
    P_=V3([(22,384,800),(60,330,765),(88,262,712),(110,170,668),(121,95,640),(122,20,606)]);d=np.full(np.shape(x),1e9)
    for a,b in zip(P_[:-1],P_[1:]):
        t=np.clip(((x-a[0])*(b-a)[0]+(y-a[1])*(b-a)[1]+(z-a[2])*(b-a)[2])/((b-a)@(b-a)),0,1);e=unit(b-a);n=unit(np.cross(e,[0,0,1.]));n=n if n[0]>0 else -n;u=np.cross(n,e);u=u if u[2]>0 else -u
        q=[x-a[0]-(b-a)[0]*t,y-a[1]-(b-a)[1]*t,z-a[2]-(b-a)[2]*t];h=q[0]*n[0]+q[1]*n[1]+q[2]*n[2];v=q[0]*u[0]+q[1]*u[1]+q[2]*u[2];l=q[0]*e[0]+q[1]*e[1]+q[2]*e[2]
        k=[np.abs(h)-7,np.abs(v)-27,np.abs(l)];d=np.minimum(d,np.sqrt(np.maximum(k[0],0)**2+np.maximum(k[1],0)**2+np.maximum(k[2],0)**2)+np.minimum(np.maximum(np.maximum(k[0],k[1]),k[2]),0)-7)
    return d
def rahmen():
    """zwei Rahmenplatten mit umlaufender Kante und Mutter am Schwingenlager, Holme zum Lenkkopf, Querrohre, Heckrahmen mit Streben, Laschen für alle Schrauben der Verkleidung"""
    p=P();q=P();o=HI+VO;ro=fillet([V3([y,z,0.]) for y,z in o],[4,4,20,30,40,16,20,40,20,60,60,40,20,14,14,14,30,40,40,14,20,20,20,16,16,14,4,4],14,True)[:,:2]
    A=Polygon(ro);B_=A.buffer(-7.5);ko=lambda g:V3((max(g.geoms,key=lambda k:k.area) if hasattr(g,'geoms') else g).simplify(.25).exterior.coords)[:-1]
    q.add(ext(ccw(ko(A)),RX[0],RX[1]-5,2.,k=1).xf(YZ),'kasten');q.add(ext(ccw(ko(A.buffer(-1.))),RX[1]-6,RX[1],4.2,k=2,bot=False).xf(YZ),'kasten')
    # flacher Falz am Knick (Foto: Holm und Platte stoßen mit feiner Kante aneinander)
    q.add(sweep([V3([RX[1]-.2,-196,452]),V3([RX[1]-.2,-86,520])],rrect(1.6,2.2,.6),up=(1,0,0)),'kasten')
    q.add(sdf_geo(_balken,(4,-6,560),(146,406,840),6.,tris=1000),'kasten')
    q.add(rev(fillet([(0,RX[1]-1),(17,RX[1]-1),(18,RX[1]),(18,RX[1]+1.4),(17,RX[1]+2),(0,RX[1]+2)],.5,40),30).xf(aim((1,0,0)),(0,-127,364)),'edelstahl');q+=bolt(14,22,8,typ='mutter',ueber=3,washer=False).xf(AX,(RX[1]+2,-127,364))
    # Verschraubung des Motors oben und unten, Schraube mit Kunststoffkappe
    for y,z in((-126,262),(-150,470)):q+=sbolt(RX[1],y,z,8,'inbus',washer=False)
    # Laschen: Flanke, Seitendeckel, Bug
    for c,n,l in(((112,-67,507),(1,0,0),16),((139,90,703),(1,0,0),22),((115,-179,545),(1,0,0),8)):
        M=aim(n);q.add(rev([(0,-l),(8,-l),(9.5,-3),(9.5,0),(0,0)],18).xf(M,c),'kasten')
    q.add(tube([(139,90,703),(118,90,672)],7,10),'kasten');q.add(tube([(108,-67,507),(112,-96,498)],7,10),'kasten')
    # Heckrahmen: Rohr 22 oben, Strebe unten zum Halter des Beifahrers, Querbügel
    H=V3([*MA.HECKRAHMEN[:-1],(53,-690,831)],float);q.add(tube(spline([(74,40,690)]+list(H),14),11,11),'kasten');q.add(tube(spline([(106,-168,552),(100,-250,594),(92,-363,640),(86,-436,684),(70,-520,745),(58,-600,790)],12),10,10),'kasten')
    for a,b in(((104,-363,624),(86,-363,642)),((124,-429,665),(82,-429,682))):q.add(tube([a,b],9.5,14),'kasten')
    q.add(tube([(70,-330,725),(94,-330,628)],8,10),'kasten')
    p+=q+q.mir()
    for y,z,w,r in((-330,725,70,8),(-560,775,62,8),(-680,827,53,8),(-60,694,60,8)):p.add(tube([(-w,y,z),(w,y,z)],r,10),'kasten')
    # Lenkkopf und Querrohre
    a,b=V3(MA.LK_UNTEN,float),V3(MA.LK_OBEN,float);e=unit(b-a);p.add(rev(fillet([(16,-6),(29,-6),(30,-5),(30,10),(27,14),(27,108),(30,112),(30,130),(29,131),(16,131)],1.4,40),30).xf(aim(e),a),'kasten')
    p.add(rev([(16,-14),(27,-14),(28,-12),(28,-7),(16,-7)],28).xf(aim(e),a),'stahl');p.add(tube([(-RX[0]-2,-127,364),(RX[0]+2,-127,364)],15,20),'stahl');p.add(tube([(-RX[0]-4,-150,505),(RX[0]+4,-150,505)],17,18),'kasten');p.add(tube([(-RX[0]-4,-128,262),(RX[0]+4,-128,262)],13,16),'kasten')
    for s in(1,-1):p.add(ext(rund([(-170,494),(-170,536),(-208,536),(-208,506),(-196,494)],5),s*26-4,s*26+4,1.2,k=1).xf(YZ),'kasten')
    # Bug unten: Laschen
    for x,y,z,s in((150,1,252,1),(-155,4,289,-1)):p.add(rev([(0,-9),(9,-9),(10,-7),(10,0),(0,0)],18).xf(aim((s,0,0)),(x,y,z)),'kasten');p.add(tube([(x-s*6,y,z),(s*100,y-8,z+16)],6,10),'kasten')
    return p
def nasenhalter():
    """zwei Rohre vom Lenkkopf zum Halter von Kanzel, Lampe und Anzeige"""
    # T-Halter der Verkleidung: schmal und mittig, damit Gabelrohre (Einschlag 30 Grad) und Kabel frei bleiben
    p=P();p.add(tube([(-34,503,830),(34,503,830)],6,14),'kasten')
    p.add(tube(spline([(-8,405,797),(-19,440,806),(-19,470,817),(-18,503,830)],10),6.5,12),'kasten');return p
def raum():
    """schwarzer Kasten unter Tank und Sitz (Luftfilter, Batterie) und dahinter das Radschutzblech am Heckrahmen"""
    A=lambda x,y,z:smax(s_poly(y,z,V3([(40,640),(20,700),(-110,716),(-250,712),(-330,716),(-352,690),(-342,622),(-300,592),(-214,592),(-196,560),(-120,570),(-60,610)]))+8,np.abs(x)-np.interp(y,[-330,-120,-70],[80,86,72]),10)
    p=P((sdf_geo(A,(-94,-360,552),(94,50,726),5.,tris=800),'plastik',None));p.add(ext(rrect(150,56,10),0,46,4,k=1).xf(t=(0,190,700)),'plastik');p.add(tube([(0,-70,676),(0,175,722)],16,8),'plastik');return p
# ================================================================ Motor: Einzylinder mit Wasserkühlung, komplett schwarz
KG=[(176,446),(188,412),(182,352),(150,300),(110,272),(-60,272),(-112,300),(-104,380),(-96,452),(-66,474),(-30,486),(30,492),(70,474),(140,462)]
@cached
def _gehaeuse(ver=4):
    def fn(x,y,z):
        d=smax(s_poly(y,z,V3(KG))+7,smax(x-92,-x-88,3),8);d=smin(d,s_cyl(x,y,z,(60,-33,392),(122,-33,392),69,4),5);d=smin(d,s_cyl(x,y,z,(60,88,362),(116,88,362),60,4),6);d=smin(d,s_cyl(x,y,z,(-60,82,372),(-104,82,372),70,4),6)
        d=smin(d,smax(s_poly(y,z,V3([(-20,262),(100,262),(84,214),(0,214)])),np.abs(x+62)-34,5),8);r=np.abs(((y+300)*1.0)%17-8.5)-1.6;return smax(d,-smax(smax(r,z-288,1.),-(z-276),1.),1.)
    return sdf_geo(fn,(-112,-118,208),(128,194,498),4.4,tris=1450)
ZC=V3([0,96,430]);ZD=unit(V3(MA.ZYL_OBEN,float)-V3(MA.KURBEL,float));ZM=np.stack([V3([1.,0,0]),np.cross(ZD,[1.,0,0]),ZD],1)
def zylinder():
    """Zylinder, Kopf und Ventildeckel, nach vorn geneigt"""
    p=P();g=lambda b,t,z0,z1,r,bev=1.6,m='bruenier',dy=0,k=1:p.add(ext(rrect(b,t,r),z0,z1,bev,k=k).xf(ZM,ZC+ZM@V3([0,dy,0])),m)
    g(112,94,-6,88,16);g(122,104,34,38,16,1.2);g(122,104,56,60,16,1.2);g(132,112,84,98,12,2.);g(122,106,97,150,14,3.,k=2);g(131,114,147,154,12,2.);g(114,100,153,182,20,9.,k=3)
    for x in(-1,1):
        p.add(ext(rrect(40,40,10),0,7,2,k=1).xf(aim((x,0,0),tuple(ZD)),ZC+ZM@V3([x*60,0,122])),'bruenier')
        for y in(-1,1):p+=bolt(6,10,6,washer=False).xf(aim((x,0,0)),ZC+ZM@V3([x*67,y*15,122+y*10]))
    p.add(rev(fillet([(0,-20),(24,-20),(25,-18),(25,8),(23,10),(0,10)],1.6,40),22).xf(aim(unit((0,-1,.3))),ZC+ZM@V3([0,-56,124])),'bruenier');return p
def motorblock():
    """Gehäuse, Kupplungsdeckel mit Schriftzug, Pumpendeckel, Lichtmaschine und Ritzeldeckel links, Kerze, Drosselklappe, Anlasser"""
    p=P((_gehaeuse(),'bruenier',dict(b=None,oel=.05)))+zylinder()
    # rechts: großer Deckel, gewölbter Rand, flache matte Mitte, Schriftzug schwarz auf schwarz
    p.add(polar([(68,120),(68,126),(66,128),(62.5,129),(61.5,131),(59.5,139),(56.5,142.4),(53,143.6),(51.5,143.4),(50.5,142.6),(0,142.6)],[],10).xf(YZ,(0,-33,392)),'kasten')
    t=text_geo('YAMAHA',FX,17.5,1.2,spacing=1.2,bev=0).xf(YZ,(142.4,-10,388));p.add(t,'bruenier')
    for a in(28,75,130,180,226,276,330):p+=vbolt(126,-33+65*math.cos(rad(a)),392+65*math.sin(rad(a)),6)
    # Zwischendeckel dahinter mit Rippen, Pumpendeckel mit Ring und vier Schrauben, Stutzen
    p.add(polar([(60,114),(60,122),(58,124),(52,125),(50,127),(30,129),(0,129)],[(32,50,a,a+18,1.6) for a in range(0,360,36)],18).xf(YZ,(0,104,372)),'bruenier')
    p.add(polar([(36,112),(36,138),(34.6,140),(27,141),(25,143),(23.6,147.6),(21.5,149),(19.6,149),(18.4,147.6),(17.4,146.8),(0,146.8)],[],11).xf(YZ,(0,94,326)),'kasten')
    for y,z in((70,303),(95,360),(121,306),(126,340)):p.add(tube([(112,y,z),(141,y,z)],6.4,12),'kasten');p+=vbolt(141,y,z,6)
    p.add(tube(spline([(134,74,322),(136,52,318),(134,38,306),(130,30,292),(118,24,282)],14),10,14),'kasten');p.add(rev([(9,-4),(12.6,-4),(12.6,4),(9,4)],18).xf(aim((-.2,-1,-.3)),(136,50,317)),'edelstahl');p.add(rev(fillet([(0,-14),(12,-14),(13,-12),(13,10),(10,14),(0,14)],1,40),18).xf(t=(128,30,300)),'kasten')
    # links: Lichtmaschine, Deckelplatte vor dem Ritzel, Schrauben
    M=np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([-1.,0,0])],1)
    p.add(polar([(69,102),(69,108),(67,110),(63,111),(61,118),(57,122),(38,124.6),(36,124.4),(34.6,123),(0,123)],[(42,56,a,a+30,1.4) for a in(15,75,135,195,255,315)],11).xf(M,(0,96,368)),'kasten')
    o=[(-150,440),(-108,451),(-47,434),(-18,391),(-33,348),(-84,312),(-104,300),(-150,318)];w=ccw(V3([(-y,z) for y,z in rund(o,[10,20,20,40,30,14,14,8],14)[:,:2]]));p.add(ext(w,104,108,1.8,k=2).xf(M),'kasten')
    W_=Polygon(w);W_=W_.difference(W_.buffer(-3.)).difference(box(84,0,200,900)).simplify(.2);W_=max(W_.geoms,key=lambda g:g.area) if hasattr(W_,'geoms') else W_;p.add(ext(ccw(V3(W_.exterior.coords)[:-1]),78,105,0,k=1).xf(M),'kasten')       # Rand um das Ritzel, hinten offen fuer die Kette
    p.add(ext(ccw(V3([(a*.76+62*.24,b*.76+384*.24) for a,b in w])),107,109.6,1.2,k=1).xf(M),'kasten')
    for y,z in((-96,440),(-56,422),(-34,396),(-46,352),(-90,318)):p+=vbolt(-108,y,z,6,-1)
    p.add(tube([(-90,-61,262),(-146,-61,262)],7,12),'stahl');p.add(ext(rrect(14,30,5),-3,3,1,k=1).xf(aim((-1,0,0)),(-142,-61,266)),'kasten')
    for y in(-1,1):
        for z in(0,1):p+=vbolt(-109,96+y*48,368+(-1+2*z)*48,6,-1)
    # Anlasser, Drosselklappe, Kerzenstecker, hintere Motoraufnahme
    p.add(rev(fillet([(0,-72),(22,-72),(24,-70),(24,-30),(26,-28),(26,18),(23,20),(0,20)],1.4,40),24).xf(AX,(0,8,508)),'grauguss')
    a=ZC+ZM@V3([0,-62,124]);b=V3([0,-20,606]);p.add(tube([a,b],[24,27],22),'gummi');p.add(tube([b,(0,-62,622)],[25,28],22),'gabelalu');p.add(tube([(0,-60,621),(0,-100,634)],30,20),'gummi')
    p.add(ext(rrect(150,60,8),-10,10,3,k=1).xf(aim((0,1,0),(0,0,1)),(0,-112,420)),'bruenier');p.add(tube([ZC+ZM@V3([-40,30,150]),ZC+ZM@V3([-62,52,196])],10,12),'kasten')
    # Auslassflansch
    c=V3(MA.AUSLASS,float);n=unit((0,.93,-.36));p.add(tube([c-n*46,c],[26,22],20),'bruenier');p.add(ext(rund([(-32,-8),(-32,8),(-12,20),(12,20),(32,8),(32,-8),(12,-20),(-12,-20)],6)[:,:2],0,8,1.2,[circle(17,22)],k=1).xf(aim(n,(0,0,1)),c),'stahl')
    for s in(1,-1):p+=bolt(8,13,7,typ='mutter',ueber=6).xf(aim(n),c+V3([s*24,0,0])+n*8)
    return p
# ================================================================ Kühler: Oberkante nach vorn geneigt
KW=MA.KUEHLER;KD=V3([0,math.sin(rad(KW['neigung'])),math.cos(rad(KW['neigung']))]);KN=V3([0,KD[2],-KD[1]]);KM=np.stack([np.cross(KD,KN),KD,KN],1);KL=float(KW['hoehe']);KC=V3(KW['mitte'],float)-[0,24.,0]             # 24 mm weiter hinten: Schutzblech und Gabel kommen beim Einfedern und Einschlagen vorbei
def kuehler():
    """Lamellennetz mit waagrechten Flachrohren, schwarze Seitenkästen, Lüfter hinten, Schutzgitter vorn, Halter"""
    p=P();M=KM;q=lambda a,b,c:KC+M@V3([a,b,c]);p.add(ext(rrect(188,KL-12,2),-11,11,1,k=1).xf(M,KC),'kasten')
    v=np.linspace(-KL/2+10,KL/2-10,57);zz=11.6+2.0*(np.arange(57)%2)
    for s in(1,-1):
        g=grid(np.stack([np.stack([np.full(57,x),v,s*zz],1) for x in(-94,94)]));w=g.V[g.T];n=np.cross(w[:,1]-w[:,0],w[:,2]-w[:,0])[:,2].sum();p.add((g if n*s>0 else g.flip()).xf(M,KC),'bruenier')
    for i in range(15):b=-KL/2+13+i*(KL-26)/14;p.add(ext(rrect(188,3.2,1.2,45),-13.6,13.6,.8,k=1).xf(M,q(0,b,0)),'bruenier')
    for s in(1,-1):p.add(ext(rrect(22,KL+6,8),-20,20,4,k=2).xf(M,q(s*104,0,0)),'kasten')
    for b in(-1,1):p.add(ext(rrect(192,8,2),-16,16,1,k=1).xf(M,q(0,b*(KL/2-3),0)),'kasten')
    p.add(ext(rrect(156,140,16),-34,-11,4,k=1).xf(M,KC),'plastik');p.add(ext(circle(36,30),-46,-33,2,k=1).xf(M,KC),'plastik')
    # Schutzgitter (Foto von vorn: feine waagrechte Stege vor dem Netz)
    for i in range(9):b=-KL/2+18+i*(KL-36)/8;p.add(ext(rrect(206,2.6,1.,45),20,22.6,.5,k=1).xf(M,q(0,b,0)),'plastik')
    for a in(-101,-34,34,101):p.add(ext(rrect(4,KL-26,1.4,45),18,22,.6,k=1).xf(M,q(a,0,0)),'plastik')
    p.add(tube([q(84,KL/2,0),q(84,KL/2+15,0)],13,18),'kasten');p.add(rev(fillet([(0,0),(18,0),(19,2),(19,8),(14,12),(0,12)],1,40),22).xf(aim(KD),q(84,KL/2+14,0)),'gefraest')
    for s in(1,-1):
        a=q(s*98,KL/2+14,-6);p.add(tube([q(s*98,KL/2-2,-4),a],7,10),'kasten');p.add(tube([a,(s*88,270,704)],7,10),'kasten');p.add(rev([(4,-7),(11,-7),(12,-5),(12,5),(11,7),(4,7)],18).xf(AX,a),'gummi')
        b=q(s*96,-KL/2-6,-4);p.add(tube([q(s*96,-KL/2+3,-4),b],6,10),'kasten');p.add(tube(spline([b,(s*92,262,450),(s*84,186,420)],10),6,10),'kasten')
    return p
def schlaeuche():
    """Wasserschläuche rechts zur Pumpe, links vom Kühler zum Kopf, Ausgleichsschlauch"""
    p=huellen([KC+KM@V3([106,-70,-16]),(112,290,498),(122,250,440),(124,196,384),(124,140,342),(122,116,330)],12.5);p+=huellen([KC+KM@V3([-106,66,-16]),(-108,290,640),(-96,240,628),(-72,190,600),(-62,168,572)],12.5);p+=huellen([(62,176,566),(88,216,520),(104,222,450),(112,190,398),(112,150,360)],10,klemm=False);return p
def kabel():
    """Kabelstränge und Schläuche zwischen Rahmen, Motor und Behälter (Fotos beider Seiten)"""
    p=P();L=[([(-30,370,800),(-60,320,752),(-80,240,690),(-86,120,650),(-84,20,612),(-90,-60,570),(-84,-120,520)],7),([(30,370,800),(62,320,748),(80,220,684),(88,110,640),(86,10,610),(84,-70,580)],6),
        ([(92,-160,474),(98,-200,494),(100,-232,512),(99,-280,524),(98,-330,534),(97,-380,564)],6),([(-92,-170,462),(-97,-210,492),(-100,-250,518),(-99,-300,528),(-99,-350,532),(-98,-374,550)],7),([(104,-172,502),(112,-196,498),(112,-222,494),(108,-252,492)],4.5),([(-104,-180,468),(-112,-214,480),(-110,-250,500),(-104,-274,500)],4.5),([(100,-190,534),(108,-206,520),(110,-214,506),(104,-222,490)],3.5),([(-60,40,560),(-88,20,530),(-100,-20,500),(-99,-60,478),(-106,-84,462),(-113,-120,460)],5)]
    for q,r in L:p.add(tube(spline(q,20),r,8),'gummi')
    for x,y,z in((104,-226,496),(-104,-262,504)):p.add(sdf_geo(lambda X,Y,Z:s_box(X,Y,Z,(x,y,z),(7,12,8),3),(x-9,y-14,z-10),(x+9,y+14,z+10),3,tris=160),'kasten')
    return p
# ================================================================ Auspuff
AB=Bahn([k[:3] for k in MA.KRUEMMER],glatt=9);KE=AB.l
def _sr(s):
    i=[AB.weg(V3([k[:3]],float))[0] for k in MA.KRUEMMER];return np.interp(s,i,[k[3] for k in MA.KRUEMMER])
def kruemmer():
    """Rohr matt schwarz vom Kopf hinter dem Kühler hinab, großer Kasten unter dem Motor mit Querrippen und Schellen, Rohr zum Topf, Lambdasonde"""
    p=P();s0=AB.weg(V3([(42,150,222.)]))[0];s1=AB.weg(V3([(62,-150,216.)]))[0];w=AB.weg;hz=lambda V:np.clip(.30*np.exp(-(w(V)/150.)**1.3),0,1)
    S=np.linspace(0,s0,20);p.add(tube(V3([AB.p(s) for s in S]),np.interp(S,[0,s0*.8,s0],[17,18.5,24]),16,caps=None,exakt=True),'bruenier',dict(b=hz))
    for s in(18,s0*.42,s0*.72):p.add(rev([(17,-2.4),(19.2,-1.6),(19.6,0),(19.2,1.6),(17,2.4)],20).xf(AB.M(s),AB.p(s)),'bruenier',.2)
    # Kasten: gerundeter Querschnitt, vorn und hinten eingezogen (Unterkante nach Foto rechts)
    K=[(148,46,205,20,18),(134,46,206,40,26),(118,48,207,60,30),(104,49,212,66,34),(66,50,216,68,37.5),(-130,50,216.5,68,37),(-150,51,218,66,34.5),(-170,58,219.5,58,30.5),(-196,80,222.5,38,26.5),(-222,99.5,229,26,24.8),(-250,113,236,24.6,24.6),(-275,125.5,246,24,24)]
    c=superell(1.,1.,3.,24);R=[]
    for y,x,z,a,h in K:R.append(np.c_[x+c[:,0]*a,np.full(24,float(y)),z+c[:,1]*h])
    g=voll(loft(R));p.add(g if _vol(g)>0 else g.flip(),'kasten')
    for y in(112,97,-2,-79,-142,-158):
        x,z,a,h=(np.interp(-y,[-k[0] for k in K],[k[j] for k in K]) for j in(1,2,3,4));q=[np.c_[x+c[:,0]*(a+d),np.full(24,y+e),z+c[:,1]*(h+d)] for d,e in((-1.,3.),(1.4,2.2),(2.6,0.),(1.4,-2.2),(-1.,-3.))];g=grid(np.stack(q),False,True);o=g.V[g.T];n=np.cross(o[:,1]-o[:,0],o[:,2]-o[:,0]);p.add(g if (n*(o.mean(1)-[x,y,z])).sum()>0 else g.flip(),'bruenier')
    p.add(tube(V3([AB.p(s) for s in np.linspace(AB.weg(V3([(100,-226,231.)]))[0],KE-1,8)]),np.linspace(24,25,8),20),'kasten');p+=sbolt(116,-120,232,8,'hex',washer=False)
    u,n=AB.lage(s0*.86,100,19);p.add(rev([(0,0),(9,0),(9,7),(7,8),(7,20),(4,22),(0,22)],14).xf(aim(n),u-n*1.5),'stahl');p.add(tube(spline([u+n*20,u+n*38,(10,190,300),(-20,170,320)],12),2.8,7),'gummi')
    for y in(60,-110):p.add(tube([(50,y,250),(40,y,276)],7,10),'kasten')
    return p
# Topf: runder, nach vorn spitz zulaufender Körper auf leicht steigender Achse (am Foto von rechts und hinten vermessen): y, x, Unterkante z, Radius
TS=[(-262,121,217.,26.5),(-290,136,225.5,30.5),(-320,150,236,35),(-345,161,243.5,40),(-370,171,251,45.),(-400,182,261,50),(-432,193,271.5,53),(-520,207,304,55.5),(-600,217,335.2,57.4),(-690,227,371.5,58.6),(-720,230,383.,58.6)]
_y=[-t[0] for t in TS];_fr=PchipInterpolator(_y,[t[3] for t in TS]);_fx=PchipInterpolator(_y,[t[1] for t in TS]);_fz=PchipInterpolator(_y,[t[2]+t[3]/.93 for t in TS])
def tk(y):
    """-> Mitte, Außenrichtung, Hochrichtung, Achse nach hinten, Radius/59 (zweimal) in der Ebene y; vor dem Topf läuft die Achse auf dem Rohr"""
    k=-y
    if k<262:
        s=np.linspace(KE-260,KE-20,60);q=V3([AB.p(i) for i in s]);j=np.clip(np.interp(k,-q[:,1],np.arange(60)),0,59);m=V3([np.interp(j,np.arange(60),q[:,i]) for i in range(3)]);w=np.clip((262-k)/40,0,1);e=V3([_fx(262),-262,_fz(262)])-V3([np.interp(262,-q[:,1],q[:,i]) for i in range(3)]);m=m+e*(1-w);m[1]=y;i0=int(np.clip(j,1,58));t=unit(q[i0+1]-q[i0-1]);t=t if t[1]<0 else -t;r=24.5
    else:
        k=min(k,_y[-1]);A=max(k-6,_y[0]);B=min(k+6,_y[-1]);m=V3([_fx(k),y,_fz(k)]);t=unit(V3([_fx(B)-_fx(A),-(B-A),_fz(B)-_fz(A)]));r=float(_fr(k))
    u=unit(np.cross(t,[0,0,1.]));u=u if u[0]>0 else -u;v=np.cross(u,t);v=v if v[2]>0 else -v;return m,u,v,t,r/59.,r/59.
def _kreis(y,r,n=48,ax=0.):
    m,u,v,t,*_=tk(y);w=np.arange(n)*2*math.pi/n;return m+t*ax+r*(np.cos(w)[:,None]*u+np.sin(w)[:,None]*v)
AE=V3(MA.AUSLASS_ENDE,float)
# Hitzeblech: Querschnitt mit weichen Kanten, sitzt oben 15 über dem Körper und liegt außen fast an; alle Schnitte schräg (oben weiter hinten)
SQ=V3(rund([(30,-56),(54,-40),(67,-7),(57,38),(30,71.),(-18.5,76),(-47,53),(-60,34),(-62,0),(-30,-50)],[8,14,34,38,34,30,20,10,14,14],10)[:,:2])
def _strahl(Q,a):
    e=V3([math.cos(a),math.sin(a)]);A=Q;B=np.roll(Q,-1,0)-Q;D=e[0]*B[:,1]-e[1]*B[:,0];D=np.where(np.abs(D)<1e-9,1e-9,D);r=(A[:,0]*B[:,1]-A[:,1]*B[:,0])/D;s=(A[:,0]*e[1]-A[:,1]*e[0])/D;return float(max(r[(s>=-1e-6)&(s<=1+1e-6)&(r>0)]))
_SR=np.array([_strahl(SQ,rad(w)) for w in range(-180,181)])
def _hr(y0,a):
    """Abstand Achse -> Blech im Schnitt y0 beim Winkel a (Grad): hinten Kantenform, zur Spitze hin runder Bogen dicht über dem Rohr"""
    r=tk(y0)[4]*59.;w=np.clip((-y0-385)/70,0,1);w=w*w*(3-2*w);k=np.interp(-y0,[380,450,480,540,640,690,720],[.92,1.0,1.05,1.05,1.02,.97,.95]);rund_=r+np.interp(-y0,[180,262,330,400],[4.5,5.,6.,8.])
    return w*np.interp(a,np.arange(-180,181),_SR)*k+(1-w)*rund_
def blech(Y,a,d=0.):
    """Punkt auf dem Blech: Lage Y (mm, bereinigt um die Schräge), Winkel a in Grad, d Abstand nach außen"""
    s=.85*np.clip((-Y-262)/90,0,1);y0=Y
    for _ in range(3):y0=Y-s*_hr(y0,a)*math.sin(rad(a))
    m,u,v,*_=tk(y0);r=_hr(y0,a)+d;return m+u*(r*math.cos(rad(a))+4.*np.clip((-y0-440)/120,0,1))+v*r*math.sin(rad(a))
UK=V3([(-720,407),(-650,406),(-635,404.3),(-622,398.5),(-600,392.5),(-572,391.8),(-543,392.6),(-525,387.8),(-472,366.1),(-415,341),(-369,318.9),(-357,308),(-344.6,292.6),(-328,276.5),(-309,264.),(-280,251),(-249,240.),(-215,228.5),(-182,220),(-170,218)])          # Unterkante im Seitenbild (y, z)
def _unten(Y,a0=-32,a1=75):
    f=lambda a:(lambda p:p[2]-np.interp(-p[1],-UK[::-1,0],UK[::-1,1]))(blech(Y,a))
    if f(a0)>0:return a0
    for _ in range(26):
        c=(a0+a1)/2
        if f(c)<0:a0=c
        else:a1=c
    return a0
def _blech(Y,hi,n,stufe=lambda y:0.,dick=2.2):
    Q=[]
    for y in Y:
        lo=_unten(y)+(np.interp(-y,[640,646,650,653],[0,2,6,14]));h=hi(y);st=stufe(y);R=[blech(y,lo+.6,-7.5),blech(y,lo,-3.2),blech(y,lo+.7,-.9),blech(y,lo+3.,st*.5)]+[blech(y,a,st) for a in np.linspace(lo+7.,h,n)];Q.append(R)
    g=schale(np.array(Q),dick);return g if _vol(g)>0 else g.flip()
def zahnring(y,r,b=4.6,n=88):
    """umlaufende Naht mit feinen Zähnen zwischen Körper und Kappe"""
    m,u,v,t,*_=tk(y);w=np.arange(2*n)*math.pi/n;c=np.cos(w)[:,None]*u+np.sin(w)[:,None]*v;h=np.where(np.arange(2*n)%2,1.5,.3)[:,None];R=[m-t*b/2+c*(r-1),m-t*b/2+c*(r+h),m+t*b/2+c*(r+h),m+t*b/2+c*(r-1)];g=grid(np.stack(R),False,True);o=g.V[g.T];n_=np.cross(o[:,1]-o[:,0],o[:,2]-o[:,0]);return g if (n_*(o.mean(1)-m)).sum()>0 else g.flip()
SCHR_K=((185.6,453.),(274.5,439.))
SECHS=V3([(215.6,485.2),(252.3,488.1),(267.2,468.7),(259.8,437.3),(235.9,405.9),(223.9,404.4),(209.,420.9),(208.1,459.8)])[::-1]                                              # Rand der Mulde (x, z) am Foto von hinten
def kappe():
    """Endkappe: matter Guss, runder Ring schräg zur Achse, Haube läuft auf den fast senkrecht stehenden Muldenrand zu, Mulde mit Flächen, schwarzes Rohr, zwei Schrauben links und rechts"""
    p=P();m,u,v,t,a,b=tk(-694);r=59.4;CR=V3([233.,444.]);W=sorted({round(x,4) for x in list(np.arange(0,360,8.))+[math.degrees(math.atan2(z-CR[1],x-CR[0]))%360 for x,z in SECHS]});SR=V3(rund(SECHS,3.,30)[:,:2])
    ring=lambda k,ax:V3([m+t*ax+k*(math.cos(rad(w))*u+math.sin(rad(w))*v) for w in W])
    sechs=lambda k,yy:V3([(lambda q:[q[0],yy+.03*(q[1]-CR[1]),q[1]])(CR+k*_strahl(SR-CR,rad(w))*V3([math.cos(rad(w)),math.sin(rad(w))])) for w in W])
    RO=V3([232.9,-718,446.4])                                                                   # Mitte des Rohrs am Grund der Mulde
    rohr_=lambda k,ax:V3([RO+t*ax+k*(math.cos(rad(w))*u+math.sin(rad(w))*v) for w in W])
    f=lambda R:(lambda g:(lambda o:g if (np.cross(o[:,1]-o[:,0],o[:,2]-o[:,0])*(o.mean(1)-(m-t*40))).sum()>0 else g.flip())(g.V[g.T]))(grid(np.stack(R),False,True))
    p.add(f([ring(r-2.5,-.5),ring(r-.6,0),ring(r,.8),ring(r,17.),ring(r-.8,18.2),ring(r-3.2,18.6),ring(r-4.2,20.)]),'gabelalu');A=ring(r-4.2,20.);B=sechs(1.06,-736.6);p.add(f([A]+[A*(1-s)+B*s+t*w for s,w in((.3,2.2),(.62,2.6),(.85,.6))]+[B,sechs(1.,-739.6),sechs(.93,-739.4)]),'gabelalu')
    g=grid(np.stack([sechs(.93,-739.4),sechs(.86,-737.5),rohr_(20.6,0.),rohr_(19.6,-1.)]),False,True);o=g.V[g.T];g=g if (np.cross(o[:,1]-o[:,0],o[:,2]-o[:,0])*(RO+t*400-o.mean(1))).sum()>0 else g.flip();p.add(g,'gabelalu')
    c=RO;M=np.stack([u,np.cross(t,u),t],1);M=M if np.linalg.det(M)>0 else np.stack([-u,np.cross(t,-u),t],1)
    p.add(rev([(19.9,-1.2),(13.2,-1.2)],36).xf(M,c),'kasten');g=rev(fillet([(11.4,-34),(11.4,3.),(13.4,3.),(13.4,-1.4)],.5,40),28);p.add((g.flip() if _vol(g)>0 else g).xf(M,c),'bruenier');p.add(rev([(11.6,-30),(0,-30)],20).xf(M,c),'kasten')
    for x,z in(SCHR_K):
        q=V3([x,-718,z])-m;q=u*(q@u)+v*(q@v);k=float(np.linalg.norm(q));n=unit(t*1.4+unit(q));e=unit(q);w=math.degrees(math.atan2(e@v,e@u));H0=sechs(1.05,-737.);i=int(np.argmin(np.abs((np.array(W)-w+180)%360-180)));A=m+t*20+e*(r-4.2);B=H0[i];s=np.clip((r-4.2-k)/(r-4.2-np.linalg.norm((B-m)-t*((B-m)@t))),0,1);q=A+(B-A)*s+n*2.6
        p.add(rev([(8.2,-7),(8.2,1.),(7.4,1.7),(6.2,1.7),(5.8,-.8),(0,-.8)],20).xf(aim(n),q),'gabelalu');p+=bolt(5.5,9.4,3.2,typ='inbus',washer=False).xf(aim(n),q-n*.8)
    return p
def endtopf():
    """runder schwarzer Körper mit gezahnter Naht vorn und hinten, graues Hitzeblech mit umgelegter Unterkante, davor das schmale Schild bis zur Schelle, matte Gusskappe mit Mulde"""
    p=P();Y=[-262,-276,-290,-305,-320,-345,-370,-400,-432,-520,-600,-660,-692];g=voll(loft([_kreis(y,tk(y)[4]*59.) for y in Y]));p.add(g,'kasten')
    p.add(zahnring(-430,53.2),'bruenier');p.add(zahnring(-691,58.8),'bruenier');p+=kappe()
    m,u,v,t,*_=tk(-266);p.add(rev([(24,-7),(28.4,-5.6),(29.4,-2),(29.4,2),(28.4,5.6),(24,7)],30).flip().xf(np.stack([u,np.cross(t,u),t],1) if np.linalg.det(np.stack([u,np.cross(t,u),t],1))>0 else np.stack([-u,np.cross(t,-u),t],1),m),'kasten')
    st=lambda y:0.
    p.add(_blech([-653,-651,-648,-643,-635,-622,-600,-575,-545,-522,-495,-465,-435,-412,-404.5],lambda y:np.interp(-y,[404,560,653],[110,113,136]),13),'motor')
    p.add(_blech([-400,-392,-380,-368,-362.5,-358,-345,-328,-310,-290,-270,-250,-232,-214,-200,-190,-184],lambda y:np.interp(-y,[184,190,200,230,300,404],[40,62,80,92,100,117]),11,stufe=lambda y:1.8 if y<-361 else 0.),'motor')
    nrm=lambda Y,a:(lambda e:e if e@(blech(Y,a)-tk(Y)[0])>0 else -e)(unit(np.cross(blech(Y+2,a)-blech(Y-2,a),blech(Y,a+2)-blech(Y,a-2))))
    for Y,a_ in((-560,74),(-425,76)):p.add(rev([(7.6,-3),(7.6,.25),(6.8,.5),(4.6,.3),(4.,-1.6),(0,-1.6)],16).xf(aim(nrm(Y,a_)),blech(Y,a_)),'bruenier')
    c=blech(-203,30);n=nrm(-203,30);p.add(rev([(9.2,-4),(9.2,.3),(8.3,1.),(7.2,.2),(6.8,-3.),(0,-3.)],20).xf(aim(n),c),'kasten');p+=bolt(6,9,3,typ='inbus',washer=False).re(schraube='bruenier').xf(aim(n),c-n*3.)
    h=V3([177,-452,425.]);p.add(tube([h+[-6,0,0],h+[10,0,0]],[16,16],18,bev=2),'kasten');p+=sbolt(187,-452,425,8,'inbus');p.add(ext(rund([(-470,436),(-470,392),(-434,384),(-434,436)],10)[:,:2],174,180,1.2,k=1).xf(YZ),'kasten');return p
def ohne_topf():
    """ohne Endtopf bleibt die lose Schelle am Rohr"""
    s=KE-24;p=P((lathe([(24.4,-8),(26.4,-8),(26.4,8),(24.4,8)],30,.5).xf(AB.M(s),AB.p(s)),'stahl',.2));u,n=AB.lage(s,60,26);t=unit(np.cross(AB.d(s),n))
    for k in(-1,1):p.add(ext(rrect(13,14,2.5),-1.2,1.2,.5,k=1).xf(aim(t,n),u+n*5+t*k*4),'stahl')
    p+=bolt(6,10,5,washer=False).xf(aim(t),u+n*6+t*5.4);p.add(tube([u+n*6-t*12,u+n*6+t*6],3,8),'stahl');return p
# ================================================================ Federbein und Umlenkung
FBO,FBU=V3(MA.FEDERBEIN_OBEN,float),V3(MA.FEDERBEIN_UNTEN,float)
def federbein():
    """schwarzes Zentralfederbein; oberes Auge = Ursprung, entlang -z"""
    L=float(np.linalg.norm(FBO-FBU));o,u,f=P(),P(),P();A=aim((1,0,0),(0,1,0));o.add(rev(fillet([(0,-12),(18,-13),(23,-18),(25,-26),(25,-40),(31,-41),(32,-43),(32,-46),(31,-47),(0,-47)][::-1],1.,40),28),'kasten');o.add(rev([(7,-L*.86),(7,-40)],14),'chrom');o.add(rev([(0,-74),(15,-72),(14,-54),(10,-46)],18),'gummi')
    u.add(rev(fillet([(0,-L+12),(16,-L+12),(19,-L+18),(22,-L+26),(22,-L+48),(31,-L+50),(32,-L+52),(32,-L+55),(31,-L+57),(22,-L+57),(22,-L+116),(19,-L+120),(7.4,-L+121)],1.,40),28),'kasten');f.add(feder_(-L+57.5,-47.5,27,5.4,5.,9,20),'feder')
    eye=lambda z:P((lathe([(6,-14),(14,-14),(14,14),(6,14)],24,1.2).xf(A,(0,0,z)),'kasten',None),(tube([(-20,0,z),(20,0,z)],6.2,12),'stahl',None))
    o+=eye(0);u+=eye(-L);return dict(o=o,u=u,f=f,zf=(-47.5,-L+57.5))
def umlenkung():
    """Umlenkhebel unter der Schwinge mit dicken Lagern (Foto links und rechts: unter der Raste sichtbar)"""
    p=P()
    for s in(1,-1):p+=plz([(-150,236),(-182,230),(-240,246),(-254,262),(-240,276),(-196,272),(-156,258)],s*24,8,'kasten',1.4,[circle(6,12,(-168,244)),circle(6,12,(-238,261))],r=9)+plz([(-222,250),(-250,252),(-250,334),(-236,346),(-222,334)],s*15 if 0 else s*36,6,'kasten',1.2,r=8)
    for y,z,r in((-168,244,16),(-236,261,14)):p.add(tube([(-46,y,z),(46,y,z)],6,12),'stahl');p.add(tube([(-20,y,z),(20,y,z)],r,18),'kasten');p+=sbolt(43,y,z,10,'hex')+sbolt(-43,y,z,10,'mutter',-1)
    p.add(ext(rrect(76,40,6),-5,5,2,k=1).xf(aim((0,-.1,1)),(0,-146,250)),'kasten');return p
# ================================================================ Rastenanlagen (Alu-Guss, grau) und Beifahrerhalter
RB=V3([0,-289,350.])
# Umrisse aus den beiden Seitenfotos (über die Fotokameras auf x = 150 zurückgerechnet, 0,25 mm je Bildpunkt)
AR_=[(-375,481.6),(-369,484.4),(-337,480),(-320,470),(-298.4,456),(-288,462),(-274,458),(-266,436),(-259,425),(-233.4,408.3),(-228.3,398),(-225.5,385.4),(-213,371),(-214,361),(-233.5,360),(-245,349),(-242.4,338.2),(-229.7,332),(-204,325.4),(-190,313),(-202,303),(-240,313),(-265.4,322.8),(-286,325.3),(-306,331.6),(-337,341),(-367.5,354.2),(-400.7,370.7),(-421,388.5),(-446,408),(-464,421),(-449,436),(-438,432),(-363.6,430.5),(-366,447.3),(-373.7,472.7)]
LR_=[[(-420,413),(-409.6,411.4),(-352,410.9),(-342,402.8),(-321.5,396.5),(-305,388.4),(-299.8,376.2),(-300.6,362.2),(-307.5,352.7),(-331.7,359.5),(-357.3,369.6),(-377.7,386.1),(-403.2,401.8)],[(-361,462),(-331.6,460.2),(-315,448.6),(-357.2,448.4)],[(-354,438.4),(-297,435),(-287,424.4),(-348.3,424.8)],[(-270.4,398),(-250,402.8),(-250.5,385.3),(-256.4,375.1),(-274.3,373.7)]]
AL_=[(-376.2,483),(-370,485.6),(-334,477),(-316,464.6),(-265.4,426),(-237.4,408.3),(-229.7,389.3),(-222,381),(-213,372),(-219,362),(-230,363.8),(-245,355),(-248.2,345),(-245,339.6),(-204.3,326),(-190,315),(-206,305),(-258,324),(-283.4,329),(-298.6,344.5),(-299,375),(-302.4,387.3),(-316.4,395.4),(-334.3,403),(-354.7,417),(-366,446),(-372.4,469)]
LL_=[[(-325.3,458.5),(-361.7,460.4),(-357.2,448.2),(-316.9,447.3)],[(-296,435.7),(-354,437),(-350.8,425.3),(-283.2,424)],[(-249.6,400),(-264,400),(-274.6,398),(-275,375.6),(-252.7,385)]]
def _form(A,H=(),r=2.5,innen=2.4):
    """Kontur mit runden Ecken und Löchern als shapely-Fläche"""
    p=Polygon(A).buffer(-r,quad_segs=4).buffer(2*r,quad_segs=4).buffer(-r,quad_segs=4)
    for h in H:p=p.difference(Polygon(h).buffer(-innen,quad_segs=4).buffer(innen,quad_segs=4))
    return p.simplify(.25)
def _exts(p,h0,h1,bev,k=1,bot=True):
    """shapely-Fläche(n) in der Ebene y,z -> Bleche mit Fase entlang x"""
    f=lambda l:ccw(V3(l.coords)[:-1]);return [ext(f(q.exterior),h0,h1,bev,[f(i) for i in q.interiors],k=k,bot=bot).xf(YZ) for q in(p.geoms if hasattr(p,'geoms') else [p]) if q.geom_type=='Polygon' and q.area>6]
@cached
def _guss(seite,ver=4):
    """Rastenplatte als Gussteil: Fersenblech mit abgeschrägter Oberkante und Lippen um die Schlitze, Arme mit erhabenem Rand, Augen"""
    A,H,augen,haken=(AR_,LR_,((-218,371),(-195.5,313.5)),True) if seite=='r' else (AL_,LL_,((-218,371.5),(-196,315)),False);p=_form(A,H);G=[]
    ob=V3([(-377,484),(-337,480),(-320,470),(-298,456),(-262,428),(-234,408.6)]) if haken else V3([(-377,485),(-334,477),(-316,464.6),(-265.4,426),(-237.4,408.3)])
    d=np.gradient(ob,axis=0);n=np.stack([d[:,1],-d[:,0]],1);n/=np.linalg.norm(n,axis=1,keepdims=True);n=n*np.where(n[:,1:]>0,-1,1);w=np.interp(np.arange(len(ob)),[0,len(ob)-1],[13.,8.])[:,None];i=ob+n*w
    band=Polygon(np.concatenate([ob-n*6,(ob+n*(w-1.))[::-1]])).buffer(0);G+=_exts(p.difference(band).buffer(0),147,153.4,1.5,1)
    q=lambda a,b:np.stack([a[:,0]*0+b,a[:,0],a[:,1]],1);t=np.linspace(0,1,7)[1:-1,None];ri=np.stack([q(ob+n*.8,146.4),q(ob+n*3,150.6),q(i-n*2,154.1),q(i+n*.6,153.6),q(i,150),q(ob+n*4,145),q(ob+n*.6,143.6)],1);g=loft(list(ri));G.append(voll(g))
    ring=lambda q,a,b:q.buffer(-a,quad_segs=3).difference(q.buffer(-b,quad_segs=3))
    arm=box(-470,300,-303,425) .union(box(-303,300,-180,372)) if haken else box(-300,300,-180,366);kn=Point(-297,346).buffer(17)
    G+=_exts(ring(p.difference(band.buffer(1)),.9,4.4).intersection(arm).difference(kn).simplify(.22),152.6,156.4,1.1,1,False)
    for l in H[-3:]:o=Polygon(l).buffer(-2.4,quad_segs=4).buffer(4.6,quad_segs=4);G+=_exts(o.difference(o.buffer(-2.3,quad_segs=4)).simplify(.22),152.6,155.,.8,1,False)
    for a in augen:G.append(rev(fillet([(0,134),(12.2,134),(12.8,135),(12.8,155.6),(11.8,156.8),(0,156.8)],.8,40),26).xf(AX,(0,*a)))
    G.append(rev(fillet([(0,144),(16,144),(17,146),(15,160),(14,167),(0,167)],1.4,40),26).xf(AX,(0,-293,347)))
    if haken:G.append(rev(fillet([(9,142),(15.4,142),(15.8,143),(15.8,155),(15,156),(9,156)],.6,40),28).xf(AX,(0,-453,422)))
    if haken:
        for g in G:g.V=np.array(g.V,float);g.V[:,0]+=np.clip((-300-g.V[:,1])/150,0,1.1)*16;g.N=None
    return join(G)
def rastenplatte():
    """rechts langer Ausleger bis zum Topfhalter, links kurzer Halter; beide mit Fersenblech (drei schräge Schlitze), rechts Hauptbremszylinder"""
    p=P((_guss('r'),'gabelalu',SILB));q=P((_guss('l'),'gabelalu',SILB))
    for y,z in((-218,371),(-195.5,313.5)):p+=sbolt(156.4,y,z,8,'inbus');q+=sbolt(156.4,y,z,8,'inbus')
    for a,b in((152.4,166),):p.add(rev(fillet([(0,a+6),(9.8,a+6),(9.8,b+6.4),(8.6,b+7.4),(5,b+7.4),(4.6,b+4),(0,b+4)],.6,40),22).xf(AX,(0,-453,422)),'gummi')
    p+=sbolt(152.6,-281,452.6,6,'inbus');p.add(rev([(0,-1),(8,-1),(8,1.2),(7,2),(4,2),(3.8,.6),(0,.6)],18).xf(AX,(153,-287,403.7)),'kasten');p+=q.mir()
    # Hauptbremszylinder rechts innen am Fersenblech
    a,b=V3([142,-314,366]),V3([142,-303,470]);d=unit(b-a);p.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,tuple(a+d*44),tuple(b),9.4,2),s_box(x,y,z,tuple(a+d*88),(8,15,9),3),4),(128,-332,400),(158,-284,480),2.8,tris=520),'kasten');p.add(tube([a,a+d*50],4,8),'edelstahl');p.add(ext(rrect(16,20,3),-7,7,1.4,k=1).xf(aim((1,0,0)),a),'edelstahl')
    p.add(tube(spline([V3(b)+d*2,(141,-300,492),(134,-272,502),(130,-236,492),(127,-204,462)],14),4.2,9),'gummi');return p
def raste(s):
    """Fußraste aus Alu mit Querrillen, silbernes Gelenk, Fühlerstift am Ende"""
    p=P((sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(178,-289,350),(9,12,12),3),s_cap(x,y,z,(182,-289,350),(198,-289,352),11,10),4),(164,-306,334),(204,-272,366),2.6,tris=420),'gabelalu',SILB));p.add(tube([(178,-306,351),(178,-272,351)],4.4,10),'edelstahl');
    # Körper: oben gerade mit flachen Zähnen in Reihen, unten glatt und nach außen dünner, hochgezogenes Ende (Fotos von vorn und hinten)
    c=superell(1.,1.,2.6,24);w=np.arctan2(c[:,1],c[:,0]);q=lambda x,d=0.:(lambda b,o:np.c_[np.full(24,float(x)),-289+c[:,0]*(12.4-(x-194)*.02+d),o-b+c[:,1]*(b+d)])(np.interp(x,[194,264],[11.6,7.4]),np.interp(x,[194,264],[363.2,365.2]))
    g=voll(loft([q(194),q(230),q(262),q(266,-1.6)]));p.add(g if _vol(g)>0 else g.flip(),'gefraest')
    h=np.where(np.sin(w)>-.15,np.where(np.arange(24)%2==0,2.3,.5),-1.2)
    for i in range(12):
        x=198+i*5.3;g=voll(loft([q(x,0)+np.c_[np.zeros(24),c*h[:,None]],q(x+2.7,0)+np.c_[np.zeros(24),c*h[:,None]]]));p.add(g if _vol(g)>0 else g.flip(),'gefraest')
    p.add(tube([(259,-289,361),(270,-289,367)],[8.6,7.6],16,bev=2),'gefraest')
    p.add(rev([(0,-38),(2.6,-38),(3.9,-36),(4.1,-34),(3.6,-31.6),(2.7,-30),(2.7,-8),(5,-7),(5,0),(0,0)],12).xf(aim((-.52,.36,1)),(259,-291,353)),'edelstahl');return p if s>0 else p.mir()
def beifahrer(s):
    """dunkelgrauer Guss aus einem Stück (Umriss und Fenster aus dem Foto von rechts), silberne Klappraste hochgeklappt mit Zähnen auf der Trittseite"""
    def l(q,x):      # Bildpunkte des Ausschnitts -> y,z in der Tiefe x
        q=V3(q);y=-580+q[:,0]*.26667;z=690-q[:,1]*.26667;k=(8242-x)/8112.;return np.c_[472+(y-472)*k,923+(z-923)*k]
    X=np.linalg.solve(V3([[-429,666,1],[-364,624,1],[-506,528,1]]),V3([133,112,183.]));sch=lambda g:type(g)(np.c_[g.V[:,0]+g.V[:,1:]@X[:2]+X[2],g.V[:,1:]],g.T)
    o=Polygon(l([(566,60),(612,96),(690,150),(800,222),(872,262),(866,296),(780,360),(612,470),(530,522),(432,592),(330,664),(240,712),(222,690),(238,590),(268,578),(348,492),(396,424),(468,250),(528,112)],140))
    for c in((572,102),(830,258)):o=o.union(Point(*l([c],130)[0]).buffer(11.4,16))
    o=o.buffer(4,16).buffer(-8,16).buffer(4,16).simplify(.12);w=Polygon(fillet(list(l([(576,180),(650,186),(738,240),(742,300),(470,470),(424,500),(436,444)],140)),[4,14,14,14,30,2.5,8],30,True)).buffer(0).simplify(.08)
    p=P((sch(ext(ccw(V3(o.exterior.coords)[:-1]),-6.5,6.5,2.6,[ccw(V3(w.exterior.coords)[:-1])[::-1]],k=2).xf(YZ)),'bruenier',None))
    for y,z in((-429,666),(-363,624)):
        x=float(X@V3([y,z,1]));p.add(rev([(0,x-7),(12,x-7),(12.4,x+7.4),(11.4,x+8.6),(8.4,x+8.6),(7.8,x+5.4),(0,x+5.4)],22).xf(AX,(0,y,z)),'bruenier');p+=bolt(8,13,3.4,typ='inbus',washer=False).re(schraube='bruenier').xf(AX,(x+5.4,y,z))
    c=l([(226,652)],192)[0];a,b=l([(192,606),(28,398)],192);d=unit(V3([0,*(b-a)]));n=V3([0,-d[2],d[1]]);n=n if n[2]>0 else -n;M=np.stack([d,n,np.cross(d,n)],1)
    q=l([(206,592),(292,636),(244,712),(160,664)],192);p.add(ext(ccw(V3(q)),178,206,2.2,k=1).xf(YZ),'gefraest')
    e=V3([192,*c]);t=l([(200,684),(160,722)],192);p.add(tube([(192,*t[0]),(192,*t[1])],4,10),'stahl')
    a=V3([192,*(l([(188,612)],192)[0])]);p.add(ext(V3([(-6,-7),(70,-3.6),(75,-1.4),(75,3.6),(72,4.2),(-6,5.4)]),-12,12,1.2,k=1).xf(M,a),'gefraest')
    for i in range(14):x=4+i*4.9;h=5.3-x*.016;p.add(ext(V3([(x,h-1),(x+4.2,h-1),(x+3.1,h+2.),(x+1.1,h+2.)]),-11.4,11.4,0,k=1).xf(M,a),'gefraest')
    return p if s>0 else p.mir()
BPO=V3([156,-289,350.]);GH=V3([-156,-291,350.])
def bremspedal():
    """Fußbremshebel grau, unter der Raste gelagert, Tritt nach außen, Druckstange zum Zylinder"""
    p=plz([(-300,340),(-287,346),(-276,330),(-262,311),(-251,302),(-239,297.4),(-170,299.6),(-150,299.4),(-141,292),(-148,284.6),(-170,287.4),(-226,283.4),(-241,281),(-259,283.4),(-284,300),(-300,322)],141,8,'zinkguss',1.6,r=[8,8,16,20,10,16,30,5,4,5,30,20,14,20,24,14])
    p.add(rev([(0,134),(12,134),(12,146),(0,146)],20).xf(AX,(0,-292,334)),'zinkguss',SILB)
    p.add(tube(spline([(142,-152,292),(160,-146,292),(190,-144,294)],8),6.4,12),'zinkguss');M=rotm((1,0,0),-6);p.add(ext(rrect(42,24,5),-4,3,1.4,k=1).xf(M,(203,-146,295)),'zinkguss')
    for i in range(4):p.add(ext(rrect(4.6,17,2.,40),2.6,5.,.9,k=1).xf(M,V3([203,-146,295])+M@V3([-14+i*9.4,0,0])),'zinkguss')
    p.add(tube([(158,-300,356),(150,-312,362),(142,-314,368)],5,10),'edelstahl');return p
def schalthebel():
    """Schalthebel grau, auf der Rastenachse gelagert, vorn Tritt mit Gummi, hinten unten Kugelgelenk; silberne Stange nach vorn zur Schaltwelle"""
    p=plz([(-300,362),(-286,362),(-270,344),(-188,308),(-150,297),(-148,285),(-166,282),(-190,290),(-270,322),(-288,326),(-296,296),(-306,296),(-310,330)],-162,7,'zinkguss',1.6,r=[9,9,14,30,6,6,10,30,14,8,5,5,20]);p.add(rev(fillet([(0,157),(14,157),(15,158),(15,167),(14,168),(0,168)],.8,40),24).xf(aim((-1,0,0)),(0,-291,350)),'zinkguss',SILB);p+=sbolt(-168,-291,350,10,'inbus',-1,washer=False)
    p.add(tube([(-164,-155,291),(-226,-155,291)],5,12),'stahl');S=[(0,190),(8.4,190),(9.6,192)]
    for i in range(6):x=194+i*6;S+=[(10,x),(10,x+3.4),(8.8,x+4.2),(8.8,x+5.2)]
    p.add(rev(S+[(10,231),(9,233),(0,233)],16).xf(aim((-1,0,0)),(0,-155,291)),'gummi');p.add(tube([(-153,-302,298),(-146,-61,257)],3.6,10),'edelstahl')
    for c in((-153,-302,298),(-146,-61,257)):p.add(rev([(0,-7),(6,-7),(7.4,-4),(7.4,4),(6,7),(0,7)],14).xf(AX,c),'edelstahl')
    p.add(tube([(-164,-302,298),(-150,-302,298)],4,10),'stahl');p+=bolt(6,10,3.4,typ='inbus',washer=False).xf(aim((-1,0,0)),(-232.6,-155,291));return p
# ================================================================ Seitenständer
SPO=V3(MA.STAENDER_L,float);SF=unit(V3(MA.STAENDER_FUSS_L,float)-SPO);SL=float(np.linalg.norm(V3(MA.STAENDER_FUSS_L,float)-SPO))
def _se():
    x=-.56;k=math.cos(rad(76));y=(k-x*SF[0]+SF[2]*.8)/SF[1]
    for _ in range(30):z=-math.sqrt(max(0,1-x*x-y*y));y=(k-x*SF[0]-z*SF[2])/SF[1]
    return unit(V3([x,y,z]))
SE=_se();SX=unit(np.cross(SF,SE));SR=np.stack([SX,unit(np.cross([0,0,1.],SX)),np.cross(SX,unit(np.cross([0,0,1.],SX)))],1)            # ausgeklappt; das Spiel dreht um die X-Achse des Knotens 76 Grad nach hinten (Lage am Foto)
def staender():
    """schwarzes Rohr mit Kröpfung und schräger Fußplatte, ausgeklappt gebaut"""
    q=unit(np.cross(SE,[0,1.,0]));q=q if q[2]>0 else -q;L=SL+6;w=lambda s,b=0:SPO+SE*s+q*b;p=P();c=spline([w(-4),w(60,-2),w(130,-3),w(L,0)],18);p.add(tube(c,np.interp(np.linspace(0,1,18),[0,.1,1],[12,10.8,10]),14,exakt=True),'kasten')
    o=w(L+4);p.add(ext(superell(30,17,2.6,24),-4,3,1.4,k=1).xf(aim(unit((.14,0,1.)),(0,1,0)),V3([o[0]-6,o[1],o[2]])),'kasten');p.add(rev(fillet([(0,-13),(15,-13),(16,-12),(16,12),(15,13),(0,13)],1,40),22).xf(aim(-SX),SPO),'kasten');p+=bolt(10,17,6,typ='hex').xf(aim(-SX if SX[0]>0 else SX),SPO+(-SX if SX[0]>0 else SX)*13)
    v=unit(np.cross(SX,SE));v=v if v[1]>0 else -v;f=lambda s,b:SPO+SE*s+v*b;p.add(spring(f(14,20),f(80,18),5.6,1.5,9,5,9),'kasten');p.add(tube([f(84,0),f(84,22)],3,8),'kasten');p.add(tube([w(100),w(104)+V3([16,-26,4]),w(150)+V3([18,-24,4])],4,8,fil=8),'kasten');return p
def staenderhalter():
    p=plz([(-52,262),(-66,226),(-78,200),(-104,204),(-112,236),(-110,262)],-126,9,'kasten',1.6,[],r=8);p.add(tube([(-60,-70,250),(-124,-70,246)],10,12),'kasten');p.add(tube([(-60,-100,258),(-124,-100,250)],9,12),'kasten');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(-134,-60,216),(8,18,15),4),(-144,-80,199),(-124,-40,233),3,tris=240),'plastik');p.add(sdf_geo(lambda x,y,z:s_cyl(x,y,z,(-134,-88,188),(-134,-70,176),14,3),(-150,-106,160),(-118,-54,206),3.4,tris=260),'kasten') if 0 else None;return p
# ================================================================ Bremsflüssigkeitsbehälter hinten
def behaelter_hinten():
    """schwarzer Rillendeckel, milchiger Becher, Schraube, Schlauch in der Schleife zum Zylinder"""
    o=V3([121,-323,0.]);p=P();g=rev(fillet([(0,541),(7,541),(8,540),(17,540),(18.4,543),(19,562),(19.6,563),(20.4,581)],.8,40),26).xf(None,o);g.V[:,2]+=np.where(g.V[:,2]<549,np.clip((g.V[:,1]-o[1])*.24,-4.2,4.2),0);p.add(g,'keramik')
    a=np.linspace(0,2*math.pi,61)[:-1];q=lambda z,r,d=0.:np.c_[(r+d*np.where(np.arange(60)%3==0,-.9,0))*np.cos(a),(r+d*np.where(np.arange(60)%3==0,-.9,0))*np.sin(a),np.full(60,float(z))]
    p.add(rev([(18.6,579),(22.6,579),(22.6,582.4),(22,583)],26).xf(None,o),'plastik');p.add(voll(loft([q(580,22),q(583,22),q(584,22,1),q(600,21.8,1),q(601.4,20.6)])).xf(None,o),'plastik')
    p.add(tube([(96,-352,622),(108,-350,600),(110,-346,566)],6,10,fil=10),'kasten');p.add(tube([(110,-347,566),(121,-347,566)],9,12),'kasten');p+=sbolt(121,-347,566,6,'inbus')
    p.add(tube(spline([o+[0,0,540],(121,-326,532),(121,-346,540),(124,-372,536),(133,-388,516),(138,-376,496),(139,-350,484),(140,-318,474)],22),5.8,9),'gummi');return p
# ================================================================ Bremsleitung und Züge vorn
def zuege():
    """Bremsleitung vom Hauptzylinder am rechten Stummel und Kupplungszug, beide lenken mit"""
    p=P((tube(spline([(120,420,915),(86,440,880),(40,456,820),(-10,456,760),(-44,440,722),(-58,418,694)],26),4.4,9),'gummi',None));p+=zug([(-150,412,905),(-110,440,880),(-66,440,830),(-46,410,790),(-40,372,764)],3.4,22,'gummi',False);return p
def leitung_hinten():return P()
RAHMEN=dict(rahmen=rahmen,nasenhalter=nasenhalter,raum=raum,motorblock=motorblock,kuehler=kuehler,schlaeuche=schlaeuche,kabel=kabel,umlenkung=umlenkung,rastenplatte=rastenplatte,staenderhalter=staenderhalter,behaelter_hinten=behaelter_hinten,beifahrer=lambda:beifahrer(1)+beifahrer(-1))
LENKER=dict(untere_bruecke=untere_bruecke,lenkrohr=lenkrohr,zuege=zuege)
GABEL=dict(bremsschlauch_v=bremsschlauch_v)
_t=tk(-672)[3]
MARKEN={'auslass':('frame',MA.AUSLASS,(0,.93,-.36)),'flansch':('frame',tuple(AB.p(KE-24)),tuple(AB.d(KE-24))),'fx_exhaust':('frame',tuple(tk(-672)[0]+_t*70),tuple(_t))}
def knoten(B):
    nd=B.node;nd('kruemmer__stock','frame',kruemmer);nd('auspuff__stock','frame',endtopf);nd('auspuff__ohne','frame',ohne_topf)
    for k,(e,o,d) in MARKEN.items():B.mk(k,e,o,d)
    B.mk('fx_exhaust__ohne','frame',AB.p(KE),AB.d(KE-3))
    z=aim(FBO-FBU,(0,1,0))[:,2];L=float(np.linalg.norm(FBO-FBU));RM=np.stack([V3([1,0,0]),np.cross(z,[1,0,0]),z],1);f=federbein() if B.an('daempfer') else dict(o=P(),u=P(),f=P(),zf=(-47.5,-L+57.5));q=lambda p:(lambda:p.xf(RM,FBO))
    nd('daempfer__stock','frame',q(f['o']),FBO,RM);nd('daempfer__stock__u','daempfer__stock',q(f['u']),FBU,RM);nd('daempfer__stock__f','daempfer__stock',q(f['f']),FBO+RM@V3([0,0,f['zf'][0]]),RM)
    for n,s in(('l',-1),('r',1)):nd('fussrasten__stock__'+n,'frame',lambda s=s:raste(s),(s*178,-289,351))
    nd('gepaeck__stock','frame',lambda:P(),(0,-690,965))                             # Serie ohne Gepäckträger
    nd('gear_lever','frame',schalthebel,GH);nd('brake_pedal','frame',bremspedal,BPO);nd('kickstand','frame',staender,SPO,SR)
