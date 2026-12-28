#!/usr/bin/env python3
"""Yamaha R125 (2025, blau): Tank mit Deckelbahn, Fahrer- und Soziussitz, Heckklingen, Heckschale, Rücklicht, Kennzeichenhalter mit Blinkern, Seitendeckel, schwarze Platte dahinter.
Maße aus moped_r125_mass (Fotolage), Zwischenpunkte mit den Fotokameras rechts/schräg nachgemessen. mm, x rechts, y vorn, z oben; rechte Seite gebaut, links gespiegelt.
Große Flächen: moped_r125_hflaeche.Haut (Punkte benannt, Knicke mit kante). Schnittstelle: RAHMEN, MARKEN, knoten(B)."""
from moped_r125_hflaeche import *
from moped_kit import *
import moped_r125_mass as MA
import moped_kit as _kit
def _auf(prof):return prof if prof[0][1]<prof[-1][1] else prof[::-1]                      # Drehprofile muessen von unten nach oben laufen, sonst zeigt die Flaeche nach innen
def lathe(prof,n=48,r=.6,**k):return _kit.lathe(_auf(prof),n,r,**k)
def rev(prof,n=48,**k):return _kit.rev(_auf(prof),n,**k)
LEER=lambda V,N=None:np.full((len(V),2),.96)                                              # Stelle ohne Dekor im Bild
def lp(name,**e):
    """Linie aus dem Maßblatt als benannte Punkte name0, name1 ..."""
    return {f'{name}{i}':tuple(p) for i,p in enumerate(MA.LINIEN[name])}
def schraube(o,n,d=11.,tief=2.2,napf=0.,m='schraube'):
    """Linsenkopf mit Innensechskant; napf = Radius der runden Vertiefung drumherum"""
    p=P();R_=aim(n);p.add(lathe([(0,.6),(d*.22,.6),(d*.25,tief*.95),(d*.36,tief),(d*.5,tief*.45),(d*.5,-3.)],14,.0).xf(R_,o),m)
    if napf:p.add(lathe([(d*.5,-.6),(napf-2.2,-.6),(napf-.6,.9),(napf,.9),(napf+.8,-1.5)],20,.0).xf(R_,o),'plastik')
    return p
# ================================================================ Tank
TP=dict(Ca=(0,-215,812),Cb=(0,-188,846),Cc=(0,-160,883),Cd=(0,-133,904),Cd2=(0,-86,929.5),Ce=(0,-41,954),Cf=(0,2,970),Cg=(0,48,969),Ch=(0,118,960.5),Ci=(0,170,953),Cj=(0,211,945),Ck=(0,236,933),Cl=(0,268,901),Cm=(0,291,855),Cn=(0,308,837),
    Ba=(27,-212,814),Bb=(29,-180,845),Bc=(30,-157,881),Bd=(33,-129,905),Bd2=(48,-84,928.5),Be=(60,-41,950.5),Bf=(76,-2,963),Bg=(82,46,961.5),Bh=(83,118,952.5),Bi=(81,171,943.5),Bj=(76,208,936.5),Bk=(70,227,929),Bl=(57,262,889),Bm=(49,291,850),Bn=(43,303,833),
    E1=(60,-190,806),E2=(78,-164,790),E3=(88,-159,777),E4=(93,-177,758),U0=(99,-198,735),U1=(107,-161,732),Ud=(119,-105,730),Ue=(130,-52,729),Uf=(135,5,728),Ug=(139,55,728),Uh=(145,126,720),N0=(146,137,718),N1=(149,148,736),N2=(150,197,777),N3=(139,229,793),N4=(98,277,806),
    L1=(64,-128,880),L2=(80,-137,848),L3=(97,-144,815),L4=(107,-128,775),L5=(105,-150,750),Md=(68,-108,899),Me2=(79,-66,918),Me=(88,-37,935),
    Kf=(86,-4,960),Kg=(92,46,956),Kh=(95.5,112,947),Ki=(98,166,938.5),Kj=(100,205,930),Se=(112,-23,924),Sf=(91.5,-3,943),Sg=(97.5,46,940.5),Sh=(102,112,932.5),Si=(104,166,926),
    Mf=(119,-4,926),Mg=(128,48,917.5),Mh=(134,111,903.5),Mt=(131,157,912),Mi=(146,152,888.5),Mj=(126,208,902.5),
    Fd=(100,-83,894),Fe=(121,-41,904.5),Ff=(138,-5,902.5),Fg=(150.5,50,887.5),Fh=(156.5,110,869),Fi=(154,149,857.2),Fj=(148,181,860.5),Fk=(144,215,871.5),Fl=(118,262,884),
    Xd=(112,-93,855),Xe=(122.5,-43,857),Xf=(134,-1,855),Xg=(143.5,53,844),Xh=(149,112,831),Xi=(150.5,163,832),Wd=(115,-99,803),We=(124.5,-47,803),Wf=(131,4,801),Wg=(137.5,56,795),Wh=(143.5,114,788),Wi=(148,166,799),
    Vd=(113,-104,747),Ve=(123.5,-50,746.5),Vf=(129.5,7,746),Vg=(134.5,57,745.5),Vh=(141,118,743),
    Q1=(151,178,843),Q2=(151,180,830),Q3=(149.5,187,811),Q4=(146.5,211,792),Q5=(108,275,815),P1=(137,207,848),P2=(133,213,822),P3=(103,250,849),P4=(98,256,824),T1=(58,283,848),T2=(54,297,824))
_t=lambda *n:{k:TP[k] for k in ' '.join(n).split()}
def tankdeckel():
    """mittlere Bahn vom Sitz über den Buckel bis zur Nase, liegt mit schmaler Rille im Tank"""
    r='a b c d d2 e f g h i j k l m n'.split();k=Haut(_t(' '.join('C'+a for a in r),' '.join('B'+a for a in r)),sym=True,weg=(0,60,700),luft=-.7,eck=2.,spar=2.5,lang=60.);k.innf=14.
    for a,b in zip(r[:-1],r[1:]):k.f(f'C{a} C{b} B{b} B{a}')
    k.kante('Ck Bk',26);k.rund('Ck Cl Cm');return k
def tankseite():
    n=' '.join(k for k in TP if k[0]!='C');k=Haut(_t(n),weg=(0,40,790),luft=-.7,eck=2.,h=16.,spar=2.5,lang=60.);k.innf=14.
    F="""Ba Bb L2 E1|E1 L2 L3 E2|E2 L3 E3|E3 L3 L4 E4|E4 L4 L5 U0|U0 L5 U1|Bb Bc L1 L2|Bc Bd Md L1|Bd Bd2 Me2 Md|Bd2 Be Me Me2|Be Bf Kf Sf Me|Bf Bg Kg Kf|Bg Bh Kh Kg|Bh Bi Ki Kh|Bi Bj Kj Ki|Kf Kg Sg Sf|Kg Kh Sh Sg|Kh Ki Si Sh|Ki Kj Si|Bj Bk Fl Fk Kj|Bk Bl Fl
    Sf Sg Mg Mf|Mf Mg Fg Ff|Sg Sh Mh Mg|Mg Mh Fh Fg|Sh Si Mt Mh|Mh Mt Mi|Mh Mi Fi Fh|Si Kj Mj Mt|Mt Mj Fj Mi|Mi Fj Fi|Mj Fk Fj|Kj Fk Mj|Me Sf Se Fe|Se Sf Mf|Se Mf Ff Fe|Me2 Me Fe Fd|Md Me2 Fd|L1 Md Fd Xd L2|Fd Fe Xe Xd|Fe Ff Xf Xe|Ff Fg Xg Xf|Fg Fh Xh Xg|Fh Fi Xi Xh|L2 Xd Wd L3|Xd Xe We Wd|Xe Xf Wf We|Xf Xg Wg Wf|Xg Xh Wh Wg|Xh Xi Wi Wh
    L3 Wd Vd L4|Wd We Ve Vd|We Wf Vf Ve|Wf Wg Vg Vf|Wg Wh Vh Vg|Wh Wi N2 N1 Vh|L4 Vd Ud U1 L5|Vd Ve Ue Ud|Ve Vf Uf Ue|Vf Vg Ug Uf|Vg Vh Uh Ug|Vh N1 N0 Uh|Fi Fj Q1 Xi|Xi Q1 Q2 Q3 Wi|Wi Q3 Q4 N3 N2|Q4 Q5 N4 N3
    Fj Fk P1 Q1|Q1 P1 P2 Q2|Q2 P2 Q4 Q3|Fk Fl P3 P1|P1 P3 P4 P2|P2 P4 Q5 Q4|Fl Bl Bm T1 P3|P3 T1 T2 P4|P4 T2 N4 Q5|Bm Bn T2 T1"""
    for q in F.replace('\n','|').split('|'):k.f(q.strip())
    k.kante('Fe Ff Fg Fh Fi Fj Fk Fl',2.6);k.kante('Fe Se Sf',3.5);k.kante('Sf Sg Sh Si Kj',2.4);k.kante('Kf Kg Kh Ki Kj',2.4);k.kante('L1 L2 L3 L4',12.);k.kante('Q1 Q2 Q3 Q4 Q5',4.);k.gewicht('Mf Mg Mh Mt Mi Mj',.5);k.kante('Vd Ve Vf Vg Vh',14.);k.gewicht('Md L1 L2 Me2 Me',.04);k.gewicht('Xd Wd Bd Bd2',.2);k.gewicht('L5 We Wf Wg Wh Wi Xe Xf Xg Xh Xi Ud',.2);k.gewicht('P1 P2 P3 P4 T1 T2',.12);return k
def auf(k,o,n):
    """Schnitt der Geraden o+t*n mit der Haut k (aeusserster Treffer) -> Punkt, Normale"""
    V,N,T=k.netz()[:3];o=V3(o);n=unit(n);a,b,c=V[T[:,0]],V[T[:,1]],V[T[:,2]];u=b-a;v=c-a;h=np.cross(n,v);d=np.sum(u*h,1);d=np.where(np.abs(d)<1e-9,1e-9,d);s=o-a;p=np.sum(s*h,1)/d;q=np.cross(s,u);w=q@n/d;t=np.sum(v*q,1)/d;i=np.flatnonzero((p>=-1e-6)&(w>=-1e-6)&(p+w<=1+1e-6));i=i[t[i].argmax()]
    return o+n*t[i],unit(N[T[i,0]]*(1-p[i]-w[i])+N[T[i,1]]*p[i]+N[T[i,2]]*w[i])
def plakette():
    """glatte runde Plakette mit Silberrand, ohne Zeichen, in einer dunklen Fassung"""
    p=P();n=unit((.90,.35,.22));k=tankseite()
    for _ in range(3):                                                                    # Ebene an die Haut legen: am Rand rundum gleich weit draussen
        R_=aim(n);o,_n=auf(k,(148,149,891),n);w=np.linspace(0,2*np.pi,12,endpoint=False);q=np.stack([auf(k,o+R_@V3([19*np.cos(a),19*np.sin(a),0]),n)[0] for a in w]);m=np.linalg.svd(q-q.mean(0))[2][2];n=m*np.sign(m@n)
    R_=aim(n);q=np.stack([auf(k,o+R_@V3([h_*np.cos(a),h_*np.sin(a),0]),n)[0] for a in w for h_ in(6.,13.,18.)]);o=o+n*(max(0.,((q-o)@n).max())-.6)
    p.add(lathe([(0,2.3),(14,2.1),(17.6,1.5),(17.9,1.1)],32,.0,a1=359.97).xf(R_,o),'bruenier');p.add(lathe([(17.7,1.),(18.2,2.5),(20,3.1),(22.4,2.6),(23.2,1.),(23.2,-9.)],32,.0,a1=359.97).xf(R_,o),'gefraest');p.add(lathe([(23.,-.2),(25.4,-.2),(25.8,-1.),(25.8,-9.)],32,.0,a1=359.97).xf(R_,o),'schwarz');return p
SCHLITZ_3D=[((130.1, 179.5, 913.0), (125.2, 190.0, 913.7), (130.1, 216.4, 889.5), (131.8, 210.1, 888.4)), ((122.8, 195.6, 913.9), (117.7, 204.7, 914.2), (127.1, 232.0, 891.9), (129.1, 222.8, 890.5)), ((112.6, 210.2, 914.4), (106.8, 217.8, 914.6), (123.0, 240.4, 894.2), (125.8, 234.8, 892.9)), ((104.4, 222.7, 914.8), (101.0, 228.3, 914.8), (116.4, 250.1, 895.7), (121.2, 243.9, 894.6))]   # Ecken der vier Schlitze, vom Seitenfoto auf die Tankflaeche gelegt
def schlitze():
    """vier schraege Schlitze neben der Plakette: dunkler Grund knapp auf der Haut, oben und vorn ein feiner Lackgrat wie bei Lamellen"""
    p=P();k=tankseite();n=unit((.86,.42,.28))
    for q in SCHLITZ_3D:
        a,b,c,d=V3(q);R_=[]
        for i in range(6):
            t=i/5.;l,r=a+(d-a)*t,b+(c-b)*t;e=.16 if i in(0,5) else 0.;l,r=l+(r-l)*e,r+(l-r)*e;R_.append([auf(k,l+(r-l)*w,n) for w in(0.,.5,1.)])
        Q=np.stack([np.stack([x+m*.35 for x,m in z]) for z in R_]);g=grid(Q);m=np.mean([m for z in R_ for _,m in z],0);g=g if np.sum(np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])@m)>0 else g.flip();p.add(g,'bruenier',dict(b=None,abrieb=0.))
        rand=[z[0] for z in R_]+[R_[-1][1]]+[z[2] for z in R_[::-1]]+[R_[0][1]];x=np.stack([o for o,_ in rand]);nn=np.stack([m for _,m in rand]);tt=np.roll(x,-1,0)-np.roll(x,1,0);tt/=np.linalg.norm(tt,axis=1,keepdims=True);s_=np.cross(tt,nn);mi=x.mean(0);s_*=np.sign(np.sum((x-mi)*s_,1))[:,None]
        W=np.stack([x+s_*h_+nn*z_ for h_,z_ in((-.1,.1),(.3,1.1),(1.3,.8),(2.1,-.4))]);g=grid(W,False,True);v=g.V[g.T];nf=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);g=g if np.sum(nf@m)>0 else g.flip();p.add(g,'lack',dict(uv2=LEER))
    return p
def tankkappe():
    p=P();o=V3([0,124,959.]);n=unit((0,.125,1.));R_=aim(n);p.add(lathe([(0,2.7),(27,2.5),(29.5,2.),(30,.8)],30,.8).xf(R_,o),'gefraest');p.add(lathe([(30.,1.),(31.5,1.8),(41,1.7),(44.5,.6),(45.,-6.)],34,.7).xf(R_,o),'gefraest')
    p.add(ext(rrect(17,30,6),2.4,4.2,1.,k=2).xf(R_,o),'gefraest')
    for i in range(6):a=2*math.pi*(i+.5)/6;p.add(lathe([(0,1.1),(1.9,1.1),(2.8,.5),(2.8,-1.)],10,.0).xf(R_,o+R_@V3([36.5*math.cos(a),36.5*math.sin(a),1.7])),'schraube')
    return p
def tank():
    p=schale(tankdeckel(),'lack',uv2=LEER,t=2.,umbug=6.);p+=schale(tankseite(),'lack',uv2=LEER,t=3.6,umbug=6.5).both();p+=plakette().both();p+=schlitze().both();o,n=auf(tankseite(),(84,268,840),unit((.80,.5,.33)));R_=aim(n);s=P();s.add(lathe([(6.2,1.2),(9.2,1.5),(10.4,.8),(10.6,-4.)],22,.3,a1=359.97).xf(R_,o),'gummi');s+=schraube(o+n*.6,n,12,2.6);p+=s.both();p+=tankkappe();return p
# ================================================================ Sitze
def fahrersitz():
    """glattes Polster, hinten breit und hochgezogen, vorn rund an der Tanklippe. Querschnitt an jeder Stelle dieselbe runde Kurve, damit das Leder keine Wellen wirft"""
    from scipy.interpolate import PchipInterpolator as Pc
    T=np.array([(-556,862,101,838,98,826),(-519,868,105,829,103,814),(-470,851,104,807,101,790),(-412,833,101,783,98,768),(-354,819,100,764,96,751),(-291,814,99,757,97,741),(-242,819,95.5,758,94,739),(-212,811,88,763,85,744)],float);y=T[:,0]
    Y=np.array([-556,-535,-505,-470,-430,-390,-350,-310,-275,-245,-225,-212.]);A=np.stack([Pc(y,T[:,i])(Y) for i in range(1,6)],1);d={};X=(0.,.42,.68,.86,.965,1.);vor=np.clip((Y+262)/50,0,1)**1.6
    for i,(yy,(c,x,zl,xu,zu_)) in enumerate(zip(Y,A)):
        for j,q in enumerate(X):d[f'{'csmnkl'[j]}{i}']=(x*q,yy+vor[i]*42*q**2.4,zl+(c-zl)*(1-q**2.5)**(1/2.5))
        d[f'u{i}']=(xu,yy+vor[i]*40,zu_)
    n=len(Y);k=Haut(d,sym=True,weg=(0,-380,760),eck=5.,h=17.,spar=7.,lang=80.);k.innf=26.
    for i in range(n-1):
        for a,b in('cs','sm','mn','nk','kl','lu'):k.f(f'{a}{i} {a}{i+1} {b}{i+1} {b}{i}')
    k.gewicht(' '.join(f'{a}{i}' for i in range(n) for a in 'smnkl'),.6);return k
def soziuspolster():
    """kantiges Polster: ebene, nach hinten geneigte Stirnflaeche (sechseckig) mit klarer Kante, darueber abfallende Oberseite, schmale Seitenflaeche"""
    c=[(-832,976.5),(-815,980),(-768,974),(-711,966.5),(-651,957.8),(-625,954.5),(-598,942.),(-567.5,921.5),(-556,902),(-545.5,879),(-537,857)]
    k_=[(46,-822,969),(60,-803,966),(72,-766,960.5),(84,-709,952.5),(94,-649,942),(96,-624,936),(90,-595,922),(73,-562,906),(76,-552.5,890),(75,-543,872),(52,-537,856)]
    u=[(50,-818,959),(64,-799,956),(77,-763,950),(90,-707,943),(100,-646,933),(101,-618,922),(99,-592,903),(92,-568,882),(84,-551,864)];d={}
    for i,(y,z) in enumerate(c):d[f'c{i}']=(0,y,z);K=k_[i];d[f'k{i}']=K;d[f'm{i}']=(K[0]*.56,y+(K[1]-y)*.32,z+(K[2]-z)*.24)
    d['m7']=(42,-566.5,919.5);d['m8']=(44,-555.5,900.5);d['m9']=(43,-545.3,878);d['m10']=(30,-537,856.6)
    for i,v in enumerate(u):d[f'u{i}']=v
    k=Haut(d,sym=True,weg=(0,-690,900),eck=4.,h=12.,spar=3.6,lang=80.);k.innf=26.
    for i in range(10):
        k.f(f'c{i} c{i+1} m{i+1} m{i}').f(f'm{i} m{i+1} k{i+1} k{i}')
        if i<8:k.f(f'k{i} k{i+1} u{i+1} u{i}')
    k.f('k8 k9 k10 u8');k.kante('k0 k1 k2 k3 k4 k5 k6 k7',7.);k.kante('c7 m7 k7',2.6);k.kante('k7 k8 k9 k10',3.2);k.gewicht(' '.join(f'm{i}' for i in range(11)),.4);return k
def soziusriemen(k):
    """abgesetzter Streifen quer ueber dem Polster, liegt 2,5 mm auf"""
    w=np.radians([-72,-67,-60,-50,-37,-22,-8,8,22,37,50,60,67,72]);W=[]
    for y,h in((-654.5,-.8),(-654,1.7),(-652.5,2.5),(-641,2.6),(-629.5,2.5),(-628,1.7),(-627.5,-.8)):
        r=[]
        for a in w:o,n=auf(k,(0,y,905),(math.sin(a),0,math.cos(a)));r.append(o+n*h)
        W.append(r)
    g=grid(np.array(W));v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);return P((g if c[:,2].sum()>0 else g.flip(),'sitz',None))
def soziussitz():
    k=soziuspolster();p=schale(k,'sitz','plastik',t=3.,rand=2.,umbug=6.);p+=soziusriemen(k);n_=unit((0,.9,.41));R_=aim(n_);o=V3([0,-545.6,878.5])
    p.add(lathe([(0,.6),(6.4,.6),(7.,2.2),(9.4,2.4),(10.4,1.2),(10.6,-4)],22,.4).xf(R_,o),'plastik');p.add(lathe([(0,1.7),(4.6,1.7),(5.2,1.1),(5.2,0)],18,.3).xf(R_,o),'stahl');p.add(ext(rrect(1.4,6.4,.5),1.4,2.0,.2,k=1).xf(R_,o),'bruenier');return p
# ================================================================ Heck
HP=dict(A0=(62,-849,957.5),A1=(80,-757,952.5),A3=(100,-701,944.5),A2=(116,-634,931),G1=(98,-783,938),Mm=(117,-706,933),K0=(206,-576,897),F1=(148,-714,913.5),F2=(174,-650,904.5),
    K8=(210,-566,887),K5=(202,-550,871),K9=(188,-538,855),K1=(171,-524,840),K6=(158,-503,825),K2=(148,-485,811),K3=(130,-443,787),K7=(112,-400,765),K4=(97,-374,751),
    J7=(92,-789,936.5),J6=(140,-714,908.5),J8=(160,-688,896),J5=(154,-658,872),J9=(144,-631,849),J4=(136,-600,824),J3=(131,-568,801),J2=(128,-535,780),J0=(126,-500,764),J1=(113,-440,752),M1=(178,-606,869),M2=(147,-556,826))
def klinge():
    """blaue Heckklinge: Oberseite mit zwei leicht verschieden geneigten Streifen, am Falz nach unten geknickt, unten schmal zum Fahrersitz; zwischen Klinge und Schale ist Luft"""
    k=Haut(HP,weg=(0,-640,820),eck=3.,h=13.,spar=2.3,lang=60.)
    for q in('A0 A1 G1','A1 A3 Mm G1','A3 A2 Mm','Mm A2 F2 F1 G1','A2 K0 F2','A0 G1 J7','G1 F1 J6 J7','F1 F2 J8 J6','F2 K0 K8 K5 M1 J8','J8 M1 J5','K5 K9 K1 K6 M2 M1','J5 M1 M2 J4 J9','K6 K2 J3 M2','J4 M2 J3','K2 K3 J2 J3','K3 K7 J0 J2','K7 K4 J1 J0'):k.f(q)
    k.kante('A0 G1 F1 F2 K0',4.);k.kante('G1 Mm A2',9.);k.rund('K8 K5 K9');k.gewicht('M1 M2 J7',.3);k.innf=14.;return k
SP=dict(T0=(26,-921,975),T1=(58,-852,952),T2=(85,-739,941),T3=(106,-634,926),T4=(99,-588,896),T5=(84,-553,858),T6=(76,-520,800),T7=(72,-549,759),
    R1=(28,-915,966),R2=(38,-877,940),R3=(51,-838,917),R4=(50,-827,897),R5=(35,-803,861),W1=(35,-767,850),W2=(58,-681,822),W3=(64,-646,800),W4=(75,-577,764),
    X1=(70,-770.8,888.5),X2=(83,-725.5,861.9),X3=(87,-685.9,832.5),X4=(91,-623.3,793.1),X5=(86,-577.8,767.9),
    Y1=(65,-771.6,905),Y2=(77,-726.3,880.6),Y3=(83.5,-679.1,851.9),Y4=(88,-623.7,808.2),Y5=(84,-576.6,776.5))
def heckschale():
    """schwarze Heckschale: V-förmig, untere Leiste abgesetzt"""
    k=Haut(SP,weg=(0,-700,880),eck=3.,h=15.,spar=2.8);k.innf=9.;[k.f(q) for q in('T0 T1 R2 R1','T1 T2 Y1 R3 R2','R3 Y1 X1 R4','T2 T3 Y3 Y2 Y1','T3 T4 T5 Y4 Y3','T5 T6 Y5 Y4','T6 T7 W4 X5 Y5','Y1 Y2 X2 X1','Y2 Y3 X3 X2','Y3 Y4 X4 X3','Y4 Y5 X5 X4','R4 X1 W1 R5','X1 X2 W2 W1','X2 X3 W3 W2','X3 X4 X5 W4 W3')];k.kante('R4 X1 X2 X3 X4 X5',4.);k.kante('R3 Y1 Y2 Y3 Y4 Y5',3.5);k.gewicht('X1 Y1 X2 Y2',.3);return k
def heckrumpf():
    """Deckel oben, Boden, vordere Wand, Rahmen des Ruecklichts (rechte Haelfte wird gespiegelt)"""
    p=P();a=lambda *q:V3(q)
    k=Haut(dict(c0=(0,-921,979),c1=(0,-898,979),c2=(0,-828,972),c3=(0,-815,960),e0=(25,-920,976),e1=(38,-893,970),e2=(59,-850,958),e3=(62,-836,950)),sym=True,weg=(0,-870,900),eck=2.5,h=22.,spar=4.);k.f('c0 c1 e1 e0').f('c1 c2 e2 e1').f('c2 c3 e3 e2');p+=schale(k,'plastik',t=2.,umbug=4.,inn=False)
    k=Haut(dict(c1=(0,-806,861),c2=(0,-767,848),c3=(0,-681,820),c4=(0,-640,797),c5=(0,-577,762),c6=(0,-549,757),b1=(34,-803,861),b2=(35,-767,850),b3=(58,-681,822),b4=(64,-646,800),b5=(75,-577,764),b6=(72,-549,759)),sym=True,weg=(0,-690,900),eck=2.5,h=26.,spar=5.);[k.f(f'c{i} c{i+1} b{i+1} b{i}') for i in range(1,6)];p+=schale(k,'plastik',t=2.,umbug=4.,inn=False)
    q=[(0,-540,866),(80,-552,862),(98,-588,892),(78,-552,800),(72,-546,760),(0,-546,758)]
    k=Haut({f'v{i}':v for i,v in enumerate(q)},sym=True,weg=(0,-800,800),h=30.,spar=5.);k.f('v0 v1 v3 v4 v5');p+=schale(k,'plastik',t=2.,umbug=3.)
    return p
RL=[(23,-909,968),(33,-866,941),(42,-826,920),(40,-815,904),(31,-799,869)]                 # Anschluss des Glases an der Schale, rechts von oben nach unten
RV=[(20,-917,963),(28,-878,931),(35.5,-841,900),(34.5,-832,886),(27,-824,872)]                # Vorderkante des Glases (steht etwa 14 mm vor), geknickt bei z 900
def zu(g):
    """geschlossener Koerper: Umlaufsinn so, dass die Normalen nach aussen zeigen"""
    v=g.V[g.T];m=v.reshape(-1,3).mean(0);return g if np.sum((v[:,0]-m)*np.cross(v[:,1]-m,v[:,2]-m))>0 else g.flip()
def _reihe(q,n=4):
    """Zug fein teilen"""
    q=V3(q);return np.concatenate([q[i]+(q[i+1]-q[i])*np.linspace(0,1,n,endpoint=False)[:,None] for i in range(len(q)-1)]+[q[-1:]])
def _haube(e=0.,vor=0.):
    """Vorderflaeche des Ruecklichts als Punktgitter quer (von links nach rechts), e = seitlich kleiner, vor = nach hinten heraus"""
    v=_reihe(RV);X=np.array([-1.,-.93,-.6,-.2,.2,.6,.93,1.]);o=np.array([0,-2.2,-3.6,-4.2,-4.2,-3.6,-2.2,0]);return np.stack([np.stack([X*(w-e),np.full(8,y)+o*.55-vor*.6,np.full(8,z)-o*.55+vor*.35],1) for w,y,z in v])
def ruecklichtglas():
    """rotes Glas als vorstehender Koerper mit Knick, darin zwei helle Spiegelstreifen, dunkles Mittelfeld und zwei Reihen Leuchtpunkte"""
    p=P();Q=_haube();s_=_reihe(RL);n=len(Q);m=V3([0,-800,900.])
    def ri(g):v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);return g if np.sum(c*(v.mean(1)-m))>0 else g.flip()
    p.add(ri(grid(Q)),'licht_hinten')
    for sx in(1,-1):
        a=Q[:,-1 if sx>0 else 0];b=s_*[sx,1,1];c=b+(b-a)*.35;p.add(ri(grid(np.stack([a,a+(b-a)*.5+[sx*1.2,0,0],b,c]))),'licht_hinten')
    for i,dz in((0,1),(-1,-1)):
        a=Q[i];b=np.stack([a[:,0]*s_[i,0]/RV[i][0],np.full(8,s_[i,1]),np.full(8,s_[i,2]+(3 if i==0 else 0))],1);p.add(ri(grid(np.stack([a,b]))),'licht_hinten')
    # Innenbild knapp auf dem Glas: Lage quer als Anteil der halben Breite, laengs 0 oben ... 1 unten (Heckfoto)
    H_=_haube(vor=.45);L_=np.r_[0,np.cumsum(np.linalg.norm(np.diff(H_[:,3],axis=0),axis=1))];L_/=L_[-1];X_=np.array([-1.,-.93,-.6,-.2,.2,.6,.93,1.])
    def ort(x,t):r=np.stack([np.interp(t,L_,H_[:,j,k]) for j in range(8) for k in range(3)]).reshape(8,3);return V3([np.interp(x,X_,r[:,k]) for k in range(3)])
    def feld(z,mat):
        """z = Zeilen (t, xlinks, xrechts)"""
        g=grid(np.stack([np.stack([ort(a+(b-a)*w,t) for w in np.linspace(0,1,5)]) for t,a,b in z]));p.add(ri(g),mat)
    feld([(t,-a,a) for t,a in((.05,.18),(.2,.28),(.4,.42),(.55,.52),(.66,.60),(.72,.52),(.78,.36))],'bruenier');feld([(.80,-.42,.42),(.9,-.46,.46),(.97,-.46,.46)],'bruenier')
    for sx in(1,-1):feld([(t,*sorted((sx*a,sx*b))) for t,a,b in((.05,.24,.68),(.2,.36,.72),(.4,.52,.74),(.5,.60,.75),(.6,.66,.76))],'gefraest');feld([(t,*sorted((sx*a,sx*b))) for t,a,b in((.74,.62,.80),(.85,.60,.82),(.96,.56,.84))],'gefraest')
    for t,xs in((.46,(-.36,0,.36)),(.79,(-.32,0,.32))):
        for x in xs:o=ort(x,t);n=unit(np.cross(ort(x,t+.02)-ort(x,t-.02),ort(x+.1,t)-ort(x-.1,t)));n=n if n[1]<0 else -n;p.add(rev([(0,1.5),(2.2,1.2),(3.4,.2),(3.4,-.6)],10).xf(aim(n),o),'licht_hinten')
    return p
def ruecklichtrahmen():
    """schwarzer Rand der Heckschale ums Glas"""
    p=P();s_=_reihe(RL)
    for sx in(1,-1):
        a=s_*[sx,1,1];q=np.stack([a+V3(d)*[sx,1,1] for d in((-1.,-3,1),(3.,-2.6,1),(5.2,1,0),(4.6,9,0))]);g=grid(q);v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);g=g if np.sum(c[:,0])*sx>0 else g.flip();p.add(g,'plastik')
    a,b=s_[-1],s_[-1]*[-1,1,1];q=np.stack([np.stack([a+(b-a)*w+V3(d) for w in np.linspace(-.06,1.06,5)]) for d in((0,-4,0),(0,-2,-5),(0,9,-7))]);g=grid(q);v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);p.add(g if c[:,1].sum()<0 else g.flip(),'plastik');return p
def quer(pr,xs,bev=1.5):
    """Koerper mit Seitenriss pr [(y,z)...], quer von xs[0] bis xs[1]"""
    M_=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1);return ext(ccw(fillet(pr,3.,30,True)),xs[0],xs[1],bev,k=1).xf(M_)
def halter():
    """Kennzeichenhalter: Arm mit schraegen Wangen, Leuchte als Haube, Quertraeger mit Rueckstrahler, Traegerfeld, Gabelblech mit zwei Langloch-Ohren"""
    p=P();q=[(-690,864,40,58,834,819,52),(-775,846.5,36,53,819,804.5,47),(-860,829,31.5,46,806,791.5,41),(-915,817,28,40,797,784,36),(-966,814.5,26.5,34,796,788,31)];d={}
    for i,(y,zt,xt,xw,zw,zb,xb) in enumerate(q):d.update({f'c{i}':(0,y,zt+.8),f'o{i}':(xt,y,zt-.8),f'k{i}':(xw,y,zw),f'u{i}':(xb,y,zb),f'v{i}':(0,y,zb)})
    k=Haut(d,sym=True,weg=(0,-830,805),eck=2.5,h=24.,spar=4.)
    for i in range(4):
        for a,e in('co','ok','ku','uv'):k.f(f'{a}{i} {a}{i+1} {e}{i+1} {e}{i}')
    k.kante('o0 o1 o2 o3 o4',5.);k.kante('k0 k1 k2 k3 k4',4.);k.kante('u0 u1 u2 u3 u4',4.);p+=schale(k,'plastik',t=2.,umbug=3.,inn=False)
    w=np.linspace(0,2*math.pi,24,endpoint=False);p.add(zu(loft([np.stack([a*np.cos(w),np.full(24,y),z+h*np.sin(w)],1) for y,a,h,z in((-958,27.5,11.5,803.5),(-972,27.8,11.8,803.5),(-986,27.5,11.5,803),(-996,25.5,10,802.4),(-1002,21,7,801.6),(-1005.5,11,3,800.8))])),'plastik')      # Leuchtenhaube
    p.add(ext(rrect(36,7,2.5,45),0,2.2,.5,k=1).xf(aim((0,0,-1.)),(0,-983,791.8)),'bruenier')                                                    # Austritt des Lichts nach unten
    p.add(quer([(-988,790),(-950,792),(-950,766),(-982,766)],(-33,33),2.),'plastik')
    # Gehaeuse: Dach, zwei Wangen, dazwischen von vorn offene Taschen mit einem Y-foermigen Steg, unten geschlossen
    p.add(quer([(-964,791),(-904,784.5),(-901,781),(-905,778.5),(-964,784)],(-77,77),1.2),'plastik')
    for x in(-1,1):p.add(quer([(-966,789),(-903,783),(-934,731),(-964,694),(-985,691),(-972,730)],tuple(sorted((x*70.5,x*76.5))),1.4),'plastik')
    p.add(quer([(-933,732),(-964,695),(-978,695),(-956,740),(-944,744)],(-71,71),1.4),'plastik');p.add(quer([(-934,782),(-956,742),(-962,742),(-962,782)],(-71,71),.6),'plastik')
    e=unit((0,63.,85.));R_=np.stack([V3([-1.,0,0]),e,np.cross(V3([-1.,0,0]),e)],1);o=V3([0,-934,732.])                                      # Ebene der Vorderseite, y oben, z nach vorn
    p.add(ext(ccw(fillet([(-19,60),(-17,38),(-40,12),(-46,-14),(-46,-40),(46,-40),(46,-14),(40,12),(17,38),(19,60)],[2,8,10,8,3,3,8,10,8,2],22,True)),-9,2.6,1.4,k=1).xf(R_,o),'plastik')
    for s in(1,-1):
        p.add(tube([o+R_@V3([s*21,57,1.5]),o+R_@V3([s*21,37,1.5]),o+R_@V3([s*45,10,1.5]),o+R_@V3([s*51,-16,1.5])],2.6,6),'plastik');p+=schraube(o+R_@V3([s*36,-28,2.4]),R_[:,2],8,2.)
    a=ccw(fillet([(-62,-24),(-58,-34),(58,-34),(62,-24),(74,26),(70,30),(-70,30),(-74,26)],3,30,True));p.add(ext(a,0,12,2.,k=1).xf(aim((0,-1,.02)),(0,-959.5,760)),'plastik')
    p.add(ext(rrect(94,41,3,45),0,3.,1.,k=1).xf(aim((0,-1,.02)),(0,-971,749)),'plastik');p.add(ext(rrect(86,34,2,45),2.6,5.4,1.,k=1).xf(aim((0,-1,.02)),(0,-971,749)),'rot')                    # roter Rueckstrahler mit Rand
    e=unit((0,.545,.838));R_=np.stack([V3([1.,0,0]),e,np.cross(V3([1.,0,0]),e)],1)                                                            # Traegerfeld: nach hinten unten geneigt
    p.add(ext(ccw(fillet([(-65,-27),(65,-27),(57,24),(-57,24)],3,30,True)),-20,3.,1.6,holes=[rrect(51,18,3,45,c=(0,1.5))[::-1]],k=1).xf(R_,(0,-981,706)),'plastik');p.add(ext(rrect(51.5,18.5,3,45,c=(0,1.5)),-8,-3.2,.2,k=1).xf(R_,(0,-981,706)),'plastik')
    e=unit((0,.47,.883));R_=np.stack([V3([1.,0,0]),e,np.cross(V3([1.,0,0]),e)],1);o=V3([0,-993,686.])
    a=[(40,3),(88,3),(103,-10),(103,-28),(92,-42),(56,-42),(26,-89),(24,-91)];b=[(9.5,-68),(27.5,-20),(27.5,-10)];u=a+[(-x,z) for x,z in a[::-1]]+[(-x,z) for x,z in b[::-1]]+b;r=[9,11,12,11,13,6,2,2]
    L_=[rrect(50,8,3.9,30,c=(s*61,-14))[::-1] for s in(1,-1)];p.add(ext(ccw(fillet(u,6,22,True)),-6.,0.,1.2,holes=L_,k=1).xf(R_,o),'plastik')                    # Gabelblech
    for s in(1,-1):
        z=np.concatenate([rrect(66,24,11.9,22,c=(s*61,-14))]);n=len(z);c=z.mean(0);W=np.stack([np.c_[c+(z-c)*f_,np.full(n,h)] for f_,h in((1.,-.3),(.985,1.3),(.95,1.3),(.935,-.3))]);g=grid(W,False,True);v=g.V[g.T];nf=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);p.add((g if nf[:,2].sum()>0 else g.flip()).xf(R_,o),'plastik')
    p.add(ext(rrect(66,50,4,45,c=(0,-22)),-14,-8,1.,k=1).xf(R_,o),'plastik');p+=schraube(o+R_@V3([0,-15,-7.6]),R_[:,2],9,2.6);return p
def kennzeichen():return halter()
BO=V3([145,-966,774])                                                                       # Mitte des hinteren Blinkers rechts, Trennebene Gehaeuse/Glas
BU=[(-27,0),(-25.5,9),(-19,15.5),(-9,19),(1,20),(13,17.8),(24,11.8),(31.5,5),(35.5,0),(31.5,-5),(24,-11.8),(13,-17.8),(1,-20),(-9,-19),(-19,-15.5),(-25.5,-9)]             # Umriss von hinten (x nach aussen, z)
def blinker(s):
    """Blinker hinten: klares Glas, silberner Spiegel, orange Birne, schwarzes tropfenfoermiges Gehaeuse nach vorn, gerippter Gummistiel"""
    p=P();u=spline([(x,z) for x,z in BU]+[BU[0]],3)[:-1] if False else _rund(BU);n=len(u);rg=lambda y,f,cx=0.,fz=None:BO+np.stack([cx+(u[:,0]-cx)*f,np.full(n,float(y)),u[:,1]*(f if fz is None else fz)],1)
    def koerper(L,mat,caps):p.add(zu(loft([rg(*q) for q in L],caps=caps)) if all(caps) else _auswaerts(loft([rg(*q) for q in L],caps=caps),BO),mat)
    koerper([(0,1.,0),(9,.99,-3),(21,.92,-5),(32,.77,-6),(43,.53,-7),(51,.28,-7),(55.5,.06,-7)],'plastik',(True,True))
    koerper([(1.,.985,0),(-5,.965,0),(-12,.85,3),(-17,.62,6),(-20,.30,8),(-20.8,.03,8)],'glas',(False,True))
    p.add(_auswaerts(loft([rg(*q) for q in((.5,.955,0),(-5,.935,0),(-9.5,.86,2))],caps=(False,False)),BO),'gefraest');Z=[(-9.5,.86,2),(-9.,.80,1),(-1.4,.62,-3),(-.7,.3,-6),(-.6,.02,-6)];g=grid(np.stack([rg(*q) for q in Z]),False,True);v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);p.add(g if c[:,1].sum()<0 else g.flip(),'gefraest')
    p.add(rev([(0,12.),(3.5,11.2),(6.2,8.5),(7.2,5),(6.4,1.5),(5.4,-1.)],10).xf(aim((0,-1.,0)),BO+[-10,0,0]),'blinker')
    a=V3([77,-944,773]);b=V3([128,-948,774]);p.add(lathe([(0,-6),(10.2,-6),(10.2,16),(8.9,17),(8.9,19.5),(10.4,20.5),(10.4,23.5),(8.9,24.5),(8.9,27),(10.6,28),(10.6,31),(9.2,32),(9.2,34.5),(11,35.5),(12.5,50),(0,50)],16,.0).xf(aim(unit(b-a)),a),'plastik');return p if s>0 else p.mir()
def _rund(U,n=26):
    from scipy.interpolate import splprep,splev
    U=V3(U);U=np.concatenate([U,U[:1]]);t,_=splprep(U.T,s=2.,per=True);return np.stack(splev(np.linspace(0,1,n,endpoint=False),t),1)
def _auswaerts(g,m):
    v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);return g if np.sum(c*(v.mean(1)-m))>0 else g.flip()
# ================================================================ Seitendeckel
def seitendeckel():
    """Seitendeckel in einem Stueck: oben eine helle Schraege, hinten dreieckige Mulde mit angefasten Kanten, vorn unten ein 8 mm tiefer liegendes Feld mit gerundeter Stufe"""
    D={f'O{i}':v for i,v in enumerate(MA.LINIEN['seitendeckel_oben'])}
    D.update(G1=(101.1,-348,738),G2=(106.4,-305,723.6),G3=(111.0,-261,713.7),G4=(114.9,-218,706.7),G5=(119.6,-160,702.6),G6=(129,-74,701),G7=(141,10,701.5),G8=(150,84,700),H1=(85.1,-490,746),H2=(98.4,-415,701),H3=(106.2,-362,671),H4=(114.1,-293,628),H5=(118.5,-237,581),H6=(120.4,-193,546),H7=(121,-168,531),H8=(110,-153,532),
        Ta=(101.9,-373,712),Tb=(115.2,-278,648),Tc=(119.8,-199,677),Tm=(111.0,-288,697),ta=(93.8,-354,711.5),tb=(102.0,-284,663.5),tc=(106.5,-231,677),tm=(100.3,-289,694.5),
        V0=(153.5,86,684),V1=(149,41,674),V2=(142.5,-16,666.5),V3=(136.5,-59,659),V4=(128.2,-102,649),V5=(126.5,-131,637),V6=(125.4,-148.6,623),V7=(124.7,-158.8,604),V8=(123.8,-164.6,580),V9=(122.2,-170,555),
        W1=(141.5,33,667),W2=(130.5,-31,653.5),W3=(121.5,-88,637.5),W4=(116.5,-124,624),W5=(113.5,-143,610),W6=(112,-153.5,587),W7=(112,-160,551),Z1=(156,102,674),Z2=(139,26,658),Z3=(135,8,646),Z4=(123,-67,602))
    k=Haut(D,weg=(0,-150,650),eck=3.,h=18.,spar=2.2,lang=80.);k.innf=12.;k.einrichtung=lambda V,N:np.where((V[:,1:2]>-440)&(V[:,1:2]<-170)&(V[:,2:3]<728),V3([2.,0,0]),N)
    for q in('O0 O1 H1','O1 O2 G1 Ta','O1 Ta H2 H1','O2 O3 G2 G1','O3 O4 G4 G3 G2','O4 O5 G6 G5 G4','O5 O6 G7 G6','O6 O7 O8 O9 G8 G7','G1 G2 Tm Ta','G2 G3 G4 Tc Tm','G4 G5 V5 V6 Tc','G5 G6 V3 V4 V5','G6 G7 V1 V2 V3','G7 G8 V0 V1','G8 O9 Z1 V0',
        'H2 Ta Tb H4 H3','Tb Tc V7 V8 H5 H4','Tc V6 V7','V8 V9 H6 H5','V9 H7 H6','Ta Tm Tc Tb',
        'V0 V1 W1 Z2 Z1','V1 V2 W2 W1','V2 V3 V4 W3 W2','V4 V5 W4 W3','V5 V6 W5 W4','V6 V7 W6 W5','V7 V8 V9 W7 W6','W1 W2 Z3 Z2','W2 W3 W4 Z4 Z3','W4 W5 W6 Z4','W6 W7 H8 Z4','V9 H7 H8 W7'):k.f(q)
    k.kante('G1 G2 G3 G4 G5',8.);k.kante('G5 G6 G7',14.);k.kante('V1 V2 V3 V4 V5 V6 V7 V8 V9',1.8);k.kante('W1 W2 W3 W4 W5 W6 W7',2.);k.gewicht('G5 G6 G7 G8 V0 Tm',.5);k.gewicht('H1 H2 H3 G1',.35);return k
def seitendeckel_unterteil():
    """untere Leiste in zwei Baendern: liegt ueber dem Rohr des Heckrahmens und laeuft unter dem Deckel weiter"""
    a=[(64,-550,757),(80,-509,720),(90,-475,701),(98,-439.5,681.6),(102,-396,657.4),(105,-352.5,632),(110,-303,591),(113.5,-256,585),(116,-233,565)]
    m=[(74,-537,757),(85,-494,730),(95,-454,706),(101,-413,681.7),(106,-369.6,657.6),(110,-324.7,626.3),(114,-278.4,593.5),(117,-243.8,574),(118.5,-216,552)]
    b=[(79,-505,760),(88,-464,737),(96,-419,711),(101.5,-385,692),(105.5,-342,665),(110,-297,637),(113.5,-256,604),(116.5,-222,576),(118.5,-197,556)]
    k=Haut({f'{n}{i}':v for n,q in(('a',a),('m',m),('b',b)) for i,v in enumerate(q)},weg=(0,-350,700),eck=2.,h=20.,spar=3.4)
    for i in range(8):k.f(f'a{i} a{i+1} m{i+1} m{i}').f(f'm{i} m{i+1} b{i+1} b{i}')
    k.kante('m0 m1 m2 m3 m4 m5 m6 m7 m8',2.4).rund(' '.join(f'{n}{i}' for n in'amb' for i in range(1,8)));k.innf=20.;return k
def dreieckplatte():
    """schwarze Platte zwischen Seitendeckel und blauer Klinge"""
    q=[(166,147,722),(201,202,707),(199,131,640),(186,77,609),(150,-23,570),(146,-6,610),(148,23,656),(162,102,674),(163,134,701)];k=Haut({f'p{i}':(x-3,y,z) for i,(x,y,z) in enumerate(q)},weg=(60,60,660),eck=2.,spar=2.6);k.innf=14.;k.f('p0 p1 p2 p7 p8').f('p2 p3 p6 p7').f('p3 p4 p5 p6');return schale(k,'plastik',t=2.,umbug=6.)
def innenkotfluegel():
    """Spritzschutz vor dem Hinterrad: von der Heckunterseite nach vorn unten, seitlich hochgezogen; ueber dem Federweg des Rades (y -450 bis -880) bleibt z 735 frei"""
    q=[(-556,763,70),(-500,749,72),(-452,738,74),(-415,716,76),(-380,680,78),(-352,636,79),(-338,592,80),(-322,584,80),(-262,586,82)];d={}
    for i,(y,z,x) in enumerate(q):d.update({f'c{i}':(0,y,z),f'e{i}':(x,y,z),f'f{i}':(x+2,y+(14 if i<7 else 0),z+(18 if i>5 else 14))})
    k=Haut(d,sym=True,weg=(0,-300,760),eck=2.,h=30.,spar=4.,lang=90.);k.innf=12.
    for i in range(8):k.f(f'c{i} c{i+1} e{i+1} e{i}').f(f'e{i} e{i+1} f{i+1} f{i}')
    k.kante('e0 e1 e2 e3 e4 e5 e6 e7 e8',4.);return schale(k,'plastik',t=2.,umbug=3.)
def fenster(p,aus,ein,tief,mat='plastik',r=(5,4)):
    """stanzt ein scharfes Fenster in eine Schale (Blick entlang x): aus = Kontur (y,z), ein = Kontur des Bodens, tief = Tiefe; Fase und Boden sind eigene ebene Flaechen"""
    from shapely.geometry import Polygon;from shapely.ops import triangulate
    A=V3(fillet([tuple(q) for q in aus],[r[0]]*len(aus),16,True));I=V3(fillet([tuple(q) for q in ein],[r[1]]*len(ein),16,True))
    def gl(Q,n=44):
        Q=np.concatenate([Q,Q[:1]]);l=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(Q,axis=0),axis=1))]);return np.stack([np.interp(np.linspace(0,l[-1],n,endpoint=False),l,Q[:,i]) for i in(0,1)],1)
    po=Polygon(A);aussen=max(p.it,key=lambda e:e[0].V[:,0].mean()*1e3+len(e[0].T)*0)[0];neu=P();F=None
    for g,m,z in p.it:
        D=g.V[g.T];yz=D[:,:,1:];drin=(yz.max(1)>A.min(0)).all(1)&(yz.min(1)<A.max(0)).all(1);V=list(g.V);T=[tuple(q) for q in g.T[~drin]]
        for q in np.flatnonzero(drin):
            d=D[q];c=Polygon(d[:,1:])
            if not c.is_valid or c.area<1e-6 or not c.intersects(po):T.append(tuple(g.T[q]));continue
            M=np.linalg.solve(np.c_[d[:,1:],np.ones(3)],d[:,0]);n0=np.cross(d[1]-d[0],d[2]-d[0])[0]
            if g is aussen and c.contains(Polygon(A).centroid):F=M
            for w in getattr(c.difference(po),'geoms',[c.difference(po)]):
                if w.is_empty or w.area<1e-3:continue
                for u in triangulate(w):
                    if not w.buffer(1e-6).contains(u.representative_point()):continue
                    k=V3([(M@[y,x_,1],y,x_) for y,x_ in list(u.exterior.coords)[:3]]);k=k if np.cross(k[1]-k[0],k[2]-k[0])[0]*n0>0 else k[::-1];b=len(V);V+=list(k);T.append((b,b+1,b+2))
        neu.add(Geo(V3(V),np.array(T,int)),m,z)
    ds=aussen.V[aussen.T]
    def hoehe(y,z):
        a,b,c=ds[:,0,1:],ds[:,1,1:],ds[:,2,1:];de=(b[:,1]-c[:,1])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,1]-c[:,1]);de=np.where(abs(de)<1e-9,1e-9,de);u=((b[:,1]-c[:,1])*(y-c[:,0])+(c[:,0]-b[:,0])*(z-c[:,1]))/de;v=((c[:,1]-a[:,1])*(y-c[:,0])+(a[:,0]-c[:,0])*(z-c[:,1]))/de
        h=(u>=-1e-4)&(v>=-1e-4)&(u+v<=1+1e-4);return float((u*ds[:,0,0]+v*ds[:,1,0]+(1-u-v)*ds[:,2,0])[h].max())
    A=gl(A);i0=np.linalg.norm(gl(I)-A[0],axis=1).argmin();I=np.roll(gl(I),-i0,0);ao=np.c_[[hoehe(*q) for q in A],A];E=np.linalg.lstsq(np.c_[A,np.ones(len(A))],ao[:,0],rcond=None)[0];io=np.c_[np.c_[I,np.ones(len(I))]@E-tief,I];n=len(A)
    R=V3(np.concatenate([ao,io]));T=[];[T.extend([(i,(i+1)%n,n+(i+1)%n),(i,n+(i+1)%n,n+i)]) for i in range(n)];ring=Geo(R,np.array(T));mi=R[:n].mean(0);d=ring.V[ring.T];nn=np.cross(d[:,1]-d[:,0],d[:,2]-d[:,0]);ring=ring if ((mi-d.mean(1))*nn).sum()>0 else ring.flip()
    B=Geo(np.concatenate([io,io.mean(0)[None]]),np.array([(i,(i+1)%n,n) for i in range(n)]));d=B.V[B.T];B=B if np.cross(d[:,1]-d[:,0],d[:,2]-d[:,0])[:,0].sum()>0 else B.flip()
    for g,w in((ring,mat),(B,'bruenier')):
        neu.add(g,w);h=g.flip();h.V=h.V-[1.5,0,0];neu.add(h,mat)
    return neu
def seite():
    p=fenster(schale(seitendeckel(),'plastik',t=2.4,umbug=6.),[(-373,712),(-278,648),(-199,677),(-288,697)],[(-354,709.5),(-284,663.5),(-231,677),(-289,692.5)],13.);p+=schale(seitendeckel_unterteil(),'plastik',t=2.,umbug=4.);p+=dreieckplatte();k=seitendeckel()
    for y,z,d,tief,na in((90,703,11,2.2,12.),(-179,546,14,2.4,13.),(-446,731,9.5,2.,8.)):o,n=auf(k,(100,y,z),(1,0,0));p+=schraube(o-n*.6,n,d,tief,na,'schraube' if y>-400 else 'bruenier')
    q=V3(MA.LINIEN['seitendeckel_oben'][:7])-[1.5,0,1.2];g=grid(np.stack([q,q-[14,0,3],q-[34,0,12]]));v=g.V[g.T];c=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0]);g=g if c[:,2].sum()>0 else g.flip();p.add(g,'plastik');u=g.flip();u.V=u.V-[0,0,1.5];p.add(u,'plastik');return p                          # Lippe nach innen: kein Durchblick unter Sitz und Tank
# ================================================================ Schnittstelle
def heck():return schale(klinge(),'lack','lack',uv2=LEER,t=3.,umbug=4.,rand=1.2)+schale(heckschale(),'plastik',t=2.4)
FARBEN={}
RAHMEN={'tank':tank,'fahrersitz':lambda:schale(fahrersitz(),'sitz','plastik',t=3.,rand=2.,umbug=6.),'innenkotfluegel':innenkotfluegel,'seitendeckel':lambda:seite().both(),'heck':lambda:heck().both()+heckrumpf()+ruecklichtrahmen()}
MARKEN={'ik_seat':('frame',(0,-300,805)),'ik_pass_seat':('frame',(0,-690,955)),'light_tail':('frame',(0,-885,918),(0,-1,0)),'anb_ruecklicht':('frame',(0,-885,918),(0,-1,0)),'anb_kennzeichen':('frame',(0,-1012,668),(0,.93,-.37)),'anb_gepaeck':('frame',(0,-690,965)),'anb_spoiler':('frame',(0,-890,982)),'anb_deko':('frame',(0,-690,965))}
for q_,s_ in(('l',-1),('r',1)):MARKEN.update({'ik_pass_hand_'+q_:('frame',(s_*95,-760,945)),'anb_blinker_h'+q_:('frame',(s_*112,-946,774),(s_*1.,0,0))})
def knoten(B):
    nd=B.node;nd('sitzbank__stock','frame',soziussitz,(0,-690,900));nd('ruecklicht__stock','frame',ruecklichtglas,(0,-870,920));nd('kennzeichen__stock','frame',kennzeichen,(0,-985,757))
    for q,s in(('l',-1),('r',1)):nd('blinker__stock__h'+q,'frame',lambda s=s:blinker(s),V3([s*112,-946,774]))
