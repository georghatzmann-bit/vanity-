extends Node
## HOLEN: eine Seite aus dem Netz holen oder etwas hinschicken, ohne dass das Spiel dabei je stehen bleibt. Aufruf und Signal wie bei HTTPRequest.
## Warum nicht HTTPRequest mit use_threads: Nimmt die Gegenseite die Leitung an und sagt dann nichts (Hotel-WLAN, haengender Dienst), wartet Godot nach dem timeout im Hauptfaden
## auf den lesenden Faden, und der liest fuer immer. Das ganze Spiel stand (dev/test_fassung.gd, "haengender Server"). Hier liest ein eigener Faden nie blockierend und hoert nach frist von selbst auf.
##   var h := Holen.new(); h.frist = 6.0; add_child(h); h.request_completed.connect(...); h.request(adresse, kopfzeilen, HTTPClient.METHOD_GET, text)
signal request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray)
const TAKT := 8                                  ## ms zwischen zwei Blicken auf die Leitung: laenger wartet auch das Beenden nicht
var frist := 8.0; var grenze := 400000; var umwege := 3
var _f: Thread; var _a: Auftrag

class Auftrag extends RefCounted:
	var url := ""; var kopf := PackedStringArray(); var art := 0; var text := ""; var bis := 0; var grenze := 0; var umwege := 0
	var aus := false; var fertig := false          ## aus: vom Spiel gesetzt, fertig: vom Faden als Letztes gesetzt
	var ergebnis := HTTPRequest.RESULT_REQUEST_FAILED; var code := 0; var antwort := PackedStringArray(); var inhalt := PackedByteArray()
	func laufen() -> void:
		var wo := url
		for i in umwege + 1:
			code = 0; antwort = PackedStringArray(); inhalt = PackedByteArray(); ergebnis = _einmal(wo)
			if ergebnis != HTTPRequest.RESULT_SUCCESS or not code in [301, 302, 303, 307, 308]: break
			var neu := ""
			for z in antwort: if z.to_lower().begins_with("location:"): neu = z.substr(9).strip_edges()
			if neu == "" or i == umwege or wo.begins_with("https://") and not neu.begins_with("https://") and not neu.begins_with("/"): ergebnis = HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED; break
			wo = neu if not neu.begins_with("/") else wo.get_slice("://", 0) + "://" + wo.get_slice("://", 1).get_slice("/", 0) + neu
			if code == 303: art = HTTPClient.METHOD_GET; text = ""
		fertig = true
	func _weiter() -> bool: return not aus and Time.get_ticks_msec() < bis
	func _einmal(wo: String) -> int:
		var tls := wo.begins_with("https://"); if not tls and not wo.begins_with("http://"): return HTTPRequest.RESULT_CANT_CONNECT
		var rest := wo.get_slice("://", 1); var p := rest.find("/"); var q := rest.find("?"); if q >= 0 and (p < 0 or q < p): p = q
		var host := rest if p < 0 else rest.left(p); var pfad := "/" if p < 0 else rest.substr(p); if pfad.begins_with("?"): pfad = "/" + pfad
		var tor := 443 if tls else 80; if ":" in host: tor = int(host.get_slice(":", 1)); host = host.get_slice(":", 0)
		var c := HTTPClient.new(); c.blocking_mode_enabled = false; if c.connect_to_host(host, tor, TLSOptions.client() if tls else null) != OK: return HTTPRequest.RESULT_CANT_CONNECT
		var gefragt := false; var da := false; var lang := -1
		while _weiter():
			c.poll()
			match c.get_status():
				HTTPClient.STATUS_CANT_RESOLVE: return HTTPRequest.RESULT_CANT_RESOLVE
				HTTPClient.STATUS_CANT_CONNECT: return HTTPRequest.RESULT_CANT_CONNECT
				HTTPClient.STATUS_TLS_HANDSHAKE_ERROR: return HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR
				HTTPClient.STATUS_CONNECTION_ERROR: return HTTPRequest.RESULT_CONNECTION_ERROR
				HTTPClient.STATUS_DISCONNECTED: return HTTPRequest.RESULT_SUCCESS if da and lang < 0 else HTTPRequest.RESULT_CONNECTION_ERROR
				HTTPClient.STATUS_CONNECTED:
					if not gefragt:
						gefragt = true
						if c.request(art, pfad, kopf, text) != OK: return HTTPRequest.RESULT_REQUEST_FAILED
					elif da: return HTTPRequest.RESULT_SUCCESS if lang < 0 or inhalt.size() == lang else HTTPRequest.RESULT_CHUNKED_BODY_SIZE_MISMATCH
					elif c.has_response(): code = c.get_response_code(); antwort = c.get_response_headers(); return HTTPRequest.RESULT_SUCCESS          # Antwort ohne Inhalt
					else: return HTTPRequest.RESULT_NO_RESPONSE
				HTTPClient.STATUS_BODY:
					if not da: da = true; code = c.get_response_code(); antwort = c.get_response_headers(); lang = c.get_response_body_length()
					var stueck := c.read_response_body_chunk(); inhalt.append_array(stueck)
					if inhalt.size() > grenze: return HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED
					if lang >= 0 and inhalt.size() >= lang: return HTTPRequest.RESULT_SUCCESS
					if not stueck.is_empty(): continue
			OS.delay_msec(TAKT)
		return HTTPRequest.RESULT_TIMEOUT

func _init() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
func laeuft() -> bool: return _f != null
func request(url: String, kopf := PackedStringArray(), art := HTTPClient.METHOD_GET, text := "") -> Error:
	if _f != null: return ERR_BUSY
	if not url.begins_with("http://") and not url.begins_with("https://"): return ERR_INVALID_PARAMETER
	_a = Auftrag.new(); _a.url = url; _a.kopf = kopf; _a.art = art; _a.text = text; _a.grenze = grenze; _a.umwege = umwege; _a.bis = Time.get_ticks_msec() + int(frist * 1000.0)
	_f = Thread.new(); var e := _f.start(_a.laufen, Thread.PRIORITY_LOW); if e != OK: _f = null; _a = null
	return e
func _process(_dt: float) -> void:
	if _f == null or not _a.fertig: return
	var a := _a; _schluss(); request_completed.emit(a.ergebnis, a.code, a.antwort, a.inhalt)
func cancel_request() -> void: _schluss()
func _schluss() -> void:
	if _f == null: return
	_a.aus = true; _f.wait_to_finish(); _f = null; _a = null
func _notification(was: int) -> void: if was == NOTIFICATION_EXIT_TREE or was == NOTIFICATION_PREDELETE: _schluss()
