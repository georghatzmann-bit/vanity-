extends Node3D
## KOERPER VON FABIANS HUND: Netz, Fell, Knochen und Bewegung. Gefuehrt von hund.gd.
## Die Beinbewegung in Schritt, Trab und Galopp sind gemessene Winkel echter Hunde (assets/models/hund/gang.json, Quelle dort und in docs/QUELLEN.md).
## Jede Pfote steht am Boden wirklich fest (Ort in der Welt), auch in der Kurve, am Hang und an der Bordsteinkante; Knie, Ellbogen und Schulterblatt folgen daraus.
## Eingang (von hund.gd gesetzt): tempo m/s, dreh rad/s, haltung (steh, sitz, duck, schnueffel, schuettel), blick (Welt oder INF), angst 0..1, freude 0..1, hechel 0..1, zitter 0..1, druck 0..1 (Hand auf dem Kopf)
##   takt(dt) rechnet ein Bild · maul(staerke) = einmal bellen/winseln · bereit() = Netz geladen · kopf_welt() · knochen_welt(name, ort)
## Laden: static lade() gibt true, wenn alles da ist (nebenher, ruckelt nicht). Dreiecke nah 21000, mittel 3000, fern 560.
const Faeden := preload("res://scripts/core/faeden.gd")
const ORT := "res://assets/models/hund/"
const TL := .419                               ## Widerrist bis Huefte
const W0 := Vector3(0, .478, -.004); const H0 := Vector3(0, .418, .415)
## Haltungen: [Widerrist tiefer, Huefte tiefer, Rumpflaenge, Brust neigt, Becken neigt (Grad ueber die Linie hinaus), Hals1, Hals2, Kopf (Grad, + = Nase hoch), Vorderpfoten vor, Hinterpfoten vor, Hinterpfoten breiter, Mittelfuss flach 0..1]
const HALT := {
	steh = [.004, .004, 1.0, 0.0, 0.0, 1.0, 0.0, 3.0, 0.0, 0.0, 0.0, 0.0],
	sitz = [.020, .312, .98, -12.0, 4.0, 14.0, 12.0, 4.0, .012, .285, .032, 1.0],
	duck = [.185, .190, .96, -4.0, -10.0, -44.0, -26.0, -2.0, .045, .075, .018, .42],
	schnueffel = [.055, .012, 1.0, 0.0, 0.0, -82.0, -100.0, -58.0, .030, 0.0, 0.0, 0.0],
	schuettel = [.030, .026, 1.0, 0.0, 0.0, -34.0, -22.0, 4.0, .015, -.015, .02, 0.0]}
static var _d := {}; static var _job := -1; static var _bild := {}
var tempo := 0.0; var dreh := 0.0; var haltung := "steh"; var blick := Vector3.INF; var angst := 0.0; var freude := .5; var hechel := 0.0; var zitter := 0.0; var druck := 0.0
var boden := Callable()                        ## (x, z, y) -> Hoehe
var nur_mittel := false
# ---- innen
class Bein extends RefCounted:
	var i := 0; var hinten := false; var fest := true; var ort := Vector3.ZERO; var ab := Vector3.ZERO; var u0 := .5; var schritt := -1.0; var heim := Vector3.ZERO      ## ort = Ballen in der Welt; ab = Ballen beim Abheben (im Hund)
	var ml := Vector3.ZERO; var ml_jetzt := Vector3.ZERO; var w := PackedFloat32Array(); var u := 0.0; var dauer := .3; var lb := 0.0; var ist := Vector3.ZERO; var wm := 8.0; var wz := 72.0; var extra := 0.0; var gier := 0.0; var off := 0.0      ## ist = Ballen, wie er wirklich steht (beim Abrollen schon angehoben), Welt; wm, wz = Mittelfuss, Zehen (Grad)
var _be: Array[Bein] = []; var _g: Array[Transform3D] = []; var _r: PackedVector3Array; var _sk: RID; var _mi: Array[MeshInstance3D] = []; var _n := 0
var _phase := 0.0; var _wg := Vector3(1, 0, 0); var _gang := 0.0; var _hw := PackedFloat32Array(); var _ho := Vector2.ZERO; var _yaw := 0.0; var _nick := 0.0; var _biege := 0.0; var _t := 0.0; var _rng := RandomNumberGenerator.new()
var _lid := 0.0; var _lid_t := 2.0; var _maul := 0.0; var _maul_z := 0.0; var _ohr := Vector2.ZERO; var _ohr_v := Vector2.ZERO; var _wedel := 0.0; var _sw := 0.0; var _sw_v := 0.0; var _tau := 0.0; var _nase := 0.0; var _schuett := 0.0; var _herz := 0.0; var _erste := true; var _zuck := Vector2.ZERO; var _zuck_t := 1.0; var _gl := Vector2.ZERO; var _hoch := 0.0; var _a := 0.0; var _sh := 0.0; var _sk2 := 0.0

# ================================================================ Laden
static func lade() -> bool:
	if not _d.is_empty(): return true
	if _bild.is_empty():
		for n: String in ["hund_haut", "hund_haut_n", "hund_fell", "hund_haar", "hund_fern"]:
			if ResourceLoader.exists(ORT + n + ".png"): ResourceLoader.load_threaded_request(ORT + n + ".png")
			_bild[n] = null
	for n: String in _bild:
		if _bild[n] != null: continue
		if not ResourceLoader.exists(ORT + n + ".png"): return false
		if ResourceLoader.load_threaded_get_status(ORT + n + ".png") == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return false
		_bild[n] = ResourceLoader.load_threaded_get(ORT + n + ".png"); return false
	if _job < 0: _job = WorkerThreadPool.add_task(_lesen, false, "hund"); return false
	if not WorkerThreadPool.is_task_completed(_job): return false
	Faeden.warte(_job); _job = -1; _d = _fach
	for n: String in ["haut", "fell", "kram"]: var m := ShaderMaterial.new(); m.shader = load("res://shaders/hund_" + n + ".gdshader"); _d["m_" + n] = m
	(_d.m_haut as ShaderMaterial).set_shader_parameter("farbe", _bild.hund_haut); (_d.m_haut as ShaderMaterial).set_shader_parameter("huegel", _bild.hund_haut_n)
	var mf: ShaderMaterial = (_d.m_haut as ShaderMaterial).duplicate(); mf.set_shader_parameter("farbe", _bild.hund_fern); mf.set_shader_parameter("huegel", null); mf.set_shader_parameter("glatt", true); _d["m_fern"] = mf      # mittel und fern: eigenes kleines Bild
	(_d.m_fell as ShaderMaterial).set_shader_parameter("farbe", _bild.hund_fell); (_d.m_fell as ShaderMaterial).set_shader_parameter("haar", _bild.hund_haar)
	return true
static var _fach := {}
static func _lesen() -> void:
	var js: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORT + "hund.json")); var b := FileAccess.get_file_as_bytes(ORT + "hund.bin"); var o := {js = js, netz = {}}
	var teil := func(a: Array) -> PackedByteArray: return b.slice(int(a[0]), int(a[0]) + int(a[1]))
	for n: String in js.netze:
		var s: Dictionary = js.netze[n]; var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = (teil.call(s.p) as PackedByteArray).to_vector3_array(); a[Mesh.ARRAY_NORMAL] = (teil.call(s.n) as PackedByteArray).to_vector3_array(); a[Mesh.ARRAY_TEX_UV] = (teil.call(s.uv) as PackedByteArray).to_vector2_array()
		a[Mesh.ARRAY_BONES] = (teil.call(s.k) as PackedByteArray).to_int32_array(); a[Mesh.ARRAY_WEIGHTS] = (teil.call(s.g) as PackedByteArray).to_float32_array(); a[Mesh.ARRAY_INDEX] = (teil.call(s.i) as PackedByteArray).to_int32_array()
		var c8: PackedByteArray = teil.call(s.c); var c := PackedColorArray(); c.resize(c8.size() / 4)
		for i in c.size(): c[i] = Color8(c8[i * 4], c8[i * 4 + 1], c8[i * 4 + 2], c8[i * 4 + 3])
		a[Mesh.ARRAY_COLOR] = c; var am := ArrayMesh.new(); am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); am.custom_aabb = AABB(Vector3(-.55, -.35, -.75), Vector3(1.1, 1.35, 1.7)); o.netz[n] = am
	var gj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ORT + "gang.json")); o.gang = [_gang_lesen(gj.schritt), _gang_lesen(gj.trab), _gang_lesen(gj.galopp)]
	var j := PackedVector3Array(); for p: Array in js.gelenk: j.append(Vector3(p[0], p[1], p[2]))
	o.j = j; o.nase = Vector3(js.nase[0], js.nase[1], js.nase[2]); o.oese = Vector3(js.oese[0], js.oese[1], js.oese[2]); _fach = o
## Kurven einer Gangart: w[Bein] = 4 x 64 Winkel, dazu der Weg des Ballens in der Luft: q (0..1 von Abheben bis Aufsetzen) und h (Hoehe m), aus denselben Winkeln gerechnet
static func _gang_lesen(d: Dictionary) -> Dictionary:
	var o := {phase = PackedFloat32Array(d.phase), sv = float(d.stand_v), sh = float(d.stand_h), r = [], w = [], q = [], h = [], vor = []}
	for k in 3: o.r.append(PackedFloat32Array(d.rumpf[k]))
	for i in 4:
		var hi := i < 2; var l: Array = (d.hinten if hi else d.vorn)[i % 2]; var w := PackedFloat32Array(); for k in 4: w.append_array(PackedFloat32Array(l[k]))
		var len_: Array = [.165, .165, .108] if hi else [.128, .128, .158, .062]; var x := PackedFloat32Array(); var y := PackedFloat32Array()
		for s in 64:
			var a := 0.0; var b := 0.0
			for k in len_.size():
				var g := deg_to_rad(w[k * 64 + s] if hi or k < 3 else mitte(w[3 * 64 + s], s)); a += sin(g) * float(len_[k]); b -= cos(g) * float(len_[k])
			x.append(a); y.append(b)
		var q := PackedFloat32Array(); var h := PackedFloat32Array(); var x0 := x[32]; var x1 := x[0]; var y0 := y[32]; var y1 := y[0]
		for s in 33: var e := (32 + s) % 64; q.append(clampf((x[e] - x0) / (x1 - x0), 0.0, 1.15)); h.append(maxf(0.0, y[e] - lerpf(y0, y1, s / 32.0)))
		o.w.append(w); o.q.append(q); o.h.append(h); o.vor.append(clampf(x1 / (x1 - x0), .35, .7))
	return o
## Vorn ist im Messwert die Pfote ein Stueck (Handgelenk bis Zehenspitze). Daraus die Mittelhand: am Boden steht sie steiler als die ganze Pfote, in der Luft fast gerade
static func mitte(hand: float, s: float) -> float: return hand - lerpf(47.0, 22.0, smoothstep(26.0, 40.0, s) * (1.0 - smoothstep(54.0, 63.5, s)))

var _da := false                               ## gebaut. Nicht am Skelett ablesen: ohne Bild (--headless) gibt es keins
func bereit() -> bool: return _da
func _ready() -> void: _rng.randomize(); physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
func bauen() -> void:
	if bereit() or _d.is_empty(): return
	_da = true; _r = _d.j; _n = _r.size(); _g.resize(_n); _sk = RenderingServer.skeleton_create(); RenderingServer.skeleton_allocate_data(_sk, _n)
	for t: Array in [["haut0", "haut", 0.0, 13.0], ["fell", "fell", 0.0, 13.0], ["kram", "kram", 0.0, 24.0], ["haut1", "fern", 13.0, 32.0], ["haut2", "fern", 32.0, 170.0]]:
		if nur_mittel and t[0] in ["haut0", "fell"]: continue
		var m := MeshInstance3D.new(); m.mesh = _d.netz[t[0]]; m.material_override = _d["m_" + t[1]]; m.visibility_range_begin = t[2] if not (nur_mittel and t[0] == "haut1") else 0.0; m.visibility_range_end = t[3]; m.visibility_range_end_margin = .8; m.visibility_range_begin_margin = .8 if m.visibility_range_begin > 0.0 else 0.0; m.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		if t[0] == "fell": m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m); _mi.append(m)
		if _sk.is_valid(): RenderingServer.instance_attach_skeleton(m.get_instance(), _sk)
	_be.clear()
	for i in 4:
		var b := Bein.new(); b.i = i; b.hinten = i < 2; b.w.resize(4); var q := "l" if i % 2 == 0 else "r"; b.lb = _idx(("ober_" if b.hinten else "blatt_") + q); var z := _r[_idx(("hzeh_" if b.hinten else "vzeh_") + q)]; b.ml = Vector3(z.x, 0, z.z); _be.append(b)
	_hw.resize(12); for k in 12: _hw[k] = HALT.steh[k]
	_erste = true
func _exit_tree() -> void:
	_da = false
	if _sk.is_valid(): RenderingServer.free_rid(_sk); _sk = RID()
	for m in _mi: m.queue_free()
	_mi.clear()
static func _idx(n: String) -> int: return (_d.js.knochen as Array).find(n)
func _hoehe(p: Vector3) -> float: return boden.call(p.x, p.z, p.y) if boden.is_valid() else 0.0
static func _rx(grad: float) -> Basis: return Basis(Vector3.RIGHT, deg_to_rad(grad))
func _kurve(k: PackedFloat32Array, off: int, s: float) -> float: var i := int(s) & 63; return lerpf(k[off + i], k[off + ((i + 1) & 63)], s - floorf(s))
func _rumpf(g: Dictionary, k: int, p: float) -> float: var s := fposmod(p, 1.0) * 32.0; var i := int(s) & 31; var a: PackedFloat32Array = g.r[k]; return lerpf(a[i], a[(i + 1) & 31], s - floorf(s))

# ================================================================ Bewegung
func takt(dt: float) -> void:
	if not bereit(): return
	dt = minf(dt, .05); _t += dt; _a = angst if _erste else lerpf(_a, angst, 1.0 - exp(-dt * 9.0)); var v := absf(tempo); var lauf := v > .10 or (_gang > .5 and v > .05)
	# Gangart: Gewichte Schritt, Trab, Galopp
	var tr := smoothstep(1.45, 1.85, v); var ga := smoothstep(3.25, 3.85, v); var ziel := Vector3(1.0 - tr, tr * (1.0 - ga), ga); _wg = _wg.move_toward(ziel, dt * 4.5); var sw := _wg.x + _wg.y + _wg.z; var wg := _wg / maxf(sw, .001); _gang = move_toward(_gang, 1.0 if lauf else 0.0, dt * 5.0)
	var ts := wg.x * clampf(.68 * pow(maxf(v, .25), -.45), .55, 1.15) + wg.y * .49 * pow(maxf(v, 1.0) / 2.2, -.33) + wg.z * .425 * pow(maxf(v, 2.0) / 4.0, -.20)
	if lauf: _phase = fposmod(_phase + dt / ts, 1.0)
	_haltung(dt, v, wg)
	# Boden unter Vorder- und Hinterhand
	var x := global_transform; var hv := x.origin.y; var hh := hv
	if boden.is_valid(): hv = _hoehe(x * Vector3(0, .1, 0)); hh = _hoehe(x * Vector3(0, .1, .40))
	var zv := hv - x.origin.y; var zh := hh - x.origin.y
	if _erste: _ho = Vector2(zv, zh)
	_ho = _ho.lerp(Vector2(zv, zh), 1.0 - exp(-dt * 11.0))
	_rumpf_setzen(dt, v, wg)
	for b in _be: _bein(b, dt, v, wg, ts, lauf, x)
	if not lauf: _stand_schritte(x)
	_kopf_setzen(dt, v, wg); _schwanz_setzen(dt, v)
	if _sk.is_valid():
		for i in _n: RenderingServer.skeleton_bone_set_transform(_sk, i, _g[i] * Transform3D(Basis(), -_r[i]))
	_erste = false

func _haltung(dt: float, v: float, wg: Vector3) -> void:
	var h: Array = HALT[haltung]; var k := 1.0 - exp(-dt * (4.2 if haltung in ["sitz", "steh"] else 6.5))
	for i in 12: _hw[i] = lerpf(_hw[i], h[i], k if not _erste else 1.0)
	var bi := clampf(-dreh * .16, -.42, .42); _biege = lerpf(_biege, bi, 1.0 - exp(-dt * 6.0)); _herz = zitter

var _wi := Transform3D(); var _hu := Transform3D(); var _nv := 0.0
func _rumpf_setzen(dt: float, v: float, wg: Vector3) -> void:
	var g: Array = _d.gang; var a := _gang; var dw := 0.0; var dh := 0.0; var dl := 0.0
	for k in 3:
		var m := wg[k] * a; if m < .002: continue
		var am := m * (.75 if k == 0 else .62 if k == 1 else .80); dw += _rumpf(g[k], 0, _phase) * am; dh += _rumpf(g[k], 1, _phase) * am; dl += _rumpf(g[k], 2, _phase) * m * (.25 if k < 2 else .75)
	var tief := a * (wg.x * .012 + wg.y * .022 + wg.z * .030); var ze := (sin(_t * 71.0) * .6 + sin(_t * 97.0 + 1.0) * .4) * _herz; var atm := sin(_tau)
	var W := Vector3(sin(_phase * TAU) * .006 * a * wg.x + ze * .0010, W0.y + _ho.x - _hw[0] - tief + dw * TL + ze * .0009, W0.z)
	var hy := H0.y + _ho.y - _hw[1] - tief + dh * TL - ze * .0007; var L := TL * _hw[2] * (1.0 + dl); var dy := clampf(W.y - hy - (W0.y - H0.y), -L * .7, L * .93); var nk := asin(clampf((W.y - hy) / L, -.95, .95)) - asin((W0.y - H0.y) / TL); var dz := sqrt(maxf(L * L - (W.y - hy) * (W.y - hy), .0004))
	var ro := 0.0; var schu := 0.0; _schuett = move_toward(_schuett, 1.0 if haltung == "schuettel" else 0.0, dt * 5.0)
	if _schuett > 0.0: schu = _schuett
	var by := Basis(Vector3.UP, _biege); _nick = nk
	var nb := rad_to_deg(nk) + _hw[3] * minf(1.0, _hw[1] / .19) ; var np := rad_to_deg(nk) + _hw[4] * minf(1.0, _hw[1] / .19) - dl * a * 95.0 * wg.z
	var seite := sin(_phase * TAU) * a; ro = seite * (wg.x * 2.6 + wg.y * 1.0); var rs := sin(_t * TAU * 4.6); var rs2 := sin(_t * TAU * 4.6 - 1.1)
	_wi = Transform3D(_rx(nb) * Basis(Vector3.BACK, deg_to_rad(-ro * .6 + schu * 17.0 * rs)), W)
	var H := by * Vector3(0, 0, dz) + Vector3(-W.x * .3 - seite * .004 * wg.x + ze * .0012, hy, W.z); _hu = Transform3D(by * _rx(np) * Basis(Vector3.BACK, deg_to_rad(ro + schu * 13.0 * rs2)), H)
	# Atmen: Brustkorb und Flanke
	var am2 := lerpf(.010, .017, hechel) * (1.0 + _herz); var bs := Vector3(1.0 + atm * am2, 1.0 + atm * am2 * .5, 1.0)
	_g[2] = _wi * Transform3D(Basis.from_scale(bs), _r[2] - W0); _g[0] = _hu * Transform3D(Basis(), _r[0] - H0)
	var a1 := _wi * (_r[1] - W0); var a2 := _hu * (_r[1] - H0); var q := _wi.basis.get_rotation_quaternion().slerp(_hu.basis.get_rotation_quaternion(), .52); var wo := sin(PI * .5) * absf(np - nb) * .0002
	_g[1] = Transform3D(Basis(q) * Basis.from_scale(Vector3(1.0 + atm * am2 * 1.5, 1.0 + atm * am2, 1.0)), a1.lerp(a2, .52) + Vector3(0, wo, 0))

func _heim(b: Bein) -> Vector3:                 ## Ruheort des Ballens im Hund
	var p := b.ml
	if b.hinten: p.z = _r[int(b.lb)].z + (b.ml.z - _r[int(b.lb)].z); p.x *= 1.0 + _hw[10] / .066; p = Basis(Vector3.UP, _biege) * Vector3(p.x, 0, p.z - _hw[9])
	else: p.z -= _hw[8]
	return p
func _bein(b: Bein, dt: float, v: float, wg: Vector3, ts: float, lauf: bool, x: Transform3D) -> void:
	var g: Array = _d.gang; var heim := _heim(b); b.heim = heim; var i := b.i; var ph := 0.0; var du := 0.0; var vor := 0.0
	# Phase dieses Beins: von Gangart zu Gangart auf dem Kreis gemischt
	var pc := Vector2.ZERO; var alt := b.off
	for k in 3: if wg[k] > .001: pc += Vector2.from_angle(float(g[k].phase[i]) * TAU) * wg[k]; du += (g[k].sh if b.hinten else g[k].sv) * wg[k]; vor += float(g[k].vor[i]) * wg[k]
	if v < 1.0: du += (1.0 - v) * .11 * wg.x
	b.off = fposmod(alt + clampf(wrapf(pc.angle() / TAU - alt, -.5, .5), -dt * 1.1, dt * 1.1), 1.0) if _gang > .05 and not _erste else fposmod(pc.angle() / TAU, 1.0)      # von Gangart zu Gangart wandert jedes Bein auf dem kuerzesten Weg in den neuen Takt
	ph = fposmod(_phase - b.off, 1.0); var inv := x.affine_inverse()
	if _erste: b.ort = x * heim; b.ort = _auf_boden(b.ort, x); b.ist = b.ort; b.fest = true; b.schritt = -1.0; b.gier = x.basis.get_euler().y
	var u := 0.0; var rel := Vector3.ZERO; var stand := ph < du
	if lauf:
		u = ph / du * 32.0 if stand else 32.0 + (ph - du) / (1.0 - du) * 32.0; var auf := rel_auf(heim, v, ts, du, vor); var aw := _auf_boden(x * auf, x)
		if b.schritt >= 0.0 and not stand: b.schritt = -1.0; b.fest = false; b.ab = b.ml_jetzt; b.u0 = clampf(u, 32.0, 60.0); b.dauer = 0.0; _huerde(b, aw, x)
		elif b.schritt >= 0.0: rel = _setzen(b, dt, aw, x)
		elif b.fest and not stand: b.fest = false; b.ab = inv * b.ist; b.u0 = clampf(u, 32.0, 60.0); b.dauer = 0.0; _huerde(b, aw, x)
		elif b.fest and (inv * b.ort - heim).length() > maxf(.13, v * ts * du * .75 + .06): b.schritt = 0.0; b.fest = false; b.ab = inv * b.ist; b.dauer = .15; _huerde(b, aw, x); rel = b.ab      # steht zu weit weg: schnell nachsetzen
		elif not b.fest and stand: b.ort = _auf_boden(x * b.ml_jetzt, x) if b.dauer > .02 else b.ist; b.fest = true; b.gier = x.basis.get_euler().y
		if not b.fest and b.schritt < 0.0:
			b.dauer += dt; var s := clampf(u - 32.0, 0.0, 31.99); var q := 0.0; var q0 := 0.0; var h := 0.0; var h0 := 0.0; var n := int(s); var f := s - n; var s0 := int(b.u0 - 32.0)
			for k in 3:
				if wg[k] < .001: continue
				var kq: PackedFloat32Array = g[k].q[i]; var kh: PackedFloat32Array = g[k].h[i]; q += lerpf(kq[n], kq[n + 1], f) * wg[k]; h += lerpf(kh[n], kh[n + 1], f) * wg[k]; q0 += kq[s0] * wg[k]; h0 += kh[s0] * wg[k]
			var t := clampf((s - s0) / maxf(32.0 - s0, 1.0), 0.0, 1.0); var e := clampf((q - q0) / maxf(1.0 - q0, .05), -.1, 1.15); rel = b.ab.lerp(auf, e); var y1 := aw.y - x.origin.y; var st := 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t) if y1 > b.ab.y else t * t * (3.0 - 2.0 * t); rel.y = lerpf(b.ab.y, y1, st) + maxf(0.0, h - h0 * (1.0 - t)) * clampf(v / .8, .55, 1.0) + b.extra * sin(PI * minf(1.0, t * .9 + .1)); rel.y = maxf(rel.y, _hoehe(x * rel + Vector3(0, .1, 0)) - x.origin.y + .010 * sin(PI * t))
	else:
		if not b.fest and b.schritt < 0.0: b.schritt = 0.0; b.ab = b.ml_jetzt; b.dauer = .24; b.extra = 0.0            # mitten im Schwung stehen geblieben: Schritt zu Ende setzen
		if b.schritt >= 0.0: rel = _setzen(b, dt, _auf_boden(x * heim, x), x); u = 32.0 + clampf(b.schritt, 0.0, 1.0) * 32.0
		else: u = 14.0
	if b.fest: rel = inv * b.ort
	b.ml_jetzt = rel; b.u = u; _bein_knochen(b, rel, u, dt, v, wg, lauf, x)
func _auf_boden(p: Vector3, x: Transform3D) -> Vector3: return Vector3(p.x, _hoehe(p + Vector3(0, .12, 0)) if boden.is_valid() else x.origin.y, p.z)
## Ein einzelner Schritt (im Stand oder zum Nachsetzen) nach aw
func _setzen(b: Bein, dt: float, aw: Vector3, x: Transform3D) -> Vector3:
	b.schritt += dt / maxf(b.dauer, .10); var t := clampf(b.schritt, 0.0, 1.0); var e := t * t * (3.0 - 2.0 * t); var rel := b.ab.lerp(x.affine_inverse() * aw, e); rel.y = lerpf(b.ab.y, aw.y - x.origin.y, e) + sin(PI * t) * (.036 + b.extra)
	if t >= 1.0: b.schritt = -1.0; b.fest = true; b.ort = aw; b.ist = aw; b.gier = x.basis.get_euler().y
	return rel
## Bordstein oder Stufe auf dem Weg: so viel hoeher heben
func _huerde(b: Bein, aw: Vector3, x: Transform3D) -> void:
	b.extra = 0.0; if not boden.is_valid(): return
	var a := x * b.ab
	for t: float in [.2, .4, .6, .8]: var p := a.lerp(aw, t); b.extra = maxf(b.extra, _hoehe(p + Vector3(0, .12, 0)) + .012 - p.y - .03)
	b.extra = minf(b.extra, .16)
func rel_auf(heim: Vector3, v: float, ts: float, du: float, vor: float) -> Vector3:                     ## Aufsetzen: so weit vor dem Ruheort, dass der Koerper mitten in der Standzeit darueber ist
	var w := v * ts * du * vor; var p := heim + Vector3(0, 0, -w); return p.rotated(Vector3.UP, dreh * ts * du * .5) if absf(dreh) > .05 else p

func _stand_schritte(x: Transform3D) -> void:   ## im Stehen: steht eine Pfote zu weit weg, setzt er sie nach, eine nach der anderen
	var luft := 0; for b in _be: if not b.fest: luft += 1
	if luft >= (2 if haltung == "duck" or _a > .6 else 1): return
	var bw := .045 if absf(dreh) < .3 else .075; var wer: Bein = null; var inv := x.affine_inverse()
	for b in _be:
		if not b.fest: continue
		var d := inv * b.ort - b.heim; d.y = 0.0; var w := d.length() + maxf(0.0, absf(wrapf(x.basis.get_euler().y - b.gier, -PI, PI)) - .30) * .35
		if w > bw: bw = w; wer = b
	if wer: wer.schritt = 0.0; wer.extra = 0.0; wer.ab = inv * wer.ist; wer.dauer = lerpf(.30, .20, minf(1.0, absf(dreh) * .5 + _a)); wer.fest = false

func _bein_knochen(b: Bein, M0: Vector3, u: float, dt: float, v: float, wg: Vector3, lauf: bool, x: Transform3D) -> void:
	var k := int(b.lb); var g: Array = _d.gang; var a := _gang; var hi := b.hinten; var wi := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for n in 3:
		if wg[n] < .001: continue
		var kw: PackedFloat32Array = g[n].w[b.i]; for s in 4: wi[s] += _kurve(kw, s * 64, u) * wg[n]
	var am := clampf(v / .9, .5, 1.0)              # langsam: kleinere Ausschlaege
	var wurz := (_hu * (_r[k] - H0)) if hi else (_wi * (_r[k] - W0)); var zeh := _r[k + 3 + (0 if hi else 1)]; var fuss := _r[k + 2 + (0 if hi else 1)]; var zl := .050; var M := M0 + Vector3(0, zeh.y, 0); var ruhe_z := 72.0 if hi else 70.0; var ruhe_m := 8.0 if hi else 12.0
	# Mittelfuss und Zehen: aus der Messung, im Stand aus der Haltung
	var stau := clampf(1.0 - (wurz - M).length() / ((_r[k] - zeh).length()), -.2, .8); var st_m := ruhe_m + stau * (64.0 if hi else 26.0); if hi: st_m = lerpf(st_m, 87.0, _hw[11] * smoothstep(.02, .26, _hw[1]) if haltung != "duck" else _hw[11] * .75)
	var wm := st_m; var wz := ruhe_z + (0.0 if wm < 30.0 else 0.0)
	if a > .01:
		var gm := (wi[2] if hi else mitte(wi[3], u)); gm = lerpf(ruhe_m, gm, am) if u >= 28.0 else lerpf(ruhe_m, gm - (22.0 if hi else 0.0) * 0.0, am); wm = lerpf(st_m, gm, a)
		var gz := (wi[3] - 14.0 if hi else (gm + 58.0 if u < 26.0 else lerpf(gm + 58.0, wi[3] + 6.0, smoothstep(26.0, 34.0, u) * (1.0 - smoothstep(56.0, 63.0, u))))); wz = lerpf(ruhe_z, minf(gz, 86.0), a)
	elif b.schritt >= 0.0: var t := b.schritt; wz = ruhe_z - 55.0 * sin(PI * minf(1.0, t * 1.15)) * (1.0 - t * .3); wm = st_m - (16.0 if hi else 34.0) * sin(PI * t)
	if _erste: b.wm = wm; b.wz = wz
	var kt := 1.0 - exp(-dt * (55.0 if lauf and a > .9 else 16.0)); b.wm = lerpf(b.wm, wm, kt); b.wz = lerpf(b.wz, wz, minf(1.0, kt * 1.2)); wm = b.wm; wz = b.wz       # nie ruckartig, auch wenn er mitten im Schritt anhaelt
	if b.fest or (lauf and u < 32.0):
		if wz < ruhe_z - 3.0:                       # Abrollen: die Zehenspitze bleibt liegen, der Ballen hebt sich
			var d0 := deg_to_rad(ruhe_z); var d1 := deg_to_rad(maxf(wz, 4.0)); var tip := M + Vector3(0, -cos(d0), -sin(d0)) * zl; M = tip - Vector3(0, -cos(d1), -sin(d1)) * zl
		else: wz = minf(wz, ruhe_z + 1.0)
	b.ist = x * (M - Vector3(0, zeh.y, 0))
	var W := M - _rx(wm - ruhe_m) * (zeh - fuss)    # Sprunggelenk / Handgelenk
	var oben := wurz; var ga := Transform3D()
	if not hi:                                      # Schulterblatt dreht auf dem Brustkorb
		var vorw := rad_to_deg(atan2(wurz.z - M.z, wurz.y - M.y)); var ws := 27.0 + vorw * .45 + stau * 34.0; if a > .01: ws = lerpf(ws, lerpf(27.0, wi[0] + 8.0, .85 * am), a)
		ws = clampf(ws, -14.0, 62.0); var bb := _wi.basis.orthonormalized() * _rx(ws - 27.0 - rad_to_deg(_nick) * .55) if a < .5 else _rx(ws - 27.0); bb = _rx(ws - 27.0); _g[k] = Transform3D(bb, wurz); oben = wurz + bb * (_r[k + 1] - _r[k]); k += 1
	# Zwei Knochen von oben nach W. Reicht es nicht, wird der Mittelfuss gestreckt, dann das Bein gestreckt gezogen
	var l1 := (_r[k + 1] - _r[k]).length(); var l2 := (_r[k + 2] - _r[k + 1]).length(); var mx := (l1 + l2) * .992
	for _v in 3:
		var weg := oben.distance_to(W); if weg <= mx: break
		var zu := (oben - M).normalized(); var ist := (W - M).normalized(); W = M + ist.slerp(zu, .6) * W.distance_to(M)
	var d := W - oben; var l := d.length()
	if l > mx: W = oben + d / l * mx; d = W - oben; l = mx; M = W + (M - W).normalized() * (zeh - fuss).length()
	var aussen := (.22 + (.55 * _hw[11] if hi and _hw[1] > .1 else 0.0)) * signf(_r[k].x); var pol := Vector3(aussen, .12 if hi else 0.0, -1.0) if hi else Vector3(aussen * .55, -.15, 1.0); var n := d / l; pol = (pol - n * pol.dot(n)).normalized(); var c := clampf((l1 * l1 + l * l - l2 * l2) / (2.0 * l1 * l), -1.0, 1.0); var kn := oben + n * l1 * c + pol * l1 * sqrt(1.0 - c * c); var ach := n.cross(pol).normalized() * (1.0 if hi else -1.0)
	_g[k] = Transform3D(_dreh(_r[k + 1] - _r[k], kn - oben, ach), oben); _g[k + 1] = Transform3D(_dreh(_r[k + 2] - _r[k + 1], W - kn, ach), kn)
	_g[k + 2] = Transform3D(_dreh(zeh - fuss, M - W, ach.lerp(Vector3.RIGHT, .7).normalized()), W)
	var nei := 0.0
	if b.fest and boden.is_valid(): var p1 := x * (M0 + Vector3(0, 0, -.05)); var p2 := x * (M0 + Vector3(0, 0, .03)); nei = rad_to_deg(atan2(_hoehe(p1) - _hoehe(p2), .08)); nei = clampf(nei, -28.0, 28.0)
	_g[k + 3] = Transform3D(_rx(wz - ruhe_z + nei), M)
## Drehung, die das Glied aus der Ruhelage a in die Richtung b bringt; ach = Gelenkachse jetzt (in Ruhe: x)
static func _dreh(a: Vector3, b: Vector3, ach: Vector3) -> Basis:
	var y0 := a.normalized(); var x0 := (Vector3.RIGHT - y0 * y0.x).normalized(); var y1 := b.normalized(); var x1 := (ach - y1 * ach.dot(y1)).normalized(); return Basis(x1, y1, x1.cross(y1)) * Basis(x0, y0, x0.cross(y0)).transposed()

func _kopf_setzen(dt: float, v: float, wg: Vector3) -> void:
	var a := _gang; var sn := smoothstep(.0, 1.0, clampf((-_hw[5] - 44.0) / 34.0, 0.0, 1.0)) * (1.0 if haltung == "schnueffel" else 0.0)
	# Atmen, Hecheln
	_tau = fposmod(_tau + dt * TAU * lerpf(lerpf(.35, .9, minf(1.0, v * .3 + _a)), 4.4, hechel), TAU * 1000.0)
	# Blick
	var z := Vector2.ZERO
	if blick.is_finite() and sn < .5:
		var e := (global_transform.affine_inverse() * blick) - Vector3(0, .62, -.25); z = Vector2(clampf(atan2(-e.x, -e.z), -1.35, 1.35), clampf(atan2(e.y, Vector2(e.x, e.z).length()), -.7, .75)); if absf(atan2(-e.x, -e.z)) > 2.5: z = Vector2(z.x * .5, 0)
	_zuck_t -= dt
	if _zuck_t <= 0.0: _zuck_t = _rng.randf_range(.8, 3.2); _zuck = Vector2(_rng.randf_range(-.30, .30), _rng.randf_range(-.08, .10)) * (1.0 if not blick.is_finite() else .25) * (1.0 - a * .5)
	z += _zuck * (1.0 - sn) + Vector2(-_biege * .9, 0); _gl = _gl.lerp(z, 1.0 - exp(-dt * (7.0 if _a < .5 else 11.0))); var gy := _gl.x; var gn := rad_to_deg(_gl.y)
	var h1 := _hw[5] - a * (wg.x * 12.0 + wg.y * 9.0 + wg.z * 26.0) * (1.0 - sn); var h2 := _hw[6] - a * (wg.x * 5.0 + wg.y * 4.0 + wg.z * 14.0) * (1.0 - sn); var kk := _hw[7] + a * (wg.x * 2.0 - wg.y * 2.0 - wg.z * 4.0)
	h1 -= _a * 13.0 * (1.0 if haltung == "steh" else .3) * (1.0 - sn); h2 -= _a * 8.0 * (1.0 - sn); h1 += freude * 5.0 * (1.0 - _a) * (1.0 - a) * (1.0 - sn)
	var nb := rad_to_deg(_wi.basis.orthonormalized().get_euler().x); var nod := sin((_phase * 2.0 - .15) * TAU) * a * (wg.x * 2.4 + wg.y * .7) + sin((_phase - .1) * TAU) * a * wg.z * 5.0; h1 += nb * (.32 if haltung != "sitz" else .55) + nod + _hoch; var rs := sin(_t * TAU * 4.6 + .9) * _schuett
	if druck > 0.0: kk += druck * (9.0 + 3.0 * sin(_t * 2.1)); h1 += druck * 4.0
	var ze := sin(_t * 83.0) * _herz
	var g1 := Basis(Vector3.UP, gy * .28) * _rx(h1 + gn * .20) * Basis(Vector3.BACK, deg_to_rad(rs * 16.0)); _g[3] = Transform3D(g1, _wi * (_r[3] - W0))
	var g2 := Basis(Vector3.UP, gy * .62) * _rx(h2 + gn * .50 + ze * .5) * Basis(Vector3.BACK, deg_to_rad(rs * 26.0)); _g[4] = Transform3D(g2, _g[3] * (_r[4] - _r[3]))
	var neig := sin(_t * .9) * 2.0 + druck * (10.0 * sin(_t * 1.35) + 6.0) + clampf(_zuck.x * 22.0, -8.0, 8.0) * (1.0 - a); var schn := 0.0
	if sn > 0.0: schn = sin(_t * 1.7) * 13.0 * sn; _nase = sin(_t * TAU * 4.2) * sn
	else: _nase = 0.0
	var gk := Basis(Vector3.UP, gy + deg_to_rad(schn)) * _rx(kk + gn + ze * .6 + _nase * 1.2 + _maul_z * 9.0) * Basis(Vector3.BACK, deg_to_rad(neig + rs * 34.0)); _g[5] = Transform3D(gk, _g[4] * (_r[5] - _r[4]))
	# Nase dicht am Boden, wenn er schnuppert
	if sn > .3 and boden.is_valid(): var na := global_transform * (_g[5] * ((_d.nase as Vector3) - _r[5])); var er := (_hoehe(na) + .022 + .010 * sin(_t * 2.3) - na.y); _hoch = clampf(_hoch + er * dt * 260.0, -40.0, 45.0)
	else: _hoch = lerpf(_hoch, 0.0, 1.0 - exp(-dt * 5.0))
	# Maul: hecheln, bellen
	_maul_z = move_toward(_maul_z, 0.0, dt * 6.5); _maul = lerpf(_maul, maxf(hechel * (.62 + .12 * sin(_tau)), _maul_z), 1.0 - exp(-dt * 30.0)); var kf := _g[5] * Transform3D(Basis(), -_r[5])
	var mz := 1.0 - smoothstep(.0, .22, _maul); _g[6] = kf * Transform3D(_rx(3.8 + 1.8 * mz - 27.0 * _maul), _r[6]); _g[7] = _g[6] * Transform3D(_rx(-14.0 * hechel + 3.0 * sin(_tau) * hechel) * Basis.from_scale(Vector3(1.0 + .1 * hechel - .25 * mz, 1.0 - .5 * mz, 1.0 + .55 * hechel - .55 * mz)), _r[7] - _r[6] + Vector3(0, -.004, .012) * mz)       # mz: Maul zu, die Zunge liegt hinten
	# Ohren: hoeren hin, liegen bei Angst an, schwingen nach
	var be := Vector2(nod * -.05 + rs * .9 + (_rng.randf() - .5) * .02, 0); _ohr_v += (be * 60.0 - _ohr * 190.0 - _ohr_v * 13.0) * dt; _ohr += _ohr_v * dt; var zur := maxf(_a, druck * .55) + a * wg.z * .45
	for s in 2:
		var i := 8 + s * 2; var vz := -1.0 if s == 0 else 1.0; var wip := _ohr.x * vz if _schuett > .1 else _ohr.x; var o := kf * Transform3D(Basis(Vector3.BACK, deg_to_rad(-vz * (34.0 * zur)) + wip * .5) * _rx(-38.0 * zur + (6.0 if s == 0 else -4.0) * sin(_t * .7 + s)) * Basis(Vector3.UP, vz * .5 * zur), _r[i]); _g[i] = o
		_g[i + 1] = o * Transform3D(Basis(Vector3.BACK, wip * .9 - deg_to_rad(vz * 14.0 * zur)) * _rx(18.0 * zur - (8.0 if s == 0 else 0.0) * freude * (1.0 - zur)), _r[i + 1] - _r[i])
	# Augen
	_lid_t -= dt
	if _lid_t <= 0.0: _lid_t = _rng.randf_range(1.8, 5.5); _lid = 1.0
	_lid = move_toward(_lid, 0.0, dt * 6.0); var zu := maxf(sin(minf(_lid, 1.0) * PI), maxf(druck * (.45 + .25 * sin(_t * .8)), .26)) - _a * .18
	for s in 2: _g[35 + s] = kf * Transform3D(_rx(-46.0 * zu), _r[35 + s])

func _schwanz_setzen(dt: float, v: float) -> void:
	var fr := freude * (1.0 - _a); _wedel += dt * TAU * lerpf(1.2, 3.1, fr); var am := lerpf(3.0, 34.0, fr * fr) * (1.0 - .55 * minf(1.0, v * .35)); var hin := -dreh * .10 - _biege * .3; _sw_v += ((hin - _sw) * 90.0 - _sw_v * 11.0) * dt; _sw += _sw_v * dt
	var hoch := lerpf(8.0, -46.0, fr) - _gang * (_wg.y * 14.0 + _wg.z * 26.0) * (1.0 - _a) + _a * 44.0; if haltung == "sitz": hoch += 6.0 + 20.0 * smoothstep(.1, .3, _hw[1])
	var kr := lerpf(1.0, -9.0, fr) + _a * 13.0; _sh = hoch if _erste else lerpf(_sh, hoch, 1.0 - exp(-dt * 9.0)); _sk2 = kr if _erste else lerpf(_sk2, kr, 1.0 - exp(-dt * 9.0)); hoch = _sh; kr = _sk2; var p := _hu * (_r[12] - H0); var ba := _hu.basis.orthonormalized(); var rs := sin(_t * TAU * 4.6 - 2.0) * _schuett
	if haltung == "sitz": ba = ba.slerp(Basis(ba.get_rotation_quaternion().slerp(Quaternion.IDENTITY, .75)), smoothstep(.1, .3, _hw[1]))
	for i in 5:
		var w := deg_to_rad(am * (.55 + .22 * i) * sin(_wedel - i * .55)) + _sw * (.7 + .25 * i) + rs * .35; ba = ba * Basis(Vector3.UP, w * (1.0 if i == 0 else .38)) * _rx(hoch if i == 0 else kr * (1.0 + .2 * i)); _g[12 + i] = Transform3D(ba, p)
		if i < 4:
			p = _g[12 + i] * (_r[13 + i] - _r[12 + i])
			var bo := _ho.y + .028                                          # Schwanz liegt auf dem Boden, geht nicht hinein
			if p.y < bo: p.y = bo; ba = Basis(ba.get_rotation_quaternion().slerp(Quaternion(ba.get_rotation_quaternion() * (_r[13 + i] - _r[12 + i]).normalized(), Vector3(ba.z.x, 0, ba.z.z).normalized()) * ba.get_rotation_quaternion(), .8))

# ================================================================ Fuer andere
func maul(st := 1.0) -> void: _maul_z = maxf(_maul_z, st)
func kopf_welt() -> Transform3D: return global_transform * (_g[5] * Transform3D(Basis(), Vector3.ZERO)) if bereit() else global_transform * Transform3D(Basis(), Vector3(0, .6, -.2))
func knochen_welt(n: String, p := Vector3.INF) -> Vector3:      ## Punkt p (Ruhelage) mitgenommen vom Knochen n, in der Welt
	var i := _idx(n); return global_transform * (_g[i] * ((p if p.is_finite() else _r[i]) - _r[i]))
func neu() -> void: _erste = true       ## umgesetzt: Pfoten neu hinstellen
func oese_welt() -> Vector3: return knochen_welt("hals1", _d.oese).lerp(knochen_welt("hals2", _d.oese), .5)
func pfote(i: int) -> Vector3: return _be[i].ort if _be[i].fest else global_transform * _be[i].ml_jetzt
func am_boden(i: int) -> bool: return _be[i].fest
