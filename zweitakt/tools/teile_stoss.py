#!/usr/bin/env python3
"""Durchdringungen von Anbauteilen finden (Daten von game/dev/teile_stoss.gd).
  python3 tools/teile_stoss.py ORDNER [--min=3] [--nur=tacho]
Misst je Aufbau, wie viele Kantenlaenge (mm) des Teils im Inneren fremder Netze steckt bzw. sie durchstoesst, getrennt nach Partner.
Ruhelage: Befestigungen duerfen sich beruehren. Interessant ist, was bei Lenkeinschlag/Einfederung NEU dazukommt (Spalte +)."""
import sys,json,numpy as np
from embreex import rtcore_scene as rs
from embreex.mesh_construction import TriangleMesh
opt={x.split('=')[0].lstrip('-'):x.split('=',1)[1] if '=' in x else '1' for x in sys.argv[2:]};O=sys.argv[1];J=json.load(open(O+'/aufbauten.json'));B=open(O+'/netze.bin','rb').read();MIN=float(opt.get('min',3))
AUS={'glas','plexi','netz','fell','pluesch','stoff','flamme'}
def netz(i,mat=True):
    V=[];T=[];o=0
    for f in J['netze'][i]:
        if f['stoff'] in('fell','pluesch','stoff','flamme'):continue
        v=np.frombuffer(B,np.float32,f['v'][1]*3,f['v'][0]).reshape(-1,3);t=np.frombuffer(B,np.int32,f['i'][1],f['i'][0]).reshape(-1,3);V.append(v);T.append(t+o);o+=len(v)
    return (np.concatenate(V),np.concatenate(T)) if V else (np.zeros((0,3),np.float32),np.zeros((0,3),int))
C={}
def kanten(i):
    if i not in C:
        V,T=netz(i);q=np.unique(np.round(V,5),axis=0,return_inverse=True)[1].ravel() if len(V) else np.zeros(0,int);u=np.unique(np.round(V,5),axis=0) if len(V) else V;t=q[T] if len(T) else T
        e=np.sort(np.concatenate([t[:,[0,1]],t[:,[1,2]],t[:,[2,0]]]),1) if len(t) else np.zeros((0,2),int);C[i]=(V,T,u,np.unique(e,axis=0))
    return C[i]
def x(t,V):M=np.array(t).reshape(3,4);return V@M[:,:3].T+M[:,3]
grund={}
for a in J['aufbauten']:
    if 'nur' in opt and a['slot'] not in opt['nur'].split(','):continue
    fremd=[n for n in a['netze'] if not n['eigen']];eig=[n for n in a['netze'] if n['eigen']];Q=[];K=[];namen=[]
    for n in fremd:
        V,T,_,_=kanten(n['netz'])
        if len(T):W=x(n['t'],V);Q.append(W[T]);K.append(np.full(len(T),len(namen)));namen.append(n['name'])
    Q=np.concatenate(Q).astype(np.float32);K=np.concatenate(K);sc=rs.EmbreeScene();TriangleMesh(sc,Q);r={}
    for n in eig:
        _,_,u,e=kanten(n['netz'])
        if not len(e):continue
        W=x(n['t'],u);p,q=W[e[:,0]],W[e[:,1]];d=q-p;L=np.linalg.norm(d,axis=1);ok=L>1e-5;p,q,d,L=p[ok],q[ok],d[ok],L[ok];d=d/L[:,None]
        h=sc.run(p.astype(np.float32),d.astype(np.float32),output=1);m=(h['primID']>=0)&(h['tfar']<L)
        for k,z,ort in zip(K[h['primID'][m]],L[m],(p+d*h['tfar'][:,None])[m]):s=r.setdefault((n['name'],namen[k]),[0,0.,np.zeros(3)]);s[0]+=1;s[1]+=z*1000;s[2]=s[2]+ort
    key=(a['slot'],a['teil']);z=[]
    if a['lage']=='ruhe':grund[key]=r
    for k,(c,l,o) in sorted(r.items(),key=lambda i:-i[1][0]):
        g=grund.get(key,{}).get(k,[0])[0];neu=c-g
        if (a['lage']=='ruhe' and c>=MIN) or neu>=max(MIN,g*.4):z.append(f"    {k[0]:34s} x {k[1]:28s} {c:5d} Schnitte{'' if a['lage']=='ruhe' else ' (+%d)'%neu}  bei {tuple((o/c*1000).round().astype(int).tolist())}")
    if z:print(f"{a['slot']}:{a['teil']} · {a['lage']}");print('\n'.join(z[:12]))
