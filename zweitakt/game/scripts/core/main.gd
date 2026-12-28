extends Node
## Spielablauf: Start -> Laden -> Menue ueber laufender Stadt -> Fahrt. Verbindet die Module, enthaelt selbst keine Spielregeln.
const Schluss := preload("res://scripts/core/schluss.gd")          # gleich mitladen: beim Schliessen zaehlt jede Zehntelsekunde
const WORLD := preload("res://scripts/world/world.gd")
const Startklar := preload("res://scripts/core/startklar.gd")
const Zeitlinie := preload("res://scripts/core/zeitlinie.gd")
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const P := {
	input = "res://scripts/core/input_setup.gd", ui = "res://scripts/ui/ui.gd", bike = "res://scripts/bike/bike.gd", visual = "res://scripts/bike/bike_visual.gd",
	cam = "res://scripts/camera/camera_rig.gd", sfx = "res://scripts/audio/sfx.gd", music = "res://scripts/audio/music.gd", ambience = "res://scripts/audio/ambience.gd",
	missions = "res://scripts/missions/missions.gd", net = "res://scripts/net/net.gd", economy = "res://scripts/career/economy.gd", bestellung = "res://scripts/career/bestellung.gd",
	schau = "res://scripts/camera/mopedschau.gd", jobs = "res://scripts/jobs/jobs.gd", freunde = "res://scripts/life/freunde.gd", laden = "res://scripts/bike/laden.gd",
	admin = "res://scripts/net/admin.gd", sozius = "res://scripts/net/sozius.gd",
}
const START := Vector2(15, 975)            ## Marktplatz
## Kamerafahrten hinter dem Hauptmenue: [von, nach, Blickziel von, Blickziel nach, Sekunden]; y = Meter ueber Gelaende
const MENU_FILM := 27.0                    ## so lange zeigt das Menue zuerst das eigene Moped (mopedschau.gd), dann die Stadt
const MENU_SHOTS := [
	[Vector3(-20, 9, 960), Vector3(-34, 14, 925), Vector3(-56, 11, 894), Vector3(-70, 12, 870), 13.0],
	[Vector3(540, 7, -1150), Vector3(520, 11, -1165), Vector3(489, 4, -1212), Vector3(489, 4, -1212), 13.0],
	[Vector3(180, 70, 1180), Vector3(90, 55, 1140), Vector3(-56, 5, 894), Vector3(-80, 5, 850), 16.0],
]
var world: Node3D
var ui: Node
var bike: Node3D
var cam: Node
var mod := {}
var _menu_cam: Camera3D
var _menu_t := 0.0
var _menu_i := -1                         ## -1 = Mopedfilm, sonst Kamerafahrt aus MENU_SHOTS
var _show: Node3D
var _schau: Node3D
var _blende: ColorRect                    ## kurzes Abdunkeln zwischen zwei Menue-Szenen
var _busy := false
var _zweites := false                      ## es laeuft schon eins (core/einmal.gd): dieses hier geht gleich wieder zu
var _fokus: Node                           ## Fensterwechsel (core/fokus.gd)
var _autosave := 0.0
var _km_from := Vector3.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().auto_accept_quit = false
	if Startklar.arg("--einmal") or not (Startklar.ohne_bild() or Startklar.arg("--fenster") or Startklar.selbsttest() or Startklar.wert("--endeprobe") != ""):          # Pruefungen duerfen mehrere nebeneinander starten
		var E := load("res://scripts/core/einmal.gd") as GDScript; if not E.erster(): _zweites = true; get_tree().quit(); return
		add_child(E.new())
	Startklar.anfang(); load("res://scripts/core/bilder_lader.gd").anmelden(); add_child(Zeitlinie.new()); add_child(Startklar.new()); _fokus = load("res://scripts/core/fokus.gd").new(); _fokus.main = self; add_child(_fokus); add_child(load("res://scripts/net/fassung.gd").new())          # gibt es eine neue Version? Fragt im Hintergrund
	if ResourceLoader.exists(P.input): load(P.input).setup()
	_apply_window(); var grund := Startklar.hindernis()
	if grund != "": Startklar.meldung(self, grund, _start if grund == "ohne_karte" else Callable())
	else:
		if Startklar.wert("--endeprobe") != "": var ep: Node = load("res://scripts/core/endeprobe.gd").new(); ep.main = self; add_child(ep)          # nur zum Messen: schliesst das Spiel in einer bestimmten Lage
		_start()

func _start() -> void:
	# Zuerst das Ladebild, dann alles andere, mit Bildern dazwischen: Das Fenster ist von Anfang an ansprechbar (core/zeitlinie.gd)
	Zeitlinie.laedt = true; await get_tree().process_frame; await Zeitlinie.lies(self, "ui"); ui = _mk("ui")
	if ui:
		ui.fokus = _fokus
		_link("start_new", _on_new); _link("continue_game", _on_continue); _link("start_multiplayer", _on_multi); _link("quit_to_menu", _to_menu)
	Events.request_pause.connect(_anhalten)
	_menu_cam = Camera3D.new(); _menu_cam.fov = 42; _menu_cam.near = .05; _menu_cam.far = 6000; _menu_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(_menu_cam); _menu_cam.make_current(); Game.camera = _menu_cam
	var cl := CanvasLayer.new(); cl.layer = -1; add_child(cl); move_child(cl, ui.get_index() if ui else -1); _blende = ColorRect.new(); _blende.color = Color.BLACK; _blende.set_anchors_preset(Control.PRESET_FULL_RECT); _blende.mouse_filter = Control.MOUSE_FILTER_IGNORE; _blende.modulate.a = 0.0; cl.add_child(_blende)
	Zeitlinie.notiz("Welt anlegen"); world = WORLD.new(); world.process_mode = Node.PROCESS_MODE_PAUSABLE; add_child(world)
	world.progress.connect(func(t: String, _f: float) -> void: Zeitlinie.notiz(t)); if ui and ui.has_method("show_loading"): ui.show_loading(world)
	get_viewport().disable_3d = true                          # hinter dem Ladeschirm sieht man die Stadt nicht: laedt viel schneller
	Startklar.ort("laden"); await get_tree().process_frame; await get_tree().process_frame
	if not Startklar.ohne_bild() and not Startklar.arg("--ohne-vorbereiten"): _vorlauf = load("res://scripts/core/vorlauf.gd").new(); add_child(_vorlauf)          # die Karte uebersetzt schon, waehrend die Stadt laedt
	for k: String in ["sfx", "music", "ambience", "economy", "bestellung"]:
		await Zeitlinie.lies(self, k); var m := _mk(k); if m and ui: move_child(m, ui.get_index())          # im Baum vor der Oberflaeche: die bekommt Tasten zuerst
		await Zeitlinie.atmen(self)
	world.anteil = .72; await world.build()
	for k: String in ["missions", "jobs"]:
		world.melde("Aufträge", .72); await Zeitlinie.lies(self, k); var n := _mk(k, true); await Zeitlinie.atmen(self)
		if n and n.has_method("build"): await n.build(world)
	await Zeitlinie.lies(self, "freunde"); _mk("freunde", true); await Zeitlinie.atmen(self)          # Maxi, Mert, Fabian und Najib (life/freunde.gd)
	await Zeitlinie.lies(self, "net"); await get_tree().process_frame; mod.net = _mk("net"); if mod.net: mod.net.geaendert.connect(_online_neu)
	await Zeitlinie.lies(self, "admin"); _mk("admin", true); await Zeitlinie.atmen(self)          # Admin-Panel und Show (net/admin.gd). Nur wer den Code hat, darf etwas
	await Zeitlinie.lies(self, "sozius"); _mk("sozius", true); await Zeitlinie.atmen(self)          # hinten mitfahren
	_mk("laden"); await get_tree().process_frame; await Zeitlinie.lies(self, "fahrt")          # laden: Strom fuer die E Ride. fahrt: sonst steht das Bild beim Losfahren
	Events.graphics_changed.emit(Game.settings.preset)
	if not Startklar.arg("--ohne-vorbereiten"): await _aufwaermen()          # Schalter nur fuer Pruefungen mit Software-Grafik (Speicher)
	else: get_viewport().disable_3d = false
	var we: Variant = mod.jobs.get("wetten") if mod.get("jobs") else null
	if we is Node and we.has_method("vorbauen"): for id: String in we.PLAETZE: we.vorbauen(id); await get_tree().process_frame
	if ui and "SCHIRME" in ui: for n: String in ui.SCHIRME.values(): if ResourceLoader.exists(ui.P % n): _schirme.append(load(ui.P % n)); await get_tree().process_frame     # alle Bildschirme jetzt einlesen, sonst steht das Bild beim ersten Oeffnen
	for p: String in ["ui/raum3d", "ui/schraub_szene"]:          # Buehne der Garage und die Schraub-Szene mit allem, was sie braucht: das stand sonst beim ersten Oeffnen fast eine Sekunde
		_schirme.append(load("res://scripts/%s.gd" % p)); await get_tree().process_frame
	for w: Callable in load("res://scripts/ui/raum3d.gd").vorrat(): w.call(); await get_tree().process_frame
	_to_menu(); get_tree().set_group("startklar", "an", true)
	if Startklar.selbsttest(): var st: Node = load("res://scripts/core/selbsttest.gd").new(); st.main = self; add_child(st)

var _vorlauf: Node                         ## core/vorlauf.gd, nur beim Laden
## Erste Bilder noch hinter dem Ladeschirm. Beim ersten Start uebersetzt die Grafikkarte dabei alle Shader; das dauert. Darum ein Teilsystem nach dem anderen,
## dann ein paar Blicke in die Stadt: So laeuft der Balken weiter, statt dass das Bild steht.
const BLICKE := [["Marktplatz", Vector3(-20, 9, 960), Vector3(-56, 11, 894)], ["McDonald's", Vector3(540, 7, -1150), Vector3(489, 4, -1212)], ["Finkenweg", Vector3(-240, 3, 1262), Vector3(-275, 2, 1236)]]
func _aufwaermen() -> void:
	var t := Time.get_ticks_msec(); var teile: Array = world.sys.values().filter(func(n: Node) -> bool: return n is Node3D and n.visible); var n := teile.size() + BLICKE.size() + 1; var i := 0; var u := [t]
	var notiz := func(was: String) -> void: print("[Grafik] %s %d ms, Videospeicher %d MB (Bilder %d, Netze %d), Shader %d" % [was, Time.get_ticks_msec() - u[0], Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Startklar.shader()]); u[0] = Time.get_ticks_msec()          # sofort ins Protokoll: nach einem Absturz sieht man, wobei es passiert ist
	if _vorlauf: await _vorlauf.warten(world, .74, .88)
	notiz.call("vorher")
	for s: Node3D in teile: s.visible = false
	await _boden_vor(Vector2(BLICKE[0][1].x, BLICKE[0][1].z))
	_menu_cam.look_at_from_position(BLICKE[0][1] + Vector3.UP * Geo.height(BLICKE[0][1].x, BLICKE[0][1].z), BLICKE[0][2] + Vector3.UP * Geo.height(BLICKE[0][2].x, BLICKE[0][2].z)); get_viewport().disable_3d = false; _himmel_sofort()
	for s: Node3D in teile:
		world.melde("Grafik wird vorbereitet. Das dauert nur beim ersten Mal", .88 + .12 * i / n); await get_tree().process_frame; s.visible = true; await get_tree().process_frame; await get_tree().process_frame; i += 1; notiz.call(s.name)
	for b: Array in BLICKE:
		world.melde("Blick auf: " + b[0], .88 + .12 * i / n); if b != BLICKE[0]: await _boden_vor(Vector2(b[1].x, b[1].z))
		_menu_cam.look_at_from_position(b[1] + Vector3.UP * Geo.height(b[1].x, b[1].z), b[2] + Vector3.UP * Geo.height(b[2].x, b[2].z)); i += 1
		for k in 3: await get_tree().process_frame
		notiz.call(b[0])
	world.melde("Dein Moped", .88 + .12 * i / n); await _boden_vor(START); _show_bike(); _menu_szene(-1); _himmel_sofort()
	for k in 5: await get_tree().process_frame
	notiz.call("Moped"); await Startklar.vorgezeichnet(); if _vorlauf: _vorlauf.queue_free(); _vorlauf = null
	world.melde("Fertig", 1.0); Zeitlinie.laedt = false; print("[Start] Grafik vorbereitet in %d ms, geladen nach %.1f s" % [Time.get_ticks_msec() - t, Time.get_ticks_msec() * .001])

## Bodenkacheln holen, bevor die Kamera hinspringt: sonst wartet das Bild auf die Platte
func _boden_vor(p: Vector2) -> void:
	var g: Node = world.sys.get("ground") if world else null; if g and g.has_method("vorladen"): await g.vorladen(p)

func _mk(k: String, pausable := false) -> Node:
	if not ResourceLoader.exists(P[k]): push_warning("Modul fehlt: " + k); return null
	Zeitlinie.notiz(k + " lesen"); var skript: Script = load(P[k])
	if skript == null or not skript.can_instantiate(): push_error("Modul defekt: " + k); return null
	var n: Node = skript.new(); n.name = k
	if pausable: n.process_mode = Node.PROCESS_MODE_PAUSABLE
	Zeitlinie.notiz(k + " anlegen"); add_child(n); mod[k] = n; Zeitlinie.notiz("nach " + k); return n

func _link(sig: String, fn: Callable) -> void:
	if ui.has_signal(sig): ui.connect(sig, fn)
	else: push_warning("Oberflaeche ohne Signal " + sig)

## Alle 14.000 Knoten der Stadt anzuhalten dauert rund 20 ms. Ein Bild spaeter als der neue Bildschirm: So fallen Aufbau und Anhalten nie ins selbe Bild
var _halt_soll := false
func _anhalten(an: bool) -> void:
	_halt_soll = an; if an: await get_tree().process_frame; await get_tree().process_frame
	if _halt_soll == an: get_tree().paused = an and not _online()
## Runde auf- oder zugemacht, waehrend ein Bildschirm offen ist: Mit Freunden steht die Zeit nie still (sonst haengt man fuer alle anderen fest), allein schon
func _online_neu() -> void:
	if _halt_soll and get_tree().paused == _online(): _anhalten(true)

func _online() -> bool:
	return mod.get("net") != null and not mod.net.players.is_empty()

func _apply_window() -> void:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_user_args().has("--fenster"): return
	Startklar.schirm(); Startklar.fenster(Game.settings.fullscreen)
	Startklar.bildtakt()

var _schirme: Array = []                   ## haelt die Skripte der Bildschirme fest, damit sie im Speicher bleiben
# ------------------------------------------------------------------ Menue
func _to_menu() -> void:
	if bike:
		_remember(); Game.save(); if Game.fuss: Game.fuss.queue_free(); Game.fuss = null
		bike.queue_free(); bike = null; Game.player = null
	if cam: cam.queue_free(); cam = null
	if mod.get("missions") and mod.missions.has_method("abort"): mod.missions.abort()
	if _online(): mod.net.leave()
	_halt_soll = false; get_tree().paused = false; Engine.time_scale = 1.0; Game.in_menu = true; Startklar.ort("menue")
	_show_bike(); _menu_szene(-1); _himmel_sofort()
	if ui: ui.show_menu()
	if Startklar.letztes_ende != "":
		var beim_laden: bool = Startklar.letztes_ende in ["start", "laden"]; Startklar.letztes_ende = ""
		Events.toast.emit("Letztes Mal ging etwas schief", "Darum startet das Spiel jetzt mit sparsamer Grafik im Fenster. Ändern kannst du das in den Einstellungen." if beim_laden else "Das Spiel wurde nicht richtig beendet. Das Protokoll dazu liegt unter Einstellungen, Anzeige, Mehr.", "warn")

func _show_bike() -> void:
	if _show: _show.queue_free(); _show = null
	if not ResourceLoader.exists(P.visual): return
	var cfg: Dictionary = Game.config() if Game.has_save() else Game.stock_config("s51")
	_show = load("res://scripts/bike/fahrzeug.gd").sicht(cfg.bike); add_child(_show); _show.setup(cfg.bike, cfg)
	_show.global_transform = Transform3D(Basis(Vector3.UP, -.6), Vector3(START.x, ground_y(START.x, START.y), START.y))

## Menue-Hintergrund: -1 = eigenes Moped im Werbefilm, sonst Kamerafahrt durch die Stadt
func _menu_szene(i: int) -> void:
	_menu_i = i if i < MENU_SHOTS.size() else -1; _menu_t = 0.0
	if _menu_i < 0 and _schau == null and _show and ResourceLoader.exists(P.schau):
		_schau = load(P.schau).new(); add_child(_schau); _schau.eingabe = false; _schau.versatz = Vector2(.34, 0)
	if _menu_i < 0 and _schau and _show:
		_schau.zeige(_show); _schau.film(true); var sky: Node = world.sys.get("sky"); _schau.studio(sky != null and float(sky.nacht) > .25, .6)
	else:
		_menu_i = maxi(_menu_i, 0)
		if _schau: _schau.studio(false); _schau.zeige(null)
		_menu_cam.make_current(); Game.camera = _menu_cam

func _himmel_sofort() -> void:
	var sky: Node = world.sys.get("sky")
	if sky and sky.has_method("sofort"): sky.sofort()

func ground_y(x: float, z: float) -> float:
	var g: Node = world.sys.get("ground")
	return g.ground_y(x, z) if g and g.has_method("ground_y") else Geo.height(x, z)

func _process(dt: float) -> void:
	if Game.in_menu:
		if world == null or not world.is_inside_tree() or _show == null: return
		if ui and ui.oberster() and ui.oberster().vorhang < 0.0: _blende.modulate.a = 0.0; return          # Werkstatt und Startmoped haben ihre eigene Buehne: der Film wartet
		_menu_t += dt; var dauer: float = MENU_FILM if _menu_i < 0 else MENU_SHOTS[_menu_i][4]
		_blende.modulate.a = maxf(smoothstep(dauer - .5, dauer, _menu_t), 1.0 - smoothstep(0.0, .7, _menu_t))
		if _menu_t > dauer: _menu_szene(_menu_i + 1)
		if _menu_i < 0: return
		var s: Array = MENU_SHOTS[_menu_i]
		var f: float = smoothstep(0.0, 1.0, _menu_t / s[4]) * .35 + _menu_t / s[4] * .65
		var a: Vector3 = s[0].lerp(s[1], f); var b: Vector3 = s[2].lerp(s[3], f)
		a.y += Geo.height(a.x, a.z); b.y += Geo.height(b.x, b.z); _menu_cam.look_at_from_position(a, b)
	elif bike and not get_tree().paused:
		var p := bike.global_position
		if _km_from != Vector3.ZERO and p.distance_to(_km_from) < 60.0: Game.state.km = float(Game.state.km) + p.distance_to(_km_from) * .001
		_km_from = p; _autosave += dt
		if _autosave > 45.0: _autosave = 0.0; _remember(); Game.save()

## Zu Fuss: der Spieler neben seinem Moped (bike/zufuss.gd, danach Game.fuss). Stand er beim Speichern irgendwo, geht es genau dort weiter
func _zu_fuss_an(fresh: bool) -> void:
	var f: Node3D = load("res://scripts/bike/zufuss.gd").new(); add_child(f); f.verbinde(bike)
	if not fresh and not _online(): f.laden()
	else: Game.state.erase("zufuss")
	if f.zustand == 0: f.verwahrt_weg()                                                      # sitzt er drauf, obwohl es bei der Polizei stand: Gebuehr zahlen oder anschreiben, nie ohne Moped
func _remember() -> void:
	if bike == null: return
	if Game.fuss: Game.fuss.merken()
	Game.state.pos = [bike.global_position.x, bike.global_position.z, bike.global_rotation.y]

# ------------------------------------------------------------------ Fahrt
## wahl = {moped = "schwalbe"} aus ui/startwahl.gd, leer = S51
func _on_new(wahl := {}) -> void:
	Game.start_new(wahl); await _begin(true)

func _on_continue() -> void:
	if not Game.has_save(): Game.start_new()
	await _begin(false)

func _on_multi(mode: String, code: String, player_name: String) -> void:
	if not Game.has_save(): Game.start_new()
	if player_name.strip_edges() != "": Game.settings.name = player_name.strip_edges().left(20); Game.save_settings()
	if mod.get("net") == null: Events.net_status.emit("Online geht gerade nicht.", false); return
	var ok: bool = mod.net.online or (await mod.net.host() if mode == "host" else await mod.net.join(code))          # die Lobby hat meistens schon verbunden
	if ok: await _begin(false)

func _begin(fresh: bool) -> void:
	if _busy: return
	_busy = true; Game.in_menu = false; Startklar.ort("fahrt")
	if _schau: _schau.queue_free(); _schau = null
	if _show: _show.queue_free(); _show = null
	_blende.modulate.a = 0.0
	if mod.get("jobs") and mod.jobs.has_method("_pruefe_stand"): mod.jobs._pruefe_stand()          # neues Spiel: der alte Auftrag muss weg sein, bevor Anzeige und Geschichte starten
	var at := START; var yaw := -.6; var pos: Array = Game.state.get("pos", [])
	if not fresh and pos.size() == 3: at = Vector2(pos[0], pos[1]); yaw = pos[2]
	if _online() and Zuhause.da(): var heim := Zuhause.platz(Zuhause.andere()); at = heim[0]; yaw = heim[1]          # online beginnt jeder vor seiner Garage
	await _boden_vor(at)
	bike = load("res://scripts/bike/fahrzeug.gd").neu(str(Game.config().get("bike", "s51"))); bike.name = "Moped"; bike.process_mode = Node.PROCESS_MODE_PAUSABLE; add_child(bike); bike.setup(Game.config()); Game.player = bike
	bike.teleport(Vector3(at.x, ground_y(at.x, at.y) + .05, at.y), yaw)
	_zu_fuss_an(fresh); Zuhause.anmelden()
	cam = _mk("cam", true)
	if cam:
		cam.follow(bike)
		if cam.has_method("schnitt"): cam.schnitt()
	_km_from = Vector3.ZERO; Events.time_changed.emit(float(Game.state.hour)); Events.weather_changed.emit(str(Game.state.weather)); Events.money_changed.emit(int(Game.state.money), 0)
	_himmel_sofort()
	if ui: ui.start_game()
	if cam: cam.cam.make_current(); Game.camera = cam.cam; if cam.has_method("schnitt"): cam.schnitt()          # die Startwahl gibt beim Schliessen die Kamera vom Menuefilm zurueck
	if fresh and mod.get("missions") and mod.missions.has_method("start_story"): mod.missions.start_story()
	Game.save(); _busy = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _zweites:
		Schluss.los(self)          # sichern, Fenster weg, Tschuess, Ende: unter 1,5 s, egal was gerade laeuft
