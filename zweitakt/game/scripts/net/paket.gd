extends RefCounted
## PAKETE und ihre PRUEFUNG. Alles, was aus dem Netz kommt, geht hier durch: falsche Laenge, falscher Typ oder unmoegliche Werte = weg damit.
##   packe(st, extra, zeit_ms) -> 68 Byte (zeit = Physik-Uhr des Absenders, net.gd) · entpacke(b) -> {} oder {id, zeit, st-Felder ...} · fuelle(st, a, b, x) mischt zwei Pakete in einen BikeState
##   extra.com = Schwerpunkt des Mopeds (bike.com), damit das Tempo zum Ort passt
##   mit_alten(b, [{vor ms, pos, rot, velocity}]) haengt 1 bis 2 aeltere Stuetzpunkte an (je 19 Byte, gegen Verlust); entpacke liefert sie als alt · gross(n) = gueltige Paketgroesse? · ohne_alte(b)
##   text(d) -> Bytes · lies_text(b) -> {} oder Dictionary · name_(t) · satz(t) · cfg(d) -> gueltige Moped-Konfiguration (unbekannte Teile = Serie)
const PROTO := 14                                 ## hochzaehlen, sobald sich hier etwas aendert (4 = Regeln der Runde, 5 = gemeinsame Streifenwagen, 6 = Stuetzpunkte, Wiederkommen, Gastgeberwechsel, 7 = zu Fuss, neuer Weg zueinander, 8 = zusammen in der Werkstatt, 9 = McDonald's von innen, sitzen und essen, 10 = die Freunde: life/freunde_netz.gd, 11 = Admin und Show: net/admin.gd, 12 = 73 neue Teile im Katalog, 13 = Mitfahren, Drag Race, Nachsuche der Polizei, Yamaha und Rocks, 14 = Fantic und Rieju, Live-Event und neue Admin-Befehle)
const T_TEXT := 1
const T_ZUSTAND := 2
const T_LEBT := 3                                ## "bin noch da" (2 Byte), bleibt in leitung.gd
const T_STIMME := 4                              ## Sprechen (stimme_faden.gd), bleibt in leitung.gd
const LANG := 68
const ALT := 19                                  ## Byte je aelterem Stuetzpunkt
const MAX_ALT := 2
const MAX_TEXT := 4096
const TRICKS := ["", "superman", "nohander", "tabletop"]
const BODEN := ["asphalt", "cobble", "concrete", "grass", "gravel", "dirt", "forest", "metal"]
const WART := ["", "gas", "kupplung"]
## Schalter in dieser Reihenfolge, je ein Bit
const BITS := ["engine_on", "limiter", "airborne", "wheelie", "stoppie", "crashed", "headlight", "brake_light", "horn", "contact_f", "contact_r", "automatik"]
const EXTRA := ["hocke", "schild_weg", "spiegel_weg", "blinker_weg"]          ## Bits 12..15 (hocke = Fahrer geht vor dem Springen in die Knie, kommt aus st.hocke. Alte Fassungen uebergehen das Bit)

static func _u(x: float, m := 1.0) -> int: return clampi(roundi(x / m * 255.0), 0, 255) if is_finite(x) else 0
static func _s8(x: float, m: float) -> int: return clampi(roundi(x / m * 127.0), -127, 127) if is_finite(x) else 0
static func _s16(x: float, m: float) -> int: return clampi(roundi(x / m * 32767.0), -32767, 32767) if is_finite(x) else 0
static func packe(st: RefCounted, x: Dictionary, zeit: int) -> PackedByteArray:
	var b := PackedByteArray(); b.resize(LANG); b.fill(0); b[0] = T_ZUSTAND; b[1] = 0; b.encode_u32(2, zeit & 0xffffffff); var o: Vector3 = st.transform.origin; for i in 3: b.encode_s32(6 + i * 4, clampi(roundi(o[i] * 1000.0), -2000000000, 2000000000) if is_finite(o[i]) else 0)
	var q: Quaternion = (st.transform.basis as Basis).orthonormalized().get_rotation_quaternion(); if q.w < 0.0: q = -q
	b.encode_s16(18, _s16(q.x, 1.0)); b.encode_s16(20, _s16(q.y, 1.0)); b.encode_s16(22, _s16(q.z, 1.0))                  # w folgt aus der Laenge 1
	var v: Vector3 = st.velocity; if x.has("com"): v = am_boden(st, x.com)
	for i in 3: b.encode_s16(24 + i * 2, _s16(v[i], 120.0)); b.encode_s16(30 + i * 2, _s16(st.angular[i], 40.0))
	b.encode_s16(36, _s16(st.lean, 3.2)); b.encode_s16(38, _s16(st.pitch, 6.4)); b.encode_s8(40, _s8(st.steer, 1.2)); b[41] = _u(st.throttle); b[42] = _u(st.brake_f); b[43] = _u(st.brake_r); b[44] = _u(st.clutch); b[45] = _u(st.clutch_kick); b.encode_u16(46, clampi(int(st.rpm), 0, 30000)); b.encode_u16(48, clampi(int(st.rpm_max), 1000, 30000)); b.encode_s8(50, clampi(int(st.gear), -1, 8)); b[51] = _u(st.load)
	b[52] = _u(st.susp_f, .25); b[53] = _u(st.susp_r, .25); b.encode_s8(54, _s8(st.spin_r, 40.0)); b.encode_s8(55, _s8(st.slip_side, 1.6)); b.encode_s8(56, _s8(st.body_x, 1.0)); b.encode_s8(57, _s8(st.body_z, 1.0)); b[58] = _u(st.nitro)
	b[59] = maxi(0, BODEN.find(str(st.surface_r))) | (maxi(0, TRICKS.find(str(st.trick))) << 3) | (maxi(0, WART.find(str(st.wheelie_art))) << 5) | (int(bool(x.get("panne", false))) << 7)      # hoechstes Bit: liegt mit Panne
	if x.has("auto"):                                  # Opel Rocks (vierrad.gd netz_extra): Tuer links, Tuer rechts, Blinker, steigt aus oder ein. Diese Felder braucht ein Auto sonst nicht
		b[44] = _u(x.auto[0]); b[45] = _u(x.auto[1]); b.encode_s8(57, _s8(x.auto[2], 1.0)); b[59] = (b[59] & 0xe7) | (maxi(0, TRICKS.find(str(x.auto[3]))) << 3)
	var f := 0; for i in BITS.size(): if st.get(BITS[i]): f |= 1 << i
	if float(st.hocke) > .25: f |= 1 << 12
	for i in EXTRA.size(): if x.get(EXTRA[i], false): f |= 1 << (12 + i)
	b.encode_u16(60, f); b[62] = _u(float(x.get("rauch", 0.0))); b[63] = _u(float(x.get("laut", 0.0))); b[64] = _u(float(x.get("licht", 1.0))); b[65] = _u(float(x.get("ruecklicht", 1.0))); b[66] = _u(float(x.get("flackern", 0.0))); b[67] = _summe(b); return b
## Tempo des Punkts am Boden zwischen den Raedern. st.velocity gilt fuer den Schwerpunkt com: Beim Umlegen von links nach rechts sind das bis zu 2 m/s Unterschied
static func am_boden(st: RefCounted, com: Vector3) -> Vector3: return (st.velocity as Vector3) - (st.angular as Vector3).cross((st.transform as Transform3D).basis * com)
static func _summe(b: PackedByteArray) -> int:
	var s := 7
	for i in range(2, 67): s = (s * 31 + b[i]) & 0xff
	return s
static func gross(n: int) -> bool: return n == LANG or n > LANG and (n - LANG - 1) % ALT == 0 and n <= LANG + 1 + MAX_ALT * ALT
static func stempel(b: PackedByteArray) -> int: return b.decode_u32(2)
static func ohne_alte(b: PackedByteArray) -> PackedByteArray: return b if b.size() == LANG else b.slice(0, LANG)
static func mit_alten(b: PackedByteArray, l: Array) -> PackedByteArray:
	if l.is_empty(): return b
	var n := mini(l.size(), MAX_ALT); var o := LANG; b.resize(LANG + 1 + n * ALT); var p := Vector3(b.decode_s32(6), b.decode_s32(10), b.decode_s32(14))
	for k in n:
		var x: Dictionary = l[k]; var dp: Vector3 = (x.pos as Vector3) * 1000.0 - p; var q: Quaternion = x.rot; if q.w < 0.0: q = -q
		b[o] = clampi(int(x.vor), 1, 255) if dp.length() < 32000.0 else 0; b.encode_s16(o + 1, clampi(roundi(dp.x), -32767, 32767)); b.encode_s16(o + 3, clampi(roundi(dp.y), -32767, 32767)); b.encode_s16(o + 5, clampi(roundi(dp.z), -32767, 32767))
		b.encode_s16(o + 7, _s16(q.x, 1.0)); b.encode_s16(o + 9, _s16(q.y, 1.0)); b.encode_s16(o + 11, _s16(q.z, 1.0)); for i in 3: b.encode_s16(o + 13 + i * 2, _s16(x.velocity[i], 120.0))
		o += ALT
	b[o] = _summe2(b); return b
static func _summe2(b: PackedByteArray) -> int: return hash(b.slice(LANG, b.size() - 1)) & 0xff
static func _lies_alte(b: PackedByteArray, p: Vector3) -> Array:
	var l := []; if b[b.size() - 1] != _summe2(b): return l
	for o in range(LANG, b.size() - ALT, ALT):
		var q := Vector3(b.decode_s16(o + 7), b.decode_s16(o + 9), b.decode_s16(o + 11)) / 32767.0; var m := q.length_squared(); var v := Vector3(b.decode_s16(o + 13), b.decode_s16(o + 15), b.decode_s16(o + 17)) / 32767.0 * 120.0; if b[o] == 0 or m > 1.002 or v.length() > 130.0: continue
		l.append({vor = b[o], pos = p + Vector3(b.decode_s16(o + 1), b.decode_s16(o + 3), b.decode_s16(o + 5)) * .001, rot = Quaternion(q.x, q.y, q.z, sqrt(maxf(0.0, 1.0 - m))).normalized(), velocity = v})
	return l
static func entpacke(b: PackedByteArray) -> Dictionary:
	if not gross(b.size()) or b[0] != T_ZUSTAND or b[67] != _summe(b): return {}
	var p := Vector3(b.decode_s32(6), b.decode_s32(10), b.decode_s32(14)) * .001; if absf(p.x) > 6000.0 or absf(p.z) > 6000.0 or p.y < -300.0 or p.y > 3000.0: return {}
	var q := Vector3(b.decode_s16(18), b.decode_s16(20), b.decode_s16(22)) / 32767.0; var l := q.length_squared(); if l > 1.002: return {}
	var gang := b.decode_s8(50); var m := b[59]; var pan := m > 127; m &= 127; var tr := (m >> 3) & 3; var wa := (m >> 5) & 3; if gang < -1 or gang > 8 or wa > 2: return {}
	var v := Vector3(b.decode_s16(24), b.decode_s16(26), b.decode_s16(28)) / 32767.0 * 120.0; var w := Vector3(b.decode_s16(30), b.decode_s16(32), b.decode_s16(34)) / 32767.0 * 40.0; if v.length() > 130.0: return {}
	var rmax := b.decode_u16(48); var rpm := b.decode_u16(46); if rmax < 1000 or rmax > 30000 or rpm > 30000: return {}
	var d := {id = b[1], zeit = b.decode_u32(2), pos = p, rot = Quaternion(q.x, q.y, q.z, sqrt(maxf(0.0, 1.0 - l))).normalized(), velocity = v, angular = w, lean = b.decode_s16(36) / 32767.0 * 3.2, pitch = b.decode_s16(38) / 32767.0 * 6.4, steer = b.decode_s8(40) / 127.0 * 1.2, throttle = b[41] / 255.0, brake_f = b[42] / 255.0, brake_r = b[43] / 255.0, clutch = b[44] / 255.0, clutch_kick = b[45] / 255.0, rpm = float(rpm), rpm_max = float(rmax), gear = gang, load = b[51] / 255.0,
		susp_f = b[52] / 255.0 * .25, susp_r = b[53] / 255.0 * .25, spin_r = b.decode_s8(54) / 127.0 * 40.0, slip_side = b.decode_s8(55) / 127.0 * 1.6, body_x = b.decode_s8(56) / 127.0, body_z = b.decode_s8(57) / 127.0, nitro = b[58] / 255.0, surface = BODEN[m & 7], trick = TRICKS[tr], wheelie_art = WART[wa], panne = pan, rauch = b[62] / 255.0, laut = b[63] / 255.0, licht = b[64] / 255.0, ruecklicht = b[65] / 255.0, flackern = b[66] / 255.0}
	var f := b.decode_u16(60); for i in BITS.size(): d[BITS[i]] = (f >> i) & 1 == 1
	for i in EXTRA.size(): d[EXTRA[i]] = (f >> (12 + i)) & 1 == 1
	if b.size() > LANG: d.alt = _lies_alte(b, p)
	return d
const MISCH := ["lean", "pitch", "steer", "throttle", "brake_f", "brake_r", "clutch", "rpm", "load", "susp_f", "susp_r", "spin_r", "slip_side", "body_x", "body_z", "nitro"]
static func fuelle(st: RefCounted, a: Dictionary, b: Dictionary, x: float) -> void:
	for k: String in MISCH: st.set(k, lerpf(a[k], b[k], x))
	var n := b if x > .5 else a; for k: String in BITS: st.set(k, n[k])
	st.clutch_kick = maxf(a.clutch_kick, b.clutch_kick); st.rpm_max = n.rpm_max; st.gear = n.gear; st.trick = n.trick; st.wheelie_art = n.wheelie_art; st.surface_r = n.surface; st.surface_f = n.surface; st.velocity = (a.velocity as Vector3).lerp(b.velocity, x); st.angular = (a.angular as Vector3).lerp(b.angular, x)

# ------------------------------------------------------------------ Textnachrichten (JSON)
static func text(d: Dictionary) -> PackedByteArray: var b := PackedByteArray([T_TEXT]); b.append_array(JSON.stringify(d).to_utf8_buffer()); return b
static func lies_text(b: PackedByteArray) -> Dictionary:
	if b.size() < 8 or b.size() > MAX_TEXT + 1 or b[0] != T_TEXT or b[1] != 123: return {}              # muss mit { anfangen
	var tief := 0; var mt := 0
	for c in b:
		if c == 0: return {}
		elif c == 123 or c == 91: tief += 1; mt = maxi(mt, tief)
		elif c == 125 or c == 93: tief -= 1
	if mt > 8 or not _utf8(b): return {}
	var j := JSON.new(); if j.parse(b.slice(1).get_string_from_utf8()) != OK or not j.data is Dictionary: return {}
	return j.data if j.data.get("t") is String else {}
static func _utf8(b: PackedByteArray) -> bool:
	var i := 1
	while i < b.size():
		var c := b[i]; var n := 0 if c < 0x80 else (1 if c >= 0xc2 and c < 0xe0 else (2 if c >= 0xe0 and c < 0xf0 else (3 if c >= 0xf0 and c < 0xf5 else -1))); if n < 0 or i + n >= b.size() + (1 if n == 0 else 0): return false
		for k in n: if b[i + 1 + k] & 0xc0 != 0x80: return false
		i += 1 + n
	return true
static func zahl(d: Dictionary, k: String, von: float, bis: float, sonst: float) -> float:
	var x: Variant = d.get(k); if not (x is float or x is int) or not is_finite(float(x)): return sonst
	return clampf(float(x), von, bis)
static func wort(d: Dictionary, k: String, n: int) -> String: var x: Variant = d.get(k); return _rein(x, n) if x is String else ""
static func _rein(t: String, n: int) -> String:
	var o := ""
	for c in t.left(n * 4):
		var u := c.unicode_at(0); if u < 32 or u == 127 or u >= 0x200b and u <= 0x200f or u >= 0x202a and u <= 0x202e or u >= 0x2060 and u <= 0x206f or u == 0xfeff or c in ["[", "]", "<", ">", "\\"]: continue
		o += c; if o.length() >= n: break
	return o.strip_edges()
static func name_(t: Variant) -> String: var s := _rein(t, 18) if t is String else ""; return s if s != "" else "Mopedfan"
static func satz(t: Variant) -> String: return _rein(t, 120) if t is String else ""
static func _farbe(x: Variant) -> bool:
	if not x is String or x.length() < 7 or x.length() > 9 or x[0] != "#": return false
	return (x as String).substr(1).is_valid_hex_number()
static func cfg(d: Variant, game: Node) -> Dictionary:
	var c: Dictionary = game.catalog; if not d is Dictionary or not c.get("bikes") is Dictionary: return game.stock_config("s51")
	var bk: String = d.bike if d.get("bike") is String and c.bikes.has(d.bike) else "s51"; var o: Dictionary = game.stock_config(bk)
	if d.get("parts") is Dictionary:
		var gibt := {}; for p: Dictionary in c.get("parts", []): gibt[p.id] = p
		for s: String in o.parts.keys() + (c.get("slots", []) as Array).map(func(z: Variant) -> String: return str(z.id)):
			var id: Variant = d.parts.get(s); if id is String and gibt.has(id) and gibt[id].slot == s and (not gibt[id].get("fits") is Array or gibt[id].fits.is_empty() or gibt[id].fits.has(bk)): o.parts[s] = id
	if d.get("colors") is Dictionary:
		for k: String in ["lack", "lack2", "felge", "sitz", "rahmen", "motor", "feder"]: if _farbe(d.colors.get(k)): o.colors[k] = d.colors[k]
		if d.colors.get("finish") is String and d.colors.finish in ["uni", "metallic", "perl", "matt"]: o.colors.finish = d.colors.finish
	if d.get("design") is Dictionary: o.design = {}; for k: String in ["farbe", "farbe2"]: if _farbe(d.design.get(k)): o.design[k] = d.design[k]
	if d.get("startnummer") is String and (d.startnummer as String).length() <= 3 and (d.startnummer as String).is_valid_int() and int(d.startnummer) > 0: o.startnummer = str(int(d.startnummer))
	if d.get("kennzeichen") is Dictionary:
		var kz: Dictionary = d.kennzeichen; var t := _rein(kz.text, 10) if kz.get("text") is String else ""; var r := {ok = false}
		var art := "gross" if kz.get("art") is String and kz.art == "gross" or t.begins_with("PF ") else "versicherung"          # der Spielstand merkt sich nur den Text: PF ... ist immer ein grosses Kennzeichen
		if t != "" and ResourceLoader.exists("res://scripts/law/kennzeichen.gd"): r = (load("res://scripts/law/kennzeichen.gd") as GDScript).pruefen(t, art)
		o.kennzeichen = {text = r.text if r.ok else "", farbe = kz.farbe if kz.get("farbe") is String and kz.farbe in ["blau", "gruen", "schwarz"] else "blau"}; if art == "gross": o.kennzeichen.art = "gross"
	if d.get("pflege") is Dictionary: o.pflege = {alter = snappedf(zahl(d.pflege, "alter", 0.0, 1.0, .22), .01), schmutz = snappedf(zahl(d.pflege, "schmutz", 0.0, 1.0, .16), .01)}          # wie alt und wie dreckig
	if d.get("figur") is Dictionary: o.figur = (load("res://scripts/bike/figur_daten.gd") as GDScript).pruefe(d.figur)          # so sieht der Fahrer aus
	return o
## Was der andere braucht: nur Aussehen, kein Spielstand
static func cfg_raus(c: Dictionary) -> Dictionary:
	var o := {}; for k: String in ["bike", "parts", "colors", "design", "startnummer", "kennzeichen", "figur"]: if c.has(k): o[k] = c[k]
	if c.get("pflege") is Dictionary: o.pflege = {alter = snappedf(zahl(c.pflege, "alter", 0.0, 1.0, .22), .01), schmutz = snappedf(zahl(c.pflege, "schmutz", 0.0, 1.0, .16), .01)}
	return o
