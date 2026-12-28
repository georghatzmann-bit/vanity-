extends Node3D
## PARKENDE AUTOS an den im Luftbild erkannten Stellen (Hoefe, Strassenrand, Parkbuchten, Lkw-Plaetze). Daten: baked/leben/parkend.bin
## Fern und mittel gesammelt gezeichnet (MultiMesh), unter 28 m als echte Fahrzeuge mit Raedern. Nur nahe am Moped gibt es Koerper (Ebene 4).
## Wer eins anrempelt, loest die Alarmanlage aus. Buchten sind nachts leerer als am Tag.
const Kat := preload("res://scripts/life/auto_katalog.gd")
const Fz := preload("res://scripts/life/fahrzeug.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const ARTEN := ["klein", "kompakt", "kombi", "suv", "limo", "transporter", "oldie", "zugmaschine", "auflieger", "anhaenger", "traktor"]
const R_NAH := 28.0
const R_MITTE := 105.0
const R_FERN := 430.0
const R_KOERPER := 22.0
const Himmel := preload("res://scripts/world/sky.gd")
const KARG := [[17.0, 45.0, 240.0], [14.0, 36.0, 190.0], [12.0, 28.0, 150.0], [10.0, 20.0, 110.0]]          ## "niedrig" je Sparschritt der Automatik (sky.gd karg()): nah, mittel, fern
var _r := [R_NAH, R_MITTE, R_FERN]; var _preset := ""
const JE_BILD := 260                           ## so viele Wagen werden pro Bild neu einsortiert
var leben: Node = null
var n := 0
var ort: PackedVector3Array = []; var gier: PackedFloat32Array = []; var typ: PackedByteArray = []; var platz: PackedByteArray = []; var da: PackedByteArray = []; var bereit: PackedByteArray = []
var alarm := {}                                ## Nr -> Restzeit
var _werte: Array[PackedFloat32Array] = []; var _mm: Array = []; var _slot: PackedInt32Array = []; var _stuf: PackedByteArray = []; var _frei: Array = []; var _warte := {}; var _nl_neu: PackedInt32Array = []; var _holen: PackedInt32Array = []; var _i := -1; var _pos := Vector3.ZERO; var _alt := Vector3(1e6, 0, 0); var _nah := {}; var _nahliste: PackedInt32Array = []; var _pool := {}; var _koerper := {}; var _stunde := 15.0; var _mal := 1.0; var _hup := 0.0; var _wackel := {}; var _erst := true

func setup(l: Node) -> void:
	add_to_group("spart"); grafik(str(Game.settings.get("preset", "hoch"))); leben = l; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; var pf := "res://baked/leben/parkend.bin"
	if not FileAccess.file_exists(pf): return
	var f := FileAccess.get_file_as_bytes(pf).to_float32_array(); n = f.size() / 5; ort.resize(n); gier.resize(n); typ.resize(n); platz.resize(n); da.resize(n); bereit.resize(n); _werte.resize(n); _slot.resize(n); _slot.fill(-1); _stuf.resize(n)
	for i in n: ort[i] = Vector3(f[i * 5], 0, f[i * 5 + 1]); gier[i] = f[i * 5 + 2]; typ[i] = int(f[i * 5 + 3]); platz[i] = int(f[i * 5 + 4]); da[i] = 1 if _belegt(i) else 0
	var viele := {}; for i in n: viele[typ[i]] = int(viele.get(typ[i], 0)) + 1
	for a: String in ARTEN:
		var m := Kat.viele(a); var e := []; _frei.append([PackedInt32Array(), PackedInt32Array()])
		for k: String in ["k1", "k2"]:
			if not m.has(k) or not leben.bilder: e.append(null); continue
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = m[k]; mm.custom_aabb = AABB(Vector3(-2500, -200, -2500), Vector3(5000, 900, 5000)); mm.instance_count = maxi(1, int(viele.get(_mm.size(), 0))); mm.visible_instance_count = 0
			var q := MultiMeshInstance3D.new(); q.multimesh = mm; q.name = a + "_" + k; q.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; q.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC; q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if k == "k1" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(q); e.append(mm)
		_mm.append(e)

func _zufall(i: int, k: int) -> float: return fposmod(sin(float(i) * 12.9898 + k * 78.233) * 43758.5453, 1.0)
func _belegt(i: int) -> bool:
	var z := _zufall(i, 3)
	match platz[i]:
		2: return z < (.22 if _stunde < 6.5 or _stunde > 22.5 else (.80 if _stunde > 10.0 and _stunde < 20.0 else .55))
		3: return z < (.95 if _stunde < 6.0 or _stunde > 19.0 else .7)
	return z < (.62 if _stunde > 8.0 and _stunde < 17.0 else .92)
func zeit(h: float, _nacht: bool) -> void:
	if absf(h - _stunde) < .5: return
	_stunde = h
	for i in n: if ort[i].distance_squared_to(_pos) > 32000.0 or _erst: da[i] = 1 if _belegt(i) else 0
func grafik(p: String) -> void:
	var alt := _r; _preset = p; _r = KARG[clampi(Himmel.karg(), 0, KARG.size() - 1)] if p == "niedrig" else [R_NAH, R_MITTE, R_FERN]
	if _r != alt: _alt = Vector3(1e6, 0, 0)          # alle neu einsortieren
func sparen() -> void: if _preset == "niedrig": grafik(_preset)

## Lage auf dem Boden (einmal je Wagen, erst wenn er in Sicht kommt)
func _aufstellen(i: int) -> void:
	var b: Node = leben.netz.boden; var p := ort[i]; var h := Vector3(-sin(gier[i]), 0, -cos(gier[i])); var r := Vector3(-h.z, 0, h.x)
	if b:
		var v: float = b.ground_y(p.x + h.x * 1.3, p.z + h.z * 1.3); var z: float = b.ground_y(p.x - h.x * 1.3, p.z - h.z * 1.3); var re: float = b.ground_y(p.x + r.x * .75, p.z + r.z * .75); var li: float = b.ground_y(p.x - r.x * .75, p.z - r.z * .75)
		p.y = (v + z) * .5; h.y = clampf((v - z) / 2.6, -.25, .25); r.y = clampf((re - li) / 1.5, -.18, .18)
	ort[i] = p; h = h.normalized(); r = (r - h * r.dot(h)).normalized(); var u := r.cross(h); var a: String = ARTEN[typ[i]]; var zf := int(_zufall(i, 1) * 65535.0)
	_werte[i] = PackedFloat32Array([r.x, u.x, -h.x, p.x, r.y, u.y, -h.y, p.y, r.z, u.z, -h.z, p.z, Kat.farbe(a, zf), int(_zufall(i, 2) * 89.99), 0.0, _zufall(i, 5)]); bereit[i] = 1
func lage(i: int) -> Transform3D:
	var w := _werte[i]; return Transform3D(Basis(Vector3(w[0], w[4], w[8]), Vector3(w[1], w[5], w[9]), Vector3(w[2], w[6], w[10])), ort[i])

## Jeder Wagen behaelt im Sammelbild seinen festen Platz, solange er seine Stufe behaelt (0 weg, 1 mittel, 2 fern, 3 nah = eigener Knoten). Frueher wurde alle 3 m alles neu
## durchnummeriert: dann hielten FSR und Bewegungsunschaerfe Nachbarn fuer denselben Wagen in Bewegung und verwischten ganze Reihen.
func stream(cam: Vector3) -> void:
	if n == 0: return
	if not _warte.is_empty(): for i: int in _warte.keys(): _weiter(i)
	if cam.distance_squared_to(_alt) > 6400.0: _erst = true; _i = -1; _holen.clear()
	if not _holen.is_empty(): _nah_zeigen(_holen[-1]); _holen.remove_at(_holen.size() - 1)       # neue nahe Wagen einzeln, einer je Bild
	if _i < 0:
		if cam.distance_squared_to(_alt) < 9.0: return
		_i = 0; _pos = cam; _alt = cam; _nl_neu.clear()
	var bis := n if _erst else mini(n, _i + JE_BILD); var stellen := 100000 if _erst else 24; var rf := float(_r[2]) * _mal; var rn: float = _r[0]; var rm: float = _r[1]; var bild: bool = leben.bilder
	while _i < bis:
		var i := _i; _i += 1; var s := 0
		if da[i] != 0:
			var dx := ort[i].x - _pos.x; var dz := ort[i].z - _pos.z; var d := dx * dx + dz * dz; var st := _stuf[i]
			if d < (rf + (8.0 if st else 0.0)) * (rf + (8.0 if st else 0.0)):
				if bereit[i] == 0:
					_aufstellen(i); stellen -= 1
					if stellen <= 0: bis = _i
				s = 3 if d < pow(rn + (4.0 if st == 3 else 0.0), 2.0) else (1 if d < pow(rm + (5.0 if st == 1 else 0.0), 2.0) else 2)
		if s == 3: _nl_neu.append(i)
		if s == _stuf[i] or not bild: continue
		if s == 3:
			if _erst or _stuf[i] == 0: _nah_zeigen(i)
			elif not i in _holen: _holen.append(i)
		else: _stelle(i, s)
	if _i < n: return
	_i = -1; _erst = false; _nahliste = _nl_neu.duplicate()

func _nah_zeigen(i: int) -> void:
	if _stuf[i] == 3 or da[i] == 0 or not _erst and ort[i].distance_squared_to(_alt) > 3600.0: return
	_stelle(i, 3); _nah_holen(i)
## Wagen i auf Stufe s bringen. Der neue Platz wird zuerst unsichtbar an die richtige Stelle gesetzt, ein Bild spaeter gezeigt, noch ein Bild spaeter wird der alte leer:
## so gibt es weder eine Luecke noch eine falsche Bewegung im Bild.
func _stelle(i: int, s: int) -> void:
	if _warte.has(i): _weiter(i); if _warte.has(i): _weiter(i)
	var a := int(typ[i]); var st := _stuf[i]
	if s == 2 and _mm[a][1] == null: s = 1
	if st == s: return
	var weg: Array = []
	if st == 1 or st == 2: weg = [st - 1, _slot[i]]
	elif st == 3 and _nah.has(i): weg = [2, _nah[i]]; _nah.erase(i)
	_stuf[i] = s; _slot[i] = -1
	if s == 1 or s == 2:
		var mm: MultiMesh = _mm[a][s - 1]
		if mm:
			var fr: PackedInt32Array = _frei[a][s - 1]; var k := mm.visible_instance_count
			if fr.is_empty(): mm.visible_instance_count = k + 1
			else: k = fr[-1]; fr.remove_at(fr.size() - 1); _frei[a][s - 1] = fr
			var w := _werte[i]; _slot[i] = k; mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * .001), ort[i])); mm.set_instance_custom_data(k, Color(w[12], w[13], w[14], w[15]))
	_warte[i] = [0, weg]
	if _erst: _weiter(i); _weiter(i)
func _weiter(i: int) -> void:
	var e: Array = _warte[i]; var a := int(typ[i]); e[0] += 1
	if e[0] == 1:
		if _slot[i] >= 0: _mm[a][_stuf[i] - 1].set_instance_transform(_slot[i], lage(i))
		return
	_warte.erase(i); var alt: Array = e[1]
	if alt.is_empty(): return
	if alt[0] == 2: alt[1].visible = false; _pool[alt[1].art].append(alt[1]); return
	var mm: MultiMesh = _mm[a][alt[0]]; var nr: int = alt[1]; mm.set_instance_transform(nr, Transform3D(Basis.from_scale(Vector3.ONE * .001), ort[i])); var fr: PackedInt32Array = _frei[a][alt[0]]; fr.append(nr); _frei[a][alt[0]] = fr

func _nah_holen(i: int) -> void:
	var a: String = ARTEN[typ[i]]; var f: Node3D
	if not _pool.has(a): _pool[a] = []
	if _pool[a].is_empty(): f = Fz.new(); f.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(f); f.setup(a, 3, 0, .3, false, true); f.bits = 0
	else: f = _pool[a].pop_back(); f.visible = true
	var w := _werte[i]; f.transform = lage(i); f.umfaerben(int(w[12]), int(w[13]), w[15]); f.bits = 12 if alarm.has(i) else 0; f.koerper.transform = Transform3D(); f.rollen(0.0, (_zufall(i, 7) - .5) * .5 if platz[i] < 3 else 0.0); f.versetzt(); _nah[i] = f

var _gehupt := {}                       ## geparkter Wagen -> so oft hat seine Alarmanlage schon gehupt
func _process(dt: float) -> void:
	_hup -= dt; var hup := _hup <= 0.0
	if hup: _hup = .75
	for i: int in alarm.keys():
		alarm[i] -= dt
		if alarm[i] <= 0.0:
			alarm.erase(i); _gehupt.erase(i)
			if _nah.has(i): _nah[i].bits = 0
		elif hup and platz[i] < 3 and int(_gehupt.get(i, 0)) < 3: _gehupt[i] = int(_gehupt.get(i, 0)) + 1; Sfx.go("auto_hupe", ort[i] + Vector3.UP, -3.0, 1.06)   # dreimal, danach blinkt er nur noch
	for i: int in _wackel.keys():                                                              # Ruck in der Federung
		var w: Array = _wackel[i]; w[1] += (-w[0] * 70.0 - w[1] * 4.5) * dt; w[0] += w[1] * dt; w[3] += (-w[2] * 70.0 - w[3] * 4.5) * dt; w[2] += w[3] * dt
		if _nah.has(i): _nah[i].koerper.transform = Transform3D(Basis(Vector3.RIGHT, w[0]) * Basis(Vector3.BACK, w[2]), Vector3.ZERO)
		if absf(w[0]) + absf(w[1]) + absf(w[2]) + absf(w[3]) < .002: _wackel.erase(i)

var _kt := 0.0
func _physics_process(dt: float) -> void:
	var sp: Dictionary = leben.verkehr.spieler if leben.verkehr else {}
	if sp.is_empty(): return
	var p: Vector2 = sp.p; _kt -= dt
	if _kt <= 0.0: _kt = .1; _koerper_pflegen(p)
	_rempeln(sp, p)
## Ein Schuss aus dem offenen Rohr (Ninja) gleich daneben: Bei einem geparkten Auto geht die Alarmanlage an, hoechstens alle 12 s eine
var _schreck := 0
func erschrecken(wo: Vector3, staerke: float) -> void:
	if Time.get_ticks_msec() < _schreck or alarm.size() > 1: return
	var best := -1; var bd := 9.0 * staerke
	for i: int in _nahliste:
		if alarm.has(i) or bereit[i] == 0 or da[i] == 0: continue
		var d := ort[i].distance_to(wo); if d < bd: bd = d; best = i
	if best < 0: return
	_schreck = Time.get_ticks_msec() + 12000; alarm[best] = 6.0; _hup = 0.0
	if _nah.has(best): _nah[best].bits = 12
func _koerper_pflegen(p: Vector2) -> void:
	for i: int in _koerper.keys():
		if Vector2(ort[i].x, ort[i].z).distance_to(p) > R_KOERPER + 5.0 or da[i] == 0: var b: Node = _koerper[i]; leben.verkehr.kasten_zurueck(ARTEN[typ[i]], b); _koerper.erase(i)
	for i in _nahliste:
		if _koerper.has(i) or bereit[i] == 0 or Vector2(ort[i].x, ort[i].z).distance_to(p) > R_KOERPER: continue
		var b: AnimatableBody3D = leben.verkehr.kasten(ARTEN[typ[i]]); b.global_transform = lage(i); b.reset_physics_interpolation(); b.set_meta("velocity", Vector3.ZERO); b.set_meta("parkend", i); _koerper[i] = b
func _rempeln(sp: Dictionary, p: Vector2) -> void:
	for i: int in _koerper:
		var e := p - Vector2(ort[i].x, ort[i].z)
		if e.length_squared() > 60.0 or alarm.has(i) or absf(float(sp.y) - ort[i].y) > 1.6: continue
		var inf := Kat.info(ARTEN[typ[i]]); var h := Vector2(-sin(gier[i]), -cos(gier[i])); var vor := e.dot(h); var quer := e.dot(Vector2(-h.y, h.x)); var hb: float = inf.B * .5
		if vor > inf.bug + .45 or vor < -inf.heck - .45 or absf(quer) > hb + .36: continue
		var no := Vector2(-h.y, h.x) * signf(quer) if absf(quer) / hb > absf(vor) / (inf.bug + inf.heck) * 2.0 else h * signf(vor); var st := -(sp.v as Vector2).dot(no)
		if st < 1.8: continue
		alarm[i] = clampf(5.0 + st, 6.0, 14.0); _wackel[i] = [0.0, no.dot(h) * st * -.05, 0.0, no.dot(Vector2(-h.y, h.x)) * st * -.07]; _hup = 0.0
		if _nah.has(i): _nah[i].bits = 12
		leben.rempler(st, ort[i])
