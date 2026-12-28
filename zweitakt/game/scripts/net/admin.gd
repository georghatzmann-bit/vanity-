extends Node
## ADMIN: Rechte, Befehle und die Show "Admin Abuse". Gruppe "admin", von main.gd angelegt. Die Befehle stehen in net/admin_liste.gd, das Schloss in net/admin_schloss.gd.
## WER DARF: Nur wer den Admin-Code eingegeben hat, egal ob Gastgeber, Gast oder allein. Ein normaler Gastgeber darf nichts. Als Gast unterschreibt der Admin eine Zufallsaufgabe des Gastgebers, der prueft sie mit dem oeffentlichen Schluessel.
##   Der Code selbst geht nie uebers Netz. Der Admin kann Mitspielern fuer diese Runde Rechte leihen. Die duerfen alles, nur keine Rechte vergeben.
## WER FUEHRT: Der Gastgeber prueft jeden Befehl und schickt ihn an alle. Jeder Rechner zaehlt die Dauer selbst mit. Allein ist es derselbe Weg, nur ohne Netz.
##   freigeschaltet() · freischalten(code) -> "" oder Grund · vergessen() · darf() · befehl(id, ziel, wert, sek) -> "" oder Grund · stopp(id) · laeuft() · admins() · gib(nr, an) · spieler() · show_an(minuten, vorlauf_s, liste) · show_aus() · show_stand()
##   meint_mich(d) · hindernis() -> warum gerade nichts mit meinem Koerper geschehen soll, "" = nichts · stelle_neben(ort, i) -> [Vector3, Drehung] oder [] · wann(id, wert) -> Sekunden, bis es wieder geht
##   signal geaendert() · befehl_da(id, d) · abgelehnt(id, grund)          d = {id, ziel, wert, sek, von (0 = Show), same, ort, bei, nach}
## WIRKUNG: fx/admin_spieler.gd und fx/admin_show.gd mit an(id, d) · aus(id, ziel) · alles_aus() und, wenn vorhanden, vorladen(): einmal, sobald es losgehen kann.
## NETZ (Nachricht "admin"): Gast -> Gastgeber a = will | unter {s} | tu {id, z, w, s} | stopp {id} | show {m, v, l} | show_aus.   Gastgeber -> Gast a = frag {c, r} | wirk {...} | aus {id} | stand {ad, l, sh} | nein {id, g}
## NACHZUEGLER UND WECHSEL: "stand" sagt alles, was laeuft. Wer neu ist oder kurz weg war, holt es mit der Restzeit nach. Wird ein Gast Gastgeber, macht er mit seinem eigenen Stand weiter; der Admin muss neu unterschreiben, geliehene Rechte bleiben.
signal geaendert()
signal befehl_da(id: String, d: Dictionary)
signal abgelehnt(id: String, grund: String)
const Paket := preload("res://scripts/net/paket.gd")
const Liste := preload("res://scripts/net/admin_liste.gd")
const Schloss := preload("res://scripts/net/admin_schloss.gd")
const Code := preload("res://scripts/net/code.gd")
const Raeume := preload("res://scripts/shop/raeume.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const WIRKUNG := {spieler = "res://scripts/fx/admin_spieler.gd", show = "res://scripts/fx/admin_show.gd"}
const JE_S := 8                              ## so viele Befehle je Sekunde und Person
const VIELE := 26                            ## so viele Sachen duerfen gleichzeitig laufen (muss in eine Nachricht passen)
const NEIN := "Das darf nur der Admin."
const SHOW_SEK := {wetter = 70.0, zeit = 70.0, geld_mal = 90.0}          ## in der Show wechselt es schneller
const FINALE := [["feuerwerk", null, 58.0], ["geldregen", "mittel", 44.0], ["paket", "selten", 27.0], ["feuerwerk", null, 12.0]]          ## die letzte Minute: was, Wert, Restzeit
const NACH := 6.0                            ## so lange steht nach der Show noch "vorbei" da
static var datei := "res://data/admin.json"          ## Pruefstaende stellen beides um, bevor es losgeht
static var merk := "user://admin.dat"
var net: Node
var knoten := {}                             ## "spieler" / "show" -> Wirkungs-Knoten
var _schloss := {}; var _key: CryptoKey; var _rechte := {}          ## nr -> true = mit Code, false = geliehen
var _an: Array[Dictionary] = []              ## was laeuft: {id, ziel, wert, rest, von, same, ort, bei, los = schon an den Knoten gegeben}
var _show := {}                              ## {phase, rest, minuten, liste, n, was, wert, ziel, zuletzt, seit, fin}
var _aufgabe := {}; var _takt := {}; var _nein_t := {}; var _fehl := {}; var _nach := {}; var _zuletzt := {}; var _dran := {}; var _suche := 0.0; var _lage := []; var _bereit_t := 0.0; var _will_t := -1.0; var _gefragt := false; var _geladen := false; var _w := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group("admin"); _w.randomize(); _schloss = Schloss.lies(datei)
	for k: String in WIRKUNG:
		if not ResourceLoader.exists(WIRKUNG[k]): continue
		var s: Variant = load(WIRKUNG[k]); if not s is GDScript or not s.can_instantiate(): push_warning("Admin: %s geht nicht" % WIRKUNG[k]); continue
		var n: Node = s.new(); n.name = "Wirkung_" + k; if "admin" in n: n.admin = self
		add_child(n); knoten[k] = n
	if not _schloss.is_empty(): var g := Schloss.oeffne_k(_schloss, Schloss.gemerkt(merk, _schloss)); if not g.is_empty(): _key = g.key; _meine_rechte()
func _exit_tree() -> void: _knoten_aus()

# ------------------------------------------------------------------ Lage
func online() -> bool: return is_instance_valid(net) and bool(net.online) and net.players.size() > 0
func fuehrt() -> bool: return not online() or bool(net.gastgeber)
func ich() -> int: return int(net.ich) if online() else 1
func meint_mich(d: Dictionary) -> bool: return int(d.get("ziel", 0)) == 0 or int(d.ziel) == ich()
func _wechselt() -> bool: return online() and is_instance_valid(net.umzug) and bool(net.umzug.laeuft)
func _da() -> bool: return not Game.in_menu and is_instance_valid(Game.player) and Game.player.is_inside_tree()
func ort_von(nr: int) -> Vector3:
	if online(): return net.ort_von(nr) if net.players.has(nr) else Vector3.INF
	var p: Node3D = Game.ich() if is_instance_valid(Game.player) else null; return p.global_position if is_instance_valid(p) and p.is_inside_tree() else Vector3.INF
func spieler() -> Array:
	if not online(): return [{nr = 1, name = Paket.name_(Game.settings.get("name", "")), ich = true, admin = _rechte.has(1)}]
	var l: Array = net.players.keys(); l.sort(); return l.map(func(nr: int) -> Dictionary: return {nr = nr, name = str(net.players[nr].name), ich = nr == net.ich, admin = _rechte.has(nr)})
func _name(nr: int) -> String: return str(net.players[nr].name) if online() and net.players.has(nr) else "Er"

func _process(dt: float) -> void:
	if not is_instance_valid(net):
		_suche -= dt
		if _suche <= 0.0:
			_suche = 1.0; net = get_tree().get_first_node_in_group("net"); if net and not "arten" in net: net = null
			if net: _anmelden()
	var l := [online(), fuehrt(), ich(), net.wirt if online() else 0, _wechselt()]; if l != _lage: var alt := _lage; _lage = l; _neue_lage(alt)
	if _will_t >= 0.0: _will_t -= dt; if _will_t < 0.0: _will()
	if online() and fuehrt():
		for nr: int in _nach.keys(): _nach[nr] -= dt; if _nach[nr] <= 0.0: _nach.erase(nr); if net._pid.has(nr): net._an(net._pid[nr], _stand())
	if _da():
		_bereit_t += dt
		if _bereit_t > 2.0: _nachholen()
	elif _bereit_t > 0.0:
		_bereit_t = 0.0; _knoten_aus(); for e in _an: e.los = false
		if not online(): _raeum()
	_uhr(dt); _show_uhr(dt)
func _anmelden() -> void:
	net.arten["admin"] = _vom_netz; for q: String in ["player_joined", "wieder"]: net.connect(q, func(nr: int) -> void: _nach[nr] = 1.0)
	net.connect("player_left", _gegangen)
func _gegangen(nr: int) -> void:
	for d: Dictionary in [_aufgabe, _takt, _nein_t, _fehl, _nach, _dran]: d.erase(nr)
	if fuehrt(): for e in _an.duplicate(): if e.ziel == nr: _ende(e)
	if _rechte.erase(nr) or fuehrt(): _gemeldet()
## Runde auf, zu, gewechselt: alt und neu als [online, fuehrt, ich, Gastgeber, sucht gerade]
func _neue_lage(alt: Array) -> void:
	if alt.size() == 5 and (alt[0] != _lage[0] or alt[2] != _lage[2]): _raeum(); _rechte.clear()          # andere Runde: alles vorbei, geliehene Rechte auch
	if _lage[4]: geaendert.emit(); return
	if fuehrt():
		if alt.size() == 5 and alt[0] and not alt[1]: for nr: int in _rechte.keys(): if _rechte[nr]: _rechte.erase(nr)          # ich fuehre jetzt: wer den Code hat, beweist es mir neu
		_aufgabe.clear(); _will_t = -1.0; _meine_rechte(); _gemeldet()
	else: _will_t = .4 if _key else -1.0
	geaendert.emit()
func _raeum() -> void:
	_knoten_aus(); var war := _an.size() + _show.size(); _an.clear(); _show = {}; if war: geaendert.emit()
func _knoten_aus() -> void: for k: String in knoten: if is_instance_valid(knoten[k]): knoten[k].alles_aus()
## Die Knoten holen Bilder und Klaenge jetzt, nicht mitten in der Fahrt
func _vorladen() -> void:
	if _geladen: return
	_geladen = true; for k: String in knoten: if knoten[k].has_method("vorladen"): knoten[k].vorladen()

# ------------------------------------------------------------------ Code und Rechte
func moeglich() -> bool: return not _schloss.is_empty()
func freigeschaltet() -> bool: return _key != null
func freischalten(code: String) -> String:
	if not moeglich(): return "In dieser Version gibt es noch keinen Admin-Code."
	if Schloss.sauber(code) == "": return "Gib deinen Code ein."
	var g := Schloss.oeffne(_schloss, code); if g.is_empty(): return "Der Code stimmt nicht."
	_key = g.key; Schloss.merke(merk, _schloss, g.k); _meine_rechte(); if not fuehrt(): _will_t = 0.0
	geaendert.emit(); return ""
func vergessen() -> void:
	_key = null; if FileAccess.file_exists(merk): DirAccess.remove_absolute(ProjectSettings.globalize_path(merk))
	if fuehrt(): _rechte.erase(ich()); _gemeldet()
	elif online(): net._an(1, {t = "admin", a = "ab"})
	geaendert.emit()
func darf() -> bool: return _rechte.has(ich()) and not _wechselt()
func bin_echt() -> bool: return _rechte.get(ich(), false)
func admins() -> Array: var l := _rechte.keys(); l.sort(); return l
func gib(nr: int, an: bool) -> String: return befehl("admin_an" if an else "admin_aus", nr)
## Wer fuehrt, unterschreibt fuer sich selbst: derselbe Beweis wie uebers Netz
func _meine_rechte() -> void:
	if _key == null or not fuehrt(): return
	var c := Crypto.new().generate_random_bytes(32).hex_encode(); if Schloss.echt(_schloss, c, "hier", ich(), Schloss.unterschrift(_key, c, "hier", ich())): _rechte[ich()] = true; _vorladen()
func _will() -> void: if _key and online() and not fuehrt(): _gefragt = true; net._an(1, {t = "admin", a = "will"})

# ------------------------------------------------------------------ Befehle
func befehl(id: String, ziel := 0, wert: Variant = null, sek := -1.0) -> String:
	if _wechselt(): return "Kurz keine Verbindung. Gleich noch einmal."
	if not darf(): return NEIN
	var d := _pruefe(id, ziel, wert, sek, ich()); if d.has("grund"): return d.grund
	if not _takt_ok(ich()): return "Langsam, eins nach dem anderen."
	if fuehrt(): _tu(d)
	else: net._an(1, {t = "admin", a = "tu", id = id, z = d.ziel, w = d.wert, s = d.sek})
	return ""
func stopp(id := "") -> String:
	if not darf(): return NEIN
	if fuehrt(): _stopp(id)
	else: net._an(1, {t = "admin", a = "stopp", id = id})
	return ""
func laeuft() -> Array[Dictionary]: var l: Array[Dictionary] = []; l.assign(_an.map(func(e: Dictionary) -> Dictionary: return {id = e.id, ziel = e.ziel, rest = e.rest, wert = e.wert})); return l
func gibt(id: String) -> bool: return Liste.hat(id) and (Liste.BEFEHLE[id].knoten == "kern" or knoten.has(Liste.BEFEHLE[id].knoten))
func wann(id: String, wert: Variant) -> float:
	var p: Dictionary = Liste.BEFEHLE[id].get("pause", {}) if Liste.hat(id) else {}; return maxf(0.0, float(p[wert]) - (Time.get_ticks_msec() - int(_zuletzt.get("%s %s" % [id, wert], -999999))) * .001) if p.has(wert) else 0.0
func _takt_ok(nr: int) -> bool:
	var t := Time.get_ticks_msec(); var l: Array = _takt.get_or_add(nr, []); while l.size() and t - int(l[0]) >= 1000: l.pop_front()
	if l.size() >= JE_S: return false
	l.append(t); return true
## Dieselbe Pruefung beim Absender (fuer eine schnelle Antwort) und beim Gastgeber (die zaehlt)
func _pruefe(id: String, ziel: int, wert: Variant, sek: float, von: int) -> Dictionary:
	if not gibt(id): return {grund = "Das gibt es nicht."}
	var b: Dictionary = Liste.BEFEHLE[id]; var da := spieler().map(func(q: Dictionary) -> int: return q.nr)
	if ziel < 0 or ziel > 99: return {grund = "Den Spieler gibt es nicht."}
	if b.art == "alle" and ziel != 0: return {grund = "Das geht nur für alle."}
	if b.art == "einer" and ziel == 0: return {grund = "Wähl erst einen Spieler."}
	if ziel != 0 and not ziel in da: return {grund = "Der ist nicht mehr dabei."}
	if ziel != 0 and online() and bool(net.players[ziel].get("fehlt", false)) and not id in ["admin_aus", "kick"]: return {grund = "Er hat gerade keine Verbindung."}
	if b.get("echt", false) and not _rechte.get(von, false): return {grund = "Rechte vergibt nur der Admin mit Code."}
	if b.has("text_frei"):
		wert = Paket._rein(wert, int(b.text_frei)) if wert is String else ""; if wert == "": return {grund = "Schreib erst etwas."}
	elif (b.werte as Array).size():
		if wert == null: wert = b.werte[0][0]
		wert = Liste.wert(id, wert); if wert == null: return {grund = "Den Wert gibt es nicht."}
	elif wert != null: return {grund = "Den Wert gibt es nicht."}
	if wann(id, wert) > 0.0: return {grund = "Das geht erst wieder in %d Sekunden." % ceili(wann(id, wert))}
	if not is_finite(sek): sek = -1.0
	sek = float(b.sek) if sek < 0.0 or float(b.sek) == 0.0 else clampf(sek, 1.0, 600.0)
	if id == "countdown": sek = float(wert) + 2.0                    # der Wert ist hier die Dauer
	if id == "enthuellung": sek = float(b.sek)
	match id:
		"hin": if ziel == von: return {grund = "Da bist du schon."}
		"kick":
			if ziel == von: return {grund = "Dich selbst kannst du nicht rauswerfen."}
			if not online() or ziel == int(net.wirt): return {grund = "Den Gastgeber kann man nicht rauswerfen."}
			if _rechte.get(ziel, false): return {grund = "Der Admin bleibt da."}
		"admin_an": if _rechte.has(ziel): return {grund = "Er ist schon Admin."}
		"admin_aus":
			if not _rechte.has(ziel): return {grund = "Er ist kein Admin."}
			if _rechte[ziel]: return {grund = "Er hat den Code, das bleibt."}
	return {id = id, ziel = ziel, wert = wert, sek = sek, von = von}
## Nur beim Gastgeber: an alle schicken und selbst ausfuehren
func _tu(d: Dictionary) -> void:
	d.same = _w.randi() & 0x7fffffff; d.bei = ort_von(d.von if d.von else ich()); d.ort = ort_von(d.ziel) if d.ziel else d.bei; d.nach = false
	if online(): net.an_alle({t = "admin", a = "wirk", id = d.id, z = d.ziel, w = d.wert, s = d.sek, v = d.von, sa = d.same, o = _zu(d.ort), b = _zu(d.bei)})
	match d.id:
		"admin_an": _rechte[d.ziel] = false
		"admin_aus": _rechte.erase(d.ziel)
	_wirke(d); if d.id in ["admin_an", "admin_aus"]: _gemeldet()
	if d.id == "kick" and net._pid.has(d.ziel): net._raus(net._pid[d.ziel], "Der Admin hat dich aus der Runde genommen.")
func _stopp(id: String) -> void:
	if online(): net.an_alle({t = "admin", a = "aus", id = id})
	_aus_hier(id); if id == "" and not _show.is_empty(): _show_zu(); _gemeldet()
func _aus_hier(id: String) -> void: for e in _an.duplicate(): if id == "" or e.id == id: _ende(e)

# ------------------------------------------------------------------ Wirkung, auf jedem Rechner
func _wirke(d: Dictionary) -> void:
	_vorladen(); var b: Dictionary = Liste.BEFEHLE[d.id]; if b.has("pause"): _zuletzt["%s %s" % [d.id, d.wert]] = Time.get_ticks_msec()
	if b.knoten == "kern":
		if d.id == "hin" and d.von == ich(): _hin(d)
	elif d.sek > 0.0:
		for e in _an.duplicate(): if e.ziel == d.ziel and (e.id == d.id or b.has("feld") and Liste.BEFEHLE[e.id].get("feld", "") == b.feld): _ende(e)
		while _an.size() >= VIELE: _ende(_an[0])
		var e := {id = d.id, ziel = d.ziel, wert = d.wert, rest = d.sek, von = d.von, same = d.same, ort = d.ort, bei = d.bei, los = false}; _an.append(e); if _da(): e.los = true; knoten[b.knoten].an(d.id, d.duplicate())
	elif _da(): knoten[b.knoten].an(d.id, d.duplicate())
	befehl_da.emit(d.id, d); geaendert.emit()
func _ende(e: Dictionary) -> void:
	var i := _an.find(e); if i < 0: return
	_an.remove_at(i); var k: Variant = knoten.get(Liste.BEFEHLE[e.id].knoten); if e.los and is_instance_valid(k): k.aus(e.id, e.ziel)
	geaendert.emit()
func _uhr(dt: float) -> void: for e in _an.duplicate(): e.rest -= dt; if e.rest <= 0.0: _ende(e)
## Ich bin gerade erst in der Welt oder war kurz weg: Was noch laeuft, beginnt hier mit der Restzeit
func _nachholen() -> void:
	for e in _an.duplicate(): if not e.los and e.rest > .5 and _an.has(e): e.los = true; knoten[Liste.BEFEHLE[e.id].knoten].an(e.id, {id = e.id, ziel = e.ziel, wert = e.wert, sek = e.rest, von = e.von, same = e.same, ort = e.ort, bei = e.bei, nach = true})

# ------------------------------------------------------------------ Netz
static func _zu(o: Vector3) -> Variant: return [snappedf(o.x, .01), snappedf(o.y, .01), snappedf(o.z, .01)] if o.is_finite() else null
static func _auf(x: Variant) -> Vector3:
	if not x is Array or x.size() != 3: return Vector3.INF
	for i in 3: if not (x[i] is float or x[i] is int) or not is_finite(float(x[i])) or absf(float(x[i])) > 6000.0: return Vector3.INF
	return Vector3(x[0], x[1], x[2])
func _gemeldet() -> void:
	if online() and fuehrt() and not _wechselt(): net.an_alle(_stand())
	geaendert.emit()
func _stand() -> Dictionary:
	var ec := _rechte.keys().filter(func(n: int) -> bool: return _rechte[n]); var d := {t = "admin", a = "stand", ad = _rechte.keys(), ec = ec, l = _an.map(func(e: Dictionary) -> Array: return [e.id, e.ziel, snappedf(e.rest, .1), e.wert, e.von, e.same, _zu(e.ort), _zu(e.bei)]), sh = {}}
	if not _show.is_empty(): d.sh = {p = _show.phase, r = snappedf(_show.rest, .1), m = _show.minuten, n = snappedf(_show.n, .1), w = _show.was, wv = _show.wert, z = _show.ziel, l = _show.liste, lz = _show.zuletzt, k = _show.seit, f = _show.fin}
	while d.l.size() and Paket.text(d).size() > Paket.MAX_TEXT - 100: d.l.pop_front()
	return d
func _vom_netz(von: int, d: Dictionary) -> void:
	if not online(): return
	if fuehrt(): _vom_gast(von, d)
	else: _vom_wirt(d)
func _vom_gast(von: int, d: Dictionary) -> void:
	var a := Paket.wort(d, "a", 10); if not net._pid.has(von): return
	var t := Time.get_ticks_msec()
	match a:
		"will":
			if t - int(_aufgabe.get(von, {}).get("t", -9999)) < 800 or int(_fehl.get(von, 0)) >= 5: return
			if not moeglich(): _nein(von, "", "Hier gibt es keinen Admin."); return
			var c := Crypto.new().generate_random_bytes(32).hex_encode(); var r := str(net.my_code()); _aufgabe[von] = {t = t, c = c, r = r}; net._an(net._pid[von], {t = "admin", a = "frag", c = c, r = r})
		"unter":
			var q: Dictionary = _aufgabe.get(von, {}); if not q.has("c") or t - int(q.t) > 15000: return
			var s: Variant = d.get("s"); _aufgabe[von] = {t = q.t}          # jede Aufgabe gilt genau einmal
			if s is String and Schloss.echt(_schloss, q.c, q.r, von, s): _rechte[von] = true; _fehl.erase(von); _gemeldet()
			else: _fehl[von] = int(_fehl.get(von, 0)) + 1; _nein(von, "", "Dein Admin-Code gilt hier nicht.")
		"ab": if _rechte.erase(von): _gemeldet()
		"tu", "stopp", "show", "show_aus":
			var id := Paket.wort(d, "id", 20); if not _rechte.has(von): _nein(von, id, NEIN); return
			if not _takt_ok(von): _nein(von, id, "Langsam, eins nach dem anderen."); return
			match a:
				"tu":
					var w: Variant = d.get("w"); if not (w == null or w is String or w is float or w is int): _nein(von, id, "Den Wert gibt es nicht."); return
					var x := _pruefe(id, int(Paket.zahl(d, "z", -1.0, 99.0, -1.0)), w, Paket.zahl(d, "s", -1.0, 600.0, -1.0), von)
					if x.has("grund"): _nein(von, id, x.grund)
					else: _tu(x)
				"stopp": if id == "" or Liste.hat(id): _stopp(id)
				"show": var g := _show_los(Paket.zahl(d, "m", 0.0, 60.0, 0.0), Paket.zahl(d, "v", 0.0, 600.0, 10.0), d.get("l")); if g != "": _nein(von, "show", g)
				"show_aus": _show_zu(); _gemeldet()
func _nein(nr: int, id: String, g: String) -> void:
	var t := Time.get_ticks_msec(); if t - int(_nein_t.get(nr, -9999)) < 400: return          # wer trommelt, bekommt nicht jedes Mal eine Antwort
	_nein_t[nr] = t; net._an(net._pid[nr], {t = "admin", a = "nein", id = id, g = g})
func _vom_wirt(d: Dictionary) -> void:
	match Paket.wort(d, "a", 10):
		"frag":
			var c := Paket.wort(d, "c", 64); var r := Paket.wort(d, "r", 24); if _key == null or not _gefragt or c.length() != 64 or not c.is_valid_hex_number(): return
			_gefragt = false; var meine: String = Code.zeige(str(net.umzug.selbst)) if str(net.umzug.selbst) != "" else (str(net.my_code()) if str(net.umzug.ziel) != "" else r); if r != meine: return          # die Aufgabe gehoert zu einer anderen Runde: nicht unterschreiben. Ohne Treffpunkt (nur im selben Netz) nennt jeder die Runde nach einer anderen Adresse
			net._an(1, {t = "admin", a = "unter", s = Schloss.unterschrift(_key, c, r, ich())})
		"wirk":
			var id := Paket.wort(d, "id", 20); if not gibt(id): return
			var w: Variant = _wert_sauber(id, d.get("w")); if w == null and (Liste.BEFEHLE[id].werte.size() or Liste.BEFEHLE[id].has("text_frei")): return
			_wirke({id = id, ziel = int(Paket.zahl(d, "z", 0, net.MAX, 0)), wert = w, sek = Paket.zahl(d, "s", 0.0, 600.0, 0.0), von = int(Paket.zahl(d, "v", 0, net.MAX, 0)), same = int(Paket.zahl(d, "sa", 0, 0x7fffffff, 0)), ort = _auf(d.get("o")), bei = _auf(d.get("b")), nach = false})
		"aus": _aus_hier(Paket.wort(d, "id", 20))
		"stand": _lies_stand(d)
		"nein":
			var g := Paket.satz(d.get("g")); abgelehnt.emit(Paket.wort(d, "id", 20), g); Events.toast.emit("Admin", g, "warn")
func _wert_sauber(id: String, w: Variant) -> Variant:
	if Liste.BEFEHLE[id].has("text_frei"): var t := Paket._rein(w, int(Liste.BEFEHLE[id].text_frei)) if w is String else ""; return t if t != "" else null
	return Liste.wert(id, w)
static func _nummern(x: Variant) -> Array:
	var l := []; if x is Array: for q: Variant in x.slice(0, 16): if (q is float or q is int) and q >= 1 and q <= 16: l.append(int(q))
	return l
func _lies_stand(d: Dictionary) -> void:
	var ec := _nummern(d.get("ec")); var durfte := _rechte.has(ich()); _rechte.clear(); for nr: int in _nummern(d.get("ad")): _rechte[nr] = nr in ec
	if _rechte.has(ich()): _vorladen(); if not durfte: Events.toast.emit("Du bist Admin", "Das Admin-Panel ist jetzt offen für dich.", "ok")
	var soll := []; if d.get("l") is Array:
		for q: Variant in d.l.slice(0, VIELE):
			if not q is Array or q.size() != 8 or not q[0] is String or not gibt(q[0]) or Liste.BEFEHLE[q[0]].knoten == "kern" or range(8).any(func(i: int) -> bool: return i in [1, 2, 4, 5] and not (q[i] is float or q[i] is int)): continue
			soll.append({id = q[0], ziel = clampi(int(q[1]), 0, net.MAX), rest = clampf(float(q[2]), 0.0, 600.0), wert = _wert_sauber(q[0], q[3]), von = clampi(int(q[4]), 0, net.MAX), same = int(q[5]), ort = _auf(q[6]), bei = _auf(q[7]), los = false})
	var schl := func(e: Dictionary) -> String: return "%s %d %d" % [e.id, e.ziel, e.same]
	var neu := {}; for e: Dictionary in soll: neu[schl.call(e)] = e
	for e in _an.duplicate(): if not neu.has(schl.call(e)): _ende(e)          # gibt es dort nicht (mehr)
	for e in _an: var s: String = schl.call(e); if absf(e.rest - neu[s].rest) > 1.5: e.rest = neu[s].rest
	for e in _an: neu.erase(schl.call(e))
	for s: String in neu: if neu[s].rest > .5: _an.append(neu[s]); _vorladen()
	var sh: Variant = d.get("sh"); _show = {}
	if sh is Dictionary and Paket.wort(sh, "p", 10) in ["vorlauf", "an", "aus"]:
		_vorladen(); var was := Paket.wort(sh, "w", 20); _show = {phase = Paket.wort(sh, "p", 10), rest = Paket.zahl(sh, "r", 0.0, 3600.0, 0.0), minuten = Paket.zahl(sh, "m", 1.0, 60.0, 5.0), n = Paket.zahl(sh, "n", 0.0, 3600.0, 0.0), was = was if Liste.hat(was) else "", wert = _wert_sauber(was, sh.get("wv")) if Liste.hat(was) else null, ziel = int(Paket.zahl(sh, "z", 0, net.MAX, 0)), liste = _show_liste(sh.get("l")), zuletzt = Array(sh.lz if sh.get("lz") is Array else []).slice(0, 4).filter(func(x: Variant) -> bool: return x is String and Liste.hat(x)), seit = int(Paket.zahl(sh, "k", 0, 99, 0)), fin = int(Paket.zahl(sh, "f", 0, 9, 0))}
	geaendert.emit()

# ------------------------------------------------------------------ Show "Admin Abuse"
## liste = was von selbst kommen darf (leer = alles). minuten und vorlauf_s wie im Panel gewaehlt
func show_an(minuten: float, vorlauf_s: float, liste := []) -> String:
	if _wechselt(): return "Kurz keine Verbindung. Gleich noch einmal."
	if not darf(): return NEIN
	if fuehrt(): return _show_los(minuten, vorlauf_s, liste)
	net._an(1, {t = "admin", a = "show", m = minuten, v = vorlauf_s, l = liste}); return ""
func show_aus() -> String:
	if not darf(): return NEIN
	if fuehrt(): _show_zu(); _gemeldet()
	else: net._an(1, {t = "admin", a = "show_aus"})
	return ""
func show_stand() -> Dictionary: return {} if _show.is_empty() else {phase = _show.phase, rest = maxf(0.0, _show.rest), naechstes = maxf(0.0, _show.n), was = _show.was, minuten = _show.minuten}
func _show_liste(l: Variant) -> Array:
	var o := []; if l is Array: for x: Variant in l.slice(0, 40): if x is String and Liste.hat(x) and Liste.BEFEHLE[x].show and gibt(x) and not x in o: o.append(x)
	return o if o.size() else Liste.fuer_show().filter(gibt)
func _show_los(minuten: float, vorlauf: float, l: Variant) -> String:
	if not _show.is_empty() and _show.phase != "aus": return "Die Show läuft schon."
	if not is_finite(minuten) or minuten < 1.0 or minuten > 30.0 or not is_finite(vorlauf): return "So lange geht die Show nicht."
	_show = {phase = "vorlauf", rest = clampf(vorlauf, 1.0, 600.0), minuten = minuten, liste = _show_liste(l), n = 0.0, was = "", wert = null, ziel = 0, zuletzt = [], seit = 0, fin = 0}; if _show.liste.is_empty(): _show = {}; return "Dafür fehlt etwas im Spiel."
	_vorladen(); _gemeldet(); return ""
func _show_zu() -> void: if not _show.is_empty() and _show.phase != "aus": _show.phase = "aus"; _show.rest = NACH; _show.n = 0.0; _show.was = ""; geaendert.emit()
## Zeigt auf jedem Rechner dasselbe. Was drankommt, entscheidet nur, wer fuehrt
var _ev := 0.0          ## Restzeit vom Live-Event. Laeuft es bis zum Ende, startet danach von selbst der Admin Abuse
func _nach_event() -> void:
	var rest := -1.0; for q: Dictionary in _an: if q.id == "enthuellung": rest = float(q.get("rest", 0.0))
	if rest < 0.0 and _ev > 0.0 and _ev < 1.5 and (_show.is_empty() or _show.phase == "aus"): _show_los(10.0, 8.0, [])
	_ev = maxf(rest, 0.0)
func _show_uhr(dt: float) -> void:
	if fuehrt() and not _wechselt(): _nach_event()
	if _show.is_empty(): return
	_show.rest -= dt; _show.n -= dt; var f := fuehrt() and not _wechselt()
	match _show.phase:
		"vorlauf":
			if _show.rest <= 0.0: _show.phase = "an"; _show.rest = _show.minuten * 60.0; _show.n = 1.5; if f: _zieh(1.5); _gemeldet()
			if _show.phase == "an": geaendert.emit()
		"an":
			if _show.rest <= 0.0:
				_show_zu(); if f: _gemeldet()
			elif f and _show.n <= 0.0 and _an.any(func(q: Dictionary) -> bool: return q.id == "enthuellung"): _show.n = 2.0          # Das Live-Event laeuft: Die Show wartet solange
			elif f and _show.n <= 0.0:
				if _show.was != "":
					var d := _pruefe(_show.was, _show.ziel, _show.wert, float(SHOW_SEK.get(_show.was, -1.0)), 0); if d.has("grund"): _zieh(1.0); return          # geht gerade nicht (Spieler weg): gleich etwas anderes
					_tu(d); _show.zuletzt.push_front(_show.was); _show.zuletzt.resize(mini(4, _show.zuletzt.size())); _show.seit = 0 if _show.was == "paket" else _show.seit + 1
				_zieh(); _gemeldet()
		"aus": if _show.rest <= 0.0: _show = {}; geaendert.emit()
## Zieht, was als Naechstes kommt und wann: am Anfang alle 28 bis 35 s, spaeter alle 20 bis 25 s, in der letzten Minute das Finale
func _zieh(in_s := -1.0) -> void:
	var anteil := clampf(1.0 - float(_show.rest) / (_show.minuten * 60.0), 0.0, 1.0); var n := in_s if in_s >= 0.0 else lerpf(_w.randf_range(28.0, 35.0), _w.randf_range(20.0, 25.0), anteil); var rest: float = _show.rest - n
	while _show.fin < FINALE.size() and rest < 62.0:
		var q: Array = FINALE[_show.fin]; if not q[0] in _show.liste or _show.rest - float(q[2]) < 0.0: _show.fin += 1; continue
		_show.fin += 1; _show.merge({was = q[0], wert = q[1], ziel = 0, n = _show.rest - float(q[2])}, true); return
	if rest < 8.0: _show.merge({was = "", wert = null, ziel = 0, n = maxf(_show.rest, 1.0) + 1.0}, true); return
	var frei: Array = _show.liste.filter(func(id: String) -> bool: return (int(_show.seit) >= 2 if id == "paket" else not id in _show.zuletzt.slice(0, _show.liste.size() - 1)) and not _an.any(func(e: Dictionary) -> bool: return e.id == id)); if frei.is_empty(): frei = _show.liste.filter(func(id: String) -> bool: return _show.zuletzt.is_empty() or id != _show.zuletzt[0]); if frei.is_empty(): frei = _show.liste.duplicate()
	if _show.fin < FINALE.size() and rest < 97.0:          # gleich danach kommt das Finale: nicht schon jetzt dasselbe bringen
		var ohne := frei.filter(func(x: String) -> bool: return x != FINALE[_show.fin][0]); if not ohne.is_empty(): frei = ohne
	var id: String = "paket" if "paket" in frei and int(_show.seit) >= 3 else str(frei[_w.randi() % frei.size()]); var b: Dictionary = Liste.BEFEHLE[id]; var w: Variant = null; var z := 0
	if (b.werte as Array).size():
		var l: Array = b.werte.map(func(q: Array) -> Variant: return q[0]); if id in ["paket", "geldregen"]: l = [l[0], l[0], l[0], l[0], l[0], l[1], l[1], l[1], l[2]]          # das Beste ist selten
		l = l.filter(func(x: Variant) -> bool: return wann(id, x) <= n)
		w = l[_w.randi() % l.size()]
	if b.art == "beide" and online() and net.players.size() > 1 and _w.randf() < .45:          # mal trifft es einen, reihum
		var da: Array = net.players.keys().filter(func(nr: int) -> bool: return not bool(net.players[nr].get("fehlt", false))); var min_: int = da.map(func(nr: int) -> int: return int(_dran.get(nr, 0))).min(); da = da.filter(func(nr: int) -> bool: return int(_dran.get(nr, 0)) == min_); z = da[_w.randi() % da.size()]; _dran[z] = min_ + 1
	_show.merge({was = id, wert = w, ziel = z, n = n}, true)

# ------------------------------------------------------------------ Hinspringen und Hilfen fuer die Wirkungen
## Warum gerade nichts mit meinem Koerper geschehen soll. "" = alles frei
func hindernis() -> String:
	if not _da(): return "Du bist noch nicht unterwegs."
	var p: Node3D = Game.player; var f: Variant = Game.fuss; var s := get_tree().get_first_node_in_group("spaetschicht")
	if s and s.get("zustand") is int and s.get("_haelt"): return "Du bist gerade in der Werkstatt."
	var m: Node = Raeume.bei(Game.ich().global_position) if Game.zu_fuss() else null; if m: return "Du bist gerade %s." % m.raum_name()
	if p.get("drive") is Dictionary and not p.drive.is_empty() or p.freeze: return "Das geht gerade nicht."
	if is_instance_valid(f) and (str(f.get("sperre")) != "" or f.get("halt") is Dictionary and not f.halt.is_empty()): return "Das geht gerade nicht."
	return ""
## Freie Stelle am Strassenrand neben ort. i = der wievielte (jeder faengt woanders an). [] = keine gefunden
func stelle_neben(ort: Vector3, i := 0) -> Array:
	if not ort.is_finite() or not _da(): return []
	var h: Dictionary = Strecke.halt(Vector2(ort.x, ort.z), 60.0); if h.is_empty(): return []
	var r: Vector2 = h.dir; for k in 12:
		var j := k + i; var w := (2.6 + 2.4 * (j / 2)) * (1.0 if j % 2 else -1.0); var q: Dictionary = Strecke.halt(h.ort + r * w, 14.0); if q.is_empty(): continue
		var d: Vector2 = q.dir if (q.dir as Vector2).dot(r) >= 0.0 else -q.dir; if _platz(q.ort, d): return [Vector3(q.ort.x, Strecke.hoehe(q.ort) + .06, q.ort.y), atan2(-d.x, -d.y)]
	return []
func _platz(o: Vector2, r: Vector2) -> bool:
	var k := BoxShape3D.new(); k.size = Vector3(.9, .9, 2.3); var f := PhysicsShapeQueryParameters3D.new(); f.shape = k; f.collision_mask = 2 | 4 | 8 | 32; f.exclude = [Game.player.get_rid()]; f.transform = Transform3D(Basis(Vector3.UP, atan2(-r.x, -r.y)), Vector3(o.x, Strecke.hoehe(o) + .85, o.y))
	if not Game.player.get_world_3d().direct_space_state.intersect_shape(f, 1).is_empty(): return false
	for q: Dictionary in spieler(): if not q.ich: var a := ort_von(q.nr); if a.is_finite() and Vector2(a.x, a.z).distance_to(o) < 1.4: return false
	return true
func _hin(d: Dictionary) -> void:
	var g := hindernis(); var o := ort_von(d.ziel); if not o.is_finite(): o = d.ort
	var s := [] if g != "" else stelle_neben(o); if s.is_empty(): Events.toast.emit("Hinspringen geht gerade nicht", g if g != "" else "Neben ihm ist kein Platz.", "warn"); return
	Game.player.teleport(s[0], s[1]); var c := get_viewport().get_camera_3d(); var rig: Node = c.get_parent() if c else null; if rig and rig.has_method("schnitt"): rig.schnitt()
