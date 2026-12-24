#!/usr/bin/env python3
"""S51: Grundmasse, Messhilfen und alle Blechteile (Tank, Seitendeckel, Kotfluegel, Spritzlappen), dazu die Sitzbank.
Alle Umrisse sind gegen drei zurueckgerechnete Fotos (rechts, links, schraeg vorn) angepasst; Abweichung der Umrisse 1,5 bis 3 mm."""
from moped_bau import *
import moped_schrift as SCHRIFT
import hashlib,inspect,pickle,types
def quelltext(f,da=None):
    """Quelltext von f samt aller Funktionen und Zahlen, die f benutzt (nur moped_*-Module): so veraltet der Zwischenspeicher nie"""
    da={} if da is None else da;f=getattr(f,'__wrapped__',f);k=f.__module__+'.'+f.__qualname__
    if k in da:return da
    try:da[k]=inspect.getsource(f)
    except (OSError,TypeError):da[k]=''
    namen=set();st=[f.__code__]
    while st:c=st.pop();namen|=set(c.co_names);st+=[x for x in c.co_consts if isinstance(x,types.CodeType)]
    for n in sorted(namen):
        o=f.__globals__.get(n);o=getattr(o,'__wrapped__',o)
        if isinstance(o,types.FunctionType):
            if o.__module__.startswith(('moped_','__main__')) and o.__module__!='moped_kit':quelltext(o,da)
        elif isinstance(o,(int,float,str,tuple,list,dict,np.ndarray)):da['='+n]=repr(o) if not isinstance(o,np.ndarray) else o.tobytes().hex()
        elif isinstance(o,types.ModuleType) and o.__name__=='moped_schrift':da['='+n]=open(o.__file__).read()
        elif isinstance(o,type) and o.__module__.startswith('moped_s'):da['='+n]=inspect.getsource(o)
        elif isinstance(o,types.ModuleType) and o.__name__.startswith('moped_s5'):                # S.tank_naht usw.: ueber den Modulnamen gerufen
            for m in sorted(namen):
                q=getattr(o,m,None);q=getattr(q,'__wrapped__',q)
                if isinstance(q,types.FunctionType) and q.__module__.startswith('moped_s'):quelltext(q,da)
    return da
def cached(f):
    """wie moped_lib.cached, der Schluessel umfasst aber auch alles, was f aufruft"""
    kit=hashlib.md5(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'moped_kit.py'),'rb').read()).hexdigest()
    def w(*a,**k):
        h=hashlib.md5((kit+repr(sorted(quelltext(f).items()))+repr(a)+repr(sorted(k.items()))).encode()).hexdigest();p=f'{CACHE}/{f.__name__}_{h[:16]}.pkl'
        if os.path.exists(p):
            try:return pickle.load(open(p,'rb'))
            except Exception:pass
        r=f(*a,**k);os.makedirs(CACHE,exist_ok=True);t=p+f'.{os.getpid()}';pickle.dump(r,open(t,'wb'));os.replace(t,p);return r
    w.__name__=f.__name__;w.__wrapped__=f;return w
WB=605.0;ZA=270.0;RAKE=27.0
AF=V3([0,WB,ZA]);AR=V3([0,-WB,ZA]);PIV=V3([0,-215,290.])                         # Vorder-/Hinterachse, Schwingenlager
FR=V3([[1,0,0],[0,math.cos(rad(RAKE)),-math.sin(rad(RAKE))],[0,math.sin(rad(RAKE)),math.cos(rad(RAKE))]])      # Gabelbezug: Spalten x, y', z'
def fk(p):return p.xf(FR,AF)
def fp(x,y,z):return AF+FR@V3([x,y,z],float)
ST=fp(0,-OFF,595)                                                                # Ursprung "steer" auf der Lenkachse
EN=V3([0,48,293.])                                                               # Kurbelwelle
def RP(y,z,x=0):
    """Punkt aus dem Foto der rechten Seite (auf die Mittelebene bezogen) -> Ort auf der Ebene x. Kamera (3481, 6, 1188)"""
    C=V3([6.,1188.]);k=1-abs(x)/3481.;q=(V3([y,z],float)-C)*k+C;return V3([x,q[0],q[1]])
def RPL(y,z,x=0):
    """dasselbe fuer das Foto der linken Seite. Kamera (-3441, 38, 748)"""
    C=V3([38.,748.]);k=1-abs(x)/3441.;q=(V3([y,z],float)-C)*k+C;return V3([-abs(x),q[0],q[1]])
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
def flaeche(fn,y,z,lo=20,hi=140):
    """-> (Punkte, Normalen) der rechten Aussenflaeche an (y,z)"""
    x=surf_x(fn,y,z,lo,hi);e=.4;V=np.stack([x,y,z],1);n=np.stack([fn(x+e*(i==0),y+e*(i==1),z+e*(i==2))-fn(x-e*(i==0),y-e*(i==1),z-e*(i==2)) for i in range(3)],1);return V,n/np.linalg.norm(n,axis=1,keepdims=True)
class Umriss:
    """2D-Abstand zu einem Umriss: grob fuer das Raster, fein (4 Grad) fuer Normalen, damit Spiegelungen nicht in Streifen zerfallen"""
    def __init__(s,pts,r):s.g=fillet(pts,r,16,True);s.f=fillet(pts,r,4,True)
    def __call__(s,u,v):u,v=np.broadcast_arrays(u,v);return s_poly(u,v,s.g if u.size>60000 else s.f)

# ================================================================ Tank: Flanke, untere Schraege bis zur Falznaht, vordere Schraege, hinten rund
TS=[(-174,762),(-171,786),(-156,801),(-130,808),(-60,819),(50,834),(150,841.5),(206,842),(232,840),(246,814),(261,781),(274,749),(280,729),
    (271,719),(222,692),(160,660),(90,629),(20,609),(-40,619),(-90,643),(-140,663),(-172,681)]
TR=[24,24,30,60,0,0,60,10,14,30,60,30,14,10,50,50,50,50,50,50,50,10]
UY=[-182,-172,-140,-90,-40,20,90,160,222,271,280];UZ=[690,681,663,643,619,609,629,660,692,719,729]                       # Unterkante
KY=[-186,-160,-119,-82,-23,20,58,122,176,215,270];KZ=[696,692,686,674,662,663,675,706,729,747,752]                       # Knick Flanke/untere Schraege
_TU=Umriss(TS,TR)
tank_w=lambda y:ytab(y,[-185,-110,0,120,270],[97,101,107,107.5,104])            # halbe Breite
tank_xf=lambda y:ytab(y,[-182,-60,60,265],[50,52,24,26])                          # halbe Breite an der Naht
def hautuv(g,W,zo,y0,y1,rampe=170.):
    """Nahtlose Abwicklung fuer Tank und Bank (1 UV = 100 mm): laeuft von der rechten Flanke ueber die Oberseite nach links und an beiden Enden um die Ecke.
    Ohne sie springt die Koernung an der Schulter (boxuv) und duenne Dreiecke werden als helle Striche sichtbar."""
    x,y,z=g.V.T;X=np.abs(x);w=W(y) if callable(W) else W;h=zo(y) if callable(zo) else zo;k=(sstep(y1-rampe,y1,y)-(1-sstep(y0,y0+rampe,y)));t=z+w-X;v=np.where(x>=0,t,2*(h+w)-t);g.UV=np.stack([(y-k*(X-w))/100.,v/100.],1)[g.T];return g
def deckeluv(g,x1=106.,c=(-196.,528.)):
    """Seitendeckel: Vorderseite glatt, der Rand rundum nach aussen abgewickelt"""
    x,y,z=g.V.T;a=np.arctan2(z-c[1],y-c[0]);t=np.maximum(x1-x,0);g.UV=np.stack([(y+np.cos(a)*t)/100.,(z+np.sin(a)*t)/100.],1)[g.T];return g
def rmax(a,b,r):
    """Schnitt zweier Koerper mit echter Blechrundung (Kreisbogen): die Lichtkante beginnt scharf, wie auf den Fotos"""
    return np.minimum(np.maximum(a,b)+r,0)+np.sqrt(np.maximum(a+r,0)**2+np.maximum(b+r,0)**2)-r
KAPPE_Y=82.
def stutzen(d,x,y,z,kuppe,neig=.075,y0=KAPPE_Y):
    """Teller um den Einfuellstutzen: flach hochgezogen, mit einer Ringsicke (kuppe = Tankoberkante an dieser Stelle); der Hals selbst kommt aus tankhals()"""
    r=np.sqrt(x**2+(y-y0)**2);h=z-(y-y0)*neig-kuppe;o=sstep(-22,-12,h);return d-(.9*(1-sstep(43,50,r))+.8*np.exp(-((r-40.)/2.3)**2))*o
def tankhals(kuppe,neig=.075,y0=KAPPE_Y):
    """Einfuellstutzen: gedrueckter Blechhals D 59 mit zwei Ringsicken, unten mit weicher Kehle in den Tank verloetet, oben unter dem Deckel"""
    h=np.array([-2.6,-1.2,-.2,.7,1.6,2.4,3.2,4.0,4.9,6.0,7.1,7.9,8.6,9.3,10.2,12.,15.6]);r=29.2+1.5*np.exp(-((h-3.2)/1.9)**2)+.8*np.exp(-((h-8.6)/1.3)**2)+5.6*np.exp(-(h+2.6)/1.5)
    return rev(np.stack([r,h],1),56).xf(rotm((1,0,0),math.degrees(math.atan(neig))),(0,y0,kuppe+.9))
def tank_sdf(x,y,z,rec=True):
    X=np.abs(x);W=tank_w(y);zc=ytab(y,KY,KZ);zb=ytab(y,UY,UZ);zz=z+X*X*.00125*sstep(700,790,z)
    if rec:zz=zz-2.3*(1-sstep(13.6,18.4,X))*sstep(740,790,z)*-1*sstep(-168,-140,y)*(1-sstep(212,226,y))                 # Rinne mit der Schweissnaht oben
    d=rmax(_TU(y+X*0,zz),X-(W-np.maximum(z-zc,0)*.07),(7.+17.*sstep(730,790,z))*(1-.55*sstep(196,226,y)));s=(W-tank_xf(y))/np.maximum(zc-zb,20);d=smax(d,(X-(W-(zc-z)*s))/np.sqrt(1+s*s),9)
    d=smax(d,((X-W)+(y-(201+(815-z)*.45)))/1.4142,9);d=smax(d,((X-W)-(y+174)*.9+37)/1.345,26)                            # vordere Schraege, hintere Rundung
    return stutzen(d,x,y,z,835.2)
def tank_naht(fn,zb,cy=45.,y0=-186,y1=284,hoch=3.4):
    """umlaufende Falznaht: 7 hoch, 2,5 dick, leicht wellig, Punktschweissmulden alle 35 mm"""
    a=np.radians(np.linspace(-90,90,220));cx,cs=np.cos(a),np.sin(a);lo=np.full(len(a),6.);hi=np.full(len(a),330.)
    for _ in range(28):m=(lo+hi)/2;y=cy+m*cs;i=fn(m*cx,y,zb(y)+hoch)<0;lo=np.where(i,m,lo);hi=np.where(i,hi,m)
    m=(lo+hi)/2;R=np.stack([m*cx,cy+m*cs,zb(cy+m*cs)+hoch],1);R[0,0]=R[-1,0]=0;c=np.concatenate([R,(R*[-1,1,1])[::-1][1:-1]]);c=resample(c,190,True);n=len(c)
    L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))]);d=np.roll(c,-1,0)-np.roll(c,1,0);d/=np.linalg.norm(d,axis=1,keepdims=True);o=np.cross(d,[0,0,1.]);o/=np.linalg.norm(o,axis=1,keepdims=True);o*=np.sign(np.sum(o*(c-[0,cy,c[0,2]]),1))[:,None]
    r=np.random.default_rng(4);w=sum(A*np.sin(2*np.pi*k*L/L[-1]+r.uniform(0,6.3)) for A,k in((.34,23),(.22,37),(.3,11)));mu=np.exp(-(((L%35.)-17.5)/2.6)**2)*np.clip(np.abs(c[:,0])/40.,0,1);ecke=1+1.1*sstep(-168,-182,c[:,1])
    se=[(-2.5,3.7),(.6,3.7),(1.9,3.2),(2.5,1.7),(2.5,0),(2.5,-1.7),(1.9,-3.2),(.6,-3.7),(-2.5,-3.7)];Q=np.empty((n,len(se),3))
    for j,(u,v) in enumerate(se):Q[:,j]=c+o*((u*(ecke if u>0 else 1)+w*(u>0))-mu*(.95 if j in(3,4,5) else .25 if j in(2,6) else 0))[:,None]+[0,0,v]
    g=grid(Q,True,False);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);return g if np.sum(np.sum(f*(q.mean(1)-c.mean(0)),1))>0 else g.flip()
def tankdeckel(z=850.,y=KAPPE_Y,neig=4.3):
    """gewoelbter Aludeckel D 66, 14 hoch, matt gebuerstet, Rand oben etwas weiter; sitzt auf dem gerillten Hals"""
    c=P((lathe([(29.3,-3.2),(31.2,-3.2),(31.9,-2.3),(32.9,3.4),(33.1,4.7),(32.3,5.8),(28,7.6),(20,9.9),(10,11.2),(0,11.6)],72,.8,8),'alu',None));c.add(rev([(24.4,-1.6),(31.0,-1.6)],40).flip(),'schwarz')
    c.add(lathe([(0,11.8),(1.0,11.8),(1.0,11.2)][::-1],10,.1),'schwarz');return c.xf(rotm((1,0,0),neig),(0,y,z))
def uv_tank(V,N):
    """Atlas 526 x 789 mm (moped_tex.dekor): Tank rechts oben, Tank links in der untersten Zeile"""
    y=V[:,1];r=N[:,0]>=0;return np.stack([np.clip(np.where(r,(y+210)/526.,(290-y)/526.),0,.9985),np.clip((856-V[:,2]+np.where(r,0,526))/789.,0,.9985)],1)
def uv_deckel(V,N):
    """Seitendeckel, mittlere Zeile des Atlas; links so versetzt, dass derselbe Aufkleber an der richtigen Stelle sitzt"""
    y=V[:,1];return np.stack([np.clip(np.where(V[:,0]>=0,(y+365)/526.,(-20.6-y)/526.),0,.9985),np.clip((903-V[:,2])/789.,0,.9985)],1)
@cached
def tank():
    p=P((hautuv(sdf_geo(tank_sdf,(-114,-190,600),(114,290,856),2.2,tris=8600),tank_w,lambda y:ytab(y,[-160,-60,50,150,230],[803,819,833,841,840]),-180,282),'lack',dict(uv2=uv_tank)));p.add(tank_naht(tank_sdf,lambda y:ytab(y,UY,UZ)),'lack',dict(uv2=uv_tank));p.add(tankhals(835.2),'lack',dict(uv2=uv_tank));p+=tankdeckel();return p

# ================================================================ Seitendeckel ("Herzkasten")
_CR=V3([144.5,153.5,161,163,159,149,137.5,130,124,122,124,129,137.5,149.5,158.5,162,159.5,152,143.5,137,132.5,129.8,128.6,128.6,129,128.2,126.6,126,127.4,129.4,130.6,130.2,129.2,130,133,137.8])
COd=(lambda a:V3([(-195+r*math.cos(t),525+r*math.sin(t)) for t,r in zip(np.radians(np.arange(0,360,10)),a)]))((_CR*2+np.roll(_CR,1)+np.roll(_CR,-1))/4+.6)
CO=spline(COd,150,True);COd=spline(COd,60,True)                                 # fein / grob
def cover_dom(y,z):r2=((y+198)/150)**2+((z-530)/122)**2;return 101.5-7.5*r2-5.5*np.clip((520-z)/120,0,1.2)**2
SCHLOSS=(-193.,621.)
def cover_sdf(x,y,z):
    y,z=np.broadcast_arrays(y+x*0,z+x*0);d2=s_poly(y,z,COd if y.size>60000 else CO);f=cover_dom(y,z);d=smax(d2+6.5,x-f,28);d=smin(d,np.sqrt((d2+4.6)**2+(x-60.5)**2)-5.2,3.2)          # Kuppel + Randwulst
    r=np.sqrt((y-SCHLOSS[0])**2+(z-SCHLOSS[1])**2);d=smax(d,-s_ext(r-25.5,x,float(cover_dom(SCHLOSS[0],598.))-6.2,240,5),5)                                                            # Mulde fuer das Schloss, nach oben offen
    return smax(d,-(x-56.5),.5)
def side_cover(seite=1):
    """rechter Deckel (seite=1) oder linker (seite=-1, bereits gespiegelt, mit Zuendschloss)"""
    return _deckel(seite) if seite>0 else _deckel(seite).mir()
@cached
def _deckel(seite,hebel=True):
    uv=dict(uv2=uv_deckel);g=deckeluv(sdf_geo(cover_sdf,(56,-366,388),(108,-24,656),2.0,tris=4700));i=(g.V[g.T][:,:,0]<57.3).all(1);t=lambda k:Geo(g.V,g.T[k],g.UV[k],g.N[k]);p=P((t(~i),'lack',uv),(t(i),'kasten',None));fn=cover_sdf       # Innenseite dunkel (Blick durch den Rahmen auf den anderen Deckel)
    y,z=SCHLOSS;xf=float(cover_dom(y,598.))-6.2;q=P()
    if seite>0:                                                                   # Schraube mit breitem Schlitz
        q.add(lathe([(0,0),(10.4,0),(10.4,1.0),(9.4,1.2),(9.4,4.2),(8.2,5.4),(0,5.8)],36,.6),'stahl')
        q.add(ext(rrect(2.6,17.4,.5),4.4,6.1,.0),'schwarz');p+=q.xf(AX@rotm((0,0,1),86),(xf,y,z))
    else:                                                                         # Schliesszylinder
        q.add(lathe([(0,0),(12.6,0),(12.6,3.6),(11.6,5.0),(9.2,5.2),(8.6,4.5),(0,4.5)],44,.6),'chrom');q.add(ext(rrect(1.9,9.6,.6),4.4,4.75,0),'schwarz');q.add(ext(circle(2.2,12),4.4,4.72,0),'schwarz');p+=q.xf(AX,(xf,y,z))
        V,N=flaeche(fn,V3([-292.]),V3([579.]),58,130);n=unit(N[0]*[1,.35,.35]);o=V[0]-n*2;M=aim(n,(0,-.55,.83))
        if not hebel:                                                             # Schluesselloch mit Gummituelle
            q=P((lathe([(3.4,2.2),(7.4,2.2),(8.6,3.0),(8.6,3.8),(7.2,4.8),(4.2,4.8),(3.4,4.0)],28,.6,closed_prof=True),'gummi',None),(ext(circle(4,18),1.8,2.5,0),'plastik',None),(ext(rrect(1.6,6,.4),2.4,3.2,0),'stahl',None));p+=q.xf(M,o);p.add(ext(rrect(7,30,1.5),0,2.0,.5).xf(aim((1,0,0),(0,0,1))@rotm((0,0,1),90)@rotm((0,0,1),90),(60,-196,401.5)),'stahl');return p
        q=P((lathe([(0,0),(12.4,0),(12.4,2.6),(10.4,3.6),(10.2,10.5),(8.8,12.2),(0,12.4)],36,.7),'plastik',None))     # Zuendschloss mit Schalthebel
        q.add(sdf_geo(lambda x,y,z:smin(smax(s_cap(x,y,z,(0,0,15.5),(0,30,17.5),4.2,3.4),np.abs(x)-2.3,1.4),smax(np.sqrt(x*x+y*y)-6.4,np.abs(z-14)-3.4,1),2),(-8,-8,9),(8,36,24),1.4,tris=500),'plastik');p+=q.xf(M,o)
        for a,m in((-28,3),(14,2),(50,1)):                                         # Stellungszeichen
            for i in range(m):
                yy=-292-21*math.sin(rad(a+118))+(i-(m-1)/2)*3.4;zz=579+21*math.cos(rad(a+118));W,NN=flaeche(fn,V3([yy]),V3([zz]),58,130);p.add(lathe([(1.15,-.2),(1.15,.35),(0,.6)],8,.2).xf(aim(NN[0]),W[0]),'dekorw')
    p.add(ext(rrect(7,30,1.5),0,2.0,.5).xf(aim((1,0,0),(0,0,1))@rotm((0,0,1),90)@rotm((0,0,1),90),(60,-196,401.5)),'stahl')      # Blechlasche unten
    return p

# ================================================================ Sitzbank
SS=[(-778,678),(-330,677),(-300,681),(-244,697),(-207,712),(-190,728),(-184,752),(-185,770),(-192,784),(-210,789.5),(-232,789),(-281,783.5),(-339,776.5),(-398,772.8),(-476,772.4),(-553,774),(-632,776.8),(-690,780),(-729,786.5),(-762,795),(-785,798.3),(-796,790),(-799,775),(-798,735),(-793,700)]
SR=[14,60,60,60,30,20,20,16,14,20,60,120,120,120,120,120,120,90,60,40,14,14,20,60,24]
_SU=Umriss(SS,SR)
def seat_w(y):return ytab(y,[-800,-780,-735,-600,-460,-360,-285,-225,-184],[104,115,122,125,122,113,102,92,84])
def falten(x,y,z):
    """Unruhe des Bezugs: Falten am Riemen und an der vorderen Kante, dazu flache Dellen (mm, + = nach innen)"""
    X=np.abs(x);s=np.sign(x)*.7;v=np.abs(y+511);e=np.exp(-((v-13)/22)**2)*(v>4);a=e*(.27*np.sin((z*.30+X*.21)+2.1*np.sin(y*.05+s)+s)+.09*np.sin(z*.55-X*.33+s*2))*sstep(705,740,z)
    k=(1-sstep(-262,-205,y))*0+sstep(-275,-225,y)*(1-sstep(-200,-186,y));a=a+k*.28*np.sin((y*.20-z*.27)+X*.05+s*1.5)*sstep(690,720,z)*(1-sstep(765,785,z))
    h=1-sstep(-790,-735,y);a=a+h*.35*np.sin(z*.22+y*.17+s)*sstep(690,712,z)*(1-sstep(760,786,z));return a+.55*np.sin(y*.031+x*.045+.6)*np.sin(z*.05-y*.017+1.1)+.35*np.sin(y*.071-x*.06+2.)*np.sin(z*.09+.4)
def seat_sdf(x,y,z,roh=False):
    X=np.abs(x);W=seat_w(y);zz=z+X*X*ytab(y,[-800,-760,-690,-620,-466,-400,-332,-220,-184],[.0017,.0014,.0006,.0003,.0003,.0005,.0010,.0013,.0014])*sstep(700,768,z);d2=_SU(y+X*0,zz);s=(X-(W-3.0*np.clip((z-712)/80,-.4,1)**2-2.6*np.clip((712-z)/40,0,1)**2))*.99;d=smax(d2,s,9+21*sstep(722,790,z))
    return d if roh else d+falten(x,y,z)+3.6*np.exp(-((y+511)/13.5)**4)*sstep(684,700,z)                                    # Riemen drueckt 4 mm ein
def seat_line(fn,y,z0,n=60,zc=700,off=1.0):
    """Konturlinie quer ueber die Bank bei y (von links unten ueber oben nach rechts unten); y=(unten,oben) = schraeg"""
    a=np.linspace(rad(-30),rad(210),n);dx,dz=np.cos(a),np.sin(a);lo=np.full(n,20.);hi=np.full(n,170.)
    for _ in range(26):
        m=(lo+hi)/2;x=m*dx;z=zc+m*dz;Y=np.interp(z,[640,790],[y[0],y[1]]) if np.ndim(y) else np.full(n,y);i=fn(x,Y,z)<0;lo=np.where(i,m,lo);hi=np.where(i,hi,m)
    m=(lo+hi)/2+off;x=m*dx;z=zc+m*dz;Y=np.interp(z,[640,790],[y[0],y[1]]) if np.ndim(y) else np.full(n,float(y));k=z>z0;return np.stack([x,Y,z],1)[k]
def band(c,w,t):
    """flacher Riemen entlang Konturlinie (Breite in y)"""
    d,_,_=frames(c);n=np.cross(d,[0,1,0]);n/=np.linalg.norm(n,axis=1,keepdims=True);n*=np.sign(np.sum(n*(c-[0,c[0][1],700]),1))[:,None];y=V3([0,1.,0]);se=[(-w/2,-.4),(-w/2,t*.6),(-w/2+1.2,t),(w/2-1.2,t),(w/2,t*.6),(w/2,-.4)];Q=np.stack([c+y*a+n*b for a,b in se],1);g=grid(Q,False,False);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);s=np.sum(f*(q.mean(1)-[0,c[0][1],700]));return g if s>0 else g.flip()
def naht(c,l=3.4,ab=5.2,m='hitzeband',seg=4,neben=2.6):
    """Steppnaht: Keder als schmaler Wulst, daneben eine Reihe einzelner Stiche (neben = Abstand in mm in y)"""
    p=P((tube(c,1.3,6,caps=None),'sitz',None));k=resample(c,max(4,int(np.sum(np.linalg.norm(np.diff(c,axis=0),axis=1))/ab)));mi=V3([0,c[0][1],715.])
    for i in range(1,len(k)-1):d=unit(k[i+1]-k[i-1]);o=unit((k[i]-mi)*[1,0,1]);q=k[i]+[0,neben,0]+o*.35;p.add(tube([q-d*l/2-o*.5,q+o*.1,q+d*l/2-o*.5],.44,seg,caps=None),m)
    return p
def bankboden(yb=-776):
    """Blechboden der Bank: Falzrand sichtbar unter dem Bezug"""
    o=fillet([(-90,-312),(-104,-400),(-113,yb+30),(-92,yb),(92,yb),(113,yb+30),(104,-400),(90,-312)],[10,20,24,20,20,24,20,10],20,True);p=P((ext(o,667,680,1.5,k=1),'schwarz',None))
    for y in(-420,-690):
        for s in(1,-1):p.add(ext(rrect(26,20,3),655,668,1).xf(t=(s*66,y,0)),'gummi')
    return p
def heckschrift(fn,wort,hoehe=25,z=742,m='dekorw',menge=.012):
    """abgenutzter Aufdruck hinten auf der Bank: folgt der Rundung"""
    from shapely.ops import unary_union
    g=SCHRIFT.relief(SCHRIFT.abrieb(unary_union(wort),menge,7,2.6),hoehe,.35,.1);V=g.V.copy();x=V[:,0]*1.;zz=V[:,1]+z;lo=np.full(len(V),-840.);hi=np.full(len(V),-760.)
    for _ in range(24):mi=(lo+hi)/2;i=fn(x,mi,zz)<0;hi=np.where(i,mi,hi);lo=np.where(i,lo,mi)
    return P((Geo(np.stack([x,(lo+hi)/2-.12-V[:,2],zz],1),g.T,g.UV),m,None))
SEAT_O=lambda y:ytab(y,[-790,-770,-690,-540,-373,-236,-190],[790,799,787,777,768,789,765])
def bankuv(g):return hautuv(g,seat_w,SEAT_O,-808,-182)
@cached
def seat(kind='stock',schrift='simson'):
    p=P()
    if kind=='stock':
        fn=seat_sdf;p.add(bankuv(sdf_geo(fn,(-130,-806,670),(130,-180,806),2.6,tris=9300)),'sitz')
        p+=naht(seat_line(fn,(-711,-790),684,120,zc=728,off=.1));p+=naht(seat_line(fn,(-206,-189),704,90,zc=736,off=.1))
        c=seat_line(fn,-511,682,84,zc=720,off=.1);p.add(band(c,24,3.0),'plastik')
        p+=heckschrift(fn,SCHRIFT.wort()) if schrift else P();p+=bankboden()
    elif kind=='lang':   # Enduro-Bank mit Quersteppung
        def f2(x,y,z):q=np.abs(((y+212)/34.)%1-.5)*2;return seat_sdf(x,y,z,True)+falten(x,y,z)*.4+sstep(726,772,z)*4.4*np.where((y<-228)&(y>-775),q**5,0)
        fn=lambda x,y,z:seat_sdf(x,y,z,True);p.add(bankuv(sdf_geo(f2,(-130,-806,670),(130,-180,806),2.6,tris=17000)),'sitz');p+=naht(seat_line(fn,(-711,-790),684,110,zc=728,off=.1));p+=naht(seat_line(fn,(-206,-189),704,80,zc=736,off=.1));p+=bankboden()
    else:                # Hoecker-Sitzbank (Cafe Racer)
        q=P();S=fillet([(-600,651),(-400,649),(-330,653),(-222,691),(-206,712),(-204,734),(-214,752),(-240,756),(-330,744),(-460,738),(-560,744),(-606,760),(-612,700)],[4,90,60,40,20,16,14,16,80,120,60,14,20],8,True)
        def fn(x,y,z):
            X=np.abs(x);d2=s_poly(y+X*0,z+X*X*.0009*sstep(690,745,z),S);W=ytab(y,[-620,-560,-460,-380,-300,-240,-200],[110,114,112,108,100,91,82]);k=8+20*sstep(690,745,z);q=np.abs(((y+240)/30.)%1-.5)*2;return smax(d2,(X-W)*.99,k)+sstep(715,738,z)*3.2*np.where((y<-256)&(y>-585)&(X<72),q**5,0)
        q.add(sdf_geo(fn,(-120,-618,644),(120,-198,768),2.7,tris=11000),'sitz')
        H=fillet([(-598,651),(-600,792),(-622,818),(-660,822),(-740,800),(-842,752),(-862,728),(-856,700),(-810,662),(-790,652)],[3,18,18,30,80,40,14,14,30,12],8,True)
        def fh(x,y,z):
            X=np.abs(x);d2=s_poly(y+X*0,z+X*X*.0013*sstep(700,800,z),H);W=ytab(y,[-870,-840,-780,-700,-640,-590],[46,66,92,109,115,116]);return smax(d2,(X-W+np.clip((z-690)/110,0,1)**2*12)*.97,30-18*(1-sstep(665,710,z)))
        q.add(sdf_geo(fh,(-122,-868,644),(122,-592,828),3.0,tris=6500),'lack');pad=sdf_geo(lambda x,y,z:smax(smax(np.abs(y+594)-9,np.abs(z-770)-34,7),np.abs(x)-84,14),(-90,-608,730),(90,-582,808),3,tris=900);q.add(pad,'sitz');p+=q.xf(t=(0,16,26));p+=bankboden(-590)
    return p

# ================================================================ Kotfluegel
def blech(C,D,hw,dep,d0=5.,d1=5.,m=9,th=1.5,rand=2.3):
    """gerolltes Kotfluegelblech laengs der Scheitellinie C (n,3), D = Normalen nach aussen. hw halbe Breite, dep Tiefe (Zahl, Feld oder Randlinie [(y,z)...] der Seitenkante), d0/d1 = um so viel mm ist die Seitenkante am Ende kuerzer (negativ: laenger)"""
    n=len(C);dep=randtiefe(C,D,dep) if np.ndim(dep)==2 else np.broadcast_to(np.asarray(dep,float),(n,));t=np.linspace(-1,1,m*2+1);e=np.abs(t);x=hw*np.sign(t)*(1-(1-e)**1.55);dz1=1-(1-e**2.7)**(1/1.9);L=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(C,axis=0),axis=1))])
    TA=unit(C[1]-C[0]);TE=unit(C[-1]-C[-2])
    def sheet(o):
        Q=np.empty((n,len(t),3));s=np.linspace(0,1,n)
        for i in range(n):
            dz=dep[i]*dz1;nx=np.gradient(dz);tx=np.gradient(x);l=np.hypot(nx,tx);X=x-o*nx/l;r=dz+o*tx/l
            u=L[-1]*s[i];uu=d0*e**3*(1-s[i])+u-d1*e**3*s[i];c=np.stack([np.interp(uu,L,C[:,k])+np.minimum(uu,0)*TA[k]+np.maximum(uu-L[-1],0)*TE[k] for k in range(3)],1);dd=np.stack([np.interp(uu,L,D[:,k]) for k in range(3)],1);Q[i]=c-dd*r[:,None]+np.stack([X,X*0,X*0],1)
        return Q
    O=sheet(0);I=sheet(th);w=np.repeat(D,len(t),0);aus=lambda Q,sg:(lambda g:(lambda q,f:g if sg*np.sum(f*(D[np.clip(np.searchsorted(-0-np.arange(1),0),0,0)] if 0 else np.stack([np.interp(np.arange(len(f)),np.linspace(0,len(f),n),D[:,k]) for k in range(3)],1)))>0 else g.flip())(g.V[g.T],np.cross(g.V[g.T][:,1]-g.V[g.T][:,0],g.V[g.T][:,2]-g.V[g.T][:,0])))(grid(Q))
    ed=np.concatenate([(O[:,0]+I[:,0])/2,((O[-1]+I[-1])/2)[1:-1],((O[:,-1]+I[:,-1])/2)[::-1],((O[0]+I[0])/2)[::-1][1:-1]]);return [aus(O,1),aus(I,-1),tube(np.concatenate([ed,ed[:1]]),rand,8,caps=None)]
def randtiefe(C,D,R):
    """Abstand Scheitel -> Seitenkante je Station: Schnitt der Normalen mit der Randlinie R (y,z)"""
    from scipy.ndimage import gaussian_filter1d
    R=resample(np.c_[np.zeros(len(R)),np.asarray(R,float)],500);o=[]
    for c,d in zip(C,D):q=(R-c)[:,1:];t=np.abs(q@[-d[2],d[1]]);h=-(q@d[1:]);k=np.argmin(t+np.where((h<2)|(h>90),1e3,0));o.append(h[k])
    return gaussian_filter1d(np.array(o),1.6,mode='nearest')
def bogenlinie(yc,zc,R,a0,a1,n=40,gerade0=0.,gerade1=0.):
    """Scheitellinie: Kreisbogen (Winkel ab senkrecht, + = nach vorn), an den Enden gerade verlaengert -> (C,D)"""
    a=np.radians(np.linspace(a0,a1,n));C=np.stack([a*0,yc+R*np.sin(a),zc+R*np.cos(a)],1);D=np.stack([a*0,np.sin(a),np.cos(a)],1)
    for l,i in((gerade0,0),(gerade1,-1)):
        if l>0:t=unit(C[i]-C[1 if i==0 else -2]);k=np.linspace(l,l/8,8);E=C[i]+t*k[:,None];F=np.repeat(D[i][None],8,0);C,D=(np.concatenate([E,C]),np.concatenate([F,D])) if i==0 else (np.concatenate([C,E[::-1]]),np.concatenate([D,F]))
    return C,D
def fender(yc,zc,R,a0,a1,hw,dep,n=34,m=8,d0=5,d1=5,th=1.5):
    """Kreisbogen-Kotfluegel (Schnittstelle fuer andere Mopeds): Winkel ab senkrecht, + = nach vorn; Enden gerundet (d0/d1 Grad)"""
    t=np.linspace(-1,1,m*2+1);e=np.abs(t);x=hw*np.sign(t)*(1-(1-e)**1.55);dz=dep*(1-(1-e**2.7)**(1/1.9));s=np.linspace(0,1,n);A0=a0-np.sign(a0-a1)*d0*e**3;A1=a1+np.sign(a0-a1)*d1*e**3
    def sheet(o):
        nx=np.gradient(dz);tx=np.gradient(x);l=np.hypot(nx,tx);X=x-o*nx/l*1;r=R-dz-o*tx/l;Q=np.empty((n,len(t),3))
        for i,u in enumerate(s):a=np.radians(A0*(1-u)+A1*u);Q[i]=np.stack([X,yc+r*np.sin(a),zc+r*np.cos(a)],1)
        return Q
    O=sheet(0);I=sheet(th);g=grid(O);q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if np.sum(f*(q.mean(1)-[0,yc,zc]))>0 else g.flip();h=grid(I);q=h.V[h.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);h=h if np.sum(f*(q.mean(1)-[0,yc,zc]))<0 else h.flip()
    ed=np.concatenate([(O[:,0]+I[:,0])/2,((O[-1]+I[-1])/2)[1:-1],((O[:,-1]+I[:,-1])/2)[::-1],((O[0]+I[0])/2)[::-1][1:-1]]);bead=tube(np.concatenate([ed,ed[:1]]),1.9,7,caps=None);return [g,h,bead]
def fpt(yc,zc,R,a,x=0,dr=0):a=rad(a);return V3([x,yc+(R+dr)*math.sin(a),zc+(R+dr)*math.cos(a)])
def lappen(M,H,B,T,n=19,m=13,dick=3.0,rund=.15):
    """Spritzlappen aus Gummi: M = Mittellinie (y,z), H = Hinterkanten-Tiefe der Raender je Stuetzpunkt, B = halbe Breite, T = Normalen (y,z) nach aussen"""
    s=np.linspace(0,1,n);k=np.linspace(0,1,len(M));f=lambda A:ytab(s,k,np.asarray(A,float));C=np.stack([f(np.asarray(M)[:,0]),f(np.asarray(M)[:,1])],1);N=np.stack([f(np.asarray(T)[:,0]),f(np.asarray(T)[:,1])],1);N/=np.linalg.norm(N,axis=1,keepdims=True);b=f(B);h=f(H)
    t=np.linspace(-1,1,m);e=np.abs(t);Q=np.empty((n,m,3));tg=np.gradient(C,axis=0);tg/=np.linalg.norm(tg,axis=1,keepdims=True)
    for i in range(n):
        u=sstep(.72,1.,s[i]);w=b[i];q=sstep(.3,.7,s[i]);r=h[i]*((1-q)*(1-(1-e**2.7)**.526)+q*(1-(1-e**2.4)**.62));z=-u*w*rund*e**2.6                                                 # unteres Ende rund
        Q[i]=np.stack([w*((1-q)*np.sign(t)*(1-(1-e)**1.55)+q*t),C[i,0]-N[i,0]*r+tg[i,0]*z,C[i,1]-N[i,1]*r+tg[i,1]*z],1)
    G=np.gradient(Q,axis=0);W=np.gradient(Q,axis=1);nn=np.cross(G,W);nn/=np.linalg.norm(nn,axis=2,keepdims=True)+1e-9;nn*=np.sign(np.sum(nn[:,m//2]*np.stack([s*0,N[:,0],N[:,1]],1)))
    I=Q-nn*dick;g=grid(Q);q=g.V[g.T];f_=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);up=np.sum(f_[:len(f_)//2]@V3([0,N[0,0],N[0,1]]))>0;g=g if up else g.flip();i=grid(I);i=i.flip() if up else i;ed=lambda X:np.concatenate([X[:,0],X[-1,1:-1],X[::-1,-1],X[0,::-1][1:-1]]);r=(ed(Q)+ed(I))/2
    return P((g,'plastik',None),(i,'plastik',None),(tube(np.concatenate([r,r[:1]]),dick*.55,5,caps=None),'plastik',None))
FV=(605,270,311);FH=(-676,367,274)                                               # Mitte y,z und Radius der Scheitellinie vorn / hinten
def _hinten():
    """Scheitel- und Randlinie des hinteren Schutzblechs (aus beiden Seitenfotos)"""
    C,D=bogenlinie(*FH,8,-92.2,n=36);v=spline([C[1][1:],C[0][1:],(-567,639),(-498,624),(-444,597),(-393,555),(-349,504),(-313,447),(-297,400),(-291.5,350),(-291,318)],64);v=resample(v[v[:,0]>C[0][1]+6],30);C=np.concatenate([np.c_[v[:,0]*0,v][::-1],C]);t=np.gradient(C,axis=0);t/=np.linalg.norm(t,axis=1,keepdims=True)
    return C,np.stack([t[:,0]*0,t[:,2],-t[:,1]],1)
FHC,FHD=_hinten();FHD=FHD*np.sign(np.sum(FHD[len(FHD)//2]*[0,0,1]))
FHR=[(-336,300),(-337,327),(-339,396),(-348,433),(-378,486),(-416,535),(-461,577),(-507,596),(-555,607),(-612,613),(-658,612.5),(-703,607),(-740,598),(-772,583),(-797,566),(-823,541),(-848,511),(-868,481),(-886,449),(-898,417),(-905,377),(-910,344),(-911,320)]
def niet(q,d,r=4.6,m='stahl'):return P((lathe([(r,0),(r*.92,1.0),(r*.55,2.0),(0,2.3)],14,.3).xf(aim(d),q),m,None))
def fender_front(kind='stock'):
    p=P()
    if kind=='stock':
        for g in blech(*bogenlinie(*FV,34,-101.7,n=52),53,np.interp(np.linspace(-34,101.7,52),[-34,-20,0,12,30,45,60,75,90,101.7],[24,30,33,34.5,39,39.7,40.7,42.2,44.2,45.3]),9,6):p.add(g,'lack2')
        p+=lappen([(293,216),(295,200),(296.5,182),(296,168),(284,150),(272,134),(267,121),(273,112)],[59.5,58,56.5,54.5,53,43,30,13],[58.6,57.4,57,57,55,48,37,18],[(-1,0)]*8)
        for s in(1,-1):p+=niet(V3([s*57.2,323.,201.5]),(s,0,0),7.2)
        # Blechlappen zum Klemmring: sitzt innen am Rand des Schutzblechs und laeuft schraeg nach aussen zum Gabelrohr (Umriss aus b13_L); links eine eingepraegte Sicke
        o=fillet([(427,488),(436.6,483.1),(441.6,479.2),(451.3,478.3),(463.1,472.4),(472.1,463.6),(478.3,454.7),(483,446),(492,438),(536,456),(541.5,474),(537.7,487),(534.9,494.9),(531.6,504.8),(530.9,514.6),(532.7,526.5),(537.8,535.4),(541,547),(511,541),(466,513)],[2,2,3,8,10,10,10,8,6,6,8,10,12,12,12,8,2,2,20,20],8,True);xh=lambda z:50.6+(HX-24.5-50.6)*np.clip((516-z)/62.,0,1)
        for s in(1,-1):
            g=ext(o,-1.1,1.1,.5,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,0,0));g.V[:,0]=(g.V[:,0]+xh(g.V[:,2]))*s;g=g if s>0 else g.flip();g.N=None;p.add(g,'lack2')
            q=spline([(458,489),(467,488.5),(476,484),(483,475),(487,463)],14);p.add(tube(np.stack([s*(xh(q[:,1])+.7),q[:,0],q[:,1]],1),[(0,.2),(.2,1.5),(.8,1.5),(1,.3)],7,caps=None),'lack2')
            p+=niet(V3([s*53.6,525.5,541.]),(s,0,0),3.6,'lack2')
    elif kind=='kurz':
        for g in fender(605,280,304,22,-62,51,38,n=28,d0=9,d1=9):p.add(g,'lack2')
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
        for g in blech(FHC,FHD,57,FHR,-8,-14):p.add(g,'lack2')
        p+=lappen([(-954.5,366),(-956.5,351),(-958,340),(-968,328),(-992,308),(-1010,293),(-1023,281)],[33,33.5,31,34,34,20,6],[62,61.5,60.5,58,51,38,15],[(-1,0)]*7)
        for s in(1,-1):p+=niet(V3([s*60.2,-936.8,352.]),(s,0,0),5.6)
        for s in(1,-1):p+=bolt(6,11,4).xf(aim((s*.95,0,.3)),(s*56.6,-786,602))
    elif kind=='kurz':
        k=FHC[:,1]>-846
        for g in blech(FHC[k],FHD[k],56,FHR,-8,14):p.add(g,'lack2')
    else:
        for g in fender(-627,322,330,80,-52,58,34,n=36,d1=8):p.add(g,'lack2')
    return p
