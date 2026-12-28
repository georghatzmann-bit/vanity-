#!/usr/bin/env python3
"""Peugeot Jetforce C-Tech: Sammelstelle für die Verkleidung. Hier wird nichts gebaut.
Vorn (Schild, Licht, Schnabel, Cockpit) = moped_jet_vorn, hinten (Bank, Heck, Seiten, Trittbrett) = moped_jet_hinten, Schalenwerkzeug = moped_jet_haut.
Beide liefern freiwillig RAHMEN={'block':f}, LENKER={'block':f}, knoten(B), MARKEN={name:(eltern,ort,vorn,oben)}."""
import importlib,importlib.util
import numpy as np
from moped_jet_haut import trenn,Geo
RAHMEN={};LENKER={};MARKEN={};_K=[]
for _n in('moped_jet_vorn','moped_jet_hinten'):
    if importlib.util.find_spec(_n) is None:continue
    _m=importlib.import_module(_n)
    for _z,_q in((RAHMEN,'RAHMEN'),(LENKER,'LENKER'),(MARKEN,'MARKEN')):_z.update(getattr(_m,_q,{}))
    if hasattr(_m,'knoten'):_K.append(_m.knoten)
def knoten(B):
    for f in _K:f(B)
def verdeckt(N,strahlen=72):
    """Innenhaut, aus der kein Strahl ins Freie kommt (rundum zugebaut), kann man nie sehen: weglassen"""
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    from moped_bau import stockset
    T=[(n,s) for n in stockset(N) for s in n.surf if len(s['T']) and s['mat'] not in('glas','glas2')]
    if not T:return N
    Q=np.concatenate([s['V'][s['T']]*.001 for n,s in T]);sc=rs.EmbreeScene();TriangleMesh(sc,Q.astype(np.float32));a=np.arange(strahlen)+.5;z=1-a/strahlen*.97;f=a*2.399963;h=np.stack([np.sqrt(1-z*z)*np.cos(f),np.sqrt(1-z*z)*np.sin(f),z],1);w=0
    ges=np.zeros(len(Q),bool);import math                                              # was in einem der Blicke vorkommt, bleibt immer
    k=(np.arange(700)+.5)/700*2.6-1.3;X,Y=[q.reshape(-1,1) for q in np.meshgrid(k,k)]
    for i in range(100):
        z_=1-1.8*(i+.5)/100;p=i*2.399963+2.1;b=-np.array([math.cos(p)*math.sqrt(1-z_*z_),math.sin(p)*math.sqrt(1-z_*z_),z_]);r=np.cross(b,[0,0,1.]);r/=np.linalg.norm(r);r_=sc.run((np.array([0,0,.55])-b*3+X*r+Y*np.cross(r,b)).astype(np.float32),np.repeat(b[None],len(X),0).astype(np.float32),output=1)['primID'];ges[r_[r_>=0]]=True
    o=np.cumsum([0]+[len(s['T']) for n,s in T])
    for (n,s),o_ in zip(T,o):
        if n.name not in('frame','steer') or s['mat']!='plastik':continue
        q=s['V'][s['T']]*.001;c=q.mean(1);g=np.cross(q[:,1]-q[:,0],q[:,2]-q[:,0]);l=np.linalg.norm(g,axis=1,keepdims=True);g/=l+1e-15;u=np.cross(g,np.where(np.abs(g[:,2:])<.9,[[0,0,1.]],[[1.,0,0]]));u/=np.linalg.norm(u,axis=1,keepdims=True)+1e-15;v=np.cross(g,u);frei=ges[o_:o_+len(q)].copy()
        for x,y,z_ in h:
            i=np.where(~frei)[0];d=u[i]*x+v[i]*y+g[i]*z_;frei[i]=sc.run((c[i]+g[i]*2e-4).astype(np.float32),d.astype(np.float32),output=1)['primID']<0
        w+=int((~frei).sum());T_=s['T'][frei];b=np.unique(T_);m=np.zeros(len(s['V']),int);m[b]=np.arange(len(b));k=len(s['V'])
        for k_,x in list(s.items()):
            if isinstance(x,np.ndarray) and k_!='T' and len(x)==k:s[k_]=x[b]
        s['T']=m[T_]
    print('nie sichtbar, weggelassen:',w,'Dreiecke');return N
def ruecken(N,blicke=90,pix=800,weit=1.3,d=.02,runde=0):
    """Godot zeigt nur Vorderseiten. Schaut aus vielen Richtungen auf das fertige Fahrzeug; jedes Dreieck, das man dabei von hinten sieht, bekommt eine zweite Lage mit umgekehrter Richtung"""
    import math
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    from moped_bau import stockset
    Q=[];w=[];A=[0]
    for n in stockset(N):
        for s in n.surf:
            if s['mat'] in('glas','glas2') or not len(s['T']):continue
            Q.append(s['V'][s['T']]*.001);w.append((n,s));A.append(A[-1]+len(s['T']))
    if not Q:return N
    Q=np.concatenate(Q);A=np.array(A);gn=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);l=np.linalg.norm(gn,axis=1);sc=rs.EmbreeScene();TriangleMesh(sc,Q.astype(np.float32));tr=np.zeros(len(Q),int);c=np.array([0,0,.55]);k=(np.arange(pix)+.5)/pix*2*weit-weit;X,Y=[q.reshape(-1,1) for q in np.meshgrid(k,k)]
    for i in range(blicke):
        z=1-1.75*(i+.5)/blicke;p=i*2.399963+.37+runde*1.1;b=-np.array([math.cos(p)*math.sqrt(1-z*z),math.sin(p)*math.sqrt(1-z*z),z]);r=np.cross(b,[0,0,1.]);r/=np.linalg.norm(r);u=np.cross(r,b);v=np.random.default_rng(i+99*runde).random((2,len(X),1))*2*weit/pix;O=(c-b*3+(X+v[0])*r+(Y+v[1])*u).astype(np.float32);h=sc.run(O,np.repeat(b[None],len(O),0).astype(np.float32),output=1)['primID'];h=h[h>=0];h=h[(gn[h]@b)>.05*l[h]];np.add.at(tr,h,1)
    z=0
    for (n,s),a,b in zip(w,A[:-1],A[1:]):
        ja=tr[a:b]>0
        if runde==0 and s['mat']=='plastik' and ja.any():                                   # dunkle Innenteile: Nachbarn gleich mit schließen
            e=np.unique(np.round(s['V']*20).astype(np.int64),axis=0,return_inverse=True)[1].ravel()[s['T']];m_=np.zeros(e.max()+1,bool);m_[e[ja]]=True;ja=ja|(m_[e].sum(1)>1)
        j=np.where(ja)[0]
        if not len(j):continue
        T_=s['T'][j][:,::-1];f=gn[a:b][j]/(l[a:b][j][:,None]+1e-15);ix=T_.ravel();nn=np.repeat(-f,3,0);m=len(s['V']);neu={k_:np.concatenate([v,v[ix]]) for k_,v in s.items() if isinstance(v,np.ndarray) and k_!='T' and len(v)==m};neu['V'][m:]+=nn*d;neu['N'][m:]=nn;neu['T']=np.concatenate([s['T'],m+np.arange(3*len(j)).reshape(-1,3)]);s.update(neu);z+=len(j)
    print('Rückseiten geschlossen:',z,'Dreiecke');return N if runde>2 or z<40 else ruecken(N,blicke,pix,weit,d,runde+1)
