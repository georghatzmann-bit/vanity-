#!/usr/bin/env python3
"""Zubehoer Simson S51, S50, S51 Enduro: Motor, Auspuff, Fahrwerk (eigene Formen je Teil-id, gebaut an den fertigen Mopeds)
  python3 blender/teile_zubehoer.py --mehr=sm --nur=aus_reso --schreiben
Auspuff und Kruemmer benutzen die Formen aus moped_auspuff.py, aber mit eigenen Wegen und Haltern: nichts geht mehr durch die Beifahrerraste."""
from teile_zub_jn import *
from teile_zub_sim import *
import moped_auspuff as AP
import moped_s51 as S5
import moped_s51e as SE
RT=['s51','s50'];SM=['s51','s50','s51e'];RA=V3([136,-417,288.])                             # RA = Gelenk der eingeklappten Beifahrerraste
bahn_bei=lambda b,y:float(b.L[int(np.argmin(np.abs(b.c[:,1]-y)))])                          # Weg, an dem die Mittellinie die Laenge y erreicht
# ================================================================ Auspuff
def ltm_form(L):
    """Renn-Reso nach langtuning.de LTM85: Bauch vorn aus fuenf Schuessen, gleich dahinter ein langer polierter Topf (fast die halbe Laenge) mit rundem Ende"""
    d=L*.53;return [(0,AP.RM),(24,AP.RM),(28,18.),(42,18.2),(d*.24,22.),(d*.48,34.),(d*.70,49.),(d*.72,49.8),(d*.86,49.8),(d*.88,49.),(d,36.6),(L-30,36.6),(L-16,34.),(L-6,27.),(L,18.)]
def ltm(s,b,K):
    L=b.l;d=L*.53;w=b.weg;k=V3(K);R=lambda x:float(np.interp(x,k[:,0],k[:,1]));p=P((AP.haut(b,[(0,AP.RM),(24,AP.RM),(28,18.),(41,18.1)],(),30),'edelstahl',.5));p+=s._muffe(b)
    J=V3([40.,d*.24,d*.48,d*.59,d*.71,d*.87,d]);hz=AP.hitze(b,J,.66,8.,lambda x:np.clip(.20-x/L*.4,.03,1));p.add(AP.haut(b,[q for q in K if 40<=q[0]<=d+.1],J,40),'edelstahl',hz)
    for x in J:p.add(AP.raupe(b,x,R(x),1.,schuppe=7.),'edelstahl',.42)
    p.add(AP.haut(b,[(d-1,35.),(d+1.5,37.4),(d+7,37.4),(d+9,36.6)],(),44),'chrom');p.add(AP.haut(b,[(d+8,36.6),(L-30,36.6),(L-22,35.7),(L-15,33.4),(L-9,29.6),(L-4,24.2),(L-1,18.6),(L,15.4)],(),44,None,60.),'chrom')
    p+=AP.muendung(b,L+4,14.6,1.6,52,'chrom');x=d+(L-d)*.30;p.add(rev([(36.4,-8),(37.9,-7.4),(38.7,-5),(37.9,-2.6),(37.9,2.6),(38.7,5),(37.9,7.4),(36.4,8)],44).xf(b.M(x),b.p(x)),'edelstahl');q,n=b.lage(x,-60,38.);t=unit(np.cross(b.d(x),n));p.add(ext(rrect(14,11,2),-4.,4.,.6,k=1).xf(aim(t,n),q+n*4.6),'edelstahl');p+=bolt(5,typ='inbus',washer=False).xf(aim(t),q+n*5.4+t*4.);p+=bolt(5,typ='mutter',washer=False).xf(aim(-t),q+n*5.4-t*4.)
    x=bahn_bei(b,s.ylug) if hasattr(s,'ylug') else d*.80;p+=s._halter('kurz',b,x,R(x)+3,band=False);return p
class Topf(AP.Abgas):
    """Abgas mit Haltern, die hinter der Beifahrerraste hochgehen oder an ihrem Gelenkbolzen haengen"""
    jetzt=None;ylug=-492.
    def form(s,art):return ltm_form(s.w[art].l) if art=='reso2' else super().form(art)
    def _reso2(s,b,K):return ltm(s,b,K)
    def _rohrende(s,art,b):return (b,4.) if art=='reso2' else super()._rohrende(art,b)
    def auspuff(s,art='stock'):
        s.jetzt=art;alt=AP.lasche
        if art in('resonanz','reso2','gp','gp130'):AP.lasche=lambda *a,**k:P()                           # Lasche sitzt sonst genau unter der Raste
        try:
            p=super().auspuff(art)
            if art in('gp','gp130'):p.it=[i for i in p.it if not(i[1]=='stahl' and len(i[0].V)<60 and np.ptp(i[0].V[:,1])>60)]      # Buegel zwischen den alten Laschen
            return p
        finally:AP.lasche=alt;s.jetzt=None
    def _halter(s,art,b,x,r,w=13,m='chrom',band=True):
        a=s.jetzt
        if a in('kurz','flammen'):y=bahn_bei(b,RA[1]-13.6);return raste_band(b,y,r,m)
        if a in('resonanz','reso2','gp','gp130'):
            x=bahn_bei(b,s.ylug);k=V3(s.form(a));R=float(np.interp(x,k[:,0],k[:,1]));return AP.lasche_alt(b,x,R-2.5,'edelstahl' if a in('reso2','gp130') else 'heiss',.35)+strebe(b,x,R+10.5)
        return super()._halter(art,b,x,r,w,m,band)
AP.lasche_alt=AP.lasche
def flachende(p,c,w,n,m='schwarz',lo=4.4):
    """flachgedruecktes Rohrende: Auge am Punkt c, Rohr kommt aus Richtung w, Blech senkrecht zu n"""
    c=V3(c,float);w=unit(V3(w,float));n=unit(V3(n,float));q=np.cross(w,n);M=np.stack([q,w,n],1)      # rechtshaendig, sonst ist das Blech auf links gedreht und faellt beim Verkleinern weg
    p.add(sdf_geo(lambda x,y,z:smax(smin(smax(s_cap(x,y,z,(0,0,0),(0,17,0),11.2,8.4),np.abs(z)-1.8,1.2),s_cap(x,y,z,(0,24,0),(0,38,0),3.8,6.7),7),-(np.hypot(x,y)-lo),.4),(-14,-13,-9),(14,46,9),1.7,tris=460).xf(M,c),m)
def strebe(b,x,h,aus=0.,m='schwarz'):
    """Rohrstrebe vom oberen Federbeinbolzen hinunter zur Lasche auf dem Auspuff (Hoehe h ueber der Mitte); geht hinter der Beifahrerraste vorbei"""
    p=P();o,u,d=AP.achsen(b,x);q=b.p(x)+u*h+o*(aus+3.6);xk=max(q[0],134.);SH=S5.SHO
    a=V3([128,SH[1],SH[2]]);y=min(q[1]-6,-498.);v=[a+[0,-34,4],(xk-2,-532,634),(xk,-546,604),(xk,y-4,q[2]+92),(q[0],q[1]-1,q[2]+37)]
    p.add(tube(V3(v,float),6.7,14,fil=[0,20,34,70,0],step=20),m);flachende(p,a,V3(v[1],float)-a,(1,0,0),m);flachende(p,q,V3(v[-1])-q,o,m)
    p+=bolt(10,17,7,dreh=20).xf(aim((1,0,0)),a+[1.9,0,0]);p+=bolt(8,13,5.4).xf(aim(o),q+o*1.9);p+=bolt(8,13,5.4,typ='mutter',ueber=3).xf(aim(-o),b.p(x)+u*h-o*(2.0 if not aus else -aus-1.8));return p
def raste_band(b,x,r,m='chrom'):
    """Blechlasche am Gelenkbolzen der Beifahrerraste, unten an ein Schellenband geschweisst"""
    p=P();y=RA[1]-10.4-2.2;c=b.p(x);R=r+1.9
    p.add(rev(fillet([(r-.4,-9),(R,-9),(R,9),(r-.4,9)],[0,.6,.6,0],20),48).xf(b.M(x),c),m)
    w=math.degrees(math.atan2(RA[2]-c[2],RA[0]-c[0]));aw=[w+t for t in np.linspace(-26,26,11)];bo=[(c[0]+R*.99*math.cos(rad(t)),c[2]+R*.99*math.sin(rad(t))) for t in aw];h=RA[[0,2]];Rk=13.5
    dn=unit(h-c[[0,2]]);sw=V3([-dn[1],dn[0]]);ring_=[h+dn*Rk*math.cos(t)-sw*Rk*math.sin(t) for t in np.linspace(math.radians(-100),math.radians(100),15)]   # rechts herum ueber das Auge
    um=ccw(np.concatenate([V3(bo),V3(ring_)[::-1] if np.linalg.norm(V3(ring_)[0]-V3(bo)[-1])>np.linalg.norm(V3(ring_)[-1]-V3(bo)[-1]) else V3(ring_)]))
    XZ=np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1);p.add(ext(um,-1.7,1.7,.7,[circle(8.2,16,tuple(h))],k=2).xf(XZ,(0,y-3.4,0)),'schwarz')
    p.add(rev([(4.3,0),(11.5,0),(11.5,1.4),(4.3,1.4)],24).xf(aim((0,-1,0)),(h[0],y-5.1,h[1])),SCHR,.3);p+=bolt(8,13,6.2,typ='mutter',ueber=4,washer=False).xf(aim((0,-1,0)),(h[0],y-6.4,h[1]))
    q=V3([(c[0]+R*1.0*math.cos(rad(t)),y-5.4,c[2]+R*1.0*math.sin(rad(t))) for t in np.linspace(w-23,w+23,16)]);p+=raupe_k(q,1.3);q=q+[0,4.1,0];p+=raupe_k(q,1.3)
    t=b.lage(x,-140,r);d=b.d(x);n=t[1];s=unit(np.cross(d,n))                                      # Spannschraube unten innen
    for k in(-1,1):p.add(ext(rrect(15,13,2.5,45),-1.1,1.1,.5).xf(aim(s,n),t[0]+n*6.2+s*k*3.6),m)
    p+=bolt(6,10,4.4,washer=False).xf(aim(s),t[0]+n*7.6+s*4.8);p+=bolt(6,10,4.4,typ='mutter',washer=False).xf(aim(-s),t[0]+n*7.6-s*4.8);p.add(tube([t[0]+n*7.6-s*5,t[0]+n*7.6+s*5],2.9,8),SCHR);return p
SCHR='schraube'
def raupe_k(Q,r=1.4,m='naht'):
    """Kehlnaht entlang eines Punktzugs, leicht geschuppt"""
    Q=V3(Q,float);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(Q,axis=0),axis=1))]);n=max(6,int(L[-1]/1.6));t=np.linspace(0,L[-1],n);q=np.stack([np.interp(t,L,Q[:,k]) for k in range(3)],1);return P((tube(q,r*(1+.16*np.cos(np.arange(n)*2.1)),6,caps='flat',exakt=True),m,None))
_W=dict(S5.WEGE);FL=S5.FL
_W.update(kurz=[FL,(137,-40,194),(143,-110,191),(154,-200,207),(154,-300,213),(151,-430,220),(149,-512,226)],
 flammen=[FL,(140,-100,205),(148,-280,211),(152,-430,224),(162,-600,268)])
_WE=dict(SE.WEGE)
_G2={}
def anlage(b):
    if b not in _G2:
        if b=='s51e':
            _WE['hochreso']=[SE.FL,(128,-20,330),(135,-110,380),(148,-220,430),(166,-342,472),(182,-440,502),(188,-540,520),(178,-680,540),(166,-850,570)]
            _WE['kurz_']=None
            _G2[b]=Topf(SE.HDR,AP.raus({k:v for k,v in _WE.items() if v is not None},{'':0,'stock':4,'leer':4,'gp':17,'gp130':17,'reso2':4}),SE.halter,SE.PORT)
        else:_G2[b]=Topf(S5.HDR,_W,S5.halter_s51,S5.PORT,15.2)
    return _G2[b]
def topf(B,art,p=None):
    a=anlage(B.bike);B.an('frame',a.auspuff(art) if p is None else p);q,d=a.ende[art];B.mk('fx_exhaust','frame',q,d)
@teil('auspuff','aus_kurz',RT)
def _(B):topf(B,'kurz')
@teil('auspuff','aus_reso',RT)
def _(B):topf(B,'resonanz')
@teil('auspuff','aus_reso2',RT)
def _(B):topf(B,'reso2')
@teil('auspuff','aus_gp',RT)
def _(B):topf(B,'gp')
@teil('auspuff','aus_doppel',RT)
def _(B):topf(B,'gp130')
@teil('auspuff','aus_flammen',RT)
def _(B):
    """offenes Trichterrohr; Zuendspule unter der Bank, rotes Kabel laeuft hinter der Beifahrerraste hinunter"""
    a=anlage(B.bike);b=a.w['flammen'];h=a.halter;a.halter=None;p=a.auspuff('flammen');a.halter=h;L=b.l;q,nn=b.lage(L-92,62,26);z=q+nn*62
    s=SE.halter('_spule',b,L*.55,21.);p+=s[0];e,ed=s[1],s[2];p.add(tube(spline([z,z+nn*22+[0,-4,8],(170,-500,395),(144,-470,470),(122,-420,528),e+ed*18,e],30),3.4,8,caps=None),'rot');topf(B,'flammen',p)
@teil('auspuff','aus_hochreso',['s51e'])
def _(B):topf(B,'hochreso')
KNICK=[FL,(136,-40,199),(138,-134,190),(142,-216,186)],[(142,-216,186),(149,-291,202),(158,-365,217),(165,-440,236),(171,-557,300),(175,-639,340),(179,-727,381),(182,-812,419)]
KNICK_E=[SE.FL,(133,-30,303),(146,-110,310),(158,-196,314)],[(158,-196,314),(166,-291,332),(172,-365,356),(176,-474,392),(178,-557,420),(179,-639,446),(179,-727,474),(178,-812,500)]
@teil('auspuff','aus_knick',SM)
def _(B):
    """Reso mit Knick: Kegel und Bauch waagerecht unter dem Motor, dicke Naht am Knick, dann gerade schraeg nach hinten oben; blanke Rundstrebe von der Federbeinschraube zur Schelle"""
    w1,w2=KNICK_E if B.bike=='s51e' else KNICK;d1=unit(V3(w1[-1],float)-V3(w1[-2],float));a=AP.Bahn(w1,220);b=AP.Bahn(w2,320);p=P();L1=a.l;L=b.l;K1=[(0,AP.RM),(24,AP.RM),(28,18.2),(40,18.6),(L1*.42,29),(L1*.70,36),(L1,37.2)];K2=[(0,37.2),(62,37.6),(150,36.8),(262,31.),(L*.60,27.2),(L*.66,25.4),(L,24.)]
    if B.bike!='s51e':K2=[(0,37.2),(62,37.2),(150,35.2),(262,30.5),(L*.60,27.2),(L*.66,25.4),(L,24.)]
    p.add(AP.haut(a,K1[:-1]+[(L1+5.,37.2)],(L1*.42,L1*.70),40),'alu',AP.hitze(a,(40.,L1*.42),.34,7.,lambda x:np.clip(.50-x/170.,0,1)));p.add(AP.haut(b,[(-6.,37.2)]+K2[1:-1]+[(L-20,24.4),(L-6,24.),(L,22.8)],(),40),'alu')
    m=unit(a.d(L1-1)+b.d(1));p.add(AP.naht(a,L1,37.0,1.55,4.2).xf(None,None) if False else kreisnaht(a.c[-1],m,37.4,1.9),'edelstahl',.45)
    for q,x,r in((a,40.,18.6),(a,L1*.42,29.),(a,L1*.70,36.),(b,150.,K2[2][1]),(b,262.,K2[3][1])):p.add(AP.raupe(q,x,r,.75),'edelstahl',.35)
    p+=anlage(B.bike)._muffe(a,'edelstahl');xs=bahn_bei(b,-557);r=float(np.interp(xs,*zip(*K2)))
    p.add(rev(fillet([(r-.4,-8),(r+1.8,-8),(r+1.8,8),(r-.4,8)],[0,.6,.6,0],20),46).xf(b.M(xs),b.p(xs)),'chrom');o,u,d=AP.achsen(b,xs);q0=b.p(xs)+u*(r+1)
    for k in(-1,1):p.add(ext(fillet([(-8,-2),(8,-2),(8,24),(-8,24)],[0,0,6,6],24,True),-1.1,1.1,.5,[circle(4.2,12,(0,15))]).xf(np.stack([d,u,np.cross(d,u)],1),q0+o*(k*5.4)),'chrom')
    c=q0+u*15;p+=bolt(8,13,5.2).xf(aim(o),c+o*6.6);p+=bolt(8,13,5.4,typ='mutter',ueber=3).xf(aim(-o),c-o*6.6);SH=S5.SHO;t=V3([128,SH[1],SH[2]]);xk=max(136.,min(c[0],168.))
    v=[t+[0,-36,2],(132,-536,626),(134+(xk-134)*.35,-562,c[2]+(626-c[2])*.66),(134+(xk-134)*.8,-568,c[2]+(626-c[2])*.36),c+u*30-d*2];p.add(tube(V3(v,float),4.7,14,fil=[0,22,60,60,0],step=16),'chrom');flachende(p,t,V3(v[1],float)-t,(1,0,0),'chrom');flachende(p,c,V3(v[-1])-c,o,'chrom');p+=bolt(10,17,7,dreh=20).xf(aim((1,0,0)),t+[1.9,0,0])
    p+=AP.muendung(b,L+3,18.6,1.8,70,'alu',.8);p.add(rev([(18.4,-3),(22.9,.2)],34).flip().xf(b.M(L),b.p(L)),'alu')
    B.an('frame',p);B.mk('fx_exhaust','frame',b.p(L+3),b.d(L-2))
def kreisnaht(o,n,r,k=1.6,schuppe=3.6):
    """umlaufende geschuppte Raupe um den Punkt o, senkrecht zu n"""
    M=aim(unit(V3(n,float)));m=max(20,int(2*math.pi*r/schuppe));t=np.arange(m*3+1)*2*math.pi/(m*3);R=k*np.choose((np.arange(m*3+1))%3,[1.1,1.,.72]);R[-1]=R[0];return tube(V3([o+M@V3([r*math.cos(x),r*math.sin(x),0]) for x in t]),R,6,caps=None,exakt=True)
# ================================================================ Kruemmer
def feder2(p,k,b,R=27.4,wk=(28,152),l=(-27,31),r=(16.,18.),m='edelstahl'):
    """Zugfedern von einer Oese am Kruemmer zu einer Oese am Auspuffrohr, frei ueber der Schelle"""
    L=k.l
    for w in wk:
        a,n=k.lage(L+l[0],w,R);c,o=b.lage(l[1],w,R);d=unit(c-a);t=(c-a)
        for q,e,ri,nn in((a,-d,r[0],n),(c,d,r[1],o)):
            h=R-ri+.0;q0=q-nn*h;f=np.cross(nn,d);M=np.stack([d,nn,np.cross(d,nn)],1);p.add(ext(fillet([(-6,-.4),(6,-.4),(3.8,h+3.2),(-3.8,h+3.2)],[0,0,3.4,3.4],24,True),-1.,1.,.4,[circle(1.7,10,(0,h))]).xf(M,q0),m)
        l_=float(np.linalg.norm(t));x0,x1=9.,l_-9.;p.add(spring(a+d*x0,a+d*x1,3.4,.8,10,5,8),'stahl')
        for q,e in((a,d),(c,-d)):p.add(tube([q+e*(x0+1)+n*1.6,q+e*(x0-2.5),q+e*2.2-n*1.2,q-e*1.6,q-e*1.2+n*2.2,q+e*2.0+n*2.0],.8,6,fil=[0,2,1.6,1.4,1.4,0]),'stahl')
    return p
def mutter_vorn(p,k,m='edelstahl',R=20.6,s=26.6):
    """Ueberwurfmutter mit Nuten fuer den Hakenschluessel, sitzt vor dem Auslass des Zylinders"""
    M=k.M(s);o=k.p(s);n=8;t=[];
    for i in range(n):
        a=2*math.pi*i/n
        for q,r in((-.30,R),(-.13,R),(-.11,R-2.2),(.11,R-2.2),(.13,R),(.30,R)):t.append((r*math.cos(a+q),r*math.sin(a+q)))
    p.add(ext(V3(t),-4.7,4.7,.7,[circle(15.0,28)],k=2).xf(M,o),m,.45);return p
def krm(B,art):
    """Kruemmer je Teil-id: gleicher Anschluss vorn (15,2) und hinten (Kugelsitz 18,6), dazwischen eigene Dicke, Werkstoff, Naehte"""
    g=anlage(B.bike);k=g.k;L=k.l;w=k.weg;b=g.w['stock'];p=P();kr=15.2
    def seg(n,x0=36.,x1=None):x1=x1 or L-24;return [x0+(x1-x0)*i/n for i in range(n+1)]
    def bunt(J,tief,breit,kopf,fern):return lambda V:np.clip(np.maximum(np.clip(kopf-w(V)/fern,0,1),tief*np.exp(-(np.min(np.abs(w(V)[:,None]-V3(J)[None]),1)/breit)**2) if len(J) else 0),0,1)
    if art=='28k':                                                                # Serienrohr, 80 mm herausgesaegt, mit aufgeschobener Muffe und Schelle wieder zusammengesetzt
        x=L-96.;p.add(AP.haut(k,[(0,kr),(x,kr)],(),32,None,30.),'chrom',dict(b=lambda V:np.clip(.34-w(V)/260.,0,1),oel=.12));p.add(AP.haut(k,[(x+3,15.2),(L,15.2)],(),32,None,20.),'chrom',dict(oel=.1));p+=g._bund(15.2,'chrom',9,dict(b=.1,oel=.2))
        p.add(AP.haut(k,[(x-23,15.3),(x-22.4,16.9),(x+29.4,16.9),(x+30,15.3)],(),34,None,14.),'edelstahl',.12);p.add(AP.raupe(k,x+30.4,15.8,.8),'edelstahl',.4)
        p+=AP.schelle(k,x-14,16.8,10,'stahl',60);p.add(lathe([(15.3,-3.4),(19.4,-3.4),(19.4,3.4),(15.3,3.4)],36,.7).xf(k.M(25.4),k.p(25.4)),'chrom',.3)
    elif art in('32','32l'):
        J=[L-24.] if art=='32' else [L*.36,L*.63,L-24.];p.add(AP.haut(k,[(0,kr),(30,kr),(38,16.),(L,16.)],J,34,None,30.),'edelstahl',bunt(J,.42,8.,.74,L*.62));p+=g._bund(16.,'edelstahl');mutter_vorn(p,k)
        for x in J:p.add(AP.raupe(k,x,16.,.75),'edelstahl',.42)
        if art=='32l':                                                             # verschiebbares Zwischenstueck
            x0,x1=L*.36,L*.63;p.add(AP.haut(k,[(x0,16.),(x0+2,17.5),(x1-2,17.5),(x1,16.)],(),36,None,26.),'edelstahl',lambda V:np.clip(.50-w(V)/L*.5,0,1));p+=AP.schelle(k,x0+13,17.4,9,'chrom',20);p+=AP.schelle(k,x1-13,17.4,9,'chrom',20)
        feder2(p,k,b)
    elif art in('36','36l'):
        z=L*.42 if art=='36' else L-26.;n=5 if art=='36' else 9;J=seg(n);r=lambda x:float(np.interp(x,[0,34,z,L-14,L],[kr,kr,18.,18.,18.]));m='edelstahl' if art=='36' else 'heiss'
        p.add(AP.segmente(k,[0]+J+[L],r,36,1.5),m,bunt(J,.60 if art=='36' else .8,7.,.80,L*.8));p+=g._bund(18.,m,8,.3);mutter_vorn(p,k,m,20.4)
        for x in J:p.add(AP.raupe(k,x,r(x),1.0 if art=='36' else 1.25),m,.5)
        feder2(p,k,b,28.4,r=(18.,18.))
    elif art in('ti34','ti40'):
        R=17. if art=='ti34' else 20.;n=11 if art=='ti34' else 14;J=seg(n,36.,L-30);r=lambda x:float(np.interp(x,[0,34,74,L-30,L-10,L],[kr,kr,R,R,min(R,18.4),min(R,18.4)]))
        p.add(AP.segmente(k,[0]+J+[L-12,L],r,36,1.2),'titan',lambda V:np.clip(np.maximum(.16+.40*(1-w(V)/L)**1.5,.96*np.exp(-(np.min(np.abs(w(V)[:,None]-V3(J)[None]),1)/7.)**2)),0,1));p+=g._bund(min(R,18.4),'titan',8,.45);mutter_vorn(p,k,'titan',20.2)
        for x in J:p.add(AP.raupe(k,x,r(x),.8),'titan',.62)
        feder2(p,k,b,28.0 if R<18 else 30.2,(28,152,270) if art=='ti40' else (28,152),r=(min(R,20.),18.),m='titan')
    else:                                                                          # Hitzeband
        R=16. if art=='band32' else 18.;x0,x1=36.,L-26.;p.add(AP.haut(k,[(0,kr),(30,kr),(38,R),(L,R)],(),26,None,30.),'edelstahl',lambda V:np.clip(.9-w(V)/60.,0,1));p+=g._bund(R,'edelstahl');mutter_vorn(p,k);st='hitzeband' if art=='band32' else 'gummi'
        p.add(AP.wickel(k,x0,x1,R+.5,17. if art=='band32' else 24.),st,(lambda V:np.clip(1-w(V)/(L*.42),0,1)**1.5) if art=='band32' else None)
        for x in((x0+7,x1-7) if art=='band32' else (x0+7,L*.38,L*.66,x1-7)):
            p.add(lathe([(R+2.6,-2.6),(R+4.0,-2.6),(R+4.0,2.6),(R+2.6,2.6)],34,.4).xf(k.M(x),k.p(x)),'edelstahl');q,n=k.lage(x,38,R+4.);t=unit(np.cross(k.d(x),n));p.add(ext(rrect(8,8,1.5),-.6,3.4,.8).xf(aim(n,k.d(x)),q),'edelstahl');p.add(ext(rrect(4.4,15,1),0,.6,.2).xf(aim(unit(n*.8+t*.6),k.d(x)),q-t*7+n*2.4),'edelstahl')
        feder2(p,k,b,R=27.4 if R<17 else 28.4,r=(R,18.))
    B.an('frame',p)
for _i in('28k','32','32l','36','36l','ti34','ti40','band32','band36'):
    teil('kruemmer','krm_'+_i,SM)(lambda B,a=_i:krm(B,a))
# ================================================================ Vergaser  (Vergaserbezug wie moped_lib.carb: Bohrungsmitte, +y = Motor, Mischkammer lehnt mit NEIG)
import moped_lib as ML
NEIG=ML.NEIG;CA=V3([0,-68,144.])
VKIND={'21m':(16.6,'VM20'),'24':(18.2,'VM24'),'26':(19.4,'VM26')}
_LL=lambda x,y,z:V3([x,y+NEIG*z,z])
_VU=unit((0,NEIG,1));_VM=aim(_VU,(0,1,0))
def kordel(r,h,n=56,t=.45,bev=1.2):return ext(V3([((r+(t if i%2 else -t))*math.cos(2*math.pi*i/n),(r+(t if i%2 else -t))*math.sin(2*math.pi*i/n)) for i in range(n)]),0,h,bev,k=2)
def anschluesse(p,hk,mk,choke='zug'):
    """Tuelle des Gaszugs, Startvergaser mit Zug, Benzinnippel: Enden dort, wo Zuege und Schlauch des Mopeds ankommen"""
    o=_LL(0,12,hk);p.add(lathe([(6.2,-1),(6.2,3),(5.2,4),(5.2,9),(4.2,10),(0,10)],24,.6).xf(_VM,o),'messing');h=88-hk
    p.add(lathe([(7.2,1.),(7.6,2.4),(7.4,h*.30),(6.3,h*.36),(6.7,h*.58),(5.4,h*.8),(4.4,h*.95),(3.4,h)],20,.7).xf(_VM,o),'gummi')
    q=_LL(0,-9,27);p.add(hexa(13,6,1).xf(_VM,q),'messing');p.add(lathe([(5.2,5.6),(5.2,9),(6.2,9.4),(6.2,15),(5,18),(4.6,25),(3.4,33),(2.6,37)],16,.6).xf(_VM,q),'gummi')
    q=_LL(-15,-3,14);p.add(lathe([(0,0),(3.4,0),(3.4,7),(4.1,8),(3.3,10),(4.1,12),(3.2,14),(3,17),(0,17)],14,.4).xf(_VM,q),'messing')
def ueberlauf(p,start,m='schlauch'):
    """duenne Ueberlaufschlaeuche, enden offen hinter der Schwimmerkammer"""
    for q in start:p.add(tube(spline(V3(q,float),18),2.3,8,caps='flat'),m)
UEB=[[_LL(-13,-13,-9),_LL(-17.5,-23,-10),_LL(-18,-27,-18),_LL(-18,-28.5,-30)],[_LL(13,-13,-9),_LL(17.5,-23,-10),_LL(18.4,-27,-18),_LL(18.4,-28.5,-31)]]
def runder(p,rs,m,gold):
    """Rundschieber-Vergaser (VM-Bauart): runde Mischkammer mit schwarzer Schraubkappe, flache Schwimmerkammer mit vier Schrauben, schwarzer Startknopf links, Standgasschraube mit Feder rechts"""
    hk=40.;rb=rs-1.6
    def f(x,y,z):
        yy=y-NEIG*z;d=s_cyl(x,y,z,(0,-33.6,0),(0,-24,0),17.5,1.);d=smin(d,s_cyl(x,y,z,(0,-26,0),(0,-21,0),min(rs+4.4,22.8),1.4),1.);d=smin(d,s_cyl(x,y,z,(0,-26,0),(0,28,0),rb,1.4),2.5)
        d=smin(d,s_cyl(x,yy,z,(0,12,-13),(0,12,hk),rs,1.3),4);d=smin(d,s_cyl(x,yy,z,(0,12,hk-7),(0,12,hk),rs+1.5,.8),1.2)
        d=smin(d,s_box(x,yy,z,(.4,5,-12.6),(21.4,24.5,2.2),4.2),2.2);d=smin(d,s_box(x,yy,z,(0,-2,-7),(13,20,6),4),4)
        d=smin(d,s_cyl(x,yy,z,(0,-9,-8),(0,-9,27),7.4,1.),3);d=smin(d,s_cyl(x,yy,z,(-15,-3,-8),(-15,-3,14.4),5.8,1.),3)
        d=smin(d,s_cyl(x,yy,z,(8,8,8),(26,8,13),5.2,.9),2.4);d=smin(d,s_cyl(x,yy,z,(8,-7,-3),(24,-7,-3),4.8,.9),2.4);d=smin(d,s_cyl(x,yy,z,(-24,13,3),(-8,13,3),6.6,1.),2.6)
        d=smin(d,s_cyl(x,y,z,(0,26,0),(0,37,0),18.2,1.2),1.8);d=smin(d,s_box(x,y,z,(0,31,18.5),(4.6,4.2,7),1.2),1.4)
        return smax(d,-s_box(x,yy,z,(0,30.4,14),(20,2.,8),.4),.4) if gold else d
    p.add(sdf_geo(f,(-32,-37,-19),(32,42,hk+5),1.35,tris=5200),m)
    def b(x,y,z):
        yy=y-NEIG*z;d=smax(s_box(x,yy,z,(.4,5,-24.6),(20.6,23.4,9.2),7.),z+15.4,.6);d=smin(d,s_box(x,yy,z,(.4,5,-17.2),(21.4,24.5,1.7),4.),1.4)
        for a in(1,-1):
            for c in(1,-1):d=smin(d,s_cyl(x,yy,z,(a*17.2+.4,5+c*20.4,-22.5),(a*17.2+.4,5+c*20.4,-15.6),4.,.7),1.4)
        return smin(d,s_cyl(x,yy,z,(0,5,-34.5),(0,5,-30),9.4,1.2),1.6)
    p.add(sdf_geo(b,(-27,-26,-37),(27,34,-14),1.35,tris=2600),m);p.add(_g0(ext(rrect(41.6,47.8,8)+[.4,5],-15.7,-14.6,0,k=1)),'gummi')
    for a in(1,-1):
        for c in(1,-1):p+=bolt(4,7,3,typ='slot').xf(aim((0,0,-1)),_LL(a*17.2+.4,5+c*20.4,-22.5))
    o=_LL(0,12,hk+.3);p.add(rev([(rs-.4,-1),(rs-.4,.6)],36).xf(_VM,o),'gummi');p.add(kordel(rs+1.2,10.5,48,.7,1.6).xf(_VM,o),'plastik');p.add(lathe([(rs-1,10),(rs-3.4,12.6),(7.4,13.6),(7.4,15.5),(0,15.5)],30,.8).xf(_VM,o),'plastik');anschluesse(p,hk+14.5,m)
    q=_LL(-24,13,3);p.add(rev([(4.4,0),(4.4,3),(3,3.4),(3,9),(7.8,9.6),(8.4,11.),(8.4,15.6),(7.4,17),(0,17.4)],26).xf(aim((-1,0,0)),q),'plastik')                       # Startknopf
    s='messing' if gold else 'schraube';e=unit((1,0,.28));q=_LL(26,8,13);p.add(spring(q-e*.5,q+e*6.4,3.6,.6,5,6,10),'stahl');p.add(rev([(2.4,-1),(2.4,6.4),(4.6,6.6),(4.6,10.2),(4,10.8),(0,10.8)],20).xf(aim(e),q),s);p.add(ext(rrect(7,1.2,.2),0,.5,0).xf(aim(e,(0,1,0)),q+e*10.5),'schwarz')
    p+=bolt(5,8,3.2,washer=False,typ='slot',m='messing').xf(aim((1,0,0)),_LL(24,-7,-3))
    p+=bolt(5,8.4,4).xf(aim((1,0,0)),(4.6,31,21.6));p+=bolt(5,8.4,4,typ='mutter').xf(aim((-1,0,0)),(-4.6,31,21.6))
    ueberlauf(p,UEB);return p
def _g0(g):
    V=g.V.copy();V[:,1]+=NEIG*V[:,2];return Geo(V,g.T,g.UV)
def flach(p,k,m,kap,pj):
    """Flachschieber-Vergaser (PWK-Bauart): hohe D-foermige Schieberkammer mit ovalem Deckel und zwei Schrauben, grosser Trichterflansch; pj = Zusatzduese fuer Vollgas mit Schlauch"""
    hk=43.;a,c=18.6*k,12.4*k
    def f(x,y,z):
        yy=y-NEIG*z;d=s_cyl(x,y,z,(0,-33.6,0),(0,-24,0),17.5,1.);d=smin(d,s_cyl(x,y,z,(0,-26,0),(0,-20.4,0),23.4,1.8),1.);d=smin(d,s_cyl(x,y,z,(0,-24,0),(0,28,0),17.6,1.4),2.5)
        d=smin(d,s_box(x,yy,z,(0,12,(hk-14)/2),(a,c,(hk+14)/2),6.5),3.5);d=smin(d,s_box(x,yy,z,(0,12,hk-3.2),(a+3.2,c+1.6,3.2),5.),1.6)
        d=smin(d,s_box(x,yy,z,(.4,5,-12.6),(21.4,23.6,2.2),7.),2.2);d=smin(d,s_cyl(x,yy,z,(0,-9,-8),(0,-9,27),7.4,1.),3);d=smin(d,s_cyl(x,yy,z,(-15,-3,-8),(-15,-3,14.4),5.8,1.),3)
        d=smin(d,s_cyl(x,yy,z,(8,10,4),(26,10,7),5.4,.9),2.4);d=smin(d,s_cyl(x,yy,z,(8,-12,1),(25,-14,1),5.,.9),2.4)
        for v in(-1,1):d=smin(d,s_box(x,yy,z,(v*(a-.6),12,14),(2.2,3.2,17),1.2),1.6)
        d=smin(d,s_cyl(x,y,z,(0,26,0),(0,37,0),18.2,1.2),1.8);return smin(d,s_box(x,y,z,(0,31,18.5),(4.6,4.2,7),1.2),1.4)
    p.add(sdf_geo(f,(-32,-37,-19),(32,42,hk+3),1.35,tris=5600),m)
    def b(x,y,z):
        yy=y-NEIG*z;d=smax(s_box(x,yy,z,(.4,5,-24.8),(20.6,22.6,9.),9.),z+15.4,.6);d=smin(d,s_box(x,yy,z,(.4,5,-17.2),(21.4,23.6,1.7),7.),1.4);return smin(d,s_cyl(x,yy,z,(0,-20,-25),(0,-12,-25),7.,1.),2.)
    p.add(sdf_geo(b,(-26,-26,-36),(26,34,-14),1.35,tris=2300),m if not pj else 'gefraest');p.add(_g0(ext(rrect(41.8,46.2,14)+[.4,5],-15.7,-14.6,0,k=1)),'gummi');p+=bolt(12,15,4.5,washer=False,m='messing').xf(aim((0,-1,0)),_LL(0,-20,-25))
    for x,y in((17.2,22),(-16.4,22),(17.2,-12),(-16.4,-12)):p+=bolt(4,7,2.6,typ='slot').xf(aim((0,0,-1)),_LL(x,y,-18.7))
    M=np.stack([V3([1.,0,0]),np.cross(_VU,[1.,0,0]),_VU],1);o=_LL(0,12,hk);oval=fillet([(-a-3.2,-c-1.6),(a+3.2,-c-1.6),(a+3.2,c+1.6),(-a-3.2,c+1.6)],[9]*4,16,True)
    p.add(ext(oval,.1,1.1,0,k=1).xf(M,o),'gummi');p.add(ext(oval,1.1,6.2,1.3,k=2).xf(M,o),kap);p.add(ext(rrect(20*k,17*k,6),6,10.4,1.4,k=2).xf(M,o),kap)
    for v in(-1,1):p+=bolt(4,7,2.8,typ='inbus').xf(aim(_VU),o+_VU*6.3+V3([v*(a-1.4),0,0]))
    anschluesse(p,hk+10.,m)
    q=_LL(26,10,7);p.add(spring(q-V3([.5,0,0]),q+V3([6,0,0]),3.8,.6,5,6,10),'stahl');p.add(rev([(2.4,-1),(2.4,6.),(5.,6.2),(5.,10.6),(4.2,11.2),(0,11.2)],20).xf(aim((1,0,0)),q),'messing');p+=bolt(5,8,3.2,washer=False,typ='slot',m='messing').xf(aim((1,-.08,0)),_LL(25,-14,1))
    p+=bolt(5,8.4,4).xf(aim((1,0,0)),(4.6,31,21.6));p+=bolt(5,8.4,4,typ='mutter').xf(aim((-1,0,0)),(-4.6,31,21.6))
    ueberlauf(p,UEB)
    if pj:                                                                           # Power-Jet: Schlauch von der Schwimmerkammer hoch in den Trichter
        p.add(rev([(4.6,-2),(4.6,4),(3.2,5),(3.2,11),(0,11)],16).xf(aim((1,0,0)),_LL(21,16,-25)),'messing');z=V3([12,-23.4,20.]);n=unit((.5,0,.86));p.add(rev([(5.2,-4),(5.2,3),(3.4,4),(3.4,11),(0,11)],16).xf(aim(n),z),'messing')
        p.add(tube(spline(V3([_LL(30,16,-25),_LL(37,15,-23),_LL(41,4,-8),(38,-16,14),(27,-23,30),z+n*9]),34),3.1,10,caps='flat'),'schlauch')
    return p
def verg(B,p):
    en=S5.EN;p=ML.manifold()+p.xf(t=CA);B.an('frame',p.xf(t=en))
@teil('vergaser','ver_21m',SM)
def _(B):verg(B,runder(P(),16.6,'zinkguss',False))
@teil('vergaser','ver_24',SM)
def _(B):verg(B,runder(P(),18.0,'motor',False))
@teil('vergaser','ver_26',SM)
def _(B):verg(B,runder(P(),19.2,'alu',True))
@teil('vergaser','ver_28',SM)
def _(B):verg(B,flach(P(),1.0,'motor','schwarz',False))
@teil('vergaser','ver_32',SM,farbe=['#b01216',.75,.3])
def _(B):verg(B,flach(P(),1.1,'grauguss','rot',True))
def bvf(kind,st):
    """BVF-Rennvergaser: Bauart wie Serie (gleiche Aussenmasse), groessere Bohrung, andere Kappe"""
    k={'19':1.07,'21':1.14}[kind];return P(*[(g,st.get(m,m),b) for g,m,b in ML.carb(kind).xf(S=(1/k,)*3).it])
@teil('vergaser','ver_19',SM)
def _(B):verg(B,bvf('19',{}))
@teil('vergaser','ver_21',SM)
def _(B):verg(B,bvf('21',{'motor':'alu','rot':'plastik'}))
# ================================================================ Luftfilter: haengt am Vergaser im offenen Herzkasten (der Serien-Luftkasten verschwindet)
VH=V3([0,-34,0])                                                                    # hinteres Vergaserende im Vergaserbezug
def gummiknie(p,w,schelle=True):
    """Gummistutzen mit Schlauchschelle vom Vergaserende entlang des Wegs w (Vergaserbezug)"""
    p.add(tube(spline(V3(w,float),22),[(0,20.2),(.10,20.4),(.12,19.6),(.86,20.6),(1,22.)],30,caps=None),'gummi')
    p.add(rev([(17.7,-.1),(20.2,-.1)],30).xf(aim(unit(V3(w[0],float)-V3(w[1],float))),w[0]),'gummi')
    a=V3(w[0],float);d=unit(V3(w[1],float)-a)
    if schelle:p.add(lathe([(19.9,-4.2),(21.4,-4.2),(21.4,4.2),(19.9,4.2)],40,.5).xf(aim(d),a+d*6.),SCHR,.35);p.add(ext(rrect(11,8,2),-3.6,4.6,1).xf(aim((-.35,0,1),d),a+d*6+V3([-.35,0,1])*21.),SCHR,.3);p+=bolt(5,8,3.4,typ='slot',washer=False).xf(aim((1,0,.35)),a+d*6+V3([-.35,0,1])*22+V3([5.6,0,2.]))
def filterkegel(p,o,d,L,r0,r1,stoff='rot',kappe='chrom',falten=34,sockel=22.):
    """Faltenfilter: Gummisockel, gefaltetes Gewebe unter Drahtgitter, Deckel"""
    M=aim(d);n=falten*2;R=[]
    p.add(lathe([(sockel-3,-9),(sockel,-9),(sockel+1,-3),(r0+1,0),(r0+2.4,2),(r0+2.4,10),(r0,12),(r0-7,12)],44,1.2).xf(M,o),'gummi')
    for z,q in((9.,1.),(11.,1.),(L-10.,1.),(L-7,.6)):
        r=r0+(r1-r0)*z/L;a=np.arange(n)*2*math.pi/n;x=(r-1.2)+np.where(np.arange(n)%2,2.2*q,-1.6*q);R.append(np.stack([x*np.cos(a),x*np.sin(a),np.full(n,z)],1))
    p.add(loft(R).xf(M,o),stoff)
    for i in range(1,6):z=10+(L-20)*i/6.;r=r0+(r1-r0)*z/L+1.3;p.add(rev([(r-.3,-.5),(r+.5,0),(r-.3,.5)],36).xf(M,V3(o)+M@V3([0,0,z])),'stahl')
    p.add(lathe([(r1-6,L-9),(r1+1.4,L-9),(r1+2.2,L-7),(r1+2.2,L-1.5),(r1-1,L+1.6),(r1-8,L+2.6),(0,L+2.6)],44,1.2).xf(M,o),kappe);return p
def luft(B,p):B.an('frame',p.xf(t=S5.EN+CA))
# Platz hinter dem Vergaser: bis zum Sattelrohr rund 45 mm, seitlich vor den Seitendeckeln frei (y > -70)
@teil('luftfilter','luf_sport',SM,aus=['luftkasten_serie'],farbe=['#a3171b',0.,.78])
def _(B):
    """abgewinkelter Kegelfilter: Gummiknie, rotes Gewebe, Chromdeckel, schaut links am Vergaser vorbei nach aussen"""
    p=P();d=unit((-.71,.68,.16));w=[VH+[0,2,0],VH+[0,-9,1],VH+[-6,-18.5,4.5],VH+[-18,-22,9.5],VH+[-27,-17.5,13]];gummiknie(p,w);luft(B,filterkegel(p,V3(w[-1])+d*8,d,54.,25.,20.))
@teil('luftfilter','luf_schaum',SM,aus=['luftkasten_serie'],farbe=['#c9552e',0.,.95])
def _(B):
    """Doppelschaum: grober Schaum aussen, feiner innen, schwarze Platten, sitzt flach und quer hinter dem Vergaser"""
    p=P();w=[VH+[0,2,0],VH+[0,-4,.5],VH+[0,-7,1],VH+[0,-10,1.5]];gummiknie(p,w,False);n=84;R=[];C=V3([0,0,17.5]);a=np.arange(n)*2*math.pi/n
    p.add(lathe([(19.9,-3),(21.4,-3),(21.4,3),(19.9,3)],40,.5).xf(aim((0,-1,0)),VH+[0,-1.5,0]),SCHR,.35)
    def oval(k,f=1.):
        g=1+.006*np.sin(a*9+k*1.3)+.005*np.sin(a*17+k*2.1);return 51*f*g*np.sign(np.cos(a))*np.abs(np.cos(a))**.72,25.5*f*g*np.sign(np.sin(a))*np.abs(np.sin(a))**.72
    def lage(y0,y1,f,m):
        R=[]
        for k,(t,q) in enumerate(((0,.86),(.08,.955),(.22,1.),(.42,1.012),(.6,1.01),(.78,1.),(.92,.955),(1,.86))):
            x,z=oval(k+y0,f*q);R.append(np.stack([x,np.full(n,VH[1]+y0+(y1-y0)*t),z],1))
        p.add(loft(R).xf(t=C),m)
    lage(-11.,-37.,1.,'rot');lage(-36.,-42.5,.93,'schwarz')
    x,z=oval(0,.9);e=np.stack([x,z],1);XZ=np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1)
    p.add(ext(ccw(e),8.6,12.,1.2,k=2).xf(XZ,VH+C),'plastik');p.add(ext(ccw(e*.93),41.6,44.6,1.2,k=2).xf(XZ,VH+C),'plastik')
    for x in(-33,33):p+=bolt(5,8.4,3.2,typ='slot').xf(aim((0,1,0)),VH+C+[x,-8.6,0])
    luft(B,p)
@teil('luftfilter','luf_race',SM,aus=['luftkasten_serie'])
def _(B):
    """offener Ansaugtrichter: poliertes Alu mit gerolltem Rand und feinem Drahtgitter, direkt auf den Vergaser geklemmt"""
    p=P();d=unit((-.62,-.72,.30));w=[VH+[0,2,0],VH+[0,-7,1.5],VH+[-3.5,-14,5],VH+[-9,-20.5,9]];gummiknie(p,w);M=aim(d,(0,0,1));o=w[-1]-d*3
    pr=[(19.2,0),(20.6,0),(20.6,3),(19.8,4),(20.,8),(21.,13),(23.2,18),(26.2,21.6),(28.8,22.6),(29.8,21.2),(29.,19.8),(27.8,19.6)]
    p.add(rev(pr,60).xf(M,o),'alu');p.add(rev([(17.2,0),(17.6,8),(18.8,14.6),(21.4,20),(25.,23.),(28.8,22.6)],60).flip().xf(M,o),'alu');p.add(rev([(0,1.),(17.4,1.)],28).flip().xf(M,o),'plastik')
    for i in range(-5,6):                                                         # Drahtgitter, leicht gewoelbt
        u=i*3.7;h=math.sqrt(max(21.6**2-u*u,0))
        for q in(0,1):p.add(tube([o+M@V3([*((u,v) if q==0 else (v,u)),18.6+(1-(u*u+v*v)/470.)*2.8+q*.5]) for v in np.linspace(-h,h,5)],.5,5,caps=None),'stahl')
    luft(B,p)
@teil('luftfilter','luf_box',SM,aus=['luftkasten_serie'])
def _(B):
    """Airbox: schwarzer Kasten rund um das Sattelrohr im Herzkasten, grosse Muffe zum Vergaser, vorn links und rechts je eine Lufthutze mit Lamellen"""
    q=S5.EN+CA;p=P();gummiknie(p,[VH+[0,2,0],VH+[0,-6,.5],VH+[0,-12,3],VH+[0,-19,6]]);k=P()
    au=lambda y0,y1:fillet([(-50,y0),(50,y0),(50,y1),(-50,y1)],[9,9,14,14],20,True)
    k.add(ext(au(-298,-71),430,482,3.,[ccw(rrect(54,92,12)+[0,-141])],k=3),'plastik')                          # Unterteil, das Sattelrohr laeuft durch die Aussparung
    k.add(ext(fillet([(-49,-298),(49,-298),(49,-104),(29,-104),(29,-188),(-29,-188),(-29,-104),(-49,-104)],[14,14,8,6,14,14,6,8],20,True),481,612,4.,k=3),'plastik')
    k.add(ext(au(-300,-69.6),477,481,1.2,[ccw(rrect(56,96,12)+[0,-141])],k=1),'plastik')                       # Trennfuge mit Falz
    k.add(rev([(20.6,-3),(23.4,-3),(23.4,3),(20.6,3)],44).xf(aim((0,1,0)),V3([0,-69.5,443.])),'gummi')
    for s in(-1,1):                                                                 # Lufthutzen: kommen vorn um die Seitendeckel herum
        e=V3([s*(64 if s<0 else 57),-38 if s<0 else -46,459]);w=spline(V3([(s*33,-84,455),(s*40,-72,456),(s*51,-58,457),e]),14);k.add(sweep(w,rrect(30,46,9),up=(0,0,1)),'plastik')
        d=unit(w[-1]-w[-3]);M=aim(d,(0,0,1));f=rrect(33,49,10);i=rrect(26.6,42.6,7);k.add(ext(f,-1.6,3.4,1.3,[ccw(i)],k=2).xf(M,e),'plastik');k.add(ext(i,-1.,.2,0).xf(M,e),'schwarz')
        q_=np.cross(d,(0,0,1.))
        for j in range(5):k.add(ext(rrect(27.4,2.2,.9),-1.6,2.,.5,k=1).xf(aim(unit(d+V3([0,0,-.5])),q_),e+d*1.8+V3([0,0,-17+j*8.5])),'plastik')
        for z in(436,476):k+=bolt(4,7,2.6,typ='inbus').xf(aim((0,1,0)),V3([s*24.,-71,z]))
    for x,y in((-40,-90),(40,-90),(-42,-280),(42,-280)):
        if y<-200:k+=bolt(5,8,3,typ='slot').xf(aim((0,0,1)),V3([x*.9,y,612]))
    p.it+=[(g.xf(t=-q),m,b) for g,m,b in k.it];luft(B,p)
# ================================================================ Bremsen
import teile_zub_rad as RAD
from shapely.ops import unary_union as _UU
from shapely.geometry import Point as _PT,Polygon as _PG
AX=RAD.AX;AF,AR,FR=S5.AF,S5.AR,S5.FR;HX=ML.HX;fp,fk=S5.fp,S5.fk;_FA=117.0               # Gabelrohr zeigt von der Achse nach 117 Grad (von +y ueber +z)
def _wp(r,w):return (r*math.cos(rad(w)),r*math.sin(rad(w)))
def _ring(g):return ccw(V3(g.exterior.coords)[:-1])
def _huelle(*q):return _UU([_PT(*a[:2]).buffer(a[2],quad_segs=12) for a in q]).convex_hull
def scheibennabe(p,f,farbe,s,sitz,e=37.):
    """Alunabe fuer die Scheibe: Flansche dort, wo die Speichen der Serie enden. s = Seite der Scheibe"""
    q=P();F=[_wp(54.,360/7*i) for i in range(7)]
    for a,b in((-32.4,-27.6),(26.6,31.4)):q.add(ext(circle(79.5,60),a,b,.9,k=1,glatt=[circle(13.,16,c) for c in F]),farbe)
    q.add(rev([(15,-e),(27,-e),(28.5,1.5-e),(29.5,-30),(31.5,-26),(27,-19),(26,0),(27,19),(32,25.5),(33,32),(47,36),(47,sitz),(15,sitz)],48),farbe);q.add(rev([(6.4,-e-.3),(14,-e-.3),(15,.7-e),(15,2.7-e),(6.4,2.7-e)],30),'schwarz')
    p.it+=(q if s>0 else q.xf(np.diag([1.,-1.,-1.]))).xf(AX,f).it
def halteplatte(p,o,xs,q,ziel,s,m,dick=4.6):
    """gefraester Sattelhalter in der Ebene (y,z): um die Achse, zwei Augen am Sattel, ein Arm zum Festpunkt"""
    A=(0,0,20.);t=(*ziel,10.);mi=(np.array(q[0])+np.array(q[1]))/2*.80
    g=_UU([_huelle(A,(*q[0],10.)),_huelle(A,(*q[1],10.)),_huelle((*q[0],8.),(*mi,8.),(*q[1],8.)),_huelle(A,t)]).buffer(5).buffer(-9).buffer(4)
    p.add(ext(_ring(g),xs,xs+dick,.8,[circle(7.5,20)]+[_ring(_PG(i)) for i in g.interiors],k=1).xf(AX,o),m)
    for a in q:p+=bolt(8,13,5,typ='inbus').xf(aim((s,0,0)),o+V3([xs+(dick if s>0 else 0),*a]))
    p+=bolt(8,13,5).xf(aim((-s,0,0)),o+V3([xs+(0 if s>0 else dick),*ziel]))
def loecherbild(R,b,n,art):
    if art==0:return [(R-7,n,2.9,0.),(R-15,n,2.9,180./n)]+([(R-23,n,2.6,0.)] if b>28 else [])
    return [(R-8,n,3.4,0.),(R-17,n,2.8,180./n)]+([(R-25,n,2.2,0.)] if b>32 else [])
def leitung(p,pts,n=40):
    """Bremsleitung: untere Enden wandern mit der Federung (Maske wie beim Serienzug)"""
    p.add(tube(spline(V3(pts,float),n),3.1,9,caps=None),'gummi_flex',lambda V:ML.sstep_(0,.85,np.clip(((fp(0,0,560)-V)@FR[:,2])/450,0,1)))
def vorderbremse(B,D,win,kolben,farbe,wellen=0,band=27.,stern=('schwarz',5,14.),n=24,art=0,nabe='gefraest',breit=None):
    """Scheibe rechts neben der Nabe, Sattel hinter dem rechten Gabelrohr, Halter an der Achse und mit Schelle am Tauchrohr"""
    f=AF;R=D/2;xs=47.;q=P();scheibennabe(q,V3([0,0,0.]),nabe,1,xs-2.4)
    d=RAD.scheibe(R,0,wellen,4.5,loecherbild(R,band,n,art),4.,ring=R-band,m='edelstahl',stern=(stern[1],30,stern[2],5.),nr=R-band+3.5,mast=stern[0]);RAD.ansatz(d,0,2.6,5,38);q+=d.xf(AX,(xs,0,0));B.an('wheel_f',q.xf(t=f),'__rv')
    p=P();Rs=R-6.;L=breit or 52.+26*kolben;p+=RAD.zange(Rs,win,farbe,kolben,1,L,innen=16.,radial=False).xf(AX,f+V3([xs,0,0]));sp=math.degrees((L/2-9)/Rs)
    a=[_wp(Rs-30,win+w*.9) for w in(-sp,sp)];ziel=_wp(76.,_FA);halteplatte(p,f,53.4,a,ziel,1,'gefraest' if nabe!='schwarz' else 'schwarz')
    for w,e in zip((-sp,sp),a):
        i=_wp(Rs-20,win+w*.8);p.add(tube([f+V3([53.2,*e]),f+V3([45.8,*e])],8.4,20),farbe);p.add(tube([f+V3([49.6,*e]),f+V3([49.6,*i])],6.2,14),farbe)       # Ohren der Zange
    p.add(rev([(7.6,49.8),(13.5,49.8),(14,50.3),(14,63.4),(7.6,63.4)],30).xf(AX,f),'stahl')      # Distanzbuchse Nabe - Gabelfuss
    s=P();s.add(lathe([(20.3,64),(24.6,64),(25.2,65),(25.2,87),(24.6,88),(20.3,88)],44,.5),'schwarz');s.add(ext(rrect(20,24,5),-31.,-22.,1.2,k=2).xf(aim((1,0,0),(0,0,1)),(0,0,76)),'schwarz')
    for g in(1,-1):s.add(ext(rrect(11,20,3),-3.4 if g>0 else -3.4,3.4,1,k=1).xf(aim((g,0,0),(0,0,1)),(g*3.9,-28.5,76)),'schwarz')
    s+=bolt(6,10,4).xf(aim((1,0,0)),(7.4,-28.5,76));p+=fk(s.xf(t=(HX,0,0)))
    w=win-sp+4;c=f+V3([xs+1.,*_wp(Rs+20,w)]);u=V3([0,*_wp(1.,w)]);p.add(tube([c,c+u*9],5.,14),'stahl');p+=bolt(10,14,5,typ='hex').xf(aim(u),c+u*9);h=unit(V3([.5,*_wp(1.,w-62)]))
    p.add(tube([c+u*6,c+u*6+h*15],3.7,12),'stahl');a0=c+u*6
    l=P();leitung(l,[a0+h*13,a0+h*30,fp(66,-54,(a0+h*30-AF)@FR[:,2]+50),fp(69,-50,300),fp(66,-42,390),fp(63,14,500),fp(61,37,545),fp(61,36,575)]);B.an('fork_lower',p,'__v');B.an('steer',l,'__s')
def hinterbremse(B,D,farbe,wellen=0,nabe='gefraest',stern='schwarz',band=24.):
    """Scheibe links am Hinterrad, kleine Zange ueber der Schwinge, Halter an der Achse, Stuetze zur Schwinge; Leitung nach vorn"""
    f=AR;R=D/2;xs=-46.;q=P();scheibennabe(q,V3([0,0,0.]),nabe,-1,43.4,34.6);d=RAD.scheibe(R,0,wellen,4.,loecherbild(R,band,20,1 if wellen else 0),4.,ring=R-band,m='edelstahl',stern=(5,30,13,5.),nr=R-band+3.5,mast=stern);RAD.ansatz(d,0,2.6,5,38)
    q+=d.xf(np.diag([1.,-1.,-1.])).xf(AX,(xs,0,0));B.an('wheel_r',q.xf(t=f),'__rh');p=P();win=62.;Rs=R-6;L=60.;p+=RAD.zange(Rs,win,farbe,1,-1,L,innen=14.,radial=False).xf(AX,f+V3([xs,0,0]));sp=math.degrees((L/2-9)/Rs)
    a=[_wp(Rs-28,win+w*.9) for w in(-sp,sp)];ziel=(74.,2.);halteplatte(p,f,-57.8,a,ziel,-1,'gefraest' if nabe!='schwarz' else 'schwarz')
    for w,e in zip((-sp,sp),a):p.add(tube([f+V3([-53.2,*e]),f+V3([-45.4,*e])],8.4,20),farbe);p.add(tube([f+V3([-49.,*e]),f+V3([-49.,*_wp(Rs-20,win+w*.8)])],6.,14),farbe)
    p.add(rev([(7.6,-75.),(13.5,-75.),(14,-74.5),(14,-49),(7.6,-49)],30).xf(AX,f),'stahl');z=f+V3([0,*ziel]);p.add(tube([z+[-57.8,0,0],z+[-76,0,0]],6.,16),'stahl')
    w=win-sp+4;c=f+V3([xs-1.,*_wp(Rs+18,w)]);u=V3([0,*_wp(1.,w)]);p.add(tube([c,c+u*8],4.8,14),'stahl');p+=bolt(10,14,4.6,typ='hex').xf(aim(u),c+u*8);h=unit(V3([-.35,.9,.25]));p.add(tube([c+u*5,c+u*5+h*14],3.6,12),'stahl')
    p.add(tube(spline(V3([c+u*5+h*12,c+u*5+h*34,(-68,-440,362),(-72,-372,384),(-74,-318,414),(-72,-296,440)]),30),3.,9,caps=None),'gummi');B.an('swingarm',p,'__h')
OHNE_V=['nabe__stock__v','bremszug__stock'];OHNE_H=['nabe__stock__h','bremsstange__stock']
@teil('bremsen','bre_scheibe',SM,aus=OHNE_V,mit=['bremsen__stock__h'])
def _(B):
    """Umbausatz 220 mm: runde gelochte Stahlscheibe, schwarzer Festsattel mit zwei Kolben"""
    vorderbremse(B,220,166.,2,'schwarz')
@teil('bremsen','bre_260',SM,aus=OHNE_V,mit=['bremsen__stock__h'],farbe=['#c08a24',.85,.3])
def _(B):
    """Umbausatz 260 mm: runde Scheibe mit goldenem Stern, schwarzer Festsattel"""
    vorderbremse(B,260,163.,2,'schwarz',0,31.,('rot',5,16.),28)
@teil('bremsen','bre_race',SM,aus=OHNE_V+OHNE_H,farbe=['#a81016',.55,.3])
def _(B):
    """Wellenscheiben rundum: vorn 260 mm mit rotem Vierkolbensattel, hinten 190 mm"""
    vorderbremse(B,258,163.,3,'rot',14,30.,('schwarz',5,15.),28,1,'schwarz',116.);hinterbremse(B,190,'rot',11,'schwarz')
@teil('bremsen','bre_rundum',SM,aus=OHNE_V+OHNE_H,farbe=['#1445b8',.8,.28])
def _(B):
    """grosse 300er Wellenscheibe vorn, 220er hinten, blaue Sterne und Saettel"""
    vorderbremse(B,300,161.,3,'rot',16,33.,('rot',6,16.),32,1,'gefraest',116.);hinterbremse(B,216,'rot',12,'gefraest','rot',27.)
# ================================================================ Gabeln (Gabelbezug: Achse = 0, z laeuft an den Rohren hoch, y nach vorn)
ZU,ZO=522.,712.                                                                     # untere und obere Gabelbruecke
def faltenbalg(z0,z1,ru,ro,r1,falten,m='gummi',unten=True):
    """Faltenbalg: spitze Falten mit runden Kaemmen, unten Bund ueber dem Tauchrohr, oben enger Kragen am Standrohr"""
    h=(z1-z0-22)/falten;pr=[(ru-2.2,z0),(ru+1.6,z0),(ru+1.6,z0+9),(ru+.2,z0+10.4)];fi=[0,1.2,1.2,1.]
    for i in range(falten):z=z0+11+i*h;t=i/max(falten-1,1);R=r1*(1-.10*t);pr+=[(R-6.6,z+h*.06),(R,z+h*.40),(R,z+h*.60),(R-6.6,z+h*.94)];fi+=[0,.9,.9,0]
    pr+=[(ro+3.2,z1-10),(ro+3.2,z1-1),(ro,z1)];fi+=[1.,1.,0];p=P((rev(fillet(pr,fi,45),32),m,None))
    for z in((z0+4.6,) if unten else ())+((z1-5.5,)):r=(ru+1.6 if z<z0+9 else ro+3.2);p.add(rev([(r,z-1.6),(r+.9,z-1.2),(r+.9,z+1.2),(r,z+1.6)],36),'schwarz')
    return p
def standrohr(z0,z1,m,kappe='chrom',r=16.):
    p=P((rev([(r,z0),(r,z1)],36),m,None));p.add(lathe([(r+1.4,z1-1),(r+1.4,z1+3),(r+.4,z1+4.2),(13,z1+4.6),(13,z1+6),(0,z1+6)],32,.8),kappe);p.add(hexa(19,6.5,1.).xf(rotm((0,0,1),11),(0,0,z1+5.6)),kappe);p.add(rev([(4,z1+12),(3.6,z1+13.4),(0,z1+13.6)],12),kappe);return p
def paar(p):return p.xf(t=(HX,0,0))+p.mir().xf(t=(-HX,0,0))
def fuss(p,m,ztub,ri=20.6):
    """Achsfuss mit Klemmschlitz wie Serie (gleiche Anschluesse fuer Achse, Ankerplatte und Kotfluegel)"""
    def f(x,y,z):
        r=np.sqrt(x*x+y*y);d=smax(r-20.9,np.abs(z-20)-24,4);d=smin(d,s_box(x,y,z,(0,-1,-7),(19,17,20),5),7);d=smin(d,s_cyl(x,y,z,(-22,0,0),(20,0,0),17.5,2.4),6);d=smin(d,s_box(x,y,z,(0,-23,-4),(8.5,9,10),3),5);d=smax(d,-(np.sqrt(y*y+z*z)-6.4),.8);return smax(d,-s_box(x,y,z,(0,-24,0),(30,20,1.1),.3),.6)
    p.add(sdf_geo(f,(-26,-36,-30),(26,26,50),1.7,tris=2200),m)
def achse(p):
    p.add(rev([(6,-HX-26),(6,HX+24)],16).xf(ML.AX),SCHR,.3)
    for s in(1,-1):
        p.add(rev([(13,0),(13,2.0),(12.3,2.6),(6,2.6)],28).xf(aim((s,0,0)),(s*(HX+20.2),0,0)),SCHR,.45);p+=(bolt(12,19,9.5,typ='hex',washer=False,dreh=12) if s>0 else bolt(12,19,10,typ='mutter',washer=False,ueber=8,dreh=41)).xf(aim((s,0,0)),(s*(HX+22.8),0,0));p+=bolt(8,13,5.4).xf(aim((0,0,-1)),(s*HX,-25,-14));p+=bolt(8,13,6,typ='mutter').xf(aim((0,0,1)),(s*HX,-25,6));p.add(lathe([(9.5,33.5),(9.5,HX-20)],22,0).xf(aim((s,0,0))),SCHR,.5)
def kotschelle(p,m,ri=20.,z=203.):
    """Schellen des Kotfluegels, Masse wie Serie"""
    for s in(1,-1):
        c=P((lathe([(ri,z-11),(24.0,z-11),(24.4,z+4),(24.0,z+22),(ri,z+22)],36,1.4),m,None))
        for a in(1,-1):
            for q in(1,-1):
                o=[(-4,-14),(11,-9),(11,9),(-4,14)] if a*q*s<0 else [(-11,-9),(4,-14),(4,14),(-11,9)];c.add(ext(fillet(o,[1,4,4,1] if a*q*s<0 else [4,1,1,4],20,True),-3.6,3.6,1.1,k=2).xf(aim((s*q,0,0),(0,0,1)),(s*q*4.6,a*27,z+6)),m)
            c+=bolt(6,10,4,dreh=23+a*31+s*9).xf(aim((s,0,0)),(s*8.2,a*30,z+6));c+=bolt(6,10,4.6,typ='mutter',ueber=5,dreh=a*17+s*5).xf(aim((-s,0,0)),(-s*8.2,a*30,z+6))
        p+=c.xf(t=(s*HX,0,0))
def bruecken(p,m,ru,ro,rohr=16.3):
    """gefraeste Gabelbruecken: Platten mit Taschen, Klemmschlitz und je zwei Klemmschrauben hinten; Steuerrohr liegt 45 mm hinter den Rohren"""
    for z0,z1,r,oben in((ZU-19,ZU+19,ru,False),(ZO-25,ZO-2,ro,True)):
        K=lambda x,y,q:_PT(x,y).buffer(q,quad_segs=9);w=r+8.5
        g=_UU([K(HX,0,w),K(-HX,0,w),K(0,-45,31),_UU([K(HX,-6,w-9),K(0,-45,22)]).convex_hull,_UU([K(-HX,-6,w-9),K(0,-45,22)]).convex_hull,K(HX,-w-5,9.5).union(_PG([(HX-9.5,-w-5),(HX+9.5,-w-5),(HX+9.5,0),(HX-9.5,0)])),K(-HX,-w-5,9.5).union(_PG([(-HX-9.5,-w-5),(-HX+9.5,-w-5),(-HX+9.5,0),(-HX-9.5,0)]))]).buffer(8,quad_segs=5).buffer(-14,quad_segs=5).buffer(6,quad_segs=5).simplify(.12)
        H=[circle(r,30,(s*HX,0)) for s in(1,-1)]+[circle(17.4 if oben else 14.,22,(0,-45))]
        t=[]
        for s in(1,-1):
            a=V3([s*(HX-w-5),-9.]);b=V3([s*32.,-33.]);d=unit(b-a);n=V3([-d[1],d[0]])*s;t.append(ccw(fillet([a+n*9,b+n*9,b-n*8,a-n*11],[5,5,5,5],20,True)))
        for s in(1,-1):H.append(ccw(V3([(s*HX-1.1,-r-1.5),(s*HX+1.1,-r-1.5),(s*HX+1.1,-w-3.),(s*HX-1.1,-w-3.)])))
        dd=5. if not oben else 3.6
        p.add(ext(_ring(g),z0,z1-dd,1.6,H,k=1),m);p.add(ext(_ring(g),z1-dd-.02,z1,1.4,H+t,k=1),m)
        if not oben:p.add(ext(_ring(g.buffer(-2.)),z0-.0,z0+.2,0,H,k=1),m)
        for s in(1,-1):
            for z in((z0+z1)/2-9,(z0+z1)/2+9) if not oben else((z0+z1)/2,):p+=bolt(8,13,5,typ='inbus').xf(aim((s,0,0)),(s*(HX+9.5),-w-5,z));p+=bolt(8,13,5,typ='mutter').xf(aim((-s,0,0)),(s*(HX-9.5),-w-5,z))
def gabel_an(B,o,u):B.an('steer',fk(o),'__o');B.an('fork_lower',fk(u),'__u')
def serie_unten(farben):
    p=P()
    for g,m,b in ML.fork_lowers('stock').it:p.add(g,farben.get(m,m),b)
    return p
def rohrband(p,r,zs,m,b=.7):
    for z in zs:p.add(rev([(r-.1,z-b*2),(r+b,z-b),(r+b,z+b),(r-.1,z+b*2)],40),m)
@teil('gabel','gab_tief',SM)
def _(B):
    """tiefer: Standrohre 32 mm durch die obere Bruecke geschoben, kurze schwarze Faltenbaelge, Tauchrohre schwarz lackiert"""
    o=paar(standrohr(120,ZO+32,'chrom')+P((lathe([(16.1,ZO-1),(21.5,ZO-1),(21.5,ZO+7),(16.1,ZO+7)],36,.8),'alu',None),(ext(rrect(8,11,2),-3.4,3.4,.8,k=1).xf(aim((1,0,0),(0,0,1)),(0,-23.5,ZO+3)),'alu',None)))
    u=P()
    for g,m,b in ML.fork_lowers('stock').it:
        if m!='gummi':u.add(g,'schwarz' if m==ML.GABEL else m,b)
    for s in(1,-1):u.add(rev([(9.6,40),(15.5,41),(15.5,46),(9.6,47)],26).xf(aim((s,0,0))),'gummi')
    u+=paar(faltenbalg(274,352,20.6,16.1,27.5,6));gabel_an(B,o,u)
@teil('gabel','gab_sport',SM)
def _(B):
    """verstaerkte Telegabel fuer die Scheibenbremse: glatte schwarze Gleitrohre mit Sattelaugen, goldfarbene Standrohre, Staubkappen"""
    o=paar(standrohr(120,ZO,'messing','schwarz'));q=P();fuss(q,'schwarz',262)
    q.add(rev(fillet([(20.6,24),(20.5,70),(20.2,90),(20.2,236),(22.4,242),(24.6,246),(24.6,268),(23.4,271),(16.4,272)],[0,0,0,2,2,2,1.5,1,0],20),44),'schwarz');q.add(rev([(24.65,254),(25.4,254.6),(25.4,257.4),(24.65,258)],44),'gefraest')
    q.add(rev(fillet([(22.6,271),(23.2,280),(20.4,286),(18.4,292),(16.1,292.6)],[0,2,2,1,0],14),36),'gummi')
    for z in(92,150):q.add(ext(rrect(12,20,4),-28.5,-18.,1.4,[circle(4.2,14)],k=2).xf(aim((1,0,0),(0,0,1)),(0,0,z)),'schwarz') if False else q.add(tube([(0,-17,z),(0,-28,z)],7.6,18,bev=1.2),'schwarz')
    for z in(92,150):q.add(rev([(4.4,.2),(4.4,-3),(0,-3)],14).xf(aim((0,-1,0)),(0,-28,z)),'bruenier')
    u=paar(q);achse(u);kotschelle(u,'schwarz');gabel_an(B,o,u)
@teil('gabel','gab_cross',SM,farbe=['#a11a1e',0.,.72],balg=1)
def _(B):
    """lange Cross-Gabel: rote Faltenbaelge ueber die ganze Laenge bis unter die Bruecke, blanke Tauchrohre, Schutzblende am Tauchrohr"""
    o=paar(standrohr(120,ZO+18,'chrom','alu'));q=P();fuss(q,'alu',262);q.add(rev([(20.6,24),(20.5,70),(20.2,90),(20.2,250),(22.6,256),(22.6,276),(16.4,276)],44),'alu')
    for z in(230,236,242):q.add(rev([(20.15,z-1.2),(21.4,z-.6),(21.4,z+.6),(20.15,z+1.2)],40),'alu')
    bg=P(*[(g,'gummi_flex',lambda V:np.clip((ZU-24-V[:,2])/(ZU-24-264),0,1)) for g,m,k in faltenbalg(264,ZU-24,22.4,16.1,27.4,16,'rot').it]);o+=paar(bg)
    b=[(25.4*math.sin(rad(w)),25.4*math.cos(rad(w))) for w in np.linspace(-72,72,15)];b=ccw(V3(b+[(x*.89,y*.89) for x,y in b[::-1]]));q.add(ext(b,96,196,.9,k=1),'schwarz')                                # Steinschlagschutz vorn
    for z in(108,184):q.add(lathe([(20.2,z-5),(22.4,z-5),(22.4,z+5),(20.2,z+5)],36,.6),'schwarz')
    u=paar(q);achse(u);kotschelle(u,'alu');gabel_an(B,o,u)
@teil('gabel','gab_usd',SM,aus=['gabelbruecke__stock'],farbe=['#c08a24',.9,.26])
def _(B):
    """Upside-Down: dicke goldene Aussenrohre oben in gefraesten Bruecken, schlanke blanke Gleitrohre, schwarze Achsfaeuste"""
    a=P();a.add(rev(fillet([(17.4,352),(24.4,352),(26.4,355),(26.4,378),(24.6,381),(24.6,ZO+2),(23.2,ZO+4),(16,ZO+4)],[0,1.5,1.5,1.5,1.5,1.2,.8,0],20),48),'rot')
    for z in(360,366,372):a.add(rev([(26.35,z-1),(26.9,z),(26.35,z+1)],44),'rot')
    a.add(rev(fillet([(24.2,352),(24.2,343),(21,340),(18.1,339)],[0,2,2,0],12),40).flip(),'gummi');a.add(lathe([(22.4,ZO+3),(22.4,ZO+8),(20.6,ZO+10),(12,ZO+10.4),(12,ZO+8.6),(0,ZO+8.6)],40,.8),'schwarz');a.add(hexa(17,5,1.).xf(t=(0,0,ZO+8.4)),'gefraest');a.add(rev([(5,ZO+13.6),(4.4,ZO+17.6),(0,ZO+17.8)],16),'rot')
    o=paar(a);bruecken(o,'schwarz',24.7,24.7);q=P();fuss(q,'schwarz',262);q.add(rev(fillet([(20.6,24),(20.6,50),(20.2,54),(20.2,93),(19.4,95),(17.9,95.4)],[0,2,2,1.5,1,0],16),44),'schwarz');q.add(rev([(17.9,86),(17.9,372)],40),'edelstahl')
    for z in(150,):q.add(tube([(0,-15,z),(0,-29,z)],7.6,18,bev=1.2),'schwarz')
    q.add(lathe([(17.9,138),(22.,138),(22.,162),(17.9,162)],40,1.),'schwarz')
    u=paar(q);achse(u);kotschelle(u,'schwarz',17.9);gabel_an(B,o,u)
def cnc_rohr(m):
    """gefraestes Gleitrohr: Laengsnuten zwischen zwei Buenden"""
    q=P();fuss(q,m,262);q.add(rev(fillet([(20.6,24),(20.6,50),(22.8,53),(22.8,59),(20.3,62),(20.3,93)],[0,1,1,1,1,0],14),48),m);q.add(rev(fillet([(20.4,167),(22.8,170),(22.8,190),(20.6,193),(20.6,228),(23.4,232),(23.4,240),(21.8,243),(23.4,246),(23.4,264),(22.,267),(16.4,267.4)],[0,1,1,1,1,1,1,1,1,1.5,1,0],14),48),m)
    n=12;o=[]
    for i in range(n):
        w=2*math.pi*(i+.5)/n;t=math.pi/n
        for a,r in((-t*.98,22.),(-t*.52,22.2),(-t*.34,20.5),(t*.34,20.5),(t*.52,22.2)):o.append((r*math.sin(w+a),r*math.cos(w+a)))
    q.add(ext(ccw(V3(o)),92,169,.5,k=1),m);q.add(rev(fillet([(21.4,267),(22.,276),(19.6,282),(16.1,284)],[0,2,2,0],14),36),'gummi');return q
@teil('gabel','gab_rohre',SM,farbe=['#1445b8',.85,.28])
def _(B):
    """gefraeste blaue Gleitrohre mit Laengsnuten, goldene Standrohre"""
    u=paar(cnc_rohr('rot'));achse(u);kotschelle(u,'rot');gabel_an(B,paar(standrohr(120,ZO,'messing','rot')),u)
@teil('gabel','gab_cnc',SM,aus=['gabelbruecke__stock'],farbe=['#b01216',.8,.27])
def _(B):
    """komplett gefraest: Bruecken, Gleitrohre und Schellen rot eloxiert, schwarze Standrohre"""
    o=paar(standrohr(120,ZO,'schwarz','rot'));bruecken(o,'rot',16.3,16.3);u=paar(cnc_rohr('rot'));achse(u);kotschelle(u,'rot');gabel_an(B,o,u)
# ================================================================ Kettenrad, Kette, Schwinge (Serie: geschlossener Kasten mit Schlaeuchen, der verschwindet bei offenem Antrieb)
KX=46.8;RIT=V3([-124.,304.]);KP=12.7                                                  # Kettenebene, Ritzelmitte (y,z) hinter dem Motordeckel, Teilung
def kettenlinie(z,a=(-605.,270.),zr=15):
    """geschlossene Linie (y,z), in Glieder geteilt; unten haengt sie durch"""
    A=V3(a);C=RIT;R=KP/(2*math.sin(math.pi/z));r=KP/(2*math.sin(math.pi/zr));pa=lambda c,q,t:c+q*V3([math.cos(t),math.sin(t)]);d=C-A;l=np.linalg.norm(d);w=math.atan2(d[1],d[0]);be=math.acos((R-r)/l);t=np.linspace(0,1,36)[:,None]
    o1,o2,u1,u2=pa(A,R,w+be),pa(C,r,w+be),pa(A,R,w-be),pa(C,r,w-be);f=np.linspace(w+be,w-be,14)[1:-1];b=np.linspace(w-be,w+be-2*math.pi,60)[1:-1]
    c=np.concatenate([o1+(o2-o1)*t+V3([0,-2.])*np.sin(t*np.pi),np.stack([C[0]+r*np.cos(f),C[1]+r*np.sin(f)],1),u2+(u1-u2)*t+V3([0,-11.])*np.sin(t*np.pi),np.stack([A[0]+R*np.cos(b),A[1]+R*np.sin(b)],1)]);n=np.linalg.norm(np.diff(np.r_[c,c[:1]],axis=0),axis=1).sum();return ML.resample(c,2*int(round(n/(2*KP))),True)
def zus(L):return Geo(np.concatenate([x.V for x in L]),np.concatenate([x.T+o for x,o in zip(L,np.cumsum([0]+[len(x.V) for x in L[:-1]]))]))
def kette(z,x0=KX,ma='feder',mi='feder',mr='stahl',h=1.,d=0.,ring=False):
    """offene 420er Kette aus echten Gliedern: aussen und innen abwechselnd, Rollen, Bolzen. h Laschenhoehe, d mehr Laschendicke, ring Gummiringe zwischen den Laschen"""
    c=kettenlinie(z);n=len(c);t=np.radians([115,155,205,245])
    def la(h):q=np.stack([-KP/2+h*np.cos(t),h*np.sin(t)],1);return ccw(np.concatenate([q,-q]))
    au,inn=ext(la(5.8*h),0,1.2+d,0),ext(la(5.5*h),0,1.2,0);g=[];g2=[];s=[];o=[]
    for i in range(n):
        q=c[i];f=c[(i+1)%n];m=(q+f)/2;e=unit(f-q);M=np.stack([[0,e[0],e[1]],[0,-e[1],e[0]],[1.,0,0]],1);k,x,b=(au,4.5,1.2+d) if i%2 else (inn,3.1,1.2)
        (g if i%2 else g2).extend([k.xf(M,(x0+x,*m)),k.xf(M,(x0-x-b,*m))])
        if ring:o+=[rev([(4.4,3.9),(4.9,4.4),(4.4,4.9)],7).xf(M,(x0,*q)),rev([(4.4,-4.9),(4.9,-4.4),(4.4,-3.9)],7).xf(M,(x0,*q))]
        s+=[rev([(3.9,-3.2),(3.9,3.2)],6).xf(M,(x0,*q)),rev([(2.1,5.7+d),(0,6.3+d)],6).xf(M,(x0,*q)),rev([(0,-6.3-d),(2.1,-5.7-d)],6).xf(M,(x0,*q))]
    return P((zus(g),ma,.15),(zus(g2),mi,.15),(zus(s),mr,.05),*([(zus(o),'gummi',.05)] if o else []))
def zahnkranz(p,z,m,fenster,o,dick=2.4,x0=KX):
    """Alu-Kettenrad mit z Zaehnen auf sechs Schrauben"""
    R=KP/(2*math.sin(math.pi/z));k=[]
    for i in range(z):
        a=2*math.pi*(i+.5)/z;s=2*math.pi/z
        for t,q in((-.5,R-3.9),(-.30,R-3.1),(-.08,R+3.4),(.08,R+3.4),(.30,R-3.1)):k.append((q*math.cos(a+t*s),q*math.sin(a+t*s)))
    H=[circle(22,36)]+fenster(R);p.add(ext(V3(k),-dick,dick,.5,H,k=1).xf(AX,V3(o)+[x0,0,0]),m)
    p.add(rev([(21,-17.2),(34,-17.2),(35,-16.2),(35,-dick-.1),(21,-dick-.1)],44).xf(AX,V3(o)+[x0,0,0]),'gefraest')                       # Traeger auf der Nabe
    for i in range(6):p+=bolt(6,10,4.4,typ='inbus').xf(aim((1,0,0)),V3(o)+V3([x0+dick,*_wp(29.,60*i+30)]))
    p.add(rev([(8,dick+.2),(17,dick+.2),(18.4,dick+1.4),(18.4,dick+6),(16,dick+8),(8,dick+8)],32).xf(AX,V3(o)+[x0,0,0]),'stahl')
def fen_rund(R):return [circle(6.4,18,_wp((36.5+R-8.5)/2,30*i)) for i in range(12)]
def fen_arm(R):
    b=lambda a0,a1,r0,r1:ccw(fillet(V3([_wp(r0,a) for a in np.linspace(a0,a1,4)]+[_wp(r1,a) for a in np.linspace(a1,a0,6)]),[3.2]+[0]*2+[3.2,3.2]+[0]*4+[3.2],30,True));return [b(60*i-19,60*i+19,37.5,R-9.) for i in range(6)]
def kettenrad(B,z,m,f):
    q=P();zahnkranz(q,z,m,f,(0,0,0));B.an('wheel_r',q.xf(t=AR),'__r');B.an('swingarm',kette(z),'__kette')
ECK=['kettenkasten_serie','kotfluegel__stock__h__ecke','kotfluegel__kurz__h__ecke','kotfluegel__kot_farbe__h__ecke']                       # offene Kette: Kasten weg, Ausschnitt im Schutzblech
KRA=ECK+['kette__ket_']                                                        # ein eigenes Kettenrad bringt seine Kette mit, die offene Kette der Ketten-Teile faellt dann weg
@teil('kettenrad','kra_alu',SM,aus=KRA,farbe=['#b01216',.8,.28])
def _(B):
    """rotes Alu-Kettenrad mit 34 Zaehnen und Lochkranz, offene Kette"""
    kettenrad(B,34,'rot',fen_rund)
@teil('kettenrad','kra_31',SM,aus=KRA)
def _(B):
    """leichtes Alu-Kettenrad mit 31 Zaehnen, sechs Speichen, offene Kette"""
    kettenrad(B,31,'gefraest',fen_arm)
def ketten_teil(i,text,farbe=None,ein=None,**k):
    @teil('kette',i,SM,aus=ECK,mit=['kette__stock'],kette=ein,**({'farbe':farbe} if farbe else {}))
    def _(B):q=P();zahnkranz(q,34,'stahl',lambda R:[circle(5.5,14,_wp(46,60*i_)) for i_ in range(6)],(0,0,0),2.2);B.an('wheel_r',q.xf(t=AR),'__r');B.an('swingarm',kette(34,**k),'__kette')
    _.__doc__=text
ketten_teil('ket_verst','dicke Stahllaschen, blank, offen gefahren',ein=[['#b9bcc0',1.,.28],['#6a6c70',.9,.34]],ma='gefraest',mi='stahl',h=1.14,d=.5)
ketten_teil('ket_oring','schwarze Laschen mit Gummiringen, silberne Bolzen',ein=[['#1b1c1f',.9,.30],['#c9ccd0',1.,.22]],ma='feder',mi='feder',mr='chrom',h=1.06,ring=True)
ketten_teil('ket_race','goldene Aussenlaschen, schwarze Innenlaschen',farbe=['#f0b428',1.,.18],ein=[['#f0b428',1.,.16],['#26272a',.8,.35]],ma='rot',mi='feder',h=1.05)
def schwinge(B,b,h,m,ma,lang,steg,art):
    """Kastenschwinge: Lagerrohr, zwei Vierkantarme, Quersteg, Achsaufnahme mit Langloch und Spanner, Aufnahmen fuer die Federbeine"""
    p=P();PV=S5.PIV;ZY=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1);ye=-605.-lang;ZA=270.
    p.add(rev(fillet([(17,-57),(21,-57),(21,57),(17,57)],.8,40),30).xf(AX,PV),m)
    for s in(1,-1):
        w=spline(V3([PV+[s*52,-6,0],PV+[s*66,-34,-1],(s*80,-290,301),(s*82,-420,284),(s*82,-552,272)]),30);p.add(sweep(w,rrect(b,h,4.,14),up=(0,0,1)),m)
        p.add(raupe_k([PV+V3([s*50,20.5*math.cos(a)*1.,20.5*math.sin(a)]) for a in np.linspace(math.pi*.62,math.pi*1.38,14)],1.5),'naht') if False else None
        # Achsaufnahme
        o=fillet([(-536,ZA+h/2-1),(-536,ZA-h/2+1),(ye-34,ZA-19),(ye-42,ZA-13),(ye-42,ZA+13),(ye-34,ZA+19)],[2,2,7,7,7,7],20,True);l=fillet([(ye+20,ZA+6.6),(ye+20,ZA-6.6),(ye-26,ZA-6.6),(ye-26,ZA+6.6)],[6.4]*4,20,True)
        p.add(ext(ccw(o),s*82-b/2-1.4 if s>0 else -82-b/2-1.4,s*82+b/2+1.4 if s>0 else -82+b/2+1.4,1.6,[ccw(l)],k=2).xf(ZY),ma)
        xa=s*(82+b/2+1.4);p.add(ext(ccw(fillet([(ye+17,ZA+16),(ye+17,ZA-16),(ye-17,ZA-16),(ye-17,ZA+16)],[3]*4,20,True)),*sorted((xa,xa+s*2.6)),.6,k=1).xf(ZY),'stahl');p+=bolt(12,19,9,typ='mutter' if s<0 else 'hex').xf(aim((s,0,0)),(xa+s*2.6,ye,ZA));p.add(tube([(s*(82-b/2-1.),ye,ZA),(xa+s*2,ye,ZA)],6.,14),'stahl')
        p.add(rev([(7,0),(13,0),(14,1),(14,82-b/2-1.4-52),(7,82-b/2-1.4-52)],24).xf(aim((s,0,0)),(s*52.,ye,ZA)),'stahl')
        p.add(tube([(s*82,ye-41,ZA),(s*82,ye-54,ZA)],3,10),'stahl');p+=bolt(8,13,6.5,typ='mutter',washer=True).xf(aim((0,-1,0)),(s*82,ye-42,ZA));p+=bolt(8,13,5).xf(aim((0,-1,0)),(s*82,ye-52,ZA))
        # Federbeinaufnahme
        y,z=S5.SHU[1:];p.add(ext(ccw(fillet([(y-34,z-h/2+4),(y+34,z-h/2+6),(y+13,z+13),(y-13,z+13)],[3,3,12,12],20,True)),*sorted((s*(82-b/2+1),s*(82-b/2+7))),1.,k=1).xf(ZY),m);p.add(ext(ccw(fillet([(y-34,z-h/2+4),(y+34,z-h/2+6),(y+13,z+13),(y-13,z+13)],[3,3,12,12],20,True)),*sorted((s*(82+b/2-7),s*(82+b/2-1))),1.,k=1).xf(ZY),m)
        p.add(lathe([(13,70),(13,90),(9,91)],22,1).xf(aim((s,0,0)),(0,y,z)),m)
        if art!='stahl':
            for k in range(3):p.add(ext(ccw(fillet([(-470+k*70,284-6-k*-6),(-426+k*70,284-9+k*7),(-430+k*70,293+k*7),(-466+k*70,290+k*6)],[4]*4,20,True)),*sorted((s*(82+b/2-.4)-(k*1.2 if s>0 else -k*1.2),s*(82+b/2+.25)-(k*1.2 if s>0 else -k*1.2))),.2,k=1).xf(ZY),'schwarz') if False else None
    # Quersteg hinter dem Lager
    for y,z,r in steg:p.add(tube([(-72,y,z),(72,y,z)],r,22),m)
    return p
@teil('schwinge','schw_kasten',SM)
def _(B):
    """verstaerkte Kastenschwinge aus Stahl, schwarz: Vierkantarme, zwei Querrohre, Knotenbleche"""
    p=schwinge(B,22.,40.,'schwarz','schwarz',0.,((-262,304,15.),(-318,298,10.)),'stahl')
    for s in(1,-1):p.add(ext(ccw(fillet([(s*70,-238),(s*70,-300),(s*28,-256),(s*28,-238)],[2,6,6,2],20,True)),317,320.5,.8,k=1),'schwarz')
    B.an('swingarm',p)
@teil('schwinge','schw_alu',SM,lang=.03)
def _(B):
    """Alu-Kastenschwinge, 3 cm laenger: gebuerstete Vierkantarme, gefraeste Achsaufnahmen"""
    B.an('swingarm',schwinge(B,24.,42.,'alu','gefraest',30.,((-258,304,17.),),'alu'))
@teil('schwinge','schw_renn',SM,lang=.08,farbe=['#b01216',.8,.27])
def _(B):
    """Rennschwinge, 8 cm laenger, mit Oberzug: hohe Alu-Arme, Rohrbogen darueber mit Streben, rote gefraeste Achsaufnahmen"""
    p=schwinge(B,24.,44.,'alu','rot',80.,((-258,304,17.),),'alu')
    for s in(1,-1):
        w=spline(V3([(s*78,-268,322),(s*80,-318,352),(s*81,-392,362),(s*81,-446,346),(s*82,-492,306)]),30);p.add(tube(w,8.,16),'alu')
        for a,b in(((-336,300),(-352,356)),((-420,288),(-400,360))):p.add(tube([(s*80,*a),(s*80.5,*b)],6.,14),'alu')
    p.add(tube([(-80,-330,355),(80,-330,355)],7.,16),'alu') if False else None
    B.an('swingarm',p)
# ================================================================ Trommelbremsen: Serienplatte bleibt, echte Zusaetze darauf
def _platte(v):
    """Lage der Ankerplatte: (Mitte, Drehung) vorn rechts aussen +x, hinten links -x"""
    return (AF+V3([33.2,0,0]),AX) if v else (AR+V3([-33.2,0,0]),aim((-1,0,0)))
def siebloch(p,c,R,t,r,m='gefraest'):
    """Lueftungsloch mit Rand und Drahtgitter auf der Ankerplatte, t Grad ab oben (nach vorn), r = Abstand zur Mitte"""
    q=c+V3([0,r*math.sin(rad(t)),r*math.cos(rad(t))]);p.add(rev([(6.2,5.4),(8.6,5.4),(8.6,7.6),(8.,8.3),(6.9,8.3),(6.2,7.6)],24,closed_prof=True).xf(R,q),m);p.add(rev([(6.3,7.),(0,7.)],20).xf(R,q),'schwarz')
    for k in(-3.2,0,3.2):
        h=math.sqrt(6.2**2-k*k);p.add(tube([(k,-h,7.3),(k,h,7.3)],.42,5).xf(R,q),'edelstahl');p.add(tube([(-h,k,7.6),(h,k,7.6)],.42,5).xf(R,q),'edelstahl')
def fanghutze(p,c,R,t,m='gefraest'):
    """kleine Kuehlhutze, Oeffnung nach vorn, mit Gitter, zwei Schrauben"""
    q=c+V3([0,58*math.sin(rad(t)),58*math.cos(rad(t))]);s=1. if R[0,2]>0 else -1.;M=np.stack([V3([0,1.,0]),V3([0,0,1.]) if s>0 else V3([0,0,-1.]),V3([s,0,0])],1)
    ring=lambda y,b,h,k:np.array([(b*math.copysign(abs(math.cos(a))**.6,math.cos(a)),max(0,h*math.copysign(abs(math.sin(a))**.6,math.sin(a)))) for a in np.linspace(math.pi,0,15)])
    st=[(-22,6,2.),(-14,11,7.),(-2,14.5,13.),(12,16.,15.),(20,17,16.)];A=np.stack([np.stack([np.full(15,y),*(ring(y,b,h,0).T)],1) for y,b,h in st],0);A[...,2]+=6.2;I=np.stack([np.stack([np.full(15,y),*(ring(y,b-1.6,max(h-1.6,.4),0).T)],1) for y,b,h in st],0);I[...,2]+=6.2
    g=grid(A);n=g.V[g.T].mean(1);k=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if (k[:,2]*(1)).sum()>0 else g.flip();i=grid(I);k=np.cross(i.V[i.T[:,1]]-i.V[i.T[:,0]],i.V[i.T[:,2]]-i.V[i.T[:,0]]);i=i if k[:,2].sum()<0 else i.flip();r=grid(np.stack([A[-1],I[-1]],0));k=np.cross(r.V[r.T[:,1]]-r.V[r.T[:,0]],r.V[r.T[:,2]]-r.V[r.T[:,0]]);r=r if k[:,0].sum()>0 else r.flip()
    p.add(join([g,i,r]).xf(M,q),m)
    for z in(3.5,7,10.5):p.add(tube([(17.,-15.5,6.2+z),(17.,15.5,6.2+z)],.4,5).xf(M,q),'edelstahl')
    for u in(-10,-5,0,5,10):p.add(tube([(17.2,u,6.2),(17.2,u,20.)],.4,5).xf(M,q),'edelstahl')
    for u in(-1,1):p.add(ext(rrect(13,9,3,c=(4,u*19)),5.8,7.6,.4,k=1).xf(M,q),m);p+=bolt(4,7,3,typ='inbus').xf(M,q+M@V3([4,u*20.5,7.6]))
TROMMEL=['bremsen__stock__v','bremsen__stock__h']
@teil('bremsen','bre_renn',SM,mit=TROMMEL)
def _(B):
    """Renn-Belaege: Serientrommel mit gelochter Ankerplatte (Gitter in den Lueftungsloechern), rote Kappen auf den Loechern der Nachstellung"""
    for v,ts in((1,(-75,-45,-15,15,180,210)),(0,(105,75,150,180,210,-100))):
        p=P();c,R=_platte(v)
        for t in ts:siebloch(p,c,R,t,55.)
        B.an('fork_lower' if v else 'swingarm',p,'__v' if v else '__h')
@teil('bremsen','bre_duplex',SM,mit=TROMMEL)
def _(B):
    """Duplex vorn: zweiter Bremsschluessel mit Hebel, Verbindungsstange, Fanghutze mit Gitter; hinten Lueftungsloecher"""
    p=P();c,R=_platte(1);fanghutze(p,c,R,8.)
    for t in(-60,):siebloch(p,c,R,t,55.)
    q1,q2,h1=V3([-6.,-50]),V3([58.,-27.4]),V3([17,-59])*.6;e2=q1+h1;w=math.degrees(math.atan2(-h1[0],h1[1]));l=float(np.linalg.norm(h1));H=rotm((0,0,1),w)      # zweiter Hebel steht gleich wie der erste
    p.add(rev([(14.5,6.2),(13,8),(12.2,12),(11,14),(0,14.2)],28).xf(R,c+R@V3([*q1,0])),'motor');p.add(ext(fillet([(-10,-9),(10,-9),(6.5,l*.6),(6,l+6),(-6,l+6),(-6.5,l*.6)],[9,9,20,5,5,20],14,True),15.4,19.8,1.1,k=2).xf(R@H,c+R@V3([*q1,0])),'edelstahl');p+=bolt(8,13,5,typ='mutter').xf(R,c+R@V3([*q1,19.8]))
    ra,rb=c+R@V3([*q2,24.5]),c+R@V3([*e2,24.5]);p.add(tube([ra,rb],2.6,12),'edelstahl');d=unit(rb-ra)
    for o,dd,z0 in((ra,d,18.),(rb,-d,19.8)):
        p.add(tube([o+dd*4,o+dd*20],4.1,12,caps='flat'),'messing');p.add(lathe([(0,-4),(6.6,-4),(6.6,4),(0,4)],20,1.2).xf(R,o),'edelstahl');p.add(tube([o-R[:,2]*(24.5-z0),o-R[:,2]*3],3,12),'stahl');p+=bolt(5,8.5,3.5,typ='mutter').xf(R,o+R[:,2]*4)
    B.an('fork_lower',p,'__v');p=P();c,R=_platte(0)
    for t in(75,150,180):siebloch(p,c,R,t,55.)
    B.an('swingarm',p,'__h')
# ================================================================ Reifen: eigenes Profil je Teil. Lauf als Band (s laengs, t quer) mit ausgeschnittenen Rillen, auf die Krone gewickelt
def _krone(kr,t):
    """kr = (Rc, rc, flach): flache Mitte, dann Bogen. Punkt (r,w) und Normale"""
    Rc,rc,fl=kr;t=np.asarray(t,float);a=np.sign(t)*np.maximum(np.abs(t)-fl,0)/rc;return Rc-rc*(1-np.cos(a)),np.clip(t,-fl,fl)+rc*np.sin(a),np.cos(a),np.sin(a)
def _auf(kr,s,t,h):r,w,nr,nw=_krone(kr,t);a=s/kr[0];q=r+h*nr;return np.stack([q*np.cos(a),q*np.sin(a),w+h*nw],-1)
def _band(kr,flaeche,P_,n,h,ds=25.,dt=9.):
    """Flaeche (Shapely, ein Rapport von Laenge P_) n-mal um den Reifen: Lauf in Hoehe h, Waende bis unter die Karkasse"""
    from shapely.geometry import box,LineString
    from shapely.ops import split
    import shapely
    x0,y0,x1,y1=flaeche.bounds;T=[];sx=np.linspace(0,P_,max(1,round(P_/ds))+1);sy=np.linspace(y0,y1,max(1,round((y1-y0)/dt))+1)
    for a,b in zip(sx[:-1],sx[1:]):
        for c,d in zip(sy[:-1],sy[1:]):
            q=flaeche.intersection(box(a,c,b,d))
            for g in getattr(q,'geoms',[q]):
                if g.geom_type!='Polygon' or g.area<.05:continue
                for k in shapely.constrained_delaunay_triangles(g).geoms:
                    e=np.array(k.exterior.coords)[:3];T.append(ccw(e))
    T=np.array(T);O=_auf(kr,T[...,0],T[...,1],h if np.isscalar(h) else h(T[...,1]));W=[]
    for g in getattr(flaeche,'geoms',[flaeche]):
        for ring in [g.exterior]+list(g.interiors):
            c=np.array(ring.coords)[:-1];c=c if area2(c)>0 else c[::-1];c=c if ring is g.exterior else c[::-1];f=[]
            for a,b in zip(c,np.roll(c,-1,0)):
                m=max(1,int(np.linalg.norm(b-a)/ds)+0);f+=[a+(b-a)*i/m for i in range(m)]
            f=np.array(f)
            for a,b in zip(f,np.roll(f,-1,0)):
                if (abs(a[0])<1e-6 and abs(b[0])<1e-6) or (abs(a[0]-P_)<1e-6 and abs(b[0]-P_)<1e-6):continue
                ho=[h if np.isscalar(h) else float(h(np.array(k))) for k in(a[1],b[1])];q=[_auf(kr,a[0],a[1],-.6),_auf(kr,b[0],b[1],-.6),_auf(kr,b[0],b[1],ho[1]),_auf(kr,a[0],a[1],ho[0])];W+=[[q[0],q[1],q[2]],[q[0],q[2],q[3]]]
    D=np.concatenate([O,np.array(W)]) if W else O;m=len(D);A=[]
    for i in range(n):
        w=2*math.pi*i/n;R=V3([[math.cos(w),-math.sin(w),0],[math.sin(w),math.cos(w),0],[0,0,1.]]);A.append(D@R.T)
    V=np.concatenate(A).reshape(-1,3);nr=np.cross(D[0,1]-D[0,0],D[0,2]-D[0,0])@D[0].mean(0);G=Geo(V,np.arange(len(V)).reshape(-1,3));G=G if nr>0 else G.flip();return clean(G,1e-3)
def _stollen(kr,L_,P_,n,bev=1.):
    """einzelne Stollen: Liste (Umriss (s,t), Hoehe)"""
    gs=[]
    for o,h in L_:
        g=ext(ccw(o),-1.2,h,bev,k=1,bot=False);gs.append(Geo(_auf(kr,g.V[:,0],g.V[:,1],g.V[:,2]),g.T,None))
    E=join([Geo(x.V,x.T) for x in gs]);A=[E.xf(rotm((0,0,1),360*i/n)) for i in range(n)];return join(A)
def _flanke_n(kr,tm,b,n=54,ringe=((246.,.7,.7),(226.,.8,.5))):
    """Karkasse: Krone bis tm, Schulter, Flanke mit Halbbreite b, Wulst im Felgenhorn"""
    r0,w0,_,_=_krone(kr,tm);r0,w0=float(r0),float(w0);ru=min(244.,r0-6);s=spline([(r0+2,w0-1.2),(r0,w0),(ru,max(b,w0+.6)),(ru-8,b),(231,b*.955),(224.5,max(b*.86,27.)),(218.6,25.6),(213,21.6),(206,16.)],60)[4:];s=s[np.argsort(s[:,0])];W=lambda r:np.interp(r,s[:,0],s[:,1])
    cr=[(float(q[0]),float(q[1])) for q in (_krone(kr,t) for t in np.linspace(0,tm,9))];rs=set([206,212,217.5,222,229,235,241.5,round(ru,1),round(r0-1,1)])
    for c,bb,h in ringe:
        if c<r0-3:rs|={c-bb,c,c+bb}
    se=[(r,W(r)+max([h for c,bb,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<r0-.4];hb=cr+se;return rev([(r,-w) for r,w in hb[::-1]]+hb[1:],n),W
def _schrift(p,W,T,r0=234.6,sz=12.,b=.35):
    from moped_lib import FX
    for sg in(1,-1):
        for k in range(2):
            for t,s,a0 in((T[0],sz,math.pi/2+k*math.pi),(T[1],7.4,k*math.pi+.05)):
                g=text_geo(t,FX,s,.65,.6,0,True,seg=2 if s>9 else 1);x,y,z=g.V.T;a=a0-x/r0;r=r0+y;w=W(r)+z-.1;p.add(Geo(np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*w],1),g.T,g.UV),'reifen',b=b)
def _rille(pts,b):
    from shapely.geometry import LineString
    return LineString(pts).buffer(b/2,cap_style=1,quad_segs=3)
def _voll(P_,tm,rillen):
    """Band der Breite 2*tm minus Rillen (auch die vom Nachbar-Rapport)"""
    from shapely.geometry import box
    from shapely import affinity
    from shapely.ops import unary_union
    R=unary_union(rillen);R=unary_union([affinity.translate(R,k*P_,0) for k in(-1,0,1)]);q=box(0,-tm,P_,tm).difference(R)
    return unary_union([g for g in getattr(q,'geoms',[q]) if g.area>6]).simplify(.22)
def _sp(l):return [(s,-t) for s,t in l]                                                    # gespiegelt (gleiche Laufrichtung, andere Seite)
def _ver(l,d):return [(s+d,t) for s,t in l]
def reifen(B,kr,tm,b,T,rillen=None,n=1,h=4.,stollen=None,sz=12.,ringe=((246.,.7,.7),(226.,.8,.5)),weiss=None):
    p=P();P_=2*math.pi*kr[0]/n;g,W=_flanke_n(kr,tm,b,ringe=ringe);p.add(g,'reifen')
    if rillen is not None:p.add(_band(kr,_voll(P_,tm-.6,rillen(P_)),P_,n,h),'reifen',None)
    if stollen is not None:p.add(_stollen(kr,stollen(P_),P_,n),'reifen')
    if weiss:
        r1,r2=weiss;q=[(r1-.5,W(r1)-.3),(r1,W(r1)+.5)]+[(r,W(r)+.6) for r in np.linspace(r1+1.2,r2-1.2,7)]+[(r2,W(r2)+.5),(r2+.5,W(r2)-.3)]
        for sg in(1,-1):p.add(rev([(r,sg*w) for r,w in(q if sg<0 else q[::-1])],72),'rot')
    else:_schrift(p,W,T,sz=sz)
    for e,c,sf in(('wheel_f',AF,'__v'),('wheel_r',AR,'__h')):B.an(e,p.xf(AX,c),sf)
RH=lambda h:(lambda t:h*np.clip((46.-np.abs(t))/9.,.25,1.))                               # Profil laeuft an der Schulter aus
@teil('reifen','rei_drift',SM)
def _(B):
    """harter Burnout-Reifen: breite, fast glatte Mitte, zwei schmale Laengsrillen, kurze Schlitze nur an der Schulter"""
    reifen(B,(271.6,34.,9.),44.,36.,('ZWEITAKT  HART','2 3/4 - 16   46 J'),lambda P_:[_rille([(-5,-11),(P_+5,-11)],2.2),_rille([(-5,11),(P_+5,11)],2.2)]+[_rille([(P_*.2,s*25),(P_*.55,s*47)],2.6) for s in(1,-1)],36,2.6)
@teil('reifen','rei_spar',SM)
def _(B):
    """Leichtlauf-Reifen: schmal, fuenf gerade Laengsrillen, feine Lamellen"""
    reifen(B,(271.4,33.,0.),37.,31.5,('ZWEITAKT  LEICHTLAUF','2 1/2 - 16   42 J'),lambda P_:[_rille([(-5,t),(P_+5,t)],2.4) for t in(-22,-11,0,11,22)]+[_rille([(P_*.5,s*26),(P_*.5,s*40)],1.6) for s in(1,-1)],60,3.6,sz=10.)
@teil('reifen','rei_sport',SM)
def _(B):
    """weicher Sportreifen: lange geschwungene Rillen in Laufrichtung, abwechselnd links und rechts, glatte Mitte"""
    a=[(8,3),(30,9),(56,19),(74,31),(82,46)];b_=[(46,15),(66,28),(74,46)]
    reifen(B,(270.8,37.,0.),45.,37.,('ZWEITAKT  SPORT','80/80 - 16   M/C 45 P'),lambda P_:[_rille(spline(V3(a),14),4.4),_rille(spline(V3(_ver(_sp(a),P_/2)),14),4.4),_rille(spline(V3(_ver(a,-P_*.27)[2:]),10),3.),_rille(spline(V3(_ver(_sp(a),P_*.23)[2:]),10),3.)],18,4.2)
@teil('reifen','rei_k55',SM)
def _(B):
    """Sportprofil: drei lange Laengsrillen, dazwischen schraege Rillen bis zur Schulter"""
    reifen(B,(270.6,39.,0.),44.,36.,('HECKENGÄU  K 55','2 3/4 - 16   M/C 46 M'),lambda P_:[_rille([(-5,0),(P_+5,0)],3.),_rille([(-5,-15),(P_+5,-15)],2.6),_rille([(-5,15),(P_+5,15)],2.6)]+[_rille([(P_*.1,s*19),(P_*.75,s*46)],3.4) for s in(1,-1)]+[_rille([(P_*.3,s*3.4),(P_*.62,s*11.6)],2.) for s in(1,-1)],40,4.2)
@teil('reifen','rei_80',SM)
def _(B):
    """moderner Sportreifen 80/80-16: breiter und runder, Pfeilprofil mit langen und kurzen Boegen"""
    a=[(0,0),(22,7),(46,20),(60,34),(66,49)];b_=[(34,8),(50,19),(60,31)]
    reifen(B,(270.6,39.8,0.),46.8,39.,('ZWEITAKT  TOURING','80/80 - 16   M/C 45 P'),lambda P_:[_rille(spline(V3(a),14),5.),_rille(spline(V3(_ver(_sp(a),P_*.5)),14),5.),_rille(spline(V3(_ver(b_,P_*.12)),10),3.2),_rille(spline(V3(_ver(_sp(b_),P_*.62)),10),3.2)],26,4.4)
@teil('reifen','rei_regen',SM)
def _(B):
    """Regenreifen: breite Mittelrille, tiefe Pfeilrillen bis zur Schulter, grosse Bloecke mit Lamellen"""
    reifen(B,(269.2,36.8,3.),45.,36.,('ZWEITAKT  REGEN','2 3/4 - 16   M/C 46 M'),lambda P_:[_rille([(-5,0),(P_+5,0)],7.)]+[_rille(spline(V3([(0,s*2),(P_*.4,s*16),(P_*.62,s*30),(P_*.7,s*50)]),12),5.4) for s in(1,-1)]+[_rille([(P_*.62,s*9),(P_*.98,s*20)],1.4) for s in(1,-1)]+[_rille([(-5,s*22),(P_+5,s*22)],3.) for s in(1,-1)],30,5.8)
@teil('reifen','rei_semi',SM)
def _(B):
    """Semi-Slick: fast glatt, nur kurze Schlitze an der Schulter und ein Tropfen neben der Mitte"""
    reifen(B,(271.8,40.,0.),47.,38.,('ZWEITAKT  SEMI SLICK','2 3/4 - 16   46 P'),lambda P_:[_rille(spline(V3([(P_*.1+d,s*12),(P_*.3+d,s*22),(P_*.4+d,s*34)]),10),4.6) for s,d in((1,0),(-1,P_/2))],12,3.2)
@teil('reifen','rei_slick',SM)
def _(B):
    """Renn-Slick: glatt, breite runde Lauflaeche, nur kleine Messloecher fuer den Verschleiss"""
    from shapely.geometry import Point as Pt
    reifen(B,(271.8,41.,0.),49.,39.5,('ZWEITAKT  RACE','SLICK  90/80 - 16'),lambda P_:[Pt(P_*.5,t).buffer(1.9,quad_segs=3) for t in(-26,0,26)],12,3.2,sz=14.)
def _q(s,t,l,b,k=0.):return [(s-l/2-b/2*k,t-b/2),(s+l/2-b/2*k,t-b/2),(s+l/2+b/2*k,t+b/2),(s-l/2+b/2*k,t+b/2)]
@teil('reifen','rei_enduro',SM)
def _(B):
    """Enduro-Reifen: geschlossenes Blockprofil, versetzte Rauten, kleine Schulterbloecke"""
    def st(P_):
        L_=[]
        for d,x in((0,0),(P_/2,1)):
            s=1 if x==0 else -1;L_+=[(_q(d+4,s*7.5,24,12,.35*s),6.4),(_q(d+P_*.27,-s*9.5,20,11,-.35*s),6.4)]
        for s in(1,-1):
            for d in(0,P_/2):L_+=[(_q(d+P_*.12,s*24,19,13,.3*s),6.2),(_q(d+P_*.36,s*36,15,9,0),5.4)]
        return L_
    reifen(B,(268.4,40.,0.),42.,36.,('ZWEITAKT  ENDURO','2 3/4 - 16   46 M'),None,28,6.4,st)
@teil('reifen','rei_cross',SM)
def _(B):
    """Cross-Stollen: hohe einzelne Bloecke mit viel Luft, 2-3-2 versetzt, Schulterstollen"""
    def st(P_):
        L_=[(_q(P_*.08,0,14,15,0),11.5),(_q(P_*.08,17.5,14,11,0),11.),(_q(P_*.08,-17.5,14,11,0),11.),(_q(P_*.58,9.2,14,13,0),11.5),(_q(P_*.58,-9.2,14,13,0),11.5)]
        for s in(1,-1):L_+=[(_q(P_*.55,s*29,15,11,0),10.),(_q(P_*.05,s*35,14,9,0),8.5)]
        return L_
    reifen(B,(263.4,40.,4.),41.,35.,('ZWEITAKT  CROSS','2 3/4 - 16   46 M'),None,32,11.,st,ringe=((226.,.8,.5),))
# ================================================================ Raeder
from teile_zub_rad import guss,speichen
def bett(hw,R=217.8,m='alu',rille=True):
    """Tiefbett mit Hoernern fuer 16 Zoll, hw = halbe Breite aussen am Horn"""
    f=hw-23.6;pf=[(204,16.5),(212.6,17.6),(213.4,18.4+f*.55),(216.0,19.0+f),(217.5,20.2+f),(R,21.8+f),(216.8,23.2+f),(215.0,23.6+f),(213.2,22.9+f),(211.6,21.5+f),(208.6,20.5+f),(205.0,19.9+f),(202.8,18.7+f),(201.0,16.4+f),(198.8,14.6+f*.8),(194.8,12.4+f*.6),(191.8,10.0+f*.4),(190.2,8.2),(188.2,5.2),(187.4,0)]
    return rev([(pf[0][0],-pf[0][1])]+pf+[(r,-w) for r,w in pf[-2:0:-1]],72,closed_prof=True)
def raeder(B,p):
    for e,c,sf in(('wheel_f',AF,'__v'),('wheel_r',AR,'__h')):B.an(e,p.xf(AX,c),sf)
@teil('felgen','fel_breit',SM)
def _(B):
    """breite Alufelge 2,15 x 16: hohes Bett, poliertes Horn, schwarze Speichen mit Alunippeln (Trommelnabe bleibt)"""
    p=P();g=bett(31.);p.add(g,'chrom');p.add(rev([(214,23.),(219.5,24.6),(217.2,29.6),(214.,30.2),(214.,26.)],72,closed_prof=True),'reifen');p.add(rev([(214,-26.),(214,-30.2),(217.2,-29.6),(219.5,-24.6),(214,-23.)],72,closed_prof=True),'reifen')
    for s in(1,-1):p.add(rev([(203.4,s*26.3),(204.4,s*27.35),(208.4,s*28.1),(209.2,s*28.)][::s],72),'gefraest')
    q=ML.spokes();q=P(*[(it[0],{ML.SCHR:'schwarz'}.get(it[1],it[1]) if k!=2 else 'gefraest',*it[2:]) for k,it in enumerate(q.it)]);p+=q
    for s,d,H,Rm in ML._speichen(76.,188.,29):p.add(rev([(6.4,-1.2),(5.6,.6),(4.4,1.4),(3.4,1.6),(3.,.6)],10).xf(aim(unit(-Rm*[1,1,0]),(0,0,1)),Rm),'chrom')
    p+=ML.valve(95);raeder(B,p)
@teil('felgen','fel_carbon',SM)
def _(B):
    """Carbon-Raeder: sieben schlanke Doppelspeichen mit Drall, Felgenring aus Sichtcarbon, gefraester Mittelring mit Titanschrauben"""
    p=P();a,F=speichen(7,92.,178.,9.,6.,versatz=26.,rk=7.,nabe=95.,ring=190.,innen=82.4);H=lambda r:np.interp(r,[82,96,112,150,176,184,192],[29,28,20.5,13.5,12.5,14,14.5]);p.add(guss(a,F,H,3.,(15.,15.),7.),'carbon')
    p.add(bett(24.6),'carbon');q=[(82.2,-30.),(82.2,-34.4),(83.4,-35.4),(93.4,-35.4),(95.,-33.8),(95.,-28.),(82.2,-28.)];p.add(rev(q,72,closed_prof=True),'gefraest');p.add(rev([(82.2,28.),(93.6,28.),(93.6,30.6),(92.6,31.4),(82.2,31.4)],72,closed_prof=True),'gefraest')
    for i in range(7):t=2*math.pi*(i+.5)/7;p+=P(*bolt(6,10,5,typ='inbus',m='titan').xf(aim((0,0,-1)),(88.4*math.cos(t),88.4*math.sin(t),-35.4)).it)
    p+=ML.valve(360/7*1.5,186.);raeder(B,p)
# ================================================================ Zylinder und Koepfe. Bezug wie moped_zylinder.py: x, v vorn, w Zylinderachse. Koepfe sitzen auf jedem Zylinder (Fuge bei w 147)
import moped_zylinder as ZY
from teile_zub_lib import text_geo
FONT_=ML.FX;FUGE=153.5;KOPFWEG=['zylinder__%s__k'%k for k in('stock','60','70','90','125','130')]
def zub_id(i):return 'zylinder__'+i+'__k'
def kopfbund(p,m,r=35.):p.add(rev([(r,FUGE-9),(r,FUGE-.5)],30).xf(t=(0,-1,0)),m)
def kerzensitz(p,m,w=FUGE,r=20.):
    K_=ZY.KERZE;p.add(rev([(r+3,w-.5),(r-1.5,w+2.5),(16.5,K_-3.4),(15.6,K_-2.4),(14.4,K_-2.4)],26),m);p.add(rev([(14.4,K_-2.4),(13.8,K_-3.),(0,K_-3.)],24),'gefraest')
def bolzen(p,m,w,st=None,h=3.2,r=8.):
    for a,b in st or [(sx*26.,sv*26.) for sx in(1,-1) for sv in(1,-1)]:p.add(rev([(r+.4,w-.5),(r-.4,w+h-.6),(r-1.,w+h),(0,w+h)],16).xf(t=(a,b,0)),m);p+=ZY.nut().xf(t=(a,b,w+h))
def rippe_v(p,x,o,t,m,schraeg=0.,bev=.45):
    """senkrechte gefraeste Rippe in der Ebene (v,w), Dicke t, oben um schraeg Grad nach aussen gekippt"""
    M=np.stack([V3([0,1.,0]),V3([math.sin(rad(schraeg)),0,math.cos(rad(schraeg))]),V3([math.cos(rad(schraeg)),0,-math.sin(rad(schraeg))])],1);p.add(ext(ccw(V3(o,float)),-t/2,t/2,bev,k=1).xf(M,(x,0,FUGE)),m)
def kopf(B,p):
    """Kopf ans Moped; S50-Serienzylinder hat die Kerze im Kopf, darum dort mit Kerze"""
    if B.bike=='s50':p+=ZY.zuendkerze()
    B.an('frame',ML.zy(p).xf(t=S5.EN))
KA=dict(aus=KOPFWEG)
@teil('kopf','kpf_kuehl',SM,**KA)
def _(B):
    """grosser Faecherkopf aus hellem Guss: der groesste Faecher von allen, sechs Stehbolzen"""
    p=P();p+=ZY.faecherkopf(dict(m=8,fx=106.,fh=77.,fv=58.,df=2.3,mat='motor'),FUGE);kopf(B,p)
@teil('kopf','kpf_sport',SM,farbe=['#1c4fb4',.82,.3],farben={'kpf_gold':['#c9962c',.9,.26]},**KA)
def _(B):
    """CNC-Kopf aus dem Vollen, blau eloxiert: zwoelf gerade Rippen mit gebrochenen Ecken, Seitenwangen, Kerze in der Mitte"""
    p=P();kopfbund(p,'rot');p.add(ext(rrect(112,94,7,30),FUGE-1.5,FUGE+4.,.8,k=1),'rot');kerzensitz(p,'rot');bolzen(p,'rot',FUGE+4,h=2.4)
    for i in range(12):
        x=-55+10*i;a=abs(x);f=1. if a>50 else 0.;o=[(-47,-4),(47,-4),(47,19),(38,34),(-38,34),(-47,19)]
        if a>50:rippe_v(p,x,o,3.6,'rot',0.);continue
        if a<20:
            for s in(1,-1):rippe_v(p,x,[(s*47,-4),(s*47,19),(s*38,34),(s*(21 if a>8 else 24),34),(s*(19 if a>8 else 22),4),(s*(19 if a>8 else 22),-4)],2.4,'rot')
        elif a<35:
            for s in(1,-1):rippe_v(p,x,[(s*47,-4),(s*47,19),(s*38,34),(s*36.5,34),(s*36.5,0),(s*36.5,-4)],2.4,'rot')
            rippe_v(p,x,[(-15.5,-2),(15.5,-2),(15.5,22),(11,34),(-11,34),(-15.5,22)],2.4,'rot')
        else:rippe_v(p,x,o,2.4,'rot')
    for s in(1,-1):
        p.add(ext(rrect(78,21,4,c=(0,12)),0,.7,.3,k=1).xf(aim((s,0,0),(0,0,1)),(s*56.8,0,FUGE)),'gefraest');g=text_geo('CNC',FONT_,11,.7,1.2,.1,True);p.add(g.xf(aim((s,0,0),(0,0,1)),(s*57.4,0,FUGE+12)),'schwarz')
    kopf(B,p)
@teil('kopf','kpf_renn',SM,farbe=['#c79a3c',.85,.27],**KA)
def _(B):
    """Renn-Kopf mit wechselbarem Einsatz: schwarze Ringrippen, goldener Einsatz mit sechs Schrauben in der Mitte"""
    p=P();kopfbund(p,'schwarz');p.add(rev([(44,FUGE-1.5),(44,FUGE+1),(37,FUGE+4),(36,FUGE+30),(34,FUGE+31),(30,FUGE+31)],48),'schwarz')
    for i,(a,b) in enumerate(((60,52),(60,52),(58,50.5),(55,48),(51,45))):
        w=FUGE+.5+i*7.2;o=superell(a,b,3.4,56);p.add(ext(o,w-1.3,w+1.3,.5,[circle(33,40)],k=1),'schwarz');z=inset(ccw(o),.05);p.add(grid(np.stack([np.c_[z,np.full(len(z),w-.55)],np.c_[z,np.full(len(z),w+.55)]],1),True,False).xf(S=(1.0012,1.0012,1.)),'gefraest')
    p.add(rev([(30.2,FUGE+20),(30.2,FUGE+33),(29,FUGE+34.4),(17.4,FUGE+34.4),(16.4,FUGE+33.4),(16.2,ZY.KERZE+1.),(14.4,ZY.KERZE-1.),(14.4,ZY.KERZE-2.4)],48),'rot');p.add(rev([(14.4,ZY.KERZE-2.4),(0,ZY.KERZE-2.6)],24),'gefraest')
    for i in range(6):t=rad(60*i+30);p+=bolt(5,8.5,4.6,typ='inbus').xf(t=(23.6*math.cos(t),23.6*math.sin(t),FUGE+34.4))
    for sx in(1,-1):
        for sv in(1,-1):p+=ZY.nut(11,6).xf(t=(sx*34.5,sv*29.5,FUGE+30.6));p.add(rev([(7.5,FUGE+26),(7.5,FUGE+30),(6.8,FUGE+30.7),(0,FUGE+30.7)],16).xf(t=(sx*34.5,sv*29.5,0)),'schwarz')
    kopf(B,p)
@teil('kopf','kpf_dt80',SM,**KA)
def _(B):
    """runder Kopf nach Art der alten 80er: hohe duenne Rippen im Kranz um die Kerze, schwarze Gummikloetze dazwischen"""
    p=P();m='zinkguss';kopfbund(p,m);p.add(rev([(66,FUGE-2.2),(67,FUGE-1.4),(67,FUGE+.6),(66,FUGE+1.6),(24,FUGE+2.4)],60),m);p.add(rev([(66,FUGE-2.2),(34,FUGE-2.2)],60),m);kerzensitz(p,m,FUGE+1);bolzen(p,m,FUGE+2);r=np.random.default_rng(80);R=66.;H=44.
    X=[4.2+8.6*i for i in range(8)]
    for i,x in enumerate(X):
        va=math.sqrt(R*R-x*x);vi=math.sqrt(max(0,31.**2-x*x));dh=-4. if x>55 else 0.
        for s in(1,-1):
            stk=[(vi,va)] if vi>6 else []
            for a,b in stk:
                for q in(1,-1):
                    h=H+dh+r.uniform(-.3,.3);l=b-a;o=fillet([(q*a,0),(q*b,0),(q*(b+1.5),h*.55),(q*(b-2),h),(q*(a+l*.12),h*(.98)),(q*a,h*.62)],[0,0,14,min(9,l*.4),min(7,l*.3),5],12,True);rippe_v(p,s*x,o,2.3,m,s*r.uniform(-.2,.2),.7)
            if vi<=6:
                h=H+dh;o=fillet([(-va,0),(va,0),(va+1.,h*.5),(va-4,h),(-va+4,h),(-va-1.,h*.5)],[0,0,14,min(12,va*.5),min(12,va*.5),14],12,True);rippe_v(p,s*x,o,2.3,m,0.,.7)
    for q in(1,-1):
        for i,x in enumerate((np.r_[-V3(X[:6])[::-1],X[:6]])[:-1]):
            c=x+4.3;va=math.sqrt(R*R-c*c);p.add(ext(rrect(6.2 if abs(c)>1 else 6.0,11,1.2),H-7.,H+1.6,.8,k=1).xf(t=(c,q*(va-10.),FUGE)),'gummi')
    kopf(B,p)
def schlauch(p,pts,r=8.6,m='gummi',schellen=True,fil=26):
    w=fillet(V3(pts),fil,8);p.add(tube(w,r,16),m)
    if schellen:
        for a,b in((w[0],w[1]),(w[-1],w[-2])):
            d=unit(b-a);M=aim(d);o=a+d*9;p.add(rev([(r+.1,-4),(r+.9,-4),(r+.9,4),(r+.1,4)],22).xf(M,o),'edelstahl');p.add(ext(rrect(6,7,1.2),r,r+6,.6,k=1).xf(M@V3([[0,0,1.],[1,0,0],[0,1,0]]),o),'edelstahl');p+=P(*bolt(4,6.5,3,typ='hex').xf(M@aim((0,1,0)),o+M@V3([r+3.5,3.4,0])).it)
KU=V3([0,203,541.])                                                                           # Kuehlermitte: Luecke zwischen Kopf, Tank und dem voll eingefederten Kotfluegel
def kuehler(p,b=152.,h=92.,d=24.,m='schwarz'):
    """kleiner Alukuehler vor dem Zylinder: Netz mit Lamellen, zwei Seitenkaesten, Deckel, zwei Laschen hoch an den Rahmen"""
    R=rotm((1,0,0),-8.);X=lambda g:g.xf(R@V3([[1.,0,0],[0,0,1.],[0,1.,0]])@np.diag([1.,1.,1.]),KU);q=P()                    # lokal: x rechts, y hoch, z vorn
    def an(g,mm):v=g.V@(V3([[1.,0,0],[0,0,1.],[0,1.,0]]));q.add(Geo((v@R.T)+KU,g.T[:,::-1],None),mm)
    bi=b-30
    for s in(1,-1):an(ext(rrect(16,h,5,c=(s*(b/2-8),0)),-d/2,d/2,2.,k=2),m);an(ext(rrect(bi+4,6,1.,c=(0,s*(h/2-3))),-d/2+1,d/2-1,.6,k=1),m)
    n=13;y0=-h/2+7.5;st=(h-15)/(n-1)
    for i in range(n):an(ext(rrect(bi+2,1.5,.3,c=(0,y0+i*st)),-d/2+3,d/2-3,0,k=1),m)
    for i in range(n-1):
        k=44;x=np.linspace(-bi/2,bi/2,k);y=np.where(np.arange(k)%2==0,y0+i*st+.7,y0+(i+1)*st-.7)
        for z in(-d/2+4.5,d/2-4.5):g=grid(np.stack([np.stack([x,y-.35,np.full(k,z)],1),np.stack([x,y+.35,np.full(k,z)],1)],1));an(g,'alu');an(g.flip(),'alu')
    an(ext(V3([(-bi/2,-h/2+4),(bi/2,-h/2+4),(bi/2,h/2-4),(-bi/2,h/2-4)]),-.5,.5,0,k=1),'schwarz')
    an(rev([(0,0),(13,0),(13.6,1),(13.6,5),(12,7),(0,7.6)],26).xf(aim((0,1,0),(0,0,1)),(b/2-9,h/2-.5,0)),'gefraest');p+=q
    for s in(1,-1):
        a=KU+R@V3([s*46,0,h/2-2]);e=V3([s*46,176,694]);p.add(sweep(fillet([a,a+[0,-2,18],e],14),rrect(14,2.6,.8),up=(1,0,0)) if False else tube([a,a+V3([0,-4,24]),e],4.2,12,fil=16),'schwarz');p+=bolt(6,10,4).xf(aim((0,1,0)),a+[0,3.6,4]) if False else P()
        p.add(rev([(4.2,-6),(7,-6),(8,-5),(8,2),(4.2,3)],18).xf(aim(unit(V3([0,-4,24]))),a+V3([0,-.4,2])),'schwarz')
    tu=lambda x,y:KU+R@V3([x,-d/2,y]);return tu
def stutzen(p,o,d,r=7.,l=20.,m='gefraest'):p.add(rev([(r+3,-2),(r+3,2),(r,3.4),(r,l-3),(r+1.,l-2),(r+.6,l),(r-1.6,l),(r-1.6,l-6),(0,l-6)],20).xf(aim(unit(V3(d))),o),m)
def wasserkopf(p,m):
    """glatter Kopf mit Wassermantel, gefraester Deckel mit acht Schrauben, zwei Schlauchanschluesse"""
    kopfbund(p,m);p.add(ext(superell(57,52,4.2,60),FUGE-1.5,FUGE+9,1.6,k=2),m);p.add(rev([(47,FUGE+8.8),(47,FUGE+21),(45,FUGE+24),(41,FUGE+25.4),(17.6,FUGE+27.),(16.2,FUGE+25.6),(15.6,ZY.KERZE-1.),(14.4,ZY.KERZE-2.4)],56),m);p.add(rev([(14.4,ZY.KERZE-2.4),(0,ZY.KERZE-2.6)],24),'gefraest')
    p.add(rev([(47.05,FUGE+10.5),(47.7,FUGE+10.9),(47.7,FUGE+13),(47.05,FUGE+13.4)],56),'gefraest')
    for i in range(8):t=rad(45*i+22.5);p+=bolt(6,9.5,4.8,typ='inbus').xf(t=(37*math.cos(t),37*math.sin(t),FUGE+25.6))
    for sx in(1,-1):
        for sv in(1,-1):p+=ZY.nut(12,6).xf(t=(sx*46,sv*40,FUGE+9))
def wasser(B,p,q):
    """Kuehler und Schlaeuche in Fahrzeuglage an den fertigen Motor"""
    tu=kuehler(q);W=lambda x,v,w:S5.EN+ML.zp(x,v,w)
    a=W(33,28,FUGE+17);d=ML.ZF@unit(V3([.75,.66,0]));stutzen(q,a,d);b=tu(62,24);stutzen(q,b,(0,-1,0));schlauch(q,[a+d*8,a+d*34,b+V3([4,-34,-26]),b+V3([0,-30,0]),b+V3([0,-8,0])],8.4)
    a=W(-33,28,FUGE+17);d=ML.ZF@unit(V3([-.75,.66,0]));stutzen(q,a,d);b=tu(-62,-30);stutzen(q,b,(0,-1,0));schlauch(q,[a+d*8,a+d*30,b+V3([-4,-32,-8]),b+V3([0,-26,0]),b+V3([0,-8,0])],8.4,fil=16)
    return ML.zy(p).xf(t=S5.EN)+q
@teil('kopf','kpf_wasser',SM,farbe=['#a01418',.8,.28],**KA)
def _(B):
    """wassergekuehlter Kopf, rot eloxiert, mit kleinem Kuehler vor dem Motor und zwei Schlaeuchen"""
    p=P();wasserkopf(p,'rot')
    if B.bike=='s50':p+=ZY.zuendkerze()
    B.an('frame',wasser(B,p,P()))
def zyl_teil(B,basis,mat,kmat=None,zahl=None,gummi=False,kanten=False,membran=False,**ab):
    """Zylinder der Faecher-Familie mit eigenem Aussehen: Guss hell oder schwarz, blanke Rippenkanten, Gummistaebe zwischen den Rippen, gegossene Zahl, Membrankasten"""
    K=dict(ZY.KZ[basis],mat=mat);K.update(ab);p,top=ZY.rippenzylinder(K);n,w0,st,wx,wv=K['n'],K['w0'],K['st'],K['wx'],K['wv']
    if kanten:
        for i in range(n):
            s=1-.035*max(0,2-i);o=ccw(fillet([(-wx*s,-wv*s-3),(wx*s,-wv*s-3),(wx*s,wv*s),(-wx*s,wv*s)],[13,13,12,12],23,True));o=inset(o,-.06);w=w0+i*st;p.add(grid(np.stack([np.c_[o,np.full(len(o),w-.55)],np.c_[o,np.full(len(o),w+.55)]],1),True,False),'gefraest')
    if gummi:
        for s in(1,-1):
            for v in(-wv*.52,wv*.42):p.add(lathe([(0,w0-2.4),(4.3,w0-2.4),(4.3,top+1.6),(0,top+1.6)],12,1.2).xf(t=(s*(wx-3.4),v,0)),'gummi')
    if zahl:
        h=st*2.;w=w0+st*(n-2.5)
        for s in(1,-1):
            M=aim((s,0,0),(0,0,1));p.add(ext(rrect(8.+7.4*len(zahl),h+4,2.4,12),-6,0,1.,k=1,bot=False).xf(M,(s*(wx+1.),-2 if not gummi else -3.,w)),mat);p.add(text_geo(zahl,FONT_,h*.78,.9,.6,.12,True,seg=3).xf(M,(s*(wx+1.),-2 if not gummi else -3.,w)),'gefraest' if mat=='schwarz' else mat)
    if membran:
        M=aim((0,-1,0),(0,0,1));p.add(ext(rrect(70,44,9,24),42,53,1.2,k=1,bot=False).xf(M,(0,0,115)),mat);p.add(ext(rrect(70,44,9,24),53,54,0,k=1,bot=False).xf(M,(0,0,115)),'gummi');p.add(ext(rrect(70,44,9,24),54,62,1.4,k=2,bot=False).xf(M,(0,0,115)),'gefraest')
        for x in(-28.5,0,28.5):
            for w in(-16.5,16.5):p+=bolt(5,8.5,4.4,typ='inbus').xf(M,(x,-62,115+w))
    p+=ZY.zuendkerze();q=P();q+=ZY.faecherkopf(dict(K,mat=kmat or mat),top+6.5)
    if kanten and (kmat or mat)=='schwarz':pass
    B.an('frame',(ML.zy(p)+ZY.mutter()).xf(t=S5.EN));B.an('frame',ML.zy(q).xf(t=S5.EN),'__k')
S1=['s51','s51e']
for i_,mo_,a_ in (('zyl_50s',S1,dict(basis='stock',mat='motor',zahl='50')),('zyl_50g',S1,dict(basis='stock',mat='schwarz',kmat='motor',zahl='50',wx=53.,wv=44.)),('zyl_50r',S1,dict(basis='stock',mat='zinkguss',kmat='schwarz',gummi=True,zahl='50',n=6,st=8.6)),
    ('zyl_60p',S1,dict(basis='60',mat='motor',gummi=True,zahl='60')),('zyl_60r',S1,dict(basis='60',mat='schwarz',kmat='motor',kanten=True,zahl='60',wx=57.)),('zyl_70r',S1,dict(basis='70',mat='schwarz',kmat='schwarz',kanten=True,zahl='70')),
    ('zyl_85',S1,dict(basis='70',mat='zinkguss',gummi=True,zahl='85',wx=63.,wv=51.,fx=89.)),('zyl_90m',S1,dict(basis='90',mat='motor',membran=True,gummi=True,zahl='90',wx=71.)),('zyl_110',S1,dict(basis='125',mat='motor',gummi=True,zahl='110',fx=98.,fh=68.)),
    ('zyl_m70',['s50'],dict(basis='70',mat='motor',gummi=True,zahl='70')),('zyl_m90',['s50'],dict(basis='90',mat='schwarz',kmat='motor',kanten=True,zahl='90')),('zyl_m110',['s50'],dict(basis='125',mat='schwarz',kmat='schwarz',kanten=True,zahl='110'))):
    @teil('zylinder',i_,SM if i_ in('zyl_50s','zyl_50r') else mo_)
    def _(B,a_=a_):zyl_teil(B,**a_)
@teil('zylinder','zyl_170w',S1,farbe=['#1d1f23',.8,.3])
def _(B):
    """wassergekuehlter Rennzylinder: glatter Alumantel ohne Rippen, breiter Fuss, ovaler Auslassflansch, Kopf schwarz eloxiert, Kuehler und Schlaeuche"""
    p=P();m='motor';p+=ZY.fuss(m,147.,40.);p.add(rev([(44,86),(47,89),(47,92)],40),m);h=[(0,-3.,92),(.0,0,94.),(0,0,142),(0,-1.5,145.5)]
    o=superell(57,53,4.,64);z=[(inset(ccw(o),3.),90.6),(inset(ccw(o),.8),91.6),(ccw(o),93.4),(ccw(o),141.6),(inset(ccw(o),.8),143.4),(inset(ccw(o),3.),144.4)];p.add(grid(np.stack([np.c_[q,np.full(len(q),w)] for q,w in z],1),True,False),m);p.add(cap(z[0][0],90.6,False),m);p.add(cap(z[-1][0],144.4),m)
    for w in(104.,130.):p.add(grid(np.stack([np.c_[inset(ccw(o),-d),np.full(len(o),w+a)] for d,a in((-.2,-3.4),(1.3,-2.2),(1.3,2.2),(-.2,3.4))],1),True,False),m)                                                   # Sicken
    p+=ZY._stutzen(m,52.);p+=ZY.einlass(m,51.);M=aim((0,1,0),(0,0,1));p.add(ext(superell(36,24,2.6,30),44,56.,1.2,k=1,bot=False).xf(M,(0,0,ZY.AUSLASS[2])),m)
    for x in(-29,29):p+=ZY.nut(10,5,6).xf(M,(x,56.,ZY.AUSLASS[2]))
    for s in(1,-1):N=aim((s,0,0),(0,0,1));p.add(ext(rrect(40,20,3,16),0,2.6,.8,k=1,bot=False).xf(N,(s*56.6,0,117)),m);p.add(text_geo('170',FONT_,14,.8,.8,.12,True,seg=3).xf(N,(s*59.2,0,117)),'gefraest')
    p+=ZY.zuendkerze();q=P();wasserkopf(q,'rot');r=P();B.an('frame',(ML.zy(p)+ZY.mutter()).xf(t=S5.EN));B.an('frame',wasser(B,q,r),'__k')
KOPFWEG+=['zylinder__%s__k'%i for i in('zyl_50s','zyl_50g','zyl_50r','zyl_60p','zyl_60r','zyl_70r','zyl_85','zyl_90m','zyl_110','zyl_m70','zyl_m90','zyl_m110','zyl_170w')]
# ================================================================ Federbeine: oberes Auge im Ursprung, Daempfer entlang -z, zwei Stueck gespiegelt. Drei Knoten wie beim Serienteil, damit das Einfedern stimmt
def auge(z,m):
    p=P();p.add(lathe([(8.6,-12),(14.2,-12),(14.2,12),(8.6,12)],30,1.6).xf(AX,(0,0,z)),m);p.add(rev([(5.5,-14.6),(8.6,-14.8),(10.2,-14.0),(10.2,-12.2),(8.8,-11.6)],22).xf(AX,(0,0,z)),'gummi');p.add(rev([(8.8,11.6),(10.2,12.2),(10.2,14.0),(8.6,14.8),(5.5,14.6)],22).xf(AX,(0,0,z)),'gummi')
    p.add(rev([(14,0),(14,1.8),(13.2,2.5),(5,2.5)],26).xf(AX,(14.9,0,z)),'schraube');q=bolt(10,17,7.5,typ='mutter',washer=False,ueber=5).xf(AX,(17.4,0,z));return p+q
def federbeine(B,o,u,f,zf0,m='schwarz'):
    M=B.M;ko,ku=M['daempfer__stock'],M['daempfer__stock__u'];R,A=ko.R,ko.o;L_=float(np.linalg.norm(ku.o-A));o+=auge(0,m);u+=auge(-L_,m);xs=S5.SHO[0]
    zw=lambda q:(q.xf(t=(xs,0,0))+q.mir().xf(t=(-xs,0,0))).xf(R,A);nm=B.pre;B.an('frame',zw(o),o=A,R=R);B.unter(nm,zw(u),nm+'__u',ku.o,ku.R);B.unter(nm,zw(f),nm+'__f',A+R@V3([0,0,zf0]),R)
def dlen(B):return float(np.linalg.norm(B.M['daempfer__stock__u'].o-B.M['daempfer__stock'].o))
def kerbring(p,r,z0,z1,m,n=20,t=1.5,innen=None):
    p.add(ext(V3([((r+(t if i%2 else 0))*math.cos(math.pi*i/n),(r+(t if i%2 else 0))*math.sin(math.pi*i/n)) for i in range(2*n)]),z0,z1,.8,k=1),m)
def windung(p,r,z0,z1,m,st=2.2,t=.7):
    n=max(2,int((z1-z0)/st));p.add(rev([(r+(t if i%2 else 0),z0+(z1-z0)*i/(2*n)) for i in range(2*n+1)],26),m)
@teil('daempfer','dae_sport',SM,farbe=['#b51217',.85,.28])
def _(B):
    """Sport-Federbeine: schwarze Feder, oben und unten rote Aluringe mit Kerben, Gewinde zum Verstellen, silberner Koerper"""
    L=dlen(B);o=P();u=P();f=P();o.add(rev([(0,-10),(14,-11),(19,-15),(19,-24),(17,-25)][::-1],36),'gefraest');o.add(rev([(6.3,-60.6),(15.6,-60.6),(17,-59),(17,-24)],30),'alu');windung(o,17.2,-58,-26,'alu');kerbring(o,24.5,-36,-28,'rot');kerbring(o,24.5,-44,-37.4,'rot');o.add(rev([(6.2,-L*.74),(6.2,-58)],18),'chrom')
    zf=(-44,-L*.80);f.add(ML.feder_(zf[1]-.6,zf[0]+.6,22.4,3.6,8.2,9,26),'feder')
    u.add(rev([(0,-L+9),(13,-L+9),(17,-L+14),(17.6,-L+20),(17.6,-L*.56),(15.5,-L*.545),(6.6,-L*.54)],36),'gefraest');u.add(rev([(6.6,-L*.54),(9.4,-L*.537),(9.4,-L*.525),(6.6,-L*.52)],20),'gummi');kerbring(u,24.5,-L*.80-8,-L*.80,'rot');kerbring(u,19.5,-L*.80-14,-L*.80-9,'schwarz')
    federbeine(B,o,u,f,zf[0],'gefraest')
@teil('daempfer','dae_tief',SM)
def _(B):
    """Tieferlegung: kurze Federbeine mit eng gewickelter silberner Feder, unten gefraeste Verlaengerung mit zwei Bohrungen"""
    L=dlen(B);o=P();u=P();f=P();o.add(rev([(0,-10),(15,-11),(25,-15),(25.6,-17),(25.6,-24),(24.4,-25.4),(18,-26)][::-1],40),'schwarz');o.add(rev([(6.2,-L*.60),(6.2,-26)],18),'chrom');zf=(-25,-L*.61)
    f.add(ML.feder_(zf[1]-.6,zf[0]+.6,22.0,3.2,11.5,8,24),'gefraest');u.add(rev([(6.6,-L*.40),(15,-L*.41),(16,-L*.42),(16,-L*.60),(25,-L*.61),(25.6,-L*.62),(25.6,-L*.64),(24,-L*.65),(19,-L*.66),(19,-L*.72),(16,-L*.74),(0,-L*.74)][::-1],40),'schwarz')
    for s in(1,-1):u.add(ext(fillet([(-9,-L*.70),(9,-L*.70),(12,-L*.80),(13,-L+4),(9,-L-13),(-9,-L-13),(-13,-L+4),(-12,-L*.80)],[3,3,9,9,9,9,9,9],20,True),s*8.4-2.6 if s>0 else -11.,s*8.4+2.6 if s>0 else -5.8,.8,[circle(4.4,16,(0,-L*.86))],k=1).xf(np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)),'gefraest')
    u+=bolt(8,13,5.5,typ='inbus').xf(AX,(11.2,0,-L*.745));u.add(tube([(-10,0,-L*.745),(10,0,-L*.745)],7.5,16),'stahl');federbeine(B,o,u,f,zf[0],'gefraest')
@teil('daempfer','dae_gas',SM,farbe=['#1c4fb4',.82,.3])
def _(B):
    """Gasdruck-Federbeine: blauer Ausgleichsbehaelter hinten daneben, schwarze progressive Feder, blaue Ringe, Zugstufenrad"""
    L=dlen(B);o=P();u=P();f=P();o.add(rev([(0,-10),(15,-11),(19.4,-15),(19.4,-34),(18,-35)][::-1],36),'gefraest');o.add(rev([(6.7,-74.6),(16.6,-74.6),(18,-73),(18,-34)],30),'alu');windung(o,18.2,-72,-36,'alu');kerbring(o,25.5,-50,-42,'rot');kerbring(o,25.5,-58,-51.4,'rot');o.add(rev([(6.6,-L*.72),(6.6,-72)],18),'chrom')
    for a,b,r in((-27,-29,16.),):
        o.add(rev([(0,-20),(11,-20),(r-.8,-22),(r,-24)][::-1],34).xf(t=(0,-37,0)),'gefraest');o.add(rev([(r,-116),(r,-24)],34).xf(t=(0,-37,0)),'rot');o.add(rev([(0,-131),(11,-131),(r-1,-129),(r,-126),(r,-116)],34).xf(t=(0,-37,0)),'gefraest')
        for z in(-46,-96):o.add(rev([(r+.1,z-4),(r+1.3,z-3.4),(r+1.3,z+3.4),(r+.1,z+4)],34).xf(t=(0,-37,0)),'schwarz')
        o.add(rev([(0,-136.5),(3,-136.5),(3.4,-135),(3.4,-131)],14).xf(t=(0,-37,0)),'messing')
    o.add(ext(rrect(20,30,6,c=(0,-20)),-33,-19,1.2,k=1),'gefraest')
    zf=(-58,-L*.82);n=9;f.add(ML.feder_(zf[1]-.6,zf[0]+.6,23.2,3.9,7.4,9,26),'feder')
    u.add(rev([(0,-L+9),(14,-L+9),(18,-L+14),(18.6,-L+18),(18.6,-L*.60),(16,-L*.585),(7,-L*.58)],36),'schwarz');u.add(rev([(7,-L*.58),(9.8,-L*.577),(9.8,-L*.56),(7,-L*.555)],20),'gummi');kerbring(u,25.5,-L*.82-8,-L*.82,'rot');kerbring(u,20.6,-L+17,-L+23,'rot',14,1.2);federbeine(B,o,u,f,zf[0],'gefraest')
@teil('daempfer','dae_luft',SM)
def _(B):
    """Luft-Federbeine: glatter Alukoerper mit Gummibalg statt Feder, Ventil oben, schmale Anzeigeringe"""
    L=dlen(B);o=P();u=P();f=P();o.add(rev([(0,-10),(17,-11),(25,-15),(26.5,-18),(26.5,-L*.34),(25.5,-L*.345),(20,-L*.345)][::-1],44),'gefraest');o.add(rev([(26.6,-34),(27.2,-33.4),(27.2,-30.6),(26.6,-30)],44),'schwarz');o.add(rev([(26.6,-L*.30),(27.4,-L*.297),(27.4,-L*.275),(26.6,-L*.272)],44),'schwarz')
    o.add(rev([(2.6,0),(4,1),(4,7),(3,9),(0,9)],12).xf(aim((0,-1,0)),(0,-26,-46)),'messing');o.add(rev([(6.4,-L*.66),(6.4,-L*.34)],18),'chrom');zf=(-L*.335,-L*.63);h=zf[0]-zf[1];g=[(21.5,zf[1])]
    for i in range(4):z=zf[1]+h*(i+.5)/4;g+=[(24.5,z-h*.10),(28.2,z-h*.035),(28.2,z+h*.035),(24.5,z+h*.10)]
    f.add(rev([(20,zf[1]-1)]+g[1:]+[(20,zf[0]+1)],44),'gummi')
    u.add(rev([(0,-L+9),(13,-L+9),(18,-L+14),(19,-L+20),(19,-L*.68),(24,-L*.66),(26.5,-L*.65),(26.5,-L*.625),(25,-L*.62),(6.6,-L*.62)],44),'schwarz')
    for z in(.72,.76,.80):u.add(rev([(19.05,-L*z-1.1),(19.6,-L*z-.6),(19.6,-L*z+.6),(19.05,-L*z+1.1)],36),'gefraest')
    federbeine(B,o,u,f,zf[0],'schwarz')
# ================================================================ neue Teile aus den Laeden (Quellen im Standblatt)
@teil('auspuff','aus_aoa4',SM)
def _(B):
    """AOA4: sieht aus wie Serie, aber dickerer Mantel, 35er Muffe mit zwei Zugfedern"""
    a=anlage(B.bike);b=a.w['stock'];p=a.zigarre(b,1.08);feder2(p,a.k,b)
    for g,_m,_k in p.it:V=g.V;V[:,0]+=5.*np.clip((-60-V[:,1])/200,0,1)*np.clip((400-V[:,2])/60,0,1)   # hinten 5 mm nach aussen: an der Achsmutter vorbei
    topf(B,'stock',p)
@teil('auspuff','aus_vabirne',SM,farbe=['#b3161a',.8,.28])
def _(B):
    """Edelstahl-Birne: blanke Kegel mit blau-goldenen Naehten, ovaler Alutopf rot eloxiert"""
    a=anlage(B.bike);p=a.auspuff('titan');topf(B,'titan',P(*[(g,{'titan':'edelstahl','carbon':'rot'}.get(m,m),k) for g,m,k in p.it]))
def speichenrad(B,hw,m,ms,nip,horn=None):
    p=P();p.add(bett(hw),m)
    if horn:
        for s in(1,-1):p.add(rev([(216.9,s*(hw+.1)),(218.4,s*(hw-1.8)),(218.2,s*(hw-2.6))][::-s],72),horn)
    q=ML.spokes();p+=P(*[(it[0],ms if k!=2 else nip,*it[2:]) for k,it in enumerate(q.it)])
    for s,d,H,Rm in ML._speichen(76.,188.,29):p.add(rev([(6.4,-1.2),(5.6,.6),(4.4,1.4),(3.4,1.6),(3.,.6)],10).xf(aim(unit(-Rm*[1,1,0]),(0,0,1)),Rm),nip)
    p+=ML.valve(95);raeder(B,p)
@teil('felgen','fel_rot',SM,farbe=['#b3201c',.05,.32])
def _(B):
    """Speichenraeder komplett rot gepulvert: Felge, Speichen und Nippel in einer Farbe"""
    speichenrad(B,23.4,'rot','rot','rot')
@teil('felgen','fel_blau',SM,farbe=['#1743b0',.85,.24])
def _(B):
    """Alu-Speichenfelgen 1,6 x 16, blau eloxiert, blanke Edelstahlspeichen"""
    speichenrad(B,24.4,'rot','edelstahl','gefraest','gefraest')
@teil('bremsen','bre_300',SM,aus=OHNE_V,mit=['bremsen__stock__h'],farbe=['#c08a24',.85,.3])
def _(B):
    """Umbausatz 300 mm: schwimmende Wellenscheibe mit goldenem Stern, schwarzer Vierkolbensattel, hinten bleibt die Trommel"""
    vorderbremse(B,300,161.,3,'schwarz',18,34.,('rot',7,14.),34,1,'schwarz',116.)
@teil('gabel','gab_dlc',SM)
def _(B):
    """Standrohre schwarz beschichtet (DLC), polierte Gleitrohre, schwarze Staubkappen, gefraeste Klemmringe"""
    o=paar(standrohr(120,ZO,'schwarz','schwarz')+P((rev([(16.1,ZU-70),(17.2,ZU-69),(17.2,ZU-65),(16.1,ZU-64)],36),'gummi',None)));q=P();fuss(q,'alu',262)
    q.add(rev(fillet([(20.6,24),(20.5,70),(20.2,90),(20.2,244),(23.6,250),(23.6,268),(22.6,270),(16.4,271)],[0,0,0,2,2,2,1.5,0],20),44),'alu')
    for z in(253,259,265):q.add(rev([(23.55,z-1.),(24.3,z-.4),(24.3,z+.4),(23.55,z+1.)],40),'gefraest')
    q.add(rev(fillet([(22.,270),(22.8,279),(20.2,285),(18.2,291),(16.1,291.6)],[0,2,2,1,0],14),36),'gummi');u=paar(q);achse(u);kotschelle(u,'alu');gabel_an(B,o,u)
ketten_teil('ket_neo','bunt angelassene Laschen in Gold, Violett und Blau',farbe=['#8f6bd0',1.,.2],ein=[['#a46bd0',1.,.18],['#3f7fd0',1.,.22]],ma='rot',mi='titan',mr='messing',h=1.05)
@teil('reifen','rei_weiss',SM,farbe=['#e6e2d6',0.,.55])
def _(B):
    """Weisswandreifen: breiter weisser Ring, Lauf mit vier Laengsrillen und Zickzack-Lamellen wie bei alten Strassenreifen"""
    zz=lambda P_,t,a:[(P_*k/4.,t+(a if k%2 else -a)) for k in range(-1,6)]
    reifen(B,(271.2,35.,0.),41.,34.,None,lambda P_:[_rille(zz(P_,t,1.5),2.4) for t in(-19.5,-6.5,6.5,19.5)]+[_rille([(P_*.25,s*27),(P_*.40,s*42)],2.2) for s in(1,-1)]+[_rille([(P_*.75,s*30),(P_*.86,s*42)],1.6) for s in(1,-1)],44,3.8,ringe=((248.,.7,.6),(222.,.8,.5)),weiss=(225.5,245.))
