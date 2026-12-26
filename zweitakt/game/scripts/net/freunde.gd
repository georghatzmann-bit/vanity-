extends Node
## FREUNDE: Wer einmal zusammen gefahren ist, kann mit einem Klick Freund werden (beide sagen Ja). Danach sieht man in der Liste, ob er gerade faehrt, und faehrt ohne Code mit.
##   liste() -> [{id, name, da, code, runde, leute, hier, zuletzt}]   wer faehrt, steht oben · frage_ab() liest neu (hoechstens alle PAUSE Sekunden) · stand "" | "laedt" | "gut" | "weg"
##   lage(nr) -> "" | "gefragt" (ich warte) | "fragt" (er wartet) | "freund" | "voll" · will(nr) = Ja sagen oder fragen · nein(nr) · karte() -> {} oder {nr, name, farbe, fragt, t}  Einblendung beim Fahren
##   loesche(id) · unsichtbar · setze_unsichtbar(an) · signal geaendert, neuer_freund(name)
## GEHEIM: Jedes Freundespaar hat einen eigenen zufaelligen Schluessel (p), jeder dazu eine eigene Kennung (k), aus der sein Platz beim Nachrichtendienst folgt. Beides liegt nur in user://freunde.json.
##   Wer eine Runde faehrt, legt EINE Nachricht ab: fuer jeden Freund ein verschluesseltes Stueck (Name, Code). Der Dienst sieht weder Namen noch Code, ein geloeschter Freund bekommt kein Stueck mehr, und die Kennung wechselt.
##   Beim Freundwerden laeuft das Geheimnis verschluesselt (RSA) durch die Runde, auch der Gastgeber kann es nicht mitlesen.
## SPARSAM: gelesen wird beim Oeffnen des Schirms und dann einmal in der Minute (alle Freunde in einer Anfrage), geschrieben beim Losfahren, alle 10 Minuten und beim Aufhoeren.
## NETZ: Nachrichtenart "freund" {an, nr, a, ...}: gruss (wer kennt wen, ohne Namen), will, nein, paar, fertig, neu. Der Gastgeber prueft und reicht weiter.
signal geaendert
signal neuer_freund(name: String)
const Holen := preload("res://scripts/net/holen.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Vermittler := preload("res://scripts/net/vermittler.gd")
const DATEI := "user://freunde.json"
const HOECHST := 15                          ## so viele Stuecke passen in eine Nachricht (4096 Zeichen)
const GILT := 780                            ## Sekunden, die eine Nachricht gilt (danach "nicht da")
const WIEDER := 600.0                        ## so oft wird sie waehrend der Fahrt erneuert
const PAUSE := 20.0                          ## frueher wird nicht noch einmal gelesen
const VORSCHLAG := 90.0                      ## nach so vielen Sekunden zusammen fragt das Spiel einmal "Freund werden?"
const FELDER := {a = 8, k = 900, c = 900, z = 32}          ## erlaubte Textfelder und ihre groesste Laenge
var net: Node
var datei := DATEI
var dienst := "https://ntfy.sh"              ## derselbe Nachrichtendienst wie der Treffpunkt (data/netz_dienste.json, vermittler.gd); Tests: --dienst=http://127.0.0.1:PORT
var unsichtbar := false
var stand := ""
var _id := ""; var _k := ""; var _k_alt := ""; var _leute: Array = []; var _da := {}; var _nr := {}; var _will := {}; var _wollen := {}; var _nein := {}; var _zeit := {}; var _karte := {}; var _gefragt := {}; var _rate := {}; var _paar := {}
var _rsa: CryptoKey; var _oeff := ""; var _th: Thread; var _krypto := Crypto.new(); var _lesen_t := -99.0; var _uhr := 0.0; var _raus_t := -1.0; var _liegt := false; var _war := false; var _code := ""; var _liest: Holen; var _schreibt: Holen; var _nochmal_t := 0.0; var _warte: Array = []
var bilanz := {lesen = 0, schreiben = 0}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS; add_to_group("freunde"); for q: Dictionary in Vermittler.dienste().treff: if q.art == "ntfy": dienst = str(q.url).trim_suffix("/"); break
	for a: String in OS.get_cmdline_user_args(): if a.begins_with("--dienst="): dienst = a.trim_prefix("--dienst=")
	_laden(); _liest = _http(); _liest.request_completed.connect(_gelesen); _schreibt = _http(); _schreibt.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: _naechste())
	if net == null: return
	net.player_joined.connect(_kommt); net.player_left.connect(_geht)
func _http() -> Holen: var h := Holen.new(); h.frist = 8.0; h.grenze = 400000; h.umwege = 2; add_child(h); return h          ## nicht HTTPRequest: ein haengender Dienst hielt damit das ganze Spiel an (holen.gd)
func _exit_tree() -> void:
	if _th and _th.is_started(): _th.wait_to_finish()
	if _liegt: _tschuess()
## Beim Beenden im eigenen Faden, damit niemand auf den Dienst wartet
var _ab_th: Thread
func abschied() -> void: if _liegt and _ab_th == null: _ab_th = Thread.new(); _ab_th.start(_tschuess)
func abschied_fertig() -> bool: return _ab_th == null or not _ab_th.is_alive()

# ------------------------------------------------------------------ Liste
func liste() -> Array:
	var l := []
	for f: Dictionary in _leute:
		var d: Dictionary = _da.get(f.id, {}); var hier := _nr.values().has(f.id); var da: bool = hier or not d.is_empty() and _uhr < d.bis
		l.append({id = f.id, name = f.name, da = da, hier = hier, code = str(d.get("code", "")) if da else "", runde = str(d.get("runde", "")) if da else "", leute = int(d.get("leute", 0)) if da else 0, zuletzt = int(f.get("zuletzt", 0))})
	l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.name.naturalnocasecmp_to(b.name) < 0 if a.da == b.da else a.da); return l
## Beim ersten Menue einmal nachsehen und Bescheid sagen, wenn gerade jemand faehrt
func erster_blick() -> void:
	if _leute.is_empty(): return
	frage_ab(); var bis := _uhr + 10.0; while stand == "laedt" and _uhr < bis: await get_tree().process_frame
	var l := faehrt(); if l.is_empty() or not Game.in_menu or net.online: return
	Events.toast.emit("%s fährt gerade" % l[0].name if l.size() == 1 else "%s und %d weitere fahren gerade" % [l[0].name, l.size() - 1], "Unter „Online“ bist du mit einem Klick dabei.", "info")
func gibt() -> bool: return not _leute.is_empty()
func faehrt() -> Array: return liste().filter(func(f: Dictionary) -> bool: return f.da and not f.hier)
func freund_von(nr: int) -> Dictionary: return _finde(str(_nr.get(nr, "")))
func _finde(id: String) -> Dictionary:
	for f: Dictionary in _leute: if f.id == id: return f
	return {}
## Mitfahren hat nicht geklappt: Der Eintrag war alt
func ist_weg(code: String) -> void: for id: String in _da.keys(): if str(_da[id].code).replace("-", "") == code.replace("-", ""): _da.erase(id)
func loesche(id: String) -> void:
	var f := _finde(id); if f.is_empty(): return
	_leute.erase(f); _da.erase(id); for nr: int in _nr.keys(): if _nr[nr] == id: _nr.erase(nr); _will.erase(nr); _wollen.erase(nr)
	_k_alt = _k if _leute.size() else ""; _k = _zufall(16); for x: Dictionary in _leute: x.kennt = false          # neue Kennung: der Alte findet meinen Platz nicht mehr
	if _leute.is_empty(): _liegt = false
	_sichern(); if _liegt: _raus_t = 1.0
	geaendert.emit()
func setze_unsichtbar(an: bool) -> void:
	if an == unsichtbar: return
	unsichtbar = an; _sichern(); if an and _liegt: _lege(true)
	elif not an: _raus_t = 1.0
	geaendert.emit()

# ------------------------------------------------------------------ Freund werden
func lage(nr: int) -> String:
	if _nr.has(nr): return "freund"
	if _wollen.has(nr) and not _will.has(nr): return "fragt"
	if _will.has(nr): return "gefragt"
	return "voll" if _leute.size() >= HOECHST else ""
func will(nr: int) -> void:
	if net == null or not net.online or not net.players.has(nr) or nr == net.ich or _nr.has(nr) or _will.has(nr) or _leute.size() >= HOECHST: return
	_will[nr] = true; _nein.erase(nr); if _karte.get("nr", 0) == nr: _karte = {}
	geaendert.emit(); var lauf: int = net._lauf; await _schluessel(); if not net.online or lauf != net._lauf or not net.players.has(nr) or not _will.has(nr) or _nr.has(nr): return
	_sende(nr, {a = "will", k = _oeff}); _pruefe(nr)
func nein(nr: int) -> void:
	if _wollen.has(nr): _sende(nr, {a = "nein"})
	_wollen.erase(nr); _nein[nr] = true; if _karte.get("nr", 0) == nr: _karte = {}
	geaendert.emit()
func karte() -> Dictionary: return _karte
## Beide haben Ja gesagt: Wer die kleinere Nummer hat, wuerfelt das gemeinsame Geheimnis
func _pruefe(nr: int) -> void:
	if not _will.has(nr) or not _wollen.has(nr) or _nr.has(nr) or net.ich > nr or _paar.has(nr): return
	var p := _zufall(32); var key := CryptoKey.new(); if key.load_from_string(_wollen[nr], true) != OK: return
	var c := _krypto.encrypt(key, (p + _k + _id).hex_decode()); if c.is_empty(): return
	_paar[nr] = p; _sende(nr, {a = "paar", c = Marshalls.raw_to_base64(c)})
func _schluessel() -> void:
	if _rsa: return
	if _th == null: _th = Thread.new(); _th.start(func() -> CryptoKey: return Crypto.new().generate_rsa(2048), Thread.PRIORITY_LOW)
	while _th and _th.is_alive(): await get_tree().process_frame
	if _rsa == null and _th: _rsa = _th.wait_to_finish(); _oeff = _rsa.save_to_string(true); _th = null
func _neu(nr: int, id: String, k: String, p: String) -> void:
	var f := _finde(id); if f.is_empty(): f = {id = id, seit = _jetzt()}; _leute.append(f)
	f.name = str(net.players[nr].name) if net.players.has(nr) else "Freund"; f.k = k; f.p = p; f.kennt = true; f.zuletzt = _jetzt(); for x: int in _nr.keys(): if _nr[x] == id: _nr.erase(x)
	_nr[nr] = id; _will.erase(nr); _wollen.erase(nr); _paar.erase(nr); if _karte.get("nr", 0) == nr: _karte = {}
	if net.online and (_raus_t > 15.0 or _raus_t <= 0.0): _raus_t = 15.0          # der neue Freund soll mich gleich sehen
	_sichern(); neuer_freund.emit(f.name); geaendert.emit()

# ------------------------------------------------------------------ In der Runde
func _kommt(nr: int) -> void:
	_zeit[nr] = _uhr; if nr == net.ich:
		for d: Dictionary in [_nr, _will, _wollen, _nein, _gefragt, _paar, _rate]: d.clear()
		_karte = {}; if _leute.size() and not net.gastgeber: _gruss.call_deferred(0, true)
func _geht(nr: int) -> void:
	for d: Dictionary in [_nr, _will, _wollen, _nein, _zeit, _gefragt, _paar, _rate]: d.erase(nr)
	if _karte.get("nr", 0) == nr: _karte = {}
	geaendert.emit()
## "Kennt mich hier jemand?" Verschickt werden nur Pruefzahlen, mit denen allein ein Freund etwas anfangen kann
func _gruss(an: int, antwort: bool) -> void:
	if not net.online or _leute.is_empty(): return
	var z := _zufall(8); var h := []; for f: Dictionary in _leute: h.append(_hash(f.p, z + "gruss").left(12))
	h.shuffle(); _sende(an, {a = "gruss", z = z, h = h, r = antwort})
func _sende(an: int, d: Dictionary) -> void:
	d.t = "freund"; d.an = an; d.nr = net.ich
	if not net.gastgeber: net._an(1, d); return
	if an == 0: net.an_alle(d)
	elif net._pid.has(an): net._an(net._pid[an], d)
## Kommt aus net.gd. Beim Gastgeber ist von = Nummer des Absenders, bei allen anderen steht sie in der Nachricht
func nachricht(von: int, roh: Dictionary) -> void:
	var d := {t = "freund"}; for f: String in FELDER: if roh.get(f) is String: if roh[f].length() > FELDER[f]: return
	for f: String in FELDER: if roh.get(f) is String: d[f] = roh[f]
	if roh.get("h") is Array and roh.h.size() <= HOECHST: d.h = roh.h.filter(func(x: Variant) -> bool: return x is String and x.length() == 12)
	d.r = roh.get("r") == true; var an := int(Paket.zahl(roh, "an", 0, net.MAX, 0))
	if net.gastgeber:
		var q: Dictionary = _rate.get_or_add(von, {t = _uhr, n = 0}); if _uhr - q.t > 10.0: q.t = _uhr; q.n = 0
		q.n += 1; if q.n > 24: return
		d.nr = von; d.an = an; if an == 0: net.an_alle(d, true, net._pid.get(von, 0))
		elif an != net.ich:
			if net._pid.has(an): net._an(net._pid[an], d)
			return
	else: von = int(Paket.zahl(roh, "nr", 1, net.MAX, 0)); if an != 0 and an != net.ich: return
	if von != net.ich and net.players.has(von): _an_mich(von, d)
func _an_mich(nr: int, d: Dictionary) -> void:
	match str(d.get("a", "")):
		"gruss":
			var z := str(d.get("z", "")); if z.length() < 12: return
			for f: Dictionary in _leute:
				if not (d.get("h", []) as Array).has(_hash(f.p, z + "gruss").left(12)): continue
				_nr[nr] = f.id; f.name = net.players[nr].name; f.zuletzt = _jetzt(); _sichern(); geaendert.emit(); if d.r: _gruss(nr, false)
				if not f.get("kennt", true): f.kennt = true; _sende(nr, {a = "neu", c = _zu(f.p, {k = _k}, "neu")})
				return
		"will":
			var k := str(d.get("k", "")); if not k.begins_with("-----BEGIN PUBLIC KEY"): return
			if _wollen.get(nr, "") == k: _paar.erase(nr); _pruefe(nr); return          # noch einmal geschickt, weil unterwegs etwas verloren ging
			_wollen[nr] = k; if _nr.has(nr): _nr.erase(nr)                                      # er hat mich geloescht und will wieder
			if not _will.has(nr) and not _nein.has(nr): _karte = {nr = nr, name = net.players[nr].name, farbe = net.players[nr].farbe, fragt = true, t = 25.0}
			geaendert.emit(); _pruefe(nr)
		"nein": _will.erase(nr); _nein[nr] = true; geaendert.emit()
		"paar":
			if not _will.has(nr) or _rsa == null or net.ich < nr: return
			var b := _krypto.decrypt(_rsa, Marshalls.base64_to_raw(str(d.get("c", "")))); if b.size() != 56: return
			var p := b.slice(0, 32).hex_encode(); _sende(nr, {a = "fertig", c = _zu(p, {k = _k, i = _id}, "fertig")}); _neu(nr, b.slice(48).hex_encode(), b.slice(32, 48).hex_encode(), p)
		"fertig":
			if not _paar.has(nr): return
			var x := _auf(_paar[nr], str(d.get("c", "")), "fertig"); if _hex(x.get("k"), 32) and _hex(x.get("i"), 16): _neu(nr, x.i, x.k, _paar[nr])
		"neu":
			var f := freund_von(nr); if f.is_empty(): return
			var x := _auf(f.p, str(d.get("c", "")), "neu"); if _hex(x.get("k"), 32): f.k = x.k; _sichern()

# ------------------------------------------------------------------ Takt
func _process(dt: float) -> void:
	dt = minf(dt / maxf(Engine.time_scale, .05), 1.0); _uhr += dt; if net == null: return
	if _karte.size(): _karte.t -= dt; if _karte.t <= 0.0: _karte = {}
	var on: bool = net.online; if on != _war:
		_war = on; _raus_t = 4.0 if on else -1.0; if not on: for d: Dictionary in [_nr, _will, _wollen, _nein, _zeit, _gefragt, _paar, _rate]: d.clear()
		if not on: _karte = {}; if _liegt: _lege(true)
	if not on: return
	if str(net.my_code()) != _code: _code = str(net.my_code()); _raus_t = minf(_raus_t, 4.0) if _raus_t > 0.0 else 4.0
	if not _will.is_empty() and _oeff != "": _frage_nach(dt)
	if _raus_t > 0.0: _raus_t -= dt; if _raus_t <= 0.0: _raus_t = WIEDER; _lege(false)
	if _karte.is_empty() and not Game.in_menu: _vorschlagen()
## Die Frage soll auch einen Gastgeberwechsel oder ein Funkloch ueberstehen
func _frage_nach(dt: float) -> void:
	_nochmal_t += dt; if _nochmal_t < 12.0: return
	_nochmal_t = 0.0; for nr: int in _will: if net.players.has(nr) and not net.players[nr].get("fehlt", false): _sende(nr, {a = "will", k = _oeff})
## Nach anderthalb Minuten zusammen einmal fragen, jeden nur einmal
func _vorschlagen() -> void:
	if _leute.size() >= HOECHST: return
	for nr: int in _zeit: if nr != net.ich and net.players.has(nr) and _uhr - _zeit[nr] > VORSCHLAG and lage(nr) == "" and not _gefragt.has(nr) and not _nein.has(nr): _gefragt[nr] = true; _karte = {nr = nr, name = net.players[nr].name, farbe = net.players[nr].farbe, fragt = false, t = 16.0}; return

# ------------------------------------------------------------------ Nachrichtendienst
## Eine Nachricht mit einem Stueck je Freund. weg = "ich fahre nicht mehr"
func _lege(weg: bool) -> void:
	if _leute.is_empty() or not weg and (unsichtbar or _code == "" or bool(net.runde.get("privat", false))): return
	var d := {n = net._name(), b = 0} if weg else {n = net._name(), b = GILT, c = _code.replace("-", ""), r = str(net.runde.get("name", "")), a = net.players.size()}
	_liegt = not weg; _schreibe(_ort(_k), _stuecke(_leute, d)); if _k_alt == "": return
	var alte := _leute.filter(func(f: Dictionary) -> bool: return not f.get("kennt", true)); if alte.is_empty(): _k_alt = ""; _sichern(); return
	d.neu = _k; _schreibe(_ort(_k_alt), _stuecke(alte, d))
func _stuecke(an: Array, d: Dictionary) -> String:
	var l := []; for f: Dictionary in an: var x := d.duplicate(); x.w = _hash(f.k, "kennt").left(8); l.append(_zu(f.p, x, "da"))
	l.shuffle(); return "zt1 " + " ".join(l)
func _schreibe(ort: String, t: String) -> void: _warte.append([ort, t]); if _warte.size() == 1: _naechste(true)
func _naechste(erst := false) -> void:
	if not erst: _warte.pop_front()
	if _warte.is_empty(): return
	bilanz.schreiben += 1; if _schreibt.request("%s/%s" % [dienst, _warte[0][0]], ["Content-Type: text/plain", "Firebase: no", "User-Agent: Zweitakt"], HTTPClient.METHOD_POST, _warte[0][1]) != OK: _warte.clear()
## Spiel wird geschlossen: noch schnell Bescheid sagen, hoechstens eine Sekunde lang
func _tschuess() -> void:
	_liegt = false; var h := HTTPClient.new(); var tls := dienst.begins_with("https"); var w := dienst.get_slice("//", 1); var bis := Time.get_ticks_msec() + 1000; var d := {n = "", b = 0}
	if h.connect_to_host(w.get_slice(":", 0), int(w.get_slice(":", 1)) if ":" in w else (443 if tls else 80), TLSOptions.client() if tls else null) != OK: return
	while h.get_status() in [HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_RESOLVING] and Time.get_ticks_msec() < bis: h.poll(); OS.delay_msec(4)
	if h.get_status() != HTTPClient.STATUS_CONNECTED: return
	h.request(HTTPClient.METHOD_POST, "/" + _ort(_k), ["Content-Type: text/plain", "Firebase: no", "User-Agent: Zweitakt"], _stuecke(_leute, d))
	while h.get_status() == HTTPClient.STATUS_REQUESTING and Time.get_ticks_msec() < bis: h.poll(); OS.delay_msec(4)
	h.close()
func frage_ab(eilig := false) -> void:
	if _leute.is_empty() or stand == "laedt" or _uhr - _lesen_t < (5.0 if eilig else PAUSE): return
	_lesen_t = _uhr; bilanz.lesen += 1; var l := _leute.map(func(f: Dictionary) -> String: return _ort(f.k)); if _liest.request("%s/%s/json?poll=1&since=%ds" % [dienst, ",".join(l), GILT + 30], ["User-Agent: Zweitakt"]) == OK: stand = "laedt"; geaendert.emit()
func _gelesen(r: int, code: int, kopf: PackedStringArray, b: PackedByteArray) -> void:
	if r != HTTPRequest.RESULT_SUCCESS or code != 200: stand = "weg"; geaendert.emit(); return
	stand = "gut"; var jetzt := _jetzt(); for k: String in kopf: if k.to_lower().begins_with("date:"): var s := _datum(k.substr(5)); if s > 0: jetzt = s          # Uhr des Dienstes: die eigene darf falsch gehen
	var neu := {}; var orte := {}; for f: Dictionary in _leute: orte[_ort(f.k)] = f
	for z: String in b.get_string_from_utf8().split("\n", false):
		var j := JSON.new(); if j.parse(z) != OK or not j.data is Dictionary or j.data.get("event") != "message": continue
		var f: Variant = orte.get(str(j.data.get("topic", ""))); var t := str(j.data.get("message", "")); var wann := int(Paket.zahl(j.data, "time", 0, 9e12, 0)); if f == null or not t.begins_with("zt1 ") or neu.has(f.id) and neu[f.id].wann > wann: continue
		for s: String in t.substr(4).split(" ", false).slice(0, HOECHST + 5):
			var d := _auf(f.p, s, "da"); if d.is_empty(): continue
			neu[f.id] = {wann = wann, code = Paket.wort(d, "c", 16), runde = Paket.wort(d, "r", 24), leute = int(Paket.zahl(d, "a", 1, 16, 1)), bis = _uhr + minf(Paket.zahl(d, "b", 0, GILT, 0), GILT) - maxf(0.0, jetzt - wann)}
			f.name = Paket.name_(d.get("n")) if Paket.wort(d, "n", 18) != "" else f.name; if d.get("w") == _hash(_k, "kennt").left(8): f.kennt = true
			if _hex(d.get("neu"), 32): f.k = d.neu
			break
	_da = {}; for id: String in neu: if neu[id].bis > _uhr and neu[id].code != "": _da[id] = neu[id]
	_sichern(); geaendert.emit()

# ------------------------------------------------------------------ Werkzeug
static func _jetzt() -> int: return int(Time.get_unix_time_from_system())
static func _datum(t: String) -> int:                                                      # "Thu, 24 Dec 2026 23:03:08 GMT"
	var w := t.strip_edges().split(" ", false); if w.size() < 5: return 0
	var m := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].find(w[2]) + 1; return int(Time.get_unix_time_from_datetime_string("%s-%02d-%02dT%s" % [w[3], m, int(w[1]), w[4]])) if m > 0 else 0
func _zufall(n: int) -> String: return _krypto.generate_random_bytes(n).hex_encode()
static func _hex(x: Variant, n: int) -> bool: return x is String and (x as String).length() == n and (x as String).is_valid_hex_number()
func _hmac(p: String, b: PackedByteArray) -> PackedByteArray: return _krypto.hmac_digest(HashingContext.HASH_SHA256, p.hex_decode(), b)
func _hash(p: String, t: String) -> String: return _hmac(p, t.to_utf8_buffer()).hex_encode()
func _ort(k: String) -> String: return "zt" + _hash(k, "ort").left(30)
## Verschluesseln und versiegeln (AES-256-CBC, dann HMAC). zweck trennt die Arten, damit niemand ein Stueck an anderer Stelle noch einmal benutzt
func _zu(p: String, d: Dictionary, zweck: String) -> String:
	var b := JSON.stringify(d).to_utf8_buffer(); var n := 16 - b.size() % 16; for i in n: b.append(n)
	var iv := _krypto.generate_random_bytes(16); var a := AESContext.new(); a.start(AESContext.MODE_CBC_ENCRYPT, _hmac(p, "zu".to_ascii_buffer()), iv); var c := iv + a.update(b); a.finish()
	return Marshalls.raw_to_base64(c + _hmac(p, zweck.to_ascii_buffer() + c).slice(0, 12))
func _auf(p: String, t: String, zweck: String) -> Dictionary:
	if t.length() > 1200: return {}
	var b := Marshalls.base64_to_raw(t); if b.size() < 44 or (b.size() - 12) % 16 != 0: return {}
	var c := b.slice(0, -12); if not _krypto.constant_time_compare(_hmac(p, zweck.to_ascii_buffer() + c).slice(0, 12), b.slice(-12)): return {}
	var a := AESContext.new(); a.start(AESContext.MODE_CBC_DECRYPT, _hmac(p, "zu".to_ascii_buffer()), c.slice(0, 16)); var k := a.update(c.slice(16)); a.finish(); var n: int = k[-1]; if n < 1 or n > 16: return {}
	var j := JSON.new(); return j.data if j.parse(k.slice(0, -n).get_string_from_utf8()) == OK and j.data is Dictionary else {}
func _laden() -> void:
	var j := JSON.new(); var d: Variant = j.data if FileAccess.file_exists(datei) and j.parse(FileAccess.get_file_as_string(datei)) == OK and j.data is Dictionary else {}
	_id = d.id if _hex(d.get("id"), 16) else _zufall(8); _k = d.k if _hex(d.get("k"), 32) else _zufall(16); _k_alt = d.alt if _hex(d.get("alt"), 32) else ""; unsichtbar = d.get("unsichtbar") == true; _leute = []
	if d.get("leute") is Array: for f: Variant in d.leute: if f is Dictionary and _hex(f.get("id"), 16) and _hex(f.get("k"), 32) and _hex(f.get("p"), 64) and _leute.size() < HOECHST: _leute.append({id = f.id, name = Paket.name_(f.get("name")), k = f.k, p = f.p, kennt = f.get("kennt") != false, seit = int(Paket.zahl(f, "seit", 0, 9e12, 0)), zuletzt = int(Paket.zahl(f, "zuletzt", 0, 9e12, 0))})
func _sichern() -> void:
	var neu := datei + ".neu"; var d := FileAccess.open(neu, FileAccess.WRITE); if d == null: return
	d.store_string(JSON.stringify({v = 1, id = _id, k = _k, alt = _k_alt, unsichtbar = unsichtbar, leute = _leute}, "\t")); d.close(); DirAccess.rename_absolute(ProjectSettings.globalize_path(neu), ProjectSettings.globalize_path(datei))
