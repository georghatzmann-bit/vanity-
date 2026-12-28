"""Dekore der Yamaha R125: tex/design_r125_<grau|rot|blau>.png, R = Farbe 1, G = Farbe 2 (moped_lack.gdshader, UV2 des Lacks, Felder: moped_r125_uv.py).
Gezeichnet wird in Fahrzeug-mm (y vorn, z oben), je Dreieck auf die UV2 uebertragen. Farben stehen in bike_visual.gd DESIGN_AB_WERK."""
import json,struct,sys,os,numpy as np
from PIL import Image
N=1024;Q=2;S=N*Q;HIER=os.path.dirname(os.path.abspath(__file__));MO=HIER+'/../game/assets/models/mopeds/'
f=open(MO+'r125.glb','rb').read();n=struct.unpack('<I',f[12:16])[0];j=json.loads(f[20:20+n]);b=f[28+n:]
def acc(i):
    a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c={'VEC2':2,'SCALAR':1,'VEC3':3}[a['type']];d={5126:np.float32,5123:np.uint16,5125:np.uint32}[a['componentType']];return np.frombuffer(b,d,a['count']*c,o).reshape(-1,c)
X,Y,Z=[np.full((S,S),np.nan) for _ in range(3)];W=np.zeros((S,S),np.int8);ort={}
def welt(i,o=np.zeros(3)):
    q=j['nodes'][i];o=o+np.array(q.get('translation',(0,0,0)));ort[q['name']]=(i,o)
    for c in q.get('children',[]):welt(c,o)
for r in j['scenes'][0]['nodes']:welt(r)
for name,w in(('nase_serie',1),('seiten_serie',2),('heck_serie',3),('frame',4)):
    i,o=ort[name]
    for p in j['meshes'][j['nodes'][i]['mesh']]['primitives']:
        if j['materials'][p['material']]['name']!='lack':continue
        U=acc(p['attributes']['TEXCOORD_1']).astype(float)*S;V=(acc(p['attributes']['POSITION'])+o)*1000;T=acc(p['indices']).reshape(-1,3)
        if '--mass' in sys.argv:print(name,U.min(0)/S,U.max(0)/S,V.min(0).round(),V.max(0).round(),'rechts',(U[V[:,0]>30].min(0)/S).round(3),(U[V[:,0]>30].max(0)/S).round(3),'links',(U[V[:,0]<-30].min(0)/S).round(3),(U[V[:,0]<-30].max(0)/S).round(3))
        for t in T:
            u=U[t]
            if np.ptp(u,axis=0).max()<.01:continue
            x0,y0=np.floor(u.min(0)-1.5).astype(int).clip(0);x1,y1=np.ceil(u.max(0)+1.5).astype(int).clip(max=S-1);D=np.c_[u[1]-u[0],u[2]-u[0]]
            if abs(np.linalg.det(D))<1e-6 or x1<=x0 or y1<=y0:continue
            A,E=np.meshgrid(np.arange(x0,x1)+.5,np.arange(y0,y1)+.5);s=np.stack([A-u[0,0],E-u[0,1]],-1)@np.linalg.inv(D).T;l=np.stack([1-s.sum(-1),s[...,0],s[...,1]],-1);k=(l>-.12).all(-1);v=V[t];R=np.s_[y0:y1,x0:x1]
            for K,c in((X,v[:,0]),(Y,-v[:,2]),(Z,v[:,1])):K[R]=np.where(k,l@c,K[R])
            W[R]=np.where(k,w,W[R])
def streifen(a,r,b0,b1,y0=-2000,y1=2000):
    """Streifen quer zur Richtung r (Grad) durch den Punkt a, zwischen b0 und b1 mm (Zahl oder Funktion von y), nur zwischen y0 und y1"""
    c,s=np.cos(np.radians(r)),np.sin(np.radians(r));q=-(Y-a[0])*s+(Z-a[1])*c;g=lambda v:v(Y) if callable(v) else v;return (q>g(b0))&(q<g(b1))&(Y>y0)&(Y<y1)
lin=lambda y0,v0,y1,v1:lambda y:np.interp(y,[y0,y1],[v0,v1])
def grau(m):
    s,h,t=W==2,W==3,W==4;n=W==1
    m[...,0]|=s&streifen((250,600),24,-400,-6);m[...,1]|=s&(streifen((250,600),24,6,11)|streifen((250,600),24,20,23))
    m[...,0]|=h&streifen((-600,850),-14,-300,-4);m[...,1]|=h&streifen((-600,850),-14,6,11);m[...,0]|=n&streifen((560,880),40,-400,-8);m[...,1]|=n&streifen((560,880),40,2,7)
    m[...,0]|=t&streifen((0,830),18,-300,0);m[...,1]|=t&streifen((0,830),18,9,14)
def rot(m):
    s,h,t=W==2,W==3,W==4;n=W==1                                                             # Keile werden nach hinten spitz
    m[...,0]|=s&streifen((560,690),26,lin(-140,-4,560,-92),lin(-140,4,560,14));m[...,1]|=s&streifen((560,690),26,lin(-140,9,560,24),lin(-140,12,560,32))
    m[...,0]|=s&streifen((300,330),12,lin(-140,-60,400,-20),lin(-140,-10,400,16));m[...,0]|=n&streifen((560,900),38,lin(400,-10,760,-70),lin(400,6,760,30));m[...,1]|=n&streifen((560,900),38,lin(400,12,760,40),lin(400,16,760,50))
    m[...,0]|=t&streifen((40,850),16,lin(-200,-2,300,-46),lin(-200,2,300,20));m[...,1]|=t&streifen((40,850),16,lin(-200,7,300,28),lin(-200,10,300,35))
    m[...,0]|=h&streifen((-620,868),-16,lin(-840,-4,-400,-46),lin(-840,4,-400,22));m[...,1]|=h&streifen((-620,868),-16,lin(-840,9,-400,30),lin(-840,12,-400,37))
def blau(m):
    for w,a,r in((2,(240,560),52),(1,(560,880),52),(3,(-560,850),40),(4,(60,850),52)):
        k=W==w
        for b0,b1,c in((-46,0,0),(10,26,0),(34,40,1),(-62,-55,1)):m[...,c]|=k&streifen(a,r,b0,b1)
for name,g in(('grau',grau),('rot',rot),('blau',blau)):
    m=np.zeros((S,S,3),bool)
    with np.errstate(invalid='ignore'):g(m)
    m[...,0]&=~m[...,1];o=MO+'tex/design_r125_%s.png'%name;Image.fromarray(m.astype(np.uint8)*255).resize((N,N),Image.LANCZOS).save(o+'.neu','PNG',optimize=True);os.replace(o+'.neu',o);print(o,os.path.getsize(o))
