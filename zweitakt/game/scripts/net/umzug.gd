extends Node
## WIEDERKOMMEN UND GASTGEBERWECHSEL. Kind von net.gd. Die Runde bleibt dabei immer online, jeder faehrt bei sich einfach weiter.
## WIEDERKOMMEN: Ist die Leitung weg, bleibt der Platz net.wieder_s (60 s) frei (players[nr].fehlt, "gleich wieder da"). Der Gast sucht von allein den Weg zurueck. Damit niemand einen fremden Platz bekommt,
##   hat jeder ein eigenes Kennwort (ausweis, 16 Zeichen). Alle kennen davon nur die Pruefzahl (players[nr].pz), denn jeder kann Gastgeber werden.
## GASTGEBERWECHSEL: Der Gastgeber sagt laufend, wer nach ihm dran waere (erbe, die beste Leitung zuerst). Geht er, uebernimmt der erste, die anderen kommen unter demselben Code zu ihm. Alle Nummern bleiben.
##   Faellt er nur aus, sucht jeder ihn erst ein paar Sekunden. Der erste mit funktionierendem Internet macht dann weiter, kommt der alte zurueck, ist er Mitfahrer.
## GENAU EIN GASTGEBER: Nach einem Aussetzer koennen zwei unter demselben Code offen haben (der alte war nur kurz weg, sein Bruder im selben Haus hing noch an ihm). Darum fragt jeder Gastgeber, dem jemand fehlt oder dessen Internet weg war,
##   ein paar Mal am Treffpunkt nach einem zweiten (weg.zweiter). Beide vergleichen dieselben vier Zahlen: Es bleibt, wer mehr Leute hat, sonst wer spaeter uebernommen hat (amt), sonst die kleinere Nummer. Der andere schickt seine Leute hin und faehrt selbst dort mit.
##   takt(dt) · los(geplant) · stopp() · kenne(d) · zurueck(nr) · neu(d) bei der Wiederaufnahme · weg_mit(p) Leitung eines Mitspielers ist weg · liste() · laeuft
const Paket := preload("res://scripts/net/paket.gd")
const Code := preload("res://scripts/net/code.gd")
const STILL := 2.0                           ## s ohne Lebenszeichen: "gleich wieder da"
const WEG := 4.5                             ## s: ab hier wird gesucht. Kuerzere Funkloecher holt die Leitung selbst auf
const SUCHE := 4.0                           ## s: so lange sucht der erste Erbe den alten Gastgeber, bevor er uebernimmt
const NAECHSTER := 9.0                       ## s: so viel spaeter ist der naechste Erbe dran
const HINUEBER := 25.0                       ## s: so lange suchen alle den anderen Gastgeber, bevor doch wieder jemand von uns aufmacht
const DATEI := "user://runde.json"
var net: Node
var laeuft := false                          ## ich suche gerade den Weg zurueck
var erbe: Array = []                         ## [[Nummer, Adresse im selben Netz oder ""], ...]
var ausweis := ""
var amt := 0                                 ## wie oft die Runde schon den Gastgeber gewechselt hat
var geerbt := false                          ## diese Runde habe ich von jemandem uebernommen
var ziel := ""                               ## Treffpunkt-Code (6 Zeichen) oder ""
var selbst := ""                             ## derselbe Code, aber nur so, wie ich ihn selbst eingegeben oder geoeffnet habe. Was der Gastgeber dazu sagt, zaehlt hier nicht (admin.gd unterschreibt nur dafuer)
var adresse := []                            ## [ip, port] des Gastgebers, wenn ohne Treffpunkt verbunden
var protokoll := []                          ## [ms, Text] fuer den Pruefstand
var _g := 0; var _seit := 0; var _frist := {}; var _t := 0.0; var _erbe_t := 0.0; var _punkte := {}; var _grenze := 0; var _allein := 0; var _tor := 24555; var _such_t := 0; var _hatte := false; var _fragen: Array = []; var _fragt := false; var _fehlten := 0; var _frag_n := 0; var _eigen_still := false; var _art := ""; var _alt_name := ""

func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
func _ms() -> int: return Time.get_ticks_msec()
func _notiz(t: String) -> void: protokoll.append([_ms(), t]); if protokoll.size() > 100: protokoll.pop_front()
static func pruefzahl(a: String) -> String: return ("ZWEITAKT|" + a).sha256_text().left(20) if a.length() == 16 else ""

# ------------------------------------------------------------------ Kennwort
## Neue Runde. Bin ich vor wenigen Minuten aus genau dieser Runde geflogen (Absturz, Strom weg), gilt mein alter Platz wieder
func anfang(code := "", ip := "", port := 0) -> void:
	stopp(); erbe = []; geerbt = false; amt = 0; _fehlten = 0; _frag_n = 0; _frist.clear(); _punkte.clear(); _hatte = false; ziel = code; selbst = code; adresse = [ip, port] if ip != "" else []; ausweis = ""; protokoll = []
	var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATEI)) if FileAccess.file_exists(DATEI) else null
	if x is Dictionary and code != "" and x.get("code") == code and x.get("ausweis") is String and (x.ausweis as String).length() == 16 and absf(Paket.zahl(x, "zeit", 0, 1e12, 0) - Time.get_unix_time_from_system()) < 4000.0: ausweis = x.ausweis
	else: ausweis = Crypto.new().generate_random_bytes(8).hex_encode()
func merke(an: bool) -> void:
	if not an:
		if FileAccess.file_exists(DATEI): DirAccess.remove_absolute(ProjectSettings.globalize_path(DATEI))
	elif ziel != "": var f := FileAccess.open(DATEI, FileAccess.WRITE); if f: f.store_string(JSON.stringify({code = ziel, ausweis = ausweis, zeit = int(Time.get_unix_time_from_system())})); f.close()

# ------------------------------------------------------------------ Gastgeber
## Kennt die Runde diesen Neuen schon? Nummer oder 0
func kenne(p: int, d: Dictionary) -> int:
	var z := pruefzahl(Paket.wort(d, "ausweis", 16)); if z == "": return 0
	for nr: int in net.players:
		if nr == net.ich or str(net.players[nr].get("pz", "")) != z: continue
		var alt: int = net._pid.get(nr, 0); if alt != 0 and alt != p and not d.has("wieder") and net._leitung.still(alt) < 1.5: return 0          # zweites Spiel auf demselben Rechner, der erste faehrt ja noch
		return nr
	return 0
## Er ist wieder da: alte Leitung weg, Platz gehoert wieder ihm
func zurueck(nr: int, p: int) -> void:
	var alt: int = net._pid.get(nr, 0); if alt != 0 and alt != p: net._nr.erase(alt); net._leitung.trenne(alt, true)
	_frist.erase(nr); _allein = 0; _fehlt(nr, false); _notiz("%d ist wieder da" % nr)
## Die Leitung zu einem Mitspieler ist abgerissen: Platz freihalten
func weg_mit(nr: int) -> void: _frist[nr] = _ms() + int(net.wieder_s * 1000.0); _fehlt(nr, true)
func _fehlt(nr: int, an: bool) -> void:
	if not net.players.has(nr) or bool(net.players[nr].get("fehlt", false)) == an: return
	net.players[nr].fehlt = an; if net.gastgeber: net.an_alle({t = "fehlt", nr = nr, an = an})
	net._melde("%s %s" % [net.players[nr].name, "hat kurz keine Verbindung." if an else "ist wieder da."], not an); if not an: net.wieder.emit(nr)
	zeige()
func zeige() -> void:
	for nr: int in net.players: var k: Variant = net.players[nr].knoten; if is_instance_valid(k): k.wartet(laeuft or _eigen_still or bool(net.players[nr].get("fehlt", false)))
## Wer uebernimmt am besten? Kurze, ruhige Leitung, durchlaessiger Router. Der erste wechselt nur, wenn ein anderer deutlich besser ist
func liste() -> Array:
	var l := []
	for p: int in net._nr:
		var nr: int = net._nr[p]; var s: Dictionary = net.players[nr]; if s.get("fehlt", false): continue
		var k: Variant = s.knoten; var pu: float = net._leitung.ping(p) + net._leitung.verlust(p) * 1500.0 + (clampf(k.w.schwank, 0.0, 200.0) * 2.0 if is_instance_valid(k) else 60.0) + float({streng = 500, zu = 5000}.get(s.get("router", ""), 0)); _punkte[nr] = lerpf(_punkte.get(nr, pu), pu, .3)
		var ip: String = net._leitung.adresse(p); l.append([nr, ip if Code.art(ip) in ["lan", "vpn"] or ip.begins_with("127.") else ""])
	var erster: int = erbe[0][0] if erbe.size() else 0; l.sort_custom(func(a: Array, b: Array) -> bool: return _punkte[a[0]] - (40.0 if a[0] == erster else 0.0) < _punkte[b[0]] - (40.0 if b[0] == erster else 0.0)); return l
func takt(dt: float) -> void:
	_t -= dt; if _t > 0.0 or laeuft: return
	_t = .2; if net.gastgeber: _wirt_takt()
	else: _gast_takt()
func _wirt_takt() -> void:
	var t := _ms(); for p: int in net._nr: _fehlt(net._nr[p], net._leitung.still(p) > STILL)
	for nr: int in _frist.keys(): if t > int(_frist[nr]) or not net.players.has(nr): _frist.erase(nr); if net.players.has(nr): net._weg(nr); net.an_alle({t = "weg", nr = nr})
	_erbe_t -= .2; if _erbe_t <= 0.0: _erbe_t = 3.0; var l := liste(); if l != erbe: erbe = l; net.an_alle(_erbe_text())
	# Alle auf einmal weg? Dann war es vielleicht meine Leitung, und die anderen fahren schon bei einem neuen Gastgeber
	var da: bool = net._nr.keys().any(func(p: int) -> bool: return net._leitung.still(p) < STILL); _hatte = _hatte or da
	if ziel != "" and net.treff_an: _zweiter_takt(t); return
	if da or _frist.is_empty() and net._nr.is_empty(): _allein = 0; return
	if _allein == 0: _allein = t; _such_t = t + (6000 if geerbt and not _hatte else 8000)
	if t >= _such_t: _such_t = t + 20000; los(false)
## Ein zweiter Gastgeber ist immer einer, der hier fehlt. Sind alle da, wird nicht gefragt
func _zweiter_takt(t: int) -> void:
	var f: int = net.players.values().filter(func(q: Dictionary) -> bool: return q.get("fehlt", false)).size()
	if f > _fehlten: _fragen = [t + 5000, t + 14000, t + 30000, t + 55000]
	elif f == 0 and _fehlten > 0: _fragen.clear()
	_fehlten = f; if _fragen.size() and t >= int(_fragen[0]) and not _fragt and _frag_n < 60: _frag_nach()
## Mein Internet war weg, oder ein anderer hat am Treffpunkt meinen Platz bekommen: bald nachsehen
func nachsehen() -> void: if net.online and net.gastgeber and not laeuft and (_hatte or geerbt): var t := _ms(); _fragen = [t + 600, t + 8000, t + 25000]
func _frag_nach() -> void:
	_fragt = true; var g := _g; var a: Array = await net.weg.zweiter(ausweis_wirt(net.weg._lauf)); _fragt = false; if _vorbei(g) or laeuft or not net.gastgeber: return
	if a[0]: _frag_n += 1; _fragen.pop_front()
	elif _fragen.size(): _fragen[0] = _ms() + 3000          # kein Dienst zu erreichen: die Frage zaehlt nicht
	if not (a[1] as Dictionary).is_empty(): zweiter(a[1])
## Was ein Gastgeber ueber sich sagt
func ausweis_wirt(l: String) -> Dictionary: return {nr = net.ich, amt = amt, n = net.players.values().filter(func(q: Dictionary) -> bool: return not q.get("fehlt", false)).size(), lauf = l}
static func bleibt(a: Dictionary, b: Dictionary) -> bool:
	for k: String in ["n", "amt"]: if a[k] != b[k]: return a[k] > b[k]
	return a.nr < b.nr if a.nr != b.nr else str(a.lauf) < str(b.lauf)
## Es gibt einen zweiten Gastgeber. x kommt von aussen
func zweiter(x: Dictionary) -> void:
	if laeuft or not net.online or not net.gastgeber: return
	var er := {nr = int(Paket.zahl(x, "nr", 1, net.MAX, 1)), amt = int(Paket.zahl(x, "amt", 0, 9999, 0)), n = int(Paket.zahl(x, "n", 1, net.MAX, 1)), lauf = Paket.wort(x, "lauf", 16)}; var ich := ausweis_wirt(net.weg._lauf); if er.lauf == "" or er.lauf == ich.lauf: return
	if bleibt(ich, er):
		_notiz("Zweiter Gastgeber %d (%d Leute), ich bleibe (%d)" % [er.nr, er.n, ich.n]); if net.weg.treff: net.weg.treff.nimm(); net.weg._aushang()
	else:
		_notiz("Zweiter Gastgeber %d (%d Leute), ich gehe hin (%d)" % [er.nr, er.n, ich.n]); amt = maxi(amt, er.amt); var d := _erbe_text(); d.t = "umzug"; d.l = []; d.bleibt = true; net.an_alle(d); los(false, HINUEBER)
func _erbe_text() -> Dictionary: return {t = "erbe", l = erbe, port = net._port, amt = amt}
## Gastgeber geht: sagt es allen, die Runde laeuft beim ersten Erben weiter. true = es uebernimmt jemand
func abschied() -> bool:
	if net._nr.is_empty(): return false
	erbe = liste(); if erbe.is_empty(): return false
	var d := _erbe_text(); d.t = "umzug"; net.an_alle(d); return true

# ------------------------------------------------------------------ Mitspieler
func _gast_takt() -> void:
	var s: float = net._leitung.still(1) if net._leitung else INF; var still := s > STILL; if still != _eigen_still: _eigen_still = still; zeige()
	if s > WEG: los()
func lies_erbe(d: Dictionary) -> void:
	var l := []; if d.get("l") is Array: for q: Variant in (d.l as Array).slice(0, 8): if q is Array and q.size() == 2 and (q[0] is float or q[0] is int) and q[1] is String and (q[1] == "" or (q[1] as String).is_valid_ip_address() and (Code.art(q[1]) in ["lan", "vpn"] or (q[1] as String).begins_with("127."))): l.append([int(q[0]), q[1]])
	erbe = l; _tor = int(Paket.zahl(d, "port", 1024, 65535, 24555)); amt = int(Paket.zahl(d, "amt", 0, 9999, amt))
## bleibt = er gibt nur ab, weil es einen zweiten Gastgeber gibt, und faehrt weiter mit
func umzug(d: Dictionary) -> void:
	lies_erbe(d); var mit: bool = d.get("bleibt") == true; _notiz("Der Gastgeber gibt ab" if mit else "Der Gastgeber geht"); var alt: int = net.wirt; net.weg.meide = net.weg._war_lauf; los(true, HINUEBER if mit else 0.0); if not mit and net.players.has(alt) and alt != net.ich: net._weg(alt)
func stopp() -> void:
	_g += 1; if laeuft and net.weg: net.weg.abbruch()
	laeuft = false; _allein = 0; _grenze = 0; _eigen_still = false; _fragen.clear(); _fragt = false
func _vorbei(g: int) -> bool: return g != _g or not net.online or not is_inside_tree()
func _rang() -> int:
	var i := 0
	for q: Array in erbe:
		if q[0] == net.ich: return i
		if net.players.has(q[0]): i += 1
	return -1
## Den Weg zurueck suchen, zur Not selbst uebernehmen. geplant = der Gastgeber hat sich verabschiedet. warte = s, bis der erste Erbe uebernimmt
func los(geplant := false, warte := -1.0) -> void:
	if laeuft or not net.online: return
	if warte < 0.0: warte = 0.0 if geplant else SUCHE
	var war_wirt: bool = net.gastgeber; var hin := war_wirt and warte == HINUEBER; laeuft = true; _fragen.clear(); if war_wirt: net.weg.meide = net.weg._lauf
	_alt_name = str(net.players[net.wirt].name) if net.players.has(net.wirt) and not war_wirt else ""; if net.weg.art != "": _art = net.weg.art
	_g += 1; var g := _g; _seit = _ms(); _eigen_still = false; _notiz("Suche beginnt%s" % (" (geplant)" if geplant else "")); if war_wirt and net.weg.treff: net.weg.treff.wirt = false          # am Treffpunkt nicht abmelden, der Code gilt weiter
	net._leitung_zu(hin); zeige()                                                                       # meine Leute sollen noch hoeren, wohin es geht
	if war_wirt: net._nr.clear(); net._pid.clear(); net._lan.schluss()                                  # sonst finde ich in der WLAN-Liste mich selbst
	elif not geplant: net._melde("Verbindung weg. Du bist gleich wieder drin.", false)
	var ende := int(net.wieder_s * 1000.0) if not war_wirt or hin else 7000; var n := 0
	while _ms() - _seit < ende:
		var rang := (0 if hin else -1) if war_wirt else _rang(); var ab := 1e9 if rang < 0 else rang * NAECHSTER + warte; var seit := (_ms() - _seit) * .001
		if geplant and warte == 0.0 and n == 0 and rang == 0: if await _uebernimm(g): return
		if _vorbei(g): return
		_grenze = _seit + int(ab * 1000.0) if ab > seit + 1.0 and ab < 1e8 else (_ms() + 4000 if rang >= 0 or war_wirt else 0)
		var p := await _suche(g); _grenze = 0; if _vorbei(g): if p: p.close()
		if _vorbei(g): return
		if p == null: _notiz("nicht gefunden (%s)" % ", ".join(net.weg.protokoll.map(func(q: Array) -> String: return "%d %s" % q)))
		if p: if await _melde_an(g, p): return
		if _vorbei(g): return
		n += 1; seit = (_ms() - _seit) * .001; rang = (0 if hin else -1) if war_wirt else _rang()
		if rang >= 0 and seit >= rang * NAECHSTER + warte - .3 and _meine_leitung_geht(): if await _uebernimm(g): return
		if _vorbei(g): return
		await get_tree().create_timer(minf(.4 * pow(1.5, n - 1), 2.5), true, false, true).timeout; if _vorbei(g): return
	if war_wirt and not hin: _notiz("Niemand gefunden, mache weiter auf"); if await _uebernimm(g, true): return
	if _vorbei(g): return
	laeuft = false; net.leave(); net._melde("Die Verbindung kam nicht wieder. Du fährst jetzt allein weiter.", false)
## Nur wer selbst Internet hat, darf uebernehmen. Und nur, wenn der Gastgeber auch ueber den Treffpunkt schweigt
func _meine_leitung_geht() -> bool: return ziel == "" or not net.treff_an or int(net.weg.mess.da) > 0 and net.weg._antwort_t == 0 or int(net.weg.mess.da) == 0 and _art in ["wlan", "vpn"]
func _process(_dt: float) -> void: if _grenze > 0 and _ms() > _grenze and net.weg._antwort_t == 0: _grenze = 0; net.weg.abbruch()
func _suche(g: int) -> ENetMultiplayerPeer:
	if ziel != "" and net.treff_an:
		var r: Dictionary = await net.weg.verbinde(ziel, true); if r.peer: _art = r.art; return r.peer
		if _vorbei(g): return null
	var l := []; if adresse.size(): l.append(adresse)
	for q: Array in erbe:
		if q[1] == "" or q[0] == net.ich: continue
		for k: int in 4: var z := [q[1], _tor + k * 10]; if z not in l: l.append(z)
	return await _direkt(g, l, 1.6)
## Ohne Treffpunkt (nur im selben Netz): bei allen bekannten Adressen gleichzeitig anfragen, der erste gewinnt
func _direkt(g: int, l: Array, sek: float) -> ENetMultiplayerPeer:
	var c: Array[ENetMultiplayerPeer] = []; for z: Array in l.slice(0, 16): var p := ENetMultiplayerPeer.new(); if p.create_client(z[0], z[1]) == OK: c.append(p)
	var bis := _ms() + int(sek * 1000.0); var e: ENetMultiplayerPeer = null
	while _ms() < bis and e == null and not _vorbei(g):
		for p in c:
			if p.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED: p.poll()
			if p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: e = p; break
		if e == null: await get_tree().process_frame
	for p in c: if p != e: p.close()
	return e
## Wieder anmelden. Der Gastgeber erkennt mich am Kennwort, Nummer und Stand bleiben
func _melde_an(g: int, p: ENetMultiplayerPeer) -> bool:
	net.gastgeber = false; net._antwort = {}; net._peer = p; net._verbinde_signale(); net._an(1, net.hallo({wieder = net.ich, stand = net.modus.meiner()})); var bis := _ms() + 5000
	while _ms() < bis and net._antwort.is_empty() and net._leitung and net._leitung.steht(): await get_tree().process_frame; if _vorbei(g): return false
	if net._antwort.get("t") == "willkommen": return true
	_notiz("Abgelehnt: " + str(net._antwort.get("grund", "keine Antwort"))); net._leitung_zu(); return false
## Die Runde hat mich wieder (kommt aus net._vom_gastgeber)
func neu(d: Dictionary) -> void:
	net._antwort = d; var alt_wirt: int = net.wirt; net.wirt = int(Paket.zahl(d, "wirt", 1, net.MAX, 1)); amt = int(Paket.zahl(d, "amt", 0, 9999, amt)); var nr := int(Paket.zahl(d, "nr", 1, net.MAX, 1)); var da := {}; if d.get("leute") is Array: for x: Variant in d.leute: if x is float or x is int: da[int(x)] = true
	if nr != net.ich:                                                                                 # mein Platz war schon weg: wie neu dazugekommen
		for i: int in net.players.keys(): if i != net.ich: net._weg(i, true)
		var ich: Dictionary = net.players[net.ich]; net.players.clear(); net.ich = nr; ich.nr = nr; net.players[nr] = ich; net.player_joined.emit(nr)
	for i: int in net.players.keys(): if i != nr and not da.has(i): net._weg(i)
	net._gast_werden(d); laeuft = false; _frist.clear(); geerbt = false; adresse = []; var ad: Array = net._leitung.ziel(); if ziel == "": adresse = ad
	_notiz("wieder drin nach %d ms, Gastgeber %d" % [_ms() - _seit, net.wirt]); zeige(); net.modus.wieder_da(d.get("modus"))
	net._melde("%s ist jetzt Gastgeber. Die Runde läuft weiter." % net.name_von(net.wirt) if net.wirt != alt_wirt and net.players.has(net.wirt) else "Du bist wieder dabei.", true); merke(true)
## Ich mache als Gastgeber weiter. wieder = ich war es schon
func _uebernimm(g: int, wieder := false) -> bool:
	_notiz("Uebernehme"); var r: Dictionary = await net.weg.oeffne(ziel, _tor if not wieder else net._port); if _vorbei(g): if r.peer: r.peer.close()
	if _vorbei(g) or r.peer == null: return false
	if not wieder and ziel != "" and net.treff_an and int(net.weg.mess.da) == 0 and not _art in ["wlan", "vpn"]: r.peer.close(); net.weg.treff.wirt = false; net.weg.schluss(); return false          # doch kein Internet
	laeuft = false; _allein = 0; _fehlten = 0; if not wieder: geerbt = true; _hatte = false; amt += 1
	for nr: int in net.players: if nr != net.ich: net.players[nr].fehlt = true; if not _frist.has(nr): _frist[nr] = _ms() + int(net.wieder_s * 1000.0)
	net._wirt_werden(r); zeige(); _notiz("Gastgeber nach %d ms" % (_ms() - _seit)); if not wieder: net.modus.erbe(); net.get_node("Rennen").erbe(); net._melde("%s ist weg. Du bist jetzt Gastgeber, die Runde läuft weiter." % _alt_name if _alt_name != "" else "Du bist jetzt Gastgeber. Die Runde läuft weiter.", true)
	return true
