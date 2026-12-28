#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech, hintere Hälfte des Kleids: Sitzbank mit Mulde, weißes Heck mit schwarzem Dreieck, schwarze Abdeckung mit Haltebügel, Rücklicht, Kennzeichenhalter (kurz),
matte Seitendeckel unter der Bank, glänzender Rahmenbalken bis zum Rahmendeckel, Mulde mit Fenster, Trittbleche, Boden. Maße mm, x rechts, y vorn, z oben.
Alle Punkte sind mit den gerechneten Fotokameras aus zwei oder mehr Bildern geschnitten. Schnittstelle: RAHMEN, knoten(B), MARKEN (Sammelstelle moped_jet_plastik)."""
from moped_jet_haut import *
from moped_jet_haut import _drei
M1=V3([-1,1,1.])
def Q(*r):return [tuple(p) if p is not None else None for p in r]
def voll(k,mat,t,rand,weg,stufe=3):
    """massiver Körper aus einem Käfig: Oberseite, runde Kante rundum, Unterseite im Abstand t"""
    V,Q_,S=k.netz(stufe);N,E,*_=ecknormalen(V,Q_,S)
    if np.sum(N.mean(1)*(V[Q_].mean(1)-np.asarray(weg,float)),1).mean()<0:Q_=Q_[:,::-1];N=-N[:,::-1];E=E[:,::-1]
    nv=np.zeros_like(V);np.add.at(nv,Q_.ravel(),N.reshape(-1,3));nv/=np.linalg.norm(nv,axis=1,keepdims=True)+1e-12;p=P((_drei(Q_,N,V),mat,None))
    W,Qu,Su=k.netz(max(1,stufe-1));Nu,*_=ecknormalen(W,Qu,Su)
    if np.sum(Nu.mean(1)*(W[Qu].mean(1)-np.asarray(weg,float)),1).mean()<0:Qu=Qu[:,::-1];Nu=-Nu[:,::-1]
    nu=np.zeros_like(W);np.add.at(nu,Qu.ravel(),Nu.reshape(-1,3));nu/=np.linalg.norm(nu,axis=1,keepdims=True)+1e-12;p.add(_drei(Qu[:,::-1],-Nu[:,::-1],W-nu*t),mat)
    for L in schleifen(E):
        L=np.array(L);x=V[L];n=nv[L];d=np.roll(x,-1,0)-np.roll(x,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-12;a=np.cross(d,n);a/=np.linalg.norm(a,axis=1,keepdims=True)+1e-12;R=[];M_=[]
        for u in np.linspace(0,math.pi/2,4):R.append(x+a*rand*math.sin(u)-n*rand*(1-math.cos(u)));M_.append(n*math.cos(u)+a*math.sin(u))
        for u in np.linspace(math.pi/2,0,3):R.append(x+a*rand*math.sin(u)-n*(t-rand*(1-math.cos(u))));M_.append(-n*math.cos(u)+a*math.sin(u))
        p.add(grid_n(np.stack(R),np.stack(M_)),mat)
    return p
def misch(a,b,t):return tuple(np.asarray(a,float)*(1-t)+np.asarray(b,float)*t)
# ================================================================ Sitzbank
def bank():
    k=Kafig(True)
    R=[Q((0,47,698),(22,46,698),(43,41,694),(52,38,680),(57,36,664)),
       Q((0,14,733),(27,11,729),(50,2,716),(62,-6,690),(70,-13,652)),
       Q((0,-32,782),(33,-37,776),(61,-50,756),(74,-60,710),(84,-62,641)),
       Q((0,-74,815),(39,-81,808),(73,-98,786),(90,-112,735),(101,-112,623)),
       Q((0,-112,836),(44,-120,826),(83,-138,797),(101,-150,745),(121,-150,637)),
       Q((0,-158,843),(52,-164,836),(97,-180,812),(119,-192,747),(139,-182,658)),
       Q((0,-212,840),(58,-215,835),(109,-222,816),(131,-227,755),(154,-222,681)),
       Q((0,-265,836),(61,-266,832),(116,-270,817),(141,-273,765),(161,-274,703)),
       Q((0,-325,837),(63,-326,833),(120,-329,818),(146,-331,775),(164,-330,725)),
       Q((0,-385,848),(63,-386,844),(121,-390,829),(149,-397,795),(169,-400,755)),
       Q((0,-438,867),(60,-440,863),(116,-446,848),(148,-452,816),(164,-448,776)),
       Q((0,-490,886),(54,-491,882),(106,-492,866),(137,-490,838),(149,-480,800)),
       Q((0,-531,893),(48,-529,888),(94,-514,868),(123,-503,841),(134,-496,813))]
    # entlang der Bank ausgleichen (höchstens rund 2 mm), Flanke überall gleich gewölbt: keine Beulen in der Spiegelung
    from scipy.interpolate import UnivariateSpline
    A=np.array(R,float);t=np.r_[0,np.cumsum(np.linalg.norm(np.diff(A[:,0],axis=0),axis=1))];w=np.r_[6.,np.ones(len(A)-2),6.]
    for j in(0,1,2,4):
        for a in range(3):
            if j or a:A[:,j,a]=UnivariateSpline(t,A[:,j,a],w=w,k=4,s=len(t)*1.3**2)(t)
    d=A[:,4]-A[:,2];n=np.stack([-d[:,2],d[:,1]*0,d[:,0]],1);n/=np.linalg.norm(n,axis=1,keepdims=True);b=np.interp(-A[:,0,1],[0,60,380,450],[1.5,2.,2.5,5]);A[1:,3]=(A[:,2]*.58+A[:,4]*.42+n*b[:,None])[1:]
    A[:,0,0]=0;R=[[tuple(q) for q in z] for z in A]
    k.gitter(R);k.kante([r[2] for r in R],3);k.kante(R[0],3)
    p=haut(k,'sitz','plastik',inn='grob',weg=(0,-250,700),stufe=2,t=4,rand=2.2,flansch=12.)
    return p
# ================================================================ Heck
TIP=(146,-217,673);ECK=(154,-411,600)
LO=[(141,-697,831),(118,-742,849),(78,-800,866),(38,-850,876),(0,-868,879)]           # Rücklicht Oberkante von der Spitze nach hinten
LO_=LO
LU=[(141,-697,831),(121,-722,813),(94,-768,800),(76,-785,795),(50,-800,792),(24,-808,791),(0,-810,791)]
DR=[(127,-518,658),(143,-462,659),(151,-421,659),(153,-327,661),(157,-272,665),(156,-236,668)]
def F_z(k,x,y):
    V,*_=k.netz(3);o=V[V[:,2]>755];return float(o[np.argmin((o[:,0]-x)**2+(o[:,1]-y)**2),2])
def heck():
    k=Kafig(True)
    g=[Q((55,-708,858),(135,-698,835),(141,-697,831),(124,-704,787),(92,-702,745)),
       Q((80,-637,843),(170,-640,806),(176,-640,800),(152,-638,749),(100,-634,707)),
       Q((108,-573,829),(182,-582,797),(195,-596,783),(174,-576,727),(114,-573,677)),
       Q((139,-496,812),(174,-520,793),(208,-548,766),(192,-530,703),DR[0]),
       Q((151,-479,802),(190,-482,781),(219,-484,751),(205,-476,699),DR[1]),
       Q((169,-412,757),(191,-412,750),(216,-413,731),(206,-414,695),DR[2]),
       Q((165,-327,724),(186,-325,719),(207,-323,707),(196,-325,683),DR[3]),
       Q((161,-272,701),(176,-271,698),(191,-270,692),(182,-271,678),DR[4]),
       Q((156,-236,684),(162,-235,684),(170,-234,681),(166,-235,674),DR[5]),
       Q((147,-219,676),(148.5,-218,676),(150,-217.5,675),(149.5,-218,672.5),(148,-219,670.5))]
    k.gitter(g)
    # Deck hinten zwischen Abdeckung und Rücklicht
    k.gitter([Q(None,*g[0][:3]),Q((0,-748,868),(36,-744,865),(78,-742,860),LO[1]),Q((0,-805,877),(26,-804,876),(52,-802,873),LO[2]),Q((0,-868,879),(13,-862,879),(26,-856,878),LO[3])])
    # Streifen unter dem Rücklicht
    k.gitter([Q(*g[0][2:]),Q(LU[1],(106,-730,788),(81,-732,765)),Q(LU[2],(84,-771,797),(72,-776,790))])
    k.kante([r[2] for r in g],3);k.kante(g[4][:3],3)
    p=haut(k,'lack','plastik',weg=(0,-450,740),stufe=2,t=2.8,rand=1.4,flansch=6.)
    from moped_jet_vorn import schrift,FK
    V,Q_,_=k.netz(2);m=(V[:,0]>60)&(V[:,1]<-460)&(V[:,1]>-690)&(V[:,2]>755);V=V[m];F=Form((150,-585,815),(.45,.0,.89),[tuple(q) for q in V],glatt=0.,kern='linear')
    from moped_jet_vorn import ctech
    j=lambda a,b:schrift(F,'Jet',a,b,9.,.6,FK,'kasten',1.5,.5,du=9.)+schrift(F,'Jet',a,b,9.,.6,FK,'zinkguss',.1,.9,du=9.)
    p+=ctech(F,(-80,20),(68,-43),20.,.5,'kasten','zinkguss',2.7,.45,9.)+j((-86,52),(-20,34));p+=(ctech(F,(92,-44),(-42,17),20.,.5,'kasten','zinkguss',2.7,.45,9.)+j((112,-24),(60,10))).mir();return p
def dreieck():
    """schwarzes Feld im Heck, 3 mm tiefer, mit weißer Leiste an der Vorderkante"""
    i=lambda p,d=3.:(p[0]-d,p[1],p[2]);k=Kafig()
    k.gitter([Q(*[i(q) for q in DR]),Q((139,-476,634),(150,-442,633),(155,-405,632),(157,-345,644),(155,-290,657),(152,-250,666)),Q(i((140,-464,631)),(147,-438,615),i(ECK),i((161,-345,625)),i((156,-275,652)),i((150,-238,668)))])
    p=haut(k,'plastik','plastik',weg=(0,-380,700),stufe=2,t=2.4,rand=.6,flansch=3.)
    w=spline([V3(TIP)+[1.5,0,0],(154,-250,661),(164,-300,642),(167,-335,628),(164,-375,613),V3(ECK)+[3,0,0]],36);n=np.gradient(w,axis=0);sec=rrect(10,8,2.4,26);p.add(sweep(w,sec,up=(0,0,1)),'lack')
    p.add(tube([ECK,(140,-464,631),DR[0]],1.8,8),'plastik');return p.both()
def heckboden():
    """dunkler Boden zwischen den Unterkanten des Hecks"""
    k=Kafig(True);k.gitter([Q((0,-800,790),(34,-798,790),(74,-778,790)),Q((0,-702,752),(44,-702,752),(90,-702,747)),Q((0,-572,684),(54,-572,684),(112,-572,680)),Q((0,-520,664),(62,-520,664),(125,-519,662)),Q((0,-411,606),(75,-411,606),(151,-411,604))])
    k.gitter([Q((0,-411,606),(75,-411,606),(151,-411,604)),Q((0,-330,640),(75,-330,636),(152,-327,634)),Q((0,-256,655),(70,-256,655),(143,-253,661))])
    return haut(k,'plastik','plastik',weg=(0,-500,780),stufe=2,t=2.5,rand=.8,flansch=5.)
# ================================================================ schwarze Abdeckung hinter der Bank, Haltebügel
def abdeckung():
    k=Kafig(True)
    R=[Q((0,-536,897),(50,-533,891),(95,-518,872),(123,-507,843),(136,-500,815)),
       Q((0,-572,899),(48,-571,894),(92,-565,876),(114,-558,851),(119,-550,828)),
       Q((0,-625,902),(43,-625,898),(80,-622,881),(94,-615,861),(97,-604,839)),
       Q((0,-680,905),(35,-680,901),(62,-677,887),(73,-670,870),(75,-658,850)),
       Q((0,-728,905),(26,-727,901),(45,-723,889),(53,-717,874),(55,-708,862)),
       Q((0,-752,900),(17,-751,897),(31,-747,886),(39,-740,875),(43,-733,866)),
       Q((0,-760,884),(14,-759,882),(26,-754,875),(34,-747,870),(39,-739,866))]
    k.gitter(R);k.kante([r[2] for r in R[:4]],1.4)
    p=haut(k,'lack2','plastik',inn='grob',weg=(0,-620,850),stufe=2,t=2.6,rand=2.,flansch=8.)
    n=unit((1,-.12,.45));p+=(bolt(4,8,2,typ='inbus',m='bruenier').xf(aim(n),(83.5,-655,863))).both();return p
def buegel():
    """Haltebügel: geschwungener Flügel mit hängenden Enden auf zwei Stegen"""
    k=Kafig(True)
    v=[(0,-783,921),(28,-782,920),(56,-778,916),(88,-764,906),(114,-745,889),(124,-730,871)]
    m=[(0,-840,923),(26,-838,923),(53,-828,918),(84,-805,906),(110,-768,888),(125,-735,869)]
    h=[(0,-893,912),(22,-889,913),(44,-878,913),(76,-834,902),(105,-782,886),(124,-740,867)]
    k.gitter([v,m,h]);p=voll(k,'lack2',9.,3.6,(0,-820,700),3)
    def steg(s):
        o=[];n=6
        for i in range(n):
            t=i/(n-1);c=V3([47-7*t,-752-34*t-20*t*t,858+56*t]);a=15+4*t*t;b=8.5+1.5*t*t;e=superell(1,1,3.,20);o.append(np.stack([c[0]+e[:,0]*b*s,c[1]+e[:,1]*a,np.full(20,c[2])+e[:,1]*a*.12],1) if 1 else 0)
        return loft([r if s>0 else r[::-1] for r in o])
    p.add(steg(1),'lack2');p+=P((steg(1),'lack2',None)).mir()
    fuss=ext(rrect(26,42,8,20),0,4,1.2);
    for s in(1,-1):p.add(fuss.xf(rotm((1,0,0),-9),(s*47,-752,858)) if hasattr(fuss,'xf') else fuss,'lack2')
    return p
# ================================================================ Rücklicht
def ruecklicht():
    """ein Leuchtkörper um das ganze Heck: klares Glas, innen silberner Rillenspiegel mit orangem Blinklicht in der Spitze, Mitte rot"""
    p=P();n=46;sy=lambda L:spline(list(L)+[(-q[0],q[1],q[2]) for q in L[-2::-1]],401)[:201];O=sy(LO_);U=sy(LU);xs=np.concatenate([np.linspace(141,64,32),np.linspace(60,0,14)])
    an=lambda L:np.stack([np.interp(-xs,-L[:,0],L[:,i]) if i else xs for i in range(3)],1)
    a=an(O);b=an(U);br=np.linalg.norm(a-b,axis=1)[:,None];aus=np.stack([xs*.9,np.linspace(-10,-160,n),np.zeros(n)],1);aus/=np.linalg.norm(aus,axis=1,keepdims=True)
    def haut_(d,m,rille=0,rand=0.):
        R=[]
        for i in range(m):
            t=i/(m-1);w=rand+(1-2*rand)*t;R.append(a*(1-w)+b*w+aus*(np.sin(math.pi*w**.62)*np.minimum(br*.16,15)-np.minimum(d,br*.45)+(rille*(i%2)*np.minimum(1,br/40))))
        G=np.stack(R);return np.concatenate([G,(G[:,::-1]*[-1,1,1])[:,1:]],1)
    def g_(R,sp=30):
        g=grid(R);e=g.V[g.T];q=np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0]);c=e.mean(1);f=np.sum(q*(c-[0,-640,835]),1).sum();return g if f>0 else g.flip()
    p.add(g_(haut_(0,7)),'glas')
    G=haut_(11,21,2.4);j=int(np.argmin(np.abs(xs-64)));e=G.shape[1]-1-j;p.add(g_(G[:,j:e+1]),'licht_hinten')
    for T_ in(G[:,:j+1],G[:,e:]):p.add(g_(T_),'spiegel')
    p.add(g_(haut_(12.5,4)).flip(),'plastik')
    # schmaler silberner Rahmen rundum, oranges Licht in der Spitze
    for s in(1,-1):
        for L in(a,b):p.add(tube([tuple(q*[s,1,1]+[0,0,0]) for q in L[::3]]+[tuple(L[-1])],1.5,6),'spiegel')
        o=V3([125,-722,826]);k=rev([(0,-9),(4.5,-8),(6,-3),(6,3),(4,8),(0,9)],14).xf(aim((-.6,-.8,0)),o);p.add(k if s>0 else k.mir(),'blinker')
    return p
# ================================================================ Kennzeichenhalter kurz
KU,KO=V3([0,-812,622]),V3([0,-774,704])                                             # Unter- und Oberkante der Platte
def kennzeichenhalter():
    p=P();v=unit(KO-KU);n=unit(np.cross([1,0,0],v));n=n*np.sign(-n[1]);M=np.stack([V3([1.,0,0]),v,np.cross([1.,0,0],v)],1);c=(KU+KO)/2
    o=[(-54,-45),(54,-45),(50,46),(-50,46)];p.add(ext(fillet(o,5,24,True),-3,3,1.,k=2).xf(M,c),'plastik');p.add(ext(rrect(100,3.4,1.),-3.4,4.2,.6,k=1).xf(M,c-v*46.),'gabelalu')
    for x in(-40,40):p+=bolt(5,8.5,3,typ='inbus').xf(aim(n,(0,0,1)),c+n*3+v*30+V3([x,0,0]))
    # geschlossener Halter nach vorn oben unter das Heck
    k=[[(x,*(c+v*46.)[1:]) for x in(-50,50)],[(x,-742,762) for x in(-46,46)],[(x,-700,757) for x in(-44,44)],[(x,*(c-v*8.+V3([0,14,0]))[1:]) for x in(-46,46)],[(x,*(c-v*36.+V3([0,4,0]))[1:]) for x in(-50,50)]]
    for a,b in zip(k,k[1:]+k[:1]):p.add(_platte(a[0],a[1],b[1],b[0],c+V3([0,30,40])),'plastik')
    for s in(0,1):p.add(flach_(V3([q[s] for q in k]),(1 if s else -1,0,0)),'plastik')
    return p
def _platte(a,b,c,d,m):q=V3([a,b,c,d]);w=np.cross(q[1]-q[0],q[2]-q[0]);T_=np.array([(0,1,2),(0,2,3)]);return Geo(q,T_ if w@(q.mean(0)-m)>0 else T_[:,::-1])
def flach_(r,n):
    T_=np.array([(0,i,i+1) for i in range(1,len(r)-1)]);w=sum(np.cross(r[j]-r[i],r[k]-r[i]) for i,j,k in T_);return Geo(r,T_ if w@V3(n,float)>0 else T_[:,::-1])
# ================================================================ Seitendeckel matt, unter der Bank
KNICK=[(158,-330,626),(153,-282,611),(143,-236,597),(131,-188,583),(118,-146,575)]
def seitendeckel():
    k=Kafig();h=lambda a,b,d=2.5:tuple((np.asarray(a,float)+b)/2+[d,0,0])
    o=[(40,42,688),(63,-5,667),(74,-40,652),(86,-76,634),(99,-111,621),(122,-150,632),(136,-190,649),(142,-219,669),(148,-264,652),(154,-322,630)]
    u=[(56,28,665),(68,5,646),(74,-34,623),(84,-74,604),(102,-112,587)]+KNICK[::-1]
    k.gitter([o,[h(a,b) for a,b in zip(o,u)],u])
    un=[(151,-411,598),(153,-342,567),(154,-290,542),(153,-257,528),(134,-173,563)];k.gitter([KNICK,[h(a,b,1.) for a,b in zip(KNICK,un)],un]);k.kante(KNICK,3)
    p=haut(k,'plastik','plastik',weg=(0,-250,640),stufe=2,t=2.6,rand=1.2,flansch=5.)
    for q,n in(((139,-196,566),(1,-.3,-.25)),((155,-268,539),(1,-.2,-.2))):p+=bolt(6,11,4,typ='inbus',m='bruenier').xf(aim(n),V3(q))
    return p.both()
# ================================================================ glänzender Rahmenbalken mit Schenkel zum Rahmendeckel
STO=V3([160,-180,468.])
def balken():
    k=Kafig()
    R=[Q((100,190,712),(150,190,660),(158,190,628),(156,190,590)),
       Q((98,120,695),(122,120,640),(127,120,605),(125,120,566)),
       Q((92,60,676),(106,60,611),(110,60,577),(109,60,544)),
       Q((64,14,651),(97,14,597),(101,14,560),(100,14,531)),
       Q((72,-13,627),(94,-20,582),(97,-22,546),(96,-23,517)),
       Q((76,-49,609),(94,-58,569),(96,-64,532),(95,-70,505)),
       Q((90,-90,593),(103,-102,554),(103,-104,519),(100,-99,496)),
       Q((112,-132,575),(126,-148,536),(120,-140,502),(108,-121,487)),
       Q((133,-172,558),(148,-186,520),(140,-168,488),(112,-133,468)),
       Q((147,-215,541),(159,-212,503),(155,-180,468),(115,-141,446)),
       Q((153,-255,524),(160,-228,485),(155,-184,440),(118,-148,424)),
       Q((151,-250,500),(152,-226,462),(142,-186,418),(121,-155,405)),
       Q((142,-236,460),(138,-221,434),(131,-186,402),(121,-160,392)),
       Q((112,-218,390),(116,-200,387),(120,-180,386),(122,-163,386))]
    k.gitter(R);k.kante([r[1] for r in R[:9]],3)
    p=haut(k,'lack2','plastik',weg=(0,-60,560),stufe=2,t=3,rand=2.,flansch=9.)
    s=lathe([(0,0),(19,0),(19,3.5),(0,3.5)],40,1.);p.add(s.xf(aim((1,-.06,0)),STO),'plastik')
    for i in range(6):a=rad(60*i+30);p.add(lathe([(0,0),(1.9,0),(1.9,.6),(0,.6)],10,.2).xf(aim((1,-.06,0)),STO+[3.4,14*math.cos(a),14*math.sin(a)]),'schwarz')
    return p.both()
# ================================================================ innere Seitenwand: unterer Wulst mit Ablage, darüber zurückgesetzt, Fenster
TZY,TZZ=[-240,-205,-165,-100,-30,40,110,170,230],[401,399,394,376,358,341,326,318,318]                          # Riffelblech: innen nur wenig höher als die weiße Kante
def tz(y):return float(np.interp(y,TZY,TZZ))
def seitenwand():
    k=Kafig();Y=[-150,-122,-60,5,65,125,185,225]
    f=lambda x,dz:[(x if np.ndim(x)==0 else x[i],y,tz(y)+dz) for i,y in enumerate(Y)]
    b=[437,437,435,434,433,431,432,436]
    k.gitter([[(103,y,tz(y)-4) for y in Y],[(101,y,tz(y)+7) for y in Y],[(96,y,(b[i]+tz(y))/2) for i,y in enumerate(Y)],[(91,y,b[i]-6) for i,y in enumerate(Y)],[(78,y,b[i]+6) for i,y in enumerate(Y)],[(74,y,b[i]+12) for i,y in enumerate(Y)]])
    k.kante([(78,y,b[i]+6) for i,y in enumerate(Y)],1.)
    p=haut(k,'plastik','plastik',weg=(0,0,440),stufe=2,t=2.6,rand=.8,flansch=3.)
    # Wand oben mit Fenster (Loch): Rahmen aus zwei Feldern
    k=Kafig();F=[(76,-68,452),(76,-47,502),(76,20,520),(76,12,440)]
    A=[(75,-135,447),(75,-100,500),(88,-23,522),(112,85,556),(130,190,600),(130,225,440),(75,70,444)]
    k.viereck(A[0],A[1],F[1],F[0]);k.viereck(A[1],A[2],F[2],F[1]);k.viereck(A[2],A[3],A[6],F[2]) if 0 else None
    k.viereck(A[2],(92,45,538),(76,34,444),F[2]) if 0 else None
    W=P();Pz=lambda y,z:(76+max(0,y-15)*.27,y,z)
    from shapely.geometry import Polygon as PG
    aus=PG([(-140,440),(-104,506),(-23,530),(50,548),(120,574),(190,606),(222,606),(226,436)]);fe=PG([(-66,451),(-46,500),(18,518),(9,438)]).buffer(-6).buffer(6)
    F_=Form((76,30,500),(1,0,0),[Pz(y,z) for y in(-140,-60,0,30,90,160,226) for z in(430,520,610)],glatt=8.)
    W=tafel(F_,PG([tuple(F_.uv((76,y,z))[0]) for y,z in aus.exterior.coords[:-1]],[[tuple(F_.uv((76,y,z))[0]) for y,z in fe.exterior.coords[:-1]]]),du=22.,mat='plastik',rand=.8,flansch=14.)
    p+=W;p.add(tube(spline([(96,-104,496),(100,-138,474),(101,-164,447),(101,-180,418),(101,-188,392)],14),[4.5,5.5,6,6,5.5],8),'plastik');p+=bolt(6,12,4,typ='inbus').xf(aim((1,0,0)),(77,-86,480));p+=bolt(6,12,4,typ='inbus').xf(aim((1,-.25,0)),(106,122,541));return p.both()
# ================================================================ Trittblech mit Tränenmuster
# Außenkante = weiße Kante der Seitenschale (Linie 40): kommt direkt aus moped_jet_vorn, damit beide immer genau aneinander liegen
RAND_=[(180,-235,399),(195,-170,383),(203,-100,364),(208,-30,345),(209,40,327),(205,110,311),(199,170,302),(199,215,303)]
def _rand():
    try:
        import moped_jet_vorn as v;k=np.asarray(bogen(v.STIEG,5.),float);k=k[int(np.argmax(k[:,1])):][::-1];i=np.argsort(k[:,1],kind='stable');return k[i]
    except Exception:return np.asarray(bogen(RAND_,5.),float)
_R=_rand();TY=np.array([-232,-222,-205,-165,-115,-60,-14,40,86,130,170,205,226.]);TX=np.interp(TY,_R[:,1],_R[:,0])-2.5-np.array([14,4,0,0,0,0,0,0,0,0,0,0,0]);TZ=np.minimum(np.interp(TY,_R[:,1],_R[:,2]),398)-1
TH=np.array([1,1,2,4,5,6,6,6,6,6,6,5,4.])                                   # Höhe der schwarzen Schräge zwischen Riffelblech und weißem Rand
def zt(x,y):
    xe=np.interp(y,TY,TX)-9;zr=np.interp(y,TY,TZ+TH);t=np.clip((np.asarray(x,float)-110)/(xe-110),0,1);return tz_(y)*(1-t)+zr*t
def tz_(y):return np.interp(y,TZY,TZZ)
def tritt():
    from shapely.geometry import Polygon as PG
    k=Kafig();R=[]
    for y,xe,ze,h in zip(TY,TX,TZ,TH):R.append([(97,y,float(tz_(y))),(112,y,float(tz_(y))),((112+xe-9)/2,y,float(zt((112+xe-9)/2,y))),(xe-9,y,ze+h),(xe-4,y,ze+h*.55),(xe,y,ze+.5)])
    k.gitter(R);k.kante([r[3] for r in R],2);p=haut(k,'plastik','plastik',weg=(150,0,0),stufe=2,t=3.,rand=.8,flansch=5.)
    # Tränenmuster: drei kurze Striche je Feld, abwechselnd schräg nach links und rechts
    inn=PG([(106,-150),(150,-190)]+[(np.interp(y,TY,TX)-15,y) for y in np.linspace(-190,214,30)]+[(106,214)]);ps=62.;G=[];h=24.
    for i in range(-6,14):
        for j in range(-14,14):
            if (i+j)%2:continue
            cx=152+i*ps*.5;cy=j*ps*.5
            if i%2:w=math.radians(62)
            else:w=math.radians(-28)
            d=np.array([math.cos(w),math.sin(w)]);n=np.array([-d[1],d[0]])
            for m in(-1,0,1):
                c=np.array([cx,cy])+n*m*11.;t=np.linspace(-1,1,5);w_=2.2*np.sqrt(np.clip(1-t**4,0,1))+.12;hh=2.1*np.clip(1-t**4,0,1)**.5
                sg=inn.intersection(LineString([c-d*h,c+d*h]))
                if sg.is_empty or sg.geom_type!='LineString' or sg.length<12:continue
                e_=np.array(sg.coords);c=e_.mean(0);hl=sg.length/2
                row=[]
                for s,f in((-1,0),(0,1.),(1,0)):q=c+np.outer(t*hl,d)+np.outer(w_*s,n);row.append(np.stack([q[:,0],q[:,1],zt(q[:,0],q[:,1])+hh*f-.12],1))
                g=grid(np.stack(row));e=g.V[g.T];nn=np.cross(e[:,1]-e[:,0],e[:,2]-e[:,0]).sum(0);G.append(g if nn[2]>0 else g.flip())
    p.add(join(G),'plastik')
    p+=bolt(6,14,3,typ='inbus',m='bruenier').xf(aim((0,.1,1)),(157,-213,391.5));return p.both()
def boden():
    """Boden zwischen den Trittblechen und unter dem Tunnel, matt schwarz"""
    p=P();o=np.array([(-150,-200),(150,-200),(150,225),(-150,225)],float);k=Kafig(True)
    k.gitter([Q((0,y,tz(y)-6),(75,y,tz(y)-6),(149,y,tz(y)-5)) for y in(-160,-60,40,130,225)]);return haut(k,'plastik','plastik',weg=(0,30,300),stufe=1,t=3,rand=.8,flansch=6.)
RAHMEN={'jh_heck':heck,'jh_dreieck':dreieck,'jh_heckboden':heckboden,'jh_abdeckung':abdeckung,'jh_kzhalter':kennzeichenhalter,'jh_seitendeckel':seitendeckel,'jh_balken':balken,'jh_seitenwand':seitenwand,'jh_tritt':tritt,'jh_boden':boden}
MARKEN={'anb_kennzeichen':('frame',(0,-798.5,661),(0,.908,-.419),(0,.419,.908)),'ik_pass_seat':('frame',(0,-440,869))}
def knoten(B):
    B.node('sitzbank__stock','frame',bank);B.node('gepaeck__stock','frame',buegel);B.node('ruecklicht__stock','frame',ruecklicht,(0,-865,845))
