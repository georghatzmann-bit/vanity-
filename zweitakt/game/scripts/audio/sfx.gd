extends Node
## Effektklaenge. Zugriff von ueberall:
##   const Sfx := preload("res://scripts/audio/sfx.gd")
##   Sfx.go("glas", pos)                         einmal abspielen (pos = null: ohne Ort, z. B. Oberflaeche)
##   var p := Sfx.loop("sirene", auto_node)      Schleife an einem Node3D; p.volume_db / p.pitch_scale frei, p.queue_free() beendet
##   Sfx.stream("auto_diesel")                   nur der Klang (AudioStream), fuer eigene Player
## Alternativ ueber die Instanz: get_tree().get_first_node_in_group("sfx").play(name, pos, vol, pitch)
const DIRS := ["res://assets/audio/fx/", "res://assets/audio/umgebung/"]
## Grundwerte: [Lautstaerke dB, Bezugsabstand m, Tonhoehen-Streuung, Bus]
const DEF := {
	aufprall_leicht = [2.0, 5.0, .08, "FX"], aufprall_mittel = [3.0, 7.0, .07, "FX"], aufprall_schwer = [4.0, 10.0, .05, "FX"], koerper = [2.0, 5.0, .08, "FX"], glas = [2.0, 7.0, .08, "FX"], muelltonne = [2.0, 7.0, .08, "FX"],
	bordstein = [0.0, 5.0, .07, "FX"], landung = [1.0, 6.0, .06, "FX"], gabel_schlag = [-2.0, 4.0, .06, "FX"], kratzen_metall = [0.0, 7.0, 0.0, "FX"],
	turbo_pfeifen = [-2.0, 4.0, 0.0, "Motor"], turbo_abblasen = [-4.0, 6.0, .05, "Motor"], duese_start = [2.0, 12.0, .02, "Motor"], duese_loop = [1.0, 13.0, 0.0, "Motor"], nitro_ende = [-4.0, 5.0, .05, "Motor"], sprung_zisch = [0.0, 7.0, .04, "Motor"], geblaese = [-7.0, 4.0, 0.0, "Motor"], primaer_gerade = [-9.0, 4.0, 0.0, "Motor"],
	kupplung_knall = [-1.0, 5.0, .05, "Motor"], kupplung_hebel = [-6.0, 2.0, .05, "Motor"], getriebe_kratzt = [-3.0, 4.0, .05, "Motor"], reifen_chirp = [-2.0, 7.0, .05, "FX"], kette_riss = [1.0, 6.0, .02, "Motor"], kette_rasselt = [-4.0, 4.0, 0.0, "Motor"], kette_sprung = [0.0, 5.0, .06, "Motor"], kolben_klemmt = [0.0, 7.0, .02, "Motor"], kolben_fresser = [2.0, 8.0, .02, "Motor"],
	heck_schleift = [-2.0, 7.0, 0.0, "FX"], heck_aufsetzen = [0.0, 6.0, .06, "FX"], raste_schleift = [-4.0, 6.0, 0.0, "FX"],
	bremse_quietscht = [-8.0, 6.0, 0.0, "FX"], bremse_schleift = [-5.0, 5.0, 0.0, "FX"], rad_eiert = [-3.0, 4.0, 0.0, "FX"], platt_walkt = [-1.0, 5.0, 0.0, "FX"], radlager = [-7.0, 4.0, 0.0, "FX"], falschluft = [-7.0, 4.0, 0.0, "Motor"], blech_scheppert = [2.0, 5.0, 0.0, "Motor"], schieben = [-3.0, 3.0, 0.0, "FX"],
	funk = [0.0, 4.0, .03, "FX"], anhaltesignal = [0.0, 16.0, 0.0, "FX"], kelle = [0.0, 4.0, .04, "FX"], hupe_mehrklang = [0.0, 10.0, 0.0, "FX"], hupe_ente = [0.0, 9.0, 0.0, "FX"], hupe_sirene = [1.0, 14.0, 0.0, "FX"],
	tuerglocke = [0.0, 6.0, .01, "UI"], einkaufswagen = [0.0, 7.0, .05, "Umgebung"], schiebetuer = [0.0, 5.0, .03, "Umgebung"], lueftung = [0.0, 5.0, 0.0, "Umgebung"],
	rollen_asphalt = [0.0, 6.0, 0.0, "FX"], rollen_pflaster = [0.0, 6.0, 0.0, "FX"], rollen_schotter = [0.0, 6.0, 0.0, "FX"], rollen_gras = [0.0, 6.0, 0.0, "FX"], taube = [0.0, 8.0, .05, "Umgebung"], kraehe = [0.0, 12.0, .05, "Umgebung"], kraehe_1 = [0.0, 12.0, .05, "Umgebung"], kraehe_2 = [0.0, 12.0, .05, "Umgebung"],
	knall = [3.0, 9.0, .10, "Motor"], nitro_start = [0.0, 6.0, .03, "Motor"], nitro_loop = [-4.0, 6.0, 0.0, "Motor"], rakete_start = [3.0, 14.0, .03, "Motor"], rakete_loop = [2.0, 14.0, 0.0, "Motor"],
	kick = [0.0, 4.0, .04, "Motor"], abstellen = [-2.0, 4.0, .02, "Motor"], schalt_klack = [-5.0, 3.0, .05, "Motor"], staender = [-2.0, 4.0, .03, "FX"], hupe_s51 = [0.0, 9.0, 0.0, "FX"], hupe_schwalbe = [0.0, 9.0, 0.0, "FX"],
	reifen_quietschen = [-2.0, 7.0, 0.0, "FX"], rutschen_schotter = [-1.0, 6.0, 0.0, "FX"], kette = [-6.0, 3.0, 0.0, "Motor"], fahrtwind = [0.0, 5.0, 0.0, "FX"],
	ratsche = [-2.0, 4.0, .04, "UI"], schlagschrauber = [-3.0, 5.0, .03, "UI"], teil_einbau = [-1.0, 4.0, .05, "UI"], spraydose = [-3.0, 4.0, .02, "UI"], kasse = [-1.0, 5.0, .02, "UI"], geld_aus = [-1.0, 5.0, .03, "UI"], tanken = [-3.0, 4.0, 0.0, "FX"],
	sirene = [5.0, 24.0, 0.0, "FX"], auto_hupe = [3.0, 14.0, .02, "FX"], auto_hupe_tief = [3.0, 14.0, .02, "FX"], lkw_hupe = [5.0, 20.0, .02, "FX"], auto_benzin = [-5.0, 5.0, 0.0, "FX"], auto_diesel = [-3.0, 6.0, 0.0, "FX"], auto_lkw = [0.0, 8.0, 0.0, "FX"], auto_sport = [-1.0, 7.0, 0.0, "FX"], auto_rollen = [-2.0, 7.0, 0.0, "FX"], auto_bremsen = [0.0, 9.0, .06, "FX"], auto_tuer = [-1.0, 5.0, .05, "FX"], vorbei = [0.0, 6.0, .10, "FX"],
	blitzer = [0.0, 9.0, 0.0, "FX"], foto = [0.0, 5.0, 0.0, "UI"], menge = [0.0, 12.0, 0.0, "FX"], jubel = [1.0, 14.0, .03, "FX"], donner = [0.0, 60.0, .06, "Umgebung"], regen = [0.0, 10.0, 0.0, "Umgebung"],
	ui_hover = [0.0, 5.0, .02, "UI"], ui_klick = [0.0, 5.0, .02, "UI"], ui_zurueck = [0.0, 5.0, 0.0, "UI"], ui_auf = [0.0, 5.0, 0.0, "UI"], ui_zu = [0.0, 5.0, 0.0, "UI"], ui_erfolg = [0.0, 5.0, 0.0, "UI"], ui_fehler = [0.0, 5.0, 0.0, "UI"], ui_info = [0.0, 5.0, 0.0, "UI"], ui_warnung = [0.0, 5.0, 0.0, "UI"], ui_level = [0.0, 5.0, 0.0, "UI"], stunt = [-1.0, 5.0, .03, "UI"],
}
## Andere Schreibweisen, damit niemand den genauen Namen kennen muss
const ALIAS := {
	hover = "ui_hover", klick = "ui_klick", click = "ui_klick", ui_click = "ui_klick", ui_select = "ui_klick", auswahl = "ui_klick", zurueck = "ui_zurueck", back = "ui_zurueck", ui_back = "ui_zurueck", oeffnen = "ui_auf", auf = "ui_auf", ui_open = "ui_auf", schliessen = "ui_zu", zu = "ui_zu", ui_close = "ui_zu", erfolg = "ui_erfolg", success = "ui_erfolg", ok = "ui_erfolg", fehler = "ui_fehler", error = "ui_fehler", info = "ui_info", warnung = "ui_warnung", warn = "ui_warnung", level = "ui_level", epic = "ui_level",
	geld = "kasse", money = "kasse", kaufen = "kasse", bezahlen = "geld_aus", hupe = "hupe_s51", horn = "hupe_s51", crash = "aufprall_schwer", aufprall = "aufprall_mittel", einbau = "teil_einbau", teil = "teil_einbau", spray = "spraydose", lack = "spraydose", schrauber = "schlagschrauber", polizei = "sirene", martinshorn = "sirene", quietschen = "reifen_quietschen", schotter = "rutschen_schotter", wind = "fahrtwind", klack = "schalt_klack", gang = "schalt_klack", seitenstaender = "staender", tonne = "muelltonne", glasbruch = "glas", kratzen = "kratzen_metall", fehlzuendung = "knall", backfire = "knall", crowd = "menge", applaus = "jubel", kickstarter = "kick",
	ui_ok = "ui_klick", hupe_stock = "hupe_s51", hupe_lkw = "lkw_hupe", duese = "duese_loop", rakete = "rakete_loop", nitro = "nitro_loop", turbo = "turbo_pfeifen", abblasen = "turbo_abblasen", sprung = "sprung_zisch", tuer = "tuerglocke", kettenriss = "kette_riss",
}
## Schleifen, die mit play()/go() angestossen werden, hoeren nach so vielen Sekunden von selbst auf (sonst liefen sie ewig)
const DAUER := {auto_hupe = .42, auto_hupe_tief = .5, lkw_hupe = .75, hupe_s51 = .32, hupe_schwalbe = .32, hupe_ente = .8, hupe_mehrklang = 1.5, hupe_sirene = 3.9, sirene = 3.0, reifen_quietschen = .5, tanken = 2.5, menge = 4.0}
static var inst: Node = null
static var _lib := {}                      ## Name -> Array[AudioStream]
var _p3: Array[AudioStreamPlayer3D] = []
var _p2: Dictionary = {}                   ## Bus -> AudioStreamPlayer (Polyphonic)
var _last := {}                            ## Name -> ms, gegen doppeltes Ausloesen
var _vol_t := 0.0
var _vols := {}
var _hover: Control = null
var _enden: Array = []                     ## laufende Schleifen aus play(): [Ende ms, Player, Kennung oder -1, dB]
var _lade := -1; var _motor: GDScript = null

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
	var a := streams(n)
	return a[randi() % a.size()] if not a.is_empty() else null

static func def(n: String) -> Array: return DEF.get(resolve(n), [0.0, 6.0, .04, "FX"])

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
	apply_volumes(true)
	for i in 20:
		var p := AudioStreamPlayer3D.new(); p.attenuation_filter_cutoff_hz = 6500.0; p.attenuation_filter_db = -18.0; add_child(p); _p3.append(p)
	for b in ["UI", "FX", "Motor", "Umgebung"]:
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
	if _lade >= 0: WorkerThreadPool.wait_for_task_completion(_lade); _lade = -1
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
	if _vol_t <= 0.0: _vol_t = .2; apply_volumes()
	if not _enden.is_empty(): _ausklingen()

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

## Bus, Einstellung, Vorgabe, Ausgleich dB. Der Ausgleich haelt den Motor neben der Musik ertraeglich (gemessen mit synth_audio.py fahrt)
const MISCHUNG := [["Master", "vol_master", .9, 0.0], ["Motor", "vol_engine", .9, -4.0], ["Musik", "vol_music", .55, 2.5], ["FX", "vol_fx", .9, -1.5], ["Umgebung", "vol_fx", .9, 0.0], ["UI", "vol_ui", .8, 0.0]]
## Uebernimmt die Regler aus Game.settings (laeuft von selbst alle 0,2 s, bei Bedarf sofort aufrufbar)
func apply_volumes(force := false) -> void:
	var s: Dictionary = Game.settings
	for kv in MISCHUNG:
		var v := clampf(float(s.get(kv[1], kv[2])), 0.0, 1.0)
		if force or _vols.get(kv[0], -1.0) != v:
			_vols[kv[0]] = v; var i := AudioServer.get_bus_index(kv[0])
			if i >= 0: AudioServer.set_bus_volume_db(i, linear_to_db(pow(v, 1.6)) + float(kv[3]) if v > .001 else -80.0)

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
		p.stop(); p.stream = s; p.global_position = pos; p.volume_db = db; p.pitch_scale = pi; p.unit_size = d[1]; p.max_distance = float(d[1]) * 40.0; p.bus = d[3]; p.play()
	else:
		var p: AudioStreamPlayer = _p2.get(d[3], _p2.FX)
		if not p.playing: p.play()
		var pb := p.get_stream_playback() as AudioStreamPlaybackPolyphonic
		if pb: var id := pb.play_stream(s, 0.0, db, pi); if is_looped(s): _enden.append([now + int(1000.0 * float(DAUER.get(n, .8))), p, id, db])

func _player_pos() -> Variant: return Game.player.global_position if is_instance_valid(Game.player) else null

func _on_crash(impact: float, pos: Vector3) -> void:
	if impact < 3.0: play("aufprall_leicht", pos, remap(impact, 0.0, 3.0, -10.0, 0.0)); return
	play("aufprall_mittel" if impact < 8.0 else "aufprall_schwer", pos, clampf(remap(impact, 3.0, 16.0, -4.0, 3.0), -4.0, 4.0), clampf(1.12 - impact * .008, .88, 1.1))
	if impact > 4.0: get_tree().create_timer(.09, true, false, true).timeout.connect(play.bind("koerper", pos, clampf(impact * .4 - 5.0, -5.0, 2.0)))
	if impact > 11.0 and randf() < .5: get_tree().create_timer(.14).timeout.connect(play.bind("glas", pos, -5.0))

func _on_toast(_a: String, _b: String, kind: String) -> void:
	match kind:
		"ok": play("ui_erfolg")
		"warn": play("ui_warnung")
		"bad": play("ui_fehler")
		"epic": play("ui_level")
		"money": pass                                           # money_changed klingt schon
		_: play("ui_info")

func _on_money(_v: int, d: int) -> void:
	if d > 0: play("kasse")
	elif d < 0: play("geld_aus")

func _on_stunt(kind: String, points: int, _t: String) -> void:
	if kind == "nearmiss": play("vorbei"); return
	play("stunt", null, clampf(points * .01 - 3.0, -3.0, 2.0), clampf(1.0 + points * .00012, 1.0, 1.25))

# --- Knoepfe klingen von selbst. Abschalten: node.set_meta("kein_ton", true). Eigener Ton: set_meta("ton", "ui_auf") -------------------------
func _hook_all(n: Node) -> void:
	_hook(n)
	for c in n.get_children(true): _hook_all(c)

func _hook(n: Node) -> void:
	if n is Slider: n.drag_ended.connect(func(_c): play("ui_klick", null, -4.0)); return
	if not n is BaseButton: return
	var b := n as BaseButton
	b.mouse_entered.connect(_on_hover.bind(b)); b.focus_entered.connect(_on_hover.bind(b)); b.pressed.connect(_on_press.bind(b))

func _on_hover(b: BaseButton) -> void:
	if b.disabled or b.has_meta("kein_ton") or _hover == b: return
	_hover = b; play("ui_hover")
func _on_press(b: BaseButton) -> void:
	if not b.has_meta("kein_ton"): play(str(b.get_meta("ton", "ui_klick")))
