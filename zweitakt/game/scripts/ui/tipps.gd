extends RefCounted
## TASTEN-TIPPS BEIM FAHREN: immer nur EINE Taste auf einmal, und erst dann, wenn man sie braucht. hud.gd ruft takt().
##   Erste Fahrt      Gas, Lenken, Bremse, Kupplung nacheinander, jeder höchstens 8 s. Wer es macht, sieht kurz einen Haken, dann ist die Tafel weg. Wer es von selbst kann, sieht den Tipp gar nicht erst
##   Danach           nur bei Bedarf: feststecken -> zuruecksetzen, Auftrag angenommen -> Karte, Nachricht da -> Handy, rueckwaerts -> Blick nach hinten ...
##   Springen         einmal nach 45 s Fahrt, auch in alten Spielstaenden (neu in 0.2.2)
##   Gelerntes        steht in Game.settings.gelernt und kommt nicht wieder. Neues Spiel (neu_start) fragt nur die vier Grundtasten noch einmal ab
## Steht schon eine andere Taste im Bild (Werkstatt, Flicken, Aufstehen) oder laeuft ein Kunststueck, ist der Tipp weg und kommt danach wieder. Einstellung "Tipps" = Aus: gar keine.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const GRUND := ["gas", "lenken", "bremse", "kupplung"]
## id -> [Tasten, was sie macht, ein Satz dazu, so lange stehen lassen (s), Zeichen zwischen zwei Tasten]
const TEXT := {
	gas = [["gas"], "Gas geben", "", 8.0, ""],
	lenken = [["links", "rechts"], "Lenken", "", 8.0, ""],
	bremse = [["bremse"], "Bremsen", "Im Stand fährst du damit rückwärts.", 8.0, ""],
	kupplung = [["kupplung"], "Vorderrad hoch", "Halten, Vollgas geben, loslassen.", 8.0, ""],
	springen = [["springen"], "Springen", "Halten und loslassen: höher.", 8.0, ""],
	stoppie = [["kupplung", "bremse"], "Hinterrad hoch", "Beim Fahren beide halten. Oben kurz loslassen.", 8.0, "+"],
	reset = [["reset"], "Zurück auf die Straße", "Wenn du feststeckst.", 8.0, ""],
	karte = [["karte"], "Karte", "Dort siehst du den Weg und alle Orte.", 8.0, ""],
	handy = [["handy"], "Handy", "Dort findest du Nachrichten, Aufträge und den Markt.", 8.0, ""],
	kamera = [["kamera"], "Nach hinten schauen", "Taste halten. Kurz drücken wechselt die Ansicht.", 8.0, ""],
	hoch = [["hoch"], "Nächster Gang", "Der Motor dreht schon ganz hoch.", 6.0, ""],
	runter = [["runter"], "Kleinerer Gang", "Der Motor hat zu wenig Drehzahl.", 6.0, ""],
	licht = [["licht"], "Licht an", "Es ist dunkel, und die Streife achtet darauf.", 8.0, ""],
	fahrstufe = [["runter", "hoch"], "Weniger oder mehr Kraft", "ECO fährt weit, RACE zieht am stärksten.", 8.0, ""],
	extra = [["nitro"], "Extra zünden", "Kurzer, kräftiger Schub.", 8.0, ""],
}
## Bei der E Ride geht der Wheelie anders
const TEXT_E := {kupplung = [["kupplung"], "Wheelie-Modus", "Antippen, dann Gas und Bremse im Wechsel.", 8.0, ""]}      ## E Ride, Roller und wer den Fahrer kuppeln laesst (Game.wheelie_antippen)
## Im Auto gibt es kein Vorderrad hoch, dafuer die Handbremse und Blinker
const TEXT_A := {kupplung = [["kupplung"], "Handbremse", "In der Kurve ziehen: Das Heck rutscht.", 8.0, ""], fahrstufe = [["runter", "hoch"], "Blinker", "Links und rechts. Beide zusammen: Warnblinker.", 8.0, ""], reset = [["reset"], "Zurück auf die Straße", "Wenn du feststeckst oder auf der Seite liegst.", 8.0, ""]}
func _auto() -> bool: return is_instance_valid(Game.player) and Game.player.get("raeder") is Array
## Diese kommen so oft, wie man sie braucht. Alles andere nur einmal
const HAKEN := .45                         ## so lange (s) steht der Haken
const IMMER := {reset = 40.0, licht = 90.0, hoch = 25.0, runter = 25.0}      ## Pause (s) bis zum naechsten Mal
const AB := {reset = 2.5, hoch = 1.2, runter = 2.0, licht = 1.5}             ## so lange (s) muss es gelten

var hud: Control                           ## hud.gd
var bild := Control.new()                  ## liegt im HUD ueber allem anderen
var id := ""                               ## Tipp, der gerade im Bild steht ("" = keiner)
var a := 0.0                               ## Deckkraft 0..1
var _fertig := false; var _spaeter := false; var _t := 0.0; var _haken := 0.0; var _pause := 1.2; var _uhr := 0.0; var _pruef := 0.0; var _fahrt := 0.0
var _tut := {}; var _seit := {}; var _sperre := {}; var _nachricht := false; var _wheelie := -1.0; var _darf := true

func verbinden(h: Control) -> void:
	hud = h; bild.set_anchors_preset(Control.PRESET_FULL_RECT); bild.mouse_filter = Control.MOUSE_FILTER_IGNORE; bild.modulate.a = 0.0; bild.draw.connect(_male); h.add_child(bild)
	Events.wheelie_live.connect(func(m: float, _s: float, _w: float) -> void: if m > 2.5: _geschafft("kupplung"); _wheelie = _uhr)
	Events.toast.connect(func(_t1: String, _t2: String, art: String) -> void: if art == "nachricht": _nachricht = true)
	if h.ui: h.ui.schirm_gewechselt.connect(func(n: String) -> void: if n in ["karte", "handy"]: _geschafft(n))
## Losfahren. neues_spiel: die vier Grundtasten noch einmal zeigen
func neu_start(neues_spiel: bool) -> void:
	id = ""; a = 0.0; bild.modulate.a = 0.0; _pause = 1.2; _spaeter = false; _fahrt = 0.0; _tut = {}; _seit = {}; _sperre = {}; _nachricht = false; _wheelie = -1.0
	if neues_spiel: Game.settings.gelernt = _liste().filter(func(k: Variant) -> bool: return not k in GRUND)
func gelernt(k: String) -> bool: return k in _liste()
func _liste() -> Array: var l: Variant = Game.settings.get("gelernt", []); return l if l is Array else []
func _merke(k: String) -> void:
	if IMMER.has(k): _sperre[k] = _uhr + float(IMMER[k]); return
	if gelernt(k): return
	Game.settings.gelernt = _liste() + [k]; Game.save_settings()
func _geschafft(k: String) -> void:
	if k == id and not _fertig: _fertig = true; _haken = HAKEN
	_merke(k)

# ------------------------------------------------------------------ Takt
func takt(dt: float, b: Node3D) -> void:
	_uhr += dt; var st: RefCounted = b.st; _darf = b.get("input_enabled") != false; _lerne(st, dt)
	var platz := frei(st) or id == "gas"; var an := id != "" and platz and not (_fertig and _haken <= 0.0)
	a = move_toward(a, 1.0 if an else 0.0, dt * (7.0 if an else 9.0)); if a > 0.0 or bild.modulate.a > 0.0: bild.modulate.a = Stil.sanft(a); bild.queue_redraw()
	if id != "":
		var v: float = absf(st.speed); if platz: _t += dt
		if _fertig: _haken = maxf(0.0, _haken - dt)
		elif id == "gas" and _t > float(TEXT[id][3]): _spaeter = true; _fertig = true; _haken = 0.0      # steht noch: kurz weg, dann noch einmal
		elif _t > float(TEXT[id][3]) or (v > 2.0 if id == "reset" else IMMER.has(id) and not _noetig(id)): _merke(id); _fertig = true; _haken = 0.0
		if _fertig and _haken <= 0.0 and a <= .01: _pause = 5.0 if _spaeter and not gelernt("gas") else .7 if id in GRUND.slice(0, 2) else (9.0 if id == "bremse" else 20.0); id = ""
		return
	_pause -= dt; _pruef -= dt; if _pruef > 0.0 or not platz and gelernt("gas") or str(Game.settings.get("tipps", "selten")) == "aus": return
	_pruef = .2; var n := _brauche(st); if n != "": id = n; _t = 0.0; _fertig = false; _spaeter = false; _haken = 0.0
## Ganz am Anfang geht "Gas geben" vor, auch wenn man gerade vor einer Werkstatt oder Mission steht
func gas_zuerst() -> bool: return id == "gas" or _fahrt <= 0.0 and _pause > 0.0 and not _spaeter and not gelernt("gas") and str(Game.settings.get("tipps", "selten")) != "aus"
## Steht sonst nichts mit einer Taste im Bild?
func frei(st: RefCounted) -> bool: return not hud.kunst.da() and hud._za <= .01 and hud._tat.is_empty() and not st.crashed and (hud.ui == null or hud.ui.zone_text() == "" or not hud.ui.zone_frei())
func _halte(k: String, tut: bool, soll: float, dt: float) -> void:
	if gelernt(k) and k != id: return
	if tut: _tut[k] = float(_tut.get(k, 0.0)) + dt; if _tut[k] >= soll: _tut[k] = 0.0; _geschafft(k)
func _dauer(k: String, gilt: bool, dt: float) -> void: _seit[k] = float(_seit.get(k, 0.0)) + dt if gilt else 0.0
## Schaut mit, was der Spieler schon von selbst macht, und wie lange er etwas braucht
func _lerne(st: RefCounted, dt: float) -> void:
	var v: float = absf(st.speed); var g := Input.get_action_strength(&"gas"); var br := Input.get_action_strength(&"bremse"); var ku := Input.get_action_strength(&"kupplung"); if v > 2.0: _fahrt += dt
	_halte("gas", g > .3 and v > 1.5, .25, dt); _halte("lenken", v > 1.0 and absf(Input.get_axis(&"links", &"rechts")) > .3, .25, dt); _halte("bremse", br > .3 and st.speed > 1.0, .2, dt); _halte("stoppie", st.stoppie and ku > .3, .25, dt)
	_halte("kupplung", id == "kupplung" and (st.wheelie or ku > .3 and v > 2.0 and _auto()), .1, dt); _halte("kamera", Input.is_action_pressed(&"kamera"), .2, dt); _halte("extra", Input.is_action_pressed(&"nitro") and st.nitro > .1, .1, dt)
	_halte("springen", Input.is_action_pressed(&"springen") and not st.crashed, .05, dt)
	if IMMER.has(id) and Input.is_action_just_pressed(id): _geschafft(id)                    # heisst wie die Taste
	if st.elektro and (Input.is_action_just_pressed(&"hoch") or Input.is_action_just_pressed(&"runter")): _geschafft("fahrstufe")
	_dauer("reset", _darf and g > .5 and br < .1 and ku < .1 and v < .7 and st.engine_on and not st.airborne and not Input.is_action_pressed(&"handbremse") and not _kaputt(), dt)
	_dauer("hoch", not st.automatik and not st.elektro and not st.stufenlos and st.shift_hint > .55, dt); _dauer("runter", not st.automatik and not st.elektro and not st.stufenlos and st.gear > 1 and g > .5 and ku < .1 and st.rpm < st.rpm_max * .3, dt)
	_dauer("licht", _dunkel() and not st.headlight and v > 2.0, dt); _dauer("kamera", st.speed < -.8, dt); _dauer("karte", hud.ziel_ort() != Vector2.INF, dt)
func _kaputt() -> bool: return hud._defekt.any(func(d: Dictionary) -> bool: return int(d.stufe) >= 2)
func _dunkel() -> bool: return hud._stunde >= 21.0 or hud._stunde < 5.5
## Gedrosselte Serie: das Vorderrad kommt nie hoch, also auch keinen Tipp dazu
func _zu_schwach() -> bool: var p: Variant = Game.player.get("p") if is_instance_valid(Game.player) else null; return p is Dictionary and float(p.get("schnalz", 1.0)) <= 0.0
func _noetig(k: String) -> bool: return float(_seit.get(k, 0.0)) > 0.0
## Was hilft jetzt? Zuerst, was einen aufhaelt, dann die Grundtasten, dann der Rest mit viel Abstand
func _brauche(st: RefCounted) -> String:
	for k: String in AB: if float(_seit.get(k, 0.0)) > float(AB[k]) and _uhr > float(_sperre.get(k, -1.0)): return k
	if _pause > 0.0: return ""
	for k: String in GRUND: if not gelernt(k) and float(_tut.get(k, 0.0)) <= 0.0 and not (k == "kupplung" and _zu_schwach() and not _auto()): return k if k != "kupplung" or _fahrt > 10.0 and hud.auftrag.is_empty() or _fahrt > 120.0 else ""      # schon angetippt = kennt er
	if st.wheelie or st.airborne: return ""
	if not gelernt("kamera") and float(_seit.get("kamera", 0.0)) > 1.4: return "kamera"
	if not gelernt("karte") and float(_seit.get("karte", 0.0)) > 5.0: return "karte"
	if not gelernt("handy") and (_nachricht or _fahrt > 150.0 and hud.auftrag.is_empty()): return "handy"
	if not gelernt("extra") and hud.tacho._extra != "" and st.speed > 8.0: return "extra"
	if not gelernt("springen") and not _auto() and _fahrt > 45.0 and st.speed > 3.0 and st.speed < 15.0 and (hud.auftrag.is_empty() or _fahrt > 200.0): return "springen"
	if not gelernt("fahrstufe") and st.elektro and _fahrt > 60.0: return "fahrstufe"
	if not gelernt("stoppie") and _wheelie > 0.0 and _uhr - _wheelie > 12.0 and st.speed > 7.0 and hud.auftrag.is_empty(): return "stoppie"
	return ""

# ------------------------------------------------------------------ Zeichnen
## Links ueber der kleinen Karte (laeuft ein Auftrag, darueber): dort steht der Tipp nie auf dem Moped oder der Strasse. Taste, Wort, ein Satz. Geschafft = Haken hinter dem Wort
func _male() -> void:
	if id == "" or a <= .01: return
	var q: Array = TEXT_A[id] if TEXT_A.has(id) and _auto() else TEXT_E[id] if TEXT_E.has(id) and Game.wheelie_antippen() else TEXT[id]; var ok := _fertig and _haken > 0.0; var kh := 50.0; var g := 46; var namen: Array = (q[0] as Array).map(func(t: String) -> String: return Z.taste_name(t)); var luft := 36.0 if q[4] != "" else 10.0
	var kb := -luft; for n: String in namen: kb += Z.kappenbreite(n, kh) + luft
	var bt := Z.breite(q[1], Stil.liste(), g); var h := kh + (42.0 if q[2] != "" else 0.0); var b := maxf(kb + 20.0 + bt + 46.0, Z.breite(q[2], Stil.satz(), 28)); var x: float = hud.RAND - 32.0 - (0.0 if Stil.ruhig else (1.0 - Stil.sanft(a)) * 24.0); var y: float = hud.links_oben() - 30.0 - h; hud.flaechen.append(Rect2(x, y, b, h)); var x0 := x
	for i in namen.size():
		if i > 0 and q[4] != "": Z.auf_bild(bild, q[4], Vector2(x - luft * .5, y + 37), Stil.liste(), 36, Stil.PAPIER, 1)
		var w := Z.kappenbreite(namen[i], kh); if not (Z.gamepad and str(namen[i]).length() <= 1): bild.draw_rect(Rect2(x, y, w, kh).grow(2.0), Color(.047, .043, .031, .35))
		x += Z.taste(bild, namen[i], Vector2(x, y), kh) + luft
	x += 20.0 - luft; Z.auf_bild(bild, q[1], Vector2(x, y + 41), Stil.liste(), g, Stil.PAPIER); if q[2] != "": Z.auf_bild(bild, q[2], Vector2(x0, y + 86), Stil.satz(), 28, Stil.PAPIER)
	if ok: Sym.male(bild, "haken", Vector2(x + bt + 34.0, y + 26.0), 34.0 * (1.0 if Stil.ruhig else clampf((HAKEN - _haken) / .08, .4, 1.0)), Stil.PAPIER)
