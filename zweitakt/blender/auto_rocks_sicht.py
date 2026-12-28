"""Rocks: Dreiecke wegnehmen, die man von nirgends sieht (nicht von aussen, nicht aus der Kabine, Tueren zu oder offen).
Verdecken duerfen nur feste, undurchsichtige Teile. Tauschteile, Raeder, Lenkrad, Pedale und Fenster zaehlen nicht, sonst
gaebe es nach dem Umbau Loecher. Nach dem Backen aufrufen: weg(N)."""
import numpy as np
from moped_kit import rotm
GLAS={'glas','glas_rot','glas_dunkel','licht_vorn','licht_hinten','blinker','licht_zusatz','tacho'}
LOSE=('wheel_','feder_','steer_','fenster_','lenkrad','handbremse','pedal_','wischer')
TUER=('tuer_l','tuer_r','tuer_innen_l','tuer_innen_r')
def _kugel(n):
    i=np.arange(n)+.5;z=1-2*i/n;w=i*np.pi*(3-5**.5);r=np.sqrt(1-z*z);return np.stack([r*np.cos(w),r*np.sin(w),z],1)
def _punkte():
    """Augenpunkte: rundum fern und nah, dazu ein Raster in der Kabine"""
    a=_kugel(260)*9000+[0,0,700];b=_kugel(200)*[1500,2000,1500]+[0,0,760];c=np.stack(np.meshgrid([-430,-240,-70,70,240,430],[-880,-650,-450,-200,50,330,520],[430,650,850,1050,1230,1330],indexing='ij'),-1).reshape(-1,3);return np.concatenate([a,b,c.astype(float)])
def _welt(n,s,auf):
    V=np.asarray(s['V'],float)
    if auf and n.name in TUER:V=(V-n.o)@rotm((0,0,1),auf if n.name.endswith('r') else -auf).T+n.o
    return V
def _szene(N,auf):
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    X=[_welt(n,s,auf)[s['T']] for n in N for s in n.surf if s['mat'] not in GLAS];S=rs.EmbreeScene();TriangleMesh(S,np.concatenate(X).astype(np.float32));return S
def _sichtbar(n,szenen,P,k=30):
    """je Oberflaeche eine Maske der sichtbaren Dreiecke"""
    r=[]
    for s in n.surf:
        da=np.zeros(len(s['T']),bool);zu=s['mat'] in GLAS
        if zu:r.append(~da);continue
        for auf,sz in szenen:
            W=_welt(n,s,auf)[s['T']];g=np.cross(W[:,1]-W[:,0],W[:,2]-W[:,0]);l=np.linalg.norm(g,axis=1,keepdims=True);g=g/(l+1e-12);m=W.mean(1);Q=np.stack([m,m*.25+W[:,0]*.75,m*.25+W[:,1]*.75,m*.25+W[:,2]*.75],1)
            for j in range(0,len(P),k):
                i=np.flatnonzero(~da)
                if not len(i):break
                q=np.repeat(Q[i]+g[i,None]*.25,1,0);d=P[j:j+k][None,None]-q[:,:,None];e=np.linalg.norm(d,axis=-1);d=d/e[...,None];f=np.einsum('iabc,ic->iab',d,g[i])>-.02;a=np.argwhere(f)
                if not len(a):continue
                o=q[a[:,0],a[:,1]].astype(np.float32);v=d[a[:,0],a[:,1],a[:,2]].astype(np.float32);t=sz.run(o,v,query='DISTANCE');da[i[a[t>=e[a[:,0],a[:,1],a[:,2]]-1.,0]]]=True
        r.append(da)
    return r
def weg(N,auf=(0,38,75),melde=True):
    P=_punkte()[np.random.default_rng(3).permutation(260+200+252)];fest=[n for n in N if n.surf and '__' not in n.name and n.name!='fern' and not n.name.startswith(LOSE)];sz=[(w,_szene(fest,w)) for w in auf];vor=nach=0;L=[]
    for n in N:
        if not n.surf or n.name=='fern' or any(k in n.name for k in('wheel_','felgen','reifen','bremsen__','sattel','feder_','steer_')):continue
        m=_sichtbar(n,sz if n in fest else sz,P);a=n.tris
        # ein Ring Nachbarn bleibt stehen, damit keine Kante offen aussieht
        ecken=np.concatenate([s['V'][s['T'][k]].reshape(-1,3) for s,k in zip(n.surf,m)]) if any(k.any() for k in m) else np.zeros((0,3));E=set(map(tuple,np.round(ecken,1)))
        for s,k in zip(n.surf,m):
            V=np.round(s['V'],1);nah=np.fromiter((tuple(v) in E for v in V),bool,len(V));k=k|nah[s['T']].any(1);T=s['T'][k];u,inv=np.unique(T,return_inverse=True);z=len(s['V']);s['T']=inv.reshape(T.shape)
            for q,w in list(s.items()):
                if q not in('T','mat') and isinstance(w,np.ndarray) and w.shape[:1]==(z,):s[q]=w[u]
        n.surf=[s for s in n.surf if len(s['T'])];vor+=a;nach+=n.tris;L.append((a-n.tris,n.name,a))
    if melde:print('unsichtbar weg: %d von %d'%(vor-nach,vor),sorted(L,reverse=True)[:8])
    return N
def duenn(N,fehler=.26,lack=.10,schatten=1.2,melde=True):
    """Kanten zusammenlegen, solange Form, Glanz (Normalen) und Schatten (AO) gleich bleiben: hoechstens fehler mm Abweichung, Lack und Glas strenger, Raender fest"""
    import ctypes as c;import meshoptimizer as mo;from meshoptimizer import simplifier as sp
    sp.lib.meshopt_simplifyWithAttributes.argtypes=[c.POINTER(c.c_uint)]*2+[c.c_size_t,c.POINTER(c.c_float),c.c_size_t,c.c_size_t,c.POINTER(c.c_float),c.c_size_t,c.POINTER(c.c_float),c.c_size_t,c.POINTER(c.c_ubyte),c.c_size_t,c.c_float,c.c_uint,c.POINTER(c.c_float)];sp.lib.meshopt_simplifyWithAttributes.restype=c.c_size_t      # fehlt im Paket
    vor=nach=0;L=[]
    for n in N:
        if not n.surf or n.name=='fern':continue
        a=n.tris
        for s in n.surf:
            T=s['T'];V=np.asarray(s['V'],np.float32)
            if len(T)<60 or s['mat'] in('tacho',):continue
            glatt=s['mat'] in('lack','lack2') or s['mat'] in GLAS;Q=[s['N']]+[s[k][:,None] for k in('AO','CV') if k in s];A=np.concatenate(Q,1).astype(np.float32);w=np.array([6. if glatt else 2.]*3+[schatten]*(A.shape[1]-3),np.float32)
            # doppelte Punkte (gleicher Ort, gleiche Normale) erst verschmelzen, sonst gelten sie als Rand
            K=np.concatenate([np.round(V*50).astype(np.int64),np.round(s['N']*200).astype(np.int64)],1);_,fi,inv=np.unique(K,axis=0,return_index=True,return_inverse=True);J=fi[inv.reshape(-1)][T].astype(np.uint32).reshape(-1);aus=np.zeros_like(J);v,a_=np.ascontiguousarray(V),np.ascontiguousarray(A)
            z=mo.simplify_with_attributes(aus,J,v,a_,w,vertex_count=len(v),vertex_positions_stride=12,vertex_attributes_stride=4*a_.shape[1],attribute_count=a_.shape[1],target_index_count=0,target_error=lack if glatt else fehler,options=mo.SIMPLIFY_LOCK_BORDER|mo.SIMPLIFY_ERROR_ABSOLUTE)
            T=aus[:z].reshape(-1,3).astype(s['T'].dtype)
            if 0<len(T)<len(s['T']):
                u,inv=np.unique(T,return_inverse=True);q=len(V);s['T']=inv.reshape(T.shape)
                for k,x in list(s.items()):
                    if k not in('T','mat') and isinstance(x,np.ndarray) and x.shape[:1]==(q,):s[k]=x[u]
        vor+=a;nach+=n.tris;L.append((a-n.tris,n.name,a))
    if melde:print('zusammengelegt: %d von %d'%(vor-nach,vor),sorted(L,reverse=True)[:12])
    return N
