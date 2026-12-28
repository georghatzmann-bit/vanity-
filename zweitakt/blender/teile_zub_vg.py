#!/usr/bin/env python3
"""Zubehoer Schwalbe KR51/2, Star, Habicht, SR50 (Name vg). Vorbilder mit Adresse stehen bei jedem Teil.
Aufruf: python3 blender/teile_zubehoer.py --mehr=vg --nur=gep_koffer@vg --bike=star --bild=heck,hinten --out=/pfad_   (dann --schreiben und tools/import.sh)
Masse in mm, x rechts, y vorn, z oben. Alle Teile mit bau='vg': dieselbe id wird an S51 und Co. von anderen Dateien gebaut."""
from teile_zub_sim import *
from teile_zub_lib import TEILE
from shapely.geometry import Polygon as _PG
MATS.setdefault('display',((.02,.03,.04,1),0,.15));MATS.setdefault('zifferblatt',((.85,.85,.82,1),0,.5));MATS.setdefault('blitz',((.6,.03,.02,1),0,.2))   # Stoffe aus bike_anbau.gd
VO3=['schwalbe','star','habicht'];ALLE=VO3+['sr50'];SW=['#121214',.5,.32]
import moped_kit as _MK,functools as _FT
def vg(slot,id_,m=ALLE,zu='',**k):
    """zu: zweite Bauart derselben id fuer andere Mopeds (Aufruf --nur=<id>@vg<zu>)"""
    def d(f):
        @_FT.wraps(f)
        def g(B):_MK._drall[0]=11;return f(B)                                            # Schrauben immer gleich verdreht: Star und Habicht teilen sich dann eine Datei
        T_=TEILE;alt=T_.get(id_+'@vg');teil(slot,id_,m,bau='vg',**k)(g)
        if zu:
            T_[id_+'@vg'+zu]=T_.pop(id_+'@vg')
            if alt:T_[id_+'@vg']=alt
        return g
    return d
YZ_=YZ                                                                                  # Umriss (y,z), Dicke in x
FR=np.stack([(-1,0,0),(0,0,1),(0,1,0)],1).astype(float)                                 # Umriss (-x,z), Dicke nach vorn
E3=np.eye(3)
# ---------------------------------------------------------------- Kleinzeug
def fenster(o,d,r=6.,step=16):
    """gerundetes Loch im Abstand d vom Rand eines Umrisses"""
    q=_PG(V3(o,float)[:,:2]).buffer(-d-r,join_style=2).buffer(r,quad_segs=5)
    if q.is_empty:return []
    q=max(q.geoms,key=lambda a:a.area) if hasattr(q,'geoms') else q;return [ccw(V3(q.exterior.coords)[:-1])]
def schelle_(p,o,d,r,b=16.,m='stahl',ohr=None,s=2.4):
    """zweiteilige Rohrschelle um ein Rohr (Ort o, Richtung d, Rohrradius r); ohr = Richtung der Schraube"""
    M=aim(unit(V3(d,float)));p.add(rev([(r+.15,-b/2),(r+s,-b/2+.5),(r+s,b/2-.5),(r+.15,b/2),(r+.15,-b/2)],32).xf(M,V3(o,float)),m)
    if ohr is not None:
        e=unit(V3(ohr,float));d=unit(V3(d,float));e=unit(e-d*(e@d));w=np.cross(d,e);R=np.stack([e,d,np.cross(e,d)],1)
        p.add(ext(rrect(17,b-1,3),-3.4,3.4,.8,k=1).xf(R,V3(o,float)+e*(r+8.)),m)
        for g in(1,-1):p+=bolt(5,typ='inbus' if g>0 else 'mutter').xf(aim(w*g),V3(o,float)+e*(r+10.)+w*g*3.4)
def blech_x(p,o,x0,x1,m='schwarz',h=(),r=6.,bev=.7):
    """Blech aus einem Umriss (y,z) zwischen x0 und x1"""
    o=ccw(fillet(V3(o,float),r,16,True));p.add(ext(o,min(x0,x1),max(x0,x1),bev,h,k=1).xf(YZ),m)
def gurt(p,pts,b,t,up,m='schwarz'):p.add(band(pts,b,t,up,6),m)
def gleich_nach_aussen(g,c):
    n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);return g if (n*(g.V[g.T].mean(1)-V3(c,float))).sum()>0 else g.flip()
# ================================================================ Gepaeck
# r,h = zwei Punkte auf dem rechten Rohr des Serientraegers (Mitte), rr = Rohrradius, z,y = Grundplatte, bank = Hinterkante der Sitzbank
TRG=dict(schwalbe=dict(r=(62,-752,679),h=(62,-890,549),rr=7.2,z=806.,y=(-752,-975),bank=-729),
 star=dict(r=(56,-752,649),h=(56,-968,552),rr=7.4,z=757.,y=(-752,-985),bank=-723),
 habicht=dict(r=(56,-772,641),h=(56,-968,552),rr=7.4,z=757.,y=(-786,-1015),bank=-757),
 sr50=dict(r=(78,-809,705),h=(76,-811,790),rr=7.8,z=842.,y=(-752,-975),bank=-795))
def oben(B,o):B._kette('frame');B.N.append(Node(B.pre+'__oben','frame',V3(o,float)))   # Deckel: hierhin setzt bike_anbau.gd Antenne und Spoiler
def traeger(B,p):
    """Kofferadapter: gelaserte Grundplatte mit Langloechern, zwei Seitenbleche mit Fenster, je zwei Schellen um die Rohre des Serientraegers"""
    t=TRG[B.bike];y0,y1=t['y'];z=t['z'];L=y0-y1;a,b=V3(t['r'],float),V3(t['h'],float);X=a[0]+t['rr']+3.4;W=2*X+34
    p.add(ext(rrect(W,L,16),-2,2,.8,[rr(12,L-74,6,(x,0)) for x in(-56,-28,0,28,56)]+[circle(3.4,10,(x,y)) for x in(-W/2+9,W/2-9) for y in(-L/2+16,L/2-16)],k=1).xf(t=(0,(y0+y1)/2,z)),'schwarz')
    d=unit(b-a);n=np.cross(d,(1.,0,0));n=n if (n[2]<0 or B.bike=='sr50' and n[1]>0) else -n;q=lambda v:(v[1],v[2])
    if B.bike=='sr50':o=[(-800,692),(-794,z-2),(y1+12,z-2),(y1+12,z-20),(-826,692)]
    else:o=[q(a-d*16+n*11),q(a-d*16-n*4),(y0-10,z-2),(y1+12,z-2),(y1+12,z-20),q(b+d*16-n*10),q(b+d*16+n*11)]
    for g in(1,-1):
        blech_x(p,o,g*X,g*(X+3.2),'schwarz',fenster(o,17,8))
        p.add(ext(rrect(16,L-40,4),-1.6,1.6,.6,k=1).xf(t=(g*(X+9),(y0+y1)/2,z-3.4)),'schwarz')                         # umgekanteter Rand unter der Platte
        for y in((y0+y1)/2-L*.32,(y0+y1)/2+L*.32):p+=bolt(6).xf(aim((0,0,-1)),(g*(X+10),y,z-5.))
        for c in(a,b):
            c=c*V3([g,1,1]);schelle_(p,c,d*V3([g,1,1]),t['rr'],15.,'stahl');p+=bolt(6).xf(aim((g,0,0)),c+V3([g*(t['rr']+6.6),0,0]))
    return V3([0,y0,z+2])
def koffer(p,o,w=392.,d=322.,h=292.):
    """rundes Topcase, 30 Liter: Schale, Deckel mit Wulst, rotes Reflektorband, Schloss mit rotem Druckknopf, Griffmulde"""
    U=ccw(fillet([(-w/2,0),(w/2,0),(w*.485,-d*.60),(w*.27,-d),(-w*.27,-d),(-w*.485,-d*.60)],[42,42,120,92,92,120],10,True));c=V3([0,-d*.47]);ring=lambda k,z:np.c_[(U-c)*k+c,np.full(len(U),z)]+o
    p.add(mantel(ring,[(.02,0),(.80,.0),(.835,3),(.855,12),(.93,66),(.965,112),(.968,116)]),'plastik')
    p.add(mantel(ring,[(.966,115),(.990,117),(1.,121),(1.,133),(.992,136),(.972,137.5)]),'schwarz')
    D=[(.972,136.5),(.978,140),(.975,158),(.955,198),(.905,238),(.82,264),(.68,281),(.48,h-4),(.24,h-.6),(.02,h)];p.add(mantel(ring,D),'plastik')
    k=lambda z:np.interp(z,[a[1] for a in D],[a[0] for a in D])
    m=(U[:,1]<-d*.50);i=np.where(m)[0];i=i[np.argsort(U[i,0])];V=(U[i]-c);n=len(i);e=np.minimum(np.arange(n),np.arange(n)[::-1]);hh=np.clip(e/3.,0,1)
    R=[]
    for s,off in((0,-.004),(.03,.006),(.33,.0075),(.66,.0075),(.97,.006),(1,-.004)):
        zz=150+s*62*(.45+.55*hh);kk=k(zz)+np.where(e==0,-.004,off);R.append(np.c_[V*kk[:,None]+c,zz]+o)
    p.add(gleich_nach_aussen(grid(np.stack(R)),o+V3([0,-d*.4,150])),'rot')
    y=-d*.985
    p.add(ext(rrect(66,44,9),-10,5,3,k=3).xf(XZ,o+V3([0,y,112])),'schwarz');p.add(ext(rrect(30,14,5),4,9,2,k=2).xf(XZ,o+V3([0,y,121])),'rot');p.add(rev([(0,0),(8,0),(8.4,.8),(8.4,3),(7.4,4),(0,4)],26).xf(aim((0,-1,0)),o+V3([0,y-5,101])),'chrom');p.add(ext(rrect(1.6,8,.6),3.8,4.3,.1,k=1).xf(XZ,o+V3([0,y-5,101])),'schwarz')
    for g in(1,-1):p.add(ext(rrect(30,20,5),-4,2.6,1.4,k=2).xf(FR,o+V3([g*96,.6,126])),'schwarz')                     # Scharniere vorn
@vg('gepaeck','gep_koffer',mit=['gepaeck__stock'],farbe=['#b00f0c',0.,.14])
def _(B):
    """Topcase 30 Liter auf Adapter. AKF Topcase-Koffer E30N tour (akf-shop.de 10038850)"""
    p=P();o=traeger(B,p);koffer(p,o+V3([0,6,0]));B.an('frame',p);oben(B,o+V3([0,-150,292.]))
@vg('gepaeck','gep_box',mit=['gepaeck__stock'],farbe=['#c9501a',0.,.82])
def _(B):
    """Thermobox eines Lieferdienstes, 40 x 38 x 38: Gewebe mit Wulstnaht, farbiger Deckel mit umlaufendem Reissverschluss, zwei Leuchtstreifen, Gurte um den Traeger"""
    p=P();o=traeger(B,p)+V3([0,10,0]);w,d,h=402.,372.,384.;U=ccw(rrect(w,d,34))+V3([0,-d/2]);c=V3([0,-d/2]);bauch=lambda z:.984+.020*math.sin(min(max(z/300.,0),1)*math.pi)
    ring=lambda k,z:np.c_[(U-c)*k+c,np.full(len(U),z)]+o
    p.add(mantel(ring,[(.02,0),(.955,0),(.975,3)]+[(bauch(z),z) for z in(10,40,80,120,160,200,240,280,306)]),'plastik');p.add(mantel(ring,[(.984,305),(1.012,306),(1.014,318),(1.012,366),(1.,378),(.968,h-1),(.90,h+1.5),(.5,h+3),(.02,h+3)]),'rot')
    for z,r_,m,k in((8,3.,'schwarz',.982),(305,3.2,'schwarz',1.0),(374,3.,'schwarz',1.0)):q=ring(k,z);p.add(tube(np.r_[q,q[:1]],r_,7),m)
    q=ring(1.0145,312);p.add(sweep(np.r_[q,q[:1]],rrect(2.4,6,.8)) if False else tube(np.r_[q,q[:1]],1.8,6),'stahl')
    for z in(120,226):
        A_=np.stack([ring(bauch(z)+f,z+s) for f,s in((-.002,-14),(.0035,-13),(.0035,13),(-.002,14))]);g=grid(A_,False,True);p.add(gleich_nach_aussen(g,o+V3([0,-d/2,z])),'alu')
    for x in(-112,112):
        y0,y1=o[1],o[1]-d;zz=o[2];pts=[(x,y0+1.5,zz-9),(x,y0+4.5,zz+150),(x,y0+4.5,zz+300),(x,y0+7,zz+340),(x,y0+2,zz+h+4.5),(x,y1-2,zz+h+4.5),(x,y1-7,zz+340),(x,y1-4.5,zz+300),(x,y1-4.5,zz+150),(x,y1-1.5,zz-9),(x,y0+1.5,zz-9)];gurt(p,pts,30,2.2,(1,0,0),'schwarz')
        p.add(ext(rrect(40,30,5),0,8,2,k=2).xf(XZ,(x,y1-7,zz+262)),'schwarz');p.add(ext(rrect(20,18,3),7,10,1.2,k=2).xf(XZ,(x,y1-7,zz+262)),'plastik')
    for g in(1,-1):gurt(p,[(o[0]+g*(w/2+1),o[1]-d/2+70,o[2]+246),(g*(w/2+14),o[1]-d/2+48,o[2]+258),(g*(w/2+16),o[1]-d/2,o[2]+262),(g*(w/2+14),o[1]-d/2-48,o[2]+258),(g*(w/2+1),o[1]-d/2-70,o[2]+246)],26,3.,(0,0,1),'schwarz')
    B.an('frame',p);oben(B,o+V3([0,-d/2+4,h+3.]))
@vg('gepaeck','gep_sissy',mit=['gepaeck__stock'])
def _(B):
    """Sissybar: Chrombuegel 14 mm mit Querstrebe, Polster aus drei Wuelsten, Streben und Schellen am Serientraeger"""
    t=TRG[B.bike];a,b=V3(t['r'],float),V3(t['h'],float);p=P();sr=B.bike=='sr50';X=78. if sr else 84.;y=t['bank']-(38 if sr else 26);zt={'schwalbe':1150.,'star':1100.,'habicht':1110.,'sr50':1130.}[B.bike];z0=692. if sr else a[2]
    y0=y if sr else a[1];pts=[(X,y0,z0),(X,y,z0+70),(X,y-6,zt-190),(X-10,y-24,zt-40),(X-34,y-28,zt),(-X+34,y-28,zt),(-X+10,y-24,zt-40),(-X,y-6,zt-190),(-X,y,z0+70),(-X,y0,z0)];p.add(tube(pts,7.,18,fil=34),'chrom')
    for g in(1,-1):
        if sr:
            for z in(712.,782.):c=V3([g*(78 if z<750 else 76),-810,z]);schelle_(p,c,(0,0,1),t['rr'],14.,'chrom');schelle_(p,(g*X,y,z),(0,0,1),7.,14.,'chrom');p.add(ext(rrect(7,abs(y+810)-10,2),-6,6,1,k=1).xf(t=(g*77,(y-810)/2,z)),'chrom');p+=bolt(6).xf(aim((g,0,0)),(g*(X+9.),y,z))
        else:
            c=b*V3([g,1,1]);e=V3([g*X,y-5,zt-250]);p.add(tube([(g*X,b[1],b[2]),(g*X,b[1]+(e[1]-b[1])*.10,b[2]+34),e],5.,14,fil=20),'chrom');schelle_(p,e,(0,0,1),7.,15.,'chrom')
            for q in(a,b):q=q*V3([g,1,1]);schelle_(p,q,(b-a),t['rr'],15.,'chrom');u=V3([g,0,0]);p.add(tube([q+u*(t['rr']+1),V3([g*(X+7),q[1],q[2]])],8.5,18),'chrom');p+=bolt(8).xf(aim(u),V3([g*(X+7),q[1],q[2]]))
    zp=zt-150;yp=y-9;p.add(tube([(-X+1,y-5,zt-214),(X-1,y-5,zt-214)],5.,14),'chrom')
    H=68.;R_=rotm((1,0,0),4)@FR
    p.add(ext(rrect(X*2-22,3*H+4,24),-6,2,1.4,k=1).xf(R_,(0,yp+11,zp)),'plastik')
    for i in(-1,0,1):p.add(ext(rrect(X*2-16,H-1.5,24),0,40,13,k=5).xf(R_,V3([0,yp+13,zp])+R_@V3([0,i*H,0])),'sitz')
    for g in(1,-1):
        for z in(-70,70):p+=bolt(6,typ='mutter').xf(aim((0,-1,0)),V3([g*(X-28),yp+4,zp+z]))
    B.an('frame',p)
@vg('spoiler','spo_klein',ohne=('gepaeck',),mit=['gepaeck__stock'])
def _(B):
    """kleine Heckflosse: gewoelbtes Profil in Wagenfarbe, zwei Endscheiben, gefraeste Stuetzen mit Schellen am Traeger"""
    t=TRG[B.bike];b=V3(t['h'],float);sr=B.bike=='sr50';o=V3([0,-878,872]) if sr else b*V3([0,1,1])+V3([0,-86,118.]);p=P();L=292.
    s=np.linspace(0,1,15);c=92.;ob=lambda u:15*np.sqrt(np.clip(u,0,1))*(1-u)**.9*1.55;pr=np.r_[np.c_[-s*c,ob(s)+7*s**2*1.6],np.c_[-s[::-1]*c,-ob(s[::-1])*.28+7*s[::-1]**2*1.6-1.1]];pr=ccw(pr[np.r_[True,np.abs(np.diff(pr,axis=0)).sum(1)>.2]])
    p.add(ext(pr,-L/2,L/2,.5,k=1).xf(YZ,o+V3([0,46,0])),'lack')
    e=[(54,-9),(58,6),(40,21),(-20,30),(-52,32),(-54,10),(-40,-10)]
    for g in(1,-1):blech_x(p,[(o[1]+a,o[2]+z) for a,z in e],g*(L/2),g*(L/2+3),'schwarz',(),7.)
    for g in(1,-1):
        c_=(V3([76,-811,790]) if sr else b)*V3([g,1,1]);X=c_[0]+g*(t['rr']+3.);u=[(c_[1]+11,c_[2]-11),(c_[1]+10,c_[2]+12),(o[1]+34,o[2]+7),(o[1]-16,o[2]+4),(c_[1]-12,c_[2]-2)] if not sr else [(-801,776),(-801,806),(o[1]+38,o[2]+7),(o[1]-14,o[2]+4),(-824,776)]
        blech_x(p,u,X,X+g*4,'gefraest',(),5.);schelle_(p,c_,V3(t['h'],float)*V3([g,1,1])-V3(t['r'],float)*V3([g,1,1]),t['rr'],14.,'stahl');p+=bolt(6,typ='inbus').xf(aim((g,0,0)),c_+V3([g*(t['rr']+7),0,0]))
        for q in(20,-2):p+=bolt(4,typ='inbus').xf(aim((g,0,0)),(X+g*4,o[1]+q,o[2]+2.))
    B.an('frame',p)
# ================================================================ Schildhalter
# je Moped: Mitte des Schilds, Neigung (Grad, oben nach vorn)
KO=dict(schwalbe=dict(stock=((0,-941,338),14),klein=((0,-945,322),14),kurz=((0,-990,335),28),heck=((0,-1052,328),38),seite=((-196,-750,292),6)),
 star=dict(stock=((0,-950,358),4),klein=((0,-952,316),3),kurz=((0,-1003,352),26),heck=((0,-1042,354),38),seite=((-160,-742,448),6)),
 sr50=dict(stock=((0,-842.5,522),12),kurz=((0,-882,512),18),heck=((0,-955,509),36),seite=((-168,-772,272),6)))
KO['habicht']=KO['star']      # seite: ueber den Auspuffen, sie sitzen hier links und reichen bis 305 mm hoch (grosses Schild 200 mm)
def heckblech(B):
    if not hasattr(B,'_D'):B._D=dreiecke(B,['frame'])
    return B._D
def haut_y(B,x,z,sonst=-900.):
    t=strahl(heckblech(B),(x,-1400,z),(0,1,0));return float(t[1]) if t is not None else sonst
def sockel(B,p,M,o,w=62.,h=54.,m='schwarz',tief=3.):
    """Gummiklotz, der vorn genau der Rundung des Kotfluegels folgt"""
    U=ccw(rrect(w,h,9));K=lambda k,vorn:[(a:=o+M@V3([x*k,tief,z*k]),V3([a[0],haut_y(B,a[0],a[2])+.4,a[2]]) if vorn else a)[1] for x,z in U]
    R=[K(.02,0),K(1.,0),K(1.,1),K(.66,1),K(.33,1),K(.02,1)];g=grid(np.stack([V3(r) for r in R]),False,True);p.add(gleich_nach_aussen(g,o+M@V3([0,tief+8,0])),m)
def streifen(p,pts,w=34.,t=2.5,r=8.,m='schwarz',l=()):p.add(band(pts,w,t,(1,0,0),r),m)
def schild_fest(p,M,o,z=(-30,30),x=0.):
    for a in z:p+=bolt(5,typ='mutter').xf(aim(M[:,1]),o+M@V3([x,6.,a]))
BL=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)
@vg('kennzeichen','ken_stock',VO3,zu='v')
def _(B):
    """Serienhalter Vogel: gepresstes T-Blech mit umgelegter Rinne auf zwei Hutwinkeln, je zwei Schrauben im Heckblech, knapp unter dem Ruecklicht. Wie AKF Halter fuer Kennzeichen (akf-shop.de 10030877)"""
    o,w=KO[B.bike]['stock'];M=schild_marken(B,o,w,tiefer=35.);o=V3(o,float);q=lambda x,y,z:o+M@V3([x,y,z]);p=P()
    t=fillet([(-59,-68),(59,-68),(59,-42),(28,-42),(28,58),(-28,58),(-28,-42),(-59,-42)],[2,2,4,8,8,8,8,4],18,True);p.add(ext(ccw(t),0,1.8,.5,[circle(2.8,12,(x,46)) for x in(-20,20)],k=1).xf(BL).xf(M,o+M@V3([0,3.4,0])),'schwarz')
    for x in(-20,20):p+=bolt(5,typ='mutter',washer=False).xf(aim(M[:,1]),q(x,3.4,46))
    for z in(34.,-34.):                                                                     # Hutwinkel: Fuss auf dem Blech, Steg am T-Blech
        a=[]
        for x in(-66,-46):y=haut_y(B,x,q(x,0,z)[2]);a.append(V3([x,y-1.7,q(x,0,z)[2]]))
        m=[V3([-c[0],c[1],c[2]]) for c in a[::-1]];p.add(band(a+[q(-34,4.9,z),q(34,4.9,z)]+m,19,2.4,M[:,2],4),'schwarz')
        for g in(-1,1):
            c=(a[0]*.62+a[1]*.38)*V3([1 if g<0 else -1,1,1]);n=unit(np.cross(a[1]-a[0],M[:,2]))*V3([1 if g<0 else -1,1,1]);n=n if n[1]<0 else -n;p+=bolt(6).xf(aim(n),c+n*1.2)
    B.an('frame',p);r=P((band([q(0,2.4,-60),q(0,2.4,-68.4),q(0,-2.,-68.4),q(0,-2.,-61.5)],118,1.5,(1,0,0),2.),'schwarz',None));B.an('frame',r,'__nurklein')
    r=P((ext(rrect(56,96,7),0,1.8,.5,k=1).xf(BL).xf(M,q(0,5.4,-86)),'schwarz',None))
    for x in(-18,18):r+=bolt(5,typ='mutter').xf(aim(M[:,1]),q(x,5.4,-52))
    B.an('frame',r,'__nurgross')
@vg('kennzeichen','ken_stock',['sr50'])
def _(B):
    """Serienhalter SR50: gekantetes Blech hinter dem Ruecklicht verschraubt, oben breit mit Schlitz, unten schmal. AKF 10000986 (akf-shop.de), Simson-Nummer 503121"""
    o,w=KO['sr50']['stock'];M=schild_marken(B,o,w,tiefer=35.);o=V3(o,float);q=lambda x,y,z:o+M@V3([x,y,z]);p=P();y0=-819.6
    f=fillet([(-22,-13),(22,-13),(35,4),(35,32),(12,32),(12,16),(-12,16),(-12,32),(-35,32),(-35,4)],[4,4,8,4,2,8,8,2,4,8],18,True);p.add(ext(ccw(f),0,2.2,.5,k=1).xf(BL,(0,y0,594)),'schwarz')
    streifen(p,[(0,y0-1.1,600),(0,y0-1.1,586),q(0,5.2,50),q(0,5.2,20),q(0,3.6,8),q(0,3.6,-62)],44,2.2,6.)
    for x in(-24,24):p+=bolt(6).xf(aim((0,1,0)),(x,y0,615))
    for z in(38,28):senk_=rev([(4.4,0),(3.9,.35),(0,.4)],18).xf(aim(-M[:,1]),q(0,4.,z));p.add(senk_,'schraube')
    p.add(ext(rrect(100,26,5),0,1.8,.5,k=1).xf(BL).xf(M,q(0,2.9,-52)),'schwarz');B.an('frame',p)
    r=P((ext(rrect(44,92,6),0,2.,.5,k=1).xf(BL).xf(M,q(0,6.7,-90)),'schwarz',None))
    for x in(-13,13):r+=bolt(5,typ='mutter').xf(aim(M[:,1]),q(x,6.7,-54))
    B.an('frame',r,'__nurgross')
@vg('kennzeichen','ken_klein',VO3)
def _(B):
    """Gummisockel auf dem Kotfluegel mit schmaler Traegerplatte. AKF Kennzeichenunterlage, Sockel fuer KR51 (akf-shop.de 10070222)"""
    o,w=KO[B.bike]['klein'];M=schild_marken(B,o,w,tiefer=35.);o=V3(o,float);p=schildtraeger(100,124,m='schwarz').xf(M,o+M@V3([0,3.2,0]));sockel(B,p,M,o+M@V3([0,0,8]));B.an('frame',p)
@vg('kennzeichen','ken_carbon',VO3)
def _(B):
    """Unterlage aus Sichtcarbon mit gebrochener Kante, vier Schrauben, Sockel. AKF Kennzeichenhalterung Echt-Carbon (akf-shop.de 10073573)"""
    o,w=KO[B.bike]['klein'];M=schild_marken(B,o,w,tiefer=35.);o=V3(o,float);p=P((ext(rrect(121,150,10),0,2.6,.8,[circle(2.6,10,(x,z)) for x in(-42,42) for z in(-66,66)],k=2).xf(XZ).xf(M,o+M@V3([0,5.6,-2])),'carbon',None))
    for x in(-42,42):
        for z in(-66,66):
            if abs(z)>66 or z<0:p+=bolt(4,typ='inbus').xf(aim(-M[:,1]),o+M@V3([x,2.8,z-2]))
    sockel(B,p,M,o+M@V3([0,0,8]),66,58);B.an('frame',p)
@vg('kennzeichen','ken_kurz')
def _(B):
    """kurzer Edelstahlhalter, schwarz beschichtet, zweimal gekantet, direkt unter dem Ruecklicht. AKF Kennzeichenhalter schwarz (akf-shop.de 10072971)"""
    o,w=KO[B.bike]['kurz'];M=schild_marken(B,o,w,tiefer=35.);o=V3(o,float);p=schildtraeger(104,126).xf(M,o+M@V3([0,3.2,0]))
    if B.bike=='sr50':
        streifen(p,[(0,-812,652),(0,-812,600),o+M@V3([0,5.2,58]),o+M@V3([0,5.2,-34])],44)
        for x in(-13,13):p+=bolt(6).xf(aim((0,-1,0)),(x,-813.4,632))
    else:
        z=392. if B.bike=='schwalbe' else 424.;a,b=[V3([0,haut_y(B,0,q)-2.2,q]) for q in(z,z-44)];streifen(p,[a,b,o+M@V3([0,5.2,22]),o+M@V3([0,5.2,-40])],38,r=7)
        n=unit(np.cross((1.,0,0),a-b));n=n if n[1]<0 else -n
        for x in(-11,11):p+=bolt(6).xf(aim(n),a*.55+b*.45+V3([x,0,0])+n*1.4)
    schild_fest(p,M,o,(-28,8));B.an('frame',p)
@vg('kennzeichen','ken_heck')
def _(B):
    """weit nach hinten gestellter, steiler Halter unter dem Ruecklicht: ein gekantetes Band laeuft unter der Lampe durch, LED-Leuchte ueber dem Schild. Grosses und kleines Schild haben dieselbe Oberkante, das Ruecklicht bleibt darueber frei"""
    o,w=KO[B.bike]['heck'];M=schild_marken(B,o,w,tiefer=35.);o=V3(o,float);p=schildtraeger(104,126).xf(M,o+M@V3([0,3.2,0]));e=[o+M@V3([0,5.2,56]),o+M@V3([0,5.2,-44])]
    if B.bike=='sr50':
        streifen(p,[(0,-812,652),(0,-812,574)]+e,44,3.,12.)
        for x in(-13,13):p+=bolt(6).xf(aim((0,-1,0)),(x,-813.6,632))
    else:
        z=346. if B.bike=='schwalbe' else 372.;a,b=[V3([0,haut_y(B,0,q)-2.4,q]) for q in(z,z+48)];streifen(p,[a,b]+e,38,3.,9.)
        n=unit(np.cross((1.,0,0),a-b));n=n if n[1]<0 else -n
        for t in(.2,.62):p+=bolt(6).xf(aim(n),a*(1-t)+b*t+n*1.6)
    kennleuchte(p,M,o+M@V3([0,-12,74]),56.);p.add(band([o+M@V3([0,5,40]),o+M@V3([0,5,66]),o+M@V3([0,-8,75])],20,2.4,(1,0,0),5),'schwarz')
    schild_fest(p,M,o,(-36,30));B.an('frame',p)
@vg('kennzeichen','ken_seite')
def _(B):
    """seitlicher Halter an der Hinterachse: gelaserter Arm, rechtwinklig gekantete Platte mit Aussparungen, Distanzhuelse. AKF Kennzeichenhalter seitlich schwarz (akf-shop.de 10075727)"""
    o,w=KO[B.bike]['seite'];M=schild_marken(B,o,w,'swingarm',35.,-18. if B.bike=='schwalbe' else 0.);o=V3(o,float);a=B.ort('wheel_r');X=o[0]+54.;p=P()
    T=[ccw(fillet([(-33,34),(-8,34),(-15,8),(-33,20)],4,20,True)),ccw(fillet([(33,34),(8,34),(15,8),(33,20)],4,20,True)),ccw(fillet([(-33,-34),(-8,-34),(-15,-8),(-33,-20)],4,20,True)),ccw(fillet([(33,-34),(8,-34),(15,-8),(33,-20)],4,20,True)),circle(5,14)]
    p.add(ext(rrect(105,126,10),0,3.,.8,T,k=1).xf(XZ).xf(M,o+M@V3([0,6,0])),'schwarz')
    q=lambda x,z:(o+M@V3([x,4.5,z]))[1:];h=[q(0,-46),q(0,46)];d=unit(V3([0,o[1]-a[1],o[2]-a[2]]));n=V3([0,-d[2],d[1]]);n=n if n[2]>0 else -n
    U=[tuple((a+n*17-d*4)[1:]),tuple((a+d*(-15))[1:]),tuple((a-n*17-d*4)[1:]),tuple((a-n*20+d*46)[1:]),(h[0][0],h[0][1]),(h[1][0],h[1][1]),tuple((a+n*20+d*46)[1:])]
    F=[circle(8.4,20,tuple(a[1:])),ccw(fillet([tuple((a+d*48+n*11)[1:]),tuple((a+d*48-n*11)[1:]),(h[0][0]+24,h[0][1]+20),(h[1][0]+24,h[1][1]-16)],5,20,True))]
    blech_x(p,U,X,X+3.,'schwarz',F,[6,13,13,16,3,3,16]);L=-98. if B.bike!='sr50' else -92.
    p.add(rev([(6.1,0),(11.5,0),(12,.5),(12,abs(X+3-L)-.5),(11.5,abs(X+3-L)),(6.1,abs(X+3-L))],30).xf(aim((-1,0,0)),(L,a[1],a[2])),'stahl') if X+3<L-2 else None
    p+=bolt(12).xf(aim((-1,0,0)),(X,a[1],a[2]));p.add(tube([(X-2,a[1],a[2]),(X-16,a[1],a[2])],5.8,16),'schraube')
    kennleuchte(p,M,o+M@V3([0,-12,74]),56);p.add(band([o+M@V3([0,7,58]),o+M@V3([0,7,68]),o+M@V3([0,-8,75])],20,2,(1,0,0),4),'schwarz');B.an('swingarm',p)
# ================================================================ Ruecklicht
@vg('ruecklicht','rue_led')
def _(B):
    """flaches LED-Licht auf der Serienaufnahme: schwarze Scheibe, schmaler Leuchtstreifen aus Einzelpunkten hinter klarer Abdeckung"""
    n=B.M['ruecklicht__stock'];g=[d for d in n.surf if d['mat']=='licht_hinten'][0];V=g['V'];y0=V[:,1].max();c=(V.min(0)+V.max(0))/2;f=.42
    p=kopie(B,'ruecklicht__stock',{'licht_hinten':None,'schraube':None});p+=kopie(B,'ruecklicht__stock',{'licht_hinten':'schwarz'},nur=('licht_hinten',),xf=lambda W:np.c_[W[:,0],y0+(W[:,1]-y0)*f,W[:,2]])
    y=y0+(V[:,1].min()-y0)*f;b=(np.ptp(V[:,0])-24.);o=V3([0,y-.2,c[2]])
    p.add(ext(rrect(b+6,20,8),-1,1.4,.7,k=2).xf(XZ,o),'plastik');p.add(ext(rrect(b,14,6.6),1.0,2.6,.6,k=2).xf(XZ,o),'licht_hinten')
    k=int(b/9.5)
    for i in range(k):p.add(rev([(0,3.5),(2.2,3.1),(2.9,2.5)][::-1],12).xf(aim((0,-1,0)),o+V3([(i-(k-1)/2)*9.2,0,0])),'licht_hinten')
    for x in(-1,1):p+=bolt(4,typ='slot',washer=False).xf(aim((0,-1,0)),o+V3([x*(b/2-6),.4 if B.bike!='schwalbe' else .4,-22]))
    B.an('frame',p)
def licht_sr(B,s,ort,rahmen=True):
    """das eckige Licht vom SR50 (dort Serie), versetzt und skaliert; dazu Chromrahmen um das Glas"""
    N=moped('sr50')['ruecklicht__stock'];V=np.concatenate([d['V'] for d in N.surf]);c=V3([0,V[:,1].max(),(V[:,2].min()+V[:,2].max())/2]);s=V3(s,float);ort=V3(ort,float);p=P()
    for d in N.surf:p.add(Geo((d['V']-c)*s+ort,d['T'],None,d['N'][d['T']]),d['mat'])
    if rahmen:
        L=[d['V'] for d in N.surf if d['mat']=='licht_hinten'][0];y=(L[:,1].max()-c[1])*s[1]+ort[1];w=(np.ptp(L[:,0])*s[0]+3.6,np.ptp(L[:,2])*s[2]+3.6);z=((L[:,2].min()+L[:,2].max())/2-c[2])*s[2]+ort[2];q=rrect(w[0],w[1],9*s[0]);q=np.c_[q[:,0],np.full(len(q),y-1.5),q[:,1]+z];p.add(tube(np.r_[q,q[:1]],2.1,8),'chrom')
    return p
@vg('ruecklicht','rue_eckig')
def _(B):
    """grosses eckiges Ruecklicht der 80er mit Chromrahmen"""
    if B.bike=='schwalbe':p=kopie(B,'ruecklicht__stock',{'licht_hinten':None,'schraube':None})+licht_sr(B,(1.,1.,.98),(0,-937.,470))
    elif B.bike=='sr50':p=licht_sr(B,(1.12,1.,1.12),(0,-819.4,661))
    else:p=licht_sr(B,(.98,.92,.89),(0,-930.4,487))
    B.an('frame',p)
# ================================================================ Tacho
def uhr_lage(B):
    d=[d for d in B.M['tacho__stock'].surf if d['mat']=='tacho'][0];u=np.unique(d['T']);V=d['V'][u];c=V.mean(0);n=unit(d['N'][u].mean(0));return c,n,float(np.linalg.norm(V-c,axis=1).max()),aim(n,(0,1,0))
@vg('tacho','tac_digital',aus=['speedo_nadel'])
def _(B):
    """runder Digitaltacho 60 mm im Loch des Serientachos: schwarzer Ring, Fenster fuer die Anzeige, zwei Taster. KOSO D60 (akf-shop.de 10079348)"""
    c,n,r,R=uhr_lage(B);p=kopie(B,'tacho__stock',{'tacho':None,'chrom':'plastik'});b,h=r*1.56,r*.86
    q=P((ext(circle(r-.2,56),-.6,.5,.2,[ccw(rrect(b,h,3))],k=1),'schwarz',None),(cap(circle(r-.4,56),-1.4,True),'plastik',None))
    g=cap(ccw(rrect(b+1,h+1,3)),-.2);w=g.V[g.T];g.UV=np.stack([w[:,:,0]/(b+1)+.5,.5-w[:,:,1]/(h+1)*.80],2);q.add(g,'display')
    for x in(-1,1):q.add(rev([(0,1.8),(2.6,1.6),(3.1,.4)][::-1],18).xf(t=(x*r*.34,-r*.70,0)),'gummi')
    q.add(ext(rrect(r*.7,1.6,.7),.4,.8,.1,k=1).xf(t=(0,r*.62,0)),'rot');p+=q.xf(R,c);B.an(B.M['tacho__stock'].parent,p)
@vg('tacho','tac_drehzahl',aus=['speedo_nadel'])
def _(B):
    """60-mm-Drehzahlmesser im Loch des Serientachos, Tempo digital im Zifferblatt, Schaltblitz am Rand. KOSO D60 TNT Drehzahlmesser (akf-shop.de 10079351)"""
    c,n,r,R=uhr_lage(B);p=kopie(B,'tacho__stock',{'tacho':None});g=cap(circle(r-.2,56),0.);w=g.V[g.T];g.UV=np.stack([w[:,:,0]/(2*r)+.5,.5-w[:,:,1]/(2*r)],2);q=P((g,'zifferblatt',None))
    b,h=r*.62,r*.34;q.add(ext(rrect(b+2,h+2,2),0,.5,.2,k=1).xf(t=(0,-r*.52,0)),'plastik');g=cap(ccw(rrect(b,h,1.4)),.56).xf(t=(0,-r*.52,0));w=g.V[g.T]-V3([0,-r*.52,0]);g.UV=np.stack([w[:,:,0]/b+.5,.5-w[:,:,1]/h*.8],2);q.add(g,'display')
    a=rad(52);z=V3([math.cos(a)*(r+13),math.sin(a)*(r+13),1.]);q+=P((rev([(8.4,-14),(8.4,4),(6.8,6.6)],24),'plastik',None),(rev([(7.,5.6),(6.4,8.8),(4,11),(0,11.8)],22),'blitz',None)).xf(t=z);q.add(ext(rrect(17,11,3),-3.,-.4,.6,k=1).xf(rotm((0,0,1),52)).xf(t=V3([math.cos(a),math.sin(a),0])*(r+5.5)+V3([0,0,1.])),'plastik')
    p+=q.xf(R,c);e=B.M['tacho__stock'].parent;B.an(e,p);k=r/26.;z=P();z.add(ext(ccw(V3([(-1.3,-7),(1.3,-7),(.4,20*k),(-.4,20*k)])),.9,1.6,.2),'zeiger');z.add(lathe([(0,.6),(3.4,.6),(3.4,2.1),(2.6,2.6),(0,2.6)],20,.4),'plastik');B.an(e,z.xf(R,c),'__nadel_n',o=c,R=R)
# ================================================================ Bremsen
import teile_zub_rad as RAD
from shapely.ops import unary_union as _UU
from shapely.geometry import Point as _PT,LineString as _LS
AX=RAD.AX                                                                               # lokal (y, z, x): Winkel zaehlen von vorn (+y) nach oben (+z)
def _rand(g):return ccw(V3(g.exterior.coords)[:-1])
def _huelle(*q):return _UU([_PT(*a[:2]).buffer(a[2],quad_segs=12) for a in q]).convex_hull
def bremsnabe(p,B,vorn=True,farbe='gefraest',s=1,sitz=44.):
    """Alunabe fuer die Scheibe: Flansche genau da, wo die Speichen der Serie enden (SR50: Anlage der Scheibenfelge). s = Seite der Scheibe"""
    p2=P();F=[pol_(54.,360/7*i) for i in range(7)]
    if B.bike=='sr50':
        p2.add(ext(circle(91,72),-5.5,5.5,1.2,[circle(12.5,20,pol_(57.,72*i+36)) for i in range(5)],k=2),farbe);p2.add(rev([(15,-37),(27,-37),(28.5,-35.5),(28.5,-24),(33,-8),(33,8),(30,20),(33,34),(47,37),(47,sitz)][::1]+[(15,sitz)],48),farbe)
    else:
        for a,b in((-32.4,-27.6),(26.6,31.4)):p2.add(ext(circle(79.5,60),a,b,.9,[circle(13.,16,c) for c in F],k=1),farbe)
        p2.add(rev([(15,-37),(27,-37),(28.5,-35.5),(29.5,-30),(31.5,-26),(27,-19),(26,0),(27,19),(32,25.5),(33,32),(47,36),(47,sitz),(15,sitz)],48),farbe)
    for z in(-37.3,):p2.add(rev([(6.4,z),(14,z),(15,z+1),(15,z+3),(6.4,z+3)],30),'schwarz')
    if s<0:p2=p2.xf(np.diag([1.,-1.,-1.]))                                               # Scheibe links (Hinterrad)
    p.it+=p2.xf(AX).it
def pol_(r,w):return (r*math.cos(rad(w)),r*math.sin(rad(w)))
def halter(p,o,xs,R,win,sp,ziel,s=1,m='gefraest',dick=4.6):
    """Bremssattelhalter: gefraeste Platte um die Achse, zwei Augen am Sattel, ein Arm zur Schwinge oder Gabel. Umriss in (y,z) um die Achse"""
    A=(0,0,21.);q=[(*pol_(R-6,win+w),10.) for w in(-sp,sp)];t=(ziel[0],ziel[1],10.);g=_UU([_huelle(A,q[0]),_huelle(A,q[1]),_huelle(q[0],(*pol_(R-24,win),7.)),_huelle(q[1],(*pol_(R-24,win),7.)),_huelle(A,t)]).buffer(5).buffer(-10).buffer(5)
    L=[circle(7.5,20)]+[_rand(_PG(i)) for i in g.interiors];p.add(ext(_rand(g),xs,xs+dick,.7,L,k=1).xf(AX,o),m)
    for a in q:p+=bolt(8,typ='inbus').xf(aim((s,0,0)),o+V3([xs+(dick if s>0 else 0),a[0],a[1]]))
    p+=bolt(8,typ='inbus').xf(aim((-s,0,0)),o+V3([xs+(0 if s>0 else dick),t[0],t[1]]));return q
def sattel(R,win,kolben,m,s=1,breit=None):
    q=RAD.zange(R,win,m,kolben,1 if s>0 else -1,breit,innen=16.,radial=False);return q
def schlauch(p,pts,r=2.9,n=26):p.add(tube(spline(pts,n),r,9,caps=None),'schwarz')
HL=dict(schwalbe=[(49,430,302),(46,330,300),(42,274,284)],star=[(52,470,292),(44,390,268),(41,319,224)],sr50=[(60,560,300),(66,520,392),(60,474,452)]);HL['habicht']=HL['star']
WB=dict(schwalbe=(98,(-62,-6)),star=(98,(-62,-6)),habicht=(98,(-62,-6)),sr50=(190,(-12,44)))   # Winkel des Sattels, Schraubpunkt am Gabelarm
def bremse_v(B,D,kolben,m,wellen=0,nabe='gefraest',ring='schwarz',loch=None):
    f=V3(B.ort('wheel_f'),float);sr=B.bike=='sr50';R=D/2;e=B.M['bremsen__stock__v'].parent;win,ziel=WB[B.bike];xs=47.
    n=P();bremsnabe(n,B,True,nabe,1,xs-2.4);d=scheibe(R,0,wellen,5.,loch or [(R-8,24,3.,0.),(R-17,24,3.,7.5)],4.,ring=R-27,m='edelstahl',stern=(5,30,15,5.),nr=R-23.5,mast=ring);RAD.ansatz(d,0,2.6,5,38);n+=d.xf(AX,(xs,0,0))
    B.an('wheel_f',P(*[(g.xf(t=f),mm,k) for g,mm,k in n.it]),'__rv')
    p=P();Rs=R-6.;sp=38. if kolben==2 else 44.;q=sattel(Rs,win,kolben,m);p+=q.xf(AX,f+V3([xs,0,0]))
    a=halter(p,f,53.2,Rs,win,sp,ziel)
    for y,z,_ in a:p.add(tube([f+V3([45.,y,z]),f+V3([53.4,y,z])],8.6,20),m)                    # Augen der Zange
    p.add(rev([(7.6,49.8),(13.5,49.8),(14,50.3),(14,61.6),(7.6,61.6)],30).xf(AX,f),'stahl')      # Distanzbuchse zwischen Nabe und Gabelarm
    w=win+sp-10;c=f+V3([58.,*pol_(Rs+22,w)]);u=V3([0,*pol_(1.,w+30)]);p.add(tube([c-u*6,c+u*9],4.6,14),'stahl');p+=bolt(10,typ='hex').xf(aim(u),c+u*9)
    schlauch(p,[c+u*4,c+u*17]+[V3(x,float) for x in HL[B.bike]]);B.an(e,p,'__v')
def bremse_h(B,m='rot'):
    """kleine Scheibe links am Hinterrad, Zange ueber der Schwinge"""
    f=V3(B.ort('wheel_r'),float);sr=B.bike=='sr50';R=84. if sr else 92.;xs=-46.;n=P();bremsnabe(n,B,False,'gefraest',-1,43.6)
    d=scheibe(R,0,0,5.,[(R-8,20,2.8,0.),(R-16,20,2.8,9.)],4.,ring=R-25,m='edelstahl',stern=(5,30,14,5.),nr=R-22,mast='schwarz');RAD.ansatz(d,0,2.6,5,38);n+=d.xf(np.diag([1.,-1.,-1.])).xf(AX,(xs,0,0));B.an('wheel_r',P(*[(g.xf(t=f),mm,k) for g,mm,k in n.it]),'__rh')
    p=P();win=128.;Rs=R-6;q=RAD.zange(Rs,win,m,1,-1,58.,innen=14.,radial=False);p+=q.xf(AX,f+V3([xs,0,0]));a=halter(p,f,-57.,Rs,win,30.,(62,8),-1)
    for y,z,_ in a:p.add(tube([f+V3([-44.,y,z]),f+V3([-52.6,y,z])],8.6,20),m)
    p.add(rev([(7.6,-61),(13.5,-61),(14,-60.5),(14,-49),(7.6,-49)],30).xf(AX,f),'stahl');c=f+V3([-56.,*pol_(Rs+22,win-22)]);u=V3([0,*pol_(1.,win-60)]);p.add(tube([c-u*6,c+u*8],4.6,14),'stahl')
    schlauch(p,[c+u*4,c+u*20,c+V3([-6,70,-20]),c+V3([-8,150,-34]),c+V3([0,230,-40])]);B.an(B.M['bremsen__stock__h'].parent,p,'__h')
@vg('bremsen','bre_scheibe',aus=['nabe__stock__v'],mit=['bremsen__stock__h'])
def _(B):
    """Scheibenbremse vorn, Festsattel mit zwei Kolben, Alunabe, gefraester Halter. Umbau fuer 16-Zoll-Speichenrad (akf-shop.de Speichenrad fuer Scheibenbremse)"""
    bremse_v(B,196. if B.bike=='sr50' else 220.,2,'schwarz')
@vg('bremsen','bre_race',aus=['nabe__stock__v','nabe__stock__h'],farbe=['#a81016',.55,.3])
def _(B):
    """Wellenscheiben rundum, vorn vier Kolben"""
    D=200. if B.bike=='sr50' else 226.;bremse_v(B,D,3,'rot',16,'schwarz','rot',[(D/2-13,16,3.6,0.),(D/2-20,16,2.8,11.25)]);bremse_h(B)
def rohr_ort(B,x,knoten='lenker__stock',mats=('schwarz','chrom','lack2')):
    """Mitte, Richtung und Radius des Lenkerrohrs bei x"""
    Q=[]
    for q in(x-9,x+9):
        P_=np.concatenate([(d['V'][d['T']]).reshape(-1,3) for d in B.M[knoten].surf if d['mat'] in mats]);T=P_.reshape(-1,3,3);S=[]
        for i,j in((0,1),(1,2),(2,0)):
            a,b=T[:,i],T[:,j];m=(a[:,0]-q)*(b[:,0]-q)<0;t=((q-a[m,0])/(b[m,0]-a[m,0]))[:,None];S.append(a[m]+(b[m]-a[m])*t)
        S=np.concatenate(S);Q.append((S.min(0)+S.max(0))/2);r=(S.max(0)-S.min(0))[1:].min()/2
    return (Q[0]+Q[1])/2,unit(Q[1]-Q[0]),r
def pumpe(p,o,d,r,m='schwarz'):
    """Bremspumpe 12 mm: Schelle, Zylinder quer am Lenker, eckiger Behaelter mit Deckel und zwei Schrauben. Gibt das Ende fuer den Schlauch zurueck"""
    v=unit(V3([0,1.,.15])-d*(V3([0,1.,.15])@d));u=np.cross(d,v);u=u if u[2]>0 else -u;M=np.stack([d,v,u],1)*1.;M=M if np.linalg.det(M)>0 else np.stack([d,v,np.cross(d,v)],1);W=lambda x,y,z:o+M@V3([x,y,z])
    schelle_(p,o,d,r,17.,m,v);p.add(tube([W(-26,r+17,3),W(30,r+17,3)],9.2,26),m);p.add(tube([W(30,r+17,3),W(37,r+17,3)],7.4,22),'gummi');p.add(tube([W(-34,r+17,3),W(-26,r+17,3)],5.,6),'stahl')
    p.add(ext(rrect(52,30,6),9,31,1.4,k=2).xf(M,W(0,r+18,0)),m);p.add(ext(rrect(54,32,7),31,35.5,1.2,k=2).xf(M,W(0,r+18,0)),'schwarz');p.add(tube([W(0,r+2.4,18),W(0,r+3.2,18)],5.6,20),'glas')
    for x in(-19,19):p+=bolt(4,typ='slot',washer=False).xf(M,W(x,r+18,35.4))
    return W(-34,r+17,3),-d
@vg('bremsen','bre_sr50',['sr50'],aus=['nabe__stock__v'],mit=['bremsen__stock__h'])
def _(B):
    """Umbausatz fuer den SR50: Scheibe 196 mm, silberner Zweikolbensattel, Alunabe, Bremspumpe mit Behaelter am Lenker (AKF Scheibenbremsanlage SR50)"""
    bremse_v(B,196.,2,'gefraest',0,'gefraest','gefraest',[(90,30,2.8,0.),(83,30,2.8,4.),(76,30,2.8,8.)]);o,d,r=rohr_ort(B,146.);p=P();e,q=pumpe(p,o,d,r);schlauch(p,[e+q*-4,e+q*14,e+q*26+V3([0,22,-20]),(84,300,800),(66,352,690),(64,410,570),(62,452,488),(60,486,420)],n=40);B.an('steer',p,'__v2')
KNICK=dict(schwalbe=0,star=0,habicht=0,sr50=-62)
@vg('bremsen','bre_duplex')
def _(B):
    """Duplexbremse vorn: zwei Bremsnocken mit eigenen Hebeln, verbunden durch eine einstellbare Zugstange; hinten Serie"""
    f=V3(B.ort('wheel_f'),float);p=kopie(B,'bremsen__stock__v',{'schraube':None,'kabel':None,'gummi':None,'gelbzink':None,'bruenier':None,'stahl':None,'schwarz':None});a=rad(KNICK[B.bike]);Rm=V3([[math.cos(a),-math.sin(a),0],[math.sin(a),math.cos(a),0],[0,0,1]]);q=P()
    def hebel_(c,e,z,l=6.5,m='stahl'):
        g=_UU([_huelle((*c,10.),(*e,l))]);q.add(ext(_rand(g),z,z+4.4,.8,[circle(2.6,10,e)],k=2),m)
    A,C=(2.,47.),(2.,-47.);E1,E2=(40.,52.),(40.,-42.);K=(-6.,-79.)
    for c in(A,C):
        q.add(rev([(6.6,50),(11,50),(11.5,50.5),(11.5,54.6),(6.6,54.6)],24).xf(t=(*c,0)),'rippen');q.add(tube([(*c,52),(*c,62.4)],5.4,20),'bruenier');q+=bolt(6,typ='mutter').xf(t=(*c,60.2))
    hebel_(A,E1,55.6);hebel_(C,E2,55.6);hebel_(C,K,55.6)
    q.add(tube([(E1[0],E1[1]-8,62.6),(E2[0],E2[1]+8,62.6)],2.6,10),'gelbzink')                     # Zugstange mit Gabelkoepfen
    for e,s in((E1,-1),(E2,1)):q.add(ext(rrect(9,17,2.4),59.9,65.2,.8,k=1).xf(t=(e[0],e[1]+s*3.4,0)),'gelbzink');q.add(tube([(e[0],e[1],54.6),(e[0],e[1],66.6)],2.4,12),'schraube');q.add(rev([(2.8,0),(4.8,0),(4.8,5),(2.8,5)],6).xf(aim((0,1,0)),(e[0],e[1]+s*14-2.5,62.6)),'schraube')
    q.add(tube([(K[0],K[1],54.8),(K[0],K[1],61.6)],4.6,16),'messing');S=(-60.,-70.);q.add(ext(_rand(_huelle((*S,8.),(-46,-52,8.))),49.5,54.,.6,k=1),'rippen');q.add(tube([(K[0]-2,K[1],58),(S[0]+4,S[1],58)],1.1,8),'stahl');q.add(tube([(S[0]+12,S[1]-1.6,58),(S[0]-10,S[1]+1.4,58)],3.6,12),'schraube');q.add(ext(rrect(8,17,2),49.8,63,.8,k=1).xf(t=(S[0]+1,S[1],0)),'rippen')
    p+=q.xf(Rm).xf(AX,f);s0=f+AX@(Rm@V3([S[0]-6,S[1]+1,58.]));s1=f+AX@(Rm@V3([S[0]-34,S[1]+7,57.]))
    L=dict(schwalbe=[(50,440,212),(46,340,250),(42,274,284)],sr50=[(62,548,330),(66,506,412),(60,474,452)]).get(B.bike,[(50,430,206),(42,360,212),(41,318,217)]);schlauch(p,[s0,s1]+[V3(x,float) for x in L],2.8);B.an(B.M['bremsen__stock__v'].parent,p,'__v');B.an(B.M['bremsen__stock__h'].parent,kopie(B,'bremsen__stock__h'),'__h')
@vg('bremsen','bre_renn')
def _(B):
    """belueftete Bremsankerplatte: Serie mit aufgeschraubter Lufthutze und Siebgitter vor dem Einlass, dahinter die scharfen Belaege"""
    f=V3(B.ort('wheel_f'),float);p=kopie(B,'bremsen__stock__v');w=dict(schwalbe=8.,star=52.,habicht=52.,sr50=36.)[B.bike];a=rad(w);M=np.stack([V3([-math.sin(a),math.cos(a),0]),V3([math.cos(a),math.sin(a),0]),V3([0,0,-1.])],1);o=V3([*pol_(48.,w),40.8]);q=P()
    # Hutze: lokal x quer, y nach aussen (offen), z in Richtung Moped-Innen; oben = -z
    R=[]
    for y,b,h in((-21,8,.6),(-19,15,4),(-14,19,8),(-4,21.5,11),(8,22.5,12.5),(19,23,13)):
        t=np.linspace(0,1,15);x=b*np.cos(math.pi*t);z=-h*np.sin(math.pi*t)**.45;R.append(np.stack([x,np.full(15,float(y)),z],1))
    g=grid(np.stack(R));q.add(gleich_nach_aussen(g,V3([0,0,2.])),'alu');I=np.stack([r*V3([.93,1,.88]) for r in R]);g=grid(I);q.add(gleich_nach_aussen(g,V3([0,0,2.])).flip(),'schwarz')
    q.add(tube(np.r_[R[-1]],1.5,8),'alu')
    for i in range(-5,6):x=i*3.9;h=12*math.sin(math.acos(max(-1,min(1,x/22.))))**.45;q.add(tube([(x,17,-.2),(x,17,-h)],.5,5),'stahl')
    for z in(-3.4,-6.8,-10.2):q.add(tube([(-21,17,z),(21,17,z)],.5,5),'stahl')
    for x in(-1,1):q.add(ext(rrect(10,13,4),-1.4,.4,.4,k=1).xf(t=(x*23,-6,0)),'alu');q+=bolt(4,typ='inbus').xf(aim((0,0,-1)),(x*25,-6,-1.3))
    p+=q.xf(M,o).xf(AX,f);B.an(B.M['bremsen__stock__v'].parent,p,'__v');B.an(B.M['bremsen__stock__h'].parent,kopie(B,'bremsen__stock__h'),'__h')
# ================================================================ Scheiben und Cockpit
from scipy.interpolate import PchipInterpolator as _PI
def glatt(h,x,y):return _PI(x,y)(np.clip(h,x[0],x[-1]))
def haut(Q,d=3.,innen=None,ring=False):
    """Schale mit Dicke d aus Gitter Q (n,m,3); innen = Punkt auf der Innenseite, ring = zweite Richtung geschlossen (wie teile_zub_sr.py)"""
    Q=np.asarray(Q,float);n,m=Q.shape[:2];du=np.gradient(Q,axis=0);dv=(np.roll(Q,-1,1)-np.roll(Q,1,1)) if ring else np.gradient(Q,axis=1);N=np.cross(du,dv);N/=np.maximum(np.linalg.norm(N,axis=2,keepdims=True),1e-9);C=Q.reshape(-1,3).mean(0) if innen is None else V3(innen,float)
    vor=((Q-C)*N).sum()>0;N=N if vor else -N;V=np.concatenate([Q.reshape(-1,3),(Q-N*d).reshape(-1,3)]);I=np.arange(n*m).reshape(n,m);k=m if ring else m-1;T=[];J=[(j+1)%m for j in range(k)]
    a,b,c,e=I[:-1,:k],I[1:,:k],I[1:,J],I[:-1,J];f=np.concatenate([np.stack([a,b,c],2).reshape(-1,3),np.stack([a,c,e],2).reshape(-1,3)]);f=f if vor else f[:,::-1];T+=[f,f[:,::-1]+n*m]
    def rand_(L,zu):
        L=np.asarray(L);A,B_=(L,np.roll(L,-1)) if zu else (L[:-1],L[1:]);return np.concatenate([np.stack([A,A+n*m,B_+n*m],1),np.stack([A,B_+n*m,B_],1)])
    for L,zu,s_ in((I[0],ring,1),(I[-1],ring,-1))+(() if ring else ((I[:,0],False,-1),(I[:,-1],False,1))):r=rand_(L,zu);T.append(r if (s_>0)==vor else r[:,::-1])
    return clean(Geo(V,np.concatenate(T)))
def wulst(P_,r=2.,m='schwarz',zu=False):P_=np.asarray(P_);return P((tube(np.r_[P_,P_[:1]] if zu else P_,r,8),m,None))
def treff(B,o,d,knoten,sonst=None):
    """erster Punkt der Serienflaeche von o in Richtung d"""
    k=tuple(knoten)
    if not hasattr(B,'_tr'):B._tr={}
    if k not in B._tr:B._tr[k]=dreiecke(B,list(knoten))
    t=strahl(B._tr[k],o,d);return V3(t,float) if t is not None else sonst
@vg('verkleidung','vkl_windschild',['sr50'],zu='5')
def _(B):scheibe_vorn(B)
@vg('verkleidung','vkl_windschild',VO3,folgt='spiegel')
def _(B):scheibe_vorn(B)
def scheibe_vorn(B):
    """klare Windschutzscheibe mit Kederrand. Schwalbe, Star, Habicht: zwei Chromstangen an den Spiegelgewinden des Lenkers; SR50: an der Cockpitverkleidung, unten Ausschnitt fuer die Lampe"""
    p=P();k=np.linspace(-1,1,41);Q=[];sr=B.bike=='sr50'
    if sr:
        H=330.;z0=1006.;y0=408.;W=lambda h:glatt(h,[-110,-60,0,70,170,260,330],[112,122,136,146,148,134,104]);R=lambda x:np.where(abs(x)<92,-np.sqrt(np.clip(1-(x/92.)**2,0,1))*0.+0.,-88.*np.clip((abs(x)-92)/16.,0,1)**.7)
        for t in np.linspace(0,1,22):
            h=t*H;w=W(h);x=k*w;un=R(x)*(1-t)**3;z=z0+h+un-(abs(k)**5)*64*t**3;Q.append(np.stack([x,y0-(z-z0)*np.where(z>z0,.50,.10)-x*x/520.,z],1))
    else:
        o=V3(B.ort('anb_spiegel_r'),float);z0=o[2]-52;H=400.;y0=o[1]+150.
        for t in np.linspace(0,1,24):
            h=t*H;w=glatt(h,[0,40,110,210,310,400],[128,168,202,217,211,184]);x=k*w;z=z0+h+(1-t)**3*30*(abs(k)**3)-(abs(k)**5)*78*t**3;Q.append(np.stack([x,y0-(z-z0)*.27-x*x/760.,z],1))
    Q=np.stack(Q,0);p.add(haut(Q,3.4,(0,-200,z0+100)),'glas');p+=wulst(np.r_[Q[0],Q[1:,-1],Q[-1,::-1][1:],Q[::-1,0][1:-1]],2.4,zu=True);F=Q.reshape(-1,3);ort=lambda x,z:F[np.argmin(((F-[x,0,z])**2)[:,[0,2]].sum(1))];PP=[p]
    def fest(q,g):n=unit((g*.26,1,.28));p=PP[0];p.add(rev([(0,-9.5),(7.4,-9.5),(7.4,-3.5),(0,-3.5)],20).xf(aim(n),q),'gummi');p.it+=bolt(6).xf(aim(n),q+n*.6).it;return q-n*9.5
    for g in(-1,1):
        if sr:
            a=ort(g*114,930);s=treff(B,(g*300,a[1]-34,928),(-g,0,0),['steer','scheinwerfer__stock'],V3([g*86,a[1]-34,928.]));e=fest(a,g);p.add(band([s+[g*1.2,-8,0],s+[g*1.2,14,0],e+[g*0,-2,0],e+[g*10,0,0]],16,2.4,(0,0,1),5),'schwarz');p+=bolt(5,typ='inbus').xf(aim((g,0,0)),s+[g*2.4,-1,0])
            a=ort(g*62,1032);s=treff(B,(g*62,344,1200),(0,0,-1),['steer','scheinwerfer__stock'],V3([g*62,344,984.]));e=fest(a,g);p.add(band([s+[0,-10,1.2],s+[0,16,1.2],e+[0,-3,-10],e+[0,-1.6,8]],16,2.4,(1,0,0),7),'schwarz');p+=bolt(5,typ='inbus').xf(aim((0,0,1)),s+[0,-2,2.4])
        else:
            alt=p;p=P();PP[0]=p;m=V3([g*o[0],o[1],o[2]]);b,d=ort(g*112.,z0+92),ort(g*112.,z0+206);e,f=fest(b,g),fest(d,g)
            p.add(rev([(5.6,-1.6),(11.5,-1.6),(11.5,1.6),(5.6,1.6)],26,closed_prof=True).xf(t=m+[0,0,.2]),'chrom');p.add(tube([m+[0,9,.2],m+[-g*4,40,2],e+[g*2,-22,-52],e+[0,-3.4,-6],f+[0,-3.4,0],f+[0,-3.4,13]],4.6,14,fil=24),'chrom')
            if g>0 or 'spiegel__stock' not in B.M:p+=bolt(8).xf(t=m+[0,0,1.8])
            B.an('steer',p,'__r' if g>0 else '__l');p=alt
    B.an('steer',p)
@vg('verkleidung','vkl_cockpit',['habicht'])
def _(B):
    """kleine Rennschale um den Scheinwerfer in Tankfarbe, getoente Scheibe, vier Laschen am Lampengehaeuse"""
    N=B.M['scheinwerfer__stock'];V=np.concatenate([d['V'][np.unique(d['T'])] for d in N.surf if d['mat'] in('schwarz','chrom','glas')]);c=V3([0,V[:,1].max(),(V[:,2].min()+V[:,2].max())/2]);rh=float((V[:,2].max()-V[:,2].min())/2)+4.
    u=[(0,-rh-26,c[1]-66),(60,-rh-20,c[1]-70),(104,-rh+4,c[1]-88),(134,-22,c[1]-126),(142,26,c[1]-146),(136,68,c[1]-150),(118,98,c[1]-138),(74,116,c[1]-96),(0,122,c[1]-56)];u=u+[(-x,z,y) for x,z,y in u[-2:0:-1]];n=72
    U=spline(V3(u),240,True);w=np.unwrap(np.arctan2(U[:,1],U[:,0]))
    if w[-1]<w[0]:U=U[::-1];w=np.unwrap(np.arctan2(U[:,1],U[:,0]))
    t=np.linspace(w[0],w[0]+2*math.pi,n,endpoint=False);W=np.r_[w,w[0]+2*math.pi];K_=np.r_[U,U[:1]];U=np.stack([np.interp(t,W,K_[:,j]) for j in range(3)],1);Q=[np.stack([rh*np.cos(t),np.full(n,c[1]-12),c[2]+rh*np.sin(t)],1)]
    for s_ in np.linspace(0,1,15):Q.append(np.stack([(rh+1.5)*np.cos(t)*(1-s_)+U[:,0]*s_,c[1]-3+(U[:,2]-c[1]+3)*s_**1.8,c[2]+(rh+1.5)*np.sin(t)*(1-s_)+U[:,1]*s_],1))
    Q=np.stack(Q,0);p=P((haut(Q,3.,(0,c[1]-260,c[2]),ring=True),'lack',None));p+=wulst(Q[-1],2.2,zu=True);p.add(tube(np.r_[Q[1]+[0,.8,0],Q[1][:1]+[0,.8,0]],2.4,8),'schwarz')
    E_=Q[-2];o=E_[E_[:,2]>c[2]+80];o=o[np.argsort(o[:,0])];o=resample(o,25);k=np.linspace(-1,1,25);S_=[]
    for t in np.linspace(0,1,12):S_.append(np.stack([o[:,0]*(1-.22*t**1.8),o[:,1]+4-t*60-t*t*24+22*np.sin(t*math.pi)*(1-k*k),o[:,2]-12*(1-t)+t*(128-26*k**2-38*k**8)],1))
    S_=np.stack(S_,0);p.add(haut(S_,2.6,(0,c[1]-260,c[2])),'plexi');p+=wulst(np.r_[S_[:,0],S_[-1],S_[::-1,-1]],1.7)
    for i in(2,8,12,16,22):q=unit((0.,1.,.3));p+=bolt(5,typ='inbus').xf(aim(q),S_[1,i]+q*.6)
    for g in(-1,1):
        for z in(-34.,44.):
            i=int(np.argmin(abs(Q[-3,:,2]-(c[2]+z))+1e3*(Q[-3,:,0]*g<0)));e=Q[-3,i];s=treff(B,(g*260,e[1]-26,e[2]),(-g,0,0),['frame'],V3([g*90,e[1]-26,e[2]]));p.add(band([s+[g*1.4,-10,0],s+[g*1.4,10,0],e+[-g*6,-8,0],e+[-g*3.6,5,0]],17,2.6,(0,0,1),6),'gefraest');p+=bolt(5,typ='inbus').xf(aim((g,0,0)),s+[g*2.8,-2,0]);q=unit(V3([g*.8,.55,0]));p+=bolt(5,typ='inbus').xf(aim(q),e+q*.4)
    B.an('frame',p)
# ================================================================ Sturzbuegel
def buegel_v(B,r,m,doppelt=False):
    p=P();F=['frame']
    if B.bike=='schwalbe':
        for g in(-1,1):
            W=lambda x,y,z:V3([g*x,y,z]);a=treff(B,(g*205,900,556),(0,-1,0),F,V3([g*205,298,556]));n=unit(V3([g*.12,1,.05]));e=a+n*3.4
            p.add(tube([W(168,-8,274.5),W(203,10,259),W(268,112,263),W(304,214,330),W(312,268,430),W(300,300,520),W(262,330,560),e+n*26,e],r,22,fil=52),m)
            p.add(rev([(0,0),(25,0),(26,1),(26,3.6),(25,4.4),(r,4.4)],34).xf(aim(n),a),m)                                                                     # Flansch am Beinschild mit Gummi darunter
            for w in(20,140,260):q=aim(n)@V3([19*math.cos(rad(w)),19*math.sin(rad(w)),4.4]);p+=bolt(5,typ='inbus').xf(aim(n),a+q)
            p.add(rev([(0,-1.6),(27,-1.6),(27.5,0),(0,0)],34).xf(aim(n),a),'gummi');b=W(168,-8,274.5);p.add(ext(rrect(44,34,6),-2.2,2.2,.8,[circle(4,12,(x,0)) for x in()],k=1).xf(t=b+[0,0,11]),m);p.add(tube([b+[0,0,-r*.2],b+[0,0,9]],r*.8,18),m)
            for y in(-1,1):p+=bolt(6).xf(aim((0,0,-1)),b+[g*0+y*15,0,8.8])
            if doppelt:p.add(tube([W(290,186,292),W(302,262,372) if False else W(296,196,300),W(268,214,420),W(287,316,534)],r*.62,16,fil=60),m)
        return p
    h=None
    D=dreiecke(B,F,('lack',));o,u=[strahl(D,(0,238,z),(0,0,d)) for z,d in((700,-1),(430,1))];o2,u2=[strahl(D,(0,214,z),(0,0,d)) for z,d in((690,-1),(420,1))]
    ok=all(x is not None for x in(o,u,o2,u2));c=(V3(o)+V3(u))/2 if ok else V3([0,238,560.]);d=unit(c-(V3(o2)+V3(u2))/2) if ok else unit(V3([0,.8,.6]));R=float(np.linalg.norm((V3(o)-V3(u)))/2*abs(d[1])) if ok else 25.
    schelle_(p,c,d,R,30.,m)
    for g in(-1,1):
        W=lambda x,y,z:V3([g*x,y,z]);s=c+V3([g*(R+2),0,-4]);k=W(105,-120,231)                    # unten eine Schelle um das Rohr der Fussrasten; rechts unter dem Bremspedal durch (auch getreten), links ueber dem Auspuff
        u=[W(105,-106,229),W(105,-84,222),W(106,-56,187),W(138,-42,183),W(190,-30,186),W(212,34,216)] if g>0 else [W(105,-106,229),W(108,-78,225),W(188,-64,224),W(212,34,232)]
        p.add(tube(u+[W(226,150,326),W(210,206,440),W(126,238,520),s+[g*30,0,-4],s],r,22,fil=46),m);schelle_(p,k,V3([1.,0,0]),14.3,14.,m)
        p.add(ext(rrect(30,40,5),-2.2,2.2,.8,k=1).xf(aim((g,0,0),(0,0,1)),s),m)
        for z in(-13,13):p+=bolt(6,typ='inbus').xf(aim((g,0,0)),s+[g*2.4,d[1]*z*.5 if False else 0,z])
        if doppelt:p.add(tube([W(209,18,206 if g>0 else 231),W(214,96,330),W(212,150,392),W(211,200,432)],r*.62,16,fil=50),m)
    return p
@vg('buegel','bue_schwarz',['schwalbe','habicht'])
def _(B):
    """Sturzbuegel 22 mm Rohr, schwarz: Schwalbe um das Beinschild (Trittbretttraeger bis Beinschild), Habicht um den Motor (Rastentraeger bis Zentralrohr)"""
    B.an('frame',buegel_v(B,11.,'schwarz'))
@vg('buegel','bue_chrom',['schwalbe','habicht'])
def _(B):
    """wie bue_schwarz, 26 mm Rohr, verchromt, mit Verstaerkung"""
    B.an('frame',buegel_v(B,13.,'chrom',True))
# ================================================================ Schlauchwege: sucht selbst einen freien Weg zwischen den Serienteilen
from scipy.spatial import cKDTree as _KD
import heapq as _HQ
def punkte(B,lo,hi,ohne=(),extra=()):
    """dichte Punkte auf allen Serienteilen im Kasten lo..hi (dazu die Stuecke in extra)"""
    L=[];lo=V3(lo,float)-40;hi=V3(hi,float)+40;rng=np.random.default_rng(5)
    G=[d['V'][d['T']] for n,N in B.M.items() if N.surf and (len(n.split('__'))<2 or n.split('__')[1]=='stock') and not any(n.startswith(o) for o in ohne) for d in N.surf]+[g.V[g.T] for q in extra for g,_,_ in q.it]
    for T in G:
        m=(T.max(1)>lo).all(1)&(T.min(1)<hi).all(1);T=T[m]
        if not len(T):continue
        a=np.linalg.norm(np.cross(T[:,1]-T[:,0],T[:,2]-T[:,0]),axis=1)/2;k=np.minimum(np.ceil(a/18.).astype(int),4000);i=np.repeat(np.arange(len(T)),k);u=np.sqrt(rng.random(len(i)));v=rng.random(len(i));L+=[T.reshape(-1,3),(1-u)[:,None]*T[i,0]+(u*(1-v))[:,None]*T[i,1]+(u*v)[:,None]*T[i,2]]
    P_=np.concatenate(L);return P_[(P_>lo).all(1)&(P_<hi).all(1)]
def weg(B,a,b,r,ohne=(),extra=(),h=9.,rand=70.,start=24.,info=''):
    """freier Weg von a nach b fuer einen Schlauch mit Radius r (A* auf einem Gitter). Die ersten start mm an beiden Enden duerfen anliegen"""
    a,b=V3(a,float),V3(b,float);lo,hi=np.minimum(a,b)-rand,np.maximum(a,b)+rand;K_=_KD(punkte(B,lo,hi,ohne,extra));n=np.ceil((hi-lo)/h).astype(int)+1;I=np.stack(np.meshgrid(*[np.arange(q) for q in n],indexing='ij'),-1).reshape(-1,3);X=lo+I*h;D=K_.query(X,distance_upper_bound=60.)[0];D=np.where(np.isfinite(D),D,60.)
    nah=np.minimum(np.linalg.norm(X-a,axis=1),np.linalg.norm(X-b,axis=1));C=1+np.clip(r+14-D,0,None)*.10+np.where(D<r+1.5,np.where(nah<start,3.,60.),0.);C=C.reshape(n);S=tuple(np.round((a-lo)/h).astype(int));Z_=tuple(np.round((b-lo)/h).astype(int));g={S:0.};von={};H=[(0.,S)];N=[(i,j,k,math.sqrt(i*i+j*j+k*k)) for i in(-1,0,1) for j in(-1,0,1) for k in(-1,0,1) if i or j or k];zu=set()
    while H:
        _,q=_HQ.heappop(H)
        if q in zu:continue
        zu.add(q)
        if q==Z_:break
        for i,j,k,l in N:
            w=(q[0]+i,q[1]+j,q[2]+k)
            if w in zu or min(w)<0 or w[0]>=n[0] or w[1]>=n[1] or w[2]>=n[2]:continue
            c=g[q]+l*(C[q]+C[w])/2
            if c<g.get(w,1e18):g[w]=c;von[w]=q;_HQ.heappush(H,(c+math.sqrt((w[0]-Z_[0])**2+(w[1]-Z_[1])**2+(w[2]-Z_[2])**2),w))
    P_=[Z_]
    while P_[-1]!=S:P_.append(von[P_[-1]])
    P_=lo+V3(P_[::-1],float)*h;P_[0]=a;P_[-1]=b
    for _ in range(12):P_[1:-1]=P_[1:-1]*.5+(P_[:-2]+P_[2:])*.25
    P_=resample(P_,max(8,int(len(P_)*h/14)));d=K_.query(P_)[0];s=np.minimum(np.linalg.norm(P_-a,axis=1),np.linalg.norm(P_-b,axis=1));print('   weg %s %s: Laenge %.0f, kleinster Abstand zur Schlauchhaut %.1f mm'%(B.bike,info,np.linalg.norm(np.diff(P_,axis=0),axis=1).sum(),(d[s>start].min() if (s>start).any() else 99)-r));return P_
# ================================================================ Nitro
def flasche(p,M,o,R,L,farbe='nitro',links=None,mitte=.435,h=.40):
    """Lachgasflasche: o = Boden, M = Achsen (Spalte 2 = Flaschenachse nach oben). Schulter, Hals, Messingventil mit Handrad, Druckuhr. Rueckgabe: Schlauchanschluss, Richtung"""
    s=[(0,0),(R*.55,0),(R*.86,3),(R*.97,10),(R,20)]+[(R,z) for z in np.linspace(34,L-R*.86,4)]+[(R*math.cos(t),L-R*.86+R*.80*math.sin(t)) for t in np.linspace(.16,1.18,9)]+[(R*.30,L+2),(R*.29,L+6),(0,L+6)];p.add(rev(s,56).xf(M,o),farbe)
    W=lambda x,y,z:o+M@V3([x,y,z]);z=L+6;k=R/48.
    for a,b in((L*.77,L*.795),(L*.81,L*.82)):p.add(rev([(R+.25,a),(R+.25,b)],56).xf(M,o),'dekorw')
    wort(p,o,M[:,2],R,L*mitte,'NITRO',R*h,'dekorw',links=o[0]<0 if links is None else links)
    p.add(rev([(0,z),(13*k,z),(13*k,z+5),(11*k,z+6),(11*k,z+26*k),(9*k,z+30*k),(0,z+30*k)],28).xf(M,o),'messing');p.add(tube([W(0,0,z+16*k),W(-26*k,0,z+16*k)],7*k,18),'messing');p.add(rev([(0,0),(7,0),(7,3),(15,4),(16,5.5),(16,10),(15,11.5),(6,12),(0,12)],14).xf(aim(M@V3([-1,0,0])),W(-26*k,0,z+16*k)),'schwarz')
    q=W(0,-11*k,z+17*k);n=M@V3([0,-1.,0]);p.add(tube([q,q+n*9],4,14),'messing');p.add(rev([(0,0),(15,0),(16,1),(16,9),(15,10.4),(14,10.4),(14,9)],34).xf(aim(n,M[:,2]),q+n*8),'chrom');p.add(cap(circle(14,30),9.2).xf(aim(n,M[:,2]),q+n*8),'dekorw');p.add(ext(ccw(V3([(-.8,-3),(.8,-3),(.3,10),(-.3,10)])),9.4,10,.1).xf(aim(n,M[:,2])@rotm((0,0,1),-48),q+n*8),'rot')
    e=W(10*k,0,z+16*k);d=M@V3([1.,0,0]);p.add(tube([e,e+d*8],6,6),'messing');return e+d*8,d
def spannband(p,M,o,R,z,b=20.,ab=9.,B_=None):
    """Schelle um die Flasche mit Gummiunterlage, zwei Fluegeln und Schraube nach hinten (+y der Flaschenachsen)"""
    W=lambda x,y,q:o+M@V3([x,y,q]);p.add(rev([(R+.3,z-b/2+1),(R+2.,z-b/2+1),(R+2.,z+b/2-1),(R+.3,z+b/2-1)],52,closed_prof=True).xf(M,o),'gummi');p.add(rev([(R+1.9,z-b/2),(R+4.2,z-b/2+.6),(R+4.2,z+b/2-.6),(R+1.9,z+b/2)],52,closed_prof=True).xf(M,o),'stahl')
    p.add(ext(rrect(b,15,3),-3,3,.7,k=1).xf(np.stack([M[:,2],M[:,1],np.cross(M[:,2],M[:,1])],1),W(R+10,0,z)),'stahl') if False else None
    for g in(1,-1):p+=bolt(6,typ='inbus' if g>0 else 'mutter').xf(aim(M@V3([0,-g*1.,0])),W(R+11,-g*4.2,z))
    p.add(ext(rrect(17,b,3),-4.2,4.2,.8,k=1).xf(np.stack([M[:,0],M[:,2],np.cross(M[:,0],M[:,2])],1),W(R+10.5,0,z)),'stahl')
def konsole(p,a,b,br,t,m='schwarz'):p.add(ext(rrect(br,float(np.linalg.norm(b-a)),2),-t/2,t/2,.6,k=1).xf(aim(np.cross(unit(b-a),(1.,0,0)) if abs(unit(b-a)[0])<.8 else V3([0,0,1.]),unit(b-a)),(a+b)/2),m)
def nitro_s51(B,n):
    """Simson: Flaschen liegen links und rechts vom Kotfluegel unter der Bank. Zwei Querbleche haengen mit Rohrschellen am Rahmenheck, darunter die Spannbaender"""
    p=P();R=35.;L=212.;enden=[];Y=(-752.,-650.);zb=606.;x0=112.;gs=(-1,) if n==1 else(-1,1)
    for g in gs:
        M=np.stack([V3([-g*1.,0,0]),V3([0,0,g*-1.])*-g,V3([0,1.,0])],1);M[:,1]=np.cross(M[:,2],M[:,0]);o=V3([g*x0,-812.,zb]);e,d=flasche(p,M,o,R,L,links=g<0,mitte=.5236,h=.48);enden.append((e,d))
        for y in Y:
            z=y+812.;Rb=R+2.;p.add(rev([(R+.3,z-9),(Rb,z-9),(Rb,z+9),(R+.3,z+9)],52,closed_prof=True).xf(M,o),'gummi');p.add(rev([(Rb-.1,z-10),(Rb+2.2,z-9.4),(Rb+2.2,z+9.4),(Rb-.1,z+10)],52,closed_prof=True).xf(M,o),'stahl')
            c=V3([g*x0,y,zb-R-8.]);p.add(ext(rrect(8.4,14,2),-9,9,.8,k=1).xf(np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1),c),'stahl')
            for v in(1,-1):p+=bolt(5,typ='inbus' if v*g>0 else 'mutter').xf(aim((v,0,0)),c+V3([v*4.2,0,-1.]))
    a,b=(-x0-22,x0+22) if n==2 else(-x0-22,-46.)
    for y in Y:
        p.add(ext(rrect(b-a,24,5),0,3.2,.8,[circle(3.2,12,(x,0)) for x in()],k=1).xf(t=((a+b)/2,y,zb+R+4.2)),'schwarz')
        for g in gs:
            zr=treff(B,(g*66.,y,560.),(0,0,1),['frame'],V3([g*66.,y,653.6]))[2];p.add(rev([(9.8,-9),(12.4,-8.4),(12.4,8.4),(9.8,9)],36,closed_prof=True).xf(aim((0,1,0)),(g*66.,y,zr+9.8)),'stahl');h=zr-(zb+R+7.4)
            for v in(-1,1):p.add(ext(rrect(9,18,2),0,h+11.,.6,k=1).xf(t=(g*66.+v*15.,y,zb+R+7.4)),'stahl');p+=bolt(5,typ='mutter',washer=False).xf(aim((0,0,-1)),(g*66.+v*15.,y,zb+R+4.2))
            for v in(-1,1):p+=bolt(6,typ='inbus').xf(aim((0,0,1)),(g*x0+v*12,y,zb+R+7.4)) if v*g>0 else P()
    return p,enden,None
def nitro(B,n):
    if B.bike in S5E:return nitro_s51(B,n)
    p=P();F=['frame'];enden=[]
    if B.bike in('schwalbe','sr50'):
        sr=B.bike=='sr50';R=50. if n==1 else 41.;L=(176. if sr else 236.);y=(116. if sr else 84.);unten=treff(B,(0,y,830. if not sr else 700.),(0,0,-1),F,V3([0,y,556.]))[2]
        for x in((0,) if n==1 else(-46.,46.)):
            boden=max(treff(B,(x,y+d,700.),(0,0,-1),F,V3([x,y,unten]))[2] for d in(-R*.8,0,R*.8));o=V3([x,y,boden+9]);w=1. if x<=0 else -1.;M=np.stack([V3([w,0,0]),V3([0,w,0])*1.,V3([0,0,1.])],1)
            if w<0:M=np.stack([V3([-1.,0,0]),V3([0,-1.,0]),V3([0,0,1.])],1)
            M=np.stack([M[:,0],V3([0,1.,0]) if w>0 else V3([0,-1.,0]),V3([0,0,1.])],1);e,d=flasche(p,M,o,R,L);enden.append((e,d));p.add(rev([(0,-9),(R*.9,-9),(R*.94,-8),(R*.94,1),(0,1)],44).xf(t=o),'gummi')
            for z in(L*.17,L*.66):
                Rb=R+2.;p.add(rev([(R+.3,z-9),(Rb,z-9),(Rb,z+9),(R+.3,z+9)],52,closed_prof=True).xf(t=o),'gummi');p.add(rev([(Rb-.1,z-10),(Rb+2.2,z-9.4),(Rb+2.2,z+9.4),(Rb-.1,z+10)],52,closed_prof=True).xf(t=o),'stahl')
                a=o+V3([0,R+3.,z]);s=treff(B,(x,o[1]+2,a[2]),(0,1,0),F,a+V3([0,24,0]));p.add(ext(rrect(30,max(6.,s[1]-a[1]+1),1.5),-9,9,.8,k=1).xf(t=((x),(a[1]+s[1])/2,a[2])),'schwarz')
                g=1 if x>=0 else -1;c=o+V3([g*(R+10.),0,z]) if n==2 else o+V3([-(R+10.),0,z]);u=g if n==2 else -1;p.add(ext(rrect(17,8.4,2),-9,9,.8,k=1).xf(t=c),'stahl')
                for v in(1,-1):p+=bolt(6,typ='inbus' if v<0 else 'mutter').xf(aim((0,v,0)),c+V3([0,v*4.2,0]))
        zielx=66.;zy=y-58 if sr else 30.;ziel=treff(B,(zielx,zy,800. if not sr else 690.),(0,0,-1),F,V3([zielx,zy,540.]))
    else:
        R=46.;L=214.
        for g in((1,) if n==1 else(1,-1)):
            ax=unit(V3([0,.93,.36]));M=np.stack([V3([-g*1.,0,0]),np.cross(ax,V3([-g*1.,0,0])),ax],1);o=V3([g*132.,-905.,446.]);e,d=flasche(p,M,o,R,L);enden.append((e,d))
            for z in(L*.20,L*.70):
                Rb=R+2.;p.add(rev([(R+.3,z-9),(Rb,z-9),(Rb,z+9),(R+.3,z+9)],52,closed_prof=True).xf(M,o),'gummi');p.add(rev([(Rb-.1,z-10),(Rb+2.2,z-9.4),(Rb+2.2,z+9.4),(Rb-.1,z+10)],52,closed_prof=True).xf(M,o),'stahl')
                c=o+M@V3([0,-(R+10.),z]);p.add(ext(rrect(8.4,17,2),-9,9,.8,k=1).xf(M,c),'stahl')
                for v in(1,-1):p+=bolt(6,typ='inbus' if v*g>0 else 'mutter').xf(aim((v,0,0)),c+V3([v*4.2,0,0]))
                a=o+M@V3([0,0,z])-V3([g*(R+3.),0,0]);s=treff(B,a+V3([g*20,0,0])*0,(-g,0,0),F,V3([g*72.,a[1],a[2]]));k=abs(a[0]-s[0]);p.add(ext(rrect(max(k+1,5.),30,1.5),-9,9,.8,k=1).xf(np.stack([V3([1.,0,0]),np.cross(ax,V3([1.,0,0])),ax],1),(a+s)/2),'schwarz')
                for v in(-1,1):p+=bolt(6).xf(aim((g,0,0)),s+np.cross(ax,V3([1.,0,0]))*v*21+V3([g*4.,0,0]));p.add(ext(rrect(16,64,4),-2,2,.7,k=1).xf(np.stack([ax,np.cross(ax,V3([1.,0,0])),V3([-1.,0,0])],1),s+V3([g*2.2,0,0])),'schwarz') if v>0 else None
        ziel=None
    return p,enden,ziel
def nitro_bau(B,n):
    p,E,ziel=nitro(B,n)
    if ziel is not None:
        for e,d in E:
            z=ziel*V3([1 if e[0]>=0 or n==1 else -1,1,1]);W_=weg(B,e+d*10,z+V3([0,0,12.]),4.,extra=(p,),info='nitro');p.add(tube(np.r_[[e],W_,[z-V3([0,0,2.])]],4.,10,caps=None),'edelstahl');p.add(rev([(4,0),(10,0),(10.5,1),(10.5,4),(7,8),(4.2,8)],22).xf(t=z),'gummi');p.add(rev([(4.1,-2),(6.6,-2),(6.6,11),(4.1,11)],6).xf(aim(d),e),'messing')
    else:
        for e,d in E:
            g=1 if e[0]>0 else -1;y_,z_=(-420.,600.) if B.bike in S5E else(-500.,600.);t=treff(B,(g*260,y_,z_),(-g,0,0),['frame'],V3([g*70,y_,z_]));W_=weg(B,e+d*10,t+V3([g*12.,0,0]),4.,extra=(p,),info='nitro');p.add(tube(np.r_[[e],W_,[t-V3([g*2.,0,0])]],4.,10,caps=None),'edelstahl');p.add(rev([(4,0),(10,0),(10.5,1),(10.5,4),(7,8),(4.2,8)],22).xf(aim((g,0,0)),t),'gummi');p.add(rev([(4.1,-2),(6.6,-2),(6.6,11),(4.1,11)],6).xf(aim(d),e),'messing')
    B.an('frame',p)
@vg('extra','ext_nitro',S5E,zu='s')
def _(B):
    """eine Flasche links unter der Bank, zwei Rohrschellen am Rahmenheck"""
    nitro_bau(B,1)
@vg('extra','ext_nitro2',S5E,zu='s')
def _(B):
    """zwei Flaschen links und rechts vom Kotfluegel an einem Doppelhalter"""
    nitro_bau(B,2)
@vg('extra','ext_nitro')
def _(B):
    """eine blaue Flasche mit Ventil und Druckuhr: Schwalbe und SR50 stehend hinter dem Beinschild, Star und Habicht rechts am Kotfluegel"""
    nitro_bau(B,1)
@vg('extra','ext_nitro2')
def _(B):
    """zwei Flaschen nebeneinander (Star, Habicht: links und rechts)"""
    nitro_bau(B,2)
# ================================================================ Turbolader
KRM={'schwalbe':[(3,204,329),(7,206,308),(13,208,288),(19,208,274),(27,206,256),(38,201,239),(49,193,223),(61,182,210)],'star':[(-8,186,325),(-17,193,307),(-26,195,288),(-35,194,269),(-44,190,251),(-50,187,240),(-57,181,229),(-69,170,215),(-80,156,204)],'sr50':[(0,69,266),(0,84,251),(3,114,234),(12,145,221),(29,174,214),(44,188,212),(62,198,211)]}
KRM['habicht']=KRM['star'];KRM['s51']=KRM['s50']=[(1,168,343),(4,175,326),(6,177,312),(10,177,298),(18,172,268)];KRM['s51e']=[(1,171,341),(1,180,330),(3,186,317),(10,196,291),(26,202,268)]
def schnecke(p,o,g,u,R0,r0,r1,w0,sinn,lang,m,n=40):
    """Spiralgehaeuse in der Ebene x = o + g*u: Rohr waechst von r0 auf r1 und laeuft am Ende gerade hinaus. w0 = Winkel (von vorn nach oben), an dem es hinauslaeuft. Rueckgabe: Ende, Richtung"""
    t=np.linspace(-330,0,n);r=r0+(r1-r0)*(t+330)/330;Q=[o+V3([g*u,(R0+q)*math.cos(rad(w0+sinn*a)),(R0+q)*math.sin(rad(w0+sinn*a))]) for a,q in zip(t,r)];d=unit(V3([0,-math.sin(rad(w0))*sinn,math.cos(rad(w0))*sinn]));e=Q[-1]+d*lang;Q+=[Q[-1]+d*lang*.5,e];p.add(tube(np.array(Q),list(r)+[r1,r1],20,exakt=True),m);return e,d
def vband(p,o,d,r,m='edelstahl'):
    p.add(rev([(r,-5),(r+3.4,-4),(r+4.2,-1),(r+4.2,1),(r+3.4,4),(r,5)],36,closed_prof=True).xf(aim(d),o),m);M=aim(d);q=o+M@V3([0,r+7.,0]);p.add(ext(rrect(12,9,2),-3.5,3.5,.6,k=1).xf(M,q),m);p.it+=bolt(5,typ='mutter').xf(aim(M[:,0]),q+M[:,0]*6).it
def klemme(p,o,d,r):p.add(rev([(r,-4),(r+1.4,-4),(r+1.4,4),(r,4)],30,closed_prof=True).xf(aim(d),o),'stahl');M=aim(d);p.it+=bolt(4,typ='slot').xf(aim(M[:,0]),o+M@V3([0,r+4.,0])+M[:,0]*3).it;p.add(ext(rrect(8,6,1.5),-3.6,3.6,.5,k=1).xf(M,o+M@V3([0,r+3.6,0])),'stahl')
def lader(B,p,o,g,s,w_t,s_t,w_k,s_k):
    """kleiner Abgaslader: Turbine innen (Grauguss, heiss), Lagerbock mit Rippen, Verdichter aussen (Alu, gedreht) mit offenem Ansaugmund und Laufrad. Achse quer (x)"""
    A=aim((g,0,0));E=lambda u:o+V3([g*u*s,0,0]);R=lambda pr,m,n=48:p.add(rev([(a*s,b*s) for a,b in pr],n).xf(A,o),m)
    R([(0,-13),(17,-13),(17,-9),(13,-8),(13,-4),(16,-4),(16,-1.5),(13,-1.5),(13,1.5),(16,1.5),(16,4),(13,4),(13,8),(17,9),(17,13),(0,13)],'grauguss',40)
    R([(0,-19),(26,-19),(31,-17),(31,-15),(29,-13),(0,-13)],'grauguss');R([(0,13),(36,13),(37.5,14.5),(37.5,17),(36,18.5),(0,18.5)],'alu',56)
    ti,td=schnecke(p,o,g,-28*s,19*s,5*s,12.5*s,w_t,s_t,30*s,'heiss');ko,kd=schnecke(p,o,g,28*s,25*s,4*s,12*s,w_k,s_k,34*s,'gefraest')
    R([(0,-50),(18,-50),(18,-40),(22,-38),(28,-32),(28,-24),(26,-20),(0,-20)],'heiss');vband(p,E(-50),V3([g*1.,0,0]),17.5*s)
    R([(0,19),(32,19),(32,34),(27,40),(23,42),(22,52),(24,57),(27,59),(27.6,61),(26,62),(22,60),(19.5,55),(18.5,48),(18.5,38),(0,38)],'gefraest',56)
    for w in range(30,390,60):p+=bolt(4 if s<.95 else 5,typ='inbus').xf(aim((g,0,0)),E(18.6)+V3([0,33.6*s*math.cos(rad(w)),33.6*s*math.sin(rad(w))]))
    q=ko+kd*1;p.add(rev([(10*s,-9*s),(13.2*s,-9*s),(13.4*s,-7*s),(12.4*s,-6*s),(10*s,-6*s)],30).xf(aim(kd),q),'gefraest')
    # Druckdose mit Stange zur Klappe am Turbinengehaeuse
    w=rad(w_k+s_k*(-150));D=E(30)+V3([0,54*s*math.cos(w),54*s*math.sin(w)]);p.add(rev([(0,-9),(12,-9),(14,-7.5),(14,-1),(15.6,-.8),(15.6,.8),(14,1),(14,7),(11,9.5),(0,9.5)],34).xf(A@np.diag([s,s,s]),D),'gelbzink');z=E(-28)+V3([0,48*s*math.cos(w),48*s*math.sin(w)]);p.add(tube([D-V3([g*8*s,0,0]),z],2.2*s,10),'stahl');p.add(tube([z+V3([g*3*s,0,0]),z-V3([g*5*s,0,0])],3.6*s,6),'stahl');p.add(ext(rrect(9*s,24*s,3*s),-1.4,1.4,.4,k=1).xf(np.stack([V3([0,-math.sin(w),math.cos(w)]),V3([0,math.cos(w),math.sin(w)]),V3([-1.,0,0])],1),E(-29)+V3([0,38*s*math.cos(w),38*s*math.sin(w)])),'stahl')
    p.add(ext(rrect(16*s,30*s,3*s),-1.4,1.4,.4,k=1).xf(np.stack([V3([0,-math.sin(w),math.cos(w)]),V3([0,math.cos(w),math.sin(w)]),V3([-1.,0,0])],1),E(17)+V3([0,42*s*math.cos(w),42*s*math.sin(w)])),'stahl')
    # Laufrad: eigener Knoten, dreht um die Laderachse
    r=P();c=E(44);r.add(rev([(a*s,(b)*s) for a,b in[(0,-6),(15.5,-6),(13,-5),(8,-2),(5.4,3),(4.4,7),(4.4,9),(0,10.5)]],30).xf(A),'alu');r.add(rev([(0,9*s),(3.2*s,9*s),(3.2*s,12*s),(2.2*s,13*s),(0,13*s)],6).xf(A),'stahl')
    for i in range(12):
        lang=i%2==0;L=[]
        for t in np.linspace(0,1,6):
            zt=(-5.4+t*(12.5 if lang else 8.5))*s;ra=(17.2-t*1.2)*s;ri=np.interp(-5.4+t*(12.5 if lang else 8.5),[-5.4,-2,3,7.1],[12.5,8,5.2,4.3])*s;wi=rad(i*30+38*t**1.5);u=V3([math.cos(wi),math.sin(wi),0]);v=V3([-math.sin(wi),math.cos(wi),0])*.42*s;k=V3([0,0,zt]);L.append(np.stack([u*ri-v+k,u*ra-v*.6+k,u*ra+v*.6+k,u*ri+v+k]))
        r.add(loft(np.array(L)).xf(A),'alu')
    return ti,td,ko,kd,c,r,E
def turbo_bau(B,s,farbe='rot'):
    p=P();b=B.bike;K=np.array(KRM[b],float);F=dict(schwalbe=(V3([-78.,199,228]),-1,150,1,250,-1),star=(V3([66.,207,268]),1,150,1,250,-1),sr50=(V3([-62.,214,216]),-1,150,1,140,-1),s51=(V3([-66.,200,258]),-1,150,1,250,-1),s50=(V3([-66.,200,258]),-1,150,1,250,-1),s51e=(V3([-66.,206,260]),-1,150,1,250,-1));o,g,wt,st,wk,sk=F['star' if b=='habicht' else b]
    if b=='sr50':s*=.86
    ti,td,ko,kd,c,r,E=lader(B,p,o,g,s,wt,st,wk,sk);ab=K[0];zu=K[3 if b=='sr50' else 4]
    # Zulauf: Stutzen vom Kruemmer oben, Flansch am Turbineneinlass; Ablauf zurueck in den Kruemmer
    f=ti;M=aim(td,(1,0,0));p.add(ext(rrect(40*s,34*s,6*s),-1,5,.8,[circle(2.2,10,(a*14.5*s,q*12*s)) for a in(-1,1) for q in(-1,1)],k=1).xf(M,f),'heiss');p.add(ext(rrect(40*s,34*s,6*s),5.3,10,.8,k=1).xf(M,f),'edelstahl')
    for a in(-1,1):
        for q in(-1,1):p+=bolt(4,typ='mutter').xf(M,f+M@V3([a*14.5*s,q*12*s,10.]))
    a0=f+td*9;rr_=11.5*s;kn=unit(V3([g*1.,.35,.1]));p.add(tube(spline([a0,a0+td*16,ab+kn*30+V3([0,0,3.]),ab+kn*13,ab],30),rr_,22),'heiss');p.add(tube([ab+kn*12,ab+kn*17],rr_+1.8,24),'heiss')
    e=E(-54);z=zu;d=unit(e-z);p.add(tube(spline([e+V3([g*4.,0,0]),e-V3([g*14.,0,0]),(e-V3([g*14.,0,0]))*.45+z*.55,z],26) if np.linalg.norm(e-z)>34 else np.array([e+V3([g*4.,0,0]),z]),13.*min(s,1),22),'heiss')
    # Halter zum Kurbelgehaeuse, Oelleitung
    q=E(0)+V3([0,0,17.*s]);p.add(tube([q-V3([0,0,2.]),q+V3([0,0,9.])],4.6*s,6),'messing')
    ziel={'schwalbe':V3([-40.,60.,330.]),'star':V3([72.,70.,330.]),'habicht':V3([72.,70.,330.]),'sr50':V3([-40.,-20.,270.])}.get(b,V3([-68.,78.,376.]));t=treff(B,V3([g*230.,ziel[1],ziel[2]]),(-g,0,0),['frame','zylinder__stock'] if False else ['frame'],ziel) if False else ziel
    W_=weg(B,q+V3([0,0,24.]),t,3.4,extra=(p,),info='Oel');p.add(tube(np.r_[[q+V3([0,0,6.])],W_],3.4,9,caps=None),'edelstahl')
    ziel={'schwalbe':V3([-22.,-52.,452.]),'star':V3([26.,-62.,440.]),'habicht':V3([26.,-62.,440.]),'sr50':V3([-24.,-190.,420.])}.get(b,V3([-26.,-60.,444.]))
    rs=min(13.*s,11.6);p.add(tube([ko-kd*10,ko+kd*3],10.4*s,20),'gefraest');klemme(p,ko-kd*2,kd,rs+.2);W_=weg(B,ko+kd*18,ziel,rs,ohne=('luftfilter__stock',),extra=(p,),h=10.,rand=125. if b in('star','habicht')+tuple(S5E) else 70.,info='Ladeluft');p.add(tube(np.r_[[ko-kd*7],W_],rs,18),farbe)
    B.an('frame',p);x=B.an('frame',r.xf(t=c),'__rad',o=c)
@vg('extra','ext_turbo',S5E,zu='s',farbe=['#1a3f9c',0.,.42])
def _(B):
    """Simson: kleiner Lader links neben dem Kruemmer, blauer Schlauch"""
    turbo_bau(B,.86)
@vg('extra','ext_turbo2',S5E,zu='s',farbe=['#9c1414',0.,.42])
def _(B):
    """Simson: grosser Lader, roter Schlauch"""
    turbo_bau(B,1.12)
@vg('extra','ext_turbo',farbe=['#1a3f9c',0.,.42])
def _(B):
    """kleiner Lader (Verdichterrad 34 mm) am Kruemmer: Turbine im Grauguss, Druckdose, Oelleitung, blauer Silikonschlauch zum Vergaser"""
    turbo_bau(B,.86)
@vg('extra','ext_turbo2',farbe=['#9c1414',0.,.42])
def _(B):
    """wie ext_turbo, groesseres Gehaeuse, roter Schlauch"""
    turbo_bau(B,1.06)
# ================================================================ Auspuff
@vg('auspuff','aus_reso2',ALLE+['s51e'])
def _(B):
    """Renn-Reso wie an der S51 (langtuning.de LTM85): Bauch aus Schuessen, langer polierter Topf. Weg und Halter kommen vom Moped"""
    A=__import__('moped_'+B.bike).ABGAS;b=A.w['reso2'];B.an('frame',SM.ltm(A,b,SM.ltm_form(b.l)));B.mk('fx_exhaust','frame',b.p(b.l+4),b.d(b.l))
# ================================================================ Sitzbaenke
BANK=dict(schwalbe=dict(v=-78.,h=-712.,H=-475.,boden=[(-740,742),(-712,724),(-660,716),(-200,725),(-140,741),(-78,766)],oben=[(-475,806),(-320,812),(-220,822),(-140,832),(-78,826)],w=[(-712,96),(-560,114),(-380,113),(-260,107),(-160,92),(-78,64)]),
    star=dict(v=-152.,h=-722.,H=-490.,boden=[(-740,690),(-700,679),(-260,679),(-200,695),(-152,722)],oben=[(-490,768),(-345,768),(-240,774),(-152,782)],w=[(-722,98),(-560,118),(-400,118),(-260,109),(-200,98),(-152,82)]),
    sr50=dict(v=-88.,h=-748.,H=-500.,boden=[(-760,662),(-748,658),(-700,640),(-640,626),(-560,620),(-470,610),(-300,630),(-88,664)],oben=[(-500,752),(-345,744),(-200,742),(-88,736)],w=[(-748,100),(-600,124),(-420,124),(-260,118),(-150,110),(-88,86)]))
BANK['habicht']=BANK['star']
def wurst(Y,W,U,O,m=34,n=2.9,ub=0.):
    """Koerper aus Querschnitten: bei y=Y halbe Breite W, Unterkante U, Oberkante O; n = wie eckig (2 = Ellipse)"""
    t=np.linspace(0,math.pi,m);c,s=np.cos(t),np.sin(t);x=np.sign(c)*np.abs(c)**(2/n);z=np.abs(s)**(2/n);R=[]
    for y,w,u,o in zip(Y,W,U,O):q=np.c_[w*x,np.full(m,y),u+(o-u)*z];R.append(np.r_[q,[[-w*.9,y,u-ub],[0,y,u-ub],[w*.9,y,u-ub]]])
    return loft(np.array(R)[:, ::-1])
def bank_hoecker(B,p):
    K=BANK[B.bike];I=lambda k,y:glatt(np.asarray(y,float),*np.array(K[k],float).T);v,h,H=K['v'],K['h'],K['H']
    Y=np.linspace(H-26,v,int((v-H+26)/5.2));e=np.clip((v-Y)/34.,0,1);rund=np.sqrt(np.clip(1-(1-e)**2,.02,1));u=I('boden',Y)+7;o=I('oben',Y);w=I('w',Y)*(.80+.20*rund);rip=np.where((Y>H+30)&(Y<v-60),np.abs(np.sin((Y-H)*math.pi/27.))**.6*4.6-4.6,0);mitte=(u+o)/2
    p.add(wurst(Y,w,mitte-(mitte-u)*rund,mitte+(o+rip-mitte)*rund),'sitz')
    for a in(-1,1):p.add(tube(np.c_[a*(w*.93)[2:-7],Y[2:-7],(u+(o-u)*.62)[2:-7]+0],1.6,6),'gummi') if False else None
    # Wanne: schwarze Kante unter dem Polster
    Yb=np.linspace(h+10,v-6,40);p.add(wurst(Yb,I('w',Yb)*np.interp(Yb,[v-40,v-6],[1.,.82])-3,I('boden',Yb)-1,I('boden',Yb)+11,m=14,n=6),'schwarz')
    # Hoecker aus lackiertem GFK: vorn steil mit Rueckenpolster, hinten flach auslaufend
    L=H-h;s=np.linspace(0,1,34);Yh=H-6-s*(L-6);top=I('oben',H)+66;end=I('boden',h)+34
    oh=end+(top-end)*np.clip(1-s**1.9,0,1)**.8;vr=np.sqrt(np.clip(1-(1-np.clip(s/.10,0,1))**2,.0,1));oh=I('boden',Yh)+(oh-I('boden',Yh))*(.86+.14*vr);wh=(I('w',Yh)+3)*(.955+.045*vr)*np.interp(s,[0,.6,.9,1],[1,1,.94,.80]);uh=I('boden',Yh)+3
    p.add(wurst(Yh[::-1],wh[::-1],uh[::-1],oh[::-1],m=46,n=2.6),'lack')
    r=.06;Yr=Yh[2];q=np.linspace(0,math.pi,40);ring=lambda k,d:np.c_[(wh[k]+d)*np.sign(np.cos(q))*np.abs(np.cos(q))**(2/2.6),np.full(40,Yh[k]),uh[k]+(oh[k]+d-uh[k])*np.sin(q)**(2/2.6)]
    p.add(tube(ring(0,1.2),2.6,10),'gummi')
    # Rueckenpolster
    U=np.linspace(0,1,9);b=I('w',H)*.70;zu,zo=I('oben',H)+4,top-12;pr=np.sqrt(np.clip(1-(U)**2,0,1));k=[]
    for a,f in zip(U,pr):k.append(rrect(2*(b-8*(1-f)),(zo-zu)-8*(1-f),16)) if False else k.append((rrect(2*b-14*(1-f),(zo-zu)-14*(1-f),16)))
    p.add(ext(rrect(2*b,zo-zu,18),0,20,7,k=4).xf(np.stack([V3([-1.,0,0]),V3([0,0,1.]),V3([0,1.,0])],1),(0,H-8,(zu+zo)/2)),'sitz')
    for g in(-1,1):
        for y in(H-34,h+58):
            D=[a[a2] for a,_,m in p.it if m=='lack' for a,a2 in[(a.V,a.T)]] if False else np.concatenate([g_.V[g_.T] for g_,m,_ in p.it if m=='lack'] or [g_.V[g_.T] for g_,_,m in p.it if m=='lack']);z=I('boden',y)+20;t=strahl(D,(g*300,y,z),(-g,0,0));p+=bolt(5,typ='inbus',washer=True).xf(aim((g,0,0)),t if t is not None else (g*I('w',y),y,z))
@vg('sitzbank','sit_hoecker')
def _(B):
    """Hoeckersitzbank: Polster mit Quernaehten, Hoecker aus GFK in Rahmenfarbe mit Kederrand und Rueckenpolster, schwarze Wanne"""
    p=P();bank_hoecker(B,p);B.an('frame',p)
# ================================================================ Rasten
def seiten():return [('l',-1),('r',1)]
def platte(B,s,g):
    """Trittbrett (Schwalbe, SR50): Serienbrett ohne Gummi, darauf ein Alublech mit gezogenen Zackenloechern, mit Senkschrauben befestigt"""
    k='fussrasten__stock__'+s;q=np.concatenate([d['V'][np.unique(d['T'])] for d in B.M[k].surf if d['mat']=='gummi']);x=np.abs(q[:,0]);D=dreiecke(B,[k] if B.bike=='schwalbe' else ['trittbrett_'+s],None if B.bike=='schwalbe' else ('lack',));y0,y1=q[:,1].min()+3,q[:,1].max()-3;p=P()
    if B.bike=='schwalbe':p+=P(*[(a,b,c) for a,b,c in kopie(B,k,{'gummi':None,'schwarz':None}).it])
    from shapely.geometry import MultiPoint,LineString as _LS
    U=MultiPoint(np.c_[x,q[:,1]]).convex_hull.buffer(-12).buffer(9,quad_segs=8);L=[]                                  # Umriss = Gummimatte, etwas kleiner
    for y in np.linspace(y0,y1,28):
        a=U.intersection(_LS([(0,y),(400,y)]))
        if not a.is_empty:L.append((y,a.bounds[0],a.bounds[2]))
    L=np.array(L);top=lambda a,y:(lambda t:q[:,2].max() if t is None else t[2])(strahl(D,(g*a,y,600.),(0,0,-1)))
    m=[(a,y,top(a,y)) for y in np.linspace(y0+25,y1-25,7) for a in np.linspace(*[np.interp(y,L[:,0],L[:,i])+o for i,o in((1,14),(2,-14))],3)];m=np.array(m);k_=np.linalg.lstsq(np.c_[m[:,1],np.ones(len(m))],m[:,2],rcond=None)[0];rest=m[:,2]-np.c_[m[:,1],np.ones(len(m))]@k_;hub=np.percentile(rest,90)+(.4 if B.bike=='schwalbe' else .6);n=unit(V3([0,-k_[0],1.]));R=np.stack([V3([1.,0,0]),np.cross(n,V3([1.,0,0])),n],1);o=V3([0,0,k_[1]+hub]);auf=lambda a,y:o+V3([g*a,y,k_[0]*y])
    ys=np.arange(y0+16,y1-10,30.);loch=[]
    for i,y in enumerate(ys):
        a0,a1=np.interp(y,L[:,0],L[:,1])+15,np.interp(y,L[:,0],L[:,2])-15;c=max(2,int((a1-a0)/28)+1);A_=np.linspace(a0,a1,c) if i%2==0 else (np.linspace(a0,a1,c)[:-1]+np.linspace(a0,a1,c)[1:])/2
        for a in A_:
            if U.buffer(-11).contains(_PT(a,y)):loch.append((a,y))
    ecken=[(a,y) for y in(ys[0]+13,ys[-1]-13) for a in(np.interp(y,L[:,0],L[:,1])+10,np.interp(y,L[:,0],L[:,2])-10)]
    f=1/R[1,1];um=V3(U.exterior.coords)[:-1]*[g,f];loch=[l for l in loch if all(math.hypot(l[0]-e[0],l[1]-e[1])>15 for e in ecken)]
    p.add(ext(ccw(um),0,2.6,.7,[circle(5.6,9,(g*a,y*f)) for a,y in loch],k=1).xf(R,o),'rot')
    for a,y in loch:
        w=-np.linspace(0,2*math.pi,18,endpoint=False);zack=np.where(np.arange(18)%3==0,2.6,1.1);ring=np.stack([np.stack([r*np.cos(w),r*np.sin(w),np.full(18,z)+(zack if h else 0)],1) for r,z,h in((8.2,2.5,0),(6.7,4.0,1),(5.6,4.0,1),(5.4,.2,0))]);G=grid(np.concatenate([ring,ring[:,:1]],1));p.add(G.xf(R,auf(a,y)),'rot')
    for a,y in ecken:p.add(rev([(0,2.6),(4.6,2.6),(4.3,3.6),(2.2,3.6),(2.0,2.9),(0,2.9)],16).xf(R,auf(a,y)),'schraube')
    return p
def rillen(L,r,x0,m,kappe,R,o,farbe):
    """runde Raste mit Rillen, Bund und Kappe; L = Laenge ab x0"""
    p=P();q=[(0,x0),(r-3,x0),(r-.6,x0+1.5)];n=int((L-10)/8.4)
    for i in range(n):z=x0+3+i*(L-8)/n;w=(L-8)/n;q+=[(r,z),(r,z+w*.64),(r-1.7,z+w*.74),(r-1.7,z+w*.92)]
    q+=[(r,x0+L-4),(r,x0+L),(0,x0+L)];p.add(rev(q,36).xf(R,o),m);e=x0+L;p.add(rev([(0,e),(r+.6,e),(r+1,e+1),(r+1,e+6),(r-1.4,e+8.6),(5,e+8.6),(4,e+7.4),(0,e+7.4)],36).xf(R,o),kappe);return p
def raendel(L):return gummi_rohr(L,lambda a,q:9.8+.9*np.clip(np.sin(a*10+q*.8)*1.6,-1,1)*np.clip(np.sin(a*10-q*.8)*1.6,-1,1),None,56,2.,m='gefraest')
def alu_raste(B,s,g,L=86.):
    """Star, Habicht: gefraeste Raste mit Zackenreihe, Laengsnut und Klappgelenk auf dem Serienbolzen"""
    o=B.ort('fussrasten__stock__'+s);o=o+V3([g*4.,0,0]);R=np.diag([g*1.,g*1.,1.]);p=P();Q=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float);n=int(L/7);u=[(14.,-9.),(20,-11.),(16+L,-11.),(19+L,-8.),(19+L,10.5)]
    for i in range(n):x=17+L-i*7.;u+=[(x-1.2,12.),(x-3.4,7.4),(x-5.8,7.4)]
    u+=[(14.,10.)];p.add(ext(ccw(u),-12,12,1.,[rrect(L-26,8,3.6,c=(18+L/2,-1.5))],k=1).xf(Q).xf(R,o),'rot')
    p.add(ext(ccw(fillet([(-9,-9),(20,-9),(20,9),(-9,9)],8,18,True)),-9,9,1.,k=1).xf(Q).xf(R,o),'gefraest');p+=bolt(8).xf(aim((0,1,0)),o+V3([0,9.4,0]));p.add(rev([(0,-14),(9,-14),(9,-6),(0,-6)],22).xf(aim((g,0,0)),o),'stahl');return p
@vg('fussrasten','fus_alu',farbe=['#c9ccd0',.85,.34],mit=[])
def _(B):
    """Star, Habicht: gefraeste Alurasten. Schwalbe, SR50 haben Trittbretter: dort Alubleche mit Zackenloechern statt der Gummimatten"""
    for s,g in seiten():B.an('frame',platte(B,s,g) if B.bike in('schwalbe','sr50') else alu_raste(B,s,g),'__'+s)
@vg('fussrasten','fus_renn',farbe=['#141416',.6,.4],zu='b',m=['schwalbe','sr50'],mit=['fussrasten__stock__l','fussrasten__stock__r'])
def _(B):
    """Trittbrett bleibt; hinten steht ein gefraester Bock mit geraendeltem Zapfen darauf, die Fuesse stehen hoeher und weiter hinten"""
    sw=B.bike=='schwalbe'
    for s,g in seiten():
        F=B.ort('ik_foot_'+s);xi=g*(188. if sw else 143.);y=-34. if sw else 0.;D=dreiecke(B,['fussrasten__stock__'+s]+([] if sw else ['trittbrett_'+s]));t=lambda a,b:(lambda v:300. if v is None else v[2])(strahl(D,(a,b,520.),(0,0,-1)))
        z0=max(t(xi+g*x,y+w) for x in(4,12,24,34) for w in(-32,-16,0,16,32))+1.2;k=(t(xi+g*20,y+40)-t(xi+g*20,y-40))/80.;k=float(np.clip(k,-.2,.2));p=P();zt=z0+54
        p.add(ext(rrect(38,78,7,c=(0,0)),-2.6,2.6,.9,k=1).xf(t=(xi+g*19,y,z0+1.4)),'rot')
        for w in(-29,29):
            for x in(11,28):p+=bolt(6,typ='inbus').xf(t=(xi+g*x,y+w,z0+4.2))
        u=ccw(fillet([(-37,z0+2),(37,z0+2),(17,zt+8),(9,zt+17),(-9,zt+17),(-17,zt+8)],[3,3,10,8,8,10],30,True));lo=ccw(fillet([(-17,z0+15),(17,z0+15),(6,zt-20),(-6,zt-20)],[4,4,3,3],16,True));M=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1);p.add(ext(u,-3.5,3.5,1.,[lo],k=1).xf(M,(xi,y,0)),'rot')
        R=aim((g,0,0),(0,0,1));z=V3([xi,y,zt]);L=52. if sw else 66.;p.add(rev([(0,3),(14,3),(15,4),(15,9),(12.4,11.6),(0,11.6)],30).xf(R,z),'rot');p+=raendel(L).xf(R,z+V3([g*11,0,0]));p.add(rev([(0,0),(13,0),(13.6,1),(13.6,5),(11,8),(0,9)],30).xf(R,z+V3([g*(11+L),0,0])),'rot');p+=bolt(8,typ='inbus').xf(aim((-g,0,0)),z-V3([g*3.8,0,0]));B.an('frame',p,'__'+s)
        B.N.append(Node('ik_foot_%s__fus_renn'%s,B.M['ik_foot_'+s].parent,V3([z[0]+g*(11+L*.5),y+2,zt+12]),B.M['ik_foot_'+s].R))
@vg('fussrasten','fus_renn',farbe=['#141416',.6,.4],m=['star','habicht'])
def _(B):
    """gefraeste Platte vom Serienbolzen nach hinten oben mit geraendeltem Zapfen; die Fuesse stehen mit"""
    d=V3([0,-62,40.])
    for s,g in seiten():
        o=B.ort('fussrasten__stock__'+s);x=g*8.;M=np.stack([(0,-1.,0),(0,0,1.),(-1.,0,0)],1);u=ccw(fillet([(-15,-15),(14,-16),(76,24),(78,50),(58,58),(-8,17)],[13,12,14,14,14,13],36,True));lo=ccw(fillet([(16,2),(24,1),(46,17),(44,29),(36,29)],[4,4,5,5,5],20,True));p=P();p.add(ext(u,-4,4,1.1,[lo],k=2).xf(M,o+V3([x,0,0])),'rot')
        p+=bolt(10,typ='inbus').xf(aim((g,0,0)),o+V3([x+g*4.2,0,0]));p.add(rev([(0,-14),(9,-14),(9,6),(0,6)],24).xf(aim((g,0,0)),o),'stahl');z=o+d+V3([x,0,0]);R=aim((g,0,0),(0,0,1));p.add(rev([(0,4),(15,4),(15.6,5),(15.6,12),(13,14.5),(0,14.5)],30).xf(R,z),'rot');p+=raendel(66.).xf(R,z+V3([g*14,0,0]));p.add(rev([(0,0),(13.4,0),(14,1),(14,5),(11.5,8),(0,9)],30).xf(R,z+V3([g*80,0,0])),'rot');B.an('frame',p,'__'+s);m=B.M['ik_foot_'+s];B.N.append(Node('ik_foot_%s__fus_renn'%s,m.parent,m.o+d,m.R))
@vg('fussrasten','fus_sozius',mit=['fussrasten__stock__l','fussrasten__stock__r'],farbe=['#b01216',.8,.28],aus=['fussraster_'])
def _(B):
    """Soziusrasten ausgeklappt: Gummi mit Rillen, eloxierte Kappe und Gelenk am Serienhalter"""
    X=dict(schwalbe=(131,-464,268),star=(103,-452,283),habicht=(126,-454,277),sr50=(113,-432,300))[B.bike]
    for s,g in seiten():
        o=V3([g*X[0],X[1],X[2]]);R=aim((g,0,0),(0,0,1));p=P();p.add(ext(ccw(fillet([(-11,-11),(11,-11),(11,11),(-11,11)],3,14,True)),-10,12,1.2,k=2).xf(R,o),'rot');p+=bolt(8).xf(aim((0,1,0)),o+V3([0,11.4,0]));p+=rillen(84.,13.8,12.,'gummi','rot',R,o,None);B.an('swingarm' if B.bike=='star' else 'frame',p,'__s'+s)
# ================================================================ Reifen und Felgen: 16 Zoll wie an der S51 (gleiche Felge, gleiche Nabe), SR50 mit 12 Zoll
import teile_zub_sm as SM,moped_lib as ML
VO3=['schwalbe','star','habicht']
def wie_s51(id_):
    """Teil der S51 an den Achsen und am Motor dieses Mopeds bauen (Rad, Vergaser und Zylinder sind bei Simson gleich)"""
    def f(B):
        a=SM.AF,SM.AR,SM.S5.EN,SM.reifen;SM.AF,SM.AR=B.ort('wheel_f'),B.ort('wheel_r');SM.S5.EN=V3(a[2])+EN_[B.bike];z=B.bike=='sr50'
        if z:SM.reifen=lambda *q,**k:a[3](*q[:4],(q[4][0],{'S':'SLICK  100/85 - 12','8':'100/80 - 12   M/C 53 P'}.get(q[4][1][0],'3.00 - 12   47 J')),*q[5:],**k)
        try:TEILE[id_]['f'](B)
        finally:SM.AF,SM.AR,SM.S5.EN,SM.reifen=a
        rad_=id_[:3]=='rei' or z and id_[:3]=='fel'
        for n in B.N if rad_ else []:                                            # 12 Zoll: Wulst auf 156,5, Lauflaeche auf 235; hinten nie breiter als der Serienreifen (Kettenschlaeuche)
            h=n.name.endswith('__h');c=B.ort('wheel_r' if h else 'wheel_f');I=[];w=max(np.abs(g.V[:,0]).max() for g,m,b in n.p.it);kx=1.06 if z else 1.
            if h and id_[:3]=='rei':kx=min(kx,(41.7 if z else 40.)/w)
            if id_[:3]=='fel':kx=33.4/24.6
            for g,m,b in n.p.it:
                V=g.V.copy();q=V-c;r=np.maximum(np.hypot(q[:,1],q[:,2]),1.);s=1. if not z else (156.5+(r-206.)*78.5/69.)/r if id_[:3]=='rei' else (94.5+(r-82.2)*68.5/135.6)/r;V[:,0]=c[0]+q[:,0]*kx;V[:,1:]=c[1:]+q[:,1:]*np.reshape(s*np.ones(len(V)),(-1,1));I.append((Geo(V,g.T,g.UV),m,b))
            n.p.it=I
    f.__doc__=TEILE[id_]['f'].__doc__;return f
EN_=dict(schwalbe=V3([0,26,9.]),star=V3([0,12,8.]),habicht=V3([0,12,8.]),sr50=V3([0,-124,-55.]))
for _i in('rei_drift','rei_spar','rei_sport','rei_regen','rei_semi','rei_slick','rei_enduro','rei_cross'):vg('reifen',_i,ALLE)(wie_s51(_i))
for _i in('rei_k55','rei_80'):vg('reifen',_i,VO3)(wie_s51(_i))
for _i in('fel_breit','fel_carbon'):vg('felgen',_i,VO3)(wie_s51(_i))
@vg('felgen','fel_carbon',['sr50'],zu='5')
def _(B):
    """12-Zoll-Carbonrad: fuenf Doppelspeichen, tiefes Bett, gefraester Ring um die Bremsnabe"""
    p=P();a,F=RAD.speichen(5,102.,146.,12.,8.,versatz=16.,rk=6.,nabe=105.,ring=150.,innen=93.6);H=lambda r:np.interp(r,[93,106,118,135,150],[31,30,24.,19.,20.]);p.add(RAD.guss(a,F,H,3.,(18.,18.),7.),'carbon')
    f=9.8;pf=[(150,26.3),(158.,27.4),(159.,28.2),(161.2,28.8),(162.6,30.),(163,31.6),(162,33.),(160.2,33.4),(158.4,32.7),(156.8,31.3),(153.8,30.3),(150.6,29.7),(148.4,28.),(146.6,25.),(145.,21.),(142.4,17.),(141.2,14.),(140.2,8.),(139.6,0)]
    p.add(rev([(pf[0][0],-pf[0][1])]+pf+[(r,-w) for r,w in pf[-2:0:-1]],72,closed_prof=True),'carbon')
    for g in(-1,1):q=[(93.4,g*30.),(93.4,g*34.2),(94.4,g*35.2),(103.6,g*35.2),(105.,g*33.8),(105.,g*30.)];p.add(rev(q[::-g],72,closed_prof=True),'gefraest')
    for i in range(5):t=2*math.pi*(i+.5)/5;p+=P(*bolt(6,10,5,typ='inbus',m='titan').xf(aim((0,0,-1)),(99.*math.cos(t),99.*math.sin(t),-35.2)).it)
    p+=ML.valve(360/5*1.5,137.)
    for e,s in(('wheel_f','__v'),('wheel_r','__h')):B.an(e,p.xf(RAD.AX,B.ort(e)),s)
# ================================================================ Federbeine hinten: Rahmen x = nach aussen, z = von der Schwinge (0) hoch zum Rahmen (L)
FBX=dict(schwalbe=88.,star=100.,habicht=100.,sr50=122.)
def auge(p,z,m):
    X=aim((1,0,0),(0,0,1));p.add(rev([(9.8,-10.6),(13.2,-10.6),(14.,-9.8),(14.,9.8),(13.2,10.6),(9.8,10.6)],34,closed_prof=True).xf(X,(0,0,z)),m);p.add(rev([(5.,-13.),(9.4,-13.),(10.,-11.6),(10.,11.6),(9.4,13.),(5.,13.)],26,closed_prof=True).xf(X,(0,0,z)),'gummi')
    p+=bolt(10,17,7.).xf(X,(13.,0,z));p.add(rev([(0,12.6),(9.4,12.6),(9.4,14.4),(0,14.4)][::-1],22).flip().xf(aim((-1,0,0)),(0,0,z)),'schraube')
def nutring(p,z,h,r,m,n=6,ri=15.):
    """Stellring mit Nuten fuer den Hakenschluessel"""
    a=np.linspace(0,2*math.pi,n*8,endpoint=False);R=np.where((np.arange(n*8)%8)<2,r-2.4,r);p.add(ext(np.stack([R*np.cos(a),R*np.sin(a)],1),z,z+h,.7,[circle(ri,30)],k=2),m)
def dreh_(q,m,n=44,r=.8):return (lathe(q,n,r),m,None)
def federbein(B,art):
    k=[B.M['daempfer__stock'+q] for q in('','__u','__f')];T,U=k[0].o,k[1].o;L=float(np.linalg.norm(T-U));z_=unit(T-U);M=np.stack([V3([1.,0,0]),np.cross(z_,(1.,0,0)),z_],1);o,u,f=P(),P(),P();ts=L-27.;te=64.
    if art=='sport':                                                                # Chromkoerper, offene rote Feder, Stellring mit Stufen
        auge(o,L,'chrom');auge(u,0,'chrom');o+=P(dreh_([(0,L-12),(11,L-12),(13,L-14),(22.6,L-17),(24.2,L-19),(24.2,L-26),(22.8,L-27.6),(0,L-27.6)][::-1],'chrom'))
        u+=P(dreh_([(0,12),(13,12),(14.6,14),(14.6,te-15),(17.4,te-14),(17.4,te-8),(14.6,te-7),(14.6,L-118),(12.4,L-114),(0,L-114)],'chrom'));nutring(u,te-9.4,9.,23.6,'schwarz',8)
        f.add(spring((0,0,te),(0,0,ts),19.3,3.5,8.2,8,20),'rot')
    elif art=='tief':                                                               # kurze Chromfeder unter der Kappe, langer schwarzer Koerper
        te=L*.42;auge(o,L,'schwarz');auge(u,0,'schwarz');o+=P(dreh_([(0,L-12),(12,L-12),(21,L-15),(24.4,L-19),(24.4,L-66),(23.,L-67.4),(22.,L-66),(22.,L-26),(0,L-26)][::-1],'schwarz'));o.add(rev([(24.3,L-61.),(24.9,L-60.4),(24.9,L-56.6),(24.3,L-56.)],44),'chrom')
        u+=P(dreh_([(0,12),(14,12),(17.2,15),(17.2,te-14),(24.2,te-10),(24.6,te-8),(24.6,te-2),(23.4,te-.6),(0,te-.6)],'schwarz'));u.add(rev([(24.5,te-6.4),(25.,te-6.),(25.,te-3.6),(24.5,te-3.2)],44),'chrom');u+=P(dreh_([(0,te-2),(14.6,te-2),(14.6,L-112),(0,L-110)],'schwarz'))
        f.add(spring((0,0,te-.4),(0,0,L-28),18.2,3.7,7.2,8,20),'chrom')
    elif art=='offroad':                                                            # lange Feder aus zwei Teilen mit Zwischenring, schwarzer Koerper, Faltenbalg ueber der Stange
        te=50.;zm=te+(ts-te)*.60;auge(o,L,'gefraest');auge(u,0,'gefraest');o+=P(dreh_([(0,L-12),(12,L-12),(22,L-16),(24.4,L-18),(24.4,L-25.6),(23.4,L-27),(0,L-27)][::-1],'gefraest'))
        u+=P(dreh_([(0,12),(13,12),(14.4,14),(14.4,L-128),(12.6,L-125),(0,L-125)],'schwarz'));nutring(u,te-15.,6.6,23.4,'gefraest');nutring(u,te-7.6,7.4,24.,'gefraest')
        for i in range(5):u.add(rev([(14.2,te+3+i*2.6),(15.2,te+4.+i*2.6),(14.2,te+5.+i*2.6)],30),'schwarz')
        f.add(spring((0,0,te),(0,0,zm-2.6),19.4,3.6,6.4,8,20),'rot');f.add(spring((0,0,zm+2.6),(0,0,ts),19.4,3.3,5.2,8,20),'rot');f.add(rev([(15.6,zm-3),(23.6,zm-3),(24.2,zm-2.2),(24.2,zm+2.2),(23.6,zm+3),(15.6,zm+3)],40,closed_prof=True),'schwarz')
        a=[(15.4 if i%2 else 12.4,L-120+i*5.2) for i in range(int(82/5.2))];o.add(rev(a+[(11.,a[-1][1]+3)],34),'gummi')
    elif art=='luft':                                                               # zwei Luftwulste aus Gummi zwischen Alutellern, Ventil am oberen Teller
        te=L*.36;zm=(te+ts)/2;auge(o,L,'gefraest');auge(u,0,'gefraest');o+=P(dreh_([(0,L-12),(12,L-12),(21.4,L-15),(22.4,L-17),(22.4,L-25.6),(21.4,L-27),(0,L-27)][::-1],'gefraest'))
        u+=P(dreh_([(0,12),(13,12),(16.6,16),(16.6,te-18),(21.4,te-13),(22.4,te-11),(22.4,te-1.4),(21.4,te),(0,te)],'schwarz'));u.add(rev([(22.3,te-8.6),(22.9,te-8.),(22.9,te-3.6),(22.3,te-3.)],44),'chrom')
        w=[];h=(ts-te)/2
        for j in range(2):
            t=np.linspace(-1,1,17);w+=[(17.4+7.6*math.sqrt(max(1-(abs(x))**2.6,0)),te+h*j+h*(x+1)/2) for x in t[(1 if j else 0):]]
        f.add(rev([(15.,te)]+w+[(15.,ts)],46),'gummi');f.add(rev([(16.4,zm-3.6),(19.6,zm-3.6),(20.2,zm-3),(20.2,zm+3),(19.6,zm+3.6),(16.4,zm+3.6)],44,closed_prof=True),'gefraest')
        d=unit((0,-1,.35));q=V3([0,-21.5,L-21.]);o.add(rev([(4.6,-2),(4.6,3),(3.1,3.6),(3.1,10),(4.2,10.4),(4.2,16.4),(3.4,17.4),(0,17.4)],18).xf(aim(d),q),'messing')
    else:                                                                           # Gasdruck: Ausgleichsbehaelter an der oberen Bruecke, Gewindekoerper, schwarze Feder
        te=72.;auge(o,L,'gefraest');auge(u,0,'gefraest');s=-1.;b=V3([0,s*41.,0]);z0,z1=L-112,L-14
        o.add(ext(ccw(np.concatenate([V3([(24.4*math.cos(t),-s*24.4*math.sin(t)) for t in np.linspace(0,math.pi,15)]),V3([(16.2*math.cos(t),s*41.+s*16.2*math.sin(t)) for t in np.linspace(math.pi,0,13)])])),L-27.,L-14,1.6,k=2),'gefraest');o+=P(dreh_([(0,L-10),(12,L-10),(13,L-14.4),(0,L-14.4)][::-1],'gefraest'))
        o+=P(*[(g.xf(t=b),m,q) for g,m,q in P(dreh_([(0,z0),(11,z0),(14.4,z0+3),(14.4,L-26.8),(0,L-26.8)],'rot'),dreh_([(0,L-14.2),(12.6,L-14.2),(12.6,L-10.4),(11.4,L-9.2),(0,L-9.2)],'schwarz')).it]);o.add(rev([(14.3,z0+16),(14.9,z0+16.6),(14.9,z0+20.4),(14.3,z0+21)],40).xf(t=b),'schwarz')
        o.add(rev([(4.,0),(4.,5),(2.8,5.6),(2.8,8.6),(0,8.6)],16).xf(aim((0,0,-1)),b+[0,0,z0+.2]),'messing');o+=bolt(5,typ='inbus',washer=False).xf(t=(0,s*22.5,L-14))
        u+=P(dreh_([(0,12),(13,12),(16.4,15),(16.4,L-122),(14.,L-118),(0,L-118)],'gefraest'))
        for i in range(int((te-24)/3.2)):u.add(rev([(16.2,22+i*3.2),(17.3,23.4+i*3.2),(16.2,24.8+i*3.2)],34),'gefraest')
        nutring(u,te-16.4,7.2,23.4,'rot',8,16.4);nutring(u,te-8.4,8.2,24.2,'rot',8,16.4);f.add(spring((0,0,te),(0,0,ts),19.6,3.6,8.,8,20),'schwarz')
    o.add(tube([(0,0,L-20),(0,0,L*.34)],6.,16),'chrom')
    def zwei(p):q=p.xf(M,U+V3([FBX[B.bike],0,0]));return q+q.mir()
    nm=B.pre;B.an('frame',zwei(o),o=T,R=k[0].R);B.unter(nm,zwei(u),nm+'__u',U,k[1].R);top=ts if art!='tief' else L-28;B.unter(nm,zwei(f),nm+'__f',U+z_*top,k[2].R)
for _i,_a,_f in(('dae_tief','tief',None),('dae_sport','sport',['#b3131a',0.,.32]),('dae_offroad','offroad',['#e0a800',0.,.34]),('dae_luft','luft',None),('dae_gas','gas',['#1f4fb4',.8,.3])):vg('daempfer',_i,ALLE,**(dict(farbe=_f) if _f else {}))(lambda B,a=_a:federbein(B,a))
# ================================================================ Vorderschwinge (Schwalbe, Star, Habicht): Lager (298,252), Dämpferauge (506,294), Achse (600,270), Arme bei |x| = 61
def naht_(Q,r=1.5,m='edelstahl'):return SM.raupe_k(Q,r,m)
def schwinge_v(B,art):
    BF=lambda y,z:V3([y,z]);u=P();n='gabel__stock__u'
    if art=='sport':                                                                # Serienform aus dickem Rohr, blank, mit angeschweisstem Unterzug und Knotenblechen
        u+=kopie(B,n,{'schwarz':'edelstahl','lack':'edelstahl'});q=P();w=[(61,313,240),(61,338,222),(61,400,211),(61,462,220),(61,492,246)]
        q.add(tube(w,6.4,14,fil=[0,26,60,30,0],step=9),'edelstahl')
        for y,h in((338,24),(462,26)):
            o=fillet([(y-21,h_:=(243 if y<400 else 249)),(y+21,h_+1),(y+(9 if y<400 else -9)+6,h_-h),(y+(9 if y<400 else -9)-6,h_-h)],[2,2,4,4],20,True);q.add(ext(ccw(o),59.4,62.6,.7,[circle(4.6,16,(y+(3 if y<400 else -3),h_-9.5))]).xf(YZ),'edelstahl')
        q+=naht_([(61+11*math.sin(t),313+2.5*math.cos(t),244-3*math.cos(t)) for t in np.linspace(-1.2,1.2,12)]);q+=naht_([(61+10*math.sin(t),491+3*math.cos(t),249.5-3*math.cos(t)) for t in np.linspace(-1.2,1.2,12)])
        for x in(58.4,63.6):q+=naht_([(x,319,243.5),(x,358,245)],1.3);q+=naht_([(x,442,249),(x,482,251.5)],1.3)
        for g in(-1,1):q+=naht_([(61+g*18.5,y,274.5+(y-480)*.02) for y in(478,500,522)],1.4) 
        u+=q+q.mir()
        B.an('steer',kopie(B,'gabel__stock__o'),'__o')
    else:                                                                           # aus dem Vollen gefraeste Arme mit Taschen, blaue Gasdruck-Daempfer
        q=P();c=lambda o,r,a0,a1,n=12:[(o[0]+r*math.cos(rad(a)),o[1]+r*math.sin(rad(a))) for a in np.linspace(a0,a1,n)]
        um=ccw(V3(c((298,252),14.5,100,262)+[(326,238),(420,232),(520,238),(572,250)]+c((600,270),19,-70,110,14)+[(566,290),(534,284),(470,280),(380,274),(326,271)]))
        t1=fillet([(334,245),(402,241),(402,265),(334,262)],6,20,True);t2=fillet([(414,241),(470,243),(470,269),(414,266)],6,20,True);t3=fillet([(482,245),(552,252),(562,276),(482,271)],7,20,True)
        q.add(ext(um,53.,69.,1.8,[ccw(t1),ccw(t2),ccw(t3),circle(6.2,20,(298,252)),circle(6.2,20,(600,270))],k=2).xf(YZ),'gefraest');q.add(ext(um,59.,63.,0.,[circle(6.4,20,(298,252)),circle(6.4,20,(600,270))]).xf(YZ),'gefraest')
        k=ccw(V3([(484,272),(528,276)]+c((506,294),14,-8,188)))
        for x in(40.,77.4):q.add(ext(k,x,x+4.6,1.,[circle(5.2,18,(506,294))]).xf(YZ),'gefraest')
        q.add(ext(fillet([(41,470),(81,470),(81,540),(41,540)],8,20,True),268.,275.4,1.2).xf(),'gefraest')
        for y,z in((474,277),(536,277)):q+=bolt(5,typ='inbus',washer=False).xf(t=(47.,y,275.4));q+=bolt(5,typ='inbus',washer=False).xf(t=(75.,y,275.4))
        X=aim((1,0,0));q+=bolt(8,14,5.4).xf(X,(82.,506,294));q+=bolt(8,14,6,typ='mutter',ueber=2).xf(aim((-1,0,0)),(40.,506,294));q+=bolt(12,19,9,typ='mutter',ueber=5).xf(X,(69.,600,270));q.add(tube([(20,600,270),(54,600,270)],6.,16),'stahl')
        u+=q+q.mir();u.add(tube([(-54,298,252),(54,298,252)],9.4,18),'gefraest')
        B.an('steer',kopie(B,'gabel__stock__o',{'schwarz':'gefraest','chrom':'gefraest'}),'__o')
        for s,g in seiten():
            T,U=B.ort('daempfer_f__'+s),B.ort('daempfer_f__'+s+'__u');d=unit(U-T);M=aim(d,(1,0,0));p=P(dreh_([(19.6,16),(21.2,17),(21.2,176),(20.,178.4),(19.4,178.4)],'rot'))
            for i in range(9):p.add(rev([(21.1,122+i*5.2),(22.3,123.2+i*5.2),(22.3,125.+i*5.2),(21.1,126.2+i*5.2)],44),'rot')
            p.add(rev([(21.1,108),(21.7,108.6),(21.7,114.4),(21.1,115)],44),'chrom');B.an('daempfer_f__'+s,p.xf(M,T),'__h'+s)
    B.an('swing_f',u,'__u')
vg('gabel','gab_ssport',VO3)(lambda B:schwinge_v(B,'sport'))
vg('gabel','gab_sgas',VO3,farbe=['#1f4fb4',.8,.3])(lambda B:schwinge_v(B,'gas'))
# ================================================================ SR50: Telegabel (Gleitrohr bis 292, Schelle bei 246, untere Bruecke bei 540)
def gabel5(B,art):
    G5=__import__('moped_sr50');fk5=G5.fk;ZT=292.;o=P();q=P();rohr=lambda m,a=130.:SM.paar(P((rev([(16.,a),(16.,711.)],36),m,None),(rev([(16.,711),(16.8,711.4),(16.8,716),(14,718),(0,718)],32),'chrom',None)))
    if art=='tief':                                                                 # schwarze Tauchrohre, kurze Baelge: man sieht viel blankes Standrohr
        o=rohr('chrom');u=P()
        for g,m,b in ML.fork_lowers('stock',ZT,G5.CZ).it:
            if m!='gummi':u.add(g,'schwarz' if m==ML.GABEL else m,b)
        for s in(1,-1):u.add(rev([(9.6,40),(15.5,41),(15.5,46),(9.6,47)],26).xf(aim((s,0,0))),'gummi')
        u+=SM.paar(SM.faltenbalg(ZT+12,ZT+78,20.6,16.1,27.,5));o+=SM.paar(P((rev(fillet([(16.05,520),(22.5,520),(24.,523),(24.,536),(16.05,536)],[0,1.5,1.5,1,0],14),38),'schwarz',None)))
    elif art=='sport':                                                              # goldene Standrohre, glatte schwarze Gleitrohre, Staubkappen
        o=rohr('messing');SM.fuss(q,'schwarz',ZT);q.add(rev(fillet([(20.6,24),(20.5,70),(20.2,90),(20.2,ZT-26),(22.4,ZT-20),(24.6,ZT-16),(24.6,ZT+6),(23.4,ZT+9),(16.4,ZT+10)],[0,0,0,2,2,2,1.5,1,0],20),44),'schwarz')
        q.add(rev([(24.55,ZT-8),(25.4,ZT-7.4),(25.4,ZT-4.6),(24.55,ZT-4)],44),'gefraest');q.add(rev(fillet([(22.6,ZT+9),(23.2,ZT+18),(20.4,ZT+24),(18.4,ZT+30),(16.1,ZT+30.6)],[0,2,2,1,0],14),36),'gummi')
        for z in(92,150):q.add(tube([(0,-17,z),(0,-28,z)],7.6,18,bev=1.2),'schwarz');q.add(rev([(4.4,.2),(4.4,-3),(0,-3)],14).xf(aim((0,-1,0)),(0,-28,z)),'bruenier')
        u=SM.paar(q);SM.achse(u);SM.kotschelle(u,'schwarz',20.,G5.CZ)
        o+=SM.paar(P((rev(fillet([(16.05,522),(21.6,522),(22.6,524),(22.6,536),(16.05,536)],[0,1.2,1.2,1,0],14),38),'schwarz',None)))
    else:                                                                           # Upside-Down: dicke goldene Aussenrohre bis unter die Bruecke, schlanke blanke Gleitrohre
        a=P();a.add(rev(fillet([(17.4,366),(24.4,366),(26.4,369),(26.4,392),(24.6,395),(24.6,535),(23.2,537),(16.05,537)],[0,1.5,1.5,1.5,1.5,1.2,.8,0],20),48),'rot')
        for z in(374,380,386):a.add(rev([(26.35,z-1),(26.9,z),(26.35,z+1)],44),'rot')
        a.add(rev(fillet([(18.1,353),(21,354),(24.2,357),(24.2,366)],[0,2,2,0],12),40),'gummi');a.add(rev([(16.,537),(16.,711)],36),'chrom');a.add(rev([(16.,711),(16.8,711.4),(16.8,716),(14,718),(0,718)],32),'chrom')
        o=SM.paar(a);SM.fuss(q,'schwarz',ZT);q.add(rev(fillet([(20.6,24),(20.6,50),(20.2,54),(20.2,93),(19.4,95),(17.9,95.4)],[0,2,2,1.5,1,0],16),44),'schwarz');q.add(rev([(17.9,86),(17.9,360)],40),'edelstahl');q.add(lathe([(17.9,138),(22.,138),(22.,162),(17.9,162)],40,1.),'schwarz')
        u=SM.paar(q);SM.achse(u);SM.kotschelle(u,'schwarz',17.9,G5.CZ)
    B.an('steer',fk5(o),'__o');B.an('fork_lower',fk5(u),'__u')
vg('gabel','gab_tief',['sr50'],zu='5')(lambda B:gabel5(B,'tief'))
vg('gabel','gab_sport',['sr50'],zu='5')(lambda B:gabel5(B,'sport'))
vg('gabel','gab_usd',['sr50'],zu='5',farbe=['#c08a24',.9,.26])(lambda B:gabel5(B,'usd'))
# ================================================================ Lenker, Hebel, Griffe: Hebel gleich gross wie an der S51, Lage aus den Serienhebeln dieses Mopeds
import teile_zub_sr as SR
_HB={}
def hebellage(b):
    """Drehung und Versatz der Serienhebel gegenueber der S51 (gleiche Netze, Punkt fuer Punkt)"""
    if b not in _HB:
        from teile_zub_lib import moped
        f=lambda q:[d['V'][d['T']].mean(1) for d in moped(q)['armaturen__stock__l'].surf if d['mat']=='gelbzink'][0]
        X,Y=f('s51'),f(b);cx,cy=X.mean(0),Y.mean(0);u,s,vt=np.linalg.svd((X-cx).T@(Y-cy));R=vt.T@np.diag([1,1,np.sign(np.linalg.det(vt.T@u.T))])@u.T;assert np.abs((X-cx)@R.T-(Y-cy)).max()<.3;_HB[b]=R,cy-R@cx
    return _HB[b]
def wie_sr(id_):
    def f(B):
        w,h=SR.werk,SR.serienhebel;R,t=hebellage(B.bike)
        class _B:bike='s51'
        g=w(_B);SR.werk=lambda q:(R@g[0]+t,R@g[1],R@g[2],R@g[3]+t);SR.serienhebel=lambda q,m:h(_B,m);a=SR.WINK;SR.WINK=lambda q:a(_B)
        try:TEILE[id_+'@sr']['f'](B)
        finally:SR.werk,SR.serienhebel,SR.WINK=w,h,a
    f.__doc__=TEILE[id_+'@sr']['f'].__doc__;return f
for _i,_f in(('arm_alu',None),('arm_gas',['#0e0e10',.6,.3]),('arm_cnc',SR.ROTM)):vg('armaturen',_i,ALLE,**(dict(farbe=_f) if _f else {}))(wie_sr(_i))
for _i in('gri_sport','gri_chrom'):vg('griffe',_i,ALLE)(wie_sr(_i))
vg('spiegel','spi_sport',ALLE)(wie_sr('spi_sport'))
def lenker_v(B,art,rohr=None,polster=False):
    """Umbaulenker ohne Hebel und Schalter: die kommen von den Serienhebeln oder vom gewaehlten Satz und sitzen dann nie doppelt"""
    q='lenker__'+art;id_=B.t['id'];ink=lambda x:x if rohr is None else rohr;h=B.ort('ik_hand_l__'+art);xi=abs(h[0])
    def teilen(C,m):
        x=np.abs(C[:,0]);S=np.full(len(C),m,object)
        if m in('plastik','dekorw','gelbzink'):S[:]=None
        elif m in('schraube','rot'):S[x>70]=None
        elif m=='gummi':S[(x>96)&(C[:,2]>h[2]-70)&(C[:,1]<h[1]+75) if B.bike!='sr50' else (x>150)&(C[:,2]>h[2]-60)]=None
        elif m=='schwarz' and art=='enduro':S[(x>120)]=None
        elif m in('chrom','alu') and rohr:S[:]=np.where(x>31,rohr,m)
        return S
    p=kopie(B,q,teilen=teilen);d=B.ort('anb_griff_l__'+art)
    for a in('ik_hand_l','ik_hand_r','anb_griff_l','anb_griff_r','anb_spiegel_l','anb_spiegel_r','anb_blinker_vl','anb_blinker_vr'):
        n=B.M.get(a+'__'+art)
        if n is not None:B.N.append(Node(a+'__'+id_,'steer',n.o,n.R))
    if polster:                                                                     # Strebe mit Schellen und Schaumrolle
        rm='alu' if B.bike=='sr50' else 'chrom';V=np.concatenate([x['V'][np.unique(x['T'])] for x in B.M[q].surf if x['mat']==rm]);V=V[V[:,0]<-20];zz=h[2]-26.;m=np.abs(V[:,2]-zz)<9;c=V[m].mean(0);L=abs(c[0]);c[0]=0;R=21.
        # Das Polster darf dem Fahrer nicht vor dem Tacho stehen: Vogel hinter und unter der Sichtlinie, SR50 davor und darueber. Zwei Klemmboecke tragen die Strebe versetzt zum Lenkerrohr
        a=aim((1,0,0),(0,0,1));c0=c.copy();v=V3([0,10.,9.] if B.bike=='sr50' else [0,-38.,-4.]);c=c+v;h_=float(np.linalg.norm(v));p.add(tube([(-L-3,c[1],c[2]),(L+3,c[1],c[2])],6.6,18),rohr or rm);u=v/h_;w=np.cross(u,(1.,0,0))
        for g in(-1,1):
            p.add(ext(ccw(fillet([(-13.5,-13.5),(13.5,-13.5),(10.5,h_+10.5),(-10.5,h_+10.5)],[11,11,9,9],20,True)),-8,8,1.2,k=2).xf(np.stack([w,u,np.cross(w,u)],1),c0+[g*(L-3),0,0]),'gefraest')
            for q,r in((0.,1),(1.,1)):p+=bolt(5,typ='inbus',washer=False).xf(aim((-g,0,0)),c0+v*q*.0+u*(h_*.5+(q-.5)*min(h_,17.))+[g*(L-11),0,0])
        l=min(L-34,88.);pr=fillet([(6.6,-l),(R-1.5,-l),(R,-l+3),(R+.6,-l*.5),(R+.8,0),(R+.6,l*.5),(R,l-3),(R-1.5,l),(6.6,l)],[0,4,3,0,0,0,3,4,0],14);p.add(rev(pr,56).xf(a,c),'sitz')
        for x in(-l*.7,l*.7):p.add(rev([(R+.1,-7),(R+1.2,-6.6),(R+1.2,6.6),(R+.1,7)],56).xf(a,c+[x,0,0]),'rot')
        p.add(ext(rrect(2*l-10,9,2),R-.2,R+1.6,.5,k=1).xf(aim((0,.35,-1.),(1,0,0))@rotm((0,0,1),90),c),'schwarz')
    B.an('steer',p)
vg('lenker','len_enduro',ALLE)(lambda B:lenker_v(B,'enduro'))
vg('lenker','len_stummel',ALLE)(lambda B:lenker_v(B,'stummel'))
vg('lenker','len_polster',ALLE,farbe=SR.ROTM)(lambda B:lenker_v(B,'enduro','alu',True))
# ================================================================ Zylinder und Koepfe
def wasser_sr50(B,p,q):
    """SR50: Kuehler aussen vor dem Beinschild ueber dem Kotfluegel, Schlaeuche mit Gummituellen durch das Schild und unter dem Fussraum zum Kopf"""
    k=P();tu=SM.kuehler(k,126.,92.,22.);k.it=[g for g in k.it if g[0].V[:,2].max()<660 or g[0].V[:,2].min()>620];q+=k;F=SM.FUGE+17
    for sx,(bx,by) in((1,(50,24)),(-1,(-50,-30))):
        a=SM.S5.EN+ML.zp(33*sx,28,F);d=ML.ZF@unit(V3([.75*sx,.66,0]));SM.stutzen(q,a,d);b=tu(bx,by);SM.stutzen(q,b,(0,-1,0));SM.schlauch(q,[a+d*8,a+d*34,V3([62*sx,150,404]),V3([62*sx,246,424]),b+V3([0,-46,-46]),b+V3([0,-46,0]),b+V3([0,-8,0])],8.4)
        q.add(rev([(8.6,-4),(13,-4),(14,-2.6),(14,2.6),(13,4),(8.6,4)],26).xf(aim((0,1,0)),(b[0],292.,b[2])),'gummi')
    for sx in(1,-1):q.add(tube([(46*sx,309,614),(46*sx,305,628),(46*sx,268,634)],4.2,14,fil=10),'schwarz')      # Laschen in die Schildoberkante
    return ML.zy(p).xf(t=SM.S5.EN)+q
def wie_zyl(id_):
    """S51-Zylinder, -Kopf oder -Kuehler an den Motor dieses Mopeds geschoben"""
    f0=wie_s51(id_)
    def f(B):
        k=SM.KU,SM.wasser;SM.KU=V3(k[0])+EN_[B.bike]
        if B.bike=='sr50':SM.KU=V3([0,309,566]);SM.wasser=wasser_sr50
        an=B.an;q=SCHMAL.get(id_) if B.bike in('star','habicht') else None
        if q:
            M=np.stack([V3([1.,0,0]),V3([0,.8660254,-.5]),V3([0,.5,.8660254])],1);t=SM.S5.EN+EN_[B.bike]+M@V3([0,0,146.])      # Rohrachse des Zylinders, Fuge zum Kopf
            B.an=lambda kn,p,*w:an(kn,p.xf(M.T,-(M.T@t)).xf(None,(0,0,0),q).xf(M,t),*w)
        try:f0(B)
        finally:
            SM.KU,SM.wasser=k
            if q:B.an=an
    f.__doc__=TEILE[id_]['f'].__doc__;return f
SCHMAL=dict(kpf_kuehl=(.84,.84,.84),kpf_sport=(.93,1,1),kpf_renn=(.9,1,1))                      # Star, Habicht: Luftleitblech und Seitenbleche sitzen enger als an der S51
S2=['schwalbe','sr50']
def _k(id_):t=TEILE[id_]['k'];return {k:t[k] for k in('farbe','farben','aus') if t.get(k)}
for _i in('zyl_50s','zyl_50r','zyl_60p','zyl_70r','zyl_85','zyl_90m','zyl_110'):vg('zylinder',_i,S2,**_k(_i))(wie_zyl(_i))
for _i in('zyl_50g','zyl_60r','zyl_170w'):vg('zylinder',_i,S2,**_k(_i))(wie_zyl(_i))
for _i in('kpf_kuehl','kpf_sport','kpf_renn'):vg('kopf',_i,ALLE,**{**_k(_i),'aus':_k(_i)['aus']+['zylinder__zyl_%s__k'%q for q in('63','75','75v') if 'zylinder__zyl_%s__k'%q not in _k(_i)['aus']]+(['geblaese__stock__blech'] if _i=='kpf_kuehl' else [])})(wie_zyl(_i))
vg('kopf','kpf_dt80',['sr50'],**_k('kpf_dt80'))(wie_zyl('kpf_dt80'));vg('kopf','kpf_wasser',S2,**_k('kpf_wasser'))(wie_zyl('kpf_wasser'))
def getrennt(s):
    """zusammenhaengende Stuecke einer Flaeche: Nummer je Dreieck"""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    k=np.unique(np.round(s['V']*20).astype(int),axis=0,return_inverse=True)[1].ravel();t=k[s['T']];n=k.max()+1
    return connected_components(coo_matrix((np.ones(len(t)*2),(np.r_[t[:,0],t[:,1]],np.r_[t[:,1],t[:,2]])),(n,n)))[1][t[:,0]]
def s51_deckel(B):
    """rechter Motordeckel der S51 (Lichtmaschine) mit Schrauben, an den Motor dieses Mopeds geschoben"""
    from teile_zub_lib import moped
    p=P()
    for s in moped('s51')['frame'].surf:
        if s['mat'] not in('motor','schraube','gefraest'):continue
        c=getrennt(s)
        for u in np.unique(c):
            t=s['T'][c==u];q=s['V'][np.unique(t)];a,e=q.min(0),q.max(0)
            if a[0]>=32 and e[0]<92 and a[1]>=-109 and e[1]<=127 and a[2]>=250 and e[2]<=398 and not(s['mat']=='schraube' and (a[1]<-60 and e[2]>335 or a[2]>380)):p.add(Geo(s['V']+EN_[B.bike],t,None,s['N'][t]),s['mat'])
    return p
def s51_motor(id_):
    f0=wie_zyl(id_)
    def f(B):p=s51_deckel(B);p.add(tube([(-10.5,155,507),(-10.8,159,517),(-11,167.5,530)],3.6,12,fil=6),'gummi');f0(B);B.an('frame',p,'__deckel')          # dazu das kurze Stueck Zuendkabel bis zum Stecker
    f.__doc__='S51-Motor im Rahmen: glatter Lichtmaschinendeckel statt Luefterrad, '+(TEILE[id_]['f'].__doc__ or 'Zylinder mit grossem Faecherkopf');return f
for _i in('zyl_m70','zyl_m90','zyl_m110'):vg('zylinder',_i,['star','habicht'],aus=['geblaese__stock'],**{k:v for k,v in _k(_i).items() if k!='aus'})(s51_motor(_i))
def m53(B,mat,kmat,zahl,gr=1.,kante=None):
    """Zylinder fuer den alten Motor mit Luefterrad: eckiger Block wie Serie, mit eigenem Guss, grosser Zahl und (Rennzylinder) blank gefraesten Rippenkanten"""
    e=SM.S5.EN+EN_[B.bike];ax=lambda C:(C-e)@V3(ML.ZF);
    def teilen(C,m):
        w=ax(C);S=np.full(len(C),m,object)
        if m=='motor':
            S[:]=np.where(w[:,2]<147.5,mat,kmat)
            if kante:S[(np.maximum(np.abs(w[:,0])/58,np.abs(w[:,1])/63)>.985)&(w[:,2]>82)&(w[:,2]<147)]=kante
        return S
    def xf(V):w=ax(V);s=1+(gr-1)*np.clip((w[:,2]-80)/6,0,1)*(np.abs(w[:,0])>30);w[:,0]*=s;return w@V3(ML.ZF).T+e
    B.an('frame',kopie(B,'zylinder__stock__k',teilen=teilen,xf=xf if gr!=1 else None),'__k')                 # Kopf einzeln: weicht dem Tuningkopf
    p=kopie(B,'zylinder__stock',teilen=teilen,xf=xf if gr!=1 else None);M=aim((0,1,0),(0,0,1));q=P();q.add(ext(rrect(30,15,2.4,12),-8,.8,.9,k=1,bot=False).xf(M,(0,63.2,131.)),mat);q.add(text_geo(zahl,SM.FONT_,12.5,.8,.7,.12,True,seg=3).xf(M,(0,63.9,131.)),'gefraest' if mat=='schwarz' else mat);p+=ML.zy(q).xf(t=e);B.an('frame',p)
vg('zylinder','zyl_75',['star','habicht'])(lambda B:m53(B,'schwarz','motor','75',1.05))
vg('zylinder','zyl_75v',['star','habicht'])(lambda B:m53(B,'zinkguss','schwarz','75',1.05))
vg('zylinder','zyl_50r',['star','habicht'],zu='h')(lambda B:m53(B,'schwarz','schwarz','50',1.,'gefraest'))
vg('zylinder','zyl_63',['star','habicht'])(lambda B:m53(B,'motor','schwarz','63'))
# ================================================================ Neue Teile aus den Laeden
for _i in('fel_rot','fel_blau'):vg('felgen',_i,VO3,**_k(_i))(wie_s51(_i))
vg('reifen','rei_weiss',VO3)(wie_s51('rei_weiss'))
vg('spiegel','spi_klemm',['sr50'],farbe=['#121214',.5,.3])(TEILE['spi_klemm']['f'])
@vg('sitzbank','sit_braun',['schwalbe'],farbe=['#5d3423',0.,.5])
def _(B):
    """flache Sitzbank im Retro-Stil: braunes Leder, oben Rauten abgesteppt, Naht um den Rand. akf-shop.de/10081179"""
    from scipy.spatial import Delaunay
    a,b,W,zu=-76.,-724.,116.,716.;p=kopie(B,'sitzbank__stock',{'sitz':None,'dekorw':None,'gummi_flex':None,'gummi':None})
    t=np.linspace(0,2*math.pi,132,endpoint=False);e=lambda d,n=3.1:np.c_[np.sign(np.cos(t))*np.abs(np.cos(t))**(2/n)*(W-d),(a+b)/2+np.sign(np.sin(t))*np.abs(np.sin(t))**(2/1.9)*((a-b)/2-d)]
    zo=lambda x,y:806+10*np.clip((a-y)/(a-b),0,1)-7*np.clip(np.abs(x)/W,0,1)**3
    R_=[]                                                                           # Wand mit leichtem Bauch, oben rund in die Flaeche
    for d,h in((4,0),(1.2,.06),(0,.3),(.4,.6),(2.4,.86),(6,.955),(11,1.)):
        q=e(d);z1=zo(q[:,0],q[:,1]);R_.append(np.c_[q,zu+(z1-zu)*h])
    g=grid(np.stack(R_,1),True,False);v=g.V[g.T];n=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);p.add(g if (n[:,:2]*(v.mean(1)[:,:2]-[0,(a+b)/2])).sum()>0 else g.flip(),'rot')
    da,db=64.,64.;ku=.68;rand=e(11.);L=[];of=np.array([0,.045,.12,.3,.5,.7,.88,.955])   # Rauten: Achsen u=(x*k+y), v=(x*k-y), Punkte liegen auf den Naehten
    for i in range(-14,15):
        for j in range(-14,15):
            for u in of:
                for w in of:L.append(((i+u)*da,(j+w)*db))
    L=V3(L);xy=np.c_[(L[:,0]+L[:,1])/(2*ku),(L[:,0]-L[:,1])/2+(a+b)/2];import shapely as _sh;_in=lambda d,q:_sh.contains_xy(_PG(e(d)),q[:,0],q[:,1])
    m=_in(12.6,xy);xy,L=xy[m],L[m];d1=np.abs(L[:,0]/da-np.round(L[:,0]/da))*da;d2=np.abs(L[:,1]/db-np.round(L[:,1]/db))*db;dr=np.abs(np.linalg.norm(xy[:,None]-rand[None],axis=2)).min(1)
    pol=5.2*(1-np.exp(-(np.minimum(d1,d2)/9.)**1.25))*np.clip(dr/16,0,1);z=zo(xy[:,0],xy[:,1])+pol-1.2;V=np.r_[np.c_[xy,z],np.c_[rand,zo(rand[:,0],rand[:,1])]];T=Delaunay(V[:,:2]).simplices
    q=V[T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);T=np.where((n[:,2]<0)[:,None],T[:,::-1],T);p.add(Geo(V,T.astype(int)),'rot')
    for s,f in((0,lambda i:np.c_[np.full(300,i*da),np.linspace(-800,800,300)]),(1,lambda i:np.c_[np.linspace(-800,800,300),np.full(300,i*db)])):    # Steppnaht in den Rillen
        for i in range(-14,15):
            c=f(i);xy=np.c_[(c[:,0]+c[:,1])/(2*ku),(c[:,0]-c[:,1])/2+(a+b)/2];xy=xy[_in(13.,xy)]
            if len(xy)>3:w=np.c_[xy,zo(xy[:,0],xy[:,1])-.9];p.add(tube(w[np.linspace(0,len(w)-1,max(3,len(w)//22)).astype(int)],.75,5,caps=None),'schwarz')
    for d,h,r in((9.,1.0,1.1),(.2,.0,3.2)):q=e(d);z1=zo(q[:,0],q[:,1]) if h else np.full(len(q),zu);w=np.c_[q,z1+(.2 if h else .6)];p.add(tube(np.r_[w,w[:1]],r,8,caps=None),'schwarz')
    p.add(cap(V3(e(2.)),zu+.4,False),'plastik');B.an('frame',p)
@vg('gepaeck','gep_custom',VO3)
def _(B):
    """Traegerplatte aus einem Stueck Stahl gelasert: sechs lange Schlitze, unten drei hochgebogene Nasen, oben zwei Ohren, auf Distanzhuelsen verschraubt. akf-shop.de/10078891"""
    y0,z0,y1,z1=dict(schwalbe=(-742,692,-915,560.)).get(B.bike,(-716,688,-950,572.));o=V3([0,(y0+y1)/2,(z0+z1)/2]);v=unit(V3([0,y0-y1,z0-z1]));w=np.cross(V3([1.,0,0]),v);M=np.stack([V3([1.,0,0]),v,w],1);h=np.hypot(y0-y1,z0-z1)/2;p=P()
    k=[(-84,-h),(-46,-h),(-40,-h+14),(-22,-h+14),(-18,-h),(18,-h),(22,-h+14),(40,-h+14),(46,-h),(84,-h),(84,h-34),(78,h-20),(78,h+8),(58,h+16),(40,h-4),(-40,h-4),(-58,h+16),(-78,h+8),(-78,h-20),(-84,h-34)];O=fillet(k,[3,3,5,5,3,3,5,5,3,3,10,10,14,14,12,12,14,14,10,10],70,True)
    H=[rrect(9,2*h-78,4.4,22,(x,-4)) for x in(-66,-33,0,33,66)]+[circle(3.4,18,(x,h+1)) for x in(-62,62)]+[circle(3.4,18,(x,-h+20)) for x in(-50,50)]+[rrect(26,2.6,1.2,8,(0,h-14-i*6)) for i in(0,1)]
    p.add(ext(O,-2,2,.7,H,k=2).xf(M,o),'schwarz')
    for x,b in((-65,38),(0,36),(65,38)):
        s=fillet([(x,-h+3,0),(x,-h-9,0),(x,-h-34,27)],9,30);p.add(sweep(V3(s),rrect(b,4.,1.2,6),up=(1,0,0)).xf(M,o),'schwarz')
        e=V3([x,-h-34,27]);d=unit(V3([0,-25,27.]));N=np.stack([V3([1.,0,0]),d,np.cross(V3([1.,0,0]),d)],1);p.add(ext(fillet([(-b/2,-.5),(b/2,-.5),(b/2,13),(b/2-9,20),(-b/2+9,20),(-b/2,13)],[0,0,6,9,9,6],40,True),-2,2,.7,[rrect(b-20,6,2.8,16,(0,8))],k=2).xf(M@N,o+M@e),'schwarz')
    nb,nm=_oberkante(B)
    for x,y in((-62,h+1),(62,h+1),(-50,-h+20),(50,-h+20)):
        c=o+M@V3([x,y,0]);p+=bolt(6,10.5,4.6,typ='inbus').xf(aim(w),c+w*2);g=_auf(nb,nm,c-w*2,-w,150.)
        if g is not None:L=float((c-w*2-g)@w);p.add(rev([(4,-1),(7.6,-1),(7.6,L),(4,L)],22).xf(aim(w),g),'plastik')
        else:print(' ohne Auflage',B.bike,x,round(y))
    B.an('frame',p)
def _oberkante(B,namen=('frame',),stoffe=('lack','lack2')):
    A=[d['V'][d['T']] for n in namen for d in B.M[n].surf if d['mat'] in stoffe];return np.concatenate(A),None
def _auf(A,_,o,d,weit=200.):
    """Strahl von o in Richtung d auf die Dreiecke A: naechster Treffer oder None"""
    e1,e2=A[:,1]-A[:,0],A[:,2]-A[:,0];h=np.cross(d,e2);a=(e1*h).sum(1);ok=np.abs(a)>1e-9;f=np.where(ok,1/np.where(ok,a,1),0);s=o-A[:,0];u=f*(s*h).sum(1);q=np.cross(s,e1);v=f*(q@d);t=f*(e2*q).sum(1);m=ok&(u>=-1e-6)&(v>=-1e-6)&(u+v<=1+1e-6)&(t>0)&(t<weit)
    return o+d*t[m].min() if m.any() else None
@vg('spiegel','spi_niere',VO3)
def _(B):
    """Spiegel in Nierenform wie frueher: verchromter Kopf mit schwarzem Gummirand, geschwungener Aluarm. akf-shop.de/10013877"""
    o=fillet([(-62,30),(-30,44),(44,40),(64,14),(54,-14),(16,-46),(-8,-50),(-46,-16)],[24,30,28,22,26,26,24,30],70,True);spiegel_paar(B,o,[(0,0,0),(10,4,42),(34,6,92)],(78,-2,126),'chrom','alu',5.2,tief=24.)
@vg('ruecklicht','rue_rund',['schwalbe','sr50'])
def _(B):
    """rundes LED-Ruecklicht, 100 mm: schwarzer Topf, rote Scheibe mit sechzehn Linsen und zwei Schrauben. akf-shop.de/10085116"""
    n=B.M['ruecklicht__stock'];q=np.concatenate([d['V'] for d in n.surf if d['mat']=='plastik']);y=q[:,1].min();z=float((q[:,2].min()+q[:,2].max())/2);p=kopie(B,'ruecklicht__stock',{'licht_hinten':None,'schraube':None});A=aim((0,-1,0),(0,0,1));o=V3([0,y+1.5,z])
    if B.bike=='sr50':p.add(ext(rrect(96,116,8,40),-1.5,3.,.8,k=2).xf(A,o),'schwarz')
    else:p.add(rev([(0,-2.5),(60.5,-2.5),(61,-2.),(61,1.6),(60,2.6),(0,2.6)],72).xf(A,o),'schwarz')          # Adapterscheibe auf dem Serienhalter
    p.add(rev([(0,0),(48.5,0),(50,1.5),(50,30),(48.6,31.4),(46.4,31.4)],72).xf(A,o),'plastik');p.add(rev([(46.4,31.),(48.,31.4),(48.,36),(46.2,39.4),(42.,41),(0,41.6)],72).xf(A,o),'licht_hinten')
    for i in range(48):t=2*math.pi*i/48;p.add(ext(rrect(1.6,3.,.4,6),0,.9,.3,k=1,bot=False).xf(A@rotm((0,0,1),math.degrees(t))@aim((0,1,0),(0,0,1)),o+A@V3([-48*math.sin(t),48*math.cos(t),33.7])),'licht_hinten')
    for x,y_ in[(0,0)]+[(15.5*math.cos(rad(60*i)),15.5*math.sin(rad(60*i))) for i in range(6)]+[(31*math.cos(rad(40*i+10)),31*math.sin(rad(40*i+10))) for i in range(9)]:
        p.add(rev([(6.9,40.6),(6.9,42.2),(5.6,44),(3.2,45.2),(0,45.6)],20).xf(A,o+A@V3([x,y_,0])),'licht_hinten')
    for s in(1,-1):p+=bolt(4,8,3,typ='slot').xf(A,o+A@V3([s*42.5,0,41.]))
    B.an('frame',p)
def scheibenrad(B,m):
    for e,s in(('wheel_f','v'),('wheel_r','h')):B.an(e,kopie(B,'felgen__stock__'+s,{'felge':m,'stahl':m}),'__'+s)
@vg('felgen','fel_edel',['sr50'])
def _(B):
    """Scheibenraeder 2,1 x 12 aus blankem Edelstahl. akf-shop.de/10082317"""
    scheibenrad(B,'edelstahl')
@vg('felgen','fel_weiss',['sr50'],farbe=['#ecebe6',0.,.28])
def _(B):
    """Scheibenraeder 2,1 x 12 weiss gepulvert. akf-shop.de/10000530"""
    scheibenrad(B,'rot')
@vg('scheinwerfer','lic_h4',VO3)
def _(B):
    """Klarglas-Einsatz H4 im Serientopf: glatte klare Scheibe, Spiegel mit Facetten, Blende vor der Birne. akf-shop.de/10070154"""
    q=np.concatenate([d['V'][np.unique(d['T'])] for d in B.M['scheinwerfer__stock'].surf if d['mat']=='glas']);c=(q.min(0)+q.max(0))/2;n=np.linalg.svd(q-q.mean(0),full_matrices=False)[2][2];n=n*np.sign(n[1]);A=aim(n,(0,0,1));l=(q-c)@A;R=np.hypot(l[:,0],l[:,1]).max();k=l[np.hypot(l[:,0],l[:,1])>R-3][:,2].mean();o=c+A[:,2]*k
    p=kopie(B,'scheinwerfer__stock',{'glas':None,'licht_vorn':None});p.add(rev([(0,9.5),(R*.45,8.2),(R*.8,4.6),(R-.6,1.),(R-.6,-1),(R*.8,2.6),(0,7.4)],56).xf(A,o),'glas');s_=np.linspace(0,1,7);h=lambda s:(12+(R-14)*s,-36+35*s**1.9);g=20;p.add(rev([(a+1.5,b-1.7) for a,b in map(h,s_[::-1])],44).xf(A,o),'chrom')      # glatte Schale dahinter, schliesst die Spalte zwischen den Facetten
    for i in range(6):
        (r0,a0),(r1,a1)=h(s_[i]),h(s_[i+1])
        for j in range(g):
            a,b=2*math.pi*(j+.5*(i%2))/g,2*math.pi*(j+1+.5*(i%2))/g;V=V3([(r0*math.cos(a),r0*math.sin(a),a0),(r0*math.cos(b),r0*math.sin(b),a0),(r1*math.cos(b),r1*math.sin(b),a1),(r1*math.cos(a),r1*math.sin(a),a1)]);m=(V[0]+V[2])/2;p.add(Geo(np.r_[V,[m-[0,0,1.3]]],np.array([(1,0,4),(2,1,4),(3,2,4),(0,3,4)])).xf(A,o),'chrom')      # zeigt nach vorn (andersherum sah man durch die Lampe durch)
    p.add(rev([(0,-34),(11,-34),(11,-14),(9.6,-11),(0,-10)],28).xf(A,o),'licht_vorn');p.add(rev([(12.5,-12),(13.5,-12),(13.5,-6),(11,-3.4),(0,-3.),(0,-4.),(10.6,-4.4),(12.5,-6.6)],28).xf(A,o),'chrom');B.an(B.M['scheinwerfer__stock'].parent,p)
@vg('luftfilter','luf_schw',VO3)
def _(B):
    """gedruckter Luftfilterkasten unter dem Kleid: gerippter schwarzer Kasten mit Deckel und sechs Schrauben, Gummistutzen zum Vergaser, Ansaugschnorchel. akf-shop.de/10069960"""
    p=kopie(B,'luftfilter__stock',{'plastik':None});q=np.concatenate([d['V'][np.unique(d['T'])] for d in B.M['luftfilter__stock'].surf if d['mat']=='gummi']);y1=q[:,1].min()+6;c=q[q[:,1]<y1+14].mean(0)
    b,h,t=(88,76,100) if B.bike=='schwalbe' else (70,56,74);o=V3([c[0],y1,c[2]]);A=aim((0,-1,0),(0,0,1))
    p.add(ext(rrect(b,h,10,30),0,t,2.2,k=2).xf(A,o),'plastik');p.add(ext(rrect(b+6,h+6,12,30),t-16,t-11,1,k=1).xf(A,o),'plastik');p.add(ext(rrect(b+6,h+6,12,30),t-10,t+3,1.6,k=2).xf(A,o),'schwarz')
    for i in range(5):p.add(ext(rrect(b+2.4,h+2.4,10.6,30),8+i*(t-32)/4,10.4+i*(t-32)/4,.8,k=1).xf(A,o),'plastik')
    for s in(1,-1):
        for v in(-.36,0,.36):p+=bolt(4,7,3.4,typ='inbus').xf(A,o+A@V3([s*(b/2-6),v*h,t+3]))
    p.add(rev([(15.5,0),(19,0),(19,16),(21.5,24),(21.5,26),(15.5,26),(15.5,24)],30).xf(A,o+A@V3([0,0,t+2])),'schwarz');p.add(rev([(0,1),(15.6,1)],30).xf(A,o+A@V3([0,0,t+3])),'plastik');B.an(B.M['luftfilter__stock'].parent,p)
# ================================================================ Unterlicht: LED-Leisten im Aluprofil, da angeschraubt, wo wirklich etwas ist
@vg('unterlicht','unt_blau',farbe='#1a59ff',farben=dict(unt_rot='#ff0d0a',unt_gruen='#1aff40',unt_lila='#9e1fff'))
def _(B):
    """Schwalbe quer unter den Trittbrett-Traegern, SR50 unter der Trittbrettkante, Star und Habicht unter dem Motorgehaeuse: Profil mit Streuscheibe, Endkappen, Halteklammern und Kabel nach innen"""
    A=dict(schwalbe=(190.,-132,146,(-101,101)),sr50=(222.,-176,150,(-150,-14,124)),star=(31.,-78,82,(-62,66)),habicht=(31.,-78,82,(-62,66)))[B.bike];D=dreiecke(B,[n for n in('frame','trittbrett_l','trittbrett_r','fussrasten__stock__l','fussrasten__stock__r') if n in B.M]);p=P()
    for g in(1,-1):
        h=[(y,strahl(D,(g*A[0],y,120.),(0,0,1))) for y in np.arange(A[1]+8,A[2]-7,6.)];h=[(y,t[2]) for y,t in h if t is not None and t[2]<330]
        if B.bike=='sr50':a,b=np.polyfit(*np.array(h).T,1);z=lambda y:a*y+b-.6
        else:u=min(t for _,t in h);z=lambda y,u=u:u-.3
        c=V3([(g*A[0],y,z(y)-5.) for y in(A[1],A[2])]);p.add(sweep(c,V3(fillet([(-8,-4.5),(8,-4.5),(8,5),(-8,5)],[1.2,1.2,.8,.8],14)),up=(0,0,1)),'gefraest');q=(c-c.mean(0))*.985+c.mean(0);p.add(tube(q-V3([0,0,4.4]),4.6,12),'unterlicht')
        for e,w in((c[0],-1),(c[1],1)):p.add(ext(rrect(17.4,11,2.4),-1.2,2.6,.9,k=2).xf(aim((0,w,0),(0,0,1)),e+V3([0,0,-.6])),'schwarz')
        for y in A[3]:
            o=V3([g*A[0],y,z(y)]);p.add(ext(rrect(12,30,3),-1.8,.2,.5,k=1).xf(t=o) if False else ext(rrect(30,12,3),-1.6,.2,.5,k=1).xf(t=o),'stahl');p.add(sweep(o+V3([(-9.2,0,-.8),(-9.2,0,-8.5),(-6.6,0,-10.4)]),rrect(10,1.4,.4,6),up=(0,1,0)),'stahl');p.add(sweep(o+V3([(9.2,0,-.8),(9.2,0,-8.5),(6.6,0,-10.4)]),rrect(10,1.4,.4,6),up=(0,1,0)),'stahl')
            for x in(-12.4,12.4):p+=bolt(3,typ='inbus').xf(aim((0,0,-1)),o+V3([x,0,-1.6]))
        i=A[0]-(60 if A[0]>100 else 22);y=A[1]+20;p.add(tube(V3(spline(V3([(g*(A[0]-6),y,z(y)-4),(g*(A[0]-16),y-4,z(y)-7),(g*(i+8),y+10,z(y)+2),(g*i,y+30,z(y)+16)]),20)),2.1,8),'plastik')
    B.an('frame',p)
# ================================================================ Enden des Lenkers: hier stecken schon die Serienblinker
@vg('spiegel','spi_steck',VO3,folgt='griff',farbe=['#121214',.5,.3])
def _(B):
    """runder gefraester Spiegel an einer Schelle um das Griffende, direkt neben dem Lenkerendenblinker, steht nach oben"""
    auge=B.ort('cam_fp') if 'cam_fp' in B.M else V3([0,-200,1450])
    for s,sg in(('l',-1),('r',1)):
        a,d,L=griff_achse(B,s);G=np.concatenate([q['V'] for n in B.M if n.startswith('griffe__stock') for q in B.M[n].surf or []]);t=(G-a)@d;m=(t>L-24)&(t<L+6);r=np.linalg.norm(G-a-t[:,None]*d,axis=1);r=float(r[m&(r<30)].max())+.2 if (m&(r<30)).any() else 16.5
        e=a+d*(L-8.);f=unit(V3([0,1.,0])-d*d[1]);u=np.cross(d,f);u=u if u[2]>0 else -u;M=aim(d,u);p=P((rev([(r,-6),(r+5,-6),(r+5.8,-5.2),(r+5.8,5.2),(r+5,6),(r,6)],44).xf(M,e),'schwarz',None))
        p.add(ext(rrect(13,12,1.8),-7,7,1.,k=1).xf(np.stack([d,u,np.cross(d,u)],1),e-u*(r+6.)),'schwarz');p+=bolt(4,typ='inbus').xf(aim(-f),e-u*(r+7.5)-f*7)
        c=e+V3([sg*30,18.,86.]);W=blick(c,auge);p+=spiegelkopf(circle(37.,56),'rot',13.,2.2,((1,0),(1.02,-1.2),(1.02,-7),(.985,-8.5),(.80,-11),(.55,-16),(.30,-20.5),(.02,-21))).xf(W,c)
        z=c-W[:,2]*13;q=e+u*(r+4.);p.add(sweep(V3(spline(V3([q,q+u*16+V3([sg*2,3,0]),z-V3([sg*8,-3,24]),z])  ,18)),rrect(11,7,2.6,14),up=(0,1,0)),'schwarz');p.add(rev([(0,-5),(8.4,-5),(9,-4.4),(9,4.4),(8.4,5),(0,5)],26).xf(aim((0,1,0)),z),'schwarz');p+=bolt(5,typ='inbus').xf(aim((0,1,0)),z+V3([0,5,0]));B.an('steer',p,'__'+s)
def ende(B,s):
    """(Punkt am Griffende, Rahmen x=nach aussen y=vorn z=oben) fuer Blinker im Lenkerrohr"""
    a,d,L=griff_achse(B,s);f=unit(V3([0,1.,0])-d*d[1]);return a+d*L,np.stack([d,f,np.cross(d,f)],1)
@vg('blinker','bli_mini',VO3,folgt='griff')
def _(B):
    """kleine Blinker im Lenkerrohr statt der grossen Glaskugeln: schwarzer Alukopf 25 mm, oranger Ring, der nach vorn und hinten leuchtet."""
    for s in'lr':
        o,M=ende(B,s);R=M@aim((1,0,0),(0,0,1));p=P((rev([(0,-14),(8.6,-14),(8.6,0),(13.4,0),(14.2,.8),(14.2,3.6),(13.2,4.6),(11.6,5.2),(11.6,9),(12.6,10.4),(12.6,13),(0,13)],40),'schwarz',None),(rev([(12.2,12.6),(13.6,13.2),(13.9,16),(13.9,22),(13.4,24.6),(12.2,25.2)],40),'blinker',None),(rev([(12.2,24.8),(12.9,25.4),(12.9,29),(11.4,32.6),(8.,35.2),(4.6,36),(4.6,34.8),(0,34.8)],40),'schwarz',None))
        for i in range(24):t=2*math.pi*i/24;p.add(ext(rrect(1.2,9.6,.4,6),0,.8,.3,k=1,bot=False).xf(aim((math.cos(t),math.sin(t),0),(0,0,1)),V3([13.7*math.cos(t),13.7*math.sin(t),19.])),'blinker')
        B.an('steer',p.xf(R,o),'__v'+s)
@vg('blinker','bli_lauf',VO3,folgt='griff')
def _(B):
    """flacher Stab am Lenkerende, vorn und hinten je acht Felder, die von innen nach aussen leuchten"""
    XZ_=np.stack([(1,0,0),(0,0,1),(0,-1,0)],1).astype(float)
    for s in'lr':
        o,M=ende(B,s);p=P((rev([(0,-14),(8.6,-14),(8.6,0),(13.4,0),(14.2,.8),(14.2,3.6),(13.2,4.6),(9.4,6),(7.6,9),(7.,15)],36).xf(aim((1,0,0),(0,0,1))),'schwarz',None));g=1 if s=='r' else -1
        c=ccw(fillet([(11,-7.4),(88,-5.6),(99,0),(88,5.6),(11,7.4)],[4,6,3,6,4],24,True));p.add(ext(c,-6.4,6.4,2.,k=2).xf(XZ_),'schwarz');h=lambda x:float(np.interp(x,[14,88,98],[5.,3.8,1.2]))
        for i in range(8):
            a,b=17+i*9.4,25.4+i*9.4;q=ccw(fillet([(a,-h(a)),(b,-h(b)),(b,h(b)),(a,h(a))],1.,24,True))
            for v in(1,-1):p.add((ext(q,5.8,7.4,.7,k=1) if v<0 else ext(q,-7.4,-5.8,.7,k=1)).xf(XZ_),'lauf',(i+.5)/8)
        B.an('steer',p.xf(M,o),'__v'+s)
