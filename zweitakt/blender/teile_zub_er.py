#!/usr/bin/env python3
"""Zubehoer fuer den E Ride Pro SR nach echten Teilen (Vorbilder mit Adresse: docs-Standblatt t_eride, Kurzfassung steht bei jedem Teil).
Der E Ride hat fuer alles Tauschbare eigene Knoten (moped_eride.py): controller__stock, motor__stock, akku__stock, akkudeckel, unterfahrschutz, maske, bruecken, klemmung,
armaturen__stock__l/r, bremsen__stock__v/h (Zangen) und __rv/__rh (Scheiben), kettenrad__stock, kette__stock, umlenkung. Ein neues Teil ERSETZT das Serienteil, es klebt nie davor.
  python3 teile_zubehoer.py --mehr=er --nur=er_con_x9000 --bild=motor --out=/pfad_ [--schreiben]"""
import math
from teile_zub_lib import *
from teile_zub_allg import kopie,pol,schild_marken,schildtraeger,kennleuchte
from teile_zub_sim import dreiecke,strahl
import teile_zub_rad as ZR
import moped_eride_rad as RAD,moped_eride_rahmen as RAH,moped_eride_front as FRO,moped_eride_heck as HEC
from moped_eride_rahmen import schrift
from shapely.geometry import Polygon,Point,LineString,box
from shapely.ops import unary_union
from shapely import affinity
E='eride';VO,HI='v','h'
FARBEN['eride']=dict(lack=((.017,.018,.020),0,.36,1),lack2=((.013,.013,.015),0,.24,1),felge=((.02,.02,.022),0,.3,.5))
co=lambda g:V3(g.coords)[:-1]
def vieleck(g,h0,h1,bev=.8,k=1,bot=True):
    """shapely-Flaeche (auch mehrteilig, mit Loechern) als Platte"""
    return join([ext(co(q.exterior),h0,h1,bev,[co(i) for i in q.interiors],k=k,bot=bot) for q in(g.geoms if hasattr(g,'geoms') else [g]) for q in[q.simplify(.10)] if q.geom_type=='Polygon' and q.area>.5])
def weich(g,r=2.,q=3):return g.buffer(-r,quad_segs=q).buffer(2*r,quad_segs=q).buffer(-r,quad_segs=q)
def bogen(r0,r1,a0,a1,n=9):
    a=np.radians(np.linspace(a0,a1,n));return Polygon(np.r_[np.c_[r1*np.cos(a),r1*np.sin(a)],np.c_[r0*np.cos(a),r0*np.sin(a)][::-1]])
def knopf(p,M,o,l,d=5,kopf=9.,h=2.6,typ='inbus'):
    for q in l:p+=bolt(d,kopf,h,typ=typ,washer=False).xf(M,V3(o,float)+M@V3(q,float))
# ================================================================ Akku
AM=np.stack([V3([1.,0,0]),RAH.AKT,RAH.AKN],1);AO=RAH.AKK                                # lokal: x quer, y laengs nach vorn, z hoch; Nullpunkt = Mitte der Oberkante
AL=unit(V3([0,.425,.905]));AQ=V3([0,.905,-.425])                                          # Laengsachse der Zellen, quer dazu nach vorn
FEN=Polygon(fillet(RAH.SD,[5,10,5,10,20,14,10],20,True)).buffer(-3.2,quad_segs=6)         # Fenster im Rahmen, rundum 3 mm Luft
def spur(s0,s1):return Polygon([(s*AQ[1]+t*AL[1],s*AQ[2]+t*AL[2]) for s,t in((s0,-3000),(s1,-3000),(s1,3000),(s0,3000))])
FS=[float(V3([0,y,z])@AQ) for y,z in FEN.exterior.coords];FS0,FS1=min(FS),max(FS)
def seite_schrift(p,s,text,h,s_,t_,x,mat='dekorw',quer=False,strich=None):
    """Wort auf der Akkuseite: s_ = Lage quer, t_ = Lage laengs (0 = Fenstermitte), liest sich auf beiden Seiten von hinten nach vorn geneigt, nie auf dem Kopf; quer = waagrecht"""
    n=V3([float(s),0,0]);d=AL*s if not quer else AQ*s;u=np.cross(n,d);c=V3([0,*co(FEN.centroid.buffer(1).exterior).mean(0)]);p+=schrift(text,h,np.stack([d,u,n],1),c+AQ*s_*1.+AL*t_+V3([s*x,0,0]),mat,.3,strich)
def akku_kasten(hoch=0.,m='kasten'):
    U=V3([[0,0,1.],[1,0,0],[0,1,0]]);d=RAH.AKN[1:]*hoch;K=fillet([V3([158,690])+d,V3([20,735])+d,(-88,505),(-66,472),(100,472),(150,560)],[6,6,10,8,12,14],20,True);return P((ext(K,-62,62,3,k=2).xf(U),m,None))
def gurt(p,y,z0,h,b=58.,w=26,m='gummi',schild=None):
    """Tragegurt quer ueber dem Kopf, an beiden Seiten auf Metallplatten geschraubt"""
    c=spline([(-b,y,z0),(-b,y,z0+h*.45),(-b*.80,y,z0+h*.86),(0,y,z0+h),(b*.80,y,z0+h*.86),(b,y,z0+h*.45),(b,y,z0)],23);p.add(sweep(c,rrect(2.8,w,1.1,45),up=V3([0,1.,0])).xf(AM,AO),m)
    for s in(1,-1):
        M=AM@aim((s,0,0),(0,0,1));o=AO+AM@V3([s*(b-3.4),y,z0+4]);p.add(ext(rrect(30,24,3),0,2.2,.6,k=1).xf(M,o),'edelstahl')
        for a in(-9,9):
            for c_ in(-6,6):p+=bolt(4,6.4,2.4,typ='inbus',washer=False).xf(M,o+M@V3([a,c_,2.2+(2.8 if 0 else 0)]))
def leitung(p,l,r=4.6,m='zeiger',n=10,lokal=True):q=spline(l,16);p.add(tube([AO+AM@V3(k) for k in q] if lokal else [V3(k) for k in q],r,n),m)
def stecker(p,o,m='zeiger',l=34.,quer=True):
    """dicker Hochstromstecker mit zwei Kontakten, Oeffnung nach +y oder +x"""
    M=AM@(np.eye(3) if not quer else rotm((0,0,1),-90));O=AO+AM@V3(o,float);A=M@np.stack([(1,0,0),(0,0,1),(0,-1.,0)],1);p.add(ext(rrect(27,16,3.4),-l/2,l/2,1.4,[],k=1).xf(A,O),m);p.add(ext(rrect(30,19,4),-3,3,1,k=1).xf(A,O),m)
    for x in(-7,7):p.add(rev([(5.2,l/2),(5.2,l/2+.25),(0,l/2+.25)],14).xf(A,O+A@V3([x,0,0])),'schwarz');p.add(rev([(2.8,l/2+.3),(2.8,l/2+1),(0,l/2+1)],10).xf(A,O+A@V3([x,0,0])),'messing')
def kopf_chi(p,text,klein,hoch=0.):
    """Blechhaube mit schraegem Schild und kleiner Anzeige, Ladebuchse, Kippschalter, zwei Leitungen auf den Hochstromstecker"""
    X=AM@V3([[0,0,1.],[1,0,0],[0,1,0]]);O=AO+AM@V3([0,0,hoch]);l=lambda q:O+AM@V3(q,float);p.add(ext(fillet([(-60,-1),(62,-1),(62,12),(8,42),(-42,42),(-60,26)],[1,1,4,8,10,8],24,True),-55,55,2.4,k=1).xf(X,O),'kasten')
    d=unit(V3([0,-54.,30.]));n=V3([0,30.,54.])/math.hypot(30,54);S=AM@np.stack([(-1.,0,0),d,n],1);o=l((0,35,27));p.add(ext(rrect(92,46,4),0,1.4,.5,k=1,bot=False).xf(S,o),'schwarz');p.add(ext(rrect(30,18,2),1.3,1.9,.2,k=1,bot=False).xf(S,o+S@V3([25,4,0])),'glas2')
    p+=schrift(text,13,S,o+S@V3([-18,6,1.5]));p+=schrift(klein,7,S,o+S@V3([-18,-9,1.5]),'dekorw')
    p.add(ext(rrect(84,3,1),1.3,1.8,.2,k=1,bot=False).xf(S,o+S@V3([0,-17,0])),'rot')
    for x in(-41,41):
        for y in(-18,18):p+=bolt(4,6.6,1.8,typ='inbus',washer=False).xf(S,o+S@V3([x,y,1.2]))
    for s in(1,-1):knopf(p,AM@aim((s,0,0),(0,0,1)),O,[AM.T@AM@V3([0,0,0])+V3([0,0,0])] if 0 else [])
    M=AM@aim((-1,0,0));p.add(lathe([(0,-1),(12,-1),(12,3),(10.4,4.4),(9.4,4.4),(9,1.6),(0,1.6)],24,.6).xf(M,l((-55,-20,18))),'edelstahl');p.add(rev([(7,1),(7,6),(5.6,7),(0,7)],18).xf(M,l((-55,-20,18))),'gummi')
    for x,m in((14,'zeiger'),(30,'zeiger')):
        p.add(rev([(8,0),(8,5),(6.4,6),(6.4,12),(5,13)],14).xf(AM@aim((0,0,1)),l((x,-28,42))),'gabelalu');p.add(tube([l((x,-28,52)),l((x,-28,66)),l((x-6,-8,70)),l((x-8+(6 if x>20 else -2),12,58)),l((8+(x-22)*.8,24,52))],4.8,10,fil=14),m)
    stecker(p,(8,40,48+hoch),'schwarz',36.,False)
def akku_er(B,text,klein,art='glatt',hoch=0.,x=79.,gross=26,deckel_auf=False,mk='kasten',mt='dekorw'):
    p=akku_kasten(hoch);U=V3([[0,0,1.],[1,0,0],[0,1,0]]);F=P();mid=(FS0+FS1)/2
    if art=='glatt':
        F.add(vieleck(FEN,60,x,2.4,2).xf(U),mk);F.add(vieleck(weich(FEN.intersection(spur(FS0+24,FS0+30)).buffer(-1),.6),x-.1,x+.35,.1).xf(U),'rot');g=FEN.buffer(-8.,quad_segs=4).exterior;L=g.length;c=[g.interpolate(t) for t in np.arange(0,L,1.)];v=None
        for i,q in enumerate(c):
            e=c[(i+3)%len(c)];d=unit(V3([0,e.x-q.x,e.y-q.y]));
            if abs(d@AL)<.80 and (v is None or math.hypot(q.x-v[0],q.y-v[1])>25):F+=bolt(5,8.6,2.2,typ='inbus',washer=False).xf(aim((1,0,0)),(x,q.x,q.y));v=(q.x,q.y)
    elif art=='rippen':
        F.add(vieleck(FEN,60,x-3.4,1.5,1).xf(U),mk);s=FS0+18
        for a,b in((FS0-9,FS0+21),(FS0+26,mid-17),(mid-12,mid+25),(mid+30,FS1-26),(FS1-21,FS1+9)):
            g=FEN.intersection(spur(a,b)).buffer(-.2)
            if not g.is_empty:F.add(vieleck(g,x-4,x,1.6,2).xf(U),mk)
    elif art=='tief':
        F.add(vieleck(FEN,60,x-9,1.5,1).xf(U),mk);n=8;w=(FS1-FS0)/n
        for i in range(n):
            g=weich(FEN.intersection(spur(FS0+i*w+3.6,FS0+(i+1)*w-3.6)),1.2)
            if not g.is_empty:F.add(vieleck(g,x-10,x,2.2,2).xf(U),mk)
        for y,z in((-30,494),(8,512),(48,528),(86,545),(117,569),(94,680),(66,657)):F+=bolt(5,8.4,4.6,typ='inbus').xf(aim((1,0,0)),(x-9.2,y,z)) if FEN.contains(Point(y,z)) else P()
    elif art=='tafel':
        g=FEN;F.add(vieleck(g,60,x-1.6,1.5,1).xf(U),'schwarz');F.add(vieleck(g.buffer(-5.,quad_segs=5),x-2,x,1.2,2).xf(U),'rot')
        for y,z in((-40,493),(6,511),(92,547),(127,577),(136,695),(84,672),(20,582)):
            q=FEN.buffer(-10).exterior;q=q.interpolate(q.project(Point(y,z)));F+=bolt(5,9,2.4,typ='inbus',washer=False).xf(aim((1,0,0)),(x-.1,q.x,q.y))
    p+=F.both()
    for s in(1,-1):
        if art=='tief':n=V3([float(s),0,0]);seite_schrift(p,s,text,gross,mid*0+3,2,x+.02,mt)
        else:seite_schrift(p,s,text,gross,4 if klein else -2,4,x+.02,mt)
        if klein:seite_schrift(p,s,klein,gross*.42,-24 if art!='tief' else -26,4,x+.02,mt)
    return p
for i,(t1,t2,g,art,mk,mt,f) in dict(er_akk_chi60=('TITAN','72 V  60 Ah',30,'glatt','kasten','dekorw',['#2b7de0',.2,.35]),er_akk_comp=('COMP','72 V  300 A',32,'glatt','kasten','rot',['#e0600a',.1,.35]),er_akk_chi81=('81 V','TITAN  40 Ah',38,'glatt','kasten','rot',['#d8b400',.1,.35]),
    er_akk_max=('TITAN','72 V  51 Ah',30,'tafel','kasten','schwarz',['#b9bdc2',.9,.32])).items():
    @teil('akku',i,E,farbe=f)
    def _(B,t1=t1,t2=t2,g=g,art=art,mk=mk,mt=mt):
        """Chi Battery Systems Titan (chibatterysystems.com): pulverbeschichteter Kasten, Knopfschrauben am Rand, Haube mit Schild und Anzeige, Gurt, Hochstromstecker"""
        p=akku_er(B,t1,t2,art,0.,79.,g,mk=mk,mt=mt);kopf_chi(p,t1,t2);gurt(p,-14,18,56);B.an('frame',p)
@teil('akku','er_akk_gross',E,farbe=['#e2541a',.0,.4])
def _(B):
    """groesserer Werksakku: gleicher Kasten wie Serie mit rotem Gurt, zwei orange Stecker, Aufdruck 60 Ah auf der Seite"""
    p=RAH.akku();F=P();U=V3([[0,0,1.],[1,0,0],[0,1,0]]);F.add(vieleck(FEN,60,82,1.6,2).xf(U),'plastik');F.add(vieleck(weich(FEN.intersection(spur(FS0+20,FS0+34)).buffer(-1.),1.),81.9,82.4,.1).xf(U),'rot');p+=F.both()
    for s in(1,-1):seite_schrift(p,s,'60 Ah',34,6,2,82.02,'dekorw',strich=.9);seite_schrift(p,s,'72 V',13,-20,40,82.02,'dekorw')
    B.an('frame',p)
@teil('akku','er_akk_pouch',E,farbe=['#58c21e',.0,.4])
def _(B):
    """Rennakku mit Flachzellen: glatte Wanne aus Kohlefaser-Laminat, breiter Spanngurt, offener Hochstromstecker"""
    p=akku_kasten();U=V3([[0,0,1.],[1,0,0],[0,1,0]]);F=P();F.add(vieleck(FEN,60,78,3.,2).xf(U),'carbon');F.add(vieleck(weich(FEN.intersection(Polygon([(-200,520),(300,592),(300,566),(-200,494)])).buffer(-.6),.8),77.8,80.4,.8).xf(U),'rot');p+=F.both()
    for s in(1,-1):seite_schrift(p,s,'POUCH',26,8,30,78.05);seite_schrift(p,s,'72 V',12,-16,40,78.05)
    kopf_chi(p,'POUCH','72 V  45C');gurt(p,-14,18,56,m='rot');B.an('frame',p)
def kopf_ewatt(p,hoch=0.):
    """schwarze Kunststoffhaube: flache Schultern, Hutze mit schraeger Anzeige, Gummigurt mit Druckknoepfen, oranger Stecker hinten, Ladebuchse mit Kappe"""
    O=AO+AM@V3([0,0,hoch]);l=lambda q:O+AM@V3(q,float);X=AM@V3([[0,0,1.],[1,0,0],[0,1,0]]);p.add(ext(rrect(126,132,9),-3,5,1.8,k=2).xf(AM,O),'schwarz')
    for x in(-58,0,58):
        for y in(-61,61):p+=bolt(4,7,2.4,typ='inbus',washer=False).xf(AM,l((x,y,4.6)))
    for y in(-22,22):
        for x in(-59,59):p+=bolt(4,7,2.4,typ='inbus',washer=False).xf(AM,l((x,y,4.6)))
    p.add(ext(fillet([(-22,4),(56,4),(52,20),(22,38),(-14,38),(-22,30)],[1,1,8,14,8,6],20,True),-50,50,5.,k=2).xf(X,O),'schwarz');p.add(ext(fillet([(-56,4),(-20,4),(-20,28),(-50,22)],[1,1,1,8],20,True),-50,-6,4,k=2).xf(X,O),'schwarz')
    d=unit(V3([0,-30.,18.]));n=V3([0,18.,30.])/math.hypot(18,30);S=AM@np.stack([(-1.,0,0),d,n],1);o=l((8,38,29.6));p.add(ext(rrect(38,24,4),-2,1.4,.8,k=1).xf(S,o),'plastik');p.add(ext(rrect(31,17,2),1.3,1.7,.1,k=1,bot=False).xf(S,o),'glas2');p+=schrift('81.3',7.,S,o+S@V3([-3,1,1.75]),'dekorw')
    M=AM@aim((-1,0,0));p.add(lathe([(0,-1),(11,-1),(11,5),(9,6),(0,6)],22,.6).xf(M,l((-49,14,20))),'schwarz');p.add(rev([(10,6),(10,14),(8.6,15),(0,15)],22).xf(M,l((-49,14,20))),'gummi')
    stecker(p,(22,-38,14+hoch),'zeiger',30.,False)
    c=spline([(-46,-2,34),(-45,-2,50),(-30,-2,64),(0,-2,69),(30,-2,64),(45,-2,50),(46,-2,34)],21);p.add(sweep(c,rrect(3.2,24,1.3,45),up=V3([0,1.,0])).xf(AM,O),'gummi')
    for s in(1,-1):p.add(ext(rrect(8,28,3),24,42,1.4,k=1).xf(AM,l((s*47,-2,0))),'schwarz');p.add(rev([(6,0),(5.4,2),(0,2.8)],16).xf(AM@aim((s,0,0)),l((s*51,-2,36))),'edelstahl')
@teil('akku','er_akk_ewatt',E,farbe=['#e8e8e4',.0,.4])
def _(B):
    """eWatt 81 V 45 Ah fuer den E Ride Pro (chargedcycleworks.com/products/ewatt-81v-45ah-battery-for-e-ride-pro): Strangpress-Kasten mit senkrechten Fugen, Schriftzug von oben nach unten"""
    p=akku_er(B,'EWATT','','rippen',0.,79.,30);kopf_ewatt(p);B.an('frame',p)
@teil('akku','er_akk_96',E,farbe=['#d01218',.0,.42])
def _(B):
    """96-V-Rennakku in der Art der DHS-Akkus (chargedcycleworks.com/products/dhs-96v-50ah-race-battery-surron-ultra-bee-rs50): tiefe Laengsrippen, Alukappe mit Sechskantschrauben, Ledergurt"""
    h=0.;p=akku_er(B,'96 V','','tief',h,82.,38,mt='rot');O=AO+AM@V3([0,0,h]);l=lambda q:O+AM@V3(q,float);X=AM@V3([[0,0,1.],[1,0,0],[0,1,0]])
    p.add(ext(rrect(132,136,8),-4,3,1.6,k=1).xf(AM,O),'schwarz')
    for a in np.arange(-54,55,27):
        for s in(1,-1):p+=bolt(5,9,5,typ='hex').xf(AM,l((s*60,a,3)));p+=bolt(5,9,5,typ='hex').xf(AM,l((a,s*62,3)))
    q=[(rrect(118,122,7),2.8),(rrect(118,122,7),12),(rrect(88,92,8),30),(rrect(86,90,8),31)];g=grid(np.stack([np.c_[a[:,:2],np.full(len(a),z)] for a,z in q],1),True,False);p.add(join([g,cap(q[-1][0],31,True)]).xf(AM,O),'kasten')
    p.add(ext(rrect(46,30,3),30.5,33.5,1,k=1).xf(AM,l((-12,8,0))),'schwarz');p.add(ext(rrect(38,22,1.6),33.4,33.9,.1,k=1,bot=False).xf(AM,l((-12,8,0))),'glas2');p+=schrift('96.4 V',7.4,AM@rotm((0,0,1),180),l((-12,8,34)))
    p.add(ext(rrect(34,28,7),30,46,2,k=1).xf(AM,l((26,18,0))),'schwarz')
    for a,b in((-7,-5),(7,-5),(-7,6),(7,6)):p.add(rev([(4.4,46),(4.4,46.3),(0,46.3)],12).xf(AM,l((26+a,18+b,0))),'messing')
    c=spline([(-52,-22,20),(-54,-22,40),(-38,-22,60),(0,-22,68),(38,-22,60),(54,-22,40),(52,-22,20)],23);p.add(sweep(c,rrect(3.6,26,1.5,45),up=V3([0,1.,0])).xf(AM,O),'gummi');p+=schrift('RACE',13,AM@rotm((0,0,1),180),l((0,-22,70)),'rot')
    for s in(1,-1):p.add(rev([(7,0),(6.4,2.4),(0,3.4)],18).xf(AM@aim((s,0,.12)),l((s*54.6,-22,34))),'edelstahl')
    B.an('frame',p)
# ================================================================ Controller
CM=np.stack([V3([-1.,0,0]),RAH.SGU,RAH.SGN],1);CO=RAH.SGM                              # lokal von vorn gesehen: x rechts im Bild, y hoch, z nach vorn; Nullpunkt = Mitte der Vorderseite ab Werk
CQ=CM@np.stack([(-1.,0,0),(0,0,1.),(0,1.,0)],1)                                         # Querschnitt (x,z) wird laengs y gezogen
def cl(x,y,z):return CO+CM@V3([x,y,z],float)
def kamm(w,h,z0,zf,zs,n,b=.5,y=0.):
    """Rippenkoerper: n senkrechte Rippen, Rippengrund zf, Spitzen zs"""
    t=w/n;o=[]
    for i in range(n):x=-w/2+i*t;o+=[(x+t*(.5-b/2-.03),zf),(x+t*(.5-b/2+.03),zs),(x+t*(.5+b/2-.03),zs),(x+t*(.5+b/2+.03),zf)]
    return ext(ccw(V3([(-w/2,z0),(w/2,z0),(w/2,zf)]+o[::-1]+[(-w/2,zf)])),y-h/2,y+h/2,.5,k=1).xf(CQ,CO)
def ctl_halter(p,x=54.,platte=True,m='schwarz',h=236.):
    """zwei gefraeste Seitenplatten mit Dreiecksfenstern, je zwei Schrauben in den Controller und oben und unten an den Rahmenhaltern"""
    q=P()
    if platte:
        A=CM@np.stack([(0,1.,0),(0,0,1.),(1.,0,0)],1);o=Polygon(fillet([(-h/2-4,-34),(h/2+4,-34),(h/2+4,-12),(h/2-20,-4),(-h/2+20,-4),(-h/2-4,-12)],[5,5,5,8,8,5],24,True));L=[]
        for k in range(5):
            a=-h/2+18+k*(h-36)/5;b=a+(h-36)/5;t=Polygon([(a+4,-30),(b-4,-30),((a+b)/2,-9)] if k%2==0 else [(a+4,-9),(b-4,-9),((a+b)/2,-30)]);L.append(weich(t.buffer(-1.),1.4))
        g=o.difference(unary_union(L));q.add(vieleck(g,x,x+3.6,.8).xf(A,CO),m)
        for a in(-h/2+6,h/2-6):q+=bolt(5,9,3,typ='inbus').xf(A,CO+A@V3([a,-20,x+3.6]))
    if platte:q=q.both()
    e=P();e+=(seite([(212,488),(176,482),(150,500),(146,480),(180,458),(208,466)],54.5,58,'plastik',.8,5));e+=inbus((58,187,473),(1,0,0),6);e+=(seite([(218,690),(176,712),(170,698),(196,668),(214,668)],54.5,58,'plastik',.8,5));e+=inbus((58,204,680),(1,0,0),6)
    p+=q;p+=e.both()
def ctl_kabel(p,h,oben=True,stecker_='zeiger',zahl=5,z=-17.,b=17.):
    """unten Bolzen mit Mutter und Kabelschuh: drei Phasen zum Motor, Plus und Minus zum Akku; oben graue und schwarze Stecker mit dem Kabelbaum"""
    X=[(i-(zahl-1)/2)*b for i in range(zahl)];ziel={0:(30,152,432),1:(10,152,432),2:(-12,152,432)};sch=('nitro','dekorw','zeiger')
    p.add(ext(rrect(zahl*b+8,24,4),-h/2-5,-h/2+1,1,k=1).xf(CM@np.stack([(1.,0,0),(0,0,-1.),(0,1.,0)],1),cl(0,0,z)),'schwarz')
    for i,x in enumerate(X):
        o=cl(x,-h/2-5,z);p.add(rev([(4,0),(4,12),(3.4,12.8),(0,12.8)],12).xf(aim(-RAH.SGU),o),'messing');p.add(hexa(12,5,.7,beide=True).xf(aim(-RAH.SGU),o-RAH.SGU*4.6),'schraube')
        R=np.stack([-RAH.SGN,np.cross(-RAH.SGU,-RAH.SGN),-RAH.SGU],1);p.add(vieleck(Point(0,0).buffer(8,quad_segs=5).union(box(0,-4.6,17,4.6)).difference(Point(0,0).buffer(4.1,quad_segs=3)),2.2,4.6,.4).xf(R,o),'edelstahl')
        k=o-RAH.SGU*3.4-RAH.SGN*15
        if i in(0,1,2):
            e=V3(ziel[2-i],float) if X[0]<0 else V3(ziel[i],float);e=V3(ziel[i],float);k2=k-RAH.SGN*13;p.add(tube([k,k2],6.2,9),sch[i]);p.add(tube([k2-RAH.SGN*-2,k2-RAH.SGN*8-RAH.SGU*3,e+V3([0,2,3]),e+V3([4,-38,-28]),e+V3([6,-60,-52])],5.6,9,fil=12),'zeiger' if i<2 else 'kabel')
        else:
            k2=k-RAH.SGN*12;p.add(tube([k,k2],6.2,12),'zeiger' if i==3 else 'schwarz');p.add(tube([k2+RAH.SGN*2,k2-RAH.SGN*10,k2-RAH.SGN*16+RAH.SGU*18,V3([k2[0],168,470]),V3([k2[0]*.9,168,520])],5.2,9,fil=11),'zeiger' if i==3 else 'kabel')
    if oben:
        for x,m,y in((-34,'plastik',0),(-10,'gabelalu',0),(14,'gabelalu',1),(36,stecker_,2)):
            p.add(ext(rrect(19,20,3),0,23,1.5,k=1).xf(aim(RAH.SGU,(0,1,0)),cl(-x,h/2-1,-20)),m);b_=cl(-x,h/2+21,-20);p.add(tube([b_,b_+RAH.SGU*16,V3([x*.8,196,max(752.,b_[2]+24)]),V3([x*.55,214,798])],(3.4,3.4,3.6,5.2)[int(y)] if y else 4.4,8,fil=12),'zeiger' if y==2 else 'kabel')
@teil('controller','er_con_x9000',E,farbe=['#b9bdc2',.2,.4])
def _(B):
    """EBMX X-9000 V3 mit Einbausatz fuer den E Ride (gritshift.com/products/ebmx-e-ride-pro-sr-x9000-v3-controller-mount-kit): schmaler hoher Kasten, ganze Front feine Rippen, silberne Schrauben, zwei Ohren oben, Seitenplatten mit Dreiecken"""
    h=236.;p=P((kamm(92,h-14,-22,-7.5,0,23,.5),'kasten',None));Q=Polygon(rrect(107,h,6)).difference(Polygon(rrect(92.4,h-14.4,2.5)));p.add(vieleck(Q,-22,-1.2,1.).xf(CM,CO),'kasten');p.add(ext(rrect(104,h-6,6),-43,-21,2.,k=1).xf(CM,CO),'plastik')
    for x in(-49.8,49.8):
        for y in(-h/2+8,-h/6,h/6,h/2-8):p+=bolt(4,6.6,1.6,typ='inbus',washer=False).xf(CM,cl(x,y,-1.3))
    # helles Streifenmuster auf den Rippenspitzen: vier schraege Balken
    t=92/23.
    for k in range(4):
        for i in range(23):
            x=-46+(i+.5)*t;y=-34+k*17+x*.42;b=6.4
            if abs(y)<h/2-12 and abs(x)<34:p.add(ext(ccw(V3([(x-t*.24,y-b/2-.4),(x+t*.24,y-b/2+.4),(x+t*.24,y+b/2+.4),(x-t*.24,y+b/2-.4)])),-.2,.35,.05,k=1,bot=False).xf(CM,CO),'rot')
    p.add(ext(rrect(64,17,2),-6,.6,.8,k=1).xf(CM,cl(0,70,0)),'kasten');p+=schrift('X-9000',12,CM,cl(0,70,.7),'rot')
    for s in(1,-1):p.add(vieleck(Point(s*36,h/2+9).buffer(9,quad_segs=6).union(box(s*36-9,h/2-4,s*36+9,h/2+9)).difference(Point(s*36,h/2+10).buffer(3.6,quad_segs=4)),-20,-12,1.).xf(CM,CO),'kasten')
    ctl_halter(p,54.2);ctl_kabel(p,h);B.an('frame',p,o=CO)
@teil('controller','er_con_tc500',E,farbe=['#e8641a',.1,.4])
def _(B):
    """TC500 (Torp): kompakter schwarzer Alublock, wenige kraeftige Rippen links und rechts, glattes Mittelfeld mit Schrift und Farbstreifen"""
    h=196.;p=P((ext(rrect(104,h,7),-30,-9,1.6,k=2).xf(CM,CO),'kasten',None));p.add(ext(rrect(100,h-8,6),-43,-29.6,1.4,k=1).xf(CM,CO),'plastik')
    for x in(-45,-37.5,-30,30,37.5,45):p.add(ext(rrect(3.6,h-26,1.7),-10,0,1.,k=1).xf(CM,cl(x,0,0)),'kasten')
    p.add(ext(rrect(50,h-30,5),-10,-3,1.4,k=1).xf(CM,CO),'kasten');p.add(ext(rrect(5,h-44,2),-3.2,-2.4,.2,k=1).xf(CM,cl(-18,0,0)),'rot');R=CM@rotm((0,0,1),-90);p+=schrift('TC500',25,R,cl(5,0,-2.9),'dekorw')
    knopf(p,CM,CO,[(x,y,-9) for x in(-46,46) for y in(-h/2+6.5,h/2-6.5)]);ctl_halter(p,54.2,h=h);ctl_kabel(p,h);B.an('frame',p,o=CO)
@teil('controller','er_con_tc1000',E,farbe=['#1445b8',.75,.28])
def _(B):
    """TC1000 (Torp): grosser blau eloxierter Alublock, Rippen in drei Feldern, gefraestes Schriftfeld in der Mitte, umlaufende Fase mit blankem Rand"""
    h=246.;p=P((ext(rrect(107,h,8),-32,-10,2.4,k=2).xf(CM,CO),'rot',None));p.add(ext(rrect(102,h-8,6),-43,-31.6,1.4,k=1).xf(CM,CO),'schwarz')
    for y0,y1 in((-h/2+13,-31),(31,h/2-13)):
        for i in range(11):
            x=(i-5)*8.6;c=abs(x)*.42 if y0>0 else 0;d=abs(x)*.42 if y0<0 else 0;p.add(ext(ccw(fillet([(x-2.1,y0+c),(x+2.1,y0+c),(x+2.1,y1-d),(x-2.1,y1-d)],1.6,45,True)),-11,0,.9,k=1).xf(CM,CO),'rot')
    p.add(ext(fillet([(-48,-17),(0,-24),(48,-17),(48,17),(0,24),(-48,17)],5,24,True),-11,-2,1.6,k=2).xf(CM,CO),'rot');p+=schrift('TC1000',18,CM,cl(0,0,-1.95),'dekorw')
    knopf(p,CM,CO,[(x,y,-10) for x in(-47,47) for y in(-h/2+7,0-58,58,h/2-7)],5,8.6,2.4);ctl_halter(p,54.2,h=h);ctl_kabel(p,h,zahl=5);B.an('frame',p,o=CO)
@teil('controller','er_con_aetos',E,farbe=['#c79a3c',.9,.26])
def _(B):
    """Aetos: dicker Rennblock, Nadel-Kuehlkoerper aus vielen kleinen Tuermen, goldene Kopfplatten, Hauptsicherung und Alarmschild"""
    h=250.;p=P((ext(rrect(107,h-36,4),-32,-14,1.4,k=1).xf(CM,CO),'schwarz',None));p.add(ext(rrect(102,h-10,5),-43,-31.6,1.4,k=1).xf(CM,CO),'plastik');nadel=ext(rrect(7.4,7.4,1.4,90),-14.4,0,1.1,k=1,bot=False)
    for i in range(9):
        for j in range(15):
            x,y=(i-4)*11.4,(j-7)*11.8
            if abs(y)>20 or abs(x)>90:p.add(nadel.xf(t=(x,y,0)).xf(CM,CO),'schwarz')
    for s in(1,-1):
        p.add(ext(fillet([(-53.5,s*(h/2-34)),(53.5,s*(h/2-34)),(53.5,s*(h/2-3)),(40,s*(h/2)),(-40,s*(h/2)),(-53.5,s*(h/2-3))] if s>0 else [(-53.5,s*(h/2-34)),(-53.5,s*(h/2-3)),(-40,s*h/2),(40,s*h/2),(53.5,s*(h/2-3)),(53.5,s*(h/2-34))],[3,3,6,6,6,6],24,True),-34,-3,2.4,k=2).xf(CM,CO),'rot');knopf(p,CM,CO,[(x,s*(h/2-17),-3) for x in(-44,44)],6,10,3)
    p.add(ext(rrect(107,36,4),-20,-3,2.,k=2).xf(CM,CO),'rot');p+=schrift('AETOS',21,CM,cl(0,0,-2.95),'schwarz');p+=schrift('76 kW',11,CM,cl(0,h/2-17,-2.95),'schwarz')
    ctl_halter(p,54.2,h=h,m='rot');ctl_kabel(p,h);B.an('frame',p,o=CO)
# ================================================================ Motor
MR=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1);ML=np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([-1.,0,0])],1);MOT=RAH.MOT    # Blick von aussen: x lesen, y hoch, z nach aussen
def mot_seite(s):return MR if s>0 else ML
def ringstueck(g,h0,h1,bev=.7):return vieleck(g,h0,h1,bev,1,False)
def trommel(p,art='ringe',m='kasten',b=58.,R=82.):
    if art=='ringe':
        pr=[(0,-b),(76,-b),(R,-b+4)];n=int((2*b-10)/9.4)
        for i in range(n):x=-b+7+i*9.4;pr+=[(R-6,x-1.6),(R,x-.6),(R,x+2.0),(R-6,x+3.)]
        pr+=[(R,b-4),(76,b),(0,b)];p.add(rev(pr,-32).xf(AX,MOT),m)
    elif art=='laengs':
        pt=[]
        for i in range(40):
            for t,r in((-.42,R-6),(-.2,R),(.2,R),(.42,R-6)):a=2*math.pi*(i+t)/40;pt.append((r*math.cos(a),r*math.sin(a)))
        p.add(ext(ccw(V3(pt)),-b,b,.6,k=1).xf(MR,MOT),m)
    else:p.add(rev([(0,-b),(74,-b),(78,-b+3),(78,-22),(R,-20),(R,20),(78,22),(78,b-3),(74,b),(0,b)],-48).xf(AX,MOT),m)
def mot_kabel(p,farben=('dekorw','zeiger','nitro')):
    """drei Phasenkabel mit farbigen Huelsen aus der Verschraubung am Motorgehaeuse nach vorn zum Controller"""
    p+=RAH.motorkabel()
    for x,m in zip((30,10,-12),farben):p.add(tube([(x+3.4,120,408),(x+4.6,106,394)],7.2,10),m)
def verschr(p,M,o,m='gabelalu',r=8.):p.add(rev([(r,0),(r,4),(r-1.2,5),(r-1.2,12),(r-3,14.5)],10).xf(M,o),m)
def flansch(p,M,n,m,a0=0.,Rn=86.,z=-13.,d=6):
    g=Point(0,0).buffer(84,quad_segs=14);o=[]
    for i in range(n):
        a=rad(a0+360*i/n);c=Point(Rn*math.cos(a),Rn*math.sin(a));o.append(c.buffer(8.,quad_segs=5).union(LineString([(74*math.cos(a),74*math.sin(a)),(c.x,c.y)]).buffer(8.)));
    g=weich(unary_union([g]+o),3.);p.add(vieleck(g,z-9,z,1.2).xf(M,MOT),m)
    for i in range(n):a=rad(a0+360*i/n);p+=bolt(d,10,4,typ='inbus').xf(M,MOT+M@V3([Rn*math.cos(a),Rn*math.sin(a),z]))
@teil('motor','er_mot_xlb',E,farbe=['#c01818',.75,.28])
def _(B):
    """EBMX XLB-60 Race (chargedcycleworks.com/products/ebmx-xlb-60-race-motor-kit-air-cooled): Ringrippen, Deckel mit zehn Taschen, farbige Kappe mit Arm zum Rand, silberne Kabelverschraubung, acht Ohren"""
    p=P();trommel(p,'ringe');mot_kabel(p)
    for s in(1,-1):
        M=mot_seite(s);O=MOT+M@V3([0,0,80.]);flansch(p,M,8,'kasten',22.5,z=69.);p.add(lathe([(0,-14),(83,-14),(83,-3.4),(81.6,-2),(0,-2)][1:],56,.6).xf(M,O),'kasten');T=[]
        for k in range(10):a=36*k;T.append(weich(bogen(52,75.5,a+4.2,a+31.8,6),2.6))
        g=Point(0,0).buffer(81,quad_segs=16).difference(unary_union(T)).difference(Point(0,0).buffer(30,quad_segs=10));p.add(vieleck(g,-3,3.4,1.).xf(M,O),'kasten')
        arm=Polygon([(-9,30),(9,30),(12,79),(-12,79)]);k_=weich(Point(0,0).buffer(42,quad_segs=14).union(affinity.rotate(arm,-52 if s>0 else 40,origin=(0,0))),4.);p.add(vieleck(k_,3.,6.8,1.4,2).xf(M,O),'rot');p.add(lathe([(30,6.6),(30,9),(28.6,10.2),(0,10.2)],40,.5).xf(M,O),'rot') if s>0 else p.add(lathe([(26,6.6),(25,8.4),(0,8.4)],36,.4).xf(M,O),'rot')
        for i in range(6):a=rad(60*i+30);p+=bolt(4,6.8,2.2,typ='inbus',washer=False).xf(M,O+M@V3([36*math.cos(a),36*math.sin(a),6.8]))
        if s>0:p+=schrift('XLB-60',11,M,O+M@V3([0,0,10.2]),'dekorw')
    n=unit(V3([0,.8,.6]));verschr(p,aim(n,(1,0,0)),MOT+n*78+V3([34,0,0]));B.an('frame',p,o=MOT)
@teil('motor','er_mot_tm40',E,farbe=['#c9ccd0',.95,.24])
def _(B):
    """TM40: glatter schwarzer Aussenmantel, silberne Deckel mit geschwungenen, gefraesten Rippen, vertiefte Mitte mit Typenschild"""
    p=P();trommel(p,'laengs');mot_kabel(p,('schwarz','rot','schwarz'))
    for s in(1,-1):
        M=mot_seite(s);O=MOT+M@V3([0,0,80.]);flansch(p,M,6,'rot',0.,z=69.);p.add(lathe([(82.6,-14),(83.4,-13),(83.4,-1.4),(81.6,0),(77.5,0),(76,-5),(34,-5),(33,-2),(0,-2)],60,.6).xf(M,O),'rot')
        for i in range(24):
            t=np.linspace(0,1,8);r=36+40*t;a=np.radians(15*i+34*t);c=np.c_[r*np.cos(a),r*np.sin(a)];q=LineString(c).buffer(1.9,quad_segs=2);p.add(vieleck(q,-5.4,4.4-0*1.,.9,1,False).xf(M,O),'rot')
        p.add(lathe([(33.5,-3),(33.5,5),(32,6.4),(25,6.4),(24,4.6),(0,4.6)],44,.5).xf(M,O),'schwarz')
        for i in range(4):a=rad(90*i+45);p+=bolt(4,6.6,2,typ='inbus',washer=False).xf(M,O+M@V3([28.8*math.cos(a),28.8*math.sin(a),6.3]))
        if s>0:p+=schrift('TM40',12.5,M,O+M@V3([0,0,4.6]),'dekorw')
    n=unit(V3([0,.8,.6]));verschr(p,aim(n,(1,0,0)),MOT+n*78+V3([34,0,0]));B.an('frame',p,o=MOT)
def blitz(r0,r1,a,n=4,q=9.):
    """gezackte Rille von innen nach aussen"""
    t=np.linspace(0,1,n+1);r=r0+(r1-r0)*t;w=np.radians(a+np.array([0]+[q*(1 if i%2 else -1) for i in range(1,n)]+[0]));return LineString(np.c_[r*np.cos(w),r*np.sin(w)]).buffer(1.5,cap_style=2,join_style=2)
@teil('motor','er_mot_ryuga',E,farbe=['#1b53c9',.8,.24])
def _(B):
    """Ventus Ryuga (revrides.com/products/ventus-ryuga-52kw): kleiner Durchmesser, Laengsrippen rundum, schwarzer Schraegring, runde farbige Kappe mit acht kleinen Schrauben und gezackten Rillen, drei Ohren"""
    p=P();trommel(p,'laengs',R=79.);mot_kabel(p)
    for s in(1,-1):
        M=mot_seite(s);O=MOT+M@V3([0,0,80.]);flansch(p,M,3,'kasten',90.,z=66.);p.add(lathe([(80,-16),(81,-15),(81,-9),(65,1.6),(63.4,1.6),(62.6,0),(0,0)],56,.6).xf(M,O),'kasten')
        k_=Point(0,0).buffer(61.6,quad_segs=16).difference(unary_union([blitz(25,57,45*i+(22.5),5,7.) for i in range(8)]));p.add(vieleck(k_,-1,4.4,1.3,2,False).xf(M,O),'rot');p.add(rev([(62,-1),(62,1),(0,1)],40).xf(M,O),'schwarz')
        for i in range(8):a=rad(45*i);p+=bolt(4,6.8,2,typ='inbus',washer=False).xf(M,O+M@V3([52*math.cos(a),52*math.sin(a),4.3]))
        p.add(lathe([(22,4),(22,6.6),(20.8,7.8),(0,7.8)],34,.5).xf(M,O),'rot')
        if s>0:p+=schrift('RYUGA',9.4,M,O+M@V3([0,0,7.8]),'dekorw')
    n=unit(V3([0,.8,.6]));verschr(p,aim(n,(1,0,0)),MOT+n*76+V3([34,0,0]));B.an('frame',p,o=MOT)
@teil('motor','er_mot_ryuga81',E,farbe=['#d0d3d7',.95,.2])
def _(B):
    """wassergekuehlte Rennausfuehrung (wie EBMX XLB-60 liquid cooled): glatter Kuehlmantel mit zwei Messinganschluessen und Schlaeuchen, gewoelbter Deckel mit gebogenen Rippen, Schraubenkranz"""
    p=P();trommel(p,'glatt');mot_kabel(p,('dekorw','nitro','gelbzink'))
    for s in(1,-1):
        M=mot_seite(s);O=MOT+M@V3([0,0,80.]);flansch(p,M,8,'schwarz',22.5,z=69.);p.add(lathe([(83,-14),(84,-13),(84,-6),(82,-3.4),(76,-2.6),(60,1),(44,3.4),(43,1.6),(0,1.6)],60,.6).xf(M,O),'rot')
        for i in range(12):
            t=np.linspace(0,1,7);r=46+30*t;a=np.radians(30*i-40*t);z=np.interp(r,[44,60,76],[3.4,1.,-2.6]);c=np.c_[r*np.cos(a),r*np.sin(a),z+.6];p.add(sweep(c,rrect(3.6,6.4,1.4,45),up=V3([0,0,1.])).xf(M,O),'rot')
        for i in range(12):a=rad(30*i+12);p+=bolt(4,7,2.4,typ='inbus',washer=False).xf(M,O+M@V3([80*math.cos(a),80*math.sin(a),-3.4]))
        p.add(lathe([(41,1),(41,5.4),(39.8,6.6),(0,6.6)],48,.5).xf(M,O),'schwarz')
        if s>0:p+=schrift('81 kW',14,M,O+M@V3([0,4,6.6]),'rot');p+=schrift('RYUGA R',6.4,M,O+M@V3([0,-10,6.6]),'dekorw')
    n=unit(V3([0,.8,.6]));verschr(p,aim(n,(1,0,0)),MOT+n*74+V3([34,0,0]))
    for x,w in((-34,-6.),(-52,20.)):
        n=V3([0,math.cos(rad(w)),math.sin(rad(w))]);o=MOT+n*80+V3([x,0,0]);p.add(rev([(9,-3),(9,4),(6.4,5),(6.4,16),(5,17)],8).xf(aim(n),o),'messing');e=V3([-66 if x<-40 else -52,150,436+(16 if x<-40 else 0)]);p.add(tube([o+n*8,o+n*24,(o+n*24+e)/2+V3([0,6,6]),e],7.6,10,fil=12),'gummi_flex')
    B.an('frame',p,o=MOT)
@teil('motor','er_mot_deckel',E,farbe=['#7a2bd0',.8,.24],mit=['motor__stock'],ohne=['motor__stock'])
def _(B):
    """gefraeste Deckel ueber dem Serienmotor (wie KyVex, chargedcycleworks.com): Sechseck mit Durchbruechen und zwei Ohren"""
    p=P()
    for s in(1,-1):
        M=mot_seite(s);O=MOT+M@V3([0,0,86.6 if s>0 else 86.6]);h=Polygon([(56*math.cos(rad(60*i+30)),56*math.sin(rad(60*i+30))) for i in range(6)])
        g=weich(unary_union([h]+[affinity.rotate(box(48,-8,72,8).union(Point(72,0).buffer(8.)),w,origin=(0,0)) for w in(28,208)]),3.);L=[weich(Polygon([(22*math.cos(rad(a+6)),22*math.sin(rad(a+6))),(43*math.cos(rad(a+5)),43*math.sin(rad(a+5))),(46*math.cos(rad(a+30)),46*math.sin(rad(a+30))),(43*math.cos(rad(a+55)),43*math.sin(rad(a+55))),(22*math.cos(rad(a+54)),22*math.sin(rad(a+54)))]),2.) for a in range(0,360,60)]
        g=g.difference(unary_union(L));p.add(vieleck(g,0,5.,1.3,2).xf(M,O),'rot');p.add(lathe([(14,4.8),(14,6.4),(13,7.4),(0,7.4)],30,.4).xf(M,O),'rot')
        for w in(28,208):a=rad(w);p.add(rev([(6,-18),(6,.2)],12).xf(M,O+M@V3([72*math.cos(a),72*math.sin(a),0])),'edelstahl');p+=bolt(5,9,3.4,typ='inbus').xf(M,O+M@V3([72*math.cos(a),72*math.sin(a),5]))
    B.an('frame',p,o=MOT)
# ================================================================ Kuehlung
@teil('kuehlung','er_kue_lamellen',E,farbe=['#c5c8cc',.95,.3])
def _(B):
    """Alu-Kuehlkoerper mit Laengsrippen, mit vier Schrauben auf die Unterseite des Controllers gesetzt; Leitpaste und Rand sichtbar"""
    y0=-62.;p=P((ext(rrect(100,96,3),1.2,4.6,.8,k=1).xf(CM,cl(0,y0,0)),'rot',None));p.add(ext(rrect(97,93,3),0,1.4,0,k=1).xf(CM,cl(0,y0,0)),'dekorw')
    n=15
    for i in range(n):x=(i-(n-1)/2)*6.4;p.add(ext(ccw(V3([(x-1.3,-46),(x+1.3,-46),(x+1.3,46),(x-1.3,46)])),4,18 if abs(x)<44.9 else 12,.7,k=1).xf(CM,cl(0,y0,0)),'rot') if abs(x)<43 or 1 else None
    for x in(-41.6,41.6):
        for y in(-41,41):p.add(rev([(5.6,4),(5.6,18.6),(0,18.6)],14).xf(CM,cl(x,y0+y,0)),'rot');p+=bolt(4,7.4,3,typ='inbus').xf(CM,cl(x,y0+y,18.5))
    B.an('frame',p,o=CO)
@teil('kuehlung','er_kue_luefter',E)
def _(B):
    """zwei 80er Luefter auf einem gekanteten Blech vor dem Controller, Drahtgitter, sieben gebogene Fluegel, Kabel nach oben"""
    p=P();y0=-28.;R=CM;g=Polygon(rrect(96,176,6)).difference(unary_union([Point(0,s*42).buffer(37.6,quad_segs=10) for s in(1,-1)]));p.add(vieleck(g,1.6,3.6,.5).xf(R,cl(0,y0,0)),'edelstahl')
    for s in(1,-1):
        O=cl(0,y0+s*42,0);f=Polygon(rrect(80,80,6)).difference(Point(0,0).buffer(37.4,quad_segs=12));p.add(vieleck(f,3.8,17.6,1.2).xf(R,O),'schwarz');p.add(rev([(0,6),(16,6),(16,15),(14.6,16.4),(0,16.4)][1:],24).xf(R,O),'schwarz');p.add(rev([(11,16.4),(11,16.7),(0,16.7)],20).xf(R,O),'dekorw')
        for i in range(7):
            w=360/7*i;q=ccw(V3([pol(15,w),pol(26,w+4),pol(36,w+2),pol(36,w+34),pol(26,w+38),pol(15,w+36)]));a=ext(q,0,1.4,.4,k=1);r=np.hypot(a.V[:,0],a.V[:,1]);b_=(np.degrees(np.arctan2(a.V[:,1],a.V[:,0]))-w+20)%360-20;a.V[:,2]+=6+b_*.21;p.add(a.xf(R,O),'schwarz')
        for r in(13,22,31):c=np.c_[r*np.cos(np.linspace(0,2*np.pi,25)),r*np.sin(np.linspace(0,2*np.pi,25)),np.full(25,18.)];p.add(tube([O+R@k for k in c],.9,5),'edelstahl')
        for w in(45,135,225,315):
            d=V3([math.cos(rad(w)),math.sin(rad(w)),0]);p.add(tube([O+R@(d*9+V3([0,0,18.])),O+R@(d*47+V3([0,0,18.]))],.9,5),'edelstahl');p+=bolt(4,6.8,2.2,typ='inbus',washer=False).xf(R,O+R@(d*49.4+V3([0,0,17.5])))
    p.add(tube([cl(38,y0+80,10),cl(44,y0+96,8),cl(52,y0+118,-4),cl(50,y0+150,-14)],2.6,7,fil=10),'kabel')
    for x in(-43,43):
        for y in(-82,82):p+=bolt(5,8.4,2.8,typ='inbus').xf(R,cl(x,y0+y,3.6))
    B.an('frame',p,o=CO)
@teil('kuehlung','er_kue_wasser',E,farbe=['#c5c8cc',.95,.28])
def _(B):
    """kleiner Alukuehler auf Haltern vor dem Controller, Deckel mit Verschluss, Schlaeuche an der Seite herunter zu Pumpe und Motor"""
    p=P();y0=48.;h=118.;b=100.;O=cl(0,y0,0);R=CM;p.add(ext(rrect(b,h-26,2),3,16,.6,k=1).xf(R,O),'schwarz');n=11
    for i in range(n):p.add(ext(rrect(b-2,2.6,1.),2.4,17.,.4,k=1).xf(R,O+R@V3([0,(i-(n-1)/2)*8.4,0])),'rot')
    w=26
    for i in range(n-1):
        y=(i-(n-2)/2)*8.4;x=np.linspace(-b/2+2,b/2-2,w*2+1);z_=V3([(a,y+(2.6 if k%2 else -2.6),16.4) for k,a in enumerate(x)]);p.add(sweep(z_,V3([(-.25,-1.4),(.25,-1.4),(.25,1.4),(-.25,1.4)]),up=V3([0,0,1.])).xf(R,O),'alu')
    for s in(1,-1):p.add(ext(rrect(b+8,17,6),1.6,18.4,2.4,k=2).xf(R,O+R@V3([0,s*(h/2-7),0])),'rot')
    p.add(rev([(9,0),(9,6),(12.4,6),(12.4,13),(11,14.4),(0,14.4)],12).xf(aim(RAH.SGU),O+R@V3([-24,h/2+1,10])),'rot')
    for s in(1,-1):
        for y in(-h/2+12,h/2-12):p.add(ext(rrect(9,16,2),-20,4,.8,k=1).xf(R,O+R@V3([s*(b/2+5),y,0])),'schwarz');p+=bolt(5,8.4,3,typ='inbus').xf(R,O+R@V3([s*(b/2+5),y,18.4 if 0 else 4]))
    for s,ye in((1,1),(-1,-1)):
        a=O+R@V3([s*(b/2+3),ye*(h/2-7),10]);e=RAH.MOT+V3([-s*60,96,60 if s>0 else 44]);a2=a+R@V3([s*15,0,-2]);x=-s*68.;p.add(rev([(6.4,0),(6.4,10)],12).xf(R@aim((s,0,0)),a),'rot')
        p.add(tube([a+R@V3([s*4,0,0]),a2,V3([x,a2[1]-6,a2[2]-26]),V3([x,196,470]),V3([x,150,428]),V3([x*.96,104,398]),V3([x*.9,62,388])],7.4,10,fil=20),'gummi_flex');p.add(rev([(8.6,-4),(8.6,4)],14).xf(R@aim((s,0,0)),a+R@V3([s*8,0,0])),'edelstahl')
    p.add(rev([(0,-18),(16,-18),(17,-17),(17,15),(14,18),(0,18)],24).xf(AX,V3([-56,112,410.])),'schwarz')
    B.an('frame',p,o=CO)
# ================================================================ Riemen und Kette
YZ=V3([[0,0,1.],[1,0,0],[0,1,0]]);PIV=RAH.PIV;AR=RAH.AR;AF=RAH.AF                         # (y,z)-Umriss, Dicke entlang x
def platte_yz(g,x0,x1,bev=.8,k=1):return vieleck(g,x0,x1,bev,k).xf(YZ)
def zahnscheibe(p,c,r,x0,x1,z,m='gefraest',loch=0,speichen=0):
    pt=[]
    for i in range(z):
        for t,q in((-.42,r-2.6),(-.18,r),(.18,r),(.42,r-2.6)):a=2*math.pi*(i+t)/z;pt.append((c[0]+q*math.cos(a),c[1]+q*math.sin(a)))
    g=Polygon(pt)
    if speichen:g=g.difference(unary_union([weich(affinity.translate(bogen(loch+9,r-11,360/speichen*k+7,360/speichen*(k+1)-7,6),*c),2.) for k in range(speichen)]))
    if loch:g=g.difference(Point(c).buffer(loch,quad_segs=5))
    p.add(platte_yz(g,x0,x1,.5),m)
PB=(-150.,425.);PS=(-33.,371.);RB=66.;RS=25.
def umschlag(rb,rs):return Point(PB).buffer(rb,quad_segs=14).union(Point(PS).buffer(rs,quad_segs=8)).convex_hull
@teil('primaer','er_pri_welle',E,farbe=['#c01818',.8,.26])
def _(B):
    """offener gefraester Riemendeckel (Prickly Motorsports, chargedcycleworks.com): rundes Feld mit fuenf Langfenstern, zwei Ohren, darunter breiter Zahnriemen auf verzahnten Raedern"""
    p=P();p.add(platte_yz(umschlag(75,42).simplify(.1),-43,-40,.6),'schwarz')
    b=umschlag(RB+3.4,RS+3.4).simplify(.08);p.add(platte_yz(b.difference(umschlag(RB+.2,RS+.2)),-62,-44,.6),'gummi');zahnscheibe(p,PB,RB,-61,-45,52,'gefraest',14,5);zahnscheibe(p,PS,RS,-61,-45,20,'gefraest')
    # Zaehne des Riemens auf den freien Strecken
    c=Point(PB);F=[];a=0
    for k in range(5):F.append(weich(affinity.translate(bogen(36,60,72*k+13,72*k+59,7),*PB),5.))
    g=Point(PB).buffer(74,quad_segs=16).union(umschlag(30,18)).union(Point(PS).buffer(40,quad_segs=10))
    for w in(100,215):a=rad(w);g=g.union(LineString([PB,(PB[0]+80*math.cos(a),PB[1]+80*math.sin(a))]).buffer(8.))
    g=weich(g,6.).difference(unary_union(F)).difference(weich(Polygon([(-82,414),(-70,386),(-58,381),(-52,398),(-64,408)]),3.)).difference(Point(PB).buffer(11,quad_segs=5));p.add(platte_yz(g,-68,-63,1.3,2),'rot');p.add(platte_yz(Point(PB).buffer(29,quad_segs=10).difference(Point(PB).buffer(17,quad_segs=7)),-70,-67.6,.8),'rot')
    p.add(rev([(11,0),(11,3),(9.6,4),(0,4)],24).xf(aim((-1,0,0)),(-64,)+PB),'schwarz')
    for q in((PB[0]+80*math.cos(rad(100)),PB[1]+80*math.sin(rad(100))),(PB[0]+80*math.cos(rad(215)),PB[1]+80*math.sin(rad(215))),(PS[0]+30,PS[1]+16),(PS[0]+8,PS[1]-31)):
        p.add(rev([(5.5,0),(5.5,22)],10).xf(aim((-1,0,0)),(-42,)+tuple(q)),'edelstahl');p+=bolt(5,9,3.4,typ='inbus').xf(aim((-1,0,0)),(-68,)+tuple(q))
    B.an('frame',p,o=PIV)
class _KS:
    """andere Zaehnezahl oder Teilung fuer die Bauteile aus moped_eride_rad.py, danach wieder wie ab Werk"""
    def __init__(s,z,teil=12.7):s.z,s.t=z,teil
    def __enter__(s):s.a=(RAD.R1,RAD.ZK,RAD.TEIL);RAD.TEIL=s.t;RAD.ZK=s.z;RAD.R1=s.t/(2*math.sin(math.pi/s.z));return RAD.R1
    def __exit__(s,*a):RAD.R1,RAD.ZK,RAD.TEIL=s.a
@teil('primaer','er_pri_kette',E,farbe=['#2a2c30',.6,.4])
def _(B):
    """Kettenumbau: grosses Kettenrad und Kette statt Riemen, gefraester Deckel nur ueber dem vorderen Ritzel, Rest offen mit Buegel"""
    p=P();p.add(platte_yz(umschlag(76,42).simplify(.1),-43,-40,.6),'gefraest')
    with _KS(48,7.774+.6) as r:                                                              # schmale Rennkette mit kurzer Teilung
        k=RAD.kette((0,)+PB,(0,)+PS,24.6,x=-53.);p+=k.re(messing='kette' if 0 else 'gelbzink',stahl='edelstahl')
        pt=[]
        for i in range(48):
            for t,q in((-.5,r-3.4),(-.26,r-2.4),(-.08,r+2.2),(.08,r+2.2),(.26,r-2.4)):a=2*math.pi*(i+.5+t)/48;pt.append((PB[0]+q*math.cos(a),PB[1]+q*math.sin(a)))
        g=Polygon(pt).difference(unary_union([weich(affinity.translate(bogen(24,r-11,60*j+8,60*j+52,7),*PB),3.) for j in range(6)])).difference(Point(PB).buffer(12,quad_segs=5));p.add(platte_yz(g,-55.6,-50.4,.6),'edelstahl')
    for k in range(6):a=rad(60*k);p+=bolt(5,8.6,3,typ='inbus',washer=False).xf(aim((-1,0,0)),(-55.6,PB[0]+18*math.cos(a),PB[1]+18*math.sin(a)))
    c=weich(Point(PS).buffer(43,quad_segs=10).union(Polygon([(-33,330),(-33,414),(-78,424),(-92,392),(-78,372)])),7.);c=c.difference(unary_union([weich(affinity.translate(bogen(16,34,90*k+20,90*k+76,6),*PS),3.) for k in range(4)]));p.add(platte_yz(c,-67,-62,1.3,2),'rot')
    a=np.radians(np.linspace(62,246,13));bu=np.c_[np.full(13,-64.5),PB[0]+80*np.cos(a),PB[1]+80*np.sin(a)];p.add(tube(bu,3.6,8),'rot')
    for q in(bu[0],bu[-1],V3([0,PS[0]+34,PS[1]+14]),V3([0,PS[0]+6,PS[1]-36]),V3([0,-80,414]) if 0 else V3([0,PS[0]-6,PS[1]+37])):p.add(rev([(5.6,0),(5.6,21)],10).xf(aim((-1,0,0)),(-42,q[1],q[2])),'edelstahl');p+=bolt(5,9,3.4,typ='inbus').xf(aim((-1,0,0)),(-67 if q[0]==0 else -65,q[1],q[2]))
    B.an('frame',p,o=PIV)
def krad(z,stil,m):
    """Kettenrad 428 mit z Zaehnen, fuenf Schrauben auf Lochkreis 76, drei Machart: stahl (Doppelarme), alu (Speichen mit Fenstern), leicht (grosse Dreiecke)"""
    R=12.7/(2*math.sin(math.pi/z));KX=RAD.KX;pt=[]
    for i in range(z):
        a=2*math.pi*(i+.5)/z;s=2*math.pi/z
        for t,r in((-.5,R-3.6),(-.27,R-2.6),(-.07,R+3.4),(.07,R+3.4),(.27,R-2.6)):pt.append((r*math.cos(a+t*s),r*math.sin(a+t*s)))
    ri=R-(14 if z<46 else 17);L=[]
    for k in range(5):
        c=72*k+90
        if stil=='stahl' and ri>76:L+=[weich(bogen(49,ri,c+10,c+62,8),4.),weich(bogen(60,ri,c-6.4,c+6.4,5),3.)]
        elif stil=='alu':L+=[weich(bogen(50,ri,c+12,c+33,6),3.6),weich(bogen(50,ri,c+39,c+60,6),3.6)] if ri>66 else [weich(bogen(49,ri,c+14,c+58,6),3.)]
        elif stil=='leicht':L+=[weich(Polygon([(50*math.cos(rad(c+14)),50*math.sin(rad(c+14))),(ri*math.cos(rad(c+36)),ri*math.sin(rad(c+36))),(ri*math.cos(rad(c+10)),ri*math.sin(rad(c+10)))]),2.4),weich(Polygon([(50*math.cos(rad(c+58)),50*math.sin(rad(c+58))),(ri*math.cos(rad(c+62)),ri*math.sin(rad(c+62))),(ri*math.cos(rad(c+36)),ri*math.sin(rad(c+36)))][::-1]),2.4),weich(bogen(R*.5+18,ri,c-6,c+6,4),2.) if ri>84 else box(0,0,0,0)]
        else:L+=[weich(bogen(49,ri,c+13,c+59,7),3.)] if ri>54 else []
    g=Polygon(pt).difference(unary_union(L)).difference(Point(0,0).buffer(27,quad_segs=9)).difference(unary_union([Point(38*math.cos(rad(72*k+90)),38*math.sin(rad(72*k+90))).buffer(4,quad_segs=3) for k in range(5)]))
    p=P((vieleck(g,KX-3.2,KX+3.2,.8),m,None))
    p.add(rev([(R-8.4,KX+3.2),(R-9.2,KX+3.9),(R-10.4,KX+3.9),(R-11.2,KX+3.2)],-60),m)
    for k in range(5):c=rad(72*k+90);p+=bolt(8,15,3.2,typ='inbus',washer=False).xf(t=(38*math.cos(c),38*math.sin(c),KX+3.2))
    p+=schrift('%d Z'%z,7.4,np.eye(3),(0,-43.4,KX+3.2),'schwarz' if m!='rot' or 1 else 'dekorw',.25);return p
for z_,st,m_,f_ in((62,'stahl','edelstahl',None),(54,'alu','rot',['#c79a3c',.85,.28]),(52,'stahl','bruenier',None),(50,'alu','rot',['#c01818',.8,.28]),(48,'leicht','rot',['#d0d3d7',.95,.26]),(44,'alu','rot',['#1f63d6',.8,.28]),(40,'voll','rot',['#2a2c30',.7,.34])):
    @teil('kettenrad','er_kra_%d'%z_,E,aus=['kette__'],**({'farbe':f_} if f_ else {}))
    def _(B,z=z_,st=st,m=m_):
        """Kettenrad mit eigener Zaehnezahl (Warp 9, warp9mxproducts; Serie 58) und dazu passend abgelaengte Kette"""
        B.an('wheel_r',RAD.onx(krad(z,st,m),AR),o=AR)
        with _KS(z):k=RAD.kette(AR,PIV,28.5)
        B.an('swingarm',k,'__kette',o=PIV)
ohne_netz('kette','er_ket_gold',E,wie='stock',kette=[['#f0b428',1.,.16],['#26272a',.8,.35]])
ohne_netz('kette','er_ket_renn',E,wie='stock',kette=[['#1b1c1f',.9,.30],['#c9ccd0',1.,.22]],breit=1.22)
@teil('kette','er_ket_fuehrung',E,farbe=['#c01818',.8,.28],aus=['kettenfuehrung'],mit=['kette__stock'])
def _(B):
    """Rennkettenfuehrung (SHE8050, eridepro.com): schwarzer Gleitblock aus Kunststoff in einem gefraesten farbigen Halter unter der Schwinge"""
    y,z=-512.,0.;c=RAD.kette;p=P();a=V3([AR[1],AR[2]]);b=V3([PIV[1],PIV[2]]);d=unit(b-a);n=V3([d[1],-d[0]]);n=n if n[1]<0 else -n;L=np.linalg.norm(b-a);s=(RAD.R1-28.5)/L;o2=d*s+n*math.sqrt(1-s*s);q0=a+o2*RAD.R1;q1=b+o2*28.5;t=.80;m=q0+(q1-q0)*t+V3([0,-5*4*t*(1-t)]);u=unit(q1-q0);w=V3([-u[1],u[0]]);w=w if w[1]>0 else -w
    pt=lambda x,y:tuple(m+u*x+w*y)
    for x0,x1 in((49.4,54.4),(71.8,76.8)):
        g=weich(Polygon([pt(-46,-20),pt(-30,-26),pt(30,-26),pt(46,-20),pt(46,16),pt(34,30),pt(-34,30),pt(-46,16)]),4.);g=g.difference(unary_union([weich(Polygon([pt(c-9,-15),pt(c+9,-15),pt(c+9,-8),pt(c-9,-8)]),2.) for c in(-26,0,26)]));p.add(platte_yz(g,x0,x1,1.1,2),'rot')
    p.add(platte_yz(Polygon([pt(-50,-18),pt(-34,-24),pt(34,-24),pt(50,-18),pt(50,-9),pt(36,-7.4),pt(-36,-7.4),pt(-50,-9)]),54.2,72.,.8),'plastik');p.add(platte_yz(Polygon([pt(-42,19),pt(42,19),pt(34,27),pt(-34,27)]),54.2,72.,.8),'plastik')
    for x in(-36,36):
        for y in(-19.5,23.):
            e=pt(x*.86,y);p+=bolt(5,8.4,3.2,typ='inbus').xf(aim((1,0,0)),(76.8,)+e);p.add(hexa(8,4,.6).xf(aim((-1,0,0)),(49.4,)+e),'schraube')
    # Halter: Steg an der Aussenplatte hoch, Fuss flach unter der Schwinge, zwei Schrauben von unten
    unten=lambda y:float(np.interp(y,[-500,-400,-300,-172],[331,356,379,403]));y0,y1=m[0]-24,m[0]+24;p.add(platte_yz(weich(Polygon([pt(-30,20),pt(30,20),(y1,unten(y1)-1.),(y0,unten(y0)-1.)]),2.),76.6,80.6,.9),'rot')
    e=unit(V3([0,y1-y0,unten(y1)-unten(y0)]));M=np.stack([V3([1.,0,0]),e,np.cross((1.,0,0),e)],1);o=V3([88.,m[0],unten(m[0])]);p.add(ext(rrect(23,54,3),-4.4,-.3,.8,k=1).xf(M,o),'rot')
    for y in(-16,16):p+=bolt(5,8.6,3,typ='inbus').xf(M@rotm((1,0,0),180),o+M@V3([1.5,y,-4.4]))
    B.an('swingarm',p,o=PIV)
def mulde(poly,off,D,n=26):
    """ebenes Blech (u quer, t laengs der Bahn) in die Form des Unterfahrschutzes gekantet: Mitte flach, ab |x|=36 schraeg hoch zur Rahmenkante"""
    s,w,nn,k_=RAH._wanne();UX,UB,W=RAH.U_X,RAH.U_B,54.;f=lambda a,x:np.stack([np.interp(x,s,a[:,j]) for j in range(a.shape[1])],1)
    C=np.c_[np.full(len(s),UX),w];Bk=np.c_[np.full(len(s),UB),k_];nc=np.c_[np.zeros(len(s)),nn];ns=np.cross(Bk-C,np.gradient(C,axis=0));ns/=np.linalg.norm(ns,axis=1,keepdims=True);ns*=np.sign(ns[0,0]);nf=nc+ns;nf/=np.einsum('ij,ij->i',nf,nc)[:,None]
    def lage(V):
        u,t,h=V[:,0],V[:,1],V[:,2]+off;g=np.sign(u);x=np.abs(u);a=np.clip((x-UX)/W,0,None)[:,None];h=h[:,None];b=np.clip(a,0,1)
        q=np.where((x<=UX)[:,None],np.c_[x,f(w,t)]+(np.c_[np.zeros(len(x)),f(nn,t)]*(1-(x/UX)[:,None]**8)+f(nf,t)*(x/UX)[:,None]**8)*h,f(C,t)*(1-a)+f(Bk,t)*a+(f(nf,t)*(1-b)+f(ns,t)*b)*h);q=np.c_[q[:,0]*np.where(g==0,1,g),q[:,1:]];return q
    ts=np.linspace(-2,s[-1]+30,n+1);G=[]
    for u0,u1 in((-200,-UX),(-UX,UX),(UX,200)):
        for t0,t1 in zip(ts[:-1],ts[1:]):
            c=poly.intersection(box(u0,t0,u1,t1));
            for q in(c.geoms if hasattr(c,'geoms') else [c]):
                if q.geom_type=='Polygon' and q.area>1.:G.append(ext(co(q.exterior),0,D,0,[co(i) for i in q.interiors],k=1))
    g=join(G);g.V=lage(g.V);return g,lage
for i,f,art in(('er_sch_bash',['#c5c8cc',.95,.3],'alu'),('er_sch_bash_bunt',['#7a2bd0',.8,.24],'bunt')):
    @teil('buegel',i,E,farbe=f,aus=['unterfahrschutz'])
    def _(B,art=art):
        """Unterfahrschutz aus dickem Alu statt der Serienschale (Heavy Hitter, gritshift.com, 229 $): gekantet, aufgesetzte Kufen oder gefraeste Taschen, Senkschrauben"""
        L=RAH._wanne()[0][-1];W=54.;p=P();a=Polygon([(-36-W,18),(-36-W+16,2),(36+W-16,2),(36+W,18),(36+W,L-46),(66,L-4),(-66,L-4),(-36-W,L-46)]);a=weich(a,8.)
        if art=='alu':
            H=[rrect(9,38,4.4,24,(s*63,t)) for s in(1,-1) for t in(58,112,166,220)]+[rrect(9,46,4.4,24,(x,t)) for x in(-20,20) for t in(140,)]
            g,lage=mulde(a.difference(unary_union([Polygon(h) for h in H])),2.,4.2);p.add(g,'rot')
            for x in(-30,0,30):g,_l=mulde(Polygon([(x-4.5,96),(x+4.5,96),(x+4.5,L-22),(x-4.5,L-22)]) if x==0 else Polygon([(x-4.,30),(x+4.,30),(x+4.,L-22),(x-4.,L-22)]),6.,4.);p.add(g,'plastik')
        else:
            T=[weich(Polygon(q),4.) for s in(1,-1) for q in([(s*44,30),(s*80,38),(s*80,84),(s*44,70)],[(s*44,82),(s*80,96),(s*80,142),(s*44,128)],[(s*44,140),(s*80,154),(s*80,200),(s*44,186)],[(s*44,198),(s*80,212),(s*78,244),(s*44,240)])];Q=[weich(Polygon([(-24,t),(24,t),(24,t+30),(0,t+42),(-24,t+30)]),4.) for t in(76,128,180)]
            g,lage=mulde(a,2.,3.);p.add(g,'rot');g,_l=mulde(a.buffer(-.8).difference(unary_union(T+Q)),5.,3.);p.add(g,'rot')
            for t in(76,128,180):
                for x in(-12,12):
                    g,_l=mulde(Polygon(circle(6.4,14,(x,t+15))),4.9,.3);p.add(g,'schwarz')
        # senkrechte Wangen, mit denen das Blech am Rahmen haengt
        s,w,nn,k_=RAH._wanne();rd=k_[2:-1];ui=V3(RAH.U_I)[::-1];g=Polygon(np.r_[rd,ui[::-1]]).buffer(0);F=[]
        for t0,t1 in((.07,.23),(.29,.45),(.51,.67),(.73,.9)):
            q=lambda c,t:V3([np.interp(t,np.linspace(0,1,len(c)),c[:,j]) for j in(0,1)]);a,b,c,d=q(rd,t0),q(rd,t1),q(ui,t1),q(ui,t0);F.append(weich(Polygon([a+(d-a)*.26,b+(c-b)*.26,c+(b-c)*.24,d+(a-d)*.24]).buffer(-1.),3.))
        k=P((platte_yz(g.difference(unary_union(F)),80.,83.4,.9),'rot',None))
        for y,z in((93,433),(-46,277)):k+=bolt(6,11,3.6,typ='inbus').xf(aim((1,0,0)),(83.4,y,z))
        p+=k.both();z=6.4 if art=='alu' else 8.
        for x,t in((-24,20),(24,20),(-24,L-14),(24,L-14),(-74,L-54),(74,L-54),(-76,22),(76,22)):
            q=V3([[x,t,z-2.],[x+1,t,z-2.],[x,t+1,z-2.]]);k=lage(q);e1=unit(k[1]-k[0]);nq=unit(np.cross(e1,k[2]-k[0]));mi=V3([0,60,400.]);nq=nq if nq@(k[0]-mi)>0 else -nq;p+=bolt(6,11,3,typ='inbus').xf(aim(nq),k[0])
        B.an('frame',p,o=MOT)
# ================================================================ Bremsen
SX=RAD.SX
def bscheibe(p,D,seite,stil='welle',m='gefraest',ms='schwarz',mit_nieten=True,zahl=8):
    """schwimmende Scheibe: Stahlring mit Wellenrand oder rund, Alustern auf den sechs Schrauben der Nabe, Nieten. Lokal im Radsystem (Achse z)"""
    z=SX[seite];R=D/2.;n=180;a=np.linspace(0,2*np.pi,n,endpoint=False);w={'welle':10,'fein':20}.get(stil,0);ra=R-(1.4+1.4*np.cos(a*w) if stil=='fein' else 2.6*(1+np.cos(a*w)) if w else 0*a);ri=R-26.;rq=ri+(2.*np.cos(a*w) if w==10 else 0*a);g=Polygon(np.c_[ra*np.cos(a),ra*np.sin(a)]).difference(Polygon(np.c_[rq*np.cos(a),rq*np.sin(a)]));L=[]
    if stil=='rund':
        k=int(R*2*math.pi/34)
        for i in range(k):
            for j,(r,s) in enumerate(((R-7,0),(R-13.,.28),(R-19,.56))):t=2*math.pi*(i+s)/k;L.append(Point(r*math.cos(t),r*math.sin(t)).buffer(2.3,quad_segs=2))
    else:
        k=20 if stil=='welle' else 30
        for i in range(k):
            t=2*math.pi*(i+.5)/k;r0,r1=(R-19,R-8) if i%2 else (R-21,R-12);L.append(LineString([(r0*math.cos(t),r0*math.sin(t)),(r1*math.cos(t+.09),r1*math.sin(t+.09))]).buffer(2.1,quad_segs=2))
    p.add(vieleck(g.difference(unary_union(L)),z-1.6,z+1.6,.3),m)
    rn=ri+1.;S=Point(0,0).buffer(42,quad_segs=10);A=[]
    for i in range(zahl):
        t=2*math.pi*i/zahl;u=t-.34;A.append(Polygon([(38*math.cos(u-.24),38*math.sin(u-.24)),(rn*math.cos(t-6./rn),rn*math.sin(t-6./rn)),(rn*math.cos(t+6./rn),rn*math.sin(t+6./rn)),(38*math.cos(u+.24),38*math.sin(u+.24))]))
    ring=Point(0,0).buffer(ri-5.,quad_segs=14).difference(Point(0,0).buffer(ri-11.,quad_segs=14)) if R>118 else box(0,0,0,0)
    S=weich(unary_union([S,ring]+A),3.).difference(Point(0,0).buffer(24.8,quad_segs=8));B_=[(35*math.cos(rad(60*k+15)),35*math.sin(rad(60*k+15))) for k in range(6)];S=S.difference(unary_union([Point(q).buffer(3.1,quad_segs=2) for q in B_]));p.add(vieleck(S,z-2.2,z+2.2,.8),ms)
    for q in B_:p+=bolt(5,9.5,3,typ='inbus',washer=False).xf(aim((0,0,-1)),(q[0],q[1],z-2.2))
    for i in range(zahl):
        t=2*math.pi*i/zahl;c=(rn*math.cos(t),rn*math.sin(t),0);p.add(rev([(0,z-3.2),(4.8,z-3.2),(5.6,z-2.4),(5.6,z+2.4),(4.8,z+3.2),(0,z+3.2)],10).xf(t=c),'edelstahl');p.add(rev([(2.4,z-3.3),(0,z-3.3)][::-1],8).flip().xf(t=c),'schwarz')
@cached
def sattel(n=4,art='formula'):
    """Bremszange lokal: Scheibe z=0, aussen +z, x laengs der Kolbenreihe, y radial nach aussen. art: formula (kantig, Fenster), mt7 (zwei Brueckenboegen), renn (lang, sechs Kolben, Kuehlrippen)"""
    kr=n//2;hb=14.5+15.*kr if art!='renn' else 58.;X=[(i-(kr-1)/2)*(31. if kr<3 else 32.) for i in range(kr)];R=170.
    def fn(x,y,z):
        y=y+x*x/(2*R) if art=='renn' else y
        k=s_box(x,y,z,(0,0,2),(hb,21,21),5 if art!='formula' else 3.);k=smax(k,-s_box(x,y,z,(0,-8,0),(hb+20,23,4.4),1.),.8)
        if art=='formula':k=smax(k,-s_box(x,y,z,(0,4,0),(17,40,8.5),2),1.2);k=smax(k,(np.abs(x)*.62+y-(hb*.62+12)),1.5)
        elif art=='mt7':k=smax(k,-s_box(x,y,z,(0,14,0),(11,16,40),4),2.);k=smax(k,-s_box(x,y,z,(0,24,0),(hb+5,8,7),2),2.)
        else:
            for c in(-32,0,32):k=smax(k,-s_box(x,y,z,(c,10,0),(11,30,8.5),2),1.2)
        for c in X:k=smin(k,s_cyl(x,y,z,(c,-3,14),(c,-3,27.),14.4,1.6),2.5)
        for s in(1,-1):k=smin(k,s_cap(x,y,z,(s*(hb-4),12,8),(s*(hb+8),16,8),7.5),6)
        return k
    p=P((sdf_geo(fn,(-hb-20,-34,-22),(hb+20,28,30),2.1,tris=3600),'rot' if art=='renn' else 'schwarz',None))
    for c in X:
        yc=-3-(c*c/(2*R) if art=='renn' else 0);p.add(lathe([(12.2,26.4),(12.2,28.4),(11.2,29.4),(7.4,29.4),(7.0,28.2),(0,28.2)],22,.4).xf(t=(c,yc,0)),{'formula':'rot','mt7':'schwarz','renn':'schwarz'}[art])
        if art=='mt7':p.add(rev([(14.1,26.6),(14.1,28.2),(12.3,28.6)],22).xf(t=(c,yc,0)),'rot')
        for k in range(4):a=rad(90*k+45);p.add(rev([(1.5,28.4),(1.5,29.7),(0,29.7)][1:],6).xf(t=(c+9.4*math.cos(a),yc+9.4*math.sin(a),0)),'bruenier')
    for x in(-hb-8,hb+8):p+=bolt(8,13,6,typ='inbus').xf(t=(x,16-(x*x/(2*R) if 0 else 0),15.4))
    for z in(-3.4,3.4):p.add(ext(rrect(hb*1.5,22,3),z-1.6,z+1.6,.4,k=1).xf(t=(0,-13 if art!='renn' else -16,0)),'messing' if art=='formula' else 'rot' if art=='mt7' else 'heiss')
    p.add(rev([(6,0),(6,9),(4.4,10),(4.4,20)],12).xf(aim((-.5,.8,.2)),(-hb+20,18,12)),'edelstahl');p.add(rev([(2.4,0),(2.4,5),(0,5.4)],8).xf(aim((.2,1,.1)),(hb-22,19,12)),'schraube')
    if art=='formula':
        for s in(1,-1):p.add(ext(rrect(11,5,1.2),27.,27.9,.3,k=1,bot=False).xf(t=(s*0,14-s*0,-6)),'rot') if 0 else None
    return p.xf(t=(0,0,0)),hb
def sattel_v(B,D,n=4,art='formula',alt=False,eigene=None):
    """vorn links am Gabelfuss: Zange auf Radius der Scheibe, gefraester Halter vom Fuss zu den zwei Ohren"""
    a=rad(196);d=V3([0,math.cos(a),math.sin(a)]);c=AF+[SX[VO],0,0]+d*(D/2-13.);n_=V3([-1.,0,0]);M=np.stack([np.cross(d,n_),d,n_],1);p,hb=(RAH.zange(),42.) if alt else sattel(n,art);p=p.xf(M,c)
    fu=Polygon(fillet([(596,372),(590,300),(566,262),(546,262),(540,276),(556,300),(552,330),(536,352),(540,366),(560,362)],[6,14,10,6,6,10,14,8,6,14],20,True));O=[c+M@V3([s*(hb+8),16,0]) for s in(1,-1)];O=sorted(O,key=lambda q:-q[2]);t=[LineString([(q[1],q[2]),f]).buffer(9.,quad_segs=4) for q,f in zip(O,((566,350),(566,284)))] if D>225 else []
    g=weich(unary_union([fu]+t),4.).difference(unary_union([Point(q[1],q[2]).buffer(4,quad_segs=3) for q in O])) if t else fu;p.add(platte_yz(g,-79,-67,1.6),'bruenier');return p
def sattel_h(D,n=4,art='formula'):
    """hinten oben auf der Schwinge"""
    if not art:return RAH.zange_h()
    a=rad(74);d=V3([0,math.cos(a),math.sin(a)]);c=AR+[SX[HI],0,0]+d*(D/2-12.);n_=V3([-1.,0,0]);M=np.stack([np.cross(d,n_),d,n_],1);q=RAH.zange_h();z=RAH.zange();p=P(*q.it[len(z.it):])+sattel(n,art)[0].xf(M,c);return p
def bremse(B,Dv,sv,art=None,n=4,Dh=None,sh=None,ms='schwarz',hinten=None,m='gefraest',zahl=8):
    p=P();bscheibe(p,Dv,VO,sv,m,ms,zahl=zahl);B.an('wheel_f',RAD.onx(p,AF),'__rv',o=AF);B.an('fork_lower',sattel_v(B,Dv,n,art,alt=art is None),'__v',o=AF)
    if Dh:p=P();bscheibe(p,Dh,HI,sh or sv,m,ms,zahl=zahl);B.an('wheel_r',RAD.onx(p,AR),'__rh',o=AR)
    if hinten:B.an('swingarm',sattel_h(220.,4,hinten),'__h',o=AR)
@teil('bremsen','er_bre_260',E,mit=['bremsen__stock__h','bremsen__stock__rh'])
def _(B):
    """260er Wellenscheibe mit schwarzem Stern (SHE8047, eridepro.com, 149 $), Serienzange mit Adapter weiter aussen"""
    bremse(B,260.,'welle')
@teil('bremsen','er_bre_scheibe',E,farbe=['#c01818',.8,.28],mit=['bremsen__stock__h','bremsen__stock__rh'])
def _(B):
    """schwimmende 250er, runder gelochter Ring auf farbigem Alustern"""
    bremse(B,250.,'rund',ms='rot',zahl=6)
@teil('bremsen','er_bre_vier',E,farbe=['#b0642a',.95,.3])
def _(B):
    """Formula EB9 (chargedcycleworks.com, 349 $): kantige schwarze Zange, kupferfarbene Kolbendeckel und Belaege, 280er Scheibe vorn, passende hinten"""
    bremse(B,280.,'welle','formula',4,220.,'welle',hinten='formula')
@teil('bremsen','er_bre_magura',E,farbe=['#d6e000',.1,.35],mit=['bremsen__stock__rh'])
def _(B):
    """Magura MT7: schwarze Zange mit neongelben Ringen um vier Kolben, Bruecke offen, 220er Scheibe mit feinem Rand"""
    bremse(B,220.,'fein','mt7',4,hinten='mt7',zahl=6)
@teil('bremsen','er_bre_renn',E,farbe=['#c08a2a',.9,.26])
def _(B):
    """Rennbremse mit sechs Kolben und 320er Scheibe, goldene Zange, hinten vier Kolben"""
    bremse(B,320.,'rund','renn',6,220.,'rund',ms='rot',hinten='formula',zahl=10)
# ================================================================ Raeder
RAD.KARK.update({'v17':[(218.6,28),(225,32.),(232,36.),(241,40.),(253,43.4),(266,44.6),(277,42.),(285.6,35.6),(291.4,25.6),(294.6,13.),(296.,0)],'h17':[(218.6,33),(225,37.),(232,41.5),(241,45.5),(252,48.6),(264,49.4),(274,46.6),(282,39.6),(287.6,28.6),(291,14.6),(292.4,0)],'v21':[(268,19.5),(274,23),(280,27),(287,30.6),(296,33.4),(305,33.8),(313,31.8),(319.6,26.6),(323.6,19.),(325.6,9.6),(326.2,0)]})
RAD.RA.update({'v17':308.,'h17':304.,'v21':336.});RAD.FEL.update({'v17':dict(RB=215.9,RF=225.6,WI=27.,ST=202.),'h17':dict(RB=215.9,RF=225.6,WI=33.,ST=202.),'v21':dict(RB=266.7,RF=276.4,WI=15.6,ST=256.)})
for k_ in('v17','h17','v21'):RAD.RK[k_]=RAD.RK[HI if k_[0]=='h' else VO];RAD.ZKL[k_]=RAD.ZKL[HI if k_[0]=='h' else VO];SX[k_]=SX[HI if k_[0]=='h' else VO]
def felgenring(s):
    q=RAD.FEL[s];RB,RF,WI,ST=q['RB'],q['RF'],q['WI'],q['ST'];H=[(ST+2.6,5),(ST+(RB-ST)*.42,WI-8.4),(RB-4.2,WI-4),(RB,WI-.6),(RB+4,WI+.2),(RF-1.6,WI+1.2),(RF-.3,WI+2.4),(RF,WI+3.8),(RF-.9,WI+5.2),(RF-3,WI+5.4),(RF-6,WI+4.2),(RB+1,WI+3.2),(RB-3,WI+2.6),(RB-5.4,WI+.6),(RB-7,WI-3),(ST+3,WI-7.5),(ST+.8,WI-10.5),(ST,5.5),(ST-.6,0)]
    return rev([(r,-w) for r,w in H[:1]]+H+[(r,-w) for r,w in H[-2:0:-1]],-72,closed_prof=True)
def rad17(B,s,bau,key=None):
    """ein Rad: Felge mit Nabe am Knoten __v / __h; die Reifen dazu stehen in einem eigenen Satz (er_rad17, er_rad21)"""
    A,elt=(AF,'wheel_f') if s==VO else (AR,'wheel_r');key=key or s+'17';B.an(elt,RAD.onx(bau(key,s),A),'__'+s,o=A)
def reifensatz(B,raeder,a):
    """ein Reifenprofil a als eigene Datei <satz>_<a> mit Knoten felgen__<satz>_<a>__v; bike_zubehoer._raeder baut nur das gewaehlte ein (Eintrag reifensatz = <satz>)"""
    for s,key in raeder:
        A,elt=(AF,'wheel_f') if s==VO else (AR,'wheel_r');t=RAD.reifen(a,key)
        if key=='v17' and a=='gelaende':                                           # die Stollen aussen sonst an den Standrohren der Gabel
            for g,_,_ in t.it:r=np.hypot(g.V[:,0],g.V[:,1]);g.V[:,2]*=1-.10*np.clip((r-235)/24,0,1)
        B.an(elt,RAD.onx(t,A),'__'+s,o=A)
for _a in('gelaende','strasse','slick'):
    teil('felgen','er_rad17_'+_a,E,ohne=['reifen'])(lambda B,a=_a:reifensatz(B,((VO,'v17'),(HI,'h17')),a))
    teil('felgen','er_rad21_'+_a,E,ohne=['reifen'])(lambda B,a=_a:reifensatz(B,((VO,'v21'),),a))
@teil('felgen','er_fel_moto',E,farbe=['#c01818',.8,.28],aus=['reifen__'],tief=.02,reifensatz='er_rad17')
def _(B):
    """17-Zoll-Supermoto-Satz (ION, chargedcycleworks.com, 629 $): breite schwarze Felgen, farbige Naben und Nippel, eigene breite Reifen"""
    f=lambda k,s:RAD.felge(k).re(bruenier='rot',feder='schwarz')+RAD.nabe(s).re(kasten='rot')
    rad17(B,VO,f);rad17(B,HI,f)
@teil('felgen','er_fel_21',E,farbe=['#1f63d6',.8,.28],mit=['felgen__stock__h'],aus=['reifen__gelaende__v','reifen__strasse__v','reifen__slick__v'],tief=-.004,reifensatz='er_rad21')
def _(B):
    """21-Zoll-Vorderrad (84018-E904, eridepro.com, 485 $): schmale hohe Felge, blaue Nabe, schmaler Gelaendereifen"""
    rad17(B,VO,lambda k,s:RAD.felge(k).re(feder='edelstahl')+RAD.nabe(s).re(kasten='rot'),key='v21')
@teil('felgen','er_fel_gold',E,farbe=['#c9a03a',.9,.28],aus=['reifen__'],tief=.02,reifensatz='er_rad17')
def _(B):
    """goldene 17-Zoll-Felgen mit schwarzen Speichen (SHE8004/8005, eridepro.com, 890 $)"""
    f=lambda k,s:RAD.felge(k).re(felge='rot',feder='schwarz',bruenier='schwarz')+RAD.nabe(s)
    rad17(B,VO,f);rad17(B,HI,f)
def schmiede(k,s):
    """geschmiedetes Rad: fuenf schlanke Y-Speichen, hohlgefraeste Flanken"""
    R=RAD.FEL[k]['ST'];p=P((felgenring(k),'rot',None));F=[];S=[Point(0,0).buffer(43,quad_segs=10)]
    for i in range(5):
        a=72*i+90;v=lambda r,w:(r*math.cos(rad(a+w)),r*math.sin(rad(a+w)));S.append(LineString([v(20,0),v(R*.56,0)]).buffer(9.5));
        for g in(1,-1):S.append(LineString([v(R*.52,0),v(R*.80,g*9),v(R+4,g*15.5)]).buffer(7.4))
    g=unary_union(S).buffer(8.,quad_segs=4).buffer(-8.,quad_segs=4).intersection(Point(0,0).buffer(R+3,quad_segs=24));W=RAD.FEL[k]['WI'];H=lambda r:np.interp(r,[0,40,80,150,R],[26,24,15,14,17.])
    o=co(max(g.geoms,key=lambda q:q.area).exterior if hasattr(g,'geoms') else g.exterior);p.add(ZR.guss(o,[co(i) for i in (max(g.geoms,key=lambda q:q.area) if hasattr(g,'geoms') else g).interiors],H,2.6,ds=8.),'rot')
    n=RAD.nabe(s);p+=P(*n.it[1:]).re(kasten='schwarz') if 0 else P(*n.it[2:]).re(kasten='schwarz');a=V3([(R-1)*math.cos(rad(130)),(R-1)*math.sin(rad(130)),0]);M=aim(unit(-a));p.add(rev([(4.6,-3),(4.8,3),(3.4,7),(3.1,22),(0,22)],10).xf(M,a),'gummi');return p
@teil('felgen','er_fel_schmiede',E,farbe=['#26282c',.75,.3],aus=['reifen__'],tief=.02,reifensatz='er_rad17')
def _(B):
    """geschmiedete 17-Zoll-Raeder wie an Rennmaschinen, das teuerste, was man an so ein Moped schraubt"""
    rad17(B,VO,schmiede);rad17(B,HI,schmiede)
# ================================================================ Gabeln (Gabelsystem x, n, t; siehe moped_eride_front)
SN=FRO.SN;fk=FRO.fk;fp=FRO.fp;nt=FRO.nt
def krone(U,z0,z1,a0,a1,ny,m='rot',te=5.,fenster=(),tasche=6.5,auge=31.,oben=True,glatt=8.,sb=20.):
    """Gabelbruecke aus dem halben Umriss U (x>0, von vorn nach hinten): Platte mit Taschen und Durchbruechen, zwei hohe Klemmaugen mit Schlitz"""
    kr=lambda x,y,r,q=12:Point(x,y).buffer(r,quad_segs=q);K=Polygon(FRO._hsym(U));pl=unary_union([K]+[kr(s*80,0,auge) for s in(1,-1)]+[kr(0,SN,27.)]).buffer(glatt).buffer(-glatt).buffer(-4).buffer(4,quad_segs=5)
    F=[affinity.scale(Polygon(f).buffer(-2.6).buffer(2.6,quad_segs=4),s,1,origin=(0,0)) for f in fenster for s in(1,-1)]
    pl=pl.difference(unary_union([kr(s*80,0,26.) for s in(1,-1)]+[box(s*80-sb,-70,s*80+sb,-24) for s in(1,-1)]+F)).simplify(.15);pl=max(pl.geoms,key=lambda g:g.area) if hasattr(pl,'geoms') else pl
    ta=pl.buffer(-tasche).difference(unary_union([kr(s*80,0,36.) for s in(1,-1)]+[kr(0,SN,35.)])).buffer(-2.4).buffer(2.4,quad_segs=3).simplify(.12);L=[co(g.exterior) for g in(ta.geoms if hasattr(ta,'geoms') else [ta]) if g.area>90];o=co(pl.exterior);H=[co(r) for r in pl.interiors];p=P()
    if oben:p.add(ext(o,z0,z1-te,1.4,H,k=1),m);p.add(ext(o,z1-te-.01,z1,1.4,H+L,k=1,bot=False),m)
    else:p.add(ext(o,z0+te,z1,1.4,H,k=1),m);p.add(ext(o*[1,-1],-z0-te-.01,-z0,1.4,[h*[1,-1] for h in H+L],k=1,bot=False).xf(rotm((1,0,0),180)),m)
    for s in(1,-1):
        g=unary_union([kr(s*80,0,auge+.5),box(s*80-14,ny-7,s*80+14,-10)]).buffer(5).buffer(-5,quad_segs=5).buffer(-2.5).buffer(2.5,quad_segs=4).difference(kr(s*80,0,23.1)).difference(box(s*80-1.4,-70,s*80+1.4,-15)).simplify(.13);g=max(g.geoms,key=lambda q:q.area) if hasattr(g,'geoms') else g;p.add(ext(co(g.exterior),a0,a1,1.3,[co(r) for r in g.interiors],k=1),m)
    return p
def lenkschaft(m,sch,ny=(-35.,-36.),tu=(496,511.5,527),to=(679,693)):
    """Bund, Staubringe, Mutter und die Klemmschrauben beider Bruecken"""
    p=P();s=P()
    for a,b in((525.,535.),(675.,669.)):p.add(lathe([(27,-9),(27,-1.4),(25.6,0),(12,0)],36,.5).xf(aim((0,0,1 if b>a else -1)),(0,SN,b)),m)
    for t in to:s+=bolt(6,10.5,5,typ='inbus',washer=False).re(schraube=sch).xf(aim((1,0,0)),(94,ny[0],t))
    for t in tu:s+=bolt(6,10.5,5,typ='inbus',washer=False).re(schraube=sch).xf(aim((1,0,0)),(94,ny[1],t))
    p+=s.both()
    for a,b in((535,539.3),(664.7,669)):p.add(rev([(26,a),(29.5,a+1),(29.5,b-1),(26,b)],36).xf(t=(0,SN,0)),'gummi')
    p.add(rev([(15,480),(15,496)],24).xf(t=(0,SN,0)),'bruenier');p.add(lathe([(0,480),(13,480),(15,482)],24,.6).xf(t=(0,SN,0)),'bruenier');return p
def maskenschellen():
    p=P()
    for t0 in(600,560):
        p.add(lathe([(23.2,t0),(24.8,t0),(25.4,t0+1),(25.4,t0+21),(24.8,t0+22),(23.2,t0+22)],30,.6).xf(t=(80,0,0)),'gummi');p.add(ext(fillet([(20,-17),(28,-13),(31,8),(27,17),(24,8),(22,-6)],[4,6,6,3,2,6],24,True),t0+3,t0+19,1.2,k=1).xf(t=(80,0,0)),'gummi');p.add(ext(rrect(7,20,2.4),0,4,1,k=1).xf(aim((1,0,0),(0,1,0)),(106.4,4,t0+11)),'plastik')
    return p
def achse_vorn(m='gabelalu'):
    p=P();p.add(rev([(6,-107),(6,62)],20).xf(FRO.AX,(0,32.2,0)) if 0 else rev([(6,-107),(6,-62)],20).xf(FRO.AX,(0,32.2,0)),'stahl');p.add(rev([(6,62),(6,105)],20).xf(FRO.AX,(0,32.2,0)),'stahl');p.add(lathe([(9.6,0),(9.6,5),(8.4,6),(5,6),(5,2),(0,2)],26,.5).xf(aim((1,0,0)),(102.4,32.2,0)),m);p+=bolt(12,19,8,typ='mutter').xf(aim((-1,0,0)),(-102.4,32.2,0));return p
def rohrschrift(p,text,h,t,r,mat='dekorw',s=1,n=0.,strich=None):
    """Wort laengs auf dem Aussenrohr, Aussenseite"""
    M=np.stack([V3([0,0,-1.]),V3([0,float(s),0]),V3([float(s),0,0])],1);p+=schrift(text,h,M,(s*(80+r-.75),n,t),mat,1.05,strich)
def streifen(p,l,m,x=109.35):
    """Aufkleber auf der ebenen Aussenseite des Gabelschutzes: Vielecke (n,t)"""
    for q in l:
        g=Polygon(q).intersection(box(-7.4,60,19.2,288)).intersection(Polygon([(-7.4,60),(19.2,60),(19.2,262),(6,284),(-7.4,270)]))
        if g.area>4:p.add(nt(vieleck(g,x,x+.4,.12)),m)
def gabelfuss_schrauben():
    s=P()
    for k in(-24,24):s+=bolt(6,10.5,5,typ='inbus',washer=False).xf(aim((0,1,0)),(80+k*.42,42,-17))
    s+=bolt(5,9.5,3,typ='inbus').xf(aim((1,0,0)),(80+FRO._schuetzer_oft(62)-.1,7,62));s+=bolt(5,9.5,3,typ='inbus').xf(aim((0,1,0)),(82,FRO._schuetzer_oft(62)-.1,62));return s
def drehknopf(p,t,r,m,h=6.,z=10):
    """gekerbter Einsteller auf der Verschlusskappe"""
    p.add(ext(V3([((r+(.8 if i%2 else -.4))*math.cos(math.pi*i/z),(r+(.8 if i%2 else -.4))*math.sin(math.pi*i/z)) for i in range(2*z)]),t,t+h,.8,k=1,bot=False).xf(t=(80,0,0)),m);p+=bolt(4,7,1.2,typ='inbus',washer=False).xf(t=(80,0,t+h-.1))
def fussschrift(text,h,t,n=6.):
    """Wort auf dem Gabelschutz, links und rechts lesbar (nicht mitspiegeln)"""
    q=P()
    for s in(1,-1):q+=schrift(text,h,np.stack([V3([0,0,-1.]),V3([0,float(s),0]),V3([float(s),0,0])],1),(s*109.35,n,t),'dekorw',.4)
    return q
def rohrworte(*w):
    q=P()
    for s in(1,-1):
        for text,h,t,r,m in w:rohrschrift(q,text,h,t,r,m,s)
    return q
def gabelbau(B,o,u,koepfe,worte=None,unten=None):
    B.an('steer',fk(o.both()+koepfe+(worte or P())),'__o');B.an('fork_lower',fk(u.both()+(unten or P())+achse_vorn())+FRO.leitung_unten(),'__u')
@teil('gabel','er_gab_ferro',E,farbe=['#6e5a45',.92,.34],aus=['bruecken'])
def _(B):
    """EXT Ferro EMX (revrides.com, 1595 $): geschmiedete Bruecken in Nickelbronze, schlanke schwarze Rohre, helles Tauchrohr, Schutz mit Bronzestreifen"""
    K=krone([(12,20),(30,8),(54,13),(80,20),(85,-18),(64,-22),(44,-38),(24,-60),(8,-66)],676,700.6,671,701,-35,fenster=[[(38,1),(52,5),(50,-15),(36,-26)]],tasche=5.);K+=krone([(18,26),(40,17),(80,24),(85,-22),(60,-27),(40,-40),(26,-62),(8,-66)],500,526,490,534,-36,fenster=[[(36,6),(52,8),(52,-16),(36,-28)]],tasche=5.,oben=False);K+=lenkschaft('rot','gabelalu')
    p=P();p.add(lathe([(18.6,262),(24,262),(25.8,264),(25.8,274),(24.4,276),(24.4,290),(22.2,296),(22.2,474),(23,479),(23,703),(18,703)],38,.6).xf(t=(80,0,0)),'schwarz');p.add(rev([(18.2,259.5),(22.6,259.5),(23.2,262),(18.2,262.4)],36).xf(t=(80,0,0)),'gummi')
    p.add(lathe([(23,702.6),(25.4,702.6),(25.4,711),(24,712.8),(18.6,712.8),(18,711),(0,711)],44,.6).xf(t=(80,0,0)),'schwarz');p.add(rev([(25.5,704),(25.9,704.6),(25.9,706),(25.5,706.6)],44).xf(t=(80,0,0)),'rot')
    for i in range(16):p.add(ext(rrect(3.,1.,.3,40,(21.4,0)),712.7,713,.1,k=1,bot=False).xf(rotm((0,0,1),i*22.5),(80,0,0)),'dekorw')
    p.add(lathe([(15.8,711),(15.8,716.6),(14,718),(6,718),(5,716.4),(0,716.4)],36,.6).xf(t=(80,0,0)),'schwarz')
    for i in range(6):a=rad(60*i);p.add(rev([(2.2,717.9),(2.2,718.25),(0,718.25)],10).xf(t=(80+10.4*math.cos(a),10.4*math.sin(a),0)),'gabelalu')
    p.add(rev([(3.2,716),(3.2,720),(2.4,721),(0,721)],14).xf(t=(80,0,0)),'zeiger');p+=maskenschellen()
    u=P();u.add(rev([(18,30),(18,400)],36).xf(t=(80,0,0)),'edelstahl',.43);u.add(FRO._fuss(),'schwarz');u+=FRO.schuetzer().re(lack2='schwarz')+gabelfuss_schrauben();streifen(u,[[(-12,150+i*17),(24,186+i*17),(24,193+i*17),(-12,157+i*17)] for i in range(4)],'rot');streifen(u,[[(-12,222+i*13),(24,186+i*13),(24,190+i*13),(-12,226+i*13)] for i in range(3)],'dekorw')
    u.add(lathe([(5.4,0),(5.4,7),(4.2,8.4),(0,8.4)],18,.5).xf(aim((0,0,-1)),(80,6,-7)),'zeiger');gabelbau(B,p,u,K,rohrworte(('FERRO',13,430,22.2,'rot')),fussschrift('FERRO',12,112))
@teil('gabel','er_gab_formula',E,farbe=['#17181b',.7,.34],aus=['bruecken'])
def _(B):
    """Formula E39 (39-mm-Standrohre, revrides.com fuehrt den Bremsadapter dafuer): gefraeste schwarze Bruecken mit drei Schrauben, gestufte Rohre, Carbon-Schutz"""
    K=krone([(16,24),(32,14),(50,14),(80,22),(86,-20),(60,-24),(46,-34),(30,-58),(10,-68)],674,700.6,671,701,-35,tasche=4.6,te=9.,fenster=[]);K+=krone([(22,30),(44,20),(80,26),(86,-24),(58,-29),(44,-40),(30,-62),(10,-68)],498,526,488,535,-36,tasche=4.6,te=9.,oben=False);K+=lenkschaft('rot','edelstahl')
    for s in(1,-1):
        for z in(700.6,):K.add(ext([(s*36-1,-38),(s*36+1,-38),(s*62+1,10),(s*62-1,10)][::s],z-9.4,z-.8,.4,k=1),'rot') if 0 else None
    p=P();pr=[(20,262),(27,262),(28.4,264),(28.4,278),(27,280),(27,296)]
    for k in range(4):pr+=[(27,298+k*7),(26,299+k*7),(26,302+k*7),(27,303+k*7)]
    pr+=[(27,332),(25,340),(25,466),(23,474),(23,703),(18,703)];p.add(rev(pr,40).xf(t=(80,0,0)),'schwarz');p.add(rev([(19.8,259),(24,259),(25,262),(19.8,262.4)],36).xf(t=(80,0,0)),'gummi')
    p.add(ext(V3([(25.6*math.cos(rad(k*60)),25.6*math.sin(rad(k*60))) for k in range(6)]),702.4,712,2.,k=2).xf(t=(80,0,0)),'gefraest');p.add(lathe([(19,711.8),(19,714),(17.6,715.4),(0,715.4)],36,.6).xf(t=(80,0,0)),'schwarz');drehknopf(p,715.2,11.,'nitro');p+=maskenschellen()
    u=P();u.add(rev([(19.5,34),(19.5,400)],38).xf(t=(80,0,0)),'bruenier',.43);u.add(FRO._fuss(),'kasten');u+=FRO.schuetzer().re(lack2='carbon')+gabelfuss_schrauben()
    u.add(lathe([(7,0),(7,5),(5.6,6.4),(0,6.4)],20,.5).xf(aim((0,0,-1)),(80,4,-7)),'nitro');gabelbau(B,p,u,K,rohrworte(('E39',17,404,25.,'dekorw'),('39 MM',6.5,360,25.,'dekorw')),fussschrift('E39',15,205))
@teil('gabel','er_gab_lang',E,farbe=['#b9892f',.85,.3],aus=['bruecken'])
def _(B):
    """Fastace AHX12RV Gravitee, 775 mm lang (revrides.com, 679 $): goldene Tauchrohre, rote Abstreifringe, Rohre stehen oben ueber, blauer und goldener Einsteller"""
    K=krone([(14,14),(36,10),(58,15),(80,21),(85,-19),(60,-24),(40,-34),(24,-58),(8,-64)],675,698,671,700.6,-35,m='kasten',tasche=7.);K+=krone([(20,24),(44,16),(80,24),(85,-22),(58,-27),(40,-37),(26,-61),(8,-65)],499,526,489,534,-36,m='kasten',tasche=7.,oben=False);K+=lenkschaft('kasten','bruenier');T=26.
    p=P();p.add(lathe([(18.6,268),(24.6,268),(26,270),(26,284),(24.4,286),(23,292),(23,703+T),(18,703+T)],38,.6).xf(t=(80,0,0)),'schwarz');p.add(rev([(18.2,258),(23.4,258),(24.6,259.6),(24.6,267),(23.6,268.2),(18.2,268.2)],36).xf(t=(80,0,0)),'zeiger')
    for t in(452.,):p.add(lathe([(23,t),(25.6,t),(26.6,t+2),(26.6,t+16),(25.6,t+18),(23,t+18)],32,.8).xf(t=(80,0,0)),'gummi')
    p.add(ext(V3([(24.6*math.cos(rad(k*45+22)),24.6*math.sin(rad(k*45+22))) for k in range(8)]),702.6+T,710.6+T,1.6,k=1).xf(t=(80,0,0)),'schwarz');p.add(lathe([(18,710+T),(18,713+T),(16.6,714.4+T),(0,714.4+T)],34,.6).xf(t=(80,0,0)),'schwarz');p+=maskenschellen();p=p.both()+rohrworte(('GRAVITEE',11,392,23.,'dekorw'));a,b=P(),P();drehknopf(a,714.2+T,12.,'nitro');drehknopf(b,714.2+T,12.,'rot');p+=a+b.xf(t=(-160,0,0))
    u=P();u.add(rev([(18,30),(18,400)],36).xf(t=(80,0,0)),'rot',.43);u.add(FRO._fuss(),'kasten');u+=FRO.schuetzer().re(lack2='schwarz')+gabelfuss_schrauben()
    streifen(u,[[(-2,150),(6,140),(14,150),(6,160)],[(2,133),(8,125.6),(14,133),(8,140.4)],[(-4,134),(0,129),(4,134),(0,139)]],'messing');streifen(u,[[(-8,104),(24,84),(24,92),(-8,112)],[(-8,94),(24,74),(24,78),(-8,98)]],'dekorw')
    B.an('steer',fk(p+K),'__o');B.an('fork_lower',fk(u.both()+fussschrift('GRAVITEE',12.5,214,6.4)+achse_vorn())+FRO.leitung_unten(),'__u')
# ================================================================ Federbeine (lokal: oberes Auge = Ursprung, -z nach unten, y nach vorn zum Behaelter)
FO,FU=RAH.FO,RAH.FU;FL=float(np.linalg.norm(FO-FU))
def federbein_an(B,o,u,f,zf=(-46.,-FL+42)):
    z=unit(FO-FU);RM=np.stack([V3([1.,0,0]),np.cross(z,[1.,0,0]),z],1);pl=lambda p:p.xf(RM,FO);n=B.pre
    B.an('frame',pl(o),o=FO,R=RM);B.unter(n,pl(u),n+'__u',FO+RM@V3([0,0,-FL]),RM);B.unter(n,pl(f),n+'__f',FO+RM@V3([0,0,zf[0]]),RM)
def auge(z,m,b=13.,r=13.):
    A=FRO.AX;p=P((lathe([(7,-b),(r,-b),(r,b),(7,b)],28,1.2).xf(A,(0,0,z)),m,None),(rev([(5,-17),(8.6,-17),(8.6,17),(5,17)],20).xf(A,(0,0,z)),'gabelalu',None),(rev([(4.9,-22),(4.9,22)],14).xf(A,(0,0,z)),'stahl',None))
    return p+RAH.onx(bolt(8,14,6,typ='inbus',washer=False),(17,0,z))+RAH.onx(bolt(8,13,7,typ='mutter',washer=False),(-17,0,z),-1)
def raendel(r,h,n,m,z0,t=.9):return P((ext(V3([((r+(t if i%2 else 0))*math.cos(math.pi*i/n),(r+(t if i%2 else 0))*math.sin(math.pi*i/n)) for i in range(2*n)]),z0,z0+h,.8,k=1),m,None))
YZl=V3([[0,0,1.],[1,0,0],[0,1,0]])
def federring(m,z,r=30.):
    """Nutmutter: Ring mit sechs Schluesselnuten"""
    c=[];K=Point(0,0).buffer(r,quad_segs=12)
    for i in range(6):a=rad(60*i);K=K.difference(Point((r+1.6)*math.cos(a),(r+1.6)*math.sin(a)).buffer(4.2,quad_segs=4))
    return ext(co(K.simplify(.1).exterior),z,z+7,1.,[co(Point(0,0).buffer(19.8,quad_segs=8).exterior)],k=1)
@teil('daempfer','er_dae_ebmx',E,farbe=['#c31414',.15,.34])
def _(B):
    """EBMX-Federbein (gebaut von YSS, revrides.com, 989 $): rote Feder, helle gefraeste Koepfe, schwarzer Behaelter liegt neben dem Rohr, Gewinderohr schwarz"""
    o,u,f=P(),P(),P();o+=auge(0,'gefraest',12.,14.);u+=auge(-FL,'gefraest',12.,14.)
    H=fillet([(-15,-34),(-15,-16),(-9,-5),(0,2),(10,-2),(18,-9),(32,-9),(57,-3),(61,-8),(61,-24),(56,-30),(24,-30),(18,-36)],[3,8,10,14,6,8,8,4,4,4,6,4,3],20,True);o.add(ext(H,-14.5,14.5,3.,k=2).xf(YZl),'gefraest');o.add(rev([(20.6,-46),(20.6,-33),(16,-26)],32),'gefraest')
    o.add(rev([(19.2,-FL*.53),(19.8,-FL*.53),(19.8,-46),(12,-46)],36),'schwarz')
    for k in range(9):o.add(rev([(19.8,-59-k*3.4),(20.5,-60.7-k*3.4),(19.8,-62.4-k*3.4)][::-1],32),'schwarz')
    o.add(federring('x',-47,30.6),'gefraest');o.add(rev([(13,-FL*.53-3),(19.4,-FL*.53-2),(19.4,-FL*.53+1)],32),'gefraest')
    c=V3([0,41,0]);o.add(lathe([(0,-123),(16.4,-123),(18.6,-121),(18.6,-30),(16,-29)],36,.8).xf(t=c),'schwarz');o.add(rev([(18.7,-116),(19,-115.6),(19,-114),(18.7,-113.6)],36).xf(t=c),'gefraest')
    for i in range(2):o+=raendel(5.4,5,8,'rot',-6.,.8).xf(t=(-7+14*i,47,0)) if 0 else P()
    o+=raendel(6.4,6,9,'rot',0,.8).xf(aim((0,1.,.0)),(0,60,-16));o+=bolt(4,6,1.,typ='inbus',washer=False).xf(aim((0,1,0)),(0,66,-16))
    for s in(1,-1):
        M=np.stack([V3([0,0,1.])*-1,V3([0,-s,0])*-1,V3([s,0,0])],1);M=M if np.linalg.det(M)>0 else np.stack([M[:,0],-M[:,1],M[:,2]],1);o+=schrift('YSS',8.5,np.stack([V3([0,float(s),0]),V3([0,0,1.]),V3([float(s),0,0])],1),(s*14.4,38,-19),'schwarz',.4)
        o+=schrift('RACING',10.5,np.stack([V3([0,0,-1.]),V3([0,float(s),0]),V3([float(s),0,0])],1),(s*17.7,41,-76),'dekorw',1.2)
    u.add(rev([(7.,-FL+20),(7.,-FL*.50)],18),'chrom');u.add(lathe([(0,-FL+8),(13,-FL+8),(14,-FL+14),(12,-FL+22),(12,-FL+30),(15,-FL+34),(29,-FL+37),(29,-FL+41.4),(12,-FL+42)],36,1.),'gefraest');u+=raendel(8.4,5,10,'rot',-FL+24,.8).xf(t=(0,0,0)) if 0 else P();u+=raendel(12.6,5.,12,'schwarz',-FL+23.,.9)
    f.add(feder_(-FL+42,-46,25.,5.2,5.6,9,20),'rot');federbein_an(B,o,u,f)
@teil('daempfer','er_dae_arma',E,farbe=['#6e5a45',.92,.34])
def _(B):
    """EXT Arma MX (revrides.com, 1150 $): schwarze Feder, Kopf und Gewinderohr in Nickelbronze, schraeg angesetzter Behaelter mit Sechskant-Stellern"""
    o,u,f=P(),P(),P();o+=auge(0,'rot',11.,13.5);u+=auge(-FL,'schwarz',12.,13.5)
    H=fillet([(-17,-38),(-17,-18),(-10,-6),(0,0),(12,-2),(24,-6),(54,-6),(60,-12),(60,-20),(52,-26),(27,-28),(19,-38)],[3,8,10,14,8,8,8,6,4,8,8,3],20,True);o.add(ext(H,-13,13,2.6,k=2).xf(YZl),'rot');o.add(rev([(20.8,-48),(20.8,-36),(16,-28)],32),'rot')
    o.add(rev([(15,-FL*.54),(20.4,-FL*.54),(20.4,-46),(12,-46)],36),'rot')
    for k in range(11):o.add(rev([(20.4,-58-k*3.2),(21.1,-59.6-k*3.2),(20.4,-61.2-k*3.2)][::-1],32),'rot')
    o.add(federring('x',-47,29.6),'schwarz');c=V3([0,41,0]);prof=[(0,-124),(12,-124),(15,-121),(15,-117),(18.4,-114),(18.4,-28),(16,-26)];o.add(lathe(prof,36,.8).xf(t=c),'schwarz')
    for z in(-108,-36):o.add(rev([(18.5,z-3),(19.2,z-2),(19.2,z+2),(18.5,z+3)],36).xf(t=c),'rot')
    for x,m in((-7.5,'gabelalu'),(7.5,'schwarz')):o.add(ext(V3([(5.6*math.cos(rad(60*i)),5.6*math.sin(rad(60*i))) for i in range(6)]),0,6.4,.8,k=1).xf(aim((0,.45,.9)),(x,46,-8)),m)
    for s in(1,-1):o+=schrift('ARMA',12.,np.stack([V3([0,0,-1.]),V3([0,float(s),0]),V3([float(s),0,0])],1),(s*17.5,41,-72),'rot',1.2)
    u.add(rev([(7.,-FL+20),(7.,-FL*.50)],18),'titan');u.add(lathe([(0,-FL+8),(13,-FL+8),(14,-FL+14),(14,-FL+28),(17,-FL+34),(28.4,-FL+37),(28.4,-FL+41.4),(12,-FL+42)],36,1.),'schwarz');u+=raendel(7,5,9,'gabelalu',0,.8).xf(aim((0,1,.2)),(0,12,-FL+20))
    f.add(feder_(-FL+42,-46,24.6,4.9,6.4,9,20),'schwarz');federbein_an(B,o,u,f)
@teil('daempfer','er_dae_sport',E,farbe=['#e8b400',.1,.36])
def _(B):
    """Sport-Federbein der 250-Dollar-Klasse (E-Ride-Stahlfederbein, chargedcycleworks.com, 200 $, mit gelber Feder und goldenem Behaelter wie an KTM und Husqvarna ueblich)"""
    o,u,f=P(),P(),P();o+=auge(0,'bruenier');u+=auge(-FL,'bruenier')
    o.add(lathe([(12,-FL*.52),(17.6,-FL*.52),(17.6,-50),(30,-50),(30,-45),(21,-43),(21,-30),(17,-13),(0,-12)],36,1.),'bruenier');o.add(ext(rrect(22,46,6),-33,-15,2.4,k=1).xf(t=(0,24,0)),'bruenier');c=V3([0,41,0])
    o.add(lathe([(0,-116),(14,-116),(17.6,-112),(17.6,-34),(18.6,-32),(18.6,-10),(15,-7),(0,-7)],34,.8).xf(t=c),'gelbzink')
    for k in range(5):o.add(rev([(17.5,-96+k*9),(18.5,-95+k*9),(18.5,-92+k*9),(17.5,-91+k*9)],34).xf(t=c),'gelbzink')
    o+=raendel(8.,8,10,'nitro',-7.4).xf(t=c)+bolt(4,6,1.4,typ='inbus',washer=False).xf(t=c+[0,0,.6]);u+=raendel(8,8,10,'zeiger',0).xf(aim((0,1,.3)),(0,12,-FL+18))
    u.add(rev([(6.5,-FL+18),(6.5,-FL*.50)],16),'chrom');u.add(lathe([(0,-FL+10),(14,-FL+10),(16,-FL+16),(16,-FL+30),(28,-FL+36),(28,-FL+41),(12,-FL+42)],34,1.),'bruenier')
    f.add(feder_(-FL+42,-50,24.5,4.3,7.6,8,18),'rot');federbein_an(B,o,u,f)
# ---------------------------------------------------------------- Umlenkungen auf der Schwinge (Schrauben bei y -229 und -312, unteres Auge des Federbeins bei FU)
UA,UB_,UC=(-229.,494.),(-312.,526.),(FU[1],FU[2])
def huelle(pts,r):return unary_union([Point(q[0],q[1]).buffer(a,quad_segs=6) for q,a in zip(pts,r)]).convex_hull
def umlenk_grund(m='bruenier'):
    """Schienen auf den Schwingenarmen mit je zwei Schrauben, dazwischen Achse durch das Auge"""
    p=P();U=fillet([(-196,484),(-214,475),(-336,520),(-338,533),(-322,538),(-220,501)],[6,6,6,7,10,10],20,True);u=P();u.add(RAH.yz(ext(U,-4,4,1.2,k=1),75),m);u+=RAH.inbus(8,-229,492,79,15);u+=RAH.inbus(8,-312,524,79,15);u.add(ext(rrect(16,10,3),0,34,1.2,k=1).xf(aim((0,-.33,-.94),(1,0,0)),(75,-318,522)),m);p+=u.both();return p
def umlenk_achse(m,ri=(30,38,46,54)):
    p=P();p.add(rev([(7.4,-66),(7.4,-24),(7.4,24),(7.4,66)],18).xf(FRO.AX,(0,)+UC),'edelstahl')
    for s in(1,-1):
        q=[(8,24),(13,24),(13,ri[0]-2)]
        for x in ri:q+=[(13,x-2),(11.4,x-1.2),(11.4,x+1.2),(13,x+2)]
        q+=[(13,60),(8,60)];p.add(rev(q if s>0 else [(a,-b) for a,b in q[::-1]],26).xf(FRO.AX,(0,)+UC),m)
    return p
@teil('daempfer','er_dae_triangel',E,farbe=['#6a35b8',.82,.28],mit=['daempfer__stock'],aus=['umlenkung'])
def _(B):
    """farbiges Umlenkdreieck mit Nadellagern (eloxiert in Lila oder Gruen, 45 bis 49 $ bei chargedcycleworks.com und gritshift.com)"""
    p=umlenk_grund();h=huelle([UA,UB_,(UC[0],UC[1]+6)],[12,12,17]);w=[Polygon(fillet([(-252,512),(-243,504),(-256,520)],2,30,True)) if 0 else None];lo=[Point(*UA).buffer(5.6,quad_segs=5),Point(*UB_).buffer(5.6,quad_segs=5),Point(*UC).buffer(8.4,quad_segs=6)];q=P();q.add(RAH.yz(vieleck(h.difference(unary_union(lo)),-4.5,4.5,1.3,1),66),'rot')
    q.add(rev([(9,0),(14,0),(14,1.2),(13,2),(9,2)],26).xf(FRO.AX,(70.4,)+UC),'edelstahl')
    for a in(UA,UB_):q.add(rev([(5.7,0),(9.4,0),(9.4,1.),(5.7,1.6)],18).xf(FRO.AX,(70.4,)+a),'edelstahl')
    p+=q.both()+umlenk_achse('rot');p.add(rev([(6.4,-62),(6.4,62)],16).xf(FRO.AX,(0,-306,519)),'rot');B.an('swingarm',p)
@teil('daempfer','er_dae_umlenkung',E,farbe=['#c9ccd1',.85,.3],mit=['daempfer__stock'],aus=['umlenkung'])
def _(B):
    """Heavy-Hitter-Fahrwerkssatz (gritshift.com, 319 $): schwarze gefraeste Wangen, helle ovale Hoehenplatten mit drei Rasten"""
    p=umlenk_grund('kasten');h=huelle([(-222,494),UB_,(UC[0]+4,UC[1]+18),(-292,546)],[12,13,17,10]);t=weich(h.buffer(-7).difference(Point(*UC).buffer(23)),2.);q=P();g=h.difference(unary_union([Point(*UC).buffer(8.4,quad_segs=6)]));q.add(RAH.yz(vieleck(g,-6,1,1.2,1),66),'kasten');q.add(RAH.yz(vieleck(g.difference(t),.9,5,1.1,1,False),66),'kasten')
    d=unit(V3([0,-.28,.96]));M=np.stack([np.cross(d,[1.,0,0]),d,V3([1.,0,0])],1);M[:,0]*=1 if np.linalg.det(M)>0 else -1;c=V3([71,UC[0],UC[1]]);q.add(ext(rrect(21,42,10.4),0,4,1.1,[co(affinity.translate(Point(0,0).buffer(3.6,quad_segs=4),0,y).exterior) for y in(12,)],k=1).xf(M,c),'rot')
    q.add(rev([(3.5,.3),(0,.35)],12).xf(M,c+d*12),'schwarz');q+=bolt(8,14,6,typ='inbus',washer=True).xf(M,c+V3([4,0,0])-d*0);q+=bolt(4,7,2.4,typ='inbus',washer=False).xf(M,c+V3([4,0,0])-d*13.4)
    p+=q.both()+umlenk_achse('kasten',(28,));p.add(ext(fillet([(-300,512),(-318,520),(-314,531),(-298,522)],3,24,True),-61,61,1.4,k=1).xf(YZl),'kasten');B.an('swingarm',p)
# ================================================================ Schwingen (laenger: Eintrag "lang" in Metern; bike_zubehoer._schwinge schiebt Rad, Zange und Kette mit)
def arm_x(g):
    """wie am Serienarm: vorn schmaler, damit der Arm am Rahmen vorbeikommt"""
    V=g.V.copy();f=(np.interp(V[:,1],V3(RAH.S_X)[:,0],V3(RAH.S_X)[:,1])-80)/21.;f=np.where(V[:,1]<-560,1.,f);V[:,0]=np.where(V[:,0]>80,80+(V[:,0]-80)*f,V[:,0]);return Geo(V,g.T,g.UV)
def schwinge_quer(m='kasten'):
    p=P();K=fillet([(-190,452),(-206,474),(-262,492),(-296,488),(-300,470),(-262,452),(-216,436)],[8,10,16,8,8,20,10],20,True);K=Polygon(K).difference(Point(-150,425).buffer(79.5,quad_segs=24)).buffer(-1.5).buffer(1.5,quad_segs=3);K=max(K.geoms,key=lambda q:q.area) if hasattr(K,'geoms') else K
    for g,x0,x1 in((K,-80,50.5),(K.intersection(box(-400,463.5,0,600)),49,80)):p.add(ext(co(g.simplify(.15).exterior),x0,x1,1.4,k=1).xf(YZl),m)
    p.add(RAH.lappen([(-257,635),(-280,607),(-298,576),(-304,552),(-305,533)],[37,38,38,37,35],[1,1,.8,.3,0]),'gummi');e=unit(V3([0,-36.,13.5]));n=V3([0,-e[2],e[1]])*-1.;R=np.stack([V3([-1.,0,0]),e,n],1);c=V3([0,-316,534.4]);p.add(ext(rrect(70,24,2),0,2.4,.6,k=1).xf(R,c),'gummi');p.add(ext(rrect(64,13,1.5),2.4,4.4,.6,k=1).xf(R,c),'bruenier')
    for x in(-22,22):p+=bolt(5,9.5,3,typ='inbus',washer=False).xf(R,c+n*4.4+[x,0,0])
    return p
def achsaufnahme(L,m='gefraest',x=98.):
    """Achse mit Mutter, Langloch-Platte und Spannschraube; L = Verlaengerung"""
    q=P();y=-630.-L;e=V3([0,-.981,-.196]);M=np.stack([-e,V3([0,-.196,.981]),V3([1.,0,0])],1);q.add(ext(rrect(62,21,4),0,2.6,.7,k=1).xf(M,(x-1.6,y,324)),'schwarz');q.add(ext(rrect(30,26,3),0,4.4,1.,k=1).xf(M,(x+.8,y,324)),m);q+=RAH.onx(bolt(12,19,9,typ='mutter',ueber=5),(x+5,y,324));q.add(rev([(2.6,0),(2.6,26)],10).xf(aim(-e),V3([x+3,y,324])-e*15),'schraube');q.add(hexa(10,5,.7,beide=True).xf(aim(-e),V3([x+3,y,324])-e*32),'schraube')
    p=q.both();p.add(rev([(8,-x),(8,-58)],18).xf(FRO.AX,(0,y,324)),'stahl');p.add(rev([(8,58),(8,x)],18).xf(FRO.AX,(0,y,324)),'stahl');return p
def leitung_lang(L):
    q=[(-69.8,-158,446),(-69.8,-181,457),(-71.5,-199,474),(-86,-224,487),(-93,-290,512),(-93,-340,506),(-92,-440-L*.5,452),(-92,-520-L,408),(-84,-566-L,404),(-80,-584-L,440),(-84,-592-L,452)];p=P();p.add(tube(spline([V3(k,float) for k in q],36),2.6,8),'kabel')
    for y,z in((-290,511),(-440-L*.5,452)):p.add(ext(rrect(10,14,3),-4,4,1,k=1).xf(aim((0,-1,-.4)),(-92,y,z-1)),'gummi')
    return p
def kettenfinne(L,m='schwarz'):
    Fi=[(-674-L,478),(-388,493),(-372,491),(-376,480),(-492-L*.6,426),(-506-L*.6,436),(-560-L,447),(-650-L,463)];p=P();p.add(RAH.yz(RAH.platte(fillet(Fi,[1,3,2,3,4,6,20,10],20,True),-1.6,1.6,.9,1,(),30.,True),80.5),m);return p
@teil('schwinge','er_dae_schwinge',E,farbe=['#141517',.55,.4],lang=.06)
def _(B):
    """EBMX-Schwinge (revrides.com, 670 $; lang: chargedcycleworks.com, 789 $): kantige schwarze Kastenarme mit gefraesten Dreieckstaschen, helle Achsplatten"""
    L=60.;top=[(-160,466),(-200,470),(-296,502),(-318,506),(-345,500)];A=Polygon(fillet(top+[(-560,402),(-650-L,350),(-672-L,346),(-674-L,300),(-640-L,298),(-420,330),(-172,398),(-140,400),(-128,425),(-138,455)],[8,40,20,16,30,40,20,6,6,20,60,20,16,20,16],16,True));I=A.buffer(-9).intersection(box(-612-L,0,-176,900))
    Z=[(-186,430),(-262,500),(-300,366),(-392,490),(-424,346),(-512,430),(-548,322),(-636,372)];rip=unary_union([LineString([a,b]).buffer(4.6) for a,b in zip(Z[:-1],Z[1:])]);T=weich(I.difference(rip),2.6);T=unary_union([g for g in(T.geoms if hasattr(T,'geoms') else [T]) if g.area>260]);q=P()
    q.add(arm_x(RAH.yz(vieleck(A,-6,6.5,1.6,1),80)),'rot');q.add(arm_x(RAH.yz(vieleck(A.difference(T),-.1,12,1.2,1,False),86.4)),'rot');q=q.both();q+=schwinge_quer('rot')+achsaufnahme(L)+leitung_lang(L)+kettenfinne(L)
    for s in(1,-1):
        for y,z in((-214,452),(-236,484),(-310,494)):q+=RAH.onx(bolt(6,10,3,typ='inbus',washer=False),(s*float(80+18*(np.interp(y,V3(RAH.S_X)[:,0],V3(RAH.S_X)[:,1])-80)/21.),y,z),s)
        q+=schrift('EBMX',12,np.stack([V3([0,float(s)*.947,.32]) if 0 else unit(V3([0,float(s)*.93,float(s)*.36])),unit(V3([0,-.36,.93])),V3([float(s),0,0])],1),(s*98.3,-455,398),'dekorw',.35) if 0 else P()
    B.an('swingarm',q)
@teil('schwinge','er_schw_carbon',E,farbe=['#b9bdc4',.9,.28],lang=.1)
def _(B):
    """Rennschwinge 100 mm laenger: runde Carbonarme, oben mit Strebe, gefraeste helle Enden (Art der Carbonschwingen an Rennmaschinen; Laenge wie Heavy Hitter Rogue 2,5 bis 4 Zoll, gritshift.com, 899 $)"""
    L=100.;q=P();sec=superell(1.,1.,2.8,22);C=spline([(86.6,-196,440),(87.4,-300,428),(88.2,-430,393),(88.2,-560,358),(88.2,-672,334)],34);t=np.linspace(0,1,34);q.add(sweep(C,sec,up=V3([0,0,1.]),scale=np.c_[np.interp(t,[0,.12,.5,1],[24,31,28,18.5]),np.full(34,12.2)]),'carbon')
    Q=spline([(86.6,-214,466),(87,-300,494),(87.4,-420,478),(88,-560,414),(88,-650,356)],30);q.add(sweep(Q,sec,up=V3([0,0,1.]),scale=np.c_[np.interp(np.linspace(0,1,30),[0,.2,1],[11,13,10.]),np.full(30,10.4)]),'carbon')
    K=Polygon(fillet([(-160,466),(-200,470),(-262,492),(-292,498),(-296,488),(-262,474),(-240,452),(-236,418),(-172,398),(-140,400),(-128,425),(-138,455)],[8,20,20,3,3,16,16,12,20,16,20,16],16,True));q.add(arm_x(RAH.yz(vieleck(K,-6,18.6,2.,2),80)),'rot');U=fillet([(-190,480),(-214,470),(-338,512),(-342,524),(-322,528),(-220,498)],[6,6,6,8,10,10],20,True);q.add(RAH.yz(ext(U,-6,6,1.4,k=1),84),'rot')
    E_=Polygon(fillet([(-636,366),(-664,360),(-770,342),(-776,318),(-760,298),(-700,302),(-640,320)],[8,20,8,8,8,20,8],20,True));q.add(RAH.yz(vieleck(E_,-7,16,2.,2),82),'rot')
    for y,z in((-660,344),(-660,330)):q+=RAH.onx(bolt(5,8.6,3,typ='inbus',washer=False),(98,y,z))
    for y,z in((-222,452),(-222,428),(-250,482)):q+=RAH.onx(bolt(6,10,3,typ='inbus',washer=False),(float(80+18.6*(np.interp(y,V3(RAH.S_X)[:,0],V3(RAH.S_X)[:,1])-80)/21.),y,z))
    q=q.both();q+=schwinge_quer('kasten')+achsaufnahme(L,'rot',99.)+leitung_lang(L)+kettenfinne(L,'carbon');B.an('swingarm',q)
# ================================================================ Lenker (Marken ik_hand_*__<id>: Griffe, Hebel und Spiegel wandern mit; "hebt" = Verschiebung fuer das Display in Metern)
sanft=lambda x,a,b:(lambda t:t*t*(3-2*t))(np.clip((np.asarray(x,float)-a)/(b-a),0,1))
def verbiegen(p,f):
    Q=P()
    for g,m,b in p.it:Q.add(Geo(f(g.V),g.T,g.UV),m,b)
    return Q
def lenker_marken(B,d):
    for q in 'lr':
        for m in('ik_hand_','anb_griff_','anb_spiegel_'):n=B.M[m+q];B.N.append(Node(m+q+'__'+B.t['id'],'steer',n.o+d,n.R))
def stange_er(q,m):
    c=FRO._weich([V3(k,float) for k in q]);d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);L=d[-1];s=np.abs(d-L/2);r=np.interp(s,[0,62,150,400],[17.4,17.4,11.2,11.2]);n=22;a=np.arange(n)*2*math.pi/n
    return P((sweep(c,np.stack([np.cos(a),np.sin(a)],1),up=V3([0,1.,0]),scale=np.stack([r,r],1)),m,None))
def schalterwerk():return FRO.gl(FRO.schalter_l())+FRO.gl(FRO.gasgriff()).mir()
@teil('lenker','er_len_hoch',E,aus=['klemmung','leitungen'],hebt=True)
def _(B):
    """Lenkererhoehung 40 mm (SHE7007, chargedcycleworks.com, 59 $): hoher gegossener Klemmbock unter dem Serienlenker, das Display wandert mit"""
    D=FRO.UF*40.;p=(FRO.lenker()+schalterwerk()).xf(t=D);p+=verbiegen(FRO.kabel_lenker()+FRO.leitung_oben(),lambda V:V+D*sanft(V[:,2],990,1046)[:,None])
    U=Polygon(fillet([(-19,701),(40,701),(43,712),(35,728),(36,752),(48,772),(51.2,788),(51.2,805.4),(6.2,805.4),(3,790),(-6,774),(-15,744),(-23,718)],[3,3,8,12,14,12,8,1,1,8,12,16,8],16,True));H=Polygon(fillet([(-6,722),(24,722),(22,752),(30,778),(12,780),(2,756)],[7,7,14,6,6,14],16,True))
    k=P();k.add(nt(vieleck(U.difference(H),-29,29,3.2,2)),'kasten')
    for s in(1,-1):k.add(nt(vieleck(U.buffer(-5).difference(H.buffer(4)),28.8*s if s>0 else -30.4,30.4*s if s>0 else 28.8*s,.6)),'kasten')
    O=fillet([(6.2,807.4),(51.2,807.4),(51,818),(44,828),(36,831),(21,831),(13,828),(6.4,818)],[1,1,4,5,8,8,5,4],20,True);k.add(nt(ext(O,-29,29,2.6,k=2)),'kasten')
    for x in(-19,19):
        for n in(11.5,45.8):k.add(rev([(6.2,815),(6.2,827),(4.8,827.6)],18).xf(t=(x,n,0)),'kasten');k+=bolt(6,10,4,typ='inbus',washer=False).xf(t=(x,n,827.2))
    for s in(1,-1):
        k.add(ext(rrect(15,34,5),700,711,2,k=1).xf(t=(s*35.5,12,0)),'kasten')
        for n in(3,21):k+=bolt(6,10.5,6,typ='inbus',washer=False).re(schraube='bruenier').xf(t=(s*36,n,711))
    k.add(lathe([(24,701),(24,711),(21,716),(12,719),(0,719.6)],40,3).xf(t=(0,SN,0)),'schwarz');k+=schrift('40 MM',7,np.stack([V3([1.,0,0]),V3([0,.33,.944]) if 0 else unit(V3([0,.6,16.])),unit(V3([0,16.,-.6]))],1),(0,37.6,742),'dekorw',.5) if 0 else P();p+=fk(k);B.an('steer',p);lenker_marken(B,D)
@teil('lenker','er_len_70',E,farbe=['#c01818',.8,.28],aus=['leitungen'])
def _(B):
    """roter konischer Alulenker mit 70 mm Hoehe (Warp 9, chargedcycleworks.com, 105 $): steile Kroepfung, Riffelung an der Klemmung"""
    D=V3([0,-10.,44.]);G=FRO.GI-FRO.GO*70+D;l=[V3([-396,211.8,1040.])+D,G,V3([-112,301.5,1022.5]),V3([-58,303,1021])];q=l+[k*V3([-1,1,1]) for k in l[::-1]];p=stange_er(q,'rot')+schalterwerk().xf(t=D)
    for s in(1,-1):
        for i in range(7):p.add(rev([(17.35,0),(17.75,.5),(17.75,1.1),(17.35,1.6)],30).xf(FRO.AX,(s*(48.6+i*2.4)-.8,303,1021)),'rot')
        a=V3([-118,300.6,1026.]);b=G+V3([0,0,0]);u=unit(b-a);c=a+(b-a)*.42;r=13.2;n=unit(V3([0,1.,.25]));n=unit(n-u*(n@u));M=np.stack([-u,np.cross(n,-u),n],1);w=schrift('WARP 9',9.5,M,c+n*(r-.6),'dekorw',1.);p+=w if s>0 else w.xf(np.diag([1.,1,1]),V3([0,0,0])) if 0 else P()
    a,b=V3([-112,301.5,1022.5]),G;u=unit(b-a);n=unit(V3([0,1.,.2]));n=unit(n-u*(n@u));M=np.stack([u,np.cross(n,u),n],1);p+=schrift('WARP 9',9.5,M,a+(b-a)*.52+n*11.7,'dekorw',.9);M=np.stack([-u*V3([-1,1,1]),0*u,n],1);M[:,0]=u*V3([-1,1,1])*-1;M[:,0]*=1;M[:,1]=np.cross(M[:,2],M[:,0]);p+=schrift('WARP 9',9.5,M,(a+(b-a)*.52+n*11.7)*V3([-1,1,1]),'dekorw',.9)
    p+=verbiegen(FRO.kabel_lenker()+FRO.leitung_oben(),lambda V:V+D*(sanft(np.abs(V[:,0]),36,190)*sanft(V[:,2],1012,1040))[:,None]);B.an('steer',p);lenker_marken(B,D)
# ================================================================ Hebel
def pumpe_ohne_hebel():
    p=P();p.add(FRO._pumpe(),'bruenier');p+=bolt(6,10,3,typ='inbus',washer=False).xf(aim((1,0,0)),(4.4,34,-24))
    for z in(-46,-38):p+=bolt(4,7,2.6,typ='inbus',washer=False).xf(aim((-1,0,0)),(-8.6,-18.6,z))
    for i in range(6):p.add(rev([(7.2-i*.5,-93-i*3.8),(8.6-i*.55,-92-i*3.8),(8.6-i*.55,-90.4-i*3.8),(7.2-i*.5,-89.2-i*3.8)],14).xf(t=(-2,27,0)),'gummi')
    p.add(rev([(4.4,-114),(7.,-90)],14).xf(t=(-2,27,0)),'gummi');return p
HZ=V3([[0,0,-1.],[0,1,0],[1,0,0]])                                                        # Umriss (z nach aussen, y nach vorn), Dicke quer (x)
def hebelpaar(B,f,**k):
    for q,s in(('l',1),('r',-1)):p=FRO.gl((pumpe_ohne_hebel()+f()).xf(rotm((0,0,1),FRO.HA)))+FRO.behaelter();B.an('steer',p if s>0 else p.mir(),'__'+q,o=FRO.GI*V3([s,1,1]),R=FRO.FR)
@teil('armaturen','er_arm_cnc',E,farbe=['#1f63d6',.82,.28])
def _(B):
    """Warp-9-Klapphebel (warp9racing.com, 46 $): schwarzer Fuss, Klappgelenk, farbiges Hebelblatt mit Sechskantmulden, Stellrad"""
    def f():
        p=P();F=fillet([(-32,28),(-20,26),(-8,36),(2,42),(6,47),(4,56),(-4,58),(-12,50),(-24,43),(-33,38)],[4,4,8,8,4,4,6,8,10,4],20,True);p.add(ext(ccw(F),-2.6,8.4,1.6,k=2).xf(HZ),'schwarz')
        hx=lambda z,y,r=3.3:V3([(z+r*math.cos(rad(60*i+30)),y+r*math.sin(rad(60*i+30))) for i in range(6)]);L=fillet([(1,43),(10,45),(40,47),(72,45),(84,44),(87,50),(83,56),(70,56.6),(40,59),(14,58),(1,56)],[3,20,40,30,4,5,5,20,40,16,3],16,True)
        p.add(ext(ccw(L),-3.4,9.2,2.2,[hx(z,float(np.interp(z,[14,40,76],[51.4,53,50.6]))) for z in(20,31,42,53,64,75)],k=2).xf(HZ),'rot');p.add(rev([(4.4,-10),(4.4,4)],16).xf(aim((1,0,0)),(0,50,-1)),'edelstahl');p+=bolt(5,8,2,typ='inbus',washer=False).xf(aim((1,0,0)),(4,50,-1))
        p.add(ext(V3([((6.2+(.8 if i%2 else 0))*math.cos(math.pi*i/9),(6.2+(.8 if i%2 else 0))*math.sin(math.pi*i/9)) for i in range(18)]),-3,3,.8,k=1).xf(aim((0,-.35,1)),(-3,31,-10)),'zeiger');return p
    hebelpaar(B,f)
@teil('armaturen','er_arm_reku',E,farbe=['#e8590c',.1,.4])
def _(B):
    """kurzer Hebel mit Sensor fuer die Motorbremse (Art der Rekuperations-Bremshebel fuer E-Mopeds, 30 bis 40 $): Sensorkasten am Drehpunkt, Kabel zum Schalterblock, orange Markierung"""
    def f():
        p=P();c=spline(V3([(-3,34,-24),(-3,43,-12),(-3,49,4),(-3,52,22),(-3,51,38),(-2.4,49.5,46)],float),20);t=np.linspace(0,1,20);p.add(flachstab(c,np.interp(t,[0,.2,.6,.9,1],[7.4,6.4,6.4,6.,5.2]),np.interp(t,[0,.2,1],[4.4,4.2,3.9]),12),'gabelalu')
        p.add(rev(fillet([(0,-7)]+[(7*math.cos(x),7*math.sin(x)) for x in np.linspace(-1.3,1.3,7)]+[(0,7)],0),16).xf(t=c[-1]+[0,.6,4]),'gabelalu');p.add(ext(rrect(15,22,3),0,7.6,1.2,k=1).xf(aim((1,0,0),(0,0,1)),(5.2,30,-40)),'plastik');p.add(ext(rrect(9,14,2),7.5,8.2,.2,k=1,bot=False).xf(aim((1,0,0),(0,0,1)),(5.2,30,-40)),'rot')
        for d_ in(-8,8):p+=bolt(3,5.4,1.6,typ='inbus',washer=False).xf(aim((1,0,0)),(12.4,30,-40+d_))
        p.add(tube(spline([V3([9,30,-51]),V3([9,30,-58]),V3([6,22,-66]),V3([8,10,-70]),V3([10,2,-70])],16),1.8,7),'kabel');p.add(lathe([(10.2,-3),(13.4,-3),(13.4,3),(10.2,3)],20,.5).xf(aim(unit(c[8]-c[6])) if 0 else np.eye(3),(0,0,0)),'rot') if 0 else None;return p
    hebelpaar(B,f)
# ================================================================ duenne gewoelbte Schilder (Handschutz, Masken, Tafeln)
def schild(pg,f,d=2.4,seg=7.,teile=None):
    """Flaeche pg (u,v) mit Loechern, f(u,v,h) -> Punkte; Vorderseite h=0, Rueckseite h=-d, runde Kante"""
    import shapely
    pg=shapely.segmentize(pg.simplify(.05),seg);I=pg.buffer(-.7,join_style='mitre');gs=[]
    for h,g,v in((0.,I,1),(-d,I,-1)):
        x0,y0,x1,y1=g.bounds;st=seg*2.4;zel=[g0.intersection(box(a,b,a+st,b+st)) for g0 in([g] if teile is None else [g.intersection(k) for k in teile]) if not g0.is_empty for a in np.arange(x0,x1,st) for b in np.arange(y0,y1,st)];q=unary_union([]) if 0 else None
        for z in zel:
            z=[k for k in(z.geoms if hasattr(z,'geoms') else [z]) if k.geom_type=='Polygon' and k.area>.02]
            for k in z:
                V,T=RAH._netz2d(k)
                if len(T):G=Geo(f(V[:,0],V[:,1],np.full(len(V),h)),T);gs.append(G if v>0 else G.flip())
    for q in(pg.geoms if hasattr(pg,'geoms') else [pg]):
        for r,loch in [(q.exterior,False)]+[(i,True) for i in q.interiors]:
            c=ccw(V3(r.coords)[:-1]);t=np.roll(c,-1,0)-np.roll(c,1,0);t/=np.linalg.norm(t,axis=1,keepdims=True)+1e-9;n=np.c_[t[:,1],-t[:,0]]*(-1 if loch else 1);ci=c-n*.7
            R=np.stack([f(a[:,0],a[:,1],np.full(len(a),h)) for a,h in((ci,0.),(c,-.7),(c,-d+.7),(ci,-d))]);G=grid(R,False,True);m=len(c)
            k=G.V[G.T];nn=np.cross(k[:,1]-k[:,0],k[:,2]-k[:,0]);mi=f(c[:,0]+n[:,0],c[:,1]+n[:,1],np.full(m,-d/2))-f(c[:,0],c[:,1],np.full(m,-d/2));w=np.einsum('ij,ij->i',nn,mi[np.minimum(G.T[:,0]%m,m-1)]).sum();gs.append(G if w>0 else G.flip())
    m=pg.representative_point();e=lambda a,b,h:f(np.array([m.x+a]),np.array([m.y+b]),np.array([float(h)]))[0];n=e(0,0,0);dreh=np.linalg.det(np.stack([e(.1,0,0)-n,e(0,.1,0)-n,e(0,0,.1)-n]))<0   # Abbildung spiegelt: Flaechen umdrehen
    g=RAH.kanten(join([Geo(k.V,k.T) for k in gs]),24);return g.flip() if dreh else g
@teil('griffe','er_gri_schutz',E,bau='er')
def _(B):
    """Handschutz (Warp 9, revrides.com, 45 $) in Carbon-Optik: gewoelbte Schale mit vier Schlitzen, Aluarm mit Schelle innen am Lenker"""
    O=Polygon(fillet([(-66,-22),(-34,-30),(20,-44),(74,-40),(112,-18),(122,6),(106,26),(60,34),(6,30),(-32,18),(-66,8)],[8,14,24,24,14,12,16,24,24,14,8],14,True));sl=unary_union([LineString([(z-8,x-1.5+.05*z),(z+8,x+.05*z)]).buffer(2.4) for z,x in((14,16),(44,17),(74,14),(20,-8),(52,-7))])
    def f(z,x,h):
        y=np.interp(z,[-66,-30,20,70,122],[60,78,87,82,62])-.0052*(x+4)**2+h;return np.stack([x,y,z],1)
    s=P();s.add(schild(O.difference(sl),f,2.6),'carbon')
    a=P();c=spline([(0,18,-92),(-2,40,-92),(-6,58,-84),(-8,66,-70),(-8,66,-56)],18);a.add(sweep(c,rrect(16,6,2),up=V3([1.,0,0])),'schwarz');a.add(lathe([(11.4,-8),(18.6,-8),(19.4,-7),(19.4,7),(18.6,8),(11.4,8)],28,.6).xf(t=(0,0,-92)),'schwarz');a+=bolt(5,8.6,3,typ='inbus',washer=False).xf(aim((-1,0,0)),(-12,14,-92))
    for z in(-60,):M=aim((0,1,.0));a+=bolt(6,13,3,typ='inbus').xf(M,(-8,float(f(np.array([-58.]),np.array([-8.]),np.array([0.]))[0,1])+.2,-58))
    for q in 'lr':
        n=B.M['griffe__stock__'+q];p=FRO.gl(FRO.griff())+FRO.gl(s+a);B.an('steer',p if q=='l' else p.mir(),'__'+q,o=n.o,R=n.R)
# ================================================================ Fussrasten (lokal wie die Serienraste: x nach aussen, y nach vorn, z hoch, Mitte der Trittflaeche; Bolzen bei x -68)
def raste_an(B,p,**k):
    for q,s in(('l',-1),('r',1)):a=p.xf(np.eye(3),(190,-170,305));B.an('frame',a if s>0 else a.mir(),'__'+q,o=(s*122,-170,305),**k)
def rasten_zunge(m):
    p=P();p.add(ext(fillet([(-76,-9),(-46,-17),(-46,17),(-76,9)],[7,4,4,7],24,True),-7,7,1.5,k=1),m);p.add(rev([(5,-15),(5,15)],14).xf(t=(-68,0,0)),'stahl')
    for a in(-13,9):p.add(rev([(9,a),(9,a+4)],16).xf(t=(-68,0,0)),'schraube')
    return p
def zackenrand(c,h0,h1,z,d=4.2,teil=10.,mat='stahl'):
    """aufgestellter Blechrand laengs der geschlossenen Bahn c mit Saegezaehnen oben"""
    n=int(np.linalg.norm(np.roll(c,-1,0)-c,axis=1).sum()/teil)*2;c=resample(ccw(c),n,True);t=np.roll(c,-1,0)-np.roll(c,1,0);t/=np.linalg.norm(t,axis=1,keepdims=True);m=np.c_[t[:,1],-t[:,0]]*d/2;top=np.where(np.arange(n)%2,h1+z,h1)
    G=grid(np.stack([np.c_[c-m,np.full(n,h0)],np.c_[c+m,np.full(n,h0)],np.c_[c+m,top-1.],np.c_[c+m*.55,top],np.c_[c-m*.55,top],np.c_[c-m,top-1.],np.c_[c-m,np.full(n,h0)]]),False,True);G=RAH.kanten(G,26);v=G.V;a=np.einsum('ij,ij->i',v[G.T[:,0]],np.cross(v[G.T[:,1]],v[G.T[:,2]])).sum();return G if a>0 else G.flip()
@teil('fussrasten','er_fus_mx',E)
def _(B):
    """breite Stahlrasten (SHE7030, chargedcycleworks.com, 69 $): offener Blechrahmen 100 x 62, Saegezaehne rundum, zwei gezahnte Querstege, geschweisst"""
    p=rasten_zunge('stahl');c=V3(fillet([(-48,-23),(-36,-31),(44,-31),(52,-22),(52,22),(44,31),(-36,31),(-48,23)],[6,8,8,8,8,8,8,6],16,True));p.add(zackenrand(c,-11,5.5,4.6),'stahl')
    for x in(-15,17):
        n=13;y=np.linspace(-29.4,29.4,n);z=np.where(np.arange(n)%2,9.6,5.4);g=join([grid(np.stack([np.c_[np.full(n,x-2),y,np.full(n,-9.)],np.c_[np.full(n,x+2),y,np.full(n,-9.)],np.c_[np.full(n,x+2),y,z],np.c_[np.full(n,x-2),y,z],np.c_[np.full(n,x-2),y,np.full(n,-9.)]]),False,False)]);g=RAH.kanten(g,26);p.add(g if (g.V[g.T[:,0]]-[x,0,0])[:,0]@np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,0]>0 else g.flip(),'stahl')
        for y_ in(-28.8,28.8):p.add(tube([(x-2.6,y_,-8),(x-2.6,y_,3)],1.7,7),'bruenier')
    p.add(ext(rrect(26,44,6),-9.5,-4.5,1.2,[circle(7,18)],k=1).xf(t=(-38,0,0)),'stahl')
    for y in(-16,16):p.add(tube([(-49,y,-6),(-49,y,6)],2.,7),'bruenier')
    raste_an(B,p)
def raste_oval(farbe,O,H,stifte,hoch=(-8.5,7.5)):
    p=rasten_zunge(farbe);o=weich(Polygon(fillet(O,14,16,True)),4.,5);h=unary_union([weich(Polygon(q),2.6,4) for q in H]).intersection(o.buffer(-6.4));L=[co(g.exterior) for g in(h.geoms if hasattr(h,'geoms') else [h]) if g.area>30]
    p.add(ext(co(o.exterior),hoch[0],hoch[1],1.8,L,k=2),farbe);rand=o.buffer(-3.2).exterior;st=[tuple(rand.interpolate(t,normalized=True).coords[0]) for t in np.linspace(0,1,stifte,endpoint=False)];return p,o,st
def stifte_an(p,st,z,m='edelstahl'):
    for x,y in st:p.add(ext(circle(2.15,8),z-1.,z+4.2,.7,k=1,bot=False).xf(t=(x,y,0)),m)
@teil('fussrasten','er_fus_warp',E,farbe=['#6a35b8',.82,.28])
def _(B):
    """gefraeste Rasten mit Stahlstiften (Rippin RS, revrides.com, 99 $): taillierter Umriss, hohe Wangen, Y-Streben, 22 Stifte"""
    p,o,st=raste_oval('rot',[(-50,-20),(-34,-32),(4,-29),(40,-34),(55,-20),(55,20),(40,34),(4,29),(-34,32),(-50,20)],[[(-40,-26),(-10,-26),(-22,-4),(-40,-4)],[(-40,4),(-22,4),(-10,26),(-40,26)],[(-3,-26),(24,-28),(12,-4),(-14,-4)],[(-14,4),(12,4),(24,28),(-3,26)],[(31,-28),(52,-28),(52,-3.4),(19,-3.4)],[(19,3.4),(52,3.4),(52,28),(31,28)]],22);stifte_an(p,st+[(-17.8,0),(15.6,0),(-1,0)],7.5);raste_an(B,p)
@teil('fussrasten','er_fus_stift',E,farbe=['#1c56c8',.82,.3])
def _(B):
    """breite CNC-Rasten (dirtybikeusa.com, 89 $): fast rechteckige Plattform 104 x 72, drei Laengsfenster, silberne Schraubstifte auch auf den Stegen"""
    p,o,st=raste_oval('rot',[(-50,-28),(-38,-37),(46,-37),(56,-27),(56,27),(46,37),(-38,37),(-50,28)],[[(-41,-30),(46,-30),(48,-16),(-41,-16)],[(-41,-8),(-6,-8),(-6,8),(-41,8)],[(4,-8),(48,-8),(48,8),(4,8)],[(-41,16),(48,16),(46,30),(-41,30)]],20,(-9,6.5));q=[(x,y) for x in(-32,-14,14,32) for y in(-12,12)]+[(-1,0)];stifte_an(p,st+q,6.5);raste_an(B,p)
@teil('fussrasten','er_fus_sozius',E,mit=['fussrasten__stock__l','fussrasten__stock__r'])
def _(B):
    """Klapprasten fuer den Mitfahrer (dirtybikeusa.com, gefraester Halter 249 $, Rasten 89 $): Aluhalter an den beiden Schrauben der Fahrerraste, Arm nach hinten, Raste mit Gummistegen"""
    for q,s in(('l',-1),('r',1)):
        g=Polygon(fillet([(-124,322),(-136,312),(-152,320),(-196,362),(-262,382),(-318,384),(-346,388),(-350,410),(-332,421),(-300,417),(-250,414),(-196,404),(-160,396),(-150,370),(-128,348)],[9,9,14,40,40,20,10,10,10,20,40,30,12,20,10],16,True)).difference(unary_union([Point(-171,378).buffer(5.4),Point(-141,330).buffer(5.4)]+[Polygon(fillet([(-206,374),(-256,392),(-256,403),(-206,392)],4,20,True)),Polygon(fillet([(-268,392),(-312,394),(-312,407),(-268,404)],4,20,True))]))
        p=P();p.add(RAH.yz(vieleck(g,0,8,1.4,2),110.4),'gefraest')
        for y,z in((-171,378),(-141,330)):p+=RAH.inbus(10,y,z,118.4,19,6)
        # Gelenkgabel und Raste, quer nach aussen
        for z in(390,411):p.add(ext(fillet([(112,-344),(134,-341),(140,-330),(134,-319),(112,-316)],[2,8,8,8,2],24,True),z-3,z+3,1.,k=1),'gefraest')
        p.add(ext(rrect(28,24,4),110.8,117,1.5,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,-330,400.5)),'gefraest');p.add(rev([(4,-17),(4,17)],14).xf(t=(129,-330,400.5)),'stahl');p.add(rev([(0,-19),(7,-19),(7,-15.6),(0,-15.6)],16).xf(t=(129,-330,400.5)),'schraube')
        p.add(ext(rrect(17.4,20,4),120.5,142,1.5,k=1).xf(V3([[0,0,1.],[0,1,0],[-1,0,0]]),(0,-330,400.5)),'gabelalu');p.add(ext(rrect(19,30,7),140,206,2.6,k=2).xf(V3([[0,0,1.],[0,1,0],[-1,0,0]]),(0,-330,400.5)),'gabelalu')
        for i in range(6):p.add(ext(rrect(6,27,1.6),9.0,12.6,1.2,k=1,bot=False).xf(t=(149+i*10,-330,400.5)),'gummi')
        B.an('frame',p if s>0 else p.mir(),'__'+q,o=(s*122,-330,400))
# ================================================================ Licht vorn (lokal LM: x links, y hoch, z vorwaerts; Haltearme der Serie enden bei x +-30, y -8, z -2)
def linse(p,x,y,r,z,chip=4.2,tief=.72,ring=None):
    c=(x,y,0);p.add(rev([(r,z),(r*.93,z-r*.20),(r*.76,z-r*.45),(r*.5,z-r*tief*.92),(0,z-r*tief)],30).xf(t=c),'chrom');p.add(ext(rrect(chip,chip,.7),z-r*tief-.2,z-r*tief+1.3,.4,k=1,bot=False).xf(t=c),'licht_vorn')
    p.add(rev([(r,z+.1),(r*.7,z+.9),(r*.35,z+1.4),(0,z+1.6)],30).xf(t=c),'glas')
    if ring:p.add(lathe([(r-.2,z-.4),(r+1.6,z-.4),(r+1.6,z+1.4),(r+.4,z+2.),(r-.2,z+1.2)],30,.3).xf(t=c),ring)
YZX=V3([[0,0,1.],[1,0,0],[0,1,0]])
@teil('scheinwerfer','er_lic_bar',E)
def _(B):
    """schmale LED-Leiste (Art der einreihigen 7-Zoll-Leisten, 45 $): Strangprofil mit Kuehlrippen, Endkappen, sechs Reflektoren"""
    p=P();q=P();o=fillet([(-16,2),(-16,23.5),(16,23.5),(16,2),(11,-2),(-11,-2)],[2,.6,.6,2,3,3],20,True);q.add(ext(o,-82,82,.8,k=1).xf(YZX),'schwarz')
    for i in range(7):q.add(ext(rrect(1.8,14,.7),-80,80,.5,k=1).xf(YZX,(0,-13.2+i*4.4,-6.4)),'schwarz')
    for s in(1,-1):
        q.add(ext(rrect(36,44,3.2),0,4.4,1.2,k=2).xf(aim((s,0,0),(0,0,1)),(s*82,0,11)),'schwarz')
        for y,z in((-13,-5),(13,-5),(-13,27),(13,27)):q+=bolt(4,7,2.4,typ='inbus',washer=False).xf(aim((s,0,0)),(s*86.4,y,z))
    q.add(ext(rrect(164,32,3),22.6,31.4,.8,[rrect(157.4,24.8,2)],k=1),'schwarz');q.add(vieleck(Polygon(rrect(158,25,2)).difference(unary_union([Point(-65+i*26,0).buffer(11.7,quad_segs=8) for i in range(6)])),32.2,33.,.2,1),'plastik')
    for i in range(6):linse(q,-65+i*26,0,11.6,33.2,3.4)
    q.add(ext(rrect(160,27,2.4),33.4,35.8,1.,k=1,bot=False),'glas');q.add(ext(rrect(162,29,3),30.4,34.6,.8,[rrect(156,23.4,1.6)],k=1),'schwarz')
    for s in(1,-1):q.add(ext(fillet([(-17,-12),(-17,2),(-6,5),(4,5),(4,-3),(-9,-5),(-9,-12)],[1,3,2,2,1,2,1],20,True),s*30-9,s*30+9,.7,k=1).xf(YZX,(0,-6,-9)),'bruenier') if 0 else q.add(ext(rrect(18,10,2),-9.4,-1.4,1.,k=1).xf(t=(s*30,-9,0)),'bruenier')
    p+=q.xf(LM_,FRO.LH+[0,0,-1]);B.an('steer',p+FRO.halter(),o=FRO.LH)
LM_=FRO.LM
def bock(B,p,m,b,z0,yd,s=6.,breit=20.):
    """gefraester U-Bock auf den Haltearmen: Quersteg unten, zwei Wangen bis zum Drehpunkt der Lampe. Welt: y vorn, z hoch"""
    p.add(ext(rrect(20,9,2.6),-b,b,1.,k=1).xf(YZX,(0,352,z0)),m)
    for q in(1,-1):
        w=Polygon(fillet([(340,z0-4.5),(364,z0-4.5),(yd+9,yd*0+z0+22),(yd+11,z0+yd*0+38),(yd+4,z0+49),(yd-8,z0+47),(yd-14,z0+34),(342,z0+8)],[4,8,14,9,9,9,14,6],20,True)).difference(Polygon(fillet([(353,z0+6),(362,z0+9),(yd-3,z0+27),(yd-9,z0+25)],3,20,True)))
        p.add(RAH.yz(vieleck(w,0,s,1.2,1),q*b if q>0 else -b-s),m);p+=RAH.inbus(8,yd-1,z0+38,b+s,15,5) if q>0 else RAH.inbus(8,yd-1,z0+38,b+s,15,5).mir()
        for y in(346,):p+=bolt(5,9,4,typ='inbus').xf(aim((0,0,1)),(q*30,352,z0+4.5))
        p.add(ext(rrect(13,16,2),z0-11,z0-4.4,1.,k=1).xf(t=(q*30,347,0)),'bruenier')
@teil('scheinwerfer','er_lic_gross',E,farbe=['#c01818',.8,.28])
def _(B):
    """grosse Rundlampe (Warp 9 Big Light Kit, revrides.com, 164 $): gerippte Aluschale, sieben Linsen, Tagfahrlichtring, roter gefraester Bock"""
    p=P();c=V3([0,402,1012.]);q=P();R=50.;q.add(lathe([(0,-30),(24,-30),(30,-26),(R-6,-10),(R-1,-4),(R,0),(R,15),(R-2,18),(R-6,18.6),(R-6.4,14)],56,1.2),'schwarz')
    for i in range(9):x=-32+i*8;h=math.sqrt(max(44**2-x*x,0));q.add(ext(fillet([(-h,-6),(h,-6),(h*.8,-25),(h*.45,-39),(-h*.45,-39),(-h*.8,-25)],[1,1,8,5,5,8],16,True),x-1.1,x+1.1,.5,k=1).xf(YZX),'schwarz')
    q.add(rev([(R-5.8,14.2),(R-11.5,14.2)],48),'plastik');q.add(vieleck(Point(0,0).buffer(R-11.2,quad_segs=12).difference(unary_union([Point(0,0).buffer(11.5,quad_segs=8)]+[Point(24.6*math.cos(rad(60*i+30)),24.6*math.sin(rad(60*i+30))).buffer(11.5,quad_segs=8) for i in range(6)])),13.4,16.4,.2,1),'plastik');q.add(lathe([(R-11,14.4),(R-6.6,14.4),(R-6.8,16.6),(R-10.8,16.6)],56,.5),'licht_vorn')
    for x,y in [(0,0)]+[(24.6*math.cos(rad(60*i+30)),24.6*math.sin(rad(60*i+30))) for i in range(6)]:linse(q,x,y,11.4,16.6,3.6)
    q.add(rev([(R-6.2,18),(R-12,19.4),(R*.5,21),(0,21.8)],48),'glas')
    for i in range(8):a=rad(45*i+22.5);q+=bolt(3,5.4,1.6,typ='inbus',washer=False).xf(t=((R-3.2)*math.cos(a),(R-3.2)*math.sin(a),18.2))
    for s in(1,-1):q.add(rev([(9,R-8),(9,R+4),(8,R+5),(0,R+5)],20).xf(aim((s,0,0))),'schwarz')
    p+=q.xf(LM_,c);bock(B,p,'rot',R+5.2,976,403);B.an('steer',p+FRO.halter(),o=FRO.LH)
@teil('scheinwerfer','er_lic_squad',E)
def _(B):
    """eckiger LED-Scheinwerfer mit vier Linsen (Bauart Baja Designs Squadron, chargedcycleworks.com, 209 $): achteckige Blende, Rippenrueckseite, Edelstahlschrauben, schwarzer Buegel"""
    p=P();c=V3([0,398,1012.]);q=P();a=39.;O=lambda a,e:fillet([(-a+e,-a),(a-e,-a),(a,-a+e),(a,a-e),(a-e,a),(-a+e,a),(-a,a-e),(-a,-a+e)],3,20,True);q.add(ext(O(a-2,13),-14,8.4,2.,k=2),'schwarz');q.add(vieleck(Polygon(O(a,14)).difference(unary_union([Point(sx*17.4,sy*17.4).buffer(16.2,quad_segs=8) for sx in(-1,1) for sy in(-1,1)])),7.6,23,.8,2),'schwarz')      # Fase .8: mit mehr stossen die vier Loecher aneinander und die Blende geht zu
    for i in range(8):q.add(ext(rrect(66-(12 if i in(0,7) else 0),2.2,.9),-31,-12,.6,k=1).xf(t=(0,-28+i*8,0)),'schwarz')
    for sx in(-1,1):
        for sy in(-1,1):linse(q,sx*17.4,sy*17.4,15.8,20.6,4.6);q+=bolt(4,7,2.2,typ='inbus',washer=False).re(schraube='edelstahl').xf(t=(sx*30.6,sy*30.6 if 0 else 0,23)) if sy>0 else P();q+=bolt(4,7,2.2,typ='inbus',washer=False).re(schraube='edelstahl').xf(t=(0,sx*33.4,22.8)) if sy>0 else P()
    p+=q.xf(LM_,c);bock(B,p,'bruenier',a+1.4,976,399,4.);B.an('steer',p+FRO.halter(),o=FRO.LH)
@teil('scheinwerfer','er_lic_s2',E,bau='er',mit=['scheinwerfer__stock'])
def _(B):
    """zwei kleine LED-Strahler mit je zwei Linsen (Bauart Baja Designs S2, 169 $) hochkant links und rechts neben dem Serienlicht, auf einem Blechwinkel hinter der Lampe"""
    p=P();c=V3([0,371,1000.])
    for s in(1,-1):
        q=P();o=fillet([(-20,-33),(-13,-38),(13,-38),(20,-33),(20,33),(13,38),(-13,38),(-20,33)],3,20,True);q.add(ext(o,-8,6.4,1.8,k=2),'schwarz');q.add(ext(o,5.6,18.6,1.6,[circle(13.6,28,(0,y)) for y in(-16.4,16.4)],k=2),'schwarz')
        for i in range(8):q.add(ext(rrect(34-(8 if i in(0,7) else 0),2.1,.9),-20,-7,.5,k=1).xf(t=(0,-29+i*8.3,0)),'schwarz')
        for y in(-16.4,16.4):linse(q,0,y,13.3,16.8,4.2)
        for x,y in((-15.4,0),(15.4,0),(0,34),(0,-34)):q+=bolt(3,5.6,1.6,typ='inbus',washer=False).re(schraube='edelstahl').xf(t=(x,y,18.4))
        q.add(rev([(6,18),(6,26),(5,27),(0,27)],16).xf(aim((s,0,0))) if 0 else ext(rrect(12,16,3),-16,-6,1.,k=1),'bruenier');p+=q.xf(LM_,c+[s*74,0,0])
    p.add(ext(ccw(fillet([(-80,964),(-88,972),(-88,1010),(-80,1014),(-64,1014),(-60,1004),(-54,985),(-24,981),(24,981),(54,985),(60,1004),(64,1014),(80,1014),(88,1010),(88,972),(80,964)],[4,6,6,4,6,10,10,8,8,10,10,6,4,6,6,4],16,True)),-343.4,-340.4,.7,k=1).xf(V3([[1.,0,0],[0,0,-1],[0,1,0]])),'bruenier') if 0 else p.add(schild(Polygon(fillet([(-86,972),(-86,1016),(-62,1016),(-54,988),(54,988),(62,1016),(86,1016),(86,972),(54,966),(-54,966)],[6,6,8,10,10,8,6,6,12,12],14,True)),lambda x,z,h:np.stack([x,342.+h+0*x,z],1),3.),'bruenier')
    for x in(-30,30):p+=bolt(5,9,3,typ='inbus').xf(aim((0,1,0)),(x,342,976))
    B.an('steer',p,o=FRO.LH)
# ---------------------------------------------------------------- Nummerntafel, LED-Maske (Gabelkoordinaten x, n nach vorn, t hoch)
tafel_n=lambda x,t:60.-.0034*np.asarray(x)**2-.10*np.maximum(np.asarray(t)-650,0)
@teil('verkleidung','er_num_tafel',E,farbe=['#e9e9e4',0.,.42],aus=['maske'])
def _(B):
    """glatte Startnummerntafel statt der Maske (Bauart Motocross, Anstecktafel 20 $): gewoelbt, zwei Luftschlitze, Nummer 27, unten zwei Laschen"""
    O=weich(Polygon(fillet([(-62,690),(62,690),(88,676),(99,640),(93,600),(72,556),(50,530),(22,524),(-22,524),(-50,530),(-72,556),(-93,600),(-99,640),(-88,676)],[10,10,22,40,60,60,22,20,20,22,60,60,40,22],14,True)),6.,5);sl=unary_union([LineString([(s*(20+0*i),541-0*i),(s*44,547)]).buffer(3.2) for s in(1,-1) for i in(0,)]);f=lambda x,t,h:np.stack([x,tafel_n(x,t)+h,t],1);p=P();p.add(schild(O.difference(sl),f,3.),'rot')
    ps,w=RAH.text_polys('27',RAH.FN,92,3.,6)
    for a,l in ps:p.add(schild(Polygon([(w/2-x,616-92*.36+z) for x,z in a],[[(w/2-x,616-92*.36+z) for x,z in o] for o in l]).buffer(0),lambda x,t,h:f(x,t,h+.8),2.4,5.),'plastik')
    p+=maskenschellen();p+=maskenschellen().mir();
    for s in(1,-1):
        for t in(571,611):
            x=s*(87. if t>600 else 74.);p+=bolt(5,11,2.4,typ='inbus').xf(aim((0,1,0)),(x,float(tafel_n(x,t)),t));p.add(ext(rrect(11,13,2),26. if t>600 else 24.,float(tafel_n(x,t))-2.8,.8,k=1).xf(aim((0,1,0),(0,0,1)),(x,0,t)),'gummi')
    B.an('steer',fk(p),o=ST_O)
ST_O=V3([0,340,880.])
def facette(x,t):
    a=np.abs(x);return 96.-.80*np.maximum(a-np.interp(t,[520,640,745],[22,50,47]),0)-.62*np.maximum(646-np.asarray(t),0)*0.42-.30*np.maximum(np.asarray(t)-722,0)
@teil('scheinwerfer','er_lic_maske',E,aus=['maske'],farbe=['#16171a',.05,.5])
def _(B):
    """kantige LED-Maske (Heavy Hitter Rift, chargedcycleworks.com, 56 $, mit Doppellicht): gefaltete Flaechen, Fenster mit zwei Linsen und Tagfahrlicht, ersetzt Maske und Serienlicht"""
    O=Polygon(fillet([(-48,742),(48,742),(72,728),(100,668),(96,616),(70,560),(40,526),(-40,526),(-70,560),(-96,616),(-100,668),(-72,728)],[7,7,9,12,14,14,9,9,14,14,12,9],14,True));W=Polygon(fillet([(-43,654),(43,654),(56,700),(44,730),(-44,730),(-56,700)],[6,6,8,7,7,8],14,True));q_=lambda s:Polygon([(s*22,500),(s*22,520),(s*50,640),(s*47,745),(s*47,800),(s*200,800),(s*200,500)]);T=[q_(1),q_(-1)];mi=box(-300,400,300,900).difference(unary_union(T).buffer(1e-6));T.append(mi);T=[k.intersection(b) for k in T for b in(box(-300,400,300,646),box(-300,646,300,722),box(-300,722,300,900))]
    f=lambda x,t,h:np.stack([x,facette(x,t)+h,t],1);p=P();p.add(schild(O.difference(W),f,3.2,teile=T),'rot');sl=[]
    # Fensterrahmen, Rueckwand, Licht
    p.add(schild(W.buffer(-.4).difference(W.buffer(-3.4)),lambda x,t,h:f(x,t,h-1.2),22.,teile=T),'plastik');p.add(schild(W.buffer(-3.),lambda x,t,h:np.stack([x,0*x+66.+h,t],1),2.4),'plastik')
    g=schild(W.buffer(-3.5),lambda x,t,h:np.stack([x,np.minimum(facette(x,t),93)-3.4+h,t],1),1.6,teile=T);p.add(g,'glas')
    for s in(1,-1):
        for z0,z1 in((663,694),(698,722)):
            a=(s*(46 if z0<670 else 52.5),z0);b=(s*(52 if z0<670 else 44),z1);L=LineString([a,b]).buffer(1.9);p.add(schild(L.intersection(W.buffer(-3.6)),lambda x,t,h:np.stack([x,facette(x,t)-8.+h,t],1),3.),'licht_vorn')
    P2=fk(p);c=fk_p((0,74,690));q=P()
    for s in(1,-1):q.add(lathe([(18.6,-10),(20.4,-10),(20.8,6),(19.6,8),(18.6,7)],30,.6).xf(t=(s*21.4,0,0)),'schwarz');linse(q,s*21.4,0,18.6,6.4,5.6)
    q.add(ext(rrect(82,34,6),-13,-9,1.,k=1),'plastik');P2+=q.xf(LM_,c);k=maskenschellen();k+=maskenschellen().mir();P2+=fk(k)
    r=P()
    for s in(1,-1):
        for t in(571,611):
            x=s*(88. if t>600 else 74.);n=float(facette(x,t));r+=bolt(5,11,2.4,typ='inbus').xf(aim(unit(V3([s*.62,.78,0]))),(x,n,t));r.add(ext(rrect(11,13,2),24.,n-3.2,.8,k=1).xf(aim((0,1,0),(0,0,1)),(x-s*1,0,t)),'gummi')
    P2+=fk(r);B.an('steer',P2,o=FRO.LH)
fk_p=lambda q:FRO.fp(*q)
# ================================================================ Blinker: vorn Schelle um das Gabelrohr zwischen Maskenschelle und oberer Bruecke, hinten Blechwinkel unter dem inneren Kotfluegel
def unterkante(B,x,y,n='kotfluegel__stock__h'):
    t=strahl(dreiecke(B,[n]),(x,y,760.),(0,0,1));return float(t[2])
def rohrschelle(t0,m='gummi'):
    p=P();p.add(lathe([(23.3,t0-6),(26,t0-6),(26.6,t0-5),(26.6,t0+5),(26,t0+6),(23.3,t0+6)],32,.7).xf(t=(80,0,0)),m);p.add(ext(rrect(11,12,2),15,33.5,1.,k=1).xf(aim((1,0,0),(0,0,1)),(80,20.5,t0)),m);p.add(ext(rrect(14,10,2),24.6,34,1.,k=1).xf(aim((0,-1,0),(0,0,1)),(80,0,t0)),m);p+=bolt(4,7,2.4,typ='inbus',washer=False).xf(aim((1,0,0)),(87,-30,t0));return p
def winkel_hinten(B,y,x0,x1,z1):
    """2,5-mm-Blech quer unter dem inneren Kotfluegel, Enden nach unten gebogen, zwei Schrauben von unten; -> P, Hoehe der Laschen"""
    u=lambda x:min(unterkante(B,x,y+k)-k*st for k in(-11.,0.,11.));st=(unterkante(B,20.,y+11)-unterkante(B,20.,y-11))/22;X=[0.,12.,22.,30.,x0-3.];Z_=[u(x)-1.6 for x in X];h=[(x,z) for x,z in zip(X,Z_)]+[(x1,Z_[-1]-9),(x1,z1)];Q=[(-x,z) for x,z in h[::-1]][:-1]+h;p=P();c=fillet([(x,y,q) for x,q in Q],[0,6,8,0,0,0,0,0,0,0,8,6,0],5);p.add(sweep(c,V3([(-1.25,-11),(1.25,-11),(1.25,11),(-1.25,11)]),up=unit(V3([0,1.,st]))),'bruenier')
    for x in(-24,24):p+=bolt(5,9.4,3,typ='inbus').xf(aim(unit(V3([0,st,-1.]))),(x,y,u(24.)-2.9))
    return p
def bl_mini(leuchte='blinker'):
    """lokal: x nach aussen, y in Leuchtrichtung, z hoch; Fuss bei 0"""
    p=P();p.add(tube([(-5,0,0),(16,0,0)],4.2,14),'gummi')
    for i in range(3):p.add(rev([(4.2,i*4-1.3),(5.4,i*4),(4.2,i*4+1.3)],14).xf(aim((1,0,0))),'gummi')
    A=np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,1.,0])],1);o=fillet([(12,-6),(18,-8),(46,-8),(52,-3),(52,3),(46,8),(18,8),(12,6)],[2,4,5,4,4,5,4,2],20,True);p.add(ext(o,-9,5,2.6,k=2).xf(A).flip() if 0 else ext(ccw(o),-9,5,2.6,k=2).xf(np.stack([V3([1.,0,0]),V3([0,0,-1.]),V3([0,1.,0])],1)),'schwarz')
    i=V3(Polygon(o).buffer(-1.7).exterior.coords)[:-1];p.add(ext(ccw(i),4.4,8.6,1.8,k=2,bot=False).xf(np.stack([V3([1.,0,0]),V3([0,0,-1.]),V3([0,1.,0])],1)),leuchte);return p
def bl_strasse():
    """groesserer Blinker mit E-Zeichen: Gummistiel, rundes Gehaeuse, gewoelbtes gelbes Glas mit Riffeln"""
    p=P();p.add(rev([(8,-2),(8,2),(5.4,5),(5,16),(6.4,20)],18).xf(aim((1,0,0))),'gummi');D_=np.stack([V3([1.,0,0]),V3([0,0,-1.]),V3([0,1.,0])],1);o=ccw(fillet([(18,-9),(28,-15.5),(64,-15.5),(72,-9),(72,9),(64,15.5),(28,15.5),(18,9)],[4,9,9,6,6,9,9,4],20,True));p.add(ext(o,-15,3,6.,k=3).xf(D_),'schwarz');i=V3(Polygon(o).buffer(-1.4).exterior.coords)[:-1];p.add(ext(ccw(i),2.4,12.6,5.,k=3,bot=False).xf(D_),'blinker')
    for x in range(6):p.add(ext(rrect(1.4,20,.6),12.3,13.1,.3,k=1,bot=False).xf(D_,(31+x*6.2,0,0)),'blinker')
    return p
def bl_pfeil(rot=False):
    """flacher Lauflicht-Blinker; hinten innen mit roten Brems-LEDs"""
    p=P();p.add(tube([(-5,0,0),(14,0,0)],4.4,14),'gummi');D_=np.stack([V3([1.,0,0]),V3([0,0,-1.]),V3([0,1.,0])],1);o=ccw(fillet([(10,-6),(16,-9),(84,-6),(94,0),(84,6),(16,9),(10,6)],[2,4,4,3,4,4,2],20,True));p.add(ext(o,-6,4.6,1.8,k=2).xf(D_),'schwarz');i=Polygon(o).buffer(-2.2)
    p.add(ext(ccw(V3(i.exterior.coords)[:-1]),4.2,5.2,.3,k=1,bot=False).xf(D_),'plastik')
    for k in range(9):
        x=19+k*7.6;h=10.6-k*.62;p.add(ext(ccw(V3([(x,-h/2),(x+3.4,-h/2),(x+5.6,0),(x+3.4,h/2),(x,h/2),(x+2.2,0)])),4.8,7.,.4,k=1,bot=False).xf(D_),'licht_hinten' if rot and k<3 else 'blinker')
    return p
def blinker_satz(B,vorn,hinten,y,x0,x1):
    for q,s in(('l',-1),('r',1)):
        p=fk(rohrschelle(636))+vorn().xf(np.eye(3),FRO.fp(114,20.5,636));B.an('steer',p if s>0 else p.mir(),'__v'+q,o=(s*112,337,880))
    zz=unterkante(B,30.,y)-26;p=winkel_hinten(B,y,x0,x1,zz-9)
    for q,s in(('l',-1),('r',1)):
        h=hinten().xf(np.diag([1.,-1,-1]) if 1 else 0).xf(rotm((0,0,1),0.)).xf(t=(x1+1.4,y,zz));h.add(rev([(4.2,x1-7),(7,x1-7),(7,x1-1.2),(4.2,x1-1.2)],6).xf(aim((1,0,0)),(0,y,zz)),'schraube')
        if s>0:h+=p
        B.an('frame',h if s>0 else h.mir(),'__h'+q,o=(s*60,y,zz))
@teil('blinker','er_bli_mini',E,bau='er')
def _(B):
    """Mini-LED-Blinker (Art der CNC-Kleinblinker, 50 $ der Satz): 40 mm breit, an der Gabel mit Rohrschellen"""
    blinker_satz(B,bl_mini,bl_mini,-742,40,88)      # Glas ausserhalb des grossen Schilds (180 breit), sonst sieht man es von hinten nicht
@teil('blinker','er_bli_paket',E)
def _(B):
    """Strassenpaket (street legal kit, L1E, 99 bis 149 $): groessere Blinker mit gewoelbtem gelbem Glas auf Gummistielen"""
    blinker_satz(B,bl_strasse,bl_strasse,-742,40,74)
@teil('blinker','er_bli_kit',E)
def _(B):
    """Lauflicht-Blinker, hinten mit eingebautem Bremslicht (Turn Signal Kit, 202 $): flache Pfeile, neun Felder, hinten innen drei rote"""
    blinker_satz(B,bl_pfeil,lambda:bl_pfeil(True),-742,40,52)
# ================================================================ Kennzeichenhalter: Blech an zwei Schrauben unter dem inneren Kotfluegel
def leuchtenwinkel(p,M,o,zl,oben,b):
    """kleine Kennzeichenleuchte auf einem Winkel: Lasche hinter der Grundplatte, geht ueber die Oberkante des Schildes nach hinten"""
    kennleuchte(p,M,o+M@V3([0,-11.,zl]),b);z1=zl-2.;R=np.stack([M[:,0],M[:,1],M[:,2]],1)
    p.add(ext(rrect(22,12,1.5),-2.2,0,.5,k=1).xf(R,o+M@V3([0,-2.6,z1])),'schwarz');h=z1-oben+11.;p.add(ext(rrect(22,h,1.5),0,2.2,.5,k=1).xf(np.stack([M[:,0],M[:,2],-M[:,1]],1),o+M@V3([0,3.4,z1-h/2])),'schwarz')
def ken_halter(B,ort,neig,breit,hoch,w,m='bruenier',wangen=True,schlitz=True,marke=26.):
    M=schild_marken(B,ort,neig,tiefer=marke);o=V3(ort,float);p=schildtraeger(breit,hoch,m='schwarz',schlitze=schlitz).xf(M,o+M@V3([0,3.5,0]));uk=lambda y:min(unterkante(B,x,y) for x in(0.,w*.6,w));z=[uk(y)-1.7 for y in(-768.,-800.)];t=o+M@V3([0,5.2,hoch/2-8]);e=o+M@V3([0,5.2,-hoch*.10])
    c=fillet([(0,-746,uk(-746.)-1.7),(0,-801,z[1]),(0,-814,864),tuple(t),tuple(e)],[0,7,12,6,0],6);p.add(sweep(c,V3([(-1.4,-w),(1.4,-w),(1.4,w),(-1.4,w)]),up=V3([1.,0,0])),m)
    for x in(-w+9,w-9):p+=bolt(6,12,3,typ='inbus').xf(aim(-V3([0,-(z[1]-z[0]),46.])/50),(x,-768,z[0]-1.4));p+=bolt(5,9,2.4,typ='inbus').xf(aim(M[:,1]),e+M@V3([x,1.4,10]))
    if wangen:
        a=c[len(c)//5];q=[(y,zz) for _,y,zz in c];L=LineString(q);U=V3(q);i=[k for k in range(len(U)) if U[k][1]>e[2]+30 and U[k][0]<-774];s=U[i];n=np.gradient(s,axis=0);n/=np.linalg.norm(n,axis=1,keepdims=True);n=np.c_[-n[:,1],n[:,0]];g=Polygon(np.r_[s,(s+n*np.interp(np.linspace(0,1,len(s)),[0,.2,.55,.85,1],[1,13,17,12,1])[:,None]*(1 if (n[len(n)//2]@V3([1.,-.6]))>0 else -1))[::-1]]).buffer(.2)
        g=max(g.geoms,key=lambda k:k.area) if hasattr(g,'geoms') else g
        for x in(-w,w-2.4):p.add(RAH.yz(vieleck(g.buffer(-1.5).buffer(1.5),0,2.4,.5),x),m)
    return p,M,o,t
@teil('kennzeichen','er_ken_kurz',E)
def _(B):
    """kurzer Blechhalter (Art der Tail-Tidy-Bleche, 49 $): gekantetes Blech mit Seitenwangen, Schild steil direkt unter dem Ruecklicht, kleine LED"""
    p,M,o,t=ken_halter(B,(0,-872,792),30,104,120,27.);leuchtenwinkel(p,M,o,71,60,44);B.an('frame',p)
@teil('kennzeichen','er_ken_schnell',E,bau='er',farbe=['#c01818',.8,.28])
def _(B):
    """Schnellwechsler: schmaler Blecharm, Grundplatte mit Schiene, zwei rote Raendelschrauben mit Haltescheibe, das Schild geht mit einem Griff ab"""
    p,M,o,t=ken_halter(B,(0,-880,778),26,112,134,17.,wangen=False,schlitz=False)
    for s in(1,-1):
        c=o+M@V3([s*42,0,-50]) if 0 else o+M@V3([s*47,3.5,48]);d=M[:,1];n=36;r=[8.4+(.55 if i%2 else 0) for i in range(n)];k=ext(V3([(r[i]*math.cos(2*math.pi*i/n),r[i]*math.sin(2*math.pi*i/n)) for i in range(n)]),0,10,1.2,k=1);p.add(rev([(0,2),(9.6,2),(9.6,3.6),(0,3.6)],22).xf(aim(d),c),'stahl');p.add(k.xf(aim(d),c+d*3.6),'rot');p.add(rev([(2.4,13),(2.4,17),(0,17.4)],10).xf(aim(d),c),'stahl')
        p.add(ext(rrect(9,96,2.6),2.6,6.4,1.,k=1).xf(np.stack([-M[:,0],M[:,2],M[:,1]],1),o+M@V3([s*27,0,-12])),'gefraest')
    leuchtenwinkel(p,M,o,76,67,56);B.an('frame',p)
# ================================================================ Traeger hinter der Sitzbank
def oben_marke(B,o):B._kette('frame');B.N.append(Node(B.pre+'__oben','frame',V3(o,float)))                                                              # hierhin setzt bike_anbau.gd die Antenne
def heck_traeger(B):
    """Hecktraeger (Rear Rack, E-Moto-Laeden um 115 $): zwei gelaserte Seitenbleche am Heckrahmen, Platte mit Langloechern ueber dem Kotfluegel, Zurrbuegel"""
    p=P();z=950.;S=Polygon(fillet([(-452,803),(-452,824),(-540,848),(-598,872),(-655,930),(-672,z-4),(-846,z-4),(-846,z-22),(-790,z-30),(-690,908),(-628,858),(-590,832),(-540,818),(-478,796)],[8,8,30,30,20,8,2,8,20,40,30,20,20,8],20,True)).buffer(0);H=unary_union([Polygon(fillet([(-486,812),(-540,828),(-540,838),(-486,822)],3.5,20,True)),Polygon(fillet([(-618,868),(-664,914),(-682,926),(-690,922),(-672,906),(-630,866)],4,20,True)),Polygon(fillet([(-700,z-14),(-776,z-14),(-776,z-20),(-712,z-28)],3,20,True))])
    for s in(1,-1):
        p.add(RAH.yz(vieleck(S.difference(H),0,4.,.7),s*76.4 if s>0 else -80.4),'bruenier')
        for y,zz in((-466,811),(-566,838)):x=float(np.interp(y,V3(RAH.H_X)[:,0],V3(RAH.H_X)[:,1]));p.add(rev([(4.2,x-1),(8,x-1),(8,76.4),(4.2,76.4)],20).xf(aim((s,0,0)),(0,y,zz)),'gefraest');k=RAH.inbus(8,y,zz,80.2,15,5);p+=k if s>0 else k.mir()
    O=Polygon(fillet([(-92,-664),(-100,-690),(-100,-836),(-84,-862),(84,-862),(100,-836),(100,-690),(92,-664)],[10,20,20,14,14,20,20,10],20,True));L=unary_union([LineString([(x,-696),(x,-832)]).buffer(6.4) for x in(-54,-27,27,54)]+[LineString([(0,-712),(0,-816)]).buffer(6.4)]+[LineString([(s*86,-706-i*62),(s*86,-740-i*62)]).buffer(4.4) for s in(1,-1) for i in(0,1)])
    p.add(vieleck(O.difference(L),z-4,z,.9,2),'bruenier')
    for s in(1,-1):
        for y in(-690,-760,-832):p.add(ext(rrect(17,18,2),z-16,z-4,.8,k=1).xf(t=(s*70.4,y,0)),'gefraest');p+=bolt(6,11,3.2,typ='inbus').xf(t=(s*70 if 0 else s*70,y,z))
        p.add(tube(fillet([(s*74,-700,z-2),(s*74,-700,z+15),(s*74,-812,z+15),(s*74,-812,z-2)],[0,9,9,0],5),4.2,12) if 0 else tube([(s*90,-700,z-9),(s*90,-820,z-9)],.01,3),'bruenier') if 0 else None
    p.add(tube(fillet([(-62,-672,z-1),(-62,-672,z+30),(62,-672,z+30),(62,-672,z-1)],[0,14,14,0],6),5.,14),'bruenier')
    for x in(-62,62):p.add(lathe([(5,0),(8,0),(8,2),(6,4),(5,4)],18,.4).xf(t=(x,-672,z)),'bruenier')
    return p
@teil('gepaeck','er_gep_heck',E)
def _(B):
    B.an('frame',heck_traeger(B));oben_marke(B,(-60,-650,952))
# ================================================================ Sitzbaenke
def rippe_an(p,Q,yy,c,r,mat,j0=3):
    """aufgenaehte Wulst quer ueber die Bank bei y=c, laeuft ueber die Schulter auf die Flanke"""
    h=np.stack([np.interp(c,yy,Q[:,j,m]) for j in range(j0,Q.shape[1]) for m in(0,1,2)]).reshape(-1,3);v=np.concatenate([h,h[::-1][1:]*[-1,1,1]]);l=np.linalg.norm(np.diff(v,axis=0),axis=1).sum();q=resample(v,int(l/6)|1);n=len(q);k=np.clip(np.minimum(np.arange(n),n-1-np.arange(n))/4.,.25,1);p.add(tube(q,k*r,9),mat)
def bank_schnitte(o,u,w,yy,rippen=False):return HEC._bankschnitte(yy,HEC.kurve(o),HEC.kurve(u),HEC.kurve(w),rippen)
@teil('sitzbank','er_sit_rippen',E,bau='er',farbe=['#1f63d6',0.,.62])
def _(B):
    """Sitzbezug mit farbigen Rippen (Ribbed Seat Cover, chargedcycleworks.com, 69 bis 99 $): rauer Griffstoff oben, neun blaue Wulste, blaue Paspel, glatte Flanken"""
    yy=np.unique(np.round(np.concatenate([np.arange(150,-606,-10.),np.linspace(-612,-660,9)]),2));Q=bank_schnitte(HEC.SO,HEC.SU,HEC.SW,yy);G=HEC._bankkoerper(Q);p=P();c=G.V[G.T].mean(1);ob=(c[:,2]>HEC.kurve(HEC.SO)(c[:,1])-13)&(np.abs(c[:,0])<HEC.kurve(HEC.SW)(c[:,1])*1.);p.add(Geo(G.V,G.T[ob]),'gummi');p.add(Geo(G.V,G.T[~ob]),'sitz')
    for k in range(9):rippe_an(p,Q+[0,0,.4],yy,40-62.*k,3.7,'rot',5)
    for s in(1,-1):p.add(tube(resample((Q[2:-2:2,9]+[0,0,.2])*[s,1,1],70),1.7,6,caps=None),'rot')
    p+=HEC.bankschale(yy[::4],HEC.kurve(HEC.SU),HEC.kurve(HEC.SW));B.an('frame',p)
def sitzhoehe(B,id_,fahrer,sozius):
    """Hoehere Bank: Fahrer und Mitfahrer sitzen mit (bike_visual.marker sucht ik_seat__<bank>)"""
    for n,h in(('ik_seat',fahrer),('ik_pass_seat',sozius)):m=B.M[n];B.N.append(Node(n+'__'+id_,m.parent,m.o+V3([0,0,float(h)]),m.R))
@teil('sitzbank','er_sit_dick',E)
def _(B):
    """hohe weiche Bank (Tall Seat, um 74 $ als Schaumkeil mit Bezug): 30 mm mehr Schaum, vorn schmal, Stufe hinten, Kontrastnaht, hinten bleibt der Kotfluegel frei"""
    o=[(150,900),(144,902),(78,902),(20,896),(-65,888),(-162,884),(-259,886),(-330,894),(-390,908),(-430,926),(-470,938),(-520,942),(-560,938),(-590,926),(-604,912)];u=[q for q in HEC.SU if q[0]>-500]+[(-560,861),(-596,872),(-604,880)];w=[q for q in HEC.SW if q[0]>-500]+[(-560,68),(-590,60),(-604,48)]
    yy=np.unique(np.round(np.concatenate([np.arange(150,-560,-11.),np.linspace(-565,-604,9)]),2));Q=bank_schnitte(o,u,w,yy);p=P();G=HEC._bankkoerper(Q);c=G.V[G.T].mean(1);ob=c[:,2]>HEC.kurve(o)(c[:,1])-10;p.add(Geo(G.V,G.T[ob]),'gummi');p.add(Geo(G.V,G.T[~ob]),'sitz')
    for j in(8,9):
        for s in(1,-1):
            q=resample((Q[1:-1,j]+[0,0,.35])*[s,1,1],150);p.add(tube(q,np.where(np.arange(150)%2,1.,.45),5,caps=None),'dekorw')
    for c in(-60,-330):rippe_an(p,Q+[0,0,-.6],yy,c,1.6,'sitz',5)
    p+=HEC.bankschale(yy[::4],HEC.kurve(u),HEC.kurve(w));B.an('frame',p);sitzhoehe(B,'er_sit_dick',31,50)
# ================================================================ weitere echte Teile (Block D)
@teil('gabel','er_gab_krone',E,farbe=['#6a2fb0',.82,.28],aus=['bruecken'],mit=['gabel__stock__o','gabel__stock__u'])
def _(B):
    """gefraeste Gabelbruecken in Lila (Warp 9 Triple Clamp, warp9racing.com, 439 $) an der Seriengabel: Taschen, Durchbrueche, silberne Schrauben"""
    K=krone([(14,22),(34,9),(56,12),(80,21),(85,-19),(62,-23),(44,-36),(24,-59),(8,-65)],675,700.6,671,701,-35,fenster=[[(37,2),(53,6),(51,-14),(36,-25)]],tasche=5.);K+=krone([(20,28),(42,17),(80,24),(85,-22),(60,-27),(40,-39),(26,-61),(8,-65)],499,526,489,535,-36,fenster=[[(36,7),(52,9),(52,-15),(36,-27)]],tasche=5.,oben=False);K+=lenkschaft('rot','edelstahl');B.an('steer',fk(K),o=ST_O)
@teil('tacho','er_tac_farb',E)
def _(B):
    """Farbdisplay 3,5 Zoll mit gefraesten Lenkerschellen (EBMX BC351, chargedcycleworks.com, 189,99 $): kantiges flaches Gehaeuse, unten angeschraegt, zwei geteilte Schellen mit Raendelschraube"""
    D,C=FRO.DM,FRO.SPC;p=P();O=fillet([(-47,38),(47,38),(52,33),(52,-24),(41,-37),(-41,-37),(-52,-24),(-52,33)],[5,5,5,7,7,7,7,5],20,True);p.add(ext(ccw(O),-15,-1,3.4,k=3).xf(D,C),'plastik');gl=rrect(88,56,3,c=(0,5));p.add(ext(ccw(V3(Polygon(O).buffer(-2.6).exterior.coords)[:-1]),-1.2,.5,.6,[gl],k=1).xf(D,C),'schwarz')
    g=cap(ccw(rrect(88.4,56.4,3)),.1);g.UV=g.V[g.T][:,:,:2]/[88.4,-56.4]+.5;p.add(g.xf(D,C+D@V3([0,5,0])),'tacho');p.add(ext(rrect(18,3,1.4),.4,.9,.2,k=1,bot=False).xf(D,C+D@V3([0,-29.5,0])),'gabelalu')
    p.add(rev([(6,0),(6,13),(4.2,15),(3,21)],14).xf(aim(-D[:,1]),C+D@V3([26,-35,-9])),'gummi')
    for x in(-44,44):
        a=lathe([(17.55,-7),(22.6,-7),(23.4,-6),(23.4,6),(22.6,7),(17.55,7)],36,.8).xf(FRO.AX,FRO.BC+[x,0,0]);p.add(a,'bruenier');b=FRO.BC[1:];h=(C+D@V3([0,8 if 0 else 0,-14]))[1:];d=unit(h-b);n=V3([-d[1],d[0],0])[:2];q=[b+d*19+n*11,h+n*18,h-n*18,b+d*19-n*11];p.add(ext(ccw(fillet(V3(q),3,24,True)),x-5,x+5,1.2,k=1).xf(YZX),'bruenier')
        for s in(1,-1):
            e=b+n*s*24.;p.add(ext(rrect(9,13,2),-5.4,5.4,1.,k=1).xf(aim((0,*(n*s)),(0,*d)),(x,*e)) if 0 else ext(rrect(12,11,2),-6,6,1.,k=1).xf(aim((0,*d),(1,0,0)),(x,*e)),'bruenier')
            if s>0:p+=bolt(5,8.6,3,typ='inbus',washer=False).xf(aim((0,*d)),(x,*(e+d*6)))
            else:p+=raendel(5.4,6,9,'gabelalu',0,.8).xf(aim((0,*(-d))),(x,*(e-d*6)))
    B.an('steer',p,o=C,R=FRO.FR)
@teil('spiegel','er_spi_enden',E,farbe=['#17181a',.7,.35],folgt='griff')
def _(B):
    """runde Lenkerendenspiegel (Beachman, beachmanbikes.com, 100 $ das Paar): gefraeste Klemme aussen am Lenkerende, kurzer Gelenkarm, flacher runder Kopf"""
    from teile_zub_allg import spiegel_enden
    spiegel_enden(B,40.,'rot')
@teil('ruecklicht','er_rue_ring',E)
def _(B):
    """LED-Ringruecklicht (Project 9 Cyber Tail Light, chargedcycleworks.com, 59 $): laenglicher Leuchtring um einen dunklen Kern, dazu die kurze Bremsleiste, zwei Gummifuesse am Kotfluegel"""
    p=P();M=np.stack([V3([1.,0,0]),unit(V3([0,.24,1.])),V3([0,0,0.])],1);M[:,2]=np.cross(M[:,0],M[:,1])*(1 if np.cross(M[:,0],M[:,1])[1]<0 else -1);M[:,0]=np.cross(M[:,1],M[:,2]);c=V3([0,-842,879.6]);L=lambda b,h:rrect(b,h,h/2-.05,8)
    p.add(ext(L(112,32),-11,5,2.6,k=2).xf(M,c),'schwarz');p.add(ext(L(108,28),4.6,9.4,2.,[L(89,10)],k=2,bot=False).xf(M,c),'licht_hinten');p.add(ext(L(88,9),4.6,6.,.6,k=1,bot=False).xf(M,c),'plastik');p.add(ext(L(66,3.6),5.8,7.2,.5,k=1,bot=False).xf(M,c),'licht_hinten')
    heckpads(p,892.);heckleuchte_kabel(p,34,884)
    B.an('frame',p,o=HEC.TL)
@teil('staender','er_sta_alu',E,farbe=['#c01818',.8,.28])
def _(B):
    """Seitenstaender aus Alu (Titanium Surron, 49,99 $): rotes gefraestes Doppel-T-Profil mit Gelenkgabel, Federnase, schwarzem Fuss mit Lochreihe zum Verstellen"""
    a=RAH.ST_D;e=V3([-190,-172,30.]);d=unit(e-a);L=float(np.linalg.norm(e-a));n=unit(np.cross(d,[0,1.,0]));q=np.cross(n,d);M=np.stack([q,d,n],1);M=M if np.linalg.det(M)>0 else np.stack([-q,d,n],1);p=P();s=1 if M[1,0]>0 else -1
    O=weich(Polygon(fillet([(-15,-14),(15,-14),(17,18),(12,52),(14,96),(11,L-66),(10,L-34),(-10,L-34),(-11,L-66),(-13,96),(-12,52),(-17,18)],[13,13,14,20,30,10,2,2,10,30,20,14],16,True)),1.,3).union(Polygon(fillet([(s*8,58),(s*24,66),(s*27,78),(s*22,88),(s*8,94)],[4,7,6,7,4],14,True)));H=[Polygon(fillet([(-6.4,24),(6.4,24),(5,62),(-5,62)],5,14,True)),Point(s*19,77).buffer(3.4)]
    p.add(vieleck(O.difference(unary_union(H+[Point(0,0).buffer(5.1)])),-9,9,1.8,2).xf(M,a),'rot')
    for v in(1,-1):
        T=Polygon(fillet([(-7.4,72),(7.4,72),(6.6,L-44),(-6.6,L-44)],4,14,True));p.add(vieleck(T,8.7,9.3,.2) if 0 else ext(co(T.buffer(-.1).exterior),0,.5,.2,k=1,bot=False).xf(np.diag([1.,1,1.]) if v>0 else np.diag([-1.,1,-1]),(0,0,v*8.8)).xf(M,a),'schwarz')
    f=Polygon(fillet([(-8.4,L-104),(8.4,L-104),(9.4,L-26),(-9.4,L-26)],2,14,True));p.add(ext(ccw(rrect(24,60,3,c=(0,L-22))),-11,11,2.6,k=2).xf(M,a),'schwarz')
    for i in range(4):
        w=M@V3([s*12.,0,0]);p.add(rev([(0,0),(3.2,0),(3.2,1.),(0,1.)],10).xf(aim(unit(w)),a+d*(L-46+i*12)+unit(w)*(11.6)),'gabelalu' if i==1 else 'bruenier')
    p.add(ext(superell(24,17,2.6,20),0,8,2.4,k=1).xf(aim((0,0,1),(0,1,0)),e+[-4,0,-8]),'schwarz')
    for v in(1,-1):p.add(rev([(4.8,8.9),(9,8.9),(9,11.4),(8,12.2),(4.8,12.2)],20).xf(aim(M[:,2]*v),a),'schraube')
    p.add(rev([(4.9,-12),(4.9,12)],14).xf(aim(M[:,2]),a),'stahl');g=a+M@V3([s*19,77,0]);p.add(rev([(3.3,-11),(3.3,11)],12).xf(aim(M[:,2]),g),'schraube');B.an('kickstand',p,o=RAH.ST_D)
@teil('deko','er_dek_schloss',E,farbe=['#1c46d2',.85,.26])
def _(B):
    """gefraeste Aluplatte um Schloss und USB-Buchse vor der Sitzbank (Aluminum Key Cover/USB Plate, revrides.com, 41,99 $): zwei runde Ausschnitte, zwei Schrauben, breite Fasen"""
    a,b=V3([0,193,884.]),V3([0,234,866.]);na,nb=unit(V3([0,.44,.9])),unit(V3([0,.56,.83]));y=unit(b-a);n=unit(np.cross(V3([1.,0,0]),y));n=n if n[2]>0 else -n;M=np.stack([np.cross(y,n),y,n],1);L=float(np.linalg.norm(b-a))
    O=unary_union([Point(0,0).buffer(36,quad_segs=16),Point(0,L+1).buffer(24,quad_segs=16),Polygon([(-35,4),(35,4),(23,L+6),(-23,L+6)])]).buffer(6).buffer(-6);h=[Point(0,-1).buffer(26.2,quad_segs=16),Point(0,L).buffer(14.6,quad_segs=12)]
    p=P();p.add(vieleck(O.difference(unary_union(h)),-3,5.4,2.4,2).xf(M,a),'rot')
    for r,c,z in((26.2,(0,-1),5.5),(14.6,(0,L),5.5)):p.add(lathe([(r+.2,z-1.6),(r+3.,z-.2),(r+2.4,z+.3),(r+.2,z-.9)],48,.3).xf(M,a+M@V3([c[0],c[1],0])),'gefraest')
    for s in(1,-1):c=M@V3([s*24.6,L*.62,0]);p.add(rev([(0,5.3),(5.6,5.3),(5.6,5.7),(0,5.7)],20).xf(M,a+c),'schwarz');p+=bolt(5,8.4,2.6,typ='inbus',washer=False).xf(M,a+c+n*5.6)
    B.an('frame',p,o=a)
@teil('sitzbank','er_sit_gripper',E,farbe=['#7a2cc4',0.,.6])
def _(B):
    """Rennsitzbank Gripper (Guts Racing, revrides.com, 139,89 $): hoher schmaler Keil, rauer Bezug, drei breite farbige Querstreifen mit Wulst"""
    o=[(150,899),(144,901),(78,896),(20,886),(-65,877),(-162,874),(-259,877),(-356,888),(-440,906),(-520,928),(-580,936),(-622,930),(-648,916),(-656,908)];w=[(q[0],q[1]-(6 if -450<q[0]<100 else 0)) for q in HEC.SW]
    yy=np.unique(np.round(np.concatenate([np.arange(150,-606,-9.),np.linspace(-612,-656,9)]+[[c+k for k in(-15.5,-14.5,14.5,15.5)] for c in(-90,-150,-210)]),2));Q=bank_schnitte(o,HEC.SU,w,yy);G=HEC._bankkoerper(Q);c=G.V[G.T].mean(1);ob=(c[:,2]>HEC.kurve(HEC.SU)(c[:,1])+8);st=ob&(np.min([np.abs(c[:,1]-k) for k in(-90,-150,-210)],axis=0)<15.2)&(c[:,2]>HEC.kurve(o)(c[:,1])-34);p=P();p.add(Geo(G.V,G.T[st]),'rot');p.add(Geo(G.V,G.T[ob&~st]),'gummi');p.add(Geo(G.V,G.T[~ob]),'sitz')
    for k in(-90,-150,-210):
        for v in(-12,0,12):rippe_an(p,Q+[0,0,.2],yy,k+v,2.6,'rot',5)
    for j in(3,9):
        for s in(1,-1):q=resample((Q[2:-2,j]+[0,0,.3])*[s,1,1]+[s*.3,0,0],170);p.add(tube(q,np.where(np.arange(170)%2,.9,.4),5,caps=None),'plastik')
    p+=HEC.bankschale(yy[::5],HEC.kurve(HEC.SU),HEC.kurve(w));B.an('frame',p);sitzhoehe(B,'er_sit_gripper',24,30)
# ================================================================ gemeinsame Teile, fuer den E Ride eigens gebaut (die alten steckten in Schwinge, Kotfluegel oder Lenker)
@teil('griffe','gri_sport',E,bau='er',farbe=['#1c56c8',.8,.3])
def _(B):
    """Sportgriffe mit Waffelmuster, gefraeste Endkappe"""
    from teile_zub_allg import griffe
    griffe(B,'waffel','rille')
@teil('griffe','gri_chrom',E,bau='er')
def _(B):
    """polierte Huelsen mit drei Gummiringen und Kugelkappe"""
    from teile_zub_allg import griff_achse
    for s in'lr':
        a,d,L=griff_achse(B,s);M=aim(d,(0,0,1));z=[(11.4,-.4),(21.6,-.4),(22.6,.6),(22.6,3.6),(21.4,4.8),(16.8,6.4)]
        for i in range(3):c=L*(.24+.26*i);z+=[(16.4,c-6.4),(16.4,c-4.6),(14.9,c-4.2),(14.9,c+4.2),(16.4,c+4.6),(16.4,c+6.4)]
        z+=[(16.6,L-9),(17.6,L-6),(17.8,L-1),(16.6,L+3),(12.6,L+6.4),(6,L+7.8),(0,L+8)];p=P((rev(z,48),'chrom',None))
        for i in range(3):c=L*(.24+.26*i);p.add(rev([(14.8,c-4.2),(16.6,c-3.8)]+[(16.6+(.7 if j%2 else 0),c-3.4+j*.85) for j in range(9)]+[(16.6,c+3.8),(14.8,c+4.2)],40),'gummi')
        B.an('steer',p.xf(M,a),'__'+s,ang=40)
ER_RENN=V3([0,-64,46.])
@teil('fussrasten','fus_renn',E,bau='er',farbe=['#141416',.6,.4])
def _(B):
    """zurueckverlegte Rasten: gefraeste Platte mit Taschen vom Serienbolzen nach hinten oben, geraendelter Aluzapfen mit Endkappe, Fersenschutz"""
    from teile_zub_allg import gummi_rohr
    p=P();o=V3([122,-170,305.]);M=np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([-1.,0,0])],1);M=M if np.linalg.det(M)>0 else np.stack([V3([0,-1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)
    O=weich(Polygon([(-18,-16),(12,-17),(44,14),(82,30),(84,64),(58,72),(26,46),(-14,20)]),10.,6).difference(weich(Polygon([(14,-2),(24,2),(46,22),(48,38),(34,38),(14,14)]),3.4,5));p.add(vieleck(O,-4,4,1.2,2).xf(M,o+V3([20,0,0])),'rot')
    p.add(rev([(5.2,-6),(10,-6),(10.8,-5),(10.8,15.2),(10,16),(5.2,16)],26).xf(aim((1,0,0)),o),'gefraest');p.add(rev([(5,-12),(5,24)],14).xf(aim((1,0,0)),o),'stahl');p+=bolt(10,typ='inbus').xf(aim((1,0,0)),o+[24.2,0,0])
    z=o+V3([24,ER_RENN[1],ER_RENN[2]]);R=aim((1,0,0),(0,0,1));p.add(rev([(0,-.2),(15,-.2),(15.6,1),(15.6,7),(13,9.5),(0,9.5)],30).xf(R,z),'rot');p+=gummi_rohr(62.,lambda a,q:9.8+.9*np.clip(np.sin(a*10+q*.8)*1.6,-1,1)*np.clip(np.sin(a*10-q*.8)*1.6,-1,1),None,56,2.,m='gefraest').xf(R,z+[9,0,0]);p.add(rev([(0,0),(13.4,0),(14,1),(14,5),(11.5,8),(0,9)],30).xf(R,z+[71,0,0]),'rot')
    for q,s in(('l',-1),('r',1)):
        B.an('frame',p if s>0 else p.mir(),'__'+q,o=(s*122,-170,305));m=B.M['ik_foot_'+q];B.N.append(Node('ik_foot_%s__fus_renn'%q,m.parent,m.o+ER_RENN,m.R))
def heckpads(p,z0,xs=(-26,26),y=-834.):
    for x in xs:p.add(rev([(0,z0-1),(6.4,z0-1),(6.4,z0+1.4),(4.6,z0+2.4),(4.6,897.4)],16).xf(t=(x,y,0)),'gummi')
def heckleuchte_kabel(p,x,z):p.add(tube(spline([V3([x,-828,z-4]),V3([x,-818,z+2]),V3([x-3,-800,886]),V3([x-8,-770,882])],12),2.4,8),'kabel')
RUE_M=np.stack([V3([-1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1);RUE_M=RUE_M if np.linalg.det(RUE_M)>0 else np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1)
@teil('ruecklicht','rue_eckig',E,bau='er')
def _(B):
    """Kastenleuchte wie in den 80ern, flach fuer das schmale Heck: schwarzer Topf, Chromrahmen, rote Haube mit Rillen und Rueckstrahlerfeld"""
    p=P();c=V3([0,-826,879.]);p.add(ext(rrect(104,30,5),-2,22,2.,k=2).xf(RUE_M,c),'plastik');p.add(ext(rrect(107,33,6),20,25,1.4,[rrect(97,23,3)],k=2).xf(RUE_M,c),'chrom');p.add(ext(rrect(98,24,3.4),21,33,3.4,k=3,bot=False).xf(RUE_M,c),'licht_hinten')
    for y in(-8,8):p.add(ext(rrect(88,2.4,1.1),32.4,34.2,.8,k=1,bot=False).xf(RUE_M,c+[0,0,y]),'licht_hinten')
    for x in range(-5,6):p.add(ext(rrect(7,9.4,.8),32.6,34.4,1.2,k=1,bot=False).xf(RUE_M,c+[x*7.8,0,0]),'licht_hinten')
    for x in(-45,45):p.add(rev([(0,34.4),(2.6,34.4),(3.,33.9),(3.,32)],14).xf(RUE_M,c+[x,0,0]),'schraube')
    heckpads(p,894);heckleuchte_kabel(p,34,888);B.an('frame',p,o=HEC.TL)
@teil('ruecklicht','rue_led',E,bau='er')
def _(B):
    """schmaler Balken 116 x 17, zwoelf rote Zellen, schwarzes Gehaeuse unter dem Kotfluegel"""
    p=P();c=V3([0,-830,885.]);p.add(ext(rrect(116,17,7),-3,10,2.4,k=2).xf(RUE_M,c),'plastik');p.add(ext(rrect(111,12.4,5),9.4,10.6,.3,k=1,bot=False).xf(RUE_M,c),'schwarz')
    for i in range(12):x=(i-5.5)*8.8;h=10.4 if 0<i<11 else 8.6;p.add(ext(rrect(7.9,h,2),10.2,13.6,1.1,k=2,bot=False).xf(RUE_M,c+[x,0,0]),'licht_hinten')
    heckpads(p,893);heckleuchte_kabel(p,34,888);B.an('frame',p,o=HEC.TL)
def bl_lauf():
    p=P();p.add(tube([(-5,0,0),(12,0,0)],4.6,14),'gummi');p.add(rev([(4.4,4),(7.6,5),(8.2,7),(6.2,12),(4.6,20)],18).xf(aim((1,0,0))),'gummi');D_=np.stack([V3([1.,0,0]),V3([0,0,-1.]),V3([0,1.,0])],1);o=ccw(fillet([(14,-7),(90,-5.4),(102,0),(90,5.4),(14,7)],[4,6,3,6,4],20,True));p.add(ext(o,-7.4,7,2.2,k=2).xf(D_),'schwarz')
    for i in range(8):
        a,b=20+i*9.4,28.4+i*9.4;h=lambda x:np.interp(x,[16,90,100],[4.8,3.6,1.2]);p.add(ext(ccw(fillet([(a,-h(a)),(b,-h(b)),(b,h(b)),(a,h(a))],1.,24,True)),6.6,9.2,.9,k=1,bot=False).xf(D_),'lauf',(i+.5)/8)
    return p
@teil('blinker','bli_lauf',E,bau='er')
def _(B):
    """flacher Stab 88 x 14, acht Felder leuchten von innen nach aussen; vorn Rohrschellen, hinten Blechwinkel"""
    blinker_satz(B,bl_lauf,bl_lauf,-742,40,76)
@teil('kennzeichen','ken_kurz',E,bau='er')
def _(B):
    """einfacher kurzer Blechstreifen mit schmaler Grundplatte, steil unter dem Ruecklicht"""
    p,M,o,t=ken_halter(B,(0,-866,790),22,106,126,15.,m='schwarz',wangen=False,marke=26.);B.an('frame',p)
@teil('kennzeichen','ken_heck',E,bau='er',farbe=['#1b1c1f',.6,.4])
def _(B):
    """zwei gefraeste Arme mit Bohrungen vom inneren Kotfluegel schraeg nach hinten, Schild flach unter dem Heck, eigene kleine Leuchte"""
    o=V3([0,-884,800.]);M=schild_marken(B,o,44,tiefer=26.);w=lambda x,y,z:o+M@V3([x,y,z]);p=schildtraeger(108,126,m='schwarz').xf(M,w(0,3.5,0));y0=-770.;zz=min(unterkante(B,x,y0+k)-k*.18 for x in(20.,33.) for k in(-12,12))-1.6
    c=V3([(0,y0+16,zz-2.9),(0,y0-16,zz+2.9)]);p.add(sweep(c,V3([(-1.5,-34),(1.5,-34),(1.5,34),(-1.5,34)]),up=V3([1.,0,0])),'schwarz')
    for g in(1,-1):
        p+=bolt(6,11,3,typ='inbus').xf(aim((0,.18,-.98)),(g*13,y0,zz-1.6));a=V3([g*30.,y0,zz-12]);e=w(g*30,10.5,14);d=unit(e-a);L=float(np.linalg.norm(e-a));n=np.cross((1.,0,0),d);R=np.stack([d,n,np.cross(d,n)],1)
        O=weich(Polygon([(-15,-10),(10,-11),(L*.8,-7),(L+16,-7),(L+16,7),(L*.8,7),(10,9),(-15,8)]),4.,5).difference(unary_union([Point(L*(.24+.18*i),0).buffer(4.4) for i in range(4)]));p.add(vieleck(O,-2.5,2.5,.7).xf(R,a),'rot');p.add(ext(rrect(5,24,1.5),zz-14,zz-1.2,.5,k=1).xf(t=(g*30,y0,0)),'rot')
        p.add(ext(rrect(18,34,3),4.6,7.2,.5,k=1).xf(np.stack([-M[:,0],M[:,2],M[:,1]],1),w(g*24,0,10)),'rot')
        for q in(0,20):p+=bolt(5,8,3,typ='mutter',washer=False).xf(aim(M[:,1]),w(g*20,7.2,q))
    leuchtenwinkel(p,M,o,72,63,56);B.an('frame',p)
@teil('kennzeichen','ken_seite',E,bau='er')
def _(B):
    """Halter an der linken Achsmutter: Laserblech mit Langloch, Schild steht neben dem Reifen; wandert mit einer laengeren Schwinge nach hinten"""
    e_='anb_kennzeichen_seite';A=V3([0,-630.,324.]);o=V3([-190,A[1]-92,A[2]+112]);v=unit(V3([.62,.78,-.10]));u=unit(V3([0,0,1.])-v*v[2]);B._kette(e_);M=dirR(v,u)
    for n,q in(('schild',o),('schild_gross',o-u*14.)):B.N.append(Node(B.pre+'__'+n,e_,q,M))
    p=schildtraeger(108,136).xf(M,o+M@V3([0,3.5,0]));w=lambda x,y,z:o+M@V3([x,y,z]);x1=-120.6;Y=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)
    O=weich(Polygon([(-20,-20),(20,-20),(22,16),(-44,132),(-96,132),(-98,94),(-28,18)]),14.,6).difference(unary_union([Point(0,0).buffer(7.4,quad_segs=8),weich(Polygon([(-20,34),(-4,34),(-48,108),(-68,108)]),5.,5)]));p.add(vieleck(O,-3.6,0,.8).xf(Y,(x1,A[1],A[2])),'schwarz')
    c=[V3([x1-1.8,A[1]-60,A[2]+112]),V3([x1-1.8,A[1]-88,A[2]+112]),w(24,7.6,0),w(-30,7.6,0)];p.add(sweep(fillet([tuple(k) for k in c],[0,12,10,0],5),V3([(-1.5,-19),(1.5,-19),(1.5,19),(-1.5,19)]),up=V3([0,0,1.])),'schwarz')
    for z in(-10,10):
        for x in(-20,10):p+=bolt(5,8,3,typ='mutter',washer=False).xf(aim(M[:,1]),w(x,9.2,z))
    p+=bolt(14,23,9,typ='hex').xf(aim((-1,0,0)),(x1-3.6,A[1],A[2]));p.add(rev([(0,0),(7,0),(7,16),(0,17)],20).xf(aim((-1,0,0)),(x1+1.,A[1],A[2])),'schraube');B.an(e_,p)
def ringe(q,H):return loft([np.c_[q*k,np.full(len(q),float(z))] for z,k in H])
def schlossfalle(p,x,y,z,b=54.):
    M=aim((0,-1,0),(0,0,1));p.add(ext(ccw(rrect(b,34,6)),-1,6,1.6,k=2).xf(M,(x,y,z)),'schwarz');p.add(ext(ccw(rrect(b-18,9,3)),5,9,1.4,k=2).xf(M,(x,y,z+7)),'plastik');p.add(rev([(0,6),(4.4,6),(4.4,7.2),(0,7.4)],18).xf(M,(x,y,z-7)),'chrom')
@teil('gepaeck','gep_koffer',E,bau='er')
def _(B):
    """Topcase 30 Liter auf dem Blechtraeger: Unterschale, Deckel mit umlaufender Dichtung, zwei Rueckstrahler, Schloss, Grundplatte"""
    p=heck_traeger(B);o=V3([0,-790,951.]);u=ccw(fillet([(-160,-112),(130,-150),(-130,-150),(-160,-112)][:0]+[(-160,-108),(-126,-148),(126,-148),(160,-108),(168,56),(136,134),(-136,134),(-168,56)],[36,36,36,36,54,46,46,54],12,True));p.add(ext(ccw(rrect(196,186,24)),0,9,2,k=1).xf(np.eye(3),o),'schwarz')
    p.add(ringe(u,[(8,.78),(10,.85),(22,.93),(64,.98),(110,1.),(113,.99)]).xf(np.eye(3),o),'plastik');p.add(ringe(u,[(113.4,.97),(118.6,.97)]).xf(np.eye(3),o),'gummi');p.add(ringe(u,[(119,.99),(122,1.),(168,.985),(216,.93),(244,.83),(257,.66),(262,.40)]).xf(np.eye(3),o),'plastik')
    for z,k in((105,1.012),(128,1.012)):q=np.c_[u*k,np.full(len(u),float(z))]+o;p.add(tube(np.r_[q,q[:1]],3.,8),'schwarz')
    schlossfalle(p,0,o[1]-149,o[2]+115)
    for g in(-1,1):p.add(ext(ccw(rrect(60,22,8)),-6,4.5,2,k=2).xf(aim(unit((g*.42,-1,0)),(0,0,1)),o+V3([g*101,-145,84])),'licht_hinten')
    B.an('frame',p);oben_marke(B,o+[0,-30,262])
@teil('gepaeck','gep_box',E,bau='er',farbe=['#d8541c',0.,.75])
def _(B):
    """Thermobox 400 x 380 x 350 aus Planenstoff auf dem Blechtraeger: Deckel mit Klett, eingefasste Kanten, Reflexstreifen, Griffschlaufen, zwei Spanngurte um die Platte"""
    p=heck_traeger(B);c=V3([0,-806,951.]);k=np.eye(3);q=ccw(rrect(400,372,16,10));p.add(ext(ccw(rrect(250,230,12)),0,6,1.6,k=1).xf(k,c),'plastik');p.add(ext(q,5,330,9,k=4).xf(k,c),'rot');p.add(ext(q*1.022,292,350,10,k=4).xf(k,c),'rot')
    for z,f in((10,1.0),(294,1.024),(346,1.012)):r=np.c_[q*f,np.full(len(q),float(z))]+c;p.add(tube(np.r_[r,r[:1]],3.2,8),'schwarz')
    for x in(-1,1):
        for y in(-1,1):p.add(tube([c+[x*196.6,y*182.6,15],c+[x*196.6,y*182.6,292]],3.,8),'schwarz')
    for g,ax in((-1,0),(1,0),(-1,1)):
        d=(g,0,0) if ax==0 else (0,g,0);e=200. if ax==0 else 186.;p.add(ext(ccw(rrect(340 if ax==0 else 350,25,2)),-.6,.7,.2).xf(aim(d,(0,0,1)),c+V3(d)*e+[0,0,78]),'dekorw')
    M=aim((0,-1,0),(0,0,1));p.add(ext(ccw(rrect(86,110,8)),-1,3.2,1.2,k=1).xf(M,c+[0,-190.4,284]),'schwarz')
    for g in(-1,1):
        p.add(band([c+[g*x,y,224] for x,y in((201.2,-92),(201.2,-62),(219,-44),(219,44),(201.2,62),(201.2,92))],28,3,(0,0,1),10),'schwarz')
        r=fillet([(0,-40,-7),(0,-187.6,-7),(0,-187.6,291)],[0,9,0],5);p.add(sweep(np.asarray(r)+c+[g*78,0,0],V3([(-.9,-14),(.9,-14),(.9,14),(-.9,14)]),up=V3([1.,0,0])),'schwarz');p.add(ext(ccw(rrect(38,28,4)),0,6,1.6,k=1).xf(M,c+[g*78,-188.6,180]),'plastik')
    B.an('frame',p);oben_marke(B,c+[0,0,350])
