#!/usr/bin/env python3
"""Zubehoer Yamaha R125, Teil 5: Scheiben, Verkleidung, Tank, Licht, Sturzschutz, Helmschloss, Gepaeck, Staenderrollen."""
from teile_zub_yr_heck import *
from teile_zub_nx import scheibe_neu,saum,tank
import teile_zub_nin as NIN,teile_zub_bt as BTB
VKS=['nase_serie','seiten_serie','heck_serie']
def zaun(o,g=1.,x=30.):
    """Schnittebenen fuer ein Vieleck in der Seitenansicht (y,z), nur die Seite g"""
    S=[((g*1.,0,0),x)];o=ccw(o)
    for i in range(len(o)):a,b=o[i],o[(i+1)%len(o)];e=unit(np.r_[b-a]);n=V3([0,-e[1],e[0]]);S.append((n,float(n[1]*a[0]+n[2]*a[1])))
    return S
def y_auf(D,g,y,z,h=0.,e=4.):
    t,u,w=[strahl(D,(g*500,y+a,z+b),(-g,0,0)) for a,b in((0,0),(e,0),(0,e))];n=unit(np.cross(u-t,w-t));n=n if n[0]*g>0 else -n;return t+n*h,n
# ================================================================ Scheiben
def y_scheibe(m):return lambda B:B.an('frame',scheibe_neu(B,38.,15.,m=m,nach=12.),'__scheibe')
teil('verkleidung','yr_vkl_klar',R_,aus=['scheibe__stock'])(y_scheibe('glas'))
teil('verkleidung','yr_vkl_schwarz',R_,aus=['scheibe__stock'])(y_scheibe('plastik'))
teil('verkleidung','yr_vkl_blau',R_,farbe=['#1a3fd6',0.,.07,.58],aus=['scheibe__stock'])(y_scheibe('plexi'))
# ================================================================ ganze Verkleidungen
@teil('verkleidung','yr_vkl_gfk',R_,farbe=['#d5d3c8',0.,.62],aus=VKS+['scheinwerfer__stock','scheinwerfer__yr_lic_schutz'])
def _(B):
    """rohes GFK aus einem Stueck: Lampenoeffnungen zu, Schnellverschluesse statt Schrauben"""
    p=P()
    for k in VKS:p+=kopie(B,k,{'lack':'rot'})
    p+=kopie(B,'scheinwerfer__stock',{'glas':'rot'},nur=('glas',),dick=1.);p+=kopie(B,'scheinwerfer__stock',{'glas':None,'licht_vorn':None,'chrom':None,'spiegel':None});D=dreiecke(B,['nase_serie','seiten_serie'],('lack',))
    for g in(1,-1):
        for y,z in((420,640),(300,690),(60,480),(200,330)):q,n=y_auf(D,g,y,z,.2);p.add(rev([(0,0),(9.6,0),(9.6,1.),(8.8,1.8),(6.6,1.8),(6.2,1.),(0,1.)],24).xf(aim(n),q),'gefraest');p.add(ext(rrect(9,1.8,.6),.8,1.9,.3,k=1).xf(aim(n,(0,.6,.8)),q),'gefraest')
    B.an('frame',p)
@teil('verkleidung','yr_vkl_carbon',R_,aus=VKS)
def _(B):
    p=P()
    for k in VKS:p+=kopie(B,k,{'lack':'carbon'})
    B.an('frame',p)
@teil('verkleidung','ni_vkl_fluegel',R_,bau='yr')
def _(B):
    """Kastenfluegel an der Nase: Traegerplatte folgt der Verkleidung, zwei Blaetter laufen in einem Bogen zusammen (gleiches Teil wie bei der Ninja)"""
    o=V3([(466,662),(450,676),(378,692),(348,684),(336,632),(346,602),(424,606),(460,622)]);D=dreiecke(B,['nase_serie','seiten_serie'],('lack',));p=P();S=zaun(o,1.,120.)
    for k in('nase_serie','seiten_serie'):p+=saum(kopie(B,k,{'lack':'carbon'},S,nur=('lack',),dick=2.6),3.2)
    a,_=y_auf(D,1,404,672,-3.);b,_=y_auf(D,1,394,618,-3.);c=spline(V3([a,a+[32,-6,6],a+[70,-16,9],(a[0]+92,386,664),(b[0]+96,376,640),(b[0]+78,374,620),b+[40,-10,-4],b]),40);t=np.linspace(0,1,40);up=unit(V3([0,1.,-.16]))
    w=TAU*np.arange(26)/26;f=np.stack([.5*np.sin(w)*(1-.35*np.cos(w)),.5*np.cos(w)],1);p.add(aussen(sweep(c,f,up=tuple(up),scale=np.stack([np.interp(t,[0,.1,.5,.9,1],[13,9,7,9,13]),np.interp(t,[0,.12,.5,.88,1],[90,80,60,72,84])],1))),'carbon')
    for y,z in((450,660),(364,680),(352,612),(440,614)):q,n=y_auf(D,1,y,z,2.6);p+=bolt(5,typ='inbus').xf(aim(n),q)
    B.an('frame',p,'__fluegel_r');B.an('frame',p.mir(),'__fluegel_l')
# ================================================================ Tank
TD=V3([0,124,959.]);TN=unit(V3([0,.125,1.]))
@teil('tankdeckel','yr_tnk_ring',R_,mit=['tankdeckel__stock'])
def _(B):
    z=tank(B);N=112;t=np.linspace(0,TAU,N+1)[:-1];w=np.mod(np.degrees(t),60)-30;ra=np.where(np.abs(w)<17,72.,63.);ra=np.convolve(np.r_[ra[-4:],ra,ra[:4]],np.ones(5)/5,'same')[4:-4];ri=np.full(N,48.5);H=lambda r:V3([z(q*math.cos(k),124+q*math.sin(k)) for q,k in zip(r,t)]);Q=[]
    for f,h in((0.,.1),(.02,1.3),(.10,1.7),(.35,1.8),(.65,1.8),(.90,1.7),(.98,1.3),(1.,.1)):r=ri+(ra-ri)*f;Q.append(np.stack([r*np.cos(t),124+r*np.sin(t),H(r)+h],1))
    g=grid(np.stack(Q),False,True);k=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]])[:,2].sum();B.an('frame',P((g if k>0 else g.flip(),'carbon',None)))
@teil('tankdeckel','yr_tnk_schnell',R_,farbe=['#1f3fd0',.8,.26])
def _(B):
    """Ring auf dem Lochkreis der Serie, runder Deckel mit Griffmulden und Steg zum Drehen"""
    z=tank(B);M=aim(TN,(0,1,0));o=TD.copy();h=3.;p=P((rev(fillet([(33,-9),(47.5,-9),(48,-7),(48,h),(46,h+2.6),(37,h+3.2),(34.4,h+2.4),(34.,h)],[0,1,.6,1.6,2,1,.4,0],8),72).xf(M,o),'kasten',None))
    a=np.linspace(0,TAU,97)[:-1];R=33.4-1.7*np.clip(np.cos(a*12)*2.4,-1,1);u=np.stack([R*np.cos(a),R*np.sin(a)],1);p.add(ext(ccw(u),h-6,h+13,1.8,k=2).xf(M,o),'rot');p.add(rev([(27,h+12.9),(26,h+13.6),(24.6,h+13.6),(23.4,h+12.2),(0,h+11.4)],56).xf(M,o),'rot');p.add(ext(rrect(40,11,5),h+11.2,h+17,1.8,k=2).xf(M,o),'gefraest')
    for i in range(6):t=rad(60*i+30);p+=bolt(5,typ='inbus',washer=False).xf(M,o+M@V3([41.4*math.cos(t),41.4*math.sin(t),h+2.9]))
    B.an('frame',p)
@teil('tankdeckel','yr_tnk_grip',R_,mit=['tankdeckel__stock'])
def _(B):
    """Knie-Pads mit Noppen, aufgeklebt"""
    D=dreiecke(B,'frame',('lack',));o=ccw(V3([(-148,792),(-128,828),(-96,862),(-44,886),(26,880),(58,862),(52,836),(-34,800),(-126,770)]));p=P();IN=PG(o).buffer(-7)
    for g in(1,-1):
        p+=saum(kopie(B,'frame',{'lack':'gummi'},zaun(o,g),nur=('lack',),dick=1.3),1.8)
        for i in range(24):
            for k in range(12):
                y,z=-152+i*9.6+(4.8 if k%2 else 0),768+k*10.4
                if not IN.contains(PT(y,z)):continue
                q=[strahl(D,(g*400,y+a,z+b),(-g,0,0)) for a,b in((0,0),(4,0),(0,4))]
                if any(v is None for v in q) or abs(q[0][0])<60:continue
                n=unit(np.cross(q[1]-q[0],q[2]-q[0]));n=n if n[0]*g>0 else -n;p.add(rev([(3.4,0),(3.1,1.4),(2.0,2.1),(0,2.3)],8).xf(aim(n),q[0]+n*1.2),'gummi')
    B.an('frame',p)
@teil('tankdeckel','ni_tnk_pad',R_,bau='yr',mit=['tankdeckel__stock'])
def _(B):
    """Tankpad aus Carbon in der Mitte hinten: Schild mit zwei Fingern, folgt der Woelbung"""
    D=dreiecke(B,'frame',('lack',));F=unary_union([PG([(-34,-20),(34,-20),(44,-70),(30,-150),(0,-172),(-30,-150),(-44,-70)]).buffer(-6).buffer(6),LS([(-30,-40),(-46,10)]).buffer(9),LS([(30,-40),(46,10)]).buffer(9),LS([(0,-40),(0,16)]).buffer(11)]).buffer(-3).buffer(3);p=P()
    r=np.concatenate([V3(F.exterior.interpolate(i/140,True).coords) for i in range(140)]);c=V3([0,-84.]);Q=[]
    def z(x,y):
        t=strahl(D,(x,y,1300),(0,0,-1));return 0. if t is None else float(t[2])
    N=lambda x,y:unit(V3([z(x-4,y)-z(x+4,y),z(x,y-4)-z(x,y+4),8.]))
    a=ext(ccw(r),0,1.7,.5,k=1);V=a.V.copy()
    import shapely
    T=[t for t in shapely.delaunay_triangles(shapely.MultiPoint(np.concatenate([r,V3([(x,y) for x in range(-60,61,7) for y in range(-176,24,7) if F.buffer(-2.5).contains(PT(x,y))])])),only_edges=False).geoms if F.buffer(.4).contains(t.centroid)];pts={};I=[]
    for t in T:I.append([pts.setdefault((round(x,2),round(y,2)),len(pts)) for x,y in list(t.exterior.coords)[:3]])
    k=V3(list(pts));n=np.stack([N(*q) for q in k]);U=np.c_[k,[z(*q) for q in k]];I=np.array(I);A=U+n*1.7;w=np.cross(A[I[:,1]]-A[I[:,0]],A[I[:,2]]-A[I[:,0]])[:,2]<0;I[w]=I[w][:,::-1];g=P((Geo(A,I),'carbon',None));p+=saum(g,2.2);B.an('frame',p)
# ================================================================ Licht
@teil('scheinwerfer','yr_lic_schutz',R_,mit=['scheinwerfer__stock'])
def _(B):
    """klare Scheiben mit Abstand vor dem Licht, je zwei Klettpunkte am Rand"""
    B.an('frame',saum(kopie(B,'scheinwerfer__stock',{'glas':'plexi'},nur=('glas',),dick=4.2),2.6))
# ================================================================ Sturzschutz: Loch in der Verkleidung mit Gummiring, Huelse bis zum Motorhalter
SP=(196.,505.)
def y_huelse(p,x1):
    M=aim((1,0,0));p.add(rev([(6,112),(15,112),(15.8,113),(15.8,x1),(6,x1)],32).xf(M,(0,*SP)),'gefraest')
def y_ring(B,p,r=24.):
    D=dreiecke(B,'seiten_serie',('lack',));q,n=y_auf(D,1,*SP);p.add(rev([(r-5,-3),(r,-3),(r+2.4,0),(r+2.4,1.4),(r,2.6),(r-4,2.6),(r-5,1.6)],40).xf(aim(n),q),'gummi');return q,n
@teil('buegel','yr_bue_pads',R_)
def _(B):
    """runde Kloetze auf einer Huelse, Schraube tief versenkt"""
    p=P();q,n=y_ring(B,p,22.);x=float(q[0]);y_huelse(p,x+5);p.add(rev(fillet([(8,x+3),(25,x+3),(28,x+8),(28,x+40),(22,x+52),(12,x+53),(11.6,x+32),(0,x+32)],[0,2,5,9,3,1,0,0],22),44).xf(AX,(0,*SP)),'plastik');p.add(rev([(6.6,x+32),(11.4,x+32),(11.4,x+34),(6.6,x+34)],24).xf(AX,(0,*SP)),'gefraest');p+=bolt(10,typ='inbus',washer=False).xf(AX,(x+34,*SP));B.an('frame',p.both())
@teil('buegel','yr_bue_slider',R_)
def _(B):
    """flacher laenglicher Schuetzer mit zwei versenkten Schrauben, liegt dicht vor der Verkleidung"""
    p=P();q,n=y_ring(B,p,20.);x=float(q[0]);y_huelse(p,x+5);M=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)@rotm((0,0,1),-14)
    p.add(ext(ccw(fillet([(-62,-15),(38,-22),(56,-8),(56,8),(38,22),(-62,15)],[14,12,8,8,12,14],20,True)),x+4,x+25,5.,k=3).xf(M,(0,*SP)),'plastik');p.add(ext(ccw(fillet([(-52,-9),(34,-13),(46,-5),(46,5),(34,13),(-52,9)],[8,7,4,4,7,8],16,True)),x+24,x+25.6,.6,k=1).xf(M,(0,*SP)),'kasten')
    for u in(0.,-36.):p.add(rev([(0,x+25.2),(8,x+25.2),(8.6,x+25.8),(8.6,x+26.4),(0,x+26.4)],20).xf(M,V3([0,*SP])+M@V3([u,0,0])),'gefraest');p+=bolt(6 if u else 8,typ='inbus',washer=False).xf(AX,V3([x+26.4,*SP])+M@V3([u,0,0]))
    B.an('frame',p.both())
# ================================================================ Helmschloss, Antenne
@teil('deko','yr_dek_schloss',R_)
def _(B):
    """Schloss links hinten unter der Sitzbank: Winkel, Zylinder mit Schluesselschlitz, gebogener Haken"""
    D=dreiecke(B,['frame','heck_serie'],('plastik','lack'));q,n=y_auf(D,-1,-640,815,0,8.);p=P();M=aim(n,(0,0,1));p.add(ext(rrect(34,40,7),-1,3.4,1.,k=1).xf(M,q),'kasten')
    for u in(-11,11):p+=bolt(5,typ='inbus').xf(M,q+M@V3([u,-13,3.4]))
    c=q+M@V3([0,7,0]);p.add(rev([(0,3),(13,3),(13.6,3.8),(13.6,22),(12.4,23.4),(9.6,23.4),(9.2,22.4),(0,22.4)],36).xf(M,c),'kasten');p.add(rev([(0,22.4),(8.6,22.4),(8.6,23.2),(0,23.4)],28).xf(M,c),'gefraest');p.add(ext(rrect(1.4,8,.4),22.6,23.7,.2,k=1).xf(M,c),'schwarz')
    p.add(tube(fillet([c+M@V3([-9,-4,13]),c+M@V3([-24,-6,13]),c+M@V3([-26,-30,13]),c+M@V3([4,-32,13]),c+M@V3([6,-15,13])],7,8),3.,12),'edelstahl');B.an('frame',p)
@teil('deko','dek_antenne',R_,bau='yr')
def _(B):
    """Gummifuss oben auf dem Heck, hinter dem Sitz"""
    y=-856.;D=dreiecke(B,['frame'],('plastik',));o=circle(15,36);h=np.array([strahl(D,(q[0],y+q[1],1200.),(0,0,-1))[2] for q in o]);m=h.max()+3.;r=[np.c_[o*f,g]+V3([0,y,0]) for f,g in((1.,h-1.5),(1.,np.full(36,m-1.)),(.95,np.full(36,m)),(.05,np.full(36,m)))]
    p=P((aussen(loft(np.stack(r),True,(False,True))),'gummi',None));B.an('frame',p);B.mk('anb_deko','frame',(0,y,m+5.7))
# ================================================================ Gepaeck: Traegerplatte ueber dem Soziussitz, vier Huelsen im Heck
GH=36.
def y_traeger(B,p,breit=96.):
    o=ccw(fillet([(-46,-868),(46,-868),(breit/2+14,-800),(breit/2+8,-640),(-breit/2-8,-640),(-breit/2-14,-800)],[18,18,30,16,16,30],16,True));p.add(ext(o,980+GH,986+GH,1.2,[rrect(26,90,9,c=(-24,-770)),rrect(26,90,9,c=(24,-770)),rrect(60,20,8,c=(0,-676))],k=2),'kasten');D=dreiecke(B,['frame','heck_serie','sitzbank__stock'],('plastik','lack','sitz'))
    for x,y in((-30,-846),(30,-846),(-44,-662),(44,-662)):z=float(strahl(D,(x,y,1300),(0,0,-1))[2]);p.add(rev([(0,z-4),(9,z-4),(9,982+GH),(0,982+GH)],20).xf(t=(x,y,0)),'gefraest');p+=bolt(6,typ='inbus').xf(aim((0,0,1)),(x,y,986+GH))
class Heb:
    """nimmt einen Bau der Beta und stellt ihn auf unseren Traeger"""
    def __init__(s,B,dz):s.B,s.dz=B,dz
    def an(s,k,p,n=''):s.B.an(k,p.xf(t=(0,0,s.dz)),n)
    def __getattr__(s,k):return getattr(s.B,k)
def y_gepaeck(i,dz):
    def f(B):
        p=P();y_traeger(B,p,96. if i=='gep_koffer' else 104.);alt=BTB.hecktraeger;BTB.hecktraeger=lambda *a,**k:None
        try:next(t for t in TEILE.values() if t['id']==i and 'beta' in t['mopeds'])['f'](Heb(B,dz))
        finally:BTB.hecktraeger=alt
        B.an('frame',p,'__traeger')
    return f
teil('gepaeck','gep_koffer',R_,bau='yr')(y_gepaeck('gep_koffer',GH))
teil('gepaeck','gep_box',R_,bau='yr',farbe=['#d8541c',0.,.75])(y_gepaeck('gep_box',GH-28.))
teil('gepaeck','ni_gep_tank',R_,bau='yr')(lambda B:TEILE['ni_gep_tank']['f'](B))
teil('staender','ni_sta_rollen',R_,bau='yr',farbe=['#b01216',.75,.28],mit=['kickstand'])(lambda B:TEILE['ni_sta_rollen']['f'](B))
