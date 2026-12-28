extends Node
## WETTER und UHRZEIT aus dem Admin-Panel (fx/admin_show.gd ruft). Danach ist alles genau wie vorher.
##   wetter(k) · wetter_zurueck() · zeit(h) · zeit_zurueck(gleich := false) · weg() sofort alles auf den alten Stand
## WETTER laeuft ueber sky.wetter_fest, also regnet es auch im Ton und auf der Strasse. Gemerkt wird, was vorher galt (feste Regel oder freies Wetter).
## UHRZEIT gilt nur fuer das, was man sieht und hoert: Himmel, Laternen, Autolicht, Umgebung. Die wahre Uhr (Game.state.hour) laeuft normal weiter,
## sonst zaehlte die Rueckkehr als neuer Tag (Kennzeichen laufen ab, Tagesaufgaben springen) und der Spielstand bekaeme die falsche Uhrzeit.
const STUNDE := {morgen = 7.6, mittag = 13.0, abend = 19.4, nacht = 23.0}; const WETTER := {sonne = "klar", regen = "regen", nebel = "nebel", gewitter = "gewitter"}
const LOGIK := ["jobs.gd", "zulassung.gd", "net.gd", "spaetschicht.gd", "hud.gd"]          ## die bekommen immer die wahre Uhr
const FAHRT := 3.2                                   ## s fuer den Zeitraffer hin und zurueck
var _w := {}; var _schnell := 0.0; var _z := {}; var _um: Array[Callable] = []; var _tick := 0.0
func himmel() -> Node: return get_tree().get_first_node_in_group("himmel") if is_inside_tree() else null

func wetter(k: String) -> void:
	var h := himmel(); if h == null or not h.WETTER.has(k): return
	if _w.is_empty(): _w = {fest = str(h._fest), weather = str(h.weather), t = float(h._wett_t)}
	var st := str(Game.state.get("weather", _w.weather)); h.wetter_fest(k); _w.k = k; _schnell = 9.0; if Game.state.has("weather"): Game.state.weather = st          # im Spielstand bleibt das alte
	if not h.blitz_schlag.is_connected(_blitz): h.blitz_schlag.connect(_blitz)
func _blitz(_e: float) -> void: load("res://scripts/fx/admin_show.gd").hell_frei(true); var h := himmel(); if h and not _w.is_empty(): h._bl_n = mini(h._bl_n, 1); h._bl_w = maxf(h._bl_w, .34)          # hoechstens zwei helle Augenblicke je Blitz, mit Abstand
func wetter_zurueck(gleich := false) -> void:
	if _w.is_empty(): return
	var h := himmel(); var w := _w; _w = {}; if h == null: return
	if h.blitz_schlag.is_connected(_blitz): h.blitz_schlag.disconnect(_blitz)
	if h._fest != w.get("k", "") and not (h._fest == "" and h.weather == w.get("k", "")): return          # inzwischen hat eine Regel oder der Gastgeber etwas anderes bestimmt
	h.wetter_fest(str(w.weather)); h._fest = str(w.fest); h._wett_t = maxf(float(w.t), 60.0); _schnell = 9.0; if gleich: h.sofort(); _schnell = 0.0
func zeit(st: float) -> void:
	var h := himmel(); if h == null: return
	if _z.is_empty():
		_z = {echt = float(Game.state.get("hour", h.hour))}; _um.clear()
		for c: Dictionary in Events.time_changed.get_connections():
			var q: Callable = c.callable; if not _ist_logik(q): Events.time_changed.disconnect(q); _um.append(q)
	_z.von = float(h.hour); _z.nach = st; _z.u = 0.0; _z.heim = false
static func _ist_logik(c: Callable) -> bool:
	var o := c.get_object(); if o == null: return true
	var s: Script = o as Script if o is Script else o.get_script(); return s == null or s.resource_path.get_file() in LOGIK
func zeit_zurueck(gleich := false) -> void:
	if _z.is_empty(): return
	if gleich or himmel() == null: _z_ende(); return
	_z.von = float(himmel().hour); _z.nach = _z.echt; _z.u = 0.0; _z.heim = true
func _z_ende() -> void:
	var e := float(_z.echt); _z = {}; for c in _um: if c.is_valid() and not Events.time_changed.is_connected(c): Events.time_changed.connect(c)
	_um.clear(); if Game.state.has("hour"): Game.state.hour = e
	var h := himmel(); if h: h.zeitraffer = float(Game.regel("zeitraffer"))
	Events.time_changed.emit(e)
func weg() -> void: wetter_zurueck(true); zeit_zurueck(true); _schnell = 0.0
func zeit_an() -> bool: return not _z.is_empty()
func wetter_an() -> bool: return not _w.is_empty()
## Wahre Uhr, auch waehrend der Himmel etwas anderes zeigt
func _process(dt: float) -> void:
	var h := himmel(); if h == null: return
	if _schnell > 0.0 and not get_tree().paused:               # das Spiel wechselt das Wetter sonst in rund 15 s, hier in 4 bis 5
		_schnell -= dt; var z: Dictionary = h.WETTER[h.weather]; var k := 1.0 - exp(-dt * .55); for n: String in z: h._w[n] = lerpf(h._w[n], z[n], k * (.5 if n == "nass" and float(z.nass) < float(h._w.nass) else 1.0))
	if _z.is_empty(): return
	var pause: bool = get_tree().paused or Game.in_menu; h.zeitraffer = 0.0
	if Game.state.has("hour") and absf(wrapf(float(Game.state.hour) - float(_z.echt), -12.0, 12.0)) > .02: _z.echt = float(Game.state.hour)          # jemand hat die wahre Uhr gestellt (Schlafen, Gastgeber)
	if pause: return
	_z.echt = fposmod(float(_z.echt) + dt * float(Game.regel("zeitraffer")) / 3600.0, 24.0); if Game.state.has("hour"): Game.state.hour = _z.echt
	var alt := float(h.hour)
	if float(_z.u) < 1.0:
		if _z.heim: _z.nach = _z.echt
		_z.u = minf(1.0, float(_z.u) + dt / FAHRT); var weit := fposmod(float(_z.nach) - float(_z.von), 24.0); if weit > 20.0: weit -= 24.0          # immer vorwaerts wie im Zeitraffer, nur ein kleines Stueck auch zurueck
		var s := smoothstep(0.0, 1.0, float(_z.u)); h.hour = fposmod(float(_z.von) + weit * s, 24.0); if absf(h.hour - alt) > 1e-4: h._last = minf(h._last, .06)
	_tick += dt; if _tick < (.25 if float(_z.u) < 1.0 else 1.0): return
	_tick = 0.0
	for c: Dictionary in Events.time_changed.get_connections(): var q: Callable = c.callable; if _ist_logik(q): q.call(float(_z.echt))
	for c in _um: if c.is_valid() and not (c.get_object() == h): c.call(float(h.hour))
	if _z.heim and float(_z.u) >= 1.0: _z_ende()
func _exit_tree() -> void: weg()
