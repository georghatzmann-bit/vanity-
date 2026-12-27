"""McDonald's innen: LICHT EINBACKEN (Cycles, nur Rechner, Blender als Python-Modul).
python3 blender/wz_mcd_licht.py kunst|tag [proben 8] [durchgaenge 1]     jeder Durchgang wird zum Zwischenstand dazugezaehlt (ZT_MCD_LAUF), man kann jederzeit aufhoeren
python3 blender/wz_mcd_licht.py fertig                                   entrauschen und schreiben. Aendert sich das Modell, faengt der Zwischenstand von vorn an
Ergebnis: game/assets/models/mcd/mcd_licht.webp: RGB = Kunstlicht, A = Himmelslicht durch die Fenster; Wert = (Licht / LICHTMAX) hoch 1/2. Der Shader mcd_raum rechnet zurueck."""
import sys,os,math,json,time
import numpy as np
import wz_mcd_innen as IN
from wz_lib import srgb,T
import wz_mcd_plan as PL
LAUF=os.environ.get('ZT_MCD_LAUF','/tmp/claude-0/s/774785565310/scratchpad/lauf/m_raum/licht')
MITTEL={'boden':'#b8a88c','eiche':'#b99b78','creme':'#cfc4b5','fliese_weiss':'#dedad2','dunkel':'#48454a','riemchen':'#2e2d2f','raster':'#77716b','strich':'#a5a4a0','matte':'#48484a','schicht':'#ab8b66','bild':'#c8c4ba'}
def farbe(m):
    fl,la,to,_,_,le=IN.ST[m];k='boden' if fl=='boden' else 'eiche' if fl=='eiche' else 'bild' if fl=='bild' else la;c=np.array(srgb(to));return c*np.array(srgb(MITTEL[k])) if k in MITTEL else c
def szene(b,Z,gr):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.render.threads_mode='FIXED';s.render.threads=3
    im=bpy.data.images.new('L',gr,gr,alpha=False,float_buffer=True);im.colorspace_settings.name='Non-Color'
    m=bpy.data.materials.new('m');m.use_nodes=True;nt=m.node_tree;nt.nodes.clear();o=nt.nodes.new('ShaderNodeOutputMaterial');d=nt.nodes.new('ShaderNodeBsdfDiffuse');a=nt.nodes.new('ShaderNodeVertexColor');a.layer_name='F';nt.links.new(a.outputs[0],d.inputs[0]);nt.links.new(d.outputs[0],o.inputs[0]);t=nt.nodes.new('ShaderNodeTexImage');t.image=im;nt.nodes.active=t
    FA=np.array([farbe(q) for q in IN.SN]);O={}
    def netz(n,P,F,C,U=None):
        me=bpy.data.meshes.new(n);me.from_pydata(P.tolist(),[],F.tolist());me.validate();me.materials.append(m);q=me.color_attributes.new('F','FLOAT_COLOR','POINT');q.data.foreach_set('color',np.c_[C,np.ones(len(C))].astype(np.float32).ravel())
        if U is not None:
            uv=me.uv_layers.new(name='L');li=np.zeros(len(me.loops),int);me.loops.foreach_get('vertex_index',li);w=U[li];uv.data.foreach_set('uv',np.c_[w[:,0],1-w[:,1]].astype(np.float32).ravel())
        ob=bpy.data.objects.new(n,me);s.collection.objects.link(ob);O[n]=ob;return ob
    B=lambda P:np.c_[P[:,0],-P[:,2],P[:,1]]                                      # GLB -> Blender
    for t in('huelle','voll','sonde'):
        P=[];F=[];C=[];U=[];o_=0
        for f,(p,n,u,u2,c,fa) in Z[t].items():P.append(B(p));F.append(fa+o_);C.append(FA[np.round(c[:,3]*255).astype(int)]);U.append(u2);o_+=len(p)
        netz(t,np.concatenate(P),np.concatenate(F),np.concatenate(C),np.concatenate(U))
    q=O['sonde']
    for k in('visible_diffuse','visible_glossy','visible_shadow','visible_transmission','visible_camera'):setattr(q,k,False)
    # Stuehle an ihrem Ruheplatz werfen Schatten
    for i,st in enumerate(PL.daten()['stuehle']):
        n='hocker' if st['art']=='hocker' else 'stuhl_'+st['farbe'];key='_'+n
        if key not in O:
            P=[];F=[];C=[];o_=0
            for f,(p,nn,u,u2,c,fa) in Z[n].items():P.append(B(p));F.append(fa+o_);C.append(FA[np.round(c[:,3]*255).astype(int)]);o_+=len(p)
            netz(key,np.concatenate(P),np.concatenate(F),np.concatenate(C));O[key].location=(0,0,-50)
        ob=bpy.data.objects.new(f'st{i}',O[key].data);s.collection.objects.link(ob);ob.location=(*st['ruhe'],0);ob.rotation_euler=(0,0,math.radians(st['blick']+90))
    # draussen: Boden, Dachueberstand, geschlossene Waende
    def tafel(n,P,c):netz(n,np.array(P,float),np.array([[0,1,2],[0,2,3]]),np.tile(c,(4,1)))
    tafel('aussen',[(-30,-40,-.12),(50,-40,-.12),(50,-.05,-.12),(-30,-.05,-.12)],(.22,.22,.21));tafel('aussen2',[(-30,-.05,-.12),(0,-.05,-.12),(0,40,-.12),(-30,40,-.12)],(.3,.29,.27));tafel('dach',[(-3,-2,3.7),(25,-2,3.7),(25,14,3.7),(-3,14,3.7)],(.1,.1,.1))
    for P in([(22.2,-.1,-.2),(22.2,12.3,-.2),(22.2,12.3,3.7),(22.2,-.1,3.7)],[(-.05,12.15,-.2),(22.2,12.15,-.2),(22.2,12.15,3.7),(-.05,12.15,3.7)],[(18.9,-.03,-.2),(22.2,-.03,-.2),(22.2,-.03,3.7),(18.9,-.03,3.7)]):tafel('w%d'%len(O),P,(.1,.1,.1))
    return s,im,O
def lampen(s,b):
    import bpy
    for i,q in enumerate(b.lampen):
        p=np.array(q['p']);z=np.array(q['z']);c=srgb(q['c'])
        if q['a']=='spot':l=bpy.data.lights.new(f'l{i}','SPOT');l.spot_size=math.radians(q['w']);l.spot_blend=.75;l.shadow_soft_size=q['r'];l.energy=150*q['e']
        else:l=bpy.data.lights.new(f'l{i}','AREA');l.shape='DISK';l.size=2*q['r'];l.energy=26*q['e']
        l.color=c;o=bpy.data.objects.new(l.name,l);s.collection.objects.link(o);o.location=p
        import mathutils;o.rotation_euler=mathutils.Vector(z-p).to_track_quat('-Z','Y').to_euler()
def _kennung(Z):
    import hashlib
    h=hashlib.md5()
    for t in('huelle','voll'):
        for f in sorted(Z[t]):h.update(np.round(Z[t][f][0]*1000).astype(np.int32).tobytes());h.update(np.round(Z[t][f][3]*8192).astype(np.int32).tobytes())
    return h.hexdigest()
def _stand(art,k):
    p=f'{LAUF}/{art}.npz'
    if os.path.exists(p):
        d=np.load(p)
        if str(d['k'])==k:return d['s'].astype(np.float32),int(d['n'])
    return None,0
def backen(art,pro,gaenge):
    import bpy
    gr=IN.LICHT;b,Z,_=IN.bauen(False);ke=_kennung(Z);s,im,O=szene(b,Z,gr);W=bpy.data.worlds.new('w');s.world=W;W.use_nodes=True;bg=W.node_tree.nodes.get('Background') or W.node_tree.nodes.new('ShaderNodeBackground');bg.inputs[0].default_value=(1,1,1,1);bg.inputs[1].default_value=0. if art=='kunst' else 1.
    if art=='kunst':lampen(s,b)
    else:                                                                        # Fenster als Himmelstore: weniger Rauschen
        for (x,y,l,rz) in((4.9,.0,4.0,180),(10.25,.0,3.5,180),(15.1,.0,2.8,180),(0,3.1,1.9,90),(0,6.5,3.4,90),(0,9.85,1.9,90)):
            l_=bpy.data.lights.new('t','AREA');l_.shape='RECTANGLE';l_.size=l;l_.size_y=2.75;l_.cycles.is_portal=True;o=bpy.data.objects.new('t',l_);s.collection.objects.link(o);o.location=(x,y,1.45);o.rotation_euler=(math.radians(90),0,math.radians(rz))
    s.cycles.samples=pro;s.cycles.use_adaptive_sampling=False;s.cycles.max_bounces=5;s.cycles.diffuse_bounces=4;s.cycles.sample_clamp_indirect=6.;s.cycles.use_fast_gi=False
    for o in bpy.data.objects:o.select_set(False)
    for n in('huelle','voll','sonde'):O[n].select_set(True)
    bpy.context.view_layer.objects.active=O['huelle'];os.makedirs(LAUF,exist_ok=True)
    for g in range(gaenge):
        su,n=_stand(art,ke);s.cycles.seed=n+1;t=time.time();bpy.ops.object.bake(type='DIFFUSE',pass_filter={'DIRECT','INDIRECT'},margin=0,use_clear=True)
        a=np.zeros(gr*gr*4,np.float32);im.pixels.foreach_get(a);a=a.reshape(gr,gr,4)[::-1,:,:3];su=a*pro if su is None else su+a*pro;n+=pro;np.savez(f'{LAUF}/_{art}.npz',s=su,n=n,k=ke);os.replace(f'{LAUF}/_{art}.npz',f'{LAUF}/{art}.npz');print(art,'%.0f s, jetzt %d Proben'%(time.time()-t,n),flush=True)
def entrauschen(a,tmp):
    """OIDN aus Blender (Knoten Denoise); a = (h,w,3) linear"""
    import bpy
    h,w=a.shape[:2];bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.device='CPU';s.cycles.samples=1;s.render.threads_mode='FIXED';s.render.threads=2
    s.render.resolution_x=w;s.render.resolution_y=h;s.render.resolution_percentage=100;s.view_settings.view_transform='Raw'
    im=bpy.data.images.new('r',w,h,float_buffer=True,alpha=True);im.colorspace_settings.name='Non-Color';im.pixels.foreach_set(np.concatenate([a,np.ones((h,w,1),np.float32)],-1)[::-1].astype(np.float32).ravel());im.filepath_raw=tmp+'_ein.exr';im.file_format='OPEN_EXR';im.save()
    im=bpy.data.images.load(tmp+'_ein.exr');im.colorspace_settings.name='Non-Color'
    g=bpy.data.node_groups.new('k','CompositorNodeTree');s.compositing_node_group=g;g.interface.new_socket('Image',in_out='OUTPUT',socket_type='NodeSocketColor')
    e=g.nodes.new('CompositorNodeImage');e.image=im;d=g.nodes.new('CompositorNodeDenoise');o=g.nodes.new('NodeGroupOutput');g.links.new(e.outputs[0],d.inputs['Image']);g.links.new(d.outputs[0],o.inputs[0])
    c=bpy.data.cameras.new('c');co=bpy.data.objects.new('c',c);s.collection.objects.link(co);s.camera=co
    s.render.image_settings.file_format='OPEN_EXR';s.render.image_settings.color_mode='RGB';s.render.image_settings.color_depth='32';s.render.filepath=tmp+'_aus.exr';bpy.ops.render.render(write_still=True)
    q=bpy.data.images.load(tmp+'_aus.exr');q.colorspace_settings.name='Non-Color';z=np.zeros(w*h*q.channels,np.float32);q.pixels.foreach_get(z);z=z.reshape(h,w,q.channels)[::-1,:,:3]
    for k in('_ein.exr','_aus.exr'):os.remove(tmp+k)
    return z
def fuellen(a,m,n=24):
    """Luecken zwischen den Flecken mit dem Nachbarn fuellen"""
    a=a.copy();m=m.copy()
    for _ in range(n):
        if m.all():break
        S=np.zeros_like(a);W=np.zeros(m.shape,np.float32)
        for dy,dx in((0,1),(0,-1),(1,0),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)):
            q=np.roll(a,(dy,dx),(0,1));r=np.roll(m,(dy,dx),(0,1));S+=q*r[...,None];W+=r
        z=~m&(W>0);a[z]=S[z]/W[z][:,None];m|=z
    return a
def fertig():
    from PIL import Image
    from scipy import ndimage
    b,Z,_=IN.bauen(False);ke=_kennung(Z);gr=IN.LICHT;K,n=_stand('kunst',ke);H,n2=_stand('tag',ke)
    if K is None:raise SystemExit('kein Zwischenstand fuer dieses Modell')
    K/=n;H=H/n2 if H is not None else np.zeros_like(K);M=np.zeros((gr,gr),bool)                         # belegte Texel: Flecken aus dem Modell
    from PIL import ImageDraw
    B=Image.new('L',(gr,gr));D=ImageDraw.Draw(B)
    for t in('huelle','voll','sonde'):
        for f,q in Z[t].items():
            u=q[3]*gr-.5
            for i in q[5]:D.polygon([tuple(u[k]) for k in i],fill=255)
    M=np.array(B)>0;leer=(K.sum(-1)<=0)&(H.sum(-1)<=0);M&=~(leer&~ndimage.binary_erosion(M,iterations=1));K=fuellen(K,M,6);H=fuellen(H,M,6)
    K=entrauschen(K,LAUF+'/k');H=entrauschen(H,LAUF+'/h').mean(-1) if H.any() else H.mean(-1);K=np.maximum(K,0);H=np.maximum(H,0)
    u=Z['huelle']['boden'][3]*gr;x0,y0=np.floor(u.min(0)).astype(int);x1,y1=np.ceil(u.max(0)).astype(int);h=np.percentile(K[y0:y1,x0:x1][M[y0:y1,x0:x1]].mean(-1),60);print('Boden roh %.3f'%h,'Himmel',np.percentile(H[y0:y1,x0:x1],[10,50,90,99]),'Proben',n,n2)
    a=np.concatenate([K/h*.7,(H*2.)[...,None]],-1);a=np.sqrt(np.clip(a/IN.LICHTMAX,0,1));p=IN.MCD+'/mcd_licht.webp';Image.fromarray((a*255+.5).astype(np.uint8),'RGBA').save(p+'.neu',format='WEBP',quality=97,method=4,exact=True);os.replace(p+'.neu',p);print(p,os.path.getsize(p)//1024,'KB')
if __name__=='__main__':
    A=sys.argv[1:]
    if A[0]=='fertig':fertig()
    else:backen(A[0],int(A[1]) if len(A)>1 else 8,int(A[2]) if len(A)>2 else 1)
