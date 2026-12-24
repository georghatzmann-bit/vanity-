#!/usr/bin/env python3
"""Schoene Bilder eines fertigen Mopeds mit Blender (Cycles). Liest das gebackene GLB, baut also nichts neu.
  nice -n 15 python3 blender/moped_render.py s51 --bild=v34,rechts,motor --out=/pfad/s51_ [--farben=lack:#7a1512,lack2:#c9ccd0,felge:#d0d2d4,sitz:#18181a]
      [--v=auspuff:hoch] [--ort=studio|strasse] [--groesse=1600x1000] [--spp=96] [--blick=x,y,z:x,y,z:brennweite] [--glb=andere_datei.glb] [--lackrau=.5 --lackklar=0 fuer matten Lack]
Achsen wie beim Bauen: Meter, x = rechts, y = vorn, z = oben. Ansichten: siehe ANSICHT. Speicher etwa 1,5 GB, 1-4 Minuten je Bild.
Werkstoffe kommen aus PALETTE in game/scripts/bike/bike_visual.gd, Abziehbilder aus tex/dekor_<id>.png (UV2), Anzeige aus tex/tacho_<id>.png."""
import math,os,re,sys,warnings
warnings.filterwarnings('ignore',category=DeprecationWarning)
import numpy as np
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));MOP=ROOT+'/game/assets/models/mopeds/'
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
ANSICHT={ # Kamera, Blickpunkt, Brennweite (36-mm-Film)
'rechts':((3.9,.0,.78),(0,.0,.54),72),'links':((-3.9,.0,.78),(0,.0,.54),72),'v34':((2.35,2.75,1.05),(.04,.06,.57),52),'v34l':((-2.35,2.75,1.05),(-.04,.06,.57),52),'h34':((2.35,-2.75,1.10),(.04,-.06,.57),52),'h34l':((-2.35,-2.75,1.10),(-.04,-.06,.57),52),
'vorn':((.35,3.7,.95),(0,0,.60),72),'heck':((.55,-3.6,.95),(0,0,.60),72),'motor':((1.25,.42,.62),(.02,-.02,.40),62),'motorl':((-1.25,.42,.62),(-.02,-.02,.40),62),'rad':((1.15,1.35,.55),(0,.62,.33),62),'radh':((1.25,-1.35,.60),(0,-.62,.36),62),
'cockpit':((0,-.62,1.47),(0,.33,.98),36),'schrift':((-1.35,.30,.92),(-.05,-.08,.74),70),'schriftr':((1.35,.30,.92),(.05,-.08,.74),70),'tief':((1.75,2.35,.30),(0,.10,.50),40)}
GRUND={'reifen':'strasse','felgen':'stock'}
KORN={'motor':(260,.22),'rippen':(300,.30),'zinkguss':(420,.16),'grauguss':(320,.28),'plastik':(900,.16),'kasten':(700,.22),'gummi':(700,.14),'gummi_flex':(700,.12),'reifen':(420,.16),'sitz':(330,.16),'gabelalu':(500,.06),'naht':(240,.2)}
def srgb(h):h=h.lstrip('#');return [((int(h[i:i+2],16)/255+.055)/1.055)**2.4 if int(h[i:i+2],16)>10 else int(h[i:i+2],16)/255/12.92 for i in(0,2,4)]
def palette():
    """[(name,rgb linear,metall,rauheit)] in der Reihenfolge der Palettennummern"""
    t=open(ROOT+'/game/scripts/bike/bike_visual.gd',encoding='utf8').read();t=t[t.index('const PALETTE'):];t=t[:t.index('const ANBAU')];r=[]
    for m in re.finditer(r'\[Color\(([^)]*)\),([^\]]*)\]?\]?,?\s*#\s*(\w+)',t):
        c=[float(x) for x in m[1].split(',')];z=[float(x) for x in m[2].replace(']','').split(',') if x.strip()];r.append((m[3],[((x+.055)/1.055)**2.4 if x>.04045 else x/12.92 for x in c],z[0],z[1]))
    return r
class Bild:
    def __init__(s,o):
        import bpy
        s.bpy=bpy;s.o=o;bpy.ops.wm.read_factory_settings(use_empty=True)
        try:import addon_utils;addon_utils.enable('io_scene_gltf2')
        except Exception as e:print('gltf',e)
        s.id=o['id'];s.pal=palette();s.farben=dict(lack='#7a1512',lack2='#c9ccd0',felge='#d3d5d8',sitz='#19191b');s.farben.update(kv.split(':') for kv in o.get('farben','').split(',') if ':' in kv);s.m={};s.laden()
    # ------------------------------------------------------------ Werkstoffe
    def stoff(s,n,rgb,me,ro,klar=0.,tex=None,durch=0.,licht=None,korn=None,staub=.0):
        """Principled mit Kornstruktur, Staub in den Fugen (COLOR.g) und auf Wunsch einem Abziehbild auf UV2"""
        if n in s.m:return s.m[n]
        m=s.bpy.data.materials.new(n);m.use_nodes=True;t=m.node_tree;b=t.nodes['Principled BSDF'];L=t.links.new;I=b.inputs;I['Metallic'].default_value=me;I['Roughness'].default_value=ro;I['Coat Weight'].default_value=klar;I['Coat Roughness'].default_value=.03
        rg=t.nodes.new('ShaderNodeRGB');rg.outputs[0].default_value=(*rgb,1);aus=rg.outputs[0]
        if tex:
            uv=t.nodes.new('ShaderNodeUVMap');uv.uv_map=tex[1];im=t.nodes.new('ShaderNodeTexImage');im.image=s.bpy.data.images.load(tex[0]);im.extension='CLIP';im.interpolation='Cubic';q=uv.outputs[0]
            if tex[2]:
                mp=t.nodes.new('ShaderNodeMapping');mp.inputs['Scale'].default_value=(tex[2][0],tex[2][1],1);mp.inputs['Location'].default_value=(tex[2][2],tex[2][3],0);L(q,mp.inputs[0]);q=mp.outputs[0]
            L(q,im.inputs[0]);mx=t.nodes.new('ShaderNodeMix');mx.data_type='RGBA';L(im.outputs['Alpha'],mx.inputs[0]);L(aus,mx.inputs[6]);L(im.outputs['Color'],mx.inputs[7]);aus=mx.outputs[2]
        if staub>0:
            ca=t.nodes.new('ShaderNodeVertexColor');ca.layer_name='Color';se=t.nodes.new('ShaderNodeSeparateColor');L(ca.outputs[0],se.inputs[0]);inv=t.nodes.new('ShaderNodeMath');inv.operation='SUBTRACT';inv.inputs[0].default_value=1;L(se.outputs[1],inv.inputs[1])
            no=t.nodes.new('ShaderNodeTexNoise');no.inputs['Scale'].default_value=22;no.inputs['Detail'].default_value=6;tc=t.nodes.new('ShaderNodeTexCoord');L(tc.outputs['Object'],no.inputs['Vector']);mu=t.nodes.new('ShaderNodeMath');mu.operation='MULTIPLY_ADD';L(no.outputs[0],mu.inputs[0]);mu.inputs[1].default_value=staub*.35;L(inv.outputs[0],mu.inputs[2])
            sk=t.nodes.new('ShaderNodeMath');sk.operation='MULTIPLY';sk.use_clamp=True;L(mu.outputs[0],sk.inputs[0]);sk.inputs[1].default_value=staub;ms=t.nodes.new('ShaderNodeMix');ms.data_type='RGBA';L(sk.outputs[0],ms.inputs[0]);L(aus,ms.inputs[6]);ms.inputs[7].default_value=(.115,.098,.078,1);aus=ms.outputs[2]
        L(aus,I['Base Color'])
        if korn:
            tc=t.nodes.new('ShaderNodeTexCoord');no=t.nodes.new('ShaderNodeTexNoise');no.inputs['Scale'].default_value=korn[0];no.inputs['Detail'].default_value=3;bu=t.nodes.new('ShaderNodeBump');bu.inputs['Strength'].default_value=korn[1];bu.inputs['Distance'].default_value=.0006;L(tc.outputs['Object'],no.inputs['Vector']);L(no.outputs[0],bu.inputs['Height']);L(bu.outputs[0],I['Normal'])
        if durch:I['Transmission Weight'].default_value=durch;I['IOR'].default_value=1.45 if durch<1 else 1.1
        if licht:I['Emission Color'].default_value=(*licht[0],1);I['Emission Strength'].default_value=licht[1]
        s.m[n]=m;return m
    def werkstoff(s,n):
        T=MOP+'tex/';f=lambda k:srgb(s.farben[k])
        for i,(k,c,me,ro) in enumerate(s.pal):
            if n==f'pal_{i}' and k in('felge','sitz'):return s.werkstoff(k)          # diese beiden Farben waehlt der Spieler
            if n==f'pal_{i}':return s.stoff(k,c,me,ro,.55 if k in('schwarz','feder') else 0,korn=KORN.get(k),staub=.55 if k in('reifen','gummi','motor','rippen','kasten','plastik','zinkguss','kette') else .3)
        dek=T+f'dekor_{s.id}.png'
        if n=='lack':return s.stoff(n,f('lack'),0,float(s.o.get('lackrau',.30)),float(s.o.get('lackklar',1)),(dek,'UVMap.001',None) if os.path.exists(dek) and s.o.get('dekor','1')!='0' else None,staub=.12)
        if n=='lack2':return s.stoff(n,f('lack2'),.35,.32,.7,staub=.12)
        if n=='felge':return s.stoff(n,f('felge'),float(s.o.get('felgemetall',.9)),.26,.2,staub=.2)
        if n=='sitz':return s.stoff(n,f('sitz'),0,.42,korn=KORN['sitz'],staub=.15)
        if n=='glas':return s.stoff(n,(1,1,1),0,.01,durch=1.)
        if n=='licht_vorn':return s.stoff(n,(.86,.88,.9),1,.08,licht=((1,.95,.85),float(s.o.get('licht',0))))
        if n=='licht_hinten':return s.stoff(n,(.42,.012,.008),0,.10,.6,durch=.35)
        if n=='blinker':return s.stoff(n,(.80,.20,.012),0,.10,.6,durch=.35)
        if n=='tacho':
            e=T+f'tacho_{s.id}.png';w=(e,'UVMap',None) if os.path.exists(e) else (T+'tacho.png','UVMap',(.5,1,0,0));return s.stoff(n,(.02,.02,.02),0,.35,.4,w,licht=None)
        if n=='schild':return s.stoff(n,(.82,.82,.80),0,.35,.3)
        if n=='carbon':return s.stoff(n,(.018,.018,.02),0,.28,1)
        if n=='unterlicht':return s.stoff(n,(.02,.02,.02),0,.3)
        print('  unbekannter Werkstoff',n);return s.stoff(n,(.5,.5,.5),0,.5)
    # ------------------------------------------------------------ Modell
    def laden(s):
        bpy=s.bpy;v=dict(GRUND);v.update(kv.split(':') for kv in s.o.get('v','').split(',') if ':' in kv);bpy.ops.import_scene.gltf(filepath=s.o.get('glb',MOP+s.id+'.glb'));n=0
        def zeigen(k):
            q=k.split('.')[0].split('__');return not(len(q)>1 and q[1]!=v.get(q[0],'stock')) and not k.endswith('__arm')
        for ob in list(bpy.data.objects):
            if ob.type!='MESH':continue
            if not zeigen(ob.name):ob.hide_render=True;continue
            me=ob.data;alt=[x.name.split('.')[0] if x else '' for x in me.materials];mi=np.zeros(len(me.polygons),np.int32);me.polygons.foreach_get('material_index',mi);ls=np.zeros(len(me.polygons),np.int32);me.polygons.foreach_get('loop_start',ls)
            na=np.array(alt,object)[mi].astype(object);ca=next((a for a in me.color_attributes),None)
            if ca is not None and 'teil' in alt:
                a=np.zeros(len(ca.data)*4,np.float32);ca.data.foreach_get('color',a);a=a.reshape(-1,4)[:,3];lv=np.zeros(len(me.loops),np.int32);me.loops.foreach_get('vertex_index',lv);ix=ls if ca.domain=='CORNER' else lv[ls];w=na=='teil';na[w]=[f'pal_{int(round(x*255))}' for x in a[ix][w]]
                if ca.name!='Color':ca.name='Color'
            namen=sorted(set(na));me.materials.clear()
            for k in namen:me.materials.append(s.werkstoff(k))
            me.polygons.foreach_set('material_index',np.array([namen.index(k) for k in na],np.int32));me.update();n+=len(me.polygons)
        print('Dreiecke sichtbar',n)
    # ------------------------------------------------------------ Umgebung
    def flaeche(s,ort,ziel,b,h,p,farbe=(1,1,1),sichtbar=False):
        from mathutils import Vector
        l=s.bpy.data.lights.new('a','AREA');l.shape='RECTANGLE';l.size=b;l.size_y=h;l.energy=p;l.color=farbe;o=s.bpy.data.objects.new('a',l);o.location=ort;o.rotation_euler=(Vector(ziel)-Vector(ort)).to_track_quat('-Z','Y').to_euler();o.visible_camera=sichtbar;s.bpy.context.collection.objects.link(o)
    def szene(s):
        bpy=s.bpy;sc=bpy.context.scene;sc.render.engine='CYCLES';c=sc.cycles;c.device='CPU';c.samples=int(s.o.get('spp',96));c.use_adaptive_sampling=True;c.adaptive_threshold=.02;c.use_denoising=True;c.denoiser='OPENIMAGEDENOISE';c.max_bounces=8;c.transparent_max_bounces=10;c.caustics_reflective=False;c.caustics_refractive=False;sc.render.threads_mode='FIXED';sc.render.threads=int(s.o.get('kerne',3))
        w,h=[int(x) for x in s.o.get('groesse','1600x1000').split('x')];sc.render.resolution_x=w;sc.render.resolution_y=h;sc.render.film_transparent=False;sc.view_settings.view_transform=s.o.get('farbraum','Khronos PBR Neutral');sc.view_settings.exposure=float(s.o.get('hell',.0 if s.o.get('ort','studio')=='studio' else 0));W=bpy.data.worlds.new('w');sc.world=W;W.use_nodes=True;nt=W.node_tree;bg=nt.nodes['Background']
        me=bpy.data.meshes.new('boden');me.from_pydata([(-80,-80,0),(80,-80,0),(80,80,0),(-80,80,0)],[],[(0,1,2,3)]);bo=bpy.data.objects.new('boden',me);bpy.context.collection.objects.link(bo);m=bpy.data.materials.new('boden');m.use_nodes=True;t=m.node_tree;p=t.nodes['Principled BSDF'];L=t.links.new;me.materials.append(m);tc=t.nodes.new('ShaderNodeTexCoord')
        def rausch(sk,de=6):
            n=t.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=sk;n.inputs['Detail'].default_value=de;L(tc.outputs['Object'],n.inputs['Vector']);return n
        ra=t.nodes.new('ShaderNodeValToRGB');e=ra.color_ramp.elements;bu=t.nodes.new('ShaderNodeBump')
        if s.o.get('ort','studio')=='strasse':
            sky=nt.nodes.new('ShaderNodeTexSky')
            for k,v in dict(sky_type='MULTIPLE_SCATTERING',sun_elevation=math.radians(32),sun_rotation=math.radians(38),sun_size=math.radians(1.2),sun_intensity=.45,air_density=1.2).items():
                try:setattr(sky,k,v)
                except Exception as x:print('  Himmel',k,x)
            nt.links.new(sky.outputs[0],bg.inputs[0]);bg.inputs[1].default_value=.22
            vo=t.nodes.new('ShaderNodeTexVoronoi');vo.inputs['Scale'].default_value=130;L(tc.outputs['Object'],vo.inputs['Vector']);L(vo.outputs['Color'],ra.inputs[0]);e[0].color=(.030,.030,.031,1);e[1].color=(.13,.128,.122,1);L(vo.outputs['Distance'],bu.inputs['Height']);bu.inputs['Strength'].default_value=.55;bu.inputs['Distance'].default_value=.004;p.inputs['Roughness'].default_value=.80
        else:
            bg.inputs[0].default_value=(.50,.52,.56,1);bg.inputs[1].default_value=.16;n=rausch(1.3);L(n.outputs[0],ra.inputs[0]);e[0].position=.3;e[1].position=.75;e[0].color=(.060,.062,.066,1);e[1].color=(.105,.107,.112,1);n2=rausch(60);L(n2.outputs[0],bu.inputs['Height']);bu.inputs['Strength'].default_value=.10;bu.inputs['Distance'].default_value=.002;p.inputs['Roughness'].default_value=.34
            wa=bpy.data.meshes.new('wand');a=np.linspace(0,2*math.pi,97);wa.from_pydata([(9*math.cos(q),9*math.sin(q),z) for z in(-.01,7) for q in a[:-1]],[],[(i,(i+1)%96,96+(i+1)%96,96+i) for i in range(96)]);wo=bpy.data.objects.new('wand',wa);bpy.context.collection.objects.link(wo);wm=bpy.data.materials.new('wand');wm.use_nodes=True;wm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.13,.135,.145,1);wm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.9;wa.materials.append(wm)
            s.flaeche((0,0,3.1),(0,0,0),1.1,3.4,150);s.flaeche((3.3,1.0,1.5),(0,0,.55),.7,2.4,95,(1,.97,.93));s.flaeche((-3.3,1.0,1.5),(0,0,.55),.7,2.4,95,(.93,.96,1));s.flaeche((1.6,-3.4,1.7),(0,0,.6),.9,1.8,80);s.flaeche((-1.4,3.7,1.6),(0,0,.6),1.4,1.2,55);s.flaeche((0,7.5,3.2),(0,9,1.2),6,2,60);s.flaeche((0,-7.5,3.2),(0,-9,1.2),6,2,60);s.flaeche((7.5,0,3.2),(9,0,1.2),6,2,60);s.flaeche((-7.5,0,3.2),(-9,0,1.2),6,2,60)
        L(ra.outputs[0],p.inputs['Base Color']);L(bu.outputs[0],p.inputs['Normal'])
    def schuss(s,name,cam,look,lens):
        from mathutils import Vector
        bpy=s.bpy;c=bpy.data.cameras.new('c');c.lens=lens;c.clip_start=.01;c.dof.use_dof=True;c.dof.aperture_fstop=11 if lens>45 else 8;c.dof.focus_distance=(Vector(look)-Vector(cam)).length*.97;o=bpy.data.objects.new('c',c);bpy.context.collection.objects.link(o);o.location=cam;o.rotation_euler=(Vector(look)-Vector(cam)).to_track_quat('-Z','Y').to_euler();bpy.context.scene.camera=o;bpy.context.scene.render.filepath=s.o.get('out','/tmp/')+name+'.png';bpy.ops.render.render(write_still=True);print('Bild',bpy.context.scene.render.filepath,flush=True)
if __name__=='__main__':
    o={x.split('=')[0].lstrip('-'):x.split('=',1)[1] if '=' in x else '1' for x in sys.argv[2:]};o['id']=sys.argv[1];B=Bild(o);B.szene()
    for k in [x for x in o.get('bild','v34' if 'blick' not in o else '').split(',') if x]:B.schuss(k,*ANSICHT[k])
    if 'blick' in o:c,l,f=o['blick'].split(':');B.schuss('blick',[float(x) for x in c.split(',')],[float(x) for x in l.split(',')],float(f))
