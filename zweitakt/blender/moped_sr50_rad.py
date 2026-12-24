#!/usr/bin/env python3
"""12-Zoll-Raeder des Simson-Rollers SR50 (3.00-12 auf 2.10x12). Gleicher lokaler Bezug wie in moped_lib: Achse = z, rechts = +z, Naben- und
Bremsmasse passen zu brake_plate/disc/caliper.
  reifen12(art)   strasse|gelaende|slick      rad_stahl() Scheibenrad mit vier Langloechern      rad_alu() Gussrad      nabe12()
  raeder(B,seite,eltern,A,scheibe)            Knoten wie Bau.rad"""
from moped_lib import *
R12=228.0;RF=163.0                                                               # Reifen aussen, Felgenhorn
@cached
def reifen12(kind='strasse'):
    """Reifen der 16-Zoll-Raeder auf 3.00-12 umgerechnet (Profil bleibt echte Geometrie), eigene Flankenschrift"""
    q=tyre(kind).it[:1 if kind=='slick' else 2];p=P()
    r_=lambda r:np.interp(r,[200,206,218,236,252,268,280],[150,156.5,170,190,209.5,R12,R12+12]);kb=1.13
    def um(V):r=np.hypot(V[:,0],V[:,1]);k=r_(r)/r;return np.stack([V[:,0]*k,V[:,1]*k,V[:,2]*kb],1)
    for g,m,b in q:p.add(Geo(um(g.V),g.T,g.UV),m,b)
    C=q[0][0].V;r=np.hypot(C[:,0],C[:,1]);k=C[:,2]>25;rr=r_(r[k]);zz=C[k,2]*kb;o=np.argsort(rr);rr=rr[o];zz=zz[o];u,i=np.unique(np.round(rr,1),return_index=True);flanke=lambda x:np.interp(x,u,zz[i])
    for sg in(1,-1):
        for a0 in(math.pi/2,-math.pi/2):
            g=text_geo({'strasse':'ZWEITAKT  3.00-12','gelaende':'ZWEITAKT  ENDURO','slick':'ZWEITAKT  RACE'}[kind],FX,7.6,.55,.6,0,True,seg=1);x,y,z=g.V.T;a=a0-x/188.;R=188+y;w=flanke(R)+z-.1;a=a if sg>0 else -a
            p.add(Geo(np.stack([R*np.cos(a),R*np.sin(a),sg*w],1),g.T,g.UV),'reifen',1.0 if kind=='slick' else .35)
    return p
def bett(n=64):
    """Tiefbettfelge 2.10x12: Hoerner, Schultern, Bett (geschlossenes Profil)"""
    pr=[(151,-25),(151,25),(158.5,26.5),(161.6,28.4),(RF,31.2),(161.4,33.4),(157.6,32.6),(153.4,29.4),(148.6,27.6),(146.4,22),(143.0,15),(137.4,11),(135.6,6),(135.0,0),(135.6,-6),(137.4,-11),(143.0,-15),(146.4,-22),(148.6,-27.6),(153.4,-29.4),(157.6,-32.6),(161.4,-33.4),(RF,-31.2),(161.6,-28.4),(158.5,-26.5)]
    return rev(pr,n,closed_prof=True)
LOCH=[(r,a) for r,a in((84.5,k*72+18) for k in range(5))]                         # Radmuttern
@cached
def scheibe12():
    """gepresste Radscheibe: Topf, vier Langloecher mit Boerdel, vier Buckel dazwischen"""
    from scipy.interpolate import PchipInterpolator
    zs=PchipInterpolator([56,70,82,92,104,114,124,133,142],[8.,8.,8.6,11,13.4,13.6,10,3.5,0.6])
    def fn(x,y,z):
        r=np.sqrt(x*x+y*y);a=np.arctan2(y,x);q=(a+math.pi/4)%(math.pi/2)-math.pi/4
        # Langloch: tangential 104 x 34 um r=113
        t=q*113.;l=np.sqrt(np.maximum(np.abs(t)-35,0)**2+(r-112.5)**2)-17.5
        q2=a%(math.pi/2)-math.pi/4;b=np.sqrt((q2*104.)**2+(r-108.)**2);buck=5.5*np.clip(1-(b/21.)**2,0,1)**1.5
        rand=np.clip(1-np.maximum(l,0)/9.,0,1)**2*4.2                               # Lochrand nach innen gezogen
        c=zs(np.clip(r,56,142))+buck-rand;d=(np.abs(z-c)-1.7)*.86;d=smax(d,-l,1.4);d=smax(d,58-r,1.);return smax(d,r-139.4,.5)
    p=P((sdf_geo(fn,(-141,-141,-4),(141,141,21),2.1,tris=3800),'felge',None));p.add(lathe([(136,-3),(139.5,-3),(139.5,3.4),(136,3.4)],64,.6),'felge');return p
def _muttern(z,m='stahl'):
    p=P()
    for r,a in LOCH:p+=bolt(8,14,7,typ='mutter').xf(t=(r*math.cos(rad(a)),r*math.sin(rad(a)),z))
    return p
def ventil12(ang):return valve(ang,136).xf(S=(1,1,1))
def rad_stahl():
    p=P((bett(),'felge',None));p+=scheibe12();p+=_muttern(10.8);p+=ventil12(90)
    for r,a in LOCH:p.add(rev([(7.5,-6),(7.5,-1),(6.6,.4),(0,.9)],12).xf(t=(r*math.cos(rad(a)),r*math.sin(rad(a)),8)),'stahl')
    return p
@cached
def rad_alu():
    """Gussrad mit fuenf doppelten Speichen, gleiche Linie wie das 16-Zoll-Gussrad"""
    p=P((bett(),'felge',None))
    def f(x,y,z):
        r=np.sqrt(x*x+y*y);a=np.arctan2(y,x);s=2*math.pi/5;a=(a+s/2)%s-s/2;u=r*np.cos(a);v=r*np.sin(a);t=np.clip((u-66)/72,0,1);w=15.5-4.0*np.sin(t*math.pi*.9)+5*t**3;hz=21-8*t;d=smax(np.abs(v)-w,np.abs(z)-hz,6);d=smax(d,-(u-60),4);d=smax(d,u-139,3)
        rec=smax(np.abs(v)-(w-6.2),-(np.abs(z)-(hz-6)),3);rec=smax(rec,np.abs(u-103)-24,6);d=smax(d,-rec,3);ring=smax(np.abs(r-76)-5,np.abs(z)-29,4);d=smin(d,ring,10);return smin(d,smax(np.abs(r-138)-3.4,np.abs(z)-13,3),12)
    p.add(sdf_geo(f,(-144,-144,-32),(144,144,32),2.3,tris=6500),'felge');p+=ventil12(108);return p
def nabe12(n=44):
    """Graugusstrommel (dreht mit), Flansch fuer die Radscheibe in der Mitte"""
    rb=[]
    for c in(-19,-11):rb+=[(66,c-2),(69.5,c-1),(69.5,c+1),(66,c+2)]
    pr=[(0,-30),(24,-30),(26,-31.5),(60,-32),(68,-31.5),(70.5,-29.5),(70.5,-25),(67,-23)]+rb+[(67,-6),(72,-4),(92,-3.4),(93,-2),(93,5.4),(92,6.4),(74,6.6),(70.6,9),(70.6,29.5),(68,31.5),(60,32),(26,31.5),(24,30),(0,30)]
    return P((rev(fillet(pr,0,50),n),'motor',None))
def raeder(B,seite,eltern,A,scheibe=False):
    """felgen__stock|alu__<seite>, reifen__<art>__<seite>, dazu bremsen__scheibe__rv (Vertrag wie Bau.rad)"""
    B.node(f'felgen__stock__{seite}',eltern,lambda:onx(rad_stahl(),A,-1),A);B.node(f'felgen__alu__{seite}',eltern,lambda:onx(rad_alu(),A),A)
    for v in('strasse','gelaende','slick'):B.node(f'reifen__{v}__{seite}',eltern,lambda v=v:onx(reifen12(v),A),A)
    if scheibe:B.node('bremsen__scheibe__rv',eltern,lambda:onx(disc(),A+[36,0,0]),A)
