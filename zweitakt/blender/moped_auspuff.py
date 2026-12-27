#!/usr/bin/env python3
"""Kruemmer und Auspuffe fuer ALLE Mopeds (Schaustuecke). Masse in mm, x rechts, y vorn, z oben.
Vertrag: jeder Kruemmer endet, jeder Auspuff beginnt genau am Punkt "flansch"; dort ist der Aussendurchmesser immer gleich (Kruemmerbund 18.6,
Auspuffmuffe 20.6). Darum passt alles zu allem.
  plan=Abgas(kruemmerpunkte,{variante:[punkte ab flansch]},halter)     halter(variante,bahn,klemme) -> P   (Aufhaengung am Rahmen, darf None sein)
  plan.kruemmer('titan') -> P      plan.auspuff('hoch') -> P      plan.ende['hoch'] -> (Punkt, Richtung) fuer fx_exhaust (Mitte der echten Muendung)
Jeder Auspuff sieht anders aus (hoechstens 9.000 Dreiecke, blender/MOPED_BAUEN.md Abschnitt 4):
  stock Serie, Chrom | leer Serie mit offenem Ende | sport Chromkegel + schwarzer Topf | kurz dicker offener Topf | hoch hochgelegt, Lochblech
  resonanz rohes Stahlblech, breite dunkle Naehte, Edelstahltopf | dreh Chrom, kurz, dicker Bauch, runder Boden | reso2 Edelstahl aus vielen Segmenten, goldene Naehte
  hochreso Cross-Birne aus zwei Halbschalen, Hitzeblech, ovaler Alutopf | titan Titan mit blau-goldenen Naehten, ovaler Carbontopf
  gp sehr dicker, unten abgeflachter Bauch, duennes Endrohr, winziger Topf | doppel zwei schlanke Chrom-Birnen | flammen offenes Rohr mit Zuendkerze"""
from moped_lib import *
from scipy.spatial import cKDTree
KRUEMMER=('stock','sport','renn','titan','hitzeband');AUSPUFF=('stock','leer','sport','kurz','hoch','resonanz','dreh','reso2','hochreso','titan','gp','gp130','doppel','flammen')
VERWANDT={'leer':'stock','dreh':'resonanz','reso2':'resonanz','gp':'titan','gp130':'titan'}                       # fehlt einem Moped der eigene Weg, gilt der des Verwandten
RB,RM=18.6,20.6                                                                  # Bund am Kruemmer, Muffe am Auspuff
class Bahn:
    """Mittellinie als weiche Kurve, Weg s in mm ab Anfang"""
    def __init__(s,pts,n=420,glatt=0):
        s.c=spline(V3(pts,float),n)
        if glatt:                                                               # Biegungen beruhigen, Enden und Endrichtungen bleiben
            from scipy.ndimage import gaussian_filter1d
            g=float(np.linalg.norm(np.diff(s.c,axis=0),axis=1).mean());s.c=resample(s.c,n);k=int(glatt/g*4)+2;e=[s.c[0].copy(),s.c[-1].copy()];q=np.pad(s.c,((k,k),(0,0)),mode='reflect',reflect_type='odd');s.c=gaussian_filter1d(q,glatt/g,axis=0)[k:-k];s.c[0],s.c[-1]=e
        s.L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(s.c,axis=0),axis=1))]);s.l=float(s.L[-1]);s.b=cKDTree(s.c)
    def p(s,x):
        q=V3([np.interp(x,s.L,s.c[:,k]) for k in range(3)])
        return q+unit(s.c[0]-s.c[1])*-x if x<0 else q+unit(s.c[-1]-s.c[-2])*(x-s.l) if x>s.l else q
    def d(s,x):return unit(s.p(x+1.5)-s.p(x-1.5))
    def weg(s,V):return s.L[s.b.query(np.asarray(V,float))[1]]
    def M(s,x,up=(0,0,1)):return aim(s.d(x),up)
    def lage(s,x,w,r):
        """Punkt auf der Rohraussenseite: w Grad (0 = rechts/aussen, 90 = oben) -> (Punkt, Aussenrichtung)"""
        d=s.d(x);o=unit(np.cross(d,[0,0,1.]))*-1;o=o if o[0]>=0 else -o;u=unit(np.cross(d,o));u=u if u[2]>=0 else -u;n=o*math.cos(rad(w))+u*math.sin(rad(w));return s.p(x)+n*r,n
def rohr(b,prof,n=32,ds=10.,caps='flat'):
    """Rohr mit Radienverlauf [(s,r)...] auf der Bahn"""
    pr=V3(prof,float);s=np.unique(np.round(np.concatenate([np.arange(pr[0,0],pr[-1,0],ds),pr[:,0]]),3));k=np.concatenate([[True],np.diff(s)>.05]);s=s[k];r=np.interp(s,pr[:,0],pr[:,1]);return tube(V3([b.p(x) for x in s]),r,n,caps=caps,exakt=True)
def segmente(b,S,r,n=36,rand=1.7):
    """Kegel- oder Rohrstuecke mit geraden Schnitten (Segmentkruemmer); die Naht deckt den Stoss ab"""
    Q=[b.p(s) for s in S];pt=[];R=[]
    for i in range(len(S)-1):
        d=unit(Q[i+1]-Q[i]);l=np.linalg.norm(Q[i+1]-Q[i]);k=rand if i<len(S)-2 else 0;a=rand if i else 0
        for x in([a]+[v for v in(6.5,12,l/2,l-12,l-6.5) if a+2<v<l-k-2 and (v==l/2 or abs(v-l/2)>3)]+[l-k]):pt.append(Q[i]+d*x);R.append(r(S[i]+x/l*(S[i+1]-S[i])))
    return tube(V3(pt),R,n,caps='flat',exakt=True)
def naht(b,s,r,k=1.0,schuppe=3.0):
    """WIG-Naht: geschuppte Raupe"""
    m=max(12,min(64,int(round(2*math.pi*r/schuppe))));n=m*3;a=np.arange(n)*2*math.pi/n;w=np.arange(n)%3;R=1.55*k*np.choose(w,[1.12,1.0,.66]);q=np.stack([r*np.cos(a),r*np.sin(a),.25*np.sin(a*3)],1);q=np.concatenate([q,q[:1]]);R=np.append(R,R[0])
    return tube(q,R,5,caps=None,exakt=True).xf(b.M(s),b.p(s))
def schelle(b,s,r,w=12,m='chrom',winkel=90,kopf=True):
    """Bandschelle mit Spannschraube"""
    p=P((lathe([(r-.6,-w/2),(r+1.6,-w/2),(r+1.6,w/2),(r-.6,w/2)],36,.6).xf(b.M(s),b.p(s)),m,None))
    if kopf:
        q,n=b.lage(s,winkel,r);d=b.d(s);t=unit(np.cross(d,n))
        for k in(-1,1):p.add(ext(rrect(w,11,2.5,45),-1.1,1.1,.5).xf(aim(t,n),q+n*5.4+t*k*3.6),m)
        p+=bolt(5,8.5,4,washer=False).xf(aim(t),q+n*6.6+t*4.8);p+=bolt(5,8.5,3,washer=False).xf(aim(-t),q+n*6.6-t*4.8);p.add(tube([q+n*6.6-t*5,q+n*6.6+t*5],2.4,8),'stahl')
    return p
def federn(b,s,wk=(30,150,270),R=24.5,l=(-30,17)):
    """Zugfedern mit Haken ueber den Flansch"""
    p=P()
    for w in wk:
        a,n=b.lage(s+l[0],w,R);c,m=b.lage(s+l[1],w,R);d=unit(c-a);p.add(spring(a+d*6,c-d*6,3.1,.75,9,5,7),'stahl')
        for q,e,o in((a,-d,n),(c,d,m)):p.add(tube([q-e*6.5+o*1.0,q-e*1,q+e*2.5-o*1,q+e*1.5-o*5],.8,6,fil=2),'stahl');p.add(ext(fillet([(-5,-8),(5,-8),(3.4,3),(-3.4,3)],[.5,.5,3,3],20,True),-1,1,.4,[circle(1.5,8,(0,-.5))]).xf(aim(np.cross(d,o),o),q-o*.5+e*1.2),'edelstahl')
    return p
def nieten(b,s,r,n=14,m='alu',R=2.5):
    p=P();M=b.M(s);o=b.p(s)
    for i in range(n):a=2*math.pi*(i+.5)/n;p.add(rev([(R,0),(R*.74,.95),(0,1.25)],7).xf(M@aim((math.cos(a),math.sin(a),0)),o+M@V3([r*math.cos(a),r*math.sin(a),0])),m)
    return p
def blech(b,umriss,loecher,r,dick=1.4,mitte=0,bahnen=9):
    """gelochtes Blech um das Rohr gebogen: umriss (Weg s, Bogenmass mm quer), Mitte bei Winkel mitte (Grad, 0 = aussen)"""
    from shapely.geometry import Polygon,box
    o=ccw(umriss);pg=Polygon(o,[V3(h) for h in loecher]);v0,v1=o[:,1].min(),o[:,1].max();V=np.linspace(v0,v1,bahnen+1);fl=[]
    s0,s1=o[:,0].min(),o[:,0].max();pm=V3([b.p(x) for x in np.linspace(s0,s1,9)]);bieg=np.linalg.norm(pm-pm[0]-np.linspace(0,1,9)[:,None]*(pm[-1]-pm[0]),axis=1).max();S=np.linspace(s0,s1,1+(max(1,int((s1-s0)/16)) if bieg>.6 else 1))   # auf Boegen auch laengs teilen
    for i,j in[(i,j) for i in range(bahnen) for j in range(len(S)-1)]:
        g=pg.intersection(box(S[j],V[i],S[j+1],V[i+1]))
        for q in(g.geoms if hasattr(g,'geoms') else [g]):
            if q.geom_type=='Polygon' and q.area>.2:
                a=ccw(V3(q.exterior.coords)[:-1]);ho=[V3(h.coords)[:-1] for h in q.interiors];fl+=[cap(a,dick,True,ho),cap(a,0,False,ho)]
    for k,q in enumerate([o]+[V3(h) for h in loecher]):
        q=ccw(q);q=q if k==0 else q[::-1];n=len(q);q=np.concatenate([q,q[:1]]);m=[]
        for i in range(n):c=max(1,int(np.linalg.norm(q[i+1]-q[i])/7));m+=[q[i]+(q[i+1]-q[i])*j/c for j in range(c)]
        m=V3(m);fl.append(grid(np.stack([np.c_[m,np.zeros(len(m))],np.c_[m,np.full(len(m),dick)]],1),True,False))
    g=join(fl);X=np.unique(np.round(g.V[:,0],2));K={x:(b.p(x),)+tuple(b.lage(x,w,1.)[1] for w in(mitte,mitte+90)) for x in X};O=np.empty_like(g.V)
    for i,(s,v,h) in enumerate(g.V):c,n,u=K[round(s,2)];R=(r(s) if callable(r) else r)+h;a=v/R;O[i]=c+(n*math.cos(a)+u*math.sin(a))*R
    h=Geo(O,g.T,g.UV);q=h.V[h.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);w=q.mean(1);ax=V3([b.p(s) for s in g.V[g.T[:,0],0]]);oben=np.abs(g.V[g.T][:,:,2]-dick).max(1)<.01;return h if np.sum(np.sum(f*(w-ax),1)[oben])>0 else h.flip()
def wickel(b,s0,s1,r,steig=16.,dick=1.7,n=30):
    """Hitzeband: ueberlappend gewickelt, jede Lage liegt mit der Kante auf der vorigen"""
    N=int((s1-s0)/1.75);S=np.linspace(s0,s1,N);t=np.linspace(0,1,n+1)[:-1];Q=np.empty((N,n,3))
    for i,s in enumerate(S):f=((s-s0)/steig-t)%1.0;rr=r+dick*(.45+.75*f)+.12*np.sin(t*2*np.pi*3+s*.21);a=t*2*np.pi;Q[i]=b.p(s)+np.stack([rr*np.cos(a),rr*np.sin(a),np.zeros(n)],1)@b.M(s).T
    W=np.arange(n+1)/n;return grid(Q,False,True,((S-s0)/TILE,W*2*np.pi*r/TILE)).flip()
def schrift(b,s,w,r,text,hoehe,tiefe=.6,font=FB,sperr=1):
    """erhabene Schrift, um das Rohr gelegt; Mitte bei Weg s, Winkel w (0 = aussen); von aussen lesbar"""
    k=(-1 if b.d(s)[1]<0 else 1)*(1 if b.p(s)[0]>=0 else -1);ps,br=text_polys(text,font,hoehe,sperr,4);f=lambda q:np.stack([s+(V3(q)[:,0]-br/2)*k,V3(q)[:,1]-hoehe*.36],1)
    return join([blech(b,f(o),[f(h) for h in ho],r-.3,tiefe+.3,w,5) for o,ho in ps])
def muendung(b,s,r,wand=1.6,tief=46,m='chrom',lippe=0):
    """offenes Endrohr mit echter Tiefe, innen schwarz"""
    M,o=b.M(s),b.p(s);p=P((rev(fillet([(r-wand,-7),(r-wand,.2),(r+lippe,.2),(r+lippe,-3),(r,-3.4),(r,-tief)],.5,40),36).flip().xf(M,o),m,None));p.add(rev([(0,-tief),(r-wand,-tief),(r-wand,-7)],36).flip().xf(M,o),'plastik');return p
def bogen_t(b,x0,x1):                                                            # Maske 0..1 zwischen zwei Wegpunkten
    return lambda V:np.clip((b.weg(V)-x0)/(x1-x0),0,1)
def raupe(b,s,r,k=1.0,m='naht',maske=None,schuppe=5.2):
    """sparsame Schweissraupe: geschuppter Wulst ueber dem Stoss (rund 150 Dreiecke)"""
    n=2*max(9,min(22,int(round(math.pi*r/schuppe))));a=np.arange(n)*2*math.pi/n;w=np.where(np.arange(n)%2==0,1.,-1.);h=1.25*k*(1+.16*w);v=.55*k*w
    Q=np.stack([np.stack([(r+o*h-.25)*np.cos(a),(r+o*h-.25)*np.sin(a),z*k+v*1.6*(o>0)],1) for z,o in((-2.4,0),(0,1),(2.4,0))],1);return grid(Q,True,False).xf(b.M(s),b.p(s))
def ringe(b,K,J=(),dmax=46.,knick=6.):
    """Wegpunkte fuer die Rohrhaut: Kanten des Radienverlaufs, eng neben den Naehten J (Anlassfarben), in Boegen alle ~6 Grad, sonst weit"""
    k=[float(x[0]) for x in K];s=sorted(set(k))
    for x in J:
        for d in(-13,-3,3,13):
            if k[0]+1<x+d<k[-1]-1 and min(abs(x+d-y) for y in s)>1.6:s.append(x+d)
    s=sorted(s);o=[s[0]]
    for a,z in zip(s[:-1],s[1:]):
        w=math.degrees(math.acos(float(np.clip(np.dot(b.d(a),b.d(z)),-1,1))));n=max(1,math.ceil(w/knick),math.ceil((z-a)/dmax));o+=list(np.linspace(a,z,n+1)[1:])
    return V3(o)
def haut(b,K,J=(),n=30,caps=None,dmax=46.,knick=6.):
    """Rohrhaut mit Radienverlauf K=[(Weg,Radius)...] und moeglichst wenig Ringen"""
    s=ringe(b,K,J,dmax,knick);k=V3(K);return tube(V3([b.p(x) for x in s]),np.interp(s,k[:,0],k[:,1]),n,caps=caps,exakt=True)
def hitze(b,J,spitze=.78,br=9.,grund=None):
    """Maske Anlassfarben: neben jeder Naht Blau, dann Violett, Braun, Stroh; grund(Weg) = Hitze vom Zylinder"""
    J=V3(J)
    def f(V):
        x=b.weg(V);d=np.min(np.abs(x[:,None]-J[None]),1) if len(J) else np.full(len(x),99.);sp=np.interp(x,J,spitze) if np.ndim(spitze) and len(J) else spitze
        return np.clip(np.maximum(sp*np.exp(-(d/br)**2),grund(x) if grund else 0),0,1)
    return f
def achsen(b,x):
    """(aussen,oben,Fahrtweg) am Weg x: aussen zeigt vom Moped weg, auch auf der linken Seite"""
    d=b.d(x);o=np.cross(d,[0,0,1.]);o=unit(o) if np.linalg.norm(o)>1e-6 else V3([1.,0,0]);o=o if o[0]*(1 if b.p(x)[0]>=0 else -1)>=0 else -o;u=unit(np.cross(o,d));return o,(u if u[2]>=0 else -u),d
def ovalrohr(b,S,A,B,n=30,uv=None):
    """Rohr mit ovalem Querschnitt: Weg S, Halbachse A quer, B hoch"""
    a=np.linspace(0,2*np.pi,n,endpoint=False);Q=np.empty((len(S),n,3))
    for i,x in enumerate(S):o,u,_=achsen(b,x);Q[i]=b.p(x)+np.cos(a)[:,None]*o*A[i]+np.sin(a)[:,None]*u*B[i]
    o,u,d=achsen(b,S[0]);g=grid(Q,False,True);return g if np.dot(np.cross(d,u),o)>0 else g.flip()
def platt(p,b,von,bis,lim,ziel=(.71,-.70)):
    """drueckt den Bauch unten aussen flach (Schraeglage), wie an echten Rennbirnen"""
    def f(g):
        V=g.V.copy();x=b.weg(V);k=(x>von)&(x<bis);c=V3([b.p(y) for y in np.linspace(von,bis,25)]);t=np.linspace(von,bis,25);C=np.stack([np.interp(x,t,c[:,j]) for j in range(3)],1);o,u,_=achsen(b,(von+bis)/2);n=unit(o*ziel[0]+u*ziel[1]);h=(V-C)@n-lim;h=np.where(k&(h>0),h,0);return Geo(V-h[:,None]*n*.94,g.T,g.UV)
    return P(*[(f(g),m,k) for g,m,k in p.it])
def lasche(b,x,r,m,maske=None,w=22,h=24):
    """angeschweisste Haltelasche mit Gummibuchse, steht senkrecht auf dem Rohr"""
    o,u,d=achsen(b,x);R=np.stack([d,u,np.cross(d,u)],1);q=b.p(x);p=P();g=lambda z0,z1:ext(fillet([(-w,r-3),(w,r-3),(8,r+h),(-8,r+h)],[0,0,8,8],24,True),z0,z1,.5,[circle(4.2,8,(0,r+h-11))]).xf(R,q);p.add(g(-1.6,1.6),m,maske)
    p.add(rev([(8.4,-3.4),(8.4,3.4),(4.6,3.4)],14).xf(R,q+u*(r+h-11)),'gummi');p.add(rev([(8.4,-3.4),(8.4,3.4),(4.6,3.4)],14).xf(R@rotm((1,0,0),180),q+u*(r+h-11)),'gummi');return p
def tuelle(b,x,l,winkel,ab=.75):
    """Weg eines schraeg abgebogenen Auslassrohrs am Topfende: um winkel Grad nach unten (Anteil ab) und aussen"""
    o,u,d=achsen(b,x);z=unit(-u*ab+o*(1-ab));t=unit(d*math.cos(rad(winkel))+z*math.sin(rad(winkel)));a=b.p(x);k=a+d*l*.48;return Bahn(np.concatenate([[a-d*14],fillet(V3([a,k,k+t*l*.52]),l*.42,6)]),120)
def raus(wege,mm,von=-120.,bis=-340.):
    """Wege nach aussen ruecken, damit dicke Rohre an Bremsstange, Rahmen und Federbein vorbeikommen: mm = {auspuff: Millimeter nach aussen oder (aussen, hoch), '': alle uebrigen}. Vorn (y > von) bleibt der Weg am Kruemmer"""
    o={}
    for k in set(wege)|{q for q in mm if q}:
        w=wege.get(k)
        if w is None:w=wege.get(VERWANDT.get(k,''))
        if w is None:continue
        d=0 if k=='_bruecke' else mm.get(k,mm.get('',0));d,h=d if isinstance(d,tuple) else (d,0);f=lambda p:float(np.clip((von-p[1])/(von-bis),0,1));o[k]=[np.asarray(p,float)+[np.sign(p[0])*d*f(p),0,h*f(p)] for p in w]
    return o
class Abgas:
    def __init__(s,krm,wege,halter=None,port=None,kr=14.):s.kr=kr;s.k=Bahn(krm,glatt=15);wege=dict(wege);wege.update({k:wege[v] for k,v in VERWANDT.items() if k not in wege and wege.get(v) is not None});s.w={k:Bahn(wege[k]) for k in AUSPUFF+tuple(q for q in wege if q[0]=='_') if wege.get(k) is not None};s.halter=halter;s.port=V3(krm[0]) if port is None else V3(port);s.flansch=s.k.c[-1];s.fd=s.k.d(s.k.l-2);s.flach={k:(s.form(k)[5][0],s.form(k)[11][0],50.) for k in('gp','gp130') if k in s.w};s.rohrende={k:s._rohrende(k,b) for k,b in s.w.items()};s.ende={k:(b.p(b.l+x),b.d(b.l-2)) for k,(b,x) in s.rohrende.items()}
    # ------------------------------------------------------------ Kruemmer
    def _bund(s,r,m,l=9,b=None):
        k=s.k;return P((lathe([(r-.5,-l-11),(r+.4,-l-11),(RB,-l),(RB,.3),(r-1,.3)],36,.7).xf(k.M(k.l),k.p(k.l)),m,b))
    def kruemmer(s,art='stock'):
        """Anlassfarben physikalisch: am Auslass am heissesten (graublau), dann Blau - Violett - Braun - Stroh - blank (Maske B, Shader moped_teil)"""
        k=s.k;L=k.l;p=P();w=k.weg
        if art=='stock':                                                       # verbrannt braun am Zylinder, dann bronze, dann matter Chrom (kein Regenbogen)
            r=s.kr;x1=min(118.,L*.42);un=lambda V:5*np.sin(V[:,0]*.21+V[:,2]*.13)+4*np.sin(V[:,1]*.17-V[:,0]*.09)                     # Grenzen ungleichmaessig
            p.add(rohr(k,[(0,r),(x1+.6,r)],30,7),'heiss',dict(b=lambda V:.40-.20*np.clip((w(V)+un(V)-x1*.10)/(x1*.80),0,1),oel=lambda V,N:.62-.36*np.clip((w(V)+un(V)-x1*.10)/(x1*.80),0,1)))
            p.add(rohr(k,[(x1,r),(x1+20,r),(x1+45,r),(L-34,r),(L-24,r),(L,r)],30,7),'chrom',dict(b=lambda V:.36*np.clip(1-(w(V)+un(V)-x1)/90.,0,1)+.24*np.exp(-((L-22-w(V))/9.)**2),oel=lambda V,N:np.maximum(.34*np.clip(1-(w(V)+un(V)-x1)/(L*.55),0,1)**.8,np.maximum(.16,.55*np.exp(-((L-24-w(V))/7.)**2)))));p+=s._bund(r,'chrom',9,dict(b=.25,oel=.5))
            p.add(naht(k,L-20.5,r+.2,.55),'heiss',.35)
        elif art=='sport':
            J=[L*q for q in(.13,.30,.46,.62,.80)];hz=lambda V:np.maximum(np.clip(.86-w(V)/(L*.62),0,.8),.62*np.exp(-(np.min(np.abs(w(V)[:,None]-V3(J)[None]),1)/7.)**2));p.add(rohr(k,[(0,16),(L,16)],30,8),'edelstahl',hz);p+=s._bund(16,'edelstahl')
            for x in J:p.add(naht(k,x,16.0,.85),'edelstahl',.30)
            p+=federn(k,L);p.add(lathe([(16.2,-3),(20,-3),(20,3),(16.2,3)],32,.6).xf(k.M(20),k.p(20)),'edelstahl',.5)
        elif art in('renn','titan'):
            t=art=='titan';n=int(round((L-34)/(25. if t else 37.)));J=[22+(L-22-22)*i/n for i in range(n+1)];S=[0]+J+[L];r=(lambda x:np.interp(x,[0,L*.12,L],[15.2,15.6,17.6])) if t else (lambda x:np.interp(x,[0,L*.10,L*.96,L],[14.6,14.8,18.,18.]));m='titan' if t else 'heiss'
            def hz(V):
                x=w(V);d=np.min(np.abs(x[:,None]-V3(J)[None]),1)
                return np.clip(np.maximum(.16+.34*(1-x/L)**1.5,.96*np.exp(-(d/7.)**2)),0,1) if t else np.clip(np.maximum(.80*(1-x/L)**.75+.10,(.40+.42*(1-x/L))*np.exp(-(d/7.)**2)),0,1)
            p.add(segmente(k,S,r,34),m,hz);p+=s._bund(float(r(L)),m,8,.45)
            for x in J:p.add(naht(k,x,float(r(x)),1.0 if not t else .85,2.7),m,.62 if t else .5)
            p+=federn(k,L,(20,140,260) if t else (30,150));p.add(lathe([(15,-3.5),(19.6,-3.5),(19.6,3.5),(15,3.5)],32,.6).xf(k.M(20),k.p(20)),m,.7)
        else:                                                                  # Hitzeband
            p.add(rohr(k,[(0,14.6),(L,14.6)],22,12),'edelstahl',lambda V:np.clip(.9-w(V)/60,0,1));p+=s._bund(14.6,'edelstahl');p.add(wickel(k,24,L-24,15.0),'hitzeband',lambda V:np.clip(1-w(V)/(L*.42),0,1)**1.5)
            for x in(31,L*.36,L*.67,L-31):
                p.add(lathe([(17.2,-2.6),(18.7,-2.6),(18.7,2.6),(17.2,2.6)],32,.4).xf(k.M(x),k.p(x)),'edelstahl');q,n=k.lage(x,38,18.9);p.add(ext(rrect(7,9,1.5),-1,3.2,.8).xf(aim(n,k.d(x)),q),'edelstahl');p.add(ext(rrect(4.4,16,1),0,.6,.2).xf(aim(unit(n*.8+np.cross(k.d(x),n)*.6),k.d(x)),q+np.cross(k.d(x),n)*-7+n*2),'edelstahl')
        return p
    # ------------------------------------------------------------ Auspuffe
    def _rohrende(s,art,b):
        """echte Muendung: (Bahn, Ueberstand) - dort sitzen Rauch und Flammen"""
        if art=='resonanz':return tuelle(b,b.l+2,64,42),0.
        if art=='reso2':return tuelle(b,b.l+2,58,28,.55),0.
        return b,{'sport':12.,'hoch':12.,'hochreso':9.,'kurz':16.,'titan':7.,'gp':20.,'doppel':16.,'_links':16.}.get(art,0.)
    def form(s,art):
        """Radienverlauf [(Weg,Radius)...] entlang der Bahn, zugleich Huelle fuer die Platzpruefung (blender/moped_auspuff_pruefen.py)"""
        b=s.w[art];L=b.l;e=[(0,RM),(24,RM),(28,18.)]
        if art in('stock','leer'):f=lambda x:x/893.*L;return [(0,RM),(26,RM),(31,17.4),(46,16.9),(f(110),20.4),(f(194),25.8),(f(300),33.2),(f(333),35.7),(f(400),36.2),(f(560),37.3),(L,37.3)]
        if art in('doppel','_links'):d=L-215;u=lambda x:44+x*(d-44)/620.;return e+[(44,18.),(u(150),25),(u(300),37),(u(330),39.),(u(400),39.),(u(530),16),(u(545),13.5),(d,13.5),(d+2,27.5),(L,27.5)]
        if art=='sport':d=L-232;u=lambda x:40+x*(d-40)/600.;return e+[(40,18.),(u(170),26),(u(350),41.5),(u(356),42.5),(u(424),42.5),(u(430),41.5),(u(560),16),(u(568),14.5),(d,14.5),(d+3,38.5),(L,38.5)]
        if art=='resonanz':d=L-232;u=lambda x:46+x*(d-46)/600.;return e+[(43,18.6),(46,21.5),(u(130),30),(u(300),44),(u(352),50.5),(u(418),50.5),(u(556),17),(u(562),14.5),(d,14.5),(d+3,32),(L,32)]
        if art=='dreh':return e+[(44,18.4),(120,24),(220,38),(292,50),(318,53),(396,53),(424,50),(478,38.5),(490,36.5),(L-90,36.),(L,34.5)]
        if art=='reso2':d=L-236;u=lambda x:42+x*(d-42)/590.;return e+[(42,18.2),(u(60),20.5),(u(150),28),(u(240),37.5),(u(320),46.5),(u(360),49),(u(420),49),(u(455),44),(u(520),25),(u(552),15.5),(d,14.5),(d+3,35),(L,35)]
        if art=='titan':d=L-262;u=lambda x:42+x*(d-42)/590.;return e+[(42,18.2),(u(120),25),(u(250),39),(u(330),52),(u(405),52),(u(530),16.5),(u(538),14),(d,14),(d+4,37),(L,37)]
        if art in('gp','gp130'):d=L-158;u=lambda x:42+x*(d-42)/660.;return e+[(42,18.),(u(110),20.5),(u(210),30),(u(310),44),(u(385),57),(u(420),60.5),(u(490),60.5),(u(512),57),(u(600),20),(u(612),12.5),(d,12.),(d+3,26),(L,26)]
        if art=='hoch':d=L-370;return e+[(36,16.5),(d+4,16.5),(d+34,31),(d+40,34.),(L-34,34.),(L-6,20)]
        if art=='hochreso':d=L-238;u=lambda x:42+x*(d-42)/600.;return e+[(42,18.2),(u(170),22),(u(290),33),(u(375),45),(u(402),47.5),(u(455),47.5),(u(480),44),(u(556),18),(u(566),14),(d,13.5),(d+4,36),(L,36)]
        if art=='kurz':return e+[(110,19),(142,29),(154,37),(158,40.5),(L-22,40.5),(L-4,29)]
        return [(0,RM),(24,RM),(28,19),(70,19.5),(L*.62,22),(L-60,30),(L-6,34),(L,35)]
    def _halter(s,art,b,x,r,w=13,m='chrom',band=True):
        p=schelle(b,x,r,w,m) if band else P();h=s.halter(art,b,x,r) if s.halter else None;return p+h if h is not None else p
    def _muffe(s,b,m='stahl'):
        p=schelle(b,13,RM,12,m,90);p.add(rev([(RB-1.6,0),(RM-.5,-.6),(RM,0)],30).xf(b.M(0),b.p(0)),'heiss',dict(b=.42,oel=.7));return p
    def zigarre(s,b,k=1.,klemme=True,halter='stock',offen=False):
        """verchromter Serientopf, Laenge nach der Bahn: schlanker Anlauf, Ringnaht bei 37 %, Trennstelle mit Sickenschelle bei 71 %, abgesetztes Endstueck mit rundem Boden.
        Braune Raender (Oelkohle) an Muffe, Naht, Schelle und Boden ueber die Maske oel. offen = leergeraeumt: Boden abgesaegt, Einsatz raus, innen verrusst"""
        L=b.l;p=P();f=lambda x:x/893.*L;xn,xs=f(333.),f(633.);w=b.weg
        rand=lambda q,br:np.exp(-(np.abs(q)/br)**1.6)
        def oel(V,N):
            x=w(V);u=N[:,2];kr=.55+.45*np.sin(V[:,0]*.23+V[:,1]*.11)*np.sin(V[:,2]*.19+V[:,1]*.07);return np.clip(np.maximum.reduce([.62*rand(x-24,9.),.34*rand(x-xn,4.5),.60*rand(x-xs,10.),(.95 if offen else .66)*rand(np.maximum(L-2-x,0),30. if offen else 9.),.10+.12*np.clip(-u,0,1)])*(.75+.5*kr),0,.95 if offen else .8)
        hit=lambda V:np.clip(.30-w(V)/150.,0,1)
        g=lambda x:float(np.interp(x,[31,46,f(110),f(194),f(300),f(329)],[17.4,16.9,20.4,25.8*k,33.2*k,34.5*k]));h=lambda x:float(np.interp(x,[f(337),f(400),f(480),f(560),xs],[34.9*k,36.2*k,37.1*k,37.3*k,37.0*k]))
        pr=[(0,RM),(22,RM),(24.6,RM-.7),(28,18.0),(31,17.4),(46,16.9)]+[(x,g(x)) for x in(f(78),f(110),f(150),f(194),f(250),f(300),xn-6)]+[(xn-2.6,34.5*k),(xn-1.6,35.7*k),(xn+1.6,35.7*k),(xn+2.6,34.9*k)]+[(x,h(x)) for x in(xn+6,xn+13,f(400),f(480),f(560),xs-16,xs-8,xs-1)]
        p.add(haut(b,pr,(),46,None,60.),'chrom',dict(b=hit,oel=oel));p.add(rev([(RB-1.6,0),(RM-.5,-.6),(RM,0)],34).xf(b.M(0),b.p(0)),'heiss',dict(b=.42,oel=.7))
        e=lambda x:float(np.interp(x,[xs,L],[36.0*k,34.3*k]));M,o=b.M(L),b.p(L)
        if offen:
            p.add(haut(b,[(xs-1,36.0*k),(xs+10,e(xs+10)),(f(760),e(f(760))),(L-34,e(L-34)),(L-14,e(L-14)),(L-3,e(L)),(L,e(L)+.2)],(),46,None,60.),'chrom',dict(oel=oel));R=e(L)
            p.add(rev([(R-1.6,-7),(R-1.6,-.2),(R-.6,.4),(R+.2,0)],46).flip().xf(M,o),'stahl',dict(oel=.7))                                              # blanke Saegekante
            p.add(rev([(R-1.8,-150),(R-1.8,-60),(R-1.7,-7)],46).flip().xf(M,o),'heiss',dict(b=lambda V:.30+.5*np.clip((L-w(V))/150.,0,1),oel=.95));p.add(rev([(9.5,-152),(R-1.8,-150)],34).flip().xf(M,o),'heiss',dict(b=.8,oel=.95))      # Rohr innen, hinten das Prallblech
            p.add(rev([(9.5,-190),(9.5,-152)],20).flip().xf(M,o),'plastik');p.add(rev([(0,-190),(9.5,-190)],12).flip().xf(M,o),'plastik')
            q,n=b.lage(L-26,-90,R);p.add(rev([(4.2,-1),(4.2,.35),(0,.35)],10).xf(aim(n),q),'plastik')                                                 # Loch der fehlenden Einsatzschraube
        else:
            R=16.*k;q=[(L-R+R*math.sin(t),e(L-R)-R+R*math.cos(t)) for t in np.linspace(0,math.pi/2*.94,6)]
            p.add(haut(b,[(xs-1,36.0*k),(xs+10,e(xs+10)),(f(760),e(f(760))),(L-R-14,e(L-R-14))]+q,(),46,None,60.),'chrom',dict(oel=oel));rb=q[-1][1];hb=q[-1][0]-L                         # Endstueck
            p.add(rev([(9.6,-7.5),(10.2,-6.4),(12.0,-5.6),(17.2*k,-1.6),(rb-1.5,hb+.3),(rb,hb)],40).flip().xf(M,o),'chrom',dict(oel=lambda V,N:np.clip(.85-np.linalg.norm((V-o)@M[:,:2],axis=1)/30.,.3,.75)))      # Boden mit zurueckgesetztem, engem Auslass
            p.add(rev([(9.6,-60),(9.6,-7.5)],24).flip().xf(M,o),'heiss',dict(b=.5,oel=.9));p.add(rev([(0,-60),(9.6,-60)],20).flip().xf(M,o),'gummi')
        if klemme:p+=schelle(b,13,RM,11,'stahl',90)
        p+=s._sicke(halter,b,xs,37.4*k);return p
    def _sicke(s,art,b,x,r):
        """Schelle mit zwei Sicken und Blechlappen nach oben, Mutter M8 (Serie)"""
        p=P((rev(V3([(r-.8,-9.5),(r+1.5,-9.5),(r+1.7,-6.8),(r+3.2,-5.),(r+3.2,-3.4),(r+1.7,-1.6),(r+1.7,1.6),(r+3.2,3.4),(r+3.2,5.),(r+1.7,6.8),(r+1.5,9.5),(r-.8,9.5)]),44).xf(b.M(x),b.p(x)),'chrom',dict(oel=.28)));q,n=b.lage(x,90,r);d=b.d(x);t=unit(np.cross(d,n))
        for k in(-1,1):p.add(ext(fillet([(-9.5,-1.5),(9.5,-1.5),(12.5,9),(12.5,31),(-12.5,31),(-12.5,9)],[0,0,8,3,3,8],40,True),1.9,3.7,.6).xf(aim(t*k,n),q),'chrom',dict(oel=.2))
        p+=bolt(8,13,6.2,typ='mutter',ueber=4).xf(aim(t),q+n*17+t*3.7);p+=bolt(8,13,5.2).xf(aim(-t),q+n*17-t*3.7);h=s.halter(art,b,x,r) if s.halter else None;return p+h if h is not None else p
    def auspuff(s,art='stock'):
        b=s.w[art];return s.zigarre(b) if art=='stock' else s.zigarre(b,offen=True) if art=='leer' else getattr(s,'_'+art)(b,s.form(art))
    def _topf(s,b,x0,x1,r,m='alu',kappe='alu',vorn=0.,niet=8,nm='stahl',masse=None,rand=1.2):
        """runder Schalldaempfer: Kegel vorn (Rohrradius vorn), Mantel, Endkappe mit Rundung, Nieten"""
        n=36 if r>30 else 28;p=P((haut(b,[(x0-2,vorn or r*.45),(x0+2,r*.62),(x0+9,r-.4),(x0+12,r+rand),(x0+22,r+rand)],(),n),kappe,None));p.add(haut(b,[(x0+20,r),(x1-20,r)],(),n,None,80.),m,masse);z=x1-22
        p.add(haut(b,[(z,r+rand),(x1-9,r+rand),(x1-4,r-1.5),(x1-.6,r-5.5),(x1,r-8.5)],(),n),kappe);p.add(rev([(0,.0),(r-8.5,0)],n).flip().xf(b.M(x1),b.p(x1)),kappe,None)
        if niet:p+=nieten(b,x0+17,r+rand,niet,nm);p+=nieten(b,x1-15.5,r+rand,niet,nm)
        return p
    def _sport(s,b,K):
        """verchromter Kegel aus zwei Schuessen mit gerollten Ringen, schwarzer Topf, Lasche am Endrohr"""
        L=b.l;d=K[-2][0]-3;u=[x for x,_ in K];w=b.weg;J=[u[3],u[5],u[8],u[9]];oel=lambda V,N:.10+.55*np.max([np.exp(-(np.abs(w(V)-x)/7.)**1.6) for x in J],0)
        p=P((haut(b,K[:-2]+[(d+4,14.5)],(),36,None,40.),'chrom',dict(b=lambda V:np.clip(.34-w(V)/420.,0,1),oel=oel)));p+=s._muffe(b)
        for x,r in((u[5]+3,42.4),(u[8]-3,42.4)):p.add(rev([(r-.5,-3.4),(r+1.9,-2),(r+2.3,0),(r+1.9,2),(r-.5,3.4)],36).xf(b.M(x),b.p(x)),'chrom',dict(oel=.35))
        p.add(raupe(b,u[9],16.2,.8),'heiss',.5);p.add(raupe(b,u[3]+1,18.2,.8),'heiss',.35);p+=s._topf(b,d,L,37.,'schwarz','schwarz',15.,0)
        for x in(d+15,L-15):p.add(rev([(37.6,-3),(39.4,-1.8),(39.8,0),(39.4,1.8),(37.6,3)],36).xf(b.M(x),b.p(x)),'schwarz')
        p+=muendung(b,L+12,13.5,1.8,60,'chrom',.8);p.add(rev([(13.4,-.4),(19,.5),(21,.1)],24).flip().xf(b.M(L),b.p(L)),'chrom');p+=s._halter('sport',b,d+46,38.4,14,'schwarz');return p
    def _resonanz(s,b,K):
        """rohes Stahlblech, grob MAG-geschweisst: vier Kegel mit breiten dunklen Naehten, Heftpunkte am Gegenkonus, dunkles Endrohr, kurzer Edelstahltopf mit gebogenem Auslass"""
        L=b.l;d=K[-2][0]-3;u=[x for x,_ in K];w=b.weg;J=[u[4],u[5],u[6],u[7],u[8],u[9]];R=[21.8,30,44,50.5,50.5,17]
        p=P((haut(b,K[:-3]+[(u[10],14.6)],J,40),'heiss',hitze(b,J,[.95,.9,.86,.84,.80,.88],9.5,lambda x:np.clip(.20-x/L*.16,.03,1))));p.add(haut(b,[(u[10]-1,14.6),(d+4,14.4)],(),24),'heiss',.9);p+=s._muffe(b)
        for x,r in zip(J,R):p.add(raupe(b,x,r,1.7),'bruenier',.6)
        for i,x in enumerate(np.linspace(u[8]+22,u[9]-26,5)):                                                   # Heftpunkte
            r=float(np.interp(x,u,[q for _,q in K]))
            for win in(38,212):q,n=b.lage(x,win,r);p.add(rev([(3.0,-.4),(2.2,.5),(0,.7)],7).xf(aim(n),q),'bruenier',.6)
        p.add(haut(b,[(u[4]-16,19.6),(u[4]-1,21.2)],(),24),'heiss',.9)
        p.add(rev([(15,-3),(27,-3),(27,2),(15,2)],28).xf(b.M(d+2),b.p(d+2)),'heiss',.85)                                                                          # Flansch vor dem Topf
        for a in(90,210,330):q,n=b.lage(d-1,a,21.5);p+=bolt(5,8.5,4,washer=False).xf(aim(-b.d(d)),q)
        p+=s._topf(b,d+3,L,31.,'edelstahl','edelstahl',15.,6);t=s.rohrende['resonanz'][0];p.add(haut(t,[(0,11.6),(t.l-3,11.6)],(),24,None,30.,9.),'edelstahl',lambda V:np.clip(t.weg(V)/t.l-.45,0,1)*.5);p+=muendung(t,t.l,11.6,1.6,48,'edelstahl');p.add(raupe(b,L,11.8,.8),'edelstahl',.45)
        x=(u[7]+u[8])/2-8;p+=lasche(b,x,50.5,'heiss',.35);p+=s._halter('kurz',b,x,50.5+4,band=False);return p
    def _dreh(s,b,K):
        """Drehmoment-Birne: kurzer Kegel, dicker verchromter Bauch, danach Rohr wie Serie mit rundem Boden; Naehte verschliffen"""
        L=b.l;w=b.weg;p=P((haut(b,K[:-2]+[(L-90,36.),(L-24,35.),(L-15,33.6),(L-8,30.),(L-3.5,24.5),(L-1.2,18)],(),44,None,34.),'chrom',dict(b=lambda V:np.clip(.42-w(V)/330.,0,1),oel=lambda V,N:np.clip(.10+.16*np.clip(-N[:,2],0,1)+.5*np.exp(-(np.abs(w(V)-L+4)/9.)**1.6)+.5*np.exp(-(np.abs(w(V)-24)/9.)**1.6),0,.7))));p+=s._muffe(b)
        M,o=b.M(L),b.p(L);p.add(rev([(9.4,-8),(10.4,-5.6),(14,-1.6),(18,-1.2)],30).flip().xf(M,o),'chrom',dict(oel=.6));p.add(rev([(9.4,-60),(9.4,-8)],24).flip().xf(M,o),'heiss',dict(b=.5,oel=.9));p.add(rev([(0,-60),(9.4,-60)],16).flip().xf(M,o),'gummi')
        for x,r in((318,53.2),(396,53.2)):p.add(rev([(r-.6,-2.2),(r+.35,-.9),(r+.35,.9),(r-.6,2.2)],40).xf(b.M(x),b.p(x)),'chrom',dict(b=.42,oel=.45))                                   # verschliffene Naht, leicht angelaufen
        x=min(L-150.,560.);p+=s._sicke('dreh',b,x,36.8);return p
    def _reso2(s,b,K):
        """handgeschweisst aus Segmenten: Bogen und Bauch aus schmalen Ringen, jede Naht gold bis violett; Lochflansch, schwarzer Topf mit geschlitzten Kappen"""
        L=b.l;d=K[-2][0]-3;w=b.weg;x0,x1=40.,K[-4][0];k=V3(K);R=lambda x:np.interp(x,k[:,0],k[:,1]);J=[x0];q=[(.00,34.),(.30,42.),(.45,48.),(.60,42.),(.80,44.),(1.,44.)]
        while J[-1]<x1-20:J.append(J[-1]+float(np.interp((J[-1]-x0)/(x1-x0),*zip(*q))))
        J=V3(J);J=x0+(J-x0)*(x1-x0)/(J[-1]-x0);p=P();p.add(haut(b,[(0,RM),(24,RM),(28,18.),(41,18.1)],(),30),'edelstahl',.5);p+=s._muffe(b)
        hz=hitze(b,J,.60,8.5,lambda x:np.clip(.22-x/L*.4,.03,1));Q=[b.p(x) for x in J];pt=[];rr=[]
        for i in range(len(J)-1):                                                                              # gerade Schuesse mit Gehrungsstoss
            e=unit(Q[i+1]-Q[i]);l=float(np.linalg.norm(Q[i+1]-Q[i]))
            for x in(1.2,9.,l-9.,l-1.2):pt.append(Q[i]+e*x);rr.append(float(R(J[i]+x/l*(J[i+1]-J[i]))))
        p.add(tube(V3(pt),rr,24,caps=None,exakt=True),'edelstahl',hz)
        for x in J:p.add(raupe(b,x,float(R(x)),.95,schuppe=8.),'edelstahl',.40)
        p.add(haut(b,[(x1-1,float(R(x1))),(d-4,14.4)],(),24),'edelstahl',lambda V:np.clip(.42-(w(V)-x1)/90.,.05,1))
        for z,lo in((-6.,[circle(3.2,6,(23.5*math.cos(a),23.5*math.sin(a))) for a in np.arange(6)*math.pi/3+.3]),(.4,[])):p.add(ext(circle(31,24),0,5.2,.6,[circle(13.8,14)]+lo,bot=False if z>0 else True).xf(b.M(d),b.p(d+z)),'edelstahl',.18)
        for a in np.arange(3)*2*math.pi/3+.3:p+=bolt(6,10,5,washer=False,typ='inbus').xf(b.M(d)@rotm((1,0,0),180),b.p(d-6)+b.M(d)@V3([23.5*math.cos(a),23.5*math.sin(a),0]))
        r=33.5;p.add(haut(b,[(d+5,20),(d+9,r-2),(d+13,r+1.3),(d+38,r+1.3)],(),36),'edelstahl');p.add(haut(b,[(d+36,r),(L-36,r)],(),36,None,80.),'schwarz');p.add(haut(b,[(L-38,r+1.3),(L-11,r+1.3),(L-6,r-1),(L-1,r-7),(L,r-11)],(),36),'edelstahl');p.add(rev([(0,0),(r-11,0)],24).flip().xf(b.M(L),b.p(L)),'edelstahl')
        for x in(d+27,L-22):
            for i in range(6):
                a=360*i/6+30;p.add(blech(b,fillet([(x-3.2,-7),(x+3.2,-7),(x+3.2,7),(x-3.2,7)],3.1,45,True),[],r+1.0,.55,a,1),'plastik');q,n=b.lage(x,a+30,r+1.3);p.add(rev([(2.8,0),(2.1,1.1),(0,1.4)],7).xf(aim(n),q),'stahl')     # Schlitze und Schrauben im Wechsel
        t=s.rohrende['reso2'][0];p.add(haut(t,[(0,12.6),(t.l-3,12.6)],(),24,None,30.,9.),'edelstahl',lambda V:np.clip(t.weg(V)/t.l-.35,0,1)*.6);p+=muendung(t,t.l,12.6,1.6,48,'edelstahl');p.add(raupe(b,L,12.8,.8),'edelstahl',.42)
        x=float(np.interp(.655,[0,1],[x0,x1]));z=float(R(x));p+=lasche(b,x,z,'edelstahl',.25);p+=s._halter('kurz',b,x,z+4,band=False);return p
    def _titan(s,b,K):
        """duennes Titan, gerollte Kegel mit wenigen blau-goldenen Naehten, ovaler Carbontopf mit Titankappen"""
        L=b.l;d=K[-2][0]-4;u=[x for x,_ in K];w=b.weg;J=[u[3]-1,(u[3]+u[4])/2,u[4],(u[4]+u[5])/2,u[5],u[6],u[7],(u[7]*.5+u[8]*.5),u[8]];k=V3(K);R=lambda x:float(np.interp(x,k[:,0],k[:,1]))
        p=P((haut(b,K[:-2]+[(d+6,14.)],J,38),'titan',hitze(b,J,[.98,.96,.94,.90,.88,.84,.80,.78,.82],12.,lambda x:np.clip(.34-x/L*.40,.06,1))));p+=s._muffe(b,'edelstahl');
        for x in J:p.add(raupe(b,x,R(x),.95),'titan',.55)
        n=30;A,B=37.,29.;V=[(d,.42,.50),(d+5,.70,.74),(d+12,.96,.96),(d+15,1.03,1.04),(d+36,1.03,1.04)];p.add(ovalrohr(b,[v[0] for v in V],[A*v[1] for v in V],[B*v[2] for v in V],n),'titan',lambda V_:np.clip(.62-(w(V_)-d)/55.,.10,1));S=np.linspace(d+34,L-36,4);p.add(ovalrohr(b,S,[A]*4,[B]*4,n),'carbon')
        V=[(L-38,1.03,1.04),(L-12,1.03,1.04),(L-6,.96,.95),(L-1.5,.82,.78),(L,.66,.62)];p.add(ovalrohr(b,[v[0] for v in V],[A*v[1] for v in V],[B*v[2] for v in V],n),'titan',lambda V_:np.clip((w(V_)-L+26)/40.,.08,.6))
        o,uu,dd=achsen(b,L);c=b.p(L);a=np.linspace(0,2*np.pi,n,endpoint=False);ra=c+np.cos(a)[:,None]*o*A*.66+np.sin(a)[:,None]*uu*B*.62;ri=c-dd*1.5+np.cos(a)[:,None]*o*15.6+np.sin(a)[:,None]*uu*15.6;g=grid(np.stack([ri,ra],1),True,False);g=g if np.dot(np.cross(g.V[g.T[0,1]]-g.V[g.T[0,0]],g.V[g.T[0,2]]-g.V[g.T[0,0]]),dd)>0 else g.flip();p.add(g,'titan',.5);p+=muendung(b,L+7,16.5,1.6,64,'titan',1.0)
        for x in(d+25,L-25):
            for q in np.arange(8)*45+22.5:
                n_=unit(o*math.cos(rad(q))/A+uu*math.sin(rad(q))/B);e=b.p(x)+o*A*1.03*math.cos(rad(q))+uu*B*1.04*math.sin(rad(q));p.add(rev([(2.5,-.4),(1.8,.95),(0,1.2)],7).xf(aim(n_),e),'alu')
        x=d+92;g=lambda q:ovalrohr(b,[x-9,x-9,x+9,x+9],[A+.2,A+q,A+q,A+.2],[B+.2,B+q,B+q,B+.2],n);p.add(g(1.8),'carbon');o,uu,dd=achsen(b,x);top=b.p(x)+uu*(B+1);p.add(ext(rrect(16,22,3),-2,2,.6,[circle(4,8,(0,2))]).xf(aim(o,uu),top+uu*8),'titan',.3);p+=s._halter('titan',b,x,B+1.6,band=False);return p
    def _gp(s,b,K):
        """Grand-Prix-Birne: langer Diffusor, sehr dicker Bauch (unten aussen flachgedrueckt), steiler Gegenkonus, bleistiftduennes Endrohr, winziger Topf. Geoeltes Stahlblech, von vorn nach hinten angelassen"""
        L=b.l;d=K[-2][0]-3;u=[x for x,_ in K];w=b.weg;J=[u[3],u[4],u[5],u[6],u[7]-6,u[8],u[9],u[10]-4,u[11]];k=V3(K);R=lambda x:float(np.interp(x,k[:,0],k[:,1]))
        mk=hitze(b,J,.70,7.,lambda x:np.clip(.62-x/L*.62,.12,1));q=P((haut(b,K[:-3]+[(u[12],12.4)],J,38,None,40.),'heiss',lambda V:np.clip(mk(V)+.05*np.sin(V[:,1]*.09+V[:,2]*.13)+.04*np.sin(V[:,1]*.23),0,1)))
        for x in J:q.add(raupe(b,x,R(x),.85),'heiss',.70)
        p=platt(q,b,u[5],u[11],50.);p.add(haut(b,[(u[12]-1,12.5),(d+4,12.2)],(),20),'heiss',lambda V:np.clip(.55-(w(V)-u[12])/260.,.2,1));p+=s._muffe(b,'edelstahl')
        p+=s._topf(b,d,L,25.,'alu','gefraest',13.,6);p+=muendung(b,L+20,10.,1.4,70,'edelstahl');p.add(raupe(b,L+.6,10.2,.7),'edelstahl',.3)
        x=(u[7]+u[8])/2;p+=lasche(b,x-34,60.3,'heiss',.4,16,22);p+=lasche(b,x+34,60.3,'heiss',.4,16,22);o,uu,dd=achsen(b,x);z=b.p(x)+uu*(60.3+11)
        p.add(tube([b.p(x-34)+uu*(60.3+11)+o*4,b.p(x+34)+uu*(60.3+11)+o*4],3.2,8),'stahl');p+=s._halter('kurz',b,x,60.3+4,band=False)                                                    # Buegel zwischen den Laschen
        return p
    def _gp130(s,b,K):
        """dieselbe dicke Rennform fuer den 130er: blank gebuerstetes Edelstahlblech mit farbigen Naehten, Topf aus Carbon"""
        return P(*[(g,'edelstahl' if m=='heiss' else 'carbon' if m=='alu' else m,k) for g,m,k in s._gp(b,K).it])
    def _doppel(s,b,K):
        """zwei schlanke verchromte Birnen links und rechts mit kleinen Alutoepfen, vorn ein Verbindungsrohr"""
        p=P();q=s.w['_bruecke'];n=q.l
        for a,h,c in(('doppel','doppel',b),('_links','_links',s.w['_links'])):
            k=s.form(a);L=c.l;d=k[-2][0]-2;u=[x for x,_ in k];w=c.weg
            p.add(haut(c,k[:-2]+[(d+4,13.5)],(),24,None,70.,11.),'chrom',dict(b=lambda V,w=w:np.clip(.36-w(V)/380.,0,1),oel=.18))
            for x,r in((u[6]+2,39.2),(u[7]-2,39.2),(u[8],16.)):p.add(raupe(c,x,r,.9,schuppe=7.),'chrom',dict(b=.55,oel=.5))
            p+=s._topf(c,d,L,26.5,'alu','chrom',14.,0);p+=muendung(c,L+16,12.,1.8,50,'chrom');p.add(rev([(12,0),(17.6,0)],24).flip().xf(c.M(L),c.p(L)),'chrom');p+=schelle(c,13,RM,11,'stahl',90,kopf=a=='doppel');p+=s._halter(h,c,d+60,28.,11,'chrom')
        p.add(haut(q,[(0,16),(n,16)],(),26,None,60.,9.),'chrom',lambda V:np.clip(.45-q.weg(V)/260,0,1));p.add(rev([(16,-15),(18.4,-12),(18.4,12),(16,15)],26).xf(q.M(n*.5),q.p(n*.5)),'chrom',dict(oel=.4))
        for x in(16,n-16):p+=schelle(q,x,16.,11,'chrom',90,kopf=False)
        return p
    def _hoch(s,b,K):
        """hochgelegt: Edelstahlrohr mit Beinschutz, schwarzer Topf hinter gelochtem Alublech"""
        L=b.l;d0=L-370;p=P();J=[L*.16,L*.34,L*.50];p.add(haut(b,[(0,RM),(24,RM),(28,17),(36,16.5),(d0+6,16.5)],J,30),'edelstahl',hitze(b,J,.55,8.,lambda x:np.clip(.40-x/700,0,1)));p+=s._muffe(b)
        for x in J:p.add(raupe(b,x,16.5,.85),'edelstahl',.4)
        p.add(haut(b,[(d0,17),(d0+34,31),(d0+40,33.4),(L-34,33.4),(L-20,31),(L-6,20)],(),40,None,70.),'schwarz');p+=muendung(b,L+12,14.5,2,60,'chrom',1.2);p.add(haut(b,[(L-8,20.5),(L+6,16)],(),30),'schwarz');p.add(rev([(14.6,6),(16,6)],24).flip().xf(b.M(L),b.p(L)),'schwarz')
        for x in(d0+44,L-38):p+=schelle(b,x,33.6,8,'alu',kopf=False)
        a,z=d0+58,L-58;o=fillet([(a,-34),(z,-34),(z,34),(a,34)],[16]*4,26,True);lo=[];n=int((z-a-24)/21);st=(z-a-24)/n
        for j,v in enumerate((-20,0,20)):
            for i in range(n-(j==1)):lo.append(circle(6.2,7,(a+12+(i+.5+(.5 if j==1 else 0))*st,v)))
        p.add(blech(b,o,lo,40.5,1.5,8,6),'alu')                                                                                     # drei versetzte Lochreihen
        for x in(a+10,z-10):
            for w in(-31,47):q,nn=b.lage(x,w,34);p.add(tube([q,q+nn*6.8],4,8,caps=None),'stahl');p+=bolt(5,9,3,washer=False,typ='inbus').xf(aim(nn),q+nn*8.1)
        x0,x1=L*.30,L*.56;o=fillet([(x0,-17),(x1,-17),(x1,17),(x0,17)],[12]*4,30,True);p.add(blech(b,o,[fillet([(x0+14+i*(x1-x0-28)/4+4,-6),(x0+14+(i+1)*(x1-x0-28)/4-4,-6),(x0+14+(i+1)*(x1-x0-28)/4-4,6),(x0+14+i*(x1-x0-28)/4+4,6)],5.5,45,True) for i in range(4)],23.5,1.4,20,5),'alu')      # Schutzblech am Steigrohr (Fahrerbein)
        for x in(x0+12,x1-12):p+=schelle(b,x,21,8,'stahl',200,kopf=False)
        p+=s._halter('hoch',b,d0+70,33.8,14,'schwarz');return p
    def _hochreso(s,b,K):
        """Cross-Birne: steigt gleich hinter dem Flansch neben dem Zylinder hoch, zwei gepresste Halbschalen mit Randnaht, vernickelt; schwarzes Hitzeblech am Bein, ovaler Alutopf"""
        L=b.l;d=K[-2][0]-4;u=[x for x,_ in K];w=b.weg;k=V3(K);R=lambda x:float(np.interp(x,k[:,0],k[:,1]));J=[u[3],u[11]];gr=lambda x:np.clip(.62-x/170.,0,1)
        p=P((haut(b,K[:3]+[(u[3],18.2)],(),30),'heiss',lambda V:np.clip(.75-w(V)/200.,0,1)));p.add(haut(b,[(u[3]-1,18.2)]+K[4:-3]+[(u[12],14)],(),40,None,34.),'gefraest');p.add(haut(b,[(u[12]-1,14),(d+5,13.6)],(),24),'gefraest');p+=s._muffe(b)
        X=np.unique(np.concatenate([np.linspace(u[3]+2,u[11]-2,26),V3(u[4:11])]))                                                                                       # Pressrand der Halbschalen oben und unten
        for sg in(1,-1):
            r=[]
            for x in X:o,uu,_=achsen(b,x);c=b.p(x);z=R(x);r.append([c+uu*sg*(z-1.2)+o*2.0,c+uu*sg*(z+4.6)+o*1.0,c+uu*sg*(z+4.6)-o*1.0,c+uu*sg*(z-1.2)-o*2.0])
            g=grid(V3(r),False,False);o,uu,_=achsen(b,X[3]);t=g.V[g.T];f=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]);m=t.mean(1)-V3([b.p(x) for x in b.weg(t.mean(1))]);g=g if np.sum(np.sum(f*m,1))>0 else g.flip();p.add(g,'gefraest',None)
        for x,r in((u[3],18.4),(u[11],16.5)):p.add(raupe(b,x,r,1.),'heiss',.6)
        a,z=u[5]-24,u[9]+16;n=6;st=(z-a-28)/n;rr=lambda x:np.interp(x,k[:,0],k[:,1])+9.;ol=fillet([(a,-26),(a+90,-40),(z,-40),(z,36),(a+90,36),(a,26)],[14,60,16,16,60,14],26,True);lo=[]
        for i in range(n):c=a+14+(i+.5)*st;hh=float(np.interp(c,[a,a+90],[15,27]));lo.append(fillet([(c-st*.30-7,-hh),(c+st*.30-7,-hh),(c+st*.30+7,hh-3),(c-st*.30+7,hh-3)],5.5,45,True))                        # schraege Langloecher
        p.add(blech(b,ol,lo,rr,1.6,4,7),'schwarz')
        for x in(a+12,(a+z)/2,z-12):
            for win in(-30 if x>a+40 else -14,38 if x>a+40 else 20):r=R(x);q,nn=b.lage(x,win,r-1);p.add(tube([q,q+nn*9.6],4,8,caps=None),'gummi');p+=bolt(5,10,3,washer=False,typ='inbus').xf(aim(nn),q+nn*11.4)
        n=30;A,B=30.,38.;V=[(d,.50,.42),(d+4,.72,.68),(d+10,.95,.95),(d+13,1.03,1.03),(d+30,1.03,1.03)];p.add(ovalrohr(b,[v[0] for v in V],[A*v[1] for v in V],[B*v[2] for v in V],n),'gefraest');p.add(ovalrohr(b,np.linspace(d+28,L-30,3),[A]*3,[B]*3,n),'alu');V=[(L-32,1.03,1.03),(L-10,1.03,1.03),(L-4,.93,.93),(L,.72,.72)];p.add(ovalrohr(b,[v[0] for v in V],[A*v[1] for v in V],[B*v[2] for v in V],n),'plastik')
        o,uu,dd=achsen(b,L);c=b.p(L);t=np.linspace(0,2*np.pi,n,endpoint=False);g=grid(np.stack([c-dd*2+np.cos(t)[:,None]*o*11+np.sin(t)[:,None]*uu*11,c+np.cos(t)[:,None]*o*A*.72+np.sin(t)[:,None]*uu*B*.72],1),True,False);g=g if np.dot(np.cross(g.V[g.T[0,1]]-g.V[g.T[0,0]],g.V[g.T[0,2]]-g.V[g.T[0,0]]),dd)>0 else g.flip();p.add(g,'plastik');p+=muendung(b,L+9,11.5,1.6,60,'edelstahl')
        for x in(d+22,L-21):
            for q in np.arange(8)*45+22.5:n_=unit(o*math.cos(rad(q))/A+uu*math.sin(rad(q))/B);e=b.p(x)+o*A*1.03*math.cos(rad(q))+uu*B*1.03*math.sin(rad(q));p.add(rev([(2.5,-.4),(1.8,.95),(0,1.2)],7).xf(aim(n_),e),'stahl')
        x=d+66;p.add(ovalrohr(b,[x-7,x-7,x+7,x+7],[A+.2,A+1.8,A+1.8,A+.2],[B+.2,B+1.8,B+1.8,B+.2],n),'stahl');p+=s._halter('hochreso',b,x,B+1.6,band=False);return p
    def _kurz(s,b,K):
        """kurzer Bruelltopf: hoert hinter der Raste auf, dicker gebuersteter Mantel, schwarze Kappen, weites offenes Rohr"""
        L=b.l;p=P((haut(b,[(0,RM),(24,RM),(28,18.5),(110,19),(142,29),(154,37),(159,38.4)],(62,110),36),'edelstahl',hitze(b,(62,110),.62,8.,lambda x:np.clip(.42-x/300,0,1))))
        for x in(62,110):p.add(raupe(b,x,18.9,.9),'edelstahl',.42)
        p.add(haut(b,[(155,39.5),(L-26,39.5)],(),44,None,70.),'alu');p.add(haut(b,[(152,38),(155,40.8),(173,40.8)],(),40),'schwarz');p.add(haut(b,[(L-34,40.7),(L-18,40.7),(L-8,36.5),(L-3,30),(L-2,28)],(),40),'schwarz')
        p.add(rev([(23.6,-9),(28,-2)],40).flip().xf(b.M(L),b.p(L)),'schwarz');p+=nieten(b,165,40.7,10,'stahl');p+=nieten(b,L-26,40.7,10,'stahl');p+=muendung(b,L+16,23.4,2.0,80,'edelstahl',1.8);p.add(raupe(b,L-7,23.6,.8),'edelstahl',.4)
        for x in(L*.54,L*.70):p.add(rev([(39.2,-3.6),(40.7,-2),(40.7,2),(39.2,3.6)],42).xf(b.M(x),b.p(x)),'alu')                                       # gerollte Sicken
        p+=s._muffe(b);p+=s._halter('kurz',b,L*.79,39.8,14,'schwarz');return p
    def _flammen(s,b,K):
        """offenes Trichterrohr, von beiden Enden angelaufen, Zuendkerze mit rotem Kabel"""
        L=b.l;w=b.weg;p=P((haut(b,[(0,RM),(24,RM),(28,19),(70,19.5),(L*.62,22),(L-60,30),(L-6,34),(L,34)],(),36,None,26.,6.),'heiss',lambda V:np.clip(np.maximum(.72-w(V)/(L*.5),1.0-(L-w(V))/(L*.42)),0,1)));p+=s._muffe(b)
        M,o=b.M(L),b.p(L);p.add(rev([(32,-3),(33.6,1.6),(35.4,1.4),(35.8,-1.5),(34,-4)],40).flip().xf(M,o),'heiss',.9);p.add(haut(b,[(L-150,22.5),(L-60,28.4),(L-1,32.4)],(),34).flip(),'heiss',.55);p.add(rev([(0,-150),(22.6,-150)],26).flip().xf(M,o),'schwarz')
        for x in(70,L*.62):p.add(raupe(b,x,float(np.interp(x,[70,L*.62],[19.5,22])),1.1),'heiss',.5)
        q,nn=b.lage(L-92,62,26);p.add(lathe([(0,-4),(12,-4),(12,5),(9.5,7)],20,.8).xf(aim(nn),q),'stahl');p.add(hexa(20.8,10).xf(aim(nn),q+nn*7),'stahl');p.add(rev([(6.4,17),(6.2,23),(5.2,25),(5.2,34),(8.6,35),(9.4,38),(9.4,58),(7.5,61),(0,61)],14).xf(aim(nn),q),'keramik');p.add(rev([(7.4,33),(9.8,34),(9.8,60),(7,63),(0,63)],14).xf(aim(nn),q),'rot')
        h=s.halter('_spule',b,L*.55,21.3) if s.halter else None
        if isinstance(h,tuple):p+=h[0];e,ed=h[1],h[2];z=q+nn*62;p.add(tube(spline([z,z+nn*22,(z*.5+e*.5)+[14 if q[0]>0 else -14,0,42],e+ed*26,e],22),3.4,7,caps=None),'rot')
        p+=s._halter('flammen',b,L*.55,float(np.interp(L*.55,[70,L*.62],[19.5,22]))+.4,14,'schwarz');return p
