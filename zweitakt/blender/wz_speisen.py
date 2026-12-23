"""Speisen fuer die Menuetafeln in Blender/Cycles rendern (Burger, Pommes, Getraenk, Eis, Kaffee) -> $ZT_RAW/wz_raw/speise_*.png"""
import bpy,math,os,sys,random
import numpy as np
RAW=os.environ.get('ZT_RAW','/tmp/claude-0/s/774785565310/scratchpad')+'/wz_raw';os.makedirs(RAW,exist_ok=True)
def mat(n,c,r=.5,sss=0.,met=0.,bump=0.,sc=20,c2=None,tr=0.):
    m=bpy.data.materials.new(n);m.use_nodes=True;N=m.node_tree.nodes;L=m.node_tree.links;b=N['Principled BSDF'];b.inputs['Base Color'].default_value=(*c,1);b.inputs['Roughness'].default_value=r;b.inputs['Metallic'].default_value=met
    if sss:b.inputs['Subsurface Weight'].default_value=sss;b.inputs['Subsurface Radius'].default_value=(.3,.12,.05);b.inputs['Subsurface Scale'].default_value=.12
    if tr:b.inputs['Transmission Weight'].default_value=tr
    if bump or c2:
        t=N.new('ShaderNodeTexNoise');t.inputs['Scale'].default_value=sc;t.inputs['Detail'].default_value=6;co=N.new('ShaderNodeTexCoord');L.new(co.outputs['Object'],t.inputs['Vector'])
        if bump:u=N.new('ShaderNodeBump');u.inputs['Strength'].default_value=bump;u.inputs['Distance'].default_value=.05;L.new(t.outputs['Fac'],u.inputs['Height']);L.new(u.outputs['Normal'],b.inputs['Normal'])
        if c2:
            q=N.new('ShaderNodeValToRGB');q.color_ramp.elements[0].position=.35;q.color_ramp.elements[1].position=.65;q.color_ramp.elements[0].color=(*c,1);q.color_ramp.elements[1].color=(*c2,1);L.new(t.outputs['Fac'],q.inputs['Fac']);L.new(q.outputs['Color'],b.inputs['Base Color'])
    return m
def obj(n,v,f,m,sm=True,sub=0):
    me=bpy.data.meshes.new(n);me.from_pydata([tuple(q) for q in v],[],f);me.update();o=bpy.data.objects.new(n,me);bpy.context.scene.collection.objects.link(o);me.materials.append(m)
    for p in me.polygons:p.use_smooth=sm
    if sub:s=o.modifiers.new('s','SUBSURF');s.levels=s.render_levels=sub
    return o
def dreh(n,pr,m,k=64,fn=None,sub=0):
    v=[];f=[]
    for i,(r,z) in enumerate(pr):
        for j in range(k):
            a=2*math.pi*j/k;q=(r*math.cos(a),r*math.sin(a),z);v.append(fn(*q,a,i) if fn else q)
    for i in range(len(pr)-1):
        for j in range(k):f.append((i*k+j,i*k+(j+1)%k,(i+1)*k+(j+1)%k,(i+1)*k+j))
    f.append(list(range(k))[::-1]);f.append([(len(pr)-1)*k+j for j in range(k)]);return obj(n,v,f,m,sub=sub)
def szene():
    bpy.ops.wm.read_factory_settings(use_empty=True);s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=48;s.cycles.use_denoising=True
    try:s.cycles.denoiser='OPENIMAGEDENOISE'
    except Exception:pass
    s.render.film_transparent=True;s.render.resolution_x=s.render.resolution_y=420;s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=-.1
    w=bpy.data.worlds.new('w');s.world=w;w.use_nodes=True;w.node_tree.nodes['Background'].inputs[0].default_value=(1,.95,.9,1);w.node_tree.nodes['Background'].inputs[1].default_value=.55
    for p,e,si,c in(((-3,-3.5,4),420,2.2,(1,.93,.85)),((3.5,-1,3),170,2,(1,.8,.6)),((0,4,4),300,2,(1,1,1))):
        l=bpy.data.lights.new('l','AREA');l.energy=e;l.size=si;l.color=c;o=bpy.data.objects.new('l',l);o.location=p;s.collection.objects.link(o);d=np.array([0,0,.7])-np.array(p);o.rotation_euler=__import__('mathutils').Vector(d).to_track_quat('-Z','Y').to_euler()
    return s
def kamera(s,p,z,f=70):
    c=bpy.data.cameras.new('c');c.lens=f;o=bpy.data.objects.new('c',c);o.location=p;s.collection.objects.link(o);s.camera=o;d=__import__('mathutils').Vector((0,0,z))-o.location;o.rotation_euler=d.to_track_quat('-Z','Y').to_euler()
def aus(s,n):s.render.filepath=f'{RAW}/speise_{n}.png';bpy.ops.render.render(write_still=True);print('Speise',n,flush=True)
def burger(lagen=1):
    s=szene();r=random.Random(3);bun=mat('bun',(.62,.27,.07),.32,.25,c2=(.74,.36,.11),sc=2.5,bump=.03);kr=mat('kr',(.85,.62,.33),.8,.3,bump=.25,sc=40);pat=mat('pat',(.085,.032,.014),.55,bump=1.,sc=14,c2=(.16,.06,.025));ks=mat('ks',(.95,.47,.03),.35,.4);sal=mat('sal',(.16,.36,.04),.4,.3,c2=(.42,.60,.13),sc=3,bump=.2);tom=mat('tom',(.62,.05,.02),.25,.4);ses=mat('ses',(.9,.75,.5),.5,.3);zw=mat('zw',(.92,.88,.85),.3,.4)
    z=0.;dreh('unten',[(.80,0),(.98,.05),(1.02,.18),(.97,.30),(.93,.31)],kr if 0 else bun);dreh('kr1',[(.90,.30),(.93,.34),(.85,.36)],kr);z=.36
    for k in range(lagen):
        def w(x,y,q,a,i,k=k):return (x*(1+.035*math.sin(7*a+k)+.02*math.sin(17*a)),y*(1+.035*math.sin(7*a+k)+.02*math.sin(17*a)),q+.02*math.sin(5*a+k*2))
        dreh('sal%d'%k,[(.75,z),(1.02,z+.01),(1.14,z+.035),(1.05,z+.05),(.6,z+.05)],sal,96,lambda x,y,q,a,i:(x*(1+(i in(2,3))*.05*math.sin(9*a+k)),y*(1+(i in(2,3))*.05*math.sin(9*a+k)),q+(i in(1,2,3))*(.055*math.sin(13*a+k)+.035*math.sin(29*a))),1);z+=.08
        if k==0:
            for a in(.5,2.6,4.6):
                o=dreh('tom',[(.50,0),(.53,.02),(.53,.07),(.50,.09)],tom,40);o.location=(.45*math.cos(a),.45*math.sin(a),z);o.rotation_euler=(.03,.05,0)
            z+=.10
        dreh('pat%d'%k,[(.86,z),(1.0,z+.05),(1.03,z+.12),(1.0,z+.20),(.86,z+.24)],pat,80,w,1);z+=.235
        q=1.08*.76;v=[];n=17
        for i in range(n):
            for j in range(n):
                x=-q+2*q*i/(n-1);y=-q+2*q*j/(n-1);d=max(0,math.hypot(x,y)-.93);v.append((x,y,z+.02-d*.62-d*d*.8))
        o=obj('kase',v,[(i*n+j,(i+1)*n+j,(i+1)*n+j+1,i*n+j+1) for i in range(n-1) for j in range(n-1)],ks);o.rotation_euler[2]=.35+k*.6;m=o.modifiers.new('d','SOLIDIFY');m.thickness=.028;b=o.modifiers.new('b','BEVEL');b.width=.008;z+=.035
    for k in range(9):
        a=r.uniform(0,6.28);o=dreh('zw',[(.30,0),(.34,.015),(.30,.03)],zw,30);o.location=(.5*math.cos(a),.5*math.sin(a),z+.004*k)
    z+=.03;dreh('kr2',[(.84,z),(.95,z+.02),(.93,z+.07)],kr);pr=[(.94,z+.06),(1.05,z+.13),(1.07,z+.24),(1.0,z+.40),(.86,z+.54),(.66,z+.65),(.42,z+.72),(.18,z+.75),(.001,z+.755)];dreh('oben',pr,bun,64,sub=1)
    for k in range(150):
        a=r.uniform(0,6.28);t=r.random()**.6;R_=.93*t;h=z+.755-.36*(R_/1.0)**2.6-.0*t;sl=-.36*2.6*R_**1.6;o=dreh('ses',[(.001,-.036),(.014,-.02),(.018,0),(.012,.02),(.001,.034)],ses,8);o.location=(R_*math.cos(a),R_*math.sin(a),h+.004);o.rotation_euler=(1.57,0,r.uniform(0,6.28))
    kamera(s,(0,-6.4,1.7+z*.5),z*.62,82);aus(s,'burger%d'%lagen)
def pommes():
    s=szene();r=random.Random(5);rot=mat('rot',(.60,.012,.012),.35);gelb=mat('gelb',(.95,.55,.02),.4);p=mat('p',(.93,.62,.16),.5,.35,c2=(.80,.42,.07),sc=6,bump=.1)
    v=[(-.48,-.16,0),(.48,-.16,0),(.68,-.24,1.0),(.40,-.27,.86),(0,-.28,.80),(-.40,-.27,.86),(-.68,-.24,1.0),(-.48,.16,0),(.48,.16,0),(.70,.24,1.28),(0,.28,1.42),(-.70,.24,1.28)];obj('tuete',v,[(0,1,2,3,4,5,6),(8,7,11,10,9),(1,8,9,2),(7,0,6,11),(0,7,8,1)],rot,False)
    sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)));from wz_lib import np as _n;from wz_mm import bogen_m
    q=bogen_m(.42);vv=[];ff=[]
    import mapbox_earcut as ec
    for P in(q.geoms if q.geom_type=='MultiPolygon' else [q]):
        rs=[np.array(P.exterior.coords)[:-1]]+[np.array(h.coords)[:-1] for h in P.interiors];A=np.concatenate(rs);F=ec.triangulate_float64(A,np.cumsum([len(x) for x in rs]).astype(np.uint32)).reshape(-1,3);o0=len(vv);vv+=[(x,-.164-.104*(.30+y)-.006,.30+y) for x,y in A];ff+=[tuple(int(k)+o0 for k in f) for f in F]
    obj('m',vv,ff,gelb,False)
    for k in range(64):
        x=r.uniform(-.55,.55);y=r.uniform(-.06,.15);h=r.uniform(1.0,1.75)-abs(x)*.35;b=.047;o=obj('fr',[(-b,-b,0),(b,-b,0),(b,b,0),(-b,b,0),(-b,-b,h),(b,-b,h),(b,b,h),(-b,b,h)],[(0,1,2,3)[::-1],(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],p,False);o.location=(x*.75,y,.25);o.rotation_euler=(r.uniform(-.02,.10),x*.30+r.uniform(-.13,.13),r.uniform(0,1.5));m=o.modifiers.new('b','BEVEL');m.width=.012;m.segments=2
    kamera(s,(0,-6.4,1.5),.95,72);aus(s,'pommes')
def becher(n,farbe,flat=False,eis=False):
    s=szene();pa=mat('pa',farbe,.35);we=mat('we',(.93,.92,.9),.3);de=mat('de',(.85,.87,.88),.12,tr=.6);st=mat('st',(.6,.02,.02),.35);ge=mat('ge',(.95,.55,.02),.4);r=.52
    if eis:
        cr=mat('cr',(.95,.90,.80),.35,.5);so=mat('so',(.12,.035,.01),.15);dreh('b',[(.36,0),(.38,.02),(.56,.72),(.60,.74),(.58,.76)],pa);P=[]
        for i in range(44):
            t=i/43;R_=.54*(1-t)**.8*(1+.10*math.sin(t*math.pi*9))+.01;P.append((R_,.72+t*.95))
        dreh('e',P,cr,64,lambda x,y,q,a,i:(x*(1+.07*math.sin(6*a+i*.28)),y*(1+.07*math.sin(6*a+i*.28)),q),1);dreh('so',[(.001+.42*(1-t)**.7,1.02+t*.67) for t in np.linspace(0,1,14)],so,64,lambda x,y,q,a,i:(x*(1.05+.10*math.sin(6*a+q*7)),y*(1.05+.10*math.sin(6*a+q*7)),q-(i==0)*.12*(1+math.sin(5*a))),1);kamera(s,(0,-6.4,1.7),.80,74)
    else:
        dreh('b',[(.40,0),(.42,.02),(r,1.36)],pa);dreh('ring',[(.415,.30),(.444,.302),(.485,.80),(.47,.802)],we if farbe[0]>.4 else ge)
        if flat:dreh('d',[(r+.03,1.34),(r+.045,1.36),(r+.04,1.42),(r-.02,1.47),(r-.06,1.55),(r-.09,1.56)],we)
        else:
            dreh('d',[(r+.03,1.34),(r+.045,1.36),(r+.04,1.42),(r-.02,1.44),(r-.05,1.42),(.001,1.42)],we);dreh('s',[(.035,1.3),(.035,2.15)],st,20).rotation_euler=(.0,.14,0)
        kamera(s,(0,-6.4,1.9),.98,72)
    aus(s,n)
if __name__=='__main__':
    burger(1);burger(2);pommes();becher('cola',(.60,.012,.012));becher('kaffee',(.10,.05,.03),True);becher('eis',(.93,.92,.9),eis=True)
