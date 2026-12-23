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
}
static var inst: Node = null
static var _lib := {}                      ## Name -> Array[AudioStream]
var _p3: Array[AudioStreamPlayer3D] = []
var _p2: Dictionary = {}                   ## Bus -> AudioStreamPlayer (Polyphonic)
var _last := {}                            ## Name -> ms, gegen doppeltes Ausloesen
var _vol_t := 0.0
var _vols := {}
var _hover: Control = null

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
	if out.is_empty(): push_warning("Klang fehlt: " + n)
	_lib[n] = out; return out

static func stream(n: String) -> AudioStream:
	var a := streams(n)
	return a[randi() % a.size()] if not a.is_empty() else null

static func def(n: String) -> Array: return DEF.get(resolve(n), [0.0, 6.0, .04, "FX"])

static func go(n: String, pos: Variant = null, vol := 0.0, pitch := 1.0) -> void:
	if is_instance_valid(inst): inst.play(n, pos, vol, pitch)

## Schleife (oder Einzelklang) an einem Knoten. Laeuft sofort los.
static func loop(n: String, parent: Node3D, vol := 0.0, start := true) -> AudioStreamPlayer3D:
	var s := stream(n)
	var d := def(n); var p := AudioStreamPlayer3D.new(); p.stream = s; p.volume_db = float(d[0]) + vol; p.unit_size = d[1]; p.bus = d[3]; p.max_distance = float(d[1]) * 40.0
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

func _process(dt: float) -> void:
	_vol_t -= dt
	if _vol_t <= 0.0: _vol_t = .2; apply_volumes()

## Uebernimmt die Regler aus Game.settings (laeuft von selbst alle 0,2 s, bei Bedarf sofort aufrufbar)
func apply_volumes(force := false) -> void:
	var s: Dictionary = Game.settings
	for kv in [["Master", "vol_master", .9], ["Motor", "vol_engine", .9], ["Musik", "vol_music", .55], ["FX", "vol_fx", .9], ["Umgebung", "vol_fx", .9], ["UI", "vol_ui", .8]]:
		var v := clampf(float(s.get(kv[1], kv[2])), 0.0, 1.0)
		if force or _vols.get(kv[0], -1.0) != v:
			_vols[kv[0]] = v; var i := AudioServer.get_bus_index(kv[0])
			if i >= 0: AudioServer.set_bus_volume_db(i, linear_to_db(pow(v, 1.6)) if v > .001 else -80.0)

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
		p.stop(); p.stream = s; p.global_position = pos; p.volume_db = db; p.pitch_scale = pi; p.unit_size = d[1]; p.max_distance = float(d[1]) * 40.0; p.bus = d[3]; p.play()
	else:
		var p: AudioStreamPlayer = _p2.get(d[3], _p2.FX)
		if not p.playing: p.play()
		var pb := p.get_stream_playback() as AudioStreamPlaybackPolyphonic
		if pb: pb.play_stream(s, 0.0, db, pi)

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
