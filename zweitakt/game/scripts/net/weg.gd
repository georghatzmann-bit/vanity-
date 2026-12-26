extends Node
## DER WEG ZUEINANDER ohne Router-Einstellungen. Kind von net.gd, der einzige Benutzer.
## Gastgeber:  await miss_tor(port) -> bool (frei? und eigene Adresse messen) · auf(code) · upnp(ip) · schluss()
## Gast:       await verbinde(code) -> {peer, art, satz}   peer = fertig verbundenes ENet oder null, dann sagt satz warum
## Beide:      vorwaermen(code) · await runde_da(code) · vom_netz(p, d) (Nachricht "bruecke") · art = "" | wlan | vpn | ipv6 | direkt | bruecke
## ABLAUF: 1. Beide sammeln ihre Adressen (WLAN, IPv6, Internet ueber stun.gd, Freigabe). 2. Tausch ueber den Treffpunkt (vermittler.gd). 3. Beide klopfen gleichzeitig bei allen Adressen des anderen an, aus demselben
## Anschluss, den danach das Spiel benutzt. Dadurch machen beide Router von innen auf. 4. Der beste Weg, der antwortet, gewinnt: WLAN vor IPv6 vor direkt.
## Klappt das nicht: Verbindungsversuch bei allen Adressen (Router des Gastgebers ist offen) · Streuen (ein strenger Router: viele Anschluesse auf der einen, viele Versuche auf der anderen Seite) · Vorhersagen (beide streng, bruecke.gd ziel_port)
## · Freigabe beim Gast (dann kommt der Gastgeber zu ihm, also der Rollentausch) · Bruecke ueber einen Mitspieler · das Ganze ein zweites Mal mit frischem Anschluss · erst dann ein ehrlicher Satz mit dem, was als Naechstes hilft.
## Beide Seiten klopfen immer gleichzeitig: Wer aufmacht und wer beitritt, ist fuer die Router egal.
## BEIM AUFMACHEN ZAEHLT NUR DER TREFFPUNKT: Steht er, ist internet = "ja". Ueber das eigene Netz wird dann nichts gemeldet. Kam jemand nach allen Versuchen nicht herein, sagt er es dem Gastgeber (will = "aus").
const Code := preload("res://scripts/net/code.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Vermittler := preload("res://scripts/net/vermittler.gd")
const Stun := preload("res://scripts/net/stun.gd")
const Bruecke := preload("res://scripts/net/bruecke.gd")
const RANG := {wlan = 0, ipv6 = 1, direkt = 2, vpn = 3}
const VIELE := 220                           ## Anschluesse beim Streuen
const OFFEN_HALTEN := 15.0
const Upnp := preload("res://scripts/net/upnp.gd")
const ZEIT := 17000                          ## spaetestens dann gibt es eine Antwort
const SATZ_WEG := "Unter diesem Code läuft gerade keine Runde. Stimmt der Code noch?"
const SATZ_STUMM := "Dein Freund antwortet nicht. Läuft die Runde noch?"          ## sein Zettel haengt noch, aber dort ist niemand (abgestuerzt, Rechner aus)
const SATZ_ENDE := "Diese Runde ist schon zu Ende."
const SATZ_NETZ := "Dein Rechner ist gerade nicht im Internet. Versuch es gleich noch einmal."
const SATZ_TREFF := "Der Dienst, über den ihr euch findet, antwortet gerade nicht. Versuch es gleich noch einmal."
const SATZ_SPERRE := "Von hier aus komme ich gerade nicht zu deinem Freund durch. Mit dem Hotspot vom Handy klappt es meistens."
const SATZ_SPERRE_WIRT := "Zu deinem Freund komme ich gerade nicht durch. Nimmt er den Hotspot vom Handy, klappt es meistens."
## auch fuer zwei, die von aussen dieselbe Adresse haben und sich doch nicht erreichen (derselbe Anbieter-Router, Gaeste-WLAN): Tauschen hilft da nicht, ein Dritter schon
const SATZ_STRENG := "Euch beide bekomme ich gerade nicht zusammen. Macht ein dritter Freund die Runde auf, klappt es."
const SATZ_NIX := "Der Weg zu deinem Freund ist gerade zu. Lass ihn bei dir mitfahren: Mach du die Runde auf."
var net: Node
var art := ""
var mess := {v4 = [], v6 = [], router = "", da = 0}
var treff: Vermittler
var code := ""
var protokoll := []                          ## [ms, Text] fuer den Pruefstand, ohne Adressen
var zeiten := {}
var _alt: Array = []; var _bruecken: Array = []; var _klopfe := {}; var _gesehen := {}; var _je_min := 0; var _min_t := 0.0; var _halten := 0.0; var _frisch := 0.0; var _neu_t := -1.0; var _upnp := ""; var _lauf := ""; var _losung := {}
var _post: Array = []; var _vor := {}; var _anf := 0; var _anteil := 0.0; var _helfer := {}; var _auf_ms := 0; var _misst := false; var _miss_n := 0; var _still_t := 0.0; var _tot_t := 0.0; var _freigabe: Upnp; var _frei := ""

func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
func _exit_tree() -> void:
	if net.online and _bruecken.size(): net.leave(); OS.delay_msec(250)          # Spiel wird geschlossen: Der Abschied soll noch ueber die Bruecken hinaus
	schluss(); _vor_weg(); for v: Vermittler in _alt: v.warte_ende()
	for b: Bruecke in _bruecken: b.warte_ende()
	_freigabe_zu(); for f: Upnp in _alt_frei: f.ende()
	Stun.schluss()
	_alt.clear(); _bruecken.clear(); _alt_frei.clear()
func abschied_fertig() -> bool: return _alt.all(func(v: Vermittler) -> bool: return v.fertig()) and _bruecken.all(func(b: Bruecke) -> bool: return b.fertig()) and _alt_frei.all(func(f: Upnp) -> bool: return f.ruht())
func _notiz(t: String) -> void: protokoll.append([Time.get_ticks_msec() - _anf, t]); if protokoll.size() > 200: protokoll.pop_front()
func _schritt(t: String, a: float) -> void: _anteil = maxf(_anteil, a); if not _still: net.schritt.emit(t, _anteil)
var _still := false

# ------------------------------------------------------------------ Adressen
static func _glob6(a: String) -> bool: var k := a.get_slice(":", 0); return ":" in a and k.length() == 4 and k[0] in ["2", "3"]
## [[art, ip, port], ...] in der Reihenfolge, in der sie besser sind
static func kandidaten(tor: int, m: Dictionary, frei := "") -> Array:
	var l := []; var v6 := []; if (m.v6 as Array).size(): v6.append([m.v6[0], m.v6[1]])
	for a in IP.get_local_addresses():
		match Code.art(a):
			"lan": l.append(["wlan", a, tor])
			"vpn", "cgnat": l.append(["vpn", a, tor])
			"netz": l.append(["direkt", a, tor])
			"": if _glob6(a) and v6.size() < 4 and not v6.any(func(q: Array) -> bool: return q[0] == a): v6.append([a, tor])
	l = l.slice(0, 6); for q: Array in v6: l.append(["ipv6", q[0], q[1]])
	for q: Array in [m.v4, [frei, tor] if frei != "" else []]: if q.size() and not l.any(func(x: Array) -> bool: return x[1] == q[0] and x[2] == q[1]): l.append(["direkt", q[0], q[1]])
	l.sort_custom(func(a: Array, b: Array) -> bool: return RANG[a[0]] < RANG[b[0]]); return l
## Fremde Angaben: nur echte Adressen, hoechstens zwoelf. Nie an den eigenen Rechner oder an alle im Netz
static func pruefe_k(x: Variant) -> Array:
	var l := []; if not x is Array: return l
	for q: Variant in x:
		if l.size() >= 12 or not q is Array or q.size() != 3 or not RANG.has(q[0]) or not q[1] is String or not (q[2] is float or q[2] is int): continue
		var ip: String = q[1]; var port := int(q[2]); if port < 1024 or port > 65535 or ip.length() > 45 or not ip.is_valid_ip_address(): continue
		if ":" in ip:
			if not _glob6(ip) or not Stun.kann6(): continue
		elif not Code.art(ip) in ["lan", "vpn", "cgnat", "netz"] or ip.ends_with(".255"): continue
		l.append([q[0], ip, port])
	return l
static func _art_von(ip: String, l: Array) -> String:
	for q: Array in l: if q[1] == ip: return q[0]
	if ":" in ip: return "ipv6"
	return {lan = "wlan", vpn = "vpn", cgnat = "vpn"}.get(Code.art(ip), "direkt")
static func _oeffentlich(l: Array) -> Array: var r := l.filter(func(q: Array) -> bool: return q[0] == "direkt"); return r[0] if r.size() else []

# ------------------------------------------------------------------ Gastgeber
## Ist der Port frei? Dabei gleich nachsehen, wie er von aussen aussieht. Der Router merkt sich das, das Spiel uebernimmt denselben Port
func miss_tor(port: int, sek := .75) -> bool:
	var u := PacketPeerUDP.new(); if u.bind(port, "*", 262144) != OK: return false
	if net.treff_an: mess = await Stun.messen(u, sek)
	u.close(); return true
## Runde aufmachen, ohne Meldungen und ohne die Runde selbst anzufassen: {peer, port, code} oder peer = null. Mit c bleibt ein bestehender Code (neuer Gastgeber, gleiche Runde)
func oeffne(c := "", port := 24555) -> Dictionary:
	abbruch(); var g := _g; _vor_weg()
	for p: int in [port, port + 10, port + 20, port + 30]:                      # ein zweites Spiel auf demselben Rechner nimmt den naechsten Port
		var frei: bool = await miss_tor(p); if _vorbei(g): return {peer = null, port = 0, code = ""}
		var e := ENetMultiplayerPeer.new(); if not frei or e.create_server(p, net.MAX + 8) != OK: continue
		if net.treff_an: auf(c if c.length() == Code.KURZ else Code.neu())
		return {peer = e, port = p, code = code}
	return {peer = null, port = 0, code = ""}
func auf(c: String) -> void:
	schluss(); code = c; _anf = Time.get_ticks_msec(); _auf_ms = _anf; _lauf = Crypto.new().generate_random_bytes(4).hex_encode(); _upnp = ""; _halten = OFFEN_HALTEN; _frisch = 21600.0; _still_t = 0.0; _miss_n = 0; _tot_t = 0.0; _treff_auf(true); _aushang.call_deferred()
	if int(mess.da) == 0: _neu_t = .3
func _treff_auf(wirt: bool) -> void:
	treff = Vermittler.new(); treff.nachricht.connect(_vom_treff.bind(treff)); treff.netz_neu.connect(func() -> void: if _neu_t < 0.0: _neu_t = 1.5); if wirt: treff.uebernommen.connect(net.umzug.nachsehen)
	treff.oeffne(code, wirt)
func upnp(ip: String) -> void: if ip != _upnp: _upnp = ip; _aushang()
func _zettel() -> Dictionary: var u: Dictionary = net.umzug.ausweis_wirt(_lauf); return {a = "wirt", lauf = _lauf, v = Paket.PROTO, name = str(net.runde.name), wer = net._name(), wnr = u.nr, amt = u.amt, n = u.n, max = int(net.runde.max), r = mess.router if mess.da > 0 else ("zu" if _miss_n >= 2 else "?"), k = kandidaten(net._port, mess, _upnp)}
func _aushang() -> void:
	if not treff or not net.online or not net.gastgeber: return
	treff.sende(_zettel()); for id: String in _klopfe: var q: Dictionary = _klopfe[id]; var z := _zettel(); z.fuer = id; q.bis = maxi(q.bis, Time.get_ticks_msec() + 6000); treff.sende(z, q.von, q.woher)          # wer gerade anklopft, erfaehrt die neue Adresse sofort
func schluss() -> void:
	if treff: treff.zu({a = "wirt", zu = true, lauf = _lauf} if treff.wirt else {}); treff.nachricht.disconnect(treff.nachricht.get_connections()[0].callable); _alt.append(treff); treff = null
	for b: Bruecke in _bruecken: if not b.hilft: b.stopp(900)          # wer fuer andere weiterleitet, tut das auch noch, wenn er selbst die Runde verlaesst (endet von allein)
	for q: Dictionary in _klopfe.values(): _viele_zu(q)
	_klopfe.clear(); _gesehen.clear(); _helfer.clear(); art = ""; _neu_t = -1.0; code = ""
func _viele_zu(q: Dictionary) -> void: for u: PacketPeerUDP in q.get("viele", []): u.close()
func _enet() -> ENetConnection: return net._peer.host if net._peer and net._peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED else null
func _vom_treff(d: Dictionary, woher: int, wer: Vermittler) -> void:
	if wer != treff: return
	if not treff.wirt: _post.append(d); return
	if not net.online or not d.get("id") is String or not d.a in ["gast", "frage"]: return
	var id := (d.id as String).left(16); var s := "%s:%d" % [id, int(Paket.zahl(d, "nr", 0, 99, 0))]; if _gesehen.has(s) or _je_min > 60: return
	if d.get("w") is Dictionary and str(d.w.get("lauf", "")) == _lauf: return                          # meine eigene Frage nach einem zweiten Gastgeber
	if treff.stumm(woher): return
	_gesehen[s] = true; _je_min += 1; var z := _zettel(); z.fuer = id; z.nr = int(Paket.zahl(d, "nr", 0, 99, 0)); var von := str(d.get("_von", ""))
	if d.a == "frage":
		treff.sende(z, von, woher); if d.get("w") is Dictionary: net.umzug.zweiter(d.w)
		return
	if d.get("will") == "aus": net._kam_nicht(Paket.name_(d.get("name")), "gleich" if d.get("gleich") == true else str(d.get("r", ""))); _klopfe_weg(id); return
	var k := pruefe_k(d.get("k")); var q: Dictionary = _klopfe.get(id, {}); var neu := q.is_empty(); q.k = k if k.size() or neu else q.k; q.r = str(d.get("r", "")); q.losung = Vermittler.losung(treff.k, id); q.bis = Time.get_ticks_msec() + 9000; q.naechst = 0; q.anf = Time.get_ticks_msec(); q.von = von; q.woher = woher; _klopfe[id] = q
	match str(d.get("will", "")):
		"streu": var o := _oeffentlich(k); if o.size(): q.streu = Bruecke.streu_neu(o[1], o[2])                          # der Gast hat viele Anschluesse offen, wir versuchen viele Nummern
		"viele": var o := _oeffentlich(k); if o.size() and not q.has("viele"): q.viele = _viele(o, Bruecke.klopf(Bruecke.VOM_WIRT, q.losung)); q.viele_z = o
		"zaehl": _zaehl_wirt(q, k, Stun.pruefe_muster(d.get("mu")), z); return
		"bruecke": _frag_helfer(id, q); return
	treff.sende(z, von, woher)
func _klopfe_weg(id: String) -> void: if _klopfe.has(id): _viele_zu(_klopfe[id]); _klopfe.erase(id)
## Beide Router streng: eigenes Muster nachsehen, dem Gast sagen und die Nummern durchgehen, die sein Router gleich vergibt
func _zaehl_wirt(q: Dictionary, k: Array, m: Array, z: Dictionary) -> void:
	var t := treff; var o := _oeffentlich(k); var ich: Array = await Stun.zaehler() if m.size() and o.size() else []; if treff != t or t == null: return
	z.mu = ich; if ich.size(): q.streu = Bruecke.streu_neu(o[1], o[2], m); q.bis = Time.get_ticks_msec() + 6000
	t.sende(z, q.von, q.woher)
func _viele(o: Array, p: PackedByteArray) -> Array:
	var l := []; for i in VIELE: var u := PacketPeerUDP.new(); if u.bind(0, "0.0.0.0", 65536) == OK: u.set_dest_address(o[1], o[2]); u.put_packet(p); l.append(u)
	return l
func _process(dt: float) -> void:
	for i in range(_alt.size() - 1, -1, -1): if _alt[i].fertig(): _alt.remove_at(i)
	for i in range(_bruecken.size() - 1, -1, -1): if _bruecken[i].fertig(): _bruecken.remove_at(i)
	for i in range(_alt_frei.size() - 1, -1, -1): if _alt_frei[i].ruht(): _alt_frei.remove_at(i)
	if _vor.size() and Time.get_ticks_msec() - int(_vor.t) > 90000: _vor_weg()
	if treff == null or not treff.wirt or not net.gastgeber: return
	_min_t += dt; if _min_t > 60.0: _min_t = 0.0; _je_min = 0
	if net._peer and net._peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED and not _misst: _neu_binden(); return
	var h := _enet(); if h == null: return
	var sperre := _sperre(); if sperre: sperre.lock()
	_wirt_takt(h, dt); if sperre: sperre.unlock()
	_neu_t -= dt if _neu_t > 0.0 else 0.0; if _neu_t > -.9 and _neu_t <= 0.0: _neu_t = -1.0; if int(mess.da) == 0 or Time.get_ticks_msec() - _auf_ms > 8000: _nachmessen()
	var s := treff.stand(); var da := int(s.offen) > 0; var alt: String = net.internet
	_tot_t = _tot_t + dt if not da and bool(s.tot) else 0.0
	if da: net.internet = "ja"; net.grund = ""
	elif _tot_t > 3.0: net.internet = "nein"; net.grund = "treffpunkt"
	if net.internet != alt and net.internet != "":
		net._internet_da(); if alt == "nein": net.umzug.nachsehen()          # mein Internet war weg: vielleicht fahren die anderen schon woanders
## Der Netz-Faden (leitung.gd) benutzt denselben Anschluss: vorher sperren
func _sperre() -> Mutex: var l: Variant = net.get("_leitung"); var m: Variant = l.get("sperre") if l is Object else null; return m if m is Mutex else null
## [ip, port] der Gegenstelle oder []
func _gegen(p: int) -> Array:
	var m := _sperre(); if m: m.lock()
	var w: ENetPacketPeer = net._peer.get_peer(p) if _enet() and (p == 1 and not net.gastgeber or net._da.has(p)) else null; var a := [w.get_remote_address(), w.get_remote_port()] if w else []
	if m: m.unlock()
	return a
## Adresse eines Verbundenen, wenn die Sperre schon gehalten wird
func _gegen_offen(p: int) -> String: var w: ENetPacketPeer = net._peer.get_peer(p) if net._peer else null; return w.get_remote_address() if w else ""
func _wirt_takt(h: ENetConnection, dt: float) -> void:
	_still_t += dt; if _still_t > 3.0: _still_t = 0.0; if h.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_PACKETS) == 0 and net._nr.size() and _neu_t < 0.0: _neu_t = .1          # seit 3 s kommt von niemandem etwas: liegt wohl am eigenen Netz, gleich nachsehen statt auf den Abbruch zu warten
	var jetzt := Time.get_ticks_msec()
	for id: String in _klopfe.keys():
		var q: Dictionary = _klopfe[id]; if jetzt > int(q.bis): _viele_zu(q); _klopfe.erase(id); continue
		var kw := Bruecke.klopf(Bruecke.VOM_WIRT, q.losung)
		if jetzt >= int(q.naechst): q.naechst = jetzt + (60 if jetzt - int(q.anf) < 1500 else 200); for z: Array in q.k: h.socket_send(z[1], z[2], kw)
		if q.has("streu") and q.streu.z.size() and net._da.keys().any(func(p: int) -> bool: return _gegen_offen(p) == q.streu.ip): q.erase("streu")          # er ist drin: nicht weiter Nummern verbrauchen, sonst passt die Vorhersage beim naechsten Mal nicht
		if q.has("streu"): q.streu.rest = minf(q.streu.rest + dt * (Bruecke.SCHNELL if q.streu.z.size() else Bruecke.STREU), 40.0); while q.streu.rest >= 1.0: q.streu.rest -= 1.0; h.socket_send(q.streu.ip, Bruecke.streu_port(q.streu), kw)
		if q.has("viele"):
			for u: PacketPeerUDP in q.viele:
				if u.get_available_packet_count() == 0 or Bruecke.ist_klopf(u.get_packet(), q.losung) != Bruecke.VOM_GAST: continue
				var v := [u.get_packet_ip(), u.get_packet_port()]; var i := PacketPeerUDP.new(); i.bind(0, "127.0.0.1", 262144); (q.viele as Array).erase(u); _viele_zu(q); q.erase("viele"); u.set_dest_address(v[0], v[1]); u.put_packet(kw)
				var b := Bruecke.new(); b.starte(u, i, q.losung, ["127.0.0.1", net._port], [v]); _bruecken.append(b); break
	_halten -= dt; if _halten <= 0.0:
		_halten = OFFEN_HALTEN; var n4 := 0; var n6 := 0; for z: Array in Stun.ziele():
			var s6 := ":" in str(z[0]); n6 += 1 if s6 else 0; n4 += 0 if s6 else 1; if s6 and n6 > 1 or not s6 and n4 > 2: continue
			h.socket_send(z[0], z[1], Stun.frage())
	_frisch -= dt; if _frisch <= 0.0: _frisch = 21600.0; _aushang()
## Neue Adresse (Router neu verbunden, anderes WLAN)? Mit einem zweiten Anschluss nachsehen. Ist sonst niemand da, wird der Spiel-Anschluss neu vermessen
func _nachmessen() -> void:
	if _misst: return
	_misst = true; var t := treff; var u := PacketPeerUDP.new(); u.bind(0, "*"); var m: Dictionary = await Stun.messen(u, 1.5); u.close(); _misst = false; if treff != t or t == null: return
	_miss_n += 1; if int(m.da) == 0: if int(mess.da) == 0: _neu_t = 2.0 if _miss_n < 3 else 45.0          # noch nie eine Antwort: weiter versuchen
	if int(m.da) == 0: return
	var ip := str((m.v4 as Array)[0]) if (m.v4 as Array).size() else ""; var war := str((mess.v4 as Array)[0]) if (mess.v4 as Array).size() else ""
	if ip != war: t.wecke()                                                                              # die Leitung zum Treffpunkt ist dann auch tot, merkt es aber erst spaet
	if net._nr.is_empty() and (int(mess.da) == 0 or ip != war): _neu_binden(); return
	if int(mess.da) == 0: mess.da = m.da; mess.router = m.router
	if ip != "" and ip != war: mess.v4 = [ip, mess.v4[1] if (mess.v4 as Array).size() else net._port]
	mess.v6 = [m.v6[0], net._port] if (m.v6 as Array).size() else []; _aushang()
## Der Spiel-Anschluss ist weg oder taugt nicht mehr: am selben Port neu aufmachen. Code und Runde bleiben
func _neu_binden() -> void:
	_misst = true; var t := treff; net._peer_weg(); await get_tree().create_timer(.3, true, false, true).timeout; if treff != t: _misst = false; return
	for i in 5:
		if await miss_tor(net._port, 1.2) and treff == t and net._peer_neu(): break
		if treff != t: break
		await get_tree().create_timer(1.0 + i, true, false, true).timeout; if treff != t: break
	_misst = false; if treff == t: _aushang()

# ------------------------------------------------------------------ Bruecke ueber einen Mitspieler
func _frag_helfer(id: String, q: Dictionary) -> void:
	var l: Array = net._nr.keys().filter(func(p: int) -> bool: return _gegen(p).size() > 0); l.sort_custom(func(a: int, b: int) -> bool: return int(net.players[net._nr[a]].ping) < int(net.players[net._nr[b]].ping))
	_helfer[id] = {n = l.size(), t = Time.get_ticks_msec()}
	if l.is_empty(): var z := _zettel(); z.fuer = id; z.ueber = []; treff.sende(z, q.von, q.woher); return
	for p: int in l.slice(0, 2): net._an(p, {t = "bruecke", id = id, losung = (q.losung as PackedByteArray).hex_encode(), k = q.k, gr = q.r, wr = mess.router, w = (mess.v4 as Array).duplicate()})
## Nachricht "bruecke". Beim Mitspieler: hilf aus. Beim Gastgeber: die Adressen des Helfers sind da
func vom_netz(_von: int, d: Dictionary) -> void:
	var id := Paket.wort(d, "id", 16); if id == "": return
	if net.gastgeber:
		if not _klopfe.has(id) or not _helfer.has(id) or treff == null: return
		var q: Dictionary = _klopfe[id]; var y := pruefe_k(d.get("y")); var x := pruefe_k(d.get("x")); if x.is_empty(): return
		(q.k as Array).append_array(y); q.k = (q.k as Array).slice(-24); q.bis = Time.get_ticks_msec() + 9000; q.anf = Time.get_ticks_msec(); var z := _zettel(); z.fuer = id; z.ueber = x; z.viele = d.get("sa") == true
		if d.get("sb") == true and not q.has("viele"): var o := _oeffentlich(y); if o.size(): q.viele = _viele(o, Bruecke.klopf(Bruecke.VOM_WIRT, q.losung))          # unser Router ist streng: viele Anschluesse, der Helfer probiert durch
		treff.sende(z, q.von, q.woher); return
	if _bruecken.size() >= 3: for b: Bruecke in _bruecken: if b.hilft and Time.get_ticks_msec() - b.lebt > 4000: b.stopp()          # liegengebliebene zu, sonst ist kein Platz
	if _bruecken.size() >= 6: return
	var losung := Paket.wort(d, "losung", 16).hex_decode(); var k := pruefe_k(d.get("k")); if losung.size() != 8 or k.is_empty() or not net._peer: return
	var ziel := _gegen(1); if ziel.is_empty(): return
	var a := PacketPeerUDP.new(); var b := PacketPeerUDP.new(); if a.bind(0, "*", 262144) != OK or b.bind(0, "*", 262144) != OK: return
	var ta := a.get_local_port(); var tb := b.get_local_port(); var mb := {}; var miss := func() -> void: mb.merge(await Stun.messen(b, .6)); mb.fertig = true
	miss.call(); var ma: Dictionary = await Stun.messen(a, .6); while not mb.has("fertig"): await get_tree().process_frame
	if not net.online: a.close(); b.close(); return
	var br := Bruecke.new(); br.hilft = true; var og := _oeffentlich(k); var wv: Variant = d.get("w"); var ow := _oeffentlich(pruefe_k([["direkt", wv[0], wv[1]]])) if wv is Array and wv.size() == 2 else []
	var sa: bool = ma.router == "gleich" and str(d.get("gr")) == "streng" and og.size() > 0; var sb: bool = mb.router == "gleich" and str(d.get("wr")) == "streng" and ow.size() > 0          # wer von beiden einen strengen Router hat, macht viele Anschluesse auf, wir probieren durch
	br.starte(a, b, losung, [], k.map(func(q: Array) -> Array: return [q[1], q[2]]), [ziel], Bruecke.streu_neu(og[1], og[2]) if sa else {}, Bruecke.streu_neu(ow[1], ow[2]) if sb else {}); _bruecken.append(br); net._an(1, {t = "bruecke", id = id, x = kandidaten(ta, ma), y = kandidaten(tb, mb), sa = sa, sb = sb})

# ------------------------------------------------------------------ Gast
## Schon beim Oeffnen der Seite: eigene Adresse messen. Steht der Code da: Treffpunkt aufbauen. Spart beim Klick eine knappe Sekunde
func vorwaermen(c := "") -> void:
	if net.online or not net.treff_an: return
	if _vor.is_empty() or _vor.has("mt") and Time.get_ticks_msec() - int(_vor.mt) > 20000 and c == "":
		_vor_weg(); var u := PacketPeerUDP.new(); if u.bind(0, "*", 262144) != OK: return
		var v := {t = Time.get_ticks_msec(), udp = u, mess = {}, code = "", treff = null, post = [], misst = true}; _vor = v; _miss_vor(v)
	if c != "" and _vor.code != c:
		if _vor.treff: _vor.treff.zu(); _alt.append(_vor.treff)
		var v := _vor; v.t = Time.get_ticks_msec(); v.code = c; v.post = []; var ve := Vermittler.new(); v.treff = ve; ve.nachricht.connect(func(d: Dictionary, _w: int) -> void: if v.treff == ve: v.post.append(d)); ve.oeffne(c, false)
func _miss_vor(v: Dictionary) -> void: var m: Dictionary = await Stun.messen(v.udp, 1.2); v.mess = m; v.mt = Time.get_ticks_msec(); v.misst = false
func _vor_weg() -> void:
	if _vor.is_empty(): return
	if _vor.treff: _vor.treff.zu(); _alt.append(_vor.treff)
	_vor.udp.close(); _vor = {}
## Laeuft unter diesem Code eine Runde? {} oder {name, wer, n, max, passt}. Kostet eine Nachricht, also nicht dauernd fragen
func runde_da(c: String) -> Dictionary:
	var v := Vermittler.new(); var da := []; v.nachricht.connect(func(d: Dictionary, _w: int) -> void: da.append(d)); v.oeffne(c, false); var id := Crypto.new().generate_random_bytes(6).hex_encode(); v.sende({a = "frage", id = id, nr = 1}); var bis := Time.get_ticks_msec() + 4000; var e := {}
	while Time.get_ticks_msec() < bis and e.is_empty() and is_inside_tree() and not v.stand().leer:
		await get_tree().process_frame
		for d: Dictionary in da: if d.get("fuer") == id: e = {name = Paket.wort(d, "name", 24), wer = Paket.name_(d.get("wer")), n = int(Paket.zahl(d, "n", 1, 16, 1)), max = int(Paket.zahl(d, "max", 1, 16, 8)), passt = int(Paket.zahl(d, "v", 0, 99999, 0)) == Paket.PROTO}
	v.zu(); _alt.append(v); return e

## Fuehrt noch jemand unter demselben Code eine Runde? w = meine Angaben (umzug.gd), der andere erfaehrt sie mit derselben Frage. -> [war ein Dienst da, {nr, amt, n, lauf} oder {}]
func zweiter(w: Dictionary) -> Array:
	var ich := _lauf; var v := Vermittler.new(); var da := []; v.nachricht.connect(func(d: Dictionary, _w: int) -> void: da.append(d)); v.oeffne(code, false); var id := Crypto.new().generate_random_bytes(6).hex_encode(); v.sende({a = "frage", id = id, nr = 1, w = w}); var bis := Time.get_ticks_msec() + 4000; var e := {}; var offen := false
	while Time.get_ticks_msec() < bis and e.is_empty() and is_inside_tree():
		await get_tree().process_frame; offen = offen or int(v.stand().offen) > 0
		for d: Dictionary in da: if d.get("fuer") == id and str(d.get("lauf", "")) != ich and d.get("zu") != true: e = {nr = d.get("wnr"), amt = d.get("amt"), n = d.get("n"), lauf = d.get("lauf")}
	v.zu(); _alt.append(v); return [offen, e]

var meide := ""                              ## Lauf eines Gastgebers, der sich verabschiedet hat: sein Zettel haengt noch, fuehrt aber ins Leere
var _war_lauf := ""; var _z_lauf := ""; var _lebt := false          ## _lebt = der Gastgeber hat mir selbst geantwortet, nicht nur sein Zettel haengt da
var _udp: PacketPeerUDP; var _tor := 0; var _id := ""; var _nr := 0; var _ziele := []; var _wirt := {}; var _treffer := {}; var _erst := 0; var _antwort_t := 0; var _frage_t := 0; var _ueber: Variant = null; var _g := 0; var _satz := ""; var _klopf_t := 0; var _spreu := {}; var _ueber_viele := false; var _spaet := false; var _stun_t := 0; var _z_ich := []; var _z_er: Variant = null
func _ms() -> int: return Time.get_ticks_msec()
func _vorbei(g: int) -> bool: return g != _g or not is_inside_tree()
func abbruch() -> void: _g += 1; _udp_zu(); _freigabe_zu(); schluss()
## Freigabe am eigenen Router, solange es woanders klemmt: Geht sie auf, kommt der Gastgeber zu uns herein. Das ist der Rollentausch, ohne dass jemand neu aufmachen muss
func _freigabe_an(g: int) -> void:
	if _freigabe or not net.upnp_an: return
	_freigabe = Upnp.new(); _notiz("Freigabe am eigenen Router versucht"); _freigabe.fertig.connect(func(ok: bool, ip: String, _w: String) -> void: _frei_bis = 0; if ok and not _vorbei(g): _frei = ip; _frei_bis = _ms() + 2500; _notiz("Freigabe da"); _frag())
	_frei_bis = _ms() + 6000; _freigabe.oeffne(_tor)
var _frei_bis := 0          ## so lange lohnt das Warten: erst auf die Antwort des eigenen Routers, dann auf den Gastgeber, der dort hereinkommt
func _freigabe_zu() -> void: if _freigabe: _freigabe.lass(); _alt_frei.append(_freigabe); _freigabe = null; _frei = ""
var _alt_frei: Array[Upnp] = []
func _udp_zu() -> void: if _udp: _udp.close(); _udp = null
func _udp_auf() -> bool:
	if _udp: return true
	_udp = PacketPeerUDP.new(); if _udp.bind(_tor, "*", 262144) != OK: _udp = null; return false
	_tor = _udp.get_local_port(); return true
func _fertig(g: int, satz: String, peer: ENetMultiplayerPeer = null, a := "") -> Dictionary:
	if g == _g and (peer == null or _frei == ""): _freigabe_zu()          # kam er ueber die Freigabe herein, bleibt sie, bis die Runde verlassen wird
	if g == _g and peer: _war_lauf = str(_wirt.get("lauf", ""))
	if g == _g: _udp_zu(); schluss(); art = a
	elif peer: peer.close(); peer = null
	_notiz("drin: " + a if peer else "nein: " + satz); return {peer = peer, art = a, satz = satz}
## Von aussen dieselbe Adresse wie der Gastgeber
func _gleiche_adresse() -> bool: var o := _oeffentlich(_ziele); return (mess.v4 as Array).size() > 0 and o.size() > 0 and o[1] == mess.v4[0]
func _frag(will := "") -> void: _nr += 1; _frage_t = _ms(); treff.sende({a = "gast", id = _id, nr = _nr, v = Paket.PROTO, r = mess.router if int(mess.da) > 0 else "zu", k = kandidaten(_tor, mess, _frei), will = will, mu = _z_ich, name = net._name(), gleich = will == "aus" and _gleiche_adresse()})
## Post vom Treffpunkt. Der Zettel des Gastgebers kommt oft schon vor seiner Antwort: dann wird gleich angeklopft
func _lies_post() -> void:
	while _post.size():
		var d: Dictionary = _post.pop_front(); if d.get("a") != "wirt": continue
		var fuer := str(d.get("fuer", "")); var live := fuer == _id; var la := str(d.get("lauf", "")); if la != "" and (la == meide or la == _lauf): continue          # der alte Zettel, oder mein eigener von vorhin
		if d.get("zu") == true:
			if _antwort_t == 0: _satz = SATZ_ENDE
			continue
		if live and d.has("ueber"):
			if _ueber == null: _ueber = pruefe_k(d.ueber); _ueber_viele = d.get("viele") == true
			continue
		if live and d.has("mu"): _z_er = Stun.pruefe_muster(d.mu)
		if int(Paket.zahl(d, "v", 0, 99999, 0)) != Paket.PROTO: _satz = net.Fassung.streit(int(Paket.zahl(d, "v", 0, 99999, 0))); continue
		_satz = ""; if _antwort_t > 0 and not live: continue
		if not live and la != _z_lauf: _z_lauf = la; if _still and _nr > 0 and _nr < 5 and la != _war_lauf: _frag()          # ein neuer Gastgeber hat gerade aufgemacht: gleich fragen, nicht erst beim naechsten Mal
		if _wirt.get("r") == "?" and str(d.get("r")) != "?": _spaet = true
		_wirt = d; var k := pruefe_k(d.get("k")); if k.size(): _ziele = k; _klopf_t = 0
		if live:
			_lebt = true; if int(Paket.zahl(d, "n", 1, 99, 1)) >= int(Paket.zahl(d, "max", 1, 99, 8)): _satz = "Die Runde ist voll."
			if _antwort_t == 0: _antwort_t = _ms(); _notiz("Antwort vom Gastgeber"); _schritt("Runde gefunden. Verbinde", .4)
## Anklopfen und hoeren, wer antwortet
func _klopfen(t: int, dt: float) -> void:
	if _udp == null: return
	var p := Bruecke.klopf(Bruecke.VOM_GAST, Vermittler.losung(treff.k, _id)) if treff and treff.k.size() else PackedByteArray(); if p.is_empty(): return
	if t - _klopf_t > (60 if t - maxi(_antwort_t, _anf) < 2000 else 160): _klopf_t = t; for z: Array in _ziele: if _udp.set_dest_address(z[1], z[2]) == OK: _udp.put_packet(p)
	if _spreu.size(): Bruecke.streue(_udp, _spreu, dt, p)
	if int(mess.da) == 0 and t - _stun_t > 400: _stun_t = t; for z: Array in Stun.ziele(): if _udp.set_dest_address(z[0], z[1]) == OK: _udp.put_packet(Stun.frage())          # die Messung kam leer zurueck (langsamer Namensdienst?): nebenher weiter fragen
	while _udp.get_available_packet_count() > 0:
		var b := _udp.get_packet()
		if Bruecke.ist_klopf(b, p.slice(5)) != Bruecke.VOM_WIRT: _spaete_messung(b); continue
		var s := "%s|%d" % [_udp.get_packet_ip(), _udp.get_packet_port()]; if _treffer.has(s): continue
		_treffer[s] = [_art_von(_udp.get_packet_ip(), _ziele), _udp.get_packet_ip(), _udp.get_packet_port()]; if _erst == 0: _erst = t; _schritt("Der Weg ist frei", .65)
		_notiz("Weg offen: " + str(_treffer[s][0]))
func _spaete_messung(b: PackedByteArray) -> void:
	if mess.router != "" or _nr == 0: return
	var r := Stun.lies(b); if r.is_empty(): return
	var f := "v6" if ":" in str(r[0]) else "v4"; if (mess[f] as Array).is_empty(): mess[f] = [r[0], r[1]]; mess.da += 1; _notiz("Adresse nachgereicht"); _frag()
	elif f == "v4": mess.da += 1; mess.router = "gleich" if mess.v4 == [r[0], r[1]] else "streng"
## Der beste Weg, der geantwortet hat. Kurz warten, wenn noch ein besserer kommen kann
func _bester(t: int) -> Array:
	if _treffer.is_empty(): return []
	var l: Array = _treffer.values(); l.sort_custom(func(a: Array, b: Array) -> bool: return RANG[a[0]] < RANG[b[0]]); var haus := _gleiche_adresse(); var sechs: bool = (mess.v6 as Array).size() > 0 and _ziele.any(func(q: Array) -> bool: return q[0] == "ipv6")
	var w := 0; if l[0][0] != "wlan" and haus: w = 220
	elif l[0][0] in ["direkt", "vpn"] and (sechs or l[0][0] == "vpn"): w = 200
	return l[0] if t - _erst >= w else []
func _verbindung(g: int, z: Array, lokal: int, sek: float) -> ENetMultiplayerPeer:
	_udp_zu(); var p := ENetMultiplayerPeer.new(); if p.create_client(z[1], z[2], 0, 0, 0, lokal) != OK: return null
	var bis := _ms() + int(sek * 1000.0)
	while _ms() < bis and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
		p.poll(); if p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING: await get_tree().process_frame
		if _vorbei(g): p.close(); return null
	if p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: return p
	p.close(); _notiz("Weg %s antwortet, aber das Spiel kommt nicht durch" % z[0]); return null
## Ohne Antwort beim Anklopfen: echte Verbindungsversuche bei allen Adressen auf einmal. Hilft, wenn der Router des Gastgebers offen ist, unserer aber jedem Ziel eine neue Nummer gibt. Kennung 1 = der Gastgeber merkt davon nichts
func _probe(g: int, sek: float) -> Array:
	var meine := IP.get_local_addresses(); var l := _ziele.filter(func(z: Array) -> bool: return z[0] != "wlan" or Array(meine).any(func(a: String) -> bool: return a.get_slice(".", 0) + a.get_slice(".", 1) + a.get_slice(".", 2) == str(z[1]).get_slice(".", 0) + str(z[1]).get_slice(".", 1) + str(z[1]).get_slice(".", 2)))
	_udp_zu(); if l.is_empty(): return []
	# Je Adresse eine eigene Verbindung, denn Godot laesst pro ENetConnection nur einen Versuch zu. Der eigene Anschluss gehoert der oeffentlichen Adresse: Dorthin hat der Gastgeber schon aufgemacht
	var o := _oeffentlich(l); var da := {}; if o.is_empty(): o = l[0]
	for z: Array in l:
		var h := ENetConnection.new(); if h.create_host_bound("*", _tor if z == o else 0, 1, 0, 0, 0) != OK: continue
		if h.connect_to_host(z[1], z[2], 3, 1): da[h] = z
		else: h.destroy()
	var e := []; var bis := _ms() + int(sek * 1000.0)
	while _ms() < bis and e.is_empty():
		for h: ENetConnection in da:
			if e.is_empty() and h.service()[0] == ENetConnection.EVENT_CONNECT: e = da[h]
		if e.size(): break
		await get_tree().process_frame; if _vorbei(g): break
	for h: ENetConnection in da:
		for q: ENetPacketPeer in h.get_peers(): if q.is_active(): q.peer_disconnect_now()
		h.destroy()
	return e
## Strenger Router bei uns: viele Anschluesse aufmachen, der Gastgeber probiert viele Nummern. Ergebnis [Ziel, eigener Port]
func _viele_gast(g: int, o: Array, sek: float, will := "streu") -> Array:
	var p := Bruecke.klopf(Bruecke.VOM_GAST, Vermittler.losung(treff.k, _id)); var l := _viele(o, p); if will != "": _frag(will)
	var bis := _ms() + int(sek * 1000.0); var e := []; var nach := _ms() + 1500
	while _ms() < bis and e.is_empty() and not _vorbei(g):
		await get_tree().process_frame; _lies_post(); if _ms() > nach: nach += 1500; for u: PacketPeerUDP in l: u.put_packet(p)
		for u: PacketPeerUDP in l: if u.get_available_packet_count() > 0 and Bruecke.ist_klopf(u.get_packet(), p.slice(5)) == Bruecke.VOM_WIRT: e = [["direkt", u.get_packet_ip(), u.get_packet_port()], u.get_local_port()]; break
	for u: PacketPeerUDP in l: u.close()
	return e
## Beide Router streng, aber berechenbar: viele Anschluesse aufmachen und in Schueben an die Nummern schicken, die der Router des Gastgebers gleich vergibt. Ergebnis [Ziel, eigener Port]
func _zaehl_gast(g: int, o: Array) -> Array:
	_z_ich = await Stun.zaehler(); if _vorbei(g): return []
	if _z_ich.is_empty(): _notiz("Mein Router ist nicht vorherzusagen"); return []
	_z_er = null; _frag("zaehl"); var bis := _ms() + 3500
	while _z_er == null and _ms() < bis:
		await get_tree().process_frame; if _vorbei(g): return []
		_lies_post()
	if _z_er == null or (_z_er as Array).is_empty(): _notiz("Router des Gastgebers ist nicht vorherzusagen"); return []
	var m: Array = _z_er; var p := Bruecke.klopf(Bruecke.VOM_GAST, Vermittler.losung(treff.k, _id)); var l := []; for i in Bruecke.JE: var u := PacketPeerUDP.new(); if u.bind(0, "0.0.0.0", 65536) == OK: l.append(u)
	_notiz("Vorhersagen: bei mir %s, beim Gastgeber %s" % ["Schritt %d" % _z_ich[2] if _z_ich[2] else "Bereich", "Schritt %d" % m[2] if m[2] else "Bereich"]); var e := []; var anf := _ms(); var ziel := []; var schub := 0
	while _ms() - anf < 3600 and e.is_empty() and not _vorbei(g):
		if _ms() - anf >= schub * 160:                                                                     # die ersten vier Schuebe oeffnen, danach dieselben wiederholen
			var r := schub % Bruecke.RUNDEN; if schub < Bruecke.RUNDEN: ziel.append(l.map(func(_u: PacketPeerUDP) -> int: return Bruecke.ziel_port(m, r)))
			for i in l.size(): if l[i].set_dest_address(o[1], ziel[r][i]) == OK: l[i].put_packet(p)
			schub += 1
		await get_tree().process_frame
		for u: PacketPeerUDP in l:
			if u.get_available_packet_count() > 0 and Bruecke.ist_klopf(u.get_packet(), p.slice(5)) == Bruecke.VOM_WIRT: e = [["direkt", u.get_packet_ip(), u.get_packet_port()], u.get_local_port()]; break
	for u: PacketPeerUDP in l: u.close()
	return e
## still = ohne Rueckmeldung (Wiederverbinden im Hintergrund). Fasst Runde, Mitspieler und Meldungen nicht an
func verbinde(c: String, still := false) -> Dictionary:
	abbruch(); _still = still; var g := _g; code = c; _anf = _ms(); protokoll = []; _anteil = 0.0; _post = []; _ziele = []; _wirt = {}; _treffer = {}; _erst = 0; _antwort_t = 0; _nr = 0; _ueber = null; _ueber_viele = false; _spaet = false; _satz = ""; _spreu = {}; _tor = 0; _z_ich = []; _z_er = null; mess = {v4 = [], v6 = [], router = "", da = 0}; _id = Crypto.new().generate_random_bytes(6).hex_encode(); _z_lauf = ""; _lebt = false; _schritt("Suche die Runde", .05); if not still: meide = ""
	# 1. Eigene Adresse und Treffpunkt gleichzeitig. Vorgewaermtes wird uebernommen
	var v := _vor; _vor = {}; var gemessen := false
	if v.size():
		_udp = v.udp; _tor = _udp.get_local_port()
		if v.treff and v.code == c: treff = v.treff; _post = v.post; v.post = []; for x: Dictionary in treff.nachricht.get_connections(): treff.nachricht.disconnect(x.callable)
		elif v.treff: v.treff.zu(); _alt.append(v.treff)
		if treff: treff.nachricht.connect(_vom_treff.bind(treff))
		while v.misst: await get_tree().process_frame; if _vorbei(g): return _fertig(g, "")
		if _ms() - int(v.mt) < 20000 and int(v.mess.da) > 0: mess = v.mess; gemessen = true
	if not _udp_auf(): return _fertig(g, "Das Netz an deinem Rechner antwortet nicht. Starte das Spiel neu.")
	if treff == null: _treff_auf(false)
	var lan: Node = net._lan; if lan: lan.frisch()
	if not gemessen: mess = await Stun.messen(_udp, .8)
	if _vorbei(g): return _fertig(g, "")
	_notiz("Adresse gemessen (%d Antworten, Router %s%s)" % [mess.da, mess.router if mess.router != "" else "?", ", vorgewaermt" if gemessen else ""]); _frag(); _schritt("Suche die Runde", .15)
	# 2. Anklopfen, dann der Reihe nach die anderen Wege
	var alt := Time.get_ticks_usec(); var stufe := 0; var stufe_t := 0; var warte := 0; var tot := {}; var auf_t := 0; var peer: ENetMultiplayerPeer = null; var zweites := false
	while _ms() - _anf < ZEIT:
		await get_tree().process_frame; if _vorbei(g): return _fertig(g, "")
		var t := _ms(); var us := Time.get_ticks_usec(); var dt := (us - alt) * 1e-6; alt = us; _lies_post()
		if _satz == SATZ_ENDE and t - _anf < 1500: pass
		elif _satz != "": return _fertig(g, _satz)
		_klopfen(t, dt); if lan: for q: Dictionary in lan.spiele(): if q.netz == Code.zeige(c) and q.passt and int(q.t) >= _anf: _treffer["%s|%d" % [q.ip, q.port]] = ["wlan", q.ip, q.port]; _erst = t if _erst == 0 else _erst
		for s: String in tot: _treffer.erase(s)
		var b := _bester(t)
		if b.size():
			_schritt("Gleich bist du drin", .8); peer = await _verbindung(g, b, _tor, 1.7); if peer: return _fertig(g, "", peer, "bruecke" if stufe == 4 else str(b[0]))
			if _vorbei(g): return _fertig(g, "")
			tot["%s|%d" % [b[1], b[2]]] = 1; _udp_auf(); continue
		if _antwort_t == 0:                                                                              # noch nichts vom Gastgeber gehoert
			var st := treff.stand(); if int(st.offen) == Vermittler.dienste().treff.size() and auf_t == 0: auf_t = t
			if st.tot and t - _anf > 2500: return _fertig(g, SATZ_TREFF if int(mess.da) > 0 else SATZ_NETZ)
			if _wirt.is_empty() and (st.leer and t - _anf > 2500 or auf_t > 0 and t - auf_t > 3000 or t - _anf > 9000): return _fertig(g, SATZ_WEG)
			if t - _frage_t > 2500 and _nr < (2 if still else 3): _frag()                                # beim Suchen im Hintergrund sparsam: der Dienst erlaubt nur wenige Nachrichten am Tag
			if _wirt.size() and t - _anf > 5000:
				if still or st.leer: return _fertig(g, SATZ_STUMM)                                                        # sein Zettel haengt noch, aber am Treffpunkt ist niemand mehr. Beim Wiederkommen lieber gleich neu fragen: Vielleicht macht gerade ein anderer auf
				_antwort_t = t                                                                              # Zettel da, Antwort nicht: trotzdem versuchen
			continue
		var seit := t - maxi(_antwort_t, stufe_t); var ich: bool = mess.router == "streng"; var er: bool = _wirt.get("r") == "streng"; var o := _oeffentlich(_ziele)
		if _spaet: _spaet = false; if stufe < 2: stufe = 0; stufe_t = t; tot = {}; continue          # der Gastgeber kennt seine Adresse erst jetzt: von vorn
		match stufe:
			0:
				if seit < (300 if ich else 600 if er else 1300): continue
				_schritt("Der direkte Weg klemmt. Suche einen anderen", .5); _notiz("Verbindungsversuch bei allen Adressen"); _freigabe_an(g); var z: Array = await _probe(g, .5 if ich or er else 1.2); if z.size(): peer = await _verbindung(g, z, _tor, 1.7)
				if peer: return _fertig(g, "", peer, str(z[0]))
				if _vorbei(g): return _fertig(g, "")
				_udp_auf(); stufe = 1; stufe_t = _ms()
			1:
				if _wirt.get("r") == "?" and t - _antwort_t < 4000: continue
				stufe = 2; stufe_t = t; warte = 0; if int(mess.da) == 0 or _wirt.get("r") in ["zu", "?"]: stufe = 5; continue
				if o.size() and ich and er:
					_schritt("Suche einen Schleichweg", .55); _udp_zu(); var e: Array = await _zaehl_gast(g, o); if e.size(): peer = await _verbindung(g, e[0], e[1], 1.7)
					if peer: return _fertig(g, "", peer, "direkt")
					if _vorbei(g): return _fertig(g, "")
					_udp_auf(); stufe_t = _ms(); warte = 700 if _frei != "" else 0; continue
				if o.size() and ich and not er:
					_notiz("Streuen, viele Anschluesse bei mir"); _udp_zu(); var e: Array = await _viele_gast(g, o, 6.0); if e.size(): peer = await _verbindung(g, e[0], e[1], 1.7)
					if peer: return _fertig(g, "", peer, "direkt")
					if _vorbei(g): return _fertig(g, "")
					_udp_auf(); stufe_t = _ms()
				elif o.size() and er and not ich: _notiz("Streuen, viele Anschluesse beim Gastgeber"); _frag("viele"); _spreu = Bruecke.streu_neu(o[1], o[2]); warte = 6000
			2:
				if seit < warte: continue
				_spreu = {}; _schritt("Frage einen Mitspieler um Hilfe", .7); _notiz("Bruecke gesucht"); _ueber = null; _frag("bruecke"); stufe = 3; stufe_t = t
			3:
				if _ueber == null: if seit < 3200: continue
				if _ueber == null or (_ueber as Array).is_empty(): stufe = 5; continue
				_ziele = _ueber; _treffer = {}; _erst = 0; tot = {}; _klopf_t = 0; stufe = 4; stufe_t = t
			4:
					if _ueber_viele and o.size() and seit > 700:                                                  # unser Router ist streng, der Helfer probiert viele Nummern
						_ueber_viele = false; _notiz("Bruecke, viele Anschluesse bei mir"); _udp_zu(); var e: Array = await _viele_gast(g, o, 6.0, ""); if e.size(): peer = await _verbindung(g, e[0], e[1], 2.5)
						if peer: return _fertig(g, "", peer, "bruecke")
						stufe = 5; continue
					if seit > 3500: stufe = 5
			5:                                                                                           # bevor irgendeine Meldung kommt: alles noch einmal, mit frischem Anschluss und frischer Messung
				if _freigabe and t < _frei_bis: continue
				if zweites: break
				zweites = true; _notiz("Zweiter Durchgang"); _schritt("Noch ein Versuch", .75); _udp_zu(); _tor = 0 if _frei == "" else _tor; if not _udp_auf(): break          # die Freigabe gilt nur fuer diesen einen Anschluss
				var m2: Dictionary = await Stun.messen(_udp, 1.2); if _vorbei(g): return _fertig(g, "")
				mess = m2; _treffer = {}; tot = {}; _erst = 0; _spreu = {}; _ueber = null; _ueber_viele = false; _klopf_t = 0; _frag(); stufe = 0; stufe_t = _ms(); alt = Time.get_ticks_usec()
	if not _lebt: return _fertig(g, SATZ_STUMM)
	_frag("aus"); return _fertig(g, SATZ_SPERRE if int(mess.da) == 0 else (SATZ_SPERRE_WIRT if _wirt.get("r") in ["zu", "?"] else (SATZ_STRENG if mess.router == "streng" and _wirt.get("r") == "streng" or _gleiche_adresse() else SATZ_NIX)))
