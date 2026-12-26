#!/usr/bin/env python3
"""Loest einzelne Stuecke (zusammenhaengende Netze) aus einem Knoten von <moped>.glb und legt sie als eigenen Knoten ab, damit Zubehoer sie ersetzen kann.
  python3 teile_zub_trennen.py jet --liste=lenker__stock          Stuecke mit Lage (mm) zeigen
  python3 teile_zub_trennen.py jet                                Plan unten ausfuehren (mehrfach aufrufbar: schon vorhandene Knoten werden uebersprungen)
Geometrie bleibt Punkt fuer Punkt gleich, es wird nichts neu gerechnet."""
import sys,os,json,struct
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
import teile_zub_lib as Z
# Plan: Moped -> [(Quellknoten, neuer Knoten, Auswahl(lo,hi,mat) in mm Fahrzeugkoordinaten)]
PLAN=dict(
 jet=[('lenker__stock','armaturen__stock',lambda a,b,m:a[1]>200 and a[2]>1000 and(a[0]>160 or b[0]<-160)),
      ('frame','kennzeichen__stock',lambda a,b,m:a[0]>=-56 and b[0]<=56 and a[1]<-765 and b[1]<-695 and a[2]>=615 and b[2]<765)],
 # Beta: der Lappen unter dem Ruecklicht ist der serienmaessige Schildtraeger (wie bei der E Ride '__arm': verschwindet mit jedem anderen Halter)
 beta=[('frame','kennzeichen__stock__arm',lambda a,b,m:a[1]>=-985 and b[1]<=-840 and a[2]>=800 and b[2]<=935)],
 ninja=[('steer','armaturen__stock',lambda a,b,m:a[1]>375 and a[2]<933 and b[2]<933 and(a[0]>159 or b[0]<-159))])
def lies(p):
    f=open(p,'rb').read();n=struct.unpack('<I',f[12:16])[0];return json.loads(f[20:20+n]),bytearray(f[28+n:])
def feld(j,b,i):
    a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c=Z.TY[a['type']];d=np.dtype(Z.CT[a['componentType']]);w=d.itemsize*c;st=v.get('byteStride',w)
    return np.frombuffer(bytes(b),d,a['count']*c,o).reshape(a['count'],c).copy() if st==w else np.stack([np.frombuffer(bytes(b[o+k*st:o+k*st+w]),d) for k in range(a['count'])])
def welt(j):
    W={}
    def r(i,R,t):
        q=j['nodes'][i];Rl=Z._qm(q['rotation']) if 'rotation' in q else np.eye(3);Rw=R@Rl;tw=t+R@np.array(q.get('translation',(0,0,0)),float);W[i]=(Rw,tw)
        for c in q.get('children',[]):r(c,Rw,tw)
    for i in j['scenes'][0]['nodes']:r(i,np.eye(3),np.zeros(3))
    return W
def stuecke(P,T):
    k=np.round(P/2e-5).astype(np.int64);_,inv=np.unique(k,axis=0,return_inverse=True);inv=inv.ravel();t=inv[T];n=inv.max()+1;c=connected_components(coo_matrix((np.ones(len(t)*2),(np.r_[t[:,0],t[:,1]],np.r_[t[:,1],t[:,2]])),(n,n)),False)[1];return c[t[:,0]]
def main(bike,liste=None,trocken=False):
    p=Z.MOP+bike+'.glb';j,b=lies(p);W=welt(j);name={q['name']:i for i,q in enumerate(j['nodes'])};mat=lambda pr:j['materials'][pr['material']]['name']
    def teile(kn):
        i=name[kn];Rw,tw=W[i]
        for k,pr in enumerate(j['meshes'][j['nodes'][i]['mesh']]['primitives']):
            V=feld(j,b,pr['attributes']['POSITION']);T=feld(j,b,pr['indices']).reshape(-1,3).astype(np.int64);X=(V@Rw.T+tw)@Z.K.G2*1000;yield k,pr,V,T,X,stuecke(V,T)
    if liste:
        for k,pr,V,T,X,c in teile(liste):
            for u in np.unique(c):
                q=X[T[c==u].ravel()];g=feld(j,b,pr['attributes']['COLOR_0'])[T[c==u][0,0]] if mat(pr)=='teil' else None;print(mat(pr) if g is None else Z.K.PAL[int(g[3])],(c==u).sum(),q.min(0).round().astype(int),q.max(0).round().astype(int))
        return
    neu=[]                                                                                 # (Knotenname, Quelle, [(pr, Punktauswahl, Dreiecke)])
    rest={}
    for q,z,f in PLAN.get(bike,[]):
        if z in name:print(z,'gibt es schon');continue
        A=[]
        for k,pr,V,T,X,c in teile(q):
            m0=rest.get((q,k),np.ones(len(T),bool));w=np.zeros(len(T),bool);co=feld(j,b,pr['attributes']['COLOR_0']) if mat(pr)=='teil' else None
            for u in np.unique(c):
                s=c==u;y=X[T[s].ravel()]
                if f(y.min(0),y.max(0),mat(pr) if co is None else Z.K.PAL[int(co[T[s][0,0],3])]):w|=s
            w&=m0;rest[(q,k)]=m0&~w
            if w.any():A.append((pr,T[w]))
        print(z,'<-',q,sum(len(t) for _,t in A),'Dreiecke');
        if A:neu.append((z,q,A))
    if trocken or not neu:return
    # Datei neu packen: nur noch benutzte Punkte
    out=bytearray();BV=[];AC=[]
    def schreib(a,alt,ziel):
        while len(out)%4:out.append(0)
        o=len(out);raw=a.tobytes();out.extend(raw);BV.append(dict(buffer=0,byteOffset=o,byteLength=len(raw),target=ziel));d={k:v for k,v in alt.items() if k in('componentType','type','normalized')};d.update(bufferView=len(BV)-1,count=len(a) if ziel==34962 else a.size)
        if d['type']=='VEC3' and d['componentType']==5126:d['min']=[float(x) for x in a.min(0)];d['max']=[float(x) for x in a.max(0)]
        AC.append(d);return len(AC)-1
    def prim(pr,T):
        u,inv=np.unique(T,return_inverse=True);n=dict(material=pr['material'],attributes={},mode=pr.get('mode',4));
        for k,i in pr['attributes'].items():n['attributes'][k]=schreib(feld(j,b,i)[u],j['accessors'][i],34962)
        al=dict(j['accessors'][pr['indices']]);idx=inv.reshape(-1);al['componentType']=5123 if len(u)<65535 else 5125;n['indices']=schreib(idx.astype(np.uint16 if len(u)<65535 else np.uint32),al,34963);return n
    alt=j['meshes'];M=[]
    for mi,me in enumerate(alt):
        kn=[q['name'] for q in j['nodes'] if q.get('mesh')==mi];P=[]
        for k,pr in enumerate(me['primitives']):
            T=feld(j,b,pr['indices']).reshape(-1,3).astype(np.int64);m=next((rest[(n,k)] for n in kn if (n,k) in rest),None);T=T if m is None else T[m]
            if len(T):P.append(prim(pr,T))
        M.append({**me,'primitives':P})
    for z,q,A in neu:
        i=name[q];M.append(dict(name=z,primitives=[prim(pr,T) for pr,T in A]));e=next((n for n in j['nodes'] if i in n.get('children',[])),None);d={k:v for k,v in j['nodes'][i].items() if k in('translation','rotation')};d.update(name=z,mesh=len(M)-1);j['nodes'].append(d);k=len(j['nodes'])-1
        # traegt der Quellknoten selbst Kinder (frame, steer), haengt das Stueck daran, sonst daneben
        if '__' not in q:j['nodes'][i].setdefault('children',[]).append(k);j['nodes'][k].pop('translation',None);j['nodes'][k].pop('rotation',None)
        elif e:e['children'].append(k)
        else:j['scenes'][0]['nodes'].append(k)
    j['meshes']=M;j['accessors']=AC;j['bufferViews']=BV
    while len(out)%4:out.append(0)
    j['buffers']=[dict(byteLength=len(out))];js=json.dumps(j,separators=(',',':')).encode();js+=b' '*(-len(js)%4)
    with open(p+'.neu','wb') as f:f.write(struct.pack('<III',0x46546C67,2,28+len(js)+len(out))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(out),0x004E4942)+bytes(out))
    os.replace(p+'.neu',p);print(p,os.path.getsize(p))
if __name__=='__main__':
    a=sys.argv[1:];l=[x.split('=')[1] for x in a if x.startswith('--liste=')];main(a[0],l[0] if l else None,'--trocken' in a)
