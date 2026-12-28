#!/usr/bin/env python3
"""Kawasaki Ninja 125: Maße, Gussräder mit fünf Y-Speichen, Felgenstreifen, Reifen 100/80-17 und 130/70-17, Wellenscheiben, Sättel, Kettenrad, Kette 428.
Lokal wie moped_lib: Achse = z, rechts = +z, x = vorwärts, y = hoch. Maße: uebergabe/ninja_mass.md. Höhen ausgefedert (0 = Boden)."""
from moped_lib import *
from moped_lib import _crown
from shapely.geometry import Polygon,LineString,box
from shapely.ops import unary_union
import moped_kit as _K
# ---------------------------------------------------------------- sparsame Fassungen der Baukasten-Funktionen (Toleranz 0,12 mm in Ecken, 0,3 mm am Umfang, 0,25 mm längs)
def _n(R,n):return n if n<0 else int(min(n,max(6,round(1+3.45*math.sqrt(max(R,.1))))))
def fillet(pts,r=0,step=9.,closed=False):
    R=list(r) if np.ndim(r)>0 else [r]*len(pts);p=[np.asarray(q,float) for q in pts];n=len(p);out=[]
    for i in range(n):
        if (not closed and i in(0,n-1)) or R[i]<=0:out.append(p[i]);continue
        q=[p[i-1],p[i],p[(i+1)%n]];l=[np.linalg.norm(q[0]-q[1]),np.linalg.norm(q[2]-q[1])]
        if min(l)<1e-6:continue
        m=[q[1]+(q[0]-q[1])*.5,q[1],q[1]+(q[2]-q[1])*.5];th=math.acos(np.clip(np.dot(unit(q[0]-q[1]),unit(q[2]-q[1])),-1,1))
        if math.pi-th<.02:out.append(p[i]);continue
        rr=min(R[i],min(l)*.499*math.tan(th/2));st=max(step,95. if rr<=1.25 else min(46.,math.degrees(2*math.acos(1-min(.12/max(rr,1e-6),1)))));out+=list(_K.fillet(m,rr,st)[1:-1])
    q=[out[0]]
    for x in out[1:]:
        if np.linalg.norm(x-q[-1])>1e-4:q.append(x)
    if closed and np.linalg.norm(q[0]-q[-1])<1e-4:q.pop()
    return V3(q)
def rrect(w,h,r,step=24,c=(0,0)):w/=2;h/=2;return fillet([(-w,-h),(w,-h),(w,h),(-w,h)],r,step,True)+np.asarray(c,float)
def rev(prof,n=48,*a,**k):return _K.rev(prof,_n(np.asarray(prof,float)[:,0].max(),n),*a,**k)
def bahn_duenn(p,e=.25,lmax=60.):
    """Punkte einer Bahn weglassen, solange sie weniger als e neben der Sehne liegen"""
    p=np.asarray(p,float);k=[0];i=0
    while i<len(p)-1:
        j=i+1
        while j+1<len(p):
            a,b=p[i],p[j+1];d=b-a;L=np.linalg.norm(d)
            if L>lmax:break
            q=p[i+1:j+1]-a;t=np.clip(q@d/(L*L+1e-9),0,1)[:,None]
            if np.linalg.norm(q-t*d,axis=1).max()>e:break
            j+=1
        k.append(j);i=j
    return p[k]
def tube(pts,r,n=16,**k):
    if np.ndim(r)==0 and not k.get('sp') and not k.get('fil') and len(pts)>4:pts=bahn_duenn(pts)
    return _K.tube(pts,r,_n(np.max(np.asarray(r)[:,1]) if np.ndim(r)>1 else np.max(r),n),**k)
def bolt(*a,**k):return _K.bolt(*a,**k).re(schwarz='bruenier')                          # 'schwarz' ist bei der Ninja der lindgrüne Rahmenlack
AF=V3([0,665,285.]);AR=V3([0,-665,300.]);PIV=V3([0,-148,389.]);ST=V3([0,369,870.])            # Achsen, Schwingenlager, Knoten steer
RAKE=math.degrees(math.atan2(386,870));FU=V3([0,-math.sin(rad(RAKE)),math.cos(rad(RAKE))]);FF=V3([0,math.cos(rad(RAKE)),math.sin(rad(RAKE))]);FR=np.stack([V3([1.,0,0]),FF,FU],1)
HX=89.;GF=-6.6;OFF=33.4                                                            # halber Rohrabstand, Rohr hinter der Achse, Achse vor der Lenkachse
XV,XH=56.,74.                                                                      # Ebenen der Bremsscheiben (rechts)
def fp(x,f,u):return AF+FF*f+FU*u+V3([x,0,0])
def fk(p):return p.xf(FR,AF)
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
def voll(g):return g if _vol(g)>0 else g.flip()
RAD={'v':dict(R=285.,rc=54.,T=50.,fl=36.,N=22,flanke=[(253.5,49.8),(242.5,51),(231.5,48.6),(224.5,44.),(220.3,39.2),(214.5,36.2),(207.,35.7)],txt='100/80-17  M/C 52 S  TL',w0=43.,ventil=303.),
     'h':dict(R=300.,rc=72.,T=71.,fl=45.5,N=22,flanke=[(253.5,63.6),(241.5,64),(231.5,60.4),(224.5,55.),(220.3,49.),(214.5,45.9),(207.,45.4)],txt='130/70-17  M/C 62 S  TL',w0=6.,ventil=191.)}
# ================================================================ Reifen
def _lauf(R,rc,s,t,h):
    a=s/R;b=t/rc;q=rc+h;r=R-rc+q*np.cos(b);return np.stack([r*np.cos(a),r*np.sin(a),q*np.sin(b)],-1)
def _zellen(fl,xs,ys):
    """Fläche auf Rasterlinien schneiden -> Dreiecke (2D), ohne lange Splitter"""
    G=[]
    for i in range(len(xs)-1):
        st=fl.intersection(box(xs[i],ys[0]-1,xs[i+1],ys[-1]+1))
        for j in range(len(ys)-1):
            c=st.intersection(box(xs[i],ys[j],xs[i+1],ys[j+1]))
            for q in([c] if c.geom_type=='Polygon' else [k for k in getattr(c,'geoms',[]) if k.geom_type=='Polygon']):
                if q.area<.4:continue
                G.append(cap(ccw(V3(q.exterior.coords)[:-1]),0.,True,[ccw(V3(h.coords)[:-1])[::-1] for h in q.interiors]))
    return clean(join(G),1e-3)
def _nach_aussen(g):
    q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);r=np.linalg.norm(c[:,:2],axis=1);m=np.stack([c[:,0]/r*236,c[:,1]/r*236,c[:,2]*0],1);return np.sum(f*(c-m))>0
def _rille(q,W,n=9):
    """Rille um eine Mittellinie; W = halbe Breiten gleichmäßig verteilt"""
    c=spline(q,n);d=np.gradient(c,axis=0);w=np.stack([-d[:,1],d[:,0]],1);w/=np.linalg.norm(w,axis=1,keepdims=True);b=np.interp(np.linspace(0,1,n),np.linspace(0,1,len(W)),W)[:,None];return Polygon(np.concatenate([c+w*b,(c-w*b)[::-1]])).buffer(0)
@cached
def reifen_ninja(sei,kind='strasse',ver=10):
    """Straßenreifen: je Seite lange J-Rillen (neben der Mitte gerade, dann zur Schulter), dazwischen kurze Kerben; Mitte schmale Gussnaht. 'slick' ohne Rillen"""
    k=RAD[sei];R,rc,T,N=k['R'],k['rc'],k['T'],k['N'];n=N*(3 if kind!='slick' else 2);p=P();P_=2*math.pi*R/N;r0,w0=_crown(R,rc,T);W=spline([(r0+2.2,w0-1.7),(r0,w0)]+k['flanke'],90);o=np.argsort(W[:,0]);w=lambda r:np.interp(r,W[o,0],W[o,1])
    ringe=[(236.5,.7,.6)]+([(249.,.8,.5)] if kind!='slick' else []);rs=set(np.round([217.5,221,226,242,254,r0-1.2],2))
    for c,b,h in ringe:rs|={round(c-b,2),round(c+b,2),c}
    sei_=[(r,w(r)+max([h for c,b,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<=r0-1]
    for sg in(1,-1):
        g=rev([(r0,w0)]+sei_,-n);q=g.V*[1,1,sg];g=Geo(q,g.T if sg<0 else g.T[:,::-1],g.UV);p.add(g if _nach_aussen(g) else g.flip(),'reifen')
    ys=np.linspace(-T,T,(9 if sei=='v' else 11) if kind!='slick' else 9);xs=np.linspace(0,P_,4 if kind!='slick' else 3);d=3.6;F=box(0,-T,P_,T);L=[]
    if kind!='slick':
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-1,0,1):
                x=v+j*P_;s=lambda *q:[(x+a*P_,sg*b*T) for a,b in q]
                if kind=='sport':L.append(_rille(s((-.10,.07),(.22,.10),(.62,.27),(.98,.62)),[.5,2.4,3.,2.8,.7],8));L.append(_rille(s((.40,.44),(.58,.56),(.70,.71)),[.5,2.3,.6],4))      # Sportreifen: grosse Boegen, Schulter glatt
                elif kind=='weich':L.append(_rille(s((.06,.08),(.34,.16),(.60,.36)),[.5,3.2,3.4,.6],5));L.append(_rille(s((.52,.27),(.80,.36),(.92,.50)),[.5,2.8,.6],4))                     # weicher Sportreifen: zwei kurze Blitze in der Mitte, sonst fast glatt
                else:L.append(_rille(s((.0,.20),(.32,.235),(.66,.42),(1.05,.93)),[.5,1.9,2.2,2.0,1.6],6));L.append(_rille(s((.43,.70),(.66,.96)),[.6,1.9,1.5],3))
    rl=unary_union(L).intersection(F).simplify(.3) if L else Polygon()
    oben=_zellen(F.difference(rl),xs,ys);gs=[Geo(_lauf(R,rc,oben.V[:,0],oben.V[:,1],0.),oben.T)]
    if not rl.is_empty:
        u=_zellen(rl,xs,ys);gs.append(Geo(_lauf(R,rc,u.V[:,0],u.V[:,1],-d),u.T))
        for q in(rl.geoms if hasattr(rl,'geoms') else [rl]):
            for l in[q.exterior]+list(q.interiors):
                c=V3(l.coords);c=c if area2(c[:-1])>0 else c[::-1];c=c[::-1] if l is not q.exterior else c
                for a,b in zip(c[:-1],c[1:]):
                    if abs(a[0]-b[0])<1e-6 and(abs(a[0])<1e-6 or abs(a[0]-P_)<1e-6):continue
                    t=np.unique(np.round([0.,1.]+[(g_-a[k_])/(b[k_]-a[k_]) for k_,G_ in((0,xs),(1,ys)) if abs(b[k_]-a[k_])>1e-9 for g_ in G_ if 1e-6<(g_-a[k_])/(b[k_]-a[k_])<1-1e-6],9))[:,None];s_=a+(b-a)*t;gs.append(grid(np.stack([_lauf(R,rc,s_[:,0],s_[:,1],0.),_lauf(R,rc,s_[:,0],s_[:,1],-d)],1)))
    if not _nach_aussen(gs[0]):gs[:2]=[g.flip() for g in gs[:2]]
    else:gs[2:]=[g.flip() for g in gs[2:]]
    e=join(gs);p.add(join([e.xf(rotm((0,0,1),360/N*i)) for i in range(N)]),'reifen')
    if kind!='slick':g=rev([(R-.3,-.5),(R+.5,-.25),(R+.5,.25),(R-.3,.5)],-n);p.add(g if _nach_aussen(g) else g.flip(),'reifen')
    def ring(txt,size,a0,rr,sg,h=.6):
        g=text_geo(txt,FX,size,h,.8,0,True,seg=2);x,y,z=g.V.T;a=a0-x/rr;r=rr+y;return Geo(np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*(w(r)+z-.1)],1),g.T,g.UV)
    for sg in(1,-1):
        for t,s,a0 in(((dict(sport='SPORT',weich='SPORT SOFT').get(kind,'STREET'),11.,math.pi/2),(k['txt'],6.4,-math.pi/2)) if kind!='slick' else (('RACE SLICK',11.,math.pi/2),)):p.add(ring(t,s,a0,242.8,sg),'reifen',1.0 if kind=='slick' else .30)
    return p
# ================================================================ Gussräder: fünf Speichen, jede gabelt sich zum Y
@cached
def speiche(sei,ver=6):
    """eine Speiche entlang +x: Hauptarm mit Rinne, bei r = 140 zwei schmale Äste (-16 und +24 Grad) in die Felge"""
    e=lambda r,w:(r*math.cos(rad(w)),r*math.sin(rad(w)));S=[((30,0),(136,0)),((136,0),e(190,-16.5)),((136,0),e(190,25))];hz=(24.,19.,16.) if sei=='h' else (21.,17.,14.)
    def fn(x,y,z):
        r=np.sqrt(x*x+y*y);D=[]
        for i,((a,b),(c,f)) in enumerate(S):
            t=np.clip(((x-a)*(c-a)+(y-b)*(f-b))/((c-a)**2+(f-b)**2),0,1);d=np.sqrt((x-a-(c-a)*t)**2+(y-b-(f-b)*t)**2);D.append(d-(np.interp(x,[34,60,110,136],[15.5,10.8,8.2,7.6]) if i==0 else np.interp(r,[136,160,174,186],[5.2,4.3,5.0,8.6])))
        d=smin(smin(D[0],D[1],7),D[2],7);h=np.interp(r,[34,110,186],hz);q=np.abs(z)-h;s=smax(smax(d,q,1.2),(d+q)*.7071+2.2,1.)
        k=smax(smax(np.abs(y)-np.interp(x,[44,130],[4.6,3.0]),44-x,1.5),x-131,1.5);s=smax(s,-smax(k,(h-3.2)-np.abs(z),.8),.8)                       # Rinne längs der Speiche
        return smax(s,r-187.5,.5)
    return sdf_geo(fn,(26,-66,-27),(190,88,27),2.1,tris=1000,kante=38)
def felge(sei):
    """Felgenbett mit Horn und schräger Flanke (dort sitzt der Streifen), fünf Y-Speichen, Ventil"""
    k=RAD[sei];f=k['fl'];hf=[(207,f-3),(217.5,f+.2),(219.8,f+3.0),(219.2,f+5.4),(216.4,f+6.6),(212.6,f+6.2),(210.2,f+4.4),(201.4,f+1.2),(198.8,f-1.6),(196.4,f-8),(190,f-11),(186.4,f-14),(184.6,f-22),(183.6,f-30)]
    p=P((rev(fillet([(207,-f+3)]+hf+[(r,-z) for r,z in hf[::-1][:-1]],.7,90,True),70,closed_prof=True),'felge',None));g=speiche(sei)
    for i in range(5):p.add(g.xf(rotm((0,0,1),i*72+k['w0'])),'felge')
    p+=valve(k['ventil'],184);return p
def streifen(sei):
    """Felgenstreifen: je Seite zwei Bögen, ein Ende läuft in immer kürzere Stücke aus, das andere hat drei schräge Schnitte; Knoten für sich"""
    f=RAD[sei]['fl'];z=lambda r:f+1.2+(r-201.4)*(3.2/8.8)+.35;L=[];ST_={('v',1):(113,113),('v',-1):(111,111),('h',1):(112,112),('h',-1):(42,42)}
    def st(a,b,s=1.6):
        n=max(2,int((b-a)/3.2)+1);t=np.linspace(a,b,n);R=[203.4,208.6];V=np.stack([np.stack([r*np.cos(np.radians(t+w)),r*np.sin(np.radians(t+w)),np.full(n,z(r))],1) for r,w in zip(R,(0.,s))],1);return grid(V)
    for sg in(1,-1):
        w0=ST_[sei,sg][0]
        for h in(0,180):
            a=w0+h;q=[(a+i*2.6,a+i*2.6+d) for i,d in enumerate((.5,.9,1.3,1.75,2.15))]+[(a+13.,a+92.),(a+93.8,a+98.2),(a+100.,a+103.6),(a+107.,a+113.)]
            for x,y in q:
                g=st(x,y);v=g.V[g.T];n=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])[:,2].sum();g=g if n>0 else g.flip();L.append(g if sg>0 else g.xf(S=(-1,1,-1)))
    g=[]
    for q in L:
        v=q.V[q.T];n=np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])[:,2].sum();s=np.sign(q.V[:,2].mean());g.append(q if n*s>0 else q.flip())
    return P((join(g),'schwarz',None))
def nabe_v():
    """Nabe vorn, rechts Fünfeck für die Scheibe, Dichtringe und Distanzhülsen bis an die Gabelfüße"""
    p=P((rev(fillet([(0,-60),(15,-60),(16,-59),(16,-47),(28,-47),(30,-45),(34,-36),(37,-22),(37,20),(40,32),(44,44),(44,49.6),(42,51),(28,51),(26,49),(22,49),(22,60),(0,60)],.9,60),48),'felge',None))
    o=fillet([(62*math.cos(rad(a+d)),62*math.sin(rad(a+d))) for a in range(5) for a in(a*72+5,) for d in(-11,11)],7,24,True);p.add(ext(o,46,XV-2.1,1.4,[circle(30,24)],k=2),'felge')
    p.add(rev([(16,-62.5),(22,-62.5),(23,-61),(23,-56),(16,-56)][::1],28),'edelstahl');p.add(rev([(16,56),(22.6,56),(22.6,63),(16,63)],28),'edelstahl');return p
def nabe_h():
    """Nabe hinten: links Trommel mit Ruckdämpfer und Rippen, rechts Scheibenträger, Distanzhülsen"""
    p=P((rev(fillet([(0,-100),(16,-100),(17,-99),(17,-86),(47,-86),(49,-84),(49,-80),(66,-80),(68,-78),(68,-52),(65,-49),(44,-44),(38,-30),(38,24),(42,40),(46,62),(46,70.5),(44,XH-2.1),(26,XH-2.1),(24,XH+4),(17,XH+6),(17,101),(0,101)],.9,60),48),'felge',None))
    for i in range(10):a=i*36+18;p.add(ext(rrect(30,3.2,1,45),-3.2,0,.6,k=1).xf(rotm((0,0,1),a),V3([34*math.cos(rad(a)),34*math.sin(rad(a)),-85.6])),'felge')
    p.add(rev([(17,-101.5),(23,-101.5),(23,-90),(17,-90)],28),'edelstahl');p.add(rev([(17,86),(22.6,86),(22.6,101.5),(17,101.5)],28),'edelstahl');return p
# ================================================================ Bremsscheiben
def _welle(R,n,tief,m=8):
    """gewellter Rand: breite Bögen, enge Täler"""
    a=np.linspace(0,2*np.pi,n*m,endpoint=False);w=np.abs(np.cos(a*n/2))**.55;return np.stack([(R-tief*(1-w))*np.cos(a),(R-tief*(1-w))*np.sin(a)],1)
def _fenster(r0,r1,a,b0,b1,rr=3.):
    q=[(r0,-b0/2),(r0,b0/2),(r1,b1/2),((r1*1.0),0.),(r1,-b1/2)];return fillet([(r*math.cos(rad(a))-y*math.sin(rad(a)),r*math.sin(rad(a))+y*math.cos(rad(a))) for r,y in q],rr,34,True)
def _pk(r,a):return(r*math.cos(rad(a)),r*math.sin(rad(a)))
@cached
def scheibe_v(ver=12):
    """Wellenscheibe 290 schwimmend: Reibring leicht braeunlich mit drei versetzten Lochreihen, dunkler Traeger mit fuenf breiten Armen und dreieckigen Durchbruechen, heller ABS-Ring als fuenfzackiger Stern mit Schrauben (Werksbild Rahmen, v3_0552); z = Mitte, +z = aussen"""
    H=[circle(112.5,72)]
    for i in range(24):H+=[circle(3.1,6,_pk(135,i*15+2)),circle(3.1,6,_pk(121,i*15+6.5)),circle(3.1,6,_pk(128,i*15+11))]
    p=P((ext(_welle(145,24,4.2,6),-2,2,0,H),'titan',dict(b=.05,oel=0.)));b0=41;f=lambda l:ccw(V3(l.coords)[:-1])
    q=Polygon(circle(111.6,60));bo=lambda r,a0,a1:[_pk(r,x) for x in np.linspace(a0,a1,5)]
    for i in range(5):
        a=b0+i*72;m=a+36
        for h,r in(([_pk(84.5,a-4.5),_pk(84.5,a+4.5)]+bo(102.5,a+14.5,a-14.5),3.),([_pk(80,m)]+bo(102,m+9.5,m-9.5),2.2),([_pk(66,m+8.5),_pk(79,m+15.5),_pk(75,m+20.5)],1.2),([_pk(66,m-8.5),_pk(79,m-15.5),_pk(75,m-20.5)],1.2)):q=q.difference(Polygon(h).buffer(-r,quad_segs=3).buffer(r,quad_segs=3))
    q=q.simplify(.15);p.add(ext(f(q.exterior),-2.6,1.7,0,[f(h) for h in q.interiors]+[circle(29,30)],k=1),'kasten')
    for i in range(10):p.add(rev([(6.2,-3),(6.2,2.3),(5.4,2.9),(3.2,2.9),(3.,2.),(0,2.)],14).xf(t=(*_pk(110.6,b0+i*36+18),0)),'edelstahl')
    # ABS-Ring: Stern mit fuenf Zacken
    o=unary_union([Polygon(circle(60.5,60))]+[Polygon([_pk(56,b0+i*72-17),_pk(56,b0+i*72+17),_pk(77,b0+i*72+4.5),_pk(77,b0+i*72-4.5)]).buffer(2.5) for i in range(5)]).buffer(9,quad_segs=6).buffer(-9,quad_segs=6);o=o.buffer(-4,quad_segs=4).buffer(4,quad_segs=4);Z=[circle(43.5,40)]
    for i in range(44):a=i*360/44;c=math.cos(rad(a));s=math.sin(rad(a));Z.append(V3([(x*c-y*s,x*s+y*c) for x,y in((47,-1.55),(57.5,-1.75),(57.5,1.75),(47,1.55))]))
    p.add(ext(f(o.simplify(.1).exterior),2.,4.6,0,Z),'gefraest')
    for i in range(5):p.add(rev(fillet([(0,4.6),(8.4,4.6),(8.4,6.6),(6.,9.),(3.4,9.3),(3.,7.4),(0,7.4)],.5,45),16).xf(t=(*_pk(71.5,b0+i*72),0)),'edelstahl')
    return p
@cached
def scheibe_h(ver=8):
    """Wellenscheibe Ø 220 aus einem Stück: drei Lochreihen, fünf große Fenster, fünf Schrauben, Zahnring innen"""
    H=[circle(37,40)]+[_fenster(48,76,100+i*72,38,52,5) for i in range(5)]
    for i in range(20):H+=[circle(2.7,6,_pk(102,i*18)),circle(2.7,6,_pk(95,i*18+6)),circle(2.7,6,_pk(88,i*18+12))]
    p=P((ext(_welle(110,20,3.6,6),-2,2,0,H),'titan',dict(b=.05,oel=0.)))
    for i in range(5):p+=bolt(8,14,4.2,typ='inbus').xf(t=(*_pk(58,136+i*72),2))
    Z=[circle(31,36)]
    for i in range(36):a=i*10;c=math.cos(rad(a));s=math.sin(rad(a));Z.append(V3([(x*c-y*s,x*s+y*c) for x,y in((35.5,-1.3),(42,-1.3),(42,1.3),(35.5,1.3))]))
    p.add(ext(circle(45,54),4.5,6.2,0,Z),'gefraest');return p
# ================================================================ Bremssättel (Zweikolben, Schwimmsattel)
@cached
def _sattel_guss(kl=.96,ver=3):
    """um eine Scheibe bei z = 0; x = tangential, y = radial (Mitte 0), Kolbenseite +z"""
    def fn(x,y,z):
        x,y,z=x/kl,y/kl,z/kl
        d=s_box(x,y,z,(0,3,1),(39,20,24),5);d=smax(d,-s_box(x,y,z,(0,-10,0),(70,27,5.2),1.),1.5);d=smax(d,-s_box(x,y,z,(0,-8,0),(27,40,9),2),2.)
        for s in(-1,1):d=smin(d,s_cyl(x,y,z,(s*15.5,-1,8),(s*15.5,-1,33),16.5,2),3);d=smin(d,s_cyl(x,y,z,(s*42,9,-8),(s*42,9,30),8,2),6)
        r=np.minimum(np.sqrt((x-15.5)**2+(y+1)**2),np.sqrt((x+15.5)**2+(y+1)**2));d=smax(d,-smax(np.abs(r-13.6)-.8,31.8-z,.3),.4)                       # Falz der Deckel
        d=smin(d,s_cap(x,y,z,(4,18,20),(16,26,22),6.5),5);d=smax(d,-smax(np.abs(x)-1.1,smax(18-y,np.abs(z)-30,1),.4),.5);return d*kl
    return sdf_geo(fn,(-54,-30,-26),(54,36,38),2.0,tris=1900)
def sattel(R,winkel,kolben=1,m='kasten',kl=.96):
    """fertiger Sattel; lokal Achse z (rechts); R = Radius Sattelmitte, winkel = Lage (0 = vorn, 90 = oben), kolben = Seite (+1 rechts)"""
    p=P((_sattel_guss(kl),m,dict(b=None,abrieb=.15)))
    for s in(1,-1):p.add(ext(rrect(50,10,2),4.,8.4,.6,k=1).xf(S=(1,1,s),t=(0,-23,0)),'heiss',.2);p.add(ext(rrect(52,13,2),2.3,4.2,.5,k=1).xf(S=(1,1,s),t=(0,-21,0)),'kasten')
    for s in(-1,1):p+=bolt(8,13,5,typ='inbus').xf(t=(s*42*kl,9*kl,30*kl));p.add(rev([(6.2,-16),(7.6,-14),(7.6,-10),(6.8,-8),(7.6,-6),(6.4,-5)],14).xf(t=(s*42*kl,9*kl,0)),'gummi')
    p.add(rev([(4.2,0),(4.2,5),(3.2,6),(3.2,12),(0,12.5)],10).xf(aim((-.35,.9,.2)),(-24,20,18)),'stahl');p.add(rev([(4.6,4),(4.8,10),(3.6,14),(0,14.5)],10).xf(aim((-.35,.9,.2)),(-24,20,18)),'gummi')
    if kolben<0:p=p.xf(S=(1,1,-1))
    a=rad(winkel);er=V3([math.cos(a),math.sin(a),0]);et=V3([-er[1],er[0],0]);M=np.stack([-et,er,[0,0,1.]],1);M=M if np.linalg.det(M)>0 else np.stack([et,er,[0,0,1.]],1);return p.xf(M,er*R)
# ================================================================ Kette 428: 56/16
KT=12.7;KR=dict(z=56,r=113.2,x=-89.);RI=dict(z=16,r=32.6,o=V3([0,-70,398.]))
@cached
def kettenrad(ver=6):
    """56 Zähne, silbern, sechs breite Durchbrüche, sechs Hutmuttern; lokal z = 0 Mitte, Außenseite -z"""
    n=56;o=[]
    for i in range(n):
        a=2*math.pi*(i+.5)/n
        for da,r in((-.036,109.4),(-.007,117.4),(.007,117.4),(.036,109.4)):o.append((r*math.cos(a+da),r*math.sin(a+da)))
    H=[circle(50.5,54)]+[_fenster(63,84,i*60+30,33,46,5) for i in range(6)]
    p=P((ext(V3(o),-3,3,0,H),'stahl',dict(b=None,abrieb=.05)))
    for i in range(6):p+=bolt(8,14,5.6,typ='mutter',ueber=.8,washer=False).xf(aim((0,0,-1)),(*_pk(61,i*60),-3))
    return p
def kettenbahn():
    """geschlossene Linie um Kettenrad und Ritzel (y,z), gleichmäßig in Glieder geteilt; unten Durchhang"""
    A=AR[1:];B=RI['o'][1:];ra,rb=KR['r'],RI['r'];d=B-A;L=np.linalg.norm(d);w=math.atan2(d[1],d[0]);be=math.acos((ra-rb)/L);pa=lambda c,r,t:c+r*V3([math.cos(t),math.sin(t)])
    o1,o2=pa(A,ra,w+be),pa(B,rb,w+be);u1,u2=pa(A,ra,w-be),pa(B,rb,w-be);t=np.linspace(0,1,40)[:,None];q=[o1+(o2-o1)*t+V3([0,-2.])*np.sin(t*np.pi)]
    a=np.linspace(w+be,w-be,14)[1:-1];q.append(np.stack([B[0]+rb*np.cos(a),B[1]+rb*np.sin(a)],1));q.append(u2+(u1-u2)*t+V3([0,-14.])*np.sin(t*np.pi))
    a=np.linspace(w-be,w+be-2*np.pi,60)[1:-1];q.append(np.stack([A[0]+ra*np.cos(a),A[1]+ra*np.sin(a)],1));c=np.concatenate(q);l=np.linalg.norm(np.diff(np.concatenate([c,c[:1]]),axis=0),axis=1).sum();n=2*int(round(l/(2*KT)));return resample(c,n,True)
def _lasche(h):
    t=np.radians([115,155,205,245]);e=KT/2;q=np.stack([-e+h*np.cos(t),h*np.sin(t)],1);return ccw(np.concatenate([q,-q]))
@cached
def kette(ver=4):
    """428er Kette als echte Glieder: außen/innen abwechselnd, Rollen, Bolzen (in Fahrzeugkoordinaten)"""
    c=kettenbahn();n=len(c);g=[];B=[];aus=ext(_lasche(5.9),0,1.5,0);inn=ext(_lasche(5.6),0,1.4,0)
    for i in range(n):
        a=c[i];b=c[(i+1)%n];m=(a+b)/2;d=unit(b-a);M=np.stack([[0,d[0],d[1]],[0,-d[1],d[0]],[1.,0,0]],1);k=aus if i%2 else inn;x=(7.2 if i%2 else 5.4)
        g.append(k.xf(M,(KR['x']+x,m[0],m[1])));g.append(k.xf(M,(KR['x']-x-1.5,m[0],m[1])));g.append(rev([(4.2,-5.3),(4.2,5.3)],5).xf(M,(KR['x'],a[0],a[1])))
        B.append(rev([(0,-9.5),(2.1,-8.6)],-6).xf(M,(KR['x'],a[0],a[1])))
    return P((join(g),'bruenier',.15),(join(B),'stahl',.05))
def ritzel():
    n=16;o=[]
    for i in range(n):
        a=2*math.pi*(i+.5)/n
        for da,r in((-.135,28.4),(-.05,34.4),(.05,34.4),(.135,28.4)):o.append((r*math.cos(a+da),r*math.sin(a+da)))
    p=P((ext(V3(o),-3.2,3.2,.6,[circle(9,16)],k=1),'bruenier',None));p+=bolt(12,20,7,typ='mutter').xf(aim((0,0,-1)),(0,0,-3.2));p.add(rev([(10,-8),(10,30)],16),'stahl');return onx(p,RI['o']+[KR['x'],0,0])
