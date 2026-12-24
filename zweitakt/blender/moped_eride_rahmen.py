#!/usr/bin/env python3
"""Rahmen, Heckrahmen, Schwinge, Motor, Unterfahrschutz, Steuergeraet, Federbein, Rasten und Staender des E Ride Pro SR.
Alle Konturen (y, z) in mm aus der Werkszeichnung und den Werksfotos gemessen (Fahrer sitzt drauf). Rechte Seite wird gebaut, links gespiegelt."""
from moped_eride_rad import *
AF=V3([0,630,328.]);AR=V3([0,-630,324.]);PIV=V3([0,-150,425.]);MOT=V3([0,-33,371.])
# ---------------------------------------------------------------- Hilfen
FN='/usr/share/fonts/opentype/inter/Inter-Bold.otf'
def flaechen(d2,x,xa,xi,r=2.):
    """Koerper zwischen Innenflaeche xi und Aussenflaeche xa (Zahlen oder Felder), Umriss d2"""
    return smax(smax(d2,x-xa,r),xi-x,r)
def yz(geo_xy,x0,seite=1):
    """2D-Teil (ext in y,z; Hoehe = nach aussen) an die rechte (+1) bzw. linke Fahrzeugseite legen"""
    M=V3([[0,0,1.],[1,0,0],[0,1,0]]);g=geo_xy.xf(M,(x0,0,0));return g if seite>0 else g.mir()
def kreis_an(pts,m,r,a0,a1,n=7):
    """Kreisbogen (Grad) an eine Kontur haengen"""
    return list(pts)+[(m[0]+r*math.cos(rad(a)),m[1]+r*math.sin(rad(a))) for a in np.linspace(a0,a1,n)]
def inbus(d,y,z,x,kopf=None,k=None,washer=True):
    """Edelstahl-Inbusschraube auf der rechten Aussenseite"""
    f=.78;return onx(bolt(d*f,(kopf or d*1.9)*f,(k or d*.5)*.86,typ='inbus',washer=washer),(x,y,z))
def umriss(text,h,strich=.55,font=FN,sperr=0.):
    """Wort nur als Umrisslinie (wie auf dem Seitendeckel): Liste (aussen, [innen])"""
    ps,w=text_polys(text,font,h,sperr,4);o=[]
    for a,i in ps:
        g=Polygon(a,i).buffer(0);q=g.difference(g.buffer(-strich,quad_segs=2)).simplify(.03)
        for t in(q.geoms if hasattr(q,'geoms') else [q]):o.append((V3(t.exterior.coords)[:-1],[V3(u.coords)[:-1] for u in t.interiors]))
    return o,w
def schrift(text,h,M,o,mat='dekorw',tiefe=.22,strich=None,sperr=0.,font=FN,mitte=True,sx=1.):
    """schlichtes Wort: strich = Linienbreite des Umrisses, None = voll. M = Spalten (Leserichtung, hoch, Flaechennormale)"""
    ps,w=umriss(text,h,strich,font,sperr) if strich else text_polys(text,font,h,sperr,4);g=join([ext(a,0,tiefe,0,i,k=1,bot=False) for a,i in ps])
    return P((g.xf(t=(-w/2,-h*.36,0) if mitte else (0,0,0)).xf(S=(sx,1,1)).xf(M,o),mat,None))
def naht_(c,b=6.5,ab=4.2,hoch=1.2,nr=None):
    """feine Schuppennaht: c = Punkte auf der Oberflaeche, nr = Flaechennormalen (sonst quer nach aussen), Raupe b breit und hoch mm hoch; jede Schuppe steigt flach an und faellt steil ab"""
    c=V3(c,float);n=np.repeat([[np.sign(c[0,0]),0,0.]],len(c),0) if nr is None else V3(nr,float);m=max(4,int(round(np.sum(np.linalg.norm(np.diff(c,axis=0),axis=1))/ab)));u=np.concatenate([[k,k+.62,k+.90] for k in range(m)]+[[m]])/m;d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(c,axis=0),axis=1))])
    c,n=(np.stack([np.interp(u*d[-1],d,a[:,j]) for j in(0,1,2)],1) for a in(c,n));t=np.gradient(c,axis=0);t/=np.linalg.norm(t,axis=1,keepdims=True);n-=t*np.einsum('ij,ij->i',n,t)[:,None];n/=np.linalg.norm(n,axis=1,keepdims=True);q=np.cross(t,n)
    h=np.tile([.62,1.,.9],m+1)[:len(c)]*hoch;w=np.tile([.90,1.,.98],m+1)[:len(c)]*b/2;h[[0,-1]]=0;Q=np.stack([c+q*(w*x)[:,None]+n*(h*y-.35)[:,None] for x,y in((-1,0),(-.72,.62),(-.26,.97),(.26,.97),(.72,.62),(1,0))],1);g=grid(Q);f=np.einsum('ij,ij->',np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]),np.repeat(n.mean(0)[None],len(g.T),0));return g if f>0 else g.flip()
def auf(p,c,glatt=3):
    """Punkte (y,z) auf die aeusserste rechte Oberflaeche der Baugruppe legen -> (x,y,z), Normalen (geglaettet)"""
    c=V3(c,float);X=np.full(len(c),-1e9);N=np.zeros((len(c),3))
    for g,_,_ in p.it:
        A,B,C=(g.V[g.T[:,k]] for k in(0,1,2));fn=np.cross(B-A,C-A);d=(B[:,1]-A[:,1])*(C[:,2]-A[:,2])-(B[:,2]-A[:,2])*(C[:,1]-A[:,1]);k=np.abs(d)>1e-6;A,B,C,d,fn=A[k],B[k],C[k],d[k],fn[k]
        for i,(y,z) in enumerate(c):
            u=((y-A[:,1])*(C[:,2]-A[:,2])-(z-A[:,2])*(C[:,1]-A[:,1]))/d;v=((B[:,1]-A[:,1])*(z-A[:,2])-(B[:,2]-A[:,2])*(y-A[:,1]))/d;m=np.flatnonzero((u>-1e-6)&(v>-1e-6)&(u+v<1+1e-6))
            if len(m):
                x=A[m,0]+u[m]*(B[m,0]-A[m,0])+v[m]*(C[m,0]-A[m,0]);j=np.argmax(x)
                if x[j]>X[i]:X[i]=x[j];N[i]=fn[m[j]]/np.linalg.norm(fn[m[j]])
    m=X>-1e8;t=np.arange(len(c));X[~m]=np.interp(t[~m],t[m],X[m]);N[~m]=[1,0,0]
    for _ in range(glatt):N[1:-1]=(N[:-2]+2*N[1:-1]+N[2:])/4
    return np.c_[X,c],N/np.linalg.norm(N,axis=1,keepdims=True)
def wort_auf(text,ecken,x,s,strich=.9,tiefe=.22,mat='dekorw'):
    """Wort als feine Umrisslinie; ecken = je Buchstabe vier Punkte (y,z): unten links, unten rechts, oben rechts, oben links in Leserichtung. s = Fahrzeugseite"""
    g=[]
    for ch,q in zip(text,ecken):
        ps,_=text_polys(ch,FN,100.,0.,5);a=V3([p for o,_ in ps for p in o]);lo,hi=a.min(0),a.max(0);q=V3(q,float)
        def m(c):u,v=((V3(c,float)-lo)/(hi-lo)).T;u=u[:,None];v=v[:,None];return (q[0]*(1-u)+q[1]*u)*(1-v)+(q[3]*(1-u)+q[2]*u)*v
        b=min(np.linalg.norm(q[1]-q[0]),np.linalg.norm(q[2]-q[3]));w=float(np.interp(b,[6,16],[.6,1.]))*strich
        for o,i in ps:
            k=Polygon(m(o),[m(c) for c in i]).buffer(0);r=k.difference(k.buffer(-w,join_style='mitre',mitre_limit=2)).simplify(.09)
            for t in(r.geoms if hasattr(r,'geoms') else [r]):
                if t.geom_type=='Polygon' and t.area>.3:g.append(yz(ext(V3(t.exterior.coords)[:-1],0,tiefe,0,[V3(c.coords)[:-1] for c in t.interiors],k=1,bot=False),x))
    g=join(g);return P((g if s>0 else g.mir(),mat,None))
# ---------------------------------------------------------------- Rahmen
def _netz2d(pg):
    """Flaeche mit Loechern in Dreiecke zerlegen (Kanten bleiben erhalten), Umlauf gegen den Uhrzeigersinn"""
    import shapely
    V=[];T=[];n=0
    for q in(pg.geoms if hasattr(pg,'geoms') else [pg]):
        if q.geom_type!='Polygon' or q.area<.02:continue
        c=shapely.get_coordinates(shapely.constrained_delaunay_triangles(q)).reshape(-1,4,2)[:,:3];a=(c[:,1,0]-c[:,0,0])*(c[:,2,1]-c[:,0,1])-(c[:,1,1]-c[:,0,1])*(c[:,2,0]-c[:,0,0]);c[a<0]=c[a<0][:,::-1];c=c[np.abs(a)>1e-4];V.append(c.reshape(-1,2));T.append(np.arange(len(c)*3).reshape(-1,3)+n);n+=len(c)*3
    return (np.concatenate(V),np.concatenate(T)) if V else (np.zeros((0,2)),np.zeros((0,3),int))
def kanten(g,ang=40,flach=8.):
    """Flaechen bleiben eben beleuchtet, nur die schmalen Kantenstreifen runden ab: Eckennormalen nach der Groesse der zusammenhaengenden Flaeche gewichtet"""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    g=clean(Geo(g.V,g.T),1e-3);T=g.T;m=len(T);Q=g.V[T];fn=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);ar=np.linalg.norm(fn,axis=1)+1e-12;f=fn/ar[:,None]
    a=T.ravel();b=np.roll(T,-1,1).ravel();c1=(np.arange(3*m)//3)*3+(np.arange(3*m)+1)%3;key=np.minimum(a,b)*len(g.V)+np.maximum(a,b);o=np.argsort(key,kind='stable');k=np.flatnonzero(key[o][1:]==key[o][:-1]);p,q=o[k],o[k+1];co=np.einsum('ij,ij->i',f[p//3],f[q//3])
    r=co>math.cos(rad(flach));_,reg=connected_components(coo_matrix((np.ones(r.sum()),(p[r]//3,q[r]//3)),shape=(m,m)),directed=False);gr=np.bincount(reg,ar)[reg]
    r=co>math.cos(rad(ang));p,q=p[r],q[r];sd=a[p]==a[q];A=np.concatenate([p,c1[p]]);B=np.concatenate([np.where(sd,q,c1[q]),np.where(sd,c1[q],q)]);_,lab=connected_components(coo_matrix((np.ones(len(A)),(A,B)),shape=(3*m,3*m)),directed=False)
    w=(gr**2*ar).repeat(3)/gr.max()**2;N=np.stack([np.bincount(lab,w*f[:,j].repeat(3)) for j in(0,1,2)],1);N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-12;return Geo(g.V,T,None,N[lab].reshape(m,3,3))
def fasenplatte(aussen,loecher=(),fase=(12.,7.),dicke=30.,xf=0.,fl=(7.,5.),step=30.,rund=1.4,boden=True,hf=None,fuss=None):
    """geschmiedete Platte: Umriss (y,z) mit sauberer Fase. fase/fl = (Breite, Tiefe) am Umriss und an den Fenstern, rund = Kantenrundung, xf = Aussenflaeche x (Zahl oder f(y)), hf = Zusatzhoehe f(y,z), fuss = (z oben, z unten, Anteil): darunter ist die Fase nur noch so breit"""
    import shapely
    A=Polygon(aussen).buffer(0);L=[Polygon(q).buffer(0) for q in loecher];r=rund;S=[]
    for t in range(4):                                                                 # Rand, Fasenanfang, Fasenende aussen/innen
        def d(k):b,h=k;q=r*h/b;return [(0,-h-r*.9),(.42*r,-h-.05*r),(b-r,-q),(b+r*1.1,0.)][t]
        a,ha=d(fase);b,hb=d(fl);g=A.buffer(-a,join_style='mitre',mitre_limit=3) if a else A
        if fuss and a:
            zo,zu,fz=fuss;k=A.buffer(-a*fz,join_style='mitre',mitre_limit=3);lo=g.intersection(LineString([(-900,zo),(900,zo)]));lu=k.intersection(LineString([(-900,zu),(900,zu)]))
            g=unary_union([g.intersection(box(-900,zo,900,2000)),k.intersection(box(-900,-900,900,zu)),unary_union([lo,lu]).convex_hull.intersection(k)]).buffer(1e-3)
        if L:g=g.difference(unary_union([q.buffer(b,quad_segs=4) if b else q for q in L]))
        S.append((shapely.segmentize(g.simplify(.02),step),A.buffer(-a-.02,join_style='mitre',mitre_limit=3),ha,hb))
    gs=[];X=xf if callable(xf) else (lambda y:np.full(np.shape(y),float(xf)))
    def hoehe(V,i):
        """Hoehe je Punkt: liegt er auf Rand i oder i+1, aussen oder am Fenster?"""
        P_=shapely.points(V);h=np.zeros(len(V));best=np.full(len(V),1e9)
        for g,_,ha,hb in S[i:i+2]:
            db=shapely.distance(g.boundary,P_);inn=np.zeros(len(V),bool)
            if L:inn=np.min([shapely.distance(q,P_) for q in L],0)<shapely.distance(A.exterior,P_)*(fl[0]/max(fase[0],1e-3)) if fase[0] else np.ones(len(V),bool)
            k=db<best-1e-7;h[k]=np.where(inn,hb,ha)[k];best=np.minimum(best,db)
        return h
    for i in range(3):
        V,T=_netz2d(S[i][0].difference(S[i+1][0]))
        if len(T):gs.append(Geo(np.c_[V,hoehe(V,i)],T))
    for q in(S[3][0].geoms if hasattr(S[3][0],'geoms') else [S[3][0]]):
        if q.geom_type=='Polygon' and q.area>1:gs.append(fluche(V3(q.exterior.coords)[:-1],0.,[V3(u.coords)[:-1] for u in q.interiors],step))
    g0=S[0][0]
    for q in(g0.geoms if hasattr(g0,'geoms') else [g0]):
        for k,u in enumerate([q.exterior]+list(q.interiors)):
            c=V3(u.coords)[:-1];c=ccw(c) if k==0 else ccw(c)[::-1];h=hoehe(c,0);gs.append(grid(np.stack([np.c_[c,np.full(len(c),-dicke)],np.c_[c,h]],1),True,False))
        if boden:V,T=_netz2d(q);gs.append(Geo(np.c_[V,np.full(len(V),-dicke)],T[:,::-1]))
    g=join([Geo(q.V,q.T) for q in gs]);V=g.V;h=V[:,2]+(hf(V[:,0],V[:,1])*(V[:,2]>-dicke+.1) if hf else 0);return kanten(Geo(np.c_[X(V[:,0])+h,V[:,0],V[:,1]],g.T))
def ausschneiden(g,ecken,x0,x1):
    """Tasche aus einem geschlossenen Koerper: Vieleck (y,z), Tiefe x0..x1; das Ergebnis behaelt harte Kanten"""
    import manifold3d as m3
    def fest(V,T):
        V=np.round(V,3);u,i=np.unique(V,axis=0,return_inverse=True);T=i.reshape(-1)[T];T=T[(T[:,0]!=T[:,1])&(T[:,1]!=T[:,2])&(T[:,0]!=T[:,2])];return m3.Manifold(m3.Mesh(vert_properties=np.ascontiguousarray(u,np.float32),tri_verts=np.ascontiguousarray(T,np.uint32)))
    a=fest(g.V,g.T);q=ccw(V3(ecken,float));n=len(q);V=np.concatenate([np.c_[np.full(n,x0),q],np.c_[np.full(n,x1),q]]);C=np.concatenate([V,[[x0,*q.mean(0)],[x1,*q.mean(0)]]]);T=[]
    for i in range(n):j=(i+1)%n;T+=[(i,j,n+j),(i,n+j,n+i),(2*n,j,i),(2*n+1,n+i,n+j)]
    b=fest(C,V3(T).astype(int));k=a-b
    if k.is_empty() or k.volume()<=0:raise ValueError('Tasche: Koerper nicht geschlossen')
    m=k.to_mesh();return kanten(Geo(np.asarray(m.vert_properties,float)[:,:3],np.asarray(m.tri_verts,int)))
XR=[(-200,105),(-60,103),(60,101),(165,99),(207,92),(294,45.2),(340,34.5)]                # halbe Rahmenbreite aussen ueber y (Draufsicht)
def xaussen(y):q=V3(XR,float);y=np.asarray(y,float);return (np.interp(y-7,q[:,0],q[:,1])+np.interp(y,q[:,0],q[:,1])+np.interp(y+7,q[:,0],q[:,1]))/3
R_HAUPT=[(312,880),(172,820),(99,785),(22,746),(8,728),(-118,503),(-150,476),(-175,436),(-174,412),(-129,341),(-124,326),(-115,297),(-111,264),(-49,264),(-49,293),(-66,306),(-88,336),(-97,364),(-99,386),(-88,408),(-68,424),(108,502),(112,538),(99,537),(-9,492),(-32,479),(-66,481),(77,690),(152,722),(156,722),(300,815),(326,834)]
R_HR=[0,30,30,20,20,20,20,25,16,8,12,14,9,9,8,20,24,24,18,18,20,4,2,18,26,14,8,14,8,2,2,6]
R_FRONT=[(301,811),(155,716),(147,640),(137,566),(111.5,538),(106,500),(103,452),(105,436),(131,435),(155,515),(205,688),(334,809),(325,830)]
R_FR=[2,8,10,18,3,3,3,6,6,10,20,2,2]
R_PLATTE=[(-106,358),(-108,392),(-90,418),(-66,434),(104,508),(108,470),(104,452),(86,441),(72,406),(59,381),(36,406),(8,411),(-10,423),(-46,418),(-74,406),(-88,390),(-94,366)]
SCHLITZ=[[(30,655),(1,648),(-41,579),(-11,589)],[(-15,573),(-53,565),(-120,464),(-82,472)]]
TASCHE=[(49,724),(38,716),(1,648),(-41,579),(-11,589),(28,650),(56,684)]
def _haupt(ta):
    g=fasenplatte(fillet(R_HAUPT,R_HR,16,True),[V3(ta.exterior.coords)[:-1],fillet(SCHLITZ[1],7,24,True)],(15.,9.),31.,xaussen,(6.,4.6),fuss=(352.,334.,.36))
    return ausschneiden(g,[(-215,384),(-117,384),(-111,418),(-117,466),(-140,496),(-215,496)],55.,92.6)                # Platz fuer das Auge der Schwinge
@cached
def rahmenseite(stand=6):
    """geschmiedete Rahmenplatte rechts aus drei Stuecken: Haupttraeger mit Schlitzen und schraeger Tasche, vorderer Holm (V-Fuge dazwischen), zurueckgesetzte Motorplatte"""
    p=P();ta=Polygon(TASCHE).union(Polygon(SCHLITZ[0])).buffer(-5,quad_segs=4).buffer(5,quad_segs=4)
    p.add(_haupt(ta),'lack')
    p.add(fasenplatte(fillet(R_FRONT,R_FR,16,True),(),(13.,8.5),31.,xaussen),'lack')
    p.add(fasenplatte(fillet(R_PLATTE,[3,3,3,3,3,3,14,12,12,8,8,14,12,12,18,18,3],16,True),(),(4.,3.),16.,lambda y:xaussen(y)-10.5),'lack')
    # schraeger Taschenboden bis zur Oberkante des ersten Schlitzes
    q=ta.buffer(1.5).difference(Polygon(fillet(SCHLITZ[0],7,24,True)).buffer(.3));V,T=_netz2d(q);t=np.clip((722-V[:,1]+(49-V[:,0])*.15)/85.,0,1);p.add(Geo(np.c_[xaussen(V[:,0])-3.4-19*t,V],T),'lack');return p
@cached
def _kopf():
    u=V3([0,-.42262,.90631]);q=V3([0,346.2,791.5]);o=q+u*121.;KN=fillet([(334,806),(322,846),(300,880),(262,862),(232,843),(236,806),(290,790)],[10,10,10,6,6,10,10],24,True)
    kopf=lambda x,y,z:smin(s_cyl(x,y,z,q,o,27.5,2.5),smax(s_poly(y,z,KN),np.abs(x)-np.interp(y,[230,300,334],[66,38,28]),3.),9);return sdf_geo(kopf,(-78,228,755),(78,366,930),3.2,tris=3400)
def rahmen():
    p=rahmenseite().both()
    # Steuerkopfrohr und Kopfstueck zwischen den Platten
    u=V3([0,-.42262,.90631]);q=V3([0,346.2,791.5]);o=q+u*121.
    p.add(_kopf(),'lack')
    for c,s in((o,1),(q,-1)):p.add(lathe([(29.5,-9),(29.5,-1.4),(28.6,-.6),(18,-.6)],36,.8).xf(aim(u*s),c),'bruenier')
    # Quertraeger: Schwingenlager, Motor oben, Federbein, vorn unten, Batterieboden
    for y,z,r,L in((-24,670,11,76),(68,433,9,74),(33,421,9,74),(-68,281,10,74),(190,700,15,66),(-108,470,13,74)):p.add(rev([(0,-L),(r,-L),(r,L),(0,L)] if L==76 else [(r,-L),(r,L)],24).xf(AX,(0,y,z)),'lack')
    p.add(rev([(9,-64),(23,-64),(24,-63),(24,51),(23,52),(9,52)],28).xf(AX,(0,-150,425)),'lack');p.add(rev([(9,-74),(9,74)],18).xf(AX,(0,-150,425)),'stahl')
    # Aufnahme des Federbeins: zwei Laschen am Quertraeger, durchgehende Schraube mit Mutter
    la=P();la.add(yz(ext(V3(LineString([(-24,670),(-60,678)]).buffer(13.5,quad_segs=6).exterior.coords)[:-1],0,5.5,1.2,k=1),17.4),'lack');p+=la.both();p+=onx(bolt(10,16,7,typ='inbus'),(22.9,-60,678));p+=onx(bolt(10,16,8,typ='mutter',ueber=4),(-22.9,-60,678),-1)
    # Schweissnaehte: feine Schuppen im Rahmenlack, auf der wirklichen Oberflaeche
    na=P();rs=rahmenseite()
    for w,b_ in(([(296,807),(250,778),(205,748),(162,720)],5.),([(96,528),(101,518),(105,504),(107,488)],7.),([(107,488),(105.4,470),(104.6,454)],6.)):
        c,nn=auf(rs,resample(V3(w,float),max(4,int(np.linalg.norm(V3(w[0])-V3(w[-1]))/5))));na.add(naht_(c,b_,nr=nn),'lack')
    p+=na.both()
    # dunkles Blech hinter der Naht zwischen oberem und unterem Holm: man schaut nicht in den Akkuraum
    w=resample(V3([(292,804),(250,778),(205,748),(162,720),(143,703)],float),12);d=np.gradient(w,axis=0);d/=np.linalg.norm(d,axis=1,keepdims=True);Q=np.stack([np.c_[xaussen(w[:,0])-13.,w+np.c_[-d[:,1],d[:,0]]*h] for h in(12,-9)],1);g=schale(Q,1.2);g=g if (g.V[g.T[0]].mean(0)*0+np.cross(g.V[g.T[0,1]]-g.V[g.T[0,0]],g.V[g.T[0,2]]-g.V[g.T[0,0]]))[0]>0 else schale(Q[::-1],1.2);p+=P((g,'kasten',None)).both()
    # Schwingenlager: silberner Bolzen, fast buendig in einem runden Spiegel
    ax=P();fx=float(xaussen(-150));ax.add(lathe([(18.6,-10),(18.6,-.7),(17.6,.1),(16.8,.1),(16.7,-.6),(0,-.6)],44,.2).xf(AX,(fx,-150,425)),'lack');ax.add(lathe([(16.3,-2),(16.3,2.2),(15.,3.2),(9.4,3.2),(8.6,2.4),(8.2,-.4),(0,-.4)],40,.4).xf(AX,(fx,-150,425)),'gabelalu');ax.add(rev([(5.4,-.4),(5.4,1.4),(4.6,2.),(0,2.)],16).xf(AX,(fx,-150,425)),'schraube');p+=ax.both()
    s=P();xx=lambda y,d=0:float(xaussen(y))-d
    # zurueckgesetzte Motorplatte (Platte liegt 10,5 mm tiefer), vorderer Holm
    for y,z,d,t in((207,746,8,5.5),(70,432,8,10.5),(35,420,8,10.5)):s+=inbus(d,y,z,xx(y,t))
    # Holmschraube in runder Senkung: Ring steht als Fase, Kopf liegt tief
    s.add(lathe([(13.6,-3),(13.2,.9),(12.,2.5),(11.,2.5),(10.2,.35),(0,.35)],32,.3).xf(AX,(xx(-49),-49,453)),'lack');s+=inbus(8,-49,453,xx(-49,-.35),16,4.4,washer=False)
    # Fuss: Klemmschraube auf der Platte, Schraube im schraegen Langloch
    s+=inbus(10,-70,281,xx(-70),19,6);la_=LineString([(-107.5,314.5),(-98.5,329.5)]);lo_=la_.buffer(9.6,quad_segs=6);li_=la_.buffer(7.4,quad_segs=6)
    s.add(yz(ext(V3(lo_.exterior.coords)[:-1],-9,.5,.5,[V3(li_.exterior.coords)[:-1]],k=1,bot=False),xx(-104)),'lack');s.add(yz(ext(V3(li_.exterior.coords)[:-1],-9,.06,.02,k=1,bot=False),xx(-104)),'plastik');s+=inbus(8,-103,322,xx(-104),14,5)
    p+=s.both();return p
def akkufach():
    """Halteblech unter dem Akku, fest am Rahmen"""
    B=fillet([(150,470),(-70,470),(-86,455),(90,455)],3,20,True);return P((ext(B,-72,72,1.5,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'plastik',None))
AKK=V3([0,89.,712.5]);AKT=unit(V3([0,138.,-45.]));AKN=V3([0,-AKT[2],AKT[1]])                # Mitte der Oberkante, laengs, hoch
def akku():
    """Akku als eigenes Teil (herausnehmbar): Kasten, abgesetzter Kopf, Tragegriff, Anzeigefeld, Ladebuchse links, zwei orange Stecker"""
    p=P();U=V3([[0,0,1.],[1,0,0],[0,1,0]]);K=fillet([(158,690),(20,735),(-88,505),(-66,472),(100,472),(150,560)],[6,6,10,8,12,14],20,True);p.add(ext(K,-62,62,3,k=2).xf(U),'kasten')
    for x in(-32,0,32):p.add(ext(rrect(16,150,5),0,2.2,1.,k=1).xf(aim((0,-.905,.425),(0,.425,.905)),(x,-24,640)),'kasten')
    q=lambda a,b,x=0.:AKK+AKT*a+AKN*b+V3([x,0,0]);k=fillet([q(a,b)[1:] for a,b in((-60,-1),(62,-1),(54,36),(-50,36))],[2,2,9,9],24,True);p.add(ext(k,-52,52,5,k=2).xf(U),'plastik')
    for s_ in(1,-1):
        for a in(-46,46):p+=onx(bolt(4,8,2.2,typ='inbus',washer=False),q(a,-10,s_*62.),s_)
    M=np.stack([V3([1.,0,0]),AKT,AKN],1);M[:,0]*=1 if np.linalg.det(M)>0 else -1
    p.add(ext(rrect(58,20,4),0,1.6,.6,k=1,bot=False).xf(M,q(-30,35.8)),'schwarz');p.add(rev([(6,0),(6,1.4),(5,2.2),(0,2.2)],18).xf(aim(AKN),q(-30,37.2,-18)),'gabelalu')
    for x in(-2,6,14,22):p.add(ext(rrect(4,9,1),0,.5,.1,k=1,bot=False).xf(M,q(-30,37.4,x)),'dekorw')
    # Tragegriff: Gurt quer ueber dem Kopf, rotes Feld mit Schriftzug
    w=spline([(-46,35),(-44,48),(-26,59),(0,62),(26,59),(44,48),(46,35)],17);Q=np.stack([np.stack([q(8+c,b,x) for c in np.linspace(-13,13,3)]) for x,b in w]);g=schale(Q,2.6);Vn=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);vo=np.einsum('ij,ij->i',g.V[g.T[:,0]]-AKK,Vn).sum();p.add(g if vo>0 else g.flip(),'gummi')
    b=spline([(-31,55.6),(-20,60.6),(0,63.0),(20,60.6),(31,55.6)],13);Q=np.stack([np.stack([q(8+c,b_,x) for c in np.linspace(-10.5,10.5,3)]) for x,b_ in b]);g=schale(Q,.9);Vn=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);vo=np.einsum('ij,ij->i',g.V[g.T[:,0]]-AKK,Vn).sum();p.add(g if vo>0 else g.flip(),'rot')
    w=schrift('E RIDE PRO',8.6,np.stack([V3([-1.,0,0]),-AKT,AKN],1),V3([0,0,0]),tiefe=.25,sperr=.2);W=P()
    for g,m,_ in w.it:
        d=g.V@AKT;x=g.V[:,0];h=np.interp(np.abs(x),[0,10,20,31],[63.0,62.4,60.6,55.6])+g.V@AKN+.1;W.add(Geo(V3([q(8,0,0)])+np.outer(d,AKT)+np.outer(h,AKN)+np.c_[x,x*0,x*0],g.T),m)
    p+=W
    for s_ in(1,-1):p+=schrift('E RIDE PRO',13,np.stack([V3([0,s_*1.,0]),V3([0,0,1.]),V3([s_*1.,0,0])],1),V3([s_*62.,34.,556.]),strich=.8,sperr=.5)
    # Ladebuchse links mit Kappe
    p.add(lathe([(0,-1),(11,-1),(11,3),(9.6,4),(8.6,4),(8.2,1.4),(0,1.4)],24,.6).xf(aim((-1,0,0)),q(26,17,-51.8)),'bruenier');p.add(rev([(6.4,1),(6.4,5),(5.4,6),(0,6)],18).xf(aim((-1,0,0)),q(26,17,-51.8)),'gummi')
    # zwei Stecker, Leitungen rot und schwarz
    for x,a in((24,40),(-6,44)):
        p.add(ext(rrect(21,17,3),0,46,1.6,k=1).xf(aim((-1,0,0),AKN),q(a,46,x+18)),'zeiger')
        for d,m in((5,'rot'),(-5,'kabel')):p.add(tube(spline([q(a+d,46,x+17),q(a+d,46,x+30),q(a+d+8,38,x+38 if x>0 else x+34),q(a+d+12,20,x+30),q(62+d*.4,8,x+16)],9),3.1,7),m)
    return p
SD=[(147,706),(80,680),(-57,484),(-30,484),(-8,496),(97,541),(133,569)]                 # Seitendeckel (Fenster minus Luft)
WR=[[(-18.4,500.4),(13.9,509.9),(43.5,566.8),(26.5,563.4)],[(20.0,515.5),(41.2,522.1),(61.6,570.2),(45.5,567.1)],[(43.0,522.8),(47.6,524.7),(65.8,570.8),(62.4,569.8)],[(49.2,525.2),(64.4,532.3),(79.0,572.2),(67.2,570.8)],[(66.4,533.3),(82.1,539.1),(91.9,573.3),(81.1,571.6)],[(83.6,539.2),(93.5,542.2),(102.3,574.4),(93.9,572.8)],[(94.3,543.),(103.3,545.5),(108.2,575.5),(103.1,574.2)],[(104.5,547.7),(111.8,550.),(115.,576.5),(108.6,575.3)]]   # rechts: grosses E hinten unten, kleines O vorn oben
def _wl():
    """links: kleines E vorn, grosses O hinten; gerade Buchstaben, Breiten aus dem Foto"""
    u=lambda y,x=0:(y,517.+.385*y-x);o=lambda y:(y,568.5+.115*y);W=((105,94.5),(93.4,87.2),(86.6,84.4),(83.4,75.),(73.8,60.8),(57.4,45.4),(43.4,24.2),(22.6,-7.));return [[u(a+.8),u(b+.8),o(b),o(a)] for a,b in W]
def seitendeckel():
    p=P();o=fillet(SD,[5,10,5,10,20,14,10],20,True);p.add(yz(platte(o,-3,0,.8,1,(),26.),86),'plastik');p=p.both()
    # schlichtes Wort als feine Umrisslinie
    p+=wort_auf('ERIDEPRO',WR,86.,1);p+=wort_auf('ERIDEPRO',_wl(),86.,-1);return p
# ---------------------------------------------------------------- Motor, Unterfahrschutz
@cached
def motor():
    p=P()
    # Gehaeuse quer, Kuehlrippen in der Mitte
    pr=[(0,-60),(76,-60),(82,-56),(82,-52)]
    for x in np.arange(-48,49,12.):pr+=[(82,x-4.6),(78.6,x-3.8),(78.6,x+3.8),(82,x+4.6)]
    pr+=[(82,52),(82,56),(76,60),(0,60)];p.add(rev(pr,-36).xf(AX,MOT),'kasten')
    for s in(1,-1):
        q=P();R=43. if s>0 else 42.
        # glatte Glocke D 170, nach aussen hohl gewoelbt
        q.add(lathe([(74,-24),(83.6,-24),(85,-22.6),(85,-13.5),(83.4,-12),(79,-11.2),(70,-8.6),(60,-4.6),(52,-1.),(47.6,1.4),(R+1.6,1.8),(R+.8,.8),(R+.8,-1)],52,.6),'plastik')
        for k in range(8):                                                             # flache Segmentfelder am Rand
            a=np.linspace(rad(45*k+5),rad(45*k+40),7);o=np.concatenate([np.c_[82*np.cos(a),82*np.sin(a)],np.c_[62*np.cos(a),62*np.sin(a)][::-1]]);q.add(ext(fillet(o,3,40,True),-12,-4.4,1.,k=1,bot=False),'plastik')
        if s>0:
            q.add(lathe([(R,-3),(R,4.6),(R-1.2,6),(0,6)],48,.5),'plastik')
            for k in range(8):a=rad(45*k+22.5);q+=bolt(4,6.6,2.4,typ='inbus',washer=False).xf(t=(35*math.cos(a),35*math.sin(a),6))
        else:                                                                          # links: Ring und erhabenes Muster, alles schwarz
            q.add(lathe([(R+3.,-1),(R+3.,5),(R+1.8,6.4),(R-1.2,6.4),(R-2.6,5),(R-3.4,2.6),(0,2.6)],48,.5),'plastik')
            for r0,r1,a0,a1 in((30.5,34.5,12,78),(30.5,34.5,102,168),(30.5,34.5,192,258),(30.5,34.5,282,348)):
                a=np.linspace(rad(a0),rad(a1),8);q.add(ext(np.concatenate([np.c_[r1*np.cos(a),r1*np.sin(a)],np.c_[r0*np.cos(a),r0*np.sin(a)][::-1]]),1,4.,.6,k=1,bot=False),'plastik')
            for a in(0,90,180,270):q.add(ext(rrect(13,3.4,.8),1,4.,.6,k=1,bot=False).xf(rotm((0,0,1),a),(30*math.cos(rad(a)),30*math.sin(rad(a)),0)),'plastik')
            for v,L_ in((-15,26),(-9,36),(-3,30),(3,30),(9,36),(15,26)):q.add(ext(rrect(L_,3.,.8),1,3.8,.6,k=1,bot=False).xf(rotm((0,0,1),28),(-math.sin(rad(28))*v,math.cos(rad(28))*v,0)),'plastik')
        p+=onx(q,MOT+[s*80,0,0],s)
    return p
def motor_schrift():
    """nur der rechte Deckel traegt das Wort"""
    return schrift('E RIDE PRO',9.6,np.stack([V3([0,1.,0]),V3([0,0,1.]),V3([1.,0,0])],1),MOT+[86.,0,0],'gabelalu',.3)
def riemenkasten():
    """Zahnriemen-Abdeckung links, Riemenscheibe hinter der Schwingenachse, Zwischenwelle"""
    g=Point(-150,425).buffer(77,quad_segs=12).union(Point(-33,371).buffer(50,quad_segs=10)).convex_hull;o=V3(g.exterior.coords)[:-1];p=P()
    p.add(ext(o,-63,-40,4,k=2).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'plastik');p.add(ext(V3(Point(-150,425).buffer(70,quad_segs=12).exterior.coords)[:-1]*[-1,1],63,66,2,k=1,bot=False).xf(V3([[0,0,-1.],[-1,0,0],[0,1,0]])),'plastik')
    for a in(60,100,140,180):p+=onx(bolt(5,9,3,typ='inbus',washer=False),(-63,-150+72*math.cos(rad(a)),425+72*math.sin(rad(a))),-1)
    return p
U_A=[(152,422),(112,344),(72,298),(26,259),(-66,259)];U_I=[(-54,279),(4,289),(24,306),(47,336),(68,378),(82,412),(100,440)];U_X=36.;U_B=83.
def _wanne():
    """Bahn der Mittelplatte (y,z) mit Aussennormale und dazu die Aussenkante der Schraegen (Fachwerkplatte)"""
    w=fillet([(0,)+q for q in U_A],[0,34,34,34,0],8)[:,1:];d=np.concatenate([[0],np.cumsum(np.linalg.norm(np.diff(w,axis=0),axis=1))]);s=np.linspace(0,d[-1],27);w=np.stack([np.interp(s,d,w[:,k]) for k in(0,1)],1)
    t=np.gradient(w,axis=0);t/=np.linalg.norm(t,axis=1,keepdims=True);n=np.c_[-t[:,1],t[:,0]];n*=np.sign(n[0,0]);i=np.interp(s,[0,232,281,s[-1]],[28,24,8,5]);return s,w,n,w-n*i[:,None]
def unterfahrschutz():
    """Wanne aus einem gekanteten Blech: geschlossene Mittelplatte mit vier Schrauben, je Seite eine Schraege mit einer Lochreihe, daran die senkrechte Fachwerkplatte"""
    import shapely
    s,w,n,k_=_wanne();f=lambda a,x:np.stack([np.interp(x,s,a[:,j]) for j in range(a.shape[1])],1);p=P();D=3.6;L=s[-1]
    C=np.c_[np.full(len(s),U_X),w];B=np.c_[np.full(len(s),U_B),k_];nc=np.c_[np.zeros(len(s)),n];ns=np.cross(B-C,np.gradient(C,axis=0));ns/=np.linalg.norm(ns,axis=1,keepdims=True);ns*=np.sign(ns[0,0]);nf=nc+ns;nf/=np.einsum('ij,ij->i',nf,nc)[:,None]
    W=54.;H=[rrect(22,25,4.5,30,(W*.52,c)) for c in(33,77,121,165,207,247)];H2=[rrect(23.6,26.6,5.3,30,(W*.52,c)) for c in(33,77,121,165,207,247)]
    seg=lambda h:V3(shapely.segmentize(Polygon(h),9.).exterior.coords)[:-1]
    def lage(u,t,h):a=(u/W)[:,None];return f(C,t)*(1-a)+f(B,t)*a+(f(nf,t)*(1-a)+f(ns,t)*a)*h
    rand=lambda u0,u1:Polygon(np.r_[np.c_[np.full(27,u0),s],np.c_[np.full(27,u1),s[::-1]]])
    def dreh(g,m):
        v=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]).sum(0);return g if v@V3(m)>0 else g.flip()
    q=[];H=[seg(h) for h in H];H2=[seg(h) for h in H2]
    V,T=_netz2d(rand(0,W).difference(unary_union([Polygon(h) for h in H2])));q.append(dreh(Geo(lage(V[:,0],V[:,1],0.),T),(1,1,-1)))
    V,T=_netz2d(rand(0,W).difference(unary_union([Polygon(h) for h in H])));q.append(dreh(Geo(lage(V[:,0],V[:,1],-D),T),(-1,-1,1)))
    for a,b in zip(H,H2):
        a=ccw(a);m=ccw(b);m=V3([m[np.argmin(np.linalg.norm(m-c,axis=1))] for c in a]);r=[lage(m[:,0],m[:,1],0.),lage(a[:,0],a[:,1],-.9),lage(a[:,0],a[:,1],-D)];g=grid(np.stack(r,1),True,False);c=g.V.mean(0);v=np.cross(g.V[g.T[:,1]]-g.V[g.T[:,0]],g.V[g.T[:,2]]-g.V[g.T[:,0]]);q.append(g if np.einsum('ij,ij->i',v,c-g.V[g.T[:,0]]).sum()>0 else g.flip())
    for t0 in(0.,L):u=np.linspace(0,W,3);q.append(dreh(grid(np.stack([lage(u,np.full(3,t0),0.),lage(u,np.full(3,t0),-D)],1)),(0,-w[1,0]+w[0,0],-w[1,1]+w[0,1]) if t0==0 else (0,-1,0)))
    q.append(dreh(grid(np.stack([lage(np.full(27,W),s,0.),lage(np.full(27,W),s,-D)],1)),(1,-1,1)));p.add(join(q),'plastik');p=p.both()
    c=np.c_[np.full(27,U_X),w];ci=c-nf*D;g=join([dreh(grid(np.stack([c,c*[-1,1,1]],1)),(0,1,-1)),dreh(grid(np.stack([ci,ci*[-1,1,1]],1)),(0,-1,1))]+[dreh(grid(V3([[c[j],c[j]*[-1,1,1]],[ci[j],ci[j]*[-1,1,1]]])),m) for j,m in((0,(0,1,2)),(-1,(0,-1,0)))]);p.add(g,'plastik')
    for t0 in(15.,128.):                                                               # vier silberne Schrauben, dahinter je ein Quersteg
        o=f(np.c_[w,n],V3([t0]))[0];c=V3([0,o[0],o[1]]);m=V3([0,o[2],o[3]]);p.add(ext(rrect(68,20,3),-9,-D-.1,1.,k=1).xf(np.stack([V3([1.,0,0]),np.cross(m,[1.,0,0]),m],1),c),'bruenier')
        for x in(-21,21):p+=bolt(8,15,4.6,typ='inbus').xf(aim(m),c+[x,0,0])
    # Fachwerkplatte: Dreiecke im Zickzack, hinten ein langer Schlitz
    k=V3(list(map(tuple,k_))+U_I);g=Polygon(k).buffer(0);inn=g.buffer(-6.);I=V3(U_I[::-1],float);a=f(k_,V3([4,50,94,138,180,220]));b=resample(I[:-1],6);Lo=[]
    for i in range(5):
        for t in([a[i],a[i+1],b[i]],[b[i],b[i+1],a[i+1]]):
            z=Polygon(t).buffer(-2.7).intersection(inn)
            if not z.is_empty and z.geom_type=='Polygon' and z.area>35:Lo.append(V3(z.buffer(-1.8,quad_segs=2).buffer(1.8,quad_segs=2).simplify(.1).exterior.coords)[:-1])
    z=g.buffer(-4.6).intersection(box(-50,0,2,400)).buffer(-1.8).buffer(1.8,quad_segs=3).simplify(.1);Lo+=[V3(t.exterior.coords)[:-1] for t in(z.geoms if hasattr(z,'geoms') else [z]) if t.area>60];q=P();q.add(yz(ext(V3(g.simplify(.05).exterior.coords)[:-1],-3.2,3.2,1.1,Lo,k=1),U_B),'plastik')
    q+=inbus(6,118,424,86.2,11);q+=inbus(6,-59,270,86.2,10);p+=q.both()
    # oranges Motorkabel hinter dem Fachwerk
    for x,m in((30,'zeiger'),(10,'zeiger'),(-12,'kabel')):p.add(tube([(x,152,432),(x+4,112,402),(x+8,80,364),(x+4,44,350)],6.2,10,fil=26),m)
    return p
# ---------------------------------------------------------------- Steuergeraet
SGU=unit(V3([0,30.,265.]));SGN=unit(V3([0,265.,-30.]));SGM=V3([0,204.,547.])        # Laengsachse, Blick nach vorn, Mitte Vorderflaeche
def steuergeraet():
    M=np.stack([V3([1.,0,0]),SGN,SGU],1);p=P();o=[];w=54.;n=30;t=2*w/n                    # Kontur (x, vorn), entlang der Laengsachse extrudiert
    for i in range(n):x=-w+i*t;o+=[(x+t*.16,-8.),(x+t*.24,0.),(x+t*.70,0.),(x+t*.78,-8.)]
    o=V3([(-w,-26),(w,-26)]+o[::-1]);p.add(ext(o,-133,133,.5,k=1).xf(M,SGM),'kasten')
    p.add(ext(rrect(100,246,4),0,17,1.5,k=1).xf(np.stack([V3([1.,0,0]),SGU,-SGN],1),SGM-SGN*25.5),'plastik')
    p+=schrift('E RIDE PRO',16.5,np.stack([V3([-1.,0,0]),SGU,SGN],1),SGM+SGN*.05-SGU*24,'gabelalu',.5,sperr=.3)
    q=P()
    for a in(-112,-70,-20,30,80,118):q+=onx(bolt(4,7,2.6,typ='inbus',washer=False),SGM+SGU*a-SGN*16+[54,0,0])
    # Halter zum Rahmen oben und unten
    q.add(yz(ext(fillet([(212,488),(176,482),(150,500),(146,480),(180,458),(208,466)],5,24,True),0,3.5,.8,k=1),54.5),'plastik');q+=inbus(6,187,473,58,12);q.add(yz(ext(fillet([(218,690),(176,712),(170,698),(196,668),(214,668)],5,24,True),0,3.5,.8,k=1),54.5),'plastik');q+=inbus(6,204,680,58,11);p+=q.both()
    for x,y in((-34,0),(-10,0),(16,1),(38,0)):                                              # Stecker und dicke Kabel oben
        p.add(ext(rrect(17,20,3),0,24,1.5,k=1).xf(aim(SGU,(0,1,0)),SGM+SGU*132-SGN*17+[x,0,0]),'plastik');b=SGM+SGU*154-SGN*17+[x,0,0];p.add(tube([b,b+SGU*22,V3([x*.8,196,752]),V3([x*.55,214,798])],4.6 if y==0 else 3.4,10,fil=16),'kabel')
    return p
# ---------------------------------------------------------------- Heckrahmen (lange Bank)
H_K=kreis_an(kreis_an([(-141,747),(-304,794),(-450,831),(-580,866),(-584,846),(-450,803),(-316,752),(-235,706),(-186,660),(-160,632)],(-98,568),14,190,372,8)+[(-88,592),(-138,674),(-141,694),(-126,710),(-20,713)],(-4,727),14,270,450,8)
H_X=[(-590,60),(-450,76),(-300,86),(-141,91),(10,96)]
@cached
def heckholm(stand=2):
    A=fillet(H_K,[10,60,80,2,2,90,90,60,40,20]+[0]*8+[6,14,12,14,4]+[0]*8,16,True);x=lambda y:np.interp(y,V3(H_X)[:,0],V3(H_X)[:,1]);p=P();p.add(fasenplatte(A,(),(6.5,4.),13.,x),'lack');return p
def heckrahmen():
    p=heckholm();xo=lambda y:float(np.interp(y,V3(H_X)[:,0],V3(H_X)[:,1]));p+=inbus(10,-4,727,xo(-4)-.4,21,5.5);p+=inbus(10,-98,568,xo(-98)-.4,21,5.5);p=p.both()
    for y,z,b in((-190,742,30),(-330,784,24),(-450,816,24),(-560,846,40)):w=xo(y)-10;p.add(ext(rrect(b,5,2),-w,w,1.,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,y,z)),'lack')
    # Abstandsstuecke zum Hauptrahmen
    for y,z in((-4,727),(-98,568)):
        for s in(1,-1):p.add(rev([(10,60),(10,82)],18).xf(aim((s,0,0)),(0,y,z)),'bruenier')
    # Spritzschutz hinter dem Federbein, oberer Teil: am Quersteg verschraubt, haengt hinter dem unteren Teil (sitzt auf der Umlenkung und taucht beim Einfedern davor hoch)
    w=xo(-176)-10;p.add(ext(rrect(7,20,2),-w,w,1.,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,-173.4,705)),'lack');p.add(lappen([(-179.4,717),(-180.2,700),(-190,688),(-216,672),(-246,650),(-273,629)],[34,36,38,40,42,42],[0,0,.5,1,1,1]),'gummi')
    for x in(-22,22):p+=bolt(6,13,3.4,typ='inbus').xf(aim((0,-1,0)),(x,-179.4,706))
    return p
def lappen(c,b,k,t=2.4,n=12):
    """gewoelbter Gummilappen: Bahn der Rueckseite (y,z), halbe Breite, Anteil der Woelbung"""
    c=V3(c,float);u=np.linspace(0,1,len(c));e=np.linspace(0,1,n);c=spline(c,n);b=np.interp(e,u,b);k=np.interp(e,u,k);v=np.linspace(-1,1,7);return schale(np.stack([np.c_[v*w,y+7.*g*v*v,z+2.5*g*v*v] for (y,z),w,g in zip(c,b,k)]),t)
def schale(Q,t,rand=True):
    """duenne Blech-/Kunststoffschale aus einem Punktgitter (nu,nv,3): Oberseite = du x dv, Dicke t nach innen, Rand geschlossen"""
    Q=np.asarray(Q,float);du=np.gradient(Q,axis=0);dv=np.gradient(Q,axis=1);n=np.cross(du,dv);n/=np.linalg.norm(n,axis=2,keepdims=True)+1e-9;I=Q-n*t;g=[grid(Q),grid(I).flip()]
    R=np.concatenate([Q[:,0],Q[-1,1:],Q[-2::-1,-1],Q[0,-2:0:-1]]);S=np.concatenate([I[:,0],I[-1,1:],I[-2::-1,-1],I[0,-2:0:-1]]);g.append(grid(np.stack([R,S],0),False,True));return join(g)
# ---------------------------------------------------------------- Schwinge
S_A=[(-160,466),(-200,470),(-296,502),(-318,506),(-345,497),(-440,446),(-500,407),(-592,352),(-668,331),(-659,303),(-590,314),(-500,331),(-400,356),(-300,379),(-172,403),(-140,400),(-128,425),(-138,455)]
S_F=[[(-323,470),(-232,423),(-226,419),(-362,388),(-375,391),(-384,416),(-364,450)],[(-388,436),(-393,415),(-383,385),(-500,358),(-488,378),(-462,402)]]
S_X=[(-670,103),(-596,103),(-560,101),(-330,101),(-200,96),(-168,90),(-130,88)]
@cached
def schwingenarm(stand=2):
    A=fillet(S_A,[8,40,20,20,30,60,60,20,3,3,10,60,60,60,20,16,20,16],16,True);F=[fillet(q,[12,6,6,8,8,14,14] if len(q)==7 else [10,10,8,10,14,40],20,True) for q in S_F];x=lambda y:np.interp(y,V3(S_X)[:,0],V3(S_X)[:,1])-np.clip((-590-y)/4.,0,1)*8.;p=P();g=fasenplatte(A,F,(10.,6.5),24.,x,(5.,4.),26.);p.add(kanten(Geo(np.c_[np.maximum(g.V[:,0],73.6),g.V[:,1:]],g.T)),'lack');return p
def schwinge():
    p=schwingenarm()
    # Achsaufnahme: offener Klotz, Spannschraube, Achsmutter
    M=aim((1,0,0),(0,-.196,.981));e=V3([0,-.981,-.196]);q=P()
    q.add(ext(rrect(74,31,3),0,3.,.8,k=1).xf(np.stack([-e,V3([0,-.196,.981]),V3([1.,0,0])],1),(94.6,-630,324)),'plastik');q.add(ext(rrect(30,24,2),0,4.5,1.2,k=1).xf(np.stack([-e,V3([0,-.196,.981]),V3([1.,0,0])],1),(97.4,-630,324)),'gabelalu')
    q+=onx(bolt(12,19,9,typ='mutter',ueber=6),(101.8,-630,324));q.add(rev([(2.6,0),(2.6,24)],10).xf(aim(-e),V3([99.8,-630,324])-e*15),'schraube');q.add(hexa(10,5,.7,beide=True).xf(aim(-e),V3([99.8,-630,324])-e*31),'schraube')
    p+=q;p=p.both();p.add(rev([(8,-98),(8,-58)],18).xf(AX,(0,-630,324)),'stahl');p.add(rev([(8,58),(8,98)],18).xf(AX,(0,-630,324)),'stahl')
    # Querrohr vor dem Rad, Lagerrohr
    K=fillet([(-190,452),(-206,474),(-262,492),(-296,488),(-300,470),(-262,452),(-216,436)],[8,10,16,8,8,20,10],20,True);K=Polygon(K).difference(Point(-150,425).buffer(79.5,quad_segs=24)).buffer(-1.5).buffer(1.5,quad_segs=3);K=max(K.geoms,key=lambda q:q.area) if hasattr(K,'geoms') else K
    for g,x0,x1 in((K,-80,50.5),(K.intersection(box(-400,463.5,0,600)),49,80)):                                     # rechts nur die obere Haelfte: frei fuer die Kette; vorn rund: frei fuer den Riemenkasten
        o=V3(g.simplify(.15).exterior.coords)[:-1];p.add(ext(o,x0,x1,1.4,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'lack')
    w=P();w.add(naht_([(80,-213,477.5),(80,-262,494),(80,-296,489)],6),'lack');p+=w.both()
    # Umlenkung: gefraeste Bruecke auf der Schwinge, zwei Schrauben je Seite
    U=fillet([(-190,482),(-214,474),(-338,520),(-342,536),(-322,540),(-220,502)],[6,6,6,8,10,10],20,True);u=P();u.add(yz(ext(U,-6,6,1.6,k=1),73),'lack');u+=inbus(8,-229,492,79,15);u+=inbus(8,-312,524,79,15);u.add(ext(rrect(16,11,3),0,34,1.2,k=1).xf(aim((0,-.33,-.94),(1,0,0)),(73,-318,522)),'lack');p+=u.both()
    p.add(ext(fillet([(-300,520),(-336,533),(-330,540),(-302,529)],2,24,True),-68,68,1.2,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'lack')
    p.add(ext(fillet([(-256,502),(-262,540),(-280,543),(-292,528),(-290,506)],[4,10,10,8,4],24,True),-22,22,1.5,[V3(Point(-272,530).buffer(6.,quad_segs=4).exterior.coords)[:-1]],k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'bruenier')
    # Spritzschutz, unterer Teil: auf der Umlenkung verschraubt, laeuft beim Einfedern vor dem oberen Teil hoch
    p.add(lappen([(-257,635),(-280,607),(-298,576),(-304,552),(-305,533)],[37,38,38,37,35],[1,1,.8,.3,0]),'gummi');e=unit(V3([0,-36.,13.5]));m=V3([0,-e[2],e[1]])*-1.;R=np.stack([V3([-1.,0,0]),e,m],1);c=V3([0,-316,534.4])+m*0.
    p.add(ext(rrect(70,24,2),0,2.4,.6,k=1).xf(R,c),'gummi');p.add(ext(rrect(64,13,1.5),2.4,4.4,.6,k=1).xf(R,c),'bruenier')
    for x in(-22,22):p+=bolt(5,9.5,3,typ='inbus',washer=False).xf(R,c+m*4.4+[x,0,0])
    # Kettenschutz-Finne (rechts), Kettenfuehrung
    Fi=[(-674,478),(-388,491),(-372,489),(-376,480),(-492,424),(-506,434),(-560,446),(-650,463)];p.add(yz(platte(fillet(Fi,[1,3,2,3,4,6,20,10],20,True),-1.6,1.6,.9,1,(),30.,True),80.5),'plastik')
    p.add(yz(ext(fillet([(-376,484),(-492,428),(-496,436),(-384,491)],2,24,True),0,3.4,1.,k=1),82),'plastik');s=P();s+=inbus(5,-404,476,85.4,9);s+=inbus(5,-470,444,85.4,9);p+=s
    p.add(ext(rrect(60,26,5),52,74,2,[rrect(48,12,3)],k=1).xf(V3([[0,0,1.],[.98,.2,0],[-.2,.98,0]]).T.T,(0,-520,352)),'plastik') if 0 else None
    return p
# ---------------------------------------------------------------- Bremszange hinten, Rasten, Staender
@cached
def zange():
    """Vierkolbenzange, lokal: Scheibenebene z=0, Aussenseite +z; x entlang der Kolbenreihe, y nach aussen vom Rad weg"""
    def fn(x,y,z):
        k=smax(s_box(x,y,z,(0,0,3),(40,21,20),5),-(z+30),1);k=smax(k,-s_box(x,y,z,(0,-8,0),(60,22,4.2),1.),.8);k=smax(k,-s_box(x,y,z,(0,-2,0),(16,40,9),2),1.5)
        for c in(-17.5,17.5):k=smin(k,s_cyl(x,y,z,(c,-3,14),(c,-3,28),15.2,2),3)
        k=smin(k,s_cap(x,y,z,(-36,12,8),(-50,16,8),7.5),6);k=smin(k,s_cap(x,y,z,(36,12,8),(50,16,8),7.5),6);return k
    p=P((sdf_geo(fn,(-60,-26,-20),(60,26,31),2.,tris=3300),'bruenier',None))
    for c in(-17.5,17.5):
        p.add(lathe([(12.6,27.6),(12.6,30),(11.8,30.8),(6,30.8),(5.6,29),(0,29)],28,.5).xf(t=(c,-3,0)),'plastik')
        for k in range(6):a=rad(60*k);p.add(rev([(1.7,30.6),(1.7,31.4),(0,31.4)],6).xf(t=(c+8.6*math.cos(a),-3+8.6*math.sin(a),0)),'bruenier')
    for x in(-50,50):p+=bolt(8,13,6,typ='inbus').xf(t=(x,16 if 1 else 0,15.4))
    for z in(-3.2,3.2):p.add(ext(rrect(62,22,3),z-1.6,z+1.6,.4,k=1).xf(t=(0,-13,0)),'bruenier')
    p.add(rev([(6,0),(6,9),(4.4,10),(4.4,20)],12).xf(aim((-.5,.8,.2)),(-30,18,12)),'stahl');p.add(rev([(2.4,0),(2.4,5),(0,5.4)],8).xf(aim((.2,1,.1)),(26,19,12)),'schraube');return p
def zange_h():
    """hinten oben auf der Schwinge links, mit gefraestem Halter"""
    a=rad(74);c=AR+[SX[HI],0,0]+V3([0,math.cos(a),math.sin(a)])*98;n=V3([-1.,0,0]);up=V3([0,math.cos(a),math.sin(a)]);M=np.stack([np.cross(up,n),up,n],1);p=zange().xf(M,c)
    g=Polygon(fillet([(-652,356),(-610,330),(-560,352),(-548,414),(-560,424),(-590,404),(-630,402),(-650,430),(-662,420)],[6,12,8,8,6,10,10,6,6],20,True));L=[V3(affinity.translate(Polygon(q),0,0).exterior.coords)[:-1] for q in(fillet([(-640,360),(-616,346),(-604,356),(-612,392),(-640,392)],5,30,True),fillet([(-594,350),(-566,360),(-560,384),(-592,390)],5,30,True))]
    p.add(ext(V3(g.exterior.coords)[:-1],-78,-68,1.2,L,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]])),'bruenier');return p
def raste(s):
    """gefraeste breite Raste 90 x 75 mit Zacken, vier Fenster, Klappgelenk"""
    p=P();o=rrect(90,74,13);H=[rrect(33,28,7,24,(x,y)) for x in(-20,20) for y in(-17,17)];p.add(ext(o,-8,8,1.6,H,k=1),'lack')
    n=0
    for q in [rrect(84,68,11,30)]:
        for c in resample(q,22,True):p.add(rev([(2.6,0),(1.9,2.6),(.5,5),(0,5.1)],5).xf(t=(c[0],c[1],7.4)),'gabelalu')
    for x,y in((0,-24),(0,0),(0,24),(-22,0),(22,0)):p.add(rev([(2.6,0),(1.9,2.6),(.5,5),(0,5.1)],5).xf(t=(x,y,7.4)),'gabelalu')
    p.add(ext(fillet([(-76,-9),(-40,-20),(-40,20),(-76,9)],[7,4,4,7],24,True),-7,7,1.5,k=1),'lack');p.add(rev([(5,-15),(5,15)],14).xf(t=(-68,0,0)),'stahl');p.add(rev([(9,-13),(9,-9)],14).xf(t=(-68,0,0)),'schraube');p.add(rev([(9,9),(9,13)],14).xf(t=(-68,0,0)),'schraube')
    M=np.stack([V3([1.,0,0]),V3([0,1.,0]),V3([0,0,1.])],1);p=p.xf(M,(190,-170,305));return p if s>0 else p.mir()
def rastenhalter(s):
    """Gussplatte mit zwei Schrauben am Rahmen, Gabel fuer das Gelenk; links mit Staenderauge"""
    g=[(-171,392),(-158,380),(-140,344),(-128,332),(-134,318),(-150,316),(-182,292),(-206,296),(-212,322),(-190,350),(-184,380)];p=P();p.add(yz(ext(fillet(g,[10,8,8,8,8,10,12,10,10,16,8],24,True),0,12,2,[V3(Point(y,z).buffer(5.5,quad_segs=4).exterior.coords)[:-1] for y,z in((-178,340),(-162,326))],k=1),98),'lack')
    p+=inbus(10,-171,378,110,19,6);p+=inbus(10,-141,330,110,19,6)
    for z in(292,316):p.add(ext(fillet([(104,-196),(128,-184),(133,-170),(128,-156),(104,-146)],[2,8,8,8,2],24,True),z-3.4,z+3.4,1.,k=1).xf(t=(0,0,0)),'lack')
    p.add(rev([(0,-21),(4,-21),(4.6,-20),(4.6,20),(4,21),(0,21)],12).xf(t=(122,-170,304)),'stahl');p.add(ext(rrect(16,34,3),104,112,1.5,k=1).xf(V3([[0,0,1.],[1,0,0],[0,1,0]]),(0,-170,304)),'lack')
    if s<0:p.add(yz(ext(fillet([(-196,318),(-226,322),(-246,314),(-246,296),(-228,290),(-200,300)],[4,10,10,10,10,4],24,True),0,12,1.6,k=1),96),'lack')
    return p if s>0 else p.mir()
ST_D=V3([-117.6,-232,305.])
def staender():
    """Seitenstaender links, ausgeklappt; Knoten dreht um die Querachse (bike_visual klappt ihn nach hinten hoch)"""
    a=ST_D;e=V3([-190,-172,30.]);d=unit(e-a);c=spline([a,a+d*110+[4,0,0],e-d*40+[3,0,0],e],22);L=np.linspace(0,1,22);sec=superell(1,1,3,14);w=np.interp(L,[0,.1,.5,.9,1],[15,11,9.5,8.5,11]);t=np.interp(L,[0,.1,1],[8,7,6.5]);p=P();n=unit(np.cross(d,[0,1,0]))
    p.add(sweep(c,sec,up=V3([0,1.,0]),scale=np.c_[t,w]),'lack');p.add(rev([(0,-9),(14,-9),(15,-8),(15,8),(14,9),(0,9)],22).xf(aim((-1,0,0)),a),'lack');p+=onx(bolt(10,17,6,typ='inbus'),a+[-9,0,0],-1)
    p.add(ext(superell(21,15,2.6,18),0,7,2.,k=1).xf(aim((0,0,1),(0,1,0)),e+[-3,0,-8]),'lack');f=a+d*78+[4,20,0];p.add(rev([(0,-9),(3,-9),(3,9),(0,9)],10).xf(AX,a+d*78+[3,10,0]),'schraube');return p
def staenderfeder():
    a=ST_D+[6,8,26];b=ST_D+unit(V3([-190,-172,30.])-ST_D)*74+[10,10,0];return P((feder_(0,float(np.linalg.norm(b-a)),6.,1.3,11,5,9).xf(aim(b-a),a),'schraube',None))
# ---------------------------------------------------------------- Federbein (lokal wie shock(): oberes Auge im Ursprung, -z nach unten)
FO=V3([0,-60,678.]);FU=V3([0,-272,530.])
@cached
def federbein():
    """-> dict(o,u,f,zf): Kolbenstange unten, Dampferrohr oben, Feder, Ausgleichsbehaelter, blauer und roter Dreher"""
    L=float(np.linalg.norm(FO-FU));o=P();u=P();f=P();zf=(-46,-L+42)
    eye=lambda z:P((lathe([(7,-13),(13,-13),(13,13),(7,13)],28,1.4).xf(AX,(0,0,z)),'bruenier',None),(rev([(5,-17),(8.6,-17),(8.6,17),(5,17)],20).xf(AX,(0,0,z)),'gabelalu',None),(rev([(4.9,-22),(4.9,22)],14).xf(AX,(0,0,z)),'stahl',None))+onx(bolt(8,14,6,typ='inbus',washer=False),(17,0,z))+onx(bolt(8,13,7,typ='mutter',washer=False),(-17,0,z),-1)
    o+=eye(0);u+=eye(-L)
    o.add(lathe([(15,-L*.52),(20,-L*.52),(20,-42),(29,-42),(29,-34),(20,-32),(17,-14),(0,-12)],40,1.2),'bruenier');o.add(rev([(20.05,-90),(21,-89.4),(21,-88),(20.05,-87.4)],36),'bruenier')
    for k in range(6):o.add(rev([(20.05,-60-k*4),(20.9,-61.2-k*4),(20.05,-62.6-k*4)][::-1],36),'bruenier')
    u.add(rev([(6.5,-L+18),(6.5,-L*.50)],16),'chrom');u.add(lathe([(0,-L+10),(14,-L+10),(17,-L+16),(17,-L+30),(28,-L+36),(28,-L+41),(12,-L+42)],36,1.2),'bruenier')
    f.add(feder_(zf[1],zf[0],24.5,4.6,7,8,18),'feder')
    # Ausgleichsbehaelter, ueber eine Bruecke am oberen Auge
    c=V3([0,40,0]);o.add(lathe([(0,-122),(15,-122),(18.5,-118),(18.5,-104),(17.4,-102),(17.4,-26),(18.8,-22),(18.8,-8),(15,-4),(0,-4)],32,1).xf(t=c),'schwarz');o.add(ext(rrect(20,34,6),-26,-8,2,k=1).xf(t=(0,22,0)),'bruenier');o+=bolt(6,9,4).xf(aim((0,0,-1)),c+[0,0,-122])
    kn=lambda m:P((ext(V3([((8+(.7 if i%2 else 0))*math.cos(math.pi*i/10),(8+(.7 if i%2 else 0))*math.sin(math.pi*i/10)) for i in range(20)]),0,9,.8,k=1),m,None))+bolt(4,6,1.6,typ='inbus',washer=False).xf(t=(0,0,9));o+=kn('nitro').xf(t=c+[0,0,-4]);u+=kn('rot').xf(aim((0,1,.3)),(0,12,-L+18));return dict(o=o,u=u,f=f,zf=zf)
def federbein_knoten(B):
    q=federbein();z=unit(FO-FU);RM=np.stack([V3([1.,0,0]),np.cross(z,[1.,0,0]),z],1);L=float(np.linalg.norm(FO-FU));n='daempfer__stock';pl=lambda p:p.xf(RM,FO)
    B.node(n,'frame',lambda:pl(q['o']),FO,RM);B.node(n+'__u',n,lambda:pl(q['u']),FO+RM@V3([0,0,-L]),RM);B.node(n+'__f',n,lambda:pl(q['f']),FO+RM@V3([0,0,q['zf'][0]]),RM)
