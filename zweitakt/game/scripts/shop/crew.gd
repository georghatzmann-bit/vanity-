extends "res://scripts/life/police_beamter.gd"
## Werkstatt-Leute der Spätschicht (Toni, Jessi, Olaf; erfundene, erwachsene Figuren aus blender/figuren_crew.py).
## Gang und Grundhaltung kommen vom Streifenbeamten, Skelett und Gesicht aus rider.gd; hier: Arbeiten am Moped, Werkbank, Regal, Sitzen, Winken, Wege um die Bühne.
##   beginne(id, spaetschicht)          Modell laden, an den ersten Platz stellen
##   arbeite(slot, sekunden)            hingehen, schrauben, Daumen hoch, zurück; Signal fertig() kommt immer (auch bei Abbruch)
##   arbeitet() -> bool · gruss() · redet(sek) · platz_machen(an) · weg_frei() -> bool
signal fertig
const K := {                                              ## Platz (x, z im Raum), Blickpunkt, Tätigkeit, Arbeitspunkt
	toni = [[Vector2(-5.88, -5.62), Vector2(-7, -5.62), "schrauben", Vector3(-6.40, .985, -5.62)], [Vector2(-2.74, -3.95), Vector2(-3.35, -3.95), "schrauben", Vector3(-3.22, .92, -3.95)], [Vector2(5.44, -2.26), Vector2(5.44, -4), "sitzen", Vector3.ZERO]],
	jessi = [[Vector2(-5.86, -9.45), Vector2(-7, -9.45), "suchen", Vector3(-6.62, 1.22, -9.45)], [Vector2(-5.88, -7.25), Vector2(-7, -7.25), "schrauben", Vector3(-6.40, .985, -7.25)], [Vector2(4.35, -5.0), Vector2(5.55, -5.0), "stehen", Vector3.ZERO]],
	olaf = [[Vector2(3.74, -2.58), Vector2(4.40, -3.55), "sitzen", Vector3.ZERO], [Vector2(-5.88, -4.15), Vector2(-7, -4.15), "schrauben", Vector3(-6.40, .985, -4.15)], [Vector2(4.40, -6.1), Vector2(5.55, -6.1), "stehen", Vector3.ZERO]]}
const HAAR := {toni = [Color(.045, .032, .024), Color(.10, .075, .058)], jessi = [Color(.030, .020, .015), Color(.085, .058, .042)], olaf = [Color(.36, .35, .335), Color(.60, .585, .56)]}
const BRAUE := {toni = Color(.050, .036, .028), jessi = Color(.035, .025, .02), olaf = Color(.62, .595, .56)}
const RUHE := {h = Vector3(0, .004, .010), n = 0.0, bn = -.03, roll = 0.0, yaw = 0.0, l = Vector3(-.105, 0, -.03), r = Vector3(.105, 0, -.03)}
class Boden extends RefCounted:
	var y := -50.0
	func _y(_x: float, _z: float) -> float: return y

var id := ""; var s: Node3D
var _arbeitet := false; var _halt_an := false; var _zeit := 0.0; var _phase := ""; var _stat := 0; var _ist := {}; var _eigen := false; var _punkt := Vector3.ZERO; var _reich := 0.0; var _wartet := 0.0; var _ph_r := 0.0; var _zug := false; var _blick_t := 0.0; var _schaut_spieler := false; var _sek := 4.0; var _slot := ""
var _ratsche: Node3D; var _becher: Node3D
static var _netz: AStarGrid2D; static var _netz_x := -28          ## bis zu dieser Spalte gelesen

func beginne(wer: String, spaet: Node3D) -> void:
	id = wer; s = spaet; kind = "crew_" + wer; _laden()
	if skel == null: return
	_stehend = true; _sitz = 0.0; helm_art = "ohne"; var b := Boden.new(); b.y = get_parent().global_position.y; netz = b
	for q: String in ["l", "r"]: _hz[q] = {z = Vector3.ZERO, v = Vector3.DOWN, q = Vector3.BACK, p = Vector3.BACK, neu = true}
	_dinge_bauen(); _stat = 0; _hinstellen(0)

func helm(_a: String) -> void: pass
func _aussehen_lesen() -> void: pass
func _gesagt(wer: String, _t2: String, sek: float) -> void: if wer.to_lower() == id: _sag = maxf(sek * .8, .6)
func _mat(n: String) -> Material:
	if n == "schuerze":
		var q := super("schuhe") as ShaderMaterial; var o := ORT + "tex/" + kind + "_schuerze_"
		for k: Array in [["tex_a", "a.jpg"], ["tex_n", "n.jpg"], ["tex_ns", "n.jpg"], ["tex_m", "m.png"]]: q.set_shader_parameter(k[0], load(o + k[1]))
		q.set_shader_parameter("kachel", Vector2(3.2, 3.2)); q.set_shader_parameter("lack", .10); q.set_shader_parameter("glanz", .45); return q
	var m := super(n)
	if m is ShaderMaterial:
		match n:
			"jacke", "hose": for k: Array in [["tex_f", load(ORT + "tex/detail_denim.png")], ["kachel", Vector2(7.5, 7.5)], ["fein", .7], ["fein_farbe", .55], ["glanz", .18], ["flaum", .16], ["lack", 0.0]]: m.set_shader_parameter(k[0], k[1])
			"haar": m.set_shader_parameter("wurzel", HAAR[id][0]); m.set_shader_parameter("spitze", HAAR[id][1]); m.set_shader_parameter("kurz", 1.0)
			"handschuhe": if id == "jessi": m.set_shader_parameter("fein", .12); m.set_shader_parameter("fein_farbe", .1); m.set_shader_parameter("lack", .25)
	elif m is StandardMaterial3D:
		match n:
			"brauen": m.albedo_color = BRAUE[id]
			"glas": m.albedo_color = Color(.90, .95, 1.0, .10); m.roughness = .02
	return m

func _dinge_bauen() -> void:
	var st := func(c: Color, me: float, ra: float) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.albedo_color = c; m.metallic = me; m.roughness = ra; return m
	var chrom: Material = st.call(Color(.72, .73, .75), 1.0, .20); var gummi: Material = st.call(Color(.45, .10, .02) if id != "jessi" else Color(.02, .10, .14), 0.0, .55)
	var teil := func(p: Node3D, r0: float, r1: float, h: float, o: Vector3, dreh: Vector3, m: Material) -> void: var c := CylinderMesh.new(); c.bottom_radius = r0; c.top_radius = r1; c.height = h; c.radial_segments = 20; c.rings = 1; var mi := MeshInstance3D.new(); mi.mesh = c; mi.material_override = m; mi.position = o; mi.rotation = dreh; p.add_child(mi)
	_ratsche = Node3D.new(); skel.add_child(_ratsche); _ratsche.visible = false        # x = Griffrichtung, z = zum Schrauber hin
	teil.call(_ratsche, .0165, .0165, .024, Vector3.ZERO, Vector3(PI * .5, 0, 0), chrom); teil.call(_ratsche, .0125, .0125, .034, Vector3(0, 0, -.028), Vector3(PI * .5, 0, 0), chrom); teil.call(_ratsche, .0055, .0060, .10, Vector3(.060, 0, 0), Vector3(0, 0, PI * .5), chrom); teil.call(_ratsche, .0125, .0105, .115, Vector3(.160, 0, 0), Vector3(0, 0, PI * .5), gummi)
	_becher = Node3D.new(); skel.add_child(_becher); _becher.visible = false; teil.call(_becher, .031, .042, .115, Vector3.ZERO, Vector3.ZERO, st.call(Color(.86, .83, .76), 0.0, .7)); teil.call(_becher, .0362, .0402, .042, Vector3(0, .012, 0), Vector3.ZERO, st.call(Color(.62, .13, .02), 0.0, .7)); teil.call(_becher, .0435, .0435, .007, Vector3(0, .059, 0), Vector3.ZERO, st.call(Color(.10, .10, .11), 0.0, .4)); teil.call(_becher, .0032, .0032, .10, Vector3(.012, .10, 0), Vector3(0, 0, -.14), st.call(Color(.75, .72, .66), 0.0, .5))

# ================================================================ Wege im Raum (gemeinsames Netz, einmal aus der Kollision gelesen)
func _w(p: Vector2) -> Vector2: var q := (get_parent() as Node3D).global_transform * Vector3(p.x, 0, p.y); return Vector2(q.x, q.z)
func _r(p: Vector2) -> Vector2: var q := (get_parent() as Node3D).global_transform.affine_inverse() * Vector3(p.x, netz.y, p.y); return Vector2(q.x, q.z)
func _netz_bauen(bis := 28) -> void:          ## in Häppchen aufrufbar (spaetschicht.gd)
	if _netz == null: _netz = AStarGrid2D.new(); _netz.region = Rect2i(-28, -49, 56, 43); _netz.cell_size = Vector2(.25, .25); _netz.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES; _netz.update()
	var sp := get_world_3d().direct_space_state; var q := PhysicsShapeQueryParameters3D.new(); var z := CylinderShape3D.new(); z.radius = .27; z.height = 1.2; q.shape = z; q.collision_mask = 2; var g := (get_parent() as Node3D).global_transform
	for x in range(_netz_x, bis):
		_netz_x = x + 1
		for y in range(-49, -6):
			var p := Vector2(x, y) * .25; q.transform = g * Transform3D(Basis(), Vector3(p.x, .85, p.y)); var zu := p.distance_to(Vector2(0, -6.3)) < 1.32 or not sp.intersect_shape(q, 1).is_empty(); _netz.set_point_solid(Vector2i(x, y), zu)
			if not zu and absf(p.x) < 1.0 and p.y > -5.2: _netz.set_point_weight_scale(Vector2i(x, y), 3.0)
			if p.distance_to(Vector2(-2.2, -4.6)) < .55: _netz.set_point_weight_scale(Vector2i(x, y), 8.0)      # dort steht der Fahrer
func _zelle(p: Vector2) -> Vector2i:
	var c := Vector2i((p / .25).round()); c = c.clamp(Vector2i(-27, -48), Vector2i(27, -7)); if not _netz.is_point_solid(c): return c
	var b := c; var bd := INF
	for x in range(-7, 8): for y in range(-7, 8):
		var q := c + Vector2i(x, y); if _netz.region.has_point(q) and not _netz.is_point_solid(q): var d := (Vector2(q) * .25).distance_to(p); if d < bd: bd = d; b = q
	return b
func _geh(ziel: Vector2, blick: Vector2) -> void:
	if _netz_x < 28: _netz_bauen()
	var a := _r(ort()); var P := _netz.get_point_path(_zelle(a), _zelle(ziel)); var o := PackedVector2Array(); var i := 0
	while i < P.size(): # Zickzack glätten: so weit wie möglich geradeaus
		o.append(_w(P[i])); var j := P.size() - 1
		while j > i + 1 and not _sicht(P[i], P[j]): j -= 1
		i = maxi(j, i + 1)
	if a.distance_to(ziel) < .5: o.clear()
	o.append(_w(ziel)); gehe(o, (_w(blick) - _w(ziel)).normalized())
func _sicht(a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / .10))
	for i in n + 1: if _netz.is_point_solid(Vector2i((a.lerp(b, float(i) / maxi(n, 1)) / .25).round())): return false
	return true
func _hinstellen(i: int) -> void: var st: Array = K[id][i]; _stat = i; stelle(_w(st[0]), _w(st[1]) - _w(st[0])); _an_platz()
func _an_platz() -> void: var st: Array = K[id][_stat]; _phase = "platz"; _zeit = randf_range(16.0, 34.0); _punkt = st[3]; _tu(st[2])
func _tu(m: String) -> void:
	if m in ["schrauben", "suchen", "sitzen"]: if not _eigen: _eigen = true; _ist = RUHE.duplicate(true)
	_reich = 0.0; tu(m)

# ================================================================ Aufträge
func arbeitet() -> bool: return _arbeitet
func platz_machen(an: bool) -> void:
	_halt_an = an; if not an: return
	if _arbeitet: _arbeitet = false; fertig.emit()
	if _phase != "platz" or not weg_frei(): _heim(0)
func weg_frei() -> bool: var p := _r(ort()); return not (absf(p.x) < .95 and p.y > -5.4) and p.distance_to(Vector2(0, -6.3)) > 1.5
func redet(sek: float) -> void: _sag = maxf(_sag, sek); _schaut_spieler = true; _blick_t = sek + .6
func gruss() -> void:
	_schaut_spieler = true; _blick_t = 5.0
	if _phase == "platz" and modus != "sitzen": _phase = "gruss"; _zeit = 3.4; tu("stehen"); _endblick = Vector2.ZERO
	get_tree().create_timer(randf_range(.2, 1.1)).timeout.connect(func() -> void: if is_inside_tree(): emote("winken" if id != "olaf" else "daumen"))
func arbeite(slot: String, sek: float) -> void:
	if skel == null: get_tree().create_timer(sek).timeout.connect(func() -> void: fertig.emit()); await fertig; return
	if _arbeitet: fertig.emit()
	_arbeitet = true; _sek = sek; _slot = slot; _schaut_spieler = false; var f := _fokus(slot); var P: Transform3D = s.platz(); var inv := (get_parent() as Node3D).global_transform.affine_inverse(); var hin := 1.0 if f.pos.z < .1 else -1.0                      # auf der anderen Seite steht die Kamera
	var seite := float(f.seite); var stand := inv * (P * Vector3(seite * .63, 0, (f.pos as Vector3).z + hin * .30)); var ziel := inv * (P * (f.pos as Vector3)); _punkt = ziel + (get_parent() as Node3D).global_transform.basis.inverse() * (P.basis * Vector3(seite * .07, 0, 0)); _phase = "hin"; _zeit = 12.0; _aufrichten(); _geh(Vector2(stand.x, stand.z), Vector2(ziel.x, ziel.z)); await fertig
func _fokus(slot: String) -> Dictionary:
	var v: Variant = Game.player.get("visual") if is_instance_valid(Game.player) else null; return v.fokus(slot) if v and v.has_method("fokus") else {pos = Vector3(0, .5, 0), dist = 1.0, seite = 1.0}
func _heim(i: int) -> void: _stat = i; var st: Array = K[id][i]; _phase = "heim"; _zeit = 14.0; _aufrichten(); _geh(st[0], st[1])
func _aufrichten() -> void: if modus in ["schrauben", "suchen", "sitzen"]: tu("stehen")
func _logik(dt: float) -> void:
	_zeit -= dt; _blick_t -= dt; if _blick_t <= 0.0: _schaut_spieler = not _schaut_spieler and modus in ["stehen", "sitzen"] or _phase == "platz" and not _schaut_spieler and randf() < .35; _blick_t = randf_range(2.0, 4.5)
	match _phase:
		"platz":
			if _zeit <= 0.0 and not _halt_an: # Platz wechseln
				var n := randi() % (K[id] as Array).size()
				if n == _stat: _zeit = randf_range(8.0, 20.0)
				else: _heim(n)
		"heim":
			if angekommen() and not _eigen: _an_platz()
			elif _zeit <= 0.0: _hinstellen(_stat)
		"hin":
			if angekommen() and not _eigen or _zeit <= 0.0:
				_phase = "arbeit"; _zeit = _sek; _tu("schrauben"); var f := _fokus(_slot); var P: Transform3D = s.platz(); _punkt = (get_parent() as Node3D).global_transform.affine_inverse() * (P * ((f.pos as Vector3) + Vector3(float(f.seite) * .07, 0, 0)))
		"arbeit": if _zeit <= 0.0: _phase = "daumen"; _zeit = 1.5; tu("stehen"); emote("daumen"); _schaut_spieler = true; _blick_t = 3.0; _arbeitet = false; fertig.emit()
		"daumen": if _zeit <= 0.0: _heim(0)
		"gruss": if _zeit <= 0.0: _an_platz()
func _exit_tree() -> void: super(); if _arbeitet: _arbeitet = false; fertig.emit()

# ================================================================ Je Bild
func _process(dt: float) -> void:
	if skel == null: return
	dt = clampf(dt, .0005, .05); _logik(dt)
	if not is_visible_in_tree(): # Raum gerade unsichtbar: nur der Weg läuft weiter
		if modus == "stehen": _eigen = false
		if not _eigen: _laufen(dt)
		return
	_t += dt; _mt += dt; if _emo_t > 0.0: _emo_t -= dt
	_emo_k = _weich(_emo_k, 1.0 if _emo_t > .25 else 0.0, dt, 8.0); ziel_blick = _spieler() if _schaut_spieler else null; if ziel_blick == null and _emo_k < .02: _emo = ""
	if _eigen: _pose_eigen(dt); v = 0.0
	else: _sitz = 0.0; _laufen(dt); _pose(dt); _ratsche.visible = false; _becher.visible = false
	_fertig(dt)
func _spieler() -> Node3D:
	var r: Variant = Game.player.get("rider") if is_instance_valid(Game.player) else null; if is_instance_valid(r) and r.get("_stehend") and global_position.distance_to(r.global_position) < 14.0: return r
	return null
func _blick_auf(p: Vector3, dt: float) -> void: var d := p - (P[bi.head] + Vector3(0, .08, 0)); _bz = _bz.lerp(Vector2(clampf(atan2(d.x, -d.z), -1.2, 1.2), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.0, .5)), 1.0 - exp(-dt * 5.0))

## Haltungen mit eigenem Becken: schrauben, suchen, sitzen. Alles weich zwischen _ist und Soll; zurück zum Stand, bevor er losläuft.
func _pose_eigen(dt: float) -> void:
	var so := RUHE.duplicate(); var g := global_transform.affine_inverse(); var t := g * ((get_parent() as Node3D).global_transform * _punkt); var at := sin(_t * 1.35); var arb := modus == "schrauben"; var tief := 0.0
	match modus:
		"schrauben": tief = clampf((1.0 - t.y) / .52, 0.0, 1.0); so.h = Vector3(.02 + .012 * sin(_t * .7), -.045 - .34 * tief - .10 * _reich, -.05 - .10 * _reich); so.n = .22 + .30 * tief + .48 * _reich; so.bn = -.10 - .22 * tief; so.yaw = .10 * sin(_t * .5); so.l = Vector3(-.16, 0, -.19 - .05 * tief); so.r = Vector3(.17, 0, .10 + .12 * tief)
		"suchen": so.h = Vector3(.03 * sin(_t * .6), -.02, -.03 - .06 * _reich); so.n = .10 + .06 * sin(_t * .45) + .2 * _reich; so.yaw = .25 * sin(_t * .55); so.l = Vector3(-.13, 0, -.10); so.r = Vector3(.13, 0, .03)
		"sitzen": so.h = Vector3(0, .375 - _hip0.y + float(masse.get("sohle", .027)), .02); so.n = -.30 + .02 * at; so.bn = .42; so.l = Vector3(-.15, 0, -.62); so.r = Vector3(.17, 0, -.54)
	var k := 1.0 - exp(-dt * (4.2 if modus != "stehen" else 5.5)); for q: String in so: _ist[q] = lerp(_ist[q], so[q], k)
	if modus == "stehen" and _mt > .75: _eigen = false; _gang_k = 0.0
	_oberkoerper(_hip0 + (_ist.h as Vector3) + Vector3(0, float(masse.get("sohle", .027)) - .022, 0), float(_ist.n) + at * .006, _ist.roll, _ist.yaw, _ist.bn); _fk()
	var zb := ziel_blick.global_position + Vector3.UP * 1.4 if ziel_blick else Vector3.INF; if zb.is_finite(): _blick_auf(g * zb, dt)
	elif arb: _blick_auf(t + Vector3(.02 * sin(_t * 1.1), 0, 0), dt)
	elif modus == "suchen": _blick_auf(t + _suchpunkt("r"), dt)
	else: _blick_auf(Vector3(.4 * sin(_t * .23), .95 + .1 * sin(_t * .31), -2.0), dt)
	_kopf(_bz.x, _bz.y, .05 * sin(_t * .4)); var fern := 0.0
	for q: String in ["l", "r"]:
		var sg := -1.0 if q == "l" else 1.0; _schulter(q, .02 + .01 * at, .10 if arb else .0); var sch: Vector3 = P[bi["upperarm_" + q]]; var z := Vector3(sg * .11, -.53, -.06); var vo := Vector3(-sg * .05, -1.0, -.18); var qu := Vector3(sg * .25, -.1, 1.0); var po := Vector3(sg * .55, -.1, 1.0); var gr := "locker"; var tempo := 9.0
		if q == "r" and _emo_k > .02 and _emo in ["winken", "daumen"]: var a := _emo_arm(z, vo, qu, po); z = a[0]; vo = a[1]; qu = a[2]; po = a[3]; gr = a[4]; tempo = 14.0
		elif arb and q == "r": var w := _ratsche_takt(dt); var d := Vector3(cos(w), sin(w), 0); z = t + d * .160 + Vector3(0, 0, .030) - sch; vo = Vector3(-.10, .42, -.90) - d * .25; qu = d; po = Vector3(1.0, -.55, .30); gr = "faust"; tempo = 22.0; _werkzeug(t, d)
		elif arb: z = t + Vector3(-.065, -.020 + .004 * sin(_t * 3.0), .055) - sch; vo = Vector3(.55, .05, -.84); qu = Vector3(.10, -1.0, .05); po = Vector3(-1.0, -.7, .2); gr = "handy"; tempo = 14.0
		elif modus == "suchen": z = t + _suchpunkt(q) - sch; vo = Vector3(-sg * .12, .10, -1.0); qu = Vector3(sg * .85, -.45, 0); po = Vector3(sg * .8, -1.0, .2); gr = "handy" if q == "r" else "locker"; tempo = 5.0
		elif modus == "sitzen":
			if q == "l": z = Vector3(-.17, .52, -.36) - sch; vo = Vector3(.10, -.35, -.95); qu = Vector3(-.9, -.25, 0); po = Vector3(-1.0, -.6, .3)
			else: var u := smoothstep(.55, .8, sin(_t * .42)); var mund := P[bi.head] + R[bi.head] * Vector3(.012, -.015, -.150); z = Vector3(.16, .62, -.38).lerp(mund + Vector3(.03, -.045, -.03), u) - sch; vo = Vector3(-.55, .12, -.80).lerp(Vector3(-.85, .25, -.1), u); qu = Vector3(0, -1.0, .05).lerp(Vector3(-.15, -.85, .5), u); po = Vector3(1.0, -.7, .3); gr = "handy"; tempo = 6.0
		_setze_arm(q, sch, z, vo, qu, po, gr, dt, tempo); if arb or modus == "suchen": fern = maxf(fern, z.length())
		_bein_ik(q, _ist[q], -.55 * smoothstep(.25, .5, tief) * (1.0 if q == "r" else 0.0) * (1.0 if arb else 0.0), .16, Vector3(sg * (.18 + .25 * tief), .1 + (.8 if modus == "sitzen" else 0.0), -1.0))
	if arb or modus == "suchen": _reich = clampf(_reich + (fern - .515) * dt * 4.0, 0.0, 1.0)
	_sitz = _weich(_sitz, 1.0 if modus == "sitzen" else .30 * tief, dt, 4.0); _ratsche.visible = arb and _mt > .35
	_becher.visible = modus == "sitzen" and _mt > .5; if _becher.visible: var f := _griff("r"); var h := -f.basis.y; var n := f.basis.x; n = (n - h * n.dot(h)).normalized(); _becher.transform = Transform3D(Basis(n, h, n.cross(h)), f.origin + f.basis.z * .012)
func _suchpunkt(q: String) -> Vector3: var i := int(_t * .55 + (3.0 if q == "l" else 0.0)); return Vector3(sin(i * 2.4) * .26 + (.12 if q == "r" else -.16), sin(i * 1.7) * .22 + (.10 if q == "r" else -.12), .06 + .02 * sin(_t * 3.0))
## Ratschen: zügig zurück (klickt), langsam ziehen. Liefert den Griffwinkel
func _ratsche_takt(dt: float) -> float:
	_ph_r = fposmod(_ph_r + dt / 1.15, 1.0); var z := smoothstep(0.0, .62, _ph_r) - smoothstep(.62, 1.0, _ph_r); var zug := _ph_r > .62
	if zug != _zug: _zug = zug; if zug and _phase == "arbeit": _ton("schlagschrauber" if _slot in ["felgen", "reifen"] else "ratsche", -7.0)
	return -.35 - .85 * z + .42
func _werkzeug(t: Vector3, d: Vector3) -> void: var z := Vector3(0, 0, 1); _ratsche.transform = Transform3D(Basis(d, z.cross(d), z), t + Vector3(0, 0, .030))
func _ton(n: String, vol: float) -> void: var q := get_tree().get_first_node_in_group("sfx"); if q and q.has_method("play"): q.play(n, global_position + Vector3.UP, vol, randf_range(.95, 1.05))
func _emo_arm(z: Vector3, vo: Vector3, qu: Vector3, po: Vector3) -> Array:
	var wi := sin(_t * 9.0); if _emo == "winken": return [Vector3(.24 + .06 * wi, .30, -.12), Vector3(.10 + .28 * wi, 1.0, -.06), Vector3(1.0, 0, .1), Vector3(.8, -.7, .2), "offen"]
	if _emo == "daumen": return [Vector3(.05, -.12, -.40), Vector3(-.35, .2, -.9), Vector3(-.1, -1, -.1), Vector3(.8, -.7, .2), "daumen"]
	return [z, vo, qu, po, "locker"]
func _arm(q: String, sg: float, g: float, a: float, dt: float) -> void:
	if q == "r" and g < .5 and (_emo_k > .02 and _emo in ["winken", "daumen"] or _sag > 0.0):
		_schulter(q, .02, 0.0); var sch: Vector3 = P[bi.upperarm_r]; var e := _emo_arm(Vector3(.03 + .05 * sin(_t * 3.1), -.27 + .05 * sin(_t * 4.3), -.30), Vector3(-.35, .25 + .2 * sin(_t * 3.7), -.9), Vector3(.7, -.6, .1), Vector3(.8, -.9, .3)); _setze_arm(q, sch, e[0], e[1], e[2], e[3], e[4], dt, 9.0); return
	super(q, sg, g, a, dt)
func _dinge() -> void: pass
