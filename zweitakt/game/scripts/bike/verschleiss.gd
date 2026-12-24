extends Node3D
## VERSCHLEISS UND PANNEN. Haengt als Kind am Moped (bike.gd legt es an, Zugriff: Game.player.verschleiss oder Gruppe "verschleiss").
## Laeuft mit 10 Hz neben der Physik, wirkt nur ueber `faktor` (bike.faktoren() rechnet das einmal ein, nicht in jedem Teilschritt).
## Alle Defekte, Texte und Preise stehen in data/defekte.json. Einstellung Game.settings.verschleiss: "aus" | "locker" (Standard) | "realistisch".
##
## ABLAUF je Defekt: Ursachen sammeln sich an -> WARNUNG (Teil faengt an zu spinnen) -> DEFEKT -> GEFLICKT (haelt ein paar km) -> repariert
##
## LESEN    zustand(slot) 0..1 · defekte() [{id, slot, name, text, schwere 1-3, symptom, erklaerung, stufe "warnung"|"defekt"|"geflickt", rest (s bzw. km), flicken (Text), flicken_s, selbst, wieder (Flicken hat aufgegeben)}]
##          faktor {...} siehe NEUTRAL · anzeige() [{gruppe, name, stufe 1 gelb | 2 rot, text}] fuers HUD · teile() Liste fuer Werkstatt/Handy · aktion() Fortschritt beim Flicken
##          kosten(slot, "selbst"|"werkstatt") Euro · dauer(slot, art) s · kosten_alles(art) · schulden() Euro · fahrbereit() · liegen() = Moped kommt nicht mehr vom Fleck
## TUN      notreparatur(id) sofort (im Spiel: stehen bleiben und "interagieren" halten) · reparieren(slot, art) -> bool · reparieren_alles(art) -> bool
##          abschleppen() -> bool · kosten_abschleppen() · teil_kaufen(slot) -> bool (Ersatzteil auf Lager, Einbau dann kostenlos) · ersatzteile(slot) -> int
##          schaden(slot, menge 0..1, grund) fuer andere Module · tilgen(betrag) angeschriebenes Geld zurueckzahlen · bestrafe(id) Defekt sofort ausloesen (Tests, Story)
## ANDERE MOPEDS  zustand/defekte/kosten/reparieren/teile/dauer nehmen als letzten Wert eine Moped-id.
## SIGNALE  warnung(d) · defekt(d) · geflickt(d) · repariert(slot) · geaendert (irgendwas neu, z. B. fuer Balken)
## ANSCHLUSS: bike.gd legt den Knoten "verschleiss" in setup() an und ruft neu(); _rechne() gibt die Faktoren mit bike.faktoren(faktor) weiter, dort und in engine.gd verschleiss(f) wirken sie.
## Leihmopeds (Probefahrt, Auftraege), Menue und fremde Mopeds: Pause, nichts nutzt ab, nichts heilt. Neues Moped: SCHON_S Fahrzeit lang geht nichts kaputt.
## `rabatt` 0..1 auf den Arbeitslohn setzt die Spaetschicht. `sperre` = true: es geht nichts Neues kaputt (Tutorial, Zwischenszenen).

signal warnung(d: Dictionary)
signal defekt(d: Dictionary)
signal geflickt(d: Dictionary)
signal repariert(slot: String)
signal geaendert

const SFX := "res://scripts/audio/sfx.gd"                      ## erst bei Bedarf laden (braucht die Autoloads)
const DATEI := "res://data/defekte.json"
## tempo = wie schnell alles altert · klein/gross = Mindestabstand in s Fahrzeit · warn = Vorwarnzeit-Faktor · gleichzeitig = offene Defekte · sturz = Schonzeit nach Sturzschaden
const STUFE := {
	locker = {tempo = 0.95, klein = 1200.0, gross = 4800.0, warn = 1.5, gleichzeitig = 2, klemmer = 0.55, sturz = 1620.0, je_sturz = 1},
	realistisch = {tempo = 1.8, klein = 420.0, gross = 1800.0, warn = 1.0, gleichzeitig = 4, klemmer = 1.0, sturz = 180.0, je_sturz = 2}}
const HALTBAR := [1.0, 1.15, 1.3, 1.5, 1.7, 1.95, 2.2]       ## je Teile-Stufe, einzelne Teile stehen in der JSON
const SCHON_S := 1200.0                                        ## die ersten 20 min Fahrzeit mit einem neuen Moped geht nichts kaputt, ausser nach einem schweren Sturz
const SCHWER := 7.0                                            ## so hart (Einheit "sturz", Aufprall ab etwa 8,5 m/s, also mit 50 gegen die Wand) muss er dann sein
const KREDIT := 400                                            ## so viel schreibt die Spaetschicht an; was dich liegen laesst, repariert sie trotzdem
const TILGUNG := 0.25                                          ## Anteil jeder Einnahme, der auf die Serviette geht
const EINGESTELLT_KM := 90.0                                   ## so lange haelt die gute Einstellung aus der Werkstatt
const NEUTRAL := {leistung = 1.0, aussetzer = 0.0, kupplung = 1.0, bremse_v = 1.0, bremse_h = 1.0, grip_v = 1.0, grip_h = 1.0, feder_v = 1.0, feder_h = 1.0, daempf_v = 1.0, daempf_h = 1.0,
	zieht = 0.0, licht = 1.0, ruecklicht = 1.0, antrieb = 1.0, antrieb_verlust = 0.0, springt = 0.0, schaltzeit = 1.0, gas = 1.0, an = 1.0, hebel = 1.0, rundlauf_v = 0.0, rundlauf_h = 0.0,
	roll_v = 1.0, roll_h = 1.0, luft_v = 1.0, luft_h = 1.0, schraeg = 0.0, hitze = 0.0, nass = 1.0, laut = 0.0, rauch = 0.0, flackern = 0.0, flackern_h = 0.0, ruettelt = 0.0, schleift = 0.0,
	kennzeichen = 1.0, spiegel = 1.0, blinker = 1.0}
const NULLEN := {aus = "an", kein_gas = "gas", kein_hebel = "hebel"}
const HUD := {zuendung = "motor", gemisch = "motor", hitze = "motor", motor = "motor", gross = "motor", zug = "zug", auspuff = "auspuff", kupplung = "antrieb", kette = "antrieb", reifen = "reifen", raeder = "reifen",
	bremse = "bremse", fahrwerk = "fahrwerk", licht = "licht", sturz = "rahmen", kennzeichen = "kennzeichen"}
const CREW := ["Toni", "Jessi", "Olaf"]

static var _d := {}                                            ## Inhalt der JSON
static var _def: Array = []; static var _def_id := {}; static var _urs := {}; static var _teil_idx := {}

var faktor := NEUTRAL.duplicate()
var rabatt := 0.0
var sperre := false
var immer := false                                             ## auch bei Fernsteuerung (bike.drive) rechnen: nur Tests
var stumm := false                                             ## keine Texte (Simulation)
var fortschritt := 0.0                                         ## 0..1 beim Flicken am Strassenrand
var b: RigidBody3D
var moped := ""
var _conf := {}; var _f := {}                                  ## Moped-Eintrag im Spielstand und sein Fach "pannen"
var _von_hand := false                                         ## an(conf) gerufen: laeuft ohne Moped (Simulation)
var _summe := {}; var _qual := {}; var _t := 0.0; var _pruef := 0.0; var _an_war := false
var _rng := RandomNumberGenerator.new()
var _landung := {}; var _klemmte := false; var _gang := -1; var _durch_v := false; var _durch_h := false; var _kante := 0.0; var _smax_v := 0.0; var _smax_h := 0.0
var _mission := false; var _gesucht := 0; var _zonen := {}
var _flick := ""; var _losgelassen := true; var _hinweis_t := 0.0
var _licht_war := true; var _licht_gemerkt := false; var _flacker := 0.0; var _heck_aus := false
var _sagt_t := 0.0; var _gesagt: Array = []
var _ton := {}; var _ton_t := 0.0; var _frng := RandomNumberGenerator.new()
var _tilgt := false; var _rohr: Node3D; var _rz := 0.0; var _fz := 0.0; var _rauchart := "blau"
var _knaelle := 0.0; var _kratzer := 0.0; var _kr_alt := 0.0; var _ruecke := 0; var _kick_t := 0.0; var _steht := 0.0; var _schob := 0.0; var _anhaenger := false

# ------------------------------------------------------------------------------------------------ Daten
static func daten() -> Dictionary:
	if _d.is_empty():
		_d = JSON.parse_string(FileAccess.get_file_as_string(DATEI)); _def = _d.defekte
		for x: Dictionary in _def:
			_def_id[x.id] = x; var nr := PackedInt32Array(); var r := PackedFloat32Array()
			for k: String in x.ursachen:
				if not _urs.has(k): _urs[k] = _urs.size()
				nr.append(_urs[k]); r.append(1.0 / float(x.ursachen[k]))
			x.nr = nr; x.r = r
	return _d
static func def(id: String) -> Dictionary: daten(); return _def_id.get(id, {})
static func _spiel() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
static func katalogteil(id: String) -> Dictionary:
	if _teil_idx.is_empty():
		var g := _spiel(); if g: for p: Dictionary in g.catalog.get("parts", []): _teil_idx[p.id] = p
	return _teil_idx.get(id, {})
static func slot_name(slot: String) -> String:
	var g := _spiel(); if g: for s: Dictionary in g.catalog.get("slots", []): if s.id == slot: return s.name
	return slot.capitalize()
## Zustand eines beliebigen Mopeds ohne Knoten (Handy, Menue). Alte Spielstaende: alles 1.0
static func zustand_von(bike: String, slot: String) -> float:
	var g := _spiel(); return clampf(float(g.state.get("bikes", {}).get(bike, {}).get("zustand", {}).get(slot, 1.0)), 0.0, 1.0) if g else 1.0

func modus() -> String:
	var g := _spiel(); var s: String = str(g.settings.get("verschleiss", "locker")) if g else "locker"; return s if STUFE.has(s) or s == "aus" else "locker"
func _stufe() -> Dictionary: return STUFE.get(modus(), STUFE.locker)

# ------------------------------------------------------------------------------------------------ Aufbau
func _init() -> void: add_to_group("verschleiss"); name = "verschleiss"; daten(); _frng.seed = 5
func _ready() -> void:
	if b == null: b = get_parent() as RigidBody3D
	var ev := get_node_or_null("/root/Events"); if ev == null: return
	ev.crash.connect(_sturz)
	ev.mission_started.connect(func(_x: Dictionary) -> void: _mission = true); ev.mission_ended.connect(func(_x: Dictionary, _o: bool) -> void: _mission = false)
	ev.wanted_changed.connect(func(n: int) -> void: _gesucht = n); ev.money_changed.connect(_geld)
	ev.zone_entered.connect(func(id: String, _x: Dictionary) -> void: _zonen[id] = true); ev.zone_left.connect(func(id: String) -> void: _zonen.erase(id))

## Ohne Moped betreiben (Simulation, Tests): conf = Eintrag wie Game.state.bikes[id]
func an(conf: Dictionary) -> void: _von_hand = true; _binde(conf)

## Laeuft das hier gerade? Nur am Moped des Spielers, nie an fremden, nie bei Vorfuehrungen
func laeuft() -> bool:
	if modus() == "aus": return false
	if _von_hand: return true
	var g := _spiel(); if g == null or b == null or not is_same(g.player, b) or b.remote or (not immer and not (b.drive as Dictionary).is_empty()): return false
	return g.state.get("bikes", {}).has(b.cfg.get("bike", "")) and not _geliehen()
## Leihmoped (Probefahrt, Auftrag "Tonis Umbau"): da geht nichts kaputt, und am eigenen aendert sich nichts
func _geliehen() -> bool:
	if b.cfg.get("leihe", false): return true
	var j := get_tree().get_first_node_in_group("jobs"); return j != null and j.get("_leih_an") == true

func _binde(conf: Dictionary) -> void:
	_conf = conf; moped = str(conf.get("bike", "s51")); _qual.clear(); _summe.clear(); _flick = ""; fortschritt = 0.0
	if not conf.has("zustand") or not conf.zustand is Dictionary: conf.zustand = {}
	var neu: bool = not conf.has("pannen") or not conf.pannen is Dictionary or not conf.pannen.has("last")
	if neu: conf.pannen = {v = 1, saat = randi() % 1000000 if not stumm else hash(moped) % 1000000}
	_f = conf.pannen
	for k: String in ["last", "schwelle", "n", "teile", "weg", "lager", "ersatz"]: if not _f.get(k) is Dictionary: _f[k] = {}
	for k: String in ["saat", "km", "zeit", "ruhe", "gross", "sturz", "geduld", "gut"]: if not (_f.get(k) is float or _f.get(k) is int): _f[k] = 0.0
	if not _f.get("liste") is Array: _f.liste = []
	_f.liste = (_f.liste as Array).filter(func(e: Variant) -> bool: return e is Dictionary and _def_id.has(e.get("id", "")) and int(e.get("stufe", 0)) in [1, 2, 3])
	for e: Dictionary in _f.liste: e.merge({rest = 0.0, start = 10.0, flick = 0})
	if neu:
		var z0 := _markt_moped(); if z0 < 0.97: _f.zeit = SCHON_S * 0.6                                                  # Moped vom Gebrauchtmarkt: alles schon etwas muede
		for x: Dictionary in _def:
			_rng.seed = hash([_f.saat, x.id]); _schwelle(x.id)
			if z0 < 0.97 and not _conf.zustand.has(x.slot): _conf.zustand[x.slot] = snappedf(clampf(z0 + _rng.randf_range(-0.12, 0.10), 0.3, 1.0), 0.001)
			_f.last[x.id] = float(x.get("start", _rng.randf_range(0.0, 0.32))) * float(_f.schwelle[x.id]) if x.get("art", "") != "sturz" else _rng.randf_range(0.0, 0.8) * float(_f.schwelle[x.id])
			_alt_start(x)
	_teile_pruefen(); _rechne()

## gebrauchte Teile starten nicht bei null
func _alt_start(x: Dictionary) -> void:
	var z := zustand(x.slot); if z < 0.95 and x.get("art", "") != "sturz": _f.last[x.id] = maxf(float(_f.last.get(x.id, 0.0)), (1.0 - z) * float(x.abnutzung) * float(_f.schwelle[x.id]))
func _schwelle(id: String) -> void:
	_rng.seed = hash([_f.saat, id, int(_f.n.get(id, 0))]); _f.schwelle[id] = snappedf(_rng.randf_range(0.78, 1.3), 0.001)

func _markt() -> Dictionary:
	var g := _spiel(); var m: Variant = g.state.get("jobs", {}).get("markt", {}).get("zustand", null) if g and not _von_hand else null; return m if m is Dictionary else {}
func _markt_moped() -> float: return float(_markt().get("moped/" + moped, 1.0))

## Wurde ein Teil getauscht? Das alte geht mit seinem Zustand ins Regal, das neue bringt seinen mit.
func _teile_pruefen() -> void:
	for s: String in _conf.get("parts", {}):
		var id: String = str(_conf.parts[s]); var alt: String = str(_f.teile.get(s, id)); if id == alt: continue
		var ab: String = str(_f.weg.get(s, "")); var m := _markt(); var g := _spiel(); var im_markt: bool = g != null and not _von_hand and g.state.get("jobs", {}).has("markt")
		var echt := ab if ab != "" else alt                                        # abgefallenes Teil: das Original war gemeint
		if ab == "":
			if im_markt: m[moped + "/" + echt] = snappedf(zustand(s), 0.01)
			else: _f.lager[echt] = snappedf(zustand(s), 0.01)
		_f.weg.erase(s); _f.teile[s] = id
		var z := clampf(float(m.get(moped + "/" + id, 1.0)) if im_markt else float(_f.lager.get(id, 1.0)), 0.05, 1.0)
		if ab != "" and id == ab: z = 1.0
		_conf.zustand[s] = z; _qual.erase(s); _loesche(s)
		for x: Dictionary in _def: if x.slot == s: _f.last[x.id] = 0.0; _alt_start(x)
		repariert.emit(s)
	_f.teile = (_conf.get("parts", {}) as Dictionary).duplicate()

func _teil(slot: String) -> Dictionary: return katalogteil(str(_f.get("weg", {}).get(slot, _conf.get("parts", {}).get(slot, ""))))
func _haltbar(slot: String) -> float:
	if not _qual.has(slot):
		var t := _teil(slot); _qual[slot] = float(_d.haltbar.get(t.get("id", ""), HALTBAR[clampi(int(t.get("level", 0)), 0, 6)]))
	return _qual[slot]

# ------------------------------------------------------------------------------------------------ Takt
func _physics_process(dt: float) -> void:
	if b == null or _von_hand: return
	# Spitzen zwischen zwei Messungen merken (billig: ein paar Vergleiche)
	_smax_v = maxf(_smax_v, b.wf.s); _smax_h = maxf(_smax_h, b.wr.s); if b.wf.ob > 0 and b.wf.pen > _kante: _kante = b.wf.pen
	var mo: RefCounted = b.motor; _knaelle += mo.knall_neu; if mo.kratzt > _kr_alt + 0.5: _kratzer += 1.0
	_kr_alt = mo.kratzt
	_t += dt; if _t < 0.1: return
	var z := _t; _t = 0.0
	if not laeuft():
		if modus() == "aus": _heile_alles()
		elif _an_war: _ruhe()
		return
	var c: Dictionary = _spiel().state.bikes[b.cfg.bike]
	if not is_same(c, _conf) or not _an_war: _an_war = true; _binde(c)
	elif c.parts != _f.teile: _teile_pruefen(); _rechne()
	_wirke(z); takt(z, _messen(z))
	_flicken(z); _licht(z); _liegen(z); _sagt_t -= z

## Einstellung "aus": alles wieder heil und genau wie frueher (auch wenn der Schalter im Hauptmenue umgelegt wurde)
func _heile_alles() -> void:
	if not _an_war:
		var g := _spiel(); if g == null or not is_same(g.player, b) or b.remote or _geliehen(): return
		var c: Dictionary = g.state.get("bikes", {}).get(b.cfg.get("bike", ""), {}); var f: Variant = c.get("pannen"); if not f is Dictionary or not f.get("liste") is Array or not f.get("weg") is Dictionary or (f.liste as Array).is_empty() and (f.weg as Dictionary).is_empty(): return
		_binde(c)
	if not _f.is_empty():
		for s: String in _f.weg.keys(): _wieder_dran(s)
		for e: Dictionary in _f.liste: _f.last[e.id] = 0.0
		_f.liste = []
	_ruhe()
## Pause (Menue, Leihmoped, Vorfuehrung): faehrt heil, der Spielstand bleibt, wie er ist
func _ruhe() -> void:
	_an_war = false; moped = ""
	_flick = ""; fortschritt = 0.0; faktor = NEUTRAL.duplicate(); if b.has_method("faktoren"): b.faktoren(faktor)
	if _licht_gemerkt: b.st.headlight = _licht_war; _licht_gemerkt = false
	_heck_aus = false; _toene_aus(); _conf = {}; _f = {}; geaendert.emit()

## Neu aufgebautes Moped (bike.setup): Faktoren gelten weiter
func neu() -> void:
	_qual.clear(); _rohr = null; if _an_war and b and b.has_method("faktoren"): b.faktoren(faktor)

## Was ist in den letzten dt Sekunden passiert? Einheiten siehe defekte.json "_hilfe"
func _messen(dt: float) -> Dictionary:
	var s: RefCounted = b.st; var m: RefCounted = b.motor; var p: Dictionary = b.p; var v := absf(float(s.speed)); var boden: bool = s.contact_f or s.contact_r
	var u := {}; var mi := dt / 60.0; var km := v * dt / 1000.0 if boden else 0.0
	if s.crashed: return u
	if v > 1.0 or (s.engine_on and s.throttle > 0.3): u.fahrt = dt
	if km > 0.0: u.km = km
	if m.running:
		var n: float = m.rpm(); var x := n / maxf(float(p.n_max), 1.0); var last := clampf(m.load_f, 0.0, 1.5); var nm: float = last * m.nm_peak
		if s.throttle > 0.9 and last > 0.5: u.vollgas = mi
		if m.limiter: u.begrenzer = mi
		if x < 0.55 and last < 0.45: u.bummeln = mi
		if b.hitze > 0.88: u.hitze = mi * clampf((float(b.hitze) - 0.88) * 9.0, 0.0, 2.0)
		if float(p.get("s_duese", 0.0)) > 0.3: u.fett = mi * float(p.s_duese) / 3.0
		if faktor.rauch > 0.45: u.kerze_oel = mi
		if n > float(p.n_welle) * 0.97: u.drehzahl = mi
		u.last_welle = mi * maxf(0.0, nm / float(p.nm_welle) - 1.0); u.last_motor = mi * maxf(0.0, nm / 11.0 - 1.0) * 0.5
		if m.clutch_cap > 0.0:
			u.last_kupplung = mi * maxf(0.0, nm / float(p.kupplung_nm) - 0.85)
			u.last_kette = mi * maxf(0.0, nm * float(m.gears[m.gear]) / float(p.kette_nm) - 0.8)
			var dw: float = absf(m.w - b.wr.w * float(m.gears[m.gear])) if m.gear > 0 else 0.0
			if m.slip and dw > 12.0: u.schleifen = mi * clampf(dw / 260.0, 0.0, 1.6) * clampf(m.clutch_cap / maxf(float(p.kupplung_nm), 1.0), 0.0, 1.0)
		u.ruetteln = mi * (clampf((n - 4200.0) / 3400.0, 0.0, 1.6) * 0.7 + (0.5 if b.wr.rough > 0.002 and v > 4.0 else 0.0))
		if s.headlight: u.licht = mi
	if _knaelle > 0.0: u.knallen = _knaelle * clampf(m.nm_peak / (float(p.kupplung_nm) * 0.6), 0.5, 2.0); _knaelle = 0.0      # Kupplung schnalzen lassen: Schlag auf Kupplung, Kette, Getriebe
	if _kratzer > 0.0: u.kratzen = _kratzer; _kratzer = 0.0
	if m.gear != _gang:
		if _gang >= 0 and v > 1.0: u.schalten = 0.01; if m.throttle > 0.8 and s.clutch < 0.5: u.schalt_hart = 0.004
		_gang = m.gear
	if boden:
		if float(s.spin_r) > 2.5: u["burnout" if v < 9.0 else "drift"] = mi * clampf(float(s.spin_r) / 8.0, 0.3, 2.0)
		if absf(float(s.slip_side)) > 2.0 and v > 4.0: u.drift = float(u.get("drift", 0.0)) + mi
		if s.wheelie: u.wheelie = mi
		if int(b.BODEN[b.wr.surf][5]) == 1: u.dreck = km
		if b.wet > 0.5: u.regen = km
		if b.has_passenger: u.sozius = mi
		u.bremse_v = b.wf.tb * absf(b.wf.w) * dt * 1e-5; u.bremse_h = b.wr.tb * absf(b.wr.w) * dt * 1e-5      # 100 kJ
	# Durchschlagen und Bordsteine
	var dv: bool = _smax_v > b.wf.trav * 0.95; var dh: bool = _smax_h > b.wr.trav * 0.95; var h := 0.0
	if dv and not _durch_v and v > 2.0: h += 0.6
	if dh and not _durch_h and v > 2.0: h += 0.4
	if _kante > 0.022 and v > 5.0: h += clampf(_kante * 22.0 * v / 10.0, 0.2, 2.0)
	if h > 0.0: u.holper = h
	_durch_v = dv; _durch_h = dh; _smax_v = 0.0; _smax_h = 0.0; _kante = 0.0
	var l: Dictionary = b.crash.last_landing
	if not l.is_empty() and not is_same(l, _landung):
		_landung = l; var hart := maxf(0.0, (absf(float(l.get("vn", 0.0))) - 3.0) / 4.0) * sqrt(0.13 / maxf(b.wf.trav, 0.05)) * lerpf(1.5, 0.9, clampf(float(l.get("quality", 1.0)), 0.0, 1.0))
		if hart > 0.0: u.landung = pow(hart, 1.3)
	return u

## Kern: Ursachen aufsummieren, zweimal je Sekunde auswerten. u = Mengen in diesem Zeitraum.
func takt(dt: float, u: Dictionary) -> void:
	if _f.is_empty(): return
	for k: String in u: _summe[k] = float(_summe.get(k, 0.0)) + float(u[k])
	if u.has("landung") and _f.liste.any(func(e: Dictionary) -> bool: return int(e.stufe) == 3): _flick_ruck(float(u.landung))
	_pruef += dt; if _pruef < 0.5: return
	var zeit := _pruef; _pruef = 0.0; var fahrt := float(_summe.get("fahrt", 0.0)); var km := float(_summe.get("km", 0.0)); var st := _stufe()
	_f.km = float(_f.km) + km; _f.zeit = float(_f.zeit) + fahrt; var schon: bool = _f.zeit < SCHON_S; _f.gut = maxf(0.0, float(_f.gut) - km); if _f.gut <= 0.0 and faktor.leistung > 1.0: _rechne()
	for k: String in ["ruhe", "gross", "sturz"]: _f[k] = maxf(0.0, float(_f[k]) - fahrt)
	_laufende(fahrt, km)
	var tempo: float = float(st.tempo) * (0.85 if _f.gut > 0.0 else 1.0); var best := {}; var bw := 0.0; var sturz := float(_summe.get("sturz", 0.0)) > (SCHWER if schon else 0.0)
	var offen: int = (_f.liste as Array).filter(func(e: Dictionary) -> bool: return int(e.stufe) < 3).size()
	var q := PackedFloat32Array(); q.resize(_urs.size()); for k: String in _summe: if _urs.has(k): q[_urs[k]] = _summe[k]
	var lasten: Dictionary = _f.last; var zust: Dictionary = _conf.zustand
	for x: Dictionary in _def:
		var a := 0.0; var ks: PackedInt32Array = x.nr; var r: PackedFloat32Array = x.r
		for i in ks.size(): a += q[ks[i]] * r[i]
		var id: String = x.id; var last := float(lasten.get(id, 0.0))
		if x.get("art", "") == "hitze" and not _summe.has("hitze") and last > 0.0: last = maxf(0.0, last - zeit / 420.0); _f.last[id] = last      # abgekuehlt
		if a <= 0.0 and last < float(_f.schwelle.get(id, 1.0)): continue
		var s: String = x.slot; if _f.weg.has(s) or _aktiv_im_slot(s): continue
		if x.has("nur_level") and int(_teil(s).get("level", 0)) != int(x.nur_level): continue
		if not _f.schwelle.has(id): _schwelle(id)
		var g := float(_f.schwelle[id]); a *= tempo / _haltbar(s)
		if x.has("vorher") and float(zust.get(s, 1.0)) > float(x.vorher): a *= 0.7
		last = minf(last + a, g * 1.12); lasten[id] = last
		if a > 0.0: zust[s] = clampf(float(zust.get(s, 1.0)) - a / g * float(x.abnutzung) * 0.62, 0.03, 1.0)
		if last < g or sperre or schon: continue
		if x.has("vorher") and zustand(s) > float(x.vorher): continue
		if x.get("art", "") == "sturz":
			if not sturz and last < g * 1.1: continue
		elif _f.ruhe > 0.0 or offen >= int(st.gleichzeitig): continue
		if int(x.schwere) == 3 and _f.gross > 0.0: continue
		if x.has("zusammen") and _f.liste.any(func(e: Dictionary) -> bool: return def(e.id).get("zusammen", "") == x.zusammen): continue
		var los := last / g * _frng.randf_range(0.6, 1.0) * (0.93 if int(x.schwere) == 3 else 1.0)                          # mehrere sind faellig: der Zufall entscheidet, nicht die Reihenfolge
		if los > bw: bw = los; best = x
	if sturz: _sturzschaden(st)
	elif not best.is_empty() and best.get("art", "") != "sturz": _warne(best)
	_summe.clear()

func _aktiv_im_slot(s: String) -> bool:
	for e: Dictionary in _f.liste: if def(e.id).slot == s: return true
	return false

## Nach einem Sturz geht hoechstens je_sturz Teil kaputt (das, das es am ehesten trifft)
func _sturzschaden(st: Dictionary) -> void:
	if _f.sturz > 0.0 or sperre: return
	var k: Array = _def.filter(func(x: Dictionary) -> bool: return x.get("art", "") == "sturz" and float(_f.last.get(x.id, 0.0)) >= float(_f.schwelle.get(x.id, 1.0)) and not _f.weg.has(x.slot) and not _aktiv_im_slot(x.slot) and _teil(x.slot).get("visual", "") != "ohne")
	k.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return float(_f.last[p.id]) / float(_f.schwelle[p.id]) > float(_f.last[q.id]) / float(_f.schwelle[q.id]))
	for i in mini(k.size(), int(st.je_sturz)): _warne(k[i]); _f.sturz = st.sturz; _f.ruhe = maxf(float(_f.ruhe), float(st.klein) * 0.6)

## Warnungen laufen ab, Flicken halten nur ein paar Kilometer
func _laufende(fahrt: float, km: float) -> void:
	for e: Dictionary in (_f.liste as Array).duplicate():
		var x := def(e.id)
		if int(e.stufe) == 1:
			if x.get("kuehlt_ab", false) and not _summe.has("hitze"):
				e.rest = float(e.rest) + fahrt * 1.5
				if e.rest > float(e.start) * 1.6: _f.liste.erase(e); _f.last[x.id] = float(_f.schwelle[x.id]) * 0.55; _rechne(); _melde("Motor ist wieder kühl", "Glück gehabt. Fahr ihn nicht so heiß.", "ok"); continue
			else: e.rest = float(e.rest) - fahrt
			if e.rest <= 0.0:
				if modus() == "locker" and x.get("liegenbleiber", false) and (_mission or _gesucht > 0) and float(_f.geduld) < 480.0: e.rest = 1.0; _f.geduld = float(_f.geduld) + fahrt; continue      # nicht mitten im Auftrag
				if _bremse_waere_weg(x): e.rest = 20.0; continue
				_f.geduld = 0.0; _breche(e)
		elif int(e.stufe) == 3:
			var alt := float(e.rest); e.rest = alt - km
			var grenze := minf(1.5, float(e.start) * 0.2)
			if alt > grenze and e.rest <= grenze: _melde("Die Notreparatur gibt bald nach", "%s: noch etwa %s km. Bitte richtig reparieren." % [x.name, String.num(maxf(e.rest, 0.1), 1).replace(".", ",")], "warn")
			if e.rest <= 0.0:
				if _bremse_waere_weg(x): e.rest = 0.3; continue
				e.stufe = 2; e.rest = 0.0; _verliere(x); _rechne(); _melde(x.name, "Die Notreparatur hat aufgegeben. " + _wie(x), "bad"); _sprich("flicken_vorbei"); defekt.emit(_info(e))
func _flick_ruck(h: float) -> void: for e: Dictionary in _f.liste: if int(e.stufe) == 3: e.rest = maxf(0.2, float(e.rest) - h * 0.8)
## Es faellt immer nur EINE Bremse aus
func _bremse_waere_weg(x: Dictionary) -> bool:
	var w: Dictionary = x.wirkung; return w.has("bremse_v") and faktor.bremse_h < 0.5 or w.has("bremse_h") and faktor.bremse_v < 0.5

func _warne(x: Dictionary) -> void:
	var t := float(x.vorwarnzeit) * float(_stufe().warn); var st := _stufe()
	if x.get("art", "") == "sturz": t = float(x.vorwarnzeit)
	else:
		_rng.seed = hash([_f.saat, x.id, "ruhe", int(_f.n.get(x.id, 0))]); _f.ruhe = float(st.klein) * _rng.randf_range(0.85, 1.35) * (1.5 if int(x.schwere) == 3 else 1.0)
		if int(x.schwere) == 3: _f.gross = st.gross
	var e := {id = x.id, stufe = 1, rest = t, start = t, flick = 0}; _f.liste.append(e); _rechne()
	_melde(slot_name(x.slot) + ": da stimmt was nicht", x.vorwarnung.text, "warn"); _klang("ui_warnung"); warnung.emit(_info(e))

func _breche(e: Dictionary) -> void:
	var x := def(e.id); e.stufe = 2; e.rest = 0.0; _f.n[x.id] = int(_f.n.get(x.id, 0)) + 1; _f.last[x.id] = float(_f.schwelle.get(x.id, 1.0))
	_conf.zustand[x.slot] = snappedf(minf(zustand(x.slot), float(x.get("restzustand", 0.32))), 0.001); _verliere(x); _rechne()
	_melde(x.name, x.text + " " + _wie(x), "bad"); _sprich(x.gruppe); _zerbrich(x); defekt.emit(_info(e))

func _wie(x: Dictionary) -> String:
	var t := "halten" if b == null else _taste(); return "Anhalten und %s halten: %s" % [t, x.notreparatur.text]
func _taste() -> String:
	var s: Script = load("res://scripts/core/input_setup.gd"); return str(s.label("interagieren")) if s and s.has_method("label") else "F"

## Abgefallenes Teil: im Spielstand steht dann das "ohne"-Teil (die Polizei liest genau das)
func _verliere(x: Dictionary) -> void:
	if not x.get("weg", false) or _f.weg.has(x.slot): return
	var ohne := _ohne(x.slot); if ohne == "": return
	_f.weg[x.slot] = str(_conf.parts.get(x.slot, "")); _conf.parts[x.slot] = ohne; _f.teile[x.slot] = ohne; _zeige(x.slot, "ohne")
func _wieder_dran(slot: String) -> void:
	var id: String = str(_f.weg.get(slot, "")); if id == "": return
	_f.weg.erase(slot); _conf.parts[slot] = id; _f.teile[slot] = id; _zeige(slot, str(katalogteil(id).get("visual", "stock")))
func _ohne(slot: String) -> String:
	var g := _spiel(); if g: for p: Dictionary in g.catalog.get("parts", []): if p.slot == slot and p.visual == "ohne" and moped in p.get("fits", [moped]): return p.id
	return ""
func _zeige(slot: String, v: String) -> void:
	if b and b.visual and is_same(_conf, _spiel().state.get("bikes", {}).get(b.cfg.get("bike", ""), {})) and b.visual.has_method("zeige"): b.visual.zeige(slot, v)
	if b and str(b.cfg.get("bike", "")) == moped and b.cfg.has("parts"): b.cfg.parts[slot] = _conf.parts[slot]

# ------------------------------------------------------------------------------------------------ Wirkung
func _rechne() -> void:
	var f := NEUTRAL.duplicate(); _rauchart = "blau"; var links := -1.0 if int(_f.get("saat", 0)) % 2 == 0 else 1.0
	for e: Dictionary in _f.liste:
		var x := def(e.id); var w: Dictionary = x.wirkung
		match int(e.stufe):
			1: w = x.vorwarnung.wirkung
			3: w = x.notreparatur.wirkung
		if w.has("rauch") and x.get("rauchart", "blau") != "blau": _rauchart = x.rauchart
		for k: String in w:
			if NULLEN.has(k): f[NULLEN[k]] = 0.0; continue
			var v := float(w[k])
			if k == "zieht": f.zieht += v * links
			elif float(NEUTRAL[k]) == 1.0: f[k] = float(f[k]) * v
			elif k in ["aussetzer", "springt", "flackern", "flackern_h"]: f[k] = 1.0 - (1.0 - float(f[k])) * (1.0 - v)
			else: f[k] = float(f[k]) + v
	if f.bremse_v < 0.35 and f.bremse_h < 0.35: f.bremse_h = 0.5                       # Notnagel: nie ganz ohne Bremse
	f.leistung = maxf(f.leistung, 0.35)
	# muede Teile merkt man ein bisschen, gute (ab 90 %) gar nicht
	for s: String in ["kolben", "luftfilter", "kerze", "zuendung"]: f.leistung *= 1.0 - 0.025 * _muede(s)
	f.bremse_v *= 1.0 - 0.08 * _muede("bremsen"); f.bremse_h *= 1.0 - 0.08 * _muede("bremsen")
	f.grip_h *= 1.0 - 0.05 * _muede("reifen"); f.daempf_h *= 1.0 - 0.15 * _muede("daempfer"); f.daempf_v *= 1.0 - 0.15 * _muede("gabel")
	if float(_f.gut) > 0.0: f.leistung *= 1.02
	faktor = f; if b and not _von_hand and b.has_method("faktoren"): b.faktoren(f)
	geaendert.emit()

func _muede(s: String) -> float: return maxf(0.0, 0.9 - zustand(s)) / 0.9
var _z_alt := 0.0
## Alle paar Sekunden den schleichenden Teil nachziehen, dazu Kolbenklemmer aus der Waermerechnung der Physik
func _wirke(dt: float) -> void:
	_z_alt += dt; if _z_alt > 8.0: _z_alt = 0.0; _rechne()
	var k: bool = float(b.klemmer) > 0.0
	if _klemmte and not k: _klemmer_vorbei()
	_klemmte = k

## Der Kolben hat gerade geklemmt (bike.gd hat gewarnt und ihn 3 s stehen lassen). Einmal verzeiht er, dann bleiben Riefen.
func _klemmer_vorbei() -> void:
	if _aktiv_im_slot("kolben"):
		_conf.zustand.kolben = snappedf(maxf(0.05, zustand("kolben") - 0.25), 0.001); _f.last.kolben_fresser = float(_f.last.get("kolben_fresser", 0.0)) + 0.6
		for e: Dictionary in _f.liste: if e.id == "kolben_klemmer" and int(e.stufe) != 2: e.stufe = 2; e.rest = 0.0; _rechne()
		return
	_f.last.kolben_klemmer = float(_f.last.get("kolben_klemmer", 0.0)) + float(_stufe().klemmer) * float(_f.schwelle.get("kolben_klemmer", 1.0)); _conf.zustand.kolben = snappedf(maxf(0.1, zustand("kolben") - 0.18), 0.001)
	_f.last.kolben_fresser = float(_f.last.get("kolben_fresser", 0.0)) + 0.3
	if _f.last.kolben_klemmer >= float(_f.schwelle.get("kolben_klemmer", 1.0)) and not sperre:
		var e := {id = "kolben_klemmer", stufe = 1, rest = 0.0, start = 8.0, flick = 0}; _f.liste.append(e); _f.ruhe = float(_stufe().klein); _breche(e)
	else: _melde("Der Kolben hat das gemerkt", "Er läuft wieder. Beim nächsten Klemmer bleiben Riefen zurück.", "warn")

func _zerbrich(x: Dictionary) -> void:
	if b == null or _von_hand: return
	if x.id == "kolben_fresser": b.klemmer = maxf(b.klemmer, 2.4); _klemmte = false
	b.rumble(0.35 + 0.2 * int(x.schwere))
	_klang({kette_riss = "ratsche", kolben_fresser = "aufprall_mittel", kw_lager = "aufprall_leicht", spiegel_ab = "glas", platt_h = "knall", platt_v = "knall", kennzeichen_ab = "staender", auspuff_halter = "gabel_schlag"}.get(x.id, "gabel_schlag"))

## Sturz: impact in m/s (Events.crash kommt nur vom Moped des Spielers)
func _sturz(impact: float, pos: Vector3) -> void:
	if not laeuft() or _f.is_empty() or b and pos.distance_squared_to(b.global_position) > 25.0: return
	var h := clampf(pow(impact / 4.6, 3.2), 0.02, 12.0) * (1.0 / (1.0 + float(b.p.get("schutz", 0.0)) * 0.25) if b else 1.0)
	_summe.sturz = float(_summe.get("sturz", 0.0)) + h; _pruef = 1.0

# ------------------------------------------------------------------------------------------------ Lesen
func _fach_von(m: String) -> Dictionary:
	if m == "" or m == moped: return _conf
	var g := _spiel(); return g.state.get("bikes", {}).get(m, {}) if g else {}
func zustand(slot: String, m := "") -> float:
	var c := _fach_von(m); return clampf(float(c.get("zustand", {}).get(slot, 1.0)), 0.0, 1.0)
func _info(e: Dictionary) -> Dictionary:
	var x := def(e.id); var s := int(e.stufe)
	return {id = x.id, slot = x.slot, slot_name = slot_name(x.slot), name = x.name, text = x.vorwarnung.text if s == 1 else x.text, schwere = int(x.schwere), symptom = x.symptom, erklaerung = x.erklaerung, gruppe = HUD.get(x.gruppe, "motor"),
		stufe = ["", "warnung", "defekt", "geflickt"][s], rest = float(e.rest), flicken = x.notreparatur.text, flicken_s = float(x.notreparatur.sekunden), selbst = bool(x.reparatur.selbst), liegenbleiber = x.get("liegenbleiber", false) and s == 2, wieder = s == 2 and int(e.get("flick", 0)) > 0}
func defekte(m := "") -> Array[Dictionary]:
	var o: Array[Dictionary] = []; for e: Dictionary in _fach_von(m).get("pannen", {}).get("liste", []): if not def(e.get("id", "")).is_empty(): o.append(_info(e))
	return o
## Kleine Symbole fuers HUD: je Baugruppe das Schlimmste
func anzeige() -> Array[Dictionary]:
	var g := {}
	for d: Dictionary in defekte(): var s := 2 if d.stufe == "defekt" else 1; if not g.has(d.gruppe) or int(g[d.gruppe].stufe) < s: g[d.gruppe] = {gruppe = d.gruppe, name = d.name, stufe = s, text = d.text, id = d.id}
	var o: Array[Dictionary] = []; o.assign(g.values()); return o
func liegen() -> bool: return faktor.antrieb < 0.1 or faktor.an < 0.5 or faktor.gas < 0.5
func fahrbereit() -> bool: return not liegen()
## Alle Teile mit Balken und Preisen, das Schlimmste zuerst
func teile(m := "") -> Array[Dictionary]:
	var o: Array[Dictionary] = []; var kaputt := {}; for d: Dictionary in defekte(m): kaputt[d.slot] = d
	for s: String in _d.teile:
		o.append({slot = s, name = slot_name(s), zustand = zustand(s, m), defekt = kaputt.get(s, {}), selbst = kosten(s, "selbst", m), werkstatt = kosten(s, "werkstatt", m), geht_selbst = selbst_moeglich(s, m), wer = _d.teile[s][1], ersatzteile = ersatzteile(s, m)})
	o.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return (0.0 if p.defekt.is_empty() else -1.0) + p.zustand < (0.0 if q.defekt.is_empty() else -1.0) + q.zustand); return o

# ------------------------------------------------------------------------------------------------ Reparieren
func _im_slot(slot: String, m := "") -> Array: return (_fach_von(m).get("pannen", {}).get("liste", []) as Array).filter(func(e: Dictionary) -> bool: return def(e.id).slot == slot)
func selbst_moeglich(slot: String, m := "") -> bool: return _im_slot(slot, m).all(func(e: Dictionary) -> bool: return bool(def(e.id).reparatur.selbst))
func _preis(slot: String, m := "") -> float:
	var c := _fach_von(m); var t := katalogteil(str(c.get("pannen", {}).get("weg", {}).get(slot, c.get("parts", {}).get(slot, "")))); var serie := float(_d.teile.get(slot, [20])[0])
	return maxf(serie, minf(float(t.get("price", 0)) * 0.45, serie * 5.0 + 90.0))
## Euro. art = "selbst": nur Material (0, wenn das Ersatzteil im Regal liegt). "werkstatt": Material + Arbeitslohn
func kosten(slot: String, art := "werkstatt", m := "") -> int:
	var l := _im_slot(slot, m); var z := zustand(slot, m); if l.is_empty() and z > 0.97: return 0
	var teil := 0.0; var fest := 0.0; var minuten := 0.0
	for e: Dictionary in l:
		var r: Dictionary = def(e.id).reparatur; var k := 0.65 if int(e.stufe) == 1 else 1.0                       # frueh gekommen = billiger
		teil = maxf(teil, float(r.teil) * k); fest += float(r.fest); minuten += float(r.minuten) * k
	if l.is_empty(): teil = (1.0 - z) * 0.45; fest = 2.0; minuten = 8.0 + 14.0 * (1.0 - z)                          # nur Wartung
	var x := _preis(slot, m) * teil + fest
	if ersatzteile(slot, m) > 0: x = 0.0
	if art == "werkstatt": x += minuten / 60.0 * float(_d.stundenlohn) * (1.0 - clampf(rabatt, 0.0, 0.9))
	return maxi(1, roundi(x)) if x > 0.0 else 0
## Wie lange die Schraub-Handlung dauern soll (s)
func dauer(slot: String, art := "selbst", m := "") -> float:
	var mi := 10.0; for e: Dictionary in _im_slot(slot, m): mi = maxf(mi, float(def(e.id).reparatur.minuten))
	return clampf(2.2 + mi * (0.07 if art == "selbst" else 0.04), 2.5, 9.0)

func reparieren(slot: String, art := "werkstatt", m := "") -> bool:
	var c := _fach_von(m); if c.is_empty() or (_im_slot(slot, m).is_empty() and zustand(slot, m) > 0.97): return false
	if art == "selbst" and not selbst_moeglich(slot, m): _melde("Das geht nur in der Werkstatt", "Dafür muss der Motor auseinander. Die Spätschicht hilft dir.", "warn"); return false
	var preis := kosten(slot, art, m); var not_dienst := _im_slot(slot, m).any(func(e: Dictionary) -> bool: var x := def(e.id); return x.get("liegenbleiber", false) or int(x.schwere) == 3 or x.gruppe == "bremse")
	if not _zahle(preis, ("Reparatur: " if art == "werkstatt" else "Ersatzteil: ") + slot_name(slot), art == "werkstatt", not_dienst): return false
	if ersatzteile(slot, m) > 0: c.pannen.ersatz[slot] = int(c.pannen.ersatz[slot]) - 1
	_heile(c, slot, 1.0 if art == "werkstatt" else 0.95)
	if art == "werkstatt" and c.has("pannen"): c.pannen.gut = EINGESTELLT_KM
	if is_same(c, _conf): _rechne()
	_klang("schlagschrauber" if art == "werkstatt" else "teil_einbau"); _melde(slot_name(slot) + " ist wieder heil", "Sauber eingestellt. Er läuft jetzt sogar etwas besser." if art == "werkstatt" else "Selbst geschraubt.", "ok")
	if art == "werkstatt": _sprich("repariert")
	repariert.emit(slot); return true

func _heile(c: Dictionary, slot: String, z: float) -> void:
	if not c.has("zustand"): c.zustand = {}
	c.zustand[slot] = maxf(z, zustand(slot, str(c.get("bike", ""))) if _im_slot(slot, str(c.get("bike", ""))).is_empty() else 0.0)
	if not c.has("pannen"): return
	var f: Dictionary = c.pannen; f.liste = (f.liste as Array).filter(func(e: Dictionary) -> bool: return def(e.id).slot != slot)
	for x: Dictionary in _def:
		if x.slot != slot: continue
		f.n[x.id] = int(f.n.get(x.id, 0)) + 1; _rng.seed = hash([f.saat, x.id, int(f.n[x.id])]); f.schwelle[x.id] = snappedf(_rng.randf_range(0.78, 1.3), 0.001); f.last[x.id] = (1.0 - z) * 0.5
	if f.weg.has(slot):
		if is_same(c, _conf): _wieder_dran(slot)
		else: c.parts[slot] = f.weg[slot]; f.teile[slot] = f.weg[slot]; f.weg.erase(slot)
func _loesche(slot: String) -> void: _f.liste = (_f.liste as Array).filter(func(e: Dictionary) -> bool: return def(e.id).slot != slot)

func _zu_tun(nur_defekt: bool, m := "") -> Array:
	var o := []; for s: String in _d.teile: if not _im_slot(s, m).is_empty() or (not nur_defekt and zustand(s, m) < 0.8): o.append(s)
	return o
## Alles, was kaputt ist (nur_defekt = false: auch alles unter 80 %)
func kosten_alles(art := "werkstatt", nur_defekt := true, m := "") -> int:
	var x := 0; for s: String in _zu_tun(nur_defekt, m): x += kosten(s, art, m)
	return x
func reparieren_alles(art := "werkstatt", nur_defekt := true, m := "") -> bool:
	var gut := true; var war := stumm; var l := _zu_tun(nur_defekt, m)
	for s: String in l: stumm = true; if not reparieren(s, art, m): gut = false
	stumm = war; if gut and not l.is_empty(): _melde("Alles repariert", "%d Teile sind wieder in Ordnung." % l.size() if l.size() > 1 else slot_name(l[0]) + " ist wieder in Ordnung.", "ok"); _sprich("repariert")
	return gut

func ersatzteile(slot: String, m := "") -> int: return int(_fach_von(m).get("pannen", {}).get("ersatz", {}).get(slot, 0))
func preis_ersatzteil(slot: String, m := "") -> int: return maxi(2, roundi(_preis(slot, m)))
func teil_kaufen(slot: String, m := "") -> bool:
	var c := _fach_von(m); if not c.has("pannen") or not _d.teile.has(slot): return false
	if not _zahle(preis_ersatzteil(slot, m), "Ersatzteil: " + slot_name(slot), false): return false
	c.pannen.ersatz[slot] = ersatzteile(slot, m) + 1; _klang("kasse"); geaendert.emit(); return true

# ------------------------------------------------------------------------------------------------ Geld, Anschreiben, Abschleppen
func schulden() -> int: var g := _spiel(); return int(g.state.get("anschreiben", 0)) if g else 0
func _zahle(preis: int, text: String, kredit: bool, not_dienst := false) -> bool:
	if preis <= 0: return true
	var g := _spiel(); if g == null or not g.state.has("money"): return true
	if int(g.state.money) >= preis: _buche(-preis, text); return true
	if not kredit: _melde("Zu wenig Geld", "Das kostet %d Euro. Die Spätschicht schreibt auch mal an." % preis, "bad"); return false
	var bar := int(g.state.money); var rest := preis - bar
	if schulden() + rest > KREDIT and not not_dienst: _melde("Die Serviette ist voll", "Du hast schon %d Euro offen. Verdien erst ein bisschen was." % schulden(), "bad"); return false
	if bar > 0: _buche(-bar, text)
	g.state.anschreiben = schulden() + rest; _melde("Angeschrieben", "%d Euro stehen jetzt auf der Serviette." % schulden(), "money"); _sprich("anschreiben"); return true
func _buche(betrag: int, text: String) -> void:
	if is_inside_tree(): var k := get_tree().get_first_node_in_group("konto"); if k and k.has_method("merke"): k.merke(text, "werkstatt")
	_tilgt = true; _spiel().add_money(betrag); _tilgt = false
## Von jeder Einnahme geht ein Teil auf die Serviette
func _geld(_stand: int, d: int) -> void: if d > 3 and not _tilgt and schulden() > 0 and _bin_dran(): tilgen.call_deferred(mini(schulden(), ceili(d * TILGUNG)))
func _bin_dran() -> bool: return _von_hand or b and is_same(_spiel().player, b)
func tilgen(betrag: int) -> int:
	var g := _spiel(); var x := mini(mini(betrag, schulden()), int(g.state.get("money", 0))); if x <= 0: return 0
	g.state.anschreiben = schulden() - x; _buche(-x, "Serviette abbezahlt")
	if schulden() == 0: _melde("Schulden bezahlt", "Die Serviette der Spätschicht ist leer.", "ok")
	return x

## Stellplatz vor der Spaetschicht. Weiss die Karte es genauer, gilt die Karte (Zone "werkstatt")
func platz_werkstatt() -> Transform3D:
	var g := _spiel(); var w: Variant = g.get("world") if g else null
	if is_instance_valid(w) and w.get("sys") is Dictionary:
		var lm: Variant = w.sys.get("landmarks"); if is_instance_valid(lm) and lm.has_method("ort") and not (lm.ort("werkstatt") as Dictionary).is_empty(): return lm.spot("werkstatt")
	var o: Array = _d.abschleppen.ort; var p := Vector3(o[0], 0, o[1]); var geo := get_node_or_null("/root/Geo") if is_inside_tree() else null
	if geo and geo.has_method("height"): p.y = geo.height(p.x, p.z)
	return Transform3D(Basis(Vector3.UP, deg_to_rad(float(_d.abschleppen.yaw))), p)
func ort_werkstatt() -> Vector3: return platz_werkstatt().origin
func kosten_abschleppen() -> int:
	var km := 0.0; if b: var o := ort_werkstatt(); km = Vector2(b.global_position.x - o.x, b.global_position.z - o.z).length() / 1000.0
	return roundi((float(_d.abschleppen.grund) + km * float(_d.abschleppen.je_km)) * (1.0 - clampf(rabatt, 0.0, 0.9) * 0.5))
## Holt dich ab und stellt das Moped vor die Spaetschicht. Geht immer, notfalls auf Pump. Nur nicht, wenn die Polizei hinter dir her ist.
func abschleppen() -> bool:
	if b == null or not laeuft() or _anhaenger: return false
	if _gesucht > 0: _melde("Jetzt nicht", "Die Polizei ist hinter dir her. Da kommt keiner mit dem Transporter.", "warn"); return false
	if absf(b.st.speed) > 3.0: _melde("Erst anhalten", "Bleib stehen, dann holen sie dich ab.", "warn"); return false
	var preis := kosten_abschleppen(); if not _zahle(preis, "Abschleppen", true, true): return false
	var ui := get_tree().get_first_node_in_group("ui"); _anhaenger = true
	if ui and ui.has_method("abblende"): ui.abblende(_aufladen.bind(preis, ui))                # Bild kurz schwarz, dann steht das Moped da
	else: _aufladen(preis, null)
	return true
func _aufladen(preis: int, ui: Node) -> void:
	if ui and ui.has_method("schliesse_alle"): ui.schliesse_alle()
	_klang("staender"); var x := platz_werkstatt(); var war := stumm; stumm = true; if b.st.crashed: b.reset_upright()
	stumm = war; b.teleport(x.origin, x.basis.get_euler().y); _anhaenger = false
	if ui:                                                                        # noch ist das Bild dunkel: das Gelaende wird erst nachgeladen, so lange bleibt das Moped am Haken
		for i in 180:
			await get_tree().physics_frame; if not is_inside_tree() or b == null: return
			var q := PhysicsRayQueryParameters3D.create(x.origin + Vector3.UP * 1.5, x.origin - Vector3.UP * 1.5, 1, [b.get_rid()])
			var da := not b.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
			if da and i >= 6: b.teleport(x.origin, x.basis.get_euler().y); break
			if b.global_position.y < x.origin.y - 0.3: b.teleport(x.origin, x.basis.get_euler().y)
		for i in 12: await get_tree().physics_frame
	_melde("Abgeschleppt", "Dein Moped steht bei der Spätschicht. Kosten: %d Euro." % preis, "info"); _sprich("abschleppen")

# ------------------------------------------------------------------------------------------------ Notreparatur am Strassenrand
func _naechster() -> Dictionary:                                                     ## was man gerade flicken koennte: Liegenbleiber zuerst
	var o := {}; var bw := -1
	for e: Dictionary in _f.get("liste", []):
		if int(e.stufe) != 2: continue
		var x := def(e.id); var w := int(x.schwere) + (10 if x.get("liegenbleiber", false) else 0) + (5 if x.gruppe == "bremse" else 0); if w > bw: bw = w; o = e
	return o
## fuers HUD: {} oder {id, name, text, taste, fortschritt 0..1, sekunden}
func aktion() -> Dictionary:
	if b == null or _f.is_empty() or absf(b.st.speed) > 0.8 or b.st.crashed or b.st.airborne or not _zonen.is_empty(): return {}      # in einer Zone gehoert die Taste dem Laden
	var e := _naechster(); if e.is_empty(): return {}
	var x := def(e.id); return {id = x.id, name = x.name, text = x.notreparatur.text, taste = _taste(), fortschritt = fortschritt, sekunden = float(x.notreparatur.sekunden)}
func _flicken(dt: float) -> void:
	var a := aktion(); var drueckt: bool = b.input_enabled and InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren")
	if immer and (b.drive as Dictionary).has("flicken"): drueckt = bool(b.drive.flicken)
	if not drueckt: _losgelassen = true
	if a.is_empty() or not drueckt or not _losgelassen:
		if _flick != "": _flick = ""; fortschritt = 0.0; geaendert.emit()
		return
	if _flick != a.id: _flick = a.id; fortschritt = 0.0
	var alt := fortschritt; fortschritt += dt / float(a.sekunden)
	if floori(alt * float(a.sekunden) / 0.7) != floori(fortschritt * float(a.sekunden) / 0.7): _klang("ratsche", -4.0)
	if fortschritt >= 1.0: _losgelassen = false; _flick = ""; fortschritt = 0.0; notreparatur(a.id)
## Sofort flicken (Handy, Tests). Haelt jedes Mal etwas kuerzer, aber nie unter 3 km.
func notreparatur(id: String) -> bool:
	for e: Dictionary in _f.get("liste", []):
		if e.id != id or int(e.stufe) == 3: continue
		var x := def(id); var n := int(e.get("flick", 0)); var km := maxf(3.0, float(x.notreparatur.km) * pow(0.72, n)); if modus() == "locker": km = maxf(5.0, km)
		if int(e.stufe) == 1: _f.n[id] = int(_f.n.get(id, 0)) + 1
		e.flick = n + 1; e.stufe = 3; e.rest = km; e.start = km
		if x.get("weg", false): _wieder_dran(x.slot)
		if x.has("kuehlt_ab") and b: b.hitze = minf(b.hitze, 0.6)
		_rechne(); _klang("teil_einbau"); _melde("Notdürftig geflickt", "%s. Hält ungefähr %d km." % [x.name, roundi(km)], "ok"); _sprich("geflickt"); geflickt.emit(_info(e)); return true
	return false

## Schaden von aussen: menge 0..1 vom Teil, grund = Ursache aus defekte.json ("sturz", "vollgas" ...) oder freier Text
func schaden(slot: String, menge: float, grund := "") -> void:
	if _f.is_empty() or menge <= 0.0: return
	_conf.zustand[slot] = snappedf(clampf(zustand(slot) - menge * 0.7, 0.03, 1.0), 0.001); var hat := false; var l: Array = _def.filter(func(x: Dictionary) -> bool: return x.slot == slot)
	for x: Dictionary in l: if x.ursachen.has(grund): hat = true
	for x: Dictionary in l: if not hat or x.ursachen.has(grund): _f.last[x.id] = minf(float(_f.last.get(x.id, 0.0)) + menge, float(_f.schwelle.get(x.id, 1.0)) * 1.12)
	_f.ruhe = minf(_f.ruhe, 30.0); _rechne()
## Defekt gezielt setzen: stufe 1 Warnung, 2 kaputt
func bestrafe(id: String, stufe := 2) -> bool:
	var x := def(id); if x.is_empty() or _f.is_empty() or _aktiv_im_slot(x.slot): return false
	if not _f.schwelle.has(id): _schwelle(id)
	var e := {id = id, stufe = 1, rest = float(x.vorwarnzeit), start = float(x.vorwarnzeit), flick = 0}; _f.liste.append(e)
	if stufe == 2: _breche(e)
	else: _rechne(); _melde(slot_name(x.slot) + ": da stimmt was nicht", x.vorwarnung.text, "warn"); warnung.emit(_info(e))
	return true

# ------------------------------------------------------------------------------------------------ Licht, Klang, Sprueche
func _licht(dt: float) -> void:
	var st: RefCounted = b.st; var ohne: bool = faktor.licht < 0.45
	if ohne:
		if not _licht_gemerkt: _licht_gemerkt = true; _licht_war = st.headlight
		elif st.headlight: _licht_war = true; _hinweis_t -= dt; if _hinweis_t <= 0.0: _hinweis_t = 20.0; _melde("Das Licht bleibt aus", "Die Birne ist durchgebrannt.", "warn")
		st.headlight = false
	elif _licht_gemerkt and faktor.flackern <= 0.0: st.headlight = _licht_war; _licht_gemerkt = false
	if faktor.flackern > 0.0 and not ohne:
		if not _licht_gemerkt: _licht_gemerkt = true; _licht_war = st.headlight
		if _licht_war: st.headlight = _frng.randf() > float(faktor.flackern)
	_heck_aus = faktor.ruecklicht < 0.45 or (faktor.flackern_h > 0.0 and _frng.randf() < float(faktor.flackern_h))

func _process(dt: float) -> void:
	if b == null or _von_hand or not _an_war or _f.is_empty(): return
	if _heck_aus and b.visual and b.visual.get("mats") is Dictionary and b.visual.mats.has("licht_hinten"):           # Birne tot, Bremslicht hat einen eigenen Faden
		var br := 1.0 if b.st.brake_light else 0.0; (b.visual.mats.licht_hinten as ShaderMaterial).set_shader_parameter("an", br * 1.4)
		if b.visual.get("ruecklicht"): b.visual.ruecklicht.light_energy = br * 1.1
	if DisplayServer.get_name() != "headless": _geraeusch(dt); _rauchen(dt)

static var _sfx_s: GDScript
static func _sfx() -> GDScript:
	if _sfx_s == null: _sfx_s = load(SFX)
	return _sfx_s
func _schleife(n: String, an_: bool, vol: float, pitch: float) -> void:
	if not an_ and not _ton.has(n): return
	if not _ton.has(n): _ton[n] = _sfx().loop(n, self, -60.0)
	var p: AudioStreamPlayer3D = _ton[n]; if p == null: return
	p.volume_db = lerpf(p.volume_db, vol if an_ else -60.0, 0.15); p.pitch_scale = clampf(pitch, 0.3, 3.0); p.stream_paused = p.volume_db < -55.0
func _toene_aus() -> void:
	for n: String in _ton: if is_instance_valid(_ton[n]): _ton[n].queue_free()
	_ton.clear()
func _geraeusch(dt: float) -> void:
	var t := {}; for e: Dictionary in _f.liste: var x := def(e.id); if x.has("ton"): t[x.ton] = maxf(float(t.get(x.ton, 0.0)), [0.0, 0.45, 1.0, 0.3][int(e.stufe)])
	if t.is_empty() and _ton.is_empty(): return
	var v := absf(b.st.speed); var an_: bool = b.st.engine_on; var n: float = b.st.rpm / 6000.0; var am_boden: bool = b.st.contact_r
	_schleife("kette", t.has("kette") and v > 0.8 and am_boden, -7.0 + 9.0 * float(t.get("kette", 0.0)), 0.75 + v * 0.05)
	var kr := maxf(float(t.get("mahlen", 0.0)) * float(an_) * clampf(n, 0.2, 1.2), maxf(float(t.get("kratzen", 0.0)) * float(b.st.brake_r > 0.1 and v > 1.0), float(t.get("schleifen", 0.0)) * clampf(absf(b.st.lean) * 2.6 - 0.35, 0.0, 1.0) * float(v > 2.0)))
	_schleife("kratzen_metall", kr > 0.03, linear_to_db(maxf(kr, 0.01)) - 12.0, 0.45 + 0.5 * n if t.has("mahlen") else 0.8 + v * 0.02)
	_ton_t -= dt; if _ton_t > 0.0: return
	_ton_t = 0.2
	if t.has("ticken") and v > 1.2: _ton_t = clampf(1.83 / v, 0.13, 1.4); _klang("schalt_klack", -13.0 + 5.0 * float(t.ticken), 1.7)
	elif t.has("knattern") and an_ and b.st.load > 0.3: _ton_t = _frng.randf_range(0.09, 0.22); _klang("knall", -19.0 + 7.0 * float(t.knattern), _frng.randf_range(1.5, 2.1))
	elif t.has("knall") and an_ and b.st.rpm > 2600.0: _ton_t = _frng.randf_range(1.2, 5.0); _klang("knall", -9.0 + 7.0 * float(t.knall), _frng.randf_range(0.85, 1.15)); b.flamme = maxf(b.flamme, 0.35 * float(t.knall))
	elif t.has("zischen") and an_ and b.st.load > 0.25: _ton_t = 0.55; _klang("spraydose", -17.0 + 6.0 * float(t.zischen), _frng.randf_range(0.8, 1.2))
func _klang(n: String, vol := 0.0, pitch := 1.0) -> void:
	if stumm or b == null or not b.is_inside_tree() or DisplayServer.get_name() == "headless": return
	_sfx().go(n, null if n.begins_with("ui_") else b.global_position + Vector3(0, 0.4, 0), vol, pitch)
## Qualm: blau = verbrennt Oel (Kerze, Kolbenring, Simmerring), weiss = heiss gelaufen oder undicht. Kommt zur normalen Zweitakt-Fahne dazu.
func _rauchen(dt: float) -> void:
	var g := _spiel(); var w: Variant = g.get("world"); if not is_instance_valid(w) or not w.get("sys") is Dictionary or not is_instance_valid(w.sys.get("fx")): return
	var fx: Node = w.sys.fx; var st: RefCounted = b.st; var x: Transform3D = st.transform; var v: Vector3 = st.velocity; var r: float = faktor.rauch
	if faktor.schleift > 0.0 and st.contact_r and st.lean > 0.35 and v.length() > 3.0 and st.surface_r in ["asphalt", "concrete", "cobble"]:      # der Auspuff haengt rechts herunter
		_fz += dt * 9.0; if _fz >= 1.0: _fz = 0.0; fx.funken(x * Vector3(0.20, 0.07, 0.35), x.basis.z + Vector3.UP * 0.15, 4, 2.0 + v.length() * 0.3)
	if r < 0.05 or not st.engine_on: return
	if not is_instance_valid(_rohr): _rohr = b.visual.marker("fx_exhaust") if b.visual and b.visual.has_method("marker") else null
	var p: Vector3 = _rohr.global_position if is_instance_valid(_rohr) else x * Vector3(0.16, 0.30, 0.90); var u := clampf(st.rpm / maxf(st.rpm_max, 1000.0), 0.0, 1.2)
	var c := Color(0.27, 0.39, 0.72) if _rauchart == "blau" else Color(0.92, 0.93, 0.94); _rz += dt * r * (10.0 + 34.0 * clampf(st.load, 0.0, 1.0) + 14.0 * u + 3.0 * minf(v.length(), 12.0))
	_rz = minf(_rz, 4.0)
	while _rz >= 1.0:
		_rz -= 1.0; c.a = clampf((0.18 + 0.34 * r) * _frng.randf_range(0.6, 1.2), 0.05, 0.55)
		fx.rauch(p - v * dt * _frng.randf() + x.basis.z * 0.05, v * 0.20 + x.basis.z * (0.9 + 3.2 * u) + Vector3(_frng.randfn(0, 0.2), _frng.randfn(0.15, 0.15), _frng.randfn(0, 0.2)), _frng.randf_range(0.10, 0.17), c, _frng.randf_range(1.5, 3.0), 4.5)
		if _rauchart == "weiss" and _frng.randf() < 0.35: fx.rauch(x * Vector3(_frng.randf_range(-0.08, 0.08), 0.46, -0.12), v * 0.6 + Vector3.UP * 0.6, 0.07, Color(0.92, 0.93, 0.94, 0.26), 1.2, 5.0)

## Alles, was man beim Fahren nur spuert: Kette springt ueber, Lager ruettelt, Anlassversuche, Hinweis zum Schieben
func _liegen(dt: float) -> void:
	var m: RefCounted = b.motor; var v := absf(b.st.speed); _kick_t = maxf(0.0, _kick_t - dt)
	if m.ruecke != _ruecke: _ruecke = m.ruecke; b.rumble(0.45); b.crash.shake(b, 0.10); _klang("schalt_klack", 2.0, _frng.randf_range(0.6, 0.8))
	if faktor.ruettelt > 0.0 and b.st.engine_on: b.rumble(float(faktor.ruettelt) * clampf(b.st.rpm / 6000.0, 0.2, 1.0) * 0.6)
	var ei: float = b.wf.eiert * float(b.wf.contact) + b.wr.eiert * float(b.wr.contact); if ei > 0.0 and v > 2.0: b.rumble(clampf(ei * 60.0, 0.0, 0.5) * (0.5 + 0.5 * sin(b.wf.angle)))      # eierndes Rad im Lenker
	if not liegen() or b.st.crashed: _steht = 0.0; _schob = 0.0; return
	if v < 0.6 and _flick == "": _steht += dt
	if faktor.an < 0.5 and v < 0.6 and b._gas > 0.5 and _kick_t <= 0.0: _kick_t = 1.7; _klang("kick", -2.0, _frng.randf_range(0.92, 1.05))
	if v > 0.8 and v < 3.2 and b._gas > 0.5: _schob += dt; if _schob > 2.5: _schob = -90.0; _sprich("schieben")
	if _steht > 7.0 and _steht < 100.0: _steht = 100.0; b._hinweis("schieben", 3, "Keine Lust zu schrauben?", "Gas halten = schieben. Oder ruf mit dem Handy [%s] die Spätschicht, die holt dich ab." % b._taste("handy"))

func _melde(titel: String, text: String, art: String) -> void:
	if stumm or not is_inside_tree(): return
	var ev := get_node_or_null("/root/Events"); if ev: ev.toast.emit(titel, text, art)
## Spruch zur Lage. Leonie nur, wenn sie hinten drauf sitzt; die Crew nur, wenn man sie schon kennt. Nichts wiederholt sich so schnell.
func _sprich(gruppe: String) -> void:
	if stumm or _sagt_t > 0.0 or not is_inside_tree(): return
	var kennt := kennt_werkstatt(); var leonie: bool = b != null and b.has_passenger
	var l: Array = (_d.texte.get(gruppe, []) as Array).filter(func(t: Array) -> bool: return not t[1] in _gesagt and (leonie if t[0] == "Leonie" else kennt))
	if l.is_empty(): return
	var t: Array = l[_frng.randi() % l.size()]; _gesagt.append(t[1]); if _gesagt.size() > 40: _gesagt.pop_front()
	_sagt_t = 14.0; var ev := get_node_or_null("/root/Events"); if ev: ev.say.emit(t[0], t[1], clampf(1.6 + str(t[1]).length() * 0.055, 2.5, 6.5))
func kennt_werkstatt() -> bool:
	var g := _spiel(); if g == null: return false
	var s: Variant = g.state.get("spaetschicht", {}); return s is Dictionary and bool(s.get("entdeckt", s.get("gefunden", false))) or bool(g.state.get("werkstatt_entdeckt", false))
