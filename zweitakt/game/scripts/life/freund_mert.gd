extends "res://scripts/life/freund.gd"
## MERT. Steht abends und nachts mit seiner E Ride im Industriegebiet hinter dem McDonald's und behauptet, dass er jeden abzieht.
## F (auf dem Moped oder zu Fuß): Rennen. Tasten 1 bis 3 wählen einen kleinen Einsatz. Strecke, Fahrplan und Bewegung: life/mert_rennen.gd (var figur).
## Ablauf ph, der Gastgeber führt ihn (allein: man selbst):  da → linie (beide rollen hin) → lauf (Finger 3, 2, 1, LOS, Rennen) → ziel (er redet) → heim (fährt um den Block zurück) → da
##   Wünsche der Spieler: hallo {neu, siege} · rennen · bereit {w: Fahrplan} · frueh {n} · fertig {sieg, nr} · ab {grund}
##   Zustand an alle: {ph, nr = wer fährt, t = Sekunden in diesem Abschnitt, w, vor = Sekunden bis LOS}
## Wer gewonnen hat, entscheidet der Rechner des Spielers, der fährt (_ich). Geld, Siege, Nachrichten stehen in seinem Spielstand: fach() {getroffen, siege, nieder, folge, respekt, prahl, prahl_tag, geld_tag, geld_n}
## Verlieren kostet nur den Einsatz. Sturz, Polizei, Auftrag: zählt nicht. Wegfahren im Rennen: verloren.
const Rennen := preload("res://scripts/life/mert_rennen.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd"); const Strasse := preload("res://scripts/life/strasse_frei.gd")
const EINSATZ := [0, 10, 20]; const GELD_TAG := 3                              ## um Geld höchstens dreimal am Tag
const AB_UHR := 19.5; const BIS_UHR := 4.0; const NAH := 9.0; const FARBE := "#2d7a57"
const PH := ["da", "linie", "lauf", "ziel", "heim"]
const DABEI := "hlt_handy_cnc"                                               ## Geschenk nach dem fünften Sieg
var figur: Node3D; var ph := "da"; var nr := 0; var rennt := false            ## rennt = ich fahre gerade gegen ihn (für kern.frei())
var probe := {}                                                               ## nur Prüfstand: {uhr = immer da, polizei = true}
var _t := 0.0; var _w := PackedFloat32Array(); var _vor := 4.0; var _bereit := false; var _warte := 0.0; var _gesagt := false; var _erg := {}; var _hallo_t := 0.0; var _labern_t := 20.0
var _ich := ""; var _ich_t := 0.0; var _still := 0.0; var _von := Vector2.INF; var _s_alt := 0.0; var _frueh := 0; var _einsatz := 0; var _wahl := 0; var _gez := 0; var _hud := {}; var _hud_t := 0.0; var _marke: Node3D; var _plan := {}; var _zone := false; var _zone_k := ""; var _taste := false; var _tr := [false, false, false]; var _hilfe := false; var _gegruesst := false; var _post_t := -1.0; var _lohn_t := -1.0; var _nah_t := -1.0; var _pol_t := 0.0; var _letzt := -9.0; var _wach := -1.0
func bereit() -> void:
	saetze = SAETZE; figur = Rennen.new(); add_child(figur); figur.steht()
	Events.mission_started.connect(func(d: Dictionary) -> void: if _ich != "" and str(d.get("quelle", "")) != "mert": _schluss("ab", "auftrag"))

# ------------------------------------------------------------------ Wo und wann
func ort() -> Vector3: return figur.wo() if geladen and figur.fertig() else Rennen.raum(Rennen.PLATZ.x, Rennen.PLATZ.y)
func _abend() -> bool: var h: float = kern.stunde(); return h >= AB_UHR or h < BIS_UHR or probe.get("uhr", false)
func da() -> bool: return _abend() or ph != "da" or geladen and _abstand() < 80.0          # wird es hell, geht er erst, wenn keiner hinschaut
func _abstand() -> float: var p: Node3D = Game.ich(); return p.global_position.distance_to(ort()) if is_instance_valid(p) else 9999.0
## Auf der Karte erst, wenn man ihn kennt, und nur, wenn er da ist
func karte() -> Array:
	if not bool(fach().get("getroffen", false)) or not _abend(): return []
	var o := Rennen.punkt(Rennen.PLATZ.x, Rennen.PLATZ.y); return [{id = "mert", name = "Mert", art = "freund", symbol = "rennen", pos = o, farbe = Color("#3fae7c"), wichtig = false, reise = false, zone = ""}]
func laden() -> void:
	figur.zeig(true)
	match ph:
		"linie": figur.an_linie()
		"lauf", "ziel": figur.starten(_w, _t - _vor + (30.0 if ph == "ziel" else 0.0))
		_:
			if _abstand() < 110.0 and _t > 3.0: figur.kommt()
			else: figur.steht()
func entladen() -> void:
	_zu.aus(); _zone_weg(); _hilfe_weg(); figur.zeig(false); if _ich != "": _schluss("ab", "weg")
func aufraeumen() -> void:
	if _ich != "": _schluss("ab", "menue")
	_zu.aus(); _zone_weg(); ph = "da"; nr = 0; _t = 0.0; _ich = ""; rennt = false; _bereit = false; _gegruesst = false; _post_t = -1.0; _lohn_t = -1.0; figur.weg_damit()

# ------------------------------------------------------------------ Takt
func takt(dt: float) -> void:
	_t += dt; _hallo_t -= dt; if kern.fuehrt(): _fuehre(dt)
	_post(dt); if not geladen: return
	_strasse(dt); figur.takt(dt); _heimweg(); _nah(dt); if _ich != "": _fahrt(dt)
## Was zählt, bestimmt der Gastgeber
func _setze(p: String, mehr := {}) -> void: var d := {ph = p, nr = nr, t = 0.0}; d.merge(mehr, true); kern.zustand(wer, d)
func _fuehre(dt: float) -> void:
	var weg: bool = nr != 0 and not kern.spieler().has(nr)
	match ph:
		"da":
			_labern_t -= dt; var q: Dictionary = kern.naechster(ort())
			if q.d > 12.0: _labern_t = maxf(_labern_t, 14.0)
			elif _labern_t <= 0.0: _labern_t = randf_range(24.0, 45.0); sagt("geruecht" if randf() < .3 else "labern", 4.0)
		"linie":
			if weg or _t > 100.0: _setze("heim"); return
			if _bereit:
				_warte += dt; if _bahn_frei or not geladen or _warte > 5.0: _bereit = false; _setze("lauf", {w = _w, vor = Rennen.LOS_NACH + randf_range(0.0, .35)})
			elif figur.im_weg > 4.0 and geladen: figur.im_weg = 0.0; sagt("platz")
		"lauf":
			if weg or _t > _vor + 80.0: _setze("heim")
		"ziel":
			if not _gesagt and _t > 2.0 and (_t > 6.5 or kern.spieler().get(nr, Vector3.INF).distance_to(ort()) < 26.0): _gesagt = true; _rede_ziel()
			if _t > (16.0 if _gesagt else 22.0) or weg: _setze("heim")
		"heim":
			if figur.im_weg > 5.0 and geladen: figur.im_weg = 0.0; sagt("platz")
			if _t > (110.0 if geladen else 60.0) or _t > 6.0 and geladen and figur.fertig() and figur.art == Rennen.STEHT: nr = 0; _setze("da")
## Zeitgrenze für den Heimweg, auf jedem Rechner für sich: Schaut keiner hin, steht er nach einer Minute wieder an seinem Platz
func _heimweg() -> void:
	if figur.art != Rennen.HEIM or not ph in ["heim", "da"] or figur.unterwegs_t < 60.0: return
	if figur.unterwegs_t > 150.0 or not _gesehen(figur.st.transform.origin) and not _gesehen(Rennen.raum(Rennen.PLATZ.x, Rennen.PLATZ.y)): figur.steht()
func _gesehen(p: Vector3) -> bool:
	var i: Node3D = Game.ich(); if is_instance_valid(i) and i.global_position.distance_to(p) < 35.0: return true
	var c := get_viewport().get_camera_3d(); return c != null and c.global_position.distance_to(p) < 160.0 and c.is_position_in_frustum(p + Vector3.UP)
func _rede_ziel() -> void:
	var l: Array = saetze.ausrede
	if _erg.get("fuenf", false): sagt("respekt", 5.0)
	elif _erg.get("sieg", false): kern.sag(wer, l[absi(int(_erg.get("i", 0))) % l.size()], 4.5)
	else: sagt("gewonnen_knapp" if _erg.get("knapp", false) else "gewonnen", 4.5)
func wunsch(s: int, a: String, x: Variant) -> void:
	var d: Dictionary = x if x is Dictionary else {}
	match a:
		"hallo":
			if ph != "da" or _hallo_t > 0.0: return
			_hallo_t = 9.0; _labern_t = randf_range(16.0, 28.0); sagt("gruss_neu" if d.get("neu", false) else "gruss_respekt" if d.get("respekt", false) else "gruss_fuehrt" if d.get("hinten", false) else "gruss", 4.5); figur.geste("winken")
		"rennen":
			if ph == "da": nr = s; _bereit = false; _setze("linie"); sagt("an", 3.5)
		"bereit":
			if ph != "linie" or s != nr or _bereit or not d.get("w") is Array and not d.get("w") is PackedFloat32Array or d.w.size() < 10 or d.w.size() > 240: return
			var o := PackedFloat32Array()
			for q: Variant in d.w: if (q is float or q is int) and is_finite(float(q)): o.append(clampf(float(q), 0.0, 220.0))
			_w = o; _bereit = true; _warte = 0.0
		"frueh":
			if ph == "lauf" and s == nr: _bereit = false; _setze("linie"); sagt("frueh", 3.0)
		"fertig":
			if ph == "lauf" and s == nr: _erg = d; _gesagt = false; _setze("ziel")
		"ab":
			if s != nr or not ph in ["linie", "lauf"]: return
			var g := "ab_" + str(d.get("grund", "")); if saetze.has(g): sagt(g, 4.0)
			_setze("heim")
func zustand() -> Dictionary: return {} if ph == "da" else {ph = ph, nr = nr, t = _t, w = _w, vor = _vor}
func nimm(d: Dictionary) -> void:
	var p := str(d.get("ph", "da")); if not p in PH: return
	var ich: bool = int(d.get("nr", 0)) == kern.netz.ich(); ph = p; nr = int(d.get("nr", 0)); _t = clampf(float(d.get("t", 0.0)), 0.0, 200.0)
	if d.get("w") is Array or d.get("w") is PackedFloat32Array: _w = PackedFloat32Array(d.w); _vor = clampf(float(d.get("vor", 4.0)), 1.0, 8.0)
	_zone_weg(); _hilfe_weg()
	if geladen:
		match ph:
			"linie": figur.hin()
			"lauf": figur.starten(_w, _t - _vor)
			"heim": figur.heim()
	if ich and _ich != "":
		match ph:
			"linie": _an_linie()
			"lauf": _ich = "start"; _ich_t = 0.0; _gez = 0; _von = _hier(); _marke_weg()
			"heim", "da": _schluss("ab", "")
	elif not ich and _ich == "frage": _ich = ""

# ------------------------------------------------------------------ Ansprechen
func _nah(dt: float) -> void:
	var p: Node3D = Game.ich(); if not is_instance_valid(p): return
	var e := _abstand(); var steht_er: bool = ph == "da" and figur.fertig() and figur.art == Rennen.STEHT; var fuss: bool = Game.zu_fuss(); var tempo: float = absf(p.st.speed) if p.get("st") != null else 0.0
	if steht_er and figur._fahrer(): figur.n.rider.blickziel = p
	if e > 40.0: _gegruesst = false
	elif e < NAH + 2.0 and steht_er and not _gegruesst and tempo < 7.0 and _ich == "":
		_gegruesst = true; var f := fach(); kern.wunsch(wer, "hallo", {neu = not bool(f.get("getroffen", false)), respekt = bool(f.get("respekt", false)), hinten = int(f.get("nieder", 0)) > int(f.get("siege", 0))}); kern.kennt(wer)
	var offen: bool = steht_er and e < NAH and _ich == "" and kern.frei(wer) and not _menue()
	if fuss:
		_zone_weg(); if offen != _hilfe: _hilfe = offen; kern.hilfe("Rennen gegen Mert" if offen else "", figur.steher, _annehmen, 2.6)
		_taste = true; return
	_hilfe_weg(); if not offen or tempo > 5.0 or p.st.crashed: _zone_weg(); return
	for i in 3:
		var a := "trick%d" % (i + 1); var an := InputMap.has_action(a) and Input.is_action_pressed(a); if an and not _tr[i]: _wahl = i; _klang("ui_klick")
		_tr[i] = an
	var k := "%d" % _wahl; if not _zone or k != _zone_k: _zone = true; _zone_k = k; Events.zone_entered.emit("mert", {name = "Mert", titel = _einsatz_text(), aktion = "Rennen gegen Mert", quelle = "mert"})
	var dr := InputMap.has_action("interagieren") and Input.is_action_pressed("interagieren"); var neu := dr and not _taste and not Game.f_belegt(); _taste = dr; if neu: _annehmen()
func _einsatz_text() -> String:
	var pad := Input.get_connected_joypads().size() > 0; var t := " / ".join(["trick1", "trick2", "trick3"].map(func(a: String) -> String: return Eingabe.label(a, pad))); return "%s  (ändern: %s)" % ["Ohne Einsatz" if EINSATZ[_wahl] == 0 else "Einsatz %d €" % EINSATZ[_wahl], t]
func _zone_weg() -> void: if _zone: _zone = false; Events.zone_left.emit("mert")
func _hilfe_weg() -> void: if _hilfe: _hilfe = false; kern.hilfe("", figur.steher, Callable())
func _menue() -> bool: var u := get_tree().get_first_node_in_group("ui"); return u != null and u.has_method("offen") and bool(u.offen())
func _polizei() -> bool:
	if probe.has("polizei"): return bool(probe.polizei)
	var m := get_tree().get_first_node_in_group("missions"); var po: Variant = m.polizei() if m and m.has_method("polizei") else null; return is_instance_valid(po) and po.has_method("aktiv") and bool(po.aktiv())
func _annehmen() -> void:
	if _ich != "" or ph != "da" or not kern.frei(wer): return
	if _polizei(): _hier_sagen("ab_polizei"); return
	var b: Node3D = Game.player; if not is_instance_valid(b): return
	if Game.zu_fuss() and b.global_position.distance_to(ort()) > 60.0: _hier_sagen("kein_moped"); return
	var f := fach(); _einsatz = EINSATZ[_wahl]; if int(f.get("geld_tag", 0)) != kern.tag(): f.geld_tag = kern.tag(); f.geld_n = 0
	if _einsatz > 0 and int(f.geld_n) >= GELD_TAG: _einsatz = 0; Events.toast.emit("Heute nur noch ohne Einsatz", "Dreimal um Geld am Tag reicht.", "info")
	elif _einsatz > int(Game.state.get("money", 0)): _einsatz = 0; Events.toast.emit("Ohne Einsatz", "Dafür hast du gerade zu wenig Geld.", "info")
	_ich = "frage"; _ich_t = 0.0; _frueh = 0; kern.wunsch(wer, "rennen", {})
func _hier_sagen(lage: String) -> void: kern.sag_hier(wer, kern.satz(wer, lage), 4.0)

# ------------------------------------------------------------------ Mein Rennen
func _hier() -> Vector2: var b: Node3D = Game.player; return Vector2(b.global_position.x, b.global_position.z) if is_instance_valid(b) else Vector2.INF
func _an_linie() -> void:
	var neu := _ich == "frage"; _ich = "linie"; _ich_t = 0.0; _still = 0.0; _los = false; rennt = true; _marke_setzen()
	if neu: _hud = {id = "mert", quelle = "mert", typ = "duell", name = "Rennen gegen Mert", titel = "Rennen gegen Mert", text = "", hinweis = "", farbe = Color(FARBE), symbol = "rennen", zeit_rest = -1.0}; _hud_schreib(); Events.mission_started.emit(_hud)
func _hud_schreib() -> void:
	var z := Rennen.punkt(Rennen.START + Rennen.LANG, Rennen.spieler_q()) if _ich == "renn" else Rennen.punkt(Rennen.START - Rennen.BUG, Rennen.spieler_q()); _hud.ziel = z; _hud.ziel_name = "Ziel" if _ich == "renn" else "Startlinie"
	var t := ""
	match _ich:
		"linie": t = "Hol dein Moped und stell dich an die Linie" if Game.zu_fuss() else "Kurz warten, da kommt noch ein Auto" if _still > .8 and not _bahn_frei else "Stell dich links neben Mert an die Linie"
		"start": t = "Warte auf das Zeichen"
		"renn":
			var d := _s_alt - Rennen.weg(_w, figur.los_t - figur.verlust); t = "Gleichauf" if absf(d) < .6 else "%d m vor Mert" % maxi(1, roundi(d)) if d > 0.0 else "%d m hinter Mert" % maxi(1, roundi(-d))
	_hud.hinweis = t; _hud.text = t
func _fahrt(dt: float) -> void:
	_ich_t += dt; var b: Node3D = Game.player; if not is_instance_valid(b): return
	if _ich == "frage":
		if _ich_t > 3.0: _ich = ""; _hier_sagen("besetzt")
		return
	var st: RefCounted = b.st; var l := Rennen.lage(_hier()); var vorn := l.x + Rennen.BUG - Rennen.START; var tempo := Vector3(st.velocity).length()
	_hud_t -= dt; if _hud_t <= 0.0: _hud_t = .15; _hud_schreib(); Events.mission_updated.emit(_hud)
	_pol_t -= dt; if _pol_t <= 0.0: _pol_t = .25; if _polizei(): _schluss("ab", "polizei"); return
	if not kern.frei(wer) and not probe.has("frei"): _schluss("ab", "auftrag"); return
	figur.gegner_q = l.y if _ich == "renn" and absf(vorn - Rennen.weg(_w, figur.los_t - figur.verlust)) < 3.0 else NAN
	match _ich:
		"linie":
			var gut: bool = not Game.zu_fuss() and not st.crashed and tempo < .8 and vorn > -2.4 and vorn < .45 and absf(l.y - Rennen.spieler_q()) < 1.45 and Vector2(-b.global_basis.z.x, -b.global_basis.z.z).normalized().dot(Rennen.vorn()) > .93 and figur.bereit()
			_still = _still + dt if gut else 0.0; if is_instance_valid(_marke): _marke.fuellung(clampf(_still / .6, 0.0, 1.0))
			if not gut: _los = false
			if _still > .6 and not _los and (_bahn_frei or _still > 30.0):          # erst, wenn keiner mehr kommt. Die 30 s sind nur dafür da, dass man nie ewig dasteht, wenn ein Wagen liegen bleibt
				_los = true
				var c: Dictionary = b.cfg if b.get("cfg") is Dictionary and not b.cfg.is_empty() else Game.config(); _plan = Rennen.plan(c, randi(), _luft()); kern.wunsch(wer, "bereit", {w = _plan.w})
			if _ich == "linie" and (_ich_t > 80.0 or l.distance_to(Rennen.lage(Rennen.punkt(Rennen.START, 0.0))) > 90.0): _schluss("ab", "zeit")
		"start":
			var z: float = figur.los_t; var k := 0
			for i in 3: if z >= Rennen.ZAEHLT[i] - Rennen.LOS_NACH: k = i + 1
			if k > _gez and z < 0.0: _gez = k; _zahl(["3", "2", "1"][k - 1]); _klang("ui_klick")
			if Game.zu_fuss(): _schluss("ab", "abgestiegen"); return
			if z < -.02 and (_hier().distance_to(_von) > 1.1 or tempo > 1.6):
				_frueh += 1; if _frueh >= 3: _schluss("ab", "frueh"); return
				_zahl("Zu früh"); _klang("ui_fehler"); _still = 0.0; kern.wunsch(wer, "frueh", {}); return
			if z >= 0.0: _ich = "renn"; _wach = -1.0; _s_alt = vorn; _zahl("LOS"); _klang("ui_erfolg"); _marke_ziel()
		"renn":
			if st.crashed: _schluss("ab", "sturz"); return
			var z: float = figur.los_t; var gegner := Rennen.weg(_w, z - figur.verlust); if _wach < 0.0 and float(st.throttle) > .3: _wach = z          # so schnell war er am Gas
			if vorn >= Rennen.LANG and _s_alt < Rennen.LANG and absf(l.y - Rennen.MITTE) < 6.0:
				var tf := z - dt * (vorn - Rennen.LANG) / maxf(vorn - _s_alt, .001); var tm: float = Rennen.fertig_t(_w) + figur.verlust; _s_alt = vorn; _ende(tf < tm, absf(tf - tm)); return
			if Game.zu_fuss() or absf(l.y - Rennen.MITTE) > 12.0 or vorn < -20.0 or vorn > Rennen.LANG + 12.0: _s_alt = vorn; _ende(false, 9.0, "weg"); return
			_s_alt = vorn; if gegner > Rennen.LANG and z > Rennen.fertig_t(_w) + figur.verlust + 7.0: _ende(false, z - Rennen.fertig_t(_w) - figur.verlust)
## Er stellt sich auf einen ein: Wer mit einem Moped weit vorn war, trifft ihn mit diesem Moped beim nächsten Mal schneller. Wer gut losfährt und trotzdem verliert oder oft hintereinander verliert, bekommt etwas mehr Luft
func _luft() -> float: var f := fach(); var k: Variant = f.get("kennt"); return minf(1.2, .22 * maxf(0.0, float(f.get("folge", 0)) - 1.0)) - (float(k.get(str(Game.state.get("current", "")), 0.0)) if k is Dictionary else 0.0)
func _merken(f: Dictionary, sieg: bool, diff: float) -> void:
	if not f.get("kennt") is Dictionary: f.kennt = {}
	var m := str(Game.state.get("current", "")); var a := float(f.kennt.get(m, 0.0)); f.kennt[m] = snappedf(clampf(a + (diff - .4) * .7, -1.2, 6.0) if sieg and diff > .8 else a if sieg else clampf(a - diff - .2, -1.2, 6.0) if _wach >= 0.0 and _wach < .6 else a * .6, .01)
func _ende(sieg: bool, diff: float, warum := "") -> void:
	var f := fach(); var s := "0,%d" % clampi(roundi(diff * 10.0), 1, 9) if diff < .95 else ("%.1f" % diff).replace(".", ","); var knapp := diff < .35
	if sieg: f.siege = int(f.get("siege", 0)) + 1; f.folge = 0
	else: f.nieder = int(f.get("nieder", 0)) + 1; f.folge = int(f.get("folge", 0)) + 1
	if warum == "": _merken(f, sieg, diff)
	var a := int(f.get("siege", 0)); var c := int(f.get("nieder", 0)); var text := ("%s Sekunden vor Mert." % s if sieg else "Mert war %s Sekunden schneller." % s) if warum == "" else "Du bist einfach weggefahren."
	if _einsatz > 0:
		f.geld_n = int(f.get("geld_n", 0)) + 1; var e := _einsatz if sieg else -mini(_einsatz, int(Game.state.get("money", 0))); _buche(e, "Rennen gegen Mert"); text += " %s €." % ("+%d" % e if e > 0 else "−%d" % -e)
	text += " Es steht %d zu %d." % [a, c]; var fuenf := sieg and a >= 5 and not bool(f.get("respekt", false)); if fuenf: f.respekt = true; _lohn_t = 5.5
	if sieg: f.prahl = 0; f.aus = 1; f.prahl_tag = kern.tag()
	else: f.prahl = 3; f.aus = 0; f.prahl_tag = kern.tag(); _post_t = randf_range(70.0, 130.0)
	_nah_t = 8.0; kern.wunsch(wer, "fertig", {sieg = sieg, knapp = knapp, fuenf = fuenf, i = a - 1}); _hud.titel_ende = "Gewonnen" if sieg else "Verloren"; _hud.text_ende = text; _fertig_ich(sieg); Game.save()
## art "ab": zählt nicht, der Einsatz bleibt
func _schluss(_a: String, grund: String) -> void:
	if _ich == "": return
	var war := _ich; var text: String = {polizei = "Die Polizei ist da. Das zählt nicht.", sturz = "Das zählt nicht. Der Einsatz bleibt bei dir.", zeit = "Mert wartet nicht mehr.", frueh = "Dreimal zu früh losgefahren.", auftrag = "Mach erst fertig, was du gerade tust.", abgestiegen = "Du bist abgestiegen."}.get(grund, "Es zählt nicht.")
	if war != "frage":
		_hud.titel_ende = "Rennen abgesagt"; _hud.text_ende = text; _hud.abgebrochen = true; _fertig_ich(false); if grund != "menue": Events.toast.emit("Rennen abgesagt", text, "info")
	_ich = ""; if grund != "" and grund != "menue": kern.wunsch(wer, "ab", {grund = grund})
func _fertig_ich(ok: bool) -> void: _ich = ""; rennt = false; figur.gegner_q = NAN; _marke_weg(); var h := _hud; _hud = {}; if not h.is_empty(): Events.mission_ended.emit(h, ok)
func _marke_weg() -> void: if is_instance_valid(_marke): _marke.queue_free(); _marke = null
func _marke_setzen(ziel := false) -> void:
	_marke_weg(); var q: Vector3 = Rennen.raum(Rennen.START + (Rennen.LANG if ziel else -Rennen.BUG), Rennen.MITTE if ziel else Rennen.spieler_q()); _marke = (load("res://scripts/jobs/marker.gd") as GDScript).make("rennen", Color(FARBE), "Ziel" if ziel else "Startlinie"); _marke.radius = 4.0 if ziel else 1.6; add_child(_marke); _marke.global_position = q
func _marke_ziel() -> void: _marke_setzen(true)
func _missionen() -> Node: return get_tree().get_first_node_in_group("missions") if is_inside_tree() else null
func _zahl(t: String) -> void:
	var m := _missionen()
	if m and is_instance_valid(m.get("anzeige")): m.anzeige.zahl(t)
	else: Events.toast.emit(t, "", "info")
func _klang(k: String) -> void: var s := get_tree().get_first_node_in_group("sfx") if is_inside_tree() else null; if s and s.has_method("play"): s.play(k)
func _buche(e: int, text: String) -> void:
	if e == 0: return
	var k := get_tree().get_first_node_in_group("konto")
	if k and k.has_method("buche"): k.buche(e, text, "wette")
	else: Game.add_money(e)

# ------------------------------------------------------------------ Straße frei halten
## Der Verkehr fährt auf jedem Rechner für sich, also hält auch jeder seine eigene Strecke frei, solange Mert an der Linie steht oder fährt:
## Neue Autos nehmen eine andere Straße (strasse_frei.gd), wer weit weg oder nicht zu sehen ist, verschwindet, wer zu sehen ist, darf wegfahren. So lange wartet der Start
var _zu := Strasse.new(); var _bahn_frei := true; var _strecke_leer := true; var _zu_t := 0.0; var _los := false
func _strasse(dt: float) -> void:
	if not ph in ["linie", "lauf"]:
		if not _zu.zu.is_empty(): _zu.aus()
		_zu_t = 0.0; _bahn_frei = true; return
	_zu_t -= dt; if _zu_t > 0.0: return
	_zu_t = .2; var l: Variant = Game.world.sys.get("life") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; if not is_instance_valid(l) or not l.has_method("autos"): _bahn_frei = true; return
	if _zu.zu.is_empty() and l.verkehr is Node:
		var p := PackedVector2Array(); for s in range(4, 206, 6): p.append(Rennen.punkt(s, Rennen.MITTE))
		_zu.an(l.verkehr, p, Rennen.vorn(), Rennen.START - 4.0)
	# Erst wenn die Strecke leer ist, wartet auch der Querverkehr. Frei ist sie für mich erst, wenn er in diesem Takt schon wartet: sonst kommt einer noch herüber, den keiner gefragt hat
	var halten := ph == "lauf" or _strecke_leer and (_still > .4 or _bereit); var ruhig: bool = _zu.takt(halten); _strecke_leer = _strasse_frei(l); _bahn_frei = _strecke_leer and ruhig and (halten or _ich != "linie")
func _strasse_frei(l: Node) -> bool:
	var frei := true; var leute: Array = kern.spieler().values()
	for a: Variant in (l.autos() as Array).duplicate():
		var q := Rennen.lage(Vector2(a.p.x, a.p.z)); if q.x < -14.0 or q.x > Rennen.HALT + 12.0 or absf(q.y - Rennen.MITTE) > 4.2: continue
		var e := INF; for p: Vector3 in leute: e = minf(e, p.distance_to(a.p))
		if e > (55.0 if a.v > .5 else 14.0) and not (l.verkehr._sichtbar(a.p) and e < 130.0): l.weg(a)
		elif q.x > Rennen.START - 4.0: frei = false
		elif (_still > .4 or ph == "lauf") and a.get("sperre") != null: a.sperre = maxf(a.sperre, .6)          # wartet hinter uns, statt sich an der Linie vorbeizudrängeln
	return frei

# ------------------------------------------------------------------ Danach: Belohnung und Handy
func _post(dt: float) -> void:
	var f := fach(); if not bool(f.get("getroffen", false)): return
	if _nah_t >= 0.0:          # wer nach dem Rennen einfach weiterfährt, hört ihn nicht mehr: dann schreibt er
		_nah_t -= dt
		if _abstand() < 30.0 and ph == "ziel" and _t > 2.0: _nah_t = -1.0
		elif _nah_t < 0.0: kern.handy(wer, kern.satz(wer, "post_weg"))
	if _lohn_t >= 0.0: _lohn_t -= dt; if _lohn_t < 0.0: _belohnen()
	if _ich != "": return
	if _post_t >= 0.0: _post_t -= dt; if _post_t < 0.0: _schreibe(f); return
	_letzt -= dt; if _letzt > 0.0: return
	_letzt = 5.0; var t: int = kern.tag(); var h: float = kern.stunde()
	if (int(f.get("prahl", 0)) > 0 or int(f.get("aus", 0)) > 0) and t != int(f.get("prahl_tag", t)) and h > 9.0 and h < 22.5 and kern.frei(wer) and randf() < .15: _schreibe(f)
func _schreibe(f: Dictionary) -> void:
	if not kern.frei(wer): _post_t = 20.0; return
	if int(f.get("prahl", 0)) > 0: f.prahl = int(f.prahl) - 1; kern.handy(wer, kern.satz(wer, "post_prahl" if int(f.prahl) > 0 else "post_prahl_ende"))
	elif int(f.get("aus", 0)) > 0: f.aus = 0; kern.handy(wer, kern.satz(wer, "post_respekt" if bool(f.get("respekt", false)) else "post_ausrede"))
	f.prahl_tag = kern.tag()
func _belohnen() -> void:
	_buche(40, "Von Mert"); var m := str(Game.state.get("current", "")); var text := "40 € und sein Respekt. Mehr geht nicht."; var ec := get_tree().get_first_node_in_group("economy")
	if ec and m != "" and not (ec.teil(DABEI) as Dictionary).is_empty() and not ec.besitzt(DABEI, m):
		if not Game.state.get("owned") is Dictionary: Game.state.owned = {}
		if not Game.state.owned.get(m) is Dictionary: Game.state.owned[m] = {}
		Game.state.owned[m][DABEI] = true; text = "40 € und ein Handyhalter mit Ladebuchse. Er liegt in deiner Werkstatt."; Events.bike_config_changed.emit()
	Events.toast.emit("Respekt von Mert", text, "epic"); Game.save()

# ------------------------------------------------------------------ Was er sagt
const SAETZE := {
	gruss_neu = ["Na, verfahren? Egal. Ich bin Mert und ich zieh jeden ab. Auch dich.", "Yo. Mert. Schnellster Typ hinterm Mäcces. Frag, wen du willst.", "Schickes Teil. Schade, dass es gleich hinter mir fährt. Ich bin Mert."],
	gruss = ["Da bist du ja wieder. Revanche?", "Ey, traust du dich oder willst du nur gucken?", "Ich hab grad geladen. Schlecht für dich.", "Mäcces kann warten. Erst fahren wir.", "Na? Heute schon verloren? Nein? Dann komm.", "Ich zieh dich ab, und du riechst nicht mal was. Elektro.", "Die Straße ist leer, ich bin da. Was fehlt noch? Du."],
	gruss_fuehrt = ["Oh, der Zweite ist da.", "Na, wieder Lust auf mein Rücklicht?", "Ich führ hier übrigens. Nur so.", "Kommst du zum Verlieren oder zum Zuschauen?", "Dein Platz ist da hinten. Kennst du ja."],
	gruss_respekt = ["Ey, da ist er. Der Einzige, der mich abzieht.", "Na, Chef. Noch eine Runde?", "Respekt, dass du noch gegen mich fährst. Mir reicht es langsam.", "Heute krieg ich dich. Ich hab die ganze Nacht geübt.", "Da kommt der Schnelle. Alle anderen hab ich heute schon abgezogen."],
	labern = ["Null auf fünfzig in ... egal, schneller als du.", "Hörst du das? Genau. Nichts. Das ist mein Motor.", "Gestern hab ich einen Golf abgezogen. Der hat geparkt, aber trotzdem.", "Die Strecke geht bis da vorne unter die Laterne. Wer zuerst da ist, hat recht.", "Tanken? Kenn ich nicht. Ich steck ein.", "Ich könnt mir jetzt 'n Burger holen. Oder dich abziehen. Beides unter einer Minute.", "Maxi sagt, er wär schneller. Maxi sagt viel.", "Lass den Motor ruhig warm laufen. Hilft dir eh nicht.", "Weißt du, was hinter mir ist? Alle.", "Ich steh hier nicht rum. Ich trainiere Warten.", "Fabian wollt auch mal mitfahren. Sein Hund war schneller."],
	geruecht = ["Kennst du Najib? Hinterm Mäcces, nachts. Frag einfach nach ihm.", "Wenn du mal was brauchst, was es im Laden nicht gibt: hinterm Mäcces, nachts, frag nach Najib.", "Najib hat Sachen, da träumt der Händler von. Musst halt nachts hinten rum gucken.", "Ich hab nix gesagt, aber: Mäcces, hintenrum, wenn es dunkel ist. Najib."],
	an = ["Na endlich. Ab an die Linie.", "Okay! Stell dich links neben mich.", "Läuft. Bis zur Laterne. Komm an die Linie.", "Du willst es echt wissen. Auf geht's.", "Gut. Aber nachher nicht weinen.", "Bei LOS geht's los. Vorher nicht, ich seh das."],
	platz = ["Ey, mach mal Platz!", "Ich muss da durch, Digga.", "Hallo? Du stehst im Weg."],
	frueh = ["Ey! Zu früh. Nochmal zurück.", "Drei, zwei, eins, DANN los. Nochmal.", "Nice try. Zurück an die Linie.", "Hast du's eilig? Nochmal."],
	ab_frueh = ["Dreimal zu früh. Lern erst zählen, dann reden wir.", "Ne, so wird das nix. Komm wieder, wenn du bis drei zählen kannst."],
	ab_weg = ["Hallo? Wo willst du hin?", "Okay, dann halt nicht."], ab_zeit = ["Ich wart doch nicht die ganze Nacht.", "Bis du an der Linie stehst, ist mein Akku leer. Von allein.", "Dann fahr ich halt alleine 'ne Runde."],
	ab_sturz = ["Alter! Alles heil? Das zählt nicht. Wir fahren nochmal.", "Uff. Geht's dir gut? Vergiss das Rennen.", "Das sah aus wie bei Maxi. Alles gut? Zählt nicht."], ab_abgestiegen = ["Zu Fuß? Echt jetzt?", "Laufen gilt nicht."], ab_auftrag = ["Mach du erst mal deinen Kram fertig.", "Du hast grad Stress, seh ich. Später dann."],
	ab_polizei = ["Polizei! Ich kenn dich nicht, du kennst mich nicht.", "Oh, Blaulicht. Ich fahr dann mal ganz normal nach Hause.", "Nicht jetzt. Die Streife ist da.", "Weg hier. Wir haben nur geparkt, klar?"],
	besetzt = ["Moment, ich zieh grad jemand anderen ab.", "Einer nach dem anderen. Gleich bist du dran."], kein_moped = ["Womit denn? Hol erst mal dein Moped.", "Zu Fuß zieh ich dich auch ab. Aber hol lieber dein Moped."],
	ausrede = ["Akku war nur halb voll. Zählt nicht.", "Ich war im Eco-Modus! Guck, da steht's.", "Gegenwind. Nur auf meiner Seite.", "Mein Reifen hat zu wenig Luft. Schon die ganze Woche.", "Ich hab dich gewinnen lassen. Bist ja neu hier.", "Da lag ein Stein. Oder ein Blatt. Irgendwas lag da.", "Ich musste niesen. Genau bei LOS.", "Mir ist kalt an den Fingern, da zieht der nicht richtig.", "Mein Handy hat vibriert. Voll abgelenkt.", "Zu viel Pommes. Zwei Kilo mehr, das merkst du.", "Die Laterne hat mich geblendet.", "Der Asphalt war auf deiner Seite glatter.", "Ich hab noch das Ladekabel im Rucksack. Weißt du, was das wiegt?", "Ich dachte, wir fahren bis zum Kreisel. Dann hätt ich gewonnen.", "Das war mein Warmfahren. Jetzt käm eigentlich das echte Rennen.", "Mein Helm ist zu groß. Der bremst.", "Vollmond. Da ist Elektro immer schwächer.", "Kindersicherung war noch drin.", "Da war eine Katze. Ich bremse für Katzen.", "Die App hat ein Update gemacht. Mitten im Rennen!", "Ich hatte Flip-Flops an. Fast.", "Du hast geguckt. Das macht mich nervös.", "Der Akku war zu warm. Vorhin war er zu kalt.", "Ich wollte sehen, wie dein Rücklicht aussieht. Ist okay."],
	gewonnen = ["Abgezogen! Hab ich's gesagt oder hab ich's gesagt?", "Hast du geschlafen? Nächstes Mal Gas geben.", "Leise und schneller. Tut weh, oder?", "Und das war noch nicht mal Sport-Modus.", "Schönes Moped. Von vorn seh ich das ja nie.", "Ich warte seit 'ner halben Stunde hier.", "Das erzähl ich jetzt jedem. Jedem.", "Willst du ein Foto von meinem Rücklicht? Als Andenken?"],
	gewonnen_knapp = ["Knapp? Knapp gibt's nicht. Gewonnen!", "Uh, fast. Aber halt nur fast.", "Du warst kurz neben mir. Schöner Moment für dich.", "Okay, das war eng. Sag das bloß keinem."],
	respekt = ["Fünfmal. Okay. Ich hab keine Ausrede mehr. Respekt, Mann!", "Weißt du was? Du bist einfach schneller. Hier, das hast du dir verdient."],
	post_prahl = ["Na, tut's noch weh?", "Hab grad Maxi erzählt, wie ich dich abgezogen hab. Er lacht immer noch.", "Kurze Frage: Wie ist es so hinter mir?", "Mein neuer Klingelton ist das Geräusch, wie du verlierst. Also Stille.", "Hab das Rennen nochmal im Kopf angeguckt. Ich gewinn wieder.", "Moin, Zweiter.", "Fabian weiß es jetzt auch. Und sein Hund.", "Ich überleg mir ein Schild: Hier hat Mert gewonnen."],
	post_prahl_ende = ["Okay, ich hör auf. Aber gewonnen hab ich.", "Langsam wird's langweilig ohne dich. Revanche?", "Ich bin abends wieder da. Falls du dich traust."],
	post_ausrede = ["Hab nachgeguckt: Reifen war echt platt. Also so gut wie platt.", "Hab jetzt voll geladen. Heute Abend, gleiche Stelle.", "Das gestern zählt nicht, hab ich entschieden.", "Maxi sagt, ich hab verloren. Maxi hat keine Ahnung."],
	post_respekt = ["Hab allen erzählt, dass du mich abgezogen hast. Die glauben mir nicht.", "Wenn dich einer dumm anmacht: Sag, Mert kennt dich.", "Handyhalter dran? Dann gibt's keine Ausrede mehr, nicht zurückzuschreiben."],
	post_weg = ["Ey, wo bist du hin? Ich red mit dir!", "Einfach weiterfahren, okay. Merk ich mir."],
}
