extends Control
## Rundinstrument: Zeiger = Tempo, Band aussen = Drehzahl, Mitte = Tempo gross und Gang, unten blauer Bogen = Nitro/Rakete/Duese. aktualisiere(bike, dt)
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Strom := preload("res://scripts/bike/strom.gd")
var _e := false; var _st: RefCounted              ## E Ride: Prozent und Fahrstufe statt Drehzahl und Gang, Ring = Kraft und Vorspannung
var skala := 100.0; var kmh := 0.0; var gang := 0; var _dreh := 0.0; var _tempo := 0.0; var _m := ShaderMaterial.new(); var _t := Control.new(); var _rot := .82; var _blink := 0.0; var _cfg := -1; var _extra := ""; var _druck := -1.0; var _automat := true; var _kupp := 0.0; var _hoch := 0.0
func _init(g := 300.0) -> void:
	custom_minimum_size = Vector2(g, g); size = custom_minimum_size; mouse_filter = MOUSE_FILTER_IGNORE; var c := ColorRect.new(); c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; _m.shader = load("res://shaders/ui_tacho.gdshader"); c.material = _m; add_child(c)
	_t.set_anchors_preset(PRESET_FULL_RECT); _t.mouse_filter = MOUSE_FILTER_IGNORE; _t.draw.connect(_text); add_child(_t); Events.bike_config_changed.connect(func() -> void: _cfg = -1)
func _neu(b: Node) -> void:
	_cfg = 1; _e = bool(b.st.elektro); var c: Dictionary = b.get("cfg") if b.get("cfg") is Dictionary and not b.cfg.is_empty() else Game.config(); var v: float = Dyno.vmax(Motor.params(c)) * 3.6 * (1.0 if metrisch() else .621)
	skala = 100.0; for s in [80.0, 100.0, 120.0, 160.0, 200.0, 260.0]: if v * 1.06 <= s: skala = s; break
	if v * 1.06 > 260.0: skala = 320.0
	_m.set_shader_parameter("teile", skala / 20.0); _m.set_shader_parameter("unter", 4.0 if skala <= 160.0 else 2.0); var p := str(c.get("parts", {}).get("extra", "")); _extra = ""
	for q: Dictionary in Game.catalog.get("parts", []): if q.id == p: _extra = "" if q.get("visual", "ohne") in ["ohne", "stock", "turbo"] else str(q.visual)
	_rot = .86 if not _e else 1.1
static func metrisch() -> bool: return bool(Game.settings.get("metric", true))
func aktualisiere(b: Node3D, dt: float) -> void:
	if _cfg < 0 or _e != bool(b.st.elektro): _neu(b)
	if _e: _elektrisch(b, dt); return
	var st: Variant = b.st; var f := 3.6 if metrisch() else 2.237; kmh = absf(st.speed) * f; var k := 1.0 - exp(-dt * 18.0); _tempo = lerpf(_tempo, kmh / skala, k); var mx := maxf(float(st.rpm_max) * 1.04, 1000.0); _dreh = lerpf(_dreh, clampf(float(st.rpm) / mx, 0.0, 1.0), 1.0 - exp(-dt * 26.0)); gang = st.gear; _blink += dt; _automat = bool(st.automatik); _kupp = lerpf(_kupp, clampf(float(st.clutch), 0.0, 1.0), 1.0 - exp(-dt * 30.0)); _hoch = float(st.shift_hint)
	_m.set_shader_parameter("tempo", _tempo); _m.set_shader_parameter("dreh", _dreh); _m.set_shader_parameter("rot", _rot); _m.set_shader_parameter("begrenzer", 1.0 if st.limiter and not Stil.ruhig else 0.0); _m.set_shader_parameter("akzent", Stil.AKZENT); _m.set_shader_parameter("schlecht", Stil.schlecht())
	_druck = float(b.get("nitro_fill")) if _extra != "" and b.get("nitro_fill") != null else -1.0; _m.set_shader_parameter("nitro", _druck); _m.set_shader_parameter("nacht", 1.0 if st.headlight else 0.0); _t.queue_redraw()
func _elektrisch(b: Node3D, dt: float) -> void:
	_st = b.st; kmh = absf(_st.speed) * (3.6 if metrisch() else 2.237); _tempo = lerpf(_tempo, kmh / skala, 1.0 - exp(-dt * 18.0)); _blink += dt; _druck = -1.0; _hoch = 0.0
	var ring := float(_st.spann) if float(_st.spann) > .02 else clampf(float(_st.load), 0.0, 1.0) * .7; _dreh = lerpf(_dreh, ring, 1.0 - exp(-dt * 26.0))
	for q: Array in [["tempo", _tempo], ["dreh", _dreh], ["rot", _rot], ["begrenzer", 0.0], ["akzent", Strom.FARBE.get(_st.fahrstufe, Stil.AKZENT)], ["schlecht", Stil.schlecht()], ["nitro", -1.0], ["nacht", 1.0 if _st.headlight else 0.0]]: _m.set_shader_parameter(q[0], q[1])
	_t.queue_redraw()
func _akku_text(m: Vector2, s: float) -> void:
	var p := Strom.prozent(float(_st.akku)); var f: Color = Stil.schlecht() if p < 10 else (Color("#ffd23f") if p < 20 else Stil.TEXT); if p < 10 and not Stil.ruhig and fmod(_blink, 1.0) > .7: f = Color(f, .45)
	var k := Rect2(m + Vector2(-32, 50) * s, Vector2(64, 12) * s); _t.draw_style_box(Stil.box(Color(1, 1, 1, .16), 4), k); _t.draw_style_box(Stil.box(Color(1, 1, 1, .30), 2), Rect2(m + Vector2(33, 53.5) * s, Vector2(3, 5) * s))      # Akku-Balken: Batterie mit Pol, gefuellt = Ladung
	var w := (k.size.x - 4 * s) * clampf(float(_st.akku), 0.0, 1.0); if w > 1.5: _t.draw_style_box(Stil.box(Color(Strom.FARBE.eco, .92) if p >= 20 else f, 3), Rect2(k.position + Vector2(2, 2) * s, Vector2(w, k.size.y - 4 * s)))
	Z.schreibe(_t, "%d %%" % p, m + Vector2(0, 90 * s), Stil.gross(), int(32 * s), f, 1)
	if _st.laedt: Z.schreibe(_t, "LÄDT", m + Vector2(0, 110 * s), Stil.klein(), int(17 * s), Color(Strom.FARBE.eco, 1.0 if Stil.ruhig else .7 + .3 * sin(_blink * 4.0)), 1)
	else: Z.schreibe(_t, Strom.NAME.get(_st.fahrstufe, ""), m + Vector2(0, 110 * s), Stil.klein(), int(17 * s), Strom.FARBE.get(_st.fahrstufe, Stil.AKZENT), 1)
func _text() -> void:
	var m := size * .5; var r := size.x * .5 / 1.06; var n := int(skala / 20.0); var g := int(size.x * .068); var f := Stil.zahl()
	for i in n + 1: var a := 2.3562 + 4.7124 * i / n; Z.schreibe(_t, str(i * 20), m + Vector2(cos(a), sin(a)) * r * .615 + Vector2(0, g * .36), f, g, Color(Stil.TEXT, .86), 1)
	var s := size.x / 300.0; Z.schreibe(_t, str(roundi(kmh)), m + Vector2(0, 20 * s), Stil.zahl_fett(), int(78 * s), Color.WHITE, 1); Z.schreibe(_t, "km/h" if metrisch() else "mph", m + Vector2(0, 41 * s), Stil.klein(), int(17 * s), Stil.TEXT2, 1)
	if _e: _akku_text(m, s); return
	# Hochschalten: der Gang leuchtet auf (blinkt, ausser bei "Weniger Bewegung")
	var blitz := _hoch > .35 and (Stil.ruhig or fmod(_blink, .20) < .13); if blitz: _t.draw_style_box(Stil.box(Stil.AKZENT, 9), Rect2(m + Vector2(-21, 60) * s, Vector2(42, 41) * s))
	var rot := _dreh > _rot; var fa := Stil.schlecht() if rot and fmod(_blink, .16) < .1 else (Stil.TEXT if rot else Stil.AKZENT); Z.schreibe(_t, "N" if gang == 0 else ("R" if gang < 0 else str(gang)), m + Vector2(0, 96 * s), Stil.gross(), int(46 * s), Stil.AUF_AKZENT if blitz else fa, 1)
	Z.schreibe(_t, "AUTO" if _automat else "MAN", m + Vector2(30 * s, 94 * s), Stil.klein(), int(13 * s), Stil.TEXT3 if _automat else Stil.TEXT, 0)
	if _hoch > .35: _t.draw_colored_polygon(PackedVector2Array([m + Vector2(41, 63) * s, m + Vector2(50, 77) * s, m + Vector2(32, 77) * s]), Stil.AKZENT)
	# Kupplung: Balken links vom Gang, voll = ganz gezogen
	if not _automat or _kupp > .04:
		var k := Rect2(m + Vector2(-42, 63) * s, Vector2(7, 33) * s); _t.draw_style_box(Stil.box(Color(1, 1, 1, .16), 3), k); var h := k.size.y * _kupp; if h > 1.5: _t.draw_style_box(Stil.box(Color("#5ca8ff"), 3), Rect2(k.position + Vector2(0, k.size.y - h), Vector2(k.size.x, h)))
	if _druck >= 0.0: Sym.male(_t, "extra", m + Vector2(0, 116 * s), 17 * s, Color("#5ca8ff") if _druck > .05 else Stil.TEXT3)
