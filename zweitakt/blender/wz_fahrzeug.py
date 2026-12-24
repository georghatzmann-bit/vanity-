"""Ausstellungs-Mopeds (S51/Schwalbe-Art) und rotes Loeschfahrzeug. Laengsachse +X nach vorn, Boden z=0."""
from wz_teile import *
CH='chrom';GU=srgb('#141414');AL=(.62,.63,.64);SW_=srgb('#17181a')
def loft(b,S,mat,c=None,kappen=True,weich=True,zu=True):
    """Haut ueber Querschnitte (gleiche Punktzahl, 3D). zu = geschlossener Ring"""
    S=np.asarray(S,float);m,n,_=S.shape;P=S.reshape(-1,3);F=[]
    for i in range(m-1):
        for k in range(n if zu else n-1):a,e=i*n+k,i*n+(k+1)%n;F+=[(a,e,e+n),(a,e+n,a+n)]
    F=np.array(F);q=P[F];fn=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);ce=P.mean(0)
    if ((q.mean(1)-ce)*fn).sum()<0:F=F[:,::-1];fn=-fn
    if weich:
        N=np.zeros_like(P)
        for k in range(3):np.add.at(N,F[:,k],fn)
        N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9);b.tris(P,N,P[:,[0,2]],col(c),F,mat)
    else:
        for f,g_ in zip(F,fn):b.tris(P[f],np.tile(unit(g_),(3,1)),P[f][:,[0,2]],col(c),[(0,1,2)],mat)
    if kappen and zu:
        for r_ in(S[0],S[-1]):
            d=r_.mean(0)-ce;nn=sum(np.cross(r_[i]-r_[0],r_[i+1]-r_[0]) for i in range(1,n-1));b.poly(r_ if nn@d>0 else r_[::-1],mat,c)
def oval(x,yb,zu,zo,n=14,e=2.4,neig=0.):
    """Superellipse quer zur Fahrt bei x: Halbbreite yb, Unter-/Oberkante"""
    t=np.linspace(0,2*np.pi,n+1)[:-1];h=(zo-zu)/2;m=(zo+zu)/2;ca,sa=np.cos(t),np.sin(t);p=2/e
    return [(x+neig*np.sign(s)*abs(s)**p*h,yb*np.sign(c)*abs(c)**p,m+h*np.sign(s)*abs(s)**p) for c,s in zip(ca,sa)]
def quer(b,x,z,ra,mat,c,y0,y1,n=16,ri=None):b.rohr((x,y0,z),(x,y1,z),ra,mat,c,n)
def rad(b,x,r=.285,br=.065,felge='chrom',cf=None,sp=18,nabe=.055):
    """Speichenrad um Achse y bei (x,0,r)"""
    R90=T(x,0,r,0,90)
    with b.at(R90):
        t=[(r-.065,-br*.36),(r-.045,-br*.5),(r-.02,-br*.48),(r-.004,-br*.25),(r,0),(r-.004,br*.25),(r-.02,br*.48),(r-.045,br*.5),(r-.065,br*.36)]
        b.dreh(t,'gummi',GU,28,hart=60);b.dreh([(r-.062,-br*.36),(r-.058,-br*.42),(r-.066,-br*.42),(r-.075,-br*.2),(r-.078,0),(r-.075,br*.2),(r-.066,br*.42),(r-.058,br*.42),(r-.062,br*.36)][::-1],felge,cf,28,hart=60)
        b.dreh([(r-.064,br*.4),(r-.078,.0),(r-.064,-br*.4)][::-1] if 0 else [(r-.066,-br*.4),(r-.079,0),(r-.066,br*.4)],felge,cf,28)
        b.dreh([(.012,-.07),(.02,-.07),(nabe,-.045),(nabe,.045),(.02,.07),(.012,.07)],'metall',AL,16)
        for i in range(sp):
            w=2*math.pi*i/sp;s=1 if i%2 else -1;w2=w+(.32 if (i//2)%2 else -.32);b.rohr((nabe*.95*math.cos(w),nabe*.95*math.sin(w),s*.034),((r-.076)*math.cos(w2),(r-.076)*math.sin(w2),0),.0022,'chrom',None,3,deckel=False)
def kotfl(b,x,r,a0,a1,br,mat,c,n=9,rand=.03,ab=.028):
    """Schutzblech: Bogen um (x,r) von a0 bis a1 Grad"""
    S=[]
    for w in np.linspace(math.radians(a0),math.radians(a1),n):
        R_=r+ab;q=[(-br/2,R_-rand),(-br/2*.92,R_-.006),(-br/4,R_+.008),(0,R_+.012),(br/4,R_+.008),(br/2*.92,R_-.006),(br/2,R_-rand)];S.append([(x+rr*math.cos(w),y,r+rr*math.sin(w)) for y,rr in q])
    loft(b,S,mat,c,False,True,False);loft(b,[[(p[0]*1.0,p[1]*.985,p[2]) for p in s[::-1]] for s in S],mat,c,False,True,False) if 0 else None
    P=np.array(S);m,k,_=P.shape;ce=V(x,0,r)
    for i in range(m-1):                                                 # Innenseite
        for j in range(k-1):b.poly([P[i][j],P[i][j+1],P[i+1][j+1],P[i+1][j]] if np.cross(P[i][j+1]-P[i][j],P[i+1][j]-P[i][j])@(ce-P[i][j])>0 else [P[i][j],P[i+1][j],P[i+1][j+1],P[i][j+1]],'lack_matt',SW_)
def lenker(b,x,z,br=.34,hoch=.09,c=None,zur=.10):
    p=[V(x,0,z),V(x+.01,.07,z),V(x-.01,.16,z+hoch),V(x-zur,br,z+hoch-.01)]
    for s in(-1,1):b.zug(rund([V(q[0],q[1]*s,q[2]) for q in p],.05,3),.0115,'chrom',c,8);b.rohr((x-zur*.62,s*(br-.115),z+hoch-.006),(x-zur-.003,s*(br+.01),z+hoch-.011),.017,'gummi',GU,10);b.zug([V(x-zur*.42,s*(br-.14),z+hoch-.01),V(x-.0,s*(br-.10),z+hoch-.03),V(x-.035,s*(br+.0),z+hoch-.03)],.0055,'metall',AL,5);b.rohr((x-.02,s*.19,z+hoch),(x-.03,s*(br-.02),z+hoch+.17),.005,'chrom',None,5);b.rohr((x-.024,s*(br-.02),z+hoch+.17),(x-.036,s*(br-.02),z+hoch+.17),.052,'lack_matt',SW_,14);b.rohr((x-.036,s*(br-.02),z+hoch+.17),(x-.038,s*(br-.02),z+hoch+.17),.047,'chrom',None,14)
def motor(b,x,z,c=AL):
    """Zweitaktmotor: Gehaeuse, Deckel, Kuehlrippen"""
    loft(b,[oval(x-.17,.07,z-.085,z+.055,14,3),oval(x-.13,.10,z-.10,z+.075,14,3),oval(x+.05,.105,z-.10,z+.08,14,3),oval(x+.13,.085,z-.075,z+.055,14,3)],'metall_matt',c)
    for s in(-1,1):b.rohr((x-.02,s*.09,z-.01),(x-.02,s*.128,z-.01),.078,'metall_matt',c,18,.07);b.rohr((x+.07,s*.08,z),(x+.07,s*.12,z),.05,'metall_matt',c,14,.045)
    with b.at(T(x+.055,0,z+.06,0,0,18)):
        b.rohr((0,0,0),(0,0,.17),.036,'metall_matt',[v*.6 for v in c],12)
        for i in range(8):k=.062 if i<6 else .068;b.box(-k,k,-k,k,.022+i*.018,.028+i*.018,'metall_matt',c,ohne='')
        b.rohr((0,0,.165),(0,0,.195),.012,'lack',srgb('#e8e4da'),8);b.rohr((0,0,.19),(0,0,.215),.016,'gummi',GU,8)
    b.rohr((x-.06,.0,z+.08),(x-.09,0,z+.15),.022,'metall',AL,10);b.cbox(x-.085,0,z+.12,.05,.05,.07,'metall_matt',c,bev=.006)
def auspuff(b,pts,y,r=.032):b.zug(rund([V(p[0],y*(1 if i else .4),p[1]) for i,p in enumerate(pts[:-1])],.07,4),.0155,'chrom',None,10);a,e=pts[-2],pts[-1];a=V(a[0],y,a[1]);e=V(e[0],y,e[1]);d=unit(e-a);b.rohr(a-d*.02,a+d*.05,.016,'chrom',None,14,r,deckel=False);b.rohr(a+d*.05,e,r,'chrom',None,16);b.rohr(e,e+d*.05,.011,'chrom',None,8)
def scheinwerfer(b,x,z,r=.075,c=SW_):
    with b.at(T(x,0,z,0,0,90)):b.dreh([(0,-.11),(r*.5,-.10),(r*.85,-.065),(r,-.02),(r,.012)],'lack',c,18);b.dreh([(r,.012),(r*1.05,.018),(r*.98,.03),(r*.93,.03)],'chrom',None,18);b.dreh([(r*.93,.026),(r*.6,.036),(0,.040)],'leucht_nacht',srgb('#f4f0e2'),18)
def helm(b,x,y,z,c,rz=0,offen=False):
    """Motorradhelm: Schale mit Kinnbuegel, dunkles Visier, Zierstreifen, Kantengummi"""
    with b.at(T(x,y,z,rz)):
        rg=[]
        for h,r,v in((-.115,.098,.012),(-.10,.112,.016),(-.05,.124,.018),(.0,.130,.012),(.05,.126,.004),(.095,.100,-.004),(.125,.062,-.008),(.138,.0,-.01)):rg.append([V((r*1.12+max(0,math.cos(t))*v)*math.cos(t)-.008,r*.94*math.sin(t),h) for t in np.linspace(0,2*math.pi,21)[:-1]])
        loft(b,rg,'lack',c);w=np.linspace(-1.12,1.12,13)
        vi=lambda k,h:[V((.1555+k)*math.cos(t)-.006,(.1235+k)*math.sin(t),h) for t in w]
        A=[vi(.0,-.035),vi(.006,-.02),vi(.007,.02),vi(.0,.052)]
        for p,q in zip(A[:-1],A[1:]):
            for i in range(len(w)-1):b.poly([p[i],p[i+1],q[i+1],q[i]],'chrom' if 0 else 'lack',srgb('#0c0f13'))
        for s in(-1,1):b.dreh([(.0,.012),(.016,.010),(.018,.0)],'lack_matt',srgb('#22252a'),12,(.03,s*.121,.0)) if 0 else b.cbox(.035,s*.122,-.014,.03,.012,.03,'lack_matt',srgb('#22252a'),bev=.004)
        b.zug([V(.1205*math.cos(t)*1.1,.098*math.sin(t)*1.0,-.116) for t in np.linspace(0,2*math.pi,17)],.006,'gummi',srgb('#17181a'),5)
def moped_s(b,M,c,sitz=SW_,felge=None,staender=True,kz=None,blick=0):
    """Simson-S51-artig: 16-Zoll-Raeder, Buechsentank, Sitzbank"""
    with b.at(M):
        xh,xv,r=0.,1.21,.285;rad(b,xh,r);rad(b,xv,r,.06)
        kotfl(b,xh,r,28,178,.115,'lack',c);kotfl(b,xv,r,8,160,.105,'lack',c)
        for s in(-1,1):                                                  # Gabel, Federbeine, Schwinge
            b.rohr((xv,s*.075,r),(xv-.09,s*.075,r+.27),.021,'metall_matt',AL,10);b.rohr((xv-.09,s*.075,r+.27),(xv-.185,s*.075,r+.56),.0155,'chrom',None,10);b.rohr((xv-.095,s*.075,r+.29),(xv-.15,s*.075,r+.455),.026,'gummi',GU,10)
            b.rohr((xh,s*.085,r),(.43,s*.075,.33),.015,'lack',SW_,8);b.rohr((xh+.02,s*.105,r+.03),(.10,s*.105,.655),.014,'chrom',None,8);b.zug([V(.03+.075*i/40,s*.105+.026*math.cos(i*1.05),.375+.21*i/40+.026*math.sin(i*1.05)) for i in range(41)],.0042,'chrom',None,4)
        b.rohr((xv,-.10,r),(xv,.10,r),.009,'metall',AL,8);b.rohr((xh,-.12,r),(xh,.12,r),.009,'metall',AL,8)
        b.zug([V(1.03,0,.80),V(.80,0,.76),V(.45,0,.64),V(.12,0,.62),V(-.17,0,.62)],.021,'lack',SW_,10);b.zug([V(1.0,0,.72),V(.86,0,.50),V(.72,0,.32)],.017,'lack',SW_,8);b.zug([V(.45,0,.64),V(.42,0,.35)],.017,'lack',SW_,8);b.rohr((1.05,0,.70),(1.01,0,.84),.026,'lack',SW_,12)
        # Tank
        Z=[(.985,.055,.80,.86),(.95,.105,.735,.905),(.86,.128,.70,.935),(.74,.130,.695,.930),(.62,.118,.695,.895),(.52,.09,.70,.85),(.475,.05,.72,.80)];loft(b,[oval(x,y,u,o,16,2.7) for x,y,u,o in Z],'lack',c);b.dreh([(.034,0),(.034,.018),(.0,.022)],'chrom',None,16,(.80,0,.93))
        for s in(-1,1):b.box(.66,.90,s*.1285-.004,s*.1285+.004,.80,.845,'chrom',bev=.003)
        # Sitzbank
        loft(b,[oval(x,y,.735,o,12,4) for x,y,o in((.50,.08,.79),(.46,.108,.825),(.25,.125,.832),(.06,.13,.852),(-.12,.125,.875),(-.20,.09,.865))],'leder',sitz);b.box(-.18,.48,-.118,.118,.715,.74,'lack_matt',SW_,bev=.008)
        for s in(-1,1):b.zug(rund([V(.08,s*.13,.76),V(-.15,s*.135,.78),V(-.24,s*.10,.80),V(-.24,0,.80)],.05,3),.007,'chrom',None,6)
        # Seitendeckel, Motor, Auspuff
        dk=np.array(Polygon([(.445,.425),(.445,.665),(.17,.685),(.125,.62),(.20,.44)]).buffer(-.028).buffer(.028,quad_segs=4).exterior.coords)[:-1];dm=dk.mean(0)
        for s in(-1,1):loft(b,[[(dm[0]+(x-dm[0])*k,s*(.075+t),dm[1]+(z-dm[1])*k) for x,z in dk] for t,k in((0,1.),(.026,1.),(.038,.95),(.043,.80))],'lack',c)
        motor(b,.60,.335);auspuff(b,[(.72,.44),(.80,.24),(.58,.20),(.36,.215),(-.20,.30)],.125);b.cbox(.36,0,.36,.12,.13,.2,'lack_matt',SW_,bev=.02)
        # Licht vorn/hinten, Lenker, Fussrasten
        scheinwerfer(b,1.09,.835,.078,SW_ if not blick else c);lenker(b,.985,.93);b.rohr((1.02,0,.93),(1.03,0,.952),.036,'lack_matt',SW_,16);b.rohr((1.0,.055,.915),(1.03,.055,.945),.031,'lack_matt',SW_,14)
        b.box(-.33,-.26,-.05,.05,.64,.72,'lack',SW_,bev=.01);b.box(-.342,-.328,-.045,.045,.65,.71,'leucht_nacht',srgb('#b0120c'),bev=.004)
        for s in(-1,1):b.rohr((-.24,s*.05,.70),(-.24,s*.17,.70),.006,'chrom',None,5);b.rohr((-.27,s*.17,.70),(-.22,s*.17,.70),.026,'plastik_licht',srgb('#e07a10'),12);b.rohr((1.05,s*.09,.80),(1.05,s*.20,.80),.006,'chrom',None,5);b.rohr((1.03,s*.20,.80),(1.08,s*.20,.80),.026,'plastik_licht',srgb('#e07a10'),12);b.rohr((.44,s*.08,.27),(.44,s*.24,.27),.013,'gummi',GU,8)
        if kz:
            with b.at(T(-.355,0,.52,-90,0,0)):tafel(b,kz,-.065,.065,0,.13,0.)
        b.zug(rund([V(.42,.09,.24),V(.40,.24,.012),V(.33,.25,.010)],.03,3),.008,'chrom',None,6) if staender else None
def moped_k(b,M,c,sitz=srgb('#5b3520'),kz=None):
    """Schwalbe-artig: Beinschild, grosses Vorderkotfluegel-Haus, Blechheck, Trittbretter"""
    with b.at(M):
        xh,xv,r=0.,1.21,.285;rad(b,xh,r);rad(b,xv,r,.06)
        S=[]                                                             # Vorderkotfluegel
        for w,y_,k in((-12,.066,.03),(15,.082,.05),(45,.094,.062),(75,.10,.07),(105,.10,.085),(135,.095,.09),(158,.085,.07)):
            a=math.radians(w);R_=r+k;S.append([(xv+q*math.cos(a),y,r+q*math.sin(a)) for y,q in((-y_,r-.10),(-y_,R_-.05),(-y_*.8,R_-.012),(-y_*.4,R_+.006),(0,R_+.012),(y_*.4,R_+.006),(y_*.8,R_-.012),(y_,R_-.05),(y_,r-.10))])
        loft(b,S,'lack',c,False,True,False);loft(b,[[(p[0],p[1]*.96,p[2]-.004) for p in s][::-1] for s in S],'lack_matt',SW_,False,True,False)
        for s in(-1,1):b.rohr((xv,s*.055,r),(xv-.13,s*.055,r+.10),.016,'lack',c,8);b.rohr((xv-.06,s*.066,r+.06),(xv-.13,s*.066,r+.32),.014,'chrom',None,8)
        b.rohr((1.08,0,.58),(.985,0,.93),.026,'lack',c,12)
        # Beinschild
        for sg in(1,-1):
            B_=[[(x+.012*sg,y,z) for y in np.linspace(-w,w,9) for x in[x0-.10*(abs(y)/max(w,.01))**2*.8]] for x0,w,z in((1.0,.13,.90),(1.015,.19,.84),(1.02,.225,.72),(1.0,.235,.56),(.955,.225,.40),(.90,.20,.31),(.80,.19,.265))];loft(b,[s[::sg] for s in B_],'lack',c,False,True,False)
        for s in(-1,1):b.zug(rund([V(1.0-.08,s*.13,.90),V(1.015-.08,s*.193,.84),V(1.02-.08,s*.228,.72),V(1.0-.08,s*.238,.56),V(.955-.08,s*.228,.40),V(.82,s*.20,.28)],.05,3),.007,'chrom',None,6);b.box(.36,.82,s*.155-.075,s*.155+.075,.235,.262,'gummi',GU,bev=.008);b.box(.36,.82,s*.155-.078,s*.155+.078,.222,.237,'metall_matt',AL)
        # Tunnel, Blechheck
        loft(b,[oval(x,y,u,o,12,3) for x,y,u,o in((.95,.07,.34,.52),(.80,.085,.27,.45),(.62,.10,.27,.46),(.50,.115,.29,.56))],'lack',c)
        loft(b,[oval(x,y,u,o,16,3.2) for x,y,u,o in((.52,.10,.33,.66),(.45,.150,.31,.725),(.25,.172,.33,.745),(.02,.172,.36,.735),(-.18,.150,.42,.69),(-.31,.10,.47,.60),(-.345,.05,.50,.56))],'lack',c)
        for s in(-1,1):b.zug([V(.45,s*.158,.60),V(.2,s*.178,.60),V(.0,s*.177,.59),V(-.2,s*.150,.57)],.005,'chrom',None,5)
        for i in range(5):
            for s in(-1,1):b.box(.20+i*.03,.212+i*.03,s*.172-.006,s*.172+.006,.42,.52,'lack_matt',SW_)
        loft(b,[oval(x,y,.735,o,12,4) for x,y,o in((.52,.08,.79),(.47,.12,.825),(.25,.135,.832),(.05,.135,.85),(-.14,.125,.86),(-.22,.08,.85))],'leder',sitz)
        for s in(-1,1):b.zug(rund([V(.02,s*.14,.74),V(-.20,s*.13,.77),V(-.31,s*.10,.77),V(-.31,0,.77)],.05,3),.007,'chrom',None,6)
        motor(b,.60,.225);auspuff(b,[(.74,.30),(.82,.17),(.58,.13),(.36,.15),(-.15,.23)],.12,.03)
        b.rohr((.42,-.12,.22),(xh,-.10,r),.016,'lack',SW_,8);b.rohr((.42,.12,.22),(xh,.10,r),.016,'lack',SW_,8)
        # Lenkerhaus mit Scheinwerfer
        loft(b,[oval(x,y,u,o,14,2.6) for x,y,u,o in((.88,.05,.92,.99),(.93,.085,.885,1.01),(1.0,.09,.875,1.015),(1.055,.082,.885,1.005))],'lack',c);scheinwerfer(b,1.062,.945,.075,c);lenker(b,.945,.945,.35,.05)
        b.box(-.375,-.335,-.045,.045,.545,.63,'leucht_nacht',srgb('#b0120c'),bev=.01)
        for s in(-1,1):b.rohr((.905,s*.36,.985),(.905,s*.385,.985),.027,'plastik_licht',srgb('#e07a10'),12)
        if kz:
            with b.at(T(-.365,0,.38,-90,0,0)):tafel(b,kz,-.065,.065,0,.13,0.)
        b.zug(rund([V(.40,.09,.22),V(.38,.23,.012),V(.31,.24,.010)],.03,3),.008,'chrom',None,6)
def grossrad(b,x,y,r=.5,br=.3,zw=False,cf=srgb('#c9cbcd')):
    with b.at(T(x,y,r,0,90)):
        b.dreh([(r*.58,-br/2),(r*.86,-br/2),(r*.97,-br*.42),(r,-br*.3),(r,br*.3),(r*.97,br*.42),(r*.86,br/2),(r*.58,br/2)],'gummi',GU,30,hart=50)
        for s in(-1,1):b.dreh([(0,.0),(r*.2,.0),(r*.22,.05),(r*.40,.07),(r*.52,.02),(r*.56,.0),(r*.6,.03)] if s>0 else [(r*.6,-.03),(r*.56,0),(r*.52,-.02),(r*.4,-.07),(r*.22,-.05),(r*.2,0),(0,0)],'metall_matt',cf,24,(0,0,s*br*.36),hart=60)
        for i in range(10):
            w=i*math.pi/5
            for s in(-1,1):b.rohr((r*.3*math.cos(w),r*.3*math.sin(w),s*br*.4),(r*.3*math.cos(w),r*.3*math.sin(w),s*(br*.4+.07)),.014,'metall',AL,6)
def loeschfahrzeug(b,M,n=1):
    """LF 20: Kabine mit Doppeltuer, Geraeteaufbau mit Rolllaeden, Leiter, Blaulicht"""
    RO=srgb('#b3100f');WE=srgb('#eceae4');GR=srgb('#8d9194');SC=srgb('#121314')
    with b.at(M):
        b.box(-3.7,3.4,-.45,.45,.55,.85,'lack_matt',SC)
        for x in(-2.25,2.15):
            for s in(-1,1):grossrad(b,x,s*1.02,.5,.30)
        # Kabine (x 0.7 .. 3.75)
        P=[(.72,.62),(3.68,.55),(3.80,.80),(3.80,1.45),(3.62,2.72),(3.40,2.88),(.72,2.88)];F1=Polygon([(2.55,1.62),(3.55,1.62),(3.41,2.55),(2.55,2.55)]).buffer(.03);F2=Polygon([(1.02,1.62),(2.25,1.62),(2.25,2.55),(1.02,2.55)]).buffer(.03);rk=Point(2.15,.5).buffer(.64,14)
        KS=Polygon(P).difference(rk)
        for s in(-1,1):
            with b.at(T(0,s*1.22,0,0 if s<0 else 180,0,0)@(np.eye(4) if s<0 else np.diag([-1.,1,1,1]))):
                b.platte(KS.difference(F1).difference(F2),.04,'lack',RO)
                for f in(F1,F2):b.poly([(p[0],.03,p[1]) for p in np.array(f.exterior.coords)[:-1]],'glas_fern',(.9,.9,.9))
                for x0,x1 in((.95,2.33),(2.46,3.66)):
                    for a,e in(((x0,.72 if x0<2 else 1.1),(x0,2.7)),((x1,1.2),(x1,2.7 if x1<3 else 2.6)),((x0,2.7),(x1,2.7 if x1<3 else 2.6))):b.rohr((a[0],-.002,a[1]),(e[0],-.002,e[1]),.007,'lack_matt',SC,4)
                    b.box(x0+.08 if x0<2 else x0+.06,x0+.26,-.03,-.0,1.42,1.47,'lack_matt',SC,bev=.008)
                b.box(.74,3.72,-.012,-.0,1.12,1.34,'lack',WE);b.box(.74,3.72,-.014,-.0,1.36,1.40,'lack',srgb('#d8e021'))
                b.dreh([(.0,0),(.0,0)],'lack') if 0 else None
                b.zug([V(3.62,-.0,2.35),V(3.85,-.22,2.45),V(3.86,-.24,2.0)],.014,'lack_matt',SC,6);b.box(3.80,3.88,-.36,-.14,1.95,2.38,'lack_matt',SC,bev=.03)
                t=[(2.15+.70*math.cos(w),-.02,.5+.70*math.sin(w)) for w in np.linspace(.05,math.pi-.05,16)];b.zug([V(*q) for q in t],.03,'lack_matt',SC,6)
        yb=1.2;q=[(3.68,.55),(3.80,.80),(3.80,1.45),(3.62,2.72),(3.40,2.88),(.72,2.88)]
        for i,((x0,z0),(x1,z1)) in enumerate(zip(q[:-1],q[1:])):
            if i==2:
                k=lambda t:(x0+(x1-x0)*t,z0+(z1-z0)*t);a,e=k(.12),k(.90)
                for (p,r_),y0,y1 in(((k(0),a),-yb,yb),((e,k(1)),-yb,yb),((a,e),-yb,-yb+.10),((a,e),yb-.10,yb)):b.poly([(p[0],y0,p[1]),(p[0],y1,p[1]),(r_[0],y1,r_[1]),(r_[0],y0,r_[1])],'lack',RO)
                b.poly([(a[0]-.015,-yb+.10,a[1]),(a[0]-.015,yb-.10,a[1]),(e[0]-.015,yb-.10,e[1]),(e[0]-.015,-yb+.10,e[1])],'glas_fern',(1,1,1))
                for s in(-1,1):b.zug([V(a[0]+.02,s*.15,a[1]+.02),V(a[0]-.02,s*.75,a[1]+.5)],.008,'lack_matt',SC,5)
            else:b.poly([(x0,-yb,z0),(x0,yb,z0),(x1,yb,z1),(x1,-yb,z1)],'lack',WE if i==1 else RO)
        b.box(3.72,3.90,-1.22,1.22,.48,.78,'lack',WE,bev=.04);b.box(3.795,3.83,-.62,.62,.92,1.30,'lack_matt',SC,bev=.02)
        for i in range(5):b.box(3.825,3.84,-.6,.6,.95+i*.07,.98+i*.07,'metall_matt',GR)
        for s in(-1,1):b.box(3.79,3.835,s*.92-.20,s*.92+.20,.90,1.16,'leucht_nacht',srgb('#f4f2ea'),bev=.02);b.box(3.895,3.91,s*.95-.12,s*.95+.12,.56,.68,'plastik_licht',srgb('#e07a10'),bev=.01)
        with b.at(T(3.835,0,1.36,90)):b.text('FEUERWEHR',.10,'lack',WE,.008,sp=1.)
        with b.at(T(3.915,0,.56,90)):tafel(b,'fw_kz',-.26,.26,0,.11,0.)
        # Blaulichtbalken
        b.box(2.35,2.75,-1.02,1.02,2.90,2.95,'lack_matt',SC)
        for s in(-1,1):b.box(2.38,2.72,s*.78-.24,s*.78+.24,2.94,3.10,'plastik_licht',srgb('#0a3fd0'),bev=.03)
        b.box(2.42,2.68,-.5,.5,2.94,3.06,'lack',WE,bev=.03);
        with b.at(T(2.685,0,2.965,90)):b.text('FEUERWEHR',.065,'lack',RO,.004)
        # Aufbau (x -3.75 .. .62)
        x0,x1,zt=-3.78,.62,3.05;b.box(x0,x1,-1.24,1.24,2.62,zt,'lack',RO,bev=.03);b.box(x0,x1,-1.2,1.2,.95,2.62,'lack_matt',SC,ohne='z')
        for s in(-1,1):
            with b.at(T(0,s*1.245,0,0 if s<0 else 180,0,0)@(np.eye(4) if s<0 else np.diag([-1.,1,1,1]))):
                rk=Point(-2.25,.5).buffer(.66,14);U=Polygon([(x0,.62),(x1,.62),(x1,1.12),(x0,1.12)]).difference(rk)
                for g_ in geoms(U):b.platte(g_,.05,'lack',RO)
                sp=[(x0+.06,-2.62),(-2.54,-1.30),(-1.22,.0) if 0 else (-1.22,-.42),(-.34,x1-.06)]
                for a,e in sp:
                    n_=17;z0=1.14;h=(2.60-z0)/n_
                    for i in range(n_):b.box(a,e,.0,.04,z0+i*h+.004,z0+(i+1)*h-.003,'metall_matt',GR,ohne='Y')
                    b.box((a+e)/2-.25,(a+e)/2+.25,-.025,.0,1.20,1.235,'lack_matt',SC,bev=.006);b.box(a-.05,a,-.01,.04,1.12,2.62,'lack',RO);b.box(e,e+.05,-.01,.04,1.12,2.62,'lack',RO)
                b.box(x0,x1,-.012,0,.70,.92,'lack',WE) if 0 else None
                for i in range(18):
                    xx=x0+.12+i*.24
                    if abs(xx+2.13)>.78:b.poly([(xx,-.006,.72),(xx+.12,-.006,.72),(xx+.20,-.006,.92),(xx+.08,-.006,.92)],'lack',srgb('#d8e021'))
                b.poly([(x0+.02,-.03,2.70),(x1-.02,-.03,2.70),(x1-.02,-.03,2.98),(x0+.02,-.03,2.98)],'lack',WE) if 0 else tafel(b,'fw_seite',-2.6,-.4,2.68,2.98,-.004)
                b.zug([V(-2.25+.72*math.cos(w),-.02,.5+.72*math.sin(w)) for w in np.linspace(.1,math.pi-.1,16)],.03,'lack_matt',SC,6)
        b.poly([(x0-.001,1.24,.62),(x0-.001,-1.24,.62),(x0-.001,-1.24,1.12),(x0-.001,1.24,1.12)],'lack',RO);b.poly([(x0,1.2,1.12),(x0,-1.2,1.12),(x0,-1.2,2.62),(x0,1.2,2.62)],'metall_matt',GR)
        for i in range(9):
            for s in(-1,1):y0=s*(.62);
        for i in range(8):
            w=.155*i;c_=RO if i%2 else srgb('#d8e021')
            for s in(-1,1):b.poly([(x0-.006,s*(1.2-w*.0),1.14+w*1.2),(x0-.006,s*(1.2-.35),1.14+w*1.2),(x0-.006,s*(1.2-.35),1.14+(w+.155)*1.2),(x0-.006,s*1.2,1.14+(w+.155)*1.2)][::1 if s>0 else -1],'lack',c_)
        for s in(-1,1):b.box(x0-.03,x0,s*1.0-.12,s*1.0+.12,.72,.98,'leucht_nacht',srgb('#a00f0a'),bev=.01);b.box(x0-.03,x0+.2,s*1.08-.10,s*1.08+.10,2.72,2.90,'plastik_licht',srgb('#0a3fd0'),bev=.02)
        b.box(x0-.18,x0+.1,-1.2,1.2,.45,.60,'lack_matt',SC,bev=.02)
        # Dach: Leiter, Kasten, Lichtmast
        for y in(-.62,-.22):b.box(-3.7,.4,y-.03,y+.03,3.18,3.26,'metall_matt',AL)
        for i in range(14):b.rohr((-3.6+i*.29,-.62,3.22),(-3.6+i*.29,-.22,3.22),.016,'metall',AL,6)
        b.box(-2.8,.1,.25,.95,3.06,3.36,'metall_matt',GR,bev=.02);b.rohr((.35,.0,3.05),(.35,0,3.25),.06,'metall',AL,10)
        for s in(-1,1):b.zug(rund([V(-3.7,s*1.15,3.06),V(-3.7,s*1.15,3.18),V(.4,s*1.15,3.18),V(.4,s*1.15,3.06)],.06,3),.014,'metall',AL,6)
        kol(b,-3.8,3.9,-1.24,1.24,.0,3.2)
