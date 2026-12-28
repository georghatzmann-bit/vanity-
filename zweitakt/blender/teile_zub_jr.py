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
# ---------------------------------------------------------------- Sitz (Lenker, rutschfester Bezug und Stuntbuegel: teile_zub_jx.py)
def oben(B):
    V=alle_punkte(B.M['sitzbank__stock'],('sitz',));y=np.arange(-540,60,20.);return V,lambda q:np.interp(q,y,[V[abs(V[:,1]-k)<24][:,2].min() if (abs(V[:,1]-k)<24).any() else np.nan for k in y])
@teil('sitzbank','jt_sit_flach','jet')
def _(B):
    """flache Rennbank: Polster auf gut die Haelfte, seitlich Carbon"""
    def f(V):
        W=V.copy();b=712.+np.clip(-V[:,1]-150,0,400)*.30;h=V[:,2]-b;W[:,2]=np.where(h>0,b+h*.60,V[:,2]);return W
    B.an('frame',kopie(B,'sitzbank__stock',xf=f,teilen=lambda C,m:np.where(abs(C[:,0])>104,'carbon','sitz') if m=='sitz' else np.full(len(C),m,object)))
# ---------------------------------------------------------------- Licht
@teil('ruecklicht','jt_rue_led','jet',farbe=['#08080a',0.,.08,.50])                       # vierte Zahl = Dichte des schwarzen Glases (plexi), Leuchten darunter dunkel (bike_anbau.gd RAUCH)
def _(B):
    p=kopie(B,'ruecklicht__stock',{'glas':None});p+=kopie(B,'ruecklicht__stock',{'glas':'plexi','licht_hinten':'plexi','blinker':'plexi'},nur=('glas','licht_hinten','blinker'),dick=1.2);B.an('frame',p)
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
@teil('tacho','jt_tac_koso','jet',farbe=['#ff5a1e',0.,.3],farben=dict(jt_tac_koso_blau=['#1f7bff',0.,.3],jt_tac_koso_gruen=['#38d430',0.,.3]),mit=['tacho__stock'])
def _(B):
    """farbiger Ring um das grosse Instrument, zwei kleine um die Nebeninstrumente"""
    o=B.ort('tacho__stock');V=alle_punkte(B.M['tacho__stock'],('tacho','zeiger','dekorw','rot'));c,E=pca(alle_punkte(B.M['tacho__stock'],('dekorw',)));n=E[2] if E[2][1]<0 else -E[2];M=aim(n);D=dreiecke(B,'tacho__stock');p=P()
    for x,R in((0,41.),(-66,18.),(66,18.)):
        k=o+V3([x,0,0]);t=strahl(D,k+n*80,-n);k=t if t is not None else k;d=2.2 if R>30 else 1.4;p.add(rev([(R,-1),(R+d,-1),(R+d,1.6),(R+d*.7,2.4),(R+d*.3,2.4),(R,1.6)],60).xf(M,k+n*1.),'rot')
    B.an('steer',p)
# ---------------------------------------------------------------- Kotfluegel, Verkleidung
def huelsen():
    """Distanzhuelsen zwischen Gabelfuss und den hinteren Schrauben des Kotfluegels"""
    p=P()
    for g in(1,-1):p.add(tube([(g*112,583,411),(g*126,583,411)],6.2,16),'schwarz')
    return p
@teil('kotfluegel','jt_kot_carbon','jet')
def _(B):
    B.an('fork_lower',kopie(B,'kotfluegel__stock__v',{'lack2':'carbon'})+huelsen(),'__v');B.an('swingarm',kopie(B,'swingarm',{'schwarz':'carbon'},[((0,-1,0),585.),((0,0,1),430.)],nur=('schwarz',),dick=.8),'__h')
@teil('kotfluegel','jt_kot_kurz','jet')
def _(B):B.an('fork_lower',kopie(B,'kotfluegel__stock__v',None,[((0,-.8,.6),-.8*770+.6*470),((0,.6,.8),.6*470+.8*400)])+huelsen(),'__v')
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
# ---------------------------------------------------------------- Schutz (Ansaugkasten, Filter und Vario-Deckel: teile_zub_jx.py)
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
