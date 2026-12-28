extends "res://scripts/life/freund.gd"
## FABIAN MIT LEINE. Er dreht mit seinem Hund eine feste Runde auf Gehwegen durch die Altstadt (data/fabian_wege.json), gruesst, redet, wartet, wenn der Hund schnuppert.
## Knallt es in der Naehe, duckt sich der Hund, versteckt sich hinter ihm oder reisst sich los und rennt in eine ruhige Ecke. Wer mag, hilft suchen; sonst kommt er von selbst zurueck. Ihm passiert nie etwas.
##   lage    pause (gerade nicht unterwegs) · runde · halt (Hund schnuppert) · plausch · kraul (Spieler nr streichelt) · schreck · versteck · weg · wieder (Hund ist zurueck)
##   h       nur bei weg: rennt · sitzt (in der Ecke) · ruhig (Spieler nr hockt daneben) · folgt (Spieler nr fuehrt ihn) · wartet · heim (laeuft allein zurueck)
## Gerechnet wird ueberall dasselbe: s = Meter auf der Runde, hp = Ort des Hundes. Entscheiden tut nur, wer kern.fuehrt(); jede Aenderung geht mit _setz() an alle, n zaehlt sie. Darum haengt nichts, wenn der Gastgeber geht.
## Dateien dazu: leine.gd (Seil), streicheln.gd (Haltung), gassi_wege.gd (Wege), fabian_worte.gd (was er sagt), hund.gd. Pruefen: dev/test_fabian.gd, dev/fabian_studio.gd
const Hund := preload("res://scripts/life/hund.gd")
const Leine := preload("res://scripts/life/leine.gd")
const Haltung := preload("res://scripts/life/streicheln.gd")
const Wege := preload("res://scripts/life/gassi_wege.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const Worte := preload("res://scripts/life/fabian_worte.gd")
const LAGEN := ["pause", "runde", "halt", "plausch", "kraul", "schreck", "versteck", "weg", "wieder"]; const HL := ["leine", "rennt", "sitzt", "ruhig", "folgt", "wartet", "heim"]
const TEMPO := 1.12; const VON := 8.0; const BIS := 22.0
const RENNT := 6.4; const TRABT := 2.7          ## m/s
const DUCKT := .10; const HINTER := .30; const REISST := .75          ## ab so viel Schreck
const RUHE_GROSS := 240.0                      ## nach dem Zurueckbringen hat er 360 s Ruhe; ein dicker Boeller reisst ihn schon wieder los, wenn davon noch so viel uebrig ist
const SELBST := 210.0                          ## nach so vielen Sekunden kommt er allein zurueck, wenn ihn keiner holt
const LEUTE_FARBEN := {jacke = "#6d2f2b", hose = "#2b3340", helm_art = "ohne", haut = "hell", haare = "braun"}
var lage := "pause"; var h := "leine"; var n := 0; var s := 0.0; var nr := 0; var mut := 1.0; var hp := Vector2.ZERO; var ziel := Vector2.ZERO; var flucht := 0; var dank := 0; var t := 0.0
var figur: Node3D = null; var hund: Node3D = null; var leine: Node3D = null; var wege := Wege.new()
var _faden := -1; var _platz: Node3D; var _stufe := 0; var _haende := {}; var _meine: RefCounted = null          ## Haltungen: Spielernummer -> streicheln.gd
var _weg := PackedVector2Array(); var _ws := 0.0; var _wv := 0.0; var _spur := PackedVector2Array(); var _seit := 0.0; var _art := ""
var _schreck := 0.0; var _nerv := 0.0; var _ruhe := 0.0; var _fern := 0.0; var _bis_halt := 30.0; var _pause := 0.0; var _runden := 0.0; var _dauer := 0.0; var _sende := 0.0; var _wort := {}; var _eigen_t := 300.0; var _eigen_tag := -1; var _erste := true
var _hilft := false; var _sagt_t := 0.0; var _ninja: Node = null; var _ninja_t := 0.0; var _schritt := {}; var _an := false; var _steh_t := 0.0; var _winsel := 3.0; var _zg := 0.0; var _text := ["", ""]; var _hin_t := 0.0; var _hin := []; var _druck_t := 0.0; var _ruf := 6.0; var _wer_half := 0; var _boden_t := 0.0; var _gruss_t := 0.0
var _uhr := 0.0; var _wink_t := 0.0; var _auto_o := Vector2.INF; var zufall := RandomNumberGenerator.new()

func bereit() -> void:
	saetze = Worte.S; zufall.randomize(); _platz = Node3D.new(); _platz.name = "Platz"; _platz.top_level = true; add_child(_platz); kern.knall.connect(_knall)
	_faden = WorkerThreadPool.add_task(wege.laden, false, "Fabians Wege")
func _exit_tree() -> void: if _faden >= 0: WorkerThreadPool.wait_for_task_completion(_faden); _faden = -1
func _wege_da() -> bool:
	if _faden >= 0 and WorkerThreadPool.is_task_completed(_faden): WorkerThreadPool.wait_for_task_completion(_faden); _faden = -1; s = zufall.randf() * wege.lang; hp = wege.punkt(s)
	return _faden < 0 and wege.da
func ort() -> Vector3:
	if is_instance_valid(figur): return figur.global_position
	var p := wege.punkt(s) if wege.da and _faden < 0 else Vector2(-90, 830); return Vector3(p.x, 0, p.y)
## Laeuft der Hund herum, bleibt alles geladen, solange der Spieler bei Fabian ODER beim Hund ist: dafuer reicht der grosse Umkreis des Kerns, die Ecken liegen hoechstens 200 m weg
func da() -> bool: return lage != "pause" and _faden < 0
func aufraeumen() -> void:
	_alle_los(); lage = "pause"; h = "leine"; nr = 0; _pause = 0.0; _erste = true; _schreck = 0.0; _ruhe = 0.0; _hilft = false; flucht = 0; _spur.clear(); _weg.clear(); _wort.clear(); _eigen_tag = -1

# ------------------------------------------------------------------ Zustand
func zustand() -> Dictionary: return {n = n, l = lage, h = h, s = snappedf(s, .01), nr = nr, m = snappedf(mut, .01), x = snappedf(hp.x, .01), z = snappedf(hp.y, .01), zx = snappedf(ziel.x, .01), zz = snappedf(ziel.y, .01), f = flucht, d = dank, t = snappedf(t, .1)}
static func _zahl(d: Dictionary, k: String, von: float, bis: float, sonst: float) -> float: var x: Variant = d.get(k); return clampf(float(x), von, bis) if (x is float or x is int) and is_finite(float(x)) else sonst
func nimm(d: Dictionary) -> void:
	if not _wege_da() or not str(d.get("l", "")) in LAGEN or not str(d.get("h", "")) in HL: return
	var nn := int(_zahl(d, "n", 0, 1e9, 0)); var neu: bool = nn != n or str(d.l) != lage or str(d.h) != h or _erste and not kern.fuehrt(); var s2 := _zahl(d, "s", 0, 1e5, s); var p := Vector2(_zahl(d, "x", -1500, 1500, hp.x), _zahl(d, "z", -2000, 2000, hp.y)); mut = _zahl(d, "m", 0, 1, mut); t = _zahl(d, "t", 0, 1e5, t)
	if not kern.fuehrt() or neu:
		var ab := wrapf(s2 - s, -wege.lang * .5, wege.lang * .5); s = fposmod(s + (ab if neu and absf(ab) > .8 or absf(ab) > 5.0 else ab * .25), wege.lang)
		if h != "leine" and hp.distance_to(p) > 2.5 and not neu:
			hp = p; if h in ["rennt", "heim"]: _weg_neu()
		elif h in ["rennt", "heim"] and not neu:          # auf demselben Weg: weich nachziehen statt springen
			var r := Wege.auf(_weg, _ws + .4) - Wege.auf(_weg, maxf(_ws - .4, 0.0)); if r.length() > .05: _ws = maxf(0.0, _ws + (p - hp).dot(r.normalized()) * .6)
	if not neu: return
	var alt := lage; var ah := h; var ad := dank; n = nn; lage = str(d.l); h = str(d.h); nr = int(_zahl(d, "nr", 0, 999, 0)); flucht = int(_zahl(d, "f", 0, 9, 0)); dank = int(_zahl(d, "d", 0, 1e6, 0)); ziel = Vector2(_zahl(d, "zx", -1500, 1500, 0), _zahl(d, "zz", -2000, 2000, 0))
	if h != "leine" and (ah == "leine" or hp.distance_to(p) > 1.5 or h in ["sitzt", "ruhig", "wartet"]): hp = p          # wo er sitzt, sitzt er bei allen: der Koerper laeuft den Rest hin
	_beginn(alt, ah, dank != ad and not _erste and alt == "weg" and lage == "wieder"); _erste = false
	if d.has("kx") and not kern.fuehrt(): Sfx.go("knall", Vector3(_zahl(d, "kx", -1500, 1500, 0), ort().y + 1.0, _zahl(d, "kz", -2000, 2000, 0)), 6.0, .8)
## Nur der Gastgeber (allein: man selbst)
func _setz(l: String, hl := "leine", wer_ := 0, z := Vector2.ZERO, danke := 0) -> void:
	var d := zustand(); d.n = n + 1; d.l = l; d.h = hl; d.nr = wer_; d.t = 0.0; if z != Vector2.ZERO: d.zx = z.x; d.zz = z.y
	d.f = flucht; d.d = dank + danke; if _auto_o != Vector2.INF: d.kx = _auto_o.x; d.kz = _auto_o.y; _auto_o = Vector2.INF
	_sende = 1.0; kern.zustand(wer, d)
## Auf jedem Rechner: was beim Wechsel einmal passiert
func _beginn(alt: String, ah: String, dank_neu: bool) -> void:
	var ich: int = kern.netz.ich(); _nerv = 0.0; _art = ""; if h in ["rennt", "heim"]: _weg_neu()
	if h == "folgt" and ah != "folgt" and ah != "wartet": _spur = PackedVector2Array([hp])
	if lage == "weg" and alt != "weg":
		_spur.clear(); _winsel = 2.5; _ruf = 5.0; _hilft = false
		if figur: figur.geste("schimpfen")
		var d := Vector2(kern._ich_ort().x - hp.x, kern._ich_ort().z - hp.y).length(); var f := fach()
		if d > 34.0 and d < 420.0 and kern.frei() and int(f.get("handy_tag", -1)) != kern.tag() and bool(f.get("getroffen", false)): f.handy_tag = kern.tag(); kern.handy(wer, kern.satz(wer, "handy")); _hilft = true
	if lage == "wieder":
		if figur: figur.geste("jubel")
		if _hilft and nr != ich and Vector2(kern._ich_ort().x - hp.x, kern._ich_ort().z - hp.y).length() > 60.0: kern.handy(wer, kern.satz(wer, "handy_da"))
		_hilft = false
	if dank_neu and nr == ich: _belohnung()
	if h == "rennt" and ah in ["ruhig", "sitzt", "folgt"] and ich in _nahe_leute(16.0): Events.toast.emit("Zu laut oder zu schnell", "Er ist ein Stück weiter gelaufen. Geh langsam hin.", "suche")
	if hund: _hund_haltung()
	_hinweise()
func _nahe_leute(w: float) -> Array:
	var o := []; var l: Dictionary = kern.spieler()
	for q: int in l: if Vector2(l[q].x - hp.x, l[q].z - hp.y).length() < w: o.append(q)
	return o
func _belohnung() -> void:
	var f := fach(); f.gerettet = int(f.get("gerettet", 0)) + 1; f.freund = int(f.get("freund", 0)) + 2; var teil := {} if int(f.gerettet) % 4 != 0 else _teil()
	if not teil.is_empty():
		var bike := str(Game.state.get("current", "s51")); Game.state.get_or_add("owned", {}).get_or_add(bike, {})[teil.id] = true; load("res://scripts/bike/verschleiss.gd").vergiss(bike, teil.id); Events.toast.emit("Von Fabian: %s" % teil.name, "Liegt in deiner Garage.", "geschenk")
	else: var e := maxi(30 - 5 * flucht, 10) + (10 if int(f.freund) >= 6 else 0); Game.add_money(e); Events.toast.emit("%d € von Fabian" % e, "Weil du ihm den Hund zurückgebracht hast.", "geld")
	Game.save()
## Etwas Kleines fuers Moped, das gerade gefahren wird: passt sofort dran, hat er noch nicht, ist nichts mit Zylindergroesse. Ob das Geld dafuer reichen wuerde, ist egal
func _teil() -> Dictionary:
	var e := get_tree().get_first_node_in_group("economy"); if e == null: return {}
	var l := []
	for p: Dictionary in Game.catalog.get("parts", []):
		if not int(p.get("price", 0)) in range(8, 61) or p.has("groessen") or p.has("nur_an"): continue
		var x: Dictionary = e.pruefe(p.id); if not x.besitzt and (x.ok or x.grund.begins_with("Dir fehlen")): l.append(p)
	return l[zufall.randi() % l.size()] if l.size() else {}

# ------------------------------------------------------------------ Wuensche der Spieler (nur Gastgeber)
func wunsch(sp: int, art: String, w: Variant) -> void:
	if not _wege_da() or lage == "pause": return
	var l: Dictionary = kern.spieler(); if not l.has(sp): return
	var p := Vector2(l[sp].x, l[sp].z); var zu_hund := p.distance_to(hp); var zu_ihm := p.distance_to(Vector2(ort().x, ort().z))
	match art:
		"kraul": if lage in ["runde", "halt", "plausch"] and zu_hund < 3.6: _dauer = 9.0; _setz("kraul", "leine", sp)
		"auf":
			if lage == "kraul" and nr == sp: _setz("runde"); _spaeter("streicheln_ende", .4)
			elif h == "ruhig" and nr == sp: _setz("weg", "sitzt")
		"reden": if lage in ["runde", "halt", "plausch"] and zu_ihm < 4.0: _dauer = 7.0; _setz("plausch", "leine", sp); sagt("reden", 4.0)
		"hilf": if lage == "weg" and zu_ihm < 4.0: _wer_half = sp; sagt("tipp" if t < 60.0 or zufall.randf() < .5 else "noch_weg", 4.0)
		"hocke": if h in ["sitzt", "wartet"] and zu_hund < 3.6: _setz("weg", "ruhig", sp)
		"knall":
			if w is Array and w.size() == 3 and (w[0] is float or w[0] is int) and (w[1] is float or w[1] is int) and (w[2] is float or w[2] is int) and Vector2(w[0], w[1]).distance_to(p) < 30.0: _erschrick(Vector2(w[0], w[1]), clampf(float(w[2]), 0.0, .2))

# ------------------------------------------------------------------ Knall
func _knall(o: Vector3, st: float, _w: String) -> void: if kern.fuehrt() and lage != "pause" and _wege_da(): _erschrick(Vector2(o.x, o.z), st)
func _ninja_knall(st: float) -> void:
	var p: Node3D = Game.player; if st < .25 or not is_instance_valid(p) or lage == "pause" or Vector2(p.global_position.x - hp.x, p.global_position.z - hp.y).length() > 35.0: return
	if kern.fuehrt(): _knall(p.global_position, .15, "ninja")
	else: kern.wunsch(wer, "knall", [snappedf(p.global_position.x, .1), snappedf(p.global_position.z, .1), .15])
## Kracher (.3) braucht es mehrere hintereinander. Ein Dicker (.55) reisst ihn bis 22 m immer los, bis 35 m manchmal; der 50er (1.0) bis 40 m immer
func _erschrick(o: Vector2, st: float) -> void:
	var d := hp.distance_to(o); var w := st / (1.0 + pow(d / 45.0, 2.0)); var gross := st >= .5 and (d < (40.0 if st > .9 else 22.0) or d < 35.0 and zufall.randf() < .5); _schreck = minf(_schreck + w, 1.5)
	if lage == "weg":
		if h in ["sitzt", "ruhig", "folgt", "wartet"] and w > .12 or h == "heim" and w > .25: _flieh(o, d < 6.0 or gross)
		return
	if lage == "wieder": return
	if gross and _ruhe <= RUHE_GROSS: _schreck = maxf(_schreck, REISST); _los(o)
	elif _schreck >= REISST and _ruhe <= 0.0: _los(o)
	elif _schreck >= HINTER:
		_dauer = 6.0 + 4.0 * _schreck; if lage != "versteck": _setz("versteck"); _spaeter("versteck", 1.0)
	elif _schreck >= DUCKT and lage != "versteck":
		_dauer = 3.0 + 6.0 * _schreck; if lage != "schreck": _setz("schreck"); if zufall.randf() < .7: _spaeter("schreck", .8)
func _ecke(o: Vector2, von: float, bis: float) -> Vector2:
	var l := []; var mitte := (von + bis) * .36          # Luftlinie: die Wege in der Altstadt sind gut ein Drittel laenger
	for e in wege.ecken:
		var d := e.distance_to(hp); if d < von * .6 or d > bis or e.distance_to(o) < 18.0 or kern.naechster(Vector3(e.x, kern._ich_ort().y, e.y)).d < 9.0: continue
		l.append([absf(d - mitte) - .4 * e.distance_to(o) + zufall.randf() * 22.0, e])
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); var rest := Vector2.ZERO
	for i in mini(4, l.size()):          # Wege suchen kostet ein paar Millisekunden: nur, bis einer passt
		var la := Wege.laenge(wege.pfad(hp, l[i][1])); if la > von and la < bis * 1.3: return l[i][1]
		if la > 6.0 and rest == Vector2.ZERO: rest = l[i][1]
	return rest
func _los(o: Vector2) -> void:
	var e := _ecke(o, 38.0, 130.0); if e == Vector2.ZERO: _dauer = 9.0; _setz("versteck"); return
	flucht = 0; _wer_half = 0; mut = 0.0; _setz("weg", "rennt", 0, e); _spaeter("schimpfen", .7)
func _flieh(o: Vector2, muss := false) -> void:
	if flucht >= 3 and not muss: return                          # dann ist er muede und bleibt sitzen. Nur wenn es direkt neben ihm knallt, laeuft er immer ein Stueck
	var e := _ecke(o, 16.0, 70.0); if e == Vector2.ZERO: e = _ecke(o, 16.0, 130.0)
	if e == Vector2.ZERO: return
	flucht = mini(flucht + 1, 9); mut = 0.0; _setz("weg", "rennt", 0, e)

# ------------------------------------------------------------------ Takt
func takt(dt: float) -> void:
	if not _wege_da(): return
	t += dt; _uhr += dt; _schreck = move_toward(_schreck, 0.0, dt * .12); _ruhe = maxf(0.0, _ruhe - dt)
	if kern.fuehrt(): _denke(dt)
	_bewege(dt); _saetze_takt(dt)
	if not geladen: _zg = 0.0; return
	_zg += dt; if _stufe >= 5 and lage == "runde" and h == "leine" and _zg < .049 and kern._ich_ort().distance_squared_to(ort()) > 5600.0: return          # weiter als 75 m weg: Koerper, Hund und Leine 20-mal je Sekunde statt in jedem Bild
	var z := _zg; _zg = 0.0; _zeige(z)
func _denke(dt: float) -> void:
	_sende -= dt; if _sende <= 0.0 and kern.netz.online() and lage != "pause": _sende = .4 if h in ["rennt", "heim"] else 1.0; kern.netz.alle({w = wer, z = zustand()})
	var na: Dictionary = kern.naechster(ort()); var st: float = kern.stunde()
	match lage:
		"pause":
			_pause -= dt; if _pause <= 0.0 and st >= VON and st < BIS - .5 and (na.d > 90.0 or _erste): _runden = 0.0; _ruhe = maxf(_ruhe, 60.0); _bis_halt = 25.0; _erste = false; _setz("runde")
		"runde":
			_bis_halt -= dt * TEMPO; _runden += dt * TEMPO / wege.lang
			if na.d > 90.0 and (st >= BIS or st < VON - .5 or _runden > 2.0): _pause = zufall.randf_range(180, 420); _setz("pause"); return
			if _bis_halt <= 0.0:
				_bis_halt = zufall.randf_range(45, 80); _dauer = zufall.randf_range(5.5, 10.0); _setz("halt"); if zufall.randf() < .6: _spaeter("schnuppert", 2.2)
			elif na.d < 2.7 and _tempo(na.nr) < .6 and _steh_t > 1.2: _dauer = 12.0; _setz("plausch", "leine", na.nr); _spaeter("reden", 1.0)
			_steh_t = _steh_t + dt if na.d < 2.7 and _tempo(na.nr) < .6 and na.nr != _wort.get("satt", -1) else 0.0; if na.d > 9.0: _wort.erase("satt")
			_gruesse(na); _anderswo(dt, na, st)
		"halt": _gruesse(na); if t > _dauer: _setz("runde")
		"plausch": if t > _dauer or na.d > 4.5: _wort.satt = nr; _setz("runde")
		"kraul":
			if t > _dauer or not kern.spieler().has(nr) or not _zu_fuss(nr) or t > 4.0 and _bei(nr).distance_to(hp) > 2.6: _setz("runde"); _spaeter("streicheln_ende", .5)
		"schreck", "versteck": if t > _dauer and _schreck < DUCKT: _setz("runde")
		"wieder": if t > 7.4: _ruhe = 360.0; _bis_halt = 40.0; _setz("runde")
		"weg": _denke_weg(dt)
func _denke_weg(dt: float) -> void:
	_fern += dt; var l: Dictionary = kern.spieler(); var na: Dictionary = kern.naechster(Vector3(hp.x, kern._ich_ort().y, hp.y))
	if h != "rennt": for q: int in l: _schrittmesser(q)
	match h:
		"rennt": _fern = 0.0; if _ws >= Wege.laenge(_weg) - .05: _setz("weg", "sitzt")
		"sitzt":
			var zu := 0.0
			for q: int in l:
				var d := Vector2(l[q].x - hp.x, l[q].z - hp.y).length(); var v := _tempo(q)
				if _zu_fuss(q):
					if v > 3.0 and d < 9.0: zu = maxf(zu, 1.0 if d < 5.0 else .7)
				elif d < 22.0 and v > 1.5: zu = maxf(zu, 1.0)
			_nerv = clampf(_nerv + (zu * 1.5 if zu > 0.0 else -.5) * dt, 0.0, 1.0); if _nerv >= 1.0: _nerv = 0.0; _flieh(Vector2(na.ort.x, na.ort.z)); return
			if t > SELBST * (1.0 if _wer_half == 0 else 1.6) and na.d > 7.0 or t > SELBST * 3.0: _heim()
		"ruhig":
			var p := _bei(nr); if not l.has(nr) or not _zu_fuss(nr) or p.distance_to(hp) > 3.4: _setz("weg", "sitzt"); return
			if (float(_haende[nr].k) > .8 if nr == kern.netz.ich() and _haende.has(nr) else t > 2.8): mut = minf(mut + dt / 4.5, 1.0)
			if mut >= 1.0: _setz("weg", "folgt", nr)
		"folgt", "wartet":
			var p := _bei(nr); var gut: bool = l.has(nr) and _zu_fuss(nr); var d := p.distance_to(hp)
			if gut and p.distance_to(Vector2(ort().x, ort().z)) < 5.0 and hp.distance_to(Vector2(ort().x, ort().z)) < 6.5: mut = 1.0; _setz("wieder", "leine", nr, Vector2.ZERO, 1); _spaeter("danke", 1.4); return
			if h == "folgt":
				_dauer = _dauer + dt if not gut or d > 13.0 else 0.0; if _dauer > 2.5: _setz("weg", "wartet", nr)
			elif gut and d < 5.0: _dauer = 0.0; _setz("weg", "folgt", nr)
			elif t > 14.0 or not l.has(nr): _heim()
		"heim":
			if hp.distance_to(wege.punkt(s)) < 1.6 or _ws >= Wege.laenge(_weg) - .05: mut = 1.0; _setz("wieder"); _spaeter("selbst", 1.2)
func _heim() -> void: mut = .6; _setz("weg", "heim", 0, wege.punkt(s))
## Selten knallt irgendwo ein Auto, damit man das auch ohne eigene Boeller erlebt: hoechstens einmal am Tag, abends, nur wenn jemand in der Naehe ist und nichts anderes vorhat
func _anderswo(dt: float, na: Dictionary, st: float) -> void:
	if st < 16.0 or st > 21.0 or _eigen_tag == kern.tag() or na.d < 14.0 or na.d > 60.0 or _ruhe > 0.0 or not bool(fach().get("getroffen", false)): return
	_eigen_t -= dt; if _eigen_t > 0.0 or na.nr == kern.netz.ich() and not kern.frei(): return
	_eigen_t = zufall.randf_range(120, 420); _eigen_tag = kern.tag(); var a := zufall.randf() * TAU; var o := hp + Vector2(cos(a), sin(a)) * 34.0; Sfx.go("knall", Vector3(o.x, ort().y + 1.0, o.y), 6.0, .8); _auto_o = o; _schreck = REISST; _erschrick(o, 1.0)
func _gruesse(na: Dictionary) -> void:
	if na.d > (13.0 if not _zu_fuss(na.nr) else 7.0): return
	var jetzt := Time.get_ticks_msec(); if jetzt < int(_wort.get("g%d" % na.nr, 0)): return
	_wort["g%d" % na.nr] = jetzt + 170000; var f := fach(); var ich: bool = na.nr == kern.netz.ich();
	var st: float = kern.stunde(); var l: String = "gruss_moped" if not _zu_fuss(na.nr) else "gruss_kumpel" if ich and int(f.get("freund", 0)) >= 3 else ["gruss", "gruss_tag" if st < 14.0 else "gruss_abend" if st > 19.0 else "gruss"][zufall.randi() % 2]
	if ich and not bool(f.get("getroffen", false)) and _zu_fuss(na.nr): l = "neu"
	sagt(l, 3.6 if l != "neu" else 4.6)
func _bei(q: int) -> Vector2: var l: Dictionary = kern.spieler(); return Vector2(l[q].x, l[q].z) if l.has(q) else Vector2(1e5, 1e5)
func _knoten(q: int) -> Node3D: return kern.netz.net.players[q].knoten if q != kern.netz.ich() and kern.netz.online() and kern.netz.net.players.has(q) and is_instance_valid(kern.netz.net.players[q].knoten) else null
func _zu_fuss(q: int) -> bool:
	if q == kern.netz.ich(): return Game.zu_fuss()
	var k := _knoten(q); return k != null and k.get("fuss") != null and bool(k.fuss.an)
func _schrittmesser(q: int) -> void:
	var p := _bei(q); if not _schritt.has(q): _schritt[q] = [p, _uhr, 0.0]
	var a: Array = _schritt[q]; if _uhr - float(a[1]) >= .2: _schritt[q] = [p, _uhr, p.distance_to(a[0]) / (_uhr - float(a[1]))]
func _tempo(q: int) -> float: _schrittmesser(q); return float(_schritt[q][2]) if _schritt.has(q) else 0.0
func _spaeter(l: String, sek: float) -> void: _wort.satz = [l, sek]
func _saetze_takt(dt: float) -> void:
	if not kern.fuehrt(): return
	if _wort.has("satz"):
		_wort.satz[1] -= dt; if _wort.satz[1] > 0.0: return
		var l: String = _wort.satz[0]; _wort.erase("satz"); if l == "schimpfen" and lage == "weg" and kern.naechster(ort()).d < 30.0: _spaeter("bitte", 4.5)
		if l != "bitte" or lage == "weg": sagt(l, 3.6)
		return
	if lage == "weg" and h in ["sitzt", "rennt"]: _ruf -= dt; if _ruf <= 0.0: _ruf = zufall.randf_range(11, 19); sagt("rufen", 2.0)
	if lage == "kraul" and t > 2.6 and not _wort.get("k", 0) == n: _wort.k = n; sagt("streicheln", 3.4)

# ------------------------------------------------------------------ Bewegung, ueberall gleich gerechnet
func _weg_neu() -> void:
	_ws = 0.0; _wv = minf(t * 9.0, RENNT if h == "rennt" else TRABT); _weg = wege.pfad(hp, ziel)
	if _weg.is_empty() and h == "heim" and _spur.size() > 1: var r := _spur.duplicate(); r.reverse(); var w := wege.pfad(r[-1], ziel); r.append_array(w); _weg = r          # steht er jenseits der Strasse: denselben Weg zurueck, den er gekommen ist
	if _weg.is_empty(): _weg = PackedVector2Array([hp, ziel])
func _bewege(dt: float) -> void:
	match lage:
		"runde":
			var soll := TEMPO; if geladen and is_instance_valid(figur): var p := wege.punkt(s); var ab := Vector2(figur.global_position.x - p.x, figur.global_position.z - p.y).length(); if ab > 1.5: soll = 0.0
			if _an: soll = 0.0
			s = fposmod(s + soll * dt, wege.lang); hp = _leinenplatz()
		"weg":
			if h in ["rennt", "heim"]: _wv = move_toward(_wv, RENNT if h == "rennt" else TRABT, dt * 9.0); var ab := hp.distance_to(Vector2(hund.global_position.x, hund.global_position.z)) if geladen and is_instance_valid(hund) else 0.0; _ws += _wv * clampf(1.7 - ab * .55, 0.0, 1.0) * dt; hp = Wege.auf(_weg, minf(_ws, Wege.laenge(_weg)))
			elif h == "folgt":
				var p := _bei(nr); if p.x < 9e4:
					if _spur.is_empty() or _spur[-1].distance_to(p) > .7: _spur.append(p); if _spur.size() > 900: _spur.remove_at(0)
					var z := _folgeplatz(p); hp += (z - hp).limit_length(clampf(z.distance_to(hp) * 2.2, 0.0, 5.6) * dt)
		"kraul", "halt", "plausch", "schreck", "versteck": if geladen and hund: hp = Vector2(hund.global_position.x, hund.global_position.z)
func _leinenplatz() -> Vector2:
	var p := wege.punkt(s + .95); var r := wege.richtung(s + .95); var q := p + Vector2(-r.y, r.x) * (.42 + _seit * .6); return q if wege.sicht(p, q) else p
## Neben dem Spieler, sonst auf seiner Spur hinterher: wo er lang ist, kommt auch der Hund durch
func _folgeplatz(p: Vector2) -> Vector2:
	var k := _gier(nr); var q := p + Vector2(-cos(k), sin(k)) * .62 + Vector2(-sin(k), -cos(k)) * .30
	if hp.distance_to(q) < 5.0 and wege.sicht(hp, q): return q
	if hp.distance_to(p) < 1.5: return hp
	var b := 0; var d := INF
	for i in range(maxi(_spur.size() - 60, 0), _spur.size()): var e := _spur[i].distance_to(hp); if e <= d: d = e; b = i
	return _spur[mini(b + 1, _spur.size() - 1)] if d < .5 or b + 1 >= _spur.size() else _spur[b]
func _gier(q: int) -> float:
	if q == kern.netz.ich(): return Game.fuss.gier if is_instance_valid(Game.fuss) else 0.0
	var k := _knoten(q); return k.fuss._gier if k and k.get("fuss") != null else 0.0

# ------------------------------------------------------------------ Zu sehen
func laden() -> void: _stufe = 0
func entladen() -> void:
	_alle_los(); for k: Node3D in [figur, hund, leine]: if is_instance_valid(k): kern.hilfe("", k, Callable()); k.queue_free()
	figur = null; hund = null; leine = null; _meine = null; _stufe = 0; _text = ["", ""]
func _alle_los() -> void:
	for q: int in _haende: _haende[q].weg()
	_haende.clear(); if _meine: _meine.weg()
	if _hin_t > 0.0 or is_instance_valid(Game.fuss) and "fabian" in Game.fuss.halt: _lass_los()
## Ein Schritt je Bild, damit es beim Laden nicht ruckelt
func _baue() -> void:
	_stufe += 1; var p := wege.punkt(s); var r := wege.richtung(s); var y: float = Hoehe.hoehe(p)
	match _stufe:
		1:
			hund = Hund.baue(self); hund.process_priority = -5
			if h in ["rennt", "heim"]: r = Wege.auf(_weg, _ws + .6) - hp
			hund.setze(Vector3(hp.x, y, hp.y), atan2(-r.x, -r.y) if r.length() > .05 else 0.0)
		3: figur = kern.figur("Fabian", LEUTE_FARBEN, self); figur.stelle(Vector3(p.x, y, p.y), atan2(-r.x, -r.y)); _meine = Haltung.new(figur.g); _meine.hund = hund; hund.meide([[figur, .62]])
		5: leine = Leine.new(); leine.boden = _boden; add_child(leine); _hund_haltung(); _hinweise()
const Hoehe := preload("res://scripts/jobs/strecke.gd")
func _boden(x: float, z: float) -> float: var g: Variant = Game.world.sys.get("ground") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; return g.ground_y(x, z, figur.global_position.y + .6) if g and figur else Hoehe.hoehe(Vector2(x, z))
func _zeige(dt: float) -> void:
	if _stufe < 5: _baue(); return
	var ich: int = kern.netz.ich(); var i: Node3D = Game.ich(); _ninja_suche(dt); _gruss_t = maxf(0.0, _gruss_t - dt)
	_geht(dt); figur.takt(dt); _hund_bild(dt)
	# Haltungen: wer streichelt, wer haelt die Leine
	_meine.leine = "r" if h == "leine" and (_meine._l.r > .5 or hund.global_position.distance_to(figur.global_position) < 1.45) else "";          # er nimmt sie erst, wenn der Hund bei ihm ist
	_meine.kraul = lage == "wieder" and (_art == "kraul" or t > 4.5) and t < 6.6; var zu: Vector3 = hund.halsband() - _hand(_meine.gang, "r"); _meine.zug = zu.normalized() * leine.zug if _meine.leine != "" else Vector3.ZERO; _meine.takt(dt)
	var dran := nr if lage == "kraul" or h in ["ruhig", "folgt"] else 0
	if dran and not _haende.has(dran): var g := _gang(dran); if g: var q: RefCounted = Haltung.new(g); q.hund = hund; _haende[dran] = q
	for q: int in _haende.keys():
		var w: RefCounted = _haende[q]; var g := _gang(q); if g != w.gang or g == null: w.weg(); _haende.erase(q); continue
		w.kraul = q == dran and h != "folgt" and (q != ich or _hin_t < 0.0) and (q == ich or t > .7 and _bei(q).distance_to(hp) < 1.05); w.leine = "l" if q == dran and h == "folgt" else ""; w.zug = Vector3.ZERO; w.takt(dt); if q != dran and w.frei(): _haende.erase(q)
	_ich_takt(dt, dran == ich and h != "folgt")
	var hand := Vector3.INF; var vor := Vector3.DOWN
	if _meine.leine != "" and _meine._l.r > .5: var x: Transform3D = figur.g.hand_welt("r"); hand = x.origin; vor = -x.basis.x
	elif h == "folgt" and _haende.has(nr) and _haende[nr]._l.l > .5: var x: Transform3D = _haende[nr].gang.hand_welt("l"); hand = x.origin; vor = -x.basis.x
	leine.koerper = _kapseln(); leine.takt(dt, hand, _oese(hand, dt), vor); _draengeln()
	if h == "sitzt" or h == "wartet": _winsel -= dt; if _winsel <= 0.0: _winsel = randf_range(4.0, 7.5); hund.winsel()
	if is_instance_valid(i) and kern._ich_ort().distance_to(figur.global_position) < 6.0 and Game.zu_fuss() and not bool(fach().get("getroffen", false)): kern.kennt(wer)
	_hinweise()
func _hand(g: RefCounted, w: String) -> Vector3: return g.hand_welt(w).origin if g.r and is_instance_valid(g.r) and g.r.skel else figur.global_position + Vector3.UP
func _gang(q: int) -> RefCounted:
	if q == kern.netz.ich(): return Game.fuss.gang if Game.zu_fuss() else null
	var k := _knoten(q); return k.fuss.gang if _zu_fuss(q) and k.fuss.gang.r != null else null
## Das Halsband dreht sich mit dem Zug: Die Leine haengt an der Seite des Halses, die zur Hand zeigt, nicht unten durch den Hund hindurch
func _oese(hand: Vector3, dt: float) -> Vector3:
	var o: Vector3 = hund.halsband(); if not hund.has_method("bereit") or not hund.bereit(): return o
	var a: Vector3 = hund.leib.knochen_welt("hals1"); var ax: Vector3 = (hund.leib.knochen_welt("kopf") - a).normalized(); var m: Vector3 = a + ax * (o - a).dot(ax); var weit := m.distance_to(o) - .010
	var zu: Vector3 = (hand if hand != Vector3.INF else leine._p[leine.N - 2] + Vector3.DOWN * .2) - m; zu = (zu - ax * zu.dot(ax)).normalized(); _zur_hand = zu if _zur_hand == Vector3.ZERO else _zur_hand.slerp(zu, 1.0 - exp(-dt * 6.0)) if _zur_hand.dot(zu) > -.98 else zu; var r := (_zur_hand - ax * _zur_hand.dot(ax)).normalized(); return m + r * weit
var _zur_hand := Vector3.ZERO
## Koerper, durch die die Leine nicht geht: [Knochen, Punkt in Ruhelage, Knochen, Punkt, Halbmesser, Glieder am Halsband frei, zweite Achse darunter]. Masse aus dem Netz des Hundes
const HUNDEKAPSELN := [["becken", Vector3(0, .395, .40), "lende", Vector3(0, .400, .18), .100, 1], ["lende", Vector3(0, .400, .18), "brust", Vector3(0, .412, -.03), .100, 1, Vector3(0, .345, .15), Vector3(0, .325, -.01)], ["hals1", Vector3(0, .435, -.04), "hals2", Vector3(0, .555, -.150), .076, 1], ["kopf", Vector3(0, .610, -.20), "kopf", Vector3(0, .585, -.34), .062, 1]]
func _kapseln() -> Array:
	var o := []; if not hund.bereit(): return o
	var l: Node3D = hund.leib; for k: Array in HUNDEKAPSELN: o.append([l.knochen_welt(k[0], k[1]), l.knochen_welt(k[2], k[3]), k[4], k[5]] + ([l.knochen_welt(k[0], k[6]), l.knochen_welt(k[2], k[7])] if k.size() > 6 else []))
	var wer_: Array = []; if h == "leine": wer_.append(figur.g)
	if nr and (lage in ["kraul", "wieder"] or h == "folgt"): wer_.append(_gang(nr))
	for g: Variant in wer_:
		if g == null or not is_instance_valid(g.r) or not g.r.skel: continue
		var paar := []; var s: Skeleton3D = g.r.skel
		for x: String in ["l", "r"]:
			var p := []; for n_: String in ["thigh_", "calf_", "foot_"]: p.append((s.global_transform * s.get_bone_global_pose(s.find_bone(n_ + x))).origin)
			o.append([p[0], p[1], .085, 1]); o.append([p[1], p[2], .062, 1]); paar.append(p)
		if paar.size() == 2: o.append([paar[0][0], paar[0][1], .070, 1, paar[1][0], paar[1][1]]); o.append([paar[0][1], paar[0][2], .055, 1, paar[1][1], paar[1][2]])          # auch die Luecke zwischen den Beinen ist zu
	return o
## Fabian: geht die Runde, weicht aus, schaut zu dem, was gerade wichtig ist
func _geht(dt: float) -> void:
	var p := wege.punkt(s); var f: Vector3 = figur.global_position; var na: Dictionary = kern.naechster(f); var augen := Vector3.UP * 1.45; _an = false
	if Vector2(f.x - p.x, f.z - p.y).length() > 7.0: var r := wege.richtung(s); _neben(p, r); return
	match lage:
		"runde":
			_weiche(dt, f); var q := wege.punkt(s + 1.0); var r := wege.richtung(s + 1.0); q += Vector2(-r.y, r.x) * _seit
			var zh: Vector3 = hund.global_position - f; var vh := Vector2(zh.x, zh.z).dot(r); var im_weg: bool = h == "leine" and vh > 0.0 and vh < .75 and absf(Vector2(zh.x, zh.z).cross(r)) < .38 and (hund.tempo < .3 or Vector2(-sin(hund.gier), -cos(hund.gier)).dot(r) < .4)          # der Hund sitzt noch vor seinen Fuessen: kurz warten, bis er aufsteht
			_hund_weg = _hund_weg + dt if im_weg else 0.0; if im_weg and _hund_weg < 1.6: _an = true
			if _an: figur.steh()
			else: figur.geh(Vector3(q.x, f.y, q.y), 1.35)
			if na.d < 7.0 and _uhr > _wink_t: _wink_t = _uhr + 170.0; _gruss_t = 2.6; figur.geste("winken")
			if na.d < 7.0 and _gruss_t > 0.0: figur.schau(na.ort + augen)
			else: figur.schau_weg()
		"halt", "schreck", "versteck": figur.steh(); figur.schau(hund.global_position + Vector3.UP * .3)
		"plausch", "kraul":
			figur.steh(); var o := _knoten_ort(nr); figur.schau(o + augen if lage == "plausch" else hund.global_position + Vector3.UP * .5); var g := atan2(f.x - o.x, f.z - o.z); if absf(wrapf(g - figur.gier, -PI, PI)) > .7: figur.dreh(g)
		"wieder": figur.steh(); var o: Vector3 = hund.global_position; figur.schau(o + Vector3.UP * .5); if t < 1.3 or _meine.k < .3: figur.dreh(atan2(f.x - o.x, f.z - o.z))
		"weg":          # wartet und schaut sich um, geht ein paar Schritte hin und her
			var wo: Vector3 = na.ort; var da_: bool = na.d < 5.0
			if h == "folgt" and _knoten_ort(nr).distance_to(f) < 18.0:          # er sieht die beiden kommen
				wo = _knoten_ort(nr); da_ = true; if _wort.get("sieht", 0) != n: _wort.sieht = n; figur.geste("winken")
			if da_:
				figur.steh(); figur.schau(wo + augen); var g := atan2(f.x - wo.x, f.z - wo.z); if absf(wrapf(g - figur.gier, -PI, PI)) > .6: figur.dreh(g)
			elif fmod(t, 9.0) < 5.0: figur.steh(); figur.schau_weg()
			else:
				figur.schau_weg(); var q := wege.punkt(s + 2.2 * sin(floorf(t / 9.0) * 2.4)); figur.geh(Vector3(q.x, f.y, q.y), 1.3)
func _neben(p: Vector2, r: Vector2) -> void:
	figur.stelle(Vector3(p.x, Hoehe.hoehe(p), p.y), atan2(-r.x, -r.y)); if h == "leine": hp = _leinenplatz(); hund.setze(Vector3(hp.x, figur.global_position.y, hp.y), atan2(-r.x, -r.y))
	leine.neu(); _art = ""
func _knoten_ort(q: int) -> Vector3: var l: Dictionary = kern.spieler(); return l.get(q, figur.global_position)
## An Leuten und Mopeds vorbei: einen halben Meter zur Seite, passt das nicht, wartet er kurz
func _weiche(dt: float, f: Vector3) -> void:
	var r := wege.richtung(s + .6); var q := Vector2(-r.y, r.x); var p := wege.punkt(s); var soll := 0.0; var eng := false; var l: Array[Vector2] = []
	for a: Vector3 in kern.spieler().values(): l.append(Vector2(a.x, a.z))
	if is_instance_valid(Game.player) and Game.zu_fuss(): l.append(Vector2(Game.player.global_position.x, Game.player.global_position.z))
	var le: Variant = Game.world.sys.get("life") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; if le is Object and is_instance_valid(le) and is_instance_valid(le.get("passanten")): for x: Object in le.passanten.leute: l.append(Vector2(x.p.x, x.p.z))
	for a in l:
		var d := a - p; var vor := d.dot(r); var quer := d.dot(q); if vor < -.3 or vor > 3.2 or absf(quer) > 1.5: continue
		if absf(quer - soll) > .85: continue
		var gut := false
		for x: float in ([quer - .95, quer + .95] if quer > 0.0 else [quer + .95, quer - .95]):
			if absf(x) < 1.7 and wege.frei(p + r * 1.2 + q * x) and wege.sicht(p + r * vor, p + r * vor + q * x): soll = x; gut = true; break
		if not gut and vor < 1.3 and vor > .1: eng = true
	_an = eng; if eng and kern.fuehrt() and Time.get_ticks_msec() > int(_wort.get("durch", 0)): _wort.durch = Time.get_ticks_msec() + 25000; sagt("durch", 2.4)
	_seit = move_toward(_seit, soll, dt * .9); if f == Vector3.ZERO: return

func _hund_haltung() -> void: _art = ""
func _hund_soll(a: String) -> bool:
	if _art == a: return false
	_art = a; return true
func _hund_bild(dt: float) -> void:
	var re := Vector2(cos(figur.gier), -sin(figur.gier)) if h == "leine" else Vector2.ZERO; hund.meide([[figur, .62, re], [Game.fuss, .52]] if Game.zu_fuss() and is_instance_valid(Game.fuss) else [[figur, .62, re]])          # lieber rechts vorbei: da haelt er die Leine
	var y: float = hund.global_position.y; var o := Vector2(hund.global_position.x, hund.global_position.z); if o.distance_to(hp) > 6.0: hund.setze(Vector3(hp.x, y, hp.y), hund.gier); leine.neu(); _art = ""
	match lage:
		"runde":
			hund.beruhigt(1.0); var r := wege.richtung(s + .95); _stelle_platz(hp, atan2(-r.x, -r.y), dt); if _hund_soll("folge"): hund.folge(_platz, Vector3.ZERO)
		"halt": hund.beruhigt(1.0); if not _zu_nah() and (hund.art != "schnueffel" and hund.tempo < .1 or _hund_soll("schn")): hund.schnueffel()
		"plausch": hund.beruhigt(1.0); if not _zu_nah() and _hund_soll("sitz"): hund.sitz()
		"kraul": hund.beruhigt(1.0); if not _zu_nah() and _hund_soll("kraul"): hund.streichel(true)
		"schreck": hund.beruhigt(.35); if not _zu_nah() and _hund_soll("duck"): hund.duck()
		"versteck":
			hund.beruhigt(.1); _stelle_platz(Vector2(figur.global_position.x, figur.global_position.z), figur.gier, 1.0); if _hund_soll("versteck"): hund.versteck(_platz)
		"wieder":
			hund.beruhigt(1.0); if _art == "": var v: Vector3 = hund.global_position - figur.global_position; v.y = 0.0; _wo_hin = figur.global_position + (v.normalized() if v.length() > .1 else Vector3.FORWARD) * .88          # von der Seite, von der er kommt
			if t < 3.2 and _art in ["", "hin"] and Vector2(hund.global_position.x - _wo_hin.x, hund.global_position.z - _wo_hin.z).length() > .16 and (_art == "" or hund.art == "geh"):
				if _hund_soll("hin"): hund.geh(_wo_hin, 3.0)
			elif _art != "kraul" and t < 4.5 and absf(wrapf(_zu_ihm() - hund.gier, -PI, PI)) > .55:          # erst mit dem Kopf zu ihm drehen, dann setzen
				if _hund_soll("dreh"): hund.steh()
				hund.dreh(_zu_ihm())
			elif _hund_soll("kraul"): hund.streichel(true)
		"weg":
			match h:
				"rennt", "heim": hund.beruhigt(0.0 if h == "rennt" else .6); var r := Wege.auf(_weg, _ws + .4) - hp; _stelle_platz(hp, atan2(-r.x, -r.y) if r.length() > .05 else hund.gier, 1.0); if _hund_soll("folge"): hund.folge(_platz, Vector3.ZERO)          # der Punkt laeuft den Weg entlang, der Koerper mit
				"sitzt", "wartet":
					hund.beruhigt(clampf(.12 - _nerv * .12, 0.0, 1.0) if h == "sitzt" else .6)
					if o.distance_to(hp) > .7 and t < 4.0:
						if _hund_soll("folge"): hund.folge(_platz, Vector3.ZERO)
					elif _hund_soll("angst" if h == "sitzt" else "sitz"):
						if h == "sitzt": hund.duck()
						else: hund.sitz()
				"ruhig": hund.beruhigt(maxf(mut, .12)); if mut > .22 and _hund_soll("kraul"): hund.streichel(true)
				"folgt": hund.beruhigt(1.0); _stelle_platz(hp, _gier(nr), dt); if _hund_soll("folge"): hund.folge(_platz, Vector3.ZERO)
## Bleibt Fabian stehen, waehrend der Hund noch dicht an seinen Beinen vorbeilaeuft, geht der erst einen Schritt weiter, bevor er sich setzt
func _zu_nah() -> bool:
	if _art == "" and Vector2(hund.global_position.x - figur.global_position.x, hund.global_position.z - figur.global_position.z).length() < .72:
		_art = "platz"; var v: Vector3 = hund.global_position - figur.global_position; v.y = 0.0; _wo_hin = figur.global_position + (v.normalized() if v.length() > .05 else Vector3.RIGHT) * .95; hund.geh(_wo_hin, 1.6)
	return _art == "platz" and hund.art == "geh" and t < 2.5
func _zu_ihm() -> float: var d: Vector3 = hund.global_position - figur.global_position; return atan2(d.x, d.z)
## Nicht dahin, wo die Leine zum Hund laeuft: sonst geht sie durch den Arm
func _abseits(p: Vector2) -> bool: var k: Vector3 = hund.hand_ort(); var q := Vector2(k.x, k.z); return absf((p - q).angle_to(Vector2(figur.global_position.x, figur.global_position.z) - q)) > .95
func _stelle_platz(p: Vector2, g: float, dt: float) -> void: var a := lerp_angle(_platz.global_rotation.y, g, 1.0 - exp(-dt * 5.0)) if dt < 1.0 else g; _platz.global_transform = Transform3D(Basis(Vector3.UP, a), Vector3(p.x, hund.global_position.y, p.y))
# ------------------------------------------------------------------ Der eigene Spieler: hingehen, hinhocken, wieder aufstehen
func _ich_takt(dt: float, dran: bool) -> void:
	var z: Node3D = Game.fuss; if not is_instance_valid(z): return
	if not dran:
		if not _hin.is_empty(): _lass_los()
		return
	if _hin.is_empty():
		if _hin_aus == n: return
		if lage == "kraul" and t < 1.6 and (_art != "kraul" or hund.tempo > .1): return          # erst sitzt der Hund, dann weiss man, wo man sich hinhockt
		_hin = Haltung.platz(hund.hand_ort(), hund.gier, z.global_position, func(p: Vector2) -> bool: return wege.frei(p) and p.distance_to(Vector2(figur.global_position.x, figur.global_position.z)) > .55 and (h != "leine" or _abseits(p)), _umweg.bind(z.global_position)); _hin_t = 5.0; _hin_s = {}; _druck_t = -.4; if not "fabian" in z.halt: z.halt.append("fabian")
	if _hin_t > 0.0:
		_hin_t -= dt; var d: Vector3 = _hin[0] - z.global_position; d.y = 0.0; var w := d.length()
		if w > .30 and _hin_t > .5: z.fern = {weg = _um_beide(Vector2(z.global_position.x, z.global_position.z), Vector2(_hin[0].x, _hin[0].z)).normalized() * clampf(w * 1.4, .5, .95)}
		elif w > .6: _lass_los(); _hin_aus = n; kern.wunsch(wer, "auf")          # nicht hingekommen: lieber stehen bleiben als durch ihn hindurch rutschen
		else:
			z.fern = {}; z.tempo = 0.0; z.global_position += d.limit_length(dt * .8); var dg := wrapf(float(_hin[1]) - z.gier, -PI, PI); z.gier = wrapf(z.gier + clampf(dg * 7.0, -4.2, 4.2) * dt, -PI, PI); if w < .03 and absf(dg) < .06 or _hin_t <= 0.0: _hin_t = -1.0
	else:
		z.fern = {}; z.tempo = 0.0; var k: Vector3 = hund.hand_ort(); var gz := atan2(z.global_position.x - k.x, z.global_position.z - k.z) + .28; z.gier = lerp_angle(z.gier, gz, 1.0 - exp(-dt * 3.0))
		z.global_position += (k - Basis(Vector3.UP, z.gier) * Vector3(.15, 0, -.545) - z.global_position).slide(Vector3.UP).limit_length(dt * .35)          # der Hund rueckt etwas: mitgehen, die Hand bleibt am Kopf
	var w2 := false; for a: StringName in [&"gas", &"bremse", &"links", &"rechts"]: w2 = w2 or Input.is_action_pressed(a)
	_druck_t = _druck_t + dt if w2 or _druck_t < 0.0 else 0.0; if _druck_t > .3: _druck_t = -1.5; kern.wunsch(wer, "auf")
## Hingehen, ohne durch Fabian oder den Hund zu laufen: Richtung zum naechsten Punkt auf dem Weg aussen herum
func _um_beide(p: Vector2, z: Vector2) -> Vector2:
	var fo := Vector2(figur.global_position.x, figur.global_position.z); var ho := Vector2(hund.global_position.x, hund.global_position.z); var a: Array = Hund.herum(p, z, fo, UM_IHN, float(_hin_s.get("f", 0.0))); _hin_s.f = a[1]
	if float(a[1]) != 0.0: return a[0] - p
	var b: Array = Hund.herum(p, z, ho, .44, float(_hin_s.get("h", 0.0))); _hin_s.h = b[1]; return b[0] - p
## Kosten fuer einen Platz, zu dem man um ihn herum muesste
func _umweg(q: Vector2, von: Vector3) -> float:
	var p := Vector2(von.x, von.z); return .8 if float(Hund.herum(p, q, Vector2(figur.global_position.x, figur.global_position.z), UM_IHN)[1]) != 0.0 else 0.0
const UM_IHN := .58; var _hin_s := {}; var _hin_aus := -1; var _hund_weg := 0.0; var _wo_hin := Vector3.ZERO
func _lass_los() -> void:
	_hin = []; _hin_t = 0.0; var z: Variant = Game.fuss; if is_instance_valid(z) and "fabian" in z.halt: z.halt.erase("fabian"); z.fern = {}
## Niemand laeuft durch die beiden hindurch
func _draengeln() -> void:
	var z: Variant = Game.fuss; if not Game.zu_fuss() or not is_instance_valid(z) or not z.halt.is_empty(): return
	for q: Array in [[figur.global_position, .50], [hund.global_position, .34]]:
		var e := Vector2(z.global_position.x - q[0].x, z.global_position.z - q[0].z); var d := e.length(); if d < q[1] and d > .01 and absf(z.global_position.y - q[0].y) < 1.2: e = e / d * (q[1] - d) * .5; z.move_and_collide(Vector3(e.x, 0, e.y))
func _hinweise() -> void:
	if _stufe < 5 or not is_instance_valid(figur): return
	var ich: int = kern.netz.ich(); var a := ""; var b := ""
	if lage in ["runde", "halt", "plausch"]: a = "Mit Fabian reden" if not (lage == "plausch" and nr == ich and t < 4.0) else ""; b = "Hund streicheln"
	elif lage == "weg":
		a = "Beim Suchen helfen" if not _hilft else "Fabian fragen"; if h in ["folgt", "ruhig"] and nr == ich: a = ""
		if h in ["sitzt", "wartet"]: b = "In die Hocke gehen"
	if [a, b] == _text: return
	_text = [a, b]; kern.hilfe(a, figur, _druck_ihn, 1.9); kern.hilfe(b, hund, _druck_hund, 2.1)
func _druck_ihn() -> void:
	if lage == "weg": _hilft = true; kern.wunsch(wer, "hilf")
	else: kern.wunsch(wer, "reden")
func _druck_hund() -> void: kern.wunsch(wer, "hocke" if lage == "weg" else "kraul"); if lage != "weg": var f := fach(); if int(f.get("kraul_tag", -1)) != kern.tag(): f.kraul_tag = kern.tag(); f.freund = int(f.get("freund", 0)) + 1
## Die Ninja mit ihren Fehlzuendungen: audio/ninja_audio.gd meldet jeden Schuss selbst
func _ninja_suche(dt: float) -> void:
	_ninja_t -= dt; if _ninja_t > 0.0: return
	_ninja_t = 1.5; if is_instance_valid(_ninja) or not is_instance_valid(Game.player): return
	_ninja = Game.player.find_child("Ninjaklang", true, false); if _ninja and _ninja.has_signal("backfire") and not _ninja.backfire.is_connected(_ninja_knall): _ninja.backfire.connect(_ninja_knall)
## Fuer die Karte (ui/orte.gd): ungefaehr hier sitzt der Hund. Der Kreis liegt absichtlich daneben, das Winseln zeigt den Rest
func karte() -> Array:
	if not _hilft or lage != "weg" or h in ["folgt", "ruhig"]: return []
	var a := float(hash([n if h == "rennt" else n - 1, int(ziel.x)]) % 628) / 100.0; return [{id = "fabian_hund", name = "Hier irgendwo ist der Hund", art = "freund", symbol = "suche", pos = ziel + Vector2(cos(a), sin(a)) * 13.0, farbe = Color("#e8b339"), wichtig = true, reise = false, zone = "", umkreis = 27.0}]
