extends Node
## SPIELMODI im Netz. Der Gastgeber ist Schiedsrichter, alle anderen melden nur, was sie geschafft haben.
##   frei · rennen (Strecken aus missions/kurse.gd, gemeinsamer Countdown) · wheelie (laengster in 3 Minuten) · fangen (4 Minuten, wer am Ende am kuerzesten Faenger war)
##   Gastgeberwechsel: erbe() = der Neue macht aus dem letzten Stand weiter · meiner() -> Dictionary, was ich selbst schon geschafft habe · nachtrag(nr, d) · wieder_da(info)
##   Gastgeber: starte(art, kurs := "") -> bool · beende() · wert(id, d) · takt(dt)     Alle: an(d) = Nachricht vom Gastgeber
signal geaendert
const Kurse := preload("res://scripts/missions/kurse.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Tor := preload("res://scripts/missions/tor.gd")
const Paket := preload("res://scripts/net/paket.gd")
const NAMEN := {frei = "Freie Fahrt", rennen = "Rennen", wheelie = "Wheelie-Battle", fangen = "Fangen"}
const TEXT := {wheelie = "Der längste Wheelie in 3 Minuten gewinnt.", fangen = "Der Fänger muss andere berühren. Wer am kürzesten Fänger war, gewinnt."}
const DAUER := {wheelie = 180.0, fangen = 240.0}
const COUNTDOWN := 6.0
const PREIS := [40, 25, 15, 10]
var net: Node
var art := "frei"; var kurs := ""; var phase := "aus"        ## aus | vorlauf | lauf | ende
var t := 0.0                                                 ## < 0 Countdown
var werte := {}                                              ## id -> {tor, zeit, fertig, m, faenger_s}
var faenger := 0
var platz := 0
var _tor := 0; var _i := 0; var _alt := Vector2.INF; var _tore: Array = []; var _hud := {}; var _hud_t := 0.0; var _zahl := 9; var _send_t := 0.0; var _best := 0.0; var _live := 0.0; var _sperre := 0.0; var _ende_t := 0.0; var _tafel: Array = []; var _erste := -1.0; var _wbest := 0.0; var _reihe: Array = []; var _meld_t := 0.0

func _ready() -> void: Events.wheelie_live.connect(func(m: float, _s: float, _a: float) -> void: _live = m; if phase == "lauf" and art == "wheelie" and t > 0.0: _best = maxf(_best, m))
func laeuft() -> bool: return phase in ["vorlauf", "lauf"]
# ------------------------------------------------------------------ Gastgeber
func starte(a: String, k := "") -> bool:
	if not net.gastgeber or a not in NAMEN or a == "rennen" and not Kurse.KURSE.has(k): return false
	if a == "frei": beende(); return true
	var ids: Array = net.players.keys().filter(func(i: int) -> bool: return not net.players[i].get("fehlt", false))          # wer gerade keine Leitung hat, steht nicht am Start
	ids.sort(); if a == "fangen" and ids.size() < 2: Events.toast.emit("Zu wenige", "Fangen geht erst zu zweit.", "warn"); return false
	werte.clear(); for i: int in ids: werte[i] = {tor = 0, zeit = 0.0, fertig = false, m = 0.0, faenger_s = 0.0, neu = 0.0, t = 0.0}
	art = a; kurs = k; phase = "vorlauf"; t = -COUNTDOWN; _erste = -1.0; faenger = ids[randi() % ids.size()] if a == "fangen" else 0; net.an_alle({t = "modus", tu = "start", art = a, kurs = k, ms = int(COUNTDOWN * 1000.0), reihe = ids, faenger = faenger}); _los(ids); return true
func beende() -> void: if net.gastgeber: net.an_alle({t = "modus", tu = "aus"}); _aus()
func wert(id: int, d: Dictionary) -> void:                                                        ## Meldung eines Spielers, streng geprueft
	if not net.gastgeber or phase != "lauf" or not werte.has(id) or t < 0.0: return
	var w: Dictionary = werte[id]
	if art == "rennen":
		var s := Kurse.strecke(kurs); var i := int(Paket.zahl(d, "tor", 0, 99, -1)); if w.fertig or i != int(w.tor) or i >= s.tore.size(): return
		var wo: Vector3 = net.ort_von(id); var to: Dictionary = s.tore[i]; if wo != Vector3.INF and Vector2(wo.x, wo.z).distance_to(to.pos) > 90.0: return          # war gar nicht dort
		var vor: Vector2 = s.start if i == 0 else s.tore[i - 1].pos; if (t - float(w.t)) * 75.0 < vor.distance_to(to.pos) - 6.0: return                                  # schneller als 270 km/h
		w.tor = i + 1; w.t = t
		if w.tor >= s.tore.size(): w.fertig = true; var gem := Paket.zahl(d, "zeit", 0.0, 3600.0, t); w.zeit = gem if absf(gem - t) < 1.2 else t; if _erste < 0.0: _erste = t
	elif art == "wheelie":
		var m := Paket.zahl(d, "m", 0.0, 20000.0, 0.0); if m > float(w.m) and m <= t * 45.0 + 5.0: w.m = m
func takt(dt: float) -> void:
	if phase == "aus": return
	t += dt; if phase == "vorlauf" and t >= 0.0: phase = "lauf"; geaendert.emit()
	_eigen(dt)
	if not net.gastgeber: if phase == "ende": _ende_t -= dt; if _ende_t <= 0.0: _aus()
	if not net.gastgeber: return
	_sperre -= dt; _send_t -= dt
	for i: int in werte.keys(): if not net.players.has(i): werte.erase(i); if i == faenger and werte.size(): _fange(werte.keys()[0])
	if art == "fangen" and faenger > 0 and werte.has(faenger) and net.players[faenger].get("fehlt", false):          # der Faenger hat gerade keine Leitung: jemand anderes jagt weiter
		var da: Array = werte.keys().filter(func(i: int) -> bool: return not net.players[i].get("fehlt", false)); if da.size(): _fange(da[randi() % da.size()])
	if phase == "lauf":
		if art == "fangen" and werte.has(faenger):
			werte[faenger].faenger_s += dt; var o: Vector3 = net.ort_von(faenger)
			if _sperre <= 0.0 and o != Vector3.INF:
				for i: int in werte:
					var q: Vector3 = net.ort_von(i); if i == faenger or q == Vector3.INF or net.players[i].get("fehlt", false) or q.distance_to(o) > 3.2: continue
					_fange(i); break
		var alle: bool = art == "rennen" and _alle_da(); var um: bool = t > float(DAUER.get(art, 1e9)) or art == "rennen" and (_erste >= 0.0 and t > _erste + 60.0 or t > 900.0)
		if alle or um or werte.is_empty() or art == "fangen" and werte.size() < 2: _fertig()
		elif _send_t <= 0.0: _send_t = .5; var st := stand(); net.an_alle({t = "modus", tu = "stand", stand = st, zeit = snappedf(t, .01)}, false); _tafel = st
	elif phase == "ende": _ende_t -= dt; if _ende_t <= 0.0: _aus()
## Rennen vorbei? Wer keine Leitung hat, darf noch 10 s nach dem letzten im Ziel wiederkommen, laenger wartet niemand auf ihn
func _alle_da() -> bool:
	var offen := false; var letzter := -1.0
	for i: int in werte:
		if werte[i].fertig: letzter = maxf(letzter, werte[i].t); continue
		if not net.players[i].get("fehlt", false): return false
		offen = true
	return not offen or letzter >= 0.0 and t > letzter + 10.0
func _fange(i: int) -> void: faenger = i; _sperre = 4.0; net.an_alle({t = "modus", tu = "faenger", id = i}); _neuer_faenger(i)
## Der alte Gastgeber ist weg: Aus dem letzten Stand, den alle kennen (hoechstens eine halbe Sekunde alt), wird wieder eine volle Wertung. Uhr und Tore laufen bei jedem ohnehin weiter
func erbe() -> void:
	werte.clear(); _erste = -1.0; _sperre = 3.0; _send_t = 0.0; if not laeuft(): return
	for i: int in _reihe: if net.players.has(i): werte[i] = {tor = 0, zeit = 0.0, fertig = false, m = 0.0, faenger_s = 0.0, neu = 0.0, t = 0.0}
	for q: Array in _tafel:
		if not werte.has(q[0]): continue
		var w: Dictionary = werte[q[0]]; w.fertig = q[2]
		match art:
			"rennen":
				if q[2]: w.tor = 99; w.zeit = q[1]; _erste = q[1] if _erste < 0.0 else minf(_erste, q[1])
				else: w.tor = int(q[1])
			"wheelie": w.m = q[1]
			"fangen": w.faenger_s = q[1]
	nachtrag(net.ich, meiner()); if art == "fangen" and not werte.has(faenger) and werte.size(): _fange(werte.keys()[0])
## Was ich selbst weiss. Meldungen aus der Zeit ohne Gastgeber waeren sonst verloren
func meiner() -> Dictionary: return {tor = _tor, zeit = snappedf(_meld_t, .01), m = snappedf(_best, .1)} if laeuft() else {}
func nachtrag(nr: int, d: Dictionary) -> void:
	if phase != "lauf" or not werte.has(nr) or t < 0.0: return
	var w: Dictionary = werte[nr]
	if art == "wheelie": wert(nr, {m = d.get("m")})
	elif art == "rennen" and not w.fertig:
		var s := Kurse.strecke(kurs); var bis := mini(int(Paket.zahl(d, "tor", 0, 99, 0)), s.tore.size()); var war: int = w.tor; var weg := 0.0
		while int(w.tor) < bis:
			var i: int = w.tor; var vor: Vector2 = s.start if i == 0 else s.tore[i - 1].pos; weg += vor.distance_to(s.tore[i].pos); if weg > (t - float(w.t)) * 75.0 + 6.0: break
			w.tor = i + 1
		if int(w.tor) > war: w.t = t
		if w.tor >= s.tore.size(): w.fertig = true; var gem := Paket.zahl(d, "zeit", 0.0, 3600.0, t); w.zeit = gem if gem <= t + 1.2 and gem > 0.0 else t; _erste = w.zeit if _erste < 0.0 else minf(_erste, w.zeit)
## Wieder drin: Laeuft beim Gastgeber noch dasselbe Spiel? Sonst ist es fuer mich auch zu Ende
func wieder_da(x: Variant) -> void:
	var d: Dictionary = x if x is Dictionary else {}; if laeuft() and (d.get("art") != art or not d.get("phase") in ["vorlauf", "lauf"]): _aus()
func stand() -> Array:                                                                             ## sortiert: [[id, Wert, fertig], ...]
	var l := []; for i: int in werte: var w: Dictionary = werte[i]; l.append([i, snappedf(w.zeit if art == "rennen" and w.fertig else (float(w.tor) if art == "rennen" else (w.m if art == "wheelie" else w.faenger_s)), .01), w.fertig])
	var a := art; l.sort_custom(func(x: Array, y: Array) -> bool:
		if a == "rennen": return x[1] < y[1] if x[2] and y[2] else (x[2] if x[2] != y[2] else x[1] > y[1])
		return x[1] > y[1] if a == "wheelie" else x[1] < y[1])
	return l
func _fertig() -> void: var st := stand(); net.an_alle({t = "modus", tu = "ende", stand = st}); _ergebnis(st)
## Wer spaeter dazukommt, faehrt frei weiter und sieht den Stand
func fuer_neue() -> Dictionary: return {art = art, phase = phase}

# ------------------------------------------------------------------ Alle
func an(d: Dictionary) -> void:                                                                    ## Nachricht vom Gastgeber
	match Paket.wort(d, "tu", 10):
		"start":
			var a := Paket.wort(d, "art", 10); var k := Paket.wort(d, "kurs", 20); if a not in NAMEN or a == "frei" or a == "rennen" and not Kurse.KURSE.has(k) or not d.get("reihe") is Array: return
			var ids := []; for x: Variant in (d.reihe as Array).slice(0, 8): if x is float or x is int: ids.append(int(x))
			art = a; kurs = k; phase = "vorlauf"; t = -Paket.zahl(d, "ms", 0, 15000, 6000) * .001 + float(net.ping()) * .0005; faenger = int(Paket.zahl(d, "faenger", 0, 0x7fffffff, 0)); _los(ids)
		"stand": if phase == "lauf": _tafel = _pruef_stand(d.get("stand")); var z: float = Paket.zahl(d, "zeit", 0, 4000, t) + float(net.ping()) * .0005; if absf(z - t) > .35 and art != "rennen": t = z
		"faenger": if laeuft(): faenger = int(Paket.zahl(d, "id", 0, 0x7fffffff, 0)); _neuer_faenger(faenger)
		"ende": if phase != "aus": _ergebnis(_pruef_stand(d.get("stand")))
		"aus": _aus()
func _pruef_stand(x: Variant) -> Array:
	var l := []; if not x is Array: return l
	for q: Variant in (x as Array).slice(0, 8): if q is Array and q.size() == 3 and (q[0] is float or q[0] is int) and (q[1] is float or q[1] is int) and q[2] is bool and net.players.has(int(q[0])): l.append([int(q[0]), float(q[1]), q[2]])
	return l
func _los(ids: Array) -> void:
	_reihe = ids; _meld_t = 0.0; _tor = 0; _alt = Vector2.INF; _best = 0.0; _wbest = 0.0; _zahl = 9; _tafel = []; platz = 0; _tore_weg(); var p: Variant = Game.player; var mi := _miss()
	if mi and not mi.current.is_empty(): mi.abort()
	if art == "rennen":
		var s := Kurse.strecke(kurs); _i = Kurse.VORLAUF - 1; if is_instance_valid(p) and p.has_method("teleport"): var a := Kurse.aufstellung(s, maxi(0, ids.find(net.ich))); p.teleport(Vector3(a[0].x, Strecke.hoehe(a[0]), a[0].y), atan2(-a[1].x, -a[1].y))
		_tore_bauen()
	_hud = {id = "netz_" + art, titel = NAMEN[art], text = Kurse.info(kurs).name if art == "rennen" else TEXT[art], hinweis = "Gleich geht es los", typ = "netz", quelle = "netz", farbe = Color("#58b8ff"), symbol = "flagge" if art == "rennen" else ("blitz" if art == "wheelie" else "leute"), zeit_rest = -1.0, ziel = Vector2.INF, ziel_name = ""}
	if art == "rennen": var s2 := Kurse.strecke(kurs); _hud.schritte = s2.tore.size(); _hud.schritt = 0; _hud.strecke = (s2.pts as PackedVector2Array).duplicate()
	Events.mission_started.emit(_hud); _zeige("ansage", [NAMEN[art], str(_hud.text)]); if art == "fangen": _neuer_faenger(faenger)
	geaendert.emit()
func _neuer_faenger(i: int) -> void:
	net.rollen(i); var ich_: bool = i == net.ich; Events.toast.emit("Du bist der Fänger!" if ich_ else "%s ist der Fänger" % net.name_von(i), "Berühre jemanden, um die Rolle loszuwerden." if ich_ else "Weg hier!", "warn" if ich_ else "info")
func _miss() -> Node: return get_tree().get_first_node_in_group("missions") if is_inside_tree() else null
func _zeige(f: String, a := []) -> void: var mi := _miss(); if mi and mi.get("anzeige"): mi.anzeige.callv(f, a)
func _tore_weg() -> void:
	for x: Node in _tore: if is_instance_valid(x): x.queue_free()
	_tore.clear()
func _tore_bauen() -> void:
	var s := Kurse.strecke(kurs); if Game.world == null or DisplayServer.get_name() == "headless": return
	while _tore.size() < 2 and _tor + _tore.size() < s.tore.size(): var x := Tor.make(s.tore[_tor + _tore.size()], s.farbe); x.kraft = 1.0 if _tore.is_empty() else .28; add_child(x); _tore.append(x)
	if _tore.size(): _tore[0].kraft = 1.0
func _eigen(dt: float) -> void:
	if phase == "ende": return
	var n := ceili(-t); if t < 0.0 and n < _zahl and n <= 3: _zahl = n; _zeige("zahl", [str(n)])
	if t >= 0.0 and _zahl > 0: _zahl = 0; _zeige("zahl", ["LOS"])
	var p: Variant = Game.player; if not is_instance_valid(p): return
	var hier := Vector2(p.global_position.x, p.global_position.z); if _alt == Vector2.INF: _alt = hier
	if art == "rennen":
		var s := Kurse.strecke(kurs); _i = Kurse.naechster(s.pts, hier, _i); _hud.strecke = (s.pts as PackedVector2Array).slice(maxi(0, _i))          # Kopie, die Minikarte kuerzt sie
		if t < 0.0 and _i > Kurse.VORLAUF + 1: var a := Kurse.aufstellung(s, 0); p.teleport(Vector3(a[0].x, Strecke.hoehe(a[0]), a[0].y), atan2(-a[1].x, -a[1].y)); _i = Kurse.VORLAUF - 1; hier = a[0]; Events.toast.emit("Frühstart!", "Zurück auf Los.", "warn")
		elif t >= 0.0 and _tor < s.tore.size() and Kurse.durchfahren(s.tore[_tor], _alt, hier):
			_meld_t = t; net.melde_wert({tor = _tor, zeit = snappedf(t, .01)}); _tor += 1; _hud.schritt = _tor; if _tore.size(): _tore.pop_front().durchfahren()
			_tore_bauen(); _zeige("zwischen", [t, null, "Platz %d" % platz if platz > 0 else ""]); if _tor >= s.tore.size(): Events.toast.emit("Im Ziel!", "Warte auf die anderen.", "ok")
		if _tor < s.tore.size(): _hud.ziel = s.tore[_tor].pos; _hud.ziel_name = "Ziel" if _tor == s.tore.size() - 1 else "Tor %d" % (_tor + 1)
	elif art == "wheelie" and _best > _wbest + .5: _wbest = _best; net.melde_wert({m = snappedf(_best, .1)})
	_alt = hier; _hud_t -= dt
	if _hud_t <= 0.0:
		_hud_t = .15; platz = 0; for k in _tafel.size(): if _tafel[k][0] == net.ich: platz = k + 1
		if DAUER.has(art) and t >= 0.0: _hud.zeit_rest = maxf(0.0, DAUER[art] - t)
		var pl := "Platz %d von %d" % [platz, _tafel.size()] if platz > 0 else ""
		if t >= 0.0: _hud.hinweis = {rennen = pl if pl != "" else "Immer zwischen den Kegeln durch.", wheelie = "Dein bester: %d m" % int(_best) + (" · " + pl if pl != "" else ""), fangen = "Du bist der Fänger. Hol sie dir!" if faenger == net.ich else "%s fängt. Bleib weg!" % net.name_von(faenger)}[art]
		Events.mission_updated.emit(_hud)
func _ergebnis(st: Array) -> void:
	phase = "ende"; _ende_t = 9.0; _tafel = st; _tore_weg(); net.rollen(0); var pl := 0; for k in st.size(): if st[k][0] == net.ich: pl = k + 1
	_hud.titel_ende = "Vorbei!"; _hud.text_ende = "Platz %d von %d" % [pl, st.size()] if pl > 0 else ""; Events.mission_ended.emit(_hud, pl == 1); var geld := 0
	if pl > 0 and st.size() > 1 and not (art == "rennen" and not st[pl - 1][2]): geld = PREIS[mini(pl, 4) - 1]; var mi := _miss(); if mi and mi.has_method("zahle"): mi.zahle(geld, "%s im Netz" % NAMEN[art])
	net.zeige_ergebnis(art, st, geld); geaendert.emit()
func _aus() -> void:
	var war := phase; phase = "aus"; art = "frei"; kurs = ""; werte.clear(); _tafel = []; faenger = 0; _tore_weg(); net.rollen(0); if war in ["vorlauf", "lauf"]: Events.mission_ended.emit(_hud, false)
	geaendert.emit()
