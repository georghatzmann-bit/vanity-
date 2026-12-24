#!/usr/bin/env python3
"""Kruemmer und Auspuffe fuer ALLE Mopeds (Schaustuecke). Masse in mm, x rechts, y vorn, z oben.
Vertrag: jeder Kruemmer endet, jeder Auspuff beginnt genau am Punkt "flansch"; dort ist der Aussendurchmesser immer gleich (Kruemmerbund 18.6,
Auspuffmuffe 20.6). Darum passt alles zu allem.
  plan=Abgas(kruemmerpunkte,{variante:[punkte ab flansch]},halter)     halter(variante,bahn,klemme) -> P   (Aufhaengung am Rahmen, darf None sein)
  plan.kruemmer('titan') -> P      plan.auspuff('hoch') -> P      plan.ende['hoch'] -> (Punkt, Richtung) fuer fx_exhaust"""
from moped_lib import *
from scipy.spatial import cKDTree
KRUEMMER=('stock','sport','renn','titan','hitzeband');AUSPUFF=('stock','sport','resonanz','doppel','hoch','kurz','titan','flammen')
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
        for k in(-1,1):p.add(ext(rrect(w,11,2.5),-1.1,1.1,.5).xf(aim(t,n),q+n*5.4+t*k*3.6),m)
        p+=bolt(5,8.5,4,washer=False).xf(aim(t),q+n*6.6+t*4.8);p+=bolt(5,8.5,4,washer=False,typ='mutter').xf(aim(-t),q+n*6.6-t*4.8);p.add(tube([q+n*6.6-t*5,q+n*6.6+t*5],2.4,8),'stahl')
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
    for i in range(n):a=2*math.pi*(i+.5)/n;p.add(rev([(R,0),(R*.86,.7),(R*.45,1.15),(0,1.25)],10).xf(M@aim((math.cos(a),math.sin(a),0)),o+M@V3([r*math.cos(a),r*math.sin(a),0])),m)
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
class Abgas:
    def __init__(s,krm,wege,halter=None,port=None,kr=14.):s.kr=kr;s.k=Bahn(krm,glatt=15);s.w={k:Bahn(v) for k,v in wege.items() if v is not None};s.halter=halter;s.port=V3(krm[0]) if port is None else V3(port);s.flansch=s.k.c[-1];s.fd=s.k.d(s.k.l-2);s.ende={k:(b.p(b.l),b.d(b.l-2)) for k,b in s.w.items()}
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
    def _halter(s,art,b,x,r,w=13,m='chrom'):
        p=schelle(b,x,r,w,m);h=s.halter(art,b,x,r) if s.halter else None;return p+h if h is not None else p
    def zigarre(s,b,k=1.,klemme=True,halter='stock'):
        """verchromter Serientopf, Laenge nach der Bahn: schlanker Anlauf, Ringnaht bei 37 %, Trennstelle mit Sickenschelle bei 71 %, abgesetztes Endstueck mit rundem Boden.
        Braune Raender (Oelkohle) an Muffe, Naht, Schelle und Boden ueber die Maske oel"""
        L=b.l;p=P();f=lambda x:x/893.*L;xn,xs=f(333.),f(633.);w=b.weg
        rand=lambda q,br:np.exp(-(np.abs(q)/br)**1.6)
        def oel(V,N):
            x=w(V);u=N[:,2];kr=.55+.45*np.sin(V[:,0]*.23+V[:,1]*.11)*np.sin(V[:,2]*.19+V[:,1]*.07);return np.clip(np.maximum.reduce([.62*rand(x-24,9.),.34*rand(x-xn,4.5),.60*rand(x-xs,10.),.66*rand(np.maximum(L-2-x,0),9.),.10+.12*np.clip(-u,0,1)])*(.75+.5*kr),0,.8)
        hit=lambda V:np.clip(.30-w(V)/150.,0,1)
        d=lambda x,q:[(x+e,q(x+e)) for e in(-22,-14,-9,-5)]
        g=lambda x:float(np.interp(x,[31,46,f(110),f(194),f(300),f(329)],[17.4,16.9,20.4,25.8*k,33.2*k,34.5*k]));h=lambda x:float(np.interp(x,[f(337),f(400),f(480),f(560),xs],[34.9*k,36.2*k,37.1*k,37.3*k,37.0*k]))
        pr=[(0,RM),(22,RM),(24.6,RM-.7),(26.4,RM-2),(28,18.0),(31,17.4),(38,17.0),(46,16.9)]+[(x,g(x)) for x in(f(78),f(110),f(150),f(194),f(235),f(270),f(300),xn-11,xn-7,xn-4)]+[(xn-2.6,34.5*k),(xn-2.0,35.4*k),(xn-1.0,35.75*k),(xn+1.0,35.75*k),(xn+2.0,35.4*k),(xn+2.6,34.9*k)]+[(x,h(x)) for x in(xn+5,xn+9,xn+14,f(400),f(480),f(560))]+d(xs,h)+[(xs-1,h(xs))]
        p.add(rohr(b,pr,46,24,None),'chrom',dict(b=hit,oel=oel));p.add(rev([(RB-1.6,0),(RM-.5,-.6),(RM,0)],34).xf(b.M(0),b.p(0)),'heiss',dict(b=.42,oel=.7))
        e=lambda x:float(np.interp(x,[xs,L],[36.0*k,34.3*k]));R=16.*k;q=[(L-R+R*math.sin(t),e(L-R)-R+R*math.cos(t)) for t in np.linspace(0,math.pi/2*.94,8)]
        p.add(rohr(b,[(xs-1,36.0*k),(xs+5,e(xs+5)),(xs+10,e(xs+10)),(xs+18,e(xs+18)),(f(760),e(f(760))),(L-R-14,e(L-R-14))]+q,46,30,None),'chrom',dict(oel=oel))        # Endstueck
        M,o=b.M(L),b.p(L);rb=q[-1][1];hb=q[-1][0]-L;p.add(rev([(9.6,-7.5),(10.2,-6.4),(12.0,-5.6),(15.,-4.6),(17.2*k,-1.6),(rb-1.5,hb+.3),(rb,hb)],40).flip().xf(M,o),'chrom',dict(oel=lambda V,N:np.clip(.85-np.linalg.norm((V-o)@M[:,:2],axis=1)/30.,.3,.75)))      # Boden mit zurueckgesetztem, engem Auslass
        p.add(rev([(9.6,-60),(9.6,-7.5)],30).flip().xf(M,o),'heiss',dict(b=.5,oel=.9));p.add(rev([(0,-60),(9.6,-60)],24).flip().xf(M,o),'gummi')
        if klemme:p+=schelle(b,13,RM,11,'stahl',90)
        p+=s._sicke(halter,b,xs,37.4*k);return p
    def _sicke(s,art,b,x,r):
        """Schelle mit zwei Sicken und Blechlappen nach oben, Mutter M8 (Serie)"""
        p=P((rev(fillet([(r-.8,-9.5),(r+1.5,-9.5),(r+1.7,-6.6),(r+3.4,-4.2),(r+1.7,-1.8),(r+1.7,1.8),(r+3.4,4.2),(r+1.7,6.6),(r+1.5,9.5),(r-.8,9.5)],[0,.7,1.5,1.5,1.5,1.5,1.5,1.5,.7,0],24),52).xf(b.M(x),b.p(x)),'chrom',dict(oel=.28)));q,n=b.lage(x,90,r);d=b.d(x);t=unit(np.cross(d,n))
        for k in(-1,1):p.add(ext(fillet([(-9.5,-1.5),(9.5,-1.5),(12.5,9),(12.5,31),(-12.5,31),(-12.5,9)],[1,1,8,3,3,8],16,True),1.9,3.7,.7,k=2).xf(aim(t*k,n),q),'chrom',dict(oel=.2))
        p+=bolt(8,13,6.2,typ='mutter',ueber=4).xf(aim(t),q+n*17+t*3.7);p+=bolt(8,13,5.2).xf(aim(-t),q+n*17-t*3.7);h=s.halter(art,b,x,r) if s.halter else None;return p+h if h is not None else p
    def auspuff(s,art='stock'):
        b=s.w[art];L=b.l;p=P();muffe=lambda m,c=0:schelle(b,13,RM,12,m,90)
        if art=='stock':return s.zigarre(b)
        if art=='doppel':
            p=s.zigarre(b,.88);l=s.w['_links'];q=s.w['_bruecke'];p+=s.zigarre(l,.88,True,'_links');n=q.l;p.add(rohr(q,[(0,16),(n,16)],26,9),'chrom',lambda V:np.clip(.45-q.weg(V)/260,0,1))
            for x,r in((22,16.0),(n-22,16.0)):p+=schelle(q,x,r,11,'chrom',90)
            for x in(n*.5,):p.add(naht(q,x,16,.8),'chrom');p.add(lathe([(16,-15),(18.4,-12),(18.4,12),(16,15)],32,1).xf(q.M(x),q.p(x)),'chrom')
            return p
        if art=='sport':                                                      # schwarzer Kegel, gebuerstete Tuete
            p.add(rohr(b,[(0,RM),(24,RM),(30,18.5),(60,18.5),(150,27),(230,38),(236,40),(L-240,41.5),(L-234,40)],36,16),'schwarz');p.add(rohr(b,[(L-238,40.4),(L-235,42),(L-38,42),(L-16,40),(L-6,34),(L-2,24)],40,16,None),'alu');p+=muffe('alu')
            p+=muendung(b,L+10,20,2.4,60,'chrom',1.5);p.add(rev([(19,-2),(25,-1.5),(30,-2)],36).flip().xf(b.M(L),b.p(L)),'chrom')
            for x,r in((232,40.2),(L-240,42.2),(L-22,40.6)):p+=schelle(b,x,r,7,'alu',kopf=False)
            p+=nieten(b,L-229,42,16);p+=s._halter(art,b,L-330,42,14,'schwarz');p.add(schrift(b,L-138,6,42,'ZWEITAKT',19),'schwarz')
        elif art in('resonanz','titan'):
            t=art=='titan';m='titan' if t else 'heiss';d0=L-(240 if t else 255);B=52. if t else 49.5;u=lambda x:40+(x/590.)*(d0-40-18)             # Birne: Diffusor - Bauch - Gegenkegel - Stinger
            K=[(0,RM),(24,RM),(28,18),(40,18),(u(80),24),(u(160),36),(u(235),46),(u(280),B),(u(350),B),(u(395),B*.94),(u(455),B*.62),(u(505),15.5),(u(512),14.5),(d0+4,14.5)]
            if t:                                                              # gewickelte Birne: viele Schuesse
                x0,x1=40,u(505);n=17;J=[x0+(x1-x0)*i/n for i in range(n+1)];R=lambda x:np.interp(x,[q[0] for q in K],[q[1] for q in K]);S=J
                def hz(V):x=b.weg(V);d=np.min(np.abs(x[:,None]-V3(J)[None]),1);return np.clip(np.maximum(.20*np.clip(1-x/L*1.1,0,1)+.09,(.90-.42*x/L)*np.exp(-(d/9.)**2)),0,1)
                p.add(rohr(b,K[:4]+[(43,18.2)],34,12),m,.5);p.add(segmente(b,S,lambda x:float(R(x)),44,1.8),m,hz);p.add(rohr(b,[(x1-3,15.6),(u(512),14.5),(d0+4,14.5)],28,10),m,.38)
                for x in J:p.add(naht(b,x,float(R(x)),.95,3.1),m,.6)
            else:
                p.add(rohr(b,K,40,12),m,lambda V:np.clip(.74-b.weg(V)/(L*.80),0,1)**1.1)
                for x,r in K[4:12]:p.add(naht(b,x,r,.95),m,.42)
                p.add(naht(b,40,18,.9),m,.5)
            # Endtopf
            R=33. if t else 29.5;e=L-d0;p.add(rohr(b,[(d0,14.5),(d0+8,22),(d0+18,R-.5),(d0+22,R+1.2),(d0+30,R+1.2)],36,8,None),'alu');p.add(rohr(b,[(d0+26,R),(L-30,R)],44,14,None),'carbon' if t else 'alu');p.add(rohr(b,[(L-34,R+1.2),(L-24,R+1.2),(L-12,R-3),(L-3,R-12)],36,8,None),'alu')
            p+=nieten(b,d0+26,R+1.2,14 if t else 10);p+=nieten(b,L-29,R+1.2,14 if t else 10);p+=muendung(b,L+4,R*.52,1.8,56,m if not t else 'titan',1.2);p.add(rev([(R*.5,-4),(R*.8,-5.5),(R*.9,-9)],36).flip().xf(b.M(L),b.p(L)),'alu')
            p.add(schrift(b,d0+(150 if t else 158),4,R,'ZWEITAKT',15 if t else 12.5,.5),'dekorw' if t else 'schwarz')
            p+=s._halter(art,b,d0+(70 if t else 60),R+.3,14,'schwarz');q,nn=b.lage(u(300),70,B);p.add(ext(rrect(18,26,4),-1.5,1.5,.6,[circle(4,14,(0,6))]).xf(aim(b.d(u(300)),nn),q+nn*7),m,.3)
        elif art=='hoch':                                                     # hochgelegt mit gelochtem Hitzeschutz
            d0=L-370;p.add(rohr(b,[(0,RM),(24,RM),(28,17),(36,16.5),(d0+6,16.5)],30,9),'edelstahl',lambda V:np.clip(.40-b.weg(V)/700,0,1));p+=muffe('stahl')
            for x in(L*.16,L*.34,L*.50):p.add(naht(b,x,16.5,.85),'edelstahl',.3)
            p.add(rohr(b,[(d0,17),(d0+34,31),(d0+40,33.4),(L-34,33.4),(L-20,31),(L-6,20)],40,16),'schwarz');p+=muendung(b,L+12,14.5,2,60,'chrom',1.2);p.add(rohr(b,[(L-8,20.5),(L+6,16)],30,6,None),'schwarz')
            for x in(d0+42,L-36):p+=schelle(b,x,33.6,8,'alu',kopf=False)
            a,z=d0+58,L-58;o=fillet([(a,-34),(z,-34),(z,34),(a,34)],[16,16,16,16],16,True);n=7;st=(z-a-36)/n;lo=[fillet([(a+18+i*st+5,-20),(a+18+(i+1)*st-5,-20),(a+18+(i+1)*st-5,20),(a+18+i*st+5,20)],6,22,True) for i in range(n)];p.add(blech(b,o,lo,40.5,1.5,8),'alu')
            for x in(a+10,z-10):
                for w in(-31,47):q,nn=b.lage(x,w,34);p.add(tube([q,q+nn*6.8],4,12),'stahl');p+=bolt(5,9,3,washer=False,typ='inbus').xf(aim(nn),q+nn*8.1)
            # Schutzblech am Steigrohr (Fahrerbein)
            x0,x1=L*.30,L*.56;m2=(x0+x1)/2;o=fillet([(x0,-17),(x1,-17),(x1,17),(x0,17)],[12]*4,16,True);p.add(blech(b,o,[fillet([(x0+14+i*(x1-x0-28)/4+4,-6),(x0+14+(i+1)*(x1-x0-28)/4-4,-6),(x0+14+(i+1)*(x1-x0-28)/4-4,6),(x0+14+i*(x1-x0-28)/4+4,6)],5.5,22,True) for i in range(4)],23.5,1.4,20,7),'alu')
            for x in(x0+12,x1-12):p+=schelle(b,x,21,8,'stahl',200)
            p+=s._halter(art,b,d0+70,33.8,14,'schwarz')
        elif art=='kurz':                                                     # kurzer Bruelltopf
            p.add(rohr(b,[(0,RM),(24,RM),(28,18.5),(58,19),(88,30),(98,38.5),(104,40)],36,10),'edelstahl',lambda V:np.clip(.42-b.weg(V)/240,0,1));p.add(naht(b,60,19,.9),'edelstahl',.3);p.add(rohr(b,[(100,41.5),(L-26,41.5)],46,14,None),'alu');p.add(rohr(b,[(L-30,42.6),(L-20,42.6),(L-8,38),(L-4,30)],44,8,None),'schwarz');p.add(rev([(19,0),(31,-5)],40).flip().xf(b.M(L),b.p(L)),'schwarz')
            p.add(rohr(b,[(97,40),(100,42.8),(116,42.8)],44,8,None),'schwarz');p+=nieten(b,110,42.7,18);p+=nieten(b,L-25,42.6,18);p+=muendung(b,L+16,20,2.2,70,'edelstahl',1.8)
            p.add(blech(b,rrect(74,24,4)+[L*.53,0],[],41.4,1.1,0),'schwarz');p.add(schrift(b,L*.53,0,42.4,'BRÜLL 51',12.5,.6),'dekorw');p+=muffe('stahl');p+=s._halter(art,b,L*.72,41.8,14,'schwarz')
        elif art=='flammen':                                                  # offenes Rohr mit Zuendkerze
            p.add(rohr(b,[(0,RM),(24,RM),(28,19),(70,19.5),(L*.62,22),(L-60,30),(L-6,34),(L,34)],36,11,None),'heiss',lambda V:np.clip(np.maximum(.72-b.weg(V)/(L*.5),1.0-(L-b.weg(V))/(L*.42)),0,1));p+=muffe('stahl')
            M,o=b.M(L),b.p(L);p.add(rev([(32,-3),(33.6,1.6),(35.4,1.4),(35.8,-1.5),(34,-4)],40).flip().xf(M,o),'heiss',.9);i=rohr(b,[(L-150,22.5),(L-60,28.4),(L-1,32.4)],34,12,None).flip();p.add(i,'heiss',.55);p.add(rev([(0,-150),(22.6,-150)],26).flip().xf(M,o),'schwarz')
            for x in(70,L*.62):p.add(naht(b,x,float(np.interp(x,[70,L*.62],[19.5,22])),1.0),'heiss',.5)
            q,nn=b.lage(L-92,62,26);p.add(lathe([(0,-4),(12,-4),(12,5),(9.5,7)],24,.8).xf(aim(nn),q),'stahl');p.add(hexa(20.8,10).xf(aim(nn),q+nn*7),'stahl');p.add(lathe([(6.4,17),(6.2,23),(5.2,25),(5.2,34),(8.6,35),(9.4,38),(9.4,58),(7.5,61),(0,61)],20,.8).xf(aim(nn),q),'keramik');p.add(lathe([(7.4,33),(9.8,34),(9.8,60),(7,63),(0,63)],20,1).xf(aim(nn),q),'rot')
            kl=b.p(L*.55);h=s.halter('_spule',b,L*.55,21.3) if s.halter else None
            if isinstance(h,tuple):p+=h[0];e,ed=h[1],h[2];z=q+nn*62;p.add(tube(spline([z,z+nn*22,(z*.5+e*.5)+[14,0,42],e+ed*26,e],36),3.4,8,caps=None),'rot')
            p+=s._halter(art,b,L*.55,float(np.interp(L*.55,[70,L*.62],[19.5,22]))+.4,14,'schwarz')
        return p
