"""Messen am fertigen Rocks (rocks.glb): Auto(pfad).hit(punkt,richtung) -> [(Abstand mm, Knoten:Material)]. Benutzt von auto_rocks_teile.py"""
import json,struct,numpy as np,sys
def lade(p,weg=('fern',)):
    b=open(p,'rb').read();n=struct.unpack('<I',b[12:16])[0];j=json.loads(b[20:20+n]);o=28+n;W={};V=[];N_=[];nam=[]
    acc=lambda i:(lambda a,v:np.frombuffer(b,{5126:'<f4',5125:'<u4',5121:'u1',5123:'<u2'}[a['componentType']],a['count']*{'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']],o+v['byteOffset']).reshape(a['count'],-1))(j['accessors'][i],j['bufferViews'][j['accessors'][i]['bufferView']])
    def q(r):x,y,z,w=r;return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    def geh(i,R,t):
        k=j['nodes'][i];R2=R@(q(k['rotation']) if 'rotation' in k else np.eye(3));t2=t+R@np.array(k.get('translation',[0,0,0]));W[k['name']]=(R2,t2)
        if 'mesh' in k and not any(k['name'].startswith(w) for w in weg) and not('__' in k['name'] and k['name'].split('__')[1]!='stock'):
            for p_ in j['meshes'][k['mesh']]['primitives']:
                v=acc(p_['attributes']['POSITION'])@R2.T+t2;T=acc(p_['indices']).reshape(-1,3).astype(int);v=np.stack([v[:,0],-v[:,2],v[:,1]],1)*1000;V.append(v[T]);nam.extend([k['name']+':'+j['materials'][p_['material']]['name']]*len(T))
        for c in k.get('children',[]):geh(c,R2,t2)
    for i in j['scenes'][0]['nodes']:geh(i,np.eye(3),np.zeros(3))
    return np.concatenate(V),nam,W,j
class Auto:
    def __init__(s,p,**k):
        from embreex import rtcore_scene as rs
        from embreex.mesh_construction import TriangleMesh
        s.X,s.nam,s.W,s.j=lade(p,**k);s.sc=rs.EmbreeScene();TriangleMesh(s.sc,s.X.astype(np.float32))
    def hit(s,o,d):
        o=np.atleast_2d(np.asarray(o,np.float32));d=np.asarray(d,float);d=np.broadcast_to((d/np.linalg.norm(d)).astype(np.float32),o.shape).copy();q=s.sc.run(o,d,output=1);return [(None if p<0 else (round(float(t),1),s.nam[p])) for p,t in zip(q['primID'],q['tfar'])]
