# LoD2 CityGML -> compact binary. Quelle: LGL-BW, dl-de/by-2-0
import zipfile,glob,re,struct,numpy as np,mapbox_earcut as ec,pickle,json
from lxml import etree
from shapely.geometry import Polygon,MultiPolygon
from shapely.ops import unary_union
from PIL import Image
X0,Y0,W,H=488400,5404700,3072,4096
B='{http://www.opengis.net/citygml/building/1.0}';G='{http://www.opengis.net/gml}'
tiles={}
def px(e,n):
    i,j=int((e-X0)//512),int((n-Y0)//512)
    if (i,j) not in tiles: tiles[i,j]=np.asarray(Image.open(f'dop/t_{i}_{j}.jpg'))
    t=tiles[i,j];return t[min(2047,int((512-((n-Y0)%512))*4)),min(2047,int(((e-X0)%512)*4))]
blds=[]
for f in sorted(glob.glob('lgl/LoD2*.zip')):
    z=zipfile.ZipFile(f)
    for n in z.namelist():
        if not n.endswith('.gml'):continue
        for ev,b in etree.iterparse(z.open(n),tag=B+'Building'):
            walls=[];roofs=[];ground=[]
            fn=b.findtext(B+'function') or ''
            rt=b.findtext('.//'+B+'roofType') or '0'
            for kind,l in(('WallSurface',walls),('RoofSurface',roofs),('GroundSurface',ground)):
                for s in b.iter(B+kind):
                    for p in s.iter(G+'Polygon'):
                        rings=[]
                        for r in p.iter(G+'LinearRing'):
                            t=' '.join(x.text for x in r.iter(G+'posList')) or ' '.join(x.text for x in r.iter(G+'pos'))
                            a=np.array(t.split(),float).reshape(-1,3)[:-1]
                            k=[i for i in range(len(a)) if np.linalg.norm(a[i]-a[i-1])>.02];a=a[k]
                            if len(a)>2:rings.append(a)
                        if rings:l.append(rings)
            b.clear()
            if not ground or not roofs: continue
            g=np.vstack([r[0] for r in ground]);c=g.mean(0)
            if not(X0+8<g[:,0].min() and g[:,0].max()<X0+W-8 and Y0+8<g[:,1].min() and g[:,1].max()<Y0+H-8):continue
            m=re.match(r'(\d+)_(\d+)',fn);blds.append(dict(fn=fn,rt=rt,walls=walls,roofs=roofs,ground=ground,c=c))
print(len(blds))
def poly(r):
    try:
        p=Polygon(r[0][:,:2],[h[:,:2] for h in r[1:]]).buffer(0);return p if not p.is_empty else None
    except Exception:return None
for b in blds:
    fp=unary_union([p for p in(poly(r) for r in b['ground']) if p]);b['fp']=fp
from shapely.strtree import STRtree
tree=STRtree([b['fp'] for b in blds])
def tri(rings,axes):
    v=np.vstack(rings);ends=np.cumsum([len(r) for r in rings]).astype(np.uint32)
    return v,ec.triangulate_float64(v[:,axes].astype(np.float64),ends)
out=bytearray();out+=struct.pack('<I',len(blds));nt=0;meta=[]
for bi,b in enumerate(blds):
    g=np.vstack([r[0] for r in b['ground']]);ox,oy=b['c'][:2];gz=g[:,2].min()
    surf=[]
    for r in b['walls']:
        a=r[0];nrm=np.zeros(3)
        for i in range(len(a)):nrm+=np.cross(a[i]-a[0],a[(i+1)%len(a)]-a[0])
        L=np.linalg.norm(nrm)
        if L<.05:continue
        nrm/=L;ax=[0,2] if abs(nrm[1])>abs(nrm[0]) else [1,2]
        v,t=tri(r,ax)
        if len(t)==0 or len(v)>255:continue
        t=t.reshape(-1,3);q=v[t[0]];nn=np.cross(q[1]-q[0],q[2]-q[0])
        if nn@nrm<0:t=t[:,::-1]
        surf.append((0,(0,0,0),v,t))
    flat=[(r,poly(r)) for r in b['roofs']];flat=[(r,p) for r,p in flat if p]
    allr=unary_union([p for _,p in flat]) if flat else None
    near=[blds[i]['fp'] for i in tree.query(b['fp'].buffer(1)) if i!=bi]
    nearu=unary_union(near).buffer(.05) if near else None
    for r,p in flat:
        a=r[0];nrm=np.zeros(3)
        for i in range(len(a)):nrm+=np.cross(a[i]-a[0],a[(i+1)%len(a)]-a[0])
        L=np.linalg.norm(nrm)
        if L<.05:continue
        nrm/=L
        if nrm[2]<0:nrm=-nrm
        if nrm[2]<.02:continue
        d=nrm@a[0];zf=lambda x,y:(d-nrm[0]*x-nrm[1]*y)/nrm[2]
        # median Dachfarbe
        x0,y0,x1,y1=p.bounds;rng=np.random.default_rng(bi);S=[]
        from shapely.geometry import Point
        inner=p.buffer(-.4) if p.area>6 else p
        if inner.is_empty: inner=p
        for k in range(160):
            x,y=rng.uniform(x0,x1),rng.uniform(y0,y1)
            if inner.contains(Point(x,y)):S.append(px(x,y))
            if len(S)>=40:break
        col=np.median(S,0) if S else np.array([130,90,75])
        sloped=nrm[2]<.985;ty=2 if sloped else 1
        q=p
        if sloped and L>3:
            e=p.buffer(.42,join_style=2,mitre_limit=1.6).difference(allr.difference(p).buffer(.01))
            if nearu is not None:e=e.difference(nearu)
            e=e.union(p.buffer(.001)).buffer(0)
            if e.geom_type=='MultiPolygon':e=max(e.geoms,key=lambda g:g.area)
            q=e.simplify(.02)
        gs=q.geoms if q.geom_type=='MultiPolygon' else [q]
        for gq in gs:
            if gq.is_empty or gq.area<.05 or gq.geom_type!='Polygon':continue
            rg=[np.array(k.coords)[:-1] for k in [gq.exterior,*gq.interiors]]
            rg=[np.c_[k,[zf(*c) for c in k]] for k in rg if len(k)>2]
            v,t=tri(rg,[0,1])
            if len(t)==0 or len(v)>255:continue
            t=t.reshape(-1,3);u=v[t[0]]
            if np.cross(u[1]-u[0],u[2]-u[0])[2]<0:t=t[:,::-1]
            surf.append((ty,tuple(int(c) for c in col),v,t))
    fnc=int(b['fn'].split('_')[-1]) if b['fn'] else 0
    top=max(s[2][:,2].max() for s in surf) if surf else gz+3
    eave=min([s[2][:,2].min() for s in surf if s[0]>0] or [top])
    out+=struct.pack('<iiiHHHHH',round((ox-X0-W/2)*100),round(-(oy-Y0-H/2)*100),round(gz*100),fnc,int(re.sub(r'\D','',b['rt']) or 0),round((top-gz)*100),max(0,round((eave-gz)*100)),len(surf))
    for ty,col,v,t in surf:
        out+=struct.pack('<BBBBBB',ty,*col,len(v),len(t))
        w=np.round(np.c_[v[:,0]-ox,v[:,2]-gz,-(v[:,1]-oy)]*100).clip(-32767,32767).astype('<i2');out+=w.tobytes();out+=t.astype(np.uint8).tobytes();nt+=len(t)
    meta.append((bi,fnc,ox,oy,gz,top-gz,b['fp'].area))
pickle.dump([dict(fp=b['fp'],fn=b['fn'],gz=m[4],h=m[5]) for b,m in zip(blds,meta)],open('out/blds.pkl','wb'))
open('out/buildings.bin','wb').write(out);print('tris',nt,'bytes',len(out))
import collections;print(collections.Counter(m[1] for m in meta).most_common(40))
# Danach out/buildings.bin nach game/data/ legen und tools/gebaeude_korrektur.py laufen lassen: bringt den Stand von heute hinein (daten/gebaeude_korrektur.json) und wirft die Hausnummern raus
