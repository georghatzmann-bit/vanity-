#!/usr/bin/env python3
"""ZWEITAKT Kleinkram: alle Kleinmodelle (Laternen, Schilder, Zaeune, Tonnen, Moebel ...) mit 3 LOD-Stufen.
Aufruf: python3 blender/kleinkram.py [name ...]  -> game/assets/models/kleinkram/{kleinkram.glb,kleinkram.json}
Achsen: +Y = vorne (zur Strasse), Z = hoch -> Godot -Z vorne. UV in Metern (1 Kachel = 1 m, je Lage skaliert).
Vertexdaten: COLOR.rgb = Farbe (linear), COLOR.a = Umgebungsschatten, UV2.x = Material-Lage, UV2.y = Kennzahl
  0..1 Anteil Instanz-Farbton, 2 = Leuchte, 3 = Rueckstrahler, 4/5/6 = Ampel rot/gelb/gruen."""
import bpy,bmesh,math,struct,json,sys,os,random
import numpy as np
from mathutils import Vector as V,Matrix
from mathutils.bvhtree import BVHTree
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=R+'/game/assets/models/kleinkram/'
LAY={n:i for i,n in enumerate(['galv','lack','plastik','bretter','holz','rinde','stirn','beton','naturstein','putz','stroh','gummi','alu','guss','stein','solar'])}
UVS=dict(galv=1.4,lack=1.,plastik=1.2,bretter=.9,holz=1.1,rinde=1.2,stirn=1.,beton=.5,naturstein=.5,putz=.5,stroh=1.,gummi=2.,alu=1.5,guss=2.2,stein=.7,solar=1.)
ATL=json.load(open(OUT+'schilder.json'))['zeichen'];PI=math.pi
def lin(h):
    c=[int(h[i:i+2],16)/255 for i in(1,3,5)];return tuple(x/12.92 if x<=.04045 else((x+.055)/1.055)**2.4 for x in c)
class Mo:
    def __init__(s,l):s.l=l;s.F=[];s.T=Matrix();s.rng=random.Random(5)
    def seg(s,n,mi=4):return max(mi,[n,round(n*.5),round(n*.3)][s.l])
    # Grundbaustein: Flaeche = Eckenliste, uv in Metern
    def face(s,P,uv,lay,col,code=0.,mat='main',sm=0):s.F.append(([s.T@V(p) for p in P],uv,LAY.get(lay,lay) if isinstance(lay,str) else lay,lin(col) if isinstance(col,str) else col,code,mat,sm))
    def grid(s,Pr,lay,col,code=0.,mat='main',closed=True,us=None,vs=None,caps=(1,1),uvs=None):
        """Pr = Liste von Ringen (gleiche Punktzahl); Flaechen dazwischen; uv: Umfang / Laenge"""
        k=UVS.get(lay,1.) if uvs is None else uvs;ou,ov=s.rng.random(),s.rng.random();n=len(Pr[0]);A=[V(p) for p in Pr[0]];B=Pr
        big=max(Pr,key=lambda r:sum((V(r[i])-V(r[(i+1)%n])).length for i in range(n)));u=[0]
        for i in range(n):u.append(u[-1]+(V(big[i])-V(big[(i+1)%n])).length)
        v=[0]
        for a,b in zip(Pr,Pr[1:]):v.append(v[-1]+max(1e-4,sum((V(a[i])-V(b[i])).length for i in range(n))/n))
        for j in range(len(Pr)-1):
            for i in range(n if closed else n-1):
                q=(i+1)%n;P=[Pr[j][i],Pr[j][q],Pr[j+1][q],Pr[j+1][i]];s.face(P,[(ou+u[a]*k,ov+v[b]*k) for a,b in((i,j),(i+1,j),(i+1,j+1),(i,j+1))],lay,col,code,mat)
        for e,c in((0,caps[0]),(-1,caps[1])):
            if c and closed:
                r=[V(p) for p in Pr[e]];s.poly(r[::-1] if e==0 else r,lay,col,code,mat,k)
    def poly(s,P,lay,col,code=0.,mat='main',k=None,uv=None):
        P=[V(p) for p in P];k=UVS.get(lay,1.) if k is None else k
        if uv is None:
            n=V((0,0,0))
            for i in range(len(P)):n+=P[i].cross(P[(i+1)%len(P)])
            a=max(range(3),key=lambda i:abs(n[i]));p,q=[(1,2),(0,2),(0,1)][a];uv=[(p_[p]*k,p_[q]*k) for p_ in P]
        s.face(P,uv,lay,col,code,mat)
    def box(s,c,d,lay,col,code=0.,bev=0.,rot=None,grain=False,mat='main',skip='',k=None):
        """c Mitte, d Kantenlaengen; bev Fase; skip z.B. 'b' = Boden weglassen"""
        k=UVS.get(lay,1.) if k is None else k;h=V(d)/2;M=Matrix.Translation(V(c))@(rot if rot is not None else Matrix());bm=bmesh.new();bmesh.ops.create_cube(bm,size=1.)
        for v in bm.verts:v.co=V((v.co.x*d[0],v.co.y*d[1],v.co.z*d[2]))
        if bev and s.l<2 and (s.l==0 or bev>=.03):bmesh.ops.bevel(bm,geom=bm.edges[:],offset=min(bev,min(d)*.45),segments=2 if s.l==0 and bev>=.012 else 1,profile=.6,affect='EDGES')
        o=(s.rng.random(),s.rng.random());la=max(range(3),key=lambda i:d[i]);bm.normal_update()
        for f in bm.faces:
            n=f.normal
            if 'b' in skip and n.z<-.9 or 't' in skip and n.z>.9 or 'h' in skip and n.y<-.9:continue
            a=max(range(3),key=lambda i:abs(n[i]));p,q=[(1,2),(0,2),(0,1)][a]
            if grain and p==la:p,q=q,p
            s.face([M@v.co for v in f.verts],[(o[0]+v.co[p]*k,o[1]+v.co[q]*k) for v in f.verts],lay,col,code,mat)
        bm.free()
    def ring(s,c,ax,r,n,ref=None):
        ax=V(ax).normalized();u=(V(ref) if ref else (V((1,0,0)) if abs(ax.x)<.9 else V((0,1,0))));u=(u-ax*u.dot(ax)).normalized();w=ax.cross(u);return [V(c)+u*math.cos(2*PI*i/n)*r+w*math.sin(2*PI*i/n)*r for i in range(n)]
    def cyl(s,a,b,r,lay,col,r2=None,n=12,caps=(1,1),code=0.,mat='main',mi=4):
        a,b=V(a),V(b);n=s.seg(n,mi);s.grid([s.ring(a,b-a,r,n),s.ring(b,b-a,r if r2 is None else r2,n)],lay,col,code,mat,caps=caps)
    def tube(s,P,r,lay,col,n=10,caps=(1,1),code=0.,mi=4):
        P=[V(p) for p in P];n=s.seg(n,mi);R_=r if isinstance(r,(list,tuple)) else [r]*len(P);G=[];ref=None
        for i,p in enumerate(P):
            d=(P[min(i+1,len(P)-1)]-P[max(i-1,0)]).normalized()
            if ref is None:ref=V((1,0,0)) if abs(d.x)<.9 else V((0,1,0))
            ref=(ref-d*ref.dot(d)).normalized();G.append(s.ring(p,d,R_[i],n,ref))
        s.grid(G,lay,col,code,caps=caps)
    def lathe(s,prof,lay,col,n=16,c=(0,0,0),code=0.,caps=(0,0),mat='main',mi=5):
        n=s.seg(n,mi);c=V(c);s.grid([[c+V((math.cos(2*PI*i/n)*r,math.sin(2*PI*i/n)*r,z)) for i in range(n)] for r,z in prof],lay,col,code,mat,caps=caps)
    def rr(s,w,d,r,z,cx=0.,cy=0.,n=None):
        n=[3,1,0][s.l] if n is None else n;o=[]
        for q,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
            if n==0:o.append((cx+sx*w/2,cy+sy*d/2,z));continue
            for i in range(n+1):a=q*PI/2+i/n*PI/2;o.append((cx+sx*(w/2-r)+math.cos(a)*r,cy+sy*(d/2-r)+math.sin(a)*r,z))
        return o
    def prism(s,P2,y0,y1,lay,col,code=0.,ax='y',grain=False,k=None,mat='main'):
        """2D-Umriss (x,z) entlang y extrudiert (ax='x': (y,z) entlang x)"""
        f=(lambda a,b,t:(a,t,b)) if ax=='y' else (lambda a,b,t:(t,a,b));A=[f(a,b,y0) for a,b in P2];B=[f(a,b,y1) for a,b in P2];ar=sum(P2[i][0]*P2[(i+1)%len(P2)][1]-P2[(i+1)%len(P2)][0]*P2[i][1] for i in range(len(P2)))
        if (ar<0)!=(ax=='x'):A,B=A[::-1],B[::-1]
        s.grid([B,A],lay,col,code,mat,uvs=k)
    def tafel(s,n,c,b,h,rot=None):
        u=ATL[n];M=Matrix.Translation(V(c))@(rot if rot is not None else Matrix());P=[M@V(p) for p in((b/2,0,-h/2),(-b/2,0,-h/2),(-b/2,0,h/2),(b/2,0,h/2))]
        s.face(P,[(u[0],u[1]+u[3]),(u[0]+u[2],u[1]+u[3]),(u[0]+u[2],u[1]),(u[0],u[1])],2,(1,1,1),0,'schild')
    # --- Abschluss -----------------------------------------------------------------
    def arrays(s,ao=True):
        """-> {mat: (pos,nor,uv,uv2,col,idx)}"""
        tri=[]
        for P,uv,lay,col,code,mat,sm in s.F:
            n=len(P)
            if n<=4:T=[(0,i,i+1) for i in range(1,n-1)]
            else:
                nn=V((0,0,0))
                for i in range(n):nn+=P[i].cross(P[(i+1)%n])
                a=max(range(3),key=lambda i:abs(nn[i]));p,q=[(1,2),(0,2),(0,1)][a];import mapbox_earcut as me
                t=me.triangulate_float64(np.array([[w[p],w[q]] for w in P]),np.array([n],np.uint32)).reshape(-1,3);T=[]
                for x in t:
                    x=[int(k) for k in x]
                    if (P[x[1]]-P[x[0]]).cross(P[x[2]]-P[x[0]]).dot(nn)<0:x=x[::-1]
                    T.append(tuple(x))
            for x in T:
                q=(P[x[1]]-P[x[0]]).cross(P[x[2]]-P[x[0]])
                if q.length>1e-10:tri.append(([P[i] for i in x],[uv[i] for i in x],lay,col,code,mat,q.length*.5,q.normalized()))
        key=lambda p:(round(p.x,4),round(p.y,4),round(p.z,4));adj={}
        for i,t in enumerate(tri):
            for p in t[0]:adj.setdefault(key(p),[]).append(i)
        bvh=None
        if ao:
            vs=[];fs=[]
            for t in tri:
                if t[5]=='main':fs.append([len(vs),len(vs)+1,len(vs)+2]);vs+=t[0]
            bvh=BVHTree.FromPolygons(vs,fs) if fs else None
        D=[]
        for i in range(28):z=1-(i+.5)/28;r=math.sqrt(1-z*z);a=i*2.39996;D.append(V((r*math.cos(a),r*math.sin(a),z)))
        out={};cache={}
        for i,t in enumerate(tri):
            o=out.setdefault(t[5],({},[],[]))
            for p,uv in zip(t[0],t[1]):
                k=key(p);n=V((0,0,0))
                for j in adj[k]:
                    g=tri[j]
                    if g[5]==t[5] and g[7].dot(t[7])>.72:n+=g[7]*g[6]
                n=n.normalized();a=1.
                if bvh is not None and t[5]=='main':
                    kk=(k,round(n.x,1),round(n.y,1),round(n.z,1))
                    if kk not in cache:
                        q=n.to_track_quat('Z','Y');h=0;w=0;o_=p+n*.004
                        for d in D:
                            r=bvh.ray_cast(o_,q@d,.45);w+=d.z
                            if r[0] is not None:h+=d.z*(1-r[3]/.45)
                        cache[kk]=1-.85*h/w
                    a=cache[kk]
                vt=(round(p.x,5),round(p.z,5),round(-p.y,5),round(n.x,3),round(n.z,3),round(-n.y,3),round(uv[0],5),round(uv[1] if t[5] in('schild','namen') else 1-uv[1],5),t[2],t[4],round(t[3][0],4),round(t[3][1],4),round(t[3][2],4),round(a,3))
                if vt not in o[0]:o[0][vt]=len(o[1]);o[1].append(vt)
                o[2].append(o[0][vt])
        return {m:(np.array(o[1],np.float32),np.array(o[2],np.uint32)) for m,o in out.items()},len(tri)
def glb(meshes,path):
    J=dict(asset=dict(version='2.0',generator='zweitakt kleinkram'),scene=0,scenes=[dict(nodes=[])],nodes=[],meshes=[],materials=[],accessors=[],bufferViews=[],buffers=[{}]);B=bytearray();mats={}
    def acc(a,ty,ct,tgt,mm=False):
        while len(B)%4:B.append(0)
        J['bufferViews'].append(dict(buffer=0,byteOffset=len(B),byteLength=a.nbytes,target=tgt));B.extend(a.tobytes());d=dict(bufferView=len(J['bufferViews'])-1,componentType=ct,count=len(a),type=ty)
        if mm:d['min']=[float(x) for x in a.min(0)];d['max']=[float(x) for x in a.max(0)]
        J['accessors'].append(d);return len(J['accessors'])-1
    for n,ar in meshes:
        pr=[]
        for m,(v,i) in sorted(ar.items()):
            if m not in mats:mats[m]=len(mats);J['materials'].append(dict(name=m,doubleSided=m in('netz','glas')))
            at=dict(POSITION=acc(v[:,0:3].copy(),'VEC3',5126,34962,True),NORMAL=acc(v[:,3:6].copy(),'VEC3',5126,34962),TEXCOORD_0=acc(v[:,6:8].copy(),'VEC2',5126,34962),TEXCOORD_1=acc(v[:,8:10].copy(),'VEC2',5126,34962),COLOR_0=acc(v[:,10:14].copy(),'VEC4',5126,34962));pr.append(dict(attributes=at,indices=acc(i,'SCALAR',5125,34963),material=mats[m]))
        J['meshes'].append(dict(name=n,primitives=pr));J['nodes'].append(dict(name=n,mesh=len(J['meshes'])-1));J['scenes'][0]['nodes'].append(len(J['nodes'])-1)
    while len(B)%4:B.append(0)
    J['buffers'][0]['byteLength']=len(B);j=json.dumps(J,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
    with open(path,'wb') as f:f.write(struct.pack('<4sII',b'glTF',2,28+len(j)+len(B)));f.write(struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(B),b'BIN\0')+bytes(B))
rx=lambda a:Matrix.Rotation(math.radians(a),4,'X');ry=lambda a:Matrix.Rotation(math.radians(a),4,'Y');rz=lambda a:Matrix.Rotation(math.radians(a),4,'Z')
MODELS={}  # name -> (funktion, meta)
def model(name,lod=(20,60,200),col=(),art='fest',masse=0.,brech=0.,ao=True,**kw):
    """art: fest | lose | knick (bricht/kippt ab Tempo brech m/s) | deko (ohne Kollision)
    col: ('b',x,y,z,bx,by,bz) Kasten Mitte+Groesse | ('c',x,y,z,r,h) Zylinder, Blender-Achsen"""
    def w(f):MODELS[name]=(f,dict(lod=list(lod),col=[list(c) for c in col],art=art,masse=masse,brech=brech,ao=ao,**kw));return f
    return w
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'kleinkram_modelle.py')).read())
HOCH=('ampelkopf','ampelausleger','gantry_traverse','lamp_wand','namensschild','schelle','traeger')
def main():
    want=[a for a in sys.argv[1:] if not a.startswith('-')];M=[];meta={}
    for n,(f,mt) in MODELS.items():
        if want and n not in want:continue
        tr=[];lo=np.full(3,1e9);hi=-lo
        for l in range(3):
            m=Mo(l);f(m);ar,t=m.arrays(mt['ao']);tr.append(t)
            if 'main' in ar and (n.startswith('schild_') or n in HOCH):ar['main'][0][:,8]+=100   # haengt oben: kein Spritzwasser am unteren Rand
            if ar:M.append((f'{n}_{l}',ar))
            if l==0:
                for v,_ in ar.values():lo=np.minimum(lo,v[:,:3].min(0));hi=np.maximum(hi,v[:,:3].max(0))
        mt=dict(mt);mt.pop('ao');mt.update(tris=tr,aabb=[round(float(x),3) for x in (*lo,*hi)]);meta[n]=mt;print(f'{n:20s} {tr}',flush=True)
    glb(M,OUT+'kleinkram.glb' if not want else '/tmp/claude-0/s/774785565310/scratchpad/props_tex/test.glb')
    if not want:json.dump(meta,open(OUT+'kleinkram.json','w'),separators=(',',':'));print(len(meta),'Modelle',os.path.getsize(OUT+'kleinkram.glb')//1024,'KB')
main()
