extends RefCounted
## DER GASTGEBER ENTSCHEIDET: Fragen weiterreichen, grüne Lampe setzen, Zeiten prüfen, Sieger nennen. Läuft nur beim Gastgeber (rennen.gd ruft takt). Es gibt je Runde ein Rennen zur Zeit.
##   frage · antwort · steht · marke · raus · nochmal   = was die beiden Fahrer schicken (von = Spielernummer), jede Angabe schon geprüft
##   urteil(a, b, z, fort) -> {sieger, grund}           rein gerechnet, auch fürs Rennen gegen die Liste
const Drag := preload("res://scripts/rennen/drag.gd")
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Liste := preload("res://scripts/rennen/gegner_liste.gd")
const FRIST := 20.0                          ## s bis eine Frage verfällt
const WEG_FRIST := 15.0                      ## s, die eine Leitung während des Laufs fehlen darf
const NACHLAUF := 45.0                       ## s, die der Zweite nach dem Ersten noch Zeit hat
const MARKEN := ["reaktion", "m18", "m201", "m402"]
var k: Node; var h := {}; var zufall := RandomNumberGenerator.new()          ## k = rennen.gd, h = das laufende Rennen
func _init(kern: Node) -> void: k = kern; zufall.randomize()
func _uhr() -> float: return k.jetzt_netz()
func _da(nr: int) -> bool: var n: Node = k.net; return n.players.has(nr) and not bool(n.players[nr].get("fehlt", false))
func _beide(d: Dictionary) -> void: for nr: int in [h.a, h.b]: k.sende(nr, d)
func _dabei(nr: int, r: int) -> bool: return not h.is_empty() and int(h.r) == r and (nr == h.a or nr == h.b)
func _nein(nr: int, warum: String, r := 0) -> void: k.sende(nr, {t = "rennen", tu = "aus", r = r, warum = warum})

func frage(von: int, an: int, ort: String, lang: int, einsatz: int) -> void:
	if von == an or not _da(von) or not _da(an) or not Strecken.ok(ort, lang): _nein(von, "weg"); return
	if not h.is_empty() and str(h.ph) != "ende": _nein(von, "belegt"); return
	if k.net.modus.laeuft(): _nein(von, "spiel"); return
	h = {r = randi_range(1, 2147483000), a = von, b = an, ort = ort, lang = lang, einsatz = einsatz, ph = "frage", t = 0.0}
	var rr: int = h.r; k.sende(von, {t = "rennen", tu = "gefragt", r = rr, an = an}); k.sende(an, {t = "rennen", tu = "karte", r = rr, von = von, ort = ort, lang = lang, einsatz = einsatz})          # die Karte zuletzt: ist der Gastgeber beschaeftigt, sagt er sofort ab, und h ist leer
func antwort(von: int, r: int, ja: bool, warum := "nein") -> void:
	if not _dabei(von, r) or str(h.ph) != "frage" or von != int(h.b): return
	if not ja: _nein(h.a, warum, r); h = {}; return
	_auf()
func _auf() -> void:
	h.ph = "stell"; h.t = 0.0; h.lauf = 1; h.z = {h.a: {}, h.b: {}}; h.fort = {}; h.steht = {}; h.frueh = {}; h.gruen = INF; h.ruhe = 0.0; h.noch = {}; h.fehlt = {}; h.erster = -1.0; h.schnell = {}
	for nr: int in [h.a, h.b]: h.schnell[nr] = _grenze(k.net.players[nr].cfg)
	k.net.an_alle(_karte_auf()); k.nachricht(k.net.ich, _karte_auf())
func _karte_auf() -> Dictionary: return {t = "rennen", tu = "auf", r = h.r, a = h.a, b = h.b, ort = h.ort, lang = h.lang, einsatz = h.einsatz}
## Schneller als 9/10 der gerechneten Zeit kann dieses Moped nicht sein (mit Nitro oder Rakete: gut die Hälfte)
func _grenze(cfg: Dictionary) -> Dictionary:
	var p := Liste.fahrplan(cfg, float(h.lang)); var q: Dictionary = Liste.Dyno.Motor.params(cfg); var f := .45 if float(q.get("nitro_x", 1.0)) > 1.0 or float(q.get("rakete_n", 0.0)) + float(q.get("duese_n", 0.0)) > 0.0 else .90
	return {m18 = Liste.zeit(p, 18.0) * minf(f, .75), m201 = Liste.zeit(p, 201.0) * f, m402 = Liste.zeit(p, 402.0) * f if int(h.lang) > 201 else 0.0}

func steht(von: int, r: int, vor: bool, an: bool) -> void:
	if not _dabei(von, r) or str(h.ph) not in ["stell", "ampel"]: return
	h.steht[von] = an; k.sende(h.b if von == h.a else h.a, {t = "rennen", tu = "steht", r = r, vor = int(vor), an = int(an)})
func _gruen() -> void:
	h.ph = "ampel"; h.gruen = _uhr() + 1500.0 + zufall.randf_range(800.0, 2000.0); h.t = 0.0; _beide({t = "rennen", tu = "gruen", r = h.r, lauf = h.lauf, ms = h.gruen})
## kam die Nachricht zu spät an, geht die Ampel noch einmal von vorn los
func spaet(von: int, r: int, lauf: int) -> void: if _dabei(von, r) and str(h.ph) == "ampel" and lauf == int(h.lauf) and _uhr() < float(h.gruen) + 200.0 and int(h.get("spaet", 0)) < 4: h.spaet = int(h.get("spaet", 0)) + 1; h.lauf += 1; _gruen()

func marke(von: int, r: int, lauf: int, i: int, ms: float, v: float) -> void:
	if not _dabei(von, r) or lauf != int(h.lauf) or str(h.ph) not in ["ampel", "lauf"] or h.fort.has(von): return
	var z: Dictionary = h.z[von]; var n: String = MARKEN[i]; if z.has(n) or i > 0 and not z.has(MARKEN[i - 1]) or n == "m402" and int(h.lang) <= 201: return
	if i == 0:
		if ms < 0.0: _frueh(von, ms); return
		if _uhr() < float(h.gruen) - 50.0: return
	elif ms < float(h.schnell[von][n]) * 1000.0 or not _ort_passt(von, {"m18": 18.0, "m201": 201.0, "m402": 402.0}[n], v): ungueltig("zeit"); return
	z[n] = ms / 1000.0; z.kmh = v * 3.6; h.ph = "lauf"; k.sende(h.b if von == h.a else h.a, {t = "rennen", tu = "marke", r = r, k = i, ms = ms, v = v})
	if n == "m%d" % int(h.lang): z.gesamt = float(z.reaktion) + ms / 1000.0; if float(h.erster) < 0.0: h.erster = 0.0
## Ist der Mitspieler auf meinem Bild ungefähr dort, wo er gerade sein will? Die Leitung darf dabei ordentlich hinterherhinken
func _ort_passt(nr: int, m: float, v: float) -> bool: var p: Vector3 = k.wo(nr); return not p.is_finite() or Strecken.lage(h.ort, Vector2(p.x, p.z)).x > m - 18.0 - v * 1.5
func _frueh(nr: int, ms: float) -> void:
	h.frueh[nr] = int(h.frueh.get(nr, 0)) + 1; h.z[nr].reaktion = ms / 1000.0
	if int(h.frueh[nr]) > 1: h.fort[nr] = "frueh"; _ende(); return
	h.lauf += 1; h.ph = "stell"; h.t = 0.0; h.ruhe = 0.0; h.gruen = INF; h.steht = {}; h.z = {h.a: {}, h.b: {}}; _beide({t = "rennen", tu = "lauf", r = h.r, lauf = h.lauf, nr = nr})
func raus(von: int, r: int, warum: String) -> void:
	if not _dabei(von, r): return
	match str(h.ph):
		"frage": if von == h.a: _nein(h.b, "zeit", r); h = {}
		"ende": _beide({t = "rennen", tu = "zu", r = r}); h = {}
		"stell", "ampel":
			if str(h.ph) == "ampel" and _uhr() > float(h.gruen): h.fort[von] = warum
			else: _absage(von)
		_: if not h.z[von].has("gesamt"): h.fort[von] = warum
func _absage(nr: int) -> void: _schluss({sieger = 0, grund = "absage", wer = nr})
func ungueltig(grund: String) -> void: _schluss({sieger = 0, grund = grund})
func nochmal(von: int, r: int) -> void:
	if not _dabei(von, r) or str(h.ph) != "ende": return
	h.noch[von] = true; var o: int = h.b if von == h.a else h.a; if h.noch.size() < 2: k.sende(o, {t = "rennen", tu = "nochmal", r = r}); return
	if not _da(h.a) or not _da(h.b) or k.net.modus.laeuft(): return
	var a: int = h.b; h.b = h.a; h.a = a; h.r = randi_range(1, 2147483000); _auf()          # die Spuren tauschen

func takt(dt: float) -> void:
	if h.is_empty(): return
	h.t += dt; var ph := str(h.ph)
	if ph == "frage":
		if h.t > FRIST or not _da(h.a) or not _da(h.b): _nein(h.a, "zeit", h.r); k.sende(h.b, {t = "rennen", tu = "aus", r = h.r, warum = "vorbei"}); h = {}
		return
	if ph == "ende": if h.t > 40.0 or not _da(h.a) or not _da(h.b): _beide({t = "rennen", tu = "zu", r = h.r}); h = {}
	if ph == "ende" or h.is_empty(): return
	for nr: int in [h.a, h.b]:
		if _da(nr): h.fehlt[nr] = 0.0; continue
		h.fehlt[nr] = float(h.fehlt.get(nr, 0.0)) + dt; if h.z[nr].has("gesamt"): continue
		if ph == "stell" or ph == "ampel" and _uhr() < float(h.gruen): _absage(nr); return
		if not k.net.players.has(nr) or h.fehlt[nr] > WEG_FRIST: ungueltig("leitung"); return
	if ph == "stell":
		h.ruhe = h.ruhe + dt if h.steht.get(h.a, false) and h.steht.get(h.b, false) else 0.0; if h.ruhe > .25: _gruen()
		elif h.t > 120.0: _absage(0)
		return
	if ph == "ampel" and _uhr() > float(h.gruen) + 100.0: h.ph = "lauf"
	if float(h.erster) >= 0.0: h.erster += dt
	if h.erster > NACHLAUF or _uhr() > float(h.gruen) + 150000.0:
		for nr: int in [h.a, h.b]: if not h.z[nr].has("gesamt"): h.fort[nr] = "zeit"
	if [h.a, h.b].all(func(nr: int) -> bool: return h.fort.has(nr) or h.z[nr].has("gesamt")): _ende()
func _ende() -> void: _schluss(urteil(h.a, h.b, h.z, h.fort))
static func urteil(a: int, b: int, z: Dictionary, fort: Dictionary) -> Dictionary:
	if fort.has(a) and fort.has(b): return {sieger = 0, grund = "beide"}
	if fort.has(a) or fort.has(b): return {sieger = b if fort.has(a) else a, grund = str(fort.get(a, fort.get(b))), wer = a if fort.has(a) else b}
	var c := Drag.vergleich(z[a], z[b]); return {sieger = 0 if c == 0 else (a if c < 0 else b), grund = "gleich" if c == 0 else "zeit"} if z[a].has("gesamt") and z[b].has("gesamt") else {sieger = 0, grund = "leitung"}
func _schluss(u: Dictionary) -> void:
	var zz := {}
	for nr: int in [h.a, h.b]: zz[nr] = ["reaktion", "m18", "m201", "m402", "gesamt", "kmh"].map(func(n: String) -> float: return snappedf(float(h.z[nr].get(n, -9.0)), .001))
	var rr: int = h.r; var an := [h.a, h.b]; var d := {t = "rennen", tu = "ende", r = rr, sieger = u.sieger, grund = u.grund, wer = u.get("wer", 0), za = zz[h.a], zb = zz[h.b]}
	h.ph = "ende"; h.t = 0.0; h.noch = {}          # erst entschieden, dann verschickt: der Gastgeber raeumt bei sich sofort auf und meldet sich ab
	for nr: int in an: k.sende(nr, d)
	k.net.an_alle({t = "rennen", tu = "vorbei", r = rr}); if str(u.grund) in ["absage", "leitung"] and _dabei(an[0], rr): h = {}
