extends Node
## McDONALD'S FUER ALLE: wer wo sitzt, wer an welcher Saeule steht, Tischnummern, Bestellungen. mcd.gd legt den Knoten ab Spielstart an (auch wenn der Raum nicht geladen ist: der Gastgeber fuehrt den Stand, egal wo er gerade faehrt).
##   Allein und online ist es DERSELBE Weg: Man schickt einen Wunsch, der Gastgeber antwortet und sagt allen den neuen Stand. Allein ist man selbst der Gastgeber.
##   wunsch(was, d) -> spaeter Signal antwort(was, ja, d); nach jeder Aenderung Signal stand(d). Was es gibt, steht bei _tu().
##   lesen: platz_von(p) saeule_von(s) (0 frei, 1..8 Spieler, -1 Gast) · bestellungen() · meine() · ich() · fuehrt() · halter(s) -> [Nummern, vorderste zuerst]
##   nur Gastgeber: gast_platz(p, an) gast_saeule(s, an) · geliefert(n) darf jeder rufen, es zaehlt beim Gastgeber
## NACHRICHTEN: "mcdw" Spieler -> Gastgeber {k, w, d} · "mcda" Gastgeber -> dieser Spieler {k, w, ja, d} · "mcd" Gastgeber -> alle: ganzer Stand (unter 1500 Byte), bei jedem Wechsel und alle 3 s.
##   Zeiten immer als Rest in ms, eine gemeinsame Uhr gibt es nicht. Ein Wunsch wird so lange wiederholt, bis die Antwort da ist; der Gastgeber merkt sich seine letzten Antworten, dadurch zaehlt keiner doppelt.
## GELD bucht nur der eigene Rechner, erst wenn der Gastgeber Ja gesagt hat. Bezahltes, das nicht kam, steht in Game.state.mcd_offen {ct, n} und kommt zurueck (weggegangen, Festnahme, Absturz, Spielende).
## GEHT DER GASTGEBER, macht der naechste mit dem Stand weiter, den alle haben. Bricht die Runde ganz ab, behaelt jeder seinen Platz und sein Essen und ist wieder sein eigener Gastgeber.
signal antwort(was: String, ja: bool, d: Dictionary)
signal stand(d: Dictionary)
signal verloren(grund: String, ct: int)          ## Bestellung weg, Geld ist schon zurueck
const Paket := preload("res://scripts/net/paket.gd")
const Karte := preload("res://scripts/shop/mcd_karte.gd")
const St := {NUMMER = 1, BEZAHLT = 2, STEHT = 3, DA = 4, TRAEGT = 5}
const NACH := 20.0                               ## Sekunden vom Hinstellen der Nummer bis zum Essen (mcd_plaetze.json n_nach_hinstellen)
const SPAET := -8.0                              ## so viel spaeter gilt es als geliefert, auch wenn niemand Bescheid sagt
const MITTE := Vector2(480.9, -1203.8); const FERN := 60.0
const EILIG := {saeule = 4.0, platz = 2.5, nummer = 4.0, bezahlt = 6.0}          ## ohne Antwort nach so vielen Sekunden: nein. Alles andere wird wiederholt, bis es ankommt
const GEGEN := {saeule = "saeule_frei", platz = "auf", bezahlt = "storno", nummer = "storno"}
const RAUM_NR := 100                             ## Nummern: 101..199 Aufsteller, 201..299 Abholung an der Theke
var mcd: Node = null; var net: Node = null; var gaeste: Node = null
var n_nach := NACH
var _pl := {}; var _sa := {}; var _be: Array = []; var _halter := {}
var _k := 0; var _post: Array = []; var _neu := false; var _t := 0.0; var _suche := 0.0; var _war_wirt := true; var _war_an := false; var _ich := 1; var _letzte := {}; var _fern_t := 0.0; var _spiel: Variant = null; var _abhol := 0; var _gruss := 0.0

func _init() -> void: name = "McdNetz"; process_mode = Node.PROCESS_MODE_ALWAYS; add_to_group("mcd_netz")
func _ready() -> void: _halter_neu(); Events.busted.connect(func(_f: int) -> void: storniere("Die Polizei hat dich mitgenommen."))
const HALTER := 8                                ## Halter mit Aufstellern, einer je Bildschirm (vier Doppelsaeulen)
func _halter_neu() -> void:          # an jeder Seite sechs Aufsteller, die Zahlen gut gemischt. 122, 163 und 182 stehen auf dem Foto vorn
	_halter.clear(); var vorn := [163, 118, 182, 129, 122, 158, 148, 115]
	for i in HALTER: var l := [vorn[i]]; for k in range(1, 6): l.append(101 + (i * 6 + k * 37 + i * k * 11) % 99); _halter[i + 1] = l
	var da := {}; for i in range(1, HALTER + 1): for k in 6:
		var n: int = _halter[i][k]; while da.has(n): n = 101 + (n - 100) % 99
		da[n] = true; _halter[i][k] = n

# ------------------------------------------------------------------ Lesen
func ich() -> int: return _ich
func fuehrt() -> bool: return not _an() or bool(net.gastgeber)
func _an() -> bool: return is_instance_valid(net) and bool(net.online)
func platz_von(p: int) -> int: return _pl.get(p, 0)
func saeule_von(s: int) -> int: return _sa.get(s, 0)
func halter(s: int) -> Array: return _halter.get(s, [])
func bestellungen() -> Array: return _be
func mein_platz() -> int: return _wo(_pl, _ich)
func platz_des(wer: int) -> int: return _wo(_pl, wer)
func meine() -> Dictionary: return _von(_ich)
func nach_nr(n: int) -> Dictionary:
	for b: Dictionary in _be: if b.n == n: return b
	return {}
func _von(wer: int) -> Dictionary:
	for i in range(_be.size() - 1, -1, -1): if _be[i].wer == wer: return _be[i]
	return {}
static func _wo(d: Dictionary, wer: int) -> int:
	for k: int in d: if d[k] == wer: return k
	return 0
func _tisch(p: int) -> int:
	if p <= 0 or not is_instance_valid(mcd) or not mcd.has_method("platz"): return 0
	return int((mcd.platz(p) as Dictionary).get("tisch", 0))
## Naechster freier Platz am selben Tisch, 0 = keiner
func ersatz(p: int) -> int:
	var t := _tisch(p); if t == 0: return 0
	for q in range(1, 128): if q != p and _pl.get(q, 0) == 0 and _tisch(q) == t: return q
	return 0

# ------------------------------------------------------------------ Wuensche
func wunsch(was: String, d := {}) -> void:
	if was == "bezahlt" and not Karte.reicht(int(d.get("ct", 0))): antwort.emit.call_deferred(was, false, {grund = "geld", fehlt = Karte.fehlt(int(d.get("ct", 0)))}); return
	_k += 1
	if fuehrt(): var a := _tu(_ich, was, d); _antwort.call_deferred(was, bool(a.get("ja", false)), a, d); return
	var e := {k = _k, w = was, d = d, t = 0.0, seit = 0.0}; _post.append(e); _schicke(e)
## Ist so ein Wunsch noch unterwegs?
func wartet(was: String) -> bool: return _post.any(func(e: Dictionary) -> bool: return e.w == was)
func _schicke(e: Dictionary) -> void: e.t = 1.2; var d: Dictionary = (e.d as Dictionary).duplicate(); d.erase("ct"); net._an(1, {t = "mcdw", k = e.k, w = e.w, d = d})
func _antwort(was: String, ja: bool, a: Dictionary, d: Dictionary) -> void:
	if was == "bezahlt" and ja:
		var ct := int(d.get("ct", 0)); var o: Variant = Game.state.get("mcd_offen")
		if o is Dictionary and int(o.get("n", 0)) == int(a.get("n", -1)): pass          # zweimal gedrueckt oder Antwort doppelt: ist schon bezahlt
		elif not Karte.zahle(ct): wunsch("storno"); ja = false; a = {grund = "geld", fehlt = Karte.fehlt(ct)}
		else: Game.state.mcd_offen = {ct = ct, n = int(a.get("n", 0))}
	antwort.emit(was, ja, a)
func _aus(e: Dictionary) -> void:          # keine Antwort in der Zeit
	if GEGEN.has(e.w) and e.w != "nummer": wunsch(GEGEN[e.w])
	antwort.emit(e.w, false, {grund = "leitung"})
## Bestellung aufgeben, Geld zurueck, solange nichts auf dem Tisch steht
func storniere(grund: String) -> void:
	var b := meine(); if b.is_empty() or b.st >= St.DA: return
	wunsch("storno"); _zurueck(grund)
func _zurueck(grund: String) -> void:
	var o: Variant = Game.state.get("mcd_offen"); Game.state.erase("mcd_offen"); var ct := int(o.get("ct", 0)) if o is Dictionary else 0
	if ct > 0: Karte.erstatte(ct); verloren.emit(grund, ct); Events.toast.emit("Geld zurück", "%s Du bekommst %s wieder." % [grund, Karte.euro(ct)], "ok")

## DAS MACHT NUR DER GASTGEBER. von = Spielernummer. Antwort {ja, ...}
func _tu(von: int, was: String, d: Dictionary) -> Dictionary:
	var b := _von(von); var st := int(b.get("st", 0)); _neu = true
	match was:
		"saeule":          # {s} an diese Saeule stellen
			var s := int(d.get("s", 0)); if s < 1 or s > 16 or _sa.get(s, 0) not in [0, von]: return {ja = false, s = s}
			_loese(_sa, von); _sa[s] = von; return {ja = true, s = s}
		"saeule_frei": _loese(_sa, von); return {ja = true}
		"nummer":          # {s} vordersten Aufsteller aus dem Halter nehmen
			if st == St.NUMMER: return {ja = true, n = b.n}
			if st > St.NUMMER and st < St.DA: return {ja = false, grund = "offen", n = b.n}
			if st >= St.DA: b.wer = 0; b.alt = 0.0          # das alte Tablett bleibt stehen und wird abgeraeumt
			var s := int(d.get("s", _wo(_sa, von))); var h: Array = _halter.get(s, []); if h.is_empty(): for q: int in _halter: if not (_halter[q] as Array).is_empty(): s = q; h = _halter[q]; break
			if h.is_empty(): return {ja = false, grund = "voll"}
			var n: int = h.pop_front(); _be.append({n = n, wer = von, st = St.NUMMER, rest = 0.0, platz = 0, tisch = 0, sachen = [], stufen = [], hier = true, halter = s, alt = 0.0}); return {ja = true, n = n}
		"bezahlt":         # {sachen, hier}
			var l := _sachen(d.get("sachen")); var hier: bool = d.get("hier", true) != false; if l.is_empty() or not Karte.passt(l): return {ja = false, grund = "sachen"}
			if st > St.NUMMER and st < St.DA: return {ja = true, n = b.n} if b.sachen == l else {ja = false, grund = "offen", n = b.n}
			if not hier:
				if st == St.NUMMER: _weg(b)
				elif st >= St.DA: b.wer = 0; b.alt = 0.0
				_abhol = _abhol % 99 + 1; b = {n = 200 + _abhol, wer = von, st = St.STEHT, rest = n_nach, platz = 0, tisch = 0, hier = false, halter = 0, alt = 0.0}; _be.append(b)
			elif st != St.NUMMER: return {ja = false, grund = "nummer"}
			else: b.st = St.BEZAHLT
			b.sachen = l; b.stufen = l.map(func(_x: int) -> int: return 0); return {ja = true, n = b.n}
		"platz":           # {p} hinsetzen
			var p := int(d.get("p", 0)); if p < 1 or p > 127: return {ja = false, p = p, statt = 0}
			if _pl.get(p, 0) not in [0, von]: return {ja = false, p = p, statt = ersatz(p)}
			_loese(_pl, von); _pl[p] = von; return {ja = true, p = p}
		"auf": _loese(_pl, von); return {ja = true}
		"hin":             # Nummer (oder das eigene Tablett) auf den Tisch vor mir: ab jetzt laeuft die Uhr
			var p := _wo(_pl, von); if p == 0: return {ja = false, grund = "platz"}
			if st == St.BEZAHLT: b.st = St.STEHT; b.rest = n_nach
			elif st == St.TRAEGT: b.st = St.DA
			else: return {ja = st in [St.STEHT, St.DA]}
			b.platz = p; b.tisch = _tisch(p); return {ja = true, n = b.n}
		"iss":             # {d} ein Bissen vom Ding d
			var i := int(d.get("d", -1)); if st != St.DA or i < 0 or i >= b.sachen.size() or b.stufen[i] >= Karte.stufen(b.sachen[i]): _neu = false; return {ja = false, d = i}
			b.stufen[i] += 1; return {ja = true, d = i, stufe = b.stufen[i]}
		"nimm":            # Tablett (oder die Tuete an der Theke) in die Hand nehmen
			if st != St.DA: return {ja = st == St.TRAEGT}
			b.st = St.TRAEGT; return {ja = true, n = b.n}
		"rueck":           # Tablett abgegeben
			if not b.is_empty() and st >= St.DA: _weg(b)
			return {ja = true}
		"storno":
			if not b.is_empty() and st < St.DA: _weg(b)
			return {ja = true}
		"warte":           # {an} Verfolgungsjagd: die Uhr dieser Bestellung steht so lange
			if b.is_empty(): return {ja = false}
			b.halt = d.get("an") == true; return {ja = true}
		"da": geliefert(int(d.get("n", 0))); return {ja = true}
		"mit":             # Er war bis eben allein und bringt Platz und Essen mit in die Runde
			var p := int(d.get("p", 0)); if p > 0 and p < 128 and _pl.get(p, 0) == 0: _loese(_pl, von); _pl[p] = von
			var l := _sachen(d.get("sachen")); var n := int(d.get("n", 0)); var s := int(d.get("st", 0)); if not b.is_empty() or l.is_empty() or n < 101 or n > 299 or s < St.NUMMER or s > St.TRAEGT or not Karte.passt(l): return {ja = _wo(_pl, von) == p}
			var hs := 0; for h: int in _halter: if (_halter[h] as Array).has(n): _halter[h].erase(n); hs = h
			if not nach_nr(n).is_empty(): n = _freie_nr(); if n == 0: return {ja = false}
			_be.append({n = n, wer = von, st = s, rest = clampf(float(d.get("r", 0)) * .001, SPAET, n_nach), platz = clampi(int(d.get("bp", 0)), 0, 127), tisch = _tisch(int(d.get("bp", 0))), sachen = l, stufen = _stufen(d.get("stufen"), l), hier = n < 200, halter = hs, alt = 0.0}); return {ja = true, n = n}
	_neu = false; return {ja = false, grund = "unbekannt"}
func _freie_nr() -> int:
	for h: int in _halter: if not (_halter[h] as Array).is_empty(): return _halter[h].pop_front()
	return 0
static func _loese(d: Dictionary, wer: int) -> void: for k: int in d.keys(): if d[k] == wer: d.erase(k)
func _weg(b: Dictionary) -> void:
	_be.erase(b); if b.n < 200 and _halter.has(b.halter) and not (_halter[b.halter] as Array).has(b.n): _halter[b.halter].append(b.n)          # der Aufsteller steht wieder hinten im Halter
static func _sachen(v: Variant) -> Array:
	var o := []; if not v is Array or (v as Array).size() > 12: return o
	for x: Variant in v:
		if not (x is int or x is float) or not Karte.gibt(int(x)): return []
		o.append(int(x))
	return o
static func _stufen(v: Variant, l: Array) -> Array:
	var o := []; for i in l.size(): var x: Variant = v[i] if v is Array and i < (v as Array).size() else 0; o.append(clampi(int(x), 0, Karte.stufen(l[i])) if x is int or x is float else 0)
	return o
## Das Tablett steht (Mitarbeiterin). Beim Mitspieler nur eine Bitte, es zaehlt die Uhr des Gastgebers
func geliefert(n: int) -> void:
	if not fuehrt(): return
	var b := nach_nr(n); if b.is_empty() or b.st != St.STEHT: return
	b.st = St.DA; b.rest = 0.0; _neu = true
func gast_platz(p: int, an: bool) -> bool:
	if not fuehrt() or an and _pl.get(p, 0) != 0 or not an and _pl.get(p, 0) != -1: return false
	if an: _pl[p] = -1
	else: _pl.erase(p)
	_neu = true; return true
func gast_saeule(s: int, an: bool) -> bool:
	if not fuehrt() or an and _sa.get(s, 0) != 0 or not an and _sa.get(s, 0) != -1: return false
	if an: _sa[s] = -1
	else: _sa.erase(s)
	_neu = true; return true

# ------------------------------------------------------------------ Takt
func _process(dt: float) -> void:
	if not is_same(_spiel, Game.state): _spielstand()
	if not is_instance_valid(net):
		net = null; _suche -= dt
		if _suche <= 0.0 and is_inside_tree():
			_suche = 1.0; net = get_tree().get_first_node_in_group("net"); if net and "arten" in net: _anmelden()
			else: net = null
	_wechsel(); var wirt := fuehrt()
	if not get_tree().paused or _an():
		for b: Dictionary in _be.duplicate():
			if b.st == St.STEHT and not b.get("halt", false):
				b.rest -= dt; if wirt and b.rest <= SPAET and not (b.rest > SPAET * 2.5 and mcd and mcd.bedienung and mcd.bedienung.bringt(b.n)): geliefert(b.n)
			if wirt and b.wer == 0:
				b.alt += dt; if b.alt > 45.0: _weg(b); _neu = true
	for e: Dictionary in _post.duplicate():
		e.t -= dt; e.seit += dt
		if e.seit > float(EILIG.get(e.w, 70.0)): _post.erase(e); _aus(e)
		elif e.t <= 0.0 and not net.umzug.laeuft: _schicke(e)
	_vorladen()
	_t -= dt; if _neu and _t < 2.95 or _t <= 0.0: _sende()
	_fern_t -= dt; if _fern_t <= 0.0: _fern_t = 1.0; _nah_genug(); _jagd()
## Wird man gerade gejagt? "sucht dich nur noch" (ausser Sicht) zaehlt nicht. Solange wartet die Kueche, und an der Saeule geht nichts
var _polizei: Node
func verfolgt() -> bool:
	if not is_instance_valid(_polizei):
		_polizei = null; var w: Variant = Game.world if Game.is_inside_tree() and is_instance_valid(Game.world) else null; var l: Variant = w.sys.get("life") if w and w.get("sys") is Dictionary else null
		if l is Node and is_instance_valid(l): _polizei = (l as Node).find_child("Polizei", true, false)
	return _polizei != null and _polizei.get("stufe") != null and int(_polizei.stufe) > 0 and float(_polizei.get("ausser_sicht") if _polizei.get("ausser_sicht") != null else 0.0) < 2.0
func _jagd() -> void: var b := meine(); if not b.is_empty() and b.st == St.STEHT and verfolgt() != bool(b.get("halt", false)): wunsch("warte", {an = verfolgt()})
## Bezahlt: die Essen-Modelle schon jetzt laden, je Bild ein Netz (nur wer im oder am Laden ist)
var _vor := {}
const TABLETT := "res://scripts/shop/mcd_tablett.gd"
func _vorladen() -> void:
	if _be.is_empty() or DisplayServer.get_name() == "headless" or not is_instance_valid(mcd) or not mcd.has_method("geladen") or not mcd.geladen(): return
	for b: Dictionary in _be:
		if b.sachen.is_empty() or _vor.get(b.n) == str(b.sachen): continue
		if load(TABLETT).vor(b.sachen): _vor[b.n] = str(b.sachen)
		return
func _anmelden() -> void:
	net.arten["mcdw"] = _vom_spieler; net.arten["mcda"] = _vom_wirt; net.arten["mcd"] = _stand_da
	net.player_left.connect(vergiss); for q: String in ["player_joined", "wieder"]: net.connect(q, func(_nr: int) -> void: _neu = true)
## Alleine -> Runde -> alleine, Gastgeberwechsel
func _wechsel() -> void:
	var an := _an(); var nr := int(net.ich) if an else 1; var wirt := fuehrt()
	if an == _war_an and nr == _ich and wirt == _war_wirt: return
	if an != _war_an or nr != _ich:
		var p := mein_platz(); var b := meine()
		if not an:          # Runde vorbei: mein Platz und mein Essen bleiben, alles andere ist weg
			for k: int in _pl.keys(): if k != p: _pl.erase(k)
			for k: int in _sa.keys(): if _sa[k] != _ich: _sa.erase(k)
			_be = [b] if not b.is_empty() else []; var alt := _post; _post = []; _mein(p, nr)
			for e: Dictionary in alt: wunsch(e.w, e.d)
		elif wirt or _war_an: _mein(p, nr)
		else:               # als Mitfahrer dazugekommen: Der Stand kommt vom Gastgeber, meinen bringe ich mit
			var d := {p = p}; if not b.is_empty(): d.merge({n = b.n, st = b.st, r = roundi(b.rest * 1000.0), bp = b.platz, sachen = b.sachen, stufen = b.stufen})
			_mein(p, nr); if p > 0 or not b.is_empty(): _ich = nr; _war_an = an; _war_wirt = wirt; _gruss = 6.0; wunsch("mit", d)
		_ich = nr
	if wirt and not _war_wirt:          # ich fuehre ab jetzt: offene Wuensche gleich selbst erledigen
		_letzte.clear(); var alt := _post; _post = []; for e: Dictionary in alt: wunsch(e.w, e.d)
		if an: for k: int in _pl.keys(): if _pl[k] > 0 and not net.players.has(_pl[k]): _pl.erase(k)
	_war_an = an; _war_wirt = wirt; _neu = true
func _mein(p: int, nr: int) -> void:
	if p > 0: _pl[p] = nr
	for k: int in _sa: if _sa[k] == _ich: _sa[k] = nr
	for b: Dictionary in _be: if b.wer == _ich: b.wer = nr
	_ich = nr
func vergiss(nr: int) -> void:
	if not fuehrt() or nr == _ich: return
	_loese(_pl, nr); _loese(_sa, nr); _letzte.erase(nr)
	for b: Dictionary in _be.duplicate():
		if b.wer == nr and b.st >= St.DA: b.wer = 0; b.alt = 0.0          # das Tablett bleibt noch kurz stehen
		elif b.wer == nr: _weg(b)
	_neu = true
## Neues Spiel oder geladener Spielstand. Offenes Geld kommt zurueck
func _spielstand() -> void:
	_spiel = Game.state; if not Game.state.has("money"): return
	if not _an(): _pl.clear(); _sa.clear(); _be.clear(); _halter_neu(); _neu = true
	if Game.state.get("mcd_offen") is Dictionary: _zurueck.call_deferred("Dein Essen kam letztes Mal nicht mehr an.")
func _nah_genug() -> void:
	var o: Node3D = Game.ich() if Game.is_inside_tree() else null; if not is_instance_valid(o) or not o.is_inside_tree(): return
	var weit := Vector2(o.global_position.x, o.global_position.z).distance_to(MITTE) > FERN; var b := meine()
	if not b.is_empty() and b.st >= St.DA and Game.state.has("mcd_offen"): Game.state.erase("mcd_offen")
	if not weit or bool(get_meta("bleibt", false)): return
	if mein_platz() > 0: wunsch("auf")
	if b.is_empty(): return
	if b.st >= St.DA: wunsch("rueck")
	elif b.st >= St.BEZAHLT: storniere("Du bist weggefahren, bevor das Essen kam.")
	else: wunsch("storno")

# ------------------------------------------------------------------ Netz
func _sende() -> void:
	_t = 3.0; var war := _neu; _neu = false; if war: stand.emit(als_text())
	if _an() and net.gastgeber and net.players.size() > 1: net.an_alle(als_text())
func als_text() -> Dictionary:
	var p := []; for k: int in _pl: p.append([k, _pl[k]])
	var s := []; for k: int in _sa: s.append([k, _sa[k]])
	var b := []; for x: Dictionary in _be: b.append([x.n, x.wer, x.st, roundi(x.rest * 1000.0), x.platz, x.tisch, x.halter, x.sachen, x.stufen, 1 if x.get("halt", false) else 0])
	var h := []; for k in range(1, HALTER + 1): h.append(_halter.get(k, []))
	return {t = "mcd", p = p, s = s, b = b, h = h, g = gaeste.netz_stand() if is_instance_valid(gaeste) and fuehrt() else []}
func _vom_spieler(von: int, d: Dictionary) -> void:
	if not net.gastgeber: return
	var k := int(Paket.zahl(d, "k", 1, 2000000000, 0)); var w := Paket.wort(d, "w", 12); var x: Variant = d.get("d", {}); if k == 0 or w == "" or not x is Dictionary: return
	for q: Variant in (x as Dictionary).values(): if not (q is float or q is int or q is bool or q is Array): return
	var l: Dictionary = _letzte.get_or_add(von, {}); var a: Dictionary
	if l.has(k): a = l[k]
	else: a = _tu(von, w, x); l[k] = a; if l.size() > 12: l.erase(l.keys()[0])
	var p: int = net._pid.get(von, 0); if p != 0: net._an(p, {t = "mcda", k = k, w = w, ja = bool(a.get("ja", false)), d = a})
func _vom_wirt(_von_: int, d: Dictionary) -> void:
	if net.gastgeber: return
	var k := int(Paket.zahl(d, "k", 1, 2000000000, 0)); var a := {}
	if d.get("d") is Dictionary: for q: Variant in d.d: a[str(q)] = int(d.d[q]) if d.d[q] is float else d.d[q]
	for e: Dictionary in _post.duplicate():
		if e.k == k: _post.erase(e); _antwort(e.w, d.get("ja") == true, a, e.d); return
func _stand_da(_von_: int, d: Dictionary) -> void:
	if fuehrt(): return
	var l := lies(d); if l.is_empty(): return
	var alt := meine(); var rest := {}; for b: Dictionary in _be: rest[b.n] = b.rest
	_pl = l.pl; _sa = l.sa; _be = l.be; if l.halter.size() == HALTER: _halter = l.halter
	for b: Dictionary in _be: if rest.has(b.n) and absf(rest[b.n] - b.rest) < .35: b.rest = rest[b.n]          # kleine Abweichung der Leitung: Uhr nicht springen lassen
	_gruss = maxf(0.0, _gruss - 1.0)
	if not alt.is_empty() and alt.st >= St.BEZAHLT and alt.st < St.DA and meine().is_empty() and Game.state.has("mcd_offen") and _post.is_empty() and _gruss <= 0.0: _zurueck("Deine Bestellung ist verloren gegangen.")
	if is_instance_valid(gaeste) and d.get("g") is Array: gaeste.vom_netz(d.g)
	stand.emit(d)
static func _z(x: Variant) -> bool: return x is float and is_finite(x) or x is int
## Prueft die Nachricht des Gastgebers. {} = Unsinn
static func lies(d: Dictionary) -> Dictionary:
	var o := {pl = {}, sa = {}, be = [], halter = {}}
	for q: Array in [["p", "pl", 127], ["s", "sa", 16]]:
		var a: Variant = d.get(q[0]); if not a is Array or (a as Array).size() > 130: return {}
		for x: Variant in a:
			if not x is Array or x.size() != 2 or not _z(x[0]) or not _z(x[1]): return {}
			var k := int(x[0]); var w := int(x[1]); if k < 1 or k > int(q[2]) or w < -1 or w > 8 or w == 0: return {}
			o[q[1]][k] = w
	var b: Variant = d.get("b"); if not b is Array or (b as Array).size() > 24: return {}
	for x: Variant in b:
		if not x is Array or x.size() != 10 or not _z(x[9]): return {}
		for i in 7: if not _z(x[i]): return {}
		var l := _sachen(x[7]); var n := int(x[0]); if n < 101 or n > 299 or int(x[1]) < 0 or int(x[1]) > 8 or int(x[2]) < 1 or int(x[2]) > 5: return {}
		o.be.append({n = n, wer = int(x[1]), st = int(x[2]), rest = clampf(x[3] * .001, -60.0, 60.0), platz = clampi(int(x[4]), 0, 127), tisch = clampi(int(x[5]), 0, 127), halter = clampi(int(x[6]), 0, 16), sachen = l, stufen = _stufen(x[8], l), hier = n < 200, alt = 0.0, halt = int(x[9]) == 1})
	var h: Variant = d.get("h"); if not h is Array or h.size() != HALTER: return o
	for i in HALTER:
		var a := []; if h[i] is Array: for z: Variant in h[i]: if _z(z) and z > 100 and z < 200: a.append(int(z))
		o.halter[i + 1] = a
	return o
