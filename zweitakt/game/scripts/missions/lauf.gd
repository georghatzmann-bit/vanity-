extends Node3D
## EINE LAUFENDE MISSION aus katalog.gd: Ablauf, Zeit, Wertung, Tore, Gegner. missions.gd startet und beendet sie.
##   start(d, p) · takt(dt, p) je Physik-Takt · weg() raeumt auf · hud -> Dictionary fuer Events.mission_*
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Tor := preload("res://scripts/missions/tor.gd")
const Gegner := preload("res://scripts/missions/gegner.gd")
const Marker := preload("res://scripts/jobs/marker.gd")
const Weg := preload("res://scripts/jobs/weg.gd")
const VORLAUF_S := 3.6
const GEGNER_QUER := 1.7; const GEGNER_BREMS := 1.8          ## so viel (m/s2) trauen sich die Gegner in Kurven und beim Bremsen: gemessen etwas langsamer als ein normaler Mensch an der Tastatur
const DURCHHALTEN := 60.0                    ## s Flucht, dann geben sie auf
const MEDAILLE := ["", "Bronze", "Silber", "Gold"]
const WARTEN_S := 400.0                      ## Flucht: So lange steht die Streife am Strassenrand und wartet, dass man sie anhupt
const KNAPP := .6                            ## Tricks: Ist die Zeit um, reichen auch so viele der Punkte
const UMS_TOR := 60.0                        ## Wheelie am Zieltor: So nah am Tor zaehlt er
var m: Node                                  ## missions.gd
var d := {}
var hud := {}
var t := 0.0                                 ## Laufzeit; negativ = Countdown
var tor_i := 0
var gegner: Array = []
var wert := 0.0                              ## Punkte, Meter, Anzahl ... je nach Art
var fertig := false
var _s := {}; var _tore: Array = []; var _i := 0; var _alt := Vector2.INF; var _med: Array = []; var _strafe := 0.0; var _frueh := false; var _zahl := 9; var _zwischen: Array = []; var _hud_t := 0.0; var _weg_t := 0.0; var _platz := 0; var _marke: Node3D; var _ziel := Vector2.INF; var _tor := {}; var _weg := Weg.new()
var _live := 0.0; var _kupp := false; var _arten := {}; var _fracht := 1.0; var _v := Vector3.ZERO; var _ruck := 0.0; var _luft := 0.0; var _gesucht := 0; var _war_gesucht := false; var _meckern := 0.0; var _torte := ""; var _wh_zu := 0.0; var _wh_letzt := 0.0; var _wh_seit := 99.0; var _stuerze := 0; var _spaet := false; var _tor_nah := INF; var _hupe := 0.0; var _streife := Vector2.INF; var _steht := false; var _hol_t := 0.0

func start(q: Dictionary, p: Node3D) -> void:
	d = q; t = 0.0; hud = {id = d.id, titel = d.name, hinweis = "", text = d.get("text", ""), typ = d.art, farbe = d.farbe, symbol = d.symbol, quelle = "missionen", zeit_rest = -1.0, ziel = Vector2.INF, ziel_name = ""}
	Events.wheelie_live.connect(_wheelie); Events.stunt.connect(_stunt); Events.crash.connect(_sturz); Events.wanted_changed.connect(_fahndung); Events.busted.connect(_erwischt)
	if d.has("kurs"): _rennen_start(p); return
	match str(d.art):
		"torte", "pommes": _hin(Vector2(d.nachort[0], d.nachort[1]), "Feuerwehr" if d.art == "torte" else "Marktplatz")
		"tempo": _hin(Vector2(d.mess[0], d.mess[1]), "Messpunkt"); _tor = {pos = Vector2(d.mess[0], d.mess[1]), dir = Vector2(d.dir[0], d.dir[1]).normalized(), halb = 9.0, art = "tor"}
		"versteck": _hin(Vector2(518, -1219), "Spätschicht")
		"flucht", "wheelie", "kupplung", "stunt", "mix": hud.ueberall = true                                 # geht, wo du magst: kein fester Punkt
		"ziel_wheelie":
			var w: PackedVector2Array = Strecke.route(d.start, Vector2(372, -1178)).pts; var g := Strecke.gleich(w, 2.0); var i := g.size() - 9; _tor = {pos = g[i], dir = (g[i + 3] - g[i - 3]).normalized(), halb = 5.0, art = "ziel"}; _ziel = g[i]
			var tn := Tor.make(_tor, d.farbe); add_child(tn); _tore = [tn]; hud.ziel = _ziel; hud.ziel_name = "Zieltor"
	_live = 0.0; m.anzeige.ansage(str(d.name), str(d.art_name)); _schreib(p, true)
func _hin(q: Vector2, name_: String) -> void:
	var h := Strecke.halt(q, 60.0); _ziel = h.get("ort", q); hud.ziel = _ziel; hud.ziel_name = name_
	_marke = Marker.make(d.symbol if d.art != "pommes" else "flagge", d.farbe, name_); _marke.radius = 6.0; add_child(_marke); _marke.global_position = Vector3(_ziel.x, Strecke.hoehe(_ziel), _ziel.y)

# ------------------------------------------------------------------ Rennen und Zeitfahren
func _rennen_start(p: Node3D) -> void:
	_s = Kurse.strecke(d.kurs); _med = Kurse.medaillen(d.kurs); _i = Kurse.VORLAUF - 1; t = -VORLAUF_S; var a := Kurse.aufstellung(_s, 0); m.setz_moped(a[0], a[1]); _alt = a[0]
	if d.art == "rennen":
		var w: Dictionary = m.moped_werte(); var bikes: Array = Game.catalog.get("bikes", {}).keys().filter(func(q: String) -> bool: return not Game.geheim(q)); var k := 1
		for e: Array in d.gegner:
			var g := Gegner.new(); g.name = "Gegner%d" % k; add_child(g); var b: String = bikes[(k * 3 + hash(d.id)) % bikes.size()] if bikes.size() else "s51"; if b in ["harley", "hd"] or not Game.catalog.bikes.has(b): b = "s51"
			g.setup(_s, {name = e[0], farbe = e[1], faktor = float(e[2]), werte = {ps = w.ps * .92, vmax = w.vmax, masse = w.masse, quer = GEGNER_QUER, brems = GEGNER_BREMS}, cfg = m.gegner_cfg(b, str(e[1]), k), platz = k, seed = hash(str(d.id) + str(e[0])), modell = m.mit_modellen}); gegner.append(g); k += 1
	_tor_bauen(); hud.schritte = _s.tore.size(); hud.schritt = 0; m.anzeige.ansage(str(d.name), "%s · %s" % [d.art_name, _km(_s.m)]); _schreib(p, true)
func _tor_bauen() -> void:
	for k in 2:
		var i := tor_i + _tore.size(); if i >= _s.tore.size() or _tore.size() >= 2: break
		var n := Tor.make(_s.tore[i], d.farbe); n.kraft = 1.0 if i == tor_i else .28; add_child(n); _tore.append(n)
	if _tore.size(): _tore[0].kraft = 1.0
static func _km(x: float) -> String: return ("%.1f km" % (x / 1000.0)).replace(".", ",") if x >= 1000.0 else "%d m" % int(x)
static func zeit(x: float) -> String: return ("%d:%05.2f" % [int(x / 60.0), fmod(x, 60.0)]).replace(".", ",")

func takt(dt: float, p: Node3D) -> void:
	if fertig: return
	var hier := Vector2(p.global_position.x, p.global_position.z); if _alt == Vector2.INF: _alt = hier
	_steht = t > 0.0 and not d.art in ["flucht", "versteck"] and _kontrolle()
	if _steht:                                                                                      # die Streife haelt einen an: So lange steht die Uhr, und die Gegner warten auch
		_alt = hier; _hud_t -= dt; if _hud_t <= 0.0: _hud_t = .3; _schreib(p, false)
		return
	t += dt; _hud_t -= dt; _meckern -= dt;
	if d.has("kurs"): _rennen(dt, p, hier)
	else: _aufgabe(dt, p, hier)
	_alt = hier
	if _hud_t <= 0.0 and not fertig: _hud_t = .12; _schreib(p, false)

func _rennen(dt: float, p: Node3D, hier: Vector2) -> void:
	var n := ceili(-t)
	if t < 0.0 and n < _zahl and n <= 3: _zahl = n; m.anzeige.zahl(str(n)); m.klang("ui_klick")
	if t >= 0.0 and _zahl > 0: _zahl = 0; m.anzeige.zahl("LOS"); m.klang("ui_level"); for g: Node3D in gegner: g.los()
	var pts: PackedVector2Array = _s.pts; _i = Kurse.naechster(pts, hier, _i); var meter := (_i - Kurse.VORLAUF) * Kurse.SCHRITT; var abst := pts[_i].distance_to(hier)
	if t < 0.0 and _i > Kurse.VORLAUF:                                                              # zu frueh los: zurueck an die Linie, ohne Strafe
		var a := Kurse.aufstellung(_s, 0); m.setz_moped(a[0], a[1]); _i = Kurse.VORLAUF - 1; hier = a[0]; _alt = hier
		if not _frueh: _frueh = true; Events.toast.emit("Noch nicht!", "Erst beim LOS losfahren.", "info")
	for g: Node3D in gegner: g.takt(dt, meter)
	if gegner.size():
		var pl := 1; for g: Node3D in gegner: if g.fertig_t >= 0.0 or g.s > meter: pl += 1
		_platz = pl
	if t < 0.0: return
	_tor_pruefen(hier, abst)
	if fertig: return
	_weg_t = _weg_t + dt if abst > 60.0 else 0.0
	if _weg_t > 120.0: _aus(false, "Du bist weit weg von der Strecke."); return
	if d.art == "rennen" and gegner.all(func(g: Node3D) -> bool: return g.fertig_t >= 0.0) and t > gegner.map(func(g: Node3D) -> float: return g.fertig_t).max() + 240.0: _aus(false, "Alle anderen sind schon beim Döner.")
## Ein Tor zaehlt, wenn man durchfaehrt ODER auf der Strecke daran vorbei ist. Wer abkuerzt (nie naeher als 30 m am Tor), faehrt einfach weiter: 3 Sekunden je Tor
func _tor_pruefen(hier: Vector2, abst: float) -> void:
	var to: Dictionary = _s.tore[tor_i]; var ziel: bool = to.art == "ziel"; _tor_nah = minf(_tor_nah, hier.distance_to(to.pos))
	if not (Kurse.durchfahren(to, _alt, hier) or _i >= int(to.i) + (3 if ziel else 8) and abst < (15.0 if ziel else 25.0)): return
	_i = maxi(_i, int(to.i)); if _tor_nah > 30.0: _strafe += 3.0; Events.toast.emit("Abkürzung", "3 Sekunden dazu. Fahr einfach weiter.", "info")
	_tor_durch()
func _tor_durch() -> void:
	var z := t + _strafe; _zwischen.append(snappedf(z, .01)); if _tore.size(): _tore.pop_front().durchfahren()
	var alt: Array = m.eintrag(d.id).get("zwischen", []); var diff: Variant = z - float(alt[tor_i]) if d.art == "zeit" and alt.size() > tor_i else null
	tor_i += 1; _tor_nah = INF; hud.schritt = tor_i
	if tor_i >= _s.tore.size(): _ins_ziel(z); return
	m.klang("ui_info"); m.anzeige.zwischen(z, diff, "Platz %d" % _platz if gegner.size() else ""); _tor_bauen()
func _ins_ziel(z: float) -> void:
	if d.art == "zeit":
		var k := 1; for i in 3: if z <= float(_med[i]): k = i + 1          # wer ankommt, bekommt mindestens Bronze, egal wie lange es dauert
		_aus(true, "%s: %s" % [MEDAILLE[k], zeit(z)], k, z)
	else:
		var pl := 1; for g: Node3D in gegner: if g.fertig_t >= 0.0 and g.fertig_t < z: pl += 1
		var k := 3 if pl == 1 else (2 if pl == 2 and gegner.size() >= 2 else 1)          # wer ankommt, bekommt mindestens Bronze
		_aus(true, "Platz %d von %d in %s" % [pl, gegner.size() + 1, zeit(z)], k, z)

# ------------------------------------------------------------------ Alles andere
func _aufgabe(dt: float, p: Node3D, hier: Vector2) -> void:
	var st: RefCounted = p.st; var v := absf(float(st.speed)); var rest := float(d.zeit) - t; var da := _ziel != Vector2.INF and hier.distance_to(_ziel) < 12.0
	if rest <= 0.0 and d.art in ["torte", "pommes"]:                                                # zu spaet ist kein Abbruch, nur weniger Trinkgeld
		if not _spaet: _spaet = true; Events.toast.emit("Etwas spät", "Bring es trotzdem hin. Es gibt nur weniger Trinkgeld.", "info")
	elif rest <= 0.0 and d.art == "stunt" and wert >= float(d.ziel) * KNAPP: _aus(true, "Zeit um, aber %d Punkte lassen sich sehen." % int(wert), 0, wert); return
	elif rest <= 0.0 and not (d.art in ["wheelie", "ziel_wheelie", "kupplung"] and _live > 0.0 and st.wheelie): _aus(false, "Die Zeit ist um."); return      # ein laufender Wheelie darf fertig werden
	if d.art in ["flucht", "versteck"] and str(Game.regel("polizei")) == "aus": _aus(false, "Ohne Polizei keine Flucht. Schalte sie in den Einstellungen wieder an."); return
	match str(d.art):
		"wheelie":
			if wert >= float(d.ziel): _aus(true, "%d Meter auf dem Hinterrad." % int(wert), 0, wert)
		"kupplung":
			if st.wheelie and str(st.get("wheelie_art")) == "kupplung": _kupp = true
			_wh_zu = 0.0 if st.wheelie else _wh_zu + dt
			if _wh_zu > .25: _kupp = false; _live = 0.0
			if wert >= float(d.ziel): _aus(true, ("%d Wheelies ohne einen Tropfen Benzin." if st.get("elektro") == true else "%d Wheelies am Stück. Die Kupplung riecht ein bisschen.") % int(wert), 0, t)
		"ziel_wheelie":
			_wh_seit = 0.0 if st.wheelie else _wh_seit + dt
			if st.wheelie: _wh_letzt = _live
			if st.wheelie and _live >= float(d.ziel) and hier.distance_to(_tor.pos) < UMS_TOR: _tore[0].durchfahren(); _tore.clear(); _aus(true, "%d Meter auf EINEM Rad. Die Pommes schauen zu." % int(_live), 0, _live); return
			if Kurse.durchfahren(_tor, _alt, hier):
				if _wh_seit < 3.0 and _wh_letzt >= float(d.ziel): _tore[0].durchfahren(); _tore.clear(); _aus(true, "%d Meter bis ins Ziel. Auf EINEM Rad." % int(_wh_letzt), 0, _wh_letzt)
				elif _meckern <= 0.0: _meckern = 4.0; Events.toast.emit("Zu flach", "Noch mal beim Tor: Vorderrad hoch, %d Meter am Stück. Kurz davor oder danach zählt auch." % int(d.ziel), "warn")
		"stunt": if wert >= float(d.ziel): _aus(true, "%d Punkte in %d Sekunden." % [int(wert), int(t)], 0, wert)
		"mix": if _arten.size() >= int(d.ziel): _aus(true, "%d verschiedene Tricks in %d Sekunden." % [int(d.ziel), int(t)], 0, t)
		"tempo":
			if Kurse.durchfahren(_tor, _alt, hier) or Kurse.durchfahren(_tor, hier, _alt):                  # der Blitzer schaut in beide Richtungen
				var k := v * 3.6
				if k >= float(d.ziel): _aus(true, "%d km/h auf dem Foto." % int(k), 0, k)
				else: _meckern = 3.0; Events.toast.emit("Zu langsam fürs Foto", "%d km/h. Du brauchst %d. Dreh um, %s" % [int(k), int(d.ziel), "zurück geht es bergab." if _bergauf(_alt, hier) else "nimm mehr Anlauf. Zeit ist genug."], "info")
		"torte", "pommes": if da and v < 3.0:                                                         # Fahren schadet nie. Nur ein Sturz kostet etwas, und ankommen zaehlt immer
			var k := maxi(1, 3 - mini(_stuerze, 1) - (1 if _spaet else 0)); var was := "Torte" if d.art == "torte" else "Pommes"
			_aus(true, "Spät, aber da." if _spaet else ("%s zu %d %% heil." % [was, roundi(_fracht * 100.0)] if _fracht < .995 else ("Torte heil angekommen." if d.art == "torte" else "Noch schön heiß.")), k, _fracht if d.art == "torte" else maxf(0.0, rest))
		"flucht":
			if _war_gesucht and _kontrolle(): _aus(false, "Angehalten. Diesmal nicht stehen bleiben.")
			elif _war_gesucht and _gesucht == 0 and t > 1.0: _aus(true, "Abgehängt. Die suchen jetzt den Brunnen ab.", 0, t)
			elif _war_gesucht and t > DURCHHALTEN: _aus(true, "Eine Minute durchgehalten. Sie geben auf.", 0, t)
			elif not _war_gesucht: _streife_suchen(dt, p, hier)
		"versteck":
			if _war_gesucht and _kontrolle(): _aus(false, "Angehalten. Diesmal nicht stehen bleiben."); return
			if _gesucht == 0: _streife_suchen(dt, p, hier)
			if hier.distance_to(_ziel) > 18.0: return
			if _gesucht > 0:
				_aus(true, "Tor zu, Licht aus. Hier findet dich keiner.", 0, t)
			elif _meckern <= 0.0: _meckern = 8.0; Events.toast.emit("Zu brav", "Komm mit der Streife im Nacken wieder.", "warn")
## Ging es auf den letzten 60 Metern hoch? Dann ist der Rueckweg leichter
static func _bergauf(von: Vector2, nach: Vector2) -> bool: var r := (nach - von).normalized(); return Strecke.hoehe(nach + r * 10.0) - Strecke.hoehe(nach - r * 50.0) > .8
func _kontrolle() -> bool: var po: Node = m.polizei(); return po != null and str(po.get("zustand")) == "kontrolle"
## Wo ist die naechste Streife? Der Pfeil zeigt hin. Hupt man sie aus der Naehe an, halten sie einen an, und die Flucht beginnt
func _streife_suchen(dt: float, p: Node3D, hier: Vector2) -> void:
	var po: Node = m.polizei(); _hupe -= dt; _streife = Vector2.INF; if po == null or not po.get("wagen") is Array: return
	for w: Node3D in po.wagen: var q := Vector2(w.global_position.x, w.global_position.z); if _streife == Vector2.INF or q.distance_to(hier) < _streife.distance_to(hier): _streife = q
	_hol_t -= dt; if _hol_t <= 0.0: _hol_t = 5.0; _streife_holen(po, hier)
	if _streife.distance_to(hier) < 45.0 and p.st.horn and _hupe <= 0.0 and po.has_method("melden"): _hupe = 1.0; po.melden("beleidigung", "Angehupt und Faxen gemacht", 3)

## Ist keine Streife in der Naehe, stellt sich eine an den Strassenrand, ein paar Strassen weiter und nie vor deinen Augen. Ihr hinterherfahren muss niemand
func _streife_holen(po: Node, hier: Vector2) -> void:
	if not po.has_method("_aufsetzen") or bool(po.aktiv()) or po.teilen.gast(): return
	var w: Node3D = null
	for x: Node3D in po.wagen:
		var e: float = hier.distance_to(x.mitte())
		if e < 60.0 or e < 330.0 and x.parken: return                                           # ist gleich da oder wartet schon
		if not x.sonder and not x.krad and not po._sichtbar(x.mitte(), true) and (w == null or e > hier.distance_to(w.mitte())): w = x
	if w == null: return
	if w.has_meta("park"): w.remove_meta("park")
	var platz: Vector2 = po._fern_ort(hier)
	if d.art == "versteck":                                                                          # auf dem Weg zum Schuppen: anhupen und geradeaus weiter, statt vor ihrer Nase zu wenden
		var g := Strecke.gleich(Strecke.route(hier, _ziel).pts, 10.0)
		for i in range(10, g.size() - 8): if g[i].distance_to(hier) > 100.0 and not po._sichtbar(g[i], true): platz = g[i]; break
	if platz.distance_to(hier) > 420.0: return
	po._aufsetzen(w, platz); if w.linie == null or w.linie.n() < 30: return
	w.set_meta("park_t", WARTEN_S); w.parke_bei(w.linie.p[mini(int(w.s) + 14, w.linie.n() - 6)])
func _wheelie(meter: float, s: float, _a: float) -> void:
	if fertig: return
	if d.art in ["wheelie", "ziel_wheelie"]:
		if meter > 0.0: _live = meter
		if d.art == "wheelie": wert = maxf(wert, meter)
		if meter <= 0.0: _live = 0.0
	elif d.art == "mix":
		if meter > 0.0 and not _arten.has("wheelie"): _stunt("wheelie", 0, "")                                          # ein kurzer Hopser reicht, sonst haben schwache Mopeds hier nichts zu melden
	elif d.art == "kupplung":
		if meter > 0.0 and _kupp and _live < 1.0 and s >= 0.3: wert += 1.0; _live = 1.0; m.klang("ui_erfolg"); m.anzeige.zwischen_text("%d von %d" % [int(wert), int(d.ziel)])
func _stunt(art: String, punkte: int, _x: String) -> void:
	if fertig or not d.art in ["stunt", "mix"]: return
	if d.art == "mix":
		var a := "flug" if art in ["air", "whip"] else ("salto" if art in ["backflip", "frontflip"] else art)
		if a != "speed" and a != "smash" and not _arten.has(a): _arten[a] = true; wert = _arten.size(); m.klang("ui_erfolg"); m.anzeige.zwischen_text("%d von %d" % [_arten.size(), int(d.ziel)])
	elif art != "smash": wert += punkte
func _sturz(_i2: float, _p: Vector3) -> void:
	if fertig: return
	if d.art in ["torte", "pommes"]: _stuerze += 1; _fracht = maxf(.4, _fracht - (.2 if d.art == "torte" else .1)); _meckern = 3.0; _torte = "Autsch! Fahr einfach weiter"
	if d.art == "wheelie": _live = 0.0
func _fahndung(n: int) -> void:
	_gesucht = n
	if n > 0 and not _war_gesucht and d.art in ["flucht", "versteck"]: _war_gesucht = true; t = 0.0; m.anzeige.ansage("Weg hier!", "Halt eine Minute durch" if d.art == "flucht" else "Ab in den Schuppen")
func _erwischt(_f: int) -> void: if not fertig and d.art in ["flucht", "versteck"]: _aus(false, "Erwischt.")

func _schreib(p: Node3D, neu: bool) -> void:
	var hier := Vector2(p.global_position.x, p.global_position.z); var rest := float(d.get("zeit", 0.0)) - t
	if d.has("kurs"):
		hud.strecke = (_s.pts as PackedVector2Array).slice(maxi(0, _i))                                    # Kopie: die Minikarte kuerzt ihre Linie selbst und darf den Kurs nicht anfassen
		var to: Dictionary = _s.tore[mini(tor_i, _s.tore.size() - 1)]; hud.ziel = to.pos; hud.ziel_name = "Ziel" if to.art == "ziel" else "Tor %d" % (tor_i + 1); hud.rest_m = maxf(0.0, (_s.tore[-1].i - _i) * Kurse.SCHRITT)
		if d.art == "zeit":
			var z := maxf(0.0, t) + _strafe; var k := 3; while k > 0 and z > float(_med[k - 1]): k -= 1
			hud.zeit_rest = float(_med[k - 1]) - z if k > 1 else -1.0; hud.hinweis = "%s bis %s" % [MEDAILLE[k], zeit(_med[k - 1])] if k > 1 else "Bronze hast du sicher. Fahr einfach ins Ziel"
		else: hud.zeit_rest = -1.0; hud.hinweis = "Platz %d von %d" % [maxi(1, _platz), gegner.size() + 1]
		if t < 0.0: hud.hinweis = "Gleich geht es los. Nicht zu früh!"
		elif _weg_t > 2.0: hud.hinweis = "Zurück zur Strecke!"
	else:
		hud.zeit_rest = maxf(0.0, rest)
		match str(d.art):
			"wheelie": hud.hinweis = "Bester Wheelie: %d von %d m" % [int(wert), int(d.ziel)]
			"kupplung": hud.hinweis = ("%s antippen, dann Gas halten: %d von %d" if Game.wheelie_antippen() else "%s halten, Gas geben, loslassen: %d von %d") % [m.taste("kupplung"), int(wert), int(d.ziel)]
			"ziel_wheelie": hud.hinweis = "Beim Zieltor %d m auf dem Hinterrad" % int(d.ziel) + (": %d m" % int(_live) if _live > 0.0 else "")
			"stunt": hud.hinweis = _trick_text("%d von %d Punkten" % [int(wert), int(d.ziel)], p.st)
			"mix": hud.hinweis = _trick_text("%d von %d verschiedenen Tricks" % [_arten.size(), int(d.ziel)], p.st)
			"tempo": hud.hinweis = "Mit %d km/h am Messpunkt vorbei" % int(d.ziel)
			"torte": hud.hinweis = _torte if _meckern > 0.0 else ("Bring die Torte zur Feuerwehr" if not _spaet else "Etwas spät, aber fahr ruhig hin"); if _fracht < .995: hud.zustand = _fracht; hud.geladen = 1
			"pommes": hud.waerme = clampf(rest / float(d.zeit), 0.0, 1.0); hud.hinweis = _torte if _meckern > 0.0 else ("Schön heiß. Ab zum Marktplatz" if hud.waerme > .4 else ("Noch warm. Ab zum Marktplatz" if not _spaet else "Lauwarm. Bring sie trotzdem hin"))
			"flucht": hud.hinweis = "Nicht anhalten! Noch %d Sekunden" % maxi(0, ceili(DURCHHALTEN - t)) if _war_gesucht else _such_text()
			"versteck": hud.hinweis = "Ab in die Spätschicht, bevor sie dich haben" if _gesucht > 0 else _such_text()
		var hin := _ziel
		if d.art in ["flucht", "versteck"]:
			hin = _streife if _gesucht == 0 and _streife != Vector2.INF else _ziel; hud.ziel = hin; hud.ziel_name = "Streife" if hin == _streife else "Spätschicht"; if is_instance_valid(_marke): _marke.ziel = hin == _ziel
		if hin != Vector2.INF: hud.strecke = _weg.takt(hier, hin, .12); hud.rest_m = _weg.rest
		elif d.art == "flucht": hud.erase("strecke"); hud.erase("rest_m")
	if _steht: hud.hinweis = "Kontrolle. Die Uhr steht so lange"
	m.current = hud; if neu: Events.mission_started.emit(hud)
	else: Events.mission_updated.emit(hud)

## Wie geht welcher Trick? Wechselt sich mit dem Stand ab (die Tafel hat nur eine Zeile). Bei "Von allem etwas" nur die Tricks, die noch fehlen
func _trick_text(stand: String, st: RefCounted) -> String:
	if fmod(t, 9.0) < 3.0: return stand
	var ku: String = m.taste("kupplung"); var l := [["stoppie", "Stoppie: schnell, %s und %s, oben loslassen" % [ku, m.taste("bremse")]], ["drift", "Drift: ab 40 km/h %s halten und lenken" % m.taste("handbremse")]]
	if float(m.kann().hebt) >= .30: l.append(["wheelie", ("Wheelie: %s antippen, dann Gas" if Game.wheelie_antippen() else "Wheelie: %s halten, Gas, loslassen") % ku])
	if (load("res://scripts/bike/fahrzeug.gd") as GDScript).ist_auto(Game.player): l = [["drift", "Drift: in der Kurve %s halten" % m.taste("handbremse")]]
	l.append(["nearmiss", "Knapp an einem Auto vorbei zählt auch"]); var offen: Array = l.filter(func(x: Array) -> bool: return d.art == "stunt" or not _arten.has(x[0]))
	return str(offen[int(t / 9.0) % offen.size()][1]) if offen.size() else stand
func _such_text() -> String: return "Fahr zur Streife und hup sie an (%s)" % m.taste("hupe")
func _aus(ok: bool, text: String, medaille := 0, ergebnis := 0.0) -> void:
	if fertig: return
	fertig = true; m.zu_ende(ok, text, medaille, ergebnis, _zwischen)
func weg() -> void:
	fertig = true
	if d.art in ["flucht", "versteck"] and _gesucht > 0:
		var po: Node = m.polizei(); if po and po.has_method("give_up"): po.give_up(); if po.has_method("vergessen"): po.vergessen()      # Mission weg = Streife weg, und sie merken sich nichts
	for s: Array in [[Events.wheelie_live, _wheelie], [Events.stunt, _stunt], [Events.crash, _sturz], [Events.wanted_changed, _fahndung], [Events.busted, _erwischt]]: if (s[0] as Signal).is_connected(s[1]): (s[0] as Signal).disconnect(s[1])
	queue_free()
