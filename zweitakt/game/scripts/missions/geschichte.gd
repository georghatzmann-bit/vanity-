extends Node
## DIE GESCHICHTE in 8 Kapiteln. Nur ein Angebot (Stern auf der Karte, Handy): Kein Kapitel startet von selbst, keins sperrt etwas anderes. Jedes Kapitel ist eine Liste von Schritten; Schritte warten auf dich, Lernschritte gehen nach einer Weile von selbst weiter.
##   beginne(kap) -> bool · laeuft() · abbruch() · liste() -> Eintraege fuer list()/Karte · takt(dt, p)
## Schritt: {h = Hinweis, sag = [[Wer, Text], ...], ziel = Vector2, name = Zielname, r = Radius, halt = anhalten, bis = Callable() -> bool, max = s bis es von selbst weitergeht, tu = Callable() beim Start, min = s mindestens, live = Callable() -> Hinweis, der sich aendert}
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Marker := preload("res://scripts/jobs/marker.gd")
const Weg := preload("res://scripts/jobs/weg.gd")
const FARBE := Color("#ffc65a")
const KAP := [
	{name = "Erste Meter", text = "Anlassen, losrollen, nicht umfallen.", ort = [15, 975], lohn = 10}, {name = "Kupplung knallen lassen", text = "Der Trick, den jeder hier können will.", ort = [15, 975], lohn = 15},
	{name = "Kohldampf", text = "Dein Magen knurrt. Fahr zum McDonald's.", ort = [15, 975], lohn = 20}, {name = "Papierkram", text = "Am Rathaus entscheidest du: anmelden oder ohne Schild fahren.", ort = [-91, 817], lohn = 15},
	{name = "Durst bei der Feuerwehr", text = "Die Feuerwehr feiert, und keiner hat Getränke. Edeka hat welche.", ort = [-206, 428], lohn = 30}, {name = "Die Spätschicht", text = "Eine Nachricht ohne Absender. Du bist neugierig.", ort = [489, -1190], lohn = 15},
	{name = "Das erste Rennen", text = "Benno sagt, dein Moped ist ein Rasenmäher. Das lässt du nicht auf dir sitzen.", ort = [15, 975], lohn = 30}, {name = "Stadtgespräch", text = "Zeig der ganzen Feuerwehr, was du kannst.", ort = [632, 807], lohn = 80},
]
var m: Node
var _k := -1; var _i := 0; var _schritte: Array = []; var _t := 0.0; var _gesagt := 0; var _sag_t := 0.0; var _hud := {}; var _hud_t := 0.0; var _marke: Node3D; var _ziel := Vector2.INF; var _weg := Weg.new(); var _p: Node3D
var _merk := {}; var _wahl := ""; var _punkte := 0
func _ready() -> void:
	Events.stunt.connect(func(a: String, n: int, _x: String) -> void: if _k == 7 and a != "smash": _punkte += n)
	Events.crash.connect(func(_a: float, _b: Vector3) -> void: if _k == 4 and _merk.has("kisten") and int(_merk.kisten) == 3: _merk.kisten = 2; Events.toast.emit("Klirr!", "Eine Kiste hat es erwischt. Zwei reichen auch.", "info"))
func laeuft() -> bool: return _k >= 0
func neu() -> void: _aufraeumen()
func _aufraeumen() -> void:
	_k = -1; _schritte = []; if is_instance_valid(_marke): _marke.queue_free()
	_marke = null; _ziel = Vector2.INF; _weg.leer(); _merk = {}; _wahl = ""
static var _halt := {}          ## Haltepunkt je Kapitel: die Suche am Strassennetz kostet, der Ort aendert sich nie
func liste() -> Array:
	var l := []; var kap: int = m.kapitel()
	for i in KAP.size():
		var q: Dictionary = KAP[i]; if not _halt.has(i): _halt[i] = Strecke.halt(Vector2(q.ort[0], q.ort[1]), 60.0)
		var h: Dictionary = _halt[i]; var g := "" if i == kap and _bereit(i) else ("Schon erledigt." if i < kap else ("Verdiene erst 200 € oder hab eine Panne." if i == kap else "Erst das Kapitel davor."))
		l.append({id = "kap%d" % i, name = q.name, text = _text(i), art = "geschichte", art_name = "Geschichte", symbol = "stern", farbe = FARBE, pos = h.get("ort", Vector2(q.ort[0], q.ort[1])), offen = g == "", grund = g, fertig = i < kap, medaille = 0, best = null, lohn = [q.lohn], ab_ps = 0, mal = int(i < kap)})
	return l
func _bereit(i: int) -> bool: return true if i != 5 else _spaet_reif()
func _jobs() -> Node: return get_tree().get_first_node_in_group("jobs") if is_inside_tree() else null
func _spaet() -> Object: var j := _jobs(); return j.get("spaet") if j else null
## Schuppen selbst gefunden (oder schon in einem Stand aus 0.1 gekannt): Dann kam nie eine Nachricht, und niemand redet davon
func _ohne_nachricht() -> bool: var s := _spaet(); return s != null and s.has_method("entdeckt") and s.entdeckt() and not bool(s.fach().get("nachricht", false))
func _text(i: int) -> String: return "Den weißen Schuppen kennst du schon. Schau nach, was dort nachts los ist." if i == 5 and _ohne_nachricht() else str(KAP[i].text)
func _spaet_reif() -> bool:
	var j := _jobs(); var ein := 0; var ko := get_tree().get_first_node_in_group("konto") if is_inside_tree() else null; if ko and ko.has_method("gesamt"): ein = int(ko.gesamt().get("ein", 0))
	return ein >= 200 or int(Game.state.get("money", 0)) >= 200 or (j and j.has_method("z") and int(j.z().stat.get("pannen", 0)) > 0) or _kaputt()
func _kaputt() -> bool: var v: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null; return is_instance_valid(v) and v.has_method("defekte") and v.defekte().any(func(d: Dictionary) -> bool: return d.get("stufe", "") == "defekt")

func beginne(k: int) -> bool:
	if k != m.kapitel() or not _bereit(k): Events.toast.emit("Noch nicht", str(liste()[clampi(k, 0, KAP.size() - 1)].grund), "warn"); return false
	var g: String = m._beschaeftigt() if not laeuft() else ""; if g != "": Events.toast.emit("Geht gerade nicht", g, "warn"); return false
	_aufraeumen(); m._zone_aus(); m._marken_weg(); _p = Game.player; _k = k; _punkte = 0; _schritte = call("_kap%d" % k); _i = -1
	_hud = {id = "kap%d" % k, titel = KAP[k].name, hinweis = "", text = _text(k), typ = "geschichte", farbe = FARBE, symbol = "stern", quelle = "missionen", zeit_rest = -1.0, ziel = Vector2.INF, ziel_name = "", schritte = _schritte.size(), schritt = 0}
	m.current = _hud; Events.mission_started.emit(_hud); m.anzeige.ansage(KAP[k].name, "Kapitel %d" % (k + 1)); _weiter(); return true
func abbruch(text := "Kein Problem. Der Stern bleibt auf der Karte.") -> void: var h := _hud; _aufraeumen(); m.current = {}; h.titel_ende = "Abgebrochen"; h.text_ende = text; h.abgebrochen = true; Events.mission_ended.emit(h, false)
func _weiter() -> void:
	_i += 1; _t = 0.0; _gesagt = 0; _sag_t = .25; _merk.erase("basis"); if is_instance_valid(_marke): _marke.queue_free(); _marke = null
	if _i >= _schritte.size(): _fertig(); return
	var s: Dictionary = _schritte[_i]; _hud.schritt = _i; _hud.hinweis = s.get("h", ""); _ziel = Vector2.INF; _hud.erase("strecke"); _hud.erase("rest_m"); _hud.ziel = Vector2.INF; _hud.ziel_name = ""
	if s.has("ziel"):
		var h := Strecke.halt(s.ziel, 60.0); _ziel = s.ziel if s.get("genau", false) else h.get("ort", s.ziel); _hud.ziel = _ziel; _hud.ziel_name = s.get("name", ""); _marke = Marker.make(s.get("symbol", "stern"), FARBE, s.get("name", "")); _marke.radius = minf(float(s.get("r", 7.0)), 7.0) * .8; add_child(_marke); _marke.global_position = Vector3(_ziel.x, Strecke.hoehe(_ziel), _ziel.y)
	_hud.ueberall = _ziel == Vector2.INF
	if s.has("tu"): (s.tu as Callable).call()
	_hud_t = 0.0; Events.mission_updated.emit(_hud)
func _fertig() -> void:
	var k := _k; var h := _hud; _aufraeumen(); m.fach("geschichte").kap = k + 1; m.current = {}; h.titel_ende = "Kapitel geschafft"; h.text_ende = KAP[k].name; Events.mission_ended.emit(h, true); m.klang("ui_level"); m._pause = 3.0
	m.zahle(KAP[k].lohn, "Kapitel: " + str(KAP[k].name)); m.anzeige.ergebnis({ok = true, titel = KAP[k].name, text = "Kapitel %d von %d" % [k + 1, KAP.size()], medaille = 0, geld = KAP[k].lohn, rekord = false, best = null, neu = "Kapitel %d, %s" % [k + 2, KAP[k + 1].name] if k + 1 < KAP.size() else ""}); Game.save()

func takt(dt: float, p: Node3D) -> void:
	_p = p
	if _k < 0: return
	var s: Dictionary = _schritte[_i]; _t += dt; _sag_t -= dt; _hud_t -= dt; var hier := Vector2(p.global_position.x, p.global_position.z); var reden: Array = s.get("sag", [])
	if _gesagt < reden.size():
		if _sag_t <= 0.0: var x: Array = reden[_gesagt]; var dauer := 1.8 + str(x[1]).length() * .052; Events.say.emit(x[0], x[1], dauer); _gesagt += 1; _sag_t = dauer + .15
	var gut := false; var da: bool = _ziel != Vector2.INF and hier.distance_to(_ziel) < float(s.get("r", 7.0)) and (not s.get("halt", true) or absf(float(p.st.speed)) < 3.0)
	if s.has("bis"): gut = bool((s.bis as Callable).call()) and (_ziel == Vector2.INF or da)
	elif _ziel != Vector2.INF: gut = da
	else: gut = _gesagt >= reden.size() and _sag_t <= .3
	if s.has("max") and _t > float(s.max) and _gesagt >= reden.size(): gut = true
	if gut and _t > float(s.get("min", .6)): m.klang("ui_info"); _weiter(); return
	if _hud_t <= 0.0:
		_hud_t = .15
		if s.has("live"): _hud.hinweis = (s.live as Callable).call()
		if _ziel != Vector2.INF: _hud.strecke = _weg.takt(hier, _ziel, .15); _hud.rest_m = _weg.rest
		m.current = _hud; Events.mission_updated.emit(_hud)

# ------------------------------------------------------------------ Kapitel
func _st() -> RefCounted: return _p.st
func _t_(a: String) -> String: return m.taste(a)
func _weit(meter: float) -> bool:
	var q := Vector2(_p.global_position.x, _p.global_position.z); if not _merk.has("basis"): _merk.basis = q; _merk.w = 0.0
	_merk.w += q.distance_to(_merk.basis); _merk.basis = q; return _merk.w > meter
func _kap0() -> Array: return [
	{h = "%s gedrückt halten: Gas" % _t_("gas"), bis = func() -> bool: return _weit(25.0), max = 60.0},
	{h = "Lenken mit %s und %s" % [_t_("links"), _t_("rechts")], bis = func() -> bool: return _weit(60.0) and _merk.get("l", 0.0) >= 0.0, max = 60.0},
	{h = "Bremsen mit %s, bis du stehst" % _t_("bremse"), bis = func() -> bool:
		if absf(float(_st().speed)) > 5.0: _merk.schnell = true
		return _merk.get("schnell", false) and absf(float(_st().speed)) < .8, max = 60.0},
	{h = "%s halten und loslassen: springen" % _t_("springen"), tu = func() -> void: _merk.sp = _sprung(), bis = func() -> bool: return _sprung() > int(_merk.get("sp", 0)), max = 25.0},
	{h = "%s drücken: andere Kamera, auch vom Lenker" % _t_("kamera"), tu = func() -> void: _merk.kam = _kam(), bis = func() -> bool: return _kam() != _merk.get("kam", _kam()) or Input.is_action_just_pressed("kamera"), max = 25.0},
] + ([
	{h = "Dein Moped fährt mit Strom. Schalten musst du nicht" if _strom() else "Dein Roller hat Automatik. Schalten musst du nicht", min = 5.0, bis = func() -> bool: return _weit(80.0), max = 40.0},
] if _strom() or _st().get("stufenlos") == true else [
	{h = "%s drücken: Automatik oder selbst schalten" % _t_("schaltmodus"), tu = func() -> void: _merk.auto = bool(Game.settings.get("auto_shift", true)), bis = func() -> bool: return bool(Game.settings.get("auto_shift", true)) != _merk.get("auto", true) or Input.is_action_just_pressed("schaltmodus"), max = 25.0},
	{h = "", live = func() -> String: return "Du schaltest selbst: %s hoch, %s runter" % [_t_("hoch"), _t_("runter")] if not bool(Game.settings.get("auto_shift", true)) else "Automatik an. Das Moped schaltet für dich", min = 5.0, bis = func() -> bool: return _weit(80.0), max = 40.0},
])
func _sprung() -> int: var n: Variant = _p.get("spruenge"); return int(n) if n != null else 0          ## Sprünge mit der Taste (bike.gd)
func _strom() -> bool: return _st().get("elektro") == true          ## E Ride: nichts zu schalten, der Motor dreht im Stand nicht hoch
func _kam() -> String: var r: Node = Game.camera.get_parent() if is_instance_valid(Game.camera) else null; return str(r.get("mode")) if r else ""          ## die Ansicht steht am Kamera-Gestell (camera_rig.gd), nicht an der Kamera
## Werksdrossel (Beta): Mit der Kupplung kommt das Vorderrad nicht hoch. Dann lernt man in Kapitel 2 den Stoppie
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
static func gedrosselt(moped: Variant) -> bool: var w: Variant = moped.get("p") if is_instance_valid(moped) else null; return w is Dictionary and float(w.get("schnalz", 1.0)) <= 0.0
## Zu wenig Kraft zum Obenbleiben (Serien-Simson): Dann lobt man schon den Hopser
func _hopser() -> bool: return float(m.kann().hebt) < .55
## Zieht er noch einmal: erst hochdrehen, dann loslassen. Kam nichts hoch, sagt es das auch
func _hoch() -> float: return .78 if _hopser() else .55                    ## so hoch (Anteil der Höchstdrehzahl) muss er drehen: Wenig Leistung braucht viel Schwung
func _loslassen() -> String:
	var zieht := float(_st().clutch) > .3; _merk.los = 0 if zieht else int(_merk.get("los", 0)) + 1
	if zieht and float(_st().rpm) < float(_st().rpm_max) * _hoch(): return "%s halten und dabei %s: Der Motor dreht hoch" % [_t_("kupplung"), _t_("gas")]
	return ("Jetzt %s LOSLASSEN und weiter Gas geben" if int(_merk.los) < 9 else "Noch mal: langsam rollen, %s halten, Gas geben, loslassen") % _t_("kupplung")
func _kap1() -> Array: return [
	{h = "Mit dem Auto geht das nicht. Hol dein Moped aus der Garage", bis = func() -> bool: return not _p is Node or not Fahrzeug.ist_auto(Game.player), max = 45.0},
] if Fahrzeug.ist_auto(_p) else [
	{h = "Gedrosselt: Das Vorderrad hebt damit nicht", min = 5.0},
	{h = "Das Hinterrad schon! Fahr schneller als 25", bis = func() -> bool: return float(_st().speed) > 7.0, max = 60.0},
	{h = "", live = func() -> String: return "Jetzt %s und %s zusammen halten" % [_t_("kupplung"), _t_("bremse")] if float(_st().speed) > 6.0 or _st().stoppie else "Mehr Schwung! Dann %s und %s zusammen" % [_t_("kupplung"), _t_("bremse")], bis = func() -> bool: return bool(_st().stoppie), max = 90.0},
	{h = "", live = func() -> String: return "Oben %s kurz loslassen, dann wieder antippen" % _t_("bremse") if _st().stoppie else ("Stark! Noch einer: schnell, dann %s und %s" if _zaehl("stoppie") > 0 else "Noch mal: schnell, dann %s und %s zusammen") % [_t_("kupplung"), _t_("bremse")], bis = func() -> bool: return _zaehl("stoppie") >= 2, max = 75.0},
	{h = "Für Wheelies: Drossel raus in der Werkstatt", min = 6.0},
] if gedrosselt(_p) else [
	{h = "Such dir ein gerades Stück und roll langsam", bis = func() -> bool: return absf(float(_st().speed)) > 2.0, max = 30.0},
	{h = "%s antippen: Wheelie-Modus an" % _t_("kupplung"), bis = func() -> bool: return _p.get("wh_modus") == true or bool(_st().wheelie), max = 60.0} if Game.wheelie_antippen() else {h = "%s halten und dabei %s: Der Motor dreht hoch" % [_t_("kupplung"), _t_("gas")], bis = func() -> bool: return float(_st().clutch) > .7 and float(_st().throttle) > .6 and float(_st().rpm) > float(_st().rpm_max) * _hoch(), max = 60.0},
	{h = "", live = func() -> String: return "Jetzt Gas geben: Das Vorderrad kommt hoch" if _p.get("wh_modus") != false else "%s noch einmal antippen, dann Gas" % _t_("kupplung"), bis = func() -> bool: return bool(_st().wheelie), max = 90.0} if Game.wheelie_antippen() else {h = "", live = _loslassen, bis = func() -> bool: return bool(_st().wheelie), max = 90.0},
	{h = "", live = func() -> String: return ("Wenig Gas hält ihn oben. Zu steil? Kurz %s" % _t_("bremse") if not _hopser() else "Ja! Mehr als ein Hopser geht ab Werk nicht") if _st().wheelie else (("Stark! Gleich noch einer. Zu steil? Kurz %s" % _t_("bremse") if not _hopser() else "Ein Hopser! Gleich noch einer") if _zaehl("wheelie") > 0 else (("Noch mal: %s antippen, dann Gas geben" if Game.wheelie_antippen() else "Noch mal: %s halten, Gas geben, loslassen") % _t_("kupplung"))), bis = func() -> bool: return _zaehl("wheelie") >= 2, max = 75.0},
]
## Wie viele Wheelies oder Stoppies hat er in diesem Kapitel geschafft? Gelobt wird nur, was wirklich hochkam
func _zaehl(was: String) -> int:
	var w: bool = _st().get(was); if w and not _merk.get(was + "_an", false): _merk[was] = int(_merk.get(was, 0)) + 1
	_merk[was + "_an"] = w; return int(_merk.get(was, 0))
func _kap2() -> Array: return [
	{h = "Dein Magen knurrt. Fahr zum McDonald's", ziel = Vector2(478, -1175), name = "McDonald's", symbol = "burger", r = 24.0},
	{h = "Such dir etwas aus", tu = _bestellen, bis = func() -> bool: return _wahl != "", max = 90.0},
	{h = "Pommes-Pause. Kurz durchatmen", min = 5.5},
	{h = "", live = func() -> String: return "Satt! Dein Moped hat noch kein Kennzeichen. Das geht am Rathaus" if not _legal() else "Satt! Jetzt kannst du wieder überallhin", min = 6.0},
]
func _legal() -> bool: var Zu: GDScript = load("res://scripts/law/zulassung.gd") if ResourceLoader.exists("res://scripts/law/zulassung.gd") else null; return Zu == null or bool(Zu.status(str(Game.state.get("current", "s51"))).get("legal", false))
## Gleiche Ware, gleiche Preise und gleiche Wirkung wie im Laden (ui/ort.gd). Ohne Geld gibt es die Pommes geschenkt.
func _bestellen() -> void:
	var u: Node = m.ui(); var geld := int(Game.state.get("money", 0)); if u == null or not u.has_method("frage"): _iss("Pommes", 0, 1.3, 5); return
	var kn := [["Pommes (3 €)" if geld >= 3 else "Pommes (gratis)", "normal" if geld >= 11 else "haupt", _iss.bind("Pommes", 3 if geld >= 3 else 0, 1.3, 5)]]
	if geld >= 11: kn.append(["Großes Menü (11 €)", "haupt", _iss.bind("Großes Menü", 11, 1.6, 12)])
	u.frage("Was darf's sein?", "Wer satt ist, fährt besser: Tricks bringen danach eine Weile mehr Geld." if geld >= 3 else "Kein Kleingeld dabei? Die Pommes gehen heute aufs Haus.", kn)
func _iss(was: String, preis: int, faktor: float, minuten: int) -> void:
	_wahl = was; var e := get_tree().get_first_node_in_group("economy") if is_inside_tree() else null; if preis > 0 and (e == null or not e.bezahle(preis, was, "essen")): preis = 0
	if e and e.has_method("bonus_an"): e.bonus_an(faktor, minuten * 60.0, was); Events.toast.emit("Guten Appetit", "Tricks bringen %d Minuten lang %d %% mehr Geld." % [minuten, roundi((faktor - 1.0) * 100.0)], "ok")
	Events.say.emit("Drive-in", "Einmal %s, bitte sehr. Vorsicht, heiß. Und erst essen, dann fahren!" % was, 4.5)
func _kap3() -> Array: return [
	{h = "Fahr zum Rathaus", ziel = Vector2(-91, 817), name = "Rathaus", symbol = "stern", r = 9.0},
	{h = "Entscheide dich", tu = _papier, bis = func() -> bool: return _wahl != "", max = 90.0},
	{h = "", live = func() -> String: return "Angemeldet: mehr Lohn, Ruhe vor der Streife" if _wahl == "legal" else "Ohne Schild: weniger Lohn, Stunts zahlen mehr", min = 5.5},
	{h = "Ändern geht immer: am Rathaus oder im Handy", min = 5.0},
]
func _papier() -> void:
	var Zu: GDScript = load("res://scripts/law/zulassung.gd") if ResourceLoader.exists("res://scripts/law/zulassung.gd") else null; var id := str(Game.state.get("current", "s51")); var u: Node = m.ui()
	if Zu == null or u == null or not u.has_method("frage"): _wahl = "egal"; return
	var zu: Dictionary = Zu.status(id); var schild := "gross" if Zu.gross_ab_werk(id) else "versicherung"
	if zu.get("legal", false): _wahl = "legal"; Events.say.emit("Bürgerbüro", "Ihr Moped ist schon angemeldet. Der Nächste bitte!", 3.5); return
	if schild == "gross" and zu.get("art", "") == "gross" and int(zu.get("tage", 0)) > 0: _wahl = "illegal"; Events.say.emit("Bürgerbüro", "Angemeldet ist sie ja. Aber so, wie die klingt, fehlt da was. Der Nächste bitte!", 4.0); return
	var preis := int(Zu.kosten(id, schild, "rathaus")); var tu_legal := func() -> void:
		if Zu.anmelden(id, schild, "rathaus"): _wahl = "legal"; Events.say.emit("Bürgerbüro", "Hier ist Ihr Schild. Bitte gerade anschrauben. Gerade!", 4.0)
		else: _wahl = "spaeter"; Events.toast.emit("Hat nicht geklappt", str(Zu.get("letzter_text")), "warn")
	u.frage("Moped anmelden?", ("Mit Kennzeichen" if schild == "gross" else "Mit Versicherungskennzeichen") + " bekommst du bei Aufträgen mehr Lohn, und die Streife lässt dich meistens in Ruhe.\n\nOhne Schild gibt es für Stunts mehr Geld. Aber wenn sie dich anhalten, wird es teuer.", [["Ohne Schild fahren", "normal", func() -> void: _wahl = "illegal"; Events.say.emit("Bürgerbüro", "Dann eben nicht. Ich habe nichts gesehen. Der Nächste bitte!", 3.6)], ["Anmelden (%s)" % ("gratis" if preis == 0 else "%d €" % preis), "haupt", tu_legal]])
func _kap4() -> Array: return [
	{h = "Fahr zum Edeka", sag = [["Feuerwehr", "Hallo? Hier ist die Feuerwehr. Nein, es brennt nicht. Es ist schlimmer: Die Getränke sind leer!"]], ziel = Vector2(-206, 428), name = "Edeka", symbol = "kiste", r = 9.0},
	{h = "Kisten werden aufgeladen", min = 3.0, tu = func() -> void: _merk.kisten = 3; m.klang("ui_info"), sag = [["Edeka", "Drei Kisten Apfelschorle. Bitte nicht schütteln. Ich weiß, wer du bist."]]},
	{h = "Bring die Kisten zur Feuerwehr", live = func() -> String: return "Bring die Kisten zur Feuerwehr" if int(_merk.get("kisten", 3)) == 3 else "Zur Feuerwehr! Zwei Kisten sind noch heil", ziel = Vector2(632, 807), name = "Feuerwehr", symbol = "flagge", r = 12.0},
	{h = "Kisten werden abgeladen", tu = func() -> void: var n: int = _merk.get("kisten", 3); m.zahle(n * 20, "Getränke für die Feuerwehr"); Events.say.emit("Feuerwehr", "Zwei Kisten! Die dritte war wohl durstig." if n < 3 else "Alle drei heil! Du bist ein Held. Willst du ein Steak?", 4.0), min = 4.5, bis = func() -> bool: return true},
]
func _kap5() -> Array:
	var kennt := _ohne_nachricht(); return [
	{h = "Fahr zum weißen Schuppen am McDonald's" if kennt else "Such den weißen Schuppen beim McDonald's", tu = func() -> void: var s := _spaet(); if s and s.has_method("entdecken"): s.nachricht(); s.entdecken(), ziel = (load("res://scripts/shop/heimreise.gd") as GDScript).ort(), genau = true, name = "Weißer Schuppen", symbol = "schluessel", r = 4.5},
	{h = "%s: zweimal kurz hupen" % _t_("hupe"), bis = func() -> bool:
		var h: bool = _st().horn; if h and not _merk.get("h", false): _merk.n = int(_merk.get("n", 0)) + 1
		_merk.h = h; return int(_merk.get("n", 0)) >= 2, max = 25.0},
	{h = "Hier werden kaputte Teile wieder ganz", sag = [["Spätschicht", "Zweimal kurz. Du %s. Komm rein, aber tritt nicht ins Öl." % ("kennst dich also schon aus" if kennt else "hast die Nachricht also gelesen")]], tu = func() -> void: var s := _spaet(); if s and s.has_method("gib") and s.get("DANK") is Dictionary: s.gib(s.get("DANK").keys()[0], 2, "Du kannst ein Geheimnis behalten")},
]
func _kap6() -> Array: return [
	{h = "Fahr zum Marktplatz", ziel = Vector2(15, 975), name = "Marktplatz", symbol = "flagge", r = 14.0},
	{h = "", sag = [["Bremsen-Benno", "Na, Rasenmäher? Eine Runde um die Kirche? Zwei? Oder hast du Angst um die Blumenkübel?"]]},
	{h = "Im Rennen: Erst beim LOS los, dann Pfeil nach", min = 6.0},
	{h = "Fahr zur Stadtkirche, warm werden", ziel = Vector2(-52, 905), name = "Stadtkirche", symbol = "flagge", r = 14.0, halt = false},
	{h = "Das Rennen „Rund um die Kirche“ ist jetzt offen", min = 4.0, sag = [["Bremsen-Benno", "Ich steh dann an der Startlinie. Achte auf die Flagge am Altstadtring."]]},
]
## Kapitel 8: Vier Stoppies oder sechs Drifts. Beides geht mit jedem Serienmoped (gemessen: 175 und 115 Punkte je Stueck, mit der Beta 685 Punkte in einer Minute)
const SHOW := 600.0
func _trick_tipp() -> String: return "Fahr schnell, dann %s und %s zusammen" % [_t_("kupplung"), _t_("bremse")] if _hopser() or gedrosselt(_p) else "Wheelies zählen am meisten"
func _kap7() -> Array: return [
	{h = "Fahr zur Feuerwehr", sag = [["Feuerwehr", "Stimmt eigentlich, was man über dich erzählt? Komm vorbei und zeig es uns. Wir stehen alle draußen."]], ziel = Vector2(632, 807), name = "Feuerwehr", symbol = "stern", r = 13.0},
	{h = "", sag = [["Feuerwehr", "Also du bist das. Dann zeig mal ein paar Tricks, sonst gibst du die nächste Runde Apfelschorle aus."]], tu = func() -> void: _punkte = 0},
	{h = "", live = func() -> String: return "Zeig Tricks: %d von %d Punkten" % [_punkte, int(SHOW)] if fmod(_t, 9.0) < 3.0 else _trick_tipp(), bis = func() -> bool: return _punkte >= SHOW * (1.0 if _t < 180.0 else .5), max = 420.0},          # nach drei Minuten reicht die Haelfte: Hier bleibt niemand haengen
	{h = "Applaus! Heimsheim kennt jetzt dein Moped", min = 7.0, tu = func() -> void: m.klang("ui_erfolg"), sag = [["Feuerwehr", "Tatütata! Das war besser als jede Übung! Du gehörst jetzt zur Stadt wie der Brunnen."]]},
]
