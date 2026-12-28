extends Control
## RUNDER TACHO unten rechts: Zeiger und feine Striche = Drehzahl, die grosse Zahl in der Mitte = Tempo, unten rechts in der Luecke der Gang, unten im selben Kreis der Tank.
## Skala und roter Bereich kommen vom eingebauten Motor (st.rpm_max). E Ride: Zeiger = Kraft, statt Tank der Akku in Prozent, statt Gang die Fahrstufe (ueber der Zahl). Roller: kein Gang. Ohne Gang geht die Skala bis nach rechts unten durch.
## Der Zeiger hat Masse: er schiesst hoch, schwingt kurz nach, faellt beim Schalten und zittert am Begrenzer ("Weniger Bewegung": er folgt nur).
## Kupplung gezogen = der Gang wird blass. Zeit zum Hochschalten (Handschaltung) = der Gang steht auf hellem Feld. Nitro, Rakete, Duese: duenner Bogen aussen links.
## Die Zahl kommt von bike/tacho_moped.gd: dieselbe wie am Moped selbst. aktualisiere(bike, dt) einmal je Bild. Striche und Zeiger rechnet shaders/ui_rundtacho.gdshader, Schrift wird nur bei Aenderung neu gemalt (Zahl hoechstens 12 mal je Sekunde).
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Strom := preload("res://scripts/bike/strom.gd")
const Verschleiss := preload("res://scripts/bike/verschleiss.gd")
const Am_Moped := preload("res://scripts/bike/tacho_moped.gd")
const PAUSE := 60.0                       ## so lange stehen, dann beginnt eine neue Fahrt (Hoechsttempo faengt neu an)
const BREIT := 330.0; const HOCH := 330.0; const M := Vector2(165, 165); const FELD := 420.0          ## Kreis samt rotem Rand; Mitte; Feld des Shaders (Schein und Druckbogen ragen darueber hinaus)
const G_ZAHL := 112; const G_ENG := 100; const G_GANG := 92; const ROT_VOR := .93          ## roter Bereich ab so viel von der Hoechstdrehzahl
const EIGEN := 25.0; const DAEMPF := .56          ## Zeiger: Eigenschwingung (1/s) und Daempfung (1 = kein Nachschwingen)
const S_NADEL := &"nadel"; const S_VOLL := &"voll"; const S_TANK := &"tank"; const S_KNAPP := &"knapp"; const S_DRUCK := &"druck"
var _e := false; var _rol := false; var _st: RefCounted
var skala := 100.0; var kmh := 0.0; var gang := 0; var _dreh := 0.0; var _m := ShaderMaterial.new(); var _rund := ColorRect.new(); var _t := Control.new(); var _links := Control.new(); var _alt_l := 0; var _cfg := -1; var _extra := ""; var _druck := -1.0; var _kupp := 0.0; var _hoch := 0.0
var zahl := 0; var top := 0.0; var _steht := 0.0; var _wer := ""; var _mph := false; var _alt := 0; var _uhr := 0.0; var _blink := 0.0
var ende := 8000.0; var nadel := 0.0; var _nv := 0.0; var _zitter := 0.0; var _tank := -1.0; var _knapp := false; var _w := {}          ## ende = Drehzahl am Ende der Skala, nadel 0..1 = wo der Zeiger steht, _w = zuletzt an den Shader gegeben
func _init(_g := 0.0) -> void:
	size = Vector2(BREIT, HOCH); custom_minimum_size = size; mouse_filter = MOUSE_FILTER_IGNORE; _m.shader = load("res://shaders/ui_rundtacho.gdshader"); _m.set_shader_parameter("seite", FELD)
	_rund.size = Vector2(FELD, FELD); _rund.position = M - _rund.size * .5; _rund.mouse_filter = MOUSE_FILTER_IGNORE; _rund.material = _m; add_child(_rund)
	for c: Control in [_links, _t]: c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; add_child(c)
	_t.draw.connect(_text); _links.draw.connect(_gang_malen)          # die grosse Zahl allein: sie wird viel oefter neu gemalt als der Rest
	Events.bike_config_changed.connect(func() -> void: _cfg = -1); if DisplayServer.get_name() != "headless": Z.vorwaermen(Stil.liste(), G_ZAHL, "0123456789"); Z.vorwaermen(Stil.any(74, 800), G_ENG, "0123456789"); Z.vorwaermen(Stil.liste(), G_GANG, "N123456")
func _setz(k: StringName, x: float) -> void: if absf(float(_w.get(k, -99.0)) - x) > .0004: _w[k] = x; _m.set_shader_parameter(k, x)
func _neu(b: Node) -> void:
	_cfg = 1; _alt = -1; _alt_l = 0; _e = bool(b.st.elektro); _rol = bool(b.st.stufenlos); var c: Dictionary = b.get("cfg") if b.get("cfg") is Dictionary and not b.cfg.is_empty() else Game.config(); _mph = not metrisch(); var wer := str(c.get("bike", "")) + str(_mph); if wer != _wer: _wer = wer; top = 0.0
	skala = Am_Moped.skala(c, 60.0 if _mph else 100.0); var p := str(c.get("parts", {}).get("extra", "")); _extra = ""
	for q: Dictionary in Game.catalog.get("parts", []): if q.id == p: _extra = "" if q.get("visual", "ohne") in ["ohne", "stock", "turbo"] else str(q.visual)
	_skala_neu(float(b.st.rpm_max))
## Ganze Tausender bis kurz ueber die Hoechstdrehzahl. E Ride: zehn Teile Kraft, nichts Rotes
func _skala_neu(mx: float) -> void:
	_mx = mx; ende = 1.0 if _e else maxf(4000.0, ceilf(mx * 1.03 / 1000.0) * 1000.0); var t := 10.0 if _e else ende / 1000.0; var u := 5.0 if t <= 9.0 else 4.0 if t <= 12.0 else 2.0
	for q: Array in [["teile", t], ["unter", 4.0 if _e else u], ["rot_ab", 1.1 if _e else snappedf(mx * ROT_VOR / ende, 1.0 / (t * u))], ["a1", 1.745 if not _e and not _rol else 2.443], ["ecke", 0.0 if _e or _rol else 1.0], ["rot", Stil.verlust()], ["grund", .72 if Stil.kontrast else .46]]: _m.set_shader_parameter(q[0], q[1])
var _mx := 0.0; var _kon := false
static func metrisch() -> bool: return Am_Moped.metrisch()
## Tempo, ganze Zahl und Hoechsttempo der Fahrt
func _lesen(b: Node3D, dt: float) -> void:
	var st: Variant = b.st; kmh = Am_Moped.tempo(st) * Am_Moped.faktor(); var v: Variant = b.get("visual"); var t: Variant = v.get("tacho") if v is Node3D and is_instance_valid(v) else null; var z := int(t.zahl) if t is Object else -99; zahl = z if absf(z - kmh) < 2.5 else Am_Moped.ruhig(zahl, kmh)
	_steht = _steht + dt if kmh < 1.0 else 0.0; if _steht > PAUSE: top = 0.0
	if not bool(st.crashed) and not bool(st.airborne): top = maxf(top, float(zahl))
func aktualisiere(b: Node3D, dt: float) -> void:
	if _cfg < 0 or _e != bool(b.st.elektro) or _rol != bool(b.st.stufenlos) or _mph == metrisch(): _neu(b)
	_lesen(b, dt); var st: Variant = b.st; _st = st; _uhr -= dt; _blink += dt; if absf(float(st.rpm_max) - _mx) > 40.0 or _kon != Stil.kontrast: _kon = Stil.kontrast; _skala_neu(float(st.rpm_max))
	if _e: _dreh = float(st.spann) if float(st.spann) > .02 else clampf(float(st.load), 0.0, 1.0); _druck = -1.0; _hoch = 0.0; _kupp = 0.0; _tank = clampf(float(st.akku), 0.0, 1.0); _knapp = Strom.prozent(float(st.akku)) < 15
	else: _dreh = clampf(float(st.rpm) / ende, 0.0, 1.0); gang = st.gear; _hoch = float(st.shift_hint); _kupp = clampf(float(st.clutch), 0.0, 1.0); _druck = float(b.get("nitro_fill")) if _extra != "" and b.get("nitro_fill") != null else -1.0; _tank = float(st.tank); _knapp = bool(st.reserve) and _tank >= 0.0
	var voll: bool = st.limiter and not (b.get("p") is Dictionary and Verschleiss.werksdrossel(b.p)); _zeiger(_dreh, voll, dt); _setz(S_NADEL, nadel + _zitter); _setz(S_VOLL, 1.0 if voll and (Stil.ruhig or fmod(_blink, .12) < .07) else 0.0); _setz(S_TANK, snappedf(_tank, .005)); _setz(S_KNAPP, 1.0 if _knapp else 0.0); _setz(S_DRUCK, _druck)
	if zahl != _alt and _uhr <= 0.0: _alt = zahl; _uhr = .08; _t.queue_redraw()
	var neu := hash([_cfg, gang, roundi(_kupp * 6.0), _blitz(), _tank >= 0.0, _knapp, Strom.prozent(_tank) if _e else 0, st.fahrstufe if _e else "", st.laedt if _e else false, Stil.kontrast, st.get("rueckwaerts")])
	if neu != _alt_l: _alt_l = neu; _links.queue_redraw(); _t.queue_redraw()
## Zeiger mit Masse an einer Feder: in kleinen Schritten gerechnet, damit er auch bei wenig Bildern nicht wegspringt
func _zeiger(soll: float, grenze: bool, dt: float) -> void:
	_zitter = sin(_blink * 107.0) * .008 + sin(_blink * 173.0) * .005 if grenze and not Stil.ruhig else 0.0
	if Stil.ruhig: nadel = lerpf(nadel, soll, 1.0 - exp(-dt * 16.0)); _nv = 0.0; return
	var n := maxi(1, ceili(dt / .008)); var h := dt / n
	for i in n: _nv += (EIGEN * EIGEN * (soll - nadel) - 2.0 * DAEMPF * EIGEN * _nv) * h; nadel += _nv * h
	if nadel < 0.0: nadel = 0.0; _nv = maxf(_nv, 0.0)          # Anschlag bei null
	elif nadel > 1.015: nadel = 1.015; _nv = minf(_nv, 0.0)
func _blitz() -> bool: return _hoch > .35 and (Stil.ruhig or fmod(_blink, .24) < .16)
func _text() -> void:
	var eng := zahl >= 100; Z.auf_bild(_t, str(zahl), M + Vector2(-3, 36.0 if not eng else 33.0), Stil.any(74, 800) if eng else Stil.liste(), G_ENG if eng else G_ZAHL, Stil.PAPIER, 1)
func _gang_malen() -> void:
	Z.auf_bild(_links, "mph" if _mph else "km/h", M + Vector2(-3, 70), Stil.satz(), 27, Stil.PAPIER, 1); var rot := Stil.schlecht() if _knapp else Stil.PAPIER
	if _e: _akku(rot); return
	if _tank >= 0.0: Sym.male(_links, "tanken", M + Vector2(1, 122), 32.0, rot)
	if _rol: return
	var g := "N" if gang == 0 else ("R" if gang < 0 else str(gang)); var p := M + Vector2(119, 146)
	if _blitz(): var b := Z.breite(g, Stil.liste(), G_GANG); Z.schraege(_links, Rect2(p.x - b * .5 - 13.0, p.y - 78.0, b + 10.0, 90), Stil.PAPIER); Z.schreibe(_links, g, p, Stil.liste(), G_GANG, Stil.RUSS, 1)
	else: Z.auf_bild(_links, g, p, Stil.liste(), G_GANG, Color(Stil.PAPIER, lerpf(1.0, .42, _kupp)), 1)
## E Ride: was noch im Akku ist und welche Fahrstufe laeuft
func _akku(f: Color) -> void:
	var t := "%d %%" % Strom.prozent(float(_st.akku)); var b := Z.breite(t, Stil.schmal(), 32); Sym.male(_links, "akku", M + Vector2(-b * .5 - 3.0, 119), 30.0, f); Z.auf_bild(_links, t, M + Vector2(17, 130), Stil.schmal(), 32, f, 1)
	if _st.get("rueckwaerts") != null: Z.auf_bild(_links, "Lädt" if _st.laedt else "R" if _st.rueckwaerts else "D", M + Vector2(0, -50), Stil.schmal(), 34 if _st.laedt else 46, Stil.PAPIER, 1); return          # Opel Rocks: vorwaerts oder rueckwaerts
	Z.auf_bild(_links, "Lädt" if _st.laedt else str(Strom.NAME.get(_st.fahrstufe, "")).capitalize(), M + Vector2(0, -54), Stil.schmal(), 34, Stil.PAPIER, 1)
