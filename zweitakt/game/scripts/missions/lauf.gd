extends Node3D
## EINE LAUFENDE MISSION aus katalog.gd: Ablauf, Zeit, Wertung, Tore, Gegner. missions.gd startet und beendet sie.
##   start(d, p) · takt(dt, p) je Physik-Takt · weg() raeumt auf · hud -> Dictionary fuer Events.mission_*
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Tor := preload("res://scripts/missions/tor.gd")
const Gegner := preload("res://scripts/missions/gegner.gd")
const Marker := preload("res://scripts/jobs/marker.gd")
const VORLAUF_S := 3.6
const MEDAILLE := ["", "Bronze", "Silber", "Gold"]
var m: Node                                  ## missions.gd
var d := {}
var hud := {}
var t := 0.0                                 ## Laufzeit; negativ = Countdown
var tor_i := 0
var gegner: Array = []
var wert := 0.0                              ## Punkte, Meter, Anzahl ... je nach Art
var fertig := false
var _s := {}; var _tore: Array = []; var _i := 0; var _alt := Vector2.INF; var _med: Array = []; var _strafe := 0.0; var _frueh := false; var _zahl := 9; var _zwischen: Array = []; var _hud_t := 0.0; var _weg_t := 0.0; var _platz := 0; var _marke: Node3D; var _ziel := Vector2.INF; var _tor := {}; var _weg_ziel := PackedVector2Array(); var _weg_neu := 0.0
var _live := 0.0; var _kupp := false; var _arten := {}; var _fracht := 1.0; var _v := Vector3.ZERO; var _ruck := 0.0; var _luft := 0.0; var _gesucht := 0; var _war_gesucht := false; var _meckern := 0.0; var _ersch := 0.0; var _wh_zu := 0.0

func start(q: Dictionary, p: Node3D) -> void:
	d = q; t = 0.0; hud = {id = d.id, titel = d.name, hinweis = "", text = d.get("text", ""), typ = d.art, farbe = d.farbe, symbol = d.symbol, quelle = "missionen", zeit_rest = -1.0, ziel = Vector2.INF, ziel_name = ""}
	Events.wheelie_live.connect(_wheelie); Events.stunt.connect(_stunt); Events.crash.connect(_sturz); Events.wanted_changed.connect(_fahndung); Events.busted.connect(_erwischt)
	if d.get("leonie", false) and not m.leonie.dabei: m.leonie.aufsteigen(false)
	if d.has("kurs"): _rennen_start(p); return
	match str(d.art):
		"taxi", "wild", "pommes": _hin(Vector2(d.nachort[0], d.nachort[1]), "Ziel")
		"tempo": _hin(Vector2(d.mess[0], d.mess[1]), "Blitzer", false); _tor = {pos = Vector2(d.mess[0], d.mess[1]), dir = Vector2(d.dir[0], d.dir[1]).normalized(), halb = 7.0, art = "tor"}
		"versteck": _hin(Vector2(518, -1219), "Spätschicht")
		"ziel_wheelie":
			var w: PackedVector2Array = Strecke.route(d.start, Vector2(372, -1178)).pts; var g := Strecke.gleich(w, 2.0); var i := g.size() - 9; _tor = {pos = g[i], dir = (g[i + 3] - g[i - 3]).normalized(), halb = 4.6, art = "ziel"}; _ziel = g[i]
			var tn := Tor.make(_tor, d.farbe); add_child(tn); _tore = [tn]; hud.ziel = _ziel; hud.ziel_name = "Zieltor"
	_live = 0.0; m.anzeige.ansage(str(d.name), str(d.art_name)); _schreib(p, true)
func _hin(q: Vector2, name_: String, marke := true) -> void:
	var h := Strecke.halt(q, 60.0); _ziel = h.get("ort", q); hud.ziel = _ziel; hud.ziel_name = name_
	if marke: _marke = Marker.make(d.symbol if d.art != "pommes" else "flagge", d.farbe, name_); _marke.radius = 6.0; add_child(_marke); _marke.global_position = Vector3(_ziel.x, Strecke.hoehe(_ziel), _ziel.y)

# ------------------------------------------------------------------ Rennen und Zeitfahren
func _rennen_start(p: Node3D) -> void:
	_s = Kurse.strecke(d.kurs); _med = Kurse.medaillen(d.kurs); _i = Kurse.VORLAUF - 1; t = -VORLAUF_S; var a := Kurse.aufstellung(_s, 0); m.setz_moped(a[0], a[1]); _alt = a[0]
	if d.art == "rennen":
		var w: Dictionary = m.moped_werte(); var bikes: Array = Game.catalog.get("bikes", {}).keys(); var k := 1
		for e: Array in d.gegner:
			var g := Gegner.new(); g.name = "Gegner%d" % k; add_child(g); var b: String = bikes[(k * 3 + hash(d.id)) % bikes.size()] if bikes.size() else "s51"; if b in ["harley", "hd"] or not Game.catalog.bikes.has(b): b = "s51"
			g.setup(_s, {name = e[0], farbe = e[1], faktor = 1.0, werte = {ps = w.ps * lerpf(.94, 1.0, float(e[2])), vmax = w.vmax, masse = w.masse, quer = w.quer * float(e[2]), brems = w.brems * float(e[2])}, cfg = m.gegner_cfg(b, str(e[1]), k), platz = k, seed = hash(str(d.id) + str(e[0])), modell = m.mit_modellen}); gegner.append(g); k += 1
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
	t += dt; _hud_t -= dt; _meckern -= dt; _ersch -= dt
	if d.has("kurs"): _rennen(dt, p, hier)
	else: _aufgabe(dt, p, hier)
	_alt = hier
	if _hud_t <= 0.0 and not fertig: _hud_t = .12; _schreib(p, false)

func _rennen(dt: float, p: Node3D, hier: Vector2) -> void:
	var n := ceili(-t)
	if t < 0.0 and n < _zahl and n <= 3: _zahl = n; m.anzeige.zahl(str(n)); m.klang("ui_klick")
	if t >= 0.0 and _zahl > 0: _zahl = 0; m.anzeige.zahl("LOS"); m.klang("ui_level"); for g: Node3D in gegner: g.los()
	var pts: PackedVector2Array = _s.pts; _i = Kurse.naechster(pts, hier, _i); var meter := (_i - Kurse.VORLAUF) * Kurse.SCHRITT; var abst := pts[_i].distance_to(hier)
	if t < 0.0:
		if _i > Kurse.VORLAUF and not _frueh: _frueh = true; _strafe += 2.0; Events.toast.emit("Frühstart!", "Das kostet dich 2 Sekunden.", "warn")
	for g: Node3D in gegner: g.takt(dt, meter)
	if gegner.size():
		var pl := 1; for g: Node3D in gegner: if g.fertig_t >= 0.0 or g.s > meter: pl += 1
		if _platz > 0 and pl != _platz and t > 3.0 and _ersch <= 0.0: _ersch = 3.0; m.leonie.sag("ueberholt" if pl < _platz else "wird_ueberholt")
		_platz = pl
	if t < 0.0: return
	if Kurse.durchfahren(_s.tore[tor_i], _alt, hier): _tor_durch()
	if fertig: return
	_weg_t = _weg_t + dt if abst > 45.0 else 0.0
	if _weg_t > 30.0: _aus(false, "Du bist zu weit von der Strecke weg."); return
	var grenze: float = _med[0] * 1.25 + 12.0
	if d.art == "zeit" and t + _strafe > grenze: _aus(false, "Die Zeit ist um. Bronze gibt es unter %s." % zeit(_med[0])); return
	if d.art == "rennen" and gegner.all(func(g: Node3D) -> bool: return g.fertig_t >= 0.0) and t > gegner.map(func(g: Node3D) -> float: return g.fertig_t).max() + 45.0: _aus(false, "Alle anderen sind schon beim Döner.")
func _tor_durch() -> void:
	var z := t + _strafe; _zwischen.append(snappedf(z, .01)); if _tore.size(): _tore.pop_front().durchfahren()
	var alt: Array = m.eintrag(d.id).get("zwischen", []); var diff: Variant = z - float(alt[tor_i]) if d.art == "zeit" and alt.size() > tor_i else null
	tor_i += 1; hud.schritt = tor_i
	if tor_i >= _s.tore.size(): _ins_ziel(z); return
	m.klang("ui_info"); m.anzeige.zwischen(z, diff, "Platz %d" % _platz if gegner.size() else ""); _tor_bauen()
func _ins_ziel(z: float) -> void:
	if d.art == "zeit":
		var k := 0; for i in 3: if z <= float(_med[i]): k = i + 1
		if k == 0: _aus(false, "%s. Für Bronze brauchst du %s." % [zeit(z), zeit(_med[0])])
		else: _aus(true, "%s: %s" % [MEDAILLE[k], zeit(z)], k, z)
	else:
		var pl := 1; for g: Node3D in gegner: if g.fertig_t >= 0.0 and g.fertig_t < z: pl += 1
		var k := 3 if pl == 1 else (2 if pl == 2 and gegner.size() >= 2 else (1 if pl == 3 and gegner.size() >= 3 else 0))
		_aus(k > 0, "Platz %d von %d in %s" % [pl, gegner.size() + 1, zeit(z)], k, z)

# ------------------------------------------------------------------ Alles andere
func _aufgabe(dt: float, p: Node3D, hier: Vector2) -> void:
	var st: RefCounted = p.st; var v := absf(float(st.speed)); var rest := float(d.zeit) - t; var da := _ziel != Vector2.INF and hier.distance_to(_ziel) < 7.0
	if rest <= 0.0 and not (d.art in ["wheelie", "ziel_wheelie", "kupplung"] and _live > 0.0 and st.wheelie): _aus(false, "Die Zeit ist um."); return      # ein laufender Wheelie darf fertig werden
	if d.art in ["flucht", "versteck"] and str(Game.settings.get("polizei", "locker")) == "aus": _aus(false, "Ohne Polizei keine Flucht. Schalte sie in den Einstellungen wieder an."); return
	match str(d.art):
		"wheelie":
			if wert >= float(d.ziel): _aus(true, "%d Meter auf dem Hinterrad." % int(wert), 0, wert)
		"kupplung":
			if st.wheelie and str(st.get("wheelie_art")) == "kupplung": _kupp = true
			_wh_zu = 0.0 if st.wheelie else _wh_zu + dt
			if _wh_zu > .25: _kupp = false; _live = 0.0
			if wert >= float(d.ziel): _aus(true, "%d Kupplungs-Wheelies. Die Kupplung riecht ein bisschen." % int(wert), 0, t)
		"ziel_wheelie":
			if Kurse.durchfahren(_tor, _alt, hier):
				if st.wheelie and _live >= float(d.ziel): _tore[0].durchfahren(); _tore.clear(); _aus(true, "%d Meter bis ins Ziel. Auf EINEM Rad." % int(_live), 0, _live)
				elif _meckern <= 0.0: _meckern = 4.0; Events.toast.emit("Zu flach", "Durchs Tor zählt nur auf dem Hinterrad, mindestens %d Meter am Stück." % int(d.ziel), "warn")
		"stunt": if wert >= float(d.ziel): _aus(true, "%d Punkte in %d Sekunden." % [int(wert), int(t)], 0, wert)
		"mix": if _arten.size() >= int(d.ziel): _aus(true, "Vier Tricks in %d Sekunden." % int(t), 0, t)
		"tempo":
			if Kurse.durchfahren(_tor, _alt, hier):
				var k := v * 3.6
				if k >= float(d.ziel): _aus(true, "%d km/h auf dem Foto." % int(k), 0, k)
				else: _meckern = 3.0; Events.toast.emit("Zu langsam fürs Foto", "%d km/h. Du brauchst %d. Dreh um und noch mal." % [int(k), int(d.ziel)], "warn")
		"taxi":
			var a: float = (Vector3(st.velocity) - _v).length() / maxf(dt, .001) if _v != Vector3.ZERO else 0.0; _ruck = lerpf(_ruck, minf(a, 40.0), 1.0 - exp(-dt * 8.0)); _v = st.velocity; var weg := 0.0
			if t > 1.0: weg += maxf(0.0, _ruck - 5.2) * .045 * dt
			if st.wheelie or st.stoppie: weg += .28 * dt
			if st.airborne: _luft += dt
			else:
				if _luft > .25: weg += .06 + _luft * .10
				_luft = 0.0
			if weg > .02 * dt * 60.0 and _meckern <= 0.0: _meckern = 6.0; Events.say.emit("Leonie", ["Die Torte! DIE TORTE!", "Sahne am Visier. Ich wiederhole: Sahne am Visier.", "Weich! Wie ein Kissen! Fahr wie ein Kissen!", "Da war mal eine Kirsche drauf."][randi() % 4], 3.0)
			_fracht = maxf(0.0, _fracht - weg)
			if _fracht <= 0.0: _aus(false, "Die Torte ist jetzt Pudding."); return
			if da and v < 1.2: _aus(true, "Torte zu %d %% heil." % int(_fracht * 100.0), 3 if _fracht > .85 else (2 if _fracht > .5 else 1), _fracht)
		"wild": if da and v < 1.5:
			if wert >= float(d.ziel): _aus(true, "%d Punkte Achterbahn." % int(wert), 0, wert)
			elif _meckern <= 0.0: _meckern = 6.0; Events.say.emit("Leonie", "Das war alles? Mir fehlen noch %d Punkte. Ich steig nicht ab!" % int(float(d.ziel) - wert), 3.5)
		"pommes": if da and v < 1.5: _aus(true, "Noch %d Sekunden heiß." % int(rest), 0, rest)
		"flucht": if _war_gesucht and _gesucht == 0 and t > 1.0: _aus(true, "Abgehängt. Die suchen jetzt den Brunnen ab.", 0, t)
		"versteck": if hier.distance_to(_ziel) < 11.0:
			if _gesucht > 0:
				var po: Node = m.polizei(); if po and po.has_method("give_up"): po.give_up()
				_aus(true, "Tor zu, Licht aus. Hier findet dich keiner.", 0, t)
			elif _meckern <= 0.0: _meckern = 8.0; Events.toast.emit("Zu brav", "Komm mit der Streife im Nacken wieder.", "warn")

func _wheelie(meter: float, s: float, _a: float) -> void:
	if fertig: return
	if d.art in ["wheelie", "ziel_wheelie"]:
		if meter > 0.0: _live = meter
		if d.art == "wheelie": wert = maxf(wert, meter)
		if meter <= 0.0: _live = 0.0
	elif d.art == "kupplung":
		if meter > 0.0 and _kupp and _live < 1.0 and s >= 1.0: wert += 1.0; _live = 1.0; m.klang("ui_erfolg"); m.anzeige.zwischen_text("%d von %d" % [int(wert), int(d.ziel)])
func _stunt(art: String, punkte: int, _x: String) -> void:
	if fertig or not d.art in ["stunt", "wild", "mix"]: return
	if d.art == "mix":
		var a := "flug" if art in ["air", "whip"] else ("salto" if art in ["backflip", "frontflip"] else art)
		if a != "speed" and a != "smash" and not _arten.has(a): _arten[a] = true; wert = _arten.size(); m.klang("ui_erfolg"); m.anzeige.zwischen_text("%d von %d" % [_arten.size(), int(d.ziel)])
	elif art != "smash": wert += punkte * (1.5 if m.leonie.dabei else 1.0)
func _sturz(_i2: float, _p: Vector3) -> void:
	if fertig: return
	if d.art == "taxi": _fracht = maxf(.0, _fracht - .45)
	if d.art == "wheelie": _live = 0.0
func _fahndung(n: int) -> void:
	_gesucht = n
	if n > 0 and not _war_gesucht and d.art in ["flucht", "versteck"]: _war_gesucht = true; t = 0.0; m.anzeige.ansage("Weg hier!", "Häng sie ab" if d.art == "flucht" else "Ab in den Schuppen")
func _erwischt(_f: int) -> void: if not fertig and d.art in ["flucht", "versteck"]: _aus(false, "Erwischt.")

func _schreib(p: Node3D, neu: bool) -> void:
	var hier := Vector2(p.global_position.x, p.global_position.z); var rest := float(d.get("zeit", 0.0)) - t
	if d.has("kurs"):
		hud.strecke = (_s.pts as PackedVector2Array).slice(maxi(0, _i))                                    # Kopie: die Minikarte kuerzt ihre Linie selbst und darf den Kurs nicht anfassen
		var to: Dictionary = _s.tore[mini(tor_i, _s.tore.size() - 1)]; hud.ziel = to.pos; hud.ziel_name = "Ziel" if to.art == "ziel" else "Tor %d" % (tor_i + 1); hud.rest_m = maxf(0.0, (_s.tore[-1].i - _i) * Kurse.SCHRITT)
		if d.art == "zeit":
			var z := maxf(0.0, t) + _strafe; var k := 3; while k > 0 and z > float(_med[k - 1]): k -= 1
			hud.zeit_rest = float(_med[k - 1]) - z if k > 0 else -1.0; hud.hinweis = "%s bis %s" % [MEDAILLE[k], zeit(_med[k - 1])] if k > 0 else "Bronze verpasst. Fahr trotzdem fertig!"
		else: hud.zeit_rest = -1.0; hud.hinweis = "Platz %d von %d" % [maxi(1, _platz), gegner.size() + 1]
		if t < 0.0: hud.hinweis = "Gleich geht es los. Nicht zu früh!"
		elif _weg_t > 2.0: hud.hinweis = "Zurück zur Strecke!"
		elif (_i - int(to.i)) > 8: hud.hinweis = "Tor verpasst. Dreh um!"
	else:
		hud.zeit_rest = maxf(0.0, rest); if _ziel != Vector2.INF: hud.rest_m = hier.distance_to(_ziel)
		match str(d.art):
			"wheelie": hud.hinweis = "Bester Wheelie: %d von %d m" % [int(wert), int(d.ziel)]
			"kupplung": hud.hinweis = "%s halten, Gas geben, loslassen: %d von %d" % [m.taste("kupplung"), int(wert), int(d.ziel)]
			"ziel_wheelie": hud.hinweis = "Auf dem Hinterrad durchs Zieltor" + (": %d m" % int(_live) if _live > 0.0 else "")
			"stunt", "wild": hud.hinweis = "%d von %d Punkten" % [int(wert), int(d.ziel)] + (" · dann zur Stadthalle" if d.art == "wild" else "")
			"mix": hud.hinweis = "%d von %d verschiedenen Tricks" % [_arten.size(), int(d.ziel)]
			"tempo": hud.hinweis = "Mit %d km/h am Blitzer vorbei" % int(d.ziel)
			"taxi": hud.hinweis = "Fahr weich"; hud.zustand = _fracht; hud.geladen = 1
			"pommes": hud.hinweis = "Solange sie knusprig sind"; hud.waerme = clampf(rest / float(d.zeit), 0.0, 1.0)
			"flucht": hud.hinweis = "Häng die Streife ab" if _war_gesucht else "Mach Quatsch vor der Streife"
			"versteck": hud.hinweis = "Ab in die Spätschicht, bevor sie dich haben" if _gesucht > 0 else ("Du brauchst eine Streife im Nacken" if not _war_gesucht else "Abgehängt. Hol sie dir zurück!")
		if _ziel != Vector2.INF and d.art != "ziel_wheelie":
			_weg_neu -= .12; if _weg_neu <= 0.0: _weg_neu = 2.5; _weg_ziel = Strecke.route(hier, _ziel).pts
			hud.strecke = _weg_ziel.duplicate()
	m.current = hud; if neu: Events.mission_started.emit(hud)
	else: Events.mission_updated.emit(hud)

func _aus(ok: bool, text: String, medaille := 0, ergebnis := 0.0) -> void:
	if fertig: return
	fertig = true; m.zu_ende(ok, text, medaille, ergebnis, _zwischen)
func weg() -> void:
	fertig = true
	for s: Array in [[Events.wheelie_live, _wheelie], [Events.stunt, _stunt], [Events.crash, _sturz], [Events.wanted_changed, _fahndung], [Events.busted, _erwischt]]: if (s[0] as Signal).is_connected(s[1]): (s[0] as Signal).disconnect(s[1])
	queue_free()
