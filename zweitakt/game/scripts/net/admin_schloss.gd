extends RefCounted
## SCHLOSS FUER DEN ADMIN (net/admin.gd, dev/admin_schluessel.gd). Der Code steht nirgends, auch nicht im Protokoll.
## data/admin.json = {pub: oeffentlicher RSA-Schluessel (PEM), salz, runden, iv, geheim: privater Schluessel (PEM), AES-256-CBC, probe: Pruefsumme}. Aus dem Code werden in vielen Runden HMAC-SHA256 zwei Schluessel: einer zum Entschluesseln, einer fuer die Probe.
##   erzeuge(code) -> Inhalt fuer data/admin.json · lies(pfad) -> geprueft oder {} · oeffne(daten, code) -> {k, key} oder {} · oeffne_k(daten, k) dasselbe mit dem gemerkten Schluessel
##   text(aufgabe, runde, nr) -> das wird unterschrieben · unterschrift(key, ...) -> base64 · echt(pub, ..., s) -> bool · merke(pfad, daten, k) / gemerkt(pfad, daten) -> k
const RUNDEN := 120000
static func sauber(code: String) -> String:
	var o := ""; for c in code.to_upper().left(200): if c >= "A" and c <= "Z" or c >= "0" and c <= "9": o += c
	return o
static func _ableiten(code: String, salz: PackedByteArray, runden: int) -> PackedByteArray:
	var c := Crypto.new(); var key := sauber(code).to_utf8_buffer(); var u := c.hmac_digest(HashingContext.HASH_SHA256, key, salz); for i in runden: u = c.hmac_digest(HashingContext.HASH_SHA256, key, u)
	var k := c.hmac_digest(HashingContext.HASH_SHA256, u, "schluessel".to_utf8_buffer()); k.append_array(c.hmac_digest(HashingContext.HASH_SHA256, u, "probe".to_utf8_buffer())); return k
static func _probe(k: PackedByteArray, iv: PackedByteArray, geheim: PackedByteArray) -> String: var x := iv.duplicate(); x.append_array(geheim); return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, k.slice(32), x).hex_encode()
static func erzeuge(code: String, runden := RUNDEN) -> Dictionary:
	if sauber(code).length() < 12: return {}
	var c := Crypto.new(); var key := c.generate_rsa(2048); var salz := c.generate_random_bytes(16); var iv := c.generate_random_bytes(16); var k := _ableiten(code, salz, runden); var klar := key.save_to_string(false).to_utf8_buffer(); var n := 16 - klar.size() % 16; for i in n: klar.append(n)
	var a := AESContext.new(); a.start(AESContext.MODE_CBC_ENCRYPT, k.slice(0, 32), iv); var zu := a.update(klar); a.finish()
	return {pub = key.save_to_string(true), salz = Marshalls.raw_to_base64(salz), runden = runden, iv = Marshalls.raw_to_base64(iv), geheim = Marshalls.raw_to_base64(zu), probe = _probe(k, iv, zu)}
static func lies(pfad: String) -> Dictionary:
	if not FileAccess.file_exists(pfad): return {}
	var j: Variant = JSON.parse_string(FileAccess.get_file_as_string(pfad)); if not j is Dictionary: return {}
	for f: String in ["pub", "salz", "iv", "geheim", "probe"]: if not j.get(f) is String: return {}
	var pub := CryptoKey.new(); if not str(j.pub).begins_with("-----BEGIN PUBLIC KEY") or pub.load_from_string(j.pub, true) != OK: return {}
	var d := {pub = pub, marke = str(j.pub).sha256_text(), salz = Marshalls.base64_to_raw(j.salz), iv = Marshalls.base64_to_raw(j.iv), geheim = Marshalls.base64_to_raw(j.geheim), probe = j.probe, runden = clampi(int(j.get("runden", 0)), 1, 5000000)}
	return d if d.iv.size() == 16 and d.geheim.size() > 0 and d.geheim.size() % 16 == 0 else {}
static func oeffne(d: Dictionary, code: String) -> Dictionary: return oeffne_k(d, _ableiten(code, d.salz, d.runden)) if not d.is_empty() and sauber(code) != "" else {}
static func oeffne_k(d: Dictionary, k: PackedByteArray) -> Dictionary:
	if d.is_empty() or k.size() != 64 or _probe(k, d.iv, d.geheim) != d.probe: return {}
	var a := AESContext.new(); a.start(AESContext.MODE_CBC_DECRYPT, k.slice(0, 32), d.iv); var klar := a.update(d.geheim); a.finish(); var n := klar[-1]; if n < 1 or n > 16: return {}
	var key := CryptoKey.new(); return {k = k, key = key} if key.load_from_string(klar.slice(0, klar.size() - n).get_string_from_utf8(), false) == OK else {}
static func text(aufgabe: String, runde: String, nr: int) -> PackedByteArray: return ("ZWEITAKT ADMIN 1|%s|%s|%d" % [aufgabe, runde, nr]).sha256_buffer()
static func unterschrift(key: CryptoKey, aufgabe: String, runde: String, nr: int) -> String: return Marshalls.raw_to_base64(Crypto.new().sign(HashingContext.HASH_SHA256, text(aufgabe, runde, nr), key))
static func echt(d: Dictionary, aufgabe: String, runde: String, nr: int, s: String) -> bool:
	if d.is_empty() or s.length() != 344 or not _b64(s): return false
	var b := Marshalls.base64_to_raw(s); return b.size() == 256 and Crypto.new().verify(HashingContext.HASH_SHA256, text(aufgabe, runde, nr), b, d.pub)
static func _b64(s: String) -> bool:
	for c in s: if not (c >= "A" and c <= "Z" or c >= "a" and c <= "z" or c >= "0" and c <= "9" or c in "+/="): return false
	return true
## Auf dem PC des Admins: nicht der Code, sondern der Schluessel daraus, verschlossen mit der Kennung dieses Rechners. Kopiert auf einen anderen PC hilft die Datei nichts
static func _pass() -> String: return "zweitakt|" + OS.get_unique_id()
static func merke(pfad: String, d: Dictionary, k: PackedByteArray) -> void:
	var f := FileAccess.open_encrypted_with_pass(pfad, FileAccess.WRITE, _pass()); if f: f.store_string(JSON.stringify({marke = d.marke, k = Marshalls.raw_to_base64(k)})); f.close()
static func gemerkt(pfad: String, d: Dictionary) -> PackedByteArray:
	if d.is_empty() or not FileAccess.file_exists(pfad): return PackedByteArray()
	var f := FileAccess.open_encrypted_with_pass(pfad, FileAccess.READ, _pass()); if f == null: return PackedByteArray()
	var j: Variant = JSON.parse_string(f.get_as_text()); f.close(); return Marshalls.base64_to_raw(j.k) if j is Dictionary and j.get("marke") == d.marke and j.get("k") is String else PackedByteArray()
