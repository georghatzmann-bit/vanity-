extends Node
## Wetten um Spielgeld: An festen Plaetzen warten erfundene Fahrer. Ampelrennen, Wheelie-Laenge, Topspeed, Donut-Zeit.
##   orte() -> [{id, art (rennen|wheelie|tempo|donut), name, wer, wo, ort: Vector2, text, ziel_text, einsaetze: [3], quote, offen (heute noch moeglich), grund, rekord}]
##   start(id, stufe 0..2) -> bool · abbrechen() (jederzeit, der Einsatz bleibt bei dir) · laeuft: bool · stand: Dictionary (fuer die Anzeige) · meldung
## Am Platz: Zone "wette". Tasten 1/2/3 waehlen den Einsatz, [F] startet. Jeder Fahrer laesst sich am Tag einmal schlagen (und nimmt dir hoechstens dreimal Geld ab).
## Der Gegner faehrt wirklich: gleiche Moped- und Fahrermodelle, Fahrplan aus der echten Leistungsrechnung (dyno.gd), entlang der echten Strassenkurve.
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const PLAETZE := {
	ampel = {art = "rennen", name = "Ampelrennen", wer = "Vollgas-Vroni", wo = "Pforzheimer Straße", von = Vector2(-803, 354), nach = Vector2(-1080, -60), laenge = 400.0, farbe = "#ff4d3a", text = ["Mein Rücklicht siehst du gleich von hinten.", "Einmal bis zum Ende. Wer zuerst da ist."]},
	ampel2 = {art = "rennen", name = "Ampelrennen", wer = "Getunter Günni", wo = "Leonberger Straße", von = Vector2(220, 1019), nach = Vector2(553, 860), laenge = 300.0, farbe = "#ffb02e", text = ["Kurze Strecke. Dauert nicht lang.", "Ausreden zählen nachher nicht."]},
	wheelie = {art = "wheelie", name = "Wheelie-Wette", wer = "Hinterrad-Hannes", wo = "Jakob-Hornung-Straße", von = Vector2(-76, -73), nach = Vector2(44, -426), laenge = 360.0, farbe = "#6fd6ff", text = ["Vorderrad hoch, sonst zählt es nicht.", "Schaffst du eh nicht."]},
	tempo = {art = "tempo", name = "Topspeed-Wette", wer = "Tacho-Tina", wo = "Pforzheimer Straße", von = Vector2(-1050, -10), nach = Vector2(-1276, -385), laenge = 430.0, farbe = "#ffd34d", text = ["Mein Messgerät lügt nicht. Dein Tacho schon.", "Zeig mal, was die Kiste kann, bevor der Wald anfängt."]},
	donut = {art = "donut", name = "Donut-Wette", wer = "Kreisel-Karle", wo = "Lidl-Parkplatz", von = Vector2(-211, 334), nach = Vector2(-211, 334), laenge = 0.0, farbe = "#ff7ad1", text = ["Hier passt es. Ist ja nix los.", "Einmal rum kann jeder."]}}
const GEWONNEN := ["Das zählt nicht, ich hatte Gegenwind!", "Okay. Okay! Morgen will ich Revanche.", "Wer hat dir denn DAS Moped gebaut?", "Hier, nimm."]
const VERLOREN := ["Danke fürs Mittagessen!", "Das üben wir noch mal, gell?", "Schönes Moped. Zum Anschauen.", "Vielleicht nächstes Mal."]
const EINSATZ := [1.0, 3.2, 5.4]                 ## Minutenloehne
const NAH := 7.0

var j: Node
var laeuft := false
var meldung := ""
var stand: Dictionary = {}
var _r := {}                                    ## laufende Wette
var _wahl := 1
var _g := {}                                    ## Platz-id -> {n: Moped, st, cfg, wo, yaw}
var _pfad := {}; var _zone := ""; var _t := 0.0; var _hud := 0.0
var _licht: Node3D; var _lampen: Array[StandardMaterial3D] = []; var _marke: Node3D
var _tr := [false, false, false]

func fach() -> Dictionary: return j.fach("wetten", {tag = 0, sieg = {}, nieder = {}, rekord = {}, plus = 0, minus = 0})
func _heute() -> Dictionary:
	var f := fach()
	if int(f.tag) != j.tag: f.tag = j.tag; f.sieg = {}; f.nieder = {}
	return f
func neu_laden() -> void:
	_raeumen(); for k: String in _g.keys(): _gegner_weg(k)
func neuer_tag(_a: float) -> void: if not laeuft: for k: String in _g.keys(): _gegner_weg(k)

func _recht() -> Dictionary:
	if not ResourceLoader.exists("res://scripts/law/zulassung.gd") or not Game.state.has("bikes"): return {einsatz = 1.0}
	var z: GDScript = load("res://scripts/law/zulassung.gd"); return z.vorteile(str(Game.state.current)) if z and z.can_instantiate() and z.has_method("vorteile") else {einsatz = 1.0}
func einsaetze(id := "") -> Array:
	var x := W.rate(j.level) * float(_recht().get("einsatz", 1.0)) * (1.15 if id == "ampel" else 1.0); return EINSATZ.map(func(e: float): return W.rund(e * x))
func quote(id: String) -> float: return 2.2 if PLAETZE[id].art == "rennen" else 2.0
func _zufall(id: String, x := 0) -> RandomNumberGenerator: var r := RandomNumberGenerator.new(); r.seed = hash("%s/%d/%d" % [id, j.tag, x]); return r

## Was zu schaffen ist: Meter, km/h oder Sekunden. Haengt am Ruf und am eigenen Moped, bleibt immer machbar.
var _zc := {}                              ## Leistungsrechnung kostet ein paar ms: je Tag, Ruf und Umbau nur einmal
func ziel(id: String) -> float:
	var k := "%s/%d/%d/%d" % [id, j.tag, j.level, hash(Game.config().get("parts", {}))]
	if not _zc.has(k):
		if _zc.size() > 40: _zc.clear()
		_zc[k] = _ziel(id)
	return _zc[k]
func _ziel(id: String) -> float:
	var r := _zufall(id); var c := Game.config()
	match str(PLAETZE[id].art):
		"wheelie": return roundf([10.0, 15.0, 22.0, 32.0, 45.0][j.level - 1] * r.randf_range(.85, 1.15) * lerpf(.75, 1.2, clampf(float(Dyno.stats(c).get("wheelie_n", Dyno.stats(c).get("wheelie", .5))), 0, 1)))
		"tempo": return maxf(35.0, floorf(_vmax_auf(c, PLAETZE[id].laenge) * r.randf_range(.88, .93)))
		"donut": return roundf((3.0 + j.level * .8) * r.randf_range(.9, 1.15) * 2.0) / 2.0
	return 0.0
func _ziel_text(id: String) -> String:
	match str(PLAETZE[id].art):
		"wheelie": return "Fahr %d m am Stück auf dem Hinterrad." % ziel(id)
		"tempo": return "Schaff %d km/h, bevor die Gerade endet." % ziel(id)
		"donut": return "Dreh zusammen %s Sekunden Donuts in einer halben Minute." % W.komma(ziel(id))
	return "%d Meter, stehender Start. Wer zuerst im Ziel ist, gewinnt." % PLAETZE[id].laenge

func pfad(id: String) -> PackedVector2Array:
	if not _pfad.has(id): var q: Dictionary = PLAETZE[id]; _pfad[id] = Strecke.gerade(q.von, q.nach, q.laenge + 90.0, 2.0) if q.laenge > 0.0 else PackedVector2Array([q.von, q.von + Vector2(2, 0)])
	return _pfad[id]
func _richtung(id: String, i := 0) -> Vector2: var p := pfad(id); i = clampi(i, 0, p.size() - 2); return (p[mini(i + 3, p.size() - 1)] - p[i]).normalized()
## Wartender steht rechts neben der Fahrbahn
var _wp := {}
func warteplatz(id: String) -> Vector2:
	if not _wp.has(id): _wp[id] = _warteplatz(id)
	return _wp[id]
func _warteplatz(id: String) -> Vector2:
	var p := pfad(id); if PLAETZE[id].art == "donut": return p[0] + Vector2(9, 3)
	var d := _richtung(id); var s := Strecke.naechste(p[0], 30.0); var b := 6.0; if not s.is_empty(): b = float(Geo.map.roads[s.road].get("w", 6.0))
	return p[0] - d * 5.0 + Vector2(-d.y, d.x) * (b * .5 + 1.5)

func orte() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	for id: String in PLAETZE:
		var q: Dictionary = PLAETZE[id]; var g := _grund(id)
		o.append({id = id, art = q.art, name = q.name, wer = q.wer, wo = q.wo, ort = warteplatz(id), farbe = Color(str(q.farbe)), text = q.text[_zufall(id).randi() % q.text.size()], ziel_text = _ziel_text(id), einsaetze = einsaetze(id), quote = quote(id), offen = g == "", grund = g, rekord = float(fach().rekord.get(id, 0.0))})
	return o
func _grund(id: String) -> String:
	var f := _heute(); if f.sieg.get(id, false): return "%s hat heute genug verloren. Morgen gibt es Revanche." % PLAETZE[id].wer
	if int(f.nieder.get(id, 0)) >= 3: return "%s will dir heute nicht noch mehr Geld abnehmen. Komm morgen wieder." % PLAETZE[id].wer
	if str(PLAETZE[id].art) == "wheelie" and (load("res://scripts/bike/fahrzeug.gd") as GDScript).ist_auto(Game.player): return "Mit dem Auto? Komm wieder, wenn du ein Moped dabei hast."
	if str(PLAETZE[id].art) == "wheelie" and Dyno.wh_kraft(Game.config()) < Dyno.HAELT: return "Dein Moped hält noch keinen Wheelie. Es braucht mehr Kraft, am meisten bringt ein größerer Zylinder."
	return ""

func _nein(t: String) -> bool: meldung = t; Events.toast.emit("Geht nicht", t, "warn"); return false
func start(id: String, stufe := 1) -> bool:
	if not PLAETZE.has(id) or laeuft: return false
	if not j.z().lauf.is_empty(): return _nein("Bring erst deinen Auftrag zu Ende.")
	if j._fremd: return _nein("Mach erst deine Mission fertig.")
	var g := _grund(id); if g != "": return _nein(g)
	var e: int = einsaetze(id)[clampi(stufe, 0, 2)]; if int(Game.state.money) < e: return _nein("Für diesen Einsatz fehlen dir %s." % W.geld(e - int(Game.state.money)))
	if Game.fuss and not Game.fuss.mit_moped(): return false          # steht es in der Naehe, sitzt er gleich drauf
	var q: Dictionary = PLAETZE[id]; laeuft = true; _r = {id = id, art = q.art, einsatz = e, phase = "linie", t = 0.0, ziel = ziel(id), wert = 0.0, best = 0.0, i = 0, still = 0.0, wh = 0.0}; _marke_weg()
	if q.art == "rennen": _plan_bauen(id); _ampel_bauen(id)
	else: _r.phase = "bereit"
	_marke_setzen(id); _melde_hud(); Events.mission_started.emit(_daten()); Events.say.emit(q.wer, "Einsatz %s. Abgemacht!" % W.geld(e), 3.0); _aus_zone(); j.melden(); return true
func abbrechen() -> void:
	if not laeuft: return
	var id: String = _r.id; _schluss(false, "Dein Einsatz bleibt bei dir.", false, true); _ampel_weg()
	if _g.has(id) and not _g[id].get("aus", false): _g[id].st.engine_on = false; if _g[id].has("m") and is_instance_valid(_g[id].m): _g[id].m.visible = true

# ------------------------------------------------------------------ Rechnung: so schnell waere dieses Moped wirklich
static func _kraft(p: Dictionary) -> PackedFloat32Array:                       ## Zugkraft minus Widerstand je 0,5 m/s
	var o := PackedFloat32Array(); var m := float(p.masse) + 75.0
	if p.antrieb == "vario":                                                      # Roller: ein Riemen statt Gänge
		for k in 160: var v := k * .5; o.append((minf(Dyno.Vario.lage(p, v).z, m * 9.81 * .60) - Dyno.resist(p, v, m)) / (m * 1.06))
		return o
	for k in 160:
		var v := k * .5; var f := 0.0
		for g in p.gaenge:
			var i := float(g) * float(p.end); var n := maxf(v / float(p.rad_h) * i * 9.5492966, minf(3200.0, float(p.n_max) * .5)); if n > float(p.n_max): continue
			f = maxf(f, Dyno.force(p, Dyno.Motor.full(p, n), i))
		o.append((minf(f, m * 9.81 * .60) - Dyno.resist(p, v, m)) / (m * 1.06))
	return o
static func fahrplan(c: Dictionary, laenge: float) -> PackedFloat32Array:   ## Weg in m alle 0,1 s
	var a := _kraft(Dyno.Motor.params(c)); var o := PackedFloat32Array([0.0]); var s := 0.0; var v := 0.0
	while s < laenge + 80.0 and o.size() < 1200:
		for k in 5: var i := clampf(v * 2.0, 0.0, 158.0); v = maxf(0.0, v + lerpf(a[int(i)], a[int(i) + 1], i - int(i)) * .02 * .93); s += v * .02
		o.append(s); if v < .2 and o.size() > 60: break
	return o
static func _zeit(plan: PackedFloat32Array, s: float) -> float:
	for i in range(1, plan.size()): if plan[i] >= s: return (i - 1 + (s - plan[i - 1]) / maxf(.001, plan[i] - plan[i - 1])) * .1
	return plan.size() * .1
static func _vmax_auf(c: Dictionary, laenge: float) -> float:
	var pl := fahrplan(c, laenge); var i := mini(int(_zeit(pl, laenge) * 10.0), pl.size() - 1); return (pl[i] - pl[i - 1]) * 36.0

func _plan_bauen(id: String) -> void:
	var L: float = PLAETZE[id].laenge; var pl := fahrplan(Game.config(), L); var t := _zeit(pl, L); var r := _zufall(id, int(_heute().nieder.get(id, 0)))
	_r.plan = pl; _r.t_ideal = t; _r.faktor = lerpf(1.22, 1.14, (j.level - 1) / 4.0) + r.randf_range(-.03, .04); _r.reaktion = r.randf_range(.18, .42); _r.t_gegner = t * _r.faktor + _r.reaktion
func _weg_gegner(t: float) -> float:
	var x := maxf(0.0, t - float(_r.reaktion)) / float(_r.faktor) * 10.0; var pl: PackedFloat32Array = _r.plan; var i := int(x); if i >= pl.size() - 1: return pl[-1]
	return lerpf(pl[i], pl[i + 1], x - i)

# ------------------------------------------------------------------ Takt
func takt(dt: float, p: Node3D) -> void:
	var hier: Vector2 = j.ort2(p); _t -= dt
	if _t <= 0.0:
		_t = .4
		for id: String in PLAETZE:
			var e := hier.distance_to(PLAETZE[id].von)
			if e < 420.0 and not _g.has(id): _vorladen(id)
			if e < 170.0 and not _g.has(id) and not (laeuft and _r.id != id): _gegner_da(id)
			elif e > 230.0 and _g.has(id) and not (laeuft and _r.id == id) and hier.distance_to(_ort_gegner(id)) > 90.0: _gegner_weg(id)
	if laeuft: _fahrt(dt, p, hier); return
	p = Game.ich(); hier = j.ort2(p)          # zu Fuss zaehlt, wo der Spieler steht, nicht das abgestellte Moped
	var nah := ""; for id: String in PLAETZE: if hier.distance_to(warteplatz(id)) < NAH: nah = id
	if nah != "" and (absf(p.st.speed) > 6.0 or j._fremd or not j.z().lauf.is_empty()): nah = ""
	if nah != _zone: _aus_zone(); _zone = nah; if nah != "": _in_zone(nah)
	if _zone == "": return
	for i in 3:
		var a := "trick%d" % (i + 1); var an := InputMap.has_action(a) and Input.is_action_pressed(a)
		if an and not _tr[i]: _wahl = i; Events.toast.emit("Einsatz: " + W.geld(einsaetze(_zone)[i]), "Gewinn: %s. [%s] = los" % [W.geld(int(einsaetze(_zone)[i] * (quote(_zone) - 1.0))), j.Eingabe.label("interagieren")], "info")
		_tr[i] = an
	if j.taste: start(_zone, _wahl)

func _in_zone(id: String) -> void:
	for o in orte():
		if o.id != id: continue
		Events.zone_entered.emit("wette", {name = o.name, titel = "%s: %s" % [o.wer, o.name], text = o.ziel_text, id = id, einsaetze = o.einsaetze, quote = o.quote, offen = o.offen, grund = o.grund, aktion = "Wetten", quelle = "jobs"})
		if not o.offen: Events.say.emit(o.wer, o.grund, 4.0); return
		Events.say.emit(o.wer, o.text, 4.0); Events.toast.emit(o.name, "%s Einsatz %s, %s oder %s: Tasten 1, 2, 3. Los mit [%s]." % [o.ziel_text, W.geld(o.einsaetze[0]), W.geld(o.einsaetze[1]), W.geld(o.einsaetze[2]), j.Eingabe.label("interagieren")], "info")
func _aus_zone() -> void: if _zone != "": Events.zone_left.emit("wette"); _zone = ""

func _fahrt(dt: float, p: Node3D, hier: Vector2) -> void:
	var st: RefCounted = p.st; var id: String = _r.id; var q: Dictionary = PLAETZE[id]; var pf := pfad(id); var v := absf(st.speed); _hud += dt
	if _hud > .1: _hud = 0.0; _melde_hud(); Events.mission_updated.emit(_daten())
	if _r.phase == "ende": return
	if hier.distance_to(q.von) > maxf(120.0, q.laenge + 160.0): _schluss(false, "Du bist einfach weggefahren.", _r.phase == "fahrt" or _r.t > 0.0); return
	match str(_r.phase):
		"linie":                                                        # an die Startlinie rollen
			var d := _richtung(id); var x := (hier - _startplatz(id, 1.0)); var gut := absf(x.dot(d)) < 3.0 and absf(x.dot(Vector2(-d.y, d.x))) < 3.0 and v < 1.2 and Vector2(-p.global_transform.basis.z.x, -p.global_transform.basis.z.z).normalized().dot(d) > .86
			_r.still = float(_r.still) + dt if gut else 0.0; if _marke and is_instance_valid(_marke): _marke.fuellung(clampf(_r.still / .5, 0, 1))
			_r.wartet = float(_r.get("wartet", 0.0)) + dt
			if float(_r.still) > .5: _r.phase = "rot"; _r.t = -2.6 - randf() * 1.6; _r.von = hier; _lampe(0); _marke_weg(); j._klang("ui_klick"); _gegner_an(id)
			elif float(_r.wartet) > 60.0: _schluss(false, "%s wartet nicht mehr. Der Einsatz bleibt bei dir." % q.wer, false)
		"rot":
			var alt: float = _r.t; _r.t = alt + dt; if alt < -1.0 and _r.t >= -1.0: _lampe(1); j._klang("ui_klick")
			if hier.distance_to(_r.von) > 1.5:
				_r.phase = "linie"; _r.still = 0.0; _r.t = 0.0; _lampe(-1); _marke_setzen(id); Events.toast.emit("Zu früh!", "Zurück an die Linie, dann geht es noch mal los.", "warn"); return
			if _r.t >= 0.0: _r.phase = "fahrt"; _r.t = 0.0; _lampe(2); j._klang("ui_erfolg"); Events.toast.emit("LOS!", "", "epic")
		"fahrt":
			_r.t = float(_r.t) + dt; var i := int(_r.i)
			for k in range(i, mini(i + 14, pf.size())): if hier.distance_squared_to(pf[k]) < hier.distance_squared_to(pf[i]): i = k
			_r.i = i; var s := i * 2.0 + (hier - pf[i]).dot(_richtung(id, i)); _r.wert = maxf(float(_r.wert), s); var sg := _weg_gegner(_r.t); _gegner_fahren(id, sg, dt)
			if hier.distance_to(pf[i]) > 40.0: _schluss(false, "Du bist von der Strecke abgekommen.", true); return
			if s >= q.laenge:
				var t: float = _r.t; var ok: bool = sg < float(q.laenge); _rekord(id, t, true); _schluss(ok, "%s Sekunden. %s" % [W.komma(t, 2), "Vorsprung: %d m" % int(q.laenge - sg) if ok else "%s war %s s schneller." % [q.wer, W.komma(t - float(_r.t_gegner), 2)]], true)
			elif sg >= q.laenge and float(_r.t) > float(_r.t_gegner) + 6.0: _schluss(false, "%s ist schon im Ziel." % q.wer, true)
		"bereit": _probe(dt, st, id, hier, v, pf)
	if q.art == "rennen" and laeuft and _r.phase in ["linie", "rot"]: _gegner_fahren(id, 0.0, dt)

## Wheelie, Topspeed, Donut: die Uhr startet mit dem ersten Versuch
func _probe(dt: float, st: RefCounted, id: String, hier: Vector2, v: float, _pf: PackedVector2Array) -> void:
	var L: float = {wheelie = 75.0, tempo = 60.0, donut = 30.0}[_r.art]; var an := false
	match str(_r.art):
		"wheelie":
			an = v > 2.0
			if st.wheelie: _r.wh = float(_r.wh) + v * dt; _r.wert = _r.wh
			else: _r.wh = 0.0; _r.wert = 0.0
			_r.best = maxf(_r.best, _r.wert)
		"tempo":
			an = v > 2.0; var d := _richtung(id); var laengs := (hier - PLAETZE[id].von as Vector2).dot(d); _r.wert = v * 3.6 if st.contact_r else 0.0
			if laengs > -10.0 and laengs < PLAETZE[id].laenge + 20.0: _r.best = maxf(_r.best, _r.wert)
			elif laengs >= PLAETZE[id].laenge + 20.0 and _r.best < _r.ziel: _schluss(false, "Die Gerade ist zu Ende. Es waren %d km/h." % int(_r.best), true); return
		"donut":
			an = v > 1.0 or st.spin_r > 1.5; var dreht: bool = absf(st.angular.y) > 1.0 and (st.spin_r > 2.2 or absf(st.slip_side) > 1.2) and v < 11.0 and not st.crashed and hier.distance_to(PLAETZE[id].von) < 60.0
			if dreht: _r.best = float(_r.best) + dt
			_r.wert = _r.best
	if an or _r.t > 0.0: _r.t = float(_r.t) + dt
	if float(_r.best) >= float(_r.ziel) - .001:
		_rekord(id, _r.best, false); _schluss(true, {wheelie = "%d m auf dem Hinterrad!" % int(_r.best), tempo = "%d km/h gemessen!" % int(_r.best), donut = "%s s lang gedreht." % W.komma(_r.best)}[_r.art], true); return
	if float(_r.t) > L: _schluss(false, "Zeit vorbei. Bester Wert: %s" % {wheelie = "%d m" % int(_r.best), tempo = "%d km/h" % int(_r.best), donut = "%s s" % W.komma(_r.best)}[_r.art], true)

func _rekord(id: String, x: float, klein: bool) -> void:
	var f := fach(); var a := float(f.rekord.get(id, 0.0)); if a == 0.0 or (x < a if klein else x > a): f.rekord[id] = snappedf(x, .01)

func _schluss(ok: bool, text: String, zaehlt: bool, freiwillig := false) -> void:
	var q: Dictionary = PLAETZE[_r.id]; var d := _daten(); var f := _heute(); var e := int(_r.einsatz); var g := int(e * (quote(_r.id) - 1.0)); laeuft = false
	if ok:
		f.sieg[_r.id] = true; f.plus = int(f.plus) + g; j.konto.buche(g, "Wette gewonnen: " + q.wer, "wette"); j.gib_ruf(10 + j.level * 3); j.zaehl("wetten_gewonnen"); if j.tagesauftrag: j.tagesauftrag.melde("wette")
		Events.toast.emit("Gewonnen! +" + W.geld(g), text, "money"); Events.say.emit(q.wer, GEWONNEN[randi() % GEWONNEN.size()], 4.0); j._klang("kasse")
	elif zaehlt:
		f.nieder[_r.id] = int(f.nieder.get(_r.id, 0)) + 1; f.minus = int(f.minus) + e; j.konto.buche(-mini(e, int(Game.state.money)), "Wette verloren: " + q.wer, "wette"); j.zaehl("wetten_verloren")
		Events.toast.emit("Verloren: -" + W.geld(e), text, "bad"); Events.say.emit(q.wer, VERLOREN[randi() % VERLOREN.size()], 4.0); j._klang("ui_fehler")
	else: Events.toast.emit("Wette abgesagt", text, "info")
	_marke_weg(); stand = {}; if freiwillig: d.abgebrochen = true
	Events.mission_ended.emit(d, ok); _r = {}; Game.save(); j.melden()
	if is_inside_tree(): get_tree().create_timer(12.0).timeout.connect(func(): if not laeuft: _ampel_weg())
	for k: String in _g: if _g[k].get("weg", 0.0) > 5.0: _g[k].aus = true
func _raeumen() -> void: laeuft = false; _r = {}; stand = {}; _marke_weg(); _ampel_weg(); _zone = ""

# ------------------------------------------------------------------ Anzeige
func _melde_hud() -> void:
	if _r.is_empty(): stand = {}; return
	var q: Dictionary = PLAETZE[_r.id]; var L: float = {wheelie = 75.0, tempo = 60.0, donut = 30.0, rennen = 0.0}[_r.art]; var h := ""; var z := pfad(_r.id)
	match str(_r.phase):
		"linie": h = "Stell dich neben %s an die Linie" % q.wer
		"rot": h = "Warte auf Grün …"
		"fahrt": h = "Gib alles!"
		"bereit": h = _ziel_text(_r.id)
	stand = {id = _r.id, art = _r.art, titel = q.name, wer = q.wer, einsatz = _r.einsatz, phase = _r.phase, zeit = maxf(0.0, _r.t), zeit_rest = L - float(_r.t) if L > 0.0 else -1.0, wert = float(_r.wert), best = float(_r.best), soll = float(_r.ziel), einheit = {wheelie = "m", tempo = "km/h", donut = "s", rennen = "m"}[_r.art], hinweis = h,
		vorsprung = float(_r.wert) - _weg_gegner(_r.t) if _r.phase == "fahrt" else 0.0, ziel = z[mini(int(float(q.laenge) / 2.0), z.size() - 1)] if _faehrt() else q.von,
		ziel_name = "Ziel" if _faehrt() else ("Startlinie" if q.art != "donut" else str(q.wo))}
## Schon unterwegs auf der Geraden: dann zeigt der Pfeil ans Ende, vorher an die Startlinie
func _faehrt() -> bool: return float(PLAETZE[_r.id].laenge) > 0.0 and (_r.phase == "fahrt" or _r.phase == "bereit" and float(_r.t) > 0.0)
## Was die Anzeige gerade zeigt ({} = keine Wette)
func hud() -> Dictionary: return _daten() if laeuft else {}
func _daten() -> Dictionary: _melde_hud(); var d := stand.duplicate(); d.merge({quelle = "jobs", wette = true, typ = "wette", symbol = "geld", name = d.get("titel", ""), text = d.get("hinweis", ""), ort = d.get("ziel", Vector2.ZERO), ziel_name = str(d.get("ziel_name", "")), farbe = Color(str(PLAETZE[_r.id].farbe)) if not _r.is_empty() else Color.WHITE}); return d

# ------------------------------------------------------------------ Gegner-Moped
const LACKE := ["#c2185b", "#f2b01e", "#1e8fd6", "#33a852", "#e8e4da", "#ff5a1f", "#6a3fc4", "#1c1e22"]
func _cfg(id: String) -> Dictionary:
	var r := _zufall(id, 77); var b := W.mopeds(); var c := Game.stock_config(b[r.randi() % b.size()] if b.size() > 0 else "s51"); 
	for s: String in ["auspuff", "lenker", "sitzbank", "felgen", "kruemmer", "zylinder", "vergaser", "spiegel", "design", "kotfluegel", "luftfilter"]:
		var l := W.teile().filter(func(p: Dictionary): return p.slot == s and W.passt(p, c.bike) and int(p.get("level", 1)) <= j.level + 2); if l.size() > 0 and r.randf() < .7: c.parts[s] = l[r.randi() % l.size()].id
	(load("res://scripts/bike/motorsatz.gd") as GDScript).angleichen(c); c.colors.lack = LACKE[r.randi() % LACKE.size()]; c.colors.finish = ["metallic", "perl", "uni"][r.randi() % 3]; return c
func _ort_gegner(id: String) -> Vector2: var n: Node3D = _g[id].n; return Vector2(n.global_position.x, n.global_position.z) if is_instance_valid(n) and n.is_inside_tree() else warteplatz(id)
## Modell des Gegners schon im Hintergrund laden, damit beim Hinfahren nichts ruckelt
var _geladen := {}
func _vorladen(id: String) -> void:
	if _geladen.has(id): return
	var p: String = load("res://scripts/bike/fahrzeug.gd").datei(str(_cfg(id).bike)); _geladen[id] = p; if ResourceLoader.exists(p) and not ResourceLoader.has_cached(p): ResourceLoader.load_threaded_request(p)
## Fertige Gegner stehen unsichtbar und angehalten bereit (main.gd baut sie beim Laden): Hinfahren und Wegfahren kosten dann kein Bild
var _lager := {}
func vorbauen(id: String) -> Node3D:
	if _lager.has(id) and is_instance_valid(_lager[id]): return _lager[id]
	var n: Node3D = load("res://scripts/bike/fahrzeug.gd").neu(str(_cfg(id).bike)); n.name = "Gegner_" + id; add_child(n); n.set_remote(true); n.setup(_cfg(id)); n.visible = false; n.process_mode = Node.PROCESS_MODE_DISABLED; _lager[id] = n
	return n
func _gegner_da(id: String) -> void:
	var wo := warteplatz(id); var d := _richtung(id); if PLAETZE[id].art == "donut": d = Vector2(-1, -.3).normalized()
	var n := vorbauen(id); n.visible = true; n.process_mode = Node.PROCESS_MODE_INHERIT; var st := Zustand.new(); _g[id] = {n = n, st = st, weg = 0.0, v = 0.0, quer = 0.0}
	st.engine_on = false; st.headlight = false; _setzen(id, wo, d, 0.0, 0.0); n.global_transform = st.transform; var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("farbe"): f.farbe(Color(str(PLAETZE[id].farbe)).lerp(Color("#2a2c30"), .35))
	if n.get("visual") and n.visual.has_method("parken"): n.visual.parken(false)
	if _grund(id) == "": var m: Node3D = load("res://scripts/jobs/marker.gd").make("wette", Color(str(PLAETZE[id].farbe)), PLAETZE[id].wer); m.ziel = false; add_child(m); m.global_position = Vector3(wo.x, Strecke.hoehe(wo), wo.y); _g[id].m = m
func _gegner_weg(id: String) -> void:
	if not _g.has(id): return
	if _g[id].has("m") and is_instance_valid(_g[id].m): _g[id].m.queue_free()
	if is_instance_valid(_g[id].n): _g[id].n.visible = false; _g[id].n.process_mode = Node.PROCESS_MODE_DISABLED
	_g.erase(id)
func _gegner_an(id: String) -> void:
	if not _g.has(id): _gegner_da(id)
	_g[id].st.engine_on = true; _g[id].st.headlight = true; if _g[id].has("m") and is_instance_valid(_g[id].m): _g[id].m.visible = false
func _setzen(id: String, q: Vector2, d: Vector2, lean: float, nick: float) -> void:
	var st: RefCounted = _g[id].st; var h0 := Strecke.hoehe(q + d * .62); var h1 := Strecke.hoehe(q - d * .62); var y := (h0 + h1) * .5; var b := Basis(Vector3.UP, atan2(-d.x, -d.y)) * Basis(Vector3.RIGHT, atan2(h0 - h1, 1.24)); st.lean = lean; st.pitch = nick
	if nick > .001: b = b * Basis(Vector3.RIGHT, nick); y += sin(nick) * .62
	b = b * Basis(Vector3.BACK, -lean); st.transform = Transform3D(b, Vector3(q.x, y + .01, q.y)); st.contact_f = nick < .03; st.contact_r = true; st.pos_f = Vector3(q.x + d.x * .62, h0, q.y + d.y * .62); st.pos_r = Vector3(q.x - d.x * .62, h1, q.y - d.y * .62)
func _startplatz(id: String, seite: float) -> Vector2: var d := _richtung(id); return pfad(id)[0] + Vector2(-d.y, d.x) * 1.35 * seite

const GAENGE := [0.0, 7.0, 13.5, 20.0, 27.0, 999.0]
func _gegner_fahren(id: String, s: float, dt: float) -> void:
	if not _g.has(id) or not is_instance_valid(_g[id].n): return
	var g: Dictionary = _g[id]; var st: RefCounted = g.st; var pf := pfad(id); var x := clampf(s / 2.0, 0.0, pf.size() - 1.01); var i := int(x); var v: float = maxf(0.0, (s - float(g.weg)) / maxf(dt, .001)) if s > float(g.weg) else 0.0; g.weg = s
	var a := clampf((v - float(g.v)) / maxf(dt, .001), -8.0, 8.0); g.v = lerpf(g.v, v, 1.0 - exp(-dt * 12.0)); g.a = lerpf(float(g.get("a", 0.0)), a, 1.0 - exp(-dt * 6.0)); var d := _richtung(id, i); var d2 := _richtung(id, mini(i + 6, pf.size() - 3)); var kr := d.angle_to(d2) / 12.0
	var lean := clampf(atan(float(g.v) * float(g.v) * kr / 9.81), -.75, .75); var nick := clampf((float(g.a) - 2.2) * .055, 0.0, .20) * smoothstep(0.5, 3.0, g.v)
	var m := pf[i].lerp(pf[i + 1], x - i) - Vector2(-d.y, d.x) * 1.35; g.sl = lerpf(float(g.get("sl", 0.0)), lean, 1.0 - exp(-dt * 5.0)); g.sn = lerpf(float(g.get("sn", 0.0)), nick, 1.0 - exp(-dt * 7.0)); _setzen(id, m, d, g.sl, g.sn)
	st.speed = g.v; st.velocity = Vector3(d.x, 0, d.y) * float(g.v); st.wheel_f = fposmod(st.wheel_f - float(g.v) * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - float(g.v) * dt / .29, TAU); var k := 1; while k < 5 and float(g.v) > GAENGE[k]: k += 1
	st.gear = k if _r.get("phase", "") == "fahrt" else 0; var u: float = inverse_lerp(GAENGE[k - 1] * .72, minf(GAENGE[k], 34.0), g.v); st.rpm_max = 9000.0; st.rpm = lerpf(4200.0, 8800.0, clampf(u, 0, 1)) if _r.get("phase", "") == "fahrt" else 1400.0 + (4200.0 if _r.get("phase", "") == "rot" else 0.0) * absf(sin(Time.get_ticks_msec() * .006)); st.throttle = 1.0 if _r.get("phase", "") == "fahrt" else .3; st.load = st.throttle; st.engine_on = true
	st.susp_f = .035 if nick < .02 else .0; st.susp_r = .045; st.steer = clampf(kr * 1.2, -.3, .3); g.n.apply_remote(st)

## Nach dem Ziel laesst der Gegner ausrollen
func _physics_process(dt: float) -> void:
	if laeuft or Game.in_menu: return
	for id: String in _g.keys():
		var g: Dictionary = _g[id]; if not g.get("aus", false): continue
		g.rest = float(g.get("rest", g.v)); g.rest = maxf(0.0, g.rest - 4.5 * dt); _r = {}; _gegner_fahren(id, float(g.weg) + g.rest * dt, dt); g.st.throttle = 0.0; g.st.brake_light = true; g.st.rpm = 1400.0 + g.rest * 90.0
		if g.rest <= .01: g.aus = false; g.st.velocity = Vector3.ZERO; g.st.speed = 0.0

# ------------------------------------------------------------------ Startampel und Marken
func _marke_setzen(id: String) -> void:
	_marke_weg(); var rennen: bool = PLAETZE[id].art == "rennen"; var q := _startplatz(id, 1.0) if rennen else (PLAETZE[id].von as Vector2)
	if DisplayServer.get_name() == "headless": return
	_marke = load("res://scripts/jobs/marker.gd").make("rennen" if rennen else ("blitz" if PLAETZE[id].art != "donut" else "stern"), Color(str(PLAETZE[id].farbe)), "Startlinie" if rennen else ""); _marke.radius = 1.9 if rennen else 6.0; _marke.kegel = 2 if rennen else 0; add_child(_marke); _marke.global_position = Vector3(q.x, Strecke.hoehe(q), q.y)
func _marke_weg() -> void: if is_instance_valid(_marke): _marke.queue_free()

func _ampel_bauen(id: String) -> void:
	_ampel_weg(); if DisplayServer.get_name() == "headless": return
	var F: GDScript = load("res://scripts/jobs/fracht.gd"); var b: RefCounted = load("res://scripts/jobs/marker_formen.gd").new(); b.st.begin(Mesh.PRIMITIVE_TRIANGLES); var dkl := Color("#1f2226"); var alu := Color("#c3c7cb")
	for k in 3: var w := TAU * k / 3.0 + .5; b.rohr(PackedVector3Array([Vector3(cos(w) * .42, .02, sin(w) * .42), Vector3(cos(w) * .05, .62, sin(w) * .05)]), .016, alu, .9)
	b.dreh([[.022, .5], [.022, 1.62]], alu, .9, 14); b.kiste(Vector3(0, 2.02, 0), Vector3(.30, .86, .20), dkl, .03, .35); b.kiste(Vector3(0, 2.02, -.105), Vector3(.40, .96, .02), dkl.lightened(.04), .008, .25)
	for k in 3: var o: Transform3D = b.x; b.x = Transform3D(Basis(Vector3.RIGHT, PI * .5), Vector3(0, 2.28 - k * .26, .10)); b.dreh([[.108, .0], [.112, .10], [.105, .10], [.100, .0]], dkl, .3, 24); b.x = o
	_licht = Node3D.new(); add_child(_licht); var m := MeshInstance3D.new(); m.mesh = b.st.commit(); m.material_override = F.material(); _licht.add_child(m); _lampen.clear()
	for k in 3:
		var l := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = .1; s.height = .07; s.radial_segments = 24; s.rings = 8; l.mesh = s; l.rotation.x = PI * .5; l.position = Vector3(0, 2.28 - k * .26, .105); var mt := StandardMaterial3D.new(); mt.albedo_color = [Color(.25, .02, .02), Color(.25, .16, .01), Color(.02, .20, .06)][k]; mt.roughness = .18; mt.emission_enabled = true; mt.emission = [Color(1, .06, .03), Color(1, .55, .05), Color(.08, 1, .3)][k]; mt.emission_energy_multiplier = 0.0; l.material_override = mt; _lampen.append(mt); _licht.add_child(l)
	var li := OmniLight3D.new(); li.name = "Schein"; li.position = Vector3(0, 2.0, .5); li.omni_range = 7.0; li.light_energy = 0.0; _licht.add_child(li)
	var d := _richtung(id); var q := pfad(id)[0] + d * 9.0; var s := Strecke.naechste(q, 30.0); var br := 6.0; if not s.is_empty(): br = float(Geo.map.roads[s.road].get("w", 6.0))
	q += Vector2(-d.y, d.x) * (br * .5 + .7); _licht.global_position = Vector3(q.x, Strecke.hoehe(q), q.y); _licht.rotation.y = atan2(-d.x, -d.y) + .22
func _lampe(k: int) -> void:
	for i in _lampen.size(): _lampen[i].emission_energy_multiplier = 6.0 if i == k or (k == 1 and i == 0) else 0.0
	if is_instance_valid(_licht): var l: OmniLight3D = _licht.get_node("Schein"); l.light_energy = 0.0 if k < 0 else 1.6; if k >= 0: l.light_color = [Color(1, .1, .05), Color(1, .5, .05), Color(.1, 1, .35)][k]
func _ampel_weg() -> void:
	if is_instance_valid(_licht): _licht.queue_free()
	_licht = null; _lampen.clear()
