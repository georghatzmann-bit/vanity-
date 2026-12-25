extends Node
## SPIELE IM HEIMNETZ finden: kleine UDP-Frage an alle, der Gastgeber antwortet. Ports 24556-24559 (mehrere Spiele auf einem Rechner).
##   anbieten(info: Callable) · suche(an) · spiele() -> [{name, ip, port, code, n, max, modus, runde, regeln, netz, passt, t = zuletzt gehoert}] · schluss()
const Code := preload("res://scripts/net/code.gd")
const Paket := preload("res://scripts/net/paket.gd")
const VON := 24556
const BIS := 24559
const FRAGE := "ZWEITAKT?"
var _s: PacketPeerUDP; var _c: PacketPeerUDP; var _info: Callable; var _da := {}; var _t := 0.0; var _rate := 0; var _rt := 0.0; var _an := 0.0; var _kenn := "%08x" % (randi() & 0xffffffff)
func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
func anbieten(info: Callable) -> bool:
	schluss(); _info = info
	for p in range(VON, BIS + 1): var u := PacketPeerUDP.new(); if u.bind(p, "0.0.0.0", 65536) == OK: _s = u; return true
	return false
func suche(an: bool) -> void:
	if an: _an = 6.0
	if an and _c == null:
		_c = PacketPeerUDP.new(); _c.set_broadcast_enabled(true); _da.clear(); _t = 0.0
		if _c.bind(0, "0.0.0.0", 65536) != OK: _c = null
	elif not an and _c: _c.close(); _c = null
func frisch() -> void: suche(true); _t = 0.0          ## sofort noch einmal fragen
func spiele() -> Array: suche(true); var l := _da.values().map(func(x: Dictionary) -> Dictionary: return x.d); l.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.name) < str(b.name)); return l
func schluss() -> void:
	if _s: _s.close(); _s = null
func _exit_tree() -> void: schluss(); suche(false)
func _process(dt: float) -> void:
	_rt += dt; if _rt > 1.0: _rt = 0.0; _rate = 0
	if _s:
		var n := 0
		while _s.get_available_packet_count() > 0 and n < 40:
			n += 1; var b := _s.get_packet(); if b.size() != FRAGE.length() + 1 or b.slice(0, FRAGE.length()) != FRAGE.to_ascii_buffer() or _rate > 25: continue
			_rate += 1; var ip := _s.get_packet_ip(); var po := _s.get_packet_port(); if ip == "" or po <= 0: continue
			_s.set_dest_address(ip, po); var d: Dictionary = _info.call(); d.t = "spiel"; d.v = Paket.PROTO; d.kennung = _kenn; _s.put_packet(Paket.text(d))
	if _c:
		_an -= dt; if _an <= 0.0: suche(false); return
		_t -= dt
		if _t <= 0.0:
			_t = 1.4; var f := FRAGE.to_ascii_buffer(); f.append(Paket.PROTO); var ziele := {"255.255.255.255": 1, "127.0.0.1": 1}
			for a in IP.get_local_addresses(): if Code.art(a) in ["lan", "vpn"]: ziele[a.get_slice(".", 0) + "." + a.get_slice(".", 1) + "." + a.get_slice(".", 2) + ".255"] = 1
			for z: String in ziele:
				for p in range(VON, BIS + 1): if _c.set_dest_address(z, p) == OK: _c.put_packet(f)
		var n := 0
		while _c.get_available_packet_count() > 0 and n < 60:
			n += 1; var b := _c.get_packet(); var ip := _c.get_packet_ip(); var d := Paket.lies_text(b); if d.get("t") != "spiel" or _da.size() > 40: continue
			var po := int(Paket.zahl(d, "port", 0, 65535, 0)); if po < 1 or Code.ip_zahl(ip) < 0: continue
			var k := Paket.wort(d, "kennung", 12); if k == "": k = "%s:%d" % [ip, po]
			if _da.has(k) and Code.art(ip) == "selbst": _da[k].t = Time.get_ticks_msec(); _da[k].d.t = _da[k].t; continue                      # dasselbe Spiel nicht zweimal zeigen
			_da[k] = {t = Time.get_ticks_msec(), d = {t = Time.get_ticks_msec(), name = Paket.name_(d.get("name")), ip = ip, port = po, code = Code.mache(ip, po), n = int(Paket.zahl(d, "n", 1, 16, 1)), max = int(Paket.zahl(d, "max", 1, 16, 8)), modus = Paket.wort(d, "modus", 20), runde = Paket.wort(d, "runde", 24), regeln = Paket.wort(d, "regeln", 20), netz = Paket.wort(d, "netz", 14), passt = int(Paket.zahl(d, "v", 0, 9999, 0)) == Paket.PROTO}}
		for k: String in _da.keys(): if Time.get_ticks_msec() - int(_da[k].t) > 5000: _da.erase(k)
