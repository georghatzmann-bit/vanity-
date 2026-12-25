extends RefCounted
## EIGENE ADRESSE im Internet erfahren (STUN, RFC 8489): eine winzige Frage an oeffentliche Server, die Antwort nennt Adresse und Port, wie sie von aussen aussehen.
##   await messen(udp, sek) -> {v4 = [ip, port] | [], v6 = [ip, port] | [], router = "gleich" | "streng" | "", da = Antworten}
## Gefragt wird vom selben Anschluss, den danach das Spiel benutzt. Zwei Server sehen denselben Port = normaler Router ("gleich"), verschiedene = strenger Router, der jedem Ziel einen neuen gibt.
##   await zaehler(sek) -> [von, bis, schritt] | []: nach welchem Muster vergibt ein strenger Router seine Nummern? schritt != 0 = er zaehlt hoch oder runter (bis bzw. von = die letzte), 0 = kreuz und quer in einem kleinen Bereich, [] = nicht vorherzusagen
##   ziele(sek) loest die Namen auf und merkt sie sich · frage() -> Paket zum Offenhalten
const Vermittler := preload("res://scripts/net/vermittler.gd")
static var _ziel := {}                        ## "name:port" -> {v4 = "", v6 = "", port, t}
static var _offen := {}                       ## "name:port" -> [Auftrag v4, Auftrag v6]

static func frage(id := PackedByteArray()) -> PackedByteArray:
	if id.size() != 12: id = PackedByteArray(); for i in 12: id.append(randi() & 255)
	return PackedByteArray([0, 1, 0, 0, 0x21, 0x12, 0xa4, 0x42]) + id
## [] oder [ip, port, Kennung]
static func lies(b: PackedByteArray) -> Array:
	if b.size() < 20 or b[0] != 1 or b[1] != 1 or b[4] != 0x21 or b[5] != 0x12 or b[6] != 0xa4 or b[7] != 0x42: return []
	var i := 20; var ende := mini(b.size(), 20 + (b[2] << 8 | b[3])); var id := b.slice(8, 20)
	while i + 4 <= ende:
		var art := b[i] << 8 | b[i + 1]; var n := b[i + 2] << 8 | b[i + 3]; var a := i + 4; if a + n > ende: break
		if art in [0x20, 0x01] and n >= 8:
			var x := art == 0x20; var port := (b[a + 2] << 8 | b[a + 3]) ^ (0x2112 if x else 0); var maske := b.slice(4, 20)
			var t := PackedStringArray()
			if b[a + 1] == 1:
				for j in 4: t.append(str(b[a + 4 + j] ^ (maske[j] if x else 0)))
				return [".".join(t), port, id]
			if b[a + 1] == 2 and n >= 20:
				for j in 8: t.append("%x" % ((b[a + 4 + j * 2] ^ (maske[j * 2] if x else 0)) << 8 | (b[a + 5 + j * 2] ^ (maske[j * 2 + 1] if x else 0))))
				return [":".join(t), port, id]
		i = a + (n + 3) / 4 * 4
	return []
## Namen im Hintergrund aufloesen; bekannte gelten eine Stunde
static func _namen() -> void:
	for s: String in Vermittler.dienste().stun:
		var z: Dictionary = _ziel.get(s, {}); if not z.is_empty() and Time.get_ticks_msec() - int(z.t) < 3600000: continue
		var p := s.rfind(":"); var nm := s.left(p).trim_prefix("[").trim_suffix("]"); var port := int(s.substr(p + 1)); if port < 1 or port > 65535: continue
		if nm.is_valid_ip_address(): _ziel[s] = {v4 = "" if ":" in nm else nm, v6 = nm if ":" in nm else "", port = port, t = Time.get_ticks_msec()}; continue
		if not _offen.has(s): _offen[s] = [IP.resolve_hostname_queue_item(nm, IP.TYPE_IPV4), IP.resolve_hostname_queue_item(nm, IP.TYPE_IPV6)]
		var fertig := true; var d := {v4 = "", v6 = "", port = port, t = Time.get_ticks_msec()}
		for i in 2:
			var q: int = _offen[s][i]; if q == IP.RESOLVER_INVALID_ID: continue
			var st := IP.get_resolve_item_status(q); if st == IP.RESOLVER_STATUS_WAITING: fertig = false
			elif st == IP.RESOLVER_STATUS_DONE: d["v6" if i else "v4"] = IP.get_resolve_item_address(q)
		if d.v4 != "" or d.v6 != "" or fertig: _ziel[s] = d
		if fertig: for q: int in _offen[s]: if q != IP.RESOLVER_INVALID_ID: IP.erase_resolve_item(q)
		if fertig: _offen.erase(s); if d.v4 == "" and d.v6 == "": _ziel.erase(s)
## Vor dem Beenden: offene Fragen zurueckziehen. Godots Namensaufloeser arbeitet sonst nach dem Abbau weiter und reisst das Spiel mit einem Absturz weg (verbunden, aber dahinter kein Internet)
static func schluss() -> void:
	_offen.clear(); for q in IP.RESOLVER_MAX_QUERIES: IP.erase_resolve_item(q)          # alle Plaetze, auch die von WebSocketPeer und HTTPRequest
## Hat dieser Rechner IPv6 ins Internet? (sonst gar nicht erst dorthin senden)
static var _kann6 := [false, -99999]
static func kann6() -> bool:
	if Time.get_ticks_msec() - int(_kann6[1]) > 4000: _kann6 = [Array(IP.get_local_addresses()).any(func(a: String) -> bool: return ":" in a and a.get_slice(":", 0).length() == 4 and a[0] in ["2", "3"]), Time.get_ticks_msec()]
	return _kann6[0]
static func ziele() -> Array:
	_namen(); var l := []; var sechs := kann6()
	for z: Dictionary in _ziel.values():
		for a: String in [z.v4, z.v6]: if a != "" and (sechs or not ":" in a): l.append([a, z.port])
	return l
static func messen(udp: PacketPeerUDP, sek := .8) -> Dictionary:
	var e := {v4 = [], v6 = [], router = "", da = 0}; var baum := Engine.get_main_loop() as SceneTree; var id := PackedByteArray(); for i in 12: id.append(randi() & 255)
	var anf := Time.get_ticks_msec(); var gefragt := {}; var sah := {}; var genug := 0
	while true:
		var t := Time.get_ticks_msec() - anf; if t > sek * 1000.0: break
		for z: Array in ziele():
			var s := "%s:%d" % z; var q: Array = gefragt.get(s, [0, -999]); if q[0] >= 3 or t - q[1] < 160 + 120 * q[0] or sah.has(s): continue
			gefragt[s] = [q[0] + 1, t]; if udp.set_dest_address(z[0], z[1]) == OK: udp.put_packet(frage(id))
		while udp.get_available_packet_count() > 0:
			var b := udp.get_packet(); var r := lies(b); if r.is_empty() or r[2] != id: continue
			var von := "%s:%d" % [udp.get_packet_ip(), udp.get_packet_port()]; if sah.has(von): continue
			sah[von] = 1; e.da += 1; var f := "v6" if ":" in str(r[0]) else "v4"
			if (e[f] as Array).is_empty(): e[f] = [r[0], r[1]]
			elif f == "v4": e.router = "gleich" if e.v4 == [r[0], r[1]] and e.router != "streng" else "streng"
		if e.router != "": genug = t if genug == 0 else genug; if e.v6.size() or t - genug > 120: break
		await baum.process_frame
	return e
static func zaehler(sek := .5) -> Array:
	var baum := Engine.get_main_loop() as SceneTree; var l := []; var reihe := []; var sah := {}; var z4 := ziele().filter(func(z: Array) -> bool: return not ":" in str(z[0]))
	for i in 3: var u := PacketPeerUDP.new(); if u.bind(0, "0.0.0.0", 65536) == OK: l.append(u)
	var anf := Time.get_ticks_msec(); var nochmal := 0
	while Time.get_ticks_msec() - anf < sek * 1000.0 and sah.size() < l.size() * z4.size():
		if Time.get_ticks_msec() - anf >= nochmal:
			nochmal += 170
			for i in l.size():
				for z: Array in z4:
					var s := "%d|%s:%d" % [i, z[0], z[1]]; if sah.has(s) or l[i].set_dest_address(z[0], z[1]) != OK: continue
					l[i].put_packet(frage()); if not s in reihe: reihe.append(s)
		await baum.process_frame
		for i in l.size():
			while l[i].get_available_packet_count() > 0:
				var r := lies(l[i].get_packet()); if r.size(): sah["%d|%s:%d" % [i, l[i].get_packet_ip(), l[i].get_packet_port()]] = int(r[1])
	for u: PacketPeerUDP in l: u.close()
	return muster(reihe.filter(func(s: String) -> bool: return sah.has(s)).map(func(s: String) -> int: return sah[s]))
static func muster(p: Array) -> Array:
	if p.size() < 4: return []
	var d := []; for i in p.size() - 1: d.append(int(p[i + 1]) - int(p[i]))
	for v: int in [1, -1]:
		if not d.all(func(x: int) -> bool: return x * v > 0 and x * v <= 40): continue
		var s: int = absi(d[0])
		for x: int in d:
			var a := absi(x); while a != 0: var c := s % a; s = a; a = c
		return [int(p.min()), int(p.max()), s * v]
	var luft := (int(p.max()) - int(p.min())) / (p.size() - 1) + 1; return [maxi(1024, int(p.min()) - luft), mini(65535, int(p.max()) + luft), 0] if p.max() - p.min() < 4096 and p.size() >= 5 else []
static func pruefe_muster(x: Variant) -> Array:
	if not x is Array or x.size() != 3 or x.any(func(q: Variant) -> bool: return not (q is float or q is int) or is_nan(float(q)) or absf(float(q)) > 65535.0): return []
	var a := int(x[0]); var b := int(x[1]); var s := int(x[2]); return [a, b, s] if a >= 1 and b >= a and absi(s) <= 40 and (s != 0 or b - a < 8192) else []
