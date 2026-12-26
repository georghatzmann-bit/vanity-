extends Control
## TEMPO, GANG, DREHZAHL unten rechts. Grosse schraege Zahl direkt auf dem Bild, links davon der Gang, darueber die Drehzahl als 46 Striche.
## Die Hoehe der Striche folgt der Leistungskurve des eingebauten Motors: anderer Auspuff, andere Form. E Ride: flache Reihe = Kraft, statt Gang der Akku. Roller: kein Gang.
## Kupplung gezogen = der Gang wird blass. Zeit zum Hochschalten (Handschaltung) = der Gang steht auf hellem Feld.
## Die Zahl kommt von bike/tacho_moped.gd: dieselbe wie am Moped selbst. aktualisiere(bike, dt) einmal je Bild; Schrift wird nur neu gemalt, wenn sich etwas aendert (Zahl hoechstens 12 mal je Sekunde).
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Strom := preload("res://scripts/bike/strom.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Am_Moped := preload("res://scripts/bike/tacho_moped.gd")
const PAUSE := 60.0                       ## so lange stehen, dann beginnt eine neue Fahrt (Hoechsttempo faengt neu an)
const N := 46; const BREIT := 452.0; const HOCH := 292.0          ## Striche; Feld: rechte untere Ecke = rechter und unterer Rand der Anzeige
const G_ZAHL := 216; const G_GANG := 124; const ROT_AB := .9
var _e := false; var _rol := false; var _st: RefCounted
var skala := 100.0; var kmh := 0.0; var gang := 0; var _dreh := 0.0; var _m := ShaderMaterial.new(); var _reihe := ColorRect.new(); var _t := Control.new(); var _links := Control.new(); var _alt_l := 0; var _cfg := -1; var _extra := ""; var _druck := -1.0; var _kupp := 0.0; var _hoch := 0.0
var zahl := 0; var top := 0.0; var _steht := 0.0; var _wer := ""; var _mph := false; var _alt := 0; var _uhr := 0.0; var _blink := 0.0; var _strich_y := 0.0
func _init(_g := 0.0) -> void:
	size = Vector2(BREIT, HOCH); custom_minimum_size = size; mouse_filter = MOUSE_FILTER_IGNORE; _m.shader = load("res://shaders/ui_drehzahl.gdshader")
	_reihe.position = Vector2(-3, 0); _reihe.size = Vector2(474, 72); _reihe.mouse_filter = MOUSE_FILTER_IGNORE; _reihe.material = _m; add_child(_reihe); _t.set_anchors_preset(PRESET_FULL_RECT); _t.mouse_filter = MOUSE_FILTER_IGNORE; _t.draw.connect(_text); add_child(_t); _links.set_anchors_preset(PRESET_FULL_RECT); _links.mouse_filter = MOUSE_FILTER_IGNORE; _links.draw.connect(_gang_malen); add_child(_links)          # die grosse Zahl allein: sie wird viel oefter neu gemalt als der Rest
	_kurve([]); Events.bike_config_changed.connect(func() -> void: _cfg = -1); if DisplayServer.get_name() != "headless": Z.vorwaermen(Stil.liste(), G_ZAHL, "0123456789"); Z.vorwaermen(Stil.any(74, 800), G_ZAHL, "0123456789"); Z.vorwaermen(Stil.liste(), G_GANG, "N123456")
func _neu(b: Node) -> void:
	_cfg = 1; _alt = -1; _alt_l = 0; _e = bool(b.st.elektro); _rol = bool(b.st.stufenlos); var c: Dictionary = b.get("cfg") if b.get("cfg") is Dictionary and not b.cfg.is_empty() else Game.config(); _mph = not metrisch(); var wer := str(c.get("bike", "")) + str(_mph); if wer != _wer: _wer = wer; top = 0.0
	skala = Am_Moped.skala(c, 60.0 if _mph else 100.0); var p := str(c.get("parts", {}).get("extra", "")); _extra = ""
	for q: Dictionary in Game.catalog.get("parts", []): if q.id == p: _extra = "" if q.get("visual", "ohne") in ["ohne", "stock", "turbo"] else str(q.visual)
	var mo: Variant = b.get("motor"); var mx := maxf(float(b.st.rpm_max) * 1.04, 1000.0); var l := []
	if not _e and mo is Object and mo.get("p") is Dictionary and mo.p.size() > 0: for i in N: l.append(maxf(0.0, Motor.full(mo.p, mx * (i + .5) / N)) * (i + .5))
	elif not _e and DisplayServer.get_name() != "headless": var mp := Motor.params(c); mx = maxf(float(b.st.rpm_max), float(mp.get("n_max", 7000.0))) * 1.04; for i in N: l.append(maxf(0.0, Motor.full(mp, mx * (i + .5) / N)) * (i + .5))
	_kurve(l)
## Leistung je Strich -> Hoehe. Unten bleibt immer ein Rest stehen, damit die Reihe auch im Leerlauf zu sehen ist
func _kurve(l: Array) -> void:
	var best := 0.0; var h := PackedFloat32Array(); for x: float in l: best = maxf(best, x)
	for i in N: h.append(.42 if _e else (.16 + .84 * float(l[i]) / best if best > 0.0 else .16 + .84 * smoothstep(0.0, .85, (i + .5) / N)))
	_m.set_shader_parameter("h", h); _m.set_shader_parameter("rot_ab", ROT_AB if not _e else 1.1); _m.set_shader_parameter("rot", Stil.verlust())
static func metrisch() -> bool: return Am_Moped.metrisch()
## Tempo, ganze Zahl und Hoechsttempo der Fahrt
func _lesen(b: Node3D, dt: float) -> void:
	var st: Variant = b.st; kmh = Am_Moped.tempo(st) * Am_Moped.faktor(); var v: Variant = b.get("visual"); var t: Variant = v.get("tacho") if v is Node3D and is_instance_valid(v) else null; var z := int(t.zahl) if t is Object else -99; zahl = z if absf(z - kmh) < 2.5 else Am_Moped.ruhig(zahl, kmh)
	_steht = _steht + dt if kmh < 1.0 else 0.0; if _steht > PAUSE: top = 0.0
	if not bool(st.crashed) and not bool(st.airborne): top = maxf(top, float(zahl))
func aktualisiere(b: Node3D, dt: float) -> void:
	if _cfg < 0 or _e != bool(b.st.elektro) or _rol != bool(b.st.stufenlos) or _mph == metrisch(): _neu(b)
	_lesen(b, dt); var st: Variant = b.st; _st = st; _uhr -= dt; _blink += dt
	if _e: var kraft := float(st.spann) if float(st.spann) > .02 else clampf(float(st.load), 0.0, 1.0); _dreh = lerpf(_dreh, kraft, 1.0 - exp(-dt * 26.0)); _druck = -1.0; _hoch = 0.0; _kupp = 0.0
	else:
		var mx := maxf(float(st.rpm_max) * 1.04, 1000.0); _dreh = lerpf(_dreh, clampf(float(st.rpm) / mx, 0.0, 1.0), 1.0 - exp(-dt * 26.0)); gang = st.gear; _hoch = float(st.shift_hint)
		_kupp = clampf(float(st.clutch), 0.0, 1.0); _druck = float(b.get("nitro_fill")) if _extra != "" and b.get("nitro_fill") != null else -1.0
	_m.set_shader_parameter("dreh", _dreh); _m.set_shader_parameter("voll", 1.0 if st.limiter else 0.0)
	if zahl != _alt and _uhr <= 0.0: _alt = zahl; _uhr = .08; _t.queue_redraw()
	var neu := hash([_cfg, gang, roundi(_kupp * 6.0), _blitz(), roundi(_druck * 60.0), Strom.prozent(float(st.akku)) if _e else 0, st.fahrstufe if _e else "", st.laedt if _e else false, Stil.kontrast])
	if neu != _alt_l: _alt_l = neu; _links.queue_redraw(); _t.queue_redraw()
func _blitz() -> bool: return _hoch > .35 and (Stil.ruhig or fmod(_blink, .24) < .16)
func _text() -> void:
	var x := size.x; var y := size.y; var t := str(zahl); var eng := zahl >= 100
	Z.auf_bild(_t, t, Vector2(x + 2.0, y - 41.0), Stil.any(74, 800) if eng else Stil.liste(), G_ZAHL, Stil.PAPIER, 2)
func _gang_malen() -> void:
	var x := size.x; var y := size.y; Z.auf_bild(_links, "mph" if _mph else "km/h", Vector2(x - 6.0, y + 2.0), Stil.satz(), 32, Stil.PAPIER, 2)          # jede Zahl hat ihr Wort direkt unter sich
	if _druck >= 0.0:                       # Nitro, Rakete, Duese: ein Balken unter der Drehzahl
		var r := Rect2(0, 74, BREIT, 7); Z.schraege(_links, r, Color(Stil.PAPIER, .30)); if _druck > .01: Z.schraege(_links, Rect2(r.position, Vector2(BREIT * clampf(_druck, 0.0, 1.0), 7)), Stil.PAPIER)
	if _e: _akku(y); return
	if _rol: return
	var g := "N" if gang == 0 else ("R" if gang < 0 else str(gang)); var p := Vector2(0, y - 41.0); Z.auf_bild(_links, "Gang", Vector2(0, y + 2.0), Stil.satz(), 32, Stil.PAPIER)
	if _blitz(): var b := Z.breite(g, Stil.liste(), G_GANG); Z.schraege(_links, Rect2(-14, p.y - 102, b + 14, 116), Stil.PAPIER); Z.schreibe(_links, g, p, Stil.liste(), G_GANG, Stil.RUSS)
	else: Z.auf_bild(_links, g, p, Stil.liste(), G_GANG, Color(Stil.PAPIER, lerpf(1.0, .42, _kupp)))
## E Ride: was noch im Akku ist und welche Fahrstufe laeuft
func _akku(y: float) -> void:
	var p := Strom.prozent(float(_st.akku)); var f := Stil.schlecht() if p < 15 else Stil.PAPIER; Z.auf_bild(_links, "%d %%" % p, Vector2(0, y - 41.0), Stil.schmal(), 62, f); Z.auf_bild(_links, "Akku", Vector2(0, y + 2.0), Stil.satz(), 32, Stil.PAPIER)
	Z.auf_bild(_links, "Lädt" if _st.laedt else str(Strom.NAME.get(_st.fahrstufe, "")).capitalize(), Vector2(0, y - 110.0), Stil.satz(), 32, Stil.PAPIER)
