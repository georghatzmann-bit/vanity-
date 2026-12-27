"""BODEN: Fahrbahnmarkierungen, Schachtdeckel, Strassenablaeufe, Parkbuchten (als leicht erhoehte Abziehbilder)."""
import math,numpy as np,shapely
from shapely import LineString,Polygon,Point
from shapely.ops import unary_union
from scipy.spatial import cKDTree
import ground_net as gn
from ground_net import RANK
from ground_mesh import samp,crown,ramp_f,ASPH,HWY,PAVE,PARKA,PARKP,WALK,GRAV,DIRT,TS,W,H,NC,NR,quads
class M:
    def __init__(s,c):s.c=c;s.o={};s.nq=0
    def hy(s,p,kind):
        p=np.asarray(p,float).reshape(-1,2)
        if kind=='H':return samp(s.c.f['SH'],p[:,0],p[:,1])+crown(ASPH,True,s.c.eA.query(p)[0])*ramp_f(s.c,p)
        if kind=='A':return samp(s.c.f['SA'],p[:,0],p[:,1])+crown(ASPH,True,s.c.eA.query(p)[0])
        y=samp(s.c.f['SB'],p[:,0],p[:,1])+crown(ASPH,False,s.c.eB.query(p)[0])
        if kind=='F':y=np.where(shapely.contains_xy(s.car,p[:,0],p[:,1]),s.hy(p,'A'),y)+.007          # Radfurt: laeuft ueber Einfahrt und Fahrbahnrand, je nach Belag die richtige Hoehe
        return y
    def quad(s,Q,uv,ty,w,kind,wear=.3,lift=.006,seed=None):
        """Q (m,4,2) Ecken; uv (m,4,2)"""
        Q=np.asarray(Q,float).reshape(-1,4,2);m=len(Q)
        if not m:return
        y=s.hy(Q.reshape(-1,2),kind).reshape(m,4)+lift;V=np.stack([Q[...,0],y,Q[...,1]],2);uv=np.asarray(uv,float).reshape(m,4,2);rng=np.random.default_rng(s.nq+3);sd=rng.random(m) if seed is None else np.full(m,seed)
        a=(Q[:,1,0]-Q[:,0,0])*(Q[:,2,1]-Q[:,0,1])-(Q[:,2,0]-Q[:,0,0])*(Q[:,1,1]-Q[:,0,1]);fl=a<0;V[fl]=V[fl][:,::-1];uv[fl]=uv[fl][:,::-1]
        N=np.cross(V[:,2]-V[:,0],V[:,1]-V[:,0]);N/=np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9);N=np.where(N[:,1:2]<0,-N,N);ce=Q.mean(1);co=np.floor((ce[:,0]+W/2)/TS).astype(int);ro=np.floor((ce[:,1]+H/2)/TS).astype(int);s.nq+=m
        for k in set(zip(co,ro)):
            if not(0<=k[0]<NC and 0<=k[1]<NR):continue
            z=np.nonzero((co==k[0])&(ro==k[1]))[0];n=len(z);i=(np.arange(n)[:,None]*4+np.array([0,1,2,0,2,3])).reshape(-1,3)
            s.o.setdefault(k,[]).append((V[z].reshape(-1,3),np.repeat(N[z],4,0),uv[z].reshape(-1,2),np.tile([ty,w],(4*n,1)),np.repeat(np.c_[np.full(n,wear),sd[z],np.zeros(n),np.ones(n)],4,0),i))
    def band(s,p,w,kind,wear=.3,dash=None,ok=None,s0=0.):
        """Linie der Breite w entlang p; dash=(Strich,Luecke); ok(punkte)->Maske"""
        p=np.asarray(p,float);L=np.r_[0,np.cumsum(np.hypot(*np.diff(p,axis=0).T))]
        if L[-1]<.2:return
        if dash:
            a=np.arange(s0,L[-1],dash[0]+dash[1]);iv=[(x,min(x+dash[0],L[-1])) for x in a if L[-1]-x>dash[0]*.4]
        else:iv=[(0,L[-1])]
        Q=[];UV=[];n=gn.normals(p)
        for a,b in iv:
            k=max(1,int(math.ceil((b-a)/2.2)));u=np.linspace(a,b,k+1);x=np.c_[np.interp(u,L,p[:,0]),np.interp(u,L,p[:,1])];m=np.c_[np.interp(u,L,n[:,0]),np.interp(u,L,n[:,1])];m/=np.maximum(np.hypot(*m.T),1e-6)[:,None];g=np.ones(k,bool) if ok is None else ok((x[1:]+x[:-1])/2)
            l,r=x+m*w/2,x-m*w/2
            for j in range(k):
                if g[j]:Q.append([l[j],l[j+1],r[j+1],r[j]]);UV.append([[u[j],w/2],[u[j+1],w/2],[u[j+1],-w/2],[u[j],-w/2]])
        if Q:s.quad(Q,UV,0,w,kind,wear)
    def stamp(s,p,d,sx,sy,ty,kind,wear=.2,lift=.008):
        """Abziehbild-Rechteck: Mitte p, Richtung d, sx laengs, sy quer"""
        d=np.asarray(d,float);d=d/np.hypot(*d);n=np.array([-d[1],d[0]]);p=np.asarray(p,float);a,b=d*sx/2,n*sy/2;s.quad([[p-a-b,p+a-b,p+a+b,p-a+b]],[[[0,0],[0,1],[1,1],[1,0]]] if ty!=4 else [[[0,1],[0,0],[1,0],[1,1]]],ty,sx,kind,wear,lift)
def build(c):
    m=M(c);RD=c.bg.load_map()[0];roads=RD['roads'];ch=c.ch;rng=np.random.default_rng(12);jd=c.n['ndx']
    seal=unary_union([p for p,k in zip(c.P,c.K) if k in(1,2,3,7,8)]);shapely.prepare(seal);car=unary_union([p for p,k,ca in zip(c.P,c.K,c.C) if ca]);shapely.prepare(car);walk=unary_union([p for p,k in zip(c.P,c.K) if k==WALK]);shapely.prepare(walk);m.car=car
    pave=unary_union([p for p,k in zip(c.P,c.K) if k==PAVE]);shapely.prepare(pave);hw_=unary_union([p for p,k in zip(c.P,c.K) if k==HWY]+[c.n['cor']['DECK']]);shapely.prepare(hw_)
    # wo von Hand gezeichnet ist, keine errechneten Linien; auf belegten Ortsstrassen keine Mittellinie
    UB=unary_union([Polygon(u['bereich']).buffer(0) for u in gn.BELEGT['umbau']['liste']]+[Polygon(q).buffer(0) for q in gn.BELEGT.get('keine_linie',{}).get('flaechen',[])]);shapely.prepare(UB);KM=gn.BELEGT['keine_mittellinie']['liste']
    for ci,C in enumerate(ch):
        p,s,w=C['p'],C['s'],C['w'];n=gn.normals(p);N_=len(p)
        if N_<3:continue
        sg=C['seg'];att=lambda i:roads[sg[min(max(i,0),len(sg)-1)][0]]
        # Kreuzungen auf dieser Kette: Leitlinie aussetzen, wo eine gleich-/hoeherrangige Strasse kreuzt
        gap=np.zeros(N_,bool)
        for nd_,i in C['nodes']:
            for cj,j in jd.get(nd_,[]):
                if cj==ci:continue
                D=ch[cj]
                if not D['pr'].any() and D['k'] not in('motorway','motorway_link'):continue
                if RANK[D['k']]>=RANK[C['k']] or D['w'][j]>=w[i]-.2 and RANK[D['k']]>4:gap|=np.abs(s-s[i])<D['w'][j]/2+2.5
        i=0
        while i<len(sg):
            r=att(i);e=i
            while e+1<len(sg) and sg[e+1][0]==sg[i][0]:e+=1
            q=p[i:e+2];nn=n[i:e+2];hw=w[i:e+2]/2;k=r['k'];rev=sg[i][1];g=gap[i:e+2];T=cKDTree(q);tn=C['town'][i:e+2].mean()>.5;one=r.get('o',0);l=r.get('l')
            line=lambda o:q+nn*np.broadcast_to(o,len(q))[:,None]
            def free(x):
                o=~g[T.query(x)[1]]&~shapely.contains_xy(pave,x[:,0],x[:,1])&~shapely.contains_xy(UB,x[:,0],x[:,1])
                for na,x0,z0,x1,z1 in KM:
                    if na==r.get('n'):o&=~((x[:,0]>x0)&(x[:,0]<x1)&(x[:,1]>z0)&(x[:,1]<z1))
                return o
            def edge_ok(sd):
                def f(x):
                    j=T.query(x)[1];y=x+nn[j]*sd*.75;return ~shapely.contains_xy(seal,y[:,0],y[:,1])&~shapely.contains_xy(pave,x[:,0],x[:,1])&~shapely.contains_xy(UB,x[:,0],x[:,1])
                return f
            if k=='motorway':
                m.band(line(hw-.45),.3,'H',.15);m.band(line(-hw+.45),.3,'H',.15);L_=l or 3;W_=float(w[i:e+2].mean());le=1.0;lw=3.6
                sd=1 if not rev else -1                                                              # links in Fahrtrichtung = Mittelstreifen
                for a in range(1,L_+1):
                    o=sd*(hw-le-a*lw);
                    if a==L_:m.band(line(o),.3,'H',.15)
                    else:m.band(line(o),.15,'H',.15,(6,12),s0=(-s[i])%18)
            elif k=='motorway_link':
                for sd in(1,-1):m.band(line(sd*(hw-.35)),.15,'H',.2,ok=lambda x,f_=edge_ok(sd):f_(x)&shapely.contains_xy(hw_,x[:,0],x[:,1]))
                if l and l>=2:m.band(line(0),.12,'H',.2,(3,6),lambda x:shapely.contains_xy(hw_,x[:,0],x[:,1]))
            elif k in('secondary','tertiary') and not r.get('j') and q is not None:
                ds=(3,6) if tn else (4,8);wr=.42 if tn else .25;z0=(-s[i])%sum(ds)
                if l==3:
                    sd=1 if not rev else -1;m.band(line(sd*hw/3),.12,'A',wr,ok=free);m.band(line(-sd*hw/3),.12,'A',wr,(3,6),free,z0)
                elif l==4:
                    for o in(.14,-.14):m.band(line(o),.12,'A',wr,ok=free)
                    for o in(.5,-.5):m.band(line(o*hw),.12,'A',wr,(3,6),free,z0)
                elif one and (l or 1)>1:m.band(line(0),.12,'A',wr,(3,6),free,z0)
                elif not one and w[i]>5.4:m.band(line(0),.12,'A',wr,ds,free,z0)
                if not tn:
                    for sd in(1,-1):m.band(line(sd*(hw-.28)),.12,'A',.35,ok=edge_ok(sd))
            if r.get('j') and w[i]>5.5:                                                              # Kreisel: Wartelinie an den Zufahrten
                for sd in(1,-1):
                    f=lambda x,sd=sd:shapely.contains_xy(car,*(x+nn[T.query(x)[1]]*sd*1.1).T)
                    ce=q.mean(0);out=np.einsum('ij,ij->i',q-ce,nn).mean()>0
                    if (sd>0)==out or not r['p'][0]==r['p'][-1]:m.band(line(sd*(hw-.05)),.3,'A',.3,(.5,.35),f)
            i=e+1
        # Schachtdeckel, Ablaeufe, Schieberkappen
        if C['k'] in('secondary','tertiary','residential','living_street') and s[-1]>25:
            u=rng.uniform(6,25)
            while u<s[-1]-4:
                i=min(int(np.searchsorted(s,u)),N_-2)
                if C['town'][i] and C['cl'][min(i,len(sg)-1)] in(ASPH,PAVE):
                    x=p[i]+n[i]*rng.choice([-1,1])*rng.uniform(.3,.9);d=p[i+1]-p[i];o=d if rng.random()<.5 else [1,.3];oh=any(np.hypot(x[0]-a_,x[1]-b_)<r_ for a_,b_,r_ in gn.BELEGT['kein_deckel']['liste'])      # Foto zeigt dort keinen
                    if not oh:m.stamp(x,o,.80,.80,1,'A')
                    if rng.random()<.4:
                        x=p[i]+d/np.hypot(*d)*rng.uniform(1,2)+n[i]*rng.uniform(-1.3,1.3)
                        if not oh:m.stamp(x,d,.2,.2,3,'A')
                u+=rng.uniform(28,46)
            u=rng.uniform(4,18);sd=1
            while u<s[-1]-4:
                i=min(int(np.searchsorted(s,u)),N_-2)
                if C['town'][i] and w[i]>3.4:
                    x=p[i]+n[i]*sd*(w[i]/2-.29);o=p[i]+n[i]*sd*(w[i]/2+.4)
                    if c.JT.query(p[i])[0]>w[i]/2+5 and abs(c.eA.query(x)[0]-.29)<.12:m.stamp(x,p[i+1]-p[i],.5,.5,2,'A')
                sd=-sd;u+=rng.uniform(14,24)
    # ---- Halt-/Wartelinien, Zebrastreifen
    pr=[i for i,C in enumerate(ch) if C['pr'].any()];PQ=np.vstack([ch[i]['p'] for i in pr]);PI=np.concatenate([np.full(len(ch[i]['p']),i) for i in pr]);PJ=np.concatenate([np.arange(len(ch[i]['p'])) for i in pr]);pt=cKDTree(PQ)
    def at(x,z,R=5):
        d,i=pt.query([x,z])
        if d>R:return None
        C=ch[PI[i]];j=PJ[i];j2=min(j,len(C['p'])-2);d=C['p'][j2+1]-C['p'][j2];return C,j,C['p'][j],d/np.hypot(*d),C['w'][j]/2,PI[i]
    nz=0
    for q in RD['pts']:
        if q[0] in('traffic_signals','give_way','stop','sign:205'):
            a=at(q[1],q[2],7)
            if not a:continue
            C,j,p0,d,hw,ci=a;best=None
            for nd_,i in C['nodes']:
                if len([1 for cj,_ in jd.get(nd_,[]) if ch[cj]['pr'].any()])>1:
                    ds=C['s'][i]-C['s'][j]
                    if abs(ds)<32 and (best is None or abs(ds)<abs(best)):best=ds
            if best is None or RANK[C['k']]>=8:continue
            if any(roads[ch[cj]['seg'][min(i,len(ch[cj]['seg'])-1)][0]].get('j') for nd_,i0 in C['nodes'] if abs(C['s'][i0]-C['s'][j]-best)<.01 for cj,i in jd.get(nd_,[])):continue   # Kreisel hat seine eigene Wartelinie
            dr=d*(1 if best>0 else -1);rt=np.array([-dr[1],dr[0]]);x=p0
            if q[0] in('give_way','sign:205') and abs(best)>1:
                # bis an die Kante der Hauptstrasse vorziehen
                D=max((ch[cj]['w'][i]/2 for nd_,i0 in C['nodes'] if abs(C['s'][i0]-C['s'][j]-best)<.01 for cj,i in jd.get(nd_,[]) if ch[cj] is not C),default=3);
                if abs(best)>D+.8:x=p0+dr*(abs(best)-D-.8)
            one=bool(roads[C['seg'][min(j,len(C['seg'])-1)][0]].get('o'));a0,a1=(-hw+.3 if one else .15),hw-.3
            L=[x+rt*a0,x+rt*a1]
            if q[0] in('traffic_signals','stop'):m.band(L,.5,'A',.3)
            else:m.band(L,.4,'A',.3,(.5,.25))
    for x,z,kind,mk in c.n['osm']['cross']:
        a=at(x,z,4)
        if not a:continue
        C,j,p0,d,hw,ci=a;rt=np.array([-d[1],d[0]]);p0=p0+d*((np.array([x,z])-p0)@d)
        if kind in('marked','uncontrolled','zebra') or mk=='zebra':
            k=int((2*hw-.3)/1.0);o0=-(k-1)*.5;nz+=1
            for i in range(k):y=p0+rt*(o0+i);m.band([y-d*2,y+d*2],.5,'A',.35)
        elif kind=='traffic_signals':
            for o in(-2,2):m.band([p0+d*o-rt*(hw-.2),p0+d*o+rt*(hw-.2)],.12,'A',.35,(.5,.2))
    # ---- Zone 30 auf der Fahrbahn
    for q in RD['pts']:
        if q[0]=='sign:274.1[30]':
            a=at(q[1],q[2],8)
            if a:C,j,p0,d,hw,ci=a;m.stamp(p0,d,3.4,1.9,4,'A',.45)
    # ---- Sperrflaechen
    for h in c.n['hatch']:
        if h.area<3:continue
        kind='H' if shapely.contains_xy(hw_,*np.array(h.representative_point().coords[0])) else 'A';r=shapely.get_coordinates(h.minimum_rotated_rectangle);e=r[1]-r[0];f=r[2]-r[1];e=e if np.hypot(*e)>np.hypot(*f) else f;e=e/np.hypot(*e);u=np.array([e[0]*.7-e[1]*.7,e[1]*.7+e[0]*.7]);v=np.array([-u[1],u[0]]);ce=np.array(h.centroid.coords[0])
        for o in np.arange(-60,60,1.5):
            l=LineString([ce+v*o-u*80,ce+v*o+u*80]).intersection(h.buffer(-.15))
            for g in c.bg.geoms(l):
                if g.geom_type=='LineString' and g.length>.4:m.band(np.array(g.coords),.5,kind,.25)
        m.band(np.array(shapely.segmentize(h.buffer(-.1).exterior,2).coords),.12,kind,.25)
    # ---- Parkbuchten
    np_=0
    for p,k,ca in zip(c.P,c.K,c.C):
        if k not in(PARKA,PARKP) or p.area<14 or k==PARKP and p.area<40:continue
        if any(Polygon(q).contains(p.representative_point()) for q in gn.BELEGT['keine_striche']['flaechen']+[q['p'] for q in gn.BELEGT['flaechen']['liste']]):continue   # belegte Flaechen: nur belegte Striche
        r=p.minimum_rotated_rectangle
        if p.area/r.area<.62:continue
        co=shapely.get_coordinates(r)[:4];e,f=co[1]-co[0],co[2]-co[1]
        if np.hypot(*e)<np.hypot(*f):co=np.roll(co,-1,0);e,f=co[1]-co[0],co[2]-co[1]
        a,b=np.hypot(*e),np.hypot(*f);e/=a;f/=b;ins=p.buffer(-.08);kind='A' if ca else 'B';np_+=1
        def ln(A,B):
            for g in c.bg.geoms(LineString([A,B]).intersection(ins)):
                if g.geom_type=='LineString' and g.length>1:m.band(np.array(g.coords),.1,kind,.45)
        if b<3.3:
            n=max(1,round(a/5.8))
            for i in range(n+1):ln(co[0]+e*(a*i/n+(.06 if i==0 else -.06 if i==n else 0)),co[0]+e*(a*i/n)+f*b)
            continue
        rows=[(0,b)] if b<7.5 else [(0,b/2),(b/2,b)] if b<13 else [(0,5),(b-5,b)]+([(b/2-5,b/2),(b/2,b/2+5)] if b>27 else [])
        n=max(1,round(a/2.5))
        for u,v in rows:
            for i in range(n+1):ln(co[0]+e*(a*i/n+(.06 if i==0 else -.06 if i==n else 0))+f*u,co[0]+e*(a*i/n)+f*v)
        if 7.5<=b<13:ln(co[0]+f*b/2,co[0]+f*b/2+e*a)
    for q in gn.BELEGT['parkplatz']['liste']:                                        # belegte Parkplaetze: Trennstriche der Stellplaetze
        for a_,b_,c_,d_ in q['striche']:m.band([[a_,b_],[c_,d_]],.12,'B',.4)
    # ---- einzeln belegte Markierungen (Strassenfotos)
    for x,z,dx,dz in gn.BELEGT['marken']['zahl30']:m.stamp([x,z],[dx,dz],4.6,1.9,4,'A',.35)
    BM=gn.BELEGT['marken'];fs,fl=BM.get('furt_mass',[.5,.35])
    for q_,w_,st_,lu_,*a_ in BM['linie']:m.band(q_,w_,a_[0] if a_ else 'B',.35,(st_,lu_) if st_ else None)
    for art,x,z,a_,b_ in BM.get('pfeil',[]):                                          # Richtungspfeile nach RMS: Schaft, Spitze geradeaus (g), links (l), rechts (r)
        e=np.array([a_-x,b_-z],float);l_=np.hypot(*e);e/=l_;f=np.array([-e[1],e[0]]);o=np.array([x,z],float);P_=lambda u,v:o+e*u+f*v      # f zeigt in Fahrtrichtung nach rechts
        def tri(A,B,C):D=(np.array(B)+C)/2;m.quad([[A,B,D,C]],[[[0,0]]*4],0,1.,'A',.3)
        m.band([P_(0,0),P_(l_-1.1 if 'g' in art else l_*.62,0)],.16,'A',.3)
        if 'g' in art:tri(P_(l_,0),P_(l_-1.3,-.28),P_(l_-1.3,.28))
        for k_,sg in(('l',-1),('r',1)):
            if k_ in art:u=l_*(.45 if 'g' in art else .62);m.band([P_(u,0),P_(u+l_*.16,sg*.42)],.16,'A',.3);tri(P_(u+l_*.33,sg*.85),P_(u+l_*.02,sg*.62),P_(u+l_*.30,sg*.22))
    for q_ in BM.get('sperr',[]):                                                     # Sperrflaeche: Schraegstreifen 0,4 m, alle 1,1 m, entlang z
        g_=Polygon(q_).buffer(-.12);x0,z0,x1,z1=g_.bounds
        for x in np.arange(x0+.5,x1,1.1):
            for l_ in c.bg.geoms(LineString([(x,z0-1),(x,z1+1)]).intersection(g_)):
                if l_.geom_type=='LineString' and l_.length>.4:m.band(np.array(l_.coords),.4,'A',.3)
    for a_,b_,w_ in gn.BELEGT['marken']['furt']:
        a_,b_=np.array(a_,float),np.array(b_,float);r_=(b_-a_)/np.hypot(*(b_-a_));r_=np.array([-r_[1],r_[0]])*w_/2
        for sd in(1,-1):m.band([a_+r_*sd,b_+r_*sd],.25,'F',.3,(fs,fl),lambda x:~shapely.contains_xy(walk,x[:,0],x[:,1]))       # nur bis zum Weg, nicht darauf
    c.bg.log('Markierungen',m.nq,'Zebrastreifen',nz,'Parkflaechen',np_);return m.o
