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

# ================================================================ Raeder  (lokal: Achse = z, Aussenseite rechts = +z)
R_TYRE=268.0
def _crown(R,rc,w):a=w/rc;return R-rc*(1-math.cos(a)),rc*math.sin(a)
def tyre(kind='strasse',n=64):
    """Reifen 2.75-16. Profilbloecke sind echte Geometrie."""
    p=P();rc={'strasse':42,'gelaende':46,'slick':44}[kind];Rc={'strasse':R_TYRE-4.2,'gelaende':R_TYRE-8.5,'slick':R_TYRE}[kind];tm={'strasse':38,'gelaende':40,'slick':40}[kind]
    cr=[_crown(Rc,rc,t) for t in np.linspace(-tm,tm,15)];r0,w0=cr[-1]
    side=[(r0-9,w0+2.4),(236,w0+3.4),(226,w0+2.2),(218,w0-2.5),(211,w0-9),(206,w0-14)]
    pr=[(r,-w) for r,w in side[::-1]]+cr+side;pr=spline(pr,28)
    # umlaufende Zierringe auf der Flanke
    q=[]
    for r,w in pr:
        d=sum(.55*math.exp(-((r-c)/.9)**2) for c in(222,229,245)) if abs(w)>25 else 0;q.append((r,w+math.copysign(d,w)))
    fine=[];q=V3(q)
    for i in range(len(q)-1):
        fine.append(q[i])
    fine.append(q[-1]);p.add(rev(fine,n),'reifen')
    def block(o,h,bev):
        g=ext(o,-1.5,h,bev,k=1,bot=False);s,t,z=g.V.T;a=s/Rc;b=t/rc;rr=Rc-rc+(rc+z)*np.cos(b);w=(rc+z)*np.sin(b);return Geo(np.stack([rr*np.cos(a),rr*np.sin(a),w],1),g.T,g.UV)
    gs=[]
    if kind=='strasse':
        N=46;pl=2*math.pi*Rc/N
        for i in range(N):
            s0=i*pl
            def q4(s,l,t0,t1,k,c=0):  # Parallelogramm, Schraege k
                tm=(t0+t1)/2;return [(s+(t0-tm)*k,t0),(s+l+(t0-tm)*k-c,t0),(s+l+(t1-tm)*k,t1),(s+(t1-tm)*k+c,t1)]
            gs.append(block(q4(s0,pl-2.6,-5.4,5.4,.35),4.2,.5))
            for sg in(1,-1):
                f=(pl/2 if sg>0 else 0)
                for o in(q4(s0+f,pl-2.4,7.6,17.6,-.5),q4(s0+f+pl*.3,pl*.5-1.7,19.8,34,.5),q4(s0+f+pl*.8,pl*.5-1.7,19.8,39.5,.5)):
                    o=V3(o);o[:,1]*=sg;gs.append(block(o,4.0,.5))
    elif kind=='gelaende':
        N=40;pl=2*math.pi*Rc/N
        for i in range(N):
            s0=i*pl
            for (s,l,t0,t1,k) in((0,17,-14.5,-1.8,.18),(0,17,1.8,14.5,-.18),(pl/2,18,-29,-15,-.2),(pl/2,18,15,29,.2),(pl/2+1,13,-7,7,0),(-1,15,-41.5,-31,0),(-1,15,31,41.5,0),(pl/2-1,13,-41.5,-33,0),(pl/2-1,13,33,41.5,0)):
                tm=(t0+t1)/2;gs.append(block([(s0+s+(t0-tm)*k,t0),(s0+s+l+(t0-tm)*k,t0),(s0+s+l+(t1-tm)*k,t1),(s0+s+(t1-tm)*k,t1)],8.5 if abs(tm)<30 else 7.2,1.1))
    if gs:p.add(join(gs),'reifen')
    # erhabene Flankenschrift (beidseitig)
    def ring(txt,size,a0,r0,sg):
        g=text_geo(txt,FX,size,.55,.6,0,True,seg=1);x,y,z=g.V.T;a=a0-(x/r0)*1.0;rr=r0+y;ww=np.interp(rr,V3([r for r,w in side[::-1]]),V3([w for r,w in side[::-1]]))+z-.1
        # von aussen lesbar: x-Richtung laeuft auf der rechten Seite im Uhrzeigersinn
        X=np.stack([rr*np.cos(a if sg>0 else -a),rr*np.sin(a if sg>0 else -a),sg*ww],1);h=Geo(X,g.T,g.UV);return h.flip() if sg<0 else h
    for sg in(1,-1):
        for a0 in(math.pi/2,-math.pi/2):p.add(ring({'strasse':'ZWEITAKT  2.75-16','gelaende':'ZWEITAKT  ENDURO','slick':'ZWEITAKT  RACE'}[kind],8.5,a0,235,sg),'reifen',b=1.0 if kind=='slick' else .35)
    return p
def rim(n=64):
    pr=[(204,-17),(204,17),(214,18.4),(217,20.4),(216.2,22.8),(212,23.4),(206.5,21.8),(203,18.6),(198,14.2),(190,10.6),(187.4,6),(186.6,0),(187.4,-6),(190,-10.6),(198,-14.2),(203,-18.6),(206.5,-21.8),(212,-23.4),(216.2,-22.8),(217,-20.4),(214,-18.4)]
    return rev(pr,n,closed_prof=True)
def valve(ang=90,r=186):
    v=lathe([(0,0),(3.4,0),(3.4,4),(2.6,5),(2.6,26),(3.6,27),(3.6,36),(2.8,38),(0,38)],12,.4);a=rad(ang);return P((v.xf(aim((-math.cos(a),-math.sin(a),0),(0,0,1)),(r*math.cos(a),r*math.sin(a),0)),'gummi',None))
def spokes(rh=70.5,rr=187.5,zf=29,seg=5):
    """36 gekreuzte Speichen mit Koepfen und Nippeln"""
    p=P();sp=[];ni=[];hd=[]
    nip=rev([(3.6,-1),(3.6,1.5),(2.6,3),(2.4,13),(1.2,13.4)],6)
    dome=rev([(3.4,0),(2.8,1.5),(0,2.2)],6)
    for s in(1,-1):
        for k in range(18):
            d=1 if k%2==0 else -1;ah=rad(k*20+(10 if s<0 else 0));ar=ah+d*rad(60);inn=1 if (k//2)%2==0 else -1;inn=d
            H=V3([rh*math.cos(ah),rh*math.sin(ah),0]);Rm=V3([rr*math.cos(ar),rr*math.sin(ar),s*3.5]);z0=s*(zf-inn*3.4);z1=s*(zf+inn*3.4)
            a=H+[0,0,z1];b=H+[0,0,z0-s*inn*1.2];e=unit(Rm-b);pth=fillet([a,b,Rm-e*2],[0,3,0],60);sp.append(tube(pth,1.25,seg,caps=None));hd.append(dome.xf(aim((0,0,s*inn)),a));ni.append(nip.xf(aim(-e),Rm+e*1.2))
    p.add(join(sp),'chrom');p.add(join(hd),'chrom');p.add(join(ni),'chrom');return p
def hub(n=44):
    """Alu-Vollnabe (dreht mit): Trommel mit Kuehlrippen, Speichenflansche"""
    rb=[]
    for c in(-14.5,-4.8,4.8,14.5):rb+=[(62.5,c-2.2),(68.5,c-1.2),(68.5,c+1.2),(62.5,c+2.2)]
    pr=[(0,-30),(24,-30),(26,-31.5),(47,-31.5),(49,-33),(62,-33.5),(74.5,-32.4),(75.5,-31.2),(75.5,-26.6),(74.5,-25.6),(66,-24.5),(63,-21.5)]+rb+[(63,21.5),(66,24.5),(74.5,25.6),(75.5,26.6),(75.5,31.2),(74.5,32.4),(62,33.5),(49,33),(47,31.5),(26,31.5),(24,30),(0,30)]
    p=P((rev(fillet(pr,[0 if 62<=q[0]<=69 and abs(q[1])<20 else 0 for q in pr],50),n),'motor',None));return p
def wheel_spoke():
    p=P((rim(),'felge',None));p+=spokes();p+=valve(95);return p
@cached
def wheel_alu():
    """Gussrad mit 5 Sternspeichen (Trommelnabe bleibt)"""
    p=P((rim(),'felge',None))
    def f(x,y,z):
        r=np.sqrt(x*x+y*y);a=np.arctan2(y,x);s=2*math.pi/5;a=(a+s/2)%s-s/2;u=r*np.cos(a);v=r*np.sin(a);t=np.clip((u-66)/124,0,1)
        w=15.5-5.5*np.sin(t*math.pi*.9)+4*t**4;hz=22-9*t;d=smax(np.abs(v)-w,np.abs(z)-hz,7);d=smax(d,-(u-60),4);d=smax(d,u-190,3)
        rec=smax(np.abs(v)-(w-6.5),-(np.abs(z)-(hz-6)),3);rec=smax(rec,np.abs(u-128)-46,6);d=smax(d,-rec,3)
        ring=smax(np.abs(r-75)-5,np.abs(z)-30,4);d=smin(d,ring,12);rim_in=smax(np.abs(r-190.5)-3.2,np.abs(z)-13,3);return smin(d,rim_in,13)
    p.add(sdf_geo(f,(-196,-196,-32),(196,196,32),2.6,tris=8000),'felge');p+=valve(108);return p
def brake_plate(kind='stock'):
    """Bremsankerplatte (steht), Aussenseite +z, Auflage bei z=0 (Nabenrand bei z~33). Hebel zeigt nach -y (unten), Zug kommt von +y"""
    p=P();m='motor'
    pr=[(0,15),(13,15),(15,12.5),(17,9.5),(40,8),(43,6),(58,5.2),(66,4),(72,1.4),(73,-1.5),(70,-3)];p.add(rev(fillet(pr,1.4,40),52),m)
    if kind=='stock':
        for a in(60,120,240,300):
            o=V3([(19,-1.6),(56,-1.1),(56,1.1),(19,1.6)]);g=ext(o,4,9.4,.5,k=1,bot=False).xf(rotm((0,0,1),a));p.add(g,m)
    # Bremsschluessel-Welle + Hebel
    sx,sy=(34,-34);p.add(lathe([(0,18),(5,18),(5.6,16),(9,13),(10,5),(12,3)],20,.6).xf(t=(sx,sy,0)),m)
    L=rrect(1,1,.2);o=fillet([(-7,-7),(7,-7),(6,20),(4.6,56),(-4.6,56),(-6,20)],[6,6,9,4.5,4.5,9],15,True);lev=ext(o,16.5,21,.8,[circle(2.4,10,(0,50))],k=1);M=rotm((0,0,1),118 if kind!='renn' else 124);p.add(lev.xf(M,(sx,sy,0)),'stahl' if kind=='stock' else 'rot');p+=bolt(6,typ='mutter').xf(t=(sx,sy,21))
    e=M@V3([0,50,0])+[sx,sy,0];p+=P((lathe([(0,0),(4.2,0),(4.2,9),(0,9)],12,.5).xf(t=e+[0,0,14]),'messing',None));p+=bolt(5,typ='mutter',washer=False).xf(t=e+[0,0,23])
    # Zugwiderlager
    g=sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(50,10,8),(62,14,14),5,4.5),s_cap(x,y,z,(57,14,14),(66,12,14),5.5),4),(40,0,0),(78,26,24),1.5,tris=700);p.add(g,m)
    if kind=='renn':
        g=sdf_geo(lambda x,y,z:smax(smin(s_cap(x,y,z,(-24,22,6),(-52,44,14),15,18),s_box(x,y,z,(-30,26,4),(18,16,8),6),10),-smax(s_cap(x,y,z,(-40,34,15),(-80,66,18),11,15),0*x-99,1),2.5),(-78,-6,-4),(4,72,36),2,tris=2600);p.add(g,'schwarz')
        for a in range(0,360,15):
            if 100<a<170:continue
            t=rad(a);p.add(lathe([(3.4,0),(3.4,.5),(2.6,.7),(2.4,-1),(0,-1)],10,.1).xf(t=(62*math.cos(t),62*math.sin(t),4.9)),'plastik')
    return p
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
def ph(pts,x=0,o=(48,293),D=3450.,C=(-71,502)):
    """Punkte aus dem entzerrten Referenzfoto (mm) -> Motorbezug, Parallaxe fuer Ebene |x| herausgerechnet"""
    p=np.asarray(pts,float);k=1-abs(x)/D;return (p-V3(C,float))*k+V3(C,float)-V3(o,float)
TILT=30.0;ZF=V3([[1,0,0],[0,math.cos(rad(TILT)),math.sin(rad(TILT))],[0,-math.sin(rad(TILT)),math.cos(rad(TILT))]])   # Spalten x, f (Rippenrichtung), a (Zylinderachse)
def zy(p,t=(0,0,0)):return p.xf(ZF,t)
def zp(x,v,w):return ZF@V3([x,v,w],float)
OL=ph([(113,328),(97,352),(62,372),(24,393),(-93,393),(-110,381),(-152,335),(-152,292),(-136,268),(-105,253),(46,249),(80,261),(101,283),(112,305)],88)      # Kupplungsdeckel links
OR=ph([(-104,354),(10,356),(10,241),(-85,242),(-86,233),(-98,233),(-104,250)],62)
KW=ph((-18,318),92);SW=ph((-113,278),100)                                          # Kupplungsmitte, Schaltwelle
def _cy(y,z,c,r):return np.sqrt((y-c[0])**2+(z-c[1])**2)-r
@cached
def engine_case(gears=4):
    """Gehaeuse + beide Seitendeckel (Alu-Guss)"""
    p=P();ax=ZF[:,2];LG=ph((-64,388));LU=ph((-150,250))
    Oc=fillet(OL,[60,60,60,60,26,26,40,40,60,60,60,60,60,60],10,True);
    def case(x,y,z):
        d=s_ext(s_poly(y,z,Oc)+2.5,x,-52,38,4);d=smin(d,s_ext(_cy(y,z,(0,0),72),x,-50,48,4),6)
        w=y*ax[1]+z*ax[2];v=y*ZF[1,1]+z*ZF[2,1];seat=s_box(x,v,w,(0,0,56),(48,46,22),7);d=smin(d,seat,9)
        lug=s_cyl(x,y,z,(-20,*LG),(20,*LG),12,2);web=s_box(x,y,z,(0,LG[0]+6,LG[1]-22),(7,14,20),3);d=smin(d,smin(lug,web,6),7);d=smin(d,s_cyl(x,y,z,(-24,*LU),(24,*LU),12,2),8)
        for dy in(-60,-30,0,30):d=smin(d,s_box(x,y,z,(4,dy-10,-46),(2.2,3,9),1.5) if 0 else d,2)
        return d
    p.add(sdf_geo(case,(-55,-205,-62),(50,85,112),2.4,tris=4200),'motor')
    p.add(ext(inset(ccw(Oc),1.2),-1.0,.4,0,k=1).xf(aim((1,0,0))),'schwarz')
    # ---- linker Deckel
    scr=[ph(q,85) for q in((26,379),(107,314),(47,257),(-86,384),(-60,258),(-146,318))]
    def left(x,y,z):
        X=-x;st=np.clip((ph((-92,300),85)[0]-(y-.12*z))/10,0,1);st=st*st*(3-2*st);d2=s_poly(y,z,Oc);d=s_ext(d2,X,49,81-13*st,6)
        for s in scr:d=smin(d,s_ext(_cy(y,z,s,7.5),X,49,80 if s[0]>-150 else 70,1.5),3)
        r=_cy(y,z,KW,0);b=s_ext(r-64,X,60,94,8);d=smin(d,b,4);d=smax(d,-s_ext(r-52.5,X,86,120,2),1.5)
        d=smin(d,s_ext(_cy(y,z,SW,17),X,55,97,3),9);d=smin(d,s_ext(_cy(y,z,ph((-72,375),85),14.5),X,60,83,2),4)
        rib=np.abs((y-SW[0])*.80+(z-SW[1])*.60-22)-1.6;d=smin(d,smax(s_ext(d2+7,X,60,73,1),rib,1.2),2.5);return d
    p.add(sdf_geo(left,(-99,-205,-62),(-48,85,112),1.9,tris=5400),'motor')
    p.add(lathe([(51.4,-8),(58.6,-1.6),(57.4,.7),(54,.9),(51.4,.5)],-56,.7,closed_prof=True).xf(aim((-1,0,0)),(-94,*KW)),'motor')      # gedrehter Rand, deckt die Gusskante
    for s in scr:p+=bolt(6,10,3.6,washer=False,typ='slot').xf(aim((-1,0,0)),(-80 if s[0]>-150 else -70,*s))
    p.add(lathe([(0,2.6),(9.5,2.6),(12.2,1.6),(12.8,0),(12.8,-2)],28,.5).xf(aim((-1,0,0)),(-92,*KW)),'gummi')
    # Kupplungsscheibe: abgedreht, Mulde mit Gangzahl
    from shapely.geometry import Polygon
    ds=Polygon(circle(52,72));mo=Polygon(circle(45,72)).difference(Polygon(circle(47,72,(26,-9))));L=aim((-1,0,0),(0,0,1));c=(-86.2,*KW);g=ds.difference(mo)
    p.add(ext(V3(g.exterior.coords)[:-1],-1,6.4,.7,[V3(i.coords)[:-1] for i in g.interiors],k=2,bot=False).xf(L,c),'alu');p.add(ext(circle(47,48),-1,4.7,.3,bot=False).xf(L,c),'motor')
    p.add(text_geo(str(gears),FB,25,2.6,0,.4).xf(L,(-89.4,KW[0]+28,KW[1]+14)),'alu')
    q=ph((-72,375),85);p+=P((bolt(16,24,5,washer=False,typ='slot').it[0][0],'rot',None),(bolt(16,24,5,washer=False,typ='slot').it[1][0],'rot',None),(bolt(16,24,5,washer=False,typ='slot').it[2][0],'rot',None)).xf(aim((-1,0,0),(0,.5,1)),(-83,*q))
    q=ph((47,277),85);p+=bolt(8,14,3.5,washer=True,typ='slot').xf(aim((-1,0,0),(0,1,.6)),(-81,*q))
    # Raute (Gussmarke)
    q=ph((77,331),85);o=V3([(0,-19),(19,0),(0,19),(-19,0)]);p.add(ext(o,0,1.1,.4,[o*.86],k=1,bot=False).xf(aim((-1,0,0)),(-80.6,*q)),'motor');p.add(text_geo('ZWT',FX,9,1.0,.3,.2).xf(aim((-1,0,0)),(-80.6,*q)),'motor')
    # ---- rechter Deckel (Lichtmaschine + Ritzelraum)
    OrF=fillet(OR,5,25,True);L1=ph((119,300),70);L2=ph((4,241),70);TG=[ph(a,74) for a in((-102,266),(-102,301),(-46,301),(-46,266))]
    TGf=fillet(TG,[7,7,16,16],15,True)
    def right(x,y,z):
        r=np.sqrt(y*y+z*z);d=s_ext(s_poly(y,z,OrF),x,34,63,6);a=smin(s_ext(r-65,x,34,91,9),s_ext(r-68,x,34,74,3),2);
        for L in(L1,L2):a=smin(a,s_ext(np.minimum(_cy(y,z,L,7.5),1e9),x,36,66,2),7);a=smin(a,s_cap(x,y,z,(52,L[0]*.75,L[1]*.75),(56,L[0],L[1]),6),6)
        d=smin(d,a,12);d=smin(d,s_ext(s_poly(y,z,TGf),x,50,74,5),2.5)
        sx=np.maximum(np.abs(y)-31,0);st=np.sqrt(sx*sx+z*z)-15.5;return smax(d,-s_ext(st,x,87.5,120,1.5),1.2)
    p.add(sdf_geo(right,(32,-172,-74),(96,82,74),1.9,tris=4400),'motor')
    sr=fillet([(-47,-16),(47,-16),(47,16),(-47,16)],15.9,12,True);p.add(ext(sr,-1,4.4,.8,[inset(ccw(sr),2.6)],k=2,bot=False).xf(aim((1,0,0)),(87.6,0,0)),'motor')
    p.add(text_geo('SIMSON',FB,18.5,2.8,1.0,.45).xf(aim((1,0,0)),(87.4,0,0)),'alu')
    for q,h in((L1,66),(L2,66),(ph((-19,331),66),63)):p+=bolt(6,10.5,3.4,washer=False,typ='slot').xf(aim((1,0,0),(0,.3,1)),(h,*q))
    # Tachowellen-/Kupplungszug-Eingang
    q=ph((-79,302),70);p.add(lathe([(0,0),(9,0),(9,4),(6.5,5.5),(6.5,18),(7.5,19),(7.5,26),(5.2,27.5),(4,38),(3,40),(3,60)],18,.5).xf(t=(62,*q)),'stahl')
    q0=ph((-46,366),58);q1=ph((52,369),60);p.add(tube([(56,q0[0]-3,q0[1]),(56,q1[0],q1[1])],1.3,8),'stahl');p.add(lathe([(0,0),(4.5,0),(4.5,15),(3,16),(0,16)],14,.5).xf(aim((0,-1,0)),(56,q0[0]+14,q0[1])),'stahl')
    p.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(56,q1[0],q1[1]-8),(56,q1[0],q1[1]+2),6),s_cap(x,y,z,(50,q1[0]-2,q1[1]-16),(56,q1[0],q1[1]-6),7),4),(38,q1[0]-14,q1[1]-28),(66,q1[0]+12,q1[1]+12),2,tris=400),'motor')
    # Oelablass, Typenschild-Gussauge oben
    p+=bolt(10,17,8).xf(aim((0,0,-1)),(-20,-60,-46));p+=bolt(8,13,6).xf(aim((-1,0,0)),(-22,*LG));p+=bolt(8,13,6).xf(aim((1,0,0)),(22,*LG));return p
HEX=[(-53,154),(-72,185),(-71,213),(-62,224),(33,224),(61,206),(71,177),(66,157),(60,154)]
def cylinder(kind='stock'):
    """Zylinder + Kopf in Fahrzeuglage (30 Grad nach vorn geneigt)"""
    from shapely.geometry import Polygon,box
    K={'stock':dict(n=7,wx=55,wv=62,m='motor',h='motor',txt='50'),'60':dict(n=8,wx=57,wv=64,m='motor',h='motor',txt='60'),'70':dict(n=8,wx=59,wv=66,m='schwarz',h='alu',txt='70'),
       '90':dict(n=9,wx=62,wv=69,m='schwarz',h='rot',txt='90'),'125':dict(n=10,wx=68,wv=74,m='schwarz',h='messing',txt='125')}[kind]
    p=P();n,wx,wv=K['n'],K['wx'],K['wv'];w0=84;st=(144-84)/6 if kind in('stock','60') else 8.6;top=w0+st*(n-1);dw=top-144
    p.add(lathe([(0,60),(41,60),(41,top+12),(0,top+12)],40,1),K['m']);p.add(ext(rrect(92,92,10),72,79,1.2),K['m'])
    for sx,sv in((1,1),(1,-1),(-1,1),(-1,-1)):p.add(rev([(5,70),(5,top+10)],10).xf(t=(sx*33,sv*33,0)),K['m'])
    p.add(ext(rrect(56,82,8),62,top+8,1),K['m'])
    o=fillet([(-wx,-wv),(wx,-wv),(wx,wv*.80),(wx*.72,wv),(-wx*.72,wv),(-wx,wv*.80)],[13,13,9,9,9,9],22,True);edge=kind in('70','90','125')
    for i in range(n):
        s=1-.05*max(0,(2-i))/2;q=o*s;z=w0+i*st;p.add(ext(q,z-1.35,z+1.35,.75,k=1),K['m'])
        if edge:p.add(ext(inset(ccw(q),-.12),z-.75,z+.75,.1,[inset(ccw(q),1.5)],k=1),'alu')
    # Steg vorn (Auslass) und hinten (Einlass)
    p.add(ext(rrect(46,58,8),w0-4,w0+27,2).xf(t=(0,wv-26,0)),K['m']);p.add(ext(rrect(48,50,8),104,128,2).xf(t=(0,-wv+20,0)),K['m'])
    p=zy(p);c=zp(0,-wv-4,116);p.add(ext(fillet([(-30,-9),(-20,-15),(20,-15),(30,-9),(30,9),(20,15),(-20,15),(-30,9)],4,30,True),0,6,1).xf(aim(-ZF[:,1],ZF[:,2]),c),'motor')
    for s in(1,-1):p+=bolt(6,typ='mutter').xf(aim(-ZF[:,1]),c+[s*24,0,0]-ZF[:,1]*6)
    # Auslass mit Kruemmermutter
    c=zp(0,wv-2,w0+9);nut=ext(V3([((23+(2.2 if (i//2)%2 else 0))*math.cos(2*math.pi*i/48),(23+(2.2 if (i//2)%2 else 0))*math.sin(2*math.pi*i/48)) for i in range(48)]),0,13,1,k=1);p.add(nut.xf(aim(ZF[:,1]),c),'stahl')
    # ---- Kopf
    h=P();d=dw
    if kind in('stock','60'):
        k=wx/55.;H=V3(HEX,float)*[wv/62.,1]+[0,d];poly=Polygon(fillet(H,5,30,True));lo=d+152
        h.add(ext(o*.985,lo-3,lo+5,1.2,k=1),K['h']);h.add(ext(rrect(wx*1.5,wv*1.2,10),lo,lo+16,3),K['h'])
        F=lambda q,x0,x1,b:ext(q,x0,x1,b,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]))
        for i in range(-4,5):
            x=i*10.6*k;pg=poly.intersection(box(-200,0,200,d+221.5-abs(i)*.4))
            if abs(i)<=1:pg=pg.difference(Polygon(circle(23,20,(2,d+200)))).difference(box(-21,d+196,25,d+260))
            for g in(pg.geoms if hasattr(pg,'geoms') else [pg]):
                if g.area>60:h.add(F(V3(g.exterior.coords)[:-1],x-1.25,x+1.25,.7),K['h'])
        up=V3(poly.intersection(box(-200,d+184,200,d+300)).exterior.coords)[:-1];dn=V3(poly.intersection(box(-200,0,200,d+185)).exterior.coords)[:-1]
        for s in(1,-1):
            a=F(up,47.5*k,53*k,1.0);b=F(dn,47.5*k,53*k,.9);V=b.V.copy();V[:,0]-=np.clip(d+185-V[:,2],0,99)*.17;b=Geo(V,b.T,b.UV);t=text_geo(K['txt'],FB,13,.9,.5,.2).xf(aim((1,0,0)),(52.9*k,-46,d+203));t2=text_geo(K['txt'],FB,13,.9,.5,.2).xf(aim((-1,0,0)),(-52.9*k,-46,d+203))
            h.add(a if s>0 else a.mir(),K['h']);h.add(b if s>0 else b.mir(),K['h']);h.add(t if s>0 else t2,'alu')
        zk=d+178
    else:
        z=d+150;m=6 if kind!='70' else 5
        for i in range(m):
            q=superell(wx*(.99-.035*i),wv*(.99-.035*i),3.4,48);zz=z+i*9.2;h.add(ext(q,zz,zz+3.4,.8,k=1),K['h'])
        h.add(lathe([(42,z-4),(42,z+m*9.2-4),(26,z+m*9.2+3),(16,z+m*9.2+3),(14,z+m*9.2-6),(0,z+m*9.2-6)],40,1.2),K['h'])
        for a in range(8):t=rad(a*45+22.5);h+=bolt(6,10,6.5,typ='inbus').xf(t=(34*math.cos(t),34*math.sin(t),z+m*9.2-3.6))
        h.add(text_geo(K['txt'],FB,15,1,.5,.2).xf(aim((0,1,0),(0,0,1)),(0,wv*.93,z+9)) if 0 else None,'alu');zk=z+m*9.2-6
    # Zuendkerze + Metallstecker mit Winkel
    pl=P();pl.add(lathe([(9,0),(9,3),(7,4)],16,.4),'stahl');pl.add(hexa(20.8,11).xf(t=(0,0,3)),'stahl');pl.add(lathe([(6.4,14),(6.2,20),(5.2,22),(5.2,40),(3,42)],16,.8),'keramik')
    cap0=sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,(0,0,20),(0,0,49),10.5,3),smin(s_cap(x,y,z,(0,0,46),(0,-24,56),9.4,8.4),s_cap(x,y,z,(0,0,24),(0,0,30),12),3),6),(-15,-36,14),(15,14,68),1.6,tris=1100);pl.add(cap0,'alu')
    pl.add(lathe([(8.6,0),(9,2),(9,8),(7,10),(6.6,20),(4.6,24),(3.6,26)],16,.6).xf(aim((0,-24,10)),(0,-24,56)),'gummi');h.add(pl.xf(rotm((1,0,0),-6),(0,2,zk)),None) if 0 else None
    h+=pl.xf(rotm((0,0,1),-28)@rotm((1,0,0),-8),(0,2,zk))
    return p+zy(h)
def plug_end(kind='stock'):
    """Kabelaustritt am Kerzenstecker (Motorbezug) -> (Punkt, Richtung)"""
    n={'stock':(7,10.),'60':(8,10.),'70':(8,8.6),'90':(9,8.6),'125':(10,8.6)}[kind];d=84+n[1]*(n[0]-1)-144;zk=d+178 if kind in('stock','60') else d+150+(5 if kind=='70' else 6)*9.2-6
    M=rotm((0,0,1),-28)@rotm((1,0,0),-8);q=M@V3([0,-48,66.])+[0,2,zk];return ZF@q,ZF@(M@unit((0,-24,10)))
INTAKE=(zp(0,-66,116),V3([0,-32.,144.]))
def manifold(rr=13.5):
    a=INTAKE[0]-ZF[:,1]*0;b=INTAKE[1];p=P((tube(spline([a,a-ZF[:,1]*10,(0,a[1]*.35+b[1]*.5-6,b[2]-4),b+[0,7,0],b],16),[(0,rr+2),(.25,rr),(.8,rr),(1,rr)],20,caps=None),'motor',None));p.add(tube([b+[0,10,0],b+[0,-1,0]],rr+2.5,20,bev=1),'motor');return p
@cached
def carb(kind='stock'):
    """BVF 16N1 bzw. Tuningvergaser. Ursprung = Bohrungsmitte, +y = Motorseite, z hoch. Anschluss vorn y=36, hinten y=-34"""
    p=P();s={'stock':1,'19':1.07,'21':1.14,'28':1.26}[kind];big=kind=='28'
    def f(x,y,z):
        d=s_cyl(x,y,z,(0,-34,0),(0,30,0),15.5,2);d=smin(d,s_cyl(x,y,z,(0,0,-16),(0,0,44 if not big else 52),17.5 if not big else 19,2),6)
        bowl=smax(smax(np.sqrt(x*x+((y+2)*.92)**2)-23.5,np.sqrt(x*x+(y+2)**2+(z+20)**2)-34,9),z+17,2);bowl=smin(bowl,s_cyl(x,y,z,(0,-2,-58),(0,-2,-50),8,2),5);fl=s_box(x,y,z,(0,-2,-17),(26,28,2.6),2.4);d=smin(d,bowl,3);d=smin(d,fl,2)
        d=smin(d,s_cyl(x,y,z,(0,-26,-6),(0,-26,33),7.5,1.5),4);d=smin(d,s_cyl(x,y,z,(-19,-10,-4),(-31,-10,-4),5.5,1),3);d=smin(d,s_cyl(x,y,z,(0,29,0),(0,37,0),19,2),2);d=smin(d,s_box(x,y,z,(0,33,17),(8,4,8),2),2)
        d=smin(d,s_cyl(x,y,z,(14,14,6),(24,22,10),4.5,1),3);return smin(d,s_cyl(x,y,z,(17,-4,-4),(29,-2,-2),6,1.2),3)
    p.add(sdf_geo(f,(-34,-38,-62),(34,40,56),1.7,tris=4600),'motor' if not big else 'schwarz')
    kn=V3([((18.5 if i%2 else 17.6)*math.cos(2*math.pi*i/44),(18.5 if i%2 else 17.6)*math.sin(2*math.pi*i/44)) for i in range(44)]);h=44 if not big else 52
    p.add(ext(kn,h-6,h+13,1.4,k=1),'plastik' if kind=='stock' else ('rot' if kind!='19' else 'messing'));p.add(lathe([(0,h+13),(14,h+13),(12,h+16),(6.5,h+17.5),(6.5,h+22),(0,h+22)],24,.8),'plastik')
    p.add(lathe([(0,h+20),(6,h+20),(6.4,h+24),(5,h+27),(5.4,h+32),(3.4,h+40),(3,h+44)],16,.7),'gummi')
    p.add(lathe([(0,30),(6,30),(6,36),(4.6,37),(4.6,48),(3.2,55),(2.6,58)],14,.6).xf(t=(0,-26,2)),'gummi')
    for q,dr in(((-31,-10,-4),(-1,0,0)),((29,-2,-2),(1,.17,.17))):p+=bolt(6,9,4,washer=False,typ='slot').xf(aim(dr),q)
    p.add(spring((25,22.8,10.4),(33,29,14),3.4,.6,4,5,10),'stahl') if 0 else None
    for sx in(1,-1):
        for sy in(1,-1):p+=bolt(4,7,3,washer=True,typ='slot').xf(aim((0,0,1)),(sx*21,sy*22-2,-14.6)) if abs(sx)>0 else P()
    p.add(tube([(14,-24,18),(24,-28,24),(27,-32,38)],3.2,10,fil=8),'messing')
    return p.xf(t=(0,0,0),S=(s,s,s))
def carb_top(kind='stock'):
    s={'stock':1,'19':1.07,'21':1.14,'28':1.26}[kind];h=44 if kind!='28' else 52;return V3([0,0,(h+43)*s]),V3([0,-26*s,60*s]),V3([27*s,-32*s,38*s])   # Gaszug, Chokezug, Benzinstutzen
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
    """Standrohre + Gabelbruecken (Teil von steer)"""
    p=P();tube_m='chrom' if kind=='stock' else 'messing'
    leg=P();leg.add(rev([(16,zin),(16,ztop)],32),tube_m);leg.add(lathe([(0,ztop+9),(0,ztop+9)],8) if 0 else lathe([(17.5,ztop-1),(17.5,ztop+3),(14,ztop+4),(14,ztop+9),(0,ztop+9)],28,.8),'stahl' if kind=='stock' else 'rot')
    leg.add(hexa(17,6).xf(t=(0,0,ztop+8.5)),'stahl' if kind=='stock' else 'rot')
    if kind!='stock':
        for k in range(4):leg.add(rev([(16.15,560+k*30),(16.15,561.5+k*30)],24),'schwarz')
    p+=leg.xf(t=(HX,0,0))+leg.xf(t=(-HX,0,0));return p
@cached
def fork_bridges(ztop=712,zlow=522,m='schwarz'):
    p=P()
    def up(x,y,z):
        X=np.abs(x);d=s_ext(np.sqrt((X-HX)**2+y*y)-23,z,ztop-25,ztop-3,3);d=smin(d,s_ext(np.sqrt(x*x+(y+OFF)**2)-31,z,ztop-22,ztop-1,3),6);t=np.clip(X/HX,0,1);d=smin(d,s_ext(np.abs(y+OFF*(1-t)-0)*.88-(17-4*t),z,ztop-20,ztop-6,3) if 0 else smax(np.abs(y+OFF*(1-t))*.88-(18-4*t),smax(np.abs(z-ztop+13)-7,X-HX,3),3),8)
        d=smax(d,-(np.sqrt((X-HX)**2+y*y)-16.2),.8);d=smin(d,s_box(X,y,z,(HX+2,-26,ztop-14),(8,7,8),2.5),3);return d
    p.add(sdf_geo(up,(-112,-82,ztop-28),(112,30,ztop+3),2.2,tris=2000),m)
    def lo(x,y,z):
        X=np.abs(x);d=s_ext(np.sqrt((X-HX)**2+y*y)-24,z,zlow-20,zlow+20,3);t=np.clip(X/HX,0,1);d=smin(d,smax(np.abs(y+OFF*(1-t))*.88-(20-3*t),smax(np.abs(z-zlow)-13,X-HX,3),4),9);d=smin(d,s_cyl(x,y,z,(0,-OFF,zlow-16),(0,-OFF,zlow+16),27,3),6)
        d=smax(d,-(np.sqrt((X-HX)**2+y*y)-16.2),.8);d=smin(d,s_box(X,y,z,(HX,-28,zlow),(8,8,13),2.5),3);return d
    p.add(sdf_geo(lo,(-112,-78,zlow-24),(112,30,zlow+24),2.3,tris=2000),m)
    for s in(1,-1):p+=bolt(8,13,5).xf(aim((s,0,0)),(s*(HX+9),-27,ztop-14));p+=bolt(8,13,5).xf(aim((s,0,0)),(s*(HX+7),-29,zlow))
    # Steuerrohr-Mutter + Gummikappe
    p.add(lathe([(30,ztop-3),(30,ztop+7),(27,ztop+10),(20,ztop+11),(17,ztop+8),(13,ztop+3),(0,ztop+3)],32,1).xf(t=(0,-OFF,0)),'gummi');p.add(hexa(32,9).xf(t=(0,-OFF,ztop+1)),'stahl') if 0 else None
    return p
@cached
def fork_lowers(kind='stock',ztub=262,clampz=203):
    """Tauchrohre mit Achsaufnahme (Teil von fork_lower)"""
    p=P();m={'stock':'motor','sport':'schwarz'}[kind]
    def leg(x,y,z):
        r=np.sqrt(x*x+y*y);d=smax(r-(20.4+1.4*np.clip((70-z)/60,0,1)),np.abs(z-(ztub-26)/2-4)-(ztub+26)/2,3);d=smin(d,s_cyl(x,y,z,(-22,0,0),(19,0,0),17,3),8);d=smax(d,-(np.sqrt(y*y+z*z)-6.6),.8);d=smin(d,s_box(x,y,z,(0,-20,-6),(8,9,8),3),5)
        d=smax(d,-s_box(x,y,z,(0,-30,-6),(1.2,20,14),.2),.6) if 0 else d
        return smin(d,smax(r-22.6,np.abs(z-ztub+6)-7,2),2)
    L=P((sdf_geo(leg,(-26,-34,-26),(26,26,ztub+4),2.0,tris=1300),m,None))
    # Gummimanschette
    if kind=='stock':L.add(lathe([(21,ztub-4),(26,ztub-4),(27,ztub),(27,ztub+17),(25,ztub+20),(23,ztub+20.5),(23,ztub+26),(20,ztub+30),(16.2,ztub+31)],36,1),'gummi')
    else:
        pr=[(24,ztub-6)]
        for i in range(11):z=ztub+i*11.5;pr+=[(25.5,z+2),(25.5,z+5),(19.5,z+8.5),(19.5,z+10)]
        pr+=[(21,ztub+128),(20,ztub+133),(16.3,ztub+134)];L.add(lathe(pr,30,2,45),'gummi')
        L.add(lathe([(21.5,60),(23,61),(23,66),(21.5,67)],30,.4),'rot');L.add(lathe([(21.5,140),(23,141),(23,146),(21.5,147)],30,.4),'rot')
    p+=L.xf(t=(HX,0,0))+L.mir().xf(t=(-HX,0,0))
    # Kotfluegelschellen
    for s in(1,-1):
        c=P((lathe([(20.6,clampz-9),(23.4,clampz-9),(23.4,clampz+9),(20.6,clampz+9)],32,.8),'motor' if kind=='stock' else 'rot',None))
        for a in(1,-1):c.add(ext(rrect(16,17,2),-6,6,1).xf(aim((s,0,0)),(0,a*28,clampz)),'motor' if kind=='stock' else 'rot');c+=bolt(6,10,4).xf(aim((s,0,0)),(s*6,a*30,clampz));c+=bolt(6,10,4,typ='mutter').xf(aim((-s,0,0)),(-s*6,a*30,clampz))
        p+=c.xf(t=(s*HX,0,0))
    # Steckachse
    p.add(rev([(6,-HX-26),(6,HX+30)],14).xf(AX),'stahl');p+=onx(bolt(12,19,10,typ='hex'),(HX+19,0,0));p+=onx(bolt(12,19,10,typ='mutter'),(-HX-22,0,0),-1);p+=bolt(6,10,4).xf(aim((-1,0,0)),(-HX-8,-22,-6));p+=bolt(6,10,4).xf(aim((1,0,0)),(HX+8,-22,-6))
    for s in(1,-1):p.add(lathe([(9,33.5),(9,HX-19)],20,0).xf(aim((s,0,0))),'stahl')
    if kind=='sport':  # Gabelbruecke (Stabi)
        q=[(-HX,30,clampz+22),(-HX*.72,44,clampz+62),(0,48,clampz+74),(HX*.72,44,clampz+62),(HX,30,clampz+22)];p.add(sweep(spline(q,24),rrect(9,26,3),up=(0,1,0)),'rot')
    return p
# ================================================================ Federbeine (lokal: oberes Auge = Ursprung, Daempfer entlang -z, L = Augenabstand; x = Seite)
def shock(kind,L,xs):
    """-> dict(o=oberer Teil, u=unterer Teil (Ursprung unteres Auge bei z=-L), f=Feder (zwischen zf0 und zf1), zf=(zf0,zf1))"""
    o=P();u=P();f=P()
    if kind=='stock':
        o.add(lathe([(0,-13),(23,-13),(24.5,-16),(24.5,-20),(19,-24),(12,-27)][::-1],36,1),'alu');o.add(rev([(6,-L*.75),(6,-26)],16),'chrom');zf=(-22,-L*.60)
        u.add(lathe([(0,-L+10),(17,-L+10),(19.5,-L+14),(19.5,-L*.62-6),(25,-L*.62-3),(25.5,-L*.62+2),(19,-L*.62+2.5),(15,-L*.62+4),(15,-L*.40),(6.5,-L*.40+3)],36,1),'schwarz');f.add(spring((0,0,zf[1]),(0,0,zf[0]),21.2,3.6,10,8,20),'feder')
    elif kind=='sport':
        o.add(lathe([(0,-12),(24,-12),(26,-15),(26,-22),(22,-26),(12,-30)][::-1],36,1),'rot');o.add(rev([(6,-L*.72),(6,-28)],16),'chrom');zf=(-24,-L*.70)
        u.add(lathe([(0,-L+10),(15,-L+10),(18,-L+15),(18,-L*.74),(26,-L*.72),(26,-L*.70),(20,-L*.695),(20,-L*.42),(18,-L*.40),(6.5,-L*.40)],36,1),'alu');f.add(spring((0,0,zf[1]),(0,0,zf[0]),23,4.4,8,8,20),'feder')
        for k in range(5):u.add(rev([(20.15,-L*.68+k*5),(20.8,-L*.68+k*5+1.2),(20.15,-L*.68+k*5+2.4)],28),'alu')
        u.add(ext(V3([((25+(1.6 if i%2 else 0))*math.cos(2*math.pi*i/24),(25+(1.6 if i%2 else 0))*math.sin(2*math.pi*i/24)) for i in range(24)]),-L*.735,-L*.70-1,1,k=1),'rot')
    else:
        o.add(lathe([(0,-10),(24,-10),(27,-14),(27,-22),(22,-28),(14,-32)][::-1],36,1),'alu');o.add(rev([(7,-L*.74),(7,-28)],16),'chrom');zf=(-25,-L*.80)
        u.add(lathe([(0,-L+10),(16,-L+10),(19,-L+14),(19,-L*.83),(28,-L*.81),(28,-L*.795),(21,-L*.79),(21,-L*.45),(18,-L*.43),(7.5,-L*.43)],36,1),'schwarz');f.add(spring((0,0,zf[1]),(0,0,zf[0]),25.5,5.2,8,9,20),'feder')
        o.add(tube([(0,-34,-34),(0,-34,-124)],15,24,bev=4),'rot');o.add(tube([(0,0,-20),(0,-20,-26),(0,-34,-36)],6,10,fil=8),'alu')   # Ausgleichsbehaelter
        for z in(-60,-100):o.add(rev([(15.6,z-4),(15.6,z+4)],24).xf(t=(0,-34,0)),'schwarz')
    eye=lambda z:P((lathe([(7,-13),(13.5,-13),(13.5,13),(7,13)],28,1.2).xf(AX,(0,0,z)),'schwarz' if kind!='sport' else 'alu',None),(rev([(5.5,-14.5),(10.5,-14.5),(10.5,14.5),(5.5,14.5)],20).xf(AX,(0,0,z)),'gummi',None))
    o+=eye(0);u+=eye(-L);b=lambda z:onx(bolt(10,17,7,typ='mutter'),(14.6,0,z));o+=b(0);u+=b(-L)
    two=lambda q:q.xf(t=(xs,0,0))+q.mir().xf(t=(-xs,0,0));return dict(o=two(o),u=two(u),f=two(f),zf=zf)
# ================================================================ Lenker/Armaturen (lokal links: x=oben, y=vorn, z=aussen; rechts per Spiegelung)
def grip(L=122,kind='stock'):
    n=24;zs=[0,0,1.5,4.5,6,7];rs=[12,22,23.5,23.5,22,17]
    m=26;Q=[]
    for i in range(m+1):
        t=i/m;zs.append(8+t*(L-14));rs.append(None)
    zs+=[L-5,L-4,L-1,L,L];rs+=[17.5,19.2,19.2,17.5,0];a=np.arange(n)*2*math.pi/n
    for z,r in zip(zs,rs):
        if r is None:
            t=(z-8)/(L-14);R=15.2+.6*math.sin(t*math.pi);
            if kind=='stock':ring=1-math.exp(-(((t*8)%1-.5)/.13)**2);ax=1-np.exp(-((((np.arange(n)/n*9)%1)-.5)/.17)**2);h=1.5*ring*ax
            else:h=1.3*(np.sin(a*3+t*22)>0)*1.0 if kind=='x' else 1.2*np.clip(np.sin(a*6+t*0)*3,0,1)*(1-math.exp(-((t-.5)/.05)**2))
            r=R+h
        r=np.broadcast_to(r,(n,));Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(n,z)],1))
    g=grid(np.stack(Q),False,True).flip();return P((g,'gummi',None))
@cached
def lever(m='schwarz',long=1.0):
    """Handhebel mit Schelle; Klemme bei z=-16 (innen), Hebel laeuft nach aussen vor dem Griff"""
    p=P();pv=V3([-3,33,-22])
    def per(x,y,z):
        d=smax(np.sqrt(x*x+y*y)-17,np.abs(z+20)-10,2.5);d=smin(d,s_box(x,y,z,(-2,21,-22),(7,13,9),3),6);d=smin(d,s_cyl(x,y,z,(-9,33,-22),(4,33,-22),7.5,1.5),3);return smin(d,s_cap(x,y,z,(-2,28,-32),(-2,34,-44),5.5,5),4)
    p.add(sdf_geo(per,(-20,-20,-54),(20,46,-6),1.8,tris=850),m)
    q=V3([(-3,33,-22),(-3,44,2),(-3,53,34),(-2,52,74),(-2,46,108),(-2,47,132)])*[1,1,1];q[:,2]=pv[2]+(q[:,2]-pv[2])*long;c=spline(q,14);r=np.interp(np.linspace(0,1,14),[0,.18,.5,.85,1],[8,6.6,6.2,5.4,5.2])
    def bl(x,y,z):
        d=None
        for i in range(len(c)-1):e=s_cap(x*1.45-(c[i][0]*.45),y,z,c[i],c[i+1],r[i],r[i+1]);d=e if d is None else np.minimum(d,e)
        d=smin(d,s_cap(x,y,z,c[-1],c[-1]+[0,.1,3],7.2),3);return d*.75
    p.add(sdf_geo(bl,(-14,18,-36),(12,64,152*max(1,long)),1.7,tris=1000),m if m!='schwarz' else 'plastik');p+=bolt(6,10,3,typ='slot').xf(aim((1,0,0)),(4,33,-22));p+=bolt(5,9,3,typ='slot').xf(aim((0,-1,0)),(0,-16,-20))
    p.add(lathe([(0,0),(5.4,0),(5.4,6),(4,7),(4,16),(3,17),(0,17)],14,.5).xf(aim((0,.45,-1)),(-2,34,-45)),'stahl');return p
LEVER_CABLE=(V3([-2,41,-61]),V3([0,.41,-.91]))
@cached
def switch_left():
    p=P();p.add(sdf_geo(lambda x,y,z:smax(smin(s_box(x,y,z,(4,1,-54),(22,20,18),4),smax(np.sqrt(x*x+y*y)-19,np.abs(z+34)-6,2),4),-s_box(x,y,z,(27,1,-54),(3,14,13),1),1),(-22,-24,-76),(30,26,-24),1.8,tris=950),'plastik')
    p.add(ext(rrect(9,14,2),22.5,28.5,1).xf(aim((1,0,0),(0,0,1)),(0,-6,-54)),'schwarz');p.add(ext(rrect(8,16,2),22.5,27.5,1).xf(aim((1,0,0),(0,0,1)),(0,7,-54)),'rot')
    p.add(lathe([(7,-3),(7,3),(5.5,5),(0,5)],18,.8).xf(aim((0,-1,0)),(6,-19,-54)),'rot')
    for z in(-68,-42):p+=bolt(4,7,2.4,typ='slot',washer=False).xf(aim((0,-1,0)),(-9,-18.6,z))
    return p
@cached
def throttle_right():
    p=P();p.add(sdf_geo(lambda x,y,z:smin(smin(smax(np.sqrt(x*x+y*y)-23,np.abs(z+12)-11,3),s_box(x,y,z,(2,0,-40),(18,18,15),4),6),s_cap(x,y,z,(10,14,-12),(-6,22,-14),7.5,6.5),4),(-28,-26,-60),(28,34,4),1.8,tris=950),'plastik')
    p.add(ext(rrect(12,20,2.5),16,22,1).xf(aim((1,0,0),(0,0,1)),(2,0,-40)),'schwarz');p.add(lathe([(0,0),(5,0),(5,5),(3.6,6),(3.6,15),(2.6,16)],14,.5).xf(aim((-.75,.4,-.5)),(-8,24,-16)),'stahl');return p
THR_CABLE=(V3([-19,30,-24]),unit((-.75,.4,-.5)))
def bar_frame(pos,out,fwd=(0,1,0)):
    """Matrix/Ort fuer Teile am linken Lenkerende (pos = Griffinnenkante)"""
    return aim(out,fwd),V3(pos,float)
def mirror_round(d=112):
    """Rundspiegel mit Stange; lokal: Fuss = Ursprung, Stange z hoch; Glas zeigt nach -y"""
    p=P();p.add(lathe([(0,-14),(5,-14),(5,-2),(8.5,-2),(8.5,7),(6,8),(5,9)],16,.6),'stahl');q=[(0,0,4),(0,2,18),(-22,14,62),(-58,20,128),(-66,20,142)];p.add(tube(q,3.6,12,fil=18),'chrom');c=V3([-74,8,156]);M=aim((.10,-1,-.06))
    p.add(lathe([(d/2-1,3),(d/2+3.2,3.2),(d/2+3.8,6),(d/2+3.2,8.6),(d/2-3,8.8)],56,1).xf(M,c),'gummi');b=rev([(d/2+2,6),(d/2-2,1),(d*.36,-9),(d*.20,-19),(14,-26),(9,-33),(8,-39),(0,-39)][::-1],48);p.add(b.xf(M,c),'plastik')
    p.add(rev([(d/2-1,6.4),(d*.3,7.4),(0,7.8)],56).xf(M,c),'spiegel');return p
def mirror_sport():
    """Lenkerendenspiegel; lokal: Fuss = Ursprung"""
    p=P();p.add(lathe([(0,-12),(5,-12),(5,-2),(8,-2),(8,6),(5,8)],16,.6),'rot');p.add(tube([(0,0,4),(0,4,22),(-34,14,58),(-52,16,70)],4,12,fil=14),'schwarz');o=fillet([(-52,-20),(50,-14),(58,10),(30,24),(-46,20)],[14,14,14,16,14],14,True);c=V3([-76,4,84]);M=aim((.12,-1,-.05))
    p.add(cover(o,[(3,-16),(1,-10),(0,-2),(0,5),(.8,6.4),(2.4,6.4)],0,True).xf(M,c),'schwarz');p.add(cap(inset(ccw(o),2.6),6.6).xf(M,c),'spiegel');return p

# ================================================================ Leuchten (lokal: Achse z = Leuchtrichtung, y = oben)
def headlight(kind='stock',R=74):
    """Scheinwerfer; Ursprung = Mitte Streuscheibe hinten (Ringebene), Topf nach -z. led = moderner LED-Einsatz"""
    p=P();pot=[(0,-92),(26,-91),(46,-84),(60,-70),(69,-50),(72.5,-28),(73,-8),(73,0),(70,1)][::1];p.add(rev(fillet(pot,[0,0,14,20,20,20,8,1,0],12),56),'plastik')
    p.add(lathe([(R-1.5,-12),(R+2.4,-12),(R+3.4,-9),(R+3.2,2),(R,7.5),(R-5,8.5),(R-7,6.5),(R-7.5,2)],60,1.6,18),'chrom')
    r0=R-6.5
    if kind=='stock':
        n=14;rf=[(r0*(i/n),-46+46*(i/n)**2) for i in range(1,n+1)];rf[0]=(9,-45.6);p.add(rev([(r,h) for r,h in rf],56),'licht_vorn',b=.0).it[-1]
        p.it[-1]=(p.it[-1][0].flip(),'licht_vorn',0.0);p.add(lathe([(6.5,-46),(6.5,-28),(8,-27),(8,-12),(6,-7),(0,-5)],20,1.5),'licht_vorn',b=1.0);p.add(lathe([(11,-22),(11.5,-14),(9,-6),(0,-3.5)],20,1),'chrom') if 0 else None
        ds=[(r0*t,9.5*math.sqrt(max(0,1-(t*.93)**2))-2) for t in np.linspace(1,0,12)];g=rev(ds,56);g.UV=g.V[g.T][:,:,:2]/100.;p.add(g,'glas',1.0)
    else:
        p.add(cap(circle(r0,48),-8),'plastik');p.add(lathe([(r0-12,-7),(r0-12,-1.5),(r0-3,-1.5),(r0-3,-7)][::-1],56,1),'licht_vorn',b=.75)
        for x,y in((0,17),(0,-17)):
            q=P((lathe([(21,-8),(21,-2),(18.5,0),(17,-3)],32,.6),'chrom',None),(rev([(17,-6),(15.5,0),(11,3.6),(5,5.4),(0,5.9)],32),'licht_vorn',1.0));p+=q.xf(t=(x,y,0))
        for s in(1,-1):p.add(ext(rrect(5,30,2),-8,-3,1).xf(t=(s*33,0,0)),'licht_vorn',b=.6)
        ds=[(r0*t,7.5*math.sqrt(max(0,1-(t*.93)**2))-1) for t in np.linspace(1,0,8)];p.add(rev(ds,48),'glas')
    p.add(lathe([(0,0),(9,0),(11,4),(11,12)][::-1],20,.6).xf(aim((0,0,-1)),(0,0,-88)),'gummi');return p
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
    p.add(bend(cap(inset(inn,-3),-13)),'plastik');p+=P((lathe([(24,-14),(24,-4),(21,-2),(19,-5)],36,.8),'chrom',None),(rev([(19,-9),(17,-3),(11,1),(5,2.8),(0,3.2)],36),'licht_vorn',1.0)).xf(t=(0,-22,-1))
    for s in(1,-1):p.add(ext(fillet([(26,-32),(41,-28),(43,-10),(30,-10)],4,20,True)*[s,1],-14,-8,1.5),'licht_vorn',b=.7)
    p.add(bend(cap(inset(inn,-1),-3)),'glas')
    for s in(1,-1):
        p.add(tube([(s*70,40,-44),(s*80,40,-78)],5,12),'schwarz')
    return p
def blinker(front=True):
    """runder Blinker: Ursprung = Stielanschluss seitlich im Gehaeuse; Lichtachse +z, Glas bei z~20"""
    p=P();p.add(lathe([(0,-44),(12,-44),(15.5,-40),(17.5,-24),(26,-10),(37,2),(40.5,8),(40.5,17),(38,18)],28,2.2,48),'plastik')
    pr=[(38.5,17),(41,18.5),(41.4,27)];pr+=[(41.4-1.0-i*4.2+(.8 if i%2 else 0),30.5+.78*i-(.9 if i%2 else 0)) for i in range(9)]+[(0,37.5)];p.add(rev(pr,28),'blinker');p.add(ext(rrect(7,5,1.5),0,4,.8,k=1).xf(aim((0,1,0),(0,0,1)),(0,40,23)),'blinker');return p
def stalk(a,b,r=6):
    p=P();p.add(tube([a,b],r,14),'chrom');d=unit(np.asarray(b,float)-a);p.add(lathe([(r,0),(r+2.4,0),(r+2.4,6),(r,6)],16,.6).xf(aim(d),np.asarray(a)+d*4),'stahl');return p
def taillight():
    """Rundes S51-Ruecklicht: Ursprung = Rueckseite, Licht nach +z"""
    p=P();p.add(lathe([(0,0),(34,0),(46,5),(55,14),(57,24),(57,46),(55,47)],52,3,14),'plastik');pr=[(55.5,45),(58,46.5),(58.5,52)]
    n=22;Q=[];L=[(58.5,52),(58.5,82),(57,87),(53,90)]+[(50-i*5.4,91.2+(0 if i%2 else .9)) for i in range(9)]+[(0,92)];a=np.arange(48)*2*math.pi/48
    for i,(r,h) in enumerate(pr+L):Q.append(np.stack([r*np.cos(a),r*np.sin(a),np.full(48,h)],1))
    g=grid(np.stack(Q,1),True,False);p.add(g,'licht_hinten')
    for k in range(6):t=rad(k*60+30);p.add(ext(rrect(7,26,2),0,3,.8,k=1).xf(aim((math.cos(t),math.sin(t),0),(0,0,1)),(57.6*math.cos(t),57.6*math.sin(t),68)),'licht_hinten')
    for s in(1,-1):p.add(lathe([(6,86),(6,93.5),(4,95),(0,95)],16,.6).xf(t=(s*30,0,0)),'licht_hinten')
    return p
def speedo_pod():
    """Tacho im Topf: Ursprung = Zifferblattmitte, +z = Blickseite, +y = oben. Zeiger separat (needle)"""
    p=P();p.add(rev(fillet([(0,-66),(18,-66),(30,-63),(33,-58),(33,-46),(37,-45),(40.5,2),(39,3)],[0,0,4,3,1,1.5,1,0],25),48),'plastik');p.add(lathe([(39.5,-1),(41.2,-1),(41.2,4),(39,6.5),(35.5,6.5),(34.6,4),(34.6,1)],-52,.8,20),'chrom');p.add(rev([(34.7,1.2),(34.7,-.2)],-52),'schwarz')
    d=cap(circle(36,52),0);d.UV=(d.V[d.T][:,:,:2]/72+.5)*[1,-1]+[0,1];p.add(d,'tacho');p.add(rev([(35,5.2),(20,6),(0,6.2)],44),'glas')
    p.add(lathe([(0,0),(6,0),(6,8),(4,9),(4,22)][::-1],14,.5).xf(aim((0,0,-1)),(0,0,-64)),'stahl');return p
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
def weld(c,L,s,r,amp=.9,n=40):
    p0,d=along(c,L,s);a=np.arange(n)*2*math.pi/n;q=np.stack([(r+.5)*np.cos(a),(r+.5)*np.sin(a),np.sin(a*n/3)*.5],1);return tube(np.concatenate([q,q[:1]]),1.5*amp,6,caps=None).xf(aim(d),p0)
def tailend(c,L,s,r,m='schwarz',depth=22):
    """dunkles Endrohr-Loch"""
    p0,d=along(c,L,s);return P((rev([(r,.2),(r*.96,-depth),(0,-depth)][::-1],28).flip().xf(aim(d),p0+d*.25) if 0 else rev([(0,-depth),(r*.94,-depth),(r,.4)],28).flip().xf(aim(d),p0),m,None))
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
    p=P();p.add(rev(fillet([(0,0),(30,0),(34,4),(44,60),(50,130),(50,250),(44,310),(30,365),(12,402),(0,412)],[0,2,3,40,60,60,60,60,20,0],8),56),'dekor2');p.add(lathe([(0,-14),(0,-14)],8) if 0 else rev(fillet([(16,6),(20,-8),(31,-34),(33,-34),(33,-31),(24,-6),(22,6)],[0,8,0,0,0,8,0],15),40),'chrom')
    for z,r in((62,45),(252,50.4)):p.add(lathe([(r-1,z-6),(r+1.6,z-6),(r+1.6,z+6),(r-1,z+6)],52,.8),'chrom')
    for k in range(4):
        o=fillet([(40,20),(96,-30),(100,20),(74,86),(46,118)],[0,8,10,30,0],14,True);p.add(ext(o,-2.6,2.6,1.6).xf(V3([[1,0,0],[0,0,-1.],[0,1,0]])).xf(rotm((0,0,1),45+k*90)),'rot')
    for a in(0,180):p.add(lathe([(0,0),(17,0),(17,4),(13,5)][::-1] if 0 else [(13,-2),(18,-2),(18,3),(14,5),(12.5,3)],32,.8).xf(aim((1,0,0)),(48.5,0,200)).xf(rotm((0,0,1),a)),'chrom');p.add(rev([(13,2),(8,4),(0,4.6)],24).xf(aim((1,0,0)),(48.5,0,200)).xf(rotm((0,0,1),a)),'glas2')
    return p
def ledstrip(pts,r=5):
    """Unterlicht: Alu-Schiene mit Leuchtlinse"""
    p=P();c=fillet(pts,14);p.add(sweep(c,V3([(-r-1.5,-2),(r+1.5,-2),(r+1.5,4),(-r-1.5,4)]),up=(0,0,1)),'schwarz');p.add(sweep(c,V3([(-r,-5.5),(-r*.6,-7),(r*.6,-7),(r,-5.5),(r,-1.5),(-r,-1.5)]),up=(0,0,1)),'unterlicht');return p
def plate(w=130,h=130):
    """Versicherungskennzeichen, Mitte = Ursprung, Schrift nach +z, y oben"""
    o=rrect(w,h,9,20);p=P();g=ext(o,-.6,.6,.3,k=1);p.add(g,'stahl');c=cap(inset(ccw(o),.5),.75);c.UV=c.V[c.T][:,:,:2]/[w,-h]+.5;p.add(c,'schild')
    for x in(-32,32):p+=bolt(5,9,3,typ='hex').xf(t=(x,h/2-12,.7))
    return p
@cached
def chaincase(L1=101,zt=52,zb=-55):
    """Kettenkasten rechts, Ursprung = Hinterachse, x 36..64; Schlauchstutzen vorn bei y=L1"""
    p=P()
    def f(x,y,z):
        r=np.sqrt(y*y+z*z);d2=smin(r-79,np.maximum(np.abs(y-L1*.5)-L1*.5,np.abs(z+1)-66),14);d=s_ext(d2,x,36,64,7);d=smax(d,-s_ext(r-57,x,61.5,80,1),1.2);d=smax(d,-s_ext(r-26,x,30,80,1),1);
        for h in(zt,zb):d=smin(d,s_box(x,y,z,(50,L1+4,h),(11,9,13),4),3)
        return d
    p.add(sdf_geo(f,(34,-84,-84),(66,L1+16,84),2.2,tris=2800),'plastik')
    for a in(30,150,270):t=rad(a);p+=bolt(5,9,3,typ='slot').xf(aim((1,0,0)),(61.5,66*math.cos(t)*.96,66*math.sin(t)*.96)) if 0 else P()
    return p
def chainhose(a,b,sag=0,n=11):
    """Gummischlauch mit Faltenbalg am hinteren Ende (a hinten)"""
    a=V3(a,float);b=V3(b,float);m=(a+b)/2+[0,0,-sag];c=spline([a,a+(b-a)*.25+[0,0,-sag*.7],m,b],12);L=np.linalg.norm(np.diff(c,axis=0),axis=1).sum();r=[(0,15)]
    s=4
    for i in range(n):r+=[((s)/L,15.3),((s+2.6)/L,18.8),((s+4.6)/L,18.8),((s+7.2)/L,15.3)];s+=8.2
    r+=[((s+3)/L,14.2),(1-18/L,14.2),(1-16/L,16.5),(1,16.5)];g=tube(c,V3(r),14,caps='flat');return P((g,'gummi',None))
@cached
def footpeg(L=105,m='gummi'):
    """Fussraste, Achse z (aussen), Ursprung innen"""
    pr=[(9,0),(9,8),(16,9),(16,13)]
    nr=max(4,int((L-26)/9));st=(L-26)/nr
    for i in range(nr):z=14+i*st;pr+=[(16.4,z),(16.4,z+st*.62),(14.0,z+st*.7),(14.0,z+st*.95)]
    pr+=[(16.4,L-10),(19.5,L-8.5),(19.5,L-2),(17,L),(0,L)];p=P((rev(pr,18),m,None));return p
