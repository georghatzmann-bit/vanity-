extends Node
## TONWAECHTER: haelt Godots Tonserver ruhig, damit das Spiel nicht abstuerzt. Haengt unter sfx.gd, laeuft von selbst und kennt jeden AudioStreamPlayer3D im Spiel.
##
## Warum es ihn gibt (Godot 4.7, audio_server.cpp, set_playback_bus_volumes_linear): Jede neue Lautstaerke legt einen Speicherblock an, der alte wird zwei Bilder spaeter
## geloescht. Liest der Tonfaden gerade darin und bekommt in dem Moment keine Rechenzeit, liest er geloeschten Speicher: Absturz ("malloc(): corrupted ...").
##
## 1. DIE SCHRANKE verhindert den Absturz. Der Tonfaden haelt beim Mischen in jedem Treiber die Tonsperre (Windows: audio_driver_wasapi.cpp, thread_func). Wer sie einmal je Bild nimmt,
##    wartet, bis er fertig ist. Danach kennt er nur noch neue Bloecke: Ein Block, der in Bild N ersetzt wurde, wird erst am Ende von Bild N + 1 geloescht (AudioServer::update nach allen
##    _process), und dazwischen liegt diese Schranke. Darum NIE abschalten, nicht auf "jedes zweite Bild" sparen, process_mode ALWAYS lassen.
##    Damit das Spiel dabei nicht ruckelt, wartet ein Hilfsfaden schon ab Bildanfang. Nur wenn der bis zum Ende von _process nicht durch ist, wartet das Spiel selbst (hoechstens einen Mischgang).
##    Haerteprobe (haelt den Tonfaden absichtlich an, Absturz sonst in Sekunden): dev/tonprobe.sh
## 2. WENIGER ARBEIT: weniger neue Bloecke und weniger Rechenzeit fuer den Tonfaden (alles Folgende).
##   AudioStreamPlayer     ein Block je Zuweisung an volume_db, auch bei gleichem Wert -> immer Sfx.pegel(p, db) nehmen (ab 0,2 dB, hoechstens 20-mal je Sekunde)
##   AudioStreamPlayer3D   ein Block je Physiktakt, solange er laeuft, egal ob jemand volume_db anfasst -> dieser Waechter laesst ihn nur jeden dritten Takt rechnen
## Ausserdem: Was am Ohr nicht zu hoeren ist, bekommt keine Lautstaerken mehr, und hoechstens GRENZE Orte klingen zugleich (die leisesten schweigen).
## Der Spieler bleibt dabei "playing": Wer den Ton angelegt hat, merkt nichts. Eigener Motor: set_meta("schnell", true), dann rechnet er in der Naehe jeden Takt (Tonhoehe!).
## Zaehlen: dev/test_tonlast.gd
const TAKT := 3                            ## jeder dritte Physiktakt = 20-mal je Sekunde
const GRENZE := 24                         ## so viele Orte klingen hoechstens zugleich
const LEISE := -58.0                       ## dB am Ohr: darunter still, ab WIEDER wieder an
const WIEDER := -54.0
const STUMM := .015625                     ## max_distance eines stillen Tons: Godot rechnet dann nichts mehr fuer ihn aus (1/64: als Kommazahl genau)
class Ton:
	var p: AudioStreamPlayer3D; var takte := 0; var aus := false; var weite := -1.0; var db := 0.0; var schnell := false; var kurz := false
static var _l := {}                        ## instance_id -> Ton
var _k := 0; var _n := 0

static func neu(p: AudioStreamPlayer3D) -> void:
	var id := p.get_instance_id(); if _l.has(id): return
	var t := Ton.new(); t.p = p; _l[id] = t; p.tree_exiting.connect(_weg.bind(id), CONNECT_ONE_SHOT)
static func _weg(id: int) -> void:
	var t: Ton = _l.get(id); _l.erase(id)
	if t == null or not is_instance_valid(t.p): return
	_hoerbar(t); if t.aus: t.p.set_physics_process_internal(true)
static func _hoerbar(t: Ton) -> void:
	if t.weite < 0.0: return
	if t.p.max_distance == STUMM: t.p.max_distance = t.weite
	t.weite = -1.0

func _init() -> void: name = "Tonwaechter"; process_mode = Node.PROCESS_MODE_ALWAYS; process_physics_priority = -1000; process_priority = 1 << 30
func _exit_tree() -> void:
	if _tor == self: _tor = null
	get_tree().physics_frame.disconnect(_anfang); get_tree().process_frame.disconnect(_anfang); _ende = true; _los.post(); if _faden: _faden.wait_to_finish(); _faden = null
	for t: Ton in _l.values(): _hoerbar(t); if t.aus: t.aus = false; t.p.set_physics_process_internal(true)

# --- Die Schranke gegen den Absturz (oben, 1.) ---------------------------------------------------------------------------------
## Fuer Klangskripte, die selbst kurz die Tonsperre brauchen (motor_stimmen.gd, ninja_audio.gd): true = der Hilfsfaden ist in diesem Bild schon durch, der Tonfaden hat also gerade
## fertig gemischt und die Sperre ist frei. Bei false das Setzen auf das naechste Bild verschieben (hoechstens zwei-, dreimal), sonst steht das Spiel, bis fertig gemischt ist.
static var _tor: Object = null
static func frei() -> bool: return _tor == null or _tor._ist == _tor._soll
var _faden: Thread; var _los := Semaphore.new(); var _soll := 0; var _ist := 0; var _bild := -1; var _ende := false          ## _ist = letzter Auftrag, mit dem der Hilfsfaden durch ist; _bild = Bild des letzten Auftrags
func _enter_tree() -> void:
	_ende = false; _bild = -1; _tor = self; get_tree().physics_frame.connect(_anfang); get_tree().process_frame.connect(_anfang); _faden = Thread.new(); if _faden.start(_vorlauf) != OK: _faden = null
## Erstes Zeichen in jedem Bild, also nach dem Aufraeumen des vorigen: Hilfsfaden losschicken
func _anfang() -> void:
	var b := Engine.get_process_frames(); if b != _bild: _bild = b; _soll += 1; _los.post()
func _vorlauf() -> void:
	while true:
		_los.wait(); if _ende: return
		var n := _soll; AudioServer.lock(); AudioServer.unlock(); _ist = n
## Als Letzter in jedem Bild (process_priority)
func _process(_dt: float) -> void:
	if _ist != _soll or _bild != Engine.get_process_frames(): AudioServer.lock(); AudioServer.unlock()

## Takt 0 einschalten (gilt ab dem naechsten), Takt 1 rechnet Godot, Takt 2 wieder aus
func _physics_process(_dt: float) -> void:
	_k = (_k + 1) % TAKT; _n += 1; if _n % 12 == 0: _ordnen()
	for t: Ton in _l.values():
		if not t.p.playing:
			if t.takte > 0: t.takte = 0; _hoerbar(t); if t.aus: t.aus = false; t.p.set_physics_process_internal(true)          # Godot raeumt den fertigen Ton selbst weg
			continue
		t.takte += 1
		if t.schnell or t.takte < 4 or _k == 0:
			if t.aus: t.aus = false; t.p.set_physics_process_internal(true)
		elif _k == TAKT - 1 and not t.aus: t.aus = true; t.p.set_physics_process_internal(false)

## Fuenfmal je Sekunde: Wie laut ist jeder Ton am Ohr? Unhoerbare und die leisesten ueber der Grenze schweigen
func _ordnen() -> void:
	var c := get_viewport().get_camera_3d(); if c == null: return
	var o := c.global_position; var an: Array[Ton] = []; var kurze := 0
	for t: Ton in _l.values():
		if not t.p.playing or not t.p.is_inside_tree(): continue
		if t.weite >= 0.0 and t.p.max_distance != STUMM: t.weite = -1.0                       # jemand hat die Reichweite neu gesetzt
		var d := maxf(t.p.global_position.distance_to(o), .1); var m := t.weite if t.weite >= 0.0 else t.p.max_distance; var s := t.p.stream
		t.db = minf(t.p.volume_db + linear_to_db(t.p.unit_size / d), t.p.max_db) + (linear_to_db(clampf(1.0 - d / m, .0001, 1.0)) if m > 0.0 else 0.0)
		t.schnell = d < 30.0 and bool(t.p.get_meta(&"schnell", false)); t.kurz = s is AudioStreamWAV and (s as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_DISABLED or s is AudioStreamOggVorbis and not (s as AudioStreamOggVorbis).loop
		if t.kurz: kurze += 1                                                                 # Knall, Glocke, Vogel: gleich vorbei, nicht anfassen
		elif t.db > (WIEDER if t.weite >= 0.0 else LEISE): an.append(t)
		elif t.weite < 0.0 and t.takte > 20: _still(t)                                        # frisch gestartet: erst einblenden lassen
	var platz := maxi(4, GRENZE - kurze)
	if an.size() > platz: an.sort_custom(func(a: Ton, b: Ton) -> bool: return a.db + (3.0 if a.weite < 0.0 else 0.0) > b.db + (3.0 if b.weite < 0.0 else 0.0))
	for i in an.size():
		if i < platz or an[i].schnell: _hoerbar(an[i])
		elif an[i].weite < 0.0: _still(an[i])
static func _still(t: Ton) -> void: t.weite = t.p.max_distance; t.p.max_distance = STUMM
