#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech: Maße, Räder 13 Zoll (weißer Guss, drei breite Speichen), Reifen 130/60 und 140/60, Scheiben, Sättel, Gabel, Schutzblech vorn, Lenkrohr, Griffe, Hebel.
Lokal wie moped_lib: Achse = z, rechts = +z, x = vorwärts, y = hoch. Maße: uebergabe/jet_soll.md."""
from moped_lib import *
from moped_lib import _crown
from shapely.geometry import Polygon,LineString,Point,box
from shapely.ops import unary_union
from scipy.interpolate import PchipInterpolator
AF=V3([0,657,247.]);AR=V3([0,-657,253.]);PIV=V3([0,-180,468.]);ST=V3([0,279,900.])                      # Achsen, Schwingenlager, Knoten steer
RAKE=26.8;FU=V3([0,-math.sin(rad(RAKE)),math.cos(rad(RAKE))]);FF=V3([0,math.cos(rad(RAKE)),math.sin(rad(RAKE))]);FR=np.stack([V3([1.,0,0]),FF,FU],1)
HX=108.;TF=-38.;OFF=42.9                                                          # halber Rohrabstand, Rohr hinter der Achse, Achse vor der Lenkachse
def fp(x,f,u):return AF+FF*f+FU*u+V3([x,0,0])
def fk(p):return p.xf(FR,AF)
def pch(X,Y):return PchipInterpolator(X,Y)
def _vol(g):q=g.V[g.T]-g.V.mean(0);return np.einsum('ij,ij->i',q[:,0],np.cross(q[:,1],q[:,2])).sum()
def voll(g):return g if _vol(g)>0 else g.flip()
def schale(Q,d=2.6,rund=1):
    """Punktgitter (nu,nv,3) der Außenhaut -> geschlossene Schale mit Dicke d; Ränder teilen sich die Punkte (keine Schlitze). Außen = du x dv"""
    Q=np.asarray(Q,float);a=np.gradient(Q,axis=0);b=np.gradient(Q,axis=1);n=np.cross(a,b);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;I=Q-n*d
    def r(A,B,w):
        g=grid(np.stack([A,B],1));v=g.V[g.T];m=v.mean(1);k=np.argmin(((m[:,None]-A[None])**2).sum(2),1);return g if np.sum(np.cross(v[:,1]-v[:,0],v[:,2]-v[:,0])*w[k])>0 else g.flip()
    return clean(join([grid(Q),grid(I).flip(),r(I[0],Q[0],Q[0]-Q[1]),r(Q[-1],I[-1],Q[-1]-Q[-2]),r(Q[:,0],I[:,0],Q[:,0]-Q[:,1]),r(I[:,-1],Q[:,-1],Q[:,-1]-Q[:,-2])]))
RAD={'v':dict(R=247.,rc=66.,T=72.,N=9,fl=45.,flanke=[(207.5,61.9),(200.5,64.5),(194,65),(188,62.3),(184,57.),(181.3,50.),(177,46.5),(169,45.5)],txt='130/60-13  M/C  53 L  TL'),
     'h':dict(R=253.,rc=72.,T=78.,N=9,fl=47.,flanke=[(210.5,67.),(203,69.6),(195.5,70),(188.5,66.),(184,60.),(181.3,52.),(177,48.5),(169,47.5)],txt='140/60-13  M/C  57 L  TL')}
# ================================================================ Reifen
def _lauf(R,rc,s,t,h):
    a=s/R;b=t/rc;q=rc+h;r=R-rc+q*np.cos(b);return np.stack([r*np.cos(a),r*np.sin(a),q*np.sin(b)],-1)
def _zellen(fl,xs,ys):
    """Fläche auf Rasterlinien schneiden -> Dreiecke (2D), ohne lange Splitter"""
    G=[]
    for i in range(len(xs)-1):
        st=fl.intersection(box(xs[i],ys[0]-1,xs[i+1],ys[-1]+1))
        for j in range(len(ys)-1):
            c=st.intersection(box(xs[i],ys[j],xs[i+1],ys[j+1]))
            for q in([c] if c.geom_type=='Polygon' else [k for k in getattr(c,'geoms',[]) if k.geom_type=='Polygon']):
                if q.area<.4:continue
                G.append(cap(ccw(V3(q.exterior.coords)[:-1]),0.,True,[ccw(V3(h.coords)[:-1])[::-1] for h in q.interiors]))
    return clean(join(G),1e-3)
def _nach_aussen(g):
    q=g.V[g.T];f=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);c=q.mean(1);r=np.linalg.norm(c[:,:2],axis=1);m=np.stack([c[:,0]/r*200,c[:,1]/r*200,c[:,2]*0],1);return np.sum(f*(c-m))>0
def _rille(q,b0,b1,b2,n=9):
    """gebogene Rille: Mittellinie q, halbe Breiten Anfang/Mitte/Ende"""
    c=spline(q,n);d=np.gradient(c,axis=0);w=np.stack([-d[:,1],d[:,0]],1);w/=np.linalg.norm(w,axis=1,keepdims=True);b=np.interp(np.linspace(0,1,n),[0,.35,.75,1],[b0,b1,b1*.9,b2])[:,None];return Polygon(np.concatenate([c+w*b,(c-w*b)[::-1]])).buffer(0)
@cached
def reifen(sei,kind='strasse',ver=6):
    """breiter Rollerreifen: dünne Mittelrille, je Seite lange Bögen von innen nach außen, dazu Haken und kurze Schlitze; 9 Teilungen, 3,2 mm tief"""
    k=RAD[sei];R,rc,T,N=k['R'],k['rc'],k['T'],k['N'];n=N*8;p=P();P_=2*math.pi*R/N;r0,w0=_crown(R,rc,T);W=spline([(r0+2.2,w0-1.7),(r0,w0)]+k['flanke'],90);o=np.argsort(W[:,0]);w=lambda r:np.interp(r,W[o,0],W[o,1])
    ringe=[(204.,.8,.5),(189.5,.7,.5)];rs=set(np.round([169,178,181.3,184.5,196,207,r0-1.2],2))
    for c,b,h in ringe:rs|={round(c-b,2),round(c+b,2),c}
    sei_=[(r,w(r)+max([h for c,b,h in ringe if abs(c-r)<1e-6] or [0])) for r in sorted(rs,reverse=True) if r<=r0-1]
    for sg in(1,-1):
        g=rev([(r0,w0)]+sei_,-n);q=g.V*[1,1,sg];g=Geo(q,g.T if sg<0 else g.T[:,::-1],g.UV);p.add(g if _nach_aussen(g) else g.flip(),'reifen')
    ys=np.linspace(-T,T,11);xs=np.linspace(0,P_,7);d=3.2;F=box(0,-T,P_,T);L=[]
    if kind in('sport','wetter','semi'):                                              # Zubehoerreifen (teile_zub_jx.py): eigene Muster
        if kind=='wetter':L+=[box(-5,-1.5,P_+5,1.5),box(-5,.40*T-1.2,P_+5,.40*T+1.2),box(-5,-.40*T-1.2,P_+5,-.40*T+1.2)]
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-1,0,1):
                x=v+j*P_;s=lambda *q:[(x+a*P_,sg*b*T) for a,b in q]
                if kind=='sport':L.append(_rille(s((.0,.05),(.26,.16),(.47,.38),(.56,.74)),1.2,3.1,1.1,9));L.append(_rille(s((.52,.07),(.74,.15),(.90,.30),(.97,.52)),1.0,2.4,.8,7));L.append(_rille(s((.76,.55),(.84,.70),(.88,.90)),.8,1.9,.7,4))
                elif kind=='semi':L.append(_rille(s((.06,.10),(.22,.17),(.36,.30)),1.0,3.0,.6,6));L.append(_rille(s((.55,.34),(.66,.44),(.74,.60)),.9,2.7,.6,5))
                else:
                    for i in range(3):
                        u=i/3.;L.append(_rille(s((u+.02,.07),(u+.10,.18),(u+.15,.34)),.6,1.5,.6,4));L.append(_rille(s((u+.18,.09),(u+.24,.17),(u+.27,.27)),.45,.8,.45,3));L.append(_rille(s((u+.05,.47),(u+.15,.64),(u+.20,.92)),1.2,2.3,1.0,5));L.append(_rille(s((u+.21,.50),(u+.28,.62),(u+.31,.78)),.45,.9,.45,3))
    elif kind!='slick':
        L.append(box(-5,-1.1,P_+5,1.1))
        for sg,v in((1,0.),(-1,P_/2)):
            for j in(-1,0,1):
                x=v+j*P_;s=lambda *q:[(x+a*P_,sg*b*T) for a,b in q]
                L.append(_rille(s((.02,.13),(.26,.28),(.50,.52),(.70,.86)),.7,2.5,.9,7))                                   # langer Bogen
                L.append(_rille(s((.40,.14),(.62,.30),(.80,.56)),.7,2.1,1.0,5));L.append(_rille(s((.80,.56),(.86,.72),(1.10,.93)),1.0,2.0,.6,4))  # Haken
                for a,b,c in((.10,.24,.16),(.30,.47,.17),(.63,.13,.15),(.88,.31,.14),(.12,.62,.13),(.44,.76,.12)):L.append(_rille(s((a,b),(a+c*.5,b+.012),(a+c,b+.03)),.5,1.25,.5,3))
    rl=unary_union(L).intersection(F).simplify(.45) if L else Polygon()
    oben=_zellen(F.difference(rl),xs,ys);gs=[Geo(_lauf(R,rc,oben.V[:,0],oben.V[:,1],0.),oben.T)]
    if not rl.is_empty:
        u=_zellen(rl,xs,ys);gs.append(Geo(_lauf(R,rc,u.V[:,0],u.V[:,1],-d),u.T))
        for q in(rl.geoms if hasattr(rl,'geoms') else [rl]):
            for l in[q.exterior]+list(q.interiors):
                c=V3(l.coords);c=c if area2(c[:-1])>0 else c[::-1];c=c[::-1] if l is not q.exterior else c
                for a,b in zip(c[:-1],c[1:]):
                    if abs(a[0]-b[0])<1e-6 and(abs(a[0])<1e-6 or abs(a[0]-P_)<1e-6):continue
                    t=np.unique(np.round([0.,1.]+[(g_-a[k_])/(b[k_]-a[k_]) for k_,G_ in((0,xs),(1,ys)) if abs(b[k_]-a[k_])>1e-9 for g_ in G_ if 1e-6<(g_-a[k_])/(b[k_]-a[k_])<1-1e-6],9))[:,None];s_=a+(b-a)*t;gs.append(grid(np.stack([_lauf(R,rc,s_[:,0],s_[:,1],0.),_lauf(R,rc,s_[:,0],s_[:,1],-d)],1)))
    if not _nach_aussen(gs[0]):gs[:2]=[g.flip() for g in gs[:2]]
    else:gs[2:]=[g.flip() for g in gs[2:]]
    e=join(gs);p.add(join([e.xf(rotm((0,0,1),360/N*i)) for i in range(N)]),'reifen')
    def ring(txt,size,a0,rr,sg,h=.5):
        g=text_geo(txt,FX,size,h,.8,0,True,seg=2);x,y,z=g.V.T;a=a0-x/rr;r=rr+y;return Geo(np.stack([r*np.cos(a if sg>0 else -a),r*np.sin(a if sg>0 else -a),sg*(w(r)+z-.1)],1),g.T,g.UV)
    for sg in(1,-1):
        for t,s,a0 in((k['txt'],5.6,-math.pi/2),('TUBELESS',5.6,math.pi/2)):p.add(ring(t,s,a0,197.,sg),'reifen',.25)
    return p
# ================================================================ Gussräder
def _fenster(k=0,innen=0.):
    """eine der drei Öffnungen zwischen den Speichen (Winkelmitte 60 Grad), Ecken rund; innen = Maß nach innen versetzt"""
    a=np.radians(np.linspace(0,120,41));kr=Polygon([(0,0)]+[(153*math.cos(t),153*math.sin(t)) for t in a])
    sp=[]
    for w in(0,120):
        c,s=math.cos(rad(w)),math.sin(rad(w));q=[(0,-29),(62,-26),(112,-28.5),(160,-37),(160,37),(112,28.5),(62,26),(0,29)];sp.append(Polygon([(x*c-y*s,x*s+y*c) for x,y in q]))
    f=kr.difference(unary_union(sp)).difference(Point(0,0).buffer(63,quad_segs=24));f=max(f.geoms,key=lambda g:g.area) if hasattr(f,'geoms') else f
    f=f.buffer(-15,quad_segs=8).buffer(15,quad_segs=8);return ccw(V3(f.simplify(.15).exterior.coords)[:-1])
@cached
def stern(sei,ver=17):
    """drei breite Speichen mit Nabenteller aus einem Guss: ebene Stirnfläche, gebrochene Flanken, flache Wange nach innen (Foto 4)"""
    v=sei=='v';sp=[];H=lambda r:np.interp(r,[0,62,72,112,150,170],[38.,38.,38.,38.,39.4,40.2] if v else [29.5,29.5,34.5,35.5,38.5,40.2])
    for w in(0,120,240):
        c,s=math.cos(rad(w)),math.sin(rad(w));sp.append(Polygon([(x*c-y*s,x*s+y*c) for x,y in((0,-32),(48,-32),(104,-35.5),(166,-48),(166,48),(104,35.5),(48,32),(0,32))]))
    o=unary_union(sp+[Point(0,0).buffer(55,quad_segs=24)]);o=o.buffer(9,quad_segs=8).buffer(-9,quad_segs=8).intersection(Point(0,0).buffer(160.5,quad_segs=48));A=ccw(resample(V3(o.simplify(.05).exterior.coords)[:-1],210,True))
    # Ecken am Felgenbett genau treffen
    g=1-np.clip((np.linalg.norm(A,axis=1)-157.5)/2.5,0,1);R=[]
    for d,k,e in((0,0.,0),(1.6,1.,-23),(2.4,1.,-22),(12.2,1.,-.7),(13.,1.,0)):
        B=A+(inset(A,d)-A)*g[:,None] if d else A;r=np.linalg.norm(B,axis=1);R.append(np.c_[B,k*(H(r)+e)])
    K=R[-1];M=circle(33.5,36);q=fluche(K[:,:2],0.,(M,),15.);V=q.V.copy();r=np.linalg.norm(V[:,:2],axis=1);V[:,2]=H(r);deck=Geo(V,q.T);nz=np.cross(V[q.T[:,1]]-V[q.T[:,0]],V[q.T[:,2]]-V[q.T[:,0]])[:,2].sum();deck=deck if nz>0 else deck.flip()
    auf=lambda x:x if np.cross(x.V[x.T[:,1]]-x.V[x.T[:,0]],x.V[x.T[:,2]]-x.V[x.T[:,0]])[:,2].sum()>0 else x.flip();ring=auf(grid(np.stack(R,1),True,False))
    h=float(H(33.5));teller=rev([(33.5,h),(32.6,h-2.),(27,h-2.)],36);teller=teller if np.cross(teller.V[teller.T[:,1]]-teller.V[teller.T[:,0]],teller.V[teller.T[:,2]]-teller.V[teller.T[:,0]])[:,2].sum()>0 else teller.flip()
    x=join([ring,deck,teller]);return clean(join([x,Geo(x.V*[1,1,-1.],x.T[:,::-1])]),1e-3)
def felge(sei):
    """Felgenbett mit breitem Horn und innerer Stufe, Stern, Ventil"""
    f=RAD[sei]['fl'];hf=[(165,f-2),(176,f+.4),(179.6,f+1.8),(180.9,f+4.2),(180.0,f+6.6),(177,f+7.4),(170.5,f+6.8),(168.6,f+5.4),(167.6,f+1.5),(161.5,f-1.5),(158.6,f-3.6),(157.6,f-13),(153.5,f-19),(151.6,f-26)]
    pf=[(165,-f+2)]+hf+[(r,-z) for r,z in hf[::-1][:-1]];p=P((rev(fillet(pf,[.7 if abs(z)>f-4 and r<181 and r>165 else 0. for r,z in pf],100,True),60,closed_prof=True),'felge',None));p.add(stern(sei),'felge');p+=valve(60 if sei=='v' else 200,152);return p
def nabe_v():
    """vorn: links Scheibenträger mit fünf Schrauben, rechts Mitnehmer der Tachowelle; dreht mit"""
    p=P((rev(fillet([(0,-60),(17,-60),(18,-59),(18,-58),(54,-58),(56,-56.5),(56,-52),(47.5,-48),(47.5,-28),(46,28),(30,29),(30,43),(0,43)],.8,60),48),'felge',None));return p
def nabe_h():
    """hinten rechts: schwarzer dreiarmiger Deckel mit drei Schrauben; links Verzahnung und Scheibenträger; dreht mit"""
    p=P((rev(fillet([(0,-56),(24,-56),(25,-55),(25,-50),(48,-50),(50,-48),(50,-30),(47.5,-28),(47.5,26),(46,28),(0,28)],.8,60),48),'felge',None))
    o=unary_union([Polygon([(0,0)]+[(150,-60),(150,60)]) for _ in range(1)]);L=[]
    for i in range(3):
        a=rad(i*120);L.append(LineString([(0,0),(44*math.cos(a),44*math.sin(a))]).buffer(17.5,quad_segs=8))
    o=unary_union(L+[Point(0,0).buffer(33,quad_segs=10)]);o=o.buffer(16,quad_segs=8).buffer(-16,quad_segs=8);k=ccw(V3(o.simplify(.1).exterior.coords)[:-1])
    H=[circle(9.6,18,(44*math.cos(rad(i*120)),44*math.sin(rad(i*120)))) for i in range(3)];p.add(platte(k,31,45,3.4,3,H,8.),'schwarz');p.add(rev(fillet([(24,44.8),(23,46.2),(4,46.8),(0,46.8)],1,60),32),'schwarz')
    for i in range(3):
        c=(44*math.cos(rad(i*120)),44*math.sin(rad(i*120)),0);p.add(rev([(9.8,34),(0,34)],18).xf(t=c),'schwarz');p+=bolt(8,13,6,typ='hex').xf(t=V3(c)+[0,0,34])
    return p
# ================================================================ Bremsen
def _loch(r0,r1,a,b,s,rr=3.4):
    """schräger Langschlitz zwischen zwei Radien, b = Breite, s = Schräge in Grad"""
    q=V3([(r0*math.cos(rad(a)),r0*math.sin(rad(a))),(r1*math.cos(rad(a+s)),r1*math.sin(rad(a+s)))]);return ccw(V3(LineString(q).buffer(b/2,quad_segs=4).exterior.coords)[:-1])
@cached
def scheibe_v(ver=4):
    """Wellenscheibe Ø 226: zehn runde Wellen mit scharfer Kerbe, zehn schräge Schlitze, fünf Arme zur Nabe"""
    n=10;a=np.linspace(0,2*np.pi,n*9,endpoint=False);f=(a*n/(2*np.pi))%1.;r=116.5-9.*np.interp(f,[0,.06,.22,.55,.85,1.],[1.,.55,.10,0,.32,1.]);o=np.stack([r*np.cos(a),r*np.sin(a)],1);H=[circle(32,32)]
    for i in range(n):H.append(_loch(89,104,i*36+9,7.4,10))
    for i in range(5):
        w0=i*72+36;pt=[(47,w0-20),(47,w0+20),(66,w0+27),(76,w0+12),(77,w0-8),(66,w0-27)];H.append(fillet([(q*math.cos(rad(w)),q*math.sin(rad(w))) for q,w in pt],[5,5,7,14,14,7],40,True))
    p=P((ext(o,-2,2,.5,H,k=1),'grauguss',dict(b=None,abrieb=.35)))
    for i in range(5):w=rad(i*72);p+=bolt(8,13,4.6,typ='inbus').xf(t=(47*math.cos(w),47*math.sin(w),2))
    return p
@cached
def scheibe_h():
    """Lochscheibe Ø 190 hinten"""
    H=[circle(27,24)]+[_loch(48,58,i*60,24,0) for i in range(6)]
    for i in range(12):
        for r,d in((72,0),(80,8),(88,16)):H.append(circle(3.6,8,(r*math.cos(rad(i*30+d)),r*math.sin(rad(i*30+d)))))
    return P((ext(circle(95,72),-2,2,.5,H,k=1),'grauguss',dict(b=None,abrieb=.35)))
@cached
def _sattel_guss():
    """Schwimmsattel um eine Scheibe bei z = 0; u = tangential, v = radial (Mitte 0), Kolbenseite +z"""
    def fn(x,y,z):
        d=s_box(x,y,z,(0,1,1),(34,21,22),6);d=smax(d,-s_box(x,y,z,(0,-10,0),(60,25,4.6),1.),1.5);d=smax(d,-s_box(x,y,z,(0,-6,0),(24,34,8),2),2.);d=smin(d,s_cyl(x,y,z,(0,-3,8),(0,-3,34),17.5,3),4)
        for s in(-1,1):d=smin(d,s_cyl(x,y,z,(s*32,9,6),(s*32,9,31),7.6,2),5)
        d=smin(d,s_cap(x,y,z,(10,14,23),(19,20,25),6.4),5);r=np.sqrt(x*x+(y+3)**2);return smax(d,-smax(np.abs(r-11)-2.8,32.4-z,.4),.8)
    return sdf_geo(fn,(-46,-30,-24),(46,34,38),1.9,tris=1900)
def sattel(R,winkel,kolben=1,m='schwarz',innen=0):
    """Sattel fertig; lokal Achse z (rechts), R = Radius Sattelmitte, winkel = Lage (0 vorn, 90 oben), kolben = Seite (+1 rechts)"""
    p=P((_sattel_guss(),m,dict(b=None,abrieb=.25)));p.add(ext(rrect(44,9,2),-8,-4.4,.6,k=1).xf(t=(0,-24,0)),'heiss',.2);p.add(ext(rrect(44,9,2),4.4,8,.6,k=1).xf(t=(0,-24,0)),'heiss',.2)
    for s in(-1,1):p+=bolt(8,13,5,typ='inbus').xf(t=(s*32,9,31));p.add(rev([(5.8,-13),(7,-11),(7,-5),(6.2,-2),(7,1),(7,5)],14).xf(t=(s*32,9,0)),'gummi')
    p.add(rev([(4,0),(4,5),(3,6),(3,11),(0,11.5)],10).xf(aim((-.35,.9,.2)),(-17,17,20)),'stahl');p.add(rev([(4.4,4),(4.6,9),(3.4,13),(0,13.5)],10).xf(aim((-.35,.9,.2)),(-17,17,20)),'gummi')
    if innen:                                                                 # flache Innenseite, damit die Speichen frei vorbeilaufen
        q=P()
        for g,mm,b in p.it:V=np.array(g.V,float);V[:,2]=np.where(V[:,2]<-innen,-innen+(V[:,2]+innen)*.04,V[:,2]);q.add(Geo(V,g.T,g.UV),mm,b)
        p=q
    if kolben<0:p=p.xf(S=(1,1,-1))
    a=rad(winkel);er=V3([math.cos(a),math.sin(a),0]);et=V3([-er[1],er[0],0]);M=np.stack([-et,er,[0,0,1.]],1);M=M if np.linalg.det(M)>0 else np.stack([et,er,[0,0,1.]],1);return p.xf(M,er*R)
XV,XH=-62.,-47.                                                                   # Scheibenebenen: beide LINKS (hinten liegt die Scheibe im Werksbild hinter den Speichen)
def bremse_v():return onx(sattel(101.8,184,-1),AF+[XV,0,0])
def bremse_h():return onx(sattel(82,152,-1,innen=9.8),AR+[XH,0,0])
# ================================================================ Gabel
def gabel_oben():
    """Standrohre Chrom, Brücke unten, Lenkkopfrohr des Lenkers"""
    p=P()
    for s in(1,-1):p.add(tube([fp(s*HX,TF,262),fp(s*HX,TF,404)],16,26),'chrom')
    def br(x,y,z):
        ax=np.abs(x);d=np.sqrt((ax-HX)**2+(y-TF)**2)-24;d=smin(d,np.sqrt(x*x+(y+OFF)**2)-31,10);d=smin(d,s_box(x,y,z*0,(0,TF-3,0),(HX,17,9e3),4),9);q=smax(d,np.abs(z-409)-13,2.5);q=smax(q,-smax(s_box(x,y,z*0,(0,TF,0),(9e3,8,9e3),0)*0+np.abs(np.abs(x)-62)-24,smax(np.abs(y-TF)-8,6-(z-400),1),2),1.5);return q
    p.add(sdf_geo(br,(-136,-78,394),(136,-8,424),3.2,tris=1500).xf(FR,AF),'schwarz');p.add(rev(fillet([(16.2,422),(18,422),(18,424.5),(16,426),(0,426)],.6,60),26).xf(FR,fp(HX,TF,0)),'stahl');p.add(rev(fillet([(16.2,422),(18,422),(18,424.5),(16,426),(0,426)],.6,60),26).xf(FR,fp(-HX,TF,0)),'stahl')
    for s in(1,-1):p+=bolt(8,13,6,typ='inbus').xf(FR@aim((s*.5,1,0)),fp(s*(HX-34),TF+15.5,409))
    return p
def lenkrohr():
    """Steuerrohr innen (dreht mit), sichtbar nur im Spalt"""
    return P((tube([fp(0,-OFF,420),fp(0,-OFF,742)],14,20),'stahl',None))
def gabel_unten():
    """Tauchrohre schwarz mit Bund, Staubkappe, Achsaufnahme vor dem Rohr, langem Rückstrahler; Achse, Tachoantrieb rechts, Sattelhalter links"""
    p=P();pr=[(0,-39),(13,-39),(18.5,-36.5),(21.5,-30),(23.2,-12),(23.2,34),(21.2,44),(21.0,150),(21.6,166),(23.4,172),(24.0,236),(24.4,241),(27.0,245),(27.4,264),(26.4,269),(17,270)]
    for s in(1,-1):
        p.add(rev(fillet(pr,[0,3,4,8,8,8,8,8,6,5,2,2,2,2,2,0],30),24).xf(FR,fp(s*HX,TF,0)),'schwarz');p.add(rev(fillet([(24.5,268.5),(24.8,270.5),(23,274.5),(18.4,276),(16.2,276)],.8,90),28).xf(FR,fp(s*HX,TF,0)),'gummi')
        # Achsaufnahme
        q=lambda x,y,z,s=s:smax(smax(smin(s_box(x,y,z,(s*HX,-7,0),(19.5,29,20),1.6),s_box(x,y,z,(s*HX*.99,-22,24),(16,16,12),3),5),-(np.sqrt(y*y+z*z)-9.6),.6),-s_box(x,y,z,(s*HX,20,0),(30,14,1.3),.2),.5)
        lo,hi=sorted((s*82,s*130));p.add(sdf_geo(q,(lo,-46,-28),(hi,27,42),2.3,tris=1100,kante=30).xf(FR,AF),'schwarz')
        p+=bolt(6,10,5,typ='inbus',washer=False).xf(FR@aim((0,0,1)),fp(s*HX,15.5,20))
        # Rückstrahler: langes Oval auf dem Tauchrohr
        a,b=V3([s*130,582,315.]),V3([s*130,532,410.]);c=(a+b)/2;d=unit(b-a);M=aim((s,0,0),d);t=np.linspace(0,2*np.pi,32,endpoint=False);o=ccw(np.stack([11.5*np.sign(np.cos(t))*np.abs(np.cos(t))**.82,55*np.sign(np.sin(t))*np.abs(np.sin(t))**.92],1))
        p.add(ext(inset(o,-1.6),-3.5,3,1.,k=1).xf(M,c),'schwarz');p.add(cover(inset(o,.8),[(0,2.8),(0,4.6),(1.4,6.2),(4.4,7.4)],.5).xf(M,c),'blinker')
        # Laschen für Schutzblech vorn und hinten
        for e,w in((V3([s*(HX+6),583,411.]),1),(V3([s*95,478,412.]),-1)):
            m=fp(s*HX,TF,((e-AF)@FU));p.add(tube([m,e],[11,8],12),'schwarz')
    p.add(tube([fp(-HX-22,0,0),fp(HX+20,0,0)],8.2,18),'edelstahl');p+=bolt(12,19,10,typ='mutter',ueber=9).xf(aim((-1,0,0)),fp(-128,0,0));p+=bolt(12,18,8,typ='inbus').xf(aim((1,0,0)),fp(127,0,0))
    p.add(rev(fillet([(9.6,-86),(14,-86),(14,-66),(9.6,-66)],.6,60),24).flip().xf(AX,AF),'edelstahl') if 0 else p.add(rev(fillet([(8,0),(13.5,0),(13.5,18),(8,18)],.6,60),24).xf(aim((-1,0,0)),AF+[-67,0,0]),'gefraest')
    # Tachoantrieb rechts: runde schwarze Dose, Abgang nach oben hinten
    p.add(rev(fillet([(14,40.5),(29,40.5),(30.6,42.5),(30.6,76),(28,80),(24,81),(24,89),(9,89)],[0,1,1,2,2,1,1,0],20),40).xf(AX,AF),'plastik');p.add(tube([AF+[62,-14,26],AF+[63,-40,46]],[7,5.4],14),'plastik')
    # Sattelhalter links hinter dem Rohr
    y,z=(lambda R,w:(R*math.cos(rad(w)),R*math.sin(rad(w))))(106,184);o=[(-66,34),(-38,26),(-44,-8),(-58,-34),(-108,-44),(-122,-40),(-122,-24),(-96,-16),(-94,14),(-120,24),(-120,40),(-104,44)];M=np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1)
    p.add(ext(fillet(o,5,24,True),-4,4,1.2,k=1).xf(M,AF+[-81,0,0]),'schwarz')
    for a in(-32,32):p+=bolt(8,13,5,typ='inbus').xf(aim((-1,0,0)),AF+[-85,-113,a*1.0-2])
    return p
# ---------------------------------------------------------------- Schutzblech vorn
KS=[53.2,55,58,62,67,73,79,86,91,96,101,107,114,120]                               # Winkel um die Vorderachse (0 = vorn, 90 = oben)
KR_=[274.5,274.2,273.8,273,272.8,273.5,275,277.5,280,283,286.5,290.5,295,298]      # Mittellinie
K1=[2,12,21,29,36,42,46,49,50.5,51.5,52,52.5,53,53];K1r=[274.3,273,271.6,269.8,268.6,268.6,269.6,271.6,273.8,276.6,280,284,288.6,291.6]        # Schulter
W2=[53.2,54.5,57,61,66,72,79,86,93,100,107,114,120]                                # Falz und Unterkante aus Foto 1 und 4 gemeinsam gerechnet
K2=[1.6,6,21.4,38.7,53.8,66,75.2,81.4,84.7,86,86.6,87,87];K2r=[274,272.4,267.6,257.6,246.6,236.5,227.7,223.3,222.5,224.6,228.4,234.4,240]            # Falz zum Flügel, fast waagerecht
W3=[53.2,54.5,57,61,66,72,78,81,85,89,93,95.6,97.6,100.5,106,112,120]
K3=[2.,6.8,23,41,56.4,69,80,84.5,90,97,105,111,115.5,114,111,107,104];K3r=[273.8,271.4,265,254,242.4,231.4,221.6,214,204,193,178,160,138,143.5,151,158,170]           # Unterkante: am Reifen knapp unter dem Falz, dann Flügel mit Spitze nach unten
def _kot(V):return lambda t:np.interp(t,KS,V)
def kotfluegel():
    """schwarz glänzend: spitz nach vorn, zwei Falze, Seitenflügel vor der Gabel mit Ecke nach unten, hinten langer Lappen hinter dem Rad"""
    F=[pch(KS,q) for q in(KR_,K1,K1r)]+[pch(W2,q) for q in(K2,K2r)]+[pch(W3,q) for q in(K3,K3r)];ph=np.unique(np.concatenate([np.linspace(53.2,60,7),np.linspace(63,78,6),np.linspace(81,93,6),[94.4,95.6,96.8,97.6,98.3,99.4],np.linspace(101.5,120,8)]));Q=[]
    for f in ph:
        r0,x1,r1,x2,r2,x3,r3=[float(g(f)) for g in F];q=float(np.clip((r2-r3-5)/14,0,1));pt=[(0,r0),(x1*.35,r0-.10*(r0-r1)),(x1*.72,r0-.46*(r0-r1)),(x1-min(1.6,x1*.1),r1+min(.35,x1*.02)),(x1+min(1.4,x1*.08),r1-min(1.,x1*.05)),(x1+(x2-x1)*.5,r1+(r2-r1)*.46+min(1.6,x1*.03)),(x2-min(.5,(x2-x1)*.1),r2+min(1.2,(r1-r2)*.12)),(x2-.2*q,r2-.4*q),(x2-2.6*q,r2-1.6*q),(x2-1.8*q+(x3-x2)*.10,r2-1.6*q+(r3-r2)*.10),(x2+(x3-x2)*.42,r2+(r3-r2)*.42),(x3,r3)]
        L=[(-x,r) for x,r in pt[:0:-1]]+pt;Q.append([AF+V3([x,r*math.cos(rad(f)),r*math.sin(rad(f))]) for x,r in L])
    g=schale(V3(Q),2.8);p=P((voll(g),'lack2',None))
    # hinterer Lappen
    ph=np.linspace(116,187.5,24);w=pch([116,130,150,172,184,187.5],[70,76,80,78,70,56]);rr=pch([116,122,132,150,170,187.5],[288,291,287,281,279.5,280]);Q=[]
    for f in ph:
        b=float(w(f));r0=float(rr(f));L=[(-b,r0-26),(-b+1.2,r0-14),(-b+4,r0-7),(-b+12,r0-2.4),(-b*.5,r0-.6),(0,r0),(b*.5,r0-.6),(b-12,r0-2.4),(b-4,r0-7),(b-1.2,r0-14),(b,r0-26)];Q.append([AF+V3([x,r*math.cos(rad(f)),r*math.sin(rad(f))]) for x,r in L])
    p.add(voll(schale(V3(Q),2.6)),'schwarz')
    for s in(1,-1):
        c=V3([s*124.6,583,411.]);p+=bolt(6,11,4,typ='inbus').xf(aim((s,.10,-.16)),c+V3([s*1.6,0,0]));p.add(tube([V3([s*74,470,418]),V3([s*98,478,412])],8,12),'schwarz');p+=bolt(6,11,4,typ='inbus').xf(aim((s,0,0)),V3([s*98.5,478,412]))
    return p
# ================================================================ Lenker
LR=[V3([0,235,1045.]),V3([150,228,1052.]),V3([353,152,1038.])]                      # Lenkrohr (N3)
GO_=unit(LR[2]-LR[1]);GI=LR[1]+GO_*82.;GE=LR[2]
def lenker():
    """Rohr Ø 22 mit Klemmstück auf dem Steuerrohr; außen silberne Gewichte, innen Bremspumpen unter den Backen"""
    M_=V3([-1,1,1.]);p=P((tube([LR[2]*M_-GO_*M_*14,LR[1]*M_,LR[0],LR[1],LR[2]-GO_*14],11,18,fil=[0,60,200,60,0]),'schwarz',None))
    p.add(sdf_geo(lambda x,y,z:smin(s_box(x,y,z,(0,0,0),(24,19,20),6),s_cyl(x,y,z,(0,16,-60),(0,4,0),19,3),8),(-28,-24,-64),(28,40,24),3.2,tris=500).xf(t=LR[0]),'schwarz')
    for s in(1,-1):
        o=GO_*[s,1,1];M=aim(o,(0,0,1));e=GE*[s,1,1];p.add(rev(fillet([(9,-13),(13.6,-13),(14.2,-11.5),(14.2,-1.5),(12.8,0),(5,0),(5,-3),(0,-3)],.5,60),28).xf(M,e),'gefraest')
    return p
@cached
def griff(L=119.,ver=4):
    """glatter schwarzer Gummigriff mit flachen, schräg umlaufenden Wellen, Achse z nach außen"""
    n=26;a=np.linspace(0,2*np.pi,n,endpoint=False);R=[]
    def k(q,z):return np.stack([q*np.cos(a),q*np.sin(a),np.full(n,z)],1)
    for z,q in((0,11.),(0,17.6),(1,18.6),(4.5,18.6),(6,16.8)):R.append(k(np.full(n,q),z))
    for z in np.linspace(9,L-9,27):w=np.clip(np.sin(2*np.pi*(z/25.)+2*a)*3.4+2.7,-.5,1.);R.append(k(16.1+.62*w*min(1.,(z-7)/6.,(L-7-z)/6.),z))
    for z,q in((L-5,16.8),(L-1,16.3),(L,15),(L,11)):R.append(k(np.full(n,q),z))
    g=grid(np.stack(R),False,True);m=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);c=g.V[g.T].mean(1);return P((g if (m[:,:2]*c[:,:2]).sum()>0 else g.flip(),'gummi',None))
GL=float(np.linalg.norm(GE-GO_*13-GI))
def griff_r():return griff(round(GL-1,1)).xf(aim(GO_,(0,0,1)),GI)
def hebel():
    """Handbremshebel schwarz: Bock an der Pumpe, schmales Blatt vor dem Griff, Kugel außen (Punkt 16); rechte Seite"""
    K=V3([337,246,1012.]);A=V3([208,238,1040.]);c=spline([A,A+[26,14,-6],V3([266,268,1024]),V3([304,262,1017]),K+[-8,3,1]],28);p=P();T_=np.gradient(c,axis=0);T_/=np.linalg.norm(T_,axis=1,keepdims=True);t=np.linspace(0,1,28);b=np.interp(t,[0,.1,.3,.7,1],[9,8.4,6.2,5.4,4.8]);h=np.interp(t,[0,.12,.3,1],[4.4,4.4,5.2,4.4]);n=16;a=np.arange(n)*2*np.pi/n;R=[]
    for i in range(28):
        u=unit(np.cross(T_[i],[0,0,1.]));w=unit(np.cross(u,T_[i]));u=u if u[1]>0 else -u;R.append(c[i]+u*(np.sign(np.cos(a))*np.abs(np.cos(a))**.75*b[i])[:,None]+w*(np.sign(np.sin(a))*np.abs(np.sin(a))**.75*h[i])[:,None])
    p.add(voll(loft(R)),'schwarz');p.add(rev([(0,-6.6)]+[(6.6*math.cos(x),6.6*math.sin(x)) for x in np.linspace(-1.3,1.3,9)]+[(0,6.6)],18).xf(t=K),'schwarz')
    p.add(sdf_geo(lambda x,y,z:smin(s_cyl(x,y,z,(206,238,1031),(206,238,1050),11,2),s_cap(x,y,z,(176,226,1048),(204,236,1042),11,9),6),(162,210,1026),(222,252,1062),2.6,tris=420),'schwarz');p+=bolt(6,10,3.4,typ='slot').xf(aim((0,0,-1)),(206,238,1031));return p
def bremszuege():
    """zwei Leitungen aus den Pumpen in den Lenkkopf"""
    p=P()
    for s in(1,-1):p.add(tube(spline([(s*170,224,1046),(s*120,256,1030),(s*60,272,1000),(s*26,276,950),(s*22,284,915)],22),3.2,-8,caps='flat'),'kabel')
    return p
