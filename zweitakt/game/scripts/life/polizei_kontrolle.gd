extends "res://scripts/life/polizei_szene.gd"
## KONTROLLE als richtige Bewegung: aussteigen, Gruss, absteigen, Papiere, Rundgang mit Blick aufs Kennzeichen, Zettel, Handzeichen zum Weiterfahren. Rund 25 s, nie ueber 40.
##   kurz = true: er bleibt sitzen, eine Einstellung, 10 bis 12 s (letzte Kontrolle noch nicht lange her, Mission, Auto, Haende voll)
## Gerechnet wird nur in police.gd (Signal buchen, dort Zulassung.kontrolle). maengel = was am Moped wirklich fehlt (Zulassung.maengel): Nur dort bleibt der Beamte stehen.
var kurz := false; var maengel: Array = []; var _stationen: Array = []; var _st := 0; var _an := -1.0; var _ph := 0; var gibt := ["papiere", "zettel"]; var abschied := ""          ## was er zurueckbekommt · letzter Satz (leer = aus law/texte.gd)
const WO := {kennzeichen = "hinten", gefaelscht = "hinten", anmeldung = "hinten", ablauf = "hinten", lesbar = "hinten", ruecklicht = "hinten", spoiler = "hinten", umbau = "auspuff", blinker = "vorn", blick_blinker = "vorn", spiegel = "vorn", hupe = "vorn"}
const SATZ := {kennzeichen = "Da fehlt das Kennzeichen.", gefaelscht = "Das Kennzeichen ist nicht echt.", anmeldung = "Das Moped ist nicht angemeldet.", ablauf = "Das Kennzeichen ist abgelaufen.", lesbar = "Das Schild kann man kaum lesen.", ruecklicht = "Hinten fehlt das Licht.", spoiler = "Der Spoiler ist nicht eingetragen.", umbau = "Das ist aber nicht mehr original.", blinker = "Hier fehlen die Blinker.", blick_blinker = "Hier fehlen die Blinker.", spiegel = "Ein Spiegel fehlt auch.", hupe = "Eine Hupe finde ich auch nicht."}

func _bereite() -> void:
	var gesehen := {}; for q: Dictionary in maengel: var wo := str(WO.get(q.id, "")); if wo != "" and not gesehen.has(wo): gesehen[wo] = str(q.id)
	_stationen = [["hinten", gesehen.get("hinten", "")]]; for wo: String in ["auspuff", "vorn"]: if gesehen.has(wo) and _stationen.size() < 2: _stationen.append([wo, gesehen[wo]])
	_platzwahl(); fenster = true
	schritte = [{n = "raus", f = s_raus, max = 9.0, fest = true}, {n = "gruss", f = s_gruss, max = 4.5}]
	if not kurz:
		if not zu_fuss(): schritte.append({n = "ab", f = s_ab, max = 5.0, fest = true})
		schritte.append({n = "papiere", f = s_papiere, max = 5.0})
		if moped_nah() or not f.aktiv: for q: Array in _stationen: schritte.append({n = "station", f = s_station, max = 6.0})
	schritte.append({n = "zettel", f = s_zettel, max = 7.0}); schritte.append({n = "geben", f = s_geben if not kurz else s_klemmt, max = 5.0}); schritte.append({n = "tschuess", f = s_tschuess, max = 3.4}); schritte.append({n = "heim", f = s_heim, max = 25.0})
## Wo steht wer? _p1 = Spieler (nach dem Absteigen), _g1 = Beamter 1 vor ihm, Beamter 2 schraeg dahinter
func _platzwahl() -> void:
	if f.aktiv and f.zustand != f.Z.STEIGT_AB:
		_p1 = f.global_position; var z := _v2(_p1); var hin: Vector2 = (w.mitte() - z).normalized(); _g1 = _p1 + Vector3(hin.x, 0, hin.y) * 1.12
		for wi: float in [0.0, .5, -.5, 1.0, -1.0, 1.6, -1.6, 2.4, -2.4, PI]:
			var d := hin.rotated(wi); var q := _p1 + Vector3(d.x, 0, d.y) * 1.12; q.y = _boden(q); if _im_weg(z, _v2(q), _klotz()[1], .22) or not frei_ort(q): continue
			_g1 = q; break
	else:
		_p1 = am(-.34, .62 * _sd)
		if f.auto: _sd = -1.0; _g1 = am(-.22, -1.34)
		else:
			for s: float in [_sd, -_sd]: for v: float in [.50, .85, .15, -.6]:
				var q := am(v, 1.36 * s); if frei_ort(q) and frei_linie(b.global_position + Vector3.UP, q + Vector3.UP, 2): _g1 = q; return
			_g1 = am(.5, 1.36 * _sd)
func _platz2() -> Vector3:
	var beste := Vector3.INF
	for q: Vector3 in [am(-2.7, -_sd * 1.5), am(-2.9, _sd * .2), am(-2.7, _sd * 1.9), am(.2, -_sd * 2.4), im_wagen(1.6, -2.9), im_wagen(-1.4, -2.8)]:
		if beste == Vector3.INF: beste = q
		if q.distance_to(_g1) > 1.4 and _v2(q).distance_to(_v2(ort_ich())) > 1.6 and _v2(q).distance_to(w.mitte()) > 1.2 and not _im_weg(_v2(q), _v2(q) + Vector2(.01, 0), _klotz()[0], .30) and frei_ort(q) and frei_linie(ort_ich() + Vector3.UP * 1.2, q + Vector3.UP * 1.2, 2): return q
	return beste

func s_raus(_dt: float) -> bool:
	if neu: tuer_auf(); kamera_an(); _bild_raus()
	var z2 := _platz2() if t > 1.2 and not _raus[0] else Vector3.ZERO; steigt_aus(_g1, gier_zu(_g1, ort_ich()), z2, gier_zu(z2, ort_ich()), 1.75)
	if t > 3.0 and fenster:
		halte(); var g0 := _g1; _platzwahl(); if g0.distance_to(_g1) > .5: geh(1, _g1, 1.75, gier_zu(_g1, ort_ich()))          # er ist im Fenster ein Stueck gegangen
	if _ph == 0 and t > 2.6:
		_ph = 1; if fig[1].rest() > 6.5: _bild_warten(); vorruecken(1, 4.2)
	fig[1].schau(kopf_ich()); fig[0].schau(kopf_ich()); if _nacht and fig[1].zustand == "frei": fig[1].leuchte(b.global_position + Vector3.UP * .35)
	if fig[1].da() and t > 3.0: halte(); return true
	return false
## Tief hinter dem Hinterrad: man sieht die beiden kommen
func _bild_raus() -> void:
	var m := ort_ich(); var z: Vector2 = (w.mitte() - _v2(m)).normalized(); var s := Vector2(-w.h.y, w.h.x); var hin := Vector3(z.x, 0, z.y); var qu := Vector3(s.x, 0, s.y); var tu := im_wagen(1.3, -.3) + Vector3.UP * 1.05
	bild([[m - hin * .2 + qu * 1.35 + Vector3.UP * .55, m + hin * .5 + qu * 1.55 + Vector3.UP * .75], [m + hin * 1.2 + qu * 2.2 + Vector3.UP * .8, m + hin * 1.5 + qu * 2.3 + Vector3.UP * .9], [m + hin * 1.0 - qu * 1.6 + Vector3.UP * .7, m + hin * 1.2 - qu * 1.7 + Vector3.UP * .8]], tu, 5.0, 32.0 if _v2(m).distance_to(w.mitte()) < 11.0 else 48.0)
## Er wartet: von vorn, die Beamten kommen von hinten ins Bild
func _bild_warten() -> void:
	var k := kopf_ich(); var z: Vector2 = (w.mitte() - _v2(k)).normalized(); var hin := Vector3(z.x, 0, z.y); var qu := Vector3(-z.y, 0, z.x); bild([[k - hin * 2.3 + qu * .5, k - hin * 2.0 + qu * .4], [k - hin * 2.2 - qu * .7, k - hin * 1.9 - qu * .6], [k - hin * 1.3 + Vector3.UP * .5]], k - Vector3.UP * .15, 3.0, 40.0)

func s_gruss(_dt: float) -> bool:
	if neu:
		halte(); f.sperre = TASTE_LANG; f.kontrolle = TASTE_LANG; fig[1].pose("gruss", .42); fig[1].sieh_zu(ort_ich()); fig[0].pose("koppel"); _ph = 0; var sa := "%s %s" % ["Alles heil? Gut." if b.st.crashed else pol.Texte.hole("kontrolle_gruss"), str(grund.get("satz", ""))]; sag(sa, 5.0); if zu_fuss(): dreh_ich(fig[1].global_position)
		var k := kopf_ich(); var q: Vector3 = fig[1].global_position; var d := Vector3(q.x - k.x, 0, q.z - k.z).normalized(); var qu := Vector3(-d.z, 0, d.x); bild([[k - d * .85 + qu * .66 + Vector3.UP * .10, k - d * .70 + qu * .60 + Vector3.UP * .08], [k - d * .85 - qu * .66 + Vector3.UP * .10, k - d * .70 - qu * .60 + Vector3.UP * .08], [k + d * .3 + qu * 1.9, k + d * .3 + qu * 1.7], [k + d * .3 - qu * 1.9, k + d * .3 - qu * 1.7]], kopf(1), 3.6, 38.0)
	if _ph == 0 and t > 1.15: _ph = 1; fig[1].pose("koppel", .5)
	fig[1].schau(kopf_ich()); return t > (3.0 if not kurz else 2.4)

func s_ab(_dt: float) -> bool:
	if neu:
		_ph = 0; sag("Steig bitte mal ab. Und die Papiere, bitte." if not zu_fuss() else "Die Papiere, bitte.", 3.5); var m := b.global_position + Vector3.UP * .85; var d := _v3d(_r() * _sd); var v := _v3d(_h())
		bild([[m + d * 2.5 - v * 1.9 + Vector3.UP * .55, m + d * 2.3 - v * 1.7 + Vector3.UP * .55], [m + d * 2.6 + v * 2.3 + Vector3.UP * .5, m + d * 2.4 + v * 2.1 + Vector3.UP * .5], [m - d * 2.4 + v * 1.6 + Vector3.UP * .7]], {an = b, versatz = Vector3(.45 * _sd, 1.12, -.1)}, 3.0, 27.0)
	fig[1].schau(kopf_ich()); if steigt_ab(): f.sperre = TASTE_LANG; dreh_ich(fig[1].global_position); _ph += 1; return _ph > 22
	if f.zustand == f.Z.FAHREN and t > 1.4: _kuerzen()          # es geht hier nicht: im Sitzen weitermachen
	return false
static func _v3d(q: Vector2) -> Vector3: return Vector3(q.x, 0, q.y)
func _kuerzen() -> void:
	kurz = true; var neu_: Array = schritte.slice(0, i + 1); for s: Dictionary in schritte.slice(i + 1): if s.n not in ["papiere", "station"]: neu_.append(s if s.n != "geben" else {n = "geben", f = s_klemmt, max = 5.0})
	schritte = neu_; _weiter()

## Er holt die Papiere aus der Jacke, der Beamte nimmt sie und schaut hinein
func s_papiere(_dt: float) -> bool:
	if neu:
		_ph = 0; dreh_ich(fig[1].global_position); fig[1].sieh_zu(ort_ich()); if fig[1].h.hat("l"): fig[1].h.weg("l", .4)
		jacke(.55); Sfx.go("kleidung", kopf_ich(), -8.0); _bild_haende(4.2)
	fig[1].schau(kopf_ich() if _ph < 2 or _ph > 3 else fig[1].g.hand_welt("r").origin)
	if _ph == 0 and t > .85: _ph = 1; hat("papiere", -1); reiche(1, -1, .65)
	elif _ph == 1 and t > 1.25: _ph = 2; reiche(1, 1, .60)
	elif _ph == 2 and t > 2.05: _ph = 3; hat("papiere", 1); Sfx.go("mcd_papier", mitte(1), -9.0); ich.weg("r", .5); fig[1].h.zu("r", Haende.griff("r", Vector3(.07, 1.20, -.34), Vector3(-.45, .30, -.85), Vector3(-.4, .75, .5)), .55, "zwicken", Vector3(.8, -.9, .2)); fig[1].h.zu("l", Haende.griff("l", Vector3(-.06, 1.19, -.33), Vector3(.45, .25, -.85), Vector3(.4, .75, .5)), .6, "zwicken", Vector3(-.8, -.9, .2))
	elif _ph == 3 and t > 3.5: _ph = 4; fig[1].h.weg("r", .4)
	return t > 3.9
## Nah auf die Haende, von der Seite, auf der kein Moped steht
func _bild_haende(sek: float) -> void:
	var m := mitte(1); var q := ort_ich(); var d := _v3d(_v2(fig[1].global_position - q)).normalized(); var qu := Vector3(-d.z, 0, d.x); var s := 1.0 if (m + qu).distance_to(b.global_position) > (m - qu).distance_to(b.global_position) else -1.0
	bild([[m + qu * s * 2.15 + Vector3.UP * .38, m + qu * s * 1.95 + Vector3.UP * .32], [m + qu * s * 1.7 - d * 1.1 + Vector3.UP * .5, m + qu * s * 1.55 - d * 1.0 + Vector3.UP * .45], [m - qu * s * 1.9 + Vector3.UP * .55, m - qu * s * 1.75 + Vector3.UP * .5]], m + Vector3.UP * .24, sek, 27.0)

## Rundgang: hin, hinsehen (Auspuff: in die Hocke), ein Satz
func s_station(_dt: float) -> bool:
	var x: Node3D = fig[1]; var q: Array = _stationen[_st] if _st < _stationen.size() else ["hinten", ""]; var ziel := Vector3.ZERO; var auf := Vector3.ZERO; var s := _sd
	match str(q[0]):
		"hinten": ziel = am(-1.78, .30 * s); auf = am(-.92, 0) + Vector3.UP * .62
		"vorn": ziel = am(1.75, .35 * s); auf = am(.85, 0) + Vector3.UP * .85
		"auspuff": var e: Node3D = b.visual.marker("fx_exhaust") if b.get("visual") and b.visual.has_method("marker") else null; var l: Vector3 = b.global_transform.affine_inverse() * e.global_position if e else Vector3(.18, .35, .7); s = 1.0 if l.x >= -.02 else -1.0; ziel = am(-l.z - .10, .98 * s); auf = b.global_transform * Vector3(l.x, maxf(l.y, .25), l.z - .15)
	if neu:
		_ph = 0; _an = -1.0; if not frei_ort(ziel): _st += 1; return true
		x.g.aufrecht = true; x.h.zu("l", Haende.griff("l", Vector3(-.17, 1.12, -.27), Vector3(.35, .1, -.9), Vector3(.5, .8, .2)), .5, "zwicken", Vector3(-.8, -.9, .3)); geh(1, ziel, 1.5, gier_zu(ziel, auf)); x.schau(auf)
		var m := am(0, 0); var d := _v3d(_r() * _sd); var v := _v3d(_h())
		if q[0] == "hinten": bild([[m + d * 3.0 + v * .9 + Vector3.UP * .8, m + d * 2.2 - v * 2.6 + Vector3.UP * .75], [m + d * 2.2 - v * 3.2 + Vector3.UP * .9, m + d * 1.8 - v * 3.2 + Vector3.UP * .8], [m - d * 2.6 - v * 2.2 + Vector3.UP * .9, m - d * 2.2 - v * 2.4 + Vector3.UP * .8]], (ziel + auf) * .5 + Vector3.UP * .54, 3.6, 22.0)
		else: var a2 := _v3d(_v2(ziel - auf)).normalized(); var q2 := Vector3(-a2.z, 0, a2.x); bild([[auf + a2 * 1.3 + q2 * 1.9 + Vector3.UP * .5, auf + a2 * 1.1 + q2 * 1.7 + Vector3.UP * .4], [auf + a2 * 1.3 - q2 * 1.9 + Vector3.UP * .5, auf + a2 * 1.1 - q2 * 1.7 + Vector3.UP * .4], [auf - a2 * 1.6 + q2 * 1.2 + Vector3.UP * .8]], brust(1), 3.6, 32.0)
	if zu_fuss(): dreh_ich(x.global_position)
	if x.da() and _an < 0.0 and absf(wrapf(x.gier - gier_zu(x.global_position, auf), -PI, PI)) < .25:
		_an = t; _ph = 1; if _nacht: x.leuchte(auf)
		if q[0] == "auspuff": x.g.knie = 1.0; x.g.tief = .5
		else: x.g.beuge = .42; x.g.hocke = .30
		if q[0] == "hinten" and not _nacht: x.h.zu("r", func() -> Transform3D: var p := auf + _v3d(_h()) * -.13; return Haende.griff("r", p, _v3d(_h()) + Vector3(0, -.15, 0), Vector3.UP.cross(_v3d(_h()))), .7, "zeigen", Vector3(.7, -.7, .2)); x.g.aufrecht = false
		elif q[0] == "auspuff" and not _nacht: x.h.zu("r", func() -> Transform3D: var p := auf + _v3d(_r() * s) * .24 + Vector3.UP * .10; return Haende.griff("r", p, -_v3d(_r() * s) + Vector3(0, -.3, 0), Vector3.DOWN), .7, "zeigen", Vector3(.7, -.7, .2)); x.g.aufrecht = false
	if _ph == 1 and t > _an + .55: _ph = 2; sag(str(SATZ.get(q[1], "Kennzeichen passt.")) if q[1] != "" else "Kennzeichen passt.", 2.4)
	if _ph == 2 and t > _an + 1.75: _ph = 3; x.g.knie = 0.0; x.g.beuge = 0.0; x.g.hocke = 0.0; x.leuchte(Vector3.INF); if x.h.hat("r"): x.h.weg("r", .35)
	if _ph == 3 and t > _an + (2.0 if q[0] != "auspuff" else 2.5): x.g.aufrecht = true; _st += 1; return true
	return false

## Zurueck vor ihn hin, schreiben, abreissen. JETZT wird gerechnet
func s_zettel(_dt: float) -> bool:
	var x: Node3D = fig[1]
	if neu:
		_ph = 0; _an = -1.0; x.g.aufrecht = true; x.g.knie = 0.0; x.g.beuge = 0.0; x.g.hocke = 0.0; x.leuchte(Vector3.INF); geh(1, _g1, 1.75, gier_zu(_g1, ort_ich())); var k := kopf_ich(); var d := _v3d(_v2(_g1 - k)).normalized(); var qu := Vector3(-d.z, 0, d.x)
		var z := _g1 + Vector3.UP * 1.27 - d * .12; bild([[z - d * 1.25 + qu * 1.25 + Vector3.UP * .22, z - d * 1.05 + qu * 1.1 + Vector3.UP * .16], [z - d * 1.25 - qu * 1.25 + Vector3.UP * .22, z - d * 1.05 - qu * 1.1 + Vector3.UP * .16], [z + d * 1.6 + qu * 1.2 + Vector3.UP * .5], [z + d * 1.6 - qu * 1.2 + Vector3.UP * .5]], z + Vector3.UP * .07, 4.0, 26.0)
	if not zu_fuss() or _ph == 0: x.schau(kopf_ich())
	if x.da() and _ph == 0: _ph = 1; _an = t; hat("papiere", -2); x.r.tu("schreiben"); x.pose("block", .45); x.schau_weg(); if zu_fuss(): dreh_ich(x.global_position)
	if _ph >= 1: x.schau(x.g.hand_welt("l").origin); x.r._dinge()
	if _ph == 1 and t > _an + 1.9: _ph = 2; x.r.tu("abriss"); Sfx.go("mcd_papier", x.global_position + Vector3.UP * 1.2, -4.0); hat("zettel", 1); hat("papiere", 1); x.h.zu("r", Haende.griff("r", Vector3(.20, 1.30, -.36), Vector3(-.35, .4, -.8), Vector3(-.8, .3, .4)), .35, "zwicken", Vector3(.8, -.9, .2))
	return _ph == 2 and t > _an + 2.45

## Zettel und Papiere zurueck, er steckt sie ein
func s_geben(_dt: float) -> bool:
	var x: Node3D = fig[1]
	if neu:
		_ph = 0; buche(); _text(); hat("zettel", -2 if erg.get("sauber", false) else 1)
		x.r.tu("stehen"); x.r._dinge(); if x.h.hat("l"): x.h.weg("l", .5)
		hat(gibt[0], 1); reiche(1, 1, .55); _bild_haende(3.4)
	x.schau(kopf_ich())
	if _ph == 0 and t > .35: _ph = 1; reiche(1, -1, .60)
	elif _ph == 1 and t > 1.15:
		_ph = 2
		for n: String in gibt:
			if _dinge.has(n) and int(_dinge[n].wer) == 1: hat(n, -1)
	elif _ph == 2 and t > 1.35: _ph = 3; x.pose("koppel", .5); jacke(.6); Sfx.go("mcd_papier", mitte(1), -8.0)
	elif _ph == 3 and t > 2.05: _ph = 4; lege_ab(); ich.weg("r", .5); Sfx.go("kleidung", kopf_ich(), -10.0)
	return t > 2.7
## Er sitzt: Der Zettel kommt an den Lenker
func s_klemmt(_dt: float) -> bool:
	var x: Node3D = fig[1]
	if neu:
		_ph = 0; buche(); _text(); hat("papiere", -2); if erg.get("sauber", false): hat("zettel", -2)
		x.r.tu("stehen"); x.r._dinge(); if x.h.hat("l"): x.h.weg("l", .5)
	x.schau(kopf_ich())
	if _ph == 0 and t > .2 and not erg.get("sauber", false): _ph = 1; x.g.aufrecht = false; x.h.zu("r", func() -> Transform3D: var z := am(.34, .16 * _sd) + Vector3.UP * 1.04; var d := _v3d(_v2(z - x.global_position)).normalized(); return Haende.griff("r", z - d * .06, d + Vector3(0, -.25, 0), Vector3.UP.cross(d) + Vector3.UP * .3), .65, "zwicken", Vector3(.6, -.8, .3))
	elif _ph == 1 and t > 1.1: _ph = 2; hat("zettel", -2); Sfx.go("mcd_papier", x.global_position + Vector3.UP, -8.0); x.pose("koppel", .5)
	if _ph == 2 and t > 1.4: x.g.aufrecht = true
	return t > 2.0
func _text() -> void:
	var s := str(erg.get("text", "")); if s == "": s = str(erg.get("karte", "")).get_slice("\n", 1).trim_prefix("• ")
	if s != "": sag(s, 4.0)

## Handzeichen: weiterfahren. Ab dem Satz darf er los
var frei_ab := .9          ## s nach dem Abschied
func s_tschuess(_dt: float) -> bool:
	var x: Node3D = fig[1]; var s := "l" if _sd < 0.0 else "r"; var sg := -1.0 if s == "l" else 1.0
	if neu:
		_ph = 0; sag(abschied if abschied != "" else str(erg.get("tschuess", "Gute Fahrt.")), 3.5); var quer := _v3d(_r() * -_sd + _h() * .55); x.dreh(atan2(-quer.x, -quer.z)); x.h.alle_weg(.3); var m := am(.6, 0); var v := _v3d(_h()); var d := _v3d(_r() * _sd)
		bild([[m + v * 3.4 + d * 1.9 + Vector3.UP * 1.35, m + v * 4.6 + d * 2.4 + Vector3.UP * 2.1], [m + v * 3.4 - d * 1.9 + Vector3.UP * 1.35, m + v * 4.4 - d * 2.4 + Vector3.UP * 2.1], [m + d * 3.4 + Vector3.UP * 1.5, m + d * 4.4 + Vector3.UP * 2.1]], brust(1), 3.4, 32.0)
	if _ph == 0 and t > .55: _ph = 1; x.h.zu(s, Haende.griff(s, Vector3(sg * .26, 1.24, -.42), Vector3(-sg * .55, .15, -.8), Vector3(sg * .9, .0, -.4)), .35, "offen", Vector3(sg * .8, -.7, .2))
	elif _ph in [1, 3] and t > (1.0 if _ph == 1 else 1.85): _ph += 1; x.h.zu(s, Haende.griff(s, Vector3(sg * .68, 1.34, -.10), Vector3(sg * 1.0, .12, -.15), Vector3(.1, -.2, -1.0)), .42, "offen", Vector3(sg * .3, -.9, .2))
	elif _ph == 2 and t > 1.45: _ph = 3; x.h.zu(s, Haende.griff(s, Vector3(sg * .26, 1.24, -.42), Vector3(-sg * .55, .15, -.8), Vector3(sg * .9, .0, -.4)), .36, "offen", Vector3(sg * .8, -.7, .2))
	elif _ph == 4 and t > 2.4: _ph = 5; x.h.weg(s, .4)
	x.schau(kopf_ich())
	if t > frei_ab and not _frei: gib_frei(); if zu_fuss() and moped_nah() and not kurz: f.aufsteigen()
	if t > 2.7: kamera_aus(.8); return true
	return false
