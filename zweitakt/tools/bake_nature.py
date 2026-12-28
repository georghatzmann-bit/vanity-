#!/usr/bin/env python3
"""NATUR backen.  Aufruf: tools/bake_nature.py <schritt...>
  texturen   Zweig-, Rinden-, Impostor- und Gras-Atlanten mit deckungstreuen Mipmaps -> BC7-Texturfelder (.res)
  modelle    Netze (npz aus blender/baeume.py) -> komprimierte ArrayMesh (.res)
  karte      Pflanzen-Kontrollkarte (Gras/Acker/Ort), Farbkarte, Feldfruechte
  baeume     44 515 Baeume + Buesche + Waldrand: Art nach Standort, Kachelpuffer"""
import sys,os,json,gzip,math,subprocess,numpy as np,cv2
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));sys.path.insert(0,R+'/blender')
import baeume as B
S=os.environ.get('ZT_DATA','/tmp/claude-0/s/774785565310/scratchpad');TMP=B.TMP
ASSET=R+'/game/assets/models/natur';BAKED=os.environ.get('ZT_NATUR_NACH',R+'/game/baked/natur')      # Probe daneben: ZT_NATUR_NACH=<ordner>
l2s,s2l,nz=B.l2s,B.s2l,B.nz

# ---------------------------------------------------------------- Mipmaps
def dilate(c,m):
    """Farbe unter Alpha nach aussen ziehen, damit Mipmaps keine dunklen Raender bekommen"""
    if m.all() or not m.any():return c
    _,l=cv2.distanceTransformWithLabels((~m).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL);ys,xs=np.nonzero(m);t=np.zeros(l.max()+1,np.int64);t[l[ys,xs]]=ys*m.shape[1]+xs
    return c.reshape(-1,c.shape[2])[t[l]].reshape(c.shape)
def half(a):
    h,w=a.shape[:2];a=a if h==1 else a[:h//2*2];a=a if w==1 else a[:,:w//2*2]
    if a.shape[0]>1:a=(a[0::2]+a[1::2])*.5
    if a.shape[1]>1:a=(a[:,0::2]+a[:,1::2])*.5
    return a
def mips(col,alpha,cells=(1,1),lin=False,keep=True,normal=False):
    """col HxWx3 linear, alpha HxW oder None -> Bytefolge aller Stufen (RGBA8). Alpha-Deckung je Zelle bleibt erhalten."""
    H,W=col.shape[:2];out=[];a=np.ones((H,W),np.float32) if alpha is None else alpha.astype(np.float32);c=col.astype(np.float32)
    if alpha is not None and keep:c=dilate(c,a>.5)
    ch,cw=cells;cov=[[float((a[H*j//ch:H*(j+1)//ch,W*i//cw:W*(i+1)//cw]>.5).mean()) for i in range(cw)] for j in range(ch)]
    pm=np.dstack([c*np.maximum(a,.02)[...,None],np.maximum(a,.02)]);aa=a
    while True:
        h,w=pm.shape[:2];cc=pm[...,:3]/np.maximum(pm[...,3:],1e-5);al=aa.copy()
        if alpha is not None and keep and h<H:
            for j in range(ch):
                for i in range(cw):
                    y0,y1,x0,x1=h*j//ch,h*(j+1)//ch,w*i//cw,w*(i+1)//cw
                    if y1-y0<2 or x1-x0<2:continue
                    q=al[y0:y1,x0:x1];lo,hi=.4,8.
                    for _ in range(14):
                        m=(lo+hi)/2
                        if (q*m>.5).mean()<cov[j][i]:lo=m
                        else:hi=m
                    al[y0:y1,x0:x1]=np.clip(q*hi,0,1)
        if normal:n=nz(cc[...,:3]*2-1) if False else cc;cc=n
        out.append((np.clip(np.dstack([cc if lin else l2s(np.clip(cc,0,1)),al]),0,1)*255+.5).astype(np.uint8).tobytes())
        if h==1 and w==1:break
        pm=half(pm);aa=half(aa[...,None])[...,0]
    return b''.join(out)
def pack_n(n,b,a=None):   # Normale xy in RG, b in B
    return np.dstack([n[...,0]*.5+.5,n[...,1]*.5+.5,b])

GD='''extends SceneTree
func _initialize():
	var jobs: Array = JSON.parse_string(FileAccess.get_file_as_string("%s"))
	for j in jobs:
		if j.kind == "tex":
			var im: Array[Image] = []
			for f in j.files:
				var i := Image.create_from_data(int(j.w), int(j.h), true, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes(f)); var e := i.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_GENERIC)
				if e != OK: print("KOMPRESSION FEHLER ", e)
				im.append(i)
			var t = Resource.new() if j.array else ImageTexture.create_from_image(im[0])
			if j.array: t.set_meta("bilder", im)      # nature.gd baut daraus beim Laden das Texture2DArray
			print(j.out, " ", error_string(ResourceSaver.save(t, j.out, ResourceSaver.FLAG_COMPRESS)))
		elif j.kind == "roh":
			var im := Image.create_from_data(int(j.w), int(j.h), false, Image.FORMAT_RGBA8 if j.fmt == "rgba8" else Image.FORMAT_R16, FileAccess.get_file_as_bytes(j.file))
			print(j.out, " ", error_string(ResourceSaver.save(ImageTexture.create_from_image(im), j.out, ResourceSaver.FLAG_COMPRESS)))
		else:
			var h: Array = j.arr; var b := FileAccess.get_file_as_bytes(j.file); var a := []; a.resize(Mesh.ARRAY_MAX); var o := 0; var n := int(j.n); var ni := int(j.ni)
			var g := func(q: int, k: int) -> PackedFloat32Array: return b.slice(q, q + n * k * 4).to_float32_array()
			var p: PackedFloat32Array = g.call(o, 3); o += n * 12; var nr: PackedFloat32Array = g.call(o, 3); o += n * 12; var tg: PackedFloat32Array = g.call(o, 4); o += n * 16; var uv: PackedFloat32Array = g.call(o, 2); o += n * 8; var u2: PackedFloat32Array = g.call(o, 2); o += n * 8; var c: PackedFloat32Array = g.call(o, 4); o += n * 16
			var V := PackedVector3Array(); V.resize(n); var N := PackedVector3Array(); N.resize(n); var U := PackedVector2Array(); U.resize(n); var U2 := PackedVector2Array(); U2.resize(n); var C := PackedColorArray(); C.resize(n)
			for i in n: V[i] = Vector3(p[i*3], p[i*3+1], p[i*3+2]); N[i] = Vector3(nr[i*3], nr[i*3+1], nr[i*3+2]); U[i] = Vector2(uv[i*2], uv[i*2+1]); U2[i] = Vector2(u2[i*2], u2[i*2+1]); C[i] = Color(c[i*4], c[i*4+1], c[i*4+2], c[i*4+3])
			a[Mesh.ARRAY_VERTEX] = V; a[Mesh.ARRAY_NORMAL] = N; a[Mesh.ARRAY_TANGENT] = tg; a[Mesh.ARRAY_TEX_UV] = U; a[Mesh.ARRAY_TEX_UV2] = U2; a[Mesh.ARRAY_COLOR] = C; a[Mesh.ARRAY_INDEX] = b.slice(o, o + ni * 4).to_int32_array()
			var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			var e := ResourceSaver.save(m, j.out, ResourceSaver.FLAG_COMPRESS)
			if e != OK: print("FEHLER ", j.out)
	quit()
'''
def godot(jobs):
    os.makedirs(TMP+'/pack',exist_ok=True);jf=TMP+'/pack/jobs.json';json.dump(jobs,open(jf,'w'));gf=TMP+'/pack/pack.gd';open(gf,'w').write(GD%jf)
    r=subprocess.run(['godot','--headless','--path',R+'/game','--script',gf],capture_output=True,text=True,timeout=1500);print("\n".join(l for l in (r.stdout+r.stderr).splitlines() if l.strip() and "Godot Engine" not in l)[:2500])
def raw(name,b):
    f=f'{TMP}/pack/{name}.raw';os.makedirs(TMP+'/pack',exist_ok=True);open(f,'wb').write(b);return f

def texturen(which):
    J=[];os.makedirs(ASSET,exist_ok=True)
    if not which or 'zweige' in which:
        fa,fn=[],[]
        for n in B.ARTEN:
            f=f'{TMP}/work/zweig_{n}.npz'
            if not os.path.exists(f):print('fehlt',n);f=f'{TMP}/work/zweig_linde.npz'
            d=np.load(f);a=d['a'].astype(np.float32);c=d['col'].astype(np.float32);nn=d['n'].astype(np.float32);k=a>.5
            fa.append(raw('la_'+n,mips(c,a,(2,2))));fn.append(raw('ln_'+n,mips(dilate(pack_n(nn,d['ao'].astype(np.float32)),k),None,lin=True)))
        J+= [dict(kind='tex',array=True,w=1024,h=1024,files=fa,out='res://assets/models/natur/blatt_farbe.res'),dict(kind='tex',array=True,w=1024,h=1024,files=fn,out='res://assets/models/natur/blatt_normal.res')]
    if not which or 'rinde' in which:
        fa,fn=[],[]
        for n in B.RINDE:
            c,nn,ao=B.rinde_bild(n);fa.append(raw('ra_'+n,mips(s2l(c),None)));fn.append(raw('rn_'+n,mips(pack_n(nn,ao),None,lin=True)))
        J+= [dict(kind='tex',array=True,w=1024,h=1024,files=fa,out='res://assets/models/natur/rinde_farbe.res'),dict(kind='tex',array=True,w=1024,h=1024,files=fn,out='res://assets/models/natur/rinde_normal.res')]
    if not which or 'fern' in which:
        fa,fn,ms=[],[],[]
        for n in B.arten():
            f=f'{TMP}/work/fern_{n}.npz'
            if not os.path.exists(f):
                if n not in('stumpf','totholz','polter'):print('fern fehlt',n)
                if n=='polter' or n=='totholz' or n=='stumpf':continue      # stehen am Ende der Artenliste
                f=f'{TMP}/work/fern_linde_g.npz'
            d=np.load(f);ms.append([float(d['size']),float(d['top']),float(d['size'])*B.IW/B.IH]);a=d['a'].astype(np.float32);c=d['col'].astype(np.float32);nn=d['n'].astype(np.float32)
            fa.append(raw('fa_'+n,mips(c,a,(B.INE,B.INA))));fn.append(raw('fn_'+n,mips(dilate(pack_n(nn,d['ao'].astype(np.float32)),a>.5),None,lin=True)))
        json.dump(ms,open(ASSET+'/fern.json','w'))
        if fa:J+= [dict(kind='tex',array=True,w=B.IW*B.INA,h=B.IH*B.INE,files=fa,out='res://assets/models/natur/fern_farbe.res'),dict(kind='tex',array=True,w=B.IW*B.INA,h=B.IH*B.INE,files=fn,out='res://assets/models/natur/fern_normal.res')]
    if 'gras' in which or not which:
        f=f'{TMP}/work/gras.npz'
        if os.path.exists(f):
            d=np.load(f);a=d['a'].astype(np.float32);J.append(dict(kind='tex',array=False,w=a.shape[1],h=a.shape[0],files=[raw('gras',mips(d['col'].astype(np.float32),a,(2,4)))],out='res://assets/models/natur/gras_farbe.res'))
    godot(J)

def profil(P,u2):
    """Halbmesser des Laubs je 0,5 m Hoehe von 0 bis 8 m (97 von 100 Blattpunkten). kronen_frei() braucht das, um Gehweg und Strasse freizuhalten"""
    L=P[u2[:,1]>.5];r=np.hypot(L[:,0],L[:,2]);o=[]
    for y in np.arange(0,8,.5):m=(L[:,1]>=y)&(L[:,1]<y+.5);o.append(round(float(np.percentile(r[m],97)),2) if m.sum()>8 else 0.)
    return o
def modelle(which):
    J=[];os.makedirs(ASSET+'/netze',exist_ok=True);meta=[]
    for i,n in enumerate(B.arten()):
        f=f'{TMP}/mesh/{n}.npz'
        if not os.path.exists(f):print('Netz fehlt',n);continue
        d=np.load(f);m=json.loads(str(d['meta']));l=0;m|=dict(name=n,i=i,tri=[]);P=d['p0'];m['w']=float(np.abs(P[:,[0,2]]).max());m['top']=float(P[:,1].max());m['prof']=profil(P,d['u20']);L_=P[d['u20'][:,1]>.5];m['b']=round(float(np.percentile(np.hypot(L_[:,0],L_[:,2]),97)),2) if len(L_) else m['w'];m['unten']=unterseite(P,d['u20'])
        while f'p{l}' in d:
            q=f'{TMP}/pack/m_{n}_{l}.bin';os.makedirs(TMP+'/pack',exist_ok=True);p=d[f'p{l}'];c=d[f'c{l}'].astype(np.float32)/255
            open(q,'wb').write(p.tobytes()+d[f'n{l}'].tobytes()+d[f't{l}'].tobytes()+d[f'uv{l}'].tobytes()+d[f'u2{l}'].tobytes()+c.astype(np.float32).tobytes()+d[f'f{l}'].astype(np.int32).tobytes())
            m['tri'].append(len(d[f'f{l}']))
            if not which or n in which:J.append(dict(kind='mesh',arr=[],file=q,n=len(p),ni=int(d[f'f{l}'].size),out=f'res://assets/models/natur/netze/{n}_{l}.res'))
            l+=1
        meta.append(m)
    json.dump(meta,open(ASSET+'/arten.json','w'));godot(J);print(len(J),'Netze',len(meta),'Arten')


# ---------------------------------------------------------------- Standortdaten
import pickle,shapely
from scipy import ndimage as nd
from scipy.spatial import cKDTree
W,H=3072,4096
def jload(f):return json.load(open(R+'/game/data/'+f))
def rings(co,sc):return np.ascontiguousarray(np.round((np.asarray(co,float)[:,:2]+[W/2,H/2])*sc*16-8).astype(np.int32).reshape(-1,1,2))
def gpolys(g):return [q for p in getattr(g,'geoms',[g]) for q in getattr(p,'geoms',[p]) if q.geom_type=='Polygon' and not q.is_empty]
def fill(im,g,v,sc):
    for p in gpolys(g):cv2.fillPoly(im,[rings(p.exterior.coords,sc)]+[rings(h.coords,sc) for h in p.interiors],v,cv2.LINE_8,4)
    return im
def flaechen():
    """[(Klasse, Geometrie)] aller befestigten Flaechen. Bevorzugt das fertige Strassennetz von bake_ground.py, sonst gepufferte OSM-Linien.
    Klassen wie ground_net.py: 1 Asphalt 2 Autobahn 3 Pflaster 4 Schotter 5 Erde 6 Gehweg 7/8 Parkplatz 9/10 Fussweg 11/12 Insel 14 Beton 15 Einfahrt"""
    f=S+'/boden/net.pkl'
    if os.path.exists(f):
        sys.path.insert(0,R+'/tools');return [(q[0],q[1]) for q in pickle.load(open(f,'rb'))['reg']]
    m=jload('map.json');N=np.array(m['nodes']);o=[]
    for r in m['roads']:
        if r.get('t'):continue
        w=r['w']/2;k={0:1,1:3,2:4,3:5}[r.get('f',0)];o.append((k,shapely.LineString(N[r['p']]).buffer(w,cap_style='flat')))
        if r.get('s'):o.append((6,shapely.LineString(N[r['p']]).buffer(w+1.7,cap_style='flat')))
    return o+[(7,shapely.Polygon(p).buffer(0)) for k,p in m['areas'] if k=='P']
_ST=None
def standort():
    """gemeinsame Rasterkarten 1 m (Zeile 0 = Nord): Zwischenstand auf Platte"""
    global _ST
    if _ST:return _ST
    f=TMP+'/work/standort.npz';src=[S+'/boden/net.pkl',S+'/boden/fields.npz',S+'/boden/tex/tint.png',R+'/game/data/buildings_meta.json',R+'/daten/ausstattung.json']
    if os.path.exists(f) and all(not os.path.exists(q) or os.path.getmtime(q)<os.path.getmtime(f) for q in src):_ST=dict(np.load(f));return _ST
    reg=flaechen();c2=np.zeros((H*2,W*2),np.uint8);rd=np.zeros((H*2,W*2),np.uint8)
    for k,g in reg:
        fill(c2,g,1,2)
        if k in(1,2,4,5,7):fill(rd,g,1,2)
    for x,z,l,b,w,_ in json.load(open(R+'/daten/ausstattung.json'))['becken']:cv2.fillPoly(c2,[rings(cv2.boxPoints(((x,z),(l+.5,b+.5),w)),2)],1,cv2.LINE_8,4)      # im Schwimmbecken waechst nichts
    b2=np.zeros((H*2,W*2),np.uint8)
    for b in jload('buildings_meta.json'):
        if not b['p']:continue          # abgerissen
        p=b['p'];p=p if isinstance(p[0][0],(int,float)) else p[0];cv2.fillPoly(b2,[rings(p,2)],1,cv2.LINE_8,4)
    def sdf(m):   # + = Abstand ausserhalb, - = innen (m), auf 1 m gemittelt
        o=cv2.distanceTransform(1-m,cv2.DIST_L2,5)-cv2.distanceTransform(m,cv2.DIST_L2,5);return (cv2.resize(o,(W,H),interpolation=cv2.INTER_AREA)/2).astype(np.float32)
    d=dict(hart=sdf(c2),fahr=sdf(rd),haus=sdf(b2));chm=np.load(S+'/out/chm.npy').astype(np.float32);d['chm']=chm;sm=nd.gaussian_filter(chm,.9);d['forst']=nd.gaussian_filter((sm>5).astype(np.float32),7);d['wald']=nd.gaussian_filter((sm>4.5).astype(np.float32),2.2)
    bm=np.load(S+'/out/bm.npy');d['ort']=cv2.GaussianBlur((cv2.resize(cv2.dilate(bm[::4,::4],np.ones((9,9),np.uint8)).astype(np.float32),(W,H))),(0,0),8)
    f1=S+'/boden/fields.npz';f2=S+'/boden/tex/tint.png'
    if os.path.exists(f1):
        q=np.load(f1);d['hoehe']=q['T'].astype(np.float32)
    else:
        h=np.fromfile(R+'/game/data/height.r32','<f4').reshape(2049,1537);yy,xx=np.mgrid[0:H,0:W].astype(np.float32);d['hoehe']=cv2.remap(h,(xx+.5)/2,(yy+.5)/2,cv2.INTER_LINEAR)
    if os.path.exists(f2):d['tint']=cv2.imread(f2)[:,:,::-1]
    else:
        t=np.zeros((H,W,3),np.uint8)
        for i in range(6):
            for j in range(8):t[j*512:j*512+512,i*512:i*512+512]=cv2.resize(cv2.imread(f'{S}/old/public/data/ortho/{i}_{j}.webp'),(512,512),interpolation=cv2.INTER_AREA)[:,:,::-1]
        d['tint']=cv2.GaussianBlur(t,(0,0),3)
    o=np.zeros((H,W,3),np.uint8)
    for i in range(6):
        for j in range(8):o[j*512:j*512+512,i*512:i*512+512]=cv2.resize(cv2.imread(f'{S}/old/public/data/ortho/{i}_{j}.webp'),(512,512),interpolation=cv2.INTER_AREA)[:,:,::-1]
    d['luft']=o
    for k,n in(('A','acker'),('M','wiese'),('F','fpoly')):
        m=np.zeros((H,W),np.uint8)
        for a,p in jload('map.json')['areas']:
            if a==k:cv2.fillPoly(m,[rings(p,1)],1,cv2.LINE_8,4)
        d[n]=m
    sp=np.zeros((H,W),np.uint8)
    for a,p in jload('map.json')['areas']:
        if a[0]=='S' or a in('Y','O','J','W'):cv2.fillPoly(sp,[rings(p,1)],{'O':2,'J':3,'W':4}.get(a,1),cv2.LINE_8,4)
    d['sport']=sp;np.savez(f,**d);_ST=d;return d
def at(m,x,z):return m[np.clip((z+H/2).astype(int),0,H-1),np.clip((x+W/2).astype(int),0,W-1)]
def bil(m,x,z):return nd.map_coordinates(m,[z+H/2-.5,x+W/2-.5],order=1,mode='nearest')
def vnoise(x,z,s,seed):
    r=np.random.default_rng(seed).random((512,512)).astype(np.float32);return nd.map_coordinates(r,[(z/s)%512,(x/s)%512],order=1,mode='wrap')
def raus(x,z,sd,ab,maxd):
    """Punkte entlang des Abstandsfeldes aus Flaechen schieben, bis Abstand >= ab. -> x,z,ok"""
    g=nd.gaussian_filter(sd,1.);gz,gx=np.gradient(g);x0,z0=x.copy(),z.copy()
    for _ in range(14):
        d=bil(sd,x,z);m=d<ab
        if not m.any():break
        a,b=bil(gx,x[m],z[m]),bil(gz,x[m],z[m]);l=np.hypot(a,b)+1e-6;st=np.minimum(ab-d[m]+.1,.8);x[m]+=a/l*st;z[m]+=b/l*st
    return x,z,(bil(sd,x,z)>=ab-.15)&(np.hypot(x-x0,z-z0)<=maxd)

def unterseite(P,u2):
    """Unterkante des Laubs (m) je halbem Meter Abstand vom Stamm, ab 0,5 m. scripts/camera/camera_rig.gd haelt damit die Kamera aus den Zweigen"""
    L=P[u2[:,1]>.5];r=np.hypot(L[:,0],L[:,2]);return [round(float(np.percentile(L[m,1],4)),1) for m in((r>=a)&(r<a+.5) for a in np.arange(.5,6,.5)) if m.sum()>12]
def platzbaum(D,x,z,h):
    """gemessener Baum (Hoehe passt zum Oberflaechenmodell) mitten im Belag, aber neben jeder Fahrspur und nicht auf einem schmalen Gehweg"""
    sys.path.insert(0,R+'/tools');import freiflaechen
    c=cv2.dilate(D['chm'],np.ones((3,3),np.uint8));m=(h>4.5)&(D_at(D['hart'],x,z)<.40)&(D_at(D['haus'],x,z)>1.4)&(D_at(c,x,z)>.6*h)&(D_at(D['forst'],x,z)<.3);i=np.nonzero(m)[0]
    if not len(i):return m
    P=shapely.points(x[i],z[i]);ab=freiflaechen.Fahrspur().abstand(P,3.);gw=[g for k,g in flaechen() if k in(6,9,10)];q=shapely.STRtree(gw).query(P,predicate='within')[0] if gw else [];weg=np.zeros(len(i),bool);weg[q]=True;m[i]=(ab>=.55+.022*h[i])&~weg;return m
def D_at(m,x,z):return nd.map_coordinates(m,[z+H/2-.5,x+W/2-.5],order=1,mode='nearest')
def kronenbreite(D,x,z,weit=8.):
    """Halbmesser der Krone aus dem Oberflaechenmodell: jedes bewachsene Quadratmeter gehoert zum naechsten Stamm"""
    m=np.ones((H,W),np.uint8);xi,zi=np.clip((x+W/2).astype(int),0,W-1),np.clip((z+H/2).astype(int),0,H-1);m[zi,xi]=0;d,l=cv2.distanceTransformWithLabels(m,cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL)
    k=(D['chm']>2.2)&(d<weit)&(D['haus']>-.5);a=np.bincount(l[k],minlength=l.max()+1);return np.sqrt(a[l[zi,xi]]/math.pi)
def freiflaeche(x,z,rand):
    """True = Grundstueck eines Wahrzeichens (tools/freiflaechen.py), dort waechst nichts"""
    sys.path.insert(0,R+'/tools');import freiflaechen;return np.asarray(freiflaechen.belegt(x,z,rand),bool)
def luecken(D,x,z,r,h):
    """Gehoelze, die in der Baumliste fehlen: Bewuchs > 2,4 m aus dem Oberflaechenmodell, gruen im Luftbild, von keiner Krone gedeckt -> zusaetzliche Baeume (Gaerten, Bachlauf, Hecken am Ortsrand)"""
    c=cv2.GaussianBlur(D['chm'],(0,0),.8);l=cv2.GaussianBlur(D['luft'].astype(np.float32)/255,(0,0),1.5);ex=(2*l[...,1]-l[...,0]-l[...,2])/(l.sum(2)+.02)
    m=((c>2.4)&(ex>.035)&(D['haus']>1.3)&(D['fahr']>.2)&(D['forst']<.62)&(D['sport']!=2)&(D['sport']!=4)).astype(np.uint8);cov=np.zeros((H,W),np.uint8)
    for a,b,q in zip(x,z,r):cv2.circle(cov,(int(a+W/2),int(b+H/2)),max(1,int(round(q*.92))),1,-1)
    rng=np.random.default_rng(23);O=[]
    for lauf,(rmin,f) in enumerate(((2.6,.30),(1.7,.27),(1.45,.24))):   # erst grosse Kronen in grosse Luecken, dann kleinere
        fr=cv2.morphologyEx(((m>0)&(cov==0)).astype(np.uint8),cv2.MORPH_OPEN,np.ones((3,3),np.uint8));dt=cv2.distanceTransform(fr,cv2.DIST_L2,5);ys,xs=np.nonzero(dt>=rmin*.62);v=dt[ys,xs]+.10*np.minimum(c[ys,xs],12)+rng.uniform(0,.5,len(ys));o=np.argsort(-v)
        for i in o:
            yy,xx=ys[i],xs[i]
            if cov[yy,xx]:continue
            hh=float(c[max(yy-1,0):yy+2,max(xx-1,0):xx+2].max());q=float(np.clip(min(hh*f+.5,dt[yy,xx]*1.25+.7),rmin*.8,5.2));O.append((xx+rng.random()-W/2,yy+rng.random()-H/2,hh,q));cv2.circle(cov,(int(xx),int(yy)),max(1,int(round(q*(.95 if lauf==0 else .85)))),1,-1)
    O=np.array(O);print("Luecken geschlossen:",len(O),"davon klein",int((O[:,3]<1.6).sum()),'Baeume, Deckung vorher/nachher',round(1-float(((m>0)&(cov==0)).sum())/max(m.sum(),1),3));return O
FEST=R+'/daten/baeume_fest.json'
def baeume_(which):
    D=standort();META=json.load(open(ASSET+'/arten.json'));K={m['name']:m for m in META};os.makedirs(BAKED,exist_ok=True);rng=np.random.default_rng(7)
    b=gzip.open(S+'/old/public/data/trees.bin.gz').read();n=len(b)//6;x=np.frombuffer(b,'<u2',n)/20.-W/2;z=np.frombuffer(b,'<u2',n,2*n)/16.-H/2;h=np.frombuffer(b,'u1',n,4*n)/5.;con=np.frombuffer(b,'u1',n,5*n)>0
    x,z,h=x.copy(),z.copy(),h.copy();n0=n
    # 1) Stammfuss von Fahrbahnen/aus Gebaeuden schieben (Kronenspitze haengt oft ueber die Strasse)
    # Ausnahme: grosse Baeume auf Plaetzen, Hoefen und Parkplaetzen (Kirche, Schlosshof, Markt) stehen in echt mitten im Belag. Sie bleiben an der gemessenen Stelle, solange dort keine Fahrspur ist
    xa,za=x.copy(),z.copy();pl=platzbaum(D,x,z,h)
    # Grosse Ortsbaeume am Strassenrand: gleich auf das naechste Gruen (Verkehrsinsel, Zwickel, Vorgarten), nicht nur neben die Fahrbahn
    x5,z5,o5=raus(x,z,D['hart'],.35,5.8);o5&=(bil(D['haus'],x5,z5)>1.2)&(h>6)&~pl&(bil(D['forst'],x,z)<.3)&(bil(D['ort'],x,z)>.22);x,z=np.where(o5,x5,x),np.where(o5,z5,z)
    x,z,o1=raus(x,z,D['fahr'],.75,5.);x3,z3,o4=raus(x,z,D['hart'],.40,2.3);o4&=bil(D['haus'],x3,z3)>1.2;x,z=np.where(o4,x3,x),np.where(o4,z3,z);x,z,o2=raus(x,z,D['haus'],1.1,3.5);o3=bil(D['fahr'],x,z)>.35;x,z=np.where(pl,xa,x),np.where(pl,za,z);o1|=pl;o2|=pl;o3|=pl;sp=at(D['sport'],x,z);ok=o1&o2&o3&(sp!=2)&(sp!=4)&(np.abs(x)<W/2-1)&(np.abs(z)<H/2-1);ok&=~freiflaeche(x,z,1.2);x,z,h,con,pl=x[ok],z[ok],h[ok],con[ok],pl[ok];n=len(x);print('Baeume',n0,'->',n,'entfernt',n0-n,'auf Plaetzen stehen geblieben',int(pl.sum()))
    dd,_=cKDTree(np.c_[x,z]).query(np.c_[x,z],k=5);nn0=dd[:,1:].mean(1);G=luecken(D,x,z,np.clip(nn0*.72,h*.13,h*.46),h)
    if len(G):
        gx,gz=G[:,0].copy(),G[:,1].copy();gx,gz,g1=raus(gx,gz,D['hart'],.45,3.);gx,gz,g2=raus(gx,gz,D['haus'],1.3,3.);g=g1&g2&~freiflaeche(gx,gz,1.2)&(np.abs(gx)<W/2-1)&(np.abs(gz)<H/2-1);x,z,h,con=np.r_[x,gx[g]],np.r_[z,gz[g]],np.r_[h,G[g,2]],np.r_[con,np.zeros(g.sum(),bool)];zus=np.r_[np.full(n,-1.),G[g,3]];n=len(x)
    else:zus=np.full(n,-1.)
    x4,z4=neben_linien(D,x,z);pl=np.r_[pl,np.zeros(n-len(pl),bool)];x,z=np.where(pl,x,x4),np.where(pl,z,z4)
    # 2) Merkmale
    T=cKDTree(np.c_[x,z]);dd,_=T.query(np.c_[x,z],k=5);nn=dd[:,1:].mean(1);nn[:len(nn0)]=nn0;cnt=np.array([len(q) for q in T.query_ball_point(np.c_[x,z],20)]);forst=bil(D['forst'],x,z);ort=bil(D['ort'],x,z);wie=at(D['wiese'],x,z)>0
    ro=lambda s,k:vnoise(x,z,s,k);u=rng.random(n);st=np.clip(ro(55,1)*.75+ro(17,2)*.45-.1,0,1);wald=forst>.60;rand=~wald&(forst>.30);stadt=~wald&(ort>.22);k=np.empty(n,object);k[:]=''
    # Baeume mit genauer Stelle von Fotos (daten/baeume_fest.json) ersetzen gemessene in ihrer Naehe
    FJ=json.load(open(FEST));Fb=FJ['baeume'];FX=np.array([(q['x'],q['z'],q['h'],q['r']) for q in Fb],float);q=cKDTree(FX[:,:2]).query(np.c_[x,z])[0]<4.
    for a,c,e in FJ.get('weg',[]):q|=np.hypot(x-a,z-c)<e
    for a,c,e,v_ in FJ.get('licht',[]):q|=(np.hypot(x-a,z-c)<e)&(forst>.30)&(np.random.default_rng(92).random(n)<v_)
    x,z=np.where(q,1e5,x),z      # weit weg, unten entfernt
    kb=kronenbreite(D,x,z);breit=stadt&(h>5.5)&(kb>3.3)&~(con&(h>8))
    def pick(m,opts):
        """opts: [(Gewicht,Name)] ; Gewichte duerfen Felder sein"""
        i=np.nonzero(m&(k==''))[0]
        if not len(i):return
        w=np.stack([np.broadcast_to(np.asarray(a,float),(n,))[i] if np.ndim(a) else np.full(len(i),float(a)) for a,_ in opts],1);c=np.cumsum(w,1);c/=c[:,-1:];j=(u[i,None]>c).sum(1);k[i]=np.array([q for _,q in opts],object)[np.minimum(j,len(opts)-1)]
    # Wald: Bestaende wechseln ueber Rauschfelder (Buche/Eiche, Fichte, Kiefer, wenig Laerche)
    fi=np.clip((st-.35)*2.2,0.05,1);ki=np.clip((.62-st)*2.2,0.05,1);la=np.clip((ro(40,3)-.72)*4,0,.5)
    for a,c,e,*v_ in FJ.get('kiefer',[]):pick((np.hypot(x-a,z-c)<e)&(forst>.30)&(h>=9)&(np.random.default_rng(91).random(n)<(v_[0] if v_ else .62)),[(.7,'kiefer_1'),(.3,'kiefer_2')])      # Kiefern laut Foto
    pick(wald&con&(h>=16),[(fi*.62,'fichte_1'),(fi*.38,'fichte_2'),(ki*.7,'kiefer_1'),(ki*.3,'kiefer_2'),(la,'laerche')]);pick(wald&con&(h>=10),[(.55,'fichte_2'),(.25,'kiefer_2'),(.2,'fichte_3')]);pick(wald&con,[(1,'fichte_3')])
    ei=np.clip((ro(48,4)-.35)*2,.05,1);pick(wald&(h>=17),[(.36,'buche_w1'),(.30,'buche_w2'),(ei*.34,'eiche_w'),(.05,'ahorn_g'),(.03,'birke_1')]);pick(wald&(h>=10),[(.30,'buche_w2'),(.22,'buche_r'),(.2,'eiche_w'),(.14,'birke_1'),(.14,'ahorn_g')]);pick(wald&(h>=5.5),[(.35,'birke_2'),(.35,'ahorn_m'),(.3,'kirsche_2')]);pick(wald,[(1,'jung')])
    # Waldrand/Feldgehoelz: tief beastete Randbaeume
    pick(rand&con&(h>=9),[(.6,'fichte_2'),(.4,'kiefer_2')]);pick(rand&con,[(1,'fichte_3')]);pick(rand&(h>=13),[(.42,'buche_r'),(.30,'eiche_f'),(.12,'birke_1'),(.16,'ahorn_g')]);pick(rand&(h>=7),[(.26,'kirsche_1'),(.2,'birke_2'),(.24,'eiche_f'),(.3,'linde_m')]);pick(rand&(h>=4),[(.4,'kirsche_2'),(.3,'apfel_2'),(.3,'jung')]);pick(rand,[(.5,'busch_hasel'),(.5,'busch_wild')])
    # Ort: Strassenbaeume, Gaerten. Breite Kronen am Markt, an der Kirche und am Schloss sind Linden und Ahorne, keine Kirschen
    pick(breit&((kb>4.1)|(h>10)),[(.60,'linde_g'),(.40,'ahorn_g')]);pick(breit,[(.58,'linde_m'),(.42,'ahorn_m')])
    ko=con&(h>4)|(u>.93);pick(stadt&ko&(h>=11),[(.6,'fichte_2'),(.25,'kiefer_2'),(.15,'laerche')]);pick(stadt&ko&(h>=4),[(1,'fichte_3')])
    pick(stadt&(h>=11.5),[(.38,'linde_g'),(.30,'ahorn_g'),(.17,'birke_1'),(.15,'eiche_f')]);pick(stadt&(h>=6.6),[(.32,'linde_m'),(.26,'ahorn_m'),(.17,'birke_2'),(.25,'kirsche_1')]);pick(stadt&(h>=3.7),[(.26,'ahorn_m'),(.22,'kirsche_2'),(.24,'apfel_1'),(.12,'apfel_3'),(.16,'jung')]);pick(stadt,[(.36,'busch_hasel'),(.22,'busch_rund'),(.26,'busch_wild'),(.16,'jung')])
    # freie Flur: Streuobst (Heckengaeu)
    pick(con&(h>=8),[(.55,'fichte_2'),(.45,'kiefer_2')]);pick(h>=11,[(.32,'eiche_f'),(.26,'linde_g'),(.27,'kirsche_1'),(.15,'birke_1')]);pick(h>=7.4,[(.52,'kirsche_1'),(.33,'apfel_2'),(.15,'linde_m')]);pick(h>=3.4,[(.34,'apfel_1'),(.30,'apfel_2'),(.18,'apfel_3'),(.18,'kirsche_2')]);pick(h>=0,[(.45,'apfel_3'),(.35,'busch_wild'),(.2,'busch_hasel')])
    # 3) Groesse: Hoehe aus Oberflaechenmodell, Breite aus Nachbarabstand
    mh=np.array([K[q]['h'] for q in k]);mw=np.array([K[q]['w'] for q in k]);sy=np.clip(h/mh,.42,1.75);rk=np.clip(nn*.72,h*.13,h*.46);rk=np.where(zus>0,np.maximum(zus,h*.16),rk)
    # Im Ort: Kronenbreite wirklich messen (Bewuchsflaeche ueber 2,2 m, die diesem Stamm am naechsten liegt), nicht aus dem Nachbarabstand schaetzen
    m=stadt&(kb>1.2)&(h>5);rk=np.where(m,np.clip(kb*1.06,h*.17,h*.62),rk);print('Kronen gemessen',int(m.sum()),'im Mittel %.2f m'%rk[m].mean());fd=np.where(pl,np.maximum(bil(D['fahr'],x,z),h*.30),bil(D['fahr'],x,z));nadel=np.array([q[:6] in('fichte','kiefer','laerch') for q in k]);frei=np.maximum(fd+h*np.where(nadel,.055,np.where(h>8.5,.36,.18))-.2,1.3);eng=frei<rk;rk=np.minimum(rk,frei);sxz=np.clip(rk/mw,sy*np.where(eng,np.where(nadel,.34,.46),.72),sy*np.where(breit,1.75,1.35));print('Kronen am Fahrbahnrand schmaler',int(eng.sum()));   # niedrige Kronen haengen nicht in Lenkerhoehe ueber die Fahrbahn
    busch=np.array([q[:4]=='busc' for q in k]);sxz=np.where(busch,sy*rng.uniform(.9,1.25,n),sxz)
    # Farbe: Helligkeit/Farbton der Krone aus dem Luftbild relativ zur Umgebung gleicher Art
    lb=cv2.GaussianBlur(D['luft'].astype(np.float32)/255,(0,0),1.3);c=np.stack([bil(lb[...,i],x,z) for i in range(3)],1);lum=c.mean(1);warm=(c[:,0]-c[:,2])/(lum+.05);hue=np.full(n,.5);li=np.full(n,.5)
    for q in set(k):
        m=k==q
        if m.sum()>8:
            f=lambda v:np.clip((v-np.median(v))/(np.percentile(v,85)-np.percentile(v,15)+1e-4),-1,1);hue[m]=.5+.34*f(warm[m]);li[m]=.5+.26*f(lum[m])
    hue=np.clip(hue+rng.normal(0,.07,n),0,1);li=np.clip(li+rng.normal(0,.05,n),0,1);shade=np.where(wald,np.clip(1.15-.55*forst,.5,1),1.)
    L=[dict(k=k,x=x,z=z,sy=sy,sx=sxz,yaw=rng.uniform(0,6.283,n),hue=hue,li=li,sh=shade,b=np.zeros(n,bool))]
    nf=len(Fb);kf=np.array([q['art'] for q in Fb],object);syf=np.array([q['h']/K[q['art']]['h'] for q in Fb]);L.append(dict(k=kf,x=FX[:,0],z=FX[:,1],sy=syf,sx=np.array([q['r']/K[q['art']]['w'] for q in Fb]),yaw=np.arange(nf)*2.1,hue=np.full(nf,.45),li=np.full(nf,.48),sh=np.ones(nf),b=np.zeros(nf,bool)))
    # 4) Hecken und Buesche aus dem Bewuchsraster in Ortsnaehe
    kr=np.zeros((H,W),np.uint8)
    for a,b_,q in zip(x,z,mw*sxz):cv2.circle(kr,(int(a+W/2),int(b_+H/2)),max(1,int(round(q*.8))),1,-1)
    L.append(hecken(D,K,rng,kr));L.append(gebuesch(D,K,rng));u=unterholz(D,K,rng,x,z,h);bo=bodenholz(D,K,rng,x,z);L.append(bo)
    # Holzpolter und Totholz freistellen
    for art,R in(('polter',5.6),('totholz',1.5)):
        q=bo['k']==art
        if q.any():m=cKDTree(np.c_[bo['x'],bo['z']][q]).query(np.c_[u['x'],u['z']])[0]>R;u={a:v[m] for a,v in u.items()}
    L.append(u)
    A={q:np.concatenate([np.asarray(p[q]) for p in L]) for q in L[0]};A['b'][:n]=busch;fm=freiflaeche(A['x'].astype(float),A['z'].astype(float),.5)|(np.abs(A['x'].astype(float))>W/2);print('auf Freiflaechen entfernt',int(fm.sum()));A={q:v[~fm] for q,v in A.items()}
    # FESTE REGEL (tools/freiflaechen.py): kein Stamm in der Fahrspur, .5 m Rand
    import freiflaechen;r=np.array([META[K[q]['i']]['r'] for q in A['k']],float)*A['sy'].astype(float);fest=(r>.05)&(~A['b']|(A['k']=='stumpf'));ab=freiflaechen.Fahrspur().abstand(shapely.points(A['x'].astype(float),A['z'].astype(float)),1.6)
    r=np.maximum(r,.07)
    # Grosse Ortsbaeume zu dicht an der Spur: erst wegruecken (hoechstens 1,6 m), nur wenn das nicht reicht weglassen
    ha=nd.gaussian_filter(D['hart'],1.);gz,gx=np.gradient(ha);FS=freiflaechen.Fahrspur();i=np.nonzero(fest&(ab<r+.5)&(A['sy'].astype(float)*np.array([K[q]['h'] for q in A['k']])>5))[0];A['x'],A['z']=A['x'].astype(float),A['z'].astype(float)
    for st in(.4,.8,1.2,1.6):
        if not len(i):break
        a,b_=bil(gx,A['x'][i],A['z'][i]),bil(gz,A['x'][i],A['z'][i]);l=np.hypot(a,b_)+1e-6;xn,zn=A['x'][i]+a/l*st,A['z'][i]+b_/l*st;d=FS.abstand(shapely.points(xn,zn),1.6);g=(d>=r[i]+.5)&(bil(D['haus'],xn,zn)>.9);A['x'][i[g]],A['z'][i[g]],ab[i[g]]=xn[g],zn[g],d[g];i=i[~g]
    fm=fest&(ab<r+.5);print('Staemme in der Fahrspur entfernt',int(fm.sum()),'davon auf der Fahrbahn',int((fest&(ab<=r)).sum()));A={q:v[~fm] for q,v in A.items()};A['r0']=np.array([META[K[q]['i']]['r'] for q in A['k']],float)*A['sy'].astype(float);A=fahrbahn_frei(A,K,D);A=buesche_frei(kronen_frei(ortsform(A,K,D),K,D),K,D)
    q=gebuesch(D,K,rng,True);q|={k_:np.zeros(len(q['x'])) for k_ in('licht','heb','fd','ri','r0')}
    if len(q['x']):A={k_:np.concatenate([v,q[k_].astype(v.dtype)]) for k_,v in A.items()}
    for q in Fb:      # Bekannte Ortsbaeume duerfen nicht still verschwinden
        if np.hypot(A['x'].astype(float)-q['x'],A['z'].astype(float)-q['z']).min()>1.7:print('ACHTUNG: Ortsbaum fehlt (Fahrspur oder Freiflaeche):',q['x'],q['z'],q['art'])
    schreiben(A,META,K,D)
def fahrbahn_frei(A,K,D):
    """FESTE REGEL: Hecken und Buesche stehen nie auf der Fahrbahn (die belegten Linien sind bis 1,5 m ungenau, die Strassenbreite kommt aus der Klasse): bis 1,8 m neben den Rand ruecken, sonst weglassen"""
    CL=pickle.load(open(S+'/boden/net.pkl','rb'))['CL'];x,z=A['x'].astype(float),A['z'].astype(float);he=np.array(['hecke' in q for q in A['k']]);w=np.where(he,.45,.38*np.array([K[q]['w'] for q in A['k']]))*A['sx'].astype(float);P=shapely.points(x,z)
    i=shapely.STRtree(P).query(CL,predicate='dwithin',distance=1.2);i=i[(he|A['b'].astype(bool))[i]];d=shapely.distance(P[i],CL);r=CL.boundary;weg=np.zeros(len(x),bool);n=0;x2,z2=x.copy(),z.copy()
    for j,e in zip(i,d):
        if e>=w[j]:continue
        q=r.interpolate(r.project(P[j]));v=np.array([x[j]-q.x,z[j]-q.y]);l=np.hypot(*v);v=v/l if l>.02 else np.array([1.,0.]);v=-v if e<=0 else v;t=np.array([q.x,q.y])+v*(w[j]+.1);o=l+w[j]+.1 if e<=0 else w[j]+.1-l
        if o<=1.8 and CL.distance(shapely.Point(t))>=w[j]*.9 and bil(D['haus'],t[:1],t[1:])[0]>.25:x2[j],z2[j]=t;n+=1
        else:weg[j]=True
    print('Hecken und Buesche von der Fahrbahn: gerueckt',n,'weggelassen',int(weg.sum()));A['x']=x2.astype(A['x'].dtype);A['z']=z2.astype(A['z'].dtype);return {q:v[~weg] for q,v in A.items()}
LAUB=('linde','ahorn','buche','eiche','birke','apfel','kirsch','jung')
ORTSFORM=('linde_o','ahorn_o','linde_b','ahorn_s')      # rund bis eifoermig, rund, breit und rund, schmal (blender/baeume.py ortsbaum())
def ortsform(A,K,D):
    """Linden und Ahorne im Ort bekommen die Form, die zu ihrem gemessenen Verhaeltnis Breite zu Hoehe passt, statt ein Modell in die Breite zu ziehen (frueher bis 1,59-fach: Schirmkronen) oder schmal zu druecken (bis 0,46-fach).
    Standort, Hoehe und Stammdicke (Kollision, A['r0']) bleiben. Breiter als hoch wird keine Krone: Wo das Oberflaechenmodell mehr zeigt, stehen dort zwei Baeume beisammen"""
    k=A['k'].astype(object);x,z=A['x'].astype(float),A['z'].astype(float);h=np.array([K[q]['h'] for q in k])*A['sy'].astype(float);m=np.isin(k.astype(str),['linde_g','linde_m','ahorn_g','ahorn_m'])&(bil(D['forst'],x,z)<np.where(bil(D['ort'],x,z)>.5,.60,.30))&(bil(cv2.dilate(D['ort'].astype(np.float32),np.ones((61,61),np.uint8)),x,z)>.22)&(h<14.5)
    R=np.array([K[q]['w'] for q in k])*A['sx'].astype(float);q=np.clip(R/h,.31,.53);ah=np.char.startswith(k.astype(str),'ahorn');f=np.where(q<.37,'ahorn_s',np.where(q>.485,'linde_b',np.where(ah,'ahorn_o','linde_o')));i=np.nonzero(m)[0];form={a:K[a]['b']/K[a]['h'] for a in ORTSFORM}
    s=np.clip(q[i]/np.array([form[a] for a in f[i]]),.80,1.18);A['sy']=A['sy'].astype(float);A['sx']=A['sx'].astype(float);A['sy'][i]=h[i]/np.array([K[a]['h'] for a in f[i]]);v=A['sx'][i]/(h[i]/np.array([K[a]['h'] for a in k[i]]));A['sx'][i]=A['sy'][i]*s;k[i]=f[i];A['k']=k
    A['hue']=A['hue'].astype(float);A['li']=A['li'].astype(float);A['hue'][i]-=.12;A['li'][i]-=.14      # Laub im Ort ist auf allen Fotos dunkler und satter gruen als die Wiesenbaeume
    print('Ortsform fuer',len(i),'Baeume; Streckung breit gegen hoch vorher %.2f bis %.2f, jetzt %.2f bis %.2f'%(v.min(),v.max(),s.min(),s.max()),{a:int((f[i]==a).sum()) for a in ORTSFORM});return A
def richtung(F,x,z):
    """Richtung zur Kante eines Abstandsfelds (dorthin, wo der Abstand kleiner wird), in Sechzehnteln: 0 = Osten (+x), 4 = Sueden (+z)"""
    g=nd.gaussian_filter(F,1.2);gz,gx=np.gradient(g);return np.round(np.arctan2(-bil(gz,x,z),-bil(gx,x,z))/(math.pi/8)).astype(int)%16
def kronen_frei(A,K,D):
    """Wie in echt: ueber der Fahrbahn haengt unter 4,2 m kein Ast, ueber Gehweg und Platz keiner unter 2,6 m. Die Krone bleibt dabei rund: Angehoben wird nur, was wirklich ueber die Fahrbahn haengt, nur auf dieser Seite
    und nur um das fehlende Stueck (frueher rundum und ab Boden gerechnet: flache Schirme auf kahlen Aesten). Ergebnis je Baum fuer shaders/veg_baum.gdshader und veg_fern.gdshader: licht (dm), heb (dm), fd (halbe Meter bis zur
    Fahrbahn, 0 = rundum), ri (Richtung). Buesche und tief beastete Fichten ruecken weg oder werden schmaler; was dann nur noch ein Rest waere, faellt weg"""
    k=A['k'];n=len(k);x,z=A['x'].astype(float).copy(),A['z'].astype(float).copy();sx,sy=A['sx'].astype(float).copy(),A['sy'].astype(float).copy();h=np.array([K[q]['h'] for q in k])*sy
    PR=np.array([K[q]['prof'] for q in k]);laub=np.array([q.startswith(LAUB) for q in k]);he=np.array(['hecke' in q for q in k]);bu=np.array([q[:4]=='busc' for q in k]);na=np.array([q.startswith(('fichte','laerche','kiefer')) for q in k])
    def unter(m):      # groesster Halbmesser des Laubs unterhalb von m Metern
        o=np.zeros(n)
        for i in range(16):o=np.maximum(o,np.where(i*.5*sy<m,PR[:,i],0))
        return o*sx
    df,dw=bil(D['fahr'],x,z),bil(D['hart'],x,z);platz=dw<.3;kb=(PR>.35*PR.max(1,keepdims=True)).argmax(1)*.5*sy      # kb: hier beginnt die Krone
    c4,c2=laub&(unter(4.2)>df+.2),laub&((unter(2.6)>dw+.1)|platz);c=np.where(c4,np.minimum(4.2,np.where(h>6,.47,.40)*h),np.where(c2,np.minimum(2.6,.40*h),0.));heb=np.where(c>0,np.minimum(c-kb,(.95*h-kb)/3),0.);heb=np.where(heb<.15,0.,heb)
    fd=np.where(c4,np.clip(np.round(df*2),1,15),np.where(platz,0,np.clip(np.round(dw*2),1,15)));ri=np.where(c4,richtung(D['fahr'],x,z),richtung(D['hart'],x,z))
    # Kleine Baeume koennen nicht hoch genug aufgeastet werden: Krone schmaler
    q=laub&(c>0)&(c<np.where(c4,3.4,2.2));gr=np.maximum(np.where(c4,df+.35,99.),.9);u=unter(4.2);f=np.where(q&(u>gr),np.clip(gr/np.maximum(u,.1),.55,1.),1.);sx*=f
    # Buesche und Nadelbaeume: erst bis 1,6 m wegruecken, dann schmaler
    m=(bu|na)&(bil(D['forst'],x,z)<.6);r=unter(3.);e=m&(r>dw+.05);x1,z1,_=raus(x[e],z[e],D['hart'],0.,.1);g=nd.gaussian_filter(D['hart'],1.);gz,gx=np.gradient(g);a,b=bil(gx,x1,z1),bil(gz,x1,z1);l=np.hypot(a,b)+1e-6;st=np.clip(r[e]-dw[e],0,1.6);xn,zn=x1+a/l*st,z1+b/l*st
    gut=(bil(D['haus'],xn,zn)>np.where(na[e],1.6,.9))&(bil(D['hart'],xn,zn)>dw[e]);i=np.nonzero(e)[0];x[i[gut]],z[i[gut]]=xn[gut],zn[gut];dw=bil(D['hart'],x,z);f=np.where(m,np.clip((dw+.05)/np.maximum(r,.1),.05,1.),1.);sx*=f;sy=np.where(bu,sy*np.sqrt(np.maximum(f,.3)),sy)
    weg=(bu&(f<.34))|(na&(f<.42));print('Kronen: ueber Fahrbahn aufgeastet',int((c4&(c>0)).sum()),'ueber Gehweg',int((c2&~c4&(c>0)).sum()),'| Buesche und Nadelbaeume gerueckt',int(gut.sum()),'schmaler',int((f<.98).sum()),'weg',int(weg.sum()))
    A['x'],A['z'],A['sx'],A['sy']=x.astype(A['x'].dtype),z.astype(A['z'].dtype),sx,sy;A['heb']=np.round(heb*10);A['licht']=np.where(A['heb']>0,np.round((kb+heb)*10),0);A['fd']=np.where(A['heb']>0,fd,0);A['ri']=np.where(A['heb']>0,ri,0);return {q:v[~weg] for q,v in A.items()}
def buesche_frei(A,K,D):
    """FESTE REGEL: kein Busch ragt ueber Bordstein und Gehweg oder waechst durch eine Mauer. kronen_frei rechnet im 1-m-Raster, hier die genauen Raender aus boden/net.pkl und die Mauern aus
    daten/ausstattung.json: wegruecken (hoechstens 1,6 m), sonst schmaler, und was dann nur noch ein Rest waere, faellt weg"""
    net=pickle.load(open(S+'/boden/net.pkl','rb'));G=shapely.unary_union([net['CL'],net['SW']]);M=shapely.union_all([shapely.LineString(q[2]) for q in json.load(open(R+'/daten/ausstattung.json'))['linien'] if q[0].startswith('mauer') and 'hecke' not in q[0]])
    k=A['k'];x,z=A['x'].astype(float).copy(),A['z'].astype(float).copy();sx,sy=A['sx'].astype(float).copy(),A['sy'].astype(float).copy();bu=np.nonzero([q[:4]=='busc' for q in k])[0];PR=np.array([K[q]['prof'] for q in k[bu]]);r=np.zeros(len(bu))
    for i in range(16):r=np.maximum(r,np.where(i*.5*sy[bu]<2.6,PR[:,i],0))
    r*=sx[bu];n=[0,0,0];weg=np.zeros(len(k),bool);shapely.prepare(G)
    for F_,rand,dick in((G,G.boundary,0.),(M,M,.18)):
        P=shapely.points(x[bu],z[bu]);T=shapely.STRtree(P);j=np.unique(T.query(F_,predicate='dwithin',distance=float(r.max())+dick));j=j[shapely.distance(P[j],F_)<r[j]+dick-.05]
        for i in j:
            b=bu[i];p=P[i];q=shapely.Point(shapely.shortest_line(rand,p).coords[0]);v=np.array([p.x-q.x,p.y-q.y]);l=float(np.hypot(*v));innen=dick==0. and G.contains(p);v=v/l if l>.02 else np.array([1.,0.]);t=np.array([q.x,q.y])+v*(r[i]+dick)*(-1 if innen else 1)
            if np.hypot(t[0]-p.x,t[1]-p.y)<=1.6 and G.distance(shapely.Point(t))>=r[i]-.1 and M.distance(shapely.Point(t))>=r[i]+.08 and bil(D['haus'],t[:1],t[1:])[0]>.6:x[b],z[b]=t;n[0]+=1;continue
            g=0. if innen else min((l-dick)/max(r[i],.1),1.)
            if g<.5:weg[b]=True;n[2]+=1
            else:sx[b]*=g;sy[b]*=g**.5;r[i]*=g;n[1]+=1
    print('Buesche von Gehweg, Bord und Mauer: gerueckt',n[0],'schmaler',n[1],'weg',n[2]);A['x'],A['z'],A['sx'],A['sy']=x.astype(A['x'].dtype),z.astype(A['z'].dtype),sx,sy;return {q:v[~weg] for q,v in A.items()}
def neben_linien(D,x,z,ab=1.1):
    """kein Stamm in einer belegten Mauer, einem Zaun oder einer Hecke: auf derselben Seite danebenruecken, bei Gleichstand weg von der Fahrbahn"""
    G=[shapely.LineString(q[2]) for q in json.load(open(R+'/daten/ausstattung.json'))['linien']];P=shapely.points(x,z);i,k=shapely.STRtree(G).query(P,predicate='dwithin',distance=.9);x,z=x.copy(),z.copy();n=0
    for i,k in zip(i,k):
        q=shapely.Point(x[i],z[i]);l=G[k];u=l.project(q);a,b,c=[l.interpolate(min(max(v,0.),l.length)) for v in(u-.3,u+.3,u)];t=np.array([b.x-a.x,b.y-a.y]);t/=max(np.hypot(*t),1e-6);r=np.array([-t[1],t[0]]);s=(x[i]-c.x)*r[0]+(z[i]-c.y)*r[1]
        if abs(s)>=.9:continue
        for v in((1,-1) if s>0 else (-1,1)) if abs(s)>.15 else sorted((1,-1),key=lambda v:-float(bil(D['hart'],np.array([c.x+r[0]*v*1.5]),np.array([c.y+r[1]*v*1.5]))[0])):
            e=np.array([c.x,c.y])+r*v*ab
            if bil(D['fahr'],e[:1],e[1:])[0]>.4 and bil(D['haus'],e[:1],e[1:])[0]>.6:x[i],z[i]=e;n+=1;break
    print('Staemme neben Mauer, Zaun oder Hecke gerueckt',n);return x,z
def kronensaum(D):return (cv2.dilate((D['chm']>3.4).astype(np.uint8),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(7,7)))>0)&(D['forst']<.45)
def hecken(D,K,rng,krone=None):
    b=gzip.open(S+'/old/public/data/bushes.bin.gz').read();m=len(b)//5;x=np.frombuffer(b,'<u2',m)/20.-W/2;z=np.frombuffer(b,'<u2',m,2*m)/16.-H/2;h=np.frombuffer(b,'u1',m,4*m)/50.;x,z=x.copy(),z.copy()
    if krone is not None:      # niedriges Gartengruen, das in der Buschliste fehlt (0,8-2,6 m hoch, gruen im Luftbild)
        l=cv2.GaussianBlur(D['luft'].astype(np.float32)/255,(0,0),.8);ex=(2*l[...,1]-l[...,0]-l[...,2])/(l.sum(2)+.02);cv=krone.copy()
        for a,c in zip(x,z):cv2.circle(cv,(int(a+W/2),int(c+H/2)),1,1,-1)
        q=(D['ort']>.12)&(D['haus']>.9)&(D['hart']>.3)&(D['chm']>.8)&(D['chm']<=2.6)&(ex>.035)&(cv==0);q&=nd.uniform_filter(q.astype(np.float32),3)>.40;q&=~kronensaum(D);ys,xs=np.nonzero(q);print('zusaetzliche Heckenpunkte',len(xs));x,z,h=np.r_[x,xs+.5-W/2],np.r_[z,ys+.5-H/2],np.r_[h,D['chm'][ys,xs]]
        # Was am Rand einer Baumkrone nur 1 bis 2 m hoch gemessen ist, ist die Krone selbst und kein Busch. Was auf Belag steht, ist ein Auto, ein Schild oder ein Kuebel
        ks=kronensaum(D);g=~at(ks,x,z)&(bil(D['hart'],x,z)>-.35);print('Buesche unter Baumkronen und auf Belag weggelassen',int((~g).sum()),'von',len(g));x,z,h=x[g],z[g],h[g]
        m=len(x)
    T=cKDTree(np.c_[x,z]);P=np.c_[x,z]
    # Richtung aus Nachbarpunkten (Hauptachse), auf die Mittellinie ziehen
    nb=T.query_ball_point(P,2.7);ang=np.zeros(m);lin=np.zeros(m);cx,cz=x.copy(),z.copy();hh=h.copy()
    for i,q in enumerate(nb):
        if len(q)<4:continue
        Q=P[q];c=Q.mean(0);w,v=np.linalg.eigh(np.cov((Q-c).T));ang[i]=math.atan2(v[1,1],v[0,1]);lin[i]=1-w[0]/max(w[1],1e-6);d=v[:,1];t=(P[i]-c)@d;p=c+d*t;cx[i],cz[i]=p;hh[i]=np.percentile(h[q],70)
    hedge=np.zeros(m,bool);o=np.argsort(-lin*hedge-.001*hh);dead=np.zeros(m,bool);keep=[];C=np.c_[cx,cz];TC=cKDTree(C)
    for i in o:
        if dead[i]:continue
        keep.append(i);r=max(2.3,min(3.2,hh[i]*1.5)) if lin[i]>.74 and hh[i]<2.7 else max(1.5,min(2.4,hh[i]))      # gemessenes Gruen in Reihe ist noch keine Hecke: lockere Straeucher
        for j in TC.query_ball_point(C[i],r):dead[j]=True
    i=np.array(keep);x,z,h,a,hd=cx[i],cz[i],hh[i],ang[i],hedge[i];x,z,o1=raus(x,z,D['hart'],.45,2.2);x,z,o2=raus(x,z,D['haus'],.55,1.8);ok=o1&o2&(bil(D['hart'],x,z)>.2);x,z,h,a,hd=[q[ok] for q in(x,z,h,a,hd)];n=len(x)
    # Heckenart je Grundstueck (Rauschzellen), Buesche gemischt
    v=vnoise(np.round(x/11)*11,np.round(z/11)*11,3.7,21);u=rng.random(n);k=np.where(hd,np.where(v<.40,'hecke_thuja',np.where(v<.70,'hecke_liguster','hecke_hain')),np.where(u<.40,'busch_rund',np.where(u<.72,'busch_wild','busch_hasel'))).astype(object)
    k=np.where(~hd&(h>1.9),'busch_hasel',k);mh=np.array([K[q]['h'] for q in k]);sy=np.clip(np.maximum(h,.7)/mh,.45,1.15);sx=np.where(hd,1.,np.clip(sy*rng.uniform(.85,1.15,n),.45,1.05))      # nicht groesser als gebaut, sonst werden aus Blaettern Teller
    # Hecken leben: Hoehe und Breite schwanken entlang der Hecke, einzelne Stuecke fehlen oder sind niedriger, trockene Stellen, neue Triebe
    w1=vnoise(x,z,2.6,61)-.5;w2=vnoise(x,z,9.,62)-.5;sy=np.where(hd,np.clip(sy*(1+.30*w1+.16*w2+rng.normal(0,.035,n)),.42,1.6),sy);sx=np.where(hd,np.clip(1+.34*w2+rng.normal(0,.07,n),.82,1.22),sx);lk=rng.random(n);weg=hd&(lk<.022);kl=hd&(lk>=.022)&(lk<.06);sy=np.where(kl,sy*rng.uniform(.58,.80,n),sy)
    fd=np.where(hd,.55*w1+.35*w2,0.)+np.where(hd&(vnoise(x,z,3.1,63)>.80),.30,0.);fh=np.where(hd,-.35*np.abs(w1),0.)
    # Buesche stehen nicht auf dem Gehweg: vom Rand wegruecken und so breit lassen, wie Platz ist
    x2,z2,_=raus(x,z,D['hart'],1.15,1.6);m=~hd&(bil(D['haus'],x2,z2)>.9);x=np.where(m,x2,x);z=np.where(m,z2,z)
    pl=np.clip((bil(D['hart'],x,z)+.30)/(.80*np.array([K[q]['w'] for q in k])),.40,9.);sy=np.where(hd,sy,np.minimum(sy,np.maximum(.45,sy*np.sqrt(np.minimum(1.,pl/sx)))));sx=np.where(hd,sx,np.minimum(sx,pl))
    x,z,h,a,hd,v,u,k,sy,sx,fd,fh=[q[~weg] for q in(x,z,h,a,hd,v,u,k,sy,sx,fd,fh)]
    # echte Hecken und Strauchreihen: nur Abschnitte aus daten/ausstattung.json, Lage und Hoehe gemessen oder vom Foto
    # daten/baeume_fest.json: 'busch_weg' = hier zeigt Foto oder Luftbild keinen Busch, 'gebuesch' = dichte Flaechen (setzt gebuesch())
    q=np.ones(len(x),bool)
    for a_,c_,e_ in json.load(open(FEST)).get('busch_weg',[]):q&=np.hypot(x-a_,z-c_)>e_
    GB=[shapely.Polygon(g['flaeche']).buffer(.6) for g in json.load(open(FEST)).get('gebuesch',[])]
    if GB:q&=~shapely.contains_xy(shapely.union_all(GB),x,z)
    x,z,h,a,hd,v,u,k,sy,sx,fd,fh=[w[q] for w in(x,z,h,a,hd,v,u,k,sy,sx,fd,fh)]
    E=beleghecken(D,K,rng);d,_=cKDTree(np.c_[E['x'],E['z']]).query(np.c_[x,z]);q=d>1.7;x,z,h,a,hd,v,u,k,sy,sx,fd,fh=[w[q] for w in(x,z,h,a,hd,v,u,k,sy,sx,fd,fh)];n=len(x);print('Buesche',n,'Hecken und Strauchreihen mit Beleg',len(E['x']))
    B=dict(k=k,x=x,z=z,sy=sy,sx=sx,yaw=np.where(hd,-a+math.pi*(u>.5)+rng.normal(0,.05,n),rng.uniform(0,6.283,n)),hue=np.clip(.5+rng.normal(0,.13,n)+(v-.5)*.2+fd,0,1),li=np.clip(.5+rng.normal(0,.10,n)+fh,0,1),sh=np.ones(n),b=np.ones(n,bool))
    return {q:np.concatenate([B[q],E[q]]) for q in B}
def beleghecken(D,K,rng):
    """Heckenstuecke (2,3 m, alle 1,75 m) genau auf den belegten Linien, Hoehe laut Liste; 'strauchreihe' = einzelne Straeucher in Reihe"""
    A=json.load(open(R+'/daten/ausstattung.json'))['linien'];O=[]
    for nr,(art,h,P) in enumerate(A):
        P=np.array(P,float);hecke='hecke' in art
        if not hecke and art!='strauchreihe':continue
        h=h or 1.5;typ=('hecke_thuja','hecke_liguster','hecke_hain')[2 if h>2. else 1 if h<1.3 else nr%2]      # Art unbekannt: hohe Hecken laubig, niedrige Liguster
        if '+' in art:                                             # hinter dem Zaun oder der Mauer: 0,45 m auf die Grundstuecksseite (weg von der Fahrbahn)
            d=np.gradient(P,axis=0);d/=np.hypot(*d.T)[:,None];nn=np.c_[-d[:,1],d[:,0]]*.45;m0,m1=[float(bil(D['hart'],(P+s*nn)[:,0],(P+s*nn)[:,1]).mean()) for s in(1,-1)];P=P+(nn if m0>=m1 else -nn)
        for p,q in zip(P,P[1:]):
            l=np.hypot(*(q-p))
            if l<.3:continue
            sp=1.75 if hecke else 1.9;c=max(1,int(round(l/sp)));w=math.atan2(q[1]-p[1],q[0]-p[0])
            for i in range(c):
                e=p+(q-p)*(i+.5)/c
                if hecke:sx=l/c/1.75;O.append((typ,*e,np.clip(h/K[typ]['h'],.4,1.7)*rng.uniform(.96,1.04),np.clip(sx,.75,1.15),-w+math.pi*(i%2)))
                else:t=('busch_hasel','busch_wild','busch_rund')[int(rng.integers(3))];s=np.clip(h/K[t]['h'],.4,1.5)*rng.uniform(.85,1.1);e=e+rng.uniform(-.2,.2,2);O.append((t,*e,s,s*rng.uniform(.95,1.2),rng.uniform(0,6.283)))
    n=len(O);f=lambda i:np.array([o[i] for o in O],float);return dict(k=np.array([o[0] for o in O],object),x=f(1),z=f(2),sy=f(3),sx=f(4),yaw=f(5),hue=np.clip(.5+rng.normal(0,.07,n),0,1),li=np.clip(.5+rng.normal(0,.06,n),0,1),sh=np.ones(n),b=np.ones(n,bool))
def gebuesch(D,K,rng,insel=False):
    """Dichte Strauchflaechen, die Foto oder Luftbild zeigen (daten/baeume_fest.json 'gebuesch'): versetztes Raster, nie auf Belag oder im Haus.
    'insel' = Beete zwischen Fahrbahnen und Stellplaetzen, die das 1-m-Belagraster nicht kennt: dort gilt nur der genaue Fahrbahnrand (0,8 m Abstand)"""
    O=[];CL=pickle.load(open(S+'/boden/net.pkl','rb'))['CL'] if insel else None
    for g in json.load(open(FEST)).get('gebuesch',[]):
        if bool(g.get('insel'))!=insel:continue
        G=shapely.Polygon(g['flaeche']).buffer(0);x0,z0,x1,z1=G.bounds;sp=g['abstand'];h0,h1=g['h'];n=0
        for j,z in enumerate(np.arange(z0,z1+sp,sp*.87)):
            for x in np.arange(x0+(j%2)*sp*.5,x1+sp,sp):
                e=np.array([x,z])+rng.uniform(-.22,.22,2)*sp
                if not shapely.contains_xy(G,*e) or bil(D['haus'],e[:1],e[1:])[0]<.6 or (CL.distance(shapely.Point(e))<.8 if insel else bil(D['hart'],e[:1],e[1:])[0]<.35):continue
                t=g['art'][int(rng.integers(len(g['art'])))];h=rng.uniform(h0,h1);sy=np.clip(h/K[t]['h'],.4,1.5);sx=np.clip(max(sy*rng.uniform(.95,1.15),1.25*sp/K[t]['w']),.4,1.35);O.append((t,*e,sy,sx,rng.uniform(0,6.283)));n+=1
        print('Gebuesch',g['beleg'][:44],n)
    n=len(O);f=lambda i:np.array([o[i] for o in O],float);return dict(k=np.array([o[0] for o in O],object),x=f(1),z=f(2),sy=f(3),sx=f(4),yaw=f(5),hue=np.clip(.5+rng.normal(0,.10,n),0,1),li=np.clip(.46+rng.normal(0,.08,n),0,1),sh=np.full(n,.94),b=np.ones(n,bool))
def unterholz(D,K,rng,tx,tz,th):
    """Waldmantel (dichtes Gebuesch am Rand) und lockerer Unterwuchs im Inneren"""
    w=D['wald']>.5;w=nd.binary_opening(w,structure=np.ones((3,3)),iterations=8);di=cv2.distanceTransform(w.astype(np.uint8),cv2.DIST_L2,5);do=cv2.distanceTransform((~w).astype(np.uint8),cv2.DIST_L2,5);P=[]
    for sp,cond,wt in((2.6,(di>0)&(di<5.5)|(do>0)&(do<1.6),1.),(5.6,(di>=5.5),0.)):
        gx,gz=np.meshgrid(np.arange(-W/2+sp,W/2-sp,sp),np.arange(-H/2+sp,H/2-sp,sp));x=(gx+rng.uniform(-.42,.42,gx.shape)*sp).ravel();z=(gz+rng.uniform(-.42,.42,gz.shape)*sp).ravel();m=at(cond,x,z);x,z=x[m],z[m]
        d=vnoise(x,z,9,31)*.6+vnoise(x,z,31,32)*.5;m=rng.random(len(x))<(np.clip(d*1.5,.25,.95) if wt else np.clip((d-.42)*3.,0,.9));P.append(np.c_[x[m],z[m],np.full(m.sum(),wt)])
    # Farnnester entlang der Waldwege und Raender
    sp=1.35;nahw=(di>3)&(D['hart']<30)&(D['hart']>1.);gx,gz=np.meshgrid(np.arange(-W/2+sp,W/2-sp,sp),np.arange(-H/2+sp,H/2-sp,sp));x=(gx+rng.uniform(-.45,.45,gx.shape)*sp).ravel();z=(gz+rng.uniform(-.45,.45,gz.shape)*sp).ravel();m=at(nahw,x,z);x,z=x[m],z[m];d=vnoise(x,z,21,41)*.65+vnoise(x,z,6,42)*.35;m=rng.random(len(x))<np.clip((d-.46)*5,0,.85);P.append(np.c_[x[m],z[m],np.full(m.sum(),-1.)])
    P=np.concatenate(P);x,z,e=P[:,0],P[:,1],P[:,2];ok=(bil(D['hart'],x,z)>1.5)&(bil(D['haus'],x,z)>2.5)&(at(D['sport'],x,z)==0);d,_=cKDTree(np.c_[tx,tz]).query(np.c_[x,z]);ok&=d>.9;x,z,e=x[ok],z[ok],e[ok];n=len(x);u=rng.random(n);nz_=vnoise(x,z,25,33)
    k=np.where(e>0,np.where(u<.40,'busch_hasel',np.where(u<.82,'busch_wild','jung')),np.where(u<.30,'jung',np.where(u<.40+.3*nz_,'busch_wild',np.where(nz_>.55,'fichte_3','busch_hasel')))).astype(object);k=np.where(e<0,'farn',k);sy=rng.uniform(.6,1.25,n);sy=np.where(k=='fichte_3',rng.uniform(.18,.5,n),sy);print('Waldrand',int((e>0).sum()),'Unterwuchs',int((e==0).sum()),'Farn',int((e<0).sum()))
    return dict(k=k,x=x,z=z,sy=sy,sx=sy*rng.uniform(.9,1.3,n),yaw=rng.uniform(0,6.283,n),hue=np.clip(.45+rng.normal(0,.12,n),0,1),li=np.clip(.48+rng.normal(0,.1,n),0,1),sh=np.where(e>0,.9,.62),b=np.ones(n,bool))
def bodenholz(D,K,rng,tx,tz):
    """Baumstuempfe, liegendes Totholz (nur im Wald) und Holzpolter an Forstwegen; Klotz-Liste fuer die Kollision"""
    w=(D['forst']>.75)&(D['hart']>1.6)&(D['haus']>10);T=cKDTree(np.c_[tx,tz]);ys,xs=np.nonzero(w);O=[];KL=[];gz,gx=np.gradient(nd.gaussian_filter(D['hoehe'],1.5));sl=np.hypot(gx,gz)
    def streu(n,ab,nah):
        i=rng.permutation(len(xs))[:n*30];p=np.c_[xs[i]+rng.random(len(i))-W/2,ys[i]+rng.random(len(i))-H/2];p=p[at(D['hart'],p[:,0],p[:,1])<nah*(1+3*rng.random(len(p))**3)];p=p[T.query(p)[0]>ab][:n];return p
    for q in streu(2600,.9,18):O.append(('stumpf',*q,rng.uniform(.7,1.3),rng.uniform(0,6.28)))
    for q in streu(1000,1.0,30):
        a=rng.uniform(0,6.28);s_=rng.uniform(.65,1.15);d=np.array([math.cos(a),-math.sin(a)]);t=np.linspace(-3.3,3.3,7)*s_;P=q+d*t[:,None]
        if (bil(D['hart'],P[:,0],P[:,1])<1.3).any() or T.query(P)[0].min()<.42:continue
        y=bil(D['hoehe'],P[:,0],P[:,1])
        if np.abs(y-np.interp(t,[t[0],t[-1]],[y[0],y[-1]])).max()>.35 or abs(y[-1]-y[0])>1.6:continue
        O.append(('totholz',*q,s_,a));KL.append([q[0],y.mean()+.16*s_,q[1],a,6.4*s_,.36*s_,.34*s_])
    m=jload('map.json');N=np.array(m['nodes']);last=[]
    for r in m['roads']:
        if r.get('k')!='track' or r['w']<2.4:continue
        P=N[r['p']]
        for a_,b_ in zip(P[:-1],P[1:]):
            L=np.hypot(*(b_-a_));d=(b_-a_)/max(L,1e-6)
            if L<14:continue
            for t in np.arange(7,L-6,5.):
                for s_ in(1,-1):
                    n=np.array([-d[1],d[0]])*s_;q=a_+d*t+n*(r['w']/2+2.45)
                    if abs(q[0])>1500 or abs(q[1])>2010 or at(D['forst'],q[:1],q[1:])[0]<.6 or any(np.hypot(*(q-v))<260 for v in last):continue
                    e=np.array([[q+d*u+n*v] for u in(-2.6,0,2.6) for v in(-1.9,0,1.9)])[:,0]
                    if T.query(e)[0].min()<1.1 or bil(D['hart'],e[:,0],e[:,1]).min()<.3 or np.ptp(bil(D['hoehe'],e[:,0],e[:,1]))>.7:continue
                    an=-math.atan2(d[1],d[0]);O.append(('polter',*q,1.,an));last.append(q);KL.append([q[0],float(bil(D['hoehe'],q[:1],q[1:])[0])+.75,q[1],an,5.1,1.6,3.3]);break
    n=len(O);k=np.array([o[0] for o in O],object);s_=np.array([o[3] for o in O],float);x,z=np.array([o[1] for o in O],float),np.array([o[2] for o in O],float);print('Stubben',int((k=='stumpf').sum()),'Totholz',int((k=='totholz').sum()),'Polter',len(last),[v.round().tolist() for v in last[:4]]);np.array(KL,np.float32).tofile(BAKED+'/kloetze.bin')
    return dict(k=k,x=x,z=z,sy=s_,sx=s_,yaw=np.array([o[4] for o in O],float),hue=rng.uniform(.3,.7,n),li=rng.uniform(.3,.65,n),sh=np.full(n,.75),b=np.ones(n,bool))
def schreiben(A,META,K,D):
    """-> nah.bin (Instanzen nach 32-m-Zelle/Art), fern.bin (256-m-Kacheln), nah.json/Indexfelder"""
    n=len(A['x']);ki=np.array([K[q]['i'] for q in A['k']],np.int32);x,z=A['x'],A['z'];y=bil(D['hoehe'],x,z)-.03;c,s_=np.cos(A['yaw']),np.sin(A['yaw']);sx,sy=A['sx'],A['sy']
    # Buesche und Hecken am Hang: auf der Talseite hing der Rand frei in der Luft (bis 0,8 m am Feldweg). Sie sitzen so tief, dass das Laub ringsum bis zum Boden reicht, die Spitze bleibt gleich hoch
    bu=np.nonzero([q[:5] in('busch','hecke') for q in A['k']])[0];px,pz=x[bu].astype(float),z[bu].astype(float);r=.7*np.array([K[q]['w'] for q in A['k'][bu]])*sx[bu];h=np.array([K[q]['h'] for q in A['k'][bu]])*sy[bu]
    e=np.clip(y[bu]-np.min([bil(D['hoehe'],px+r*math.cos(w),pz+r*math.sin(w)) for w in np.arange(8)*math.pi/4],0),0,.45*h);y=np.array(y,float);y[bu]-=e;sy=np.array(sy,float);sy[bu]*=1+e/h;print('Buesche am Hang abgesenkt',int((e>.1).sum()),'hoechstens',round(float(e.max()),2))
    # leichte Schiefstellung, Baeume wachsen lotrecht
    B=np.zeros((n,16),np.float32);B[:,0]=c*sx;B[:,2]=s_*sx;B[:,3]=x;B[:,5]=sy;B[:,7]=y;B[:,8]=-s_*sx;B[:,10]=c*sx;B[:,11]=z;ph=(np.abs(x*.37+z*.71)%1)*.98+A['licht']+64*A['heb'];B[:,12]=np.clip(A['hue'],0,.98)+A['fd'];B[:,13]=np.clip(A['li'],0,.98)+A['ri'];B[:,14]=ph;      # ganze Teile = Strasse freihalten, siehe veg_baum.gdshader
    B[:,15]=A['sh']
    cx=np.clip(((x+W/2)//32).astype(int),0,95);cz=np.clip(((z+H/2)//32).astype(int),0,127);cell=cz*96+cx;o=o0=np.lexsort((ki,cell));B,ki,cell,b=B[o],ki[o],cell[o],A['b'][o];key=cell.astype(np.int64)*64+ki;u,i0,cn=np.unique(key,return_index=True,return_counts=True)
    idx=np.stack([u//64,u%64,i0,cn],1).astype(np.int32);st=np.zeros(96*128+1,np.int32);np.add.at(st,(u//64)+1,1);st=np.cumsum(st).astype(np.int32)
    open(BAKED+'/nah.bin','wb').write(B.tobytes());open(BAKED+'/nah_index.bin','wb').write(st.tobytes()+idx.tobytes())
    # Fernfeld: Basis enthaelt nur Groesse/Drehung; custom = Farbton, Helligkeit, Art, Beschattung
    # Je 64 Stufen fuer heb und licht (beide enden bei 42 dm, siehe kronen_frei). Mit 32 Stufen lief heb ab 32 dm ueber: Die Krone sprang beim Wechsel ins Fernbild, und bei genau 32 dm las der Shader 0 und nahm die Strassendaten als Farbe (gelb und rosa leuchtende Baeume)
    assert max(A['heb'].max(),A['licht'].max(),ki.max())<64,'Fernfeld: heb, licht oder Art passt nicht in 64 Stufen (veg_fern.gdshader, veg_baum.gdshader)'
    F=B.copy();F[:,14]=ki+64*(A['heb'][o]+64*A['licht'][o]);kf=~np.isin(ki,[K[q]['i'] for q in('farn','stumpf','totholz','polter')]);F=F[kf];Bv,b=B,b[kf];B=B[kf];tx=np.clip(((B[:,3]+W/2)//256).astype(int),0,11);tz=np.clip(((B[:,11]+H/2)//256).astype(int),0,15);t=(tz*12+tx)+192*b;o=np.argsort(t,kind='stable');F=F[o];t=t[o];st2=np.searchsorted(t,np.arange(385)).astype(np.int32)
    open(BAKED+'/fern.bin','wb').write(F.tobytes());open(BAKED+'/fern_index.bin','wb').write(st2.tobytes());B=Bv;b=A['b'][np.lexsort((np.array([K[q]['i'] for q in A['k']],np.int32),np.clip(((z+H/2)//32).astype(int),0,127)*96+np.clip(((x+W/2)//32).astype(int),0,95)))]
    # Stammliste fuer Kollision: x,z,Radius je Zelle
    r=A['r0'][o0].astype(np.float32);m=(r>.05)&((~b)|(ki==K['stumpf']['i']));S_=np.c_[B[m,3],B[m,7],B[m,11],np.maximum(r[m],.07)].astype(np.float32);ct=cell[m];q=np.searchsorted(ct,np.arange(96*128+1)).astype(np.int32);open(BAKED+'/staemme.bin','wb').write(q.tobytes()+S_.tobytes())
    import collections;print('Instanzen',n,'Staemme',int(m.sum()),'max je Zelle',int(np.bincount(cell).max()));print(collections.Counter(np.array([q['name'] for q in META])[ki]).most_common());print('MB',round(sum(os.path.getsize(BAKED+'/'+f) for f in os.listdir(BAKED))/1e6,1))


# ---------------------------------------------------------------- Karte: Bewuchsklassen, Hoehe, Feldschlaege
# Klassen: 0 nichts 1 Rasen 2 Wiese 3 Waldboden 4 Weizen reif 5 Gerste reif 6 Raps 7 Mais 8 Stoppel 9 Acker offen 10 Weizen gruen 11 Rain (hohes Gras)
# Jahreszeit: Fruehsommer (Mitte Juni) -> Gerste wird gelb, Weizen noch gruen, Raps in letzter Bluete, Mais kniehoch in Reihen ueber offenem Boden
FRUCHT={4:.92,5:.84,6:1.28,7:.42,8:.16,9:0.,10:.74}
def schlaege(D):
    """Feldschlaege aus dem entschatteten Luftbild: gleichfarbige, zusammenhaengende, rechteckige Flaechen in der freien Flur"""
    t=D['tint'];ct=S+'/boden/tex/ctrl.png';c=cv2.imread(ct,-1) if os.path.exists(ct) else None
    baum=cv2.dilate((cv2.GaussianBlur(D['chm'],(0,0),1.)>1.6).astype(np.uint8),cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(7,7)))
    frei=(D['forst']<.22)&(D['ort']<.12)&(D['hart']>1.1)&(D['haus']>7)&(D['sport']==0)&(baum==0)
    im=cv2.resize(t,(W//2,H//2),interpolation=cv2.INTER_AREA);im=cv2.pyrMeanShiftFiltering(cv2.cvtColor(im,cv2.COLOR_RGB2Lab),7,9,maxLevel=1);fr=cv2.resize(frei.astype(np.uint8),(W//2,H//2),interpolation=cv2.INTER_AREA)>0
    X=im[fr].astype(np.float32);cv2.setRNGSeed(3);_,_,C=cv2.kmeans(X[np.random.default_rng(1).integers(0,len(X),60000)],9,None,(3,30,.3),2,cv2.KMEANS_PP_CENTERS)
    lab=np.full(im.shape[:2],255,np.uint8);d=((X[:,None]-C[None])**2).sum(2);lab[fr]=d.argmin(1);lab=cv2.medianBlur(lab,9);F=[];rng=np.random.default_rng(12);G=np.zeros(lab.shape,np.int32);kid=[-1]
    for k in range(len(C)):
        m=cv2.morphologyEx(((lab==k)&fr).astype(np.uint8),cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(7,7)));m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((5,5),np.uint8))&fr;n,L,st,_=cv2.connectedComponentsWithStats(m,connectivity=4)
        for j in range(1,n):
            if st[j,4]>=330:G[L==j]=len(kid);kid.append(k)
    # Schlaege bis an ihre wirkliche Grenze wachsen lassen (offener Boden bis 16 m, Gruenes bis 5 m)
    dd,ll=cv2.distanceTransformWithLabels((G==0).astype(np.uint8),cv2.DIST_L2,5,labelType=cv2.DIST_LABEL_PIXEL);ys,xs=np.nonzero(G);tb=np.zeros(ll.max()+1,np.int32);tb[ll[ys,xs]]=G[ys,xs];nx=tb[ll];soil=im[...,1]>=125.5;ks=np.array([C[k][1]>=125.5 if k>=0 else False for k in kid]);nah_=np.where(ks[nx],np.where(soil,8.,1.5),np.where(soil,0.,2.5));G=np.where((G==0)&fr&(dd<=nah_),nx,G)
    for j in range(1,len(kid)):
        ys,xs=np.nonzero(G==j)
        if len(ys)<300:continue
        y,x=ys.min(),xs.min();q=np.zeros((ys.max()-y+7,xs.max()-x+7),np.uint8);q[ys-y+3,xs-x+3]=1;q=cv2.morphologyEx(q,cv2.MORPH_CLOSE,np.ones((3,3),np.uint8));q=cv2.morphologyEx(q,cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(5,5)));cs,hi=cv2.findContours(q,cv2.RETR_CCOMP,cv2.CHAIN_APPROX_NONE)
        if hi is None:continue
        o=max((c_ for c_,h_ in zip(cs,hi[0]) if h_[3]<0),key=cv2.contourArea);r=cv2.minAreaRect(o);fill_=len(ys)/max(r[1][0]*r[1][1],1);w2=lambda c_:(cv2.approxPolyDP(c_,1.1,True)[:,0]+.5+[x-3,y-3])*2-[W/2,H/2]
        if len(w2(o))<3:continue
        P=shapely.Polygon(w2(o),[w2(c_) for c_,h_ in zip(cs,hi[0]) if h_[3]>=0 and cv2.contourArea(c_)>25 and len(w2(c_))>2]).buffer(0);P=P.buffer(-1.2).buffer(1.2).simplify(.8);P=max(gpolys(P),key=lambda g:g.area,default=None)
        if P is None or P.area<900:continue
        b=cv2.boxPoints(r);e=max((b[1]-b[0],b[2]-b[1]),key=lambda v:v@v);a=math.atan2(e[1],e[0]);F.append(dict(g=P,lab=C[kid[j]],fill=fill_,a=a,u=rng.random(),h=rng.random()))
    for f in F:
        L_,a_,b_=f['lab'];gr=a_<125.5;f['gruen']=gr;u=f['u'];A=f['g'].area
        f['k']=(5 if u<.30 else 10 if u<.52 else 7 if u<.90 else 9) if not gr else ((10 if u<.24 else 5 if u<.32 else 6 if u<.46 and f['fill']>.62 else 2) if f['fill']>.5 and A>2600 else 2)
    # daten/baeume_fest.json 'acker': Schlaege, deren Frucht ein Foto belegt (art 8 = abgeerntet), gehen vor der ausgewuerfelten Frucht
    for q in json.load(open(FEST)).get('acker',[]):
        g=shapely.Polygon(q['flaeche'])
        for f in F:f['g']=max(gpolys(f['g'].difference(g)),key=lambda p:p.area,default=shapely.Polygon()) if f['g'].intersects(g) else f['g']
        F=[f for f in F if f['g'].area>300]+[dict(g=g,lab=C[0],fill=1.,a=math.radians(q['winkel']),u=.5,h=.5,gruen=False,k=q['art'])]
    print('Schlaege',len(F),{k:(sum(f['k']==k for f in F),round(sum(f['g'].area for f in F if f['k']==k)/1e4,1)) for k in sorted({f['k'] for f in F})},'(Anzahl, ha)');return F
def feldhaube(D,F):
    """Bestandsoberflaeche je Fruchtart als Netz: Gelaende + Wuchshoehe, 6-m-Raster exakt am Schlagrand geschnitten, dazu Seitenwand"""
    import mapbox_earcut as ec;J=[];T={}
    for f in F:
        if f['k'] not in(4,5,6,10):continue
        g=f['g'].buffer(-.35);hh=FRUCHT[f['k']];ca,sa=math.cos(f['a']),math.sin(f['a'])
        for P in gpolys(g):
            if P.area<400:continue
            x0,z0,x1,z1=P.bounds;gs=6.;ch=[]
            for i in range(int(x0//gs),int(x1//gs)+1):ch+= [shapely.box(i*gs,j*gs,(i+1)*gs,(j+1)*gs) for j in range(int(z0//gs),int(z1//gs)+1)]
            ch=np.array(ch,object);shapely.prepare(P);inn=shapely.contains(P,ch);tch=shapely.intersects(P,ch)&~inn;cl=list(ch[inn])+[q for c in shapely.intersection(P,ch[tch]) for q in gpolys(c) if q.area>.02]
            for q in cl:
                r=np.array(q.exterior.coords)[:-1]
                if len(q.interiors):V=[r]+[np.array(h.coords)[:-1] for h in q.interiors];v=np.vstack(V);t=ec.triangulate_float64(v,np.cumsum([len(a) for a in V]).astype(np.uint32)).reshape(-1,3)
                elif len(r)==4 and inn is not None and abs(q.area-gs*gs)<1e-6:v=r;t=np.array([[0,1,2],[0,2,3]])
                else:v=r;t=ec.triangulate_float64(v,np.array([len(v)],np.uint32)).reshape(-1,3)
                e1,e2=v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]];d=e1[:,0]*e2[:,1]-e1[:,1]*e2[:,0];t=np.where(d[:,None]<0,t,t[:,::-1]);c=q.centroid;key=(int((c.x+W/2)//512),int((c.y+H/2)//512));T.setdefault(key,[]).append((v,t,np.ones(len(v)),f,hh,ca,sa,None))
            for ri in [P.exterior]+list(P.interiors):
                n=max(3,int(ri.length//4));u=np.linspace(0,ri.length,n+1);v=np.array([ri.interpolate(a).coords[0] for a in u]);d=np.gradient(v,axis=0);no=np.c_[d[:,1],-d[:,0]];no/=np.linalg.norm(no,axis=1)[:,None]+1e-9
                pr=shapely.Point(*(v[1]+no[1]*.3));no=-no if P.contains(pr) else no;i=np.arange(n);t=np.r_[np.c_[i,i+1,i+n+1],np.c_[i+1,i+n+2,i+n+1]];T.setdefault((int((v[0,0]+W/2)//512),int((v[0,1]+H/2)//512)),[]).append((np.r_[v,v],t,np.r_[np.ones(n+1),np.zeros(n+1)],f,hh,ca,sa,np.r_[no,no]))
    tri=0;keys=[]
    for key,L in T.items():
        p,nn,uv,u2,c,ix=[],[],[],[],[],[];o=0
        for v,t,top,f,hh,ca,sa,no in L:
            y=bil(D['hoehe'],v[:,0],v[:,1]);p.append(np.c_[v[:,0],y,v[:,1]]);a=v[:,0]*ca+v[:,1]*sa;b=-v[:,0]*sa+v[:,1]*ca;uv.append(np.c_[b,a]);u2.append(np.c_[np.full(len(v),f['k']),top*hh]);c.append(np.c_[top,np.full(len(v),f['h']),np.full(len(v),0. if no is None else 1.),np.ones(len(v))]);nn.append(np.c_[np.zeros(len(v)),np.ones(len(v)),np.zeros(len(v))] if no is None else np.c_[no[:,0],np.full(len(v),.35),no[:,1]]);ix.append(t+o);o+=len(v)
        p,nn,uv,u2,c,ix=[np.vstack(a) for a in(p,nn,uv,u2,c,ix)];nn/=np.linalg.norm(nn,axis=1)[:,None];tg=np.tile(np.array([1,0,0,1],np.float32),(len(p),1));f=lambda a:np.ascontiguousarray(a,np.float32).tobytes();q=raw('haube_%d_%d'%key,f(p)+f(nn)+f(tg)+f(uv)+f(u2)+f(c)+ix.astype(np.int32).tobytes());J.append(dict(kind='mesh',arr=[],file=q,n=len(p),ni=int(ix.size),out='res://baked/natur/haube_%d_%d.res'%key));tri+=len(ix);keys.append(list(key))
    json.dump(keys,open(BAKED+'/haube.json','w'));print('Feldhauben',len(J),'Dreiecke',tri);return J
def karte(which):
    D=standort();os.makedirs(BAKED,exist_ok=True);F=schlaege(D);kl=np.zeros((H,W),np.uint8);ct=S+'/boden/tex/ctrl.png'
    if os.path.exists(ct):c=cv2.imread(ct,-1);gras,acker,bef,wa=[c[...,i].astype(np.float32)/255 for i in(2,1,0,3)]
    else:
        l=D['luft'].astype(np.float32)/255;e=(2*l[...,1]-l[...,0]-l[...,2])/(l.sum(2)+.02);gras=np.clip((e-.03)/.05,0,1);bef=(1-gras)*np.clip(D['ort']*3,0,1);acker=1-gras-bef;wa=np.clip((D['wald']-.35)/.35,0,1)
    ort=cv2.GaussianBlur(np.clip((40-D['haus'])/25,0,1)*(D['ort']>.05),(0,0),3);kl[:]=2;kl[(ort>.45)|(D['sport']==1)]=1;kl[wa>.45]=3
    ob=cv2.GaussianBlur(((D['chm']>2)&(D['forst']<.4)).astype(np.float32),(0,0),12)
    di=np.clip(gras*1.15,0,1)*(1-bef);di=np.where(kl==3,.85*(1-bef),di);row=np.zeros((H,W),np.uint8)
    for f in F:
        if f['k']!=2:fill(kl,f['g'],f['k'],1);fill(row,f['g'],int(round((f['a']%math.pi)/math.pi*255)),1)
    # Was die Gemeinde und die Anwohner maehen: rund um Haeuser, an Gehwegen, Radwegen, Parkplaetzen und Inseln (14 m). Dort steht kurzer Rasen, nie hohes Gras
    gw=np.zeros((H,W),np.uint8)
    for k,g in flaechen():
        if k in(6,7,8,9,11,12,15):fill(gw,g,1,1)
    pflege=(cv2.distanceTransform(1-gw,cv2.DIST_L2,5)<14)|(D['haus']<45)&(D['ort']>.02);pflege&=(D['forst']<.45);kl[(kl==2)&pflege]=1
    # Boeschungen und Strassenraender im Ort: im Luftbild blass, aber begruent -> Halme bis an den Bordstein
    l=cv2.GaussianBlur(D['luft'].astype(np.float32)/255,(0,0),1.2);ex=(2*l[...,1]-l[...,0]-l[...,2])/(l.sum(2)+.02);bs=(kl<=2)&(D['hart']>.12)&(D['haus']>1.2)&(D['sport']==0)&(ex>.018)&(bef<.45);di=np.where(bs,np.maximum(di,np.clip((ex-.012)/.03,0,1)*.8),di)
    # steile Boeschungen (Strassendaemme, Bachufer) werden nicht gemaeht: hohes, dichtes Gras statt Zierrasen
    gz,gx=np.gradient(nd.gaussian_filter(D['hoehe'],1.2));hang=(np.hypot(gx,gz)>.29)&(D['hart']>-.05)&(D['haus']>2.2)&(D['sport']==0)&(kl<=2)&(D['ort']>.03)&(bef<.6);hang&=nd.uniform_filter(hang.astype(np.float32),3)>.42;kl[hang]=np.where(pflege[hang],2,11);di[hang]=np.maximum(di[hang],.92)
    fe=(kl>=4);di=np.where(fe,1.,di);kl[(kl==2)&(acker>.5)]=11;di=np.where((kl==11)&(acker>.5),.55,di)
    # Rain: ungemaehter Streifen an Wegen, Feldraendern und um Baeume in der Flur
    rand=cv2.dilate(fe.astype(np.uint8),np.ones((5,5),np.uint8))>0;rain=(kl==2)&~pflege&(((D['hart']<1.9)&(D['ort']<.3))|rand|(cv2.dilate((D['chm']>2.).astype(np.uint8),np.ones((3,3),np.uint8))>0)&(D['forst']>.12));kl[rain]=11;di[rain]=np.maximum(di[rain],.85)
    # Bis an die Kante: der Streifen neben Belag ist im Luftbild vom Asphalt grau gefaerbt, in echt aber Gras
    kante=pflege&(D['hart']>-.2)&(D['hart']<2.4)&(D['haus']>.5)&(kl>0)&(kl<=2)&(D['sport']!=2)&(D['sport']!=4)&(bef<.6);di[kante]=np.maximum(di[kante],.9)
    # Wegraender im Wald: Licht faellt herein, dort waechst Gras
    sr=(kl==3)&(D['hart']<2.6)&(D['hart']>-.4);kl[sr]=11;di[sr]=np.maximum(di[sr],(.30+.62*np.clip((2.6-D['hart'][sr])/2.2,0,1)))
    # daten/baeume_fest.json 'rasen_kurz': gemaehte Bankette und Inseln, wo Foto oder Luftbild kurzes Gras zeigt
    kurz=np.zeros((H,W),np.uint8)
    for q in json.load(open(FEST)).get('rasen_kurz',[]):
        for g in gpolys(shapely.LineString(q['linie']).buffer(q['breite']) if 'linie' in q else shapely.Polygon(q['flaeche'])):fill(kurz,g,1,1)
    kurz=kurz>0;kl[kurz]=1;di[kurz]=.92
    kl[(D['sport']==2)|(D['sport']==4)]=0;hart=np.minimum(D['hart'],D['haus']-.12);di=np.where(hart<-.3,0,di)
    # Wuchshoehe: gross- und kleinraeumig, feuchte Senken hoeher, maehwiesen kurz
    yy,xx=np.mgrid[0:H,0:W].astype(np.float32);hv=.55*vnoise(xx,yy,47,51)+.45*vnoise(xx,yy,11,52);hv=np.clip((hv-.5)*1.6+.5,0,1);hv=np.where(pflege&~fe,hv*np.where(kl==2,.30,.55),hv);hv=np.where(fe,.35+.3*hv,hv);hv=np.where(kurz,.22*hv,np.where(fe,row/255.,hv))
    rg=lambda a:np.clip(a*255+.5,0,255).astype(np.uint8);K=np.dstack([np.clip(128+hart*32,0,255).astype(np.uint8),kl*16,rg(di),rg(hv)])
    # Halme stehen auf dem Bodennetz, nicht auf dem Hoehenraster (tools/gras_hoehe.py)
    import gras_hoehe;f1=S+'/boden/fields.npz';q=np.load(f1) if os.path.exists(f1) else {};gh=q['G'].astype(np.float32) if 'G' in q else gras_hoehe.grashoehe(S+'/boden',D['hoehe']);gh=D['hoehe'] if gh is None else gh;print('Grashoehe aus','Bodennetz' if gh is not D['hoehe'] else 'Hoehenraster')
    T=np.clip(gh+20,0,200)/200*65535;gb=lambda a,f:raw(f,a.tobytes());jobs=[dict(kind='roh',file=gb(K,'karte'),w=W,h=H,fmt='rgba8',out='res://baked/natur/karte.res'),dict(kind='roh',file=gb(kleine_karte(K),'karte_klein'),w=W//2,h=H//2,fmt='rgba8',out='res://baked/natur/karte_klein.res'),dict(kind='roh',file=gb(T.astype(np.uint16),'hoehe'),w=W,h=H,fmt='r16',out='res://baked/natur/hoehe.res')]
    # 4-m-Belegung fuer die CPU: Bit0 Gras/Wiese, Bit1 Feldfrucht mit Halmen, Bit2 Wald, Bit3 dichter Bestand (volles Halmnetz)
    b=lambda m:cv2.resize(m.astype(np.uint8),(W//4,H//4),interpolation=cv2.INTER_AREA) if False else m.reshape(H//4,4,W//4,4).any((1,3)).astype(np.uint8);hd=(di>.08)&(hart>-.2);Z=b(hd&np.isin(kl,(1,2,11)))|b(hd&np.isin(kl,(4,5,6,7,8,10)))<<1|b(hd&(kl==3))<<2|b((di>.40)&(hart>-.2)&(kl!=3)&(kl!=0)&(kl!=9))<<3;open(BAKED+'/belegung.bin','wb').write(Z.tobytes());print('Belegung Gras %.2f Feld %.2f Wald %.2f'%tuple(((Z>>i)&1).mean() for i in range(3)))
    pal=np.array([[40,40,40],[120,200,80],[70,140,50],[60,50,30],[230,190,80],[240,215,130],[250,230,20],[30,90,40],[200,180,130],[120,80,50],[110,170,70],[150,190,90]],np.uint8);v=pal[kl];v[hart<0]=[150,150,160];cv2.imwrite(TMP+'/klassen.jpg',cv2.resize(v,(W*3//8,H*3//8),interpolation=cv2.INTER_AREA)[:,:,::-1])
    J=feldhaube(D,F);neu={os.path.basename(j['out']) for j in J}
    for f in os.listdir(BAKED):      # alte Kacheln, die es nicht mehr gibt
        if f.startswith('haube_') and f not in neu:os.remove(BAKED+'/'+f)
    godot(jobs+J)

def kleine_karte(K):
    """2 m je Bildpunkt fuer Karten mit wenig Speicher: Abstand und Dichte gemittelt, Klasse und Hoehe vom dichtesten der vier"""
    h,w=K.shape[:2];b=K.reshape(h//2,2,w//2,2,4).transpose(0,2,1,3,4).reshape(h//2,w//2,4,4);q=np.take_along_axis(b,b[...,2].argmax(2)[...,None,None],2)[:,:,0].copy()
    for k in(0,2):q[...,k]=b[...,k].mean(2)+.5
    return np.ascontiguousarray(q)

if __name__=='__main__':
    a=sys.argv[1:]
    for k in('texturen','modelle','karte'):
        if a and a[0]==k:globals()[k](a[1:])
    if a and a[0]=='baeume':baeume_(a[1:])
