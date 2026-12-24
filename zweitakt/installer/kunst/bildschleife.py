#!/usr/bin/env python3
"""Bildschleife fuer das Setup-Fenster: das Moped des Spiels (s51.glb) im dunklen Studio, gerendert mit Blender Cycles.
Vier ruhige Fahrten (Motor, Auspuff, Tank, Lampe) mit wanderndem Licht. Ueberblendet wird erst im Setup, darum ist die Schleife nahtlos.

  python3 kunst/bildschleife.py --probe                 je Fahrt 1 Bild, halbe Groesse
  python3 kunst/bildschleife.py --von=0 --bis=30        Bilder 0..29 als PNG in den Arbeitsordner (vorhandene werden uebersprungen)
  python3 kunst/bildschleife.py --fertig                Standbild fuer den Fertig-Schirm
  python3 kunst/bildschleife.py --packen                PNG -> assets/loop/*.jpg + loop.txt
Schalter: --arbeit=ORDNER  --proben=10  --faeden=2  --gb=1280
"""
import os, sys, math, re, json
import numpy as np
HIER = os.path.dirname(os.path.abspath(__file__)); INST = os.path.dirname(HIER); WURZEL = os.path.dirname(INST)
MOPED = WURZEL + "/game/assets/models/mopeds/"
OPT = dict(a[2:].split("=", 1) if "=" in a else (a[2:], "1") for a in sys.argv[1:] if a.startswith("--"))
ARBEIT = OPT.get("arbeit", "/tmp/zt_schleife"); BILDER = 16                      # Bilder je Fahrt
VARIANTE = dict(kruemmer="titan", auspuff="titan", felgen="alu", reifen="strasse", zylinder="70", vergaser="21")
AMBER = (1.0, .52, .13); KALT = (.62, .78, 1.0); WEISS = (1.0, .965, .92)

# Fahrt: Kamera von -> nach, Blickpunkt von -> nach, Schaerfepunkt, Brennweite, Blende, Verschiebung (Motiv nach rechts), Licht
FAHRTEN = [
 dict(name="motor",   ort=((.86, .56, .47), (.92, .36, .40)), blick=((.03, .115, .385), (.03, .095, .375)), scharf=(.10, .11, .40), mm=62, blende=2.2, sx=-.17, licht="motor"),
 dict(name="auspuff", ort=((.66, -.98, .20), (.82, -.80, .27)), blick=((.10, -.26, .31), (.10, -.20, .31)), scharf=(.15, -.42, .30), mm=52, blende=2.0, sx=-.15, licht="auspuff"),
 dict(name="tank",    ort=((.80, .74, .98), (.90, .56, .93)), blick=((.04, .24, .735), (.04, .20, .73)), scharf=(.11, .20, .735), mm=70, blende=2.0, sx=-.25, licht="tank"),
 dict(name="lampe",   ort=((.60, 1.62, .66), (.78, 1.55, .72)), blick=((.0, .42, .74), (.0, .42, .74)), scharf=(.03, .56, .83), mm=60, blende=2.0, sx=-.16, licht="lampe"),
]

def palette():
    z = open(WURZEL + "/game/scripts/bike/bike_visual.gd", encoding="utf8").read(); z = z[z.index("const PALETTE"):]; z = z[:z.index("const ANBAU")]
    aus = []
    for m in re.finditer(r"\[Color\(([^)]*)\),([^\]]*)\],?\]?\s*#\s*(\w+)", z):
        aus.append((m.group(3), [float(v) for v in m.group(1).split(",")], [float(v) for v in m.group(2).split(",")]))
    return aus
lin = lambda c: [((v + .055) / 1.055) ** 2.4 if v > .04045 else v / 12.92 for v in c]

def bauen():
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=MOPED + "s51.glb")
    PAL = palette(); mats = {}
    detail = bpy.data.images.load(MOPED + "tex/detail.png"); detail.colorspace_settings.name = "Non-Color"

    class Baum:
        def __init__(s, name):
            s.m = bpy.data.materials.new(name); s.m.use_nodes = True; s.nt = s.m.node_tree; s.b = s.nt.nodes["Principled BSDF"]
        def n(s, art, **k):
            x = s.nt.nodes.new(art)
            for a, v in k.items(): setattr(x, a, v)
            return x
        def l(s, a, b): s.nt.links.new(a, b)
        def rechne(s, op, a, b=None, c=None, klemm=False):
            x = s.n("ShaderNodeMath", operation=op, use_clamp=klemm)
            for i, v in enumerate((a, b, c)):
                if v is None: continue
                if isinstance(v, (int, float)): x.inputs[i].default_value = v
                else: s.l(v, x.inputs[i])
            return x.outputs[0]
        def rampe(s, wert, stufen):
            r = s.n("ShaderNodeValToRGB"); e = r.color_ramp.elements
            while len(e) < len(stufen): e.new(.5)
            for x, (p, c) in zip(e, stufen): x.position = p; x.color = (*c, 1) if len(c) == 3 else c
            s.l(wert, r.inputs[0]); return r.outputs[0]
        def misch(s, f, a, b, art="MIX"):
            x = s.n("ShaderNodeMix", data_type="RGBA", blend_type=art)
            for i, v in ((0, f), (6, a), (7, b)):
                if hasattr(v, "is_output"): s.l(v, x.inputs[i])
                elif i == 0: x.inputs[0].default_value = v
                else: x.inputs[i].default_value = (*v[:3], 1)
            return x.outputs[2]
        def lage(s, nr, massstab, versatz=(0, 0)):
            """eine der vier Lagen aus detail.png (2x2), kachelnd -> (r,g,b)"""
            uv = s.n("ShaderNodeUVMap", uv_map="UVMap"); sp = s.n("ShaderNodeSeparateXYZ"); s.l(uv.outputs[0], sp.inputs[0])
            def achse(o, v, zelle): return s.rechne("ADD", s.rechne("MULTIPLY", s.rechne("FRACT", s.rechne("MULTIPLY_ADD", o, massstab, v)), .496), zelle * .5 + .002)
            c = s.n("ShaderNodeCombineXYZ"); s.l(achse(sp.outputs[0], versatz[0], nr % 2), c.inputs[0]); s.l(achse(sp.outputs[1], versatz[1], 1 - nr // 2), c.inputs[1])
            t = s.n("ShaderNodeTexImage", image=detail, interpolation="Linear"); s.l(c.outputs[0], t.inputs[0])
            q = s.n("ShaderNodeSeparateColor"); s.l(t.outputs[0], q.inputs[0]); return q.outputs
        def ecke(s):
            a = s.n("ShaderNodeVertexColor", layer_name="Color"); q = s.n("ShaderNodeSeparateColor"); s.l(a.outputs[0], q.inputs[0]); return q.outputs
        def normale(s, r, g, staerke):
            c = s.n("ShaderNodeCombineColor"); s.l(r, c.inputs[0]); s.l(g, c.inputs[1]); c.inputs[2].default_value = 1
            k = s.n("ShaderNodeNormalMap", uv_map="UVMap"); k.inputs[0].default_value = staerke; s.l(c.outputs[0], k.inputs[1]); s.l(k.outputs[0], s.b.inputs["Normal"])

    def teil(i):
        name, farbe, w = PAL[i]; me, ro, lage, st, ma, streu, kratz, schm, glanz = w
        B = Baum("zt_" + name); b = B.b; f = lin(farbe); e = B.ecke()
        d = B.lage(int(lage), ma); k = B.lage(3, .83, (.37, .11))
        rau = B.rechne("ADD", ro, B.rechne("ADD", B.rechne("MULTIPLY", B.rechne("SUBTRACT", d[2], .5), streu), B.rechne("MULTIPLY", B.rechne("SUBTRACT", k[2], .5), kratz)))
        grund = f
        if name in ("heiss", "edelstahl"):
            h = B.rampe(e[2], [(0, (1, 1, 1)), (.30, (.93, .76, .48)), (.5, (.62, .38, .30)), (.62, (.40, .31, .55)), (.76, (.33, .45, .70)), (1, (.62, .63, .62))]); grund = B.misch(.85, f, h, "MULTIPLY")
        if name == "titan":
            h = B.rampe(e[2], [(0, (1, 1, 1)), (.22, (1.0, .80, .40)), (.38, (.98, .47, .32)), (.50, (.78, .28, .62)), (.62, (.36, .26, .92)), (.76, (.12, .46, 1.0)), (1, (.36, .92, .95))]); grund = B.misch(.80, f, h, "MULTIPLY")
        # Staub in den Fugen, Verschattung aus dem Modell
        s = B.rechne("MULTIPLY", B.rechne("SUBTRACT", 1.0, e[1]), .30 * schm, klemm=True)
        grund = B.misch(s, grund, (.05, .04, .03)); ao = B.rechne("MULTIPLY_ADD", e[0], .45 if me > .5 else .3, .55 if me > .5 else .7, klemm=True)
        grau = B.n("ShaderNodeCombineColor"); [B.l(ao, grau.inputs[j]) for j in range(3)]; grund = B.misch(1.0, grund, grau.outputs[0], "MULTIPLY")
        B.l(grund, b.inputs["Base Color"]); B.l(B.rechne("MAXIMUM", rau, .035), b.inputs["Roughness"]); b.inputs["Metallic"].default_value = me
        if name in ("motor", "plastik", "gummi", "gummi_flex", "reifen", "sitz", "schwarz"): B.normale(d[0], d[1], min(1.4, st * 1.0))
        if name == "zeiger": b.inputs["Emission Color"].default_value = (1, .2, .03, 1); b.inputs["Emission Strength"].default_value = .8
        if name in ("schlauch",): b.inputs["Transmission Weight"].default_value = .6
        return B.m

    def lack(name):
        B = Baum("zt_" + name); b = B.b; e = B.ecke()
        f = lin((.88, .235, .015)) if name == "lack" else lin((.80, .80, .81))
        t = B.n("ShaderNodeTexImage", image=bpy.data.images.load(MOPED + "tex/dekor_s51.png", check_existing=True), extension="CLIP"); uv = B.n("ShaderNodeUVMap", uv_map="UVMap.001"); B.l(uv.outputs[0], t.inputs[0])
        g = B.n("ShaderNodeNewGeometry"); sp = B.n("ShaderNodeSeparateXYZ"); B.l(g.outputs["Normal"], sp.inputs[0]); seite = B.rechne("MULTIPLY_ADD", B.rechne("ABSOLUTE", sp.outputs[0]), 5.0, -.7, klemm=True)
        flop = B.n("ShaderNodeLayerWeight"); flop.inputs[0].default_value = .35
        c = B.misch(flop.outputs["Facing"], f, [x * .22 for x in f]) if name == "lack" else f
        c = B.misch(B.rechne("MULTIPLY", t.outputs[1], seite), c, t.outputs[0])
        s = B.rechne("MULTIPLY", B.rechne("SUBTRACT", 1.0, e[1]), .12, klemm=True); c = B.misch(s, c, (.05, .04, .03)); B.l(c, b.inputs["Base Color"])
        w = B.lage(2, .55); B.l(B.rechne("MULTIPLY_ADD", w[2], .08, .42), b.inputs["Roughness"])
        b.inputs["Metallic"].default_value = .08 if name == "lack" else .75; b.inputs["Coat Weight"].default_value = 1; b.inputs["Coat Roughness"].default_value = .03
        return B.m

    def einfach(name, farbe, me, ro, licht=0, durch=0, lichtfarbe=None):
        B = Baum("zt_" + name); b = B.b; b.inputs["Base Color"].default_value = (*farbe, 1); b.inputs["Metallic"].default_value = me; b.inputs["Roughness"].default_value = ro
        if licht: b.inputs["Emission Color"].default_value = (*(lichtfarbe or farbe), 1); b.inputs["Emission Strength"].default_value = licht
        if durch: b.inputs["Transmission Weight"].default_value = durch; b.inputs["IOR"].default_value = 1.12
        return B.m
    def bild(name, datei, licht):
        B = Baum("zt_" + name); t = B.n("ShaderNodeTexImage", image=bpy.data.images.load(MOPED + "tex/" + datei)); B.l(t.outputs[0], B.b.inputs["Base Color"]); B.l(t.outputs[0], B.b.inputs["Emission Color"]); B.b.inputs["Emission Strength"].default_value = licht; B.b.inputs["Roughness"].default_value = .3; return B.m

    FEST = dict(lack=lambda: lack("lack"), lack2=lambda: lack("lack2"), glas=lambda: einfach("glas", (1, 1, 1), 0, .015, durch=1), tacho=lambda: bild("tacho", "tacho.png", .5),
                licht_vorn=lambda: einfach("licht_vorn", (.9, .9, .92), 1, .10), licht_hinten=lambda: einfach("licht_hinten", (.5, .012, .008), 0, .1, 1.2), blinker=lambda: einfach("blinker", (.95, .26, .01), 0, .06, .05, durch=.55))
    zeigen = lambda n: "__" not in n or n.split("__")[1] == VARIANTE.get(n.split("__")[0], "stock")
    weg = 0; dreiecke = 0
    for o in list(bpy.data.objects):
        if o.type != "MESH": continue
        n = o.name.split(".")[0]
        if not zeigen(n) or n.startswith(("kennzeichen", "gepaeck", "unterlicht", "extra")): bpy.data.objects.remove(o); weg += 1; continue
        me = o.data; dreiecke += len(me.polygons); alt = [m.name.split(".")[0] if m else "teil" for m in me.materials]
        mi = np.zeros(len(me.polygons), np.int32); me.polygons.foreach_get("material_index", mi)
        ca = me.color_attributes[0] if len(me.color_attributes) else None
        if ca: ca.name = "Color"
        neu = []; ziel = mi.copy()
        def nr(name, mach):
            if name not in mats: mats[name] = mach()
            if mats[name] not in neu: neu.append(mats[name])
            return neu.index(mats[name])
        for k, a in enumerate(alt):
            q = mi == k
            if not q.any(): continue
            if a == "teil" and ca:
                c = np.zeros(len(ca.data) * 4, np.float32); ca.data.foreach_get("color", c); c = c.reshape(-1, 4)[:, 3]
                ls = np.zeros(len(me.polygons), np.int32); me.polygons.foreach_get("loop_start", ls)
                if ca.domain == "POINT": lv = np.zeros(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", lv); c = c[lv]
                ids = np.clip(np.rint(c[ls] * 255).astype(int), 0, len(PAL) - 1)
                for i in np.unique(ids[q]): ziel[q & (ids == i)] = nr(PAL[i][0], lambda i=int(i): teil(i))
            else: ziel[q] = nr(a, FEST.get(a, lambda: einfach(a, (.02, .02, .02), 0, .4)))
        me.materials.clear(); [me.materials.append(m) for m in neu]; me.polygons.foreach_set("material_index", ziel)
        if n.startswith("kickstand"): o.rotation_mode = "XYZ"
    print("Moped:", dreiecke, "Dreiecke,", weg, "Varianten ausgeblendet,", len(mats), "Materialien")
    return bpy, mats

def studio(bpy):
    import mathutils
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; c = sc.cycles; c.device = "CPU"; c.samples = int(OPT.get("proben", 10)); c.use_adaptive_sampling = True; c.adaptive_threshold = float(OPT.get("schwelle", .06)); c.adaptive_min_samples = 6
    c.use_denoising = True; c.denoiser = "OPENIMAGEDENOISE"; c.denoising_input_passes = "RGB_ALBEDO_NORMAL"; c.max_bounces = 3; c.glossy_bounces = 3; c.diffuse_bounces = 1; c.transmission_bounces = 3; c.use_light_tree = False; c.caustics_reflective = False; c.caustics_refractive = False
    c.sample_clamp_indirect = 3; c.blur_glossy = .6; c.seed = 7; sc.render.use_persistent_data = True
    sc.render.threads_mode = "FIXED"; sc.render.threads = int(OPT.get("faeden", 2)); sc.view_settings.view_transform = "AgX"; sc.view_settings.look = "AgX - High Contrast"; sc.view_settings.exposure = -.05
    W = bpy.data.worlds.new("w"); sc.world = W; W.use_nodes = True; W.node_tree.nodes["Background"].inputs[0].default_value = (.010, .012, .017, 1); W.node_tree.nodes["Background"].inputs[1].default_value = .6
    # Boden: dunkler, leicht feuchter Estrich, der im Schwarz verschwindet
    me = bpy.data.meshes.new("boden"); me.from_pydata([(-7, -7, 0), (7, -7, 0), (7, 7, 0), (-7, 7, 0)], [], [(0, 1, 2, 3)]); m = bpy.data.materials.new("boden"); m.use_nodes = True; nt = m.node_tree; b = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord"); rau = nt.nodes.new("ShaderNodeTexNoise"); rau.inputs["Scale"].default_value = 2.6; rau.inputs["Detail"].default_value = 6; nt.links.new(tc.outputs["Object"], rau.inputs["Vector"])
    r = nt.nodes.new("ShaderNodeMapRange"); r.inputs[1].default_value = .38; r.inputs[2].default_value = .66; r.inputs[3].default_value = .16; r.inputs[4].default_value = .52; nt.links.new(rau.outputs[0], r.inputs[0]); nt.links.new(r.outputs[0], b.inputs["Roughness"]); b.inputs["Base Color"].default_value = (.018, .019, .022, 1)
    me.materials.append(m); bpy.context.collection.objects.link(bpy.data.objects.new("boden", me))
    L = {}
    def licht(name, sx, sy, watt, farbe):
        l = bpy.data.lights.new(name, "AREA"); l.shape = "RECTANGLE"; l.size = sx; l.size_y = sy; l.energy = watt; l.color = farbe; o = bpy.data.objects.new(name, l); bpy.context.collection.objects.link(o); o.visible_camera = False; L[name] = o
    licht("decke", .12, 2.6, 30, WEISS); licht("streif", .05, 1.7, 9, WEISS); licht("kante", .30, 1.6, 46, KALT); licht("glut", .4, .4, 13, AMBER)
    cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); bpy.context.collection.objects.link(co); sc.camera = co; cam.clip_start = .01; cam.dof.use_dof = True; cam.dof.aperture_blades = 7
    V = mathutils.Vector
    def auf(o, ort, ziel, roll=0):
        o.location = ort; q = (V(ziel) - V(ort)).to_track_quat("-Z", "Y"); o.rotation_mode = "QUATERNION"; o.rotation_quaternion = q @ mathutils.Quaternion((0, 0, 1), math.radians(roll))
    def stelle(f, t):
        """f = Fahrt, t = 0..1"""
        mix = lambda a, b: tuple(x + (y - x) * t for x, y in zip(a, b)); s = t * 2 - 1
        ort = mix(*f["ort"]); auf(co, ort, mix(*f["blick"])); cam.lens = f["mm"]; cam.shift_x = f["sx"]; cam.shift_y = f.get("sy", 0); cam.dof.aperture_fstop = f["blende"]; cam.dof.focus_distance = (V(f["scharf"]) - V(ort)).length
        # wanderndes Licht: schmale Leuchten ziehen ueber Lack und Chrom
        if f["licht"] == "motor":
            auf(L["decke"], (.35 + .25 * s, .1, 1.55), (.05, .1, .4)); auf(L["streif"], (1.15, -.35 + .75 * s, .75), (.05, .1, .4), 90); auf(L["kante"], (-.95, .7, .9), (0, .1, .45)); auf(L["glut"], (.6, .95, .08), (0, .15, .35))
        elif f["licht"] == "auspuff":
            auf(L["decke"], (.45, -.2 + .35 * s, 1.35), (.1, -.25, .3)); auf(L["streif"], (1.05, -.3 + .8 * s, .45), (.12, -.3, .3), 90); auf(L["kante"], (-.8, -1.2, .7), (0, -.2, .4)); auf(L["glut"], (.7, .55, .12), (.05, .0, .3))
        elif f["licht"] == "tank":
            auf(L["decke"], (.28 + .42 * s, .2, 1.75), (.02, .2, .75)); auf(L["streif"], (1.1, .15 + .55 * s, 1.15), (.05, .2, .72), 90); auf(L["kante"], (-.9, .7, 1.05), (0, .2, .7)); auf(L["glut"], (.55, -.55, .75), (0, -.1, .72))
        else:
            auf(L["decke"], (.30 * s, .35, 1.75), (0, .4, .8)); auf(L["streif"], (1.15, 1.0 - .5 * s, .95), (0, .45, .75), 90); auf(L["kante"], (-1.0, .2, 1.0), (0, .4, .75)); auf(L["glut"], (.65, -.5, .5), (0, .1, .6))
    return sc, stelle, L, cam, co, auf

def lampe_an(mats, st):
    m = mats.get("licht_vorn")
    if not m: return
    import bpy
    nt = m.node_tree; b = nt.nodes["Principled BSDF"]; b.inputs["Emission Color"].default_value = (1, .74, .42, 1); w = nt.nodes.get("staerke")
    if not w:
        g = nt.nodes.new("ShaderNodeNewGeometry"); a = nt.nodes.new("ShaderNodeVectorMath"); a.operation = "DISTANCE"; a.inputs[1].default_value = bpy.data.objects["light_head"].matrix_world.translation; nt.links.new(g.outputs["Position"], a.inputs[0])
        k = nt.nodes.new("ShaderNodeMapRange"); k.interpolation_type = "SMOOTHERSTEP"; k.inputs[1].default_value = .012; k.inputs[2].default_value = .080; k.inputs[3].default_value = 1; k.inputs[4].default_value = .045; nt.links.new(a.outputs["Value"], k.inputs[0])
        w = nt.nodes.new("ShaderNodeMath"); w.name = "staerke"; w.operation = "MULTIPLY"; nt.links.new(k.outputs[0], w.inputs[0]); nt.links.new(w.outputs[0], b.inputs["Emission Strength"])
    w.inputs[1].default_value = st

def main():
    os.makedirs(ARBEIT, exist_ok=True)
    if "packen" in OPT: return packen()
    bpy, mats = bauen(); sc, stelle, L, cam, co, auf = studio(bpy); gb = int(OPT.get("gb", 640 if "probe" in OPT else 1280)); sc.render.resolution_x = gb; sc.render.resolution_y = gb * 9 // 16; sc.render.image_settings.file_format = "PNG"
    import time
    def schuss(pfad): t = time.time(); sc.render.filepath = pfad; bpy.ops.render.render(write_still=True); print("BILD", pfad, "%.1f s" % (time.time() - t), flush=True)
    if "fertig" in OPT:
# Schlussbild: ganzes Moped, Licht an. Oberlicht leicht hinter dem Moped, damit der Lack satt bleibt und nur die Kanten leuchten
        import mathutils
        lampe_an(mats, 16); f = dict(ort=((1.86, 1.46, .50),) * 2, blick=((0, .05, .50),) * 2, scharf=(.08, .42, .60), mm=39, blende=4.0, sx=-.128, sy=.01, licht="lampe"); stelle(f, .5)
        auf(L["decke"], (-.30, .05, 1.95), (.02, .05, .55)); L["decke"].data.size = .5; L["decke"].data.energy = 58; auf(L["streif"], (1.9, -.75, .55), (.05, -.05, .45), 90); L["streif"].data.energy = 11; L["kante"].data.energy = 80; auf(L["glut"], (.9, -1.2, .35), (0, -.3, .4)); L["glut"].data.energy = 16
        k = bpy.data.lights.new("kegel", "SPOT"); k.energy = 90; k.color = (1, .80, .52); k.spot_size = 1.15; k.spot_blend = .7; k.shadow_soft_size = .05; o = bpy.data.objects.new("kegel", k); bpy.context.collection.objects.link(o)
        v = bpy.data.objects["light_head"].matrix_world.translation; auf(o, (v.x, v.y + .10, v.z), (v.x + .25, v.y + 1.5, 0)); return schuss(OPT.get("aus", ARBEIT + "/fertig.png"))
    if "probe" in OPT:
        for i, f in enumerate(FAHRTEN):
            if OPT.get("fahrt", f["name"]) != f["name"]: continue
            lampe_an(mats, 9 if f["name"] == "lampe" else 0)
            for t in [float(x) for x in OPT.get("t", ".5").split(",")]: stelle(f, t); schuss("%s/probe_%d_%s_%03d.png" % (ARBEIT, i, f["name"], t * 100))
        return
    for n in range(int(OPT.get("von", 0)), min(int(OPT.get("bis", 999)), BILDER * len(FAHRTEN))):
        p = "%s/bild_%03d.png" % (ARBEIT, n)
        if os.path.exists(p): continue
        f = FAHRTEN[n // BILDER]; lampe_an(mats, 9 if f["name"] == "lampe" else 0); stelle(f, (n % BILDER) / (BILDER - 1)); schuss(p + ".neu.png"); os.replace(p + ".neu.png", p)

def packen():
    """Der Launcher soll klein sein: von den 16 gerechneten Bildern je Fahrt kommt nur jedes dritte hinein, dazu je Paar ein grobes Bewegungsfeld (Raster 16 Pixel, Viertelpixel).
    Die Bilder dazwischen rechnet der Launcher selbst (setup/Zwischenbild.cs, gleiche Rechnung wie zwischen() hier). Links deckt das Fenster das Bild fast ganz ab, dort ist es weichgezeichnet und kostet nichts.
      assets/loop/NN.jpg, fertig.jpg   Bilder        assets/loop/bewegung.bin   Fahrten, Felder, Matrizen fuer das Ueberblenden (klein.py)
    Kodierer: cjpegli aus libjxl (Umgebungsvariable CJPEGLI oder im PATH), sonst OpenCV (gut ein Viertel groesser)."""
    import cv2, shutil, struct, subprocess, tempfile
    from klein import packe
    ziel = INST + "/assets/loop"; os.makedirs(ziel, exist_ok=True); W, H, R, SCHRITT, TEILE = 1280, 720, 16, 3, 6; guete = int(OPT.get("guete", 70)); cj = os.environ.get("CJPEGLI") or shutil.which("cjpegli"); g = 0
    gx, gy = np.meshgrid(np.arange(W, dtype=np.float32), np.arange(H, dtype=np.float32)); dis = cv2.DISOpticalFlow_create(cv2.DISOPTICAL_FLOW_PRESET_MEDIUM); dis.setFinestScale(0); hell = lambda x: cv2.createCLAHE(3, (8, 8)).apply(cv2.cvtColor(x, cv2.COLOR_BGR2GRAY))
    deck = np.interp(np.arange(W) / W, [0, .30, .42, .53, .65, .80, 1], [.96, .93, .80, .50, .18, 0, 0])[None, :, None].astype(np.float32)          # Deckkraft des dunklen Verlaufs in Fenster.xaml
    def schein(b, w=.09):
        # etwas dichtere Mitten und kraeftigere Farbe, danach ein leichter Schein um helle Stellen
        f = b.astype(np.float32) / 255; f = np.clip(f ** 1.10, 0, 1); g = f.mean(2, keepdims=True); f = np.clip(g + (f - g) * 1.14, 0, 1); h = np.clip(f - .55, 0, 1); k = cv2.resize(h, None, fx=.25, fy=.25, interpolation=cv2.INTER_AREA)
        k = cv2.GaussianBlur(k, (0, 0), 5) * .6 + cv2.GaussianBlur(k, (0, 0), 16) * .8; return np.clip((1 - (1 - f) * (1 - w * 3 * cv2.resize(k, (b.shape[1], b.shape[0]), interpolation=cv2.INTER_CUBIC))) * 255 + .5, 0, 255).astype(np.uint8)
    def weich(b):
        a = b.astype(np.float32); k1 = np.clip((deck - .3) / .35, 0, 1); k2 = np.clip((deck - .72) / .15, 0, 1); a = a * (1 - k1) + cv2.GaussianBlur(a, (0, 0), 1.6) * k1; return np.clip(a * (1 - k2) + cv2.GaussianBlur(a, (0, 0), 3.5) * k2 + .5, 0, 255).astype(np.uint8)
    def jpg(b, pfad, q):
        if not cj: cv2.imwrite(pfad, b, [cv2.IMWRITE_JPEG_QUALITY, q, cv2.IMWRITE_JPEG_OPTIMIZE, 1, cv2.IMWRITE_JPEG_PROGRESSIVE, 1]); return os.path.getsize(pfad)
        with tempfile.TemporaryDirectory() as d: cv2.imwrite(d + "/a.png", b, [cv2.IMWRITE_PNG_COMPRESSION, 1]); subprocess.run([cj, d + "/a.png", pfad, "-q", str(q), "--chroma_subsampling=420", "-p", "2"], check=True, capture_output=True)
        return os.path.getsize(pfad)
    def feld(a, b):
        """V gilt in der Mitte: ein Punkt x kommt zur halben Zeit aus a bei x - V/2 und aus b bei x + V/2. In vier Durchgaengen verfeinert"""
        ga, gb = hell(a), hell(b); V = np.zeros((H, W, 2), np.float32); zieh = lambda q, f: cv2.remap(q, gx + V[..., 0] * f, gy + V[..., 1] * f, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
        for s in (24, 14, 9, 7): A, B = zieh(ga, -.5), zieh(gb, .5); V = cv2.GaussianBlur(V + (dis.calc(A, B, None) - dis.calc(B, A, None)) / 2, (0, 0), s)
        return V
    def grob(V): return np.clip(np.round(np.pad(V[::R, ::R], ((0, 1), (0, 1), (0, 0)), "edge") * 4), -127, 127).astype(np.int8)          # 46 x 81 Stuetzpunkte
    def fein(q): return np.stack([cv2.remap(q[..., c].astype(np.float32) / 4, gx / R, gy / R, cv2.INTER_LINEAR) for c in (0, 1)], -1)
    def zwischen(a, b, V, t):
        A, B = (cv2.remap(q, gx + V[..., 0] * f, gy + V[..., 1] * f, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE).astype(np.float32) for q, f in ((a, -t), (b, 1 - t))); return np.clip(A * (1 - t) + B * t + .5, 0, 255).astype(np.uint8)
    def bewegung(bild, V, i):
        """Matrix, die Zwischenbild i auf i + 1 schiebt: das Fenster zeigt dazwischen beide halb durchsichtig, so gibt es keine Doppelkanten"""
        kante = cv2.GaussianBlur(np.abs(cv2.Laplacian(cv2.cvtColor(bild, cv2.COLOR_BGR2GRAY), cv2.CV_32F)), (0, 0), 3); kante[:, :420] *= .3
        ys, xs = np.nonzero(kante > np.percentile(kante, 82)); w = np.random.default_rng(1).choice(len(ys), 6000); v = V[ys[w], xs[w]]; p0 = (np.stack([xs[w], ys[w]], 1) + v * (i / TEILE - .5)).astype(np.float32); p1 = p0 + v / TEILE
        M, _ = cv2.estimateAffine2D(p0, p1, method=cv2.RANSAC, ransacReprojThreshold=1.5); rest.append(np.median(np.linalg.norm(p0 @ M[:, :2].T + M[:, 2] - p1, axis=1))); return M.T.reshape(-1).astype("<f4")
    for alt in os.listdir(ziel): os.remove(ziel + "/" + alt)
    rest, felder, matrizen, guete_z, n = [], [], [], [], 0
    for f in range(len(FAHRTEN)):
        q = [weich(schein(cv2.imread("%s/bild_%03d.png" % (ARBEIT, f * BILDER + i)))) for i in range(BILDER)]; k = []
        for i in range(0, BILDER, SCHRITT): p = "%s/%02d.jpg" % (ziel, n); g += jpg(q[i], p, guete); k.append(cv2.imread(p)); n += 1
        for i in range(len(k) - 1):
            felder.append(grob(feld(q[i * SCHRITT], q[(i + 1) * SCHRITT]))); V = fein(felder[-1]); folge = [k[i]] + [zwischen(k[i], k[i + 1], V, t / TEILE) for t in range(1, TEILE)] + [k[i + 1]]; matrizen += [bewegung(folge[3], V, t) for t in range(TEILE)]
            for e in (2, 4): guete_z.append(cv2.PSNR(folge[e][:, 420:], q[i * SCHRITT + e // 2][:, 420:]))
            if "bilder" in OPT: cv2.imwrite("%s/zw_%d_%d.png" % (OPT["bilder"], f, i), np.hstack([folge[2][:, 420:], q[i * SCHRITT + 1][:, 420:]]))
    je = len(range(0, BILDER, SCHRITT)); roh = struct.pack("<6i", len(FAHRTEN), je, TEILE, W, H, R) + np.stack(felder).transpose(3, 0, 1, 2).tobytes() + np.stack(matrizen).tobytes(); b = packe(roh, lc=0, lp=0, pb=0); open(ziel + "/bewegung.bin", "wb").write(b)
    s = jpg(schein(cv2.imread(ARBEIT + "/fertig.png")), INST + "/assets/fertig.jpg", 80) if os.path.exists(ARBEIT + "/fertig.png") else 0
    print(n, "Bilder %.2f MB, Bewegung %d KB, Schlussbild %d KB, Zwischenbilder gegen gerechnete Bilder PSNR %.1f (schlechtestes %.1f), Rest beim Ueberblenden %.2f Pixel" % (g / 1e6, len(b) // 1000, s // 1000, np.mean(guete_z), min(guete_z), np.median(rest)))
if __name__ == "__main__": main()
