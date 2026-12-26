extends Node
## GELD VERDIENEN – Zentrale. Auftragsbrett, laufender Auftrag, Ruf, Serie. Haelt die Untermodule als Kinder.
## Einbau: main.gd ruft wie bei missions   mod.jobs = _mk("jobs", true); mod.jobs.build(world)
## Finden:  get_tree().get_first_node_in_group("jobs")   (Gruppen: jobs, konto, kunden, markt, wetten, sponsoren, tagesauftrag, betrieb, sammeln, spaet)
##
## FUER DIE OBERFLAECHE (das Handy nimmt am einfachsten handy_api.gd, dort steht alles gesammelt)
##   board() -> Array[Dictionary]   {id, art, titel, text, lohn, km, zeit, schwer (1..3), ort: Vector2, dabei: bool, braucht: String, halte, kunde, symbol, farbe: Color, art_name, wunsch, crew ("" oder toni|jessi|olaf), vertrauen}
##   accept(id) -> bool · cancel() (kostet nichts, nur der Lohn ist weg) · level / ruf / serie · stufe_name() · uebersicht() · meldung (letzter Grund, wenn etwas false liefert)
##   current: Dictionary            leer = kein Auftrag. Sonst laufend frisch:
##       {id, art, titel, text, symbol, farbe, lohn, ort / ziel: Vector2, ziel_name, schritt, schritte, typ (abholen|liefern|werfen|foto|durch), hinweis, zeit_rest (s, -1 = laeuft noch nicht), zeit,
##        zustand .4..1, waerme 0..1 oder -1, kalt: bool (waerme = wie viel Eis noch da ist), auffall 0..1 oder -1 (heimliche Fuhre), rest_m, strecke: PackedVector2Array, wunsch, fuellung 0..1, ware, blockiert}
##       Ist die Zeit um, laeuft der Auftrag weiter (zeit_rest = -1). Ein Auftrag endet nur am letzten Halt oder mit cancel().
##   letztes: Dictionary            Abrechnung {titel, sterne, zeilen: [[Text, Betrag]], summe, ruf, spruch, wer}
## SIGNALE  changed (Brett/Auftrag/Ruf hat sich geaendert) · finished(id, lohn, sterne) · failed(id, grund)
## Dasselbe geht auch als Events.mission_started/updated/ended hinaus, erkennbar an data.quelle == "jobs".
signal changed
signal finished(id: String, lohn: int, sterne: int)
signal failed(id: String, grund: String)

const W := preload("res://scripts/jobs/wirtschaft.gd")
const Arten := preload("res://scripts/jobs/arten.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Weg := preload("res://scripts/jobs/weg.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
const TEILE := {konto = "konto", kunden = "kunden", markt = "markt", wetten = "wetten", sponsoren = "sponsoren", tagesauftrag = "tagesauftrag", betrieb = "betrieb", sammeln = "sammeln", spaet = "spaet"}
## Alle eigenen Shader gleich beim Laden holen, nicht mitten im Spiel: spart Ruckler. (Beim Entwickeln blieb Godot ein paar Mal beim ersten Bild stehen, vermutlich weil ein neuer Shader und viele Pipelines gleichzeitig dran waren. Nicht sicher geklaert.)
const SHADER := [preload("res://scripts/jobs/alt.gdshader"), preload("res://scripts/jobs/ding.gdshader")]
const VERSION := 1
const TAGESZEIT := [[0.0, "Nacht"], [5.0, "Früh"], [9.0, "Vormittag"], [12.0, "Mittag"], [15.0, "Nachmittag"], [18.0, "Abend"], [22.0, "Spät"]]
const TAG_SEK := 2880.0                    ## echte Sekunden je Spieltag, falls sonst niemand die Uhr stellt
const RING := 9.0                          ## Radius der Haltepunkte (m): beide Fahrspuren, und 15 m lang. Wer mit 45 km/h ankommt und dann voll bremst, steht drin
const RING_F := 6.5                        ## so nah gibt [F] sofort ab (weiter weg gehoert die Taste dem Absteigen, siehe zufuss.gd)
const HALT_V := 4.0                        ## m/s: langsamer als 14 km/h zaehlt als anhalten
const RESERVE := 75.0                     ## s im Zeitlimit fuer einmal falsch abbiegen, zweimal anhalten und einen Sturz
const HALT_S := .45                        ## so lange (s)
const ORTE := {haendler = Vector2(-270, 1240), spaet = Vector2(518, -1219)}      ## spaet = vor dem Tor des weissen Schuppens (gleicher Punkt wie beim Abschleppen)
const WURF := 3.0                          ## so viele Meter darf die Zeitung daneben landen und zaehlt noch voll
const DURCH := 16.0                        ## Radius der Kontrollpunkte (m)
const PLATZ := {ohne = 1, stock = 2, sissybar = 2, koffer = 3, lieferbox = 5}
const PLATZ_NAME := {2: "Gepäckträger", 3: "Koffer oder Lieferbox", 4: "Lieferbox", 5: "Lieferbox"}
## Schaden gibt es nur beim Sturz (auch: gegen Mauer oder Auto) und wenn man hart aus grosser Hoehe landet. NIE aus der Beschleunigung des Mopeds rechnen:
## st.velocity ist der Schwerpunkt, und der sackt beim Einlenken mit A/D mit 4 bis 5 g ab (die Raeder: unter 1 g). Bis 0.2.0 ging davon jede Ware kaputt.
const HART := 6.5                          ## m/s senkrecht beim Aufsetzen: 1 m Sprung = 4,4, hier sind es gut 2 m
const BODEN := .40                         ## weniger heil wird die Ware nie
const RUHE := 6.0                          ## s ab dem Weiterfahren: was so kurz nacheinander passiert, ist ein Unfall und kostet nur einmal
const WARM := 1.75                         ## so viele Zeitlimits, bis alles kalt ist. Bis zum Ende der Zeit bleibt es warm genug fuer 5 Sterne

var current: Dictionary = {}
var letztes: Dictionary = {}
var meldung := ""
var level: int:
	get: return W.stufe_von(ruf)
var ruf: int:
	get: return int(z().get("ruf", 0))
var serie: int:
	get: return int(z().get("serie", 0))
var tag: int:
	get: return int(z().get("tag", 1))
var stunde: float:
	get: return float(Game.state.get("hour", 12.0))

var konto: Node; var kunden: Node; var markt: Node; var wetten: Node; var sponsoren: Node; var tagesauftrag: Node; var betrieb: Node; var sammeln: Node; var spaet: Node
var gesucht := 0                           ## Fahndungsstufe (Events.wanted_changed)
var _blick := 0.0                          ## Verdacht der Streife (Events.police_seen)
var world: Node3D
var taste := false                         ## "interagieren" in diesem Takt gedrueckt (oder aktion() gerufen)
var foto := false
var _taste := false; var _foto := false
var _ref: Variant = null
var _brett: Array[Dictionary] = []; var _alt: Array[Dictionary] = []; var _brett_key := ""
var _merk := {}; var _merk_key := ""; var _budget := -1; var _fehlt := false
var _marken: Array[Node3D] = []
var _fracht: Node3D
var _halt_t := 0.0; var _hud_t := 0.0; var _ruhe := 0.0; var _landung: Variant = null
var _w := {}                               ## Beobachtung fuer Sonderwuensche
var _fremd := false                        ## Missionen-Modul hat gerade etwas laufen
var _leih_an := false
var _last_kg := 0.0
var _uhr_t := 0.0; var _uhr_ich := false; var _std_alt := -1.0; var _uhr_sende := 0.0; var _gespielt := 0.0
var _melden_wartet := false
var _papier: Array = []
var _weg := Weg.new()
var _spieler: Variant = null
var _menue := false

# ------------------------------------------------------------------ Aufbau
func _init() -> void: add_to_group("jobs")
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	for k: String in TEILE:
		var p := "res://scripts/jobs/%s.gd" % TEILE[k]
		if not ResourceLoader.exists(p): continue
		var n: Node = load(p).new(); n.name = k; n.set("j", self); n.add_to_group(k); set(k, n); add_child(n)
	Events.crash.connect(_sturz); Events.time_changed.connect(_zeit); Events.bike_config_changed.connect(_moped_gewechselt)
	Events.wanted_changed.connect(func(n: int): gesucht = n); Events.police_seen.connect(func(x: float): _blick = x)
	Events.mission_started.connect(func(d: Dictionary): if d.get("quelle", "") != "jobs": _fremd = true; _marken_sichtbar(false))
	Events.mission_ended.connect(func(d: Dictionary, _ok: bool): if d.get("quelle", "") != "jobs": _fremd = false; _marken_sichtbar(true))

func build(w: Node3D = null) -> void:
	const ZL := preload("res://scripts/core/zeitlinie.gd"); world = w; ZL.notiz("jobs Strecken"); Strecke.netz(); await ZL.atmen(self)
	for k: String in TEILE:
		var n: Node = get(k); if n and n.has_method("build"): ZL.notiz("jobs " + k); n.build(w); await ZL.atmen(self)          # in Pruefstaenden wartet hier nichts
	_pruefe_stand()

## Unser Teil des Spielstands (immer JSON-sauber: nur Zahlen, Texte, Listen, Woerterbuecher)
func z() -> Dictionary:
	if not Game.state is Dictionary: return {}
	if not Game.state.has("jobs") or not Game.state.jobs is Dictionary: Game.state.jobs = {v = VERSION, ruf = 0, serie = 0, tag = 1, brett = {}, lauf = {}, stat = {}}
	var s: Dictionary = Game.state.jobs
	if int(s.get("v", 0)) != VERSION:
		for k: String in {ruf = 0, serie = 0, tag = 1, brett = {}, lauf = {}, stat = {}}: if not s.has(k): s[k] = {ruf = 0, serie = 0, tag = 1, brett = {}, lauf = {}, stat = {}}[k]
		s.v = VERSION
	return s
func fach(name_: String, def: Dictionary) -> Dictionary:
	var s := z()
	if not s.has(name_) or not s[name_] is Dictionary: s[name_] = def.duplicate(true)
	var f: Dictionary = s[name_]
	for k: String in def: if f.get(k) == null or def[k] is Array and not f[k] is Array or def[k] is Dictionary and not f[k] is Dictionary: f[k] = def[k].duplicate(true) if def[k] is Dictionary or def[k] is Array else def[k]
	return f
func zaehl(k: String, n := 1.0) -> void: var s: Dictionary = fach("stat", {}); s[k] = float(s.get(k, 0.0)) + n

func _pruefe_stand() -> void:
	if is_same(_ref, Game.state): return
	var s: Variant = Game.state.get("jobs"); if s is Dictionary:                        # halb kaputter Stand: fehlende Faecher neu anlegen
		for k: String in ["brett", "lauf", "stat"]: if not s.get(k) is Dictionary: s[k] = {}
		for k: String in ["ruf", "serie", "tag"]: if not (s.get(k) is float or s.get(k) is int): s[k] = 1 if k == "tag" else 0
	_ref = Game.state; _brett_key = ""; _alt.clear(); _aufraeumen(); current = {}; _fremd = false; _std_alt = stunde; z()
	for k: String in TEILE: var n: Node = get(k); if n and n.has_method("neu_laden"): n.neu_laden()
	var l: Dictionary = z().get("lauf", {})
	if l.is_empty(): melden(); return
	if not _heil(l): z().lauf = {}; Events.toast.emit("Auftrag beendet", "Dein letzter Auftrag war nicht mehr gültig. Es gibt keinen Abzug.", "info"); melden(); return
	_weiter()

func _heil(l: Dictionary) -> bool:
	if not Arten.ARTEN.has(l.get("art", "")) or not l.get("stopps") is Array or (l.stopps as Array).is_empty(): return false
	if int(l.get("i", 0)) >= l.stopps.size() or not l.has("id") or not l.has("lohn"): return false
	for s: Variant in l.stopps: if not s is Dictionary or not s.get("ort") is Array or (s.ort as Array).size() != 2: return false
	return true

func melden() -> void:
	if _melden_wartet: return
	_melden_wartet = true; _melden_jetzt.call_deferred()
func _melden_jetzt() -> void: _melden_wartet = false; changed.emit()

# ------------------------------------------------------------------ Uhr
func _zeit(h: float) -> void:
	if not _uhr_ich: _uhr_t = 0.0
	if _std_alt >= 0.0 and h < _std_alt - 6.0 and is_same(_ref, Game.state): _neuer_tag()
	_std_alt = h

func _neuer_tag() -> void:
	var s := z()
	# Uhr-Trick (schlafen, vorspulen) bringt nichts: Tageseinkommen gibt es nur anteilig zur wirklich gespielten Zeit
	var gespielt := _gespielt; _gespielt = 0.0
	s.tag = int(s.tag) + 1; _brett_key = ""
	for k: String in TEILE: var n: Node = get(k); if n and n.has_method("neuer_tag"): n.neuer_tag(clampf(gespielt / (TAG_SEK * .5), 0.0, 1.0))
	melden()

## Laeuft die Spieluhr 90 s lang nicht, stellt sie dieses Modul selbst weiter (sonst gaebe es nie Morgen und Brötchen).
func _uhr(dt: float) -> void:
	_gespielt += dt; _uhr_t += dt
	if not is_equal_approx(stunde, _std_alt) and _std_alt >= 0.0 and not _uhr_ich: _zeit(stunde); _uhr_t = 0.0
	if _uhr_t < 90.0: return
	var h := stunde + dt * 24.0 / TAG_SEK; _uhr_sende += dt
	Game.state.hour = fposmod(h, 24.0)
	if h >= 24.0 or _uhr_sende > 5.0: _uhr_sende = 0.0; _uhr_ich = true; Events.time_changed.emit(float(Game.state.hour)); _uhr_ich = false
	else: _std_alt = stunde

func tageszeit() -> int:
	var i := 0; for k in TAGESZEIT.size(): if stunde >= TAGESZEIT[k][0]: i = k
	return i

# ------------------------------------------------------------------ Ausruestung
func gepaeck() -> String:
	if Game.state.is_empty(): return "stock"
	return str(W.teil(str((Game.config().get("parts", {}) as Dictionary).get("gepaeck", ""))).get("visual", "stock"))
func platz() -> int: return int(PLATZ.get(gepaeck(), 2))

# ------------------------------------------------------------------ Auftragsbrett
func board() -> Array[Dictionary]: _budget = -1; return _brett_holen()
## Wird die Tageszeit gewechselt, baut takt() das neue Brett haeppchenweise (ein Angebot je Bild), damit nichts ruckelt.
func _brett_holen() -> Array[Dictionary]:
	if Game.state.is_empty(): return []
	var tz := tageszeit(); var cr := _crew_key(); var key := "%d-%d-%d-%d-%s-%s" % [tag, tz, level, platz(), cr, str(z().brett.get("weg", {}))]
	if key != _brett_key:
		var b: Dictionary = z().brett
		if int(b.get("tag", 0)) != tag or int(b.get("tz", -1)) != tz: _alt = _brett; z().brett = {tag = tag, tz = tz, weg = {}}
		key = "%d-%d-%d-%d-%s-%s" % [tag, tz, level, platz(), cr, str(z().brett.weg)]
		var kk := "%d-%d-%d-%s-%s" % [tag, tz, level, gepaeck(), cr]
		if kk != _merk_key: _merk_key = kk; _merk.clear(); _halb.clear()
		_fehlt = false; var neu_ := _baue_brett(tz); if spaet and not _fehlt: neu_.append_array(spaet.angebote(tz))
		if _fehlt: return _brett                                     # noch nicht fertig, naechstes Bild weiter
		_brett_key = key; _brett = neu_; if _budget >= 0: melden()       # neues Brett von selbst: Handy darf neu zeichnen
	return _brett
## Angebot mit Gedaechtnis. Ist das Haeppchen fuer dieses Bild verbraucht, kommt {} und _fehlt wird wahr.
func ang(a: String, saat: int, id: String, kurz := false) -> Dictionary:
	var k := "%s/%s" % [a, id]
	if not _merk.has(k):
		if _budget == 0: _fehlt = true; return {}
		var h: Dictionary = _halb.get(k, {}); h.einzeln = _budget > 0; _budget -= 1; var o := angebot(a, saat, id, kurz, h)
		if h.has("warten"): h.erase("warten"); _halb[k] = h; _fehlt = true; return {}          # Ort hat nicht gepasst: naechster Versuch im naechsten Schritt
		_halb.erase(k); _merk[k] = o
	return _merk[k]
var _halb := {}                            ## angefangene Angebote: {r = Wuerfel, v = naechster Versuch}
func _crew_key() -> String: return "" if spaet == null or not spaet.entdeckt() else "%d%d%d" % [spaet.stufe("toni"), spaet.stufe("jessi"), spaet.stufe("olaf")]

func _baue_brett(tz: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []; var weg: Dictionary = z().brett.weg; var r := RandomNumberGenerator.new(); r.seed = hash("%d/%d" % [tag, tz])
	var h0: float = TAGESZEIT[tz][0]; var h1: float = TAGESZEIT[tz + 1][0] if tz + 1 < TAGESZEIT.size() else 24.0
	var pool := Arten.liste(level, (h0 + h1) * 0.5)
	if tz == 0: pool = ["pizza", "doener", "burger", "eilkurier"].filter(func(a): return int(Arten.ARTEN[a].stufe) <= level)   # nachts haben nur Imbiss und Notdienst offen
	var je := {}; var n := clampi(4 + (1 if level >= 2 else 0) + (1 if level >= 4 else 0), 4, 6); var folge := []
	while folge.size() < n + 26:
		var p := pool.duplicate()
		for k in p.size(): var m := r.randi_range(k, p.size() - 1); var t: Variant = p[k]; p[k] = p[m]; p[m] = t
		folge.append_array(p)
	var pl := platz(); var zu_gross := 0; var k := 0
	for i in n:
		var g := int(weg.get(str(i), 0)); var a_neu := {}
		while a_neu.is_empty() and k < folge.size() and not _fehlt:
			var a: String = folge[(k + g * 5) % folge.size()]; k += 1
			var d := Arten.art(a); if int(je.get(a, 0)) >= 2: continue      # nie dreimal dasselbe
			if int(d.platz) > pl:
				if zu_gross >= 1: continue
				zu_gross += 1                                        # ein Angebot als Anreiz: "dafuer brauchst du eine Lieferbox"
			a_neu = ang(a, hash("%d/%d/%d/%d" % [tag, tz, i, g]), "A%d-%d-%d-%d" % [tag, tz, i, g], i == 0 and level <= 2)
			if out.any(func(o: Dictionary): return o.titel == a_neu.get("titel", "")): a_neu = {}
		if not a_neu.is_empty(): out.append(a_neu); je[a_neu.art] = int(je.get(a_neu.art, 0)) + 1
	return out

## Einen Auftrag erzeugen. {} wenn die Karte nichts Passendes hergibt.
## halb.einzeln: nur eine Wegsuche je Aufruf (kostet ein paar ms); halb.warten sagt, dass es weitergeht
func angebot(a: String, saat: int, id: String, kurz := false, halb := {}) -> Dictionary:
	var d := Arten.art(a); if d.is_empty(): return {}
	var r: RandomNumberGenerator = halb.get("r"); var ab := int(halb.get("v", 0))
	if r == null: r = RandomNumberGenerator.new(); r.seed = saat
	for versuch in range(ab, 22 if kurz else 10):
		if versuch > ab and halb.get("einzeln", false): halb.r = r; halb.v = versuch; halb.warten = true; return {}
		var st: Array = halb.get("st", []); halb.erase("st")
		if st.is_empty(): st = _stopps(a, d, r)
		if st.is_empty(): continue
		var orte := []; for s: Dictionary in st: orte.append(Vector2(s.ort[0], s.ort[1]))
		if halb.get("einzeln", false) and orte.size() > 3:          # viele Halte: je Aufruf zwei Teilwege suchen (Strecke merkt sie sich), am Ende nur noch zusammenzaehlen
			var b := int(halb.get("b", 0)); halb.erase("b")
			if b < orte.size() - 1:
				for q in range(b, mini(b + 2, orte.size() - 1)): Strecke.route(orte[q], orte[q + 1])
				halb.b = b + 2; halb.st = st; halb.r = r; halb.v = versuch; halb.warten = true; return {}
		var weg := Strecke.kette(orte); var km: float = weg.m * .001
		if not weg.ok or km < float(d.km[0]) or km > float(d.km[1]) + (1.2 if st.size() > 4 else 0.0): continue
		if kurz and versuch < 16 and km > maxf(1.1, float(d.km[0]) * 1.25): continue                       # fuer Neulinge ist immer etwas in der Naehe dabei
		var ziele := st.size() - (0 if d.has("foto") else 1) - _punkte(st); var halt_s := 1.5 if d.has("werfen") else (9.0 if d.has("foto") else W.HALT)
		var sek: float = weg.sek * W.MENSCH + halt_s * ziele
		var minuten := (sek + W.ANFAHRT + (W.HALT if not d.has("foto") else 0.0)) / 60.0
		var lohn := W.rund(W.rate(level) * minuten * float(d.f))
		var crew := str(d.get("crew", "")) if d.has("spaet") else ""; var kunde: String = Arten.KUNDEN[r.randi() % Arten.KUNDEN.size()]; var wunsch := ""; var worte_k := kunde
		if crew != "" and spaet: kunde = str(spaet.LEUTE[crew].name); if spaet.stufe(crew) >= 3: lohn = W.rund(lohn * 1.06)      # wer dazugehoert, verdient auch besser
		if d.has("wuensche"): wunsch = str(d.wuensche[r.randi() % (d.wuensche as Array).size()])
		elif not d.has("spaet") and not d.has("werfen") and not d.has("foto") and not d.has("leih") and r.randf() < .45:
			var wl: Array = ["leise", "hupe"] if float(d.get("vorsicht", 0)) > .5 or a in ["broetchen", "blumen"] else (["wheelie", "leise", "hupe", "flott"] if level > 1 else ["leise", "hupe", "flott", "wheelie"])
			wunsch = wl[r.randi() % wl.size()]; if wunsch == "wheelie" and Dyno.wh_kraft(Game.config()) < Dyno.HAELT: wunsch = "hupe"      # nur, was das eigene Moped auch kann
		var leih := ""; var um := {}
		if d.has("umbau") and spaet: um = spaet.umbau(r); leih = um.bike
		elif d.has("leih"):
			var m := W.mopeds().filter(func(b: String): return b != Game.state.get("current", "")); if m.is_empty(): m = W.mopeds()
			leih = m[r.randi() % m.size()]
		var worte := {n = ziele, k = worte_k, s = st[-1].name, m = W.moped_name(leih) if leih != "" else "Maschine"}
		var tl: Array = d.titel; if ziele < 2: tl = tl.filter(func(t: String): return not t.begins_with("{n}") or a == "getraenke")
		if tl.is_empty(): tl = d.titel
		var text := Arten.setze(str(d.text[r.randi() % d.text.size()]), worte).replace("[F]", "[%s]" % Eingabe.label("interagieren")).replace("[P]", "[%s]" % Eingabe.label("foto"))
		return {id = id, art = a, art_name = d.name, titel = Arten.setze(str(tl[r.randi() % tl.size()]), worte), text = text, lohn = lohn, km = snappedf(km, .1), zeit = roundf(weg.sek * W.MENSCH * float(d.eile) + halt_s * 1.6 * ziele + RESERVE), flott = roundf(weg.sek * W.MENSCH * 1.1 + halt_s * 1.2 * ziele + 12.0),
			schwer = int(d.schwer), ort = orte[0], halte = ziele, kunde = kunde, wunsch = wunsch, crew = crew, vertrauen = int(d.get("vertrauen", 0)), leih_teile = um.get("parts", {}), vziel = int(um.get("vziel", 0)), symbol = d.symbol, farbe = Color(str(d.farbe)), leih = leih, platz = int(d.platz), dabei = int(d.platz) <= platz(), braucht = "" if int(d.platz) <= platz() else str(PLATZ_NAME.get(int(d.platz), "Gepäckträger")), stopps = st}
	return {}

static func _punkte(st: Array) -> int: return st.reduce(func(n: int, s: Dictionary): return n + (1 if s.typ == "durch" else 0), 0)
func _ort_suche(wort: String, r: RandomNumberGenerator) -> Vector2:
	if ORTE.has(wort): return ORTE[wort]
	var t := []; for q: Array in Geo.map.pois: if wort.to_lower() in str(q[0]).to_lower(): t.append(Vector2(q[2], q[3]))
	return t[r.randi() % t.size()] if t.size() > 0 else Vector2.INF

func _stopps(a: String, d: Dictionary, r: RandomNumberGenerator) -> Array:
	var out := []; var von: Array = d.von; var letzter := Vector2.INF; var ziele := r.randi_range(int(d.halte[0]), int(d.halte[1]))
	if gepaeck() == "lieferbox" and d.has("heiss") and not d.has("kalt"): ziele += r.randi_range(0, 2)
	elif platz() >= 3 and a == "paket": ziele += r.randi_range(0, 1)
	if von.size() > 0:
		var q := _ort_suche(von[r.randi() % von.size()], r); if q == Vector2.INF: return []
		var h := Strecke.halt(q, 130.0); if h.is_empty(): return []
		letzter = h.ort; out.append({typ = "abholen", ort = [snappedf(h.ort.x, .01), snappedf(h.ort.y, .01)], haus = [q.x, q.y], name = str(d.abholen)})
	if d.has("werfen"): return _zeitungen(out, ziele, letzter, d, r)
	if d.has("durch"):                                       # Probefahrt: zwei Kontrollpunkte, die nicht nebeneinander liegen
		var l: Array = (d.durch as Array).duplicate(); var n := 0
		while n < 2 and not l.is_empty():
			var w: String = l[r.randi() % l.size()]; l.erase(w); var q := _ort_suche(w, r); if q == Vector2.INF: continue
			var h := Strecke.naechste(q, 90.0, true); if h.is_empty() or letzter.distance_to(h.pos) < 280.0 or not im_rand(h.pos): continue
			letzter = h.pos; n += 1; out.append({typ = "durch", ort = [snappedf(letzter.x, .01), snappedf(letzter.y, .01)], haus = [q.x, q.y], name = _poi_text(w)})
		if n < 2: return []
	var nach: Array = (d.get("nach", [""]) as Array).duplicate()
	for i in ziele:
		var h := {}; var name_ := ""
		var wort: String = nach[r.randi() % nach.size()]
		if d.has("foto") or (nach.size() > 2 and wort != ""): nach.erase(wort)
		if wort != "":
			var q := _ort_suche(wort, r); if q == Vector2.INF: continue
			h = Strecke.halt(q, 130.0, not d.has("foto")); name_ = _poi_text(wort)
		else:
			h = _haus(r, letzter, 60.0 if i > 0 else 350.0, 750.0 if i > 0 else float(d.km[1]) * 900.0); name_ = str(h.get("name", ""))
		if h.is_empty() or (letzter != Vector2.INF and letzter.distance_to(h.ort) < 45.0): return []
		letzter = h.ort
		var s := {typ = "foto" if d.has("foto") else "liefern", ort = [snappedf(h.ort.x, .01), snappedf(h.ort.y, .01)], haus = [snappedf(h.haus.x, .01), snappedf(h.haus.y, .01)], name = name_}
		out.append(s)
	return out if out.size() >= (1 if d.has("foto") else 2) else []

func _poi_text(w: String) -> String:
	return {"haendler": "Zweirad-Händler, Finkenweg", "spaet": "Schuppen am McDonald's", "McDonald's": "McDonald's an der A8", "Sportzentrum Wanne": "Sportzentrum Wanne", "Krämer": "Reitsporthaus-Parkplatz", "Schlegler Schloß": "Schleglerschloss", "Evangelische Stadtkirche": "Stadtkirche", "Graevenitz": "Graevenitz'sches Schloss", "Justizvollzugsanstalt": "Mauer der JVA", "Hangsofa": "Bank über den Reben", "Feuerwehr Heimsheim": "Feuerwehr", "Vereinsgaststätte": "Vereinsheim", "Tuna Automobile": "Autowerkstatt, Römerstraße", "Völter": "Autohaus, Jakob-Hornung-Straße", "Esso": "Tankstelle an der A8", "tankpool24": "Lkw-Tankstelle", "Reitturniergelände": "Reitturnierplatz", "Kindergarten Lailberg": "Kindergarten Lailberg"}.get(w, w)

func _haus(r: RandomNumberGenerator, um: Vector2, dmin: float, dmax: float) -> Dictionary:
	var l: Array = Geo.map.addr
	for k in 60:
		var q: Array = l[r.randi() % l.size()]; var p := Vector2(q[2], q[3]); var e := p.distance_to(um) if um != Vector2.INF else dmin
		if e < dmin or e > dmax: continue
		var h := Strecke.halt(p, 45.0); if h.is_empty() or not h.art in ["residential", "living_street", "service", "secondary"]: continue
		if h.art == "secondary" and h.breite > 9.0: continue
		if im_rand(h.ort): return h
	return {}
func im_rand(p: Vector2) -> bool: return absf(p.x) < 1500.0 and absf(p.y) < 2010.0

## Zeitungen: Haeuser derselben Strasse hintereinander, nah an der Fahrbahn
func _zeitungen(out: Array, n: int, start: Vector2, d: Dictionary, r: RandomNumberGenerator) -> Array:
	var erst := _haus(r, start, 200.0, float(d.km[1]) * 700.0)
	if erst.is_empty(): return []
	var strasse := ""; var l := []
	for q: Array in Geo.map.addr: if Vector2(q[2], q[3]).distance_to(erst.haus) < 2.0: strasse = str(q[0])
	for q: Array in Geo.map.addr:
		if str(q[0]) != strasse: continue
		var p := Vector2(q[2], q[3]); var h := Strecke.halt(p, 26.0)
		if h.is_empty() or not h.art in ["residential", "living_street", "secondary", "tertiary"]: continue
		var t := Strecke.tuer(p, h.ort); var e: float = t.distance_to(h.ort)
		if e > 2.0 and e < 15.0: l.append([h, t])
	if l.size() < 4: return []
	# vom Startpunkt aus der Reihe nach, mindestens 26 m Abstand
	var hier := start; var i := 0
	while i < n and l.size() > 0:
		var b := -1; var bd := INF
		for k in l.size(): var e: float = hier.distance_to(l[k][0].ort); if e < bd: bd = e; b = k
		var h: Dictionary = l[b][0]; var t: Vector2 = l[b][1]; l.remove_at(b)
		if i > 0 and h.ort.distance_to(hier) < 26.0: continue
		if i > 0 and bd > 320.0: break
		hier = h.ort; i += 1; out.append({typ = "werfen", ort = [snappedf(h.ort.x, .01), snappedf(h.ort.y, .01)], haus = [snappedf(t.x, .01), snappedf(t.y, .01)], name = strasse})
	return out if out.size() >= 5 else []

# ------------------------------------------------------------------ Annehmen, abbrechen
func _nein(t: String) -> bool: meldung = t; Events.toast.emit("Geht nicht", t, "warn"); return false
func accept(id: String) -> bool:
	if not z().lauf.is_empty(): return _nein("Du hast schon einen Auftrag. Bring ihn erst zu Ende oder brich ihn ab.")
	if _fremd: return _nein("Mach erst deine Mission fertig.")
	if wetten and wetten.get("laeuft"): return _nein("Fahr erst dein Rennen zu Ende.")
	for o: Dictionary in board() + _alt:
		if o.id != id: continue
		if int(o.platz) > platz(): return _nein("Dafür brauchst du mehr Platz am Moped: %s." % PLATZ_NAME.get(int(o.platz), "Gepäckträger"))
		start_auftrag(o)
		var t: PackedStringArray = id.split("-"); if t.size() == 4 and int(z().brett.get("tz", -1)) == int(t[1]): z().brett.weg[t[2]] = int(t[3]) + 1
		return true
	return _nein("Der Auftrag ist schon weg.")

## Auch fuer Untermodule (markt: Teil zum Kaeufer bringen). o wie von angebot(); o.sonder = {fach, id} meldet sich am Ende dort.
func start_auftrag(o: Dictionary) -> void:
	var l := o.duplicate(true); l.erase("farbe"); l.erase("ort"); l.erase("dabei"); l.erase("braucht")
	l.merge({i = 0, t = 0.0, laeuft = l.stopps[0].typ != "abholen", zustand = 1.0, waerme = 1.0, sturz = 0, wurf = [], fotos = [], vtop = 0.0, auffall = 0.0, plus = 0.0, wuensche = [], geladen = false, stoss = 0}, true)
	z().lauf = l; Events.toast.emit(str(l.titel), "Angenommen. Der Weg ist auf der Karte.", "info")
	_weiter(); Events.mission_started.emit(_hud()); zaehl("angenommen")

func _weiter() -> void:
	var l: Dictionary = z().lauf; _halt_t = 0.0; _w = {wh = 0.0, hupe = false, vmax = 0.0, t = 0.0}
	if l.get("geladen", false): _laden(l)
	_aktuell(); _marken_setzen(); melden()

## Jederzeit und ohne Strafe: kein Ruf weg, die Serie bleibt, die Spaetschicht ist nicht sauer
func cancel() -> void: if not z().lauf.is_empty(): _ende(false)

func _aufraeumen() -> void:
	for m in _marken: if is_instance_valid(m): m.queue_free()
	_marken.clear()
	if is_instance_valid(_fracht): _fracht.queue_free()
	_fracht = null; _last(0.0); _leihen(false)

# ------------------------------------------------------------------ Takt
func aktion() -> void: _taste = true
func ausloesen() -> void: _foto = true

func _physics_process(dt: float) -> void:
	var menue: bool = Game.state.is_empty() or Game.in_menu
	if menue != _menue: _menue = menue; _marken_sichtbar(not menue)
	if menue: return
	_pruefe_stand()
	if not get_viewport().gui_get_focus_owner() is LineEdit:                                       # wer gerade in den Chat tippt, nimmt keinen Auftrag an
		if InputMap.has_action("interagieren") and Input.is_action_just_pressed("interagieren") and not Game.f_belegt(): _taste = true
		if InputMap.has_action("foto") and Input.is_action_just_pressed("foto"): _foto = true
	_rest += dt          # ohne Auftrag und Wette reichen 30 Takte je Sekunde; Ladung (Stoesse) und Wetten brauchen jeden Schritt
	if _rest < .032 and not _taste and not _foto and _papier.is_empty() and (z().get("lauf", {}) as Dictionary).is_empty() and not (wetten and wetten.laeuft): return
	dt = _rest; _rest = 0.0; takt(dt)
var _rest := 0.0

func takt(dt: float) -> void:
	taste = _taste; foto = _foto; _taste = false; _foto = false
	_uhr(dt); _budget = 1; _brett_holen(); _budget = -1
	var p: Node3D = Game.player
	if is_instance_valid(p) and p.is_inside_tree():
		if not is_same(p, _spieler):                         # neues Moped-Objekt (Neustart, Menue): Ladung wieder aufsetzen
			_spieler = p; _leih_an = false; _last_kg = 0.0; _fracht = null; _landung = null
			if z().lauf.get("geladen", false): _laden(z().lauf)
		for k: String in ["wetten", "sammeln", "markt", "kunden", "tagesauftrag", "sponsoren", "spaet"]: var n: Node = get(k); if n and n.has_method("takt"): n.takt(dt, Game.ich() if k in ["sammeln", "markt"] else p)
		if not z().lauf.is_empty() and not _fremd: _auftrag(dt, p)
	_papier_takt(dt)

func ort2(p: Node3D) -> Vector2: return Vector2(p.global_position.x, p.global_position.z)

func _auftrag(dt: float, p: Node3D) -> void:
	var l: Dictionary = z().lauf; var d := Arten.art(l.art); var s: Dictionary = l.stopps[int(l.i)]; var st: RefCounted = p.st; var hier := ort2(p); var ziel := Vector2(s.ort[0], s.ort[1]); var e := hier.distance_to(ziel); var v := absf(st.speed)
	if l.laeuft:
		var vor := float(l.t); l.t = vor + dt; var z_ := float(l.zeit)
		if vor <= z_ and float(l.t) > z_: Events.toast.emit("Du bist spät dran", "Kein Problem, bring es trotzdem hin. Es gibt nur weniger Trinkgeld." if not d.has("foto") else "Kein Problem, mach die Bilder fertig. Es gibt nur weniger Trinkgeld.", "info")
	if l.geladen: _ware(l, d, p, dt)
	# Sonderwuensche: die letzten Meter beobachten
	if e < 75.0: _w.t += dt; _w.vmax = maxf(_w.vmax, v) if e < 45.0 else 0.0; _w.wh += v * dt if st.wheelie else 0.0; _w.hupe = _w.hupe or (st.horn and e < 45.0)
	if l.geladen: l.vtop = maxf(float(l.get("vtop", 0.0)), v)
	if d.has("heimlich") and l.geladen: _heimlich(l)
	var typ: String = s.typ; var fuell := 0.0; var zu_klein: bool = (l.geladen and int(l.get("platz", 0)) > platz() and not d.has("leih")) or (gesucht > 0 and d.has("spaet") and typ == "liefern")      # mit Blaulicht im Ruecken geht das Tor nicht auf
	match typ:
		"abholen", "liefern":
			if zu_klein: fuell = 0.0
			elif _an_der_tuer(d, ziel, e) < RING and v < HALT_V and not st.crashed: _halt_t += dt; fuell = clampf(_halt_t / HALT_S, 0, 1)
			else: _halt_t = maxf(0.0, _halt_t - dt * 3.0)
			if fuell >= 1.0 or (taste and e < RING_F and v < HALT_V and not st.crashed and not zu_klein and not Game.zu_fuss()):
				if typ == "abholen": _abgeholt(l, d)
				else: _geliefert(l, d, s)
				return
		"werfen": if _werfen(l, s, p, dt): return
		"foto": if _foto_takt(l, s, p, e): return
		"durch": if e < DURCH and not st.crashed: _klang("ui_erfolg"); s.fertig = true; l.i = int(l.i) + 1; Events.toast.emit("Kontrollpunkt", str(s.name), "ok"); _weiter(); return
	_hud_t += dt
	if _hud_t > 0.1:
		_aktuell(fuell, e, zu_klein, _hud_t); _hud_t = 0.0; Events.mission_updated.emit(_hud())
		for m in _marken: if is_instance_valid(m) and m.has_method("fuellung"): m.fuellung(fuell if m == _marken[0] else 0.0)

## Abstand zum Halt. Zu Fuss zaehlt auch der Spieler selbst: Moped in der Naehe abstellen und die Ware zur Tuer tragen. Nur ein Leihmoped muss selbst hin
func _an_der_tuer(d: Dictionary, ziel: Vector2, e: float) -> float: return minf(e, ort2(Game.fuss).distance_to(ziel)) if Game.zu_fuss() and not d.has("leih") and Game.fuss.moped_da() else e

func _ware(l: Dictionary, d: Dictionary, p: Node3D, dt: float) -> void:
	if not p.st.crashed and not Game.zu_fuss(): _ruhe = maxf(0.0, _ruhe - dt)      # laeuft erst, wenn man wieder faehrt: wer beim Losfahren gleich noch mal umkippt, zahlt nicht doppelt
	if d.has("heiss"): l.waerme = maxf(0.0, float(l.waerme) - dt / (float(l.zeit) * WARM) * (0.5 if gepaeck() == "lieferbox" else 1.0) * (1.35 if str(Game.state.get("weather", "")) in ["regen", "gewitter"] else 1.0))
	var c: Variant = p.get("crash"); if c == null: return                     # crash.gd legt je Landung ein neues Woerterbuch an
	var la: Dictionary = c.last_landing; var neu := _landung != null and not is_same(la, _landung); _landung = la
	if neu and float(la.get("vn", 0.0)) > HART and not p.st.crashed and _ruhe <= 0.0: l.stoss = int(l.get("stoss", 0)) + 1; _schaden(l, clampf((float(la.vn) - HART) * .03 + .05, .05, .10), "Harte Landung")

## Heimliche Fuhre: was die Streife sieht, zieht den Lohn runter
func _heimlich(l: Dictionary) -> void:
	var x := 1.0 if gesucht > 0 else clampf((_blick - .25) / .75, 0.0, 1.0); var alt := float(l.get("auffall", 0.0)); if x <= alt: return
	l.auffall = x
	if alt < .3 and x >= .3: Events.toast.emit("Die Streife schaut", "Fahr ruhig weiter und bieg bald ab.", "warn")
	elif alt < .95 and x >= .95: Events.toast.emit("Aufgefallen", "Häng sie erst ab. Vorher macht am Schuppen keiner auf.", "bad")

## Ein Unfall = ein Abzug und eine Meldung, auch wenn das Moped danach noch einmal aufschlaegt
func _schaden(l: Dictionary, x: float, wort: String) -> void:
	_ruhe = RUHE; l.zustand = clampf(float(l.zustand) - x, BODEN, 1.0)
	Events.toast.emit(wort, "%s: noch %d %% heil. Fahr ruhig weiter." % [str(Arten.art(l.art).ware), roundi(float(l.zustand) * 100.0)], "info")

func _sturz(imp: float, _pos: Vector3) -> void:
	var l: Dictionary = z().get("lauf", {}) if not Game.state.is_empty() else {}
	if l.is_empty() or not l.get("geladen", false) or _ruhe > 0.0: return
	l.sturz = int(l.sturz) + 1; _schaden(l, clampf(.09 + imp * .008, .10, .15) * (1.6 if float(Arten.art(l.art).get("vorsicht", 0.0)) > .7 else 1.0), "Sturz")

# ------------------------------------------------------------------ Stopps
func _abgeholt(l: Dictionary, d: Dictionary) -> void:
	l.geladen = true; l.laeuft = true; l.t = 0.0; l.i = int(l.i) + 1; _landung = null; _ruhe = 0.0
	_klang("teil_einbau"); _sagen(str(l.kunde) if d.has("spaet") and d.von == ["spaet"] else str(d.name), Arten.ABHOLEN.get(l.art, ["Gute Fahrt!"]))
	if l.get("wunsch", "") != "": Events.toast.emit("Wunsch von " + str(l.kunde), _wunsch_text(l), "info")
	_weiter(); zaehl("abgeholt")

static func _wunsch_text(l: Dictionary) -> String: return Arten.setze(str(Arten.WUENSCHE[l.wunsch].text), {v = l.get("vziel", 0)}) if l.get("wunsch", "") != "" else ""
func _laden(l: Dictionary) -> void:
	var d := Arten.art(l.art); var p: Node3D = Game.player
	if d.has("kg"): _last(float(d.kg))
	if d.has("leih"): _leihen(true, str(l.leih), l.get("leih_teile", {}))
	elif is_instance_valid(p) and p.is_inside_tree() and not is_instance_valid(_fracht) and DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://scripts/jobs/fracht.gd"):
		_fracht = load("res://scripts/jobs/fracht.gd").anbauen(p, l.art, gepaeck())

func _last(kg: float) -> void:
	if is_equal_approx(kg, _last_kg): return
	var p: Node3D = Game.player
	if is_instance_valid(p):
		if p.has_method("set_load"): p.set_load(kg)
		elif p.has_method("add_load"): p.add_load(kg - _last_kg)
	_last_kg = kg

func _leihen(an: bool, bike := "", teile := {}) -> void:
	if an == _leih_an: return
	var p: Node3D = Game.player
	if not is_instance_valid(p) or not p.has_method("setup"): _leih_an = false; return
	_leih_an = an; var v: Vector3 = p.st.velocity
	var c: Dictionary = Game.stock_config(bike) if an else Game.config(); if an and not teile.is_empty(): c.parts.merge(teile, true); c.colors.merge({lack = "#1d1f22", felge = "#ff6a1f"}, true)      # Tonis Hausfarben
	if an: c.leihe = true                                    # verschleiss.gd: nichts nutzt ab, nichts heilt
	p.setup(c)
	if v.length() < 1.0 and p.has_method("teleport"): p.teleport(p.global_position + Vector3.UP * .05, p.global_rotation.y)
	if an: Events.toast.emit("Leihmoped", "Du fährst jetzt: %s%s. Fahr es zurück." % [W.moped_name(bike), " (Tonis Umbau)" if not teile.is_empty() else ""], "info")

func _moped_gewechselt() -> void:
	if Game.state.is_empty(): return
	var l: Dictionary = z().get("lauf", {}); _brett_key = ""; melden()
	if l.is_empty() or not l.get("geladen", false): return
	if Arten.art(l.art).has("leih"): _leih_an = false; _leihen.call_deferred(true, str(l.leih), l.get("leih_teile", {})); return
	if is_instance_valid(_fracht): _fracht.queue_free(); _fracht = null
	_last_kg = 0.0
	if int(l.get("platz", 0)) > platz(): Events.toast.emit("Ladung passt nicht", "Auf dieses Moped passt die Ware nicht. Bau einen Gepäckträger an oder nimm das andere Moped.", "warn")
	else: _laden.call_deferred(l)

func _geliefert(l: Dictionary, d: Dictionary, s: Dictionary) -> void:
	_klang("kasse" if int(l.i) == l.stopps.size() - 1 else "ui_erfolg"); s.fertig = true
	var w: String = l.get("wunsch", "")
	if w != "" and int(l.i) == l.stopps.size() - 1:
		var ok := false
		match w:
			"wheelie": ok = _w.wh > 2.5
			"leise": ok = _w.vmax < 9.2 and not _w.hupe
			"hupe": ok = _w.hupe
			"flott": ok = float(l.t) < float(l.get("flott", float(l.zeit) * .55))
			"vollgas": ok = float(l.get("vtop", 0.0)) * 3.6 >= float(l.get("vziel", 60))
		l.wuensche.append(ok); if ok: l.plus = float(l.plus) + float(Arten.WUENSCHE[w].plus)
	if DisplayServer.get_name() != "headless" and ResourceLoader.exists("res://scripts/jobs/fracht.gd") and not d.has("leih"): load("res://scripts/jobs/fracht.gd").ablegen(self, l.art, Vector2(s.ort[0], s.ort[1]), Vector2(s.haus[0], s.haus[1]))
	l.i = int(l.i) + 1
	if int(l.i) >= l.stopps.size(): _ende(true)
	else: _sagen(str(l.kunde) if not d.has("spaet") else "Kunde", Arten.DANKE[4]); _weiter()

# --- Zeitung werfen: Flug wird echt gerechnet, die Marke sagt den richtigen Moment voraus
func wurf(p: Node3D, haus: Vector2) -> Dictionary:
	var st: RefCounted = p.st; var hier := ort2(p); var v := Vector2(st.velocity.x, st.velocity.z); var f := Vector2(-p.global_transform.basis.z.x, -p.global_transform.basis.z.z).normalized()
	var r := haus - hier; var laengs := r.dot(f); var quer := r - f * laengs; var D := quer.length(); var T := clampf(D / 13.0, .42, 1.15); var mit := f * v.dot(f) * .55
	var h0 := p.global_position.y + 1.15; var h1 := Strecke.hoehe(haus) + .06
	return {fehler = absf(laengs - mit.dot(f) * T), quer = D, T = T, vel = Vector3(quer.x / T + mit.x, (h1 - h0 + .5 * 9.81 * T * T) / T, quer.y / T + mit.y), von = Vector3(hier.x, h0, hier.y), laengs = laengs}

func _werfen(l: Dictionary, s: Dictionary, p: Node3D, _dt: float) -> bool:
	var haus := Vector2(s.haus[0], s.haus[1]); var hier := ort2(p); var w := {}
	if hier.distance_to(haus) < 45.0: w = wurf(p, haus)
	var gut: bool = not w.is_empty() and w.fehler < WURF and w.quer < 19.0
	if _marken.size() > 0 and is_instance_valid(_marken[0]) and _marken[0].has_method("leuchten"): _marken[0].leuchten(1.0 if gut else 0.0)
	if not taste or Game.zu_fuss() or w.is_empty() or w.quer > 24.0 or absf(w.laengs) > 34.0 or p.st.crashed: return false
	_werf_zeitung(w)
	var e: float = w.fehler + maxf(0.0, w.quer - 19.0); var pkt := 1.0 if e < WURF else (.75 if e < 5.5 else (.4 if e < 9.0 else 0.0))
	var schnell: bool = absf(p.st.speed) > 8.3
	if pkt == 0.0 and int(s.get("v", 0)) < 1: s.v = 1; Events.toast.emit("Daneben", "Noch ein Versuch! Dreh um oder wirf noch mal.", "warn"); return false
	l.wurf.append(pkt); s.fertig = true; l.i = int(l.i) + 1
	Events.toast.emit(["Weg damit", "Im Gebüsch", "Sitzt", "Volltreffer!"][3 if pkt == 1.0 else (2 if pkt > .7 else (1 if pkt > 0.0 else 0))], ("%s m neben der Matte" % W.komma(e)) if pkt < 1.0 else ("Im Vorbeifahren!" if schnell else "Genau auf die Fußmatte"), "ok" if pkt > .7 else "info")
	if pkt == 1.0: zaehl("volltreffer"); l.plus = float(l.plus) + (.03 if schnell else .015)
	if tagesauftrag: tagesauftrag.melde("wurf", pkt)
	if int(l.i) >= l.stopps.size(): _ende(true)
	else: _weiter()
	return true

func _werf_zeitung(w: Dictionary) -> void:
	_klang("vorbei"); if DisplayServer.get_name() == "headless": return
	var n: Node3D = load("res://scripts/jobs/fracht.gd").zeitung(); add_child(n); n.global_position = w.von
	var ab: Vector3 = w.vel * float(w.T) + Vector3(0, -.5 * 9.81 * w.T * w.T, 0) + w.von
	_papier.append({n = n, von = w.von, v = w.vel, t = 0.0, T = float(w.T), ab = ab, dreh = Vector3(randf_range(5, 9), randf_range(-3, 3), randf_range(8, 14))})
func _papier_takt(dt: float) -> void:
	for i in range(_papier.size() - 1, -1, -1):
		var q: Dictionary = _papier[i]; q.t += dt; var t: float = q.t; var n: Node3D = q.n
		if t < q.T: n.global_position = q.von + q.v * t + Vector3(0, -.5 * 9.81 * t * t, 0); n.rotation = q.dreh * t
		elif t < q.T + .7:                                    # rutscht noch ein Stueck
			var u: float = (t - q.T) / .7; var f := Vector3(q.v.x, 0, q.v.z) * .16 * (1.0 - pow(1.0 - u, 3)); var x: Vector3 = q.ab + f; x.y = Strecke.hoehe(Vector2(x.x, x.z)) + .045 + absf(sin(u * PI * 2.0)) * .10 * (1.0 - u)
			n.global_position = x; n.rotation = Vector3(0, q.dreh.y + u * 2.0, lerpf(fmod(q.dreh.z * q.T, PI), 0.0, minf(1.0, u * 2.5)))
		elif t > 45.0: n.queue_free(); _papier.remove_at(i)

# --- Foto
func _foto_takt(l: Dictionary, s: Dictionary, p: Node3D, e: float) -> bool:
	if not (foto or taste and not Game.zu_fuss()) or e > 32.0: return false          # zu Fuss gehoert F den Laeden und dem Moped
	var b := foto_wert(p, Vector2(s.ort[0], s.ort[1]), Vector2(s.haus[0], s.haus[1]))
	if b.sterne < 2: Events.toast.emit("Das wird nix", b.tipp, "warn"); return false
	_klang("foto"); l.fotos.append(b.sterne); s.fertig = true; l.i = int(l.i) + 1; Events.toast.emit("Klick! " + "★".repeat(b.sterne) + "☆".repeat(5 - b.sterne), b.tipp, "ok")
	if tagesauftrag: tagesauftrag.melde("foto", b.sterne)
	if int(l.i) >= l.stopps.size(): _ende(true)
	else: _weiter()
	return true

## Bild bewerten: Motiv in der Kamera, Moped im Bild, Abstand, Licht, Aktion
func foto_wert(p: Node3D, ort: Vector2, motiv: Vector2) -> Dictionary:
	var hier := ort2(p); var c := Game.camera; var auge := hier; var blick := (motiv - hier).normalized(); var moped_im_bild := true; var im_bild := 1.0
	if is_instance_valid(c) and c.is_inside_tree() and c.is_current():
		auge = Vector2(c.global_position.x, c.global_position.z); blick = Vector2(-c.global_transform.basis.z.x, -c.global_transform.basis.z.z).normalized()
		im_bild = blick.dot((motiv - auge).normalized()); moped_im_bild = c.is_position_in_frustum(p.global_position + Vector3.UP * .6)
	if im_bild < .80: return {sterne = 1, tipp = "Das Motiv ist nicht im Bild. Dreh das Moped, bis du es siehst."}
	var x := 2.6 + clampf((im_bild - .86) / .12, 0, 1) * .9 + (.7 if moped_im_bild else -.6) - clampf((hier.distance_to(ort) - 14.0) / 18.0, 0, 1) * .8; var tipp := "Gutes Bild."
	var h := stunde
	if (h > 5.5 and h < 8.5) or (h > 17.5 and h < 21.0): x += .7; tipp = "Gutes Licht."
	elif h > 22.0 or h < 5.0: x -= .5; tipp = "Ziemlich dunkel."
	if p.st.wheelie: x += 1.1; tipp = "Mit Wheelie. Das nehmen sie."
	elif p.st.airborne: x += 1.3; tipp = "In der Luft. Stark."
	elif absf(p.st.speed) > 6.0: x -= .5; tipp = "Leicht verwackelt. Halt kurz an."
	if not moped_im_bild: tipp = "Schön, aber wo ist dein Moped?"
	return {sterne = clampi(roundi(x), 2, 5), tipp = tipp}

# ------------------------------------------------------------------ Abrechnung
## Sauber und in der Zeit = 5 Sterne. Ein Sturz = 4, mehr Stuerze = 3. Zu spaet = 4, viel zu spaet = 3. Unter 2 geht es nie.
func _sterne(l: Dictionary) -> int:
	var d := Arten.art(l.art); var s := 5.0; var q := float(l.t) / maxf(1.0, float(l.zeit))
	var spaet_ab := .8 + clampf((q - 1.0) / .4, 0, 1) if q > 1.0 else 0.0; var kalt_ab := clampf((.40 - float(l.waerme)) / .40, 0, 1) * 1.8 if d.has("heiss") else 0.0
	s -= maxf(spaet_ab, kalt_ab)                                                # wer spaet kommt, bringt es auch kalt: das zaehlt nur einmal
	s -= minf(2.0, (int(l.sturz) + int(l.get("stoss", 0))) * .8 + clampf((.8 - float(l.zustand)) / .4, 0, 1))      # Stuerze allein: nie unter 3
	if d.has("heimlich"): s -= clampf((float(l.get("auffall", 0.0)) - .25) / .75, 0, 1) * 1.9
	if d.has("werfen"): s = minf(s, 1.0 + _mittel(l.wurf) * 4.3)
	if d.has("foto"): s = minf(s, _mittel(l.fotos) + .2)
	return clampi(roundi(s), 2, 5)

## Warum gab es nur zwei oder drei Sterne? Der groesste Abzug bestimmt den Spruch
func _grund(l: Dictionary, s: int) -> String:
	var d := Arten.art(l.art)
	if d.has("werfen") and _mittel(l.wurf) < .6: return "Die Zeitung lag im Beet. Aber sie ist da."
	if d.has("foto") and _mittel(l.fotos) < 3.4: return "Bisschen verwackelt. Aber man erkennt was."
	if d.has("heimlich") and float(l.get("auffall", 0.0)) > .45: return "Leiser ging es nicht, oder?"
	if d.has("heiss") and float(l.waerme) < .25: return "Schon kalt. Na ja, ich hab eine Mikrowelle."
	if float(l.zustand) < .75: return "Da ist eine Delle drin … egal."
	if int(l.sturz) + int(l.get("stoss", 0)) > 0: return "Alles gut bei dir? Du siehst aus, als hättest du dich hingelegt."
	return "Na ja. Geht schon." if s == 3 else "Das hab ich mir anders vorgestellt."

static func _mittel(a: Array) -> float:
	var m := 0.0
	for w: float in a: m += w / a.size()
	return m

## Fertig (true) oder vom Spieler abgebrochen (false). Von selbst platzt kein Auftrag.
func _ende(ok: bool) -> void:
	var l: Dictionary = z().lauf; var hud := _hud(); z().lauf = {}; _aufraeumen(); _weg.leer(); current = {}
	if not ok:
		letztes = {}; _klang("ui_zurueck"); Events.toast.emit("Auftrag abgebrochen", "Es kostet dich nichts.", "info"); _sonder(l, false, 0); hud.abgebrochen = true; Events.mission_ended.emit(hud, false); failed.emit(str(l.id), "Abgebrochen"); Game.save(); melden(); return
	var s := _sterne(l); var grund_l := int(l.lohn); var anteil: float = [0.0, .55, .78, .92, 1.0, 1.0][clampi(roundi(1.0 + _mittel(l.wurf) * 4.3), 2, 5)] if Arten.art(l.art).has("werfen") else 1.0; var alt := level; var zeilen := []
	var lohn := roundi(grund_l * anteil); zeilen.append(["Lohn" if anteil >= 1.0 else "Lohn (daneben geworfen)", lohn])
	var tip := roundi(grund_l * (float(W.TRINK[s]) + (float(l.plus) if s >= 3 else 0.0))); if tip > 0: zeilen.append(["Trinkgeld", tip])
	z().serie = serie + 1 if s >= 4 else 0
	var sb := roundi(grund_l * W.SERIE_PLUS * mini(5, serie - 1)) if serie > 1 else 0; if sb > 0: zeilen.append(["Serie ×%d" % serie, sb])
	var bb := roundi(grund_l * betrieb.auftrag_plus()) if betrieb else 0; if bb > 0: zeilen.append(["Eigene Werkstatt", bb])
	var es := roundi(grund_l * .5) if s >= 2 and not l.has("sonder") and float(fach("stat", {}).get("auftraege", 0.0)) < 2.0 else 0; if es > 0: zeilen.append(["Einstand für den Neuen", es])
	var recht := _recht(); var ab := roundi(grund_l * maxf(0.0, float(recht.get("lohn", 1.0)) - 1.0)) if s >= 3 and not l.has("sonder") and not Arten.art(l.art).has("spaet") else 0; if ab > 0: zeilen.append(["Angemeldetes Moped", ab])
	var summe := lohn + tip + sb + bb + ab + es; var rp := roundi((s - 2) * 8 * (.85 + .15 * int(l.schwer)) * (.8 + .2 * level)); z().ruf = maxi(0, ruf + rp)
	var spruch: String = Arten.DANKE[s][randi() % Arten.DANKE[s].size()]
	if spaet and Arten.art(l.art).has("spaet"): spruch = spaet.spruch(str(l.crew), s)
	elif s == 3 or s == 2: spruch = _grund(l, s)      # der Spruch nennt, was wirklich war
	if float(l.t) > float(l.zeit): spruch = "Spät, aber da. Danke dir!"
	if l.wuensche.size() > 0: spruch = Arten.WUENSCHE[l.wunsch].ok if l.wuensche[-1] else Arten.WUENSCHE[l.wunsch].nein
	letztes = {titel = l.titel, sterne = s, zeilen = zeilen, summe = summe, ruf = rp, spruch = spruch, wer = l.get("kunde", ""), zeit = l.t, zustand = l.zustand}
	konto.buche(summe, "%s: %s" % [str(l.get("art_name", "Auftrag")), str(l.titel)], "auftrag"); zaehl("auftraege"); zaehl("art_" + str(l.art)); zaehl("sterne", s); zaehl("km", float(l.km))
	Events.toast.emit("★".repeat(s) + "☆".repeat(5 - s) + "  +" + W.geld(summe), str(l.titel), "money"); if spruch != "": Events.say.emit(_name_gross(str(l.kunde)), spruch, 3.5)
	_sonder(l, true, summe); if spaet: spaet.auftrag_fertig(l, s)
	Events.mission_ended.emit(hud, true); finished.emit(str(l.id), summe, s)
	if level > alt: _klang("ui_level"); Events.toast.emit("Neuer Ruf: " + stufe_name(), "Bessere Aufträge, mehr Lohn.", "epic")
	Game.save(); melden()

## Wer legal faehrt, bekommt etwas mehr Lohn (scripts/law/zulassung.gd, falls vorhanden)
func _recht() -> Dictionary:
	var p := "res://scripts/law/zulassung.gd"; if not ResourceLoader.exists(p) or not Game.state.has("bikes"): return {}
	var q: GDScript = load(p); return q.vorteile(str(Game.state.current)) if q and q.can_instantiate() and q.has_method("vorteile") else {}

func _sonder(l: Dictionary, ok: bool, summe: int) -> void:
	var s: Dictionary = l.get("sonder", {}); if s.is_empty(): return
	var n: Node = get(str(s.fach)); if n and n.has_method("auftrag_ende"): n.auftrag_ende(str(s.id), ok, summe)

func stufe_name() -> String: return W.STUFEN[level - 1].name
func gib_ruf(n: int) -> void:
	var alt := level; z().ruf = maxi(0, ruf + n); if level > alt: Events.toast.emit("Neuer Ruf: " + stufe_name(), "Bessere Aufträge, mehr Lohn.", "epic")
	melden()
func uebersicht() -> Dictionary:
	var n: int = W.STUFEN[mini(level, W.STUFEN.size() - 1)].ruf; var a: int = W.STUFEN[level - 1].ruf
	return {ruf = ruf, stufe = level, stufe_name = stufe_name(), naechste = n if level < W.STUFEN.size() else 0, fortschritt = clampf(float(ruf - a) / maxf(1.0, n - a), 0, 1) if level < W.STUFEN.size() else 1.0,
		serie = serie, tag = tag, tageszeit = TAGESZEIT[tageszeit()][1], platz = platz(), stat = (z().get("stat", {}) as Dictionary).duplicate(), auftrag = current.get("titel", "")}

# ------------------------------------------------------------------ Anzeige
func _aktuell(fuell := 0.0, e := -1.0, blockiert := false, dt := 0.0) -> void:
	var l: Dictionary = z().get("lauf", {})
	if l.is_empty(): current = {}; return
	var d := Arten.art(l.art); var i := int(l.i); var s: Dictionary = l.stopps[i]; var ziel := Vector2(s.ort[0], s.ort[1]); var p: Node3D = Game.player; var strecke := PackedVector2Array(); var rest := e
	if is_instance_valid(p) and p.is_inside_tree(): strecke = _weg.takt(ort2(p), ziel, dt); rest = _weg.rest; if e < 0.0: e = ort2(p).distance_to(ziel)
	var hin := ""; var spaet_dran: bool = l.laeuft and float(l.t) > float(l.zeit)
	match str(s.typ):
		"abholen": hin = ("Hol Tonis Umbau ab: %s" if d.has("umbau") else "Hol das Leihmoped ab: %s" if d.has("leih") else "Hol es ab: %s") % (str(s.name) if not d.has("leih") or d.has("umbau") else Strecke.halt(Vector2(s.haus[0], s.haus[1]), 130.0).get("name", ""))
		"liefern": hin = "Bring es hin: %s" % s.name
		"werfen": hin = "Wirf die Zeitung im Vorbeifahren [%s]" % Eingabe.label("interagieren")
		"durch": hin = "Fahr durch: %s" % s.name
		"foto": hin = "Fotografiere: %s [%s]" % [s.name, Eingabe.label("foto")]
	if e >= 0.0 and e < RING and str(s.typ) in ["abholen", "liefern"] and fuell < .01: hin = "Halt hier an"
	elif Game.zu_fuss() and str(s.typ) in ["abholen", "liefern"] and ort2(Game.fuss).distance_to(ziel) < 40.0 and (d.has("leih") or not Game.fuss.moped_da()): hin = ("Das Moped muss mit. Steig wieder auf." if l.geladen else "Komm mit deinem Moped her") if d.has("leih") else ("Hol dein Moped, die Ware ist noch drauf" if l.geladen else "Hol dein Moped, die Ware muss drauf")
	elif spaet_dran: hin = "Spät dran: %s%s" % [s.name, " [%s]" % Eingabe.label("foto") if s.typ == "foto" else ""] if str(s.typ) in ["liefern", "foto"] else "Spät dran. " + hin      # kurz, sonst passt der Ort nicht in die Tafel
	if blockiert: hin = "Häng erst die Streife ab" if gesucht > 0 and d.has("spaet") else "Die Ware passt nicht auf dieses Moped"
	current = {id = l.id, art = l.art, art_name = l.get("art_name", ""), titel = l.titel, name = l.titel, text = l.text, symbol = d.symbol, farbe = Color(str(d.farbe)), lohn = int(l.lohn), km = l.km, ort = ziel, ziel = ziel, ziel_name = s.name, schritt = i + 1, schritte = l.stopps.size(), typ = s.typ, hinweis = hin,
		zeit_rest = float(l.zeit) - float(l.t) if l.laeuft and not spaet_dran else -1.0, zeit = float(l.zeit), zustand = float(l.zustand), waerme = float(l.waerme) if d.has("heiss") and l.geladen else -1.0, rest_m = rest, strecke = strecke, kunde = l.get("kunde", ""), sterne = _sterne(l) if l.laeuft and not d.has("foto") and not d.has("werfen") else 5,
		wunsch = _wunsch_text(l), kalt = d.has("kalt"), auffall = float(l.get("auffall", 0.0)) if d.has("heimlich") and l.geladen else -1.0, crew = l.get("crew", ""), leih = l.get("leih", ""), fuellung = fuell, ware = d.ware, blockiert = blockiert, vorsicht = float(d.get("vorsicht", 0)) > .3, geladen = l.geladen}

func _hud() -> Dictionary:
	if current.is_empty(): _aktuell()
	var h := current.duplicate(); h.quelle = "jobs"; return h

func _marken_setzen() -> void:
	for m in _marken: if is_instance_valid(m): m.queue_free()
	_marken.clear(); var l: Dictionary = z().lauf
	if l.is_empty() or DisplayServer.get_name() == "headless" and not has_meta("marken"): return
	var M: GDScript = load("res://scripts/jobs/marker.gd"); var d := Arten.art(l.art); var i := int(l.i)
	for k in range(i, mini(l.stopps.size(), i + (3 if d.has("werfen") else (2 if s_typ(l, i) == "durch" else 1)))):
		var s: Dictionary = l.stopps[k]; var w: bool = s.typ == "werfen"; var q: Array = s.haus if w else s.ort
		var m: Node3D = M.make("matte" if w else ("flagge" if s.typ == "durch" else "kamera" if s.typ == "foto" else (d.symbol if s.typ == "abholen" else "haus")), Color(str(d.farbe)), str(s.name) if s.typ != "abholen" else "Abholen")
		add_child(m); m.global_position = Vector3(q[0], Strecke.hoehe(Vector2(q[0], q[1])), q[1]); m.set("radius", 1.1 if w else (DURCH if s.typ == "durch" else RING)); if k > i: m.set("kraft", .45)
		_marken.append(m)
	_marken_sichtbar(not _fremd)
static func s_typ(l: Dictionary, i: int) -> String: return str(l.stopps[i].typ) if i < l.stopps.size() else ""
func _marken_sichtbar(an: bool) -> void: for m in _marken: if is_instance_valid(m): m.visible = an and not _fremd and not _menue

func _name_gross(n: String) -> String: return n[0].to_upper() + n.substr(1) if n != "" else "Kunde"
func _sagen(wer: String, l: Array) -> void: Events.say.emit(_name_gross(wer), l[randi() % l.size()], 3.0)
func _klang(n: String) -> void:
	var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null
	if s and s.has_method("play"): s.play(n)
