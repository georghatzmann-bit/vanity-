extends Control
## TAFELN fuer die Befehle des Admins und die Show "Admin Abuse", bei ALLEN Spielern. Liegt ueber Fahranzeige und Meldungen, legt ui.gd an (Gruppe "admin_tafel").
##   ganz oben     schmale Schilder, die am Bildrand haengen: Show mit Restzeit, was bei mir gerade laeuft ("Geld x2 4:12"), kurz auch, wen es sonst getroffen hat ("Mia: Rakete")
##   oben Mitte    Ansage: ein Wort, ein kurzer Satz. Fliegt herein, steht hoechstens 2 s, fliegt weiter. Laeuft dort ein Kunststueck, steht sie kleiner darunter; neben einer Meldung rueckt sie zur Seite
##   Countdown     die letzten 10 Sekunden vor der Show als grosse Zahlen
##   Nachricht     vom Admin: gross fuer 2 s, danach steht sie noch als normale Meldung links oben, damit man sie zu Ende lesen kann
## Alles kommt von selbst aus net/admin.gd (befehl_da, show_stand, laeuft). Andere koennen ansage(titel, satz, art, sek) rufen: art "gelb" = Geschenk oder Show, "papier" = alles andere.
## Offene Menues bleiben frei, nur ueber dem Admin-Pult (admin_panel.gd) laeuft alles weiter. "Weniger Bewegung": nichts fliegt, es blendet nur.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const REIN := .20; const RAUS := .16; const STEHT := 1.9; const OBEN := 104.0
## id -> [Titel, Satz, Art, Klang]. Je Wert eigene Texte: id -> {Wert = [...]}. Geld, Volltanken, Herholen und Rechte melden sich selbst (fx/admin_spieler.gd, net/admin.gd) und stehen deshalb nicht hier
const TEXTE := {
	farbe = {sw = ["Schwarzweiß!", "Alles grau, wie früher", "papier", ""], film = ["Alter Film!", "Heimsheim wie vor 60 Jahren", "papier", ""], nachtsicht = ["Nachtsicht!", "Grün, aber du siehst alles", "papier", ""], bunt = ["Knallbunt!", "Mehr Farbe geht nicht", "gelb", ""], pixel = ["Pixel!", "Wie auf einem ganz alten Computer", "gelb", ""]},
	regnet = {baelle = ["Es regnet Bälle!", "Keine Angst, die tun nichts", "gelb", ""], donuts = ["Es regnet Donuts!", "Leider nicht zum Essen", "gelb", ""], enten = ["Es regnet Enten!", "Quietschgelb und überall", "gelb", ""]},
	ufo = ["Ein Ufo!", "Schau mal nach oben", "gelb", ""], beben = ["Erdbeben!", "Gut festhalten", "papier", ""], licht = ["Scheinwerfer an!", "Alle schauen auf dich", "gelb", ""],
	eis = ["Eingefroren!", "8 Sekunden im Eisblock", "papier", ""], glatteis = ["Glatteis!", "Vorsichtig lenken und bremsen", "papier", ""], hopser = ["Hopp!", "Einmal hoch in die Luft", "papier", ""], schub = ["Anschub!", "Festhalten", "papier", ""], hupen = ["Hupkonzert!", "Alle auf einmal", "papier", ""],
	geldregen = ["Geldregen!", "Sammle die Scheine ein", "gelb", "kasse"],
	geld_mal = {"2": ["Geld x2!", "Alles, was du verdienst, zählt doppelt", "gelb", "kasse"], "5": ["Geld x5!", "Alles, was du verdienst, zählt fünffach", "gelb", "kasse"]},
	paket = {normal = ["Überraschung!", "Für jeden ein Teil fürs Moped", "gelb", "ui_level"], selten = ["Seltenes Paket!", "Für jeden ein teures Teil", "gelb", "ui_level"], legendaer = ["Legendäres Paket!", "Mehr geht nicht. Schau, was drin ist", "gelb", "ui_level"]},
	feuerwerk = ["Feuerwerk!", "Schau nach oben", "papier", "stunt"],
	boellerregen = ["Böllerregen!", "Es knallt überall, tut aber nicht weh", "papier", "stunt"],
	disco = ["Disco!", "Der ganze Ort leuchtet", "papier", "stunt"],
	wetter = {sonne = ["Sonne!", "Die Straße wird trocken", "papier", "stunt"], regen = ["Regen!", "Pass auf, es wird rutschig", "papier", "stunt"], nebel = ["Nebel!", "Du siehst gleich fast nichts", "papier", "stunt"], gewitter = ["Gewitter!", "Es wird nass, und es donnert", "papier", "stunt"]},
	zeit = {morgen = ["Guten Morgen!", "Die Sonne geht auf", "papier", "stunt"], mittag = ["Mittag!", "Es ist wieder hell", "papier", "stunt"], abend = ["Abend!", "Die Sonne geht unter", "papier", "stunt"], nacht = ["Nacht!", "Mach das Licht an", "papier", "stunt"]},
	rakete = ["Rakete!", "Gut festhalten", "papier", "hupe_ente"],
	umwerfen = ["Umgefallen!", "Steh einfach wieder auf", "papier", "hupe_ente"],
	ballon = ["Ballon!", "Du schwebst und kannst dabei lenken", "papier", "hupe_ente"],
	verkehrt = ["Verkehrt!", "Links ist jetzt rechts", "papier", "hupe_ente"],
	kaefig = ["Eingesperrt!", "Gleich geht der Käfig wieder auf", "papier", "hupe_ente"],
	winzig = ["Winzig!", "Du bist jetzt ganz klein", "papier", "hupe_ente"],
	riesig = ["Riesig!", "Du bist jetzt der Größte im Ort", "papier", "hupe_ente"],
	dickkopf = ["Dickkopf!", "Schau dich mal von vorn an", "papier", "hupe_ente"],
	turbo = ["Turbo!", "Doppelte Leistung, und nichts geht kaputt", "gelb", "ui_level"],
	mond = ["Wie auf dem Mond!", "Du springst hoch und weit", "gelb", "ui_level"],
	sterne = {weg = ["Glück gehabt!", "Die Polizei sucht dich nicht mehr", "gelb", "ui_level"]},
	admin_aus = ["Kein Admin mehr", "Danke fürs Mitmachen", "papier", "stunt"],
}
const KURZ := {geld_mal = "Geld", turbo = "Turbo", mond = "Mond", eis = "Eingefroren", glatteis = "Glatteis", hopser = "Hopser", schub = "Anschub", licht = "Scheinwerfer", verkehrt = "Verkehrt", winzig = "Winzig", riesig = "Riesig", ballon = "Ballon", kaefig = "Käfig", dickkopf = "Dickkopf"}          ## was als Schild oben mitlaeuft
const ANDERE := {rakete = "Rakete", umwerfen = "Umgefallen", ballon = "Ballon", verkehrt = "Verkehrt", kaefig = "Käfig", winzig = "Winzig", riesig = "Riesig", dickkopf = "Dickkopf", turbo = "Turbo", mond = "Mond", geld = "Geschenk", sterne = "Polizei"}
var ui: Node; var a: Node; var band := Band.new(); var streif := Streif.new(); var zahl := Zahl.new()
var _warte: Array = []; var _ph := ""; var _rest := 0.0; var _such := 0.0; var _st := 0.0; var _warm: Array = []; var _erst := true; var _im := false
func _init() -> void:
	add_to_group("admin_tafel"); set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; process_mode = Node.PROCESS_MODE_ALWAYS; theme = Stil.thema()
	for c: Control in [streif, zahl, band]: c.set_anchors_preset(PRESET_FULL_RECT); c.mouse_filter = MOUSE_FILTER_IGNORE; add_child(c)

# ------------------------------------------------------------------ Von aussen
func ansage(titel: String, satz := "", art := "papier", sek := STEHT, ton := "", gross := false) -> void:
	if not frei(): return
	if gross: _warte.clear(); band.weg()          # Anfang und Ende der Show warten auf nichts
	_warte.append({titel = titel, satz = satz, art = art, sek = minf(sek, 2.4), ton = ton, gross = gross}); if _warte.size() > 3: _warte.pop_front()
## Darf gerade etwas gross ins Bild? In Menues nicht, nur ueber dem Admin-Pult
func frei() -> bool:
	if Game.in_menu: return false
	if ui == null: return true
	var o: Control = ui.oberster(); return ui.im_spiel and not is_instance_valid(ui.fremd) and (o == null or o.hud_an) and (ui.hud.visible or o != null)

# ------------------------------------------------------------------ Kern
func _suchen() -> void:
	a = get_tree().get_first_node_in_group("admin"); if a == null: return
	if a.befehl_da.is_connected(_da): return
	a.befehl_da.connect(_da); if DisplayServer.get_name() == "headless" or not a.moeglich(): return
	# die grossen Buchstaben jetzt schon malen, je Bild einen: sonst stockt das Spiel genau dann, wenn die erste Ansage kommt
	var alle := "Finale! Geschenk! Noch"; var gross := {}
	for t: Variant in TEXTE.values():
		if t is Array: alle += str(t[0])
		else: alle += "".join((t as Dictionary).values().map(func(z: Array) -> String: return z[0]))
	for c in alle: gross[c] = true
	for c in "Admin AbuseDswr’!": if c != " ": _warm.append([176, c, false])
	for c: String in gross: if c != " ": _warm.append([104, c, false])
	for c in "123": _warm.append([250, c, true]); _warm.append([130, c, true])
	for c in "0456789": _warm.append([170, c, true])
func _name(nr: int) -> Array:
	for q: Dictionary in a.spieler(): if int(q.nr) == nr: return [str(q.name), _farbe(nr, q)]
	return ["", Color.WHITE]
func _farbe(nr: int, q: Dictionary) -> Color: var n := get_tree().get_first_node_in_group("net"); return n.players[nr].farbe if n and n.get("players") is Dictionary and n.players.has(nr) else q.get("farbe", Color.WHITE)
func _da(id: String, d: Dictionary) -> void:
	if d.get("nach", false): return          # Nachzuegler: Es laeuft schon, dafuer reichen die Schilder oben
	if id == "nachricht": _nachricht(str(d.get("wert", ""))); return
	if not a.meint_mich(d):
		var n := _name(int(d.get("ziel", 0))); if ANDERE.has(id) and n[0] != "": streif.kurz("%s: %s" % [n[0], ANDERE[id]], n[1])
		return
	if not TEXTE.has(id) or not _wirkt(id): return
	var t: Variant = TEXTE[id]; if t is Dictionary: t = t.get(str(d.get("wert", "")).trim_suffix(".0"))
	if t is Array: ansage(t[0], t[1], t[2], STEHT, t[3])
## Rakete, Ballon und Kaefig gehen nicht ueberall (Werkstatt, Restaurant, Kontrolle). Dann sagt fx/admin_spieler.gd warum, und hier kommt nichts
func _wirkt(id: String) -> bool:
	if not id in ["rakete", "ballon", "kaefig", "eis"] or not a.get("knoten") is Dictionary: return true
	var k: Variant = a.knoten.get("spieler"); return not is_instance_valid(k) or not "_kid" in k or k._kid == id
func _nachricht(t: String) -> void:
	if t.strip_edges() == "": return
	if not frei() or ui != null and ui.hud.kunst.da(): Events.toast.emit("Admin", t, "info"); return          # mitten im Wheelie nichts vor die Nase halten
	_warte.append({titel = t, satz = "Admin", art = "post", sek = 2.0, ton = "ui_info", gross = false})

# ------------------------------------------------------------------ Takt
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), .1); _such -= dt; if (a == null or not is_instance_valid(a)) and _such <= 0.0: _such = 1.0; _suchen()
	if not _warm.is_empty(): var w: Array = _warm.pop_back(); Z.vorwaermen(Stil.wort(), w[0], w[1], w[2])
	var da := frei(); if Game.in_menu: _warte.clear(); band.weg(); _ph = ""; _erst = true
	visible = da; if not da: _warte.clear(); band.weg(); zahl.zeig(0)
	if not is_instance_valid(a): return
	_show(); if not da: return
	_streif(dt); band.platz(_platz(), dt); band.takt(dt); zahl.takt(dt, ui != null and ui.hud.visible and ui.hud.kunst.da())
	if band.fertig(): if band.d.get("art", "") == "post": Events.toast.emit("Admin", str(band.d.titel), "info")
	if band.fertig(): band.weg()
	if not _warte.is_empty() and zahl.n == 0:
		if band.d.is_empty(): band.zeig(_warte.pop_front()); _ton(str(band.d.ton))
		else: band.eile()          # die naechste wartet: diese geht nach einer Sekunde
func _ton(n: String) -> void:
	if n == "": return
	var s := get_tree().get_first_node_in_group("sfx"); if s: s.play(n, null, -7.0 if n.begins_with("hupe") else 0.0)
## Freier Streifen fuer die Ansage: [Mitte x, Oberkante, Breite, Groesse]
func _platz() -> Array:
	var l := 40.0; var r := size.x - 40.0; var y := OBEN; var g := 1.0; if ui == null: return [size.x * .5, y, r - l, g]
	var m: Node = ui.meldungen; if m and m.unterkante() > 0.0: l = maxf(l, m.rechtskante() + 26.0)
	var k: Control = ui.hud.kunst; if ui.hud.visible: r = minf(r, size.x - k.rechts_frei - 14.0)
	if k.da() and ui.hud.visible: y = k.UNTEN_MAX + 22.0; g = .70; if m == null or m.unterkante() < y: l = 40.0
	return [(l + r) * .5 if r - l < 1100.0 else size.x * .5, y, r - l, g]
func _show() -> void:
	var st: Dictionary = a.show_stand(); var ph := str(st.get("phase", "")); var rest := float(st.get("rest", 0.0)); var mi := int(st.get("minuten", 0))
	if ph != _ph:
		match ph:
			"vorlauf": if rest > 12.0: ansage("Admin Abuse", "Geht in %s los. Bleib hier!" % _lang(rest), "gelb", 2.2, "ui_level", true)
			"an":
				if _ph == "vorlauf" or rest > mi * 60.0 - 3.0: zahl.zeig(0); ansage("Admin Abuse", "%d Minuten lang kann alles passieren" % mi, "gelb", 2.3, "hupe_mehrklang", true); _jubel()
				else: ansage("Admin Abuse", "Läuft schon, noch %s" % Stil.dauer(rest), "gelb", STEHT, "ui_level")
			"aus": if _ph == "an": ansage("Das war’s!", "Bis zum nächsten Admin Abuse", "gelb", 2.2, "jubel", true)
		_ph = ph
	elif ph == "vorlauf":
		for q: float in [60.0, 30.0]: if _rest > q and rest <= q and _rest - rest < 2.0: ansage("Noch %s" % _lang(q), "Dann beginnt Admin Abuse", "gelb", 1.7, "ui_info")
	elif ph == "an" and _rest > 60.0 and rest <= 60.0 and _rest - rest < 2.0 and mi > 1: ansage("Finale!", "Die letzte Minute", "gelb", STEHT, "ui_level")
	_rest = rest; var n := ceili(rest) if ph == "vorlauf" and rest <= 10.0 and rest > 0.0 else 0
	if n != zahl.n and (n == 0 or band.d.is_empty() or rest < 9.0): zahl.zeig(n); if n > 0 and frei(): _warte.clear(); band.weg(); _ton("ui_info" if n <= 3 else "ratsche")
func _jubel() -> void:
	var s := get_tree().get_first_node_in_group("sfx"); if s and frei(): s.play("jubel", null, -3.0)
static func _lang(s: float) -> String: var m := roundi(s / 60.0); return "einer Minute" if m == 1 and s > 45.0 else "%d Minuten" % m if s > 45.0 else "%d Sekunden" % roundi(s)
func _streif(dt: float) -> void:
	streif.takt(dt); _st -= dt; if _st > 0.0: return
	_st = .1; var l := []; var st: Dictionary = a.show_stand(); var ph := str(st.get("phase", ""))
	if ph == "vorlauf": l.append({k = "show", t = "Admin Abuse in", z = float(st.rest), v = 0.0, gelb = true})
	elif ph == "an": l.append({k = "show", t = "Admin Abuse", z = float(st.rest), v = 0.0, gelb = true})
	if str(Game.settings.get("hud", "voll")) != "aus":
		for q: Dictionary in a.laeuft():
			if not KURZ.has(q.id) or not a.meint_mich({ziel = q.get("ziel", 0)}): continue
			var t: String = KURZ[q.id]; if q.id == "geld_mal": t = "Geld x%d" % int(q.get("wert", 2))
			var alt := l.filter(func(w: Dictionary) -> bool: return w.k == q.id); if alt.is_empty(): l.append({k = q.id, t = t, z = float(q.rest), v = 0.0, gelb = false})
			else: alt[0].z = maxf(alt[0].z, float(q.rest))
	var tief := 0.0; var n := get_tree().get_first_node_in_group("net"); if n: for c: Node in n.get_children(): if c.get("schwach_an") is float and c.schwach_an > .01: tief = 48.0          # "Deine Leitung ist gerade schwach" steht dort
	streif.soll(l.slice(0, 5), tief)

# ------------------------------------------------------------------ Schilder am oberen Rand
class Streif extends Control:
	const H := 40.0; const G := 25
	var l: Array = []; var _k := {t = "", f = Color.WHITE, z = 0.0, an = 0.0}; var _tief := 0.0; var _bild := ""; var _k_war := false          ## l: {k, t, z, gelb, an 0..1, x, b, geht}
	func kurz(t: String, f: Color) -> void: _k = {t = t, f = f, z = 2.4, an = 0.0}; queue_redraw()
	func soll(neu: Array, tief: float) -> void:
		_tief = tief; for q: Dictionary in l: q.geht = true
		for n: Dictionary in neu:
			var da := false; for q: Dictionary in l: if q.k == n.k: q.t = n.t; q.z = n.z; q.geht = false; da = true
			if not da: n.an = 0.0; n.geht = false; n.x = INF; n.b = 0.0; l.append(n)
	func _breite(q: Dictionary) -> float: return Z.breite(q.t, Stil.schmal(), G) + 12.0 + Z.breite("0:00" if q.z < 600.0 else "00:00", Stil.schmal(), G) + 34.0 + H * Stil.SCHRAEGE
	func takt(dt: float) -> void:
		if l.is_empty() and _k.z <= 0.0 and _k.an <= 0.0: return
		for q: Dictionary in l: q.an = move_toward(q.an, 0.0 if q.geht else 1.0, dt / .16)
		l = l.filter(func(q: Dictionary) -> bool: return not (q.geht and q.an <= 0.0)); _k.z = maxf(0.0, _k.z - dt); _k.an = move_toward(_k.an, 1.0 if _k.z > 0.0 else 0.0, dt / .14)
		var ges := 0.0; for q: Dictionary in l: q.b = _breite(q); ges += q.b * q.an + 4.0
		var x := size.x * .5 - ges * .5; var bew := false
		for q: Dictionary in l:
			var zx := x; x += q.b * q.an + 4.0
			if q.x == INF: q.x = zx
			else: q.x = lerpf(q.x, zx, 1.0 - exp(-dt * 16.0)); bew = bew or absf(q.x - zx) > .5
		var b := "%s|%s" % [_tief, ",".join(l.map(func(q: Dictionary) -> String: return "%s%d%.2f" % [q.t, ceili(q.z), q.an]))]; if b != _bild or bew or _k.an > 0.0 or _k_war: _bild = b; _k_war = _k.an > 0.0; queue_redraw()
	func _draw() -> void:
		var s := H * Stil.SCHRAEGE; var y0 := _tief
		for q: Dictionary in l:
			var an := Stil.sanft(q.an); var y := y0 if Stil.ruhig else y0 - (1.0 - an) * (H + 6.0); var f := Stil.SCHILD if q.gelb else Stil.RUSS; var tx := Stil.RUSS if q.gelb else Stil.PAPIER; var al := an if Stil.ruhig else 1.0
			Z.viereck(self, Rect2(q.x, y - 2.0, q.b, H + 2.0), Color(f, al), s, s); var x: float = q.x + 17.0 + s * .5; x += Z.schreibe(self, q.t, Vector2(x, y + 29.0), Stil.schmal(), G, Color(tx, al)) + 12.0; Z.schreibe(self, Stil.dauer(q.z), Vector2(x, y + 29.0), Stil.schmal(), G, Color(tx if q.gelb or q.z > 5.0 else Stil.SCHILD, al))
		if _k.an > 0.0 and _k.t != "":          # wen es sonst getroffen hat: direkt darunter
			var b := Z.breite(_k.t, Stil.schmal(), G) + 60.0 + s; var x := size.x * .5 - b * .5; var y := y0 + (H + 6.0 if not l.is_empty() else 0.0); var al: float = _k.an if Stil.ruhig else 1.0; if not Stil.ruhig: y -= (1.0 - Stil.sanft(_k.an)) * (y + H + 6.0)
			Z.viereck(self, Rect2(x, y, b, H), Color(Stil.PAPIER, al), s, s); draw_circle(Vector2(x + 26.0, y + H * .5), 7.0, Color((_k.f as Color).darkened(.12), al), true, -1, true); Z.schreibe(self, _k.t, Vector2(x + 44.0, y + 29.0), Stil.schmal(), G, Color(Stil.RUSS, al))

# ------------------------------------------------------------------ Countdown
class Zahl extends Control:
	var n := 0; var t := 0.0; var eng := false          ## eng: Ein Kunststueck laeuft, dann nur die letzten drei, kleiner darunter
	func zeig(x: int) -> void:
		if n != x: n = x; t = 0.0; queue_redraw()
	func takt(dt: float, e: bool) -> void:
		eng = e; if n > 0: t += dt; queue_redraw()
	func _draw() -> void:
		if n <= 0 or eng and n > 3: return
		var end := n <= 3; var g := 130 if eng else 250 if end else 170; var al := clampf(t / .05, 0.0, 1.0) * (1.0 - smoothstep(.78, .98, t)); var k := 1.0 if Stil.ruhig else lerpf(1.45, 1.0, Stil.sanft(t / .16)) * (1.0 + t * .03); var y := 340.0 if eng else 128.0; Z.hof(self, Rect2(size.x * .5 - 190.0, y - 26.0, 380.0, 60.0 + g * .8), .30 * (1.0 - smoothstep(.9, 1.0, t)))
		Z.auf_bild(self, "Admin Abuse in", Vector2(size.x * .5, y), Stil.liste(), 40 if not eng else 30, Stil.PAPIER, 1); var m := Vector2(size.x * .5, y + 26.0 + g * .40)
		draw_set_transform(m, 0.0, Vector2(k, k)); Z.auf_bild(self, str(n), Vector2(-g * .03, g * .345), Stil.wort(), g, Color(Stil.SCHILD if end else Stil.PAPIER, al), 1); draw_set_transform(Vector2.ZERO)

# ------------------------------------------------------------------ Ansage
## Heller oder gelber Balken mit dem Wort, darunter versetzt ein schwarzer mit dem Satz. Der eine kommt von links, der andere von rechts, die Buchstaben springen nacheinander hinein
class Band extends Control:
	var d := {}; var t := 0.0; var ende := 0.0; var _p := [960.0, 104.0, 1800.0, 1.0]; var _ze := PackedStringArray(); var _b := 0.0; var _g := 96; var _bs := 0.0
	func weg() -> void: if not d.is_empty(): d = {}; queue_redraw()
	func fertig() -> bool: return not d.is_empty() and t >= ende
	func eile() -> void: ende = minf(ende, maxf(t, 1.0 if d.get("art", "") != "post" else 1.8) + RAUS)
	func platz(p: Array, dt: float) -> void:          # kommt mittendrin ein Kunststueck oder eine Meldung, gleitet sie zur Seite
		if d.is_empty(): _p = p; return
		var u := 1.0 - exp(-dt * 14.0); for i in 4: _p[i] = lerpf(_p[i], p[i], u)
	func zeig(x: Dictionary) -> void:
		d = x; t = 0.0; ende = float(x.sek) + REIN;
		if x.art == "post": _g = 52; _ze = Z.zeilen(x.titel, Stil.titel(), _g, 1080.0, 3); _b = 0.0; for z in _ze: _b = maxf(_b, Z.breite(z, Stil.titel(), _g))
		else: _g = 176 if x.gross else 104; _ze = PackedStringArray([x.titel]); _b = Z.breite(x.titel, Stil.wort(), _g)
		_bs = Z.breite(x.satz, Stil.satz(), GS()); queue_redraw()
	func GS() -> int: return 50 if d.get("gross", false) else 38
	func takt(dt: float) -> void: if not d.is_empty(): t += dt; queue_redraw()
	static func ruck(x: float) -> float: x = clampf(x, 0.0, 1.0); var c := 1.9; return 1.0 + (c + 1.0) * pow(x - 1.0, 3.0) + c * pow(x - 1.0, 2.0)          ## schiesst ein wenig ueber das Ziel
	func rahmen() -> Rect2: var k := _mass(); var h := _hoehe() * k; return Rect2(_p[0] - (_b * .5 + 80.0) * k, _p[1] if not d.get("gross", false) else 54.0, (_b + 160.0) * k, h)
	func _hoehe() -> float: return (_g * 1.02 + (0.0 if d.satz == "" else GS() * 1.35)) if d.art != "post" else _ze.size() * _g * 1.12 + 88.0
	func _mass() -> float: var bmax: float = _p[2] if not d.get("gross", false) else size.x - 80.0; return minf(_p[3] if not d.get("gross", false) else 1.0, bmax / (maxf(_b, _bs) + 190.0))
	func _draw() -> void:
		if d.is_empty(): return
		var raus := clampf((t - (ende - RAUS)) / RAUS, 0.0, 1.0); var al := 1.0; var gross: bool = d.gross; var k := _mass(); var cx: float = _p[0] if not gross else size.x * .5; var weit := size.x * .75 / k; var x1 := 0.0; var x2 := 0.0; var trieb := (t - ende * .5) * 22.0
		if Stil.ruhig: al = clampf(t / .12, 0.0, 1.0) * (1.0 - raus); trieb = 0.0
		else: x1 = -(1.0 - ruck(t / REIN)) * weit + raus * raus * weit * 1.3; x2 = (1.0 - ruck((t - .07) / REIN)) * weit - raus * raus * weit * 1.3
		draw_set_transform(Vector2(cx, _p[1] if not gross else 54.0), 0.0, Vector2(k, k)); var gelb: bool = d.art == "gelb"; var f := Color(Stil.SCHILD if gelb else Stil.PAPIER, al); var ru := Color(Stil.RUSS, al)
		if d.art == "post": _post(x1 + trieb, x2 - trieb, f, ru); draw_set_transform(Vector2.ZERO); return
		var h := _g * 1.02; var s := h * Stil.SCHRAEGE; var b := _b + 130.0 + s if not gross else (size.x + 200.0) / k; var xb := x1 + trieb - b * .5
		if not Stil.ruhig: Z.viereck(self, Rect2(xb - 26.0 + minf(0.0, x1 * .12), 10.0, b, h), ru, s, s)          # Schlagschatten, haengt beim Hereinfliegen nach
		Z.viereck(self, Rect2(xb, 0.0, b, h), f, s, s); var x := x1 + trieb - _b * .5; var y := h * .5 + _g * .345; var w := Stil.wort(); var ti: String = d.titel
		if Stil.ruhig: Z.schreibe(self, ti, Vector2(x, y), w, _g, ru)
		else:
			for i in ti.length():          # jeder Buchstabe kommt etwas spaeter und springt hinein
				var u := clampf((t - .10 - i * .016) / .17, 0.0, 1.0); if u <= 0.0 or ti[i] == " ": continue
				draw_string(w, Vector2(x + Z.breite(ti.left(i), w, _g), y + (1.0 - ruck(u)) * _g * .42), ti[i], HORIZONTAL_ALIGNMENT_LEFT, -1, Z.gr(w, _g), Color(ru, clampf(u * 2.5, 0.0, 1.0)))
		if d.satz == "": draw_set_transform(Vector2.ZERO); return
		var gs := GS(); var hs := gs * 1.42; var ss := hs * Stil.SCHRAEGE; var bs := _bs + 76.0 + ss; var xs := x2 - trieb + minf(_b * .5 - bs * .5 + 70.0, 90.0) - (0.0 if not gross else 0.0) - bs * .5; Z.viereck(self, Rect2(xs, h - 10.0, bs, hs), ru, ss, ss); Z.schreibe(self, d.satz, Vector2(xs + bs * .5, h - 10.0 + hs * .5 + gs * .33), Stil.satz(), gs, Color(Stil.PAPIER, al), 1); draw_set_transform(Vector2.ZERO)
	## Nachricht des Admins: heller Zettel, oben links sitzt das Schild "Admin"
	func _post(x1: float, x2: float, f: Color, ru: Color) -> void:
		var h := _ze.size() * _g * 1.12 + 44.0; var s := h * Stil.SCHRAEGE; var b := maxf(_b, 420.0) + 130.0 + s; var x := x1 - b * .5; Z.viereck(self, Rect2(x - 14.0, 44.0 + 10.0, b, h), ru, s, s); Z.viereck(self, Rect2(x, 44.0, b, h), f, s, s)
		for i in _ze.size(): Z.schreibe(self, _ze[i], Vector2(x1, 44.0 + 22.0 + _g * .86 + i * _g * 1.12), Stil.titel(), _g, ru, 1)
		Z.schild(self, "Admin", Vector2(x2 - b * .5 + 40.0 + s, 0.0), 56.0, Color(Stil.RUSS, f.a))
