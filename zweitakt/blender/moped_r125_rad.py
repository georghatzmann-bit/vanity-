#!/usr/bin/env python3
"""Yamaha R125 (2025): Räder mit sechs schmalen Y-Speichen, Reifen 100/80-17 und 140/70-17, gelochte Scheiben, Sättel, Kettenrad 52, Kette 428, Ritzel 14, Upside-down-Gabel, Schwinge, Kettenschutz.
Räder lokal wie moped_lib: Achse = z, rechts = +z, x = vorwärts, y = hoch. Alles andere in Fahrzeugkoordinaten (Baulage). Maße: moped_r125_mass (nur lesen)."""
from moped_lib import *
from moped_lib import _crown
from shapely.geometry import Polygon,LineString,Point,box
from shapely.ops import unary_union
import moped_kit as _K
import moped_r125_mass as MA
import moped_teile_lib as T
from moped_teile_lib import YZ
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
AF=V3(MA.AF,float);AR=V3(MA.AR,float);PIV=V3([0,-127,364.]);ST=V3(MA.LK_OBEN,float)                 # Achsen, Schwingenlager, Knoten steer (auf der Lenkachse)
RAKE=MA.LENKWINKEL;FU=V3([0,-math.sin(rad(RAKE)),math.cos(rad(RAKE))]);FF=V3([0,math.cos(rad(RAKE)),math.sin(rad(RAKE))]);FR=np.stack([V3([1.,0,0]),FF,FU],1)
HX=float(MA.GABEL_X);GF=-(AF[1]-MA.gabel_y(AF[2]))*math.cos(rad(RAKE));OFF=(AF[1]-MA.achse_y(AF[2]))*math.cos(rad(RAKE))      # halber Rohrabstand, Rohr hinter der Achse, Achse vor der Lenkachse
XV,XH=-62.,78.                                                                     # Ebenen der Bremsscheiben: vorn links, hinten rechts
def fp(x,f,u):return AF+FF*f+FU*u+V3([x,0,0])
def fk(p):return p.xf(FR,AF)
def uz(z,f=None):return (z-AF[2]-(GF if f is None else f)*FF[2])/FU[2]              # Höhe z auf der Rohrachse -> u
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
def voll(g):return g if _vol(g)>0 else g.flip()
RAD={'v':dict(R=295.,rc=57.,T=53.,fl=38.5,N=24,flanke=[(262,52.4),(251,54),(241.5,51.6),(235,47.2),(230.8,42.2),(224,39.2),(216.,38.7)],txt='100/80-17  M/C 52 S  TL',w0=MA.SPEICHEN_V['mitte'],ventil=325.),
     'h':dict(R=311.,rc=83.,T=81.,fl=50.5,N=24,flanke=[(262,73.),(250,74),(241.,69.8),(235,63.),(230.8,55.4),(224,51.4),(216.,50.6)],txt='140/70-17  M/C 66 S  TL',w0=MA.SPEICHEN_H['mitte'],ventil=191.)}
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
    q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);r=np.linalg.norm(c[:,:2],axis=1);m=np.stack([c[:,0]/r*247,c[:,1]/r*247,c[:,2]*0],1);return np.sum(f*(c-m))>0
def _rille(q,W,n=9):
    """Rille um eine Mittellinie; W = halbe Breiten gleichmäßig verteilt"""
    c=spline(q,n);d=np.gradient(c,axis=0);w=np.stack([-d[:,1],d[:,0]],1);w/=np.linalg.norm(w,axis=1,keepdims=True);b=np.interp(np.linspace(0,1,n),np.linspace(0,1,len(W)),W)[:,None];return Polygon(np.concatenate([c+w*b,(c-w*b)[::-1]])).buffer(0)
@cached
def reifen(sei,kind='strasse',ver=4):
    """Straßenreifen: je Seite lange J-Rillen (neben der Mitte gerade, dann zur Schulter), dazwischen kurze Kerben; Mitte schmale Gussnaht. 'slick' ohne Rillen"""
    k=RAD[sei];R,rc,T,N=k['R'],k['rc'],k['T'],k['N'];n=N*(3 if kind!='slick' else 2);p=P();P_=2*math.pi*R/N;r0,w0=_crown(R,rc,T);W=spline([(r0+2.2,w0-1.7),(r0,w0)]+k['flanke'],90);o=np.argsort(W[:,0]);w=lambda r:np.interp(r,W[o,0],W[o,1])
    ringe=[(239.5,.7,.6)];rs=set(np.round([217.5,226,234,246,265,r0-1.2] if kind!='slick' else [217.5,230,250,r0-1.2],2))
    for c,b,h in ringe:rs|={round(c-b,2),round(c+b,2),c}
    sei_=[(r,w(r)+max([h for c,b,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<=r0-1]
    for sg in(1,-1):
        g=rev([(r0,w0)]+sei_,-n);q=g.V*[1,1,sg];g=Geo(q,g.T if sg<0 else g.T[:,::-1],g.UV);p.add(g if _nach_aussen(g) else g.flip(),'reifen')
    ys=np.linspace(-T,T,(9 if sei=='v' else 9) if kind!='slick' else 9);xs=np.linspace(0,P_,4 if kind!='slick' else 3);d=3.6;F=box(0,-T,P_,T);L=[]
    if kind!='slick':
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-2,-1,0,1,2):
                x=v+j*P_;ri=-1 if sei=='v' else 1;s=lambda *q:[(x+ri*a*P_,sg*b*T) for a,b in q]      # vorn und hinten laufen die Rillen entgegengesetzt (Fotos)
                if kind=='sport':L.append(_rille(s((-.06,.08),(.24,.12),(.62,.30),(.96,.66)),[.5,2.4,3.1,2.8,.7],8));L.append(_rille(s((.44,.50),(.66,.66)),[.5,2.2,.5],4))      # Sportreifen: grosse Boegen, Schulter glatt
                elif kind=='weich':L.append(_rille(s((.05,.10),(.32,.18),(.58,.40)),[.5,3.2,3.4,.6],5))                                                                        # Rennreifen mit Zulassung: ein kurzer Blitz je Seite, sonst glatt
                else:L.append(_rille(s((.0,.07),(.10,.30),(.36,.50),(.80,.64),(1.16,.95)),[.6,2.0,2.5,2.3,1.5],6));L.append(_rille(s((.52,.74),(.80,.97)),[.6,1.9,1.4],2))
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
    def ring(txt,size,a0,rr,sg,h=.8):
        g=text_geo(txt,FX,size,h,.8,0,True,seg=2);x,y,z=g.V.T;a=a0-x/rr;r=rr+y;return Geo(np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*(w(r)+z-.1)],1),g.T,g.UV)
    for sg in(1,-1):
        if kind!='slick':                                                                # glatte dunkle Felder unter der Schrift
            for a0,da,h in((math.pi*.68,.50,12.5),(-math.pi*.2,.30,10.)):
                m=249.5 if sei=='v' else 250.5;aa=np.linspace(a0-da,a0+da,15)*(1 if sg>0 else -1);G=np.stack([np.stack([r*np.cos(aa),r*np.sin(aa),np.full(15,sg*(w(r)+z_))],1) for r,z_ in((m-h-.6,-.2),(m-h,.22),(m,.3),(m+h,.22),(m+h+.6,-.2))]);g=grid(G);p.add(g if _nach_aussen(g) else g.flip(),'schwarz')
        for t,s,a0 in((('STREET SPORT',17.,math.pi*.68),(k['txt'][:9],14.,-math.pi*.2)) if kind!='slick' else (('RACE SLICK',11.,math.pi/2),)):p.add(ring(t,s,a0,249.5 if sei=='v' else 250.5,sg),'reifen',1.0 if kind=='slick' else .30)
    return p
# ================================================================ Gussräder: sechs Speichen, jede ein schmales Y
@cached
def speiche(sei,ver=6):
    """eine Speiche entlang +x: kurzer Stamm, ab r = knoten zwei gerade, schmale, tiefe Arme (Maße an vier Radbildern); saubere Kanten, Höhe nimmt nach außen ab"""
    q=dict(v=MA.SPEICHEN_V,h=MA.SPEICHEN_H)[sei];k=q['knoten'];st=q['steig'];bi,ba=q['breite_innen']/2,q['breite_aussen']/2;y1=st*(199-k);x1=math.sqrt(199**2-y1**2);hz=(23.,19.,15.) if sei=='v' else (30.,24.,18.);z0=0. if sei=='v' else 2.
    streif=lambda a,b,ts,ws:Polygon(np.concatenate([[a+(b-a)*t+n*w for t,w in zip(ts,ws)],[a+(b-a)*t-n*w for t,w in zip(ts[::-1],ws[::-1])]])) if (n:=np.array([-(b-a)[1],(b-a)[0]])/np.linalg.norm(b-a)) is not None else None
    V=lambda x,y:np.array([x,y],float);o=[streif(V(24,0),V(k,0),[0,(50-24)/(k-24),1],[13.5,bi+2.6,bi+.8])]
    for s in(1,-1):o.append(streif(V(k-3,0),V(x1+2,s*y1*(x1+2-k)/(x1-k)),[0,.4,.86,.95,1.],[bi*.86,(bi+ba)/2,ba,ba+1.2,ba+4.4]))
    o=unary_union(o).buffer(5,quad_segs=5).buffer(-5,quad_segs=5).intersection(Polygon(circle(198.6,120))).simplify(.12).segmentize(48.);g=ext(ccw(V3(o.exterior.coords)[:-1]),-1.,1.,0) if 0 else ext(ccw(V3(o.exterior.coords)[:-1]),-hz[0],hz[0],3.2,k=2)
    v=np.array(g.V,float);r=np.hypot(v[:,0],v[:,1]);h=np.interp(r,[34,100,196],hz);v[:,2]=np.sign(v[:,2])*(np.abs(v[:,2])-hz[0]+h)+z0;return Geo(v,g.T)
def felge(sei):
    """Felgenbett mit breitem Horn, sechs Y-Speichen, Ventil"""
    k=RAD[sei];f=k['fl'];hf=[(217,f-3),(227.5,f+.2),(229.8,f+3.0),(229.2,f+5.0),(226.8,f+6.),(222.4,f+5.4),(219.6,f+3.2),(212.,f+.6),(205.,f-1.6),(201.,f-4.4),(198.4,f-9),(197.2,f-15),(196.4,f-22)]
    p=P((rev([(217,-f+3)]+hf+[(r,-z) for r,z in hf[::-1][:-1]],-64,closed_prof=True),'felge',None));g=speiche(sei)
    for i in range(6):p.add(g.xf(rotm((0,0,1),i*60+k['w0'])),'felge')
    p+=valve(k['ventil'],196.);return p
def nabe_v():
    """schmale Nabe; links sechs Dome auf den Speichen für den schwarzen Scheibenträger, ABS-Ring"""
    p=P((rev(fillet([(0,-58),(14,-58),(15,-57),(15,-50),(27,-50),(29,-48),(30,-40),(31,-24),(31,24),(29,42),(27,45),(22,46),(22,60),(0,60)],.9,60),44),'felge',None))
    for i in range(6):a=rad(RAD['v']['w0']+i*60);c,s=math.cos(a),math.sin(a);p.add(tube([(86*c,86*s,-12),(89*c,89*s,XV+4.4)],[10.5,8.2],14),'felge');p.add(ext(rrect(52,5.5,1.6,40),-44,-12,1.2,k=1).xf(rotm((0,0,1),RAD['v']['w0']+i*60),(58*c,58*s,0)),'felge')
    p.add(rev([(15,-68),(21,-68),(21,-57),(15,-57)],24),'edelstahl');p.add(rev([(15,57),(21,57),(21,68),(15,68)],24),'edelstahl');return p
def nabe_h():
    """Nabe hinten: links Trommel mit Ruckdämpfer, rechts Scheibenträger, Distanzhülsen"""
    p=P((rev(fillet([(0,-92),(16,-92),(38,-92),(38.6,-90.4),(65,-90.2),(66.5,-88.6),(66.5,-83),(62,-78),(60.5,-70),(63,-66),(76,-64.4),(78.5,-62),(78.5,-50),(75,-46),(44,-38),(37,-26),(37,26),(41,44),(66,64),(67.5,66),(67.5,XH-2.1),(44,XH-2.1),(42,XH-6),(17,XH-6),(17,92),(0,92)],.9,60),52),'felge',None))
    p.add(rev([(16,-106),(22,-106),(22,-88),(16,-88)],28),'edelstahl');p.add(rev([(16,72),(22,72),(22,96),(16,96)],28),'edelstahl');return p
# ================================================================ Bremsscheiben: rund, gelocht
def _fenster(r0,r1,a,b0,b1,rr=3.):
    q=[(r0,-b0/2),(r0,b0/2),(r1,b1/2),((r1*1.0),0.),(r1,-b1/2)];return fillet([(r*math.cos(rad(a))-y*math.sin(rad(a)),r*math.sin(rad(a))+y*math.cos(rad(a))) for r,y in q],rr,34,True)
def _pk(r,a):return(r*math.cos(rad(a)),r*math.sin(rad(a)))
@cached
def scheibe_v(ver=6):
    """Scheibe 292, rund, zwölf schräge Dreiergruppen von Löchern, innen sechs Laschen zum schwarzen Trägerring, sechs Schrauben, schwarzer ABS-Ring; z = Mitte, +z = außen. Außenseite links: mit onx(...,-1) einbauen"""
    b0=180-RAD['v']['w0'];ri=Polygon(circle(146,108)).difference(Polygon(circle(113.5,72)));la=[Polygon([_pk(118,b0+30+i*60-7.5),_pk(118,b0+30+i*60+7.5),_pk(97,b0+30+i*60+5.2),_pk(97,b0+30+i*60-5.2)]) for i in range(6)];f=lambda l:ccw(V3(l.coords)[:-1])
    q=unary_union([ri]+la).buffer(4,quad_segs=4).buffer(-4,quad_segs=4).buffer(-1.5,quad_segs=2).buffer(1.5,quad_segs=2).difference(unary_union([Point(_pk(100,b0+30+i*60)).buffer(6.2,quad_segs=4) for i in range(6)])).simplify(.08);H=[]
    for i in range(12):
        for j,r in enumerate((138.,129.,119.6)):H.append(circle(4.5,9,_pk(r,i*30+j*7.5+23.3)))
    p=P((ext(f(q.exterior),-2.2,2.2,0,[f(h) for h in q.interiors]+H),'stahl',dict(b=.05,oel=0.)))
    t=Polygon(circle(95,60)).difference(Polygon(circle(86,60)));t=unary_union([t]+[Point(_pk(89.5,b0+i*60)).buffer(9.5,quad_segs=5) for i in range(6)]+[Point(_pk(100,b0+30+i*60)).buffer(9.2,quad_segs=5) for i in range(6)]).buffer(3,quad_segs=3).buffer(-3,quad_segs=3).difference(unary_union([Point(_pk(100,b0+30+i*60)).buffer(6.2,quad_segs=3) for i in range(6)])).simplify(.2)
    p.add(ext(f(t.exterior),-3.4,1.2,0,[f(h) for h in t.interiors]),'kasten')
    for i in range(6):
        p.add(lathe([(5.7,-4.2),(8.2,-4.2),(8.2,3.2),(5.7,3.2)],18,.5).xf(t=(*_pk(100,b0+30+i*60),0)),'edelstahl');p+=bolt(8,13.,4.2,typ='inbus',washer=False).xf(t=(*_pk(89.5,b0+i*60),1.2))
    Z=[circle(36,36)]
    for i in range(48):a=i*7.5;c,s=math.cos(rad(a)),math.sin(rad(a));Z.append(V3([(x*c-y*s,x*s+y*c) for x,y in((39.5,-1.4),(48.5,-1.6),(48.5,1.6),(39.5,1.4))]))
    p.add(ext(circle(51.5,64),-1.6,.8,0,Z),'bruenier');p.add(rev([(27,-12),(36.5,-12),(36.5,-1),(27,-1)],36),'kasten')
    for i in range(3):p+=bolt(5,8.5,2.6,typ='inbus',washer=False).xf(t=(*_pk(32.5,b0+20+i*120),-.9))
    return p
@cached
def scheibe_h(ver=5):
    """Scheibe 220 aus einem Stück: rund, Dreiergruppen, fünf Schrauben, schwarzer ABS-Ring innen"""
    H=[circle(48,48)]
    for i in range(12):
        for j,r in enumerate((102.5,95.5,88.5)):H.append(circle(4.1,9,_pk(r,i*30+j*8.4+3)))
    p=P((ext(circle(110,90),-2.2,2.2,0,H),'stahl',dict(b=.05,oel=0.)))
    for i in range(5):p+=bolt(8,14,4.4,typ='inbus').xf(t=(*_pk(59,65+i*72),2.2))
    Z=[circle(31,32)]
    for i in range(40):a=i*9;c,s=math.cos(rad(a)),math.sin(rad(a));Z.append(V3([(x*c-y*s,x*s+y*c) for x,y in((34.5,-1.2),(42.5,-1.5),(42.5,1.5),(34.5,1.2))]))
    p.add(ext(circle(45.5,56),-2,.8,0,Z),'bruenier');return p
def _pol(q,A):c=V3(q,float)-A;return math.hypot(c[1],c[2]),math.degrees(math.atan2(c[2],c[1]))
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
# ================================================================ Kette 428: 52/14
KT=MA.TEILUNG;KR=dict(z=52,r=KT/2/math.sin(math.pi/52),x=float(MA.KETTE_X));RI=dict(z=14,r=KT/2/math.sin(math.pi/14),o=V3([0,-62,380.]))
@cached
def kettenrad(ver=8):
    """52 Zähne, blanker Stahl, sechs runde Nierenlöcher im Kranz, aufgesetzter Flanschring mit ovalen Löchern und sechs Hutmuttern; lokal z = 0 Mitte, Außenseite -z"""
    n=52;o=[];r=KR['r']
    for i in range(n):
        a=2*math.pi*(i+.5)/n
        for da,q in((-.039,r-3.8),(-.008,r+4.2),(.008,r+4.2),(.039,r-3.8)):o.append((q*math.cos(a+da),q*math.sin(a+da)))
    klein=[_fenster(51,60,30+i*60,22,24,4.2) for i in range(6)];p=P((ext(V3(o),-2.6,2.6,0,[circle(39,40)]+[_fenster(69.5,91,30+i*60,38,42,10) for i in range(6)]+klein),'kette',None))
    p.add(ext(circle(66.5,52),2.5,4.9,.5,[circle(40.5,40)]+klein,k=1,bot=False).xf(np.diag([1.,-1.,-1.])),'grauguss')
    for i in range(6):p.add(rev([(0,0),(8,0),(8.2,1.),(6.6,1.4),(6.2,3.8),(4.6,5.4),(0,6.2)],14).xf(aim((0,0,-1)),(*_pk(55.5,i*60),-4.8)),'schraube')
    return p
def kettenbahn():
    """geschlossene Linie um Kettenrad und Ritzel (y,z), gleichmäßig in Glieder geteilt; unten Durchhang"""
    A=AR[1:];B=RI['o'][1:];ra,rb=KR['r'],RI['r'];d=B-A;L=np.linalg.norm(d);w=math.atan2(d[1],d[0]);be=math.acos((ra-rb)/L);pa=lambda c,r,t:c+r*V3([math.cos(t),math.sin(t)])
    o1,o2=pa(A,ra,w+be),pa(B,rb,w+be);u1,u2=pa(A,ra,w-be),pa(B,rb,w-be);t=np.linspace(0,1,40)[:,None];q=[o1+(o2-o1)*t+V3([0,-2.])*np.sin(t*np.pi)]
    a=np.linspace(w+be,w-be,14)[1:-1];q.append(np.stack([B[0]+rb*np.cos(a),B[1]+rb*np.sin(a)],1));q.append(u2+(u1-u2)*t+V3([0,-14.])*np.sin(t*np.pi))
    a=np.linspace(w-be,w+be-2*np.pi,60)[1:-1];q.append(np.stack([A[0]+ra*np.cos(a),A[1]+ra*np.sin(a)],1));c=np.concatenate(q);l=np.linalg.norm(np.diff(np.concatenate([c,c[:1]]),axis=0),axis=1).sum();n=2*int(round(l/(2*KT)));return resample(c,n,True)
def _lasche(h):
    t=np.radians([80,145,215,280]);e=KT/2;q=np.stack([-e+h*np.cos(t),h*np.sin(t)],1);m=V3([[0,-h*.66]]);return ccw(np.concatenate([q,m,-q,-m]))
@cached
def kette(ver=11):
    """428er Kette als echte Glieder: außen/innen abwechselnd, Rollen, Bolzen (in Fahrzeugkoordinaten)"""
    c=kettenbahn();n=len(c);g=[];B=[];A_=[];aus=ext(_lasche(5.9),0,1.5,0);inn=ext(_lasche(5.6),0,1.4,0);w6=V3([[-KT/2-5.6,0],[-KT/2,-5.6],[KT/2,-5.6],[KT/2+5.6,0],[KT/2,5.6],[-KT/2,5.6]]);ein=ext(ccw(w6),0,1.4,0)
    for i in range(n):
        a=c[i];b=c[(i+1)%n];m=(a+b)/2;d=unit(b-a);M=np.stack([[0,d[0],d[1]],[0,-d[1],d[0]],[1.,0,0]],1);k=aus if i%2 else inn;x=(7.2 if i%2 else 5.4)
        g.append(ein.xf(M,(KR['x']+x,m[0],m[1])));A_.append(k.xf(M,(KR['x']-x-1.5,m[0],m[1])));g.append(rev([(4.2,-5.3),(4.2,5.3)],4).xf(M,(KR['x'],a[0],a[1])))
        B.append(rev([(0,-9.5),(2.1,-8.6)],-6).xf(M,(KR['x'],a[0],a[1])))
    return P((join(g),'kette',.1),(join(A_+B),'stahl',None))
def ritzel():
    n=14;o=[];r=RI['r']
    for i in range(n):
        a=2*math.pi*(i+.5)/n
        for da,q in((-.15,r-4),(-.055,r+2.6),(.055,r+2.6),(.15,r-4)):o.append((q*math.cos(a+da),q*math.sin(a+da)))
    p=P((ext(V3(o),-3.2,3.2,.6,[circle(9,16)],k=1),'bruenier',None));p+=bolt(12,20,5,typ='mutter',ueber=1).xf(aim((0,0,-1)),(0,0,-3.2));p.add(rev([(10,-7),(10,56)],16),'stahl');return onx(p,RI['o']+[KR['x'],0,0])
# ================================================================ Upside-down-Gabel: goldene Außenrohre, Chromrohr, schwarzer Fuß
def gabel_oben():
    """goldenes Außenrohr Ø 50 bis unter die Kappe (Brücke und Kappe baut vorn), unten Bund mit Absatz, Staubkappe"""
    p=P();u0,u1=uz(MA.GOLD_BIS_Z),uz(893.);q=P()
    q.add(rev([(21.2,u0+3),(27.2,u0+3),(28.,u0+4),(28.,u0+22),(27.3,u0+23.2),(26.6,u0+26),(26.6,u0+38),(25.4,u0+52),(25,u0+60),(25,u1-1),(24,u1),(21,u1),(20,u1-2),(0,u1-2)],40).xf(t=(HX,GF,0)),'lack2')
    q.add(rev([(16.4,u0-5),(24.,u0-5),(26.2,u0-3),(26.4,u0+3.1),(16.4,u0+3.2)],34).xf(t=(HX,GF,0)),'gummi');return fk(q.both())
def untere_bruecke():
    """schwarze untere Gabelbrücke: Klemmaugen, Steg, je zwei Klemmschrauben, Anschlag"""
    U=uz(MA.BR_UNTEN_Z,-OFF)
    def f(x,y,z):
        ax=np.abs(x);d=np.sqrt((ax-HX)**2+(y-GF)**2)-32.5;d=smin(d,np.sqrt(x*x+(y+OFF)**2)-30,14);d=smin(d,s_poly(ax,y,V3([(0,-OFF-19),(HX-18,GF-22),(HX,GF-22),(HX,GF+20),(HX-28,GF+17),(40,-6),(0,-8)])),10);q=smax(d,np.abs(z)-15,2.2)
        t=smax(smax(s_poly(ax,y,V3([(34,-OFF+10),(HX-38,GF-12),(HX-38,GF+4),(42,-14)])),9-z,1.5),-200+0*z,1.);q=smax(q,-t,1.5);return smax(q,25.1-np.sqrt((ax-HX)**2+(y-GF)**2),.4)
    p=P((sdf_geo(f,(-131,-76,-18),(131,34,18),3.2,tris=1700).xf(FR,fp(0,0,U)),'kasten',None))
    for s in(1,-1):
        p.add(ext(rrect(26,24,5),-9,9,2,k=1).xf(FR,fp(s*(HX-18),GF+27,U)),'kasten')
        for z in(-7.,7.):p+=bolt(8,13,6,typ='inbus',washer=False).xf(FR@aim((0,1,0)),fp(s*(HX-22),GF+38.8,U+z*0+z*.0)) if z>0 else P()
    p.add(rev([(15,-28),(27,-28),(28,-26),(28,-15),(15,-15)],28).xf(FR,fp(0,-OFF,U)),'kasten');return p
def lenkrohr():return P((tube([fp(0,-OFF,uz(690.,-OFF)),fp(0,-OFF,uz(884.,-OFF))],15,20),'stahl',None))
def gabel_unten():
    """Chromrohr, schwarzer Fuß mit Achsblock, Laschen für das Schutzblech, oranger Rückstrahler, links Sattelhalter mit Rippen, Achse"""
    p=P();uc=95.;u1=uz(520.)
    q=P();q.add(rev([(16.3,uc-20),(16.3,u1)],32).xf(t=(HX,GF-1.5,0)),'chrom')
    q.add(rev(fillet([(0,6),(18.,6),(18.,24),(18.6,34),(18.6,uc-9),(19.6,uc-7),(19.6,uc),(18.4,uc+1.6),(16.5,uc+2)],[0,2,3,3,1,.8,1.,.8,0],40),32).xf(t=(HX,GF,0)),'kasten')
    q.add(sdf_geo(lambda x,y,z:smin(smax(s_box(x,y,z,(HX,-2,-1),(17.5,24.5,20.5),4.5),(np.abs(y+2)+np.abs(z+1))*.72-26.5,3),s_poly(z,y,V3([(8,4),(8,22),(20,24),(78,25),(88,27),(93,22),(93,4)]))*0+np.maximum(s_poly(z,y,V3([(8,4),(8,22),(20,24),(78,25),(88,27),(93,22),(93,4)])),np.abs(x-HX+4)-7),4),(72,-32,-26),(118,32,98),2.4,tris=900),'kasten')
    q=fk(q)
    for s in(1,-1):
        p+=q if s>0 else q.mir()
        # Laschen des Schutzblechs: Platte vom Fuß nach vorn oben, Dome bis x 114; hinten Lasche mit Schraube
        o=fillet([(618,352),(648,352),(692,410),(690,428),(668,478),(648,478),(640,440),(612,392)],[6,14,9,9,9,9,14,8],24,True);p.add(T.platte(o,5,s*104,1.2),'kasten')
        for a in('kotfl_schraube_o','kotfl_schraube_u'):c=MA.PUNKTE[a];p.add(rev(fillet([(0,104),(9,104),(9,113.4),(8,114),(0,114)],.7,45),18).xf(aim((s,0,0)),(0,c[1],c[2])),'kasten')
        if s>0:o=fillet([(612,360),(588,364),(574,392),(557,416),(543,422),(529,410),(532,397),(552,379),(568,350),(584,340),(612,341)],[3,12,18,10,10,10,8,16,14,12,3],24,True);p.add(T.platte(o,9,99,1.8),'kasten')
        p.add(rev(fillet([(0,96),(11,96),(11,105.6),(10,106.6),(0,106.6)],.6,45),20).xf(aim((s,0,0)),(0,545,411)),'kasten');p+=bolt(8,14,5,typ='inbus').xf(aim((s,0,0)),(s*107,545,411))
        # Rückstrahler Ø 46 mit schwarzem Rand
        c=MA.PUNKTE['reflektor_v'];M=aim((s,0,0));p.add(rev([(0,128),(9,128),(9,138),(28.4,139),(29,140),(29,146.8),(28.2,147.6),(27,147.6),(27,146)],-28).xf(M,(0,c[1],c[2])),'plastik')
        q_=fillet([(588,421),(608,421),(629,374),(623,360),(610,360)],[8,8,8,8,8],24,True);p.add(T.platte(q_,3,s*127.5,.8),'kasten');p.add(tube([(s*108,619,369),(s*127,619,369)],6.5,12),'kasten');p+=bolt(6,10,3.4,typ='inbus',washer=False).re(schraube='bruenier').xf(M,(s*129,619,369))
        a=np.linspace(0,2*np.pi,7)[:-1]
        for i in range(6):w=np.linspace(a[i],a[i]+np.pi/3,7);R=np.stack([np.r_[0,27*np.cos(w)],np.r_[0,27*np.sin(w)],np.r_[149.4,np.full(7,147.)]],1);p.add(Geo(R,[(0,j,j+1) for j in range(1,7)]).xf(M,(0,c[1],c[2])),'zeiger')
    p.add(tube([AF+[-110,0,0],AF+[110,0,0]],8.2,16),'stahl');M=aim((1,0,0),FU)
    p.add(rev(fillet([(0,111),(14.2,111),(14.2,114),(12.6,115),(9,115),(8,113.6),(8,112.4),(0,112.4)],.5,45),28).xf(AX,(0,AF[1],AF[2])),'bruenier');p.add(rev([(0,0),(7,0),(7,.4),(0,.4)],6).xf(AX,(112.3,AF[1],AF[2])),'gummi')
    p.add(rev(fillet([(0,111),(15,111),(15,113.3),(14,114),(12.4,114),(12,113.2),(0,113.2)],.4,45),28).xf(aim((-1,0,0)),(0,AF[1],AF[2])),'kasten');p+=bolt(6,10,3,typ='inbus',washer=False).re(schraube='bruenier').xf(aim((-1,0,0)),(-113.2,AF[1],AF[2]))
    for x in(87.,102.):p+=bolt(8,12.5,5,typ='inbus',washer=False).xf(aim(FF),AF+[x,0,0]+FF*22.3-FU*4)
    p+=_halter_v();return p
def _halter_v():
    """Sattelhalter links: schwarzer Guss mit Taschen vom Fuß nach hinten, ABS-Fühler unten, Leitungshalter"""
    p=P();o=fillet([(652,318),(640,330),(622,346),(611,338),(598,346),(574,354),(583,372),(562,404),(550,418),(536,418),(530,400),(541,381),(545,362),(549,350),(546,320),(541,292),(543,276),(578,267.6),(596,279),(626,292),(646,296)],[6,8,6,5,8,6,10,14,9,9,9,10,10,10,10,10,8,14,10,12,8],24,True)
    L=[fillet([(613,333.3),(579.2,339.8),(581.8,316.1),(611.1,309.8),(616.9,313.7)],3,30,True),fillet([(607.3,304.7),(580.6,309.7),(565.3,285.4),(571.7,282.9)],3,30,True),fillet([(574,370),(553,395),(547,368)],3,30,True)]
    p.add(T.platte(o,6,-81,1.4),'kasten');A=Polygon(o);G=A.difference(unary_union([Polygon(l).buffer(3.2) for l in L])).union(unary_union([Polygon(l).buffer(3.2).difference(Polygon(l)) for l in L])).intersection(A.buffer(-.2)).simplify(.2);G=max(G.geoms,key=lambda k:k.area) if hasattr(G,'geoms') else G
    p.add(T.platte(V3(G.exterior.coords)[:-1],6,-86.5,1.6,[V3(i.coords)[:-1] for i in G.interiors]),'kasten')
    c=spline([(-93,628,284),(-97,622,268),(-98,614,250),(-97,604,238)],12);p.add(tube(c,np.interp(np.linspace(0,1,12),[0,.12,.6,1],[8,12.5,12,8]),16,exakt=True),'gummi');p.add(rev([(0,-4),(7,-4),(7,3),(0,3)],14).xf(aim((-1,0,0)),(-92,640,262)),'kasten');p+=bolt(5,9,3,typ='inbus',washer=False).xf(aim((-1,0,0)),(-95,640,262));p.add(tube(spline([(-97,606,240),(-96,590,231),(-94,566,231),(-95,540,243),(-100,512,262),(-108,498,290),(-110,500,330),(-106,508,370),(-101,496,412)],30),3.6,8),'gummi')
    p.add(sweep(fillet([V3([-99,544,396]),V3([-100,500,398]),V3([-101,470,404]),V3([-101,452,418])],14,20),rrect(5,13,1.6,45),up=(1,0,0)),'kasten');p.add(rev([(4,-7),(9.5,-7),(9.5,7),(4,7)],16).xf(aim((0,-.35,1)),(-104,456,424)),'plastik')
    return p
def sattel_v():
    p=onx(sattel(131.,171.,-1,'kasten',1.06),AF+[XV,0,0])
    o=fillet([(560,354),(552,362),(532,370),(515,363),(508,339),(504,321),(496,311),(491,290),(498,266),(511,262),(545,275),(549,306)],[8,8,12,12,14,8,8,14,10,8,12,14],24,True);p.add(T.platte(o,9,-103,3.6),'kasten')
    for y,z in((524,352),(505,281)):p.add(rev(fillet([(0,0),(8.6,0),(8.6,2.6),(7,3.6),(4,3.6),(3.6,1.6),(0,1.6)],.5,40),18).xf(aim((-1,0,0)),(-107,y,z)),'kasten')
    for i in range(3):p.add(sweep([V3([-107.6,536-i*9,346-i*2]),V3([-107.6,529-i*9,292-i*2])],rrect(1.8,2.6,.6),up=(1,0,0)),'kasten')
    p.add(tube(spline([(-92,530,392),(-100,512,416),(-104,480,420),(-104,456,424),(-103,436,448),(-101,418,484)],26),4.4,9),'gummi');return p
def bremsschlauch_v():
    """bewegter Teil der Bremsleitung: von der Klammer am Halter hinter der Gabel hinauf zur unteren Brücke (untere Hälfte federt mit)"""
    m=lambda V:sstep_(0,1,np.clip((650-V[:,2])/150.,0,1));p=P()
    for d,r in((0,4.4),(10,3.)):p.add(tube(spline([(-101+d*.5,418+d,484),(-97+d*.4,421+d,530),(-86,430+d,584),(-72,440+d*.5,630),(-62,446,664)],26),r,9),'gummi_flex',m)
    return p
# ================================================================ Schwinge: schwarzer Kasten mit Fenster
YZL=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)
def _kappe(o,x0,x1,b,h=()):
    """Platte in der y-z-Ebene von |x| = x0 bis x1 (rechts), Fase b"""
    return ext(ccw(V3(o)),x0,x1,b,[ccw(V3(q))[::-1] if 0 else V3(q) for q in h],k=2).xf(YZ)
def schwinge():
    """zwei Arme mit Fenster, vorn schmal zwischen den Rahmenplatten, Achsaufnahme mit Schlitz und Spanner, Lagerrohr, Quersteg, Schleifer, Halter des hinteren Sattels"""
    p=P();u=MA.linie('schwinge_l_umriss')[:-1,1:];w=MA.linie('schwinge_l_fenster')[:,1:];o=fillet(list(u),[2,34,26,30,60,20,14,8,8,14,60,60,60,40,2],16,True);f=fillet(list(w),[8,30,14,10,12,30,10,20],20,True)
    sl=fillet([(-632,302),(-632,326),(-706,326),(-714,320),(-714,308),(-706,302)],[4,4,8,6,6,8],24,True)
    vo=fillet([(-108,346),(-104,364),(-110,384),(-150,398),(-226,436),(-250,428),(-262,352),(-236,346),(-150,340)],[14,16,14,20,8,6,6,20,20],20,True)
    for s in(1,-1):
        xi=97 if s>0 else 106.5                                                              # links laeuft innen die Kette (bis x -102.5)
        q=P();q.add(_kappe(o,xi,121,3.2,[f,sl]),'kasten')
        # erhabener Rand ringsum, dazwischen die Fläche leicht vertieft
        A=Polygon(o);F=Polygon(f);r=A.difference(A.buffer(-9)).union(F.buffer(9,quad_segs=4).intersection(A)).difference(F).difference(box(-740,280,-622,350));r=max(r.geoms,key=lambda g:g.area) if hasattr(r,'geoms') else r;r=r.buffer(-1.5).buffer(1.5).simplify(.3);co=lambda l:V3(l.coords)[:-1]
        q.add(ext(ccw(co(r.exterior)),120.5,125.6,1.8,[co(h) for h in r.interiors],k=1,bot=False).xf(YZ),'kasten')
        if s>0:q.add(_kappe(vo,80,106,3.),'kasten');q.add(_kappe(fillet([(-214,350),(-214,432),(-262,446),(-262,348)],4,30,True),84,121,3.),'kasten')
        else:                                                                                 # zwischen oberem und unterem Kettentrum
            q.add(_kappe(fillet([(-108,350),(-104,364),(-110,382),(-150,392),(-262,392),(-262,352),(-150,346)],[12,14,12,20,6,6,20],20,True),80,108,3.),'kasten');q.add(_kappe(fillet([(-170,352),(-170,392),(-214,434),(-262,446),(-262,348)],6,30,True),105.8,121,3.),'kasten')
        # Achsaufnahme: Rahmen um den Schlitz, Gleitstück mit Marke, Spannschraube, Achsmutter
        q.add(_kappe(fillet([(-622,290),(-622,338),(-706,336),(-726,318),(-726,300),(-710,284)],[5,5,14,8,8,14],24,True),120,127,1.6,[sl]),'kasten');q.add(_kappe(rrect(34,20,2,45,(AR[1]-1,AR[2]+3)),112,129,1.),'gefraest');q.add(tube([(116,-640,314),(116,-624,314)],4,10),'stahl');q.add(_kappe(rrect(22,42,3,30,(-633,313)),118,125.4,1.),'bruenier')
        for w in(38,-38):q.add(ext(rrect(1.6,26,.6),0,.9,.3,k=1).xf(aim((1,0,0),(0,math.sin(rad(w)),math.cos(rad(w)))),(125.2,-633,313)),'bruenier')
        q+=bolt(8,13,6,typ='mutter',washer=False).xf(aim((0,1,0)),(116,-640,314)) if 0 else P()
        q.add(rev(fillet([(9,129),(17,129),(17.6,129.6),(17.6,131.6),(17,132.2),(9,132.2)],.4,40),28).xf(aim((1,0,0)),(0,AR[1],AR[2])),'gefraest')
        p+=q if s>0 else q.mir()
    p+=bolt(16,25,9,typ='mutter',ueber=4,washer=False).xf(AX,(132,AR[1],AR[2]))+bolt(14,24,8,typ='hex',washer=False).xf(aim((-1,0,0)),(-132,AR[1],AR[2]));p.add(tube([(-134,AR[1],AR[2]),(134,AR[1],AR[2])],8.2,14),'stahl')
    p.add(tube([(-106,-127,364),(104,-127,364)],[20,20],26,bev=2),'kasten');p.add(tube([(-80,-127,364),(104,-127,364)],24,26,bev=2),'kasten');p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(0,-284,388),(108,22,30),8),-s_box(x,y,z,(-93,-284,441),(13.5,60,44),3),1.5),(-112,-312,354),(112,-256,422),5,tris=500),'kasten')
    for x in(45,-45):p.add(_kappe(fillet([(-262,362),(-222,356),(-206,330),(-220,316),(-244,322),(-284,360)],[4,14,12,12,14,4],24,True),x-4,x+4,1.,[circle(5.2,14,(-222,334))]),'kasten')
    # Schleifer der Kette
    p.add(sdf_geo(lambda x,y,z:smax(s_box(x,y,z,(-93,-176,389),(12.5,52,11),4),5-np.sqrt((x+93)**2+(z-404)**2),1),(-109,-232,374),(-77,-120,406),3.,tris=360),'gummi')
    # Halter des hinteren Sattels
    k=lambda x,y,z:smax(smin(smin(s_cap(x,y,z,(88,-662,311),(88,-648,362),22,11),s_cap(x,y,z,(88,-650,396),(88,-586,378),9,11),9),s_cap(x,y,z,(88,-648,362),(88,-612,378),12,12),9),np.abs(x-89)-4.6,1.5);p.add(sdf_geo(k,(82,-688,284),(96,-572,410),2.8,tris=560),'zinkguss');p.add(tube([(88,-588,378),(104,-588,372)],7,12),'kasten')
    # Bremsschlauch und Fühlerkabel auf dem rechten Arm
    p.add(tube(spline([(116,-203,414),(110,-238,430),(112,-300,462),(112,-380,482),(108,-450,466),(102,-520,436),(96,-580,420),(90,-606,418)],20),4,8),'gummi');p.add(tube(spline([(104,-240,436),(106,-310,472),(104,-400,486),(100,-500,452),(94,-600,392),(90,-640,352)],18),2.6,6),'gummi');return p
def sattel_h():return onx(sattel(97,66,1,'kasten',.86),AR+[XH,0,0])
def kettenschutz():
    """links die lange flache Klinge über der Kette mit Halter; Schutzblech dicht über dem Reifen vorn (Kante oben hinten hochgezogen)"""
    # umgedrehte Rinne: außen schmale Lippe, oben flach, innen eine Wange hinter der Kette; davor der Halter mit zwei Rippen und schwarzer Schraube
    p=P();o=fillet([(-458,449.5),(-776,447.5),(-781,445.5),(-709,431.5),(-660,434),(-560,440.5),(-458,443)],[2,0,0,14,40,40,2],20,True);p.add(ext(ccw(V3(o)),-3,0,.9,k=1).xf(YZ,(-117,0,0)),'plastik')
    k=[(-458,449),(-520,449.5),(-640,448.8),(-776,447.5)];p.add(schale_([[V3([x,y,z]) for y,z in k] for x in(-120,-111,-99,-83)],2.4),'plastik')
    p.add(_kappe(fillet([(-540,449),(-712,448),(-706,432),(-682,416),(-640,404),(-598,396),(-558,410)],[1,1,8,14,20,20,8],24,True),-84,-82,.6),'plastik')
    p.add(_kappe(fillet([(-562,442),(-598,440),(-597,378),(-564,374)],[1,1,9,9],24,True),-125,-117.6,1.4),'plastik')
    for y in(-570,-590):p.add(ext(rrect(2.4,30,.6),0,2.6,.5,k=1).xf(aim((-1,0,0),(0,0,1)),(-124.8,y,421)),'plastik')
    p.add(rev(fillet([(0,117),(10.5,117),(10.5,131),(9.6,132),(0,132)],.5,45),20).xf(aim((-1,0,0)),(0,-580,388)),'plastik');p+=bolt(6,11,4,typ='inbus').re(schraube='bruenier').xf(aim((-1,0,0)),(-132,-580,388))
    # Radschutz: Bogen r 318..326 über dem Reifen von 112 bis 158 Grad, Seiten herab bis auf die Arme
    S=[]
    for x,r in((-87,300),(-85,312),(-78,326),(-62,335),(-34,340),(0,341),(34,340),(62,335),(78,326),(85,312),(87,300)):
        th=np.linspace(46.5,20,13);R=np.full(13,float(r));e=np.interp(th,[20,28,40,46.5],[0,0,2,10]);S.append(np.stack([np.full(13,float(x)),AR[1]+(R+e)*np.cos(np.radians(th)),AR[2]+(R+e)*np.sin(np.radians(th))],1))
    p.add(schale_(S,2.6),'plastik')
    for s in(1,-1):
        o=fillet([(-428,560),(-440,520),(-446,474),(-404,474),(-300,452),(-262,440),(-268,470),(-330,516),(-380,546)],[3,20,8,20,30,8,14,30,30],20,True);p.add(ext(ccw(V3(o)),-1.4,1.4,.8,k=1).xf(YZ,(s*87,0,0)),'plastik')
        p+=bolt(6,12,3.4,typ='inbus').xf(aim((s,0,0)),(s*88.6,-424,490))
    return p
def schale_(Q,d=2.4):
    """Punktgitter der Außenhaut (Richtung vom Radmittelpunkt weg = außen) -> geschlossene Schale der Dicke d"""
    Q=np.asarray(Q,float);a=np.gradient(Q,axis=0);b=np.gradient(Q,axis=1);n=np.cross(a,b);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;m=Q.reshape(-1,3).mean(0)
    if n[len(Q)//2,Q.shape[1]//2][2]<0:Q=Q[::-1];a=np.gradient(Q,axis=0);b=np.gradient(Q,axis=1);n=np.cross(a,b);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9
    I=Q-n*d
    def r(A,B,w):
        g=grid(np.stack([A,B],1));v=g.V[g.T];return g if np.sum(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])*w[g.T[:,0]//2])>0 else g.flip()
    g=grid(Q);return voll(clean(join([g,grid(I).flip(),r(I[0],Q[0],Q[0]-Q[1]),r(Q[-1],I[-1],Q[-1]-Q[-2]),r(Q[:,0],I[:,0],Q[:,0]-Q[:,1]),r(I[:,-1],Q[:,-1],Q[:,-1]-Q[:,-2])])))
