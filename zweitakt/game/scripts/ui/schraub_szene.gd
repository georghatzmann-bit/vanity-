extends Node3D
## SCHRAUBEN WIE IM FILM: Paket auspacken, Teil anbauen, Moped pflegen. Spielt auf der Buehne von raum3d.gd, mit dem echten Fahrer (ohne Helm), echten Haenden an echten Teilen und zwei bis drei ruhigen Einstellungen.
##   var s := Szene.new(); s.fertig.connect(...); s.start(raum, moped, auftrag)
##   auftrag = {art = "auspacken" | "anbauen" | "beides" | "pflege", slot, teil (id, nur Aussehen), punkt (Pflege), hinten (bool: Hinterrad), schnell (bool), neu (false: nur einstellen, kein Teil), mittel (id aus dem Verschleiss: Dose oder Flasche im Paket), groesse}
##   fertig(ok) genau einmal: true = zu Ende oder uebersprungen (jetzt buchen), false = abgebrochen. Danach raeumt sich die Szene selbst weg.
##   ueberspringen() · abbrechen() · laeuft() · dauer() · Szene.pakete(raum, [{slot, teil}]) stellt Kartons hin · Szene.groesse(slot, moped)
## AUFBAU: ein Plan aus Schritten (plan). Jeder Schritt hat Dauer d, los() am Anfang (setzt Haende und Dinge), je(u) in jedem Bild, ende(). Haende bekommen ein Ziel als Funktion (_hand), Dinge haengen an der Hand (Werkzeug) oder werden mit beiden getragen (_trag).
##   Die Bewegung selbst rechnet bike/werk_gang.gd, die Netze kommen aus bike/teil_bild.gd und bike/paket_bild.gd.
## RAEDER (reifen, felgen) haben einen eigenen Ablauf, siehe _plan_rad: Staender am Boden, herausziehen, wegrollen, Schnitt, neues hinein. NAHAUFNAHMEN: _nah sucht ueber ein paar Bilder verteilt (_suche) den Platz, an dem Hand und Schraube frei sind und Ruecken, Knie oder Rad wenig verstellen (_gedeckt).
## RAUM DES FAHRERS: x rechts, y hoch, -z nach vorn. Am Moped zeigt a vom Moped zu ihm (Seite, vorn oder hinten). Q dreht vom Moped in seinen Raum: ein Teil behaelt beim Tragen immer dieselbe Lage vor ihm.
const Faeden := preload("res://scripts/core/faeden.gd")
signal fertig(ok: bool)
const Mit := preload("res://scripts/net/mitschrauben.gd")
const Gang := preload("res://scripts/bike/werk_gang.gd"); const T := preload("res://scripts/bike/teil_bild.gd"); const K := preload("res://scripts/bike/paket_bild.gd"); const Pflege := preload("res://scripts/ui/schraub_pflege.gd")
const Stil := preload("res://scripts/ui/stil.gd"); const X := preload("res://scripts/ui/schraub_extra.gd")
## Slot -> [Werkzeug ("" = nur Haende), Seite (0 = wo das Teil sitzt, 1 rechts), wo: s Seite, v vorn, h hinten]
const WERK := {kerze = ["kerzen", 0, "s"], kolben = ["ratsche", 0, "s"], kurbelwelle = ["ratsche", 0, "s"], gehaeuse = ["ratsche", 0, "s"], zylinder = ["ratsche", 0, "s"], kopf = ["ratsche", 0, "s"], zuendung = ["schrauber", 0, "s"], vergaser = ["schrauber", 0, "s"], luftfilter = ["schrauber", 0, "s"], membran = ["schrauber", 0, "s"], kruemmer = ["schluessel", 0, "s"], kette = ["zange", 0, "s"], reifen = ["schluessel", 0, "s"], felgen = ["schluessel", 0, "s"], griffe = ["", 0, "s"], design = ["", 0, "s"], spiegel = ["schluessel", 0, "s"], lenker = ["imbus", 0, "s"], scheinwerfer = ["schrauber", 0, "v"], ruecklicht = ["schrauber", 0, "h"], kennzeichen = ["schrauber", 0, "h"], blinker = ["schrauber", 0, "s"], controller = ["schrauber", 0, "s"], regler = ["schrauber", 0, "s"], akku = ["schrauber", 0, "s"], motordeckel = ["imbus", 0, "s"], bremsen = ["imbus", 0, "s"], verkleidung = ["imbus", 0, "s"], kotfluegel = ["imbus", 0, "s"], daempfer = ["schluessel", 0, "s"], gabel = ["schluessel", 0, "s"], auspuff = ["schluessel", 0, "s"], ladegeraet = ["schrauber", 0, "s"], hupe = ["schrauber", 0, "s"], armaturen = ["imbus", 0, "s"], seitendeckel = ["schrauber", 0, "s"], deko = ["", 0, "s"], extra = ["", 0, "s"], innen = ["", 0, "s"], unterlicht = ["schrauber", 0, "s"], drossel = ["schrauber", 0, "s"], tacho = ["schrauber", 0, "h"], gepaeck = ["ratsche", 0, "h"], spoiler = ["ratsche", 0, "h"]}
const GROSS := ["reifen", "felgen", "verkleidung", "sitzbank", "gabel", "kotfluegel", "schwinge", "lenker"]; const LANG := ["auspuff", "endtopf"]
const MITTEL := ["zylinder", "kopf", "gehaeuse", "kurbelwelle", "vergaser", "luftfilter", "daempfer", "kruemmer", "spoiler", "gepaeck", "akku", "design", "unterlicht", "scheinwerfer", "kuehlung", "kuehler", "controller", "regler", "motor", "motordeckel", "tacho", "buegel", "oel", "staender", "seitendeckel"]
const TEMPO_SCHNELL := 1.55                  ## dasselbe Teil zum zweiten Mal: geuebte Haende
const BANK := .87;                           ## Hoehe der Werkbank ueber der Buehne
const BUEHNE := 1.5; const UNTEN := -.071    ## die Drehscheibe ist 7 cm hoch
## Der Film beim Anbauen (schraub_extra.gd): stufe 2 = alles, 1 = Auspacken gehoert dazu (kuerzer), 0 = dasselbe Teil am selben Tag noch einmal
var stufe := 2; var fam := ""; var bolzen: Array = []; var bo: Dictionary = {}; var B0 := Vector3.ZERO; var schale_x := Transform3D.IDENTITY; var belegt: Array = []; var lose: Dictionary = {}; var weg_mit: Array = []; var gemerkt: Dictionary = {}; var fuss := Callable(); var lampe := -1; var weggeschoben := false; var lege_n := Transform3D.IDENTITY; var links := Callable(); var sitz_v := Transform3D.IDENTITY
const FILM := 29.0                         ## laenger soll das Anbauen nie dauern (s): sonst laeuft alles ein wenig schneller
const KLEINKRAM: Array[String] = ["kennzeichen", "spiegel", "blinker", "hupe", "fussrasten", "seitendeckel", "tankdeckel", "staender", "buegel", "spoiler", "ruecklicht", "unterlicht", "tacho", "gepaeck", "deko"]          # nicht jede Kleinigkeit braucht 30 s
const TEMPO_WIEDER := 1.22
var _merk := ""; static var _schon := {}                      ## moped|slot -> schon einmal gemacht (diese Sitzung)

class Ding extends RefCounted:
	var k: Node3D; var x := Transform3D.IDENTITY; var an := ""; var rel := {}; var lo := Vector3.ZERO; var hi := Vector3.ZERO; var eins := false; var faellt := -1.0; var ruhe := Transform3D.IDENTITY; var von := Transform3D.IDENTITY; var v := Vector3.ZERO
class Hand extends RefCounted:
	var ziel := Callable(); var nr := -1; var von := Transform3D.IDENTITY; var soll := Transform3D.IDENTITY; var t := 9.0; var w := .4; var k0 := 0.0; var k1 := 0.0; var k := 0.0; var f := "locker"; var f0 := "locker"; var hoch := 0.0; var pol := Vector3(.3, -.75, .45)

var raum: Node3D; var visual: Node3D; var id := ""; var auf := {}; var kam: Camera3D; var r: Node3D; var g: RefCounted; var plan: Array[Dictionary] = []; var i := -1; var t := 0.0; var zeit := 0.0; var tempo := 1.0
var haende := {l = Hand.new(), r = Hand.new()}; var dinge: Array[Ding] = []; var trag := {}; var M := Transform3D.IDENTITY; var s_ := -1.0; var a := Vector3.LEFT; var B := Vector3.ZERO; var wo := "s"; var Q := Basis.IDENTITY; var Pj := Transform3D.IDENTITY; var Pb := Transform3D.IDENTITY; var paket: K; var paket_x := Transform3D.IDENTITY
var _aus := false; var _uhr: Array = []; var _weg: Array[Vector3] = []; var _weg_g := 0.0; var _weg_t := 0.0; var _versteckt: Array = []; var _verdeckt: Array = []; var _einst := {}; var _einst_t := 0.0; var _zettel: Array[Ding] = []; var _taste: Control; var _hell := 0.0; var knie_da := false; var nick := 0.0; var blick_z := Callable(); var _boden0 := 0.0; var _bereit := false; var rueck: Array[Callable] = []          ## rueck: was am Ende wieder an seinen Platz muss

# ================================================================ Von aussen
static func groesse(slot: String, _m := "") -> String: return "gross" if slot in GROSS else "lang" if slot in LANG else "mittel" if slot in MITTEL else "klein"
func laeuft() -> bool: return _bereit and not _aus
func dauer() -> float:
	var d := 0.0; for p in plan: d += float(p.d) if not p.has("geh") else maxf(float(p.d), .4)
	return d / tempo
## Wird das Moped gerade erst in den Raum geladen (Paket fuer ein anderes Moped), faengt die Szene an, sobald es steht
var _wart: Array = []; var _warte := 0.0
func start(raum_: Node3D, moped: String, auftrag: Dictionary) -> void:
	if _warte == 0.0 and raum_.get("_soll") is Array and not (raum_.get("_soll") as Array).is_empty(): _wart = [raum_, moped, auftrag]; raum = raum_; process_mode = Node.PROCESS_MODE_ALWAYS; add_to_group("schraub_szene"); raum.add_child(self); return
	var t0_ := Time.get_ticks_usec(); raum = raum_; id = moped; auf = auftrag; process_mode = Node.PROCESS_MODE_ALWAYS; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; name = "schraub_szene"; if get_parent() == null: raum.add_child(self)
	add_to_group("schraub_szene")
	visual = raum.get("visual"); if visual == null or not is_instance_valid(visual): _ende.call_deferred(true); _bereit = true; return
	M = Transform3D(visual.global_basis.orthonormalized(), visual.global_position); _boden0 = M.origin.y; var key := id + "|" + str(auf.get("slot", auf.get("punkt", ""))) + "|" + str(auf.art); var nochmal: bool = auf.get("schnell", _schon.get(key, -1) == _heute()); tempo = TEMPO_SCHNELL if nochmal else 1.0; _merk = key; fam = X.art(str(auf.get("slot", ""))) if str(auf.get("mittel", "")) == "" else "blech"
	stufe = 0 if nochmal else 1 if str(auf.art) == "beides" or str(auf.get("slot", "")) in KLEINKRAM else 2; if stufe == 0 and str(auf.art) == "anbauen" and auf.get("neu", true): tempo = TEMPO_WIEDER
	_bau = [_bau_fahrer]
	match str(auf.art):
		"pflege": _bau.append(func() -> void: Pflege.plane(self, str(auf.get("punkt", auf.get("slot", "")))))
		"auspacken": _bau.append_array([_vorbereiten, func() -> void: _plan_auspacken(); _plan_schluss_paket()])
		"anbauen": _bau.append_array([_vorbereiten, func() -> void: B0 = B; X.bolzen(self), _plan_an])
		_: _bau.append_array([_vorbereiten, func() -> void: B0 = B; X.bolzen(self), _plan_auspacken, _plan_anbauen])
	_bau.append(_bau_los); visible = gleich
	if gleich: while not _bau.is_empty(): _bau_schritt()
	if OS.has_environment("ZT_ZEIT"): print("Aufbau %.0f ms" % ((Time.get_ticks_usec() - t0_) / 1000.0))
## Der Aufbau dauert 100 bis 150 ms. Mit gleich = false (so ruft ihn die Garage) macht jedes Bild nur ein Stueck davon, sonst ruckt es beim Anfangen.
## Bis alles steht, ist die Szene unsichtbar und am Moped sitzt noch das echte Teil: Man sieht einfach zwei, drei Bilder laenger die Garage
var gleich := true; var _bau: Array[Callable] = []; var _echt: Array = []
func _bau_schritt() -> void:
	for q: Array in _echt: if is_instance_valid(q[0]): (q[0] as Node3D).visible = q[1]
	_echt.clear(); var f: Callable = _bau.pop_front(); f.call(); if gleich or _bau.is_empty(): return
	for n: Variant in _versteckt: if is_instance_valid(n): _echt.append([n, (n as Node3D).visible]); (n as Node3D).visible = true
func _bau_fahrer() -> void:
	r = load("res://scripts/bike/rider.gd").new(); add_child(r); r.setup("fahrer", null); r.helm("ohne"); r.set_process(false); g = Gang.new(); g.hoehe = _hoehe; g.an(r, M.origin, 0.0); g.bild_vor = _vor; g.bild_nach = _nach; g.tritt = _tritt
	kam = Camera3D.new(); add_child(kam); kam.near = .03; kam.far = 60.0; kam.top_level = true; var sch: Node3D = raum.get("schau"); if sch: kam.environment = sch.cam.environment
## Spieltag, damit am naechsten Tag wieder der ganze Film kommt
func _heute() -> int: return int(load("res://scripts/law/zulassung.gd").tag())
func _bau_los() -> void:
	if stufe > 0 and str(auf.art) in ["anbauen", "beides"]: tempo = clampf(dauer() / FILM, 1.0, 1.25)
	visible = true; _kartons(false); if "film" in raum: raum.film = kam
	kam.make_current(); _tafeln(false); _bereit = true; g.knie_dauer = .75 / tempo; _naechster(); g.bild(.001); _kamera(0.0)
var uebersprungen := false
func ueberspringen() -> void: if laeuft() or _kommt(): uebersprungen = true; _ende(true)
func abbrechen() -> void: if laeuft() or _kommt(): _ende(false)
## Bestellt, aber noch nicht zu sehen: Sie wartet auf das Moped oder baut noch auf
func _kommt() -> bool: return not _wart.is_empty() or not _bau.is_empty()
func _ende(ok: bool) -> void:
	if _aus: return
	if ok and _merk != "": _schon[_merk] = _heute()          # erst wenn es fertig ist: wer abbricht, sieht beim naechsten Mal wieder die ganze Bewegung
	_aus = true; _aufraeumen(); fertig.emit(ok); queue_free()
func _exit_tree() -> void: if (_bereit or _kommt()) and not _aus: _aus = true; _aufraeumen(); fertig.emit(false)
## Kartons, die noch auf dem Boden warten, stehen so lange nicht im Weg
func _kartons(an: bool) -> void:
	for n in raum.get_tree().get_nodes_in_group("garage_pakete") if is_instance_valid(raum) and raum.is_inside_tree() else []: if n.get_parent() == raum: n.visible = an
func _aufraeumen() -> void:
	_kartons(true); for tw in _blende: tw.kill()          # sonst blendet sie im selben Bild noch einen Schritt weiter, und die Tafeln bleiben nach einem schnellen Esc halb durchsichtig
	_blende.clear()
	Mit.jetzt = {}
	for c in rueck: c.call()
	rueck.clear()
	for n: Variant in _versteckt: if is_instance_valid(n): (n as Node3D).visible = true
	for c: Array in _verdeckt: if is_instance_valid(c[0]): (c[0] as CanvasItem).visible = true; (c[0] as CanvasItem).modulate = c[1]
	_versteckt.clear(); _verdeckt.clear(); if is_instance_valid(_taste): _taste.queue_free()
	if is_instance_valid(raum) and "film" in raum: raum.film = null
	if kam: kam.current = false
	if g and g.r: g.bild_vor = Callable(); g.bild_nach = Callable(); g.greif = {}
	var sc: Variant = raum.get("schau") if is_instance_valid(raum) else null; if sc is Node and is_instance_valid(sc) and sc.cam.is_inside_tree(): sc.cam.make_current()
var _blende: Array[Tween] = []
## Tafeln der Garage ausblenden, solange der Film laeuft: nur das Bild und eine kleine Taste
func _tafeln(_an: bool) -> void:
	var e := raum.get_parent(); if not e is Control: return
	var mi: bool = auf.get("mini", false)
	for c in e.get_children():
		if mi and c is CanvasItem and (c as CanvasItem).visible: _verdeckt.append([c, (c as CanvasItem).modulate]); (c as CanvasItem).visible = false; continue          # Schnitt mitten im Film: die Tafeln tauchen gar nicht erst auf
		if c is CanvasItem and (c as CanvasItem).visible: _verdeckt.append([c, (c as CanvasItem).modulate]); var tw := create_tween(); _blende.append(tw); tw.tween_property(c, "modulate:a", 0.0, .22); tw.tween_callback(func() -> void: if not _aus and is_instance_valid(c): (c as CanvasItem).visible = false)
	_taste = load("res://scripts/ui/bausteine.gd").Taste.new("ui_accept", "Überspringen", 30); _taste.auf_bild = true; _taste.modulate.a = 0.0; e.add_child(_taste); var gr: Vector2 = (e as Control).size; _taste.position = Vector2(gr.x - _taste.custom_minimum_size.x - 48.0, gr.y - 74.0)
	var t2 := create_tween(); t2.tween_interval(.02 if mi else .9); t2.tween_property(_taste, "modulate:a", .85, .5)
func _input(e: InputEvent) -> void:
	if not laeuft() or e is InputEventMouseMotion or e is InputEventJoypadMotion: return
	if zeit > .35 and e.is_pressed() and not e.is_echo():
		if e.is_action_pressed("ui_cancel"): get_viewport().set_input_as_handled(); abbrechen(); return
		if e.is_action_pressed("ui_accept") or e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT: get_viewport().set_input_as_handled(); ueberspringen(); return
	if e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton: get_viewport().set_input_as_handled()
func _process(dt: float) -> void:
	if not _wart.is_empty():
		_warte += dt; if _aus or (_warte < 6.0 and not (raum.get("_soll") as Array).is_empty()): return
		var w := _wart; _wart = []; start(w[0], w[1], w[2])
	elif not _bau.is_empty() and not _aus:
		if is_instance_valid(visual): _bau_schritt()
		else: _ende(true)          # das Moped ist inzwischen weg: wie beim Start ohne Moped, das Teil kommt trotzdem dran
		return
	if laeuft(): takt(minf(dt / maxf(Engine.time_scale, .05), .05))
## Fuer Pruefstand und Bilder
func fehler() -> float:
	return 0.0 if g == null else maxf(fehler_an("l"), fehler_an("r"))
func fehler_an(s: String) -> float:
	var h: Hand = haende[s]
	if h.k <= .98 or h.t <= h.w + .12 or s == "l" and _ruh < 1.0: return 0.0
	var e := float(g.fehler[s])          # traegt er etwas, zaehlt der Abstand zum Teil selbst: das folgt den Haenden
	for d in dinge: if d.an == "beide" and d.rel.has(s): e = (g.hand_welt(s) as Transform3D).origin.distance_to((d.x * (d.rel[s] as Transform3D)).origin)
	return e
func schritt() -> String: return str(plan[i].n) if i >= 0 and i < plan.size() else ""
func seite() -> float: return s_
func blickziel() -> Vector3: return (_einst.zu as Vector3) if _einst.has("zu") else M.origin + Vector3.UP * .5

# ================================================================ Schritte
func _s(n: String, d: float, los := Callable(), je := Callable(), ende := Callable()) -> Dictionary: var q := {n = n, d = d, los = los, je = je, ende = ende}; plan.append(q); return q
## Geht zu x (Welt), der Schritt endet, wenn er steht
func _geh(n: String, x: Transform3D, los := Callable(), je := Callable()) -> void: var q := _s(n, 1.2, los, je); q.geh = x
func takt(dt: float) -> void:
	_dicht_takt()
	if _aus: return
	zeit += dt; dt *= tempo; var d := plan[i]; t += dt; var fertig_ := t >= float(d.d)
	if d.has("geh"): fertig_ = _laufe(dt)
	for e: Array in _uhr.duplicate(): e[0] -= dt; if e[0] <= 0.0: _uhr.erase(e); (e[1] as Callable).call()
	if (d.je as Callable).is_valid(): d.je.call(clampf(t / maxf(float(d.d), .001), 0.0, 1.0))
	if not g.kopf_nah.is_valid(): g.kopf_nah = _kopf_nah; g.reich = .94
	if not _such.is_empty() and _suche_weiter(_such, 2500): var j := _such; _such = {}; _guete = j.best; _such_dann.call(j.aus)
	g.bild(dt); _dinge(dt); _kamera(dt)
	if fertig_: _naechster()
func _naechster() -> void:
	if i >= 0 and (plan[i].ende as Callable).is_valid(): plan[i].ende.call()
	i += 1; t = 0.0; if i >= plan.size(): _ende(true); return
	var d := plan[i]; if d.has("geh"): var x: Transform3D = d.geh; _weg = [x.origin]; _weg_g = x.basis.get_euler().y; _weg_t = 0.0
	if (d.los as Callable).is_valid(): d.los.call()
func nach(sek: float, c: Callable) -> void: _uhr.append([sek, c])
func u_() -> float: return clampf(t / maxf(float(plan[i].d), .001), 0.0, 1.0) if i < plan.size() else 1.0
func _laufe(dt: float) -> bool:
	_weg_t += dt; var z := _weg[0]; var d := z - (g.ort as Vector3); d.y = 0.0; var w := d.length(); var zg := _weg_g
	if w > .30: zg = atan2(-d.x, -d.z)
	var ab := wrapf(zg - g.gier, -PI, PI); g.gier = wrapf(g.gier + clampf(ab * 5.0, -3.1, 3.1) * dt, -PI, PI); var v := clampf(w * 2.6, .30, 1.15) * clampf(_weg_t * 3.0, .1, 1.0) * clampf(cos(ab) * 1.4, 0.0 if w > .30 else .5, 1.0); if w < .012: v = 0.0
	g.ort += d.normalized() * minf(v * dt, w); g.ort.y = move_toward(g.ort.y, _hoehe(g.ort), dt * .35); g.v = v if w > .05 else 0.0; return w < .03 and absf(wrapf(_weg_g - g.gier, -PI, PI)) < .06 or _weg_t > 6.0
func _hoehe(p: Vector3) -> float: return _boden0 + (0.0 if Vector2(p.x - M.origin.x, p.z - M.origin.z).length() < BUEHNE or raum.get("spaet") != null else UNTEN)
func _tritt(o: Vector3, laut: float) -> void: klang("tritt", o, laut)

# ================================================================ Haende
## ziel: Callable(u) -> Transform3D (Welt), w = Zeit bis dahin. Callable() = loslassen
func hand(s: String, ziel: Callable, w := .4, f := "umarmung", hoch := .03) -> void:
	var h: Hand = haende[s]; h.von = h.soll if h.k > .95 else g.hand_welt(s); h.k0 = h.k; h.k1 = 1.0 if ziel.is_valid() else 0.0; if ziel.is_valid(): h.ziel = ziel; h.nr = i
	else: h.ziel = Callable(); h.soll = h.von
	h.t = 0.0; h.w = maxf(w, .05); h.f0 = h.f if h.k0 > .5 and not ziel.is_valid() else ("offen" if ziel.is_valid() else "locker"); h.f = f if ziel.is_valid() else "locker"; h.hoch = hoch; var sg := 1.0 if s == "r" else -1.0; h.pol = Vector3(sg * .35, -.75, .45)
func frei(s := "", w := .4) -> void: for q: String in ([s] if s != "" else ["l", "r"]): hand(q, Callable(), w)
## Die linke Hand ruht auf dem Knie. Beugt er sich weit weg, laesst er los, statt das Handgelenk zu verdrehen (_ruh)
var _ruh := 1.0; var _ruh_aus := false
func _aufs_knie(_u: float) -> Transform3D:
	var p: Vector3 = (r.P[r.bi.calf_l] as Vector3) + Vector3(-.005, .078, .03); var v: Vector3 = (p - (r.P[r.bi.lowerarm_l] as Vector3)).normalized(); v.y = clampf(v.y, -.5, .1)
	return (g.lage() as Transform3D) * Gang.griff("l", p, Vector3(.10, -.18, -1) + v * .9, Vector3(.1, -1, .1))
func _vor(dt: float) -> void:
	var li: Hand = haende.l; var ruht: bool = li.ziel.is_valid() and li.ziel.get_method() == &"_aufs_knie"
	if not ruht: _ruh_aus = false
	elif (g.knick("l") > 62.0 or g.lehn > .62) and li.k > .4: _ruh_aus = true
	elif g.lehn < .40: _ruh_aus = false
	_ruh = move_toward(_ruh, 0.0 if _ruh_aus else 1.0, dt * (6.5 if _ruh_aus else 2.4))
	if trag.has("bahn"): trag.x = trag.bahn.call(u_() if trag.nr == i else 1.0)          # einmal je Bild, vor dem Koerper: so liegt das Teil genau da, wo die Haende hingehen
	var o := {}
	for s: String in haende:
		var h: Hand = haende[s]; h.t += dt; var e := smoothstep(0.0, 1.0, h.t / h.w); h.k = lerpf(h.k0, h.k1, e); if h.k < .002 and h.k1 < .5: continue
		if h.ziel.is_valid():
			var z: Transform3D = h.ziel.call(u_() if h.nr == i else 1.0); h.soll = z
			if h.k0 > .5 and e < 1.0: h.soll = h.von.interpolate_with(z, e)
			h.soll.origin += Vector3.UP * h.hoch * sin(PI * e)
		o[s] = {x = h.soll, k = h.k * (smoothstep(0.0, 1.0, _ruh) if s == "l" else 1.0), f = h.f if e > .62 or h.t > h.w else h.f0, pol = h.pol, fern = h.ziel.call(1.0) if h.ziel.is_valid() and h.nr == i else h.soll, ruht = ruht and s == "l"}
	g.greif = o; _zeig_netz()
	var bl := M.origin + Vector3.UP * .6
	if blick_z.is_valid(): bl = blick_z.call()
	elif not o.is_empty(): bl = Vector3.ZERO; for s: String in o: bl += (o[s].x as Transform3D).origin / o.size()
	var l: Vector3 = g.lage().affine_inverse() * bl; g.blick = Vector2(clampf(atan2(l.x, -l.z), -.8, .8), clampf(atan2(l.y - 1.35 + .75 * g.kk, Vector2(l.x, l.z).length()), -.5, .3))
## Fuer die Mitspieler (net/mitschrauben.gd): wo er am Moped kniet und wo das Teil ist. Beim Auspacken und auf dem Weg nichts
func _zeig_netz() -> void:
	if (g.knie < .5 and not (steht and str(auf.art) == "pflege")) or g.v > .1: Mit.jetzt = {}; return
	var x: Transform3D = M.affine_inverse() * (g.lage() as Transform3D); var p := M.affine_inverse() * B
	Mit.jetzt = {x = snappedf(clampf(x.origin.x, -2.5, 2.5), .05), z = snappedf(clampf(x.origin.z, -2.5, 2.5), .05), g = snappedf(x.basis.get_euler().y, .1), k = 0 if steht else 1, p = snappedf(clampf(p.x, -1.5, 1.5), .05), q = snappedf(clampf(p.y, -.2, 1.8), .05), r = snappedf(clampf(p.z, -1.8, 1.8), .05)}
func _nach() -> void:
	for d in dinge:
		if d.an == "": continue
		if d.an == "beide":
			var x: Transform3D = trag.get("x", d.x); var v := Vector3.ZERO; var n := 0
			for s: String in d.rel: if (haende[s] as Hand).k > .9: v += (g.hand_welt(s) as Transform3D).origin - (haende[s] as Hand).soll.origin; n += 1
			if n > 0: x.origin += v / n
			d.x = x
		else: var so: Transform3D = (haende[d.an] as Hand).soll; so.origin = (g.hand_welt(d.an) as Transform3D).origin; d.x = so * (d.rel[d.an] as Transform3D).affine_inverse()
	if fuss.is_valid(): fuss.call()
## Dinge, die gerade fallen oder sich setzen
func _dinge(dt: float) -> void:
	for d in dinge:
		if d.an == "" and d.faellt >= 0.0: d.faellt = minf(1.0, d.faellt + dt * 5.5); d.x = d.von.interpolate_with(d.ruhe, d.faellt * d.faellt); if d.faellt >= 1.0: d.faellt = -1.0
		if is_instance_valid(d.k): d.k.global_transform = d.x
	for p in _zettel:
		if p.an != "" or p.faellt < 0.0: continue
		var b := _hoehe(p.x.origin) + .012; p.v += Vector3(0, -9.8, 0) * dt; p.v *= exp(-dt * 5.0); p.x.origin += p.v * dt; if p.x.origin.y > b: p.x.basis = Basis(Vector3(.4, .2, 1).normalized(), dt * 2.4) * p.x.basis
		else: p.x.origin.y = b; p.faellt = -1.0
## Mit einer Hand halten: ab jetzt haengt es an der Hand
func nimm(d: Ding, s: String) -> void: d.an = s; d.faellt = -1.0
## Mit beiden Haenden (oder der einen, wenn es klein ist) entlang bahn(u) fuehren
func trage(d: Ding, bahn: Callable, w := .4, f := "umarmung") -> void:
	if d.an != "beide":          # erst hingreifen, dann haengt es dran
		for s: String in d.rel: hand(s, func(u: float) -> Transform3D: return (bahn.call(u) as Transform3D) * (d.rel[s] as Transform3D), w, f, .02)
	else: for s: String in d.rel: var h: Hand = haende[s]; h.von = h.soll; h.k0 = h.k; h.k1 = 1.0; h.t = 0.0; h.w = w; h.nr = i; h.hoch = 0.0; h.f = f; h.f0 = f; h.ziel = func(u: float) -> Transform3D: return (bahn.call(u) as Transform3D) * (d.rel[s] as Transform3D)
	var alt := d.an; d.an = "beide"; d.faellt = -1.0; trag = {ding = d, bahn = bahn, nr = i}
	if alt != "beide": trag.bahn = bahn
func lass(d: Ding, ruhe: Transform3D, w := .35) -> void: d.an = ""; d.von = d.x; d.ruhe = ruhe; d.faellt = 0.0; for s: String in d.rel: frei(s, w)
func ding(k: Node3D, x: Transform3D) -> Ding: var d := Ding.new(); d.k = k; add_child(k); k.top_level = true; d.x = x; k.global_transform = x; dinge.append(d); return d
## hoch: Bogen nach oben. Dazu immer ein kleiner Bogen weg von seinem Bauch, sonst geht der Arm unterwegs durch ihn hindurch
func bahn(von: Transform3D, bis: Callable, hoch := 0.0, a_ := 0.0, b_ := 1.0) -> Callable: return func(u: float) -> Transform3D: var e := smoothstep(a_, b_, u); var x := von.interpolate_with(bis.call(), e); x.origin += (Vector3.UP * hoch - (g.lage() as Transform3D).basis.z.normalized() * BAUCH * _nah_dran(x.origin)) * sin(PI * e); return x
const BAUCH := .20
func _nah_dran(p: Vector3) -> float: return 1.0 - smoothstep(.34, .52, -((g.lage() as Transform3D).affine_inverse() * p).z)          # nur wenn es wirklich dicht an ihm vorbeigeht
static func fest(x: Transform3D) -> Callable: return func(_u: float) -> Transform3D: return x

## Wo die Haende anfassen, ausgerechnet aus den echten Netzpunkten. q = Punkte im Raum des Fahrers (Teil in seiner Lage vor ihm)
func _greifpunkte(d: Ding) -> void:
	var p := T.punkte(d.k); var lo := Vector3.INF; var hi := -Vector3.INF; var l := PackedVector3Array(); for v in p: var w := Q * v; l.append(w); lo = lo.min(w); hi = hi.max(w)
	if l.is_empty(): l.append(Vector3.ZERO); lo = Vector3.ONE * -.03; hi = Vector3.ONE * .03
	d.lo = lo; d.hi = hi; var gr := hi - lo; var inv := Q.inverse(); var o := {}; d.eins = gr.x < .15 and gr.y < (.26 if gr.x < .11 else .19) and gr.z < .19
	if d.eins:          # klein: rechte Hand, Finger drum herum, Daumen oben. Es liegt vorn in den Fingern
		var c := (lo + hi) * .5; var fi := Vector3(-.42, -.30, -.86).normalized(); var fl := Vector3(-.80, -.35, .30); var h := Gang.griff("r", c, fi, fl); var n := h.basis.z; h.origin = c - h.basis.x * minf(.050, .02 + gr.x * .3) - n * minf(.012 + minf(gr.x, gr.z) * .25, .030); o.r = h; o.r = Transform3D(inv * h.basis, inv * h.origin); d.rel = o; return
	var unten := gr.x > .46 and gr.y < .36; var bx := minf(gr.x * .30, .21)
	for s: String in ["l", "r"]:
		var sg := 1.0 if s == "r" else -1.0; var mx := (lo.x + hi.x) * .5; var h: Transform3D
		if str(auf.get("slot", "")).begins_with("lenker"):          # Lenker: von oben um das Rohr, links vorn am Griff, rechts in der Mitte. Unten haengen nur die Zuege
			var laengs := gr.z > gr.x; var wo_ := (hi.z - .11 - (0.0 if s == "l" else minf(.30, gr.z * .42))) if laengs else mx + sg * bx; var y := -INF; var qx := 0.0; for v in l: if absf((v.z if laengs else v.x) - wo_) < .025 and v.y > y: y = v.y; qx = v.x if laengs else v.z
			if y > -INF: h = Gang.griff(s, Vector3(qx + sg * .012, y - .006, wo_) if laengs else Vector3(wo_, y - .006, qx + .010), Vector3(-sg * .80, -.38, -.50) if laengs else Vector3(-sg * .15, -.35, -1), Vector3(0, -1, .1)); o[s] = Transform3D(inv * h.basis, inv * h.origin); continue
		if str(auf.get("slot", "")) in T.RAD:          # Rad: Haende links und rechts auf der Laufflaeche, etwas ueber der Mitte, so rollt man es auch
			var mr := (lo + hi) * .5; var ra := gr.y * .5; var n := Vector3(sg * cos(RAD_GRIFF), sin(RAD_GRIFF), 0); h = Gang.griff(s, mr + n * (ra + .002) + Vector3(0, 0, .012), Vector3(-sg * .10, -.12, -1), -n); o[s] = Transform3D(inv * h.basis, inv * h.origin); continue
		if unten:          # lang: von unten tragen
			var y := INF; var z := 0.0; var x := mx + sg * bx; var nah_z := hi.z - maxf(.16, gr.z * .5)          # nur die ihm zugewandte Seite: an den hinteren Arm einer Schwinge kommt er nicht hin
			if not Array(l).any(func(v: Vector3) -> bool: return v.z > nah_z and absf(v.x - x) < .025): nah_z = -INF
			var ys := PackedFloat32Array(); for v in l: if absf(v.x - x) < .025 and v.z > nah_z: ys.append(v.y)
			ys.sort(); var ym := ys[ys.size() / 2] if ys.size() else 0.0          # Mitte des Rohrs: Zuege, die am Lenker herunterhaengen, zaehlen nicht
			for v in l: if absf(v.x - x) < .025 and v.z > nah_z and v.y < y and v.y > ym - .07: y = v.y; z = v.z
			if y == INF: y = lo.y; z = (lo.z + hi.z) * .5
			h = Gang.griff(s, Vector3(x, y - .004, z + .012), Vector3(-sg * .25, .10, -1), Vector3(0, 1, 0))
		else:          # beide Handflaechen von aussen
			var my := (lo.y + hi.y) * .5; var band := .10; var rand := -INF; var c := Vector3.ZERO; var n := 0          # beide Haende auf halber Hoehe, auch bei schraegen Teilen wie der Gabel
			if str(auf.get("slot", "")) == "gabel" and gr.x < .20: my = lerpf(lo.y, hi.y, .34 if s == "l" else .56); band = .03          # nur ein Rohr in der Mitte (Schwalbe, Star, Habicht): eine Hand ueber der anderen, nicht beide am kleinen Halter
			while rand == -INF and band < 3.0:
				for v in l: if absf(v.y - my) < band and v.x * sg > rand: rand = v.x * sg
				band += .05
			if rand == -INF: rand = bx
			rand *= sg; for v in l: if absf(v.x - rand) < .014 and absf(v.y - my) < band: c += v; n += 1
			c = c / maxi(n, 1); var na := INF; var cc := c; for v in l: if absf(v.x - rand) < .014 and absf(v.y - my) < band and v.distance_squared_to(cc) < na: na = v.distance_squared_to(cc); c = v          # wirklich ein Punkt auf dem Teil, nicht die Mitte dazwischen
			h = Gang.griff(s, Vector3(rand + sg * .004, c.y, c.z + .01), Vector3(-sg * .12, -.28, -1), Vector3(-sg, 0, 0))
		o[s] = Transform3D(inv * h.basis, inv * h.origin)
	d.rel = o
const RAD_GRIFF := .44
## Ruhig hingelegt: die flachste Seite nach unten, Mitte ueber p (Fahrerraum F)
func _liegt(d: Ding, F: Transform3D, p: Vector3, dreh := 0.0, kippen := true) -> Transform3D:
	var gr := d.hi - d.lo; var b := Basis.IDENTITY; if kippen and gr.z < gr.y * .55 and gr.y > .06: b = Basis(Vector3.RIGHT, -PI / 2)
	b = Basis(Vector3.UP, dreh) * b; var tief := INF; for k in 8: var e := Vector3(d.lo.x if k & 1 else d.hi.x, d.lo.y if k & 2 else d.hi.y, d.lo.z if k & 4 else d.hi.z); tief = minf(tief, (b * e).y)
	return F * Transform3D(b * Q, Vector3(p.x, p.y - tief, p.z))
## Vor dem Koerper gehalten. y = unter der Schulter, die beim Knien mit hinuntergeht
func _vor_sich(d: Ding, y: float, z: float, x := 0.0) -> Transform3D:
	var kn: float = g.kk; kn = kn * kn * (3.0 - 2.0 * kn); y = lerpf(1.42, lerpf(1.02, .90, g._tief_w), kn) - y; var m := (d.lo + d.hi) * .5
	if not d.eins:          # Lenker und andere lange Teile: keine Hand am eigenen Bauch
		var nah: float = -INF
		for s: String in d.rel: nah = maxf(nah, (Q * (d.rel[s] as Transform3D).origin).z - m.z + z)
		z -= clampf(nah + .27, 0.0, .13)
	return (g.lage() as Transform3D) * Transform3D(Q, Vector3(x - m.x, y - m.y, z - m.z))

# ================================================================ Vorbereiten: wo am Moped, was fuer ein Teil
var alt: Ding; var neu: Ding; var werkz: Ding; var werk_art := ""; var fund := {}; var sitz := Transform3D.IDENTITY; var wagen: Node3D; var wagen_h := .30; var steht := false; var W := Basis.IDENTITY; var rad_ := 0.0; var quer := true; var tisch: Node3D; var gross := false; var wagen_z := 0.0; var roll := 0.0; var bank_h := BANK
## Wo ein Teil sitzt, das kein eigenes Netz hat (Moped-Raum: x rechts, -z vorn). Bei den offenen Motoren aus dem Zylinder abgeleitet, sonst von Hand
const ORT := {
s51 = {kette = [.09, .37, .40]}, schwalbe = {kette = [.09, .37, .40]}, fantic = {kette = [-.08, .37, .40]}, rieju = {kette = [-.08, .37, .40], kerze = [0.0, .72, -.13], kopf = [0.0, .70, -.13], zylinder = [.05, .58, -.10], kolben = [.05, .58, -.10], kurbelwelle = [-.11, .43, -.03], zuendung = [-.12, .43, -.03]},
jet = {scheinwerfer = [-.10, .75, -.48], kerze = [-.10, .37, .20], kopf = [-.10, .36, .22], zylinder = [-.10, .35, .27], kolben = [-.10, .35, .27], membran = [-.10, .40, .33], vergaser = [-.10, .42, .36], luftfilter = [-.13, .42, .56], kurbelwelle = [-.11, .31, .38], gehaeuse = [-.11, .31, .38], zuendung = [.11, .31, .38], variomatik = [-.14, .30, .42], gewichte = [-.14, .30, .42], riemen = [-.14, .30, .50], gegenfeder = [-.14, .30, .60], kupplung = [-.14, .30, .60], getriebe = [-.13, .28, .64], primaer = [-.13, .28, .64], akku = [-.10, .52, .10], kuehlung = [-.10, .40, -.34]},
ninja = {kerze = [.12, .58, -.12], kopf = [.12, .56, -.12], zylinder = [.12, .50, -.10], kolben = [.12, .50, -.10], kurbelwelle = [-.13, .40, -.02], gehaeuse = [-.13, .40, -.02], zuendung = [-.14, .40, -.02], membran = [.12, .56, .04], vergaser = [.12, .58, .04], getriebe = [.13, .38, .08], primaer = [.13, .40, .02], akku = [.08, .72, .30], kuehlung = [.12, .50, -.30]},
r125 = {kerze = [.12, .60, -.15], kopf = [.12, .58, -.16], zylinder = [.12, .50, -.12], kolben = [.12, .50, -.12], kurbelwelle = [-.13, .37, -.08], gehaeuse = [-.13, .37, -.08], zuendung = [-.14, .37, -.10], membran = [.12, .61, 0.0], vergaser = [.12, .61, .02], getriebe = [.14, .39, .03], primaer = [.14, .39, .03], akku = [.08, .76, .30], kuehlung = [.12, .56, -.34]},
eride = {blinker = [-.10, .87, .74], drossel = [-.04, .56, -.24], regler = [-.04, .56, -.24], gehaeuse = [-.09, .38, .06], getriebe = [.09, .38, .06]}}
func _fokus(slot: String) -> Vector3:
	var q: Array = (ORT.get(id, {}) as Dictionary).get(slot, []); if q.size() == 3: return Vector3(q[0], q[1], q[2])
	if slot in ["kerze", "kopf", "kolben", "membran", "kurbelwelle", "gehaeuse", "zuendung", "kupplung", "getriebe", "primaer"] and visual != null:
		var f: Dictionary = T.finde(visual, "zylinder", -1.0)
		if not f.is_empty(): var b: AABB = f.box; var c := b.get_center(); return {kerze = Vector3(-.045, b.end.y - .02, c.z - .045), kopf = Vector3(-.045, b.end.y - .045, c.z - .03), kolben = Vector3(-.05, c.y, c.z), membran = Vector3(-.045, c.y - .02, b.end.z), kurbelwelle = Vector3(-.05, b.position.y - .04, c.z + .07), gehaeuse = Vector3(-.05, b.position.y - .04, c.z + .07), zuendung = Vector3(.06, b.position.y - .04, c.z + .08), kupplung = Vector3(-.06, b.position.y - .05, c.z + .09), getriebe = Vector3(-.06, b.position.y - .05, c.z + .15), primaer = Vector3(-.06, b.position.y - .05, c.z + .10)}[slot]
	var fo: Dictionary = visual.fokus(slot) if visual.has_method("fokus") else {}; return fo.get("pos", Vector3(0, .45, 0))
var andere: Node3D                         ## die andere Haelfte (zweiter Daempfer, zweite Raste, anderer Spiegel, ein Netz fuer beide): sie bleibt am Moped, solange er die eine tauscht
var anders := false                        ## das neue Teil sieht anders aus als das alte: es bleibt am Ende selbst dran, bis die Garage das Moped neu baut
## Wo das Teil am Fahrzeug sitzt. Beim Auto (Opel Rocks) nimmt er ein Rad, nicht alle vier, und nur Teile, die man in zwei Haenden halten kann. Sonst {} = Bild des Teils
func _finde(slot: String, hinten: bool) -> Dictionary:
	if id != "rocks": return T.finde(visual, slot, s_, hinten)
	if slot in T.RAD:
		var w: Variant = visual.kn.get("wheel_%s%s" % ["h" if hinten else "v", "l" if s_ < 0.0 else "r"]); if w is Node3D: var b := T._box(visual, [w]); return {knoten = [w], mitte = b.get_center(), box = b, halb = 0}
	var f := T.finde(visual, slot, s_, hinten); return {} if f.is_empty() or (f.box as AABB).size.length() > .62 else f
func _vorbereiten() -> void:
	var slot := str(auf.get("slot", "")); var q: Array = WERK.get(slot, ["ratsche", 0, "s"]); werk_art = q[0]; wo = q[2]; var fo := _fokus(slot); var hinten: bool = auf.get("hinten", false); s_ = float(q[1])
	if s_ == 0.0:
		var f0 := T.finde(visual, slot, -1.0, hinten); var mx: float = (f0.mitte as Vector3).x if not f0.is_empty() else fo.x; s_ = signf(mx) if absf(mx) > .035 else (float((visual.fokus(slot) as Dictionary).get("seite", -1.0)) if f0.is_empty() and visual.has_method("fokus") else -1.0); if s_ == 0.0: s_ = -1.0
	X.freimachen(self); karte = id + ("" if frei_weg.is_empty() else "_frei")
	fund = _finde(slot, hinten); a = Vector3(s_, 0, 0) if wo == "s" else Vector3(0, 0, -1 if wo == "v" else 1); var al := a; a = M.basis * a
	Pj.basis = Basis(Vector3.UP, atan2(a.x, a.z)); Q = Pj.basis.inverse() * M.basis
	var k: Node3D; var k2: Node3D
	var mi := str(auf.get("mittel", "")); if mi != "": fund = {}
	if mi != "": k = T.werkzeug("spray" if mi in ["kettenspray", "reiniger"] else "flasche"); k2 = T.werkzeug("spray" if mi in ["kettenspray", "reiniger"] else "flasche")
	elif fund.is_empty(): k = T.ersatz(slot, id); k2 = T.ersatz(slot, id)
	else: k = T.baue(visual, fund); k2 = T.baue(visual, fund)
	# Ein anderes Teil als das, was gerade dran ist (Tuning aus dem Laden): kurz anbauen, abschauen, zuruecktauschen
	var tid := str(auf.get("teil", "")); var spiel := get_node_or_null("/root/Game"); var cf: Dictionary = auf.cfg if auf.has("cfg") else (spiel.state.get("bikes", {}) as Dictionary).get(id, {}) if spiel else {}; if mi == "" and tid != "" and not cf.is_empty() and str((cf.get("parts", {}) as Dictionary).get(slot, tid)) != tid:
		var c2 := cf.duplicate(true); c2.parts[slot] = tid; visual.setup(id, c2); var f2 := _finde(slot, hinten); var war := fund.size() > 0
		if not f2.is_empty(): k2.free(); k2 = T.baue(visual, f2); anders = true; if fund.is_empty(): k.free(); k = T.ersatz(slot, id); sitz = M * Transform3D(Basis.IDENTITY, f2.mitte); fund = {knoten = [], mitte = f2.mitte, box = f2.box, halb = f2.halb}
		visual.setup(id, cf); visual.parken(true); visual.licht(false); X.freimachen(self); if war: fund = _finde(slot, hinten)
	if fund.is_empty():
		sitz = M * Transform3D(Basis.IDENTITY, Vector3(s_ * maxf(absf(fo.x), .085) if wo == "s" else fo.x, fo.y, fo.z))
		var w := _aussen(sitz.origin); if w > -.06: sitz.origin += a * (w - .01)
	else: sitz = M * Transform3D(Basis.IDENTITY, fund.mitte)
	if fund.is_empty() and wo == "s" and s_ < 0.0: sitz.basis = sitz.basis * Basis(Vector3.UP, PI)          # eigene Netze zeigen mit +X nach aussen
	alt = ding(k, sitz); neu = ding(k2, sitz); alt.k.visible = fund.size() > 0; neu.k.visible = false
	if fund.is_empty() and wo == "s" and s_ < 0.0: Q = Q * Basis(Vector3.UP, PI)
	if int(fund.get("halb", 0)) != 0 and not (fund.knoten as Array).is_empty(): andere = T.baue(visual, fund, -int(fund.halb)); add_child(andere); andere.top_level = true; andere.global_transform = sitz; andere.visible = false
	_greifpunkte(neu); var gr_ := neu.hi - neu.lo
	if str(auf.art) == "auspacken" and gr_[gr_.max_axis_index()] > 1.15: dinge.erase(neu); neu.k.free(); neu = ding(T.ersatz(slot, id), sitz); neu.k.visible = false; _greifpunkte(neu)          # die ganze Renn-Verkleidung der Jetforce (1,56 m) passt in keinen Karton: oben liegt die Seitenschale
	alt.rel = neu.rel; alt.lo = neu.lo; alt.hi = neu.hi; alt.eins = neu.eins
	var sxx := 0.0; var sxy := 0.0; var syy := 0.0; var mm := (neu.lo + neu.hi) * .5; for v in T.punkte(neu.k): var w := Q * v - mm; sxx += w.x * w.x; sxy += w.x * w.y; syy += w.y * w.y
	if maxf(neu.hi.x - neu.lo.x, neu.hi.y - neu.lo.y) > .34 and minf(neu.hi.y - neu.lo.y, .6) > .15 and slot in ["auspuff", "endtopf", "kruemmer", "daempfer", "gabel", "schwinge", "lenker"]: roll = -.5 * atan2(2.0 * sxy, sxx - syy)
	# Schraube: der Punkt des Teils, der am weitesten zu ihm zeigt, nahe der Mitte
	var tief: float = neu.hi.z if not fund.is_empty() else .014; B = sitz.origin + Pj.basis * Vector3(0, 0, tief); if slot in T.RAD: B = sitz.origin + a * .055
	elif not fund.is_empty():
		var best := -INF; var gr := neu.hi - neu.lo; for v in T.punkte(neu.k): var w := Q * v; if absf(w.x) < gr.x * .22 + .012 and absf(w.y) < gr.y * .22 + .012 and w.z > best: best = w.z; B = sitz * v
	_platz(al); if not fund.is_empty(): for n: Node3D in fund.knoten: if n.visible: _versteckt.append(n)
	if str(auf.art) != "auspacken": _wagen_bauen()
	# Karton: auf der Werkbank an der Seite, an der gleich geschraubt wird. Er steht zwischen Moped und Bank
	var bl := M.affine_inverse() * B; var bz := clampf(bl.z, -.40, .40) if wo == "s" else (-.45 if wo == "v" else .45); var hin := M.basis * Vector3(s_, 0, 0); var ms: Vector3 = K.MASSE[_gr()]; quer = _gr() in ["klein", "mittel"]; Pb = Transform3D(Basis(Vector3.UP, atan2(-hin.x, -hin.z)), M * Vector3(s_ * (1.24 if id != "rocks" else 1.80), 0, bz)); paket_x = Pb * Transform3D(Basis(Vector3.UP, PI / 2 if quer else 0.0), Vector3(0, BANK, -.30 - (ms.x if quer else ms.z) * .5))
## Der Karton richtet sich nach dem Teil. Die Groesse aus der Bestellung zaehlt nur ohne Slot (Pflegemittel): dort geht es um den Versand, ein Kruemmer faehrt sonst im Meter-Karton
static func karton(a_: Dictionary) -> String: var q := str(a_.get("groesse", "")); var sl := str(a_.get("slot", "")); return groesse(sl) if sl != "" and str(a_.get("mittel", "")) == "" or not K.MASSE.has(q) else q
func _gr() -> String: return karton(auf)
func _platz(_al: Vector3) -> void:
	gross = neu.hi.x - neu.lo.x > .20 or neu.hi.y - neu.lo.y > .27; var h := B.y - _boden0; steht = h > .80; rad_ = 1.0 if h < .42 else .15; var ab := .56 if not steht else .50; ab -= .05 * rad_; if str(auf.slot) in ["auspuff", "kruemmer"]: ab += .045
	if steht and str(auf.slot) == "spiegel" and id == "r125": ab -= .09          # der rechte Griff liegt weit drueben
	Pj.origin = Vector3(B.x, _boden0, B.z) + a * ab - Pj.basis.x * (.07 if not steht else .02); if (neu.hi.z - neu.lo.z) > .3 and not steht: Pj.origin += a * .08
	if _tief_lang(neu) or steht and neu.hi.z - neu.lo.z > .3: Pj.origin -= a * (.10 if str(auf.get("slot", "")) != "armaturen" else .16)          # Lenker: nah heran, eine Hand geht bis zur Mitte
	if _ist_rad(): var mz := M.basis.z * signf((M.affine_inverse() * sitz.origin).z); rollt = signf(mz.dot(Pj.basis.x)); Pj.origin = Vector3(B.x, _boden0, B.z) + a * (.53 + maxf(0.0, neu.hi.z - neu.lo.z - .13) * .6) + Pj.basis.x * rollt * .15          # das Rad geht nach vorn (Vorderrad) oder hinten (Hinterrad) aus dem Moped: er kniet etwas dahin versetzt
	elif neu.hi.x - neu.lo.x > .45: Pj.origin += Pj.basis.x * clampf((sitz.origin - B).dot(Pj.basis.x) + (neu.lo.x + neu.hi.x) * .5, -.25, .25) * .65          # langes Teil: vor seiner Mitte knien, nicht vor der Schraube
	wagen_h = (.48 if h >= .42 else .42) if not steht else .88; wagen_z = .0 if h >= .42 or steht else .20 if gross else .06
	tisch_w = .88 + .15 * clampf((((neu.hi.x - neu.lo.x) if _tief_lang(neu) else (neu.hi.z - neu.lo.z)) * 2.0 + .12 - .38) / .22, 0.0, 1.0)
## Tisch links: x = quer (radial von ihm weg), z = laengs. raus = weiter von ihm weg
var tisch_w := .88          ## so weit links steht er. Ein breiter Tisch (Verkleidung, Sitzbank) steht weiter zur Seite, sonst haengt seine Ecke im Moped
func _tisch_x(raus := 0.0) -> Transform3D: var w := tisch_w; var d := Vector3(-sin(w), 0, -cos(w)); return Transform3D(Basis(Vector3.UP, w + PI / 2), d * (.57 + raus) + Vector3(-.02, 0, .02))
## Der Lenker ist von ihm weg lang: auf dem Tisch wird er quer gelegt, sonst kommt er nicht ans andere Ende
func _tief_lang(d: Ding) -> bool: return d.hi.z - d.lo.z > .45 and d.hi.z - d.lo.z > (d.hi.x - d.lo.x) * 1.3
## Grosses Teil auf dem Tisch: Lage beim Tragen, nur um die Hochachse gedreht und lange schiefe Teile (Auspuff) flach gelegt. reihe 0 innen, 1 aussen
func _auf_tisch(d: Ding, reihe: int) -> Transform3D:
	var gr := d.hi - d.lo; var wi := tisch_w - (PI / 2 if _tief_lang(d) else 0.0); var gz := gr.x if _tief_lang(d) else gr.z; var b := Basis(Vector3.UP, wi) * Basis(Vector3.BACK, roll); var tief := INF; var lo := Vector3.INF; var hi := -Vector3.INF
	for v in T.punkte(d.k): var w := Basis(Vector3.BACK, roll) * (Q * v); lo = lo.min(w); hi = hi.max(w)
	tief = lo.y; var m := Vector3((lo.x + hi.x) * .5, tief, (lo.z + hi.z) * .5); var br := clampf(gz * 2.0 + .12, .34, .60); var rad := .57 + (br * .5 - .17) + (1.0 if reihe == 1 else -1.0) * (gz * .5 + .012) - (.03 if gz > .2 else 0.0) - (.09 if id == "rocks" else 0.0); var o := Vector3(-sin(tisch_w), 0, -cos(tisch_w)) * rad + Vector3(-.02, wagen_h - .003, .02); return Pj * Transform3D(b * Q, o - Basis(Vector3.UP, wi) * m)
func _wagen_bauen() -> void:
	wagen = Node3D.new(); add_child(wagen); wagen.top_level = true; wagen.global_transform = Pj * Transform3D(Basis.IDENTITY, Vector3(.52 if neu.eins or gross else .45, 0, -.10 + wagen_z)); wagen_netz(wagen, wagen_h)
	if _ist_rad(): _radstaender()
	elif gross and str(auf.get("neu", true)) == "true":          # grosse Teile: eigener Tisch links vor ihm, schraeg, so dass beide Haende hinkommen
		var br := clampf(((neu.hi.x - neu.lo.x) if _tief_lang(neu) else (neu.hi.z - neu.lo.z)) * 2.0 + .12, .34, .60); tisch = Node3D.new(); add_child(tisch); tisch.top_level = true; tisch.global_transform = Pj * _tisch_x(br * .5 - .17 - (.09 if id == "rocks" else 0.0)); wagen_netz(tisch, wagen_h, br * .5, .34)
	if werk_art != "": var w := T.werkzeug(werk_art); werkz = ding(w, Transform3D.IDENTITY); werkz.x = _werk_liegt(); werkz.k.global_transform = werkz.x
## Kleiner Rollwagen mit Blechwanne: hier liegen Werkzeug und Teile
static func wagen_netz(o: Node3D, h: float, bx := .17, bz := .30) -> void:
	var rot := StandardMaterial3D.new(); rot.albedo_color = Color("#8e1a1c"); rot.metallic = .35; rot.roughness = .36; var du := StandardMaterial3D.new(); du.albedo_color = Color("#1c1d1f"); du.roughness = .85; var st := StandardMaterial3D.new(); st.albedo_color = Color("#9a9ea3"); st.metallic = .9; st.roughness = .38
	var teil := func(gr: Vector3, p: Vector3, m: Material) -> void: var b := BoxMesh.new(); b.size = gr; b.material = m; var i_ := MeshInstance3D.new(); i_.mesh = b; i_.position = p; o.add_child(i_)
	for y: float in ([h, maxf(h - .30, .10)] if h > .5 else [h]):
		teil.call(Vector3(bx * 2, .008, bz * 2), Vector3(0, y - .012, 0), rot); teil.call(Vector3(bx * 2 - .02, .004, bz * 2 - .02), Vector3(0, y - .006, 0), du)
		for s: float in [-1.0, 1.0]: teil.call(Vector3(.006, .045, bz * 2), Vector3(s * bx, y - .001, 0), rot); teil.call(Vector3(bx * 2 + .006, .045, .006), Vector3(0, y - .001, s * bz), rot)
	# Der Wagen hat vier Beine, der Tisch fuer grosse Teile eine Saeule in der Mitte: ein Bein an der Ecke stuende genau vor der Arbeit
	var saeule := bx > .1701 or bz > .3001; if saeule: teil.call(Vector3(.045, h - .055, .045), Vector3(0, (h - .055) * .5 + .048, 0), st); teil.call(Vector3(.035, .022, bz * 1.3), Vector3(0, .058, 0), st); teil.call(Vector3(bx * 1.5, .022, .035), Vector3(0, .058, 0), st)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			if saeule: continue
			teil.call(Vector3(.022, h - .055, .022), Vector3(sx * (bx - .012), (h - .055) * .5 + .048, sz * (bz - .012)), st); var c := CylinderMesh.new(); c.top_radius = .024; c.bottom_radius = .024; c.height = .018; c.material = du; var q := MeshInstance3D.new(); q.mesh = c; q.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(sx * (bx - .012), .024, sz * (bz - .012))); o.add_child(q)
## Werkzeug am Bolzen: +X zu ihm, Griff nach rechts, w = so weit nach oben gedreht
func _werk_an(w: float, raus := 0.0) -> Transform3D:
	var R := Pj.basis.x; var h := (R * cos(w) + Vector3.UP * sin(w)).normalized(); if werk_art in ["schrauber", "zange"]: var n := (R * -sin(w) + Vector3.UP * cos(w)).normalized(); return Transform3D(Basis(a, n, a.cross(n)), B + a * (.004 + raus))
	return Transform3D(Basis(a, h, a.cross(h)), B + a * (.004 + raus))
func _werk_griff() -> Transform3D:          ## Hand am Werkzeug, im Raum des Werkzeugs
	if werkz.rel.has("r"): return werkz.rel.r
	var x := _werk_an(.35); var q: Array = T.GRIFF_AN[werk_art]; var p := x * (q[0] as Vector3); var F := -a; var R := Pj.basis.x; var h: Transform3D
	if q[1] == Vector3.RIGHT: h = Gang.griff("r", p, F * .72 - R * .52 - Vector3.UP * .10, -R * .55 - Vector3.UP * .75)
	else: h = Gang.griff("r", p, F * .86 - Vector3.UP * .42 - R * .10, -Vector3.UP * .86 - F * .3)
	werkz.rel.r = x.affine_inverse() * h; return werkz.rel.r
func _werk_liegt() -> Transform3D:
	var h := Gang.griff("r", Pj * Vector3(.50, wagen_h + .016, -.27 + wagen_z), Pj.basis * Vector3(.27, -.05, -.22 + wagen_z * .85), Vector3.DOWN); var x := h * _werk_griff().affine_inverse(); if wagen == null or not is_instance_valid(wagen): return x
	var b := (wagen.global_transform.affine_inverse() * x) * T.netz("w_" + werk_art, "").get_aabb()          # ganz auf der Ablage: nichts steckt im Rand oder im Boden
	x.origin += wagen.global_basis * Vector3(clampf(0.0, -.158 - b.position.x, maxf(.158 - b.end.x, -.158 - b.position.x)), clampf(wagen_h - .003 - b.position.y, -.02, .03), clampf(0.0, -.286 - b.position.z, maxf(.286 - b.end.z, -.286 - b.position.z))); return x

# ================================================================ Einstellungen (Kamera)
## von/nach: Weltpunkte, zu: Blickpunkt. Faehrt ruhig von von nach nach
func einstellung(von: Vector3, nach_: Vector3, zu: Vector3, zu2 := Vector3.INF, fov := 36.0, sek := 6.0) -> void: _such = {}; _einst = {von = von, nach = nach_, zu = zu, zu2 = zu2 if zu2 != Vector3.INF else zu, fov = fov, sek = sek}; _einst_t = 0.0
## Ohne Schnitt zurueckfahren: das neue Teil bleibt im Bild, er steht auf
func _zurueck(sek: float) -> void:
	var zu: Vector3 = _einst.zu2; var d: Vector3 = (_einst.nach as Vector3) - zu; var hin := B.lerp(Pj * Vector3(0, 1.10, 0), .75); _einst = {von = kam.global_position, nach = hin + (d.normalized() + Vector3.UP * .02).normalized() * 2.75, zu = zu, zu2 = hin, fov = _einst.fov, sek = sek, weich = true}; _einst_t = 0.0
func _kamera(dt: float) -> void:
	if _einst.is_empty(): return
	_einst_t += dt; var e := _einst_t / float(_einst.sek); e = smoothstep(0.0, 1.0, e) if _einst.has("weich") else 1.0 - exp(-e * 1.4) if e > 0.0 else 0.0; var p := (_einst.von as Vector3).lerp(_einst.nach, e); var z := (_einst.zu as Vector3).lerp(_einst.zu2, e); var w := zeit * .7; p += Vector3(sin(w * 1.1), sin(w * 1.7 + 1.0) * .6, sin(w * .9 + 2.0)) * .0035; kam.fov = _einst.fov; kam.look_at_from_position(p, z)
## Freie Sicht: das Moped in Wuerfel von 4 cm. Von jeder moeglichen Kamera aus wird zu den wichtigen Punkten geschaut, die beste gewinnt.
## Zuerst grob (wenige Punkte je Netz, sofort da), dann lueckenlos: die Netze werden Bild fuer Bild gelesen, gerechnet wird nebenher in einem Faden. Einmal je Moped
static var _voll_lager := {}          ## moped -> {Vector3i: true} im Raum des Mopeds, fertig und lueckenlos
static var _voll_auf := {}            ## moped -> {nr, aus} laeuft gerade im Faden
var karte := ""; var frei_weg: Array[Node3D] = []          ## ohne Seitenverkleidung (Ninja, R125, Beta) gibt es eine eigene Sichtkarte
var _voll := {}; var _netze: Array = []; var _punkte: Array = []
func _dicht() -> void:
	if _voll_lager.has(karte): _voll = _voll_lager[karte]; return
	if not _voll.is_empty() or zeit < 2.0: return          # am Anfang steht er frei neben dem Moped, da braucht es die Karte noch nicht
	for q: Array in _netzliste():
		for i_ in (q[0] as Mesh).get_surface_count():
			if (q[0] as ArrayMesh).surface_get_array_len(i_) < 12: continue
			var p: PackedVector3Array = q[0].surface_get_arrays(i_)[Mesh.ARRAY_VERTEX]; var st := maxi(1, p.size() / 90)
			for k in range(0, p.size(), st): _voll[Vector3i((((q[1] as Transform3D) * p[k]) * 25.0).floor())] = true
	_voll[Vector3i(9999, 0, 0)] = true
func _netzliste() -> Array:
	var inv := M.affine_inverse(); var l: Array = []
	for m: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or not m.is_visible_in_tree() or not m.mesh is ArrayMesh: continue
		var x := inv * m.global_transform; if (x * m.get_aabb()).size.length() > .05: l.append([m.mesh, x])
	return l
## Je Bild ein Stueck, damit nichts ruckelt
func _dicht_takt() -> void:
	if _voll_lager.has(karte): return
	if _voll_auf.has(karte):
		var q: Dictionary = _voll_auf[karte]; if WorkerThreadPool.is_task_completed(q.nr): Faeden.warte(q.nr); _voll_auf.erase(karte); _voll_lager[karte] = q.aus; _dicht()
		return
	if _netze.is_empty() and _punkte.is_empty(): _netze = _netzliste(); if _netze.is_empty(): return
	var t0 := Time.get_ticks_usec()
	while not _netze.is_empty() and Time.get_ticks_usec() - t0 < 1500:
		var q: Array = _netze[-1]; var mesh: ArrayMesh = q[0]; var nr: int = q[2] if q.size() > 2 else 0
		if nr >= mesh.get_surface_count(): _netze.pop_back(); continue
		var ar := mesh.surface_get_arrays(nr); _punkte.append([ar[Mesh.ARRAY_VERTEX], ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX] != null else PackedInt32Array(), q[1]]); if q.size() > 2: q[2] = nr + 1
		else: q.append(1)
	if _netze.is_empty(): var aus := {}; _voll_auf[karte] = {aus = aus, nr = WorkerThreadPool.add_task(_wuerfeln.bind(_punkte, aus), false, "sichtkarte")}; _punkte = []; _netze = []
## Laeuft im Faden: nur Zahlen, keine Knoten
static func _wuerfeln(pk: Array, aus: Dictionary) -> void:
	for q: Array in pk:
		var p: PackedVector3Array = (q[2] as Transform3D) * (q[0] as PackedVector3Array); var ix: PackedInt32Array = q[1]; var n := ix.size() if ix.size() > 0 else p.size()
		for k in range(0, n - 2, 3):
			var v0 := p[ix[k]] * 25.0 if ix.size() > 0 else p[k] * 25.0; var v1 := p[ix[k + 1]] * 25.0 if ix.size() > 0 else p[k + 1] * 25.0; var v2 := p[ix[k + 2]] * 25.0 if ix.size() > 0 else p[k + 2] * 25.0
			aus[Vector3i(v0.floor())] = true; var e1 := v1 - v0; var e2 := v2 - v0; var m := maxf(e1.length_squared(), e2.length_squared()); if m < .6: continue
			var t := ceili(sqrt(m) * 1.3)          # grosse Dreiecke ganz ausfuellen
			for a_ in t + 1:
				for b_ in t + 1 - a_: aus[Vector3i((v0 + e1 * (float(a_) / t) + e2 * (float(b_) / t)).floor())] = true
	aus[Vector3i(9999, 0, 0)] = true
## Wie weit das Moped von o aus nach aussen (Richtung a) reicht, hoechstens 34 cm. -1 = da ist nichts. Ein duenner Hebel davor (Kickstarter, Raste) zaehlt nicht: gemessen wird je Feld von 12 mm, genommen das mittlere
func _aussen(o: Vector3) -> float:
	var iv := M.affine_inverse(); var lo := iv * o; var la := iv.basis * a; var feld := {}; var lh := (iv.basis * Vector3.UP - la * la.dot(iv.basis * Vector3.UP)).normalized(); var lq := la.cross(lh); var bx := AABB(lo - Vector3.ONE * .04, Vector3.ONE * .08).merge(AABB(lo + la * .34 - Vector3.ONE * .04, Vector3.ONE * .08))
	for q: Array in _netzliste():
		if not ((q[1] as Transform3D) * (q[0] as Mesh).get_aabb()).intersects(bx): continue
		for i_ in (q[0] as Mesh).get_surface_count():
			var p: PackedVector3Array = q[0].surface_get_arrays(i_)[Mesh.ARRAY_VERTEX]; var n := (q[1] as Transform3D).affine_inverse() * bx; for k in range(0, p.size(), maxi(1, p.size() / 6000)):
				if not n.has_point(p[k]): continue
				var v := (q[1] as Transform3D) * p[k] - lo; var u := v.dot(la); if u < .34 and (v - la * u).length() < .040: var fe := Vector2i((Vector2(v.dot(lh), v.dot(lq)) / .012).floor()); feld[fe] = maxf(feld.get(fe, -1.0), u)
	if feld.is_empty(): return -1.0
	var w := feld.values(); w.sort(); return w[mini(w.size() - 1, int(w.size() * .62))]
## Wie viel zwischen Kamera k und Punkt z steht: Moped (Wuerfel) und Koerper (Kugeln [Mitte, Radius])
func _verdeckt_von(k: Vector3, z: Vector3, kug: Array) -> float:
	var d := k - z; var l := d.length(); d /= l; var iv := M.affine_inverse(); var lz := iv * z; var ld := iv.basis * d; var o := 0.0; var w := .09
	while w < l - .05:
		if _voll.has(Vector3i(((lz + ld * w) * 25.0).floor())): o += 1.0
		w += .04
	for q: Array in kug: var c: Vector3 = q[0]; var u := (c - z).dot(d); if u > .05 and u < l and (z + d * u).distance_to(c) < float(q[1]) and (q[1] > .061 or c.distance_to(z) > .15): o += 6.0          # der Unterarm gleich hinter der Hand gehoert zu dem, was man sehen will
	return o
## m = worum es geht, ziele = [[Punkt, Gewicht]], ab = Abstand, hoch = moegliche Hoehenwinkel, sp = Oeffnung. Bevorzugt links (seine rechte Hand arbeitet), wenn es dort genauso frei ist
var _guete := 0.0          ## Note der letzten Suche: unter 3 ist die Sicht frei
func _beste(m: Vector3, ziele: Array, kug: Array, ab: float, hoch: Array, sp: Array, lieb := 1.15, wie := Vector3.ZERO, gern := -1.0, deck: Array = []) -> Vector3:
	var j := _suche(m, ziele, kug, ab, hoch, sp, lieb, wie, gern, deck); _suche_weiter(j, 0); _guete = j.best; return j.aus
func _suche(m: Vector3, ziele: Array, kug: Array, ab: float, hoch: Array, sp: Array, lieb: float, wie: Vector3, gern: float, deck: Array) -> Dictionary:
	_dicht(); var l: Array = []; for li: float in [-1.0, 1.0]:
		for w: float in sp: for h: float in hoch: l.append(Vector3(li, w, h))
	return {l = l, i = 0, m = m, ziele = ziele, kug = kug, ab = ab, lieb = lieb, wie = wie, gern = gern, deck = deck, best = INF, aus = Vector3.ZERO}
## Rechnet weiter, bis us Mikrosekunden um sind (0 = bis zum Ende). true = fertig
func _suche_weiter(j: Dictionary, us: int) -> bool:
	var t0 := Time.get_ticks_usec(); var R := Pj.basis.x; var m: Vector3 = j.m; var kug: Array = j.kug; var deck: Array = j.deck
	while j.i < (j.l as Array).size():
		if us > 0 and Time.get_ticks_usec() - t0 > us: return false
		var q3: Vector3 = j.l[j.i]; j.i += 1; var li := q3.x; var w := q3.y; var h := q3.z; var best: float = j.best
		var d := (a * cos(w) + R * li * sin(w)) * cos(h) + Vector3.UP * sin(h); var k := m + d * float(j.ab); var o := (0.0 if li == j.gern or j.gern == 0.0 else .8) + absf(w - j.lieb) * (1.2 if j.lieb < 1.3 else 4.0) + absf(h - .36) * 1.5
		if not steht and not _ist_rad(): o += maxf(0.0, -cos(w)) * 14.0          # von der anderen Seite des Mopeds steht das Moped selbst davor: man saehe gar nichts von der Arbeit
		if j.wie != Vector3.ZERO: o += (1.0 - d.dot(j.wie)) * 9.0          # zweite Nahaufnahme: moeglichst wieder derselbe Platz
		for z: Array in j.ziele: if o < best: o += minf(_verdeckt_von(k, z[0], kug), 9.0) * float(z[1])
		if o < best: for q: Array in kug: if (q[0] as Vector3).distance_to(k) < float(q[1]) + .22: o += 12.0
		if o < best and not deck.is_empty(): var ge := _gedeckt(k, m, deck); o += maxf(0.0, ge - DECK) * 26.0 + maxf(0.0, ge - .36) * 60.0          # mehr als ein gutes Drittel Ruecken im Bild nur, wenn es gar nicht anders geht
		if o < best: j.best = o; j.aus = d
	return true
var _such := {}; var _such_dann := Callable()          ## die Suche nach dem Platz fuer die Nahaufnahme laeuft ueber ein paar Bilder verteilt, damit nichts ruckelt
## Welcher Teil des Bildes ist von etwas verstellt, das deutlich vor der Arbeit steht (Ruecken, Schulter, Knie, abgestelltes Rad)? 0..1, im Raster 12 mal 8
const DECK := .16          ## so viel darf es sein, ohne Abzug
static func _gedeckt(k: Vector3, m: Vector3, kug: Array, fov := 37.0) -> float:
	var f := m - k; var l := f.length(); f /= l; var x_ := f.cross(Vector3.UP).normalized(); var y_ := x_.cross(f); var ty := tan(deg_to_rad(fov * .5)); var tx := ty * 16.0 / 9.0; var feld := PackedByteArray(); feld.resize(96); var n := 0
	for q: Array in kug:
		var v: Vector3 = (q[0] as Vector3) - k; var z := v.dot(f); if z < .06 or z > l - .15: continue
		var ra := float(q[1]) / z; var x := v.dot(x_) / z; var y := v.dot(y_) / z; if absf(x) > tx + ra or absf(y) > ty + ra: continue
		for i_ in range(maxi(0, int((x - ra + tx) / tx * 6.0)), mini(11, int((x + ra + tx) / tx * 6.0)) + 1):
			for j in range(maxi(0, int((y - ra + ty) / ty * 4.0)), mini(7, int((y + ra + ty) / ty * 4.0)) + 1):
				if feld[j * 12 + i_] == 0 and Vector2(((i_ + .5) / 6.0 - 1.0) * tx - x, ((j + .5) / 4.0 - 1.0) * ty - y).length() < ra: feld[j * 12 + i_] = 1; n += 1
	return n / 96.0
## Er selbst und was neben ihm steht, grob als Kugeln
func _kugeln(kopf := true, weit := false, nah := false) -> Array:
	var l: Array = []; var kn := not steht
	for q: Array in ([[0, .52, .10, .17], [.0, .80, .02, .17], [-.10, .50, -.30, .10], [-.10, .28, -.34, .09], [.16, .84, -.02, .10], [-.18, .84, -.02, .10], [.12, .18, .10, .11]] if kn else [[0, 1.0, .10, .17], [0, 1.25, .05, .18], [-.1, .5, .02, .10], [.1, .5, .02, .10]]): l.append([Pj * Vector3(q[0], q[1], q[2]), q[3]])
	if kopf: l.append([Pj * Vector3(0, 1.10 if kn else 1.58, -.10), .13])
	if nah and B != Vector3.ZERO:          # vorgebeugt mit dem rechten Arm am Teil, der linke auf dem Knie: Schulter, Arm und Kopf dort, wo sie beim Arbeiten sind
		var sch := Pj * Vector3(.17, .98 if kn else 1.38, -.12); var hin := B + a * .16 - sch; var vorl := maxf(hin.length() - .56, 0.0); sch += hin.normalized() * vorl; var br := sch - Pj.basis.x * .17; hin = B + a * .14 - sch
		for t: Array in [[0.0, .10], [.22, .07], [.45, .065], [.66, .06], [.84, .05]]: l.append([sch + hin * float(t[0]) - Vector3.UP * .07 * sin(PI * float(t[0])) + Pj.basis.x * .05 * sin(PI * float(t[0])), t[1]])
		l.append([br, .17]); l.append([br + Vector3.UP * .20 - a * .08, .13]); if kn: l.append([Pj * Vector3(-.17, .74, -.18), .07]); l.append([Pj * Vector3(-.13, .60, -.36), .07])
	if _ist_rad() and tisch:          # das andere Rad im Staender
		for k in 6: l.append([tisch.global_transform * Vector3(cos(TAU * k / 6.0) * .18, .30 + sin(TAU * k / 6.0) * .18, 0), .13])
	elif gross and tisch: for k in 2: l.append([Pj * (Vector3(-sin(tisch_w), 0, -cos(tisch_w)) * (.55 + .2 * k) + Vector3(0, wagen_h + (neu.hi.y - neu.lo.y) * .5, 0)), maxf(neu.hi.y - neu.lo.y, .16) * .5])
	for w: Array in [[wagen, .17, .30]] + ([[tisch, .17, .34]] if not _ist_rad() else []):
		if w[0] != null and is_instance_valid(w[0]): for x: float in [-.6, .6]: for z: float in [-.8, 0.0, .8]: l.append([(w[0] as Node3D).global_transform * Vector3(x * float(w[1]), wagen_h, z * float(w[2])), .115])
	if weit and paket != null: for x: float in [-.8, -.4, 0.0, .4, .8]: l.append([Pb * Vector3(x, bank_h - .05, -.55), .34])
	if weit and paket != null: l.append([paket.innen(), .34])
	return l
## Koerper, wie er in diesem Augenblick wirklich steht: Kugeln entlang der Knochen. Damit verdeckt sein Knie oder Arm in der Nahaufnahme nichts
var _anz_knochen := 0
func _knochen() -> Array:
	var l: Array = []; var r: Object = g.r; var bi: Dictionary = r.bi; var x: Transform3D = g.lage(); var p := func(n: String) -> Vector3: return x * (r.P[bi[n]] as Vector3)
	for q: Array in [["upperarm_l", "lowerarm_l", .075], ["upperarm_r", "lowerarm_r", .075], ["lowerarm_l", "hand_l", .06], ["lowerarm_r", "hand_r", .055], ["thigh_l", "calf_l", .10], ["thigh_r", "calf_r", .10], ["calf_l", "foot_l", .07], ["calf_r", "foot_r", .07], ["upperarm_l", "upperarm_r", .11], ["spine_01", "neck_01", .17]]:
		var o: Vector3 = p.call(q[0]); var e: Vector3 = p.call(q[1]); var n := maxi(2, ceili(o.distance_to(e) / (float(q[2]) * 1.2)))
		for k in n: l.append([o.lerp(e, float(k) / n), q[2]])
	l.append([(p.call("head") as Vector3) + Vector3.UP * .06, .13]); _anz_knochen = l.size(); return l
## Nah an die Arbeit. Erst rufen, wenn die Haende fast da sind: geschaut wird an dem Koerper vorbei, der jetzt dasteht (und an dem vom Loesen, falls er danach wieder schraubt)
var _kn_vor: Array = []          ## die Knochen kurz vorher: wohin er sich gerade beugt
var _nah_merk: Array = []; var _nah_d := Vector3.ZERO; var _nah_g := 0.0; var _nah_z: Array = []
func _nah(geschaetzt := false) -> void:
	var U := Vector3.UP; var gr := B + a * .10 + Pj.basis.x * .12 - U * .02; var ku := _knochen() if not geschaetzt else _kugeln(false, false, true); if geschaetzt: pass
	elif werk_art != "" and _nah_merk.is_empty(): _nah_merk = ku.duplicate()
	else: ku += _nah_merk
	if _kn_vor.size() == _anz_knochen and not geschaetzt: for i in _kn_vor.size(): var h: Vector3 = (ku[i][0] - _kn_vor[i][0]) * 3.0; if h.length() > .04: ku.append([ku[i][0] + h.limit_length(.26), ku[i][1]])
	_kn_vor = []
	var deck := ku.duplicate()
	if _ist_rad(): for q: Array in _kugeln(false).filter(func(x: Array) -> bool: return x[1] == .13): ku.append(q); deck.append(q)          # das andere Rad im Staender
	for q: Array in _kugeln(false, true):          # Wagen und Tisch: auch nicht unter der Platte hindurch
		if q[1] == .115: ku.append(q); ku.append([(q[0] as Vector3) - U * .17, .13]); if not _ist_rad(): deck.append(q)
	if gross and tisch and not _ist_rad(): for q: Array in _kugeln(false): if q[1] >= maxf(neu.hi.y - neu.lo.y, .16) * .5 - .0001 and (q[0] as Vector3).distance_to(tisch.global_position + U * (q[0].y - tisch.global_position.y)) < .5: deck.append(q)
	var zl: Array = [[B + a * .02, 1.0], [gr, .7], [B + a * .10 - U * .03, .5]]
	if not geschaetzt:
		zl = [[B + a * .03, .8], [(g.hand_welt("r") as Transform3D).origin + a * .02, 1.3]]; if haende.l.k1 > .5 and not haende.l.ziel.get_method() == &"_aufs_knie": zl.append([(g.hand_welt("l") as Transform3D).origin + a * .02, .6])
		if _nah_z.is_empty(): _nah_z = zl
		else: zl = _nah_z          # beim zweiten Mal geht es um dieselbe Stelle
	if _ist_rad():          # am Rad von vorn (Hinterrad: von hinten) am Reifen vorbei: Achse, Hand und Gesicht. Naeher dran waere nur sein Knie im Bild
		zl = zl.slice(0, 2); if not geschaetzt: zl.append([(g.lage() as Transform3D) * (g.r.P[g.r.bi.head] as Vector3) + a * -.08, .5])
		_such = _suche(_rad_mitte(), zl, ku, 1.5, [.08, .22, .38, .56], [2.35, 2.2, 2.05, 1.9, 1.75, 1.55], 2.0, _nah_d, rollt, deck); _such.l = (_such.l as Array).filter(func(v: Vector3) -> bool: return v.x == rollt); _such_dann = _nah_da; return          # nie von der anderen Seite: dort steht das Moped davor
	_such = _suche(B, zl, ku, 1.15, [.20, .42, .66, .92], [2.1, 1.85, 1.6, 1.35, 1.10, .80, .50] if not steht else [2.9, 2.6, 2.3, 2.0, 1.75, 1.5, 1.2, .8], 1.30 if not steht else 2.2, _nah_d, 0.0 if not steht else -1.0, deck); _such_dann = _nah_da
## Ganz nah dran: nur die Schraube, die Finger, das Werkzeug. Von derselben Seite, die _nah als frei gefunden hat
func _nah_klein() -> void:
	if _nah_d == Vector3.ZERO: _nah(); return
	var ab := .74 if not steht else .84; var m := B + a * .035; einstellung(m + _nah_d * (ab + .10), m + _nah_d * ab, m, m + Vector3.UP * .01, 26.0, 5.0)
## Platz tief unten, um unter den Motor zu schauen (Wanne, Oel): vorbei an ihm und am Wagen
func _nah_tief(m: Vector3, ab := 1.10) -> void:
	var ku := _knochen(); for q: Array in _kugeln(false, true): if q[1] == .115: ku.append(q); ku.append([(q[0] as Vector3) - Vector3.UP * .17, .13])
	_such = _suche(m, [[m, 1.4], [B, .8]], ku, ab, [.06, .20, .36], [1.95, 1.7, 1.45, 1.2, .9], 1.45, Vector3.ZERO, 0.0, ku); _such_dann = func(d: Vector3) -> void: einstellung(m + d * (ab + .12), m + d * ab, m, m + Vector3.UP * .02, 38.0, 4.0)
## Die Schale mit den Schrauben: man sieht, wie sie hineinfallen und wie er sie wieder nimmt
func _nah_schale() -> void:
	var m := schale_x.origin + Vector3.UP * .05; var ku := _knochen() + _kugeln(false); _such = _suche(m, [[m, 1.4]], ku, .78, [.50, .75, 1.0], [1.9, 1.6, 1.3, 1.0, .7, .4], 1.4, Vector3.ZERO, 0.0, ku); _such_dann = func(d: Vector3) -> void: einstellung(m + d * .84, m + d * .76, m, m, 34.0, 3.0)
func _rad_mitte() -> Vector3: return B + a * .13 + Vector3.UP * .15
func _nah_da(d: Vector3) -> void:
	var U := Vector3.UP
	if _nah_d != Vector3.ZERO and _guete > 4.0 and _nah_g < _guete: d = _nah_d; _guete = _nah_g          # er beugt sich gerade mit beiden Haenden darueber und nimmt jede Sicht: dann der Platz vom Loesen, beim Festziehen ist er dort wieder frei
	_nah_d = d; _nah_g = _guete; var m := B + a * .09 + Pj.basis.x * .03
	if steht: m += U * .15          # im Stehen passt das Gesicht mit hinein
	var ab := 1.12 if not steht else 1.38; if _ist_rad(): m = _rad_mitte(); ab = 1.42
	einstellung(m + d * (ab + .12), m + d * ab, m, m - a * .02, 37.0, 6.0)
## Ablegen und das Neue nehmen: die Ablage, seine Haende und sein Gesicht
func _ablage(p1: Vector3, p2: Vector3) -> void:
	var U := Vector3.UP; var m := (p1 + p2) * .5 + U * .08; var kopf := Pj * Vector3(0, 1.02 if not steht else 1.50, -.22); var ku: Array = []
	for k in 6: ku.append([Pj * Vector3(0, lerpf(.35, .95 if not steht else 1.35, k / 5.0), -.05 - .03 * k), .17])
	for k in 5: ku.append([Pj * Vector3(-.12, lerpf(.10, .58, k / 4.0), -.36), .08])
	var zi := m.lerp(kopf, .42); var d := _beste(zi, [[p1 + U * .06, 1.0], [p2 + U * .06, .8], [kopf, .8], [B, .15]], ku, 1.75, [.20, .38, .58], [2.5, 2.2, 1.95, 1.75, 1.50, 1.25, 1.0, .7], 1.9, Vector3.ZERO, 1.0 if (p1 - Pj.origin).dot(Pj.basis.x) > 0.0 else -1.0)
	einstellung(zi + d * 1.80, zi + d * 1.66, zi, zi - U * .02, 38.0, 4.0)
## Er schaut sich etwas an, das er in der Hand hat: von vorn, Gesicht und Hand im Bild
func _gesicht(p: Vector3) -> void:
	var U := Vector3.UP; var kopf := Pj * Vector3(0, 1.08 if not steht else 1.56, -.08); var d := _beste(p, [[p, 1.0], [kopf, .8]], _kugeln(false) + _knochen(), 1.1, [.02, .20, .40], [2.45, 2.15, 1.85, 1.55], 2.1, Vector3.ZERO, 0.0); var m := p.lerp(kopf, .35)
	einstellung(m + d * 1.18, m + d * 1.06, m, m - U * .01, 34.0, 4.0)
## Er ganz im Bild, mit dem Moped. weit: man sieht ihn auch noch kommen
func _ganz(weit := false) -> void:
	var U := Vector3.UP; var ho := Pj.origin + U * (.62 if not steht else 1.0) - a * .10; var d := _beste(ho, [[B, .30], [Pj * Vector3(0, 1.10 if not steht else 1.58, -.12), .8], [Pj * Vector3(0, .8, 0), .3], [Pj * Vector3(.02, .72 if not steht else 1.10, -.30), .3]], _kugeln(false, true), 2.4, [.10, .24, .40], [2.15, 1.95, 1.75, 1.50, 1.25, 1.0], 1.80); var ab := 2.75 if weit else 2.25
	einstellung(ho + d * ab + U * (.12 if weit else 0.0) + a * (.15 if weit else 0.0), ho + d * (ab - .28), ho + (U * .16 + a * .20 if weit else Vector3.ZERO), ho - U * .04, 40.0, 5.0)
func klang(n: String, o := Vector3.INF, laut := 1.0) -> void: Pflege.klang(self, n, o, laut)

# ================================================================ AUSPACKEN
## So liegt das Teil im Karton. ms = Masse des Kartons
func _legen(ms: Vector3) -> Transform3D:
	var R := Pb.basis.x; var U := Vector3.UP; var mitte := paket_x * Vector3(0, ms.y * .42, 0); var liegt := Transform3D(Pb.basis * Q, mitte); var mi := (neu.lo + neu.hi) * .5; liegt.origin -= Pb.basis * mi; if quer and neu.hi.x - neu.lo.x > ms.z * .985: liegt = Transform3D(Basis(U, PI / 2) * liegt.basis, Vector3.ZERO); liegt.origin = mitte - Basis(U, PI / 2) * (Pb.basis * mi)
	if neu.hi.y - neu.lo.y > ms.y * .85 and neu.hi.z - neu.lo.z < neu.hi.y - neu.lo.y: var b := Basis(R, -PI / 2) * Pb.basis; liegt = Transform3D(b * Q, mitte - U * (ms.y * .12) - b * mi)
	var unten: float = ((paket_x.affine_inverse() * liegt * Transform3D(Q.inverse(), Vector3.ZERO)) * AABB(neu.lo, neu.hi - neu.lo)).position.y; liegt.origin.y += maxf(0.0, .008 - unten)          # nicht durch den Boden
	return liegt
func _plan_auspacken() -> void:
	if str(auf.art) == "auspacken": g.reich = .94          # ueber dem Karton streckt er die Arme mehr und bueckt sich weniger
	if str(auf.art) == "auspacken" and str(auf.slot) == "gabel" and absf(Q.x.z) > .7: Q = Basis(Vector3.UP, -PI / 2 * signf(Q.x.z)) * Q; _greifpunkte(neu)          # Gabel: ein Rohr links, eins rechts vor ihm, an jedem eine Hand, oben lehnt sie von ihm weg. Sonst haelt er eins und das andere schwebt daneben
	var gr0 := neu.hi - neu.lo; if str(auf.art) == "auspacken" and str(auf.slot) != "gabel" and gr0.z > .30 and gr0.z > gr0.x * 1.15: Q = Basis(Vector3.UP, PI / 2) * Q; _greifpunkte(neu)          # Lenker, Koffer, Traeger: im Karton und vor ihm liegen sie quer, nicht mit dem Ende auf sein Gesicht zu. Beim Anbauen zaehlt wieder die Lage am Moped
	gr0 = neu.hi - neu.lo; if str(auf.art) == "auspacken" and gr0.y > .66 and gr0.y > gr0.x and (gr0.x > .62 or gr0.y >= .86): Q = Basis(Vector3.BACK, PI / 2) * Q; _greifpunkte(neu)          # hoeher als jeder Karton tief ist: er nimmt es liegend heraus, eine Hand an jedem Ende
	var vorn_flach := 0.0; gr0 = neu.hi - neu.lo; if str(auf.art) == "auspacken" and str(auf.slot) != "gabel" and gr0.y > .40 and gr0.z > .36:          # tief und einseitig hoch (Traeger mit Seitenkoffern): die hohe Seite kommt von ihm weg, sonst zieht er sie sich durchs Gesicht
		var nah := -9.0; var fern := -9.0; var mz := (neu.lo.z + neu.hi.z) * .5
		for v: Vector3 in T.punkte(neu.k):
			var w: Vector3 = Q * v; if w.z > mz + gr0.z * .15: nah = maxf(nah, w.y)
			elif w.z < mz - gr0.z * .15: fern = maxf(fern, w.y)
		if nah > fern + .06: Q = Basis(Vector3.UP, PI) * Q; _greifpunkte(neu); vorn_flach = .06
	var ms: Vector3 = K.MASSE[_gr()]; var liegt := _legen(ms); bank_h = BANK
	var braucht: Vector3 = ((paket_x.affine_inverse() * liegt * Transform3D(Q.inverse(), Vector3.ZERO)) * AABB(neu.lo, neu.hi - neu.lo)).size
	if braucht.x > ms.x or braucht.y > ms.y + .015 or braucht.z > ms.z:          # passt in keinen Karton von der Stange (breiter Lenker, Vollverkleidung): einer nach Mass, laengs vor ihm wie beim Auspuff, das Teil flach hinein. Hohe Kartons stehen auf einer niedrigeren Bank
		var d := neu.hi - neu.lo; var e := [0, 1, 2]; e.sort_custom(func(x: int, y: int) -> bool: return d[x] > d[y])
		if neu.rel.has("l") and neu.rel.has("r"):          # die Haende liegen im Karton nebeneinander, nicht hintereinander: sonst geht der rechte Arm quer durch seinen Bauch
			var ab: Vector3 = (Q * ((neu.rel.r as Transform3D).origin - (neu.rel.l as Transform3D).origin)).abs(); if ab[e[1]] > ab[e[0]] and d[e[0]] < .56: var e0: int = e[0]; e[0] = e[1]; e[1] = e0
		var sp := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]; sp[e[0]] = Vector3.RIGHT; sp[e[2]] = Vector3.UP; sp[e[1]] = Vector3.BACK
		var b := Basis(sp[0], sp[1], sp[2]); if b.determinant() < 0.0: sp[e[1]] = Vector3.FORWARD; b = Basis(sp[0], sp[1], sp[2])
		ms = Vector3(clampf(d[e[0]] + .035, .30, 1.10), clampf(d[e[2]] * 1.06 + .03, .12, .50), clampf(d[e[1]] + .035, .20, .70)); var bq := Pb.basis * b * Q; var eng := 0.0; var engh := 0.0; var engx := 0.0
		for s: String in neu.rel: var h := Pb.basis.inverse() * (bq * (_von_oben(Transform3D(bq, Vector3.ZERO), neu.rel[s]).origin - Q.inverse() * ((neu.lo + neu.hi) * .5))); eng = maxf(eng, h.z + .055 - ms.z * .5); engh = maxf(engh, .055 - h.z - ms.z * .5); engx = maxf(engx, absf(h.x) + .055 - ms.x * .5)          # so viel Platz braucht seine Hand zwischen Teil und Wand
		ms.x = minf(ms.x + engx * 2.0, 1.16); ms.z = minf(ms.z + eng + engh, .74); bank_h = BANK - maxf(0.0, ms.y - .24); quer = false
		paket_x = Pb * Transform3D(Basis.IDENTITY, Vector3(0, bank_h, -.30 - ms.z * .5)); liegt = Transform3D(bq, paket_x * Vector3(0, ms.y * .5, (engh - eng) * .5) - Pb.basis * b * ((neu.lo + neu.hi) * .5))
	# Nichts schaut durch Wand, Boden oder den geschlossenen Deckel: der Karton ist die paar Millimeter groesser
	var kx := paket_x.affine_inverse() * liegt; var kh_ := 0.0; var kb := 0.0; var kt := 0.0; var ku := 9.0
	for v: Vector3 in T.punkte(neu.k): var w: Vector3 = kx * v; kh_ = maxf(kh_, w.y); ku = minf(ku, w.y); kb = maxf(kb, absf(w.x)); kt = maxf(kt, absf(w.z))
	if ms.x > .5 and not str(auf.slot) in T.RAD:          # nur grosse Teile: bei kleinen und bei Raedern stoert der breitere Karton
		for s: String in neu.rel: kb = maxf(kb, minf(ms.x * .5 + .09, absf((kx * _von_oben(Transform3D(liegt.basis, Vector3.ZERO), neu.rel[s]).origin).x) + .085))          # neben dem Teil ist Platz fuer Hand und Unterarm
	var kd := maxf(0.0, .004 - ku); liegt.origin.y += kd; ms = Vector3(maxf(ms.x, minf(kb * 2.0 + .012, ms.x + .20)), maxf(ms.y, minf(kh_ + kd + .012, ms.y + .05)), maxf(ms.z, minf(kt * 2.0 + .012, ms.z + .04)))
	paket = K.new(); add_child(paket); paket.top_level = true; paket.global_transform = paket_x; paket.baue("lang" if not quer else _gr(), ms); var F := -Pb.basis.z; var R := Pb.basis.x; var U := Vector3.UP; var c := paket_x.origin; var bb := ms.z if quer else ms.x; var bt := ms.x if quer else ms.z; var seit := R * (1.0 if (M.basis.z).dot(R) * (M.affine_inverse() * Pb.origin).z <= 0.0 else -1.0)
	bank_netz(self, Transform3D(Pb.basis, Pb * Vector3(0, bank_h - BANK, -.25)), bank_h - UNTEN)
	g.setze(Pb.origin + F * (0.0 if quer else .035 * smoothstep(.36, .50, bt)), Pb.basis.get_euler().y); var messer := ding(Node3D.new(), Transform3D.IDENTITY); messer.k.visible = false; _messer_netz(messer.k)
	neu.x = liegt; neu.k.visible = true; g.hindernis = func(p: Vector3, q: Vector3) -> float: return paket.durch(p, q) if is_instance_valid(paket) and paket.is_visible_in_tree() else 0.0
	# Die Klappe auf seiner Seite haengt am Ende ganz herunter, lange ueber die Bankkante (sonst greift er durch sie hindurch), die anderen stehen schraeg nach aussen
	var weit_ := func(k: int) -> float: var ln_ := ms.z * .5 if k < 2 else minf(ms.x, ms.z) * .46; return (PI + minf(1.25, maxf(asin(clampf(ms.y * .97 / ln_, 0.0, 1.0)), atan2(ms.y * .97, maxf(-.25 - (Pb.affine_inverse() * c).z - bt * .5, .01))))) if paket.aussen(k).dot(F) < -.5 else (K.OFFEN if k < 2 else (PI + minf(.6, asin(clampf(ms.y * .97 / ln_, 0.0, 1.0))) if ms.z > .36 and ms.y > .18 and not str(auf.slot) in T.RAD else K.INNEN))
	var seit_ := PI + minf(.6, asin(clampf(ms.y * .97 / (ms.z * .5), 0.0, 1.0)))          # kleiner Karton: die beiden Seitenklappen legen sich ganz um
	var L: int = 0; var N: int = 1; var ln: int = 2 if quer else 2; var rn: int = 3          # L/N grosse Klappen (links/rechts, beim langen Karton hinten/vorn), ln/rn die kleinen (vorn/hinten, beim langen links/rechts)
	_s("ran", .55, func() -> void: klang("paket"); blick_z = (func() -> Vector3: return c + U * ms.y); einstellung(c + F * 1.48 + seit * .88 + U * .76, c + F * 1.36 + seit * .76 + U * .70, c + U * (ms.y * .5 + .24) - F * .16, c + U * (ms.y * .5 + .20) - F * .12, 37.0, 4.0); hand("l", func(_u: float) -> Transform3D: return Gang.griff("l", c + R * -minf(bb * .30, .20) + U * (ms.y + .006) - F * minf(bt * .22, .10), F - U * .10 + R * .15, -U), .5, "offen"))
	# Messer: am Band entlang, quer liegende Naht von links nach rechts, laengs liegende von hinten zu sich her
	var weit := minf(1.0, .66 / bt) if quer else minf(1.0, .84 / bb); var an_ := .5 - weit * .5 if quer else maxf(.5 - weit * .5, .5 - .20 / bb)          # langer Karton: er setzt knapp links der Mitte an, sonst muesste der rechte Arm quer vor der Brust durch
	var mh := func(x: float, hoch: float) -> Transform3D: var p := paket.schnitt_ort(lerpf(.5 - weit * .5, .5 + weit * .5, 1.0 - x) if quer else lerpf(an_, .5 + weit * .5, x)) + U * (.012 + hoch); return Gang.griff("r", p - F * .060 + U * .080 + R * .015, (F * .66 - U * .68 - R * .20), (-R * .85 - U * .25 + F * .1))
	_s("messer", .50, func() -> void: hand("r", func(u: float) -> Transform3D: return mh.call(.02, .05 * (1.0 - u)), .46, "faust", .04); nach(.14, func() -> void: messer.rel.r = _messer_rel(); messer.k.visible = true; nimm(messer, "r")), func(u: float) -> void: if not quer: paket.schnitt(an_ * smoothstep(.55, 1.0, u), quer))
	_s("schneiden", 1.0, func() -> void: hand("r", func(u: float) -> Transform3D: return mh.call(lerpf(.02, .98, smoothstep(.04, .96, u)), 0.0), .08, "faust", 0.0), func(u: float) -> void: paket.schnitt(smoothstep(.04, .96, u) if quer else lerpf(an_, 1.0, smoothstep(.04, .96, u)), quer))
	# Klappen: Finger in den Spalt, Handflaeche drueckt nach aussen. Weit weg laesst er los, den Rest faellt sie allein
	var kh := func(s: String, k: int, x: float) -> Transform3D:
		var q: Array = paket.richtung(k); var hn: Vector3 = paket.aussen(k); var vor := hn.dot(F); var sg := 1.0 if s == "r" else -1.0; var fi := (F * .80 - U * .55) if absf(vor) < .5 else (R * -sg * .85 + U * ((.35 if ms.z > .30 else -.12) if vor > 0.0 else -.45) + F * .15); if absf(vor) >= .5 and signf((paket.kante(k, x) - paket.kante(k, 0.0)).dot(R)) != sg: x = -x
		if vor < -.5: return Gang.griff(s, paket.kante(k, x) - (q[0] as Vector3) * .050 + (q[1] as Vector3) * .044, (q[0] as Vector3) + R * -sg * .35, -(q[1] as Vector3))          # die Klappe auf seiner Seite fasst er von aussen, sonst steckte der Arm in ihr
		return Gang.griff(s, paket.kante(k, x) - (q[0] as Vector3) * .030 - (q[1] as Vector3) * (.022 if absf(vor) < .5 else .032), fi, hn * .8 + (q[1] as Vector3) * .5)
	var gx := 0.0 if quer else .17
	# auf(k0, k1, weit, los): beide Haende heben ihre Klappe bis zum Winkel los, dann faellt sie allein weiter
	var auf_ := func(hr_: int, hl_: int, x: float, _d: float, los: float, _ganz_: float) -> void:
		for q: Array in [["r", hr_, 1.0], ["l", hl_, -1.0]]:
			if q[1] < 0: continue
			var halt := {x = Transform3D.IDENTITY, ab = false}
			hand(q[0], func(_u: float) -> Transform3D:
				if not halt.ab: halt.x = kh.call(q[0], q[1], x); halt.ab = paket.w[q[1]] > los
				return halt.x, .05, "offen", 0.0)
	var weg_ := func() -> void: messer.an = ""; messer.k.visible = false
	var stuetz := func(s: String) -> Callable: var sg := 1.0 if s == "r" else -1.0; return func(_u: float) -> Transform3D: return Gang.griff(s, c + R * sg * (bb * .5 + .032) + U * ms.y * .72 - F * bt * lerpf(.20, .46, smoothstep(.78, .98, bb)), F * .9 + U * .25 - R * .1 * sg, R * -sg)          # Hand liegt aussen an der Kartonseite
	if quer:
		_s("greift_klappen", .42, func() -> void: hand("r", func(_u: float) -> Transform3D: return kh.call("r", N, -gx), .38, "offen", .05); hand("l", func(_u: float) -> Transform3D: return kh.call("l", L, -gx), .38, "offen", .05); nach(.10, func() -> void: messer.an = ""; messer.k.visible = false))
		_s("grosse_klappen", .90, func() -> void: blick_z = (func() -> Vector3: return paket.innen()); auf_.call(N, L, -gx, .9, 1.15, K.OFFEN); nach(.56, func() -> void: frei("", .35)), func(u: float) -> void: paket.klappe(0, seit_ * smoothstep(0.0, .90, u)); paket.klappe(1, seit_ * smoothstep(.06, .96, u)))
	else:          # erst die vordere, solange haelt die linke Hand den Karton an der Seite. Dann ueber die offene Kante hinweg die hintere
		var halt := {x = Transform3D.IDENTITY, ab = false}
		var hoch_ := func(_u: float) -> Transform3D:
			if not halt.ab:          # das Handgelenk bleibt ueber der Seitenklappe, die Finger zeigen nach unten an die Kante
				var x_: Transform3D = kh.call("l", L, -gx); var f_ := x_.basis.x; var sp_ := x_.origin + f_ * .10; var k_ := Basis(f_.cross(Vector3.UP).normalized(), -.62 * (1.0 - smoothstep(.25, .60, paket.w[L]))); halt.x = Transform3D(k_ * x_.basis, sp_ - k_ * f_ * .10); halt.ab = paket.w[L] > .55; return halt.x
			var h_: Transform3D = halt.x; h_.origin += (Vector3.UP * .20 + (paket.innen() - h_.origin).slide(Vector3.UP) * .45) * smoothstep(.55, 1.1, paket.w[L]); return h_          # losgelassen: die Hand geht nach oben weg, die Klappe faellt unter dem Arm durch
		_s("greift_klappen", .42, func() -> void: hand("r", func(_u: float) -> Transform3D: return kh.call("r", N, -gx), .38, "offen", .05); hand("l", stuetz.call("l"), .38, "offen", .06); nach(.10, weg_))
		_s("vordere_klappe", .62, func() -> void: blick_z = (func() -> Vector3: return paket.innen()); auf_.call(N, -1, -gx, .9, 1.25, 0.0); nach(.40, func() -> void: hand("r", stuetz.call("r"), .34, "offen", .06)), func(u: float) -> void: paket.klappe(N, weit_.call(N) * smoothstep(0.0, .96, u)))
		_s("grosse_klappen", .80, func() -> void: hand("l", hoch_, .28, "offen", .20); nach(.80, func() -> void: frei("l", .30)), func(u: float) -> void: paket.klappe(L, K.OFFEN * smoothstep(.36, .96, u)))
	var hr: int = ln if quer else rn; var hl: int = rn if quer else ln
	if quer:          # kleiner Karton: erst die Klappe vor ihm, die linke Hand haelt solange. Dann die hintere
		var halt2 := {x = Transform3D.IDENTITY, ab = false}
		var hinten_ := func(_u: float) -> Transform3D:
			if not halt2.ab: halt2.x = kh.call("l", hl, .16); halt2.ab = paket.w[hl] > .75
			return halt2.x
		_s("greift_innen", .38, func() -> void: _blick_karton(c, F, seit, ms.y, bt); hand("r", func(_u: float) -> Transform3D: return kh.call("r", hr, .16), .36, "offen", .16); hand("l", stuetz.call("l"), .36, "offen", .14))
		_s("kleine_klappen", .92, func() -> void: auf_.call(hr, -1, .16, .62, 1.1, 0.0); nach(.26, func() -> void: frei("r", .3)); nach(.30, func() -> void: hand("l", hinten_, .28, "offen", .16)); nach(.74, func() -> void: frei("l", .3)), func(u: float) -> void: paket.klappe(hr, weit_.call(hr) * smoothstep(0.0, .46, u)); paket.klappe(hl, weit_.call(hl) * smoothstep(.60, .98, u)))
	else:
		_s("greift_innen", .38, func() -> void: _blick_karton(c, F, seit, ms.y, bt); hand("r", func(_u: float) -> Transform3D: return kh.call("r", hr, .16), .36, "offen", .16); hand("l", func(_u: float) -> Transform3D: return kh.call("l", hl, .16), .36, "offen", .16))
		_s("kleine_klappen", .62, func() -> void: auf_.call(hr, hl, .16, .62, .75 if _gr() != "gross" and ms.z < .40 else .45, K.INNEN); nach(.34, func() -> void: frei("", .3)), func(u: float) -> void: paket.klappe(2, weit_.call(2) * smoothstep(0.0, .85, u)); paket.klappe(3, weit_.call(3) * smoothstep(.06, .95, u)))
	# Papier zur Seite: eine Hand nimmt den Bausch und laesst ihn neben der Bank fallen
	var weg := -R * minf(bb * .5 + .14, .40) - F * (bt * .5 + .06)
	_s("papier", .85, func() -> void:
		var p := paket.papier_ab()
		if quer: frei("r", .3)
		else: hand("r", stuetz.call("r"), .30, "offen", .06)
		if p == null: return
		var d := Ding.new(); d.k = p; d.x = p.global_transform; dinge.append(d); _zettel.append(d); var x0 := d.x.origin
		var hz := func(u: float) -> Transform3D: var e := smoothstep(.36, .92, u); var o: Vector3 = x0.lerp(c + weg + U * (ms.y + .10), e) + U * .10 * sin(PI * e); return Gang.griff("l", o + U * .025 - F * .02, F * .85 - U * .45 - R * .15 * e, -U + R * .25)
		hand("l", hz, .30, "umarmung", .05); d.rel.l = Transform3D.IDENTITY; nach(.31, func() -> void: d.rel.l = d.x.affine_inverse() * (haende.l as Hand).soll; nimm(d, "l"); klang("papier", d.x.origin)); nach(.80, func() -> void: d.an = ""; d.faellt = 0.0; d.v = -R * .55 - F * .25 + U * .3))
	# Beide Haende hinein, das Teil kommt heraus, ein Zettel rutscht mit und segelt weg
	# Er greift von oben hinein (Finger nach unten) und hebt es erst gerade hoch, dann zu sich: sonst gingen Teil und Unterarme durch die Wand vor ihm
	var rel0 := neu.rel.duplicate(); var rel1 := {}; for s: String in rel0: rel1[s] = _von_oben(liegt, rel0[s])
	var hub := maxf(ms.y + .02, .16); var vz := -clampf(.25 + (neu.hi.z - neu.lo.z) * .5, .33, .60) + vorn_flach; var vy := .25 + clampf((neu.hi.y - neu.lo.y) * .5 - .16, 0.0, .20); var gy := 0.0; var gu := 9.0; for s: String in neu.rel: var gh := (Q * (neu.rel[s] as Transform3D).origin).y - (neu.lo.y + neu.hi.y) * .5; gy += gh / neu.rel.size(); gu = minf(gu, gh)
	vy = minf(vy, minf(.52 + gy, maxf(.56 + gu - paket.masse.y, clampf((neu.hi.y - neu.lo.y) * lerpf(.45, .58, smoothstep(.45, .75, neu.hi.y - neu.lo.y)), .14, .45))))          # keine Hand unter dem Kartonrand, hohe Teile haelt er tiefer, dass er darueber hinwegsieht, aber die Haende nie tiefer als einen Meter ueber dem Boden, sonst steht er krumm. Flache Teile haelt er nah am Koerper, nur tiefe weit weg: sonst stuende er tief gebueckt da, mit dem Gesicht am Teil
	_s("hineingreifen", .54, func() -> void: neu.rel = rel1.duplicate(); _hand_an(neu, .50, "umarmung", .16))
	_s("herausnehmen", 1.10, func() -> void: trage(neu, _heraus(liegt, func() -> Transform3D: return _vor_sich(neu, vy, vz, 0.0 if not neu.eins else .05).translated(U * .08), hub), .12); _segelt(paket.innen() + U * .10, .30); _segelt(paket.innen() + U * .12 - R * .06, .62); blick_z = (func() -> Vector3: return neu.x.origin), func(u: float) -> void: for s: String in rel0: neu.rel[s] = (rel1[s] as Transform3D).interpolate_with(rel0[s], smoothstep(.40, .92, u)), func() -> void: neu.rel = rel0)
	_s("ansehen", .85, func() -> void:
		var x0 := neu.x; g.reich = .90
		trage(neu, func(u: float) -> Transform3D:
			var x := _vor_sich(neu, vy - .02, vz + .02, 0.0 if not neu.eins else .05).translated(U * .08);  var m := (neu.lo + neu.hi) * .5; var dr := Basis(U, (.34 - .14 * smoothstep(.45, .65, neu.hi.y - neu.lo.y)) * sin(PI * u)) * Basis(R, .26 * sin(PI * minf(u * 1.3, 1.0))); var mw := x * (Q.inverse() * m); x = Transform3D(dr * x.basis, mw + dr * (x.origin - mw)); x.origin += F * (.0 if neu.eins else .11 - .11 * smoothstep(.75, .95, neu.hi.x - neu.lo.x)) * sin(PI * u); return x0.interpolate_with(x, smoothstep(0.0, .4, u)), .1))
func _plan_schluss_paket() -> void: _s("schluss", .35)
## Griff im Karton: dieselbe Stelle am Teil, aber die Finger zeigen nach unten. x = Lage des Teils, h = Griff im Teil
func _von_oben(x: Transform3D, h: Transform3D) -> Transform3D:
	var w := x * h; var f := w.basis.x.normalized(); var ab := Vector3.DOWN; var wi := f.angle_to(ab) - .30; if wi <= 0.0 or f.cross(ab).length() < .01: return h
	w.basis = Basis(f.cross(ab).normalized(), wi) * w.basis; return x.affine_inverse() * w
## Aus dem Karton: zuerst senkrecht ueber den Rand, dann erst zu ihm
func _heraus(von: Transform3D, bis: Callable, hub: float) -> Callable:
	return func(u: float) -> Transform3D:
		var z: Transform3D = bis.call(); var e := smoothstep(.16, .92, u); var x := von.interpolate_with(z, e); x.origin.y = lerpf(von.origin.y + hub * smoothstep(0.0, .50, u), z.origin.y, smoothstep(.45, 1.0, u)); return x
## Schlichte Werkbank: Holzplatte, Stahlbeine, Ablage. x = Mitte der Vorderkante, -z nach hinten, h = Hoehe ueber dem Hallenboden
static func bank_netz(o: Node3D, x: Transform3D, h: float) -> void:
	var b := Node3D.new(); o.add_child(b); b.top_level = true; b.global_transform = x * Transform3D(Basis.IDENTITY, Vector3(0, BANK - h, 0)); var ho := StandardMaterial3D.new(); ho.albedo_color = Color("#8a6844"); ho.roughness = .72; var st := StandardMaterial3D.new(); st.albedo_color = Color("#2f3338"); st.metallic = .5; st.roughness = .5
	var teil := func(gr: Vector3, p: Vector3, m: Material) -> void: var q := BoxMesh.new(); q.size = gr; q.material = m; var i_ := MeshInstance3D.new(); i_.mesh = q; i_.position = p; b.add_child(i_)
	for k in 4: teil.call(Vector3(1.62, .042, .166), Vector3(0, h - .021 - .0006 * (k % 2), -.085 - .169 * k), ho)
	teil.call(Vector3(1.50, .06, .03), Vector3(0, h - .072, -.05), st); teil.call(Vector3(1.50, .06, .03), Vector3(0, h - .072, -.63), st); teil.call(Vector3(1.50, .022, .50), Vector3(0, .22, -.34), ho)
	for sx: float in [-1.0, 1.0]: for sz: float in [-.05, -.63]: teil.call(Vector3(.05, h - .05, .05), Vector3(sx * .74, (h - .05) * .5, sz), st)
func _messer_netz(k: Node3D) -> void:
	var teil := func(gr: Vector3, p: Vector3, c: Color, me := 0.0) -> void: var b := BoxMesh.new(); b.size = gr; var m := StandardMaterial3D.new(); m.albedo_color = c; m.metallic = me; m.roughness = .4; b.material = m; var q := MeshInstance3D.new(); q.mesh = b; q.position = p; k.add_child(q)
	teil.call(Vector3(.020, .012, .125), Vector3(0, 0, .02), Color("#d0a11c")); teil.call(Vector3(.012, .0045, .046), Vector3(0, 0, -.062), Color("#c9ccd0"), .9); teil.call(Vector3(.010, .006, .014), Vector3(0, .008, -.01), Color("#1b1b1c"))
## Messer in der Faust: Klinge zeigt aus der Hand nach vorn unten zum Band
func _messer_rel() -> Transform3D: return Transform3D(Basis(Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, -1, 0)).orthonormalized(), Vector3(0, -.012, -.004)).affine_inverse()
## Haende gehen an das Teil, das noch liegt
var _kp := {}
## Punkte des alten und des neuen Teils nahe am Kopf (hoechstens rund 300 je Teil, einmal gemerkt)
func _kopf_nah(o: Vector3) -> PackedVector3Array:
	var l := PackedVector3Array()
	for d: Ding in [neu, alt]:
		if d == null or not is_instance_valid(d.k) or not d.k.is_visible_in_tree(): continue
		if not _kp.has(d):
			var a_ := T.punkte(d.k); var w := PackedVector3Array()
			for i in range(0, a_.size(), maxi(1, a_.size() / 300)): w.append(a_[i])
			_kp[d] = w
		var oo: Vector3 = d.x.affine_inverse() * o
		for v: Vector3 in _kp[d]: if v.distance_squared_to(oo) < .09: l.append(d.x * v)
	return l
func _hand_an(d: Ding, w: float, f := "umarmung", hoch := .04) -> void:
	for s: String in haende: if not d.rel.has(s): frei(s, .4)
	for s: String in d.rel: hand(s, func(_u: float) -> Transform3D: return d.x * (d.rel[s] as Transform3D), w, f, hoch)
## Zweite Einstellung beim Auspacken: man sieht in den Karton. Langer Karton der Laenge nach, sonst schraeg von oben ueber die Bank
func _blick_karton(c: Vector3, F: Vector3, seit: Vector3, hoch: float, bt: float) -> void:
	var U := Vector3.UP
	if quer: einstellung(c + F * (.70 + bt * .5) + seit * .46 + U * (hoch + .74), c + F * (.64 + bt * .5) + seit * .40 + U * (hoch + .66), c + U * (hoch + .02) - F * .10, c + U * (hoch + .16) - F * .16, 40.0, 5.0)
	else: var k := clampf((hoch + bt) / .75, 1.0, 1.5); var hk := k * (1.0 + .45 * clampf((bt - .35) / .30, 0.0, 1.0)); einstellung(c - F * .05 + seit * .98 * k + U * (hoch + .59 * hk), c + F * .06 + seit * .90 * k + U * (hoch + .51 * hk), c + U * (hoch * .75) - F * .06, c + U * (hoch + .12) - F * .10, 40.0, 5.0)
func _segelt(p: Vector3, nach_s: float) -> void: nach(nach_s, func() -> void: var d := Ding.new(); d.k = K.blatt(int(p.x * 100.0) + _zettel.size() * 7 + 3, Vector2(.17, .13)); add_child(d.k); d.k.top_level = true; d.x = Transform3D(Basis(Vector3(1, .3, .2).normalized(), .5), p); d.k.global_transform = d.x; d.v = Vector3(Pb.basis.x.x * .25, .55, Pb.basis.x.z * .25) - Pb.basis.z * .5; d.faellt = 0.0; dinge.append(d); _zettel.append(d))

# ================================================================ ANBAUEN
## Ohne Auspacken: er kommt mit dem Teil in den Haenden
func _plan_tragen() -> void:
	var x := Pj * Transform3D(Basis.IDENTITY, Vector3(.10, 0, .78)); g.setze(Vector3(x.origin.x, _hoehe(x.origin), x.origin.z), Pj.basis.get_euler().y); neu.k.visible = true; neu.an = "beide"
	_s("traegt", .05, func() -> void:
		for s: String in neu.rel: var h: Hand = haende[s]; h.k = 1.0; h.k1 = 1.0; h.k0 = 1.0
		trage(neu, func(_u: float) -> Transform3D: return _vor_sich(neu, .36, -.40, 0.0 if not neu.eins else .08), .001))
func _plan_an() -> void:
	if not auf.get("neu", true): _plan_einstellen()
	elif auf.get("mini", false) and not _ist_rad(): _plan_mini()
	else: _plan_tragen(); _plan_anbauen()
func _plan_anbauen() -> void:
	var U := Vector3.UP; var R := Pj.basis.x; var gr := neu.hi - neu.lo; var ko := Pj.origin; var slot := str(auf.get("slot", "")); var rad := slot in T.RAD; var F := -a
	if rad and not fund.is_empty(): _plan_rad(); return
	# Ablageplaetze: klein auf dem Wagen, gross links neben ihm auf dem Boden
	var weit := not neu.eins          # mit beiden Haenden: weiter vorn ablegen, sonst kommt die linke nicht hin
	var lege_neu := _liegt(neu, Pj, Vector3(.35 if weit else .48, wagen_h, (-.36 if weit and steht else -.30 if weit else -.22 if steht else -.12) + wagen_z), -.45 if weit else -.75); var lege_alt := _liegt(neu, Pj, Vector3(.38 if weit else .50, wagen_h, (-.13 if weit and steht else -.05 if weit else -.08 if steht else .03) + wagen_z), -.70 if weit else -.95)          # schraeg hingelegt, so wie die Haende von selbst kommen, wenn er sich dorthin dreht
	if gross: lege_neu = _auf_tisch(neu, 1); lege_alt = _auf_tisch(neu, 0)
	var raus := sitz; raus.origin += a * minf(gr.z * .6 + .10, .30)
	var ueber := clampf(_hoch_alt() + .04, .06, .34) if gross else .06          # das neue Teil liegt hinter dem alten: es muss darueber hinweg, nicht hindurch
	var ruhig := _aufs_knie
	links = func(w := .45) -> void: hand("l", Callable() if steht else ruhig, w, "umarmung", .04)
	lege_n = lege_neu; X.schale(self, [[neu, lege_neu], [neu, lege_alt]]); var kerze := fam == "kerze" and stufe > 0; sitz_v = sitz; if kerze: sitz_v.origin += a * .016
	_geh("hingehen", Pj, func() -> void: blick_z = (func() -> Vector3: return B); _ganz(true))
	if tisch == null: g.spreiz = 1.0          # das vordere Knie aus dem Blick (links steht nur bei grossen Teilen ein Tisch)
	if not steht: _s("hinknien", .78, func() -> void: g.knie = 1.0; g.tief = rad_ * .5; var x0 := neu.x; trage(neu, func(u: float) -> Transform3D: return x0.interpolate_with(_vor_sich(neu, .30, -.40, .05), smoothstep(0.0, 1.0, u)), .1); if neu.eins: nach(.42, func() -> void: links.call(.50)))
	X.haken(self, "ansehen")
	_s("ablegen", .85, func() -> void:
		if stufe > 1 and not gross: _ablage(lege_alt.origin, lege_neu.origin)
		blick_z = Callable(); g.tief = 0.0
		trage(neu, bahn(neu.x, func() -> Transform3D: return lege_neu, .08 if not gross else .02), .1), Callable(), func() -> void: lass(neu, lege_neu); klang("ablegen", lege_neu.origin))
	_s("vorbeugen", .30, func() -> void: g.tief = rad_ if not steht else 0.0; blick_z = (func() -> Vector3: return B); nach(.10, _nah)) if stufe > 0 and fam in ["kerze", "vergaser", "auspuff", "strom", "motor", "folie"] else {}
	X.haken(self, "vor")
	if werk_art != "":
		_s("werkzeug", .55, func() -> void:
			g.tief = rad_ if not steht else 0.0; if not bolzen.is_empty(): bo = bolzen[0]; B = bo.p
			var wl := werkz.x; hand("r", func(_u: float) -> Transform3D: return wl * _werk_griff(), .46, "lenker", .05); links.call(), Callable(), func() -> void: nimm(werkz, "r"))
		_s("ansetzen", .60, func() -> void: blick_z = (func() -> Vector3: return B); nach(.46, func() -> void: _kn_vor = _knochen()); nach(.60, _nah); hand("r", func(u: float) -> Transform3D: return _werk_an(.05, .10 * (1.0 - smoothstep(.45, 1.0, u))) * _werk_griff(), .55, "lenker", .05))
		_reihe("loesen", 1.0)
		_s("werkzeug_weg", .55, func() -> void: bo = {}; B = B0; hand("r", func(_u: float) -> Transform3D: return _werk_liegt() * _werk_griff(), .48, "lenker", .05), Callable(), func() -> void: werkz.an = ""; werkz.von = werkz.x; werkz.ruhe = _werk_liegt(); werkz.faellt = 0.0)
		if stufe > 0: X.ab(self)
	else: _s("ansetzen", .40, func() -> void: blick_z = (func() -> Vector3: return B))
	# Altes Teil: anfassen, zwei kleine Rucke, dann kommt es
	_s("anfassen", .60, func() -> void:
		if steht: g.reich = minf(g.reich, .78)          # weit oben (Spiegel, Scheibe): frueher vorlehnen, sonst fehlen ihm beim Ruckeln ein paar Zentimeter
		if werk_art == "" or stufe > 0 and not bolzen.is_empty(): nach(.34, _nah)
		if stufe == 0: X.setze(self, false)
		alt.k.visible = true; if fund.is_empty(): alt.x = _innen(alt); alt.von = alt.x; alt.ruhe = sitz; alt.faellt = 0.0
		_hand_an(alt, .50); if alt.eins: links.call())
	var ruck := func(u: float) -> Transform3D: var x := sitz.interpolate_with(raus, smoothstep(.46, 1.0, u)); var w := sin(u * TAU * 2.4) * .045 * (1.0 - smoothstep(.40, .55, u)) * smoothstep(0.0, .1, u); x.origin += a * .006 * absf(sin(u * TAU * 2.4)) * (1.0 - smoothstep(.40, .55, u)); x.basis = Basis(a, w) * x.basis; return x
	_s("abziehen", .95 if werk_art != "" else 1.45, func() -> void:
		for n: Node3D in fund.get("knoten", []): n.visible = false
		if andere: andere.visible = true
		alt.k.visible = true; trage(alt, ruck, .06); nach(.40, func() -> void: klang("teil_los", B)))
	X.haken(self, "raus")
	_s("weglegen", 1.0, func() -> void:
		blick_z = Callable(); nach(.16, _ablage.bind(lege_alt.origin, lege_neu.origin)); nach(.30, func() -> void: g.tief = 0.0)          # erst das Teil zu sich holen, dann aufrichten: sonst sind seine Arme zu kurz
		trage(alt, bahn(alt.x, func() -> Transform3D: return lege_alt, .10 if not gross else .03), .08), Callable(), func() -> void: lass(alt, lege_alt); klang("ablegen", lege_alt.origin))
	X.haken(self, "zwischen")
	_s("neues_nehmen", .60, func() -> void:
		if fam == "vergaser": for d: Ding in weg_mit: d.k.visible = false
		blick_z = Callable(); if stufe > 1: _ablage(lege_alt.origin, lege_neu.origin)
		_hand_an(neu, .52); if neu.eins: links.call())
	_s("ansetzen_neu", 1.35 if werk_art != "" else 2.05, func() -> void:
		g.tief = rad_ if not steht else 0.0; blick_z = (func() -> Vector3: return B); var x0 := neu.x; trage(neu, func(u: float) -> Transform3D:
			var x := x0.interpolate_with(raus, smoothstep(0.0, .60, u)); x.origin += U * ueber * sin(PI * pow(smoothstep(0.0, .60, u), .75 if gross else 1.0)); if gross: x.origin += ((g.lage() as Transform3D).origin - x.origin).slide(U).normalized() * .08 * sin(PI * smoothstep(0.0, .45, u))          # beim Heben vom Tisch etwas zu sich her, sonst ist der hintere Arm zu kurz
			if u > .60: x = raus.interpolate_with(sitz_v, smoothstep(.60, .92, u)); x.basis = Basis(a, sin(u * 34.0) * .03 * (1.0 - smoothstep(.85, 1.0, u))) * x.basis
			return x, .08); nach(.30, func() -> void: _kn_vor = _knochen()); nach(.42, _nah); nach(1.2, func() -> void: klang("teil_einbau", B)), Callable(), Callable() if kerze else _sitzt)
	if kerze: X.von_hand(self)
	X.haken(self, "dran"); if stufe > 0: X.an(self)
	if werk_art != "":
		_s("werkzeug2", .50, func() -> void:
			B = B0; if stufe == 0: X.setze(self, true); for b: Dictionary in bolzen: b.o = .0045
			if not bolzen.is_empty(): bo = bolzen[0]; B = bo.p
			blick_z = (func() -> Vector3: return B); frei("", .3); var wl := _werk_liegt(); werkz.x = wl; hand("r", func(_u: float) -> Transform3D: return wl * _werk_griff(), .44, "lenker", .05); links.call(), Callable(), func() -> void: nimm(werkz, "r"))
		_s("ansetzen2", .55, func() -> void: hand("r", func(u: float) -> Transform3D: return _werk_an(.75, .10 * (1.0 - smoothstep(.45, 1.0, u))) * _werk_griff(), .50, "lenker", .05))
		_reihe("festziehen", -1.0)
		_s("werkzeug_weg2", .50, func() -> void: bo = {}; B = B0; hand("r", func(_u: float) -> Transform3D: return _werk_liegt() * _werk_griff(), .44, "lenker", .05), Callable(), func() -> void: werkz.an = ""; werkz.von = werkz.x; werkz.ruhe = _werk_liegt(); werkz.faellt = 0.0)
	X.haken(self, "nach"); X.probe(self)
	_s("fertig", 1.50 if stufe == 0 else 1.0, func() -> void: _zurueck(1.6 if stufe == 0 else 1.2); frei("", .5); g.knie = 0.0; g.tief = 0.0; blick_z = func() -> Vector3: return B)
## Kleinkram, der zu einem groesseren Teil dazugehoert: Schnitt, er kniet schon davor, setzt es an, zwei Zuege, naechstes. Unter 4 s
func _plan_mini() -> void:
	var U := Vector3.UP; var raus := sitz; raus.origin += a * minf((neu.hi - neu.lo).z * .6 + .10, .24); var vor := raus; vor.origin += a * .06 - U * .05; g.setze(Vector3(Pj.origin.x, _hoehe(Pj.origin), Pj.origin.z), Pj.basis.get_euler().y); links = func(w := .45) -> void: hand("l", Callable() if steht else _aufs_knie, w, "umarmung", .04)
	if not steht: g.knie = 1.0; g.kk = 1.0; g.tief = rad_
	neu.k.visible = true; neu.an = "beide"; alt.k.visible = false; if fund.is_empty(): alt.k.visible = false
	for b: Dictionary in bolzen: b.o = .0045; b.d.k.visible = false
	_s("ansetzen_neu", 1.15, func() -> void:
		for n: Node3D in fund.get("knoten", []): n.visible = false
		if andere: andere.visible = true
		blick_z = (func() -> Vector3: return B); for s: String in neu.rel: var h: Hand = haende[s]; h.k = 1.0; h.k1 = 1.0; h.k0 = 1.0
		neu.an = ""; trage(neu, func(u: float) -> Transform3D: return vor.interpolate_with(raus, smoothstep(0.0, .40, u)) if u < .40 else raus.interpolate_with(sitz, smoothstep(.40, .86, u)), .05); neu.an = "beide"; if neu.eins: links.call()
		for k in 6: g.bild(1.0 / 14.0)
		_kn_vor = _knochen(); _nah(true); nach(.95, func() -> void: klang("teil_einbau", B)), Callable(), _sitzt)
	if werk_art == "": X.klaps(self, "klaps", func() -> Vector3: return B, 2); _s("fertig", .30, func() -> void: frei("", .3)); return
	_s("ansetzen2", .50, func() -> void:
		if not bolzen.is_empty(): bo = bolzen[0]; B = bo.p; for b: Dictionary in bolzen: b.d.k.visible = true; b.d.x = X.lage(self, b)
		frei("", .2); nimm(werkz, "r"); hand("r", func(u: float) -> Transform3D: return _werk_an(.75, .10 * (1.0 - smoothstep(.45, 1.0, u))) * _werk_griff(), .40, "lenker", .03); links.call())
	_schrauben("festziehen", 2, .52, -1.0)
	_s("fertig", .35, func() -> void: X.setze(self, true); frei("", .3))
func _hoch_alt() -> float:
	var lo := INF; var hi := -INF; for v in T.punkte(alt.k): var w := (Basis(Vector3.BACK, roll) * (Q * v)).y; lo = minf(lo, w); hi = maxf(hi, w)
	return hi - lo if hi > lo else 0.0
# ================================================================ RAD WECHSELN, wie man es wirklich macht
## Das neue Rad kommt zuerst links neben ihm in den Radstaender. Dann kniet er sich hin, loest die Achse, zieht das alte Rad nach vorn (Hinterrad: nach hinten) aus dem Moped und rollt es weg.
## SCHNITT: das alte steht jetzt im Staender, er hat das neue in den Haenden und schiebt es hinein. Zwei Raeder sind so nie am selben Fleck, und keins geht durch ihn hindurch
var rollt := -1.0          ## -1: das Rad rollt nach links (von ihm aus), 1: nach rechts
const RAD_SCHRAEG := PI / 2 + .38          ## es steht etwas von ihm weg gedreht, so streift sein Arm es nicht
func _ist_rad() -> bool: return str(auf.get("slot", "")) in T.RAD and not fund.is_empty() and str(auf.get("mittel", "")) == ""
func _rad_platz() -> Transform3D:          ## aufrecht im Staender, die Achse quer zu ihm, wenn er kniet
	var st := tisch.global_transform; var b := Pj.basis * Basis(Vector3.UP, RAD_SCHRAEG); return Transform3D(b * Q, st.origin + Vector3.UP * ((neu.hi.y - neu.lo.y) * .5 + .004) - b * ((neu.lo + neu.hi) * .5))
func _radstaender() -> void:          ## zwei Buegel und eine Schiene am Boden
	var zz := .20; var p := Pj * Vector3(-.45, 0, zz)
	while zz > .05 and Vector2(p.x - M.origin.x, p.z - M.origin.z).length() > BUEHNE - .05: zz -= .02; p = Pj * Vector3(-.45, 0, zz)          # ganz auf der Buehne
	p.y = _hoehe(p); tisch = Node3D.new(); add_child(tisch); tisch.top_level = true; tisch.global_transform = Transform3D(Pj.basis * Basis(Vector3.UP, RAD_SCHRAEG), p)
	var me := StandardMaterial3D.new(); me.albedo_color = Color("#9a9ea3"); me.metallic = .9; me.roughness = .38; var hb := (neu.hi.z - neu.lo.z) * .5 + .014
	for s: float in [-1.0, 1.0]:
		for q: Array in [[Vector3(.24, .012, .012), Vector3(0, .24, s * hb)], [Vector3(.012, .24, .012), Vector3(-.115, .12, s * hb)], [Vector3(.012, .24, .012), Vector3(.115, .12, s * hb)], [Vector3(.36, .010, .022), Vector3(0, .005, s * hb)], [Vector3(.022, .010, hb * 2.0 + .10), Vector3(s * .17, .005, 0)]]: var bm := BoxMesh.new(); bm.size = q[0]; bm.material = me; var mi := MeshInstance3D.new(); mi.mesh = bm; mi.position = q[1]; tisch.add_child(mi)
func _plan_rad() -> void:
	var U := Vector3.UP; var R := Pj.basis.x; var ra := (neu.hi.y - neu.lo.y) * .5; var platz := _rad_platz(); var hin := R * rollt; var frei_ := ra + .05
	var raus := sitz; raus.origin += hin * frei_ + U * .008
	var werk := func(n: String, d1: float, d2: float, richtung: float, sek: float) -> void:
		_s("werkzeug" + n, d1, func() -> void:
			g.tief = .45; if not bolzen.is_empty(): bo = bolzen[0]; if richtung < 0.0: bo.o = .0045
			if stufe == 0: X.setze(self, true)
			frei("", .3); var wl := _werk_liegt(); werkz.x = wl; hand("r", func(_u: float) -> Transform3D: return wl * _werk_griff(), d1 * .85, "lenker", .05); hand("l", _aufs_knie, .45, "umarmung", .04), Callable(), func() -> void: nimm(werkz, "r"))
		_s("ansetzen" + n, d2, func() -> void: blick_z = (func() -> Vector3: return B); nach(d2, _nah); hand("r", func(u: float) -> Transform3D: return _werk_an(.05 if richtung > 0.0 else .75, .10 * (1.0 - smoothstep(.45, 1.0, u))) * _werk_griff(), d2 * .92, "lenker", .05))
		_schrauben("loesen" if richtung > 0.0 else "festziehen", 3 if stufe == 0 else 2, sek, richtung)
		_s("werkzeug_weg" + n, .50, func() -> void: bo = {}; hand("r", func(_u: float) -> Transform3D: return _werk_liegt() * _werk_griff(), .44, "lenker", .05), Callable(), func() -> void: werkz.an = ""; werkz.von = werkz.x; werkz.ruhe = _werk_liegt(); werkz.faellt = 0.0)
	links = func(w := .45) -> void: hand("l", _aufs_knie, w, "umarmung", .04); X.schale(self, [])
	_geh("hingehen", Pj * Transform3D(Basis(U, RAD_SCHRAEG), Vector3.ZERO), func() -> void: blick_z = (func() -> Vector3: return platz.origin); _ganz(true); _einst.zu += U * .20; _einst.zu2 += U * .12)          # er steht hier laenger: Kopf im Bild
	# erst mit geradem Ruecken vor die Beine herunter, dann beugt er sich darueber: so geht das Rad nie an seinem Gesicht vorbei
	var tiefer := platz; tiefer.origin += U * .36
	_s("absenken", .42, func() -> void: trage(neu, bahn(neu.x, func() -> Transform3D: return tiefer), .1))
	_s("abstellen", .62, func() -> void: g.hocke = .45; trage(neu, func(u: float) -> Transform3D: return tiefer.interpolate_with(platz, smoothstep(0.0, .95, u)), .05), Callable(), func() -> void: lass(neu, platz, .45); g.hocke = 0.0; klang("ablegen", platz.origin))
	_geh("zum_rad", Pj, func() -> void: blick_z = (func() -> Vector3: return B))
	g.spreiz = 1.0
	_s("hinknien", .78, func() -> void: g.knie = 1.0; g.tief = rad_ * .5; nach(.42, func() -> void: hand("l", _aufs_knie, .50, "umarmung", .04)))
	werk.call("", .55, .58, 1.0, .60); if stufe > 0: X.ab(self)
	_s("anfassen", .60, func() -> void:
		if stufe == 0: X.setze(self, false)
		_rad_sicht(hin, false); g.tief = .35; blick_z = (func() -> Vector3: return alt.x.origin + U * .1); _hand_an(alt, .52))
	_s("abziehen", .95, func() -> void:
		for n: Node3D in fund.knoten: n.visible = false
		alt.k.visible = true; trage(alt, func(u: float) -> Transform3D:
			var x := sitz.interpolate_with(raus, smoothstep(.34, 1.0, u)); x.basis = Basis(U, sin(u * TAU * 2.4) * .030 * (1.0 - smoothstep(.30, .45, u))) * x.basis; return x, .06); nach(.32, func() -> void: klang("teil_los", B)))
	# wegrollen: er schiebt an, laesst los, es laeuft allein weiter
	_s("wegrollen", .75, func() -> void:
		var v := "l" if rollt < 0.0 else "r"; alt.rel.erase(v); var x0: Transform3D = haende[v].soll; x0.origin += a * .24 + U * .06; hand(v, fest(x0), .24, "offen", 0.0)          # die vordere Hand geht sofort aus dem Weg, die hintere schiebt an
		trage(alt, func(u: float) -> Transform3D: var w := .50 * pow(u, 1.7); return Transform3D(Basis(a, -rollt * w / ra) * raus.basis, raus.origin + hin * w - U * .008 * smoothstep(0.0, .15, u)), .05)
		for s: String in alt.rel: var h: Hand = haende[s]; var mit := h.ziel; h.ziel = func(u: float) -> Transform3D: return mit.call(minf(u, .28))          # er begleitet es nur das erste Stueck, sonst wirft er sich hinterher
		nach(.21, func() -> void:
			for s: String in alt.rel: var h: Hand = haende[s]; h.ziel = fest(h.soll); h.f = "offen"
			alt.rel = {}))          # die Haende bleiben offen in der Luft, das Rad laeuft allein weiter
	_s("einsetzen", 1.35, func() -> void:
		alt.an = ""; alt.faellt = -1.0; alt.x = platz; neu.an = ""; neu.x = raus; trage(neu, func(u: float) -> Transform3D:
			var x := raus.interpolate_with(sitz, smoothstep(.06, .80, u)); x.basis = Basis(U, sin(u * 30.0) * .022 * smoothstep(.45, .7, u) * (1.0 - smoothstep(.85, 1.0, u))) * x.basis; return x, .05)
		blick_z = (func() -> Vector3: return neu.x.origin + U * .1); for k in 7: g.bild(1.0 / 14.0)
		_rad_sicht(hin, true); nach(1.02, func() -> void: klang("teil_einbau", B)), Callable(), _sitzt)
	if stufe > 0: X.an(self)
	werk.call("2", .50, .55, -1.0, .50); X.probe(self)
	_s("fertig", 1.50 if stufe == 0 else 1.0, func() -> void: _zurueck(1.6 if stufe == 0 else 1.2); frei("", .5); g.knie = 0.0; g.tief = 0.0; blick_z = func() -> Vector3: return B)
## Rad, beide Haende und Gesicht im Bild. Vor dem Schnitt weiter weg (man sieht, wohin es rollt), danach naeher und von einem anderen Platz
func _rad_sicht(hin: Vector3, nah: bool) -> void:
	var U := Vector3.UP; var m := B + hin * (.26 if not nah else .16) + U * .22 + a * .12; var ku := _kugeln(false, false) if not nah else _kugeln(false, false).slice(7) + _knochen(); var kopf := Pj * Vector3(rollt * .1, 1.0, -.25)
	var zl: Array = [[B + hin * .10, 1.0], [B + hin * .55 + U * .12, .8], [B - hin * .22 + U * .12, .8], [kopf, .6]]; var j := _suche(m, zl, ku, 1.9 if not nah else 1.5, [.12, .28, .48], [2.5, 2.2, 1.95, 1.7, 1.45, 1.2, .95, .7], 1.9 if not nah else 1.5, Vector3.ZERO, rollt, []); j.l = (j.l as Array).filter(func(v: Vector3) -> bool: return v.x == rollt); _suche_weiter(j, 0); _guete = j.best; var best: Vector3 = j.aus
	var ab := 2.0 if not nah else 1.55; einstellung(m + best * (ab + .10), m + best * ab, m, m - U * .02, 38.0, 4.0)
## Nur nachstellen, nichts tauschen: kurz loesen, ausrichten, festziehen
func _plan_einstellen() -> void:
	neu.k.visible = false; alt.k.visible = false; if werk_art == "": werk_art = "schrauber"; wagen.queue_free(); _wagen_bauen()
	var x := Pj * Transform3D(Basis.IDENTITY, Vector3(.10, 0, .70)); g.setze(Vector3(x.origin.x, _hoehe(x.origin), x.origin.z), Pj.basis.get_euler().y); var R := Pj.basis.x; var U := Vector3.UP
	var ruhig := _aufs_knie
	_geh("hingehen", Pj, func() -> void: blick_z = (func() -> Vector3: return B); _ganz(true))
	if not steht: _s("hinknien", .75, func() -> void: g.knie = 1.0; g.tief = rad_)
	_s("werkzeug", .55, func() -> void: var wl := werkz.x; hand("r", func(_u: float) -> Transform3D: return wl * _werk_griff(), .46, "lenker", .05); hand("l", Callable() if steht else ruhig, .5, "umarmung", .04), Callable(), func() -> void: nimm(werkz, "r"))
	_s("ansetzen", .60, func() -> void: nach(.60, _nah); hand("r", func(u: float) -> Transform3D: return _werk_an(.05, .10 * (1.0 - smoothstep(.45, 1.0, u))) * _werk_griff(), .55, "lenker", .05))
	_schrauben("loesen", 2, .60, 1.0); _schrauben("festziehen", 3, .52, -1.0)
	_s("werkzeug_weg", .50, func() -> void: hand("r", func(_u: float) -> Transform3D: return _werk_liegt() * _werk_griff(), .44, "lenker", .05), Callable(), func() -> void: werkz.an = ""; werkz.von = werkz.x; werkz.ruhe = _werk_liegt(); werkz.faellt = 0.0)
	_s("fertig", 1.35, func() -> void: _zurueck(1.5); frei("", .5); g.knie = 0.0; g.tief = 0.0)
## Gehoert das Teil sichtbar ans Moped, ist es ab jetzt das echte. Sitzt es innen (Kolben, Kerze, Belaege), verschwindet es dort: die Hand laesst los, es rutscht hinein
func _sitzt() -> void:
	lass(neu, sitz); neu.x = sitz; neu.faellt = -1.0; for d: Ding in weg_mit: d.k.visible = false
	if anders: return
	if fund.is_empty(): neu.von = sitz; neu.ruhe = _innen(neu); neu.faellt = 0.0; nach(.20, func() -> void: neu.k.visible = false)
	else:
		neu.k.visible = false; for n: Node3D in fund.knoten: n.visible = true
		if andere: andere.visible = false
func _innen(d: Ding) -> Transform3D: return Transform3D(sitz.basis, sitz.origin - a * (d.hi.z - d.lo.z + .05))
## Zuege mit dem Werkzeug: richtung 1 = loesen (gegen die Uhr), -1 = fest. Ziehen langsam mit Kraft, zurueck schnell
func _reihe(n: String, richtung: float) -> void:
	if bolzen.is_empty(): _schrauben(n, 3, .60 if richtung > 0.0 else .52, richtung); return
	for k in bolzen.size():
		var b: Dictionary = bolzen[k]
		if k > 0: _s("umsetzen", .36, func() -> void: B = b.p; bo = b; hand("r", func(u: float) -> Transform3D: return _werk_an(.05 if richtung > 0.0 else .75, float(b.o) + .030 * (1.0 - smoothstep(.55, 1.0, u))) * _werk_griff(), .34, "lenker", .02))
		_schrauben(n, 2 if k == 0 or bolzen.size() < 3 else 1, .56 if richtung > 0.0 else .50, richtung)
func _schrauben(n: String, zuege: int, sek: float, richtung: float) -> void:
	var dreh := werk_art in ["schrauber", "zange"]; var von := .05 if richtung > 0.0 else .75; var weit := .70 if not dreh else 1.15
	for k in zuege:
		var rest := 1.0 - k * .12; var ab := werk_art == "schluessel"
		var letzter := k == zuege - 1; _s(n, sek * rest, func() -> void:
			if not bo.is_empty(): bo.w0 = bo.w; bo.o0 = bo.o
			nach(sek * rest * .62, func() -> void: klang("ratsche_kurz" if not dreh else "schrauber", B)); hand("r", func(u: float) -> Transform3D:
				var zug := smoothstep(0.0, .62, u) - smoothstep(.62, 1.0, u); var x := _werk_an(von + richtung * weit * zug, float(bo.get("o", 0.0)) + (.016 * sin(PI * smoothstep(.62, 1.0, u)) if ab else 0.0)); return x * _werk_griff(), .05, "lenker", 0.0), func(u: float) -> void:
				g.stemm = .05 * sin(PI * minf(u / .62, 1.0)); if bo.is_empty(): return
				var e := smoothstep(0.0, .62, u); X.dreh(self, bo, float(bo.w0) + richtung * weit * e, float(bo.o0) + .0026 * e if richtung > 0.0 else lerpf(bo.o0, 0.0 if letzter else float(bo.o0) * .4, e)))

# ================================================================ Kartons in der Garage
## Stehen rechts und links hinten neben der Buehne auf dem Boden
static func pakete(raum_: Node3D, liste: Array) -> void:
	for n in raum_.get_tree().get_nodes_in_group("garage_pakete") if raum_.is_inside_tree() else []: if n.get_parent() == raum_: n.queue_free()
	var h: Node3D = raum_.get("_halter"); if h == null: return
	var pl := [[Vector3(-1.20, 0, .86), .55], [Vector3(1.22, 0, .80), -.4], [Vector3(-1.05, 0, -.96), 2.3], [Vector3(1.16, 0, -.88), -2.5]]
	for k in mini(liste.size(), 4): var p := K.new(); p.add_to_group("garage_pakete"); raum_.add_child(p); p.baue(karton(liste[k])); p.global_transform = h.global_transform * Transform3D(Basis(Vector3.UP, pl[k][1]), pl[k][0])
