extends Control
## Ladeschirm: Ein Zuendfunke laeuft am Schriftzug entlang (= Fortschritt), dahinter die echten Hoehenlinien von Heimsheim. oeffnen() zuendet und brennt den Schirm weg.
signal offen
const Stil := preload("res://scripts/ui/stil.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const Logo := preload("res://scripts/ui/logo.gd")
const Bild := preload("res://scripts/ui/kartenbild.gd")
const TIPPS := [
	["Heimsheim", "Die Stadt ist nach amtlichen Vermessungsdaten gebaut: 3.756 Gebäude, jede Straße, jeder Hügel."], ["Tipp", "Für einen Wheelie nach hinten lehnen und kräftig Gas geben. Kurz bremsen holt das Vorderrad wieder runter."],
	["Heimsheim", "Das Schleglerschloss ist ein Wohnturm aus dem Mittelalter. Er steht mitten in der Altstadt."], ["Tipp", "Die Streife reagiert nur auf das, was sie wirklich sieht. Achte auf das Auge oben rechts."],
	["Technik", "Zweitakter verbrennen ein Gemisch aus Benzin und Öl, 50 zu 1. Daher kommt der blaue Rauch."], ["Tipp", "Stottert der Motor? Anhalten und die Taste zum Benutzen gedrückt halten. Vieles lässt sich am Straßenrand flicken."],
	["Technik", "Eine S51 hatte ab Werk 3,7 PS und durfte 60 km/h fahren. Mit deinem Moped wird das anders."], ["Tipp", "Klick auf der Karte auf einen Ort. Dann zeigt dir die Minikarte den Weg."],
	["Heimsheim", "Unter der hohen Brücke im Norden läuft die Straße durch, oben rauscht die A8."], ["Tipp", "Angemeldet bekommst du bessere Lieferjobs. Ohne Kennzeichen gibt es höhere Einsätze. Beides lohnt sich."],
	["Technik", "Der Auspuff arbeitet beim Zweitakter mit: Eine Druckwelle schiebt frisches Gemisch zurück in den Zylinder."], ["Tipp", "Eine längere Übersetzung bringt mehr Spitze, eine kürzere mehr Wheelie."],
	["Technik", "Ein Elektromotor zieht ab dem ersten Meter mit voller Kraft. Einen Leerlauf gibt es nicht."], ["Tipp", "Der Akku der E Ride lädt von selbst: in der Garage, in der Werkstatt, beim Händler und an der Tankstelle."]]
var logo: Control; var _grund := ColorRect.new(); var _karte := ColorRect.new(); var _brand := ColorRect.new(); var _was: Label; var _pro: Label; var _tk: Label; var _tt: Label; var _unten: Control
var ziel := 0.0; var _p := 0.0; var _t := 0.0; var _tipp := 0; var _tipp_t := 0.0; var fertig := false; var _mb := ShaderMaterial.new()

func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_STOP; theme = Stil.thema()
	for c: ColorRect in [_grund, _karte]: c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; add_child(c)
	_grund.color = Color("#08090c"); _karte.set_anchors_preset(PRESET_TOP_LEFT); _karte.material = Bild.grund_material(1.7); _karte.modulate.a = .55
	_brand.set_anchors_preset(PRESET_FULL_RECT); _brand.visible = false; _mb.shader = load("res://shaders/ui_zuendung.gdshader"); _brand.material = _mb; _brand.mouse_filter = MOUSE_FILTER_IGNORE; add_child(_brand)
	logo = Logo.new(210); add_child(logo); _unten = B.rand(88, 0, 88, 60); _unten.set_anchors_preset(PRESET_FULL_RECT); add_child(_unten); var v := B.spalte(6); v.alignment = BoxContainer.ALIGNMENT_END; _unten.add_child(v)
	var r := B.reihe(24); r.alignment = BoxContainer.ALIGNMENT_END; v.add_child(r); var tv := B.spalte(4); tv.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(tv); _tk = Stil.label("", "kopf", Stil.AKZENT); _tt = Stil.label("", "text", Stil.TEXT, true); _tt.custom_minimum_size = Vector2(200, 58); tv.add_child(_tk); tv.add_child(_tt)
	var rv := B.spalte(0); rv.custom_minimum_size.x = 420; r.add_child(rv); _pro = Stil.label("0 %", "zahl"); _pro.add_theme_font_size_override("font_size", 44); _pro.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; _was = Stil.label("Starte Motor", "leise"); _was.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; rv.add_child(_pro); rv.add_child(_was)
	_tipp = randi() % TIPPS.size(); _zeig_tipp(); resized.connect(_ordne)
func _ready() -> void: _ordne()
func _ordne() -> void:
	var s := clampf(size.x / 1920.0, .62, 1.15); logo.scale = Vector2(s, s); logo.position = Vector2((size.x - logo.weite * s) * .5, size.y * .40 - logo.g * s * .5)
	var m := maxf(size.x / 3072.0, size.y / 4096.0) * 2.1; _karte.size = Vector2(3072, 4096) * m; _karte_ort()
func _karte_ort() -> void: var m := _karte.size.x / 3072.0; var z := Vector2(1536 - 40 + sin(_t * .05) * 60.0, 2048 + 880 + cos(_t * .04) * 50.0) * m; _karte.position = size * Vector2(.5, .45) - z
func _zeig_tipp() -> void: _tipp = (_tipp + 1) % TIPPS.size(); _tk.text = TIPPS[_tipp][0].to_upper(); _tt.text = TIPPS[_tipp][1]; _tipp_t = 0.0
func verbinde(w: Node) -> void: if w and w.has_signal("progress"): w.progress.connect(_fortschritt)
func _fortschritt(t: String, f: float) -> void:
	_was.text = t; _p = maxf(_p, ziel); ziel = maxf(ziel, clampf(f, 0.0, 1.0)); _p = maxf(_p, ziel - .02); _zeig(); if _tipp_t > 5.0: _zeig_tipp()
func _zeig() -> void: if not fertig: logo.setze(.02 + _p * .96); _pro.text = "%d %%" % roundi(_p * 100)
func _process(dt: float) -> void:
	_t += dt; _tipp_t += dt; if _tipp_t > 9.0: _zeig_tipp()
	_karte_ort(); if not fertig: _p = move_toward(_p, minf(ziel + .06 * (1.0 - exp(-_t * .2)), 1.0), dt * .35); _zeig()
## Zuendung: Funke am Ende, Blitz, der dunkle Schirm brennt weg, danach Signal offen
func oeffnen(ziel_logo := Rect2()) -> void:
	if fertig: return
	fertig = true; var w := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS); w.tween_method(logo.setze, .02 + _p * .96, 1.0, .35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN); _pro.text = "100 %"; await w.finished
	Stil.ton("kick"); mouse_filter = MOUSE_FILTER_IGNORE; var o: Vector2 = logo.funken_ort() / get_global_transform().get_scale(); _mb.set_shader_parameter("mitte", o / size); _mb.set_shader_parameter("seiten", size.x / size.y); _brand.visible = true; _grund.visible = false; _karte.visible = false; logo.setze(2.0)
	var d := 1.7 if not Stil.ruhig else .5; var t := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	t.tween_property(_unten, "modulate:a", 0.0, .25); t.tween_method(logo.hitze, 3.2, 0.0, 1.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC); t.tween_method(logo.funkt, 3.0, 0.0, .55); t.tween_method(func(x: float) -> void: _mb.set_shader_parameter("a", x), 0.0, 1.0, d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if ziel_logo.size.x > 1.0: t.tween_property(logo, "position", ziel_logo.position, .75).set_delay(d * .55).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC); t.tween_property(logo, "scale", Vector2.ONE * ziel_logo.size.x / logo.weite, .75).set_delay(d * .55).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	await t.finished; offen.emit()
