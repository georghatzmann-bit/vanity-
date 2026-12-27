extends Node
## SPRECHEN IM SPIEL: Wer in der Naehe ist (45 m), hoert dich, und zwar aus deiner Richtung. Haengt als "Stimme" unter dem Netz (net.stimme), die Arbeit macht der Tonfaden (stimme_faden.gd), klein gemacht wird in stimme_kode.gd.
## DATENSCHUTZ: Das Mikrofon ist zu, bis man es in den Einstellungen anschaltet (stimme_an), und auch dann nur offen, solange man mit anderen faehrt oder die Einstellungen es gerade pruefen.
##   Nichts wird gespeichert. Der Ton geht nur an den Gastgeber und von dort nur an Leute in Hoerweite. Hoeren kann man die anderen auch ohne eigenes Mikrofon.
## Einstellungen: stimme_an · stimme_art "druecken" | "offen" · stimme_geraet ("" = das von Windows) · vol_reden (Bus "Reden", sfx.gd) · Taste "sprechen" (input_setup.gd) · Regel der Runde "sprechen" (Game.REGELN)
##   redet(nr) -> 0..1 (0 = still) · ich_rede() · stumm(nr) · setze_stumm(nr, an) · geraete() -> [[Name, Titel], ...] · fehler = Satz, wenn etwas mit dem Mikrofon nicht geht · neu_oeffnen()
##   pruefen = true, solange die Einstellungen den Pegel zeigen · probe_an(), probe_stand() -> 0..1 Aufnahme, 2 = man hoert sich gerade, -1 = aus · pegel() -> 0..1
##   Gastgeber: verteile(leitung, orte, nr) sagt dem Netzfaden viermal je Sekunde, wer wen hoert
const F := preload("res://scripts/net/stimme_faden.gd")
const Raum := preload("res://scripts/audio/raum.gd")
const Paket := preload("res://scripts/net/paket.gd")
const WEIT := 45.0                           ## Hoerweite in Metern
const RAND := 50.0                           ## erst dahinter ist wieder Schluss (sonst reisst es an der Grenze staendig ab)
const LEISER := -4.0                         ## dB: so viel geht der eigene Motor zurueck, solange jemand spricht
const F_AUF := "Das Mikrofon geht nicht auf. Ist eins angesteckt? In Windows unter Datenschutz, Mikrofon müssen Desktop-Apps es benutzen dürfen."
const F_WEG := "Vom Mikrofon kommt nichts mehr. Steck es neu an oder nimm ein anderes."
const F_STILL := "Vom Mikrofon kommt nur Stille. Ist es am Headset stumm geschaltet?"
var net: Node
var pruefen := false
var fehler := ""
var f := F.new()
var attrappe := Callable()                    ## Tests: liefert Bilder statt des Mikrofons (48 kHz)
var _l := {}                                 ## nr -> {s = Sprecher, ton = AudioStreamPlayer3D oder null, w = Zeit bis zum naechsten Strahl}
var _st := {}                                ## Name -> true: stumm gestellt. Gilt, bis das Spiel zugeht
var _auf := false; var _zu := false; var _zwei := 0; var _nochmal := -1.0; var _geraet := ""; var _leiser := 0.0; var _bus := -1; var _nah := {}; var _gesagt := false; var _erklaert := false; var _pt: AudioStreamPlayer; var _leitung: RefCounted; var _druck := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; f.quelle = _mikrofon; f.gib = _gib; f.hole = _hole; _bus = AudioServer.get_bus_index("MotorIch")
	if net: net.player_left.connect(_weg)
func _exit_tree() -> void: zu()
## Alles zu, sofort (Spiel geht zu)
func zu() -> void:
	_mikro(false); f.halt(); for nr: int in _l.keys(): _weg(nr)
	if _leiser != 0.0 and _bus >= 0: _leiser = 0.0; AudioServer.set_bus_volume_db(_bus, 0.0)

# ------------------------------------------------------------------ fuer Anzeige und Menue
func an() -> bool: return bool(Game.settings.get("stimme_an", false))
func erlaubt() -> bool: return bool(Game.regel("sprechen"))
func runde() -> bool: return net != null and net.online and net.players.size() > 1 and erlaubt()
func redet(nr: int) -> float:
	if net and nr == net.ich: return maxf(.15, f.pegel) if f.spricht else 0.0
	var e: Variant = _l.get(nr); if e == null or e.s.stumm or not e.s.laeuft or Time.get_ticks_usec() * .001 - e.s.zuletzt > 200.0: return 0.0
	return clampf(sqrt(e.s.pegel) * 2.2, .15, 1.0)
func ich_rede() -> bool: return f.spricht
func pegel() -> float: return f.pegel if _auf else 0.0
func offen() -> bool: return _auf
func stumm(nr: int) -> bool: return net.players.has(nr) and _st.has(net.players[nr].name)
func setze_stumm(nr: int, an_: bool) -> void:
	if not net.players.has(nr): return
	if an_: _st[net.players[nr].name] = true
	else: _st.erase(net.players[nr].name)
	if _l.has(nr): _l[nr].s.stumm = an_
	net.geaendert.emit()
static func geraete() -> Array:
	var l := [["", "Das von Windows" if OS.get_name() == "Windows" else "Standard"]]
	for n: String in AudioServer.get_input_device_list(): if n != "Default": l.append([n, n.left(34)])
	return l
func neu_oeffnen() -> void: _mikro(false); _zu = false; _zwei = 0; fehler = ""
func probe_an() -> void: _probe_weg(); f.probe_ab()
func probe_aus() -> void: _probe_weg(); f.probe_aus()
func probe_stand() -> float: return 2.0 if _pt else (f.probe_teil if f.probe == 1 else -1.0)
func _probe_weg() -> void: if _pt: _pt.queue_free(); _pt = null

# ------------------------------------------------------------------ vom Tonfaden gerufen
func _mikrofon() -> PackedVector2Array: var n := AudioServer.get_input_frames_available(); return AudioServer.get_input_frames(n) if n > 0 else PackedVector2Array()
func _gib(b: PackedByteArray) -> void: var l := _leitung; if l: l.rede(b)
func _hole() -> Array: var l := _leitung; return l.hole_rede() if l else []

# ------------------------------------------------------------------ Mikrofon auf und zu
func _mikro(auf: bool) -> void:
	if auf == _auf: return
	if attrappe.is_valid(): _auf = auf; _geraet = str(Game.settings.get("stimme_geraet", "")); f.quelle = attrappe; f.mikro(auf); return
	_auf = auf; if not auf: f.mikro(false); AudioServer.set_input_device_active(false); return
	_geraet = str(Game.settings.get("stimme_geraet", "")); AudioServer.set_input_device(_geraet if _geraet != "" and _geraet in AudioServer.get_input_device_list() else "Default")
	if AudioServer.set_input_device_active(true) == OK: f.mikro(true, int(AudioServer.get_input_mix_rate()))
	else: _auf = false; AudioServer.set_input_device_active(false); _kaputt(F_AUF)
func _kaputt(satz: String) -> void:
	_mikro(false); _zu = true; fehler = satz; if not pruefen and runde(): Events.toast.emit("Dein Mikrofon geht nicht", satz, "warn")
## Kommt noch etwas aus dem Geraet? Abgezogen, abgeschaltet oder von Windows gesperrt: erst einmal neu aufmachen, dann ein Satz und Ruhe
func _wache() -> void:
	if f.ton_ms > 2000.0:
		if _zwei > 0: _kaputt(F_WEG)
		else: _zwei = 1; _mikro(false); _nochmal = .4
	elif f.still_ms > 20000.0: _kaputt(F_STILL)
	elif f.kam > f.rate / 2 and f.still_ms < 500.0: _zwei = 0; fehler = ""

func _process(dt: float) -> void:
	var r := runde(); var lt: RefCounted = net._leitung if r else null
	if lt != _leitung:
		if _leitung: _leitung.rede_an = false
		_leitung = lt; if lt: lt.rede_an = true
	var will := an() and (r or pruefen); _nochmal -= dt
	if _auf and (not will or _geraet != str(Game.settings.get("stimme_geraet", ""))): _mikro(false); _zu = false
	if will and not _auf and _nochmal <= 0.0:
		if _zu and InputMap.has_action("sprechen") and Input.is_action_just_pressed("sprechen"): _zu = false; _zwei = 0; fehler = ""          # nach einem Fehler: Taste druecken = noch einmal versuchen
		if not _zu: _mikro(true)
	if not an():
		_zu = false; fehler = ""
		if r and not _erklaert and InputMap.has_action("sprechen") and Input.is_action_just_pressed("sprechen") and not _schreibt(): _erklaert = true; Events.toast.emit("Dein Mikrofon ist aus", "Einschalten kannst du es in den Einstellungen unter Sprechen.", "info")
	if _auf: _wache()
	if r or _auf: f.los()
	elif f.laeuft(): f.halt()
	_druck = _auf and _taste(); f.taste = _druck; f.dauernd = str(Game.settings.get("stimme_art", "druecken")) == "offen"; f.darf = r and f.probe == 0
	if f.probe == 2 and _pt == null: _probe_zeigen()
	_leute(dt, r)
func _taste() -> bool:
	if not InputMap.has_action("sprechen") or not Input.is_action_pressed("sprechen"): return false
	return not _schreibt()          # wer gerade schreibt, spricht nicht
func _schreibt() -> bool: var o := get_viewport().gui_get_focus_owner(); return o is LineEdit or o is TextEdit
func _probe_zeigen() -> void:
	var x := f.probe_ton; f.probe = 0; if x.size() < 1000: return
	var b := PackedByteArray(); b.resize(x.size() * 2); for i in x.size(): b.encode_s16(i * 2, int(clampf(x[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = 16000; w.data = b; _pt = AudioStreamPlayer.new(); _pt.stream = w; _pt.bus = &"Reden"; add_child(_pt); _pt.finished.connect(_probe_weg); _pt.play()

# ------------------------------------------------------------------ die anderen
func _leute(dt: float, r: bool) -> void:
	var laut := false; var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if r:
		for nr: int in net.players: if nr != net.ich and not _l.has(nr): var s := f.neu(nr); s.stumm = stumm(nr); _l[nr] = {s = s, ton = null, w = 0.0}
	elif _l.size(): for nr: int in _l.keys(): _weg(nr)
	for nr: int in _l:
		var e: Dictionary = _l[nr]; var s: RefCounted = e.s; var t := Time.get_ticks_usec() * .001; var ist: bool = s.laeuft or s._p.size() > 0
		if ist and e.ton == null and not s.stumm: _ton_an(e); if not _gesagt and not an(): _hinweis(nr)
		var k: Variant = net.players[nr].knoten if net.players.has(nr) else null; if is_instance_valid(k): k.redet = redet(nr)
		if e.ton == null: continue
		if not ist and t - s.zuletzt > 4000.0 and t - e.seit > 4000.0: _ton_aus(e); continue
		if not is_instance_valid(k): continue
		var o: Vector3 = k.ort() + Vector3.UP * 1.5; (e.ton as Node3D).global_position = o; s.helm = Raum.helm; if redet(nr) > 0.0 and (cam == null or cam.global_position.distance_to(o) < WEIT): laut = true
		e.w -= dt; if e.w <= 0.0 and cam and ist: e.w = .15; s.wand = _wand(cam, o)
	f.andere = laut; var z := LEISER if laut or f.spricht else 0.0
	if _leiser != z and _bus >= 0: _leiser = move_toward(_leiser, z, dt * (12.0 if z < _leiser else 5.0)); AudioServer.set_bus_volume_db(_bus, _leiser)
## 0 = freie Sicht, .5 = nur ueber die Mauer weg, 1 = Haus dazwischen
func _wand(c: Camera3D, o: Vector3) -> float:
	var w := c.get_world_3d().direct_space_state; if w == null: return 0.0
	var v := c.global_position; var d := 0.0
	for h: float in [0.0, 1.6]:
		var q := PhysicsRayQueryParameters3D.create(v + Vector3.UP * h, o + Vector3.UP * h, 3); var x := w.intersect_ray(q); if not x.is_empty() and not x.collider.has_meta(&"baum"): d += .5
	return d
func _ton_an(e: Dictionary) -> void:
	var g := AudioStreamGenerator.new(); g.mix_rate = 16000.0; g.buffer_length = .2; var p := AudioStreamPlayer3D.new(); p.stream = g; p.bus = &"Reden"; p.unit_size = 9.0; p.max_distance = 52.0; p.max_db = 2.0; p.attenuation_filter_cutoff_hz = 4500.0; p.attenuation_filter_db = -14.0; p.set_meta(&"schnell", true)
	F.Sprecher.haps = maxf(F.Sprecher.haps, minf(1700.0, AudioServer.get_output_latency() * 16000.0))
	add_child(p); var k: Variant = net.players[e.s.nr].knoten if net and net.players.has(e.s.nr) else null; if is_instance_valid(k): p.global_position = k.ort() + Vector3.UP * 1.5
	p.play(); var pb := p.get_stream_playback() as AudioStreamGeneratorPlayback; e.ton = p; e.seit = Time.get_ticks_usec() * .001; if pb: f.setze_pb(e.s, pb, pb.get_frames_available())
func _ton_aus(e: Dictionary) -> void: f.setze_pb(e.s, null, 0); (e.ton as Node).queue_free(); e.ton = null
func _weg(nr: int) -> void:
	if not _l.has(nr): return
	var e: Dictionary = _l[nr]; f.weg(nr); if e.ton: _ton_aus(e)
	_l.erase(nr); var k: Variant = net.players[nr].knoten if net.players.has(nr) else null; if is_instance_valid(k): k.redet = 0.0
func _hinweis(nr: int) -> void: _gesagt = true; Events.toast.emit("%s spricht mit dir" % net.name_von(nr), "Antworten kannst du auch: Einstellungen, Sprechen.", "info")

# ------------------------------------------------------------------ Gastgeber: wer hoert wen
## orte {nr -> Ort}, nrs {peer -> nr}. Ergebnis {nr -> [peer, ...]}, 1 = der Gastgeber selbst
func hoerer(orte: Dictionary, nrs: Dictionary, ich: int) -> Dictionary:
	var l := {}; var alle := nrs.duplicate(); alle[1] = ich; var neu := {}
	for von: int in orte:
		var a := []; var o: Vector3 = orte[von]; l[von] = a; if o == Vector3.INF: continue
		for p: int in alle:
			var q: int = alle[p]; var z: Vector3 = orte.get(q, Vector3.INF); if q == von or z == Vector3.INF: continue
			var k := von * 64 + q; if o.distance_to(z) < (RAND if _nah.has(k) else WEIT): neu[k] = true; a.append(p)
	_nah = neu; return l
func verteile(lt: RefCounted, orte: Dictionary, nrs: Dictionary) -> void: lt.setze_rede(net.ich, hoerer(orte, nrs, net.ich) if erlaubt() else {})
