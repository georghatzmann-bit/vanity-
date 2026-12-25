extends Node
## MEHRSPIELER fuer bis zu 8 Leute, ohne fremden Server. Einer ist Gastgeber, die anderen treten mit Code, IP-Adresse oder ueber die LAN-Liste bei.
##   await host(port := 24555) -> bool · await join(code_oder_ip) -> bool · leave() · my_code() -> String · codes() -> [{name, code, text}] · get_lan_games() -> Array
##   players: {nr -> {name, farbe, cfg, ping, ich, gastgeber, knoten}}  (offline leer) · online · gastgeber · ich · spielt() · ping()
##   chat(text) · schnell(i) · modi() · starte_modus(art, kurs) -> bool · beende_modus() · status -> letzter Text
##   runde {name, max, privat} · setze_runde_(name, wert) · wirf_raus(nr) · rat() -> [Saetze, was zu tun ist, wenn das Verbinden nicht klappt]
##   signal player_joined(nr) · player_left(nr) · chat_neu(nr, text) · geaendert · regeln_da(aenderungen)      Meldungen: Events.net_status(text, ok)
## Aufbau: rohes ENet (kein RPC). Zustand 30-mal je Sekunde als 68-Byte-Paket (paket.gd), alles andere als kurze JSON-Nachricht. Der Gastgeber prueft alles und leitet weiter.
## REGELN (regeln.gd): Der Gastgeber bestimmt. Sie kommen mit der Begruessung und bei jeder Aenderung, gelten ueber Game.runden_regeln und sind beim Verlassen wieder weg. Von Mitspielern nimmt niemand Regeln an.
## Uhrzeit und Wetter gibt der Gastgeber vor. Die Autos faehrt jeder Rechner fuer sich, gleich ist nur, wie viel. Die Streifenwagen sehen alle gleich (life/police_teilen.gd).
signal player_joined(nr: int)
signal player_left(nr: int)
signal chat_neu(nr: int, text: String)
signal geaendert
signal polizei_da(nr: int, d: Dictionary)      ## Streifenwagen (life/police_teilen.gd)
signal regeln_da(aenderungen: Array)          ## [[Titel, Wert], ...]; leer = gerade beigetreten
const Code := preload("res://scripts/net/code.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Mitfahrer := preload("res://scripts/net/mitfahrer.gd")
const Modus := preload("res://scripts/net/modus.gd")
const Lan := preload("res://scripts/net/lan.gd")
const Upnp := preload("res://scripts/net/upnp.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const PORT := 24555
const MAX := 8
const GEDULD := 5.0                          ## so lange darf ein Neuer schweigen
const FLUT_N := 140                          ## Pakete je Sekunde und Spieler
const FLUT_B := 65536
const FARBEN := ["#ffb020", "#58b8ff", "#ff6b9d", "#7ddc7a", "#c58bff", "#ff7a3c", "#4fe0d0", "#f2e27a"]
const SCHNELL := ["Wheelie!", "Warte auf mich!", "Komm mit!", "Rennen?", "Nochmal!", "Haha!", "Polizei!", "Döner?"]
const PAUSE := "Regeln der Runde"
const ZU := "Dein Router lässt niemanden von außen herein."
var players := {}
var online := false
var gastgeber := false
var ich := 0
var status := ""
var internet := ""                           ## "" = wird geprueft | "ja" | "nein"
var grund := ""                              ## warum nicht: kein_router | verboten | cgnat (upnp.gd)
var runde := {name = "", max = MAX, privat = false}
var modus: Node
var anzeige: CanvasLayer
var upnp_an := true                          ## Tests schalten das ab
var lan_an := true
var _peer: ENetMultiplayerPeer; var _port := PORT; var _ip := ""; var _mein_code := ""; var _nr := {}; var _pid := {}; var _da := {}; var _nach: ENetMultiplayerPeer; var _nach_t := 0.0; var _moped: Node3D; var _jung := {}; var jung_s := 25.0; var _warm := 0.0; var _hin_t := 0.0; var _wart := {}; var _raus_ := {}; var _flut := {}; var _bann := {}; var _lan: Node; var _upnp: RefCounted
var _takt_n := 0; var _ms := 0.0; var _bild := -1; var _wand := 0.0; var _ruhe := 0.0; var _regeln_t := 0.0; var _regeln_raus := {}; var _teile_t := 1.0; var _teile_h := 0; var _serie := false; var _welt_t := 0.0; var _ping_t := 0.0; var _pings := {}; var _antwort := {}; var _lauf := 0; var _cfg_t := 0.0; var _cfg_neu := false; var _pflege := Vector2.ZERO; var _hin := false; var _chat_t := 0.0; var _upnp_t := 0.0; var _wetter := ""
var bilanz := {rein = 0, raus = 0, muell = 0, bytes_raus = 0}

func _ready() -> void:
	add_to_group("net"); process_mode = Node.PROCESS_MODE_ALWAYS; modus = Modus.new(); modus.name = "Modus"; modus.net = self; add_child(modus); _lan = Lan.new(); _lan.name = "Lan"; add_child(_lan); modus.geaendert.connect(func() -> void: geaendert.emit())
	if DisplayServer.get_name() != "headless": anzeige = (load("res://scripts/net/anzeige.gd") as GDScript).new(); anzeige.net = self; add_child(anzeige)
	Events.bike_config_changed.connect(func() -> void: _cfg_neu = true; _moped_pruefen.call_deferred(true)); Game.regeln_neu.connect(_regeln_neu); Events.weather_changed.connect(func(_k: String) -> void: _welt_t = 0.0)
	_ui_an.call_deferred()
## Pause bekommt in einer Runde den Punkt "Regeln der Runde" (gleich unter "Weiterfahren")
func _ui_an() -> void: var u := get_tree().get_first_node_in_group("ui") if is_inside_tree() else null; if u and u.has_signal("schirm_gewechselt"): u.schirm_gewechselt.connect(_schirm.bind(u))
func _schirm(name_schirm: String, u: Node) -> void:
	if name_schirm != "pause" or not online: return
	var s: Control = u.oberster(); var l: Variant = s.get("_liste"); if not l is Container or not s.has_method("_punkt") or l.get_children().any(func(k: Node) -> bool: return k.get("titel") == PAUSE): return
	s._punkt(PAUSE, "Polizei, Verkehr, Wetter und mehr. Was du änderst, gilt sofort für alle." if gastgeber else "Das hat der Gastgeber eingestellt. Hier findest du auch den Code und die Mitspieler.", func() -> void: u.oeffne("lobby", {reiter = 1}), "leute"); l.move_child(l.get_child(-1), mini(1, l.get_child_count() - 1))
func _nach_zu() -> void: if _nach: _nach.close(); _nach = null
func _exit_tree() -> void: leave(); _nach_zu(); if _upnp: _upnp.ende()
func _melde(text: String, ok: bool) -> void: status = text; Events.net_status.emit(text, ok); geaendert.emit()

# ------------------------------------------------------------------ Aufmachen, Beitreten, Gehen
func host(port := PORT) -> bool:
	leave(); _nach_zu(); _lauf += 1; var ok := false
	for p: int in [port, port + 10, port + 20, port + 30]:                      # ein zweites Spiel auf demselben Rechner nimmt den naechsten Port
		_peer = ENetMultiplayerPeer.new(); if _frei(p) and _peer.create_server(p, MAX + 3) == OK: _port = p; ok = true; break
	if not ok: _peer = null; _melde("Das Spiel konnte nicht geöffnet werden. Läuft Zweitakt schon einmal?", false); return false
	_verbinde_signale(); online = true; gastgeber = true; ich = 1; _hin = false; internet = ""; grund = ""; var g := Regeln.gemerkt(); runde = {name = g.name if g.name != "" else "Runde von %s" % _name(), max = g.max, privat = g.privat}; Game.setze_runde(g.regeln, true); _regeln_raus = Game.runden_regeln.duplicate()
	players = {1: _spieler(1, _name(), _cfg(), true, true)}; _mein_code = Code.mache(_beste_ip(), _port); _moped_pruefen.call_deferred(); _lan_stand()
	if upnp_an: _upnp = Upnp.new(); _upnp.fertig.connect(_upnp_da); _upnp.oeffne(_port); _upnp_t = 7200.0
	else: internet = "nein"
	_melde("Die Runde läuft. Code im selben WLAN: %s" % _mein_code, true); player_joined.emit(1); return true
## Im eigenen Netz sichtbar? Private Runden findet man nur mit dem Code
func _lan_stand() -> void:
	if not lan_an or runde.privat or not gastgeber: _lan.schluss(); return
	_lan.anbieten(func() -> Dictionary: return {name = _name(), port = _port, n = players.size(), max = runde.max, modus = Modus.NAMEN[modus.art], runde = runde.name, regeln = Regeln.kurz(Game.runden_regeln), netz = Code.mache(_ip, _port) if internet == "ja" else ""})
func _frei(p: int) -> bool: var u := PacketPeerUDP.new(); var ok := u.bind(p, "0.0.0.0") == OK; u.close(); return ok
func _upnp_da(ok: bool, ip: String, g: String) -> void:
	if not online or not gastgeber: return
	internet = "ja" if ok else "nein"; grund = g
	if ok: _ip = ip; _mein_code = Code.mache(ip, _port); _melde("Freunde können übers Internet kommen. Code: %s" % _mein_code, true)
	else: _melde(ZU + " Im selben WLAN geht es trotzdem. Alles andere steht bei der Runde.", false)
## Was zu tun ist, wenn Freunde uebers Internet nicht hereinkommen. Klare Schritte, kein Fachwort ohne Erklaerung
func rat() -> Array:
	var l := ["Seid ihr im selben WLAN? Dann braucht ihr nichts zu tun. Die Runde steht bei deinen Freunden in der Liste."]
	if grund == "cgnat": l.append("Dein Anbieter gibt dir keine eigene Adresse im Internet. Das kann man am Router nicht ändern. Lass einen Freund die Runde erstellen.")
	elif grund != "": l.append("Du darfst an den Router? Schalte dort „UPnP“ ein. Bei der Fritzbox heißt es „Selbstständige Portfreigaben“. Dann die Runde neu erstellen.")
	l.append("Oder ein Freund erstellt die Runde. Bei ihm klappt es vielleicht sofort."); l.append("Klappt es bei keinem: Alle installieren Radmin VPN (kostenlos) und gehen dort in dieselbe Gruppe. Dann steht hier ein Code mit „VPN“."); return l
## Warum die Verbindung nicht zustande kam: am Code sieht man, wo der Gastgeber sitzt
func _warum(ip: String) -> String:
	var meine: Array = _adressen(); var kopf := ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "."
	match Code.art(ip):
		"lan": if not meine.any(func(a: String) -> bool: return a.begins_with(kopf)): return "Dieser Code gilt nur im WLAN des Gastgebers. Seid ihr nicht im selben Haus? Dann lass dir den Internet-Code schicken."
		"vpn": if not meine.any(func(a: String) -> bool: return Code.art(a) == "vpn"): return "Das ist ein VPN-Code. Starte Radmin VPN oder Hamachi und geh in dieselbe Gruppe wie der Gastgeber."
		"netz": return "Keine Antwort. Läuft die Runde noch? Wenn ja, lässt der Router beim Gastgeber niemanden herein. Lasst jemand anderen die Runde erstellen."
	return "Keine Antwort. Läuft die Runde noch? Fragt Windows beim Gastgeber nach der Firewall, muss er „Zugriff zulassen“ anklicken."
func join(ziel: String) -> bool:
	var z := Code.lies(ziel); if not z.ok: _melde(z.grund, false); return false
	if Code.art(z.ip) == "netz": for q: Dictionary in _lan.spiele(): if q.netz == Code.mache(z.ip, z.port): z = Code.lies(q.code)          # Internet-Code, aber der Gastgeber sitzt im selben WLAN: der kurze Weg klappt immer
	leave(); _lauf += 1; var l := _lauf; _peer = ENetMultiplayerPeer.new(); if _peer.create_client(z.ip, z.port) != OK: _peer = null; _melde("Die Verbindung konnte nicht gestartet werden.", false); return false
	_verbinde_signale(); _antwort = {}; _melde("Verbinde …", true); var bis := Time.get_ticks_msec() + 9000
	while l == _lauf and _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING and Time.get_ticks_msec() < bis: await get_tree().process_frame
	if l != _lauf: return false
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: leave(); _melde(_warum(z.ip), false); return false
	_warte_lang(1); _an(1, {t = "hallo", v = Paket.PROTO, name = _name(), cfg = Paket.cfg_raus(_cfg())}); bis = Time.get_ticks_msec() + 7000
	while l == _lauf and _peer and _antwort.is_empty() and Time.get_ticks_msec() < bis: await get_tree().process_frame
	if l != _lauf: return false
	if _antwort.get("t") != "willkommen": var g := Paket.satz(_antwort.get("grund")); leave(); _melde(g if g != "" else "Der Gastgeber antwortet nicht. Versuch es noch einmal.", false); return false
	_mein_code = Code.mache(z.ip, z.port); await get_tree().process_frame; if l != _lauf or not online: return false
	_melde("Du bist dabei. %d Leute auf der Strecke." % players.size(), true); regeln_da.emit([]); return true
## Gleich beim Empfang, nicht erst im naechsten Bild: Direkt danach kommen schon die Mitspieler, jeder in einer eigenen Nachricht
func _aufgenommen(d: Dictionary) -> void:
	_antwort = d; online = true; gastgeber = false; _hin = true; _hin_t = 0.0; runde = Regeln.runde_pruefe(d.get("runde")); Game.setze_runde(Regeln.pruefe(d.get("regeln"))); _moped_pruefen.call_deferred(); ich = int(Paket.zahl(d, "nr", 2, MAX, 2)); players = {ich: _spieler(ich, _name(), _cfg(), true, false)}; if d.get("welt") is Dictionary: _welt(d.welt)
	player_joined.emit(ich)
func leave() -> void:
	_lauf += 1; if _peer:
		if online and gastgeber and _nr.size() and is_inside_tree():
			for p: int in _nr: _an(p, {t = "ende"})
			_nach_zu(); _nach = _peer; _nach_t = .6; _peer.peer_disconnected.disconnect(_getrennt)                                                   # noch kurz offen lassen, damit die Nachricht ankommt
		else: _peer.close()
		_peer = null
	var war := online; online = false; if modus and modus.phase != "aus": modus._aus()
	for i: int in players.keys(): var k: Variant = players[i].knoten; if is_instance_valid(k): k.queue_free()
	players.clear(); for d: Dictionary in [_nr, _pid, _da, _jung, _wart, _raus_, _flut, _pings, _antwort]: d.clear()
	Game.setze_runde({}); _regeln_t = 0.0; _regeln_raus = {}; if war: _moped_pruefen.call_deferred()
	gastgeber = false; ich = 0; _wetter = ""; _mein_code = ""; internet = ""; if _lan: _lan.schluss()
	if _upnp: _upnp.schliesse()
	if war: var sky := _sky(); if sky and sky.has_method("wetter_fest"): sky.wetter_fest(""); Events.weather_changed.emit(str(Game.state.get("weather", "klar")))
	if war: geaendert.emit()
func my_code() -> String: return _mein_code
func codes() -> Array:
	var l := []; if not online: return l
	if not gastgeber: return [{name = "Dieses Spiel", code = _mein_code, text = ""}]
	if internet == "ja": l.append({name = "Internet", code = Code.mache(_ip, _port), text = "Für alle, egal wo sie sind"})
	for a in _adressen(): l.append({name = "VPN" if Code.art(a) == "vpn" else "WLAN / LAN", code = Code.mache(a, _port), text = "Radmin VPN oder Hamachi" if Code.art(a) == "vpn" else "Für alle im selben Netz"})
	if l.is_empty(): l.append({name = "Dieser Rechner", code = _mein_code, text = "Kein Netzwerk gefunden"})
	return l
func get_lan_games() -> Array: return _lan.spiele() if _lan else []
func _adressen() -> Array:
	var l := []; for a in IP.get_local_addresses(): if Code.art(a) in ["lan", "vpn"]: l.append(a)
	l.sort_custom(func(a: String, b: String) -> bool: return _rang(a) < _rang(b)); return l
func _rang(a: String) -> int: return 0 if a.begins_with("192.168.") else (1 if a.begins_with("10.") else (2 if Code.art(a) == "lan" else 3))
func _beste_ip() -> String: var l := _adressen(); return l[0] if l.size() else "127.0.0.1"
func spielt() -> bool: return online and modus.laeuft()
func ping() -> int: return 0 if gastgeber or _peer == null or not online else int(_peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
func name_von(nr: int) -> String: return players[nr].name if players.has(nr) else "Jemand"
func ort_von(nr: int) -> Vector3:
	if nr == ich: return Game.player.global_position if is_instance_valid(Game.player) else Vector3.INF
	var k: Variant = players[nr].knoten if players.has(nr) else null; return k.ort() if is_instance_valid(k) and k.alter < 3.0 and not k.letzt.is_empty() else Vector3.INF
func rollen(f: int) -> void: for i: int in players: if is_instance_valid(players[i].knoten): players[i].knoten.zeige_rolle("faenger" if i == f else "")

# ------------------------------------------------------------------ Spielen
func chat(text: String) -> void:
	var t := Paket.satz(text); if t == "" or not online or _chat_t > 0.0: return
	_chat_t = .6; if gastgeber: an_alle({t = "chat", nr = 1, text = t}); chat_neu.emit(1, t)
	else: _an(1, {t = "chat", text = t})
func schnell(i: int) -> void: if i >= 0 and i < SCHNELL.size(): chat(SCHNELL[i])
func modi() -> Array: return Modus.NAMEN.keys().map(func(k: String) -> Dictionary: return {id = k, name = Modus.NAMEN[k], text = Modus.TEXT.get(k, "")})
func starte_modus(art: String, kurs := "") -> bool:
	if not online or not gastgeber: Events.toast.emit("Nur der Gastgeber", "startet Rennen und Spiele.", "warn"); return false
	return modus.starte(art, kurs)
func beende_modus() -> void: modus.beende()
func melde_wert(d: Dictionary) -> void:
	if gastgeber: modus.wert(1, d)
	else: d.t = "wert"; _an(1, d)
func zeige_ergebnis(art: String, st: Array, geld: int) -> void: if anzeige: anzeige.ergebnis(art, st, geld)

# ------------------------------------------------------------------ Leitung
func _verbinde_signale() -> void:
	_peer.peer_connected.connect(func(p: int) -> void:
		if not gastgeber: return
		var ip := _peer.get_peer(p).get_remote_address(); if int(_bann.get(ip, 0)) > Time.get_ticks_msec(): _peer.disconnect_peer(p, true); return
		_warte_lang(p); _wart[p] = GEDULD; _da[p] = true)
	_peer.peer_disconnected.connect(_getrennt)
## Direkt nach dem Beitritt laedt das Spiel Moped und Anzeige und steht kurz: dann noch nicht rauswerfen. Danach faellt ein Abbruch nach 5 bis 10 s auf.
func _warte_lang(p: int) -> void: _jung[p] = jung_s; _peer.get_peer(p).set_timeout(32, 12000, 25000)
func _werde_alt(dt: float) -> void:
	for p: int in _jung.keys():
		_jung[p] -= dt; if _jung[p] > 0.0: continue
		_jung.erase(p); var q := _peer.get_peer(p) if p == 1 or _da.has(p) else null
		if q: q.set_timeout(32, 9000, 18000)          # so lange darf ein Rechner haengen (Fenster ziehen, Nachladen), ohne herauszufliegen
func _getrennt(p: int) -> void:
	_wart.erase(p); _flut.erase(p); _raus_.erase(p); _da.erase(p); _jung.erase(p)
	if gastgeber:
		if _nr.has(p): var nr: int = _nr[p]; _nr.erase(p); _pid.erase(nr); _weg(nr); an_alle({t = "weg", nr = nr})
	elif online: var g := Paket.satz(_antwort.get("grund")); leave.call_deferred(); _melde.call_deferred(g if g != "" else "Der Gastgeber ist weg. Du fährst jetzt allein weiter.", false)
func _an(p: int, d: Dictionary, sicher := true) -> void: _roh(p, Paket.text(d), sicher)
func _roh(p: int, b: PackedByteArray, sicher: bool) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	var q := _peer.get_peer(p) if p == 1 or _da.has(p) else null; if q == null or q.get_state() != ENetPacketPeer.STATE_CONNECTED: return
	_peer.set_target_peer(p); _peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sicher else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED; _peer.put_packet(b); bilanz.raus += 1; bilanz.bytes_raus += b.size()
func an_alle(d: Dictionary, sicher := true, ausser := 0) -> void: var b := Paket.text(d); for p: int in _nr: if p != ausser: _roh(p, b, sicher)
func polizei(d: Dictionary, sicher := false) -> void:
	if online and gastgeber: an_alle(d, sicher)
	elif online: _an(1, d, sicher)
func _raus(p: int, grund: String, sperren := false) -> void:                  ## hoeflich ablehnen, dann trennen
	if _raus_.has(p): return
	if sperren: _bann[_peer.get_peer(p).get_remote_address()] = Time.get_ticks_msec() + 60000; bilanz.muell += 1
	_an(p, {t = "nein", grund = grund}); _raus_[p] = .5; _wart.erase(p); if _nr.has(p): var nr: int = _nr[p]; _nr.erase(p); _pid.erase(nr); _weg(nr); an_alle({t = "weg", nr = nr})
func _process(dt: float) -> void:
	if _nach:
		_nach_t -= dt; if _nach.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED: _nach.poll()
		if _nach_t <= 0.0: _nach_zu()
	if _peer == null: return
	if _peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED: _werde_alt(minf(dt, .25)); _peer.poll()
	if _peer == null: return
	var n := 0; while _peer and _peer.get_available_packet_count() > 0 and n < 900: n += 1; var p := _peer.get_packet_peer(); _paket(p, _peer.get_packet())
	if _peer == null: return
	for p: int in _wart.keys(): _wart[p] -= dt; if _wart[p] <= 0.0: _raus(p, "Zu lange nichts gesagt.")
	for p: int in _raus_.keys(): _raus_[p] -= dt; if _raus_[p] <= 0.0: _raus_.erase(p); if _peer.get_peer(p): _peer.disconnect_peer(p)
	for f: Dictionary in _flut.values(): f.t += dt; if f.t >= 1.0: f.t = 0.0; f.n = 0; f.b = 0
	if not online: return
	_chat_t = maxf(0.0, _chat_t - dt); _senden(dt); modus.takt(dt)
	if gastgeber: _host_takt(dt)
func _paket(p: int, b: PackedByteArray) -> void:
	bilanz.rein += 1; if gastgeber and _raus_.has(p): return
	if gastgeber:
		var f: Dictionary = _flut.get_or_add(p, {t = 0.0, n = 0, b = 0, muell = 0}); f.n += 1; f.b += b.size()
		if f.n > FLUT_N or f.b > FLUT_B or b.size() > 8192: _raus(p, "Zu viele Daten auf einmal.", true); return
	elif p != 1: return
	if b.size() == Paket.LANG and b[0] == Paket.T_ZUSTAND:
		var d := Paket.entpacke(b); if d.is_empty(): _muell(p); return
		if gastgeber:
			if not _nr.has(p): _muell(p); return
			var nr: int = _nr[p]; b[1] = nr; for q: int in _nr: if q != p: _roh(q, b, false)
			players[nr].knoten.paket(d)
		elif players.has(int(d.id)) and int(d.id) != ich: players[int(d.id)].knoten.paket(d)
		return
	var d := Paket.lies_text(b); if d.is_empty(): _muell(p); return
	if gastgeber: _vom_spieler(p, d)
	else: _vom_gastgeber(d)
func _muell(p: int) -> void:
	bilanz.muell += 1; if not gastgeber: return
	var f: Dictionary = _flut.get_or_add(p, {t = 0.0, n = 0, b = 0, muell = 0}); f.muell += 1; if f.muell >= 6 or not _nr.has(p) and f.muell >= 2: _raus(p, "Deine Daten sind kaputt.", true)

func _vom_spieler(p: int, d: Dictionary) -> void:
	if not _nr.has(p):
		if d.t != "hallo": _muell(p); return
		if int(Paket.zahl(d, "v", 0, 99999, 0)) != Paket.PROTO: _raus(p, "Ihr habt verschiedene Spielversionen. Ladet euch beide die neueste."); return
		var nr := 0; for i in range(2, MAX + 1): if not players.has(i): nr = i; break
		if nr == 0 or players.size() >= int(runde.max): _raus(p, "Die Runde ist voll. Der Gastgeber lässt %d Leute mitfahren." % runde.max); return
		_wart.erase(p); _nr[p] = nr; _pid[nr] = p; var x := {nr = nr, name = _eindeutig(Paket.name_(d.get("name"))), cfg = Paket.cfg_raus(_darf(Paket.cfg(d.get("cfg"), Game)))}
		_an(p, {t = "willkommen", nr = nr, welt = _welt_jetzt(), modus = modus.fuer_neue(), regeln = Game.runden_regeln, runde = {name = runde.name, max = runde.max}})
		for i: int in players: _an(p, {t = "dabei", alt = true, nr = i, name = players[i].name, cfg = Paket.cfg_raus(players[i].cfg)})
		x.t = "dabei"; an_alle(x, true, p); _dazu(x, true); return
	var nr: int = _nr[p]
	match str(d.t):
		"chat":
			var t := Paket.satz(d.get("text")); var jetzt := Time.get_ticks_msec(); if t == "" or jetzt - int(players[nr].get("chat_t", -9999)) < 500: return
			players[nr].chat_t = jetzt; an_alle({t = "chat", nr = nr, text = t}); chat_neu.emit(nr, t)
		"cfg":
			var jetzt := Time.get_ticks_msec(); if jetzt - int(players[nr].get("cfg_t", -9999)) < 900: return
			players[nr].cfg_t = jetzt; var c := _darf(Paket.cfg(d.get("cfg"), Game)); _cfg_von(nr, c); an_alle({t = "cfg", nr = nr, cfg = Paket.cfg_raus(c)}, true, p)
		"wert": modus.wert(nr, d)
		"pol": polizei_da.emit(nr, d)
		_: _muell(p)
func _vom_gastgeber(d: Dictionary) -> void:
	var nr := int(Paket.zahl(d, "nr", 0, MAX, 0))
	match str(d.t):
		"willkommen": if not online: _aufgenommen(d)
		"nein": _antwort = d; if online: _getrennt(1)
		"ende": if online: _antwort = {grund = "Der Gastgeber hat die Runde beendet. Du fährst allein weiter, mit deinen eigenen Einstellungen."}; _getrennt(1)
		"dabei": if online and nr > 0 and nr != ich and not players.has(nr): _dazu(d, d.get("alt") != true)
		"weg": if online and nr != ich: _weg(nr)
		"cfg": if online and players.has(nr) and nr != ich: _cfg_von(nr, Paket.cfg(d.get("cfg"), Game))
		"chat": var t := Paket.satz(d.get("text")); if online and t != "" and players.has(nr): chat_neu.emit(nr, t)
		"welt": if online: _welt(d)
		"pings": if online and d.get("p") is Dictionary: for i: int in players: players[i].ping = int(Paket.zahl(d.p, str(i), 0, 9999, 0))
		"modus": if online: modus.an(d)
		"regeln": if online: _regeln_an(d)
		"pol": if online: polizei_da.emit(1, d)

# ------------------------------------------------------------------ Spieler
func _name() -> String: return Paket.name_(Game.settings.get("name", ""))
func _cfg() -> Dictionary: return _darf(Game.config()) if Game.state.get("bikes") is Dictionary and Game.state.bikes.has(Game.state.get("current", "")) else Game.stock_config("s51")
func _eindeutig(t: String) -> String:
	var alle := players.values().map(func(x: Dictionary) -> String: return x.name); var u := t; var k := 2; while alle.has(u): u = t + " %d" % k; k += 1
	return u
func _spieler(nr: int, nm: String, c: Dictionary, selbst: bool, gast: bool) -> Dictionary: return {nr = nr, name = nm, farbe = Color(FARBEN[(nr - 1) % FARBEN.size()]), cfg = c, ping = 0, ich = selbst, gastgeber = gast, knoten = null}
func _dazu(x: Dictionary, melden: bool) -> void:
	var nr := int(Paket.zahl(x, "nr", 0, MAX, 0)); if nr < 1 or nr == ich or players.has(nr): return
	var s := _spieler(nr, Paket.name_(x.get("name")), Paket.cfg(x.get("cfg"), Game), false, nr == 1); var k := Mitfahrer.new(); k.name = "Mitfahrer%d" % nr; add_child(k); k.setup(nr, s.name, s.farbe, s.cfg); s.knoten = k; players[nr] = s; player_joined.emit(nr); geaendert.emit(); if melden: _melde("%s fährt jetzt mit." % s.name, true)
func _weg(nr: int) -> void:
	if not players.has(nr) or nr == ich: return
	var s: Dictionary = players[nr]; players.erase(nr); if is_instance_valid(s.knoten): s.knoten.queue_free()
	player_left.emit(nr); _melde("%s ist weg." % s.name, true)
func _cfg_von(nr: int, c: Dictionary) -> void: players[nr].cfg = c; if is_instance_valid(players[nr].knoten): players[nr].knoten.neu_cfg(c)

# ------------------------------------------------------------------ Regeln der Runde
func _darf(c: Dictionary) -> Dictionary: return Regeln.erlaubt(c, Game.runden_regeln) if online else c
## Der Gastgeber hat etwas umgestellt (Lobby oder Einstellungen). Kurz warten, damit schnelles Durchschalten eine Nachricht gibt und nicht zehn
func _regeln_neu() -> void:
	if online and gastgeber and Game.runden_regeln != _regeln_raus: _regeln_t = .35
	_moped_pruefen.call_deferred()
func _regeln_senden() -> void:
	_regeln_raus = Game.runden_regeln.duplicate(); an_alle({t = "regeln", regeln = _regeln_raus, runde = {name = runde.name, max = runde.max}}); _welt_t = 0.0; Regeln.merke(runde, _regeln_raus)
	for i: int in players: if i != ich: var c := _darf(players[i].cfg); if c != players[i].cfg: _cfg_von(i, c); an_alle({t = "cfg", nr = i, cfg = Paket.cfg_raus(c)}, true, _pid.get(i, 0))
func _regeln_an(d: Dictionary) -> void:
	var alt: Dictionary = Game.runden_regeln.duplicate(); runde = Regeln.runde_pruefe(d.get("runde")); Game.setze_runde(Regeln.pruefe(d.get("regeln"), alt)); var l := Regeln.unterschied(alt, Game.runden_regeln); if l.is_empty(): return
	if Regeln.vorlage_von(Game.runden_regeln) != "" and l.size() > 2: Events.toast.emit("Neue Regeln: %s" % Regeln.kurz(Game.runden_regeln), "Der Gastgeber hat umgestellt.", "info")
	elif l.size() == 1: Events.toast.emit("%s: %s" % [l[0][0], l[0][1]], "Der Gastgeber hat die Regel geändert.", "info")
	else: Events.toast.emit("Neue Regeln vom Gastgeber", " · ".join(l.slice(0, 3).map(func(q: Array) -> String: return "%s: %s" % q)) + (" und %d mehr" % (l.size() - 3) if l.size() > 3 else ""), "info")
	regeln_da.emit(l); geaendert.emit()
## name, max oder privat der eigenen Runde
func setze_runde_(k: String, v: Variant) -> void:
	if not online or not gastgeber or not runde.has(k): return
	var d := runde.duplicate(); d[k] = v; d = Regeln.runde_pruefe(d); if d == runde: return
	var sicht: bool = d.privat != runde.privat; runde = d; _regeln_t = .35; if sicht: _lan_stand()
func wirf_raus(nr: int) -> void: if online and gastgeber and _pid.has(nr): _raus(_pid[nr], "Der Gastgeber hat dich aus der Runde genommen.")
## Nur Serie oder kein Nitro: das eigene Moped faehrt so, wie es die Runde erlaubt. Im Spielstand bleibt alles, wie es ist
func _moped_pruefen(neu := false) -> void:
	var p: Variant = Game.player; if not is_instance_valid(p) or Game.in_menu or not p.has_method("setup") or not Game.state.get("bikes") is Dictionary or not Game.state.bikes.has(Game.state.get("current", "")): return
	var c := Game.config(); var e := _darf(c); var anders: bool = e != c; if not anders and not _serie: return
	if anders and not neu and _serie and p.get("cfg") is Dictionary and p.cfg.get("parts") == e.parts: return
	_serie = anders; p.setup(e); _cfg_neu = true

# ------------------------------------------------------------------ Eigene Daten
func extra() -> Dictionary:
	var o := {}; var v: Variant = Game.player.get("verschleiss") if is_instance_valid(Game.player) else null
	if is_instance_valid(v) and v.get("faktor") is Dictionary:
		var f: Dictionary = v.faktor
		for k: String in ["rauch", "laut", "licht", "ruecklicht", "flackern"]: o[k] = f.get(k, 1.0 if k in ["licht", "ruecklicht"] else 0.0)
		o.schild_weg = float(f.get("kennzeichen", 1.0)) < .5; o.spiegel_weg = float(f.get("spiegel", 1.0)) < .5; o.blinker_weg = float(f.get("blinker", 1.0)) < .5
	return o
func _senden(dt: float) -> void:
	var p: Variant = Game.player; if not is_instance_valid(p) or p.get("st") == null or Game.in_menu: return
	if p != _moped: _moped = p; _warm = .3; _serie = false; _moped_pruefen()                         # frisch gebaut: steht im ersten Moment noch am Nullpunkt
	if _hin:
		_zum_gastgeber(p); _hin_t += dt
		if _hin_t < 2.0: return                                                                     # erst neben den Gastgeber stellen, dann zeigen
	_warm -= dt; if _warm > 0.0: return
	_cfg_t -= dt; _teile_t -= dt
	if _teile_t <= 0.0: _teile_t = 1.0; var h := hash(_cfg().get("parts")); if h != _teile_h: _teile_h = h; _cfg_neu = true          # abgefallene Teile melden sich nicht von selbst
	if _teile_t == 1.0: var pf: Variant = _cfg().get("pflege"); if pf is Dictionary: var x := Vector2(Paket.zahl(pf, "alter", 0.0, 1.0, 0.0), Paket.zahl(pf, "schmutz", 0.0, 1.0, 0.0)); if x.distance_to(_pflege) > .06: _pflege = x; _cfg_neu = true          # sichtbar dreckiger oder geputzt
	if _cfg_neu and _cfg_t <= 0.0:
		_cfg_neu = false; _cfg_t = 1.2; players[ich].cfg = _cfg(); var d := {t = "cfg", nr = ich, cfg = Paket.cfg_raus(_cfg())}
		if gastgeber: an_alle(d)
		else: _an(1, d)
## Der eigene Zustand geht im Physiktakt hinaus, mit der Physik-Uhr als Zeit. So passt jede Stelle genau zu ihrer Zeit, auch wenn die Bilder ruckeln: bei den anderen faehrt es gleichmaessig
func _physics_process(dt: float) -> void:
	# Stempel = Physik-Uhr: gleichmaessig wie die Bewegung selbst. Kommt der Rechner nicht hinterher (Ruckler ueber 4 Physikschritte), laesst Godot Zeit aus; die holt der Stempel hier nach, sonst liefe er den anderen davon
	if Engine.get_process_frames() != _bild:
		var w := Time.get_ticks_usec() * .001; if _bild < 0: _ms = w
		elif _wand - _ms > 25.0: _ms = _wand
		_bild = Engine.get_process_frames(); _wand = w
	_ms += 1000.0 / Engine.physics_ticks_per_second; if not online or _peer == null: return
	_hilfe_deckel(); var p: Variant = Game.player; if not is_instance_valid(p) or p.get("st") == null or Game.in_menu or p != _moped or _warm > 0.0 or _hin and _hin_t < 2.0: return
	_takt_n += 1; _ruhe += dt; if _takt_n < roundi(Engine.physics_ticks_per_second / (30.0 if players.size() < 6 else 20.0)): return
	_takt_n = 0; var st: RefCounted = p.st; if (st.velocity as Vector3).length() < .05 and not st.horn and _ruhe < .15: return      # im Stand reichen 6 Pakete je Sekunde
	_ruhe = 0.0
	var alt: Transform3D = st.transform; st.transform = p.global_transform; var b := Paket.packe(st, extra(), int(_ms)); st.transform = alt; b[1] = ich
	if gastgeber: for q: int in _nr: _roh(q, b, false)
	else: _roh(1, b, false)
## Regeln "Hilfe hoechstens" (nur nach unten) und "Teile gehen kaputt": gelten am eigenen Moped auch dann, wenn bike.gd noch die eigene Einstellung liest
func _hilfe_deckel() -> void:
	var p: Variant = Game.player; if not is_instance_valid(p) or not p.get("assist") is float: return
	if online and p.get("_pannen") is bool: p._pannen = bool(Game.regel("pannen"))
	var h := float(Game.regel("assist")); if p.assist > h + .001: p.assist = h; var m: Variant = p.get("motor"); if m is Object and m.get("hilfe") is bool: m.hilfe = h > .15
func _zum_gastgeber(p: Node3D) -> void:
	var o := ort_von(1); if o == Vector3.INF: return
	_hin = false; _warm = .3; var q := Vector2(o.x, o.z); var h: Dictionary = Strecke.halt(q, 30.0); var d: Vector2 = h.get("dir", Vector2(0, -1)); var z: Vector2 = h.get("ort", q); z -= d * (3.0 + 2.2 * ich); var h2: Dictionary = Strecke.halt(z, 30.0); z = h2.get("ort", z); d = h2.get("dir", d)
	if p.has_method("teleport"): p.teleport(Vector3(z.x, Strecke.hoehe(z), z.y), atan2(-d.x, -d.y))
func _sky() -> Node: return Game.world.sys.get("sky") if Game.world and Game.world.get("sys") is Dictionary and is_instance_valid(Game.world.sys.get("sky")) else null
func _welt_jetzt() -> Dictionary: var s := _sky(); return {hour = snappedf(float(Game.state.get("hour", 12.0)), .001), weather = str(s.get("weather")) if s and s.get("weather") != null else str(Game.state.get("weather", "klar"))}
func _welt(d: Dictionary) -> void:
	var h := Paket.zahl(d, "hour", 0.0, 24.0, -1.0); var alt := float(Game.state.get("hour", 12.0)); if h >= 0.0 and absf(wrapf(h - alt, -12.0, 12.0)) > .03: Game.state.hour = h; Events.time_changed.emit(h)
	var w := Paket.wort(d, "weather", 12)
	var s := _sky(); if w in ["klar", "wolkig", "regen", "nebel", "gewitter"] and (w != _wetter or s and s.get("_fest") != null and s._fest != w):          # auch dann, wenn eine Mission das Wetter wieder freigegeben hat
		_wetter = w
		if s and s.has_method("wetter_fest"): s.wetter_fest(w)
		else: Events.weather_changed.emit(w)
func _host_takt(dt: float) -> void:
	if _regeln_t > 0.0: _regeln_t -= dt; if _regeln_t <= 0.0: _regeln_senden()
	_welt_t -= dt; if _welt_t <= 0.0: _welt_t = 6.0; var w := _welt_jetzt(); w.t = "welt"; an_alle(w)
	_ping_t -= dt
	if _ping_t <= 0.0:
		_ping_t = 2.0; var l := {"1": 0}
		for p: int in _nr: var q := _peer.get_peer(p); if q: l[str(_nr[p])] = int(q.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)); players[_nr[p]].ping = l[str(_nr[p])]
		an_alle({t = "pings", p = l})
	if _upnp_t > 0.0 and internet == "ja": _upnp_t -= dt; if _upnp_t <= 0.0: _upnp_t = 7200.0; _upnp.oeffne(_port)
