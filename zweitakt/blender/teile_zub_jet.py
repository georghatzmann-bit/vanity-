#!/usr/bin/env python3
"""Zubehoer fuer die Peugeot Jetforce, Teil 1: Auspuffe. Masse in mm, x rechts, y vorn, z oben. Alle beginnen am Punkt flansch (Schelle unter dem Trittbrett) und haengen an der Triebsatzschwinge."""
from teile_zub_lib import *
from moped_auspuff import Bahn,rohr as rohrb,schelle,nieten,schrift,muendung,blech as lochblech,wickel
from scipy.interpolate import PchipInterpolator
wig=raupe
# ---------------------------------------------------------------- Birne entlang des belegten Verlaufs (Vorlage: Rennauspuff am Moped)
FL=V3([159.8,-330.8,189.1])
AW=[V3([157,-250,196.3]),V3([160,-338,189]),V3([158,-403,200]),V3([160,-489,224]),V3([161,-586,262]),V3([161,-686,322]),V3([163,-756,373]),V3([165,-812,415]),V3([172,-843,446]),V3([180,-840,472]),V3([185,-806,461]),V3([186,-764,441])]
class Birne:
    def __init__(s,weg,prof):
        s.b=Bahn(weg,glatt=9);s.s0=float(s.b.weg(V3([FL]))[0]);L=s.b.l;s.L=L;q=[(s.s0+(L-s.s0)*a,r) for a,r in prof];s.q=q;s.f=PchipInterpolator([a for a,_ in q],[r for _,r in q])
    def x(s,a):return s.s0+(s.L-s.s0)*a
    def r(s,x):return float(s.f(np.clip(x,s.q[0][0],s.q[-1][0])))
    def stueck(s,a,b,n=30,ds=20.):
        f=np.linspace(a,b,max(2,int((b-a)/4)+1));x=[f[0]];d=s.b.d(f[0])
        for q in f[1:-1]:                                                       # dicht nur, wo es sich biegt
            e=s.b.d(q)
            if q-x[-1]>=ds or math.degrees(math.acos(min(1.,float(d@e))))>7.5:x.append(q);d=e
        x.append(f[-1]);return tube(V3([s.b.p(t) for t in x]),[s.r(t) for t in x],n,caps='flat',exakt=True)
    def koerper(s,p,schnitte,m,mask=None,nm='edelstahl',nk=1.,nb=None,n=30):
        """Kegelringe mit Rundnaehten"""
        X=[s.x(a) for a in schnitte]
        for a,b in zip(X[:-1],X[1:]):p.add(s.stueck(a-.6,b,n),m,mask(a,b) if callable(mask) else mask)
        for a in X[1:-1]:p.add(wig(s.b,a,s.r(a)+.15,nk),nm,nb)
        return p
    def flansch(s,p,m='edelstahl'):
        """Steckmuffe mit Bandschelle am Kruemmer"""
        a=s.s0;p.add(rohrb(s.b,[(a-22,17.6),(a-20,20.4),(a+4,20.4),(a+8,18.4)],30,8,None),m);p+=schelle(s.b,a-10,20.4,12,'edelstahl',winkel=200);return p
def halter(p,q,m='edelstahl',platte=True):
    """Halteblech zur Motorflanke (Augen am Triebsatz bei y -436/-566) mit Gummilager"""
    p+=seite([(-428,366),(-574,372),(-578,350),(-516,346),(-510,264),(-488,264),(-486,346),(-428,340)],118,122,m,.8,[6,6,6,12,6,6,12,6]) if platte else P()
    p.add(tube([(100,-434,350),(118,-434,350)],9,16),'stahl');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-436,353));return p
def topf(p,a,e,R,m,vorn='gefraest',hinten='gefraest',b=.02,vl=22.,hl=16.,spitz=0.,form=1.):
    """runder Endtopf von a (Einlass) nach e (Auslass). Rueckgabe: (Achse, Laenge, Drehung)"""
    a,e=V3(a,float),V3(e,float);M,d,L=achse(a,e)
    pr=[(R,vl-2)]+[(R,t) for t in np.linspace(vl+20,L-hl-20,6)]+[(R,L-hl+2)];p.add(rev(pr,56).xf(M,a),m,b)
    p.add(rev([(0,0),(19,0),(R-8.5,1),(R-3,4),(R+.2,9),(R+1.3,11),(R+1.3,vl),(R-.5,vl+.3)],56).xf(M,a),vorn);p.add(rev([(R-.5,L-hl-.3),(R+1.3,L-hl),(R+1.3,L-6),(R+.2,L-4),(R-4,L-1),(R-11,L),(15.5,L)],56).xf(M,a),hinten);return d,L,M
def auslass(p,a,d,L,M,r=13.,vor=22.,m='edelstahl',dunkel=60):
    p.add(rev([(r+3,L-1),(r,L+.5),(r,L+vor-1),(r-.8,L+vor),(r-1.8,L+vor-1),(r-1.9,L-dunkel)],30).xf(M,a),m,.25);p.add(rev([(0,L-dunkel),(r-1.8,L-dunkel)],24).xf(M,a),'gummi');return a+d*(L+vor)
def nietring(p,a,M,R,z,n=16,m='alu',r=2.6):
    for i in range(n):t=2*math.pi*(i+.5)/n;p.add(rev([(r,0),(r*.86,.8),(r*.45,1.3),(0,1.4)],10).xf(M@aim((math.cos(t),math.sin(t),0)),a+M@V3([R*math.cos(t),R*math.sin(t),z])),m)
# ---------------------------------------------------------------- 0 Serie: grosser schwarzer Kasten mit Hitzeschutz
@teil('auspuff','jt_aus_stock','jet')
def _(B):
    b=Bahn([V3([157,-250,196.3]),V3([160,-338,189]),V3([163,-380,190]),V3([166,-430,205]),V3([168,-470,226])],glatt=6);s0=float(b.weg(V3([FL]))[0]);p=P()
    p.add(rohrb(b,[(s0-22,17.6),(s0-20,20),(s0+6,20),(s0+10,16.5),(b.l-26,16.5),(b.l,22)],26,10,None),'schwarz',dict(b=.3,oel=.4));p+=schelle(b,s0-10,20,12,'stahl',winkel=200)
    a,e=V3([170,-462,222]),V3([174,-822,398]);M,d,L=achse(a,e)
    ov=lambda k,z:(np.stack([44*k*np.sign(np.cos(t))*abs(np.cos(t))**.86,56*k*np.sign(np.sin(t))*abs(np.sin(t))**.86,np.full(56,z)],1) for t in[np.linspace(0,2*math.pi,57)[:-1]]).__next__()
    pr=[(.0,-10),(.34,-10),(.40,-8),(.62,6),(.86,26),(.96,44),(1,62)]+[(1,z) for z in np.linspace(90,L-70,7)]+[(1,L-52),(.985,L-30),(.92,L-14),(.80,L-5),(.62,L),(0,L)]
    p.add(mantel(ov,pr,M,a),'schwarz',dict(b=.25,oel=.2))
    for z in(58,L-54):                                                                                                        # Falze der Mantelbleche
        p.add(mantel(ov,[(1+k/50,z+w) for k,w in((-.02,-4),(1.3,-3),(1.7,0),(1.3,3),(-.02,4))],M,a),'schwarz',dict(b=.4,oel=.1))
    # Hitzeschutzblech aussen: gewoelbt, mit Langloechern und drei Schrauben
    def auf(x,y,h):w=y/52;return (np.stack([44*np.cos(w)**.9+7+h,(63+h)*np.sin(w),x+L*.5+4],1))@M.T+a
    q=[(-128,-26),(-116,-34),(110,-36),(132,-22),(140,8),(126,32),(90,36),(-104,32),(-128,16)];p.add(formblech(fillet(q,12,40,True),[rr(30,7,3.4,(x,y)) for x in(-86,-46,-6,34,74) for y in(-15,0,15)],auf,1.4,(300,7)),'edelstahl',dict(b=.12,oel=.1))
    for x,y in((-112,0),(112,-2),(0,28)):
        w=y/52;c=V3([44*math.cos(w)**.9+1,57*math.sin(w),L*.5+4+x]);n=unit(V3([math.cos(w)/44,math.sin(w)/56,0]));p.add(tube([c-n*3,c+n*7],6,14).xf(M,a),'stahl');p+=bolt(6,typ='inbus').xf(M@aim(n),a+M@(c+n*8.4))
    # Auslass hinten: kurzes gebogenes Rohr nach aussen unten
    t=a+d*L;c=Bahn([t-d*14+V3([4,0,-6]),t+d*10+V3([6,0,-6]),t+d*24+V3([14,0,-14]),t+d*30+V3([26,0,-30])],glatt=4);p.add(rohrb(c,[(0,11.5),(c.l,11.5)],24,5,None),'schwarz',dict(b=.35,oel=.3));p.add(rohrb(c,[(c.l-26,10.2),(c.l+.1,10.2)],22,6,None).flip(),'bruenier');p.add(rev([(10.1,-.3),(11.6,-.3),(11.7,.3),(10.2,.4)],24).xf(aim(c.d(c.l)),c.p(c.l)),'stahl')
    p.add(rev([(0,0),(10.2,0)],18).xf(aim(c.d(c.l-24)),c.p(c.l-24)),'gummi')
    # Halter
    halter(p,None,'schwarz');p.add(tube([(120,-499,270),(136,-512,262)],8,14),'schwarz');p.add(tube([(120,-566,361),(142,-590,340)],8,14),'schwarz');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',c.p(c.l),c.d(c.l))

# ---------------------------------------------------------------- 1 Sportauspuff mit Pruefzeichen: dicker schwarzer Topf, silbernes gelochtes Hitzeschutzblech
@teil('auspuff','jt_aus_street','jet')
def _(B):
    b=Bahn([V3([157,-250,196.3]),V3([160,-338,189]),V3([163,-390,192]),V3([168,-445,212]),V3([172,-490,238])],glatt=6);s0=float(b.weg(V3([FL]))[0]);p=P()
    p.add(rohrb(b,[(s0-22,17.6),(s0-20,20),(s0+6,20),(s0+10,16.8),(s0+58,17.4),(b.l-34,25),(b.l-4,34),(b.l,34)],30,8,None),'schwarz',dict(b=.25,oel=.3));p+=schelle(b,s0-10,20,12,'edelstahl',winkel=200)
    for s,r in((s0+58,17.6),(b.l-34,25.2)):p.add(wig(b,s,r,.8),'schwarz')
    a,e=V3([171,-480,232]),V3([180,-836,424]);M,d,L=achse(a,e);R=50.
    p.add(rev([(30,-4),(38,2),(45,14),(49,30),(R,46)]+[(R,z) for z in np.linspace(80,L-70,7)]+[(R,L-44),(49,L-30),(45,L-14),(38,L-5),(30,L),(0,L)],60).xf(M,a),'schwarz',dict(b=.18,oel=.15))
    for z in(44,L-44):p.add(rev([(R-.4,z-5),(R+1.4,z-4.4),(R+1.8,z),(R+1.4,z+4.4),(R-.4,z+5)],60).xf(M,a),'schwarz',dict(b=.35))
    # Hitzeschutz: gebogenes Edelstahlblech ueber der Aussenseite, gelocht
    def auf(x,y,h):
        w=y/(R+8)+.12;r=R+8+h;return np.stack([r*np.cos(w),r*np.sin(w),x+L*.5],1)@M.T+a
    u=fillet([(-132,-40),(-112,-50),(104,-50),(134,-34),(134,30),(108,48),(-96,48),(-132,28)],10,30,True)
    lo=[circle(4.1,9,(x+(5.6 if j%2 else 0),y)) for j,y in enumerate(np.arange(-33,34,9.6)) for x in np.arange(-108,106,11.2)]
    p.add(formblech(u,lo,auf,1.3,(400,9)),'edelstahl',dict(b=.10,oel=.08))
    for x,y in((-118,-30),(-118,20),(119,-22),(119,20)):
        w=y/(R+8)+.12;n=V3([math.cos(w),math.sin(w),0]);c=n*(R-1)+V3([0,0,x+L*.5]);p.add(tube([c,c+n*9],6.5,14).xf(M,a),'stahl');p+=bolt(5,typ='inbus').xf(M@aim(n),a+M@(c+n*10.4))
    
    # gerader Auslass mit gebogenem Ende
    t=a+d*L;c=Bahn([t-d*16+V3([8,0,-8]),t+d*14+V3([8,0,-8]),t+d*30+V3([14,0,-16]),t+d*38+V3([24,0,-30])],glatt=4);p.add(rohrb(c,[(0,12.6),(c.l,12.6)],26,5,None),'edelstahl',dict(b=.2));p.add(wig(c,17,12.8,.8),'schwarz')
    p.add(rohrb(c,[(c.l-30,11.2),(c.l+.1,11.2)],24,6,None).flip(),'bruenier');p.add(rev([(11.1,-.3),(12.7,-.3),(12.8,.3),(11.2,.4)],26).xf(aim(c.d(c.l)),c.p(c.l)),'edelstahl');p.add(rev([(0,0),(11.2,0)],18).xf(aim(c.d(c.l-28)),c.p(c.l-28)),'gummi')
    halter(p,None,'schwarz');p.add(tube([(120,-499,270),(140,-520,270)],8,14),'schwarz');p.add(tube([(120,-566,361),(140,-600,336)],8,14),'schwarz');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',c.p(c.l),c.d(c.l))
# ---------------------------------------------------------------- Birnen: gemeinsamer Aufbau
PROF=[(-.03,17.6),(.0,17.6),(.035,18.6),(.135,30),(.245,42.5),(.33,50.5),(.435,52.5),(.52,50.),(.62,41.5),(.70,31.5),(.765,24.5),(.82,21.),(.95,20.5),(1.,20.5)]
SCHN=(.02,.085,.145,.21,.285,.36,.44,.52,.585,.65,.71,.765,.82,.865,.905,.945,.985)
def weg(W,a,e):
    """Verlauf W, danach gerade in den Topf a->e hinein"""
    d=unit(V3(e,float)-V3(a,float));return list(W)+[V3(a,float)-d*24,V3(a,float)+d*8]
def anlauf(lo,hi,weg=None):
    return lambda V,N=None:np.clip(lo+(hi-lo)*(.5+.5*np.sin(V[:,0]*.055+1.3)*np.sin(V[:,1]*.041+V[:,2]*.05))+.03*np.sin(V[:,1]*.23+V[:,2]*.19),0,.95)
def klemme(p,D,x,ziel,m='edelstahl',augen=6.5):
    """Schelle um die Birne mit Lasche zum Halteblech und Gummilager"""
    p+=schelle(D.b,D.x(x),D.r(D.x(x)),14,m,kopf=False);q=D.b.p(D.x(x));z=V3(ziel,float);n=unit(z-q);r=D.r(D.x(x));p.add(tube([q+n*(r-1),z],augen,14),m);p.add(tube([z-V3([6,0,0]),z+V3([6,0,0])],11,18),'gummi');p.add(tube([z-V3([8,0,0]),z+V3([8,0,0])],6,14),'stahl');p+=bolt(8,typ='inbus').xf(aim((1,0,0)),z+V3([8.4,0,0]))
def topfhalter(p,a,d,M,R,s,m='edelstahl',breite=22.,gummi=True):
    """breite Bandschelle um den Topf mit Bruecke zum Halteblech"""
    p.add(rev([(R-.3,s-breite/2),(R+1.7,s-breite/2),(R+1.7,s+breite/2),(R-.3,s+breite/2)],56).xf(M,a),m,.12);c=a+d*s;n=unit(V3([116,c[1],c[2]-8])-c);n=unit(n-d*(n@d));e=c+n*(R+1);p.add(tube([e-n*2,e+n*16],5,14),'stahl');p.add(tube([e+n*3,e+n*12],10,18),'gummi') if gummi else None
    p+=bolt(6,typ='inbus').xf(aim(n),e+n*15);p.add(ext(rrect(20,26,5),-1.5,1.5,.5,k=1).xf(aim(n,d),e+n*14),m);return e+n*14
# ---------------------------------------------------------------- 2 Tiefer Auspuff mit Carbon-Topf
@teil('auspuff','jt_aus_r','jet')
def _(B):
    W=[V3([157,-250,196.3]),V3([160,-338,189]),V3([160,-405,196]),V3([161,-490,212]),V3([161,-590,238]),V3([161,-690,280]),V3([163,-770,326]),V3([168,-828,368]),V3([176,-862,404]),V3([186,-858,436])]
    a,e=V3([192,-792,430]),V3([199,-500,303]);D=Birne(weg(W,a,e),PROF);p=P();lackiert=dict(b=anlauf(.05,.22),oel=anlauf(.0,.12));D.koerper(p,SCHN,'edelstahl',lackiert,'heiss',.95,.35,28);D.flansch(p)
    d,L,M=topf(p,a,e,33.,'carbon',b=None)
    nietring(p,a,M,34.2,17,14,'alu');nietring(p,a,M,34.2,L-11,14,'alu');o=auslass(p,a,d,L,M,12.5,20,'edelstahl')
    halter(p,None,'edelstahl');klemme(p,D,.30,(140,-512,276),'edelstahl');z=topfhalter(p,a,d,M,33,L*.52,'edelstahl');p.add(tube([z,(120,-566,361)],6,12),'edelstahl');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',o,d)
# ---------------------------------------------------------------- 3 Rennoptik: schwarze Birne, runder Alutopf 60 mm mit gewellter Schelle
@teil('auspuff','jt_aus_replica','jet',farbe=('#c9ccd0',1.,.24),farben={'jt_aus_replica_rot':('#b01216',.85,.26),'jt_aus_replica_blau':('#1445b8',.85,.26),'jt_aus_replica_orange':('#e0600a',.85,.26),'jt_aus_replica_schwarz':('#141416',.6,.3)})
def _(B):
    a,e=V3([186.5,-766,443]),V3([192,-474,318]);D=Birne(weg(AW[:-2],a,e),PROF);p=P();D.koerper(p,SCHN,'schwarz',dict(b=anlauf(.1,.25),oel=.1),'schwarz',1.1,.4,32);D.flansch(p,'schwarz')
    R=30.;d,L,M=topf(p,a,e,R,'rot',b=None,vl=16,hl=30)
    p.add(rev([(R+1.2,L-29),(R+2.6,L-26),(R+2.6,L-8),(R+1.2,L-5)],56).xf(M,a),'gefraest')
    # gewellte Schelle
    t=np.linspace(0,2*math.pi,97);w=R+3.4+1.5*np.cos(t*12);W=lambda z:np.stack([w*np.cos(t),w*np.sin(t),0*t+z],1)[:-1];p.add(mantel(lambda k,z:W(z)*[k,k,1],[(.93,L*.48-9),(1,L*.48-9),(1,L*.48+9),(.93,L*.48+9)],M,a),'gefraest')
    o=auslass(p,a,d,L,M,14,16,'edelstahl');nietring(p,a,M,R+.9,9,12,'schraube',2.2)
    halter(p,None,'schwarz');klemme(p,D,.30,(140,-512,300),'schwarz');c=a+d*L*.48;n=unit(V3([118,c[1],c[2]])-c);p.add(tube([c+n*(R+2),V3([120,-566,361])],6,12),'schwarz');p+=bolt(8,typ='inbus').xf(aim((1,0,0)),(122,-566,361));p+=bolt(6,typ='inbus').xf(aim(n),c+n*(R+6))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',o,d)
# ---------------------------------------------------------------- 4 Handgemachter Sportauspuff: klar lackiert, blaue Naehte, gebuersteter Topf mit Nieten
@teil('auspuff','jt_aus_tt','jet')
def _(B):
    a,e=V3([186.5,-766,443]),V3([194,-468,316]);D=Birne(weg(AW[:-2],a,e),[(q,r*(1.05 if .2<q<.6 else 1.)) for q,r in PROF]);p=P();S=(.02,.07,.125,.18,.235,.29,.345,.44,.495,.55,.605,.66,.715,.77,.82,.862,.90,.935,.968)
    D.koerper(p,S,'edelstahl',dict(b=anlauf(.10,.30),oel=.05),'titan',1.2,.75,28);D.flansch(p)
    R=36.;d,L,M=topf(p,a,e,R,'alu',vorn='edelstahl',hinten='edelstahl',b=.12)
    for z in(17,L-11):nietring(p,a,M,R+1.2,z,16,'schraube',2.7)
    # Schildchen
    f=lambda x,y,h:np.stack([(R+h)*np.cos(y/R+.35),-(R+h)*np.sin(y/R+.35),x],1)@M.T+a
    p.add(formblech(rr(74,26,4,(L*.62,0)),[circle(1.6,10,(L*.62+q,0)) for q in(-32,32)],f,.8,(200,5)),'gefraest');wort(p,a,d,R+.8,L*.62,'TT RACE',13,'schwarz',oben=-.36)
    o=auslass(p,a,d,L,M,13.5,24,'edelstahl');halter(p,None,'edelstahl');klemme(p,D,.30,(140,-512,300));z=topfhalter(p,a,d,M,R,L*.42);p.add(tube([z,(120,-566,361)],6,12),'edelstahl');p+=bolt(8,typ='hex').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',o,d)
# ---------------------------------------------------------------- 5 voellig uebertrieben: Titan-Segmente mit Anlassfarben, langer Carbon-Topf mit Titankappe
def rennbirne(B,m='titan',dick=(1.10,1.03),R=38.,text='TITAN',wo=(187,-764,442),kappe='titan'):
    """von Hand geschweisste Birne aus vielen Segmenten mit Naehten; dick = (Bauch, Rest)"""
    a,e=V3(wo,float),V3([198,-452,306]);D=Birne(weg(AW[:-2],a,e),[(q,r*(dick[0] if .15<q<.68 else dick[1])) for q,r in PROF]);p=P();S=tuple(np.round(np.r_[.02,np.linspace(.055,.97,25)],4))
    def hitze(x0,x1):
        def f(V):
            x=D.b.weg(V);u=(x-D.s0)/(D.L-D.s0);k=np.min(np.abs(x[:,None]-V3([D.x(q) for q in S])[None]),1);return np.clip(.18+.62*np.clip(1-u*1.7,0,1)+.40*np.exp(-(k/5.5)**2),0,1)
        return dict(b=f,oel=0.)
    D.koerper(p,S,m,hitze,m,1.0,.95,26);D.flansch(p,m);z_=R/38.
    M,d,L=achse(a,e);kx=lambda k,z:np.stack([k*z_*(38+2.5*np.cos(3*t))*np.cos(t) for t in[np.linspace(0,2*math.pi,73)[:-1]]]+[k*z_*(38+2.5*np.cos(3*t))*np.sin(t) for t in[np.linspace(0,2*math.pi,73)[:-1]]]+[np.full(72,z)],1)   # leicht dreikantig
    kz=lambda q:mantel(kx,q,M,a)
    p.add(kz([(1,24)]+[(1,z) for z in np.linspace(50,L-60,6)]+[(1,L-40)]),'carbon');p.add(kz([(.02,0),(.40,0),(.72,3),(.94,9),(1.035,14),(1.035,26),(.99,26.4)]),kappe,.35);p.add(kz([(.99,L-42.4),(1.035,L-42),(1.035,L-22),(.98,L-10),(.80,L-2),(.52,L),(.40,L)]),kappe,.55)
    for z in(20,L-34):nietring(p,a,M,38.6*z_,z,18,kappe,2.4)
    o=auslass(p,a,d,L,M,15*z_,10,kappe,70);wort(p,a,d,R+3.,96,text,19,'dekorw',oben=.30)
    halter(p,None,m);klemme(p,D,.30,(140,-512,300),m);z=topfhalter(p,a,d,M,R+1.6,L*.46,'carbon');p.add(tube([z,(120,-566,361)],6,12),m);p+=bolt(8,typ='inbus').xf(aim((1,0,0)),(122,-566,361))
    B.an('swingarm',p);B.mk('fx_exhaust','swingarm',o,d)
@teil('auspuff','jt_aus_evo','jet')
def _(B):rennbirne(B)
@teil('auspuff','jt_aus_95','jet')
def _(B):rennbirne(B,'stahl',(1.30,1.10),44.,'95 RACE',(196,-770,452),'gefraest')

import teile_zub_jet2
