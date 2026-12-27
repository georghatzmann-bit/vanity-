extends Control
## Unten in der Mitte: wer gerade spricht (Lautsprecher und Name), und ein Mikrofon, solange man dich hoert. Haengt an den Einblendungen im Netz (anzeige.gd). Untertitel haben Vorrang, dann rueckt es darueber.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Symbole := preload("res://scripts/ui/symbole.gd")
var net: Node; var _a := {}; var _n := {}; var _hoch := 0.0          ## nr -> wie deutlich (0..1), Namen (auch von dem, der eben gegangen ist), Platz fuer Untertitel
func _init(n: Node) -> void: net = n; set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; process_mode = PROCESS_MODE_ALWAYS
func _process(dt: float) -> void:
	var st: Node = net.get("stimme"); var l := {}
	if st and st.runde():
		for nr: int in net.players: var r: float = st.redet(nr); if r > 0.0: l[nr] = r; _n[nr] = "" if nr == net.ich else str(net.players[nr].name)
	var war := _a.size() > 0
	for nr: int in l: if not _a.has(nr): _a[nr] = 0.0
	for nr: int in _a.keys():
		_a[nr] = move_toward(_a[nr], 1.0 if l.has(nr) else 0.0, dt * (9.0 if l.has(nr) else 3.0)); if _a[nr] <= 0.0: _a.erase(nr)
	var ui := get_tree().get_first_node_in_group("ui"); var m: Variant = ui.get("meldungen") if ui else null; var u: bool = is_instance_valid(m) and m.has_method("spricht") and m.spricht()
	_hoch = lerpf(_hoch, 1.0 if u else 0.0, 1.0 - exp(-dt * 10.0)); if war or _a.size() > 0: queue_redraw()
func _draw() -> void:
	if _a.is_empty(): return
	var f := Stil.satz(); var b := 0.0; var l := _a.keys(); l.sort_custom(func(x: int, y: int) -> bool: return x == net.ich or y != net.ich and x < y); l = l.slice(0, 5)
	for nr: int in l: b += _breite(nr)
	var x := (size.x - b + 34.0) * .5; var y := size.y - 46.0 - 130.0 * _hoch
	for nr: int in l:
		var al: float = _a[nr]; var ich: bool = nr == net.ich; var m := Vector2(x + 15.0, y - 9.0); Z.schein(self, Rect2(m - Vector2(34, 30), Vector2(68, 60)), .42 * al)
		Symbole.male(self, "mikro" if ich else "ton", m, 30.0, Color(Stil.AKZENT if ich else Stil.PAPIER, al)); if not ich: Z.auf_bild(self, _n[nr], Vector2(x + 40.0, y), f, 28, Color(Stil.PAPIER, al), 0, 220.0)
		x += _breite(nr)
func _breite(nr: int) -> float: return 64.0 if nr == net.ich else 40.0 + minf(220.0, Z.breite(_n[nr], Stil.satz(), 28)) + 34.0
