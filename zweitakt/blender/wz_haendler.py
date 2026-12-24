"""Zweirad-Haendler (Finkenweg) - frei erfunden, liebevoll eingerichtet.
schmiede(): alte Tuning-Werkstatt "2-TAKT SCHMIEDE" - steht seit ERWEITERUNG 3 NICHT mehr in der Welt. Die Bausteine (Hebebuehne, Pruefstand, Werkzeugwand ...)
bleiben als Vorlage fuer die Spaetschicht; gebaut wird sie nur auf ausdruecklichen Aufruf: python3 wz_haendler.py schmiede"""
from wz_alt import *
from wz_fahrzeug import *
OR=srgb('#ff6a13');RT=srgb('#a3221c');MG=srgb('#7fae93');CR=srgb('#efe6d0');HO=srgb('#a87a4c')
FARB=[srgb(q) for q in('#8e1f1a','#2f6f9e','#d8b23a','#3f6b45','#c9c3b2','#c4581e','#1d2530','#7fa7a0')]
def reifen(b,x,y,z,n=5,r=.285,br=.075,seed=1):
    q=random.Random(seed)
    for i in range(n):b.dreh([(r-.055,-br*.45),(r-.035,-br*.55),(r-.01,-br*.4),(r,0),(r-.01,br*.4),(r-.035,br*.55),(r-.055,br*.45),(r-.065,0),(r-.055,-br*.45)],'gummi',[.8+.3*q.random()]*3 if 0 else srgb('#1a1a1a'),22,(x+q.uniform(-.03,.03),y+q.uniform(-.03,.03),z+br*.55+i*br*1.1),hart=60)
def fass(b,x,y,z,c=srgb('#1b5b3c'),schild_='hd_oel',w=0):
    r=.29;P=[(0,0),(r,0),(r+.012,.01),(r+.012,.03),(r,.04),(r,.28),(r+.012,.295),(r,.31),(r,.57),(r+.012,.585),(r,.60),(r,.84),(r+.012,.85),(r+.012,.87),(r-.01,.875),(r-.012,.855),(0,.855)];b.dreh(P[1:],'lack',c,24,(x,y,z));b.rohr((x+.12,y+.06,z+.855),(x+.12,y+.06,z+.875),.03,'metall',None,8)
    if schild_:
        for i in range(8):                                               # Aufdruck gebogen
            a0,a1=math.radians(w-90-32+i*8),math.radians(w-90-32+(i+1)*8)
            import json;u=json.load(open(OUT+'/tex/schilder.json'))[schild_];q=lambda a,zz:(x+(r+.003)*math.cos(a),y+(r+.003)*math.sin(a),z+zz);U0,V0,U1,V1=u[:4];k0,k1=i/8,(i+1)/8
            b.poly([q(a0,.305),q(a1,.305),q(a1,.575),q(a0,.575)],'schilder',(1,1,1),uv=[(U0+(U1-U0)*k0,V1),(U0+(U1-U0)*k1,V1),(U0+(U1-U0)*k1,V0),(U0+(U1-U0)*k0,V0)])
def werkbank(b,x0,x1,y,z,seed=1,t=.65,c=srgb('#5b6b74')):
    """Werkbank an Wand y (Rueckseite) mit Schubladen, Schraubstock und Kram"""
    r=random.Random(seed);b.box(x0,x1,y-t,y,z+.84,z+.90,'holz_glatt',srgb('#9a6b3e'),bev=.008);n=max(1,int((x1-x0)/.75));w=(x1-x0)/n
    for i in range(n):
        a=x0+i*w
        if i%2==0:
            b.box(a+.04,a+w-.04,y-t+.06,y-.02,z+.06,z+.84,'lack',c)
            for k in range(5):b.box(a+.06,a+w-.06,y-t+.045,y-t+.06,z+.10+k*.145,z+.23+k*.145,'lack',c,bev=.005);b.rohr((a+w*.3,y-t+.03,z+.20+k*.145),(a+w*.7,y-t+.03,z+.20+k*.145),.007,'chrom',None,5)
        else:
            b.box(a+.04,a+w-.04,y-t+.08,y-.05,z+.28,z+.31,'lack',c)
            for k in range(3):b.cbox(a+w*(.2+.3*k),y-t*.5,z+.31,.17,.3,r.uniform(.15,.28),'kunststoff',FARB[r.randrange(8)],bev=.01)
    for x in(x0+.03,x1-.03):b.box(x-.03,x+.03,y-t+.03,y-.02,z,z+.84,'lack',c)
    x=x0+.35;b.cbox(x,y-t+.12,z+.90,.16,.22,.05,'lack',srgb('#234e7c'),bev=.01);b.box(x-.06,x+.06,y-t-.02,y-t+.10,z+.95,z+1.07,'lack',srgb('#234e7c'),bev=.012);b.box(x-.07,x+.07,y-t-.045,y-t-.02,z+.97,z+1.08,'metall_matt',AL,bev=.004);b.rohr((x,y-t-.14,z+.99),(x,y-t,z+.99),.014,'metall',AL,8);b.rohr((x-.09,y-t-.13,z+.99),(x+.09,y-t-.13,z+.99),.006,'metall',AL,5)
    for k in range(int((x1-x0)*3)):
        px=r.uniform(x0+.6,x1-.1);py=y-r.uniform(.08,t-.12);a=r.randrange(5)
        if a==0:b.dreh([(.045,0),(.045,.14),(.02,.17),(.015,.20),(0,.20)],'lack',FARB[r.randrange(8)],12,(px,py,z+.90))
        elif a==1:b.cbox(px,py,z+.90,.16,.10,.09,'kunststoff',FARB[r.randrange(8)],bev=.008)
        elif a==2:zyl(b,px,py,z+.90)
        elif a==3:b.dreh([(.055,0),(.055,.10),(.05,.10),(.05,.02),(0,.02)],'metall',AL,14,(px,py,z+.90))
        else:b.rohr((px-.09,py,z+.91),(px+.09,py+.03,z+.91),.009,'chrom',None,6)
def zyl(b,x,y,z,s=1.,c=AL):
    """Zylinder mit Kuehlrippen, Kolben daneben"""
    b.rohr((x,y,z),(x,y,z+.12*s),.034*s,'metall_matt',c,12)
    for i in range(6):b.cbox(x,y,z+(.012+i*.018)*s,.115*s,.115*s,.006*s,'metall_matt',c)
def kolben(b,x,y,z,s=1.):b.dreh([(.0,0),(.05,0),(.05,.055),(.047,.058),(.047,.064),(.05,.066),(.05,.072),(.047,.075),(.047,.080),(.05,.082),(.05,.10),(.03,.112),(0,.114)],'metall',(.78,.79,.8),20,(x,y,z)) if s==1 else b.dreh([(q*s,h*s) for q,h in((.05,0),(.05,.055),(.047,.058),(.047,.064),(.05,.066),(.05,.10),(.03,.112),(0,.114))],'metall',(.78,.79,.8),24,(x,y,z))
def regal(b,x0,x1,y,z,h=2.,t=.42,seed=2,n=4,c=srgb('#6e757a'),art='teile'):
    r=random.Random(seed)
    for x in(x0,x1):
        for q in(y-.02,y-t+.02):b.box(x-.02,x+.02,q-.02,q+.02,z,z+h,'metall_matt',c)
    for k in range(n):
        zz=z+.12+k*(h-.2)/(n-1);b.box(x0,x1,y-t,y,zz-.025,zz,'metall_matt',c);x=x0+.06
        while x<x1-.12:
            w=r.uniform(.12,.30);w=min(w,x1-x-.02);a=r.randrange(6);hh=min((h-.2)/(n-1)-.08,r.uniform(.14,.30))
            if a<3:b.cbox(x+w/2,y-t/2,zz,w-.02,t*.75,hh,'kunststoff' if a else 'stoff',FARB[r.randrange(8)] if a else srgb('#b08a5c'),bev=.008 if a==1 else 0)
            elif a==3:zyl(b,x+w/2,y-t*.55,zz)
            elif a==4:b.dreh([(.05,0),(.05,.16),(.02,.19),(.0,.2)],'lack',FARB[r.randrange(8)],12,(x+w/2,y-t*.6,zz))
            else:b.dreh([(.035,0),(.075,.01),(.085,.05),(.075,.09),(.035,.10)],'metall_matt',AL,16,(x+w/2,y-t*.6,zz))
            x+=w+.02
def buehne(b,x,y,z,rz=0,h=.55,moped=None,c=srgb('#2b2f33')):
    """Motorrad-Hebebuehne"""
    with b.at(T(x,y,z,rz)):
        b.box(-.5,1.75,-.32,.32,h-.06,h,'lack',c,bev=.01);b.box(-.45,1.7,-.27,.27,h,h+.006,'terrazzo',srgb('#5a5d60')) if 0 else None;b.box(-.55,1.8,-.36,.36,.0,.06,'lack',c)
        for s in(-1,1):b.zug([V(-.3,s*.24,.06),V(1.4,s*.24,h-.08)],.025,'lack',OR,6);b.zug([V(1.4,s*.28,.06),V(-.3,s*.28,h-.08)],.025,'lack',OR,6)
        b.rohr((.2,0,.10),(.9,0,h-.14),.03,'metall',AL,10);b.poly([(1.75,-.3,h),(2.35,-.3,.0+.02),(2.35,.3,.02),(1.75,.3,h)],'metall_matt',AL) if 0 else None;b.box(1.6,1.72,-.05,.05,h,h+.32,'lack',OR,bev=.01)
        if moped:moped(b,T(.05,0,h+.004))
def lichterkette(b,p0,p1,n=12,durch=.35,farbe='#ffb861'):
    p0=np.asarray(p0,float);p1=np.asarray(p1,float);P=[p0+(p1-p0)*t-V(0,0,durch*4*t*(1-t)) for t in np.linspace(0,1,n*2+1)];b.zug(P,.006,'gummi',GU,4,deckel=False)
    for i in range(1,len(P),2):b.rohr(P[i],P[i]-V(0,0,.05),.012,'gummi',GU,6,deckel=False);b.dreh([(.0,-.045),(.022,-.03),(.027,-.005),(.012,.03)],'leucht_warm',srgb(farbe),8,P[i]-V(0,0,.075))
def resonanz(b,p,L=.95,c=None,rz=0,ry=0,mat='chrom',s=1.):
    """Resonanzauspuff laengs +X"""
    with b.at(T(*p,rz,0,ry,s)):
        q=[(0,.014),(.12,.016),(.32,.045),(.42,.055),(.56,.055),(.74,.018),(.78,.014),(.80,.030),(.98,.030),(1.0,.012)]
        for (x0,r0),(x1,r1) in zip(q[:-1],q[1:]):b.rohr((x0*L,0,0),(x1*L,0,0),r0,mat,c,14,r1,deckel=False)
        b.zug([V(0,0,0),V(-.06,0,.01),V(-.11,0,.06),V(-.12,0,.12)],.014,mat,c,8)
def drehstuhl(b,x,y,z,c=RT):b.dreh([(.17,.44),(.18,.46),(.175,.50),(.14,.52),(0,.52)],'leder',c,18,(x,y,z));b.rohr((x,y,z+.08),(x,y,z+.44),.022,'chrom',None,8);[b.rohr((x,y,z+.09),(x+.24*math.cos(a),y+.24*math.sin(a),z+.05),.014,'chrom',None,6) for a in np.arange(5)*1.2566]
def kasten(b,x,y,z,rz=0,c=RT):
    with b.at(T(x,y,z,rz)):
        b.cbox(0,0,.10,.68,.45,.82,'lack',c,bev=.012);b.cbox(0,0,.92,.70,.47,.03,'gummi',GU,bev=.006)
        for k in range(6):b.box(-.31,.31,-.238,-.225,.14+k*.125,.25+k*.125,'lack',c,bev=.004);b.rohr((-.25,-.245,.235+k*.125),(.25,-.245,.235+k*.125),.008,'chrom',None,6)
        for q in((-.28,-.17),(.28,-.17),(-.28,.17),(.28,.17)):b.rohr((q[0]-.02,q[1],.05),(q[0]+.02,q[1],.05),.05,'gummi',GU,12)
def rolltor(b,x0,x1,H,y,offen,c,mat='tor'):
    """Rolltor mit Kasten und Schienen; offen 0..1"""
    b.box(x0-.12,x1+.12,y-.05,y+.32,H,H+.38,'lack',c,bev=.02)
    for x in(x0,x1):b.box(x-.04,x+.04,y,y+.10,0,H,'lack_matt',ANT)
    z0=H*offen;n=int((H-z0)/.10)
    for i in range(n):b.box(x0+.03,x1-.03,y+.03,y+.06,z0+i*.10+.004,z0+(i+1)*.10-.002,'lack',c,ohne='Y')
    b.box(x0+.03,x1-.03,y+.015,y+.075,z0-.05,z0+.01,'lack_matt',ANT)
def lochwand(b,x,y0,y1,H,F,n,mat,c):
    """Innenwand bei x mit Fensterloechern F=[(y,z,w,h)]; n=+1/-1 Blickrichtung"""
    def q(a,e,u,o):
        P=[(x,a,u),(x,e,u),(x,e,o),(x,a,o)]
        if e-a>.005 and o-u>.005:b.poly(P if n>0 else P[::-1],mat,c)
    y=y0
    for m,z,w,h in sorted(F):q(y,m-w/2,0,H);q(m-w/2,m+w/2,0,z);q(m-w/2,m+w/2,z+h,H);y=m+w/2
    q(y,y1,0,H)
def haendler():
    d=np.array([.8827,-.4699]);P0=np.array([-248.,1254.3]);FL=P0+np.array([d[1],-d[0]])*10.0;y0=18.32;b=Bau((float(FL[0]),y0,float(FL[1])));r=random.Random(21)
    M=frame((0,0,0),(d[0],-d[1],0));L,T_,H=11.4,7.6,3.55;X1=6.1
    with b.at(M):
        # ---- Boden: Hof
        HOF=Polygon([(-1.6,.0),(-1.6,-7.35),(18.8,-7.35),(18.8,-2.4),(16.5,3.2),(L,3.2),(L,0)]);gz=lambda x,y:b.boden((x,y))
        def hz(x,y):
            t=np.clip(-y/7.3,0,1);ta=t*t*(3-2*t);k=max(0.,x-L)/7.;return max(-.02*(1-ta)+(gz(x,-7.35)+.03)*ta,gz(x,y)+.035)
        belag(b,HOF,'pflaster',hz,srgb('#8f8a82'),0,1.0,kante=.5,ck=srgb('#777'+'777'))
        b.frei(HOF.union(sbox(-1.6,-.5,L+.6,T_+1.)).buffer(1.,join_style=2))
        with b.at(None,'kol_concrete'):belag(b,HOF,'k',hz,raster=2.,kante=.5)
        bord(b,[(18.8,-7.35),(18.8,-2.4),(16.5,3.2),(L,3.2)],hz)
        # ---- Halle: Sockel Klinker, darueber Putz; links Schaufenster+Tuer, rechts Rolltor offen
        F=[dict(u=.55+2.15,z=.45,w=4.3-1.15,h=2.35),dict(u=5.05,z=.0,w=1.05,h=2.8),dict(u=8.65,z=.0,w=3.9,h=2.9)]
        F[0]['u']=.55+(3.15)/2
        b.wand([(0,-1.6),(L,-1.6),(L,H+.65),(0,H+.65)],[ring(f) for f in F],'putz',.26,'putz',CR);b.box(-.02,L+.02,-.035,.0,-1.6,.42,'ziegel',srgb('#8c4a38'),ohne='Yz') if 0 else [b.box(a,e,-.035,.0,-1.6,.42,'ziegel',srgb('#9a5340'),ohne='Yz') for a,e in((-.035,4.5),(5.6,6.68),(10.62,L+.035))]
        b.box(0,L,.0,.26,H+.6,H+.65,'metall_matt',ANT);b.box(-.06,L+.06,-.08,.30,H+.64,H+.72,'metall_matt',ANT,bev=.01)
        for p,q,W_ in(((L,0),(L,T_),T_),((L,T_),(0,T_),L),((0,T_),(0,0),T_)):
            with b.at(frame((*p,0),(q[0]-p[0],q[1]-p[1],0))):
                f=[dict(u=W_*.5,z=1.5,w=1.6,h=1.0)];zh=(H+.65,H+.12) if p==(L,0) else (H+.12,H+.65) if p==(0,T_) else (H+.12,H+.12);b.wand([(0,-2.),(W_,-2.),(W_,zh[1]),(0,zh[0])],[ring(q_) for q_ in f],'putz',.22,'putz',CR);b.box(-.0,W_,-.035,0,-2.,.42,'ziegel',srgb('#9a5340'),ohne='Yz')
                for q_ in f:R_=ring(q_);rahmen(b,off(R_,-.05),.05,.12,.06,'lack',srgb('#e9e6dc'));b.box(q_['u']-.025,q_['u']+.025,.12,.18,q_['z'],q_['z']+q_['h'],'lack',srgb('#e9e6dc'));scheibe(b,R_,.17,r)
        b.poly([(-.0,.26,H+.55),(L,.26,H+.55),(L,T_+.3,H+.05),(0,T_+.3,H+.05)],'trapez',srgb('#5b5f62'));rinne(b,(L,T_+.36,H+.03),(0,T_+.36,H+.03),fall=((.97,-1.,.3),))
        # Schaufenster + Tuer
        verglasung(b,.55,3.70,.45,2.80,.12,1.6,(),srgb('#efe6d0'),.07,.08);b.box(.45,3.80,-.10,.14,.38,.45,'sandstein',srgb('#b9a88c'),bev=.01)
        with b.at(T(5.05,.12,0)):
            b.box(-.52,-.44,0,.07,0,2.8,'lack',MG);b.box(.44,.52,0,.07,0,2.8,'lack',MG);b.box(-.52,.52,0,.07,2.12,2.2,'lack',MG);b.box(-.52,.52,0,.07,2.73,2.8,'lack',MG);b.box(-.44,.44,.01,.06,.02,.85,'lack',MG,bev=.01);b.box(-.44,.44,.01,.06,2.02,2.12,'lack',MG)
            for s in(-1,1):b.box(s*.40-.04,s*.40+.04,.01,.06,.85,2.02,'lack',MG)
            b.poly([(-.36,.035,.85),(.36,.035,.85),(.36,.035,2.02),(-.36,.035,2.02)],'glas_klar');b.poly([(-.44,.035,2.2),(.44,.035,2.2),(.44,.035,2.73),(-.44,.035,2.73)],'glas_klar');b.zug(rund([V(.36,0,.95),V(.36,-.06,.95),V(.36,-.06,1.35),V(.36,0,1.35)],.03,3),.011,'chrom',None,6);tafel(b,'hd_offen',-.17,.17,1.42,1.63,.028,'schilder_an')
        rolltor(b,6.7,10.6,2.9,-.04 if 0 else .0,.985,MG)
        # Beschriftung: beleuchteter Traeger mit Buchstaben
        b.box(.35,L-.35,-.10,.0,H-.28,H+.48,'lack_matt',srgb('#2a2622'),bev=.01);b.text('ZWEIRAD-HÄNDLER',.44,'leucht_nacht',srgb('#fff0cf'),.06,'Inter-ExtraBold',x=L/2,y=-.12,z=H-.14,seite='lack',cs=RT) if 0 else b.text('ZWEIRAD-HÄNDLER',.44,'leucht_nacht',srgb('#ffe9c0'),.05,'Inter-ExtraBold',x=L/2,y=-.12,z=H-.12)
        for x in(1.4,4.2,7.2,10.):                                       # Schwanenhals-Leuchten
            b.zug(rund([V(x,-.05,H+.55),V(x,-.05,H+.95),V(x,-.75,H+.95),V(x,-.75,H+.78)],.16,5),.014,'lack',MG,6);b.dreh([(.17,-.12),(.15,-.05),(.05,.0),(.03,.04)],'lack',MG,18,(x,-.75,H+.76));b.dreh([(.0,-.10),(.05,-.085),(.055,-.05)],'leucht_warm',srgb('#ffc983'),10,(x,-.75,H+.76))
        for x in(2.8,8.6):b.licht((x,-1.0,H+.5),'#ffc37a',11,5.,'spot',(x,-1.6,0),62,'strahler',schatten=x>5)
        # Markise ueber dem Schaufenster
        for i in range(12):
            a=.40+i*.29;c=RT if i%2==0 else CR;b.poly([(a,-.03,3.12),(a,-1.05,2.72),(a+.29,-1.05,2.72),(a+.29,-.03,3.12)][::-1],'stoff_d',c);b.poly([(a,-1.05,2.52),(a+.29,-1.05,2.52),(a+.29,-1.05,2.72),(a,-1.05,2.72)],'stoff_d',c)
        for x in(.42,3.86):b.zug([V(x,-.02,2.75),V(x,-1.03,2.71)],.012,'lack',srgb('#e9e6dc'),6)
        tafelb(b,'hd_ankauf',.80,1.55,6.14,-.02);tafelb(b,'hd_verkauf',.86,2.16,6.14,-.02) if 0 else None;tafelb(b,'hd_hinweis',.62,1.75,11.0,-.02)
        # ---- Innenraum Laden (links) und Werkstatt (rechts)
        with b.at(None,'innen'):
            for x0,x1,bm,bc in((.0,X1,'fliesen',srgb('#b9b2a2')),(X1,L,'beton',srgb('#8e8f8d'))):
                b.poly([(x0,.26,.005),(x1,.26,.005),(x1,T_-.22,.005),(x0,T_-.22,.005)],bm,bc);b.poly([(x0,T_-.22,0),(x1,T_-.22,0),(x1,T_-.22,H),(x0,T_-.22,H)],'putz',srgb('#e7dfcc') if x0==0 else srgb('#cfcfc7'));b.poly([(x0,.26,3.3),(x0,T_-.22,3.3),(x1,T_-.22,3.3),(x1,.26,3.3)],'holz_lamelle' if x0==0 else 'putz',HO if x0==0 else srgb('#b9b9b2'))
                xa=x0+.24 if x0==0 else x0+.02;xe=x1-.24 if x1==L else x1-.02
                if x0==0:lochwand(b,xa,.26,T_-.22,H,[],1,'putz',srgb('#8fb0a0'))
                if x1==L:lochwand(b,xe,.26,T_-.22,H,[(T_*.5,1.5,1.6,1.)],-1,'putz',srgb('#cfcfc7'))
            # Offener Durchblick: Holztraeger auf Stuetzen, halbhohe Theke trennt Laden und Werkstatt
            b.box(X1-.11,X1+.11,.26,T_-.22,3.02,3.3,'holz',HO,bev=.012);b.box(X1-.07,X1+.07,.30,5.2,0,.98,'holz',srgb('#8a5c36'),bev=.008);b.box(X1-.17,X1+.17,.27,5.28,.98,1.03,'holz_glatt',srgb('#5b3a20'),bev=.01)
            for y in(.40,2.8,5.2):b.box(X1-.08,X1+.08,y-.08,y+.08,0,3.02,'holz_glatt',srgb('#9a6a40'),bev=.012)
            for y,c in((1.2,RT),(1.75,MG),(3.6,SW_)):helm(b,X1,y,1.15,c,-60+y*25)
            # Ausstellung im Laden: 2 Mopeds auf Podest
            b.box(.35,3.9,.55,2.45,0,.14,'holz_glatt',srgb('#6d4a2c'),bev=.01);moped_k(b,T(.95,1.05,.14,8),srgb('#7fa7a0'),srgb('#5b3520'),'kz_moped');moped_s(b,T(1.9,1.95,.14,14),srgb('#c4581e'),SW_,None,True,'kz_moped')
            for x,y,n in((1.7,.62,'hd_preis1'),(3.4,1.45,'hd_preis2')):
                with b.at(T(x,y,.14,12)):b.rohr((0,.02,0),(0,.02,.45),.008,'chrom',None,6);tafelb(b,n,.34,.42,0,0,'schilder_licht')
            b.box(3.6,5.6,4.9,5.5,0,1.02,'holz',srgb('#8a5c36'),bev=.01);b.box(3.5,5.7,4.8,5.6,1.02,1.07,'holz_glatt',srgb('#5b3a20'),bev=.01);b.cbox(4.1,5.15,1.07,.34,.3,.16,'kunststoff',srgb('#2a2c2e'),bev=.02);b.cbox(5.1,5.1,1.07,.12,.12,.2,'glas_fern') if 0 else b.dreh([(.05,0),(.06,.12),(.05,.16)],'lack',RT,14,(5.1,5.1,1.07))
            regal(b,.3,3.0,T_-.25,0,2.5,.40,5,5,srgb('#8a5c36'));regal(b,3.3,5.9,T_-.25,0,2.5,.36,7,5,srgb('#8a5c36'))
            for i in range(5):                                           # Helme an der linken Wand
                for k in range(2):helm(b,.42,3.+i*.42,1.36+k*.5,FARB[(i*3+k)%8],-12+i*6);b.box(.24,.42,3.+i*.42-.12,3.+i*.42+.12,1.22+k*.5,1.24+k*.5,'holz_glatt',HO)
            for x,y in((1.6,1.6),(3.2,3.6),(4.8,4.6)):pendel(b,x,y,3.3,2.45,MG,.19)
            b.licht((1.8,1.5,2.35),'#ffc98a',7,3.2,name='laden',tag=.7);b.licht((4.2,3.6,2.5),'#ffc98a',8,3.,name='laden',tag=.7)
            # Werkstatt
            werkbank(b,X1+.3,L-1.3,T_-.24,0,3)
            with b.at(T(0,T_-.235,0)):tafel(b,'ws_wand',X1+.55,X1+3.15,1.15,2.36,-.01)
            regal(b,L-1.15,L-.12,T_-.25,0,2.3,.42,9,5);buehne(b,7.9,3.1,0,10,.62,lambda b,M:moped_s(b,M,srgb('#2f6f9e'),SW_,None,False));kasten(b,10.6,2.9,0,-70,RT);drehstuhl(b,7.6,1.7,0,RT);reifen(b,10.9,4.6,0,6);reifen(b,10.35,4.9,0,4,seed=3)
            for i in range(4):b.dreh([(.17,-.02),(.19,0),(.17,.02)],'gummi',GU,20,(0,0,0)) if 0 else None
            for i in range(3):                                           # Raeder an der Wand
                with b.at(T(L-.29,1.7+i*.72,2.86,90)):rad(b,0,.285,.06);
            for q in(1.9,4.6):b.box(7.0,10.3,q-.05,q+.05,3.2,3.26,'leucht',srgb('#fff1d6'))
            b.licht((8.6,2.6,2.95),'#ffe2b4',9,4.2,name='werkstatt',tag=.8);b.licht((8.6,5.6,2.6),'#ffd9a0',7,2.4,name='werkstatt',tag=.8)
        b.poly([(6.7,-.03,.006),(10.6,-.03,.006),(10.6,.30,.006),(6.7,.30,.006)],'beton',srgb('#8e8f8d'))      # Torschwelle
        with b.at(None,'fern'):b.poly([(6.74,.5,0),(10.56,.5,0),(10.56,.5,2.9),(6.74,.5,2.9)],'glas_fern')
        # ---- Hof: Mopeds in Reihe, Faesser, Reifen, Zapfsaeule, Bank, Lichterkette
        for i,(a,c) in enumerate((('s',0),('k',1),('s',2),('k',7),('s',4),('s',3))):
            x=12.1+i*1.02;y=-1.6+.25*i*0;z=hz(x,y-.6);f=moped_s if a=='s' else moped_k
            with b.at(None,'haupt' if i<2 else 'nah'):f(b,T(x,y,z,-68),FARB[c],kz='kz_moped') if a=='k' else f(b,T(x,y,z,-68),FARB[c],kz='kz_moped')
        zylkol(b,14.8,-2.,.0,.3,1.) if 0 else kol(b,11.9,17.9,-3.2,-1.2,-.3,1.)
        fass(b,6.15,-.55,hz(6.15,-.55),w=20);fass(b,5.95-.0,-1.15,hz(6,-1.15),srgb('#2c5f94'),'hd_oel',-10) if 0 else None;reifen(b,11.25,-.55,hz(11.25,-.55),7,seed=8)
        with b.at(T(-.9,-2.4,hz(-.9,-2.4),90)):                           # Nostalgie-Zapfsaeule "Gemisch"
            b.box(-.24,.24,-.17,.17,0,.10,'beton');loft(b,[[(x*k,y*k,z) for x,y in((-.22,-.15),(.22,-.15),(.22,.15),(-.22,.15))] for z,k in((.10,1.),(1.15,1.),(1.20,.92))],'lack',RT,weich=False);loft(b,[[(x*k,y,z) for x,y in((-.22,-.15),(.22,-.15),(.22,.15),(-.22,.15))] for z,k in((1.20,.9),(1.72,.9))],'lack',CR,weich=False)
            for s in(-1,1):
                with b.at(T(0,-.152 if s<0 else .152,1.48,0 if s<0 else 180,90)):b.dreh([(.0,.0),(.145,.0),(.15,.012),(.13,.014)][1:],'chrom',None,22);b.poly([(.14*math.cos(t),.14*math.sin(t),.004) for t in np.linspace(0,6.283,21)[:-1]],'leucht_nacht',srgb('#fff3d2'));b.rohr((0,0,.012),(.05,.10,.012),.005,'lack',RT,4)
            b.dreh([(.05,1.72),(.09,1.75),(.14,1.84),(.15,1.92),(.12,2.02),(.05,2.07),(0,2.08)],'leucht_nacht',srgb('#ffe9b8'),20);b.zug(rund([V(.23,0,1.0),V(.34,0,1.0),V(.36,.05,.3),V(.30,.1,.25),V(.28,.05,1.1)],.08,4),.014,'gummi',GU,6);b.text('GEMISCH',.055,'lack',CR,.006,x=0,y=-.151,z=.95)
        zylkol(b,-.9,-2.4,0,.28,1.8)
        for x in(1.2,2.9):                                               # Blumenkuebel aus Reifen
            reifen(b,x,-1.45,hz(x,-1.45),2,.33,.13,4);busch(b,x,-1.45,hz(x,-1.45)+.42,.30,r,'bluete')
        with b.at(T(4.45-.4,-.42,hz(4.,-.42))):[b.box(-.62,.62,-.18+k*.12,-.08+k*.12,.42,.455,'holz_glatt',MG,bev=.006) for k in range(3)];[b.box(-.62,.62,.18,.205,.55+k*.12,.64+k*.12,'holz_glatt',MG,bev=.006) for k in range(2)];[b.zug(rund([V(s*.5,-.2,0),V(s*.5,-.2,.42),V(s*.5,.17,.42),V(s*.5,.21,.82)],.05,3),.014,'lack',ANT,6) for s in(-1,1)];[b.rohr((s*.5,.17,0),(s*.5,.17,.42),.014,'lack',ANT,6) for s in(-1,1)]
        for x,y,h in((18.5,-6.9,3.4),(12.0,-7.0,3.4),(-1.3,-6.9,3.4)):b.rohr((x,y,hz(x,y)-.2),(x,y,hz(x,y)+h),.045,'holz_alt',HO,8)
        A=lambda x,y:V(x,y,hz(x,y)+3.35);lichterkette(b,A(-1.3,-6.9),V(1.4,-.1,H+.3),12);lichterkette(b,A(12.,-7.),V(L-.3,-.1,H+.3),12);lichterkette(b,A(-1.3,-6.9),A(12.,-7.),22,.6);lichterkette(b,A(12.,-7.),A(18.5,-6.9),12,.4)
        b.licht((5.,-5.6,2.7),'#ffc98c',12,1.3,name='kette');b.licht((14.8,-4.8,2.7),'#ffc98c',12,1.6,name='kette')
        with b.at(T(12.6,-6.95,hz(12.6,-6.95),-6)):                      # Aufsteller an der Strasse
            for s in(-1,1):
                with b.at(T(0,s*.16,0,0 if s<0 else 180,-9 if s<0 else -9)):b.box(-.36,.36,0,.03,.05,1.1,'holz_glatt',srgb('#5b3a20'),bev=.006);tafel(b,'hd_ankauf',-.34,.34,.68,1.0,-.004);tafel(b,'hd_verkauf',-.34,.34,.42,.65,-.004)
        # Hecke zum Nachbarn, Baumwollgras
        with b.at(None,'nah'):hecke(b,[(-2.05,1.),(-2.05,-6.8)],.6,1.25,lambda x,y:gz(x,y))
        # Hebebock mit Motor draussen
        with b.at(T(10.4+.9,-3.6,hz(11.3,-3.6),30),'nah'):b.cbox(0,0,0,.6,.45,.42,'holz_alt',HO);motor(b,.0,.53);b.cbox(.5,.1,0,.3,.25,.2,'lack',RT,bev=.01)
        with b.at(None,'kol'):b.prisma([(0,0),(X1+.5,0),(X1+.5,.4),(X1+.5,T_),(0,T_)],-1.5,H+.6,'k',oben='k');b.box(10.6,L,0,T_,-1.5,H+.6,'k');b.box(X1+.4,L,T_-.9,T_,-1.5,H+.6,'k');b.box(X1+.4,L,0,T_,2.9,H+.6,'k');b.box(7.2,9.9,2.4,3.7,0,1.5,'k')
        with b.at(None,'kol_concrete'):b.poly([(X1+.4,-.05,.0),(L,-.05,.0),(L,T_,.0),(X1+.4,T_,.0)],'k')
        fass(b,7.0-.55+.0,-.0-.0+6.6,0) if 0 else None
        b.extra['sonde']=None if 0 else b.extra.get('sonde');b.spot('haendler',(8.6,-3.2,hz(8.6,-3.2)),(0,1));b.spot('haendler_2',(3.4,-3.4,hz(3.4,-3.4)),(0,1));b.spot('haendler_innen',(8.7,1.5,.0),(0,1))
    if b.extra.get('sonde') is None:b.extra.pop('sonde',None)
    return schreibe(b,'haendler')
def pruefstand(b,M,moped=None):
    """Rollenpruefstand mit Monitor"""
    with b.at(M):
        b.box(-.75,2.05,-.55,.55,0,.16,'lack',srgb('#24272b'),bev=.012);b.box(-.30,.30,-.30,.30,.155,.165,'lack_matt',GU)
        b.rohr((-.0,-.26,.06),(-.0,.26,.06),.155,'metall',AL,28)
        for s in(-1,1):b.box(-.74,2.04,s*.52-.03,s*.52+.03,.155,.172,'lack',OR)
        for i in range(14):b.box(.45+i*.105,.50+i*.105,-.48,.48,.16,.166,'metall_matt',AL)
        b.box(1.5,1.62,-.10,.10,.16,.75,'lack',OR,bev=.01)
        for s in(-1,1):b.zug([V(.62,s*.50,.17),V(.55,s*.16,.62)],.012,'lack',OR,5)
        if moped:moped(b,T(.0,0,.18))
        with b.at(T(2.35,.95,0,-60)):b.cbox(0,0,0,.5,.4,.95,'lack',srgb('#24272b'),bev=.015);b.box(-.42,.42,-.03,.03,1.12,1.66,'lack',srgb('#101214'),bev=.012);b.box(-.39,.39,-.034,-.03,1.15,1.63,'leucht',srgb('#0b1d2b'));b.zug([V(-.36+.72*t,-.04,1.2+.36*math.exp(-((t-.68)/.24)**2)) for t in np.linspace(0,1,24)],.006,'leucht',srgb('#ff7a1a'),4);b.zug([V(-.36+.72*t,-.04,1.2+.24*math.exp(-((t-.52)/.32)**2)) for t in np.linspace(0,1,24)],.005,'leucht',srgb('#49c8ff'),4);b.cbox(0,-.05,.95,.42,.18,.025,'kunststoff',GU);b.rohr((0,0,.95),(0,0,1.14),.02,'lack',ANT,8)
        with b.at(T(-1.45,.0,0,0)):                                      # Geblaese
            with b.at(T(3.75,0,.62,0,0,90)):b.dreh([(.36,-.12),(.38,-.10),(.38,.10),(.36,.12)],'lack',OR,24);[b.rohr((0,0,.11),(.36*math.cos(a),.36*math.sin(a),.11),.006,'chrom',None,4) for a in np.linspace(0,6.283,17)[:-1]];[b.poly([(0.05*math.cos(a),.05*math.sin(a),-.03),(.33*math.cos(a-.2),.33*math.sin(a-.2),-.05),(.33*math.cos(a+.25),.33*math.sin(a+.25),.04)],'lack_matt',GU) for a in np.linspace(0,6.283,7)[:-1]]
            for s in(-1,1):b.zug([V(3.75,s*.38,.62),V(3.75,s*.38,.05),V(3.45,s*.38,.03)],.018,'lack',ANT,6)
def schmiede():
    q=np.array([.547,.837]);FM=np.array([-81.2,343.6]);d=-q;FL=FM-d*8.;y0=28.62;b=Bau((float(FL[0]),y0,float(FL[1])));r=random.Random(33);M=frame((0,0,0),(d[0],-d[1],0));L,T_,H=16.,10.5,4.9;DU=srgb('#2b2e32')
    with b.at(M):
        gz=lambda x,y:b.boden((x,y));Yv=-9.6
        def hz(x,y):t=np.clip((-y-1.5)/(-Yv-1.5),0,1);t=t*t*(3-2*t);return max(-.02*(1-t)+(gz(x,Yv)+.07)*t,gz(x,y)+.075) if y>Yv else gz(x,y)+.075
        HOF=Polygon([(-2.,0),(-2.,-8.),(1.5,Yv-1.2),(14.5,Yv-1.2),(19.5,-8.),(19.5,1.5),(L,1.5),(L,0)]);belag(b,HOF,'asphalt',hz,None,0,1.,kante=.6);bord(b,[(19.5,-8.),(19.5,1.5),(L,1.5)],hz);bord(b,[(-2.,0),(-2.,-8.)],hz)
        b.frei(HOF.union(sbox(-1.,-.5,L+1.,T_+1.)).buffer(1.,join_style=2))
        with b.at(None,'kol_asphalt'):belag(b,HOF,'k',hz,raster=2.,kante=.6)
        T1=(1.0,5.6);T2=(6.5,11.1);TH=3.7;F=[dict(u=sum(T1)/2,z=0,w=T1[1]-T1[0],h=TH),dict(u=sum(T2)/2,z=0,w=T2[1]-T2[0],h=TH),dict(u=12.55,z=0,w=1.1,h=2.3),dict(u=14.5,z=.9,w=2.0,h=1.9)]
        b.wand([(0,.0),(L,.0),(L,H+.6),(0,H+.6)],[ring(f) for f in F],'trapez',.3,'lack_matt',DU,ANT);b.box(-.05,L+.05,-.02,.3,-2.6,-.0,'betonwand');
        for a,e in((0,T1[0]),(T1[1],T2[0]),(T2[1],12.),(13.1,L)):b.box(a-.03 if a==0 else a,e+.03 if e==L else e,-.06,.0,0,.62,'betonwand',ohne='Yz')
        b.box(-.10,L+.10,-.12,.35,H+.56,H+.72,'lack_matt',ANT,bev=.01)
        for p,q_,W_ in(((L,0),(L,T_),T_),((L,T_),(0,T_),L),((0,T_),(0,0),T_)):
            with b.at(frame((*p,0),(q_[0]-p[0],q_[1]-p[1],0))):
                f=[dict(u=W_*k,z=2.6,w=2.4,h=1.) for k in((.3,.7) if W_>11 else (.5,))];zh=(H+.6,H-.2) if p==(L,0) else (H-.2,H+.6) if p==(0,T_) else (H-.2,H-.2);b.wand([(0,0),(W_,0),(W_,zh[1]),(0,zh[0])],[ring(v) for v in f],'trapez',.2,'lack_matt',DU,ANT);b.box(0,W_,-.06,.0,-3.4,.62,'betonwand',ohne='Yz')
                for v in f:R_=ring(v);rahmen(b,off(R_,-.05),.05,.10,.06,'lack_matt',ANT);b.box(v['u']-.03,v['u']+.03,.10,.16,v['z'],v['z']+v['h'],'lack_matt',ANT);scheibe(b,R_,.15,r)
        b.poly([(0,.3,H+.5),(L,.3,H+.5),(L,T_+.3,H-.25),(0,T_+.3,H-.25)],'trapez',srgb('#3a3e42'));rinne(b,(L,T_+.36,H-.3),(0,T_+.36,H-.3),fall=((.97,-2.6,.3),(.03,-2.6,.3)))
        # Tor 1 offen, Tor 2 halb offen
        rolltor(b,*T1,TH,.02,.985,OR);rolltor(b,*T2,TH,.02,.985,OR)
        with b.at(T(12.55,.14,0)):b.box(-.52,.52,0,.06,.0,2.28,'lack',OR,bev=.01);b.box(-.30,.30,-.004,.002,1.25,2.0,'glas_fern') if 0 else b.poly([(-.3,-.003,1.25),(.3,-.003,1.25),(.3,-.003,2.),(-.3,-.003,2.)],'glas_fern');b.zug(rund([V(.38,0,1.),V(.38,-.06,1.),V(.38,-.06,1.3),V(.38,0,1.3)],.03,3),.012,'chrom',None,6)
        verglasung(b,13.5,15.5,.9,2.8,.12,1.,(),ANT,.07,.08)
        # Schriftzug mit Emblem, Neonrahmen
        b.box(2.9,15.2,-.13,.0,H-.62,H+.42,'lack_matt',srgb('#121315'),bev=.012);b.text('2-TAKT SCHMIEDE',.66,'leucht_nacht',srgb('#ff7a24'),.06,'Inter-Black',x=9.15,y=-.15,z=H-.44)
        b.zug([V(2.98,-.16,H-.54),V(15.12,-.16,H-.54),V(15.12,-.16,H+.34),V(2.98,-.16,H+.34)],.016,'leucht_nacht',srgb('#ffd9b0'),6,zu=True)
        with b.at(T(1.55,-.16,H-.15,0)):
            with b.at(T(0,0,0,0,90)):b.dreh([(.88,-.12),(.90,-.10),(.90,.06),(.88,.08)][::1],'lack_matt',ANT,36);b.poly([(.87*math.cos(t),.87*math.sin(t),.07) for t in np.linspace(0,6.283,37)[:-1]],'lack_matt',ANT)
            tafel(b,'ws_emblem',-.80,.80,-.80,.80,-.085,'schilder_an')
        for x in(2.,6.05,11.5,14.6):b.box(x-.14,x+.14,-.42,-.16,TH+.48,TH+.60,'lack_matt',ANT,bev=.02);b.poly([(x-.11,-.40,TH+.478),(x-.11,-.18,TH+.478),(x+.11,-.18,TH+.478),(x+.11,-.40,TH+.478)],'leucht_nacht',srgb('#ffeed6'))
        for x in(3.3,8.8,14.):b.licht((x,-.6,TH+.5),'#ffdfb8',14,6.,'spot',(x,-4.,0),70,'strahler',schatten=x==8.8)
        b.licht((9.,-1.6,H+.1),'#ff7a24',11,2.2,name='neon')
        # ---- Innen: eine grosse Halle
        with b.at(None,'innen'):
            WI=srgb('#d9d8d2');X2=12.0
            b.poly([(0,.3,.004),(L,.3,.004),(L,T_-.2,.004),(0,T_-.2,.004)],'beton',srgb('#7f8283'))
            for i in range(int(4)):
                for j in range(8):
                    if (i+j)%2:b.poly([(6.6+j*.55,4.8+i*.55,.008),(7.15+j*.55,4.8+i*.55,.008),(7.15+j*.55,5.35+i*.55,.008),(6.6+j*.55,5.35+i*.55,.008)],'fliesen',srgb('#1c1d1f'))
                    else:b.poly([(6.6+j*.55,4.8+i*.55,.008),(7.15+j*.55,4.8+i*.55,.008),(7.15+j*.55,5.35+i*.55,.008),(6.6+j*.55,5.35+i*.55,.008)],'fliesen',srgb('#d8d6cf'))
            b.poly([(0,T_-.2,0),(L,T_-.2,0),(L,T_-.2,H),(0,T_-.2,H)],'putz',WI);lochwand(b,.22,.3,T_-.2,H,[(T_-T_*k,2.6,2.4,1.) for k in((.3,.7) if T_>11 else (.5,))],1,'putz',WI);b.poly([(X2,T_-.2,0),(X2,.3,0),(X2,.3,H),(X2,T_-.2,H)],'putz',srgb('#4b5258'));b.poly([(0,.3,H-.05),(0,T_-.2,H-.05),(L,T_-.2,H-.05),(L,.3,H-.05)],'trapez',srgb('#8c9094'))
            b.poly([(0,T_-.21,0),(X2,T_-.21,0),(X2,T_-.21,1.15),(0,T_-.21,1.15)],'lack',srgb('#3a4045'));b.poly([(0,T_-.212,1.15),(X2,T_-.212,1.15),(X2,T_-.212,1.24),(0,T_-.212,1.24)],'lack',OR)
            for y in(2.6,5.4,8.2):b.box(.1,L-.1,y-.09,y+.09,H-.42,H-.08,'lack_matt',ANT)
            for x in(2.2,4.6,7.6,10.):
                for y in(2.6,6.6):b.box(x-.65,x+.65,y-.05,y+.05,3.98,4.04,'leucht',srgb('#fff3df'));b.zug([V(x-.5,y,4.04),V(x-.5,y,H-.1)],.005,'metall',AL,4);b.zug([V(x+.5,y,4.04),V(x+.5,y,H-.1)],.005,'metall',AL,4)
            pruefstand(b,T(8.6,3.,0,90+180) if 0 else T(7.4,6.9-.4,0,0),lambda b,M:moped_s(b,M,srgb('#1d2530'),SW_,None,False))
            buehne(b,2.4,5.2,0,60,.75,lambda b,M:moped_k(b,M,srgb('#c4581e'),SW_));buehne(b,4.6,2.6,0,95,.25)
            werkbank(b,.3,5.6,T_-.22,0,11,.7,srgb('#3a4045'));werkbank(b,6.6,9.9,T_-.22,0,12,.7,srgb('#3a4045'))
            with b.at(T(0,T_-.218,0)):
                tafel(b,'ws_wand',.8,3.9,1.35,2.80,-.01);b.box(6.5,10.9,-.03,0,1.5,3.35,'holz',srgb('#5a4634'))
                for i in range(5):resonanz(b,(6.9+(i%2)*.15,-.12,1.75+i*.33),1.05+.08*(i%3),[None,(.85,.55,.25),None,(.5,.6,.9),None][i],0,-4,'chrom');resonanz(b,(8.75+(i%2)*.12,-.12,1.75+i*.33),1.1,[(.8,.7,.45),None,(.75,.45,.3),None,None][i],0,-4,'chrom')
                tafel(b,'ws_dyno',7.3,9.9,3.5,4.24,-.02,'schilder_an');tafel(b,'ws_regeln',4.3,5.8,1.6,2.6,-.02)
            regal(b,10.2,11.8,T_-.24,0,2.6,.5,15,5);kasten(b,1.1,3.4,0,90,OR);kasten(b,5.9,8.4,0,20,srgb('#234e7c'));drehstuhl(b,3.4,3.5,0,GU);drehstuhl(b,6.6,5.2,0,OR);reifen(b,11.4,1.2,0,8,seed=5);reifen(b,10.75,1.0,0,6,seed=6);fass(b,.55,1.1,0,srgb('#2c5f94'),'hd_oel',60);fass(b,.6,1.85,0,w=70)
            with b.at(T(.23,0,0,-90)):                                   # linke Wand: Raeder, Tanks
                for i in range(4):
                    with b.at(T(-3.4-i*.8,-.12,2.3-.285)):rad(b,0,.285,.06,sp=14)
            for i in range(5):Z=[(.985,.055,.80,.86),(.95,.105,.735,.905),(.86,.128,.70,.935),(.74,.130,.695,.930),(.62,.118,.695,.895),(.52,.09,.70,.85),(.475,.05,.72,.80)];S_=np.array([oval(x,y,u,o,14,2.7) for x,y,u,o in Z])-V(.72,0,.80);b.box(X2-.32,X2-.02,2.2+i*.72,2.8+i*.72,1.75,1.78,'holz_glatt',HO);loft(b,S_[:,:,[1,0,2]]*V(1,1,1)+V(X2-.17,2.5+i*.72,1.90),'lack',FARB[(i*3)%8])
            for i in range(3):kolben(b,10.9+i*.35,T_-.55,1.33+.42 if 0 else .0,1.) if 0 else None
            # Motor auf Staender + Kran
            with b.at(T(9.9,2.6,0,20)):[b.rohr((s*.25,t*.25,0),(s*.12,t*.12,.72),.018,'lack',OR,6) for s in(-1,1) for t in(-1,1)];b.cbox(0,0,.70,.4,.35,.03,'lack',ANT);motor(b,0,.84)
            b.zug(rund([V(6.05,.9,0),V(6.05,.9,2.0),V(6.05,2.2,2.25)],.2,5),.04,'lack',OR,8);b.box(5.75,6.35,.7,2.0,.03,.10,'lack',OR);b.zug([V(6.05,2.15,2.23),V(6.05,2.15,1.5)],.008,'metall',AL,4)
            for x,y in((2.4,3.2),(4.,7.2),(8.6,2.4),(8.8,7.4)):b.licht((x,y,3.75),'#fff0d8',9,3.6,name='halle',tag=.85)
            # Buero hinter dem Fenster
            b.poly([(L-.22,.3,0),(L-.22,T_-.2,0),(L-.22,T_-.2,H),(L-.22,.3,H)][::-1],'putz',srgb('#d7cdb8'));b.box(13.4,15.6,1.7,2.4,.72,.76,'holz_glatt',HO,bev=.005);b.box(14.1,14.8,2.0,2.05,.80,1.22,'leucht',srgb('#16364f'));regal(b,12.4,15.8,5.,0,2.4,.4,17,5,srgb('#8a5c36'));b.poly([(X2,5.02,0),(L,5.02,0),(L,5.02,H),(X2,5.02,H)],'putz',srgb('#6d7f86'));pendel(b,14.4,2.1,H-.1,2.4,OR,.18);b.licht((14.3,2.2,2.6),'#ffc98a',6,2.2,name='buero',tag=.6)
        for t in(T1,T2):b.poly([(t[0],-.07,.006),(t[1],-.07,.006),(t[1],.34,.006),(t[0],.34,.006)],'beton',srgb('#7f8283'))
        with b.at(None,'fern'):
            for t in(T1,T2):b.poly([(t[0]+.05,.55,0),(t[1]-.05,.55,0),(t[1]-.05,.55,TH),(t[0]+.05,.55,TH)],'glas_fern')
        # ---- Hof
        for x,c,f in((13.6,srgb('#1d2530'),moped_s),(14.7,srgb('#8e1f1a'),moped_k),(15.8,srgb('#d8b23a'),moped_s)):f(b,T(x,-1.75,hz(x,-1.75),-72),c,kz='kz_moped')
        kol(b,13.2,16.4,-3.,-1.3,-.3,1.);reifen(b,6.05,-.55,hz(6.05,-.55),8,seed=12);fass(b,11.55,-.55,hz(11.5,-.5),w=10);fass(b,.45,-.55,hz(.4,-.5),srgb('#8c1a16'),'hd_oel',-15)
        with b.at(T(18.,-3.,hz(18,-3.),78)):                             # Seecontainer als Teilelager
            c=srgb('#2a5c86');b.box(-3.03,3.03,-1.2,1.2,.12,2.6,'trapez',c);b.box(-3.05,3.05,-1.22,1.22,2.5,2.62,'lack',c);b.box(-3.05,3.05,-1.22,1.22,.10,.24,'lack',c)
            for sx in(-1,1):
                for sy in(-1,1):b.box(sx*3.05-.06,sx*3.05+.06,sy*1.2-.06,sy*1.2+.06,.0,2.62,'lack',c)
            for sy in(-.9,-.35,.35,.9):b.rohr((-3.12,sy,.2),(-3.12,sy,2.5),.02,'metall_matt',AL,6)
            b.text('TEILELAGER',.42,'lack',srgb('#e8e4da'),.01,'Inter-Black',x=0,y=-1.215,z=1.3);kol(b,-3.05,3.05,-1.2,1.2,-.5,2.6)
        aussentisch(b,-.8,-3.6,90,hz)
        with b.at(None,'nah'):
            bodentext(b,'P',.8,(14.7,-5.2,0),hz)
            for x in(13.2,14.2,15.2,16.2):linie(b,[(x,-1.),(x,-3.4)],.10,hz)
            pfeil(b,3.3,-5.,180 if 0 else 0,hz)
        lampe(b,-1.6,-8.2,hz(-1.6,-8.2),5.2,30,1);lampe(b,18.9,-7.6,hz(18.9,-7.6),5.2,150,1)
        with b.at(T(16.6,-8.5,gz(16.6,-8.5),0)):                         # Wegweiser an der Strasse
            for s in(-1,1):b.box(s*1.15-.05,s*1.15+.05,-.05,.05,-.4,2.7,'lack_matt',ANT)
            b.box(-1.3,1.3,-.08,.08,1.35,2.7,'lack_matt',srgb('#121315'),bev=.012)
            for s in(0,180):
                with b.at(T(0,0,0,s)):tafel(b,'ws_emblem',-1.2,-.05,1.45,2.6,-.084,'schilder_licht');b.text('2-TAKT',.24,'leucht_nacht',srgb('#ff7a24'),.02,'Inter-Black',x=.6,y=-.08,z=2.1);b.text('SCHMIEDE',.17,'leucht_nacht',srgb('#ffe9d0'),.02,'Inter-Black',x=.6,y=-.08,z=1.72)
            kol(b,-1.3,1.3,-.1,.1,-.5,2.7)
        with b.at(None,'kol'):b.box(0,T1[0],0,T_,-2,H,'k');b.box(T1[1],T2[0],0,.4,-2,H,'k');b.box(T2[1],L,0,T_,-2,H,'k');b.box(0,L,T_-1.,T_,-2,H,'k');b.box(0,L,0,T_,TH,H+.6,'k');b.box(7.,9.4,6.,7.1,0,1.2,'k');b.box(1.6,3.8,4.6,6.6,0,1.4,'k')
        with b.at(None,'kol_concrete'):b.poly([(0,-.05,0),(L,-.05,0),(L,T_,0),(0,T_,0)],'k')
        b.spot('werkstatt',(8.8,-3.4,hz(8.8,-3.4)),(0,1));b.spot('werkstatt_innen',(9.6,1.8,.0),(0,1));b.spot('schmiede',(3.3,-4.2,hz(3.3,-4.2)),(0,1))
    return schreibe(b,'schmiede')
if __name__=='__main__':
    import sys
    for n in sys.argv[1:] or('haendler',):globals()[n]()
