extends Node3D
## FUSSGAENGER rund um die Kamera, vor allem in der Altstadt und beim McDonald's. Sie gehen auf den Gehwegen, warten an der Strasse, telefonieren,
## reden zu zweit und joggen. Kommt ein Moped oder Auto zu nah, springen sie weg und schimpfen. Es wird nie jemand verletzt:
## sie haben keinen Koerper, und wer im Sprung ist, wird immer neben das Moped geschoben.
const Leute := preload("res://scripts/life/leute.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const HOECHSTENS := 32
const R_WEG := 135.0
enum {GEHEN, STEHEN, WARTEN, SPRUNG, SCHIMPFEN, FLUCHT}
## Orte mit viel Betrieb: [Mitte, Radius, Gewicht]
const BELEBT := [[Vector2(-56, 893), 170.0, 1.0], [Vector2(489, -1212), 110.0, 1.0], [Vector2(15, 1080), 160.0, .55]]
const RUFE := ["He! Pass doch auf!", "Spinnst du?!", "Das ist ein Gehweg!", "Fast hättest du mich erwischt!", "Mach mal langsam!", "Hast du keine Augen im Kopf?", "Das gibt's doch nicht!", "Wo hast du denn den Führerschein her?", "Mein Herz! Mach das nicht nochmal!", "Junge, Junge … das war knapp!"]
const RUFE_LEISE := ["Hui, der hat's eilig.", "Schönes Moped!", "Ist das eine Simson?", "Riecht nach Zweitakt. Herrlich!", "Leiser geht's wohl nicht?"]

class Fuss extends RefCounted:
	var f: Leute.Figur; var weg := 0; var ri := 1; var s := 0.0; var l := 1.0; var v := 1.3; var tempo := 0.0; var seite := 0.0; var seite_z := 0.0
	var st := GEHEN; var t := 0.0; var p := Vector3.ZERO; var gier := 0.0; var gier_z := 0.0; var y_z := 0.0; var pruef := 0.0; var fahrbahn := false
	var naechst := -1; var luecke := 0.0; var lv := Vector2.ZERO; var lb := Vector2.ZERO                          ## Weg ueber die Strasse zum naechsten Gehweg
	var sp_w := -1; var sp_i := 0; var sp_a := 0.0; var sp_l := 0.0; var sp_r := Vector2.ZERO; var rest := 0.0          ## gemerktes Wegstueck (Weg, Nummer, Anfang, Laenge, Richtung); gesammelte Zeit
	var spr_v := Vector2.ZERO; var spr_b := Vector2.ZERO; var partner: Fuss = null; var jogger := false; var bild := 0.0
var leben: Node = null
var leute: Array[Fuss] = []
var statistik := {gesetzt = 0, spruenge = 0, zu_nah = 0}
var bilder := true
var dichte := 1.0
var _pool := {}; var _rng := RandomNumberGenerator.new(); var _mitte := PackedVector2Array(); var _lang := PackedFloat32Array(); var _nah: PackedInt32Array = []; var _nah_t := 0.0; var _nach_t := 0.0; var _stunde := 15.0; var _regen := false; var _ruf_t := 0.0; var _erst := true; var _namen: Array = []; var _t := 0.0; var _kam := Vector3(1e6, 0, 0)

func setup(l: Node) -> void:
	leben = l; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _rng.randomize()
	if not Leute.da(): return
	_namen = Leute.namen(); bilder = l.bilder
	for w: Array in l.netz.wege:
		var a := 0.0; var g0 := int(w[0])
		for i in int(w[1]) - 1: a += l.netz.gang[g0 + i].distance_to(l.netz.gang[g0 + i + 1])
		_lang.append(a); _mitte.append(l.netz.gang[g0 + int(w[1]) / 2])
	if bilder and is_inside_tree(): for n: String in _namen: Leute.person(n); await get_tree().process_frame

func zeit(h: float, _n: bool) -> void: _stunde = h
func wetter(k: String) -> void: _regen = k in ["regen", "gewitter"]

# ================================================================ Weg
func _ort(w: int, s: float) -> Array:           ## [Ort, Richtung]
	var g: PackedVector2Array = leben.netz.gang; var x: Array = leben.netz.wege[w]; var i := int(x[0]); var e := i + int(x[1]) - 1
	while i < e - 1:
		var d := g[i].distance_to(g[i + 1])
		if s <= d: break
		s -= d; i += 1
	var r := g[i + 1] - g[i]; var q := r.length(); r = r / maxf(q, .001); return [g[i] + r * clampf(s, 0.0, q), r]
## Wie _ort, aber merkt sich das Wegstueck des Fussgaengers: kein Suchen vom Anfang, keine neue Liste
func _ort_f(f: Fuss) -> Vector2:                ## Ort; die Richtung steht danach in f.sp_r
	var g: PackedVector2Array = leben.netz.gang
	if f.sp_w != f.weg or f.s < f.sp_a or f.s > f.sp_a + f.sp_l:
		var x: Array = leben.netz.wege[f.weg]; var i := int(x[0]); var e := i + int(x[1]) - 1; var s := f.s; var a := 0.0; var d := g[i].distance_to(g[i + 1])
		while i < e - 1 and s > d: s -= d; a += d; i += 1; d = g[i].distance_to(g[i + 1])
		f.sp_w = f.weg; f.sp_i = i; f.sp_a = a if a > 0.0 else -1e9; f.sp_l = d if a > 0.0 else 1e9 + d; f.sp_r = (g[i + 1] - g[i]) / maxf(d, .001)
		if i >= e - 1: f.sp_l = 3e9
	var a0 := maxf(f.sp_a, 0.0); return g[f.sp_i] + f.sp_r * clampf(f.s - a0, 0.0, g[f.sp_i].distance_to(g[f.sp_i + 1]))
func _boden(p: Vector2, y := INF) -> float: return leben.netz.boden.ground_y(p.x, p.y, y) if leben.netz.boden else 0.0

func _belebt(p: Vector2) -> float:
	var g := .16
	for b: Array in BELEBT: g = maxf(g, float(b[2]) * clampf(1.6 - p.distance_to(b[0]) / float(b[1]), 0.0, 1.0))
	return g
func _soll(kam: Vector2) -> int:
	var tag := .12 if _stunde < 5.5 or _stunde > 23.0 else (.35 if _stunde < 7.0 or _stunde > 20.5 else 1.0)
	return int(round(HOECHSTENS * dichte * clampf(.35 + _belebt(kam) * .75, 0.0, 1.0) * tag * (.45 if _regen else 1.0)))

func _setzen(kam: Vector3, blick: Vector3) -> void:
	if _nah.is_empty(): return
	var w := _nah[_rng.randi() % _nah.size()]; var m := _mitte[w]
	if _rng.randf() > _belebt(m): return
	var s := _rng.randf() * _lang[w]; var o := _ort(w, s); var p: Vector2 = o[0]; var d := Vector3(p.x - kam.x, 0, p.y - kam.z); var a := d.length()
	if a > R_WEG - 15.0 or a < 8.0 or not _erst and (a < 28.0 or a < 85.0 and d.normalized().dot(blick) > .3): return
	for x in leute: if Vector2(x.p.x, x.p.z).distance_squared_to(p) < 9.0: return
	var zwei := _rng.randf() < .16 and leute.size() < HOECHSTENS - 1; var z := _rng.randf(); var f := _neu(w, s, 1 if _rng.randf() < .5 else -1)
	if f == null: return
	if zwei:
		var g := _neu(w, s, f.ri); f.partner = g; g.partner = f; f.st = STEHEN; g.st = STEHEN; f.t = _rng.randf_range(25, 90); g.t = f.t; var r: Vector2 = o[1]; f.p = _p3(p - r * .55); g.p = _p3(p + r * .55); f.gier = atan2(-r.x, -r.y); g.gier = atan2(r.x, r.y); f.gier_z = f.gier; g.gier_z = g.gier; f.f.clip("reden", .01); g.f.clip("reden" if z < .5 else "stehen", .01); g.f.t = _rng.randf()
	elif f.f.art == "laeuferin": f.jogger = true; f.v = _rng.randf_range(2.6, 3.1)
	elif z < .14: f.st = STEHEN; f.t = _rng.randf_range(10, 40); f.f.clip("handy", .01)
func _p3(p: Vector2) -> Vector3: return Vector3(p.x, _boden(p), p.y)

func _neu(w: int, s: float, ri: int) -> Fuss:
	var im := {}
	for x in leute: im[x.f.art] = int(im.get(x.f.art, 0)) + 1
	var n: String = _namen[_rng.randi() % _namen.size()]
	for _i in 3:                                                                               # gleiche Leute moeglichst nicht doppelt
		var q: String = _namen[_rng.randi() % _namen.size()]
		if int(im.get(q, 0)) < int(im.get(n, 0)): n = q
	if n == "laeuferin" and (_stunde < 6.5 or _stunde > 21.0): n = "parka"
	var f := Fuss.new(); var l: Array = _pool.get(n, [])
	if l.is_empty(): f.f = Leute.bringe(n, self)
	else: f.f = l.pop_back(); f.f.visible = true
	if f.f == null: return null
	var o := _ort(w, s); f.weg = w; f.s = s; f.l = _lang[w]; f.ri = ri; f.v = _rng.randf_range(1.05, 1.5) * (.72 if n in ["opa", "oma"] else 1.0); f.seite = _rng.randf_range(-.1, .55); f.seite_z = f.seite; f.p = _p3(o[0]); f.y_z = f.p.y; var r: Vector2 = o[1] * ri; f.gier = atan2(-r.x, -r.y); f.gier_z = f.gier; f.f.clip("gehen", .01); f.f.t = _rng.randf(); f.pruef = _rng.randf() * .2
	f.f.stoff([Color(1, 1, 1), Color(.82, .86, .95), Color(1, .93, .84), Color(.78, .78, .8), Color(.92, 1, .92)].pick_random()); leute.append(f); statistik.gesetzt += 1; return f
func _weg(f: Fuss) -> void:
	if f.partner: f.partner.partner = null; f.partner.t = minf(f.partner.t, 2.0)
	f.f.visible = false; var n := f.f.art
	if not _pool.has(n): _pool[n] = []
	_pool[n].append(f.f); leute.erase(f)

# ================================================================ Hauptschleife
func _process(dt: float) -> void:
	if _namen.is_empty() or leben.verkehr == null: return
	schritt(minf(dt, .1), leben.verkehr.kamera, leben.verkehr.blick)
func schritt(dt: float, kam: Vector3, blick: Vector3) -> void:
	if kam.distance_squared_to(_kam) > 10000.0: _erst = true; _nah_t = 0.0; _nach_t = 0.0
	_kam = kam; _t += dt; _nah_t -= dt; _nach_t -= dt; _ruf_t -= dt
	if _nah_t <= 0.0:
		_nah_t = 1.0; _nah.clear(); var k := Vector2(kam.x, kam.z)
		for i in _mitte.size(): if _mitte[i].distance_squared_to(k) < R_WEG * R_WEG and _lang[i] > 6.0: _nah.append(i)
	if _nach_t <= 0.0:
		_nach_t = .15; var soll := _soll(Vector2(kam.x, kam.z))
		for i in range(leute.size() - 1, -1, -1): if leute[i].p.distance_to(kam) > R_WEG or leute.size() > soll + 4 and leute[i].p.distance_to(kam) > 110.0: _weg(leute[i])
		if leute.size() < soll: for _i in (400 if _erst else 5): if leute.size() < soll: _setzen(kam, blick)
		_erst = false
	var fuss: Array = leben.verkehr.fuss; fuss.clear()
	for i in range(leute.size() - 1, -1, -1):
		var f := leute[i]; f.pruef -= dt
		if f.pruef <= 0.0: f.pruef += .12 if f.p.distance_squared_to(kam) < 3600.0 else .3; _denken(f)
		f.rest += dt; var e2 := f.p.distance_squared_to(kam); var takt := 0.0 if e2 < 1600.0 or f.st == SPRUNG else (.03 if e2 < 4900.0 else .06)          # nah jedes Bild, ab 40 m 30-mal, ab 70 m 15-mal je Sekunde
		if f.rest >= takt: _bewegen(f, f.rest); f.rest = 0.0
		if f.fahrbahn or f.st == SPRUNG: fuss.append([Vector2(f.p.x, f.p.z), Vector2(-sin(f.gier), -cos(f.gier)) * f.tempo, f.p.y])

func _gefahr(f: Fuss) -> Vector2:                ## Ausweichrichtung oder ZERO
	var p := Vector2(f.p.x, f.p.z)
	for h: Array in leben.verkehr.hindernisse:
		if int(h[4]) == 3: continue
		var a := _nah_dran(p, h[0], h[1], 1.25 if int(h[4]) == 0 else 1.6, float(h[3]) - f.p.y)
		if a != Vector2.ZERO: return a
	if f.fahrbahn or f.st == WARTEN:
		for w in leben.verkehr.wagen:
			if w.v < 2.5 or absf(w.p.x - f.p.x) > 32.0 or absf(w.p.z - f.p.z) > 32.0: continue
			var a := _nah_dran(p, Vector2(w.p.x, w.p.z) + w.h * w.bug, w.h * w.v, w.breit * .5 + .35, w.p.y - f.p.y)
			if a != Vector2.ZERO and w.a > -3.0: return a
	return Vector2.ZERO
func _nah_dran(p: Vector2, q: Vector2, v: Vector2, r: float, dy: float) -> Vector2:
	var sp := v.length()
	if absf(dy) > 2.5: return Vector2.ZERO
	var e := p - q
	if sp < 2.2: return Vector2.ZERO
	var d := v / sp; var vor := e.dot(d); var quer := e.dot(Vector2(-d.y, d.x))
	if vor < -.6 or vor > sp * 1.05 + 1.2 or absf(quer) > r: return Vector2.ZERO
	return Vector2(-d.y, d.x) * (1.0 if quer >= 0.0 else -1.0)

func _denken(f: Fuss) -> void:
	var p := Vector2(f.p.x, f.p.z)
	if f.st != SPRUNG:
		var a := _gefahr(f)
		if a != Vector2.ZERO: _springen(f, a); return
	var sp: Dictionary = leben.verkehr.spieler
	if f.st == GEHEN:
		f.seite_z = .22 if absf(f.seite_z) > .8 else f.seite_z
		for o in leute:                                                                         # Entgegenkommende: rechts vorbei
			if o == f: continue
			var e := Vector2(o.p.x, o.p.z) - p
			if e.length_squared() < 16.0 and e.dot(Vector2(-sin(f.gier), -cos(f.gier))) > 0.0: f.seite_z = .62 if o.st == GEHEN else .95; break
		if not sp.is_empty() and _ruf_t <= 0.0 and float(sp.tempo) < 7.0 and p.distance_to(sp.p) < 6.0 and _rng.randf() < .02: _ruf_t = 40.0; Events.say.emit("Passant" if not f.f.p.frau else "Passantin", RUFE_LEISE.pick_random(), 3.0)
	if f.naechst >= 0 or f.st == SPRUNG or f.st == SCHIMPFEN: f.fahrbahn = f.naechst >= 0 and f.st != WARTEN and f.luecke > 5.0 or not leben.netz.naechste_spur(p, Vector2.ZERO, 1.9, true).is_empty()
	else: f.fahrbahn = false
	if f.st == WARTEN and _frei(f): f.st = GEHEN; f.f.clip("gehen", .3)

## Ist die Strasse frei? Nur Wagen zaehlen, die auf den Uebergang zufahren
func _frei(f: Fuss) -> bool:
	var m := (f.lv + f.lb) * .5; var dauer := f.luecke / f.v + .8
	for w in leben.verkehr.wagen:
		var e := m - Vector2(w.p.x, w.p.z)
		if e.length_squared() > 4900.0: continue
		var vor: float = e.dot(w.h)
		if vor < -w.hinten - 1.0 or absf(e.dot(Vector2(-w.h.y, w.h.x))) > f.luecke * .5 + 3.0: continue
		if w.v < .3 and w.halt_t <= 0.0 and vor > w.bug + 1.6: continue                          # steht und wartet
		if (vor - w.bug - 1.5) / maxf(w.v, 1.5) < dauer: return false
	var s: Dictionary = leben.verkehr.spieler
	if not s.is_empty() and float(s.tempo) > 2.0:
		var e: Vector2 = m - s.p; var d: Vector2 = s.v / s.tempo
		if e.dot(d) > -1.0 and e.dot(d) / float(s.tempo) < dauer + .5 and absf(e.dot(Vector2(-d.y, d.x))) < f.luecke * .5 + 2.5: return false
	return true

func _springen(f: Fuss, a: Vector2) -> void:
	var p := Vector2(f.p.x, f.p.z)
	if is_inside_tree() and leben.netz.boden:                                                   # nicht in die Hauswand
		var raum := get_world_3d().direct_space_state; var von := f.p + Vector3(0, .9, 0)
		for v: float in [1.0, -1.0]:
			var q := PhysicsRayQueryParameters3D.create(von, von + Vector3(a.x, .1, a.y) * 2.5 * v, 2)
			if raum.intersect_ray(q).is_empty(): a *= v; break
	f.st = SPRUNG; f.t = 0.0; f.spr_v = p; f.spr_b = p + a * _rng.randf_range(2.1, 2.7); f.gier_z = atan2(-a.x, -a.y); f.f.clip("sprung", .08); f.tempo = 0.0; statistik.spruenge += 1; f.y_z = _boden(f.spr_b, f.p.y + 1.0)
	if f.partner: f.partner.partner = null; f.partner.t = minf(f.partner.t, 3.0); f.partner = null
	if _ruf_t <= 0.0: _ruf_t = 6.0; Events.say.emit("Passantin" if f.f.p.frau else "Passant", RUFE.pick_random(), 3.0)
	if leben.police and leben.police.has_method("melden"): leben.police.melden("fussgaenger", "Fußgänger erschreckt", 2)

func _bewegen(f: Fuss, dt: float) -> void:
	var p := Vector2(f.p.x, f.p.z); var dreh := 7.0; var neu := p
	match f.st:
		GEHEN:
			f.tempo = move_toward(f.tempo, f.v, dt * 2.5); f.seite += clampf(f.seite_z - f.seite, -1, 1) * dt * 1.4; var r: Vector2
			if f.naechst >= 0:                                                                    # quer ueber die Strasse
				f.s += f.tempo * dt; r = (f.lb - f.lv).normalized(); neu = f.lv + r * minf(f.s, f.luecke)
				if f.s >= f.luecke: f.weg = f.naechst % _lang.size(); f.ri = 1 if f.naechst < _lang.size() else -1; f.l = _lang[f.weg]; f.s = 0.0 if f.ri > 0 else f.l; f.naechst = -1; f.fahrbahn = false
			else:
				f.s += f.tempo * dt * f.ri; neu = _ort_f(f); r = f.sp_r * f.ri
				if f.s >= f.l and f.ri > 0 or f.s <= 0.0 and f.ri < 0: _weiter(f, neu)
			f.gier_z = atan2(-r.x, -r.y); var ziel := neu + Vector2(-r.y, r.x) * f.seite; neu = p.lerp(ziel, minf(1.0, dt * 5.0)) if p.distance_squared_to(ziel) < 4.0 else ziel
			if f.jogger and f.f.c != "rennen": f.f.clip("rennen")
			if not f.jogger and _rng.randf() < dt * .006: f.st = STEHEN; f.t = _rng.randf_range(5, 16); f.f.clip("handy" if _rng.randf() < .7 else "stehen", .35)
		STEHEN:
			f.tempo = 0.0; f.t -= dt
			if f.partner == null and f.f.c == "reden": f.f.clip("stehen", .4)
			if f.t <= 0.0:
				f.st = GEHEN; f.f.clip("gehen", .35)
				if f.partner: f.partner.partner = null; f.partner = null
		WARTEN: f.tempo = move_toward(f.tempo, 0.0, dt * 4.0)
		SPRUNG:
			f.t += dt; dreh = 22.0; var x := clampf((f.t - .10) / .62, 0.0, 1.0); x = x * (2.0 - x); neu = f.spr_v.lerp(f.spr_b, x)
			for h: Array in leben.verkehr.hindernisse:                                          # Sicherheit: nie im Moped stehen
				if int(h[4]) == 3: continue
				var e: Vector2 = neu - h[0]; var a := e.length()
				if a < .95: var n := e / a if a > .01 else Vector2(1, 0); neu = (h[0] as Vector2) + n * .95; f.spr_b += n * (.95 - a); statistik.zu_nah += 1
			if f.f.fertig:
				f.st = SCHIMPFEN; f.t = _rng.randf_range(2.2, 4.0); f.f.clip("schimpfen", .3)
		SCHIMPFEN:
			f.t -= dt; f.tempo = 0.0; var s: Dictionary = leben.verkehr.spieler
			if not s.is_empty(): var e: Vector2 = s.p - p; f.gier_z = atan2(-e.x, -e.y)
			if f.t <= 0.0: _zurueck(f)
	f.gier = lerp_angle(f.gier, f.gier_z, minf(1.0, dt * dreh))
	if neu.distance_squared_to(p) > 1.0e-6 or f.bild <= 0.0: f.bild = .5; f.y_z = _boden(neu, f.p.y + .8)
	f.bild -= dt; f.p = Vector3(neu.x, f.p.y + clampf(f.y_z - f.p.y, -1.0, 1.0) * minf(1.0, dt * 14.0), neu.y)
	f.f.transform = Transform3D(Basis(Vector3.UP, f.gier), f.p); f.f.weiter(dt, f.tempo)

## Wegende: Anschluss suchen; liegt eine Strasse dazwischen, erst schauen
func _weiter(f: Fuss, hier: Vector2) -> void:
	var n := _lang.size(); var ende := f.weg + (n if f.ri > 0 else 0); var wahl: Array = []
	for j in leben.netz.an[ende]:
		var w := int(j) % n
		if w == f.weg or _lang[w] < 3.0: continue
		wahl.append(int(j))
	if wahl.is_empty(): f.ri = -f.ri; f.s = clampf(f.s, .01, f.l - .01); return
	var j: int = wahl[_rng.randi() % wahl.size()]; var w := j % n; var g := _ort(w, 0.0 if j < n else _lang[w]); f.naechst = j; f.lv = hier; f.lb = g[0]; f.luecke = maxf(f.lv.distance_to(f.lb), .05); f.s = 0.0
	if f.luecke > 5.0 and not _frei(f): f.st = WARTEN; f.f.clip("stehen", .3); var r := (f.lb - f.lv).normalized(); f.gier_z = atan2(-r.x, -r.y)
func _zurueck(f: Fuss) -> void:                  ## nach dem Schreck zum naechsten Punkt des Gehwegs
	var p := Vector2(f.p.x, f.p.z); f.naechst = -1; var g: PackedVector2Array = leben.netz.gang; var x: Array = leben.netz.wege[f.weg]; var best := 1e9; var s := 0.0; var bs := 0.0
	for i in int(x[1]) - 1:
		var a := g[int(x[0]) + i]; var b := g[int(x[0]) + i + 1]; var l := a.distance_to(b); var q := Geometry2D.get_closest_point_to_segment(p, a, b); var d := q.distance_to(p)
		if d < best: best = d; bs = s + a.distance_to(q)
		s += l
	var o := _ort(f.weg, bs); var r: Vector2 = o[1] * f.ri; f.s = bs; f.seite = (p - (o[0] as Vector2)).dot(Vector2(-r.y, r.x)); f.seite_z = _rng.randf_range(0.0, .5)
	if absf(f.seite) > 3.0: f.naechst = f.weg if bs < f.l * .5 else f.weg; f.naechst = -1
	f.st = GEHEN; f.f.clip("gehen", .3)
