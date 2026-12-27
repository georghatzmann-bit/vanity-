extends RefCounted
## EINSATZLEITUNG: verteilt die Wagen waehrend einer Verfolgung und bei der Suche. police.gd entscheidet, OB verfolgt wird, hier steht, WIE.
## Rollen: dran (haengt hinten dran, police.gd _erster) · zweiter (ueberholt und setzt sich davor) · vorn (schneidet den Weg ab, wartet in der Seitenstrasse, ab Stufe 4 quer mit Luecke)
##         aussen (weit vorn am Ortsausgang) · suche (faehrt nach dem Verlieren planvoll die Kreuzungen ab und wartet an Feldwegen)
## Gerechnet wird in Scheiben: Vorhersage je Takt ein paar Kreuzungen, je Wagen und Aufruf hoechstens zwei Wege.
const Denken := preload("res://scripts/life/police_denken.gd")
const Funk := preload("res://scripts/life/police_funk.gd")
const Netz := preload("res://scripts/life/police_netz.gd")
const Wagen := preload("res://scripts/life/police_wagen.gd")
const LUECKE := {locker = 2.6, normal = 2.1, hart = 1.75}      ## so breit bleibt die Luecke an einer Sperre (Lenker 0,75 m)
const SPERRE_ZEIT := 24.0
var pol: Node3D; var netz: Netz; var d := Denken.new(); var funk := Funk.new()
var rolle := {}                                 ## Wagen-Nr -> {r, seit, n, ort, ri, k, zettel, wartet, sperre, bis}
var vf := 12.0                                  ## Tempo, mit dem der Fluechtende unterwegs ist (gemittelt)
var _t := 0.0; var _t_vor := 0.0; var _t_rolle := 0.0; var _t_such := 0.0; var _t_hoer := 0.0; var _art := 0
var zahl := {sperren = 0, abgefangen = 0, gehoert = 0}

func _init(p: Node3D) -> void: pol = p; netz = p.netz; d.setup(netz)
func beginn() -> void: _nach_t = _t; rolle.clear(); d.neuer_mensch(); vf = 12.0; _t_vor = 0.0; _t_rolle = 0.0; _art = 0
func ende() -> void: for w: Wagen in pol.wagen: loesen(w); rolle.clear(); d.vergessen()
func loesen(w: Wagen) -> void: w.loesen(); w.set_meta("wartet", false); w.tempo_max = 99.0
func rolle_von(w: Wagen) -> String: return str((rolle.get(w.nr, {}) as Dictionary).get("r", "dran"))
func strasse() -> String: return d.name_bei(pol.letzte.pos, (pol.letzte.vel as Vector2).normalized())
func sage(topf: String, w: Wagen, sek := 4.0, ort := "", muss := false) -> void:
	if pol._t - pol._funk_t < (2.5 if muss else 6.0): return
	if pol.fuss and Funk.T.has(topf + "_fuss"): topf += "_fuss"
	pol._funk_t = pol._t; pol.funkton(); var ve: Vector2 = pol.letzte.vel; Events.say.emit("Funk", funk.hole(topf, w.nr if w else 0, ort if ort != "" else strasse(), ve if ve.length() > 1.0 else Vector2(0, -1)), sek)

# ================================================================ Takt
func takt(b: Node3D, dt: float) -> void:
	_t += dt; _t_vor -= dt; _t_rolle -= dt; _t_such -= dt; _t_hoer -= dt; var suche: bool = pol.phase == pol.Ph.SUCHE
	var dran: bool = pol.sieht or pol.spur_heiss(); if dran: vf = lerpf(vf, maxf(7.0, (pol.letzte.vel as Vector2).length()), dt * 0.3)
	d.sperrt = not suche
	if not d.fertig: d.schritt(9)
	elif dran and _t_vor <= 0.0: _t_vor = 0.6; d.voraus(pol.letzte.pos, pol.letzte.vel); _wegart()
	if _t_rolle <= 0.0: _t_rolle = 0.8; _verteilen(b); _vorlassen(0.8)
	if suche and _t_such <= 0.0: _t_such = 0.5; for w: Wagen in pol.wagen: if w.sonder and not w.fern: d.abgesucht(w.mitte())
	if suche and _t_hoer <= 0.0: _t_hoer = 1.6; _horchen(b)

func _wegart() -> void:
	if d.wo.is_empty(): return
	var a: int = (d.wo.k as Denken.Kante).art
	if a != _art: _art = a; if a >= 2 and not pol.fuss: sage("feld" if a == 2 else "fussweg", pol._erster, 4.0)

## Wie viel besser ist das Kraftrad hier dran als ein Wagen (in Metern)? Feldweg: etwas. Fussweg oder Pfad: Da kommt sonst keiner hin
func krad_vorteil() -> float:
	if d.wo.is_empty(): return 0.0
	var k: Denken.Kante = d.wo.k; return 200.0 if not k.auto else 24.0 if k.art == 2 else 0.0

func suche_beginnt() -> void: d.neu_suchen(); d.voraus(pol.letzte.pos, pol.letzte.vel); for n in rolle: rolle[n].erase("n")
func gefunden() -> void: for n in rolle: if rolle[n].r == "suche": rolle[n].erase("n")

## Motor gehoert? Stehende und langsame Wagen hoeren besser, Haeuser daempfen. Danach wissen sie ungefaehr, wo er ist
func _horchen(b: Node3D) -> void:
	if b == null or pol.ausser_sicht < 3.0: return
	var m: Vector2 = pol._ort(b); var laut: float = pol.lautstaerke(b)
	for w: Wagen in pol.wagen:
		if not w.sonder or w.fern: continue
		var weit := 105.0 * laut * (1.0 if w.v < 4.0 else 0.6); var dd := w.mitte().distance_to(m)
		if dd > weit or dd > weit * 0.5 and not pol.freier_strahl(w, b): continue
		zahl.gehoert += 1; var fehl := Vector2.from_angle(randf() * TAU) * dd * 0.22; pol.letzte.pos = m + fehl; pol.letzte.vel = Vector2(b.st.velocity.x, b.st.velocity.z) * 0.7; pol.ausser_sicht = maxf(3.0, pol.ausser_sicht - 5.0)
		if d.fertig: d.neu_suchen(); d.voraus(pol.letzte.pos, pol.letzte.vel)
		sage("gehoert", w); return

## Verstaerkung kommt ihm entgegen: Kreuzungen auf seinem Weg, 230 bis 620 m voraus, die wahrscheinlichste zuerst
func entgegen() -> Array:
	var l: Array = []; for x in d.zweige: if x.voraus and x.auto and x.d > 230.0 and x.d < 620.0 and x.p > 0.05 and x.ort.distance_to(pol.letzte.pos) > 190.0: l.append(x)
	l.sort_custom(func(p: Denken.Zweig, q: Denken.Zweig) -> bool: return p.p > q.p); return l.slice(0, 6)

# ================================================================ Rollen
func _neu(w: Wagen, r: String) -> void:
	var alt: Dictionary = rolle.get(w.nr, {})
	if alt.get("r", "") == r: return
	if w.steht_quer or bool(w.get_meta("wartet", false)): loesen(w)
	rolle[w.nr] = {r = r, seit = _t, zettel = {}}; w.set_meta("rolle", r)

func _verteilen(b: Node3D) -> void:
	var l: Array[Wagen] = []
	for w: Wagen in pol.wagen: if w.sonder and not w.fern: l.append(w)
	if pol.phase == pol.Ph.VERFOLGUNG: _nachruecken(l)
	if pol.phase == pol.Ph.SUCHE: for w in l: _neu(w, "suche")
	else:
		var m: Vector2 = pol.letzte.pos; var ve: Vector2 = pol.letzte.vel; var zweiter: Wagen = null; var weit: Wagen = null; var rest: Array[Wagen] = []
		for w in l:
			if w == pol._erster: _neu(w, "dran"); continue
			if w.steht_quer or not w.quer.is_empty(): continue
			rest.append(w); var rel := m - w.mitte()
			if w.ueber != 0 and rel.length() < 45.0 and w.h.dot(rel) > 0.0 and (ve.length() < 2.0 or w.h.dot(ve) > 0.0) and (zweiter == null or rel.length() < (m - zweiter.mitte()).length()): zweiter = w
		if zweiter: _neu(zweiter, "zweiter"); rest.erase(zweiter)
		if pol.stufe >= 4 and rest.size() >= 2: for w in rest: if not w.krad: if weit == null or w.mitte().distance_to(m) > weit.mitte().distance_to(m): weit = w
		if weit and weit.mitte().distance_to(m) < 60.0: weit = null                        # wer dicht dran ist, bleibt dran
		for w in rest: _neu(w, "aussen" if w == weit or rolle_von(w) == "aussen" and pol.stufe >= 4 and weit == null and w.mitte().distance_to(m) > 60.0 else "vorn")

## Weit abgehaengt und von niemandem zu sehen: Statt hinterherzufahren kommt der naechste Wagen aus der Richtung, in die er flieht (hoechstens alle 16 s einer)
var _nach_t := -99.0
func _nachruecken(l: Array[Wagen]) -> void:
	if pol.fuss or _t - _nach_t < 16.0 or not (pol.sieht or pol.spur_heiss()) or d.zweige.is_empty(): return
	for w in l:
		if w == pol._erster or w.steht_quer or float(w.get_meta("abstand")) < 390.0 or pol._sichtbar(w.mitte(), true): continue
		if entgegen().is_empty(): return
		_nach_t = _t; loesen(w); rolle.erase(w.nr); l.erase(w); pol._frei_aufsetzen(w); zahl.nachgerueckt = int(zahl.get("nachgerueckt", 0)) + 1; return

## Zwei Streifen stehen sich auf einer engen Strasse gegenueber: Eine dreht um und sucht sich ein anderes Ziel, die andere macht ihr Platz
var _nase := 0.0
func _vorlassen(dt: float) -> void:
	for i in pol.wagen.size():
		for j in range(i + 1, pol.wagen.size()):
			var x: Wagen = pol.wagen[i]; var y: Wagen = pol.wagen[j]
			if not x.sonder or not y.sonder or x.fern or y.fern or x.krad or y.krad or x.steht_quer or y.steht_quer or x.wendet != 0 or y.wendet != 0 or absf(x.v) > 2.2 or absf(y.v) > 2.2: continue
			var rel := y.mitte() - x.mitte(); if rel.length() > 17.0 or x.h.dot(y.h) > -0.4 or x.h.dot(rel) < 0.0 or y.h.dot(rel) > 0.0: continue
			_nase += dt; if _nase < 2.0: return
			_nase = 0.0; if y == pol._erster: var z := x; x = y; y = z
			var ro: Dictionary = rolle.get(y.nr, {}); if ro.is_empty(): return
			loesen(y); for s: String in ["n", "bis", "platz", "steht_bis"]: ro.erase(s)
			ro.kehrt = _t + 3.0; pol._umdrehen(y); x._versuche = 0; x.rueck = 1.6 if x._platz_hinten() else 0.0; zahl.vorgelassen = int(zahl.get("vorgelassen", 0)) + 1; return
	_nase = maxf(0.0, _nase - dt)

func _belegt(w: Wagen) -> Array:
	var o: Array = []; for n in rolle: if n != w.nr and rolle[n].has("n"): o.append(rolle[n].ort)
	return o
func _vmax(w: Wagen) -> float: return pol.hw.ort if netz.innerorts(w.mitte()) else pol.hw.land

## 5-mal je Sekunde und Wagen. true = der Wagen hat ein eigenes Ziel, false = police.gd soll ihn direkt zum Moped schicken
func fuehren(w: Wagen, b: Node3D) -> bool:
	if pol.phase == pol.Ph.VERFOLGUNG and _davor(w, pol._ort(b)):
		if rolle.has(w.nr): for x: String in ["n", "platz", "bis", "kehrt"]: rolle[w.nr].erase(x)
		return true
	if not rolle.has(w.nr): return false
	var ro: Dictionary = rolle[w.nr]
	if w.zu: w.zu = false; ro.erase("n"); ro.erase("platz"); ro.erase("bis"); ro.kehrt = _t + 3.0; w.tempo_max = 99.0; pol._umdrehen(w); return true          # hier geht es nicht durch: umdrehen, anderer Weg
	if ro.has("kehrt"):
		if _t < float(ro.kehrt) or w.wendet != 0 and _t < float(ro.kehrt) + 12.0: w.folge = {}; w.stil = pol.stil_jagd(w); w.tempo_max = 9.0; return true
		ro.erase("kehrt"); w.tempo_max = 99.0
	match str(ro.r):
		"vorn", "aussen": return _vorn(w, b, ro)
		"suche": return _suche(w, ro)
	return false

## Zu einer Kreuzung fahren; "vor" Meter davor bleibt er stehen. Lange Wege werden in Stuecken gebaut
func _zu(w: Wagen, ro: Dictionary, vor: int, anhang := PackedInt64Array()) -> void:
	var nz: Netz = w.netz
	if ro.get("lin") == w.linie and w.linie != null and (bool(ro.ganz) or w.rest() > 90.0): return
	if d.fahrzeit(w, ro.n, 30.0) > 900.0:                         # kein Weg dorthin: nicht noch einmal aussuchen
		if not ro.has("nie"): ro.nie = {}
		ro.nie[ro.n] = true; ro.erase("n"); return
	var ids := d.weg_; if ids.size() < 2: ids.append_array(nz.geradeaus(w.linie.ids[0] if w.linie else ids[0], ids[0], 20.0, true)); if ids.size() < 2: ro.erase("n"); return
	var kurz := PackedInt64Array([ids[0]]); var m := -minf(Geo.node_pos(ids[0]).distance_to(Geo.node_pos(ids[1])), Geo.node_pos(ids[0]).distance_to(w.mitte())); ro.ganz = true
	for i in range(1, ids.size()):
		m += Geo.node_pos(ids[i - 1]).distance_to(Geo.node_pos(ids[i])); kurz.append(ids[i])
		if m > 230.0 and i < ids.size() - 1: ro.ganz = false; break
	if ro.ganz: kurz.append_array(anhang)
	var l := nz.linie(kurz, true); if ro.ganz and vor > 0: l = Netz.stutze(l, vor)
	if l.n() < 4: ro.lin = w.linie; return
	ro.lin = w.linie if w.neue_linie(l) else null

# ---------------------------------------------------------------- Abschneiden und Sperren
func _vorn(w: Wagen, b: Node3D, ro: Dictionary) -> bool:
	var m: Vector2 = pol.letzte.pos; var rel := m - w.mitte(); w.folge = {}
	if w.steht_quer: return _in_sperre(w, ro, m)
	if not w.quer.is_empty(): return true
	w.stil = pol.stil_jagd(w)
	if not ro.has("n"):
		if d.zweige.is_empty() or _t < float(ro.get("pause", 0.0)): return ro.get("lin") != null and w.rest() > 30.0
		var weit: bool = ro.r == "aussen"
		if not d.abfangen(w, ro.zettel, vf, _vmax(w), _belegt(w), 320.0 if weit else 70.0, 950.0 if weit else 480.0): return w.rest() > 30.0
		var x: Denken.Zweig = ro.zettel.get("best"); ro.zettel = {}
		if x == null: ro.pause = _t + 2.4; ro.erase("lin"); return false                # nichts erreichbar: erst einmal hinterher
		ro.n = x.n; ro.ort = x.ort; ro.ri = x.ri; ro.k = x.k; ro.p = x.p; ro.erase("lin"); ro.erase("platz"); ro.pruef = _t + 1.5; zahl.abgefangen += 1; loesen(w)
		if _t - float(ro.seit) < 3.0: sage("aussen" if weit else "abfangen", w, 4.0, d.strassenname(x.n))
	# Stimmt die Vermutung noch?
	if _t > float(ro.pruef):
		ro.pruef = _t + 1.0; var da: Denken.Zweig = null
		for x in d.zweige: if x.n == ro.n: da = x; break
		if da == null or not da.voraus or da.p < float(ro.p) * 0.3 or da.d < 8.0 and rel.length() > 60.0: ro.erase("n"); loesen(w); return true
		ro.p = maxf(float(ro.p) * 0.9, da.p); ro.ri = da.ri; ro.k = da.k
	if pol.sieht and rel.length() < 34.0 and bool(w.get_meta("sieht")): ro.erase("n"); loesen(w); ro.pause = _t + 5.0; return false        # da ist er: raus aus der Seitenstrasse und dran
	var weg: float = w.mitte().distance_to(ro.ort)
	if pol.stufe >= 4 and not w.krad and not ro.has("platz") and weg < 90.0: ro.platz = _sperrplatz(w, ro); if not (ro.platz as Dictionary).is_empty(): ro.erase("lin")
	var pl: Dictionary = ro.get("platz", {})
	if not pl.is_empty():
		if m.distance_to(pl.ort) < 30.0 and pol.sieht: ro.platz = {}; ro.erase("lin"); return true                          # zu spaet zum Querstellen
		_zu(w, ro, 0, pl.ids); var dd: float = w.mitte().distance_to(pl.ort)
		if (dd < maxf(5.0, w.v * w.v / 9.0 + 2.5) or dd < 9.0 and w.v < 0.5) and w.v < 13.0 and w.h.dot(pl.ort - w.mitte()) > 0.0:
			if w.quer_an(pl.ort, pl.h): ro.bis = _t + SPERRE_ZEIT; w.set_meta("wartet", true); zahl.sperren += 1; sage("sperre", w, 3.5, (ro.k as Denken.Kante).name)
			else: ro.platz = {}; ro.erase("lin")
		elif w.rest() < 4.0 and absf(w.v) < 0.3: ro.platz = {}; ro.erase("lin")                              # Ende der Linie und doch nicht dort
		elif dd < 26.0: w.tempo_max = maxf(6.0, dd * 0.75)
		return true
	_zu(w, ro, 9); var steht: bool = bool(ro.get("ganz", false)) and w.rest() < 3.5; w.set_meta("wartet", steht)
	if steht and not ro.has("bis"): ro.bis = _t + 14.0
	if steht and _t > float(ro.bis): ro.erase("n"); ro.erase("bis"); loesen(w)
	return true

## Faehrt eine Streife ohnehin schon vor ihm her, bleibt sie davor und wird langsamer. Hinten haengt die naechste dran: So sitzt er fest, wenn er nicht ausweicht
func _davor(w: Wagen, m: Vector2) -> bool:
	var ve: Vector2 = pol.letzte.vel; var sp := ve.length(); var rel := w.mitte() - m
	if not pol.sieht or pol._jagd_t < float(pol.hw.davor) or w.wendet != 0 or w.steht_quer or not w.quer.is_empty() or w.ueber in [1, 2] or sp < 1.5 and w.ueber != 3: return false
	if w.ueber == 0:
		var weg := rel.length(); if w._ue_pause > 0.0 or weg < 6.0 or weg > 50.0 or rel.dot(w.h) < 0.75 * weg or rel.dot(ve) < 0.75 * weg * sp or ve.dot(w.h) < 0.6 * sp or w._ue_breite(w.s) < w.UE_BREIT: return false          # auch in einer Kurve
		for x: Wagen in pol.wagen:
			if x == w or x.ueber == 0: continue
			if x.ueber > 1 or (x.mitte() - m).dot(ve) > -3.0 * sp: return false
			x.ueber = 0; x._ue_pause = 6.0          # der hinten braucht nicht mehr vorbei
	w.folge = {pos = m, vel = ve, ab = 6.0, vorbei = true}; w.stil = pol.stil_jagd(w); w.set_meta("wartet", false); w.tempo_max = 99.0
	if w.rest() < 45.0: pol._weiter(w, true)
	if w.ueber == 0: w.davor_an(); sage("davor", w, 3.5)
	return true

func _in_sperre(w: Wagen, ro: Dictionary, m: Vector2) -> bool:
	var rel := m - w.mitte(); var ri: Vector2 = ro.get("ri", Vector2.ZERO)
	var vorbei: bool = pol.sieht and rel.length() < 90.0 and (rel.dot(ri) > 7.0 or rel.length() > 26.0 and (pol.letzte.vel as Vector2).dot(rel) > 4.0)
	if vorbei or _t > float(ro.get("bis", 0.0)): ro.erase("n"); ro.erase("bis"); ro.erase("platz"); ro.pause = _t + (3.0 if vorbei else 0.0); loesen(w); return not vorbei
	return true

## Eine Stelle auf seinem Weg kurz vor der Kreuzung, an der ein querstehender Wagen die Strasse bis auf eine Luecke zumacht. {} = keine
func _sperrplatz(w: Wagen, ro: Dictionary) -> Dictionary:
	var k: Denken.Kante = ro.k
	if not k.auto or k.l < 34.0 or k.w < 2.9: return {}
	var ids := k.ids.duplicate(); if k.b == int(ro.n): ids.reverse()
	if ids[0] != int(ro.n): return {}
	var s := 0.0; var naechst := 11.0; var best := {}; var bw := -1e9; var ho := k.w * 0.5; var lu: float = LUECKE.get(pol.haerte, 2.1); var raum := pol.get_world_3d().direct_space_state
	for i in ids.size() - 1:
		var a := Geo.node_pos(ids[i]); var e := Geo.node_pos(ids[i + 1]); var l := a.distance_to(e); if l < 0.1: continue
		var r := (e - a) / l; var nn := Vector2(-r.y, r.x)
		while naechst < s + l and naechst < 42.0:
			var q := a + r * (naechst - s); var y := netz._y(q.x, q.y) + 0.75; var frei := [0.0, 0.0]
			for j in 2:
				var n2 := nn if j == 0 else -nn; var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, y, q.y), Vector3(q.x + n2.x * (ho + 3.0), y + 0.1, q.y + n2.y * (ho + 3.0)), 2); var tr := raum.intersect_ray(ray); frei[j] = Vector2(tr.position.x, tr.position.z).distance_to(q) if not tr.is_empty() else ho + 3.0
			var F: float = frei[0] + frei[1]; var P := minf(4.75, F - lu); naechst += 6.0
			if P < 2.05: continue
			var phi := 1.45
			while phi > 0.15 and 4.68 * sin(phi) + 1.88 * cos(phi) > P: phi -= 0.06
			var seite := 1.0 if (int(q.x) + int(q.y)) % 2 == 0 else -1.0; var P2 := 4.68 * sin(phi) + 1.88 * cos(phi); var mitte := 0.0
			var wand: float = frei[0] if seite > 0.0 else frei[1]                                          # auf dieser Seite steht er dicht am Rand, gegenueber ist die Luecke
			var rad := w.RADSTAND * 0.5 * sin(phi) + (w.SPUR + 0.06) * cos(phi) + 0.12; if rad > ho: continue          # auch quer stehen alle Raeder auf der Fahrbahn, nur Schnauze und Heck ragen darueber
			var m0 := minf(minf(wand - 0.3, ho + 0.9) - P2 * 0.5, ho - rad); mitte = seite * m0; var ort := q + nn * mitte; var g := P2 / F - absf(F - P2 - lu) * 0.08 - naechst * 0.004
			var lue := (F - wand) + m0 - P2 * 0.5; if lue < 1.9: continue                        # auf der offenen Seite kommt ein Lenker noch durch
			if g > bw: bw = g; best = {ort = ort, h = r.rotated(phi * seite), ids = ids.slice(1, i + 4), luecke = lue}
		s += l
	if best.is_empty(): return {}
	pol._umfeld(w, best.ort)
	return best if w._pruef(best.ort, 1.0) == null else {}

# ---------------------------------------------------------------- Suchen
func _suche(w: Wagen, ro: Dictionary) -> bool:
	w.folge = {}; w.stil = pol.stil_jagd(w) if pol.ausser_sicht < 9.0 or ro.has("n") and w.mitte().distance_to(ro.ort) > 120.0 else Wagen.STIL.suche;          # schnell hin, dort langsam schauen
	w.tempo_max = 99.0; if w.steht_quer: loesen(w)
	if ro.has("steht_bis"):
		if _t < float(ro.steht_bis): w.set_meta("wartet", true); w.tempo_max = 0.0; return true
		ro.erase("steht_bis"); w.set_meta("wartet", false); ro.erase("n")
	if ro.has("n") and w.mitte().distance_to(ro.ort) < 15.0:
		var loch := d.schlupfloch(ro.n)
		if loch != Vector2.ZERO and _t - float(ro.get("stand", -99.0)) > 12.0: ro.stand = _t; ro.steht_bis = _t + randf_range(4.0, 8.0); sage("warte", w, 3.5, d.strassenname(ro.n)); return true
		ro.erase("n")
	if not ro.has("n"):
		if not d.fertig: return w.rest() > 25.0
		var x := d.suchziel(w, pol.ausser_sicht, 3.0 if w == pol._erster else 8.5, _belegt(w), ro.get("nie", {}))          # die erste bleibt in der Naehe, wo er verschwunden ist, die anderen suchen weiter aussen
		if x == null: d.neu_suchen(); ro.erase("nie"); return false
		ro.n = x.n; ro.ort = x.ort; ro.erase("lin"); if randf() < 0.4: sage("suche", w, 3.5, d.strassenname(x.n))
	_zu(w, ro, 0, PackedInt64Array()); return ro.has("n")
