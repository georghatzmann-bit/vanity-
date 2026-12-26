extends Control
## Ladeschirm: ein grosses Bild, der Schriftzug fuellt sich mit dem Fortschritt, unten ein Satz. oeffnen() zieht das Bild mit schraeger Kante weg, der Schriftzug bleibt stehen und gehoert danach dem Menue.
signal offen
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Logo := preload("res://scripts/ui/logo.gd")
const BILDER := ["res://assets/ui/laden_1.jpg", "res://assets/ui/laden_2.jpg"]
const TIPPS := [
	"Heimsheim ist nach amtlichen Vermessungsdaten gebaut: 3.756 Gebäude, jede Straße, jeder Hügel.", "Beim Wheelie balancierst du mit Gas und Bremse. Kippt es dir zu weit, tippst du auf die Bremse.",
	"Das Schleglerschloss ist ein Wohnturm aus dem Mittelalter. Er steht mitten in der Altstadt.", "Die Streife reagiert nur auf das, was sie wirklich sieht.",
	"Zweitakter verbrennen Benzin und Öl gemischt, 50 zu 1. Daher kommt der blaue Rauch.", "Stottert der Motor? Halt an und repariere ihn am Straßenrand. Vieles lässt sich flicken.",
	"Eine S51 hatte ab Werk 3,7 PS und durfte 60 km/h fahren. Mit deinem Moped wird das anders.", "Klick auf der Karte auf einen Ort, dann zeigt dir die kleine Karte den Weg.",
	"Oben auf der hohen Brücke im Norden fährt die A8.", "Steh still und drück F, dann steigst du ab und läufst zu Fuß weiter.",
	"Beim Zweitakter arbeitet der Auspuff mit: Er drückt frisches Gemisch zurück in den Zylinder.", "Eine längere Übersetzung bringt mehr Spitze, eine kürzere mehr Wheelie.",
	"Ein Elektromotor zieht ab dem ersten Meter mit voller Kraft.", "Der Akku der E Ride lädt von selbst: in der Garage, beim Händler und an der Tankstelle."]
var logo: Control; var _bild := TextureRect.new(); var _text := Control.new(); var _mb := ShaderMaterial.new()
var _was := "Starte Motor"; var ziel := 0.0; var _p := 0.0; var _t := 0.0; var _tipp := 0; var _tipp_t := 0.0; var fertig := false; var _zahl := -1

func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_STOP; theme = Stil.thema()
	_mb.shader = load("res://shaders/ui_wisch.gdshader"); _bild.material = _mb; _bild.set_anchors_preset(PRESET_FULL_RECT); _bild.mouse_filter = MOUSE_FILTER_IGNORE; _bild.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _bild.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED; add_child(_bild)
	var l := BILDER.filter(func(b: String) -> bool: return ResourceLoader.exists(b)); _bild.texture = load(l[randi() % l.size()]) if not l.is_empty() else _leer()
	logo = Logo.new(); add_child(logo); logo.setze(0.0); _text.set_anchors_preset(PRESET_FULL_RECT); _text.mouse_filter = MOUSE_FILTER_IGNORE; _text.draw.connect(_male); add_child(_text)
	_tipp = randi() % TIPPS.size(); resized.connect(_ordne)
static func _leer() -> Texture2D: var i := Image.create_empty(8, 8, false, Image.FORMAT_RGB8); i.fill(Stil.NACHT); return ImageTexture.create_from_image(i)
func _ready() -> void: _ordne()
func _ordne() -> void: var q := Logo.platz(size); logo.position = q.position; logo.scale = q.size; _mb.set_shader_parameter("gr", size); _text.queue_redraw()
func _male() -> void:
	var u := size.y - 64.0; var br := minf(980.0, size.x * .56); var l := Z.zeilen(TIPPS[_tipp], Stil.satz(), 30, br, 2)
	for i in l.size(): Z.auf_bild(_text, l[i], Vector2(64, u - (l.size() - 1 - i) * 38.0), Stil.satz(), 30, Stil.PAPIER)
	Z.auf_bild(_text, "%d %%" % roundi(_p * 100), Vector2(size.x - 64, u - 40), Stil.titel(), 60, Stil.PAPIER, 2); Z.auf_bild(_text, _was, Vector2(size.x - 64, u), Stil.satz(), 26, Stil.PAPIER, 2)
func verbinde(w: Node) -> void: if w and w.has_signal("progress"): w.progress.connect(_fortschritt)
func _fortschritt(t: String, f: float) -> void:
	_was = t; _p = maxf(_p, ziel); ziel = maxf(ziel, clampf(f, 0.0, 1.0)); _p = maxf(_p, ziel - .02); _zeig(); _text.queue_redraw()
func _zeig() -> void:
	if fertig: return
	logo.setze(.02 + _p * .98); var z := roundi(_p * 100); if z != _zahl: _zahl = z; _text.queue_redraw()
func _process(dt: float) -> void:
	_t += dt; _tipp_t += dt; if _tipp_t > 9.0: _tipp = (_tipp + 1) % TIPPS.size(); _tipp_t = 0.0; _text.queue_redraw()
	if fertig: return
	if not Stil.ruhig: var s := 1.0 + .05 * (1.0 - exp(-_t * .03)); _bild.pivot_offset = size * Vector2(.7, .6); _bild.scale = Vector2(s, s)          # ganz langsam naeher heran
	_p = move_toward(_p, minf(ziel + .06 * (1.0 - exp(-_t * .2)), 1.0), dt * .35); _zeig()
## Fertig geladen: Schriftzug voll, dann zieht eine schraege Kante das Bild weg, dahinter steht schon das Moped
func oeffnen(_ziel_logo := Rect2()) -> void:
	if fertig: return
	_p = 1.0; _zeig(); fertig = true; logo.setze(1.0); await get_tree().create_timer(.12, true, false, true).timeout
	Stil.ton("kick"); mouse_filter = MOUSE_FILTER_IGNORE; var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true); t.tween_property(_text, "modulate:a", 0.0, .15)
	if Stil.ruhig: t.tween_property(_bild, "modulate:a", 0.0, .4)
	else: t.tween_method(func(x: float) -> void: _mb.set_shader_parameter("a", x), 0.0, 1.0, .6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await t.finished; offen.emit()
