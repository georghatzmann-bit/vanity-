extends RefCounted
## MEHRSPIELER: Alle sehen dieselben Streifen. Immer rechnet genau EIN Rechner ("Leitung") alle Wagen und schickt sie zehnmal je Sekunde herum, die anderen zeigen sie nur.
## Leitung ist der Gastgeber. Wird ein Mitspieler angehalten, bittet sein Rechner um die Leitung und bekommt sie fuer diese eine Verfolgung: So reagiert die Streife bei ihm ohne Verzoegerung
## und kann ihm nicht wegen alter Daten ins Moped fahren. Danach geht sie an den Gastgeber zurueck. Sucht die Polizei schon jemanden, bekommt niemand sonst die Leitung: eine Jagd zur Zeit.
## WER LENKT, SAGT IMMER DER GASTGEBER: Es steht in jedem Wagen-Paket (l = Nummer, k = zaehlt bei jedem Wechsel hoch). Geht eine Nachricht verloren, weiss es darum trotzdem jeder nach einem Augenblick.
## Schweigt der Lenker laenger als STUMM (Internet weg, Spiel zu), nimmt der Gastgeber die Streifen zurueck. Kommt der Gejagte wieder und seine Jagd laeuft bei ihm noch, bittet er erneut darum und behaelt sie.
## Ob ein Fahrer auffaellt, beurteilt immer sein eigener Rechner (nur der kennt Papiere, Teile und Tempo genau).
## Leitung zum Netz: net.gd braucht  signal polizei_da(nr: int, d: Dictionary)  und  func polizei(d: Dictionary, sicher := false)  (genaue Zeilen: Standblatt polizei3.md). Fehlt das, rechnet jeder fuer sich wie bisher.
const Wagen := preload("res://scripts/life/police_wagen.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Zuschauer := preload("res://scripts/life/polizei_zuschauer.gd")          ## Kontrolle und Festnahme bei den anderen zeigen
const VERZUG := 0.22                             ## so weit hinter dem Empfang laeuft die Anzeige (weich statt ruckelnd)
const STUMM := 2.0                                ## s ohne Wagen vom Lenker: der Gastgeber uebernimmt
const BITTEN := 4.0                              ## s: so lange bittet ein Gejagter nach einer Pause um seine Streifen, danach ist er entkommen
var pol: Node3D; var net: Node = null
var leitung := 1                                 ## Spielernummer
var _chef := 1                                   ## Nummer des Gastgebers. Geht er, macht ein anderer mit seiner eigenen Nummer weiter (net/umzug.gd)
var _t := 0.0; var _uhr := 0.0; var _versatz := INF; var _bild: Array = []; var _will: Wagen = null; var _will_t := 0.0; var _still := 0.0; var _war := false; var _k := -1; var _bitte := 0.0; var _bitte_t := 0.0; var _leer := 0.0

func _init(p: Node3D) -> void: pol = p
func verbinde(n: Node) -> void:
	net = n if n and n.has_method("polizei") and n.has_signal("polizei_da") else null
	if net == null: return
	net.connect("polizei_da", an); if net.has_signal("player_left"): net.connect("player_left", func(nr: int) -> void: _wechsel(); if nr == leitung and net.gastgeber: _gib(_chef))
func online() -> bool: return net != null and bool(net.online) and (net.players as Dictionary).size() > 1
## Ein anderer lenkt. Laeuft meine eigene Jagd noch (ich war kurz weg oder der Gastgeber hat gewechselt), lenke ich weiter, bis der Gastgeber geantwortet hat
func gast() -> bool: _wechsel(); return online() and leitung != int(net.ich) and (pol.phase == pol.Ph.STREIFE or _bitte > BITTEN)
func _wechsel() -> void:
	var c := int(net.wirt) if net != null and bool(net.online) and int(net.get("wirt") if net.get("wirt") != null else 0) > 0 else 1; if c == _chef: return
	var alt := _chef; _chef = c; _k = _k + 100 if online() and c == int(net.ich) else -1; _still = 0.0; if leitung != alt and online() and net.players.has(leitung): return
	leitung = c; _bild.clear(); _versatz = INF; if online() and c == int(net.ich): _uebernehmen()
## Wo die anderen Spieler sind: Fuer sie duerfen Wagen weder verschwinden noch springen
func orte() -> Array[Vector2]:
	var o: Array[Vector2] = []
	if online(): for i: int in net.players: if i != int(net.ich): var p: Vector3 = net.ort_von(i); if p != Vector3.INF: o.append(Vector2(p.x, p.z))
	return o

# ---------------------------------------------------------------- Leitung
## Nach jedem Takt der Leitung: Stand verschicken
func takt(dt: float) -> void:
	if not online():
		if _war: _war = false; _chef = 1; leitung = 1; _k = -1; _bild.clear()
		return
	_war = true; _t -= dt; _uhr += dt; var ich := leitung == int(net.ich); _bitte = 0.0 if ich or pol.phase == pol.Ph.STREIFE else _bitte + dt
	if not ich:                                                       # meine Jagd laeuft, aber der Gastgeber hat die Streifen zurueckgenommen: darum bitten
		_bitte_t -= dt; if _bitte_t <= 0.0: _bitte_t = 0.4; net.polizei({t = "pol", a = "will"}, true)
		return
	_leer = _leer + dt if leitung != _chef and pol.phase == pol.Ph.STREIFE else 0.0; if _leer > 3.0: _leer = 0.0; fertig(); return          # bekommen, aber nichts daraus geworden
	_szene_senden(dt); if _t > 0.0: return
	_t = 0.1; var l: Array = []
	for w: Wagen in pol.wagen:
		var f := 0
		for x: Array in [[1, w.sonder], [2, w.get_meta("ton", false)], [4, w.get_meta("kelle", false)], [8, w.fern], [16, w.parken], [32, w.steht_quer], [64, w.v < 0.0], [128, int(w.get_meta("posten", 0)) > 0]]: if x[1]: f |= int(x[0])
		l.append([w.nr, roundi(w.p.x * 100.0), roundi(w.p.y * 100.0), roundi(w.h.angle() * 1000.0), roundi(w.v * 50.0), roundi(w.lenk * 100.0), roundi(w.bremse * 9.0), roundi(clampf(w.schlupf, 0.0, 1.0) * 9.0), f])
	var d := {t = "pol", a = "w", z = roundi(_uhr * 1000.0), w = l}; if net.gastgeber: _k = maxi(_k, 0); d.l = leitung; d.k = _k
	net.polizei(d)
var _bt := 0.0; var _bwar := false          ## Beamte zu Fuss: naechste Nachricht · es lief gerade eine Szene
func _szene_senden(dt: float) -> void:
	_bt -= dt; if _bt > 0.0: return
	_bt = .2; var s: Node3D = pol.szene if pol._in_szene() else null
	if s: _bwar = true; net.polizei(Zuschauer.packe(s))
	elif _bwar: _bwar = false; net.polizei({t = "pol", a = "b", k = 0, s = 0, f = []}, true)
## Szene eines anderen zeigen. nr = wer angehalten wurde (er lenkt die Streifen)
func _szene_zeigen(d: Dictionary, nr: int) -> void:
	for w: Wagen in pol.wagen:
		var o: Node = pol._optik(w); if o == null or not o.has_method("in_szene"): continue
		if w.nr == int(d.k) and not (d.f as Array).is_empty():
			if o.in_szene() and not o.szene.has_method("zeige"): continue          # meine eigene
			if not o.in_szene():
				if w.fern: continue
				var z := Zuschauer.new(); if not z.starte(o): z.free(); continue
			o.szene.zeige(d, net.players[nr].get("knoten") if net.players.has(nr) else null)
		elif o.in_szene() and o.szene.has_method("zeige") and (d.f as Array).is_empty() or o.in_szene() and o.szene.has_method("zeige") and w.nr != int(d.k): o.szene.zeige({f = [], s = 0}, null)
## Verfolgung vorbei
func fertig() -> void:
	if not online() or leitung != int(net.ich) or leitung == _chef: return
	if net.gastgeber: _gib(_chef); return
	net.polizei({t = "pol", a = "frei"}, true); leitung = _chef; _bild.clear(); _versatz = INF
## Abgehaengt, und der Gastgeber lenkt wieder: Er faehrt die Nachsuche. true = ein anderer Rechner macht das
var _nach := {}
func nachsuche(o: Vector2, sek: float, n: int) -> bool:
	if not online() or leitung != int(net.ich) or leitung == _chef: return false
	if sek > 0.0: net.polizei({t = "pol", a = "nach", x = roundi(o.x * 100.0), y = roundi(o.y * 100.0), s = roundi(sek), n = n}, true)
	return true
func _gib(nr: int) -> void:                        ## nur beim Gastgeber
	var war := leitung; leitung = nr; _k = maxi(_k, 0) + 1; _still = 0.0; net.polizei({t = "pol", a = "leitung", l = nr, k = _k}, true); _bild.clear(); _versatz = INF
	if nr == _chef and war != _chef: _uebernehmen()

# ---------------------------------------------------------------- Post
func an(nr: int, d: Dictionary) -> void:
	if not online(): return
	_wechsel()
	match str(d.get("a", "")):
		"w":
			if net.gastgeber:
				if nr == leitung and leitung != int(net.ich) and _lies(d): net.polizei({t = "pol", a = "w", z = d.z, w = d.w, l = leitung, k = _k})            # weiterreichen
				return
			_folge(d); if gast(): _lies(d)
		"b":
			var z := Zuschauer.sauber(d); if z.is_empty() or pol._in_szene(): return
			if net.gastgeber:
				if nr == leitung and nr != int(net.ich): net.polizei(z, (z.f as Array).is_empty()); _szene_zeigen(z, nr)
			elif leitung != int(net.ich): _szene_zeigen(z, leitung)
		"will": if net.gastgeber and nr != int(net.ich): if leitung == _chef and pol.phase == pol.Ph.STREIFE: _gib(nr)
		"nach": if net.gastgeber and nr == leitung and nr != int(net.ich): _nach = {o = Vector2(Paket.zahl(d, "x", -9e5, 9e5, 0.0), Paket.zahl(d, "y", -9e5, 9e5, 0.0)) * .01, s = Paket.zahl(d, "s", 0, 240, 0.0), n = int(Paket.zahl(d, "n", 1, 2, 1))}
		"frei":
			if net.gastgeber and nr == leitung:
				_gib(_chef); if not _nach.is_empty(): pol.nachsuche.beginne(_nach.o, _nach.s, _nach.n)
				_nach = {}
		"leitung":
			if not net.gastgeber: _folge(d)
## Der Gastgeber sagt, wer lenkt. Aelteres als das, was ich schon weiss, zaehlt nicht
func _folge(d: Dictionary) -> void:
	var k := int(Paket.zahl(d, "k", 0, 1e9, -1)); if k <= _k: return
	_k = k; var l := clampi(int(Paket.zahl(d, "l", 1, 99, _chef)), 1, 99); if l == leitung: return
	leitung = l; _bild.clear(); _versatz = INF; if l != int(net.ich) or pol.phase != pol.Ph.STREIFE: return                       # die eigene Jagd laeuft schon: einfach weiter
	_uebernehmen(); if not pol._bestellt.is_empty(): pol._bestellung(); return
	if _will and is_instance_valid(_will) and _will_t > -3.0: var w := _will; _will = null; pol._anhalten(w)
## Der eigene Fahrer ist aufgefallen, aber ein anderer Rechner hat die Leitung: darum bitten
func will(w: Wagen) -> void:
	if _will_t > 0.0: return
	_will = w; _will_t = 2.0; net.polizei({t = "pol", a = "will"}, true)

func _lies(d: Dictionary) -> bool:
	if not d.get("w") is Array or (d.w as Array).size() > 8 or not (d.get("z") is float or d.get("z") is int): return false
	var l := {}
	for e: Variant in d.w:
		if not e is Array or (e as Array).size() != 9: return false
		for x: Variant in e: if not (x is float or x is int) or not is_finite(float(x)) or absf(float(x)) > 9e5: return false
		l[int(e[0])] = {p = Vector2(e[1], e[2]) * 0.01, h = float(e[3]) * 0.001, v = clampf(float(e[4]) * 0.02, -8.0, 60.0), lenk = clampf(float(e[5]) * 0.01, -1.0, 1.0), bremse = clampf(float(e[6]) / 9.0, 0.0, 1.0), schlupf = clampf(float(e[7]) / 9.0, 0.0, 1.0), f = int(e[8])}
	var z := Paket.zahl(d, "z", -1e12, 1e12, 0.0) * 0.001; if not _bild.is_empty() and z <= float(_bild[-1].z) and z > float(_bild[-1].z) - 3.0: return true
	_bild.append({z = z, l = l}); if _bild.size() > 12: _bild.pop_front()
	var vz := z - _uhr; _versatz = vz if not is_finite(_versatz) or absf(vz - _versatz) > 1.0 else lerpf(_versatz, vz, 0.1); _still = 0.0; return true

# ---------------------------------------------------------------- Gast: nur zeigen
func takt_gast(dt: float) -> void:
	_war = true; _uhr += dt; _will_t -= dt; _still += dt; if net.gastgeber and _still > STUMM: _gib(_chef); return
	if _bild.is_empty(): return
	var t := _uhr + _versatz - VERZUG
	while _bild.size() > 2 and float(_bild[1].z) < t: _bild.pop_front()
	var a: Dictionary = _bild[0]; var b: Dictionary = _bild[mini(1, _bild.size() - 1)]; var x := clampf((t - float(a.z)) / maxf(float(b.z) - float(a.z), 0.001), 0.0, 3.0 if _still < 0.6 else 1.0) if a != b else 0.0
	for nr: int in b.l:                                          # Verstaerkung kommt dazu
		if not pol.wagen.any(func(w: Wagen) -> bool: return w.nr == nr): for w: Wagen in pol.reserve: if w.nr == nr: pol.reserve.erase(w); pol.wagen.append(w); w.visible = true; w.set_meta("reserve", true); break
	for i in range(pol.wagen.size() - 1, -1, -1):
		var w: Wagen = pol.wagen[i]
		if not b.l.has(w.nr):
			pol._einruecken(w); continue                          # hat beim Lenker keinen Dienst mehr
		var e: Dictionary = b.l[w.nr]; var o: Dictionary = a.l.get(w.nr, e); var f := int(e.f); var neu: bool = (o.p as Vector2).distance_to(e.p) > 12.0
		w.h = Vector2.from_angle(lerp_angle(o.h, e.h, minf(x, 1.6)) if not neu else e.h); w.p = (o.p as Vector2).lerp(e.p, x) if not neu else e.p; w.v = e.v; w.lenk = lerpf(o.lenk, e.lenk, minf(x, 1.0)); w.bremse = e.bremse; w.schlupf = e.schlupf
		w.sonder = f & 1; w.set_meta("ton", f & 2 != 0); w.set_meta("kelle", f & 4 != 0); w.parken = f & 16 != 0; w.set_meta("posten", 1 if f & 128 else 0); w.gas = 0.4 if absf(w.v) > 1.0 else 0.0
		var weit := bool(f & 8) or float(w.get_meta("abstand", 0.0)) > 420.0; w.fern = weit; w.collision_layer = 0 if weit or w._moped_im_weg(w.p, w.h) else 8; w._stellen(dt if not neu else 0.0)          # steht das Moped schon drin, schiebt ihn niemand weg

## Leitung uebernehmen: Wagen stehen schon richtig, sie brauchen nur einen Weg
func _uebernehmen() -> void:
	for w: Wagen in pol.wagen:
		var lw: Dictionary = w.netz.lage(w.mitte(), w.h, true, 16.0); w.steht_quer = false; w.quer = {}; w.folge = {}; w.wendet = 0; w.rueck = 0.0; w.ueber = 0; pol._signal(w, false, false); w.set_meta("auftrag", "neu")
		if lw.is_empty():
			if not pol._sichtbar(w.mitte()): pol._aufsetzen(w, w.mitte())
			continue
		var ids := PackedInt64Array([lw.a, lw.b]); ids.append_array(w.netz.geradeaus(lw.a, lw.b, 120.0, true)); w.linie = null; w.neue_linie(w.netz.linie(ids, true))
