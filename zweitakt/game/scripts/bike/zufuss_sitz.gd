extends Node
## SITZEN, TRAGEN, ESSEN, TRINKEN: alles, was die Figur im McDonald's mit Stuhl, Bank, Tablett und Essen macht. Der eigene Spieler: Game.fuss.sitz (zufuss.gd legt ihn an). Mitspieler: Sitz.new(), .gang setzen, je Bild takt(dt) vor gang.bild(dt).
##   setzen(p) -> bool      p = Zeile aus mcd.platz(nr). Er geht hin, zieht den Stuhl heraus, setzt sich und rueckt heran, oder rutscht auf der Bank an seinen Platz
##   aufstehen() -> bool    rueckt zurueck, steht auf, schiebt den Stuhl heran und geht zum Gang · sitzt() · phase "" | "hin" | "setzt" | "sitzt" | "auf"
##   gleich_da(p)           sitzt sofort (Mitspieler, die schon sassen) · weg() alles loslassen, Stuhl zurueck (Sturz, Teleport)
##   platz_machen(blick)    je Bild aufrufen, solange ihm jemand etwas auf den Tisch stellt: Haende auf die Beine, Blick dorthin; danach von selbst wie vorher
##   Signal fertig(was): "setzen" "aufstehen" "nimm" "leg_ab" "trage" "biss" "tippen"
## BEWEGUNG: echte Aufnahmen (assets/models/figuren/sitzen.bin, gerechnet von tools/sitz_daten.py; Quelle CMU Graphics Lab Motion Capture Database). Drei Ebenen:
##   1 Koerper: Becken faehrt vom Stand auf die Sitzflaeche (Verlauf aus der Aufnahme, Anfang und Ende aus dem Raum) · 2 Oberkoerper: Ruhe, beissen, trinken · 3 Haende und Fuesse stehen an echten Punkten (IK)
## Die Fuesse gehoeren weiter zufuss_gang.gd (_fp in der Welt): sie rutschen nie, jeder Schritt hebt ab und setzt auf.
signal fertig(was: String)
const Gang := preload("res://scripts/bike/zufuss_gang.gd")
const DATEI := "res://assets/models/figuren/sitzen.bin"
const UEBER := .085                          ## Hueftgelenk ueber der Sitzflaeche (m)
const HINTEN := .06                          ## Hueftgelenk hinter der Sitzmitte (m)
const STEH := .36                            ## so weit steht er vor der Stelle, auf die er sich setzt (m)
const WEIT := .42; const SCHRAEG := .38      ## Stuhl zum Einsteigen: so weit zurueck (m), so weit zur Seite gedreht (rad)
const GRIFF_OBEN := Vector3(0, .884, .280)   ## Griffbuegel des Stuhls (Stuhlraum, -Z = Blick)
static var _c := {}
var gang: RefCounted; var z: Node3D = null; var phase := ""; var p := {}
var stuhl_setze := Callable()                ## func(nr: int, x: Transform3D): mcd.stuhl_setze
var stuhl_ruhe := Callable()                 ## func(nr: int) -> Transform3D
var bo := Vector3.ZERO; var bg := 0.0        ## Becken (Hueftmitte) in der Welt, Blick
var schau_zu := Vector3.INF                  ## dorthin schaut er im Sitzen (Welt), INF = geradeaus und umher
var _k := false                              ## der Koerper gehoert mir (sitzt oder ist auf dem Weg dorthin), sonst laeuft zufuss_gang.gd
var _plan: Array[Dictionary] = []; var _z := PackedVector4Array(); var _y0 := 0.0; var _zeit := 0.0
var _stuhl_x := Transform3D(); var _seite := 1.0; var _hoch := .45; var _lehn := 0.0; var _roll := 0.0; var _kopf := Vector2.ZERO; var _ruhe_t := 0.0; var _ruhe_k := 0.0
var _tr: Array[Dictionary] = [{}, {}]        ## laufende Schritte der Fuesse
var _h := {l = {}, r = {}}                   ## Haende: {ziel Callable -> Transform3D, k, soll, sek, von, u, usek, f, pol, bogen}

func _init() -> void: name = "sitz"; add_to_group("sitz"); _laden()
## Stuehle ruecken geht ueber mcd.gd (Gruppe "mcd"), wenn niemand etwas anderes gesagt hat
func _verbinde_stuehle() -> void:
	if stuhl_setze.is_valid() or not is_inside_tree(): return
	var m := get_tree().get_first_node_in_group("mcd"); if m and m.has_method("stuhl_setze"): stuhl_setze = m.stuhl_setze; stuhl_ruhe = m.stuhl
static func _laden() -> void:
	if not _c.is_empty(): return
	Gang._laden(); var b := FileAccess.get_file_as_bytes(DATEI); if b.size() < 16: push_error("Bewegungsdaten fehlen: " + DATEI); return
	var n := b.decode_u32(4); var k: Dictionary = JSON.parse_string(b.slice(8, 8 + n).get_string_from_utf8()); var o := Gang._d.size() / Gang.ZAHL; Gang._d.append_array(b.slice(8 + n).to_vector4_array())
	for c: Dictionary in k.clips: c.ab = int(c.ab) + o; c.n = int(c.n); _c[str(c.name)] = c
static func _bild(name_: String, t: float, kreis := false) -> PackedVector4Array:
	var y := PackedVector4Array(); y.resize(Gang.ZAHL); var c: Dictionary = _c[name_]; Gang._dazu(y, c.ab, c.n, fposmod(t, c.n) if kreis else clampf(t, 0.0, c.n - 1.0), 1.0, kreis); return y
static func _weich(a: float, b: float, dt: float, k: float) -> float: return lerpf(a, b, 1.0 - exp(-dt * k))
static func _vor(g: float) -> Vector3: return Basis(Vector3.UP, g) * Vector3.FORWARD
static func _flach(v: Vector3) -> Vector3: return Vector3(v.x, 0, v.z)
static func _g(v: Vector3) -> float: return atan2(-v.x, -v.z)

# ================================================================ Von aussen
func sitzt() -> bool: return phase == "sitzt"
func an() -> bool: return phase != ""
func _bereit() -> bool: return gang != null and gang.r != null and is_instance_valid(gang.r)
func setzen(platz: Dictionary) -> bool:
	if phase != "" or not _bereit() or platz.is_empty(): return false
	_verbinde_stuehle(); p = platz; phase = "hin"; _hoch = float(p.get("hoch", .45)); _y0 = (p.ort as Vector3).y; _plan.clear(); gang.haltung = _haltung
	if str(p.art) == "bank": _plan_bank()
	else: _plan_stuhl()
	return true
## mit = das Tablett, das er mitnimmt (oder null, dann bleibt es stehen). Ist er noch beim Hinsetzen, steht er gleich danach wieder auf
func aufstehen(mit: Node3D = null) -> bool:
	if not _bereit() or phase == "" or phase == "auf": return false
	if phase != "sitzt": _gleich_auf = [mit]; return true
	phase = "auf"; _plan.clear(); mahl = null; _haende_frei(); _plan.append({f = func(_dt: float, s: Dictionary) -> bool: return _tun.is_empty() or _helm_hoch or s.t > 7.0})          # ist der Helm auf dem Weg zum Kopf, schiebt er sich schon zurueck
	if str(p.art) == "bank": _plan_bank_auf(mit)
	else: _plan_stuhl_auf(mit)
	return true
var _gleich_auf := []
## Will schon wieder aufstehen, bevor er sitzt: auf dem Weg dreht er um (Stuhl wieder hin), faellt er gerade auf den Sitz, steht er danach ohne Heranruecken wieder auf
func _anders_ueberlegt() -> void:
	if phase == "hin":
		_gleich_auf.clear(); _plan.clear(); phase = "auf"; gang.beuge = 0.0; gang.hocke = 0.0; var o := _flach(gang.ort)
		if _hat_stuhl() and _stuhl_x.origin.distance_to(_stuhl_ruht().origin) > .03:
			var c := _stuhl_ruht(); var hand := "l" if _seite > 0.0 else "r"; var neben := c.origin + c.basis.x * _seite * .43 - _vor(p.gier) * .54
			_plan.append({f = _s_gehe, weg = [neben], gier = float(p.gier) + _seite * .15, v = 1.1, seit = true, eng = .06}); _plan.append({f = _s_zieh, hand = hand, x0 = _stuhl_x, x1 = c, sek = .40, tief = p.get("lehne", true) == false}); _plan.append(_rufe(func() -> void: _frei(hand, .4)))
		elif str(p.art) == "bank" and o.distance_to(_flach(p.gang)) > .35:
			var w: Array = [_flach(p.gang)]; var q: Array = p.get("weg", []); for i in range(q.size() - 1): if _flach(q[i]).distance_to(_flach(p.gang)) < o.distance_to(_flach(p.gang)): w.push_front(_flach(q[i]))
			_plan.append({f = _s_gehe, weg = w, gier = _g(_flach(p.gang) - o), v = 1.3, eng = .2})
		_plan.append(_rufe(_steht_da))
	elif phase == "setzt" and not _plan.is_empty() and _plan[0].f != _s_setz: var mit: Variant = _gleich_auf[0]; _gleich_auf.clear(); _plan.clear(); phase = "sitzt"; aufstehen(mit if is_instance_valid(mit) else null)
## Was er gerade isst, zuruecklegen, dann den Helm holen
func _haende_frei() -> void:
	_ewil = 0.0; gang.r.mund = 0.0; if _stueck and is_instance_valid(_stueck): _stueck.queue_free()
	_stueck = null
	if helm_liegt and is_instance_valid(helm_liegt) and not helm_ist_ab(): _tun.clear(); for h: String in ["l", "r"]: _frei(h, .3)          # noch auf dem Kopf: lassen
	if helm_liegt and is_instance_valid(helm_liegt) and not helm_ist_ab(): helm_liegt.queue_free(); helm_liegt = null
	if helm_liegt == null or _gehalten(helm_liegt).is_empty():
		_tun.clear(); if not _iss.is_empty():
			if _gehalten(_iss.k).is_empty(): _essen_weg(); for h: String in ["l", "r"]: _frei(h, .3)
			else: _zurueck()
		else: for h: String in ["l", "r"]: _frei(h, .3)
	elif helm_liegt: _tun.clear(); _helm_hoch = false          # noch in den Haenden: gleich wieder auf den Kopf
	helm_aufsetzen()
func gleich_da(platz: Dictionary) -> void:
	if not _bereit(): return
	_verbinde_stuehle(); p = platz; _hoch = float(p.get("hoch", .45)); _y0 = (p.ort as Vector3).y; _plan.clear(); gang.haltung = _haltung; _k = true; _stuhl(_stuhl_sitz()); bg = p.gier; bo = _sitz_ort(_platz_ort(), bg); _rahmen(); for i in 2: _fuss_hin(i, _fuss_platz(i, bo, bg), bg)
	gang._mz = 0.0; _z = _bild("ruhe1", 0.0); phase = "sitzt"
func weg() -> void:
	if phase != "" and _hat_stuhl() and stuhl_ruhe.is_valid(): _stuhl(stuhl_ruhe.call(int(p.stuhl)))
	_essen_weg(); _tun.clear(); _traegt.clear(); mahl = null; _tipp = {}; _gleich_auf.clear(); _vorn = 0.0; _vv = 0.0; _dreh = 0.0; _seit = 0.0; _seit_soll = 0.0; _nicht_vor = false; _ew = 0.0; _ew0 = 0.0; if _karte and is_instance_valid(_karte): _karte.queue_free()
	_karte = null; if helm_liegt and is_instance_valid(helm_liegt): helm_liegt.queue_free()
	helm_liegt = null; if _bereit(): gang.r.helm_ab(false); gang.r.mund = 0.0
	_plan.clear(); phase = ""; _k = false; p = {}; _h = {l = {}, r = {}}; _tr = [{}, {}]
	if gang: gang.haltung = Callable(); gang.greif = {}; gang.beuge = 0.0; gang.hocke = 0.0
	_mein.clear(); _sag("weg")

## Hauptmenue mitten im Sitzen: Stuhl zurueck, Angebissenes wieder aufs Tablett. Sonst haengt es noch in der Luft, wenn er weiterspielt
func _exit_tree() -> void:
	if not Game.in_menu: return
	_essen_weg(); if phase != "" and _hat_stuhl() and stuhl_ruhe.is_valid() and stuhl_setze.is_valid(): _stuhl(stuhl_ruhe.call(int(p.stuhl)))

# ================================================================ Der Plan: ein Schritt nach dem anderen
## Je Bild einmal, VOR gang.bild(dt)
func takt(dt: float) -> void:
	if not _bereit(): return
	dt = clampf(dt, .0005, .05); _zeit += dt
	if not _plan.is_empty():
		var s := _plan[0]; if not s.has("t"): s.t = 0.0; if s.has("an"): (s.an as Callable).call(s)
		s.t += dt; if (s.f as Callable).call(dt, s): _plan.pop_front()
	elif phase == "sitzt": _ruhe(dt)
	if not _gleich_auf.is_empty(): _anders_ueberlegt()
	var schnell := 1.4 if phase == "auf" and not _tun.is_empty() else 1.0          # jetzt eilt es ihm
	if not _tun.is_empty():
		var s := _tun[0]; if not s.has("t"): s.t = 0.0
		s.t += dt * schnell; if (s.f as Callable).call(dt * schnell, s) and not _tun.is_empty() and _tun[0] == s: _tun.pop_front()
	_platz(dt); _tippen(dt); _dinge(dt); _haende(dt); if _k: _rahmen()
func _rahmen() -> void: gang.ort = Vector3(bo.x, _y0, bo.z); gang.gier = bg; gang.v = 0.0
func _sag(was: String) -> void: fertig.emit(was)
func _rufe(f: Callable) -> Dictionary: return {f = func(_dt: float, _s: Dictionary) -> bool: f.call(); return true}

# ---------------------------------------------------------------- Stuhl
func _hat_stuhl() -> bool: return int(p.get("stuhl", 0)) > 0
func _stuhl(x: Transform3D) -> void:
	_stuhl_x = x; if _hat_stuhl() and stuhl_setze.is_valid(): stuhl_setze.call(int(p.stuhl), x)
func _stuhl_ruht() -> Transform3D: return stuhl_ruhe.call(int(p.stuhl)) if _hat_stuhl() and stuhl_ruhe.is_valid() else Transform3D(Basis(Vector3.UP, p.gier), p.ort)
func _stuhl_sitz() -> Transform3D: return Transform3D(Basis(Vector3.UP, p.gier), p.ort)
func _stuhl_weit() -> Transform3D: var x := _stuhl_ruht(); return Transform3D(Basis(Vector3.UP, float(p.gier) - _seite * SCHRAEG), x.origin - _vor(p.gier) * WEIT)
func _sitz_ort(o: Vector3, g: float) -> Vector3: var q := o - _vor(g) * HINTEN; q.y = _y0 + _hoch + UEBER; return q
## Steht der Tisch weit weg von der Bank, sitzt er weiter vorn auf der Kante, sonst kommt er nicht ans Tablett
func _platz_ort() -> Vector3:
	if _hat_stuhl() or not p.has("tisch_gr"): return p.ort
	var f := _vor(p.gier); return (p.ort as Vector3) + f * clampf(_flach((p.tisch_ort as Vector3) - p.ort).dot(f) - float(p.tisch_gr.y) * .5 - .44, 0.0, .10)
## Auf welcher Seite ist mehr Platz zum Einsteigen? +1 rechts vom Sitzenden
func _freie_seite(x: Transform3D) -> float:
	var weit := [0.0, 0.0]; if gang.r.is_inside_tree():
		var q := PhysicsRayQueryParameters3D.new(); q.collision_mask = 2; var sp: PhysicsDirectSpaceState3D = gang.r.get_world_3d().direct_space_state
		for i in 2: q.from = x * Vector3((.24 if i == 1 else -.24), .30, .12); q.to = q.from + x.basis.x * (1.2 if i == 1 else -1.2); var t := sp.intersect_ray(q); weit[i] = 1.2 if t.is_empty() else q.from.distance_to(t.position)
	var l: Vector3 = x.affine_inverse() * (gang.ort as Vector3); return (1.0 if l.x >= 0.0 else -1.0) if absf(weit[1] - weit[0]) < .12 else 1.0 if weit[1] > weit[0] else -1.0

func _plan_stuhl() -> void:
	var c := _stuhl_ruht(); _stuhl_x = c; _seite = _freie_seite(c); var re := c.basis.x * _seite; var f := _vor(p.gier); var w := _stuhl_weit(); var gw := w.basis.get_euler().y; var hand := "l" if _seite > 0.0 else "r"; var hocker: bool = p.get("lehne", true) == false
	if _belegt(hand) and not _belegt("l" if hand == "r" else "r"): _tun.append({f = _t_wechsel, h = hand})
	var neben := c.origin + re * .43 - f * .54; var steh := _flach(_sitz_ort(w.origin, gw)) + _vor(gw) * STEH
	_plan.append({f = _s_gehe, weg = [neben], gier = float(p.gier) + _seite * .30, v = 1.35, eng = .16})
	_plan.append({f = _s_zieh, hand = hand, x0 = c, x1 = w, sek = .50, tief = hocker})
	_plan.append({f = _s_gehe, weg = [c.origin + re * .46 - f * .16, steh], gier = gw, v = .95, seit = true, an = func(_s: Dictionary) -> void: _frei(hand, .45)})
	_plan.append({f = _s_setz, o = w.origin, gier = gw})
	_plan.append({f = _s_rueck, x0 = w, x1 = _stuhl_sitz(), n = 2})
	_plan.append(_rufe(_sitzt_da))
func _plan_stuhl_auf(mit: Node3D = null) -> void:
	var c := _stuhl_ruht(); var w := _stuhl_weit(); var gw := w.basis.get_euler().y; var hand := "l" if _seite > 0.0 else "r"; var re := c.basis.x * _seite; var f := _vor(p.gier); var neben := c.origin + re * .43 - f * .54; var hocker: bool = p.get("lehne", true) == false
	var noch := _stuhl_x.origin.distance_to(w.origin); if noch > .05: _plan.append({f = _s_rueck, x0 = _stuhl_x, x1 = w, n = 2 if noch > .2 else 1})
	_plan.append({f = _s_auf, gier = gw})
	if mit: _plan.append({f = _s_heran, k = mit}); _plan.append_array(_s_tablett(mit))
	_plan.append({f = _s_gehe, weg = [c.origin + re * .46 - f * .16, neben], gier = float(p.gier) + _seite * .15, v = .95, seit = true})
	_plan.append({f = _s_schub, x0 = w, x1 = c, sek = .55} if mit else {f = _s_zieh, hand = hand, x0 = w, x1 = c, sek = .45, tief = hocker})
	_plan.append({f = _s_gehe, weg = [_flach(p.gang)], gier = _g(_flach(p.gang) - neben) if _flach(p.gang).distance_to(_flach(neben)) > .3 else float(p.gier) + _seite * 1.2, v = 1.3, eng = .2, an = func(_s: Dictionary) -> void: _frei(hand, .60)})
	_plan.append(_rufe(_steht_da))

# ---------------------------------------------------------------- Bank
## Einstieg: Kante der Bank, an die er vom Gang her kommt. Dort setzt er sich mit dem Gesicht zum Gang und rutscht dann an seinen Platz
func _bank_ein() -> Dictionary:
	var w: Array = p.get("weg", []); var e: Vector3 = p.get("einstieg", p.ort); var von: Vector3 = w[-2] if w.size() > 1 else p.gang; var d := _flach(von - e); if d.length() < .05: d = _vor(p.gier)
	d = d.normalized(); var a := wrapf(_g(d) - float(p.gier), -PI, PI); a = clampf(a, -PI * .5, PI * .5); if absf(a) < .30: a = 0.0          # fast gerade davor: gleich in Blickrichtung
	var g := wrapf(float(p.gier) + a, -PI, PI); var o := _flach(e) - _vor(g) * (.15 * absf(sin(a)) + HINTEN * .3) - _vor(p.gier) * HINTEN * cos(a); var s := _flach(e - p.ort).dot(_vor(p.gier)); o -= _vor(p.gier) * s * cos(a); o.y = _y0 + _hoch + UEBER
	if p.has("tisch_gr") and absf(sin(a)) > .7: o -= _vor(p.gier) * clampf(.31 - (_flach((p.tisch_ort as Vector3) - o).dot(_vor(p.gier)) - float(p.tisch_gr.y) * .5), 0.0, .08)          # der Tisch steht gleich daneben: so weit es die Lehne erlaubt weg davon, sonst steckt der Arm darin
	return {be = o, g = g, steh = _flach(o) + _vor(g) * STEH}
func _plan_bank() -> void:
	var e := _bank_ein(); var w: Array = []; var q: Array = p.get("weg", []); for i in q.size() - 1: w.append(_flach(q[i]))
	w.append(e.steh); _plan.append({f = _s_gehe, weg = w, gier = e.g, v = 1.35, dreh = .34})
	_plan.append({f = _s_setz, be = e.be, gier = e.g})
	_plan.append({f = _s_rutsch, be = _sitz_ort(_platz_ort(), p.gier), gier = p.gier})
	_plan.append(_rufe(_sitzt_da))
func _plan_bank_auf(mit: Node3D = null) -> void:
	var e := _bank_ein(); if mit: _plan.append_array(_s_tablett(mit))          # auf der Bank nimmt er es gleich in die Haende und rutscht damit hinaus
	_plan.append({f = _s_rutsch, be = e.be, gier = e.g}); _plan.append({f = _s_auf, gier = e.g})
	var w: Array = []; var q: Array = p.get("weg", []); for i in range(q.size() - 2, -1, -1): w.append(_flach(q[i]))
	w.append(_flach(p.gang)); _plan.append({f = _s_gehe, weg = w, gier = _g(_flach(p.gang) - e.steh), v = 1.3, eng = .2}); _plan.append(_rufe(_steht_da))

## Steht er zu weit weg vom Tablett, macht er erst einen kleinen Schritt an den Tisch
func _s_heran(dt: float, s: Dictionary) -> bool:
	if not is_instance_valid(s.k): return true
	if not s.has("weg"): var f := _vor(p.gier); var weit := _flach((s.k as Node3D).global_position - gang.ort).dot(f) - .37; if weit < .04: return true
	if not s.has("weg"): var f := _vor(p.gier); s.weg = [_flach(gang.ort) + f * (_flach((s.k as Node3D).global_position - gang.ort).dot(f) - .37)]; s.gier = float(p.gier); s.v = .75; s.seit = true; s.eng = .03
	return _s_gehe(dt, s)
## Tablett aufnehmen, dann erst losgehen (oder auf der Bank hinausrutschen)
func _s_tablett(k: Node3D) -> Array[Dictionary]:
	return [{f = func(_dt: float, s: Dictionary) -> bool:
		gang.v = 0.0; if not s.has("los"): s.los = true; trage(k)
		return _tun.is_empty() or s.t > 3.0}]
func _s_schub(_dt: float, s: Dictionary) -> bool: gang.v = 0.0; _stuhl((s.x0 as Transform3D).interpolate_with(s.x1, smoothstep(0.0, s.sek, s.t))); return s.t > s.sek * .8 and (s.t >= s.sek)
func _sitzt_da() -> void:
	phase = "sitzt"; _ruhe_t = 0.0; _da_t = 0.0; _sag("setzen")
	if not _gleich_auf.is_empty(): var mit: Variant = _gleich_auf[0]; _gleich_auf.clear(); aufstehen(mit if is_instance_valid(mit) else null)
var _da_t := 0.0
func _steht_da() -> void:
	phase = ""; p = {}; gang.haltung = Callable(); if _traegt.is_empty(): gang.beuge = 0.0
	for h: String in ["l", "r"]: _frei(h, .2)
	_sag("aufstehen")

# ================================================================ Schritte
## Gehen auf kurzem Weg. seit = Blick bleibt, er tritt zur Seite. dreh = so weit vor dem Ziel dreht er sich schon um
func _s_gehe(dt: float, s: Dictionary) -> bool:
	var o: Vector3 = gang.ort; var w: Array = s.weg; while w.size() > 1 and _flach(w[0] - o).length() < .24: w.pop_front()
	var e := _flach(w[0] - o); var d := e.length(); var rest := d; for i in range(1, w.size()): rest += _flach(w[i] - w[i - 1]).length()
	var vi: float = s.get("vi", maxf(gang.v, 0.0)); vi = move_toward(vi, minf(s.v, sqrt(2.0 * 2.2 * rest) + .04), dt * 3.2); s.vi = vi; if d > .0005: o += e / d * minf(vi * dt, d)
	o.y = lerpf(o.y, _y0, 1.0 - exp(-dt * 14.0)); gang.ort = o; var seit: bool = s.get("seit", false); var zu: float = s.gier if seit or rest < float(s.get("dreh", .16)) else _g(e); var a := wrapf(zu - gang.gier, -PI, PI)
	var dm := 3.6 if _traegt.any(func(q: Dictionary) -> bool: return q.hs.size() > 1) else 4.8          # mit dem Tablett ruhiger drehen
	var dw: float = lerpf(s.get("dw", 0.0), clampf(a * 7.0, -dm, dm), 1.0 - exp(-dt * 13.0)); s.dw = dw; gang.gier = wrapf(gang.gier + dw * dt, -PI, PI); var recht := _vor(gang.gier).dot(e / d) if d > .01 else 0.0; gang.v = vi * clampf(recht * 1.4, 0.0, 1.0) if not seit and rest > .03 else 0.0
	var still: bool = not gang._schw[0] and not gang._schw[1]; return rest < maxf(.02, float(s.get("eng", .02)) if w.size() == 1 and s.has("eng") else .02) and absf(a) < .12 and (still or s.has("eng")) or s.t > 4.0
## Hand an den Griffbuegel, Stuhl von x0 nach x1 ziehen oder schieben
func _s_zieh(dt: float, s: Dictionary) -> bool:
	var tief: bool = s.tief; var hin := .64 if tief else .32          # zum Hocker hinunter braucht er laenger
	if not s.has("los"): s.los = true; var l := Vector3(0, .44, .16) if tief else GRIFF_OBEN; _hand(s.hand, func() -> Transform3D: return _am_stuhl(s.hand, l), hin, "lenker", Vector3((-.5 if s.hand == "l" else .5), -.4, .7))
	var u := smoothstep(hin * .9, hin * .9 + float(s.sek), s.t); _stuhl((s.x0 as Transform3D).interpolate_with(s.x1, u)); var h: Vector3 = _stuhl_x * GRIFF_OBEN; var a := wrapf(_g(h - gang.ort) - gang.gier, -PI, PI)
	_mindest = .80 if tief else .20; _knie = .42 if tief else .06; gang.gier = wrapf(gang.gier + clampf(a, -.45, .45) * minf(1.0, dt * 2.2), -PI, PI); gang.v = 0.0
	if s.t < hin * .9 + float(s.sek): return false
	return true
## Hand von oben um den Buegel, Finger nach vorn unten
func _am_stuhl(h: String, l: Vector3) -> Transform3D:
	var x := _stuhl_x; var g := 1.0 if h == "r" else -1.0; var la := (x.basis * Vector3(0, -.45, -.9)).normalized(); var qu := x.basis.x * g; qu = (qu - la * qu.dot(la)).normalized(); return Transform3D(Basis(la, qu, la.cross(qu)), x * (l + Vector3(g * .03, .0, 0)))
## Hand seitlich an der Sitzschale (Stuhl) oder neben dem Bein auf der Bank
func _am_sitz(h: String) -> Transform3D:
	var g := 1.0 if h == "r" else -1.0
	if _hat_stuhl(): var x := _stuhl_x; var la := (x.basis * Vector3(-g * .15, -.95, -.25)).normalized(); var qu := x.basis.z; qu = (qu - la * qu.dot(la)).normalized(); return Transform3D(Basis(la, qu, la.cross(qu)), x * Vector3(g * .215, _hoch - .03, -.06))
	return Transform3D()

func _an_koerper(t: float) -> void:
	var alt: Transform3D = gang.r.global_transform; bo = alt * (gang.r.P[0] as Vector3); bg = gang.gier; _k = true; _rahmen(); gang.merke(alt, t); gang.r.global_transform = gang.lage(); gang.beuge = 0.0; gang.hocke = 0.0
	for i in 2: _tr[i] = {}; gang._schw[i] = false; gang._fp[i].y = gang._zy[i]
## Hinsetzen: Becken von dort, wo er steht, auf die Sitzflaeche
func _s_setz(dt: float, s: Dictionary) -> bool:
	if not s.has("c"):
		phase = "setzt"; s.c = "setzen1" if randf() < .6 else "setzen2"; s.i = 0.0; _an_koerper(.48); s.b0 = bo; s.g0 = bg; s.be = s.get("be", _sitz_ort(s.get("o", Vector3.ZERO), s.gier)); s.a0 = Gang._d[int(_c[s.c].ab) * Gang.ZAHL]; s.a1 = Gang._d[(int(_c[s.c].ab) + int(_c[s.c].n) - 1) * Gang.ZAHL]
		if _tisch_nah(s.be, s.gier): for h: String in ["l", "r"]: _hand(h, _am_bein.bind(h), .40, "", _bein_pol(h))
	var n: int = _c[s.c].n - 1; s.i = minf(float(s.i) + dt * 30.0 * 1.12, n); var u: float = float(s.i) / n; _z = _bild(s.c, s.i); var a0: Vector4 = s.a0; var a1: Vector4 = s.a1; var b0: Vector3 = s.b0; var be: Vector3 = s.be
	var ky := clampf((a1.y - _z[0].y) / (a1.y - a0.y), -.2, 1.05); var kz := clampf((_z[0].z - a0.z) / (a1.z - a0.z), -.05, 1.05); kz = lerpf(kz, 1.0, smoothstep(.75, 1.0, u)); ky = lerpf(ky, 0.0, smoothstep(.8, 1.0, u))
	bo = Vector3(lerpf(b0.x, be.x, kz), be.y + (b0.y - be.y) * maxf(ky, 0.0), lerpf(b0.z, be.z, kz)); bg = lerp_angle(s.g0, s.gier, smoothstep(0.0, .45, u)); _lehn = lerpf(.62, 1.0, smoothstep(.55, .95, u)); return u >= .86
func _s_auf(dt: float, s: Dictionary) -> bool:
	if not s.has("c"):
		s.c = "auf1" if randf() < .6 else "auf2"; s.i = 0.0; s.b0 = bo; s.a0 = Gang._d[int(_c[s.c].ab) * Gang.ZAHL]; s.a1 = Gang._d[(int(_c[s.c].ab) + int(_c[s.c].n) - 1) * Gang.ZAHL]; gang.merke(gang.r.global_transform, .22)
		var m := (gang._fp[0] as Vector3).lerp(gang._fp[1], .5); s.be = _flach(m) - _vor(s.gier) * .10; s.be.y = _y0 + gang._huefte_steht(); for h: String in ["l", "r"]: _hand(h, _am_bein.bind(h, .17, .18), .34, "", _bein_pol(h))
	var n: int = _c[s.c].n - 1; s.i = minf(float(s.i) + dt * 30.0 * 1.05, n); var u: float = float(s.i) / n; _z = _bild(s.c, s.i); var a0: Vector4 = s.a0; var a1: Vector4 = s.a1; var b0: Vector3 = s.b0; var be: Vector3 = s.be
	var ky := clampf((_z[0].y - a0.y) / (a1.y - a0.y), 0.0, 1.05); var kz := clampf((a0.z - _z[0].z) / (a0.z - a1.z), -.05, 1.05); bo = Vector3(lerpf(b0.x, be.x, kz), lerpf(b0.y, be.y, ky), lerpf(b0.z, be.z, kz)); bg = lerp_angle(bg, s.gier, 1.0 - exp(-dt * 6.0)); _lehn = lerpf(1.0, .66, smoothstep(0.0, .35, u)); if u > (.94 if _tisch_nah(s.b0, s.gier) else .60) and not s.has("los"): s.los = true; for h: String in ["l", "r"]: _frei(h, .55)
	if u < .97: return false
	_an_gang(); return true
## Ab hier geht er wieder selbst: die Fuesse bleiben, wo sie sind
func _an_gang() -> void:
	var x: Transform3D = gang.r.global_transform; _k = false; gang.ort = Vector3(bo.x, _y0, bo.z); gang.gier = bg; gang._gier_alt = bg; gang._huefte = bo.y - _y0; gang.v = 0.0; gang._v = 0.0; gang._geht = false; gang._gk = 0.0
	for i in 2: _tr[i] = {}; gang._schw[i] = false; gang._u[i] = 0.0; gang._boden(i, gang._fp[i]); gang._fp[i].y = gang._zy[i]; gang._fy[i] = gang._zy[i]; gang._fn[i] = gang._zn[i]; gang._yr[i] = 0.0; gang._zeh[i] = 0.0; gang._setzt[i] = 9.0 if i == 0 else .1
	gang.merke(x, .35)
## Mit dem Stuhl heranruecken (oder zurueck): n kleine Rucke, die Haende ziehen an der Schale, die Fuesse treten mit
func _s_rueck(dt: float, s: Dictionary) -> bool:
	var x0: Transform3D = s.x0; var x1: Transform3D = s.x1; var n: int = s.n; var sek := .44
	if not s.has("los"):
		s.los = true; s.hop = -1; gang.merke(gang.r.global_transform, .40); s.sitz = false
	if not s.sitz and (s.t > .16 + sek * .6 or n == 1 or not (_h.l.get("liegt", false) or _h.r.get("liegt", false))): s.sitz = true; for h: String in ["l", "r"]: _hand(h, func() -> Transform3D: return _am_sitz(h), .24, "lenker", Vector3((-.8 if h == "l" else .8), -.1, .6))          # vom Tisch stoesst er sich erst ab
	var t: float = maxf(s.t - .16, 0.0) / sek; var hop := mini(int(t), n - 1); var u := clampf(t - hop, 0.0, 1.0); var q := (hop + smoothstep(.12, .88, u)) / n; _stuhl(x0.interpolate_with(x1, q)); bg = _stuhl_x.basis.get_euler().y; bo = _sitz_ort(_stuhl_x.origin, bg); var ru := sin(PI * smoothstep(.05, .95, u)); bo.y += .012 * ru
	if s.t > .16 and hop != int(s.hop):
		s.hop = hop; var zx := x0.interpolate_with(x1, float(hop + 1) / n); var zg := zx.basis.get_euler().y; var zb := _sitz_ort(zx.origin, zg); var erst := 0 if hop % 2 == 0 else 1; _tritt(erst, _fuss_platz(erst, zb, zg), zg, .30); _tritt(1 - erst, _fuss_platz(1 - erst, zb, zg), zg, .30, .14)
	_ruhe_bild(dt, .13 * ru); if t < n: return false
	_haende_hin(.35)
	return true
## Auf der Bank rutschen und sich dabei zum Tisch drehen
func _s_rutsch(dt: float, s: Dictionary) -> bool:
	var sek := .50
	if not s.has("n"):
		s.b0 = bo; s.g0 = bg; var dg := absf(wrapf(float(s.gier) - bg, -PI, PI)); s.n = maxi(1, maxi(ceili(_flach(s.be - bo).length() / .30), ceili(dg / 1.0))); s.hop = -1; s.warte = 0.0; s.dg = wrapf(float(s.gier) - bg, -PI, PI)
		gang.merke(gang.r.global_transform, .40); if _flach(s.be - bo).length() < .04 and dg < .05: return true
		for h: String in ["l", "r"]:
			if _h[h].get("liegt", false): s.warte = .36
			_hand(h, _am_bein.bind(h), .5 if s.warte > 0.0 else .30, "", _bein_pol(h))          # die Haende vom Tisch
	var n: int = s.n; var t: float = maxf(s.t - float(s.warte), 0.0) / sek; var hop := mini(int(t), n - 1); var u := clampf(t - hop, 0.0, 1.0); var b0: Vector3 = s.b0; var be: Vector3 = s.be; var e := smoothstep(.10, .85, u); var q := (hop + e) / n; var gq := clampf(q * 1.25, 0.0, 1.0)          # erst die Beine unter den Tisch, dann weiter
	bg = wrapf(float(s.g0) + float(s.dg) * gq, -PI, PI); bo = b0.lerp(be, q); var ru := sin(PI * smoothstep(.05, .95, u)); bo.y = be.y + .018 * ru; var quer := _flach(be - b0).normalized().dot(Basis(Vector3.UP, bg).x); _roll = _weich(_roll, -.10 * quer * ru, dt, 14.0)
	if hop != int(s.hop):
		s.hop = hop; var q1 := float(hop + 1) / n; var zg := wrapf(float(s.g0) + float(s.dg) * clampf(q1 * 1.25, 0.0, 1.0), -PI, PI); var zb := b0.lerp(be, q1); var erst := 1 if quer > 0.0 or absf(quer) < .3 and float(s.dg) < 0.0 else 0; var schief := absf(sin(wrapf(zg - float(p.gier), -PI, PI))) * absf(float(s.dg)); var vo := _vor(zg) * minf(.10 * schief, .12); var ba := (_vor(zg) + _vor(p.gier)).normalized() * minf(.10 * absf(float(s.dg)) / n, .10)          # beim Drehen gehen die Fersen aussen um die Bankecke
		_tritt(erst, _fuss_platz(erst, zb, zg) + vo, zg, .27, 0.0, ba); _tritt(1 - erst, _fuss_platz(1 - erst, zb, zg) + vo, zg, .27, .20, ba)
		var hd := "l" if quer > 0.0 else "r"; var g := 1.0 if hd == "r" else -1.0; var bm := b0.lerp(be, float(hop + .35) / n); var o := Vector3(bm.x, _y0 + _hoch + .02, bm.z) + Basis(Vector3.UP, zg) * Vector3(g * .27, 0, -.02); var la := Basis(Vector3.UP, zg) * Vector3(g * .35, -.12, -.93); la = la.normalized(); var qu := Basis(Vector3.UP, zg).x * g; qu = (qu - la * qu.dot(la)).normalized(); var x := Transform3D(Basis(la, qu, la.cross(qu)), o)
		var ti := Basis(Vector3.UP, zg).inverse() * _flach(p.tisch_ort - bm) if p.has("tisch_ort") else Vector3.ZERO; var g_h := wrapf(float(s.g0) + float(s.dg) * clampf(float(hop) / n * 1.25, 0.0, 1.0), -PI, PI)
		if maxf(absf(wrapf(zg - float(p.gier), -PI, PI)), absf(wrapf(g_h - float(p.gier), -PI, PI))) > .5 and ti.x * g > 0.0: _hand(hd, _am_bein.bind(hd), .30, "", _bein_pol(hd))          # da ist der Tisch: die Hand bleibt am Bein
		else: _hand(hd, func() -> Transform3D: return x, .30, "offen", Vector3(g * .6, .1, .8), .05)
		s.hd = hd
	_ruhe_bild(dt, .10 * ru); if t < n: return false
	_roll = 0.0; _haende_hin(.45); return true
## Sitzt er jetzt, kommen die Haende auf den Tisch, sonst laesst er los
func _haende_hin(sek: float) -> void:
	for h: String in ["l", "r"]:
		if phase == "setzt" and not _belegt(h): _ablegen(h, .8)
		else: _frei(h, sek)
## Steht der Tisch so dicht vor ihm, dass er beim Setzen mit den Haenden hineinkaeme? Dann bleiben sie auf den Beinen
func _tisch_nah(b: Vector3, g: float) -> bool:
	if not p.has("tisch_gr") or _hat_stuhl(): return false
	for i in 3: var q := Basis(Vector3.UP, float(p.gier)).inverse() * _flach(b + _vor(g) * .42 + Basis(Vector3.UP, g).x * (i - 1) * .22 - (p.tisch_ort as Vector3)); if absf(q.x) < float(p.tisch_gr.x) * .5 + .03 and absf(q.z) < float(p.tisch_gr.y) * .5 + .03: return true
	return false
func _am_bein(h: String, vor := .10, quer := .22) -> Transform3D:
	var g := 1.0 if h == "r" else -1.0; var la := Vector3(-g * .10, -.35, -.93).normalized(); var qu := (Vector3.DOWN.cross(la) * g).normalized()
	if not _hat_stuhl() and p.has("tisch_ort") and (Basis(Vector3.UP, bg).inverse() * _flach((p.tisch_ort as Vector3) - bo)).x * g > 0.0: var e := smoothstep(.30, .90, absf(wrapf(bg - float(p.gier), -PI, PI))); quer = lerpf(quer, .06, e); vor = lerpf(vor, .24, e)          # auf der Seite steht gleich der Tisch: Arm eng an den Koerper
	return gang.lage() * Transform3D(Basis(la, qu, la.cross(qu)).orthonormalized(), Vector3(g * quer, bo.y - _y0 + .10, -vor))
func _bein_pol(h: String) -> Vector3: return Vector3(.25 if h == "r" else -.25, -.9, .35) if _hat_stuhl() else Vector3(.04 if h == "r" else -.04, -1.0, .30)

# ================================================================ Fuesse
## Ballen im Sitzen: vor dem Becken, neben dem Tischfuss
func _fuss_platz(i: int, b: Vector3, g: float) -> Vector3:
	var sg := -1.0 if i == 0 else 1.0; var v := .44; var br := .115
	if p.has("tisch_ort"): var t := _flach(p.tisch_ort - b); var d := t.dot(_vor(g)); if d > 0.0 and absf(t.dot(Basis(Vector3.UP, g).x)) < .25: v = clampf(d - .24, .31, .44); br = lerpf(.165, .115, smoothstep(.34, .44, v))          # Tischfuss genau davor: Fuesse links und rechts daneben
	var q := b + Basis(Vector3.UP, g) * Vector3(sg * br, 0, -v); q.y = _y0; return q
func _tritt(i: int, nach: Vector3, g: float, sek: float, warte := 0.0, bauch := Vector3.ZERO) -> void:
	if (gang._fp[i] as Vector3).distance_to(nach) < .035 and absf(wrapf(gang._fg[i] - g, -PI, PI)) < .12: return
	_tr[i] = {von = gang._fp[i], nach = nach, g0 = gang._fg[i], g1 = g, t = -warte, d = sek, bauch = bauch}
func _fuss_hin(i: int, o: Vector3, g: float) -> void: _tr[i] = {}; gang._fp[i] = o; gang._fg[i] = g; gang._schw[i] = false; gang._zeh[i] = 0.0
func _tritte(dt: float) -> void:
	for i in 2:
		var kipp := 0.0; var s: Dictionary = _tr[i]
		if not s.is_empty():
			s.t += dt; var u := clampf(float(s.t) / float(s.d), 0.0, 1.0)
			if s.t > 0.0:
				var w := smoothstep(0.0, 1.0, u); var o: Vector3 = (s.von as Vector3).lerp(s.nach, w) + (s.bauch as Vector3) * sin(PI * w); var weit := _flach(s.nach - s.von).length(); o.y = lerpf(s.von.y, s.nach.y, w) + (.022 + .10 * minf(weit, .4)) * sin(PI * u); gang._fp[i] = o; gang._fg[i] = lerp_angle(s.g0, s.g1, w); kipp = .30 * sin(PI * minf(u * 1.25, 1.0))
				if u >= 1.0: _tr[i] = {}; if (gang.tritt as Callable).is_valid(): gang.tritt.call(s.nach, .12)
		gang._fq[i] = Quaternion(Vector3.UP, wrapf(gang._fg[i] - gang.gier, -PI, PI)) * gang._steh_fuss(i) * Quaternion(Vector3.RIGHT, -kipp); gang._zeh[i] = 0.0; gang._fn[i] = Vector3.UP; gang._zn[i] = Vector3.UP

# ================================================================ Haende
## Hand an einen Punkt in der Welt fuehren (ziel wird je Bild gefragt). Achsen wie zufuss_gang.gd greif.x
func _hand(h: String, ziel: Callable, sek: float, f: String, pol: Vector3, bogen := 0.0, ding := false) -> void:
	if not ding and _belegt(h): return
	var a: Dictionary = _h[h]; var q := {ziel = ziel, k = float(a.get("k", 0.0)), soll = 1.0, sek = maxf(sek, .05), u = 1.0, f = f, pol = pol, bogen = bogen, neu = true}
	if q.k > .5 and a.has("x"): q.von = gang.lage().affine_inverse() * (a.x as Transform3D); q.u = 0.0; q.pol0 = a.get("pol", pol)
	_h[h] = q
func _frei(h: String, sek: float, ding := false) -> void:
	if not ding and _belegt(h) or (_h[h] as Dictionary).is_empty(): return
	if _k and phase in ["sitzt", "auf"] and _kante() < .45 and (phase == "sitzt" or bo.y < _y0 + _hoch + .14 and (gang.hand_welt(h) as Transform3D).origin.y > _tisch_y()):
		if not _h[h].get("liegt", false) or _h[h].soll < 1.0: _ablegen(h, maxf(sek, .45), ding)
		return
	_h[h].soll = 0.0; _h[h].sek = maxf(sek, .05)

# ---------------------------------------------------------------- Haende und Tischplatte
## Im Sitzen liegen die Haende auf dem Tisch, links und rechts vom Tablett. Auf dem Schoss muessten sie bei jedem Bissen durch die Platte
func _ablegen(h: String, sek: float, ding := false) -> void:
	var g := 1.0 if h == "r" else -1.0; _hand(h, _liegt_x.bind(h), sek, "", Vector3(g * .32, -.85, .45), .03, ding); if ding or not _belegt(h): _h[h].liegt = true; _h[h].lehnt = false
func _liegt_x(h: String) -> Transform3D:
	if not p.has("tisch_gr"): return gang.hand_welt(h)
	var g := 1.0 if h == "r" else -1.0; var b := Basis(Vector3.UP, float(p.gier)); var zt := _flach((p.tisch_ort as Vector3) - p.ort); var tm := zt.dot(b.x); var halb := float(p.tisch_gr.x) * .5; var tb: float = _flach((p.tablett as Transform3D).origin - p.ort).dot(b.x) if p.has("tablett") else 0.0
	var o := _flach(p.ort) + b.x * clampf(tb + g * .265, tm - halb + .05, tm + halb - .05) - b.z * (zt.dot(-b.z) - float(p.tisch_gr.y) * .5 + .075); o.y = _tisch_y() + .028
	var la := b * Vector3(-g * .30, 0, -.95).normalized(); var qu := (Vector3.DOWN.cross(la) * g).normalized(); return Transform3D(Basis(la, qu, la.cross(qu)).orthonormalized(), o)
func _tisch_y() -> float: return _y0 + float(p.get("tisch_hoch", .75))
## So weit ist die Tischkante vor dem Becken. INF = kein Tisch vor ihm
func _kante() -> float:
	if not _k or not p.has("tisch_gr") or absf(wrapf(bg - float(p.gier), -PI, PI)) > .8: return INF
	return _flach((p.tisch_ort as Vector3) - bo).dot(_vor(p.gier)) - float(p.tisch_gr.y) * .5
## Muss die Hand an der Tischkante vorbei (von unten nach oben oder zurueck)? Dann geht sie am Koerper entlang aussen herum
func _um_tisch(h: String, q: Dictionary, x: Transform3D) -> void:
	q.neu = false; if not q.has("von") and q.bogen > 0.0: _von_hier(h, q)
	var ka := _kante(); if ka > .60: return
	var a: Transform3D = gang.lage() * (q.von as Transform3D) if q.has("von") else gang.hand_welt(h); var ty := _tisch_y() - .005; var rauf := a.origin.y < ty; if rauf == (x.origin.y < ty): return
	var f := _vor(p.gier); if maxf(_flach(a.origin - bo).dot(f), _flach(x.origin - bo).dot(f)) < ka - .10: return
	q.um = 1.0 if rauf else -1.0; q.sek = maxf(q.sek, .62 if _flach((a if rauf else x).origin - bo).dot(f) < ka - .05 else .80)
	q.zf = .13 - ka; if not q.has("von"): _von_hier(h, q)
## Der Weg beginnt da, wo die Hand gerade ist
func _von_hier(h: String, q: Dictionary) -> void:
	var r: Node3D = gang.r; var pol: Vector3 = r.P[r.bi["lowerarm_" + h]] - ((r.P[r.bi["upperarm_" + h]] as Vector3) + (r.P[r.bi["hand_" + h]] as Vector3)) * .5; q.von = gang.lage().affine_inverse() * (gang.hand_welt(h) as Transform3D); q.u = 0.0; q.k = 1.0; q.pol0 = pol.normalized() if pol.length() > .03 else q.pol
func _um_x(h: String, q: Dictionary, x: Vector3) -> Vector3:
	var a: Vector3 = (q.von as Transform3D).origin; var b: Vector3 = gang.lage().affine_inverse() * x; var u: float = q.u; if q.um < 0.0: var c := a; a = b; b = c; u = 1.0 - u          # hinunter ist derselbe Weg rueckwaerts
	var g := 1.0 if h == "r" else -1.0; var zf := maxf(a.z, q.zf); var raus := smoothstep(0.0, .42, u); var hoch := smoothstep(.22, .68, u); var hin := smoothstep(.52, 1.0, u)
	return gang.lage() * Vector3(lerpf(lerpf(a.x, g * maxf(.27, absf(a.x)), raus), b.x, hin), lerpf(a.y, b.y + .05, hoch) - .05 * smoothstep(.72, 1.0, u), lerpf(lerpf(a.z, zf, raus), b.z, hin))
var _mein := {}
func _haende(dt: float) -> void:
	for h: String in ["l", "r"]:
		var q: Dictionary = _h[h]
		if q.is_empty(): if _mein.has(h): _mein.erase(h); gang.greif.erase(h)
		if q.is_empty(): continue
		q.k = move_toward(q.k, q.soll, dt / q.sek); q.u = minf(1.0, float(q.u) + dt / q.sek); if q.k <= 0.0 and q.soll <= 0.0: _h[h] = {}; gang.greif.erase(h); continue
		var x: Transform3D = (q.ziel as Callable).call(); var pol: Vector3 = q.pol; if q.neu: _um_tisch(h, q, x)
		if q.u < 1.0: var e := smoothstep(0.0, 1.0, q.u); var v: Transform3D = gang.lage() * (q.von as Transform3D); x = Transform3D(Basis(v.basis.get_rotation_quaternion().slerp(x.basis.get_rotation_quaternion(), e)), v.origin.lerp(x.origin, e) + Vector3.UP * float(q.bogen) * sin(PI * e) if not q.has("um") else _um_x(h, q, x.origin)); pol = (q.pol0 as Vector3).lerp(pol, e)
		q.x = x; _mein[h] = true; gang.greif[h] = {x = x, k = smoothstep(0.0, 1.0, q.k), f = q.f if q.k > .35 else "", pol = pol}

# ================================================================ Ruhig sitzen
func _ruhe(dt: float) -> void:
	bg = lerp_angle(bg, p.gier, 1.0 - exp(-dt * 6.0)); _platz_k = _weich(_platz_k, 1.0 if _platz_an else 0.0, dt, 4.0); _ruhe_bild(dt, -.09 * _platz_k); _da_t += dt
	if helm_auto and _da_t > .7 and _tun.is_empty() and _traegt.is_empty() and not helm_ist_ab(): helm_ablegen()
	if _tun.is_empty() and _kante() < .45: for h: String in ["l", "r"]: if (_h[h] as Dictionary).is_empty() and not _belegt(h): _ablegen(h, .8)
	_selbst(dt)
## Jemand stellt ihm etwas hin (mcd_bedienung.gd): Haende vom Tisch, etwas zurueck, Blick dorthin. Je Bild aufrufen, solange es dauert; gleich danach liegen die Haende wieder da
var _platz_t := 0.0; var _platz_an := false; var _platz_k := 0.0; var _platz_s := 0.0; var _platz_soll := 0.0; var _platz_h := true
## seite: so weit lehnt er sich dabei weg (+ nach rechts, - nach links, hoechstens .45) · haende false: nur weglehnen (Nachbar am naechsten Tisch), er isst weiter
func platz_machen(blick := Vector3.INF, seite := 0.0, haende := true) -> void:
	if phase != "sitzt": return
	_platz_t = .25; _platz_soll = clampf(seite, -.45, .45); _platz_h = haende; if haende: schau_zu = blick
func _platz(dt: float) -> void:
	_platz_s = _weich(_platz_s, _platz_soll if _platz_t > 0.0 else 0.0, dt, 3.5); if _platz_t <= 0.0 and not _platz_an: return
	_platz_t -= dt; var da := phase == "sitzt" and _tun.is_empty() and _traegt.is_empty(); var an := da and _platz_t > 0.0 and _platz_h; if _platz_t <= 0.0 or phase != "sitzt": schau_zu = Vector3.INF
	if an != _platz_an and da:
		for h: String in ["l", "r"]:
			if an: _hand(h, _am_bein.bind(h, .11, .18), .55, "", _bein_pol(h))
			else: _ablegen(h, .65)
	_platz_an = an
func _ruhe_bild(dt: float, vor: float) -> void:
	_ruhe_t += dt * 30.0; _ruhe_k = _weich(_ruhe_k, vor, dt, 16.0); var a := _bild("ruhe1", _ruhe_t * .8, true); var b := _bild("ruhe2", _ruhe_t * .8, true); var w := .5 + .5 * sin(_zeit * .21); _z.resize(Gang.ZAHL)
	for i in Gang.ZAHL: _z[i] = a[i].lerp(b[i], w)
	_lehn = _weich(_lehn, 1.0, dt, 8.0)

# ================================================================ Dinge in der Hand
## Das Ding fuehrt, die Haende folgen: ist = Lage des Dings in der Welt, G = Griff im Ding. Liegt es in einer Hand, haengt es am Ende genau an ihr (nach), auch wenn der Arm nicht ganz reicht
var _tun: Array[Dictionary] = []             ## was die Haende gerade tun, eines nach dem anderen
var _traegt: Array[Dictionary] = []          ## {k, hs, G {l, r}, ist, von, u, sek, bogen, soll Callable, f}
var _vorn := 0.0; var _vv := 0.0; var _mindest := 0.0; var _knie := 0.0; var _beugt := false; var _dreh := 0.0; var _seit := 0.0; var _seit_soll := 0.0
func traegt() -> bool: return not _traegt.is_empty()
func traegt_was() -> Node3D: return _traegt[0].k if not _traegt.is_empty() else null
func beschaeftigt() -> bool: return not _tun.is_empty() and not _tun[0].get("halte", false) or not _plan.is_empty()
func _belegt(h: String) -> bool:
	for q in _traegt: if h in q.hs: return true
	return false
func _gehalten(k: Node3D) -> Dictionary:
	for q in _traegt: if q.k == k: return q
	return {}
static func _pol(h: String) -> Vector3: return Vector3(-.55 if h == "l" else .55, -.75, .45)
func _schulter(h: String) -> Vector3: return gang.lage() * (gang.r.P[gang.r.bi["upperarm_" + h]] as Vector3)

## Ein Ding nehmen und vor sich tragen. ding steht irgendwo in der Welt, griff = Name des Knotens darin
func nimm(ding: Node3D, hand := "l", griff := "griff", trag := true) -> void:
	if not _bereit() or ding == null: return
	_tun.append({f = _t_greif, k = ding, hs = [hand], namen = {hand: griff}, sek = .42, finger = "aufsteller"})
	if trag: _tun.append({f = _t_bring, k = ding, sek = .50, bogen = .05, soll = func() -> Transform3D: return _tragen(ding)}); _tun.append(_t_sag("nimm"))
## Das Ding ist schon in der Hand, ohne dass er danach greift: neue Figur nach dem Hauptmenue (mcd_besuch.gd). hand "beide" = Tablett
func haelt_schon(ding: Node3D, hand := "l") -> void:
	if not _bereit() or ding == null or traegt() or beschaeftigt(): return
	var zwei := hand == "beide"; var hs: Array = ["l", "r"] if zwei else [hand]; var l: Transform3D = gang.lage(); ding.global_transform = l * Transform3D(Basis(), Vector3(0, 1.0, -.40))
	var q := {k = ding, hs = hs, G = {}, ist = ding.global_transform, u = 1.0, sek = .3, bogen = 0.0, f = "tablett" if zwei else "aufsteller", hoch = zwei}; for h: String in hs: q.G[h] = _griff(ding, "griff_" + h if zwei else "griff", h)
	_traegt.append(q); q.soll = func() -> Transform3D: return _tragen(ding); q.ist = _tragen(ding); ding.global_transform = q.ist
	for h: String in hs: _an_ding(q, h, .12)
## Das Ding, das er gerade traegt, bei x hinstellen und loslassen
func leg_ab(x: Transform3D, ding: Node3D = null) -> void:
	var k := ding if ding else traegt_was(); if not _bereit() or k == null and _tun.is_empty(): return
	if k == null: for s in _tun: if s.has("k"): k = s.k
	if k == null: return
	_tun.append({f = _t_bring, k = k, sek = .62 if _k else .85, bogen = .07, genau = true, soll = func() -> Transform3D: return x}); _tun.append({f = _t_los, k = k, x = x}); _tun.append(_t_sag("leg_ab"))
## Tablett mit beiden Haenden aufnehmen und waagrecht vor sich tragen
func trage(tablett: Node3D) -> void:
	if not _bereit() or tablett == null: return
	_tun.append({f = _t_greif, hoch = true, k = tablett, hs = ["l", "r"], namen = {l = "griff_l", r = "griff_r"}, sek = .50, finger = "tablett"}); _tun.append({f = _t_bring, k = tablett, sek = .60, bogen = .06, soll = func() -> Transform3D: return _tragen(tablett)}); _tun.append(_t_sag("trage"))
## Tablett ueber der Klappe kippen, damit die Reste hineinrutschen, danach wieder gerade
func kipp_aus(klappe: Vector3) -> void:
	var k := traegt_was(); if k == null: return
	var schraeg := func() -> Transform3D: var g: float = gang.gier; return Transform3D(Basis(Vector3.UP, g) * Basis(Vector3.RIGHT, -.62), klappe + Basis(Vector3.UP, g) * Vector3(0, .16, .17))
	_tun.append({f = _t_bring, k = k, sek = .55, bogen = .04, soll = schraeg}); _tun.append({f = _t_warte, sek = .55}); _tun.append(_t_sag("geleert")); _tun.append({f = _t_bring, k = k, sek = .45, soll = func() -> Transform3D: return _tragen(k)})
## Tablett weg, Ding weg (Festnahme, Sturz): es bleibt, wo es gerade ist. Gibt zurueck, was er in der Hand hatte
func lass_los() -> Array[Node3D]:
	var w: Array[Node3D] = []; for q in _traegt: if is_instance_valid(q.k): w.append(q.k)
	_tun.clear(); _traegt.clear(); for h: String in ["l", "r"]: _frei(h, .25)
	_essen_weg(); return w

## So traegt er es: Tablett waagrecht vor dem Bauch, ein einzelnes Ding seitlich vor der Brust. Beim Gehen federt es ein wenig mit
func _tragen(k: Node3D) -> Transform3D:
	var q := _gehalten(k); if q.is_empty(): return k.global_transform
	var l: Transform3D = gang.lage(); var hub: float = 0.0 if _k else (float(gang.r.P[0].y) + float(gang.r._hip_off.y) - gang._huefte_steht()) * .7
	var hoch := clampf((bo.y - _y0 - _hoch - UEBER) / maxf(.1, gang._huefte_steht() - _hoch - UEBER), 0.0, 1.0) if _k else 0.0          # steht er damit auf, geht es mit ihm hoch
	if q.hs.size() > 1: return l * Transform3D(Basis(), Vector3(0, (lerpf(_hoch + .47, 1.0, hoch) if _k else 1.0) + hub, -.40 - .07 * sin(PI * hoch)))
	var g := 1.0 if q.hs[0] == "r" else -1.0; var G: Transform3D = q.G[q.hs[0]]; var la := _flach(G.basis.x); var b: Basis = l.basis
	if la.length() > .35: b = Basis(Vector3.UP, _g(l.basis * Vector3(-g * .30, 0, -1)) - _g(la))
	var sch: Vector3 = gang.r.P[gang.r.bi["upperarm_" + str(q.hs[0])]]          # beim Hinsetzen kommt der Oberkoerper nach vorn: das Ding bleibt vor ihm
	var o: Vector3 = l * (Vector3(g * .17, clampf(sch.y - .16, _hoch + .50, _hoch + .66), minf(-.36, sch.z - .28)) if _k else Vector3(g * .17, 1.10 + hub, -.33)); return Transform3D(b, o - b * G.origin)

## Griff im Ding. Zeigt er von der falschen Seite her, wird er um die Hochachse des Dings gedreht (Aufsteller, Becher: rundherum gleich)
func _griff(k: Node3D, n: String, h: String) -> Transform3D:
	var x := k.global_transform.orthonormalized(); var kn := k.find_child(n, true, false) as Node3D; var hin := _flach(x.origin - _schulter(h)); var g := 1.0 if h == "r" else -1.0
	if kn == null: var la := hin.normalized(); var qu := Vector3.DOWN; kn = null; return x.affine_inverse() * Transform3D(Basis(la, qu, la.cross(qu)), x.origin + Vector3.UP * .07 + la.cross(Vector3.UP) * g * .02)
	var G := x.affine_inverse() * kn.global_transform.orthonormalized(); if n.begins_with("griff_"): return G
	var v := _flach(x.basis * G.basis.x); if v.length() < .35: return G
	var a := wrapf(_g(hin) - g * -.35 - _g(v), -PI, PI); return Transform3D(Basis(Vector3.UP, a), Vector3.ZERO) * G if absf(a) > .9 else G

func _t_sag(was: String) -> Dictionary: return {f = func(_dt: float, _s: Dictionary) -> bool: _sag(was); return true}
func _t_warte(_dt: float, s: Dictionary) -> bool: return s.t >= s.sek
func _t_greif(_dt: float, s: Dictionary) -> bool:
	var k: Node3D = s.k; if not is_instance_valid(k): return true
	if not s.has("G"):
		s.G = {}; var i := 0
		for h: String in s.hs:
			s.G[h] = _griff(k, s.namen[h], h); var G: Transform3D = s.G[h]; _hand(h, func() -> Transform3D: return (s.k as Node3D).global_transform.orthonormalized() * G if is_instance_valid(s.k) else gang.hand_welt(h), s.sek, s.finger, s.get("pol", _pol(h)), .05 if _k else .10); i += 1
	var ab := 0.0; for h: String in s.hs: ab = maxf(ab, (gang.hand_welt(h).origin as Vector3).distance_to((k.global_transform.orthonormalized() * (s.G[h] as Transform3D)).origin))
	if s.t < s.sek or ab > .025 and s.t < s.sek + .7: return false
	var q := {k = k, hs = (s.hs as Array).duplicate(), G = s.G, ist = k.global_transform.orthonormalized(), u = 1.0, sek = .3, bogen = 0.0, f = s.finger, hoch = s.get("hoch", false)}; var fest: Transform3D = q.ist; q.soll = func() -> Transform3D: return fest
	_traegt.append(q); for h: String in s.hs: _an_ding(q, h, .12)
	return true
func _an_ding(q: Dictionary, h: String, sek: float) -> void: _hand(h, func() -> Transform3D: return (q.ist as Transform3D) * (q.G[h] as Transform3D), sek, q.f, Vector3(-.9 if h == "l" else .9, -.30, .35) if _k and q.get("hoch", false) else _pol(h), 0.0, true)          # mit dem Tablett auf der Bank: Ellbogen ueber der Tischkante
func _t_bring(_dt: float, s: Dictionary) -> bool:
	var q := _gehalten(s.k); if q.is_empty(): return true
	if not s.has("los"): s.los = true; q.von = gang.lage().affine_inverse() * (q.ist as Transform3D); q.u = 0.0; q.sek = s.sek; q.bogen = s.get("bogen", 0.0); q.soll = s.soll
	if q.u < 1.0: return false
	return not s.get("genau", false) or s.t > float(s.sek) + .5 or (gang.hand_welt(q.hs[0]).origin as Vector3).distance_to(((q.ist as Transform3D) * (q.G[q.hs[0]] as Transform3D)).origin) < .02
func _t_los(_dt: float, s: Dictionary) -> bool:
	var q := _gehalten(s.k); if q.is_empty(): return true
	_traegt.erase(q); if is_instance_valid(q.k): if s.has("ziel"): (s.ziel as Callable).call(q.k)          # innen
	else: (q.k as Node3D).global_transform = s.x
	for h: String in q.hs: _frei(h, .38)
	return true
## Aus der einen Hand in die andere geben (er braucht sie fuer den Stuhl)
func _t_wechsel(_dt: float, s: Dictionary) -> bool:
	if not s.has("q"):
		s.q = {}; for q in _traegt: if q.hs == [s.h]: s.q = q
		if s.q.is_empty(): return true
		var o: String = "r" if s.h == "l" else "l"; s.o = o; s.q.G[o] = Transform3D(Basis(Vector3.UP, PI * .75 * (1.0 if o == "r" else -1.0)), Vector3.ZERO) * (s.q.G[s.h] as Transform3D); _an_ding(s.q, o, .42)
	if s.t < .44: return false
	_frei(s.h, .45, true); s.q.hs = [s.o]; s.q.von = gang.lage().affine_inverse() * (s.q.ist as Transform3D); s.q.u = 0.0; s.q.sek = .50; s.q.bogen = 0.0; return true          # auf die andere Seite, nicht in einem Bild

func _dinge(dt: float) -> void:
	for i in range(_traegt.size() - 1, -1, -1):
		var q := _traegt[i]
		if not is_instance_valid(q.k): _traegt.remove_at(i); for h: String in q.hs: _frei(h, .3, true)
		else:
			q.u = minf(1.0, float(q.u) + dt / float(q.sek)); var x: Transform3D = (q.soll as Callable).call()
			if q.u < 1.0: var e := smoothstep(0.0, 1.0, q.u); var v: Transform3D = gang.lage() * (q.von as Transform3D); x = Transform3D(Basis(v.basis.get_rotation_quaternion().slerp(x.basis.orthonormalized().get_rotation_quaternion(), e)), v.origin.lerp(x.origin, e) + Vector3.UP * float(q.bogen) * sin(PI * e))
			q.ist = x
	_lehnen(dt)
## Reicht der Arm nicht, beugt er sich: genau so weit wie noetig
func _lehnen(dt: float) -> void:
	var fehlt := -1.0; var w := 0.0; var l: Vector2 = gang.r.laenge.upperarm_l; var lang := (l.x + l.y) * .965
	for h: String in ["l", "r"]:
		var q: Dictionary = _h[h]; if q.is_empty() or q.soll <= 0.0 or not q.has("x") or not q.get("lehnt", true): continue
		var x: Transform3D = q.x; var g := 1.0 if h == "r" else -1.0; var fl := x.basis.x.cross(x.basis.y) * g; var hg: Vector3 = x.origin - x.basis.x * .082 - fl * .030; var d := hg.distance_to(_schulter(h)) - lang; fehlt = maxf(fehlt, d); w += g
	var soll := maxf(clampf(_vorn + fehlt * 2.4, 0.0, .95), _mindest) if fehlt > -1.0 else _mindest; _mindest = 0.0; if _nicht_vor: soll = minf(soll, .16)          # neben dem Tisch zum Boden: nur zur Seite, sonst steckt der Kopf im Tisch
	_vv = move_toward(_vv, clampf((soll - _vorn) * 8.0, -1.7, 2.3), dt * 16.0); _vorn += _vv * dt; _dreh = _weich(_dreh, signf(w) * minf(_vorn, .4) * .8 if absf(w) == 1.0 else 0.0, dt, 6.0); _seit = _weich(_seit, _seit_soll, dt, 5.0)
	if not _k and (_vorn > .002 or fehlt > -1.0 or _beugt): gang.beuge = _vorn if _vorn > .002 else 0.0; _beugt = _vorn > .002; gang.hocke = maxf(_knie, .55 * smoothstep(.45, .95, _vorn)) if _beugt else 0.0          # weit hinunter: auch in die Knie
	_knie = 0.0
## NACH gang.bild(dt): was in der Hand liegt, haengt jetzt wirklich an ihr
func nach() -> void:
	if not _bereit(): return
	for q in _traegt:
		if not is_instance_valid(q.k): continue
		var ist: Transform3D = q.ist; var o := Vector3.ZERO; for h: String in q.hs: o += ((gang.hand_welt(h) as Transform3D).origin - (ist * (q.G[h] as Transform3D)).origin) / q.hs.size()
		if q.hs.size() == 1 and _h[q.hs[0]].get("u", 1.0) >= 1.0: ist = (gang.hand_welt(q.hs[0]) as Transform3D) * (q.G[q.hs[0]] as Transform3D).affine_inverse()
		else: ist.origin += o
		var gr: Vector3 = (q.k as Node3D).global_basis.get_scale(); (q.k as Node3D).global_transform = Transform3D(ist.basis.orthonormalized().scaled_local(gr), ist.origin)
	_tippen_nach(); _essen_nach()
## Alles auf einmal: Ablauf, Skelett, Dinge. Fuer zufuss.gd und Mitspieler
func bild(dt: float) -> void: takt(dt); gang.bild(dt); nach()

# ---------------------------------------------------------------- Tippen, Karte zeigen
var _tipp := {}; var _spitze := Vector3(.105, -.02, -.02); var _karte: Node3D
## Mit dem rechten Zeigefinger an diese Stelle (Welt). Bleibt danach kurz oben, falls gleich noch einmal getippt wird
func tippe(ort: Vector3) -> void:
	if not _bereit() or _belegt("r"): return
	var neu := _tipp.is_empty(); _tipp = {ort = ort, von = _tipp.get("jetzt", ort), t = -.16 if neu else 0.0, neu = neu}
	if neu: _hand("r", _tipp_x, .42, "zeigen", _pol("r"))
func _tipp_x() -> Transform3D:
	if _tipp.is_empty(): return gang.hand_welt("r")
	var e := smoothstep(0.0, .20, _tipp.t); var o: Vector3 = (_tipp.von as Vector3).lerp(_tipp.ort, e); _tipp.jetzt = o; var la: Vector3 = (o - _schulter("r")).normalized(); la = (la + Vector3.UP * .15).normalized(); var qu := la.cross(Vector3.UP).normalized(); var ab := .055 * (1.0 - smoothstep(.20, .28, _tipp.t) + smoothstep(.34, .46, _tipp.t)); var b := Basis(la, qu, la.cross(qu)); return Transform3D(b, o - la * ab - b * _spitze)
func _tippen(dt: float) -> void:
	if _tipp.is_empty(): return
	var t: float = _tipp.t; _tipp.t = t + dt; if t < .29 and _tipp.t >= .29: _sag("tippen")
	if _tipp.t > .75: _tipp = {}; _frei("r", .50)          # gleich wieder weg, sonst steht die Hand vor dem Schirm
func _tippen_nach() -> void:                                                              # wo ist die Fingerspitze in der Hand wirklich?
	if _tipp.is_empty(): return
	_spitze = _spitze.lerp((gang.hand_welt("r") as Transform3D).affine_inverse() * _spitze_welt("index", .024), .35)
func _spitze_welt(f: String, mehr: float) -> Vector3:                                      # r.P der Finger ist noch von vor dem Griff, also von der Hand aus neu
	var r: Node3D = gang.r; var alt: int = r.bi.hand_r; var o: Vector3 = r.P[alt]; var q: Quaternion = r.R[alt]; var a := o
	for k: String in ["01", "02", "03"]: var i: int = r.bi["%s_%s_r" % [f, k]]; a = o; o += q * ((r.rh[i] as Vector3) - r.rh[alt]); q = q * (r.L[i] as Quaternion); alt = i
	return gang.lage() * (o + (o - a).normalized() * mehr)
## Karte ans Geraet halten (ort, Welt), 1 s
func zeige_karte(ort: Vector3) -> void:
	if not _bereit() or _belegt("r"): return
	_tipp = {}; _karte = load("res://scripts/shop/mcd_tablett.gd").karte() if ResourceLoader.exists("res://scripts/shop/mcd_tablett.gd") else null; if _karte: add_child(_karte)
	var h: Transform3D = gang.lage() * Transform3D(Basis(), Vector3(.20, .92, -.10)); if _karte: _karte.global_transform = h
	var z := func(vor: float) -> Transform3D: var la := (_flach(ort - _schulter("r")).normalized() + Vector3.DOWN * .10).normalized(); var qu := la.cross(Vector3.UP).normalized(); var b := Basis(la, qu, la.cross(qu)); return Transform3D(b, ort - la * (.13 + vor) + Vector3.UP * .03)
	_tun.append({f = func(_dt: float, s: Dictionary) -> bool:
		if not s.has("los"): s.los = true; _hand("r", func() -> Transform3D: return z.call(.22 * (1.0 - smoothstep(.40, .75, s.t))), .40, "zwicken", _pol("r"))
		if _karte: var x: Transform3D = gang.hand_welt("r"); _karte.global_transform = x * Transform3D(Basis(Vector3.UP, 0), Vector3(.085, -.01, .022)); _karte.visible = s.t > .16
		if s.t < 1.55: return false
		_frei("r", .4); if _karte: _karte.queue_free(); _karte = null
		_sag("karte"); return true})

# ================================================================ Essen und Trinken
## mahl = das Tablett vor ihm. Er isst von selbst, alle paar Sekunden etwas anderes; iss() isst sofort etwas Bestimmtes
var von_selbst := Vector2(5.5, 9.0)          ## so lange (s, von bis) wartet er, bis er ohne Taste den naechsten Bissen nimmt. Der Spieler isst selbst (mcd_besuch.gd): da nur, damit er nicht erstarrt
var mahl: Node3D = null; var biss_i := -1; var gewaehlt := -1
var _mahl_t := 3.0; var _iss := {}; var _ew := 0.0; var _ew0 := 0.0; var _ez := PackedVector4Array(); var _ewil := 0.0; var _ekopf := .8; var _stueck: Node3D          ## _ekopf: wie weit der Kopf beim Trinken nach hinten geht, mit Trinkhalm kaum
const MUND := Vector3(0, -.018, -.112)       ## Mund im Kopfraum
func isst() -> bool: return not _tun.is_empty() and _tun[0].get("isst", false)
func _mund() -> Transform3D: var r: Node3D = gang.r; return gang.lage() * Transform3D(Basis(r.R[r.bi.head]), (r.P[r.bi.head] as Vector3) + r.R[r.bi.head] * MUND)
func _sache(t: Node3D, i: int) -> Dictionary:
	if t == null or not is_instance_valid(t): return {}
	for d: Dictionary in t.dinge(): if int(d.i) == i and (zeigen or t.stufe(i) > 0) and is_instance_valid(d.knoten): return d
	return {}
## Ein Bissen oder Schluck. false = geht gerade nicht
func iss(t: Node3D, i: int) -> bool:
	if phase != "sitzt" or beschaeftigt(): return false
	var d := _sache(t, i); if d.is_empty(): return false
	var k: Node3D = d.knoten; mahl = t; _tun.clear(); _mahl_t = randf_range(von_selbst.x, von_selbst.y)
	if not _iss.is_empty() and _iss.get("k") != k: _zurueck()
	if not k.has_meta("offen") and t.has_method("oeffne"): k.set_meta("offen", true); if d.griff != "eine": _tun.append({f = _t_oeffne, t_ = t, nr = i, k = k, isst = true})
	match str(d.griff):
		"happen":
			_ekopf = .8; var dip := _dip(t) if str(d.get("art", "")).get_slice("_", 0) in ["schachtel", "schuette"] or d.get("art") == "tuete_pommes_s" else {}          # Eis und Salat nicht
			if not dip.is_empty() and not (dip.knoten as Node3D).has_meta("offen"): (dip.knoten as Node3D).set_meta("offen", true); _tun.append({f = _t_oeffne, t_ = t, nr = int(dip.i), k = dip.knoten, isst = true})
			_tun.append({f = _t_happen, t_ = t, nr = i, k = k, isst = true, dip = dip.get("knoten"), tk = 0.0})
		_:
			var zwei: bool = d.griff == "zwei"; _ekopf = .12 if not zwei and int(d.get("nr", 0)) % 100 in [44, 45, 46, 47, 48, 50, 55] else .8
			if _iss.get("k") != k: _iss = {k = k, lok = k.transform, t = t, i = i}; _tun.append({f = _t_greif, k = k, hs = ["l", "r"] if zwei else ["r"], namen = {l = "hand_l", r = "hand_r"}, sek = .50, finger = "burger" if zwei else "becher", isst = true})
			_tun.append({f = _t_biss, t_ = t, nr = i, k = k, isst = true, clip = ("beide%d" % randi_range(1, 3)) if zwei else "trinken1", zwei = zwei})
			if zwei: _tun.append({f = _t_halte, k = k, halte = true, sek = 6.5})
			_zurueck()
	return true
## Eine von den Sossen auf dem Tablett zum Eintunken, {} = keine da
func _dip(t: Node3D) -> Dictionary: var l: Array = t.dinge().filter(func(d: Dictionary) -> bool: return str(d.griff) == "tunken" and is_instance_valid(d.knoten)); return {} if l.is_empty() else l[randi() % l.size()]
## Schachtel auf oder Papier weg: rechte Hand oben an die Packung, dann geht sie auf
func _t_oeffne(_dt: float, s: Dictionary) -> bool:
	var k: Node3D = s.k; if not is_instance_valid(k) or not is_instance_valid(s.t_): return true
	if not s.has("los"): s.los = true; _hand("r", func() -> Transform3D: var x: Transform3D = (s.k as Node3D).global_transform.orthonormalized() if is_instance_valid(s.k) else gang.hand_welt("r"); var la := (_flach(x.origin - _schulter("r")).normalized() * .8 + Vector3.DOWN * .45).normalized(); var qu := la.cross(Vector3.UP).normalized(); return Transform3D(Basis(la, qu, la.cross(qu)), x.origin + Vector3.UP * (.115 + .05 * smoothstep(.40, .62, s.t)) - la * .02), .38, "zwicken", _pol("r"), .04)
	if s.t > .42 and not s.has("auf"): s.auf = true; s.t_.oeffne(s.nr)
	return s.t > .62
## Von selbst weiteressen: abwechselnd, grosse Sachen zuerst, dazwischen trinken
func _selbst(dt: float) -> void:
	if mahl == null or not is_instance_valid(mahl) or not mahl.has_method("dinge"): return
	_mahl_t -= dt; if _mahl_t > 0.0 or beschaeftigt() or _platz_t > 0.0 and _platz_h: return
	var da: Array[int] = []; for d: Dictionary in mahl.dinge(): if mahl.stufe(int(d.i)) > 0: da.append(int(d.i))
	if da.is_empty(): return
	var i: int = da[randi() % da.size()] if biss_i < 0 or not biss_i in da or randf() < .55 else biss_i; if da.size() > 1 and i == biss_i and randf() < .5: i = da[(da.find(i) + 1) % da.size()]
	iss(mahl, i)
func _ruheplatz(k: Node3D) -> Transform3D: return ((k.get_parent() as Node3D).global_transform * (_iss.lok as Transform3D)).orthonormalized() if _iss.has("lok") and is_instance_valid(k) and k.get_parent() is Node3D else k.global_transform
func _zurueck() -> void:
	if _iss.is_empty(): return
	var alt := _iss; var k: Node3D = alt.k; var ziel := func() -> Transform3D: return ((k.get_parent() as Node3D).global_transform * (alt.lok as Transform3D)).orthonormalized() if is_instance_valid(k) else Transform3D()
	_tun.append({f = _t_bring, k = k, sek = .55, bogen = .05, soll = ziel, isst = true}); _tun.append({f = _t_los, k = k, isst = true, ziel = func(kk: Node3D) -> void: kk.transform = alt.lok; if _iss == alt: _iss = {}})
func _essen_weg() -> void:
	if not _iss.is_empty() and is_instance_valid(_iss.k): (_iss.k as Node3D).transform = _iss.lok
	_iss = {}; if _stueck and is_instance_valid(_stueck): _stueck.queue_free()
	_stueck = null; _ewil = 0.0
## Haelt den Burger zwischen den Bissen in beiden Haenden ueber dem Tablett
func _t_halte(_dt: float, s: Dictionary) -> bool:
	var q := _gehalten(s.k); if q.is_empty(): return true
	if not s.has("los"): s.los = true; var k: Node3D = s.k; q.von = gang.lage().affine_inverse() * (q.ist as Transform3D); q.u = 0.0; q.sek = .5; q.soll = func() -> Transform3D: return _halt_x(k)
	return s.t > s.sek
func _halt_x(k: Node3D) -> Transform3D: var x := _ruheplatz(k); var o: Vector3 = Vector3(bo.x, _y0, bo.z) + Basis(Vector3.UP, bg) * Vector3(0, float(p.get("tisch_hoch", .75)) + .19, -.33); return Transform3D(x.basis, o)
func _biss_jetzt(t: Node3D, i: int) -> void: biss_i = i; gang.r.kaut = 3.2; if is_instance_valid(t) and not zeigen: t.weniger(i)
func _t_biss(dt: float, s: Dictionary) -> bool:
	var q := _gehalten(s.k); if q.is_empty(): return true
	var c: Dictionary = _c[s.clip]; var n: int = c.n; if not s.has("los"):
		s.los = true; s.i = 0.0; s.von = gang.lage().affine_inverse() * (q.ist as Transform3D); s.da = false; q.u = 1.0; var k: Node3D = s.k; var m := k.find_child("mund", true, false) as Node3D; s.M = k.global_transform.orthonormalized().affine_inverse() * m.global_transform.orthonormalized() if m else Transform3D(Basis(), Vector3(0, .04, .05))
		q.soll = func() -> Transform3D: var kk: float = s.get("nah", 0.0); var a: Transform3D = gang.lage() * (s.von as Transform3D); var b: Transform3D = _mund() * (s.M as Transform3D).affine_inverse(); return Transform3D(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), smoothstep(.1, .95, kk)), a.origin.lerp(b.origin, kk) + _vor(bg) * .045 * sin(PI * kk))
	s.i = minf(float(s.i) + dt * 30.0, n - 1.0); _ez = _bild(s.clip, s.i); _ewil = 1.0; var am: Array = c.am; var nah: float = _ez[0].w; var rand := smoothstep(0.0, 7.0, s.i) * (1.0 - smoothstep(n - 9.0, n - 1.0, s.i)); s.nah = lerpf(0.0, nah, rand) if s.i < float(am[0]) or s.i > float(am[1]) else 1.0
	s.nah = _weich(s.get("nah_", 0.0), s.nah, dt, 22.0); s.nah_ = s.nah; var trinkt: bool = s.clip == "trinken1"; gang.r.mund = _weich(gang.r.mund, (.25 if trinkt else 1.0) if s.nah > .72 and not s.da else 0.0, dt, 14.0)
	if not s.da and s.i > (float(am[0]) + (26.0 if trinkt else 5.0)): s.da = true; _biss_jetzt(s.t_, s.nr); _sag("biss")
	if s.i < n - 1.0: return false
	_ewil = 0.0; gang.r.mund = 0.0; q.von = gang.lage().affine_inverse() * (q.ist as Transform3D); q.u = 1.0; var fest: Transform3D = q.von; q.soll = func() -> Transform3D: return gang.lage() * fest
	return true
## Pommes, Nuggets: mit zwei Fingern eines herausnehmen, zum Mund, die Hand sinkt wieder
func _t_happen(dt: float, s: Dictionary) -> bool:
	var k: Node3D = s.k; if not is_instance_valid(k): return true
	if not s.has("los"):
		s.los = true; s.i = 0.0; s.nah = 0.0; s.clip = "happen%d" % randi_range(1, 2); s.da = false; s.weg = false
		var kn := k.find_child("hand_r", true, false) as Node3D; s.oben = k.global_transform.affine_inverse() * (kn.global_position if kn else k.global_position + Vector3.UP * .10)
		_hand("r", _happen_x.bind(s), .46, "zwicken", Vector3(.50, -.90, .20), .07)
	if s.t < .56: return false
	var c: Dictionary = _c[s.clip]; var n: int = c.n; var am: Array = c.am
	if _stueck == null and not s.weg:
		_stueck = (s.t_ as Node3D).happen(s.nr); s.weg = true; if _stueck: add_child(_stueck); s.zu = _zwick_welt().affine_inverse()
	if s.get("dip") != null: s.tk = minf(float(s.tk) + dt / .46, 1.0); if s.t < 1.20: return false          # erst in die Sosse, dann zum Mund
	s.i = minf(float(s.i) + dt * 30.0, n - 1.0); _ez = _bild(s.clip, s.i); _ewil = 1.0; var rand := smoothstep(0.0, 7.0, s.i) * (1.0 - smoothstep(n - 9.0, n - 1.0, s.i)); s.nah = _weich(s.nah, (_ez[0].w if s.i < float(am[0]) or s.i > float(am[1]) else 1.0) * rand, dt, 22.0); gang.r.mund = _weich(gang.r.mund, .8 if s.nah > .72 and not s.da else 0.0, dt, 14.0)
	if not s.da and s.i > float(am[0]) + 5.0: s.da = true; _biss_jetzt(s.t_, s.nr); if _stueck: _stueck.queue_free(); _stueck = null
	if s.da and not s.has("ges"): s.ges = true; _sag("biss")
	if s.da and s.nah < .30: _frei("r", .5); _ewil = 0.0; gang.r.mund = 0.0; return true
	return false
func _happen_x(s: Dictionary) -> Transform3D:
	var k: Node3D = s.k; var oben: Vector3 = k.global_transform * (s.oben as Vector3) if is_instance_valid(k) else _mund().origin; var kk: float = s.nah; var tk := smoothstep(0.0, 1.0, float(s.get("tk", 0.0))); if tk > 0.0 and is_instance_valid(s.dip): oben = oben.lerp((s.dip as Node3D).global_position + Vector3.UP * .040, tk) + Vector3.UP * .05 * sin(PI * tk)
	_tunk = tk * (1.0 - smoothstep(.05, .6, kk)); var hin := (oben - _schulter("r")).normalized(); var la0 := (_flach(hin) * .8 + Vector3.DOWN * .62).normalized(); var qu0 := la0.cross(Vector3.UP).normalized(); var a := Basis(la0, qu0, la0.cross(qu0))
	var m := _mund(); var la1 := (m.basis * Vector3(-.65, .70, -.05)).normalized(); var fl1 := (m.basis * Vector3(-.35, -.25, .90)).normalized(); var qu1 := fl1.cross(la1).normalized(); var b := Basis(la1, qu1, la1.cross(qu1)).orthonormalized(); var ba := Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), smoothstep(.15, .95, kk))); var sp := oben.lerp(m.origin + m.basis * Vector3(.006, -.004, -.022), kk) + _vor(bg) * .05 * sin(PI * kk); return Transform3D(ba, sp - ba * _zwick)
var _tunk := 0.0                             ## 1 = das Stueck zeigt nach unten in die Sosse, 0 = zum Mund
var _zwick := Vector3(.085, -.018, .040)     ## Punkt zwischen Daumen und Zeigefinger in der Hand
func _zwick_welt() -> Transform3D: var x: Transform3D = gang.hand_welt("r"); return Transform3D(x.basis, x * _zwick)
func _essen_nach() -> void:
	if not _tun.is_empty() and _tun[0].get("isst", false) and _h.r.get("f", "") == "zwicken": _zwick = _zwick.lerp((gang.hand_welt("r") as Transform3D).affine_inverse() * (_spitze_welt("index", .020).lerp(_spitze_welt("thumb", .022), .5)), .3)
	if _stueck == null or not is_instance_valid(_stueck): return
	var m := _mund(); var x := _zwick_welt(); var M := _stueck.find_child("mund", true, false) as Node3D; var b := (m.basis * (M.transform.basis.inverse() if M else Basis())).orthonormalized()
	var q0 := _flach(m.basis.x).normalized(); var runter := Basis(q0, Vector3.DOWN.cross(q0), Vector3.DOWN); _stueck.global_transform = Transform3D(Basis(b.get_rotation_quaternion().slerp(runter.get_rotation_quaternion(), _tunk)), x.origin)

# ================================================================ Helm ab und wieder auf
var helm_liegt: Node3D = null; var _helm_unten := .13; var _helm_wo := {}; var helm_auto := true; var zeigen := false          ## zeigen: Mitspieler, die Bissen zaehlt sein eigener Rechner
var _nicht_vor := false; const SEIT := 1.05
func helm_ist_ab() -> bool: return gang != null and gang.r != null and gang.r.helm_weg
func _helm_mitte() -> Vector3: var r: Node3D = gang.r; return (r.rh[r.bi.head] as Vector3) + Vector3(0, .085, -.012)
func _helm_am_kopf() -> Transform3D: var r: Node3D = gang.r; return gang.lage() * Transform3D(Basis(r.R[r.bi.head]), (r.P[r.bi.head] as Vector3) + r.R[r.bi.head] * (_helm_mitte() - (r.rh[r.bi.head] as Vector3)))
func _helm_bauen() -> Node3D:
	var r: Node3D = gang.r; var k := Node3D.new(); k.name = "helm"; var tief := INF; var mi := _helm_mitte(); if r.helm_art == "ohne": k.free(); return null
	for n: String in ["helm_integral"] if r.helm_art == "integral" else ["helm_jet", "brille"]:
		if not r.mesh.has(n): continue
		var alt: MeshInstance3D = r.mesh[n]; var m := MeshInstance3D.new(); m.mesh = alt.mesh; m.material_override = alt.material_override; for i in alt.get_surface_override_material_count(): m.set_surface_override_material(i, alt.get_surface_override_material(i))
		m.position = -mi; k.add_child(m); if n != "brille": tief = minf(tief, alt.mesh.get_aabb().position.y - mi.y)
	_helm_unten = -tief if tief < INF else .13
	for h: String in ["l", "r"]:                                                          # Griffe: unten seitlich am Rand, Finger nach vorn oben, Daumen am Rand
		var g := 1.0 if h == "r" else -1.0; var gr := Node3D.new(); gr.name = "griff_" + h; var la := Vector3(-g * .10, .80, -.42).normalized(); var fl := Vector3(-g, 0, 0); var qu := (fl.cross(la) * g).normalized(); gr.transform = Transform3D(Basis(la, qu, la.cross(qu)).orthonormalized(), Vector3(g * .128, -.045, .0)); k.add_child(gr)
		gr = Node3D.new(); gr.name = "griff_oben_" + h; la = Vector3(-g * .12, -.88, -.42).normalized(); qu = (fl.cross(la) * g).normalized(); gr.transform = Transform3D(Basis(la, qu, la.cross(qu)).orthonormalized(), Vector3(g * .128, .012, -.01)); k.add_child(gr)          # zum Tragen und Abstellen: Hand von oben
	return k
## Beide Haende an den Helm, hochziehen, vor den Bauch, dann mit einer Hand neben sich
func helm_ablegen() -> void:
	if not _bereit() or helm_ist_ab() or gang.r.helm_art == "ohne" or phase != "sitzt": return
	var k := _helm_bauen(); if k == null: return
	helm_liegt = k; add_child(k); k.visible = false; k.global_transform = _helm_am_kopf(); var wo := _helm_platz(); var g: float = wo.g; var nah := "r" if g > 0.0 else "l"
	_tun.append({f = _t_helm_folgt, k = k, inn = {f = _t_greif, k = k, hs = ["l", "r"], namen = {l = "griff_l", r = "griff_r"}, sek = .55, finger = "umarmung", pol = Vector3(0, -.3, -.6)}})
	_tun.append({f = func(_dt: float, _s: Dictionary) -> bool: k.visible = true; gang.r.helm_ab(true); return true}); var ab := _helm_am_kopf
	_tun.append({f = _t_bring, k = k, sek = .50, soll = func() -> Transform3D: var x: Transform3D = ab.call(); return Transform3D(x.basis * Basis(Vector3.RIGHT, -.18), x.origin + x.basis.y * .25 + x.basis.z * -.05)})
	_tun.append({f = _t_bring, k = k, sek = .55, soll = func() -> Transform3D: return _sitz_x(Vector3(g * .10, _ueber(), -.30), 0.0)})
	_tun.append({f = func(_dt: float, _s: Dictionary) -> bool: var q := _gehalten(k); var fern := "l" if nah == "r" else "r"; (q.hs as Array).erase(fern); _stuetze(fern); q.G[nah] = _griff(k, "griff_oben_" + nah, nah); _an_ding(q, nah, .30); _seit_soll = g * minf(.25, wo.seit); _nicht_vor = wo.boden; return true})
	_tun.append({f = _t_bring, k = k, sek = .42, bogen = .03, soll = func() -> Transform3D: return _neben_x(g, wo)}); _tun.append({f = func(_dt: float, _s: Dictionary) -> bool: _seit_soll = g * float(wo.seit); return true})          # erst um die Tischkante herum, dann hinunter
	_tun.append({f = _t_bring, k = k, sek = .55, genau = true, soll = func() -> Transform3D: return wo.x}); _tun.append({f = _t_los, k = k, x = wo.x}); _tun.append({f = func(_dt: float, _s: Dictionary) -> bool: _seit_soll = 0.0; _nicht_vor = false; _frei("l" if nah == "r" else "r", .4); _sag("helm_ab"); return true})
## So hoch muss der Helm vor der Brust sein, damit er ueber der Tischplatte ist (Mitte ueber der Sitzflaeche)
func _ueber() -> float: return maxf(.46, float(p.get("tisch_hoch", .75)) - _hoch + _helm_unten + .06)
func _neben_x(g: float, wo: Dictionary) -> Transform3D: var x := _sitz_x(Vector3(g * .49, _ueber() - .10, -.04), -g * .35); return x if wo.boden else Transform3D((wo.x as Transform3D).basis, (wo.x as Transform3D).origin + Vector3.UP * .16)
## Die andere Hand stuetzt sich auf die Tischkante
func _stuetze(h: String) -> void:
	var g := 1.0 if h == "r" else -1.0; var la := Vector3(-g * .30, 0, -.95).normalized(); var qu := (Vector3.DOWN.cross(la) * g).normalized()
	_hand(h, func() -> Transform3D: var x := _sitz_x(Vector3(g * .20, float(p.get("tisch_hoch", .75)) - _hoch + .028, -.36), 0.0); return Transform3D(x.basis * Basis(la, qu, la.cross(qu)).orthonormalized(), x.origin), .45, "", _pol(h), .06, true)
func _sitz_x(o: Vector3, dreh: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, bg + dreh), Vector3(bo.x, _y0 + _hoch, bo.z) + Basis(Vector3.UP, bg) * o)
## Neben ihn: auf die Bank, mit einem Stuhl auf den Boden daneben
func _helm_platz() -> Dictionary:
	var bank := not _hat_stuhl(); var weit := [9.0, 9.0]
	if gang.r.is_inside_tree():
		var q := PhysicsRayQueryParameters3D.new(); q.collision_mask = 2; var sp: PhysicsDirectSpaceState3D = gang.r.get_world_3d().direct_space_state
		for i in 2: q.from = _sitz_x(Vector3(.26 if i == 1 else -.26, .10 if bank else -.33, .02), 0.0).origin; q.to = q.from + Basis(Vector3.UP, bg).x * (.9 if i == 1 else -.9); var t := sp.intersect_ray(q); weit[i] = .9 if t.is_empty() else q.from.distance_to(t.position)
	var g := 1.0 if weit[1] >= weit[0] else -1.0
	if bank: var e: Vector3 = p.get("einstieg", p.ort); var zum := Basis(Vector3.UP, bg).x.dot(_flach(e - (p.ort as Vector3))); if absf(zum) > .05: g = -signf(zum) if weit[0 if zum > 0.0 else 1] > .30 else g          # auf der Seite, wo er nicht wieder hinaus muss
	var x := _sitz_x(Vector3(g * .37, 0.0, .0) if bank else Vector3(g * .42, -_hoch, -.06), -g * .5); x.origin.y += _helm_unten; return {x = x, g = g, seit = .10 if bank else SEIT, boden = not bank}
func _t_helm_folgt(dt: float, s: Dictionary) -> bool:
	if not is_instance_valid(s.k): return true
	(s.k as Node3D).global_transform = _helm_am_kopf(); s.inn.t = s.t; return _t_greif(dt, s.inn)
## Vor dem Aufstehen: Helm holen und wieder aufsetzen
var _helm_hoch := false
func helm_aufsetzen() -> void:
	_helm_hoch = false
	if helm_liegt == null or not is_instance_valid(helm_liegt): if gang and gang.r: gang.r.helm_ab(false)
	if helm_liegt == null or not is_instance_valid(helm_liegt): return
	var k := helm_liegt; var rel: Vector3 = gang.lage().affine_inverse() * k.global_position; var g := 1.0 if rel.x > 0.0 else -1.0; var nah := "r" if g > 0.0 else "l"; var fern := "l" if nah == "r" else "r"; var bank := not _hat_stuhl(); var rel_x := k.global_transform
	if _gehalten(k).is_empty():
		_tun.append({f = func(_dt: float, _s: Dictionary) -> bool: _seit_soll = g * (.10 if bank else SEIT); _nicht_vor = not bank; _stuetze(fern); return true}); _tun.append({f = _t_greif, k = k, hs = [nah], namen = {nah: "griff_oben_" + nah}, sek = .55, finger = "umarmung"})
		_tun.append({f = func(_dt: float, _s: Dictionary) -> bool: _seit_soll = 0.0; _nicht_vor = false; return true}); _tun.append({f = _t_bring, k = k, sek = .42, soll = func() -> Transform3D: return _neben_x(g, {x = rel_x, boden = not bank})}); _tun.append({f = _t_bring, k = k, sek = .42, bogen = .03, soll = func() -> Transform3D: return _sitz_x(Vector3(g * .06, _ueber(), -.30), 0.0)})
	else: _seit_soll = 0.0; _nicht_vor = false; _tun.append({f = _t_bring, k = k, sek = .42, soll = func() -> Transform3D: return _sitz_x(Vector3(g * .06, _ueber(), -.30), 0.0)})
	_tun.append({f = func(_dt: float, s: Dictionary) -> bool:
		var q := _gehalten(k); if q.is_empty(): return true
		if not s.has("los"): s.los = true; q.G[fern] = _griff(k, "griff_" + fern, fern); if not fern in q.hs: q.hs.append(fern)
		if not s.has("zu"): s.zu = true; _an_ding(q, fern, .28); q.G[nah] = _griff(k, "griff_" + nah, nah); _an_ding(q, nah, .28)
		return s.t > .30})
	_tun.append({f = func(_dt: float, _s: Dictionary) -> bool: _helm_hoch = true; return true})
	_tun.append({f = _t_bring, k = k, sek = .55, soll = func() -> Transform3D: var x := _helm_am_kopf(); return Transform3D(x.basis * Basis(Vector3.RIGHT, -.15), x.origin + x.basis.y * .24 + x.basis.z * -.04)}); _tun.append({f = _t_bring, k = k, sek = .38, soll = _helm_am_kopf})
	_tun.append({f = func(_dt: float, _s: Dictionary) -> bool: gang.r.helm_ab(false); k.visible = false; return true}); _tun.append({f = _t_los, k = k, ziel = func(kk: Node3D) -> void: kk.queue_free(); helm_liegt = null}); _tun.append(_t_sag("helm_auf"))

# ================================================================ Koerper schreiben (ruft zufuss_gang.gd bild)
func _haltung(dt: float) -> bool:
	if not _k or _z.size() != Gang.ZAHL: return false
	var r: Node3D = gang.r; var L: Array[Quaternion] = r.L; var bi: Dictionary = r.bi; var rh: PackedVector3Array = r.rh; r.global_transform = gang.lage(); _tritte(dt); var inv: Transform3D = gang.lage().affine_inverse()
	var atem := sin(_zeit * 1.5); var eins := Quaternion.IDENTITY; var bq := Gang._quat(_z[1]); var wi := Gang._quat(_z[2]); if _lehn < 1.0: bq = eins.slerp(bq, _lehn); wi = eins.slerp(wi, _lehn)
	var ziel := Vector2.ZERO; if schau_zu != Vector3.INF and (_tun.is_empty() or not _tun[0].get("isst", false)): var d: Vector3 = inv * schau_zu - (r.P[bi.head] as Vector3); ziel = Vector2(clampf(atan2(d.x, -d.z), -1.0, 1.0), clampf(atan2(d.y, Vector2(d.x, d.z).length()), -.6, .20))          # beim Essen schaut er aufs Essen, nicht zur Bedienung
	_ew0 = _weich(_ew0, _ewil, dt, 10.0); _ew = _weich(_ew, _ew0, dt, 10.0); var ha := Gang._quat(_z[3]); var ko := Gang._quat(_z[4])
	if _ew > .002 and _ez.size() == Gang.ZAHL: wi = wi.slerp(Gang._quat(_ez[2]), _ew * minf(.6, _ekopf * 2.0)); ha = ha.slerp(Gang._quat(_ez[3]), _ew * _ekopf); ko = ko.slerp(Gang._quat(_ez[4]), _ew * _ekopf)
	var vor := _vorn + _ew * .10
	_kopf = _kopf.lerp(ziel * (1.0 - .7 * _ew), 1.0 - exp(-dt * 4.0)); bq = Quaternion(Vector3.BACK, _roll - (_seit + _platz_s) * .30) * Quaternion(Vector3.RIGHT, -vor * .30) * bq; var hm := inv * bo; L[0] = bq; r.R[0] = bq; r.wurzel = hm - bq * (r._hip_off as Vector3) - rh[0]
	wi = Quaternion(Vector3.RIGHT, -(_ruhe_k + vor * .85) / 3.0 + atem * .0035) * Quaternion(Vector3.UP, -_kopf.x * .06 + _dreh / 3.0) * Quaternion(Vector3.BACK, -_roll * .5 - (_seit + _platz_s) * .30) * wi; L[bi.spine_01] = wi; L[bi.spine_02] = wi; L[bi.spine_03] = wi
	L[bi.neck_01] = Quaternion(Vector3.UP, -_kopf.x * .34) * Quaternion(Vector3.RIGHT, _kopf.y * .35 + vor * .25) * Quaternion(Vector3.BACK, (_seit + _platz_s) * .35) * ha; L[bi.head] = Quaternion(Vector3.UP, -_kopf.x * .48) * Quaternion(Vector3.RIGHT, _kopf.y * .6 + vor * .22) * ko
	for i in 2:
		var s: String = Gang.S[i]; var sg := -1.0 if i == 0 else 1.0; L[bi["clavicle_" + s]] = Quaternion(Vector3.BACK, sg * atem * .010) * Gang._quat(_z[5 + i]); L[bi["upperarm_" + s]] = Gang._quat(_z[7 + i]); L[bi["lowerarm_" + s]] = Gang._quat(_z[9 + i]); L[bi["hand_" + s]] = Gang._quat(_z[11 + i]); r._fing_ist[s].ziel = "locker"
	r._fk(); var beug := 0.0
	for i in 2:
		var s: String = Gang.S[i]; var sg := -1.0 if i == 0 else 1.0; var th: int = bi["thigh_" + s]; var fu: int = bi["foot_" + s]; var zk: Vector3 = gang._knoechel(i, inv * (gang._fp[i] as Vector3)); var d := zk - (r.P[th] as Vector3); var tief := clampf(1.0 - d.length() / float(gang._lm), 0.0, .5)
		var fv := Basis(Vector3.UP, wrapf(gang._fg[i] - gang.gier, -PI, PI) * .5) * Vector3(sg * .10, 0, -1); var pol: Vector3 = gang._knie_weg(i, fv + Vector3.UP * 1.6 * tief, d.normalized(), Vector3.ZERO, dt); r._ik(th, bi["calf_" + s], fu, zk, pol, r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(fu, gang._fuss_ganz(i)); L[bi["ball_" + s]] = eins; beug = maxf(beug, (bq * Vector3.UP).angle_to(r.R[th] * Vector3.UP))
	r._fk(); gang._haende(dt); r._emo_t = maxf(r._emo_t - dt, 0.0); r._emo_k = _weich(r._emo_k, 1.0 if r._emo_t > .25 else 0.0, dt, 8.0); r._sitz = clampf(beug / 1.35, 0.0, 1.0); r._wind = r._wind.lerp(Vector3(0, 0, .3), minf(1.0, dt * 3.0)); gang._mischen(dt); return true
