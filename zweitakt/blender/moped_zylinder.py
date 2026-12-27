#!/usr/bin/env python3
"""Zylinder und Koepfe der Simson-Mopeds. Zylinderbezug: x rechts, v vorn (Auslass), w entlang der Zylinderachse; cylinder() liefert Fahrzeuglage (30 Grad geneigt, Ursprung Kurbelwelle).
  Faecher-Familie (alles unter 130 cm3): 'stock' 50, '60' 60/63, '70' 70-85, '90', '125' 110/120  ·  '130': eckiger Alu-Zylinder mit gefraestem, eloxiertem Kopf
Die Kerze sitzt bei allen gleich (KERZE): so passt das eine Zuendkabel im Rahmen immer. Wird von moped_lib.py eingebunden (nicht einzeln importieren)."""
from moped_kit import *
from moped_lib import ZF,AUSLASS,cached,mt,zy,zp,fluche,rundum
# n Zylinderrippen ab Hoehe w0 im Abstand st, halbe Breite wx / Tiefe wv, Dicke dz | Faecher: halbe Breite fx, Hoehe fh, halbe Tiefe fv, Lagen je Seite m, Dicke df | Werkstoff
KZ={'stock':dict(n=5,w0=104.,st=10.4,wx=51.,wv=43.,dz=2.4,fx=70.,fh=52.,fv=42.,m=5,df=2.3,mat='rippen',alt=1.),
    '60':dict(n=6,w0=101.5,st=9.1,wx=55.,wv=46.,dz=2.2,fx=79.,fh=61.,fv=45.,m=6,df=2.3,mat='motor',alt=.35),
    '70':dict(n=6,w0=101.5,st=9.1,wx=60.,wv=49.,dz=2.2,fx=86.,fh=66.,fv=48.,m=6,df=2.3,mat='motor',alt=.2),
    '90':dict(n=7,w0=98.,st=8.2,wx=65.,wv=52.,dz=2.,fx=93.,fh=69.,fv=54.,m=7,df=2.2,mat=mt('gussalu','motor'),alt=0.),
    '125':dict(n=7,w0=98.,st=8.2,wx=69.,wv=54.,dz=2.,fx=101.,fh=70.,fv=56.,m=8,df=2.2,mat=mt('gussalu','motor'),alt=0.)}
KERZE=171.                                   # Dichtsitz der Zuendkerze ueber der Kurbelwelle, fuer alle Groessen gleich
KROST=mt('grauguss','heiss')
# ================================================================ duenne Rippen mit runder Kante, sparsam: zwei Streifen je Kante, eigene Normalen
def lamelle(o,t,M=None,p0=(0,0,0),loecher=(),step=19.,wurzel=0.,rund=None,fuss=None):
    """Blechrippe in der Ebene (a,b), Dicke t entlang c. Kante rund (Normalen laufen von der Flaeche zur Seite). wurzel = Zugabe zur halben Dicke bei b=fuss, laeuft bis zur Spitze auf 0 (Gussschraege)"""
    o=ccw(o);H=[ccw(q) for q in loecher];e=min(t*.42,1.) if rund is None else rund;b1=o[:,1].max();b0=o[:,1].min() if fuss is None else fuss;dick=lambda q:t/2+wurzel*np.clip((b1-q[:,1])/max(b1-b0,1e-6),0,1.2);gs=[]
    fl=fluche(inset(o,e),0,[inset(q,-e) for q in H],step);V=fl.V;d=dick(V)
    for s in(1,-1):
        T=fl.T if s>0 else fl.T[:,::-1];gs.append(Geo(np.c_[V[:,:2],s*d],T,None,np.broadcast_to(V3([0,0,float(s)]),(len(T),3,3)).copy()))
    n=len(o);i=np.arange(n);j=(i+1)%n;tg=np.roll(o,-1,0)-np.roll(o,1,0);tg/=np.linalg.norm(tg,axis=1,keepdims=True)+1e-12;nn=np.c_[tg[:,1],-tg[:,0],np.zeros(n)];r=inset(o,e)
    for s in(1,-1):
        W=np.concatenate([np.c_[o,np.zeros(n)],np.c_[r,s*dick(r)]]);N=np.concatenate([nn,np.tile(V3([[0,0,float(s)]]),(n,1))]);T=np.concatenate([np.stack([i,j,j+n],1),np.stack([i,j+n,i+n],1)]);T=T if s>0 else T[:,::-1];gs.append(Geo(W,T,None,N[T]))
    for q in H:                                                                    # Loch: nur eine Wand
        q=inset(q,-e);n=len(q);i=np.arange(n);j=(i+1)%n;d=dick(q);W=np.concatenate([np.c_[q,-d],np.c_[q,d]]);gs.append(Geo(W,np.concatenate([np.stack([i,j+n,j],1),np.stack([i,i+n,j+n],1)])))
    g=join(gs);return g if M is None else g.xf(M,p0)
def schale(Q,t,e=1.):
    """gebogenes Blech aus Mittelflaeche Q (nu,nv,3), Dicke t, Kante rund. Oberseite = du x dv"""
    du=np.gradient(Q,axis=0);dv=np.gradient(Q,axis=1);N=np.cross(du,dv);N/=np.linalg.norm(N,axis=2,keepdims=True)+1e-12;nu,nv=Q.shape[:2];gs=[]
    ix=[(i,0) for i in range(nu)]+[(nu-1,j) for j in range(1,nv)]+[(i,nv-1) for i in range(nu-2,-1,-1)]+[(0,j) for j in range(nv-2,0,-1)];I=V3(ix);R=Q[I[:,0],I[:,1]];NR=N[I[:,0],I[:,1]];tg=np.roll(R,-1,0)-np.roll(R,1,0);tg/=np.linalg.norm(tg,axis=1,keepdims=True)+1e-12;aus=np.cross(tg,NR);aus/=np.linalg.norm(aus,axis=1,keepdims=True)+1e-12;P0=Q.copy();P0[I[:,0],I[:,1]]-=aus*e
    for s in(1,-1):
        g=grid(P0+N*s*t/2);W=(P0+N*s*t/2).reshape(-1,3);a=np.arange(nu*nv).reshape(nu,nv);T=np.concatenate([np.stack([a[:-1,:-1],a[1:,:-1],a[1:,1:]],2).reshape(-1,3),np.stack([a[:-1,:-1],a[1:,1:],a[:-1,1:]],2).reshape(-1,3)]);T=T if s>0 else T[:,::-1];gs.append(Geo(W,T,None,(N*s).reshape(-1,3)[T]))
        n=len(I);i=np.arange(n);j=(i+1)%n;W=np.concatenate([R,P0[I[:,0],I[:,1]]+NR*s*t/2]);NN=np.concatenate([aus,NR*s]);T=np.concatenate([np.stack([i,j,j+n],1),np.stack([i,j+n,i+n],1)]);T=T if s>0 else T[:,::-1];gs.append(Geo(W,T,None,NN[T]))
    return join(gs)
FL_=lambda x,phi:(np.stack([V3([0,1.,0]),V3([math.sin(phi),0,math.cos(phi)]),V3([math.cos(phi),0,-math.sin(phi)])],1),x)     # Ebene einer Faecherrippe: a = v, b = schraeg hoch, c = Normale
def nut(sw=11.5,k=6.,d=7.,ueber=3.5):
    """sparsame Sechskantmutter mit Bolzenende (rund 40 Dreiecke), Zustand wie bolt()"""
    a=np.arange(6)*math.pi/3;o=np.stack([np.cos(a),np.sin(a)],1)*sw/2/math.cos(math.pi/6);p=P((ext(o,0,k,.7,k=1,bot=False),'schraube',.12),(rev([(d*.5,k-.2),(d*.5,k+ueber-1),(d*.36,k+ueber),(0,k+ueber)],-8),'schraube',.3));_nr[0]+=1;return p.xf(rotm((0,0,1),_nr[0]*37.5))
_nr=[0]
# ================================================================ Faecherkopf
def faecherkopf(K,w):
    """Kopf wie beim Serienguss: gewoelbte Grundplatte, deren Raender als unterste Lage hochlaufen, darauf strahlenfoermig geneigte Rippen. w = Oberkante der Grundplatte"""
    from shapely.geometry import Polygon,box
    p=P();m=K['m'];fx,fh,fv=K['fx'],K['fh'],K['fv'];xr=lambda i:3.6+7.4*(i-1)*fv/45.*.98;wi=lambda i:rad([0,4,15,25.5,35.5,45,53,59][i]*(1 if m<=6 else .93));huelle=lambda x,b:(abs(x)/fx)**4+(max(b,0)/fh)**4;mat=K['mat'];r=np.random.default_rng(int(fx))
    for i in range(1,m):
        phi=wi(i);x0=xr(i);b=20.
        while huelle(x0+b*math.sin(phi),b*math.cos(phi))<1 and b<140:b+=.5
        q=(i-1)/(m-2.);vf=fv*(1-.06*(x0/45.)**2);R=15.+13*q;ec=b*(.86+.02*q)                         # Mitte: Vorderkante senkrecht, runde Ecke, Oberkante steigt zur Mitte; aussen eine einzige weiche Rundung
        h=[(vf-1.,-3),(vf+2.,b*.20),(vf+3.4-q,b*.46),(vf+1.6-3.5*q,ec),(vf*.12,b*(1.03-.01*q))];g=Polygon(fillet(h+[(-a_,b_) for a_,b_ in h[-2::-1]],[0,50,50,R,30,R,50,50,0],17 if i<3 else 20,True))
        if x0<17:                                                                              # Mitte frei fuer Kerze und Stecker, hinten laeuft der Stecker hinaus
            g=g.difference(box(-18.,8. if i>1 else 6.,18.,300))
            if i==1:g=g.difference(box(-60,b*.52,18.,300))
        for s in(1,-1):
            M,x=FL_(s*x0,s*phi)
            for h in(g.geoms if hasattr(g,'geoms') else [g]):
                if h.area<90:continue
                c=V3(h.buffer(-1.,quad_segs=2).buffer(1.,quad_segs=2).simplify(.12).exterior.coords)[:-1];p.add(lamelle(c,K['df'],M,(x+r.uniform(-.25,.25),0,w),wurzel=.55,fuss=0,step=21.),mat)
    # Grundplatte und unterste Lage in einem Zug: Querschnitt flach, dann Bogen, dann schraeg nach aussen
    e=fx/82.;q=spline([(0,0),(30*e,.3),(46*e,2.),(60*e,7.),(71*e,15.),(78*e,24.),(82*e,34.*fh/61.)],11);q[0]=(0,0);le=np.r_[0,np.cumsum(np.linalg.norm(np.diff(q,axis=0),axis=1))];t=le/le[-1];vf=(fv+1.8)*(1-.05*t)*(1-.90*np.clip((t-.42)/.58,0,1)**3.)**(1/2.2)
    q=np.concatenate([q[:0:-1]*[-1,1],q]);vf=np.r_[vf[:0:-1],vf];k=V3([-1,-.6,0,.6,1.]);Q=np.stack([np.stack([np.full(5,a),k*f,np.full(5,w-1.3+z)],1) for (a,z),f in zip(q,vf)]);p.add(schale(Q,2.8),mat)
    # Brennraumkuppel: Bund zum Zylinder, bearbeiteter Kerzensitz
    p.add(rev([(35,w-6.5),(35,w-2)],28).xf(t=(0,-1,0)),mat);p.add(rev([(24,w-1),(19.5,w+2.5),(16.5,KERZE-3.4),(15.6,KERZE-2.4),(14.4,KERZE-2.4)],24),mat);p.add(rev([(14.4,KERZE-2.4),(13.8,KERZE-3.),(0,KERZE-3.)],24),FRAES_)
    st=[(sx*26.,sv*26.) for sx in(1,-1) for sv in(1,-1)]+([(sx*36.,0.) for sx in(1,-1)] if m>=8 else [])
    for a,b in st:p.add(rev([(8.,w-1),(7.,w+3.2),(0,w+3.2)],12).xf(t=(a,b,0)),mat);p+=nut().xf(t=(a,b,w+3.2))
    return p
FRAES_=mt('gefraest','alu')
def _stutzen(mat,fv,rg=19.5,v1=66.,lang=True):
    """Auslass: Gusskegel, Aussengewinde, Bund; davor die Ueberwurfmutter des Kruemmers. Achse = +v"""
    ax_,av,aw=AUSLASS;M=aim((0,1,0),(0,0,1));p=P();g=[(rg+8.,fv-19),(rg+6.,fv-8),(rg+2.4,fv-1.),(rg-1.,fv+.8)];v=fv+.8
    while v<59.:g+=[(rg,v+1.2),(rg-1.1,v+2.2)];v+=2.2
    p.add(rev(g,-24).xf(M,(ax_,0,aw)),mat,.12);return p
def mutter():
    """Ueberwurfmutter: 46 breit, Hakenschluesselnuten, verrostet (Fahrzeuglage)"""
    p=P();c=zp(AUSLASS[0],AUSLASS[1]-6,AUSLASS[2]);q=[]
    for i in range(6):
        for d,r in((0,23.2),(20,23.2),(40,23.2),(43,20.8),(56,20.8)):a=rad(i*60+d);q.append((r*math.cos(a),r*math.sin(a)))
    M=aim(ZF[:,1]);p.add(ext(V3(q),0,17,1.5,k=1,bot=False).xf(M,c),KROST,.15);p.add(rev([(19.,-1.4),(24.,-1.4),(24.8,-.6),(24.8,.8),(23,1.6)],30).xf(M,c),KROST,.1);p.add(rev([(20.4,16.5),(20.4,18.4),(18.8,20),(15.2,20),(14.6,18.4),(14.6,8)],28).xf(M,c),KROST,.3);return p
def einlass(mat,fv,gross=None):
    """Einlasskanal nach hinten mit Flansch bei v -66 (dort sitzt der Ansaugstutzen)"""
    p=P();p.add(ext(rrect(44,24,8,30),0,64.-fv+16,1.,k=1,bot=False).xf(aim((0,-1,0),(0,0,1)),(0,-fv+16,116)),mat);fo=fillet([(-30,-9),(-20,-15),(20,-15),(30,-9),(30,9),(20,15),(-20,15),(-30,9)],4,24,True) if not gross else superell(38,21,2.3,26);M=aim((0,-1,0),(0,0,1))
    p.add(ext(inset(ccw(fo),.5),60.2,61.4,0,k=1,bot=False).xf(M,(0,0,116)),'gummi');p.add(ext(fo,61.4,67.6,1.,k=1).xf(M,(0,0,116)),mat)
    for s in(1,-1):p+=nut(10,5,6).xf(M,(s*24,-67.6,116))
    return p
def zuendkerze():
    """Kerze mit schwarzem Winkelstecker, Ursprung am Dichtsitz"""
    p=P();p.add(rev([(10,-2.4),(10,.6),(9,1)],16),'stahl');p.add(hexa(20.8,10,1.2).xf(t=(0,0,1)),'stahl');p.add(rev([(7.2,11),(6.2,13),(5.6,21),(5.6,26)],14),'keramik')
    p.add(kerzenstecker(),'gummi');p.add(rev([(10.6,23.5),(11.0,24.3),(11.0,27),(10.6,27.8)],18),'gummi');e,ed=_KE;p.add(rev([(6.4,-4),(6.9,-3),(6.9,0),(5.4,2),(3.8,3)],12).xf(aim(ed),e),'gummi');return p.xf(_KM,(0,1,KERZE))
_KM=rotm((0,0,1),-24)@rotm((1,0,0),-5);_KE=(V3([0,-31,58.]),unit((0,-.96,.28)))
@cached
def kerzenstecker():
    return sdf_geo(lambda x,y,z:smin(smin(s_cyl(x,y,z,(0,0,21),(0,0,58),10.2,3.5),s_cap(x,y,z,(0,0,52),(0,-29,57.5),8.8,6.8),5),np.maximum(np.abs(x)-1.6,s_cap(0*x,y,z,(0,3,28),(0,-20,60),9.5,7.5)),2),(-14,-42,17),(14,14,72),1.5,tris=900)
def plug_end(kind='stock'):
    """Kabelaustritt am Kerzenstecker (Motorbezug) -> (Punkt, Richtung), fuer alle Zylinder gleich"""
    return ZF@(_KM@_KE[0]+[0,1,KERZE]),ZF@(_KM@_KE[1])
# ================================================================ Zylinder
def fuss(mat,top,r=37.5):
    """Laufbuchse, Fussflansch mit Dichtung und vier Muttern"""
    p=P();p.add(rev([(44,78),(44,84),(39,86),(r,90),(r,top)],32).xf(t=(0,-1,0)),mat);p.add(ext(rrect(92,92,12,30),72,79.5,1.2,k=1,bot=False).xf(t=(0,-3,0)),mat);p.add(ext(rrect(93,93,12,30),79.5,80.3,0,k=1).xf(t=(0,-3,0)),'gummi');p.add(ext(rrect(90,90,14,30),80.3,87,1.6,k=1,bot=False).xf(t=(0,-2,0)),mat)
    for sx in(1,-1):
        for sv in(1,-1):p+=nut(12).xf(t=(sx*36,sv*36-2,87.))
    return p
def rippenzylinder(K):
    """fuenf bis sieben waagrechte duenne Rippen, abgerundetes Rechteck, unten kleiner, runde Durchbrueche fuer die Stehbolzen"""
    p=P();mat=K['mat'];n,w0,st,wx,wv=K['n'],K['w0'],K['st'],K['wx'],K['wv'];top=w0+st*(n-1);r=np.random.default_rng(int(wx));b=min(wx,wv)-10.5
    p+=fuss(mat,top)
    for i in range(n):
        s=1-.035*max(0,2-i);o=fillet([(-wx*s,-wv*s-3),(wx*s,-wv*s-3),(wx*s,wv*s),(-wx*s,wv*s)],[13,13,12,12],23,True);H=[circle(5.4,10,(sx*(wx*s-10.5),v),.3) for sx in(1,-1) for v in(wv*s-10.5,-wv*s+7.5)]
        p.add(lamelle(o,K['dz'],None,(0,0,0),H,step=30.).xf(rotm((1,0,0),r.uniform(-.2,.2)),(0,0,w0+i*st+r.uniform(-.2,.2))),mat)
    p.add(ext(rrect(3.6,14,1.,40),AUSLASS[2]+10,top,0,k=1,bot=False).xf(t=(0,wv-8,0)),mat)                                         # Steg vom Auslass bis zur obersten Rippe
    for s in(1,-1):p.add(ext(rrect(3.4,20,1.,40),w0,top,0,k=1,bot=False).xf(aim((0,0,1),(1,0,0)),(s*(wx-15),-3,0)),mat)               # Stege rechts und links
    p+=_stutzen(mat,wv);p+=einlass(mat,wv);return p,top
# ================================================================ 130er: eckiger Alu-Zylinder, Kopf aus dem Vollen gefraest und eloxiert
KZ['130']=dict(n=6,w0=97.,st=9.4,mat=mt('gussalu','motor'),elox=mt('elox','rot'))
def steg(weg,quer0,w,t=4.,R=7.,quer1=None,ende=2.5):
    """gefraeste Rippe entlang weg (x,v), Anfang am Rand (Ecke oben mit R gerundet, Stirn liegt in Richtung quer0). w = (unten, Platte unten, Platte oben, oben). Uebergang zur Platte mit Hohlkehle"""
    p=V3(weg,float);L=np.r_[0,np.cumsum(np.linalg.norm(np.diff(p,axis=0),axis=1))];l=L[-1];s=[0,R*.13,R*.5,R]+[q for q in L[1:-1] if R+2<q<l-3]+[l-ende,l]
    s=V3(s);z=[s[0]]
    for a,b in zip(s[:-1],s[1:]):z+=list(np.linspace(a,b,max(1,int(math.ceil((b-a)/24.)))+1)[1:])
    s=V3(z);Q=np.stack([np.interp(s,L,p[:,0]),np.interp(s,L,p[:,1])],1);d=np.gradient(Q,s,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True);n=np.c_[-d[:,1],d[:,0]];n[1:-1]/=np.clip(np.sum(n[1:-1]*np.c_[-np.diff(Q,axis=0)[1:,1],np.diff(Q,axis=0)[1:,0]]/np.linalg.norm(np.diff(Q,axis=0)[1:],axis=1,keepdims=True),1),.7,1)[:,None]
    for q,i,ri in((quer0,(0,1,2),1),(quer1,(-1,),1)):
        if q is None:continue
        q=unit(q);q=q*np.sign(np.dot(q,n[i[0]]));q=q/max(np.dot(q,n[i[0]]),.35)
        for j,g in zip(i,(1.,.9,.5)):n[j]=n[j]*(1-g)+q*g
    wb,wl,wu,wt=w;h=t/2;c=.55;K=3.2;f=.366*K;top=lambda q:wt-R+math.sqrt(max(R*R-(R-min(q,R))**2,0));te=lambda q:wt-ende+math.sqrt(max(ende**2-max(q-(l-ende),0)**2,0));ot=lambda q:min(top(q),te(q))
    pr=lambda o:[(h-c,wb),(h,wb+c),(h,wl-K),(h+f,wl-f),(h+K,wl),(h+K,wu),(h+f,wu+f),(h,wu+K),(h,o-c),(h-c,o)]
    ring=[]
    for q,m,a in zip(Q,n,s):
        r=pr(ot(a));r=r+[(-x,y) for x,y in r[::-1]];ring.append([[q[0]+m[0]*x,q[1]+m[1]*x,y] for x,y in r])
    G=V3(ring);nk=G.shape[1];gs=[];o=[j for j in range(nk) if j not in(4,14)];a=np.arange(len(G))[:-1,None]*nk;I=(a+V3(o)[None]).ravel();J=(a+(V3(o)[None]+1)%nk).ravel();T=np.concatenate([np.stack([I,J+nk,J],1),np.stack([I,I+nk,J+nk],1)]);V=G.reshape(-1,3)
    v2=V3([[x,y] for x,y in pr(ot(0.))+[(-x,y) for x,y in pr(ot(0.))[::-1]]]);_,t2=tri2(v2);t2=t2 if area2(v2)>0 else t2
    a_=v2[t2[:,1]]-v2[t2[:,0]];b_=v2[t2[:,2]]-v2[t2[:,0]];ar=a_[:,0]*b_[:,1]-a_[:,1]*b_[:,0];t2=np.where((ar>0)[:,None],t2,t2[:,::-1]);g=clean(Geo(V,np.concatenate([T,t2,t2[:,::-1]+nk*(len(G)-1)])))
    return g if np.sum(np.cross(g.V[g.T[:,0]],g.V[g.T[:,1]])*g.V[g.T[:,2]])>0 else g.flip()
RIPPEN130=[([(5.5,64),(5.5,33),(7.5,27),(13,20),(18,12),(19.6,2),(18,-9),(13,-18),(8,-25),(6.2,-32),(6.2,-50)],0),([(15.5,64),(15.5,40)],0),([(27,64),(21.5,38)],0),([(42,64),(30,36)],0),([(58.5,63),(27,11),(27,0)],0),([(19,-31),(19,-50)],1),([(76,60),(33,4),(33,-50)],0),([(78.5,37),(46.5,-4),(46.5,-50)],2),([(79.5,12),(60,-13),(60,-50)],2)]
def kopf130(w,m):
    """w = Unterkante der unteren Rippen. Breite Seite vorn: Rippen knicken dort nach aussen, die mittleren schwingen um die Kerze"""
    p=P();wl,wu,wt=w+15.5,w+23.,w+60.;st=[(23,24),(24,-17)]
    for weg,art in RIPPEN130:
        r=weg if art!=1 else weg[::-1];g=steg(r,(0,1) if art==2 else (1,0),(w,wl,wu,wt),quer1=(1,0) if abs(r[-1][1])>49 else None);p.add(g,m);p.add(g.mir(),m)
    o=[(-58,64.3),(58,64.3),(77.6,60.8),(79.6,56),(80.9,12),(62,-13.),(62,-50),(-62,-50),(-62,-13.),(-80.9,12),(-79.6,56),(-77.6,60.8)];p.add(ext(V3(o),wl,wu,.3,k=1),m)
    p.add(rev([(36,w-1.5),(36,wl+1)],28).xf(t=(0,2,0)),m);p.add(rev([(16.4,wu-.2),(16.4,KERZE+.4),(15.6,KERZE+1.2),(13.9,KERZE+1.2),(13.9,KERZE-2.)],26),m);p.add(cap(circle(14,20),KERZE-1.4),FRAES_)
    for x,v in st:
        for s in(1,-1):p.add(rev([(9.4,wu-.5),(8.6,wu+2.4),(8.1,wu+2.9),(0,wu+2.9)],16).xf(t=(s*x,v,0)),m);p+=nut(12,6.5,8,4.).xf(t=(s*x,v,wu+2.9))
    return p
def zylinder130(K):
    from shapely.geometry import Polygon,box,Point
    from shapely.ops import unary_union
    from shapely import affinity as af
    p=P();mat=K['mat'];n,w0,st=K['n'],K['w0'],K['st'];top=w0+st*(n-1);r=np.random.default_rng(130);p+=fuss(mat,top+3,39.)
    a=Polygon([(-46,54),(46,54),(74,31),(74,-28),(48,-49),(-48,-49),(-74,-28),(-74,31)]);nut_=unary_union([box(s*62-14,v-3.6,s*62+14,v+3.6) for s in(1,-1) for v in(17,-14)]);gr=a.difference(nut_)
    kon=lambda q:V3(q.buffer(-1.2,quad_segs=2).buffer(2.4,quad_segs=2).buffer(-1.2,quad_segs=2).simplify(.12).exterior.coords)[:-1]
    for i in range(n):
        s=[.90,.95,.985,1,1,1][i];d=3.1 if i<n-1 else 4.4;p.add(lamelle(kon(af.scale(gr,s,s,origin=(0,0))),d,step=30.,rund=.9).xf(t=(0,0,w0+i*st+r.uniform(-.15,.15))),mat)
    M=aim((0,1,0),(0,0,1));e=af.rotate(unary_union([af.scale(Point(0,0).buffer(1,quad_segs=8),35,25.5),Point(-38,3).buffer(8.4,quad_segs=4),Point(38,-3).buffer(8.4,quad_segs=4),Polygon([(-38,11),(38,8),(38,-11),(-38,-8)])]),-9,origin=(0,0))   # ovaler Flansch vorn mit zwei Augen
    H=[circle(4.2,10,tuple(q)) for q in(rotm((0,0,1),-9)[:2,:2]@V3([-38,3]),rotm((0,0,1),-9)[:2,:2]@V3([38,-3]))];p.add(ext(V3(e.buffer(-1.2).buffer(1.2,quad_segs=3).simplify(.1).exterior.coords)[:-1],36,56.2,1.1,H,k=1,bot=False).xf(M,(0,0,AUSLASS[2])),mat)
    for h in H:p.add(cap(h*1.06,46.).xf(M,(0,0,AUSLASS[2])),'schwarz')
    p.add(ext(rrect(4,20,1.4,40),AUSLASS[2]+18,top,0,k=1,bot=False).xf(t=(0,44,0)),mat);p.add(rev([(20.5,54),(20.5,57.5),(19.5,58.2),(19.5,60)],24).xf(M,(0,0,AUSLASS[2])),mat)
    p.add(ext(rrect(62,36,16,24),0,20.,1.,k=1,bot=False).xf(aim((0,-1,0),(0,0,1)),(0,-42.5,116)),mat);p+=einlass(mat,49.,K);return p,top
def cylinder(kind='stock'):
    """Zylinder + Kopf + Kerze in Fahrzeuglage"""
    K=KZ[kind]
    if kind=='130':p,top=zylinder130(K);p+=kopf130(top+4.4,K['elox'])
    else:p,top=rippenzylinder(K);p+=faecherkopf(K,top+6.5)
    return zy(p+zuendkerze())+mutter()
def cylinder_eng(kind,S):
    """derselbe Zylinder etwas schmaler oder niedriger, S = (Breite, Tiefe, Hoehe): fuer Rahmen, die weniger Platz lassen (Schwalbe zwischen den Rohren, SR50 unter der Trittmatte)"""
    return cylinder(kind).xf(ZF.T).xf(S=S).xf(ZF)
