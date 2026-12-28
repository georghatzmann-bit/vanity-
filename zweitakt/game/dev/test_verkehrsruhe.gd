extends SceneTree
## FAHREN DIE AUTOS RUHIG? Ohne Bild. Tastet 60-mal je Sekunde ab, wo jeder Wagen gezeichnet wird, und misst Zappeln, Rucke, Bremslicht-Flackern, Blinker.
##   godot --headless --path . --script res://dev/test_verkehrsruhe.gd -- [--sek=120] [--dichte=1] [--orte=0,1,2,3] [--leben=res://scripts/life/life.gd] [--nur_messen] [--laut]
const DT := 1.0 / 60.0
const ORTE := [["Pforzheimer Strasse", Vector2(-155, 315)], ["Ortsmitte", Vector2(6, 822)], ["Kreuzung Leonberger", Vector2(500, 860)], ["West", Vector2(-420, 900)], ["Sued", Vector2(-40, 940)]]
var arg := {}; var v: Node; var netz: RefCounted; var fehler := 0; var gut := 0
class Ampel extends Node:
	var a: Array; var t := 0.0
	func signal_state(i: int, _d = null) -> int:
		var g := int(a[i].g); var u := fposmod(t + float(a[i].get("k", 0)) * 21.0, 62.0)
		if g == 2: u = fposmod(t, 11.0); return 2 if u < 5.0 else (3 if u < 6.5 else 0)
		if g == 0: return 2 if u < 31.0 else (3 if u < 34.0 else 0)
		return 0 if u < 37.0 else (2 if u < 55.0 else (3 if u < 58.0 else 0))
func _initialize() -> void: _lauf.call_deferred()
func _pruef(n: String, ok: bool, wert := "") -> void:
	if ok: gut += 1
	else: fehler += 1
	print("  %s  %s  (%s)" % ["ok    " if ok else "FEHLER", n, wert])
func _an(l: Array, q: float) -> float:
	if l.is_empty(): return 0.0
	var m := l.duplicate(); m.sort(); return m[mini(m.size() - 1, int(m.size() * q))]
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var w := Node3D.new(); root.add_child(w); var leben: Node3D = load(str(arg.get("leben", "res://scripts/life/life.gd"))).new(); leben.bilder = false; leben.nur = ["nichts"]; w.add_child(leben); await leben.build(null)
	v = leben.verkehr; netz = leben.netz; leben.set_process(false); v.bilder = false; v.set_process(false); v.set_physics_process(false)
	var pr := Ampel.new(); pr.a = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")).ampeln; root.add_child(pr); v.props = pr
	for o in str(arg.get("orte", "0,1,2,3,4")).split(","): _messen(ORTE[int(o)], float(arg.get("dichte", 1)), float(arg.get("sek", 120)))
	print("VERKEHRSRUHE: %d ok, %d Fehler" % [gut, fehler]); quit(1 if fehler else 0)
func _messen(ort: Array, dichte: float, sek: float) -> void:
	while v.wagen.size(): v.weg(v.wagen[-1])
	var p: Vector2 = ort[1]; var kam := Vector3(p.x, root.get_node("Geo").height(p.x, p.y) + 2.0, p.y); v.kamera = kam; v._kam = kam; v.blick = Vector3.FORWARD; v.dichte = dichte; v.stunde = 17.0; v._rng.seed = 7; seed(7); v._erst = true; v._dtp = DT
	var alt := {}; var weg := 0.0; var zuck: Array = []; var quer: Array = []; var laengs: Array = []; var ruck: Array = []; var hart := 0; var flackern := 0; var bremsungen := 0; var pendel := 0; var sprung := 0; var blink_ok := 0; var blink_kurz := 0; var blink_fehlt := 0; var schwanz := 0; var schlimm := {}
	for f in int(sek / DT):
		v.props.t += DT; v.schritt(DT)
		if f < 600: continue
		for x in v.wagen:
			var ab: float = x.p.distance_to(kam)
			if ab > 160.0 or netz._autobahn(x.teil()): alt.erase(x.nr); continue
			var t: Transform3D = x.pose(v._t); var h := Vector2(-t.basis.z.x, -t.basis.z.z).normalized(); var q := Vector2(t.origin.x, t.origin.z); var b: bool = (int(x.bits) & 2) != 0; var bl: int = int(x.bits) & 12
			var a: Dictionary = alt.get(x.nr, {})
			if arg.has("spur") and x.nr == int(arg.spur): print("   %.3f teil %d s %.2f v %.2f | Bild %.2f %.2f Nase %.2f | gerechnet %.2f %.2f Nase %.2f vers %.3f schraeg %.3f | verzug %.3f takt %.3f uhr %.3f" % [v._t, x.teil(), x.s, x.v, q.x, q.y, rad_to_deg(h.angle()), x.p.x, x.p.z, rad_to_deg(x.h.angle()), x.vers, x.schraeg, x.verzug(v._t), x.takt, x.uhr])
			if a.is_empty(): alt[x.nr] = {q = q, h = h, g = 0.0, v = float(x.v), a = 0.0, n = 0, b = b, bt = 9.0, bl = bl, blt = 0.0, teil = x.teil(), vz = 0, a5 = []}; continue
			var ds := (q - (a.q as Vector2)); var v1 := ds.length() / DT; var g := rad_to_deg((a.h as Vector2).angle_to(h)) / DT; var a1 := (v1 - float(a.v)) / DT; a.n += 1; weg += ds.length()
			if a.n > 3 and x.anh == null:
				if absf(v1 - x.v) > 6.0: sprung += 1
				if v1 > 1.5:
					zuck.append(absf(g - float(a.g))); quer.append(v1 * deg_to_rad(absf(g))); var z := (1 if g > 2.0 else (-1 if g < -2.0 else 0))
					if z != 0:
						if int(a.vz) != 0 and z != int(a.vz):
							var hin: bool = float(a.vzt) < .7; var zwei: bool = hin and float(a.get("vor", 9.0)) < 1.4; a.vor = 0.0 if hin else 9.0      # links, rechts und gleich wieder links (einmal hin und her gehoert zu Kreisel und Versatz)
							if zwei: pendel += int(netz.strasse(x.teil()) != "Mühlrain"); schlimm[netz.strasse(x.teil())] = int(schlimm.get(netz.strasse(x.teil()), 0)) + 1; if arg.has("laut") and int(schlimm[netz.strasse(x.teil())]) < 40 and (not arg.has("nur") or netz.strasse(x.teil()) == str(arg.nur)): print("      %s nr %d %.0f m, v %.1f, vers %.2f (Ziel %.2f, quer %.2f) schraeg %.3f takt %.2f, Drehung %.1f -> %.1f Grad/s, s %.1f von %.1f %s, a8 %s" % [x.art, x.nr, ab, x.v, x.vers, x.vers_z, x.quer_v, x.schraeg, x.takt, float(a.g), g, x.s, netz.l[x.teil()], x.p.round(), x.weich])
						a.vz = z; a.vzt = 0.0
					a.vzt = float(a.get("vzt", 9.0)) + DT; a.vor = float(a.get("vor", 9.0)) + DT
			a.a5.append(v1); 
			if a.a5.size() > 16:
				a.a5.pop_front(); var am: float = ((a.a5[15] + a.a5[14] + a.a5[13]) - (a.a5[0] + a.a5[1] + a.a5[2])) / 3.0 / (13.0 * DT); laengs.append(absf(am)); ruck.append(absf(am - float(a.a)) / DT if a.a5.size() > 15 and a.n > 24 else 0.0)
				if am < -4.0 and not a.get("ha", false):
					hart += 1; a.ha = true; if arg.has("laut"): print("      bremst hart: %s nr %d %.0f m, v %.1f a %.1f grund %d/%d %s s %.1f von %.1f %s, sperre %.1f schock %.1f alarm %.1f, naechster Halt %s" % [x.art, x.nr, ab, x.v, x.a, x.grund, x.grund_art, netz.strasse(x.teil()), x.s, netz.l[x.teil()], x.p.round(), x.sperre, x.schock, x.alarm, x.frei])
				elif am > -1.5: a.ha = false
				a.a = am
			if b != a.b:
				if b: bremsungen += 1
				if float(a.bt) < .45:
					flackern += 1
					if arg.has("laut"): print("      flackert: %s nr %d %.0f m, v %.1f a %.2f grund %d/%d %s bei %.0f %.0f, warte %.1f block %.1f" % [x.art, x.nr, ab, x.v, x.a, x.grund, x.grund_art, netz.strasse(x.teil()), x.p.x, x.p.z, x.warte, x.block])
				a.bt = 0.0; a.b = b
			a.bt = float(a.bt) + DT
			if bl != int(a.bl): a.bl = bl; a.blt = 0.0
			a.blt = float(a.blt) + DT
			if x.teil() != int(a.teil):
				a.teil = x.teil()
				if x.teil() >= netz.spuren and absf(netz.winkel[x.teil()]) > 45.0 and not netz.teile[netz.von[x.teil()]].j and not netz.teile[netz.nach[x.teil()]].j and a.n > 240:
					var soll := 8 if netz.winkel[x.teil()] > 0.0 else 4
					if bl & soll == 0: blink_fehlt += 1
					elif float(a.blt) < 1.4: blink_kurz += 1
					else: blink_ok += 1
			a.q = q; a.h = h; a.g = g; a.v = v1
	var km := maxf(weg / 1000.0, .001)
	print("%-20s %5.2f km | Zucken der Nase 99%% %4.2f, 99,9%% %5.2f Grad/s je Bild | Pendeln %.1f je km | quer 99%% %.1f, laengs 99%% %.1f m/s2, Ruck 99%% %.0f | hart gebremst %.2f je km | Bremslicht %.1f je km, Flackern %.1f je km | Spruenge %d | Blinker rechtzeitig %d, zu kurz %d, fehlt %d" % [ort[0], km, _an(zuck, .99), _an(zuck, .999), pendel / km, _an(quer, .99), _an(laengs, .99), _an(ruck, .99), hart / km, bremsungen / km, flackern / km, sprung, blink_ok, blink_kurz, blink_fehlt])
	if arg.has("laut"): print("    Pendeln: ", schlimm)
	if arg.has("nur_messen"): return
	# Grenzen: vorher (0.2.1) waren es 5 Grad/s je Bild, bis 15 mal Pendeln und 8 mal harte Rucke je km, Bremslicht-Flackern 2 bis 10 je km.
	# Am 27.12. wieder enger gezogen (zwischendurch 4,0 / 8 / 2,5 / 1,2): knapp ueber dem, was die Autos wirklich schaffen (3,1 / 1,3 / 0,4 / 0,4), damit ein Rueckfall auffaellt.
	# bt faengt bei 9 an: Ein Wagen, der gerade erst in den Messkreis faehrt und dort bremst, flackert nicht (6 von 7 Meldungen West kamen vom Rand bei 158 m).
	# Muehlrain zaehlt beim Pendeln NICHT mit (Ausnahme): Die Strasse windet sich dort selbst, 12 Meldungen von zwei Wagen, beide ohne seitlichen Versatz. Mit Muehlrain: Sued 3,0 je km
	_pruef(ort[0] + ": Nase zuckt nicht", _an(zuck, .99) < 3.8, "%.2f" % _an(zuck, .99)); _pruef(ort[0] + ": kein Pendeln", pendel / km < 2.0, "%.1f je km" % (pendel / km)); _pruef(ort[0] + ": Bremslicht flackert nicht", flackern / km < 1.2, "%.1f je km" % (flackern / km))
	_pruef(ort[0] + ": selten hart gebremst", hart / km < .6, "%.2f je km" % (hart / km)); _pruef(ort[0] + ": springt nicht", sprung == 0, str(sprung)); _pruef(ort[0] + ": blinkt vor dem Abbiegen", blink_fehlt == 0 and blink_kurz <= blink_ok / 8, "%d / %d / %d" % [blink_ok, blink_kurz, blink_fehlt])
