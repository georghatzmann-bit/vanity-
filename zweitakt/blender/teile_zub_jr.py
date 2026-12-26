#!/usr/bin/env python3
"""Zubehoer Jetforce, Teil 4: Sitz, Lenker, Licht, Verkleidung, Gabel, Schutz, Vario-Deckel"""
from teile_zub_jn import *
from teile_zub_jet2 import rad_bauen,JF,JR
@teil('felgen','jt_fel_alu','jet',farbe=['#b9bdc2',.95,.26],farben=dict(jt_fel_alu_schwarz=['#111112',.4,.32]))
def _(B):
    """leichte Aluraeder: drei breite Y-Speichen, Horn glanzgedreht"""
    def y(i):return [(0,-24),(62,-22),(96,-30),(150,-58),(172,-66),(172,-42),(150,-36),(106,-9),(100,0),(106,9),(150,36),(172,42),(172,66),(150,58),(96,30),(62,22),(0,24)]
    def st(p,H,s):
        A,F=speichen(3,46,150,0,0,y,rk=7.,nabe=50.,ring=157.);p.add(guss(A,F,lambda r:H(r)-1.5,2.4),'rot',None);f_=45. if s=='v' else 47.
        for g in(1,-1):p.add(rev([(167.9,f_+5.6),(169.8,f_+7.05),(176.8,f_+7.75),(179.2,f_+7.2)],90).xf(M_s(g)),'gefraest')
    rad_bauen(B,3,'rot',st)
# ---------------------------------------------------------------- Gabel
def jgabel(B):
    c,E=pca(alle_punkte(B.M['gabel__stock__o'],('chrom',))*V3([1,1,1]));V=alle_punkte(B.M['gabel__stock__o'],('chrom',));V=V[V[:,0]>0];c,E=pca(V);d=E[0] if E[0][2]>0 else -E[0];d=unit(d*V3([0,1,1]));return float(c[0]),lambda z:float(c[1]+(z-c[2])*d[1]/d[2])
@teil('gabel','jt_gab_usd','jet',farbe=['#c08a24',.9,.26],farben=dict(jt_gab_usd_schwarz=['#111112',.5,.3]))
def _(B):
    x,y=jgabel(B);p,q,M,d=gabel_usd(B,(-x,x),(y(205),205),(y(606),606),(y(400),400),R=22.5,r=16.4);B.an('steer',kopie(B,'gabel__stock__o',{'chrom':None}),'__br')
    for g in(1,-1):
        a=V3([g*x,y(205),205]);q.add(rev(fillet([(0,-8),(15,-8),(20,-3),(21.5,8),(21.5,48),(19,62),(19,70),(16.6,72)],[0,3,4,4,6,3,1,1],12),40).xf(M,a),'schwarz')
        o=fillet([(y(262)-10,262),(y(205)-14,192),(660,222),(684,240),(680,264),(652,276),(y(262)+20,290)],[8,12,16,14,14,12,12],20,True);q.add(ext(ccw(o),-9,9,2.4,[circle(8,20,(657,247))],k=2).xf(YZ,(g*x*.86,0,0)),'schwarz');q.add(tube([(g*(x*.86-14),657,247),(g*(x*.86+12),657,247)],13,30),'gefraest')
    B.an('fork_lower',q,'__u')
@teil('gabel','jt_gab_sport','jet',farbe=['#c08a24',.8,.3],farben=dict(jt_gab_sport_rot=['#a01013',.6,.3]))
def _(B):
    """Sportgabel: Serienform mit farbig eloxierten Tauchrohren"""
    B.an('steer',kopie(B,'gabel__stock__o'),'__o');B.an('fork_lower',kopie(B,'gabel__stock__u',{'schwarz':'rot'}),'__u')
@teil('bremsen','jt_bre_stahl','jet',farbe=['#b01216',.75,.28],mit=['bremsen__stock__v','bremsen__stock__rv','bremsen__stock__h','bremsen__stock__rh'])
def _(B):
    """Stahlflexleitung vorn mit farbigen Anschluessen"""
    q=fillet([(-94,556,266),(-104,548,292),(-146,520,380),(-142,470,500),(-100,430,600),(-60,392,660)],44,14);p=P((tube(q,3.6,12),'edelstahl',None))
    for i in(0,-1):e=unit(V3(q[1])-V3(q[0])) if i==0 else unit(V3(q[-2])-V3(q[-1]));p.add(tube([V3(q[i]),V3(q[i])+e*22],5.4,14),'rot');p.add(hexa(12,8).xf(aim(e),V3(q[i])+e*22),'gefraest')
    B.an('fork_lower',p)
# ---------------------------------------------------------------- Lenker, Sitz
@teil('lenker','jt_len_nackt','jet',farbe=['#c79a3c',.85,.27],farben=dict(jt_len_nackt_rot=['#b01216',.75,.28],jt_len_nackt_blau=['#1445b8',.75,.28]))
def _(B):B.an('steer',kopie(B,'lenker__stock',{'schwarz':'rot'},dick=1.2))
@teil('lenker','jt_len_carbon','jet')
def _(B):B.an('steer',kopie(B,'lenker__stock',{'schwarz':'carbon'},dick=1.2))
def oben(B):
    V=alle_punkte(B.M['sitzbank__stock'],('sitz',));y=np.arange(-540,60,20.);return V,lambda q:np.interp(q,y,[V[abs(V[:,1]-k)<24][:,2].min() if (abs(V[:,1]-k)<24).any() else np.nan for k in y])
@teil('sitzbank','jt_sit_grip','jet',farbe=['#8f1114',0.,.7])
def _(B):
    """rauer Bezug mit Querrippen, farbige Mittelbahn"""
    def f(V):
        W=V.copy();k=np.clip((V[:,2]-700)/60,0,1)*np.clip((118-abs(V[:,0]))/20,0,1);W[:,2]+=k*(1.6+3.*np.clip(np.sin(V[:,1]*2*math.pi/46.)*1.6,-1,1));return W
    B.an('frame',kopie(B,'sitzbank__stock',{'plastik':'plastik'},xf=f,teilen=lambda C,m:np.where((abs(C[:,0])<62)&(C[:,2]>700),'rot','gummi') if m=='sitz' else np.full(len(C),m,object)))
@teil('sitzbank','jt_sit_flach','jet')
def _(B):
    """flache Rennbank: Polster auf gut die Haelfte, seitlich Carbon"""
    def f(V):
        W=V.copy();b=712.+np.clip(-V[:,1]-150,0,400)*.30;h=V[:,2]-b;W[:,2]=np.where(h>0,b+h*.60,V[:,2]);return W
    B.an('frame',kopie(B,'sitzbank__stock',xf=f,teilen=lambda C,m:np.where(abs(C[:,0])>104,'carbon','sitz') if m=='sitz' else np.full(len(C),m,object)))
@teil('sitzbank','jt_sit_carbon','jet')
def _(B):
    """Einsitzer: Carbonhoecker ueber dem hinteren Platz"""
    def f(V):
        W=V.copy();y=V[:,1];k=np.clip((V[:,2]-(730+np.clip(-y-150,0,400)*.30))/40,0,1);W[:,2]+=k*np.where(y<-215,62*np.exp(-((y+305)/105.)**2)*(1-.45*(V[:,0]/140)**2),0)*np.clip((-y-215)/40,0,1);return W
    B.an('frame',kopie(B,'sitzbank__stock',xf=f,teilen=lambda C,m:np.where(C[:,1]<-222,'carbon','gummi') if m=='sitz' else np.full(len(C),m,object)))
# ---------------------------------------------------------------- Licht
@teil('ruecklicht','jt_rue_led','jet')
def _(B):
    p=kopie(B,'ruecklicht__stock');p+=kopie(B,'ruecklicht__stock',{'glas':'scheibe','licht_hinten':'scheibe','blinker':'scheibe'},nur=('glas','licht_hinten','blinker'),dick=1.2);B.an('frame',p)
def blinker_glas(B,neu,punkte):
    for s in('vr','vl'):
        n='blinker__stock__'+s;p=kopie(B,n,neu);g=1 if s=='vr' else -1
        if punkte:
            D=dreiecke(B,n,('glas','blinker'));c=D.reshape(-1,3).mean(0)
            for i in range(5):
                t=strahl(D,(g*400,c[1]-34+i*17,c[2]-26+i*13),(-g,0,0))
                if t is not None:p.add(rev([(0,2.),(3.4,1.6),(5.,.4),(5.,-3)][::-1],16).xf(aim((g,.35,0)),t+[g*.6,0,0]),'blinker')
        B.an('frame',p,'__'+s)
@teil('blinker','jt_bli_led','jet')
def _(B):blinker_glas(B,{'blinker':'spiegel'},True)
@teil('blinker','jt_bli_rauch','jet')
def _(B):blinker_glas(B,{'glas':'scheibe'},False)
@teil('scheinwerfer','jt_lic_led','jet')
def _(B):
    """Leuchtringe: je ein weisser Ring auf dem Scheinwerferglas, Linse in der Mitte"""
    D=dreiecke(B,'frame',('glas',));V=alle_punkte(B.M['frame'],('licht_vorn',));V=V[V[:,0]>0];c=(V.min(0)+V.max(0))/2;p=P()
    for g in(1,-1):
        for R,r in((31.,2.6),(23.,1.6)):
            q=[strahl(D,(g*(c[0]+R*math.cos(a)),1000,c[2]+R*math.sin(a)),(0,-1,0)) for a in np.linspace(0,2*math.pi,49)];q=V3([k+V3([0,.8,0]) for k in q if k is not None])
            if len(q)>10:p.add(tube(q,r,10),'licht_vorn' if R>25 else 'schwarz')
    B.an('frame',p)
@teil('tacho','jt_tac_koso','jet',farbe=['#ff5a1e',0.,.3],farben=dict(jt_tac_koso_blau=['#1f7bff',0.,.3],jt_tac_koso_gruen=['#38d430',0.,.3]),mit=['tacho__stock'])
def _(B):
    """farbiger Ring um das grosse Instrument, zwei kleine um die Nebeninstrumente"""
    o=B.ort('tacho__stock');V=alle_punkte(B.M['tacho__stock'],('tacho','zeiger','dekorw','rot'));c,E=pca(alle_punkte(B.M['tacho__stock'],('dekorw',)));n=E[2] if E[2][1]<0 else -E[2];M=aim(n);D=dreiecke(B,'tacho__stock');p=P()
    for x,R in((0,41.),(-66,18.),(66,18.)):
        k=o+V3([x,0,0]);t=strahl(D,k+n*80,-n);k=t if t is not None else k;p.add(rev([(R,-1),(R+3.4,-1),(R+4,0),(R+4,2.6),(R+3,3.6),(R+.8,3.6),(R,2.8)],60).xf(M,k+n*1.),'rot')
    B.an('steer',p)
# ---------------------------------------------------------------- Kotfluegel, Verkleidung
@teil('kotfluegel','jt_kot_carbon','jet')
def _(B):
    B.an('fork_lower',kopie(B,'kotfluegel__stock__v',{'lack2':'carbon'}),'__v');B.an('swingarm',kopie(B,'swingarm',{'schwarz':'carbon'},[((0,-1,0),585.),((0,0,1),430.)],nur=('schwarz',),dick=.8),'__h')
@teil('kotfluegel','jt_kot_kurz','jet')
def _(B):B.an('fork_lower',kopie(B,'kotfluegel__stock__v',None,[((0,-.8,.6),-.8*770+.6*470),((0,.6,.8),.6*470+.8*400)]),'__v')
@teil('verkleidung','jt_vkl_carbon','jet')
def _(B):B.an('frame',kopie(B,'frame',{'lack':'carbon'},nur=('lack',),dick=.7))
@teil('verkleidung','jt_vkl_gfk','jet',farbe=['#c9c4ae',0.,.55])
def _(B):
    """rohes GFK ohne Aufkleber, Schnellverschluesse am Rand"""
    B.an('frame',kopie(B,'frame',{'lack':'rot'},nur=('lack',),dick=.7));D=dreiecke(B,'frame',('lack',));p=P()
    for g in(1,-1):
        for y,z in((470,640),(400,430),(250,330),(60,290),(-300,690),(-620,800)):
            t=strahl(D,(g*400,y,z),(-g,0,0))
            if t is not None and abs(t[0])>80:p.add(rev([(0,0),(8,0),(8.6,.6),(8,2.4),(2.2,2.8),(2.2,1.8),(0,1.8)],20).xf(aim((g,0,0)),t+[g*.6,0,0]),'gefraest')
    B.an('frame',p,'__v')
@teil('verkleidung','jt_vkl_gitter','jet')
def _(B):gitter(B,(0,384,486),(0,-6,100),190,176)
@teil('kuehlung','jt_kue_gross','jet')
def _(B):kuehler(B,(0,396,478),(0,-6,100),158,172,13.)
# ---------------------------------------------------------------- Ansaugkasten, Vario-Deckel, Schutz
@teil('luftfilter','jt_luf_carbon','jet')
def _(B):B.an('swingarm',kopie(B,'swingarm',{'kasten':'carbon'},nur=('kasten',),dick=1.2))
@teil('luftfilter','jt_luf_offen','jet',farbe=['#b3161a',0.,.95])
def _(B):
    """Schaumfilter ueber dem Ansaugkasten: grobe Zellen, zwei Spannbaender"""
    p=kopie(B,'swingarm',{'kasten':'rot'},nur=('kasten',),xf=lambda V:V+np.stack([-(4+1.6*np.sin(V[:,1]*.55)*np.sin(V[:,2]*.6)),0*V[:,0],0*V[:,0]],1));B.an('swingarm',p)
@teil('motordeckel','jt_mdk_loch','jet',farbe=['#c5c8cc',.95,.26],farben=dict(jt_mdk_loch_rot=['#a80f12',.6,.3],jt_mdk_loch_gold=['#c79a3c',.85,.28]))
def _(B):
    """gelochte Alublende auf dem Vario-Deckel, folgt der Woelbung, dunkler Grund"""
    D=dreiecke(B,'swingarm',('schwarz','zinkguss','grauguss'));Y=np.arange(-600,-200,8.);Z_=np.arange(180,400,8.);T=np.full((len(Y),len(Z_)),np.nan)
    for i,y in enumerate(Y):
        for j,z in enumerate(Z_):
            t=strahl(D,(-400,y,z),(1,0,0))
            if t is not None and t[0]<-90:T[i,j]=t[0]
    G=np.nanmedian(T[np.isfinite(T)&(T<-125)]);T=np.where(np.isfinite(T)&(T>-175),T,G);T=np.minimum(T,G+6.)
    for _ in range(3):T=(T+np.roll(T,1,0)+np.roll(T,-1,0)+np.roll(T,1,1)+np.roll(T,-1,1))/5
    def f(x,y,h):
        a=np.clip((np.asarray(x,float)+600)/8,0,len(Y)-1.01);b=np.clip((np.asarray(y,float)-180)/8,0,len(Z_)-1.01);i,j=a.astype(int),b.astype(int);u,v=a-i,b-j;t=T[i,j]*(1-u)*(1-v)+T[i+1,j]*u*(1-v)+T[i,j+1]*(1-u)*v+T[i+1,j+1]*u*v;return np.stack([t-6.-h,np.asarray(x,float),np.asarray(y,float)],1)
    o=fillet([(-552,262),(-520,232),(-300,226),(-262,262),(-262,304),(-300,334),(-520,334),(-552,308)],[20,24,26,20,20,26,24,20],14,True);H=[]
    for i in range(22):
        for j in range(8):
            y,z=-548+i*13.4+(6.7 if j%2 else 0),238+j*11.8
            if Polygon(o).buffer(-9).contains(Point(y,z)) and math.hypot(y+392,z-287)>30:H.append(circle(4.1,6,(y,z)))
    p=P((formblech(o,H,lambda x,y,h:f(x,y,h),1.8),'rot',None),(formblech(Polygon(o).buffer(-3).exterior.coords[:-1],[],lambda x,y,h:f(x,y,h-4.),.8),'schwarz',None))
    for y,z in((-530,284),(-440,244),(-300,240),(-282,300),(-440,324)):t=f([y],[z],2.)[0];p+=bolt(6,typ='inbus').xf(aim((-1,0,0)),t)
    B.an('swingarm',p)
@teil('buegel','jt_bue_stunt','jet',farbe=['#111112',.2,.4],farben=dict(jt_bue_stunt_rot=['#b01216',.1,.3],jt_bue_stunt_weiss=['#e9e9e6',0.,.35]))
def _(B):
    """Stuntbuegel: Rohrschleife unter dem Trittbrett, zwei Gleiter, Querrohr"""
    p=P((tube([(-120,150,226),(120,150,226)],11,18),'rot',None))
    for g in(1,-1):
        p.add(tube([(g*92,262,226),(g*200,246,244),(g*244,180,292),(g*246,-60,292),(g*206,-150,250),(g*92,-160,230)],12.5,22,fil=44),'rot');p.add(tube([(g*245,70,292),(g*212,66,250),(g*100,66,228)],10.,18,fil=26),'rot')
        for y in(150,-20):p.add(rev([(12.8,-24),(20,-24),(23,-20),(23,20),(20,24),(12.8,24)],30).xf(aim((0,1,0)),(g*245,y,292)),'plastik')
        for c in((g*92,262,226),(g*92,-160,230)):p+=bolt(8).xf(aim((0,0,-1)),V3(c)-[0,0,12])
    B.an('frame',p)
@teil('fussrasten','jt_fus_sozius','jet',farbe=['#b01216',.75,.28])
def _(B):
    for s in'lr':
        g=-1 if s=='l' else 1;p=raste(B,s,L=68.);o=B.ort('fussrasten__stock__'+s);p.add(ext(ccw(fillet([(-22,-16),(18,-16),(22,10),(10,24),(-16,24)],6,20,True)),-5,2,1.2,k=2).xf(YZ,o-[g*4,0,0]),'schwarz');B.an('frame',p,'__'+s)
@teil('fussrasten','jt_fus_carbon','jet',mit=['fussrasten__stock__l','fussrasten__stock__r'])
def _(B):
    """Carbonauflage auf den Trittflaechen mit Gumminoppen"""
    p=P();L=[]
    for d in B.M['frame'].surf:
        if d['mat'] not in('lack2','plastik','schwarz'):continue
        T=d['T'];C=d['V'][T].mean(1);n=d['N'][T].mean(1);k=(n[:,2]>.72)&(C[:,2]<352)&(C[:,2]>255)&(C[:,1]>-190)&(C[:,1]<235)&(abs(C[:,0])>95)
        if k.any():p.add(Geo(d['V']+d['N']*1.4,T[k],None,d['N'][T[k]]),'carbon');L.append(d['V'][T[k]])
    if L:
        D=np.concatenate(L)
        for g in(1,-1):
            for i in range(9):
                for j in range(3):
                    t=strahl(D,(g*(128+j*22),-140+i*40+(20 if j%2 else 0),500),(0,0,-1))
                    if t is not None:p.add(rev([(9,0),(9,2.4),(7.6,4.2),(0,4.8)],14).xf(t=t+[0,0,1]),'gummi')
    B.an('frame',p)
@teil('staender','jt_sta_seite','jet',mit=['kickstand'])
def _(B):
    """Seitenstaender, eingeklappt: Bock mit Gelenkschraube, Rohr, Feder, Fuss"""
    p=P((ext(ccw(fillet([(-34,-14),(30,-14),(34,12),(16,26),(-28,26)],8,20,True)),-5,5,1.4,k=2).xf(YZ,(-118,70,236)),'schwarz',None),(tube(fillet([(-130,64,232),(-150,20,222),(-172,-120,226),(-176,-176,234)],40,14),9.5,20),'schwarz',None));p+=bolt(10).xf(aim((-1,0,0)),(-124,66,234))
    p.add(ext(rrect(58,40,12),-3,3,1.2,k=2).xf(rotm((0,1,0),78),(-180,-186,238)),'stahl');p.add(spring((-138,46,246),(-160,-70,240),6.,1.2,14,10,6),'stahl');B.an('frame',p)
