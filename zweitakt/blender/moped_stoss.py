#!/usr/bin/env python3
"""Sucht bei JEDEM Katalogteil an JEDEM Moped sichtbare Fehler: haengt etwas in der Luft, steckt es in Nachbarteilen, sieht man gar keinen Unterschied zur Serie?
  1. cd game && godot --headless --path . --script res://dev/stoss_dump.gd -- --bike=beta --out=/ordner        (schreibt beta.bin und beta.json)
  2. python3 blender/moped_stoss.py /ordner beta [--nur=slot,slot] [--teil=id] [--mm=30]
Ausgabe je Teil:  LUFT  Stueck ohne Verbindung (Abstand in mm, Ort)   STECKT  schneidet ein Nachbarteil deutlich mehr als das Serienteil (Schnittlinie in mm, Ort)   LOSGELOEST  Nachbar haengt jetzt in der Luft   GLEICH  sieht aus wie Serie oder wie ein anderes Teil
Ort in Metern im Moped: x rechts, y hoch, z hinten. Ein STECKT ist ein Verdacht, kein Urteil: immer das Bild dazu ansehen (Klemmen und Schrauben duerfen ineinander sitzen)."""
import sys,json,numpy as np
from numba import njit
from scipy.spatial import cKDTree
ZELLE=.012
@njit(cache=True)
def raster(T,c):
    n=0
    for t in range(len(T)):
        a=[0,0,0];b=[0,0,0]
        for k in range(3):
            lo=min(T[t,0,k],T[t,1,k],T[t,2,k]);hi=max(T[t,0,k],T[t,1,k],T[t,2,k]);a[k]=int(np.floor(lo/c));b[k]=int(np.floor(hi/c))
        n+=(b[0]-a[0]+1)*(b[1]-a[1]+1)*(b[2]-a[2]+1)
    K=np.empty(n,np.int64);I=np.empty(n,np.int32);j=0
    for t in range(len(T)):
        a=[0,0,0];b=[0,0,0]
        for k in range(3):
            lo=min(T[t,0,k],T[t,1,k],T[t,2,k]);hi=max(T[t,0,k],T[t,1,k],T[t,2,k]);a[k]=int(np.floor(lo/c));b[k]=int(np.floor(hi/c))
        for x in range(a[0],b[0]+1):
            for y in range(a[1],b[1]+1):
                for z in range(a[2],b[2]+1):K[j]=((x+4096)<<26)|((y+4096)<<13)|(z+4096);I[j]=t;j+=1
    o=np.argsort(K);return K[o],I[o]
@njit(cache=True)
def kante(px,py,pz,qx,qy,qz,A,P,n):
    ax,ay,az=A[0,0],A[0,1],A[0,2];ux,uy,uz=A[1,0]-ax,A[1,1]-ay,A[1,2]-az;vx,vy,vz=A[2,0]-ax,A[2,1]-ay,A[2,2]-az;dx,dy,dz=qx-px,qy-py,qz-pz
    hx,hy,hz=dy*vz-dz*vy,dz*vx-dx*vz,dx*vy-dy*vx;det=ux*hx+uy*hy+uz*hz
    if abs(det)<1e-14:return False
    f=1./det;sx,sy,sz=px-ax,py-ay,pz-az;u=(sx*hx+sy*hy+sz*hz)*f
    if u<0. or u>1.:return False
    rx,ry,rz=sy*uz-sz*uy,sz*ux-sx*uz,sx*uy-sy*ux;v=(dx*rx+dy*ry+dz*rz)*f
    if v<0. or u+v>1.:return False
    w=(vx*rx+vy*ry+vz*rz)*f
    if w<0. or w>1.:return False
    P[n,0]=px+dx*w;P[n,1]=py+dy*w;P[n,2]=pz+dz*w;return True
@njit(cache=True)
def schnitt(V,R,K,I,c):
    """Laenge der Schnittlinie zwischen zwei Netzen und ihr Schwerpunkt, dazu der umschliessende Kasten"""
    L=0.;M=np.zeros(3);lo=np.full(3,9e9);hi=np.full(3,-9e9);seen=np.full(len(R),-1,np.int32);h=np.empty(3);P=np.empty((6,3))
    for t in range(len(V)):
        a=[0,0,0];b=[0,0,0];A=V[t]
        for k in range(3):a[k]=int(np.floor(min(A[0,k],A[1,k],A[2,k])/c));b[k]=int(np.floor(max(A[0,k],A[1,k],A[2,k])/c))
        for x in range(a[0],b[0]+1):
            for y in range(a[1],b[1]+1):
                for z in range(a[2],b[2]+1):
                    key=((x+4096)<<26)|((y+4096)<<13)|(z+4096);i=np.searchsorted(K,key)
                    while i<len(K) and K[i]==key:
                        r=I[i];i+=1
                        if seen[r]==t:continue
                        seen[r]=t;B=R[r];ok=True
                        for k in range(3):
                            if min(A[0,k],A[1,k],A[2,k])>max(B[0,k],B[1,k],B[2,k]) or max(A[0,k],A[1,k],A[2,k])<min(B[0,k],B[1,k],B[2,k]):ok=False;break
                        if not ok:continue
                        n=0
                        for e in range(3):
                            g=(e+1)%3
                            if n<6 and kante(A[e,0],A[e,1],A[e,2],A[g,0],A[g,1],A[g,2],B,P,n):n+=1
                            if n<6 and kante(B[e,0],B[e,1],B[e,2],B[g,0],B[g,1],B[g,2],A,P,n):n+=1
                        if n<2:continue
                        w=0.
                        for p in range(n):
                            for q in range(p):
                                w=max(w,(P[p,0]-P[q,0])**2+(P[p,1]-P[q,1])**2+(P[p,2]-P[q,2])**2)
                        w=np.sqrt(w);L+=w
                        for k in range(3):m=(P[0,k]+P[n-1,k])*.5;M[k]+=m*w;lo[k]=min(lo[k],m);hi[k]=max(hi[k],m)
    return L,(M/L if L>0 else M),lo,hi
@njit(cache=True)
def _fein(T,d,O):
    n=0
    for t in range(len(T)):
        e=0.
        for k in range(3):
            g=(k+1)%3;e=max(e,(T[t,k,0]-T[t,g,0])**2+(T[t,k,1]-T[t,g,1])**2+(T[t,k,2]-T[t,g,2])**2)
        k=min(14,int(np.sqrt(e)/d)+1)
        for u in range(k+1):
            for v in range(k+1-u):
                if len(O):
                    for x in range(3):O[n,x]=T[t,0,x]+(T[t,1,x]-T[t,0,x])*u/k+(T[t,2,x]-T[t,0,x])*v/k
                n+=1
    return n
def punkte(T,d=.004):O=np.empty((_fein(T,d,np.empty((0,3))),3));_fein(T,d,O);return np.unique(np.round(O,3),axis=0)
def inseln(T):
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    q=np.round(T.reshape(-1,3)*2e4).astype(np.int64);_,i=np.unique(q,axis=0,return_inverse=True);i=i.reshape(-1,3);n=i.max()+1
    return connected_components(coo_matrix((np.ones(2*len(i)),(np.r_[i[:,0],i[:,1]],np.r_[i[:,1],i[:,2]])),(n,n)),False)[1][i[:,0]]
def gleich(N,F):
    """Godot vergibt frei erzeugten Netzen bei jedem Aufbau neue Namen: gleiche Dreiecke = dasselbe Netz"""
    import hashlib
    da={};o=[]
    for i,(p,a,n) in enumerate(N):h=(p.split('/')[0],n,hashlib.md5(np.round(F[a:a+n],4).tobytes()).digest());o.append(da.setdefault(h,i))
    return o
def main():
    o,b=sys.argv[1:3];a=dict((x[2:].split('=',1)+['1'])[:2] for x in sys.argv[3:]);nur=a.get('nur','').split(',') if a.get('nur') else None;mm=float(a.get('mm',30))
    D=json.load(open(f'{o}/{b}.json'));F=np.fromfile(f'{o}/{b}.bin',np.float32).reshape(-1,3,3).astype(np.float64);N=D['netze'];ersatz=gleich(N,F);[f.__setitem__(4,sorted({ersatz[i] for i in f[4]})) for f in D['faelle']];G={};PK={};BB={};IN={};SCH={}
    netz=lambda i:F[N[i][1]:N[i][1]+N[i][2]]
    def g(i):
        if i not in G:G[i]=raster(netz(i),ZELLE)
        return G[i]
    def pk(i):
        if i not in PK:P=punkte(netz(i));PK[i]=(P,cKDTree(P))
        return PK[i]
    def bb(i):
        if i not in BB:T=netz(i);BB[i]=(T.min((0,1)),T.max((0,1)))
        return BB[i]
    def nah(i,j,r):A,B=bb(i),bb(j);return bool((A[0]<=B[1]+r).all() and (B[0]<=A[1]+r).all())
    def sch(i,j):
        k=(i,j)
        if k not in SCH:SCH[k]=schnitt(netz(i),netz(j),*g(j),ZELLE) if N[i][2] and N[j][2] and nah(i,j,0) else (0.,None,None,None)
        return SCH[k]
    ser=set(D['faelle'][0][4]);name=lambda i:'/'.join(x for x in N[i][0].split('/') if x[0]!='@').split('/')[-1]+('(frei)' if '@' in N[i][0].split('/')[-1] else '');sl=lambda i:name(i).split('__')[0].replace('schild','kennzeichen') if not name(i).startswith('kennzeichen') else 'kennzeichen'
    BA={}
    def basis(k):
        if k not in BA:BA[k]=sum(sch(i,j)[0] for i in ser for j in ser if i!=j and sl(i)==k[0] and sl(j)==k[1])
        return BA[k]
    ort=lambda p:'(%.2f %.2f %.2f)'%tuple(p);bild={};n=0;zahl=dict(LUFT=0,STECKT=0,LOSGELOEST=0,GLEICH=0)
    LOSE={}
    def lose(ids):
        """Netze ohne Verbindung (5 mm) zum Rahmen"""
        l=[i for i in ids if N[i][2]];fest={next(i for i in l if name(i)=='frame')};offen=set(l)-fest;rand=list(fest)
        while rand:
            i=rand.pop()
            for j in list(offen):
                if nah(i,j,.006):
                    k=(min(i,j),max(i,j))
                    if k not in LOSE:
                        A,B=pk(i),pk(j);LOSE[k]=float((A[1] if len(A[0])>len(B[0]) else B[1]).query(B[0] if len(A[0])>len(B[0]) else A[0],distance_upper_bound=.006)[0].min())
                    if LOSE[k]<.006:offen.discard(j);rand.append(j)
        return offen
    l0={name(i) for i in lose(ser)}
    if l0 and not nur:print(f'{b} SERIE LUFT: '+', '.join(sorted(l0)))
    for pid,slot,vis,wie,ids in D['faelle'][1:]:
        if nur and slot not in nur or a.get('teil') and a['teil']!=pid:continue
        ids_=set(ids);neu=[i for i in ids if i not in ser and N[i][2]];z=[];n+=1
        eig=[i for i in neu if sl(i)==slot or slot in N[i][0]] or neu
        s=tuple(sorted(name(i)+str(N[i][1]) for i in ids if sl(i)==slot))
        if not neu and not (ser-ids_):z.append(('GLEICH','sieht aus wie Serie'))
        elif (slot,s) in bild:z.append(('GLEICH','sieht aus wie '+bild[slot,s]))
        bild.setdefault((slot,s),pid)
        LO=lose(ids)
        for i in LO:
            if name(i) in l0:continue
            P=pk(i)[0];d,_=cKDTree(np.concatenate([pk(j)[0] for j in ids if j not in LO and N[j][2]])).query(P);k=int(d.argmin());z.append(('LUFT' if i in neu else 'LOSGELOEST',f'{name(i)} {d[k]*1000:.0f} mm frei bei {ort(P[k])}'))
        for i in eig:                                       # lose Stuecke innerhalb eines Teils
            if i not in IN:
                T=netz(i);m=inseln(T);aus=[];nI=m.max()+1
                if 1<nI<400:
                    Q=[punkte(T[m==k]) for k in range(nI)];gr=np.array([len(q) for q in Q]);A=np.concatenate(Q);w=np.repeat(np.arange(nI),gr);t=cKDTree(A)
                    from scipy.sparse import coo_matrix
                    from scipy.sparse.csgraph import connected_components
                    d,x=t.query(A,k=40,distance_upper_bound=.0036);ok=np.isfinite(d);p=np.repeat(w,40).reshape(-1,40)[ok];q=w[x[ok]];ro=connected_components(coo_matrix((np.ones(len(p)),(p,q)),(nI,nI)),False)[1]
                    gross=np.bincount(ro,weights=gr,minlength=nI).argmax()
                    aus=[(np.concatenate([Q[k] for k in range(nI) if ro[k]==r]),cKDTree(np.concatenate([Q[k] for k in range(nI) if ro[k]!=r]))) for r in np.unique(ro) if r!=gross]
                IN[i]=aus
            if IN[i]:
                R=cKDTree(np.concatenate([pk(j)[0] for j in ids if j!=i and N[j][2] and nah(i,j,.05)]+[np.full((1,3),99.)]))
                for q,um in IN[i]:                          # Abstand zu allem anderen: eigene Stuecke und Nachbarteile
                    d=np.minimum(R.query(q)[0],um.query(q)[0]);k=int(d.argmin())
                    if d[k]>.004:z.append(('LUFT',f'Stueck in {name(i)} ({(q.max(0)-q.min(0)).max()*1000:.0f} mm gross) {d[k]*1000:.0f} mm frei bei {ort(q[k])}'))
        st={}
        for i in eig:
            for j in ids:
                if j==i or sl(j)==sl(i) or not N[j][2] or j in eig and j<i:continue
                L,M,lo,hi=sch(i,j)
                if L>0:k=(sl(i),sl(j));e=st.setdefault(k,[0.,M,0.]);e[0]+=L;e[2]=max(e[2],float((hi-lo).max()));e[1]=M if L>=e[0]*.5 else e[1]
        for k,(L,M,w) in st.items():
            v=basis(k)*1000
            if L*1000>mm+1.6*v and w>.012:z.append(('STECKT',f'{k[0]} in {k[1]}: Schnittlinie {L*1000:.0f} mm (Serie {v:.0f}), {w*1000:.0f} mm breit bei {ort(M)}'))
        for q,t in z:
            zahl[q]+=1;print(f'{b} {pid:<18} {slot:<13} {q:<10} {t}'+(f'   [wie {wie}]' if wie and q!='GLEICH' else ''))
    print(f'{b}: {n} Teile, '+', '.join(f'{k} {v}' for k,v in zahl.items()))
main()
