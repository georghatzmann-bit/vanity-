#!/usr/bin/env python3
"""Fantic Caballero 125 Motard: Räder (17 Zoll, 36 Speichen), Straßenreifen, Wellenscheiben, Sättel, Gabel (rote Außenrohre, goldene Brücken,
weiße Schützer), Schwinge, Lenker mit Armaturen, Spiegel, Tacho, Züge. Maße: moped_fantic_mass.py (Baulage, mm, x rechts, y vorn, z oben).
Räder lokal wie moped_lib: Achse = z, rechts = +z. Gabelsystem (x,f,u): Ursprung F0 auf der Rohrachse in Höhe der Radachse, f nach vorn, u die Gabel hinauf."""
from moped_lib import *
from moped_lib import _crown
from moped_technik import zug,kabelbinder
import moped_fantic_mass as MA
from scipy.interpolate import PchipInterpolator
from shapely.geometry import Polygon,LineString,Point,box
from shapely.ops import unary_union
from shapely import affinity
AF=V3(MA.AF,float);AR=V3(MA.AR,float);PIV=V3(MA.SCHWINGE,float)
RAKE=MA.LENKWINKEL;UF=V3([0,-math.sin(rad(RAKE)),math.cos(rad(RAKE))]);FF=V3([0,math.cos(rad(RAKE)),math.sin(rad(RAKE))]);FR=np.stack([V3([1.,0,0]),FF,UF],1)
VL=37.85;OFF=26.;HX=float(MA.GABEL_X);F0=AF-FF*VL                                  # Achse vor dem Rohr, Lenkachse hinter dem Rohr
def fp(x,f,u):return F0+FF*f+UF*u+V3([x,0,0])
def fk(p):return p.xf(FR,F0)
def uz(z):return (z-F0[2])/UF[2]                                                  # Höhe z auf der Rohrachse -> u
ST=fp(0,-OFF,uz(1000))                                                            # Ursprung des Lenkknotens
RT=[t*0+1 for t in(1,)]
YZ=V3([[0,0,1.],[1,0,0],[0,1,0]])                                                  # Zeichnung (y,z) -> Platte quer (Dicke in x)
# ================================================================ Reifen 100/80-17 und 130/70-17, Straßenprofil
RAD={'v':dict(R=float(MA.RF),rc=54.,T=48.4,b=50.,fl=36.,N=22,flanke=[(265,48.4),(254,50.),(243,47.6),(237,43.),(232.4,38.6),(226,36.),(218,35.5)],txt='100/80-17  M/C 52 H'),
     'h':dict(R=float(MA.RR),rc=72.,T=70.,b=65.,fl=47.,N=24,flanke=[(270,64.6),(256,65.4),(245,62.4),(237,56.4),(232.4,50.),(226,47.4),(218,47.)],txt='130/70-17  M/C 62 H')}
def _lauf(R,rc,s,t,h):
    a=s/R;b=t/rc;q=rc+h;r=R-rc+q*np.cos(b);return np.stack([r*np.cos(a),r*np.sin(a),q*np.sin(b)],-1)
def _zellen(fl,xs,ys):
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
    q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);r=np.linalg.norm(c[:,:2],axis=1);m=np.stack([c[:,0]/r*245,c[:,1]/r*245,c[:,2]*0],1);return np.sum(f*(c-m))>0
@cached
def reifen(sei,kind='strasse'):
    """Straßenreifen wie auf den Fotos: glatte Mitte, lange geschwungene Rillen zur Schulter, dazwischen eine kurze (echte Geometrie); 'slick' ohne Rillen"""
    k=RAD[sei];R,rc,T,N=k['R'],k['rc'],k['T'],k['N'];n=N*(3 if kind!='slick' else 2);p=P();P_=2*math.pi*R/N;r0,w0=_crown(R,rc,T);W=spline([(r0+2.2,w0-1.7),(r0,w0)]+k['flanke'],60);o=np.argsort(W[:,0]);w=lambda r:np.interp(r,W[o,0],W[o,1])
    ringe=[(247.5,.7,.6),(261.,.8,.5)];rs=set(np.round([218,226,232.4,240,253,265,r0-1.2],2))
    for c,b,h in ringe:rs|={round(c-b,2),round(c+b,2),c}
    sei_=[(r,w(r)+max([h for c,b,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<=r0-1]
    for sg in(1,-1):
        g=rev([(r0,w0)]+sei_,-n);g=g if sg<0 else g;q=g.V*[1,1,sg];g=Geo(q,g.T if sg<0 else g.T[:,::-1],g.UV);p.add(g if _nach_aussen(g) else g.flip(),'reifen')
    g_=kind=='slick';ys=np.linspace(-T,T,(9 if sei=='v' else 11)-2*g_);xs=np.linspace(0,P_,4-g_);d=3.6;F=box(0,-T,P_,T)
    if kind=='slick':rl=Polygon()
    else:
        L=[]
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-1,0,1):
                x=v+j*P_;q=spline([(x,sg*T*.10),(x+P_*.13,sg*T*.34),(x+P_*.42,sg*T*.62),(x+P_*.92,sg*T*.92)],7);dq=np.gradient(q,axis=0);nn=np.stack([-dq[:,1],dq[:,0]],1);nn/=np.linalg.norm(nn,axis=1,keepdims=True);b=np.interp(np.linspace(0,1,7),[0,.2,.6,1],[.5,2.3,2.0,.6])[:,None];L.append(Polygon(np.concatenate([q+nn*b,(q-nn*b)[::-1]])).buffer(0))
                q=spline([(x+P_*.62,sg*T*.36),(x+P_*.74,sg*T*.52),(x+P_*.98,sg*T*.68)],4);L.append(LineString(q).buffer(1.2,quad_segs=1))
        rl=unary_union(L).intersection(F).simplify(.2)
    oben=_zellen(F.difference(rl),xs,ys);gs=[Geo(_lauf(R,rc,oben.V[:,0],oben.V[:,1],0.),oben.T)]
    if not rl.is_empty:
        u=_zellen(rl,xs,ys);gs.append(Geo(_lauf(R,rc,u.V[:,0],u.V[:,1],-d),u.T))
        for q in(rl.geoms if hasattr(rl,'geoms') else [rl]):
            for l in[q.exterior]+list(q.interiors):
                c=V3(l.coords);c=c if area2(c[:-1])>0 else c[::-1];c=c[::-1] if l is not q.exterior else c
                for a,b in zip(c[:-1],c[1:]):
                    if abs(a[0]-b[0])<1e-6 and(abs(a[0])<1e-6 or abs(a[0]-P_)<1e-6):continue
                    t=np.unique(np.round([0.,1.]+[(g_-a[k_])/(b[k_]-a[k_]) for k_,G_ in((0,xs),(1,ys)) if abs(b[k_]-a[k_])>1e-9 for g_ in G_ if 1e-6<(g_-a[k_])/(b[k_]-a[k_])<1-1e-6],9))[:,None];s=a+(b-a)*t;gs.append(grid(np.stack([_lauf(R,rc,s[:,0],s[:,1],0.),_lauf(R,rc,s[:,0],s[:,1],-d)],1)))
    if not _nach_aussen(gs[0]):gs[:2]=[g.flip() for g in gs[:2]]
    else:gs[2:]=[g.flip() for g in gs[2:]]
    e=join(gs);p.add(join([e.xf(rotm((0,0,1),360/N*i)) for i in range(N)]),'reifen')
    def ring(txt,size,a0,rr,sg,h=.5):
        g=text_geo(txt,FX,size,h,.8,0,True,seg=2);x,y,z=g.V.T;a=a0-x/rr;r=rr+y;return Geo(np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*(w(r)+z-.1)],1),g.T,g.UV)
    for sg in(1,-1):
        for t,s,a0 in((('SUPERMOTO' if kind!='slick' else 'RACE SLICK'),11.,math.pi/2),(k['txt'],6.6,-math.pi/2)):p.add(ring(t,s,a0,254.,sg),'reifen',1.0 if kind=='slick' else .30)
    return p
# ================================================================ Speichenrad: schwarze Felge mit tiefem Bett, 36 dunkle Speichen dreifach gekreuzt
NRV,NRH=31.,37.
def felge(sei):
    f=RAD[sei]['fl'];tb=26. if sei=='v' else 34.
    hf=[(220.5,f-1.2),(226,f),(231,f+1.4),(232.6,f+3.4),(231.6,f+5.7),(228,f+6.6),(224,f+5.6),(221,f+2.2),(216.5,f-.6),(215.6,f-4.5),(211.5,tb-3),(209.,tb-9),(206.6,9),(206.,0)]
    pr=[(220.5,-f+1.2)]+hf+[(r,-z) for r,z in hf[::-1][1:-1]];p=P((rev(fillet(pr,[0]+[.8]*10+[0]*(len(pr)-21)+[.8]*10,120,True),-80,closed_prof=True),'felge',None))
    sp=[];ni=[];hd=[];rn=NRV if sei=='v' else NRH;zf=(24.,24.) if sei=='v' else (24.,26.)
    nip=rev([(3.3,-2.6),(3.3,2.4),(2.7,3.2),(2.5,14.),(1.8,14.8)],7)
    for i in range(36):
        s=1 if i%2 else -1;k=(i//2)%2;a0=rad(i*10+5);a1=a0+rad(62 if k else -62);F=V3([math.cos(a0)*207,math.sin(a0)*207,s*5.]);z=zf[s>0]+(2.4 if k else -2.4);b=V3([math.cos(a1)*rn,math.sin(a1)*rn,s*z]);d=unit(F-b)
        sp.append(tube([b-d*2,b+d*6,F-d*4],1.75,-6,caps=None,fil=0));ni.append(nip.xf(aim(-d),F));hd.append(rev([(3.4,0),(2.4,1.9),(0,2.3)],6).xf(aim((0,0,s if k else -s)),b+[0,0,(1.4 if k else -1.4)*s]))
    p.add(join(sp),'bruenier');p.add(join(ni),'stahl');p.add(join(hd),'stahl');p+=valve(95,205);return p
def _kranz(R,ri,n,lappen,loch,dick=3.):
    """roter Träger: Ring mit n Lappen (Scheibenschrauben)"""
    g=Point(0,0).buffer(ri+7,quad_segs=16)
    for i in range(n):
        a=rad(360/n*i);e=(math.cos(a),math.sin(a));g=g.union(LineString([(e[0]*ri,e[1]*ri),(e[0]*(R-lappen/2),e[1]*(R-lappen/2))]).buffer(lappen/2,quad_segs=4))
    g=g.buffer(4,quad_segs=4).buffer(-4,quad_segs=4).difference(Point(0,0).buffer(ri,quad_segs=14))
    if loch:
        for i in range(n):a=rad(360/n*(i+.5));g=g.difference(Point((ri+5)*math.cos(a),(ri+5)*math.sin(a)).buffer(loch,quad_segs=4))
    g=g.simplify(.25);return ext(V3(g.exterior.coords)[:-1],-dick/2,dick/2,.7,[V3(q.coords)[:-1] for q in g.interiors],k=1)
def nabe_v():
    """silberne schlanke Nabe mit zwei Speichenflanschen, rechts roter Kranz Ø 90, links roter Scheibenträger"""
    pr=[(0,-66),(14,-66),(15,-65),(15,-55),(22,-54),(23.5,-52),(23.5,-34),(27,-30),(36,-28.6),(37,-27.6),(37,-22),(36,-21),(24,-18.5),(19,-10),(19,10),(24,18.5),(36,21),(37,22),(37,27.6),(36,28.6),(27,30),(23.5,34),(23.5,48),(15,50),(15,65),(14,66),(0,66)]
    p=P((rev(fillet(pr,1.,60),40),'gefraest',None));g=Point(0,0).buffer(40.5,quad_segs=20)
    for i in range(6):
        for d in(-11,11):g=g.union(affinity.rotate(box(38,-3.6,46.5,3.6),i*60+d,origin=(0,0)))
        g=g.union(affinity.rotate(box(38,-8,43.5,8),i*60,origin=(0,0)))
    ig=Point(0,0).buffer(33.5,quad_segs=16)
    for i in range(12):ig=ig.difference(Point(34.5*math.cos(rad(i*30)),34.5*math.sin(rad(i*30))).buffer(3.2,quad_segs=4))
    g=g.buffer(1.2,quad_segs=3).buffer(-1.2,quad_segs=3).difference(ig).simplify(.22);p.add(ext(V3(g.exterior.coords)[:-1],40.,44.,.8,[V3(q.coords)[:-1] for q in g.interiors],k=1),'rot')
    for s in(1,-1):p.add(rev([(23.2,s*48.4),(15.2,s*50.4)] if s>0 else [(23.2,-52.6),(15.2,-54.6)],28),'gummi')
    return p
def nabe_h():
    pr=[(0,-76.6),(17,-76.6),(18,-75.6),(18,-64),(38,-63),(40,-61),(40,-52),(38,-50),(30,-48),(27,-40),(28,-33),(42,-30),(43,-29),(43,-22),(42,-21),(27,-18),(23,-10),(23,10),(27,18),(42,21),(43,22),(43,29),(42,30),(28,33),(27,42),(38,45),(39,46),(39,50.5),(38,51.5),(18,52),(18,77),(17,78),(0,78)]
    p=P((rev(fillet(pr,1.,60),40),'gefraest',None))
    return p
def _welle(R,n,tief,m=8):
    a=np.linspace(0,2*np.pi,n*m,endpoint=False);w=.5+.5*np.cos(a*n);w=w**.7;return np.stack([(R-tief*(1-w))*np.cos(a),(R-tief*(1-w))*np.sin(a)],1)
def _loch(r0,r1,a,b0,b1,rr=3.,s=0.):
    P0=[(r0,-b0/2/r0),(r0,b0/2/r0),((r0+r1)/2,(b0+b1)/4/((r0+r1)/2)),(r1,b1/2/r1),(r1,-b1/2/r1),((r0+r1)/2,-(b0+b1)/4/((r0+r1)/2))];q=[(r*math.cos(rad(a)+t+rad(s)*(r-r0)/(r1-r0)),r*math.sin(rad(a)+t+rad(s)*(r-r0)/(r1-r0))) for r,t in P0];return fillet(q,rr,40,True)
@cached
def scheibe_v():
    """dunkle Wellenscheibe Ø 260 nach Foto 2: Band mit acht Ecken, an jeder Ecke zwei Langlöcher, Innenrand wellig, sechs Arme nach innen; kleiner roter Träger Ø 134"""
    n=8;a=np.linspace(0,2*np.pi,n*14,endpoint=False);w=(.5+.5*np.cos(a*n))**.8;R_=112.5+17.5*w;g=Polygon(np.stack([R_*np.cos(a),R_*np.sin(a)],1));r_=90+8.*(.5+.5*np.cos(a*n));g=g.difference(Polygon(np.stack([r_*np.cos(a),r_*np.sin(a)],1)))
    for i in range(6):
        t=np.linspace(0,1,7);q=[((58+42*k)*math.cos(rad(i*60+20-14*k)),(58+42*k)*math.sin(rad(i*60+20-14*k))) for k in t];g=g.union(LineString(q).buffer(7.2,quad_segs=4))
    g=g.buffer(3.5,quad_segs=4).buffer(-3.5,quad_segs=4)
    for i in range(n):
        for d,e in((-1,34),(1,34)):
            m=rad(i*360/n+d*11.);c=(110.6*math.cos(m),110.6*math.sin(m));v=m+math.pi/2+d*rad(21);L=13.4
            g=g.difference(LineString([(c[0]-L*math.cos(v),c[1]-L*math.sin(v)),(c[0]+L*math.cos(v),c[1]+L*math.sin(v))]).buffer(3.7,quad_segs=3))
    for i in range(6):g=g.difference(Point(61*math.cos(rad(i*60+19)),61*math.sin(rad(i*60+19))).buffer(3.6,quad_segs=4))
    g=g.simplify(.22);p=P((ext(V3(g.exterior.coords)[:-1],-2.2,2.2,.6,[V3(q.coords)[:-1] for q in g.interiors],k=1),'bruenier',dict(b=None,abrieb=.35)));p.add(_kranz(67,26,6,15,3.4,5.).xf(rotm((0,0,1),19),(0,0,-3.4)),'rot')
    for i in range(6):
        a_=rad(i*60+19);p+=bolt(7,12,3.6,typ='inbus').xf(t=(61*math.cos(a_),61*math.sin(a_),2.2));a_+=.5;p+=bolt(6,10.4,3.4,typ='inbus',washer=False).xf(t=(33*math.cos(a_),33*math.sin(a_),-.9))
    return p
@cached
def scheibe_h():
    """Wellenscheibe Ø 220, Stahl hell, runde Löcher und Fenster (Foto 1)"""
    n=10;o=_welle(110,n,8,10);H=[circle(30,30)]
    for i in range(n):
        H.append(_loch(90,99,i*36,9,11,3.6,10));H.append(circle(3.4,8,(94*math.cos(rad(i*36+12)),94*math.sin(rad(i*36+12)))));H.append(circle(3.4,8,(86*math.cos(rad(i*36+24)),86*math.sin(rad(i*36+24)))))
    for i in range(6):H.append(_loch(45,74,i*60+30,26,46,7,8))
    p=P((ext(o,-2,2,.5,H,k=1),'gefraest',None))
    for i in range(6):a=rad(i*60);p+=bolt(6,10.5,3.4,typ='inbus').xf(t=(36*math.cos(a),36*math.sin(a),2))
    return p
@cached
def _sattel_guss(gross):
    """Schwimmsattel um eine Scheibe bei z = 0; Kolbenseite +z"""
    def fn(x,y,z):
        d=s_box(x,y,z,(0,3,13),(38,20,14),7);b=smin(s_cyl(x,y,z,(-17,-3,-24),(-17,-3,-5),17,5),s_cyl(x,y,z,(17,-3,-24),(17,-3,-5),17,5),10);b=smin(b,s_box(x,y,z,(0,15,-6),(33,7,16),5),6);b=smax(b,-s_box(x,y,z,(0,-6,-24),(5,14,5),2),2.);d=smin(d,b,4)
        d=smax(d,-s_box(x,y,z,(0,-10,0),(60,25,5.2),1.),1.5);d=smax(d,-s_box(x,y,z,(0,14,0),(12,14,9),3),2.);d=smin(d,s_cyl(x,y,z,(-15,-3,8),(-15,-3,37),16,3),4);d=smin(d,s_cyl(x,y,z,(15,-3,8),(15,-3,37),16,3),4)
        for s in(-1,1):d=smin(d,s_cyl(x,y,z,(s*37,10,6),(s*37,10,36),8.5,2),5)
        d=smin(d,s_cap(x,y,z,(12,16,26),(22,26,28),7),5);r=np.sqrt((np.abs(x)-15)**2+(y+3)**2);d=smax(d,-smax(np.abs(r-9.5)-2.6,35.4-z,.4),.8);return d
    return sdf_geo(fn,(-54,-32,-26),(54,36,42),1.9,tris=1800)
def sattel(R,winkel,kolben=1,m='motor'):
    p=P((_sattel_guss(1),m,dict(b=None,abrieb=.2)));p.add(ext(rrect(50,9,2),-9,-5,.6,k=1).xf(t=(0,-26,0)),'heiss',.2);p.add(ext(rrect(50,9,2),5,9,.6,k=1).xf(t=(0,-26,0)),'heiss',.2)
    for s in(-1,1):p+=bolt(8,13,6,typ='hex').xf(t=(s*37,10,36));p.add(rev([(0,-14),(6.2,-14),(7.6,-12),(7.6,-6),(6.8,-3),(7.6,0),(7.6,5),(0,5)],12).xf(t=(s*37,10,18.5)),'gummi')
    p.add(rev([(4.2,0),(4.2,5),(3.2,6),(3.2,12),(0,12.5)],10).xf(aim((-.35,.9,.2)),(-20,20,24)),'stahl')
    if kolben<0:p=p.xf(S=(1,1,-1))
    a=rad(winkel);er=V3([math.cos(a),math.sin(a),0]);et=V3([-er[1],er[0],0]);M=np.stack([-et,er,[0,0,1.]],1);M=M if np.linalg.det(M)>0 else np.stack([et,er,[0,0,1.]],1);return p.xf(M,er*R)
SXV,SXH=-49.,55.                                                                   # Scheibenebenen
def _pol(q,A):c=V3(q,float)-A;return math.hypot(c[1],c[2]),math.degrees(math.atan2(c[2],c[1]))
GOLD=('heiss',.30)                                                                 # blasses Champagner
# ================================================================ Gabel: rote Außenrohre, goldene Brücken
U0,U1=uz(MA.ROT_UNTEN_Z),uz(MA.KAPPE[2])                                             # rotes Rohr unten / Kappe oben
UBO,UBU=uz(1072.),uz(855.)                                                          # Brückenmitten
def rohrschrift(txt,h,ua,ub,R,s,w0,x0,font=FB,neig=.5,gross=1.42,rand=0.):
    """aufgeklebte Schrift auf einem Rohr entlang u: fein geteilt, damit sie der Rundung folgt; s = Seite, w0 = Winkel der Mitte nach vorn; erster Buchstabe groesser; rand = um so viel mm breiter (dunkle Unterlage)"""
    k=h/gross/.727;P1,_=text_polys(txt[0],font,k*gross,0,4);P2,_=text_polys(txt[1:],font,k,.6,4);A=unary_union([Polygon(o,l) for o,l in P1]);B_=unary_union([Polygon(o,l) for o,l in P2]);A=affinity.scale(A,1.12,1,origin=(0,0));B_=affinity.translate(affinity.scale(B_,1.12,1,origin=(0,0)),A.bounds[2]-B_.bounds[0]*1.-h*.17,0)
    g=unary_union([affinity.affine_transform(q,[1,neig,0,1,0,0]) for q in(A,B_)]).buffer(.5,quad_segs=1);x0_,y0,x1,y1=g.bounds;g=affinity.translate(g,-(x0_+x1)/2,-(y0+y1)/2);g=affinity.scale(g,(ua-ub)/(x1-x0_),h/(y1-y0),origin=(0,0))
    if rand:g=g.buffer(rand,quad_segs=2)
    g=g.simplify(.15);x0_,y0,x1,y1=g.bounds;d=4. if rand else 3.4;z=_zellen(g,np.linspace(x0_-.1,x1+.1,4 if rand else 5),np.arange(y0-.1,y1+d,d));x,y=z.V[:,0],z.V[:,1];a=w0+s*y/R*1.;V=np.stack([s*(x0+R*np.cos(a)),R*np.sin(a),(ua+ub)/2-x],1);q=Geo(V,z.T);n=np.cross(q.V[q.T[:,1]]-q.V[q.T[:,0]],q.V[q.T[:,2]]-q.V[q.T[:,0]]);c=q.V[q.T].mean(1)-[s*x0,0,0];return q if (n[:,0]*c[:,0]+n[:,1]*c[:,1]).sum()>0 else q.flip()
def gabel_oben():
    """rotes Außenrohr Ø 56 mit Bund unten, Staubkappe, Kappe oben mit Einsteller, Schrift FANTIC weiß"""
    p=P();L=[(20.9,U0+3),(27.6,U0+3),(30.4,U0+4.4),(30.4,U0+17),(28.6,U0+21),(28,U0+30),(28,UBU-30),(27.4,UBU-20),(27.4,U1-3),(26.2,U1-1),(21,U1-1)];p.add(rev(L,48).xf(t=(HX,0,0)),'lack2')
    p.add(rev([(20.7,U0-5),(24.4,U0-5),(26.4,U0-3),(26.6,U0+3.1),(20.7,U0+3.2)],36).xf(t=(HX,0,0)),'gummi')
    p.add(lathe([(22.6,U1-1.2),(22.6,U1+4),(20.4,U1+6),(9,U1+6),(9,U1+10),(7.6,U1+11),(0,U1+11)],12,.7).xf(t=(HX,0,0)),'schwarz');p+=bolt(5,9,2.6,typ='inbus',washer=False).xf(t=(HX+14,0,U1+6))
    # schwarze Gummischellen der Lampenmaske (Foto 1 und 2: zwei Bänder zwischen den Brücken)
    for z in(1016.,934.):
        u=uz(z);p.add(rev([(27.9,u-13),(31.4,u-13),(32.4,u-11.6),(32.4,u+11.6),(31.4,u+13),(27.9,u+13)],40).xf(t=(HX,0,0)),'gummi')
    p=p.both();ua,ub=uz(806.),uz(652.)                                            # Schrift FANTIC weiß längs, von oben nach unten zu lesen, außen und leicht nach vorn
    for s in(1,-1):p.add(rohrschrift('FANTIC',41.,ua,ub,28.42,s,rad(17),HX),'dekorw');p.add(rohrschrift('FANTIC',41.,ua,ub,28.14,s,rad(17),HX,rand=1.1),'plastik')
    return fk(p)
@cached
def _bruecke(oben,stand=2):
    """gefräste goldene Brücke: Platte mit Taschen, hohe Klemmaugen, hinten geschlitzt mit zwei Schrauben"""
    z0,z1=(-14.,14.) if oben else (-14.,14.);e=17 if oben else 20
    kr=lambda x,y,r,q=8:Point(x,y).buffer(r,quad_segs=q);co=lambda r:V3(r.coords)[:-1]
    K=Polygon([(-HX,-e),(-HX+10,18),(-44,15 if oben else 20),(44,15 if oben else 20),(HX-10,18),(HX,-e),(40,-OFF-20),(-40,-OFF-20)]);pl=unary_union([K]+[kr(s*HX,0,33.) for s in(1,-1)]+[kr(0,-OFF,29.)]).buffer(8,quad_segs=3).buffer(-8,quad_segs=3)
    au=[unary_union([kr(s*HX,0,35.5),box(min(s*(HX+8),s*(HX+42)),-14,max(s*(HX+8),s*(HX+42)),13)]).buffer(-4).buffer(4,quad_segs=4) for s in(1,-1)]
    for i,s in enumerate((1,-1)):pl=pl.difference(au[i].buffer(.02))
    pl=max(pl.geoms,key=lambda g:g.area) if hasattr(pl,'geoms') else pl
    ta=pl.buffer(-7).difference(unary_union([kr(0,-OFF,36.),box(-7,-90,7,90)]+[kr(s*HX,0,42) for s in(1,-1)])).buffer(-3).buffer(3,quad_segs=3).simplify(.15);LL=[co(g.exterior) for g in(ta.geoms if hasattr(ta,'geoms') else [ta]) if g.area>90]
    p=P();o=co(pl.simplify(.15).exterior);p.add(ext(o,z0+3,z1-7,1.2,k=1),*GOLD);p.add(ext(o,z1-7.01,z1-1,1.4,LL,k=1,bot=False),*GOLD)
    for i,s in enumerate((1,-1)):
        g=au[i].difference(kr(s*HX,0,27.9)).difference(box(min(s*(HX+20),s*(HX+60)),-1.1,max(s*(HX+20),s*(HX+60)),1.1)).simplify(.25);g=max(g.geoms,key=lambda q:q.area) if hasattr(g,'geoms') else g
        p.add(ext(co(g.exterior),z0,z1,1.4,[co(r) for r in g.interiors],k=1),*GOLD)
        for z in(-6.5,6.5):p+=bolt(7,11,5.5,typ='inbus',washer=False).xf(aim((0,1,0)),(s*(HX+35.5),13,z))
        for z in(-9.,0.,9.):w=np.radians(np.linspace(96,232,9) if s<0 else np.linspace(84,-52,9));p.add(sweep(np.stack([s*HX+35.6*np.cos(w),35.6*np.sin(w),np.full(9,z)],1),[(-1.5,-1.3),(1.5,-1.3),(1.5,1.3),(-1.5,1.3)]),*GOLD)
    return p
def bruecken():
    p=_bruecke(True).xf(t=(0,0,UBO))+_bruecke(False).xf(t=(0,0,UBU))
    p.add(rev([(15,UBU+13),(15,UBU+20),(30,UBU+20),(30,UBU+26),(26,UBU+27),(16.8,UBU+27)],32).xf(t=(0,-OFF,0)),'gummi');p.add(tube([(0,-OFF,UBU-22),(0,-OFF,UBU+16)],17,24),*GOLD);p.add(lathe([(0,0),(15,0),(17,2),(17,12),(14,14),(9,14),(9,8),(0,8)],8,.6).xf(t=(0,-OFF,UBO+14)),'edelstahl');p.add(rev([(21,0),(21,2),(9,2)],28).xf(t=(0,-OFF,UBO+13)),'stahl')
    p.add(tube([(0,-OFF,UBO-34),(0,-OFF,UBO-12)],19,24),'schwarz')
    for s in(1,-1):p.add(ext(rrect(12,16,3),8,30,1.4,k=1).xf(t=(s*34,-OFF-16,UBU)),*GOLD)
    return fk(p)
# ================================================================ Gabel unten: Chromrohr, silberner Gabelfuß, weißer Schützer mit Ring
UF0=uz(330.);USP=uz(631.);SR=41.                                                    # Oberkante Gabelfuß, Spitze des Schützers
@cached
def _fuss():
    """Achsfaust rechts: Rohr mündet in einen Klotz, vorn das runde Auge der Achse, unten geschlitzt und geklemmt"""
    def fn(x,y,z):
        d=s_cyl(x,y,z,(HX,0,-8),(HX,0,62),26.5,3);d=smin(d,s_cyl(x,y,z,(73,VL,0),(117,VL,0),23.5,3),12);d=smin(d,s_box(x,y,z,(96,16,-2),(20,22,20),6),8);d=smin(d,s_box(x,y,z,(96,VL-2,-24),(18,13,9),3),5)
        d=smax(d,-s_box(x,y,z,(96,VL+1,-30),(40,1.2,22),.1),.5);d=smax(d,-s_cyl(x,y,z,(HX,0,48),(HX,0,80),20.8,.2),.5);d=smax(d,-s_cyl(x,y,z,(112,VL,0),(130,VL,0),15.4,.6),.8);return smax(d,-s_box(x,y,z,(128,4,20),(6,8,16),3),2)
    return sdf_geo(fn,(66,-32,-42),(124,68,70),2.1,tris=2300)
def schuetzer():
    """weiße Halbschale vor dem Chromrohr: Oberkante fast gerade mit runden Ecken (beide Fotos), hinten außen schräg abfallend, dünner aufgesetzter Rand; Bildlage uv_schuetzer"""
    L_=USP-UF0+4;D=np.r_[0,1.2,3.4,5,9,15,23,31,42,55,66,80,100,.5*L_,.58*L_,.68*L_,.8*L_,.9*L_,L_];n=20;Q=[]
    for ds in D:
        k=ds/L_;lo=np.interp(ds,[0,1.2,3.4,9,15,31,62,88,115,.75*L_,L_],[60,54,50,42,37,23,4,-9,-13,-22,-26]);hi=np.interp(ds,[0,1.2,3.4,8,14,24,36,100,.45*L_,.72*L_],[94,102,108,117,125,134,143,148,150,128]);R=np.interp(k,[0,.45,.9,1],[SR,SR,SR-3.6,SR-5]);g_=3.3/R*57.3;a=np.r_[lo,lo+g_*.95,lo+g_*1.4,np.linspace(lo+g_*1.4,hi-g_*1.4,n-4)[1:-1],hi-g_*1.4,hi-g_*.95,hi];r=np.full(n,R);r[[1,n-2]]+=1.3;r[[0,n-1]]+=.7
        if ds<4:r[:]=np.maximum(r,R+(.7 if ds==0 else 1.3))
        a=np.radians(a);Q.append(np.stack([HX+r*np.cos(a)*1.02,r*np.sin(a)*.98,np.full(n,USP-ds)],1))
    Q=np.stack(Q);p=P();c=V3([HX,0,0]);d=Q-c;d[...,2]=0;r=np.linalg.norm(d,axis=2,keepdims=True);I=c*[1,0,0]+d*(r-2.6)/r;I[...,2]=Q[...,2]
    def aus(g,s):
        z=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);e=g.V[g.T].mean(1)-c;return g if s*(z[:,0]*e[:,0]+z[:,1]*e[:,1]).sum()>0 else g.flip()
    p.add(fk(P((aus(grid(Q),1),'lack',None))).it[0][0],'lack',dict(b=None,uv2=MA.uv_schuetzer))
    p.add(fk(P((aus(grid(I),-1),'lack',None))).it[0][0],'lack');mi=Q[len(Q)//2:,n//2].mean(0)
    for A,B in((Q[:,0],I[:,0]),(I[:,-1],Q[:,-1]),(I[0],Q[0])):
        g=grid(np.stack([A,B],1));q=g.V[g.T];w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);p.add(fk(P((g if (w[:,2].sum()>0 if A is I[0] or np.ptp(A[:,2])<1 else (w*(q.mean(1)-mi)*[1,1,.2]).sum()>0) else g.flip(),'lack',None))).it[0][0],'lack')      # Rand
    return p
def ring_():
    """weißer Klemmring über dem Gabelfuß mit seitlicher Schraube"""
    p=P();R=SR-1.6;a0,a1=-40,150;b=P();a=np.radians(np.linspace(a0,a1,22));H=[UF0-32,UF0-31,UF0+5,UF0+7]
    o=np.concatenate([np.stack([R*np.cos(a),R*np.sin(a)],1),np.stack([29*np.cos(a[::-1]),29*np.sin(a[::-1])],1)]);p.add(ext(o,UF0-34,UF0+6,2.,k=2).xf(t=(HX,0,0)),'lack')
    w=rad(38);n_=V3([math.cos(w),math.sin(w),0]);M=aim(n_,(0,0,1));p.add(ext(rrect(27,30,10,20),-7,2.6,1.6,k=2).xf(M,V3([HX,0,UF0-29])+n_*(R-1)),'lack');p+=bolt(6,11,3.4,typ='inbus').xf(M,V3([HX,0,UF0-34])+n_*(R+1.6));p.add(rev([(27,UF0-34),(30.5,UF0-33),(30.5,UF0+10),(27,UF0+11)],36).xf(t=(HX,0,0)),'lack');return p
def gabel_unten():
    p=P();p.add(rev([(20.4,40),(20.4,uz(760.))],40).xf(t=(HX,0,0)),'chrom');p.add(_fuss(),'gabelalu');p+=ring_()
    p+=bolt(16,26,5.5,typ='inbus',washer=False).xf(aim((1,0,0)),(111.6,VL,0))
    for d in(-9,9):p+=bolt(7,11.5,6,typ='inbus',washer=False).xf(aim((0,1,0)),(96+d,VL+11,-25))
    p=p.both();p=fk(p);q=schuetzer();p+=q+q.mir()
    p.add(tube([AF+[-110,0,0],AF+[110,0,0]],8.6,18),'stahl');p.add(rev([(9,50),(15.4,50),(15.4,74),(9,74)],24).xf(AX,AF),'gefraest');p.add(rev([(9,-74),(15,-74),(15,-66),(9,-66)],24).xf(AX,AF),'gefraest')
    # Sattelhalter links: Alublatt vom Gabelfuß nach hinten
    o=fillet([(-6,-26),(20,-16),(22,34),(-20,62),(-74,52),(-92,24),(-88,-22),(-70,-32),(-40,-20)],[8,8,10,14,12,10,8,8,16],14,True);M=np.stack([FR[:,1],FR[:,2],V3([-1.,0,0])],1);g=ext(o,0,7,1.2,[circle(11,18,(-46,14))],k=1).flip();p.add(g.xf(M,fp(-78,0,24)),'gabelalu');return p
def sattel_v():
    R,w=_pol((0,591,300),AF);p=onx(sattel(0.,0.,-1,'kasten').xf(S=(1.24,1.32,1.)).xf(rotm((0,0,1),194),(127*math.cos(rad(194)),127*math.sin(rad(194)),0)),AF+[SXV,0,0]);p+=bolt(8,13,6,typ='inbus').xf(aim((-1,0,0)),fp(-85,-62,50))+bolt(8,13,6,typ='inbus').xf(aim((-1,0,0)),fp(-85,-76,-8));return p
# ================================================================ Schwinge: weißer Kasten, zum Rad schmaler, Ausfaller blank mit Fenster und Spanner
_so=V3(MA.UMRISS['schwinge_oben'])[:,1:][::-1];_su=V3(MA.UMRISS['schwinge_unten'])[:,1:][::-1]
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
def _arm(li=False):
    """rechts: vorn schmal zwischen den Rahmenplatten (innen x 82), dahinter Außenseite x 100. links: vorn innen neben der Kette, zwischen oberem und unterem Trum nach außen, hinten außerhalb der Kette"""
    ys=np.array([-150,-171,-200,-236,-262,-300,-330,-360,-400,-460,-517,-580,-632,-672,-680.]);zo=np.interp(ys,_so[:,0],_so[:,1]);zu=np.interp(ys,_su[:,0],_su[:,1]);zo[:4]=[489,490,484,476];zu[:4]=[418,416,412,407]
    if li:xa=np.array([66,66,66,66,82,100]+[104.]*9);xi=np.array([44,44,44,46,60,74]+[91.5]*9);zo[4:7]=[450,449,445];zu[4:7]=np.maximum(zu[4:7],[398,390,384])
    else:xa=np.array([79,79,79,79.5,92,99]+[100.]*9);xi=np.array([50,52,56,58,66,73,75]+[76.]*8)
    R=[]
    for y,o,u,a,i in zip(ys,zo,zu,xa,xi):
        q=fillet([(i,u),(a,u),(a,o),(i,o)],[min(7,(a-i)*.4)]*4,22,True);R.append(np.stack([q[:,0]*(-1 if li else 1),np.full(len(q),y)-(q[:,1]-(o+u)/2)*.18,q[:,1]],1))
    g=loft(R);return g if _vol(g)>0 else g.flip()
def schwinge():
    p=P((_arm(),'lack',None),(_arm(True),'lack',None))
    # Beschriftungsfeld außen als aufgelegte Fläche (Bildlage uv_schwinge)
    for s in(1,-1):
        yy=np.linspace(-677,-336,16);zo=np.minimum(np.interp(yy,_so[:,0],_so[:,1])-6.5,428.);zu=np.interp(yy,_su[:,0],_su[:,1])+6.5;Q=np.stack([np.stack([np.full(16,100.35 if s>0 else -104.35),yy,zu+(zo-zu)*t],1) for t in(0,.33,.67,1.)],1);g=grid(Q);n=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if s*n[:,0].sum()>0 else g.flip();p.add(g,'lack',dict(b=None,uv2=MA.uv_schwinge))
    p.add(tube([(-79,-171,454),(79,-171,454)],18,28,bev=2),'lack');p.add(tube([(-82,-292,414),(82,-292,414)],19,24),'lack');p.add(tube([(-129,-171,454),(129,-171,454)],8.5,16),'stahl')
    for s in(1,-1):p+=bolt(16,27,9,typ='mutter' if s<0 else 'hex').xf(aim((s,0,0)),(s*128,-171,454)) if s<0 else P((rev([(8,0),(16,0),(16,3),(14.6,4),(8,4)],28).xf(aim((s,0,0)),(s*127,-171,454)),'stahl',None))
    # Ausfaller (Foto 1): blanker offener Rahmen hinter dem weißen Kasten, zwei Fenster übereinander, Achse sitzt vertieft im Schieber, Spannschraube nach hinten
    zo=lambda y:float(np.interp(y,_so[:,0],_so[:,1]));zu=lambda y:float(np.interp(y,_su[:,0],_su[:,1]))
    for s in(1,-1):
        o=fillet([(-676,zu(-676)-2),(-676,zo(-676)+2),(-748,322),(-762,314),(-762,282),(-748,274)],[3,3,6,5,5,6],20,True);wi=fillet([(-683,287),(-683,330),(-751,313),(-751,286)],4,20,True)
        xm,hb,ax=(89.,10.,97.5) if s>0 else (97.,4.,100.)
        for x,w in((ax,4.6),(81.5,2.5)):
            if s<0 and x<90:continue                                              # links laeuft dort die Kette
            q=P((ext(o,x-w,x+w,1.2,[wi],k=1).xf(YZ),'alu',None));p+=q if s>0 else q.mir()
        for z,h in((283,7),(300,3.5),(318,7)):p.add(ext(rrect(20 if h>5 else 66,h,1.2),-hb,hb,.6).xf(YZ,(s*xm,-754 if h>5 else -718,z)),'alu')
        p.add(ext(rrect(6,40,2),-hb-2,hb+2,1).xf(YZ,(s*xm,-759,298)),'alu');p.add(ext(rrect(26,24,3),-hb-1,hb+4,1.4,k=1).xf(YZ,(s*xm,-698,308)) if s>0 else ext(rrect(26,24,3),-hb-4,hb+1,1.4,k=1).xf(YZ,(s*xm,-698,308)),'gefraest')
        p.add(tube([(s*xm,-772,297),(s*xm,-708,306)],3.4,10),'edelstahl');p+=bolt(7,11,6,typ='mutter',washer=False).xf(aim((0,-1,-.14)),(s*xm,-762,298))
        p+=bolt(14,22,7,typ='mutter' if s<0 else 'hex',ueber=5 if s<0 else None).xf(aim((s,0,0)),(s*(102 if s>0 else 104.5),-697.5,307.5))
    p.add(tube([(-103,AR[1],AR[2]),(103,AR[1],AR[2])],8.4,16),'stahl')
    for a,b in((78.4,80),(-92,-84.)):p.add(rev([(8.6,a),(15,a),(15,b),(8.6,b)],22).xf(AX,AR),'gefraest')
    # Bremsleitung auf dem Holm
    c=[V3(q,float) for q in((134,-298,506),(128,-322,503),(110,-362,474),(93,-420,449),(88,-500,430),(84,-580,412),(80,-630,404),(74,-655,396))];p+=zug(c,3.6,30,'gummi',False)
    for y in(-440,-540):z=float(np.interp(y,[-500,-400,-300],[432,452,474]));p.add(ext(rrect(14,9,2),-9,6,1,k=1).xf(t=(90,y,z)),'plastik')
    p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(-68,-212,492),(12,46,3),1.5),(-84,-262,486),(-52,-162,498),2.4,tris=240),'plastik');return p
def sattel_h():
    """silberner Einkolbensattel steht über der Achse auf der Schwinge (Foto 1); Halter um die Achse"""
    p=onx(sattel(103.,92.,1,'gabelalu').xf(S=(.92,.92,.86)),AR+[SXH,3,6]);g=unary_union([Point(-697.5,307.5).buffer(28),Polygon([(-714,322),(-742,384),(-744,404),(-650,408),(-648,388),(-676,322)]).buffer(4)]).buffer(6).buffer(-6);p.add(ext(V3(g.simplify(.2).exterior.coords)[:-1],-3.5,3.5,1,[circle(20.5,22,(-697.5,307.5)),circle(9,14,(-697,358))],k=1).xf(YZ,(68,0,0)),'gabelalu');return p
# ================================================================ Lenker
GI=V3(MA.GRIFF_INNEN,float)*[-1,1,1];GO=unit(V3(MA.GRIFF_AUSSEN,float)*[-1,1,1]-GI)      # linker Griff: Innenkante, Richtung nach außen
BK=fp(0,-4,uz(1072.)+48)                                                             # Klemmpunkt der Lenkstange
@cached
def _hebel():
    q=lever('schwarz',.72,7,7.,3.6);c=spline(V3([(-3,31,-27),(-3,38,-14),(-3,45,4),(-3.4,50,26),(-3.6,49,54),(-3.2,45,78),(-3,45.5,96)]),30);t=np.linspace(0,1,30);p=P(*([q.it[0]]+q.it[3:]))
    p.add(flachstab(c,np.interp(t,[0,.12,.3,.6,.9,1],[6.5,7,4.8,4,3.8,3.8]),np.interp(t,[0,.12,.28,.55,.88,1],[3.5,4.6,8.6,8.6,7.2,5.6]),16,3.4),'schwarz');e=c[-1]+unit(c[-1]-c[-3])*5.4;a=np.linspace(-1.45,1.45,11);p.add(rev([(0,-7.6)]+[(7.6*math.cos(x),7.6*math.sin(x)) for x in a]+[(0,7.6)],20).xf(aim(unit(c[-1]-c[-3])),e),'schwarz');return p
def griff():
    """Gummigriff außen mit Waffelmuster, innen Bund, Lenkerende geschlossen; Achse z nach außen, x oben"""
    n=36;a=np.arange(n)*2*math.pi/n;L=122.;Z=[(0,10,0),(0,22.5,0),(1.2,23.6,0),(3.4,23.6,0),(4.8,22,0),(7,17.4,0)];k=0
    for z in np.linspace(9,L-11,18):Z.append((z,15.6,1))
    Z+=[(L-9,17.2,0),(L-3,17.4,0),(L-1,16,0),(L,13,0),(L,0,0)];Q=[]
    for j,(z,r,m) in enumerate(Z):Q.append(np.stack([(r+(1.1*((np.arange(n)+j)%2) if m else 0))*np.cos(a),(r+(1.1*((np.arange(n)+j)%2) if m else 0))*np.sin(a),np.full(n,z)],1))
    return P((grid(np.stack(Q),False,True).flip(),'gummi',None))
def lenker():
    """-> P, Griffanfang links, Richtung, Rahmen: schwarze Stange Ø 22 mit Querstrebe, Klemmböcke, Hebel, Armaturen, Züge"""
    H=[BK,BK+[-62,0,0],BK+[-92,-2,8],V3([-168,258,1160]),V3([-205,248,1165]),GI,GI+GO*118];H=[V3(q,float) for q in H];p=P();M_=V3([-1,1,1.]);g=spline([q*M_ for q in H[:0:-1]]+H,64,alpha=.5);n_=len(g);x_=np.abs(g[:,0]);p.add(tube(g,np.interp(x_,[60,150,215],[14.2,12.4,11.1]),18),'bruenier')
    a=V3([-140,268,1151.]);c=unit(V3([1.,0,0]));p.add(tube([a+[0,6,4],a*M_+[0,6,4]],6.4,14),'bruenier')
    for s in(1,-1):q=V3([s*140,268,1151.]);p.add(sdf_geo(lambda x,y,z:s_cap(x,y,z,(s*146,265,1153),(s*132,275,1156),15.4,9.4),tuple(np.minimum([s*165,244,1130],[s*118,244,1130])),tuple(np.maximum([s*165,298,1178],[s*118,298,1178])),2.8,tris=420),'schwarz')
    uo=UBO+13
    for s in(1,-1):
        q=P();B=lambda x,y,z:smax(s_box(x,y,z,(0,0,-8),(14,18,30),4),11.3-np.sqrt(y*y+z*z),.5);q.add(sdf_geo(lambda x,y,z:smax(B(x,y,z),np.abs(z-.0)*-1+.6,.3),(-17,-21,-40),(17,21,25),2.0,tris=1050),*GOLD)
        for d in(-1,1):q+=bolt(8,13,7,typ='inbus').xf(t=(0,d*13,22))
        p+=q.xf(FR,BK+[s*34,0,0])
    M,t=bar_frame(GI,GO,unit((0,1,-.30)));li=_hebel()+switch_left();re=_hebel()+throttle_right();p+=li.xf(M,t)+re.xf(M,t).mir()
    # Züge: Kupplung, zwei Gaszüge, Kabel in Bögen vor dem Lenkkopf
    a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1];p+=zug([a,a+d*20,V3([-150,338,1184]),V3([-60,350,1166]),V3([-22,372,1104]),fp(-34,16,uz(960)),fp(-56,-6,uz(925)),fp(-60,-28,uz(890)),fp(-61,-37,uz(850))],3.,36,'gummi',False)
    q=(t+M@THR_CABLE[0])*M_;w=(M@THR_CABLE[1])*M_
    for k,o in enumerate((0.,9.)):p+=zug([q+[0,0,-o],q+w*18+[0,0,-o],V3([150,322+o,1194]),V3([40,352+o,1176]),V3([14+o,372,1112]),fp(34+o*.5,16-o*.5,uz(960)),fp(57,-6-o*.8,uz(925)),fp(62,-26-o*.7,uz(890)),fp(64,-34-o*.7,uz(850))],2.8,36,'gummi',False)
    for s in(-1,1):p+=zug([V3([s*222,250,1152]),V3([s*160,264,1144]),V3([s*96,296,1112]),V3([s*30,330,1080]),fp(s*12,8,uz(1010))],3.,24,'gummi',False)
    for x in(-190,190):p+=kabelbinder((x,253,1162),(1,0,.1),12.4,2.6,'plastik',(0,-1,0))
    return p,GI,GO,M,t
def pumpe_v():
    """Hauptbremszylinder rechts mit kleinem Kasten, daran der lange Bremsschlauch über die Maske zur linken Gabel"""
    o=V3([196,288,1168.]);p=P();R=aim((0,0,1),(.13,1,0));p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,0,10),(25,20,13),5),s_cyl(x,y,z,(-30,-6,-7),(34,-6,-7),10,1.5),5),(-46,-30,-22),(38,26,26),2.3,tris=1000).xf(t=o),'plastik');p.add(ext(rrect(52,42,6),22,28,1.6,k=2).xf(t=o),'plastik')
    for s in(-1,1):p+=bolt(4,7.5,2.2,typ='slot',washer=False).xf(t=o+[s*18,0,28])
    p.add(rev([(8.6,-1),(8.6,1.6),(7,2.2),(6.6,1),(0,1.2)],22).xf(aim((0,1,0)),o+[4,19.6,10]),'keramik');return p
def _gl(w,z,R):a=rad(w);return fp(-HX-R*math.cos(a),R*math.sin(a),uz(z))                # Punkt am linken Gabelrohr: Winkel von außen nach vorn, Höhe, Abstand
def schlauch_v():
    b=V3([158,282,1161.]);c=[b,b+[-20,10,6],V3([96,312,1180]),V3([4,344,1188]),V3([-70,360,1158]),V3([-98,378,1095]),_gl(82,1000,37),_gl(82,880,34.5),_gl(80,760,35),_gl(80.5,690,40),_gl(81.5,632,48.),_gl(81.5,570,47.5)]   # Foto 1: flach über die Maske, gelblich ummanteltes Stahlflex, dann schwarz
    q=spline(c,96);d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))];i=int(np.searchsorted(d,330.));p=P((tube(q[:i+1],3.7,9),'gelbzink',None),(tube(q[i:],np.interp(d[i:]-d[i],[0,60,120],[3.7,4.4,5.2]),9),'gummi',None),(tube(q[:10],4.9,10),'gummi',None),(tube(q[i-6:i+6],4.8,10),'gummi',None));p.add(rev([(9,-4),(9,4)],16).xf(aim((1,0,0)),b+[4,0,0]),'edelstahl')
    e=spline([_gl(100,1050,30),_gl(98,1000,36),_gl(99,880,34.5),_gl(97,760,35),_gl(96.5,690,40),_gl(95.5,632,48.),_gl(95.5,570,47.5)],26);p.add(tube(e,5.2,9),'gummi')
    for z in(905.,735.):n=unit(_gl(89,z,40)-_gl(89,z,0));M=np.stack([np.cross(n,UF),n,UF],1);p.add(ext(rrect(23.4,12.6,6,16),-4,4,.6,k=1).xf(M,_gl(89,z,np.interp(z,[735,905],[36.4,34.6]))),'gummi')
    return p
def schlauchende_v():
    """unten beweglich: weiße Klemmplatte mit zwei Schrauben vorn auf dem linken Schützer (Foto 1), darunter biegen beide Leitungen nach innen hinter den Schützer"""
    p=P()
    for k,m in((0,'gummi'),(14,'gummi')):c=[_gl(81.5+k,600,47.5),_gl(81.5+k,545,47.5),_gl(90+k,520,47.5),_gl(108+k,492,48),_gl(134+k*.7,466,47),_gl(166+k*.3,428,38),fp(-70+k*.3,-26-k*.3,uz(380)),fp(-84,-52-k*.4,uz(335)),fp(-92+k*.3,-66-k*.2,60)];p.add(tube(spline(c,34),5.1,8),m)
    u=uz(560.);a=rad(80);n=V3([-math.cos(a),math.sin(a),0]);M=FR@np.stack([np.cross([0,0,1.],n),[0,0,1.],n],1);q=fp(-HX,0,u)+FR@(n*39.5)
    p.add(ext(rrect(48,25,4),0,3.4,1.,k=1).xf(M,q),'lack')
    x=np.linspace(-1,1,13);h=np.clip(1.32-np.abs(x)*1.5,0,1);h=h*h*(3-2*h)*9.4+5.4;B_=[np.stack([x*24,np.full(13,y),h+dz],1) for y,dz in((-12.5,-2.5),(-12.2,-.4),(-11,0),(11,0),(12.2,-.4),(12.5,-2.5))];g=grid(np.stack(B_));w_=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);g=g if w_[:,2].sum()>0 else g.flip();p.add(g.xf(M,q),'lack')   # Brücke über beide Leitungen
    for y in(-11.6,11.6):o=ccw(np.concatenate([np.stack([x*24,h-1],1),[(24,1.),(-24,1.)]]));p.add(ext(o,y-.6,y+.6,0).xf(M@np.stack([V3([1.,0,0]),V3([0,0,1.]),V3([0,-1.,0])],1),q),'lack')
    for d in(-18.5,18.5):p+=bolt(6,11,3.4,typ='inbus').xf(M,q+M@V3([d,0,5.6]))
    p.add(rev([(9,-4),(9,4)],16).xf(aim((-1,0,0)),fp(-94,-66,56)),'edelstahl');return p
SPIEGEL=V3(MA.SPIEGEL,float)
def spiegel():
    """Lenkerendenspiegel an beiden Enden: Klemmstück im Lenkerende, Arm nach unten, achteckig gerundeter Kopf (Foto 2)"""
    p=P();e=(GI+GO*124)*[-1,1,1];o=GO*[-1,1,1];p.add(lathe([(0,-4),(15.4,-4),(16.4,-2),(16.4,9),(14,12),(0,12)],24,.8).xf(aim(o),e),'schwarz');c=SPIEGEL+[8,-6,-4]
    a=[e+o*5+[0,-2,-8],e+o*4+[-1,-14,-30],c+[4,16,32],c+[2,13,12]];p.add(flachstab(spline([V3(q,float) for q in a],16),np.interp(np.linspace(0,1,16),[0,.15,1],[9,7.5,6.5]),np.full(16,4.2),14,3),'schwarz')
    M=aim(unit(V3([-.10,-1,.10])),(0,0,1));k=fillet([(-20,46),(26,44),(47,24),(47,-14),(28,-38),(0,-56),(-32,-40),(-48,-16),(-46,24)],[14,14,12,12,10,7,10,12,14],20,True)
    p.add(ext(k,-9,3,4.5,k=3).xf(M,c),'plastik');p.add(ext(V3(k)*.70,-17,-7.5,3.6,k=2).xf(M,c),'plastik');g=cap(ccw(V3(k)*.93),3.2);p.add(g.xf(M,c),'spiegel');return p.both()
_tn=unit((0,-.55,.84));TA=dict(o=V3([0,352,1150.]),R=np.stack([V3([1.,0,0]),np.cross(_tn,[1.,0,0]),_tn],1))
def tacho():
    """kleines Display hinter der Maske, Halter auf der oberen Brücke"""
    c=TA['o'];R=TA['R'];p=P();p.add(ext(rrect(98,60,12),-20,0,3.5,k=2).xf(R,c),'plastik');p.add(ext(rrect(90,52,9),0,2.2,1.1,[rrect(76,38,4)],k=2).xf(R,c),'schwarz');o=rrect(76,38,4);g=cap(ccw(o),.7);g.UV=g.V[g.T][:,:,:2]/[76,-38]+.5;p.add(g.xf(R,c),'tacho')                 # ohne eigene Glasscheibe: spart eine Fläche
    for x in(-41,41):p.add(rev([(4.2,2),(4.2,3.6),(3.4,4.4),(0,4.4)],14).xf(R,c+R@V3([x,-21,0])),'gummi')
    p.add(ext(rrect(36,70,5),-2,2,.8,k=1).xf(aim((0,1,.42),(1,0,0)),c+[0,2,-40]),'schwarz');return p
