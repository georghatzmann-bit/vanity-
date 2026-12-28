extends Node
## Autoload "Game": Spielstand, Einstellungen, Teilekatalog.
const Faeden := preload("res://scripts/core/faeden.gd")
const SAVE := "user://spielstand.json"
const SETTINGS := "user://einstellungen.json"
const SICHERUNG := SAVE + ".bak"           ## der Spielstand davor: gilt, wenn die Datei kaputt ist
const VOR_023 := "user://spielstand_vor_023.json"      ## Stand aus 0.2.2 und frueher: mit 0.2.3 fangen alle einmal bei null an, der alte bleibt als Kopie liegen
const SIEGEL := ',"siegel":"'
const KAPUTT := SAVE + ".kaputt"           ## unlesbare Datei, nur zum Nachsehen aufgehoben
var catalog: Dictionary                    ## data/parts.json (Schema siehe docs/ARCHITEKTUR.md)
var state := {}
var settings := {}
var player: Node3D = null                  ## aktuelles Bike (scripts/bike/bike.gd)
var fuss: Node3D = null                    ## scripts/bike/zufuss.gd, solange gefahren wird
## Steht der Spieler gerade neben dem Moped? player bleibt immer das Moped; ich() ist der Ort des Spielers (zu Fuss die Figur, sonst das Moped) und hat immer .st
func zu_fuss() -> bool: return fuss != null and is_instance_valid(fuss) and fuss.aktiv
func ich() -> Node3D: return fuss if zu_fuss() else player
## Sitzt der Spieler bei einem Freund hinten drauf? (bike/zufuss.gd, net/sozius.gd)
func faehrt_mit() -> bool: return zu_fuss() and fuss.has_method("sitzt_hinten") and fuss.sitzt_hinten()
## Taste F gehoert gerade dem Moped nebenan (Auf- und Absteigen, bis F wieder losgelassen ist) oder der Kontrolle: Laeden, Auftraege und Missionen warten
func f_belegt() -> bool: return fuss != null and is_instance_valid(fuss) and fuss.f_meins()
var world: Node3D = null
var camera: Camera3D = null
var in_menu := true: set = _menue_wechsel
const Motorsatz := preload("res://scripts/bike/motorsatz.gd")                              ## Kolben, Koepfe und Wellen in allen Groessen dazu
const FASSUNG := 6                         ## Stand der Einstellungsdatei; aeltere ziehen in _einstellungen() um

func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if FileAccess.file_exists("res://data/parts.json"): catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/parts.json")); Motorsatz.erweitere(catalog); _nummern()
	settings = _einstellungen()
	state = _heile(_lade_stand())
	if state.is_empty(): leer()
	else: state.merge(new_state())                    # aeltere Spielstaende bekommen neue Felder
	if settings.has("wetter_auto"): _umzug_welt()

func default_settings() -> Dictionary:
	return {preset = "hoch", stufe_auto = false, vsync = true, fov = 72.0, render_scale = 1.0, fullscreen = true, camera = "verfolger", assist = .6, shake = .25, motion_blur = true, name = "Fahrer", metric = true, keys = {}, traffic = .7,
		fassung = FASSUNG, vol_master = .9, vol_music = .45, vol_engine = .9, vol_umgebung = .9, vol_fx = .9, vol_stimmen = .8, vol_ui = .8, vol_reden = .8, stimme_an = false, stimme_art = "druecken", stimme_geraet = "", stumm = {}, radio = 0, polizei = "normal", verschleiss = "normal", pannen = true, tageszeit = "laeuft", zeitraffer = 30.0, wetter = "wechselt",
		auto_shift = true, lenkung = "normal", wheelie_gas = true, wheelie_selbst = false, kupplung_echt = false, stuntkamera = false, ruhiger_horizont = false, kamera_ansichten = ["verfolger", "nah", "tief", "seite", "lenker", "helm", "kino"],
		kamera_abstand = "normal", kamera_mitlegen = .5, kamera_empf = 1.0, kamera_fassung = 1, gelernt = []}                    ## gelernt: Tasten, die das Spiel schon erklaert hat (ui/tipps.gd)

func new_state() -> Dictionary:
	return {version = 1, motorsatz = 1, money = 20, bikes = {s51 = stock_config("s51")}, current = "s51", km = 0.0, stats = {wheelie_m = 0.0, wheelie_s = 0.0, flips = 0, top = 0.0, crashes = 0, air_s = 0.0}, missions = {}, found = [], hour = 15.0, weather = "klar", pos = [], owned = {s51 = {}}}

func stock_config(bike: String) -> Dictionary:
	var c := {bike = bike, parts = {}, colors = {}}
	if catalog.has("bikes") and catalog.bikes.has(bike): c.parts = catalog.bikes[bike].stock.duplicate(); c.colors = catalog.bikes[bike].colors.duplicate()
	if elektrisch(bike): c.akku = 1.0; c.fahrstufe = "race"; c.race = true      # race: RACE ist ab Werk frei (vor 0.2.1 war "sport" die Vorgabe)
	return c
## Roller mit Riemen: keine Gaenge, keine Kupplung
func stufenlos(bike: String) -> bool: return str((catalog.get("bikes", {}).get(bike, {}) as Dictionary).get("base", {}).get("antrieb", "")) == "vario"
func wheelie_antippen() -> bool: var b := str(state.get("current", "")); return elektrisch(b) or stufenlos(b) or bool(settings.get("wheelie_selbst", false))      ## so geht der Wheelie mit dem jetzigen Moped: true = Kupplungstaste antippen, dann Gas. false = von Hand kuppeln (halten, Gas, loslassen)
## E Ride: Akku statt Tank, Fahrstufe statt Gang
func elektrisch(bike: String) -> bool: return str((catalog.get("bikes", {}).get(bike, {}) as Dictionary).get("antrieb", "")) == "elektro"

## Platzhalter ohne Spielstand (Menue): Module duerfen Game.state immer lesen; wird nie gespeichert.
func leer() -> void: state = new_state(); state.frisch = true
func has_save() -> bool: return not state.is_empty() and not state.get("frisch", false)
func config() -> Dictionary: return state.bikes[state.current]
## Neues Spiel. wahl = {moped = "schwalbe"} aus dem Bildschirm "Welches Moped faehrst du in echt?" (ui/startwahl.gd); leer = S51
## Online sucht man sich erst Charakter und Haus aus und dann das Moped. Ohne Spielstand liegt beides so lange in "vorab", das neue Spiel nimmt es mit
var vorab := {}
func eigen(k: String) -> Variant: return state[k] if state.has(k) and has_save() else vorab.get(k)
func eigen_setzen(k: String, w: Variant) -> void:
	if has_save(): state[k] = w; save()
	else: vorab[k] = w
func start_new(wahl := {}) -> void:
	state = new_state(); if not wahl.is_empty(): _startmoped(str(wahl.get("moped", "s51")), false)
	else: state.start = {moped = "s51", schild = "klein", alt = false}; state.bikes.s51.original = ""
	state.merge(vorab, true); vorab = {}; state.angebot_022 = true; state.angebot_025 = true; save()                # wer neu anfaengt, hat die neuen schon zur Auswahl
## Spielstand ohne Startmoped (aus 0.1): Es wurde noch nicht gefragt. Ohne Spielstand auch nicht
func start_fehlt() -> bool: return not has_save() or not state.get("start") is Dictionary
## Alter Spielstand: das gewaehlte Moped kommt geschenkt dazu (schon da: nur merken). Geht genau einmal, alles andere bleibt, wie es war
func start_dazu(bike: String) -> bool:
	if not has_save() or not start_fehlt() or not catalog.get("bikes", {}).has(bike): return false
	_startmoped(bike, true); state.angebot_022 = true; state.angebot_025 = true; save(); return true
## Update 0.2.2 und 0.2.5: Alte Spielstaende werden beim ersten Start genau einmal gefragt, ob ihnen eins der neuen Mopeds in echt gehoert (ui/startwahl.gd). Leer = nichts zu fragen.
## Wer bei 0.2.2 schon geantwortet hat, sieht nur noch die von 0.2.5
const ANGEBOT := ["jet", "ninja"]
const ANGEBOT_025 := ["r125"]
func angebot_liste() -> Array: return ((ANGEBOT if state.get("angebot_022") != true else []) + (ANGEBOT_025 if state.get("angebot_025") != true else [])).filter(func(b: String) -> bool: return catalog.get("bikes", {}).has(b) and ResourceLoader.exists("res://assets/models/mopeds/%s.glb" % b))
func angebot() -> Array:
	if not has_save() or start_fehlt(): return []
	return angebot_liste().filter(func(b: String) -> bool: return not state.bikes.has(b))
## Antwort: genau eins kommt geschenkt dazu, "" = keins davon. Danach fragt das Spiel nie wieder, alles andere bleibt
func angebot_nehmen(bike := "") -> bool:
	var ja := bike in angebot(); if ja: _dazustellen(bike)
	state.angebot_022 = true; state.angebot_025 = true; save(); return ja
## Manche Mopeds gibt es beim Haendler nur, wenn man alleine spielt (Katalog: nur_allein)
func kaufbar(bike: String) -> bool: return not geheim(bike) and (runden_regeln.is_empty() or not (catalog.get("bikes", {}).get(bike, {}) as Dictionary).get("nur_allein", false))
## Geheime Mopeds (Katalog: geheim) gibt es erst nach ihrer Enthuellung (fx/admin_enthuellung.gd). Vorher stehen sie in keiner Liste und bei keinem Haendler
func geheim(bike: String) -> bool: return (catalog.get("bikes", {}).get(bike, {}) as Dictionary).get("geheim", false) == true and not state.get("bikes", {}).has(bike) and not bike in state.get("enthuellt", [])
## Nach der Enthuellung: ab jetzt beim Haendler, mit schenken steht es gleich in der Garage. Gibt die neuen zurueck
func enthuelle(liste: Array, schenken: bool) -> Array:
	var neu := []; var l: Array = state.get("enthuellt", [])
	for b: String in liste:
		if not catalog.get("bikes", {}).has(b): continue
		if not b in l: l.append(b)
		if schenken and not state.bikes.has(b): _dazustellen(b); neu.append(b)
	state.enthuellt = l; save(); return neu
## So steht das Startmoped da: Serie, dazu die Startteile aus dem Katalog (bikes.x.start.klein)
func start_config(bike: String) -> Dictionary:
	var c := stock_config(bike); var t: Variant = catalog.get("bikes", {}).get(bike, {}).get("start", {}); t = t.get("klein", {}).get("parts", {}) if t is Dictionary else {}
	for slot: String in t: if c.parts.has(slot) and part(str(t[slot])).get("slot", "") == slot: c.parts[slot] = t[slot]
	Motorsatz.angleichen(c); return c
## Startmopeds sind Einzelstuecke: Feld original am Moped ("" = meins). Kein Haendler nimmt sie
func ist_original(bike: String) -> bool: var c: Variant = state.get("bikes", {}).get(bike); return c is Dictionary and c.has("original")
func original_von(bike: String) -> String: return "" if not ist_original(bike) else str(state.bikes[bike].original) if str(state.bikes[bike].original) != "" else str(settings.get("name", "Fahrer"))
func _startmoped(id: String, alt: bool) -> void:
	if not catalog.get("bikes", {}).has(id): id = "s51"
	if not alt: state.bikes = {}; state.owned = {}; state.current = id
	_dazustellen(id); state.start = {moped = id, schild = "gross" if load("res://scripts/law/zulassung.gd").gross_ab_werk(id) else "klein", alt = alt}
## Ein Moped, das dem Spieler in echt gehoert, steht angemeldet in der Garage
func _dazustellen(id: String) -> void:
	var recht: Script = load("res://scripts/law/zulassung.gd"); var schild: Script = load("res://scripts/law/kennzeichen.gd")
	for b: String in state.bikes: recht.daten(b)                                           # wer schon angemeldet ist, bleibt es
	if not state.bikes.has(id):
		var gross: bool = recht.gross_ab_werk(id); var art := "gross" if gross else "versicherung"          # eine 125er hat ab Werk ein grosses Kennzeichen
		var c := start_config(id); c.kennzeichen = {text = schild.neu(art), farbe = "schwarz" if gross else "blau"}; state.bikes[id] = c; state.owned[id] = {}
		c.zulassung = {art = art, bis_tag = int(recht.tag()) - 1 + int(recht.TAGE[art]), eingetragen = [], letztes = c.kennzeichen.text}          # in echt ist es ja auch angemeldet
	state.bikes[id].original = ""
var fluechtig := false                     ## Selbsttest: nichts auf die Platte schreiben
func save() -> void:
	if not has_save() or fluechtig: return
	if _welt_merk.is_empty(): _store(SAVE, state)
	else: var d := state.duplicate(); d.merge(_welt_merk, true); _store(SAVE, d)              # in einer Runde: Uhr und Wetter des Gastgebers nicht mitspeichern
func save_settings() -> void: if not fluechtig: _store(SETTINGS, settings)

## Einstellungen lesen. Dateien aus 0.1 ziehen einmal um: Wer dort nichts verstellt hat, bekommt die neuen Vorgaben, alles Verstellte bleibt.
func _einstellungen() -> Dictionary:
	var d := _load(SETTINGS, {}); var n := default_settings(); if d.is_empty(): return n
	var alt := int(d.get("fassung", 1))
	if alt < 2:
		if absf(float(d.get("vol_music", .55)) - .55) < .001: d.vol_music = n.vol_music          # alte Vorgabe war zu laut neben dem Motor
		d.vol_umgebung = float(d.get("vol_fx", n.vol_fx)); d.vol_stimmen = float(d.get("vol_ui", n.vol_ui))
	if alt < 3:                                                                                   # Fahrhilfe Leicht, Normal, Echt: Leicht war die Vorgabe und heisst jetzt etwas anderes. Darum Normal, und die drei Karten kommen noch einmal
		var h: float = float(d.assist) if _zahl(d.get("assist")) else n.assist; d.assist = .6 if h > .35 else .1; d.hilfe_gefragt = false
	if alt < 4 and d.get("polizei") == "locker": d.polizei = n.polizei                             # Locker war die Vorgabe bis 0.2.0. Wer sie wieder will, stellt sie in den Einstellungen ein
	if alt < 5 and _zahl(d.get("traffic")): d.traffic = minf(float(d.traffic), n.traffic)        # 0.2.2: viel weniger Autos. Wer "Viel" oder die Vorgabe hatte, bekommt einmal die neue Vorgabe, wer weniger wollte, behaelt es
	if alt < 6: d.verschleiss = {"aus": "locker", "realistisch": "realistisch"}.get(d.get("verschleiss"), n.verschleiss); d.pannen = true      # 0.2.2: "Nie" gibt es allein nicht mehr, "Selten" war die Vorgabe und heisst jetzt Normal
	d.fassung = FASSUNG
	for k: String in n: if not d.has(k) or not _passt(d[k], n[k]): d[k] = n[k]
	return d
## Uhr und Wetter waren in 0.1 zwei Schalter, jetzt sind es zwei Auswahlen
func _umzug_welt() -> void:
	if not bool(settings.wetter_auto): settings.wetter = str(state.get("weather", "klar"))
	if float(settings.zeitraffer) <= 0.0: var h := float(state.get("hour", 15.0)); settings.tageszeit = "nacht" if h < 5.0 or h > 21.0 else ("morgen" if h < 10.0 else ("mittag" if h < 17.5 else "abend"))
	settings.zeitraffer = 30.0; settings.erase("wetter_auto")

# ------------------------------------------------------------------ Spielregeln
## EINE Stelle fuer alle Spielregeln. Jedes System fragt  Game.regel("polizei")  und liest NIE selbst in settings.
##   allein                      die eigenen Einstellungen
##   Gastgeber einer Runde       runden_regeln, die er selbst aendern darf (runde_eigen). Seine eigenen Einstellungen bleiben unberuehrt.
##   Gast in einer Runde         runden_regeln (Werte des Gastgebers). Was darin fehlt, gilt wie die Vorgabe des Spiels.
## Namen: polizei aus|locker|normal|hart · verschleiss aus (nur als Regel einer Online-Runde)|locker|normal|realistisch · pannen bool (nur fuer Pruefstaende) · traffic 0..1 · tageszeit laeuft|morgen|mittag|abend|nacht ·
##   zeitraffer Spielsekunden je Sekunde (0 = steht; folgt aus tageszeit) · wetter wechselt|klar|wolkig|regen|nebel|gewitter · assist_max 0..1 (so viel Hilfe ist hoechstens erlaubt) · assist = eigene Hilfe, gedeckelt
##   nur in Runden: tuning alles|serie · nitro bool (Nitro, Rakete, Duese) · stoss bool (Mitspieler stossen zusammen); setzt net/net.gd durch
## Lobby: beim Gastgeber setze_runde(regeln, true), beim Gast setze_runde(regeln), beim Verlassen setze_runde({}). Uhr und Wetter von vorher kommen dann zurueck. Signal regeln_neu meldet jede Aenderung.
signal regeln_neu
const REGELN := {polizei = "normal", verschleiss = "normal", pannen = true, traffic = .7, tageszeit = "laeuft", zeitraffer = 30.0, wetter = "wechselt", assist_max = 1.0, tuning = "alles", nitro = true, stoss = true, tanken = true, sprechen = true}
const WERTE := {polizei = ["aus", "locker", "normal", "hart"], verschleiss = ["aus", "locker", "normal", "realistisch"], tageszeit = ["laeuft", "morgen", "mittag", "abend", "nacht"], wetter = ["wechselt", "klar", "wolkig", "regen", "nebel", "gewitter"], tuning = ["alles", "serie"]}
const UHRZEIT := {morgen = 7.6, mittag = 13.0, abend = 19.4, nacht = 23.0}          ## feste Tageszeiten
var runden_regeln := {}                    ## leer = eigene Regeln. Nur ueber setze_runde() fuellen
var runde_eigen := false                   ## true = eigene Runde: runden_regeln gelten, aber ich darf sie aendern
var _welt_merk := {}                       ## Uhr und Wetter von vor der Runde. Nur die kommen in den Spielstand

func fremde_runde() -> bool: return not runden_regeln.is_empty() and not runde_eigen
func regel(n: String) -> Variant:
	if n == "assist": return minf(clampf(float(settings.get("assist", 1.0)), 0.0, 1.0), float(regel("assist_max")))
	var q := settings if runden_regeln.is_empty() else runden_regeln; var v: Variant = q.get(n, REGELN.get(n))
	if REGELN.has(n) and (not _passt(v, REGELN[n]) or WERTE.has(n) and not v in WERTE[n]): v = REGELN[n]
	match n:
		"verschleiss": return "locker" if v == "aus" and runden_regeln.is_empty() else v                      # allein geht immer etwas kaputt, "Aus" kann nur der Ersteller einer Online-Runde waehlen
		"zeitraffer": return 0.0 if regel("tageszeit") != "laeuft" else clampf(float(v), 0.0, 600.0)
		"traffic", "assist_max": return clampf(float(v), 0.0, 1.0)
		"pannen": return bool(v) and regel("verschleiss") != "aus"
	return v
## Die eigenen Einstellungen als Regeln (Vorschlag fuer eine neue Runde)
func eigene_regeln() -> Dictionary:
	var d := {}; for k: String in REGELN: d[k] = settings.get(k, REGELN[k])
	return d
## Regeln einer Runde uebernehmen ({} = wieder die eigenen). Unbekanntes und Kaputtes faellt heraus. eigen = ich bin der Gastgeber
func setze_runde(d: Dictionary, eigen := false) -> void:
	var neu := {}
	if not d.is_empty(): for k: String in REGELN: var v: Variant = d.get(k); neu[k] = v if d.has(k) and _passt(v, REGELN[k]) and (not WERTE.has(k) or v in WERTE[k]) else REGELN[k]
	eigen = eigen and not neu.is_empty(); if neu == runden_regeln and eigen == runde_eigen: return
	var vor := runden_regeln.is_empty(); runden_regeln = neu; runde_eigen = eigen
	if vor and not state.is_empty(): _welt_merk = {hour = state.get("hour", 15.0), weather = state.get("weather", "klar")}
	elif neu.is_empty(): var m := _welt_merk; _welt_merk = {}; if not m.is_empty() and not state.is_empty(): state.merge(m, true); Events.time_changed.emit(float(m.hour)); Events.weather_changed.emit(str(m.weather))
	regeln_anwenden()
## Eine Regel aendern (Einstellungen, Lobby des Gastgebers). In der eigenen Runde gilt es nur fuer die Runde. In fremden Runden gesperrt: gibt dann false zurueck.
func setze_regel(k: String, v: Variant) -> bool:
	if fremde_runde() and REGELN.has(k): return false
	if runde_eigen and REGELN.has(k): runden_regeln[k] = v
	else: settings[k] = v
	regeln_anwenden(); return true
## Losfahren: Uhr und Wetter stehen schon richtig im Spielstand, bevor main.gd sie an alle meldet
func _menue_wechsel(an: bool) -> void:
	var los := in_menu and not an; in_menu = an; if los and not state.is_empty() and is_inside_tree(): regeln_anwenden(); _erstattung()
## Uhr und Wetter stellen, Rest liest von selbst nach
func regeln_anwenden() -> void:
	var h := get_tree().get_first_node_in_group("himmel") if is_inside_tree() else null; if h and h.get("zeitraffer") != null: h.zeitraffer = float(regel("zeitraffer"))
	if not in_menu and not state.is_empty():
		var z: String = regel("tageszeit"); var w: String = regel("wetter")
		if UHRZEIT.has(z) and absf(float(state.get("hour", 15.0)) - float(UHRZEIT[z])) > .01: state.hour = UHRZEIT[z]; Events.time_changed.emit(float(state.hour))
		if w != "wechselt" and str(state.get("weather", "klar")) != w: state.weather = w; Events.weather_changed.emit(w)
	regeln_neu.emit()

func add_money(d: int) -> void:
	state.money = maxi(0, int(state.money) + d); Events.money_changed.emit(int(state.money), d)
func pay(cost: int) -> bool:
	if int(state.money) < cost: return false
	add_money(-cost); return true
## Teil zur id. _platz = Platz in catalog.parts, einmal beim Laden gebaut (danach nur gelesen, auch aus Nebenfaeden); steht dort etwas anderes (Pruefungen haengen Teile an), wird gesucht
var _platz := {}
func _nummern() -> void:
	var l: Array = catalog.get("parts", []); _platz.clear()
	for i in l.size(): if not _platz.has(l[i].id): _platz[l[i].id] = i
func part(id: String) -> Dictionary:
	var l: Array = catalog.get("parts", []); var i: int = _platz.get(id, -1); if i >= 0 and i < l.size() and l[i].id == id: return l[i]
	for p in catalog.get("parts", []): if p.id == id: return p
	return {}

## Spielstand lesen. Laesst sich die Datei nicht lesen (Absturz oder Stromausfall beim Speichern), gilt die Sicherung.
func _lade_stand() -> Dictionary:
	sichern_fertig()
	for p: String in [SAVE if FileAccess.file_exists(SAVE) else SAVE + ".tmp", SICHERUNG]:                  # .tmp: genau zwischen Loeschen und Umbenennen ausgegangen, der neue Stand liegt fertig daneben
		var l := _lies(p); if l[1] == "gut": return l[0]
		if l[1] == "alt" and not FileAccess.file_exists(VOR_023 if p != SICHERUNG else VOR_023 + ".bak"): zurueckgesetzt = true; _um(p, VOR_023 if p != SICHERUNG else VOR_023 + ".bak"); continue
		if l[1] != "leer" and p != SICHERUNG: push_warning("Spielstand unlesbar oder von aussen geaendert, die Sicherung gilt"); _um(p, KAPUTT)
	return {}
var zurueckgesetzt := false                ## true = gerade eben wurde ein Stand aus 0.2.2 oder frueher beiseitegelegt (das Hauptmenue sagt es einmal)
## Eine Spielstanddatei lesen: [Stand, "gut" | "alt" (ohne Siegel, vor 0.2.3) | "fremd" (jemand hat darin herumgeschrieben) | "kaputt" | "leer"]
static func _lies(p: String) -> Array:
	if not FileAccess.file_exists(p): return [{}, "leer"]
	var t := FileAccess.get_file_as_string(p); var i := t.rfind(SIEGEL)
	if i < 0: return [{}, "alt" if JSON.parse_string(t) is Dictionary else "kaputt"]
	var kern := t.left(i) + "}"; if _siegel(kern) != t.substr(i + SIEGEL.length(), 64): return [{}, "fremd"]
	var d: Variant = JSON.parse_string(kern); return [d, "gut"] if d is Dictionary and not (d as Dictionary).is_empty() else [{}, "kaputt"]
## Pruefzahl ueber den ganzen Text. Haelt niemanden auf, der das Spiel auseinandernimmt, aber Geld in die Datei schreiben (Testgeld-Datei, Editor) geht damit nicht mehr
static func _siegel(t: String) -> String:
	var h := HMACContext.new(); h.start(HashingContext.HASH_SHA256, "ZWEITAKT Heimsheim, Stand ab 0.2.3".to_utf8_buffer()); h.update(t.to_utf8_buffer()); return h.finish().hex_encode()

static func _zahl(x: Variant) -> bool: return (x is float or x is int) and is_finite(float(x))
static func _passt(x: Variant, muster: Variant) -> bool: return _zahl(x) if muster is float or muster is int else typeof(x) == typeof(muster)
## Teile, die es seit 0.2.1 nicht mehr gibt: [Name, Kaufpreis aus 0.2]. Wer sie hatte, bekommt den ganzen Kaufpreis zurueck, am Moped sitzt wieder das Serienteil. Beim Losfahren steht es einmal da (_erstattung)
const ENTFALLEN := {ext_rakete = ["Rakete", 9000], ext_duese = ["Mini-Strahltriebwerk", 14500], ext_sprung = ["Hüpf-Zylinder", 1600], spo_riesig = ["Riesen-Heckflügel", 320], er_dro_80 = ["Freischaltung 80 km/h", 90], er_dro_offen = ["offene Freischaltung", 250], dek_fahne = ["Fahne", 22], dek_fuchs = ["Fuchsschwanz", 15], dek_wuerfel = ["Plüschwürfel", 18]}
## Mit den echten Werten (Dezember) bekam der alte Motor eigene Zylinder, Ritzel und Getriebe. Was dort nicht mehr passt, wird zum Nachfolger, im Regal und am Moped: {Moped: {alt: neu}}. Kostet nichts
const _ALTER_MOTOR := {zyl_60 = "zyl_63", zyl_70 = "zyl_75", zyl_77 = "zyl_75", zyl_70r = "zyl_75", zyl_90 = "zyl_75", rit_14 = "rit_a14", rit_15 = "rit_a14", ver_28 = "ver_24", aus_doppel = "aus_titan"}
const NACHFOLGER := {s50 = _ALTER_MOTOR, star = _ALTER_MOTOR, habicht = {zyl_60 = "zyl_63", zyl_70 = "zyl_75", zyl_77 = "zyl_75", zyl_70r = "zyl_75", zyl_90 = "zyl_75", rit_13 = "rit_h13", rit_15 = "rit_h13", get_4 = "get_4h", ver_28 = "ver_24", aus_doppel = "aus_titan"},
	s51 = {zyl_63 = "zyl_60p"}, s51e = {zyl_63 = "zyl_60p"}, schwalbe = {zyl_63 = "zyl_60p"}, sr50 = {zyl_63 = "zyl_60p"}}
static func _nachfolger(id: String, teile: Dictionary, regal: Variant) -> void:
	var n: Dictionary = NACHFOLGER.get(id, {})
	for k: Variant in teile: if n.has(teile[k]): teile[k] = n[teile[k]]
	if regal is Dictionary: for t: String in n: if regal.has(t): regal[n[t]] = regal[t]; regal.erase(t)
static func _entfallen(s: Dictionary) -> void:
	var geld := 0; var was := []
	for id: Variant in s.bikes:
		var o: Variant = s.owned.get(id); var c: Variant = s.bikes[id]; var am: Dictionary = c.parts if c is Dictionary and c.get("parts") is Dictionary else {}
		for t: String in ENTFALLEN:
			if not (o is Dictionary and o.has(t) or t in am.values()): continue
			geld += int(ENTFALLEN[t][1]); if not ENTFALLEN[t][0] in was: was.append(ENTFALLEN[t][0])
			if o is Dictionary: o.erase(t)
			for k: Variant in am.keys(): if str(am[k]) == t: am.erase(k)                  # _heile setzt dort gleich das Serienteil ein
	if geld > 0: s.money = float(s.money) + geld; s.erstattet = {geld = geld, was = was}
func _erstattung() -> void:
	var e: Variant = state.get("erstattet"); state.erase("erstattet"); if not e is Dictionary or not _zahl(e.get("geld")) or not e.get("was") is Array: return
	var w: Array = e.was; var namen: String = str(w[0]) if w.size() == 1 else ", ".join(w.slice(0, -1)) + " und " + str(w[-1]) if w.size() > 1 else "Teile"
	get_tree().create_timer(3.0).timeout.connect(func() -> void: Events.toast.emit("%s zurück" % load("res://scripts/jobs/wirtschaft.gd").geld(int(e.geld)), "Gibt es nicht mehr: %s. Du hast den ganzen Kaufpreis wieder." % namen, "ok"))
## Alte oder beschaedigte Spielstaende so herrichten, dass jedes Modul damit rechnen kann. Alles Brauchbare bleibt.
func _heile(s: Dictionary) -> Dictionary:
	if s.is_empty() or not catalog.has("bikes"): return s
	var vor_satz := not s.has("motorsatz")            # vor 0.2.3 passte jeder Kolben ueberall
	var n := new_state(); for k: String in n: if not s.has(k) or not _passt(s[k], n[k]): s[k] = n[k]
	for k: String in n.stats: if not _passt(s.stats.get(k), n.stats[k]): s.stats[k] = n.stats[k]
	_entfallen(s); (load("res://scripts/law/verwahrung.gd") as GDScript).heilen(s); s.money = maxi(0, int(s.money)); s.km = maxf(0.0, float(s.km)); s.hour = fposmod(float(s.hour), 24.0)
	if not (s.pos.size() == 3 and s.pos.all(func(x: Variant) -> bool: return _zahl(x) and absf(float(x)) < 20000.0)): s.pos = []
	var teile := {}; for p: Dictionary in catalog.get("parts", []): teile[p.id] = p.slot
	for id: Variant in s.bikes.keys():
		if not catalog.bikes.has(id) or not s.bikes[id] is Dictionary: s.bikes.erase(id); continue
		var c: Dictionary = s.bikes[id]; var serie := stock_config(id); c.bike = id
		for f: String in ["parts", "colors"]:
			if not c.get(f) is Dictionary: c[f] = serie[f]
			for k: Variant in c[f].keys(): if not c[f][k] is String: c[f].erase(k)
			for k: String in serie[f]: if not c[f].has(k): c[f][k] = serie[f][k]
		_nachfolger(id, c.parts, s.owned.get(id))
		for k: Variant in c.parts.keys():
			if not serie.parts.has(k): c.parts.erase(k)
			elif teile.get(c.parts[k], "") != k or not id in (part(c.parts[k]).get("fits", [id]) as Array): c.parts[k] = serie.parts[k]          # Teil gibt es nicht (mehr): Serienteil
		for k: String in ["setup", "design", "kennzeichen", "zulassung", "zustand", "pannen"]: if c.has(k) and not c[k] is Dictionary: c.erase(k)
		if elektrisch(id): c.akku = clampf(float(c.akku), 0.0, 1.0) if _zahl(c.get("akku")) else 1.0; c.fahrstufe = str(c.get("fahrstufe")) if str(c.get("fahrstufe")) in ["eco", "sport", "race"] and c.get("race") is bool else "race"; c.race = true
	if s.bikes.is_empty(): s.bikes = n.bikes
	if not s.bikes.has(s.current): s.current = s.bikes.keys()[0]
	for id: Variant in s.owned.keys(): if not s.owned[id] is Dictionary: s.owned.erase(id)
	for id: String in s.bikes: if not s.owned.has(id): s.owned[id] = {}
	for id: String in s.bikes:
		if vor_satz: Motorsatz.schenke(s.bikes[id], s.owned[id])
		elif not s.bikes[id].get("baustelle", false): Motorsatz.angleichen(s.bikes[id])
	if vor_satz: Motorsatz.angleichen_alle(s.get("jobs"))
	for id: String in s.bikes: if s.bikes[id].has("original") and not s.bikes[id].original is String: s.bikes[id].erase("original")
	if s.has("start") and not (s.start is Dictionary and catalog.bikes.has(s.start.get("moped"))): s.start = {moped = s.current, schild = "klein", alt = true}
	s.erase("passenger"); for k: Variant in s.missions.keys(): if s.missions[k] is Dictionary and s.missions[k].keys() == ["laune"]: s.missions.erase(k)          # Reste aus 0.1, die niemand mehr liest
	return s

func _load(path: String, def: Dictionary) -> Dictionary:
	sichern_fertig()
	var p := path; if not FileAccess.file_exists(p): p = path + ".tmp"; if not FileAccess.file_exists(p): return def          # genau zwischen Loeschen und Umbenennen ausgegangen: der neue Stand liegt fertig daneben
	var d = JSON.parse_string(FileAccess.get_file_as_string(p))
	if not d is Dictionary: return def
	for k in def: if not d.has(k): d[k] = def[k]
	return d
## Speichern haelt nie ein Bild auf: save() merkt nur vor, im naechsten Bild entsteht eine Abschrift, Text und Datei macht ein Nebenfaden.
var _vorgemerkt := {}; var _faden := -1; static var _nr := 0
func _store(path: String, d: Dictionary) -> void:
	if is_inside_tree() and get_tree().get_script() != null: _nr += 1; _schreibe(path, d, _nr); return          # Pruefstaende lesen die Datei sofort wieder
	_vorgemerkt[path] = d
func _process(_dt: float) -> void:
	if _faden >= 0:
		if not WorkerThreadPool.is_task_completed(_faden): return
		Faeden.warte(_faden); _faden = -1
	if _vorgemerkt.is_empty(): return
	var path: String = _vorgemerkt.keys()[0]; var d: Dictionary = (_vorgemerkt[path] as Dictionary).duplicate(true); _vorgemerkt.erase(path); _unterwegs = [path, d]
	_nr += 1; _faden = WorkerThreadPool.add_task(_schreibe.bind(path, d, _nr), false, "Speichern")
var _unterwegs := []
## Alles Vorgemerkte jetzt auf die Platte (Beenden, Einlesen). Wartet nicht auf die Hintergrundaufgaben: Beim Laden der Stadt sind die belegt, und ein Auftrag, der dort noch ansteht,
## wird hier einfach selbst erledigt (kommt er spaeter doch dran, sieht er an der Nummer, dass es schon etwas Neueres gibt).
func sichern_fertig() -> bool:
	var gut := true
	if _faden >= 0 and not _vorgemerkt.has(_unterwegs[0]) and not WorkerThreadPool.is_task_completed(_faden): _nr += 1; gut = _schreibe(_unterwegs[0], _unterwegs[1], _nr)
	for path: String in _vorgemerkt: _nr += 1; gut = _schreibe(path, _vorgemerkt[path], _nr) and gut
	_vorgemerkt.clear(); return gut
func _exit_tree() -> void:
	sichern_fertig(); if _faden >= 0: Faeden.warte(_faden); _faden = -1
## Erst ganz in eine Zwischendatei, die wird zurueckgelesen und verglichen, dann bekommt sie den richtigen Namen. Geht mittendrin das Licht aus, gibt es immer noch einen ganzen Stand:
## die alte Datei, die Sicherung oder die fertige Zwischendatei (_load, _lade_stand). Haelt ein Virenscanner die Datei kurz fest, geht es ein paar Versuche spaeter.
static var _sperre := Mutex.new(); static var _letzte := {}
static func _schreibe(path: String, d: Dictionary, nr := 0) -> bool:
	var t := JSON.stringify(d); if path == SAVE: t = t.left(-1) + SIEGEL + _siegel(t) + "\"}"
	_sperre.lock(); var gut := true
	if nr == 0 or nr >= int(_letzte.get(path, 0)):
		_letzte[path] = maxi(nr, int(_letzte.get(path, 0))); gut = _datei(path + ".tmp", t)
		if gut:                                                          # Platte voll: lieber der alte Stand als ein halber
			if path == SAVE and FileAccess.file_exists(SAVE): _um(SAVE, SICHERUNG)
			gut = _um(path + ".tmp", path) or _datei(path, t)
	_sperre.unlock(); if not gut: printerr("Speichern hat nicht geklappt: ", path)
	return gut
static func _datei(p: String, t: String) -> bool:
	for i in 4:
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f: var ganz := f.store_string(t) and f.get_error() == OK; f.close(); if ganz and FileAccess.get_file_as_string(p) == t: return true
		OS.delay_msec(10)
	return false
static func _um(von: String, nach: String) -> bool:
	var a := ProjectSettings.globalize_path(von); var b := ProjectSettings.globalize_path(nach)
	for i in 10:
		if DirAccess.rename_absolute(a, b) == OK: return true
		OS.delay_msec(15)
	return false
