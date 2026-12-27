"""BODEN: Kachelnetze (nah = konforme Dreiecke mit Strassen/Gehwegen, mittel, fern), Bordsteine, Bruecke, Raster. Nur von bake_ground.py benutzt."""
import os,json,math,pickle,numpy as np,shapely,triangle as tr,numba as nb
from shapely import LineString,Polygon,Point,box
from shapely.ops import unary_union
from scipy import ndimage as nd
from scipy.spatial import cKDTree
import ground_net as gn
W,H,TS=3072,4096,128;NC,NR=W//TS,H//TS
ASPH,HWY,PAVE,GRAV,DIRT,WALK,PARKA,PARKP,FOOTA,FOOTG,ISLG,ISLP,DRIVE,CONC,TERR=1,2,3,4,5,6,7,8,9,10,11,12,15,14,0
GRPNAME={1:'A',3:'A',6:'A',7:'A',8:'A',11:'A',12:'A',2:'H',15:'B',4:'C',5:'C',9:'C',10:'C',14:'A',0:'T'}
PRIO={'A':0,'H':1,'B':2,'C':3,'T':4}
# Oberflaechen (Zeichenflaechen je Kachel)
S_TERR,S_ROAD,S_PAVE,S_CURB,S_MARK=0,1,2,3,4
SURF={0:0,4:0,5:0,10:0,11:0,1:1,2:1,7:1,9:1,3:2,6:2,8:2,12:2,15:2}
# Physik-Koerper
PHY=['grass','asphalt','cobble','concrete','gravel','dirt']
PHYS={0:0,11:0,1:1,2:1,7:1,9:1,3:2,8:2,12:3,6:3,15:2,4:4,10:4,5:5,14:3}
class Rand:
    """Abstand zu Randlinien, auf den Zentimeter (cKDTree misst zum naechsten Stuetzpunkt, zwischen zweien bis 20 cm daneben)"""
    def __init__(s,L,weg):
        T=shapely.STRtree(L);aus=[]
        for w in weg:
            g=[p for p in(w.geoms if hasattr(w,'geoms') else [w])];G=shapely.STRtree(g);L=[q for l in L for q in Rand.teile(l.difference(unary_union([g[i] for i in G.query(l,predicate='intersects')])) if len(G.query(l,predicate='intersects')) else l)]
        s.L=[LineString(q) for l in L for q in zip(shapely.get_coordinates(l)[:-1],shapely.get_coordinates(l)[1:])];s.T=shapely.STRtree(s.L)
    @staticmethod
    def teile(g):return [q for q in getattr(g,'geoms',[g]) if q.length>.05]
    def query(s,P):
        P=np.asarray(P,float).reshape(-1,2);d=np.full(len(P),9.);j=np.zeros(len(P),int)
        if len(P):(a,b),e=s.T.query_nearest(shapely.points(P),return_distance=True,all_matches=False,max_distance=8.);d[a]=e;j[a]=b
        return d,j
def smooth01(a,b,x):t=np.clip((x-a)/(b-a),0,1);return t*t*(3-2*t)
class Ctx:
    def __init__(s,B,bg):
        s.B=B;s.bg=bg;s.n=pickle.load(open(B+'/net.pkl','rb'));s.wat=pickle.load(open(B+'/water.pkl','rb'))
        s.f={k:np.load(f'{B}/f/{k}.npy',mmap_mode='r') for k in('H0','T','SA','SB','SC','SH')}
        P=[];K=[];C=[]
        for k,g,c in s.n['reg']:
            for p in bg.geoms(g):
                # Fahrbahn: auch kleinste Stuecke, sonst laeuft der Randstein um die Luecke herum (spitze Zacken)
                if p.geom_type=='Polygon' and p.area>(.004 if c else .3):P.append(p);K.append(k);C.append(c)
        s.P,s.K,s.C=P,np.array(K),np.array(C);s.PT=shapely.STRtree(P)
        # Enden der Wege an den Radfurten: ganz buendig (Foto Edeka), sonst hebt der Weg den Asphalt daneben an und die gestrichelten Linien verschwinden darunter
        F=unary_union([LineString([a,b]).buffer(w/2+3) for a,b,w in gn.BELEGT['marken']['furt']]);L=unary_union([p for p,k in zip(P,K) if k==WALK and p.intersects(F)]).boundary.intersection(unary_union([p for p,k,ca in zip(P,K,C) if k==ASPH and not ca and p.intersects(F)]).buffer(.12)).intersection(F)
        q=shapely.get_coordinates(shapely.segmentize(L,.25));s.bund=cKDTree(q) if len(q) else None
        s.low=np.vstack([s.n['low'],np.c_[q,np.full(len(q),.9)]]);s.lowt=cKDTree(s.low[:,:2])
        ch=s.n['ch'];s.ch=ch
        q=[];ci=[];ix=[];pr=[];
        for i,c in enumerate(ch):
            m=len(c['p']);q.append(c['p']);ci+= [i]*m;ix+=list(range(m));e=np.r_[c['pr'],c['pr'][-1:]]|(np.r_[c['cl'],c['cl'][-1:]]==HWY);pr.append(e)
        s.cq=np.vstack(q);s.ci=np.array(ci);s.ix=np.array(ix);s.cpr=np.concatenate(pr);s.cs=np.concatenate([c['s'] for c in ch]);s.cw=np.concatenate([c['w'] for c in ch]);s.off=np.r_[0,np.cumsum([len(c['p']) for c in ch])].astype(np.int64);s.ccl=np.concatenate([np.r_[c['cl'],c['cl'][-1:]] for c in ch]);s.ctn=np.concatenate([c['town'] for c in ch]);s.kA=cKDTree(s.cq[s.cpr]);s.iA=np.nonzero(s.cpr)[0];s.kB=cKDTree(s.cq)
        trk=np.concatenate([np.isin(np.r_[c['cl'],c['cl'][-1:]],(GRAV,DIRT,FOOTG)) for c in ch]);s.kT=cKDTree(s.cq[trk]);s.iT=np.nonzero(trk)[0]
        s.LS=[LineString(c['p']) for c in ch];s.LT=shapely.STRtree(s.LS)
        s.age=np.random.default_rng(7).random(len(ch))
        for x_,z_,r_,al_,*_ in gn.BELEGT.get('belag_alter',{}).get('liste',[]):s.age[np.unique(s.ci[s.cpr&(np.hypot(s.cq[:,0]-x_,s.cq[:,1]-z_)<r_)])]=al_          # Strassenzuege, deren Helligkeit ein Foto zeigt
        # Raender fuer Randabstand
        sealed=[p for p,k in zip(P,K) if k in(1,2,3,7,8)];prim=[p for p,k,c in zip(P,K,C) if c]
        def dens(gs):
            o=[]
            for g in s.bg.geoms(unary_union(gs).buffer(.03).buffer(-.03)):
                for r in [g.exterior,*g.interiors]:
                    if r.length>1:o.append(shapely.get_coordinates(shapely.segmentize(r,.4)))
            return np.vstack(o)
        # Gehweg: Abstand zum hinteren Rand (Tiefbord). Hoefe: Belag und Richtung. Belegte Bereiche aus daten/boden.json
        gw=[p for p,k in zip(P,K) if k==WALK];cl=s.n['CL'];ha=unary_union([p for p,k,ca in zip(P,K,C) if k==ASPH and not ca]).buffer(.12);s.eW=Rand([r for g in s.bg.geoms(unary_union(gw).buffer(.03).buffer(-.03)) for r in [g.exterior,*g.interiors] if r.length>1],[cl.buffer(.3),ha])          # wo der Weg in Asphalt uebergeht (Einfahrt), ist kein Rand: sonst Tiefbord und Schmutz quer vor dem Wegende
        bp=lambda k:unary_union([Polygon(f).buffer(0) for f in gn.BELEGT[k]['flaechen']]);s.gp,s.rinne,s.rot=bp('gehweg_pflaster'),bp('rinne'),bp('rot');s.hof=s.n.get('hof') or [];s.HT=shapely.STRtree([g for g,*_ in s.hof]) if s.hof else None
        s.ohne=bp('kein_bord');s.kf=[(float(k[0]),float(k[1]),float(ra)) for k,ra in s.n['disc'] if any(math.hypot(k[0]-x,k[1]-z)<6 for x,z in gn.BELEGT['kreisel_flach']['liste'])]      # Kreisel mit flachem Innenring
        for g in(s.gp,s.rinne,s.rot,s.ohne):shapely.prepare(g)
        s.eA=cKDTree(dens(prim));s.eP=cKDTree(dens([p for p,k,ca in zip(P,K,C) if ca and k==ASPH]));s.link=np.concatenate([np.full(len(c['p']),c['k']!='motorway') for c in ch]);s.eB=cKDTree(dens(sealed))
        J=s.n['jn'];jw=[]
        for n,p,d in J:
            w=[(ch[a]['w'][b],bool(ch[a]['pr'].any())) for a,b in s.n['ndx'].get(n,[])];pw=[x for x,y in w if y];jw.append((p[0],p[1],max([x for x,_ in w] or [4])/2,1. if len(pw)>1 or s.n['ndx'].get(n) and len(s.n['ndx'][n])>2 else .0))
        s.J=np.array(jw);s.JT=cKDTree(s.J[:,:2]);s.COR=s.n['cor']['COR'];s.CORD=s.n['cor']['CORD']
        s.sides=s.CORD.buffer(.06,join_style=2).difference(s.CORD).difference(s.COR.buffer(.001));s.A8=s.n['cor']['A8'].buffer(2.5);s.STR=cKDTree(np.vstack([q for q,_ in s.wat['streams']])) if s.wat['streams'] else None
def samp(a,x,z):return nd.map_coordinates(a,[np.asarray(z)+H/2-.5,np.asarray(x)+W/2-.5],order=1,mode='nearest')
class Loc:
    """Hoehenfunktionen auf einem Kachelausschnitt (schnell, float32-Fenster)"""
    def __init__(s,c,x0,z0,pad=12,size=TS):
        s.c=c;a=int(max(0,z0+H/2-pad));b=int(min(H,z0+H/2+size+pad));l=int(max(0,x0+W/2-pad));r=int(min(W,x0+W/2+size+pad));s.o=(a,l);s.f={k:np.array(v[a:b,l:r]) for k,v in c.f.items()}
    def r(s,k,x,z):return nd.map_coordinates(s.f[k],[np.asarray(z)+H/2-.5-s.o[0],np.asarray(x)+W/2-.5-s.o[1]],order=1,mode='nearest')
    def curb(s,x,z):
        h=s.c.bg.CURB_LOW+(s.c.bg.CURB-s.c.bg.CURB_LOW)*s.lf(x,z)
        return h if s.c.bund is None else h*np.minimum(s.c.bund.query(np.c_[x,z])[0]/.9,1)
    def lf(s,x,z,r=1.35):
        f=np.ones(len(x));d,i=s.c.lowt.query(np.c_[x,z],k=6)
        q=s.c.low[np.minimum(i,len(s.c.low)-1),2];return np.min(np.where(np.isfinite(d),smooth01(q,q+r,d),1),axis=1)
    def edge(s,x,z,car):
        d,_=(s.c.eA if car else s.c.eB).query(np.c_[x,z]);return d
def crown(k,car,d):
    if k in(ASPH,PAVE,PARKA,PARKP):
        m=3.1 if car else 1.6;t=np.clip(d/m,0,1);return (.072 if car else .022)*(1-(1-t)**2)
    return 0*d
def ring_flach(c,x,z,h):
    '''Innenring eines Kreisels, der in echt flach ist: am Rand 4,5 cm, nach 0,5 m 8 cm, innen h'''
    for a,b,ra in c.kf:r=np.hypot(x-a,z-b);h=np.where(r<ra+.4,np.interp(ra-r,[0,.5,1.9],[.045,.08,.10]),h)
    return h
def ramp_f(c,P):
    '''Autobahnrampe: Woelbung laeuft zur Landstrasse hin ein (buendiger Anschluss)'''
    d,_=c.eP.query(P,distance_upper_bound=30.);l=c.link[np.minimum(c.kB.query(P)[1],len(c.link)-1)];return np.where(np.isfinite(d)&l,1-smooth01(3,28,np.where(np.isfinite(d),d,99)),0.)
@nb.njit(cache=True)
def rtin_err(h,n):
    e=np.zeros((n+1,n+1),np.float32);nt=n*n*2-2;np_=nt-n*n
    for i in range(nt-1,-1,-1):
        id_=i+2;ax=ay=bx=by=cx=cy=0
        if id_&1:bx=by=cx=n
        else:ax=ay=cy=n
        id_>>=1
        while id_>1:
            mx=(ax+bx)>>1;my=(ay+by)>>1
            if id_&1:bx,by,ax,ay=ax,ay,cx,cy
            else:ax,ay,bx,by=bx,by,cx,cy
            cx,cy=mx,my;id_>>=1
        mx=(ax+bx)>>1;my=(ay+by)>>1
        er=abs((h[ay,ax]+h[by,bx])*.5-h[my,mx]);
        if er>e[my,mx]:e[my,mx]=er
        if i<np_:
            l=e[(ay+cy)>>1,(ax+cx)>>1];r=e[(by+cy)>>1,(bx+cx)>>1];m=max(l,r)
            if m>e[my,mx]:e[my,mx]=m
    return e
@nb.njit(cache=True)
def rtin_mesh(e,n,mx_):
    """Dreiecke (Indexe j*(n+1)+i)"""
    out=[];st=[(0,0,n,n,n,0),(n,n,0,0,0,n)]
    while st:
        ax,ay,bx,by,cx,cy=st.pop();mx=(ax+bx)>>1;my=(ay+by)>>1
        if abs(ax-cx)+abs(ay-cy)>1 and e[my,mx]>mx_:st.append((cx,cy,ax,ay,mx,my));st.append((bx,by,cx,cy,mx,my))
        else:out.append((ay*(n+1)+ax,by*(n+1)+bx,cy*(n+1)+cx))
    return np.array(out,np.int64)
def seglines(a):
    """genodete Linien -> eindeutige Punkte + Segmente"""
    ps=[];sg=[];ix={}
    for l in shapely.get_parts(a):
        co=np.round(shapely.get_coordinates(l),3)
        last=None
        for x,z in co:
            k=(int(round(x*1000)),int(round(z*1000)))
            if k not in ix:ix[k]=len(ps);ps.append((x,z))
            i=ix[k]
            if last is not None and i!=last:sg.append((min(i,last),max(i,last)))
            last=i
    return np.array(ps),np.array(sorted(set(sg)),np.int32)
def tile(c,col,row):
    x0,z0=-W/2+col*TS,-H/2+row*TS;bx=box(x0,z0,x0+TS,z0+TS);L=Loc(c,x0,z0)
    pi=c.PT.query(bx,predicate='intersects');pr=[];
    for i in pi:
        q=c.P[i].intersection(bx)
        for p in c.bg.geoms(q):
            if p.geom_type=='Polygon' and p.area>(.002 if c.C[i] else .02):pr.append((p,int(c.K[i]),bool(c.C[i])))
    lines=[];
    for p,k,cr in pr:lines+=[r for r in [p.exterior,*p.interiors]]
    R=unary_union([p for p,_,_ in pr]) if pr else Polygon()
    # Mittellinien + Viertellinien als Zwangskanten in befestigten Flaechen
    ex=[]
    for i in c.LT.query(bx,predicate='intersects'):
        ch=c.ch[i];q=c.LS[i].intersection(bx).intersection(R.buffer(-.35)) if pr else None
        if q is not None and not q.is_empty:ex.append(q)
    for p,k,cr in pr:                                                                            # Parallele 34 cm neben dem Fahrbahnrand: exakte Rinne/Kante, saubere Woelbung
        if (cr and k!=HWY) or k==ASPH:
            for o in((.34,1.5) if cr else (.34,)):
                for g in c.bg.geoms(p.buffer(-o,join_style=2)):
                    if g.geom_type=='Polygon' and g.area>1:ex+=[r.difference(bx.boundary.buffer(.3)) for r in [g.exterior,*g.interiors]]
    wl=[]
    for q,_ in c.wat['streams']:
        n=gn.normals(q)
        for o in(-2.2,-.6,0,.6,2.2):wl.append(LineString(q+n*o))
    for g,_ in c.wat['water']:
        for o in(0,-1.2,-3):
            for p in c.bg.geoms(g.buffer(o)):
                if p.geom_type=='Polygon' and not p.is_empty:wl.append(p.exterior)
    wl=[w.intersection(bx) for w in wl if w.intersects(bx)];wl=[w.difference(R.buffer(.4)) for w in wl if not w.is_empty]
    if c.CORD.intersects(bx):wl+=[c.CORD.boundary.intersection(bx)]+[p.exterior for p in c.bg.geoms(c.sides.intersection(bx)) if p.geom_type=='Polygon' and not p.is_empty]
    bs=[LineString([(x0+TS*i/64,z) for i in range(65)]) for z in(z0,z0+TS)]+[LineString([(x,z0+TS*i/64) for i in range(65)]) for x in(x0,x0+TS)]
    ln=[g for g in lines+ex+wl if not g.is_empty]
    if ln:
        ln=[shapely.segmentize(g,2.6) for g in ln]
        A=shapely.unary_union(ln+bs,grid_size=.004)
    else:A=shapely.unary_union(bs,grid_size=.004)
    V,Sg=seglines(A)
    # freie Punkte
    gx=np.arange(65)*2.+x0;gz=np.arange(65)*2.+z0;XX,ZZ=np.meshgrid(gx,gz);hh=L.r('T',XX.ravel(),ZZ.ravel()).reshape(65,65).astype(np.float32);er=rtin_err(hh,64)
    sel=np.zeros((65,65),bool);t=rtin_mesh(er,64,.05);sel.ravel()[np.unique(t)]=True;sel[0]=sel[-1]=False;sel[:,0]=sel[:,-1]=False
    X,Z=XX.ravel(),ZZ.ravel()
    if ln:
        lt=cKDTree(np.vstack([shapely.get_coordinates(shapely.segmentize(g,.5)) for g in ln]));d,_=lt.query(np.c_[X,Z]);inn=shapely.contains_xy(R,X,Z);sel=(sel.ravel()|(d<5.5)|inn)&(d>.75);sel=sel.reshape(65,65);sel[0]=sel[-1]=False;sel[:,0]=sel[:,-1]=False
    F=np.c_[X,Z][sel.ravel()];PTS=np.vstack([V,F]) if len(F) else V
    q=tr.triangulate(dict(vertices=PTS-[x0,z0],segments=Sg),'pQ');v=q['vertices']+[x0,z0];t=q['triangles'].astype(np.int64)
    wkp=[p for p,k,_ in pr if k==WALK]
    for _ in range(3 if wkp else 0):
        # liegen alle drei Ecken am hinteren Rand, waere der Abstand dazwischen ueberall 0: die ganze Flaeche sah aus wie Tiefbord und Moos (Feuerwehr, Esso)
        ce=v[t].mean(1);a=v[t];ar=np.abs((a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,2,0]-a[:,0,0])*(a[:,1,1]-a[:,0,1]))/2;m=(ar>.03)&(shapely.contains_xy(unary_union(wkp),ce[:,0],ce[:,1]))
        if not m.any():break
        dv=np.full(len(v),9.);ii=np.unique(t[m]);dv[ii]=c.eW.query(v[ii])[0];z=np.nonzero(m)[0];z=z[(dv[t[z]].max(1)<.09)];z=z[c.eW.query(ce[z])[0]>.10] if len(z) else z
        if not len(z):break
        q=tr.triangulate(dict(vertices=np.vstack([v,ce[z]])-[x0,z0],segments=Sg),'pQ');v=q['vertices']+[x0,z0];t=q['triangles'].astype(np.int64)
    a=v[t];ar=(a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,2,0]-a[:,0,0])*(a[:,1,1]-a[:,0,1]);t=t[np.abs(ar)>2e-4];ar=ar[np.abs(ar)>2e-4]
    t=np.where((ar>0)[:,None],t,t[:,[0,2,1]])                                                          # einheitlich: Uhrzeigersinn von oben (Godot-Vorderseite)
    ce=v[t].mean(1);kl=np.zeros(len(t),np.int32);cr=np.zeros(len(t),bool)
    for p,k,c_ in pr:
        shapely.prepare(p);m=(kl==0)&shapely.contains_xy(p,ce[:,0],ce[:,1]);kl[m]=k;cr[m]=c_
    if c.CORD.intersects(bx):
        m=(kl==0)&(shapely.contains_xy(c.CORD,ce[:,0],ce[:,1])|shapely.contains_xy(c.sides,ce[:,0],ce[:,1]));kl[m]=CONC
    return v,t,kl,cr,L
@nb.njit(cache=True)
def _near(P,cand,ci,ix,off,px,pz,ps,pw,out):
    """naechste Kette je Punkt (min. Abstand/halbe Breite). off: Start jeder Kette in den flachen Feldern"""
    for r in range(P.shape[0]):
        bd=1e9
        for q in range(cand.shape[1]):
            g=cand[r,q]
            if g<0:continue
            c=ci[g];a=off[c];e=off[c+1]
            for dj in(-1,0):
                j=g+dj
                if j<a or j+1>=e:continue
                ex=px[j+1]-px[j];ez=pz[j+1]-pz[j];l=ex*ex+ez*ez
                if l<1e-9:continue
                wx=P[r,0]-px[j];wz=P[r,1]-pz[j];u=(wx*ex+wz*ez)/l;uc=min(1.,max(0.,u));dx=wx-ex*uc;dz=wz-ez*uc;dd=math.sqrt(dx*dx+dz*dz);wd=pw[j]*.5;sc=dd/wd
                if sc<bd-1e-6:
                    ln=math.sqrt(l);bd=sc;out[r,0]=ps[j]+uc*ln;out[r,1]=(wx*ez-wz*ex)/ln;out[r,2]=wd;out[r,3]=c;out[r,4]=dd
def near(c,P,tree,idx,kn=8,dm=14.):
    out=np.zeros((len(P),5));out[:,1]=50;out[:,2]=3;out[:,4]=99
    if len(P)==0:return out
    d,i=tree.query(P,k=min(kn,tree.n),distance_upper_bound=dm);i=np.where(np.isfinite(d),i,0);cand=np.where(np.isfinite(d),idx[i],-1).astype(np.int64)
    _near(P,cand,c.ci.astype(np.int64),c.ix.astype(np.int64),c.off,c.cq[:,0],c.cq[:,1],c.cs,c.cw,out);return out

GR5=np.array([PRIO[GRPNAME.get(k,'T')] for k in range(16)])
def heights(c,L,v,t,kl,cr):
    """Hoehe je (Punkt, Flaechenart). Gemeinsame Punkte bekommen die Hoehe der wichtigsten Flaeche -> keine Ritzen"""
    n=len(v);x,z=v[:,0],v[:,1];key=kl.astype(np.int64)*2+cr
    best=np.full(n,9);np.minimum.at(best,t.ravel(),np.repeat(GR5[kl],3))
    fl=lambda m:np.bincount(t[m].ravel(),minlength=n)>0
    wa,ia,hasA,isl_only=fl(kl==WALK),fl((kl==ISLG)|(kl==ISLP)),fl(cr),~fl(kl!=ISLG)
    Sg=np.stack([L.r('SA',x,z),L.r('SH',x,z),L.r('SB',x,z),L.r('SC',x,z),L.r('T',x,z)],1)
    dA,dB=L.edge(x,z,True),L.edge(x,z,False);cu=L.curb(x,z)
    kk=np.repeat(key,3)*(1<<32)+t.ravel();u,iv=np.unique(kk,return_inverse=True);pk=(u>>32).astype(int);pi=(u&0xffffffff).astype(int);k=pk//2;ca=(pk%2).astype(bool)
    own=Sg[pi,GR5[k]].copy();bst=Sg[pi,np.minimum(best[pi],4)];P=v[pi]
    if c.COR.intersects(box(x.min(),z.min(),x.max(),z.max())):
        ic=shapely.contains_xy(c.CORD.buffer(.02),P[:,0],P[:,1]);ia8=shapely.contains_xy(c.A8,P[:,0],P[:,1])&(shapely.distance(c.CORD,shapely.points(P))<9)&~ic
        m=np.isin(k,(TERR,CONC));own[m&ic]=Sg[pi,0][m&ic];own[m&ia8]=Sg[pi,1][m&ia8];lock=m&(ic|ia8)
    else:lock=np.zeros(len(pi),bool)
    ns=(c.STR.query(P)[0]<2.7) if c.STR is not None else np.zeros(len(pi),bool)
    dif=np.abs(own-bst);y=np.where((dif<.4)|((k==TERR)&(dif<1.8)&~ns),bst,own);y=np.where(lock,own,y)
    cw=np.where(ca,dA[pi],dB[pi]);nb_=(~ca)&hasA[pi]
    y=y+np.where(np.isin(k,(ASPH,PAVE,PARKA,PARKP)),np.where(ca,crown(ASPH,True,cw),np.where(nb_,0,crown(ASPH,False,cw))),0)
    m=k==HWY
    if m.any():y[m]+=crown(ASPH,True,dA[pi[m]])*ramp_f(c,P[m])
    # Hauptstrasse nahe Nebenstrasse: Randpunkte liegen auf Randhoehe (Woelbung 0)
    off=np.where(wa[pi],cu[pi],np.where(ia[pi],ring_flach(c,P[:,0],P[:,1],.10),0.));y=y+np.where(~ca&~lock,off,0)
    m=(k==ISLG)&isl_only[pi];y[m]=np.maximum(Sg[pi,0][m]+.1,Sg[pi,4][m])
    return dict(v=v,t=t,kl=kl,cr=cr,iv=iv.reshape(-1,3),pi=pi,k=k,ca=ca,y=y,dA=dA,dB=dB,best=best,wa=wa)
def grad_normals(c,L,P,k,ca):
    e=.8;x,z=P[:,0],P[:,1];g=GR5[k]
    def F(x,z):
        S_=np.stack([L.r(q,x,z) for q in('SA','SH','SB','SC','T')],1)[np.arange(len(x)),g];d=np.where(ca,L.edge(x,z,True),L.edge(x,z,False));return S_+np.where(np.isin(k,(ASPH,PAVE,PARKA,PARKP)),np.where(ca,crown(ASPH,True,d),crown(ASPH,False,d)),0)
    
    n=np.stack([F(x-e,z)-F(x+e,z),np.full(len(x),2*e),F(x,z-e)-F(x,z+e)],1);return n/np.linalg.norm(n,axis=1,keepdims=True)
def jfac(c,P):
    d,i=c.JT.query(P,k=3,distance_upper_bound=40);i=np.minimum(i,len(c.J)-1);r=c.J[i,2]+4.5;f=np.where(np.isfinite(d),(1-smooth01(r-1.5,r+2.5,d))*c.J[i,3],0).max(1)
    for k,ra in c.n['disc']:                                                                    # Kreisel: ein Guss, keine Flicken und Laengsnaehte (Fotos 2020, Luftbild 2026)
        f=np.maximum(f,.14*(1-smooth01(ra+10.,ra+15.,np.hypot(P[:,0]-k[0],P[:,1]-k[1]))))
    return f
@nb.njit(cache=True)
def raster(P,Y,T,C,x0,z0,h,n,out,cls):
    for a in range(len(T)):
        i,j,k=T[a];ax,az,bx,bz,cx,cz=P[i,0]-x0,P[i,1]-z0,P[j,0]-x0,P[j,1]-z0,P[k,0]-x0,P[k,1]-z0;d=(bx-ax)*(cz-az)-(cx-ax)*(bz-az)
        if abs(d)<1e-9:continue
        i0=max(0,int(math.ceil(min(ax,bx,cx)/h-1e-6)));i1=min(n-1,int(math.floor(max(ax,bx,cx)/h+1e-6)));j0=max(0,int(math.ceil(min(az,bz,cz)/h-1e-6)));j1=min(n-1,int(math.floor(max(az,bz,cz)/h+1e-6)))
        for q in range(j0,j1+1):
            for p in range(i0,i1+1):
                x=p*h;z=q*h;u=((x-ax)*(cz-az)-(cx-ax)*(z-az))/d;v=((bx-ax)*(z-az)-(x-ax)*(bz-az))/d
                if u>=-1e-5 and v>=-1e-5 and u+v<=1+1e-5:out[q,p]=Y[i]*(1-u-v)+Y[j]*u+Y[k]*v;cls[q,p]=C[a]
class Buf:
    def __init__(s):s.v=[];s.n=[];s.u=[];s.u2=[];s.c=[];s.i=[];s.m=0
    def add(s,v,n,u,u2,c,i):
        if len(i)==0:return
        s.v.append(np.asarray(v,np.float32));s.n.append(np.asarray(n,np.float32));s.u.append(np.asarray(u,np.float32));s.u2.append(np.asarray(u2,np.float32));s.c.append(np.asarray(c,np.float32));s.i.append(np.asarray(i,np.int64).reshape(-1)+s.m);s.m+=len(v)
    def get(s):return None if not s.i else [np.concatenate(q) for q in(s.v,s.n,s.u,s.u2,s.c)]+[np.concatenate(s.i).astype(np.int32)]
def quads(A,B_,C_,D):
    """Vierecke A-B-C-D (von aussen im Uhrzeigersinn) -> Ecken + Indizes"""
    m=len(A);v=np.stack([A,B_,C_,D],1).reshape(-1,3);i=(np.arange(m)[:,None]*4+np.array([0,1,2,0,2,3])).ravel();return v,i
AUF=np.array([(a_,b_) for a_ in np.linspace(0,1,13) for b_ in(0,.25,.5,.75,1)]);AUFW=np.c_[(1-AUF[:,0])*(1-AUF[:,1]),AUF[:,0]*(1-AUF[:,1]),AUF[:,0]*AUF[:,1],(1-AUF[:,0])*AUF[:,1]]
def aufsetzen(M_,v,t,yt,kl,cr,luft=.007):
    """Markierungen auf das fertige Bodennetz setzen. Ihre Hoehe kam vorher aus den Hoehenfeldern: lag dort eine andere Flaeche (Marktkreuzung: Linie als "Weg" eingetragen, liegt aber auf der Fahrbahn; Lidl, Radfurt Edeka), verschwand sie bis 10 cm unter dem Asphalt.
    Jetzt zaehlt nur das Dreieck, das wirklich darunter liegt. Was ganz auf Gehweg oder Insel laege, faellt weg. Lange Stuecke ueber gewoelbtem Belag werden dreigeteilt, damit sie nicht schweben. yt (m,3): Hoehen je Dreiecksecke"""
    if not M_:return M_
    lo=v[t].min(1);hi=v[t].max(1);T=shapely.STRtree(shapely.box(lo[:,0],lo[:,1],hi[:,0],hi[:,1]));A,B_,C_=v[t[:,0]],v[t[:,1]],v[t[:,2]];nn=(B_[:,1]-C_[:,1])*(A[:,0]-C_[:,0])+(C_[:,0]-B_[:,0])*(A[:,1]-C_[:,1]);hoch=np.isin(kl,(WALK,ISLG,ISLP,TERR))&~cr
    ek=[int(np.nonzero((AUF[:,0]==e)&(AUF[:,1]==f_))[0][0]) for e,f_ in((0,0),(1,0),(1,1),(0,1))]
    def sitz(Q,ty):
        """Eckhoehen, wie weit das Stueck am hoechsten schwebt, faellt weg"""
        m=len(Q);S_=np.einsum('sk,mkd->msd',AUFW,Q);p=S_.reshape(-1,3)[:,[0,2]];i,j=T.query(shapely.points(p))
        u=((B_[j,1]-C_[j,1])*(p[i,0]-C_[j,0])+(C_[j,0]-B_[j,0])*(p[i,1]-C_[j,1]))/nn[j];q=((C_[j,1]-A[j,1])*(p[i,0]-C_[j,0])+(A[j,0]-C_[j,0])*(p[i,1]-C_[j,1]))/nn[j];r=1-u-q;g=(u>-1e-6)&(q>-1e-6)&(r>-1e-6);i,j,u,q,r=i[g],j[g],u[g],q[g],r[g]
        h=u*yt[j,0]+q*yt[j,1]+r*yt[j,2];auf=hoch[j];tief=np.full(len(p),-1e9);np.maximum.at(tief,i[~auf],h[~auf]);ob=np.full(len(p),-1e9);np.maximum.at(ob,i[auf],h[auf]);tief=tief.reshape(m,-1);ob=ob.reshape(m,-1);bl=((tief<-1e8)&(ob>-1e8)).mean(1)>.5
        hs=np.where(bl[:,None],np.maximum(ob,tief),tief);ec=hs[:,ek];al=Q[...,1];ok=ec>-1e8;y4=np.where(ok,ec+luft,al+(np.where(ok,ec+luft-al,0).sum(1)/np.maximum(ok.sum(1),1))[:,None])        # Ecke ohne Belag darunter (Bordstein, Kachelrand): im Mittel mitgehen
        y4=y4+np.clip(np.where(hs>-1e8,hs+.004-y4@AUFW.T,-1e9).max(1),0,.08)[:,None];return y4,np.where(hs>-1e8,y4@AUFW.T-hs,0).max(1),bl&(ty==0)&(ob.max(1)>S_[:,:,1].mean(1)-.004)
    aus=[]
    for V,N,uv,u2,co,ix in M_:
        E=[x.reshape(len(V)//4,4,-1) for x in(V,N,uv,u2,co)];ii=ix.reshape(-1,6)-np.arange(len(V)//4)[:,None]*4
        for _ in range(3):
            y4,sw,weg=sitz(E[0],E[3][:,0,0]);z=(sw>.016)&(E[3][:,0,0]==0)&~weg&(np.linalg.norm(E[0][:,1]-E[0][:,0],axis=1)>.45)
            if _==2 or not z.any():break
            tl=[[np.stack([x[z,0]+(x[z,1]-x[z,0])*a_,x[z,0]+(x[z,1]-x[z,0])*b_,x[z,3]+(x[z,2]-x[z,3])*b_,x[z,3]+(x[z,2]-x[z,3])*a_],1) for a_,b_ in((0,1/3),(1/3,2/3),(2/3,1))] for x in E];E=[np.concatenate([x[~z],*q]) for x,q in zip(E,tl)];ii=np.concatenate([ii[~z]]+[ii[z]]*3)
        E[0]=E[0].copy();E[0][...,1]=y4;k=~weg
        if k.any():aus.append((*[x[k].reshape(-1,x.shape[2]) for x in E],(ii[k]+np.arange(k.sum())[:,None]*4).reshape(-1,3)))
    return aus
def make_tile(c,col,row):
    v,t,kl,cr,L=tile(c,col,row);b=heights(c,L,v,t,kl,cr);x0,z0=-W/2+col*TS,-H/2+row*TS
    pi,k,ca,y,iv=b['pi'],b['k'],b['ca'],b['y'],b['iv'];P=v[pi];V3=np.c_[P[:,0],y,P[:,1]];N3=grad_normals(c,L,P,k,ca);B=[Buf() for _ in range(5)];ts=np.array([SURF.get(q,S_CURB) for q in range(16)])[kl]
    # Gehwege sind Asphalt, nur im belegten Bereich Pflaster; Hoefe je nach Grundstueck gepflastert oder asphaltiert
    ce=v[t].mean(1);gpf=(kl==WALK)&shapely.contains_xy(c.gp,ce[:,0],ce[:,1]);ts[(kl==WALK)&~gpf]=S_ROAD;ha=np.zeros(len(t),int);hr=np.full(len(t),-1.);m=np.nonzero(kl==DRIVE)[0]
    if len(m) and c.HT is not None:
        i,j=c.HT.query_nearest(shapely.points(ce[m]),max_distance=6.,all_matches=False);ha[m[i]]=[c.hof[q][1] for q in j];hr[m[i]]=[c.hof[q][2] for q in j]
    ts[(kl==DRIVE)&(ha==4)]=S_ROAD
    for a_,b_,ra_ in c.kf:ts[(kl==ISLP)&(np.hypot(ce[:,0]-a_,ce[:,1]-b_)<ra_-.5)]=S_ROAD          # hinter dem Betonstreifen dunkler Asphalt
    def sub(sel):
        w=iv[sel];u,i=np.unique(w,return_inverse=True);return u,i.reshape(-1,3)
    # ---- Gelaende inkl. Schotter-/Erdwege
    u,i=sub(ts==S_TERR)
    if len(u):
        nr=near(c,P[u],c.kT,c.iT,8,7.);kc=c.ccl[c.off[nr[:,3].astype(int)]] if False else None
        d,j=c.kT.query(P[u],distance_upper_bound=7.);ok=np.isfinite(d);kc=np.where(ok,c.ccl[c.iT[np.minimum(j,len(c.iT)-1)]],0);ar=np.isin(k[u],(GRAV,DIRT,FOOTG))&(~ok|(nr[:,4]>nr[:,2]*1.35))
        kc=np.where(ar,k[u],kc);tt=np.where(ar,0,np.where(ok,nr[:,1],50));hw=np.where(ar,50,nr[:,2]);col_=np.c_[kc==GRAV,kc==DIRT,kc==FOOTG,np.minimum(b['dB'][pi[u]]/8,1)]
        # Wechselt der seitliche Abstand im Dreieck das Vorzeichen, ohne den Weg zu beruehren, entstuende dort ein Geisterweg -> eigene Punkte mit Abstand 50
        t_=tt[i];h_=hw[i];gm_=(t_.min(1)<0)&(t_.max(1)>0)&(np.abs(t_).min(1)>h_.max(1)*(np.abs(t_).max(1)<40)+np.where(np.abs(t_).max(1)<40,.3,h_.min(1)+.3));at=[V3[u],N3[u],np.c_[nr[:,0]%4096,tt],np.c_[hw,np.minimum(b['dA'][pi[u]],20)],col_]
        if gm_.any():
            nu,ni=np.unique(i[gm_],return_inverse=True);i=i.copy();i[gm_]=ni.reshape(-1,3)+len(u);ne=[q[nu].copy() for q in at];ne[2][:,1]=50;at=[np.concatenate([q,e_]) for q,e_ in zip(at,ne)]
        B[0].add(*at,i)
    # ---- Asphalt
    u,i=sub(ts==S_ROAD)
    if len(u):
        nr=np.where(ca[u][:,None],near(c,P[u],c.kA,c.iA),near(c,P[u],c.kB,np.arange(len(c.cq))));jf=jfac(c,P[u]);ty=np.select([k[u]==HWY,(k[u]==ASPH)&shapely.contains_xy(c.rot,P[u][:,0],P[u][:,1]),ca[u]&shapely.contains_xy(c.rinne,P[u][:,0],P[u][:,1]),ca[u],k[u]==FOOTA,k[u]==WALK,k[u]==PARKA],[.33,.16,.08,0,1.,.9,.8],.66);jf=np.where(np.isin(k[u],(PARKA,DRIVE,ISLP)),1,jf)
        dg,jn=c.kB.query(P[u]);tn=c.ctn[jn]&ca[u];de=np.where(ca[u]|(k[u]==HWY)|(k[u]==WALK),b['dA'][pi[u]],b['dB'][pi[u]]);de=np.where((k[u]==DRIVE)|(k[u]==ISLP),12,de);gw=k[u]==WALK;tn=tn.astype(float);tn[gw]=np.minimum(c.eW.query(P[u][gw])[0]/2,1);oth=nr[:,4]>nr[:,2]*1.3;jf=np.where(oth,1,jf);jf=np.where(gw,0,jf)
        B[1].add(V3[u],N3[u],nr[:,:2],np.c_[np.minimum(de,12),nr[:,2]],np.c_[c.age[nr[:,3].astype(int)],jf,ty,tn],i)
    # ---- Pflaster (Richtung je Dreieck)
    m=ts==S_PAVE
    if m.any():
        ce=v[t[m]].mean(1);dA,jA=c.kA.query(ce);jA=c.iA[jA];jA=np.where(jA+1<c.off[c.ci[jA]+1],jA,jA-1);e=c.cq[jA+1]-c.cq[jA];an=np.arctan2(e[:,1],e[:,0]);an=np.where(hr[m]>=0,hr[m],an);q=np.round(an/(np.pi/16))%16;fa=ha[m].copy();pa=np.zeros(len(ce),int)      # fa Belag des Hofs, pa belegtes Pflaster (1 Porphyr, 2 Platten, 3 Ocker, 4 graues Kleinpflaster)
        for a_,g_,w_ in c.n.get('pflaster',[]):                                            # belegte Flaeche: EINE Verlegerichtung (w_ Grad), sonst reissen die Steine an jeder Dreieckskante
            if g_.intersects(box(x0,z0,x0+TS,z0+TS)):on=(kl[m]==PAVE)&shapely.contains_xy(g_,ce[:,0],ce[:,1]);pa[on]=a_;q[on]=np.round(np.radians(w_)/(np.pi/16))%16
        w=iv[m];ky=((q+16*(fa+8*pa))[:,None].astype(np.int64)*(1<<32)+w).ravel();u,i=np.unique(ky,return_inverse=True);an=((u>>32)%16)/16.;fa=((u>>32)//16)%8;pa=(u>>32)//128;u=(u&0xffffffff).astype(int)
        ty=np.select([k[u]==WALK,pa==2,pa>=3,k[u]==PAVE,k[u]==PARKP,k[u]==ISLP],[0,.5,.75,.25,.5,.75],1.);fg=np.where(pa==3,1.,np.where(pa==4,.5,fa/8.));B[2].add(V3[u],N3[u],np.c_[np.minimum(b['dA'][pi[u]],12),np.minimum(b['dB'][pi[u]],12)],np.zeros((len(u),2)),np.c_[ty,fg,an,np.ones(len(u))],i.reshape(-1,3))
    # ---- Beton (Widerlager, Flaeche unter der Bruecke)
    m=ts==S_CURB
    if m.any():
        w=iv[m].ravel();vv=V3[w];f=np.cross(vv[2::3]-vv[::3],vv[1::3]-vv[::3]);f/=np.maximum(np.linalg.norm(f,axis=1,keepdims=True),1e-9);B[3].add(vv,np.repeat(f,3,0),np.c_[vv[:,0]+vv[:,2],vv[:,1]],np.zeros((len(vv),2)),np.tile([1.,0,0,1],(len(vv),1)),np.arange(len(vv)))
    # ---- senkrechte Waende zwischen Flaechen verschiedener Hoehe
    E=np.concatenate([np.c_[iv[:,[0,1]],np.arange(len(iv))],np.c_[iv[:,[1,2]],np.arange(len(iv))],np.c_[iv[:,[2,0]],np.arange(len(iv))]]);a,e=pi[E[:,0]],pi[E[:,1]];ky=np.minimum(a,e).astype(np.int64)*(1<<32)+np.maximum(a,e);o=np.argsort(ky,kind='stable');s_=ky[o];h=np.nonzero(s_[1:]==s_[:-1])[0];p,q=E[o[h]],E[o[h+1]]
    # p laeuft a->e, q laeuft e->a
    y1a,y1e,y2e,y2a=y[p[:,0]],y[p[:,1]],y[q[:,0]],y[q[:,1]];df=np.maximum(np.abs(y1a-y2a),np.abs(y1e-y2e));m=df>.025
    if m.any():
        p,q=p[m],q[m];lo=(y1a+y1e)[m]<(y2a+y2e)[m]                                                   # p-Seite tiefer -> Wand zeigt zur p-Seite
        A3,E3=V3[p[:,0]],V3[p[:,1]];A4,E4=V3[q[:,1]],V3[q[:,0]];LA=np.where(lo[:,None],A3,E4);LE=np.where(lo[:,None],E3,A4);HA=np.where(lo[:,None],A4,E3);HE=np.where(lo[:,None],E4,A3)
        LA=LA-[0,.03,0];LE=LE-[0,.03,0];vq,iq=quads(LA,LE,HE,HA);f=np.cross(LE-LA,HA-LA);f=f/np.maximum(np.linalg.norm(f,axis=1,keepdims=True),1e-9);lt_=np.where(lo,p[:,2],q[:,2]);dr=V3[iv[lt_]].mean(1)-(LA+LE)/2;f=np.where((f[:,0]*dr[:,0]+f[:,2]*dr[:,2])[:,None]<0,-f,f);
        g=np.cross(vq[iq[1::3]]-vq[iq[::3]],vq[iq[2::3]]-vq[iq[::3]]);iq=iq.reshape(-1,3);bad=np.einsum('ij,ij->i',-g,np.repeat(f,2,0))<0;iq[bad]=iq[bad][:,[0,2,1]]
        # Normale soll zur tiefen Seite zeigen
        ln=np.r_[0,np.cumsum(np.linalg.norm(LE-LA,axis=1))][:-1];B[3].add(vq,np.repeat(f,4,0),np.c_[vq[:,0]+vq[:,2],vq[:,1]],np.zeros((len(vq),2)),np.tile([1.,0,0,1],(len(vq),1)),iq)
    # ---- Randsteine
    for g in c.curbs.get((col,row),[]):B[3].add(*g)
    wallmesh=B[3].get()
    # ---- Schuerze
    sk=[]
    for ax,co in((0,x0),(0,x0+TS),(1,z0),(1,z0+TS)):
        on=np.abs(P[:,ax]-co)<1e-3;m=on[E[:,0]]&on[E[:,1]];q=E[m];
        if len(q):A3,E3=V3[q[:,0]],V3[q[:,1]];sk.append(quads(E3,A3,A3-[0,.6,0],E3-[0,.6,0]))
    if sk:
        vs=np.concatenate([a for a,_ in sk]);of=np.r_[0,np.cumsum([len(a) for a,_ in sk])];ii=np.concatenate([i+o for (_,i),o in zip(sk,of)]);B[0].add(vs,np.tile([0,1.,0],(len(vs),1)),np.tile([0,50.],(len(vs),1)),np.tile([3.,20],(len(vs),1)),np.tile([0,0,0,1.],(len(vs),1)),ii)
    for g in aufsetzen(c.marks.get((col,row),[]),v,t,y[iv],kl,cr):B[4].add(*g)
    # ---- Raster 0,5 m (Hoehe, Flaechenart) fuer ground_y()/surface()
    Yr=np.zeros((257,257),np.float32);Cr=np.zeros((257,257),np.uint8);raster(P,y,iv,(kl+16*cr).astype(np.uint8),x0,z0,.5,257,Yr,Cr)
    # ---- Kollision je Koerper: Punkte + Indizes
    ph=np.array([PHYS[q] for q in range(16) if q in PHYS] if False else [PHYS.get(q,0) for q in range(16)])[kl];phy={}
    for q in range(6):
        w=iv[ph==q]
        if q==3 and wallmesh is not None:
            cv,ci=wallmesh[0],wallmesh[5]
            if len(w):phy[q]=np.concatenate([V3[w.ravel()].astype(np.float32),cv[ci]])
            else:phy[q]=cv[ci]
        elif len(w):phy[q]=V3[w.ravel()].astype(np.float32)
    return [q.get() for q in B],phy,Yr,Cr,dict(x0=x0,z0=z0,ntri=[0 if q.get() is None else len(q.get()[5])//3 for q in B])
# ------------------------------------------------------------------ Bordsteine
def build_curbs(c):
    """Echter Randstein: 15 cm breit, gefast, abgesenkt an Einfahrten; Stossfugen im Shader (UV.x = Meter)"""
    from shapely.geometry.polygon import orient
    CLP=unary_union([p for p,k,ca in zip(c.P,c.K,c.C) if ca and k!=HWY]);bue=c.n.get('bue');bue=bue if bue is not None and not bue.is_empty else None;nurF=CLP.buffer(.03) if bue is not None else None      # bue: Einfahrten, an denen ein Bordstein belegt ist (daten/boden.json 'bord')
    CLP=(unary_union([CLP,bue]) if bue is not None else CLP).buffer(.006,join_style=2).buffer(-.006,join_style=2)
    wk=unary_union([p for p,k in zip(c.P,c.K) if k==WALK]);isl=unary_union([p for p,k in zip(c.P,c.K) if k in(ISLG,ISLP)]);oth=unary_union([p for p,k,ca in zip(c.P,c.K,c.C) if not ca and k not in(WALK,ISLG,ISLP)]);hw=unary_union([p for p,k in zip(c.P,c.K) if k==HWY]).buffer(.2);pav=unary_union([p for p,k in zip(c.P,c.K) if k==PAVE])
    for g in(wk,isl,oth,hw,pav):shapely.prepare(g)
    out={};tot=0;L=Loc.__new__(Loc);L.c=c
    for p in c.bg.geoms(CLP):
        if p.geom_type!='Polygon':continue
        p=orient(p,1.)
        for r in [p.exterior,*p.interiors]:
            if r.length<2:continue
            q=shapely.get_coordinates(shapely.segmentize(r.simplify(.012),1.3))
            if len(q)<4:continue
            q=q[:-1];d=np.roll(q,-1,0)-q;ln=np.hypot(*d.T);ok=ln>.01;q=q[ok];d=np.roll(q,-1,0)-q;ln=np.hypot(*d.T);d/=ln[:,None];nx=np.c_[d[:,1],-d[:,0]];a=np.roll(nx,1,0)+nx;m=np.hypot(*a.T);a=a/np.maximum(m,.3)[:,None];co=np.clip(np.einsum('ij,ij->i',a,nx),.55,1);a=a/co[:,None]
            mid=q+d*ln[:,None]*.5+nx*.28;mx,mz=mid.T;iw=shapely.contains_xy(wk,mx,mz);ii=shapely.contains_xy(isl,mx,mz);io=shapely.contains_xy(oth,mx,mz);ih=shapely.contains_xy(hw,mx,mz);g,j=c.kB.query(q);tn=c.ctn[j];ipv=shapely.contains_xy(pav,*(q-nx*.3).T)
            gr=shapely.contains_xy(c.rinne,mx,mz)|shapely.contains_xy(c.rot,mx,mz)                 # Granitbord nur, wo auch die Rinne aus Granit ist
            seg=np.where(iw,1,np.where(ii,2,np.where(tn&~ipv,3,0)));seg[ih]=0;seg[(seg==3)&shapely.contains_xy(c.ohne,mx,mz)]=0
            if nurF is not None:seg[(seg!=2)&~shapely.contains_xy(nurF,*(q+d*ln[:,None]*.5).T)&(shapely.distance(shapely.points(q+d*ln[:,None]*.5),bue)<.05)]=0        # an der Einfahrt nur dort, wo der Bordstein belegt ist
            # Bordsteinhoehe an den Punkten
            lf=L.lf(q[:,0],q[:,1]);kh=c.bg.CURB_LOW+(c.bg.CURB-c.bg.CURB_LOW)*lf;y=samp(c.f['SA'],q[:,0],q[:,1]);s=np.r_[0,np.cumsum(ln)];n=len(q);nxt=(np.arange(n)+1)%n
            # Vorderkante und Fase stehen 3,4 cm VOR der Belaggrenze: Gehweg und Rasen beginnen genau an der Grenze, auf voller Hoehe, und schauten sonst als dunkler Streifen zwischen Stein und Fahrbahn heraus (Hornung)
            pr=np.array([[-.038,-.07,0],[-.034,.0,0],[-.022,.86,0],[-.006,1.0,0],[.116,1.02,0],[.134,1.0,-.018]])          # hinten 45 Grad in den Gehweg hinein: eine senkrechte Rueckseite stand 1 cm heraus und zog eine schwarze Linie
            for ty,w in((1,1.),(2,1.),(3,.7)):
                m=np.nonzero(seg==ty)[0]
                if not len(m):continue
                def ring(ix):
                    h=kh[ix] if ty==1 else ring_flach(c,q[ix,0],q[ix,1],np.full(len(ix),.103)) if ty==2 else np.where(io[m],.010,.028);o=[]
                    for a_,b_,c_ in pr:o.append(np.c_[q[ix,0]+a[ix,0]*a_*(w if a_>.05 else 1),y[ix]+(h*b_ if b_>0 else b_)+(.004 if b_>=1 else 0)+c_,q[ix,1]+a[ix,1]*a_*(w if a_>.05 else 1)])
                    return o
                A,E=ring(m),ring(nxt[m]);pl=np.r_[0,np.cumsum(np.hypot(np.diff(pr[:,0]),np.diff(pr[:,1])*.115))];ca=np.floor((mid[m,0]+W/2)/TS).astype(int);ro=np.floor((mid[m,1]+H/2)/TS).astype(int)
                for cc in set(zip(ca,ro)):
                    if not(0<=cc[0]<NC and 0<=cc[1]<NR):continue
                    z=(ca==cc[0])&(ro==cc[1])
                    # weiche Normalen nur auf der Fase selbst: Vorderseite und Oberseite bleiben flach, mit klarer Kante (ueber alle drei gemittelt sah der Stein rund aus)
                    fn=[]
                    for f in range(5):
                        g=np.cross(E[f][z]-A[f][z],A[f+1][z]-A[f][z]);g=g/np.maximum(np.linalg.norm(g,axis=1,keepdims=True),1e-9);fn.append(np.where((g[:,1:2]<-.2)|(np.einsum('ij,ij->i',g[:,[0,2]],-nx[m][z])[:,None]<-.5),-g,g) if f<4 else np.where(g[:,1:2]<0,-g,g))
                    for f in range(5):
                        n0=fn[f]+(fn[f-1] if f==2 else 0)*1. if f<4 else fn[3];n1=fn[f]+(fn[f+1] if f==2 else fn[3] if f==4 else 0)*1.;n0=n0/np.linalg.norm(n0,axis=1,keepdims=True);n1=n1/np.linalg.norm(n1,axis=1,keepdims=True)
                        vq,iq=quads(A[f][z],E[f][z],E[f+1][z],A[f+1][z]);N=np.stack([n0,n0,n1,n1],1).reshape(-1,3);tr_=iq.reshape(-1,3);gg=np.cross(vq[tr_[:,1]]-vq[tr_[:,0]],vq[tr_[:,2]]-vq[tr_[:,0]]);bad=np.einsum('ij,ij->i',-gg,N[tr_[:,0]])<0;tr_[bad]=tr_[bad][:,[0,2,1]]
                        k_=z.sum();sa,se=s[m][z]%1000,s[m][z]%1000+ln[m][z];U_=np.stack([np.c_[sa,np.full(k_,pl[f])],np.c_[se,np.full(k_,pl[f])],np.c_[se,np.full(k_,pl[f+1])],np.c_[sa,np.full(k_,pl[f+1])]],1).reshape(-1,2)
                        out.setdefault(cc,[]).append((vq,N,U_,np.tile([.115 if ty==1 else .03,0],(len(vq),1)),np.c_[np.zeros(len(vq)),np.full(len(vq),ty/4),np.tile(gr[m][z],4).reshape(4,-1).T.ravel().astype(float),np.ones(len(vq))],tr_));tot+=len(tr_)
    c.bg.log('Randsteine Dreiecke',tot);return out
# ------------------------------------------------------------------ A8-Bruecke (eigenes Netz ueber der Unterfuehrung)
def build_bridge(c):
    D=c.n['cor']['DECK'];ax=LineString(c.n['cor']['line']);SH=lambda p:samp(c.f['SH'],p[:,0],p[:,1]);B=[Buf(),Buf()]
    hwy=unary_union([shapely.make_valid(LineString(ch['p']).buffer(ch['w'].mean()/2,cap_style='flat')) for ch in c.ch if ch['k']=='motorway' and LineString(ch['p']).distance(D)<1])
    ln=[shapely.segmentize(D.exterior,1.6)];ln+=[g for g in [shapely.segmentize(hwy.boundary.intersection(D.buffer(-.02)),2.)] if not g.is_empty]
    for ch in c.ch:
        if ch['k']=='motorway' and LineString(ch['p']).intersects(D):ln.append(shapely.segmentize(LineString(ch['p']).intersection(D),2.))
    V,Sg=seglines(shapely.unary_union(ln,grid_size=.004));x0,z0,x1,z1=D.bounds;X,Z=[a.ravel() for a in np.meshgrid(np.arange(x0,x1,2.),np.arange(z0,z1,2.))];lt=cKDTree(V);m=shapely.contains_xy(D.buffer(-.9),X,Z)&(lt.query(np.c_[X,Z])[0]>.9)
    q=tr.triangulate(dict(vertices=np.vstack([V,np.c_[X,Z][m]])-[x0,z0],segments=Sg),'pQ');v=q['vertices']+[x0,z0];t=q['triangles'].astype(np.int64);a=v[t];ar=(a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,2,0]-a[:,0,0])*(a[:,1,1]-a[:,0,1]);t=np.where((ar>0)[:,None],t,t[:,[0,2,1]]);ce=v[t].mean(1);ok=shapely.contains_xy(D,ce[:,0],ce[:,1])&(np.abs(ar)>1e-3);t=t[ok];ce=ce[ok];y=SH(v)
    rd=shapely.contains_xy(hwy,ce[:,0],ce[:,1]);e=1.
    n=np.stack([samp(c.f['SH'],v[:,0]-e,v[:,1])-samp(c.f['SH'],v[:,0]+e,v[:,1]),np.full(len(v),2*e),samp(c.f['SH'],v[:,0],v[:,1]-e)-samp(c.f['SH'],v[:,0],v[:,1]+e)],1);n/=np.linalg.norm(n,axis=1,keepdims=True);V3=np.c_[v[:,0],y,v[:,1]]
    nr=near(c,v,c.kA,c.iA);de=shapely.distance(hwy.boundary,shapely.points(v));B[0].add(V3,n,nr[:,:2],np.c_[np.minimum(de,12),nr[:,2]],np.c_[c.age[nr[:,3].astype(int)],np.zeros(len(v)),np.full(len(v),.33),np.zeros(len(v))],t[rd])
    con=lambda k:np.tile([1.,0,0,1],(k,1));TH=1.15
    if (~rd).any():B[1].add(V3,n,v,np.zeros((len(v),2)),con(len(v)),t[~rd])
    B[1].add(V3-[0,TH,0],np.tile([0,-1.,0],(len(v),1)),v,np.zeros((len(v),2)),con(len(v)),t[:,[0,2,1]])          # Unterseite
    # Kappen + Gesims an den beiden Aussenkanten (parallel zur Autobahn)
    from shapely.geometry.polygon import orient
    ex=orient(D,1.).exterior;q=shapely.get_coordinates(shapely.segmentize(ex,1.6))[:-1];d=np.roll(q,-1,0)-q;l=np.hypot(*d.T);d/=l[:,None];o=np.c_[d[:,1],-d[:,0]]
    a8=[ch for ch in c.ch if ch['k']=='motorway' and LineString(ch['p']).distance(D)<30][0];j=cKDTree(a8['p']).query(q)[1];j=np.minimum(j,len(a8['p'])-2);ad=a8['p'][j+1]-a8['p'][j];ad/=np.hypot(*ad.T)[:,None];side=np.abs(np.einsum('ij,ij->i',ad,d))>.8
    yq=SH(q);nx=np.roll(np.arange(len(q)),-1);rails=[]
    prof=[(-.95,.0),(-.94,.13),(.22,.17),(.24,.14),(.24,-.42),(.0,-.45),(.0,-TH)]
    def wall(A,E,flip=None):
        vq,iq=quads(A,E,E+0,A+0)
    S_=0
    for i in np.nonzero(side)[0]:
        k=nx[i];oi=o[i]
        for (a0,h0),(a1,h1) in zip(prof[:-1],prof[1:]):
            P=[np.r_[q[i]+oi*a0,yq[i]+h0],np.r_[q[k]+oi*a0,yq[k]+h0],np.r_[q[k]+oi*a1,yq[k]+h1],np.r_[q[i]+oi*a1,yq[i]+h1]];P=np.array(P)[:,[0,2,1]];g=np.cross(P[2]-P[0],P[1]-P[0]);g/=max(np.linalg.norm(g),1e-9)
            want=np.array([oi[0]*(h0-h1),(a1-a0),oi[1]*(h0-h1)]);ii=np.array([0,1,2,0,2,3])
            if g@want<0:g=-g;ii=ii[[0,2,1,3,5,4]]
            B[1].add(P,np.tile(g,(4,1)),P[:,[0,1]]+P[:,[2,2]]*[1,0],np.zeros((4,2)),con(4),ii)
        rails.append((np.r_[q[i]+oi*.02,yq[i]+.16],np.r_[q[k]+oi*.02,yq[k]+.16]))
    # Stirnseiten der Platte an den Widerlagern
    for i in np.nonzero(~side)[0]:
        k=nx[i];A=np.array([[q[i][0],yq[i],q[i][1]],[q[k][0],yq[k],q[k][1]]]);vq=np.array([A[0],A[1],A[1]-[0,TH,0],A[0]-[0,TH,0]]);g=np.cross(vq[2]-vq[0],vq[1]-vq[0]);g/=np.linalg.norm(g);ii=np.array([0,1,2,0,2,3]);w=np.array([o[i][0],0,o[i][1]])
        if g@w<0:g=-g;ii=ii[[0,2,1,3,5,4]]
        B[1].add(vq,np.tile(g,(4,1)),vq[:,[0,1]],np.zeros((4,2)),con(4),ii)
    # Stahlgelaender
    R_=Buf()
    def bar(a,b,r):
        a,b=np.array(a),np.array(b);u=b-a;L=np.linalg.norm(u);u/=L;s=np.cross(u,[0,1,0] if abs(u[1])<.9 else [1,0,0]);s/=np.linalg.norm(s);w=np.cross(u,s);K=6;an=np.arange(K+1)/K*2*np.pi;rg=np.cos(an)[:,None]*s+np.sin(an)[:,None]*w;vv=np.concatenate([a+rg*r,b+rg*r]);i=np.arange(K);ii=np.concatenate([np.c_[i,i+1,i+K+1],np.c_[i+1,i+K+2,i+K+1]]);g=np.cross(vv[ii[0][2]]-vv[ii[0][0]],vv[ii[0][1]]-vv[ii[0][0]])
        if g@rg[0]<0:ii=ii[:,[0,2,1]]
        R_.add(vv,np.concatenate([rg,rg]),np.zeros((len(vv),2)),np.zeros((len(vv),2)),con(len(vv)),ii)
    for a,b in rails:
        a=a[[0,2,1]];b=b[[0,2,1]]
        for h in(1.02,.62,.28):bar(a+[0,h,0],b+[0,h,0],.03 if h>1 else .018)
        bar(a-[0,.05,0],a+[0,1.02,0],.028)
    # Schutzplanken (Stahl-Leitplanke) neben dem Gelaender und beidseits des Mittelstreifens
    col=[B[0].get(),B[1].get()];ph=[np.concatenate([g[0][g[5]] for g in col[:1]]),np.concatenate([g[0][g[5]] for g in col[1:]])]
    return B[0].get(),B[1].get(),R_.get(),ph
# ------------------------------------------------------------------ mittlere + ferne Kacheln
def grid_mesh(h,x0,z0,step,thr,skirt):
    n=h.shape[0]-1;e=rtin_err(h.astype(np.float32),n);t=rtin_mesh(e,n,thr);u,i=np.unique(t,return_inverse=True);i=i.reshape(-1,3);jj,ii=np.divmod(u,n+1);v=np.c_[x0+ii*step,h[jj,ii],z0+jj*step];a=v[i];ar=(a[:,1,0]-a[:,0,0])*(a[:,2,2]-a[:,0,2])-(a[:,2,0]-a[:,0,0])*(a[:,1,2]-a[:,0,2]);i=np.where((ar>0)[:,None],i,i[:,[0,2,1]])
    E=np.concatenate([i[:,[0,1]],i[:,[1,2]],i[:,[2,0]]]);V=[v];I=[i.ravel()];m=len(v)
    for ax,co in((0,x0),(0,x0+n*step),(2,z0),(2,z0+n*step)):
        on=np.abs(v[:,ax]-co)<1e-3;q=E[on[E[:,0]]&on[E[:,1]]];A,B_=v[q[:,0]],v[q[:,1]];vq,iq=quads(B_,A,A-[0,skirt,0],B_-[0,skirt,0]);V.append(vq);I.append(iq+m);m+=len(vq)
    return np.concatenate(V).astype(np.float32),np.concatenate(I).astype(np.int32)
# ------------------------------------------------------------------ Wasserflaechen
def build_water(c):
    B=Buf();up=lambda n:np.tile([0,1.,0],(n,1));wc=lambda n:np.tile([0,0,0,1.],(n,1))
    for q,l in c.wat['streams']:
        l=np.broadcast_to(np.asarray(l,float),len(q)).copy();n=gn.normals(q);s=np.r_[0,np.cumsum(np.hypot(*np.diff(q,axis=0).T))];k=len(q);sl=np.abs(np.gradient(l,np.maximum(s,s+0*s)+np.arange(k)*1e-6));sp=np.clip(.12+sl*5,.12,.8)
        O=[-1.5,-.75,0,.75,1.5];V=np.concatenate([np.c_[q[:,0]+n[:,0]*o,l,q[:,1]+n[:,1]*o] for o in O]);U=np.concatenate([np.c_[s,np.full(k,o)] for o in O]);S2=np.tile(np.c_[sp,np.zeros(k)],(5,1));i=np.arange(k-1);I=np.concatenate([np.r_[np.c_[i+a*k,i+1+a*k,i+(a+1)*k],np.c_[i+1+a*k,i+1+(a+1)*k,i+(a+1)*k]] for a in range(4)])
        a=V[I];ar=(a[:,1,0]-a[:,0,0])*(a[:,2,2]-a[:,0,2])-(a[:,2,0]-a[:,0,0])*(a[:,1,2]-a[:,0,2]);I=np.where((ar>0)[:,None],I,I[:,[0,2,1]]);B.add(V,up(len(V)),U,S2,wc(len(V)),I)
    for g,l in c.wat['water']:
        for p in c.bg.geoms(g.buffer(.6)):
            if p.geom_type!='Polygon':continue
            V,Sg=seglines(shapely.unary_union([shapely.segmentize(p.exterior,4)]+[shapely.segmentize(r,4) for r in p.interiors],grid_size=.01));q=tr.triangulate(dict(vertices=V-V[0],segments=Sg),'pQ');v=q['vertices']+V[0];t=q['triangles'].astype(np.int64);ce=v[t].mean(1);t=t[shapely.contains_xy(p,ce[:,0],ce[:,1])]
            a=v[t];ar=(a[:,1,0]-a[:,0,0])*(a[:,2,1]-a[:,0,1])-(a[:,2,0]-a[:,0,0])*(a[:,1,1]-a[:,0,1]);t=np.where((ar>0)[:,None],t,t[:,[0,2,1]]);B.add(np.c_[v[:,0],np.full(len(v),l),v[:,1]],up(len(v)),v,np.zeros((len(v),2)),wc(len(v)),t)
    return B.get()
