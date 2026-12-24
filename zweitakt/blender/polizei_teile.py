#!/usr/bin/env python3
"""POLIZEI: Anhaltekelle, Schreibblock mit Maengelkarte, Kugelschreiber -> game/assets/models/polizei/teile.glb + Bilder. Aufruf: python3 blender/polizei_teile.py"""
import os, math, glob, numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
import bpy
Z = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../game/assets/models/polizei")); os.makedirs(Z, exist_ok=True)
F1 = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"; F2 = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"

def imp(p):
    if os.path.exists(p + ".import"): return
    open(p + ".import", "w").write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/models/polizei/%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\nmipmaps/generate=true\nmipmaps/limit=-1\ndetect_3d/compress_to=0\n' % os.path.basename(p))

def kelle_bild():
    R = 1024; g = 2048; im = Image.new("RGB", (g, g), (236, 238, 236)); d = ImageDraw.Draw(im); c = g / 2; d.ellipse((c - 1020, c - 1020, c + 1020, c + 1020), fill=(240, 242, 240)); f = ImageFont.truetype(F1, 250); f2 = ImageFont.truetype(F1, 236)
    d.ellipse((c - 640, c - 640, c + 640, c + 640), fill=(200, 14, 18))
    def bogen(t, mitte, r, f, innen=False, sp=26):
        b = [f.getlength(x) + sp for x in t]; a = -sum(b) / 2
        for ch, w in zip(t, b):
            th = (a + w / 2) / r; a += w; q = Image.new("L", (420, 420)); ImageDraw.Draw(q).text((210, 210), ch, 255, font=f, anchor="mm"); an = mitte + (-th if innen else th); q = q.rotate(-math.degrees(an) + (180 if innen else 0), Image.BICUBIC); im.paste((14, 15, 18), (int(c + r * math.sin(an) - 210), int(c - r * math.cos(an) - 210)), q)
    bogen("HALT", 0, 832, f); bogen("POLIZEI", math.pi, 832, f2, True); im = im.resize((R, R), Image.LANCZOS); a = np.asarray(im, np.float32) / 255
    # Wabenmuster der Reflexfolie
    y, x = np.mgrid[0:R, 0:R] / 14.0; q = np.stack([x + (np.floor(y / .866) % 2) * .5, y / .866], -1); w = np.abs(q - np.floor(q) - .5).max(-1); a *= (1 - .10 * (w > .44))[..., None]; Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(Z + "/kelle.png", optimize=True); imp(Z + "/kelle.png")

def karte_bild():
    W, H = 724, 1024; im = Image.new("RGB", (W, H), (243, 240, 226)); d = ImageDraw.Draw(im); b = ImageFont.truetype(F1, 58); n = ImageFont.truetype(F2, 27); k = ImageFont.truetype(F1, 27); d.rectangle((0, 0, W, 116), fill=(22, 52, 110)); d.text((W / 2, 58), "MÄNGELKARTE", (245, 246, 244), font=b, anchor="mm")
    y = 150; rg = np.random.default_rng(3)
    for t in ("Fahrzeug", "Kennzeichen", "Ort"): d.text((40, y), t, (40, 44, 52), font=k); d.line((250, y + 34, W - 40, y + 34), fill=(120, 124, 130), width=2); y += 58
    y += 14
    for i, t in enumerate(("Licht", "Bremse vorn", "Bremse hinten", "Kennzeichen", "Reifen", "Auspuff", "Versicherung", "Haltung des Fahrers", "Sonstiges")):
        d.rectangle((44, y, 74, y + 30), outline=(30, 34, 42), width=3); d.text((96, y - 1), t, (30, 34, 42), font=n)
        if i in (3, 5, 6): p = [(46 + rg.integers(-4, 4), y + 12), (58, y + 28), (84 + rg.integers(-4, 6), y - 10)]; d.line(p, fill=(26, 48, 150), width=6, joint="curve")
        y += 52
    d.text((40, y + 14), "Frist zum Beheben: ein paar Tage", (30, 34, 42), font=n); y += 92; x = np.linspace(0, 1, 120); s = [(330 + 300 * t, y + 40 + 26 * math.sin(t * 38) * (1 - t) + 8 * math.sin(t * 9)) for t in x]; d.line(s, fill=(26, 48, 150), width=5, joint="curve"); d.line((310, y + 78, W - 40, y + 78), fill=(120, 124, 130), width=2); d.text((40, y + 50), "Unterschrift", (40, 44, 52), font=n); im.save(Z + "/karte.png", optimize=True); imp(Z + "/karte.png")

def netz(name, V, F, UV, mats, mi, glatt=True, kante=35):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in V], [], [tuple(f) for f in F]); u = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        p.material_index = mi[p.index]; p.use_smooth = glatt
        for li, l in enumerate(p.loop_indices): u.data[l].uv = UV[p.index][li]
    for m in mats: me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
    me.update(); me.set_sharp_from_angle(angle=math.radians(kante)); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o

class N:
    def __init__(s): s.V, s.F, s.U, s.M = [], [], [], []
    def dreh(s, prof, seg, mat, achse=(0, 0, 1), o=(0, 0, 0), uvf=None, form=None):
        """prof: Liste (r, h) entlang der Achse"""
        a = np.array(achse, float); a /= np.linalg.norm(a); e = np.cross(a, [0, 0, 1.] if abs(a[2]) < .9 else [0, 1., 0]); e /= np.linalg.norm(e); f = np.cross(a, e); b = len(s.V); n = len(prof); sg = 1
        for r, h in prof:
            for i in range(seg): w = 2 * math.pi * i / seg; x, y = r * math.cos(w), r * math.sin(w); x, y = form(x, y, h) if form else (x, y); s.V.append(np.array(o) + e * x + f * y + a * h)
        for j in range(n - 1):
            for i in range(seg):
                k = (i + 1) % seg; q = [b + j * seg + i, b + j * seg + k, b + (j + 1) * seg + k, b + (j + 1) * seg + i]
                p = [s.V[t] for t in q]; nn = np.cross(p[2] - p[0], p[3] - p[1])
                if np.linalg.norm(nn) < 1e-12 and prof[j][0] == prof[j + 1][0] == 0: continue
                s.F.append(q); s.U.append([uvf(s.V[t]) if uvf else (i / seg, j / n) for t in q]); s.M.append(mat)
        for j, um in ((0, True), (n - 1, False)):
            if prof[j][0] > 1e-5: q = [b + j * seg + i for i in range(seg)]; q = q[::-1] if um else q; s.F.append(q); s.U.append([uvf(s.V[t]) if uvf else (.5, .5) for t in q]); s.M.append(mat)
    def kasten(s, a, b, mat, r=.002, uv=None):
        """Kasten mit gebrochenen Kanten"""
        import itertools
        bm = __import__("bmesh").new(); v = {k: bm.verts.new([(a, b)[k[i]][i] for i in range(3)]) for k in itertools.product((0, 1), repeat=3)}
        for q in (((0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)), ((0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)), ((0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)), ((0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)), ((0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)), ((1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1))): bm.faces.new([v[k] for k in q])
        if r: __import__("bmesh").ops.bevel(bm, geom=list(bm.edges), offset=r, segments=2, profile=.6, affect="EDGES")
        bm.verts.index_update(); o = len(s.V)
        for p in bm.verts: s.V.append(np.array(p.co))
        for p in bm.faces: s.F.append([o + q.index for q in p.verts]); s.U.append([uv(np.array(q.co)) if uv else (.5, .5) for q in p.verts]); s.M.append(mat)
        bm.free()

def bau():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Kelle: Ursprung = Griffmitte, Scheibe in +Z (oben), Bildseiten +Y / -Y
    k = N(); c = np.array([0, 0, .205]); R = .083
    for sg in (1, -1): k.dreh([(R - .006, .0), (R - .006, .0062), (0, .0064)], 64, 0, (0, sg, 0), c, uvf=lambda p, sg=sg: (.5 + (p[0] * -sg) / (2 * (R - .005)), .5 + (p[2] - c[2]) / (2 * (R - .005))))
    k.dreh([(R - .0065, -.0085), (R - .002, -.0088), (R + .001, -.0070), (R + .0018, 0), (R + .001, .0070), (R - .002, .0088), (R - .0065, .0085), (R - .007, .005), (R - .007, -.005), (R - .0065, -.0085)], 64, 1, (0, 1, 0), c)
    oval = lambda x, y, h: (x, y * .78)
    k.dreh([(.0135, -.070), (.0165, -.067), (.0175, -.060), (.0160, -.048), (.0168, -.034), (.0160, -.020), (.0168, -.006), (.0160, .008), (.0168, .022), (.0160, .036), (.0175, .050), (.0190, .056), (.0150, .062), (.0125, .080), (.0130, .118), (.0200, .127)], 24, 1, (0, 0, 1), (0, 0, 0), form=oval)
    k.dreh([(.0045, 0), (.0045, .0018), (.0035, .0024)], 14, 2, (0, 1, 0), (0, .0125, .040))
    netz("kelle", k.V, k.F, k.U, ["kelle", "gummi", "rot"], k.M)
    # Block: Klemmbrett A6, Ursprung unten Mitte, Blattseite +Z, oben = +Y
    b = N(); w, h = .058, .164; b.kasten((-w - .004, -.003, -.0032), (w + .004, h + .012, 0), 0, .0014); 
    for i in range(3): b.kasten((-w + i * .0006, .001 + i * .0003, .0002 + i * .0011), (w - i * .0004, h - i * .0006, .0012 + i * .0011), 1, 0, uv=(lambda p: (.5 + p[0] / (2 * w), np.clip(p[1] / h, 0, 1))) if i == 2 else None)
    b.kasten((-.028, h - .010, .0034), (.028, h + .010, .0062), 2, .0010); b.dreh([(.0032, -.024), (.0036, -.023), (.0036, .023), (.0032, .024)], 14, 2, (1, 0, 0), (0, h + .008, .0072)); netz("block", b.V, b.F, b.U, ["brett", "karte", "metall"], b.M)
    s = N(); s.dreh([(.0004, 0), (.0012, .004), (.0036, .014), (.0042, .020), (.0042, .098), (.0044, .100), (.0044, .128), (.0036, .131), (.0022, .131), (.0022, .138), (.0015, .1395)], 16, 0, (0, 0, 1)); s.kasten((-.0014, .0042, .092), (.0014, .0056, .128), 1, .0005); netz("stift", s.V, s.F, s.U, ["stift", "metall"], s.M)
    bpy.ops.export_scene.gltf(filepath=Z + "/teile.glb", export_format="GLB", export_yup=True, export_apply=True, export_image_format="NONE", export_animations=False); print("teile.glb", os.path.getsize(Z + "/teile.glb") // 1024, "KB")
if __name__ == "__main__": kelle_bild(); karte_bild(); bau()
