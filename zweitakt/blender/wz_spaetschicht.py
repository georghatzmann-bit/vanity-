#!/usr/bin/env python3
"""SPAETSCHICHT: die versteckte Werkstatt hinter dem McDonald's (frei erfunden).
schuppen() -> wahrzeichen/3614           unscheinbarer weisser Schuppen, steht genau auf dem LoD2-Gebaeude 3614 (Hoehe 2,6 m nach dem Oberflaechenmodell)
kabine()   -> wahrzeichen/spaetschicht_kabine   Aufzugskabine 3,8 x 2,5 m, steht zweimal in der Welt (oben im Schuppen, unten vor dem Raum)
raum()     -> wahrzeichen/spaetschicht_raum     der Raum 14 x 10,5 x 3,6 m
teile()    -> wahrzeichen/spaetschicht_teile    bewegliche Teile (Torlamelle, Torschwelle, Drehteller, Hebebuehne, Scherenarme, Lampen)
Aufruf: python3 blender/wz_spaetschicht.py [schuppen kabine raum teile klaenge]      danach tools/import.sh
Rahmen aller Modelle: Ursprung = Mitte der Kabine auf Hoehe des Bodens, +Y zeigt vom Vorfeld weg (nach Nordosten in den Raum hinein), +X nach rechts, Z hoch."""
import sys
from wz_haendler import *
import wz_shop_lib as SL
from shapely.geometry import box as sbox
from shapely import affinity as AF
MITTE=(517.84,55.12,-1228.15);EX=(.6194,-.785,0)
TB,TH=1.35,2.15                    # halbe Torbreite, Torhoehe
WEISS=srgb('#c9c8c0');GRAU=srgb('#8b8f90');GRUEN=srgb('#2f4a42');RAHMEN=srgb('#3a4045');GELB=srgb('#e0a81c');ROST=srgb('#6b3d24');ST=srgb('#6e757a');CREME=srgb('#d9d4c4')

# ---------------------------------------------------------------- kleine Helfer
def flach(b,P,z,mat,c=None):
    from shapely.geometry.polygon import orient
    for q in map(orient,geoms(P)):b.poly([(x,y,z) for x,y in list(q.exterior.coords)[:-1]],mat,c,[[(x,y,z) for x,y in list(h.coords)[:-1]] for h in q.interiors])
def warn(b,x0,x1,y0,y1,z,n=None,mat='lack_matt'):
    """Warnstreifen gelb/schwarz auf dem Boden"""
    b.poly([(x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z)],mat,GELB);R_=sbox(x0,y0,x1,y1);w=min(x1-x0,y1-y0);L=max(x1-x0,y1-y0);k=0.
    while k<L+w:
        p=Polygon([(x0+k,y0),(x0+k+w*.55,y0),(x0+k+w*.55-w,y1),(x0+k-w,y1)]) if x1-x0>y1-y0 else Polygon([(x0,y0+k),(x0,y0+k+w*.55),(x1,y0+k+w*.55-w),(x1,y0+k-w)])
        flach(b,p.intersection(R_),z+.0012,mat,ANT2);k+=w*1.1
def strich(b,L,w,mat,c,t=.0015,y=0.):
    """Gemalter Strich auf einer Wand (XZ-Ebene, Vorderseite -Y)"""
    for q in geoms(LineString(L).buffer(w,quad_segs=3)):
        with b.at(T(0,y-t,0)):b.platte(q,t,mat,c,rueck=False)
def leucht(b,p0,p1,w=.05,h=.03,c=(1,.97,.92),halter=True):SL.leiste(b,p0,p1,w,h,c,'spaet_leucht',halter)
def neon(b,P,c,r=.011,zu=False,abst=.035):
    """Neonroehre vor der Wand mit Haltern"""
    P=np.asarray(P,float);b.zug(P,r,'spaet_leucht',c,8,zu=zu)
    for i in range(0,len(P),max(1,len(P)//5)):b.rohr(P[i],P[i]+V(0,abst,0),.006,'kunststoff',ANT,5)
def vorhang(b,p0,p1,z0,z1,mat='folie',c=(1,1,1),tiefe=.05,falten=9,seed=1):
    """Folienvorhang mit Falten zwischen zwei Punkten im Grundriss"""
    r=random.Random(seed);p0,p1=V(*p0),V(*p1);d=p1-p0;L=np.linalg.norm(d);d=d/L;n_=V(d[1],-d[0]);nx=falten*8;nz=8;P=[];U=[];ph=[r.uniform(-.5,.5) for _ in range(falten+2)]
    for j in range(nz+1):
        for i in range(nx+1):s=i/nx;v=j/nz;a=np.sin(s*falten*2*np.pi+np.interp(s*falten,range(falten+2),ph)*2)*tiefe*(.55+.45*(1-v))+.02*np.sin(s*7+v*3);q=p0+d*L*s+n_*a;P.append((q[0],q[1],z0+(z1-z0)*v));U.append((s*L,v*(z1-z0)))
    F=[];w=nx+1
    for j in range(nz):
        for i in range(nx):a=j*w+i;F+=[(a,a+1,a+w+1),(a,a+w+1,a+w)]
    P=np.array(P);F=np.array(F);fn=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]]);N=np.zeros_like(P)
    for k in range(3):np.add.at(N,F[:,k],fn)
    N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9);b.tris(P,N,U,col(c),F,mat)
def ring_(u0,u1,z0,z1):return [(u0,z0),(u1,z0),(u1,z1),(u0,z1)]
# -- Werkzeug als flache Formen (Laenge nach unten, Haken oben)
def ringgabel(L):
    w=L*.055;g_=Point(0,-L).buffer(L*.13);m=sbox(-L*.055,-L*1.2,L*.055,-L*.985);k=Point(0,0).buffer(L*.105).difference(Point(0,0).buffer(L*.06));return unary_union([sbox(-w,-L,w,0).difference(Point(0,0).buffer(L*.06)),AF.rotate(g_.difference(m),15,origin=(0,-L)),k])
def hammer_(L):return unary_union([sbox(-.013,-L,.013,0),Polygon([(-.075,-.005),(-.06,.03),(.045,.03),(.05,.036),(.065,.036),(.065,-.008),(.05,-.008),(.045,-.002),(-.03,-.002)])])
def zange_(L):return unary_union([LineString([(-.028,-L),(-.024,-L*.6),(.008,-L*.28),(.010,0)]).buffer(.009),LineString([(.028,-L),(.024,-L*.6),(-.008,-L*.28),(-.010,0)]).buffer(.009),Point(0,-L*.27).buffer(.017)])
def saege_(L):return unary_union([LineString([(0,0),(L,0)]).buffer(.006),LineString([(0,0),(0,.09),(L,.09),(L,0)]).buffer(.008),LineString([(L,.09),(L+.07,.02),(L+.05,-.06)]).buffer(.016)])
def werkzeugwand(b,x0,x1,z0,z1,seed=3):
    """Lochwand mit echten Werkzeugen, dahinter gemalte Umrisse"""
    r=random.Random(seed);b.box(x0,x1,-.03,0,z0,z1,'lack',srgb('#33403f'),bev=.006);b.box(x0-.03,x1+.03,-.045,0,z0-.04,z0,'lack',OR);b.box(x0-.03,x1+.03,-.045,0,z1,z1+.03,'lack',OR)
    L=[]
    for i in range(int((x1-x0)/.075)):
        for j in range(int((z1-z0)/.075)):b.poly([(x0+.04+i*.075-.006,-.0308,z0+.04+j*.075-.006),(x0+.04+i*.075+.006,-.0308,z0+.04+j*.075-.006),(x0+.04+i*.075+.006,-.0308,z0+.04+j*.075+.006),(x0+.04+i*.075-.006,-.0308,z0+.04+j*.075+.006)],'gummi',GU)
    def haeng(P,x,z,c=None,t=.012,mat='chrom',griff=None):
        P=AF.translate(P,x,z)
        for q in geoms(P.buffer(.011)):
            with b.at(T(0,-.0325,0)):b.platte(q,.0015,'lack_matt',srgb('#e2a13a'),rueck=False)
        if r.random()<.10:return                                          # eins fehlt immer
        with b.at(T(0,-.05,0)):
            for q in geoms(P):b.platte(q,t,mat,c,fase=.002,rueck=False)
        if griff is not None:
            with b.at(T(0,-.056,0)):
                for q in geoms(P.intersection(sbox(-9,-9,9,griff))):b.platte(q.buffer(.004),t+.012,'gummi',c or RT,fase=.003,rueck=False)
        b.rohr((x,-.06,z+.004),(x,0,z+.004),.004,'metall',None,5)
    x=x0+.10
    for i in range(13):s=.12+.017*i;haeng(ringgabel(s),x,z1-.10);x+=.062+.0026*i
    x+=.06
    for s in(.28,.30,.33):haeng(hammer_(s),x,z1-.12,srgb('#b98a55'),.02,'holz_glatt');x+=.17
    x=x0+.10
    for i in range(6):haeng(zange_(.17+.012*(i%3)),x,z0+.52,None,.012,'metall',z0+.52-.09);x+=.115
    for i in range(9):                                                   # Schraubendreher
        q=FARB[(i*3)%8];l=.09+.014*i;z=z0+.50;b.dreh([(0,.0),(.010,.002),(.013,.012),(.012,.075),(.007,.085),(0,.086)],'kunststoff',q,10,(x,-.058,z));b.rohr((x,-.058,z-l),(x,-.058,z),.0035,'chrom',None,6);b.box(x-.02,x+.02,-.075,-.03,z-.012,z-.004,'metall_matt',ST);x+=.058
    haeng(saege_(.30),x+.05,z0+.40,None,.004,'metall')
    if x1-x0>2.6:
        x+=.60
        for i in range(8):                                               # Stecknuesse auf der Schiene
            q=.010+.0016*i;b.dreh([(q,0),(q,.036),(q*.62,.037),(q*.62,.012)],'chrom',None,12,(x+i*.052,-.055,z0+.14))
        b.box(x-.04,x+.42,-.085,-.03,z0+.128,z0+.14,'lack',RT)
def autositz(b,x,y,z,rz,c=srgb('#7a2018'),c2=ANT2):
    """Alter Schalensitz: Kissen, Lehne, Wangen, Kopfstuetze"""
    with b.at(T(x,y,z,rz)):
        b.box(-.25,.25,-.27,.26,.0,.13,'leder',c2,bev=.05);b.box(-.19,.19,-.25,.22,.10,.17,'leder',c,bev=.035)
        for s in(-1,1):b.box(min(s*.18,s*.27),max(s*.18,s*.27),-.26,.24,.06,.21,'leder',c2,bev=.035)
        with b.at(T(0,.24,.10,0,-14)):
            b.box(-.25,.25,-.01,.12,0,.62,'leder',c2,bev=.05);b.box(-.17,.17,-.045,.05,.05,.57,'leder',c,bev=.03)
            for s in(-1,1):b.box(min(s*.16,s*.26),max(s*.16,s*.26),-.09,.06,.04,.50,'leder',c2,bev=.035)
            for k in range(5):b.box(-.165,.165,-.049,-.043,.12+k*.085,.124+k*.085,'leder',c2)
            for s in(-.07,.07):b.rohr((s,.055,.60),(s,.055,.70),.007,'chrom',None,6)
            b.box(-.13,.13,-.005,.10,.68,.83,'leder',c,bev=.04)
def palette(b,x,y,z,rz=0,n=1):
    with b.at(T(x,y,z,rz)):
        for k in range(n):
            q=k*.144
            for s in(-.35,0,.35):b.box(-.6,.6,s-.05,s+.05,q,q+.022,'holz_alt',srgb('#9a8264'));[b.box(t-.07,t+.07,s-.05,s+.05,q+.022,q+.10,'holz_alt',srgb('#8a7355')) for t in(-.52,0,.52)]
            for i in range(7):b.box(-.6,.6,-.4+i*.1183,-.4+i*.1183+.09,q+.10,q+.122,'holz_alt',srgb('#a08a6c'))
def becher(b,x,y,z,c=RT,h=.13,halm=True):
    b.dreh([(.030,0),(.041,h),(.043,h),(.043,h+.006),(.036,h+.010),(0,h+.010)],'lack_matt',c,16,(x,y,z));b.dreh([(.0335,h*.35),(.0375,h*.68)],'lack_matt',CR,16,(x,y,z));halm and b.rohr((x+.008,y,z+h),(x+.022,y+.01,z+h+.09),.003,'kunststoff',CR,6)
def tablett(b,x,y,z,rz=0,seed=1,leer=False):
    """Tablett mit Becher, Schachtel, Tuete (eigene, schlichte Gestaltung)"""
    r=random.Random(seed)
    with b.at(T(x,y,z,rz)):
        b.box(-.21,.21,-.15,.15,0,.008,'kunststoff',srgb('#5b3a26'),bev=.003);[b.box(a,c_,d,e,.004,.022,'kunststoff',srgb('#4d3120'),bev=.003) for a,c_,d,e in((-.215,.215,-.155,-.143),(-.215,.215,.143,.155),(-.215,-.203,-.15,.15),(.203,.215,-.15,.15))];b.poly([(-.18,-.12,.0095),(.17,-.125,.0095),(.175,.12,.0095),(-.175,.125,.0095)],'stoff',srgb('#e7ddc8'))
        if leer:return
        becher(b,-.13,.05,.010,FARB[r.randrange(8)]);b.cbox(.02,.04,.010,.12,.12,.055,'stoff',srgb('#d8b06a'),bev=.012)
        with b.at(T(.12,-.03,.010,20,8)):
            b.box(-.045,.045,-.018,.018,0,.085,'lack_matt',RT,bev=.004)
            for i in range(9):b.box(-.040+i*.0095,-.034+i*.0095,-.010+.004*(i%3),-.004+.004*(i%3),.06,.115+r.uniform(-.015,.02),'kunststoff',srgb('#dfae4a'))
def fritteuse(b,x,y,z,rz=0):
    """Ausgediente Fritteuse: zwei Becken, jetzt Teilewaschbecken"""
    EST='metall_matt'
    with b.at(T(x,y,z,rz)):
        c=(.55,.56,.57);b.box(-.45,.45,-.38,.36,.10,.62,EST,c,bev=.008)
        for s in(-.4,.4):[b.dreh([(.02,0),(.03,.02),(.022,.10)],'chrom',None,10,(s,t,0)) for t in(-.32,.30)]
        for s in(-1,1):
            u0,u1=(-.42,-.03) if s<0 else(.03,.42);b.box(u0,u1,-.386,-.378,.14,.56,EST,(.62,.63,.64),bev=.004);b.rohr((u0+.05,-.40,.50),(u1-.05,-.40,.50),.008,'chrom',None,6)
            b.poly([(u0,-.30,.80),(u1,-.30,.80),(u1,.22,.80),(u0,.22,.80)],'lack',srgb('#2a1b0c'))                                                             # Waschbenzin, braun
            for a,c_,d,e in((u0-.03,u0,-.33,.25),(u1,u1+.03,-.33,.25),(u0,u1,-.33,-.30),(u0,u1,.22,.25)):b.box(a,c_,d,e,.62,.885,EST,c)
            z1=.80+(.10 if s>0 else .0);[b.zug([V(u0+.04+k*.052,-.27,z1-.05),V(u0+.04+k*.052,-.27,z1-.14),V(u0+.04+k*.052,.10,z1-.14),V(u0+.04+k*.052,.10,z1-.05)],.0022,'chrom',None,4) for k in range(7)]
            for k in range(6):b.rohr((u0+.03,-.27+k*.074,z1-.14),(u1-.03,-.27+k*.074,z1-.14),.0022,'chrom',None,4)
            b.zug([V(u0+.03,-.27,z1-.05),V(u1-.03,-.27,z1-.05),V(u1-.03,.10,z1-.05),V(u0+.03,.10,z1-.05)],.004,'chrom',None,5,zu=True);b.zug([V((u0+u1)/2,-.27,z1-.05),V((u0+u1)/2,-.36,z1+.05),V((u0+u1)/2,-.52,z1+.09)],.007,'chrom',None,6);b.rohr(((u0+u1)/2,-.42,z1+.068),((u0+u1)/2,-.56,z1+.10),.014,'gummi',GU,8)
            if s>0:
                for i,(p,q) in enumerate(((.10,-.16),(.20,-.08),(.30,-.17),(.16,.03),(.32,.02))):kolben(b,p,q,z1-.135,.82+.05*(i%3)) if i%2==0 else b.dreh([(.012,0),(.038,.0),(.038,.014),(.030,.014),(.030,.010),(.012,.010)],'metall_matt',AL,16,(p,q,z1-.135))
        b.box(-.45,.45,.26,.36,.62,1.18,EST,c,bev=.008);b.box(-.36,.36,.252,.262,.98,1.12,'lack_matt',ANT);[b.rohr((q,.225,1.05),(q,.252,1.05),.024,'kunststoff',GU,14) for q in(-.25,.25)]
        with b.at(T(0,.250,0)):b.text('NUR TEILE! KEIN ESSEN!',.030,'lack_matt',srgb('#e8d9b0'),.002,'Inter-Black',z=1.055)
        b.box(.50,.62,-.10,.10,0,.32,'kunststoff',srgb('#2f6f9e'),bev=.02);b.rohr((.56,0,.32),(.56,0,.36),.025,'kunststoff',GU,10)
def spind(b,x0,y,z,n=3,c=srgb('#5d6f73')):
    for i in range(n):
        a=x0+i*.40;b.box(a,a+.395,y-.48,y,z+.08,z+1.85,'lack',c,bev=.006);b.box(a+.02,a+.375,y-.492,y-.48,z+.11,z+1.82,'lack',c,bev=.004)
        for k in range(4):b.box(a+.10,a+.30,y-.496,y-.491,z+1.60+k*.035,z+1.612+k*.035,'gummi',GU)
        b.box(a+.33,a+.352,y-.505,y-.49,z+.95,z+1.05,'chrom',bev=.003)
    for q in(x0+.03,x0+n*.4-.05):b.box(q,q+.04,y-.44,y-.04,z,z+.08,'lack',ANT)
def stativ(b,x,y,z,h=1.5,rz=0):
    """Baustrahler auf Stativ"""
    for k in range(3):a=math.radians(rz+30+k*120);b.rohr((x,y,z+.55),(x+.42*math.cos(a),y+.42*math.sin(a),z),.011,'lack',GELB,6)
    b.rohr((x,y,z+.45),(x,y,z+h),.016,'metall',None,8)
    with b.at(T(x,y,z+h,rz)):
        b.box(-.26,.26,-.02,.02,-.02,.02,'lack',ANT)
        for s in(-1,1):
            with b.at(T(s*.15,-.03,.09,s*-12,18)):b.box(-.11,.11,-.03,.03,-.08,.08,'lack',GELB,bev=.01);b.poly([(-.095,-.0305,-.065),(.095,-.0305,-.065),(.095,-.0305,.065),(-.095,-.0305,.065)],'spaet_leucht',(1,.93,.80));b.zug([V(-.11,-.05,-.08),V(.11,-.05,-.08),V(.11,-.05,.08),V(-.11,-.05,.08)],.003,'chrom',None,4,zu=True)
def kanne(b,x,y,z,c=RT):b.box(x-.12,x+.12,y-.07,y+.07,z,z+.27,'kunststoff',c,bev=.02);b.zug([V(x-.07,y,z+.27),V(x-.07,y,z+.32),V(x+.05,y,z+.32),V(x+.05,y,z+.27)],.011,'kunststoff',c,8);b.rohr((x+.085,y,z+.27),(x+.10,y,z+.31),.018,'kunststoff',ANT,8)

# ---------------------------------------------------------------- 1. Schuppen aussen
def schuppen():
    b=Bau(MITTE);r=random.Random(7);H=2.62;X=5.3;Y=1.335;GR=srgb('#a9aaa4')
    with b.at(frame((0,0,0),EX)):
        gz=lambda x,y:b.boden((x,y));b.frei(sbox(-X-1.1,-Y-1.9,X+.4,Y+.25))
        # Waende: gestrichenes Trapezblech, grauer Betonsockel, Blechattika
        F=[ring_(-TB,TB,0,TH),ring_(-4.45,-3.55,.02,2.04)]
        with b.at(T(0,-Y,0)):b.wand(ring_(-X,X,-.02,H),F,'trapez',.10,'lack_matt',WEISS,GR)
        for p,q,L in(((X,-Y),(X,Y),2*Y),((X,Y),(-X,Y),2*X),((-X,Y),(-X,-Y),2*Y)):
            with b.at(frame((*p,0),(q[0]-p[0],q[1]-p[1],0))):b.wand(ring_(0,L,-.02,H),[],'trapez',.1,'lack_matt',WEISS,GR);b.box(-.04 if L>5 else 0,L+.04 if L>5 else L,-.05,.0,-1.5,.16,'betonwand',GRAU,ohne='Yz')
        for a,e in((-X-.05,-4.52),(-3.48,-TB-.06),(TB+.06,X+.05)):b.box(a,e,-Y-.05,-Y,-.9,.16,'betonwand',GRAU,ohne='Yz')
        for q in(-X,X):
            for s in(-Y,Y):b.box(q-.035,q+.035,s-.035,s+.035,.10,H,'lack_matt',GR)
        b.box(-X-.07,X+.07,-Y-.07,Y+.07,H-.02,H+.14,'lack_matt',GR,bev=.012,ohne='Zz');b.box(-X-.09,X+.09,-Y-.09,Y+.09,H+.14,H+.165,'metall_matt',(.42,.43,.43));b.poly([(-X,-Y,H+.13),(X,-Y,H+.13),(X,Y,H+.13),(-X,Y,H+.13)],'kies',srgb('#7e7c76'))
        # Dach: Abluft, alte Klimakiste, Dachluefter
        b.box(-3.6,-2.7,-.45,.40,H+.16,H+.62,'lack_matt',srgb('#b9b8b0'),bev=.02);[b.box(-3.56+i*.06,-3.53+i*.06,-.456,-.45,H+.24,H+.56,'lack_matt',ANT) for i in range(14)];b.dreh([(.16,0),(.16,.30),(.27,.31),(.27,.36),(.05,.46),(0,.46)],'metall_matt',(.5,.51,.51),20,(2.9,.2,H+.15));b.dreh([(.07,0),(.07,.42),(.12,.43),(.12,.46),(0,.52)],'metall_matt',(.46,.47,.47),14,(3.9,-.3,H+.15))
        # Torrahmen (das Tor selbst bewegt spaetschicht.gd), Lampe, Schild, Rammschutz
        for s in(-1,1):b.box(min(s*TB,s*(TB+.10)),max(s*TB,s*(TB+.10)),-Y-.045,-Y+.10,-.02,TH+.10,'lack_matt',srgb('#7d8180'),bev=.006);b.dreh([(.075,-.25),(.075,.62),(.055,.66),(0,.67)],'lack',srgb('#b98f1e'),14,(s*(TB+.32),-Y-.30,0));[b.dreh([(.0765,q),(.0765,q+.10)],'lack_matt',ANT,14,(s*(TB+.32),-Y-.30,0)) for q in(.12,.38)]
        b.box(-TB-.10,TB+.10,-Y-.045,-Y+.10,TH,TH+.14,'lack_matt',srgb('#7d8180'),bev=.006)
        with b.at(T(0,-Y-.047,0)):b.text('ANLIEFERUNG',.075,'lack_matt',srgb('#565a5a'),.003,'Inter-Bold',z=TH+.03,sp=1.08)
        b.box(-.10,.10,-Y-.10,-Y,2.42,2.50,'lack_matt',ANT,bev=.012);b.poly([(-.08,-Y-.095,2.419),(-.08,-Y-.02,2.419),(.08,-Y-.02,2.419),(.08,-Y-.095,2.419)],'leucht_nacht',srgb('#ffd9a0'));b.licht((0,-Y-.25,2.36),'#ffc98a',5.5,1.1,'spot',(0,-Y-1.2,0),62,'tor')
        # Personaltuer
        with b.at(T(-4.,-Y+.05,0)):
            b.box(-.45,.45,0,.05,.02,2.04,'lack',srgb('#8d9494'),bev=.006);b.box(-.30,.30,-.004,.002,.10,.42,'metall_matt',(.4,.41,.41));b.box(.33,.36,-.05,0,.98,1.02,'chrom');b.box(.24,.37,-.06,-.04,.985,1.015,'chrom',bev=.004);b.text('NUR LAGER',.045,'lack_matt',srgb('#2c3031'),.002,'Inter-Bold',z=1.58)
        # Lueftungsgitter mit Fettfahne, Kabel, Regenrohr, Zaehlerkasten
        with b.at(T(3.35,-Y,0)):
            b.box(-.33,.33,-.07,0,1.55,2.10,'metall_matt',(.44,.45,.45),bev=.01)
            for i in range(8):b.poly([(-.29,-.072,1.60+i*.058),(.29,-.072,1.60+i*.058),(.29,-.10,1.575+i*.058),(-.29,-.10,1.575+i*.058)][::-1],'metall_matt',(.36,.37,.37));b.poly([(-.29,-.0715,1.602+i*.058),(.29,-.0715,1.602+i*.058),(.29,-.0715,1.632+i*.058),(-.29,-.0715,1.632+i*.058)],'gummi',GU)
            for i in range(5):strich(b,[(-.24+i*.12,1.54),(-.24+i*.12+r.uniform(-.02,.02),1.54-r.uniform(.25,.7))],.012+.01*r.random(),'lack_matt',srgb('#9b9688'),.0012)
        b.box(4.55,4.95,-Y-.12,-Y,.95,1.55,'lack_matt',srgb('#a5a79f'),bev=.01);b.zug(rund([V(4.75,-Y-.03,1.55),V(4.75,-Y-.03,2.32),V(1.6,-Y-.03,2.32)],.06,4),.012,'gummi',ANT,6);b.zug(rund([V(5.16,-Y-.06,H-.02),V(5.16,-Y-.06,.05),V(5.16,-Y-.22,-.05)],.06,4),.038,'metall_matt',(.43,.44,.44),10);[b.box(5.11,5.21,-Y-.05,-Y,q,q+.02,'metall_matt',(.4,.4,.4)) for q in(.5,1.3,2.1)]
        # Hinweise fuer Eingeweihte: Kritzelei eines Kolbens, Strichliste, Oelfleck, Reifenspur
        with b.at(T(-1.98,-Y-.002,1.18)):
            BL=srgb('#2b3f63');w=.0065;O=lambda x,z,a,c_,t0=0,t1=360:[(x+a*math.cos(math.radians(t)),z+c_*math.sin(math.radians(t))) for t in range(t0,t1+1,15)]
            strich(b,O(0,.20,.085,.028),w,'lack_matt',BL);strich(b,[(-.086,.20),(-.084,.045)],w,'lack_matt',BL);strich(b,[(.085,.20),(.087,.05)],w,'lack_matt',BL);strich(b,O(.001,.047,.086,.028,180,360),w,'lack_matt',BL)
            for q in(.165,.145):strich(b,O(0,q,.086,.028,185,355),w*.8,'lack_matt',BL)
            strich(b,O(0,.085,.022,.022),w*.8,'lack_matt',BL);strich(b,[(-.022,.02),(-.036,-.14)],w,'lack_matt',BL);strich(b,[(.022,.02),(.034,-.14)],w,'lack_matt',BL);strich(b,O(0,-.165,.046,.040),w,'lack_matt',BL);strich(b,O(0,-.165,.022,.019),w*.8,'lack_matt',BL)
            for i in range(4):strich(b,[(.17+i*.022,-.20),(.176+i*.022,-.13)],w*.7,'lack_matt',BL)
            strich(b,[(.155,-.185),(.262,-.145)],w*.7,'lack_matt',BL)
        hz=lambda x,y:-.045-.0145*x+.032*(-Y-.25-y)                       # Neigung des Vorfelds (aus wz_mcd)
        def klecks(cx,cy,R_,seed,c=srgb('#0c0b0a'),n=22):
            q=random.Random(seed);P=[(cx+R_*(1+q.uniform(-.28,.28))*math.cos(t),cy+R_*.8*(1+q.uniform(-.28,.28))*math.sin(t)) for t in np.linspace(0,2*np.pi,n)[:-1]];P=list(Polygon(P).buffer(R_*.12).buffer(-R_*.12).exterior.coords)[:-1];b.poly([(x,y,hz(x,y)+.007) for x,y in P],'lack',c)
        klecks(.38,-Y-1.55,.20,1);klecks(.62,-Y-1.25,.05,2);klecks(.12,-Y-1.98,.035,3);klecks(.70,-Y-1.72,.028,4)
        for s in(-.03,.05):
            for k in range(11):y=-Y-.75-k*.11;b.poly([(s-.030,y-.045,hz(s,y-.045)+.006),(s+.030,y-.045,hz(s,y-.045)+.006),(s+.030,y+.045,hz(s,y+.045)+.006),(s-.030,y+.045,hz(s,y+.045)+.006)],'asphalt',srgb('#3b3a38')) if (k*7)%5 else None
        # Einfahrt: Riffelblech ueber die Kante, Betonboden im Tor
        b.poly([(-TB,-Y-.55,-.058+.02),(TB,-Y-.55,-.085+.02),(TB,-Y-.02,.004),(-TB,-Y-.02,.004)],'metall_matt',(.30,.31,.31));b.box(-TB,TB,-Y-.03,-Y+.12,-.5,.002,'beton',GRAU)
        for i in range(17):
            for k in range(3):x=-TB+.10+i*.156;y=-Y-.14-k*.15;zz=.004-(.045+.0145*x+.004)*((-Y-.02-y)/.53)+.002;b.poly([(x-.035,y-.012,zz),(x,y-.022,zz),(x+.035,y+.012,zz),(x,y+.022,zz)],'metall_matt',(.46,.47,.47))
        b.poly([(-TB,-Y-.06,.0065),(TB,-Y-.06,.0065),(TB,-Y-.035,.0065),(-TB,-Y-.035,.0065)],'leucht_nacht',srgb('#ff8c2e'));b.licht((0,-Y-.34,.34),'#ff8a30',2.2,.42,name='spalt')       # Licht unterm Tor
        # Drumherum: Paletten, Container, Kaesten, Eimer, Unkraut
        palette(b,2.55,-Y-.62,hz(2.55,-Y-.6)+.01,3,4);palette(b,2.62,-Y-.60,hz(2.6,-Y-.6)+.59,-5,1)
        with b.at(T(-2.75,-Y-.72,hz(-2.75,-Y-.7)+.01,2)):                 # Muellcontainer 1100 l
            GC=srgb('#4a5254');b.prisma([(-.62,-.44),(.62,-.44),(.62,.44),(-.62,.44)],.20,1.05,'kunststoff',GC);b.box(-.68,.68,-.52,.50,1.03,1.10,'kunststoff',GC,bev=.02)
            nv=9;P=[(-.67+0,-.53+1.03*i/nv,1.10+.20*math.sin(math.pi*(i/nv)*.92+.05)) for i in range(nv+1)]
            for i in range(nv):p,q=P[i],P[i+1];b.poly([(-.67,p[1],p[2]),(.67,p[1],p[2]),(.67,q[1],q[2]),(-.67,q[1],q[2])],'kunststoff',srgb('#5a6365'))
            for s in(-.67,.67):b.poly([(s,p[1],p[2]) for p in (P if s<0 else P[::-1])]+([(s,.50,1.09),(s,-.53,1.09)] if s<0 else [(s,-.53,1.09),(s,.50,1.09)]),'kunststoff',GC)
            for i in range(5):b.box(-.5+i*.25-.02,-.5+i*.25+.02,-.455,-.44,.28,.98,'kunststoff',GC)
            for s in(-.5,.5):
                for t in(-.36,.36):b.rohr((s-.025,t,.09),(s+.025,t,.09),.09,'gummi',GU,14);b.box(s-.04,s+.04,t-.03,t+.03,.12,.21,'metall_matt',ST)
            b.rohr((-.74,-.30,.92),(-.62,-.30,.92),.025,'metall',None,8);b.rohr((.62,-.30,.92),(.74,-.30,.92),.025,'metall',None,8)
        for i,(x,k) in enumerate(((3.55,3),(3.98,2))):
            for j in range(k):q=hz(x,-Y-.4)+.01+j*.285;b.cbox(x,-Y-.36,q,.40,.30,.27,'kunststoff',FARB[(i*2+j)%3+1],bev=.012);[b.cbox(x+t*.10,-Y-.512,q+.08,.07,.006,.10,'gummi',GU) for t in(-1,0,1)]
        SL.karton(b,4.50,-Y-.34,hz(4.5,-Y-.3),0,.42,8);b.dreh([(.13,0),(.155,.30),(.165,.30),(.165,.32),(.145,.32),(.125,.03),(0,.03)],'kunststoff',srgb('#d6d3c8'),18,(-3.62,-Y-.32,hz(-3.6,-Y-.3)))
        for x,y,h_,s_ in((-5.0,-Y-.14,.28,1),(-4.75,-Y-.12,.18,2),(1.75,-Y-.14,.22,3),(5.0,-Y-.16,.30,4),(-X-.18,-.6,.35,5),(-X-.16,.4,.28,6),(X+.17,-.2,.32,7),(-2.2,-Y-.12,.14,8)):grasbusch(b,x,y,(hz(x,y) if y<-Y else gz(x,y)),h_,r,5)
        # Kollision
        for a,e in((-X,-TB-.55),(TB+.55,X)):kol(b,a,e,-Y,Y,-1.5,H)
        for s in(-1,1):kol(b,min(s*TB,s*(TB+.56)),max(s*TB,s*(TB+.56)),-Y,-Y+.12,-.5,H);kol(b,min(s*TB,s*(TB+.56)),max(s*TB,s*(TB+.56)),Y-.12,Y,-.5,H);zylkol(b,s*(TB+.32),-Y-.30,-.2,.08,.9)
        kol(b,-TB,TB,-Y,-Y+.12,TH,H);kol(b,-TB,TB,Y-.10,Y+.02,-.5,H);kol(b,-X,X,-Y,Y,H,H+.15);kol(b,1.95,3.15,-Y-1.05,-Y-.18,-.2,.70);kol(b,-3.42,-2.08,-Y-1.22,-Y-.2,-.2,1.2);kol(b,3.33,4.75,-Y-.55,-Y,-.2,.75)
        with b.at(None,'kol_concrete'):b.poly([(-1.9,-Y-.02,0),(1.9,-Y-.02,0),(1.9,Y,0),(-1.9,Y,0)],'k');b.poly([(-TB,-Y-.60,-.075),(TB,-Y-.60,-.075),(TB,-Y-.02,0),(-TB,-Y-.02,0)],'k')
    schreibe(b,'3614')

# ---------------------------------------------------------------- 2. Kabine
def kabine():
    b=Bau((0,0,0));X=1.9;Y=1.24;H=2.34;EST=(.50,.51,.52);WA=srgb('#3f5a52')
    b.poly([(-X,-Y-.10,0),(X,-Y-.10,0),(X,Y+.10,0),(-X,Y+.10,0)],'metall_matt',(.20,.205,.21))
    for i in range(46):                                                  # Riffelblech
        for k in range(29):
            x=-X+.06+i*.0835;y=-Y+.05+k*.0835;s=1 if (i+k)%2 else -1;b.poly([(x-.026,y-.026*s-.006,.0022),(x+.004,y-.006*s-.006,.0022),(x+.026,y+.026*s+.006,.0022),(x-.004,y+.006*s+.006,.0022)] if s>0 else [(x-.026,y+.026-.004,.0022),(x-.004,y-.006-.002,.0022),(x+.026,y-.026+.004,.0022),(x+.004,y+.006+.002,.0022)],'metall',(.36,.365,.37))
    for s in(-1,1):warn(b,-TB,TB,s*(Y-.13)-.05,s*(Y-.13)+.05,.0045)
    for s in(-1,1):                                                      # Seitenwaende mit senkrechtem Sehschlitz
        P=lambda y0,y1,z0,z1,mat,c:b.poly([(s*X,y0,z0),(s*X,y1,z0),(s*X,y1,z1),(s*X,y0,z1)] if s<0 else [(s*X,y1,z0),(s*X,y0,z0),(s*X,y0,z1),(s*X,y1,z1)],mat,c)
        for y0,y1 in((-Y,-.08),(.08,Y)):P(y0,y1,0,1.0,'metall_matt',EST);P(y0,y1,1.0,H,'lack',WA)
        P(-.08,.08,0,.30,'metall_matt',EST);P(-.08,.08,2.05,H,'lack',WA)
        a=lambda y0,y1,z0,z1,d=.02:b.box(min(s*X,s*(X-d)),max(s*X,s*(X-d)),y0,y1,z0,z1,'metall',(.6,.61,.62),bev=.004)
        a(-.115,-.08,.27,2.08);a(.08,.115,.27,2.08);a(-.115,.115,.27,.30);a(-.115,.115,2.05,2.08)
        for z in(.42,.98):b.box(min(s*X,s*(X-.045)),max(s*X,s*(X-.045)),-Y+.12,-.13,z-.06,z+.06,'holz_alt',srgb('#7a5a3a'),bev=.012);b.box(min(s*X,s*(X-.045)),max(s*X,s*(X-.045)),.13,Y-.12,z-.06,z+.06,'holz_alt',srgb('#7a5a3a'),bev=.012)
        for y in(-.62,.62):[b.rohr((s*(X-.045),y,z),(s*(X-.051),y,z),.011,'chrom',None,8) for z in(.42,.98)]
    for s in(-1,1):                                                      # Stirnwaende neben den Toren, Schienen, Rollkasten
        y=s*Y
        for t in(-1,1):
            x0,x1=sorted((t*TB,t*X));q=[(x0,y,0),(x1,y,0),(x1,y,H),(x0,y,H)];q=q[::-1] if s<0 else q;b.poly(q,'lack',WA);b.box(min(t*TB,t*(TB+.07)),max(t*TB,t*(TB+.07)),y-.055 if s>0 else y,y if s>0 else y+.055,0,TH+.02,'metall_matt',(.33,.34,.35),bev=.005);b.box(min(t*(TB-.0),t*(TB+.02)),max(t*TB,t*(TB+.02)),y-.10 if s>0 else y-.10,y+.10,0,TH,'metall_matt',(.28,.29,.30))
        y0,y1=sorted((y,y-s*.24));b.box(-TB-.08,TB+.08,y0,y1,TH,H,'lack',srgb('#59636a'),bev=.012);b.box(-TB,TB,min(y,y+s*.10),max(y,y+s*.10),TH,TH+.01,'metall_matt',(.28,.29,.30));b.box(TB-.42,TB-.10,y0+.0 if s>0 else y1-.001,y0+.001 if s>0 else y1,TH+.03,H-.03,'lack_matt',ANT)
    b.poly([(-X,-Y,H),(-X,Y,H),(X,Y,H),(X,-Y,H)],'trapez',srgb('#7a7f80'));b.box(-X,X,-.30,-.26,H-.05,H,'lack_matt',ANT);b.box(-X,X,.26,.30,H-.05,H,'lack_matt',ANT)
    with b.at(None,'licht'):
        for s in(-1,1):leucht(b,(s*1.0-.42,0,H-.012),(s*1.0+.42,0,H-.012),.10,.028,(1,.86,.62))
    # Bedientafel rechts neben dem hinteren Tor, Schild, Haltegriff, Aufkleber
    with b.at(T(1.63,Y,0)):
        b.box(-.11,.11,-.045,0,1.02,1.50,'metall',(.62,.63,.64),bev=.008);b.text('SPÄTSCHICHT',.018,'lack_matt',ANT,.002,'Inter-Bold',z=1.455,y=-.045);b.text('0',.040,'lack_matt',ANT,.002,'Inter-Black',x=-.055,z=1.30,y=-.045);b.text('-1',.040,'lack_matt',ANT,.002,'Inter-Black',x=-.055,z=1.13,y=-.045);[b.rohr((.04,-.062,z),(.04,-.045,z),.030,'kunststoff',ANT,18) for z in(1.32,1.15)]
    with b.at(T(-1.63,Y,0)):b.box(-.17,.17,-.012,0,1.25,1.60,'lack',GELB,bev=.004);[b.text(t_,.030,'lack_matt',ANT2,.002,'Inter-Black',z=z,y=-.012) for t_,z in(('MAX. 1 MOPED',1.52),('2 PERSONEN',1.455),('0 POLIZEI',1.39))];b.text('Olaf',.028,'lack_matt',srgb('#7a1a14'),.002,'Inter-Bold',z=1.30,y=-.012)
    b.box(X-.40,X-.06,-Y+.06,-Y+.36,0,.30,'kunststoff',srgb('#7a1a14'),bev=.015);[b.rohr((X-.33+.10*i,-Y+.16+.09*(i%2),.12),(X-.33+.10*i,-Y+.16+.09*(i%2),.34),.030,'kunststoff',srgb('#23402b'),10) for i in range(3)]
    schreibe(b,'spaetschicht_kabine')

# ---------------------------------------------------------------- 3. Raum
LIFT=(0.,6.3);RX=7.;RY0=1.55;RY1=12.05;RH=3.6;RT_=1.34
def raum():
    b=Bau((0,0,0));r=random.Random(12);PU=srgb('#b9b5a6');SO=srgb('#2c4640');H=RH;W2=srgb('#cfcabb')
    # Boden (eigener Shader), Loch fuer den Drehteller, Grube, Linien
    kr=lambda R_,n=64:[(LIFT[0]+R_*math.cos(t),LIFT[1]+R_*math.sin(t)) for t in np.linspace(0,2*np.pi,n+1)[:-1]]
    b.poly([(-RX,RY0,0),(RX,RY0,0),(RX,RY1,0),(-RX,RY1,0)],'spaet_boden',None,[[(x,y,0) for x,y in kr(RT_+.012)]]);b.poly([(-TB,1.24,0),(TB,1.24,0),(TB,RY0,0),(-TB,RY0,0)],'spaet_boden')
    K=kr(RT_+.012);n=len(K);[b.poly([(*K[i],-.42),(*K[(i+1)%n],-.42),(*K[(i+1)%n],0),(*K[i],0)][::-1],'betonwand',srgb('#4d4c48')) for i in range(n)];b.poly([(x,y,-.42) for x,y in K],'beton',srgb('#3a3936'))
    flach(b,Polygon(kr(RT_+.10)).difference(Polygon(kr(RT_+.012))),.003,'metall_matt',(.30,.31,.32));flach(b,Polygon(kr(RT_+.24)).difference(Polygon(kr(RT_+.19))),.003,'lack_matt',GELB)
    for s in(-1,1):b.poly([(s*.62-.03,1.95,.003),(s*.62+.03,1.95,.003),(s*.62+.03,4.55,.003),(s*.62-.03,4.55,.003)],'lack_matt',GELB)
    for k in range(3):y=2.35+k*.75;flach(b,Polygon([(-.22,y),(0,y+.26),(.22,y),(.22,y+.13),(0,y+.39),(-.22,y+.13)]),.003,'lack_matt',srgb('#b98f1e'))
    warn(b,-TB-.06,TB+.06,1.40,1.54,.004)
    # Waende: unten Oelfarbe, Strich, oben verschmierter Putz; hinten Sichtbeton
    def wand(p,q,loch=(),mat='putz',c=PU,sockel=True):
        L=math.dist(p,q)
        with b.at(frame((*p,0),(q[0]-p[0],q[1]-p[1],0))):
            def st(z0,z1,m,c_,y=0.):
                x=0.
                for a,e,h in sorted(loch):
                    if h<=z0:continue
                    a>x and b.poly([(x,y,z0),(a,y,z0),(a,y,z1),(x,y,z1)],m,c_)
                    if h<z1:b.poly([(a,y,max(h,z0)),(e,y,max(h,z0)),(e,y,z1),(a,y,z1)],m,c_)
                    x=e
                x<L and b.poly([(x,y,z0),(L,y,z0),(L,y,z1),(x,y,z1)],m,c_)
            if sockel:st(0,1.22,'lack',SO,-.004);st(1.22,1.28,'lack',OR,-.004)
            st(1.28 if sockel else 0,H,mat,c);st(0,.10,'lack_matt',ANT2,-.012)
        return L
    A,B_,C_,D_=(-RX,RY0),(RX,RY0),(RX,RY1),(-RX,RY1)
    wand(D_,C_,(),'betonwand',srgb('#8f8d86'));wand(C_,B_);wand(A,D_);wand(B_,A,((RX-TB-.10,RX+TB+.10,TH+.10),))
    for s in(-1,1):                                                      # Leibung und Stahlrahmen des Tors
        x=s*TB;b.box(min(x,x+s*.12),max(x,x+s*.12),1.24,RY0+.05,0,TH+.12,'lack',RAHMEN,bev=.008)
    b.box(-TB-.12,TB+.12,1.24,RY0+.05,TH,TH+.14,'lack',RAHMEN,bev=.008)
    with b.at(T(0,RY0+.05,0,180)):
        for x0 in(-TB-.12,TB):
            for k in range(8):z=.05+k*.27;b.poly([(x0,-.002,z),(x0+.12,-.002,z+.12),(x0+.12,-.002,z+.255),(x0,-.002,z+.135)],'lack_matt',GELB)
        b.box(-1.0,1.0,-.03,0,TH+.22,TH+.52,'lack',GELB,bev=.006);b.text('AUFZUG  –  ERST HUPEN',.085,'lack_matt',ANT2,.003,'Inter-Black',z=TH+.40,y=-.03);b.text('KOPF EINZIEHEN, OLAF!',.055,'lack_matt',ANT2,.003,'Inter-Bold',z=TH+.285,y=-.03)
    # Decke: Trapezblech, Traeger, Lueftungsrohre, Kabelbahn
    b.poly([(-RX,RY0,H),(-RX,RY1,H),(RX,RY1,H),(RX,RY0,H)],'trapez',srgb('#4b4e50'))
    for y in(3.0,6.3,9.6):
        b.box(-RX,RX,y-.09,y+.09,H-.30,H-.275,'lack_matt',srgb('#59352a'));b.box(-RX,RX,y-.012,y+.012,H-.28,H,'lack_matt',srgb('#59352a'))
        for s in(-1,1):b.box(s*RX-.09,s*RX+.09,y-.09,y+.09,0,H-.30,'lack_matt',srgb('#59352a'),bev=.006);b.box(min(s*(RX-.09),s*(RX-.15)),max(s*(RX-.09),s*(RX-.15)),y-.13,y+.13,0,.03,'lack_matt',srgb('#59352a'))
    LU=(.46,.47,.48)
    def rohr_(P,R_,ringe=.9):
        b.zug(rund(P,R_*1.5,5),R_,'metall_matt',LU,18,deckel=False);P=np.array(P,float)
        for p,q in zip(P[:-1],P[1:]):
            L=np.linalg.norm(q-p);d=(q-p)/L
            for k in range(1,int(L/ringe)+1):
                m=p+d*k*ringe
                if L-k*ringe>.2:b.rohr(m-d*.02,m+d*.02,R_+.012,'metall_matt',(.40,.41,.42),18)
    rohr_([V(-6.95,10.9,3.0),V(4.6,10.9,3.0),V(5.6,10.9,3.0),V(5.6,10.9,2.55)],.19);rohr_([V(-6.2,1.6,3.05),V(-6.2,10.75,3.05)],.15)
    for y in(3.9,7.6):b.box(-6.38,-6.02,y-.18,y+.18,2.80,2.92,'metall_matt',(.40,.41,.42),bev=.008);[b.box(-6.34,-6.06,y-.15+k*.05,y-.14+k*.05,2.79,2.80,'gummi',GU) for k in range(7)]
    b.dreh([(.20,-.02),(.34,-.26),(.36,-.28),(.36,-.30),(.33,-.28)],'metall_matt',LU,20,(5.6,10.9,2.56))
    for x in(3.55,3.85):b.box(x-.006,x+.006,1.6,10.6,3.06,3.12,'metall_matt',ST)
    for k in range(26):b.box(3.55,3.85,1.8+k*.34,1.82+k*.34,3.06,3.07,'metall_matt',ST)
    for i,c in enumerate((GU,srgb('#8a2a1c'),GU,srgb('#2c5f94'),GU,srgb('#b98f1e'))):b.zug([V(3.60+i*.04+.008*math.sin(k*1.3+i),1.6+k*.6,3.085+.006*math.sin(k*2+i)) for k in range(16)],.012,'gummi',c,6)
    b.zug(rund([V(3.65,4.2,3.08),V(3.65,4.2,2.95),V(1.25,5.2,3.02),V(1.25,5.2,3.4)],.12,4),.010,'gummi',GU,6)
    for x,y in((3.7,2.4),(-6.0,5.8)):b.zug(rund([V(x,y,3.05),V(x,y,2.8),V(6.9 if x>0 else -6.9,y,2.8),V(6.9 if x>0 else -6.9,y,1.5)],.06,4),.011,'gummi',GU,6)
    # ---- Licht: Waben ueber der Buehne, Werkbankleiste, Neon, Lichterkette
    with b.at(None,'licht_arbeit'):
        s_=.52;K_={}
        for i in range(-2,3):
            for j in range(-2,2):
                cx=LIFT[0]+i*1.5*s_;cy=LIFT[1]+(j+.5+(.5 if i%2 else 0))*math.sqrt(3)*s_;E=[(round(cx+s_*math.cos(k*math.pi/3),3),round(cy+s_*math.sin(k*math.pi/3),3)) for k in range(6)]
                if abs(i)==2 and j==-2:continue
                for k in range(6):K_[tuple(sorted((E[k],E[(k+1)%6])))]=1
        for a,e in sorted(K_):p,q=V(*a,2.98),V(*e,2.98);d=unit(q-p)*.03;leucht(b,p+d,q-d,.045,.03,(1,.965,.90))
        leucht(b,(-6.55,3.3,2.12),(-6.55,8.2,2.12),.07,.03,(1,.93,.80));leucht(b,(-4.4,2.4,2.98),(-2.4,2.4,2.98),.10,.03,(1,.95,.86));leucht(b,(5.7,4.0,2.98),(5.7,7.6,2.98),.08,.03,(1,.95,.88))
    for x in(-1.3,1.3):
        for y in(5.2,7.4):b.rohr((x,y,2.99),(x,y,H),.004,'metall_matt',None,4,deckel=False)
    NO,NC,NP=srgb('#ff5a14'),srgb('#19c8e6'),srgb('#ff2d78')
    with b.at(None,'licht_neon'):
        with b.at(T(0,RY1-.09,0)):                                       # Schriftzug aus Neonroehren: Kontur der Buchstaben
            F,(w_,hh)=schrift('Spätschicht','KaushanScript-Regular',1.);k_=.44/hh
            for gg in F:
                for g_ in geoms(AF.affine_transform(gg,[k_,0,0,k_,-w_*k_/2,2.38])):
                    b.zug([V(x,0,z) for x,z in list(g_.simplify(.002).exterior.coords)[:-1]],.0085,'spaet_leucht',NO,6,zu=True)
                    for h_ in g_.interiors:b.zug([V(x,0,z) for x,z in list(h_.simplify(.002).coords)[:-1]],.0085,'spaet_leucht',NO,6,zu=True)
            neon(b,[V(-1.75+3.5*t,0,2.17+.05*math.sin(t*3.14)) for t in np.linspace(0,1,24)],NC)
        with b.at(T(RX-.08,6.0,0,-90)):neon(b,rund([V(-1.9,0,1.45),V(-1.9,0,2.65),V(1.9,0,2.65),V(1.9,0,1.45)],.18,5),NC)
        for x0,x1 in((-6.9,-2.55),(2.55,3.2)):b.zug([V(x0,RY1-.05,1.33),V(x1,RY1-.05,1.33)],.009,'spaet_leucht',NP,6)
    b.box(-2.1,2.1,RY1-.05,RY1-.02,2.02,2.98,'lack_matt',srgb('#141517'),bev=.01)
    # ---- Westwand: Werkbank mit Werkzeugwand
    with b.at(T(-RX,0,0,90)):                                            # X des Rahmens = +Y des Raums, Wand bei y=0, Raum bei -Y
        werkbank(b,3.1,8.3,-.02,0,11,.72,srgb('#3a4045'));werkzeugwand(b,3.35,8.05,1.12,2.02,5)
        with b.at(T(4.9,-.42,.90,8)):motor(b,0,.12)
        b.box(6.2,6.62,-.52,-.16,.90,.93,'metall_matt',AL,bev=.004);kolben(b,6.33,-.36,.93);kolben(b,6.50,-.30,.93,.9);zyl(b,7.0,-.34,.90,1.2);becher(b,5.75,-.55,.90,RT);tablett(b,7.65,-.38,.90,6,4)
        with b.at(T(3.75,-.52,.90,-15)):b.dreh([(.09,0),(.10,.01),(.04,.03),(.02,.05),(.018,.05)],'lack',OR,16);b.zug(rund([V(0,0,.05),V(0,.05,.34),V(0,-.10,.56)],.05,4),.009,'metall',None,6);b.dreh([(.02,.05),(.075,-.05),(.078,-.055),(.07,-.05)],'lack',OR,16,(0,-.12,.55))
        regal(b,8.75,10.25,-.03,0,2.5,.46,21,5,srgb('#59636a'))
        for k,(z,s) in enumerate(((2.62,1.),(2.62,.9),(2.62,1.05),(2.62,.86))):kolben(b,8.95+k*.33,-.24,z,s)
    drehstuhl(b,-5.55,5.1,0,RT)
    # ---- Rueckwand: Auspuffwand, Bestzeitentafel, Reifen
    with b.at(T(0,RY1,0)):
        b.box(-5.05,-2.35,-.035,0,1.50,2.72,'holz_alt',srgb('#5a4634'),bev=.006)
        [b.zug([V(x,-.03,z),V(x,-.15,z-.01),V(x,-.17,z+.025)],.006,'chrom',None,6) for z in(1.70,2.05,2.40) for x in(-4.72,-4.28,-3.42,-2.98)]
        for i in range(3):b.box(-4.95+i*1.25,-4.92+i*1.25,-.16,-.03,1.56,2.66,'lack',OR)
        with b.at(T(2.62,0,0)):                                          # Schiefertafel (Zeiten schreibt das Spiel)
            b.box(-.02,1.62,-.03,0,1.42,2.62,'holz_glatt',srgb('#6b4a2c'),bev=.008);b.box(.03,1.57,-.034,-.028,1.47,2.57,'lack_matt',srgb('#1e2a26'));b.box(.05,1.0,-.09,-.03,1.40,1.42,'holz_glatt',srgb('#6b4a2c'),bev=.004);[b.rohr((.15+k*.16,-.06,1.43),(.22+k*.16,-.065,1.43),.006,'putz',c,6) for k,c in enumerate(((.9,.9,.88),(.95,.75,.25),(.9,.9,.88)))]
        SL.poster(b,'p_kolben',.62,-5.75,1.62,-.01)
        reifen(b,-6.45,-.42,0,6,seed=5);reifen(b,-5.72,-.40,0,4,seed=6)
        b.box(-4.9,-2.5,-.62,-.05,.72,.78,'holz_glatt',srgb('#8a6338'),bev=.008);[b.box(q,q+.06,-.60,-.08,0,.72,'lack',RAHMEN) for q in(-4.86,-3.73,-2.6)];b.box(-4.8,-2.6,-.56,-.10,.18,.21,'holz_alt',srgb('#8a7355'))
        for i in range(5):kolben(b,-3.32+i*.14,-.24-.10*(i%2),.78,.9-.05*(i%3))
        for i in range(4):b.cbox(-4.5+i*.55,-.33,.21,.42,.36,.24+.04*(i%2),'kunststoff',FARB[(i*2+1)%8],bev=.012)
        b.dreh([(.0,0),(.18,0),(.18,.02),(.03,.03),(.03,.18),(.0,.18)],'metall_matt',AL,20,(-2.85,-.30,.78))
    # ---- Lackierecke NO: Rueckwand mit Farbnebel, Schiene, Folienvorhang, Tank auf Staender
    x0,y0=3.65,8.55;Bx=[(RX-.02,RY1-.02),(x0+.05,RY1-.02),(RX-.02,y0)]
    b.box(x0,RX,y0-.02,y0+.02,2.60,2.64,'metall',ST);b.box(x0-.02,x0+.02,y0,RY1,2.60,2.64,'metall',ST)
    for p in((x0,y0),(x0,10.3)):b.rohr((*p,2.64),(*p,H),.010,'metall',None,6)
    vorhang(b,(x0,9.35),(x0,RY1-.05),.04,2.58,falten=11,seed=2);vorhang(b,(5.0,y0),(RX-.05,y0),.04,2.58,falten=8,seed=3);vorhang(b,(x0+.02,y0),(x0+.34,y0),.04,2.58,falten=4,tiefe=.07,seed=4)
    b.poly([(x0+.1,RY1-.012,.12),(RX-.02,RY1-.012,.12),(RX-.02,RY1-.012,2.5),(x0+.1,RY1-.012,2.5)],'stoff',srgb('#d8d6cd'));b.poly([(RX-.012,RY1,.12),(RX-.012,y0+.1,.12),(RX-.012,y0+.1,2.5),(RX-.012,RY1,2.5)],'stoff',srgb('#d8d6cd'))
    for k in range(26):
        q=random.Random(50+k);x,z,R_=q.uniform(x0+.6,RX-.5),q.uniform(.7,1.9),q.uniform(.07,.26);c=FARB[q.randrange(8)];P=[(x+R_*q.uniform(.7,1.2)*math.cos(t),RY1-.0135-k*.0002,z+R_*q.uniform(.7,1.2)*math.sin(t)) for t in np.linspace(0,6.283,15)[:-1]];b.poly(P,'lack_matt',tuple(.55*u+.45*v for u,v in zip(c,srgb('#d8d6cd'))))
    flach(b,sbox(x0+.15,y0+.15,RX-.1,RY1-.1),.004,'stoff',srgb('#b9b6ab'))
    with b.at(T(5.45,10.35,0,20)):
        [b.rohr((s*.30,t*.28,0),(s*.10,t*.12,.95),.013,'lack',ANT,6) for s in(-1,1) for t in(-1,1)];b.rohr((-.12,-.14,.95),(-.12,.14,.95),.010,'lack',ANT,6);b.rohr((.12,-.14,.95),(.12,.14,.95),.010,'lack',ANT,6)
        Z=[(.985,.055,.80,.86),(.95,.105,.735,.905),(.86,.128,.70,.935),(.74,.130,.695,.930),(.62,.118,.695,.895),(.52,.09,.70,.85),(.475,.05,.72,.80)];S_=np.array([oval(x,y,u,o,18,2.7) for x,y,u,o in Z])-V(.72,0,.80);loft(b,S_+V(0,0,1.08),'lack',srgb('#c8431a'))
    with b.at(T(4.35,11.55,0)):b.box(-.40,.40,-.22,.22,.0,.82,'lack',srgb('#59636a'),bev=.01);[SL.dose(b,-.30+.12*i,-.08+.13*(i%2),.82,FARB[(i*3+1)%8]) for i in range(6)];b.zug(rund([V(.25,-.10,.90),V(.25,-.16,1.02),V(.12,-.22,1.04)],.02,3),.012,'metall',None,8);b.dreh([(.035,0),(.045,.09),(.045,.10),(0,.10)],'metall',None,14,(.25,-.10,.84))
    # ---- Ostwand: Rollenpruefstand
    pruefstand(b,T(5.55,4.75,0,90))
    with b.at(T(RX,0,0,-90)):                                            # Rahmen: X = -Y des Raums
        tafel(b,'ws_dyno',-6.85,-5.15,1.80,2.28,-.02,'schilder');b.box(-6.9,-5.1,-.018,0,1.76,2.32,'lack',ANT)
        SL.poster(b,'p_nacht',.60,-3.55,1.45,-.01);b.box(-8.3,-7.75,-.10,0,1.1,1.9,'lack',srgb('#8d9494'),bev=.01);b.box(-8.2,-7.85,-.106,-.10,1.45,1.8,'lack_matt',srgb('#c8b060'));[b.box(-8.18+k*.09,-8.13+k*.09,-.112,-.10,1.2,1.32,'kunststoff',ANT) for k in range(4)]
    # ---- Sitzecke SO: Autositze, Tisch aus Reifen und Glas, Kuehlschrank, Lichterkette
    with b.at(T(5.15,2.25,0,180)):
        palette(b,0,0,0,0,1)
        for s in(-.29,.29):autositz(b,s,.02,.122,0,srgb('#7a2018') if s<0 else srgb('#23425a'))
    with b.at(T(3.75,2.55,0,146)):palette(b,0,.0,0,90,1);autositz(b,0,0,.122,0,srgb('#6d5a2a'))
    reifen(b,4.75,3.45,0,3,.29,.10,seed=9);b.dreh([(.0,0),(.39,0),(.40,.006),(.40,.022),(.39,.028),(0,.028)],'holz_glatt',srgb('#8a6338'),32,(4.75,3.45,.35))
    tablett(b,4.62,3.42,.378,25,2);becher(b,5.0,3.55,.378,srgb('#2f6f9e'));becher(b,4.95,3.30,.378,GELB,.10,False)
    with b.at(T(6.62,3.35,0,-90)):b.box(-.28,.28,-.28,.30,.03,1.42,'lack',srgb('#7fae93'),bev=.05);b.box(-.275,.275,-.315,-.285,.05,1.02,'lack',srgb('#86b59a'),bev=.03);b.box(-.275,.275,-.315,-.285,1.04,1.40,'lack',srgb('#86b59a'),bev=.03);[b.zug([V(-.21,-.318,z),V(-.21,-.35,z+.02),V(-.21,-.35,z+.14),V(-.21,-.318,z+.16)],.009,'chrom',None,6) for z in(.80,1.08)];b.text('Jessi ihr Eis',.030,'lack_matt',srgb('#8a1a14'),.002,'KaushanScript-Regular',z=1.28,y=-.315);tablett(b,0,.02,1.42,5,8)
    with b.at(None,'licht_warm'):
        for p0,p1,dq in((V(3.0,1.62,2.75),V(6.9,1.62,2.85),.26),(V(6.9,1.62,2.85),V(6.9,4.3,2.9),.24)):
            P=[p0+(p1-p0)*t-V(0,0,dq*4*t*(1-t)) for t in np.linspace(0,1,25)];b.zug(P,.005,'gummi',GU,4,deckel=False)
            for i in range(1,25,2):b.rohr(P[i],P[i]-V(0,0,.05),.011,'gummi',GU,6,deckel=False);b.dreh([(.0,-.045),(.022,-.03),(.027,-.005),(.012,.03)],'spaet_leucht',srgb('#ffa848'),8,P[i]-V(0,0,.075))
    # ---- Vorderwand: Spinde, Fritteuse, Durchreiche, Stechuhr
    with b.at(T(0,RY0,0,180)):                                           # X des Rahmens = -X des Raums
        spind(b,2.05,-.02,0,4);fritteuse(b,4.75,-.42,0);SL.poster(b,'p_gemisch',.58,4.75,1.55,-.01)
        for i,c in enumerate((srgb('#2c5f94'),srgb('#1b5b3c'))):fass(b,5.75,-.42-i*.68,0,c,'hd_oel',(-20,30)[i])
        kanne(b,6.35,-.35,0);kanne(b,6.42,-.62,0,srgb('#2f6f9e'))
        b.box(-2.55,-1.75,-.05,0,1.05,1.75,'metall_matt',(.5,.51,.52),bev=.008);b.box(-2.47,-1.83,-.055,-.04,1.12,1.68,'lack_matt',ANT2);b.box(-2.55,-1.75,-.34,-.0,1.02,1.05,'metall_matt',(.55,.56,.57),bev=.006);tablett(b,-2.15,-.18,1.05,3,6);b.box(-2.55,-1.75,-.03,0,1.80,1.98,'lack',RT,bev=.005);b.text('KÜCHE OBEN',.06,'lack_matt',CR,.002,'Inter-Black',x=-2.15,z=1.865,y=-.03);b.text('klingeln = Pommes',.035,'lack_matt',CR,.002,'Inter-Bold',x=-2.15,z=1.81,y=-.03)
        b.box(1.60,1.86,-.12,0,1.30,1.68,'lack',srgb('#59636a'),bev=.012)
        with b.at(T(1.73,-.121,1.55,0,90)):b.dreh([(0,0),(.085,0),(.085,.006),(0,.006)],'putz',srgb('#e8e4d8'),24)
        b.rohr((1.73,-.129,1.55),(1.73,-.129,1.61),.003,'lack_matt',ANT2,4);b.rohr((1.73,-.129,1.55),(1.765,-.129,1.535),.003,'lack_matt',ANT2,4);b.box(1.66,1.80,-.126,-.118,1.34,1.40,'gummi',GU)
        b.text('Leiser. Oben essen Leute.',.052,'lack_matt',CR,.002,'KaushanScript-Regular',x=2.85,z=2.10,y=-.002)
    # ---- Frei im Raum: Werkzeugwagen, Motor auf Staender, Strahler, Hocker, Kabeltrommel, Schlauch
    kasten(b,-2.75,7.75,0,62,RT);kasten(b,2.55,8.35,0,-35,srgb('#234e7c'));becher(b,2.45,8.30,.95,srgb('#1b5b3c'))
    with b.at(T(-3.35,3.95,0,25)):[b.rohr((s*.25,t*.25,0),(s*.12,t*.12,.62),.018,'lack',OR,6) for s in(-1,1) for t in(-1,1)];b.cbox(0,0,.60,.42,.36,.03,'lack',ANT,bev=.006);motor(b,0,.75)
    stativ(b,2.35,4.25,0,1.55,150);b.dreh([(.17,.40),(.18,.42),(.175,.46),(0,.47)],'leder',GU,18,(-1.95,5.1,0));[b.rohr((-1.95+.05*math.cos(a),5.1+.05*math.sin(a),.40),(-1.95+.20*math.cos(a),5.1+.20*math.sin(a),0),.012,'chrom',None,6) for a in np.arange(4)*1.571+.4]
    b.zug(rund([V(1.25,8.9,H-.3),V(1.25,8.9,2.35)],.1,4),.012,'gummi',srgb('#1b3f8a'),8);b.zug([V(1.25+.07*math.cos(t),8.9+.07*math.sin(t),2.35-.030*t) for t in np.linspace(0,25,120)],.007,'gummi',srgb('#1b3f8a'),6);b.rohr((1.32,8.9,1.60),(1.34,8.9,1.48),.013,'metall',None,8)
    # ---- Rund um die Buehne: Gummimatten, Auffangwanne, Rangierheber, Motorkran, Schlauchtrommel, Vorderrad, Altoel
    for sx in(-1,1):
        with b.at(T(sx*2.02,6.3,0)):
            b.box(-.33,.33,-.95,.95,0,.012,'gummi',srgb('#1d1f21'),bev=.006);[b.box(-.29,.29,q,q+.022,.012,.0155,'gummi',srgb('#26292b')) for q in np.arange(-.90,.90,.075)]
    with b.at(T(1.72,8.72,0,18)):
        b.dreh([(0,.012),(.175,.012),(.200,.075),(.212,.078),(.212,.070),(.188,0),(0,0)],'kunststoff',srgb('#23262a'),28);flach(b,Point(0,0).buffer(.181,24),.034,'glas',srgb('#0d0a07'));kanne(b,.36,.05,0,srgb('#2f6f9e'))
    with b.at(T(-2.52,9.35,0,-28)):                                      # Rangierheber
        for y in(-.10,.10):b.box(-.30,.26,y-.012,y+.012,.05,.115,'lack',RT,bev=.005)
        for x in(-.26,.22):[b.rohr((x,y-.020,.045),(x,y+.020,.045),.040,'metall',None,16) for y in(-.12,.12)]
        b.rohr((.14,0,.08),(-.12,0,.19),.024,'chrom',None,12);b.box(-.17,-.07,-.05,.05,.19,.205,'gummi',GU,bev=.006);b.rohr((.22,0,.11),(.86,0,.82),.013,'metall',None,8);b.rohr((.74,0,.687),(.86,0,.82),.019,'gummi',GU,10)
    with b.at(T(-1.55,10.35,0,8)):                                       # Motorkran mit haengendem Motor
        for y in(-.34,.34):b.rohr((-.55,y*.55,.07),(.62,y,.07),.032,'lack',srgb('#d9a013'),10);[b.rohr((x,(y*.55 if x<0 else y)-.022,.045),(x,(y*.55 if x<0 else y)+.022,.045),.045,'gummi',GU,14) for x in(-.55,.62)]
        b.rohr((-.55,-.20,.07),(-.55,.20,.07),.032,'lack',srgb('#d9a013'),10);b.box(-.585,-.515,-.035,.035,.07,1.62,'lack',srgb('#d9a013'),bev=.006);b.box(-.60,.52,-.030,.030,1.60,1.665,'lack',srgb('#d9a013'),bev=.006);b.rohr((-.52,0,.55),(-.16,0,1.12),.027,'lack',ANT,12);b.rohr((-.16,0,1.12),(.02,0,1.60),.016,'chrom',None,12)
        b.rohr((-.52,0,.52),(-.86,0,.98),.012,'metall',None,8);[b.dreh([(.013,-.004),(.017,0),(.013,.004),(.009,0),(.013,-.004)],'metall',None,8,(.48,0,1.58-.034*k)) for k in range(13)];b.zug([V(.48,0,1.14),V(.48,0,1.09),V(.505,0,1.07),V(.50,0,1.04)],.006,'chrom',None,6)
        for x,y in((-.12,0),(.10,0)):b.rohr((.48,0,1.05),(.48+x,y,.88),.004,'metall',None,5)
        with b.at(T(.48,0,0)):motor(b,0,.72)
    with b.at(T(RX,0,0,-90)):                                            # Schlauchtrommel an der Ostwand
        with b.at(T(-7.42,-.17,1.32,0,90)):
            for z in(-.075,.075):b.dreh([(.0,z-.004),(.20,z-.004),(.205,z),(.20,z+.004),(0,z+.004)],'lack',OR,32)
            for k in range(5):b.zug([V((.105+.018*(k%2))*math.cos(t),(.105+.018*(k%2))*math.sin(t),-.055+k*.027) for t in np.linspace(0,6.283,28)],.0125,'gummi',srgb('#1b3f8a'),6)
        b.box(-7.47,-7.37,-.27,0,1.28,1.36,'metall',None,bev=.006);b.zug(rund([V(-7.30,-.17,1.32),V(-7.28,-.17,.62),V(-7.36,-.20,.40)],.10,5),.012,'gummi',srgb('#1b3f8a'),8)
    with b.at(T(-.95,RY1-.26,0,0)):b.cbox(0,0,0,.62,.34,.26,'holz_alt',srgb('#8a7355'),bev=.006);b.cbox(.02,.0,.26,.20,.26,.05,'gummi',GU,bev=.008)        # Kiste unterm Projekt-Moped
    with b.at(T(2.05,RY1-.40,0,0)):b.cbox(0,0,0,.36,.36,.30,'kunststoff',srgb('#2c5f94'),bev=.012);[b.box(-.15+.09*k,-.09+.09*k,-.15,.12,.28,.335+.012*(k%2),'stoff',(srgb('#a83428'),srgb('#cfc7b4'),srgb('#4d6072'))[k%3],bev=.012) for k in range(4)]        # Putzlappen
    # Lichter (Gruppen: arbeit, neon, warm, folie)
    b.licht((0,6.3,2.9),'#fff1dc',6.2,5.2,'spot',(0,6.3,0),66,'arbeit',schatten=True)
    for x,y in((-3.6,4.2),(-3.4,8.6),(3.4,7.4),(2.9,3.4)):b.licht((x,y,2.55),'#ffeedd',5.6,1.25,name='arbeit')
    b.licht((-6.05,5.7,1.95),'#ffe2b8',3.6,1.5,name='arbeit')
    b.licht((0,11.35,2.45),'#ff6a28',6.5,2.6,name='neon');b.licht((6.2,6.0,2.15),'#28c8e8',5.0,1.9,name='neon');b.licht((-4.7,11.3,1.2),'#ff3c82',3.6,.9,name='neon')
    b.licht((5.0,2.6,2.15),'#ffae58',4.6,1.7,name='warm');b.licht((5.4,10.2,2.35),'#fff6e8',3.4,1.5,name='folie')
    b.extra['sonde']=[0,1.8,-6.8,14.0,3.6,10.5,0]
    # Kollision (Ebene 2 Moebel und Waende, Ebene 1 Boden)
    for a in((-RX-.3,-RX,1.2,RY1),(RX,RX+.3,1.2,RY1),(-RX,RX,RY1,RY1+.3),(-RX,-TB,1.24,RY0),(TB,RX,1.24,RY0)):kol(b,*a,0,H)
    kol(b,-RX,RX,1.2,RY1,H,H+.3);kol(b,-RX,-RX+.76,3.1,8.3,0,2.1);kol(b,-RX,-RX+.5,8.7,10.3,0,2.6);kol(b,-RX,-2.4,RY1-.75,RY1,0,1.0);kol(b,4.6,RX,4.0,7.9,0,1.3);kol(b,3.3,6.4,1.6,2.9,0,1.0);kol(b,6.3,RX,3.0,3.7,0,1.45);kol(b,-3.7,-2.0,RY0,2.06,0,1.9);kol(b,-6.4,-4.2,RY0,2.4,0,1.2);kol(b,4.35,5.15,3.05,3.85,0,.4);kol(b,-3.15,-2.35,7.35,8.15,0,1.);kol(b,2.15,2.95,7.95,8.75,0,1.);kol(b,-3.6,-3.1,3.7,4.2,0,1.);kol(b,-2.2,-.85,9.95,10.72,0,1.7);kol(b,-1.35,2.3,10.95,RY1,0,1.05);kol(b,-2.8,-2.25,9.1,9.6,0,.3);kol(b,1.5,2.25,8.5,8.95,0,.3)
    with b.at(None,'kol_concrete'):b.poly([(-RX,1.22,0),(RX,1.22,0),(RX,RY1,0),(-RX,RY1,0)],'k')
    boden_ao(b)
    schreibe(b,'spaetschicht_raum')

def boden_ao(b,W=1024):
    """Kontaktschatten des Bodens: Grundrisse aller Moebel nach Hoehe gestaffelt, weich gezeichnet -> spaetschicht_ao.png (Bereich 14 x 10,5 m)"""
    from PIL import Image,ImageDraw,ImageFilter
    from wz_lib import OUT
    px=W/14.;Hh=int(round((RY1-1.5)*px));E=[(.0,.10,.030,.55),(.0,.35,.09,.50),(.10,.90,.24,.42),(.5,1.6,.46,.26)];ges=np.ones((Hh,W))
    for z0,z1,rad,st in E:
        im=Image.new('L',(W,Hh),0);d=ImageDraw.Draw(im)
        for (t,m),L in b.d.items():
            if t.startswith(('kol','licht')) or m in('spaet_boden','folie'):continue
            for P,N,U,C,F in L:
                q=P[F];lo,hi=q[:,:,2].min(1),q[:,:,2].max(1);ok=(hi>max(z0,.014))&(lo<z1)&(np.ptp(q[:,:,0],axis=1)<3)&(np.ptp(q[:,:,1],axis=1)<3)
                for a in q[ok][:,:,:2]:d.polygon([((x+7)*px,(RY1-y)*px) for x,y in a],fill=255)
        r=np.asarray(im.filter(ImageFilter.GaussianBlur(rad*px)),float)/255;ges*=1-st*np.clip(r*1.15,0,1)
    Image.fromarray((np.clip(ges,0,1)*255).astype(np.uint8)).save(f'{OUT}/spaetschicht_ao.png',optimize=True);print('AO',W,Hh,round(float(ges.mean()),3))

# ---------------------------------------------------------------- 4. Bewegliche Teile (jeder Knoten um seinen eigenen Nullpunkt)
def teile():
    b=Bau((0,0,0));w=TB+.012;hL=.0896
    with b.at(None,'lamelle'):                                           # -Y aussen (weiss, verwittert), +Y innen (Stahl)
        pr=[(0,0.),(-.007,.018),(-.009,.045),(-.007,.072),(0,.0885)]
        for (a,z0),(e,z1) in zip(pr[:-1],pr[1:]):b.poly([(-w,a-.004,z0),(w,a-.004,z0),(w,e-.004,z1),(-w,e-.004,z1)],'lack_matt',srgb('#bdbcb4'));b.poly([(w,-a*.6+.004,z0),(-w,-a*.6+.004,z0),(-w,-e*.6+.004,z1),(w,-e*.6+.004,z1)],'metall_matt',(.36,.37,.38))
        b.box(-w,w,-.004,.004,.0885,hL,'gummi',GU)
    with b.at(None,'schwelle'):b.box(-w,w,-.016,.016,-.012,.045,'lack_matt',srgb('#8d8f8c'),bev=.004);b.box(-w,w,-.010,.010,-.022,-.012,'gummi',GU);b.box(-.09,.09,-.026,-.016,.008,.030,'lack_matt',ANT,bev=.003)
    kr=lambda R_,n=64:[(R_*math.cos(t),R_*math.sin(t)) for t in np.linspace(0,2*np.pi,n+1)[:-1]];RR=RT_-.004;bx,by=.345,1.13;loch=sbox(-bx,-by,bx,by)
    with b.at(None,'teller'):
        flach(b,Polygon(kr(RR)).difference(loch),.002,'metall_matt',(.27,.28,.29))
        for i in range(33):
            for k in range(33):
                x=-RR+.04+i*.0815;y=-RR+.04+k*.0815;p=Polygon([(x-.024,y),(x,y-.008),(x+.024,y),(x,y+.008)]);p=AF.rotate(p,45 if (i+k)%2 else -45)
                if math.hypot(x,y)<RR-.10 and not loch.buffer(.04).contains(Point(x,y)):flach(b,p,.0042,'metall',(.42,.43,.44))
        flach(b,loch.buffer(.045,join_style=2).difference(loch),.0045,'lack_matt',GELB)
        for a in((-bx,-by,bx,-by),(bx,-by,bx,by),(bx,by,-bx,by),(-bx,by,-bx,-by)):b.poly([(a[0],a[1],.002),(a[2],a[3],.002),(a[2],a[3],-.36),(a[0],a[1],-.36)],'metall_matt',(.12,.125,.13))
        b.poly([(-bx,-by,-.36),(bx,-by,-.36),(bx,by,-.36),(-bx,by,-.36)],'metall_matt',(.10,.10,.105));[b.box(s*.22-.025,s*.22+.025,-by+.1,by-.1,-.36,-.33,'lack',OR) for s in(-1,1)];b.rohr((0,-.55,-.30),(0,.25,-.22),.032,'metall',AL,12)
        for t in range(0,360,45):b.rohr((1.25*math.cos(math.radians(t+22)),1.25*math.sin(math.radians(t+22)),.002),(1.25*math.cos(math.radians(t+22)),1.25*math.sin(math.radians(t+22)),.006),.014,'chrom',None,10)
    with b.at(None,'tisch'):                                             # Oberkante z = 0
        tx,ty=bx-.012,by-.012;b.box(-tx,tx,-ty,ty,-.055,0,'lack',srgb('#23272b'),bev=.004);b.box(-tx-.0,tx+.0,-ty,ty,-.075,-.055,'lack',OR)
        for i in range(26):b.box(-tx+.05,tx-.05,-ty+.06+i*.084,-ty+.085+i*.084,0,.0035,'gummi',srgb('#1b1c1d'))
        for s in(-1,1):b.box(s*(tx-.022)-.010,s*(tx-.022)+.010,-ty+.02,ty-.02,0,.004,'lack_matt',GELB)
    with b.at(None,'arm'):b.box(-.014,.014,-.62,.62,-.024,.024,'lack',OR,bev=.005);[b.rohr((-.022,y,0),(.022,y,0),.020,'metall',AL,12) for y in(-.60,0,.60)]
    with b.at(None,'klemme'):                                            # Vorderradwippe, Z=0 Oberkante Tisch, Rad kommt aus -Y
        for s in(-1,1):b.box(min(s*.045,s*.065),max(s*.045,s*.065),-.10,.10,0,.30,'lack',OR,bev=.006);b.box(min(s*.045,s*.20),max(s*.045,s*.20),.02,.05,0,.03,'lack',OR)
        b.box(-.065,.065,.085,.10,.02,.28,'lack',OR,bev=.004);b.rohr((-.10,.0,.24),(.10,.0,.24),.010,'chrom',None,8);b.dreh([(.022,0),(.022,.03),(0,.034)],'kunststoff',GU,10,(.115,0,.225))
    with b.at(None,'lampe'):b.dreh([(.027,0),(.027,.004),(.016,.010),(0,.012)],'spaet_leucht',(1,1,1),18)
    with b.at(None,'drehlicht'):b.dreh([(.055,0),(.060,.012),(.060,.02)],'lack_matt',ANT,18);b.dreh([(.045,.02),(.047,.07),(.035,.095),(0,.105)],'spaet_leucht',srgb('#ff8a14'),18)
    schreibe(b,'spaetschicht_teile')

# ---------------------------------------------------------------- 5. Klaenge (selbst berechnet, keine Fremdaufnahmen)
def klaenge():
    """spaetschicht_{tor,aufzug,klack,raum,kette}.wav: Rolltor, Fahrgeraeusch (Schleife), Riegel, Raumton (Schleife), Hebebuehne (Schleife)"""
    import wave
    from scipy.signal import butter,sosfilt
    fs=32000;rg=np.random.default_rng(4);R_=lambda n:rg.standard_normal(n)
    def band(x,a,e):return sosfilt(butter(2,[a,e],'band',fs=fs,output='sos'),x)
    def tief(x,e):return sosfilt(butter(2,e,'low',fs=fs,output='sos'),x)
    def raus(n,x,spitze=.8):
        x=np.asarray(x);x=np.tanh(x/np.abs(x).max()*1.3);x=x/np.abs(x).max()*spitze
        with wave.open(f'{OUT}/spaetschicht_{n}.wav','wb') as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(fs);f.writeframes((x*32767).astype('<i2').tobytes())
        print('spaetschicht_%s.wav %.1f s'%(n,len(x)/fs))
    def schleife(x,m=.25):k=int(m*fs);r=np.linspace(0,1,k);y=x[:-k].copy();y[:k]=y[:k]*np.sqrt(r)+x[-k:]*np.sqrt(1-r);return y
    def schlag(f0,ab,n,ger=.4):t=np.arange(n)/fs;return sum(np.sin(2*np.pi*f0*k*t*(1+.002*k))*np.exp(-t*ab*(1+.5*i))/(i+1) for i,k in enumerate((1,1.52,2.13,2.9,4.2)))+ger*band(R_(n),300,6000)*np.exp(-t*ab*3)
    L=int(2.1*fs);t=np.arange(L)/fs;x=.35*band(R_(L),180,2600)*(.6+.4*np.sin(2*np.pi*11.5*t))
    for i in range(24):p=int((.05+i*.082+rg.uniform(-.008,.008))*fs);n=min(int(.10*fs),L-p);x[p:p+n]+=schlag(rg.uniform(230,330),55,n,1.2)*rg.uniform(.7,1.2)
    x+=.25*np.sin(2*np.pi*98*t+1.5*np.sin(2*np.pi*3*t));e=np.minimum(1,t/.06)*np.minimum(1,(2.1-t)/.12);x*=e;n=int(.35*fs);x[-n:]+=1.4*schlag(74,14,n,1.5);raus('tor',x)
    L=int(4.25*fs);t=np.arange(L)/fs;x=.55*np.sin(2*np.pi*49*t)+.30*np.sin(2*np.pi*98.0*t+.4)+.16*np.sin(2*np.pi*147*t)+.10*np.sin(2*np.pi*392*t)*(1+.3*np.sin(2*np.pi*5*t))+.9*tief(R_(L),160)*2+.10*band(R_(L),700,3000)*(1+.6*np.sin(2*np.pi*2.5*t))
    for q in np.arange(.3,4.0,.92):p=int(q*fs);n=min(int(.16*fs),L-p);x[p:p+n]+=.5*schlag(120,34,n,.8)
    raus('aufzug',schleife(x),.6)
    n=int(.7*fs);x=schlag(66,11,n,2.2);p=int(.09*fs);x[p:]+=.8*schlag(410,24,n-p,1.0);raus('klack',x)
    L=int(6.25*fs);t=np.arange(L)/fs;raus('raum',schleife(.5*np.sin(2*np.pi*50*t)+.35*np.sin(2*np.pi*100*t)+.12*np.sin(2*np.pi*300*t)+1.6*tief(R_(L),240)+.10*band(R_(L),2000,5000)*(1+.5*np.sin(2*np.pi*.32*t))),.35)
    L=int(2.25*fs);t=np.arange(L)/fs;raus('kette',schleife(.5*np.sin(2*np.pi*120*t)+.3*np.sin(2*np.pi*241*t)+.5*band(R_(L),350,1800)*(1+.8*np.sign(np.sin(2*np.pi*9*t)))),.45)

if __name__=='__main__':
    for n in(sys.argv[1:] or ['schuppen','kabine','raum','teile','klaenge']):globals()[n]()
