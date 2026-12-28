#!/usr/bin/env python3
"""Fantic Caballero 125 Motard: Kleid (Maske mit Lampe, Kotflügel, Spoiler, Tank, Bank, Seitenteile, Heck, Hecktasche, Rücklicht, Handschützer, Blinker, Kennzeichenhalter).
Maße mm, Baulage = ausgefedert, alle Punkte aus moped_fantic_mass. Schnittstelle für moped_fantic: RAHMEN, LENKER, knoten(B), MARKEN.
Der Lackshader zeigt Dekor nur, wo die lokale x-Achse des Knotens zur Fläche passt: Maske, Handschützer, Bankoberseite und Tank haben darum eigene, gedrehte Knoten."""
from moped_lib import *
import moped_fantic_mass as m
import moped_teile_lib as T
from moped_teile_lib import haut,flaeche,YZ,ring
from moped_technik import zug
from scipy.interpolate import RBFInterpolator,PchipInterpolator
U=m.UMRISS;D=m.DEKOR;BW,BH,PX=m.BW,m.BH,m.PX;M1=V3([-1,1,1.])
FU=V3([0,-math.sin(rad(m.LENKWINKEL)),math.cos(rad(m.LENKWINKEL))]);FF=V3([0,FU[2],-FU[1]]);FR=np.stack([V3([1.,0,0]),FF,FU],1)
sst=lambda a,b,x:(lambda t:t*t*(3-2*t))(np.clip((np.asarray(x,float)-a)/(b-a),0,1))
def achse(n,u=(0,0,1)):
    """Knotendrehung mit lokaler x-Achse n"""
    x=unit(n);z=np.asarray(u,float);z=unit(z-x*(x@z));return np.stack([x,np.cross(z,x),z],1)
def dp3(w,tol):
    """Stützpunkte ausdünnen (Douglas-Peucker im Raum)"""
    k=np.zeros(len(w),bool);k[[0,-1]]=True;S=[(0,len(w)-1)]
    while S:
        a,b=S.pop()
        if b-a<2:continue
        d=w[b]-w[a];q=w[a+1:b]-w[a];t=np.clip(q@d/max(d@d,1e-9),0,1);e=np.linalg.norm(q-t[:,None]*d,axis=1);j=int(e.argmax())
        if e[j]>tol:k[a+1+j]=True;S+=[(a,a+1+j),(a+1+j,b)]
    return w[k]
def _innen(fl,fn,du,dv,t,r,weg,n,V):
    """Innenhaut mit eigenem, gröberem Netz"""
    g=haut(fl.simplify(.35),fn,du*1.8,dv*1.8,t,'lack','lack',weg,rand=False).it[0][0];W,iv=np.unique(np.round(g.V,3),axis=0,return_inverse=True);T_=iv.reshape(-1)[g.T];q=W[T_];w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);m_=np.zeros_like(W);[np.add.at(m_,T_[:,i],w) for i in range(3)];m_/=np.linalg.norm(m_,axis=1,keepdims=True)+1e-9
    k=np.linalg.norm(W[:,None]-V[None],axis=2).argmin(1);m_*=np.sign(np.einsum('ij,ij->i',m_,n[k]))[:,None];return Geo(W-m_*(t*.5+r*.6),T_[:,::-1])
def haut2(fl,fn,du,dv,t,aussen,innen,weg,uv=None,kante=None,rk=None,ohne=(),knick=()):
    """Schale mit Dicke t: Außenhaut (Bildlage uv), Innenhaut mit demselben Netz, runder Rand, der der Kante im Raum folgt; ohne = Löcher, deren Rand ein Kragen verdeckt (Mitten); knick = Linien, an denen die Außenhaut scharf geteilt wird"""
    r=rk or t*.617+.28;fl=fl.simplify(.10);L_=[fl] if fl.geom_type=='Polygon' else list(fl.geoms)
    for k_ in knick:
        from shapely.ops import split
        L_=[q for l in L_ for q in split(l,k_).geoms if q.geom_type=='Polygon']
    g=join([haut(q,fn,du,dv,t,aussen,innen,weg,rand=False).it[0][0] for q in L_]);_,ein,iv=np.unique(np.round(g.V,3),axis=0,return_index=True,return_inverse=True);iv=iv.reshape(-1);T_=iv[g.T];V=g.V[ein];q=V[T_]
    n=np.zeros_like(V);w=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);[np.add.at(n,T_[:,i],w) for i in range(3)];n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;p=P((g,aussen,dict(b=None,uv2=uv) if uv else None),(_innen(fl,fn,du,dv,t,r,weg,n,V),innen,None))
    for l in[k for q in([fl] if fl.geom_type=='Polygon' else fl.geoms) for k in[q.exterior,*[i for i in q.interiors if not any(abs(i.centroid.x-a)+abs(i.centroid.y-b)<6 for a,b in ohne)]]]:
        c=V3(l.coords);d=np.concatenate([a+(b-a)*np.linspace(0,1,max(1,math.ceil(max(abs(b[0]-a[0])/min(du,13),abs(b[1]-a[1])/min(dv,11))*3)),endpoint=False)[:,None] for a,b in zip(c[:-1],c[1:])]);e=1e-3*du
        N=np.cross(fn(d[:,0]+e,d[:,1])-fn(d[:,0]-e,d[:,1]),fn(d[:,0],d[:,1]+e)-fn(d[:,0],d[:,1]-e));N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-12;w=fn(d[:,0],d[:,1]);k=np.linalg.norm(w[:,None]-V[None],axis=2).argmin(1);N*=np.sign(np.einsum('ij,ij->i',N,n[k]))[:,None]
        w=w-N*t*.5;h=len(w)//2;w=np.concatenate([dp3(w[:h+1],.6)[:-1],dp3(np.concatenate([w[h:],w[:1]]),.6)[:-1]]);p.add(sweep(w,circle(r,5),closed=True),kante or aussen)
    return p
def rbf(L,glatt=.6):
    L=V3(L,float);f=RBFInterpolator(L[:,:2],L[:,2],kernel='thin_plate_spline',smoothing=glatt,degree=1);return lambda y,z:f(np.stack([np.asarray(y,float).ravel(),np.asarray(z,float).ravel()],1))
def rund(pts,r,step=14):return fillet([V3(p,float) for p in pts],r,step,True)
def nrm(fn,u,v,weg,e=.5):
    """Ort und Außennormale einer Fläche"""
    f=lambda a,b:fn(V3([float(a)]),V3([float(b)]))[0];o=f(u,v);n=unit(np.cross(f(u+e,v)-f(u-e,v),f(u,v+e)-f(u,v-e)));return o,n*np.sign(n@(o-V3(weg,float)))
def abst(y,z,Q):
    """Abstand zu einem Linienzug"""
    P_=np.stack([np.asarray(y,float),np.asarray(z,float)],1);r=np.full(len(P_),1e9)
    for a,b in zip(Q[:-1],Q[1:]):
        a=V3(a,float);d=V3(b,float)-a;t=np.clip((P_-a)@d/(d@d),0,1);r=np.minimum(r,np.linalg.norm(P_-a-t[:,None]*d,axis=1))
    return r
def yz(k):return [(q[1],q[2]) for q in k]
def grid_(Q,innen,mat='lack',uv=None,**k):
    """Punktgitter -> P, Vorderseite zeigt vom Punkt innen weg"""
    g=grid(Q,**k);q=g.V[g.T];n=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);g=g if np.sum(n*(q.mean(1)-V3(innen,float)))>0 else g.flip();return P((g,mat,dict(b=None,uv2=uv) if uv else None))
def senke(o,n,r=8.,t=5.,m_='lack',schr=6):
    """versenkte Schraube: Kragen, Topf, Inbusschraube"""
    p=P();R=aim(n);p.add(lathe([(r+2,-1),(r+1.4,.8),(r-.6,1.),(r-1.6,.2),(r-1.6,-t)],14,.3).xf(R,o),m_);p.add(rev([(0,-t-.6),(r-.9,-t-.6),(r-.9,-1)],14).xf(R,o),'plastik');p.add(rev([(0,-t+.1),(r-1.5,-t+.1)][::-1],14).xf(R,o),'plastik');p+=bolt(schr,schr*1.8,schr*.6,typ='inbus',washer=False).xf(R,V3(o)-unit(n)*(t-.6));return p
# ================================================================ Tankspoiler: Schenkel hoch zum Tank, Band mit drei Löchern nach hinten, Spitze nach unten mit Rippen
SPO=[(222,415,811),(219,407,825),(205,377,852),(188,341,877),(148,286,905),(128,253,910),(121,240,911),(114,229,917),(109,225,926),(104,230,937),(99,222,948),(86,205,974),(81,202,986),(75,192,1001),(80,174,991),(86,155,969),(88,147,960),(95,156,948),(108,173,926)]+U['spoiler_aussen'][11:]          # oberer Zipfel aus beiden Fotos: bis an die Bankspitze, schräg geschnitten
SPR=[14,10,60,60,60,20,8,6,5,4,12,20,8,3,14,14,3,12,20]+[14,8,8,8,14,20,6,6,20,8,16,16,20,10,8,8,10,8,6,6,8,20,20,12,8]
ZKN=[(1006,163),(989,180),(969,193),(942,211),(917,230),(905,246)];_zk=lambda z:np.interp(z,[q[0] for q in ZKN[::-1]],[q[1] for q in ZKN[::-1]])   # Knick vorn am Zipfel: z, y
_lip=lambda y,z:.55*np.clip(np.asarray(y,float)-_zk(z),0,40)*sst(906,926,z)
_sx=rbf([(y,z,x+float(_lip(y,z))) for x,y,z in SPO]+[(180,989,88),(193,969,97),(211,942,108)]+[(y,z,x) for k in('spoiler_blau_oben (Rand oben hinten -> vorn)','FANTIC Spoiler (Anfang unten, Anfang oben, Ende unten, Ende oben)','roter Balken (4 Ecken)') for x,y,z in D[k]]+[(y,z,x+2) for x,y,z in U['spoiler_loecher_mitte']+U['spoiler_schrauben']],6.)
_vk=[(q[1],q[2]) for q in SPO[-1:]+SPO[:6]];_uk=[(q[1],q[2]) for q in SPO[-7:-1]];_bo=V3(yz(D['spoiler_blau_oben (Rand oben hinten -> vorn)']))
def f_spoiler(y,z):
    y=np.asarray(y,float);z=np.asarray(z,float);x=_sx(y,z);b=np.interp(y,_bo[:,0],_bo[:,1]);x=x-_lip(y,z)+1.6*(1-sst(-2.5,2.5,z-b))-8*np.clip(1-abst(y,z,_vk)/13,0,1)**1.6-5*np.clip(1-abst(y,z,_uk)/9,0,1)**2;return np.stack([x,y,z],1)
SPL=[(88,834,30.5,16.8),(161.5,828.4,24.5,16),(226.5,823,20.5,13)]                         # Löcher: liegende Ovale (y, z, halbe Länge, halbe Höhe)
oval=lambda q,d,n:(lambda a:np.stack([q[0]+(q[2]+d)*np.cos(a),q[1]+(q[3]+d)*np.sin(a)-.09*(q[2]+d)*np.cos(a)],1))(np.linspace(0,2*np.pi,n,endpoint=False))
def spoiler():
    from shapely.geometry import LineString;F=flaeche(rund(yz(SPO),SPR[:len(SPO)]),[oval(q,0,24)[::-1] for q in SPL]+[circle(7.4,18,q[1:])[::-1] for q in U['spoiler_schrauben']])
    p=haut2(F,f_spoiler,15,14,3.4,'lack','dekorw',(0,150,830),m.uv_seite,knick=[LineString([(b,a) for a,b in ZKN[:-1]])],rk=2.5,ohne=[q[:2] for q in SPL]+[q[1:] for q in U['spoiler_schrauben']]);W=(0,150,800)
    for q in SPL:                                                                        # erhabener weißer Kragen, nach innen gezogen
        Q=[]
        for dr,h in((-1.0,-13),(-3.2,-13),(-2.6,.6),(-1.0,2.7),(2.2,2.3),(3.6,-.6),(-1.0,-13)):
            w=f_spoiler(*oval(q,dr,24).T);Q.append(w+[h,0,0])
        p+=grid_(np.stack(Q),(0,q[0],q[1]),cv=True)
    for _,y,z in U['spoiler_schrauben']:o,n=nrm(f_spoiler,y,z,W);p+=senke(o,n,8.5)
    for r_ in RIP:
        a,b=[*LineString(r_).intersection(F.buffer(-3.2)).coords];q=V3(a)*(1-np.linspace(0,1,7)[:,None])+V3(b)*np.linspace(0,1,7)[:,None];p.add(sweep(f_spoiler(q[:,0],q[:,1])+[.9,0,0],rrect(4.2,4.6,1.6,30),up=(1,0,0)),'lack')
    return p.both()
RIP=[((246,711.5),(287,702)),((283,743),(332,730.5)),((316,769.5),(367,756.5))]                   # weiße Rippen quer über die Balken bis zur Unterkante
# ================================================================ Tank: gelblicher, durchscheinender Kunststoff; Bildlage in einem eigenen Farbfeld des Dekorbogens
TX,TY,TP=3340,2000,1.9                                                                 # Farbfeld Tank: y 310..-70, z 1045..880 -> 722 x 340
def uv_tank(V,N=None):return np.stack([(TX+(310-V[:,1])*TP)/BW,(TY+(1045-np.clip(V[:,2],870,1045))*TP)/BH],1)
def _tankhaut():
    Y=[-60,-20,20,55,95,130,150,168,200,238,262,276,284];zo=[806,834,866,892,934,970,991,1006,1011,1013,1012,1008,1000];zu=[792,812,834,856,876,895,911,923,943,966,982,990,1000];wu=[60,66,72,78,83,85,85,84,81,75,67,58,42];wo=[52,58,62,64,64,63,62,61,61,60,56,48,34];R=[]
    for y,a,b,u,o in zip(Y,zo,zu,wu,wo):
        h=a-b;c=fillet([(0,b),(u-14,b),(u,b+h*.22),(u,b+h*.50),((u+o)/2+2,b+h*.80),(o,a-3),(0,a)],[0,14,12,30,30,min(16,h*.25),0],12);R.append(resample(np.concatenate([c,[c[-1]]]) if 0 else c,25))
    R=[np.stack([c[:,0],np.full(25,float(y)),c[:,1]],1) for y,c in zip(Y,R)];t=np.linspace(0,1,len(Y));Q=PchipInterpolator(t,V3(R),axis=0)(np.linspace(0,1,29));return Q
def tank_halb(s):
    """eine Tankhälfte mit Stirn; s = -1 links"""
    Q=_tankhaut();p=grid_(Q,(0,120,900),'lack',uv_tank);e=Q[-1];q=np.stack([e,e*[.55,1,1]+[0,5.5,0]+(e.mean(0)*[0,0,1]-e*[0,0,1])*.45*[0,0,1],np.repeat((e.mean(0)*[0,1,1]+[0,7,0])[None],25,0)]);p+=grid_(q,(0,120,980),'lack',uv_tank);return p if s>0 else P(*[(g.mir(),k,b) for g,k,b in p.it])
def tankteile():
    """Deckel mit Griffmulden, Schlauch zum Lenkkopf, Halteband"""
    p=P();M=aim((0,-.02,1));o=V3([0,207,1015]);a=np.arange(96)*2*np.pi/96;rl=np.where(np.arange(96)%8<5,1.,.90)
    Q=[np.stack([r*k*np.cos(a),r*k*np.sin(a),np.full(96,h)],1) for r,h,k in((34,-2,1),(34,4,1),(37,5,rl),(38,7,rl),(38,19,rl),(36.5,22.5,rl),(30,25,1),(24,25.6,1),(0,26,1))];g=grid(np.stack(Q),False,True).flip();p.add(g.xf(M,o),'plastik');p.add(rev([(42,-3),(42,2.4),(40,4),(33,4)],36).xf(M,o),'plastik')
    p.add(rev([(6,24),(6,30),(4.6,31.5),(3,31.5),(3,38)],14).xf(M,o),'plastik');p+=zug([o+[0,0,33],o+[0,3,50],V3([4,232,1078]),V3([10,268,1088]),V3([12,300,1070]),V3([10,312,1030])],3.,30,'dekorw',False);return p
# ================================================================ Bank: Seiten blau, Oberseite schwarz mit silbernem Rautenmuster (Bildfeld im Dekorbogen), schwarzer Keder
BX,BY,BP=1580,2812,2.55                                                                   # Bildfeld Bank: Länge 180..-600, halbe Breite 0..100 mm
def uv_bank(V,N=None):return np.stack([(BX+(180-V[:,1])*BP)/BW,(BY+np.minimum(np.abs(V[:,0])+.5*np.clip(zmit(np.clip(V[:,1],-590,NY))-V[:,2],0,100),131)*.76*BP)/BH],1)   # quer = Weg über die runde Kante
_om=V3(U['sitz_oberkante_mitte_x0']);_om=_om[np.argsort(_om[:,1])];NY=179                                                                                  # Nasenspitze der Bank liegt auf dem Tank
zmit=PchipInterpolator(np.r_[-592,_om[:,1][1:]],np.r_[949,_om[:,2][1:]])
zmit=PchipInterpolator([-590,-571,-521,-403,-334,-248,-174,-128,-82,-48,9,67,138,160,NY],[950,962,962,950,936,923,916,913,917,927,950,978,1012,1015,1009])
znah=PchipInterpolator([-590,-548,-505,-434,-381,-321,-242,-168,-96,-26,7,39,70,105,140,160,NY],[940,926,906,897,899,898,894,889,881,872,868,866,900,940,979,997,1004])   # Naht aus beiden Fotos: rund 20 mm unter der Kante
wnah=PchipInterpolator([-590,-575,-540,-480,-380,-250,-120,0,39,90,140,162,NY],[62,82,93,98,100,99,96,92,90,82,71,63,46])
_uk2=V3(U['sitz_unterkante']);_uk2=_uk2[np.argsort(_uk2[:,1])];zunt=lambda y:np.interp(y,_uk2[:,1],_uk2[:,2]);wunt=lambda y:np.interp(y,[-549,-483,-395,-280,-138,-51,39],[95,103,109,108,104,100,87])
_a0=lambda y:np.interp(y,[-590,-540,-30,60,163],[.1,.26,.26,.1,.05]);_ae=lambda y:np.interp(y,[-590,-540,-30,60,163],[1.6,2.3,2.3,1.5,1.45])   # Gewebe reicht bis zur Naht, darum nirgends steiler als rund 60 Grad
def _oben(y,v,dz=0.):
    """Bankoberseite: v = -1..1 quer, zum Rand hin rund abfallend"""
    a=np.abs(v);w=wnah(y);h=zmit(y)-znah(y);return np.stack([v*w,y,znah(y)+h*(1-np.clip((a-_a0(y))/(1-_a0(y)),0,1)**_ae(y))+dz],-1)
VR=.985                                                                                 # bis hier Bildfeld, außen glattes schwarzes Kunstleder
def _bankgitter(v):y=np.concatenate([np.linspace(-590,-560,6)[:-1],np.linspace(-560,20,38)[:-1],np.linspace(20,NY,17)]);Y,W=np.meshgrid(y,v,indexing='ij');return _oben(Y,W)
def bank_oben():
    p=grid_(_bankgitter(VR*np.sin(np.linspace(-1,1,23)*np.pi/2)),(0,-200,800),'lack',uv_bank);g,m_,b=p.it[0];p.it[0]=(g,m_,dict(b,abrieb=.95,oel=.22));return p   # abrieb/oel: im Spiel seidenmatt statt Lackglanz
def bank():
    """blaue Seiten, Keder, schwarze Kante vorn und hinten, Boden"""
    p=P();y=np.linspace(-506,39,46);a=np.stack([wnah(y),y,znah(y)],1);zb=np.minimum(zunt(y),znah(y)-1.5);b=np.stack([wunt(y),y,zb],1);t=np.linspace(0,1,9);h=(a-b)[:,2]
    for s in(1,-1):
        Q=np.stack([(a*(1-k)+b*k+np.stack([np.clip(h/60,0,1)*9*math.sin(math.pi*k**.8),0*y,0*y],1))*[s,1,1] for k in t],1);p+=grid_(Q,(0,-200,850),'sitz');B=np.stack([b,b*[.94,1,1]-[0,0,3],b*[.5,1,1]-[0,0,3],b*[0,1,1]-[0,0,3]],1)*[s,1,1];p+=grid_(B,(0,-200,950),'plastik')
        yk=np.linspace(-589,NY,43);k=np.stack([s*(wnah(yk)+.7),yk,znah(yk)-.6],1);p.add(tube(k,2.0,5),'naht');p.add(tube(np.stack([s*(wnah(yk)*.965),yk,_oben(yk,np.full(43,.965))[:,2]+.5],1)[::2],.8,4,exakt=False),'naht')
        # schwarzer Rand unter der Nase bis auf den Tank, hinten bis aufs Heck
        for y0,y1,tief in((39,NY,13),(-590,-506,22)):yk=np.linspace(y0,y1,16);k=np.stack([wnah(yk),yk,znah(yk)],1);p+=grid_(np.stack([k,k+[1.5,0,-tief*.5],k+[-2,0,-tief]],1)*[s,1,1],(0,(y0+y1)/2,znah((y0+y1)/2)-30),'plastik')
    for s in(1,-1):p+=grid_(_bankgitter(s*(VR+(1-VR)*np.linspace(0,1,3))),(0,-200,850),'gummi')
    v=np.linspace(-1,1,13)
    for y0,d,q in((NY,1,16),(-590,-1,20)):e=_oben(np.full(13,float(y0)),v);u=e*[1,1,0]+[0,0,float(znah(y0))-q];p+=grid_(np.stack([e,(e+u)/2+[0,3*d,0],u]),(0,y0-20*d,float(znah(y0))),'plastik')
    return p
# ================================================================ Seitenteil und Heck
ZS=lambda y:-20*sst(740,925,-np.asarray(y,float))                                       # am Fahrzeug hängt das Heck hinten 20 mm tiefer als im Prospekt (beide Fotos)
HA=[(x,y,z+float(ZS(y))) for x,y,z in U['heck_aussen']];_i=[i for i,q in enumerate(HA) if -700<q[1]<-680 or q[1]<-700 and q[2]<966];HA=HA[:_i[0]]+[(97,-682,925),(95,-711,932),(90,-747,938),(85,-800,944),(80,-862,950),(76,-908,956),(75,-938,962),(75,-943,966)]+HA[_i[-1]+1:]
_hx=rbf([(y,z,x) for x,y,z in HA]+[(-504,871,122),(-400,800,120),(-560,890,115),(-300,785,111)],5.)
def f_heck(y,z):y=np.asarray(y,float).ravel();return np.stack([_hx(y,z)-20*np.clip((-903-y)/40,0,1.2)**2,y,np.asarray(z,float).ravel()],1)
NA=((-547,953),(-657,889))                                                               # Trennfuge Seitenteil / Heckteil
def seitenteile():
    from shapely.geometry import Polygon
    k=U['heck_loch'][0];o=rund(yz(HA),[8,10,14,14,30,20,16,20,20,6]+[6,14,30,30,30,20,6,2]+[6,30,20,20,30,30,20]);F=flaeche(o);c=[NA[0],NA[1]];v=F.intersection(Polygon([(-546,960),(-656,888),(-700,860),(-700,600),(0,600),(0,1100),(-546,1100)]));h=F.intersection(Polygon([(-549,955),(-549,1100),(-800,1100),(-800,860),(-661,888)]))
    v=v.buffer(-2,quad_segs=4).buffer(2,quad_segs=4);h=max(h.geoms,key=lambda q:q.area) if h.geom_type!='Polygon' else h;v=max(v.geoms,key=lambda q:q.area) if v.geom_type!='Polygon' else v
    v=v.difference(flaeche(circle(13,24,(k[1],k[2])))).difference(flaeche(circle(7.4,18,(-204,772))))
    p=haut2(v,f_heck,20,20,3.,'lack','dekorw',(0,-400,820),m.uv_seite,ohne=[(k[1],k[2]),(-204,772)])+haut2(h,f_heck,16,9,3.,'lack','dekorw',(0,-800,950),m.uv_seite);W=(0,-400,820)
    a=np.linspace(0,2*np.pi,28,endpoint=False);Q=[f_heck(k[1]+r*np.cos(a),k[2]+r*np.sin(a))+[d,0,0] for r,d in((12,-14),(9.5,-14),(10,-1),(11.4,2.),(13.4,2.6),(15.6,1.2),(16.2,-.8),(12,-14))];p+=grid_(np.stack(Q),(0,k[1],k[2]),cv=True);g=rev([(9.8,-13.6),(0,-13.6)],20).xf(aim((1,0,0)),f_heck(V3([k[1]]),V3([k[2]]))[0]);p.add(g,'plastik');p.add(g.flip(),'plastik')
    o,n=nrm(f_heck,-204,772,W);p+=senke(o,n,8.5);return p.both()
def dreieck():
    """weiße Dreieckplatte unter dem Seitenteil: fünf runde Prägungen, unten eine Schraube"""
    p=P();o=rund(yz(U['dreieckplatte'])+[(-409,732),(-217,752)],[4,14,14,8,8,14,10,4,4]);p.add(T.platte(o,3.2,116.4,1.0),'lack')
    for x,y,z in U['dreieck_praegungen'][:-1]:p.add(rev([(10.8,-.3),(10.3,1.3),(9.,1.95),(7.5,1.9),(6.8,1.45),(0,1.45)],16).xf(aim((1,0,0)),(118,y,z)),'lack')
    x,y,z=U['dreieck_praegungen'][-1];p+=senke((118.2,y,z),(1,0,0),7.6,2.6);return p.both()
_hz0=PchipInterpolator([-963,-943,-926,-775,-595,-545],[986,988,989.5,979,967.5,952.5]);_hu0=PchipInterpolator([-963,-940,-908,-862,-806,-747,-690,-600],[983,981,975.5,964.5,950.5,938.5,929,915]);_hz=lambda y:_hz0(y)+ZS(y);_hu=lambda y:_hu0(y)+ZS(y)
_hy=np.linspace(-915,-546,24);_hb=PchipInterpolator(_hy,f_heck(np.maximum(_hy,-900),_hz(_hy)-7)[:,0])
def _hw(y):y=np.asarray(y,float);return _hb(np.maximum(y,-915))-40*(1-np.sqrt(np.clip(1-(np.clip(-915-y,0,48)/48.)**2,0,1)))
def heck():
    """Heckoberseite weiß; hinten ein flaches Blatt mit rundem Ende und umlaufendem Rand, Unterseite schwarz"""
    y=np.concatenate([[-961.5,-958,-953,-945,-934,-920],np.linspace(-905,-546,20)]);v=V3([-1,-.95,-.86,-.6,-.3,0,.3,.6,.86,.95,1]);Y,W=np.meshgrid(y,v,indexing='ij');a=np.abs(W);p=grid_(np.stack([W*(_hw(Y)-2.2),Y,_hz(Y)-4.5*(1-a**5)*sst(-955,-890,Y)],2),(0,-800,900),'lack')
    p+=grid_(np.stack([W*(_hw(Y)-3),Y,_hu(Y)+1.5*np.clip((_hz(Y)-_hu(Y))/9.,.3,1)+0*W],2),(0,-800,1100),'plastik')
    for s in(1,-1):yy,ww=np.meshgrid(np.linspace(-640,-535,7),s*V3([.80,.9,1.]),indexing='ij');p+=grid_(np.stack([ww*(_hw(yy)-3),yy,_hu(yy)+3.5],2),(0,-590,600),'plastik')   # Oberseite des Bodens im Spalt neben der Bank
    q=np.linspace(-799,-915,8);w=-915-48*np.sin(np.linspace(0,1,9)[1:]*np.pi/2);k=np.concatenate([np.stack([_hw(q),q],1),np.stack([_hw(w),w],1)]);k=np.concatenate([k,(k*[-1,1])[::-1]]);n=np.gradient(k,axis=0);n=np.stack([-n[:,1],n[:,0]],1);n/=np.linalg.norm(n,axis=1,keepdims=True);n*=np.sign(n[:1,:1]);zo,zu=_hz(k[:,1]),_hu(k[:,1]);kd=np.clip((zo-zu)/9.,.3,1)
    R=[np.concatenate([k-n*(e+.6*sst(-835,-800,k[:,1:])),(zo+(zu-zo)*f+g*kd)[:,None]],1) for e,f,g in((2.7,0,-.1),(.7,0,-.5),(.1,0,-2.2),(0,.45,0),(.3,1,1.5),(1.3,1,0),(3.4,1,.3),(3.6,1,2.))];p+=grid_(np.stack(R),(0,-850,960),'lack')
    for x in(-34,34):y=np.linspace(-915,-690,12);p.add(sweep(np.stack([np.full(12,x),y,_hz(y)-5.],1),rrect(5,2.6,1,30),up=(0,0,1)),'lack')
    return p
def radlauf():
    """schwarzer Innenkotflügel vor und über dem Hinterrad"""
    c=spline([(-374,470),(-381,560),(-400,650),(-438,735),(-496,806),(-570,860),(-660,893),(-760,912),(-870,924)],26);w=np.interp(np.linspace(0,1,26),[0,.3,.7,1],[62,70,74,60]);v=np.linspace(-1,1,9);N=np.gradient(c,axis=0);N=np.stack([-N[:,1],N[:,0]],1);N/=np.linalg.norm(N,axis=1,keepdims=True);N*=np.sign(N[:,1:]*1+1e-9)
    Q=np.stack([np.stack([v*b,q[0]-n[0]*14*np.abs(v)**4,q[1]-n[1]*14*np.abs(v)**4],1) for q,b,n in zip(c,w,N)]);return T.schale(Q,3.,'plastik','plastik',(0,-697,307))
KU=unit((0,.626,.78));KN_=np.cross([1.,0,0],KU);KR=np.stack([V3([1.,0,0]),KU,KN_],1);KO=V3([0,-925,849])  # Ebene des Kennzeichens, 39 Grad geneigt (beide Fotos)
def halter():
    """schwarzer Kennzeichenhalter: schräges Trapez mit großem Fenster und Fuß unten, davor die Trägerplatte"""
    p=P();o=rund([(-50,116),(50,116),(60,62),(33,-86),(48,-90),(48,-117),(-48,-117),(-48,-90),(-33,-86),(-60,62)],[8,8,20,8,4,6,6,4,8,20]);f=rund([(-29,-79),(29,-79),(20,-97),(-20,-97)],[4,4,7,7]);p.add(ext(o,-7,-2,1.6,[f],k=2).xf(KR,KO),'plastik');V=rund([(-42,104),(42,104),(50,62),(27,-70),(-27,-70),(-50,62)],[8,8,20,8,8,20]);p.add(ext(V,-10,-6.5,1.,k=1).xf(KR,KO),'plastik')
    for q in(o*.965,f*1.06-[0,-5]):p.add(sweep(np.concatenate([q[::2],np.full((len(q[::2]),1),-9.)],1)@KR.T+KO,rrect(3,5,.9,90),closed=True,up=KN_),'plastik')
    p.add(ext(rrect(222,126,9),-1.6,1.4,1.0,k=1).xf(KR,KO),'kasten');p.add(ext(rrect(80,118,4),-2.0,-1.5,.2,k=1).xf(KR,KO),'alu')
    a=KO+KR@V3([0,112,-4]);p.add(ext(rrect(100,84,10),-9,9,2,k=1).xf(aim((0,0,1)),(0,-884,934)),'plastik')
    # schwarzer Kunststoff zwischen Träger, Heckunterseite und Seitenteil
    H=lambda u,v:KO+KR@V3([u,v,-6.]);L=[(H(50,114),(76,-880,951),(92,-790,944),(97,-700,934)),(H(57,86),(77,-862,934),(97,-770,925),(103,-684,912)),(H(60,58),(78,-846,912),(98,-752,900),(106,-664,886)),(H(50,10),(68,-836,880),(90,-742,866),(103,-640,862)),(H(40,-46),(58,-840,850),(78,-752,836),(96,-650,836)),(H(33,-84),(50,-852,826),(64,-770,812),(80,-672,812))]
    for s in(1,-1):p+=T.schale(T.netz(V3(L)*[s,1,1],15,11),2.6,'plastik','plastik',(0,-760,880))
    c=T.netz(V3([[(-q[2][0],*q[2][1:]),(0,q[2][1]-8,q[2][2]+(4 if i<4 else -2)),q[2]] for i,q in enumerate(L)][3:]),5,7);p+=T.schale(c,2.4,'plastik','plastik',(0,-700,900))
    for x in(-40,40):p+=bolt(5,9,2.6,typ='inbus').xf(KR,KO+KR@V3([x,-103,-2]));p+=bolt(5,9,2.6,typ='inbus').xf(KR,KO+KR@V3([x*2.3,0,1.2]))
    return p
def ruecklicht():
    """flaches LED-Rücklicht unter der Heckkante"""
    p=P();n=unit((0,-1,-.18));R=aim(n);o=rund([(-52,-8),(52,-8),(60,1),(54,9),(-54,9),(-60,1)],5,20);t=V3([0,-926,937]);p.add(ext(o*1.05,-30,1,1.4,k=1).xf(R,t),'plastik');p.add(ext(o,1,11,3.,k=2).xf(R,t),'licht_hinten')
    for i in range(9):p.add(ext(rrect(2,13,.8),10.4,11.8,.5,k=1).xf(R,t+V3([-44+i*11,0,0])),'licht_hinten',.5)
    return p
@cached
def _tasche(oben):
    f=lambda x,y,z,a,b,c,r:s_box(x,y,z,a,b,r)
    if oben:return sdf_geo(lambda x,y,z:s_box(x,y,z,(0,0,0),(60,96,15),13)-2.5*np.sin(x/21.+1)*np.sin(y/27.)-1.5*np.sin(y/11.+x/17.),(-72,-110,-24),(72,110,24),4.,tris=1000)
    return sdf_geo(lambda x,y,z:s_box(x,y,z,(0,0,0),(64,113,24),17)-3*np.sin(x/19.)*np.sin(y/23.+.6)-1.6*np.sin(y/12.-x/15.),(-80,-128,-36),(80,128,36),4.4,tris=1400)
def tasche():
    """kleine schwarze Hecktasche: Hauptfach, flaches Deckelfach, Reißverschluss, zwei Riemen"""
    p=P();R=rotm((1,0,0),-6.);o=V3([0,-711,1001]);l=lambda q:V3(q)@R.T+o;p.add(_tasche(False).xf(R,o),'gummi');p.add(_tasche(True).xf(R,l([0,-14,34])),'kasten')
    a=rrect(133,231,18,30);p.add(sweep(l(np.concatenate([a,np.full((len(a),1),13.)],1)),rrect(3,5,1,45),closed=True),'naht');a=rrect(122,194,14,30)+[0,-14];p.add(sweep(l(np.concatenate([a,np.full((len(a),1),36.)],1)),rrect(2.4,4,1,45),closed=True),'schwarz')
    for y in(-62,52):
        w=V3([(-69,y,-27),(-68,y,12),(-60,y,42),(-46,y,51),(0,y,52.5),(46,y,51),(60,y,42),(68,y,12),(69,y,-27)]);p.add(sweep(fillet(l(w),8,20),rrect(2.2,24,.8,45),up=R[:,1]),'plastik');p.add(ext(rrect(30,20,4),0,5,1.2,k=1).xf(R@aim((1,0,.05),(0,0,1)),l([68.6,y,0])),'plastik')
    p.add(tube([l([-60,60,46]),l([-52,68,49]),l([-44,60,47])],2.2,6),'plastik');return p
# ================================================================ Vorderer Kotflügel: hinter der Gabel schmal, dann S-Stufe zu breiten Seitenlappen; zwei nach vorn auslaufende Rippen
_ko=V3([(480,881),(502,882.6),(537,883.3),(581,880.8),(626,874),(660,866),(695,852.7),(731,834),(768,811),(799,787.5),(815.5,775.2)],float);_kc=spline(_ko,240);_kl=np.r_[0,np.cumsum(np.linalg.norm(np.diff(_kc,axis=0),axis=1))];KL=float(_kl[-1])
_kw=PchipInterpolator([0,25,76,134,170,190,206,223,238,257,291,322,345,KL],[84,82,79,81,81,83,89,92,91.5,85,69,53,43.5,38]);_kd=PchipInterpolator([0,25,76,134,170,190,206,223,238,257,291,322,345,KL],[60,56,47,38,34,33.5,35,36,34.5,31,25,20,16,13])
_kra=PchipInterpolator([0,40,90,140,200,260,290],[66,60,49.5,43.5,41,41.5,42]);_krb=PchipInterpolator([0,40,90,140,200,260,290],[36,34,29,27,29.5,37,41.5])     # Rippe: Außen- und Innenkante
_KA=V3([0,.16,.32,.50,.62,.81,.93,1]);_KH=V3([0,.012,.055,.17,.35,.72,.90,1]);_KV=V3([0,.03,.12,.30,.47,.72,.88,1])
def f_kot(s,v):
    """s = Weg von hinten nach vorn, v = -1..1 quer"""
    v=np.asarray(v,float);a=np.abs(v);s=np.asarray(s,float);s=np.clip(s-11.*a**2.4*sst(KL-70,KL,s),0,KL);c=np.stack([np.interp(s,_kl,_kc[:,0]),np.interp(s,_kl,_kc[:,1])],1);d=np.stack([np.interp(s+4,_kl,_kc[:,0])-np.interp(s-4,_kl,_kc[:,0]),np.interp(s+4,_kl,_kc[:,1])-np.interp(s-4,_kl,_kc[:,1])],1);d/=np.linalg.norm(d,axis=1,keepdims=True)+1e-9;n=np.stack([-d[:,1],d[:,0]],1)
    x=_kw(s)*a;t=sst(185,300,s);dr=_kd(s)*(np.interp(a,_KA,_KH)*(1-t)+np.interp(a,_KA,_KV)*t);dr=dr-5.2*sst(0,2.6,_kra(s)+1.3-x)*sst(0,2.6,x-_krb(s)+1.3)*sst(312,240,s)*sst(-2,14,s)
    q=c-n*dr[:,None];return np.stack([np.sign(v)*x,q[:,0],q[:,1]],1)
def kotfluegel():
    g=lambda s,v:f_kot(s,np.asarray(v)/100.);S_=np.r_[0,5,np.linspace(14,KL-14,36),KL-5,KL];R=[]
    for s in S_:
        w,a,b=float(_kw(s)),float(_kra(min(s,290))),float(_krb(min(s,290)));a=min(a,w*.84);b=min(b,a-4.5);h=np.r_[0,b*.55,b-1.4,b+1.4,(a+b)/2,a-1.4,a+1.4];h=np.r_[h,(a+1.4)+(w-a-1.4)*V3([.18,.38,.58,.78,.92,1.])];h=np.maximum.accumulate(h+np.arange(len(h))*1e-4)/w;h[-1]=1;h=np.r_[-h[::-1],h[1:]];R.append(f_kot(np.full(len(h),s),h))
    p=T.schale(V3(R),2.8,'lack','lack',(0,600,740))
    for x in(-28,28):
        for s in(24,66):o_,n=nrm(g,s,x/ _kw(s)*100*.80,(0,600,700));p+=bolt(6,12,3.2,typ='inbus').xf(aim(n),o_-n*.4)
    return p
def kotbolzen():
    """vier Böcke zwischen unterer Gabelbrücke und Kotflügel"""
    p=P()
    for x in(-28,28):
        for s in(24,66):q=f_kot(V3([s]),V3([x/_kw(s)*.80]))[0]-[0,0,3];p.add(tube([q,q+FU*(-18)],[8,9],14),'plastik')
    return p
# ================================================================ Lampenmaske: dünne Schale (Rand 10 mm), rotes Feld mit flacher Mulde, trapezförmige Klarglaslampe, lange Dreiecksöffnungen, Kinn mit zwei Schlitzen; dahinter zwei weiße Haltearme je Seite
_my=PchipInterpolator([870,891,919,949,974,984,1006,1039,1071,1102,1133,1159,1185],[523,524.5,526,526.5,524.5,521,510,494,476,453,430.5,409,387]);_mk=PchipInterpolator([870,905,941,975,1009,1052,1087,1139,1185],[.080,.084,.0975,.106,.0795,.077,.0757,.0616,.060])
def f_maske(x,z):
    x=np.asarray(x,float);z=np.asarray(z,float);zz=np.clip(z,870,1185);b=_mk(zz)*((x*x+30)**.65-9.12);return np.stack([x,_my(zz)-b,z],1)
MW=(0,300,1020);MN=unit((0,.93,.36));MR=achse(MN)
MU=[(0,1141),(28,1142),(76,1156),(97,1156),(109,1144),(133,1086),(156,1040),(154,1016),(135,1004),(120,998),(92,906),(80,892),(0,885)];MUR=[30,40,12,10,12,40,14,12,10,10,12,12,60]
GL=[(0,978),(61,978),(69,970),(56,919),(46,911),(0,910)];GLR=[0,13,13,14,12,0]              # Streuscheibe
SLI=[(114,995),(98,988),(85.5,960),(85,934),(91,946)];SLR=[3,5,14,2,14]                        # lange Dreiecksöffnung neben der Lampe
def _beid(o,r):n=len(o);i=[k for k in range(n) if abs(o[k][0])>1e-6];return list(o)+[(-o[k][0],o[k][1]) for k in i[::-1]],list(r)+[r[k] for k in i[::-1]]
def _um(o,r,st=12):a,b=_beid(o,r);return rund(a,b,st)
def maske():
    p=P();G=_um(GL,GLR,9);c=V3([0.,944]);H=(G-c)*[1.05,1.07]+c;o=_um(MU,MUR);F=flaeche(o,[H[::-1]]+[rund([(s*a,b) for a,b in SLI],SLR,12) for s in(1,-1)]+[rund([(s*13,893.8),(s*51,897),(s*69,904.5),(s*64,910.5),(s*13,901.8)],1.6,30) for s in(1,-1)])
    p+=haut2(F,f_maske,11,11,3.,'lack','plastik',MW,m.uv_maske,ohne=[(0,944)])
    # Rahmen um das Glas: Wulst, nach innen in die Tiefe gezogen
    w=lambda k,d:(lambda q:f_maske(q[:,0],q[:,1])+[0,d,0])((G-c)*k+c);L=[w(1.14,-2.),w(1.115,2.0),w(1.07,3.6),w(1.035,3.2),w(1.005,.6),w(.99,-8.)];p+=grid_(np.stack(L),f_maske(V3([0.]),V3([943.]))[0]-[0,60,0],'lack',cv=True)
    # schmaler umlaufender Rand, 10 mm tief
    q=resample(np.concatenate([o,o[:1]]),116)[:-1];t=np.roll(q,-1,0)-np.roll(q,1,0);n=np.stack([t[:,1],-t[:,0]],1);n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;n*=np.sign(np.sum(n*(q-[0,1010])));w=f_maske(q[:,0],q[:,1])-[0,1.4,0];f=lambda d,i:w-np.stack([n[:,0]*i,0*i+d+0*w[:,0],n[:,1]*i],1)
    p+=grid_(np.stack([f(0,0),f(4,.2),f(9,1.4)]),(0,400,1010),'lack',cv=True);g=grid_(np.stack([f(0,1.9),f(9,3.1)]),(0,400,1010),'plastik',cv=True).it[0][0];p.add(g.flip(),'plastik');p.add(sweep(f(9,2.2)[::2],circle(1.15,4),closed=True),'lack')
    for s in(1,-1):
        # Unterkante der oberen Schale und Fuge neben der Lampe
        q=spline([(s*150,1012),(s*122,1000.5),(s*98,990),(s*76,985)],12);p.add(sweep(f_maske(q[:,0],q[:,1])+np.stack([0*q[:,0],np.linspace(.9,-.4,12),0*q[:,0]],1),rrect(4.6,3.2,1.4,30),up=(0,1,0)),'lack')
        # Haltearme: oben zur oberen, unten zur unteren Gummischelle
        for x,oo,L in((119,[(384,1053),(375,1040),(380,1024),(396,1021),(446,1008),(458,1012),(456,1034),(442,1047),(412,1053)],[(393,1037,7.6)]),(104,[(410,958),(415,972),(432,977),(470,979),(482,970),(484,944),(466,935),(446,929),(428,930),(414,942)],[(430,948,7.8),(466,957,5.6)])):
            p.add(T.platte(rund(oo,[8,10,10,10,8,6,8,10,14] if x>110 else 9,20),3.4,s*x,1.1),'lack')
            for y,z,r in L:
                p.add(rev([(0,-2.6),(r,-2.6),(r+1.6,-1.6),(r+1.6,1.6),(r,2.6),(r*.62,2.6),(r*.55,.4),(0,.4)],18).xf(aim((s,0,0)),(s*x,y,z)),'plastik');p.add(rev([(0,.2),(r*.42,.2),(r*.42,1.2),(0,1.4)],6).xf(aim((s,0,0)),(s*x,y,z)),'stahl')
            y,z,r=L[0];p.add(tube([V3([s*(x-1),y,z]),V3([s*(x-14),y-10,z])],[r+1,r+2.5],14),'plastik')
        e=f_maske(V3([s*119.]),V3([1022.]))[0];p.add(tube([e-[s*2,6,0],e-[s*1,16,0]],[6,7],12),'plastik')
    for c in([(-22,428,950),(-46,408,986),(-52,392,1030),(-30,368,1078)],[(14,428,958),(30,404,992),(34,384,1036),(14,362,1080)]):p.add(tube(spline(c,12),3.4,7),'plastik')
    o,n=nrm(f_maske,0,898,MW);q=bolt(6,13,3,typ='inbus').xf(aim(n),o+n*.3)
    for g,m_,b in q.it:p.add(g,'plastik',b)
    return p
def lampe():
    """Klarglaslampe: glatter tiefer Spiegel, runde Lampenkappe, klare Scheibe, schwarzes Gehäuse hinten"""
    p=P();G=_um(GL,GLR,9);G=resample(np.concatenate([G,G[:1]]),73)[:-1];c=V3([0.,945.]);w=lambda k,d:(lambda q:f_maske(q[:,0],q[:,1])+[0,d,0])((G-c)*k+c);y0=float(f_maske(V3([0.]),V3([945.]))[0,1]);R=[w(1.,-3),w(.985,-12)]
    for k in np.linspace(1,0,10)[1:]:q=(G-c)*(.985*k)+c;b=y0-50+32*k**2;R.append(np.stack([q[:,0],b*(1-k**6)+(R[1][:,1]-2)*k**6,q[:,1]],1))
    p+=P((grid_(np.stack(R),(0,y0-140,945),'licht_vorn',cv=True).it[0][0],'licht_vorn',None));b=V3([0,y0-50,945]);A_=aim((0,1,0));p.add(rev([(7,0),(7,12),(6,14),(6,24),(0,26)],16).xf(A_,b),'licht_vorn',1.0);p.add(rev([(0,17),(18,17),(20,20),(21,25),(20,31),(16,36),(9,39),(0,40)],28).xf(A_,b),'chrom')
    F=flaeche((G-c)*.997+c);g=haut(F,lambda x,z:f_maske(x,z)+np.stack([0*x,5*np.clip(1-(x/74.)**2,0,1)*np.clip(1-((z-945)/36.)**2,0,1)+.4,0*x],1),12,12,0,'glas',weg=(0,300,945),rand=False).it[0][0];q=g.V[g.T];g.UV=np.stack([q[:,:,0]*.5,-30+0*q[:,:,0]],2)/100;p.add(g,'glas',1.0)
    L=[w(1.145,-4.2),w(1.03,-13),w(.99,-40),w(.90,-78),w(.62,-94),w(0.,-96)];p+=grid_(np.stack(L),(0,y0-40,945),'plastik',cv=True);p.add(rev([(0,-20),(15,-20),(18,-16),(18,0)],20).xf(A_,(0,y0-92,945)),'gummi');return p
# ================================================================ Handschützer, Blinker (Spiegel, Tacho und Gummischellen am Gabelrohr: moped_fantic_rad)
_hz1=lambda a:np.interp(a,[255,287,302,350,395,437,470],[1117,1104,1103,1104,1105,1107,1108]);_hz2=lambda a:np.interp(a,[255,305,352,386,419,440,463,475],[1130,1136,1139,1141,1145,1149,1151,1152]);_hv=lambda a:np.interp(a,[250,290,335,400,460,475],[329,341,356,371,377,379])
HH=44.                                                                                     # Bildhöhe der Vorderfläche: Falz unten bei t=0, Grat oben bei t=44
def f_hand(x,t):
    """Schale mit drei Flächen: oben schräg nach hinten, Vorderfläche, untere Lippe (x, t entlang der Höhe)"""
    x=np.asarray(x,float).ravel();t=np.asarray(t,float).ravel();a=np.abs(x);u,o=_hz1(a),_hz2(a);z=u+t/HH*(o-u);y=_hv(a)+2.2*np.sin(np.pi*np.clip(t/HH,0,1))-.60*np.clip(z-o,0,60)-.74*np.clip(u-z,0,60)-2.6*sst(0,-3,t);return np.stack([x,y,z],1)
def _ht(L,s=1):return [(s*a,(b-float(_hz1(a)))/float(_hz2(a)-_hz1(a))*HH) for a,b in L]
HA_O=[(473,1185),(438,1182),(396,1179),(351,1174),(333,1166),(288,1143),(263,1133),(259,1127),(258,1117),(287,1104),(311,1092),(331,1093),(360,1087),(387,1082),(412,1079),(441,1093),(469,1107),(462,1150)];HA_R=[5,40,40,18,14,30,6,5,5,20,8,10,30,20,16,30,7,10]
HA_S=[[(454,1171),(445,1156),(425,1152)],[(370,1163),(342,1163),(327,1152),(352,1155)],[(441,1099),(421,1088),(397,1090),(415,1097)]]
_HA=unit(V3([391,221,1171.])-V3([265,240,1165.]));_HO=V3([265,240,1165.]);_HR=rotm(_HA,-12.);_HT=_HO-_HR@_HO+V3([0,-24,3.])           # linker Schützer: um den Lenker nach vorn gekippt (Foto 1)
def _hlinks(V):V=(np.asarray(V,float)*[-1,1,1]-_HT)@_HR;return V*[-1,1,1]
def handschuetzer():
    p=P()
    for s in(1,-1):
        F=flaeche(rund(_ht(HA_O),HA_R,14),[rund(_ht(q),1.4,40) for q in HA_S]);h=haut2(F,f_hand,14,11,3.,'lack','lack',(360,150,1120),m.uv_hand if s>0 else lambda V,N=None:m.uv_hand(_hlinks(V)));o,n=nrm(f_hand,297,(1121-1103.2)/(1135.5-1103.2)*HH,(360,150,1120));h+=bolt(6,15,3.4,typ='inbus').xf(aim(n),o+n*.4)
        if s<0:h=h.xf(_HR,_HT);o=_HR@o+_HT;n=_HR@n
        q=P();q.add(sweep(fillet([o-n*3,o-n*24+[0,0,2],V3([262,o[1]-70,(o[2]+1159)/2+5]),V3([244,262,1158])],16,26),rrect(6,16,2,45),up=(0,0,1)),'plastik');q.add(lathe([(11.4,-9),(17,-9),(17,9),(11.4,9)],24,1.,closed_prof=True).xf(aim((1,-.15,.05)),(244,243,1159)),'plastik');h+=q;p+=h if s>0 else h.mir()
    return p
BVO=V3(m.BLINKER_VORN,float);BHO=V3([101,-901,919.])
def blinker_v(s):
    """klarer Tropfenblinker mit feinen Rauten, kurzer schwarzer Gummistiel; links = Spiegelbild von rechts"""
    p=P();o=BVO;d=unit((1,.12,0));R=np.stack([d,np.cross([0,0,1.],d),V3([0,0,1.])],1);X=[(-24,5,6),(-22,9,10),(-16,12.5,13.5),(-6,14,15),(4,13,14),(14,10.5,11.5),(22,7.5,8.5),(27,4.5,5.5),(29,0,0)];Z=V3(X);a=np.linspace(0,2*np.pi,24,endpoint=False);e=lambda x,b,h:np.stack([np.full(24,float(x)),b*np.cos(a),h*np.sin(a)],1)
    g=grid_(np.stack([e(x,b,h) for x,b,h in X])@R.T+o,o,'glas',cv=True).it[0][0];q=(g.V-o)@R;g.UV=np.stack([q[g.T][:,:,0],-3000+0*q[g.T][:,:,2]],2)/100;p.add(g,'glas',1.0)
    k=np.linspace(-22,25,14);Q=[];m=20;w=2*np.pi*np.arange(m)/m                                    # Kern mit Rautenrelief: hohe Ecken paarweise verbunden, damit echte Rauten entstehen
    for i,x in enumerate(k):b,h=np.interp(x,Z[:,0],Z[:,1]),np.interp(x,Z[:,0],Z[:,2]);j=(-1.)**(np.arange(m)+i);Q.append(np.stack([np.full(m,x),(b-2.+.9*j)*np.cos(w),(h-2.+.9*j)*np.sin(w)],1))
    V=np.concatenate([np.stack(Q).reshape(-1,3),[[-22,0,0],[25,0,0]]]);f=lambda i,j:i*m+j%m;T_=[]
    for i in range(13):
        for j in range(m):a_,b_,c_,d_=f(i,j),f(i,j+1),f(i+1,j+1),f(i+1,j);T_+=[(a_,b_,c_),(a_,c_,d_)] if (i+j)%2==0 else [(a_,b_,d_),(b_,c_,d_)]
    for j in range(m):T_+=[(13*m+f(0,j),13*m+f(0,j+1),14*m+1),(f(0,j+1),f(0,j),14*m)]
    g=Geo(V,np.array(T_));q_=V[g.T];g=g if np.einsum('ij,ij->i',q_[:,0],np.cross(q_[:,1],q_[:,2])).sum()>0 else g.flip();p.add(g.xf(R,o),'zinkguss')
    p.add(rev([(0,-3),(2.4,-2.4),(3,1),(2.2,3.4),(0,4)],8).xf(R@aim((1,0,0)),o+R@V3([24.4,0,0])),'blinker');p.add(rev([(0,-3),(9,-3),(10,0),(8.6,5),(0,5)],18).xf(aim(-d),o-d*23),'gummi');p.add(tube([o-d*25,V3([112,428,974]),V3([104,418,974])],[8,6.5],12),'gummi');return p if s>0 else p.mir()
def blinker_h(s):
    """schmale schwarze LED-Blinker am Halter"""
    p=P();o=BHO*[s,1,1];d=unit((s,.13,.03));p.add(tube(np.stack([o-d*46,o-d*30,o+d*10,o+d*44,o+d*50]),[5,8,8.4,6.5,3],14),'plastik');p.add(sweep(np.stack([o-d*20+[0,-6,0],o+d*12+[0,-6.4,0],o+d*42+[0,-4.6,0]]),rrect(9,6,2.4,30),up=(0,0,1)),'blinker');p.add(tube([o-d*44,V3([s*50,-906,920]),V3([s*30,-906,926])],[4.6,5.4],12),'gummi');return p
# ================================================================ Schnittstelle
def nur(f,mat,ja=True):
    """nur das eine Material (oder alles andere): Schrauben und Halter fester Teile wandern in den Grundblock, spart Flächen"""
    return lambda:P(*[q for q in f().it if (q[1]==mat)==ja])
RAHMEN={'spoiler':spoiler,'tankteile':tankteile,'seitenteile':seitenteile,'dreieck':dreieck,'heck':heck,'radlauf':radlauf,'halter':halter,'rl_sockel':nur(ruecklicht,'licht_hinten',False)}
LENKER={'kotbolzen':kotbolzen,'kotschrauben':nur(kotfluegel,'lack',False),'handbuegel':nur(handschuetzer,'lack',False)}
def zus(f,**k):
    """Material zusammenlegen, spart Flächen"""
    return lambda:P(*[(g,k.get(q,q),b) for g,q,b in f().it])
def knoten(B):
    nd=B.node
    for q,s in(('l',-1),('r',1)):
        nd('tank_'+q,'frame',lambda s=s:tank_halb(s),(s*60,150,950),achse((s*.60,.34,.72)));nd('blinker__stock__v'+q,'steer',zus(lambda s=s:blinker_v(s),gummi='plastik'),BVO*[s,1,1],FR);nd('blinker__stock__h'+q,'frame',zus(lambda s=s:blinker_h(s),gummi='plastik'),BHO*[s,1,1])
    nd('sitzbank__stock','frame',zus(bank,gummi='plastik'));nd('sitzbank__stock__oben','sitzbank__stock',bank_oben,(0,-250,920),achse((0,-.10,1),(0,1,0)))
    nd('ruecklicht__stock','frame',nur(ruecklicht,'licht_hinten'),(0,-926,937));nd('gepaeck__stock','frame',zus(tasche,kasten='gummi',schwarz='plastik'),(0,-705,978))
    nd('scheinwerfer__stock','steer',zus(lambda:maske()+lampe(),gummi='plastik',schwarz='plastik'),(0,470,1000),MR);nd('kotfluegel__stock__v','steer',nur(kotfluegel,'lack'),(0,560,870),FR);nd('handschuetzer','steer',nur(handschuetzer,'lack'),(0,340,1120),achse((0,1,0)))
MARKEN={'light_head':('steer',(0,524,941),(0,1,-.05)),'light_tail':('frame',(0,-938,936),(0,-1,0)),'anb_kennzeichen':('frame',KO+KN_*4.5-(KU*.994+KN_*.1095)*51-(KN_*.994-KU*.1095)*40,-(KN_*.994-KU*.1095),KU*.994+KN_*.1095),'anb_ruecklicht':('frame',(0,-926,937)),'anb_gepaeck':('frame',(0,-705,976)),'anb_spoiler':('frame',(0,-900,966)),'anb_extra':('frame',(0,-860,968)),
        'anb_deko':('frame',(0,-800,978)),'anb_verkleidung':('steer',(0,512,1010)),'anb_verkleidung_rahmen':('frame',(0,270,930)),'ik_seat':('frame',(0,-132,910)),'ik_pass_seat':('frame',(0,-431,952))}
for q_,s_ in(('l',-1),('r',1)):MARKEN.update({'anb_blinker_v'+q_:('steer',BVO*[s_,1,1]),'anb_blinker_h'+q_:('frame',BHO*[s_,1,1],(0,-1,0)),'ik_pass_hand_'+q_:('frame',(s_*105,-600,950))})
