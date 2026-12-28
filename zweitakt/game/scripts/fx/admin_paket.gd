extends Node3D
## UEBERRASCHUNGSPAKET (fx/admin_show.gd ruft): Eine Holzkiste kracht vor dem Spieler vom Himmel, die Waende klappen auf, das Teil steigt im Licht heraus und dreht sich.
## AUSWAHL (ohne Bild, dev/test_admin_show.gd prueft sie):
##   waehle(bike, cfg, stufe, saat, hab, bestellt) -> {id, dabei = [...], stufe, wert, name, slot, slot_name} oder {}      hab(id) / bestellt(id) -> bool
##     Nur Teile, die der Laden fuer DIESES Moped hat, die noch nicht im Regal liegen und die er auch anbauen kann. Fehlt dafuer noch etwas (Turbo braucht einen Vergaser), liegt das mit in der Kiste.
##   ins_regal(bike, ids)               legt sie wie gekauft ins Regal und speichert
## BILD:  zeig(ort_von: Callable, info, ich)      ort_von() -> {o, v}; ich = false: nur Kiste und Licht, ohne Teil und Tafel · weg() alles sofort fort
const U := preload("res://scripts/ui/umbau.gd"); const Motor := preload("res://scripts/bike/motorsatz.gd"); const Zul := preload("res://scripts/law/zulassung.gd"); const Stil := preload("res://scripts/ui/stil.gd"); const B := preload("res://scripts/ui/bausteine.gd"); const BV := preload("res://scripts/bike/bike_visual.gd"); const Raum := preload("res://scripts/ui/raum3d.gd"); const T := preload("res://scripts/bike/teil_bild.gd"); const Karton := preload("res://scripts/bike/paket_bild.gd")
const STUFEN: Array[String] = ["normal", "selten", "legendaer"]; const NAMEN := {normal = "Normal", selten = "Selten", legendaer = "Legendär"}
const FARBE := {normal = Color(1.0, .93, .80), selten = Color(.22, .72, 1.0), legendaer = Color(1.0, .66, .12)}
const RAUS := ["kennzeichen", "drossel"]; const AB := 25; const MASS := Vector3(1.35, 1.0, 1.05)
var show: Node; var _l: Array[Dictionary] = []; var _moped: Node3D; var _wart: Array[String] = []; var _halt := {}; var t := 0.0; var _panel: MeshInstance3D; static var _nz := {}; static var _hm: ShaderMaterial
var karte: Control; var _cl: CanvasLayer

# ---------------------------------------------------------------- Auswahl
static func katalog(bike: String, cfg: Dictionary) -> Array:   # [[Preis, id], ...] nach Preis, ohne Sachen, die nie in eine Kiste gehoeren
	var o := []
	for g: Dictionary in U.gruppen(bike):
		for slot: String in g.slots:
			if slot in RAUS: continue
			for id: String in U.karten(slot, bike, cfg):
				var p := U.teil(id); var pr := int(p.get("price", 0)); if pr < AB or id == U.serienteil(slot, bike) or id.ends_with("_ohne") or (slot == "hupe" and id.contains("sirene")): continue
				if not o.any(func(q: Array) -> bool: return q[1] == id): o.append([pr, id])
	o.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else str(a[1]) < str(b[1])); return o
static func stufe_von(preis: int, kat: Array) -> String:
	if kat.is_empty(): return "normal"
	var u := 0; for q: Array in kat: u += int(int(q[0]) < preis)
	var r := float(u) / kat.size(); return "legendaer" if r >= .90 else ("selten" if r >= .68 else "normal")
static func _baubar(cfg: Dictionary, id: String, hab: Callable) -> Variant:          # null = geht nie; sonst, was noch dazu muss
	var k: Array = U.kette(cfg, [id], hab); if not id in k: return null
	var c := U.mit(cfg, k); if not U._fehlt(c, id).is_empty(): return null
	return k.filter(func(i: String) -> bool: return i != id and not hab.call(i))
static func waehle(bike: String, cfg: Dictionary, stufe: String, saat: int, hab: Callable, bestellt := Callable()) -> Dictionary:
	var kat := katalog(bike, cfg); var r := RandomNumberGenerator.new(); r.seed = saat; var i0 := maxi(0, STUFEN.find(stufe)); var reihe := [i0]
	for d in [1, 2]: for s: int in [i0 - d, i0 + d]: if s >= 0 and s < 3: reihe.append(s)
	for s: int in reihe:                                        # ist in seiner Stufe schon alles da, kommt das naechstliegende
		var st := STUFEN[s]; var l := kat.filter(func(q: Array) -> bool: return stufe_von(int(q[0]), kat) == st and not hab.call(q[1]) and not (bestellt.is_valid() and bestellt.call(q[1])) and (st == "legendaer" or Zul.regel(U.teil(q[1]), {}) != "nie"))
		while l.size() > 0:
			var i := r.randi() % l.size(); if st == "legendaer": i = maxi(i, r.randi() % l.size())          # hier duerfen die ganz grossen oefter kommen
			var id: String = l[i][1]; l.remove_at(i); var dazu: Variant = _baubar(cfg, id, hab); if dazu == null: continue
			if (dazu as Array).size() > (6 if st == "legendaer" else 1) or (dazu as Array).any(func(x: String) -> bool: return U.teil(x).get("slot", "") in RAUS): continue
			var p := U.teil(id); var w := int(p.get("price", 0)); for x: String in dazu: w += int(U.teil(x).get("price", 0))
			return {id = id, dabei = dazu, stufe = st, stufe_name = NAMEN[st], wert = w, name = U.name_von(id), slot = str(p.slot), slot_name = U.slot_name(str(p.slot)), bike = bike}
	return {}
static func ins_regal(bike: String, ids: Array) -> void:
	var o: Dictionary = Game.state.owned; if not o.get(bike) is Dictionary: o[bike] = {}
	for id: String in ids: o[bike][id] = true; (load("res://scripts/bike/verschleiss.gd") as GDScript).vergiss(bike, id)
	Game.save()

# ---------------------------------------------------------------- Kiste
static func _holz() -> ShaderMaterial:
	if _hm == null: _hm = ShaderMaterial.new(); _hm.shader = load("res://shaders/admin_holz.gdshader")
	return _hm
static func _brett(st: SurfaceTool, m: Vector3, g: Vector3, c: Color, laengs: int) -> void:          # Quader mit leicht gebrochenen Kanten; laengs = Achse der Faser (0 x, 1 y, 2 z)
	var h := g * .5; var f := minf(.007, minf(h.x, minf(h.y, h.z)) * .45); var off := Vector2(m.x * 7.3 + m.z * 3.1, m.y * 5.7 + m.x)
	for ax in 3:
		var u := (ax + 1) % 3; var v := (ax + 2) % 3
		for s: float in [-1.0, 1.0]:
			var p := []; for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: var e := Vector3.ZERO; e[ax] = h[ax] * s; e[u] = (h[u] - f) * q.x; e[v] = (h[v] - f) * q.y; p.append(e)
			var n := Vector3.ZERO; n[ax] = s; var ord := [0, 2, 1, 0, 3, 2] if s > 0 else [0, 1, 2, 0, 2, 3]
			for k: int in ord: var e: Vector3 = p[k]; var uv := Vector2(e[u], e[v]) if laengs != v else Vector2(e[v], e[u]); st.set_normal(n); st.set_color(c); st.set_uv(uv + off); st.add_vertex(m + e)
			for q: Array in [[u, v], [v, u]]:                     # Fase zu den Nachbarflaechen, nur einmal je Kante
				if q[0] < ax: continue
				for s2: float in [-1.0, 1.0]:
					var a := Vector3.ZERO; a[ax] = h[ax] * s; a[q[0]] = (h[q[0]] - f) * s2; var b := Vector3.ZERO; b[ax] = (h[ax] - f) * s; b[q[0]] = h[q[0]] * s2; var z := Vector3.ZERO; z[q[1]] = h[q[1]] - f; var nn := Vector3.ZERO; nn[ax] = s; nn[q[0]] = s2; nn = nn.normalized()
					var pp := [a - z, a + z, b + z, b - z]; var or_ := [0, 1, 2, 0, 2, 3] if (pp[1] - pp[0]).cross(pp[2] - pp[0]).dot(nn) < 0.0 else [0, 2, 1, 0, 3, 2]
					for k: int in or_: st.set_normal(nn); st.set_color(c.lightened(.06)); st.set_uv(Vector2((pp[k] as Vector3).dot(Vector3.ONE), .01) + off); st.add_vertex(m + pp[k])
## Eine Wand liegt flach in xy, Mitte unten im Ursprung (dort sitzt das Scharnier); vorn = +z
static func wand(b: float, h: float, zahl: int, streben := true) -> ArrayMesh:
	var k := "%d_%d_%d_%s" % [int(b * 100), int(h * 100), zahl, streben]; if _nz.has(k): return _nz[k]
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES); var r := RandomNumberGenerator.new(); r.seed = hash(k); var hh := h / zahl; var ton := Color(.60, .43, .25)
	for i in zahl: _brett(st, Vector3(r.randf_range(-.004, .004), hh * (i + .5), 0), Vector3(b, hh - .010, .022), ton * r.randf_range(.80, 1.12), 0)
	if streben:
		for s: float in [-1.0, 1.0]: _brett(st, Vector3(s * (b * .5 - .055), h * .5, .022), Vector3(.10, h, .022), ton * r.randf_range(.70, .92), 1)
		for s: float in [.055, h - .055]: _brett(st, Vector3(0, s, .023), Vector3(b - .21, .10, .020), ton * r.randf_range(.72, .95), 0)
		var blech := Color(.30, .31, .33, 0); for s: float in [-1.0, 1.0]: for y: float in [.045, h - .045]: _brett(st, Vector3(s * (b * .5 - .045), y, .037), Vector3(.115, .115, .005), blech, 0)
		for s: float in [-1.0, 1.0]: for y: float in [.02, .075, h - .02, h - .075]: _brett(st, Vector3(s * (b * .5 - .045) + (.03 if y < .05 or y > h - .05 else -.03), y, .043), Vector3(.016, .016, .010), Color(.62, .62, .60, 0), 0)
	st.index(); var m := st.commit(); _nz[k] = m; return m
static func _teilwand(b: float, h: float, zahl: int, streben := true) -> Node3D:
	var g := Node3D.new(); var m := MeshInstance3D.new(); m.mesh = wand(b, h, zahl, streben); m.material_override = _holz(); m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; g.add_child(m); return g
static func kiste(wort := "") -> Node3D:                         # Knoten mit den Kindern boden, w0..w3, deckel (alle mit Scharnier an der richtigen Kante)
	var k := Node3D.new(); var M := MASS; var bo := _teilwand(M.x, M.z, 6, false); bo.name = "boden"; bo.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, .03, M.z * .5)); k.add_child(bo)
	for i in 4:
		var b := M.x if i % 2 == 0 else M.z - .05; var d := (M.z if i % 2 == 0 else M.x) * .5; var a := Node3D.new(); a.name = "w%d" % i; a.transform = Transform3D(Basis(Vector3.UP, PI * .5 * i), Basis(Vector3.UP, PI * .5 * i) * Vector3(0, .02, d - .025)); k.add_child(a); var w := _teilwand(b, M.y, 6); w.name = "g"; a.add_child(w)
		if wort != "" and i % 2 == 0:
			var l := Label3D.new(); l.text = wort; l.font = Stil.wort(); l.font_size = 96; l.pixel_size = .0021; l.modulate = Color(.13, .09, .06, .88); l.outline_size = 0; l.shaded = true; l.double_sided = false; l.position = Vector3(0, M.y * .5, .0125); l.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; w.add_child(l)
	var de := Node3D.new(); de.name = "deckel"; de.position = Vector3(0, M.y + .03, 0); var dw := _teilwand(M.x + .04, M.z + .04, 6); dw.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2), Vector3(0, 0, (M.z + .04) * .5)); de.add_child(dw); k.add_child(de); return k

# ---------------------------------------------------------------- Teil
## Holt Moped und Teil im Hintergrund. true = liegt bereit
func hole(info: Dictionary) -> bool:
	var l: Array = [BV.ORT + str(info.bike) + ".glb"] + Raum._dateien(str(info.bike), str(info.slot), str(info.id)); var gut := true
	for f: String in l:
		if _halt.has(f) or not ResourceLoader.exists(f): continue
		if not f in _wart: _wart.append(f); ResourceLoader.load_threaded_request(f); gut = false; continue
		if ResourceLoader.load_threaded_get_status(f) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: gut = false; continue
		_wart.erase(f); _halt[f] = ResourceLoader.load_threaded_get(f)
	return gut
## Das Moped, an dem das Teil sitzt, einmal vorab bauen: das dauert am laengsten und soll nicht erst beim Aufspringen passieren
func bauen(bike: String) -> void:
	if is_instance_valid(_moped) or not ResourceLoader.has_cached(BV.ORT + bike + ".glb"): return
	_moped = BV.new(); _moped.visible = false; add_child(_moped); var c: Dictionary = (Game.state.bikes.get(bike, Game.stock_config(bike)) as Dictionary).duplicate(true); if not c.get("parts") is Dictionary: c.parts = {}
	_moped.setup(bike, c)
func _teil(info: Dictionary) -> Node3D:                          # Mitte im Ursprung, laengste Seite = 1
	var bike := str(info.bike); var slot := str(info.slot); var o: Node3D = null
	if ResourceLoader.exists(BV.ORT + bike + ".glb"):
		if not is_instance_valid(_moped): _moped = BV.new(); _moped.visible = false; add_child(_moped)
		var c: Dictionary = (Game.state.bikes.get(bike, Game.stock_config(bike)) as Dictionary).duplicate(true); if not c.get("parts") is Dictionary: c.parts = {}
		for x: String in info.get("dabei", []): c.parts[str(U.teil(x).slot)] = x
		c.parts[slot] = info.id; if slot == "endtopf" or slot == "auspuff": c.erase("pflege")
		_moped.setup(bike, c); var f := T.finde(_moped, slot, -1.0); if not f.is_empty(): o = T.baue(_moped, f)
	if o == null and slot in ["kerze", "kolben", "kupplung", "zuendung", "membran", "kopf", "kurbelwelle", "getriebe", "primaer", "ritzel", "kette", "akku", "controller", "regler", "vergaser", "luftfilter", "zylinder"]: o = T.ersatz(slot, str(info.id))
	var pk := T.punkte(o) if o else PackedVector3Array()
	if pk.size() < 4:
		if o: o.free()
		o = Karton.new(); o.baue((load("res://scripts/ui/schraub_szene.gd") as GDScript).groesse(slot)); var g: Vector3 = o.masse; pk = PackedVector3Array([Vector3(-g.x, 0, -g.z) * .5, Vector3(g.x, g.y * 2.0, g.z) * .5])
	var lo := Vector3.INF; var hi := -Vector3.INF; for p: Vector3 in pk: lo = lo.min(p); hi = hi.max(p)
	var s := maxf(.02, maxf(hi.x - lo.x, maxf(hi.y - lo.y, hi.z - lo.z))); var k := Node3D.new(); k.add_child(o); o.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / s), -(lo + hi) * .5 / s); k.set_meta("echt", s)
	for q: Node in k.find_children("*", "GeometryInstance3D", true, false): (q as GeometryInstance3D).gi_mode = GeometryInstance3D.GI_MODE_DISABLED; (q as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return k

# ---------------------------------------------------------------- Ablauf
func _ready() -> void: physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; set_process(false)
func laeuft() -> bool: return not _l.is_empty()
func zeig(ort_von: Callable, info: Dictionary, ich := true) -> void:
	if ich: hole(info); for q in _l: if q.ich and q.ph < 9: _fort(q)
	_l = _l.filter(func(q: Dictionary) -> bool: return is_instance_valid(q.k) and int(q.ph) < 99); _l.append(_neu(ort_von, info, ich)); set_process(true)
func _neu(ort_von: Callable, info: Dictionary, ich: bool) -> Dictionary:
	var f: Color = FARBE.get(info.stufe, FARBE.normal); var k := Node3D.new(); add_child(k); var ki := kiste("TUNING"); ki.visible = false; k.add_child(ki)
	var fl := MeshInstance3D.new(); var pl := PlaneMesh.new(); pl.size = Vector2(2.6, 2.2); fl.mesh = pl; var fm := StandardMaterial3D.new(); fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; var g := Gradient.new(); g.offsets = PackedFloat32Array([0, .5, 1]); g.colors = PackedColorArray([Color(0, 0, 0, .75), Color(0, 0, 0, .45), Color(0, 0, 0, 0)])
	var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill = GradientTexture2D.FILL_RADIAL; gt.fill_from = Vector2(.5, .5); gt.fill_to = Vector2(1, .5); fm.albedo_texture = gt; fm.albedo_color.a = 0.0; fl.material_override = fm; fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; k.add_child(fl)
	var sa := MeshInstance3D.new(); sa.mesh = _saeule(); var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/admin_strahl.gdshader"); sm.set_shader_parameter("farbe", f); sm.set_shader_parameter("hell", 0.0); sm.render_priority = 4; sa.material_override = sm; sa.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; sa.visible = false; k.add_child(sa)
	var li := OmniLight3D.new(); li.light_color = f.lerp(Color.WHITE, .6); li.light_energy = 0.0; li.omni_range = 9.0; li.shadow_enabled = false; li.visible = false; k.add_child(li)
	return {ort = ort_von, info = info, ich = ich, k = k, ki = ki, fl = fl, fm = fm, sa = sa, sm = sm, li = li, f = f, ph = 0, t = 0.0, o = Vector3.INF, gier = randf_range(-.5, .5), teil = null, zeit = 0.0}
static func _saeule() -> ArrayMesh:
	if not _nz.has("saeule"): _nz["saeule"] = (load("res://scripts/fx/admin_disco.gd") as GDScript)._kegel(.52, .95, 1.0)
	return _nz["saeule"]
func _boden(z: Vector3) -> Vector3: var g: Node = show.boden_knoten() if show else null; z.y = g.ground_y(z.x, z.z, z.y + 1.5) if g and g.has_method("ground_y") else z.y; return z
func _fort(q: Dictionary) -> void:
	if is_instance_valid(q.k): q.k.queue_free()
	q.ph = 99
func weg() -> void:
	for q in _l: _fort(q)
	_l.clear(); if is_instance_valid(karte): karte.queue_free()
	karte = null; set_process(false)
const FALL := 1.55; const HOCH := 34.0
func _process(dt: float) -> void:
	t += dt
	for i in range(_l.size() - 1, -1, -1): _bild(_l[i], dt); if int(_l[i].ph) >= 99: _l.remove_at(i)
	if _l.is_empty() and not is_instance_valid(karte): set_process(false)
func _bild(q: Dictionary, dt: float) -> void:
	q.t += dt; var p: Dictionary = q.ort.call(); if p.is_empty(): _fort(q); return
	var v: Vector3 = p.v * Vector3(1, 0, 1); var ki: Node3D = q.ki; var fx: Node = show.fx() if show else null; var bereit: bool = not q.ich or hole(q.info)
	match int(q.ph):
		0:                                                      # wohin: davor. Faehrt er, dort, wo er in FALL Sekunden gleich ankommt
			if not bereit and q.t < 3.0: return
			var dir := v.normalized() if v.length() > 2.0 else _blick(p, q.ich); var z: Vector3 = p.o + v * (FALL + .55) + dir * (4.6 if v.length() < 2.0 else 5.5); q.o = _boden(z); if absf(q.o.y - p.o.y) > 5.0: q.o.y = p.o.y
			(q.k as Node3D).global_position = q.o; ki.rotation.y = atan2(-dir.x, -dir.z) + float(q.gier) * .7; q.fl.position.y = .03; q.ph = 1; q.t = 0.0; if show: show.schall("rakete_start", q.o + Vector3(0, 14, 0), -5.0, 14.0, 0.0, .55)
		1:
			var u := clampf(float(q.t) / FALL, 0.0, 1.0); ki.visible = true; ki.position.y = HOCH * (1.0 - u * u); ki.rotation.x = .34 * (1.0 - u); ki.rotation.z = -.22 * (1.0 - u); q.fm.albedo_color.a = u * u; q.fl.scale = Vector3.ONE * lerpf(2.2, 1.0, u); q.fl.position.y = .03
			if u >= 1.0:
				q.ph = 2; q.t = 0.0; ki.rotation.x = 0.0; ki.rotation.z = 0.0
				if fx: for i in 14: var w := TAU * i / 14.0; fx.staub(q.o + Vector3(cos(w), .06, sin(w)) * .8, Vector3(cos(w), .25, sin(w)) * randf_range(2.6, 4.6), "gravel", 1.0)
				if fx: fx.funken(q.o + Vector3(0, .1, 0), Vector3.UP, 16, 5.0)
				if show: show.schall("aufprall_schwer", q.o, 5.0, 16.0); show.ruck(.32 * clampf(1.0 - (p.o as Vector3).distance_to(q.o) / 26.0, 0.0, 1.0))
		2:                                                      # kippelt kurz, die Bretter zittern, dann springt sie auf
			var s := float(q.t); ki.position.y = maxf(0.0, 1.9 * s - 9.0 * s * s) if s < .22 else 0.0; ki.rotation.z = .05 * sin(s * 34.0) * exp(-s * 5.0) + (.018 * sin(s * 60.0) if s > .45 else 0.0)
			if q.ich and q.teil == null and s > .24: q.teil = _teil(q.info); q.k.add_child(q.teil); q.teil.visible = false                    # solange sie still steht, merkt man das Bauen nicht
			if s > .80 or v.length() > 4.0 and s > .25: q.ph = 3; q.t = 0.0; ki.rotation.z = 0.0; ki.position.y = 0.0; _auf(q, fx)
		3, 4: _offen(q, p, dt, fx)
func _blick(p: Dictionary, ich: bool) -> Vector3:
	var c := get_viewport().get_camera_3d(); var d := -c.global_basis.z * Vector3(1, 0, 1) if ich and c else Vector3.ZERO; if d.length() < .1: d = (p.get("dir", Vector3.FORWARD) as Vector3) * Vector3(1, 0, 1)
	return d.normalized() if d.length() > .1 else Vector3.FORWARD
func _auf(q: Dictionary, fx: Node) -> void:
	q.sa.visible = true; q.li.visible = true; var st := str(q.info.stufe)
	if show:
		show.schall("plastik_bruch", q.o, 3.0, 12.0, 0.0, .62); show.schall({normal = "ui_level", selten = "ui_level", legendaer = "ui_erfolg"}.get(st, "ui_level"), q.o + Vector3(0, 1, 0), 2.0, 16.0, .12); show.spruehe(q.o + Vector3(0, .8, 0), q.f, {normal = 26, selten = 46, legendaer = 90}.get(st, 26), 7.0 if st != "legendaer" else 10.0, 1.3)
		if st == "legendaer": show.schall("jubel", q.o, 1.0, 18.0, .35); show.salut(q.o)
	if fx: for i in 5: fx.rauch(q.o + Vector3(randf_range(-.4, .4), .3, randf_range(-.4, .4)), Vector3(randf_range(-1, 1), 1.2, randf_range(-1, 1)), .4, Color(.80, .74, .64, .35), 1.4, 2.5, q.o.y)
	if q.ich:
		if q.teil == null: q.teil = _teil(q.info); q.k.add_child(q.teil)
		q.teil.visible = true; q.teil.top_level = true; q.teil.global_position = q.o + Vector3(0, .5, 0); q.teil.scale = Vector3.ONE * .2; if show and show.eigene_anzeige: _tafel(q.info)
static func _klapp(s: float, ziel: float, dauer: float) -> float:          # faellt auf und federt am Boden nach
	var u := s / dauer; if u < 1.0: return ziel * u * u
	var w := s - dauer; return ziel * (1.0 - .10 * exp(-w * 7.0) * absf(sin(w * 13.0)))
func _offen(q: Dictionary, p: Dictionary, dt: float, _fx: Node) -> void:
	var s := float(q.t); var ki: Node3D = q.ki; for i in 4: (ki.get_node("w%d/g" % i) as Node3D).rotation.x = _klapp(maxf(0.0, s - .03 * i), 1.545, .34 + .04 * i)
	var de: Node3D = ki.get_node("deckel"); var ds := minf(s, 1.6); de.position = Vector3(1.7 * ds, MASS.y + .03 + 7.4 * ds - 9.8 * .5 * 1.05 * ds * ds, -1.3 * ds); de.rotation = Vector3(ds * 6.0, ds * 1.3, ds * 3.4); if de.position.y < .06: if not q.has("dl"): q.dl = Vector2(de.position.x, de.position.z)
	if q.has("dl"): de.position = Vector3(q.dl.x, .07, q.dl.y); de.rotation = Vector3(0, 2.0, 0)
	var dauer := 6.4 if q.ich else 4.0; var aus := 1.0 - smoothstep(dauer - 1.0, dauer, s); var le: float = {normal = .75, selten = 1.0, legendaer = 1.5}.get(q.info.stufe, .75); var na: float = show.nacht() if show else 1.0; var hoch: float = {normal = 7.0, selten = 13.0, legendaer = 26.0}.get(q.info.stufe, 7.0)
	var an := smoothstep(0.0, .35, s); q.sa.transform = Transform3D(Basis.from_scale(Vector3(1, -hoch * an - .01, 1)), Vector3(0, .1, 0)); q.sm.set_shader_parameter("hell", le * an * aus * lerpf(1.0, .60, na) * lerpf(1.0, .30, smoothstep(.5, 1.4, s))); q.sm.set_shader_parameter("jetzt", t); q.li.position = Vector3(0, 1.0, 0); q.li.light_energy = le * an * aus * lerpf(3.0, 2.2, na)
	if q.teil and is_instance_valid(q.teil):
		var te: Node3D = q.teil; var c := get_viewport().get_camera_3d(); var vo := _blick(p, true); var ziel: Vector3 = p.o + vo * 2.3 + Vector3(0, 1.85 + .05 * sin(s * 2.0), 0)
		if c: var cw := ziel - c.global_position; if cw.length() < 2.4: ziel = c.global_position - c.global_basis.z * 2.6          # nie in der Kamera
		var u := smoothstep(.10, 1.25, s); var o: Vector3 = (q.o + Vector3(0, .5 + 1.2 * smoothstep(0.0, .6, s), 0)).lerp(ziel, u); var fort := smoothstep(dauer - 1.3, dauer - .7, s); o = o.lerp(p.o + Vector3(0, .8, 0), fort * fort); var gr := 1.15 * minf(1.0, .25 + u) * (1.0 - fort)
		te.global_transform = Transform3D(Basis(Vector3.UP, s * 1.75 + .6).scaled(Vector3.ONE * maxf(gr, .001)), o); q.li.global_position = q.li.global_position.lerp(o + Vector3(0, .5, 0) - vo * .9, u)
		if fort >= 1.0: te.queue_free(); q.teil = null; if show: show.schall("paket", p.o, -2.0, 6.0)
	if s > dauer: ki.scale = Vector3.ONE * (1.0 - smoothstep(dauer, dauer + .4, s) * .999); q.fm.albedo_color.a = 1.0 - smoothstep(dauer, dauer + .3, s); if s > dauer + .4: _fort(q)

# ---------------------------------------------------------------- Tafel
func _tafel(info: Dictionary) -> void:
	if is_instance_valid(karte): karte.queue_free()
	if _cl == null: _cl = CanvasLayer.new(); _cl.layer = 17; add_child(_cl)
	karte = Tafel.new(); karte.info = info; karte.f = FARBE.get(info.get("stufe", "normal"), FARBE.normal); _cl.add_child(karte)
class Tafel extends Control:
	var info := {}; var f := Color.WHITE; var s := 0.0; const DA := 5.2
	func _ready() -> void: set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(dt: float) -> void: s += dt; queue_redraw(); if s > DA: queue_free()
	func _draw() -> void:
		var ein := Stil.sanft(clampf(s / .28, 0.0, 1.0)); var aus := clampf((DA - s) / .3, 0.0, 1.0); modulate.a = ein * aus; var ti: Font = Stil.titel(); var sa: Font = Stil.satz(); var geld: bool = info.has("geld")
		var n := str(info.get("name", "")); var g := 46; while g > 26 and ti.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x > 900.0: g -= 2
		var satz := "Geht direkt aufs Konto" if geld else ("Liegt in deinem Regal" if (info.get("dabei", []) as Array).is_empty() else "Liegt mit allem Zubehör in deinem Regal"); var pr := ("Wert " if not geld else "") + Stil.geld(int(info.get("wert", 0))); var pw := ti.get_string_size(pr, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var br := maxf(520.0, maxf(ti.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x, sa.get_string_size(satz, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + pw + 40.0) + 64.0)
		var x := (size.x - br) * .5; var pult := get_tree().get_first_node_in_group("admin_panel") as Control; var y := size.y * (.075 if pult and pult.is_visible_in_tree() else .765) + (1.0 - ein) * 26.0; draw_rect(Rect2(x, y, br, 128), Color(Stil.RUSS, .93)); draw_rect(Rect2(x, y, 10, 128), f)
		var w := str(info.get("stufe_name", "")); var wb := Stil.liste().get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 28.0; draw_rect(Rect2(x + 10, y - 20, wb, 34), f); draw_string(Stil.liste(), Vector2(x + 24, y + 6), w, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Stil.RUSS)
		draw_string(ti, Vector2(x + 32, y + 66), n, HORIZONTAL_ALIGNMENT_LEFT, br - 60, g, Stil.PAPIER); draw_string(sa, Vector2(x + 32, y + 106), satz, HORIZONTAL_ALIGNMENT_LEFT, br - 60, 24, Color(Stil.PAPIER, .78))
		draw_string(ti, Vector2(x + br - 28 - pw, y + 108), pr, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, f)
