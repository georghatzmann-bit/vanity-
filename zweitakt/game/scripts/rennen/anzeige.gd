extends CanvasLayer
## WAS MAN VOM RENNEN SIEHT: oben links die Frage eines Freundes (J = Ja), oben in der Mitte die Ampel groß, darunter was zu tun ist, unterwegs Zeit und Abstand, danach der Zettel mit den Zeiten.
## Zeichnet nur, entscheidet nichts (k = rennen.gd). Zahlen mit Komma, Zeiten auf Hundertstel, Reaktion auf Tausendstel.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Dyno := preload("res://scripts/bike/dyno.gd")
const WEISS := Color(1, .96, .84); const GELB := Color("#ffb01f"); const GRUEN := Color("#35e06a"); const ROT := Color("#ff3b28")
var k: Node; var _b := Bild.new(); var _an := 0.0; var _amp := 0.0; var _zet := 0.0; var _f := {}; var _q := {}; var _bild: Texture2D; var _ps := {}; var _blitz := 0.0; var _war := 0; var _mark := ""; var _mark_t := 9.0; var _mn := 0
func _ready() -> void: layer = 1; name = "RennAnzeige"; _b.a = self; _b.set_anchors_preset(Control.PRESET_FULL_RECT); _b.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_b)
func _menue() -> bool: var u: Node = k._ui(); return Game.in_menu or u != null and u.has_method("offen") and u.offen()
func _process(dt: float) -> void:
	_platz_machen(); visible = not _menue(); var hat: bool = not k.frage.is_empty(); if hat and _f != k.frage: _f = k.frage; _lade(_f)
	_an = move_toward(_an, 1.0 if hat else 0.0, dt * 6.0); _amp = move_toward(_amp, 1.0 if k.ph in ["stell", "ampel", "dunkel"] or k.ph == "lauf" and k._t < 1.6 else 0.0, dt * 5.0); _zet = move_toward(_zet, 1.0 if k.ph == "ende" or k.ph == "warte" and k._t > .5 else 0.0, dt * 5.0)
	var g: int = k.gelb() if k.ph in ["ampel", "lauf"] else 0; _blitz = 1.0 if g == 4 and _war != 4 else maxf(0.0, _blitz - dt * 2.2); _war = g; _mark_t += dt
	if k.ich and k.ich.z.size() != _mn: _mn = k.ich.z.size(); for m: String in ["m18", "m201"]: if k.ich.z.has(m) and k.ph == "lauf": _mark = "%s m   %s" % [m.substr(1), sek(k.ich.z[m])]; _mark_t = 0.0
	if visible and (_an > 0.0 or _amp > 0.0 or _zet > 0.0 or k.ph != "" or not k.gefragt.is_empty() or _blitz > 0.0): _b.queue_redraw(); _b.visible = true
	else: _b.visible = false
## Meldungen oben links rücken unter die Ampel, solange das Rennen läuft. Liegt der Zettel da, warten sie
var _platz := 0
func _platz_machen() -> void:
	var p := 0 if k.ph == "" else (2 if k.ph in ["warte", "ende"] else 1); var u: Node = k._ui(); if p == _platz or u == null or u.get("meldungen") == null: return
	_platz = p; var m: Control = u.meldungen; m.oben = 330.0 if p == 1 else m.OBEN; m.ruhe = p == 2; if p == 2: m._vor()
	m._stelle(); m._weiter()
func _input(e: InputEvent) -> void:
	if not e is InputEventKey or not e.pressed or e.echo or k.frage.is_empty() or _menue() or _an < .6: return
	var fd: Control = get_viewport().gui_get_focus_owner(); if fd is LineEdit: return          # er tippt gerade
	if e.physical_keycode == KEY_J: k.klang("ui_klick"); k.antworte(true); get_viewport().set_input_as_handled()
	elif e.physical_keycode == KEY_N: k.klang("ui_zurueck"); k.antworte(false); get_viewport().set_input_as_handled()
func _lade(f: Dictionary) -> void: var c: Dictionary = k.net.players[f.nr].cfg if k.net and k.net.players.has(f.nr) else {}; _ps = moped(c); _bild = bild(str(c.get("bike", "s51")))
static func bild(id: String) -> Texture2D: var p := "res://assets/ui/mopeds/%s.png" % id; return load(p) if ResourceLoader.exists(p) else null
static func moped(c: Dictionary) -> Dictionary:
	if c.is_empty(): return {name = "Moped", ps = 0.0}
	var n := str((Game.catalog.get("bikes", {}) as Dictionary).get(c.get("bike", "s51"), {}).get("name", "Moped")); return {name = n, ps = float(Dyno.stats(c).ps)}
static func sek(x: float, st := 2) -> String: return ("%.*f" % [st, x]).replace(".", ",")
static func einsatz(n: int) -> String: return "Ohne Einsatz" if n <= 0 else "Einsatz %d €" % n

class Bild extends Control:
	var a: CanvasLayer
	func _draw() -> void:
		var k: Node = a.k
		if a._an > .01: _frage(a._f, a._an)
		elif not k.gefragt.is_empty(): _warte(k.gefragt)
		if k.r.is_empty() or k.ich == null: return
		if a._amp > .01: _ampel(a._amp)
		if k.ph in ["lauf", "warte"]: _fahrt()
		if a._zet > .01: _zettel(a._zet)
	func _oben() -> float: var n: Node = a.k.net; return maxf(64.0, float(n.anzeige.oben)) if n and n.get("anzeige") != null and is_instance_valid(n.anzeige) else 64.0
	## „Max will ein Rennen“: heller Balken links oben, mit seinem Moped. Der Strich unten zeigt, wie lange noch
	func _frage(f: Dictionary, al: float) -> void:
		var br := 720.0; var ho := 226.0; var weg := 0.0 if Stil.ruhig else (1.0 - Stil.sanft(al)) * (br + 40.0); draw_set_transform(Vector2(-weg, _oben())); Z.balken(self, Rect2(-2, 0, br + 2, ho), Color(Stil.PAPIER, al if Stil.ruhig else 1.0))
		var t := "%s will ein Rennen" % f.name; Z.schreibe(self, t, Vector2(64, 60), Stil.titel(), Z.passend(t, Stil.titel(), 44, 400.0, 26), Stil.RUSS); Z.schreibe(self, "Drag Race, %d m" % f.lang, Vector2(64, 96), Stil.satz(), 28, Stil.RUSS); Z.schreibe(self, Strecken.titel(f.ort), Vector2(64, 128), Stil.satz(), 28, Stil.RUSS); Z.schreibe(self, a.einsatz(int(f.einsatz)), Vector2(64, 160), Stil.liste(), 28, Stil.RUSS)
		if a._bild: var g: Vector2 = a._bild.get_size(); var w := 230.0; draw_texture_rect(a._bild, Rect2(br - 64.0 - w - 14.0, 14.0, w, w * g.y / g.x), false)
		Z.schreibe(self, a._ps.name, Vector2(br - 84.0, 174), Stil.satz(), 25, Stil.RUSS, 2, 260.0); Z.schreibe(self, "%s PS" % a.sek(a._ps.ps, 1), Vector2(br - 90.0, 206), Stil.liste(), 30, Stil.RUSS, 2)
		if Z.gamepad: Z.schreibe(self, "Handy, dann „Rennen“", Vector2(64, 203), Stil.liste(), 28, Stil.RUSS)
		else: var x := 64.0; for q: Array in [["J", "Ja"], ["N", "Nein"]]: x += Z.taste(self, q[0], Vector2(x, 174), 36.0, true) + 10.0; x += Z.schreibe(self, q[1], Vector2(x, 202), Stil.liste(), 30, Stil.RUSS) + 28.0
		draw_rect(Rect2(0, ho - 5, (br - ho * Stil.SCHRAEGE) * clampf(float(f.t) / float(f.voll), 0.0, 1.0), 5), Stil.RUSS); draw_set_transform(Vector2.ZERO)
	func _warte(f: Dictionary) -> void:
		var t := "%s wird gefragt" % f.name; var u := "Drag Race, %d m. %s." % [f.lang, a.einsatz(int(f.einsatz))]; var br := maxf(Z.breite(t, Stil.titel(), 38), Z.breite(u, Stil.satz(), 27)) + 130.0; draw_set_transform(Vector2(0, _oben())); Z.balken(self, Rect2(-2, 0, br + 2, 104), Stil.PAPIER); Z.schreibe(self, t, Vector2(64, 48), Stil.titel(), 38, Stil.RUSS); Z.schreibe(self, u, Vector2(64, 82), Stil.satz(), 27, Stil.RUSS)
		draw_rect(Rect2(0, 99, (br - 104 * Stil.SCHRAEGE) * clampf((float(f.t) - 4.0) / float(f.voll), 0.0, 1.0), 5), Stil.RUSS); draw_set_transform(Vector2.ZERO)
	## Die Ampel groß: drei gelbe Lampen, eine grüne. Links und rechts, wer schon an der Linie steht
	func _ampel(al: float) -> void:
		var k: Node = a.k; var m := size.x * .5; var y := 44.0; var rot: bool = k.ich.frueh; var g: int = k.gelb() if k.ph in ["ampel", "lauf", "dunkel"] and float(k.r.gruen) < INF else 0; var br := 470.0
		Z.schraege(self, Rect2(m - br * .5 - 12.0, y, br, 118.0), Color(Stil.RUSS, .88 * al))
		for i in 3: _lampe(Vector2(m - 150.0 + i * 92.0, y + 59.0), 34.0, a.GELB, g == i + 1 and not rot, al)
		_lampe(Vector2(m + 142.0, y + 59.0), 44.0, a.ROT if rot else a.GRUEN, g == 4 or rot, al); if a._blitz > .01 and not Stil.ruhig: draw_circle(Vector2(m + 142.0, y + 59.0), 44.0 + 60.0 * (1.0 - a._blitz), Color(a.GRUEN, .5 * a._blitz * al), false, 6.0, true)
		_wer("Du", k.ich.vor, k.ich.steht, m - br * .5 - 34.0, y, 2, al); _wer(str(k.r.name), k.geg.vor, k.geg.steht, m + br * .5 + 34.0, y, 0, al)
		var t := _tu(); y += 172.0; if t != "": Z.auf_bild(self, t, Vector2(m, y), Stil.titel() if k.warnung != "" else Stil.liste(), 44 if k.warnung != "" else 36, Color(Stil.schlecht() if k.warnung.begins_with("Zu ") else Stil.PAPIER, al), 1); y += 44.0
		if k.ph in ["stell", "ampel"]: _reifen(m, y, al)
	func _lampe(p: Vector2, rad: float, f: Color, an: bool, al: float) -> void:
		if an: draw_circle(p, rad * 1.45, Color(f, .22 * al), true, -1, true)
		draw_circle(p, rad, Color(f if an else f.darkened(.80), al), true, -1, true); draw_circle(p, rad, Color(0, 0, 0, .5 * al), false, 3.0, true); if an: draw_circle(p - Vector2(rad, rad) * .28, rad * .34, Color(1, 1, 1, .45 * al), true, -1, true)
	func _wer(n: String, vor: bool, steht: bool, x: float, y: float, ausr: int, al: float) -> void:
		Z.auf_bild(self, n, Vector2(x, y + 46.0), Stil.titel(), Z.passend(n, Stil.titel(), 42, 260.0, 24), Color(Stil.PAPIER, al), ausr, 270.0); var s := 1.0 if ausr == 0 else -1.0
		for i in 2: _lampe(Vector2(x + s * (16.0 + i * 38.0), y + 78.0), 13.0, a.WEISS, [vor, steht][i], al)
		var t := "steht" if steht else ("fast" if vor else "rollt an"); Z.auf_bild(self, t, Vector2(x + s * 92.0, y + 88.0), Stil.satz(), 27, Color(Stil.PAPIER, .9 * al), ausr)
	func _tu() -> String:
		var k: Node = a.k; if k.warnung != "": return k.warnung
		match k.ph:
			"stell": return ("Steht. Jetzt wartest du auf %s." % k.r.name if not k.geg.steht else "Steht.") if k.ich.steht else ("Noch ein Stück vor" if k.ich.s > -4.0 else "Roll langsam an die Linie")
			"ampel": return "Gas loslassen, bei Grün wieder drauf" if k.gas_haengt() else "Bei Grün geht es los"
			"lauf": return "Los" if k.ich.los < 0.0 else ""
		return ""
	func _reifen(m: float, y: float, al: float) -> void:
		var w: float = a.k.buehne.waerme; var wort: String = a.k.buehne.wort(w); var t := "Reifen %s" % wort; if w < .8 and not Z.gamepad: t += "   (W und S zusammen halten)"
		Z.auf_bild(self, t, Vector2(m, y), Stil.satz(), 27, Color(Stil.PAPIER, .95 * al), 1); var r := Rect2(m - 130.0, y + 14.0, 260.0, 11.0); Z.schraege(self, r, Color(Stil.PAPIER, .30 * al)); Z.schraege(self, Rect2(r.position + Vector2(260.0 * .4, 0), Vector2(260.0 * .225, 11.0)), Color(Stil.PAPIER, .35 * al))
		if w > .02: Z.schraege(self, Rect2(r.position, Vector2(260.0 * w * .5, 11.0)), Color(Stil.verlust() if w > 1.25 else (Stil.SCHILD if w >= .8 else Stil.PAPIER), al))
	## Unterwegs: meine Zeit, darunter wer wie weit vorn ist
	func _fahrt() -> void:
		var k: Node = a.k; if k.ich.los < 0.0 or k.ph == "warte" and k._t > .5: return
		var m := size.x * .5; var y := 92.0; var al: float = 1.0 - float(a._amp); if al < .05: return
		var t: float = float(k.ich.z["m%d" % int(k.r.lang)]) if k.ich.fertig else (k.jetzt() - k.ich.los) / 1000.0; Z.auf_bild(self, a.sek(t, 2 if k.ich.fertig else 1), Vector2(m, y), Stil.titel(), 74, Color(Stil.PAPIER, al), 1)
		var d: float = k.abstand(); var n := roundi(absf(d)); var u := "Gleichauf" if n < 1 else ("%d m vor %s" % [n, k.r.name] if d > 0.0 else "%s ist %d m vorn" % [k.r.name, n]); Z.auf_bild(self, u, Vector2(m, y + 46.0), Stil.liste(), 36, Color(Stil.PAPIER, al), 1)
		if a._mark_t < 1.8: Z.schild(self, a._mark, Vector2(m, y + 66.0), 46.0, Stil.SCHILD, 1, al * clampf((1.8 - a._mark_t) * 4.0, 0.0, 1.0))
	## Der Zettel: links ich, rechts er. Was besser war, steht fett
	func _zettel(al: float) -> void:
		var k: Node = a.k; var e: Dictionary = k.ergebnis; var fertig: bool = not e.get("vorlaeufig", true); var ez: Dictionary = e.get("ich_z", k.ich.z); var gz: Dictionary = e.get("er_z", k.geg.z); var l := []; var lang: int = k.r.lang
		l.append(["Reaktion", "reaktion", 3]); l.append(["18 m", "m18", 2]); l.append(["201 m", "m201", 2]); if lang > 201: l.append(["402 m", "m402", 2])
		l.append(["Ab Grün", "gesamt", 2]); var zu: Array = e.get("zeilen", []) if fertig else []; var satz: String = e.get("satz", "") if fertig else ("Gestürzt. " if e.get("raus", "") == "sturz" else "") + "%s ist noch unterwegs." % k.r.name
		var br := 760.0; var ho := 214.0 + (l.size() + 1) * 40.0 + (34.0 if satz != "" else 0.0) + (zu.size() * 36.0 + 14.0 if not zu.is_empty() else 0.0) + 70.0; var y0 := maxf(96.0, minf(size.y * .5 - ho * .5 - 40.0, size.y - 400.0 - ho)); var weg := 0.0 if Stil.ruhig else (1.0 - Stil.sanft(al)) * (br + 40.0); draw_set_transform(Vector2(-weg, y0)); Z.balken(self, Rect2(-2, 0, br + 2, ho), Color(Stil.PAPIER, al if Stil.ruhig else 1.0))
		var kante := func(y: float) -> float: return br - y * Stil.SCHRAEGE - 40.0
		var ti: String = e.get("titel", "Im Ziel" if k.ich.fertig else "Raus") if fertig else ("Im Ziel" if k.ich.fertig else "Raus"); Z.schreibe(self, ti, Vector2(64, 78), Stil.titel(), 62, Stil.RUSS); if fertig and int(e.geld) != 0: Z.schild(self, Stil.plus(int(e.geld)).replace("-", "−"), Vector2(kante.call(80.0), 28.0), 58.0, Stil.SCHILD if int(e.geld) > 0 else Stil.verlust(), 2)
		var y := 118.0; if satz != "": Z.schreibe(self, satz, Vector2(64, y), Stil.satz(), 28, Stil.RUSS, 0, 600.0); y += 34.0
		var x1 := 400.0; var x2 := 600.0; y += 18.0; Z.schreibe(self, "Du", Vector2(x1, y), Stil.liste(), 28, Stil.RUSS, 2); Z.schreibe(self, k.r.name, Vector2(x2 + 10.0, y), Stil.liste(), Z.passend(k.r.name, Stil.liste(), 28, 175.0, 18), Stil.RUSS, 2, 185.0); y += 10.0; draw_rect(Rect2(64, y, x2 - 54.0, 2), Color(Stil.RUSS, .5)); y += 34.0
		for q: Array in l:
			var i: float = ez.get(q[1], -9.0); var g: float = gz.get(q[1], -9.0); var bi := i > -8.0 and (g < -8.0 or i <= g); var bg := g > -8.0 and (i < -8.0 or g < i); Z.schreibe(self, q[0], Vector2(64, y), Stil.satz(), 30, Stil.RUSS)
			Z.schreibe(self, a.sek(i, q[2]) if i > -8.0 else "–", Vector2(x1, y), Stil.titel() if bi else Stil.satz(), 32, Stil.RUSS if bi else Color(Stil.RUSS, .72), 2); Z.schreibe(self, a.sek(g, q[2]) if g > -8.0 else "–", Vector2(x2, y), Stil.titel() if bg else Stil.satz(), 32, Stil.RUSS if bg else Color(Stil.RUSS, .72), 2); y += 40.0
		Z.schreibe(self, "Tempo", Vector2(64, y), Stil.satz(), 30, Stil.RUSS); for q: Array in [[ez, x1], [gz, x2]]: Z.schreibe(self, "%d km/h" % roundi(q[0].kmh) if q[0].has("kmh") else "–", Vector2(q[1], y), Stil.satz(), 30, Stil.RUSS, 2)
		y += 40.0
		if not zu.is_empty(): draw_rect(Rect2(64, y - 26.0, x2 - 54.0, 2), Color(Stil.RUSS, .25)); y += 14.0          # eigenes Geld, nicht die Spalte des anderen
		for q: Array in zu: Z.schreibe(self, q[0], Vector2(64, y), Stil.satz(), 28, Stil.RUSS); Z.schreibe(self, Stil.plus(int(q[1])).replace("-", "−"), Vector2(x2, y), Stil.liste(), 28, Stil.RUSS, 2); y += 36.0
		if fertig and e.best.neu: Z.schreibe(self, "Neue Bestzeit für dein Moped", Vector2(64, ho - 70.0), Stil.liste(), 28, Stil.RUSS)
		elif fertig and not e.best.alt.is_empty(): Z.schreibe(self, "Deine Bestzeit: %s" % a.sek(e.best.alt[3 if lang > 201 else 2]), Vector2(64, ho - 70.0), Stil.satz(), 28, Stil.RUSS)
		if fertig:
			if k.noch_ich: Z.schreibe(self, "Warte auf %s" % k.r.name, Vector2(64, ho - 24.0), Stil.liste(), 30, Stil.RUSS)
			elif k.r.get("allein", false): Z.schreibe(self, "%s ist schon weiter" % k.r.name, Vector2(64, ho - 24.0), Stil.satz(), 28, Stil.RUSS)
			elif k._zone == "revanche": var w := Z.taste(self, "X" if Z.gamepad else "F", Vector2(64, ho - 54.0), 38.0, true); Z.schreibe(self, "Revanche" if not k.noch_er else "%s will nochmal" % k.r.name, Vector2(76 + w, ho - 24.0), Stil.liste(), 32, Stil.RUSS)
		draw_set_transform(Vector2.ZERO)
