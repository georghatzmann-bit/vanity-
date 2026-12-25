#!/usr/bin/env python3
"""Bilder fuer die Buehne des Launchers (setup/Buehne.cs): die Mopeds des Spiels im dunklen Studio, Blender Cycles.
Je Szene kommen aus EINEM Rechengang vier Bilder, jedes nur mit einem Licht, dazu ein Tiefenbild. Der Launcher mischt sie live:
  grund   schwaches Licht im Raum, kalte Kanten        streif  Leuchten ueber Lack und Chrom
  strich  die zwei schraegen Roehren im Hintergrund    lampe   Scheinwerfer und sein Kegel
  python3 kunst/buehne.py s51 beta --arbeit=ORDNER [--gb=1920] [--proben=96] [--faeden=2] [--nur=1]     rechnen (vorhandene werden uebersprungen)
  python3 kunst/buehne.py --mischen=ORDNER/s51         Vorschau aus den fertigen Bildern (JPG daneben)
Packen: kunst/buehne_packen.py"""
import os, sys, math, json, time
import numpy as np
HIER = os.path.dirname(os.path.abspath(__file__)); WURZEL = os.path.dirname(os.path.dirname(HIER)); sys.path.insert(0, WURZEL + "/blender")
WORT = [a for a in sys.argv[1:] if not a.startswith("--")]; OPT = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "1") for a in sys.argv[1:] if a.startswith("--"))
ARBEIT = OPT.get("arbeit", "/tmp/zt_buehne"); GRUPPEN = ("grund", "streif", "strich", "lampe")
AMBER = (1.0, .46, .085); KALT = (.55, .74, 1.0); WEISS = (1.0, .955, .90); LAMPE = (1.0, .78, .50)
DUNKEL = dict(farben="lack:#17181b,lack2:#0c0d0f,felge:#141416,sitz:#121213", lackrau=".42", lackklar=".25", felgemetall=".3", v="reifen:gelaende")
# Szene: Modell, Farben, Kamera, Blick, Brennweite, Verschiebung des Motivs (nach rechts, nach oben), Schaerfepunkt, Blende; strich = (Bildort x, y, Abstand hinter dem Moped)
SZENEN = {
 "s51":      dict(id="s51", o=dict(farben="lack:#a3140f,lack2:#c9ccd0,felge:#d3d5d8,sitz:#151517"), ort=(2.75, 2.15, .62), blick=(0, .05, .56), mm=44, sx=-.150, sy=-.050, scharf=(.10, .45, .62), blende=5.0, strich=(.405, .52)),
 "beta":     dict(id="beta", o=dict(farben="lack:#541EC4,lack2:#f0f0ee,felge:#1c1c1e,sitz:#151515"), ort=(2.85, 2.35, .72), blick=(0, .02, .60), mm=42, sx=-.150, sy=-.050, scharf=(.10, .45, .75), blende=5.0, strich=(.405, .52)),
 "eride":    dict(id="eride", o=DUNKEL, ort=(2.75, 2.20, .70), blick=(0, .02, .58), mm=43, sx=-.150, sy=-.050, scharf=(.10, .45, .72), blende=5.0, strich=(.405, .52), rand=1.15),
 "schwalbe": dict(id="schwalbe", o=dict(farben="lack:#7fb0c6,lack2:#17181a,felge:#d0d0d0,sitz:#2a2220"), ort=(2.75, 2.15, .66), blick=(0, .05, .55), mm=43, sx=-.150, sy=-.050, scharf=(.10, .45, .62), blende=5.0, strich=(.405, .52)),
 # Grossaufnahmen fuer den Startfilm, dieselben Bilder liegen spaeter hinter den ruhigen Seiten
 "motor":    dict(id="s51", o=dict(farben="lack:#a3140f,lack2:#c9ccd0,felge:#d3d5d8,sitz:#151517"), ort=(.92, .46, .47), blick=(.03, .11, .375), mm=54, sx=-.13, sy=0, scharf=(.11, .12, .40), blende=2.2, nah="motor"),
 "kopf":     dict(id="s51", o=dict(farben="lack:#a3140f,lack2:#c9ccd0,felge:#d3d5d8,sitz:#151517"), ort=(.70, 1.62, .74), blick=(0, .42, .80), mm=58, sx=-.12, sy=0, scharf=(.04, .56, .83), blende=2.4, nah="kopf"),
}

def szene(name):
    import bpy, mathutils, moped_render as mr
    V = mathutils.Vector; z = SZENEN[name]; o = dict(z["o"]); o["id"] = z["id"]
    class B(mr.Bild):
        def stoff(s, n, rgb, me, ro, klar=0., tex=None, durch=0., licht=None, korn=None, staub=.0):
            staub *= .35                                          # Schaustueck: fast ohne Staub
            if n.startswith("pal_") and z["id"] == "eride" and s.pal[int(n[4:])][0] == "edelstahl": rgb, me, ro = mr.srgb("#6b5638"), 1., .26
            m = mr.Bild.stoff(s, n, rgb, me, ro, klar, tex, durch, None, korn, staub)
            if n == "tacho":                                      # Anzeige leuchtet ganz leicht
                b = m.node_tree.nodes["Principled BSDF"]; q = b.inputs["Base Color"].links[0].from_socket; m.node_tree.links.new(q, b.inputs["Emission Color"]); b.inputs["Emission Strength"].default_value = .25
            return m
    b = B(o); sc = bpy.context.scene; vl = bpy.context.view_layer
    for g in GRUPPEN: vl.lightgroups.add(name=g)
    gb = int(OPT.get("gb", 1920)); sc.render.resolution_x = gb; sc.render.resolution_y = gb * 9 // 16; sc.render.engine = "CYCLES"; c = sc.cycles; c.device = "CPU"; c.samples = int(OPT.get("proben", 96)); c.use_adaptive_sampling = True; c.adaptive_threshold = .02; c.adaptive_min_samples = 16
    c.use_denoising = False; vl.cycles.denoising_store_passes = True; vl.use_pass_z = True; c.max_bounces = 5; c.glossy_bounces = 4; c.diffuse_bounces = 2; c.transmission_bounces = 5; c.transparent_max_bounces = 8; c.caustics_reflective = False; c.caustics_refractive = False; c.sample_clamp_indirect = 4; c.blur_glossy = .4; c.seed = 7
    sc.render.threads_mode = "FIXED"; sc.render.threads = int(OPT.get("faeden", 2)); sc.render.film_transparent = False
    W = bpy.data.worlds.new("w"); sc.world = W; W.use_nodes = True; bg = W.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.35, .48, .75, 1); bg.inputs[1].default_value = .012; W.lightgroup = "grund"

    def baum(n, farbe, rau):
        m = bpy.data.materials.new(n); m.use_nodes = True; t = m.node_tree; p = t.nodes["Principled BSDF"]; p.inputs["Base Color"].default_value = (*farbe, 1); p.inputs["Roughness"].default_value = rau; return m, t, p
    # Boden: dunkler, stellenweise feuchter Estrich. Wand: matt, weit hinten
    def platte(n, p4, m): me = bpy.data.meshes.new(n); me.from_pydata(p4, [], [(0, 1, 2, 3)]); me.materials.append(m); ob = bpy.data.objects.new(n, me); bpy.context.collection.objects.link(ob); return ob
    m, t, p = baum("boden", (.020, .021, .024), .4); tc = t.nodes.new("ShaderNodeTexCoord"); no = t.nodes.new("ShaderNodeTexNoise"); no.inputs["Scale"].default_value = 1.9; no.inputs["Detail"].default_value = 7; t.links.new(tc.outputs["Object"], no.inputs["Vector"])
    mr2 = t.nodes.new("ShaderNodeMapRange"); mr2.inputs[1].default_value = .40; mr2.inputs[2].default_value = .64; mr2.inputs[3].default_value = .10; mr2.inputs[4].default_value = .42; t.links.new(no.outputs[0], mr2.inputs[0]); t.links.new(mr2.outputs[0], p.inputs["Roughness"])
    n2 = t.nodes.new("ShaderNodeTexNoise"); n2.inputs["Scale"].default_value = 90; n2.inputs["Detail"].default_value = 4; t.links.new(tc.outputs["Object"], n2.inputs["Vector"]); bu = t.nodes.new("ShaderNodeBump"); bu.inputs["Strength"].default_value = .10; bu.inputs["Distance"].default_value = .003; t.links.new(n2.outputs[0], bu.inputs["Height"]); t.links.new(bu.outputs[0], p.inputs["Normal"])
    platte("boden", [(-14, -14, 0), (14, -14, 0), (14, 14, 0), (-14, 14, 0)], m)

    def licht(gruppe, ort, ziel, sx, sy, watt, farbe, roll=0, art="AREA", blank=True):
        l = bpy.data.lights.new("l", art); l.energy = watt; l.color = farbe; ob = bpy.data.objects.new("l", l); bpy.context.collection.objects.link(ob); ob.visible_camera = False; ob.lightgroup = gruppe; ob.visible_glossy = blank
        if art == "AREA": l.shape = "RECTANGLE"; l.size = sx; l.size_y = sy
        q = (V(ziel) - V(ort)).to_track_quat("-Z", "Y"); ob.location = ort; ob.rotation_mode = "QUATERNION"; ob.rotation_quaternion = q @ mathutils.Quaternion((0, 0, 1), math.radians(roll)); return ob
    ort, blick = V(z["ort"]), V(z["blick"]); vor = (blick - ort).normalized(); rechts = vor.cross(V((0, 0, 1))).normalized(); hoch = rechts.cross(vor)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); bpy.context.collection.objects.link(co); sc.camera = co; co.location = ort; co.rotation_euler = (blick - ort).to_track_quat("-Z", "Y").to_euler(); cam.lens = z["mm"]; cam.shift_x = z["sx"]; cam.shift_y = z["sy"]; cam.clip_start = .01; cam.dof.use_dof = True; cam.dof.aperture_blades = 7; cam.dof.aperture_fstop = z["blende"]; cam.dof.focus_distance = (V(z["scharf"]) - ort).dot(vor)
    def punkt(u, v, d):
        """Ort im Raum: Bildstelle u, v (0..1, v nach unten), d Meter vor der Kamera"""
        x = (u - .5 + cam.shift_x) * 36 / cam.lens * d; y = ((.5 - v) * 9 / 16 + cam.shift_y) * 36 / cam.lens * d; return ort + vor * d + rechts * x + hoch * y

    nah = z.get("nah"); rand = z.get("rand", 1.)
    if not nah:
        # hinter dem Moped eine matte Wand, die man nur als Schimmer sieht
        m, t, p = baum("wand", (.055, .06, .07), .85); d = 8.2; e = [punkt(u, v, d) for u, v in ((-.6, 1.4), (1.6, 1.4), (1.6, -.7), (-.6, -.7))]; platte("wand", [tuple(x) for x in e], m)
        licht("grund", tuple(punkt(.74, -.25, 7.0)), tuple(punkt(.70, .42, d)), 3.2, .5, 46 , KALT)
        licht("grund", (-1.7, -1.5, 1.7), (0, .05, .55), .35, 2.2, 95 * rand, KALT); licht("grund", (-1.9, 1.7, 1.1), (0, .2, .5), .25, 1.8, 40 * rand, KALT); licht("grund", (.3, 0, 3.0), (0, 0, .4), .5, 2.6, 20 * rand, (.8, .88, 1))
        # Leuchten: lange schmale Kaesten, die sich in Chrom und Lack spiegeln
        licht("streif", (-.25, .05, 2.25), (.02, .05, .5), .34, 2.8, 92 * rand, WEISS); licht("streif", (2.5, -.9, 1.25), (.05, -.05, .5), .12, 2.2, 54 * rand, WEISS, 90); licht("streif", (1.3, 2.9, .55), (.05, .5, .5), .10, 1.5, 26 * rand, WEISS, 80); licht("streif", (1.9, -2.6, .5), (0, -.5, .45), .5, .9, 40 * rand, AMBER)
        # die zwei schraegen Roehren, wie der Strich im Schriftzug
        for i, (du, br, la) in enumerate(((0, .052, 2.45), (.050, .022, 1.9))):
            u, v = z["strich"]; d = 5.6; mi = punkt(u + du, v - .17 - i * .035, d); a = math.radians(14); r = rechts * math.cos(a) + hoch * -math.sin(a) * 1; s = rechts * math.sin(a) + hoch * math.cos(a); r = s.cross(vor) * -1
            q = [mi + r * (x * br / 2) + s * (y * la / 2) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))]; m, t, p = baum("roehre%d" % i, (0, 0, 0), 1); p.inputs["Emission Color"].default_value = (*AMBER, 1); p.inputs["Emission Strength"].default_value = 5.5 if i == 0 else 4.2; platte("roehre%d" % i, [tuple(x) for x in q], m).lightgroup = "strich"
        # dasselbe Licht nochmal gross und unsichtbar, damit der Schein das Moped von hinten trifft
        licht("strich", tuple(punkt(z["strich"][0], .40, 5.3)), (0, 0, .5), .25, 2.6, 130 * rand, AMBER, 14, blank=False); licht("strich", tuple(punkt(z["strich"][0] + .02, .3, 6.4)), tuple(punkt(z["strich"][0] + .04, .42, 8.2)), .3, 2.6, 60, AMBER, 14, blank=False)
    elif nah == "motor":
        licht("grund", (-.95, .75, .95), (0, .1, .42), .30, 1.6, 34, KALT); licht("grund", (.2, -.9, 1.2), (0, .1, .4), .3, 1.2, 10, KALT); licht("streif", (.45, .15, 1.6), (.05, .1, .4), .10, 2.4, 30, WEISS); licht("streif", (1.25, -.45, .78), (.05, .1, .4), .06, 1.7, 9, WEISS, 90); licht("strich", (.55, 1.05, .10), (0, .15, .36), .30, .5, 13, AMBER); licht("strich", (-.7, -.6, .55), (0, 0, .4), .1, 1.2, 14, AMBER, 14)
    else:
        licht("grund", (-1.0, .35, 1.05), (0, .4, .78), .30, 1.6, 34, KALT); licht("grund", (.1, -.6, 1.7), (0, .3, .8), .3, 1.2, 12, KALT); licht("streif", (.12, .45, 1.8), (0, .42, .8), .10, 2.2, 26, WEISS); licht("streif", (1.25, .85, .95), (0, .45, .75), .06, 1.7, 12, WEISS, 90); licht("strich", (.70, -.45, .55), (0, .1, .62), .3, .5, 15, AMBER); licht("strich", (-.9, .9, .6), (0, .4, .7), .1, 1.2, 12, AMBER, 14)

    # Scheinwerfer: heller Kern, der zum Rand abfaellt, dazu der Kegel auf dem Boden
    kopf = bpy.data.objects.get("light_head"); vl.update(); kv = kopf.matrix_world.translation.copy() if kopf else V((0, .5, .8)); mv = b.m.get("licht_vorn")
    if mv:
        nt = mv.node_tree; p = nt.nodes["Principled BSDF"]; p.inputs["Emission Color"].default_value = (*LAMPE, 1); g = nt.nodes.new("ShaderNodeNewGeometry"); a = nt.nodes.new("ShaderNodeVectorMath"); a.operation = "DISTANCE"; a.inputs[1].default_value = kv; nt.links.new(g.outputs["Position"], a.inputs[0]); k = nt.nodes.new("ShaderNodeMapRange"); k.interpolation_type = "SMOOTHERSTEP"
        k.inputs[1].default_value = .006; k.inputs[2].default_value = .075; k.inputs[3].default_value = 20 if nah else 34; k.inputs[4].default_value = .42 if nah else 1.4; nt.links.new(a.outputs["Value"], k.inputs[0]); nt.links.new(k.outputs[0], p.inputs["Emission Strength"])
    for ob in bpy.data.objects:
        if ob.type == "MESH" and ob.name.startswith("scheinwerfer"): ob.lightgroup = "lampe"
        elif ob.type == "MESH" and not ob.lightgroup: ob.lightgroup = "grund"
    sp = licht("lampe", (kv.x + .03, kv.y + .17, kv.z), (kv.x + .55, kv.y + .80, 0), 0, 0, 520 if not nah else 120, LAMPE, 0, "SPOT"); sp.data.spot_size = 1.05; sp.data.spot_blend = .8; sp.data.shadow_soft_size = .06

    # Rechnen: jedes Licht fuer sich entrauschen
    g = bpy.data.node_groups.new("c", "CompositorNodeTree"); sc.compositing_node_group = g; rl = g.nodes.new("CompositorNodeRLayers"); f = g.nodes.new("CompositorNodeOutputFile"); f.directory = ARBEIT; f.file_name = name + "_"; f.format.media_type = "IMAGE"; f.format.file_format = "OPEN_EXR"; f.format.color_depth = "16"; f.format.exr_codec = "ZIP"
    for q in GRUPPEN:
        d = g.nodes.new("CompositorNodeDenoise"); g.links.new(rl.outputs["Combined_" + q], d.inputs["Image"]); g.links.new(rl.outputs["Denoising Albedo"], d.inputs["Albedo"]); g.links.new(rl.outputs["Denoising Normal"], d.inputs["Normal"]); f.file_output_items.new("RGBA", q); g.links.new(d.outputs[0], f.inputs[q])
    f.file_output_items.new("FLOAT", "tiefe"); g.links.new(rl.outputs["Depth"], f.inputs["tiefe"])
    from bpy_extras.object_utils import world_to_camera_view as wc
    vl.update(); q = wc(sc, co, kv); info = dict(lampe=[round(q.x, 4), round(1 - q.y, 4)]); aus = bpy.data.objects.get("fx_exhaust") or bpy.data.objects.get("auslass")
    if aus: q = wc(sc, co, aus.matrix_world.translation); info["auspuff"] = [round(q.x, 4), round(1 - q.y, 4)]
    json.dump(info, open("%s/%s.json" % (ARBEIT, name), "w")); t0 = time.time(); bpy.ops.render.render(write_still=False); print("BILD", name, "%.0f s" % (time.time() - t0), info, flush=True)

GARAGE = dict(s51="lack:#a3140f,lack2:#c9ccd0,felge:#d3d5d8,sitz:#151517", s50="lack:#2f6b3c,lack2:#b9bcc0,felge:#d0d0d0,sitz:#151515", s51e="lack:#c75a1c,lack2:#1a1a1a,felge:#d0d0d0,sitz:#151515", schwalbe="lack:#7fb0c6,lack2:#17181a,felge:#d0d0d0,sitz:#2a2220",
              star="lack:#3c6e9e,lack2:#e9e4d4,felge:#d0d0d0,sitz:#1a1a1a", habicht="lack:#5d6b3a,lack2:#e9e4d4,felge:#d0d0d0,sitz:#1a1a1a", sr50="lack:#a11c1c,lack2:#e6e4dc,felge:#e6e5df,sitz:#1c1a1a", beta="lack:#541EC4,lack2:#f0f0ee,felge:#1c1c1e,sitz:#151515", eride="lack:#17181b,lack2:#0c0d0f,felge:#141416,sitz:#121213")
def garage(name):
    """Freisteller fuer die Garage: reine Seitenansicht, durchsichtiger Grund. 2,3 m Breite, Boden 6 % ueber dem unteren Rand, alle im selben Massstab"""
    import bpy, mathutils, moped_render as mr
    V = mathutils.Vector; o = dict(DUNKEL) if name == "eride" else dict(farben=GARAGE[name], v="reifen:gelaende" if name == "s51e" else ""); o["id"] = name
    class B(mr.Bild):
        def stoff(s, n, rgb, me, ro, klar=0., tex=None, durch=0., licht=None, korn=None, staub=.0):
            if n.startswith("pal_") and name == "eride" and s.pal[int(n[4:])][0] == "edelstahl": rgb, me, ro = mr.srgb("#6b5638"), 1., .26
            return mr.Bild.stoff(s, n, rgb, me, ro, klar, tex, durch, licht, korn, staub * .35)
    b = B(o); sc = bpy.context.scene; vl = bpy.context.view_layer; gb = int(OPT.get("gb", 1400)); sc.render.resolution_x = gb; sc.render.resolution_y = round(gb * .6); sc.render.engine = "CYCLES"; c = sc.cycles; c.device = "CPU"; c.samples = int(OPT.get("proben", 96)); c.use_adaptive_sampling = True; c.adaptive_threshold = .02
    c.use_denoising = True; c.denoiser = "OPENIMAGEDENOISE"; c.denoising_input_passes = "RGB_ALBEDO_NORMAL"; c.max_bounces = 5; c.transparent_max_bounces = 8; c.caustics_reflective = False; c.caustics_refractive = False; c.sample_clamp_indirect = 4; c.seed = 7; sc.render.threads_mode = "FIXED"; sc.render.threads = int(OPT.get("faeden", 2)); sc.render.film_transparent = True
    W = bpy.data.worlds.new("w"); sc.world = W; W.use_nodes = True; bg = W.node_tree.nodes["Background"]; bg.inputs[0].default_value = (.35, .45, .65, 1); bg.inputs[1].default_value = .10
    def licht(ort, ziel, sx, sy, watt, farbe, roll=0):
        l = bpy.data.lights.new("l", "AREA"); l.energy = watt; l.color = farbe; l.shape = "RECTANGLE"; l.size = sx; l.size_y = sy; ob = bpy.data.objects.new("l", l); bpy.context.collection.objects.link(ob); ob.visible_camera = False; q = (V(ziel) - V(ort)).to_track_quat("-Z", "Y"); ob.location = ort; ob.rotation_mode = "QUATERNION"; ob.rotation_quaternion = q @ mathutils.Quaternion((0, 0, 1), math.radians(roll))
    hell = 1.25 if name == "eride" else 1.
    licht((.5, 0, 2.5), (0, 0, .5), .5, 3.4, 120 * hell, WEISS); licht((3.2, .3, 1.7), (0, 0, .5), .30, 3.0, 85 * hell, WEISS, 90); licht((2.4, -2.6, .8), (0, -.3, .5), .5, 1.4, 60 if hell == 1 else 24, AMBER); licht((-1.5, 1.9, 1.5), (0, .3, .6), .4, 2.4, 95 * hell, KALT); licht((-1.5, -1.9, 1.5), (0, -.3, .6), .4, 2.4, 95 * hell, KALT); licht((2.0, 2.8, .5), (0, .5, .4), .15, 1.6, 34 * hell, WEISS, 90)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); bpy.context.collection.objects.link(co); sc.camera = co; d = 9.; co.location = (d, 0, .62); co.rotation_euler = (V((0, 0, .62)) - co.location).to_track_quat("-Z", "Y").to_euler(); cam.lens = 36 * d / 2.3; cam.clip_start = .1; cam.shift_y = 0; h = 2.3 * .6; cam.shift_y = (h / 2 - .06 * h - .62) / 2.3
    g = bpy.data.node_groups.new("c", "CompositorNodeTree"); sc.compositing_node_group = g; rl = g.nodes.new("CompositorNodeRLayers"); f = g.nodes.new("CompositorNodeOutputFile"); f.directory = ARBEIT; f.file_name = "garage_"; f.format.media_type = "IMAGE"; f.format.file_format = "OPEN_EXR"; f.format.color_depth = "16"; f.format.exr_codec = "ZIP"; f.file_output_items.new("RGBA", name); g.links.new(rl.outputs["Image"], f.inputs[name])
    # die Tiefe der Vorderkante eines Reifens auf dem Boden: der Launcher spiegelt an dieser Linie
    t0 = time.time(); bpy.ops.render.render(write_still=False); print("BILD garage", name, "%.0f s" % (time.time() - t0), flush=True)

def lesen(p, alpha=False):
    import OpenEXR                                                # pip install OpenEXR
    b = OpenEXR.File(p + ".exr").channels(); b = next(iter(b.values())).pixels.astype(np.float32); return b[..., :4 if alpha else 3] if b.ndim == 3 else b
def ton(x):
    # Kurve an der hellsten Farbe, nicht je Farbe: sonst wird aus grellem Orange Gelb
    x = np.maximum(x, 0); k = lambda v: np.minimum(v * (1 + v / 9.) / (1 + v), 1); m = x.max(axis=-1, keepdims=True); return np.sqrt(np.clip(.84 * x / np.maximum(m, 1e-6) * k(m) + .16 * k(x), 0, 1))
def mischen(p, k=(.9, 1, 1, 1)):
    import cv2; b = ton(sum(lesen(p + "_" + g) * f for g, f in zip(GRUPPEN, k))); cv2.imwrite(p + "_misch.jpg", (b[..., ::-1] * 255 + .5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])

if __name__ == "__main__":
    os.makedirs(ARBEIT, exist_ok=True)
    if "mischen" in OPT: mischen(OPT["mischen"]); sys.exit()
    for n in WORT:
        import glob
        if "garage" in OPT:
            if "neu" in OPT or not os.path.exists("%s/garage_%s.exr" % (ARBEIT, n)): garage(n)
            continue
        if len(glob.glob("%s/%s_*.exr" % (ARBEIT, n))) >= 5 and "neu" not in OPT: continue
        szene(n)
