extends Node
## RENNEN GEGEN FREUNDE. Drag Race über 201 und 402 Meter: jeder mit seinem eigenen Moped, so wie es dasteht. Allein geht dieselbe Strecke gegen die Leute aus gegner_liste.gd.
## Kind von net/net.gd (Gruppe "rennen"), läuft auch ohne Netz. Wer entscheidet: wirt.gd beim Gastgeber. Was draußen steht: buehne.gd. Was man sieht: anzeige.gd. Zettel zum Einstellen: ui/rennen.gd.
##   laeuft(nr := 0) -> bool       fahre ich (oder Spieler nr) gerade eins?
##   frag(nr, ort, lang, einsatz) -> String    Freund fragen, "" = Frage ist raus, sonst der Grund, warum nicht
##   allein(gegner, ort, lang, einsatz) -> String
##   aufgeben() · abbruch(grund)   aufgeben = ich will nicht mehr, abbruch = es geht nicht mehr (kostet nichts)
## Ablauf ph: "" · dunkel · stell (warm machen, an die Linie rollen) · ampel · lauf · warte (ich bin fertig, der andere nicht) · ende (Zettel, Revanche)
signal begonnen(r: Dictionary)
signal fertig(r: Dictionary, liste: Array)
signal gesprengt()
const Paket := preload("res://scripts/net/paket.gd")
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Drag := preload("res://scripts/rennen/drag.gd")
const Uhr := preload("res://scripts/rennen/uhr.gd")
const Wirt := preload("res://scripts/rennen/wirt.gd")
const Buehne := preload("res://scripts/rennen/buehne.gd")
const Liste := preload("res://scripts/rennen/gegner_liste.gd")
const Geld := preload("res://scripts/rennen/geld.gd")
const Fahrzeug := preload("res://scripts/bike/fahrzeug.gd")
const MARKEN := ["reaktion", "m18", "m201", "m402"]
const ANROLLEN := .60                        ## s vom Gas bis die Uhr läuft: Kupplung fassen, 18 cm rollen. Beim Spieler gemessen (S51 0,60, Ninja 0,62), der Gegner braucht dasselbe
const GRUND := {weg = "%s ist gerade nicht da.", belegt = "Gerade läuft schon ein Rennen oder eine Frage.", spiel = "Erst das Spiel mit den anderen zu Ende fahren.", nein = "%s will gerade nicht.", zeit = "%s hat nicht geantwortet.", beschaeftigt = "%s ist gerade beschäftigt.", geld = "%s hat dafür nicht genug Geld.", vorbei = ""}
var net: Node; var wirt: RefCounted; var buehne: Node; var anzeige: Node; var geld: RefCounted
var ph := ""; var r := {}; var ich: RefCounted; var geg := {}; var frage := {}; var gefragt := {}; var uhr := Uhr.new(); var gegner: Node3D
## r = {r, ich, nr, name, ort, lang, einsatz, spur, gegner, solo, quote, lauf, gruen} · geg = {z, vor, steht, s, frueh} · frage = Karte, die ich beantworten soll · gefragt = Frage, auf deren Antwort ich warte
var ergebnis := {}; var noch_ich := false; var noch_er := false; var warnung := ""; var andere := {}; var bereit_t := 0.0
var _sms := 0.0; var _t := 0.0; var _gas_frei := true; var _uhr_t := 0.0; var _alt := [false, false]; var _hud := {}; var _hud_t := 0.0; var _taste := false; var _f_t := 0.0; var _ort_t := 0.0; var _zone := ""; var _weit := 0.0; var _gelb := 0; var _marke: Node3D; var _marke_ort := ""; var _ende_t := 0.0; var _wach := 0.0; var _plan := PackedFloat32Array(); var _plan_v := 0.0; var _da_t := 0.0

func _init() -> void: name = "Rennen"; add_to_group("rennen"); wirt = Wirt.new(self); geld = Geld.new(self)
func _ready() -> void:
	buehne = Buehne.new(); buehne.name = "Buehne"; add_child(buehne)
	if net: net.arten["rennen"] = nachricht; net.player_left.connect(_wer_fehlt)
	if DisplayServer.get_name() != "headless" or OS.has_environment("ZT_RENN_BILD"): anzeige = (load("res://scripts/rennen/anzeige.gd") as GDScript).new(); anzeige.k = self; add_child(anzeige)
func _exit_tree() -> void: _aufraeumen()

# ------------------------------------------------------------------ Auskunft
func laeuft(nr := 0) -> bool:
	var an := ph in ["dunkel", "stell", "ampel", "lauf", "warte"]; if nr == 0 or net and net.online and nr == int(net.ich): return an
	return an and int(r.nr) == nr or int(andere.get("a", 0)) == nr or int(andere.get("b", 0)) == nr
func jetzt() -> float: return _sms if r.is_empty() or r.solo else jetzt_netz()
func jetzt_netz() -> float: return net._ms if net else _sms
func vorn(b: Node3D) -> Vector2: var d := -b.global_basis.z; var l := float(b.p.radstand) * .5 if b.get("p") is Dictionary else .62; return Vector2(b.global_position.x + d.x * l, b.global_position.z + d.z * l)
## Wo ist Spieler nr gerade (auf meinem Bild)? INF = weiß ich nicht
func wo(nr: int) -> Vector3:
	if net and net.online and nr == int(net.ich): return Game.player.global_position if is_instance_valid(Game.player) else Vector3.INF
	return net.ort_von(nr) if net and net.players.has(nr) and is_instance_valid(net.players[nr].get("knoten")) else Vector3.INF
func _ui() -> Node: return get_tree().get_first_node_in_group("ui") if is_inside_tree() else null
func _missionen() -> Node: return get_tree().get_first_node_in_group("missions") if is_inside_tree() else null
func klang(n: String, laut := 0.0, hoch := 1.0) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(n, null, laut, hoch)
func sag(titel: String, text := "", art := "info") -> void: Events.toast.emit(titel, text, art)
## Kann ich jetzt ein Rennen fahren? "" = ja
func warum_nicht(einsatz := 0) -> String:
	var b: Variant = Game.player; if Game.in_menu or not is_instance_valid(b) or not (b as Node).is_inside_tree(): return "Gerade geht es nicht."
	if laeuft(): return "Du fährst schon ein Rennen."
	if Fahrzeug.ist_auto(b): return "Drag Race geht nur mit dem Moped."
	if Game.faehrt_mit(): return "Steig erst hinten ab."
	var pf := get_tree().get_first_node_in_group("probefahrt"); if pf and pf.laeuft(): return "Bring erst das Leihmoped zurück."          # innen
	var m := _missionen(); var j := get_tree().get_first_node_in_group("jobs")
	if m and (not (m.current as Dictionary).is_empty() or is_instance_valid(m.get("lauf"))): return "Mach erst deine Mission fertig."
	if j and not (j.current as Dictionary).is_empty(): return "Bring erst deinen Auftrag zu Ende."
	if j and j.get("wetten") != null and j.wetten.laeuft: return "Erst die Wette zu Ende fahren."
	if net and net.online and net.modus.laeuft(): return GRUND.spiel
	var pol: Node = m.polizei() if m and m.has_method("polizei") else null; if is_instance_valid(pol) and pol.has_method("aktiv") and pol.aktiv(): return "Erst die Streife abhängen."
	var v: Variant = b.get("verschleiss"); if is_instance_valid(v) and v.has_method("liegen") and v.liegen(): return "Dein Moped springt so nicht an. Erst reparieren."
	return geld.warum_nicht(einsatz)

# ------------------------------------------------------------------ Fragen und antworten
func frag(nr: int, ort: String, lang: int, einsatz: int) -> String:
	if net == null or not net.online or not net.players.has(nr) or nr == int(net.ich): return "Der ist gerade nicht da."
	var g := warum_nicht(einsatz); if g != "": return g
	if not gefragt.is_empty() or not frage.is_empty(): return "Gerade läuft eine Frage."
	if not Strecken.ok(ort, lang): return "Diese Strecke gibt es nicht."
	_schliesse(); gefragt = {nr = nr, name = net.name_von(nr), t = Wirt.FRIST + 4.0, voll = Wirt.FRIST, ort = ort, lang = lang, einsatz = einsatz}; an_wirt({t = "rennen", tu = "frage", an = nr, ort = ort, lang = lang, einsatz = einsatz}); return ""
func antworte(ja: bool, warum := "nein") -> void:
	if frage.is_empty(): return
	var f := frage; frage = {}
	if ja: var g := warum_nicht(int(f.einsatz)); if g != "": ja = false; warum = "geld" if geld.warum_nicht(int(f.einsatz)) != "" else "beschaeftigt"; sag("Rennen", g, "warn")
	if ja: _schliesse(); _ja = f
	an_wirt({t = "rennen", tu = "ja" if ja else "nein", r = f.r, warum = warum})
## an den Gastgeber (bin ich es selbst: gleich hierher)
func an_wirt(d: Dictionary) -> void:
	if net == null or not net.online: return
	if net.gastgeber: nachricht(int(net.ich), d)
	else: net._an(1, d)
## vom Gastgeber an einen Fahrer
func sende(nr: int, d: Dictionary) -> void:
	if nr == int(net.ich): nachricht(int(net.ich), d)
	elif net._pid.has(nr): net._an(net._pid[nr], d)

## Alles, was übers Netz kommt. von = Spielernummer des Absenders (beim Gast immer der Gastgeber). Was nicht passt, fällt still heraus
func nachricht(von: int, d: Dictionary) -> void:
	if net == null or not net.online: return
	var rr := int(Paket.zahl(d, "r", 0, 2147483647, 0)); var tu := Paket.wort(d, "tu", 8); var ort := Paket.wort(d, "ort", 16); var lang := int(Paket.zahl(d, "lang", 0, 1000, 0)); var einsatz := int(Paket.zahl(d, "einsatz", 0, 1000, -1)); var warum := Paket.wort(d, "warum", 14)
	if net.gastgeber:
		match tu:
			"frage": if einsatz in Geld.W.RENN_EINSATZ: wirt.frage(von, int(Paket.zahl(d, "an", 0, 99, 0)), ort, lang, einsatz)
			"ja", "nein": wirt.antwort(von, rr, tu == "ja", warum if GRUND.has(warum) else "nein")
			"uhr": if d.has("hin"): sende(von, {t = "rennen", tu = "uhrda", r = rr, hin = Paket.zahl(d, "hin", 0, 1e12, 0), wirt = jetzt_netz()})
			"steht": if d.has("hoch"): wirt.steht(von, rr, Paket.zahl(d, "vor", 0, 1, 0) > .5, Paket.zahl(d, "an", 0, 1, 0) > .5); return
			"marke": if d.has("hoch"): wirt.marke(von, rr, int(Paket.zahl(d, "lauf", 0, 99, -1)), int(Paket.zahl(d, "k", 0, 3, 0)), Paket.zahl(d, "ms", -60000, 600000, 0), Paket.zahl(d, "v", 0, 90, 0)); return
			"spaet": wirt.spaet(von, rr, int(Paket.zahl(d, "lauf", 0, 99, -1)))
			"raus": wirt.raus(von, rr, warum if warum in ["sturz", "panne", "wollte"] else "wollte")
			"nochmal": if d.has("hoch"): wirt.nochmal(von, rr); return
	if von != int(net.wirt): return                                       # ab hier gilt nur, was der Gastgeber sagt
	match tu:
		"karte": _karte(rr, int(Paket.zahl(d, "von", 0, 99, 0)), ort, lang, einsatz)
		"gefragt": if not gefragt.is_empty(): gefragt.r = rr
		"aus": _absage(rr, warum)
		"auf":
			var a := int(Paket.zahl(d, "a", 0, 99, 0)); var b := int(Paket.zahl(d, "b", 0, 99, 0)); if not Strecken.ok(ort, lang) or a == b: return
			if int(net.ich) in [a, b]:          # seit der Frage kann viel passiert sein: Mission, Auftrag, sitzt bei jemandem hinten drauf
				if not _gewollt(rr, b if int(net.ich) == a else a, ort, lang, einsatz): return
				var alt := ph; if ph == "ende": ph = ""
				var g := warum_nicht(einsatz); ph = alt; if g != "": gefragt = {}; an_wirt({t = "rennen", tu = "raus", r = rr, warum = "wollte"}); sag("Kein Rennen", g, "info"); return          # innen
			if int(net.ich) == a or int(net.ich) == b: _beginne(rr, b if int(net.ich) == a else a, ort, lang, einsatz, 0 if int(net.ich) == a else 1)
			else: andere = {r = rr, a = a, b = b}
		"vorbei": if andere.get("r", 0) == rr: andere = {}
		_: if not r.is_empty() and rr == int(r.r): _vom_wirt(tu, d)
## Los geht es nur, wenn ich genau dieses Rennen gefragt, zugesagt oder als Revanche gewollt habe. Sonst koennte ein geaendertes Spiel mir eins mit Einsatz aufzwingen
var _ja := {}
func _gewollt(rr: int, er: int, ort: String, lang: int, einsatz: int) -> bool:
	var gleich := func(q: Dictionary) -> bool: return int(q.get("nr", 0)) == er and str(q.get("ort", "")) == ort and int(q.get("lang", 0)) == lang and int(q.get("einsatz", -1)) == einsatz
	return gleich.call(gefragt) or int(_ja.get("r", 0)) == rr and gleich.call(_ja) or ph == "ende" and noch_ich and gleich.call(r)
func _vom_wirt(tu: String, d: Dictionary) -> void:
	match tu:
		"uhrda": uhr.probe(Paket.zahl(d, "hin", 0, 1e12, 0), Paket.zahl(d, "wirt", 0, 1e12, 0), jetzt_netz())
		"steht": if not d.has("hoch"): geg.vor = Paket.zahl(d, "vor", 0, 1, 0) > .5; geg.steht = Paket.zahl(d, "an", 0, 1, 0) > .5
		"gruen": if ph == "stell" or ph == "ampel": _gruen(Paket.zahl(d, "ms", 0, 1e12, 0) - (0.0 if net.gastgeber else uhr.ab), int(Paket.zahl(d, "lauf", 0, 99, 0)))
		"marke": if not d.has("hoch"): _geg_marke(int(Paket.zahl(d, "k", 0, 3, 0)), Paket.zahl(d, "ms", -60000, 600000, 0) / 1000.0, Paket.zahl(d, "v", 0, 90, 0))
		"lauf": _nochmal_los(int(Paket.zahl(d, "lauf", 0, 99, 1)), int(Paket.zahl(d, "nr", 0, 99, 0)) == int(net.ich))
		"ende": _ende(int(Paket.zahl(d, "sieger", 0, 99, 0)), Paket.wort(d, "grund", 10), int(Paket.zahl(d, "wer", 0, 99, 0)), _zeiten(d.get("za" if int(r.spur) == 1 else "zb")))
		"nochmal": if not d.has("hoch") and ph == "ende": noch_er = true; klang("ui_info")
		"zu": if ph == "ende": r.zu = true; _keine_revanche()          # der andere hat seinen Zettel zu: meiner bleibt stehen, nur die Revanche ist weg
static func _zeiten(x: Variant) -> Dictionary:
	var o := {}; if not x is Array or (x as Array).size() != 6: return o
	for i in 6: var v: Variant = x[i]; if (v is float or v is int) and is_finite(float(v)) and float(v) > -8.0: o[["reaktion", "m18", "m201", "m402", "gesamt", "kmh"][i]] = clampf(float(v), -8.0, 700.0)
	return o
func _karte(rr: int, von: int, ort: String, lang: int, einsatz: int) -> void:
	if not Strecken.ok(ort, lang) or not net.players.has(von) or not einsatz in Geld.W.RENN_EINSATZ: return
	frage = {r = rr, nr = von, name = net.name_von(von), ort = ort, lang = lang, einsatz = einsatz, t = Wirt.FRIST, voll = Wirt.FRIST}
	if laeuft() or not gefragt.is_empty(): antworte(false, "beschaeftigt"); return
	var g := warum_nicht(einsatz); if g != "": var n: String = frage.name; var arm: bool = warum_nicht(0) == ""; antworte(false, "geld" if arm else "beschaeftigt"); sag("%s wollte ein Rennen fahren" % n, g, "info"); return
	klang("handy_brummt")
func _absage(rr: int, warum: String) -> void:
	if not frage.is_empty() and int(frage.r) == rr: frage = {}; return
	if gefragt.is_empty() or int(gefragt.get("r", rr)) != rr and rr != 0: return
	var n: String = gefragt.name; gefragt = {}; var t: String = GRUND.get(warum, GRUND.nein); sag("Kein Rennen", t % n if "%s" in t else t, "info")

# ------------------------------------------------------------------ Los geht's
func allein(id: String, ort: String, lang: int, einsatz: int) -> String:
	var g := warum_nicht(einsatz); if g != "": return g
	if not Strecken.ok(ort, lang): return "Diese Strecke gibt es nicht."
	_schliesse(); var q: Dictionary = Liste.hole(id); if einsatz > 0 and geld.heute_schon(id): einsatz = 0
	r = {solo = true}; _beginne(randi_range(1, 2147483000), 0, ort, lang, einsatz, 0, str(q.id)); return ""
func _beginne(rr: int, nr: int, ort: String, lang: int, einsatz: int, spur: int, liste := "") -> void:
	var solo := liste != ""; _aufraeumen(); r = {r = rr, wirt = int(net.wirt) if net and net.online else 1, ich = int(net.ich) if net and net.online else 1, nr = nr, name = str(Liste.hole(liste).name) if solo else str(net.name_von(nr)), ort = ort, lang = lang, einsatz = einsatz, spur = spur, gegner = liste, solo = solo, quote = geld.quote(liste, ort, lang) if solo else 2.0, lauf = 1, gruen = INF}
	gefragt = {}; frage = {}; noch_ich = false; noch_er = false; uhr = Uhr.new(); ergebnis = {}; geg = {z = {}, vor = false, steht = false, s = -Strecken.AUFSTELLEN, frueh = false, v = 0.0}; ich = Drag.new(lang); ph = "dunkel"; _t = 0.0; _marke_zeigen(""); begonnen.emit(r); var soz := get_tree().get_first_node_in_group("sozius")
	if soz and soz.has_method("runter"): soz.runter()          # im Rennen sitzt keiner hinten drauf
	var m := _missionen(); _hud = {id = "drag", quelle = "rennen", typ = "rennen", name = "Drag Race", titel = "Drag Race", text = "", hinweis = _tipp(), farbe = Color("#ffd400"), symbol = "flagge", medaille = 0}
	if m: m.current = _hud
	Events.mission_started.emit(_hud); var u := _ui()
	if u and u.has_method("schliesse_alle") and u.offen(): u.schliesse_alle()
	var tu := func() -> void: if int(r.get("r", 0)) == rr: _stell(true)
	if u and u.has_method("abblende") and DisplayServer.get_name() != "headless": u.abblende(tu)
	else: tu.call()
func _tipp() -> String: var m := _missionen(); return "Aufhören: %s gedrückt halten." % (m.taste("interagieren") if m and m.has_method("taste") else "F")
## Aufstellen: beim ersten Mal weiter hinten zum Warmmachen, nach einem Frühstart gleich an der Linie
func _stell(erstes := false) -> void:
	var b: Variant = Game.player; if not is_instance_valid(b): abbruch("Dein Moped ist weg."); return
	if erstes: buehne.auf(r.ort, int(r.lang)); if not r.solo: buehne.durch(int(r.nr), true)
	if erstes and r.solo: _gegner_bauen()
	_hin(b, -Strecken.AUFSTELLEN if erstes else -1.9); ich = Drag.new(int(r.lang)); geg.z = {}; geg.vor = false; geg.steht = false; geg.frueh = false; r.gruen = INF; _alt = [false, false]; _gas_frei = false; _gelb = 0; _t = 0.0; bereit_t = 0.0; _weit = 0.0; _uhr_t = 0.0; ph = "stell"
	if erstes: geg.s = -Strecken.AUFSTELLEN - 1.0; _schwenk(b)
	else: geg.s = -1.9
	_plan_t0 = INF; if is_instance_valid(gegner): gegner.stelle(r.ort, Strecken.SPUR[1 - int(r.spur)], float(geg.s))
func _hin(b: Node3D, s: float) -> void: var m := s - (float(b.p.radstand) * .5 if b.get("p") is Dictionary else .62); var q := Strecken.punkt(r.ort, m, Strecken.SPUR[int(r.spur)]); var d := Strecken.ri(r.ort, m); b.teleport(Vector3(q.x, Strecke.hoehe(q), q.y), atan2(-d.x, -d.y))
## Eine kurze Fahrt an den beiden Mopeds vorbei. Wer Gas gibt, ist sofort wieder bei sich
func _schwenk(_b: Node3D) -> void:
	if DisplayServer.get_name() == "headless" or not Game.settings.get("rennen_schwenk", true): return
	var R: Node = load("res://scripts/szene/regie.gd").hole(); if not R.kamera_an(self, {balken = false, sperre = false, vorrang = 40}): return
	var p := func(s: float, q: float, h: float) -> Vector3: var w := Strecken.punkt(r.ort, s, q); return Vector3(w.x, Strecke.hoehe(w) + h, w.y)
	R.einstellung({von = p.call(-5.5, -3.2, .75), nach = p.call(-6.5, 3.0, 1.05), auf = p.call(-Strecken.AUFSTELLEN - .6, 0.0, .85), mm = 30.0, sek = 2.4}); _kam_t = 2.4
var _kam_t := 0.0; var _plan_t0 := INF; var _stand := false
func _kam_aus(sek := .35) -> void: if _kam_t > 0.0: _kam_t = 0.0; load("res://scripts/szene/regie.gd").hole().kamera_aus(self, sek)

# ------------------------------------------------------------------ Takt
func _physics_process(dt: float) -> void:
	if get_tree().paused and not (net and net.online): return
	_sms += dt * 1000.0
	if net and net.online and net.gastgeber: wirt.takt(dt)
	elif not wirt.h.is_empty(): wirt.h = {}
	if not frage.is_empty(): frage.t -= dt; if frage.t <= 0.0: frage = {}
	if not gefragt.is_empty(): gefragt.t -= dt; if gefragt.t <= 0.0 or not net.online: gefragt = {}
	if ph in ["stell", "ampel", "lauf", "warte", "ende"]: _lauf_takt(dt)
	elif ph == "dunkel": _da_t += dt; if _da_t > 10.0: abbruch("Die anderen antworten nicht. Der Lauf zählt nicht.")
	if ph != "dunkel": _da_t = 0.0
	if ph == "" and not Game.in_menu: _orte(dt)
	elif ph != "ende" and _zone != "": _zone_weg()
func _lauf_takt(dt: float) -> void:
	var b: Variant = Game.player; if not is_instance_valid(b) or Game.in_menu: abbruch(""); return
	if not r.solo and (not net.online or net.umzug != null and bool(net.umzug.laeuft)):
		_wach += dt; if _wach > 1.0 or ph == "ende": abbruch("Die Verbindung ist weg. Der Lauf zählt nicht." if ph != "ende" else ""); return
	else: _wach = 0.0
	if not r.solo and int(net.wirt) != int(r.wirt): _wirt_weg(); if ph == "": return          # innen
	_t += dt; var q := Strecken.lage(r.ort, vorn(b)); var v: float = b.st.speed; var vor_gruen: bool = ph in ["stell", "ampel"] and jetzt() < float(r.gruen)
	if _kam_t > 0.0: _kam_t -= dt; if _kam_t <= 0.0 or float(b._gas) > .1 and _t > .3: _kam_t = .01; _kam_aus()
	buehne.takt(dt)
	if ph in ["stell", "ampel", "lauf"]:
		if ph == "stell" or ph == "ampel" or ph == "lauf" and not _gas_frei and jetzt() < float(r.gruen) + 500.0: buehne.warm(b, dt); _linie(b, q.x, v, dt)
		for e: String in ich.takt(jetzt(), q.x, v): _mein(e)
	if ph == "": return
	_gegner_takt(dt); if ph == "": return
	match ph:
		"stell": _stell_takt(b, q, dt)
		"ampel": _ampel_takt()
		"lauf": if b.st.crashed: _raus("sturz")
		"ende": _ende_takt(b, v, dt)
	if ph in ["stell", "ampel"] and is_instance_valid(buehne.ampel) or ph == "lauf" and is_instance_valid(buehne.ampel): buehne.ampel.zeige(lampen())
	if laeuft(): _knopf(dt, b, q)
	_hud_t -= dt; if _hud_t <= 0.0 and laeuft(): _hud_t = .25; Events.mission_updated.emit(_hud)
## Vor dem Start hält die Linie das Moped fest: Niemand muss auf zehn Zentimeter genau zielen. Erst wenn die Ampel läuft und das Gas einmal los war, kann man zu früh losfahren
func gas_haengt() -> bool: return ph == "ampel" and not _gas_frei
func _linie(b: Node3D, s: float, v: float, dt: float) -> void:
	var t := jetzt(); var gas: float = b._gas; var bremst: bool = float(b._brake) > .3; _gas_frei = gas < .05 or _gas_frei and (ich.steht or ph == "ampel")
	if t >= float(r.gruen) + (0.0 if _gas_frei else 500.0): return          # wer das Gas stehen lässt und hofft, wartet eine halbe Sekunde
	var laeuft_: bool = float(r.gruen) < INF; if laeuft_ and _gas_frei and not bremst and gas >= .05: return
	if s < -4.0 or s > 6.0 or b.st.crashed: return
	var soll := v
	if s > .03: soll = clampf((.03 - s) * 3.0, -.9, 0.0)
	elif gas >= .05 and not bremst: soll = minf(v, maxf(.10, -s * 1.3 + .10)) if s < .0 else 0.0
	elif s > -2.2 and not bremst: soll = clampf((.03 - s) * 2.2, 0.0, 1.1) if v < 1.6 else minf(v, maxf(.10, -s * 1.3 + .10))
	elif s > -.12: soll = 0.0
	if absf(soll - v) > .002: var d := Strecken.ri(r.ort, s); b.add_impulse(Vector3(d.x, 0, d.y) * clampf(soll - v, -30.0 * dt, 30.0 * dt))
func _mein(e: String) -> void:
	match e:
		"frueh":
			klang("ui_warnung"); ph = "dunkel"; _t = 0.0; warnung = "Zu früh!"; if is_instance_valid(buehne.ampel): buehne.ampel.zeige(lampen())
			_hoch_marke(0, float(ich.z.reaktion))          # zuletzt: beim Gastgeber ist das Rennen danach vielleicht schon entschieden
			if r.solo: _solo_frueh()
		"reaktion": if ich.gruen < INF: ph = "lauf"; _hoch_marke(0, float(ich.z.reaktion))
		"m18", "m201", "m402": klang("ui_info"); _hoch_marke(MARKEN.find(e), float(ich.z[e]))
		"ziel":
			if ph != "lauf": return          # der Gastgeber hat schon entschieden
			ph = "warte"; _t = 0.0; ergebnis = {vorlaeufig = true}; if r.solo: _solo_ende()
func _hoch_marke(i: int, sek: float) -> void: if not r.solo: an_wirt({t = "rennen", tu = "marke", hoch = 1, r = r.r, lauf = r.lauf, k = i, ms = sek * 1000.0, v = absf(ich.v)})
func _stell_takt(b: Node3D, q: Vector2, dt: float) -> void:
	var soz := get_tree().get_first_node_in_group("sozius"); if soz and soz.has_method("runter"): soz.runter()          # innen. Beim Losgehen rollte er vielleicht noch, da ging es nicht
	var s: Array = [ich.vor, ich.steht]
	if s != _alt:
		if s[1] and not _alt[1]: klang("ui_klick", 2.0, 1.2)
		elif s[0] and not _alt[0]: klang("ui_klick")
		_alt = s; if not r.solo: an_wirt({t = "rennen", tu = "steht", hoch = 1, r = r.r, vor = int(s[0]), an = int(s[1])})
	if not r.solo and not net.gastgeber: _uhr_t -= dt; if _uhr_t <= 0.0: _uhr_t = .15 if not uhr.gut() else .5; an_wirt({t = "rennen", tu = "uhr", r = r.r, hin = jetzt_netz()})
	bereit_t = bereit_t + dt if ich.steht else 0.0
	if ich.steht and _t > 1.0: warnung = ""
	if q.x > 6.0 or b.st.crashed and _t > 4.0: warnung = "Zu weit. Nochmal an die Linie."; _hin(b, -3.0); ich = Drag.new(int(r.lang)); _gas_frei = false; return
	if not ich.steht: if _t > 25.0 and warnung == "": warnung = "%s wartet auf dich. Roll an die Linie." % r.name
	if _t > 60.0 and not ich.steht: _raus("wollte"); return
	_weit = _weit + dt if q.x < -45.0 or absf(q.y) > 14.0 else 0.0          # weggefahren
	if _weit > 4.0: _raus("wollte"); return
	if r.solo and ich.steht and geg.steht and bereit_t > .3: _gruen(jetzt() + 1500.0 + randf_range(800.0, 2000.0), int(r.lauf))
func _gruen(ms: float, lauf: int) -> void:
	r.lauf = lauf; if not r.solo and not net.gastgeber and ms - jetzt() < 1550.0: an_wirt({t = "rennen", tu = "spaet", r = r.r, lauf = lauf})
	r.gruen = ms; ich.gruen = ms; ph = "ampel"; _gelb = 0; _gas_frei = false; warnung = ""; _t = 0.0
func _ampel_takt() -> void:
	var g := gelb(); if g != _gelb: _gelb = g; if g > 0 and g < 4: klang("mcd_piep", 2.0, .82)
	if g == 4: klang("mcd_piep", 5.0, 1.55); ph = "lauf"; _t = 0.0
## 0 = noch nichts, 1 bis 3 = gelbe Lampen, 4 = grün
func gelb() -> int: var d := float(r.get("gruen", INF)) - jetzt(); return 0 if d > 1500.0 else (1 if d > 1000.0 else (2 if d > 500.0 else (3 if d > 0.0 else 4)))
func lampen() -> Dictionary:
	var g := gelb() if ph != "stell" else 0; var m := [ich.vor, ich.steht, ich.frueh]; var e := [geg.vor, geg.steht, geg.frueh]; var l := [m, e] if int(r.spur) == 0 else [e, m]
	return {vor = [l[0][0], l[1][0]], steht = [l[0][1], l[1][1]], gelb = g if g < 4 else 0, gruen = g == 4, rot = [l[0][2], l[1][2]]}
## F halten = Schluss für mich
func _knopf(dt: float, _b: Node3D, _q: Vector2) -> void:
	var an := InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); _f_t = _f_t + dt if an else 0.0; if _f_t > .9: _f_t = -99.0; aufgeben()

# ------------------------------------------------------------------ Der andere
func _gegner_bauen() -> void:
	_plan = Liste.fahrplan(Liste.cfg(r.gegner), float(r.lang), r.ort); gegner = (load("res://scripts/rennen/gegner.gd") as GDScript).new(); gegner.name = "Gegner"; add_child(gegner); gegner.setup(r.gegner)
func _gegner_takt(dt: float) -> void:
	if not r.solo:
		var p := wo(int(r.nr)); if p.is_finite(): var kn: Variant = net.players[int(r.nr)].knoten; var sx := Strecken.lage(r.ort, Vector2(p.x, p.z)).x + .62; geg.v = absf(float(kn.st.speed)) if kn.get("st") != null else 0.0; geg.s = sx + geg.v * clampf(float(kn.hinter()) * .001, 0.0, .4) if kn.has_method("hinter") else sx
		return
	var s: float = geg.s; var v: float = geg.v; var gas := 0.0
	if ph == "stell" or ph == "ampel" and jetzt() < float(r.gruen):
		if _t > 1.2 or ph == "ampel": v = clampf((.04 - s) * .9, 0.0, 2.6); s = minf(.04, s + v * dt); gas = .12 if v > .3 else (.45 if gelb() > 0 and ph == "ampel" else .08)
		geg.vor = s > Drag.VORSTART; geg.steht = s > -.05
	elif _plan.size() > 2:
		var t := (jetzt() - float(r.gruen)) / 1000.0 - _los_ab(); var ziel_s: float = float(r.lang); var vorher := s
		if t > 0.0:
			var w := Liste.weg(_plan, t); if w < ziel_s + 8.0: s = .04 + w; v = Liste.tempo(_plan, t); gas = 1.0
			else: v = maxf(0.0, v - (3.2 if s < ziel_s + 90.0 else 5.0) * dt); s += v * dt
			if not geg.z.has("reaktion"): geg.z = {reaktion = _reaktion}; geg.vor = false; geg.steht = false
			for m: int in ich.marken(): var kk := "m%d" % m; if vorher < m and s >= m and not geg.z.has(kk): _geg_marke(MARKEN.find(kk), Liste.zeit(_plan, m - .04) - Liste.zeit(_plan, Drag.ROLLEN - .04), v)
	geg.s = s; geg.v = v; if is_instance_valid(gegner): gegner.fahre(s, v, dt, gas)
var _reaktion := .3
func _los_ab() -> float:
	if _plan_t0 == INF: var d := Liste.hole(r.gegner); _reaktion = maxf(.12, float(d.reaktion) + randfn(0.0, .045)) + ANROLLEN; _plan_t0 = maxf(.02, _reaktion - Liste.zeit(_plan, Drag.ROLLEN - .04))
	return _plan_t0
func _geg_marke(i: int, sek: float, v: float) -> void:
	geg.z[MARKEN[i]] = sek; geg.z.kmh = v * 3.6
	if MARKEN[i] == "m%d" % int(r.lang): geg.z.gesamt = float(geg.z.get("reaktion", 0.0)) + sek
## Vorsprung in Metern (plus = ich bin vorn)
func abstand() -> float: return ich.s - float(geg.s) if ich else 0.0

# ------------------------------------------------------------------ Frühstart, Aufgeben, Schluss
func _nochmal_los(lauf: int, selbst: bool) -> void:
	if not laeuft(): return
	r.lauf = lauf; r.gruen = INF; ph = "dunkel"; warnung = "Zu früh! Nochmal." if selbst else "%s war zu früh. Nochmal." % r.name; if not selbst: geg.frueh = true
	var rr: int = r.r; var w := warnung; await get_tree().create_timer(1.3, false, true).timeout
	if not r.is_empty() and int(r.r) == rr and ph == "dunkel": _stell(); warnung = w
var _solo_n := 0
func _solo_frueh() -> void:
	_solo_n += 1; if _solo_n > 1: _ende(0, "frueh", int(r.ich), geg.z); return
	_nochmal_los(int(r.lauf) + 1, true)
## Bin ich im Ziel, steht seine Zeit schon fest, auch wenn er noch unterwegs ist: keiner muss auf ihn warten
func _solo_ende() -> void:
	_los_ab(); var ab := Liste.zeit(_plan, Drag.ROLLEN - .04); var z := {reaktion = _reaktion, kmh = Liste.tempo(_plan, Liste.zeit(_plan, float(r.lang))) * 3.6}
	for m: int in ich.marken(): z["m%d" % m] = Liste.zeit(_plan, m - .04) - ab
	z.gesamt = _reaktion + float(z["m%d" % int(r.lang)]); geg.z = z; var c := Drag.vergleich(ich.z, z); _ende(0 if c == 0 else (int(r.ich) if c < 0 else -1), "gleich" if c == 0 else "zeit", 0, {})
func _raus(warum: String) -> void:
	if r.solo:
		if ph in ["stell", "ampel"] and jetzt() < float(r.gruen): _ende(0, "absage", int(r.ich), geg.z)
		else: _ende(0, warum, int(r.ich), geg.z)
		return
	an_wirt({t = "rennen", tu = "raus", r = r.r, warum = warum}); if ph == "lauf": ph = "warte"; _t = 0.0; ergebnis = {vorlaeufig = true, raus = warum}
func aufgeben() -> bool:
	if not laeuft(): return false
	_raus("wollte"); return true
## Es geht nicht weiter und keiner kann etwas dafür
func abbruch(grund: String) -> void:
	if ph == "": return
	var war := laeuft(); _schluss_hud(false); _aufraeumen(); if war: gesprengt.emit()
	if grund != "": sag("Rennen vorbei", grund, "info")
func _wer_fehlt(nr: int) -> void:
	if not frage.is_empty() and int(frage.nr) == nr: frage = {}
	if r.is_empty() or r.solo or int(r.nr) != nr: return
	r.weg = true; if ph == "ende": _keine_revanche()
func _keine_revanche() -> void: noch_ich = false; noch_er = false; r.allein = true; _zone_weg()
## Ich bin jetzt selbst Gastgeber: der alte kannte unser Rennen, ich nicht
func erbe() -> void: wirt.h = {}; andere = {}; _wirt_weg()
func _wirt_weg() -> void:
	if r.is_empty() or r.solo: return
	if laeuft(): abbruch("Der Gastgeber ist weg. Der Lauf zählt nicht.")
	elif ph == "ende" and not r.get("zu", false): r.zu = true; r.wirt = int(net.wirt); _keine_revanche()

## sieger = Spielernummer (0 = keiner). Hier wird das Geld gebucht, genau einmal je Rennen
func _ende(sieger: int, grund: String, wer: int, gz: Dictionary) -> void:
	if ph == "ende" or r.is_empty(): return
	var me: int = r.ich; for q: String in gz: if not geg.z.has(q): geg.z[q] = gz[q]
	var g := grund; if r.solo and wer == me and grund != "absage": sieger = -1          # -1 = der aus der Liste
	var ich_vorn := sieger == me; var gilt := sieger != 0; var titel := "Unentschieden"
	if g == "absage": titel = "Abgesagt"
	elif g in ["zeit", "leitung"] and not gilt: titel = "Zählt nicht"
	elif gilt: titel = "Gewonnen" if ich_vorn else "Verloren"
	elif g == "beide": titel = "Keiner im Ziel"
	var b: Dictionary = geld.buche(r, gilt, ich_vorn); var best: Dictionary = geld.zeit_merken(r, ich.z); ergebnis = {vorlaeufig = false, sieger = sieger, ich = ich_vorn, gilt = gilt, titel = titel, satz = _satz(g, wer == me), geld = b.summe, zeilen = b.zeilen, best = best, ich_z = ich.z.duplicate(), er_z = geg.z.duplicate()}
	ph = "ende"; _t = 0.0; _ende_t = 0.0; _stand = false; noch_ich = false; noch_er = false; _taste = true; _schluss_hud(ich_vorn); fertig.emit(r, [ergebnis.ich_z, ergebnis.er_z])
	if g == "absage" and not r.solo and wer != me: sag("Kein Rennen", "%s ist nicht mehr dabei." % r.name, "info")
	if g == "absage": _schliesse(); return
	if r.get("weg", false): _keine_revanche(); return          # er ist schon aus der Runde
	if _nochmal_grund() == "": _zone = "revanche"; Events.zone_entered.emit("drag", {name = "Drag Race", titel = "", text = "", aktion = "Revanche", quelle = "rennen"})          # F gehört jetzt dem Zettel, nicht dem Absteigen
func _satz(g: String, selbst: bool) -> String:
	var n: String = r.name
	match g:
		"frueh": return "Zweimal zu früh losgefahren." if selbst else "%s ist zweimal zu früh losgefahren." % n
		"sturz": return "Du lagst auf der Straße." if selbst else "%s ist gestürzt." % n
		"panne": return "Dein Moped ist liegen geblieben." if selbst else "%s ist liegen geblieben." % n
		"wollte": return "Du hast aufgegeben." if selbst else "%s hat aufgegeben." % n
		"zeit": return "" if ergebnis_da() else "Die Zeit passt nicht. Der Lauf zählt nicht."
		"leitung": return "Die Verbindung hat gefehlt. Niemand zahlt."
		"beide": return "Niemand zahlt."
	if ich.z.has("gesamt") and geg.z.has("gesamt"):
		var dr := float(geg.z.reaktion) - float(ich.z.reaktion); var de := float(geg.z["m%d" % int(r.lang)]) - float(ich.z["m%d" % int(r.lang)]); if dr * de < 0.0 and dr * (dr + de) > 0.0: return "Entschieden hat die Reaktion an der Ampel."
	return ""
func ergebnis_da() -> bool: return ich.z.has("gesamt") and geg.z.has("gesamt")
func _schluss_hud(ok: bool) -> void:
	if _hud.is_empty(): return
	var m := _missionen(); if m and m.current is Dictionary and m.current.get("quelle", "") == "rennen": m.current = {}
	var h := _hud; _hud = {}; Events.mission_ended.emit(h, ok)
func _ende_takt(b: Node3D, v: float, dt: float) -> void:
	_ende_t += dt; if buehne.ort != "" and (_ende_t > 2.0 and absf(v) < 5.0 or _ende_t > 14.0): buehne.ab()
	if is_instance_valid(gegner) and (_ende_t > 14.0 and gegner.ort_().distance_to(b.global_position) > 60.0): gegner.queue_free(); gegner = null
	_stand = _stand or absf(v) < 3.0; if _ende_t > 30.0 or _stand and absf(v) > 7.0 and _ende_t > 3.0: _schliesse(); return          # wer wegfährt, hat genug gesehen
	var an := InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); var neu := an and not _taste and not Game.f_belegt(); _taste = an; if neu and _ende_t > .6: nochmal()
## Revanche: gleiche Strecke, gleicher Einsatz, Spuren getauscht. Beide müssen wollen
func nochmal() -> void:
	if ph != "ende" or noch_ich or r.get("allein", false): return
	var g := _nochmal_grund(); if g != "": sag("Revanche", g, "warn"); return
	if r.solo: var q := r.duplicate(); allein(q.gegner, q.ort, q.lang, q.einsatz); return
	noch_ich = true; klang("ui_klick"); an_wirt({t = "rennen", tu = "nochmal", hoch = 1, r = r.r})
func _nochmal_grund() -> String: var alt := ph; ph = ""; var g := warum_nicht(int(r.einsatz)); ph = alt; return g
func zettel_zu() -> void: if ph == "ende": _schliesse()
func _schliesse() -> void:
	if ph == "ende" and not r.is_empty() and not r.solo and net and net.online and not r.get("zu", false): r.zu = true; an_wirt({t = "rennen", tu = "raus", r = r.r, warum = "wollte"})
	if ph == "ende" or ph == "" and not r.is_empty(): _aufraeumen()
## Die eine Stelle, an der alles wieder normal wird
func _aufraeumen() -> void:
	_kam_aus(); _schluss_hud(false); _zone_weg()
	if is_instance_valid(buehne): buehne.ab()
	if is_instance_valid(gegner): gegner.queue_free()
	gegner = null; ph = ""; r = {}; geg = {}; ich = null; ergebnis = {}; warnung = ""; noch_ich = false; noch_er = false; _solo_n = 0; _plan_t0 = INF; _wach = 0.0; _f_t = 0.0

# ------------------------------------------------------------------ Wo es losgeht: an der Startlinie
func _orte(dt: float) -> void:
	var b: Variant = Game.player; if not is_instance_valid(b) or not is_inside_tree(): return
	_ort_t -= dt
	if _ort_t <= 0.0: _ort_t = .25; _ort_schau(b)
	var an := InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); var neu := an and not _taste and not Game.f_belegt(); _taste = an
	if neu and _zone != "" and _ui() and not _ui().offen() and _ui().zone == "drag": oeffne()
func oeffne(d := {}) -> void: var u := _ui(); if u: _schliesse(); u.oeffne("rennen", d if not d.is_empty() else {ort = _zone if Strecken.DRAG.has(_zone) else "", nr = 0})
func _ort_schau(b: Node3D) -> void:
	var p := Vector2(b.global_position.x, b.global_position.z); var neu := ""; var frei: bool = not Game.zu_fuss() and absf(b.st.speed) < 2.0 and not b.st.crashed and warum_nicht() == ""; var nah := ""; var ne := 160.0
	for o: String in Strecken.DRAG: if p.distance_to(Strecken.DRAG[o].von) < 200.0: var e := p.distance_to(warteplatz(o)); if e < ne: ne = e; nah = o
	if frei and ne < 6.0: neu = nah          # nur am Startplatz. Neben einem Freund bleibt F beim Absteigen (online stehen sie dauernd nebeneinander); gefragt wird dort ueber Handy oder Rundenliste
	_marke_zeigen(nah if ph == "" and not Game.zu_fuss() else "")
	if neu == _zone: return
	_zone_weg(); _zone = neu; if neu == "": return
	Events.zone_entered.emit("drag", {name = "Drag Race", titel = Strecken.titel(neu), text = "", aktion = "Drag Race", quelle = "rennen"})
func _zone_weg() -> void: if _zone != "": _zone = ""; Events.zone_left.emit("drag")
## Die Startplätze für die große Karte (missions.gd karte())
func karte() -> Array: return Strecken.DRAG.keys().map(func(o: String) -> Dictionary: return {id = "drag:" + o, name = "Drag Race, " + Strecken.titel(o), art = "mission", symbol = "flagge", pos = warteplatz(o), farbe = Color("#ffd400"), wichtig = true, reise = false, zone = ""})
static var _wp := {}
static func warteplatz(o: String) -> Vector2:
	if not _wp.has(o): _wp[o] = Strecken.punkt(o, -7.0, Strecken.rand_breite(o, -7.0) - .9)
	return _wp[o]
func _marke_zeigen(o: String) -> void:
	if o == _marke_ort and (o == "" or is_instance_valid(_marke)): return
	if is_instance_valid(_marke): _marke.queue_free()
	_marke = null; _marke_ort = o; if o == "" or DisplayServer.get_name() == "headless": return
	_marke = load("res://scripts/jobs/marker.gd").make("rennen", Color("#ffd400"), "Drag Race"); _marke.radius = 1.9; _marke.kegel = 2; add_child(_marke); var q := warteplatz(o); _marke.global_position = Vector3(q.x, Strecke.hoehe(q), q.y)
