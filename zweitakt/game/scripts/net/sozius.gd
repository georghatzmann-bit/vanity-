extends Node
## HINTEN MITFAHREN. Der Gastgeber fuehrt eine kleine Liste, wer bei wem sitzt, und schickt sie immer ganz. Alle anderen aeussern Wuensche. Allein ist man selbst der Gastgeber.
##   sitze            m -> {f Fahrer, p 1 steigt auf | 2 faehrt | 3 steigt ab, s Seite -1 | 1}
##   will(f) · ab() · taste() (F oder U beim Mitfahrer) · runter() (der Fahrer bittet abzusteigen) · winke() · loesen(m)
##   fahrer_von(m) · mitfahrer_von(f) · ich_fahre_mit() · hinter_mir() · moped_von(nr) · grund(f) -> "" | Satz · geaendert(m, f, p)
## Der Fahrer rechnet das Moped, sonst niemand: Der Mitfahrer sitzt bei jedem Zuschauer genau auf dem Moped, das der gerade sieht. Er kann also nie nachhaengen.
## Nachricht "sozius": Wunsch {a = will|da|ab|runter|winkt|klopft|nimmt, f, s, v}, Antwort {n, l = [[m, f, p, s], ...], zu = [nr, ...]} oder {a = "nein", g} oder {a = "sagt", w, f, m}
signal geaendert(m: int, f: int, p: int)
const Paket := preload("res://scripts/net/paket.gd"); const Platz := preload("res://scripts/bike/sozius_platz.gd"); const Haltung := preload("res://scripts/bike/sozius_haltung.gd"); const Crash := preload("res://scripts/bike/crash.gd")
const WEIT := 2.6; const SAETZE := {
	einsitz = "Zwei Leute, ein Sitz. Einer zu viel.", rasten = "Hinten fehlen die Rasten. Die gibt es im Laden.", auto = "Im Rocks ist vorn noch kein Platz für dich.", ladung = "Hinten ist Ladung drauf.", voll = "Da sitzt schon jemand.",
	rennen = "Nicht im Rennen.", gesucht = "Erst die Streife abhängen.", allein = "Fährt gerade lieber allein.", faehrt = "Er muss erst anhalten.", weit = "Du bist zu weit weg.", weg = "Das ging gerade nicht."}
var sitze := {}; var net: Node = null; var probe := false          ## probe = Pruefstand ohne Netz
var _h := {}                              ## m -> Haltung
var _nr := 0; var _alt := -1; var _nach := {}; var _suche := 0.0; var _allein := {}; var _t := 0.0; var _los := {}; var _rate := {}; var _ziel := 0; var _ziel_s := -1.0; var _ziel_t := 0.0; var _gewicht := 0; var _tast := 0.0; var _winkt := {}; var _bote := 0.0; var _angebot := []; var _nimmt_alt := 0
func _init() -> void: name = "Sozius"; add_to_group("sozius"); process_priority = 30
static func hole() -> Node: var b := Engine.get_main_loop() as SceneTree; return b.get_first_node_in_group("sozius") if b else null

# ------------------------------------------------------------------ Auskunft
func online() -> bool: return is_instance_valid(net) and bool(net.online) and net.players.size() > 0
func fuehrt() -> bool: return not online() or bool(net.gastgeber)
func ich() -> int: return int(net.ich) if online() else 1
func fahrer_von(m: int) -> int: return int(sitze[m].f) if sitze.has(m) else 0
func mitfahrer_von(f: int) -> int:
	for m: int in sitze: if int(sitze[m].f) == f: return m
	return 0
func ich_fahre_mit() -> bool: return sitze.has(ich())
func hinter_mir() -> int: return mitfahrer_von(ich())
func _knoten(nr: int) -> Node3D: var k: Variant = net.players[nr].get("knoten") if is_instance_valid(net) and net.players.has(nr) else null; return k if is_instance_valid(k) else null
func moped_von(nr: int) -> Node3D:
	if nr == ich(): return Game.player if is_instance_valid(Game.player) else null
	var k := _knoten(nr); return k.n if k and is_instance_valid(k.n) else null
func figur_von(nr: int) -> Node3D:
	var m := moped_von(nr); var r: Variant = m.get("rider") if m else null; return r if is_instance_valid(r) and r.get("skel") != null else null
func name_von(nr: int) -> String: return str(net.players[nr].name) if is_instance_valid(net) and net.players.has(nr) else "Freund"
func _zu_fuss(nr: int) -> bool:
	if nr == ich(): return Game.zu_fuss()
	var k := _knoten(nr); return k != null and k.fuss != null and bool(k.fuss.an)
func _ort(nr: int) -> Vector3:
	if nr == ich(): return Game.ich().global_position if is_instance_valid(Game.ich()) else Vector3.INF
	var k := _knoten(nr); return k.ort() if k else Vector3.INF
func _cfg(nr: int) -> Dictionary: return Game.config() if nr == ich() else (net.players[nr].get("cfg", {}) if net.players.has(nr) else {})
func _st(nr: int) -> RefCounted:
	if nr == ich(): return Game.player.st if is_instance_valid(Game.player) else null
	var k := _knoten(nr); return k.st if k else null
## Warum es bei f gerade nicht geht (Kennwort), "" = geht
func _kennwort(f: int) -> String:
	if f == ich() or not net.players.has(f) or bool(net.players[f].get("fehlt", false)): return "weg"
	if mitfahrer_von(f) != 0: return "voll"
	if _zu_fuss(f) or fahrer_von(f) != 0: return "weg"
	if _allein.get(f, 0) == 1: return "allein"
	if _allein.get(f, 0) == 2: return "ladung"
	return Platz.geht(_cfg(f))
func grund(f: int) -> String: var k := _kennwort(f); return "" if k == "" else str(SAETZE.get(k, SAETZE.weg))

# ------------------------------------------------------------------ Wuensche
func _wunsch(d: Dictionary, sicher := true) -> void:
	if fuehrt(): _nimm_wunsch(ich(), d)
	else: d.t = "sozius"; net._an(1, d, sicher)
## Ich will bei f aufsteigen: erst hinten ans Moped gehen, dann fragen
func will(f: int) -> void:
	var fu: Node3D = Game.fuss; if not is_instance_valid(fu) or fu.zustand != fu.Z.LAUFEN or ich_fahre_mit(): return
	var g := grund(f); if g == "" and int(fu.get("_gesucht")) > 0: g = SAETZE.gesucht
	if g != "": _sag(g); return
	var m := moped_von(f); if m == null: return
	var l := m.global_transform.affine_inverse() * fu.global_position; _ziel = f; _ziel_t = 0.0; _ziel_s = -1.0 if l.x < .15 else 1.0
	if not _platz_frei(m, _ziel_s): _ziel_s = -_ziel_s
	if not _platz_frei(m, _ziel_s): _ziel = 0; _sag("Kein Platz. Rollt ein Stück weiter.")
func _platz_da(m: Node3D, s: float) -> Vector3:
	var o: Dictionary = Platz.marken(m); if o.is_empty(): return Vector3.INF
	var x := m.global_transform; var fw := -x.basis.z; fw.y = 0.0; if fw.length() < .3: return Vector3.INF
	fw = fw.normalized(); var re := fw.cross(Vector3.UP); return x.origin + re * .62 * s - fw * (float(o.sitz.z) + .06)
func _platz_frei(m: Node3D, s: float) -> bool: var p := _platz_da(m, s); return p.is_finite() and Game.fuss._frei(Vector3(p.x, Game.fuss._boden(p, 1.0) + .03, p.z), true)
func ab() -> void: if ich_fahre_mit(): _wunsch({a = "ab", s = 0})
func runter() -> void:
	var x := hinter_mir(); if x == 0 or int(sitze[x].p) == 3 or _t < float(_rate.get("runter", -1.0)): return
	_rate["runter"] = _t + .4; _wunsch({a = "runter"})
## F oder U, waehrend ich hinten sitze: im Stand absteigen, in Fahrt dem Fahrer auf die Schulter klopfen
func taste() -> void:
	var m := ich(); if not sitze.has(m) or int(sitze[m].p) != 2: return
	var st := _st(int(sitze[m].f)); if st == null: loesen(m); return
	if (st.velocity as Vector3).length() < 1.6 and not st.airborne: ab(); return
	if _tast > 0.0: return
	_tast = 2.0; if _h.has(m): _h[m].geste("klopfen")
	_wunsch({a = "klopft"})
## Einem Freund in der Naehe zuwinken: "Nimm mich mit"
func winke() -> bool:
	if not online() or _tast > 0.0 or ich_fahre_mit(): return false
	var best := 0; var bd := 40.0
	for nr: int in net.players:
		if nr == ich() or _zu_fuss(nr) or _kennwort(nr) != "": continue
		var d := _ort(nr).distance_to(_ort(ich())); if d < bd and d > WEIT: bd = d; best = nr
	if best == 0: return false
	_tast = 5.0; _wunsch({a = "winkt", f = best}); Events.toast.emit("Mitfahren", "%s weiß jetzt, dass du mitwillst." % name_von(best), "info"); return true
func _sag(s: String) -> void: Events.toast.emit("Mitfahren", s, "info")

# ------------------------------------------------------------------ Gastgeber
func _bremse(m: int, a: String, sek: float) -> bool:
	var k := "%d%s" % [m, a]; if _t < float(_rate.get(k, -1.0)): return false
	_rate[k] = _t + sek; return true
func _nimm_wunsch(m: int, d: Dictionary) -> void:
	match str(d.get("a", "")):
		"will":
			var f := int(d.get("f", 0)); var g := _pruefe(m, f); if not _bremse(m, "will", .5): return
			if g != "": _nein(m, g); return
			sitze[m] = {f = f, p = 1, s = -1.0 if float(d.get("s", -1)) < 0.0 else 1.0, t = 0.0}; _fertig(m)
		"da": if sitze.has(m) and int(sitze[m].p) == 1: sitze[m].p = 2; sitze[m].t = 0.0; _fertig(m)
		"ab":
			if not sitze.has(m): return
			if int(d.get("s", 0)) == 1: _streiche(m)
			else: _steigt_ab(m)
		"runter": var x := mitfahrer_von(m); if x != 0: _steigt_ab(x)
		"klopft": if sitze.has(m) and _bremse(m, "klopft", 1.5): _melde("klopft", m, int(sitze[m].f))
		"winkt": var f := int(d.get("f", 0)); if f != m and _bremse(m, "winkt", 4.5) and net.players.has(f) and _ort(m).distance_to(_ort(f)) < 46.0: _melde("winkt", m, f)
		"nimmt": _allein[m] = clampi(int(d.get("v", 0)), 0, 2); _schicke()
func _pruefe(m: int, f: int) -> String:
	if m == f or not net.players.has(m): return "weg"
	if sitze.has(m) or mitfahrer_von(m) != 0: return "weg"
	var k := _kennwort_gast(f); if k != "": return k
	var st := _st(f); var mo := moped_von(f); if st == null: return "weg"
	if st.crashed: return "weg"
	if (st.velocity as Vector3).length() > 2.0: return "faehrt"
	var kn := _knoten(f); if kn and int(kn.halle) != 0: return "weg"
	if _modus() or _drag(f): return "rennen"
	return "weit" if _ort(m).distance_to(mo.global_position if mo else (st.transform as Transform3D).origin) > 4.5 else ""
func _kennwort_gast(f: int) -> String:
	if not net.players.has(f) or bool(net.players[f].get("fehlt", false)) or _zu_fuss(f) or fahrer_von(f) != 0: return "weg"
	if mitfahrer_von(f) != 0: return "voll"
	return "allein" if _allein.get(f, 0) == 1 else "ladung" if _allein.get(f, 0) == 2 else Platz.geht(_cfg(f))
func _modus() -> bool: var mo: Variant = net.get("modus") if is_instance_valid(net) else null; return mo is Object and is_instance_valid(mo) and str(mo.get("art") if mo.get("art") != null else "") not in ["", "frei"]
func _drag(f: int) -> bool: var rn := get_tree().get_first_node_in_group("rennen"); return rn != null and rn.has_method("laeuft") and rn.laeuft(f)
func _steigt_ab(m: int) -> void:
	var e: Dictionary = sitze[m]; var st := _st(int(e.f)); if int(e.p) == 3 or st != null and (st.velocity as Vector3).length() > 1.8: return
	e.p = 3; e.t = 0.0; _fertig(m)
func _streiche(m: int) -> void:
	if not sitze.has(m): return
	var f := int(sitze[m].f); if bool(sitze[m].get("gefallen", false)): _fiel[m] = _t
	sitze.erase(m); _ende(m); geaendert.emit(m, f, 0); _schicke()
var _fiel := {}          ## Nummer -> wann mit dem Moped gestuerzt. Geht mit der Liste raus: bei den anderen kommt die Liste an, bevor ihr Bild den Sturz zeigt
func _fertig(m: int) -> void: var e: Dictionary = sitze[m]; _wechsel(m, e); geaendert.emit(m, int(e.f), int(e.p)); _schicke()
func _schicke(nur := 0) -> void:
	if not online() or not net.gastgeber: return
	_nr = maxi(_nr, _alt) + 1; var l := []; for m: int in sitze: l.append([m, int(sitze[m].f), int(sitze[m].p), int(sitze[m].s)])
	var zu := []; for nr: int in _allein: if int(_allein[nr]) != 0: zu.append([nr, int(_allein[nr])])
	var d := {t = "sozius", n = _nr, l = l, zu = zu}; for m: int in _fiel.keys(): if _t - float(_fiel[m]) > 1.0 or sitze.has(m): _fiel.erase(m)
	if not _fiel.is_empty(): d.fi = _fiel.keys()
	if nur == 0: net.an_alle(d)
	elif net._pid.has(nur): net._an(net._pid[nur], d)
	_bote = 5.0
func _nein(m: int, g: String) -> void:
	if m == ich(): _sag(SAETZE.get(g, SAETZE.weg)); return
	if net._pid.has(m): net._an(net._pid[m], {t = "sozius", a = "nein", g = g})
func _melde(w: String, m: int, f: int) -> void:
	_zeig_meldung(w, m, f); if online(): net.an_alle({t = "sozius", a = "sagt", w = w, m = m, f = f})
func _zeig_meldung(w: String, m: int, f: int) -> void:
	if w == "winkt":
		_winkt[m] = 12.0; var k := _knoten(m); if k and k.has_method("zeige_wunsch"): k.zeige_wunsch("will mitfahren")
	elif w == "klopft" and m != ich() and _h.has(m): _h[m].geste("klopfen")
	if f == ich(): Events.toast.emit(name_von(m), "Will mitfahren. Halt an, dann steigt er auf." if w == "winkt" else "Will absteigen. Halt an.", "info")
func _vom_netz(von: int, d: Dictionary) -> void:
	if net.gastgeber:
		var a := Paket.wort(d, "a", 8); if a != "": _nimm_wunsch(von, {a = a, f = int(Paket.zahl(d, "f", 0, 16, 0)), s = Paket.zahl(d, "s", -1, 1, 0), v = Paket.zahl(d, "v", 0, 2, 0)})
		return
	var art := Paket.wort(d, "a", 8)
	if art == "nein": _ziel = 0; _sag(SAETZE.get(Paket.wort(d, "g", 10), SAETZE.weg)); return
	if art == "sagt": var w := Paket.wort(d, "w", 8); if w in ["winkt", "klopft"]: _zeig_meldung(w, int(Paket.zahl(d, "m", 0, 16, 0)), int(Paket.zahl(d, "f", 0, 16, 0)))
	if art != "" or not d.get("l") is Array: return
	var n := int(Paket.zahl(d, "n", 0, 2000000000, 0)); if n <= _alt and _alt - n < 100000: return
	_alt = n; var neu := {}
	for z: Variant in (d.l as Array).slice(0, 8):
		if not z is Array or z.size() != 4 or not z.all(func(v: Variant) -> bool: return (v is float or v is int) and is_finite(float(v))): continue
		var m := int(z[0]); if m >= 1 and m <= 16 and int(z[1]) >= 1 and int(z[1]) <= 16 and m != int(z[1]) and int(z[2]) in [1, 2, 3]: neu[m] = {f = int(z[1]), p = int(z[2]), s = -1.0 if float(z[3]) < 0.0 else 1.0, t = 0.0}
	_allein.clear(); if d.get("zu") is Array:
		for z: Variant in (d.zu as Array).slice(0, 16): if z is Array and z.size() == 2 and (z[0] is float or z[0] is int) and (z[1] is float or z[1] is int): _allein[int(z[0])] = clampi(int(z[1]), 0, 2)
	var fi: Array = (d.fi as Array).slice(0, 8).filter(func(v: Variant) -> bool: return v is float or v is int).map(func(v: Variant) -> int: return int(v)) if d.get("fi") is Array else []
	for m: int in sitze.keys():
		if neu.has(m) and int(neu[m].f) == int(sitze[m].f): continue
		if m in fi and not neu.has(m) and _h.has(m) and not bool(sitze[m].get("gefallen", false)):
			if not sitze[m].has("faellt"): sitze[m].faellt = .5          # mein Bild haengt etwas nach: er faellt mit, sobald ich das Moped fallen sehe
			continue
		var f := int(sitze[m].f); sitze.erase(m); _ende(m); geaendert.emit(m, f, 0)
	for m: int in neu:
		var war: int = int(sitze[m].p) if sitze.has(m) else 0; if war == int(neu[m].p): continue
		if war > 0: neu[m].merge({gefallen = sitze[m].get("gefallen", false)}, true)
		sitze[m] = neu[m]; _wechsel(m, sitze[m]); geaendert.emit(m, int(neu[m].f), int(neu[m].p))

# ------------------------------------------------------------------ Figuren hinsetzen und wieder hergeben
func _wechsel(m: int, e: Dictionary) -> void:
	if m == ich() and int(e.p) == 1: _ziel = 0; if is_instance_valid(Game.fuss): Game.fuss.fern = {}
	if int(e.p) == 3 and _h.has(m): _h[m].ab()
	elif int(e.p) == 3: e.stumm = true
	if int(e.p) == 1 and int(e.f) == ich(): Events.toast.emit(name_von(m), "Steigt hinten auf.", "info")
## Der Fahrer hat unterwegs auf etwas ohne zweiten Platz gewechselt (Opel Rocks, Hoeckersitz)
func _ohne_platz(e: Dictionary) -> bool: return online() and Platz.geht(_cfg(int(e.f))) != ""
## Haltung anlegen, sobald Figur und Moped da sind (die Modelle laden im Hintergrund)
func _hinsetzen(m: int, e: Dictionary) -> void:
	if _ohne_platz(e): loesen(m); return
	var mo := moped_von(int(e.f)); var r := figur_von(m); if mo == null or r == null or bool(e.get("gefallen", false)) or r.get("_puppe"): return
	if m == ich():
		var fu: Node3D = Game.fuss
		if not is_instance_valid(fu) or not fu.sitzt_hinten() and not fu.hinten_auf(): loesen(m); return
		_kamera(mo, r)
	else:
		var k := _knoten(m); if k == null: return
		k.sitz_bei = mo
	var h: RefCounted = Haltung.new(); h.an(r, mo, float(e.s), int(e.p) >= 2); _h[m] = h; if int(e.p) == 3: h.ab()
	if _los.has(m): _los.erase(m)
## Der Platz ist weg: Figur steht neben dem Moped und gehoert wieder zufuss.gd (ich) oder mitfuss.gd (die anderen)
func _ende(m: int) -> void:
	var h: RefCounted = _h.get(m); _h.erase(m)
	if m == ich():
		_ziel = 0; var fu: Node3D = Game.fuss; _kamera(null, null)
		if is_instance_valid(fu) and fu.sitzt_hinten():
			var p: Transform3D = h.platz() if h != null and is_instance_valid(h.moped) and h.moped.is_inside_tree() else Transform3D(Basis(Vector3.UP, fu.gier), fu.global_position); fu.hinten_ab(p.origin, p.basis.get_euler().y, h != null and h.phase == "unten")
		return
	var k := _knoten(m); if k == null: return
	if h == null: k.sitz_bei = null; return
	_los[m] = {t = 0.0, h = h}          # bleibt stehen, bis seine eigenen Meldungen ihn uebernehmen
func _uebergabe(dt: float) -> void:
	for m: int in _los.keys():
		var e: Dictionary = _los[m]; e.t += dt; var k := _knoten(m); if k == null: _los.erase(m); continue
		var r: Variant = e.h.r; if k.fuss != null and k.fuss.an: k.sitz_bei = null; _los.erase(m); continue
		if e.t > 1.6 or not is_instance_valid(r) or r.get("_puppe"):
			k.sitz_bei = null; _los.erase(m); if is_instance_valid(r) and not r.get("_puppe") and is_same(r.get("gang"), e.h): r.set("gang", null); r.top_level = false; r.transform = Transform3D.IDENTITY
## Kamera an das fremde Moped haengen (mo) oder zurueck ans eigene (null)
func _kamera(mo: Node3D, fig: Node3D) -> void:
	var c: Variant = Game.camera; var rig: Node = c.get_parent() if is_instance_valid(c) and is_instance_valid(c.get_parent()) and c.get_parent().has_method("mitfahren") else null; if rig == null: return
	if mo: rig.mitfahren(mo, fig)
	elif rig.gast != null or rig.bike != Game.player: rig.mitfahren(Game.player, null)
## Notausstieg, geht immer, auch wenn die Leitung weg ist
func loesen(m: int) -> void:
	if fuehrt(): _streiche(m)
	elif m == ich():
		_wunsch({a = "ab", s = 1}); if sitze.has(m): var f := int(sitze[m].f); sitze.erase(m); _ende(m); geaendert.emit(m, f, 0)
	elif sitze.has(m) and int(sitze[m].f) == ich(): _wunsch({a = "runter"})
func alle_runter() -> void:
	for m: int in sitze.keys(): loesen(m)
## Das Moped stuerzt: Der Mitfahrer faellt im selben Bild, mit seinem eigenen Schwung
func _sturz(m: int, e: Dictionary, mo: Node3D) -> void:
	e.gefallen = true; var h: RefCounted = _h[m]; var r: Node3D = h.r; _h.erase(m); var st: RefCounted = mo.st; var B: Basis = (st.transform as Transform3D).basis.orthonormalized(); var v: Vector3 = st.velocity; var w: Vector3 = st.angular
	var vor: Vector3 = e.get("v", v); if v.length() > vor.length(): vor = v
	var a := Crash.abwurf(Crash.art_fern(v, w, vor, B), 3.0, v, w, vor, B, B * Vector3(0, .55, .55)); var plan := {w = a.w, art = "rutscher", moped = mo}
	if m == ich():
		if is_instance_valid(Game.fuss): Game.fuss.hinten_sturz(a.v, plan); _kamera(null, null)
	else:
		r.ragdoll(true, a.v, plan); var k := _knoten(m); if k: k.sitz_bei = null
	var f := figur_von(int(e.f)); if f and f.has_method("puppe_koerper") and r.has_method("puppe_koerper"): _nicht_stossen.call_deferred(f, r)          # sonst sprengt es die beiden auseinander
	if fuehrt(): _streiche(m)
func _gefallen_weg(m: int) -> void: if sitze.has(m): var f := int(sitze[m].f); sitze.erase(m); geaendert.emit(m, f, 0)
static func _nicht_stossen(a: Node3D, b: Node3D) -> void:
	if not is_instance_valid(a) or not is_instance_valid(b): return
	for x: Variant in a.puppe_koerper(): for y: Variant in b.puppe_koerper(): if is_instance_valid(x) and is_instance_valid(y): (x as PhysicsBody3D).add_collision_exception_with(y)

# ------------------------------------------------------------------ Je Bild
func _process(dt: float) -> void:
	_t += dt; _tast = maxf(0.0, _tast - dt); _anmelden(dt); if not online() and not probe: _leer(); return
	for m: int in _winkt.keys():
		_winkt[m] -= dt; if _winkt[m] <= 0.0 or sitze.has(m): _winkt.erase(m); var k := _knoten(m); if k and k.has_method("zeige_wunsch"): k.zeige_wunsch("")
	for m: int in sitze.keys():
		if not sitze.has(m): continue
		var e: Dictionary = sitze[m]; e.t += dt; var mo := moped_von(int(e.f)); var st: RefCounted = mo.st if mo else null
		if fuehrt() and Engine.get_process_frames() % 20 == 0 and _ohne_platz(e): loesen(m); continue          # innen
		if e.has("faellt"):
			e.faellt -= dt
			if e.faellt < -.5: _gefallen_weg(m); _ende(m); continue          # Figur oder Moped fehlt: dann eben ohne Sturz
		if _h.has(m) and (not is_instance_valid(_h[m].r) or _h[m].moped != mo or not is_same(_h[m].r, figur_von(m))): _h.erase(m); if int(e.p) == 1: e.p = 2          # Moped oder Figur neu gebaut: gleich wieder hinsetzen
		if not _h.has(m): _hinsetzen(m, e); if not _h.has(m) or not sitze.has(m): continue
		if st != null and st.crashed and not bool(e.get("gefallen", false)):
			if _h[m].phase == "auf" and float(_h[m]._t) < Haltung.AUF_S * .5: loesen(m)          # stand noch halb am Boden: bleibt stehen
			else:
				_sturz(m, e, mo); if e.has("faellt"): _gefallen_weg(m)
			continue
		if e.has("faellt") and float(e.faellt) <= 0.0: _sturz(m, e, mo); _gefallen_weg(m); continue
		if st != null: e.v = (st.velocity as Vector3).lerp(e.get("v", st.velocity), exp(-dt * 6.0))
		if m == ich(): _h[m].blick = _mein_blick(mo)
		_h[m].bild(dt)
		if m == ich() and is_instance_valid(Game.fuss):
			Game.fuss.hinten_takt(_h[m].lage(), st)
			if int(e.p) == 1 and _h[m].phase == "sitzt" and not bool(e.get("da", false)): e.da = true; _wunsch({a = "da"})
			elif _h[m].phase == "unten": Game.fuss.hinten_ab(_h[m].platz().origin, (_h[m].platz() as Transform3D).basis.get_euler().y, true); _kamera(null, null)
	_uebergabe(dt); _gehe_hin(dt); _fuehre(dt); _wiege(); _biete(dt)
	var nimmt := 2 if _ladung() else 0 if bool(Game.settings.get("mitnehmen", true)) else 1
	if online() and nimmt != _nimmt_alt: _nimmt_alt = nimmt; _wunsch({a = "nimmt", v = nimmt}); if nimmt == 2: runter()
## Hinten ist Fracht drauf (jobs.gd)
func _ladung() -> bool: var j := get_tree().get_first_node_in_group("jobs"); return j != null and j.get("_last_kg") is float and float(j.get("_last_kg")) > 0.0
func _mein_blick(mo: Node3D) -> Vector2:
	var c := get_viewport().get_camera_3d(); if c == null: return Vector2.INF
	var v := mo.global_basis.orthonormalized().inverse() * -c.global_basis.z; return Vector2(atan2(v.x, -v.z), asin(clampf(v.y, -1.0, 1.0)) + .12) if absf(atan2(v.x, -v.z)) < 2.4 else Vector2.INF
func _leer() -> void:
	for m: int in sitze.keys(): sitze.erase(m); _ende(m)
	var fu: Variant = Game.fuss          # Die Runde ist fuer mich zu Ende, und mit ihr meine Nummer: ich sitze sonst fuer immer auf einem Moped, das es nicht mehr gibt
	if is_instance_valid(fu) and fu.sitzt_hinten(): _kamera(null, null); fu.hinten_ab(fu.global_position, fu.gier, false)
	_h.clear(); _los.clear(); _winkt.clear(); _allein.clear(); _alt = -1; _ziel = 0; _nimmt_alt = 0
	if _gewicht != 0: _wiege()
	if not _angebot.is_empty(): _biete(1.0)
func _anmelden(dt: float) -> void:
	if is_instance_valid(net): return
	net = null; _suche -= dt; if _suche > 0.0 or not is_inside_tree(): return
	_suche = 1.0; net = get_tree().get_first_node_in_group("net"); if net == null or not "arten" in net: net = null; return
	net.arten["sozius"] = _vom_netz; for q: String in ["player_joined", "wieder"]: net.connect(q, func(nr: int) -> void: _nach[nr] = 1.2)
	net.connect("player_left", _weg)
func _weg(nr: int) -> void:
	for d: Dictionary in [_nach, _allein, _los, _h]: d.erase(nr)
	if sitze.has(nr):
		var f := int(sitze[nr].f); sitze.erase(nr); geaendert.emit(nr, f, 0); if fuehrt(): _schicke()
	var x := mitfahrer_von(nr); if x == 0: return
	if x == ich(): _sag("Die Leitung ist weg. Du bist abgestiegen."); loesen(x)
	elif fuehrt(): _streiche(x)
## Der Gastgeber passt auf: Leute weg, Leitung weg, Aufsteigen haengt
func _fuehre(dt: float) -> void:
	if not fuehrt():
		var m := ich(); if not sitze.has(m): return
		var f := int(sitze[m].f); var da: bool = net.players.has(f) and not bool(net.players[f].get("fehlt", false)); sitze[m].luecke = 0.0 if da else float(sitze[m].get("luecke", 0.0)) + dt
		if float(sitze[m].luecke) > (10.0 if net.umzug.laeuft else 4.0): _sag("Die Leitung zu %s ist weg. Du bist abgestiegen." % name_von(f)); loesen(m)
		return
	for nr: int in _nach.keys(): _nach[nr] -= dt; if _nach[nr] <= 0.0: _nach.erase(nr); _schicke(nr)
	for m: int in sitze.keys():
		var e: Dictionary = sitze[m]; var f := int(e.f); var st := _st(f); if not net.players.has(m) and not probe or not net.players.has(f) and not probe: _streiche(m); continue
		var fehlt := not probe and (bool(net.players[m].get("fehlt", false)) or bool(net.players[f].get("fehlt", false))); e.luecke = float(e.get("luecke", 0.0)) + dt if fehlt else 0.0; if float(e.luecke) > 5.0: _streiche(m); continue
		if int(e.p) == 1 and st != null and (st.velocity as Vector3).length() > 2.4 and e.t < .8: _streiche(m); continue
		if int(e.p) == 1 and e.t > 3.2: e.p = 2; e.t = 0.0; _fertig(m); continue
		if int(e.p) == 3 and e.t > 1.8: _streiche(m); continue
		if _zu_fuss(f) and e.t > .5: _streiche(m); continue
		if bool(e.get("gefallen", false)): _streiche(m)
	if sitze.is_empty(): return
	_bote -= dt; if _bote <= 0.0: _schicke()
## Ich gehe hinten an sein Moped. Aussen herum, nie hindurch
func _gehe_hin(dt: float) -> void:
	if _ziel == 0: return
	var fu: Node3D = Game.fuss; var m := moped_von(_ziel); _ziel_t += dt; var st := _st(_ziel)
	if not is_instance_valid(fu) or m == null or st == null or fu.zustand != fu.Z.LAUFEN or _ziel_t > 6.0 or (st.velocity as Vector3).length() > 2.0 or fu.global_position.distance_to(m.global_position) > 6.0:
		_ziel = 0; if is_instance_valid(fu): fu.fern = {}
		return
	if Input.get_vector(&"links", &"rechts", &"gas", &"bremse").length() > .5 and _ziel_t > .35: _ziel = 0; fu.fern = {}; return          # er hat es sich anders ueberlegt
	var p := _platz_da(m, _ziel_s); var z := _umweg(m, fu.global_position, p); if is_instance_valid(Game.player) and Game.player != m and Game.player.global_position.distance_to(fu.global_position) < 4.0: z = _umweg(Game.player, fu.global_position, z)
	var d := Vector2(z.x - fu.global_position.x, z.z - fu.global_position.z); var r := Vector2(p.x - fu.global_position.x, p.z - fu.global_position.z).length()
	if r < .22:
		fu.fern = {weg = Vector2.ZERO}; if float(fu.get("tempo")) < .5 and float(_rate.get("frag", 0.0)) <= _t: _rate["frag"] = _t + 1.2; _ziel_t = maxf(_ziel_t, 3.5); _wunsch({a = "will", f = _ziel, s = _ziel_s})
		return
	fu.fern = {weg = d.normalized() * (1.0 if z != p else clampf(d.length() * 2.2, .35, 1.0))}
## Steht ein Moped zwischen a und b, dann erst um dessen naeheres Ende herum
static func _umweg(m: Node3D, a: Vector3, b: Vector3) -> Vector3:
	var inv := m.global_transform.affine_inverse(); var a3 := inv * a; var b3 := inv * b; var p := Vector2(a3.x, a3.z); var q := Vector2(b3.x, b3.z); if not _kreuzt(p, q): return b
	var sa := 1.0 if p.x >= 0.0 else -1.0; var sb := 1.0 if q.x >= 0.0 else -1.0; var best := INF; var z := q
	for e: float in [-1.0, 1.0]:
		var c1 := Vector2(sa * .82, e * 1.45); var c2 := Vector2(sb * .82, e * 1.45); var l := p.distance_to(c1) + c1.distance_to(c2) + c2.distance_to(q); if l < best: best = l; z = c1 if _kreuzt(p, c2) and p.distance_to(c1) > .15 else c2
	return m.global_transform * Vector3(z.x, a3.y, z.y)
static func _kreuzt(p: Vector2, q: Vector2) -> bool:
	for i in 13: var x := p.lerp(q, i / 12.0); if absf(x.x) < .46 and absf(x.y) < 1.18: return true
	return false
## Gewicht auf meinem Moped, solange jemand hinten sitzt
func _wiege() -> void:
	var m := hinter_mir(); var b: Node3D = Game.player if is_instance_valid(Game.player) else null; if b == null or not b.has_method("sozius"): return
	var kg := 0.0; if m != 0 and _h.has(m) and (_h[m].phase == "sitzt" or _h[m].phase == "auf" and _h[m]._t > 1.0 or _h[m].phase == "ab" and _h[m]._t < .6): kg = Platz.KG
	if b.sozius_ziel != kg: b.sozius(kg, Platz.marken(b).get("sitz", Vector3(0, .8, .6)))
	_gewicht = int(kg)
## Neben dem Moped eines Freundes steht "Hinten aufsteigen"
func _biete(dt: float) -> void:
	_rate["biete"] = float(_rate.get("biete", 0.0)) - dt; if float(_rate.biete) > 0.0: return
	_rate["biete"] = .2; var fr := get_tree().get_first_node_in_group("kumpels"); if fr == null: return
	var jetzt := []; var fu: Node3D = Game.fuss
	if online() and is_instance_valid(fu) and Game.zu_fuss() and fu.zustand == fu.Z.LAUFEN and _ziel == 0 and not _modus():
		for nr: int in net.players:
			if nr == ich() or _zu_fuss(nr) or fahrer_von(nr) != 0: continue
			var m := moped_von(nr); var st := _st(nr); if m == null or st == null or st.crashed or (st.velocity as Vector3).length() > 2.0 or m.global_position.distance_to(fu.global_position) > WEIT + 1.0 or not (_knoten(nr) as Node3D).visible or str(_cfg(nr).get("bike", "")) == "rocks": continue
			jetzt.append(m); fr.hilfe("Hinten aufsteigen", m, will.bind(nr), WEIT)
	for m: Variant in _angebot: if is_instance_valid(m) and not m in jetzt: fr.hilfe("", m, Callable())
	_angebot = jetzt
func _exit_tree() -> void: if is_instance_valid(net) and net.arten.get("sozius") == _vom_netz: net.arten.erase("sozius")
