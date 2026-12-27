extends Node3D
## EINE PERSON fuer die Freunde: dieselbe Figur wie der Spieler (bike/rider.gd) mit demselben Gang (bike/zufuss_gang.gd). Kommt aus freunde.gd figur(name, farben, eltern).
##   farben: {jacke, hose, helm, helm2, handschuhe "#rrggbb", helm_art "integral"|"jet"|"ohne", haut, haare (figur_daten.gd), art "fahrer" (Modell), werk = true (kann knien, bike/werk_gang.gd)}
##   stelle(ort, gier) hinstellen · geh(ziel, m/s) geht hin, danach Signal angekommen · steh() · dreh(gier) · schau(ort) / schau_weg() Kopf dorthin
##   geste("winken"|"jubel"|"daumen"|"schimpfen"|"lachen"|"angst"|"zeigen"|"stirn", ort) Arme dazu (ort nur bei zeigen). Haende, die g.greif schon hat, bleiben dran · rede(sek) Mund bewegt sich · takt(dt) jedes Bild rufen
##   r = die Figur (rider.gd), g = der Gang: g.greif, g.beuge, g.hocke, g.bild_vor wie in bike/zufuss_gang.gd. gier 0 = nach Norden (-z), wie das Moped
signal angekommen
const Gang := preload("res://scripts/bike/zufuss_gang.gd")
const Werk := preload("res://scripts/bike/werk_gang.gd")
var r: Node3D; var g: RefCounted; var ziel := Vector3.INF; var tempo := 1.35; var gier := 0.0
var _v := 0.0; var _schau := Vector3.INF; var _dreh_ziel := NAN; var _q: PhysicsRayQueryParameters3D
func bauen(farben: Dictionary) -> void:
	r = (load("res://scripts/bike/rider.gd") as GDScript).new(); r.eigener = false; add_child(r); r.setup(str(farben.get("art", "fahrer")), null); r.eigener = false; r.aussehen(farben)
	g = Werk.new() if farben.get("werk", false) else Gang.new()
	if farben.get("werk", false): g.hoehe = func(p: Vector3) -> float: return boden(p)
	stelle(global_position, 0.0)
## Statt bauen(): eine Figur nehmen, die es schon gibt (Fahrer eines Mopeds). gang = eigener Gang oder null
func nimm(rider: Node3D, gang: RefCounted = null) -> void:
	r = rider; g = gang if gang else Gang.new(); if "hoehe" in g: g.hoehe = func(p: Vector3) -> float: return boden(p)
func boden(p: Vector3) -> float:
	if not is_inside_tree(): return p.y
	if _q == null: _q = PhysicsRayQueryParameters3D.new(); _q.collision_mask = 3
	_q.from = p + Vector3.UP * .8; _q.to = p - Vector3.UP * 1.6; var t := get_world_3d().direct_space_state.intersect_ray(_q); return t.position.y if not t.is_empty() else (load("res://scripts/jobs/strecke.gd") as GDScript).hoehe(Vector2(p.x, p.z))
func stelle(o: Vector3, gi: float) -> void:
	gier = gi; ziel = Vector3.INF; _v = 0.0; _dreh_ziel = NAN; global_position = o; if r == null or r.skel == null: return
	if r.get("gang") != g: r.global_transform = Transform3D(Basis(Vector3.UP, gi), o); g.an(r, o, gi)
	g.setze(o, gi); g.ort = o; g.gier = gi
func geh(z: Vector3, v := 1.35) -> void: ziel = z; tempo = v; _dreh_ziel = NAN
func steh() -> void: ziel = Vector3.INF
func dreh(gi: float) -> void: _dreh_ziel = gi
func schau(o: Vector3) -> void: _schau = o
func schau_weg() -> void: _schau = Vector3.INF
const GESTEN := {winken = 2.8, jubel = 2.2, daumen = 1.9, schimpfen = 2.6, lachen = 2.4, angst = 1.8, zeigen = 2.4, stirn = 2.0}
var _ge := ""; var _ge_t := 0.0; var _ge_o := Vector3.INF; var _ge_s := {}
func geste(n: String, o := Vector3.INF) -> void: if GESTEN.has(n): _ge = n; _ge_t = 0.0; _ge_o = o
func gestikuliert() -> bool: return _ge != ""
## Handziele im Figurraum: [Ort, Finger wohin, Handflaeche wohin, Fingerhaltung, Ellenbogen]. g.greif gehoert wem anders? Dann diese Hand in Ruhe lassen
func _gesten(dt: float) -> void:
	if _ge == "": return
	_ge_t += dt; var t := _ge_t; var d: float = GESTEN[_ge]; var k := smoothstep(0.0, .38, t) * (1.0 - smoothstep(d - .45, d, t)); var h := {}
	match _ge:
		"winken": var w := sin(t * 10.5) * smoothstep(.2, .5, t); h.r = [Vector3(.40 + .085 * w, 1.70, -.15), Vector3(.10 + .42 * w, 1, -.05), Vector3(0, .05, -1), "offen", Vector3(.75, -.75, .15)]
		"jubel": for s: float in [-1.0, 1.0]: h["l" if s < 0.0 else "r"] = [Vector3(s * .27, 1.80 + .045 * sin(t * 11.0), -.10), Vector3(s * .10, 1, -.05), Vector3(-s * .3, 0, -1), "faust", Vector3(s * .8, -.6, -.1)]
		"daumen": h.r = [Vector3(.20, 1.22 + .02 * sin(t * 8.0), -.40), Vector3(-.30, .10, -.95), Vector3(-1, 0, .2), "daumen", Vector3(.5, -.8, .3)]
		"schimpfen": for s: float in [-1.0, 1.0]: h["l" if s < 0.0 else "r"] = [Vector3(s * (.27 + .03 * sin(t * 7.0)), 1.13 + .055 * sin(t * 9.0 + s), -.33), Vector3(s * .35, .15, -1), Vector3(-s * .15, 1, .1), "offen", Vector3(s * .5, -.8, .3)]
		"lachen": h.l = [Vector3(-.02, 1.06, -.185), Vector3(1, .1, -.1), Vector3(0, 0, 1), "locker", Vector3(-.8, -.5, .1)]; g.beuge = maxf(g.beuge, .16 * k * (1.0 + .5 * sin(t * 13.0)))
		"angst": for s: float in [-1.0, 1.0]: h["l" if s < 0.0 else "r"] = [Vector3(s * .19, 1.46, -.30), Vector3(-s * .2, 1, -.1), Vector3(0, 0, -1), "offen", Vector3(s * .5, -.8, .2)]
		"stirn": h.r = [Vector3(.035 + .06 * smoothstep(.6, 1.2, t), 1.665, -.135), Vector3(-1, .15, .15), Vector3(0, 0, 1), "offen", Vector3(.85, -.3, -.4)]
		"zeigen": var z: Vector3 = (g.lage().affine_inverse() * _ge_o - Vector3(.18, 1.40, 0)).normalized() if _ge_o != Vector3.INF else Vector3(.2, 0, -1); h.r = [Vector3(.18, 1.40, 0) + z * .52, z, Vector3(0, -1, 0), "zeigen", Vector3(.6, -.8, .2)]
	var x: Transform3D = g.lage(); if _ge == "lachen" and t >= d: g.beuge = 0.0
	for s: String in ["l", "r"]:
		var meins: bool = _ge_s.has(s)
		if meins and (t >= d or not h.has(s)): g.greif.erase(s); _ge_s.erase(s)
		if t >= d or not h.has(s) or g.greif.has(s) and not meins and float(g.greif[s].get("k", 0.0)) > .02: continue
		var q: Array = h[s]; _ge_s[s] = minf(1.0, float(_ge_s.get(s, 0.0)) + dt * 3.0); var kh := minf(k, smoothstep(0.0, 1.0, _ge_s[s])); g.greif[s] = {x = Werk.griff(s, x * (q[0] as Vector3), x.basis * (q[1] as Vector3), x.basis * (q[2] as Vector3)), k = kh, f = q[3], pol = q[4]}
	if t >= d: _ge = ""
func rede(sek: float) -> void: if r: r.set("_sag", maxf(sek * .8, .6))
func geht() -> bool: return ziel != Vector3.INF or _v > .05
## Ein, zwei kleine Schritte zur Seite, ohne sich umzudrehen (bis etwa 50 cm). Die Fuesse setzt der Gang selbst nach
func ruecke(z: Vector3, sek := .8) -> void: ziel = Vector3.INF; _rueck = [global_position, z, 0.0, maxf(sek, .1)]
func rueckt() -> bool: return not _rueck.is_empty()
var _rueck := []
func takt(dt: float) -> void:
	if r == null or r.skel == null or not is_inside_tree(): return
	var p := global_position; var soll := 0.0
	if ziel != Vector3.INF:
		var d := Vector2(ziel.x - p.x, ziel.z - p.z); var w := d.length()
		if w < .06: ziel = Vector3.INF; angekommen.emit()
		else:
			var gz := atan2(-d.x, -d.y); var ab := absf(wrapf(gz - gier, -PI, PI)); gier = rotate_toward(gier, gz, dt * (3.2 + 4.0 * smoothstep(0.0, .8, _v))); soll = minf(tempo, sqrt(2.0 * 2.2 * w) + .12) * (1.0 - smoothstep(.5, 1.3, ab)); if w < .5: soll = minf(soll, w * 2.4 + .1)
	elif not is_nan(_dreh_ziel): var ab := wrapf(_dreh_ziel - gier, -PI, PI); gier = lerp_angle(gier, _dreh_ziel, 1.0 - exp(-dt * 4.0)) if absf(ab) < .5 else rotate_toward(gier, _dreh_ziel, dt * 2.6)
	if not _rueck.is_empty(): _rueck[2] += dt; p = (_rueck[0] as Vector3).lerp(_rueck[1], smoothstep(0.0, 1.0, _rueck[2] / _rueck[3])); if _rueck[2] >= _rueck[3]: _rueck.clear()
	_v = move_toward(_v, soll, dt * 3.2); if _v > .01: var weg := Basis(Vector3.UP, gier) * Vector3.FORWARD * _v * dt; if ziel != Vector3.INF: weg = Vector3(ziel.x - p.x, 0, ziel.z - p.z).limit_length(_v * dt); p += weg
	p.y = lerpf(p.y, boden(p), 1.0 - exp(-dt * 14.0)); global_position = p; g.ort = p; g.gier = gier; g.v = _v
	var b := Vector2.ZERO; if _schau != Vector3.INF: var l := (Transform3D(Basis(Vector3.UP, gier), p + Vector3.UP * 1.55)).affine_inverse() * _schau; b = Vector2(clampf(atan2(l.x, -l.z), -1.15, 1.15), clampf(atan2(l.y, Vector2(l.x, l.z).length()), -.6, .5)); if absf(atan2(l.x, -l.z)) > 2.2: b = Vector2.ZERO
	_gesten(dt); g.blick = b; g.bild(dt)
