#!/usr/bin/env python3
"""Macht fertige Teile-Dateien (assets/models/mopeds/zub/*.glb) leichter, ohne dass man es sieht. teile_zub_lib.schreiben() ruft leicht() nach jedem Schreiben.
  0. Stuecke, die auf links gedreht sind, werden gewendet (linksrum).
  1. Dreiecke, die von aussen nie zu sehen sind (Schraubenschaefte, Innenseiten, aufeinander liegende Flaechen), fallen weg. Geprueft je Knoten fuer sich allein: Das Teil darf einzeln in der Hand liegen, Gabel und Daempfer duerfen sich bewegen. Glas verdeckt nichts.
  2. Vorn und hinten dasselbe Netz (Reifen, Felgen, Griffe): eine Geometrie, zwei Knoten.
  3. Punkte, die nichts beitragen, fallen weg: Fehler hoechstens FEIN mm. Hat die Datei danach mehr als ZIEL Dreiecke, steigt der erlaubte Fehler in Stufen bis 0,25 mm (aus 50 cm ein halber Bildpunkt), bei Reifen bis 0,35 mm.
     Normalen, Verschattung, Palettenplatz und UV zaehlen mit (Gewicht = mm je Einheit).
  python3 teile_leicht.py [--nur=id,id] [--mess]        alle noch nicht behandelten Dateien (Merkmal asset.extras.leicht); --mess schreibt nichts
Braucht das Paket meshoptimizer (MIT, Arseny Kapoulkine): pip install meshoptimizer. Fehlt es, bleibt Schritt 3 aus."""
import os,sys,json,struct,ctypes,glob
import numpy as np
import teile_gleich as G
STAND=4;ZIEL=25000;FEIN=.04;STUFEN=(.06,.08,.1,.13,.16,.2,.25);GUMMI=(.3,.35)              # Reifen (matt, dunkel) duerfen eine Spur mehr
DICHT=('teil','carbon','lack','lack2');FLEX=23                                             # nur diese Stoffe verdecken; Palettenplatz 23 (Faltenbalg) bewegt sich beim Einfedern
def _lib():
    try:
        import meshoptimizer as m;p=glob.glob(os.path.dirname(m.__file__)+'/_meshoptimizer*')
        f=ctypes.CDLL(p[0]).meshopt_simplifyWithAttributes;f.restype=ctypes.c_size_t;return f
    except Exception as e:print('meshoptimizer fehlt, Punkte werden nicht verringert:',e);return None
_F=[0]
def einfacher(P,A,w,T,err):
    """P mm, A Merkmale, w Gewicht in mm je Einheit, err mm -> neue Dreiecke (dieselben Punkte)"""
    if _F[0]==0:_F[0]=_lib()
    if _F[0] is None or len(T)<8:return T
    P=np.ascontiguousarray(P,np.float32);A=np.ascontiguousarray(A,np.float32);I=np.ascontiguousarray(T.ravel(),np.uint32);D=np.empty_like(I);E=max(float(np.ptp(P,0).max()),1e-3);W=(np.asarray(w)/E).astype(np.float32);e=ctypes.c_float();z=lambda x:x.ctypes.data_as(ctypes.c_void_p);c=ctypes.c_size_t
    n=_F[0](z(D),z(I),c(len(I)),z(P),c(len(P)),c(12),z(A),c(A.shape[1]*4),z(W),c(A.shape[1]),None,c(0),ctypes.c_float(err),ctypes.c_uint(4),ctypes.byref(e));return D[:n].reshape(-1,3).astype(np.int64)
GEWENDET=[]
def verdeckt(F,dicht):
    """F (n,3,3) in mm; dicht = welche Dreiecke etwas verdecken. True = von aussen nie zu sehen (Raster von hoechstens 7 mm je Dreieck, erst 64, zur Bestaetigung noch 256 Richtungen)"""
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    F=F.astype(np.float32);n=np.cross(F[:,1]-F[:,0],F[:,2]-F[:,0]);l=np.linalg.norm(n,axis=1);N=n/(l[:,None]+1e-12);zu=l>1e-7
    if not dicht.any():return np.zeros(len(F),bool)
    sc=rs.EmbreeScene();TriangleMesh(sc,F[dicht])
    t=np.where(np.abs(N[:,2:3])<.9,[[0,0,1.]],[[1.,0,0]]);X=np.cross(t,N);X/=np.linalg.norm(X,axis=1,keepdims=True)+1e-9;Y=np.cross(N,X)
    k=np.clip(np.ceil(np.linalg.norm(F-np.roll(F,1,1),axis=2).max(1)/7.),2,9).astype(int)     # Teilung je Dreieck
    for rays,dreh in((64,0.),(256,1.1)):
        i=np.arange(rays)+.5;r=np.sqrt(i/rays);ph=i*2.399963+dreh;H=np.stack([r*np.cos(ph),r*np.sin(ph),np.sqrt(np.maximum(1-r*r,1e-3))],1)
        for m in range(2,10):
            B=np.array([(a,b,m-a-b) for a in range(m+1) for b in range(m+1-a)],float)/m;B=B*.94+.02
            for b in B:
                q=np.nonzero(zu&(k==m))[0]
                if not len(q):break
                O=((F[q]*b[None,:,None]).sum(1)+N[q]*.02).astype(np.float32);da=np.ones(len(q),bool)
                for h in H:
                    w=np.nonzero(da)[0]
                    if not len(w):break
                    D=(X[q[w]]*h[0]+Y[q[w]]*h[1]+N[q[w]]*h[2]).astype(np.float32);a=sc.run(O[w],D);da[w[a<0]]=False
                zu[q[~da]]=False
    return zu
def linksrum(F,dicht,K):
    """Stuecke (K = Nummer je Dreieck), die auf links gedreht sind (Matrix mit Determinante -1): allein betrachtet sieht man ihre Flaechen kaum, umgedreht fast alle. True je Dreieck. Solche Stuecke werden gewendet statt geloescht"""
    n=K.max()+1 if len(K) else 0;c=np.bincount(K,minlength=n);A=np.linalg.norm(np.cross(F[:,1]-F[:,0],F[:,2]-F[:,0]),axis=1)/2;ar=np.bincount(K,A,n)+1e-9;S=F.mean(1);m=np.stack([np.bincount(K,S[:,i]*A,n)/ar for i in range(3)],1)
    Q=F-m[K][:,None];vol=np.bincount(K,np.einsum('ij,ij->i',Q[:,0],np.cross(Q[:,1],Q[:,2]))/6,n);o=np.zeros(len(F),bool)
    for i in np.nonzero((vol<-.5)&(c>=8))[0]:
        w=np.nonzero(K==i)[0];f=F[w];d=np.ones(len(w),bool);a=A[w]/A[w].sum()
        if (verdeckt(f,d)*a).sum()>.6 and (verdeckt(f[:,::-1],d)*a).sum()<.25:o[w]=True
    return o
def roh(p):
    """GLB als JSON und Felder je Flaeche in den Rohtypen"""
    f=open(p,'rb').read();n=struct.unpack('<I',f[12:16])[0];j=json.loads(f[20:20+n]);b=f[28+n:]
    def acc(i):
        a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c=G.TY[a['type']];d=G.CT[a['componentType']]
        assert 'byteStride' not in v or v['byteStride']==np.dtype(d).itemsize*c
        return np.frombuffer(b,d,a['count']*c,o).reshape(a['count'],c)
    M=[[dict(mat=pr.get('material'),T=acc(pr['indices']).astype(np.int64).reshape(-1,3),at={k:(acc(v),j['accessors'][v]) for k,v in pr['attributes'].items()}) for pr in m['primitives']] for m in j.get('meshes',[])]
    return j,M
def ablegen(p,j,M):
    B=bytearray();A=[];V=[];namen=[m['name'] for m in j['meshes']]
    def push(a,ziel,ct,typ,norm=False,mm=False):
        while len(B)%4:B.append(0)
        V.append(dict(buffer=0,byteOffset=len(B),byteLength=a.nbytes,target=ziel));B.extend(a.tobytes());d=dict(bufferView=len(V)-1,componentType=ct,count=len(a) if typ!='SCALAR' else a.size,type=typ)
        if norm:d['normalized']=True
        if mm:d['min']=[float(x) for x in a.min(0)];d['max']=[float(x) for x in a.max(0)]
        A.append(d);return len(A)-1
    J=[]
    for na,m in zip(namen,M):
        pr=[]
        for x in m:
            if not len(x['T']):continue
            I=x['T'].ravel();u,erst=np.unique(I,return_index=True);u=u[np.argsort(erst)];neu=np.full(len(x['at']['POSITION'][0]),-1,np.int64);neu[u]=np.arange(len(u))
            at={k:push(np.ascontiguousarray(a[u]),34962,q['componentType'],q['type'],q.get('normalized',False),k=='POSITION') for k,(a,q) in x['at'].items()}
            pr.append(dict(attributes=at,indices=push(neu[I].astype(np.uint32),34963,5125,'SCALAR'),**({'material':x['mat']} if x['mat'] is not None else {})))
        J.append(dict(name=na,primitives=pr))
    j=dict(j,meshes=J,accessors=A,bufferViews=V,buffers=[dict(byteLength=len(B))]);j['asset']=dict(j['asset'],extras=dict(j['asset'].get('extras') or {},leicht=STAND))
    s=json.dumps(j,separators=(',',':')).encode();s+=b' '*(-len(s)%4);B.extend(b'\0'*(-len(B)%4))
    with open(p+'.neu','wb') as f:f.write(struct.pack('<4sII',b'glTF',2,28+len(s)+len(B))+struct.pack('<I4s',len(s),b'JSON')+s+struct.pack('<I4s',len(B),b'BIN\0')+B)
    os.replace(p+'.neu',p)
def leicht(p,schreiben=True,ziel=ZIEL,sagen=None):
    """Datei p leichter machen. Rueckgabe (Dreiecke vorher, nachher, Fehler in mm der groessten Zusammenstellung)"""
    zeit=os.stat(p).st_mtime_ns;j,M=roh(p);stoff=lambda i:j['materials'][i]['name'] if i is not None else '';vor=sum(len(x['T']) for q in j['nodes'] if 'mesh' in q for x in M[q['mesh']])
    if (j['asset'].get('extras') or {}).get('leicht',0)>=3:return vor,vor,0.
    # gleiche Netze innerhalb der Datei: ein Netz, zwei Knoten
    kl=[[dict(mat=stoff(x['mat']),T=x['T'].ravel(),POSITION=x['at']['POSITION'][0],NORMAL=x['at']['NORMAL'][0],COLOR_0=x['at']['COLOR_0'][0]/255.,**{k:x['at'][k][0] for k in x['at'] if k.startswith('TEXCOORD')}) for x in m] for m in M];um=list(range(len(M)))
    for a in range(len(M)):
        for b in range(a):
            if um[b]!=b or [(x['mat'],len(x['T'])) for x in kl[a]]!=[(x['mat'],len(x['T'])) for x in kl[b]]:continue
            r=[G.flaeche(x,y,np.zeros(3)) for x,y in zip(kl[a],kl[b])]
            if all(g is None for g,_ in r) and np.concatenate([d for _,d in r]).mean()<.06 and all(np.abs(x['POSITION'][x['T']]-y['POSITION'][y['T']]).max()<1e-4 for x,y in zip(kl[a],kl[b])):um[a]=b;break
    for q in j['nodes']:
        if 'mesh' in q:q['mesh']=um[q['mesh']]
    # nie zu sehende Dreiecke
    for i,m in enumerate(M):
        if um[i]!=i or not m:continue
        F=np.concatenate([x['at']['POSITION'][0][x['T']]*1000. for x in m]);idd=np.concatenate([(x['at']['COLOR_0'][0][x['T'][:,0],3] if stoff(x['mat'])=='teil' else np.full(len(x['T']),255)) for x in m]);d=np.concatenate([np.full(len(x['T']),stoff(x['mat']) in DICHT) for x in m])&(idd!=FLEX)
        K=G.inseln(F.reshape(-1,3));li=linksrum(F,d,K);o=0
        if li.any():
            for x in m:                                                                    # wenden: eigene Punkte fuer das Stueck, Normale umgekehrt
                n=len(x['T']);w=li[o:o+n];o+=n
                if not w.any():continue
                e=np.unique(x['T'][w]);frei=~np.isin(e,x['T'][~w]);assert frei.all();x['T'][w]=x['T'][w][:,::-1];N,q=x['at']['NORMAL'];N=N.copy();N[e]=-N[e];x['at']['NORMAL']=(N,q)
            F[li]=F[li][:,::-1];GEWENDET.append((os.path.basename(p)[:-4],j['nodes'][[q.get('mesh') for q in j['nodes']].index(i)]['name'],int(li.sum())))
        z=verdeckt(F,d)&(idd!=FLEX);o=0
        for x in m:n=len(x['T']);x['T']=x['T'][~z[o:o+n]];o+=n
    # Punkte verringern
    def lauf(err):
        r={}
        for i,m in enumerate(M):
            if um[i]!=i:continue
            r[i]=[]
            for x in m:
                at=x['at'];s=stoff(x['mat']);A=[at['NORMAL'][0],at['COLOR_0'][0][:,:3]/255.];w=[1.4]*3+[.8,.8,.6]
                for k in sorted(at):
                    if k.startswith('TEXCOORD'):A.append(at[k][0]);w+=[1. if s=='teil' else 8.]*at[k][0].shape[1]
                r[i].append(einfacher(at['POSITION'][0]*1000.,np.concatenate(A,1),w,x['T'],err))
        return r
    beste=lauf(FEIN);zahl=lambda i:sum(len(t) for t in beste[i])
    sicht=lambda:sum(zahl(q['mesh']) for q in j['nodes'] if 'mesh' in q);err=FEIN;na=[q['name'] for q in j['nodes'] if 'mesh' in q]
    for e in STUFEN+(GUMMI if all(n.startswith(('reifen__','felgen__er_rad')) for n in na) else ()):
        if sicht()<=ziel:break
        beste=lauf(e);err=e
    for i,t in beste.items():
        for x,y in zip(M[i],t):x['T']=y
    # nicht mehr gebrauchte Netze weglassen
    halt=[i for i in range(len(M)) if um[i]==i and any(q.get('mesh')==i for q in j['nodes'])];neu={i:n for n,i in enumerate(halt)}
    for q in j['nodes']:
        if 'mesh' in q:q['mesh']=neu[q['mesh']]
    nach=sum(sum(len(x['T']) for x in M[halt[q['mesh']]]) for q in j['nodes'] if 'mesh' in q)
    if schreiben and os.stat(p).st_mtime_ns!=zeit:return vor,vor,0.                          # inzwischen neu gebaut (anderer Lauf): dessen Datei gilt
    if schreiben:j['meshes']=[j['meshes'][i] for i in halt];ablegen(p,j,[M[i] for i in halt])
    if GEWENDET and GEWENDET[-1][0]==os.path.basename(p)[:-4]:print('   gewendet (war auf links gedreht, bitte in der Quelle richten):',[x[1:] for x in GEWENDET if x[0]==GEWENDET[-1][0]])
    if sagen:sagen('%-30s %6d -> %6d  Fehler %.2f mm%s'%(os.path.basename(p)[:-4],vor,nach,err,'  UEBER ZIEL' if nach>ziel else ''))
    return vor,nach,err
if __name__=='__main__':
    A=dict(a[2:].split('=',1) if '=' in a else (a[2:],'1') for a in sys.argv[1:]);z=[0,0]
    for p in [G.ZUB+n+'.glb' for n in A['nur'].split(',')] if 'nur' in A else sorted(glob.glob(G.ZUB+'*.glb')):
        g=os.path.getsize(p);v,n,e=leicht(p,'mess' not in A,sagen=lambda s:print(s,flush=True));z[0]+=v;z[1]+=n
    print('zusammen %d -> %d Dreiecke'%tuple(z))
