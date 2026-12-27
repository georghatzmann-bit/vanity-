"""Marktplatz und Brunnen, Bibelgarten, Ladenschilder an echten Hauswaenden, JVA-Mauer."""
from wz_alt import *
from wz_schilder import LADEN
B_ST=srgb('#a8806e');ST2=srgb('#b9a18c')
def wasserspiegel(b,P,z,bew=0.):b.poly([(*p,z) for p in P],'wasser',(0,bew,0))
def strahl(b,p,d,l,h,r=.014,n=9):
    """Wasserstrahl: Wurfparabel als schmales Rohr"""
    p=np.asarray(p,float);d=unit(d);T0=[p+V(d[0]*l*t,d[1]*l*t,-h*t*t) for t in np.linspace(0,1,n)]
    pf=np.array(T0);tg=np.gradient(pf,axis=0);m=6;A=[];N=[];U=[];F=[];L=0
    for i,q in enumerate(pf):
        t=unit(tg[i]);a=unit(np.cross(t,(0,0,1)));c=np.cross(t,a);k=r*(1-.25*i/n)
        if i:L+=np.linalg.norm(pf[i]-pf[i-1])
        for j in range(m+1):w=2*math.pi*j/m;e=a*math.cos(w)+c*math.sin(w);A.append(q+e*k);N.append(e);U.append((j/m,L))
    for i in range(len(pf)-1):
        for j in range(m):s=i*(m+1)+j;F+=[(s,s+1,s+m+2),(s,s+m+2,s+m+1)]
    b.tris(A,N,U,col((1.,.5,0)),F,'wasser');b.dreh([(.02,0),(.09,.004),(.16,.0)],'wasser',(1,.9,0),12,tuple(pf[-1]+V(0,0,.006)))
def becken(b,R_,n,h,dick=.16,c=B_ST,mat='sandstein',profil_=True,wz=None):
    """Vieleckbecken mit Profil"""
    q=lambda r:[(r*math.cos(2*math.pi*(i+.5)/n),r*math.sin(2*math.pi*(i+.5)/n)) for i in range(n)]
    pr=[(R_+.10,-.4),(R_+.10,.10),(R_+.04,.16),(R_,.22),(R_,h-.20),(R_+.05,h-.15),(R_+.07,h-.05),(R_+.05,h),(R_-dick,h),(R_-dick,.12)];b.dreh(pr,mat,c,n,winkel=180/n,eckig=True,hart=20);b.poly([(*p,.13) for p in q(R_-dick)],mat,[v*.55 for v in c]);wasserspiegel(b,q(R_-dick+.01),wz or h-.14,.6);zylkol(b,0,0,-.3,R_+.05,h+.3)
def saeule(b,h,r=.15,c=B_ST,kopf='kugel'):
    b.dreh([(r*1.9,.0),(r*1.9,.16),(r*1.5,.22),(r*1.3,.30),(r,.36),(r*.92,h*.5),(r*.84,h-.30),(r*1.1,h-.26),(r*1.0,h-.20),(r*1.5,h-.06),(r*1.6,h)],'sandstein',c,20);b.box(-r*1.6,r*1.6,-r*1.6,r*1.6,h,h+.09,'sandstein',c,bev=.012)
    if kopf=='kugel':b.dreh([(.10,0),(.07,.05),(.12,.10),(.19,.20),(.19,.30),(.12,.40),(.04,.44),(.05,.50),(0,.54)],'sandstein',c,20,(0,0,h+.09))
def loewe(b,z,c=B_ST):
    """Schildhaltender Loewe, sitzend, stilisiert"""
    from wz_fahrzeug import loft
    O=lambda x,y,zm,rx,ry:[(x+rx*math.cos(t),y+ry*math.sin(t),zm) for t in np.linspace(0,2*np.pi,15)[:-1]]
    b.box(-.24,.30,-.19,.19,z,z+.07,'sandstein',c,bev=.015);S=[(-.08,0,.07,.17,.17),(-.10,0,.18,.19,.175),(-.07,0,.32,.16,.15),(-.01,0,.46,.13,.135),(.02,0,.58,.115,.12),(.03,0,.64,.12,.12)];loft(b,[O(x,y,z+h,a,e) for x,y,h,a,e in S],'sandstein',c)
    loft(b,[O(.03,0,z+h,a,e) for h,a,e in((.56,.15,.15),(.64,.19,.185),(.74,.195,.19),(.84,.16,.16),(.90,.08,.09))],'sandstein',c);loft(b,[[(x,yy*k,z+zz*1.) for yy,zz in((-.07,.66),(.07,.66),(.08,.74),(.06,.80),(-.06,.80),(-.08,.74))] for x,k in((.12,1.),(.22,.95),(.27,.7))],'sandstein',c)
    for s in(-1,1):b.zug([V(.02,s*.10,z+.50),V(.12,s*.12,z+.34),V(.17,s*.11,z+.10)],.045,'sandstein',c,8);b.box(.12,.26,s*.11-.05,s*.11+.05,z+.07,z+.13,'sandstein',c,bev=.02);b.dreh([(.05,0),(.04,.04),(0,.05)],'sandstein',c,8,(.0,s*.12,z+.86))
    with b.at(T(.235,0,z+.12,90)):b.platte([(-.15,.12),(-.12,.03),(0,-.04),(.12,.03),(.15,.12),(.15,.36),(-.15,.36)],.05,'sandstein',ST2);tafel(b,'wappen0',-.115,.115,.05,.34,-.056) if 0 else None
    b.zug([V(-.22,0,z+.10),V(-.30,.06,z+.22),V(-.24,.10,z+.40),V(-.30,.09,z+.50)],.025,'sandstein',c,6)
def rohr_auslauf(b,a,r0,z,l=.34):
    d=V(math.cos(a),math.sin(a));p=lambda r,zz:V(d[0]*r,d[1]*r,zz);b.dreh([(.07,-.02),(.075,.0)],'metall',srgb('#6b5a3a'),12) if 0 else None;b.zug(rund([p(r0-.02,z),p(r0+l*.7,z+.05),p(r0+l,z-.03)],.08,4),.017,'metall',srgb('#8a7440'),8);strahl(b,p(r0+l,z-.04),(*d,0),.18,z-.04-.52)
def brunnen_markt(b,x,z,rot=0):
    """Marktbrunnen: achteckiges Sandsteinbecken, Saeule mit Loewe, vier Rohre"""
    p=b.W(x,z);g_=min(b.boden((p[0]+dx,p[1]+dy)) for dx in(-1.4,1.4) for dy in(-1.4,1.4));gm=b.boden(p[:2])
    with b.at(T(p[0],p[1],0)):
        k=[(2.35*math.cos(2*math.pi*(i+.5)/8),2.35*math.sin(2*math.pi*(i+.5)/8)) for i in range(8)];b.prisma(k,g_-.3,gm+.13,'sandstein',ST2,oben='granit')
    with b.at(T(p[0],p[1],gm+.13,rot)):
        becken(b,1.45,8,.72)
        with b.at(T(0,0,.12)):saeule(b,1.95,.17)
        loewe(b,2.16)
        for i in range(4):
            a=i*math.pi/2;rohr_auslauf(b,a,.15,1.12);d=V(math.cos(a),math.sin(a));b.dreh([(.0,-.06),(.06,-.05),(.09,0),(.06,.05),(0,.06)],'sandstein',B_ST,10,(d[0]*.16,d[1]*.16,1.12))
        for i in range(8):                                               # Blumen am Beckenrand
            a=2*math.pi*(i+.0)/8
            with b.at(T(1.37*math.cos(a)*1.02,1.37*math.sin(a)*1.02,.72,math.degrees(a)+90),'nah'):
                b.box(-.34,.34,-.09,.09,0,.15,'lack_matt',srgb('#4a3524'),bev=.01);r=random.Random(i)
                for _ in range(13):karte(b,(r.uniform(-.32,.32),r.uniform(-.09,.09),.20+r.uniform(-.04,.12)),(r.uniform(-.5,.5),r.choice((-1,1)),r.uniform(.2,1.)),r.uniform(.20,.30),'bluete',r)
    for s in(-1,1):b.licht((p[0]+s*2.2,p[1]-1.6,gm+.5),'#ffcf96',7,1.6,'spot',(p[0],p[1],gm+2.),42,'brunnen')
def brunnen_trog(b,x,z,l=2.9,rot=0,blumen=True):
    """Langer Trogbrunnen mit Stock"""
    p=b.W(x,z);gm=b.boden(p[:2])
    with b.at(T(p[0],p[1],gm,rot)):
        b.box(-l/2-.35,l/2+.35,-.75,.75,-.4,.06,'granit',srgb('#8c867e'),bev=.01);w=.46;h=.62;b.box(-l/2,l/2,-w,w,.06,h,'sandstein',B_ST,ohne='Z',bev=0.);t=.13
        for a in((-l/2,l/2,-w,-w+t),(-l/2,l/2,w-t,w),(-l/2,-l/2+t,-w+t,w-t),(l/2-t,l/2,-w+t,w-t)):b.poly([(a[0],a[2],h),(a[1],a[2],h),(a[1],a[3],h),(a[0],a[3],h)],'sandstein',B_ST)
        I=[(-l/2+t,-w+t),(l/2-t,-w+t),(l/2-t,w-t),(-l/2+t,w-t)]
        for i in range(4):q,s=I[i],I[(i+1)%4];b.poly([(*s,h),(*q,h),(*q,.2),(*s,.2)][::-1],'sandstein',[v*.7 for v in B_ST])
        b.poly([(*q,.2) for q in I],'sandstein',[v*.5 for v in B_ST]);wasserspiegel(b,I,h-.10,.5)
        with b.at(T(0,w+.24,.06)):b.box(-.2,.2,-.2,.2,0,.3,'sandstein',B_ST,bev=.02);b.box(-.155,.155,-.155,.155,.3,1.45,'sandstein',B_ST,bev=.035);b.box(-.22,.22,-.22,.22,1.45,1.56,'sandstein',B_ST,bev=.03);b.dreh([(.10,0),(.17,.10),(.18,.20),(.10,.32),(0,.36)],'sandstein',B_ST,16,(0,0,1.56));b.zug(rund([V(0,-.13,1.02),V(0,-.46,1.07),V(0,-.60,.98)],.08,4),.018,'metall',srgb('#8a7440'),8);strahl(b,V(0,-.60,.97),(0,-1,0),.10,.97+.06-h+.04)
        kol(b,-l/2,l/2,-w,w+.45,-.3,h)
        with b.at(None,'nah'):
            r=random.Random(int(x))
            for s in(-1,1):
                b.box(s*(l/2-.35)-.3,s*(l/2-.35)+.3,w-.12,w+.10,h,h+.16,'lack_matt',srgb('#4a3524'),bev=.01)
                for _ in range(14):karte(b,(s*(l/2-.35)+r.uniform(-.3,.3),w+r.uniform(-.1,.08),h+.22+r.uniform(-.05,.12)),(r.uniform(-.5,.5),-1,r.uniform(.2,.9)),r.uniform(.22,.32),'bluete',r)
def brunnen_rund(b,x,z):
    """Rundes tuerkises Becken mit Quellstein und Sprudlern (vor der Bank)"""
    p=b.W(x,z);gm=b.boden(p[:2])
    with b.at(T(p[0],p[1],gm)):
        b.dreh([(1.75,-.4),(1.75,.05)],'granit',srgb('#97928a'),32);b.poly([(1.75*math.cos(t),1.75*math.sin(t),.05) for t in np.linspace(0,6.283,33)[:-1]],'granit',srgb('#97928a'));b.dreh([(1.18,.05),(1.18,.42),(1.16,.46),(.98,.46),(.96,.42),(.96,.12)],'granit',srgb('#7c8a8c'),36);b.poly([(.96*math.cos(t),.96*math.sin(t),.13) for t in np.linspace(0,6.283,33)[:-1]],'fliesen',srgb('#1fb5b0'));wasserspiegel(b,[(.97*math.cos(t),.97*math.sin(t)) for t in np.linspace(0,6.283,33)[:-1]],.38,.8)
        b.dreh([(.34,.1),(.36,.4),(.30,.62),(.16,.74),(.05,.76)],'granit',srgb('#5d6467'),16)
        for i in range(6):a=i*math.pi/3;d=V(math.cos(a),math.sin(a));strahl(b,V(d[0]*.05,d[1]*.05,.80),(*d,0),.52,.42,.010)
        zylkol(b,0,0,-.2,1.15,.65);b.licht((0,0,.7),'#7fe6e0',6,1.2,name='brunnen')
def bibelgarten(b):
    r=random.Random(77);c=b.W(-132.8,860.7);gz=lambda x,y:b.boden((x,y))
    with b.at(T(c[0],c[1],0,0)):
        b.frei(sbox(-8.2,-7.8,8.2,7.2))
        h=lambda x,y:b.boden((x,y))+.05
        weg=Polygon([(-8,-.9),(8,-.9),(8,.9),(-8,.9)]).union(Point(0,0).buffer(3.,12)).union(Polygon([(-.8,-7),(.8,-7),(.8,7),(-.8,7)]));belag(b,weg,'kies',h,None,0,2.)
        for i,(x,y,l,w) in enumerate(((-5.2,3.6,5.,2.6),(5.2,3.6,5.,2.6),(-5.2,-3.6,5.,2.6),(5.2,-3.6,5.,2.6))):
            z=gz(x,y);P=sbox(x-l/2,y-w/2,x+l/2,y+w/2);I=P.buffer(-.28,join_style=2);b.prisma([tuple(q) for q in np.array(P.exterior.coords)[:-1]][::1],z-.6,z+.42,'bruchstein',srgb('#c9bda6') if 0 else None,oben='sandstein',holes=[]);b.poly([(q[0],q[1],z+.425) for q in np.array(I.exterior.coords)[:-1][::-1]],'erde');kol(b,x-l/2,x+l/2,y-w/2,y+w/2,z-.5,z+.4)
            for k in range(14):
                px,py=x+r.uniform(-l/2+.5,l/2-.5),y+r.uniform(-w/2+.5,w/2-.5);a=r.random()
                if a<.45:grasbusch(b,px,py,z+.42,r.uniform(.35,.65),r,4)
                else:busch(b,px,py,z+.42+.16,r.uniform(.18,.32),r,'bluete' if a>.8 else 'buchs')
            with b.at(T(x,y+(-w/2-.02 if y>0 else w/2+.02),z,0 if y>0 else 180)):b.box(-.2,.2,-.05,.0,.46,.70,'holz_alt',srgb('#6b4a30')) if 0 else None
        # Laubenbogen am Eingang mit Schriftzug
        with b.at(T(0,-7.0,gz(0,-7))):
            for s in(-1,1):b.box(s*1.05-.06,s*1.05+.06,-.45,-.33,-.3,2.35,'holz_alt',srgb('#7a573a'),bev=.01);b.box(s*1.05-.06,s*1.05+.06,.33,.45,-.3,2.35,'holz_alt',srgb('#7a573a'),bev=.01)
            for i in range(7):y=-.45+i*.15;b.box(-1.45,1.45,y-.025,y+.025,2.35,2.45,'holz_alt',srgb('#7a573a'),bev=.008)
            b.box(-.85,.85,-.50,-.46,2.0,2.32,'holz_alt',srgb('#5d3f28'),bev=.01);b.text('Bibelgarten',.15,'lack',srgb('#efe3c4'),.01,'Liberation Serif-Bold',x=0,y=-.50,z=2.10);kol(b,-1.12,-.98,-.45,.45,-.3,2.4);kol(b,.98,1.12,-.45,.45,-.3,2.4)
            for s in(-1,1):
                for _ in range(26):karte(b,(s*1.05+r.uniform(-.12,.12),r.uniform(-.5,.5),r.uniform(.1,2.6)),(s*r.uniform(.2,1),r.uniform(-1,1),.3),r.uniform(.30,.45),'laub',r)
        # Mittelpunkt: Sandsteintisch mit aufgeschlagenem Buch
        z=gz(0,0)+.05;b.dreh([(.42,z),(.42,z+.08),(.26,z+.16),(.22,z+.7),(.36,z+.84),(.38,z+.92)],'sandstein',B_ST,8,eckig=True);b.poly([(.38*math.cos(math.radians(t)),.38*math.sin(math.radians(t)),z+.92) for t in range(0,360,45)],'sandstein',B_ST)
        for s in(-1,1):b.poly([(0,-.2,z+.95),(s*.30,-.2,z+1.02),(s*.30,.2,z+1.02),(0,.2,z+.95)][::s],'sandstein',srgb('#d9cdb4'))
        kol(b,-.35,.35,-.35,.35,z-.3,z+1.)
def bank(b,x,z,rot):
    p=b.W(x,z);g_=b.boden(p[:2])
    with b.at(T(p[0],p[1],g_,rot),'nah'):
        for k in range(4):b.box(-.95,.95,-.24+k*.115,-.14+k*.115,.44,.475,'holz_glatt',srgb('#8f5c34'),bev=.006)
        for k in range(3):b.box(-.95,.95,.24+k*.02,.27+k*.02,.56+k*.12,.65+k*.12,'holz_glatt',srgb('#8f5c34'),bev=.006)
        for s in(-.72,.72):b.zug(rund([V(s,-.20,0),V(s,-.22,.42),V(s,.20,.43),V(s,.30,.92)],.06,3),.022,'lack',ANT,7);b.rohr((s,.18,.43),(s,.26,0),.022,'lack',ANT,7);b.zug(rund([V(s,-.20,.44),V(s,-.22,.66),V(s,.24,.66)],.05,3),.016,'lack',ANT,6)
    with b.at(T(p[0],p[1],g_,rot)):kol(b,-.95,.95,-.25,.3,0,.8)
# --- Marktplatz an der Brunnenstrasse nach dem Foto vom Sommer 2025 (Verkehrsplan M26) und Luftbild: Becken bei (-41.3, 997.5), Mauer entlang des Gehwegs
MA=np.array([-54.5,988.1]);MT=unit((.959,.283,0))[:2];MN=np.array([-MT[1],MT[0]]);MST=srgb('#7a6d61');MDK=srgb('#5a5048')
def marktpunkt(u,t):return MA+MT*u+MN*t                                  # u = laengs der Mauer nach Osten, t = zum Platz hin (Welt x,z)
def brunnen_acht(b,x,z):
    """Grosser Marktbrunnen: achteckiges Becken aus dunklem, verwittertem Sandstein (aussen knapp 5 m, Luftbild 05/2026), tuerkiser Boden, gedrungener Pfeiler"""
    p=b.W(x,z);gm=float(b.boden(p[:2]));R=2.42;H=.80
    with b.at(T(p[0],p[1],gm,8)):
        k=[((R+.42)*math.cos(2*math.pi*(i+.5)/8),(R+.42)*math.sin(2*math.pi*(i+.5)/8)) for i in range(8)];b.prisma(k,-.5,.035,'pflaster',srgb('#8f8a82'),oben='pflaster')
        becken(b,R,8,H,.30,MST);q=[((R-.31)*math.cos(2*math.pi*(i+.5)/8),(R-.31)*math.sin(2*math.pi*(i+.5)/8)) for i in range(8)];b.poly([(*v,.20) for v in q],'fliesen',srgb('#1c8f8c'))
        for i in range(8):                                               # Eckpfeiler
            a=2*math.pi*(i+.5)/8
            with b.at(T(R*math.cos(a),R*math.sin(a),0,math.degrees(a))):b.box(-.30,.11,-.15,.15,.0,H+.035,'sandstein',MDK,bev=.03)
        b.dreh([(.62,.1),(.62,.62),(.54,.70),(.44,.78),(.40,1.0),(.30,2.05),(.29,2.15),(.38,2.24),(.38,2.36),(.24,2.44),(.17,2.62),(0,2.68)],'sandstein',MDK,8,eckig=True,hart=20)
        for i in range(4):a=math.radians(22.5+45+i*90);d=V(math.cos(a),math.sin(a));b.zug(rund([V(d[0]*.33,d[1]*.33,1.22),V(d[0]*.60,d[1]*.60,1.27),V(d[0]*.70,d[1]*.70,1.17)],.06,3),.018,'metall',srgb('#6d5b34'),7);strahl(b,V(d[0]*.70,d[1]*.70,1.16),(*d,0),.22,.50,.011)
    b.licht((p[0],p[1]-1.2,gm+1.1),'#bfeee8',6,.9,name='brunnen')
def blumenschale(b,x,y,z,r):
    """Volle Sommerbepflanzung wie auf dem Foto 2025: Polster aus rosa und weissen Blueten, das rundum ueber den Schalenrand haengt"""
    for _ in range(26):a=r.uniform(0,6.28);q=r.uniform(.12,.34);karte(b,(x+q*math.cos(a),y+q*math.sin(a),z+r.uniform(-.14,.12)),(math.cos(a),math.sin(a),r.uniform(.1,.9)),r.uniform(.16,.24),'laub',r)
    seite=r.uniform(0,6.28)
    for _ in range(225):
        n=unit((r.gauss(0,1),r.gauss(0,1),r.gauss(.25,.8)));p=V(x,y,z-.01)+n*V(.39,.39,.27 if n[2]>0 else .34)*r.uniform(.90,1.04)
        if n[2]<-.55 or n[2]<-.1 and math.hypot(n[0],n[1])<.8:continue
        weiss=math.cos(math.atan2(n[1],n[0])-seite)*.45+r.uniform(-.7,.7)>.06;c=srgb(r.choice(('#f4f1ee','#efe9ea','#f7f3f0')) if weiss else r.choice(('#d8417f','#e2689c','#c22a68','#dc5a94','#ea8bb2')));bluete(b,p,n+V(r.gauss(0,.35),r.gauss(0,.35),r.gauss(.1,.25)),r.uniform(.055,.082),c)
def kugelleuchte(b,x,z,auf=0.,h=2.15,seed=1):
    """Platzleuchte mit zwei Kugeln und Blumenschalen"""
    p=b.W(x,z);g_=float(b.boden(p[:2]))+auf;MA_=srgb('#3a393b');r=random.Random(seed)
    with b.at(T(p[0],p[1],g_,16)):
        b.dreh([(.17,-.05),(.17,.05),(.075,.07),(.072,h+.12),(.0,h+.13)],'lack',MA_,14)
        for s in(-1,1):b.dreh([(.10,h-.24),(.11,h-.20),(.07,h-.18)],'lack',MA_,12,(s*.26,0,0));b.dreh([(.20*math.cos(t),h+.20*math.sin(t)) for t in np.linspace(-1.5,1.57,11)],'leucht_nacht',srgb('#f1ead4'),18,(s*.26,0,0));b.box(min(0,s*.26),max(0,s*.26),-.025,.025,h-.27,h-.22,'lack',MA_)
        with b.at(None,'nah'):
            for s in(-1,1):b.dreh([(.14,h-.92),(.20,h-.90),(.30,h-.62),(.32,h-.60),(.29,h-.60),(.27,h-.66)],'kunststoff',srgb('#4a4245'),16,(s*.27,0,0))
            for s in(-1,1):blumenschale(b,s*.27,0,h-.60,r)
    b.licht((p[0],p[1],g_+h),'#ffe9c4',10.,5.,name='platz');zylkol(b,p[0],p[1],g_-.2,.12,h)
def marktmauer(b):
    """Niedrige dunkle Natursteinmauer mit Abdeckplatten zwischen Gehweg und Platz"""
    g_=lambda u,t:float(b.boden(b.W(*marktpunkt(u,t))[:2]));N=11;Ue=20.8;U=np.linspace(0,Ue,N);ob=[max(g_(u,-.6),g_(u,.3))+.44-.10*u/Ue for u in U]
    P=lambda u,t,z:(*b.W(*marktpunkt(u,t))[:2],z);R_=np.array([MT[0],-MT[1],0.]);NA=np.array([MN[0],-MN[1],0.])
    for i in range(N-1):
        a,e,za,ze=U[i],U[i+1],ob[i],ob[i+1];ua=min(g_(a,.3),g_(e,.3),g_(a,-.3),g_(e,-.3))-.35
        b.poly([P(e,-.17,ua),P(a,-.17,ua),P(a,-.17,za),P(e,-.17,ze)],'bruch_dunkel',srgb('#bdb8b1'));b.poly([P(a,.17,ua),P(e,.17,ua),P(e,.17,ze),P(a,.17,za)],'bruch_dunkel',srgb('#d6ccc0'))
        f=.006;Q=[(-.23,-.23),(.23,.23)];b.poly([P(a+f,-.23,za+.10),P(a+f,.23,za+.10),P(e-f,.23,ze+.10),P(e-f,-.23,ze+.10)][::-1],'sandstein',srgb('#82766a'))
        b.poly([P(e-f,-.23,ze),P(a+f,-.23,za),P(a+f,-.23,za+.10),P(e-f,-.23,ze+.10)],'sandstein',srgb('#74695e'));b.poly([P(a+f,.23,za),P(e-f,.23,ze),P(e-f,.23,ze+.10),P(a+f,.23,za+.10)],'sandstein',srgb('#74695e'))
        with b.at(None,'kol'):b.poly([P(e,-.23,ua),P(a,-.23,ua),P(a,-.23,za+.1),P(e,-.23,ze+.1)],'k');b.poly([P(a,.23,ua),P(e,.23,ua),P(e,.23,ze+.1),P(a,.23,za+.1)],'k');b.poly([P(a,-.23,za+.1),P(a,.23,za+.1),P(e,.23,ze+.1),P(e,-.23,ze+.1)][::-1],'k')
    for u,z_ in((0.,ob[0]),(Ue,ob[-1])):
        s=1 if u else -1;ua=min(g_(u,.3),g_(u,-.3))-.35;q=[P(u,-.17,ua),P(u,.17,ua),P(u,.17,z_+.1),P(u,-.17,z_+.1)];b.poly(q[::-1] if s<0 else q,'bruch_dunkel',srgb('#bdb8b1'))
    # Zwei rote Sandsteinstufen am Ende der Mauer, danach eine flache Einfassung um den Brunnen
    for k in range(2):
        u0,u1=21.1,23.6;zz=g_(22.3,.6)+.15*(2-k);y=.1+k*.36;q=[P(u0,y,zz),P(u1,y,zz),P(u1,y+.38,zz),P(u0,y+.38,zz)];b.poly(q[::-1],'sandstein',srgb('#9a5f4c'));b.poly([P(u0,y+.38,zz-.3),P(u1,y+.38,zz-.3),P(u1,y+.38,zz),P(u0,y+.38,zz)],'sandstein',srgb('#8d5545'))
    return ob
def rundbuegel(b,u,t):
    """Fahrradstaender: Ring am Boden"""
    x,z=marktpunkt(u,t);p=b.W(x,z);g_=float(b.boden(p[:2]))
    with b.at(T(p[0],p[1],g_,-16.4+90)):b.zug([V(.30*math.cos(a),.05*math.sin(a/2),.31+.30*math.sin(a)) for a in np.linspace(-1.6,4.7,22)],.014,'lack',ANT,6)
def platz():
    # nichts in der Fahrspur: mindestens .5 m bis zur Fahrbahn (tools/freiflaechen.py, class Fahrspur)
    o=(-10.,30.,960.);b=Bau(o)
    # Vier Brunnen stehen in der Karte (OSM), der grosse am Marktplatz auf Foto und Luftbild. Ohne Beleg: keine Baenke und Kuebel mehr an der Kreuzung.
    brunnen_acht(b,-41.25,997.5);brunnen_trog(b,10.09,963.76,2.2,40,False);brunnen_trog(b,14.51,828.79,2.9,-70);brunnen_trog(b,-4.83,1039.33,2.4,-20);brunnen_trog(b,41.69,1137.56,2.4,35);bibelgarten(b)
    ob=marktmauer(b);g_=lambda u,t:float(b.boden(b.W(*marktpunkt(u,t))[:2]))
    kugelleuchte(b,*marktpunkt(3.2,.0),ob[2]+.1-g_(3.2,0.),1.62,1);kugelleuchte(b,*marktpunkt(20.2,-.75),0.,2.15,2);kugelleuchte(b,*marktpunkt(24.6,.2),0.,2.15,3)
    for u,t,w in((9.4,.80,-16.4),(9.1,6.6,150)):x,z=marktpunkt(u,t);bank(b,x,z,w)
    with b.at(None,'nah'):
        for u in(4.4,5.2,6.0,6.8):rundbuegel(b,u,.75)
        a,e=(b.W(*marktpunkt(q,2.3)) for q in(.1,1.9));za,ze=g_(.1,2.3),g_(1.9,2.3);b.zug(rund([V(a[0],a[1],za-.1),V(a[0],a[1],za+.92),V(e[0],e[1],ze+.90),V(e[0],e[1],ze-.1)],.12,5),.024,'metall',srgb('#c9ccce'),10)      # Handlauf
        for u,t in((13.6,.62),(24.9,4.4)):p=b.W(*marktpunkt(u,t));b.dreh([(.0,.12),(.19,.12),(.21,.16),(.21,.80),(.23,.82),(.23,.88),(.12,.97),(0,.98)],'lack',srgb('#2f4a3a'),16,(p[0],p[1],g_(u,t)));b.rohr((p[0],p[1],g_(u,t)-.1),(p[0],p[1],g_(u,t)+.2),.03,'lack',ANT,8)
    # Schaukasten hinter dem Brunnen (Foto)
    p=b.W(-35.6,1000.4)
    with b.at(T(p[0],p[1],b.boden(p[:2]),-74)):
        for s in(-.62,.62):b.box(s-.035,s+.035,-.035,.035,-.2,1.95,'lack',ANT)
        b.box(-.68,.68,-.07,.07,.70,1.90,'lack',ANT,bev=.015);tafel(b,'stadtplan',-.60,.60,.82,1.72,-.074);kol(b,-.7,.7,-.1,.1,0,1.9)
    p,d=strasse(3.,975.);weltspot(b,'marktplatz',*p,d);return schreibe(b,'platz')
# ------------------------------------------------------------------ Ladenschilder
OHNE={'Stadtbücherei Heimsheim','Christuskirche','Edeka','Polizei','Lidl','dm'}   # eigene Schilder in edeka.glb, polizei.glb, lidl.glb, dm.glb
# Hier haengt schon das schlichte Ladenschild des Gebaeude-Moduls an derselben Wand: nur ein Nasenschild darueber
NASE={'Metzgerei Rühle','Augenpraxis Heimsheim','Waldhorn','Ristorante La Via','Gasthaus Lamm','Blumenlädle','Gommels Biohofladen','Fidan','Wunderlich','Sparkasse Pforzheim Calw','Salon Elementhaar','Hair-Shop','Reisestüble','Sanitätshaus','Hotel-Gasthof Hirsch','myclubmaker GmbH','Spielstation','Arztpraxis','Völter'}
KNEIPE={'Waldhorn','Gasthaus Lamm','Restaurant Hirsch','Adler','Drei König','Ristorante La Via','Trattoria Pizzeria da Michele','Sul Monte Pizzeria Ristorante','Kösk Kebap & Pizza','Chicken Biss','Haus des Bäckers','Metzgerei Rühle','Apotheke Butz','Blumenlädle','Velly','Hotel-Gasthof Hirsch','Wunderlich'}
def wand_suchen(px,pz):
    """Hauswand, die zur naechsten Strasse zeigt: (A,B Welt, u, Normale)"""
    K=[]
    for i,q in META.items():
        if q['h']<3.3 or not q['p'] or int(i) in(3613,3616,994,281,225,289,287,288):continue
        P=Polygon([p[:2] for p in q['p']]);P=P if P.is_valid else P.buffer(0);d=P.distance(Point(px,pz))
        if d<22 and P.area>40:K.append((d,i,q,P))
    if not K:return None
    K.sort(key=lambda t:t[0]);best=None
    for d0,i,q,P in K[:3]:
        if d0>K[0][0]+3 and d0>.5:continue
        p=[np.array(v[:2],float) for v in q['p']];ar=sum(p[k][0]*p[(k+1)%len(p)][1]-p[(k+1)%len(p)][0]*p[k][1] for k in range(len(p)))
        for k in range(len(p)):
            A,B=p[k],p[(k+1)%len(p)];L=np.hypot(*(B-A))
            if L<2.4:continue
            t=(B-A)/L;n=np.array([t[1],-t[0]])*(1 if ar>0 else -1);m=(A+B)/2
            if P.contains(Point(*(m+n*.4))):continue
            s,_=strasse(m[0],m[1],ab=0);w=s-m;D=np.hypot(*w);co=(w@n)/max(D,.1);sc=D+(1-co)*14-min(L,9)*.55+.35*np.hypot(*(m-(px,pz)))+d0*2
            frei=all(not Polygon([v[:2] for v in q2['p']]).buffer(0).contains(Point(*(m+n*1.6))) for _,i2,q2,_ in K if i2!=i);sc+=0 if frei else 30
            if best is None or sc<best[0]:best=(sc,A,B,n,L,i,q)
    return best
def schilder():
    o=(0.,30.,700.);b=Bau(o);belegt={};n_=0
    for q in MAP['pois']:
        nm=q[0]
        if nm not in LADEN or nm in OHNE:continue
        r_=wand_suchen(q[2],q[3])
        if not r_:print('keine Wand',nm);continue
        _,A,B,n,L,i,meta=r_;t=(B-A)/L
        if np.array([t[1],-t[0]])@n<0:A,B=B,A;t=-t
        # Blender: (x,-z); aussen = rechts der Laufrichtung
        a=np.array([A[0]-o[0],-(A[1]-o[2])]);e=np.array([B[0]-o[0],-(B[1]-o[2])]);d=(e-a)/L;nb=np.array([n[0],-n[1]])
        if np.array([d[1],-d[0]])@nb<0:a,e=e,a;d=-d
        u=float(np.clip((np.array([q[2]-o[0],-(q[3]-o[2])])-a)@d,1.3,max(L-1.3,1.3)));gr={'Lidl':7.,'Edeka':7.,'dm':5.,'Krämer MEGA STORE':8.,'Ludwig-Uhland-Schule':6.}.get(nm,3.7);w=min(gr,L-.5);h=w/6.154;u=float(np.clip(u,w/2+.2,L-w/2-.2)) if L>w+.4 else L/2
        g_=max(float(hoehe(*(np.array([a[0]+d[0]*v+o[0],-(a[1]+d[1]*v)+o[2]])))) for v in(max(u-w/2,0),u,min(u+w/2,L)))-o[1];hb=meta['h']+meta['y']-o[1]-g_;z=g_+(3.0 if gr<5 else min(3.6,hb-1.6));z=min(z,g_+max(2.35,hb*.55));kk=belegt.get((i,round(a[0]),round(a[1])),0);belegt[(i,round(a[0]),round(a[1]))]=kk+1
        if kk:z+=.75*kk*(1 if hb>7 else 0);u=float(np.clip(u+(w+.4)*(1 if u<L/2 else -1),w/2+.2,max(L-w/2-.2,w/2+.2))) if hb<=7 else u
        key='l_'+LADEN[nm][0];n_+=1
        if nm in NASE:
            if kk:continue
            x=L-.45 if L<9 else L/2+min(L/2-.45,4.6);zz=g_+min(3.35,hb-.9)
            with b.at(frame((*a,0),(*d,0))):
                b.box(x-.09,x+.09,-.02,.01,zz-.06,zz+.62,'lack_matt',ANT,bev=.006)
                if nm in KNEIPE:                                          # Schmiedeeisen mit Schnecke
                    b.zug([V(x,0,zz+.55),V(x,-1.32,zz+.55)],.016,'lack_matt',EI,6);b.zug([V(x,-.02,zz+.02),V(x,-.30,zz+.18),V(x,-.52,zz+.52)],.012,'lack_matt',EI,6)
                    b.zug([V(x,-.20+.12*math.cos(t)*(1-t/9),zz+.40+.12*math.sin(t)*(1-t/9)) for t in np.linspace(0,7.5,22)],.009,'lack_matt',EI,5);b.dreh([(0,.60),(.028,.575),(.028,.545),(0,.52)],'metall',srgb('#c9a24a'),10,(x,-1.34,zz))
                    for s in(-.30,-1.16):b.rohr((x,s,zz+.55),(x,s,zz+.44),.006,'lack_matt',EI,4)
                    ob,un=zz+.44,zz+.21
                else:
                    for h_ in(.06,.40):b.rohr((x,0,zz+h_),(x,-.14,zz+h_),.018,'lack_matt',ANT,6)
                    ob,un=zz+.345,zz+.115
                b.box(x-.045,x+.045,-1.46 if nm not in KNEIPE else -1.42,-.10 if nm not in KNEIPE else -.05,un-.03,ob+.03,'lack_matt',ANT,bev=.012)
                for s,rz in((-1,-90),(1,90)):
                    with b.at(T(x+s*.049,-.78 if nm not in KNEIPE else -.735,un,rz)):tafel(b,key,-.65,.65,0,.211,0.,'schilder_licht')
            continue
        if nm in('Edeka','Lidl','dm'):z=min(g_+4.05,g_+hb-h-.15)
        with b.at(frame((*a,0),(*d,0))):
            b.box(u-w/2-.03,u+w/2+.03,-.13,.02,z-.03,z+h+.03,'lack_matt',ANT,bev=.012);tafel(b,key,u-w/2,u+w/2,z,z+h,-.134,'schilder_licht')
            if gr<5:
                for s in(-1,1):
                    x=u+s*w*.32;b.zug(rund([V(x,-.02,z+h+.05),V(x,-.02,z+h+.30),V(x,-.48,z+h+.30),V(x,-.48,z+h+.22)],.08,3),.010,'lack',ANT,5);b.dreh([(.075,-.07),(.06,-.02),(.02,.02)],'lack',ANT,12,(x,-.48,z+h+.22));b.dreh([(0,-.055),(.05,-.045)],'leucht_nacht',srgb('#ffd9a0'),8,(x,-.48,z+h+.22))
            if nm in KNEIPE and L>w+.2:                                   # Nasenschild an Schmiedeeisen
                x=min(u+w/2+.55,L-.25);zz=z+.35;b.zug([V(x,0,zz+.62),V(x,-1.0,zz+.62)],.016,'lack_matt',EI,6);b.zug([V(x,-.04,zz+.12),V(x,-.30,zz+.28),V(x,-.52,zz+.58)],.011,'lack_matt',EI,5);b.zug([V(x,-.22+.12*math.cos(t)*(1-t/9),zz+.47+.12*math.sin(t)*(1-t/9)) for t in np.linspace(0,7.5,18)],.009,'lack_matt',EI,5);b.dreh([(.03,-.03),(.035,0),(.0,.05)],'gold',None,8,(x,-1.02,zz+.62))
                for s in(-.22,-.86):b.rohr((x,s,zz+.62),(x,s,zz+.54),.006,'lack_matt',EI,4)
                b.box(x-.03,x+.03,-.98,-.10,zz+.38,zz+.54,'lack_matt',ANT,bev=.01)
                for s,rz in((-1,-90),(1,90)):
                    with b.at(T(x+s*.034,-.54,zz+.395,rz)):tafel(b,key,-.42,.42,0,.137,0.,'schilder_licht')
            if nm=='Polizei':b.box(u+w/2+.25,u+w/2+.65,-.24,.0,z-.02,z+.38,'leucht_nacht',srgb('#1f5fff'),bev=.03)
    # Schule, Stadthalle
    for nm,key,w,asp,off in(('Ludwig-Uhland-Schule','schule_tafel',6.4,6.154,.0),('Stadthalle','halle_tafel',5.2,4.038,0.)):
        q=next(v for v in MAP['pois'] if v[0]==nm and v[1]!='sports_centre');r_=wand_suchen(q[2],q[3]);_,A,B,n,L,i,meta=r_;a=np.array([A[0]-o[0],-(A[1]-o[2])]);e=np.array([B[0]-o[0],-(B[1]-o[2])]);d=(e-a)/L;nb=np.array([n[0],-n[1]])
        if np.array([d[1],-d[0]])@nb<0:a,e=e,a;d=-d
        w=min(w,L-.6);h=w/asp;m=(a+e)/2;g_=float(hoehe(m[0]+o[0],-m[1]+o[2]))-o[1];z=g_+min(3.7,meta['h']-h-1.0);n_+=1
        with b.at(frame((*a,0),(*d,0))):b.box(L/2-w/2-.05,L/2+w/2+.05,-.12,.02,z-.05,z+h+.05,'lack_matt',ANT,bev=.015);tafel(b,key,L/2-w/2,L/2+w/2,z,z+h,-.124,'schilder_licht')
    print(n_,'Schilder');return schreibe(b,'schilder')
# ------------------------------------------------------------------ JVA
MAUER=[(-211,-1243),(-203,-1238),(-195,-1230),(-189,-1218),(-181,-1210),(-173,-1206),(-166,-1205),(-156,-1206),(-21,-1262),(-17,-1272),(-83,-1430),(-91,-1448),(-88,-1449),(-92,-1458),(-95,-1456),(-98,-1457),(-118,-1465),(-190,-1494),(-299,-1448),(-303,-1437),(-227,-1259),(-223,-1251),(-218,-1246)]
def turm(b,x,z,ziel):
    p=b.W(x,z);g_=b.boden(p[:2]);w=math.degrees(math.atan2(-(ziel[1]-z),ziel[0]-x))
    with b.at(T(p[0],p[1],g_,w)):
        BE=srgb('#b9b6ae');b.dreh([(1.35,-1.5),(1.35,7.2),(1.9,8.2),(1.9,8.35)],'betonwand',BE,8,winkel=22.5,eckig=True);b.dreh([(1.9,8.35),(1.9,9.15)],'betonwand',BE,8,winkel=22.5,eckig=True);b.dreh([(1.86,9.15),(1.98,10.75)],'glas_fern',(.8,.8,.8),8,winkel=22.5,eckig=True);b.poly([(1.86*math.cos(math.radians(22.5+45*i)),1.86*math.sin(math.radians(22.5+45*i)),8.36) for i in range(8)],'beton')
        for i in range(8):a=math.radians(22.5+45*i);b.rohr((1.89*math.cos(a),1.89*math.sin(a),9.12),(2.0*math.cos(a),2.0*math.sin(a),10.78),.05,'lack',ANT,6)
        b.dreh([(2.0,10.75),(2.55,10.78),(2.55,10.98),(2.35,11.06),(.0,11.45)],'lack_matt',srgb('#5f666b'),8,winkel=22.5,eckig=True);b.dreh([(2.55,10.78),(1.9,10.74)][::-1],'lack_matt',ANT,8,winkel=22.5,eckig=True)
        b.rohr((0,0,11.4),(0,0,13.6),.03,'metall_matt',AL2,6);b.box(-.5,.5,-1.45,-1.30,0,2.1,'lack',srgb('#3f5a63'),bev=.02)
        for s in(-1,1):b.zug([V(2.2,s*.9,10.9),V(2.7,s*1.1,11.1)],.03,'lack',ANT,5);b.box(2.6,2.85,s*1.1-.18,s*1.1+.18,10.95,11.3,'lack',ANT,bev=.02);b.box(2.85,2.86,s*1.1-.15,s*1.1+.15,10.98,11.27,'leucht_nacht',srgb('#eaf2ff'))
        b.licht((2.9,0,10.9),'#dfeaff',45,16.,'spot',(24.,0,0.),40,'suchlicht',schatten=False);b.licht((0,0,10.2),'#ffe3b0',6,1.,name='kanzel');zylkol(b,0,0,-1,1.4,9)
        for i in range(24):t=.5+i*.3;b.rohr((-.25,1.45,t),(.25,1.45,t),.014,'metall_matt',AL2,5) if i<24 else None
        for s in(-.25,.25):b.rohr((s,1.45,.3),(s,1.45,8.),.02,'metall_matt',AL2,5)
AL2=(.55,.56,.57)
def draht(b,a,e,za,ze,r=.34,dichte=1.35,n=9):
    """Nato-Draht-Rolle: flache Baender als Spirale"""
    L=np.hypot(*(e-a));d=(e-a)/L;m=int(L*dichte);q=np.array([-d[1],d[0]]);A=[];F=[];N=[]
    for i in range(m*n+1):
        t=i/n*2*math.pi;s=i/(m*n);c=a+(e-a)*s+q*r*math.cos(t);z=za+(ze-za)*s+r+r*math.sin(t);nn=V(q[0]*math.cos(t),q[1]*math.cos(t),math.sin(t))
        for w in(-.013,.013):A.append(V(c[0]+d[0]*w,c[1]+d[1]*w,z));N.append(nn)
    for i in range(m*n):k=2*i;F+=[(k,k+1,k+3),(k,k+3,k+2),(k+3,k+1,k),(k+2,k+3,k)]
    with b.at(None,'nah'):b.tris(A,N,np.zeros((len(A),2)),col(AL2),F,'metall_matt')      # aus der Ferne unter Pixelgroesse
def jva():
    o=(-150.,94.,-1350.);b=Bau(o)
    # Pforte (Haus 3630) steht in der Mauerflucht: Mauer laeuft aussen davor
    PG=Polygon([v[:2] for v in META[3630]['p']]).buffer(0).buffer(.75,join_style=2) if 3630 in META else None;MP=Polygon(MAUER);MP=MP.union(PG) if PG is not None else MP
    MP=(max(MP.geoms,key=lambda g:g.area) if hasattr(MP,'geoms') else MP).simplify(.9);Q=[tuple(q) for q in list(MP.exterior.coords)[:-1]];alt=lambda q:min(math.hypot(q[0]-v[0],q[1]-v[1]) for v in MAUER)<.35
    Q=[q for i,q in enumerate(Q) if not(alt(q) and min(math.dist(q,Q[i-1]),math.dist(q,Q[(i+1)%len(Q)]))<1.9)];P=[b.W(*q)[:2] for q in Q];ar=sum(P[i][0]*P[(i+1)%len(P)][1]-P[(i+1)%len(P)][0]*P[i][1] for i in range(len(P)));H=6.0;BE=srgb('#c3c0b8')
    P=P if ar>0 else P[::-1];tor_a=min((np.array(q) for q in P),key=lambda q:np.hypot(*(q-np.array(b.W(-97,-1457.5)[:2]))))
    for i in range(len(P)):
        a,e=np.array(P[i]),np.array(P[(i+1)%len(P)]);L=np.hypot(*(e-a));d=(e-a)/L;g0=b.boden(a);b.rohr((*a,g0-1.),(*a,g0+H+.18),.27,'betonwand',srgb('#b1aea6'),14)      # Eckpfeiler
        ist=min(np.hypot(*(a-tor_a)),np.hypot(*(e-tor_a)))<.5 and L>15;u0=0.
        with b.at(frame((*a,0),(*d,0))):
            gz=lambda u:b.boden((u,0));tor=None
            if ist:tor=(L-7.2,L-1.4) if np.hypot(*(e-tor_a))<.5 else (1.4,7.2)
            S=[(0,L)] if not tor else [(0,tor[0]),(tor[1],L)]
            for s0,s1 in S:
                if s1-s0<.3:continue
                n=max(1,round((s1-s0)/5.));w=(s1-s0)/n
                for k in range(n):
                    x0,x1=s0+k*w,s0+(k+1)*w;z0=min(gz(x0),gz(x1));zt=max(gz(x0),gz(x1))+H
                    b.box(x0+.012,x1-.012,-.11,.11,z0-1.,zt,'betonwand',[v*(.94+.12*((k*7+i*3)%5)/5) for v in BE],ohne='xX')
                    b.box(x0-.16,x0+.16,-.19,.19,z0-1.,zt+.02,'betonwand',srgb('#b1aea6'),ohne='z') if k or s0 else None
                    b.rohr((x0,0,zt+.12),(x1,0,zt+.12),.25,'beton',srgb('#aeb0ae'),12,deckel=k in(0,n-1));draht(b,np.array([x0,0.]),np.array([x1,0.]),zt+.36,zt+.36)
                    with b.at(None,'kol'):b.box(x0,x1,-.12,.12,z0-1,zt+.4,'k')
                    if k%3==1:
                        b.zug([V(x0,.1,zt-.3),V(x0,-.9,zt-.05)],.03,'lack',srgb('#80868a'),6);b.box(x0-.18,x0+.18,-1.15,-.85,zt-.12,zt-.02,'lack',srgb('#6c7276'),bev=.02);b.box(x0-.15,x0+.15,-1.12,-.88,zt-.13,zt-.12,'leucht_nacht',srgb('#ffe7bf'))
                        b.licht((x0,-1.1,zt-.3),'#ffe2b4',22,17.,'spot',(x0,-2.0,zt-6),68,'mauer')
                    if k%9==5:b.rohr((x0+w/2,0,zt+.3),(x0+w/2,0,zt+1.9),.03,'metall_matt',AL2,6);b.box(x0+w/2-.07,x0+w/2+.07,-.34,.06,zt+1.8,zt+1.95,'lack',srgb('#dcdcd8'),bev=.02)
            if tor:
                t0,t1=tor;g_=gz((t0+t1)/2)
                for x in(t0-.45,t1+.45):b.box(x-.45,x+.45,-.55,.55,g_-1,g_+6.5,'betonwand',srgb('#a9a69e'),bev=.03)
                b.box(t0-.9,t1+.9,-.6,.6,g_+4.7,g_+6.6,'betonwand',srgb('#a9a69e'),bev=.03);n=int((t1-t0)/.16)
                b.box(t0,t1,-.05,.05,g_+.05,g_+.35,'lack',srgb('#4a5d66'));b.box(t0,t1,-.05,.05,g_+4.4,g_+4.7,'lack',srgb('#4a5d66'))
                for k in range(n):x=t0+(t1-t0)*(k+.5)/n;b.box(x-.07,x+.07,-.03,.03,g_+.3,g_+4.45,'lack',srgb('#536872'))
                wt=min(5.,t1-t0-.2);tafel(b,'jva_tafel',(t0+t1)/2-wt/2,(t0+t1)/2+wt/2,g_+5.1,g_+5.1+wt/4.8,-.605,'schilder_licht')
                for x,c in((t0-.45,'#d42a1c'),(t1+.45,'#2fae4a')):b.box(x-.13,x+.13,-.72,-.55,g_+2.3,g_+2.9,'lack',ANT,bev=.02);b.dreh([(.0,.02),(.07,.0)],'leucht_nacht',srgb(c),12,(x,-.73,g_+2.45)) if 0 else b.box(x-.07,x+.07,-.735,-.72,g_+2.42,g_+2.56,'leucht_nacht',srgb(c),bev=.004)
                for x in(t0+.4,t1-.4):b.box(x-.2,x+.2,-.95,-.6,g_+4.5,g_+4.62,'lack',ANT,bev=.01);b.box(x-.17,x+.17,-.92,-.63,g_+4.49,g_+4.5,'leucht_nacht',srgb('#fff0d8'));b.licht((x,-1.2,g_+4.3),'#ffeccd',14,4.,'spot',(x,-3,g_),70,'tor')
                b.box(t0-3.0,t0-1.6,-.14,-.12,g_+1.5,g_+1.5+1.4/1.364,'lack_matt',ANT) if 0 else tafelb(b,'jva_verbot',1.3,g_+1.5,t0-1.9,-.13)
                with b.at(None,'kol'):b.box(t0,t1,-.08,.08,g_-1,g_+4.7,'k');b.box(t0-.9,t0,-.55,.55,g_-1,g_+6,'k');b.box(t1,t1+.9,-.55,.55,g_-1,g_+6,'k')
                # Schranke davor
                with b.at(T(t0-.6,-5.5,b.boden((t0-.6,-5.5)))):
                    b.box(-.18,.18,-.18,.18,0,1.05,'lack',srgb('#d8b400'),bev=.02)
                    for k in range(10):b.rohr((.1+k*.55,0,.95),(.1+(k+1)*.55,0,.95),.045,'lack',srgb('#c81d1a') if k%2==0 else srgb('#eeeeea'),8)
                q=((t0+t1)/2,-13.);b.spot('jva',q,(0,1))
    for x,z in((-23.5,-1267.),(-296.,-1444.),(-160.,-1210.5),(-190.,-1489.)):turm(b,x,z,(-150,-1350))
    return schreibe(b,'jva')
if __name__=='__main__':
    import sys
    for n in sys.argv[1:] or('platz','schilder','jva'):globals()[n]()
