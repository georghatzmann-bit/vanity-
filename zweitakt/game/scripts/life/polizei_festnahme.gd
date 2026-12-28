extends "res://scripts/life/polizei_kontrolle.gd"
## GESTELLT NACH EINER FLUCHT: Haende hoch, Jacke abtasten, Schluessel ab, zum Auto gehen, Schnitt, Zettel. 12 bis 16 s. Ruhig, niemand wird umgerissen oder gefesselt, keine Waffe.
##   wache = true: Nach dem Schnitt steht er mit seinem Moped neben der Wache (police.gd: normal und hart ab Stufe 3, nicht in Missionen), sonst wieder am Ort.
## Das Moped muss dafuer daneben stehen. Lief er zu Fuss weg, bleibt es wie bisher Sache der Verwahrung (police_fuss.gd).
var wache := false; var daneben := false          ## daneben = sein Moped stand am Anfang neben ihm
var _seit := 1.0; var _wegp: Array[Vector3] = []; var _da := false; var _t2 := 0.0; var _nr := 0
const SPRUCH := ["Wegfahren macht es nur teurer.", "So, jetzt reden wir mal in Ruhe.", "Das war keine gute Idee.", "Du fährst nicht schlecht. Nur leider vor uns weg."]

func _bereite() -> void:
	_platzwahl(); gibt = ["schluessel", "zettel"]; abschied = "Und jetzt fährst du anständig heim." if not zu_fuss() or moped_nah() else "Und jetzt gehst du anständig heim."; daneben = moped_nah(); if not daneben or f.auto: wache = false
	schritte = [{n = "raus", f = s_gestellt, max = 11.0, fest = true}, {n = "klopf", f = s_klopf, max = 6.0}, {n = "seite", f = s_seite, max = 3.2, fest = true}, {n = "gang", f = s_gang, max = 3.2}, {n = "schnitt", f = s_schnitt, max = 3.0, fest = true}, {n = "geben", f = s_uebergabe, max = 5.0}, {n = "tschuess", f = s_tschuess, max = 3.4}, {n = "heim", f = s_heim, max = 25.0}]

func _haende_hoch() -> void:
	for s: String in ["l", "r"]: var sg := -1.0 if s == "l" else 1.0; ich.zu(s, Haende.griff(s, Vector3(sg * .37, 1.47, -.20), Vector3(sg * .10, .98, -.05), Vector3(0, .05, -1)), .55, "offen", Vector3(sg * .8, -.75, .15))
## Beide kommen im Laufschritt, er steigt ab und nimmt die Haende hoch
var _hab := 0.0          ## bis wann noch einer hinten drauf sass
func s_gestellt(_dt: float) -> bool:
	if neu: halte(); tuer_auf(); kamera_an(); _bild_raus(); _ph = 0; _nr = 0; sag("Motor aus! Hände hoch, dass ich sie sehe.", 4.0)
	var z2 := _platz2() if t > 1.2 and not _raus[0] else Vector3.ZERO; steigt_aus(_g1, gier_zu(_g1, ort_ich()), z2, gier_zu(z2, ort_ich()), 2.6)
	if _nr == 0 and t > 2.2: _nr = 1; if fig[1].rest() > 7.0: _bild_warten(); vorruecken(1, 4.6)
	fig[1].schau(kopf_ich()); fig[0].schau(kopf_ich()); if _nacht and fig[1].zustand == "frei" and fig[1].rest() > .8: fig[1].leuchte(brust_ich())
	if hinten_wer(): _hab = t
	if t > .5 and steigt_ab() and _ph == 0: _ph = 1; _t2 = t; dreh_ich(_g1); _haende_hoch(); if not _raus[1] or fig[1].rest() > 1.0: _bild_warten()
	if fig[1].da() and _ph == 0 and f.zustand == f.Z.FAHREN and t > (8.5 if hinten_wer() else maxf(4.5, _hab + 1.5)): return true          # absteigen geht hier nicht
	return fig[1].da() and _ph == 1 and t > _t2 + .7
func brust_ich() -> Vector3: return ort_ich() + Vector3.UP * 1.15

## Jackentaschen abtasten. Der andere macht derweil den Motor aus und nimmt den Schluessel
func s_klopf(_dt: float) -> bool:
	var x: Node3D = fig[1]; if not zu_fuss(): return true
	if neu:
		_ph = 0; _an = -1.0; f.sperre = TASTE_LANG; x.leuchte(Vector3.INF); x.schau_weg(); var q := ort_ich(); var d := _v3d(_v2(_g1 - q)).normalized(); _g1 = q + d * .62; x.lauf([_g1], .9, gier_zu(_g1, q)); sag("Ich taste nur kurz die Jacke ab.", 3.0); dreh_ich(_g1)
		if moped_nah() and not f.auto: var z := am(.32, -_sd * .74); if frei_ort(z): geh(0, z, 1.9, gier_zu(z, am(.32, 0)))
		var m := q + d * .3 + Vector3.UP * 1.18; var qu := Vector3(-d.z, 0, d.x); if (m + qu).distance_to(b.global_position) < (m - qu).distance_to(b.global_position): qu = -qu          # nicht auf der Seite, auf der der andere am Moped steht
		bild([[m + qu * 2.5 + d * .6 + Vector3.UP * .3, m + qu * 2.2 + d * .55 + Vector3.UP * .25], [m - qu * 2.5 + d * .6 + Vector3.UP * .3, m - qu * 2.2 + d * .55 + Vector3.UP * .25], [m - d * 2.3 + qu * 1.1 + Vector3.UP * .4]], m + Vector3.UP * .2, 4.0, 29.0)
	x.schau(brust_ich()); var y: Node3D = fig[0]
	if _nr < 2 and moped_nah() and y.da() and t > .5 and _v2(y.global_position).distance_to(_v2(am(.32, -_sd * .74))) < .3: _nr = 2; _t2 = t; y.schau(am(.42, 0) + Vector3.UP * .95); y.g.aufrecht = false; y.h.zu("r", func() -> Transform3D: var z := am(.44, -_sd * .10) + Vector3.UP * .97; var d := _v3d(_v2(z - y.global_position)).normalized(); return Haende.griff("r", z - d * .10, d + Vector3(0, -.45, 0), Vector3.UP.cross(d)), .6, "zwicken", Vector3(.6, -.8, .3))
	if _nr == 2 and t > _t2 + .95: _nr = 3; hat("schluessel", 0); _ton_("kleidung", am(.4, 0), -12.0); b.st.engine_on = false; y.h.zu("r", Haende.griff("r", Vector3(.14, 1.12, -.34), Vector3(-.3, .25, -.9), Vector3(-.4, .75, .5)), .5, "zwicken", Vector3(.8, -.9, .2)); y.g.aufrecht = true
	if _ph == 0 and x.da() and t > .35:
		_ph = 1; _an = t; x.g.aufrecht = true
		for s: String in ["l", "r"]:
			var sg := -1.0 if s == "l" else 1.0          # seine rechte Hand ist auf der linken Seite des anderen
			x.h.zu(s, func() -> Transform3D: var u := clampf((t - _an - .4) / 1.1, 0.0, 1.0); var auf := absf(sin((t - _an) * 7.5)); var p := Vector3(-sg * lerpf(.15, .19, u), lerpf(1.28, 1.0, u), -.155 - .035 * auf); var l: Transform3D = f.gang.lage(); return Haende.griff(s, l * p, l.basis * Vector3(-sg * .15, .35, .8), l.basis * Vector3(sg * .35, 0, 1)), .5, "offen", Vector3(sg * .9, -.8, .2))
	if _ph == 1 and _an > 0.0 and fmod(t - _an, .42) < _dt and t > _an + .4: _ton_("kleidung", brust_ich(), -13.0)
	if _ph == 1 and t > _an + 1.6: _ph = 2; x.h.alle_weg(.4)
	return _ph == 2 and t > _an + 1.9 and (_nr != 2)
func _ton_(n: String, p: Vector3, v: float) -> void: Sfx.go(n, p, v)

## Er stellt sich neben ihn und nimmt ihn am Oberarm. Dabei dreht sich der Spieler schon zum Auto
func s_seite(_dt: float) -> bool:
	var x: Node3D = fig[1]; if not zu_fuss(): return true
	if neu:
		_ph = 0; ich.alle_weg(.6); _wegp = weg(ort_ich(), im_wagen(1.45, 1.05)); var hin := _wegp[0] - ort_ich(); _gz = atan2(-hin.x, -hin.z); var q := Basis(Vector3.UP, _gz); _seit = 1.0; var best := -1.0
		for s: float in [1.0, -1.0]:
			var p := ort_ich() + q * Vector3(s * .56, 0, .16); var wert := (2.0 if frei_ort(p) else 0.0) + (1.0 if not _im_weg(_v2(p), _v2(p) + Vector2(.01, 0), _klotz()[1], .22) else 0.0) - x.global_position.distance_to(p) * .2; if wert > best: best = wert; _seit = s
		var z := ort_ich() + q * Vector3(_seit * .56, 0, .16); z.y = _boden(z); var l := weg(x.global_position, z); x.lauf(l, 1.75, _gz); sag(SPRUCH[randi() % SPRUCH.size()], 3.5); fig[0].schau(kopf_ich())
		var k := brust_ich(); var v := q * Vector3.FORWARD; var r := q * Vector3.RIGHT; bild([[k + v * 3.6 + r * _seit * 1.6 + Vector3.UP * .2, k + v * 4.2 + r * _seit * 1.9 + Vector3.UP * .25], [k + v * 3.6 - r * _seit * 1.6 + Vector3.UP * .2, k + v * 4.2 - r * _seit * 1.9 + Vector3.UP * .25], [k + r * 3.0 + v * 1.0 + Vector3.UP * .3], [k - r * 3.0 + v * 1.0 + Vector3.UP * .3]], {an = f.r, knochen = "spine_02"}, 6.0, 36.0)
	x.schau(kopf_ich())
	if _ph == 0 and x.da() and absf(wrapf(x.gier - _gz, -PI, PI)) < .35 and absf(wrapf(f.gier - _gz, -PI, PI)) < .3:
		_ph = 1; _t2 = t; x.neben(f, _seit); var s := "l" if _seit > 0.0 else "r"; var arm := "r" if _seit > 0.0 else "l"; var sg := -1.0 if s == "l" else 1.0
		x.h.zu(s, func() -> Transform3D:
			var o0: Vector3 = f.r.global_transform * (f.r.P[f.r.bi["upperarm_" + arm]] as Vector3); var u0: Vector3 = f.r.global_transform * (f.r.P[f.r.bi["lowerarm_" + arm]] as Vector3); var l: Transform3D = f.gang.lage(); var aussen := l.basis * Vector3(_seit, 0, 0); var ac := (u0 - o0).normalized(); return Haende.griff(s, o0.lerp(u0, .62) + aussen * .060 + l.basis * Vector3(0, 0, .075), l.basis * Vector3(-_seit * .30, .12, -.90), -aussen + ac * .05), .45, "umarmung", Vector3(sg * .5, -.9, .35))
	return _ph == 1 and t > _t2 + .4
func s_gang(_dt: float) -> bool:
	if not zu_fuss(): return true
	if neu: _gz = NAN
	while _wegp.size() > 1 and _v2(_wegp[0]).distance_to(_v2(ort_ich())) < .55: _wegp.pop_front()
	var d := _v2(_wegp[0] - ort_ich()); fig[1].schau_weg()
	if d.length() < .45: f.fern = {}; return true
	if t > 2.2: return true          # reicht: Man sieht, wohin es geht. Er laeuft weiter, bis es dunkel ist
	d = d.normalized() * .80; f.fern = {weg = d, rennen = false}; _tuerauf(d); return false
func _tuerauf(_d: Vector2) -> void: if _v2(ort_ich()).distance_to(_v2(im_wagen(1.45, 1.05))) < 1.6 and o._tuer_z < 1.0: o._tuer_z = 1.0; o._klapp(0.0)

## Schwarz. Danach steht er am Moped, am Ort oder an der Wache
func s_schnitt(dt: float) -> bool:
	if neu: _ph = 0; _t2 = 0.0
	match _ph:
		0:
			_dunkel(t / .28); if t > .30: _ph = 1; f.fern = {}; ich.leer(); ich.a.clear(); _stelle_um()
		1:
			_t2 += dt; _dunkel(1.0); if _t2 > (.75 if wache else .40): _ph = 2; _t2 = 0.0
		2: _t2 += dt; _dunkel(1.0 - _t2 / .35); return _t2 > .36
	return false
func _stelle_um() -> void:
	o._tuer_z = 0.0; if not zu_fuss(): return
	if wache:
		if pol.stelle.w == w: pol.stelle.weg()
		var hof := Verwahrt.HOF; hof.y = pol.netz._y(hof.x, hof.z); fig[0].sofort_rein("lenken", _platz("lenken")); _raus[0] = false; pol._aufsetzen(w, Vector2(hof.x, hof.z)); _an_die_strasse(hof); f.stelle(f._auf_raeder(hof, Verwahrt.HOF_GIER)); _sd = -1.0
	if daneben:
		if not frei_ort(am(-.34, .66 * _sd)) and frei_ort(am(-.34, -.66 * _sd)): _sd = -_sd
		f._versetze(am(-.34, .66 * _sd), gier_zu(ort_ich(), am(.5, 1.36 * _sd)))
	_platzwahl(); var ich_ := ort_ich(); fig[1].setze(_g1, gier_zu(_g1, ich_)); f.gier = gier_zu(ich_, _g1); dreh_ich(_g1); fig[1].schau(kopf_ich()); hat("schluessel", 1); hat("zettel", -2)
	if not wache: var z := _platz2(); fig[0].setze(z, gier_zu(z, ich_)); fig[0].pose("koppel", .1)
## Der Wagen steht auf der Strasse neben der Wache, so nah wie es geht
func _an_die_strasse(hof: Vector3) -> void:
	if w.linie == null: return
	var best := -1; var bd := 1e9
	for k in range(6, w.linie.n() - 6): var d: float = w.linie.p[k].distance_to(_v2(hof)); if d < bd and d > 5.5: bd = d; best = k
	if best >= 0: w.setze(w.linie, float(best))
	w.v = 0.0; w.tempo_max = 0.0; w._stellen(0.0); w.reset_physics_interpolation()
func s_uebergabe(dt: float) -> bool:
	if neu: kurz = not zu_fuss(); frei_ab = .3
	return s_klemmt(dt) if kurz else s_geben(dt)
const Verwahrt := preload("res://scripts/law/verwahrung.gd")
