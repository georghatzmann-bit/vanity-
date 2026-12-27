# Modellbeschreibungen fuer kleinkram.py (wird dort per exec geladen)
GALV='#a9adae';ANTH='#2b2f31';WEISS='#e9e9e6';SCHW='#141516';BET='#a3a099';HOLZ='#94785a';HGRAU='#8c8579';GRUEN='#1f4a34';ROT='#b3141c';GELB='#f0b400';WARM=(1.,.80,.52);LED=(1.,.93,.80)
# ===================== Laternen =====================
@model('lamp_peitsche',(45,130,900),[('c',0,0,3.9,.085,7.8)],'knick',brech=15,licht=[0,1.72,7.86,'spot'],schatten=140)
def _(m):
    z=[0,.02,.35,.36,1.4,1.42,4.2,6.6];r=[.105,.105,.105,.082,.080,.078,.062,.050]
    if m.l==2:z=[0,1.4,6.6];r=[.1,.08,.05]
    P=[(0,0,a) for a in z]+([(0,.10,7.15),(0,.36,7.58),(0,.72,7.80),(0,1.18,7.90)] if m.l<2 else [(0,.3,7.5),(0,1.18,7.90)]);r=r+([.047,.044,.041,.036] if m.l<2 else [.045,.036]);m.tube(P,r,'galv',GALV,12)
    if m.l==0:
        m.box((0,-.080,.95),(.085,.02,.42),'galv','#9b9fa0',bev=.006);m.cyl((0,-.09,1.08),(0,-.096,1.08),.008,'guss','#3a3a3a',n=8);m.cyl((0,0,.0),(0,0,.03),.13,'galv',GALV,n=16)
        for a in range(4):m.cyl((math.cos(a*PI/2+.8)*.115,math.sin(a*PI/2+.8)*.115,.03),(math.cos(a*PI/2+.8)*.115,math.sin(a*PI/2+.8)*.115,.055),.011,'guss','#555555',n=6)
    # LED-Kofferleuchte
    k=[(1.02,.075,.050),(1.10,.10,.060),(1.40,.155,.075),(1.95,.165,.060),(2.12,.13,.035)]
    rg=[]
    for y,w,h in k:
        zc=7.915+(y-1.02)*.03;rg.append([(w*sx,y,zc+h*sz) for sx,sz in((-1,-.55),(-.86,.55),(-.45,1.),(.45,1.),(.86,.55),(1,-.55))])
    m.grid(rg[::-1],'lack','#6d7275',code=0)
    P=[(-.115,1.45,7.876),(-.115,2.02,7.893),(.115,2.02,7.893),(.115,1.45,7.876)];m.poly(P,'plastik',LED,2)
    if m.l==0:
        for i in range(5):m.box((0,1.46+i*.10,7.995),(.20,.018,.022),'lack','#62676a')
@model('lamp_led',(35,100,700),[('c',0,0,2.3,.06,4.6)],'knick',brech=12,licht=[0,0,4.52,'omni'],schatten=120)
def _(m):
    m.lathe([(.075,0),(.075,.5),(.070,.52),(.058,.56),(.054,2.6),(.046,4.18),(.046,4.22)] if m.l<2 else [(.075,0),(.046,4.2)],'lack',ANTH,12)
    if m.l==0:m.box((0,-.072,.92),(.07,.014,.34),'lack','#24282a',bev=.005);m.cyl((0,0,0),(0,0,.02),.12,'lack',ANTH,n=16)
    # Pilz: Traegerkranz, Lichtring, Deckel
    m.lathe([(.048,4.20),(.066,4.23),(.066,4.27),(.030,4.29)],'lack',ANTH,14,caps=(0,1))
    if m.l<2:
        for i in range(3):a=i*2.094+.5;c,s_=math.cos(a),math.sin(a);m.tube([(c*.05,s_*.05,4.26),(c*.17,s_*.17,4.36),(c*.20,s_*.20,4.52)],.007,'lack',ANTH,6)
    m.lathe([(.05,4.50),(.255,4.515),(.262,4.535)],'plastik',LED,24,code=2,caps=(1,0),mi=8)
    m.lathe([(.262,4.535),(.285,4.53),(.298,4.548),(.290,4.575),(.215,4.612),(.09,4.632),(.0005,4.635)] if m.l<2 else [(.262,4.535),(.298,4.548),(.0005,4.635)],'lack',ANTH,24,mi=8)
# Drei Leuchten nach den Strassenfotos von Heimsheim: Doppelkugel (Markt, Schlosshof), Glocke am Bogen (Park- und Pforzheimer Strasse), dazu lamp_led und lamp_peitsche
@model('lamp_kugel2',(30,90,600),[('c',0,0,1.7,.06,3.4)],'knick',brech=13,licht=[0,0,3.05,'omni'],schatten=100)
def _(m):
    m.box((0,0,1.66),(.095,.095,3.32),'lack',ANTH,bev=.010);m.box((0,0,3.325),(.075,.075,.02),'lack',ANTH)
    if m.l==0:m.box((0,-.05,.90),(.07,.012,.34),'lack','#24282a');m.box((0,0,.012),(.20,.20,.024),'lack',ANTH,bev=.006)
    m.box((0,0,2.72),(.56,.045,.045),'lack',ANTH)
    for x in(-.27,.27):
        m.lathe([(.030,2.66),(.034,2.70),(.034,2.84),(.075,2.86),(.080,2.885)] if m.l<2 else [(.034,2.68),(.075,2.88)],'lack',ANTH,12,c=(x,0,0))
        k=8 if m.l==0 else 5 if m.l==1 else 3;m.lathe([(max(.0005,.20*math.sin(PI*(.12+.88*i/k))),3.06-.20*math.cos(PI*(.12+.88*i/k))) for i in range(k+1)],'plastik',(1.,.90,.74),20,code=2,c=(x,0,0),mi=6)
@model('lamp_glocke',(35,110,700),[('c',0,0,2.45,.06,4.9)],'knick',brech=13,licht=[0,.69,4.48,'omni'],schatten=120)
def _(m):
    f='#5b2a30';m.lathe([(.070,0),(.070,.55),(.050,.60),(.044,2.6),(.036,4.93),(.0005,4.96)] if m.l<2 else [(.070,0),(.036,4.95)],'lack',f,12)
    if m.l==0:m.box((0,-.068,.95),(.065,.012,.32),'lack','#4c2228',bev=.004);m.cyl((0,0,0),(0,0,.02),.12,'lack',f,n=14)
    k=9 if m.l==0 else 5 if m.l==1 else 3;B=[(0,.40-.29*math.cos(PI*i/k),4.98+.29*math.sin(PI*i/k)) for i in range(k+1)];m.tube([(0,.11,4.22)]+B+[(0,.69,4.88)],.024,'lack',f,8)
    if m.l<2:
        for z in(4.36,4.78):m.cyl((0,0,z),(0,.11,z),.012,'lack',f,n=6)
    # Glocke mit flachem Teller, unten kleine klare Birne
    m.lathe([(.024,4.93),(.075,4.90),(.115,4.84),(.120,4.76),(.108,4.68),(.150,4.615),(.310,4.570),(.312,4.555)][::-1] if m.l<2 else [(.312,4.56),(.13,4.64),(.11,4.86),(.024,4.93)],'lack',f,20,c=(0,.69,0),caps=(0,1),mi=8)
    m.lathe([(.105,4.60),(.310,4.553)][::-1],'lack','#cfc9c4',20,c=(0,.69,0),caps=(0,0),mi=8) if m.l<2 else None
    m.lathe([(.0005,4.485),(.055,4.500),(.085,4.545),(.105,4.605)] if m.l<2 else [(.0005,4.485),(.12,4.58)],'plastik',(1.,.92,.78),14,code=2,c=(0,.69,0),mi=6)
def kandelaber(m,z0,gr=1.):
    """vierseitige Altstadtlaterne, Unterkante z0"""
    g=lambda w,z:[(w*sx,w*sy,z0+z) for sx,sy in((1,1),(-1,1),(-1,-1),(1,-1))]
    a,b=.105*gr,.175*gr;m.grid([g(.05,-.06),g(a+.02,0),g(a+.02,.03)],'lack',GRUEN,caps=(1,1));m.grid([g(a,.03),g(b,.42)],'plastik',WARM,code=2,caps=(0,0))
    if m.l<2:
        for sx,sy in((1,1),(-1,1),(-1,-1),(1,-1)):m.cyl((a*sx,a*sy,z0+.02),(b*sx,b*sy,z0+.43),.010,'lack',GRUEN,n=6,caps=(0,0))
    if m.l==0:
        for k in range(4):
            sx,sy=((1,0),(0,1),(-1,0),(0,-1))[k];m.cyl((a*sx+.0*sy,a*sy,z0+.03),(b*sx,b*sy,z0+.42),.006,'lack',GRUEN,n=5,caps=(0,0))
    m.grid([g(b+.035,.41),g(b+.045,.43),g(b+.03,.455),g(b*.55,.56),g(.045,.60)],'lack','#23302b',caps=(1,1))
    if m.l<2:m.lathe([(.045,.60),(.05,.62),(.028,.64),(.026,.67),(.040,.69),(.018,.72),(.0005,.78)],'lack','#23302b',10,c=(0,0,z0))
@model('lamp_altstadt',(30,90,600),[('c',0,0,1.8,.08,3.6)],'knick',brech=14,licht=[0,0,3.62,'omni'],schatten=100)
def _(m):
    p=[(.155,0),(.155,.10),(.135,.13),(.125,.40),(.140,.43),(.140,.47),(.085,.56),(.078,.62),(.062,.70),(.058,1.6),(.072,1.63),(.072,1.67),(.052,1.72),(.044,2.95),(.060,2.99),(.060,3.03),(.036,3.09),(.034,3.22),(.052,3.30)]
    m.lathe(p if m.l<2 else [(.15,0),(.13,.45),(.06,.65),(.04,3.3)],'lack',GRUEN,14)
    if m.l==0:
        for i in range(10):a=i*PI/5;c,s_=math.cos(a),math.sin(a);m.cyl((c*.128,s_*.128,.14),(c*.122,s_*.122,.39),.012,'lack',GRUEN,n=5,caps=(0,0))
        for s_ in(-1,1):m.cyl((0,0,2.86),(s_*.26,0,2.86),.012,'lack',GRUEN,n=6);m.lathe([(.0005,-.02),(.02,0),(.0005,.02)],'lack',GRUEN,8,c=(s_*.26,0,2.86))
    kandelaber(m,3.36)
@model('lamp_wand',(30,90,500),(),'deko',licht=[0,.78,-.30,'omni'],schatten=60)
def _(m):
    m.box((0,.012,0),(.09,.024,.46),'lack','#23302b',bev=.006);m.tube([(0,.02,.14),(0,.35,.20),(0,.62,.17),(0,.76,.06),(0,.78,-.0)],.014,'lack','#23302b',8)
    if m.l<2:m.tube([(0,.02,-.16),(0,.16,-.10),(0,.30,.06),(0,.42,.19)],.010,'lack','#23302b',6)
    m.T=Matrix.Translation(V((0,.78,-.66)));kandelaber(m,-.10,.92)
@model('lamp_flut',(80,250,1200),[('c',0,0,8,.16,16)],'fest',licht=[0,1.2,15.5,'flut'],schatten=200)
def _(m):
    m.tube([(0,0,0),(0,0,6),(0,0,16)],[.19,.15,.09],'galv',GALV,14);m.box((0,.05,15.9),(2.6,.10,.10),'galv',GALV)
    for x in(-1.05,-.35,.35,1.05):
        r=rx(-32);M=Matrix.Translation(V((x,.32,15.86)))@r;m.box((x,.32,15.86),(.56,.16,.50),'lack','#4c5154',rot=r,bev=.03);P=[M@V(q) for q in((.24,.082,-.21),(-.24,.082,-.21),(-.24,.082,.21),(.24,.082,.21))];m.poly(P,'plastik',(1,.97,.92),2)
# ===================== Schilder =====================
@model('rohr',(25,70,350),[('c',0,0,.5,.034,1.)],'knick',brech=5,schatten=70)
def _(m):
    n=m.seg(10);k=[.030,.030,.030,.030];z=[0,.03,.97,1.] if m.l<2 else [0,1.];m.grid([m.ring((0,0,q),(0,0,1),.030,n) for q in z],'galv',GALV,caps=(0,0));m.lathe([(.031,.985),(.031,1.0),(.0005,1.006)],'plastik','#3a3c3e',10,mi=4) if m.l<2 else None
def schildplatte(m,P,rueck=True):
    """P: Umriss CCW in 0..1 (x nach rechts gesehen, y nach oben); Vorderseite +Y; UV2.x: 0 = Atlasbild, 1 = Alu"""
    t=.004;rand=.022
    f=lambda u,v,y:(.5-u,y,v-.5)
    m.face([f(u,v,t) for u,v in P],[(u,1-v) for u,v in P],0,(1,1,1),0,'schild')
    n=len(P);A=[f(u,v,t) for u,v in P];B=[f(u,v,-rand if m.l==0 else -t) for u,v in P]
    for i in range(n):q=(i+1)%n;m.face([A[i],B[i],B[q],A[q]],[(0,0)]*4,1,(1,1,1),0,'schild')
    if m.l==0: # umgebogener Rand + versenkte Rueckseite
        C=[f(.5+(u-.5)*.955,.5+(v-.5)*.955,-rand) for u,v in P];D_=[f(.5+(u-.5)*.955,.5+(v-.5)*.955,-.001) for u,v in P]
        for i in range(n):q=(i+1)%n;m.face([B[i],C[i],C[q],B[q]],[(0,0)]*4,1,(1,1,1),0,'schild');m.face([C[i],D_[i],D_[q],C[q]],[(0,0)]*4,1,(1,1,1),0,'schild')
        m.face(D_[::-1],[(0,0)]*n,1,(1,1,1),0,'schild')
    else:m.face(B[::-1],[(0,0)]*n,1,(1,1,1),0,'schild')
def reg(m,n,r=.5,a0=0.):
    n=[n,max(8,n//2),max(8,n//3)][m.l] if n>12 else n;return [(.5+r*math.cos(a0+2*PI*i/n),.5+r*math.sin(a0+2*PI*i/n)) for i in range(n)]
def rund(P,r,k):
    """Ecken eines Vielecks (CCW) abrunden"""
    o=[];n=len(P)
    for i in range(n):
        p=V((*P[i],0));a=V((*P[i-1],0))-p;b=V((*P[(i+1)%n],0))-p;a.normalize();b.normalize();w=a.angle(b);d=r/math.tan(w/2)
        if k==0:o.append(tuple(p.lerp(p+(a+b)*r*.4,1.)[:2]));continue
        s,e=p+a*d,p+b*d;c=p+(a+b).normalized()*(r/math.sin(w/2));u,v=s-c,e-c;h=math.pi-w
        for j in range(k+1):t=j/k;q=(u*math.sin((1-t)*h)+v*math.sin(t*h))/math.sin(h);o.append((c.x+q.x,c.y+q.y))
    return o
SF=dict(rund=lambda m:reg(m,32),dreieck=lambda m:rund([(-.0,0.),(1.0,0.),(.5,1.)],.045,[4,2,0][m.l]),dreieck_u=lambda m:rund([(.0,1.),(.5,0.),(1.,1.)],.045,[4,2,0][m.l]),
    acht=lambda m:[(.293,0),(.707,0),(1,.293),(1,.707),(.707,1),(.293,1),(0,.707),(0,.293)],quadrat=lambda m:rund([(0,0),(1,0),(1,1),(0,1)],.055,[4,2,0][m.l]),raute=lambda m:rund([(.5,-.005),(1.005,.5),(.5,1.005),(-.005,.5)],.05,[4,2,0][m.l]),
    rect=lambda m:rund([(0,0),(1,0),(1,1),(0,1)],.035,[3,1,0][m.l]),pfeil_r=lambda m:[(0,0),(.885,0),(1,.5),(.885,1),(0,1)],pfeil_l=lambda m:[(.115,0),(1,0),(1,1),(.115,1),(0,.5)])
for _n,_f in SF.items():
    def mk(f):
        def g(m):schildplatte(m,f(m))
        return g
    model('schild_'+_n,(18,60,380) if _n!='rect' else (30,90,600),(),'knick',brech=5,ao=False,schatten=60)(mk(_f))
@model('schelle',(14,30,31),(),'knick',brech=5,ao=False,schatten=0)
def _(m):
    if m.l<2:m.cyl((0,0,-.014),(0,0,.014),.036,'galv','#8d9192',n=10,caps=(0,0));m.box((0,.030,0),(.16,.012,.028),'galv','#8d9192');m.cyl((.045,-.01,0),(.045,.036,0),.006,'galv','#777777',n=6)
@model('namensschild',(20,55,160),(),'knick',brech=5,ao=False,schatten=40)
def _(m):
    # 1 m breit (skaliert), beidseitig lesbar, Pfosten bei x=0, Schild auf +x-Seite (Godot +x)
    f=lambda u,v,y:(.5-u,y,v-.5);r=rund([(0,0),(1,0),(1,1),(0,1)],.0,0) if m.l==2 else [(.012,0),(.988,0),(1,.08),(1,.92),(.988,1),(.012,1),(0,.92),(0,.08)];t=.004
    m.T=Matrix.Translation(V((-.5-.035,0,0)))
    m.face([f(u,v,t) for u,v in r],[(u,1-v) for u,v in r],0,(1,1,1),0,'namen');b=[(1-u,v) for u,v in r][::-1];g=lambda u,v,y:(u-.5,-y,v-.5);m.face([g(u,v,t) for u,v in r],[(u,1-v) for u,v in r],0,(1,1,1),0,'namen')
    n=len(r)
    for i in range(n):q=(i+1)%n;m.face([f(*r[i],t),f(*r[i],-t),f(*r[q],-t),f(*r[q],t)],[(0,0)]*4,1,(1,1,1),0,'namen')
@model('hydrantpfosten',(18,50,120),(),'knick',brech=4,schatten=30)
def _(m):m.box((0,0,.5),(.045,.045,1.0),'galv',GALV)
@model('infotafel',(25,80,220),[('b',0,0,1.0,1.2,.16,2.0)],'fest')
def _(m):
    for x in(-.56,.56):m.box((x,0,1.0),(.10,.10,2.0),'holz',HOLZ,bev=.008,grain=True)
    m.box((0,0,1.35),(1.04,.05,.80),'holz','#83623f',bev=.004);m.tafel('info_roemer',(0,.0275,1.36),1.0,.75);m.tafel('info_stadt',(0,-.0275,1.36),1.0,.75,rz(180))
    for s_ in(-1,1):m.box((0,s_*.19,2.06),(1.42,.42,.028),'bretter','#7a6248',rot=rx(-s_*24),grain=True)
    m.box((0,0,2.155),(1.44,.07,.03),'holz','#6b5439')
@model('gantry_stiel',(90,260,1300),[('b',0,0,3.6,.42,.42,7.2)],'fest',schatten=200)
def _(m):
    m.box((0,0,3.7),(.36,.36,7.4),'galv',GALV,bev=.02);m.box((0,0,.25),(1.1,1.1,.6),'beton',BET,bev=.03)
    if m.l<2:
        for x in(-1,1):m.box((x*.26,0,.62),(.04,.30,.30),'galv',GALV)
@model('gantry_traverse',(90,260,1300),(),'deko',schatten=200)
def _(m): # 1 m Fachwerk entlang X, Mitte Hoehe 0, Hoehe 1.2, Tiefe .7
    for y in(-.35,.35):
        for z in(-.55,.55):m.box((0,y,z),(1.,.10,.10),'galv',GALV,skip='')
    if m.l<2:
        for y in(-.35,.35):m.cyl((-.5,y,-.5),(0,y,.5),.03,'galv',GALV,n=6,caps=(0,0));m.cyl((0,y,.5),(.5,y,-.5),.03,'galv',GALV,n=6,caps=(0,0))
        for z in(-.55,.55):m.cyl((-.5,-.35,z),(.5,.35,z),.025,'galv',GALV,n=5,caps=(0,0))
    if m.l==0:m.box((0,-.62,-.52),(1.,.50,.03),'galv','#8f9394')
@model('traeger',(40,120,500),[('c',0,0,.5,.06,1.)],'fest',schatten=120)
def _(m):
    # Gittermast-Traeger fuer grosse Tafeln, 1 m hoch (skaliert)
    m.cyl((0,-.06,0),(0,-.06,1),.045,'galv',GALV,n=10,caps=(0,1))
# ===================== Strassenrand =====================
@model('leitpfosten',(22,70,420),[('b',0,0,.5,.13,.10,1.)],'lose',masse=3.,brech=2.5,schatten=50)
def _(m):
    q=[(-.060,-.028),(-.040,-.050),(.040,-.050),(.060,-.028),(.060,.028),(.040,.046),(-.040,.046),(-.060,.028)] if m.l<2 else [(-.06,-.045),(.06,-.045),(.06,.045),(-.06,.045)]
    top=lambda x,y:1.02+x*.55
    band=lambda x,y,o:o+x*.55*1.0
    lv=[lambda x,y:-.15,lambda x,y:band(x,y,.70),lambda x,y:band(x,y,.93),top]
    for i,c in((0,WEISS),(1,'#0d0e0f'),(2,WEISS)):m.grid([[(x,y,lv[i](x,y)) for x,y in q],[(x,y,lv[i+1](x,y)) for x,y in q]],'plastik',c,caps=(0,1 if i==2 else 0))
    if m.l<2:
        for z in(0,):m.box((0,.049,.815),(.042,.008,.17),'plastik','#e8e4d8',code=3,bev=.004)
        for z in(.765,.865):m.cyl((0,-.050,z),(0,-.056,z),.026,'plastik','#e8e4d8',n=10,code=3)
    else:m.box((0,.046,.815),(.05,.006,.17),'plastik','#e8e4d8',code=3);m.box((0,-.046,.815),(.05,.006,.15),'plastik','#e8e4d8',code=3)
def wprofil(m,x0,x1,z0=lambda x:0.,n=1):
    # Schutzplanken-Profil A: (y, z)
    q=[(.0,.440),(.055,.455),(.083,.480),(.083,.520),(.062,.545),(.012,.572),(.0,.595),(.012,.618),(.062,.645),(.083,.670),(.083,.710),(.055,.735),(.0,.750)]
    if m.l==1:q=[q[0],q[2],q[3],q[6],q[9],q[10],q[12]]
    if m.l==2:q=[q[0],q[2],q[6],q[10],q[12]]
    X=[x0+(x1-x0)*i/n for i in range(n+1)]
    # Rueckseite entlang der Profilnormalen versetzt (6 mm), sonst flimmert der Schatten im duennen Blech
    qn=[]
    for i in range(len(q)):
        a,b=q[max(i-1,0)],q[min(i+1,len(q)-1)];d=math.hypot(b[0]-a[0],b[1]-a[1]);qn.append((q[i][0]-(b[1]-a[1])/d*.006,q[i][1]+(b[0]-a[0])/d*.006))
    vorn=q
    for s_ in(1,-1):
        q=vorn if s_>0 else qn;o=0.
        for a,b in zip(X,X[1:]):
            for i in range(len(q)-1):
                P=[(a,q[i][0]+o,q[i][1]+z0(a)),(b,q[i][0]+o,q[i][1]+z0(b)),(b,q[i+1][0]+o,q[i+1][1]+z0(b)),(a,q[i+1][0]+o,q[i+1][1]+z0(a))]
                uv=[(p[0]*.7,i*.035+(.035 if j>1 else 0)) for j,p in enumerate(P)]
                if s_>0:P=P[::-1];uv=uv[::-1]
                m.face(P,uv,'galv',GALV)
def pfosten_sigma(m,x,h=.72,y=-.16):
    if m.l<2:m.box((x,y,h/2-.3),(.055,.10,h+.6),'galv','#9a9ea0',skip='b')
    else:m.box((x,y,h/2),(.05,.08,h),'galv','#9a9ea0',skip='b')
    if m.l==0:m.box((x,y+.08,.62),(.05,.11,.14),'galv','#8f9395')
@model('planke',(40,120,700),[('b',0,0,.45,4.,.14,.9)],'fest',schatten=70)
def _(m):
    wprofil(m,-2.,2.)
    for x in(-1.,1.):pfosten_sigma(m,x)
    if m.l==0:
        for x in(-1.98,-1.90,1.98,1.90,-1.,1.):
            for z in(.52,.67):m.cyl((x,.080,z),(x,.094,z),.012,'galv','#80858a',n=6)
        m.box((-1.985,.045,.595),(.012,.09,.31),'galv','#9da1a3')
@model('planke_doppel',(40,120,700),[('b',0,0,.45,4.,.5,.9)],'fest',schatten=70)
def _(m):
    for r in(0,180):m.T=rz(r)@Matrix.Translation(V((0,.17,0)));wprofil(m,-2.,2.)
    m.T=Matrix()
    for x in(-1.,1.):pfosten_sigma(m,x,.74,0.);m.box((x,0,.60),(.05,.36,.10),'galv','#8f9395')
@model('planke_ende',(40,120,500),[('b',0,0,.3,4.,.14,.6)],'fest',schatten=70)
def _(m): # faellt zu +x hin ab
    wprofil(m,-2.,2.,lambda x:-.62*max(0,(x+2)/4)**1.3,6 if m.l==0 else 3);pfosten_sigma(m,-1.,.62)
@model('betonwand',(45,140,700),[('b',0,0,.45,4.,.5,.9)],'fest',schatten=70)
def _(m):
    q=[(-.30,-.3),(.30,-.3),(.30,.08),(.17,.33),(.11,.90),(-.11,.90),(-.17,.33),(-.30,.08)];m.prism(q,-2.,1.985,'beton',BET,ax='x')
    if m.l==0:
        for x in(-1.,1.):m.box((x,.0,.03),(.35,.62,.10),'beton','#4a4844')
@model('seilsperre',(35,100,450),[('b',0,0,.4,2.5,.1,.8)],'fest',schatten=40)
def _(m):
    m.box((0,0,.36),(.05,.10,1.0),'galv',GALV,skip='b',bev=.01)
    for z in(.36,.50,.64,.74):m.cyl((-1.25,.02 if z in(.36,.64) else -.02,z),(1.25,.02 if z in(.36,.64) else -.02,z),.0095,'galv','#8a8e90',n=6,caps=(0,0),mi=3)
# ===================== Zaeune + Mauern (Achse X, 0 = Mitte) =====================
def netz(m,x0,x1,z0,z1,lage,col='#6f7475',y=0.,kx=1.,kz=1.,code=0.):
    P=[(x1,y,z0),(x0,y,z0),(x0,y,z1),(x1,y,z1)];m.face(P,[(p[0]*kx,p[2]*kz) for p in P],lage,col,code,'netz')   # code 1 = Holz, nimmt den Farbton des Zauns an
@model('zaun_masche',(28,80,240),[('b',0,0,.6,2.5,.06,1.2)],'knick',brech=9,schatten=0)
def _(m):
    G='#2e5a40';m.cyl((-1.25,0,-.3),(-1.25,0,1.28),.021,'plastik',G,n=8);netz(m,-1.25,1.25,.03,1.22,0,'#2f5c42')
    if m.l<2:
        for z in(.06,.62,1.2):m.cyl((-1.25,.004,z),(1.25,.004,z),.0022,'plastik',G,n=3,caps=(0,0),mi=3)
@model('zaun_stab',(24,80,240),[('b',0,0,.55,2.5,.06,1.1)],'knick',brech=10,schatten=26)
def _(m):
    G='#343a3c';m.box((-1.25,-.03,.45),(.06,.04,1.5),'lack',G,bev=.004,skip='b')
    if m.l==0:
        for i in range(50):x=-1.225+i*.05;m.box((x,0,.565),(.005,.005,1.09),'lack',G,skip='b')
        for z in(.06,.26,.46,.66,.86,1.06):
            for y in(-.0055,.0055):m.box((0,y,z),(2.5,.006,.006),'lack',G)
        for z in(.12,.6,1.02):m.box((-1.25,.008,z),(.07,.035,.03),'lack','#2a2f31')
    else:netz(m,-1.25,1.25,.02,1.11,1,G,kx=1.,kz=1.)
# Ab 40 m sind Latten und Staebe schmaler als ein Bildpunkt und flimmern: dort nur noch ein ueberblendetes Netzbild (wie Maschendraht)
@model('zaun_latten',(26,40,240),[('b',0,0,.5,2.,.08,1.)],'knick',brech=6,schatten=40,latte=1)
def _(m):
    m.box((-1.,-.045,.40),(.09,.09,1.4),'holz',HOLZ,code=1,bev=.006,grain=True,skip='b')
    if m.l==2:netz(m,-1.,1.,.03,.98,4,HOLZ,code=1);return
    for z in(.26,.74):m.box((0,-.02,z),(2.,.045,.075),'holz',HOLZ,code=1,grain=True)
    for i in range(16):
        x=-.9375+i*.125;h=.96+m.rng.uniform(-.012,.012);w=.085
        m.prism([(x-w/2,.05),(x+w/2,.05),(x+w/2,h-.03),(x+w*.25,h),(x-w*.25,h),(x-w/2,h-.03)] if m.l==0 else [(x-w/2,.05),(x+w/2,.05),(x+w/2,h),(x-w/2,h)],.003,.024,'holz',HOLZ,1)
@model('zaun_jaeger',(26,40,240),[('b',0,0,.45,2.5,.08,.9)],'knick',brech=6,schatten=40,latte=1)
def _(m):
    m.cyl((-1.25,-.05,-.3),(-1.25,-.05,.98),.045,'holz',HOLZ,n=9,code=1)
    if m.l==2:netz(m,-1.25,1.25,.03,.89,5,HOLZ,kx=6.8/7,code=1);return
    for z in(.24,.66):m.cyl((-1.25,-.012,z),(1.25,-.012,z),.028,'holz',HOLZ,n=6,code=1)
    n=17
    for i in range(n):
        x=-1.25+(i+.5)*2.5/n
        for s_,y in((1,.022),(-1,.042)):
            a,b=V((x-s_*.32,y,.06)),V((x+s_*.32,y,.86))
            # nur innerhalb des Feldes zeigen
            for p,q in((a,b),(b,a)):
                if p.x<-1.25:t=(-1.25-p.x)/(q.x-p.x);p.xyz=p.lerp(q,t)
                if p.x>1.25:t=(1.25-p.x)/(q.x-p.x);p.xyz=p.lerp(q,t)
            m.cyl(a,b,.019,'holz',HOLZ,n=6 if m.l==0 else 8,code=1,caps=(1,1) if m.l==0 else (0,0),mi=4)
@model('zaun_metall',(24,40,240),[('b',0,0,.5,2.4,.06,1.)],'knick',brech=11,schatten=30)
def _(m):
    G='#24282b';m.box((-1.2,0,.36),(.05,.05,1.35),'lack',G,skip='b')
    if m.l==0:m.lathe([(.034,1.03),(.034,1.05),(.012,1.06),(.026,1.09),(.0005,1.115)],'lack',G,8,c=(-1.2,0,0))
    for z in(.16,.88):m.box((0,0,z),(2.4,.03,.014 if m.l else .012),'lack',G)
    if m.l<2:
        for i in range(19):
            x=-1.08+i*.12;m.box((x,0,.535),(.013,.013,.93),'lack',G)
            if m.l==0:m.grid([[(x-.011,-.011,1.0),(x+.011,-.011,1.0),(x+.011,.011,1.0),(x-.011,.011,1.0)],[(x,0,1.05)]*4],'lack',G,caps=(1,0))
    else:netz(m,-1.2,1.2,.06,1.0,2,G)
@model('zaun_sicht',(28,80,260),[('b',0,0,.9,1.8,.08,1.8)],'knick',brech=10,schatten=60,latte=1)
def _(m):
    m.box((-.9,0,.80),(.09,.09,2.2),'holz',HOLZ,code=1,bev=.006,grain=True,skip='b')
    if m.l<2:
        for i in range(14):m.box((0,(.012 if i%2 else -.012),.16+i*.122),(1.72,.018,.128),'holz',HOLZ,code=1,grain=True)
        for x in(-.84,.84,0):m.box((x,.03,.92),(.045,.03,1.75),'holz',HOLZ,code=1,grain=True)
    else:m.box((0,0,.94),(1.72,.03,1.72),'bretter',HOLZ,code=1,grain=True)
@model('zaun_endpfosten',(22,60,160),(),'knick',brech=8,schatten=0)
def _(m):m.box((0,-.02,.45),(.06,.06,1.5),'lack','#343a3c',bev=.004,skip='b')
def mauer(m,L,d,h,lay,col,cap=None,capcol=None,tief=.8,code=0.):
    m.box((0,0,(h-tief)/2),(L,d,h+tief),lay,col,code=code,skip='b' if cap is None else 'bt')
    if cap:m.box((0,0,h+.03),(L,d+.07,.06),cap,capcol,bev=.008)
@model('mauer_putz',(35,110,400),[('b',0,0,.5,2.,.26,1.06)],'fest',schatten=80)
def _(m):mauer(m,2.,.24,1.0,'putz','#d2ccbd','beton','#97948c',code=1.)
@model('mauer_stein',(35,110,400),[('b',0,0,.45,2.,.32,.9)],'fest',schatten=80)
def _(m):
    # Bruchsteinmauer aus braunem Heimsheimer Sandstein mit Decksteinen (Strassenfotos 2020, 2025): nie hellgelb
    mauer(m,2.,.30,.86,'naturstein','#7b7063')
    x=-1.
    r=random.Random(9)
    while x<.99:
        w=min(r.uniform(.28,.46),1.-x);w=w if 1.-x-w>.15 else 1.-x;h=r.uniform(.075,.11)
        if m.l<2:m.box((x+w/2,0,.86+h/2),(w-.012,.36,h),'stein','#857d71',bev=.014)
        x+=w
    if m.l==2:m.box((0,0,.90),(2.,.36,.09),'stein','#857d71')
@model('mauer_quader',(35,110,400),[('b',0,0,.48,2.,.32,.97)],'fest',schatten=80)
def _(m):
    # Mauer aus behauenen Sandsteinquadern in Lagen mit glatten Deckplatten: Schlossplatz (Strassenfotos 6773, 6774, 6776 von 2020). Graubraun, unten dunkler
    r=random.Random(21);Q=['#7d7365','#857b6c','#736a5e','#8a8071','#6c645a','#7a6d5e'];H=[(-.80,.02),(.02,.29),(.29,.52),(.52,.72),(.72,.885)]
    if m.l==2:m.box((0,0,.04),(2.,.30,1.69),'stein','#786f62',skip='bt');m.box((0,0,.93),(2.,.38,.09),'stein','#7f776b',skip='b');return
    m.box((0,0,.04),(2.,.272,1.69),'stein','#4b463e',skip='bt')
    for k,(z0,z1) in enumerate(H):
        x=-1.
        while x<.99:
            w=r.uniform(.30,.66)*(1.8 if m.l else 1.);w=w if 1.-x-w>.24 else 1.-x;f=(.80,.88,1.,1.,1.02)[k];c=r.choice(Q);c='#'+''.join('%02x'%min(255,int(int(c[i:i+2],16)*f*r.uniform(.95,1.05))) for i in(1,3,5))
            m.box((x+w/2,0,(z0+z1)/2),(w-.013,.30+r.uniform(-.006,.006),z1-z0-.013),'stein',c,skip='b' if k else 'bt');x+=w
    for x in(-.5,.5):m.box((x,0,.93),(.99,.38,.09),'stein',('#7f776b','#867e72')[x>0],bev=.012 if m.l==0 else 0.)
@model('mauer_beton',(35,110,400),[('b',0,0,.5,2.,.22,1.)],'fest',schatten=80)
def _(m):
    m.box((0,0,.1),(1.985,.20,1.8),'beton','#a9a69e',skip='b',bev=.012)
@model('mauer_sockel',(30,90,280),[('b',0,0,.15,2.,.22,.36)],'fest',schatten=40)
def _(m):m.box((0,0,-.15),(2.,.20,.90),'beton','#a7a49b',skip='b',bev=.012)
@model('gabione',(30,90,320),[('b',0,0,.5,2.,.5,1.)],'fest',schatten=70)
def _(m):
    m.box((0,0,.2),(1.97,.46,1.6),'naturstein','#8f8a80',skip='b',k=.9);netz(m,-1.,1.,0.,1.01,1,'#a4a8a9',.236);m.T=rz(180);netz(m,-1.,1.,0.,1.01,1,'#a4a8a9',.236);m.T=Matrix()
    if m.l==0:
        for x in(-.99,.99):
            for y in(-.235,.235):m.cyl((x,y,0),(x,y,1.02),.004,'galv',GALV,n=4,caps=(0,0))
@model('gartentor',(26,75,220),[('b',0,0,.5,1.1,.06,1.)],'knick',brech=8,schatten=40)
def _(m):
    G='#24282b'
    for x in(-.58,.58):m.box((x,0,.42),(.08,.08,1.5),'lack',G,bev=.005,skip='b');m.box((x,0,1.18),(.10,.10,.02),'lack',G)
    for z in(.10,.98):m.box((0,.0,z),(1.06,.035,.035),'lack',G)
    for x in(-.51,.51):m.box((x,0,.54),(.035,.035,.90),'lack',G)
    if m.l<2:
        for i in range(7):m.box((-.40+i*.133,0,.54),(.07 if i%2 else .014,.014,.86),'lack',G)
        m.box((.49,.03,.62),(.03,.06,.16),'alu','#9a9c9e');m.cyl((.49,.055,.66),(.38,.055,.66),.008,'alu','#b0b2b4',n=6)
    else:netz(m,-.5,.5,.1,.98,2,G)
# ===================== Tonnen und Kaesten =====================
def mgb(m,h,w,d):
    C='#3b3e40';b=lambda z,kw,kd,r,cy=0.:m.rr(w*kw,d*kd,r,z,0,cy)
    m.grid([b(.045,.72,.66,.03,.03),b(.10,.76,.72,.045,.02),b(h*.55,.86,.86,.05,.008),b(h*.80,.90,.92,.05),b(h*.80,.95,.97,.05),b(h*.90,.955,.975,.05)],'plastik',C,code=1,caps=(1,0))
    if m.l<2:m.grid([b(h*.885,1.0,1.02,.055),b(h*.915,1.0,1.02,.055)],'plastik',C,code=1,caps=(1,1))
    m.grid([b(h*.915,1.02,1.05,.06),b(h*.935,1.03,1.06,.06),b(h*.965,.98,1.0,.06),b(h*.995,.70,.74,.06),b(h,.40,.44,.05)] if m.l<2 else [b(h*.90,1.02,1.05,.06),b(h*.95,1.0,1.03,.06),b(h,.55,.6,.05)],'plastik',C,code=1,caps=(1,1))
    if m.l<2:
        m.cyl((-w*.42,-d*.60,h*.945),(w*.42,-d*.60,h*.945),.014,'plastik',C,n=8,code=1)
        for x in(-.40,-.13,.13,.40):m.box((w*x,-d*.55,h*.94),(.022,d*.12,.03),'plastik',C,code=1)
    for x in(-1,1):m.cyl((x*w*.40,-d*.33,.10),(x*w*.485,-d*.33,.10),.10,'gummi','#1c1d1e',n=16,mi=6)
    if m.l<2:m.cyl((-w*.40,-d*.33,.10),(w*.40,-d*.33,.10),.013,'galv','#777a7c',n=6)
    if m.l==0:
        for x in(-1,1):m.cyl((x*w*.485,-d*.33,.10),(x*w*.495,-d*.33,.10),.045,'plastik','#55585a',n=12)
        for x in(-.30,0.,.30):m.box((w*x,d*.44,h*.46),(.016,.016,h*.55),'plastik',C,code=1,rot=rx(-3.8))
        m.box((0,d*.535,h*.925),(w*.34,.022,.035),'plastik',C,code=1,bev=.008);m.box((0,d*.475,h*.72),(.13,.006,.07),'plastik','#e4e2da',bev=.002)
model('tonne_120',(18,50,170),[('b',0,0,.46,.46,.52,.92)],'lose',masse=11.,schatten=45)(lambda m:mgb(m,.93,.48,.55))
model('tonne_240',(18,50,170),[('b',0,0,.53,.56,.68,1.06)],'lose',masse=16.,schatten=45)(lambda m:mgb(m,1.07,.58,.70))
@model('container_1100',(25,70,220),[('b',0,0,.72,1.36,1.0,1.36)],'lose',masse=70.,schatten=60)
def _(m):
    C='#3b3e40';b=lambda z,w,d,cy=0.:m.rr(w,d,.05,z,0,cy);m.grid([b(.22,1.10,.80),b(.30,1.18,.86),b(1.02,1.32,1.02),b(1.02,1.38,1.08),b(1.12,1.38,1.08)],'plastik',C,code=1,caps=(1,1))
    P=[(.54,1.12),(.50,1.25),(.30,1.37),(0,1.42),(-.30,1.37),(-.52,1.24),(-.55,1.12)];m.prism([(a,b_) for a,b_ in P[::-1]],-.69,.69,'plastik',C,code=1,ax='x')
    for x in(-1,1):
        for y in(-1,1):m.cyl((x*.50-.025,y*.34,.10),(x*.50+.025,y*.34,.10),.10,'gummi','#1c1d1e',n=14);m.box((x*.50,y*.34,.21),(.09,.09,.05),'galv','#777a7c')
        m.cyl((x*.70,-.30,1.02),(x*.70,.30,1.02),.018,'galv',GALV,n=8)
    if m.l==0:
        for x in(-.4,-.13,.13,.4):m.box((x,.51,.68),(.05,.03,.62),'plastik',C,code=1,rot=rx(-6))
@model('stromkasten',(22,65,220),[('b',0,0,.55,1.12,.36,1.1)],'fest',schatten=50)
def _(m):
    C='#7f8579';m.box((0,0,.02),(1.10,.34,.28),'beton',BET,bev=.01,skip='b');m.box((0,0,.62),(1.12,.33,.94),'plastik',C,bev=.012);m.box((0,0,1.11),(1.17,.39,.05),'plastik',C,bev=.014)
    if m.l<2:
        for x in(-.375,0,.375):
            m.box((x*1.0,.168,.63),(.355,.012,.86),'plastik',C,bev=.004)
            if m.l==0:
                for i in range(6):m.box((x,.176,.99-i*.016),(.24,.008,.007),'plastik','#50554c')
                for i in range(11):m.box((x-.14+i*.028,.176,.56),(.010,.008,.62),'plastik',C)
                m.box((x+.145,.182,.66),(.022,.02,.10),'plastik','#33362f',bev=.004)
        m.box((-.375,.1785,.84),(.09,.004,.07),'plastik','#e6b400')
@model('telekomkasten',(20,60,180),[('b',0,0,.5,.76,.32,1.)],'fest',schatten=45)
def _(m):
    C='#9b9d98';m.box((0,0,.5),(.75,.31,1.02),'lack',C,bev=.01,skip='b');m.box((0,0,1.035),(.80,.36,.05),'lack',C,bev=.012)
    if m.l<2:m.box((0,.158,.53),(.69,.012,.88),'lack',C,bev=.004)
    if m.l==0:
        for i in range(7):m.box((0,.166,.90-i*.018),(.42,.008,.008),'lack','#5d5f5b')
        m.box((.27,.17,.55),(.03,.022,.13),'lack','#3a3c3a',bev=.005)
@model('briefkasten',(25,70,250),[('b',0,0,.72,.48,.42,1.45)],'fest',schatten=50)
def _(m):
    m.box((0,-.03,.42),(.12,.09,.88),'lack','#3d4042',bev=.008,skip='b');q=[(-.20,.78),(.19,.78),(.19,1.36),(.16,1.42),(.08,1.46),(-.12,1.48),(-.20,1.46)];m.prism(q,-.24,.24,'lack',GELB,ax='x')
    if m.l<2:
        m.box((0,.19,1.02),(.42,.014,.40),'lack',GELB,bev=.006);m.box((0,.195,1.315),(.36,.035,.022),'lack','#1b1c1d');m.prism([(.185,1.33),(.235,1.325),(.235,1.335),(.185,1.36)],-.20,.20,'lack',GELB,ax='x');m.tafel('brief',(0,.1985,1.10),.24,.16)
        m.box((0,.199,.92),(.20,.004,.10),'plastik','#f4f4f0')
# ===================== Haltestelle, Baenke =====================
@model('wartehaus',(35,110,420),[('b',0,-.72,1.2,4.1,.12,2.4),('b',-2.0,-.05,1.2,.10,1.4,2.4),('b',2.0,-.05,1.2,.10,1.4,2.4),('b',0,-.45,.3,2.6,.4,.5)],'fest',schatten=120)
def _(m):
    G='#33393c'
    for x in(-2.,-.67,.67,2.):m.box((x,-.72,1.18),(.07,.07,2.36),'lack',G,bev=.006)
    for x in(-2.,2.):m.box((x,.60,1.18),(.07,.07,2.36),'lack',G,bev=.006);m.box((x,-.06,2.32),(.06,1.32,.07),'lack',G);m.box((x,-.06,.24),(.05,1.32,.05),'lack',G)
    for z in(.24,2.32):m.box((0,-.72,z),(4.,.05,.06),'lack',G)
    m.box((0,.60,2.32),(4.,.06,.10),'lack',G)
    q=[(-1.0+i*.2,2.40+.16*math.sin((i/10)*PI*.8+.2)) for i in range(11)];q=q if m.l==0 else q[::2]
    m.prism(q+[(a,b+.05) for a,b in q[::-1]],-2.2,2.2,'lack','#596064',ax='x')
    for x0,x1 in((-1.96,-.71),(-.63,.63),(.71,1.96)):P=[(x1,-.72,.28),(x0,-.72,.28),(x0,-.72,2.28),(x1,-.72,2.28)];m.face(P,[(p[0],p[2]) for p in P],0,'#cfe4e0',0,'glas')
    P=[(-2.,.56,.28),(-2.,-.68,.28),(-2.,-.68,2.28),(-2.,.56,2.28)];m.face(P,[(p[1],p[2]) for p in P],0,'#cfe4e0',0,'glas')
    # Plakatvitrine rechts
    m.box((2.,-.06,1.32),(.13,1.26,1.86),'lack',G,bev=.01);m.tafel('plakat_treffen',(1.931,-.06,1.32),1.10,1.68,rz(90));m.tafel('plakat_fest',(2.069,-.06,1.32),1.10,1.68,rz(-90))
    for i in range(4 if m.l<2 else 1):
        if m.l<2:m.box((0,-.60+i*.095,.46),(2.5,.075,.03),'holz','#a47c50',bev=.006,grain=True)
        else:m.box((0,-.46,.46),(2.5,.36,.03),'holz','#a47c50',grain=True)
    for x in(-1.,1.):m.box((x,-.50,.22),(.05,.30,.44),'lack',G)
    m.box((0,-.665,1.72),(.62,.03,.82),'alu','#a9acad',bev=.004);m.tafel('hs_See',(0,-.648,1.74),.50,.62)
@model('bank',(20,60,180),[('b',0,-.02,.42,1.8,.6,.84)],'fest',schatten=50)
def _(m):
    for x in(-.70,.70):
        if m.l==0:m.tube([(x,.26,0),(x,.25,.36),(x,.20,.42),(x,-.16,.40),(x,-.24,.46),(x,-.34,.84)],.021,'guss','#26292b',8);m.tube([(x,-.10,.40),(x,-.26,.0)],.021,'guss','#26292b',8);m.box((x,.26,.01),(.08,.12,.02),'guss','#26292b');m.box((x,-.26,.01),(.08,.12,.02),'guss','#26292b')
        else:m.box((x,.24,.2),(.04,.04,.4),'guss','#26292b');m.box((x,-.22,.2),(.04,.04,.4),'guss','#26292b')
    for y in(.20,.09,-.02,-.13):m.box((0,y,.455),(1.80,.092,.035),'holz','#a07045',bev=.008,grain=True)
    for y,z in((-.272,.60),(-.305,.72),(-.338,.84)):m.box((0,y,z),(1.80,.030,.095),'holz','#a07045',bev=.008,grain=True,rot=rx(15))
@model('papierkorb',(18,50,140),[('c',0,0,.5,.19,1.)],'knick',brech=6,schatten=35)
def _(m):
    m.cyl((0,-.21,-.05),(0,-.21,1.02),.028,'galv','#5c6164',n=10);m.lathe([(.15,.34),(.165,.36),(.185,.86),(.195,.87),(.195,.89),(.17,.89),(.16,.50)],'lack','#2f5b3c',16,caps=(1,1))
    if m.l<2:m.lathe([(.20,1.02),(.185,1.06),(.10,1.10),(.0005,1.115)],'lack','#2f5b3c',16,caps=(1,0));m.cyl((-.16,-.05,.88),(-.17,-.05,1.03),.008,'lack','#2f5b3c',n=6);m.cyl((.16,-.05,.88),(.17,-.05,1.03),.008,'lack','#2f5b3c',n=6)
@model('poller',(18,55,160),[('c',0,0,.45,.05,.92)],'knick',brech=9,schatten=35)
def _(m):
    for i,c in enumerate((WEISS,ROT,WEISS,ROT,WEISS)):m.cyl((0,0,i*.18),(0,0,(i+1)*.18),.045,'lack',c,n=14,caps=(0,0),code=3 if i in(1,3) and 0 else 0)
    m.lathe([(.045,.90),(.038,.93),(.0005,.945)],'lack',WEISS,14)
@model('poller_alt',(18,55,160),[('c',0,0,.45,.07,.95)],'fest',schatten=35)
def _(m):m.lathe([(.095,0),(.095,.06),(.075,.10),(.062,.60),(.080,.63),(.080,.67),(.058,.70),(.062,.76),(.082,.82),(.070,.89),(.035,.93),(.0005,.94)],'guss','#2a2d2e',16)
@model('steinblock',(25,80,220),[('b',0,0,.35,1.1,.6,.7)],'fest',schatten=60)
def _(m):
    r=random.Random(3);n=[4,3,2][m.l];bm=bmesh.new();bmesh.ops.create_cube(bm,size=1.);bmesh.ops.subdivide_edges(bm,edges=bm.edges[:],cuts=n,use_grid_fill=True)
    for v in bm.verts:
        p=v.co.copy();q=p.normalized()*.62;p=p.lerp(q,.35);k=1+.10*math.sin(p.x*7.3+1)*math.cos(p.z*6.1)+.07*math.sin(p.y*11+p.z*5);v.co=V((p.x*1.15*k,p.y*.68*k,p.z*.78*k+.30))
    for f in bm.faces:
        c=f.calc_center_median();f.normal_update();a=max(range(3),key=lambda i:abs(f.normal[i]));p,q=[(1,2),(0,2),(0,1)][a];m.face([v.co for v in f.verts],[(v.co[p]*.7,v.co[q]*.7) for v in f.verts],'stein','#aaa392')
    bm.free()
@model('fahrradbuegel',(16,45,110),[('b',0,0,.4,.85,.06,.8)],'fest',schatten=30)
def _(m):m.tube([(-.42,0,-.05),(-.42,0,.66),(-.36,0,.76),(-.27,0,.80),(.27,0,.80),(.36,0,.76),(.42,0,.66),(.42,0,-.05)],.022,'galv',GALV,8)
@model('kanaldeckel',(18,45,90),(),'deko',ao=False,schatten=0)
def _(m):
    # Begu-Deckel: Gussring, Betonfuellung, Lueftungsloecher; liegt 4 mm ueber der Fahrbahn
    n=m.seg(32,12);z=.004;R_=lambda r,zz=z:[(math.cos(2*PI*i/n)*r,math.sin(2*PI*i/n)*r,zz) for i in range(n)]
    m.grid([R_(.385,-.01),R_(.385),R_(.340)],'guss','#4c4a48',caps=(0,0));m.grid([R_(.340),R_(.336,-.002),R_(.330,-.002),R_(.326)],'guss','#161514',caps=(0,0));m.grid([R_(.326),R_(.285)],'guss','#565351',caps=(0,0));m.poly(R_(.285,.003),'beton','#8d8a83')
    if m.l<2:
        for i in range(16):a=i*PI/8;c=(math.cos(a)*.245,math.sin(a)*.245);m.poly([(c[0]+math.cos(j*PI/4)*.016,c[1]+math.sin(j*PI/4)*.016,.0045) for j in range(8)],'guss','#060606')
        for i in range(4):a=i*PI/2+.4;c,s_=math.cos(a),math.sin(a);m.poly([(c*.325-s_*.03,s_*.325+c*.03,.0048),(c*.29-s_*.03,s_*.29+c*.03,.0048),(c*.29+s_*.03,s_*.29-c*.03,.0048),(c*.325+s_*.03,s_*.325-c*.03,.0048)],'guss','#0c0c0c')
@model('gully',(18,45,90),(),'deko',ao=False,schatten=0)
def _(m):
    z=.004;m.poly([(.25,-.25,z),(.25,.25,z),(-.25,.25,z),(-.25,-.25,z)],'guss','#4d4b49')
    for i in range(7):y=-.195+i*.065;m.poly([(.20,y-.019,z+.0008),(.20,y+.019,z+.0008),(-.20,y+.019,z+.0008),(-.20,y-.019,z+.0008)],'guss','#050505')
# ===================== Feld, Wald =====================
@model('strohballen',(45,140,700),[('b',0,0,.62,1.2,1.25,1.25)],'lose',masse=240.,schatten=110)
def _(m):
    n=m.seg(28,9);r=random.Random(2);k=[1+r.uniform(-.018,.018) for _ in range(n)];C='#c0a25c';G=lambda x,q:[(x,math.cos(2*PI*i/n)*.63*q*k[i],.62+math.sin(2*PI*i/n)*.63*q*k[i]) for i in range(n)]
    m.grid([G(-.58,.93),G(-.60,.985),G(-.45,1.),G(0,1.012),G(.45,1.),G(.60,.985),G(.58,.93)] if m.l<2 else [G(-.6,1.),G(.6,1.)],'stroh',C,caps=(0,0))
    for s_ in(-1,1):
        rr=[.93,.72,.50,.28,.08] if m.l<2 else [1.,.02]
        for a,b in zip(rr,rr[1:]):
            A=G(s_*(.58 if m.l<2 else .6),a);B=G(s_*(.58+.02*(1-b)),b)
            for i in range(n):
                q=(i+1)%n;P=[A[i],A[q],B[q],B[i]];uv=[(i*.35,a*.6),(i*.35+.35,a*.6),(i*.35+.35,b*.6),(i*.35,b*.6)]
                if s_<0:P=P[::-1];uv=uv[::-1]
                m.face(P,uv,'stroh','#b3965a')
@model('siloballen',(45,140,700),[('b',0,0,.6,1.2,1.2,1.2)],'lose',masse=350.,schatten=110)
def _(m):
    n=m.seg(24,9);G=lambda x,q:[(x,math.cos(2*PI*i/n)*.61*q,.60+math.sin(2*PI*i/n)*.61*q) for i in range(n)];m.grid([G(-.60,.02),G(-.61,.6),G(-.60,.90),G(-.55,.985),G(0,1.01),G(.55,.985),G(.60,.90),G(.61,.6),G(.60,.02)] if m.l<2 else [G(-.6,1.),G(.6,1.)],'plastik','#c9d2c4',code=1,caps=(1,1))
@model('holzstapel',(35,110,420),[('b',0,0,.75,4.0,1.0,1.5)],'fest',schatten=110,ao=True)
def _(m):
    r=random.Random(11);n=[9,6,5][m.l];rows=7;z=.12
    for j in range(rows):
        x=-2.+(j%2)*.13;dz=0
        while x<1.92:
            q=r.uniform(.095,.135);
            if m.l==2:q=.19
            y0=r.uniform(-.53,-.47);c=(x+q,0,z+r.uniform(-.012,.012)+q*.9);k=[1+r.uniform(-.07,.07) for _ in range(n)];ph=r.random()*6
            ri=[(c[0]+math.cos(2*PI*i/n+ph)*q*k[i],c[2]+math.sin(2*PI*i/n+ph)*q*k[i]) for i in range(n)]
            A=[(a,y0,b) for a,b in ri];B=[(a,-y0,b) for a,b in ri];m.grid([B,A],'rinde','#6a5847',caps=(0,0))
            for P,s_ in((A,1),(B[::-1],-1)):o=[(p[0]-c[0],p[2]-c[2]) for p in P];g=r.random()*6;cg,sg=math.cos(g),math.sin(g);m.face(P,[(.5+(a*cg-b*sg)/q*.44,.5+(a*sg+b*cg)/q*.44) for a,b in o],'stirn',r.choice(['#b8936a','#c4a076','#a88258','#b08c62']))
            x+=q*2.02
        z+=.205 if m.l<2 else .36
        if m.l==2 and j>=3:break
    for x in(-2.06,2.06):
        for y in(-.35,.35):m.cyl((x,y,-.2),(x*1.02,y,1.72),.045,'rinde','#6f5c49',n=7)
@model('hochsitz',(50,150,700),[('b',0,0,2.2,1.6,1.6,4.4)],'fest',schatten=160)
def _(m):
    H='#7d6448'
    for x in(-1,1):
        for y in(-1,1):m.cyl((x*1.0,y*.95,-.2),(x*.66,y*.62,3.05),.060,'rinde','#77634e',n=8)
    for a,b in(((-.95,.9,.35),(.72,.68,2.6)),((.95,.9,.35),(-.72,.68,2.6)),((-.95,-.9,.35),(-.72,.68,2.6)),((.95,-.9,.35),(.72,.68,2.6))):m.cyl(a,b,.034,'rinde','#77634e',n=6)
    m.box((0,0,3.05),(1.5,1.5,.05),'bretter',H,grain=True)
    for x in(-.72,.72):m.box((x,0,3.55),(.03,1.44,.95),'bretter',H);m.box((x,-.55,4.35),(.03,.34,.66),'bretter',H)
    m.box((0,.72,3.55),(1.44,.03,.95),'bretter',H);m.box((-.42,-.72,3.98),(.60,.03,1.86),'bretter',H);m.box((0,0,4.76),(1.86,2.0,.04),'bretter','#5d5348',rot=rx(9),grain=True)
    for x in(-.7,.7):
        for y in(-.7,.7):m.box((x,y,3.9),(.06,.06,1.75),'holz',H)
    if m.l<2:
        for x in(.12,.60):m.cyl((x,-1.75,-.1),(x,-.74,3.2),.035,'rinde','#77634e',n=6)
        for i in range(10):t=(i+.8)/10.8;m.cyl((.10,-1.75+1.01*t,-.1+3.3*t),(.62,-1.75+1.01*t,-.1+3.3*t),.022,'holz',H,n=6)
@model('solartisch',(60,180,1400),[('b',0,0,1.3,6.1,3.0,.3)],'fest',schatten=160)
def _(m):
    # 2 x 6 Module hochkant (1.0 x 1.7), 20 Grad nach vorne (+Y) geneigt
    r=rx(-20);T=Matrix.Translation(V((0,0,1.55)))@r
    for i in range(6):
        for j in(0,1):
            c=(-2.55+i*1.02,(j-.5)*1.72);P=[T@V((c[0]+.5*a,c[1]+.85*b,.02)) for a,b in((1,-1),(1,1),(-1,1),(-1,-1))];m.face(P,[(0,0),(0,1),(1,1),(1,0)],'solar','#bcbcbc')
    m.box((0,0,1.55-.0),(6.12,3.42,.035),'alu','#8f9496',rot=r,skip='t')
    if m.l<2:
        for y in(-1.0,1.0):p=T@V((0,y,-.06));m.box(tuple(p),(6.1,.06,.08),'galv',GALV,rot=r)
    for x in(-2.0,2.0):
        for y in(-1.0,1.0):p=T@V((x,y,-.08));m.box((x,p.y,p.z/2-.15),(.08,.08,p.z+.3),'galv',GALV,skip='b')
# ===================== Sport, Spiel =====================
def tor(m,b,h,t,r=.06):
    W=WEISS;m.tube([(-b/2,0,0),(-b/2,0,h)],r,'lack',W,12);m.tube([(b/2,0,0),(b/2,0,h)],r,'lack',W,12);m.tube([(-b/2-r,0,h),(b/2+r,0,h)],r,'lack',W,12)
    for x in(-b/2,b/2):m.tube([(x,0,h),(x,-t*.45,h),(x,-t,.03)],.018,'galv',GALV,6);m.tube([(x,0,.03),(x,-t,.03)],.018,'galv',GALV,6)
    m.tube([(-b/2,-t,.03),(b/2,-t,.03)],.018,'galv',GALV,6);N='#e8e8e4'
    def q(P):
        P=[V(p) for p in P];u=(P[1]-P[0]).normalized();v=(P[3]-P[0]);v=(v-u*v.dot(u)).normalized();m.face(P,[((p-P[0]).dot(u)*.5,(p-P[0]).dot(v)*.5) for p in P],3,N,0,'netz')
    q([(b/2,-t*.45,h),(-b/2,-t*.45,h),(-b/2,-t,.03),(b/2,-t,.03)]);q([(b/2,0,h),(-b/2,0,h),(-b/2,-t*.45,h),(b/2,-t*.45,h)])
    for x in(-b/2,b/2):q([(x,-t*.45,.03),(x,-t,.03),(x,-t*.45-.01,h),(x,-t*.45,h)]);q([(x,0,.03),(x,-t*.45,.03),(x,-t*.45,h),(x,0,h)])
model('fussballtor',(45,130,500),[('c',-3.66,0,1.2,.07,2.44),('c',3.66,0,1.2,.07,2.44),('b',0,0,2.44,7.4,.12,.12)],'fest',schatten=80)(lambda m:tor(m,7.32,2.44,2.0))
model('jugendtor',(40,110,400),[('c',-2.5,0,1.,.06,2.),('c',2.5,0,1.,.06,2.),('b',0,0,2.,5.,.1,.1)],'fest',schatten=70)(lambda m:tor(m,5.,2.,1.5,.05))
@model('tennisnetz',(40,110,350),[('b',0,0,.5,12.8,.06,1.)],'fest',schatten=50)
def _(m):
    for x in(-6.4,6.4):m.cyl((x,0,-.1),(x,0,1.09),.045,'lack','#24482f',n=10)
    N=12
    for i in range(N):
        a,b=-6.4+12.8*i/N,-6.4+12.8*(i+1)/N;h=lambda x:.914+.156*(abs(x)/6.4)**1.6
        for y,o in((.006,1),(-.006,-1)):
            P=[(b if o>0 else a,y,h(b if o>0 else a)-.06),(a if o>0 else b,y,h(a if o>0 else b)-.06),(a if o>0 else b,y,h(a if o>0 else b)),(b if o>0 else a,y,h(b if o>0 else a))];m.poly(P,'plastik','#ededea')
        P=[(b,0,.02),(a,0,.02),(a,0,h(a)-.05),(b,0,h(b)-.05)];m.face(P,[(p[0]*1.6,p[2]*1.6) for p in P],3,'#1c1f1d',0,'netz')
@model('schaukel',(35,100,300),[('c',-1.7,0,1.2,.08,2.4),('c',1.7,0,1.2,.08,2.4)],'fest',schatten=80)
def _(m):
    H='#a87f52'
    for x in(-1.75,1.75):
        for y in(-1,1):m.cyl((x*1.06,y*.95,-.1),(x,0,2.45),.055,'holz',H,n=10)
    m.cyl((-1.95,0,2.42),(1.95,0,2.42),.065,'holz',H,n=12)
    for x in(-.75,.75):
        for q in(-.22,.22):m.cyl((x+q,0,2.38),(x+q,.0,.52),.006,'galv','#9a9ea0',n=4,caps=(0,0),mi=3)
        m.box((x,0,.50),(.46,.20,.045),'gummi','#1d1e20',bev=.012)
@model('spielturm',(45,130,400),[('b',0,-.6,1.2,1.5,1.5,2.4),('b',0,1.4,.7,.6,2.6,.3)],'fest',schatten=120)
def _(m):
    H='#b0854f'
    for x in(-.7,.7):
        for y in(-1.3,.1):m.box((x,y,1.55),(.10,.10,3.1),'holz',H,bev=.01,grain=True)
    m.box((0,-.6,1.42),(1.5,1.5,.06),'bretter',H,grain=True)
    for x in(-.7,.7):m.box((x,-.6,1.82),(.03,1.3,.72),'lack','#2f6fae')
    m.box((0,-1.3,1.82),(1.3,.03,.72),'lack','#d8a21c')
    for s_ in(-1,1):m.box((s_*.42,-.6,3.22),(1.10,1.9,.04),'lack','#b3282d',rot=ry(s_*38))
    # Edelstahlrutsche
    n=9;P=[]
    for i in range(n):t=i/(n-1);P.append((.1+t*2.7,1.42*(1-t)**1.35+.26 if t<1 else .26))
    for (a,za),(b,zb) in zip(P,P[1:]):
        m.poly([(.24,a,za),(.24,b,zb),(-.24,b,zb),(-.24,a,za)],'alu','#b9bdc0');m.poly([(-.24,a,za-.02),(-.24,b,zb-.02),(.24,b,zb-.02),(.24,a,za-.02)],'alu','#8b8f92')
        for s_ in(-1,1):m.box((s_*.26,(a+b)/2,(za+zb)/2+.07),(.03,math.hypot(b-a,zb-za)+.01,.17),'alu','#aeb2b5',rot=rx(math.degrees(math.atan2(zb-za,b-a))))
    m.box((0,2.75,.12),(.40,.06,.28),'galv',GALV)
    for i in range(6):m.cyl((-.3,-1.36-(5-i)*.06,.22+i*.23),(.3,-1.36-(5-i)*.06,.22+i*.23),.02,'holz',H,n=6)
    for x in(-.32,.32):m.cyl((x,-1.72,0),(x,-1.34,1.5),.03,'holz',H,n=8)
@model('federtier',(20,60,160),[('b',0,0,.5,.3,.9,.9)],'fest',schatten=40)
def _(m):
    N=40 if m.l==0 else 14;m.tube([(math.cos(i*.9)*.085,math.sin(i*.9)*.085,.03+i*.33/N) for i in range(N)],.013,'lack','#2a2c2e',5)
    m.box((0,0,.01),(.40,.40,.04),'galv',GALV);q=[(-.42,.42),(-.36,.36),(.30,.36),(.42,.52),(.55,.78),(.46,.96),(.34,.94),(.26,.72),(.05,.62),(-.22,.64),(-.40,.70),(-.50,.60)];m.prism(q,-.02,.02,'lack','#d0581e',ax='x');m.box((0,-.08,.64),(.26,.30,.035),'lack','#2f6fae',bev=.01)
    m.cyl((-.20,.28,.80),(.20,.28,.80),.016,'lack',SCHW,n=8);m.cyl((-.18,.18,.44),(.18,.18,.44),.016,'lack',SCHW,n=8)
@model('wippe',(30,90,250),[('b',0,0,.4,.3,3.,.3)],'fest',schatten=60)
def _(m):
    M=rx(11);m.T=Matrix.Translation(V((0,0,.52)))@M;m.box((0,0,0),(.16,3.4,.12),'holz','#a87f52',bev=.012,grain=True)
    for y in(-1,1):m.box((0,y*1.45,.09),(.30,.32,.03),'lack','#b3282d',bev=.01);m.tube([(-.16,y*1.16,.30),(.16,y*1.16,.30)],.014,'lack',SCHW,8);m.cyl((0,y*1.16,.05),(0,y*1.16,.30),.016,'lack',SCHW,n=8)
    m.T=Matrix();m.box((0,0,.24),(.24,.14,.50),'galv',GALV,skip='b')
@model('sandkasten',(30,90,250),(),'deko',schatten=40)
def _(m):
    for s_ in(-1,1):m.box((0,s_*1.5,.13),(3.2,.20,.30),'holz','#a87f52',bev=.012,grain=True);m.box((s_*1.5,0,.13),(.20,2.8,.30),'holz','#a87f52',bev=.012,grain=True)
    N=6
    for i in range(N):
        for j in range(N):
            h=lambda a,b:.12+.05*math.sin(a*2.1+1)*math.cos(b*2.7);x0,x1,y0,y1=[-1.42+2.84*k/N for k in(i,i+1,j,j+1)];P=[(x1,y0,h(x1,y0)),(x1,y1,h(x1,y1)),(x0,y1,h(x0,y1)),(x0,y0,h(x0,y0))];m.poly(P,'putz','#c9b283',k=1.5)
@model('picknick',(25,75,220),[('b',0,0,.4,1.9,1.5,.8)],'fest',schatten=60)
def _(m):
    H='#8d7050'
    for i in range(5):m.box((0,-.30+i*.15,.74),(1.9,.14,.042),'bretter',H,bev=.006,grain=True)
    for y in(-.68,.68):
        for q in(-.075,.075):m.box((0,y+q,.45),(1.9,.14,.042),'bretter',H,bev=.006,grain=True)
    for x in(-.68,.68):
        m.box((x,0,.69),(.09,.70,.09),'holz',H,grain=True);m.box((x,0,.38),(.09,1.5,.09),'holz',H,grain=True)
        for s_ in(-1,1):m.box((x,s_*.44,.34),(.07,.10,.80),'holz',H,rot=rx(s_*28),grain=True)
# ===================== Gewerbe, Einkauf =====================
@model('altglas',(30,90,300),[('b',0,0,.8,1.5,1.4,1.6)],'fest',schatten=90)
def _(m):
    b=lambda z,k,r=.12:m.rr(1.56*k,1.46*k,r,z);m.grid([b(.06,.94),b(.12,.98),b(1.00,1.),b(1.38,.94),b(1.62,.74,.2),b(1.72,.46,.2)] if m.l<2 else [b(.05,.96),b(1.2,1.),b(1.72,.5)],'plastik','#2f6b45',code=1,caps=(1,1))
    if m.l<2:
        for s_ in(-1,1):
            for x in(-.38,.38):m.cyl((x,s_*.66,1.28),(x,s_*.76,1.26),.115,'gummi','#111213',n=14);m.cyl((x,s_*.70,1.275),(x,s_*.765,1.262),.135,'plastik','#2a2c2d',n=14,caps=(0,0))
        m.tafel('glas',(0,.742,.80),1.3,.24);m.tube([(-.12,0,1.72),(-.12,0,1.86),(.12,0,1.86),(.12,0,1.72)],.014,'galv',GALV,6)
@model('altkleider',(30,90,250),[('b',0,0,.95,1.1,1.0,1.9)],'fest',schatten=70)
def _(m):
    C='#d9dcd8';m.box((0,0,.98),(1.15,1.05,1.80),'lack',C,code=1,bev=.02);m.box((0,.53,1.45),(.80,.06,.42),'lack','#8b8f90',bev=.012)
    if m.l<2:m.box((0,.58,1.26),(.70,.03,.03),'galv',GALV);m.box((0,.527,.75),(.86,.01,.40),'lack','#2f6b45');m.box((0,0,.06),(1.0,.9,.12),'galv','#777777')
def wagen(m,y0=0.):
    G='#b8bcbe';m.T=Matrix.Translation(V((0,y0,0)))
    for x in(-1,1):
        m.tube([(x*.23,-.42,.12),(x*.22,.44,.16),(x*.21,.46,.20)],.011,'galv',G,6);m.tube([(x*.23,-.42,.14),(x*.25,-.40,.55),(x*.26,-.46,1.0)],.011,'galv',G,6)
        for y in(-.38,.40):m.cyl((x*.24-.012,y,.06),(x*.24+.012,y,.06),.06,'gummi','#26282a',n=12)
    q=lambda P,k=2.4:m.face([V(p) for p in P],[(((V(p)-V(P[0])).dot((V(P[1])-V(P[0])).normalized()))*k,((V(p)-V(P[0])).dot((V(P[3])-V(P[0])).normalized()))*k) for p in P],1,G,0,'netz')
    A=[(-.26,-.40,.98),(.26,-.40,.98),(.20,.46,.86),(-.20,.46,.86)];B=[(-.23,-.38,.50),(.23,-.38,.50),(.17,.42,.52),(-.17,.42,.52)]
    q([B[1],B[0],B[3],B[2]])
    for i in range(4):j=(i+1)%4;q([B[i],B[j],A[j],A[i]])
    m.tube([A[3],A[0]],.006,'galv',G,5);m.tube([A[1],A[2]],.006,'galv',G,5);m.tube([A[2],A[3]],.006,'galv',G,5);m.cyl((-.27,-.47,1.0),(.27,-.47,1.0),.016,'plastik','#1f57a6',n=8,code=1);m.T=Matrix()
@model('einkaufswagen',(16,45,130),[('b',0,0,.5,.52,.9,1.)],'lose',masse=22.,schatten=30)
def _(m):wagen(m)
@model('wagenreihe',(22,60,180),[('b',0,-.1,.5,.55,3.2,1.)],'fest',schatten=40)
def _(m):
    for i in range(8 if m.l<2 else 5):wagen(m,-1.2+i*(.30 if m.l<2 else .5))
@model('wagenbox',(35,100,300),[('b',-1.3,0,1.1,.08,4.6,2.2),('b',1.3,0,1.1,.08,4.6,2.2)],'fest',schatten=90)
def _(m):
    G='#4a5054'
    for x in(-1.3,1.3):
        for y in(-2.2,0,2.2):m.box((x,y,1.1),(.07,.07,2.2),'lack',G)
        m.box((x,0,.9),(.05,4.4,.05),'lack',G);P=[(x,2.2,.25),(x,-2.2,.25),(x,-2.2,2.0),(x,2.2,2.0)];m.face(P,[(p[1],p[2]) for p in P],0,'#cfe4e0',0,'glas')
    q=[(-1.5+i*.375,2.22+.30*math.sin(i/8*PI)) for i in range(9)];m.prism(q[::-1]+[(a,b+.03) for a,b in q] if 0 else q+[(a,b+.03) for a,b in q[::-1]],-2.4,2.4,'plastik','#aebabd')
@model('schranke',(35,110,350),[('c',0,0,.5,.12,1.),('b',2.0,0,.95,3.6,.08,.12)],'knick',brech=7,schatten=60)
def _(m):
    m.box((0,0,.52),(.32,.26,1.04),'lack','#d9771c',bev=.012,skip='b');m.box((0,0,1.06),(.34,.28,.04),'lack','#3a3d3f')
    for i in range(8):m.box((.30+i*.48,.17,.93),(.48,.045,.09),'lack',WEISS if i%2 else ROT)
    m.box((-.42,.17,.93),(.6,.07,.12),'lack','#3a3d3f')
@model('notruf',(40,120,450),[('b',0,0,.8,.3,.3,1.6)],'fest',schatten=50)
def _(m):
    m.box((0,0,.80),(.30,.24,1.62),'lack','#e26a10',bev=.03,skip='b');m.box((0,.122,1.10),(.22,.012,.42),'alu','#c5c8ca',bev=.004)
    if m.l<2:m.box((0,.131,1.17),(.10,.01,.10),'plastik',SCHW);m.cyl((0,.128,1.0),(0,.14,1.0),.022,'plastik',ROT,n=10);m.box((0,.122,1.48),(.24,.006,.12),'plastik',WEISS)
@model('funkmast',(120,350,3000),[('b',0,0,6,1.2,1.2,12)],'fest',schatten=250)
def _(m):
    m.tube([(0,0,0),(0,0,12),(0,0,24),(0,0,34)],[.42,.34,.24,.14],'beton','#b4b1aa',16)
    for h in(31.6,29.0):
        m.cyl((0,0,h-1.0),(0,0,h-.96),.9,'galv',GALV,n=14)
        for i in range(3):a=i*2.094;c,s_=math.cos(a),math.sin(a);m.box((c*.75,s_*.75,h),(.16,.30,2.0),'plastik','#d5d7d5',rot=rz(math.degrees(a)),bev=.03);m.cyl((c*.1,s_*.1,h+.4),(c*.7,s_*.7,h+.4),.03,'galv',GALV,n=6);m.cyl((c*.1,s_*.1,h-.4),(c*.7,s_*.7,h-.4),.03,'galv',GALV,n=6)
    m.cyl((0,.35,26.5),(0,.62,26.5),.55,'plastik','#dcdedb',n=18);m.box((1.8,0,1.2),(1.6,2.4,2.4),'putz','#a9aba4');m.cyl((0,0,34),(0,0,36.5),.03,'galv',GALV,n=6)
@model('werbemast',(90,260,1500),[('b',0,0,4,1.2,1.2,8)],'fest',licht=None,schatten=200)
def _(m):
    for x in(-.5,.5):
        for y in(-.5,.5):m.box((x,y,7.),(.18,.18,14.),'lack','#50565a')
    for z in(3,6,9):m.box((0,0,z),(1.1,1.1,.12),'lack','#50565a')
    m.box((0,0,12.),(3.1,3.1,3.2),'lack','#123c36',bev=.04)
    for i in range(4):m.tafel('mega',tuple(rz(i*90)@V((0,1.56,12.))),2.95,1.48,rz(i*90))
# ===================== Ampel =====================
@model('ampelkopf',(40,120,600),(),'knick',brech=12,ampel=1,schatten=60)
def _(m):
    m.box((0,.0,0),(.29,.20,.96),'plastik','#16191a',bev=.025)
    m.box((0,-.02,0),(.62,.02,1.34),'plastik','#0f1112',bev=.006) if m.l<2 else m.box((0,-.02,0),(.62,.03,1.34),'plastik','#0f1112')
    for z,c,k in((.31,(1.,.05,.03),4),(0,(1.,.52,.02),5),(-.31,(.03,1.,.42),6)):
        n=m.seg(20,8);m.poly([(math.cos(-2*PI*i/n)*.10,.106,z+math.sin(-2*PI*i/n)*.10) for i in range(n)],'plastik',c,k)
        if m.l<2: # Schute
            A=[];B=[]
            for i in range(13 if m.l==0 else 7):a=math.radians(-25+230*i/(12 if m.l==0 else 6));A.append((math.cos(a)*.112,.10,z+math.sin(a)*.112));B.append((math.cos(a)*.108,.27-.10*(1-max(0,math.sin(a)))**1.5*.8,z+math.sin(a)*.108))
            for i in range(len(A)-1):P=[A[i],B[i],B[i+1],A[i+1]];m.poly(P,'plastik','#101213');m.poly([p for p in P[::-1]],'plastik','#101213')
@model('fussampel',(35,90,300),(),'knick',brech=12,ampel=1,schatten=40)
def _(m): # Fussgaenger: oben rot, unten gruen
    m.box((0,0,0),(.27,.17,.56),'plastik','#16191a',bev=.02)
    for z,c,k in((.13,(1.,.05,.03),4),(-.13,(.03,1.,.42),6)):
        n=m.seg(18,8);m.poly([(math.cos(-2*PI*i/n)*.095,.090,z+math.sin(-2*PI*i/n)*.095) for i in range(n)],'plastik',c,k)
        if m.l<2:m.box((0,.125,z+.112),(.22,.08,.012),'plastik','#101213')
@model('ampelmast',(40,120,600),[('c',0,0,1.7,.07,3.4)],'knick',brech=14,schatten=70)
def _(m):
    m.lathe([(.085,0),(.085,.03),(.070,.05),(.066,3.35),(.0005,3.40)],'lack','#5c6265',12);m.box((0,-.075,.95),(.09,.02,.32),'lack','#54595c',bev=.005) if m.l==0 else None
    m.box((0,.09,2.95),(.05,.12,.04),'lack','#3a3e40');m.box((0,.09,2.25),(.05,.12,.04),'lack','#3a3e40')
    if m.l<2:m.box((0,.085,1.05),(.10,.07,.16),'plastik',GELB,bev=.012);m.cyl((0,.12,1.05),(0,.132,1.05),.025,'plastik',ROT,n=10)
@model('ampelausleger',(45,140,700),[('c',0,0,2.7,.10,5.4)],'fest',schatten=100)
def _(m): # Arm entlang -X (Godot -x = links, ueber die Fahrbahn)
    m.tube([(0,0,0),(0,0,.5),(0,0,4.6),(-.12,0,5.2),(-.55,0,5.55),(-1.4,0,5.70),(-4.6,0,5.80)] if m.l<2 else [(0,0,0),(0,0,4.9),(-.6,0,5.6),(-4.6,0,5.8)],[.115,.105,.085,.08,.072,.066,.045] if m.l<2 else [.11,.085,.07,.045],'lack','#5c6265',12)
    m.box((-4.3,.04,5.80),(.06,.14,.06),'lack','#3a3e40')
# ===================== Lose Teile =====================
@model('pylon',(18,50,160),[('b',0,0,.02,.36,.36,.05),('c',0,0,.27,.09,.5)],'lose',masse=1.8,schatten=35)
def _(m):
    m.grid([m.rr(.36,.36,.05,0.),m.rr(.36,.36,.05,.028),m.rr(.20,.20,.09,.034)],'gummi','#d9470f',caps=(1,1));z=[.034,.14,.23,.32,.40,.48,.50];r=lambda q:.098-(q-.03)*.155
    for i,(a,b) in enumerate(zip(z,z[1:])):m.lathe([(r(a),a),(r(b),b)],'gummi' if i%2==0 else 'plastik','#dd4a10' if i%2==0 else '#ecebe6',16,caps=(0,1 if i==5 else 0),code=3 if i%2 else 0)
@model('warnbake',(22,65,220),[('b',0,0,.05,.40,.80,.10),('b',0,0,.65,.27,.06,1.1)],'lose',masse=16.,schatten=45)
def _(m):
    m.box((0,0,.055),(.40,.80,.11),'gummi','#2a2a2b',bev=.02);m.box((0,0,.60),(.05,.04,1.0),'galv',GALV);m.box((0,0,.70),(.27,.028,1.02),'plastik','#e8e6e0',bev=.008)
    u=ATL['bake_r'];m.tafel('bake_r',(0,.0155,.70),.25,1.0);m.tafel('bake_l',(0,-.0155,.70),.25,1.0,rz(180))
    m.box((0,0,1.235),(.12,.06,.05),'plastik','#1b1c1d');m.lathe([(.075,0),(.09,.02),(.09,.13),(.06,.17),(.0005,.18)],'plastik',(1.,.42,.02),14,c=(0,0,1.25),code=2.5)
@model('absperrung',(24,70,240),[('b',0,0,.5,2.,.4,1.05)],'lose',masse=14.,schatten=50)
def _(m):
    for x in(-.9,.9):m.box((x,0,.04),(.12,.62,.08),'gummi','#2a2a2b',bev=.012);m.box((x,0,.54),(.045,.045,1.0),'galv',GALV)
    m.box((0,.0,.92),(2.0,.03,.25),'plastik',WEISS,bev=.006);m.box((0,.0,.36),(2.0,.03,.12),'plastik',ROT,bev=.006)
    m.tafel('schranke',(0,.017,.92),1.98,.24);m.tafel('schranke',(0,-.017,.92),1.98,.24,rz(180))
@model('bauzaun',(26,75,260),[('b',0,0,1.0,3.5,.10,2.0)],'lose',masse=24.,schatten=60)
def _(m):
    for x in(-1.71,1.71):m.cyl((x,0,.08),(x,0,2.0),.021,'galv',GALV,n=8);m.box((x,0,.07),(.22,.68,.14),'beton','#8f8c86',bev=.012)
    for z in(.18,1.0,1.98):m.cyl((-1.71,0,z),(1.71,0,z),.017,'galv',GALV,n=8)
    netz(m,-1.70,1.70,.18,1.98,1,'#b3b7b8',kx=.55,kz=1.)
@model('kiste',(18,50,130),[('b',0,0,.14,.40,.30,.28)],'lose',masse=4.,schatten=30)
def _(m): # Getraenkekiste
    C='#b3201f'
    m.box((0,0,.02),(.40,.30,.03),'plastik',C,code=1)
    for x in(-1,1):m.box((x*.19,0,.15),(.02,.30,.27),'plastik',C,code=1,bev=.004)
    for y in(-1,1):m.box((0,y*.14,.10),(.38,.02,.18),'plastik',C,code=1,bev=.004);m.box((0,y*.14,.265),(.38,.02,.035),'plastik',C,code=1,bev=.004)
    if m.l<2:
        for i in range(5):
            for j in range(4):m.cyl((-.148+i*.074,-.105+j*.07,.03),(-.148+i*.074,-.105+j*.07,.225),.031,'plastik','#2c1a0c',n=8);m.cyl((-.148+i*.074,-.105+j*.07,.225),(-.148+i*.074,-.105+j*.07,.285),.029,'plastik','#2c1a0c',r2=.013,n=8)
@model('palette',(20,55,150),[('b',0,0,.072,1.2,.8,.144)],'lose',masse=22.,schatten=30)
def _(m):
    H='#b8935f'
    for i in range(5):m.box((0,-.33+i*.165,.133),(1.2,.12 if i%2==0 else .10,.022),'bretter',H,grain=True)
    for y in(-.35,0,.35):
        m.box((0,y,.011),(1.2,.10,.022),'bretter',H,grain=True)
        for x in(-.54,0,.54):m.box((x,y,.061),(.12,.10,.078),'holz',H)
    for x in(-.54,0,.54):m.box((x,0,.111),(.12,.8,.022),'bretter',H,grain=True)
@model('gartenstuhl',(18,50,130),[('b',0,0,.22,.5,.5,.44),('b',0,-.22,.65,.5,.06,.45)],'lose',masse=3.,schatten=35)
def _(m):
    C='#e9e7df'
    m.box((0,.02,.43),(.46,.46,.022),'plastik',C,code=1,bev=.010)
    for x in(-1,1):
        m.tube([(x*.26,.25,0),(x*.235,.22,.42),(x*.25,.20,.64)],[.017,.022,.018],'plastik',C,8,code=1);m.tube([(x*.26,-.27,0),(x*.22,-.21,.43)],[.017,.022],'plastik',C,8,code=1);m.box((x*.255,-.01,.65),(.055,.48,.018),'plastik',C,code=1,bev=.008)
    n=7
    for i in range(n):x=-.18+i*.06;m.box((x,-.255-.02*(1-abs(x)*4),.66),(.040,.012,.42),'plastik',C,code=1,rot=rx(12),bev=.004)
    m.box((0,-.30,.88),(.46,.018,.09),'plastik',C,code=1,rot=rx(12),bev=.008);m.box((0,-.215,.47),(.46,.018,.06),'plastik',C,code=1,rot=rx(12),bev=.006)
@model('gartentisch',(20,55,140),[('c',0,0,.36,.45,.72)],'lose',masse=8.,schatten=35)
def _(m):
    C='#e9e7df';m.lathe([(.43,.69),(.455,.70),(.455,.72),(.43,.726),(.0005,.728)],'plastik',C,24,code=1,caps=(1,0))
    for i in range(4):a=i*PI/2+.785;m.tube([(math.cos(a)*.40,math.sin(a)*.40,0),(math.cos(a)*.30,math.sin(a)*.30,.69)],[.018,.026],'plastik',C,8,code=1)
@model('sonnenschirm',(28,80,220),[('c',0,0,1.1,.05,2.2)],'lose',masse=9.,schatten=60)
def _(m):
    m.cyl((0,0,0),(0,0,2.5),.02,'lack',WEISS,n=8);m.lathe([(.24,0),(.25,.05),(.22,.09),(.05,.11)],'beton','#8f8c86',16,caps=(1,1));n=8;C='#b3282d'
    for i in range(n):
        a,b=2*PI*i/n,2*PI*(i+1)/n;A=(math.cos(a)*1.25,math.sin(a)*1.25,2.05);B=(math.cos(b)*1.25,math.sin(b)*1.25,2.05);t=(0,0,2.52);c=1 if i%2 else 0;m.poly([A,B,t],'putz','#e6dfcc' if not c else '#c23a2c',code=1 if not c else 0,k=2.);m.poly([B,A,t],'putz','#9c9484',k=2.);A2=(A[0],A[1],1.93);B2=(B[0],B[1],1.93);m.poly([A2,B2,B,A],'putz','#e6dfcc' if not c else '#c23a2c',k=2.);m.poly([A,B,B2,A2],'putz','#9c9484',k=2.)
@model('zaunlatte',(18,45,90),[('b',0,0,.5,.09,.025,.95)],'lose',masse=.7,schatten=25)
def _(m):m.box((0,0,.48),(.085,.021,.93),'holz',HOLZ,code=1,bev=.004,grain=True)
def bluemchen(m,r,z,farben,n,hoch=.22,seed=1):
    q=random.Random(seed);n=[n,n//2,n//4][m.l];g=[1.,1.35,1.9][m.l]
    for i in range(n):
        a=q.random()*6.28;d=math.sqrt(q.random())*r;h=z+q.uniform(.02,hoch)*(1-(d/r)**2*.5);p=V((math.cos(a)*d,math.sin(a)*d,h));blatt=q.random()<.62;s_=(q.uniform(.05,.09) if blatt else q.uniform(.028,.045))*g;nrm=V((p.x*1.6/r+q.uniform(-.6,.6),p.y*1.6/r+q.uniform(-.6,.6),q.uniform(.5,1.4))).normalized();u=nrm.orthogonal().normalized();u.rotate(Matrix.Rotation(q.random()*6.28,3,nrm));w=nrm.cross(u);c=q.choice(['#3d5a26','#4c6b2c','#2f4a20']) if blatt else q.choice(farben)
        P=[p-u*s_*1.3,p-w*s_*.55,p+u*s_*1.3,p+w*s_*.55] if blatt else [p+(u*math.cos(k*PI/2.5)+w*math.sin(k*PI/2.5))*s_*(1.) for k in range(5)]
        P=P if (P[1]-P[0]).cross(P[2]-P[0]).dot(nrm)>0 else P[::-1];m.poly(P,'plastik',c);m.poly(P[::-1],'plastik',c)
@model('blumenkuebel',(24,70,200),[('c',0,0,.3,.42,.6)],'fest',schatten=50,ao=False)
def _(m):
    m.lathe([(.32,0),(.36,.05),(.44,.44),(.48,.48),(.48,.55),(.42,.55),(.40,.48)],'stein','#a69e8c',20,caps=(1,1));bluemchen(m,.46,.50,['#c4203a','#d8447a','#e7e3dc','#c4203a'],330,.42,3)
@model('blumenkasten',(24,70,200),[('b',0,0,.25,1.2,.45,.5)],'fest',schatten=50,ao=False)
def _(m):
    m.box((0,0,.24),(1.2,.42,.48),'holz','#7d6043',bev=.012,grain=True,skip='b');m.box((0,0,.485),(1.24,.46,.03),'holz','#6d5238',bev=.006,grain=True)
    for k in(-.38,0,.38):m.T=Matrix.Translation(V((k,0,0)));bluemchen(m,.24,.47,['#e0a516','#c63d1c','#8a3fa0'],120,.32,int(k*10)+7)
    m.T=Matrix()
@model('leitergeruest',(40,110,350),[('b',0,0,1.5,2.4,.7,3.)],'fest',schatten=90)
def _(m):
    for x in(-1.2,1.2):
        for y in(-.35,.35):m.cyl((x,y,0),(x,y,4.2),.024,'galv',GALV,n=8)
    for z in(2.0,4.0):m.box((0,0,z),(2.4,.66,.05),'bretter','#9a7a50',grain=True)
    for z in(1.0,3.0,.5,2.5):m.cyl((-1.2,.35,z),(1.2,.35,z),.024,'galv',GALV,n=8)
    m.cyl((-1.2,.35,0),(1.2,.35,2.),.024,'galv',GALV,n=8)
@model('wegkreuz',(40,120,350),[('b',0,0,.9,.6,.5,1.8)],'fest',schatten=80)
def _(m):
    m.box((0,0,.15),(.95,.75,.5),'stein','#a89f8b',bev=.03,skip='b');m.box((0,0,.85),(.55,.42,.95),'stein','#b0a792',bev=.03);m.box((0,0,1.38),(.70,.55,.12),'stein','#a89f8b',bev=.03);m.box((0,0,2.15),(.17,.15,1.5),'stein','#b0a792',bev=.02);m.box((0,0,2.42),(.86,.15,.17),'stein','#b0a792',bev=.02)
@model('grenzstein',(18,50,120),[('b',0,0,.3,.22,.2,.6)],'fest',schatten=25)
def _(m):m.box((0,0,.2),(.22,.18,.85),'stein','#9d9583',bev=.03,skip='b')
@model('wegweiserpfahl',(25,75,220),[('c',0,0,1.2,.06,2.4)],'fest',schatten=50)
def _(m):
    m.cyl((0,0,-.1),(0,0,2.4),.06,'holz',HOLZ,n=12)
    for z,a,c in((2.2,20,'#e6c21c'),(2.02,-70,'#e6c21c'),(1.84,130,'#ecebe4')):
        M=Matrix.Rotation(math.radians(a),4,'Z');m.T=M;m.prism([(.05,z-.06),(.60,z-.06),(.68,z),(.60,z+.06),(.05,z+.06)],.06,.075,'lack',c)
    m.T=Matrix()
# ===================== Schwimmbecken (1 x 1, wird gestreckt) =====================
@model('becken',(30,90,320),(),'deko',schatten=0)
def _(m):
    g=lambda w,z:[(w*x,w*y,z) for x,y in((-1,-1),(1,-1),(1,1),(-1,1))]
    m.grid([g(.545,-1.3),g(.545,0),g(.5,0),g(.5,-.10)],'beton','#d9d6cd',caps=(0,0));m.poly(g(.5,-.07),'lack','#3fa9cc')
@model('becken_rund',(30,90,320),(),'deko',schatten=0)
def _(m):
    m.lathe([(.53,-1.3),(.53,0),(.5,0),(.5,-.10)],'beton','#d9d6cd',24,caps=(0,0),mi=10);n=m.seg(24,10);m.poly([(math.cos(2*PI*i/n)*.5,math.sin(2*PI*i/n)*.5,-.07) for i in range(n)],'lack','#3fa9cc')
# Nicht mehr im Spiel (war gewuerfelt, dafuer gibt es in Heimsheim keinen Beleg): Beschreibung bleibt, das Netz wird nicht mehr gebaut und nicht mehr geladen
for _n in 'absperrung bauzaun blumenkasten blumenkuebel container_1100 einkaufswagen gabione gartenstuhl gartentisch gartentor holzstapel hydrantpfosten kiste lamp_altstadt lamp_wand mauer_sockel palette poller_alt pylon siloballen sonnenschirm strohballen telekomkasten tonne_120 tonne_240 warnbake'.split():MODELS.pop(_n,None)
