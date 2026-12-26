extends Control
## KUNSTSTUECKE im Bild, wie der Drift in Forza Horizon: das Wort, Meter, Sekunden, oben in der Mitte. Keine Gradzahl, keine Punkte, kein Faktor. hud.gd ruft takt() einmal je Bild.
##   laeuft       Zahlen rollen weich hoch. Mit der Laenge wird alles stufenlos groesser (KLEIN bis 1), hoechstens bis UNTEN_MAX: darunter ist der Fahrer. Volle 25, 50, 100, 200 m = ein Ruck
##   Rekord       sobald es weiter ist als je zuvor, wird die Zahl gelb
##   Wechsel      Wheelie <-> Scrape: nur das Wort wechselt, Meter und Sekunden laufen weiter (bike/kunst.gd zaehlt beide zusammen)
##   gelandet     rastet ein, steht STEHT Sekunden (Rekord etwas laenger), weg
##   gestuerzt    die Buchstaben kippen und fallen aus dem Bild (FALL Sekunden)
## Lesbar auch vor weisser Hauswand: weicher dunkler Schein dahinter und eine feine dunkle Kante, kein Kasten. "Weniger Bewegung": kein Ruck, kein Rutschen, beim Sturz nur ausblenden.
## Gemalt wird nur, wenn sich Wort oder Ziffern aendern. Groesser werden und Ruck sind nur eine Verschiebung des fertigen Bilds.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const NAME := {wheelie = "Wheelie", scrape = "Scrape", stoppie = "Stoppie", drift = "Drift", burnout = "Burnout", sprung = "Sprung"}
const AB_S := 1.0; const AB_M := 5.0        ## erst ab so viel Sekunden oder Metern steht es da
const STEHT := 1.5; const STEHT_REK := 2.0; const FALL := .6; const REIN := .07; const RAUS := .14
const G_WORT := 112; const G_M := 138; const G_S := 96; const KLEIN := .60; const OBEN := 38.0; const UNTEN_MAX := 290.0
const RUSS := Color(.047, .043, .031)
var laeuft := ""                            ## Art, die gerade zaehlt ("" = keine)
var _k := Control.new(); var _wort := ""; var _wort_alt := ""; var _wt := 9.0; var _seit := -1.0; var _rest := -1.0; var _rek := false; var _auf_s := false          ## _seit: steht seit (s, -1 = nichts da) · _rest: bleibt noch (s) · _auf_s: Burnout, da zaehlen Sekunden
var _m := 0.0; var _s := 0.0; var _ab_m := 0.0; var _ab_s := 0.0; var _tm := ""; var _ts := ""; var _gr := KLEIN; var _ruck := 0.0; var _naechst := 25.0; var _x := -1.0; var _voll := .9          ## _ab_*: so viel fehlt der gezeigten Zahl noch (rollt gegen 0)
var _bruch: Array = []; var _bt := -1.0; var _malen := true; var _breit := 0.0; var _neben := 9.0
static var _schein: GradientTexture2D
func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; _k.mouse_filter = MOUSE_FILTER_IGNORE; _k.draw.connect(_male); add_child(_k); _k.visible = false
	if _schein == null:
		var g := Gradient.new(); g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC; g.offsets = PackedFloat32Array([0.0, .45, 1.0]); g.colors = PackedColorArray([Color(RUSS, 1), Color(RUSS, .72), Color(RUSS, 0)])
		_schein = GradientTexture2D.new(); _schein.gradient = g; _schein.fill = GradientTexture2D.FILL_RADIAL; _schein.fill_from = Vector2(.5, .5); _schein.fill_to = Vector2(1, .5); _schein.width = 128; _schein.height = 128
	if DisplayServer.get_name() != "headless": Z.vorwaermen(Stil.wort(), G_WORT, "WheliScrapStoDftBunkg", false); Z.vorwaermen(Stil.liste(), G_M, "0123456789m", false); Z.vorwaermen(Stil.liste(), G_S, "0123456789,s", false)
func da() -> bool: return _seit >= 0.0
func weg() -> void: laeuft = ""; _seit = -1.0; _rest = -1.0; _bt = -1.0; _bruch.clear(); _wort = ""; _wort_alt = ""; _ruck = 0.0; _rek = false; _k.visible = false
## Naechste volle Marke: 25, 50, 100, 200, 300 ... Beim Burnout Sekunden: 5, 10, 15 ...
static func marke(x: float, sek := false) -> float: return (floorf(x / 5.0) + 1.0) * 5.0 if sek else 25.0 if x < 25.0 else 50.0 if x < 50.0 else (floorf(x / 100.0) + 1.0) * 100.0
## Wie gross: aus Metern und Sekunden, ohne Stufen
static func groesse(m: float, s: float) -> float: return lerpf(KLEIN, 1.0, 1.0 - exp(-(m / 110.0 + s / 13.0)))
func _neues_wort(w: String) -> void:
	if w == _wort and da(): return
	_wort_alt = _wort if da() and _rest < 0.0 else ""; _wort = w; _wt = 0.0; _malen = true
func _anfang(m: float, s: float) -> void: _ab_m = 0.0 if Stil.ruhig else m; _ab_s = 0.0 if Stil.ruhig else s; _naechst = marke(s if _auf_s else m, _auf_s); _ruck = 0.0; _rek = false; _seit = 0.0; _gr = groesse(m, s); _malen = true

func takt(dt: float, st: RefCounted) -> void:
	_neben += dt; var k: String = st.kunst if not st.crashed and not Game.zu_fuss() else ""
	if _bt >= 0.0: _bt += dt; if _bt >= FALL or Stil.ruhig and _bt > .25: weg()
	if st.crashed or _bt >= 0.0:
		if da() and _bt < 0.0: _zerfallen()
		_lage(dt); return
	if k != "" and (laeuft != "" or st.kunst_s >= AB_S or st.kunst_m >= AB_M):
		var weiter: bool = laeuft == k or laeuft in ["wheelie", "scrape"] and k in ["wheelie", "scrape"]; _auf_s = k == "burnout"
		if not weiter or not da(): _neues_wort(NAME.get(k, k.capitalize())); _anfang(st.kunst_m, st.kunst_s)
		elif laeuft != k: _neues_wort(NAME.get(k, k.capitalize()))
		laeuft = k; _rest = -1.0; _m = st.kunst_m; _s = st.kunst_s; var w := _s if _auf_s else _m
		if w >= _naechst: _naechst = marke(w, _auf_s); _stoss(1.0)
		if st.kunst_rekord and not _rek: _rek = true; _malen = true; _stoss(1.0)
	elif laeuft != "" and k == "":                  # gelandet: Endwert steht sofort da
		if _neben < .3: _m = st.kunst_m if laeuft == "sprung" else 0.0; _s = st.kunst_s if laeuft == "sprung" else 0.0          # Salto und Sprung zugleich: das bessere Wort bleibt
		else: _m = st.kunst_m; _s = st.kunst_s; _rek = _rek or st.kunst_rekord; _rest = STEHT_REK if _rek else STEHT
		laeuft = ""; _ab_m = 0.0; _ab_s = 0.0; _malen = true; _stoss(.75)
	if da(): _seit += dt
	if _rest >= 0.0: _rest -= dt; if _rest < 0.0: weg()
	_lage(dt)
func _stoss(x: float) -> void: if not Stil.ruhig: _ruck = maxf(_ruck, x)
## Was keine Meter hat: Salto, knapp vorbei, neues Hoechsttempo. behalte = der Sprung dazu laeuft oder steht noch, seine Zahlen bleiben
func melde(w: String, rekord := false) -> void:
	var sp: bool = laeuft == "sprung" or da() and _wort == "Sprung"; _wort_alt = ""; _wort = w; _wt = 0.0; if not sp: _m = 0.0; _s = 0.0; laeuft = ""
	if not da(): _anfang(0.0, 0.0)
	_ab_m = 0.0; _ab_s = 0.0; _rek = rekord; _rest = STEHT_REK if rekord else STEHT; _neben = 0.0; _malen = true; _stoss(.75)
## Lage, Groesse und Deckkraft. Neu gemalt wird nur bei neuem Wort oder neuer Ziffer
func _lage(dt: float) -> void:
	if not da(): return
	var r := exp(-dt * 9.0); _ab_m *= r; _ab_s *= r; _ruck *= exp(-dt * 11.0); _wt += dt; var vor := _wt - dt < .14
	var tm := "%d m" % int(maxf(0.0, _m - _ab_m)) if _m >= 1.0 else ""; var ts := Stil.komma(maxf(0.0, _s - _ab_s), 1) + " s" if _s >= .1 else ""
	if tm != _tm or ts != _ts or vor or _malen or _bt >= 0.0: _tm = tm; _ts = ts; _malen = false; _k.queue_redraw()
	_gr = lerpf(_gr, groesse(_m, _s) if _tm != "" or _ts != "" else .74, 1.0 - exp(-dt * 6.0)); _masse()
	var g := _gr; var platz := _platz(); g = minf(g, platz.y / maxf(_breit, 1.0)); var hoch := H_WORT + (H_ZAHL if _tm != "" or _ts != "" else 0.0); g = minf(g, (UNTEN_MAX - OBEN) / hoch)
	_x = platz.x if _x < 0.0 or _seit < .05 else lerpf(_x, platz.x, 1.0 - exp(-dt * 12.0)); var gz := g * (1.0 + .13 * _ruck); if not Stil.ruhig and _seit < REIN: gz *= lerpf(.86, 1.0, _seit / REIN)
	var raus := clampf(_rest / RAUS, 0, 1) if _rest >= 0.0 else 1.0; var y := OBEN + g * hoch * .5; if not Stil.ruhig: y -= (1.0 - raus) * (1.0 - raus) * 60.0
	_k.scale = Vector2(gz, gz); _k.position = Vector2(_x, y); _k.modulate.a = raus * clampf(_seit / REIN, 0, 1) * (1.0 if _bt < 0.0 else clampf((FALL - _bt) / .22, 0, 1) if not Stil.ruhig else clampf(1.0 - _bt / .25, 0, 1)); _k.visible = true
## Mitte und Breite des freien Streifens oben: links kann eine Meldung stehen, rechts Geld oder Polizei
var rechts_frei := 48.0                     ## setzt hud.gd: so viel ist rechts oben belegt
var links_frei := 48.0
func _platz() -> Vector2:
	var l := links_frei; var r := size.x - rechts_frei; var m := clampf(size.x * .5, minf(l + _breit * _gr * .5, r), maxf(r - _breit * _gr * .5, l)); if r - l < _breit * _gr: m = (l + r) * .5
	return Vector2(m, maxf(160.0, minf(m - l, r - m) * 2.0))
const H_WORT := 92.0; const H_ZAHL := 128.0; const LUFT := 44.0
func _masse() -> void:
	var b := Z.breite(_wort, Stil.wort(), G_WORT); _breit = maxf(b, _zeile())
func _zeile() -> float: return (Z.breite(_nullen(_tm), Stil.liste(), G_M) if _tm != "" else 0.0) + (LUFT if _tm != "" and _ts != "" else 0.0) + (Z.breite(_nullen(_ts), Stil.liste(), G_S) if _ts != "" else 0.0)
## Breite nach Stellen, nicht nach Ziffern: so wackelt nichts
static func _nullen(t: String) -> String:
	var o := ""
	for c in t: o += "0" if c >= "0" and c <= "9" else c
	return o
func flaeche() -> Rect2: var b := Vector2(_breit, H_WORT + (H_ZAHL if _tm != "" or _ts != "" else 0.0)) * _k.scale; return Rect2(_k.position - b * .5, b)

# ------------------------------------------------------------------ Zeichnen (0,0 = Mitte des Blocks)
## Schrift mit weichem Schein und feiner Kante
func _text(t: String, p: Vector2, f: Font, g: int, farbe: Color) -> void:
	if t == "" or farbe.a <= .01: return
	var a := farbe.a; for q: Array in [[26, .11, 4.0], [18, .14, 3.0], [11, .20, 2.0], [5, .72, 1.0]]: _k.draw_string_outline(f, p + Vector2(0, q[2]), t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, q[0], Color(RUSS, q[1] * a))
	_k.draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, g, farbe)
func _male() -> void:
	if _bt >= 0.0: _bruch_malen(); return
	var zahlen := _tm != "" or _ts != ""; var h := H_WORT + (H_ZAHL if zahlen else 0.0); var sb := Vector2(_breit * 1.45 + 120.0, h * 1.75 + 60.0); _k.draw_texture_rect(_schein, Rect2(-sb * .5, sb), false, Color(1, 1, 1, .70 if Stil.kontrast else .54))
	var y := -h * .5 + 82.0; var u := 1.0 if Stil.ruhig else Stil.sanft(_wt / .14); var bw := Z.breite(_wort, Stil.wort(), G_WORT)
	if _wort_alt != "" and _wt < .10: var ba := Z.breite(_wort_alt, Stil.wort(), G_WORT); _text(_wort_alt, Vector2(-ba * .5, y - (0.0 if Stil.ruhig else _wt / .10 * 34.0)), Stil.wort(), G_WORT, Color(Stil.PAPIER, 1.0 - _wt / .10))
	_text(_wort, Vector2(-bw * .5, y + (1.0 - u) * 30.0 * (1.0 if _wort_alt != "" else 0.0)), Stil.wort(), G_WORT, Color(Stil.PAPIER, u if _wort_alt != "" else 1.0))
	if not zahlen: return
	var f := Stil.liste(); var x := -_zeile() * .5; y += 126.0; var gelb := Stil.gewinn()
	if _tm != "": _text(_tm, Vector2(x, y), f, G_M, gelb if _rek and not _auf_s else Stil.PAPIER); x += Z.breite(_nullen(_tm), f, G_M) + LUFT
	if _ts != "": _text(_ts, Vector2(x, y), f, G_S, gelb if _rek and _auf_s else Stil.PAPIER)
	if _rek and _rest >= 0.0: Z.schild(_k, "Rekord", Vector2(-8.0, y + 19.0), 56.0, Stil.gewinn(), 1)

# ------------------------------------------------------------------ Sturz: es zerfaellt
## Jeder Buchstabe bekommt einen Stoss, kippt und faellt. Von links nach rechts reisst es, darum faellt nicht alles auf einmal
func _zerfallen() -> void:
	laeuft = ""; _rest = -1.0; _bt = 0.0; _ruck = 0.0; _bruch.clear(); var zahlen := _tm != "" or _ts != ""; var y := -(H_WORT + (H_ZAHL if zahlen else 0.0)) * .5 + 82.0; _teile(_wort, Vector2(-Z.breite(_wort, Stil.wort(), G_WORT) * .5, y), Stil.wort(), G_WORT)
	if not zahlen: return
	var x := -_zeile() * .5; _teile(_tm, Vector2(x, y + 126.0), Stil.liste(), G_M); if _tm != "": x += Z.breite(_nullen(_tm), Stil.liste(), G_M) + LUFT
	_teile(_ts, Vector2(x, y + 126.0), Stil.liste(), G_S)
func _teile(t: String, p: Vector2, f: Font, g: int) -> void:
	for i in t.length():
		if t[i] == " ": continue
		var x0 := Z.breite(t.left(i), f, g); var b := Z.breite(t[i], f, g); _bruch.append({c = t[i], f = f, g = g, b = b, p = p + Vector2(x0 + b * .5, -g * .34), v = Vector2(randf_range(-150.0, 150.0) + (p.x + x0) * .5, randf_range(-330.0, -60.0)), w = randf_range(1.6, 4.6) * (1.0 if randf() < .5 else -1.0), ab = clampf((p.x + x0) / 900.0 + .5, 0, 1) * .045 + randf() * .025})
func _bruch_malen() -> void:
	for q: Dictionary in _bruch:
		var t := maxf(0.0, _bt - float(q.ab)) if not Stil.ruhig else 0.0; var w: float = q.w * t * (1.0 + t); var o: Vector2 = q.p + q.v * t + Vector2(0, 2300.0 * t * t)
		_k.draw_set_transform(o, w); var a := Vector2(-q.b * .5, q.g * .34); _k.draw_string_outline(q.f, a + Vector2(0, 2), q.c, HORIZONTAL_ALIGNMENT_LEFT, -1, q.g, 9, Color(RUSS, .55)); _k.draw_string(q.f, a, q.c, HORIZONTAL_ALIGNMENT_LEFT, -1, q.g, Stil.PAPIER)
	_k.draw_set_transform(Vector2.ZERO)
