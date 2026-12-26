extends Node3D
## EFFEKTE AM MOPED. Wird von bike.gd erzeugt: setup(bike_id, cfg), dann jedes Bild update_state(st, dt).
## Zweitakt-Fahne, Fehlzuendung, Nitro/Rakete/Strahltriebwerk, Reifenqualm, Staub/Erde/Gras, Spritzwasser, Funken, Reifenspuren, Lampenblendung.
## Teilchen kommen aus dem gemeinsamen Vorrat (Game.world.sys.fx). Entfernte Mopeds: weniger, ab 120 m nichts.
##   fehlzuendung(staerke)       von aussen ausloesen (Sound-Signal "backfire" ist automatisch verbunden)
const ROH := preload("res://shaders/fx_flamme.gdshader")
const BLEND := preload("res://shaders/fx_leuchten.gdshader")
const HART := ["asphalt", "cobble", "concrete", "metal"]
var bike: Node; var fx: Node; var qualm := 1.0; var farbe := Color(.66, .72, .82)
var _id := ""; var _rohr: Array[Node3D] = []; var _rak: Node3D; var _flam: Array[MeshInstance3D] = []; var _fl := Color(0, 0, 0); var _licht: OmniLight3D; var _kopf: MeshInstance3D; var _heck: MeshInstance3D
var _r := RandomNumberGenerator.new(); var _z := {}; var _alt := {}; var _puff := 0.0; var _gas := 0.0; var _bf := 0.0; var _bf_z := 0.0; var _luft := false; var _luft_v := 0.0; var _crash := false; var _t := 0.0; var _ton := false; var _nitro := 0.0; var _na := false; var _abl := 0.0; var _duese_da := false; var v_licht: OmniLight3D

var _klein := 1.0                          ## Groesse der Fehlzuendungsflamme. Viertakter mit offenem Rohr: nur ein kurzes Zuengeln, dafuer oefter (ninja_audio.gd)
func setup(id: String, cfg: Dictionary) -> void:
	bike = get_parent(); _id = id; _klein = 1.0; _r.seed = hash(id) + int(get_instance_id() % 997); _rohr.clear(); var tl: Dictionary = cfg.get("parts", cfg.get("tuning", {}))
	# groesserer Vergaser, Resonanzbirne, wenig Verschleiss -> andere Fahne
	var va := func(slot: String) -> String: var t: Dictionary = Game.part(str(tl.get(slot, ""))); return str(t.get("visual", "stock"))
	qualm = 1.0 + float({"19": .12, "21": .22, "28": .4}.get(va.call("vergaser"), 0.0)) + float({"70": .12, "90": .25, "125": .35}.get(va.call("zylinder"), 0.0))
	if str((Game.catalog.get("bikes", {}).get(id, {}) as Dictionary).get("antrieb", "")) == "viertakt": qualm = 0.0; _klein = .5       # Viertakter verbrennt kein Öl: keine Fahne. Flammen aus dem offenen Rohr gibt es (fehlzuendung)
	if id == "eride": qualm = 0.0                                            # Elektromotor: kein Auspuff, kein Rauch, keine Fehlzuendung
	var v: Node = bike.get("visual"); if v and v.has_method("marker"):
		for n: String in ["fx_exhaust", "fx_exhaust_l"]: var m: Node3D = v.marker(n); if m and (n == "fx_exhaust" or str(v.get("varianten").get("auspuff", "")) == "doppel"): _rohr.append(m)
		_rak = v.marker("fx_duese") if str(va.call("extra")) == "duese" else v.marker("fx_rakete")
		if _rak == null and str(va.call("extra")) == "duese": _rak = (v as Node).find_child("fx_duese", true, false) as Node3D
		_duese_da = str(va.call("extra")) == "duese" and (v as Node).find_child("extra__duese__flamme", true, false) != null      # das Triebwerk bringt seine Flamme selbst mit
	if _rohr.is_empty(): var m := Marker3D.new(); m.position = Vector3(.16, .36, .92); m.rotation.y = PI; add_child(m); _rohr.append(m)
	if _licht == null:
		_licht = OmniLight3D.new(); _licht.visible = false; _licht.omni_range = 5.0; _licht.light_volumetric_fog_energy = 1.5; add_child(_licht)
		for i in 2:
			var q := MeshInstance3D.new(); var me := QuadMesh.new(); me.size = Vector2.ONE; me.subdivide_depth = 6; q.mesh = me; var m := ShaderMaterial.new(); m.shader = ROH; m.render_priority = 6; q.material_override = m; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.extra_cull_margin = 3.0; q.visible = false; add_child(q); _flam.append(q)
		_kopf = _blende(Color(1, .90, .74), .62, 1.0); _heck = _blende(Color(1, .07, .03), .30, 0.0)
func _blende(c: Color, g: float, st: float) -> MeshInstance3D:
	var q := MeshInstance3D.new(); var me := QuadMesh.new(); me.size = Vector2.ONE; q.mesh = me; var m := ShaderMaterial.new(); m.shader = BLEND; m.set_shader_parameter("farbe", Vector3(c.r, c.g, c.b)); m.set_shader_parameter("groesse", g); m.set_shader_parameter("strahlen", st); m.render_priority = 8; q.material_override = m; q.extra_cull_margin = 4.0; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; q.visible = false; add_child(q); return q
func fehlzuendung(s := 1.0) -> void: _bf = maxf(_bf, clampf(s, 0.0, 1.3)); _bf_z = _r.randf() * 9.0; _puff += .8 * s
static func _raus(m: Node3D, zurueck: Vector3) -> Vector3: var d := -m.global_basis.z.normalized(); return d if d.dot(zurueck) > -.2 else -d
## Zaehler: rate je Sekunde -> wie viele jetzt
func _n(k: String, rate: float, dt: float) -> int:
	var x: float = _z.get(k, 0.0) + rate * dt * (fx.menge if fx else 1.0); var i := int(x); _z[k] = x - i; return mini(i, 14)
func _weg(k: String, p: Vector3) -> Vector3: var a: Vector3 = _alt.get(k, p); _alt[k] = p; return a if a.distance_to(p) < 3.0 else p

func update_state(st: Variant, dt: float) -> void:
	if st == null or dt <= 0.0 or bike == null: return
	if fx == null or not is_instance_valid(fx): fx = Game.world.sys.get("fx") if Game.world and is_instance_valid(Game.world) else null
	if not _ton and bike.get("audio") and bike.audio.has_signal("backfire"): bike.audio.backfire.connect(fehlzuendung); _ton = true
	_t += dt; var cam := get_viewport().get_camera_3d(); var x: Transform3D = st.transform; var weit := cam.global_position.distance_to(x.origin) if cam else 0.0; var sky: Node = Game.world.sys.get("sky") if Game.world else null; var nacht: float = sky.nacht if sky else 0.0; var nass: float = sky.naesse if sky else 0.0
	_lampen(st, nacht, weit)
	if not is_instance_valid(v_licht) and bike.get("visual"): v_licht = bike.visual.get("ruecklicht")
	if is_instance_valid(v_licht): v_licht.light_color = Color(1, .06, .03) * lerpf(.10, 1.0, smoothstep(.15, .8, nacht))      # am Tag faerbt das Ruecklicht weder Strasse noch Qualm rosa
	if weit > 120.0: _feuer(st, dt, x, false); return
	var nah := clampf(1.6 - weit / 80.0, .15, 1.0); _feuer(st, dt, x, true); if fx == null: return
	var v: Vector3 = st.velocity; var hin := x.basis.z.normalized(); var hoch := x.basis.y.normalized(); var sp := absf(float(st.speed)); var ich: bool = is_same(Game.player, bike)
	# --- Zweitakt-Fahne: kalt und unter Last dicht und blau, warm im Leerlauf nur ein Hauch
	var gas := clampf(float(st.throttle), 0.0, 1.0); var u := clampf(float(st.rpm) / maxf(float(st.rpm_max), 1000.0), 0.0, 1.2); if gas > _gas + .03: _puff += (gas - _gas) * 1.5
	_gas = gas; _puff = maxf(0.0, _puff - dt * (1.0 + _puff * 1.6))
	if bool(st.engine_on) and qualm > 0.0:
		var kalt := clampf(1.0 - float(bike.get("hitze")) / .6, 0.0, 1.0) if bike.get("hitze") != null else 0.0; var last := clampf(float(st.load), 0.0, 1.0); var d := (.24 + .40 * last * (1.0 - .30 * u) + .55 * minf(_puff, 1.2) + .34 * kalt + .5 * float(st.clutch_kick)) * qualm; var rate := (13.0 + 34.0 * u + 1.6 * minf(sp, 16.0) + 26.0 * minf(_puff, 1.0)) * nah
		for ri in _rohr.size():
			var m := _rohr[ri]; var p := m.global_position; var a := _weg("r%d" % ri, p); var aus := _raus(m, hin); var n := _n("r%d" % ri, rate / _rohr.size(), dt)
			for i in n: var k := (i + _r.randf()) / n; var c := farbe.lerp(Color(.80, .82, .84), .35 * u + _r.randf() * .2); c.a = clampf(d * _r.randf_range(.6, 1.25) * (1.0 - .22 * clampf(sp / 22.0, 0.0, 1.0)), .03, .78); fx.rauch(a.lerp(p, k) + aus * .02, v * .22 + aus * (1.6 + 6.5 * u) + _streu(.22), _r.randf_range(.10, .17) * (1.0 + .5 * clampf(sp / 16.0, 0.0, 1.0)), c, _r.randf_range(1.0, 2.3) * (1.0 + .5 * d), 5.0 + 3.0 * minf(_puff, 1.0), x.origin.y)
	# Heiss: duenne Fahne am Zylinder, geklemmt: er qualmt. Nicht im Block oben, denn geklemmt steht der Motor
	var dampf := 0.0; if ich and bike.get("waerme") != null and not bike.motor.elektro: dampf = 14.0 if float(bike.klemmer) > .2 else smoothstep(.89, 1.0, float(bike.hitze)) * 7.0
	if dampf > .5: for i in _n("kl", dampf, dt): fx.rauch(x * Vector3(_r.randf_range(-.1, .1), .45, -.12), v * .6 + Vector3.UP * .7 + _streu(.15), .09, Color(.86, .87, .88, .34), 1.7, 5.0)
	# --- Turbo-Ventil: ein kurzer weisser Stoss seitlich aus dem Motor
	var abl: float = float(bike.get("abblasen")) if bike.get("abblasen") != null else 0.0
	if abl > .35 and _abl < .2: for i in 7: fx.rauch(x * Vector3(-.16, .46, -.06) + _streu(.02), v * .8 - x.basis.x * (2.6 + 2.0 * abl) + _streu(.35) + Vector3.UP * .3, .035, Color(.93, .95, .98, .30 * abl), _r.randf_range(.35, .7), 7.0, x.origin.y)
	_abl = abl
	var hart_r: bool = str(st.surface_r) in HART; var spin := absf(float(st.spin_r)); var quer := absf(float(st.slip_side)); var vor := -hin
	# --- Hinterrad
	if bool(st.contact_r):
		var p: Vector3 = st.pos_r; var a := _weg("h", p); var bn: Vector3 = bike.ground_n if bike.get("ground_n") is Vector3 else Vector3.UP
		if hart_r:
			var s := clampf((spin - 1.6) / 7.0, 0.0, 1.0) + clampf((quer - 1.8) / 5.0, 0.0, 1.0); if float(st.brake_r) > .7 and sp > 4.0 and spin > 1.2: s += .35
			s = minf(s, 1.4) * (1.0 - nass)
			if s > .03:
				var ns := _n("q", (14.0 + 46.0 * s) * nah, dt)
				for i in ns: var c := Color(.86, .87, .89, clampf(.12 + .34 * s, 0.0, .55) * _r.randf_range(.7, 1.2)); fx.rauch(a.lerp(p, (i + _r.randf()) / ns) + hin * .10 + _streu(.04) + Vector3.UP * .05, v * .30 + hin * minf(spin, 9.0) * .28 + Vector3.UP * (.35 + .5 * s) + _streu(.45), _r.randf_range(.13, .22), c, _r.randf_range(1.6, 3.9) * (.7 + .5 * s), 5.5 + 3.0 * s, p.y)
			fx.spur(Vector2i(get_instance_id() % 100000, 1), p, bn, _dir(v, vor, spin), .072 + .05 * clampf(quer / 5.0, 0.0, 1.0), clampf(s * 1.5, 0.0, 1.0))
			if nass > .3 and sp > 2.5:
				var w := clampf(sp / 16.0, 0.0, 1.4) * nass; for i in _n("w", 26.0 * w * nah, dt): fx.wasser(a.lerp(p, _r.randf()) + hin * .20 + Vector3.UP * .10, v * .30 + hin * (.8 + spin * .3) + hoch * (1.2 + sp * .20) + _streu(.3), 3, .34)
			elif sp > 9.0: for i in _n("st", (sp - 9.0) * .35 * nah, dt): fx.staub(p, v * .3, st.surface_r, .5)
		else:
			var s := clampf(spin / 6.0, 0.0, 1.5) + clampf(quer / 4.0, 0.0, 1.0) + clampf((sp - 2.0) / 14.0, 0.0, .9); if s > .05: for i in _n("e", (12.0 + 46.0 * s) * nah * minf(s * 2.0, 1.0), dt): fx.staub(a.lerp(p, _r.randf()) + hin * .14 + hoch * .05, v * .28 + hin * (.7 + spin * .62) + hoch * (.9 + spin * .34 + sp * .05), st.surface_r, .5 + .7 * minf(s, 1.3))
			fx.spur(Vector2i(get_instance_id() % 100000, 1), p, bn, _dir(v, vor, spin), .085 + .03 * minf(s, 1.0), clampf(.34 + .45 * s, 0.0, .9) if sp > .4 or spin > 1.0 else 0.0, true, _erde(st.surface_r))
	else: fx.spur_ende(Vector2i(get_instance_id() % 100000, 1)); _alt.erase("h")
	# --- Vorderrad
	if bool(st.contact_f):
		var p: Vector3 = st.pos_f; var a := _weg("v", p); var hart: bool = str(st.surface_f) in HART
		if hart and nass > .3 and sp > 3.0: for i in _n("wf", 20.0 * clampf(sp / 16.0, 0.0, 1.2) * nass * nah, dt): var sd := x.basis.x * (1.0 if _r.randf() > .5 else -1.0); fx.wasser(a.lerp(p, _r.randf()) + Vector3.UP * .04, v * .62 + sd * (1.0 + sp * .09) + Vector3.UP * (.5 + sp * .05), 2, .12)
		elif not hart and sp > 3.0: for i in _n("ef", clampf(sp * .6, 0.0, 9.0) * nah, dt): fx.staub(a.lerp(p, _r.randf()), v * .5 + _streu(.4) + Vector3.UP * .5, st.surface_f, .32)
		if not hart: fx.spur(Vector2i(get_instance_id() % 100000, 2), p, Vector3.UP, _dir(v, vor, 0.0), .066, .36 if sp > .4 else 0.0, true, _erde(st.surface_f))
		else: fx.spur(Vector2i(get_instance_id() % 100000, 2), p, Vector3.UP, _dir(v, vor, 0.0), .06, clampf((float(st.brake_f) - .82) * 4.0, 0.0, .55) if sp > 5.0 and nass < .4 else 0.0)
	else: fx.spur_ende(Vector2i(get_instance_id() % 100000, 2)); _alt.erase("v")
	# --- Landung
	if bool(st.airborne): _luft_v = minf(_luft_v, v.y)
	elif _luft and _luft_v < -2.2:
		var k := clampf(-_luft_v / 7.0, .2, 1.4); for p: Vector3 in [st.pos_r, st.pos_f]: for i in 4: fx.staub(p, v * .35 + _streu(1.4) + Vector3.UP * .7, st.surface_r, 1.6 * k)
		if hart_r and nass < .4: for i in int(6 * k): fx.rauch(st.pos_r + _streu(.08), v * .3 + _streu(.7) + Vector3.UP * .4, .18, Color(.85, .86, .88, .3), 1.4, 5.0, x.origin.y)
		_luft_v = 0.0
	_luft = bool(st.airborne)
	# --- Funken: Heck schleift beim steilen Wheelie, Raste in tiefer Schraeglage, Schrammen beim Sturz
	if hart_r and sp > 3.0:
		if float(st.scrape) > .3 and not bool(st.crashed):                                    # Scrape: Funken genau da, wo das Heck aufsitzt (heck.gd)
			var hp := x * (bike.heck.p as Vector3); hp.y = minf(hp.y, (st.pos_r as Vector3).y + .10); hp.y = maxf(hp.y, (st.pos_r as Vector3).y + .015)
			for i in _n("fw", 26.0 * clampf(sp / 11.0, .25, 1.2), dt): fx.funken(hp + x.basis.x * _r.randf_range(-.06, .06), hin * .95 + Vector3.UP * _r.randf_range(.10, .34) + x.basis.x * _r.randf_range(-.25, .25), 5, 2.5 + sp * .45)
		var l := float(st.lean); if absf(l) > .80 and not bool(st.crashed) and sp > 5.0: for i in _n("fr", 10.0 * clampf((absf(l) - .80) * 7.0, .1, 1.0), dt): fx.funken(x * Vector3(signf(l) * .30, .10, .06), hin + Vector3.UP * .18, 3, 2.0 + sp * .34)
	var cr: Variant = bike.get("crash")
	if cr:
		if cr.get("sparks") and is_instance_valid(cr.sparks): cr.sparks.visible = false       # diese hier sind huebscher
		var sc := float(cr.get("_scrape")) if cr.get("_scrape") != null else 0.0
		if sc > 1.5 and float(cr.get("_touch")) > .05 and (bool(st.crashed) or sc > 4.5):
			var p: Vector3 = cr._scrape_pos; var n: Vector3 = cr._scrape_n
			if hart_r or n.y < .5: for i in _n("fc", 15.0 * clampf(sc / 9.0, .2, 1.3), dt): fx.funken(p + n * .02, v.normalized() * .75 + n * .4, 5, 2.0 + sc * .5)
			for i in _n("sc", 9.0 * clampf(sc / 6.0, .2, 1.4), dt): fx.staub(p, v * .4 + n * 1.2, st.surface_r, .9)
	if bool(st.crashed) and not _crash:
		var p := x * Vector3(0, .5, -.4); var k := clampf(v.length() / 11.0, .2, 1.4); fx.funken(p, v.normalized() + Vector3.UP * .4, int(40 * k), 4.0 + v.length() * .4); if k > .55: fx.scherben(x * Vector3(0, .85, -.75), v * .55, int(30 * k))
		for i in 5: fx.staub(x.origin + _streu(.3), v * .3 + Vector3.UP, st.surface_r, 1.3 * k)
	_crash = bool(st.crashed)
func _streu(r: float) -> Vector3: return Vector3(_r.randfn(0, r), _r.randfn(0, r), _r.randfn(0, r))
func _dir(v: Vector3, vor: Vector3, spin: float) -> Vector3: var h := Vector3(v.x, 0, v.z); return (h if h.length() > .8 and spin < h.length() * 3.0 else Vector3(vor.x, 0, vor.z)).normalized()
func _erde(s: String) -> Color: return {grass = Color(.105, .080, .048), gravel = Color(.20, .18, .15), dirt = Color(.10, .068, .042), forest = Color(.066, .046, .029)}.get(s, Color(.10, .08, .06))

# ---------------------------------------------------------------- Feuer am Rohr
func _feuer(st: Variant, dt: float, x: Transform3D, an: bool) -> void:
	var f: float = bike.get("flamme") if bike.get("flamme") != null else 0.0; _bf = maxf(0.0, _bf - dt * (7.0 + 5.0 * _bf)); var s := maxf(f, _bf); var p: Dictionary = bike.get("p") if bike.get("p") is Dictionary else {}; var rak := float(p.get("rakete_n", 0.0)) > 0.0; var jet := float(p.get("duese_n", 0.0)) > 0.0; var sprung := float(p.get("sprung_v", 0.0)) > 0.0
	_nitro = lerpf(_nitro, float(st.nitro) if not sprung else 0.0, 1.0 - exp(-dt * 14.0)); var L := Color(0, 0, 0); var ort := Vector3.ZERO; var g := 0.0; var hin := x.basis.z.normalized()
	for i in 2:
		var q := _flam[i]; var m: Node3D = null; var art := 0; var st_ := 0.0; var la := .34; var di := .075
		if i == 0 and (rak or jet) and _nitro > .02: m = _rak if _rak else _rohr[0]; art = 2 if rak else 3; st_ = _nitro; la = 1.5 if rak else 1.05; di = .17 if rak else .13
		elif (i == 0 or _rohr.size() > 1) and not (i == 1 and (rak or jet)):
			m = _rohr[i % _rohr.size()]; if _nitro > .05 and not rak and not jet: art = 1; st_ = _nitro; la = .62; di = .062
			elif s > .02: st_ = minf(s * 1.15, 1.2); la = (.36 + .44 * s) * _klein; di = (.085 + .06 * s) * (.25 + .75 * _klein)
		q.visible = an and m != null and st_ > .02; if not q.visible: continue
		if art == 3 and _duese_da: q.visible = false
		var d := _raus(m, hin); q.global_transform = Transform3D(Basis.looking_at(-d, Vector3.UP if absf(d.y) < .95 else Vector3.RIGHT), m.global_position); var fl := _r.randf_range(.86, 1.12)
		var mt: ShaderMaterial = q.material_override; if not mt.has_meta("n"): var sky: Node = Game.world.sys.get("sky") if Game.world else null; if sky: mt.set_shader_parameter("rauschen", sky.textur("wolken")); mt.set_meta("n", 1)
		mt.set_shader_parameter("art", art); mt.set_shader_parameter("staerke", st_ * fl); mt.set_shader_parameter("laenge", la * fl); mt.set_shader_parameter("dicke", di); mt.set_shader_parameter("zufall", _bf_z if art == 0 else i * 3.1)
		var c: Color = [Color(1, .52, .20), Color(.22, .42, 1), Color(1, .66, .34), Color(.75, .60, .85)][art]; var e: float = [2.6, 2.4, 7.5, 2.8][art] * st_ * fl; L += c * e * (_klein if art == 0 else 1.0); g = maxf(g, [3.6, 3.8, 9.0, 5.5][art]); ort = m.global_position + d * la * .45
		if art == 2 and fx: for k in _n("rk", 60.0, dt): var gr := _r.randf_range(.62, .86); fx.rauch(m.global_position + d * _r.randf_range(.9, 1.6), (st.velocity as Vector3) * .3 + d * 9.0 + _streu(.8), .24, Color(gr, gr * .97, gr * .93, .5), _r.randf_range(1.4, 3.4), 6.5, x.origin.y)
		if art == 0 and s > .55 and fx: for k in _n("bfs", 60.0 * s, dt): fx.funken(m.global_position + d * .05, d + Vector3.UP * .1, 1, 5.0)
	var e2 := maxf(L.r, maxf(L.g, L.b)); _licht.visible = e2 > .03 and an
	if _licht.visible: _licht.light_color = Color(L.r / e2, L.g / e2, L.b / e2); _licht.light_energy = e2 * .55; _licht.omni_range = g; _licht.global_position = ort

# ---------------------------------------------------------------- Lampen
func _lampen(st: Variant, nacht: float, weit: float) -> void:
	var v: Node = bike.get("visual"); if v == null or not v.has_method("marker"): _kopf.visible = false; _heck.visible = false; return
	var h: Node3D = v.marker("light_head"); var r: Node3D = v.marker("light_tail"); var an := bool(st.headlight); _kopf.visible = an and h != null and weit < 700.0; _heck.visible = (an or bool(st.brake_light)) and r != null and weit < 400.0
	if _kopf.visible: _kopf.global_transform = Transform3D(h.global_basis.orthonormalized(), h.global_position); (_kopf.material_override as ShaderMaterial).set_shader_parameter("staerke", lerpf(.40, 1.5, nacht))
	if _heck.visible: _heck.global_transform = Transform3D(_richt(r, st), r.global_position); (_heck.material_override as ShaderMaterial).set_shader_parameter("staerke", (.62 if bool(st.brake_light) else .22) * lerpf(.35, 1.0, nacht))
	if v.get("schatten_scheinwerfer") != null:
		var sch: bool = is_same(Game.player, bike) and nacht > .4 and str(Game.settings.get("preset", "hoch")) in ["hoch", "ultra"] and an
		if v.schatten_scheinwerfer != sch: v.schatten_scheinwerfer = sch; if v.get("lampe"): v.lampe.shadow_enabled = sch; v.lampe.shadow_bias = .03; v.lampe.shadow_normal_bias = 1.0; v.lampe.light_volumetric_fog_energy = 1.6
func _richt(m: Node3D, st: Variant) -> Basis: var d := _raus(m, (st.transform as Transform3D).basis.z); return Basis.looking_at(d, Vector3.UP if absf(d.y) < .95 else Vector3.RIGHT)
func _exit_tree() -> void:
	if fx and is_instance_valid(fx): for i in [1, 2]: fx.spur_ende(Vector2i(get_instance_id() % 100000, i))
