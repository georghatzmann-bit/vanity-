#!/usr/bin/env python3
"""Schnelle Cycles-Vorschau fuer gebaute Moped-Knoten (nur Entwicklung)."""
import math,os,numpy as np
MAT={ # rgb, metall, rauheit, clearcoat
'lack':((.32,.022,.014),.0,.42,1),'lack2':((.62,.63,.64),.75,.32,.6),'chrom':((.78,.78,.80),1,.07,0),'motor':((.50,.50,.49),1,.42,0),'alu':((.72,.72,.73),1,.24,0),'stahl':((.60,.59,.56),1,.30,0),'schwarz':((.012,.012,.013),0,.28,.8),
'plastik':((.018,.018,.019),0,.52,0),'gummi':((.016,.016,.016),0,.72,0),'reifen':((.022,.022,.022),0,.80,0),'sitz':((.018,.018,.019),0,.48,0),'felge':((.74,.74,.75),1,.20,0),'feder':((.015,.015,.016),0,.3,.6),'glas':((.9,.9,.9),0,.02,0),
'licht_vorn':((.75,.77,.78),.9,.12,0),'licht_hinten':((.45,.01,.008),0,.12,.5),'blinker':((.75,.17,.01),0,.12,.5),'tacho':((.01,.01,.01),0,.4,0),'schild':((.75,.75,.72),0,.4,0),'heiss':((.52,.48,.44),1,.30,0),'rot':((.55,.015,.012),.6,.3,.5),'keramik':((.8,.8,.76),0,.3,0),'messing':((.75,.5,.2),1,.3,0),'deko':((.05,.3,1),0,.3,0)}
def make(nodes,mult=None,only=None):
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True);mats={}
    def mat(n):
        if n in mats:return mats[n]
        m=bpy.data.materials.new(n);m.use_nodes=True;b=m.node_tree.nodes['Principled BSDF'];c,me,ro,cc=MAT.get(n,((.8,0,.8),0,.5,0));b.inputs['Base Color'].default_value=(*c,1);b.inputs['Metallic'].default_value=me;b.inputs['Roughness'].default_value=ro
        b.inputs['Coat Weight'].default_value=cc;b.inputs['Coat Roughness'].default_value=.04
        if n=='glas':b.inputs['Transmission Weight'].default_value=1;b.inputs['IOR'].default_value=1.12
        mats[n]=m;return m
    for nd in nodes:
        if only and nd.name not in only:continue
        for d in nd.surf:
            me=bpy.data.meshes.new(nd.name+'_'+d['mat']);V=(d['V']*.001);T=d['T'];me.vertices.add(len(V));me.vertices.foreach_set('co',V.ravel().astype(np.float32));me.loops.add(len(T)*3);me.loops.foreach_set('vertex_index',T.ravel().astype(np.int32));me.polygons.add(len(T));me.polygons.foreach_set('loop_start',np.arange(0,len(T)*3,3,dtype=np.int32));me.update();me.validate()
            me.shade_smooth();
            try:me.normals_split_custom_set_from_vertices(d['N'].tolist())
            except Exception as e:print('N',nd.name,e)
            me.materials.append(mat(d['mat']));o=bpy.data.objects.new(me.name,me);bpy.context.collection.objects.link(o)
    return bpy
def studio(bpy,w=1280,h=800,spp=24,bg=.9,ground=True):
    sc=bpy.context.scene;sc.render.engine='CYCLES';c=sc.cycles;c.device='CPU';c.samples=spp;c.use_denoising=True;c.max_bounces=6;c.transparent_max_bounces=8;sc.render.resolution_x=w;sc.render.resolution_y=h;sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.render.threads_mode='FIXED';sc.render.threads=3
    W=bpy.data.worlds.new('w');sc.world=W;W.use_nodes=True;nt=W.node_tree;b=nt.nodes['Background'];tc=nt.nodes.new('ShaderNodeTexCoord');se=nt.nodes.new('ShaderNodeSeparateXYZ');ra=nt.nodes.new('ShaderNodeValToRGB');nt.links.new(tc.outputs['Generated'],se.inputs[0]);nt.links.new(se.outputs[2],ra.inputs[0]);e=ra.color_ramp.elements;e[0].position=0;e[0].color=(.10,.10,.11,1);e[1].position=1;e[1].color=(.75,.80,.9,1);x=e.new(.48);x.color=(.16,.16,.17,1);x=e.new(.52);x.color=(.55,.58,.62,1);nt.links.new(ra.outputs[0],b.inputs[0]);b.inputs[1].default_value=bg
    def area(loc,rot,sx,sy,p):
        l=bpy.data.lights.new('a','AREA');l.shape='RECTANGLE';l.size=sx;l.size_y=sy;l.energy=p;o=bpy.data.objects.new('a',l);o.location=loc;o.rotation_euler=[math.radians(r) for r in rot];bpy.context.collection.objects.link(o)
    area((0,0,2.6),(0,0,0),2.4,1.0,70);area((2.8,.8,1.6),(0,62,16),1.6,1.6,45);area((-2.8,-.4,1.6),(0,-62,8),1.6,1.6,45);area((0,3.2,1.5),(-65,0,0),1.8,1.2,30)
    if ground:
        me=bpy.data.meshes.new('b');me.from_pydata([(-6,-6,0),(6,-6,0),(6,6,0),(-6,6,0)],[],[(0,1,2,3)]);m=bpy.data.materials.new('b');m.use_nodes=True;p=m.node_tree.nodes['Principled BSDF'];p.inputs['Base Color'].default_value=(.22,.22,.23,1);p.inputs['Roughness'].default_value=.55;me.materials.append(m);bpy.context.collection.objects.link(bpy.data.objects.new('b',me))
def shoot(bpy,out,cam,look,lens=60,shift=None):
    from mathutils import Vector
    sc=bpy.context.scene;c=bpy.data.cameras.new('c');c.lens=lens;c.clip_start=.01;o=bpy.data.objects.new('c',c);bpy.context.collection.objects.link(o);o.location=cam;o.rotation_euler=(Vector(look)-Vector(cam)).to_track_quat('-Z','Y').to_euler();sc.camera=o;sc.render.filepath=out;bpy.ops.render.render(write_still=True)
def shoot_ref(bpy,out,side=1,w=1268,h=760,s=.65,y0=-1000,z1=1150,D=3.45,C=(-71,502)):
    """exakt die Kamera der entzerrten Referenzfotos (1 mm = s px in der Ebene x=0)"""
    sc=bpy.context.scene;sc.render.resolution_x=w;sc.render.resolution_y=h;c=bpy.data.cameras.new('r');c.sensor_width=36;o=bpy.data.objects.new('r',c);bpy.context.collection.objects.link(o)
    W=w/s*.001;c.lens=36*D/W;cy,cz=C[0]*.001,C[1]*.001;o.location=(side*D,cy,cz);o.rotation_euler=(math.pi/2,0,math.pi/2*side)
    mx=(y0+w/s/2)*.001-cy;mz=(z1-h/s/2)*.001-cz;c.shift_x=side*mx/W;c.shift_y=mz/W;c.clip_start=.01;sc.camera=o;sc.render.filepath=out;bpy.ops.render.render(write_still=True)
# ---------------------------------------------------------------- Embree-Schnellbild (Sekunden statt Minuten)
def env(d,ro):
    """Studio: Verlauf + Softboxen, analytisch nach Rauheit weichgezeichnet"""
    z=d[:,2];w=np.clip(ro,.03,1);g=1/(1+np.exp(-z/(.04+.35*w)));c=(.055+.05*np.clip(-z,0,1))[:,None]*np.array([1,1,1.03])*(1-g[:,None])+g[:,None]*((.30+.30*np.clip(z,0,1))[:,None]*np.array([.92,.97,1.06]))
    def box(ax,up,sx,sy,p):
        nonlocal c
        a=np.asarray(ax,float);a/=np.linalg.norm(a);r=np.cross(up,a);r/=np.linalg.norm(r);u=np.cross(a,r);t=d@a;q=np.maximum(t,.02);x=np.abs(d@r)/q;y=np.abs(d@u)/q;s=.02+.75*w;m=1/(1+np.exp(np.clip((x-sx)/s*4,-40,40)))/(1+np.exp(np.clip((y-sy)/s*4,-40,40)))*(t>0);c=c+(m*p)[:,None]*np.array([1,.985,.96])
    box((0,0,1),(0,1,0),.32,1.6,2.6);box((1,.25,.42),(0,0,1),.7,.22,2.6);box((-1,.1,.5),(0,0,1),.7,.22,2.2);box((.2,1,.35),(0,0,1),.5,.3,1.6);box((.1,-1,.35),(0,0,1),.5,.3,1.3);return c
def farben_aus(M):
    for k,v in M.items():MAT[k]=(tuple(v[0][:3]),v[1],v[2],1 if k=='lack' else 0)
def quick(nodes,out,cam,look,lens=60,w=1200,h=760,ss=2,ref=None,clay=False,hide=()):
    """cam/look in Metern. ref=(side,s,y0,z1) -> Kamera der Referenzfotos"""
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    from PIL import Image
    Vs=[];Ts=[];Ns=[];As=[];Mi=[];o=0;names=[];
    for n in nodes:
        if n.name in hide:continue
        for d in n.surf:
            if d['mat']=='glas':continue
            if d['mat'] not in names:names.append(d['mat'])
            Vs.append(d['V']*.001);Ns.append(d['N']);As.append(d.get('AO',np.ones(len(d['V']))));Ts.append(d['T']+o);Mi.append(np.full(len(d['T']),names.index(d['mat'])));o+=len(d['V'])
    V=np.concatenate(Vs);T=np.concatenate(Ts);N=np.concatenate(Ns);A=np.concatenate(As);Mi=np.concatenate(Mi);gz=-.0005;gi=len(T)
    T=np.concatenate([T,np.array([[0,1,2],[0,2,3]])+len(V)]);V=np.concatenate([V,[[-9,-9,gz],[9,-9,gz],[9,9,gz],[-9,9,gz]]]);N=np.concatenate([N,[[0,0,1.]]*4]);A=np.concatenate([A,np.ones(4)]);names.append('_b');Mi=np.concatenate([Mi,[len(names)-1]*2])
    P_=np.array([list(MAT.get(k,((.8,0,.8),0,.5,0))[0])+list(MAT.get(k,((.8,0,.8),0,.5,0))[1:]) if k!='_b' else [.15,.15,.155,0,.5,0] for k in names],float);sc=rs.EmbreeScene();TriangleMesh(sc,V[T].astype(np.float32))
    W,H=w*ss,h*ss;px,py=np.meshgrid(np.arange(W)+.5,np.arange(H)+.5)
    if ref:
        side,s,y0,z1=ref;C=(-.071,.502);D=3.45;O=np.array([side*D,C[0],C[1]]);yy=(y0+px/ss/s)*.001 if side>0 else (y0+(w-px/ss)/s)*.001;zz=(z1-py/ss/s)*.001;dr=np.stack([np.zeros_like(yy),yy,zz],2).reshape(-1,3)-O
    else:
        O=np.asarray(cam,float);f=np.asarray(look,float)-O;f/=np.linalg.norm(f);r=np.cross(f,[0,0,1]);r/=np.linalg.norm(r);u=np.cross(r,f);k=36/lens/W;dr=(f+((px-W/2)*k).reshape(-1)[:,None]*r+(-(py-H/2)*k).reshape(-1)[:,None]*u)
    dr/=np.linalg.norm(dr,axis=1,keepdims=True);Os=np.repeat(O[None],len(dr),0).astype(np.float32);q=sc.run(Os,dr.astype(np.float32),output=1);pi=q['primID'];hit=pi>=0;img=np.full((len(dr),3),.30);img[:]=.34
    pi=pi[hit];uu=q['u'][hit][:,None];vv=q['v'][hit][:,None];t=T[pi];n=N[t[:,0]]*(1-uu-vv)+N[t[:,1]]*uu+N[t[:,2]]*vv;n/=np.linalg.norm(n,axis=1,keepdims=True)+1e-9;d=dr[hit];ao=(A[t[:,0]]*(1-uu[:,0]-vv[:,0])+A[t[:,1]]*uu[:,0]+A[t[:,2]]*vv[:,0])
    pos=O+d*q['tfar'][hit][:,None];m=P_[Mi[pi]];alb=m[:,:3];me=m[:,3:4];ro=m[:,4];cc=m[:,5]
    if clay:alb=np.full_like(alb,.5);me=me*0;ro=np.full_like(ro,.45);cc=cc*0
    back=np.sum(n*d,1)>0;n=np.where((np.sum(n*d,1)>.15)[:,None],-n,n);R=d-2*np.sum(n*d,1,keepdims=True)*n;Oo=(pos+n*.0012).astype(np.float32);tr=sc.run(Oo,R.astype(np.float32),query='DISTANCE');occ=np.clip(tr/.25,0,1);fr=np.clip(1+np.sum(n*d,1),0,1)**5
    # Schatten/AO am Boden: 6 Strahlen
    g=pi>=gi;sh=np.ones(len(pi))
    if g.any():
        a=np.zeros(g.sum());L=[(0,0,1),(.5,0,.85),(-.5,0,.85),(0,.5,.85),(0,-.5,.85),(.6,.6,.6),(-.6,-.6,.6),(.6,-.6,.6),(-.6,.6,.6),(.85,0,.4),(-.85,0,.4)]
        for l in L:a+=np.clip(sc.run(Oo[g],np.repeat(np.array([l],np.float32),g.sum(),0),query='DISTANCE')/1.2,0,1)
        sh[g]=a/len(L)
    dif=env(n,np.full(len(n),1.))*.75*(ao*sh)[:,None];sp=env(R,ro)*(.15+.85*np.where(ro<.5,occ,.5+.5*occ))[:,None]*(.35+.65*ao[:,None]);F0=.04+(alb-.04)*me;F=F0+(1-F0)*(fr*(1-ro)**1.5)[:,None];c=alb*(1-me)*dif+F*sp
    if cc.any():c=c*(1-.04*cc[:,None])+env(R,np.full(len(n),.04))*(cc*(.04+.96*fr)*(.2+.8*occ))[:,None]
    img[hit]=c;img=img.reshape(H,W,3);x=img*1.25;x=(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14);x=np.clip(x,0,1)**(1/2.2);x=x.reshape(h,ss,w,ss,3).mean((1,3));Image.fromarray((x*255).astype(np.uint8)).save(out)
def rueckseiten(nodes,blicke=40,pix=420,weit=1.35):
    """Loecher finden: Godot zeigt nur Vorderseiten, das Schnellbild zeigt beide. Schaut aus vielen Richtungen (parallel) auf das Moped
    und zaehlt Bildpunkte, an denen man zuerst eine Rueckseite trifft. -> [(cm2 je Blick, Knoten, Material, Mitte in mm)], groesste zuerst"""
    from embreex import rtcore_scene as rs
    from embreex.mesh_construction import TriangleMesh
    Q=[];K=[];w=[]
    for n in nodes:
        for d in n.surf:
            if d['mat'] in('glas','glas2'):continue
            Q.append(d['V'][d['T']]*.001);K.append(np.full(len(d['T']),len(w)));w.append((n.name,d['mat']))
    if not Q:return []
    Q=np.concatenate(Q);K=np.concatenate(K);gn=np.cross(Q[:,1]-Q[:,0],Q[:,2]-Q[:,0]);sc=rs.EmbreeScene();TriangleMesh(sc,Q.astype(np.float32));m=np.zeros(len(w));S=np.zeros((len(w),3));a=np.arange(blicke)+.5;z=1-1.6*a/blicke;ph=a*2.399963;c=np.array([0,0,.55])
    k=(np.arange(pix)+.5)/pix*2*weit-weit;X,Y=[q.reshape(-1,1) for q in np.meshgrid(k,k)]
    for zz,p in zip(z,ph):
        d=-np.array([math.cos(p)*math.sqrt(1-zz*zz),math.sin(p)*math.sqrt(1-zz*zz),zz]);r=np.cross(d,[0,0,1.]);r/=np.linalg.norm(r);u=np.cross(r,d);O=(c-d*3+X*r+Y*u).astype(np.float32);q=sc.run(O,np.repeat(d[None],len(O),0).astype(np.float32),output=1);h=q['primID']>=0;i=q['primID'][h];b=(gn[i]@d)>1e-3*np.linalg.norm(gn[i],axis=1);i=i[b]
        np.add.at(m,K[i],1);np.add.at(S,K[i],(O[h][b]+d*q['tfar'][h][b][:,None])*1000)
    fl=(2*weit/pix*100)**2/blicke;return [(m[i]*fl,)+w[i]+(tuple((S[i]/m[i]).round().astype(int).tolist()),) for i in np.argsort(-m) if m[i]*fl>.02]
