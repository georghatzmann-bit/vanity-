#!/usr/bin/env python3
"""Gleiche Teile-Netze (S51/S50/S51E, Star/Habicht/Schwalbe ...) brauchen nur EINE Datei.
Verglichen wird so, wie bike_zubehoer.gd einbaut: jedes Stueck im Raum seines Elternknotens (die Elternknoten selbst duerfen woanders sitzen, das Stueck haengt im Spiel am Knoten des jeweiligen Mopeds).
Gleich heisst: gleiche Knoten, Eltern, Stoffe, Dreiecke; Punkte < 0,1 mm, Normalen < 3 Grad, UV < 0,002, Palettenplatz gleich, eingebackene Verschattung im Mittel < 0,06. Schraubenkoepfe duerfen anders verdreht sein.
  python3 teile_gleich.py                     zeigt, was sich zusammenlegen laesst
  python3 teile_gleich.py --zusammen          biegt data/zubehoer_modelle.json um und loescht die doppelten Dateien (unter v024.lock laufen lassen)
  python3 teile_gleich.py --import            alle .import-Dateien der Teile auf "ohne Schattennetz" stellen (macht tools/import.sh jedes Mal)
teile_zubehoer.py --schreiben ruft zusammenlegen() je Teil selbst auf."""
import os,sys,json,struct
import numpy as np
HIER=os.path.dirname(os.path.abspath(__file__));ZUB=os.path.join(HIER,'../game/assets/models/mopeds/zub/');TAFEL=os.path.join(HIER,'../game/data/zubehoer_modelle.json');IMP=os.path.join(HIER,'../game/.godot/imported/')
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32};TY=dict(SCALAR=1,VEC2=2,VEC3=3,VEC4=4,MAT4=16)
def lesen(p):
    """{Knoten: (Eltern, Ort mm, Drehung, [Flaeche])} aller Stuecke; leere Elternknoten ohne eigenen Inhalt stehen nur als Eltern drin"""
    f=open(p,'rb').read();n=struct.unpack('<I',f[12:16])[0];j=json.loads(f[20:20+n]);b=f[28+n:]
    def acc(i):
        a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c=TY[a['type']];d=CT[a['componentType']];w=np.dtype(d).itemsize*c;st=v.get('byteStride',w)
        if st==w:r=np.frombuffer(b,d,a['count']*c,o).reshape(a['count'],c)
        else:r=np.lib.stride_tricks.as_strided(np.frombuffer(b,np.uint8,offset=o),(a['count'],w),(st,1)).copy().view(d).reshape(a['count'],c)
        r=r.astype(np.float32)
        return r/{5120:127.,5121:255.,5122:32767.,5123:65535.}[a['componentType']] if a.get('normalized') else r
    aus={}
    def rec(i,par):
        q=j['nodes'][i];fl=[]
        if 'mesh' in q:
            for pr in j['meshes'][q['mesh']]['primitives']:
                at=pr['attributes'];fl.append(dict(mat=j['materials'][pr['material']]['name'] if 'material' in pr else '',T=acc(pr['indices']).astype(np.int64).ravel(),**{k:acc(v) for k,v in at.items()}))
        aus[q['name']]=(par,np.array(q.get('translation',(0,0,0)),float)*1000,np.array(q.get('rotation',(0,0,0,1)),float),fl)
        for c in q.get('children',[]):rec(c,q['name'])
    for r in j['scenes'][0]['nodes']:rec(r,None)
    return aus
def dreiecke(p):
    f=open(p,'rb').read(20);n=struct.unpack('<I',f[12:16])[0];j=json.loads(open(p,'rb').read(20+n)[20:]);return sum(j['accessors'][pr['indices']]['count']//3 for m in j.get('meshes',[]) for pr in m['primitives'])
def _ecken(x):return x['POSITION'][x['T']]*1000,x['NORMAL'][x['T']],(x['COLOR_0'][x['T']] if 'COLOR_0' in x else None),(x['TEXCOORD_0'][x['T']] if 'TEXCOORD_0' in x else None)
def inseln(P):
    """zusammenhaengende Stuecke der Dreiecke (Ecken am selben Ort gehoeren zusammen): Nummer je Dreieck"""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    u,i=np.unique(np.round(P,2),axis=0,return_inverse=True);i=i.reshape(-1,3);n=len(u)
    g=coo_matrix((np.ones(len(i)*2),(np.r_[i[:,0],i[:,1]],np.r_[i[:,1],i[:,2]])),(n,n));return connected_components(g,False)[1][i[:,0]]
def nur_gedreht(P,Q):
    """True je Ecke, die in einem kleinen Stueck liegt, das drueben nur um sich selbst gedreht ist (Schraubenkoepfe: moped_lib.bolt dreht jeden Kopf zufaellig)"""
    k=inseln(P);ab=np.zeros(k.max()+1,bool);np.logical_or.at(ab,k,(np.abs(P-Q)>.1).any(1).reshape(-1,3).any(1));aus=np.zeros(len(P),bool)
    for q in np.nonzero(ab)[0]:
        w=np.repeat(k==q,3);A,B=(np.unique(np.round(X[w],2),axis=0) for X in(P,Q))
        if len(A)!=len(B):continue
        a,b=A.mean(0),B.mean(0)
        if np.ptp(A,0).max()<45 and np.abs(a-b).max()<.12 and np.abs(np.sort(np.linalg.norm(A-a,axis=1))-np.sort(np.linalg.norm(B-b,axis=1))).max()<.12:aus|=w
    return aus
def flaeche(x,y,v):
    """vergleicht zwei Flaechen (y um v mm verschoben). (Grund oder None, Verschattungs-Unterschiede)"""
    P,N,C,U=_ecken(x);Q,M,D,W=_ecken(y);Q=Q+v;frei=np.zeros(len(P),bool);ok=len(P)==len(Q)
    if ok:
        weit=np.abs(P-Q).max(1)>.1
        if weit.mean()>.6:ok=False
        elif weit.any():frei=nur_gedreht(P,Q);ok=not(weit&~frei).any()
    if ok:idx=np.arange(len(P))                                                            # gleiche Reihenfolge: Ecke fuer Ecke
    else:                                                                                  # sonst: jede Ecke hat drueben eine Ecke am selben Ort mit gleicher Normale (Viereck anders geteilt, Nullflaechen weggelassen)
        from scipy.spatial import cKDTree
        if abs(len(P)-len(Q))>.03*max(len(P),len(Q)):return 'Dreiecke %d/%d'%(len(P)//3,len(Q)//3),None
        def nah(P,N,C,Q,M,D):
            k=min(24,len(Q));d,i=cKDTree(Q).query(P,k=k,distance_upper_bound=.1);i=i.reshape(len(P),k);d=d.reshape(len(P),k);da=np.isfinite(d);
            if not da.any(1).all():return None,float((~da.any(1)).mean())
            i=np.where(da,i,0);w=np.where(da,(M[i]*N[:,None]).sum(2),-9.)
            if C is not None and C.shape[1]>3:w=np.where(np.abs(D[i][:,:,3]-C[:,None,3])<.003,w,w-4)
            return np.take_along_axis(i,w.argmax(1)[:,None],1)[:,0],0.
        idx,f=nah(P,N,C,Q,M,D)
        if idx is None:return 'Form (%.0f %% der Punkte)'%(f*100),None
        r,f=nah(Q,M,D,P,N,C)
        if r is None:return 'Form (%.0f %% der Punkte)'%(f*100),None
    n=np.where(frei,1.,(N*M[idx]).sum(1))
    if (n<.9986).mean()>.01:return 'Normalen %.1f %%'%((n<.9986).mean()*100),None
    if U is not None and x['mat']!='teil' and (np.abs(U-W[idx]).max(1)>.002).mean()>.01:return 'UV',None
    if C is not None and C.shape[1]>3:
        if (np.abs(C[:,3]-D[idx][:,3])>.003)[~frei].mean()>.001:return 'Palette',None
        b=np.abs(C[:,2]-D[idx][:,2])>.15                                                   # Kanal B = Zustand (blank/matt): je Schraube gewuerfelt, zaehlt nur an grossen Stuecken
        if b.any():
            k=inseln(P);lo=np.full((k.max()+1,3),1e9);hi=-lo;np.minimum.at(lo,np.repeat(k,3),P);np.maximum.at(hi,np.repeat(k,3),P)
            if (b&(np.repeat((hi-lo).max(1)[k],3)>45)).mean()>.002:return 'Farbton',None
    return None,None if C is None else np.abs(C[:,0]-D[idx][:,0])
def unterschied(a,b,wert=None):
    """None = gleich, sonst ein kurzer Grund. a,b = lesen(). wert (dict) bekommt 'ao' = Unterschied der Verschattung (Mittel, 99 %)"""
    st=lambda x:{k:v for k,v in x.items() if '__' in k and not(not v[3] and any(w[0]==k for w in x.values()) and not k.split('__')[0] in x)}
    A,B=st(a),st(b);ao=[];ver={}
    if set(A)!=set(B):return 'Knoten '+','.join(sorted(set(A)^set(B))[:3])
    for k in A:
        pa,oa,ra,fa=A[k];pb,ob,rb,fb=B[k]
        if pa!=pb:return k+': Eltern %s/%s'%(pa,pb)
        if min(np.abs(ra-rb).max(),np.abs(ra+rb).max())>1e-3:return k+': Drehung'
        if sorted(x['mat'] for x in fa)!=sorted(x['mat'] for x in fb):return k+': Stoffe'
        v=ob-oa
        if len(fa):
            p,q=(np.concatenate([x['POSITION'][x['T']] for x in sorted(f,key=lambda x:x['mat'])])*1000 for f in(fa,fb))
            u=np.median(q-p,0) if len(p)==len(q) else (q.min(0)+q.max(0)-p.min(0)-p.max(0))/2
            if np.abs((q.max(0)-q.min(0))-(p.max(0)-p.min(0))).max()>4:return k+': Mass %.1f mm'%np.abs((q.max(0)-q.min(0))-(p.max(0)-p.min(0))).max()
        else:u=np.zeros(3)
        u[np.abs(u)<.1]=0
        for m in {x['mat'] for x in fa}:
            X=[x for x in fa if x['mat']==m];Y=[y for y in fb if y['mat']==m]
            for x,y in zip(X,Y):
                g,d=flaeche(x,y,-u)
                if g:return k+': '+g
                if d is not None:ao.append(d)
        w=v+u
        if np.abs(w).max()>.1:ver[k]=np.round(w,3).tolist()
    if ao:
        q=np.concatenate(ao)
        if wert is not None:wert['ao']=(float(q.mean()),float(np.percentile(q,99)))
        if q.mean()>.06:return 'Verschattung %.3f'%q.mean()
    return 'verschoben '+str(ver) if ver else None
def gruppen(t):
    """je Teil-id die verschiedenen Netze in der Reihenfolge der Mopeds"""
    for i,e in t.items():
        if isinstance(e.get('bikes'),dict):
            l=list(dict.fromkeys(e['bikes'].values()))
            if len(l)>1:yield i,l
def zusammenlegen(ids=None,wirklich=True,sagen=print):
    """biegt gleiche Netze derselben Teil-id auf eine Datei um. Gibt {alt: neu} zurueck"""
    t=json.load(open(TAFEL));um={};L={};
    def les(n):
        if n not in L:L[n]=lesen(ZUB+n+'.glb') if os.path.exists(ZUB+n+'.glb') else None
        return L[n]
    for i,l in gruppen(t):
        if ids and i not in ids:continue
        l=[um.get(n,n) for n in l];halt=[]
        for n in dict.fromkeys(l):
            if les(n) is None:continue
            for h in halt:
                g={};u=unterschied(les(h),les(n),g)
                if u is None:um[n]=h;sagen('%-28s = %-28s Verschattung %.3f/%.2f'%((n,h)+g.get('ao',(0,0))));break
            else:halt.append(n)
            if n not in um and len(halt)>1 and '-v' in sys.argv:sagen('%-28s != %s: %s'%(n,halt[0],unterschied(les(halt[0]),les(n))))
        L.clear()
    if wirklich and um:
        import fcntl;sp=open('/tmp/zub_tafel.lock','w');fcntl.flock(sp,fcntl.LOCK_EX)         # dieselbe Sperre wie tafel() in teile_zubehoer.py
        t=json.load(open(TAFEL))
        for e in t.values():
            if isinstance(e.get('bikes'),dict):e['bikes']={b:um.get(n,n) for b,n in e['bikes'].items()}
        with open(TAFEL+'.neu2','w') as f:f.write('{\n'+',\n'.join('%s: %s'%(json.dumps(k),json.dumps(t[k],ensure_ascii=False)) for k in sorted(t))+'\n}\n')
        os.replace(TAFEL+'.neu2',TAFEL)
        noch={n for e in t.values() if 'bikes' in e and 'netz' in e for n in(e['bikes'].values() if isinstance(e['bikes'],dict) else [e['netz']])}
        for n in um:
            if n not in noch:weg(n)
    return um
def weg(n):
    """Teile-Datei samt .import und importierter Fassung loeschen (Hardlinks: loeschen ist erlaubt, ueberschreiben nicht)"""
    for p in(ZUB+n+'.glb',ZUB+n+'.glb.import'):
        if os.path.exists(p):os.remove(p)
    if os.path.isdir(IMP):
        for q in os.listdir(IMP):
            if q.startswith(n+'.glb-'):os.remove(IMP+q)
def verwaist(namen):
    """loescht von diesen Dateien die, auf die kein Eintrag (mehr) zeigt"""
    t=json.load(open(TAFEL));b={n for e in t.values() if 'netz' in e for n in(e['bikes'].values() if isinstance(e['bikes'],dict) else [e['netz']])}
    for n in set(namen)-b:weg(n)
def importregel(p=None):
    """Teile werden ohne eigenes Schattennetz importiert (spart ein Drittel der Datei, sieht gleich aus): .import mit dieser Einstellung anlegen oder umstellen. Ohne p: alle. Gibt die Zahl der geaenderten zurueck"""
    import glob;n=0
    for g in [p] if p else sorted(glob.glob(ZUB+'*.glb')):
        q=g+'.import';s=open(q).read() if os.path.exists(q) else '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\nmeshes/create_shadow_meshes=false\n'
        s=s.replace('meshes/create_shadow_meshes=true','meshes/create_shadow_meshes=false')
        if os.path.exists(q) and open(q).read()==s:continue
        with open(q+'.neu','w') as f:f.write(s)
        os.replace(q+'.neu',q);n+=1
    return n
if __name__=='__main__':
    if '--import' in sys.argv:print('Importregel gesetzt:',importregel());sys.exit()
    um=zusammenlegen(None,'--zusammen' in sys.argv)
    print(len(um),'Dateien doppelt',end=' ');print('zusammengelegt' if '--zusammen' in sys.argv else '%.1f MB'%(sum(os.path.getsize(ZUB+n+'.glb') for n in um)/1e6))
