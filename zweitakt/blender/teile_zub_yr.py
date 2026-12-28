#!/usr/bin/env python3
"""Zubehoer Yamaha R125 (Update 0.2.5), Teil 1: Endtoepfe und Kruemmer. Vorbilder und Quellen: uebergabe/tuning/r125.md. Gebaut am fertigen r125.glb.
Toepfe, deren Laden-Vorbild es auch fuer die Ninja gibt, nutzen dieselbe Form (teile_zub_nx.py), sitzen aber auf dem Rohr und am Halter der R125."""
import contextlib,importlib
import teile_zub_nx as NX
from teile_zub_nx import *
import moped_r125_technik as TY
from moped_r125_technik import voll
R_='r125'
def nxf(id_):return Z_.TEILE[id_]['f']                                                      # Form eines Ninja-Teils
# ================================================================ Auspuff: Rohrende der Serie, Schraube am Halter der Rastenplatte
YE=V3([150.,-320.,268.]);YD=unit(V3([.435,-.816,.381]));YT=V3([177.,-452.,425.]);YA=unit(V3([.050,-.925,.376]))
def y_rohr(p,a,d,r0=21.6,r1=None,m='edelstahl',b=None,muffe=True,n=36,ra=None):
    """Steckmuffe mit Bandschelle auf dem 49er Rohr der Serie, danach enger, weich gebogen bis zum Topf"""
    r1=r1 or r0;q=[YE-YD*36,YE+YD*8,YE+YD*26,V3(a)-d*44,V3(a)-d*20,V3(a)+d*4];w=Bahn(q,glatt=14);f=lambda s:26.9+(r0-26.9)*sstep(40,72,s) if s<74 else r0+(r1-r0)*sstep(74,w.l-10,s)
    S=np.r_[np.linspace(0,40,3),np.linspace(46,w.l,26)];p.add(tube(V3([w.p(s) for s in S]),[float(f(s)) for s in S],n,caps='flat',exakt=True),m,b)
    if muffe:p.add(rev([(24.9,-.4),(26.9,-.4),(27.4,1.),(27.4,3.4),(26.8,4.4)],n).xf(w.M(0),w.p(0)),m,.0);p+=schelle(w,17,26.9,12,'edelstahl',winkel=235);p.add(raupe(w,76,r0+.8,.75),m,b)
    return w
def y_strebe(p,q,n=(1,0,0),m='schwarz'):
    """Haltelasche vom Gummilager der Rastenplatte nach hinten zum Ohr des Topfes"""
    q=V3(q,float);n=unit(V3(n,float));t=YT;f=q-n*8
    p.add(rev([(5,-6),(15,-6),(15.8,-5),(15.8,5),(15,6),(5,6)],30).xf(AX,t),'gummi');p+=bolt(8,typ='inbus').xf(AX,t+[10.4,0,0])
    g=f-(t+V3([8,0,0]));e=unit(V3([0,g[1],g[2]]));A=np.stack([e,np.cross((1.,0,0),e),(1.,0,0)],1);L=float(np.hypot(g[1],g[2]));k=5
    X=np.linspace(-14,L+13,30);h=lambda s:g[0]*sstep(16,max(L-16,18),s);w=lambda s:12.5-1.8*np.sin(np.clip(s/max(L,1),0,1)*math.pi)
    R=[]
    for s in X:
        r=1. if 0<=s<=L else math.sqrt(max(1-((s if s<0 else s-L)/14.)**2,.04));y=w(s)*r;R.append(np.stack([(s,-y,h(s)-1.8),(s,y,h(s)-1.8),(s,y,h(s)+1.8),(s,-y,h(s)+1.8)]))
    p.add(aussen(voll(loft(V3(R)))).xf(A,t+V3([8,0,0])),m);p.add(rev([(4.5,-6.),(9,-6.),(9.6,-5.4),(9.6,5.4),(9,6.),(4.5,6.)],22).xf(aim(n),f+n*0),'gummi')
    p+=bolt(8,typ='inbus').xf(aim(n),q+n*1.6);p+=bolt(8,typ='mutter').xf(aim(-n),f-n*6.)
def y_platz(R,L,innen_x=151.,vor=0.):a=V3([innen_x+3+R,-432.,329.])+YA*vor;return achs(a,a+YA*L)
@contextlib.contextmanager
def yamaha():
    """die Bauformen der Ninja auf die Masse der R125 stellen"""
    neu=dict(ENDE=YE,ED=YD,DT=YA,zwischenrohr=y_rohr,strebe=y_strebe,platz=y_platz);alt={k:getattr(NX,k) for k in neu}
    try:
        for k,v in neu.items():setattr(NX,k,v)
        yield
    finally:
        for k,v in alt.items():setattr(NX,k,v)
ENDE,ED,zwischenrohr,strebe,platz=YE,YD,y_rohr,y_strebe,y_platz
def wie_nx(id_,vorbild,um=None,**k):
    """R125-Topf in der Form des Ninja-Teils; um = Stoffe tauschen"""
    @teil('auspuff',id_,R_,**k)
    def _(B):
        if um:an=B.an;B.an=lambda e,p,*a,**k:an(e,p.re(**um),*a,**k)
        with yamaha():nxf(vorbild)(B)
wie_nx('yr_aus_sport','ni_aus_billig');wie_nx('yr_aus_mk_c','ni_aus_billig',dict(stahl='carbon'));wie_nx('yr_aus_gp','ni_aus_gp');wie_nx('yr_aus_race','ni_aus_sport')
wie_nx('yr_aus_akra','ni_aus_akra',dict(gefraest='carbon'),farbe=['#c1121a',0.,.35]);wie_nx('yr_aus_furore','ni_aus_oval')
def koerper(id_,umriss,L,m,kappe,text,spitz=.62,kl=54.,innen_x=151.,rohr_m='edelstahl',muendung='rohr',schild_=None,schraeg=0.,naht_=True,rand_m='schraube',bogen=0.,kk=.86,ohr_m='schwarz',ow=68,**kw):
    """Endtopf mit beliebigem Querschnitt: umriss = Punkte (aussen, oben), vorn auf spitz verjuengt, hinten Kappe mit schraegem Schnitt. muendung: rohr | gitter | zwei"""
    @teil('auspuff',id_,R_,**kw)
    def _(B):
        o=V3(umriss,float);p=P();R=float(-o[:,0].min());a,e,M,d,LL=platz(R,L,innen_x);hz=(lambda V:np.clip(.45-np.linalg.norm(V-YE,axis=1)/170,.02,.45)) if rohr_m!='schwarz' else None;w=zwischenrohr(p,a,d,21.4,21.,rohr_m,hz);N=96
        t,r1=polar_r(o,N);zK=L-kl;c,s=np.cos(t),np.sin(t)
        def ring(k,z):
            u=float(np.clip(z/(zK*.8 if spitz<.8 else 60.),0,1));v=spitz+(1-spitz)*(u*u*(3-2*u) if spitz>=.8 else u**.8);q=np.minimum(r1,r1.min()*1.6)*v if u<.02 else r1*v;return np.stack([q*k*c,q*k*s,np.full(N,z)],1)
        p.add(mantel(ring,[(.40,-7),(.72,-4),(.93,1),(.995,8)]+[(1,z) for z in np.linspace(20,zK,12)],M,a),m,dict(b=.05,oel=0.) if m in('schwarz','kasten') else (lambda V:np.clip(.42-((V-a)@d)/110,.0,.42)) if m=='titan' else None)
        p.add(raupe(Bahn([a-d*20,a,a+d*20]),14.5,21.8,.9),rohr_m,.4)
        for z in((6.,zK-3.) if naht_ else (zK-3.,)):p.add(mantel(lambda k,zz:ring(1,z)*[1,1,0]*k+[0,0,zz],[(.93,z-5),(1.022,z-4.6),(1.022,z+4.6),(.93,z+5)],M,a),'gefraest' if m!='schwarz' else 'schwarz')
        for i in range(0,N,12):
            for z in((6.,zK-3.) if naht_ else (zK-3.,)):
                r=ring(1.02,z);n=r[(i+1)%N][:2]-r[i-1][:2];n=unit(V3([n[1],-n[0],0]));p.add(rev([(2.4,-.6),(2.1,.7),(1.1,1.2),(0,1.3)],8).xf(M@aim(n),a+M@r[i]),rand_m)
        # Kappe: zieht zu, Stirnflaeche unten laenger (schraeg)
        rk=float(np.abs(o[:,1]).max());sl=lambda q,f:q[:,1]*(-schraeg/rk)*f
        def kap(k,z):q=ring(k,zK);f=np.clip((z-zK)/(L-zK),0,1);q[:,2]=z+sl(q,f);return q
        p.add(mantel(kap,[(1.012,zK+1.5),(1.012,zK+8),(.5+.5*kk+.012,zK+(L-zK)*.62),(kk+.01,L-4),(kk-.015,L-.8),(kk-.04,L),(kk-.10,L-.6),(kk-.115,L-3),(kk-.125,L-12)],M,a),kappe)
        zb=L-14.;q=kap(kk-.125,L-12);kreise=[(0.,0.)] if muendung!='zwei' else [(0.,r1.min()*.36),(0.,-r1.min()*.42)];ra=dict(rohr=21.,gitter=float(r1.min())*.62,zwei=13.5)[muendung]
        g=cap(ccw(q[:,:2]),0.,True,[circle(ra,30,k) for k in kreise]);V=g.V.copy();V[:,2]=L-12+V[:,1]*(-schraeg/rk);p.add(Geo(V@M.T+a,g.T),'schwarz' if kappe!='carbon' else 'edelstahl',.05)
        for x,y in kreise:
            c_=a+M@V3([x,y,0]);z0=L-12+y*(-schraeg/rk)
            if muendung=='gitter':innen(p,c_,M,ra+.3,L-70,z0+.2);gitterkuppel(p,c_,M,ra-.4,z0-7,7.,9,.8);dreh(p,c_,M,[(13,L-66),(16.2,L-66),(16.2,L-26),(15,L-25),(14,L-26),(14,L-60)],'edelstahl',.3,28)
            else:dreh(p,c_,M,[(ra,z0-2),(ra+.2,z0+8+schraeg*.3),(ra-.5,z0+9+schraeg*.3),(ra-1.8,z0+8+schraeg*.3),(ra-2.,L-90)],'edelstahl',.32,34);dreh(p,c_,M,[(ra-2.,L-90),(0,L-90)],'gummi')
        zz=92.;Rz=float(np.interp(rad(ow),t,np.linalg.norm(ring(1,zz)[:,:2],axis=1)));cc,n=punkt(a,M,Rz-.8,zz,ow);qq=cc+n*32+d*2;k=ohr(p,cc,qq,d,ohr_m);strebe(p,qq,k)
        rr_=lambda t_,z_:np.array([np.interp((x+math.pi)%TAU-math.pi,t,np.linalg.norm(ring(1,z)[:,:2],axis=1)) for x,z in zip(np.ravel(t_),np.ravel(z_)+0*np.ravel(t_))]).reshape(np.shape(t_))
        schild(p,a,M,R,min(168.,zK*.66),schild_ or 6,84,24,text,None,'schwarz' if m in('gefraest','edelstahl','titan','alu','chrom') else 'dekorw',.0,ring=rr_);abschluss(B,p,a+d*(L+2),d)
XM=fillet([(-44,36),(-22,56),(30,50),(47,14),(40,-46),(2,-60),(-38,-44)],[6,6,7,6,7,6,6],10,True)
OV=fillet([(-42,30),(-18,58),(20,58),(43,28),(43,-28),(20,-58),(-18,-58),(-42,-30)],[26]*8,14,True)
FUENF=fillet([(-43,40),(-6,60),(40,38),(45,-32),(6,-58),(-40,-42)],[10,12,11,12,12,10],12,True)
SECHS_=fillet([(-40,34),(0,58),(42,34),(42,-34),(0,-58),(-40,-34)],[8]*6,10,True)
ECKE=fillet([(-40,44),(-26,56),(28,56),(44,40),(44,-44),(30,-56),(-24,-56),(-40,-42)],[5]*8,8,True)
koerper('yr_aus_xm',XM,268.,'schwarz','schwarz',[('X-M 125',13.,1.)],spitz=.70,kl=64.,muendung='gitter',schraeg=9.,kk=.90)
koerper('yr_aus_evo',OV,292.,'schwarz','carbon',[('EVO 125',14.,1.)],spitz=.60,kl=70.,schraeg=16.,kk=.82)
koerper('yr_aus_evo_c',OV,292.,'carbon','carbon',[('EVO 125',14.,1.)],spitz=.60,kl=70.,schraeg=16.,kk=.82)
koerper('yr_aus_alu',FUENF,300.,'gefraest','carbon',[('STREET 125',12.,1.)],spitz=.74,kl=58.,kk=.80,schraeg=6.)
koerper('yr_aus_titan',FUENF,300.,'titan','carbon',[('STREET 125',12.,1.)],spitz=.74,kl=58.,kk=.80,schraeg=6.,rohr_m='titan')
koerper('yr_aus_taper',SECHS_,330.,'carbon','edelstahl',[('TAPER 125',13.,1.)],spitz=.55,kl=44.,muendung='rohr',kk=.74,schraeg=0.)
koerper('yr_aus_oval',V3([(46*np.sign(math.cos(q))*abs(math.cos(q))**.9,62*np.sign(math.sin(q))*abs(math.sin(q))**.9) for q in np.linspace(0,TAU,64)[:-1]]),352.,'chrom','chrom',[('OVALE',15.,1.)],spitz=.92,kl=40.,kk=.72,schild_=8)
koerper('yr_aus_dc',ECKE,212.,'carbon','gefraest',[('DC 125',14.,1.)],spitz=.72,kl=40.,muendung='zwei',kk=.93)
@teil('auspuff','yr_aus_kegel',R_)
def _(B):
    """runder polierter Kegel, hinten breit mit Rohr in der Mitte (Vorbild: Scorpion Power Cone)"""
    p=P();R0,R1,L=30.,56.,246.;a,e,M,d,L=platz(R1-8,L);w=zwischenrohr(p,a,d,21.4,21.,'edelstahl',lambda V:np.clip(.42-np.linalg.norm(V-YE,axis=1)/170,0,.42));RR=lambda z:R0+(R1-R0)*np.clip(z/(L-22),0,1)
    dreh(p,a,M,[(20.6,-2),(25,-1.5),(R0-2,3),(R0,9)]+[(float(RR(z)),z) for z in np.linspace(20,L-22,8)],'chrom',.02,72);p.add(raupe(Bahn([a-d*20,a,a+d*20]),19.,21.6,.9),'edelstahl',.4)
    dreh(p,a,M,fillet([(R1,L-22),(R1+1.4,L-21),(R1+1.4,L-14),(R1-4,L-3),(R1-14,L),(26,L-12),(22,L-12)],[0,.6,4,8,6,3,0],8),'edelstahl',.02,72);dreh(p,a,M,[(22,L-13),(22,L+3),(21,L+4),(19.6,L+3),(19.4,L-90)],'edelstahl',.3,36);dreh(p,a,M,[(19.4,L-90),(0,L-90)],'gummi');nietring(p,a,M,R1+1.2,L-17.5,10,'schraube',2.4)
    c,n=punkt(a,M,float(RR(94))-.6,94,68);q=c+n*36+d*2;k=ohr(p,c,q,d);strebe(p,q,k);schild(p,a,M,46.,150,6,80,22,[('CONE 125',13.,0.)],None,'schwarz',.0,ring=lambda t,z:RR(z));abschluss(B,p,a+d*(L+5),d)
@teil('auspuff','yr_aus_mhr',R_)
def _(B):
    """GP-Rohr: dickes Stahlrohr mit Schweissnaehten, hinten ein offener Trichter, Schutzblech aus Carbon (Vorbild: Malossi GP MHR Replica)"""
    p=P();L=226.;a,e,M,d,L=platz(40.,L,154.);hz=lambda V:np.clip(.70-np.linalg.norm(V-YE,axis=1)/260,.04,.7);w=zwischenrohr(p,a,d,22.,25.,'edelstahl',hz)
    dreh(p,a,M,[(24.4,-3),(26.,-2),(33.,34),(36.,70),(37.,110),(37.,L-74),(38.5,L-52),(44.,L-22),(52.,L-3),(53.4,L),(52.6,L+1.2),(51.,L),(42.6,L-20),(35.4,L-52),(33.6,L-110)],'edelstahl',hz,64);dreh(p,a,M,[(33.6,L-110),(0,L-110)],'gummi');wabe(p,a,M,34.6,L-64,9.,1.4,1.6,'edelstahl')
    for z,r in((0,25.4),(34,33.2),(L-74,37.2),(L-24,43.4)):p.add(raupe(Bahn([a-d*60,a+d*(L/2),a+d*(L+60)]),z+60,r,.9),'edelstahl',.55)
    H=lambda x,y,h:(lambda z,t:np.stack([(39.+h)*np.cos(t),(39.+h)*np.sin(t),z],1)@M.T+a)(x+104,rad(8)+y/39.);p.add(formblech(rrect(116,62,14),[rr(26,7,3,(x,0)) for x in(-30,6,42)],H,2.2,(200,6.)),'carbon')
    for x in(-46,46):c,n=punkt(a,M,41.,104+x,8+26);p+=bolt(5,typ='inbus').xf(aim(n),c);c,n=punkt(a,M,41.,104+x,8-26);p+=bolt(5,typ='inbus').xf(aim(n),c)
    c,n=punkt(a,M,36.4,92,70);q=c+n*42+d*2;k=ohr(p,c,q,d);strebe(p,q,k);abschluss(B,p,a+d*(L+2),d)
# ================================================================ Kruemmer: gleicher Weg wie Serie, ohne den schwarzen Kasten
def y_kruemmer(B,r,m,farbe,naehte,kat=False):
    b=TY.AB;L=b.l;p=P();h=lambda V:farbe(b.weg(V));S=np.r_[np.linspace(5,L-62,78)];k0=float(b.weg(V3([[44.,60.,216.]]))[0]) if kat else 1e6
    for q in([S[S<k0+9],S[S>k0+137]] if kat else [S]):p.add(tube(V3([b.p(s) for s in q]),[r]*len(q),28,caps=None,exakt=True),m,h)      # im Kat laeuft kein Rohr durch
    S=np.linspace(L-62,L-1,8);p.add(tube(V3([b.p(s) for s in S]),[r+(24.4-r)*sstep(L-62,L-40,s) for s in S],28,caps=None,exakt=True),m,h)
    for s in naehte:p.add(raupe(b,s,r,.85),m,lambda V:np.clip(h(V)+.18,0,1))
    M_,o=b.M(L-1),b.p(L);p.add(rev([(22.8,-30),(22.8,.4),(23.2,.8),(24.4,.6),(24.8,-.2),(24.4,-1.4)],32).flip().xf(M_,o),m,.15);p.add(rev([(22.8,-30),(0,-30)],20).flip().xf(M_,o),'kasten',dict(oel=1.))
    p.add(rev([(r-.4,7),(r+2.6,7),(r+3.4,8),(r+3.4,12),(r+2.6,13),(r-.2,15)],28).xf(b.M(10),b.p(0)),m,.4)
    if kat:                                                                                # kurzer dicker Topf unter dem Motor
        s0=float(b.weg(V3([[44.,60.,216.]]))[0]);S=np.r_[s0,s0+7,s0+14,s0+20,s0+26,np.linspace(s0+38,s0+108,7),s0+120,s0+126,s0+132,s0+139,s0+146];p.add(tube(V3([b.p(s) for s in S]),list(np.interp(S-s0,[0,14,26,120,132,146],[r+.3,r+6,33,33,r+6,r+.3])),32,caps=None,exakt=True),m,.25)
        for s in(s0+27,s0+119):p.add(raupe(b,s,33.2,.9),m,.5)
        p.add(ext(rrect(46,18,3),0,.8,.2,k=1).xf(aim((1,0,0),(0,0,1)),b.p(s0+73)+V3([32.6,0,0])),'schwarz')
    s=float(b.weg(V3([[34.,222.,252.]]))[0]);u,n=b.lage(s,100,r);p.add(rev([(0,-3),(9.5,-3),(9.5,6),(8,7.4),(8,17),(5.4,20),(5.,30),(0,30)],18).xf(aim(n),u),'stahl');p.add(tube(spline([u+n*28,u+n*40,(10,190,300),(-20,170,320)],14),2.6,8),'gummi')
    B.an('frame',p,ang=34)
@teil('kruemmer','yr_krm_kat',R_)
def _(B):
    """blanker Edelstahl mit kleinem runden Kat unter dem Motor (Vorbild: Arrow Sammelrohr mit Kat)"""
    y_kruemmer(B,18.4,'edelstahl',lambda s:np.clip(.55-s/330.,.02,.55),(96,300),True)
@teil('kruemmer','yr_krm_renn',R_)
def _(B):
    """glattes Edelstahlrohr ohne Kat, vorn blau und golden angelaufen, sichtbare Naehte (Vorbild: Arrow Racing-Sammelrohr)"""
    y_kruemmer(B,19.4,'edelstahl',lambda s:np.clip(.95-s/480.+.05*np.sin(s/17.),.04,1.),(60,110,160,220,300,430,560,640))
import teile_zub_yr_motor                                                              # Teil 2: Motor, Raeder, Bremsen, Kuehlung
import teile_zub_yr_lenk                                                               # Teil 3: Lenker, Griffe, Hebel, Spiegel
import teile_zub_yr_heck                                                               # Teil 4: Rasten, Heck, Sitze
import teile_zub_yr_kleid                                                              # Teil 5: Scheiben, Verkleidung, Tank, Schutz, Gepaeck
