extends Node
## MEHRSPIELER fuer bis zu 8 Leute. Einer ist Gastgeber, die anderen treten mit dem kurzen Code (6 Zeichen), alter Code/IP-Adresse oder ueber die LAN-Liste bei. Wie zwei Rechner ohne Router-Einstellungen zueinander finden: weg.gd
##   await host(port := 24555, mit_code := "") -> bool · await join(code_oder_ip) -> bool · abbrechen() · vorwaermen(code) · signal schritt(text, anteil) · weg_art() · weg_text() · await runde_da(code) · leave() · my_code() -> String · codes() -> [{name, code, text}] · get_lan_games() -> Array
##   players: {nr -> {name, farbe, cfg, ping, ich, gastgeber, knoten}}  (offline leer) · online · gastgeber · ich · spielt() · ping()
##   chat(text) · schnell(i) · modi() · starte_modus(art, kurs) -> bool · beende_modus() · status -> letzter Text
##   runde {name, max, privat} · setze_runde_(name, wert) · wirf_raus(nr) · rat() -> [Saetze, was zu tun ist, wenn das Verbinden nicht klappt]
##   signal player_joined(nr) · player_left(nr) · chat_neu(nr, text) · geaendert · regeln_da(aenderungen)      Meldungen: Events.net_status(text, ok)
##   wirt = Nummer des Gastgebers (nicht immer 1, Nummern bleiben beim Gastgeberwechsel) · players[nr].fehlt = Leitung gerade weg · verlust(nr) · signal wieder(nr) · umzug (umzug.gd) = Wiederkommen und Gastgeberwechsel
## Aufbau: rohes ENet (kein RPC), angenommen und weitergereicht in einem eigenen Faden (leitung.gd). Zustand bis 30-mal je Sekunde als kleines Paket (paket.gd), wer weit weg ist seltener (verteiler.gd), alles andere als kurze JSON-Nachricht. Der Gastgeber prueft alles.
## REGELN (regeln.gd): Der Gastgeber bestimmt. Sie kommen mit der Begruessung und bei jeder Aenderung, gelten ueber Game.runden_regeln und sind beim Verlassen wieder weg. Von Mitspielern nimmt niemand Regeln an.
## Uhrzeit und Wetter gibt der Gastgeber vor. Die Autos faehrt jeder Rechner fuer sich, gleich ist nur, wie viel. Die Streifenwagen sehen alle gleich (life/police_teilen.gd).
signal player_joined(nr: int)
signal player_left(nr: int)
signal chat_neu(nr: int, text: String)
signal wieder(nr: int)                      ## war kurz weg und ist zurueck: alles, was er wissen muss, noch einmal schicken
signal geaendert
signal polizei_da(nr: int, d: Dictionary)      ## Streifenwagen (life/police_teilen.gd)
signal regeln_da(aenderungen: Array)          ## [[Titel, Wert], ...]; leer = gerade beigetreten
signal schritt(text: String, anteil: float)          ## waehrend host() und join(): was gerade passiert, 1.0 = drin
const Weg := preload("res://scripts/net/weg.gd")
const Fassung := preload("res://scripts/net/fassung.gd")
const Freunde := preload("res://scripts/net/freunde.gd")
const Teile := preload("res://scripts/ui/lobby_teile.gd")
const Code := preload("res://scripts/net/code.gd")
const Fuss := preload("res://scripts/net/mitfuss.gd")
const Schraub := preload("res://scripts/net/mitschrauben.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Mitfahrer := preload("res://scripts/net/mitfahrer.gd")
const Modus := preload("res://scripts/net/modus.gd")
const Leitung := preload("res://scripts/net/leitung.gd")
const Stimme := preload("res://scripts/net/stimme.gd")
const Verteiler := preload("res://scripts/net/verteiler.gd")
const Umzug := preload("res://scripts/net/umzug.gd")
const Lan := preload("res://scripts/net/lan.gd")
const Upnp := preload("res://scripts/net/upnp.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const PORT := 24555
const MAX := 8
const GEDULD := 5.0                          ## so lange darf ein Neuer schweigen
const FARBEN := ["#ffb020", "#58b8ff", "#ff6b9d", "#7ddc7a", "#c58bff", "#ff7a3c", "#4fe0d0", "#f2e27a"]
const SCHNELL := ["Wheelie!", "Warte auf mich!", "Komm mit!", "Rennen?", "Nochmal!", "Haha!", "Polizei!", "Döner?"]
const PAUSE := "Mitspieler und Code"
var players := {}
var online := false
var gastgeber := false
var ich := 0
var wirt := 0                                ## Nummer des Gastgebers
var umzug: Node
var wieder_s := 60.0                         ## so lange bleibt der Platz frei, wenn jemandem die Leitung wegbricht
var status := ""
var internet := ""                           ## "" = wird geprueft | "ja" = Freunde kommen von ueberall | "nein"
var grund := ""                              ## warum nicht: treffpunkt (kein Internet). Beim Aufmachen zaehlt nur, ob der Treffpunkt erreichbar ist
var treff_an := true                         ## Tests ohne Internet schalten das ab, dann gibt es nur die alten Codes
var weg: Node
var freunde: Node                            ## Freundesliste (freunde.gd)
var runde := {name = "", max = MAX, privat = false}
var modus: Node
var anzeige: CanvasLayer
var stimme: Node                               ## Sprechen in der Naehe (stimme.gd)
var upnp_an := true                          ## Tests schalten das ab
var lan_an := true
var _peer: ENetMultiplayerPeer; var _port := PORT; var _ip := ""; var _mein_code := ""; var _nr := {}; var _pid := {}; var _da := {}; var _leitung: RefCounted; var _nachlauf: Array = []; var _orte := {}; var _plan_t := 0.0; var _takt_ms := 33.0; var _verlauf: Array = []; var _moped: Node3D; var jung_s := 25.0; var _warm := 0.0; var _hin_t := 0.0; var _wart := {}; var _raus_ := {}; var _unsinn := {}; var _bann := {}; var _lan: Node; var _upnp: RefCounted
var _gesendet := 0.0; var _ms := 0.0; var _bild := -1; var _wand := 0.0; var _ruhe := 0.0; var _regeln_t := 0.0; var _regeln_raus := {}; var _teile_t := 1.0; var _teile_h := 0; var _serie := false; var _welt_t := 0.0; var _ping_t := 0.0; var _pings := {}; var _antwort := {}; var _lauf := 0; var _cfg_t := 0.0; var _cfg_neu := false; var _pflege := Vector2.ZERO; var _hin := false; var _chat_t := 0.0; var _upnp_t := 0.0; var _wetter := ""
var arten := {}                              ## weitere Nachrichtenarten: t -> func(von: int, d: Dictionary). von = Spielernummer des Absenders (beim Gast immer 1). Eintragen statt hier im match anbauen
var bilanz := {rein = 0, raus = 0, muell = 0, bytes_raus = 0}

func _ready() -> void:
	weg = Weg.new(); weg.name = "Weg"; weg.net = self; add_child(weg); arten["bruecke"] = weg.vom_netz
	freunde = Freunde.new(); freunde.name = "Freunde"; freunde.net = self; add_child(freunde); arten["freund"] = freunde.nachricht
	stimme = Stimme.new(); stimme.name = "Stimme"; stimme.net = self; add_child(stimme)
	umzug = Umzug.new(); umzug.name = "Umzug"; umzug.net = self; add_child(umzug)
	add_to_group("net"); process_mode = Node.PROCESS_MODE_ALWAYS; modus = Modus.new(); modus.name = "Modus"; modus.net = self; add_child(modus); var rn: Node = (load("res://scripts/rennen/rennen.gd") as GDScript).new(); rn.net = self; add_child(rn); _lan = Lan.new(); _lan.name = "Lan"; add_child(_lan); modus.geaendert.connect(func() -> void: geaendert.emit())
	if DisplayServer.get_name() != "headless": anzeige = (load("res://scripts/net/anzeige.gd") as GDScript).new(); anzeige.net = self; add_child(anzeige)
	Events.bike_config_changed.connect(func() -> void: _cfg_neu = true; _moped_pruefen.call_deferred(true)); Game.regeln_neu.connect(_regeln_neu); Events.weather_changed.connect(func(_k: String) -> void: _welt_t = 0.0)
	_ui_an.call_deferred()
## Pause bekommt in einer Runde den Punkt "Mitspieler und Code" (gleich unter "Weiterfahren")
func _ui_an() -> void: var u := get_tree().get_first_node_in_group("ui") if is_inside_tree() else null; if u and u.has_signal("schirm_gewechselt"): u.schirm_gewechselt.connect(_schirm.bind(u))
func _schirm(name_schirm: String, u: Node) -> void:
	if name_schirm == "menue" and not _begruesst: _begruesst = true; _erstes_menue.call_deferred(u)
	if name_schirm != "pause" or not online: return
	var s: Control = u.oberster(); var l: Variant = s.get("_liste"); if not l is Container or not s.has_method("_punkt") or l.get_children().any(func(k: Node) -> bool: return k.get("titel") == PAUSE): return
	s._punkt(PAUSE, "Freunde einladen, wer dabei ist, Freund werden" + (", Regeln ändern." if gastgeber else "."), func() -> void: u.oeffne("lobby", {reiter = 0}), "leute"); l.move_child(l.get_child(-1), mini(1, l.get_child_count() - 1))
## Einmal je Spielstart: Einladungslink oder --beitreten=CODE fuehrt gleich in die Runde, sonst kurz nachsehen, ob ein Freund faehrt
static var _begruesst := false
func _erstes_menue(u: Node) -> void:
	var c: String = Teile.start_code(); if c != "" and Fassung.veraltet(): u.oeffne("neuversion", {online = true})
	elif c != "": u.oeffne("lobby", {code = c})
	else: freunde.erster_blick()
func _nach_zu() -> void:
	for l: RefCounted in _nachlauf: l.schluss()
	_nachlauf.clear()
func _exit_tree() -> void:
	leave(); var bis := Time.get_ticks_msec() + 250; while Time.get_ticks_msec() < bis and _nachlauf.any(func(l: RefCounted) -> bool: return not l.fertig()): OS.delay_msec(5)          # der Abschied soll noch hinaus
	_nach_zu(); if _upnp: _upnp.ende()
## Das Spiel geht zu (core/schluss.gd): Abschied losschicken, ohne zu warten. abschied_fertig() sagt, ob alles draussen ist
func abschied() -> void:
	if stimme: stimme.zu()
	if freunde: freunde.abschied()
	if online: leave()
	elif _upnp: _upnp.schliesse()
	for q: RefCounted in weg._bruecken: if q.hilft: q.stopp(300)
func abschied_fertig() -> bool: return _nachlauf.all(func(l: RefCounted) -> bool: return l.fertig()) and (_upnp == null or _upnp.ruht()) and (freunde == null or freunde.abschied_fertig()) and weg.abschied_fertig()
func _melde(text: String, ok: bool) -> void: status = text; Events.net_status.emit(text, ok); geaendert.emit()

# ------------------------------------------------------------------ Aufmachen, Beitreten, Gehen
## mit_code = eine bestehende Runde unter ihrem Code weiterfuehren
func host(port := PORT, mit_code := "") -> bool:
	leave(); _nach_zu(); _lauf += 1; var l := _lauf; schritt.emit("Mache deine Runde auf", .3); var r: Dictionary = await weg.oeffne(mit_code, port); if l != _lauf: return false
	if r.peer == null: _melde("Das Spiel konnte nicht geöffnet werden. Läuft Zweitakt schon einmal?", false); return false
	_peer = r.peer; _port = r.port
	_verbinde_signale(); online = true; gastgeber = true; ich = 1; wirt = 1; _hin = false; internet = ""; grund = ""; var g := Regeln.gemerkt(); runde = {name = g.name if g.name != "" else "Runde von %s" % _name(), max = g.max, privat = g.privat}; Game.setze_runde(g.regeln, true); _regeln_raus = Game.runden_regeln.duplicate()
	players = {1: _spieler(1, _name(), _cfg(), true, true)}; _mein_code = Code.zeige(r.code) if r.code != "" else Code.mache(_beste_ip(), _port); umzug.anfang(r.code); umzug._tor = _port; players[1].pz = umzug.pruefzahl(umzug.ausweis); umzug.merke(true); _moped_pruefen.call_deferred(); _lan_stand()
	if upnp_an: _upnp = Upnp.new(); _upnp.fertig.connect(_upnp_da); _upnp.oeffne(_port); _upnp_t = 7200.0
	if not treff_an: internet = "nein"; grund = "treffpunkt"
	schritt.emit("Deine Runde läuft", 1.0); _melde("Deine Runde läuft. Code für deine Freunde: %s" % _mein_code, true); player_joined.emit(1); return true
## Im eigenen Netz sichtbar? Private Runden findet man nur mit dem Code
func _lan_stand() -> void:
	if not lan_an or runde.privat or not gastgeber: _lan.schluss(); return
	_lan.anbieten(func() -> Dictionary: return {name = _name(), port = _port, n = players.size(), max = runde.max, modus = Modus.NAMEN[modus.art], runde = runde.name, regeln = Regeln.kurz(Game.runden_regeln), netz = _mein_code})
## Der Router hat von sich aus aufgemacht: schoen, ein sicherer Weg mehr. Wenn nicht, geht es auch ohne
func _upnp_da(ok: bool, ip: String, _g: String) -> void:
	if online and gastgeber and ok: _ip = ip; weg.upnp(ip)
func _internet_da() -> void:
	if internet == "ja": _melde("Deine Freunde können jetzt mitfahren. Code: %s" % _mein_code, true)
	else: _melde(warum_nicht(), false)
## Der Treffpunkt ist nicht erreichbar. Ohne Internet oder nur er? Das zweite ist etwas anderes, und so steht es dann auch da
func warum_nicht() -> String: return "Dein Code ist noch nicht angemeldet. Ich versuche es weiter, du musst nichts tun." if treff_an and int(weg.mess.get("da", 0)) > 0 else "Gerade kein Internet. Sobald es wieder da ist, gilt dein Code."
## Ein Freund hat alle Wege versucht und kam nicht herein (weg.gd). Erst dann erfaehrt der Gastgeber etwas, hoechstens einmal in der Minute
func _kam_nicht(wer: String, r := "") -> void:
	if Time.get_ticks_msec() < _kam_t: return
	var rat_ := "Lass %s die Runde aufmachen und fahr dort mit." % wer
	if r == "zu": rat_ = "Mit dem Hotspot vom Handy klappt es bei %s meistens." % wer
	elif r == "gleich" or r == "streng" and weg.mess.get("router") == "streng": rat_ = "Macht ein dritter Freund die Runde auf, klappt es."
	_kam_t = Time.get_ticks_msec() + 60000; _melde("%s kam gerade nicht herein. %s" % [wer, rat_], false)
var _kam_t := 0
## Was jetzt sofort hilft, hoechstens drei Saetze
func rat() -> Array:
	if online and gastgeber:
		if internet != "nein": return ["Schick deinen Freunden den Code. Einstellen musst du nichts."]
		return ["Sobald es wieder geht, gilt der Code von allein.", "Im selben WLAN steht die Runde bei deinen Freunden in der Liste."]
	if status == Weg.SATZ_NETZ: return ["Geht im Browser eine Seite auf? Wenn nicht, warte kurz, bis das Internet wieder da ist.", "Sitzt ihr im selben Haus? Dann steht die Runde in der Liste."]
	if status == Weg.SATZ_TREFF: return ["Warte ein, zwei Minuten und versuch es dann noch einmal.", "Klemmt es immer noch? Geh mit dem Rechner kurz über den Hotspot vom Handy ins Internet.", "Sitzt ihr im selben Haus? Dann steht die Runde in der Liste."]
	if status == Weg.SATZ_SPERRE: return ["Geh mit dem Rechner kurz über den Hotspot vom Handy ins Internet.", "In Schulen und Firmen sind Spiele oft gesperrt. Zu Hause klappt es."]
	if status == Weg.SATZ_STUMM: return ["Frag kurz nach, ob dein Freund noch fährt. Hat er neu gestartet, gibt es einen neuen Code.", "Sonst dreht es um: Mach du die Runde auf und schick ihm deinen Code."]
	if status in [Weg.SATZ_WEG, Weg.SATZ_ENDE]: return ["Lass dir den Code noch einmal schicken. Jede neue Runde hat einen neuen."]
	if status == Weg.SATZ_STRENG: return ["Sobald ein Dritter dabei ist, geht es: Er macht auf, ihr beide fahrt mit.", "Seid ihr nur zu zweit? Dann geht einer von euch kurz über den Hotspot vom Handy ins Internet."]
	if status == Weg.SATZ_SPERRE_WIRT: return ["Oder dreht es um: Mach du die Runde auf, und er fährt bei dir mit.", "Fährt noch jemand mit? Dann soll der die Runde aufmachen."]
	return ["Dreht es um: Mach du die Runde auf und schick deinem Freund den neuen Code.", "Klemmt es dann immer noch, geht einer von euch kurz über den Hotspot vom Handy ins Internet."]
func abbrechen() -> void: if not online: leave()
func vorwaermen(c := "") -> void: var z := Code.lies(c); weg.vorwaermen(z.treff if z.ok else "")
func runde_da(c: String) -> Dictionary: var z := Code.lies(c); return await weg.runde_da(z.treff) if z.ok and z.treff != "" else {}
func weg_art() -> String: return weg.art if online and not gastgeber else ""
func weg_text() -> String: return {wlan = "Ihr seid im selben WLAN.", vpn = "Verbunden über euer VPN.", ipv6 = "Direkt verbunden.", direkt = "Direkt verbunden.", bruecke = "Ein Mitspieler leitet weiter."}.get(weg_art(), "")
## Der Anschluss der Runde ist weg (Netz gewechselt, WLAN kurz aus): alle raus, am selben Port neu auf. Runde, Code und Regeln bleiben
func _peer_weg() -> void:
	for p: int in _nr.keys(): _getrennt(p)
	_leitung_zu()
func _peer_neu() -> bool:
	var e := ENetMultiplayerPeer.new(); if e.create_server(_port, MAX + 8) != OK: return false
	_peer = e; _verbinde_signale(); return true
## Warum die Verbindung nicht zustande kam: am Code sieht man, wo der Gastgeber sitzt
func _warum(ip: String) -> String:
	var meine: Array = _adressen(); var kopf := ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "."
	match Code.art(ip):
		"lan": if not meine.any(func(a: String) -> bool: return a.begins_with(kopf)): return "Dieser Code gilt nur im WLAN des Gastgebers. Seid ihr nicht im selben Haus? Dann lass dir den Internet-Code schicken."
		"vpn": if not meine.any(func(a: String) -> bool: return Code.art(a) == "vpn"): return "Das ist ein VPN-Code. Starte Radmin VPN oder Hamachi und geh in dieselbe Gruppe wie der Gastgeber."
		"netz": return "Keine Antwort. Läuft die Runde noch? Lasst euch den kurzen Code mit 6 Zeichen geben, der klappt fast immer."
	return "Keine Antwort. Läuft die Runde noch? Fragt Windows beim Gastgeber nach der Firewall, muss er „Zugriff zulassen“ anklicken."
func join(ziel: String) -> bool:
	var z := Code.lies(ziel); if not z.ok: _melde(z.grund, false); return false
	if z.treff == "" and Code.art(z.ip) == "netz": for q: Dictionary in _lan.spiele(): if q.netz == Code.mache(z.ip, z.port): z = Code.lies(q.code)          # Internet-Code, aber der Gastgeber sitzt im selben WLAN: der kurze Weg klappt immer
	leave(); _lauf += 1; var l := _lauf; _antwort = {}; umzug.anfang(z.treff, z.ip, z.port); _melde("Verbinde …", true); var bis := 0
	var kurz := ""; if z.treff == "" and treff_an:                                                       # Runde aus der Liste: Kommt der kurze Weg nicht durch (Windows beim Gastgeber fragt noch), geht es ueber den Code
		for q: Dictionary in _lan.spiele(): if q.ip == z.ip and q.port == z.port: var y := Code.lies(q.netz); kurz = y.treff if y.ok else ""
	if z.treff == "":
		schritt.emit("Verbinde", .2); _peer = ENetMultiplayerPeer.new(); if _peer.create_client(z.ip, z.port) != OK: _peer = null; _melde("Die Verbindung konnte nicht gestartet werden.", false); return false
		_verbinde_signale(); bis = Time.get_ticks_msec() + (2500 if kurz != "" else 9000)
		while l == _lauf and _peer and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING and Time.get_ticks_msec() < bis: await get_tree().process_frame
		if l != _lauf: return false
		if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
			if kurz == "": leave(); _melde(_warum(z.ip), false); return false
			_leitung_zu(); z.treff = kurz; umzug.anfang(kurz)
	if z.treff != "":
		var r: Dictionary = await weg.verbinde(z.treff); if l != _lauf: return false
		if r.peer == null: leave(); _melde(r.satz, false); return false
		_peer = r.peer; _verbinde_signale()
	schritt.emit("Gleich bist du drin", .9)
	_an(1, hallo({})); bis = Time.get_ticks_msec() + 7000
	while l == _lauf and _peer and _antwort.is_empty() and Time.get_ticks_msec() < bis: await get_tree().process_frame
	if l != _lauf: return false
	if _antwort.get("t") != "willkommen":
		var g := Paket.satz(_antwort.get("grund")); if "version" in g.to_lower() and not _antwort.has("v"): g = Fassung.ALT          # so antwortet nur eine Runde mit 0.2.1 oder aelter
		leave(); _melde(g if g != "" else "Dein Freund antwortet nicht. Versuch es noch einmal.", false); return false
	_mein_code = Code.zeige(z.treff) if z.treff != "" else (_mein_code if _mein_code != "" else Code.mache(z.ip, z.port)); schritt.emit("Du bist dabei", 1.0); await get_tree().process_frame; if l != _lauf or not online: return false
	_melde("Du bist dabei. %d Leute auf der Strecke." % players.size(), true); regeln_da.emit([]); return true
## Gleich beim Empfang, nicht erst im naechsten Bild: Direkt danach kommen schon die Mitspieler, jeder in einer eigenen Nachricht
func _aufgenommen(d: Dictionary) -> void:
	_antwort = d; online = true; ich = int(Paket.zahl(d, "nr", 1, MAX, 2)); wirt = int(Paket.zahl(d, "wirt", 1, MAX, 1)); _hin = true; _hin_t = 0.0; players = {ich: _spieler(ich, _name(), _cfg(), true, false)}; players[ich].pz = umzug.pruefzahl(umzug.ausweis); umzug.amt = int(Paket.zahl(d, "amt", 0, 9999, 0)); _gast_werden(d); umzug.merke(true); player_joined.emit(ich)
## Alles, was der Gastgeber vorgibt: beim Beitritt, nach einer Pause und beim neuen Gastgeber
func _gast_werden(d: Dictionary) -> void:
	gastgeber = false; for i: int in players: players[i].gastgeber = i == wirt
	runde = Regeln.runde_pruefe(d.get("runde")); Game.setze_runde(Regeln.pruefe(d.get("regeln"))); _moped_pruefen.call_deferred(); if _lan: _lan.schluss()
	if _upnp: _upnp.schliesse()
	internet = ""; grund = ""; var c := Code.lies(Paket.wort(d, "code", 12)); if c.ok and c.treff != "": _mein_code = Code.zeige(c.treff); umzug.ziel = c.treff
	if d.get("welt") is Dictionary: _welt(d.welt)
## Die Runde uebernehmen (umzug.gd). r = Ergebnis von weg.oeffne
func _wirt_werden(r: Dictionary) -> void:
	_peer = r.peer; _port = r.port; _nr.clear(); _pid.clear(); _da.clear(); _verbinde_signale(); gastgeber = true; wirt = ich; _hin = false; for i: int in players: players[i].gastgeber = i == ich; players[i].ping = 0
	if r.code != "": _mein_code = Code.zeige(r.code); umzug.ziel = r.code; umzug.selbst = r.code
	elif umzug.ziel == "": _mein_code = Code.mache(_beste_ip(), _port)
	umzug._tor = _port; internet = "" if treff_an else "nein"; grund = "" if treff_an else "treffpunkt"; Game.setze_runde(Game.runden_regeln.duplicate(), true); _regeln_raus = Game.runden_regeln.duplicate(); _welt_t = 0.0; _wetter = ""; var sky := _sky(); if sky and sky.has_method("wetter_fest"): sky.wetter_fest("")
	_lan_stand(); if upnp_an: _upnp = Upnp.new(); _upnp.fertig.connect(_upnp_da); _upnp.oeffne(_port); _upnp_t = 7200.0
	geaendert.emit()
func hallo(mehr: Dictionary) -> Dictionary: var d := {t = "hallo", v = Paket.PROTO, name = _name(), cfg = Paket.cfg_raus(_cfg()), ausweis = umzug.ausweis, router = str(weg.mess.router) if int(weg.mess.da) > 0 else "zu"}; d.merge(mehr); return d
## Runde verlassen. Als Gastgeber: Die anderen fahren unter demselben Code weiter, der mit der besten Leitung uebernimmt
func leave() -> void:
	_lauf += 1; umzug.stopp(); if online and _leitung: 
		if not gastgeber: _an(1, {t = "tschuess"})
		elif umzug.abschied() and weg.treff: weg.treff.wirt = false                                      # der Code gilt weiter: am Treffpunkt nicht abmelden
	if weg: weg.abbruch()
	if online: umzug.merke(false)
	_leitung_zu(online)
	var war := online; online = false; if modus and modus.phase != "aus": modus._aus()
	for i: int in players.keys(): var k: Variant = players[i].knoten; if is_instance_valid(k): k.queue_free()
	players.clear(); for d: Dictionary in [_nr, _pid, _da, _wart, _raus_, _unsinn, _pings, _antwort, _orte]: d.clear()
	Game.setze_runde({}); _regeln_t = 0.0; _regeln_raus = {}; if war: _moped_pruefen.call_deferred()
	gastgeber = false; ich = 0; wirt = 0; _wetter = ""; _mein_code = ""; internet = ""; if _lan: _lan.schluss()
	if _upnp: _upnp.schliesse()
	if war: var sky := _sky(); if sky and sky.has_method("wetter_fest"): sky.wetter_fest(""); Events.weather_changed.emit(str(Game.state.get("weather", "klar")))
	if war: geaendert.emit()
func my_code() -> String: return _mein_code
func codes() -> Array:
	var l := []; if not online: return l
	if not gastgeber: return [{name = "Dieses Spiel", code = _mein_code, text = ""}]
	if treff_an: l.append({name = "Für alle", code = _mein_code, text = "Egal, wo deine Freunde sind"}); if internet != "nein": return l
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
func ping() -> int: return 0 if gastgeber or _leitung == null or not online else _leitung.ping(1)
func verlust(nr: int) -> float: return float(players[nr].get("verlust", 0.0)) if players.has(nr) else 0.0
func name_von(nr: int) -> String: return players[nr].name if players.has(nr) else "Jemand"
func ort_von(nr: int) -> Vector3:
	if nr == ich: return Game.ich().global_position if is_instance_valid(Game.player) else Vector3.INF
	var k: Variant = players[nr].knoten if players.has(nr) else null; return k.ort() if is_instance_valid(k) and k.alter < 3.0 and not k.letzt.is_empty() else Vector3.INF
func rollen(f: int) -> void: for i: int in players: if is_instance_valid(players[i].knoten): players[i].knoten.zeige_rolle("faenger" if i == f else "")

# ------------------------------------------------------------------ Spielen
func chat(text: String) -> void:
	var t := Paket.satz(text); if t == "" or not online or _chat_t > 0.0: return
	_chat_t = .6; if gastgeber: an_alle({t = "chat", nr = ich, text = t}); chat_neu.emit(ich, t)
	else: _an(1, {t = "chat", text = t})
func schnell(i: int) -> void: if i >= 0 and i < SCHNELL.size(): chat(SCHNELL[i])
func modi() -> Array: return Modus.NAMEN.keys().map(func(k: String) -> Dictionary: return {id = k, name = Modus.NAMEN[k], text = Modus.TEXT.get(k, "")})
func starte_modus(art: String, kurs := "") -> bool:
	if not online or not gastgeber: Events.toast.emit("Nur der Gastgeber", "startet Rennen und Spiele.", "warn"); return false
	return modus.starte(art, kurs)
func beende_modus() -> void: modus.beende()
func melde_wert(d: Dictionary) -> void:
	if gastgeber: modus.wert(ich, d)
	else: d.t = "wert"; _an(1, d)
func zeige_ergebnis(art: String, st: Array, geld: int) -> void: if anzeige: anzeige.ergebnis(art, st, geld)

# ------------------------------------------------------------------ Leitung
func _verbinde_signale() -> void: _leitung = Leitung.new(); _leitung.starte(_peer); _leitung.geduld(1, 32, 6000, 12000)
## sanft = die letzten Nachrichten noch zustellen, das macht der Faden im Hintergrund
func _leitung_zu(sanft := false) -> void:
	if _leitung:
		if sanft: _leitung.nachlauf(.5); _nachlauf.append(_leitung)
		else: _leitung.schluss()
	_leitung = null; _peer = null
func _verbunden(p: int) -> void:
	if not gastgeber: return
	if int(_bann.get(_leitung.adresse(p), 0)) > Time.get_ticks_msec(): _leitung.trenne(p, true); return
	_leitung.geduld(p, 32, 6000, 12000); _wart[p] = GEDULD; _da[p] = true
## Eine Leitung ist weg. Beim Gastgeber bleibt der Platz frei, ein Gast sucht sich von allein den Weg zurueck (umzug.gd)
func _getrennt(p: int) -> void:
	_wart.erase(p); _unsinn.erase(p); _raus_.erase(p); _da.erase(p)
	if gastgeber:
		if _nr.has(p): var nr: int = _nr[p]; _nr.erase(p); _pid.erase(nr); _verteile(); umzug.weg_mit(nr)
	elif online and not umzug.laeuft: umzug.los.call_deferred()
func _hinaus(g: String) -> void: leave.call_deferred(); _melde.call_deferred(g if g != "" else "Der Gastgeber ist weg. Du fährst jetzt allein weiter.", false)
## Solange ich den Weg zurueck suche, geht nur das "hallo" hinaus: Der neue Gastgeber kennt mich noch nicht
func _an(p: int, d: Dictionary, sicher := true) -> void: if gastgeber or not online or not umzug.laeuft or d.get("t") == "hallo": _roh(p, Paket.text(d), sicher)
func _roh(p: int, b: PackedByteArray, sicher: bool) -> void: if _leitung: _leitung.sende(p, b, sicher)
## Wer bekommt wen wie oft: nach Entfernung, und so, dass das Hochladen reicht
func _verteile() -> void:
	_orte.clear(); for i: int in players: _orte[i] = ort_von(i)
	if _leitung == null: return
	if gastgeber: _leitung.setze(_nr, Verteiler.plan(_orte, _nr, ich, _leitung.rede_rate)); stimme.verteile(_leitung, _orte, _nr); _takt_ms = 33.0
	elif _orte.has(ich): _takt_ms = Verteiler.takt(_orte[ich], _orte, ich)
func an_alle(d: Dictionary, sicher := true, ausser := 0) -> void: var b := Paket.text(d); for p: int in _nr: if p != ausser: _roh(p, b, sicher)
func polizei(d: Dictionary, sicher := false) -> void:
	if online and gastgeber: an_alle(d, sicher)
	elif online: _an(1, d, sicher)
func _raus(p: int, grund: String, sperren := false) -> void:                  ## hoeflich ablehnen, dann trennen
	if _raus_.has(p): return
	if sperren: _bann[_leitung.adresse(p)] = Time.get_ticks_msec() + 60000; bilanz.muell += 1
	_an(p, {t = "nein", grund = grund, v = Paket.PROTO}); _raus_[p] = .5; _wart.erase(p); if _nr.has(p): var nr: int = _nr[p]; _nr.erase(p); _pid.erase(nr); _weg(nr); an_alle({t = "weg", nr = nr})
func _process(dt: float) -> void:
	for i in range(_nachlauf.size() - 1, -1, -1): if _nachlauf[i].fertig(): _nachlauf.remove_at(i)
	if online and not umzug.laeuft: umzug.takt(dt)
	if _leitung:
		var ln := _leitung; for x: Array in ln.hole(): _paket(x[0], x[1], x[2]); if _leitung != ln: break
	if _leitung:
		for p: int in _wart.keys(): _wart[p] -= dt; if _wart[p] <= 0.0: _raus(p, "Zu lange nichts gesagt.")
		for p: int in _raus_.keys(): _raus_[p] -= dt; if _raus_[p] <= 0.0: _raus_.erase(p); _leitung.trenne(p)
		bilanz.raus = _leitung.raus; bilanz.bytes_raus = _leitung.bytes
	if not online: return
	_chat_t = maxf(0.0, _chat_t - dt); _plan_t -= dt; if _plan_t <= 0.0: _plan_t = .4; _verteile()
	_senden(dt); modus.takt(dt)
	if gastgeber and _leitung: _host_takt(dt)
## x kommt aus dem Netz-Faden: Dictionary = geprueftes Fahrpaket, Bytes = Nachricht, Zahl = Ereignis
func _paket(p: int, x: Variant, an: float) -> void:
	if x is int:
		match x:
			Leitung.KOMMT: _verbunden(p)
			Leitung.GEHT: _getrennt(p)
			Leitung.FLUT: _raus(p, "Zu viele Daten auf einmal.", true)
			Leitung.MUELL: _muell(p)
		return
	bilanz.rein += 1; if gastgeber and (_raus_.has(p) or not _da.has(p)) or not gastgeber and p != 1: return          # nicht in _da = gleich wieder getrennt: Seine Nachrichten gelten nicht mehr
	if x is Dictionary:
		if gastgeber and not _nr.has(p): return
		var nr: int = _nr[p] if gastgeber else int(x.id); if players.has(nr) and nr != ich: players[nr].knoten.paket(x, an)
		return
	var d := Paket.lies_text(x); if d.is_empty(): _muell(p); return
	if gastgeber: _vom_spieler(p, d)
	else: _vom_gastgeber(d)
func _muell(p: int) -> void:
	bilanz.muell += 1; if not gastgeber: return
	var n: int = _unsinn.get(p, 0) + 1; _unsinn[p] = n; if n >= 6 or not _nr.has(p) and n >= 2: _raus(p, "Deine Daten sind kaputt.", true)

## Jemand mit anderer Version will dazu: Beide Seiten sagen, wer aktualisieren muss
var _streit_t := -99999
func _andere_fassung(p: int, d: Dictionary) -> void:
	var v := int(Paket.zahl(d, "v", 0, 99999, 0)); _raus(p, Fassung.NEU if v < Paket.PROTO else Fassung.ALT)
	if Time.get_ticks_msec() - _streit_t < 15000: return
	_streit_t = Time.get_ticks_msec(); var wer := Paket.name_(d.get("name")); _melde("%s wollte mitfahren, hat aber eine ältere Version. Sie wird im Launcher aktualisiert." % wer if v < Paket.PROTO else "%s hat eine neuere Version. Aktualisiere dein Spiel im Launcher." % wer, false)
func _vom_spieler(p: int, d: Dictionary) -> void:
	if not _nr.has(p):
		if d.t != "hallo": _muell(p); return
		if int(Paket.zahl(d, "v", 0, 99999, 0)) != Paket.PROTO: _andere_fassung(p, d); return
		var alt: int = umzug.kenne(p, d); var nr := alt; if alt == 0: for i in range(1, MAX + 1): if not players.has(i): nr = i; break
		if alt == 0 and (nr == 0 or players.size() >= int(runde.max)): _raus(p, "Die Runde ist voll. Der Gastgeber lässt %d Leute mitfahren." % runde.max); return
		if alt: umzug.zurueck(nr, p)
		_wart.erase(p); _nr[p] = nr; _pid[nr] = p; var x := {nr = nr, name = players[nr].name if alt else _eindeutig(Paket.name_(d.get("name"))), cfg = Paket.cfg_raus(_darf(Paket.cfg(d.get("cfg"), Game))), pz = umzug.pruefzahl(Paket.wort(d, "ausweis", 16))}
		_an(p, {t = "willkommen", nr = nr, wirt = ich, amt = umzug.amt, wieder = alt > 0, leute = players.keys() + ([] if alt else [nr]), code = _mein_code if umzug.ziel != "" else "", welt = _welt_jetzt(), modus = modus.fuer_neue(), regeln = Game.runden_regeln, runde = {name = runde.name, max = runde.max, privat = runde.privat}})
		for i: int in players: if i != nr: _an(p, {t = "dabei", alt = true, nr = i, name = players[i].name, cfg = Paket.cfg_raus(players[i].cfg), pz = players[i].get("pz", ""), fehlt = players[i].get("fehlt", false)})
		if alt:
			_cfg_von(nr, Paket.cfg(x.cfg, Game)); an_alle({t = "cfg", nr = nr, cfg = x.cfg}, true, p); if d.get("stand") is Dictionary: modus.nachtrag(nr, d.stand)
		else: x.t = "dabei"; an_alle(x, true, p); _dazu(x, true)
		players[nr].router = Paket.wort(d, "router", 10); _verteile(); umzug._erbe_t = .5; return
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
		"tschuess": _nr.erase(p); _pid.erase(nr); _weg(nr); an_alle({t = "weg", nr = nr}); _raus_[p] = .3
		"fuss":
			var fd := Fuss.sauber(d, nr); if fd.is_empty(): _muell(p); return
			Fuss.an_spieler(players[nr], fd); an_alle(fd, fd.a == 0, p)
		_:
			if arten.has(d.t): arten[d.t].call(nr, d)
			else: _muell(p)
func _vom_gastgeber(d: Dictionary) -> void:
	var nr := int(Paket.zahl(d, "nr", 0, MAX, 0))
	match str(d.t):
		"willkommen":
			if not online: _aufgenommen(d)
			elif umzug.laeuft: umzug.neu(d)
		"nein":
			_antwort = d; if online and not umzug.laeuft: _hinaus(Paket.satz(d.get("grund")))
		"umzug": if online: umzug.umzug(d)
		"erbe": if online: umzug.lies_erbe(d)
		"fehlt": if online and nr != ich: umzug._fehlt(nr, d.get("an") == true)
		"ende": if online: _hinaus("Der Gastgeber hat die Runde beendet. Du fährst allein weiter, mit deinen eigenen Einstellungen.")
		"dabei":
			if not online or nr < 1 or nr == ich: return
			if players.has(nr): _bekannt(nr, d)
			else: _dazu(d, d.get("alt") != true)
		"weg": if online and nr != ich: _weg(nr)
		"cfg": if online and players.has(nr) and nr != ich: _cfg_von(nr, Paket.cfg(d.get("cfg"), Game))
		"chat": var t := Paket.satz(d.get("text")); if online and t != "" and players.has(nr): chat_neu.emit(nr, t)
		"welt": if online: _welt(d)
		"fuss": if online and players.has(nr) and nr != ich: Fuss.an_spieler(players[nr], Fuss.sauber(d, nr))
		"pings": if online and d.get("p") is Dictionary: for i: int in players: players[i].ping = int(Paket.zahl(d.p, str(i), 0, 9999, 0)); players[i].verlust = Paket.zahl(d.v, str(i), 0.0, 100.0, 0.0) * .01 if d.get("v") is Dictionary else 0.0
		"modus": if online: modus.an(d)
		"regeln": if online: _regeln_an(d)
		"pol": if online: polizei_da.emit(wirt, d)
		_: if online and arten.has(d.t): arten[d.t].call(wirt, d)

# ------------------------------------------------------------------ Spieler
func _name() -> String: return Paket.name_(Game.settings.get("name", ""))
func _cfg() -> Dictionary:
	var c: Dictionary = _darf(Game.config()) if Game.state.get("bikes") is Dictionary and Game.state.bikes.has(Game.state.get("current", "")) else Game.stock_config("s51")
	if Game.state.get("figur") is Dictionary: c = c.duplicate(); c.figur = Game.state.figur          # dein Charakter faehrt mit
	return c
func _eindeutig(t: String) -> String:
	var alle := players.values().map(func(x: Dictionary) -> String: return x.name); var u := t; var k := 2; while alle.has(u): u = t + " %d" % k; k += 1
	return u
func _spieler(nr: int, nm: String, c: Dictionary, selbst: bool, gast: bool) -> Dictionary: return {nr = nr, name = nm, farbe = Color(FARBEN[(nr - 1) % FARBEN.size()]), cfg = c, ping = 0, verlust = 0.0, fehlt = false, pz = "", ich = selbst, gastgeber = gast, knoten = null}
func _dazu(x: Dictionary, melden: bool) -> void:
	var nr := int(Paket.zahl(x, "nr", 0, MAX, 0)); if nr < 1 or nr == ich or players.has(nr): return
	var s := _spieler(nr, Paket.name_(x.get("name")), Paket.cfg(x.get("cfg"), Game), false, nr == wirt); s.pz = Paket.wort(x, "pz", 20); s.fehlt = x.get("fehlt") == true; var k := Mitfahrer.new(); k.name = "Mitfahrer%d" % nr; add_child(k); k.setup(nr, s.name, s.farbe, s.cfg); s.knoten = k; players[nr] = s; player_joined.emit(nr); geaendert.emit(); if melden: _melde("%s fährt jetzt mit." % s.name, true)
## Nach einer Pause: Mein Bild von den anderen auffrischen, ohne sie neu hinzustellen
func _bekannt(nr: int, x: Dictionary) -> void:
	var s: Dictionary = players[nr]; s.name = Paket.name_(x.get("name")); s.pz = Paket.wort(x, "pz", 20); s.gastgeber = nr == wirt; s.fehlt = x.get("fehlt") == true; var c := Paket.cfg(x.get("cfg"), Game); if c != s.cfg: _cfg_von(nr, c)
	umzug.zeige(); geaendert.emit()
func _weg(nr: int, still := false) -> void:
	if not players.has(nr) or nr == ich: return
	var s: Dictionary = players[nr]; players.erase(nr); if is_instance_valid(s.knoten): s.knoten.queue_free()
	player_left.emit(nr); if not still: _melde("%s ist weg." % s.name, true)
func _cfg_von(nr: int, c: Dictionary) -> void: players[nr].cfg = c; if is_instance_valid(players[nr].knoten): players[nr].knoten.neu_cfg(c)

# ------------------------------------------------------------------ Regeln der Runde
func _darf(c: Dictionary) -> Dictionary: return Regeln.erlaubt(c, Game.runden_regeln) if online else c
## Der Gastgeber hat etwas umgestellt (Lobby oder Einstellungen). Kurz warten, damit schnelles Durchschalten eine Nachricht gibt und nicht zehn
func _regeln_neu() -> void:
	if online and gastgeber and Game.runden_regeln != _regeln_raus: _regeln_t = .35
	_moped_pruefen.call_deferred()
func _regeln_senden() -> void:
	_regeln_raus = Game.runden_regeln.duplicate(); an_alle({t = "regeln", regeln = _regeln_raus, runde = {name = runde.name, max = runde.max, privat = runde.privat}}); _welt_t = 0.0; if not umzug.geerbt: Regeln.merke(runde, _regeln_raus)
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
		if v.has_method("zeichen"): var z: int = v.zeichen(); o.panne = z & 2 != 0; o.rauch = maxf(float(o.rauch), .55 if z & 2 and z & 1 else .34 if z & 1 else .20 if z & 4 else 0.0)      # heiss, geklemmt oder Notlauf: das sehen auch die anderen
		o.schild_weg = float(f.get("kennzeichen", 1.0)) < .5; o.spiegel_weg = float(f.get("spiegel", 1.0)) < .5; o.blinker_weg = float(f.get("blinker", 1.0)) < .5
	var p: Variant = Game.player; if is_instance_valid(p) and p.get("com") is Vector3: o.com = p.com
	if is_instance_valid(p) and p.has_method("netz_extra"): o.auto = p.netz_extra()
	return o
func _senden(dt: float) -> void:
	var p: Variant = Game.player; if umzug.laeuft or not is_instance_valid(p) or p.get("st") == null or Game.in_menu: return
	if p != _moped: _moped = p; _warm = .3; _serie = false; _moped_pruefen()                         # frisch gebaut: steht im ersten Moment noch am Nullpunkt
	if _hin:
		_zum_gastgeber(p); _hin_t += dt
		if _hin_t < 2.0: return                                                                     # erst neben den Gastgeber stellen, dann zeigen
	_warm -= dt; if _warm > 0.0: return
	Fuss.sende(self, dt); Schraub.takt(self, dt)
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
	_ms += 1000.0 / Engine.physics_ticks_per_second; if not online: return
	_hilfe_deckel(); var p: Variant = Game.player; if _leitung == null or umzug.laeuft or not is_instance_valid(p) or p.get("st") == null or Game.in_menu or p != _moped or _warm > 0.0 or _hin and _hin_t < 2.0: return
	_ruhe += dt; var st: RefCounted = p.st; var alle := _takt_ms if (st.velocity as Vector3).length() >= .05 or st.horn else 150.0          # im Stand reichen 6 Pakete je Sekunde
	var seit := _ms - _gesendet; if seit < alle - 9.0: _halb(p, st, seit, alle); return
	_gesendet = _ms; var alt: Transform3D = st.transform; st.transform = p.global_transform; var x := extra(); var b := Paket.packe(st, x, int(_ms)); var o: Vector3 = p.global_position; b[1] = ich
	# Der letzte Zustand faehrt noch einmal mit (19 Byte): Geht ein Paket verloren, fehlt trotzdem nichts. Aus der Ferne ist es die Stelle dazwischen
	var l := []; for h: Dictionary in _verlauf: var vor := roundi(_ms - h.ms); if l.size() < 1 and vor > 0 and vor < 200 and o.distance_to(h.pos) < 20.0: l.append({vor = vor, pos = h.pos, rot = h.rot, velocity = h.velocity})
	_merk(st, x); st.transform = alt; _leitung.eigener(ich, Paket.mit_alten(b, l))
func _merk(st: RefCounted, x: Dictionary) -> void: _verlauf = [{ms = _ms, pos = st.transform.origin, rot = (st.transform.basis as Basis).orthonormalized().get_rotation_quaternion(), velocity = Paket.am_boden(st, x.com) if x.has("com") else st.velocity}]
func _halb(p: Node3D, st: RefCounted, seit: float, alle: float) -> void:
	if alle < 60.0 or alle > 120.0 or seit < alle * .5 - 9.0 or _verlauf.size() and _verlauf[0].ms > _gesendet: return
	var alt: Transform3D = st.transform; st.transform = p.global_transform; _merk(st, {com = p.com} if p.get("com") is Vector3 else {}); st.transform = alt
## Regeln "Hilfe hoechstens" (nur nach unten) und "Teile gehen kaputt": gelten am eigenen Moped auch dann, wenn bike.gd noch die eigene Einstellung liest
func _hilfe_deckel() -> void:
	var p: Variant = Game.player; if not is_instance_valid(p) or not p.get("assist") is float: return
	if online and p.get("_pannen") is bool: p._pannen = bool(Game.regel("pannen"))
	var h := float(Game.regel("assist")); if p.assist > h + .001: p.assist = h; var m: Variant = p.get("motor"); if m is Object and m.get("hilfe") is bool: m.hilfe = h > .15
func _zum_gastgeber(p: Node3D) -> void:
	if Zuhause.da(): _hin = false; _warm = .3; return          # wer ein Zuhause hat, startet dort (core/main.gd)
	var o := ort_von(wirt); if o == Vector3.INF: return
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
		_ping_t = 2.0; var l := {str(ich): 0}; var v := {}
		for p: int in _nr: var i: int = _nr[p]; players[i].ping = _leitung.ping(p); players[i].verlust = _leitung.verlust(p); l[str(i)] = players[i].ping; if players[i].verlust > .004: v[str(i)] = roundi(players[i].verlust * 100.0)
		an_alle({t = "pings", p = l, v = v})
	if _upnp_t > 0.0 and internet == "ja": _upnp_t -= dt; if _upnp_t <= 0.0: _upnp_t = 7200.0; _upnp.oeffne(_port)
