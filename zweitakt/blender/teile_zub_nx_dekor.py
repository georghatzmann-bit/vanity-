"""Renn-Dekor der Ninja (ni_des_renn): tex/design_ninja_renn.png, R = Farbe 1, G = Farbe 2 (moped_lack.gdshader, UV2 des Lacks).
Gezeichnet wird in Fahrzeug-mm (y vorn, z oben), je Dreieck auf die UV2 uebertragen; Flanken haben je Seite eigenen Platz (Zahl von beiden Seiten lesbar), das Heck teilt sich beide Seiten (nur Streifen)."""
import json,struct,sys,os,numpy as np
from PIL import Image,ImageDraw,ImageFont
N=1024;Q=2;HIER=os.path.dirname(os.path.abspath(__file__));MO=HIER+'/../game/assets/models/mopeds/'
f=open(MO+'ninja.glb','rb').read();n=struct.unpack('<I',f[12:16])[0];j=json.loads(f[20:20+n]);b=f[28+n:]
def acc(i):
    a=j['accessors'][i];v=j['bufferViews'][a['bufferView']];o=v.get('byteOffset',0)+a.get('byteOffset',0);c={'VEC2':2,'SCALAR':1,'VEC3':3}[a['type']];d={5126:np.float32,5123:np.uint16,5125:np.uint32}[a['componentType']];return np.frombuffer(b,d,a['count']*c,o).reshape(-1,c)
S=N*Q;Y=np.full((S,S),np.nan);Z=np.full((S,S),np.nan);W=np.zeros((S,S),np.int8)                      # Lage je Bildpunkt, W = 1 Flanke rechts, 2 links, 3 Heck
eltern={}
def welt(i,o=np.zeros(3)):
    q=j['nodes'][i];o=o+np.array(q.get('translation',(0,0,0)));eltern[q['name']]=(i,o)
    for c in q.get('children',[]):welt(c,o)
for r in j['scenes'][0]['nodes']:welt(r)
for name,w in(('verkleidung__stock__r',1),('verkleidung__stock__l',2),('frame',3)):
    i,o=eltern[name]
    for p in j['meshes'][j['nodes'][i]['mesh']]['primitives']:
        if j['materials'][p['material']]['name']!='lack':continue
        U=acc(p['attributes']['TEXCOORD_1']).astype(float)*S;V=acc(p['attributes']['POSITION'])+o;T=acc(p['indices']).reshape(-1,3)
        for t in T:
            u=U[t]
            if (u>S*.985).any() and w==3 or np.ptp(u,axis=0).max()<.01:continue
            x0,y0=np.floor(u.min(0)-1.5).astype(int).clip(0);x1,y1=np.ceil(u.max(0)+1.5).astype(int).clip(max=S-1);d=np.linalg.det(np.c_[u[1]-u[0],u[2]-u[0]])
            if abs(d)<1e-6 or x1<=x0 or y1<=y0:continue
            X,E=np.meshgrid(np.arange(x0,x1)+.5,np.arange(y0,y1)+.5);q=np.stack([X-u[0,0],E-u[0,1]],-1);M=np.linalg.inv(np.c_[u[1]-u[0],u[2]-u[0]]);s=q@M.T;l=np.stack([1-s.sum(-1),s[...,0],s[...,1]],-1);k=(l>-.12).all(-1)
            v=V[t]*1000;yy,zz=l@(-v[:,2]),l@v[:,1];R=np.s_[y0:y1,x0:x1];Y[R]=np.where(k,yy,Y[R]);Z[R]=np.where(k,zz,Z[R]);W[R]=np.where(k,w,W[R])
def band(y,z,a,r,b0,b1):
    """Streifen: Abstand quer zur Richtung r (Grad) durch Punkt a, zwischen b0 und b1 mm"""
    c,s=np.cos(np.radians(r)),np.sin(np.radians(r));q=-(y-a[0])*s+(z-a[1])*c;return (q>b0)&(q<b1),(y-a[0])*c+(z-a[1])*s
A=np.zeros((S,S,3),np.uint8);fl=(W==1)|(W==2);he=W==3
with np.errstate(invalid='ignore'):
    # Flanke: breiter und schmaler Streifen vom Lampenrand schraeg nach hinten unten
    for b0,b1,k in((-34,24,0),(32,41,1),(-52,-42,1)):A[(band(Y,Z,(330,590),47,b0,b1)[0])&fl]=[(255,0,0),(0,255,0)][k]
    for b0,b1,k in((-20,16,0),(22,28,1),(-32,-26,1)):A[(band(Y,Z,(-250,772),-24,b0,b1)[0])&he]=[(255,0,0),(0,255,0)][k]
    # Startnummer: helles Feld mit dunklem Rand
    F=ImageFont.truetype(next(p for p in('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',) if os.path.exists(p)),400);bb=F.getbbox('27');im=Image.new('L',(bb[2]-bb[0]+8,bb[3]-bb[1]+8));ImageDraw.Draw(im).text((4-bb[0],4-bb[1]),'27',255,F);G=np.asarray(im)
    for w,g in((1,1),(2,-1)):
        m=W==w;c,h=(int(sys.argv[1]) if len(sys.argv)>1 else 405,int(sys.argv[2]) if len(sys.argv)>2 else 606);u,v=(Y-c)*g,Z-h;u=u-v*.22;feld=lambda r:m&(np.maximum(np.abs(u)-(62-r),0)**2+np.maximum(np.abs(v)-(44-r),0)**2<0**2+1e-9+(r)**2)
        A[feld(12)]=(0,255,0);v2=v;o=m&(np.abs(u)<58)&(np.abs(v)<40);A[o]=(255,0,0);H=60.;Bz=H*G.shape[1]/G.shape[0]
        px=((u/Bz+.5)*G.shape[1]);py=((.5-v/H)*G.shape[0]);d=m&(px>=0)&(px<G.shape[1]-1)&(py>=0)&(py<G.shape[0]-1);z=np.zeros_like(m);z[d]=G[py[d].astype(int),px[d].astype(int)]>127;A[z]=(0,255,0)
o=MO+'tex/design_ninja_renn.png';Image.fromarray(A).resize((N,N),Image.LANCZOS).save(o+'.neu','PNG');os.replace(o+'.neu',o);print(o,os.path.getsize(o),{k:(np.nanmin(Y[W==k]).round(),np.nanmax(Y[W==k]).round(),np.nanmin(Z[W==k]).round(),np.nanmax(Z[W==k]).round()) for k in(1,2,3)})
