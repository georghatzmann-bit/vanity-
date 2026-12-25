extends SceneTree
## WIE VIEL VERKEHR IST DA? Ohne Bild, 7 Orte, 4 Uhrzeiten. Aufruf in game/:
##   godot --headless --path . --script res://dev/test_verkehrsmenge.gd -- [--minuten=4] [--dichte=0.7] [--orte=0,1] [--zeiten=8,17] [--leben=res://scripts/life/life.gd] [--nur_messen]
## Gemessen je Ort und Uhrzeit: fahrende Autos im Umkreis von 60 und 150 m, wie viele man davon sieht (Blick die Strasse entlang, Haeuser verdecken),
## Autos pro Minute an diesem Punkt, wie viele im ganzen Umkreis fahren, und ob eins im Blickfeld auftaucht oder verschwindet.
const DT := 1.0 / 20.0
## Name, Ort, Art: haupt | wohn | rand | a8
const ORTE := [["Pforzheimer Strasse", Vector2(-155, 315), "haupt"], ["Leonberger Strasse", Vector2(0, 0), "haupt"], ["Moensheimer Strasse", Vector2(0, 0), "haupt"], ["Ortsmitte Marktplatz", Vector2(6, 822), "haupt"], ["Panoramastrasse", Vector2(0, 0), "wohn"], ["Parkstrasse", Vector2(0, 0), "wohn"], ["Autobahn A 8", Vector2(480, -1720), "a8"]]
## (Jakob-Hornung-Strasse taugt nicht als Wohnstrasse: sie liegt 10 m neben der Moensheimer Strasse, gezaehlt wurde deren Verkehr mit)
const STR := {"Pforzheimer Strasse": "Pforzheimer Straße", "Leonberger Strasse": "Leonberger Straße", "Moensheimer Strasse": "Mönsheimer Straße", "Panoramastrasse": "Panoramastraße", "Parkstrasse": "Parkstraße"}
class Ampel extends Node:
	var a: Array; var t := 0.0
	func signal_state(i: int, _d = null) -> int:
		var g := int(a[i].g); var u := fposmod(t + float(a[i].get("k", 0)) * 21.0, 62.0)
		if g == 2: u = fposmod(t, 11.0); return 2 if u < 5.0 else (3 if u < 6.5 else 0)
		if g == 0: return 2 if u < 31.0 else (3 if u < 34.0 else 0)
		return 0 if u < 37.0 else (2 if u < 55.0 else (3 if u < 58.0 else 0))
var arg := {}; var v: Node; var netz: RefCounted; var fehler := 0; var gut := 0
func _initialize() -> void: _lauf.call_deferred()
func _pruef(n: String, ok: bool, wert := "") -> void:
	if ok: gut += 1
	else: fehler += 1
	print("  %s  %s  (%s)" % ["ok    " if ok else "FEHLER", n, wert])
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := Node3D.new(); root.add_child(w); var leben: Node3D = load(str(arg.get("leben", "res://scripts/life/life.gd"))).new(); leben.bilder = false; leben.nur = ["nichts"]; w.add_child(leben); await leben.build(null)
	v = leben.verkehr; netz = leben.netz; leben.set_process(false); v.bilder = false; v.set_process(false); v.set_physics_process(false)
	if FileAccess.file_exists("res://baked/props.json"): var pr := Ampel.new(); pr.a = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")).ampeln; root.add_child(pr); v.props = pr
	var dichte := float(arg.get("dichte", .7)); var minuten := float(arg.get("minuten", 4)); var orte: Array = Array(str(arg.get("orte", "0,1,2,3,4,5,6")).split(",")).map(func(x): return int(x)); var zeiten: Array = Array(str(arg.get("zeiten", "2,10,17,21")).split(",")).map(func(x): return float(x))
	print("Regler %.2f, je %.0f min   | Umkreis 60 m | 150 m | zu sehen (Mitte, hoechstens) | Autos je min hier | im Umkreis im Mittel (hoechstens), A8 | taucht auf / verschwindet im Blick | km/h | ms" % [dichte, minuten])
	for o: int in orte: for h: float in zeiten: _messen(ORTE[o], h, dichte, minuten)
	print("VERKEHRSMENGE: %d ok, %d Fehler" % [gut, fehler]); quit(1 if fehler else 0)

func _zu_sehen(q: Vector3, k: Vector3, blick: Vector3) -> bool:
	var d := Vector2(q.x - k.x, q.z - k.z); var l := d.length()
	if l > 420.0 or d.dot(Vector2(blick.x, blick.z)) < l * .66: return false                      # Blickfeld rund 97 Grad
	var n := int(l / 3.0); var a := Vector2(k.x, k.z)
	var geo: Node = root.get_node("Geo"); var ya := k.y; var yb := q.y + 1.3                       # Dach des Wagens
	for i in range(2, n - 1):
		var u := float(i) / n; var p := a + d * u
		if v.nz._drin(p) or geo.height(p.x, p.y) > lerpf(ya, yb, u) + .2: return false            # Haus oder Huegel dazwischen
	return true
func _messen(ort: Array, stunde: float, dichte: float, minuten: float) -> void:
	while v.wagen.size(): v.weg(v.wagen[-1])
	var p: Vector2 = ort[1]; var sp := -1
	if STR.has(ort[0]):                                                                             # Mitte der laengsten Spur dieser Strasse im Ort
		var b := 0.0
		for i in netz.spuren:
			var m: Vector2 = netz.flach(i, netz._n[i] / 2)
			if netz.gut[i] and str(netz.teile[i].nm) == STR[ort[0]] and netz.l[i] > b and absf(m.x) < 900.0 and m.y > -400.0 and m.y < 1300.0: b = netz.l[i]; sp = i
		if sp < 0: _pruef("%s gefunden" % ort[0], false, "keine Spur mit diesem Namen"); return
		p = netz.flach(sp, netz._n[sp] / 2)
	else: sp = netz.naechste_spur(p, Vector2.ZERO, 60.0, true).id
	var q0: Dictionary = netz.naechste_spur(p, Vector2.ZERO, 60.0, true); var ri: Vector2 = q0.dir; var o3: Vector3 = netz.ort(q0.id, q0.s); p = q0.pos
	var kam := o3 + Vector3(0, 2.0, 0); v.kamera = kam; v._kam = kam; v.blick = Vector3(ri.x, 0, ri.y); v.dichte = dichte; v.stunde = stunde; v._rng.seed = 7; seed(7); v._erst = true
	var n := int(minuten * 60.0 / DT); var a60 := 0.0; var a150 := 0.0; var sicht := 0.0; var smax := 0; var vorbei := 0; var ges := 0.0; var gmax := 0; var a8 := 0.0; var takte := 0; var auf := 0; var ab := 0; var war := {}; var tempo := 0.0; var tz := 0; var t0 := Time.get_ticks_usec(); var us := 0
	for f in n:
		v.props.t += DT; t0 = Time.get_ticks_usec(); v.schritt(DT); us += Time.get_ticks_usec() - t0
		if f < 400: 
			if f == 399: for x in v.wagen: war[x.nr] = [x.p, _zu_sehen(x.p, kam, v.blick)]
			continue
		if f % 4: continue
		takte += 1; var jetzt := {}; var s := 0; var g := 0
		for x in v.wagen:
			var d := Vector2(x.p.x - p.x, x.p.z - p.y); var l := d.length(); var z := _zu_sehen(x.p, kam, v.blick); jetzt[x.nr] = [x.p, z]
			if netz._autobahn(x.teil()): a8 += 1.0
			else: g += 1
			if l < 60.0: a60 += 1.0
			if l < 150.0: a150 += 1.0; tempo += x.v; tz += 1
			if z: s += 1
			if war.has(x.nr):
				var e: Vector3 = war[x.nr][0]; var d0 := Vector2(e.x - p.x, e.z - p.y)
				if l < 30.0 and d0.length() < 40.0 and signf(d.dot(ri)) != signf(d0.dot(ri)) and absf(d.dot(Vector2(-ri.y, ri.x))) < (12.0 if ort[2] != "a8" else 40.0): vorbei += 1
			elif z: auf += 1; if arg.has("laut"): print("      taucht auf: %s %.0f m %s" % [x.art, l, x.p.round()])
		for nr in war: if not jetzt.has(nr) and war[nr][1]: ab += 1; if arg.has("laut"): print("      verschwindet: %.0f m %s" % [Vector2(war[nr][0].x - p.x, war[nr][0].z - p.y).length(), war[nr][0].round()])
		war = jetzt; sicht += s; smax = maxi(smax, s); ges += g; gmax = maxi(gmax, g)
	var tk := float(maxi(takte, 1)); var mi := (n - 400) * DT / 60.0
	print("%-22s %2.0f Uhr | %4.1f | %4.1f | %4.1f, %2d | %4.1f | %4.1f (%2d), A8 %4.1f | %d / %d | %3.0f | %.2f" % [ort[0], stunde, a60 / tk, a150 / tk, sicht / tk, smax, vorbei / mi, ges / tk, gmax, a8 / tk, auf, ab, tempo / maxi(tz, 1) * 3.6, us / 1000.0 / n])
	if arg.has("nur_messen"): return
	var wo := "%s %.0f Uhr" % [ort[0], stunde]
	if ort[2] != "a8" and dichte <= .71:
		_pruef(wo + ": hoechstens 14 Autos im Umkreis", gmax <= 14, str(gmax)); _pruef(wo + ": meist hoechstens 3 zu sehen", sicht / tk <= 3.0, "%.1f" % (sicht / tk))
		if stunde < 5.0: _pruef(wo + ": nachts so gut wie leer", ges / tk <= 1.6 and vorbei / mi < 1.0, "%.1f im Umkreis, %.1f je min" % [ges / tk, vorbei / mi])
		elif ort[2] == "wohn": _pruef(wo + ": Wohnstrasse fast leer", vorbei / mi <= 1.0, "%.1f je min" % (vorbei / mi))
	_pruef(wo + ": keins taucht im Blickfeld auf oder verschwindet", auf + ab == 0, "%d / %d" % [auf, ab])
