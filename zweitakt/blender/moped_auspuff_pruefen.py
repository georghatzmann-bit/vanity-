#!/usr/bin/env python3
"""Platzpruefung der Auspuffe: Abstand jeder Rohrhuelle (Abgas.form) zu allen Bauteilen des fertigen GLB, zum Boden und in Schraeglage.
  python3 blender/moped_auspuff_pruefen.py s51 [schwalbe ...] [--v=gp,dreh] [--mm=4]      zeigt je Auspuff den kleinsten Abstand in mm (negativ = durchstossen)
Gruppen: fest (Rahmen, Motor, Rasten, Hebel, Sitz, Schutzblech), stand (Staender unten und eingeklappt), kick (Kickstarter schwenkt), schwinge (Rad und Schwinge, Federweg 0 bis 140 mm)."""
import os,sys,json,struct,importlib,math
import numpy as np
from scipy.spatial import cKDTree
HIER=os.path.dirname(os.path.abspath(__file__));sys.path.insert(0,HIER)
GLB=os.environ.get('MOPED_GLB',os.path.join(os.path.dirname(HIER),'game/assets/models/mopeds'))
def lies(p):
    b=open(p,'rb').read();n=struct.unpack('<I',b[12:16])[0];j=json.loads(b[20:20+n]);bi=b[20+n+8:];N=j['nodes'];T={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4};C={5126:np.float32,5125:np.uint32,5123:np.uint16,5121:np.uint8}
    def acc(i):
        a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];k=T[a['type']];t=np.dtype(C[a['componentType']]);z=k*t.itemsize;s=v.get('byteStride',0) or z;o=v.get('byteOffset',0)+a.get('byteOffset',0);r=np.frombuffer(bi,np.uint8,(a['count']-1)*s+z,o);return np.lib.stride_tricks.as_strided(r,(a['count'],z),(s,1)).copy().view(t).reshape(-1,k)
    def lok(n):
        if 'matrix' in n:return np.array(n['matrix']).reshape(4,4).T
        M=np.eye(4);x,y,z,w=n.get('rotation',[0,0,0,1]);M[:3,:3]=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])*np.array(n.get('scale',[1,1,1]));M[:3,3]=n.get('translation',[0,0,0]);return M
    W={};E={}
    def geh(i,M,e):
        W[i]=M@lok(N[i]);E[i]=e
        for c in N[i].get('children',[]):geh(c,W[i],i)
    for r in j['scenes'][j.get('scene',0)]['nodes']:geh(r,np.eye(4),None)
    netz={};ort={};elt={};mm=lambda V:np.stack([V[...,0],-V[...,2],V[...,1]],-1)*1000
    for i,n in enumerate(N):
        ort[n['name']]=mm(W[i][:3,3]);elt[n['name']]=N[E[i]]['name'] if E[i] is not None else None
        if 'mesh' in n:
            V=[];F=[];o=0
            for pr in j['meshes'][n['mesh']]['primitives']:v=acc(pr['attributes']['POSITION']).astype(float);V.append(v);F.append(acc(pr['indices']).reshape(-1,3).astype(int)+o);o+=len(v)
            netz[n['name']]=(mm(np.concatenate(V)@W[i][:3,:3].T+W[i][:3,3]),np.concatenate(F))
    return netz,ort,elt
def punkte(V,F,d=4.):
    A=V[F];a=np.linalg.norm(np.cross(A[:,1]-A[:,0],A[:,2]-A[:,0]),axis=1)/2;k=np.repeat(np.arange(len(F)),np.minimum(np.ceil(a/(d*d)),6000).astype(int));r=np.random.default_rng(1).random((len(k),2));u=np.sqrt(r[:,:1]);v=r[:,1:];return np.concatenate([V,A[k,0]*(1-u)+A[k,1]*u*(1-v)+A[k,2]*u*v])
def dreh(P,o,w):c,s=math.cos(w),math.sin(w);q=P-o;return np.stack([q[:,0],q[:,1]*c-q[:,2]*s,q[:,1]*s+q[:,2]*c],1)+o
GRUPPE=dict(schwinge=('swingarm','wheel_r','felgen__stock__h','felgen__alu__h','reifen__gelaende__h','reifen__strasse__h','bremsen'),stand=('kickstand',),kick=('kickstarter',))
def hindernisse(m):
    netz,ort,elt=lies(f'{GLB}/{m}.glb');G=dict(fest=[],schwinge=[],stand=[],kick=[])
    def unter(n,z):
        while n:
            if n==z:return True
            n=elt.get(n)
        return False
    for k,(V,F) in netz.items():
        if k.startswith(('kruemmer','auspuff')) or unter(k,'steer') or k.endswith(('__v','__f')) or any(q in k for q in('__enduro','__kurz','sitzbank__h','sitzbank__l')):continue
        g=next((g for g,s in GRUPPE.items() if any(unter(k,q) for q in s[:2]) or k.startswith(s)),'fest')
        if k.startswith('daempfer') and k.endswith('__u'):g='schwinge'
        P=punkte(V,F);P=P[(np.abs(P[:,0])>45)&(P[:,2]<800)];G[g].append((k,P)) if len(P) else None
    return G,ort
def lagen(G,ort):
    """[(Gruppe,Text,Name,Punkte)] in allen Stellungen"""
    o=[('fest','',k,P) for k,P in G['fest']]
    for w,t in((0,'unten'),(-1.33/2,'halb'),(-1.33,'oben')):o+=[('stand',t,k,dreh(P,ort['kickstand'],w)) for k,P in G['stand']]       # wie bike_visual.gd: um X, Godot-X = Modell-X
    for w in(0,-.5,-1.05):o+=[('kick',f'{w}',k,dreh(P,ort['kickstarter'],w)) for k,P in G['kick']]
    r=ort['wheel_r']-ort['swingarm'];r0=math.hypot(r[1],r[2]);a0=math.atan2(r[2],-r[1])
    for h in(0,35,70,105,140):
        w=-(math.asin(max(-1,min(1,math.sin(a0)+h/r0)))-a0);o+=[('schwinge',f'{h} mm',k,dreh(P,ort['swingarm'],w)) for k,P in G['schwinge']]
    return o
def schraeg(b,k,flach,rt=36.,sack=0.):
    """groesster Neigungswinkel (Grad) bis das Rohr aufsetzt; rt = halbe Reifenbreite"""
    W=np.arange(20,75,.25);h=np.full(len(W),1e9)
    for x in np.linspace(0,b.l,160):
        p=b.p(x);r=np.interp(x,k[:,0],k[:,1]);r=min(r,flach[2]) if flach and flach[0]<x<flach[1] else r;c=np.cos(np.radians(W));s=np.sin(np.radians(W));h=np.minimum(h,rt+(p[2]-sack-rt)*c-abs(p[0])*s-r)
    i=np.where(h<0)[0];return W[i[0]] if len(i) else 75.
def pruefe(m,nur=None,zeigen=6.):
    A=importlib.import_module('moped_'+m).ABGAS;G,ort=hindernisse(m);L=lagen(G,ort);schlecht=[]
    for v in A.w:
        if v=='_bruecke' or nur and v not in nur:continue
        b=A.w[v];k=np.asarray(A.form(v),float);fl=getattr(A,'flach',{}).get(v);D={}
        for g,t,n,P in L:
            P=P[(P[:,0]*np.sign(b.p(b.l*.6)[0])>30)]
            if not len(P):continue
            d,i=b.b.query(P,distance_upper_bound=95.);ok=np.isfinite(d);i=np.minimum(i,len(b.L)-1);x=b.L[i];ok&=(x>32)|(d<25);e=np.where(ok,d-np.interp(x,k[:,0],k[:,1]),1e9);j=int(np.argmin(e))
            if e[j]<D.get(g,(1e9,))[0]:D[g]=(float(e[j]),n+(' '+t if t else ''),P[j].round().tolist(),int(x[j]))
        z=min(b.p(x)[2]-np.interp(x,k[:,0],k[:,1]) for x in np.linspace(0,b.l,160));ws=schraeg(b,k,fl);wt=schraeg(b,k,fl,sack=35.);f=[g for g,q in D.items() if q[0]<zeigen]
        print(f'{m:9s}{v:10s} Boden {z:4.0f} mm  Schraeglage {ws:4.1f}/{wt:4.1f} Grad  '+'  '.join(f'{g} {q[0]:.0f}' for g,q in D.items())+('' if not f else '   !! '+' | '.join(f'{D[g][0]:.0f} mm {D[g][1]} bei {D[g][2]} Weg {D[g][3]}' for g in f)));schlecht+=[(v,g) for g in f]
    return schlecht
if __name__=='__main__':
    o={x.split('=')[0]:x.split('=')[1] for x in sys.argv[1:] if '=' in x};ms=[x for x in sys.argv[1:] if '=' not in x and x[0]!='-'] or ['s51'];n=sum(len(pruefe(m,o['--v'].split(',') if '--v' in o else None,float(o.get('--mm',6)))) for m in ms);print('eng oder durchstossen:',n)
