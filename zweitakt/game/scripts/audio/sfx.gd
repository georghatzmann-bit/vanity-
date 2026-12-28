extends Node
## Effektklaenge. Zugriff von ueberall:
##   const Sfx := preload("res://scripts/audio/sfx.gd")
##   Sfx.go("glas", pos)                         einmal abspielen (pos = null: ohne Ort, z. B. Oberflaeche)
##   var p := Sfx.loop("sirene", auto_node)      Schleife an einem Node3D; p.volume_db / p.pitch_scale frei, p.queue_free() beendet
##   Sfx.pegel(p, db)                            Lautstaerke eines laufenden AudioStreamPlayer (ohne Ort) aendern. NIE p.volume_db je Bild setzen: Absturzgefahr, siehe waechter.gd
##   Regler: Sfx.stumm("vol_music"), Sfx.setze_stumm("vol_music", true), Sfx.uebernehmen(), Instanz probe("vol_engine")
##   Sfx.stream("auto_diesel")                   nur der Klang (AudioStream), fuer eigene Player
## Alternativ ueber die Instanz: get_tree().get_first_node_in_group("sfx").play(name, pos, vol, pitch)
const Faeden := preload("res://scripts/core/faeden.gd")
const DIRS := ["res://assets/audio/fx/", "res://assets/audio/umgebung/"]
## Grundwerte: [Lautstaerke dB, Bezugsabstand m, Tonhoehen-Streuung, Bus]
const DEF := {
	aufprall_leicht = [2.0, 5.0, .08, "FX"], aufprall_mittel = [3.0, 7.0, .07, "FX"], aufprall_schwer = [6.0, 10.0, .05, "FX"], koerper = [2.0, 5.0, .08, "FX"], glas = [2.0, 7.0, .08, "FX"], muelltonne = [2.0, 7.0, .08, "FX"],
	bordstein = [0.0, 5.0, .07, "FX"], landung = [1.0, 6.0, .06, "FX"], gabel_schlag = [-2.0, 4.0, .06, "FX"], kratzen_metall = [1.0, 10.0, 0.0, "FX"],
	turbo_pfeifen = [-2.0, 4.0, 0.0, "Motor"], turbo_abblasen = [-4.0, 6.0, .05, "Motor"], duese_start = [2.0, 12.0, .02, "Motor"], duese_loop = [1.0, 13.0, 0.0, "Motor"], nitro_ende = [-4.0, 5.0, .05, "Motor"], sprung_zisch = [0.0, 7.0, .04, "Motor"], geblaese = [-7.0, 4.0, 0.0, "Motor"], primaer_gerade = [-9.0, 4.0, 0.0, "Motor"],
	kupplung_knall = [-1.0, 5.0, .05, "Motor"], kupplung_hebel = [-6.0, 2.0, .05, "Motor"], getriebe_kratzt = [-3.0, 4.0, .05, "Motor"], reifen_chirp = [-2.0, 7.0, .05, "FX"], kette_riss = [1.0, 6.0, .02, "Motor"], kette_rasselt = [-1.0, 4.0, 0.0, "Motor"], kette_sprung = [0.0, 5.0, .06, "Motor"], kolben_klemmt = [0.0, 7.0, .02, "Motor"], kolben_fresser = [2.0, 8.0, .02, "Motor"],
	scrape = [0.0, 8.0, 0.0, "FX"], scrape_an = [1.0, 7.0, .06, "FX"], sprung_ab = [0.0, 5.0, .06, "FX"], sprung_auf = [0.0, 5.0, .06, "FX"],
	schritt_hart = [0.0, 4.0, .07, "FX"], schritt_kies = [0.0, 4.0, .07, "FX"], schritt_gras = [0.0, 4.0, .07, "FX"], fuss_sprung_ab = [0.0, 4.0, .05, "FX"], fuss_sprung_auf = [0.0, 4.0, .05, "FX"], kleidung = [-1.0, 3.0, .08, "FX"],
	e_kette = [0.0, 3.0, 0.0, "Motor"], e_schub = [0.0, 3.0, 0.0, "Motor"], stadt_tag = [0.0, 10.0, 0.0, "Umgebung"], stadt_nacht = [0.0, 10.0, 0.0, "Umgebung"],
	rollen_tempo = [0.0, 6.0, 0.0, "FX"], rollen_nass = [0.0, 6.0, 0.0, "FX"], bremse_reibt = [-6.0, 9.0, 0.0, "FX"], bremse_scheibe = [-6.0, 9.0, 0.0, "FX"], bremse_piept = [-4.0, 6.0, .04, "FX"], reifen_burnout = [-1.0, 8.0, 0.0, "FX"],
	kette_schnell = [-6.0, 3.0, 0.0, "Motor"], kette_schlag = [-2.0, 4.0, .06, "Motor"], moped_klappert = [0.0, 5.0, .05, "FX"], fahrtwind_schnell = [-1.5, 5.0, 0.0, "Umgebung"], helm_schlag = [0.0, 5.0, .05, "FX"], plastik_bruch = [-1.0, 6.0, .06, "FX"], hupe_50er = [0.0, 9.0, 0.0, "FX"],
	heck_schleift = [-2.0, 7.0, 0.0, "FX"], heck_aufsetzen = [0.0, 6.0, .06, "FX"], raste_schleift = [-4.0, 6.0, 0.0, "FX"],
	bremse_quietscht = [-8.0, 6.0, 0.0, "FX"], bremse_schleift = [-5.0, 5.0, 0.0, "FX"], rad_eiert = [-3.0, 4.0, 0.0, "FX"], platt_walkt = [-1.0, 5.0, 0.0, "FX"], radlager = [-7.0, 4.0, 0.0, "FX"], falschluft = [-7.0, 4.0, 0.0, "Motor"], blech_scheppert = [2.0, 5.0, 0.0, "Motor"], schieben = [-3.0, 3.0, 0.0, "FX"],
	funk = [0.0, 4.0, .03, "Stimmen"], durchsage = [2.0, 13.0, .02, "Stimmen"], anhaltesignal = [-1.5, 16.0, 0.0, "Umgebung"], kelle = [-1.5, 4.0, .04, "Umgebung"], hupe_mehrklang = [0.0, 10.0, 0.0, "FX"], hupe_ente = [0.0, 9.0, 0.0, "FX"], hupe_sirene = [1.0, 14.0, 0.0, "FX"],
	tuerglocke = [0.0, 6.0, .01, "UI"], einkaufswagen = [0.0, 7.0, .05, "Umgebung"], schiebetuer = [0.0, 5.0, .03, "Umgebung"], lueftung = [0.0, 5.0, 0.0, "Umgebung"],
	rollen_asphalt = [0.0, 6.0, 0.0, "FX"], rollen_pflaster = [0.0, 6.0, 0.0, "FX"], rollen_schotter = [3.0, 6.0, 0.0, "FX"], rollen_gras = [0.0, 6.0, 0.0, "FX"], taube = [0.0, 8.0, .05, "Umgebung"], kraehe = [0.0, 12.0, .05, "Umgebung"], kraehe_1 = [0.0, 12.0, .05, "Umgebung"], kraehe_2 = [0.0, 12.0, .05, "Umgebung"],
	knall = [3.0, 9.0, .10, "Motor"], nitro_start = [0.0, 6.0, .03, "Motor"], nitro_loop = [-4.0, 6.0, 0.0, "Motor"], rakete_start = [3.0, 14.0, .03, "Motor"], rakete_loop = [2.0, 14.0, 0.0, "Motor"],
	kick = [0.0, 4.0, .04, "Motor"], jet_anlasser = [0.0, 4.5, .02, "Motor"], jet_patsch = [0.0, 6.0, .08, "Motor"], abstellen = [-2.0, 4.0, .02, "Motor"], schalt_klack = [-5.0, 3.0, .05, "Motor"], staender = [-2.0, 4.0, .03, "FX"], hupe_s51 = [0.0, 9.0, 0.0, "FX"], hupe_schwalbe = [0.0, 9.0, 0.0, "FX"],
	reifen_quietschen = [-2.0, 7.0, 0.0, "FX"], rutschen_schotter = [-1.0, 6.0, 0.0, "FX"], kette = [-6.0, 3.0, 0.0, "Motor"], fahrtwind = [-1.5, 5.0, 0.0, "Umgebung"],
	ratsche = [1.0, 4.0, .04, "UI"], schlagschrauber = [-3.0, 5.0, .03, "UI"], teil_einbau = [-1.0, 4.0, .05, "UI"], spraydose = [-3.0, 4.0, .02, "UI"], kasse = [-1.0, 5.0, .02, "Stimmen"], paket = [0.0, 4.0, .04, "FX"], handy_brummt = [0.0, 3.0, .02, "Stimmen"], geld_aus = [-1.0, 5.0, .03, "Stimmen"], tanken = [-3.0, 4.0, 0.0, "FX"], tank_pumpe = [-2.0, 4.0, 0.0, "FX"], tank_rauscht = [-2.0, 2.5, 0.0, "FX"], tank_haengt = [0.0, 4.0, .04, "FX"], tank_klack = [1.0, 4.0, .03, "FX"], tank_steckt = [-2.0, 3.0, .05, "FX"], tank_greif = [-2.0, 3.0, .05, "FX"], tank_deckel = [-2.0, 3.0, .06, "FX"],
	sirene = [3.5, 24.0, 0.0, "Umgebung"], auto_hupe = [1.5, 14.0, .02, "Umgebung"], auto_hupe_tief = [1.5, 14.0, .02, "Umgebung"], lkw_hupe = [3.5, 20.0, .02, "Umgebung"], auto_benzin = [-6.5, 5.0, 0.0, "Umgebung"], auto_diesel = [-4.5, 6.0, 0.0, "Umgebung"], auto_lkw = [-1.5, 8.0, 0.0, "Umgebung"], auto_sport = [-2.5, 7.0, 0.0, "Umgebung"], auto_rollen = [-3.5, 7.0, 0.0, "Umgebung"], auto_rollen_lkw = [-2.0, 8.0, 0.0, "Umgebung"], auto_nass = [-3.0, 7.0, 0.0, "Umgebung"], bus_tuer = [-1.0, 6.0, .02, "Umgebung"], auto_bremsen = [-1.5, 9.0, .06, "Umgebung"], auto_tuer = [-2.5, 5.0, .05, "Umgebung"], vorbei = [0.0, 6.0, .10, "FX"],
	mund_biss = [0.0, 1.6, .07, "FX"], mund_knusper = [0.0, 1.6, .07, "FX"], mund_kauen = [0.0, 1.2, .05, "FX"], mund_schluck = [0.0, 1.4, .06, "FX"], mund_leer = [0.0, 1.6, .03, "FX"],
	mcd_raum = [0.0, 6.0, 0.0, "FX"], mcd_stimmen = [0.0, 6.0, 0.0, "FX"], mcd_fritteuse = [0.0, 3.0, 0.0, "FX"], mcd_piep = [2.0, 5.0, .0, "FX"], mcd_dampf = [0.0, 4.0, .04, "FX"], mcd_geschirr = [0.0, 5.0, .06, "FX"], mcd_tablett = [0.0, 3.0, .05, "FX"], mcd_heben = [0.0, 3.0, .05, "FX"],
	mcd_nummer = [0.0, 3.0, .05, "FX"], mcd_greifen = [0.0, 2.5, .05, "FX"], mcd_papier = [0.0, 2.5, .06, "FX"], mcd_klappe = [0.0, 4.0, .04, "FX"], mcd_stapel = [0.0, 4.0, .05, "FX"], mcd_tippen = [0.0, 2.0, .06, "FX"], mcd_karte = [0.0, 3.0, 0.0, "FX"], mcd_bon = [0.0, 3.0, .02, "FX"], mcd_stuhl = [0.0, 4.0, .06, "FX"],
	hund_bell = [4.0, 11.0, .03, "FX"], hund_winsel = [-2.0, 6.0, .03, "FX"], hund_hechel = [-10.0, 2.2, 0.0, "FX"],                    # scripts/life/hund.gd
	boeller_klein = [3.0, 16.0, .05, "FX"], boeller_dick = [5.0, 34.0, .03, "FX"], boeller_gross = [6.0, 80.0, .02, "FX"], boeller_echo = [3.0, 110.0, .04, "Umgebung"], lunte = [-6.0, 3.5, .0, "FX"], lunte_an = [2.0, 3.0, .04, "FX"], ohren_pfeifen = [0.0, 5.0, 0.0, "UI"],                    # scripts/shop/boeller.gd
	blitzer = [4.0, 9.0, 0.0, "FX"], foto = [0.0, 5.0, 0.0, "UI"], menge = [0.0, 12.0, 0.0, "Stimmen"], jubel = [1.0, 14.0, .03, "Stimmen"], donner = [0.0, 60.0, .06, "Umgebung"], regen = [0.0, 10.0, 0.0, "Umgebung"],
	amsel = [0.0, 9.0, .04, "Umgebung"], ui_hover = [0.0, 5.0, .02, "UI"], ui_klick = [0.0, 5.0, .02, "UI"], ui_zurueck = [0.0, 5.0, 0.0, "UI"], ui_auf = [0.0, 5.0, 0.0, "UI"], ui_zu = [0.0, 5.0, 0.0, "UI"], ui_erfolg = [0.0, 5.0, 0.0, "Stimmen"], ui_fehler = [0.0, 5.0, 0.0, "Stimmen"], ui_info = [0.0, 5.0, 0.0, "Stimmen"], ui_warnung = [0.0, 5.0, 0.0, "Stimmen"], ui_level = [0.0, 5.0, 0.0, "Stimmen"], stunt = [0.0, 5.0, .03, "Stimmen"],
}
## Andere Schreibweisen, damit niemand den genauen Namen kennen muss
const ALIAS := {
	hover = "ui_hover", klick = "ui_klick", click = "ui_klick", ui_click = "ui_klick", ui_select = "ui_klick", auswahl = "ui_klick", zurueck = "ui_zurueck", back = "ui_zurueck", ui_back = "ui_zurueck", oeffnen = "ui_auf", auf = "ui_auf", ui_open = "ui_auf", schliessen = "ui_zu", zu = "ui_zu", ui_close = "ui_zu", erfolg = "ui_erfolg", success = "ui_erfolg", ok = "ui_erfolg", fehler = "ui_fehler", error = "ui_fehler", info = "ui_info", warnung = "ui_warnung", warn = "ui_warnung", level = "ui_level", epic = "ui_level",
	geld = "kasse", money = "kasse", kaufen = "kasse", bezahlen = "geld_aus", hupe = "hupe_s51", horn = "hupe_s51", crash = "aufprall_schwer", aufprall = "aufprall_mittel", einbau = "teil_einbau", teil = "teil_einbau", spray = "spraydose", lack = "spraydose", schrauber = "schlagschrauber", polizei = "sirene", martinshorn = "sirene", quietschen = "reifen_quietschen", schotter = "rutschen_schotter", wind = "fahrtwind", klack = "schalt_klack", gang = "schalt_klack", seitenstaender = "staender", tonne = "muelltonne", glasbruch = "glas", kratzen = "kratzen_metall", fehlzuendung = "knall", backfire = "knall", crowd = "menge", applaus = "jubel", kickstarter = "kick",
	ui_ok = "ui_klick", hupe_stock = "hupe_s51", hupe_lkw = "lkw_hupe", duese = "duese_loop", rakete = "rakete_loop", nitro = "nitro_loop", turbo = "turbo_pfeifen", abblasen = "turbo_abblasen", sprung = "sprung_zisch", tuer = "tuerglocke", kettenriss = "kette_riss",
}
## Schleifen, die mit play()/go() angestossen werden, hoeren nach so vielen Sekunden von selbst auf (sonst liefen sie ewig)
const DAUER := {auto_hupe = .42, auto_hupe_tief = .5, lkw_hupe = .75, hupe_s51 = .32, hupe_schwalbe = .32, hupe_50er = .32, hupe_ente = .8, hupe_mehrklang = 1.5, hupe_sirene = 3.9, sirene = 2.9, reifen_quietschen = .5, tanken = 2.5, menge = 4.0}
## Fahrklaenge am eigenen Moped: ohne eigene Obergrenze schneidet Godot sie in der Naehe alle bei +3 dB ab, leiser Stoss und harter Stoss waren dann gleich laut
const FEIN := {bordstein = 1, landung = 1, gabel_schlag = 1, sprung_auf = 1, kette_schlag = 1, moped_klappert = 1, bremse_piept = 1, reifen_chirp = 1, helm_schlag = 1, plastik_bruch = 1, aufprall_leicht = 1, scrape_an = 1, heck_aufsetzen = 1}
const VERKLEIDET := ["jet", "ninja", "r125", "sr50", "rocks"]      ## Plastik ringsum: bricht beim Sturz
const Waechter := preload("res://scripts/audio/waechter.gd")
static var inst: Node = null
static var _lib := {}                      ## Name -> Array[AudioStream]
var _p3: Array[AudioStreamPlayer3D] = []
var _p2: Dictionary = {}                   ## Bus -> AudioStreamPlayer (Polyphonic)
var _last := {}                            ## Name -> ms, gegen doppeltes Ausloesen
var _vol_t := 0.0
var _vols := {}
var _hover: Control = null
var _tempo_t := 0.0; var _laut := -30.0    ## Rest der Ruhe nach einem Tempo-Rekord (s, Spielzeit); wie laut Motor, Fahrt und Umgebung gerade sind (dB, geglaettet)
var _enden: Array = []                     ## laufende Schleifen aus play(): [Ende ms, Player, Kennung oder -1, dB]
var _lade := -1; var _motor: GDScript = null
var _probe: AudioStreamPlayer; var _probe_k := ""; var _probe_db := 0.0; var _probe_bis := 0; var _probe_ms := 0; var _merken_t := -1.0          ## Hoerprobe; Speichern kurz nach der letzten Aenderung

static func resolve(n: String) -> String: return ALIAS.get(n, n)

static func streams(n: String) -> Array:
	n = resolve(n)
	if _lib.has(n): return _lib[n]
	var out: Array = []
	for d: String in DIRS:
		for e in [".wav", ".ogg"]:
			if ResourceLoader.exists(d + n + e): out.append(load(d + n + e))
			var i := 1
			while ResourceLoader.exists("%s%s_%d%s" % [d, n, i, e]): out.append(load("%s%s_%d%s" % [d, n, i, e])); i += 1
	if out.is_empty(): push_warning("Klang fehlt: " + n); fehlt[n] = true
	_lib[n] = out; return out
static var fehlt := {}                     ## Namen, die angefragt wurden, aber nicht da sind (fuer dev/test_klang.gd)

## Tonhoehe durch Bewegung (Doppler): aus der Abstandsaenderung zum Ohr, geglaettet. alt = letzter Abstand (< 0: noch keiner)
static func doppler(vorher: float, alt: float, d: float, dt: float) -> float:
	var vr := (d - alt) / maxf(dt, .001) if alt >= 0.0 else 0.0
	if absf(vr) > 90.0: vr = 0.0                                                             # Kameraschnitt
	return lerpf(vorher, 343.0 / (343.0 + vr), 1.0 - exp(-dt * 8.0))

static func stream(n: String) -> AudioStream:
	var a := streams(n); if a.size() < 2: return a[0] if a.size() == 1 else null
	var i := randi() % a.size(); if i == int(_zuletzt.get(n, -1)): i = (i + 1 + randi() % (a.size() - 1)) % a.size()      # nie zweimal hintereinander dieselbe Aufnahme
	_zuletzt[n] = i; return a[i]
static var _zuletzt := {}

static func def(n: String) -> Array: return DEF.get(resolve(n), [0.0, 6.0, .04, "FX"])

## Laufenden Ton lauter oder leiser: erst ab 0,2 dB Unterschied und hoechstens 20-mal je Sekunde (Grund: waechter.gd). Steht der Ton, gilt der Wert sofort
static func pegel(p: AudioStreamPlayer, db: float) -> void:
	if p.playing:
		var now := Time.get_ticks_msec(); if absf(db - p.volume_db) < .2 or now - int(p.get_meta(&"pegel_ms", -99)) < 50: return
		p.set_meta(&"pegel_ms", now)
	p.volume_db = db

static func go(n: String, pos: Variant = null, vol := 0.0, pitch := 1.0) -> void:
	if is_instance_valid(inst): inst.play(n, pos, vol, pitch)

## Schleife (oder Einzelklang) an einem Knoten. Laeuft sofort los.
static func loop(n: String, parent: Node3D, vol := 0.0, start := true) -> AudioStreamPlayer3D:
	var s := stream(n)
	var d := def(n); var p := AudioStreamPlayer3D.new(); p.stream = s; p.volume_db = float(d[0]) + vol; p.unit_size = d[1]; p.bus = str(d[3]); p.max_distance = float(d[1]) * 40.0
	p.attenuation_filter_cutoff_hz = 6500.0; p.attenuation_filter_db = -18.0; p.name = "Klang_" + n; parent.add_child(p)
	if s and start: p.play(randf() * maxf(0.0, s.get_length() - .05) if is_looped(s) else 0.0)
	return p

static func is_looped(s: AudioStream) -> bool:
	return s is AudioStreamWAV and s.loop_mode != AudioStreamWAV.LOOP_DISABLED or s is AudioStreamOggVorbis and s.loop

func _enter_tree() -> void:
	inst = self; add_to_group("sfx"); process_mode = Node.PROCESS_MODE_ALWAYS; name = "sfx"

func _ready() -> void:
	add_child(Waechter.new()); apply_volumes(true)
	for i in 20:
		var p := AudioStreamPlayer3D.new(); p.bus = &"FX"; p.attenuation_filter_cutoff_hz = 6500.0; p.attenuation_filter_db = -18.0; add_child(p); _p3.append(p)
	for b in ["UI", "FX", "Motor", "Umgebung", "Stimmen"]:
		var p := AudioStreamPlayer.new(); var s := AudioStreamPolyphonic.new(); s.polyphony = 16; p.stream = s; p.bus = b; add_child(p); p.play(); _p2[b] = p
	Events.crash.connect(_on_crash); Events.toast.connect(_on_toast); Events.money_changed.connect(_on_money); Events.stunt.connect(_on_stunt)
	Events.speed_camera.connect(func(_k, _l, _f): play("blitzer", _player_pos()))
	Events.mission_started.connect(func(_d): play("ui_info")); Events.mission_ended.connect(func(_d, ok): play("ui_level" if ok else "ui_fehler"))
	Events.busted.connect(func(_f): play("ui_warnung"))
	get_tree().node_added.connect(_hook)
	_hook_all.call_deferred(get_tree().root)
	# Alles im Hintergrund laden, solange der Ladeschirm steht: danach ruckelt kein erster Aufprall und kein erster Motorklang
	_lade = WorkerThreadPool.add_task(_alle_laden, false, "Klaenge laden"); _motor = load("res://scripts/audio/engine_audio.gd"); _motor_vorladen(); Events.bike_config_changed.connect(_motor_vorladen)

func _exit_tree() -> void:
	if _lade >= 0: Faeden.warte(_lade); _lade = -1
	if inst == self: inst = null
func _alle_laden() -> void:
	var l := {}
	for n: String in DEF:
		var a: Array = []
		for d: String in DIRS: for e: String in [".wav", ".ogg"]:
			if ResourceLoader.exists(d + n + e): a.append(load(d + n + e))
			var i := 1
			while ResourceLoader.exists("%s%s_%d%s" % [d, n, i, e]): a.append(load("%s%s_%d%s" % [d, n, i, e])); i += 1
		if not a.is_empty(): l[n] = a
	_merken.call_deferred(l)
func _merken(l: Dictionary) -> void: _lib.merge(l)
func _motor_vorladen() -> void: if Game.has_save() or is_instance_valid(Game.player): _motor.vorladen(Game.config())

func _process(dt: float) -> void:
	_vol_t -= dt
	if _vol_t <= 0.0: _vol_t = .2; apply_volumes(); _laut_messen()
	_tempo_t = maxf(0.0, _tempo_t - dt)
	if not _enden.is_empty(): _ausklingen()
	if _probe and _probe.playing: _probe_lauf()
	if _merken_t > 0.0: _merken_t -= dt; if _merken_t <= 0.0: Game.save_settings()

func _ausklingen() -> void:
	var now := Time.get_ticks_msec()
	for i in range(_enden.size() - 1, -1, -1):
		var e: Array = _enden[i]; var rest := 1.0 - (now - int(e[0])) / 70.0                   # die letzten 70 ms ausblenden
		if rest >= 1.0: continue
		var db := float(e[3]) + linear_to_db(maxf(rest, .0005))
		if int(e[2]) < 0:
			e[1].volume_db = db
			if rest <= 0.0: e[1].stop()
		else:
			var pb := (e[1] as AudioStreamPlayer).get_stream_playback() as AudioStreamPlaybackPolyphonic
			if pb: pb.set_stream_volume(e[2], db); if rest <= 0.0: pb.stop_stream(e[2])
		if rest <= 0.0: _enden.remove_at(i)

## Bus, Einstellung, Vorgabe, Ausgleich dB. 50 % klingt halb so laut (-9,6 dB), 0 % und "stumm" sind wirklich still.
## Der Motor fuehrt: bei Vollgas liegt die Musik rund 10 dB darunter (gemessen mit dev/test_ton.gd)
const MISCHUNG := [["Master", "vol_master", .9, 0.0], ["Motor", "vol_engine", .9, -4.0], ["Musik", "vol_music", .45, 0.0], ["FX", "vol_fx", .9, -1.5], ["Umgebung", "vol_umgebung", .9, 0.0], ["Stimmen", "vol_stimmen", .8, 0.0], ["UI", "vol_ui", .8, 0.0], ["Reden", "vol_reden", .8, 8.0]]
## Uebernimmt die Regler aus Game.settings (laeuft von selbst alle 0,2 s, auch in Pause und Menue; bei Bedarf sofort aufrufbar)
func apply_volumes(force := false) -> void:
	var s: Dictionary = Game.settings
	for kv in MISCHUNG:
		var v := 0.0 if stumm(kv[1]) else clampf(float(s.get(kv[1], kv[2])), 0.0, 1.0)
		if force or _vols.get(kv[0], -1.0) != v:
			_vols[kv[0]] = v; var i := AudioServer.get_bus_index(kv[0]); if i < 0: continue
			AudioServer.set_bus_mute(i, v < .005); AudioServer.set_bus_volume_db(i, linear_to_db(pow(maxf(v, .01), 1.6)) + float(kv[3]))

# ------------------------------------------------------------------ Stumm und Hoerprobe (Einstellungen, Pause, Taste)
static func stumm(k: String) -> bool: var d: Variant = Game.settings.get("stumm"); return d is Dictionary and bool(d.get(k, false))
## Regler stumm oder wieder an. Merkt sich den Reglerstand, gilt sofort und auch nach einem Neustart
static func setze_stumm(k: String, an: bool) -> void:
	if not Game.settings.get("stumm") is Dictionary: Game.settings.stumm = {}
	if an: Game.settings.stumm[k] = true
	else: Game.settings.stumm.erase(k)
	uebernehmen()
static func uebernehmen() -> void:
	if is_instance_valid(inst): inst.apply_volumes(); inst._merken_t = .6
## Hoerprobe zu einem Regler: klingt, solange daran gezogen wird, und kurz danach. Ungefiltert, auch wenn das Spiel angehalten ist.
const PROBEN := {vol_master = "motor", vol_engine = "motor", vol_umgebung = "auto_diesel", vol_fx = "reifen_quietschen", vol_stimmen = "ui_info", vol_reden = "funk_2", vol_ui = "ui_klick"}
const PROBE_S := 1.0
func probe(k: String) -> void:
	var now := Time.get_ticks_msec(); _raum_klar(PROBE_S + .5)
	if k == "vol_music": get_tree().call_group("music", "hoerprobe", 3.0); return
	var n: String = PROBEN.get(k, "ui_klick")
	if n.begins_with("ui_"):
		if now - _probe_ms > 170: _probe_ms = now; play(n)
		return
	_probe_bis = now + int(PROBE_S * 1000.0)
	if _probe_k == k and _probe.playing: return
	var s: AudioStream = null; var db := 0.0; var ton := 1.0
	if n == "motor":                                                         # der eigene Auspuff bei etwa 5000 Umdrehungen
		var na: Array = _motor._namen(Game.config()) if not Game.state.is_empty() else []; var satz: Array = _motor._bank.get(na[0], []) if not na.is_empty() else []
		if na.is_empty() and not Game.state.is_empty():                       # E Ride: das Surren statt eines Auspuffs
			var e: GDScript = load("res://scripts/audio/elektro_audio.gd"); s = (e._satz as Dictionary).get("surren"); ton = 2.0; db = -8.0; if s == null: e.vorladen(); play("kick"); return
		elif satz.size() > 5: s = satz[4]; ton = 5000.0 / 750.0; db = -5.0
		else: _motor.vorladen(Game.config()); play("kick"); return
	else: s = stream(n); db = float(def(n)[0]) - 2.0; if k == "vol_umgebung": play("amsel", null, -8.0)
	if s == null: return
	if _probe == null: _probe = AudioStreamPlayer.new(); add_child(_probe)
	_probe_k = k; _probe.stop(); _probe.stream = s; _probe.bus = "Motor" if n == "motor" else ("Reden" if k == "vol_reden" else str(def(n)[3])); _probe.pitch_scale = ton; _probe_db = db; _probe.volume_db = -60.0; _probe.play()
func _raum_klar(sek: float) -> void: (load("res://scripts/audio/raum.gd") as GDScript).klar_bis = Time.get_ticks_msec() + int(sek * 1000.0)
func _probe_lauf() -> void:
	var rest := (_probe_bis - Time.get_ticks_msec()) * .001; if rest <= -.02: _probe.stop(); _probe_k = ""; return
	pegel(_probe, _probe_db + linear_to_db(clampf(rest / .35, .001, 1.0))); if _probe_k in ["vol_engine", "vol_master"] and _probe.pitch_scale > 3.0: _probe.pitch_scale = lerpf(_probe.pitch_scale, (5000.0 + 1500.0 * sin(Time.get_ticks_msec() * .004)) / 750.0, .2)

## Einmal abspielen. pos = Vector3 oder null (ohne Ort). vol in dB, pitch als Faktor.
func play(n: String, pos: Variant = null, vol := 0.0, pitch := 1.0) -> void:
	n = resolve(n); var now := Time.get_ticks_msec()
	if now - int(_last.get(n, -999)) < 45: return
	_last[n] = now
	var s := stream(n); if s == null: return
	var d := def(n); var pi := pitch * (1.0 + randf_range(-1.0, 1.0) * float(d[2])); var db := float(d[0]) + vol + randf_range(-1.0, .5) * signf(float(d[2]))
	if pos is Vector3:
		var p: AudioStreamPlayer3D = null
		for q in _p3: if not q.playing: p = q; break
		if p == null: p = _p3[0]; _p3.append(_p3.pop_front())
		if not _enden.is_empty(): _enden = _enden.filter(func(e: Array) -> bool: return e[1] != p)
		if is_looped(s): _enden.append([now + int(1000.0 * float(DAUER.get(n, .8))), p, -1, db])
		p.stop(); p.stream = s; p.global_position = pos; p.volume_db = db; p.max_db = clampf(db + 6.0, -24.0, 6.0) if FEIN.has(n) else 3.0; p.pitch_scale = pi; p.unit_size = d[1]; p.max_distance = float(d[1]) * 40.0; p.bus = d[3]; p.play()
	else:
		var p: AudioStreamPlayer = _p2.get(d[3], _p2.FX)
		if not p.playing: p.play()
		var pb := p.get_stream_playback() as AudioStreamPlaybackPolyphonic
		if pb: var id := pb.play_stream(s, 0.0, db, pi); if is_looped(s): _enden.append([now + int(1000.0 * float(DAUER.get(n, .8))), p, id, db])

func _player_pos() -> Variant: return Game.ich().global_position if is_instance_valid(Game.player) else null

func _on_crash(impact: float, pos: Vector3) -> void:
	if impact < 3.0: play("aufprall_leicht", pos, remap(impact, 0.0, 3.0, -10.0, 0.0)); return
	play("aufprall_mittel" if impact < 8.0 else "aufprall_schwer", pos, clampf(remap(impact, 3.0, 16.0, -4.0, 3.0), -4.0, 4.0), clampf(1.12 - impact * .008, .88, 1.1))
	if impact > 4.0: get_tree().create_timer(.09, true, false, true).timeout.connect(play.bind("koerper", pos, clampf(impact * .4 - 5.0, -5.0, 2.0)))
	if impact > 11.0 and randf() < .5: get_tree().create_timer(.14).timeout.connect(play.bind("glas", pos, -5.0))
	if impact > 5.0: get_tree().create_timer(randf_range(.13, .24), true, false, true).timeout.connect(play.bind("helm_schlag", pos + Vector3.UP * .2, clampf(impact * .6 - 12.0, -9.0, 0.0)))      # der Helm schlaegt nach dem Koerper auf
	if impact > 4.0 and str(Game.state.get("bike", "")) in VERKLEIDET: get_tree().create_timer(.03, true, false, true).timeout.connect(play.bind("plastik_bruch", pos, clampf(impact * .6 - 9.0, -7.0, 1.0)))

func _on_toast(_a: String, _b: String, kind: String) -> void:
	match kind:
		"ok": play("ui_erfolg")
		"warn": play("ui_warnung")
		"bad": play("ui_fehler")
		"epic": play("ui_level")
		"money": pass                                           # money_changed klingt schon
		_: play("ui_info")

func _on_money(_v: int, d: int) -> void:
	if d > 0:
		if not _faehrt(): play("kasse")
		elif d > 2: play("stunt", null, _neben_moped())                  # unterwegs springt keine Kassenschublade auf. Das Kilometergeld (1 Euro) bleibt still
	elif d < 0: play("geld_aus")

func _on_stunt(kind: String, points: int, _t: String) -> void:
	if kind == "nearmiss": play("vorbei"); return
	if kind == "speed":                                                       # beim Hochdrehen kommt alle 10 km/h eine Meldung (E Ride: 5 in 2,4 s). Nur die erste klingt, sonst haemmert es ueber den Motor
		var still := _tempo_t > 0.0; _tempo_t = 20.0
		if still: return
	play("stunt", null, clampf(points * .005 - 1.5, -1.5, 0.0) + _neben_moped())

## Punkte und Trickgeld klingen NEBEN dem Moped, nie darueber: ist es leise (E Ride, Stand), sind sie es auch. Ziel im Mitschnitt: nur in den Hoehen (3-11 kHz) 5 bis 9 dB da,
## die lauteste Stelle insgesamt nicht hoeher, als die Fahrt selbst schwankt. Gemessen wird, was gerade wirklich laeuft
func _neben_moped() -> float: return clampf(_laut * .35 + 9.5, -3.0, 7.0)
func _laut_messen() -> void:
	var p := -60.0
	for b: String in ["Motor", "FX", "Umgebung"]: var i := AudioServer.get_bus_index(b); if i >= 0: p = maxf(p, maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)))
	_laut = lerpf(_laut, p, .4)
func _faehrt() -> bool:
	if not is_instance_valid(Game.player): return false
	var st: Variant = Game.player.get("st"); return st != null and absf(float(st.speed)) > 2.0

# --- Knoepfe klingen von selbst. Abschalten: node.set_meta("kein_ton", true). Eigener Ton: set_meta("ton", "ui_auf") -------------------------
func _hook_all(n: Node) -> void:
	_hook(n)
	for c in n.get_children(true): _hook_all(c)

func _hook(n: Node) -> void:
	if n is AudioStreamPlayer3D: Waechter.neu(n); return
	if n is Slider: n.drag_ended.connect(func(_c): play("ui_klick", null, -4.0)); return
	if not n is BaseButton: return
	var b := n as BaseButton
	b.mouse_entered.connect(_on_hover.bind(b)); b.focus_entered.connect(_on_hover.bind(b)); b.pressed.connect(_on_press.bind(b))

func _on_hover(b: BaseButton) -> void:
	if b.disabled or b.has_meta("kein_ton") or _hover == b: return
	_hover = b; play("ui_hover")
func _on_press(b: BaseButton) -> void:
	if not b.has_meta("kein_ton"): play(str(b.get_meta("ton", "ui_klick")))
