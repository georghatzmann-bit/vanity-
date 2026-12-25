extends RefCounted
## BEITRITTSCODE. Der KURZE CODE hat 6 Zeichen ("K7Q-M3X"), wird beim Aufmachen gewuerfelt und ist nur der Name des Treffpunkts (weg.gd, vermittler.gd). Er verraet keine Adresse.
##   neu() -> "K7QM3X" · zeige("K7QM3X") -> "K7Q-M3X" · lies(text) -> {ok, treff, ip, port, grund}    treff = kurzer Code oder "" (dann ip und port)
## Daneben gehen weiter: der alte Code aus Adresse und Port mit 8 (Standard-Port) oder 11 Zeichen, z. B. "K7QM-3XZP" (mache(ip, port)), und reine Adressen "1.2.3.4" und "1.2.3.4:24555".
## Die Adresse ist nur verwuerfelt, damit man sie nicht auf den ersten Blick liest. Das ist KEINE Verschluesselung: Wer den Code hat, kennt die Adresse.
const ABC := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"          ## ohne 0, 1, I, O
const PORT := 24555
const K := [0x5a3d, 0x91c7, 0x2be5, 0xd06b]

const KURZ := 6
## Zwei Buchstaben, die auf keinem Nummernschild stehen duerfen, stehen auch in keinem Code
const LIEBER_NICHT := ["SS", "SA", "HJ", "KZ", "NS", "AH", "88", "SEX", "FUCK", "FCK", "HEH"]
static func neu() -> String:
	while true:
		var b := Crypto.new().generate_random_bytes(KURZ); var s := ""; for x in b: s += ABC[x & 31]
		if not LIEBER_NICHT.any(func(q: String) -> bool: return s.contains(q)): return s
	return ""
static func zeige(c: String) -> String: return "%s-%s" % [c.left(3), c.substr(3)] if c.length() == KURZ else c

static func _wuerfel(v: int, hin: bool) -> int:
	var l := (v >> 16) & 0xffff; var r := v & 0xffff
	for i in 4:
		var k: int = K[i if hin else 3 - i]
		if hin: var t := l ^ (((r * k) ^ (r >> 3) ^ k) & 0xffff); l = r; r = t
		else: var t := r ^ (((l * k) ^ (l >> 3) ^ k) & 0xffff); r = l; l = t
	return (l << 16) | r
static func ip_zahl(ip: String) -> int:                             ## -1 = keine gueltige IPv4-Adresse
	var t := ip.strip_edges().split("."); if t.size() != 4: return -1
	var v := 0
	for x in t:
		if x.length() < 1 or x.length() > 3 or not x.is_valid_int() or x.begins_with("+") or x.begins_with("-") or int(x) > 255: return -1
		v = (v << 8) | int(x)
	return v
static func ip_text(v: int) -> String: return "%d.%d.%d.%d" % [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255]
static func _brauchbar(v: int) -> bool: var a := (v >> 24) & 255; return a > 0 and a < 224
## "lan" | "vpn" (Hamachi 25.x, Radmin 26.x) | "cgnat" | "selbst" | "netz"
static func art(ip: String) -> String:
	var v := ip_zahl(ip); if v < 0: return ""
	var a := (v >> 24) & 255; var b := (v >> 16) & 255
	if a == 127: return "selbst"
	if a == 25 or a == 26: return "vpn"
	if a == 100 and b >= 64 and b < 128: return "cgnat"
	if a == 10 or a == 192 and b == 168 or a == 172 and b >= 16 and b < 32: return "lan"
	return "netz" if _brauchbar(v) and not (a == 169 and b == 254) else ""
static func mache(ip: String, port := PORT) -> String:
	var v := ip_zahl(ip); if v < 0 or port < 1 or port > 65535: return ""
	var w := _wuerfel(v, true); var zahl: int; var n: int
	if port == PORT: zahl = w * 128 + w % 127; n = 8
	else: var g := (1 << 48) | (w << 16) | (port ^ (w & 0xffff)); zahl = g * 64 + g % 61; n = 11
	var s := ""; for i in n: s = ABC[zahl & 31] + s; zahl >>= 5
	return "%s-%s" % [s.left(4), s.substr(4, 4)] + ("-" + s.right(3) if n == 11 else "")
static func lies(text: String) -> Dictionary:
	var t := text.strip_edges().to_upper(); if t == "": return _nein("Gib erst einen Code ein.")
	if t == "LOCALHOST": t = "127.0.0.1"
	if t.length() > 40: return _nein("Das ist zu lang für einen Code.")
	if "." in t:
		var q := t.split(":"); var v := ip_zahl(q[0]); var port := PORT
		if q.size() > 2 or v < 0 or not _brauchbar(v): return _nein("Diese Adresse stimmt nicht. So sieht sie aus: 192.168.178.20")
		if q.size() == 2: port = int(q[1]) if q[1].is_valid_int() else 0
		if port < 1 or port > 65535: return _nein("Der Port hinter dem Doppelpunkt stimmt nicht.")
		return {ok = true, treff = "", ip = ip_text(v), port = port, grund = ""}
	t = t.replace("-", "").replace(" ", "").replace("_", "").replace("–", "")
	for c in t: if not ABC.contains(c): return _nein("Das Zeichen „%s“ kommt in keinem Code vor." % c)
	if t.length() == KURZ: return {ok = true, treff = t, ip = "", port = 0, grund = ""}
	if t.length() != 8 and t.length() != 11: return _nein("Ein Code hat 6 Zeichen. Deiner hat %d." % t.length())
	var zahl := 0; for c in t: zahl = (zahl << 5) | ABC.find(c)
	var w: int; var port2 := PORT
	if t.length() == 8:
		w = zahl >> 7; if (zahl & 127) != w % 127 or w > 0xffffffff: return _nein("Tippfehler? Der Code stimmt so nicht.")
	else:
		var g := zahl >> 6; if (zahl & 63) != g % 61 or (g >> 48) != 1: return _nein("Tippfehler? Der Code stimmt so nicht.")
		w = (g >> 16) & 0xffffffff; port2 = (g & 0xffff) ^ (w & 0xffff)
	var ipz := _wuerfel(w, false); if not _brauchbar(ipz) or port2 < 1: return _nein("Tippfehler? Der Code stimmt so nicht.")
	return {ok = true, treff = "", ip = ip_text(ipz), port = port2, grund = ""}
static func _nein(g: String) -> Dictionary: return {ok = false, treff = "", ip = "", port = 0, grund = g}
