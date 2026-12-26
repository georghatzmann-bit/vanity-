#!/usr/bin/env python3
"""Zubehoer Jetforce, Teil 2: Raeder, Bremsen, Federbeine"""
from teile_zub_rad import *
JF,JR=V3([0,657,247.]),V3([0,-657,253.]);XV,XH=-62.,-47.
ALLE=['jet','ninja','beta','eride','s51','s50','s51e','s51s','schwalbe','star','habicht','sr50']
# ---------------------------------------------------------------- Serienraeder pulverbeschichtet
for i,f in dict(schwarz=['#0c0c0d',0.,.30],gold=['#c9973a',.85,.30],rot=['#a3100f',.1,.26],blau=['#123c9e',.1,.26],gruen=['#2f9e1c',.1,.26],orange=['#e0560a',0.,.28],neon=['#d8f000',0.,.35]).items():ohne_netz('felgen','jt_fel_'+i,['jet'],wie='stock',felge=f)
HV=lambda r:np.interp(r,[0,60,75,112,150,170],[38.,38.,37.,36.5,39.,40.2]);HH=lambda r:np.interp(r,[0,60,75,112,150,170],[30.,30.,33.,35.,38.5,40.2])
def rad_bauen(B,n,bett,stern,vent=60):
    for seite_,o,f,H,name in(('v',JF,45.,HV,'wheel_f'),('h',JR,47.,HH,'wheel_r')):
        p=P((felgenbett(f),bett,None));stern(p,H,seite_);p+=ventil(vent if seite_=='v' else 200,152);B.an(name,ans_rad(p,o),'__'+seite_)
@teil('felgen','jt_fel_stern','jet')
def _(B):
    """Schmiederad: fuenf schlanke Doppelspeichen, Flanken schwarz, Stirnflaechen und Horn glanzgedreht"""
    def paar(i):
        return [(0,-20),(46,-20),(150,-31),(172,-36),(172,-19),(150,-17.5),(70,-6),(62,0),(70,6),(150,17.5),(172,19),(172,36),(150,31),(46,20),(0,20)]
    def st(p,H,s):
        A,F=speichen(5,46,150,0,0,paar,rk=5.,nabe=50.,ring=157.);d,f=guss(A,F,lambda r:H(r)-1.5*np.clip((r-58)/20,0,1),2.2,getrennt=True);p.add(d,'gefraest',dict(b=None,abrieb=.05));p.add(f,'schwarz')
        for g in(1,-1):
            f_=45. if s=='v' else 47.;p.add(rev([(167.9,f_+5.6),(169.8,f_+7.05),(176.8,f_+7.75),(179.2,f_+7.2)],90).xf(M_s(g)),'gefraest')
    rad_bauen(B,5,'schwarz',st)
@teil('felgen','jt_fel_carbon','jet')
def _(B):
    """voellig uebertrieben: Carbonrad mit sechs geschwungenen Speichen, gefraeste Nabe mit Titanschrauben"""
    def fl(i):
        a=np.linspace(0,1,9);r=46+a*126;m=22*a*a;b=9.5+3.2*np.cos(a*math.pi*1.1)**2+8*np.clip(a-.8,0,1);return [(0,-12)]+[(x,y-c) for x,y,c in zip(r,m,b)]+[(x,y+c) for x,y,c in list(zip(r,m,b))[::-1]]+[(0,12)]
    def st(p,H,s):
        A,F=speichen(6,46,150,0,0,fl,rk=8.,nabe=53.,ring=157.);p.add(guss(A,F,lambda r:H(r)-4.*np.exp(-((r-108)/34)**2),3.4,(15.,15.)),'carbon',None)
        h=float(H(40.));k=[circle(3.1,10,pol(46,60*i+30)) for i in range(0)]
        for g in(1,-1):
            p.add(rev([(30.5,h-6),(30.5,h+2.2),(31.5,h+3),(52,h+3),(53.5,h+1.6),(53.5,h-1)],60).xf(M_s(g)),'gefraest')
            for i in range(12):p+=bolt(6,typ='inbus',washer=False).re(schraube='titan').xf(M_s(g),V3([*pol(45.5,30*i+15),g*(h+3)]))
        p.add(rev([(50,-h+4),(50,h-4)],40),'alu')
    rad_bauen(B,6,'carbon',st)
# ---------------------------------------------------------------- Bremsen
@teil('bremsen','jt_bre_wave','jet',mit=['bremsen__stock__v','bremsen__stock__h'])
def _(B):
    """Wellenscheibe 226 mm: blanker Edelstahl, Rand in Wellen, viele Langloecher, schwarzer Innenring mit fuenf Schrauben; hinten passend 190 mm"""
    p=scheibe(113.,32.,12,6.5,[(104,24,2.8,7.5)],4.,schn=[(88,97,24,6.,9.,0.)],ring=None,m='edelstahl');q=P()
    H=[circle(32,48)]+[ccw(V3(LineString([pol(88,15*i),pol(97,15*i+9)]).buffer(3.,quad_segs=4).exterior.coords)[:-1]) for i in range(24)]+[circle(2.8,9,pol(105,15*i+12)) for i in range(24)]
    n=12*9;a=np.linspace(0,2*np.pi,n,endpoint=False);r=113-6.5*(.5+.5*np.cos(12*a+math.pi))**1.8;q.add(ext(np.stack([r*np.cos(a),r*np.sin(a)],1),-2,2,.5,H+[fillet([pol(56,72*i+a_) if k else pol(77,72*i+a_) for k,a_ in((1,20),(1,52),(0,50),(0,22))],[5,5,8,8],30,True) for i in range(5)],k=1),'edelstahl',dict(b=None,abrieb=.25))
    ansatz(q,0,2,5,47);B.an('wheel_f',ans_rad(q,JF+[XV,0,0]),'__rv')
    n=10*9;a=np.linspace(0,2*np.pi,n,endpoint=False);r=95-5.5*(.5+.5*np.cos(10*a+math.pi))**1.8;H=[circle(27,36)]+[ccw(V3(LineString([pol(72,18*i),pol(81,18*i+9)]).buffer(2.6,quad_segs=4).exterior.coords)[:-1]) for i in range(20)]+[circle(8.5,14,pol(48,60*i)) for i in range(6)]
    q=P((ext(np.stack([r*np.cos(a),r*np.sin(a)],1),-2,2,.5,H,k=1),'edelstahl',dict(b=None,abrieb=.25)));B.an('wheel_r',ans_rad(q,JR+[XH,0,0]),'__rh')
def satz(B,Rv,Rh,kv,m,mv,wort_,scheiben,sattel_h=True,win=186.):
    scheiben(B);B.an('fork_lower',ans_rad(zange(Rv,win,m,kv,-1,None,wort_=None),JF+[XV,0,0]),'__v')
    B.an('swingarm',ans_rad(zange(Rh,152,m,1,-1,58.,innen=16.,spalt=9.,radial=False,wort_=None),JR+[XH,0,0]),'__h')
@teil('bremsen','jt_bre_sport','jet',farbe=['#c79a3c',.85,.30],farben=dict(jt_bre_sport_rot=['#a80f12',.55,.30],jt_bre_sport_schwarz=['#121214',.4,.38]))
def _(B):
    """Sportanlage: schwimmende Wellenscheibe 240 mm mit schwarzem Stern, radialer Vierkolbensattel, hinten Wellenscheibe und kleiner Sattel"""
    def s(B):
        q=scheibe(120.,0,12,6.,[(112,24,2.9,0.),(103.5,24,2.9,7.5)],4.4,ring=90.,m='edelstahl',stern=(6,34,13,6.),nr=91.);ansatz(q,0,3,5,47);B.an('wheel_f',ans_rad(q,JF+[XV,0,0]),'__rv')
        q=scheibe(95.,27,10,5.,[(86,20,2.6,0.),(78,20,2.6,9.)],4.,m='edelstahl',schn=[(46,56,6,17,0,0)]);B.an('wheel_r',ans_rad(q,JR+[XH,0,0]),'__rh')
    satz(B,103.,81.,2,'rot','rot','4 KOLBEN',s)
@teil('bremsen','jt_bre_renn','jet',farbe=['#b8bcc2',1.,.22],farben=dict(jt_bre_renn_rot=['#b5080c',.8,.24]))
def _(B):
    """voellig uebertrieben: 270er Rennscheibe mit gefraestem Stern und Titannieten, Sechskolben-Monoblock"""
    def s(B):
        q=scheibe(134.,0,16,5.,[(127,32,2.6,0.),(119,32,2.6,5.6),(111,32,2.6,0.)],5.2,ring=99.,m='edelstahl',stern=(8,34,12,7.),nr=100.,mast='gefraest');ansatz(q,0,3.5,5,47,'titan');B.an('wheel_f',ans_rad(q,JF+[XV,0,0]),'__rv')
        q=scheibe(104.,0,14,4.5,[(97,28,2.5,0.),(89,28,2.5,6.4)],4.4,ring=76.,m='edelstahl',stern=(7,28,11,6.),nr=77.,mast='gefraest');B.an('wheel_r',ans_rad(q,JR+[XH,0,0]),'__rh')
    satz(B,116.,90.,3,'rot','rot','6 KOLBEN',s,win=187.)
# ---------------------------------------------------------------- Federbeine
@teil('daempfer','jt_dae_sport','jet',farbe=['#e0600a',.35,.35],farben=dict(jt_dae_sport_rot=['#b01216',.35,.35],jt_dae_sport_blau=['#1445b8',.35,.35]))
def _(B):
    """Sport-Federbein: mattschwarzer Koerper, orange Federteller und Einstellring, schwarze Feder"""
    federbein(B,'frame','swingarm',None,None,None,dict(unten=36.,rk=14.5,kopf=60.,gew=70.),'schwarz','rot','schwarz',augen=(12.5,20.),n=5.5,draht=7.,Rf=20.5)
@teil('daempfer','jt_dae_gas','jet',farbe=['#c79a3c',.85,.28],farben=dict(jt_dae_gas_rot=['#b01216',.8,.28]))
def _(B):
    """voellig uebertrieben: Gasdruck-Federbein mit Ausgleichsbehaelter, goldener Koerper, weisse Feder"""
    federbein(B,'frame','swingarm',None,None,None,dict(unten=36.,rk=15.5,kopf=64.,gew=70.),'gefraest','rot','dekorw',behaelter=(78.,(0,44.,14.),15.5),augen=(12.5,20.),n=6.5,draht=6.4,Rf=21.)
