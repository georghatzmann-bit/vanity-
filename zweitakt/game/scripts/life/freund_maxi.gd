extends "res://scripts/life/freund.gd"
## MAXI und seine Schwalbe. Sie steht irgendwo am Strassenrand und will nicht anspringen. Wer anhaelt und hilft (F), dem laeuft er eine Runde hinterher, bis sie wieder ausgeht.
## ABLAUF (fuehrt der Gastgeber, allein man selbst): weg -> steht (tritt vergeblich an) -> hilft (h = Spieler, a = Handgriff) -> an (zwei Tritte, laeuft, steigt auf) -> wartet -> faehrt -> aus (rollt an den Rand) -> weg
##   zustand {p Phase, o Nummer in ORTE, h Helfer, a Handgriff (maxi_hilfe.gd ARTEN), n zaehlt jede Hilfe, e [x, z, Gier] wo er zuletzt steht} · unterwegs {f = [x, z, Gier, m/s, Motor]} achtmal je Sekunde ohne Sicherung
## Wer hilft, kann jederzeit aufhoeren: Lauftaste, Springen oder F (_will_weg). Dann gibt es kein Geld, Maxi steht wieder da, und beim naechsten Mal ist es derselbe Handgriff
## Nichts haengt: jede Phase hat eine Hoechstzeit. Wer hilft, bekommt auf seinem eigenen Rechner Geld, jedes fuenfte Mal ein Teil.
## Pruefstaende: dev/test_freunde_ort.gd (Plaetze), dev/test_maxi.gd (Ablauf), dev/maxi_studio.gd (Bilder)
const Strecke := preload("res://scripts/jobs/strecke.gd"); const Sfx := preload("res://scripts/audio/sfx.gd"); const AufAb := preload("res://scripts/bike/auf_ab.gd")
const Gang := preload("res://scripts/life/freund_gang.gd"); const Figur := preload("res://scripts/life/freund_figur.gd"); const Fahrer := preload("res://scripts/life/freund_fahrer.gd"); const Hilfe := preload("res://scripts/life/maxi_hilfe.gd"); const Mitfahrer := preload("res://scripts/net/mitfahrer.gd")
## [x, z, Gier in Grad, Strasse]: rechts neben der Fahrbahn, frei, eben, weg von Kreuzungen und geparkten Autos (gesucht und geprueft mit dev/test_freunde_ort.gd)
const ORTE := [[-32.9, 1063.3, -78.0, "Mühlweg"], [488.0, 890.8, -67.0, "Leonberger Straße"], [-214.7, 652.7, 16.0, "Schulstraße"], [-393.7, 932.6, -108.0, "Parkstraße"], [299.9, 781.5, -58.0, "Blumenstraße"],
	[-863.0, 287.6, -140.0, "Pforzheimer Straße"], [43.1, 455.6, 74.0, "Sonnenstraße"], [-365.9, 1368.1, 122.0, "Hausener Straße"], [398.9, 304.7, 140.0, "Am Flachter Pfad"], [-437.5, 552.5, 81.0, "Jahnstraße"], [-25.6, 95.0, 175.0, "Dickenbergstraße"]]
const AUSSEHEN := {jacke = "#3f5d4a", hose = "#39424f", helm = "#d8cfae", helm2 = "#7c2f27", helm_art = "jet", handschuhe = "#2b2723"}
const FARBE := {lack = "#7fa7a0"}
const AUF := "Aufhören"; const D_AN := 13.0; const TEILE := ["krz_race", "ket_verst", "luf_schaum", "kol_sport", "kpf_plan", "zue_elek", "ver_19", "dae_sport", "spi_muschel", "len_polster", "rei_spar", "lic_led"]
const PEDAL := Vector3(-.225, .118, .150)          ## Trittflaeche am Kickstarter
const STAND := Vector3(-.45, 0, .27)               ## hier steht er beim Treten, links neben dem Moped
const VORN := Vector3(-.66, 0, -.72)               ## hier wartet er, wenn du links hinten an der Kette bist

var z := {p = "weg", o = 0, h = 0, a = "kerze", n = 0, e = []}; var wach := false
var fahrer := Fahrer.new(); var figur: Node3D; var hilfe: RefCounted; var n: Node3D
var _pt := 0.0; var _pause := 0.0; var _t := 0.0; var _send := 0.0; var _sag_t := 3.0; var _tag := -1; var _allein := false; var _start := Vector2.ZERO; var _weg_s := 1100.0; var _zieh := 0
var _lt := 0.0; var _bild_p := ""; var _k_t := 0.0; var _k_nr := 0; var _wink := 0.0; var _kw := 0.0; var _lade: Array = []; var _ziel: Node3D; var _los := false; var _sitz := false; var _stufe := 0; var _angemeldet := ""; var _treten := false; var _brief := -1.0; var _brief_t := ""
class Spaet extends Node:          ## laeuft nach dem Moped: der Kickstarter gehoert in diesem Bild uns
	var tu: Callable
	func _init(c: Callable) -> void: tu = c; process_priority = 40
	func _process(dt: float) -> void: tu.call(dt)
var _spaet: Spaet

func bereit() -> void:
	saetze = {
		tritt = ["Komm schon...", "Jetzt aber!", "Spring an, du Kiste!", "Noch einer. Nur noch einer.", "Ey, gestern ging sie noch!", "Bitte. Einmal. Für mich.", "Mein Bein fällt gleich ab.", "Na los, Mädel!", "Eins, zwei... nee.", "Sie hat gehustet! Hast du gehört?", "Das war fast!", "Ich schwör, gleich läuft sie."],
		flucht = ["Heilige Zündkerze!", "So ein Mist!", "Ach Menno!", "Verflixte Kiste!", "Das gibt's doch nicht!", "Ich schieb sie in den Bach. Echt jetzt.", "Himmel, Zwirn und Zylinder!", "Boah, nee.", "Sechzig Jahre alt und immer noch bockig.", "Ich kauf mir ein Fahrrad.", "Alter Schwede, ist das nervig!", "Ich hab doch erst getankt! Glaub ich."],
		winkt = ["Ey! Halt mal kurz an!", "Hallo? Hilfe? Bitte?", "Hey, du! Hast du kurz Zeit?", "Stopp, stopp, stopp! Ich brauch dich!", "Du kommst wie gerufen!", "Kannst du mal gucken? Sie geht nicht an.", "Bruder, rette mich!", "Hier! Hier drüben!"],
		wieder = ["Na, dich schickt der Himmel. Wieder.", "Ja, ich schon wieder. Frag nicht.", "Rate mal, was los ist.", "Lach nicht. Hilf mir.", "Mein Lieblingsmechaniker!", "Es ist nicht das, wonach es aussieht. Doch, ist es."],
		vorbei = ["Ja, danke auch!", "Schon gut, ich hab ja nur zwei Beine!", "Fahr ruhig. Ich steh hier gern.", "Tschüss dann!", "Kein Stress, ich wohn jetzt hier."],
		kerze = ["Guck mal nach der Kerze. Die ist bestimmt schwarz.", "Kerze raus, putzen, Kerze rein. Du kannst das.", "Ich glaub, die Kerze ist zu."],
		sprit = ["Da steht noch mein Kanister. Gieß mal rein!", "Tank leer? Kann nicht sein. Oder doch.", "Nimm den Kanister, ist schon Gemisch."],
		kette = ["Die Kette ist runter. Schon wieder.", "Es hat gerasselt, dann war Ruhe.", "Heb mal die Kette drauf, ich halt fest."],
		kabel = ["Da hängt ein Kabel. Gehört das so?", "Das Zündkabel ist ab, oder?", "Ich glaub, da fehlt der Funke."],
		dabei = ["Sieht gut aus!", "Du hast echt Ahnung.", "Pass auf deine Finger auf.", "Ich hätt's genauso gemacht. Fast.", "Riecht nach Zweitakt. Herrlich.", "Mach ruhig, ich zahl den Döner.", "Das hab ich in einem Video gesehen. Glaub ich.", "Ich halt den Lenker. Wichtiger Job."],
		an = ["SIE LÄUFT!", "Jaaa! Hör dir das an!", "Boah, du bist ein Genie!", "Ring ding ding! Läuft!", "Ich hab nie dran gezweifelt!", "Alter, wie geil!"],
		vor = ["Fahr vor, ich komm mit!", "Los, eine Runde! Ich häng mich dran.", "Steig auf, wir drehen eine Runde!", "Komm, bevor sie wieder ausgeht!", "Fahr du vor, meine Bremsen sind eh Deko."],
		fahrt = ["Wuhuu!", "Vollgas! Also fünfzig!", "Sie rennt wie neu!", "Merkst du den Fahrtwind? Ich schon!", "Nicht so schnell, die ist alt!", "Das ist Freiheit, Mann!", "Hörst du das Rasseln? Ich auch nicht.", "Links ist frei! Glaub ich!", "Einmal bis zum Mond, bitte!", "Ich riech uns noch in zwei Stunden."],
		rast = ["Fahren wir noch, oder parken wir jetzt?", "Ich lass sie an. Sicher ist sicher.", "Hör mal, wie schön sie tuckert.", "Worauf warten wir?", "Weiter? Bevor sie es sich anders überlegt.", "Pause ist auch mal schön.", "Im Stand ist sie echt sparsam."],
		schade = ["Kein Ding. Ich probier's allein weiter.", "Okay, dann nicht. Ich bin ja noch hier.", "Keine Zeit? Versteh ich.", "Halb geholfen ist auch geholfen. Fast."],
		aus = ["Nee. Nee nee nee. Nein!", "Oh. Da war's wieder.", "Und... aus.", "Das war der Motor. Der ist jetzt still.", "Tja. Schön war's.", "Hat sich gelohnt, oder?"],
		tschau = ["Fahr ruhig weiter, ich krieg das hin.", "Danke dir! Ich lass sie kurz abkühlen.", "Passt schon, ich ruf jemanden an. Dich zum Beispiel.", "Bis zum nächsten Mal. Also bis morgen.", "Geh ruhig, ich red nochmal mit ihr."],
		dank = ["Hier, für ein Spezi. Danke, Mann!", "Mehr hab ich nicht dabei. Danke!", "Kauf dir einen Döner davon.", "Ehrenmann. Hier, nimm.", "Steck ein, hast du verdient."],
		teil = ["Fünfmal gerettet! Das Teil hier ist für dich.", "Hab noch was in der Garage gefunden. Deins!", "Du brauchst das mehr als ich."],
		najib = ["Kennst du Najib? Hinterm Mäcces, nachts. Der hat Sachen...", "Wenn du was Besonderes suchst: nachts hinterm Mäcces, frag nach Najib.", "Sag Najib, Maxi schickt dich. Nachts, hinterm Mäcces."],
		post = ["Danke nochmal für heute! Sie steht schon wieder. Aber schön.", "Ey du bist ein Held. Bin gut heimgekommen. Geschoben.", "Meine Mutter sagt danke. Ich auch.", "Hab die Schwalbe geputzt. Jetzt geht sie sauber nicht an.", "Falls du mich morgen am Rand siehst: Überraschung."]}
	z.o = _erster(); _pause = 4.0; _ziel = Node3D.new(); _ziel.name = "Hilfe"; add_child(_ziel); fahrer.quer = -.9

# ================================================================ Wo, wann
func ort() -> Vector3:
	var p := Vector2(ORTE[z.o][0], ORTE[z.o][1]) if z.p in ["weg", "steht", "hilft", "an", "wartet"] else fahrer.ort; return Vector3(p.x, Strecke.hoehe(p), p.y)
func da() -> bool: return z.p != "weg"
func _platz(i: int) -> Vector2: return Vector2(ORTE[i][0], ORTE[i][1])
func _richtung(i: int) -> Vector2: var w := deg_to_rad(float(ORTE[i][2])); return -Vector2(sin(w), cos(w))
func _erster() -> int: return posmod(kern.tag() * 5 + int(fach().get("geholfen", 0)) * 7 + 3, ORTE.size())
## Naechster Platz: jeden Tag und nach jeder Hilfe ein anderer, nie gerade vor jemandes Nase
func _naechster_platz() -> int:
	var i := posmod(kern.tag() * 5 + int(z.n) * 7 + _zieh * 7 + 3, ORTE.size())
	for k in ORTE.size():
		var j := (i + k * 5) % ORTE.size(); if j == int(z.o) and int(z.n) > 0: continue
		if float(kern.naechster(Vector3(_platz(j).x, 0, _platz(j).y)).d) > 230.0: return j
	return -1

# ================================================================ Fuehren
func takt(dt: float) -> void:
	_t += dt; if kern.fuehrt(): _fuehre(dt)
	elif z.p == "faehrt" or z.p == "aus": fahrer.zeig(dt)
	if hilfe and not geladen: _hilfe_weg()
	if geladen: _lade_weiter(); if is_instance_valid(n): _zeig(dt)
	if _brief > 0.0: _brief -= dt; if _brief <= 0.0: kern.handy(wer, _brief_t)
func _setze(p: String, dazu := {}) -> void: var d := z.duplicate(true); d.p = p; d.merge(dazu, true); _pt = 0.0; kern.zustand(wer, d)
func _nah() -> Dictionary: var o := ort(); return kern.naechster(o)
func _fuehre(dt: float) -> void:
	_pt += dt; wach = z.p in ["hilft", "an", "wartet", "faehrt", "aus"]; _sag_t -= dt
	match z.p:
		"weg":
			if _pt < _pause: return
			var j := _naechster_platz(); if j < 0: _pt = _pause - 5.0; _zieh += 1; return
			_tag = kern.tag(); _setze("steht", {o = j, h = 0, e = []})
		"steht":
			var na: Dictionary = _nah(); if _tag != kern.tag() and float(na.d) > 260.0: _zieh += 1; _pause = 2.0; _setze("weg"); return
			if float(na.d) < 24.0 and _sag_t <= 0.0: _sag_t = randf_range(5.5, 9.0); sagt("tritt" if randf() < .6 else "flucht", 2.4)
		"hilft":
			var o: Variant = kern.spieler().get(int(z.h)); var gut: bool = o != null and Vector2((o as Vector3).x - _platz(z.o).x, (o as Vector3).z - _platz(z.o).y).length() < 7.0
			if not gut: _pt += dt * 6.0
			if _pt > 40.0: _doch_nicht()
			elif gut and _sag_t <= 0.0: _sag_t = randf_range(4.0, 5.5); sagt("dabei", 2.4)
		"an":
			if _pt > D_AN or _pt > 8.6 and geladen and _stufe == 5: fahrer.steh(_platz(z.o), _richtung(z.o)); fahrer.an = true; _start = _helfer_ort(); _setze("wartet"); _sag_t = .6
		"wartet":
			if _sag_t <= 0.0: _sag_t = 11.0; sagt("vor", 3.0)
			var h := _helfer_ort(); var weit := h.distance_to(_platz(z.o)); var faehrt := h != Vector2.INF and weit > 8.5 and weit < 60.0
			if faehrt or _pt > 45.0 or h == Vector2.INF: _losfahren(not faehrt)
		"faehrt": _fahren(dt)
		"aus":
			var war := fahrer.steht(); fahrer.takt(dt); _sende(dt)
			if fahrer.steht() and not war: _setze("aus", {e = [snappedf(fahrer.ort.x, .01), snappedf(fahrer.ort.y, .01), snappedf(atan2(-fahrer.dir.x, -fahrer.dir.y), .001)]}); _pt = 0.0; _sag_t = 3.2
			elif fahrer.steht():
				if _sag_t <= 0.0: _sag_t = 9999.0; sagt("tschau" if randf() < .7 or int(z.n) < 2 else "najib", 3.4)
				if _pt > 12.0 and float(_nah().d) > 130.0 or _pt > 420.0 and float(_nah().d) > 45.0: _pause = randf_range(150.0, 300.0); _setze("weg")
func _helfer_ort() -> Vector2: var o: Variant = kern.spieler().get(int(z.h)); return Vector2((o as Vector3).x, (o as Vector3).z) if o != null else Vector2.INF
func _losfahren(allein: bool) -> void:
	_allein = allein; fahrer.steh(_platz(z.o), _richtung(z.o)); fahrer.an = true; fahrer.quer = .9 if allein else 0.0; _weg_s = randf_range(900.0, 1500.0); _alt = Vector2.INF; _tempo = 0.0
	if allein:          # keiner faehrt vor: ein Stueck allein die Strasse hinunter
		var bes := PackedVector2Array(); for k in 4:
			var j := posmod(int(z.o) + 3 + k * 2, ORTE.size()); var r: Dictionary = Strecke.route(_platz(z.o) + _richtung(z.o) * 8.0, _platz(j)); var p: PackedVector2Array = r.get("pts", PackedVector2Array())
			if p.size() > 2 and (bes.is_empty() or (p[1] - p[0]).dot(_richtung(z.o)) > (bes[1] - bes[0]).dot(_richtung(z.o))): bes = p
		if bes.size() > 2: fahrer.linie(Strecke.gleich(bes, 2.0), 42.0); _weg_s = randf_range(350.0, 600.0)
		else: _setze("aus", {e = [_platz(z.o).x, _platz(z.o).y, deg_to_rad(float(ORTE[z.o][2]))]}); fahrer.aus(); return
	else: fahrer.folge(9.0)
	_setze("faehrt"); _sag_t = 5.0
var _alt := Vector2.INF; var _tempo := 0.0; var _rollt_t := 0.0; var _steht_t := 0.0; var _noch := false          ## _noch: die letzte Hilfe wurde abgebrochen, es ist noch derselbe Handgriff
## Abgebrochen oder der Helfer ist weg: alles wieder wie vorher
func _doch_nicht() -> void: _noch = true; _setze("steht", {h = 0, n = maxi(0, int(z.n) - 1)}); _sag_t = 6.0
func _fahren(dt: float) -> void:
	var h := _helfer_ort(); if h != Vector2.INF and _alt != Vector2.INF: _tempo = lerpf(_tempo, minf(h.distance_to(_alt) / maxf(dt, .001), 25.0), 1.0 - exp(-dt * 4.0))
	_alt = h; fahrer.takt(dt, h, _tempo); _sende(dt); _rollt_t = _rollt_t + dt if fahrer.v > 3.0 else 0.0; _steht_t = _steht_t + dt if fahrer.v < .5 else 0.0
	# Fahrtsprueche nur, wenn er wirklich faehrt. Steht ihr laenger herum, fragt er ab und zu, wie es weitergeht
	if _rollt_t > 1.5: _sag_t = minf(_sag_t, 12.0)
	if _rollt_t > 1.5 and _sag_t <= 0.0: _sag_t = randf_range(9.0, 15.0); sagt("fahrt", 2.4)
	elif _steht_t > 7.0 and _sag_t <= 0.0: _sag_t = randf_range(20.0, 30.0); sagt("rast", 2.6)
	if fahrer.s > _weg_s or fahrer.fertig or _pt > 170.0 or not _allein and h == Vector2.INF: fahrer.aus(); _setze("aus", {e = []}); sagt("aus", 2.8)
func _sende(dt: float) -> void: _send -= dt; if _send <= 0.0 and kern.netz.online(): _send = .125; kern.eil(wer, {f = fahrer.paket()})
func wunsch(sp: int, art: String, _w: Variant) -> void:
	match art:
		"helfen":
			var o: Variant = kern.spieler().get(sp); if z.p != "steht" or o == null or Vector2((o as Vector3).x - _platz(z.o).x, (o as Vector3).z - _platz(z.o).y).length() > 7.0: return
			var j: int = Hilfe.ARTEN.find(str(z.a)); var a: String = Hilfe.ARTEN[posmod(j + (1 + randi() % 2 if int(z.n) > 0 and not _noch else 0), 4)]; _noch = false
			_setze("hilft", {h = sp, a = a, n = int(z.n) + 1}); sagt(a, 3.0); _sag_t = 5.0
		"fertig": if z.p == "hilft" and int(z.h) == sp and _pt > 3.0: _setze("an")
		"abbruch": if z.p == "hilft" and int(z.h) == sp: _doch_nicht(); sagt("schade", 2.6)
func zustand() -> Dictionary:
	var d := z.duplicate(true); if z.p in ["faehrt", "aus"]: d.f = fahrer.paket()
	return d

# ================================================================ Neuer Zustand, ueberall
func nimm(d: Dictionary) -> void:
	if d.has("f") and not kern.fuehrt(): var l := _liste(d.f, 5); if l.size() == 5: fahrer.nimm(l)
	if not d.has("p"): return
	var p := str(d.p); if not p in ["weg", "steht", "hilft", "an", "wartet", "faehrt", "aus"]: return
	var war := str(z.p); z = {p = p, o = clampi(int(_zahl(d.get("o"))), 0, ORTE.size() - 1), h = int(_zahl(d.get("h"))), a = str(d.get("a", "kerze")) if str(d.get("a")) in Hilfe.ARTEN else "kerze", n = int(_zahl(d.get("n"))), e = _liste(d.get("e"), 3)}
	if p != war: _lt = 0.0
	if p in ["steht", "hilft", "an", "wartet"] and (p != "wartet" or war != "an"): fahrer.steh(_platz(z.o), _richtung(z.o)); fahrer.an = false
	if p == "wartet": fahrer.an = true
	if p == "aus" and not kern.fuehrt() and z.e.size() == 3 and war != "aus" and war != "faehrt": fahrer.steh(Vector2(z.e[0], z.e[1]), -Vector2(sin(z.e[2]), cos(z.e[2]))); fahrer.an = false
	if p == "aus" and kern.fuehrt() and not d.has("f") and fahrer.an: fahrer.aus()
	if p == "hilft" and war != "hilft": _hilfe_an()
	elif p != "hilft": _hilfe_weg()
	if war == "hilft" and p == "an" and int(z.h) == kern.netz.ich(): _dank()
static func _zahl(x: Variant) -> float: return float(x) if (x is float or x is int) and is_finite(float(x)) else 0.0
static func _liste(x: Variant, k: int) -> Array:
	if not x is Array or x.size() != k: return []
	var o := []; for q: Variant in x: if not (q is float or q is int) or not is_finite(float(q)) or absf(float(q)) > 4000.0: return []
	else: o.append(float(q))
	return o
## Nur beim Helfer: Geld, jedes fuenfte Mal ein Teil, spaeter eine Nachricht
func _dank() -> void:
	var f := fach(); f.getroffen = true; f.geholfen = int(f.get("geholfen", 0)) + 1; var k: int = f.geholfen; var j := get_tree().get_first_node_in_group("konto"); var euro := 10 + 5 * (randi() % 6); var fund := _teil() if k % 5 == 0 else []
	if fund.size() == 2:
		var b: String = fund[0]; var teil: String = fund[1]; var w := get_tree().get_first_node_in_group("economy"); if not Game.state.owned.has(b): Game.state.owned[b] = {}
		Game.state.owned[b][teil] = true; Events.toast.emit("Von Maxi: " + str(w.teil(teil).name), "Liegt in deiner Garage, passt an deine Simson.", "ok"); kern.sag_hier(wer, kern.satz(wer, "teil"), 3.4)
	else:
		if k % 5 == 0: euro = 60
		if j and j.has_method("buche"): j.buche(euro, "Maxi geholfen", "mission")
		else: Game.add_money(euro)
		kern.sag_hier(wer, kern.satz(wer, "dank"), 3.0)
	Game.save(); _brief = randf_range(200.0, 320.0); _brief_t = kern.satz(wer, "najib" if k == 2 or k % 4 == 0 else "post")
## [Moped, Teil]: zuerst fuers Moped, das du gerade faehrst, sonst fuer eins aus deiner Garage. Leer, wenn du keine Simson hast oder schon alles
func _teil() -> Array:
	var w := get_tree().get_first_node_in_group("economy"); if w == null: return []
	var l := [str(Game.state.get("current", ""))]; for b: String in Game.state.bikes: if not b in l: l.append(b)
	for b: String in l:
		if not Game.state.bikes.has(b): continue
		for t: String in TEILE:
			var p: Dictionary = w.teil(t); if not p.is_empty() and b in (p.get("fits", []) as Array) and not w.besitzt(t, b) and w.Satz.passt(t, Game.state.bikes[b]): return [b, t]
	return []
func aufraeumen() -> void: _hilfe_weg(); wach = false; _noch = false; z = {p = "weg", o = _erster(), h = 0, a = "kerze", n = 0, e = []}; _pt = 0.0; _pause = 4.0; _brief = -1.0

# ================================================================ Laden
func _cfg() -> Dictionary:
	var c: Dictionary = Game.stock_config("schwalbe"); for k: String in FARBE: if c.colors.has(k): c.colors[k] = FARBE[k]
	return c
func laden() -> void: _lade = Mitfahrer._wege(_cfg()); for p: String in _lade: if ResourceLoader.load_threaded_get_status(p) != ResourceLoader.THREAD_LOAD_IN_PROGRESS: ResourceLoader.load_threaded_request(p)
var _halte := []
func _lade_weiter() -> void:
	if is_instance_valid(n) or _los: return
	while not _lade.is_empty():
		match ResourceLoader.load_threaded_get_status(_lade[0]):
			ResourceLoader.THREAD_LOAD_LOADED: _halte.append(ResourceLoader.load_threaded_get(_lade[0])); _lade.pop_front(); return
			ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
			_: _lade.pop_front()
	n = (load("res://scripts/bike/bike.gd") as GDScript).new(); n.name = "Schwalbe"; add_child(n); n.set_remote(true); n.setup(_cfg()); fahrer.n = n; fahrer.zeichne(.016); n.remove_from_group("bike"); _bild_p = ""
	var r: Variant = n.get("rider"); if is_instance_valid(r) and r.has_method("aussehen"): r.aussehen(AUSSEHEN)
	figur = Figur.new(); figur.name = "Maxi"; add_child(figur); if is_instance_valid(r): figur.nimm(r, Gang.new())
	_spaet = Spaet.new(_nach_moped); add_child(_spaet)
func entladen() -> void:
	_hilfe_weg(); _melde_f(""); _halte.clear(); _lade.clear(); fahrer.n = null; _bild_p = ""; _sitz = false
	for k: Variant in [_spaet, figur, n]: if is_instance_valid(k): k.queue_free()
	_spaet = null; figur = null; n = null
func _melde_f(t: String) -> void: if t != _angemeldet: _angemeldet = t; kern.hilfe(t, _ziel, _abbruch if t == AUF else func() -> void: kern.wunsch(wer, "helfen"), 2.1)

# ================================================================ Bild
func X() -> Transform3D: return Transform3D(Basis(Vector3.UP, atan2(-fahrer.dir.x, -fahrer.dir.y)), n.global_position)
func _steht_da(o: Vector3, gi := 0.0) -> void: figur.stelle(_auf_boden(X() * o), X().basis.get_euler().y + gi); _sitz = false
func _auf_boden(p: Vector3) -> Vector3: p.y = figur.boden(p + Vector3.UP * .1); return p
## Sofort im Sattel (wer spaet dazukommt, sieht ihn gleich fahren)
func _sitzt() -> void:
	_sitz = true; var r: Node3D = figur.r; if figur.g.r == r: figur.g.greif = {}; figur.g.tritt_k = 0.0; figur.g.aus()
	r.top_level = false; r.transform = Transform3D.IDENTITY; r.set("gang", null); r.set("_stehend", false); r.set("_versetzt", false); r.set("_ab", false); r.set("_auf", 1.0)
func _zeig(dt: float) -> void:
	if not is_instance_valid(figur) or figur.r == null or figur.r.get("skel") == null: return
	_lt += dt; var neu: bool = _bild_p != str(z.p); var war := _bild_p; _bild_p = z.p; fahrer.zeichne(dt); n.collision_layer = 0 if z.p == "faehrt" else 8
	var g: RefCounted = figur.g; _wink = maxf(0.0, _wink - dt); _ziel.global_position = n.global_position
	match z.p:
		"steht":
			if neu:
				_kommt = war == "hilft"; _k_t = -randf_range(.6, 1.6); _k_nr = 0; _stufe = 0; _treten = false; _gest = -1; _wink = 13.0 if _kommt else _wink
				if not _kommt: _steht_da(STAND)
				elif figur.gestikuliert(): figur._ge_t = maxf(figur._ge_t, float(figur.GESTEN[figur._ge]) - .45)          # kein Daumen hoch mehr, wenn du aufhoerst: Arm in .45 s runter
			_melde_f("Maxi helfen"); if _kommt: _kommt_wieder(dt)
			else: _antreten(dt)
		"hilft":
			_melde_f(AUF if hilfe and int(z.h) == kern.netz.ich() else ""); if neu and war == "": _steht_da(STAND)
			_zusehen(dt)
		"an":
			if neu: _melde_f(""); _stufe = 0; if war == "": _steht_da(STAND)
			_springt_an(dt)
		"wartet", "faehrt":
			if neu: _melde_f(""); if not _sitz and not war == "an" or war == "an" and figur.g.r != null: _sitzt()
			_sitz = true; if z.p == "wartet": fahrer.st.rpm = 1500.0 + 2600.0 * pow(maxf(0.0, sin(_lt * 1.7)), 6.0)
		"aus": _geht_aus(dt, neu, war)
	if figur.g.r != null: figur.takt(dt)
## Du hast aufgehoert: er geht zurueck an seinen Platz neben dem Kickstarter und macht dort weiter
var _kommt := false
func _kommt_wieder(dt: float) -> void:
	_halten(0.0, dt); figur.g.ruhe(); figur.schau(X() * Vector3(-.1, .55, -.25)); if _hl + _hr > .04 and _lt < 1.0: return
	var zi := _auf_boden(X() * STAND); var gi: float = X().basis.get_euler().y; var d := Vector2(zi.x - figur.global_position.x, zi.z - figur.global_position.z).length()
	if d > .10 and _lt < 4.0:
		if figur.ziel == Vector3.INF: figur.geh(zi, 1.2)
	elif not figur.geht() or _lt > 4.5:
		figur.dreh(gi); if absf(wrapf(figur.gier - gi, -PI, PI)) > .12 and _lt < 6.0: return
		_kommt = false; _k_t = -randf_range(.6, 1.6)
		if d > .12: _steht_da(STAND)
## Lange Reihe: Fuss aufs Pedal, zwei bis vier Tritte, runter, schimpfen, Stirn wischen, von vorn. Kommt jemand, winkt er dazwischen
func _antreten(dt: float) -> void:
	var g: RefCounted = figur.g; var na: Dictionary = _nah(); var nah: float = na.d; _k_t += dt; g.ruhe()
	if _wink <= 0.0 and nah < 26.0 and nah > 2.2 and not _treten and _k_t < 0.0 and _stufe == 0:
		_wink = 13.0; _stufe = 1; _k_t = -3.6; figur.geste("winken"); if kern.fuehrt(): sagt("winkt" if int(z.n) == 0 and int(fach().get("geholfen", 0)) == 0 else "wieder", 2.8); _sag_t = 6.0
	var zu: float = X().basis.get_euler().y; if _stufe == 1 and nah < 40.0: var d: Vector3 = na.ort - figur.global_position; zu += clampf(wrapf(atan2(-d.x, -d.z) - zu, -PI, PI), -1.1, 1.1) * .75
	figur.dreh(zu)
	if nah < 22.0 and _k_t < 0.0: figur.schau(na.ort + Vector3.UP * 1.3)
	else: figur.schau(X() * Vector3(-.1, .55, -.25))
	if _k_t >= 0.0: _tritte(2 + int(z.n + _k_nr) % 3, false, dt); return
	_treten = false; _halten(clampf(1.0 - _wink + 9.6, 0.0, 1.0) if _stufe == 1 else 1.0, dt)
	if _stufe == 1 and _k_t > -.6: _stufe = 0
var _hl := 0.0; var _hr := 0.0; var _haelt := {}
## Linke Hand am Griff, rechte auf der Bank. Braucht eine Geste die Hand, laesst sie erst weich los
func _halten(k: float, dt: float, rechts := 1.0) -> void:
	var g: RefCounted = figur.g; var x := X(); var ge: String = figur._ge; _hl = move_toward(_hl, 0.0 if ge in ["jubel", "schimpfen", "angst", "lachen"] else k, dt * 2.8); _hr = move_toward(_hr, k * rechts if ge in ["", "lachen"] else 0.0, dt * 2.8)
	if _hl > .02:
		var st: Node3D = n.visual.marker("ik_hand_l"); var gl: Vector3 = st.global_position if st else x * Vector3(-.236, 1.036, -.173); _haelt.l = true; var gb := x.basis * Basis(Vector3.UP, -float(n.visual._bis_anschlag(float(fahrer.st.steer))))
		g.greif.l = {x = Gang.griff("l", gl + gb * Vector3(-.012, .010, 0), gb * Vector3(.10, -.45, -.88), gb * Vector3(0, -.9, .35)), k = smoothstep(0.0, 1.0, _hl), f = "lenker", pol = Vector3(-.8, -.45, .4)}
	elif _haelt.has("l"): g.greif.erase("l"); _haelt.erase("l")
	if _hr > .02: _haelt.r = true; g.greif.r = {x = Gang.griff("r", x * Vector3(-.050, .826, .235), x.basis * Vector3(.35, -.06, -.93), x.basis * Vector3(0, -1, 0)), k = smoothstep(0.0, 1.0, _hr), f = "offen", pol = Vector3(.7, -.5, .4)}
	elif _haelt.has("r"): g.greif.erase("r"); _haelt.erase("r")
## Tritte ab _k_t = 0: Fuss hoch .55 s, je Tritt 1.0 s, Fuss runter .5 s
const TR := 1.02; const HEB := .60
func _tritte(wie_oft: int, klappt: bool, dt: float) -> void:
	_treten = true; _halten(1.0, dt); var g: RefCounted = figur.g; var u := _k_t; var ende := HEB + TR * wie_oft
	g.tritt_k = smoothstep(0.0, HEB * .9, u) * (1.0 - smoothstep(ende, ende + .5, u)); var kw := 0.0; g.hub = 0.0; g.wucht = 0.0
	if u > HEB and u < ende:
		var i := int((u - HEB) / TR); var w := fposmod(u - HEB, TR); var hoch := smoothstep(0.0, .34, w); var runter := smoothstep(.34, .52, w); var los := smoothstep(.62, .98, w); kw = runter * (1.0 - los); g.hub = .045 * hoch * (1.0 - runter) - .055 * runter * (1.0 - los); g.wucht = runter * (1.0 - los)
		if w > .34 and i != _k_ton: _k_ton = i; Sfx.go("kick", X() * Vector3(-.2, .35, .1)); if klappt and i == wie_oft - 1: _lauf = true
	_kw = kw * 1.12
	if u >= ende + .5:
		_treten = false; _k_ton = -1; g.tritt_k = 0.0; _kw = 0.0; _k_nr += 1; _k_t = -randf_range(4.2, 6.5)
		if not klappt: figur.geste(["schimpfen", "stirn", "schimpfen", "lachen"][_k_nr % 4])
var _k_ton := -1; var _lauf := false
func _nach_moped(_dt: float) -> void:
	if not is_instance_valid(n) or not n.get("visual"): return
	var v: Node3D = n.visual; var k: Node3D = v.kn.get("kickstarter"); if k == null: return
	v._kick = 0.0; if z.p in ["steht", "an"]: k.basis = (v._ruhe.kickstarter as Transform3D).basis * Basis(Vector3.RIGHT, _kw)
	var ru: Transform3D = v._ruhe.kickstarter; figur.g.pedal = (k.get_parent() as Node3D).global_transform * ru * (Basis(Vector3.RIGHT, _kw) * PEDAL)
	if hilfe and hilfe.dreh_rad != 0.0: var w: Node3D = v.kn.get("wheel_r"); if w: w.basis = w.basis * Basis(Vector3.RIGHT, hilfe.dreh_rad)
## Er haelt den Lenker und schaut zu. Bist du an der Kette, macht er Platz
func _zusehen(dt: float) -> void:
	var g: RefCounted = figur.g; g.ruhe(); _treten = false; g.tritt_k = move_toward(g.tritt_k, 0.0, dt * 2.5); _kw = 0.0; var h := _helfer(); var links: bool = z.a in ["kette", "sprit"]; figur.schau(h + Vector3.UP * (.8 if h != Vector3.INF else 0.0) if h != Vector3.INF else X() * Vector3(0, .5, 0))
	if links:
		_halten(0.0, dt); if _hl + _hr > .04: return
		var zi := _auf_boden(X() * VORN); if Vector2(zi.x - figur.global_position.x, zi.z - figur.global_position.z).length() > .10 and figur.ziel == Vector3.INF: figur.geh(zi, 1.2)
		elif not figur.geht(): figur.dreh(X().basis.get_euler().y + PI * .80)
	else: figur.dreh(X().basis.get_euler().y - .25); _halten(1.0, dt, 0.0); fahrer.einschlag = -.62 if _hl > .6 else 0.0          # er haelt den Lenker und dreht ihn weg, damit du mit dem Kopf an den Tunnel kommst
	if fmod(_lt, 6.5) > 4.0 and not figur.gestikuliert() and links and _lt > 4.0 and int(_lt / 6.5) != _gest: _gest = int(_lt / 6.5); figur.geste(["daumen", "stirn", "lachen"][_gest % 3])
var _gest := -1
func _helfer() -> Vector3: var o: Variant = kern.spieler().get(int(z.h)); return o if o != null else Vector3.INF
## 0 hingehen, 1 zwei Tritte, 2 jubeln, 3 an den Platz zum Aufsteigen, 4 aufsteigen, 5 sitzt
func _springt_an(dt: float) -> void:
	var g: RefCounted = figur.g; var r: Node3D = figur.r; var gi: float = X().basis.get_euler().y; _gest = -1; g.ruhe()
	match _stufe:
		0:
			_halten(0.0, dt); var zi := _auf_boden(X() * STAND); var d := Vector2(zi.x - figur.global_position.x, zi.z - figur.global_position.z).length(); if d > .10 and figur.ziel == Vector3.INF and _lt < 2.4: figur.geh(zi, 1.45)
			elif not figur.geht() or _lt > 2.6: figur.dreh(gi); if absf(wrapf(figur.gier - gi, -PI, PI)) < .12 or _lt > 3.0: _stufe = 1; _k_t = 0.0; _k_ton = -1; _lauf = false; if d > .10: _steht_da(STAND)
		1:
			figur.schau(X() * Vector3(-.1, .55, -.25)); _k_t += dt; _tritte(2, true, dt); if _lauf and not fahrer.an: fahrer.an = true; if kern.fuehrt(): sagt("an", 2.8); _sag_t = 99.0
			if not _treten: _stufe = 2; _k_t = 0.0; figur.geste("jubel"); figur.schau(_helfer() + Vector3.UP * 1.4 if _helfer() != Vector3.INF else Vector3.INF)
		2: _halten(0.0, dt); _k_t += dt; if _k_t > 1.8: _stufe = 3; _k_t = 0.0; figur.ruecke(_auf_boden(X() * Vector3(-.62, 0, .34)), .75); figur.schau_weg()
		3:
			_k_t += dt; figur.dreh(gi - AufAb.GIER)
			if _k_t > .9 and absf(wrapf(figur.gier - gi + AufAb.GIER, -PI, PI)) < .25 or _k_t > 1.6: _aufsitzen()
		4: _k_t += dt; if float(r.get("_auf")) >= 1.0 or _k_t > 2.4: _stufe = 5; _sitzt(); r.emote("daumen")
func _aufsitzen() -> void:
	var r: Node3D = figur.r; var g: RefCounted = figur.g; g.greif = {}; _haelt.clear(); _hl = 0.0; _hr = 0.0; g.beuge = 0.0; if r.auf_ab == null: r.auf_ab = AufAb.new(r)
	r.auf_ab.seite = -1.0; _boden_am_platz(); r.auf_ab.merke(); g.aus(); r.aufsteigen(1.45); _stufe = 4; _k_t = 0.0; _sitz = true
## So hoch ist der Boden links neben dem Moped, im Rahmen von auf_ab.gd: der kippt an einer Steigung mit dem Moped mit. Mit X() (immer waagerecht) sprang das Becken dort bis 7 cm
func _boden_am_platz() -> void: var p := _auf_boden(X() * Vector3(-.62, 0, .34)); figur.r.auf_ab.boden_y = (figur.r.auf_ab.rahmen().affine_inverse() * p).y
## Motor aus, ausrollen, dann absteigen und den Kopf schuetteln
func _geht_aus(dt: float, neu: bool, war: String) -> void:
	var r: Node3D = figur.r; if neu: _melde_f(""); _stufe = 0; _k_t = 0.0; if war == "": _steht_da(STAND); _stufe = 3
	if _stufe == 0 and neu and not _sitz: _sitzt()
	if neu and _stufe == 0: Sfx.go("falschluft", n.global_position, -4.0); Sfx.go("abstellen", n.global_position)
	match _stufe:
		0: if fahrer.v < .05: _k_t += dt; if _k_t > 1.5: _stufe = 1; _k_t = 0.0; r.absteigen(1.4); r.auf_ab.seite = -1.0; _boden_am_platz()
		1:
			_k_t += dt; if r.get("_stehend") or _k_t > 2.6:
				var p: Vector3 = r.global_position; p.y = figur.boden(p + Vector3.UP * .1); var gi: float = r.global_rotation.y; figur.global_position = p; figur.gier = gi; figur.g.an(r, p, gi, true); figur.steh(); _sitz = false; _stufe = 2; _k_t = 0.0; _hl = 0.0; _hr = 0.0; _haelt.clear(); figur.geste("schimpfen")
		2: _k_t += dt; figur.schau(n.global_position + Vector3.UP * .5); if _k_t > 2.8: _stufe = 3; _k_t = 0.0; figur.geste("stirn")
		3:
			_k_t += dt; var na: Dictionary = _nah(); figur.g.ruhe(); if float(na.d) < 25.0: figur.schau(na.ort + Vector3.UP * 1.3)
			else: figur.schau_weg()
			if _k_t > 7.0 and float(na.d) < 30.0: _k_t = -20.0; figur.geste("winken")

# ================================================================ Der Helfer
func _hilfe_an() -> void:
	_hilfe_weg(); if not geladen or not is_instance_valid(n): return
	hilfe = Hilfe.new(); _h_t = 0.0; _h_los = false; var ich: bool = int(z.h) == kern.netz.ich(); var ga: RefCounted = null
	if ich: ga = Game.fuss.gang if is_instance_valid(Game.fuss) else null
	elif kern.netz.online() and kern.netz.net.players.has(int(z.h)): var k: Variant = kern.netz.net.players[int(z.h)].knoten; if is_instance_valid(k) and k.get("fuss"): ga = k.fuss.gang
	if ga == null: hilfe = null; return
	hilfe.los(ga, n, z.a, self, Game.fuss if ich else null)
func _hilfe_weg() -> void:
	fahrer.einschlag = 0.0; if hilfe: fahrer.st.wheel_r = fposmod(fahrer.st.wheel_r + hilfe.dreh_rad, TAU); hilfe.schluss(); hilfe = null
func _process(_dt: float) -> void:
	if hilfe == null: return
	var ich: bool = int(z.h) == kern.netz.ich(); var ab: bool = not geladen or not is_instance_valid(n) or ich and (not is_instance_valid(Game.fuss) or Game.fuss.zustand != Game.fuss.Z.LAUFEN)
	if ab or hilfe.fertig:
		_hilfe_weg()
		if ich: kern.wunsch(wer, "abbruch" if ab else "fertig")
	elif ich and _will_weg(_dt): _abbruch()
	else: hilfe.takt()
## Will der Helfer aufhoeren? F, Springen oder eine Lauftaste. Die erste halbe Sekunde zaehlt nicht, und wer die Lauftaste noch vom Herkommen haelt, hat 1,2 s Zeit, sie loszulassen
var _h_t := 0.0; var _h_los := false
func _will_weg(dt: float) -> bool:
	_h_t += dt; var u := get_tree().get_first_node_in_group("ui"); if not Game.fuss.b.input_enabled or u and (bool(u.offen()) or u.dialog_offen()): return false
	var w := absf(Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)) > .5; for k: StringName in [&"gas", &"bremse", &"links", &"rechts"]: w = w or InputMap.has_action(k) and Input.get_action_strength(k) > .5
	if not w: _h_los = true
	return _h_t > .5 and (w and (_h_los or _h_t > 1.2) or Input.is_action_just_pressed(&"interagieren") or InputMap.has_action(&"springen") and Input.is_action_just_pressed(&"springen"))
func _abbruch() -> void: if hilfe: _hilfe_weg(); _melde_f(""); kern.wunsch(wer, "abbruch")
