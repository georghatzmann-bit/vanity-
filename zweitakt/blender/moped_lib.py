#!/usr/bin/env python3
"""Gemeinsame Teile aller Simson-Mopeds (S51, Schwalbe KR51/2): Raeder, Bremsen, Motor M531/M541, Vergaser, Auspuff,
Federung, Lenker, Leuchten, Zubehoer. Masse in mm; jedes Teil liegt in einem eigenen lokalen Bezug (siehe Doku je Funktion)."""
import hashlib,inspect,os,pickle,sys
from moped_kit import *
FB='/usr/share/fonts/opentype/inter/InterDisplay-Black.otf';FX='/usr/share/fonts/opentype/inter/Inter-ExtraBold.otf';FS='/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf'
CACHE=os.environ.get('MOPED_CACHE','/tmp/moped_cache')
def cached(f):
    """Teure Teile (SDF) zwischenspeichern; Schluessel = Quelltext + Argumente"""
    kit=hashlib.md5(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'moped_kit.py'),'rb').read()).hexdigest()
    def w(*a,**k):
        h=hashlib.md5((kit+inspect.getsource(f)+repr(a)+repr(sorted(k.items()))).encode()).hexdigest();p=f'{CACHE}/{f.__name__}_{h[:16]}.pkl'
        if os.path.exists(p):
            try:return pickle.load(open(p,'rb'))
            except Exception:pass
        r=f(*a,**k);os.makedirs(CACHE,exist_ok=True);t=p+f'.{os.getpid()}';pickle.dump(r,open(t,'wb'));os.replace(t,p);return r
    w.__name__=f.__name__;return w
AX=aim((1,0,0))                              # lokale z-Achse -> Fahrzeug-x (rechts)
def onx(p,t=(0,0,0),side=1):
    """Teil mit lokaler Achse z auf Fahrzeug-x legen; side=-1: Aussenseite zeigt nach links"""
    return p.xf(AX if side>0 else aim((-1,0,0)),t)
def mt(name,alt):
    """Palettenname, falls schon vorhanden, sonst Ersatz"""
    return name if name in PAL else alt
FRAES,RIPP,GRAU,ZKG,GABEL,BRUEN,KETTE,KASTEN,KABEL,GELB,NAHT,SCHR=mt('gefraest','alu'),mt('rippen','motor'),mt('grauguss','motor'),mt('zinkguss','motor'),mt('gabelalu','alu'),mt('bruenier','stahl'),mt('kette','stahl'),mt('kasten','plastik'),mt('kabel','gummi'),mt('gelbzink','messing'),mt('naht','schwarz'),mt('schraube','stahl')
def fluche(kontur,h,loecher=(),step=9.,up=True):
    """ebene Flaeche mit gleichmaessigem Netz (keine langen Dreiecke, sauberes AO). Randpunkte bleiben die der Kontur; nur wenn sonst Luecken an langen Kanten blieben, werden diese unterteilt"""
    from scipy.spatial import Delaunay
    from shapely.geometry import Polygon
    from shapely import contains_xy
    def fein(q,t):
        k=np.linalg.norm(np.roll(q,-1,0)-q,axis=1);return np.concatenate([q[i]+(q[(i+1)%len(q)]-q[i])*np.linspace(0,1,max(1,int(math.ceil(k[i]/t)))+1)[:-1,None] for i in range(len(q))])
    o=ccw(kontur);H=[ccw(q) for q in loecher];pg=Polygon(o,[q for q in H]);x0,y0,x1,y1=pg.bounds;X,Y=np.meshgrid(np.arange(x0,x1+step,step),np.arange(y0,y1+step,step*.866));X=X+(np.arange(X.shape[0])%2)[:,None]*step/2;g=np.stack([X.ravel(),Y.ravel()],1);inn=pg.buffer(-step*.45)
    g=g[contains_xy(inn,g[:,0],g[:,1])] if not inn.is_empty else g[:0];best=None
    for t in(None,step*.8,step*.4,step*.2):
        R=np.concatenate([q if t is None else fein(q,t) for q in [o]+H]);Q=np.concatenate([R,g]);T=Delaunay(Q).simplices;c=Q[T].mean(1);T=T[contains_xy(pg.buffer(1e-4),c[:,0],c[:,1])];a,b,d=Q[T[:,0]],Q[T[:,1]],Q[T[:,2]];ar=(b[:,0]-a[:,0])*(d[:,1]-a[:,1])-(b[:,1]-a[:,1])*(d[:,0]-a[:,0]);fehl=abs(np.abs(ar).sum()/2-pg.area)/pg.area
        if best is None or fehl<best[0]-1e-6:best=(fehl,Q,T,ar)
        if fehl<2e-4:break
    _,Q,T,ar=best;T=T[np.abs(ar)>1e-5];ar=ar[np.abs(ar)>1e-5];T=np.where((ar>0)[:,None]==up,T,T[:,::-1]);return Geo(np.c_[Q,np.full(len(Q),float(h))],T)
def platte(outline,h0,h1,bev=1.,k=2,loecher=(),step=9.,bot=False):
    """wie ext(), aber Deckflaeche mit gleichmaessigem Netz: fuer grosse Guss- und Blechflaechen"""
    o=ccw(outline);H=[ccw(q) for q in loecher];lv=[(0,h0)]+[(bev*(1-math.cos(j/k*math.pi/2)),h1-bev*(1-math.sin(j/k*math.pi/2))) for j in range(k+1)];gs=[grid(np.stack([np.c_[inset(o,d),np.full(len(o),h)] for d,h in lv],1),True,False)]
    for q in H:gs.append(grid(np.stack([np.c_[inset(q,-d),np.full(len(q),h)] for d,h in lv],1),True,False).flip())
    gs.append(fluche(inset(o,bev),h1,[inset(q,-bev) for q in H],step))
    if bot:gs.append(fluche(o,h0,H,step,False))
    return clean(join(gs))
def rundum(pg,rein=0,rund=3.,seg=5):
    """shapely-Flaeche versetzen und alle Ecken innen/aussen verrunden -> Kontur"""
    q=pg.buffer(rein,quad_segs=seg).buffer(-rund,quad_segs=seg).buffer(2*rund,quad_segs=seg).buffer(-rund,quad_segs=seg).simplify(.03)
    if hasattr(q,'geoms'):q=max(q.geoms,key=lambda g:g.area)
    return ccw(V3(q.exterior.coords)[:-1])

# ================================================================ Raeder  (lokal: Achse = z, Aussenseite rechts = +z)
R_TYRE=275.0
def _flanke(kind):
    """Querschnitt des Reifens ohne Profil: (Lauf [(r,w)] halb, Flanke [(r,w)], Rc, rc, Bogenlaenge halb)"""
    rc={'strasse':40.,'gelaende':44.,'slick':42.}[kind];Rc={'strasse':R_TYRE-4.0,'gelaende':R_TYRE-8.5,'slick':R_TYRE}[kind];tm={'strasse':43.,'gelaende':43.,'slick':45.}[kind];r0,w0=_crown(Rc,rc,tm);f=w0/35.2
    s=spline([(r0+3,w0-1.6),(r0,w0),(244.5,36.2*f),(238,35.9*f),(231,34.2*f),(224.5,30.8),(218.6,25.8),(213,21.6),(206,16.)],60)[4:];o=np.argsort(s[:,0]);return s[o],Rc,rc,tm
def _crown(R,rc,w):a=w/rc;return R-rc*(1-math.cos(a)),rc*math.sin(a)
def tyre(kind='strasse',n=54):
    """Reifen 2 3/4-16 (D 550). Profilbloecke sind echte Geometrie; Flanke mit Zierringen, Formtrennlinien, erhabener Schrift und Gumminoppen"""
    p=P();fl,Rc,rc,tm=_flanke(kind);W=lambda r:np.interp(r,fl[:,0],fl[:,1]);cr=[_crown(Rc,rc,t) for t in np.linspace(0,tm,8)]
    if kind=='strasse':                                                                # Schulter laeuft glatt in die Flanke, das Profil liegt vertieft dazwischen (Foto B1-3)
        cr=[]
        for t,h in((0,0),(9,0),(18,0),(26.9,0),(27.1,3.3),(29.4,3.15),(32.5,2.4),(36.5,1.1),(43.,0)):a=t/rc;cr.append((Rc-rc+(rc+h)*math.cos(a),(rc+h)*math.sin(a)))
    ringe=[(248.2 if kind!='slick' else 250.5,.9,.8)][:kind!='strasse']+[(244.6,.8,.7),(227.6,.9,.5),(223.2,.9,.5)];rs=set(np.round([206,212,217.5,232,238,241.5,cr[-1][0]-.8],2))
    for c,b,h in ringe:rs|={round(c-b,2),c,round(c+b,2)}
    seite=[(r,W(r)+max([h for c,b,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<cr[-1][0]-.3];halb=cr+seite
    p.add(rev([(r,-w) for r,w in halb[::-1]]+halb[1:],n),'reifen')
    def block(o,h,bev):
        g=ext(o,-1.5,h,bev,k=1,bot=False);s,t,z=g.V.T;a=s/Rc;b=t/rc;rr=Rc-rc+(rc+z)*np.cos(b);w=(rc+z)*np.sin(b);return Geo(np.stack([rr*np.cos(a),rr*np.sin(a),w],1),g.T,g.UV)
    gs=[]
    if kind=='strasse':                                                                # fuenf durchlaufende Rippen, dazwischen schmale Rillen mit rechtwinkligen Stufen
        N=72;H=math.pi*Rc/N;gr=[(-26.9,1.5),(-17.4,1.7),(-7.2,1.7),(7.2,1.7),(17.4,1.7),(26.9,1.5)];w=.8;k=np.arange(2*N);sg=np.where(k%2==0,1.,-1.)[:,None];s0=(k*H)[:,None];s1=s0+H
        def lauf(u,t,h):a=u/Rc;b=t/rc;q=rc+h;return np.stack([(Rc-rc+q*np.cos(b))*np.cos(a),(Rc-rc+q*np.cos(b))*np.sin(a),q*np.sin(b)],-1)
        for j,h in enumerate((3.3,3.75,4.0,3.75,3.3)):
            (a,da),(b,db)=gr[j],gr[j+1];a+=w;b-=w;lo=a+da*sg;hi=b+db*sg;nl=a-da*sg;nh=b-db*sg;f=-.3;m=(lo+hi)/2;Q=[]
            Q+=[[(s0,lo,h),(s1,lo,h),(s1,m,h),(s0,m,h)],[(s0,m,h),(s1,m,h),(s1,hi,h),(s0,hi,h)],[(s0,lo,f),(s1,lo,f),(s1,lo,h),(s0,lo,h)],[(s0,hi,h),(s1,hi,h),(s1,hi,f),(s0,hi,f)]]          # Lauf in zwei Streifen, Rillenwaende
            V=[np.concatenate([lauf(*p_) for p_ in q],1) for q in Q]
            for e0,e1,oben in((lo,nl,False),(hi,nh,True)):                               # Stufen der Rille
                q=np.concatenate([lauf(s1,e0,f),lauf(s1,e1,f),lauf(s1,e1,h),lauf(s1,e0,h)],1);V.append(q[:,::-1] if oben else q)
            V=np.concatenate(V).reshape(-1,3);n4=np.arange(0,len(V),4)[:,None];gs.append(Geo(V,np.concatenate([n4+[0,1,2],n4+[0,2,3]])))
    elif kind=='gelaende':
        N=40;pl=2*math.pi*Rc/N
        for i in range(N):
            s0=i*pl
            for (s,l,t0,t1,k) in((0,17,-14.5,-1.8,.18),(0,17,1.8,14.5,-.18),(pl/2,18,-29,-15,-.2),(pl/2,18,15,29,.2),(pl/2+1,13,-7,7,0),(-1,15,-41.5,-31,0),(-1,15,31,41.5,0),(pl/2-1,13,-41.5,-33,0),(pl/2-1,13,33,41.5,0)):
                t_=(t0+t1)/2;gs.append(block([(s0+s+(t0-t_)*k,t0),(s0+s+l+(t0-t_)*k,t0),(s0+s+l+(t1-t_)*k,t1),(s0+s+(t1-t_)*k,t1)],8.5 if abs(t_)<30 else 7.2,1.1))
    if gs:p.add(join(gs),'reifen')
    # Formtrennlinien alle 45 Grad und Gumminoppen (Entlueftung der Form)
    rr=np.linspace(218,cr[-1][0]-1,9);rnd=np.random.default_rng(16);gn=[];nop=clean(join([grid(np.stack([np.c_[r*np.cos(np.arange(4)*math.pi/2),r*np.sin(np.arange(4)*math.pi/2),np.full(4,z)] for r,z in((.75,-.4),(.5,1.8),(.02,3.0))],1),True,False)]))
    for sg in(1,-1):
        for k in range(8):
            a=k*math.pi/4+.35;z=lambda da,h:np.stack([rr*np.cos(a+da/rr),rr*np.sin(a+da/rr),sg*(W(rr)+h)],1);g=grid(np.stack([z(-.7,-.1),z(0,.42),z(.7,-.1)],0));gn.append(g if g.N is None and np.cross(g.V[g.T[0,1]]-g.V[g.T[0,0]],g.V[g.T[0,2]]-g.V[g.T[0,0]])[2]*sg>0 else g.flip())
        if kind!='slick':
            for k in range(14):
                if rnd.random()<.2:continue
                a=2*math.pi*(k+rnd.uniform(-.1,.1))/14;r=[241.5,232.5][k%2]+rnd.uniform(-1,1);q=V3([r*math.cos(a),r*math.sin(a),sg*W(r)]);gn.append(nop.xf(aim(V3([math.cos(a)*.25,math.sin(a)*.25,sg])+rnd.uniform(-.3,.3,3)),q))
    p.add(join(gn),'reifen')
    def ring(txt,size,a0,r0,sg,h=.65):
        g=text_geo(txt,FX,size,h,.6,0,True,seg=2 if size>9 else 1);x,y,z=g.V.T;a=a0-(x/r0)*1.0;r=r0+y;w=W(r)+z-.1
        X=np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*w],1);return Geo(X,g.T,g.UV)                # von aussen lesbar
    T={'strasse':('HECKENGÄU','2 3/4 - 16   M/C 43 J'),'gelaende':('ZWEITAKT  ENDURO','2 3/4 - 16   46 M'),'slick':('ZWEITAKT  RACE','ZWEITAKT  RACE')}[kind]
    for sg in(1,-1):
        for k in range(2):
            for t,s,a0 in((T[0],14. if kind=='strasse' else 11.,math.pi/2+k*math.pi),(T[1],7.6 if kind!='slick' else 11.,k*math.pi+.05)):p.add(ring(t,s,a0,234.6,sg),'reifen',b=1.0 if kind=='slick' else .35)
    return p
def _speichen(rh,rr,zf):
    """Lage der 36 Speichen: (Seite, innen/aussen, Nabenloch, Felgenloch); jede steht um Zehntelgrade anders"""
    r=np.random.default_rng(36);o=[]
    for s in(1,-1):
        for k in range(18):
            d=1 if k%2==0 else -1;ah=rad(k*20+(10 if s<0 else 0)+r.uniform(-.25,.25));ar=ah+d*rad(60+r.uniform(-.35,.35));o.append((s,d,V3([rh*math.cos(ah),rh*math.sin(ah),0]),V3([rr*math.cos(ar),rr*math.sin(ar),s*3.5])))
    return o
def rim(n=56):
    """Hochschulter-Alufelge 1,60-16: gerolltes Horn, zwei Schultern, tiefes Bett mit Rillen"""
    R=[(204,16.5),(213.4,18.4),(216.0,19.0),(217.5,20.2),(217.8,21.8),(216.8,23.2),(215.0,23.6),(213.2,22.9),(211.6,21.5),(208.6,20.5),(205.0,19.9),(202.8,18.7),(201.0,16.4),(198.8,15.1),(194.8,14.0),(192.0,12.2),(190.7,10.0),(190.0,9.2),(191.4,8.5),(191.4,7.4),(189.2,6.6),(188.0,4.0),(187.4,0)]
    return rev([(r,-w) for r,w in R[:-1]][:1]+R+[(r,-w) for r,w in R[-2:0:-1]],n,closed_prof=True)
def valve(ang=90,r=186):
    """Metallventil mit Mutter und schwarzer Kappe"""
    a=rad(ang);M=aim((-math.cos(a),-math.sin(a),0),(0,0,1));o=(r*math.cos(a),r*math.sin(a),0);p=P();p.add(rev([(6.5,-2),(6.2,.6),(5,1.4),(4,1.6)],16).xf(M,o),'gummi');p.add(hexa(9.5,3.4,.7,beide=True).xf(M,V3(o)+M@V3([0,0,1.4])),SCHR,.15)
    p.add(gewinde(5.6,20,10).xf(M,V3(o)+M@V3([0,0,4.6])),GELB,.2);p.add(lathe([(3.3,23),(3.9,23.6),(3.9,33),(3.1,35),(0,35.2)],14,.5).xf(M,o),'plastik');return p
def spokes(rh=76.,rr=187.5,zf=29,seg=5):
    """36 gekreuzte Speichen D 3 mit Koepfen aussen am Flansch und vernickelten Nippeln"""
    p=P();sp=[];ni=[];hd=[];nip=rev([(3.9,-1),(3.9,1.2),(3.0,2.6),(2.6,11.4),(1.4,12.6)],6);dome=rev([(3.7,0),(3.2,1.5),(0,2.6)],6)
    for s,d,H,Rm in _speichen(rh,rr,zf):
        z0=s*(zf-d*3.6);z1=s*(zf+d*3.7);a=H+[0,0,z1];b=H+[0,0,z0-s*d*1.4];e=unit(Rm-b);sp.append(tube(fillet([a,b,Rm-e*2],[0,3.2,0],60),1.5,seg,caps=None));hd.append(dome.xf(aim((0,0,s*d)),a));ni.append(nip.xf(aim(-e),Rm+e*1.6))
    p.add(join(sp),SCHR,.10);p.add(join(hd),SCHR,.45);p.add(join(ni),SCHR,.08);return p
NABE=mt('rippen','motor')                                                           # Vollnabe und Ankerplatte: heller, matter Alu-Guss (Maske = Bremsstaub/braun)
def hub(n=48):
    """Vollnabe aus Guss (dreht mit): Speichenflansche, vier flache Rippen, links glatte Kappe, rechts Trommelrand"""
    rb=[]
    for c in(-13.5,-4.5,4.5,13.5):rb+=[(64.,c-2.9),(66.3,c-1.9),(66.3,c+1.9),(64.,c+2.9)]
    p=P();k=[(0,-36.6),(12,-36.6),(13,-37.3),(22,-37.5)];p.add(rev(k,40),NABE,dict(b=.06,oel=.75))
    p.add(rev([(22,-37.5),(36,-37.0),(49,-35.4),(52.2,-34.2),(53.4,-32.4),(54.2,-31.3),(57,-30.8),(66,-30.8)],n),NABE,.04)
    p.add(rev([(66,-30.8),(68.4,-32.2),(70,-32.8),(79.4,-32.5),(80.6,-31.4),(80.6,-27.2),(79.4,-26.1),(70,-24.8),(66,-21.6),(64,-19.4)]+rb+[(64,19.4),(66,21.6),(70,24.8),(79.4,26.1),(80.6,27.2),(80.6,31.4),(79.4,32.5),(76.,32.7),(75.2,32.0),(74.4,29.5)],n),NABE,.10)
    p.add(rev([(74.4,29.5),(74,27),(30,27),(0,27)],40),NABE,.30);return p
def wheel_spoke():
    p=P((rim(),'felge',None));k=rev([(8.0,-1.2),(7.0,.6),(5.2,1.8),(3.6,2.2),(3.2,1.2)],8);gs=[]
    for s,d,H,Rm in _speichen(76.,188.,29):gs.append(k.xf(aim(unit(-Rm*[1,1,0]),(0,0,1)),Rm))                               # gepraegte Kuppen an den Nippeln
    p.add(join(gs),'felge');p+=spokes();p+=valve(95);return p
@cached
def wheel_alu():
    """Gussrad mit 5 Sternspeichen (Trommelnabe bleibt)"""
    p=P((rim(),'felge',None))
    def f(x,y,z):
        r=np.sqrt(x*x+y*y);a=np.arctan2(y,x);s=2*math.pi/5;a=(a+s/2)%s-s/2;u=r*np.cos(a);v=r*np.sin(a);t=np.clip((u-66)/124,0,1)
        w=15.5-5.5*np.sin(t*math.pi*.9)+4*t**4;hz=22-9*t;d=smax(np.abs(v)-w,np.abs(z)-hz,7);d=smax(d,-(u-64),4);d=smax(d,u-190,3)
        rec=smax(np.abs(v)-(w-6.5),-(np.abs(z)-(hz-6)),3);rec=smax(rec,np.abs(u-130)-44,6);d=smax(d,-rec,3)
        ring=smax(np.abs(r-79)-5.5,np.abs(z)-31,4);d=smin(d,ring,12);rim_in=smax(np.abs(r-190.5)-3.2,np.abs(z)-13,3);return smin(d,rim_in,13)
    p.add(sdf_geo(f,(-196,-196,-34),(196,196,34),2.6,tris=8000),'felge');p+=valve(108);return p
def huelse(d=7.,l=20.,n=12,m=None):
    """Metallhuelse am Ende eines Bowdenzugs, Achse +z, Huelle dahinter"""
    return P((lathe([(1.4,0),(d*.36,.4),(d*.36,3),(d*.5,3.8),(d*.5,l-1),(d*.42,l)],n,.4),m or SCHR,None))
def einsteller(l=34.,d=6.):
    """Einstellschraube mit zwei Muttern: Achse +z = Richtung zum Seil; Nullpunkt = Widerlager"""
    p=P();p.add(gewinde(d,l*.62,9).xf(t=(0,0,0)),GELB,.25);p.add(rev([(d*.5,-l*.38),(d*.5,0)],10),GELB,.25);p+=P((hexa(10,4.5,.7,beide=True).xf(t=(0,0,3)),SCHR,.3),(hexa(10,4.5,.7,beide=True).xf(t=(0,0,-7.5)),SCHR,.3));p.add(hexa(9,5,.7,beide=True).xf(rotm((0,0,1),17),(0,0,-l*.38-5)),GELB,.3);return p
VDREH=30.                                                                          # Verdrehung der vorderen Ankerplatte in den Fahrzeugdateien (bv)
BZ_VORN=(V3([-70.,-18.,15.]),unit((-.90,.44,.08)))                                 # S51 vorn: Eintritt des Bremszugs, (vor, hoch, aussen) ab Achse/Plattenebene
BZ_HINTEN=(50.,-57.,20.)                                                           # S51 hinten: Hebelende (nach hinten, hoch, aussen ab Plattenebene)
BZ_INNEN=(V3([-76.,-44.,12.]),unit((-.80,.58,.10)))                                # Schwalbe vorn (Hebel innen)
@cached
def brake_plate(kind='stock',hebel='stock'):
    """Bremsankerplatte (steht), Aussenseite +z, Auflage bei z=0 (Nabenrand bei z~33).
    hebel='stock': Hebelende bei (-10,-57), Zug von +y (alle hinten, Tuning); 's51v': S51 vorn nach Foto (Hebel zeigt nach unten vorn, Gussklaue ums Tauchrohr);
    's51h': S51 hinten (Verdrehung -40 der Fahrzeugdatei ist eingerechnet); 'innen': Schwalbe vorn, kein Aussenhebel, schraege Zugnase unten hinten. 's51v'/'innen' sind in Fahrzeugrichtung gebaut (Verdrehung VDREH ist herausgerechnet); Zug: BZ_VORN/BZ_INNEN"""
    p=P();m=NABE;gew=1.2 if hebel=='innen' else 0
    p.add(rev([(73,-3.2),(73.4,1.4),(72.6,2.7),(69.8,3.2)],64),m,.22);p.add(rev([(69.8,3.2),(68.9,5.0),(67.6,6.1),(55,6.5+gew*.4),(40,6.9+gew*.7),(24.5,7.3+gew)],64),m,.05)
    p.add(rev([(24.5,7.3+gew),(21.8,8.4+gew),(20.6,10.8),(20.0,13.2),(18.6,14.4),(8,14.6)],40),m,dict(b=.05,oel=.6))
    def hebelwelle(q,ziel,feder=True,mh=SCHR,breit=1.,zust=.3):
        """Bremsschluessel, geschmiedeter Hebel, Rueckholfeder; -> Hebelende"""
        q=V3(q,float);z_=V3(ziel,float)-q;l=np.linalg.norm(z_);M=rotm((0,0,1),math.degrees(math.atan2(-z_[0],z_[1])));p.add(rev([(17.5,6.2),(14.6,7.2),(13.0,9.4),(12.4,14.2),(11.4,15.6),(5,15.8)],28).xf(t=(*q,0)),m,.07)
        o=fillet([(-11,-9),(11,-9),(9.5,14),(5.6*breit,l*.55),(6.2,l-4),(6.2,l+6.5),(-6.2,l+6.5),(-6.2,l-4),(-5.6*breit,l*.55),(-9.5,14)],[10,10,12,30,6,5.5,5.5,6,30,12],14,True);g=ext(o,0,4.6,1.2,[circle(2.6,10,(0,l))],k=2);V=g.V.copy();t=np.clip((V[:,1]-10)/(l*.5),0,1);V[:,2]+=19.5-3.0*t*t*(3-2*t);p.add(Geo(V,g.T,g.UV).xf(M,(*q,0)),mh if kind=='stock' else 'rot',zust)
        for s in(1,-1):p.add(ext(rrect(5,13,1.6),19.3,26.5,1.2,k=1).xf(M,(*(q+M[:2,:2]@V3([s*5.2,-9.5])),0)),mh if kind=='stock' else 'rot',zust)       # Klemmauge mit Schlitz
        b=M@V3([8,-10,23]);p.add(P(*bolt(5,8.4,3.6,m=SCHR).xf(aim(M@V3([1,0,0])),b+[*q,0]).it),None);p.add(P(*bolt(5,8.4,3.6,typ='mutter',m=SCHR).xf(aim(M@V3([-1,0,0])),M@V3([-8,-10,23])+[*q,0]).it),None)
        p.add(rev([(5.2,18),(5.2,28.2),(4.6,29),(0,29)],16).xf(t=(*q,0)),BRUEN);p.add(ext(rrect(1.2,8.6,.3),28.4,29.3,0,k=1).xf(t=(*q,0)),'schwarz')
        if feder:
            c=[(9.8*math.cos(a),9.8*math.sin(a),16.2+2.9*a/(5*math.pi)) for a in np.linspace(0,5*math.pi,44)];e=M@V3([4.5,l*.62,17.4]);c=[(13*math.cos(-1.1)+4,13*math.sin(-1.1)-6,14.0)]+c+[(e[0],e[1],18.8)];p.add(tube(V3(c),1.05,6).xf(t=(*q,0)),SCHR,.85)
        return V3([*ziel,17.5])
    def zugende(e,w):
        """Gabelstueck am Hebel, Seil bis zum Widerlager w"""
        e=V3(e,float);w=V3(w,float);p.add(lathe([(0,-1.5),(5.4,-1.5),(5.4,9.5),(4.6,10.5),(0,10.5)],16,.6).xf(t=e),GELB,.25);p.add(P(*bolt(5,8.6,3.4,typ='mutter',washer=True,m=SCHR).xf(aim((0,0,-1)),e+[0,0,-1.5]).it),None);d=unit(w-e-[0,0,4]);a=e+[0,0,4.5]
        p.add(tube([a-d*9,w],.95,6),'stahl');p.add(rev([(2.4,0),(2.4,7),(1.6,8)],10).xf(aim(-d),a-d*5),SCHR);return -d
    U=lambda u,v:V3([u,v],float)
    if hebel=='s51v':
        e=hebelwelle(U(48,8),U(65,-51),breit=1.45,zust=.16);w,d=BZ_VORN
        l=V3([-math.sin(rad(27)),math.cos(rad(27))]);nq=V3([l[1],-l[0]])
        for s,a,b,n0,n1 in((1,2,58,26.5,26.5),(-1,-2,48,-27.5,-36.)):                                            # Gussklaue: zwei Rippen links und rechts vom Tauchrohr
            c=l*(a+b)/2+nq*(n0+n1)/2;lr=unit(l*(b-a)+nq*(n1-n0));o=fillet([(-(b-a)/2,0),((b-a)/2,0),((b-a)/2-3,24),((b-a)/2-12,29),(-(b-a)/2+7,29),(-(b-a)/2,18)],[1,1,8,8,8,8],20,True);M=np.stack([V3([*lr,0]),V3([0,0,1.]),np.cross(V3([*lr,0]),V3([0,0,1.]))],1);p.add(ext(o,-4.6,4.6,1.8,k=2).xf(M,(*c,3)),m,.2)
        p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(w[0]+10,w[1]-1,w[2]-2),(4.6,7.5,8),3),smax(s_cap(x,y,z,(w[0]+10,w[1]-1,4),(w[0]+26,w[1]+3,2),9,7),-z-2,1),5),(w[0]-2,w[1]-14,-3),(w[0]+38,w[1]+14,w[2]+9),1.6,tris=560),m,.2)
        dz=zugende(e,w+[10,1,0]-0*d);p+=einsteller(30).xf(aim(unit(w+[10,1,0]-e-[0,0,4.5])*-1),w+[10,1,0])
    elif hebel=='innen':
        w,d=BZ_INNEN;a=V3([-34,-30,6]);p.add(sdf_geo(lambda x,y,z:smax(smin(s_cap(x,y,z,(a[0]+8,a[1]-4,3),(w[0]+6,w[1]+2,w[2]-2),13,8.5),s_cyl(x,y,z,tuple(w+V3([8,-3,-1])),tuple(w),7.6,1.2),3),-z-3,1),(-92,-66,-4),(0,0,30),1.7,tris=1100),m,.2)
        p+=huelse(9,14).xf(aim(d),w-d*1);p.add(lathe([(4.4,12),(5.8,12.6),(5.8,17),(5.0,18),(5.4,24),(4.4,31),(3.6,38)],16,.7).xf(aim(d),w),'gummi')
        q=U(40,36);p.add(rev([(11,6.4),(8.8,7.4),(8.1,9.4),(8.0,13),(7.2,14),(0,14.2)],24).xf(t=(*q,0)),m,.2);p+=P(*bolt(6,10,4,m=SCHR).xf(t=(-22,46,7)).it)
    elif hebel=='s51h':                                                              # S51 hinten: langer Hebel zeigt nach unten, Stange von vorn (Ende: BZ_HINTEN)
        R4=rotm((0,0,1),40)[:2,:2];q=R4@U(47,34);hebelwelle(q,R4@U(*BZ_HINTEN[:2]))
    else:
        e=hebelwelle(U(34,-34),U(-10.1,-57.5));w=V3([57.,12.,15.])
        p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(50,10,8),(62,14,14),5,4.5),s_cap(x,y,z,(57,14,14),(66,12,14),5.5),4),(40,0,0),(78,26,24),1.5,tris=700),m,.2)
        zugende(e,V3([-10.1,-57.5,22])+unit((.35,-.6,0))*6)
    if kind=='renn':
        g=sdf_geo(lambda x,y,z:smax(smin(s_cap(x,y,z,(-24,22,6),(-52,44,14),15,18),s_box(x,y,z,(-30,26,4),(18,16,8),6),10),-s_cap(x,y,z,(-40,34,15),(-80,66,18),11,15),2.5),(-78,-6,-4),(4,72,36),2,tris=2600);p.add(g,'schwarz')
        for a in range(0,360,15):
            if 100<a<170:continue
            t=rad(a);p.add(lathe([(3.4,0),(3.4,.5),(2.6,.7),(2.4,-1),(0,-1)],10,.1).xf(t=(62*math.cos(t),62*math.sin(t),6.0)),'plastik')
    q=p.it;p=P()
    for g,mm,b in q:
        if isinstance(g,P):p+=g
        else:p.add(g,mm,b)
    return p.xf(rotm((0,0,1),-VDREH)) if hebel in('s51v','innen') else p
def disc(R=102):
    """Bremsscheibe (dreht mit) auf z=0 (rechts) – gelocht, mit Alu-Traeger"""
    p=P();o=[]
    for i in range(120):a=2*math.pi*i/120;o.append(((R-2.2+2.2*math.cos(10*a))*math.cos(a),(R-2.2+2.2*math.cos(10*a))*math.sin(a)))
    H=[circle(76,72)]
    for k in range(30):
        a=2*math.pi*k/30
        for r,ph in((82,0),(89,.07),(96,.14)):H.append(circle(2.6,7,(r*math.cos(a+ph),r*math.sin(a+ph))))
    p.add(ext(V3(o),0,3.6,.35,H,k=1),'chrom')
    def arm():
        o=fillet([(20,-9),(60,-6),(80,-7.5),(82,0),(80,7.5),(60,6),(20,9)],[3,14,4,4,4,14,3],15,True);return ext(o,-1.5,4.6,1,k=1)
    for k in range(5):g=arm().xf(rotm((0,0,1),k*72));p.add(g,'rot');a=rad(k*72);p+=bolt(6,typ='inbus',washer=False).xf(t=(77*math.cos(a),77*math.sin(a),4.6))
    p.add(ext(circle(30,40),-6,6,1.5,[circle(9,20)]),'rot');return p
@cached
def caliper():
    """Bremssattel, Ursprung = Scheibenmitte, sitzt oben hinten; Scheibe bei z=0..3.6"""
    p=P()
    def f(x,y,z):
        r=np.sqrt(x*x+y*y);a=np.arctan2(y,x)-rad(118);v=a*r;d=smax(np.abs(r-88)-25,np.abs(v)-40,10);d=smax(d,np.abs(z-2)-22,7);sl=smax(np.abs(z-1.8)-4,r-107,1.5);d=smax(d,-sl,2)
        for s in(-18,18):
            px=88*math.cos(rad(118)+s/88);py=88*math.sin(rad(118)+s/88);d=smin(d,s_cyl(x,y,z,(px,py,0),(px,py,29),15,3),3)
        return d
    p.add(sdf_geo(f,(-115,30,-24),(20,118,34),2,tris=4200),'rot')
    for s in(-18,18):a=rad(118)+s/88;p.add(lathe([(12,28.5),(12,30.2),(9,30.6),(0,30.6)],24,.4).xf(t=(88*math.cos(a),88*math.sin(a),0)),'alu')
    a=rad(118);t=text_geo('ZWEITAKT',FB,8,.6,0,.1).xf(rotm((0,0,1),28),(111*math.cos(a)*.62,111*math.sin(a)*.62,23.6));p.add(t,'alu');return p

# ================================================================ Motor M531/M541  (lokal: Kurbelwelle = Ursprung, y vorwaerts, z hoch, x rechts)
def ph(pts,x=0,o=(48,293),D=None,C=None):
    """Punkte aus dem entzerrten Referenzfoto (mm) -> Motorbezug, Parallaxe fuer Ebene |x| herausgerechnet. x>0: rechtes Foto, x<0: linkes (Kameras eingemessen auf 0,3 px)"""
    if D is None:D=3481. if x>=0 else 3441.
    if C is None:C=(6,1188) if x>=0 else (38,748)
    p=np.asarray(pts,float);k=1-abs(x)/D;return (p-V3(C,float))*k+V3(C,float)-V3(o,float)
def A_(*q):
    """gemessene S51-Lage (y,z ueber Boden) -> Motorbezug"""
    q=np.asarray(q,float);return q-V3([48.,293.])
TILT=30.0;ZF=V3([[1,0,0],[0,math.cos(rad(TILT)),math.sin(rad(TILT))],[0,-math.sin(rad(TILT)),math.cos(rad(TILT))]])   # Spalten x, f (Rippenrichtung), a (Zylinderachse)
def zy(p,t=(0,0,0)):return p.xf(ZF,t)
def zp(x,v,w):return ZF@V3([x,v,w],float)
OL=A_((34,399),(62,382),(93,363),(107,345),(112,322),(109,300),(98,281),(80,267),(52,260.5),(-70,260.5),(-112,266),(-138,290),(-142,306),(-99,398))                     # Kupplungsdeckel links (Ebene x -85)
OG=A_((35,400.5),(63,383.5),(94.5,364.5),(109,346),(114,322),(111,299),(99.5,279.5),(81,265.5),(52,259),(-70,259),(-114,263),(-139,274),(-150,300),(-150,344),(-129,384),(-108,399))   # Gehaeuse: gleicher Umriss, hinten laenger
OR=A_((-112,377),(12,377),(12,261),(-112,261))
KW=A_(-15,326);SW=A_(-107,292)                                                      # Kupplungsmitte, Schaltwelle
LM=A_(48,323)                                                                       # Mitte Lichtmaschinendeckel
AUSLASS=(0.,64.,110.)                                                               # Flansch des Kruemmers am Zylinder (x, v, w)
def _cy(y,z,c,r):return np.sqrt((y-c[0])**2+(z-c[1])**2)-r
def wort_simson(h=16.,t=.285,schraeg=0.,sperr=.10):
    """Wort "simson", selbst gezeichnet: fette runde Grotesk, alle Buchstaben gleich hoch. -> ([(Aussenkontur, [Loecher])…], Breite); Grundlinie y=0, links x=0"""
    from shapely.geometry import LineString,Polygon,box
    from shapely.ops import unary_union
    B=lambda pts,e=2:LineString(pts).buffer(t/2,cap_style=e,join_style=1,resolution=5)
    bog=lambda cx,cy,rx,ry,a0,a1,n=16:[(cx+rx*math.cos(rad(a0+(a1-a0)*i/n)),cy+ry*math.sin(rad(a0+(a1-a0)*i/n))) for i in range(n+1)]
    r=t/2
    def s_():
        w=.80;m=.5;ro=(1-t)/4;c=bog(w-r-ro*1.18,1-r-ro,ro*1.18,ro,18,90,5)+bog(r+ro*1.25,1-r-ro,ro*1.25,ro,90,270,9)+bog(w-r-ro*1.25,r+ro,ro*1.25,ro,90,-90,9)+bog(r+ro*1.18,r+ro,ro*1.18,ro,270,198,5);return B(c),w
    def i_():return box(0,0,t,1),t
    def n_(k=1):
        w=.40+t;g=[box(0,0,t,1)];x=0
        for _ in range(k):
            g.append(B([(x+r,.30)]+bog(x+r+(w-t)/2,1-r-.20,(w-t)/2,.20,180,0,12)+[(x+w-r,0)]));x+=w-t
        return unary_union(g),x+t
    def o_():w=.86;c=bog(w/2,.5,(w-t)/2,(1-t)/2,0,360,28);return LineString(c).buffer(r,resolution=5).union(B(c[-3:]+c[:3])),w
    out=[];x=0.
    for f in(s_,i_,lambda:n_(2),s_,o_,n_):
        g,w=f();g=g.simplify(.004)
        for q in(g.geoms if hasattr(g,'geoms') else [g]):
            k=lambda c:np.stack([(V3(c.coords)[:-1,0]+x+schraeg*V3(c.coords)[:-1,1])*h,V3(c.coords)[:-1,1]*h],1);out.append((k(q.exterior),[k(i) for i in q.interiors]))
        x+=w+sperr
    return out,(x-sperr)*h
def wort_geo(h,tiefe,bev=.4,breite=None,**k):
    """erhabenes "simson", mittig um den Ursprung, Schrift nach +z"""
    ps,b=wort_simson(h,**k);f=1. if breite is None else breite/b;g=join([ext(o*[f,1],0,tiefe,bev,[q*[f,1] for q in l],k=2,bot=False) for o,l in ps]);return g.xf(t=(-b*f/2,-h/2,0))
@cached
def engine_case(gears=4):
    """Gehaeuse + beide Seitendeckel (Alu-Guss). gears=3: Lage des Lichtmaschinendeckels wie beim M53 (S50 setzt seinen eigenen Deckel darauf)"""
    from shapely.geometry import Polygon,LineString,box
    from shapely.ops import unary_union
    p=P();ax=ZF[:,2];LG=A_(-64,402);LU=A_(-150,262);R_=aim((1,0,0));L=aim((-1,0,0),(0,0,1));lm=LM if gears!=3 else V3([0.,0.]);m='motor';kr_=lambda c,r,n=40:Polygon(circle(r,n,tuple(c)))
    Oc=fillet(OL,[14,60,30,30,34,34,34,34,26,30,26,12,8,9],7,True);Og=fillet(OG,[14,60,30,30,34,34,34,34,26,30,26,20,18,18,18,12],7,True)
    def case(x,y,z):
        d=s_ext(s_poly(y,z,Og),x,-57.6,38,1.6);d=smin(d,s_ext(_cy(y,z,(lm[0]+1,lm[1]),62.5),x,-50,60,4),5)
        w=y*ax[1]+z*ax[2];v=y*ZF[1,1]+z*ZF[2,1];d=smin(d,s_box(x,v,w,(0,-4,64),(47,46,21),6),9)                          # Zylinderfuss
        d=smin(d,smin(s_cyl(x,y,z,(-20,*LG),(20,*LG),12,2),s_box(x,y,z,(0,LG[0]+6,LG[1]-22),(7,14,20),3),6),7);d=smin(d,s_cyl(x,y,z,(-24,*LU),(24,*LU),12,2),8)
        d=smax(d,-smax(np.abs(x+3)-.55,-(s_poly(y,z,Og)+2.2),.4),.5)                                                       # Trennnaht der Gehaeusehaelften
        for q in((30,-35),(-60,-36),(-120,-29)):d=smin(d,s_cyl(x,y,z,(-14,*q),(9,*q),6.4,1.2),4)                           # Schraubaugen der Gehaeusehaelften unten
        for k in range(5):d=smin(d,s_box(x,y,z,(-28+k*13,-72,96),(1.1,34,7),1),2.5)                                        # Rippen auf dem Getriebedach
        return d
    p.add(sdf_geo(case,(-60,-216,-66),(62,92,116),2.1,tris=5200,kante=34.),m)
    # ---- linker Deckel: Dichtfuge, Flansch mit Schraubaugen, erhabenes Feld, Trommel mit Gusskehle
    scr=[A_(29,388),A_(107,323),A_(47,266),A_(-90,390),A_(-60,268),A_(-128,300)];sp=lambda q:V3(q)*[-1,1];aus=unary_union([Polygon(sp(Oc))]+[kr_(sp(s),7.4) for s in scr])
    fl=rundum(aus,0,3.2);p.add(ext(inset(fl,.8),-1.,1.,0,k=1).xf(L,(-58.0,0,0)),'gummi');p.add(platte(fl,-1.6,20.2,1.6,3).xf(L,(-59.2,0,0)),m)
    feld=rundum(aus.buffer(-4.6).difference(unary_union([kr_(sp(s),10.5) for s in scr])),0,3.5);p.add(platte(feld,79,81.3,1.1,3).xf(L),m)
    for i,s in enumerate(scr):p.add(rev([(7.3,79),(7.2,80.3),(6.6,80.9),(3.4,80.9)],24).xf(L,(0,*s)),m);p+=bolt(6,10,3.8,washer=True,typ='slot',ms=GELB if i%2 else SCHR,m=SCHR).xf(L,(-80.7,*s))
    c=(-85.6,*KW);p.add(rev([(66.,-4.5),(63.4,-4.2),(61.4,-3.3),(60.4,-1.8),(60.1,-.4),(59.7,.6),(59.0,1.1)],96).xf(L,c),m);p.add(rev([(59.0,1.1),(54.0,6.0),(53.2,6.4),(52.6,6.4)],96).xf(L,c),FRAES)
    ds=Polygon(circle(52.7,96));kr=Polygon(circle(26,64,(-30,16)));e=lambda q:V3(q.exterior.coords)[:-1];p.add(platte(e(ds.difference(kr)),4.6,6.4,.4,1).xf(L,c),m);p.add(fluche(e(ds.intersection(kr)),5.5).xf(L,c),m)
    p.add(text_geo(str(gears),FB,27,1.7,0,.55,seg=6).xf(L,(c[0]-5.2,KW[0]+30,KW[1]+16)),m);p.add(rev([(13.6,6.2),(13.6,6.9),(13,7.4),(11,8.6),(7,9.7),(4,9.95),(3.4,9.3),(0,9.3)],36).xf(L,c),'gummi')
    p.add(rev([(24,81.1),(20.5,81.7),(18.3,83.2),(17.2,85.6),(16.8,92),(16.2,94),(14.6,95.2),(9.4,95.6)],40).xf(L,(0,*SW)),m);p.add(rev([(9.4,95.6),(9.4,92),(6,92)],24).xf(L,(0,*SW)),'gummi')
    r0,r1=V3([A_(-88,303),A_(-57,268)]);d=unit(r1-r0);o=V3([(r0-d*4)*[-1,1],(r1)*[-1,1]]);p.add(ext(rundum(LineString(o).buffer(2.6),0,1.2),80.6,83.6,1.3,k=3,bot=False).xf(L),m)                                  # Verstaerkungsrippe
    # Oeleinfuellung: Dom und roter, ausgeblichener Kunststoffstopfen, 50 Grad nach oben gekippt
    q=A_(-68,384.5);ku=mt('kunst_rot','rot');M=aim((-math.cos(rad(50)),0,math.sin(rad(50))),(0,1,0));o=V3([-84.0,q[0],q[1]+2.4]);w=2.1;p.add(rev([(20.5,-16),(18.6,-6),(17.6,-1.4),(16.6,-.3),(15.6,0)],40).xf(M,o),m)
    for s in(1,-1):a=np.linspace(math.asin(w/14.6),math.pi-math.asin(w/14.6),15);p.add(ext(np.stack([14.6*np.cos(a),14.6*np.sin(a)],1)*[1,s],0,4.4,1.1,k=2,bot=False).xf(M,o),ku)
    p.add(cap(circle(14.4,30),2.2).xf(M,o),ku);p.add(rev([(14.7,-3),(15.7,-3),(15.7,.5),(14.7,.8)],32).xf(M,o),'gummi')
    q=A_(48,287);p.add(rev([(9.6,81.2),(8.6,80.6),(8.2,79.6),(6,79.6)],28).xf(L,(0,*q)),m);p+=bolt(9,14.4,2.6,washer=False,typ='slot',m=SCHR,dreh=24).xf(L,(-80.4,*q));p.add(text_geo('ÖLSTAND',FX,4.6,.7,.35,.15,seg=2).xf(L,(-81.1,q[0]+27,q[1]+4)),m);p.add(text_geo('0,4 l',FX,4.2,.7,.3,.15,seg=2).xf(L,(-81.1,q[0]+29,q[1]-3.6)),m)
    q=A_(77,339);R4=lambda r:V3([(0,-r),(r,0),(0,r),(-r,0)]);p.add(ext(R4(18.4),0,.9,.35,[R4(16.4)],k=1,bot=False).xf(L,(-81.2,*q)),m);p.add(text_geo('ZWT',FX,8.4,.9,.5,.25).xf(L,(-81.2,*q)),m)                              # Raute (Gussmarke)
    # ---- rechter Deckel: Ritzelraum + Lichtmaschinengehaeuse
    OrF=fillet(OR,[2,3,3,2],20,True);L1=A_(118.5,320);L2=A_(5,263);TG=A_((-108,287.5),(-108,321.5),(-43,321.5),(-43,287.5));TGf=fillet(TG,[1,1,16.8,16.8],9,True)
    if gears==3:L1,L2=L1-LM,L2-LM
    h0=A_(-98.5,0)[0];h1=A_(-86.8,0)[0]
    def right(x,y,z):
        d=s_ext(s_poly(y,z,OrF),x,34,63.4,11);a=s_ext(_cy(y,z,lm,64.4),x,34,79.4,1.6)
        for q in(L1,L2):a=smin(a,smax(np.abs(x-52)-14.5,s_cap(0*x,y,z,(0,*(lm+(q-lm)*.6)),(0,*q),15,7.2),1.2),4)
        d=smin(d,a,5);d=smin(d,s_ext(_cy(y,z,A_(-15,352),8.2),x,40,65.6,1.2),3);d=smin(d,s_cap(x,y,z,(54,*A_(-74,326)),(56,*A_(-58,322)),13,12),12);return smax(d,h1-y,.8)       # weicher Wulst des Tachoantriebs
    p.add(sdf_geo(right,(32,-152,-46),(82,84,100),1.6,tris=6200,kante=22.),m)
    zz=A_(0,377)[1],A_(0,257)[1];ff=fillet([(h0,zz[1]-5),(h0+15,zz[1]-5),(h0+15,zz[1]+6),(h1+3,zz[1]+6),(h1+3,zz[0]),(h0,zz[0])],[2,3,3,.5,.5,3],20,True);p.add(platte(ff,34,61.4,1.4,3).xf(R_),m);p.add(platte(TGf,50,74.4,2.6,4).xf(R_),m)       # Flansch hinten, Ritzeldeckel
    if gears!=3:                                                                    # Deckel: polierte 45-Grad-Fase, vertieftes Schriftfeld
        c=(80.0,*lm);p.add(rev([(63.6,-1.5),(64.3,-.9),(64.5,0),(64.5,1.6),(63.9,2.3),(56.2,9.8),(55.2,10.2),(54.6,10.2)],128).xf(R_,c),FRAES);p.add(rev([(62.8,-1.6),(62.8,.2)],64).xf(R_,c),'gummi')
        f=ccw(fillet([(-46,-16.5),(46,-16.5),(46,16.5),(-46,16.5)],16.0,9,True)+V3([-1.,-6.5]));T=1.5;r=[(inset(f,-.63),10.2),(inset(f,-.17),10.2-T*.18),(inset(f,.35),10.2-T*.78),(inset(f,.84),10.2-T)]
        p.add(fluche(circle(54.7,128),10.2,[r[0][0]]).xf(R_,c),m);p.add(clean(grid(np.stack([np.c_[q,np.full(len(q),z)] for q,z in r],1),True,False)).xf(R_,c),FRAES);p.add(fluche(r[-1][0],10.2-T,(),3.4).xf(R_,c),m)
        p.add(wort_geo(16.,1.35,.5,71.).xf(t=(-1.,-6.5,8.5)).xf(R_,c),m)
    for q,h in((L1,66.6),(L2,66.6),(A_(-15,352),65)):p+=bolt(6,10.4,3.6,washer=True,typ='slot',m=SCHR,ms=SCHR).xf(R_,(h,*q))
    # Tachowelle: Sockel, weisse Kunststoffmutter, Metallhuelse
    q=A_(-76,319);S_=aim((0,.03,1));o=V3([66.5,*q]);p.add(lathe([(0,0),(8.8,0),(8.8,3.4),(7.4,4.4),(7.4,6),(0,6)],22,.5).xf(S_,o),GELB)
    kn=V3([((7.2+(.5 if i%2 else -.35))*math.cos(2*math.pi*i/24),(7.2+(.5 if i%2 else -.35))*math.sin(2*math.pi*i/24)) for i in range(24)]);p.add(ext(kn,5.6,16.4,.8,k=1).xf(S_,o),'keramik');p.add(lathe([(0,16),(3.6,16),(3.6,34),(3.1,35),(0,35)],14,.4).xf(S_,o),SCHR)
    # Kupplungshebel: Tonne, Seil, Fuehrungslasche
    a,b=A_(-26,387),A_(52,387.5);p.add(lathe([(0,0),(5.2,0),(5.2,17),(4.4,18),(0,18)],18,.7).xf(aim((0,-1,0)),(58,*a)),SCHR);p.add(tube([(58,*a),(58,*b)],.95,6),'stahl');p.add(lathe([(0,0),(2.6,0),(2.6,9),(1.6,10)],10,.3).xf(aim((0,1,0)),(58,*a)),SCHR)
    p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(54,a[0]-4,a[1]-9),(3,5,9),2),s_cap(x,y,z,(44,a[0]-6,a[1]-20),(54,a[0]-4,a[1]-16),6),4),(36,a[0]-16,a[1]-30),(62,a[0]+6,a[1]+2),1.5,tris=420),GELB)
    p.add(ext(fillet([(-5,-16),(5,-16),(5,5),(-5,5)],[1,1,3,3],25,True),-6,6,.8,k=1).xf(aim((1,0,0),(0,0,1)),(58,b[0],b[1])),m);p.add(lathe([(4.2,0),(5.2,1),(5.2,5),(3.4,8),(3.4,16)],16,.5).xf(aim((0,.90,.42)),(58,b[0]+4,b[1])),SCHR)
    # Langloch mit Gummistopfen, Oelablass mit Kupferscheibe, Leerlaufkontakt, Halteschrauben
    q=A_(-2,377);p.add(ext(fillet([(-9,-3.2),(9,-3.2),(9,3.2),(-9,3.2)],3.1,20,True),0,1.6,.6,k=1).xf(aim((.25,0,1),(1,0,0))@rotm((0,0,1),90),(44,q[0],q[1]+6)),'gummi')
    p+=bolt(12,19,8,m=SCHR,ms='messing').xf(aim((0,0,-1)),(-20,-60,-32.6));p.add(lathe([(0,0),(7,0),(7,6),(5,8),(0,9)],16,.6).xf(aim((0,0,-1)),(14,-96,-31.5)),'plastik')
    for q in((30,-35),(-60,-36),(-120,-29)):p+=bolt(6,10,4,m=SCHR).xf(aim((1,0,0)),(8.8,*q));p+=bolt(6,10,4,typ='mutter',m=SCHR).xf(aim((-1,0,0)),(-13.8,*q))
    p+=bolt(8,13,6,m=SCHR).xf(aim((-1,0,0)),(-20,*LG));p+=bolt(8,13,6,typ='mutter',m=SCHR).xf(aim((1,0,0)),(20,*LG));return p
def welle(o,amp,seed):
    """Kontur minimal unruhig machen (Sandguss)"""
    r=np.random.default_rng(seed);n=len(o);a=np.arange(n)*2*math.pi/n;d=sum(r.uniform(-1,1)*np.sin(k*a+r.uniform(0,6.3)) for k in(2,3,5,7,11))*amp*.5;o=ccw(o);T=np.roll(o,-1,0)-np.roll(o,1,0);return o+T[:,::-1]*[1,-1]/np.linalg.norm(T,axis=1,keepdims=True)*d[:,None]
def rippe(o,w,kante=1.25,wurzel=2.5,innen=.58,seed=0,n=60,mk='alu',m='motor',schief=.0035):
    """gegossene Kuehlrippe quer zur Zylinderachse: blanke, runde Kante, nach innen dicker (Gussschraege), leicht ungleich. o = Umriss (x,v), w = Mitte"""
    r=np.random.default_rng(400+seed);o=resample(ccw(o),n,True);o=welle(o,.42,seed);c=o.mean(0);w=w+r.uniform(-.28,.28);kx,ky=r.uniform(-schief,schief,2);hz=lambda q,h:np.c_[q,w+h+q[:,0]*kx+q[:,1]*ky]
    k=kante;e=[(1.1,-k),(.26,-k*.70),(0,0),(.26,k*.70),(1.1,k)];p=P((grid(np.stack([hz(inset(o,d),h) for d,h in e],1),True,False),mk,None));i=c+(o-c)*innen;j=c+(o-c)*.80
    p.add(grid(np.stack([hz(i,-wurzel),hz(j,-(wurzel+k)*.5),hz(inset(o,1.1),-k)],1),True,False),m);p.add(grid(np.stack([hz(inset(o,1.1),k),hz(j,(wurzel+k)*.5),hz(i,wurzel)],1),True,False),m);return p
KZ={'stock':dict(n=6,w0=96.,st=12.4,wx=55,wv=62,m=RIPP,h=RIPP,txt=None),'60':dict(n=7,w0=94.,st=10.7,wx=57,wv=64,m=RIPP,h=RIPP,txt='60'),'70':dict(n=8,w0=84.,st=8.6,wx=59,wv=66,m='schwarz',h='alu',txt='70'),
    '90':dict(n=9,w0=84.,st=8.6,wx=62,wv=69,m='schwarz',h='rot',txt='90'),'125':dict(n=10,w0=84.,st=8.6,wx=68,wv=74,m='schwarz',h='messing',txt='125')}
def _kopf(kind):
    """(Verschiebung des Kopfes gegen die Serie, Sitz der Zuendkerze, Hoehe der Rippenreihe)"""
    k=KZ[kind];top=k['w0']+k['st']*(k['n']-1);d=top-(158. if kind in('stock','60') else 144.);return d,(d+189. if kind in('stock','60') else d+150+(5 if kind=='70' else 6)*9.2-6),top
KDUNKEL='gummi'                              # verrusster Grund zwischen den Rippen
KROST=mt('grauguss','heiss')
def cylinder(kind='stock'):
    """Zylinder + Kopf in Fahrzeuglage (30 Grad nach vorn geneigt)"""
    from shapely.geometry import Polygon,box
    K=KZ[kind];p=P();n,wx,wv=K['n'],K['wx'],K['wv'];w0,st=K['w0'],K['st'];d,zk,top=_kopf(kind);serie=kind in('stock','60');sd=dict(zip(KZ,range(5)))[kind]*20
    # Laufbuchse, Fussflansch, Stege: dunkel, damit zwischen den Rippen Tiefe entsteht
    p.add(rev([(38,60),(38,top+12)],44).xf(t=(0,-5,0)),KDUNKEL if serie else K['m']);p.add(ext(rrect(92,92,10),72,79.5,1.4,k=2).xf(t=(0,-3,0)),K['m']);p.add(ext(rrect(93,93,10),79.5,80.4,0,k=1).xf(t=(0,-3,0)),'gummi')
    for sx in(1,-1):
        for v in(-52,38):p.add(ext(rrect(9,12,3),84,top+8,1).xf(t=(sx*(wx-14.5),v,0)),KDUNKEL if serie else K['m'])
        for sv in(1,-1):p+=bolt(7,12,6,typ='mutter').xf(t=(sx*38,sv*38-3,79.5))
    p.add(ext(rrect(56,82,8),62,top+4,1).xf(t=(0,-4,0)),KDUNKEL if serie else K['m'])
    vorn=lambda i:(np.interp(w0+i*st,[96,108,121,133,158],[38,47,55,57,59]) if serie else wv)
    for i in range(n):
        f=vorn(i);r=wv+2 if serie else wv;s=1 if serie else 1-.05*max(0,(2-i))/2
        o=fillet([(-wx,-r),(wx,-r),(wx,f-14),(wx*.70,f),(-wx*.70,f),(-wx,f-14)],[17,17,9,9,9,9],10,True)*s
        p+=rippe(o,w0+i*st,1.25 if serie else 1.1,2.6 if serie else 1.7,.60,sd+i,mk='alu',m=K['m'])
    # Auslassstutzen und Einlassstutzen am Zylinder
    ax_,av,aw=AUSLASS;p.add(ext(rrect(50,44,9),aw-19,aw+17,3,k=2).xf(t=(0,av-30,0)),K['m']);p.add(ext(rrect(48,50,8),104,128,2).xf(t=(0,-wv+20,0)),K['m'])
    p=zy(p);c=zp(0,-wv-4,116);fo=fillet([(-30,-9),(-20,-15),(20,-15),(30,-9),(30,9),(20,15),(-20,15),(-30,9)],4,12,True);p.add(ext(fo,0,6.4,1.2,k=2).xf(aim(-ZF[:,1],ZF[:,2]),c),'motor');p.add(ext(inset(ccw(fo),-.5),-1.2,.1,0,k=1).xf(aim(-ZF[:,1],ZF[:,2]),c),'gummi')
    for s in(1,-1):p+=bolt(6,typ='mutter').xf(aim(-ZF[:,1]),c+[s*24,0,0]-ZF[:,1]*6.4)
    # Ueberwurfmutter des Kruemmers: 46 breit, 20 hoch, Hakenschluesselnuten, verrostet
    c=zp(ax_,av-6,aw);q=[]
    for i in range(72):a=2*math.pi*i/72;q.append((23.2-(2.4 if i%12 in(5,6,7) else 0))*V3([math.cos(a),math.sin(a)]))
    p.add(ext(V3(q),0,17,1.5,k=2).xf(aim(ZF[:,1]),c),KROST,.15);p.add(lathe([(24.6,-3),(25.4,-2),(25.4,1.6),(24,2.6),(18,2.6)],44,.6).xf(aim(ZF[:,1]),c),KROST,.1);p.add(lathe([(20.4,16.5),(20.4,18.6),(18.6,20),(14.6,20),(14.6,8)],36,.7).xf(aim(ZF[:,1]),c),KROST,.3)
    # ---- Kopf
    h=P()
    if serie:
        k=wx/55.;lo=d+167.;m=K['h'];F=V3([[0,0,1.],[1,0,0],[0,1,0]])
        S0=fillet([(-61,167),(50,167),(62,181),(62,198),(49,219),(-57,219),(-61,213)],[9,14,9,13,13,12,8],9,True)*[wv/62.,1]+[0,d];ST=[(-80,183),(15,183),(80,213.3)]                          # Seitenplatte und Stufenlinie (v,w)
        h.add(ext(rrect(wx*1.72,wv*1.72,12),d+161,d+190,3,k=2).xf(t=(0,-1,0)),m);h.add(ext(rrect(wx*1.5,wv*1.5,10),d+156,d+163,1).xf(t=(0,-3,0)),KDUNKEL);pg=Polygon(S0)
        stufe=lambda y:np.interp(y,[q[0] for q in ST],[q[1]+d for q in ST]);R3=V3([[0,0,1.],[1,0,0],[0,1,0]]);ob=pg.intersection(Polygon([(ST[0][0],ST[0][1]+d),(ST[1][0],ST[1][1]+d),(ST[2][0],ST[2][1]+d),(120,d+300),(-120,d+300)]));e_=lambda q:V3(q.exterior.coords)[:-1]
        gr=platte(ccw(S0),43.,51.6,1.6,3).xf(R3);go=platte(rundum(ob,0,.6,3),50.,54.2,1.3,3).xf(R3)
        for g in(gr,go):g=Geo(g.V*[k,1,1],g.T);h.add(g,m);h.add(g.mir(),m)
        v=[q for q in np.linspace(-62*wv/62.,63*wv/62.,60) if ob.buffer(-1.2).intersects(box(q-.1,stufe(q)+1.3,q+.1,stufe(q)+4))];Q=np.stack([V3([[k*51.55,q,stufe(q)-.5] for q in v]),V3([[k*53.0,q,stufe(q)-.05] for q in v]),V3([[k*54.0,q,stufe(q)+.75] for q in v]),V3([[k*54.28,q,stufe(q)+2.6] for q in v])],0);g=grid(Q);h.add(g,FRAES);h.add(g.mir(),FRAES)
        rnd=np.random.default_rng(77+sd);bas=V3(pg.intersection(box(-200,d+186,200,d+400)).exterior.coords)[:-1]
        for i in range(-6,7):
            x=i*6.7*k+rnd.uniform(-.25,.25);dh=12.*(1-(abs(i)/7.6)**2)+rnd.uniform(-.3,.3);q=bas.copy();q[:,1]+=dh*np.clip((q[:,1]-(d+205))/10,0,1);f=Polygon(q).buffer(0)
            if abs(i)<=3:f=f.difference(Polygon(circle(19,22,(1,d+203)))).difference(box(-17,d+203,20,d+400))
            if abs(i) in(1,2,4):f=f.difference(box(30,d+223,45,d+400))                                                                 # Aussparung ueber der Stiftschraube
            for g in(f.geoms if hasattr(f,'geoms') else [f]):
                if g.area>50:h.add(ext(V3(g.exterior.coords)[:-1],x-1.15,x+1.15,.85,k=2).xf(F),m)
        if K['txt']:
            for s in(1,-1):h.add(text_geo(K['txt'],FB,13,.9,.5,.3).xf(aim((s,0,0)),(s*51.9*k,-44,d+202)),m)
        for sx in(1,-1):
            for v in(-34,37):h+=bolt(7,12,6,typ='mutter').xf(t=(sx*17,v,d+203))
    else:
        z=d+150;m=6 if kind!='70' else 5
        for i in range(m):q=superell(wx*(.99-.035*i),wv*(.99-.035*i),3.4,76);h+=rippe(q,z+1.7+i*9.2,1.5,2.4,.6,sd+50+i,mk='alu' if K['h']=='alu' else K['h'],m=K['h'],schief=.0008)
        h.add(lathe([(42,z-4),(42,z+m*9.2-4),(26,z+m*9.2+3),(16,z+m*9.2+3),(14,z+m*9.2-6),(0,z+m*9.2-6)],40,1.2),K['h'])
        for a in range(8):t=rad(a*45+22.5);h+=bolt(6,10,6.5,typ='inbus').xf(t=(34*math.cos(t),34*math.sin(t),z+m*9.2-3.6))
    # Zuendkerze + schwarzer Winkelstecker
    pl=P();pl.add(lathe([(9,0),(9,3),(7,4)],16,.4),'stahl');pl.add(hexa(20.8,11,1.2).xf(t=(0,0,3)),'stahl');pl.add(lathe([(6.4,14),(6.2,20),(5.2,22),(5.2,30),(3,32)],16,.8),'keramik')
    pl.add(kerzenstecker(),'gummi');pl.add(rev([(10.6,23.5),(11.0,24.3),(11.0,27),(10.6,27.8)],24),'gummi');e,ed=_KE;pl.add(rev([(6.4,-4),(6.9,-3),(6.9,0),(5.4,2),(3.8,3)],16).xf(aim(ed),e),'gummi')
    h+=pl.xf(_KM,(0,1,zk));return p+zy(h)
_KM=rotm((0,0,1),-24)@rotm((1,0,0),-5);_KE=(V3([0,-31,58.]),unit((0,-.96,.28)))
@cached
def kerzenstecker():
    return sdf_geo(lambda x,y,z:smin(smin(s_cyl(x,y,z,(0,0,21),(0,0,58),10.2,3.5),s_cap(x,y,z,(0,0,52),(0,-29,57.5),8.8,6.8),5),np.maximum(np.abs(x)-1.6,s_cap(0*x,y,z,(0,3,28),(0,-20,60),9.5,7.5)),2),(-14,-42,17),(14,14,72),1.5,tris=1500)
def plug_end(kind='stock'):
    """Kabelaustritt am Kerzenstecker (Motorbezug) -> (Punkt, Richtung)"""
    return ZF@(_KM@_KE[0]+[0,1,_kopf(kind)[1]]),ZF@(_KM@_KE[1])
INTAKE=(zp(0,-66,116),V3([0,-32.,144.]))
def manifold(rr=13.5):
    """Ansaugstutzen: gegossener Bogen, Klemmschelle am Vergaser, Isolierflansch"""
    a=INTAKE[0]-ZF[:,1]*0;b=INTAKE[1];p=P((tube(spline([a,a-ZF[:,1]*10,(0,a[1]*.35+b[1]*.5-6,b[2]-4),b+[0,7,0],b],20),[(0,rr+3.4),(.16,rr+1.2),(.32,rr),(.8,rr),(1,rr)],24,caps=None),'motor',None));p.add(tube([b+[0,11,0],b+[0,1.2,0]],rr+3.2,24,bev=1.2),'motor');p.add(tube([b+[0,1.2,0],b+[0,-1.0,0]],rr+4,24,bev=.2),KROST,.4)
    p.add(ext(rrect(9,20,2.5),-4.2,4.2,1,k=1).xf(aim((0,1,0),(0,0,1)),b+[0,6,rr+5]),'motor');p.add(ext(rrect(1.6,16,.3),-4.6,4.6,0).xf(aim((0,1,0),(0,0,1)),b+[0,6,rr+8]),'schwarz');p+=bolt(5,8.4,4).xf(aim((1,0,0)),b+[4.5,6,rr+10]);p+=bolt(5,8.4,4,typ='mutter').xf(aim((-1,0,0)),b+[-4.5,6,rr+10]);return p
NEIG=.185                                                                          # Mischkammer lehnt sich gut 10 Grad nach vorn
def _lehn(g):
    V=g.V.copy();V[:,1]+=NEIG*V[:,2];return Geo(V,g.T,g.UV)
@cached
def carb(kind='stock'):
    """BVF 16N1 bzw. Tuningvergaser. Ursprung = Bohrungsmitte, +y = Motorseite, z hoch. Anschluss vorn y=36, hinten y=-34"""
    p=P();s={'stock':1,'19':1.07,'21':1.14,'28':1.26}[kind];big=kind=='28';m='motor' if not big else 'schwarz';T=12.;hk=40 if not big else 48
    def f(x,y,z):
        yy=y-NEIG*z;d=s_cyl(x,y,z,(0,-34,0),(0,28,0),14.6,1.6);d=smin(d,s_cyl(x,y,z,(0,-34,0),(0,-24,0),18.4,1.4),3)
        d=smin(d,s_cyl(x,yy,z,(0,T,-14),(0,T,hk),15.4 if not big else 17.5,1.4),4);d=smin(d,s_cyl(x,yy,z,(0,T,hk-6),(0,T,hk),16.6 if not big else 18.6,.8),1.5)
        fl=smax(np.sqrt(x*x+((yy-6)*.93)**2)-25.2,np.abs(z+15.5)-2.3,.8);d=smin(d,fl,2.2);d=smin(d,s_box(x,yy,z,(0,4,-9),(15,21,7),4),4)
        d=smin(d,s_cyl(x,yy,z,(0,-9,-12),(0,-9,30),7.6,1.2),3);d=smin(d,s_cyl(x,yy,z,(0,-9,24),(0,-9,31),9.2,.8),1.5)                     # Startvergaser
        d=smin(d,s_cyl(x,yy,z,(-15,-3,-6),(-15,-3,17),6,1.2),3);d=smin(d,s_cyl(x,yy,z,(10,8,4),(24,8,9),4.8,1),2.5);d=smin(d,s_cyl(x,yy,z,(10,-6,-3),(25,-6,-3),5.4,1),2.5)
        d=smin(d,s_cyl(x,y,z,(0,26,0),(0,37,0),18.2,1.4),2);d=smin(d,s_box(x,y,z,(0,31,18.5),(4.6,4.2,7),1.2),1.6)                         # Klemmstutzen vorn
        d=smin(d,s_box(x,yy,z,(17.4,16,-7),(2.2,9,1.2),.8),1.6);return smin(d,s_box(x,yy,z,(-16.4,14,6),(2.4,1.4,12),.8),1.6)
    p.add(sdf_geo(f,(-30,-38,-20),(30,42,hk+4),1.35,tris=5400),m)
    def bowl(x,y,z):
        yy=y-NEIG*z;r=np.sqrt(x*x+((yy-6)*.95)**2);d=smax(smax(r-23.2,np.sqrt(x*x+(yy-6)**2+(z+17)**2)-28.4,7),z+18.6,1);d=smin(d,smax(r-25.0,np.abs(z+20.4)-1.8,.8),1.6)
        for sx in(1,-1):d=smin(d,s_cyl(x,yy,z,(sx*20.4,sx*12+6,-23),(sx*20.4,sx*12+6,-18.7),4.8,.8),1.6)
        return smin(d,s_cyl(x,yy,z,(0,6,-48.4),(0,6,-40),6.4,1),2.4)
    p.add(sdf_geo(bowl,(-28,-30,-52),(28,34,-16),1.35,tris=3200),m);L=lambda q:V3([q[0],q[1]+NEIG*q[2],q[2]]);up=unit((0,NEIG,1))
    gd=circle(25.4,48);p.add(_lehn(ext(gd/[1,.93]+[0,6],-18.6,-17.7,0,k=1)),'gummi')
    # Deckelverschraubung mit Raendel, Tuelle
    r0=16.2 if not big else 18.2;kn=V3([((r0+(.45 if i%2 else -.45))*math.cos(2*math.pi*i/56),(r0+(.45 if i%2 else -.45))*math.sin(2*math.pi*i/56)) for i in range(56)]);M=aim(up,(0,1,0));o=L((0,T,hk+.6));mk={'stock':m,'19':'messing'}.get(kind,'rot')
    p.add(rev([(r0-1.4,-1.2),(r0-1.4,0)],36).xf(M,o),'schwarz');p.add(ext(kn*.86 if kind=='stock' else kn,0,11.5,1.3,k=2).xf(M,o),mk);p.add(lathe([(12,11),(10.4,13.6),(6.4,14.6),(6.4,19),(4.6,19.8),(0,19.8)],28,.7).xf(M,o),mk)
    p.add(lathe([(6.9,16.6),(7.3,17.6),(7.1,22),(6.2,24),(6.6,31),(5.4,40),(4.4,46),(3.4,48)],18,.7).xf(M,o),'gummi')
    q=L((0,-9,31));p.add(hexa(13,6,1).xf(M,q),m);p.add(lathe([(6,5.6),(6.4,8),(6.1,15),(4.6,18),(4.6,25),(3.1,31),(2.6,33)],16,.6).xf(M,q),'gummi')
    # Duesen- und Einstellschrauben, Feder, Stiftschrauben, Ablassschraube
    p+=bolt(5,8,3.2,washer=False,typ='slot',m='messing').xf(aim((1,0,0)),L((25,-6,-3)));p+=bolt(4.4,7,5,washer=False,typ='slot',m='messing').xf(aim((1,0,.36)),L((26.8,8,10)));p.add(spring(L((22.6,8,8.4)),L((26.8,8,10)),3.4,.5,4,5,8),'stahl')
    for sx in(1,-1):p+=bolt(4,7.2,3,typ='slot').xf(aim((0,0,1)),L((sx*20.4,sx*12+6,-13.1)));p+=bolt(4,7,2.4,typ='mutter',washer=False).xf(aim((0,0,-1)),L((sx*20.4,sx*12+6,-23)))
    p+=bolt(8,12.4,4,typ='hex',m='messing').xf(aim((0,0,-1)),L((0,6,-48.2)));p+=bolt(5,8.4,4).xf(aim((1,0,0)),(4.6,31,21.6));p+=bolt(5,8.4,4,typ='mutter').xf(aim((-1,0,0)),(-4.6,31,21.6))
    q=L((-15,-3,17));p.add(lathe([(0,0),(3.4,0),(3.4,4),(4.1,5),(3.3,7),(4.1,9),(3.2,11),(3,14),(0,14)],14,.4).xf(M,q),'messing')
    p.add(text_geo('16 N 1',FX,5.2,.6,.4,.2,seg=2).xf(aim((1,0,0),(0,NEIG,1)),L((14.9,T,24))),m) if kind=='stock' else None
    return p.xf(t=(0,0,0),S=(s,s,s))
def carb_top(kind='stock'):
    """-> Gaszug, Startzug, Benzinstutzen (Vergaserbezug)"""
    s={'stock':1,'19':1.07,'21':1.14,'28':1.26}[kind];h=40 if kind!='28' else 48;L=lambda x,y,z:V3([x,y+NEIG*z,z])*s;return L(0,12,h+48),L(0,-9,63),L(-15,-3,29)
def cone_filter():
    """Sportluftfilter: Kegel mit Chromkappe, Ursprung = Vergaseranschluss, zeigt nach -y"""
    p=P();n=60;rows=[]
    for y,r in((0,30),(-4,31),(-58,24),(-62,23)):
        a=np.arange(n)*2*math.pi/n;rr=r+np.where(np.arange(n)%2,2.4,-1.2)*(1 if -60<y<-1 else .2);rows.append(np.stack([rr*np.cos(a),np.full(n,y),rr*np.sin(a)],1))
    p.add(loft(rows),'rot');q=lathe([(0,0),(17,0),(21,2),(33,3),(33.5,8),(32,10),(0,10)],36,1).xf(aim((0,-1,0)),(0,6,0));p.add(q,'gummi')
    p.add(lathe([(26.5,60),(26.5,67),(22,71),(0,72)],36,1.5).xf(aim((0,-1,0))),'chrom');p.add(tube([(0,20,0),(0,0,0)],20,24),'gummi');p.add(rev([(21.4,-8),(21.4,0)],28).xf(aim((0,-1,0)),(0,8,0)),'stahl');return p

# ================================================================ Gabel  (lokal "Gabelbezug": Achse = Ursprung, z' entlang Holm nach oben, y' nach vorn, Holme bei x=+-HX)
HX=85.0;OFF=45.0                                                                   # Holmabstand/2, Versatz zur Lenkachse (Lenkachse bei y'=-OFF)
def fork_uppers(kind='stock',ztop=712,zlow=522,zin=120):
    """Standrohre (Teil von steer)"""
    p=P();tube_m='chrom' if kind=='stock' else 'messing';km=SCHR if kind=='stock' else 'rot'
    leg=P();leg.add(rev([(16,zin),(16,ztop)],36),tube_m);leg.add(lathe([(17.5,ztop-1),(17.5,ztop+3),(16.4,ztop+4.2),(13,ztop+4.6),(13,ztop+6),(0,ztop+6)],32,.8),'chrom' if kind=='stock' else 'rot')
    leg.add(hexa(19,6.5,1.).xf(rotm((0,0,1),11),(0,0,ztop+5.6)),km,.25 if kind=='stock' else None);leg.add(rev([(4,ztop+12),(3.6,ztop+13.4),(0,ztop+13.6)],12),km,.25 if kind=='stock' else None)
    if kind!='stock':
        for k in range(4):leg.add(rev([(16.15,560+k*30),(16.15,561.5+k*30)],24),'schwarz')
    p+=leg.xf(t=(HX,0,0))+leg.xf(rotm((0,0,1),37),(-HX,0,0));return p
@cached
def fork_bridges(ztop=712,zlow=522,m='schwarz'):
    p=P()
    def up(x,y,z):
        X=np.abs(x);d=s_ext(np.sqrt((X-HX)**2+y*y)-23,z,ztop-25,ztop-3,3);d=smin(d,s_ext(np.sqrt(x*x+(y+OFF)**2)-31,z,ztop-22,ztop-1,3),6);t=np.clip(X/HX,0,1);d=smin(d,smax(np.abs(y+OFF*(1-t))*.88-(18-4*t),smax(np.abs(z-ztop+13)-7,X-HX,3),3),8)
        d=smax(d,-(np.sqrt((X-HX)**2+y*y)-16.2),.8);d=smin(d,s_box(X,y,z,(HX+2,-26,ztop-14),(8,7,8),2.5),3);return d
    p.add(sdf_geo(up,(-112,-82,ztop-28),(112,30,ztop+3),2.2,tris=1700),m)
    def lo(x,y,z):
        X=np.abs(x);d=s_ext(np.sqrt((X-HX)**2+y*y)-24,z,zlow-20,zlow+20,3);t=np.clip(X/HX,0,1);d=smin(d,smax(np.abs(y+OFF*(1-t))*.88-(20-3*t),smax(np.abs(z-zlow)-13,X-HX,3),4),9);d=smin(d,s_cyl(x,y,z,(0,-OFF,zlow-16),(0,-OFF,zlow+16),27,3),6)
        d=smax(d,-(np.sqrt((X-HX)**2+y*y)-16.2),.8);d=smin(d,s_box(X,y,z,(HX,-28,zlow),(8,8,13),2.5),3);return d
    p.add(sdf_geo(lo,(-112,-78,zlow-24),(112,30,zlow+24),2.3,tris=1700),m)
    for s in(1,-1):p+=bolt(8,13,5).xf(aim((s,0,0)),(s*(HX+9),-27,ztop-14));p+=bolt(8,13,5).xf(aim((s,0,0)),(s*(HX+7),-29,zlow))
    # Steuerrohr-Mutter + Gummikappe
    p.add(lathe([(30,ztop-3),(30,ztop+7),(27,ztop+10),(20,ztop+11),(17,ztop+8),(13,ztop+3),(0,ztop+3)],32,1).xf(t=(0,-OFF,0)),'gummi')
    return p
@cached
def fork_lowers(kind='stock',ztub=262,clampz=203):
    """Tauchrohre mit Achsklemmung und Staubmanschette (Teil von fork_lower)"""
    p=P();m={'stock':GABEL,'sport':'schwarz'}[kind]
    p.add(rev([(20.6,24),(20.5,70),(20.0,90),(20.0,ztub+2),(20.6,ztub+10),(20.6,ztub+20),(16.4,ztub+20)] if kind=='stock' else [(20.6,24),(20.5,70),(20.0,90),(20.0,ztub-16),(21.4,ztub-12),(22.6,ztub-9),(22.6,ztub-1),(21.8,ztub),(16.4,ztub)],40),m)                            # gedrehtes Tauchrohr
    def fuss(x,y,z):
        r=np.sqrt(x*x+y*y);d=smax(r-20.9,np.abs(z-20)-24,4);d=smin(d,s_box(x,y,z,(0,-1,-7),(19,17,20),5),7);d=smin(d,s_cyl(x,y,z,(-22,0,0),(20,0,0),17.5,2.4),6)
        d=smin(d,s_box(x,y,z,(0,-23,-4),(8.5,9,10),3),5);d=smax(d,-(np.sqrt(y*y+z*z)-6.4),.8);return smax(d,-s_box(x,y,z,(0,-24,0),(30,20,1.1),.3),.6)               # Klemmschlitz hinten
    p.add(sdf_geo(fuss,(-26,-36,-30),(26,26,50),1.7,tris=2200),m)
    for z in(118,):p.add(ext(rrect(1.2,150,.5),19.6,20.9,.5,k=1).xf(aim((0,-1,0),(0,0,1)),(0,0,z+12)),m)                                                             # Naht des Gussteils
    if kind=='stock':
        L=[(20.4,ztub+13),(24.7,ztub+13),(26.0,ztub+29),(23.9,ztub+29.4),(22.9,ztub+32),(19.0,ztub+45),(18.3,ztub+48.4),(16.1,ztub+48.8)];p.add(rev(fillet(L,[0,1.6,1.8,.8,2,3,1.2,0],20),44),'gummi')
    else:
        pr=[(24,ztub-6)]
        for i in range(11):z=ztub+i*11.5;pr+=[(25.5,z+2),(25.5,z+5),(19.5,z+8.5),(19.5,z+10)]
        pr+=[(21,ztub+128),(20,ztub+133),(16.3,ztub+134)];p.add(lathe(pr,30,2,45),'gummi')
        for z in(60,140):p.add(lathe([(21.0,z),(23,z+1),(23,z+6),(21.0,z+7)],30,.4),'rot')
    L=p;p=L.xf(t=(HX,0,0))+L.mir().xf(t=(-HX,0,0));mk=GABEL if kind=='stock' else 'rot'
    for s in(1,-1):                                                                 # Schellen des Schutzblechs: zwei Halbschalen mit Schrauben
        c=P((lathe([(20.0,clampz-11),(24.0,clampz-11),(24.4,clampz+4),(24.0,clampz+22),(20.0,clampz+22)],36,1.4),mk,None))
        for a in(1,-1):
            for q in(1,-1):c.add(ext(fillet([(-4,-14),(11,-9),(11,9),(-4,14)],[1,4,4,1],20,True),-3.6,3.6,1.1,k=2).xf(aim((s*q,0,0),(0,0,1)),(s*q*4.6,a*27,clampz+6)) if a*q*s<0 else ext(fillet([(-11,-9),(4,-14),(4,14),(-11,9)],[4,1,1,4],20,True),-3.6,3.6,1.1,k=2).xf(aim((s*q,0,0),(0,0,1)),(s*q*4.6,a*27,clampz+6)),mk)
            c+=bolt(6,10,4,dreh=23+a*31+s*9).xf(aim((s,0,0)),(s*8.2,a*30,clampz+6));c+=bolt(6,10,4.6,typ='mutter',ueber=5,dreh=a*17+s*5).xf(aim((-s,0,0)),(-s*8.2,a*30,clampz+6))
        p+=c.xf(t=(s*HX,0,0))
    # Steckachse: SW19, Scheibe D 26, 8 mm Gewinde; Klemmschrauben
    p.add(rev([(6,-HX-26),(6,HX+24)],16).xf(AX),SCHR,.3)
    for s in(1,-1):
        p.add(rev([(13,0),(13,2.0),(12.3,2.6),(6,2.6)],28).xf(aim((s,0,0)),(s*(HX+20.2),0,0)),SCHR,.45);p+=(bolt(12,19,9.5,typ='hex',washer=False,dreh=12) if s>0 else bolt(12,19,10,typ='mutter',washer=False,ueber=8,dreh=41)).xf(aim((s,0,0)),(s*(HX+22.8),0,0));p+=bolt(8,13,5.4).xf(aim((0,0,-1)),(s*HX,-25,-14));p+=bolt(8,13,6,typ='mutter').xf(aim((0,0,1)),(s*HX,-25,6))
        p.add(lathe([(9.5,33.5),(9.5,HX-20)],22,0).xf(aim((s,0,0))),SCHR,.5);p.add(rev([(9.6,40),(15.5,41),(15.5,46),(9.6,47)],26).xf(aim((s,0,0))),'gummi')
    if kind=='sport':  # Gabelbruecke (Stabi)
        q=[(-HX,30,clampz+22),(-HX*.72,44,clampz+62),(0,48,clampz+74),(HX*.72,44,clampz+62),(HX,30,clampz+22)];p.add(sweep(spline(q,24),rrect(9,26,3),up=(0,1,0)),'rot')
    return p
def feder_(z0,z1,R,r,wind,n=9,per=26,enden=1.1):
    """Schraubenfeder mit angelegten, flach geschliffenen Endwindungen (z0 unten, z1 oben), Achse z"""
    N=wind+2*enden;m=int(N*per);t=np.linspace(0,N,m+1);h=z1-z0-2*r;g=(h-2*enden*2.05*r)/max(wind,.1);st=np.where((t<enden)|(t>N-enden),2.05*r,g);k=np.ones(7)/7;st=np.convolve(np.pad(st,3,'edge'),k,'valid');z=np.concatenate([[0],np.cumsum((st[1:]+st[:-1])/2*np.diff(t))]);z=z0+r+z*h/z[-1]
    a=t*2*math.pi;V=np.stack([R*np.cos(a),R*np.sin(a),z],1);rr=np.full(m+1,r);e=np.linspace(.45,1,per//2);rr[:len(e)]*=e;rr[-len(e):]*=e[::-1];return tube(V,rr,n,caps='flat',exakt=True)
# ================================================================ Federbeine (lokal: oberes Auge = Ursprung, Daempfer entlang -z, L = Augenabstand; x = Seite)
def shock(kind,L,xs,bauart='feder'):
    """-> dict(o=oberer Teil, u=unterer Teil (Ursprung unteres Auge bei z=-L), f=Feder (zwischen zf0 und zf1), zf=(zf0,zf1)).
    bauart (nur Serie): 'feder' = offene schwarze Feder (S51 N 1980), 'huelse' = verchromte Huelse oben, schwarzes Rohr unten (S51 B 1987), 'schwarz' = dasselbe mit schwarzer Huelse (Schwalbe)"""
    o=P();u=P();f=P();EIS='schwarz'
    if kind=='stock' and bauart in('huelse','schwarz'):
        zs=-L*.565;hm='chrom' if bauart=='huelse' else 'schwarz';o.add(rev(fillet([(23.0,zs+2.2),(23.6,zs-.4),(24.8,zs-.6),(25.4,zs+.6),(25.4,-26),(23.4,-18.5),(17,-15),(11,-13.6),(11,-12)],[0,.4,.4,.6,3,4,3,0,0],20),56),hm);o.add(rev([(23.0,zs+2.2),(23.0,-28)],40).flip(),'schwarz');o.add(rev([(17.4,zs+6),(23.1,zs+6)],36).flip(),'gummi')
        o.add(rev([(25.42,zs+9),(25.75,zs+9.6),(25.75,zs+10.6),(25.42,zs+11.2)],48),hm);zf=(-32,-L*.60)
        u.add(rev(fillet([(0,-L+9),(13,-L+9),(17.4,-L+13),(18.4,-L+18),(18.4,-L*.40),(16,-L*.39),(6.5,-L*.39)],[0,2,4,4,1,1,0],12),40),'schwarz');u.add(rev([(18.5,-L+26),(19.1,-L+26.6),(19.1,-L+30),(18.5,-L+30.6)],36),'schwarz');u.add(rev([(18.45,zs-7),(20.4,zs-6),(20.8,zs-2),(20.0,zs+3)],36),'gummi')
        f.add(feder_(zf[1],zf[0],20.3,1.6,7,5,12),'feder')
    elif kind=='stock':
        zf=(-24,-L*.585);o.add(rev(fillet([(23.6,-33),(24.6,-32),(24.6,-19),(22.6,-14.4),(15,-12.4),(0,-12)],[0,1,3,3,1,0],14),44),'alu');o.add(rev([(6,-L*.75),(6,-26)],16),'chrom');o.add(rev([(17,-27),(23.7,-27)],36).flip(),'schwarz')
        u.add(rev(fillet([(0,-L+10),(15,-L+10),(18.6,-L+14),(18.9,-L*.62-8),(24.6,-L*.62-5),(25.4,-L*.62),(24.2,-L*.62+4),(17,-L*.62+4.4),(15.6,-L*.60),(15.6,-L*.34),(13,-L*.33),(6.5,-L*.33)],[0,2,4,3,1.5,1.5,1,1,1,2,1,0],10),40),'schwarz');u.add(rev([(6.4,-L*.335),(9.5,-L*.33),(9.5,-L*.31),(6.4,-L*.305)],20),'gummi')
        f.add(feder_(zf[1],zf[0],22.0,2.75,14.5,9,24),'feder')
    elif kind=='sport':
        o.add(lathe([(0,-12),(24,-12),(26,-15),(26,-22),(22,-26),(12,-30)][::-1],36,1),'rot');o.add(rev([(6,-L*.72),(6,-28)],16),'chrom');zf=(-24,-L*.70)
        u.add(lathe([(0,-L+10),(15,-L+10),(18,-L+15),(18,-L*.74),(26,-L*.72),(26,-L*.70),(20,-L*.695),(20,-L*.42),(18,-L*.40),(6.5,-L*.40)],36,1),'alu');f.add(feder_(zf[1],zf[0],23,4.4,6.2,9,26),'feder')
        for k in range(5):u.add(rev([(20.15,-L*.68+k*5),(20.8,-L*.68+k*5+1.2),(20.15,-L*.68+k*5+2.4)],28),'alu')
        u.add(ext(V3([((25+(1.6 if i%2 else 0))*math.cos(2*math.pi*i/24),(25+(1.6 if i%2 else 0))*math.sin(2*math.pi*i/24)) for i in range(24)]),-L*.735,-L*.70-1,1,k=1),'rot')
    else:
        o.add(lathe([(0,-10),(24,-10),(27,-14),(27,-22),(22,-28),(14,-32)][::-1],36,1),'alu');o.add(rev([(7,-L*.74),(7,-28)],16),'chrom');zf=(-25,-L*.80)
        u.add(lathe([(0,-L+10),(16,-L+10),(19,-L+14),(19,-L*.83),(28,-L*.81),(28,-L*.795),(21,-L*.79),(21,-L*.45),(18,-L*.43),(7.5,-L*.43)],36,1),'schwarz');f.add(feder_(zf[1],zf[0],25.5,5.2,6.4,10,26),'feder')
        o.add(tube([(0,-34,-34),(0,-34,-124)],15,24,bev=4),'rot');o.add(tube([(0,0,-20),(0,-20,-26),(0,-34,-36)],6,10,fil=8),'alu')   # Ausgleichsbehaelter
        for z in(-60,-100):o.add(rev([(15.6,z-4),(15.6,z+4)],24).xf(t=(0,-34,0)),'schwarz')
    eye=lambda z:P((lathe([(8.6,-12),(13.8,-12),(13.8,12),(8.6,12)],30,1.6).xf(AX,(0,0,z)),EIS if kind!='sport' else 'alu',None),(rev([(5.5,-14.6),(8.6,-14.8),(10.2,-14.0),(10.2,-12.2),(8.8,-11.6)],22).xf(AX,(0,0,z)),'gummi',None),(rev([(8.8,11.6),(10.2,12.2),(10.2,14.0),(8.6,14.8),(5.5,14.6)],22).xf(AX,(0,0,z)),'gummi',None))
    b=lambda z:P((rev([(14,0),(14,1.8),(13.2,2.5),(5,2.5)],26).xf(AX,(14.9,0,z)),SCHR,.35))+onx(bolt(10,17,7.5,typ='mutter',washer=False,ueber=5),(17.4,0,z));o+=eye(0)+b(0);u+=eye(-L)+b(-L)
    two=lambda q:q.xf(t=(xs,0,0))+q.mir().xf(t=(-xs,0,0));return dict(o=two(o),u=two(u),f=two(f),zf=zf)
# ================================================================ Lenker/Armaturen (lokal links: x=oben, y=vorn, z=aussen; rechts per Spiegelung)
def grip(L=122,kind='stock'):
    """Lenkergriff, Achse z (aussen), x = oben. stock: S-Reihe (16 Laengsrillen, 3 Stege, Bund D 50); schwalbe: feine Laengsrillen, Teller D 58"""
    if kind=='schwalbe':
        n=96;a=np.arange(n)*2*math.pi/n;gl=np.clip((np.abs(np.cos(a))-.90)*30,0,1);rl=np.where(np.arange(n)%2,.75,-.55);S=[(0,10,0),(0,28.2,0),(1.2,29,0),(4.2,29,0),(5.2,28,0),(6.4,18,0),(8.4,15.2,0),(9.6,15.0,1),(L*.36,14.8,1),(L*.40,14.7,.25),(L*.60,14.7,.25),(L*.64,14.8,1),(L-13,15.0,1),(L-12,15.2,0),(L-10,17.6,0),(L-8.4,18,0),(L-2.4,18,0),(L-.8,17.4,0),(L,15.6,0),(L+.6,0,0)]
        Q=[np.stack([(r+rl*(1-gl)*k)*np.cos(a),(r+rl*(1-gl)*k)*np.sin(a),np.full(n,z)],1) for z,r,k in S]
    else:
        n=64;a=np.arange(n)*2*math.pi/n;rl=np.where((np.arange(n)%4)<2,1.15,-.55);S=[(0,10,0),(0,23.6,0),(1,24.8,0),(3.6,25,0),(5.4,24.4,0),(7,20,0),(8.4,17.2,0)];z0=10.;fe=(L-9-z0)/4
        for k in range(4):
            a0=z0+k*fe;S+=[(a0,16.1,0),(a0+1.4,15.0,1),(a0+fe-3.6,15.0,1),(a0+fe-2.2,16.1,0)]
        S+=[(L-7.6,16.3,0),(L-6.6,18.6,0),(L-5.4,19.3,0),(L-2,19.3,0),(L-.6,18.4,0),(L,16.4,0),(L-.5,9,0),(L-1.2,0,0)];Q=[np.stack([(r+rl*k)*np.cos(a),(r+rl*k)*np.sin(a),np.full(n,z)],1) for z,r,k in S]
    return P((grid(np.stack(Q),False,True).flip(),'gummi',None))
def sstep_(a,b,x):t=np.clip((np.asarray(x,float)-a)/(b-a),0,1);return t*t*(3-2*t)
def flachstab(c,b,d,n=14,e=2.6):
    """Stab mit veraenderlichem Querschnitt in der y-z-Ebene: b = halbe Breite in der Ebene, d = halbe Dicke (x)"""
    c=V3(c,float);T=np.gradient(c,axis=0);T/=np.linalg.norm(T,axis=1,keepdims=True);N=np.stack([np.zeros(len(c)),-T[:,2],T[:,1]],1);N/=np.linalg.norm(N,axis=1,keepdims=True);a=np.arange(n)*2*math.pi/n;ca,sa=np.sign(np.cos(a))*np.abs(np.cos(a))**(2/e),np.sign(np.sin(a))*np.abs(np.sin(a))**(2/e);R=c[:,None]+N[:,None]*(ca[None,:]*np.asarray(b)[:,None])[...,None]+V3([1.,0,0])*(sa[None,:]*np.asarray(d)[:,None])[...,None]
    g=loft(list(R));q=g.V[g.T];return g if np.einsum('ij,ij->i',q[:,0]-c.mean(0),np.cross(q[:,1]-c.mean(0),q[:,2]-c.mean(0))).sum()>0 else g.flip()
@cached
def lever(m='schwarz',long=1.0,kugel=6.5,breit=7.,dick=3.5,spreiz=0.):
    """Handhebel mit Schelle; Klemme bei z=-16 (innen), flacher Hebel (14x7) mit Kugelende laeuft nach aussen vor dem Griff; spreiz = Grad, um die der Hebel vom Griff absteht"""
    p=P();pv=V3([-3,33,-22]);ml='plastik' if m=='schwarz' else m
    def per(x,y,z):
        d=smax(np.sqrt(x*x+y*y)-16.6,np.abs(z+20)-9,2);d=smin(d,s_box(x,y,z,(-2.5,22,-22),(7.5,13,8.6),3),5);d=smin(d,s_cyl(x,y,z,(-10.5,33,-22),(5.5,33,-22),8,1.5),3);d=smin(d,s_cap(x,y,z,(-2,28,-32),(-2,34,-44),5.5,5),4);d=smax(d,-s_box(x,y,z,(-3,36,-13),(4.0,15,14),.6),.6)      # Schlitz, in dem der Hebel sitzt
        d=smin(d,s_box(x,y,z,(0,-18.4,-20),(9,4.4,8.4),2),2);return smax(d,-s_box(x,y,z,(20.5-22.5,-22,-20),(.9,9,20),.2),.5)
    p.add(sdf_geo(per,(-20,-28,-54),(20,46,-6),1.6,tris=1800),ml)
    q=V3([(-3,31,-25),(-3,38,-14),(-3,46,4),(-3,53,34),(-2,52,74),(-2,46,108),(-2,47,132)],float);q[:,2]=pv[2]+(q[:,2]-pv[2])*long;w_=rad(spreiz)*sstep_(-20,30,q[:,2]);dy,dz=q[:,1]-pv[1],q[:,2]-pv[2];q[:,1],q[:,2]=pv[1]+dy*np.cos(w_)+dz*np.sin(w_),pv[2]+dz*np.cos(w_)-dy*np.sin(w_);c=spline(q,26);t=np.linspace(0,1,26);w=np.interp(t,[0,.08,.2,.45,.8,.95,1],[6.5,8,7.4,1.*breit,breit*.93,breit*.72,breit*.6]);h=np.interp(t,[0,.12,.3,.9,1],[3.4,3.6,dick,dick*.95,dick*.95]);p.add(flachstab(c,w,h),ml,None if m!='schwarz' else dict(b=None,abrieb=.35))
    e=c[-1]+unit(c[-1]-c[-3])*kugel*.75;p.add(rev(fillet([(0,-kugel)]+[(kugel*math.cos(x),kugel*math.sin(x)) for x in np.linspace(-1.3,1.3,9)]+[(0,kugel)],0),18).xf(aim(unit(c[-1]-c[-3])),e),ml)
    p+=bolt(6,10.4,3.2,typ='slot').xf(aim((1,0,0)),(5.6,33,-22));p+=bolt(6,10,4.4,typ='mutter',washer=False,ueber=2).xf(aim((-1,0,0)),(-10.6,33,-22))
    for z in(-24.5,-15.5):p+=bolt(4,7,3,typ='slot',washer=False).xf(aim((-1,0,0)),(-9.0,-19.6,z))
    p.add(gewinde(6,9).xf(aim((0,.45,-1)),(-2,34,-45)),GELB,.2);M=aim((0,.45,-1));p.add(ext(V3([((6.6+(.5 if i%2 else -.4))*math.cos(math.pi*i/10),(6.6+(.5 if i%2 else -.4))*math.sin(math.pi*i/10)) for i in range(20)]),3,8.6,.8,k=1).xf(M,(-2,34,-45)),SCHR,.3);p.add(lathe([(3.4,8),(3.9,8.6),(3.9,17.6),(3.2,18.4),(0,18.4)],14,.4).xf(M,(-2,34,-45)),SCHR,.35);return p
LEVER_CABLE=(V3([-2,41.4,-61.4]),V3([0,.41,-.91]))
@cached
def switch_left():
    """Schalterblock links: Licht, Blinker, Hupe – schwarz matt, weisse Zeichen"""
    p=P();w='dekorw';R=aim((1,0,0),(0,0,1))
    p.add(sdf_geo(lambda x,y,z:smax(smax(smin(s_box(x,y,z,(4,1,-54),(22,20,18),4.5),smax(np.sqrt(x*x+y*y)-19,np.abs(z+34)-6,2),4),-s_box(x,y,z,(27,1,-54),(3,14,13),1),1),-smax(np.abs(x-1.5)-.45,-(s_box(x,y,z,(4,1,-54),(22,20,18),4.5)+.9),.2),.3),(-22,-24,-76),(30,26,-24),1.5,tris=1900),'plastik')
    p.add(ext(rrect(9,14,2),22.5,28.0,1.4,k=2).xf(R@rotm((0,1,0),7),(0,-6,-54)),'schwarz');p.add(ext(rrect(8,15,2),22.5,27.0,1.4,k=2).xf(R@rotm((0,1,0),-6),(0,7,-54)),'schwarz');p.add(lathe([(7.4,-3),(7.4,3),(5.8,5.4),(0,5.8)],22,1.2).xf(aim((0,-1,0)),(6,-19,-54)),'schwarz')
    Q=R@rotm((0,0,1),180);p.add(text_geo('LICHT',FX,4.0,.35,.3,0,seg=2).xf(Q,(24.0,-7,-39.0)),w);p.add(text_geo('HUPE',FX,3.6,.35,.3,0,seg=2).xf(aim((0,-1,0),(1,0,0)),(-7,-18.9,-54)),w)
    for s in(1,-1):p.add(ext(V3([(0,-2.4),(3.6,0),(0,2.4)])*[1,1],0,.4,0,k=1).xf(R@rotm((0,0,1),90*s),(24.0,7,-54+s*10.6)),w)
    for z in(-68,-42):p+=bolt(4,7,2.4,typ='slot',washer=False).xf(aim((0,-1,0)),(-9,-18.6,z))
    p.add(lathe([(5.4,0),(5.0,9),(3.6,15),(3.2,22)],14,.6).xf(aim((-.5,.2,-1)),(-10,6,-70)),'gummi');return p
@cached
def throttle_right():
    """Gasgriffgehaeuse mit Kurzschlussschalter"""
    p=P();p.add(sdf_geo(lambda x,y,z:smax(smin(smin(smax(np.sqrt(x*x+y*y)-23,np.abs(z+12)-11,3),s_box(x,y,z,(2,0,-40),(18,18,15),4),6),s_cap(x,y,z,(10,14,-12),(-6,22,-14),7.5,6.5),4),-smax(np.abs(x-.5)-.45,22.0-np.sqrt(x*x+y*y),.2),.3),(-28,-26,-60),(28,34,4),1.5,tris=1700),'plastik')
    p.add(ext(rrect(11,18,2.5),16,21.6,1.6,k=2).xf(aim((1,0,0),(0,0,1))@rotm((0,1,0),6),(2,0,-40)),'rot');p.add(lathe([(0,0),(5,0),(5,5),(3.6,6),(3.6,15),(2.6,16)],14,.5).xf(aim((-.75,.4,-.5)),(-8,24,-16)),SCHR,.3);p.add(text_geo('STOP',FX,3.8,.35,.3,0,seg=2).xf(aim((1,0,0),(0,0,1))@rotm((0,0,1),180),(20.1,12.6,-40)),'dekorw')
    for z in(-16,-7):p+=bolt(4,7,2.6,typ='slot',washer=False).xf(aim((0,-1,0)),(-6,-21.4,z))
    return p
THR_CABLE=(V3([-19,30,-24]),unit((-.75,.4,-.5)))
def bar_frame(pos,out,fwd=(0,1,0)):
    """Matrix/Ort fuer Teile am linken Lenkerende (pos = Griffinnenkante)"""
    return aim(out,fwd),V3(pos,float)
def mirror_round(d=105,weg=None,mitte=(-74,8,156),blick=(.10,-1,-.06),tief=1.):
    """Rundspiegel mit Stange; lokal: Fuss = Ursprung, Stange z hoch; Glas zeigt nach -y. weg/mitte/blick = eigener Stangenverlauf, Kopfmitte, Blickrichtung; tief < 1 = flachere Schale"""
    p=P();p+=P((join([hexa(17,8,1.,beide=True).xf(rotm((0,0,1),13),(0,0,-2)),rev([(5,-14),(5,-2)],14),rev([(7,6),(6,8),(5,9)],16)]),SCHR,.3));q=weg or [(0,0,4),(0,2,18),(-22,14,62),(-58,20,128),(-66,20,142)];p.add(tube(q,4.0,16,fil=18,step=7),'chrom');c=V3(mitte,float);M=aim(blick)
    p.add(lathe([(d/2-1,3),(d/2+1.6,3.2),(d/2+2.2,6),(d/2+1.8,8.2),(d/2-1.8,8.6)],60,1).xf(M,c),'plastik');b=rev(fillet([(d/2+1.4,6),(d/2-.6,-1),(d*.38,-13),(d*.22,-27),(13,-34),(9,-38),(8,-43),(0,-43)],[0,4,18,18,6,3,1,0],10)[::-1]*[1,tief]+[0,6*(1-tief)],52);p.add(b.xf(M,c),'plastik')
    p.add(rev([(d/2-1.4,6.4),(d*.3,7.4),(0,7.8)],60).xf(M,c),'spiegel');p.add(rev([(9.4,-30),(11.4,-29.4),(11.4,-22),(10,-20)],24).xf(t=(0,0,17*(1-tief))).xf(M,c),SCHR,.3);return p
def mirror_sport():
    """Lenkerendenspiegel; lokal: Fuss = Ursprung"""
    p=P();p.add(lathe([(0,-12),(5,-12),(5,-2),(8,-2),(8,6),(5,8)],16,.6),'rot');p.add(tube([(0,0,4),(0,4,22),(-34,14,58),(-52,16,70)],4,12,fil=14),'schwarz');o=fillet([(-52,-20),(50,-14),(58,10),(30,24),(-46,20)],[14,14,14,16,14],14,True);c=V3([-76,4,84]);M=aim((.12,-1,-.05))
    p.add(cover(o,[(3,-16),(1,-10),(0,-2),(0,5),(.8,6.4),(2.4,6.4)],0,True).xf(M,c),'schwarz');p.add(cap(inset(ccw(o),2.6),6.6).xf(M,c),'spiegel');return p

# ================================================================ Leuchten (lokal: Achse z = Leuchtrichtung, y = oben)
def headlight(kind='stock',R=74):
    """Scheinwerfer; Ursprung = Mitte Streuscheibe hinten (Ringebene), Topf nach -z. led = moderner LED-Einsatz"""
    p=P();pot=[(0,-92),(24,-91.5),(44,-86),(58,-73),(66,-55),(69,-34),(69.6,-23.5),(74.6,-22),(75.2,-18),(75.2,-8),(73,0),(70,1)];p.add(rev(fillet(pot,[0,0,16,22,22,22,.8,1.4,1,1,1,0],20),52),'plastik')
    p.add(rev(fillet([(R-1.5,-13),(R+2.8,-13),(R+3.6,-11),(R+4.2,-3),(R+2.4,4.6),(R-2.4,9.4),(R-6.4,9.8),(R-7.8,7.6),(R-8.2,2)],[0,.8,3,12,10,7,1.6,1.2,0],15),60),'chrom')
    r0=R-6.5;p.add(rev([(r0+.2,-9 if kind!='stock' else -.8),(R-7.6,2.6)],56).flip(),'plastik')        # Wand hinter dem Chromring
    if kind=='stock':
        n=12;rf=[(r0*(i/n),-46+46*(i/n)**2) for i in range(1,n+1)];rf[0]=(6.2,-45.9);p.add(rev([(r,h) for r,h in rf],48).flip(),'licht_vorn',0.0);p.add(lathe([(6.5,-46),(6.5,-30),(8,-28.6),(8.6,-22),(7.6,-15),(4.6,-10.6),(0,-9.4)],22,2.),'licht_vorn',b=1.0)
        ds=[(r0*t,8.*math.sqrt(max(0,1-(t*.93)**2))+.4) for t in np.linspace(1,0,9)];g=rev(ds,48);g.UV=g.V[g.T][:,:,:2]/100.;p.add(g,'glas',1.0)
    else:
        p.add(cap(circle(r0,48),-8),'plastik');p.add(lathe([(r0-12,-7),(r0-12,-1.5),(r0-3,-1.5),(r0-3,-7)][::-1],56,1),'licht_vorn',b=.75)
        for x,y in((0,17),(0,-17)):
            q=P((lathe([(21,-8),(21,-2),(18.5,0),(17,-3)],32,.6),'chrom',None),(rev([(17,-6),(15.5,0),(11,3.6),(5,5.4),(0,5.9)],32),'licht_vorn',1.0));p+=q.xf(t=(x,y,0))
        for s in(1,-1):p.add(ext(rrect(5,30,2),-8,-3,1).xf(t=(s*33,0,0)),'licht_vorn',b=.6)
        ds=[(r0*t,7.5*math.sqrt(max(0,1-(t*.93)**2))-1) for t in np.linspace(1,0,8)];p.add(rev(ds,48),'glas')
    p.add(lathe([(0,0),(9,0),(11,4),(11,12)],20,.6).xf(aim((0,0,-1)),(0,0,-88)),'gummi')
    if kind=='stock':                                                               # Klemmschraube des Lampenrings unten
        p.add(ext(fillet([(-6,-7),(6,-7),(6,7),(-6,7)],2.4,20,True),-1,5.4,1.2,k=2).xf(aim((0,-1,0),(0,0,1)),(0,-R-2.2,-6)),'chrom');p+=P(*bolt(5,8.6,3.2,typ='slot',washer=False,dreh=35).xf(aim((0,0,1)),(0,-R-4.6,-.2)).it)
    return p
def headlight_mask():
    """Lampenmaske mit integriertem Projektor (Streetfighter)"""
    p=P();o=fillet([(-62,-92),(62,-92),(98,-20),(108,70),(60,118),(0,96),(-60,118),(-108,70),(-98,-20)],[20,20,34,26,18,40,18,26,34],10,True)
    def bend(g):V=g.V.copy();V[:,2]-=(V[:,0]/108)**2*42+(np.clip(V[:,1],0,200)/118)**2*46;return Geo(V,g.T,g.UV)
    from shapely.geometry import Polygon,box
    pg=Polygon(o);L=Polygon(rrect(96,54,20,12,(0,-22)));g=pg.difference(L)
    # feiner unterteilt, damit die Woelbung rund bleibt
    n=40;rows=[]
    out=ccw(resample(o,120,True));inn=ccw(resample(rrect(96,54,20,12,(0,-22)),120,True));k=np.argmin(np.linalg.norm(inn-inn.mean(0)-(out[0]-out.mean(0))*.4,axis=1));inn=np.roll(inn,-k,0)
    rg=[]
    for t,h in((1.0,-7),(1.0,-1.5),(.985,0)):rg.append(np.concatenate([out.mean(0)+(out-out.mean(0))*t,np.full((120,1),h)],1))
    for t in np.linspace(.08,.94,7):rg.append(np.concatenate([out*(1-t)*.985+out.mean(0)*(1-t)*.015+inn*t,np.full((120,1),4*math.sin(t*math.pi))],1))
    rg+=[np.concatenate([inn,np.full((120,1),-1.5)],1),np.concatenate([inn,np.full((120,1),-14)],1)];p.add(bend(grid(np.stack(rg,1),True,False)),'lack')
    p.add(bend(grid(np.stack([rg[0]]+[q-[0,0,3] for q in rg[2:10]]+[np.concatenate([inn*1.03,np.full((120,1),-14.5)],1)],1),True,False).flip()),'plastik');p.add(bend(cap(inset(inn,-3),-14.5,False)),'plastik')   # Innenseite: aus dem Cockpit sichtbar
    p.add(bend(cap(inset(inn,-3),-13)),'plastik');p+=P((lathe([(24,-14),(24,-4),(21,-2),(19,-5)],36,.8),'chrom',None),(rev([(19,-9),(17,-3),(11,1),(5,2.8),(0,3.2)],36),'licht_vorn',1.0)).xf(t=(0,-22,-1))
    for s in(1,-1):p.add(ext(fillet([(26,-32),(41,-28),(43,-10),(30,-10)],4,20,True)*[s,1],-14,-8,1.5),'licht_vorn',b=.7)
    p.add(bend(cap(inset(inn,-1),-3)),'glas')
    for s in(1,-1):
        p.add(tube([(s*70,40,-44),(s*80,40,-78)],5,12),'schwarz')
    return p
def blinker(front=True,ring=True):
    """runder Blinker: Ursprung = Stielanschluss seitlich im Gehaeuse; Lichtachse +z, Glas bei z~20"""
    p=P();p.add(rev(fillet([(0,-45),(10,-45),(14.4,-42.5),(15.6,-33),(16.4,-25),(21,-15.5),(31,-6),(37,.5),(40,6.4),(40.4,9),(40.4,15.4),(39.4,16.6),(38,16.6)],[0,1.5,2.4,8,8,14,14,8,3,1,.6,.4,0],24),32),'plastik')
    pr=[(38.4,15.8),(39.2,16.4),(39.2,18.4),(38.6,19),(38.6,25.4),(37.8,27.6),(36.0,28.6)];R0=36.;n=9
    for i in range(n):r=R0-(i+1)*R0/(n+.5)*.96;h=28.6+8.4*(1-(r/R0)**2);pr+=[(r+2.2,h-.55),(r+1.0,h+.35)] if i<n-1 else [(r+2.2,h-.4)]
    p.add(rev(pr+[(0,37.2)],30),'blinker')
    for s in(1,-1):p.add(rev([(4.2,26),(4.2,31.4),(3.4,32.4),(2.6,32.4),(2.4,30)],12).xf(t=(s*30.5,0,0)),'blinker');p+=P(*bolt(3,5,1.6,typ='slot',washer=False).xf(t=(s*30.5,0,30)).it)
    p.add(rev([(38.6,14.6),(39.8,14.9),(39.8,16.2),(38.6,16.4)],40),'gummi');return p
def stalk(a,b,r=6,m='chrom'):
    """Blinkerarm von a nach b mit Klemmring; m='schwarz' fuer die S51"""
    p=P();a=V3(a,float);b=V3(b,float);p.add(tube([a,b],r,16),m);d=unit(b-a);p.add(lathe([(r,0),(r+3,0),(r+3,7),(r,7)],20,.9).xf(aim(d),a+d*3),m if m!='chrom' else SCHR,.3 if m=='chrom' else None);p.add(lathe([(r,0),(r+2.4,.6),(r+1.6,9),(r,11)],16,.8).xf(aim(-d),b+d*4),'gummi')
    if m!='chrom':p+=P(*bolt(5,8.4,3.4,typ='slot').xf(aim(unit(np.cross(d,(0,1,0)))),a+d*6.5+unit(np.cross(d,(0,1,0)))*(r+3)).it)
    return p
def taillight():
    """Rundes Ruecklicht der S-Reihe: Ursprung = Rueckseite, Licht nach +z. Schwarzes Gehaeuse mit 12 Kerben, rotes Glas in drei Stufen, Rueckstrahlerband, zwei Schrauben"""
    n=96;a=np.arange(n)*2*math.pi/n;ker=np.exp(-((((np.arange(n)/n*12)%1)-.5)/.17)**4);S=[(0,20,0),(1,33,0),(4,40,0),(9,46.5,.5),(14,50.5,1),(20,52.4,1),(34,53.2,1),(39,53.4,1),(41,53.4,0),(46,53.4,0),(47,52.4,0),(47,50,0)];Q=[np.stack([(r-3*k*ker)*np.cos(a),(r-3*k*ker)*np.sin(a),np.full(n,z)],1) for z,r,k in S]
    p=P((grid(np.stack(Q),False,True).flip(),'plastik',None));p.add(rev([(0,-.0),(20,0)],24).flip(),'plastik');p.add(rev([(51.4,46.2),(53.0,46.6),(53.0,48.6),(51.4,49)],56),'gummi')
    pr=fillet([(50.4,48),(51.2,49),(51.2,61),(49.8,62.6),(48.8,63),(48.8,76),(47.4,77.6),(46.2,78),(46.2,87),(44.4,90),(41,91)],[0,.6,1.2,.5,.6,1.2,.5,.6,2,2,0],20);rg=[(41-i*4.1+(.0 if i%2 else 1.6),91.2+(.9 if i%2 else 0)+i*.10) for i in range(1,10)]
    p.add(rev(list(map(tuple,pr))+rg+[(0,92.6)],52),'licht_hinten')
    # Rueckstrahler 60x25 mit Pyramidenraster
    B=[]
    for i in range(12):
        for j in range(5):
            x,y=-27.5+i*5,-10+j*5;s=2.4;B.append(grid(np.stack([V3([(x-s,y-s,93.0),(x+s,y-s,93.0),(x+s,y+s,93.0),(x-s,y+s,93.0)]),V3([(x,y,95.0)]*4)],1),True,False))
    p.add(clean(join(B)),'licht_hinten',.5);p.add(ext(rrect(63,28,2.4),90,93.1,.8,k=2,bot=False),'licht_hinten',.3)
    for k in range(10):
        t=rad(k*36+18);p.add(ext(V3([(-.8,-6),(.8,-6),(.8,6),(-.8,6)]),0,1.1,.4,k=1).xf(aim((math.cos(t),math.sin(t),0),(0,0,1)),(48.7*math.cos(t),48.7*math.sin(t),69.5)),'licht_hinten')
    for s in(1,-1):p.add(rev([(6.6,86),(6.6,94),(5.4,95.4),(3.8,95.4),(3.6,92)],18).xf(t=(0,s*27.5,0)),'licht_hinten');p+=P(*bolt(4,6.8,2.2,typ='slot',washer=False).xf(t=(0,s*27.5,92)).it)
    return p
def speedo_pod(ring='chrom'):
    """Tacho im Gummibecher: Ursprung = Zifferblattmitte, +z = Blickseite, +y = oben. Zeiger separat (needle). ring = Material des Frontrings ('plastik' = schwarz, S51)"""
    p=P();p.add(rev(fillet([(0,-64),(16,-64),(25,-61),(28,-56),(28.4,-50),(31.6,-46),(37.4,-10),(40.0,-6),(40.6,-1),(40.4,2.4),(39,3.2)],[0,2,4,4,2,3,3,2,1.5,.8,0],16),56),'gummi');p.add(rev(fillet([(39.4,-1),(41.0,-.6),(41.6,1),(41.2,4.4),(39,6.9),(36,7.1),(34.8,5.4),(34.6,1)],[0,.6,.8,1.4,1.2,.8,.6,0],12),64),ring);p.add(rev([(34.7,1.2),(34.7,-.2)],-52),'schwarz')
    d=cap(circle(36,52),0);d.UV=(d.V[d.T][:,:,:2]/72+.5)*[1,-1]+[0,1];p.add(d,'tacho');p.add(rev([(35,4.8),(28,6.4),(18,7.7),(8,8.4),(0,8.6)],48),'glas')
    p.add(lathe([(0,0),(6,0),(6,8),(4,9),(4,22)],14,.5).xf(aim((0,0,-1)),(0,0,-62)),SCHR,.3);return p
def needle():
    p=P();o=V3([(-1.5,-7),(1.5,-7),(.9,26),(0,29),(-.9,26)]);p.add(ext(o,1.6,2.5,.2,k=1),'zeiger');p.add(lathe([(4.4,1),(4.4,3.4),(3,4.2),(0,4.2)],20,.5),'plastik');return p
# ================================================================ Auspuff
def xpipe(path,prof,n=32,sp=60,caps='flat'):
    """Rohr mit Radienverlauf. prof=[(mm entlang, r)...]"""
    c=spline(path,sp*4);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);pr=V3(prof,float);s=np.unique(np.round(np.concatenate([np.linspace(0,pr[-1,0],sp),pr[:,0]]),3))
    s=s[np.concatenate([[True],np.diff(s)>.05])];q=np.stack([np.interp(s,L,c[:,k]) for k in range(3)],1);r=np.interp(s,pr[:,0],pr[:,1]);t=s/s[-1];return tube(q,r,n,caps=caps,exakt=True),c,L
def along(c,L,s):
    s=min(max(s,0.),L[-1]-2.1)
    p=V3([np.interp(s,L,c[:,k]) for k in range(3)]);q=V3([np.interp(s+2,L,c[:,k]) for k in range(3)]);return p,unit(q-p)
def clampband(c,L,s,r,w=12,m='chrom'):
    p0,d=along(c,L,s);p=P((lathe([(r-.5,-w/2),(r+2,-w/2),(r+2,w/2),(r-.5,w/2)],36,.7).xf(aim(d),p0),m,None));return p,p0,d
def weld(weg,breite=5.,r=None,s=None):
    """Schweissraupe. weld(weg, breite) = geschuppte Raupe entlang der Punkte weg (mm), 0,3 breit hoch; alte Form weld(c,L,s,r) = Rundnaht um ein Rohr"""
    if np.ndim(breite)>0:return rundnaht(weg,breite,r,s)
    c=V3(weg,float);l=np.linalg.norm(np.diff(c,axis=0),axis=1).sum();sch=max(1.3,breite*.34);k=max(3,int(l/sch));m=k*4;c=resample(c,m+1);t=(np.arange(m+1)%4)/4.;rr=breite*.5*(1.0-.17*t)+breite*.03*np.sin(np.arange(m+1)*.7);rr[0]*=.55;rr[-1]*=.55;rr[1]*=.85;rr[-2]*=.85;return tube(c,rr,8,caps='round',exakt=True)
def rundnaht(c,L,s,r,breite=4.):
    """Schweissraupe rund um ein Rohr (Verlauf c, Laengen L) an der Stelle s mit Rohrradius r"""
    p0,d=along(c,L,s);a=np.linspace(0,2*math.pi,49);return weld(np.stack([r*np.cos(a),r*np.sin(a),np.sin(a*5)*.3],1),breite).xf(aim(d),p0)
def tailend(c,L,s,r,m='schwarz',depth=22):
    """dunkles Endrohr-Loch"""
    p0,d=along(c,L,s);return P((rev([(0,-depth),(r*.94,-depth),(r,.4)],28).flip().xf(aim(d),p0),m,None))
# ================================================================ Zubehoer
def nitro(L=300,R=43):
    """Lachgasflasche liegend, Achse z, Ventil bei +z"""
    p=P();p.add(lathe([(0,2),(26,0),(36,4),(R,16),(R,L-46),(R-4,L-26),(26,L-10),(15,L-2),(15,L+6),(0,L+6)],56,10,12),'nitro');p.add(lathe([(15.4,L+2),(17,L+3),(17,L+12),(12,L+14),(12,L+30),(9,L+32),(0,L+32)],24,.8),'messing')
    p.add(lathe([(0,0),(17,0),(18,2),(18,9),(16,11),(0,11)],20,1.2).xf(t=(0,0,L+33)),'rot');p.add(tube([(0,8,L+22),(0,26,L+22),(0,40,L+10),(0,52,L-20)],4.5,12,fil=12),'chrom')
    for z in(60,L-80):p.add(lathe([(R,z-12),(R+2.6,z-12),(R+2.6,z+12),(R,z+12)],48,.7),'alu');p+=bolt(6,10,6,typ='inbus').xf(aim((1,0,0)),(R+5,0,z));p.add(ext(rrect(14,18,3),-6,6,1).xf(aim((1,0,0),(0,0,1)),(R+2,0,z)),'alu')
    t=text_geo('NITRO',FB,30,.5,1,0,seg=5)
    def wr(V):a=V[:,1]/R;return np.stack([(R+.15+V[:,2])*np.cos(a),(R+.15+V[:,2])*np.sin(a),L*.47-V[:,0]],1)
    g=Geo(wr(t.V),t.T,t.UV);
    for k in range(3):p.add(g.xf(rotm((0,0,1),k*120+60)),'dekor')
    return p
def rocket():
    """Gag: Feuerwerksrakete im XXL-Format, Achse z, Duese bei z=0"""
    p=P();p.add(rev(fillet([(0,0),(30,0),(34,4),(44,60),(50,130),(50,250),(44,310),(30,365),(12,402),(0,412)],[0,2,3,40,60,60,60,60,20,0],8),56),'dekor2');p.add(rev(fillet([(16,6),(20,-8),(31,-34),(33,-34),(33,-31),(24,-6),(22,6)],[0,8,0,0,0,8,0],15),40),'chrom')
    for z,r in((62,45),(252,50.4)):p.add(lathe([(r-1,z-6),(r+1.6,z-6),(r+1.6,z+6),(r-1,z+6)],52,.8),'chrom')
    for k in range(4):
        o=fillet([(40,20),(96,-30),(100,20),(74,86),(46,118)],[0,8,10,30,0],14,True);p.add(ext(o,-2.6,2.6,1.6).xf(V3([[1,0,0],[0,0,-1.],[0,1,0]])).xf(rotm((0,0,1),45+k*90)),'rot')
    for a in(0,180):p.add(lathe([(13,-2),(18,-2),(18,3),(14,5),(12.5,3)],32,.8).xf(aim((1,0,0)),(48.5,0,200)).xf(rotm((0,0,1),a)),'chrom');p.add(rev([(13,2),(8,4),(0,4.6)],24).xf(aim((1,0,0)),(48.5,0,200)).xf(rotm((0,0,1),a)),'glas2')
    return p
def ledstrip(pts,r=5):
    """Unterlicht: Alu-Schiene mit Leuchtlinse"""
    p=P();c=fillet(pts,14);p.add(sweep(c,V3([(-r-1.5,-2),(r+1.5,-2),(r+1.5,4),(-r-1.5,4)]),up=(0,0,1)),'schwarz');p.add(sweep(c,V3([(-r,-5.5),(-r*.6,-7),(r*.6,-7),(r,-5.5),(r,-1.5),(-r,-1.5)]),up=(0,0,1)),'unterlicht');return p
def plate(w=130,h=130):
    """Versicherungskennzeichen, Mitte = Ursprung, Schrift nach +z, y oben"""
    o=rrect(w,h,9,20);p=P();g=ext(o,-.6,.6,.3,k=1);p.add(g,'stahl');c=cap(inset(ccw(o),.5),.75);c.UV=c.V[c.T][:,:,:2]/[w,-h]+.5;p.add(c,'schild')
    for x in(-32,32):p+=bolt(5,9,3,typ='hex').xf(t=(x,h/2-12,.7))
    return p
def rundum_(R,L1,H,x=49.):
    """Trennnaht des glatten Kettenkastens (Linie rundum)"""
    a=np.radians(np.linspace(90,270,30));o=np.concatenate([np.stack([R*np.cos(a),R*np.sin(a)],1),[(L1-14,-H-1),(L1-2,-H+8),(L1-2,H-10),(L1-14,H-1)]]);return np.c_[np.full(len(o),x),o*[1,1]]
@cached
def chaincase(L1=101,zt=52,zb=-55,R=79.,glatt=False,m=KASTEN):
    """Kettenkasten rechts, Ursprung = Hinterachse, x 36..64; Schlauchstutzen vorn bei y=L1. R = Aussenradius hinten, glatt = ohne Vertiefung und Schauloch (S51 Serie)"""
    p=P();H=66+(R-79)*1.9
    def f(x,y,z):
        r=np.sqrt(y*y+z*z);d2=smin(r-R,smax(np.abs(y-L1*.5)-L1*.5,np.abs(z+1)-H,.1+(R-79)),14);d=s_ext(d2,x,36,64,11 if glatt else 6);d=d if glatt else smax(d,-smax(np.abs(d2+5.5)-1.2,np.abs(x-64.4)-1.6,.6),.8);d=d if glatt else smax(d,-s_ext(r-54,x,61.8,80,1),1.6);d=smax(d,-s_ext(r-26,x,30,80,1),1)
        if not glatt:d=smax(d,-smax(np.abs(x-49)-.6,-(d2+1.6),.3),.5)                              # Trennnaht der Haelften
        if not glatt:d=smax(d,-s_ext(s_poly(y,z,np.stack([L1*.62+22.5*np.sign(np.cos(np.arange(24)*math.pi/12))*np.abs(np.cos(np.arange(24)*math.pi/12))**.8,10*np.sin(np.arange(24)*math.pi/12)],1)),x,60,80,.6),.8)      # ovales Schaufenster
        for h in(zt,zb):d=smin(d,s_box(x,y,z,(50,L1+4,h),(12,9,14),5),3)
        return d
    p.add(sdf_geo(f,(34,-R-5,-R-5),(67,L1+16,R+5),1.9,tris=2200 if glatt else 5200,kante=28. if glatt else None),m);glatt and p.add(sweep(rundum_(R,L1,H),V3([(-.7,-.7),(.7,-.7),(.7,.7),(-.7,.7)]),closed=True,up=(1,0,0)),'gummi')
    if not glatt:p.add(ext(superell(22.8,10.3,2.6,28),59.4,61.6,.8,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,L1*.62,0)),'gummi')
    for y,z in((L1*.93,33),(L1*.93,-36),(30,H),(30,-H-1)) if not glatt else ((L1*.90,46),(L1*.90,-44),(-R*.55,-R*.64),(L1*.25,-H+9)):p+=bolt(5,8.6,3,typ='slot').xf(AX,(63.4,y,z))
    return p
def chainhose(a,b,sag=0,n=5,weg=None,rf=20.5,flansch=22.):
    """Kettenschutzschlauch: am Kettenkasten (a, hinten) n dicke Falten, dann glatt und schlanker werdend, am Motor (b) ein dicker Bund. weg = Zwischenpunkte, rf = Faltenradius"""
    a=V3(a,float);b=V3(b,float);m=(a+b)/2+[0,0,-sag];c=spline([a]+(list(weg) if weg is not None else [a+(b-a)*.25+[0,0,-sag*.7],m])+[b],27);L=np.linalg.norm(np.diff(c,axis=0),axis=1).sum();r=[(0,rf*.78),(3/L,rf*.80)];s=4.
    for i in range(n):
        k=rf*(1-.018*i)
        for u,q in((0,.80),(2.0,.93),(4.6,1.),(7.4,1.),(9.6,.93),(11.4,.80)):r.append(((s+u)/L,k*q))
        s+=12.
    e=s/L;r0=rf*.80;r+=[(e+.02,r0*.97),(e+.10,r0*.90),(e+(1-e)*.45,r0*.80),(1-34/L,r0*.80),(1-22/L,r0*.86),(1-15/L,flansch*.90),(1-13/L,flansch*.985),(1-10/L,flansch),(1-3/L,flansch),(1-.8/L,flansch*.975),(1,flansch*.93)]
    p=P((tube(c,V3(sorted(r)),14,caps='flat'),'gummi',dict(b=None,abrieb=.22)))
    for x in(1-7.5/L,):                                                             # umlaufende Pressnaht am Bund
        i=int(x*26);p.add(rev([(flansch-.2,-.8),(flansch+.7,-.4),(flansch+.7,.4),(flansch-.2,.8)],30).xf(aim(c[i+1]-c[i]),c[i]+(c[i+1]-c[i])*(x*26-i)),'gummi')
    return p
@cached
def footpeg(L=105,m='gummi',art='laengs'):
    """Fussraste D 32, Achse z (aussen), Ursprung innen: 12 Laengsrillen, Bund D 50 innen und aussen ('ringe' = alte Ringform)"""
    if art=='ringe':
        pr=[(9,0),(9,8),(16,9),(16,13)];nr=max(4,int((L-26)/9));st=(L-26)/nr
        for i in range(nr):z=14+i*st;pr+=[(16.4,z),(16.4,z+st*.62),(14.0,z+st*.7),(14.0,z+st*.95)]
        return P((rev(pr+[(16.4,L-10),(19.5,L-8.5),(19.5,L-2),(17,L),(0,L)],18),m,None))
    n=60;a=np.arange(n)*2*math.pi/n;k6=np.arange(n)%6;ri=np.where(k6<4,1.,0.);S=[(0,9,0),(7,9,0),(8,23.6,0),(9,24.6,0),(12.4,24.6,0),(13.6,23.6,0),(15.4,17,0),(17,16.2,0),(18.2,16.,1)]
    f=max(2,int((L-34)/24));st=(L-15.6-18.2)/f
    for i in range(f):z=18.2+i*st;S+=[(z+.9,16.,1),(z+st-1.4,16.,1)]+([(z+st-.9,14.6,0),(z+st,14.6,0)] if i<f-1 else [])
    S+=[(L-15,16.2,0),(L-13.4,17,0),(L-11.6,23.6,0),(L-10.4,24.6,0),(L-4,24.6,0),(L-1.6,23.4,0),(L,20.6,0),(L+.6,8,0),(L+.6,0,0)];Q=[np.stack([(r-2.1*(1-ri)*k)*np.cos(a),(r-2.1*(1-ri)*k)*np.sin(a),np.full(n,z)],1) for z,r,k in S];return P((grid(np.stack(Q),False,True).flip(),m,dict(b=None,abrieb=.3) if m=='gummi' else None))
