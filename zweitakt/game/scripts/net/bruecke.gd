extends RefCounted
## BRUECKE: reicht Pakete zwischen zwei Anschluessen durch, in einem eigenen Faden (etwa 1 ms Verzug). Zwei Einsaetze:
##   1) Der Gastgeber sitzt hinter einem strengen Router: aussen = der eine Anschluss, der durchgekommen ist, innen = sein eigenes Spiel auf demselben Rechner.
##   2) Ein Mitspieler hilft aus: aussen = der neue Gast, innen = der Gastgeber. Gelesen oder veraendert wird nichts.
##   starte(aussen, innen, losung, ziel_innen, klopf_aussen, klopf_innen, streu_aussen, streu_innen) · stopp() · fertig() -> bool · steht = beide Seiten da
## STREUEN: Gibt ein Router jedem Ziel eine neue Nummer, macht die eine Seite viele Anschluesse auf und die andere probiert viele Nummern durch (streu_neu, streu_port). Treffer meist in 1 bis 4 s.
## Die Anklopf-Pakete (13 Byte) beginnen mit einer Nummer, die es im Spielprotokoll nie gibt. Das Spiel wirft sie ungelesen weg.
const MAGIE := [0x0f, 0xfe, 0x5a, 0x54]
const VOM_WIRT := 75
const VOM_GAST := 71
const STREU := 430.0                         ## Versuche je Sekunde beim Streuen
var steht := false
var hilft := false                            ## leitet fuer einen anderen Mitspieler weiter
var lebt := 0                                 ## ms: zuletzt ging etwas hindurch
var _a: PacketPeerUDP; var _b: PacketPeerUDP; var _losung: PackedByteArray; var _za := []; var _zb := []; var _ka := []; var _kb := []; var _th: Thread; var _aus := false; var _b_da := false; var _sa := {}; var _sb := {}

static func klopf(art: int, losung: PackedByteArray) -> PackedByteArray: return PackedByteArray(MAGIE) + PackedByteArray([art]) + losung
## 0 = etwas anderes, sonst VOM_WIRT oder VOM_GAST
static func ist_klopf(b: PackedByteArray, losung: PackedByteArray) -> int: return b[4] if b.size() == 13 and b[0] == 0x0f and b[1] == 0xfe and b[2] == 0x5a and b[3] == 0x54 and b.slice(5) == losung else 0
static func streu_neu(ip: String, port: int, muster := []) -> Dictionary: return {ip = ip, p = port, n = 0, rest = 0.0, z = muster}
## BEIDE Router streng: geht, wenn beide ihre Nummern vorhersehbar vergeben (stun.gd zaehler). Der Gast macht JE Anschluesse auf und schickt sie in RUNDEN Schueben an Nummern, die der Router des Gastgebers gleich vergeben wird,
## der Gastgeber geht die Nummern durch, die der Router des Gastes gleich vergibt. Schub r trifft in der Mitte, also darf auf beiden Seiten nebenher noch anderes laufen (JE/2 Nummern Luft).
const JE := 220
const RUNDEN := 4
const SCHNELL := 900.0                        ## Versuche je Sekunde dabei
static func ziel_port(m: Array, runde: int) -> int:
	if int(m[2]) == 0: return randi_range(int(m[0]), int(m[1]))
	return posmod((int(m[1]) if int(m[2]) > 0 else int(m[0])) + int(m[2]) * (JE * runde + JE / 2) - 1024, 64512) + 1024
## Naechste Nummer: erst rund um die bekannte (viele Router zaehlen einfach hoch), dann kreuz und quer, ohne eine doppelt zu nehmen
static func streu_port(s: Dictionary) -> int:
	var i: int = s.n; s.n += 1; var m: Array = s.z
	if m.size(): var g := int(m[1]) - int(m[0]) + 1; return int(m[0]) + (i * 7919) % g if int(m[2]) == 0 else posmod((int(m[1]) if int(m[2]) > 0 else int(m[0])) + int(m[2]) * (i % (JE * RUNDEN) + 1) - 1024, 64512) + 1024
	if i < 60: return clampi(int(s.p) + (i / 2 + 1) * (1 if i % 2 == 0 else -1), 1024, 65535)
	return 1024 + (i * 40503 + int(s.p)) % 64512
static func streue(u: PacketPeerUDP, s: Dictionary, dt: float, p: PackedByteArray) -> void:
	s.rest = minf(s.rest + dt * (SCHNELL if s.z.size() else STREU), 40.0)
	while s.rest >= 1.0: s.rest -= 1.0; if u.set_dest_address(s.ip, streu_port(s)) == OK: u.put_packet(p)
func starte(aussen: PacketPeerUDP, innen: PacketPeerUDP, losung: PackedByteArray, ziel_innen: Array, klopf_aussen := [], klopf_innen := [], streu_aussen := {}, streu_innen := {}) -> void:
	_sa = streu_aussen; _sb = streu_innen; _a = aussen; _b = innen; _losung = losung; _zb = ziel_innen; _ka = klopf_aussen; _kb = klopf_innen; _b_da = klopf_innen.is_empty(); _th = Thread.new(); _th.start(_faden, Thread.PRIORITY_HIGH)
## nach = so viele ms noch weiterleiten: Wer die Runde verlaesst, verabschiedet sich auch bei denen, die ueber diese Bruecke kommen
var _bis := 0
func stopp(nach := 0) -> void:
	if nach > 0: _bis = Time.get_ticks_msec() + nach
	else: _aus = true
func fertig() -> bool:
	if _th == null: return true
	if _th.is_alive(): return false
	_th.wait_to_finish(); _th = null; return true
func warte_ende() -> void: _aus = true; if _th: _th.wait_to_finish(); _th = null
static func _zu(u: PacketPeerUDP, z: Array, p: PackedByteArray) -> void: if z.size() >= 2 and u.set_dest_address(str(z[0]), int(z[1])) == OK: u.put_packet(p)
func _faden() -> void:
	var kw := klopf(VOM_WIRT, _losung); var kg := klopf(VOM_GAST, _losung); var anf := Time.get_ticks_msec(); var naechst := 0; lebt = anf; var a_ziel := []; var b_ziel := []; var alt := anf; var zb_t := 0
	while not _aus:
		var t := Time.get_ticks_msec(); var n := 0
		if t > alt and t - anf < 9000 and not steht:
			if _sa.size() and _za.is_empty(): streue(_a, _sa, (t - alt) * .001, kw); a_ziel = []
			if _sb.size() and _zb.is_empty(): streue(_b, _sb, (t - alt) * .001, kg); b_ziel = []
		alt = t
		if t >= naechst and t - anf < 9000 and not steht:
			naechst = t + 70; for z: Array in _ka: _zu(_a, z, kw)
			for z: Array in _kb: _zu(_b, z, kg)
			a_ziel = []; b_ziel = []
		while _a.get_available_packet_count() > 0 and n < 400:
			n += 1; var p := _a.get_packet(); var von := [_a.get_packet_ip(), _a.get_packet_port()]
			if p.size() == 13 and p[0] == 0x0f and p[1] == 0xfe:
				if ist_klopf(p, _losung) == VOM_GAST: _zu(_a, von, kw); a_ziel = []; if _za.is_empty(): _za = von
				continue
			if p.size() < 2: continue
			if von != _za: _za = von; a_ziel = []                                                        # der Gast kommt ueber eine andere Adresse als beim Anklopfen
			if not _b_da and _zb.is_empty(): continue
			if b_ziel != _zb: b_ziel = _zb; _b.set_dest_address(str(_zb[0]), int(_zb[1]))
			_b.put_packet(p); lebt = t
		while _b.get_available_packet_count() > 0 and n < 800:
			n += 1; var p := _b.get_packet(); var von := [_b.get_packet_ip(), _b.get_packet_port()]
			if ist_klopf(p, _losung) == VOM_WIRT:                                                              # der Gastgeber antwortet, vielleicht ueber mehrere Anschluesse: beim ersten bleiben, solange er lebt
				_b_da = true; if _zb == von: zb_t = t
				elif _zb.is_empty() or not steht and t - zb_t > 250: _zb = von; zb_t = t; _zu(_b, von, kg); b_ziel = []
				continue
			if p.size() == 13 and p[0] == 0x0f or _za.is_empty(): continue
			if a_ziel != _za: a_ziel = _za; _a.set_dest_address(str(_za[0]), int(_za[1]))
			_a.put_packet(p); lebt = t; steht = true
		if t - lebt > 20000 or _bis > 0 and t > _bis: break
		if n == 0: OS.delay_usec(900)
	_a.close(); _b.close()
