extends Node
## DIE GESCHICHTE in 8 Kapiteln. Jedes Kapitel ist eine Liste von Schritten; Schritte warten auf dich, Lernschritte gehen nach einer Weile von selbst weiter.
##   beginne(kap) -> bool · laeuft() · abbruch() · liste() -> Eintraege fuer list()/Karte · takt(dt, p)
## Schritt: {h = Hinweis, sag = [[Wer, Text], ...], ziel = Vector2, name = Zielname, r = Radius, halt = anhalten, bis = Callable() -> bool, max = s bis es von selbst weitergeht, tu = Callable() beim Start, frei = Leonie darf auf-/absteigen}
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Marker := preload("res://scripts/jobs/marker.gd")
const FARBE := Color("#ffc65a")
const KAP := [
	{name = "Erste Meter", text = "Anlassen, losrollen, nicht umfallen.", ort = [15, 975], lohn = 30}, {name = "Kupplung knallen lassen", text = "Der Trick, den jeder hier können will.", ort = [15, 975], lohn = 40},
	{name = "Leonie hat Hunger", text = "Hol Leonie am Marktplatz ab und fahr mit ihr zum McDonald's.", ort = [15, 975], lohn = 60}, {name = "Papierkram", text = "Am Rathaus entscheidest du: anmelden oder ohne Schild fahren.", ort = [-91, 817], lohn = 50},
	{name = "Durst bei der Feuerwehr", text = "Die Feuerwehr feiert, und keiner hat Getränke. Edeka hat welche.", ort = [-206, 428], lohn = 90}, {name = "Die Spätschicht", text = "Leonie kennt jemanden, der jemanden kennt.", ort = [489, -1190], lohn = 50},
	{name = "Das erste Rennen", text = "Benno sagt, deine S51 ist ein Rasenmäher. Das lassen wir nicht stehen.", ort = [15, 975], lohn = 80}, {name = "Stadtgespräch", text = "Zeig der ganzen Feuerwehr, was du kannst.", ort = [632, 807], lohn = 250},
]
var m: Node
var leonie_frei := false
var _k := -1; var _i := 0; var _schritte: Array = []; var _t := 0.0; var _gesagt := 0; var _sag_t := 0.0; var _hud := {}; var _hud_t := 0.0; var _marke: Node3D; var _ziel := Vector2.INF; var _weg := PackedVector2Array(); var _weg_t := 0.0; var _p: Node3D
var _merk := {}; var _tipp := 0.0; var _wahl := ""; var _punkte := 0
func _ready() -> void:
	Events.stunt.connect(func(a: String, n: int, _x: String) -> void: if _k == 7 and a != "smash": _punkte += int(n * (1.5 if m.leonie.dabei else 1.0)))
	Events.crash.connect(func(_a: float, _b: Vector3) -> void: if _k == 4 and _merk.has("kisten"): _merk.kisten = maxi(1, int(_merk.kisten) - 1); Events.toast.emit("Klirr!", "Eine Kiste weniger. Noch %d übrig." % int(_merk.kisten), "warn"))
func laeuft() -> bool: return _k >= 0
func neu() -> void: _aufraeumen(); _tipp = 0.0
func _aufraeumen() -> void:
	_k = -1; _schritte = []; if is_instance_valid(_marke): _marke.queue_free()
	_marke = null; _ziel = Vector2.INF; _merk = {}; _wahl = ""; leonie_frei = false; if m and m.leonie: m.leonie.stumm = false
func liste() -> Array:
	var l := []; var kap: int = m.kapitel()
	for i in KAP.size():
		var q: Dictionary = KAP[i]; var h := Strecke.halt(Vector2(q.ort[0], q.ort[1]), 60.0); var g := "" if i == kap and _bereit(i) else ("Schon erledigt." if i < kap else ("Fahr noch ein bisschen und verdiene Geld. Leonie meldet sich." if i == kap else "Das kommt später."))
		l.append({id = "kap%d" % i, name = q.name, text = q.text, art = "geschichte", art_name = "Geschichte", symbol = "stern", farbe = FARBE, pos = h.get("ort", Vector2(q.ort[0], q.ort[1])), offen = g == "", grund = g, fertig = i < kap, medaille = 0, best = null, lohn = [q.lohn], ab_ps = 0, mal = int(i < kap)})
	return l
func _bereit(i: int) -> bool: return true if i != 5 else _spaet_reif()
func _jobs() -> Node: return get_tree().get_first_node_in_group("jobs") if is_inside_tree() else null
func _spaet() -> Object: var j := _jobs(); return j.get("spaet") if j else null
func _spaet_reif() -> bool:
	var j := _jobs(); var ein := 0; var ko := get_tree().get_first_node_in_group("konto") if is_inside_tree() else null; if ko and ko.has_method("gesamt"): ein = int(ko.gesamt().get("ein", 0))
	return ein >= 500 or int(Game.state.get("money", 0)) >= 500 or (j and j.has_method("z") and int(j.z().stat.get("pannen", 0)) > 0) or _kaputt()
func _kaputt() -> bool: var v: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null; return is_instance_valid(v) and v.has_method("defekte") and v.defekte().any(func(d: Dictionary) -> bool: return d.get("stufe", "") == "defekt")

func beginne(k: int) -> bool:
	if k != m.kapitel() or not _bereit(k): Events.toast.emit("Noch nicht", str(liste()[clampi(k, 0, KAP.size() - 1)].grund), "warn"); return false
	var g: String = m._beschaeftigt() if not laeuft() else ""; if g != "": Events.toast.emit("Geht gerade nicht", g, "warn"); return false
	_aufraeumen(); m._zone_aus(); m._marken_weg(); _p = Game.player; _k = k; _punkte = 0; _schritte = call("_kap%d" % k); _i = -1; m.leonie.stumm = true
	_hud = {id = "kap%d" % k, titel = KAP[k].name, hinweis = "", text = KAP[k].text, typ = "geschichte", farbe = FARBE, symbol = "stern", quelle = "missionen", zeit_rest = -1.0, ziel = Vector2.INF, ziel_name = "", schritte = _schritte.size(), schritt = 0}
	m.current = _hud; Events.mission_started.emit(_hud); m.anzeige.ansage(KAP[k].name, "Kapitel %d" % (k + 1)); _weiter(); return true
func abbruch() -> void: var h := _hud; _aufraeumen(); m.current = {}; h.titel_ende = "Pause"; h.text_ende = "Die Geschichte wartet am Stern auf dich."; Events.mission_ended.emit(h, false)
func _weiter() -> void:
	_i += 1; _t = 0.0; _gesagt = 0; _sag_t = .25; _merk.erase("basis"); if is_instance_valid(_marke): _marke.queue_free(); _marke = null
	if _i >= _schritte.size(): _fertig(); return
	var s: Dictionary = _schritte[_i]; leonie_frei = s.get("frei", false); _hud.schritt = _i; _hud.hinweis = s.get("h", ""); _ziel = Vector2.INF; _hud.erase("strecke"); _hud.erase("rest_m"); _hud.ziel = Vector2.INF; _hud.ziel_name = ""
	if s.has("ziel"):
		var h := Strecke.halt(s.ziel, 60.0); _ziel = s.ziel if s.get("genau", false) else h.get("ort", s.ziel); _hud.ziel = _ziel; _hud.ziel_name = s.get("name", ""); _marke = Marker.make(s.get("symbol", "stern"), FARBE, s.get("name", "")); _marke.radius = minf(float(s.get("r", 7.0)), 7.0) * .8; add_child(_marke); _marke.global_position = Vector3(_ziel.x, Strecke.hoehe(_ziel), _ziel.y); _weg_t = 0.0
	if s.has("tu"): (s.tu as Callable).call()
	Events.mission_updated.emit(_hud)
func _fertig() -> void:
	var k := _k; var h := _hud; _aufraeumen(); m.fach("geschichte").kap = k + 1; m.current = {}; h.titel_ende = "Kapitel geschafft"; h.text_ende = KAP[k].name; Events.mission_ended.emit(h, true); m.klang("ui_level"); m._pause = 3.0
	m.zahle(KAP[k].lohn, "Kapitel: " + str(KAP[k].name)); m.anzeige.ergebnis({ok = true, titel = KAP[k].name, text = "Kapitel %d von %d" % [k + 1, KAP.size()], medaille = 0, geld = KAP[k].lohn, rekord = false, best = null, neu = str(["Zeitrennen, Blitzerfoto", "", "Wheelies, Stunts, Panorama", "", "Fluchten, erstes Rennen", "", "Unterschlupf", "Alles"][k])}); Game.save()
	if k in [0, 1]: _merk.naechstes = 5.0

func takt(dt: float, p: Node3D) -> void:
	_p = p
	if _k < 0:
		if _merk.has("naechstes"): _merk.naechstes -= dt; if _merk.naechstes <= 0.0: _merk.erase("naechstes"); if m.current.is_empty(): beginne(m.kapitel())
		_tipp -= dt
		if _tipp <= 0.0: _tipp = 4.0; if m.kapitel() == 5 and m.current.is_empty() and m._beschaeftigt() == "" and _spaet_reif() and absf(float(p.st.speed)) < 14.0: beginne(5)
		return
	var s: Dictionary = _schritte[_i]; _t += dt; _sag_t -= dt; _hud_t -= dt; var hier := Vector2(p.global_position.x, p.global_position.z); var reden: Array = s.get("sag", [])
	if _gesagt < reden.size():
		if _sag_t <= 0.0: var x: Array = reden[_gesagt]; var dauer := 1.8 + str(x[1]).length() * .052; Events.say.emit(x[0], x[1], dauer); _gesagt += 1; _sag_t = dauer + .15
	var gut := false; var da: bool = _ziel != Vector2.INF and hier.distance_to(_ziel) < float(s.get("r", 7.0)) and (not s.get("halt", true) or absf(float(p.st.speed)) < 1.6)
	if s.has("bis"): gut = bool((s.bis as Callable).call()) and (_ziel == Vector2.INF or da)
	elif _ziel != Vector2.INF: gut = da
	else: gut = _gesagt >= reden.size() and _sag_t <= .3
	if s.has("max") and _t > float(s.max) and _gesagt >= reden.size(): gut = true
	if gut and _t > float(s.get("min", .6)): m.klang("ui_info"); _weiter(); return
	if _hud_t <= 0.0:
		_hud_t = .15
		if s.has("live"): _hud.hinweis = (s.live as Callable).call()
		if _ziel != Vector2.INF: _hud.rest_m = hier.distance_to(_ziel); _weg_t -= .15; if _weg_t <= 0.0 and _hud.rest_m > 30.0: _weg_t = 3.0; _hud.strecke = Strecke.route(hier, _ziel).pts
		m.current = _hud; Events.mission_updated.emit(_hud)

# ------------------------------------------------------------------ Kapitel
func _st() -> RefCounted: return _p.st
func _t_(a: String) -> String: return m.taste(a)
func _weit(meter: float) -> bool:
	var q := Vector2(_p.global_position.x, _p.global_position.z); if not _merk.has("basis"): _merk.basis = q; _merk.w = 0.0
	_merk.w += q.distance_to(_merk.basis); _merk.basis = q; return _merk.w > meter
func _kap0() -> Array: return [
	{h = "%s gedrückt halten: Gas" % _t_("gas"), sag = [["Leonie", "Sie läuft! Ich hör sie bis hierher. Fahr mal eine Runde, ich steh am Brunnen."]], bis = func() -> bool: return _weit(25.0), max = 60.0},
	{h = "Lenken mit %s und %s" % [_t_("links"), _t_("rechts")], bis = func() -> bool: return _weit(60.0) and _merk.get("l", 0.0) >= 0.0, max = 60.0},
	{h = "Bremsen mit %s, bis du stehst" % _t_("bremse"), bis = func() -> bool:
		if absf(float(_st().speed)) > 5.0: _merk.schnell = true
		return _merk.get("schnell", false) and absf(float(_st().speed)) < .8, max = 60.0},
	{h = "%s drücken: andere Kamera. Es gibt auch die Sicht vom Lenker" % _t_("kamera"), tu = func() -> void: _merk.kam = _kam(), bis = func() -> bool: return _kam() != _merk.get("kam", _kam()) or Input.is_action_just_pressed("kamera"), max = 25.0},
	{h = "%s drücken: Automatik oder selbst schalten" % _t_("schaltmodus"), tu = func() -> void: _merk.auto = bool(Game.settings.get("auto_shift", true)), bis = func() -> bool: return bool(Game.settings.get("auto_shift", true)) != _merk.get("auto", true) or Input.is_action_just_pressed("schaltmodus"), max = 25.0},
	{h = "", live = func() -> String: return "Du schaltest selbst: %s hoch, %s runter" % [_t_("hoch"), _t_("runter")] if not bool(Game.settings.get("auto_shift", true)) else "Automatik an. Das Moped schaltet für dich", sag = [["Leonie", "Automatik ist zum Cruisen. Selbst schalten ist zum Angeben."]], min = 5.0, bis = func() -> bool: return _weit(80.0), max = 40.0},
]
func _kam() -> String: var r: Node = Game.camera.get_parent() if is_instance_valid(Game.camera) else null; return str(r.get("mode")) if r else ""          ## die Ansicht steht am Kamera-Gestell (camera_rig.gd), nicht an der Kamera
func _kap1() -> Array: return [
	{h = "Such dir ein gerades Stück und roll langsam", sag = [["Leonie", "So. Jetzt kommt der gute Teil. Der mit dem Vorderrad in der Luft."]], bis = func() -> bool: return absf(float(_st().speed)) > 2.0, max = 30.0},
	{h = "%s halten und dabei %s: Der Motor dreht hoch" % [_t_("kupplung"), _t_("gas")], bis = func() -> bool: return float(_st().clutch) > .7 and float(_st().throttle) > .6 and float(_st().rpm) > float(_st().rpm_max) * .55, max = 60.0},
	{h = "Jetzt %s LOSLASSEN, Gas bleibt stehen, %s zum Zurücklehnen" % [_t_("kupplung"), _t_("gewicht_hinten")], bis = func() -> bool: return bool(_st().wheelie), max = 90.0},
	{h = "Oben bleiben: Gas dosieren. Zu steil? Kurz %s antippen" % _t_("bremse"), sag = [["Leonie", "DA! Vorderrad oben! Hast du das gesehen? ICH hab das gesehen!"]], bis = func() -> bool: return _merk.get("wh", 0) >= 2 or _zaehl_wheelie() >= 2, max = 75.0},
]
func _zaehl_wheelie() -> int:
	var w: bool = _st().wheelie; if w and not _merk.get("wh_an", false): _merk.wh = int(_merk.get("wh", 0)) + 1
	_merk.wh_an = w; return _merk.get("wh", 0)
func _kap2() -> Array: return [
	{h = "Hol Leonie am Marktplatz ab", tu = func() -> void: if not m.leonie.dabei: m.leonie.warte_bei(Vector2(9, 972.5)), ziel = Vector2(12, 972), name = "Leonie", symbol = "person", r = 11.0, bis = func() -> bool: return true},
	{h = "", live = _leonie_nah, frei = true, tu = _leonie_marke, r = 99999.0, halt = false, sag = [["Leonie", "Da bist du ja! Ich hab Hunger. Du hast ein Moped. Merkst du was?"]], bis = func() -> bool: return m.leonie.dabei},
	{h = "Fahr mit Leonie zum McDonald's", sag = [["Leonie", "Immer die Mönsheimer hoch, kurz vor der Autobahn rechts. Man riecht es."], ["Leonie", "Fahr ruhig ein bisschen wild. Mit mir hinten drauf gibt's für jeden Trick mehr."]], tu = func() -> void: _spaeter_reden(9.0), ziel = Vector2(478, -1175), name = "McDonald's", symbol = "burger", r = 24.0},
	{h = "Pommes-Pause", sag = [["Leonie", "Zwanzig Nuggets, zwei Leute. Mathe kann so schön sein."], ["Leonie", "Du, dein Moped hat aber kein gültiges Schild, oder? Wir sollten mal am Rathaus vorbei."], ["Leonie", "Oder eben nicht. Deine Entscheidung. Ich hab nichts gesagt."]]},
]
## Leonie steigt erst auf, wenn du dicht neben ihr stehst: Marke genau bei ihr und sagen, wenn du noch zu weit weg bist
func _leonie_nah() -> String: return "%s: Leonie mitnehmen" % _t_("interagieren") if Vector2(_p.global_position.x, _p.global_position.z).distance_to(m.leonie.ort) < m.leonie.NAH else "Fahr dicht an Leonie ran und halt an"
func _leonie_marke() -> void:
	if m.leonie.dabei: return
	_ziel = m.leonie.ort; _hud.ziel = _ziel; _hud.ziel_name = "Leonie"; _marke = Marker.make("person", FARBE, "Leonie"); _marke.radius = 3.2; add_child(_marke); _marke.global_position = Vector3(_ziel.x, Strecke.hoehe(_ziel), _ziel.y); _weg_t = 0.0
func _spaeter_reden(s: float) -> void: await get_tree().create_timer(s).timeout; if _k == 2: m.leonie.stumm = false
func _kap3() -> Array: return [
	{h = "Fahr zum Rathaus", ziel = Vector2(-91, 817), name = "Rathaus", symbol = "stern", r = 9.0},
	{h = "Entscheide dich", tu = _papier, bis = func() -> bool: return _wahl != "", max = 90.0},
	{h = "", live = func() -> String: return "Angemeldet: mehr Lohn, Ruhe vor der Streife" if _wahl == "legal" else "Ohne Schild: weniger Lohn, dafür zahlen Stunts mehr", sag = [["Leonie", "Egal wie: Du kannst es jederzeit ändern. Am Rathaus, oder bei Leuten, die nicht so genau hinschauen."]]},
]
func _papier() -> void:
	var Zu: GDScript = load("res://scripts/law/zulassung.gd") if ResourceLoader.exists("res://scripts/law/zulassung.gd") else null; var id := str(Game.state.get("current", "s51")); var u: Node = m.ui()
	if Zu == null or u == null or not u.has_method("frage"): _wahl = "egal"; return
	if Zu.status(id).get("legal", false): _wahl = "legal"; Events.say.emit("Bürgerbüro", "Ihr Moped ist schon angemeldet. Der Nächste bitte!", 3.5); return
	var preis := int(Zu.kosten(id, "versicherung", "rathaus")); var tu_legal := func() -> void:
		if Zu.anmelden(id, "versicherung", "rathaus"): _wahl = "legal"; Events.say.emit("Bürgerbüro", "Hier ist Ihr Schild. Bitte gerade anschrauben. Gerade!", 4.0)
		else: _wahl = "spaeter"; Events.toast.emit("Hat nicht geklappt", str(Zu.get("letzter_text")), "warn")
	u.frage("Moped anmelden?", "Mit Versicherungskennzeichen bekommst du bei Aufträgen mehr Lohn, und die Streife lässt dich meistens in Ruhe.\n\nOhne Schild gibt es für Stunts mehr Geld. Aber wenn sie dich anhalten, wird es teuer.", [["Anmelden (%s)" % ("gratis" if preis == 0 else "%d €" % preis), "haupt", tu_legal], ["Ohne Schild fahren", "normal", func() -> void: _wahl = "illegal"; Events.say.emit("Leonie", "Rebellisch. Wenn einer fragt: Das Schild ist in der Wäsche.", 3.6)]])
func _kap4() -> Array: return [
	{h = "Fahr zum Edeka", sag = [["Feuerwehr", "Hallo? Hier ist die Feuerwehr. Nein, es brennt nicht. Es ist schlimmer: Die Getränke sind leer!"]], ziel = Vector2(-206, 428), name = "Edeka", symbol = "kiste", r = 9.0},
	{h = "Kisten werden aufgeladen", min = 3.0, tu = func() -> void: _merk.kisten = 3; m.klang("ui_info"), sag = [["Edeka", "Drei Kisten Apfelschorle. Bitte nicht schütteln. Ich weiß, wer ihr seid."]]},
	{h = "Bring die Kisten zur Feuerwehr. Jeder Sturz kostet eine", live = func() -> String: return "Zur Feuerwehr! Noch %d von 3 Kisten heil" % int(_merk.get("kisten", 3)), ziel = Vector2(632, 807), name = "Feuerwehr", symbol = "flagge", r = 12.0},
	{h = "", tu = func() -> void: var n: int = _merk.get("kisten", 3); m.zahle(n * 20, "Getränke für die Feuerwehr"); Events.say.emit("Feuerwehr", ["", "Eine Kiste. Na ja. Wir trinken langsam.", "Zwei Kisten! Die dritte war wohl durstig.", "Alle drei heil! Du bist ein Held. Willst du ein Steak?"][n], 4.0), min = 4.5, bis = func() -> bool: return true},
]
func _kap5() -> Array: return [
	{h = "Leonie ruft an", sag = [["Leonie", "Sag mal, klappert dein Moped eigentlich schon immer so?" if _kaputt() else "Du hast ja richtig Geld verdient! Zeit, dass ich dir was verrate."], ["Leonie", "Hinter dem McDonald's gibt's einen Schuppen. Nachts brennt da Licht. Die nennen sich die Spätschicht."], ["Leonie", "Die reparieren alles. Und die stellen keine Fragen. Hup zweimal kurz vor dem Tor."]], tu = func() -> void: var s := _spaet(); if s: s.set("tipp_selbst", false)},
	{h = "Fahr hinter den McDonald's", tu = func() -> void: var s := _spaet(); if s and s.has_method("entdecken"): s.entdecken(), ziel = Vector2(518, -1219), genau = true, name = "Spätschicht", symbol = "schluessel", r = 15.0},
	{h = "%s: zweimal kurz hupen" % _t_("hupe"), bis = func() -> bool:
		var h: bool = _st().horn; if h and not _merk.get("h", false): _merk.n = int(_merk.get("n", 0)) + 1
		_merk.h = h; return int(_merk.get("n", 0)) >= 2, max = 25.0},
	{h = "Merk dir den Ort. Hier werden kaputte Teile wieder ganz", sag = [["Spätschicht", "Zweimal kurz. Du kennst also jemanden. Komm rein, aber tritt nicht ins Öl."]], tu = func() -> void: var s := _spaet(); if s and s.has_method("gib") and s.get("DANK") is Dictionary: s.gib(s.get("DANK").keys()[0], 2, "Leonie schickt dich")},
]
func _kap6() -> Array: return [
	{h = "Fahr zum Marktplatz", ziel = Vector2(15, 975), name = "Marktplatz", symbol = "flagge", r = 14.0},
	{h = "", sag = [["Bremsen-Benno", "Na, Rasenmäher-Gang? Eine Runde um die Kirche? Zwei? Oder habt ihr Angst um die Blumenkübel?"], ["Leonie", "Oh, das hat er jetzt nicht gesagt. Doch. Hat er."], ["Leonie", "Schau: Durch die Lichttore musst du durch. In der Reihenfolge. Und fahr nicht vor dem LOS los."]]},
	{h = "Fahr zur Stadtkirche, warm werden", ziel = Vector2(-52, 905), name = "Stadtkirche", symbol = "flagge", r = 14.0, halt = false},
	{h = "Das Rennen „Rund um die Kirche“ ist jetzt offen", min = 4.0, sag = [["Bremsen-Benno", "Ich steh dann an der Startlinie. Achte auf die Flagge am Altstadtring."]]},
]
func _kap7() -> Array: return [
	{h = "Fahr zur Feuerwehr", sag = [["Leonie", "Die ganze Feuerwehr steht draußen. Die wollen sehen, ob die Geschichten über dich stimmen."]], ziel = Vector2(632, 807), name = "Feuerwehr", symbol = "stern", r = 13.0},
	{h = "", sag = [["Feuerwehr", "Also du bist das. Dann zeig mal. 1500 Punkte, sonst gibst du die nächste Runde Apfelschorle aus."]], tu = func() -> void: _punkte = 0},
	{h = "", live = func() -> String: return "Zeig, was du kannst: %d von 1500 Punkten" % _punkte, bis = func() -> bool: return _punkte >= 1500},
	{h = "Applaus!", min = 6.0, tu = func() -> void: m.leonie.sag("sieg", {}, true), sag = [["Feuerwehr", "Tatütata! Das war besser als jede Übung! Du gehörst jetzt zur Stadt wie der Brunnen."], ["Leonie", "Mein Moped-Mensch. Ich hab immer gewusst, dass du nicht ganz dicht bist. Danke für die Fahrt!"]]},
]
