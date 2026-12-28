extends Node3D
## FABIANS HUND: mittelgrosser Mischling. Diese Datei ist der Kopf (was er will, wohin er laeuft), hund_leib.gd der Koerper (Beine, Ruecken, Fell).
##   const Hund := preload("res://scripts/life/hund.gd");  var h := Hund.baue(self)          haengt ihn ein; Ort danach: h.setze(ort, gier)
##   geh(ziel, tempo := 1.1)        zu einem Ort, danach Signal angekommen. Tempo m/s: bis 1.6 Schritt, bis 3.4 Trab, darueber Galopp (hoechstens 9)
##   folge(wem, versatz)            laeuft bei jemandem mit, versatz = Platz neben ihm (x rechts, -z vorn), z. B. Vector3(.65, 0, -.35). Bleibt der stehen, bleibt er stehen
##   steh() · sitz() · schnueffel() · schuettel()                 schnueffel und schuettel gehen von selbst wieder in steh ueber
##   duck()                         duckt sich und zittert, bis man etwas anderes sagt · versteck(hinter) drueckt sich hinter jemanden und zittert dort
##   renn(ziel)                     flieht im Galopp, danach Signal angekommen (er duckt sich dort)
##   beruhigt(0..1)                 1 = ganz ruhig (Schwanz oben, wedelt), 0 = volle Angst (Schwanz eingeklemmt, Ohren hinten, zittert). Bleibt, bis man es aendert
##   streichel(an)                  setzt sich hin, schmiegt sich an, hechelt, wedelt. hand_ort() = Stelle auf dem Kopf, auf der die Hand liegen soll (Welt)
##   meide([[wen, abstand, lieber], ...])   (lieber = Richtung in der Welt, Vector2, zur Hand mit der Leine: er geht nie ueber die Seite gegenueber) laeuft immer aussen um sie herum, nie zwischen den Beinen durch. Hund.herum(...) kann das auch fuer andere
##   dreh(gier)                     dreht sich im Stehen dorthin (INF = egal, gilt bis zum naechsten Befehl)
##   schau(ort)                     sieht dorthin (Vector3.INF = schaut von selbst herum)
##   kopf() -> Transform3D          Kopf in der Welt (-z = Blick) · halsband() -> Vector3   Oese fuer die Leine (Welt)
##   bell() · winsel()              Klang und Maul
##   ort() -> Vector3 · art -> String (steh, geh, folge, sitz, schnueffel, schuettel, duck, versteck, renn, streichel) · tempo -> float (m/s, jetzt)
##   zustand() -> Dictionary, nimm(d)   fuer online: der Gastgeber schickt zustand() 5- bis 10-mal je Sekunde, die anderen rufen nimm(d); dort denkt er nicht selbst
##   mal_bellen: bell() meldet auch das Signal gebellt. bereit() = Koerper ist geladen (vorher ist er unsichtbar, laeuft aber schon)
## Er hat keinen Koerper fuer die Physik, weicht Fahrzeugen rechtzeitig aus, und nichts kann ihn treffen.
signal angekommen
signal gebellt
const Leib := preload("res://scripts/life/hund_leib.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const G_KOPF := Vector3(0, .60, -.34); const SCHAEDEL := Vector3(0, .672, -.185)      ## Stelle fuer die Hand: oben auf dem Kopf (Ruhelage)
const PLATZ := .34                             ## so breit haelt er sich von Waenden weg
var art := "steh"; var tempo := 0.0; var gier := 0.0; var mut := 1.0
var leib: Node3D = null
var _ziel := Vector3.ZERO; var _soll := 0.0; var _wem: Node3D = null; var _vs := Vector3(.65, 0, -.35); var _blick := Vector3.INF; var _t := 0.0; var _still := 0.0
var _mut := 1.0; var _dreh := 0.0; var _wem_v := Vector3.ZERO; var _wem_alt := Vector3.INF; var _wand := Vector3.ZERO; var _wand_t := 0.0; var _puste := 0.0; var _ende := ""
var _aus := Vector3.ZERO; var _aus_t := 0.0; var _gef_t := 0.0; var _rand := Vector3.ZERO      ## ausweichen: wohin, wie lange noch
var _meide := []; var _meide_s := {}; var _richt := INF
var _fern := {}; var _hecheln: AudioStreamPlayer3D = null; var _takt_dt := 0.0; var _bild := 0

static func baue(eltern: Node) -> Node3D:
	var h: Node3D = new(); h.name = "Hund"; eltern.add_child(h); return h
func _ready() -> void:
	top_level = true; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_to_group("hund"); leib = Leib.new(); leib.boden = _boden; add_child(leib)
func bereit() -> bool: return leib != null and leib.bereit()
func setze(o: Vector3, g := 0.0) -> void: global_position = Vector3(o.x, _hoehe(o), o.z); gier = g; rotation.y = g; tempo = 0.0; _aus_t = 0.0; _wem_alt = Vector3.INF; _fern = {}; leib.neu()
func ort() -> Vector3: return global_position
func geh(ziel: Vector3, v := 1.1) -> void: _neu("geh"); _ziel = ziel; _soll = clampf(v, .3, 9.0)
func folge(wem: Node3D, versatz := Vector3(.65, 0, -.35)) -> void:
	_neu("folge")
	if wem != _wem: _wem_alt = Vector3.INF
	_wem = wem; _vs = versatz
func steh() -> void: _neu("steh")
func sitz() -> void: _neu("sitz")
func schnueffel() -> void: _neu("schnueffel"); _t = 3.0
func schuettel() -> void: _neu("schuettel"); _t = 1.2
func duck() -> void: _neu("duck")
func versteck(hinter: Node3D) -> void: _neu("versteck"); _wem = hinter; _wem_alt = Vector3.INF
func renn(ziel: Vector3) -> void: _neu("renn"); _ziel = ziel; _soll = 7.5
func beruhigt(w: float) -> void: mut = clampf(w, 0.0, 1.0)
func streichel(an: bool) -> void: _neu("streichel" if an else "steh")
func schau(o: Vector3) -> void: _blick = o
func meide(l: Array) -> void: _meide = l
func dreh(g: float) -> void: _richt = g
## Aussen herum: liegt der Kreis (mitte, r) auf dem geraden Weg p -> z, kommt der naechste Punkt daneben zurueck, sonst z. seite = -1/1 merkt sich der Aufrufer, 0 = kuerzere Seite nehmen. Gibt [Punkt, seite]
static func herum(p: Vector2, z: Vector2, mitte: Vector2, r: float, seite := 0.0, lieber := Vector2.ZERO) -> Array:
	var zm := z - mitte; if zm.length() < r: z = mitte + (zm.normalized() if zm.length() > .01 else (p - mitte).normalized()) * r
	var e := z - p; var d := e.length(); if d < .02: return [z, 0.0]
	var v := e / d; var m := mitte - p; var l := m.dot(v); var ab := m.length()
	if ab >= r and (l <= 0.0 or l >= d or absf(m.cross(v)) >= r): return [z, 0.0]
	if ab < r and l <= 0.0: return [z, 0.0]
	if lieber != Vector2.ZERO: seite = 1.0 if lieber.angle_to(p - mitte) > lieber.angle_to(z - mitte) else -1.0          # an der Leine: nie ueber die Seite gegenueber der Hand, sonst geht sie zwischen seinen Beinen durch
	elif seite == 0.0: seite = 1.0 if m.cross(v) > 0.0 else -1.0
	if ab <= r * 1.02: var t := Vector2(-m.y, m.x) / maxf(ab, .01) * seite; return [p + t * .5 - m / maxf(ab, .01) * (r * 1.06 - ab), seite]          # am Rand: im Kreis weiter, wer drin steht, kommt heraus
	var w := asin(clampf(r / ab, 0.0, 1.0)) * seite; return [p + (m / ab).rotated(w) * maxf(sqrt(maxf(ab * ab - r * r, 0.0)), .3), seite]
func kopf() -> Transform3D: return leib.kopf_welt() if bereit() else global_transform * Transform3D(Basis(), G_KOPF)
func hand_ort() -> Vector3: return leib.knochen_welt("kopf", SCHAEDEL) if bereit() else global_transform * (G_KOPF + Vector3(0, .07, .03))
func halsband() -> Vector3: return leib.oese_welt() if bereit() else global_transform * Vector3(0, .47, -.21)
func bell() -> void: leib.maul(1.0); Sfx.go("hund_bell", kopf().origin, 0.0, randf_range(.97, 1.04)); gebellt.emit()
func winsel() -> void: leib.maul(.22); Sfx.go("hund_winsel", kopf().origin, 0.0, randf_range(.97, 1.05))
func zustand() -> Dictionary: return {a = art, p = global_position, g = gier, v = tempo, z = _ziel, m = mut}
func nimm(d: Dictionary) -> void:
	if _fern.is_empty() and global_position.distance_to(d.get("p", global_position)) > 6.0: setze(d.p, d.get("g", gier))
	var a := str(d.get("a", art)); if a != art: _neu(a)
	_fern = {p = d.get("p", global_position), g = float(d.get("g", gier)), v = float(d.get("v", 0.0)), t = 0.0}; mut = float(d.get("m", mut)); _ziel = d.get("z", _ziel)
func _neu(a: String) -> void: art = a; _still = 0.0; _richt = INF

# ================================================================ Welt
static func _sys(n: String) -> Variant: var w: Variant = Game.world; return w.sys.get(n) if is_instance_valid(w) and w.get("sys") is Dictionary else null
func _boden(x: float, z: float, y: float) -> float: var b: Variant = _sys("ground"); return b.ground_y(x, z, y + .6) if b else y
func _hoehe(o: Vector3) -> float: return _boden(o.x, o.z, o.y)
func _frei(von: Vector3, r: Vector3) -> Dictionary:      ## Haus oder Mauer im Weg?
	if not is_inside_tree(): return {}
	var q := PhysicsRayQueryParameters3D.create(von + Vector3.UP * .32, von + Vector3.UP * .32 + r, 2); return get_world_3d().direct_space_state.intersect_ray(q)

# ================================================================ Denken
func _process(dt: float) -> void:
	dt = minf(dt, .1); _t = maxf(0.0, _t - dt); _still += dt; _mut = move_toward(_mut, mut, dt * (2.5 if mut < _mut else .5))
	if not leib.bereit() and Leib.lade(): leib.bauen()
	if _fern.is_empty(): _fahrzeuge(dt); _laufen(dt)
	else: _nachlaufen(dt)
	_koerper(dt)
func _laufen(dt: float) -> void:
	var p := global_position; var z := p; var v := 0.0; var fest := true; var halt := .12; var richt := _richt
	match art:
		"geh", "renn": z = _ziel; v = _soll; fest = false
		"folge", "versteck":
			if not is_instance_valid(_wem): steh()
			else:
				var w := _wem.global_transform; z = w * (_vs if art == "folge" else Vector3(.10, 0, .72))
				if _wem_alt.is_finite(): _wem_v = _wem_v.lerp(((z - _wem_alt) / maxf(dt, .001)).limit_length(9.0), 1.0 - exp(-dt * 6.0))
				else: _wem_v = Vector3.ZERO
				_wem_alt = z; var r := z - p; r.y = 0.0; var wv := Vector3(_wem_v.x, 0, _wem_v.z); var ws := wv.length()
				if ws > .25:
					var vor := wv / ws; var laengs := r.dot(vor); var quer := r - vor * laengs; z = p + r + vor * (.35 + ws * .38) + quer * .8; v = clampf(ws + laengs * 1.8, 0.0, 8.0)
					if r.length() > 2.5: v = maxf(v, minf(r.length() * 1.2, 8.0))
				else:
					halt = .42 if tempo < .05 else .10; v = clampf(r.length() * 1.6, .5, 7.0); richt = w.basis.get_euler().y if art == "versteck" else INF
		"schnueffel", "schuettel": if _t <= 0.0: art = "steh"
	if _aus_t > 0.0: z = _aus; v = 7.5; halt = .08; fest = true; richt = INF
	elif v > 0.0 and not _meide.is_empty():
		var nah := INF; var nase := Vector2(-sin(gier), -cos(gier)); var zz := z
		for x: Array in _meide:
			if not is_instance_valid(x[0]): continue
			var m := Vector2(x[0].global_position.x - p.x, x[0].global_position.z - p.z); var i: int = x[0].get_instance_id(); if m.length() > 3.5 or m.length() > nah: _meide_s.erase(i); continue
			var platz: float = x[1] + clampf(Vector2(zz.x - x[0].global_position.x, zz.z - x[0].global_position.z).length() - float(x[1]), 0.0, .30 * maxf(0.0, nase.dot(m.normalized())))          # laeuft er auf jemanden zu, ist die Nase ein ganzes Stueck naeher dran als die Mitte
			var q := herum(Vector2.ZERO, Vector2(z.x - p.x, z.z - p.z), m, platz, float(_meide_s.get(i, 0.0)), x[2] if x.size() > 2 else Vector2.ZERO); _meide_s[i] = q[1]; if q[1] != 0.0: nah = m.length(); z = p + Vector3(q[0].x, 0, q[0].y); halt = minf(halt, .02); v = maxf(v, 1.9 if nah < float(x[1]) * 1.3 else 1.3)
			if m.length() < float(x[1]) - .10 and tempo > .2: p -= Vector3(m.x, 0, m.y).normalized() * minf((float(x[1]) - .10 - m.length()), dt * .45)          # zu dicht dran: ein kleiner Schritt zur Seite
	z += _rand; var e := Vector2(z.x - p.x, z.z - p.z); var d := e.length()
	if d < halt or (v <= 0.0 and art in ["steh", "sitz", "schnueffel", "schuettel", "duck", "streichel"] and _aus_t <= 0.0):
		v = 0.0
		if _aus_t <= 0.0 and art in ["geh", "renn"]:
			art = "steh" if art == "geh" else "duck"; _still = 0.0; angekommen.emit()
	elif art in ["geh", "renn"] or _aus_t > 0.0: v = minf(v, sqrt(2.0 * (3.2 if art != "renn" else 6.0) * maxf(d - .06, 0.0)) + .25)
	# Drehen: im Stand auf der Stelle, im Lauf im Bogen
	var hin := gier
	if v > 0.0 and d > .02: hin = atan2(-e.x, -e.y)
	elif is_finite(richt) and absf(wrapf(richt - gier, -PI, PI)) > .5: hin = richt
	var w2 := wrapf(hin - gier, -PI, PI); var eng := absf(w2); var dv := clampf(w2 * 5.0, -1.0, 1.0) * clampf(2.4 + tempo * .55, 2.4, 5.5) * (1.8 if _aus_t > 0.0 else 1.7 if v > 3.0 and eng > .7 else 1.0); _dreh = move_toward(_dreh, dv if eng > .02 else 0.0, dt * 22.0)
	var dg := _dreh * dt; if absf(dg) > eng: dg = w2; _dreh = dg / maxf(dt, .001)
	gier = wrapf(gier + dg, -PI, PI)
	if eng > .6 and _aus_t <= 0.0: v *= clampf(1.5 - eng, .18 if tempo > .5 else 0.0, 1.0)
	var be := 14.0 if _aus_t > 0.0 else 9.0 if art == "renn" or tempo > 3.0 or v > 3.0 else 3.6; tempo = move_toward(tempo, v, be * (1.5 if v < tempo else 1.0) * dt); if tempo < .02 and v == 0.0: tempo = 0.0
	if tempo > 0.0:
		var ri := Vector3(-sin(gier), 0, -cos(gier)); if _aus_t > 0.0 and d > .05: ri = ri.slerp(Vector3(e.x, 0, e.y) / d, .75).normalized() if ri.dot(Vector3(e.x, 0, e.y) / d) > -.95 else Vector3(e.x, 0, e.y) / d
		var s := ri * minf(tempo * dt, maxf(d, .02) if fest else INF); _wand_t -= dt
		if _wand_t <= 0.0:
			_wand_t = .08 if _aus_t <= 0.0 else .02; var t := _frei(p, ri * (PLATZ + .45 + tempo * .10 if _aus_t <= 0.0 else PLATZ - .02 + tempo * .03));      # beim Ausweichen ist der Platz schon gemessen: bis dicht an die Wand
			_wand = t.normal if not t.is_empty() else Vector3.ZERO; _wand.y = 0.0
		if _wand != Vector3.ZERO and s.dot(_wand) < 0.0:
			var q := s - _wand.normalized() * s.dot(_wand.normalized()); s = q.normalized() * s.length() if q.length() > .0001 else Vector3.ZERO; var tw := atan2(-s.x, -s.z); gier = rotate_toward(gier, tw, dt * 5.0)
		p += s
	p.y = lerpf(p.y, _hoehe(p), 1.0 - exp(-dt * 22.0)) if absf(_hoehe(p) - p.y) < .5 else _hoehe(p); global_position = p; rotation.y = gier
## Beim Mitspieler: dem gemeldeten Ort weich hinterher, dazwischen mit dem gemeldeten Tempo weiter
func _nachlaufen(dt: float) -> void:
	var f := _fern; f.t += dt; var vor := Vector3(-sin(f.g), 0, -cos(f.g)) * float(f.v) * minf(f.t, .35); var z: Vector3 = f.p + vor; var p := global_position; var e := z - p; e.y = 0.0; var d := e.length()
	if d > 6.0: setze(z, f.g); _fern = f; return
	var n := p + e * (1.0 - exp(-dt * 7.0)); var dl := Vector2(n.x - p.x, n.z - p.z).length() / maxf(dt, .001); tempo = lerpf(tempo, dl if dl > .06 else 0.0, 1.0 - exp(-dt * 10.0)); if tempo < .04: tempo = 0.0
	var g := lerp_angle(gier, f.g, 1.0 - exp(-dt * 9.0)); _dreh = lerpf(_dreh, wrapf(g - gier, -PI, PI) / maxf(dt, .001), .3); gier = wrapf(g, -PI, PI); n.y = _hoehe(n); global_position = n; rotation.y = gier

# ================================================================ Fahrzeuge: immer rechtzeitig weg
## Alle Fahrzeuge in der Naehe als [Ort (Mitte der Front), Tempo, halbe Breite, Laenge nach hinten]
func _verkehr() -> Array:
	var o := []; var l: Variant = _sys("life"); if not (l is Object and is_instance_valid(l)): return o
	var vk: Variant = l.get("verkehr"); if not is_instance_valid(vk): return o
	var p := global_position
	for h: Array in vk.hindernisse:
		if int(h[4]) == 3 or absf(float(h[3]) - p.y) > 2.5 or absf(h[0].x - p.x) > 45.0 or absf(h[0].y - p.z) > 45.0: continue
		o.append([h[0] + (h[1] as Vector2).normalized() * .9, h[1], .45 if int(h[4]) == 0 else 1.0, 1.9 if int(h[4]) == 0 else 4.5])
	for w: Object in vk.wagen: if absf(w.p.x - p.x) < 45.0 and absf(w.p.z - p.z) < 45.0 and absf(w.p.y - p.y) < 2.5: o.append([Vector2(w.p.x, w.p.z) + w.h * w.bug, w.h * w.v, w.breit * .5, w.bug + w.heck])
	return o
func _fahrzeuge(dt: float) -> void:
	_aus_t = maxf(0.0, _aus_t - dt); _gef_t -= dt; if _gef_t > 0.0: return
	_gef_t = .05; var p := Vector2(global_position.x, global_position.z); var eng := 9.0; var weg := Vector2.ZERO; var druck_weg := Vector2.ZERO; var seit := 0.0; var halb := 0.0
	for h: Array in _verkehr():
		var q: Vector2 = h[0]; var ve: Vector2 = h[1]; var sp := ve.length(); var r := float(h[2]) + .50; var e := p - q
		if sp > .6:
			var d := ve / sp; var vor := e.dot(d); var n := Vector2(-d.y, d.x); var quer := e.dot(n); var breit := r + .35 + minf(sp * .035, .55)       # je schneller, desto mehr Platz
			if vor > -float(h[3]) - .4 and vor < sp * 1.7 + 2.0 and absf(quer) < breit:
				var zeit := maxf(vor, 0.0) / sp
				if zeit < eng: eng = zeit; seit = absf(quer); halb = float(h[2]); weg = n * (1.0 if quer >= 0.0 else -1.0) * (breit + .35 - absf(quer))
			if vor > -float(h[3]) and vor < .35 and absf(quer) < r: druck_weg += n * (1.0 if quer >= 0.0 else -1.0) * (r - absf(quer))
		elif e.length() < float(h[2]) + .32: druck_weg += e.normalized() * (float(h[2]) + .32 - e.length()) * .3
	if weg != Vector2.ZERO:
		var z := Vector3(weg.x, 0, weg.y)
		var wand := _frei(global_position, z + z.normalized() * PLATZ)
		if not wand.is_empty():                                                                                         # Wand auf dieser Seite: daran druecken, wenn das reicht. Vor dem Fahrzeug hinueber laeuft er nur, wenn es sonst zu eng waere und Zeit ist
			var luft := Vector2(wand.position.x - global_position.x, wand.position.z - global_position.z).length() - PLATZ
			if seit + luft < halb + .38 and eng > .8 and _frei(global_position, -z.normalized() * (seit + halb + 1.2)).is_empty(): z = -z.normalized() * (seit + halb + .8)
			else: z = z.normalized() * maxf(luft, 0.0)
		_aus = global_position + z; _aus_t = .45; if art in ["sitz", "schnueffel", "streichel"]: _still = 0.0
	if druck_weg != Vector2.ZERO: global_position += Vector3(druck_weg.x, 0, druck_weg.y)                                # letzte Sicherung: niemand faehrt durch ihn durch
	# Wer zu Fuss in ihn hineinlaeuft, dem macht er Platz
	_rand = Vector3.ZERO; if not (is_instance_valid(Game.fuss) and Game.zu_fuss()) or not art in ["steh", "sitz", "schnueffel", "geh", "folge"]: return
	var e := global_position - Game.fuss.global_position; e.y = 0.0; if e.length() > .55 or e.length() < .01: return
	_rand = e.normalized() * (.70 - e.length())
	if art in ["steh", "sitz", "schnueffel"]: _aus = global_position + _rand; _aus_t = maxf(_aus_t, .12)

# ================================================================ Koerper und Stimme
func _koerper(dt: float) -> void:
	var l := leib; var stolz := art == "streichel"; var lauf := tempo > .05; var h := "steh"
	if not lauf and _aus_t <= 0.0:
		match art:
			"sitz", "streichel": h = "sitz"
			"duck", "versteck": h = "duck" if mut < .75 or art == "duck" else "sitz"
			"schnueffel", "schuettel": h = art
	_puste = move_toward(_puste, 1.0 if tempo > 3.0 else 0.0, dt * (.22 if tempo > 3.0 else .07)); var an := 1.0 - _mut
	l.haltung = h; l.tempo = tempo; l.dreh = _dreh; l.angst = clampf(maxf(an, .75 if h == "duck" else 0.0) + (.35 if _aus_t > 0.0 else 0.0), 0.0, 1.0); l.zitter = clampf((an - .15) * 1.3, 0.0, 1.0) * (1.0 if not lauf else .15) if h != "steh" else clampf((an - .4), 0.0, .6) * (0.0 if lauf else 1.0)
	l.freude = move_toward(l.freude, clampf((1.0 if stolz else .78 if art == "folge" else .45) - an * 1.4, 0.0, 1.0), dt * .8); l.hechel = move_toward(l.hechel, clampf(maxf(_puste, .85 if stolz and _still > 1.8 and _mut > .5 else 0.0) * (0.0 if h in ["schnueffel", "schuettel"] else 1.0), 0.0, 1.0), dt * 1.6)
	l.druck = move_toward(l.druck, 1.0 if stolz and _still > .9 else 0.0, dt * 1.4); l.blick = _blick
	# Weit weg seltener rechnen
	_bild += 1; _takt_dt += dt; var k := get_viewport().get_camera_3d(); var weit := k.global_position.distance_to(global_position) if k else 0.0; l.visible = weit < 180.0
	var jede := 1 if weit < 35.0 else 2 if weit < 70.0 else 4
	if l.visible and _bild % jede == 0: l.takt(_takt_dt); _takt_dt = 0.0
	elif not l.visible: _takt_dt = 0.0; l.neu()
	if l.hechel > .35 and weit < 25.0:
		if _hecheln == null: _hecheln = Sfx.loop("hund_hechel", self); if _hecheln: _hecheln.position = Vector3(0, .55, -.35)
	elif _hecheln and l.hechel < .2: _hecheln.queue_free(); _hecheln = null
