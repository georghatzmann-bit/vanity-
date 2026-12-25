extends RefCounted
## TREFFPUNKT: Gastgeber und Gast finden sich ueber den kurzen Code. Zwei freie Dienste laufen nebeneinander (PeerJS und ntfy, data/netz_dienste.json),
## faellt einer aus, merkt es niemand. Darueber gehen nur ein paar kurze Nachrichten "hier bin ich", nie das Spiel selbst.
##   oeffne(code, wirt) · sende(d, an) · zu(letzte := {}) · fertig() -> bool (Faden zu Ende) · stand() -> {offen, tot, leer}
##   signal nachricht(d, woher)  geprueft und entschluesselt, im Hauptfaden · signal netz_neu()  Adresse des Rechners hat sich geaendert oder die Leitung war weg
## Geheim: Aus dem Code entstehen (absichtlich langsam) ein Raumname und zwei Schluessel. Der Dienst sieht nur Zufallszeichen. Jede Nachricht ist verschluesselt (AES-256) und unterschrieben (HMAC).
## Alles laeuft in einem eigenen Faden: Verschluesseln und Wiederverbinden darf im Spiel keinen Ruckler machen.
signal nachricht(d: Dictionary, woher: int)
signal netz_neu
signal uebernommen                           ## ein anderer Rechner fuehrt jetzt unter demselben Code eine Runde
const DATEI := "res://data/netz_dienste.json"
const EIGEN := "user://netz_dienste.json"
const AM_TAG := 100                          ## so viele ntfy-Nachrichten am Tag schicken wir hoechstens (erlaubt sind 250 je Anschluss)
const LANG := 3000                           ## Zeichen je Nachricht (ntfy erlaubt 4096)
static var _liste := {}
static var _heute := {tag = 0, n = 0}
const ZAEHLER := "user://netz_tag.json"      ## nur Tag und Anzahl, damit die Grenze auch nach einem Neustart des Spiels gilt
static func _zaehle() -> bool:
	var tag := int(Time.get_unix_time_from_system() / 86400.0)
	if _heute.tag == 0:
		var j := JSON.new(); var d: Variant = j.data if FileAccess.file_exists(ZAEHLER) and j.parse(FileAccess.get_file_as_string(ZAEHLER)) == OK else null
		if d is Dictionary and d.get("tag") is float and d.get("n") is float: _heute = {tag = int(d.tag), n = clampi(int(d.n), 0, AM_TAG)}
	if _heute.tag != tag: _heute = {tag = tag, n = 0}
	if _heute.n >= AM_TAG: return false
	_heute.n += 1; var f := FileAccess.open(ZAEHLER, FileAccess.WRITE); if f: f.store_string(JSON.stringify(_heute))
	return true

## Die Adressen der Dienste. Eine eigene Datei im Spielordner (Launcher) geht vor
static func dienste() -> Dictionary:
	if not _liste.is_empty(): return _liste
	for pfad: String in [EIGEN, DATEI]:
		if not FileAccess.file_exists(pfad): continue
		var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(pfad)); if not x is Dictionary: continue
		var t: Array = []; var s: Array = []
		if x.get("treff") is Array: for q: Variant in x.treff: if q is Dictionary and q.get("art") in ["ntfy", "peerjs"] and q.get("url") is String and (q.url as String).get_slice("://", 0) in ["https", "wss", "http", "ws"]: t.append(q)
		if x.get("stun") is Array: for q: Variant in x.stun: if q is String and (q as String).length() < 100: s.append(q)
		if t.size() and s.size(): _liste = {treff = t.slice(0, 4), stun = s.slice(0, 6)}; return _liste
	_liste = {treff = [], stun = []}; return _liste

# ------------------------------------------------------------------ Schluessel
static func _sha(teile: Array) -> PackedByteArray:
	var h := HashingContext.new(); h.start(HashingContext.HASH_SHA256)
	for t: PackedByteArray in teile: h.update(t)
	return h.finish()
static func _mac(k: PackedByteArray, t: PackedByteArray) -> PackedByteArray: return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, k, t)
## 16 MB je Code durchrechnen: fuer uns ein Wimpernschlag, fuer jemanden, der alle Codes durchprobiert, viel zu viel
static func schluessel(code: String) -> Dictionary:
	var s := _sha([("ZWEITAKT|Treffpunkt|1|" + code).to_utf8_buffer()])
	for i in 4:
		var b := s.duplicate(); while b.size() < 4194304: b.append_array(b)
		s = _sha([s, b])
	return {wirt = "zt" + _mac(s, "wirt".to_ascii_buffer()).hex_encode().left(30), gast = "zt" + _mac(s, "gast".to_ascii_buffer()).hex_encode().left(30), marke = _mac(s, "marke".to_ascii_buffer()).hex_encode().left(16), aes = _mac(s, "aes".to_ascii_buffer()), mac = _mac(s, "mac".to_ascii_buffer())}
## Kennwort fuer die kleinen Anklopf-Pakete zwischen zwei Rechnern (8 Byte)
static func losung(k: Dictionary, id: String) -> PackedByteArray: return _mac(k.mac, ("klopf|" + id).to_utf8_buffer()).slice(0, 8)
static func packe(k: Dictionary, vom_wirt: bool, d: Dictionary) -> String:
	var iv := Crypto.new().generate_random_bytes(16); var t := JSON.stringify(d).to_utf8_buffer(); var rest := 16 - t.size() % 16; for i in rest: t.append(rest)
	var a := AESContext.new(); a.start(AESContext.MODE_CBC_ENCRYPT, k.aes, iv); var c := iv + a.update(t); a.finish(); var art := PackedByteArray([87 if vom_wirt else 71])
	return Marshalls.raw_to_base64(c + _mac(k.mac, art + c).slice(0, 16))
static func lies(k: Dictionary, vom_wirt: bool, text: String) -> Dictionary:
	if text.length() < 64 or text.length() > 4096: return {}
	var b := Marshalls.base64_to_raw(text); var n := b.size() - 32; if n < 16 or n % 16 != 0: return {}
	var c := b.slice(0, n + 16); if not Crypto.new().constant_time_compare(_mac(k.mac, PackedByteArray([87 if vom_wirt else 71]) + c).slice(0, 16), b.slice(n + 16)): return {}
	var a := AESContext.new(); a.start(AESContext.MODE_CBC_DECRYPT, k.aes, c.slice(0, 16)); var t := a.update(c.slice(16)); a.finish(); var rest := t[-1]; if rest < 1 or rest > 16: return {}
	var x: Variant = JSON.parse_string(t.slice(0, t.size() - rest).get_string_from_utf8()); return x if x is Dictionary else {}

# ------------------------------------------------------------------ Ein Dienst
class Weg:
	var nr := 0; var art := ""; var url := ""; var key := ""; var ws: WebSocketPeer; var offen := false; var war := false; var warte := 0.0; var pause := 1.0; var herz := 0.0; var still := 0.0; var alter := 0.0
	var http: HTTPClient; var post: Array = []; var laeuft := false; var post_t := 0.0; var tot_bis := 0; var leer := false; var fehler := 0
var code := ""
var wirt := false
var k := {}                                   ## Schluessel, sobald gerechnet
var _wege: Array[Weg] = []; var _th: Thread; var _m := Mutex.new(); var _raus: Array = []; var _ende := false; var _letzte := {}; var _hat_letzte := false; var _aus := false; var _wach := false; var _hol := false
var _ich := "zt" + Crypto.new().generate_random_bytes(10).hex_encode()
var _uhr := 0.0; var _uhr_da := false         ## Unterschied der eigenen Uhr zur Uhr des Dienstes

func oeffne(c: String, als_wirt: bool) -> void:
	code = c; wirt = als_wirt; var i := 0
	for q: Dictionary in dienste().treff: var w := Weg.new(); w.nr = i; w.art = q.art; w.url = str(q.url).trim_suffix("/"); w.key = str(q.get("schluessel", "peerjs")); _wege.append(w); i += 1
	_th = Thread.new(); _th.start(_faden)
## an = Kennung der Gegenseite (nur der Wirt braucht sie). ueber = nur diesen Dienst nehmen, -1 = alle
func sende(d: Dictionary, an := "", ueber := -1) -> void: _m.lock(); _raus.append([d, an, ueber]); _m.unlock()
func zu(letzte := {}) -> void: _m.lock(); _letzte = letzte; _hat_letzte = not letzte.is_empty(); _ende = true; _m.unlock()
func fertig() -> bool:
	if _th == null: return true
	if _th.is_alive(): return false
	_th.wait_to_finish(); _th = null; return true
## Alle Leitungen sofort neu aufbauen (die Adresse hat sich geaendert)
func wecke() -> void: _m.lock(); _wach = true; _m.unlock()
## Nur den Platz zurueckholen, den ein anderer hatte (PeerJS vergibt ihn einmal). Was steht, bleibt stehen
func nimm() -> void: _m.lock(); _hol = true; _m.unlock()
## Ueber diesen Dienst kann ich heute nichts mehr sagen (Tagesgrenze), ueber einen anderen schon: Dann zaehlt eine Frage erst, wenn sie dort ankommt. Der Gast schickt sie immer ueber alle
func stumm(nr: int) -> bool: var w := _wege[nr]; return w.art == "ntfy" and (_heute.n >= AM_TAG or Time.get_ticks_msec() < w.tot_bis) and _wege.any(func(x: Weg) -> bool: return x != w and x.offen)
func warte_ende() -> void: if _th: _th.wait_to_finish(); _th = null
## offen = Zahl der Dienste, die stehen · tot = alle versucht und keiner geht · leer = ein Dienst sagt: unter diesem Code ist niemand
func stand() -> Dictionary:
	var o := 0; var t := 0; var l := false
	for w in _wege: o += 1 if w.offen else 0; t += 1 if not w.offen and w.fehler > 0 else 0; l = l or w.leer
	return {offen = o, tot = t >= _wege.size(), leer = l}

func _faden() -> void:
	k = schluessel(code); var alt := Time.get_ticks_usec(); var adr := hash(_adr()); var adr_t := 0.0
	while true:
		var jetzt := Time.get_ticks_usec(); var dt := (jetzt - alt) * 1e-6; alt = jetzt; _m.lock(); var l := _raus; _raus = []; var e := _ende; var neu := _wach; _wach = false; var hol := _hol; _hol = false; _m.unlock()
		if hol: for w in _wege: if not w.offen and w.ws == null: w.warte = 0.0; w.pause = 1.0
		if neu: for w in _wege: w.war = false; _ab(w); w.warte = 0.0; w.fehler = 0; if w.http: w.http.close(); w.http = null; w.laeuft = false
		for q: Array in l: _verteile(q[0], q[1], q[2])
		if e and not _aus:
			_aus = true; _aus_t = 2.0 if _wege.any(func(w: Weg) -> bool: return w.offen) else .6; if _hat_letzte: _verteile(_letzte, "", -1)
		var ruhig := true
		for w in _wege: _pflege(w, dt); if w.laeuft or w.post.size() or not w.offen: ruhig = false
		if _aus: _aus_t -= dt; if ruhig or _aus_t <= 0.0: break
		adr_t += dt; if adr_t > 5.0: adr_t = 0.0; var h := hash(_adr()); if h != adr: adr = h; netz_neu.emit.call_deferred()
		OS.delay_msec(8 if not ruhig or not wirt else 30)
	for w in _wege:                                      # ganz loslassen: sonst haengt beim Beenden noch eine Frage beim Namensaufloeser (stun.gd schluss)
		if w.ws: w.ws.close(); w.ws.poll(); w.ws = null
		if w.http: w.http.close(); w.http = null
var _aus_t := 0.0
static func _adr() -> Array: var l := Array(IP.get_local_addresses()); l.sort(); return l
func _verteile(d: Dictionary, an: String, ueber: int) -> void:
	d = d.duplicate(); d.z = int(Time.get_unix_time_from_system() + _uhr); var t := packe(k, wirt, d); if t.length() > LANG: return
	for w in _wege: if (ueber < 0 or ueber == w.nr) and (w.art == "ntfy" or an != "" or not wirt): w.post = w.post.slice(-6); w.post.append([t, an, Time.get_ticks_msec()])
func _pflege(w: Weg, dt: float) -> void:
	if w.ws == null:
		w.warte -= dt; if w.warte > 0.0 or _aus: return
		w.ws = WebSocketPeer.new(); w.ws.heartbeat_interval = 20.0; w.ws.inbound_buffer_size = 131072; w.alter = 0.0; var u := ""
		if w.art == "ntfy": u = w.url.replace("http", "ws") + "/%s/ws?since=%s" % [k.gast if wirt else k.wirt, "30s" if wirt else "latest"]
		else: u = w.url + "?key=%s&id=%s&token=%s&version=1.5.4" % [w.key, k.wirt if wirt else _ich, k.marke if wirt else _ich.right(12)]
		if w.ws.connect_to_url(u) != OK: _ab(w); return
	w.ws.poll(); w.alter += dt; var z := w.ws.get_ready_state()
	if z == WebSocketPeer.STATE_CLOSED or not w.offen and w.alter > 8.0: _ab(w); return
	if z == WebSocketPeer.STATE_OPEN:
		w.still += dt; if w.art == "ntfy" and w.still > 120.0: _ab(w); return                         # ntfy meldet sich sonst alle 45 s
		if w.art == "peerjs": w.herz -= dt; if w.herz <= 0.0: w.herz = 25.0; w.ws.send_text("{\"type\":\"HEARTBEAT\"}")
		while w.ws.get_available_packet_count() > 0: w.still = 0.0; var t := w.ws.get_packet().get_string_from_utf8(); if t.length() < 8192: _lies(w, t)
	if w.art == "ntfy": _http(w, dt)
	elif w.offen and w.post.size():                                                                       # der Dienst prueft die Form der Nachricht und legt bei jeder anderen auf (geprueft 25.12.2026)
		for p: Array in w.post: if Time.get_ticks_msec() - int(p[2]) < 9000: w.ws.send_text(JSON.stringify({type = "CANDIDATE", dst = p[1] if wirt else k.wirt, payload = {candidate = {candidate = p[0]}, type = "data", connectionId = "zt"}}))
		w.post.clear()
func _ab(w: Weg) -> void:
	if w.ws: w.ws.close()
	if w.war and wirt: netz_neu.emit.call_deferred()
	w.ws = null; w.offen = false; w.war = false; w.fehler += 1; w.warte = w.pause; w.pause = minf(w.pause * 2.0, 60.0 if wirt else 4.0); w.still = 0.0
func _auf(w: Weg) -> void: w.offen = true; w.war = true; w.pause = 1.0; w.fehler = 0
func _lies(w: Weg, t: String) -> void:
	var d: Variant = JSON.parse_string(t); if not d is Dictionary: return
	if w.art == "ntfy":
		if (d.get("time") is float or d.get("time") is int) and not _uhr_da: _uhr = float(d.time) - Time.get_unix_time_from_system(); _uhr_da = true
		if d.get("event") == "open": _auf(w)
		elif d.get("event") == "message" and d.get("message") is String: _rein(w, d.message, "")
	else:
		match str(d.get("type")):
			"OPEN": _auf(w); w.herz = 25.0
			"CANDIDATE": var q: Variant = d.get("payload"); q = q.get("candidate") if q is Dictionary else null; q = q.get("candidate") if q is Dictionary else null; if q is String: _rein(w, q, str(d.get("src", "")).left(64))
			"EXPIRE": w.leer = true
			"ID-TAKEOVER": w.war = false; _ab(w); w.warte = 60.0; uebernommen.emit.call_deferred()                                          # ein anderer Rechner fuehrt die Runde jetzt unter demselben Code weiter: nicht darum streiten
			"ERROR", "ID-TAKEN": w.pause = maxf(w.pause, 8.0); _ab(w)
func _rein(w: Weg, t: String, von: String) -> void:
	var d := lies(k, not wirt, t); if d.is_empty(): return
	if _uhr_da and wirt and absf(float(d.get("z", 0)) - Time.get_unix_time_from_system() - _uhr) > 3700.0: return      # alte Aufnahme. Grosszuegig, weil Uhren falsch gehen
	d["_von"] = von; nachricht.emit.call_deferred(d, w.nr)
## Senden bei ntfy: kurze HTTPS-Anfrage, die Leitung bleibt fuer die naechste offen
func _http(w: Weg, dt: float) -> void:
	var jetzt := Time.get_ticks_msec(); if jetzt < w.tot_bis: w.post.clear(); return
	if w.http == null:
		if w.post.is_empty() and (wirt or w.alter > 6.0): return                                       # der Gast baut die Leitung schon vor, dann geht die Frage sofort hinaus
		w.http = HTTPClient.new(); w.post_t = 0.0; var ad := w.url.get_slice("://", 1); var pt := ad.rfind(":"); if w.http.connect_to_host(w.url.get_slice("://", 0) + "://" + (ad.left(pt) if pt > 0 else ad), int(ad.substr(pt + 1)) if pt > 0 else -1) != OK: w.http = null; w.tot_bis = jetzt + 15000; return
	w.http.poll(); w.post_t += dt; var s := w.http.get_status()
	if s in [HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR, HTTPClient.STATUS_DISCONNECTED] or w.laeuft and w.post_t > 8.0:
		w.http.close(); w.http = null; w.laeuft = false; w.fehler += 1 if w.post.size() else 0; if w.fehler > 3: w.tot_bis = jetzt + 15000
		return
	if w.laeuft:
		if s == HTTPClient.STATUS_BODY: w.http.read_response_body_chunk()
		elif s == HTTPClient.STATUS_CONNECTED:
			w.laeuft = false; var c := w.http.get_response_code()
			if c == 200: w.post.pop_front()
			elif c == 429: w.tot_bis = jetzt + 60000; w.post.clear()                                   # Grenze erreicht: Ruhe geben, der andere Dienst uebernimmt
			else: w.post.pop_front()
		return
	if s == HTTPClient.STATUS_CONNECTED and w.post.size():
		if not _zaehle(): w.post.clear(); return
		w.laeuft = true; w.post_t = 0.0; w.http.request(HTTPClient.METHOD_POST, "/" + (k.wirt if wirt else k.gast), ["Firebase: no", "Cache: " + ("yes" if wirt else "no"), "Content-Type: text/plain"], w.post[0][0])
