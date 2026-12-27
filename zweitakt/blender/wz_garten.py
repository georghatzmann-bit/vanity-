"""Schotterbeete mit Steinen, junge Baeume, Kletterwuerfel, Gabelleuchten: Teile fuer die Orte an der Hauptstrecke (nach Fotos vom McDonald's 05/2023 und KartaView 2020)."""
from wz_teile import *
def _kugel(n):
    """Ikosaeder, n mal unterteilt: Ecken auf der Einheitskugel, Dreiecke"""
    g=(1+5**.5)/2;P=[unit(p) for p in((-1,g,0),(1,g,0),(-1,-g,0),(1,-g,0),(0,-1,g),(0,1,g),(0,-1,-g),(0,1,-g),(g,0,-1),(g,0,1),(-g,0,-1),(-g,0,1))]
    F=[(0,11,5),(0,5,1),(0,1,7),(0,7,10),(0,10,11),(1,5,9),(5,11,4),(11,10,2),(10,7,6),(7,1,8),(3,9,4),(3,4,2),(3,2,6),(3,6,8),(3,8,9),(4,9,5),(2,4,11),(6,2,10),(8,6,7),(9,8,1)]
    for _ in range(n):
        M={};G=[]
        def m(a,c):
            k=(min(a,c),max(a,c))
            if k not in M:M[k]=len(P);P.append(unit(P[a]+P[c]))
            return M[k]
        for a,c,d in F:x,y,z=m(a,c),m(c,d),m(d,a);G+=[(a,x,z),(c,y,x),(d,z,y),(x,y,z)]
        F=G
    return np.array(P),np.array(F)
_KU=(_kugel(0),_kugel(1))
def stein(b,x,y,z,s,r,n=11,flach=.62,farben=None):
    """Feldstein, Bruchbrocken: Kugel mit ein paar abgeschlagenen Seiten, weiche Kanten (gemittelte Normalen), ein Drittel im Boden; s = Durchmesser, n > 11 = fein"""
    P,F=_KU[1 if n>11 else 0];P=P*np.array([[1+r.uniform(-.10,.10)] for _ in P])
    for _ in range(6):e=unit((r.gauss(0,1),r.gauss(0,1),r.gauss(.1,.9)));d=r.uniform(.52,.86);q=P@e;P=np.where((q>d)[:,None],P-np.outer(q-d,e),P)
    P=P*np.array([1.,r.uniform(.62,.92),flach*r.uniform(.85,1.2)])*s/2;a=r.uniform(0,6.28);c,q=math.cos(a),math.sin(a);P=P@np.array([[c,-q,0],[q,c,0],[0,0,1]]);P[:,2]+=s*flach*.18
    N=np.zeros_like(P);E=np.cross(P[F[:,1]]-P[F[:,0]],P[F[:,2]]-P[F[:,0]])
    for i in range(3):np.add.at(N,F[:,i],E)
    F=F[(E[:,2]>-.35*np.linalg.norm(E,axis=1))&(P[F][:,:,2].max(1)>-.01)];k=r.uniform(.78,1.14);b.tris(P+V(x,y,z),N,np.c_[P[:,0]+P[:,2]*.7+x,P[:,1]+P[:,2]*.7+y],col([v*k for v in(farben and r.choice(farben) or srgb(r.choice(STEINFARBEN)))]),F,'sandstein')
def bruchstein(b,x,y,z,s,r,farbe):
    """Kantiger Bruchbrocken wie aus dem Steinbruch (Foto McDonald's 05/2023): Huelle um 13 zufaellige Punkte, harte Flaechen mit leicht gebrochenen Kanten, 14 bis 20 Dreiecke; s = Laenge"""
    q=np.array([unit((r.gauss(0,1),r.gauss(0,1),r.gauss(0,1))) for _ in range(13)]);q/=(np.abs(q)**4).sum(1,keepdims=True)**.25          # eher Klotz als Kugel, sonst werden es spitze Scherben
    P=q*np.array([[r.uniform(.86,1.)] for _ in q])*np.array([1.,r.uniform(.66,.95),r.uniform(.58,.86)])*s/2.15
    k=r.uniform(-.5,.5);a=r.uniform(0,6.28);c,q=math.cos(a),math.sin(a);P=P@np.array([[math.cos(k),0,math.sin(k)],[0,1,0],[-math.sin(k),0,math.cos(k)]])@np.array([[c,-q,0],[q,c,0],[0,0,1]]);P[:,2]-=P[:,2].min()+s*r.uniform(.10,.22)
    F=[];E=[]
    for i in range(13):
        for j in range(i+1,13):
            for l in range(j+1,13):
                n=np.cross(P[j]-P[i],P[l]-P[i]);h=(P-P[i])@n
                if h.max()<1e-9:F.append((i,j,l));E.append(unit(n))
                elif h.min()>-1e-9:F.append((i,l,j));E.append(unit(-n))
    G=[(f,n) for f,n in zip(F,E) if P[list(f),2].max()>.0 and n[2]>-.55];m=P.mean(0);A=[P[i] for f,_ in G for i in f];N=[unit(n+.50*unit(P[i]-m)) for f,n in G for i in f];A=np.array(A);h=r.uniform(.86,1.12)
    b.tris(A+V(x,y,z),np.array(N),np.c_[A[:,0]+A[:,2]*.7+x,A[:,1]+A[:,2]*.7+y]*1.6,col([v*h for v in farbe]),np.arange(len(A)).reshape(-1,3),'sandstein')
STEINFARBEN=('#a19c93','#8f8b84','#b0aaa0','#7d7972','#9b8f80','#8a857c','#a8a49b')            # graue Kalkbrocken mit braunen Stellen (Foto McDonald's 05/2023)
def steinbeet(b,poly,hz,r,dichte=1.6,gross=.05,graeser=.35,dz=.03,frei=(),brocken=(.42,.85),halm=(.35,.75),farben=None,kies='#a19c94',bruch=False):
    """Beet aus hellem Schotter mit Bruchsteinen und Graesern. dichte = Steine je m2, gross = Anteil grosser Brocken, graeser je m2; frei = [(x,y,Radius)] ohne Steine"""
    belag(b,poly,'kies',hz,srgb(kies),dz,uvs=.5,kante=.25)      # grob: die Kachel auf doppelte Groesse, damit es Schotter ist und kein Sand
    for g_ in geoms(poly.buffer(-.22)):
        x0,y0,x1,y1=g_.bounds
        for i in range(int(g_.area*dichte*(x1-x0)*(y1-y0)/max(g_.area,.1))):
            x,y=r.uniform(x0,x1),r.uniform(y0,y1)
            if not g_.contains(Point(x,y)) or any(math.hypot(x-a,y-c)<q for a,c,q in frei):continue
            s=r.uniform(*brocken) if r.random()<gross else r.uniform(.11,.27)
            if bruch:bruchstein(b,x,y,hz(x,y)+dz,s if s>.27 else s*.92,r,r.choice(farben));continue
            stein(b,x,y,hz(x,y)+dz,s,r,15 if s>.58 else 9,farben=farben)
        for i in range(int(g_.area*graeser*(x1-x0)*(y1-y0)/max(g_.area,.1))):
            x,y=r.uniform(x0,x1),r.uniform(y0,y1)
            if g_.contains(Point(x,y)):grasbusch(b,x,y,hz(x,y)+dz-.02,r.uniform(*halm),r,5)
def jungbaum(b,x,y,z,h=4.4,kr=1.05,seed=1,c=(.95,1.,.62),stamm=srgb('#7d6650'),n=150):
    """Junger Ahorn: umwickelter Stamm, ein paar Aeste, lockere Krone aus Blattkarten"""
    r=random.Random(seed);zk=h-kr*1.25;P=[V(x,y,z-.2),V(x+r.uniform(-.03,.03),y,z+zk*.5),V(x+r.uniform(-.05,.05),y+r.uniform(-.05,.05),z+zk)];b.rohr(P[0],P[1],.075,'holz_alt',stamm,9,r1=.068,deckel=False);b.rohr(P[1],P[2],.068,'holz_alt',stamm,9,r1=.055)
    m=V(P[2][0],P[2][1],z+h-kr*1.15)
    for i in range(7):a=i*.9+r.uniform(-.2,.2);e=m+V(math.cos(a)*kr*.72,math.sin(a)*kr*.72,r.uniform(-.1,.75)*kr);b.rohr(P[2]-V(0,0,r.uniform(0,.5)),e,.03,'holz_alt',[v*.8 for v in stamm],5,r1=.010,deckel=False)
    for i in range(n):
        N=unit((r.gauss(0,1),r.gauss(0,1),r.gauss(.1,.9)));q=m+N*V(kr,kr,kr*1.12)*(r.uniform(.35,1.)**.6);karte(b,q,N+V(r.gauss(0,.6),r.gauss(0,.6),r.gauss(0,.5)),r.uniform(.42,.66)*min(1.,kr),'laub',r,c,unit(N+V(0,0,.35)))
def gabelleuchte(b,x,y,z,h=2.75,c=srgb('#7a4332'),g_=srgb('#8b9093'),licht=None):
    """Terrassenleuchte vom Foto: brauner Mast, graue Gabel, flache Schale"""
    b.rohr((x,y,z-.1),(x,y,z+h-.55),.052,'lack',c,12)
    for s in(-1,1):b.zug([V(x,y,z+h-.62),V(x+s*.07,y,z+h-.45),V(x+s*.24,y,z+h-.03)],.024,'metall_matt',g_,7)
    b.dreh([(0,h-.03),(.40,h-.02),(.42,h+.01),(.0,h+.05)],'metall_matt',g_,22,(x,y,z));b.poly([(x+.30*math.cos(t),y+.30*math.sin(t),z+h-.034) for t in np.linspace(0,-2*np.pi,17)[:-1]],'leucht_nacht',srgb('#ffe6c0'))
    if licht:b.licht((x,y,z+h-.3),licht,8.,3.,name='terrasse')
def kletterwuerfel(b,x,y,z,rz=0,nx=3,ny=2,a=1.32):
    """Klettergeruest: roter Rohrrahmen, bunte Felder, Bullaugen und Roehren-Einstieg, rostorangenes Tonnendach auf braunen Pfosten"""
    RO,GE,GR,BL,WE=(srgb(q) for q in('#c4161c','#f1bd12','#0f7a3c','#1553a4','#e9e7e2'));DA=srgb('#c4551f');PF=srgb('#7a4332');L,B,H=nx*a,ny*a,2*a+.12
    FE=[[[GR,GE,BL],[GE,RO,BL]],[[RO,GR,GE],[BL,GE,RO]]]
    with b.at(T(x,y,z,rz)):
        for i in range(nx+1):
            for j in range(ny+1):
                if 0<i<nx and 0<j<ny:continue
                b.rohr((-L/2+i*a,-B/2+j*a,0),(-L/2+i*a,-B/2+j*a,H),.045,'lack',RO,8)
        for k in range(3):
            zz=.12+k*a
            for s in(-1,1):b.rohr((-L/2,s*B/2,zz),(L/2,s*B/2,zz),.04,'lack',RO,8,deckel=False);b.rohr((s*L/2,-B/2,zz),(s*L/2,B/2,zz),.04,'lack',RO,8,deckel=False)
        for M,n,v in((T(0,-B/2,0),nx,0),(T(0,B/2,0,180),nx,1),(T(L/2,0,0,90),ny,1),(T(-L/2,0,0,-90),ny,0)):
            with b.at(M):
                for i in range(n):
                    for k in range(2):
                        c=FE[v][k][i%3];x0=-n*a/2+i*a+.05;x1=x0+a-.10;z0=.17+k*a;z1=z0+a-.10;xm,zm=(x0+x1)/2,(z0+z1)/2
                        if (i+k*2+v)%5==1 and k==0:                        # Einstieg: Loch mit dickem Ring
                            K=[(xm+.40*math.cos(t),zm-.12+.40*math.sin(t)) for t in np.linspace(0,2*np.pi,19)[:-1]];b.platte(sbox(x0,z0,x1,z1),.05,'kunststoff',c,holes=[]) if 0 else b.platte(sbox(x0,z0,x1,z1).difference(Polygon(K)),.05,'kunststoff',c)
                            with b.at(T(xm,0,zm-.12,0,90)):b.dreh([(.40,-.06),(.47,.0),(.44,.10),(.40,.10)],'kunststoff',GR if c is RO else RO,20)
                        else:
                            b.box(x0,x1,0,.05,z0,z1,'kunststoff',c)
                            if (i+k+v)%2==0:                                # gewoelbtes Bullauge
                                with b.at(T(xm,0,zm,0,90)):b.dreh([(.42,.0),(.40,.05),(.30,.13),(.16,.18),(0,.20)],'kunststoff',GE if c is not GE else [q*.9 for q in GE],20,hart=70)
        # Dach: Tonne quer, Pfosten
        for sx in(-1,1):
            for sy in(-1,1):b.box(sx*(L/2+.32)-.06,sx*(L/2+.32)+.06,sy*(B/2+.18)-.06,sy*(B/2+.18)+.06,-.1,H+.42,'lack',PF,bev=.01)
        for sx in(-1,1):b.box(sx*(L/2+.32)-.045,sx*(L/2+.32)+.045,-B/2-.42,B/2+.42,H+.36,H+.46,'lack',PF)
        W=B/2+.55;RR=lambda t:(W*math.sin(t)/math.sin(.62),H+.42+(W/math.sin(.62))*(math.cos(t)-math.cos(.62)));T_=np.linspace(-.62,.62,13);X=L/2+.72
        for i in range(12):
            (y0,z0),(y1,z1)=RR(T_[i]),RR(T_[i+1]);n0,n1=V(0,math.sin(T_[i]),math.cos(T_[i])),V(0,math.sin(T_[i+1]),math.cos(T_[i+1]));U=[(-X,y0),(X,y0),(X,y1),(-X,y1)]
            b.tris([(-X,y0,z0),(X,y0,z0),(X,y1,z1),(-X,y1,z1)],[n0,n0,n1,n1],U,col(DA),[(0,1,2),(0,2,3)],'trapez');b.tris([(-X,y0,z0-.03),(X,y0,z0-.03),(X,y1,z1-.03),(-X,y1,z1-.03)],[-n0,-n0,-n1,-n1],U,col([q*.8 for q in DA]),[(0,2,1),(0,3,2)],'lack_matt')
        for sx in(-1,1):b.zug([V(sx*X,*RR(t)) for t in T_],.035,'lack',RO,6)
        kol(b,-L/2,L/2,-B/2,B/2,-.2,H+.5)
