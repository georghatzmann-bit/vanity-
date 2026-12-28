#!/usr/bin/env python3
"""Zubehoer Ninja: Raeder, Bremsen, Gabel, Auspuff, Verkleidung, Heck, Tank, Schutz. Gebaut am fertigen ninja.glb"""
from teile_zub_jn import *
NF,NR=V3([0,665,285.]),V3([0,-665,300.])
def ueberall(m,ohne=()):return lambda q:{d:m for d in q}
def stoffe(B,n):return {d['mat'] for d in B.M[n].surf}
# ---------------------------------------------------------------- Raeder 17 Zoll
HNV=lambda r:np.interp(r,[0,50,110,165,190,209],[21,20.5,17,15.5,22,34.]);HNH=lambda r:np.interp(r,[0,50,110,165,190,209],[24,23.,19,17.5,29,43.])
def rad17(B,bett,stern):
    for s,o,f,H,name in(('v',NF,35.6,HNV,'wheel_f'),('h',NR,44.6,HNH,'wheel_r')):p=P((felgenbett(f,220.),bett,None));stern(p,H,s,f);p+=ventil(60 if s=='v' else 200,191);B.an(name,ans_rad(p,o),'__'+s)
@teil('felgen','ni_fel_alu','ninja',farbe=['#8d9196',.9,.3],farben=dict(ni_fel_alu_gold=['#c08a2a',.85,.3]),aus=['felgenstreifen'])
def _(B):
    """leichte Gussraeder: fuenf Y-Speichen, Horn glanzgedreht"""
    def y(i):return [(0,-15),(70,-13),(110,-20),(190,-46),(214,-52),(214,-34),(190,-29),(128,-5),(122,0),(128,5),(190,29),(214,34),(214,52),(190,46),(110,20),(70,13),(0,15)]
    def st(p,H,s,f):
        A,F=speichen(5,46,189,0,0,y,rk=6.,nabe=48.,ring=196.,innen=18.);d,fl=guss(A,F,H,2.2,getrennt=True);p.add(d,'rot',None);p.add(fl,'rot',None)
        for g in(1,-1):p.add(rev([(207.,f+5.6),(208.9,f+7.05),(215.9,f+7.75),(218.3,f+7.2)],100).xf(M_s(g)),'gefraest')
    rad17(B,'rot',st)
@teil('felgen','ni_fel_schmiede','ninja',farbe=['#c79a3c',.85,.27],farben=dict(ni_fel_schmiede_schwarz=['#101011',.3,.3]),aus=['felgenstreifen'])
def _(B):
    """Schmiederad: zehn duenne Speichen, gefraeste Taschen, Nabe mit Titanschrauben"""
    def d(i):return [(0,-9),(52,-8.5),(120,-6.5),(186,-9),(214,-19),(214,19),(186,9),(120,6.5),(52,8.5),(0,9)]
    def st(p,H,s,f):
        A,F=speichen(10,46,189,0,0,d,rk=7.,nabe=50.,ring=196.,innen=18.);p.add(guss(A,F,lambda r:H(r)-2.5*np.exp(-((r-120)/45)**2),1.8),'rot',None);h=float(H(30.))
        for g in(1,-1):
            p.add(rev([(19,h-4),(19,h+1.2),(20,h+2),(40,h+2),(41,h+1),(41,h-1)],60).xf(M_s(g)),'gefraest')
            for i in range(10):p+=bolt(5,typ='inbus',washer=False).re(schraube='titan').xf(M_s(g),V3([*pol(34,36*i+18),g*(h+2)]))
            p.add(rev([(207.,f+5.6),(208.9,f+7.05),(215.9,f+7.75),(218.3,f+7.2)],100).xf(M_s(g)),'gefraest')
    rad17(B,'rot',st)
@teil('felgen','ni_fel_carbon','ninja',aus=['felgenstreifen'])
def _(B):
    """voellig uebertrieben: Carbonrad mit fuenf breiten, geschwungenen Speichen, gefraeste Nabe"""
    def fl(i):
        a=np.linspace(0,1,9);r=46+a*168;m=26*a*a;b=11+4*np.cos(a*math.pi*1.1)**2+14*np.clip(a-.8,0,1);return [(0,-14)]+[(x,y-c) for x,y,c in zip(r,m,b)]+[(x,y+c) for x,y,c in list(zip(r,m,b))[::-1]]+[(0,14)]
    def st(p,H,s,f):
        A,F=speichen(5,46,189,0,0,fl,rk=10.,nabe=52.,ring=196.,innen=18.);p.add(guss(A,F,lambda r:H(r)-3.*np.exp(-((r-130)/40)**2),4.),'carbon',None);h=float(H(30.))
        for g in(1,-1):
            p.add(rev([(18.5,h-6),(18.5,h+1.6),(19.5,h+2.4),(50,h+2.4),(52,h+1),(52,h-1)],60).xf(M_s(g)),'gefraest')
            for i in range(10):p+=bolt(6,typ='inbus',washer=False).re(schraube='titan').xf(M_s(g),V3([*pol(43,36*i+18),g*(h+2.4)]))
    rad17(B,'carbon',st)
for id_,f in dict(ni_fel_streifen=['#3fbf1c',0.,.4],ni_fel_reflex=['#f2f2ee',0.,.18]).items():
    @teil('felgen',id_,'ninja',farbe=f,aus=['felgenstreifen'],mit=['felgen__stock__v','felgen__stock__h'])
    def _(B,reflex='reflex' in id_):
        """Aufkleber am Felgenhorn, beide Seiten: durchgehend oder in Stuecken"""
        for s,o,f,name in(('v',NF,43.4,'wheel_f'),('h',NR,52.4,'wheel_r')):
            p=P()
            for g in(1,-1):
                for i in range(12 if reflex else 5):
                    n=12 if reflex else 5;a0,a1=360/n*i+(4 if reflex else 1.5),360/n*(i+1)-(4 if reflex else 1.5);a=np.linspace(rad(a0),rad(a1),12 if reflex else 28);o_=[(212.4*math.cos(t),212.4*math.sin(t)) for t in a]+[(206.6*math.cos(t),206.6*math.sin(t)) for t in a[::-1]];G=ext(ccw(V3(o_)),f-.6,f+.25,.1,k=1);p.add(G.xf(M_s(g)),'rot')
            B.an(name,ans_rad(p,o),'__'+s)
# ---------------------------------------------------------------- Bremsen (Serie: eine Scheibe rechts)
SX=57.
def hinten_scheibe(B,R=110.,m='edelstahl'):
    q=scheibe(R,34.,11,5.,[(R-9,22,2.6,0.),(R-17,22,2.6,8.2)],4.4,m=m,schn=[(56,66,5,22,0,0)]);ansatz(q,0,2.6,5,44);B.an('wheel_r',ans_rad(q,NR+[76.,0,0]),'__rh')
@teil('bremsen','ni_bre_wave','ninja',farbe=['#101011',.4,.35],mit=['bremsen__stock__v','bremsen__stock__h'])
def _(B):
    q=scheibe(145.,0,12,6.5,[(136,24,2.9,0.),(127,24,2.9,7.5)],4.6,ring=106.,m='edelstahl',stern=(5,33,14,6.),nr=107.,schn=[(112,119,24,5.,5.,2.)]);ansatz(q,0,3,5,46);B.an('wheel_f',ans_rad(q,NF+[SX,0,0]),'__rv');hinten_scheibe(B)
def geflecht():
    """Stahlgeflecht genau auf dem beweglichen Ende der Serienleitung (die bleibt immer am Tauchrohr)"""
    return P((tube(spline([(92,528,492),(90,522,456),(86,520,420),(80,528,392),(70,540,372)],22),4.7,12),'edelstahl',None))
@teil('bremsen','ni_bre_radial','ninja',farbe=['#b08a3a',.8,.32],farben=dict(ni_bre_radial_rot=['#a80f12',.55,.30]),mit=['bremsen__stock__rv','bremsen__stock__rh','bremsen__stock__h'])
def _(B):
    B.an('fork_lower',ans_rad(zange(117.,152.,'rot',2,1,None),NF+[SX,0,0]),'__v')
    B.an('fork_lower',geflecht(),'__l')
@teil('bremsen','ni_bre_doppel','ninja',farbe=['#b08a3a',.8,.32],farben=dict(ni_bre_doppel_rot=['#a80f12',.55,.30]),mit=['bremsen__stock__h'])
def _(B):
    """zwei schwimmende 300er Scheiben mit gefraestem Stern, zwei radiale Vierkolbensaettel, Stahlflexleitungen"""
    q=P();z=P()
    for g in(1,-1):
        s=scheibe(150.,0,0,0.,[(142,30,2.6,0.),(133.5,30,2.6,4.),(125,30,2.6,8.)],5.,ring=110.,m='edelstahl',stern=(8,33,12,6.4),nr=111.,mast='gefraest');ansatz(s,0,3.2,5,46,'titan');q+=ans_rad(s,NF+[g*SX,0,0]);z+=ans_rad(zange(121.,152.,'rot',2,g,None),NF+[g*SX,0,0])
    q.add(rev([(20,-4),(50,-4),(51,-3),(51,3),(50,4),(20,4)],48).xf(AX,(-SX+6.4,665,285)),'gefraest');z+=geflecht()
    v=spline([(92,528,492),(86,507,528),(58,494,546),(30,494,560),(0,494,564),(-30,494,560),(-58,494,546),(-86,507,528),(-91,520,470),(-87,521,424),(-80,528,392),(-70,540,372)],60)      # Querleitung ueber das Schutzblech zum linken Sattel
    z.add(tube(v,3.6,12),'edelstahl');z.add(rev([(9,-4),(9,4)],14).xf(AX,(-76,540,370)),'edelstahl');z+=bolt(10).xf(aim((-1,0,0)),(-80,540,370))
    B.an('wheel_f',q,'__rv');B.an('fork_lower',z,'__v');hinten_scheibe(B)
# ---------------------------------------------------------------- Gabel
def gd(z):return 471.2+(705.5-z)*.40555/.91407
@teil('gabel','ni_gab_usd','ninja',farbe=['#c08a24',.9,.26],farben=dict(ni_gab_usd_schwarz=['#111112',.5,.3],ni_gab_usd_rot=['#a01013',.7,.28]))
def _(B):
    """Upside-Down: dicke goldene Rohre oben, Chromrohre unten, gefraeste Fuesse mit Radialaufnahme"""
    p,q,M,d=gabel_usd(B,(-88,88),(gd(285),285),(gd(872),872),(gd(530),530),R=25.5,r=18.8)
    for g in(1,-1):
        a=V3([g*88,gd(285),285]);q.add(rev(fillet([(0,-30),(17,-30),(22,-24),(24,-8),(24,30),(21.4,48),(21.4,58),(18.6,61)],[0,3,5,6,8,3,1,1],14),40).xf(M,a),'schwarz');q.add(tube([(g*66,665,285),(g*112,665,285)],19,36),'schwarz');q.add(tube([(g*111,665,285),(g*114,665,285)],13,30),'gefraest')
        o=fillet([(652,262),(664,268),(650,352),(612,392),(584,386),(566,352),(576,330),(604,318)],[8,8,10,10,8,8,8,12],20,True);q.add(ext(ccw(o),-6,6,1.6,[circle(9,20,(620,350))],k=2).xf(YZ,(g*82,0,0)),'schwarz')
        for i in(-1,1):q+=bolt(6,typ='inbus').xf(aim((0,-1,0)),(g*(88+i*9),gd(262)-19,262))
    B.an('fork_lower',q,'__u')
@teil('gabel','ni_gab_patrone','ninja',farbe=['#1445b8',.75,.28],mit=['gabel__stock__o','gabel__stock__u'])
def _(B):
    """Einstellpatronen: farbige Kappen oben auf den Rohren mit Einstellschraube und Strichen"""
    M=aim((0,-.40555,.91407),(1,0,0));p=P()
    for g in(1,-1):
        a=V3([g*88,gd(874),874]);p.add(rev([(0,-6),(17,-6),(17,0),(20.4,1),(20.4,8),(19,9.4),(12,9.4),(12,8.4),(0,8.4)],6).xf(M,a),'rot');p.add(rev([(0,8),(9.4,8),(9.8,9),(9.8,17),(9,18),(3,18),(3,16),(0,16)],24).xf(M,a),'gefraest')
        for i in range(8):p.add(ext(rrect(1.6,8,.6),0,1.,.2,k=1).xf(np.stack([(-math.sin(i*.785),math.cos(i*.785),0),(0,0,1),(math.cos(i*.785),math.sin(i*.785),0)],1),(0,0,13)).xf(aim((0,0,1)),(math.cos(i*.785)*9.6,math.sin(i*.785)*9.6,0)).xf(M,a),'schwarz')
    B.an('steer',p)
@teil('daempfer','ni_dae_sport','ninja',farbe=['#b01216',.55,.3])
def _(B):federbein(B,'frame','swingarm',None,None,None,dict(unten=36.,rk=16.,kopf=62.,gew=76.),'schwarz','rot','rot',augen=(12.,12.4),n=6.,draht=8.6,Rf=26.)
@teil('daempfer','ni_dae_renn','ninja',farbe=['#c79a3c',.85,.28])
def _(B):federbein(B,'frame','swingarm',None,None,None,dict(unten=36.,rk=17.,kopf=66.,gew=76.),'gefraest','rot','dekorw',behaelter=(84.,(-10.,50.,-6.),17.5),augen=(12.,12.4),n=6.5,draht=8.4,Rf=26.)
# ---------------------------------------------------------------- Auspuff
@teil('kruemmer','ni_krm_renn','ninja')
def _(B):
    """Titankruemmer: der Verlauf der Serie, dicker, mit Anlassfarben"""
    B.an('frame',kopie(B,'kruemmer__stock',{'grauguss':'titan','stahl':'titan','kasten':'titan'},dick=2.2))
@teil('auspuff','ni_aus_titan','ninja')
def _(B):
    """Titan-Rennanlage: blaues Zwischenrohr, kurzer konischer Topf mit Carbonkappe, offener Auslass"""
    a,e=V3([190,-470,372.]),V3([222,-742,566.]);p=P();q=[V3([141,-276,259.]),V3([143,-330,262]),V3([158,-400,300]),a+unit(a-e)*18,a];Q=fillet(q,40,14);w=V3([0.]*len(Q))
    def farbe(V):
        u=np.clip((V[:,1]+276)/-200,0,1);return np.clip(.95-u*.6+.25*np.sin(u*9)**2,.1,1)
    p.add(tube(Q,[23.5]*len(Q),40),'titan',dict(b=farbe,oel=0.))
    for k in(6,len(Q)//2,len(Q)-6):p.add(ring(24.4,1.2,40).xf(aim(Q[k+1]-Q[k]),Q[k]) if False else tube([Q[k]-unit(Q[k+1]-Q[k])*1.4,Q[k]+unit(Q[k+1]-Q[k])*1.4],24.6,40),'titan',.8)
    M,d,L=achse(a,e);t=np.linspace(0,2*math.pi,73)[:-1];kx=lambda k,z:np.stack([k*(52+5*np.cos(3*t))*np.cos(t),k*(46+4*np.cos(3*t))*np.sin(t),np.full(72,z)],1);kz=lambda q:mantel(kx,q,M,a);f=lambda z:.62+.40*sstep(0,70,z) if False else .60+.40*float(np.clip(z/80,0,1)**.7)
    p.add(kz([(.02,-2),(.46,-2),(.56,6)]+[(f(z),z) for z in(10,24,40,60,80)]+[(1,z) for z in np.linspace(100,L-74,6)]+[(1,L-58)]),'titan',dict(b=lambda V:np.clip(.45-((V-a)@d)/90,.04,.6),oel=0.))
    p.add(kz([(.99,L-60),(1.03,L-59),(1.035,L-40),(1.02,L-16),(.93,L-4),(.80,L),(.56,L),(.56,L-3),(.40,L-3)]),'carbon')
    nietring(p,a,M,57.5,88,20,'titan',2.4);nietring(p,a,M,57.5,L-66,20,'titan',2.4);o=auslass(p,a,d,L,M,24,12,'titan',90);wort(p,a,d,58.,150,'TITAN',24,'dekorw',oben=.30)
    c=a+d*128;h=V3([146,-560,560.]);p.add(tube([c+M@V3([0,0,-9]),c+M@V3([0,0,9])],58.5,48),'carbon');p.add(band([c+V3([-56,0,8]),c+V3([-66,0,30]),h],20,5,d,10),'carbon');p+=bolt(8,typ='inbus').xf(aim((1,0,0)),h+[4,0,-4])
    B.an('frame',p);B.mk('fx_exhaust','frame',o,d)
# ---------------------------------------------------------------- Verkleidung
VK=['verkleidung__stock__r','verkleidung__stock__l','verkleidung__stock__bug']
def nase(B,m,dick=.7):
    """Bug des Mopeds (steckt im Rahmenknoten) mit einer duennen Haut in anderem Stoff"""
    return kopie(B,'frame',{'lack':m,'lack2':m},[((0,1,0),372.),((0,0,1),690.)],nur=('lack','lack2'),dick=dick)
@teil('verkleidung','ni_vkl_carbon','ninja')
def _(B):
    for n in VK:B.an('frame',kopie(B,n,{'lack':'carbon','lack2':'carbon'}),'__'+n.split('__')[2])
    B.an('frame',nase(B,'carbon'),'__nase')
@teil('verkleidung','ni_vkl_gfk','ninja',farbe=['#e9e7e0',0.,.42],aus=['scheinwerfer__stock'])
def _(B):
    """Rennverkleidung: weisses GFK, Lampen und Schlitze zu, Schnellverschluesse am Rand"""
    for n in VK:B.an('frame',kopie(B,n,{'lack':'rot','lack2':'rot'}),'__'+n.split('__')[2])
    p=nase(B,'rot');p+=kopie(B,'scheinwerfer__stock',{'glas':'schwarz'},nur=('glas',),dick=1.2);D=dreiecke(B,VK)
    for g in(1,-1):
        for y,z in((560,742),(420,720),(250,560),(330,420),(150,440)):
            t=strahl(D,(g*400,y,z),(-g,0,0))
            if t is not None:p.add(rev([(0,0),(8,0),(8.6,.6),(8,2.2),(2.2,2.6),(2.2,1.6),(0,1.6)],20).xf(aim((g,0,0)),t),'gefraest')
    B.an('frame',p,'__nase')
@teil('verkleidung','ni_vkl_fluegel','ninja',mit=VK)
def _(B):
    """zwei Seitenfluegel uebereinander mit Endscheibe, aus Carbon"""
    D=dreiecke(B,['frame']+VK);p=P()
    for g in(1,-1):
        for y,z,b,t in((600,812,92,84),(566,742,84,74)):
            w=strahl(D,(g*400,y,z),(-g,0,0));w=w if w is not None else V3([g*150,y,z]);f=fluegel(b*2,t,15,-6);V=f.V;N=len(V);k=V[:,0]>=-.5
            T=f.T[k[f.T].all(1)];p.add(Geo(f.V,T).xf(S=(g,1,1)).xf(rotm((0,1,0),g*14)@rotm((1,0,0),-6),(w[0]-g*8,y,z)),'carbon')
        o=fillet([(-52,-18),(42,-10),(46,14),(20,92),(-46,96),(-58,60)],[10,8,8,16,14,14],20,True);p.add(ext(ccw(o),-1.8,1.8,.7,k=1).xf(YZ,(g*236,584,712)).xf(rotm((0,0,1),0)),'carbon')
    B.an('frame',p)
@teil('kotfluegel','ni_kot_carbon','ninja')
def _(B):B.an('fork_lower',kopie(B,'kotfluegel__stock__v',{'lack2':'carbon','lack':'carbon'}),'__v')
@teil('kotfluegel','ni_kot_kurz','ninja')
def _(B):
    """vorn und hinten gekuerzt, Kanten bleiben an den Haltern"""
    B.an('fork_lower',kopie(B,'kotfluegel__stock__v',None,[((0,-.85,.53),-.85*760+.53*560),((0,.55,.83),.55*470+.83*430)]),'__v')
# ---------------------------------------------------------------- Sitz, Heck, Licht
def hoecker(B,stoff,pad=None):
    p=kopie(B,'sitzbank__hoecker',stoff)
    if pad:p+=kopie(B,'frame',{'sitz':pad},nur=('sitz',),dick=5.)
    B.an('frame',p)
@teil('sitzbank','ni_sit_hoecker2','ninja')
def _(B):hoecker(B,{'lack':'carbon'})
@teil('sitzbank','ni_sit_race','ninja')
def _(B):hoecker(B,{'sitz':'gummi'},'gummi')
@teil('ruecklicht','ni_rue_dunkel','ninja')
def _(B):
    """Rauchglas ueber dem ganzen Licht, die Blinker sitzen aussen im selben Glas"""
    p=kopie(B,'ruecklicht__stock',teilen=lambda C,m:np.where((np.abs(C[:,0])>40)&(C[:,2]>915),'blinker',m));p+=kopie(B,'ruecklicht__stock',{'licht_hinten':'scheibe'},dick=.35);B.an('frame',p)
@teil('scheinwerfer','ni_lic_hell','ninja')
def _(B):
    p=kopie(B,'scheinwerfer__stock');D=dreiecke(B,'scheinwerfer__stock')
    for g in(1,-1):
        for i in range(4):
            t=strahl(D,(g*(38+i*13),1000,800+i*9),(0,-1,0))
            if t is not None:p.add(rev([(0,1.6),(3.6,1.2),(5.4,.4),(5.4,-3)][::-1],18).xf(aim((0,1,0)),t+[0,.6,0]),'licht_vorn')
    B.an('frame',p)
# ---------------------------------------------------------------- Tank
def tank(B):
    D=dreiecke(B,'frame',('lack','lack2','grauguss','gefraest','chrom','dekor2','schwarz'));return lambda x,y:(lambda t:0. if t is None else float(t[2]))(strahl(D,(x,y,1300),(0,0,-1)))
@teil('tankdeckel','ni_tnk_pad','ninja',mit=['tankpad__stock'])
def _(B):B.an('frame',kopie(B,'tankpad__stock',{'gummi':'carbon'},nur=('gummi',),dick=1.4))
def deckel_lage(B):
    z=tank(B);a,b,c,d=z(0,100-40),z(0,140),z(-40,100),z(40,100);n=unit(V3([-(d-c)/80,-(b-a)/80,1.]));return V3([0,100.,(a+b)/2.]),n,z
@teil('tankdeckel','ni_tnk_ring','ninja',farbe=['#3fbf1c',.0,.25])
def _(B):
    o,n,z=deckel_lage(B);t=np.linspace(0,2*math.pi,73)[:-1];Q=[]
    for r,h in((57,.1),(57.4,1.5),(61,2.),(67,2.),(70.6,1.5),(71,.1)):Q.append(np.stack([r*np.cos(t),100+r*np.sin(t),V3([z(r*math.cos(w),100+r*math.sin(w)) for w in t])+h],1))
    g=grid(np.stack(Q),False,True);k=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,2].sum();B.an('frame',P((g if k>0 else g.flip(),'rot',None)))
@teil('tankdeckel','ni_tnk_cnc','ninja',farbe=['#b01216',.8,.26])
def _(B):
    """gefraester Rennverschluss: Ring mit sieben Schrauben, farbiger Klappgriff"""
    o,n,z=deckel_lage(B);M=aim(n,(0,1,0));h=max(((V3([x,y,z(x,y)])-o)@n) for x in(-40,-20,0,20,40) for y in(60,80,100,120,140))+1.;p=P((rev([(0,h-14),(54,h-14),(55,h-13),(55,h+1),(53.6,h+2.4),(38,h+2.4),(36.6,h+1),(0,h+1)],64).xf(M,o),'gefraest',None),(rev([(0,h),(35,h),(35,h+5),(33.4,h+6.6),(26,h+6.6),(24,h+3.6),(0,h+3.6)],56).xf(M,o),'rot',None))
    for i in range(7):p+=bolt(4,typ='inbus',washer=False).xf(M,o+M@V3([*pol(42.8,360/7*i),h+2.4]))
    p.add(ext(rrect(50,13,5),h+3,h+9,1.6,k=2).xf(M,o),'gefraest');p.add(ext(rrect(14,11,4),h+3,h+11,1.6,k=2).xf(M,o),'schwarz');B.an('frame',p)
@teil('gepaeck','ni_gep_tank','ninja')
def _(B):
    """Tankrucksack 9 Liter mit Magneten: weiche Form ueber dem Tank, Reissverschluss, Griff, Kartenfach"""
    z=tank(B);t=np.linspace(0,2*math.pi,61)[:-1];c=V3([0,66.]);se=lambda k:(np.sign(np.cos(t))*np.abs(np.cos(t))**.62*k,np.sign(np.sin(t))*np.abs(np.sin(t))**.62*k);u,v=se(1.);bx,by=84.,112.
    B0=V3([z(x,y) for x,y in zip(u*bx,c[1]+v*by)]);B0=np.where(B0<800,900,B0);oben=lambda x,y:1040.+.10*(y-60)-.0012*x*x;p=P()
    def lage(k,h):x,y=u*bx*k,c[1]+v*by*k;return np.stack([x,y,B0*(1-h)+oben(x,y)*h],1)
    def haut_(Q,m):
        g=grid(np.stack(Q),False,True);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);p.add(g if (n*(g.V[g.T].mean(1)-V3([0,66,950]))).sum()>0 else g.flip(),m)
    haut_([lage(.96,.0)+[0,0,1],lage(1.02,.06)+[0,0,0],lage(1.06,.2),lage(1.07,.45),lage(1.05,.70),lage(1.0,.87),lage(.92,.96),lage(.78,1.0),lage(.4,1.012),lage(.12,1.012),lage(.01,1.012)],'sitz')
    for h,w,m in((.30,3.,'gummi'),(.62,2.2,'schwarz'),(.66,2.2,'schwarz')):k=1.085 if h>.4 else 1.075;q=lage(k,h);p.add(tube(np.r_[q,q[:1]],w,8),m)
    o=rrect(116,150,14);O=lambda q,h:np.stack([q[:,0],q[:,1]+66,oben(q[:,0],q[:,1]+66)+h],1);g=cap(ccw(o),0,True);p.add(Geo(O(g.V[:,:2],3.6),g.T),'glas');q=O(ccw(o),3.4);p.add(tube(np.r_[q,q[:1]],2.2,8),'gummi')
    p.add(band([(-34,172,1046),(-34,184,1062),(34,184,1062),(34,172,1046)],18,3.4,(0,1,.2),12),'schwarz')
    B.an('frame',p)
# ---------------------------------------------------------------- Lenker, Rasten, Schutz
def stummel(B,m,hoch):
    for s,g in(('l',-1),('r',1)):
        a,d,L=griff_achse(B,s);M=aim((0,-.40555,.91407),(1,0,0));z=B.ort('griffe__stock__'+s)[2];h=858. if hoch else 846.;k=V3([g*88,gd(h),h]);p=P((rev([(20.4,-15),(27.6,-15),(28.6,-14),(28.6,14),(27.6,15),(20.4,15)],44).xf(M,k),m,None))
        w=unit((a-k)-V3([0,0,0]));p.add(tube([k+w*24,k+w*42,a-d*3] if not hoch else [k+w*24,k+w*40+V3([0,0,6]),a-d*3],13.2,26,fil=16),m);p.add(ext(ccw(fillet([(-13,-13),(13,-13),(13,13),(-13,13)],4,20,True)),0,9,1.4,k=2).xf(aim(-w,(0,0,1)),k-w*24),m)
        for i in(-7,7):p+=bolt(6,typ='inbus').xf(aim(np.cross(w,V3([0,-.40555,.91407]))),k-w*30+V3([0,0,i]))
        B.an('steer',p,'__'+s)
@teil('lenker','ni_len_race','ninja',farbe=['#b01216',.75,.28],farben=dict(ni_len_race_blau=['#1445b8',.75,.28]))
def _(B):stummel(B,'rot',False)
@teil('lenker','ni_len_hoch','ninja')
def _(B):stummel(B,'gefraest',True)
@teil('fussrasten','ni_fus_race','ninja',farbe=['#b01216',.75,.28])
def _(B):
    """gefraeste Rastenanlage: Platte mit Lochreihe zum Verstellen, Fersenschutz, gerändelte Raste mit farbigem Kopf"""
    for s,g in(('l',-1),('r',1)):
        o=B.ort('fussrasten__stock__'+s);x=o[0];p=P();u=fillet([(-34,-30),(20,-36),(34,-6),(26,70),(-6,84),(-26,60)],[10,10,12,12,10,14],20,True)
        p.add(ext(ccw(u),-4,4,1.4,[circle(3.4,12,(a,b)) for a in(-12,4) for b in(6,22,38)]+[ccw(fillet([(-14,50),(10,50),(6,66),(-10,68)],4,16,True))],k=2).xf(YZ,(x-g*2,o[1],o[2])),'schwarz')
        p.add(ext(ccw(fillet([(-96,28),(-30,20),(-24,62),(-60,96),(-92,84)],[12,8,10,14,14],18,True)),-1.4,1.4,.6,[circle(5,14,(-62,54)),circle(5,14,(-46,42)),circle(5,14,(-74,68))],k=1).xf(YZ,(x+g*3,o[1],o[2])),'carbon')
        p+=raste(B,s);p+=bolt(8,typ='inbus').xf(aim((g,0,0)),o+[g*2,-8,22+30]);B.an('frame',p,'__'+s)
@teil('tacho','ni_tac_race','ninja',mit=['tacho__stock'])
def _(B):
    """Schaltblitz: Leiste mit acht Lichtern ueber dem Display, gefraester Rahmen"""
    c=B.ort('anb_tacho');n=unit(V3([0,-.77,.64]));u=V3([0,.64,.77]);M=np.stack([(1,0,0),u,n],1);o=c+u*40+n*15;p=P((ext(rrect(142,17,7),-9,6,1.8,k=2).xf(M,o),'schwarz',None))
    for i in range(8):p.add(rev([(0,3.4),(2.6,2.8),(4.6,1.2),(5,0),(5,-1)][::-1],18).xf(M,o+M@V3([(i-3.5)*16.4,0,6])),('licht_vorn' if i<4 else 'blinker' if i<6 else 'licht_hinten'));p.add(rev([(5,0),(6.4,0),(6.4,.9),(5,.9)],20).xf(M,o+M@V3([(i-3.5)*16.4,0,5.8])),'gefraest')
    for g in(1,-1):p.add(band([o+M@V3([g*50,0,-8]),o+M@V3([g*50,-14,-18])],14,3,(1,0,0),4),'schwarz')
    B.an('frame',p)
@teil('buegel','ni_bue_stunt','ninja',farbe=['#111112',.2,.4],farben=dict(ni_bue_stunt_rot=['#b01216',.1,.3],ni_bue_stunt_gruen=['#2f9e1c',.1,.3]))
def _(B):
    """Sturzkaefig: 28er Rohr in einer Schleife je Seite, Strebe, Gleiter aus Kunststoff, Querrohr unter dem Motor"""
    p=P()
    for g in(1,-1):
        q=[(g*104,318,392),(g*196,322,430),(g*238,250,476),(g*242,60,430),(g*232,-46,350),(g*112,-62,284)];p.add(tube(q,13.,22,fil=46),'rot');p.add(tube([(g*239,190,461),(g*226,150,350),(g*110,140,262)],11.,20,fil=40),'rot')
        for y,z in((250,474),(70,433)):p.add(rev([(13.2,-19),(21,-19),(24,-15),(24,15),(21,19),(13.2,19)],30).xf(aim((0,.96,.24)),(g*241,y-(6 if y>200 else 0),z)),'plastik')
        for c in((g*104,318,392),(g*112,-62,284),(g*110,140,262)):p.add(ext(rrect(40,34,8),-3,3,1,k=1).xf(aim((g,0,0),(0,0,1)),c),'schwarz');p+=bolt(10,typ='inbus').xf(aim((g,0,0)),V3(c)+[g*3,-13,8])
    B.an('frame',p)
@teil('kuehlung','ni_kue_gitter','ninja')
def _(B):gitter(B,(0,356,612),(0,66,140),232,162)
@teil('kuehlung','ni_kue_gross','ninja')
def _(B):kuehler(B,(0,384,612),(0,40,140),214,214)
@teil('motordeckel','ni_sch_motor','ninja',farbe=['#c5c8cc',.9,.3])
def _(B):
    """Schalen aus Kunststoff ueber Kupplungs- und Lichtmaschinendeckel, je drei Schrauben"""
    D=dreiecke(B,'frame');p=P()
    for g,y,z,R in((1,-34,372,56),(-1,-34,366,54)):
        x=max([abs(t[0]) for t in[strahl(D,(g*400,y+R*.7*math.cos(a),z+R*.7*math.sin(a)),(-g,0,0)) for a in np.linspace(0,6.28,13)] if t is not None and abs(t[0])<165] or [140]);M=aim((g,0,0),(0,0,1));o=V3([g*(x-9),y,z])
        p.add(rev([(R,0),(R,8),(R-3,13),(R-14,17),(R-16,16.6),(R-18,15),(16,17),(0,17)],54).xf(M,o),'schwarz');p.add(rev([(R-28,15.4),(R-28,18),(R-30,19),(R-33,19),(R-34,16)],54).xf(M,o),'rot')
        for i in range(3):p+=bolt(6,typ='inbus').xf(M,o+M@V3([*pol(R-8,120*i+30),14.6]))
    B.an('frame',p)
@teil('staender','ni_sta_rollen','ninja',farbe=['#b01216',.75,.28],farben=dict(ni_sta_rollen_gruen=['#2f9e1c',.6,.3],ni_sta_rollen_gold=['#c79a3c',.85,.28]),mit=['kickstand'])
def _(B):
    p=P()
    for g in(1,-1):p.add(rev(fillet([(0,0),(17,0),(18,1),(18,5),(10.5,10),(10.5,24),(18,29),(18,33),(16.6,34.4),(5,34.4),(5,30),(0,30)],[0,.6,.6,2,3,3,2,.6,.6,0,0,0],8),36).xf(aim((g,0,0)),(g*133.5,-604,306)),'rot');p+=bolt(8,typ='inbus',washer=False).xf(aim((g,0,0)),(g*163.5,-604,306))
    B.an('swingarm',p)
@teil('faltenbalg','ni_sch_gabel','ninja',farbe=['#1c1c1e',0.,.55],farben=dict(ni_sch_gabel_rot=['#b01216',.0,.5]))
def _(B):
    p=P()
    for g in(1,-1):p.add(rev([(0,0),(14,0),(20,2),(21,5),(21,32),(18,38),(12,40),(12,34),(0,34)],36).xf(aim((g,0,0)),(g*112,665,285)),'rot');p.add(rev([(20.8,8),(21.8,8.4),(21.8,13),(20.8,13.4)],36).xf(aim((g,0,0)),(g*112,665,285)),'gefraest');p+=bolt(8,typ='inbus').xf(aim((g,0,0)),(g*146,665,285))
    B.an('fork_lower',p)
@teil('schwinge','ni_schw_alu','ninja')
def _(B):
    """Aluschwinge: glaenzend statt schwarz, mit verschweisstem Unterzug auf beiden Seiten"""
    p=kopie(B,'swingarm',{'kasten':'gefraest'},nur=('kasten',),dick=.6)
    for g in(1,-1):
        p.add(tube([(g*112,-250,318),(g*114,-330,262),(g*114,-470,252),(g*116,-590,282)],13,22,fil=50),'gefraest')
        for y,z in((-340,266),(-460,258)):p.add(tube([(g*114,y,z),(g*114,y+(14 if y<-400 else -14),z+44)],8,16),'gefraest')
    B.an('swingarm',p)
