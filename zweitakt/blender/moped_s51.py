#!/usr/bin/env python3
"""SIMSON S51 B2-4 – nach Massen und entzerrten Referenzfotos (docs: siehe QUELLEN). Aufruf:
  python3 blender/moped_s51.py            -> game/assets/models/mopeds/s51.glb
  python3 blender/moped_s51.py --bild a,b -> Schnellbilder (Entwicklung), --teile=frame,steer… nur bestimmte Knoten"""
import os,sys,time
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from moped_lib import *
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WB=605.0;ZA=270.0;RAKE=27.0
AF=V3([0,WB,ZA]);AR=V3([0,-WB,ZA]);PIV=V3([0,-215,290.])                         # Vorder-/Hinterachse, Schwingenlager
FR=V3([[1,0,0],[0,math.cos(rad(RAKE)),-math.sin(rad(RAKE))],[0,math.sin(rad(RAKE)),math.cos(rad(RAKE))]])      # Gabelbezug: Spalten x, y', z'
def fk(p):return p.xf(FR,AF)
def fp(x,y,z):return AF+FR@V3([x,y,z],float)
ST=fp(0,-OFF,595)                                                                # Ursprung "steer" auf der Lenkachse
EN=V3([0,48,293.])                                                               # Kurbelwelle
C0=V3([-71,502.])
def RP(y,z,x=0):
    """Punkt aus dem entzerrten Foto, auf Ebene |x| parallaxenkorrigiert"""
    k=1-abs(x)/3450.;q=(V3([y,z],float)-C0)*k+C0;return V3([x,q[0],q[1]])
def dirR(d,u=(0,0,1)):
    """Marker-Drehung: Godot -Z zeigt nach d, +Y nach u"""
    d=unit(d);u=np.asarray(u,float);u=unit(u-d*np.dot(u,d));return np.stack([np.cross(d,u),d,u],1)
sstep=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((x-a)/(b-a),0,1))
def ytab(y,ys,vs):
    """glatte Interpolation (monotone kubisch)"""
    from scipy.interpolate import PchipInterpolator
    return PchipInterpolator(ys,vs)(np.clip(y,ys[0],ys[-1]))
def surf_x(fn,y,z,lo=20,hi=140):
    """x>0, bei dem fn(x,y,z)=0 (Aussenflaeche)"""
    y=np.atleast_1d(np.asarray(y,float));z=np.atleast_1d(np.asarray(z,float));a=np.full(y.shape,float(lo));b=np.full(y.shape,float(hi))
    for _ in range(26):m=(a+b)/2;i=fn(m,y,z)<0;a=np.where(i,m,a);b=np.where(i,b,m)
    return (a+b)/2

# ---------------------------------------------------------------- Tank
TS=fillet([(-184,755),(-181,779),(-166,794),(-140,802),(-60,816),(50,829),(150,838),(206,840),(229,838),(243,812),(258,779),(271,747),(277,727),(268,714),(200,682),(100,636),(20,603),(-12,599),(-50,606),(-100,627),(-150,651),(-185,672)],[30,24,30,60,0,0,60,10,16,30,60,60,18,20,60,90,40,40,60,90,60,18],12,True)
PANEL=fillet([(-162,772),(196,806),(212,796),(243,742),(228,716),(110,659),(-10,640),(-60,650),(-150,694),(-166,720)],[26,14,16,18,30,60,60,60,40,24],12,True)
def tank_w(y):return ytab(y,[-190,-150,-90,-20,60,130,200,245,280],[99,108,115.5,120.5,121,116,103,93,86])
def tank_sdf(x,y,z,rec=True):
    X=np.abs(x);W=tank_w(y);zc=ytab(y,[-190,-150,-20,60,130,235,280],[700,690,652,650,672,716,728])
    zz=z+X*X*.00125*sstep(700,790,z)-2.6*(1-sstep(9,19,X))*sstep(760,800,z)*sstep(-172,-130,y)*(1-sstep(196,214,y))
    d2=s_poly(y,zz,TS) if np.ndim(x)==1 and np.shape(x)==np.shape(y) else s_poly(y+X*0,zz,TS)
    up=(X-(W-np.maximum(z-zc,0)*.115))*.992;lo=(X-(W-(zc-z)*.98))*.715;sd=smax(up,lo,26);k=12+24*sstep(715,800,z)+10*(1-sstep(-160,-90,y));d=smax(d2,sd,k)
    if rec:
        m=1-sstep(-5,7,s_poly(y,z,PANEL)+3);m=m*(1-.75*(1-sstep(650,712,z-(y*.02))))*sstep(-170,-60,y);d=d+3.4*m
    r=np.sqrt((x)**2+(y-80)**2);d=smin(d,smax(r-26.5,np.abs(z-820)-26,2),9);return d
@cached
def tank():
    p=P();g=sdf_geo(tank_sdf,(-126,-192,594),(126,284,850),2.2,tris=7600);p.add(g,'lack',dict(uv2=uv_tank))
    # Falznaht rundum
    ys=np.concatenate([np.linspace(-183,-60,14),np.linspace(-45,262,30)]);zb=np.array([min(TS[k][1]+(TS[(k+1)%len(TS)][1]-TS[k][1])*((y-TS[k][0])/(TS[(k+1)%len(TS)][0]-TS[k][0]+1e-9)) for k in range(len(TS)) if min(TS[k][0],TS[(k+1)%len(TS)][0])<=y<=max(TS[k][0],TS[(k+1)%len(TS)][0]) and abs(TS[k][0]-TS[(k+1)%len(TS)][0])>1e-6) for y in ys])
    zz=zb+7;xx=surf_x(lambda x,y,z:tank_sdf(x,y,z,False),ys,zz,4,126);R=np.stack([xx+1.2,ys,zz],1);L=R*[-1,1,1];front=[V3([xx[-1]*math.cos(t)+1.2*0,ys[-1]+10*math.sin(t),zz[-1]+7*math.sin(t)]) for t in np.linspace(.25,math.pi-.25,9)];back=[V3([-xx[0]*math.cos(t),ys[0]-3*math.sin(t),zz[0]]) for t in np.linspace(.15,math.pi-.15,9)]
    loop=np.concatenate([R,V3(front),L[::-1],V3(back)]);loop=resample(loop,110,True);p.add(sweep(loop,rrect(9,3.0,1.4,95),closed=True,up=(0,0,1)),'lack')
    # Tankdeckel
    kn=V3([((31.2+(.7 if i%2 else 0))*math.cos(2*math.pi*i/88),(31.2+(.7 if i%2 else 0))*math.sin(2*math.pi*i/88)) for i in range(88)]);c=P((ext(kn,0,9.5,1.2,k=1),'alu',None));c.add(lathe([(29.5,9),(29.5,11.6),(26,13.6),(20,14.2),(0,14.8)][::1],56,1.2),'alu');c.add(lathe([(26,-6),(27.5,-6),(27.5,1),(26,1)],40,.4),'gummi')
    t=text_polys('ZWEITAKT  1:50  ',FX,6.2,1.4)
    def ring(V):
        a=math.pi/2-V[:,0]/24.6;r=24.6-0+V[:,1]-2.2;return np.stack([r*np.cos(a),r*np.sin(a),13.4-(r-20)*.06+V[:,2]],1)
    g=text_geo('GEMISCH 1:50 · ZWEITAKT ·',FX,5.6,.7,1.15,0,center=False,seg=2);c.add(Geo(ring(g.V),g.T,g.UV),'alu');p+=c.xf(rotm((1,0,0),2.2),(0,80,846));return p
def uv_tank(V,N):
    """Seitenprojektion in den Atlas: 500 x 250 mm -> obere Haelfte"""
    y=V[:,1];z=V[:,2];r=N[:,0]>=0;u=np.where(r,(y+210)/526.,(290-y)/526.);v=(856-z)/526.;m=np.abs(N[:,0])>.12;return np.stack([np.where(m|True,np.clip(u,0,.9985),.9985),np.clip(v,0,.9985)],1)
def uv_cover(V,N):
    y=V[:,1];z=V[:,2];r=V[:,0]>=0;u=np.where(r,(y+365)/526.,(-45-y)/526.);v=.5+(640-z)/526.;return np.stack([np.clip(u,0,.9985),np.clip(v,0,.9985)],1)

# ---------------------------------------------------------------- Seitendeckel ("Herzkasten")
CO=V3([RP(y,z,95)[1:] for y,z in((-357,556),(-348,583),(-326,605),(-292,620),(-250,629),(-205,631),(-155,628),(-112,619),(-80,602),(-60,577),(-51,548),(-53,518),(-65,484),(-86,450),(-112,421),(-140,398),(-168,382),(-196,375),(-222,377),(-250,388),(-280,408),(-308,438),(-330,474),(-347,515))])
COd=spline(CO,60,True)
def cover_sdf(x,y,z):
    r=np.sqrt(((y+205)/150)**2+((z-510)/125)**2);f=101-9*r*r;d2=s_poly(y,z,COd);d=smax(d2,x-f,24);q=np.sqrt((y+205)**2+(z-601)**2);d=d+7.0*(1-sstep(11,27,q))
    return smax(d,-(x-57),.5)
@cached
def side_cover():
    p=P((sdf_geo(cover_sdf,(56,-366,368),(106,-44,640),2.2,tris=3600),'lack',dict(uv2=uv_cover)));rim=np.concatenate([np.full((len(COd),1),58.),COd],1);p.add(sweep(rim,rrect(3,5,1.2,90),closed=True,up=(1,0,0)),'lack')
    p.add(lathe([(0,0),(9.6,0),(10.2,1),(10.2,3.4),(8.6,4.6),(0,4.6)][::1],28,.5).xf(AX,(92.5,-205,601)),'chrom');p.add(ext(rrect(1.6,9,.6),0,.6,0).xf(AX@rotm((0,0,1),15),(97.0,-205,601)),'schwarz');return p
@cached
def airbox():
    """Luftberuhigungskasten zwischen den Deckeln"""
    p=P();o=ccw(inset(ccw(COd),9))
    def f(x,y,z):d=s_ext(s_poly(y,z,o),x,-59,59,5);d=smin(d,s_cyl(x,y,z,(0,-110,452),(0,-70,449),23,3),8);return smin(d,s_box(x,y,z,(0,-215,636),(40,70,9),4),5)
    p.add(sdf_geo(f,(-62,-362,366),(62,-62,650),3.4,tris=1800),'plastik');return p

# ---------------------------------------------------------------- Sitzbank
SS=fillet([(-806,651),(-400,649),(-330,653),(-222,691),(-206,716),(-203,742),(-207,766),(-226,778),(-262,777),(-340,767),(-420,762),(-520,762),(-620,765),(-720,770),(-790,783),(-816,781),(-828,764),(-827,735),(-815,690)],[12,90,60,40,20,20,16,20,60,120,120,120,150,120,30,18,18,60,30],10,True)
def seat_w(y):return ytab(y,[-830,-800,-740,-600,-470,-380,-300,-240,-200],[106,118,124,126,123,115,104,93,84])
def seat_sdf(x,y,z):
    X=np.abs(x);W=seat_w(y);zz=z+X*X*.00075*sstep(690,760,z);d2=s_poly(y+X*0,zz,SS);s=(X-(W-3.5*np.clip((z-690)/80,-.4,1)**2-2.2*np.clip((690-z)/40,0,1)**2))*.99;k=9+27*sstep(695,775,z)+8*(sstep(-800,-830,y) if 0 else 0);return smax(d2,s,k)
def seat_line(fn,y,z0,n=60,zc=700,off=1.0):
    """Konturlinie quer ueber die Bank bei y (von links unten ueber oben nach rechts unten)"""
    a=np.linspace(rad(-30),rad(210),n);dx,dz=np.cos(a),np.sin(a);lo=np.full(n,20.);hi=np.full(n,170.)
    for _ in range(26):
        m=(lo+hi)/2;x=m*dx;z=zc+m*dz;Y=np.interp(z,[640,790],[y[0],y[1]]) if np.ndim(y) else np.full(n,y);i=fn(x,Y,z)<0;lo=np.where(i,m,lo);hi=np.where(i,hi,m)
    m=(lo+hi)/2+off;x=m*dx;z=zc+m*dz;Y=np.interp(z,[640,790],[y[0],y[1]]) if np.ndim(y) else np.full(n,float(y));k=z>z0;return np.stack([x,Y,z],1)[k]
def band(c,w,t):
    """flacher Riemen entlang Konturlinie (Breite in y)"""
    d,_,_=frames(c);n=np.cross(d,[0,1,0]);n/=np.linalg.norm(n,axis=1,keepdims=True);n*=np.sign(np.sum(n*(c-[0,c[0][1],700]),1))[:,None];y=V3([0,1.,0]);se=[(-w/2,-.4),(-w/2,t*.6),(-w/2+1.2,t),(w/2-1.2,t),(w/2,t*.6),(w/2,-.4)];Q=np.stack([c+y*a+n*b for a,b in se],1);g=grid(Q,False,False);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);s=np.sum(f*(q.mean(1)-[0,c[0][1],700]));return g if s>0 else g.flip()
@cached
def seat(kind='stock'):
    p=P();base=lambda pts,w,z0,z1:ext(fillet(pts,20,20,True),z0,z1,1.5)
    if kind=='stock':
        fn=seat_sdf;p.add(sdf_geo(fn,(-130,-834,644),(130,-198,790),3.0,tris=4800),'sitz')
        for Y in((-752,-846),(-212,-203)):c=seat_line(fn,Y,655,64,off=.25);p.add(tube(c,1.35,6,caps=None),'sitz')
        c=seat_line(fn,-537,653,72,off=.3);p.add(band(c,25,2.6),'plastik')
        for s in(-9,9):p.add(tube(c+V3([0,s,0])+unit((0,0,1))*0,.1,4,caps=None),'sitz') if 0 else None
        c=seat_line(fn,-537,653,40,off=2.4)
        t=text_geo('S51',FB,26,.5,1,0).xf(aim((0,-1,.18),(0,0,1)),(0,-829.5,738));p.add(t,'dekorw')
    elif kind=='lang':   # Enduro-Bank mit Quersteppung
        def fn(x,y,z):return seat_sdf(x,y,z)
        def f2(x,y,z):
            top=sstep(700,745,z);q=np.abs(((y+230)/34.)%1-.5)*2;return seat_sdf(x,y,z-7*top*0)+top*4.2*(q**6)*sstep(-232,-262,y)*(1-sstep(-770,-800,y)) if 0 else seat_sdf(x,y,z)+top*4.4*np.where((y<-245)&(y>-790),q**5,0)
        p.add(sdf_geo(f2,(-130,-834,644),(130,-198,792),2.7,tris=16000),'sitz')
        for Y in((-752,-846),(-212,-203)):c=seat_line(fn,Y,655,64,off=.25);p.add(tube(c,1.35,6,caps=None),'sitz')
    else:                # Hoecker-Sitzbank (Cafe Racer)
        S=fillet([(-600,651),(-400,649),(-330,653),(-222,691),(-206,712),(-204,734),(-214,752),(-240,756),(-330,744),(-460,738),(-560,744),(-606,760),(-612,700)],[4,90,60,40,20,16,14,16,80,120,60,14,20],10,True)
        def fn(x,y,z):
            X=np.abs(x);d2=s_poly(y+X*0,z+X*X*.0009*sstep(690,745,z),S);W=ytab(y,[-620,-560,-460,-380,-300,-240,-200],[110,114,112,108,100,91,82]);k=8+20*sstep(690,745,z);q=np.abs(((y+240)/30.)%1-.5)*2;return smax(d2,(X-W)*.99,k)+sstep(715,738,z)*3.2*np.where((y<-256)&(y>-585)&(X<72),q**5,0)
        p.add(sdf_geo(fn,(-120,-618,644),(120,-198,768),2.7,tris=11000),'sitz')
        H=fillet([(-598,651),(-600,792),(-622,818),(-660,822),(-740,800),(-842,752),(-862,728),(-856,700),(-810,662),(-790,652)],[3,18,18,30,80,40,14,14,30,12],10,True)
        def fh(x,y,z):
            X=np.abs(x);d2=s_poly(y+X*0,z+X*X*.0013*sstep(700,800,z),H);W=ytab(y,[-870,-840,-780,-700,-640,-590],[46,66,92,109,115,116]);return smax(d2,(X-W+np.clip((z-690)/110,0,1)**2*12)*.97,30-18*(1-sstep(665,710,z)))
        p.add(sdf_geo(fh,(-122,-868,644),(122,-592,828),3.0,tris=6500),'lack');pad=sdf_geo(lambda x,y,z:smax(smax(np.abs(y+594)-9,np.abs(z-770)-34,7),np.abs(x)-84,14),(-90,-608,730),(90,-582,808),3,tris=900);p.add(pad,'sitz')
        p.add(text_geo('51',FB,58,.6,0,0).xf(aim((1,0,.12),(0,0,1)),(107,-716,733)),'dekorw') if 0 else None
    yb=-600 if kind=='hoecker' else -806;o=fillet([(-96,-330),(-104,-420),(-112,yb+30),(-90,yb),(90,yb),(112,yb+30),(104,-420),(96,-330)],[10,20,24,20,20,24,20,10],20,True);p.add(ext(o,641,652,1.5,k=1),'schwarz');return p

# ---------------------------------------------------------------- Kotfluegel
def fender(yc,zc,R,a0,a1,hw,dep,n=34,m=8,d0=5,d1=5,th=1.5):
    """Blech-Kotfluegel: Winkel ab senkrecht, + = nach vorn; Ends gerundet (d0/d1 Grad)"""
    t=np.linspace(-1,1,m*2+1);e=np.abs(t);x=hw*np.sign(t)*(1-(1-e)**1.55);dz=dep*(1-(1-e**2.7)**(1/1.9));s=np.linspace(0,1,n);out=[];A0=a0-np.sign(a0-a1)*d0*e**3;A1=a1+np.sign(a0-a1)*d1*e**3
    def sheet(o):
        nx=np.gradient(dz);tx=np.gradient(x);l=np.hypot(nx,tx);X=x-o*nx/l*1;r=R-dz-o*tx/l;Q=np.empty((n,len(t),3))
        for i,u in enumerate(s):a=np.radians(A0*(1-u)+A1*u);Q[i]=np.stack([X,yc+r*np.sin(a),zc+r*np.cos(a)],1)
        return Q
    O=sheet(0);I=sheet(th);g=grid(O);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if np.sum(f*(q.mean(1)-[0,yc,zc]))>0 else g.flip();h=grid(I);q=h.V[h.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);h=h if np.sum(f*(q.mean(1)-[0,yc,zc]))<0 else h.flip()
    ed=np.concatenate([(O[:,0]+I[:,0])/2,((O[-1]+I[-1])/2)[1:-1],((O[:,-1]+I[:,-1])/2)[::-1],((O[0]+I[0])/2)[::-1][1:-1]]);bead=tube(np.concatenate([ed,ed[:1]]),1.9,7,caps=None);return [g,h,bead]
def fpt(yc,zc,R,a,x=0,dr=0):a=rad(a);return V3([x,yc+(R+dr)*math.sin(a),zc+(R+dr)*math.cos(a)])
def flap(yc,zc,R,a,hw,L,dirn):
    """Gummi-Spritzlappen am Kotfluegelende"""
    n=9;m=13;Q=np.empty((n,m,3));Q2=Q.copy();base=fpt(yc,zc,R,a);b=rad(a);tan=V3([0,math.cos(b),-math.sin(b)])*(1 if dirn>0 else -1);rd=V3([0,math.sin(b),math.cos(b)])
    for i in range(n):
        s=i/(n-1);w=hw*(1.02-.10*s+.16*s*s)
        for j in range(m):t=j/(m-1)*2-1;e=abs(t);k=26*(1-.75*s)*(1-(1-e**2.4)**.6);c=base+tan*(-18+L*s)+rd*(2.4+L*.42*s**1.8-k);Q[i,j]=c+[w*t*(1-.06*s*0),0,0];Q2[i,j]=Q[i,j]-rd*3.2-tan*1.5*0
        if s>.8:Q[i,:,:]-=tan*0
    g=grid(Q);h=grid(Q2);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);up=np.sum(f@rd)>0;g=g if up else g.flip();h=h.flip() if up else h;ed=np.concatenate([Q[:,0],Q[-1,1:-1],Q[::-1,-1],Q[0,::-1][1:-1]])-rd*1.6
    p=P((g,'gummi',None),(h,'gummi',None),(tube(np.concatenate([ed,ed[:1]]),1.75,7,caps=None),'gummi',None))
    for s in(1,-1):q=base+tan*-9+[s*hw*.62,0,0];p+=bolt(5,9,3).xf(aim(rd),q+rd*(2.4-26*(1-(1-.62**2.4)**.6)+2.2))
    return p
FV=(605,280,304);FH=(-627,306,319)
def fender_front(kind='stock'):
    p=P()
    if kind=='stock':
        for g in fender(*FV,41,-103,53,45,n=40):p.add(g,'lack2')
        p+=flap(*FV,-103,46,92,-1)
        # Halteblech zu den Gabelschellen + Strebe
        c=fp(0,30,203);
        for s in(1,-1):
            a=fp(s*(HX-13),30,203);b=fp(s*(HX-13),-28,203);o=[(-34,-10),(34,-10),(26,26),(8,52),(-10,50),(-26,24)];pl=ext(fillet(o,5,20,True),-1.2,1.2,.5,k=1).xf(V3([FR@V3([0,1,0]),FR@V3([0,0,1]),[1,0,0]]).T,fp(s*(HX-17),0,203));p.add(pl,'lack2')
            f1=fpt(*FV,24,s*52,-43);f2=fpt(*FV,-86,s*52,-43);m=fp(s*(HX-8),24,196);m2=fp(s*(HX-8),-26,196);p.add(tube([m,m*.5+f1*.5+[s*5,0,0],f1+[s*3,0,0]],4.2,10,fil=60),'lack2');p.add(tube([m2,m2*.5+f2*.5+[s*5,0,0],f2+[s*3,0,0]],4.2,10,fil=60),'lack2')
            for q in(f1,f2):p+=bolt(5,8,3.4).xf(aim((s,0,0)),q+[s*6,0,0])
    elif kind=='kurz':
        for g in fender(*FV,22,-62,51,38,n=28,d0=9,d1=9):p.add(g,'lack2')
        for s in(1,-1):p.add(ext(fillet([(-32,-9),(32,-9),(22,28),(4,54),(-8,54),(-24,28)],5,20,True),-1.2,1.2,.5,k=1).xf(V3([FR@V3([0,1,0]),FR@V3([0,0,1]),[1,0,0]]).T,fp(s*(HX-17),0,203)),'schwarz')
    return p
def fender_enduro():
    """hoher Endurokotfluegel (haengt an der unteren Gabelbruecke -> steer)"""
    c=fp(0,20,498);p=P();n=34;m=15;Q=np.empty((n,m,3));Q2=Q.copy()
    for i in range(n):
        s=(i/(n-1));s=1-(1-s)**1.25;y=-250+s*560;zz=c[2]-6+34*math.sin((s-.28)*1.9)-60*max(0,s-.45)**1.7-150*max(0,.30-s)**1.35;w=(46+22*sstep(.05,.45,s)-14*sstep(.62,.95,s))*math.sqrt(max(.05,1-(max(0,s-.80)/.2)**2.6*.92));w*=1-.4*(1-sstep(0,.08,s))
        for j in range(m):t=j/(m-1)*2-1;e=abs(t);Q[i,j]=(w*t,c[1]+y,zz-13*e**2.2-(8 if e>.86 else 0)*((e-.86)/.14)+(5*math.exp(-((e-.42)/.1)**2)));Q2[i,j]=Q[i,j]-[0,0,3.2]
    g=grid(Q);h=grid(Q2);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);up=f[:,2].sum()>0;g=g if up else g.flip();h=h.flip() if up else h;ed=np.concatenate([Q[:,0],Q[-1,1:-1],Q[::-1,-1],Q[0,::-1][1:-1]])-[0,0,1.6];p.add(g,'lack2');p.add(h,'lack2');p.add(tube(np.concatenate([ed,ed[:1]]),1.75,7,caps=None),'lack2')
    for sx in(1,-1):
        for sy in(-26,18):p+=bolt(6,14,3,typ='inbus').xf(t=(sx*20,c[1]+sy,np.interp(sy,[-250,310],[c[2],c[2]])+15))
    return p
def fender_rear(kind='stock'):
    p=P()
    if kind=='stock':
        for g in fender(*FH,86,-85,57,45,n=42):p.add(g,'lack2')
        p+=flap(*FH,-85,50,100,-1)
    elif kind=='kurz':
        for g in fender(*FH,80,-34,56,40,n=34,d1=9):p.add(g,'lack2')
    else:
        for g in fender(-627,322,330,80,-52,58,34,n=36,d1=8):p.add(g,'lack2')
    for s in(1,-1):q=fpt(*FH,-30,s*50,-19);p+=bolt(6,11,4).xf(aim((s,0,.4)),q+[s*2.6,0,0]) if kind=='stock' else P()
    return p

# ---------------------------------------------------------------- Rahmen
RX=68.0
@cached
def frame_tubes():
    p=P();m='schwarz';H0=fp(0,-OFF,540);H1=fp(0,-OFF,686);ax=unit(H1-H0);hm=(H0*.42+H1*.58)
    p.add(lathe([(27,0),(27,np.linalg.norm(H1-H0))],36,0).xf(aim(ax),H0),m)
    for q,s in((H0,1),(H1,-1)):p.add(lathe([(25,-3),(31,-3),(31,13),(27,16)],36,1).xf(aim(ax*s),q),m)
    # Zentralrohr mit Uebergangsguss
    main=[hm+V3([0,-6,0]),(0,170,742),(0,40,690),(0,-60,662),(0,-150,654)];p.add(tube(spline(main,30),22,26),m)
    g=sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,H0+ax*18,H1-ax*18,26.5),smin(s_cap(x,y,z,hm,(0,150,735),25,21.5),s_ext(s_poly(y,z,[(262,712),(150,712),(190,752),(262,772)]),x,-4,4,1.5),10),16),(-32,130,690),(32,330,880),2.6,tris=1800);p.add(g,m)
    for s in(1,-1):
        x=s*RX;p.add(tube([(0+s*10,-128,656),(s*46,-160,653),(x,-215,650),(x,-480,641),(x,-800,640),(x*.62,-836,640),(0,-838,640)],10.5,18,fil=55),m)
        p.add(tube([(x,-484,634),(x,-216,292)],12.5,20),m)                           # Diagonalrohr zum Schwingenlager
        p.add(tube([(x*.45,-60,652),(x*.75,-90,610),(x*.75,-104,420),(x*.8,-150,372)],9,14,fil=40),m)
        p.add(tube([(x,-318,412),(s*96,-392,366),(s*112,-428,336),(s*113,-436,262)],8.5,16,fil=26),m)             # Beifahrerrasten-Ausleger
        b=P();b.add(lathe([(12,-9),(12,9)],20,0).xf(AX,(0,0,0)),m) if 0 else None
        p.add(ext(fillet([(-22,14),(-14,-20),(14,-20),(24,16)],7,20,True),-3,3,1).xf(V3([[0,1,0],[0,0,1],[1,0,0]]).T.T if 0 else V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*78,-497,626)),m)
        p+=bolt(10,17,7).xf(aim((s,0,0)),(s*121,-497,612));p.add(rev([(6,70),(6,121)],14).xf(aim((s,0,0)),(0,-497,612)),'stahl')
        # Rastenhalter/Stoss: Blechplatten am Motorlager
        o=fillet([(-190,322),(-228,300),(-278,208),(-270,190),(-150,186),(-44,212),(-36,240),(-128,254)],[10,14,10,10,14,12,10,40],15,True);p.add(ext(o,-2.4,2.4,1.2,[circle(10,18,(-222,232)),circle(8,18,(-96,222))]).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*60,0,0)),m)
        o=fillet([(-150,372),(-84,398),(-48,404),(-44,376),(-84,360),(-168,300),(-206,310)],[14,16,9,9,20,30,12],15,True);p.add(ext(o,-2.2,2.2,1.1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*50,0,0)),m)
        for q in((-215,290),(-250,203),(-172,203),(-62,226)):p+=bolt(8 if q[0]!=-215 else 12,None,None).xf(aim((s,0,0)),(s*(62.4 if q[0]!=-215 else 70),*q))
        # Fussrastenrohr mit Gummi
        p.add(tube([(0,-123,216),(s*64,-123,216),(s*84,-123,238),(s*92,-123,240)],9,16,fil=14),m);p+=footpeg(100).xf(aim((s,0,.035)),(s*88,-123,240))
    p.add(rev([(15,-58),(15,58)],24).xf(AX,(0,-215,290)),m);p.add(rev([(10.5,-RX),(10.5,RX)],18).xf(AX,(0,-497,636)),m);p.add(rev([(8,-RX),(8,RX)],14).xf(AX,(0,-318,412)),m);p.add(rev([(14,-52),(14,52)],20).xf(AX,(0,-150,196)),m)
    p.add(ext(rrect(110,70,10),-1.2,1.2,.6).xf(t=(0,-760,633)),m);return p
def frame_bits():
    """Zuendspule, Hupe, Benzinhahn, Kabel, Gepaecktraeger, Ruecklicht, Kennzeichen, Blinker hinten"""
    p=P();e=EN
    # Zuendspule unter dem Tank
    c=V3([26,172,636]);d=unit((0,.87,.50));q=P((lathe([(0,-44),(19,-44),(20.5,-42),(20.5,-14),(24,-13),(24,-9),(21,-8),(21,10),(24,11),(24,15),(21,16),(21,42),(19,44),(0,44)],36,1),'alu',None));q.add(lathe([(12,-44),(12,-58),(8,-60),(7,-74),(4.6,-76)][::-1],20,1),'gummi');p+=q.xf(aim(d),c)
    p.add(ext(rrect(20,44,3),-1.5,1.5,.6).xf(aim((1,0,0),(0,.5,.87)),(1,168,650)),'schwarz')
    pe,pd=plug_end('stock');a=c-d*76;b=pe+e;p.add(tube(spline([a,a-d*26,(a*.45+b*.55)+[-26,-46,-30],b+pd*34,b],40),3.5,10,caps=None),'gummi')
    # Hupe
    q=P((lathe([(0,-26),(20,-26),(22,-24),(22,-10),(34,-7),(38,-4),(38.5,0),(38.5,4),(36,5.6),(30,4.2),(27,5.2),(23,4),(19,5),(15,3.8),(11,4.8),(6,3.6),(0,3.6)],44,1),'chrom',None));q.add(lathe([(36.4,3),(39.8,3),(39.8,-3),(36.4,-3)][::-1],44,.6),'chrom');q+=bolt(6,10,4).xf(t=(0,0,3.4));p+=q.xf(aim((.22,.97,-.05)),(34,62,548));p.add(tube([(28,38,556),(24,20,590),(12,16,640)],5,10,fil=16),'schwarz')
    # Benzinhahn + Schlauch
    t=V3([-34,26,604]);q=P((lathe([(11,2),(11,-6),(8,-7),(8,-16),(9.5,-17),(9.5,-30),(7,-34),(7,-40),(0,-40)][::-1],20,.8),'messing',None));q.add(tube([(0,0,-23),(-20,0,-23)],4,10),'stahl');q.add(sdf_geo(lambda x,y,z:smin(s_cap(x,y,z,(-22,0,-23),(-22,-2,-50),4.4,5.4),s_cyl(x,y,z,(-26,0,-23),(-16,0,-23),7,1.5),3),(-32,-10,-60),(-12,10,-12),1.6,tris=500),'plastik');p+=q.xf(t=t)
    ca=e+[0,-68,144];s2=carb_top()[2]+ca;p.add(tube(spline([t+[0,0,-38],t+[0,0,-62],(t+s2)/2+[-6,22,-14],s2+[4,-6,16],s2],36),4.2,12,caps=None),'schlauch')
    # Bowdenzuege Rahmen
    g0,ch,_=carb_top();hub_=lambda x:fp(x,-OFF-4,560);p.add(tube(spline([hub_(-14)+[0,8,-10],(-20,190,690),(-10,60,640),ca+g0+[0,10,60],ca+g0],25),2.7,6,caps=None),'gummi');p.add(tube(spline([hub_(-26)+[0,8,-12],(-32,180,672),(-22,40,628),ca+ch+[0,-4,54],ca+ch],25),2.4,6,caps=None),'gummi')
    kq=ph((52,369),60);p.add(tube(spline([fp(16,-OFF+22,525),(26,322,640),(60,262,480),(70,196,412),e+[56,kq[0]+36,kq[1]+22],e+[56,kq[0]+2,kq[1]+1]],30),2.9,6,caps=None),'gummi');w=V3([62,232,446]);p.add(tube([(63,238,452),(67,214,428)],4.2,10),'gummi')
    q=ph((-79,302),70);p.add(tube(spline([e+[62,q[0],q[1]+58],e+[58,q[0]-6,q[1]+130],(40,-34,560),(30,60,634),(26,190,692),fp(20,-OFF,560)],30),3.0,6,caps=None),'gummi')
    # Kabelbaum
    for i,(x,z0) in enumerate(((8,0),(-4,-6),(2,7))):p.add(tube(spline([fp(x*2,-OFF+6,600)+[0,-20,0],(x+10,205,716+z0),(x+16,40,668+z0),(x+18,-90,640+z0*.5),(x+14,-150,632)],40),2.4+i*.5,7,caps=None),'gummi')
    # Ansaugschlauch Vergaser -> Kasten
    a=ca+[0,-34,0];b=V3([0,-72,449.]);r=[(0,20),(.12,20),(.16,17.5)]
    for k in range(4):s=.2+k*.17;r+=[(s,17.5),(s+.03,22),(s+.09,22),(s+.12,17.5)]
    r+=[(.92,18),(1,20)];p.add(tube(spline([a+[0,6,0],(a+b)/2,b+[0,-8,0]],40),V3(r),24,caps=None),'gummi') if 0 else None
    return p
def intake_hose():
    ca=EN+[0,-68,144];a=ca+[0,-30,0];b=V3([0,-86,449.]);n=36;r=[(0,19.5),(.18,19.5),(.22,17)]
    for k in range(3):s=.26+k*.2;r+=[(s,17),(s+.05,21),(s+.10,21),(s+.15,17)]
    r+=[(.9,17.5),(1,21)];p=P((tube(spline([a,(a+b)/2,b],n),V3(r),24,caps=None),'gummi',None));p.add(rev([(20.2,-4),(20.2,4)],28).xf(AX@rotm((0,1,0),0) if 0 else aim((0,-1,0)),a+[0,-6,0]),'stahl');return p
def rack():
    p=P();c='chrom'
    p.add(tube([(-84,-862,646),(-86,-866,700),(-86,-846,812),(-80,-834,836),(80,-834,836),(86,-846,812),(86,-866,700),(84,-862,646)],8,18,fil=[0,60,20,20,20,20,60,0]),c)
    p.add(tube([(-80,-842,652),(-78,-930,660),(-72,-1002,668),(72,-1002,668),(78,-930,660),(80,-842,652)],7,16,fil=[0,40,30,30,40,0]),c);p.add(tube([(-70,-928,660),(70,-928,660)],5.5,12),c)
    for s in(1,-1):
        o=fillet([(-812,664),(-812,640),(-838,628),(-880,626),(-884,640),(-858,664)],[6,10,10,8,8,10],20,True);p.add(ext(o,-2,2,.9).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*76,0,0)),'stahl')
        for q in((-826,652),(-862,642)):p+=bolt(8,13,5.5).xf(aim((s,0,0)),(s*(78 if q[0]>-850 else 90),*q))
        o=fillet([(-782,646),(-800,600),(-790,584),(-774,590),(-762,646)],[4,10,9,9,4],20,True);p.add(ext(o,-1.5,1.5,.7).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*62,0,0)),'schwarz')
    return p
TL=V3([0,-918,564.])
def tail():
    p=P();p+=taillight().xf(aim((0,-1,-.03)),TL);p.add(tube([(0,-860,628),(0,-884,606),(0,-918,592)],9,14,fil=16),'schwarz');p.add(ext(rrect(70,16,4),-1.5,1.5,.7).xf(aim((0,-1,0)),(0,-916,590)),'schwarz')
    for s in(1,-1):
        b=V3([s*142,-958,586]);p+=blinker().xf(aim((0,-1,0)),b);p+=stalk((s*40,-894,600),b+[-s*16,30,2]);p.add(tube(spline([(s*20,-840,632),(s*34,-868,612),(s*24,-892,592)],12),2.4,6,caps=None),'gummi')
    M=aim((0,-1,.16),(0,.16,1));p+=plate().xf(M,(0,-1013,716));p.add(ext(rrect(40,70,5),-1.2,1.2,.6).xf(M,(0,-1009.5,690)),'schwarz');return p

def extra_brk(k):
    """Halterung auf dem Gepaecktraeger"""
    p=P()
    if k==0:
        for s in(1,-1):
            p.add(ext(rrect(16,96,4),0,3,.8).xf(t=(s*62,-926,673)),'alu');p.add(ext(fillet([(-34,0),(34,0),(30,24),(18,10),(-18,10),(-30,24)],[2,2,2,10,10,2],20,True),-7,7,1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*62,-926,674)),'schwarz')
            for y in(-972,-880):p+=bolt(6,10,4).xf(t=(s*62,y,676))
    else:
        p.add(ext(rrect(168,18,4),0,4,1).xf(t=(0,-884,672)),'schwarz');p.add(ext(rrect(156,18,4),0,4,1).xf(t=(0,-974,674)),'schwarz');p.add(lathe([(28,0),(34,0),(36,3),(36,20),(32,22),(28,20)],40,.8,closed_prof=True).xf(aim((0,.2,.98)),(0,-931,674)),'alu')
        for x in(-68,68):
            for y in(-884,-974):p+=bolt(6,10,4).xf(t=(x,y,677))
    return p
# ---------------------------------------------------------------- Schwinge
def swingarm():
    p=P();m='schwarz';p.add(rev(fillet([(17,-57),(20,-57),(20,57),(17,57)],.8,40),26).xf(AX,PIV),m)
    for s in(1,-1):
        pts=[PIV+[s*50,-4,0],PIV+[s*70,-40,0],(s*82,-420,280),(s*82,-556,274)];p.add(sweep(fillet(pts,45),rrect(20,30,8,20),up=(0,0,1)),m)
        o=fillet([(-548,290),(-548,256),(-640,256),(-646,262),(-646,280),(-640,286)],[6,6,5,3,3,5],20,True);p.add(ext(o,-3.4,3.4,1.2).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(s*80,0,0)),m)
        p+=onx(bolt(12,19,9,typ='hex' if s>0 else 'mutter'),(s*84,-WB,ZA),s);sp=P((lathe([(6.6,0),(12,0),(12,2.4),(6.6,2.4)],20,.4),'stahl',None));p+=onx(sp,(s*83,-WB,ZA),s)
        # Kettenspanner
        p.add(tube([(s*88,-WB,ZA),(s*88,-652,ZA)],3,10),'stahl');p.add(ext(rrect(16,20,3),-2,2,.6).xf(aim((0,-1,0)),(s*84,-648,ZA)),'stahl');p+=bolt(6,10,5,washer=False).xf(aim((0,-1,0)),(s*88,-650,ZA))
        # Federbeinaufnahme
        p.add(lathe([(13,76),(13,90),(9,91)],20,1).xf(aim((s,0,0)),(0,SHU[1],SHU[2])),m)
    p.add(rev([(6,-84),(6,84)],14).xf(AX,AR),'stahl')
    for s in(1,-1):p.add(lathe([(9,33.5),(9,76)],20,0).xf(aim((s,0,0)),AR),'stahl')
    p+=chaincase().xf(t=AR);p+=chainhose((50,-WB+108,ZA+52),(46,-138,322),-4);p+=chainhose((50,-WB+108,ZA-55),(46,-150,262),2)
    # Bremsgestaenge links
    p.add(tube([(-74,-212,296),(-74,-226,292),(-80,-660,216),(-80,-692,212)],2.8,9,fil=14),'stahl');p.add(spring((-80,-690,212.5),(-80,-655,217),5,1.1,7,6,10),'stahl');p.add(lathe([(0,0),(6,0),(6,14),(0,14)],12,.6).xf(aim((0,-1,-.1)),(-80,-690,212)),'stahl');return p
SHO=V3([104,-497,612.]);SHU=V3([104,-524,286.])
SHR=aim(SHO-SHU,(0,1,0));SHL=float(np.linalg.norm(SHO-SHU))

# ---------------------------------------------------------------- Auspuff
PORT=EN+zp(0,64,93);PF=ZF[:,1]
def heat(p0,L=420.):
    return lambda V:np.clip(1-np.linalg.norm(V-np.asarray(p0),axis=1)/L,0,1)
HDR=[PORT-PF*6,PORT+PF*18,RP(178,322,4),RP(186,286,12),RP(181,247,30),RP(160,214,56),RP(126,192,88),RP(84,179,114),RP(40,171,130),RP(8,166,136)]
def bracket_r(z1=226,yb=-620):
    """Tragrohr vom oberen Federbeinpunkt zur Auspuffschelle"""
    p=P();p.add(tube([(108,-497,612),(134,-520,614),(134,-566,606),(134,-598,560),(134,yb,300),(134,yb,z1+22)],7,14,fil=[0,12,24,30,60,0]),'schwarz');p.add(ext(rrect(24,34,4),-1.8,1.8,.7).xf(aim((1,0,0)),(134,yb,z1+10)),'chrom');p+=bolt(8,13,5).xf(aim((1,0,0)),(136,yb,z1+12));return p
def exhaust(kind):
    p=P();S1=[RP(-110,173,136),RP(-330,177,136),RP(-620,190,136),RP(-900,203,136)]
    def header(pts,r=14,m='chrom',L=430.):
        g,c,l=xpipe(pts,[(0,r),(1e-3+pathlen(pts),r)],18,34);p.add(g,m,heat(PORT,L));return c,l
    if kind in('stock','doppel'):
        c,l=header(HDR,14)
        for s in((1,) if kind=='stock' else (1,-1)):
            pts=[HDR[-1]+(HDR[-1]-S1[0])*.02]+S1;pts=[q*[s,1,1] for q in pts];k=1 if kind=='stock' else .88;Lm=pathlen(pts)
            pr=[(0,15.5),(6,15.5),(9,18),(100,25*k),(200,30*k),(312,34*k),(318,34*k),(322,36.4*k),(328,36.4*k),(332,34.6*k),(420,36*k),(620,37*k),(Lm-26,36.5*k),(Lm-14,35*k),(Lm-5,31*k),(Lm,25*k),(Lm+.1,13)];pr=[(min(a,Lm),b) for a,b in pr]
            g,c2,l2=xpipe(pts,pr,30,40,caps=None);p.add(g,'chrom',0.0);e,d=along(c2,l2,Lm-2.5)
            if kind=='doppel':
                p.add(rev([(24.6,0),(14,-2),(14,8),(11.6,8),(11.6,-40),(0,-40)][::-1],28).flip().xf(aim(d),e),'chrom')
            else:p.add(rev([(24.8,1.5),(13,-1),(13,-30),(0,-30)][::-1],28).flip().xf(aim(d),e),'schwarz') if 0 else p.add(rev([(0,-30),(12.6,-30),(12.6,-.6),(25.4,1.6)],32).xf(aim(d),e),'chrom');p.add(lathe([(12.8,-.8),(14.6,.4),(14.6,-3)],24,0).xf(aim(d),e),'chrom') if 0 else None
            p.add(rev([(0,-14),(12.4,-14)],24).xf(aim(d),e),'schwarz')
            b,q,_=clampband(c2,l2,Lm-285,37.2*k,13);p+=b;br=bracket_r(q[2]+22,q[1]);p+=br if s>0 else br.mir()
            b,q,_=clampband(c2,l2,4,15.5,12);p+=b;p+=bolt(6,10,4).xf(aim((0,0,1)),q+[0,0,20]);p.add(ext(rrect(12,14,2),-5,5,.8).xf(aim((0,1,0)),q+[0,0,17]),'chrom')
        if kind=='doppel':
            Y=[HDR[5],RP(140,199,40)*[0,1,1],RP(126,192,88)*[-.45,1,1],RP(84,179,114)*[-1,1,1],RP(40,171,130)*[-1,1,1],RP(8,166,136)*[-1,1,1]];g,_,_=xpipe(Y,[(0,14),(pathlen(Y),14)],22,30);p.add(g,'chrom',heat(PORT))
    elif kind=='sport':
        c,l=header(HDR,15);pts=[HDR[-1]+[0,8,0],RP(-110,178,142),RP(-330,206,150),RP(-620,268,156),RP(-840,322,158)];Lm=pathlen(pts)
        g,c2,l2=xpipe(pts,[(0,16.5),(60,17),(150,27),(230,38),(236,40),(Lm-240,41.5),(Lm-234,40)],36,44);p.add(g,'schwarz',0.0)
        g2,_,_=xpipe([along(c2,l2,Lm-238)[0],along(c2,l2,Lm-120)[0],along(c2,l2,Lm)[0]],[(0,40.4),(3,42),(200,42),(222,40),(232,34),(236,24)],40,20,caps=None);p.add(g2,'alu',0.0);e,d=along(c2,l2,Lm-4)
        p.add(rev([(0,-60),(17,-60),(17,14),(20,14),(20,-1),(25,-1.5)],36).xf(aim(d),e),'chrom');p.add(rev([(0,-30),(16.8,-30)],24).xf(aim(d),e),'schwarz')
        for s,r in((232,40.6),(Lm-240,42.6),(Lm-22,40.8)):b,_,_=clampband(c2,l2,s,r-.4,7,'alu');p+=b
        b,q,_=clampband(c2,l2,Lm-330,42,14,'schwarz');p+=b;p.add(tube([(106,-497,612),(134,-524,606),(156,-548,540),(156,q[1],q[2]+42)],7,14,fil=30),'schwarz');b,q,_=clampband(c2,l2,5,16.5,12);p+=b
        a,d=along(c2,l2,Lm-150);n=text_geo('ZWEITAKT',FB,19,.6,1,.1).xf(aim((1,0,.05),(0,d[2],-d[1]) if d[1]<0 else (0,0,1)),a+[42,0,0]);p.add(n,'schwarz')
    else:   # Resonanz (Birne)
        c,l=header(HDR,15.5,'heiss',900.);pts=[HDR[-1]+[2,6,0],RP(-110,176,146),RP(-300,192,158),RP(-470,214,158),RP(-640,236,152),RP(-890,262,150)];Lm=pathlen(pts)
        pr=[(0,17),(20,17),(110,28),(200,41),(280,49),(360,49.5),(400,46),(470,28),(520,13),(526,12),(590,12)];g,c2,l2=xpipe(pts,pr,40,56,caps='flat');p.add(g,'heiss',heat(PORT,1500.))
        for s,r in((20,17),(110,28),(200,41),(280,49),(360,49.5),(400,46),(470,28),(522,12.8)):p.add(weld(c2,l2,s,r,.75),'heiss',.55)
        g2,_,_=xpipe([along(c2,l2,570)[0],along(c2,l2,720)[0],along(c2,l2,Lm)[0]],[(0,13),(8,24),(16,29.5),(Lm-600,29.5),(Lm-582,27),(Lm-574,20)],36,18,caps=None);p.add(g2,'alu',0.0);e,d=along(c2,l2,Lm-3)
        p.add(rev([(0,-50),(11,-50),(11,16),(13.5,16),(13.5,0),(20.5,-.5)],30).xf(aim(d),e),'heiss',.2);p.add(rev([(0,-20),(10.8,-20)],24).xf(aim(d),e),'schwarz');
        for s in(588,Lm-26):b,_,_=clampband(c2,l2,s,29.4,10,'alu');p+=b
        b,q,_=clampband(c2,l2,700,29.8,12,'schwarz');p+=b;p.add(tube([(106,-497,612),(132,-530,606),(150,-600,540),(150,q[1],q[2]+30)],6.5,14,fil=34),'schwarz')
        for k in range(3):   # Zugfedern am Kruemmer
            a=rad(90+k*120);p0,d=along(c2,l2,-2);r=V3([math.cos(a),0,math.sin(a)])*20;p.add(spring(p0+r-d*14,p0+r+d*22,3.2,.8,7,5,8),'stahl')
    # Krümmerflansch
    return p
def pathlen(p):p=spline(p,240);return float(np.linalg.norm(np.diff(p,axis=0),axis=1).sum())
EXT={'stock':RP(-900,203,136),'doppel':RP(-900,203,136),'sport':RP(-848,325,158),'resonanz':RP(-905,264,150)}

# ---------------------------------------------------------------- Lenker
BC=fp(0,-40,745)                                                                  # Klemmpunkt Lenkermitte
def bar(kind='stock'):
    """-> (P, Griffpunkte links {pos,out})"""
    p=P();C=BC
    if kind=='stock':half=[(0,0,0),(-52,0,0),(-100,6,20),(-146,8,52),(-196,-6,62),(-240,-28,62),(-352,-92,58)];fil=[0,40,55,50,60,60,0];r=11
    elif kind=='enduro':half=[(0,0,0),(-58,0,0),(-140,4,104),(-190,-4,118),(-246,-22,120),(-372,-66,116)];fil=[0,34,45,60,60,0];r=11
    else:half=None;r=11
    if half:
        h=V3(half);R=(h*[-1,1,1])[1:];pts=np.concatenate([h[::-1],R])+C;p.add(tube(pts,r,20,fil=fil[::-1]+fil[1:]),'chrom' if kind=='stock' else 'alu');e=pts[0];o=unit(pts[0]-pts[1]);gi=e-o*121
        for s in(1,-1):   # Lenkerboecke
            b=P();b.add(lathe([(14,0),(14,18),(12.5,30)],24,1.2),'alu') if 0 else None
            f=lambda x,y,z:smax(smin(s_cap(x,y,z,(0,0,-48),(0,0,-10),12.5,13.5),s_box(x,y,z,(0,0,2),(12,17,16),4),6),-(np.sqrt(y*y+z*z)-10.8),.6);g=sdf_geo(f,(-18,-20,-64),(18,20,22),1.8,tris=1000);p.add(g.xf(FR,C+[s*42,0,0]),'motor')
            for dy in(-1,1):p+=bolt(6,10,6,typ='inbus' if kind!='stock' else 'hex').xf(FR,C+[s*42,0,0]+FR@V3([0,dy*11.5,18]))
        if kind=='enduro':p.add(tube([C+[-118,3,76],C+[118,3,76]],7,14),'alu');p.add(tube([C+[-70,3,76],C+[70,3,76]],17,22,bev=5),'rot');p.add(text_geo('ZWEITAKT',FB,17,.5,1,0).xf(aim((0,1,.25),(0,0,1)),C+[0,20.6,80]),'dekorw')
    else:                    # Stummel an den Standrohren
        z0=676;q=fp(-HX,0,z0);o=unit((-1,-.36,-.16));e=q+o*205+[0,10,0];p.add(tube([q+[0,8,0],e],r,20),'rot');p.add(tube([q*[-1,1,1]+[0,8,0],e*[-1,1,1]],r,20),'rot')
        for s in(1,-1):
            f=lambda x,y,z:smax(smin(smax(np.sqrt(x*x+y*y)-23,np.abs(z)-15,3),s_cap(x,y,z,(0,8,0),(-30,-1,-4),14.5,13.5),6),-(np.sqrt(x*x+y*y)-16),.6);g=sdf_geo(f,(-50,-26,-20),(26,28,20),1.8,tris=1100).xf(FR,q);p.add(g if s<0 else g.mir(),'rot')
        gi=e-o*121
    return p,gi,o
def bar_controls(kind):
    p,gi,o=bar(kind);fw=unit((0,1,-.28 if kind!='stummel' else -.12));M,t=bar_frame(gi,o,fw);g='stock' if kind=='stock' else 'sport'
    L=grip(kind=g)+lever('schwarz' if kind=='stock' else 'rot',1.0 if kind!='stummel' else .82)+switch_left();R=grip(kind=g)+lever('schwarz' if kind=='stock' else 'rot',1.0 if kind!='stummel' else .82)+throttle_right();p+=L.xf(M,t)+R.xf(M,t).mir()
    if kind!='stock':p.add(lathe([(0,0),(17,0),(17,4),(12,7),(12,13),(0,14)][::1],24,1).xf(M,t+M@V3([0,0,121.])),'rot');p.add(lathe([(0,0),(17,0),(17,4),(12,7),(12,13),(0,14)],24,1).xf(M,t+M@V3([0,0,121.])).mir(),'rot')
    # Zuege
    a=t+M@LEVER_CABLE[0];d=M@LEVER_CABLE[1];mi=V3([-1,1,1.]);st=fp(16,-OFF+22,528)
    mid=[a+d*36+[0,12,6],V3([a[0]*.42,BC[1]+66,BC[2]-6]),fp(-18,-6,632)] if kind!='stummel' else [a+d*20+[0,8,-10],fp(-46,24,640)]
    p.add(tube(spline([a,a+d*12]+mid+[st],24),2.9,6,caps=None),'gummi')                                       # Kupplung
    b=a*mi;e=d*mi;T=t+M@THR_CABLE[0];T=T*mi;Td=(M@THR_CABLE[1])*mi;p.add(tube(spline([T,T+Td*14,V3([T[0]*.5,BC[1]+44,BC[2]-22 if kind!='stummel' else BC[2]-60]),fp(20,-16,640),fp(-14,-OFF+12,556)],24),2.7,6,caps=None),'gummi')
    lm=[b+e*36+[0,12,4],V3([b[0]*.5,BC[1]+72,BC[2]-20]),fp(66,30,640)] if kind!='stummel' else [b+e*20+[0,8,-10],fp(60,34,640)];p.add(tube(spline([b,b+e*12]+lm+[fp(62,34,560)],24),2.9,6,caps=None),'gummi')     # Bremse oben (bis untere Bruecke)
    p.add(tube(spline([gi+o*(-54)+[0,8,-20],V3([gi[0]*.6,BC[1]+34,BC[2]-24]),fp(-26,-4,650),fp(-22,-4,560)],16),3.2,6,caps=None),'gummi')
    return p,gi,o,M,t
def brake_cable():
    """Vorderbremszug untere Gabelbruecke -> Ankerplatte; Maske B = 1 unten (Shader schiebt mit der Einfederung)"""
    a=fp(62,34,560);b=fp(58,18,24);c=spline([a,fp(56,30,500),fp(66,-34,340),fp(72,-52,210),fp(64,-20,80),b],60);L=np.linspace(0,1,60);p=P();p.add(tube(c,2.9,8,caps=None),'gummi_flex',lambda V:sstep(0,.85,np.clip(((fp(0,0,560)-V)@FR[:,2])/536,0,1)));return p

# ================================================================ Zusammenbau
def build(only=None):
    N=[];t0=time.time()
    def node(name,parent=None,p=None,o=(0,0,0),R=None,ang=38):
        n=Node(name,parent,o,R,ang);N.append(n)
        if p is not None and (only is None or any(name.startswith(k) for k in only)):
            n.add(p() if callable(p) else p)
        return n
    def mk(name,parent,pos,d=(0,1,0),u=(0,0,1)):n=Node(name,parent,pos,dirR(d,u));N.append(n);return n
    en=lambda p:p.xf(t=EN)
    # ---- Rahmen
    node('frame',None,lambda:frame_tubes()+tank()+side_cover().both()+airbox()+en(engine_case())+frame_bits()+rack()+tail())
    for v in('stock','60','70','90','125'):node('zylinder__'+v,'frame',lambda v=v:en(cylinder(v)))
    ca=(0,-68,144)
    for v in('stock','19','21','28'):node('vergaser__'+v,'frame',lambda v=v:en(manifold()+carb(v).xf(t=ca)))
    node('luftfilter__stock','frame',intake_hose);node('luftfilter__sport','frame',lambda:en(cone_filter().xf(rotm((1,0,0),4)@rotm((0,0,1),-18),(0,-68-34,144))).re())
    for v in('stock','sport','resonanz','doppel'):node('auspuff__'+v,'frame',lambda v=v:exhaust(v))
    for v in('stock','hoecker','lang'):node('sitzbank__'+v,'frame',lambda v=v:seat(v))
    for v in('stock','kurz','enduro'):node(f'kotfluegel__{v}__h','frame',lambda v=v:fender_rear(v))
    node('extra__nitro','frame',lambda:nitro().xf(aim((-1,0,0),(0,-.5,1)),(150,-926,721))+extra_brk(0))
    node('extra__rakete','frame',lambda:rocket().xf(aim((0,.2,.98),(0,1,0)),(0,-929,694),.9)+extra_brk(1))
    node('unterlicht__led','frame',lambda:ledstrip([(-52,120,214),(-52,-60,196),(-52,-190,182)]).both()) 
    # ---- Daempfer
    for v in('stock','sport','offroad'):
        s=shock(v,SHL,104) if (only is None or 'daempfer' in only) else dict(o=None,u=None,f=None,zf=(-22,-SHL*.6));A=SHO*[0,1,1];M=SHR
        up=lambda p:(lambda:p.xf(np.stack([[1,0,0],M[:,1] if 0 else np.cross(M[:,2],[1,0,0]),M[:,2]],1),A)) if p is not None else None
        RM=np.stack([V3([1,0,0]),np.cross(M[:,2],[1,0,0]),M[:,2]],1);pl=lambda p:(lambda:p.xf(RM,A)) if p is not None else None
        node('daempfer__'+v,'frame',pl(s['o']),A,RM);node(f'daempfer__{v}__u','daempfer__'+v,pl(s['u']),A+RM@V3([0,0,-SHL]),RM);node(f'daempfer__{v}__f','daempfer__'+v,pl(s['f']),A+RM@V3([0,0,s['zf'][0]]),RM)
    # ---- Lenkung
    node('steer',None,lambda:fk(fork_bridges())+headlight_brk()+speedo_pod().xf(aim(SPN,SPU),SPC)+speedo_brk()+brake_cable()+front_blinkers(),ST,FR)
    node('gabel__stock__o','steer',lambda:fk(fork_uppers('stock')),ST,FR);node('gabel__sport__o','steer',lambda:fk(fork_uppers('sport')),ST,FR)
    for v in('stock','enduro','stummel'):node('lenker__'+v,'steer',lambda v=v:bar_controls(v)[0],ST,FR)
    node('scheinwerfer__stock','steer',lambda:headlight().xf(aim(HLN),HLC),ST,FR);node('scheinwerfer__led','steer',lambda:headlight('led').xf(aim(HLN),HLC),ST,FR);node('scheinwerfer__maske','steer',lambda:headlight_mask().xf(aim((0,1,.02)),HLC+[0,22,0]),ST,FR)
    node('kotfluegel__enduro__v','steer',fender_enduro,ST,FR)
    bars={v:bar_controls(v) if (only is None or 'lenker' in only or 'spiegel' in only) else bar_controls('stock') for v in('stock','enduro','stummel')};sp={}
    for v,(_,gi,o,M,t) in bars.items():sp[v]=gi+M@V3([14,20,-30.])
    node('spiegel__stock','steer',lambda:mirror_round().xf(t=sp['stock']),sp['stock'],FR);node('spiegel__sport','steer',lambda:(mirror_sport().xf(t=sp['stock'])),sp['stock'],FR);node('spiegel__sport__r','steer',lambda:mirror_sport().mir().xf(t=sp['stock']*[-1,1,1]),sp['stock']*[-1,1,1],FR)
    # ---- Gabel unten / Vorderrad
    node('fork_lower','steer',None,AF,FR)
    for v in('stock','sport'):node(f'gabel__{v}__u','fork_lower',lambda v=v:fk(fork_lowers(v)),AF,FR)
    for v in('stock','kurz'):node(f'kotfluegel__{v}__v','fork_lower',lambda v=v:fender_front(v),AF,FR)
    bv=lambda p:p.xf(V3([[0,0,1.],[1,0,0],[0,1,0]])@rotm((0,0,1),30),AF+[33,0,0])
    node('bremsen__stock__v','fork_lower',lambda:bv(brake_plate('stock')),AF,FR);node('bremsen__renn__v','fork_lower',lambda:bv(brake_plate('renn')),AF,FR);node('bremsen__scheibe__v','fork_lower',lambda:fk(onx(caliper(),(36,0,0)))+caliper_brk(),AF,FR)
    node('wheel_f','fork_lower',lambda:onx(hub(),AF),AF)
    def wheel(sfx,par,A):
        node(f'felgen__stock__{sfx}',par,lambda:onx(wheel_spoke(),A),A);node(f'felgen__alu__{sfx}',par,lambda:onx(wheel_alu(),A),A)
        for v in('strasse','gelaende','slick'):node(f'reifen__{v}__{sfx}',par,lambda v=v:onx(tyre(v),A),A)
    wheel('v','wheel_f',AF);node('bremsen__scheibe__rv','wheel_f',lambda:onx(disc(),AF+[36,0,0]),AF)
    # ---- Schwinge / Hinterrad
    node('swingarm',None,swingarm,PIV);node('wheel_r','swingarm',lambda:onx(hub(),AR),AR);wheel('h','wheel_r',AR)
    bh=lambda p:p.xf(aim((-1,0,0),(0,0,1))@rotm((0,0,1),-40),AR+[-33,0,0]);node('bremsen__stock__h','swingarm',lambda:bh(brake_plate('stock')),AR);node('bremsen__renn__h','swingarm',lambda:bh(brake_plate('renn')),AR)
    # ---- Bedienteile
    SWB=V3([0,*(SW+EN[1:])]);node('kickstarter','frame',lambda:kickstarter(SWB),SWB);node('gear_lever','frame',lambda:gearlever(SWB),SWB)
    node('brake_pedal','frame',brakepedal,V3([0,-168,204]));node('kickstand','frame',mainstand,V3([0,-150,196]))
    for s,x in(('l',-1),('r',1)):node('fussraster_'+s,'frame',lambda x=x:passpeg(x),V3([x*113,-437,250]))
    # ---- Marker
    mk('ik_seat','frame',(0,-345,764));mk('ik_pass_seat','frame',(0,-640,767));mk('ik_foot_l','frame',(-138,-123,259));mk('ik_foot_r','frame',(138,-123,259));mk('ik_pass_foot_l','frame',(-168,-437,268));mk('ik_pass_foot_r','frame',(168,-437,268));mk('ik_pass_hand_l','frame',(-84,-846,812),(0,1,0));mk('ik_pass_hand_r','frame',(84,-846,812),(0,1,0))
    for v,(_,gi,o,M,t) in bars.items():
        g=gi+o*62;sf='' if v=='stock' else '__'+v
        for s,k in(('l',-1),('r',1)):   # lokale X-Achse = Griffachse nach rechts, -Z = vorwaerts
            q=g if k<0 else g*[-1,1,1];ax=-o if k<0 else o*[-1,1,1];d=unit(np.cross([0,0,1],ax));n=Node(f'ik_hand_{s}{sf}','steer',q,np.stack([ax,d,np.cross(ax,d)],1));N.append(n)
        n=Node('anb_spiegel_l'+sf,'steer',sp[v],FR);N.append(n);n=Node('anb_spiegel_r'+sf,'steer',sp[v]*[-1,1,1],FR);N.append(n)
    for v,q in EXT.items():mk('fx_exhaust'+('' if v=='stock' else '__'+v),'frame',q,(0,-1,.05))
    mk('fx_exhaust_l','frame',EXT['doppel']*[-1,1,1],(0,-1,.05));mk('fx_rakete','frame',(0,-936,664),(0,-.2,-.98),(0,1,0));mk('light_head','steer',HLC+[0,14,0],(0,1,-.055));mk('light_tail','frame',TL+[0,-96,0],(0,-1,0));mk('cam_fp','frame',(0,-205,1405),(0,1,-.10))
    n=Node('speedo','steer',SPC,dirR(SPU,SPN));N.append(n);n=Node('speedo_nadel','speedo',SPC,dirR(SPU,SPN));n.add(needle().xf(np.stack([np.cross(SPU,SPN),SPU,SPN],1),SPC)) if (only is None or 'steer' in only) else None;N.append(n)
    for n in N:n.build()
    print('Bau %.1fs  Dreiecke gesamt %d'%(time.time()-t0,sum(n.tris for n in N)));return N
SPC=V3([74,331,978.]);SPN=unit((0,-.40,.917));SPU=unit(np.cross(SPN,[1,0,0]) if np.cross(SPN,[1,0,0])[1]>0 else -np.cross(SPN,[1,0,0]))
HLC=V3([0,446,842.]);HLN=unit((0,1,-.035))
def speedo_brk():
    p=P();a=SPC-SPN*64;p.add(tube([a+SPN*4,a-SPN*12+[-6,-8,0],fp(48,-34,712)],6,12,fil=8),'schwarz');p.add(tube(spline([SPC-SPN*86,SPC-SPN*120+[0,6,0],fp(46,30,620),fp(26,6,560)],30),3,8,caps=None),'gummi')
    for i in(-1,0,1):p.add(tube(spline([SPC-SPN*60+[i*9,14,0],SPC-SPN*92+[i*7-10,18,0],HLC+[20+i*6,-88,24]],12),1.7,6,caps=None),'gummi')
    return p
def headlight_brk():
    p=P()
    for s in(1,-1):
        a=fp(s*(HX-10),24,566);p.add(tube([fp(s*66,14,524),fp(s*66,42,540),HLC+[s*70,-34,-26],HLC+[s*72,-26,0]],6,12,fil=20),'schwarz');p.add(lathe([(0,0),(9,0),(9,4),(6,6),(0,6)],18,.8).xf(aim((s,0,0)),HLC+[s*71,-26,0]),'schwarz');p+=bolt(8,13,5).xf(aim((s,0,0)),HLC+[s*77,-26,0])
    for i in range(4):p.add(tube(spline([HLC+[-14+i*9,-90,-4],HLC+[-12+i*8,-116,-20-i*8],fp(-12+i*7,-14,560)],14),1.8+.3*(i%2),6,caps=None),'gummi')
    return p
def front_blinkers():
    p=P()
    for s in(1,-1):b=V3([s*180,401,733]);p+=blinker().xf(aim((0,1,0)),b);p+=stalk(fp(s*(HX+18),10,528),b+[-s*17,-34,0])
    return p
def caliper_brk():
    p=P();q=fp(0,0,0);p.add(ext(fillet([(-16,20),(16,20),(-22,96),(-52,86)],[8,8,8,8],20,True),-3,3,1.2).xf(V3([FR@V3([0,1,0]),FR@V3([0,0,1]),[1,0,0]]).T,fp(66,-14,0)),'schwarz');b=fp(62,34,560);c=spline([b,fp(60,36,480),fp(70,-40,330),fp(66,-60,180),fp(58,-58,112)],50);p.add(tube(c,3.6,9,caps=None),'gummi_flex',lambda V:sstep(0,.85,np.clip(((fp(0,0,560)-V)@FR[:,2])/450,0,1)));return p
def kickstarter(o):
    p=P();Q=lambda y,z,x:V3([-abs(x),*RP(y,z,x)[1:]]);p.add(sdf_geo(lambda x,y,z:smin(smax(np.sqrt((y-o[1])**2+(z-o[2])**2)-14.5,np.abs(x+111)-9,2.5),s_cap(x,y,z,(-112,o[1],o[2]),(-113,o[1]+9,o[2]+32),9,8),5),(-124,o[1]-18,o[2]-18),(-98,o[1]+22,o[2]+46),1.9,tris=900),'alu')
    p.add(tube([Q(-106,300,113),Q(-97,352,117),Q(-112,389,124),Q(-160,393,128),Q(-262,397,130)],[(0,7.5),(.6,7.2),(1,6.4)],16,fil=[0,60,30,60,0]),'chrom');p.add(lathe([(0,0),(9,0),(9,3),(11.5,4),(11.5,46),(8,49),(0,49)],20,1.5).xf(aim((-1,0,0)),Q(-272,396,122)),'gummi');p.add(lathe([(7,-8),(9,-8),(9,0)],18,.5).xf(aim((-1,0,0)),Q(-272,396,122)),'stahl');p+=bolt(6,10,5).xf(aim((0,.3,1)),(-111,o[1]-2,o[2]+14));p+=bolt(8,13,4).xf(aim((-1,0,0)),(-120,o[1],o[2]));return p
def gearlever(o):
    p=P();Q=lambda y,z,x:V3([-abs(x),*RP(y,z,x)[1:]]);a=V3([-104,o[1]+4,o[2]-4]);b=Q(-66,263,112);c=Q(-10,247,116);e=Q(26,239,118)
    def f(x,y,z):
        d=s_cap(x*1.5-a[0]*.5,y,z,a,b,10,8.5);d=np.minimum(d,s_cap(x*1.5-b[0]*.5,y,z,b,c,8.5,7));d=np.minimum(d,s_cap(x*1.5-c[0]*.5,y,z,c,e,7,7.5));d=smin(d*.7,smax(np.sqrt((y-o[1])**2+(z-o[2])**2)-16,np.abs(x+103)-7,2),5);return d
    p.add(sdf_geo(f,(-128,o[1]-20,o[2]-60),(-94,e[1]+12,o[2]+20),2.0,tris=1500),'alu');p.add(lathe([(0,0),(9,0),(9,2),(11.5,3),(11.5,16),(10.4,17),(10.4,19),(11.5,20),(11.5,34),(9,37),(0,37)],20,.8).xf(aim((-1,0,0)),e+[-5,0,0]),'gummi');return p
def brakepedal():
    p=P();q=[(84,-168,204),(100,-150,204),(118,-110,206),(142,-46,210),(146,-10,222),(146,14,232)];p.add(tube(q,[(0,7.5),(1,6.2)],14,fil=[0,12,30,20,14,0]),'schwarz');p.add(sdf_geo(lambda x,y,z:s_box(x,y,z,(146,8,235),(17,13,4),2.5),(126,-8,228),(166,24,242),1.8,tris=300),'stahl')
    for i in range(4):p.add(ext(rrect(30,2.4,.8),0,1.8,.4,k=1).xf(t=(146,-1+i*6,238.6)),'gummi')
    p.add(rev([(9,-70),(9,96)],18).xf(AX,(0,-168,204)),'schwarz');p.add(sdf_geo(lambda x,y,z:s_cap(x,y,z,(-72,-168,204),(-74,-206,292),8,6.5),(-84,-216,192),(-60,-156,302),2.2,tris=300),'schwarz');p.add(spring((-66,-196,206),(-66,-216,262),6,1.3,9,6,10),'stahl');return p
@cached
def mainstand():
    p=P();O=V3([0,-150,196.])
    def f(x,y,z):
        X=np.abs(x);d=s_cyl(x,y,z,O+[-50,0,0],O+[50,0,0],15,3);k=V3([40,-140,150.]);e=V3([98,-92,8.]);l=s_cap(X,y*1.0,z,O+[34,2,-8],e,15,10.5);l=smax(l,np.abs((y-O[1])*.955+(z-O[2])*.30)*1-9,4);d=smin(d,l,10);d=smin(d,s_box(X,y,z,(101,-84,6),(10,17,6),3),6);rec=s_cap(X,y,z,O+[42,16,-40],e+[-4,14,26],6,4.5);d=smax(d,-rec,2);d=smin(d,s_cap(x,y,z,(-46,-140,128),(46,-140,128),7.5),8);return d
    p.add(sdf_geo(f,(-118,-172,-3),(118,-60,216),2.6,tris=2800),'motor');p.add(tube([(-62,-150,196),(-96,-160,196),(-128,-214,196)],6.5,12,fil=16),'schwarz');p.add(tube([(-124,-206,196),(-134,-224,196)],9.5,14,bev=2),'gummi');return p
def passpeg(s):
    """Beifahrerraste, hochgeklappt; Ursprung = Gelenk"""
    p=P();h=V3([s*113,-437,250]);d=unit((s*.10,.30,.95));p.add(sdf_geo(lambda x,y,z:smax(smin(s_box(x,y,z,(h[0],h[1],h[2]-4),(12,11,16),3),s_cap(x,y,z,h,h+d*22,11,10),5),-s_box(x,y,z,(h[0],h[1],h[2]-14),(6,20,10),1),1),(h[0]-18,h[1]-18,h[2]-26),(h[0]+20,h[1]+26,h[2]+34),1.9,tris=800),'alu');p+=footpeg(100).xf(aim(d),h+d*20);p+=bolt(8,13,5).xf(aim((0,-1,0)),h+[0,-11,-2]);return p

# ================================================================ Materialgrundwerte (Godot ersetzt sie durch Shader)
MATS={'lack':((.32,.022,.014,1),.0,.35),'lack2':((.62,.63,.64,1),.75,.32),'chrom':((.80,.80,.82,1),1,.06),'motor':((.52,.52,.51,1),1,.45),'alu':((.74,.74,.75,1),1,.24),'stahl':((.62,.61,.58,1),1,.3),'schwarz':((.014,.014,.015,1),0,.25),'plastik':((.02,.02,.021,1),0,.55),'gummi':((.018,.018,.018,1),0,.75),'gummi_flex':((.018,.018,.018,1),0,.75),'reifen':((.022,.022,.022,1),0,.85),'sitz':((.02,.02,.021,1),0,.5),'felge':((.75,.75,.76,1),1,.2),'feder':((.015,.015,.016,1),0,.3),
'glas':((1,1,1,.12),0,.03),'glas2':((.2,.5,.7,.6),0,.05),'licht_vorn':((.8,.82,.83,1),1,.1),'licht_hinten':((.45,.01,.008,1),0,.12),'blinker':((.8,.2,.01,1),0,.12),'tacho':((.02,.02,.02,1),0,.4),'zeiger':((.9,.1,.02,1),0,.4),'schild':((.8,.8,.78,1),0,.35),'heiss':((.52,.48,.44,1),1,.32),'rot':((.5,.012,.01,1),.7,.28),'keramik':((.8,.8,.76,1),0,.25),'messing':((.78,.56,.24,1),1,.28),'schlauch':((.35,.16,.03,.75),0,.2),'spiegel':((.9,.9,.92,1),1,.02),'teil':((.5,.5,.5,1),.5,.4),'nitro':((.02,.10,.45,1),.6,.25),'dekor':((.9,.9,.9,1),0,.35),'dekorw':((.85,.85,.85,1),0,.45),'dekor2':((.85,.85,.85,1),0,.3),'unterlicht':((.2,.4,1,1),0,.3)}
def stockset(N,v={}):
    """sichtbare Knoten fuer Variantensatz v={slot:variante}"""
    D=dict(zylinder='stock',vergaser='stock',luftfilter='stock',auspuff='stock',sitzbank='stock',kotfluegel='stock',extra='ohne',unterlicht='ohne',daempfer='stock',gabel='stock',lenker='stock',scheinwerfer='stock',spiegel='stock',bremsen='stock',felgen='stock',reifen='strasse');D.update(v);r=[]
    for n in N:
        q=n.name.split('__')
        if len(q)>1 and q[0] in D and q[1]!=D[q[0]]:continue
        if n.surf:r.append(n)
    return r
VIEWS={'r':dict(ref=(1,.65,-1000,1150),w=1268,h=760),'l':dict(ref=(-1,.65,-1000,1150),w=1268,h=760),'v34':dict(cam=(2.0,2.55,1.25),look=(0,.02,.52),lens=52),'h34':dict(cam=(1.9,-2.7,1.35),look=(0,-.05,.52),lens=52),'v34l':dict(cam=(-2.0,2.4,1.1),look=(0,.02,.52),lens=52),'motor':dict(cam=(1.15,.55,.62),look=(0.03,-.02,.36),lens=52),'motorl':dict(cam=(-1.15,.6,.62),look=(-.03,-.05,.34),lens=52),'cockpit':dict(cam=(-.05,-.62,1.42),look=(0,.30,.92),lens=38),'tank':dict(cam=(.95,.75,1.25),look=(0,.02,.74),lens=50),'heck':dict(cam=(.7,-1.75,.95),look=(0,-.75,.55),lens=52),'vorn':dict(cam=(.25,2.6,.85),look=(0,.3,.55),lens=60)}
def main():
    a=[x for x in sys.argv[1:]];opt={x.split('=')[0].lstrip('-'):x.split('=',1)[1] if '=' in x else '1' for x in a};only=opt.get('teile');only=only.split(',') if only else None
    N=build(only)
    if 'bild' in opt:
        import moped_preview as pv
        pv.farben_aus(MATS)
        v=dict(kv.split(':') for kv in opt.get('v','').split(',') if ':' in kv);S=stockset(N,v);bake_ao(S,S,rays=int(opt.get('rays',28)),ground=0);out=opt.get('out','/tmp/claude-0/s/774785565310/scratchpad/shots/mopeds/s51_');print('sichtbar',sum(n.tris for n in S))
        for k in opt['bild'].split(','):
            q=dict(VIEWS[k]);ref=q.pop('ref',None);pv.quick(S,f'{out}{k}.png',q.get('cam'),q.get('look'),q.get('lens',50),q.get('w',1280),q.get('h',860),int(opt.get('ss',2)),ref)
        return
    # AO: Grundteile mit Serienausstattung, Varianten je fuer sich; Raeder isoliert
    t=time.time();base=stockset(N);wheels=[n for n in N if n.surf and any(k in n.name for k in('wheel_','felgen','reifen','__rv'))];B=[n for n in base if n not in wheels];rays=int(opt.get('rays',72))
    bake_ao(B,B,rays=rays)
    for sl in sorted({n.name.split('__')[0] for n in N if '__' in n.name}):
        for va in sorted({n.name.split('__')[1] for n in N if n.name.startswith(sl+'__') and len(n.name.split('__'))>1}):
            T=[n for n in N if n.surf and n.name.split('__')[:2]==[sl,va] and n not in wheels and 'AO' not in n.surf[0]]
            if T:bake_ao(T,[n for n in stockset(N,{sl:va}) if n not in wheels],rays=rays)
    for f in('strasse','gelaende','slick'):
        for ri in('stock','alu'):
            S=[n for n in stockset(N,dict(reifen=f,felgen=ri)) if n in wheels];T=[n for n in S if 'AO' not in n.surf[0]];bake_ao(T,S,rays=rays) if T else None
    T=[n for n in wheels if 'AO' not in n.surf[0]];bake_ao(T,T+[n for n in wheels if n.name in('wheel_f','felgen__stock__v')],rays=rays) if T else None
    out=opt.get('aus',ROOT+'/game/assets/models/mopeds/s51.glb');os.makedirs(os.path.dirname(out),exist_ok=True);b=write_glb(out,N,{k:v+(None,) for k,v in MATS.items()});print('AO %.1fs'%(time.time()-t),out,b//1024,'KB','Serie sichtbar',sum(n.tris for n in base),'Dreiecke')
if __name__=='__main__':main()
