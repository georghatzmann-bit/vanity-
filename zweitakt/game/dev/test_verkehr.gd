extends SceneTree
## VERKEHR-PRUEFUNG ohne Bild (Dauertest). Aufruf in game/:
##   godot --headless --path . --script res://dev/test_verkehr.gd                                kurzer Pflichttest (Orte + Spieler + Rechenzeit), Ende 0 = gruen
##   ... -- --lang [--minuten=30] [--dichte=0.4,0.7,1.0]                                         alle Kreuzungen der Karte
##   ... -- --ort=-155,315 --minuten=16 [--dichte=0.7] [--saat=5] [--stunde=16] [--liste=20]     eine Stelle genau ansehen
##   ... -- --spieler                                                                            nur die Faelle mit Moped
##   ... -- --fahrer [--minuten=30] [--saat=1] [--polizei] [--laut]                              Dauerfahrt: ein Moped faehrt wie ein Spieler (troedelt, bremst voll, wendet, steht im Weg ...)
## Gemessen: laengstes Warten, Stau (4 und mehr stehen laenger als 8 s an einem Knoten), Durchdringungen, Autos an Hauswaenden, Frontalbegegnung, Neuaufsetzer, ms je Schritt.
const DT := 1.0 / 60.0
const ORTE := [Vector2(-155, 315), Vector2(-40, 940), Vector2(500, 860), Vector2(470, -1300), Vector2(-420, 900), Vector2(480, -1720)]
class Schein extends Node3D:
	var raeder: Variant = [] if "--auto" in OS.get_cmdline_user_args() else null          ## --auto: der Spieler faehrt den Rocks
	class St:
		var transform := Transform3D()
		var velocity := Vector3.ZERO
		var crashed := false
		var headlight := true
		var steer := 0.0
	var st: RefCounted = St.new()
	func setze(p: Vector3, d: Vector2, v: float) -> void:
		st.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP), p); st.velocity = Vector3(d.x, 0, d.y) * v; global_transform = st.transform
class Ampel extends Node:
	var a: Array; var t := 0.0
	func signal_state(i: int, _d = null) -> int:      # 0 Rot, 1 Rot-Gelb, 2 Gruen, 3 Gelb (wie props.gd)
		var g := int(a[i].g); var u := fposmod(t + float(a[i].get("k", 0)) * 21.0, 62.0)
		if g == 2: u = fposmod(t, 11.0); return 2 if u < 5.0 else (3 if u < 6.5 else 0)
		if g == 3: return 2 if u < 45.0 else (3 if u < 48.0 else 0)
		if g == 0: return 2 if u < 31.0 else (3 if u < 34.0 else 0)
		return 0 if u < 37.0 else (2 if u < 55.0 else (3 if u < 58.0 else 0))

var arg := {}; var game: Node; var geo: Node; var leben: Node3D; var v: Node; var netz: RefCounted
var knoten: Array = []                         ## [Vector2 Mitte, Ampel?] aller Kreuzungen mit Vorfahrtregeln
var _kn_g := {}; var _wand := {}; var fehler := 0; var gut := 0

func _initialize() -> void: _lauf.call_deferred()
func _pruef(name_: String, ok: bool, wert := "") -> void:
	if ok: gut += 1
	else: fehler += 1
	print("  %s  %s%s" % ["ok    " if ok else "FEHLER", name_, "  (" + wert + ")" if wert != "" else ""])

func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); arg[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); geo = root.get_node("Geo"); var w := Node3D.new(); root.add_child(w)
	leben = load("res://scripts/life/life.gd").new(); leben.bilder = false; leben.nur = ["parkend"]; w.add_child(leben); await leben.build(null); v = leben.verkehr; netz = leben.netz
	leben.set_process(false); v.bilder = false; v.set_process(false); v.set_physics_process(false); leben.parkend.set_process(false); leben.parkend.set_physics_process(false); v.stunde = float(arg.get("stunde", 16))
	if FileAccess.file_exists("res://baked/props.json"): var pr := Ampel.new(); pr.a = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")).ampeln; root.add_child(pr); v.props = pr
	_knoten(); _waende(); print("Buslinie ", v.nz.bus.size(), " Teile, ", snappedf(Array(v.nz.bus).reduce(func(a, b): return a + netz.l[b], 0.0) / 1000.0, .1), " km, schmalste Strasse ", Array(v.nz.bus).filter(func(t): return t < netz.spuren).map(func(t): return float(netz.teile[t].w)).min(), " m; Fahrlinien versetzt ", v.nz.versetzt, ", Engstellen ", v.nz.eng.size(), ", gesperrt ", Array(v.nz.gesperrt).map(func(t): return "%d %s" % [t, netz.strasse(t)]))
	var di := str(arg.get("dichte", "0.7")).split(",")
	if arg.has("ort"):
		var o := str(arg.ort).split(","); for d in di: _bericht(_messen(Vector2(float(o[0]), float(o[1])), float(d), float(arg.get("minuten", 10)), int(arg.get("saat", 5))))
	elif arg.has("lang"):
		if not arg.has("dichte"): di = PackedStringArray(["0.4", "0.7", "1.0"])
		_lang(di, float(arg.get("minuten", 30)))
	elif arg.has("spieler"): _spieler()
	elif arg.has("zufuss"): _gehen()
	elif arg.has("prof"): _prof()
	elif arg.has("fahrer"): await _dauerfahrt(float(arg.get("minuten", 30)), int(arg.get("saat", 1)))
	else:
		for i in ORTE.size(): var r := _messen(ORTE[i], [.7, .7, 1.0, .7, 1.0, .7][i], float(arg.get("minuten", 5)), 5 + i); _bericht(r); _urteil(r)
		_spieler(); _gehen()
	print("VERKEHR: %d ok, %d Fehler" % [gut, fehler]); quit(1 if fehler else 0)

# ---------------------------------------------------------------- Karte
func _knoten() -> void:
	for i in range(netz.spuren, netz.teile.size()):
		if (netz.kf[i] as Array).is_empty() or not netz.gut[i]: continue
		var p: Vector2 = netz.flach(i, netz._n[i] / 2); var da := false
		for k: Array in knoten: if (k[0] as Vector2).distance_to(p) < 17.0: k[2].append(p); k[1] = k[1] or v._amp_i[netz.von[i]] >= 0; da = true; break
		if not da: knoten.append([p, v._amp_i[netz.von[i]] >= 0, [p]])
	for k: Array in knoten: var m := Vector2.ZERO; for p: Vector2 in k[2]: m += p
	for i in knoten.size():
		var c := Vector2i((knoten[i][0] / 40.0).floor()); if not _kn_g.has(c): _kn_g[c] = []
		_kn_g[c].append(i)
## Steht in der Schlange vor einer Ampel (das ist kein Stau; die Wartezeit zaehlt trotzdem)
func _vor_ampel(x) -> bool:
	var d: float = -x.s
	for i in range(x.pi, x.pfad.size()):
		if v._amp_i[x.pfad[i]] >= 0: return true
		d += netz.l[x.pfad[i]]
		if d > 60.0: break
	return false
func _knoten_bei(p: Vector2) -> int:
	var c := Vector2i((p / 40.0).floor()); var b := -1; var bd := 32.0
	for z in 3: for x in 3: for i: int in _kn_g.get(c + Vector2i(x - 1, z - 1), []): var d: float = (knoten[i][0] as Vector2).distance_to(p); if d < bd: bd = d; b = i
	return b
func _waende() -> void:
	for b: Dictionary in geo.buildings:
		if int(b.get("f", 0)) == 1800 or float(b.get("h", 5.0)) < 1.7: continue      # Bruecken stehen auch in der Gebaeudeliste
		var p := PackedVector2Array(); for q: Array in b.p: p.append(Vector2(q[0], q[1]))
		var lo := p[0]; var hi := p[0]
		for q in p: lo = lo.min(q); hi = hi.max(q)
		for z in range(floori(lo.y / 16.0), floori(hi.y / 16.0) + 1): for x in range(floori(lo.x / 16.0), floori(hi.x / 16.0) + 1):
			var c := Vector2i(x, z); if not _wand.has(c): _wand[c] = []
			_wand[c].append(p)
func _im_haus(q: Vector2) -> float:          # Tiefe in m, 0 = draussen
	for p: PackedVector2Array in _wand.get(Vector2i((q / 16.0).floor()), []):
		if not Geometry2D.is_point_in_polygon(q, p) or not Geometry2D.is_point_in_polygon(q + Vector2(.013, .007), p): continue      # der Punkttest irrt sich ganz selten
		var d := 9.0; for i in p.size(): d = minf(d, q.distance_to(Geometry2D.get_closest_point_to_segment(q, p[i], p[(i + 1) % p.size()])))
		return d
	return 0.0

func _ecken(x, a := 0.0) -> PackedVector2Array:
	var p := Vector2(x.p.x, x.p.z); var r: Vector2 = Vector2(-x.h.y, x.h.x) * (float(x.breit) * .5 - a); return PackedVector2Array([p + x.h * (x.bug - a) + r, p + x.h * (x.bug - a) - r, p - x.h * (x.heck - a) - r, p - x.h * (x.heck - a) + r])
func _anh_ecken(x) -> PackedVector2Array:
	var h: Vector2 = x.anh.h; var k: Vector2 = Vector2(x.p.x, x.p.z) - x.h * x.anh.vorn; var r: Vector2 = Vector2(-h.y, h.x) * x.anh.breit * .5; var bu := float(x.anh.info.bug); var he := float(x.anh.info.heck); return PackedVector2Array([k + h * bu + r, k + h * bu - r, k - h * he - r, k - h * he + r])
## Rechtecke gegeneinander (Trennachsen). Rueckgabe: Tiefe der Durchdringung in m, 0 = frei
func _tiefe(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var t := 1e9
	for h: Vector2 in [(a[0] - a[3]).normalized(), (a[0] - a[1]).normalized(), (b[0] - b[3]).normalized(), (b[0] - b[1]).normalized()]:
		var a0 := 1e9; var a1 := -1e9; var b0 := 1e9; var b1 := -1e9
		for p in a: a0 = minf(a0, p.dot(h)); a1 = maxf(a1, p.dot(h))
		for p in b: b0 = minf(b0, p.dot(h)); b1 = maxf(b1, p.dot(h))
		t = minf(t, minf(a1 - b0, b1 - a0))
		if t <= 0.0: return 0.0
	return t

# ---------------------------------------------------------------- Messlauf
func _leeren() -> void:
	while v.wagen.size(): v.weg(v.wagen[-1])
	v._erst = true
	for k in v.statistik: v.statistik[k] = 0
func _messen(ort: Vector2, dichte: float, minuten: float, saat: int, tab := {}) -> Dictionary:
	_leeren(); game.player = null; v.dichte = dichte; v._rng.seed = saat; seed(saat); v.kamera = Vector3(ort.x, 20, ort.y); v._kam = v.kamera; v.blick = Vector3.FORWARD
	var r := {ort = ort, dichte = dichte, minuten = minuten, warten = 0.0, wo = {}, stau = 0.0, stau_wo = -1, tief = {}, haus = {}, front = {}, ring = {}, tempo = 0.0, ms = 0.0, ms95 = 0.0, ms_max = 0.0, wagen = 0.0, knoten = {}}
	var steht := {}; var n := int(minuten * 60.0 / DT); var zeiten := PackedInt32Array(); var tn := 0; var takte := 0; var stau_z := {}; var kn_t := {}
	for f in n:
		v.props.t += DT; var t0 := Time.get_ticks_usec(); v.schritt(DT); zeiten.append(Time.get_ticks_usec() - t0)
		if f % 12 or f < 600: continue
		takte += 1; var da := {}
		for x in v.wagen:
			tn += 1; r.tempo += x.v; var p2 := Vector2(x.p.x, x.p.z); var rot: bool = x.halt_t > 0.0
			var t: float = float(steht.get(x.nr, 0.0)) + .2 if x.v < .3 and not rot else 0.0; steht[x.nr] = t; var kn := _knoten_bei(p2) if x.v < .3 and not _vor_ampel(x) else -1
			if t > 0.0 and kn >= 0: da[kn] = int(da.get(kn, 0)) + int(t > 8.0); if t > float(r.knoten.get(kn, 0.0)): r.knoten[kn] = t
			if t > r.warten: r.warten = t; r.wo = {nr = x.nr, art = x.art, p = p2.round(), teil = x.teil(), s = snappedf(x.s, .1), l = snappedf(netz.l[x.teil()], .1), warte = snappedf(x.warte, .1), block = snappedf(x.block, .1), min = snappedf(f * DT / 60.0, .1)}
			if x.ab > 260.0 and f % 60: continue
			var e := _ecken(x, .05); var alle := [e, _anh_ecken(x)] if x.anh else [e]
			for q: PackedVector2Array in alle: for i in 4: for e2: Vector2 in [q[i], (q[i] + q[(i + 1) % 4]) * .5]:
				var t_ := _im_haus(e2)
				if t_ > .10 and (not r.haus.has(x.nr) or r.haus[x.nr][0] < t_): r.haus[x.nr] = [snappedf(t_, .01), x.art, p2.round(), x.teil(), "vers %.1f" % x.vers]
		for i in leben.verkehr.nz.ringe.size():
			var m: Vector2 = leben.verkehr.nz.ringe[i].mitte; if m.distance_to(ort) > 300.0: continue
			if v.wagen.filter(func(x): return x.v < .3 and Vector2(x.p.x, x.p.z).distance_to(m) < 24.0).size() >= 4: r.ring[i] = float(r.ring.get(i, 0.0)) + 1.0
		for kn: int in da:
			if da[kn] >= 4 and not knoten[kn][1]: stau_z[kn] = float(stau_z.get(kn, 0.0)) + 1.0
		for i in v.wagen.size():
			var x = v.wagen[i]
			for j in range(i + 1, v.wagen.size()):
				var y = v.wagen[j]; var d2: float = x.p.distance_squared_to(y.p)
				if x.ab > 330.0 or d2 > (900.0 if x.anh or y.anh else 200.0) or absf(x.p.y - y.p.y) > 3.0: continue
				if x.p.x > 395 and x.p.x < 545 and x.p.z < -1640 and x.p.z > -1770 and netz._autobahn(x.teil()) != netz._autobahn(y.teil()): continue      # Bruecke, ohne Gelaende auf gleicher Hoehe
				var xe := _ecken(x); var ye := _ecken(y); var t := _tiefe(xe, ye)
				if x.anh: t = maxf(t, _tiefe(_anh_ecken(x), ye))
				if y.anh: t = maxf(t, _tiefe(xe, _anh_ecken(y)))
				if t > .12:
					var k := "%d-%d" % [x.nr, y.nr]
					if arg.has("akte") and not _akten.has(k) and t > float(arg.akte): _akten[k] = 1; _akte(x, y, f * DT)
					if not r.tief.has(k) or r.tief[k][0] < t: r.tief[k] = [snappedf(t, .01), x.art, y.art, Vector2(x.p.x, x.p.z).round(), "teile %d %d" % [x.teil(), y.teil()], "s %.1f %.1f" % [x.s, y.s], "v %.1f %.1f" % [x.v, y.v], "vers %.1f %.1f" % [x.vers, y.vers], "ueber %s %s" % [x.ueber, y.ueber], "min %.2f" % (f * DT / 60.0), "Winkel %.0f" % rad_to_deg(x.h.angle_to(y.h)), "nur Blech %.2f" % _tiefe(xe, ye), "auf %d %d" % [x.grund, y.grund]]
				if x.h.dot(y.h) < -.7 and d2 < 150.0 and (absf(x.vers) > 1.0 or absf(y.vers) > 1.0):
					var q := Vector2(y.p.x - x.p.x, y.p.z - x.p.z); if q.dot(x.h) > 0.0 and absf(q.dot(Vector2(-x.h.y, x.h.x))) < (x.breit + y.breit) * .5 and x.v + y.v > 2.0: r.front["%d-%d" % [x.nr, y.nr]] = [Vector2(x.p.x, x.p.z).round(), "v %.1f %.1f" % [x.v, y.v]]
		if arg.has("warum") and f % 60 == 0: _warum(f * DT)
		if arg.has("akte") and f % 24 == 0:                                                                                # --akte=0.3: Vorgeschichte beider Wagen bei jeder Durchdringung ueber 0,3 m
			for x in v.wagen: if x.ab < 330.0: (_akten.get_or_add(x.nr, []) as Array).append([f * DT, x.teil(), x.s, x.v, x.a, x.frei, x.grund, x.grund_art, x.warte, x.laesst, x.vorgel])
		if arg.has("folge") and f % int(arg.get("schritt", 60)) == 0:                                                   # --folge=19: ein Wagen Sekunde fuer Sekunde
			for x in v.wagen: if str(x.nr) in str(arg.folge).split("+") and (x.stand > 8.0 or f * DT > float(arg.get("ab", 1e9))):
				print("  %.1f s: %d teil %d s %.1f v %.1f a %.1f steht %.0f warte %.0f art %d auf %d, bitte %.0f..%.0f %s" % [f * DT, x.nr, x.teil(), x.s, x.v, x.a, x.stand, x.warte, x.grund_art, x.grund, x.bitte_t, x.bitte_zu, v._bitte])
				for y in v.wagen: if y.nr == x.grund: print("        %d teil %d s %.1f/%.1f v %.1f a %.1f laesst %d frei %d warte %.1f dann %s" % [y.nr, y.teil(), y.s, netz.l[y.teil()], y.v, y.a, y.laesst, y.frei, y.warte, y.pfad.slice(y.pi + 1, y.pi + 4)])
		if f % 3600 == 0: tab["%.0f" % (f / 3600.0)] = v.wagen.size()
	for kn: int in stau_z: var q: float = 100.0 * stau_z[kn] / takte; kn_t[kn] = q; if q > r.stau: r.stau = q; r.stau_wo = kn
	for i in r.ring: r.ring[i] = 100.0 * r.ring[i] / takte
	r.stau_alle = kn_t; zeiten.sort(); var su := 0
	for z in zeiten: su += z
	r.ms = su / 1000.0 / n; r.ms95 = zeiten[int(n * .95)] / 1000.0; r.ms_max = zeiten[-1] / 1000.0; r.tempo = r.tempo / maxi(tn, 1) * 3.6; r.wagen = float(tn) / maxi(takte, 1); r.stat = v.statistik.duplicate(); return r

var _gesagt := {}
## --warum=30: wer laenger steht, wird samt Kette gemeldet (auf wen wartet er, auf wen wartet der ...)
func _warum(t: float) -> void:
	var nr := {}; for x in v.wagen: nr[x.nr] = x
	for x in v.wagen:
		if x.stand < float(arg.warum) or _gesagt.has(x.nr) or _gesagt.size() > int(arg.get("faelle", 6)): continue
		_gesagt[x.nr] = true; print("  Minute %.1f: %d steht %.0f s" % [t / 60.0, x.nr, x.stand]); var y = x
		for k in 7:
			print("      %d %s teil %d (%s) s %.1f/%.1f dann %s  frei %d warte %.0f art %d auf %d a %.1f  %s" % [y.nr, y.art, y.teil(), netz.strasse(y.teil()), y.s, netz.l[y.teil()], y.pfad.slice(y.pi + 1, y.pi + 4), y.frei, y.warte, y.grund_art, y.grund, y.a, Vector2(y.p.x, y.p.z).round()])
			if not nr.has(y.grund): break
			y = nr[y.grund]
func _bericht(r: Dictionary) -> void:
	print("\n%s  Dichte %.1f  %.0f min: Wagen %.0f, Tempo %.0f km/h, laengstes Warten %.0f s, Stau hoechstens %.0f %% %s, Durchdringungen %d, Hauswand %d, frontal %d, %.2f ms (95 %% %.2f, max %.1f)" % [r.ort, r.dichte, r.minuten, r.wagen, r.tempo, r.warten, r.stau, knoten[r.stau_wo][0].round() if r.stau_wo >= 0 else "", r.tief.size(), r.haus.size(), r.front.size(), r.ms, r.ms95, r.ms_max])
	print("   ", r.stat, "  laengstes: ", r.wo); var li := int(arg.get("liste", 4))
	for g: String in ["tief", "haus", "front"]: var i := 0; for k in r[g]: print("    ", g, " ", k, " ", r[g][k]); i += 1; if i >= li: break
	for i in r.ring: print("    Kreisel ", v.nz.ringe[i].mitte.round(), ": 4 und mehr stehen %.0f %% der Zeit" % r.ring[i])
	var kn: Array = r.knoten.keys(); kn.sort_custom(func(a, b): return r.knoten[a] > r.knoten[b])
	for k: int in kn.slice(0, 3): print("    Knoten ", (knoten[k][0] as Vector2).round(), " Ampel" if knoten[k][1] else "", " laengstes Warten %.0f s, Stau %.0f %%" % [r.knoten[k], float(r.stau_alle.get(k, 0.0))])
func _urteil(r: Dictionary) -> void:
	var o := "%s Dichte %.1f: " % [r.ort, r.dichte]
	_pruef(o + "niemand wartet laenger als 60 s", r.warten < 60.0, "%.0f s" % r.warten); _pruef(o + "Stau unter 15 % der Zeit", r.stau < 15.0, "%.0f %%" % r.stau); _pruef(o + "keine Durchdringung", r.tief.is_empty(), str(r.tief.size()))
	_pruef(o + "kein Auto in einer Hauswand", r.haus.is_empty(), str(r.haus.size())); _pruef(o + "keine Frontalbegegnung", r.front.is_empty(), str(r.front.size())); _pruef(o + "Rechenzeit <= 1,5 ms", r.ms <= 1.5, "%.2f ms" % r.ms)

## Alle Kreuzungen: Kamerastandorte so legen, dass jede hoechstens 230 m entfernt ist
var _akten := {}
func _akte(x, y, t: float) -> void:
	print("  AKTE %.1f s bei %s  %s %d / %s %d" % [t, Vector2(x.p.x, x.p.z).round(), x.art, x.nr, y.art, y.nr])
	for w in [x, y]:
		var z := ""
		for q: Array in (_akten.get(w.nr, []) as Array).slice(-13): z += "\n      %.1f teil %d s %.1f v %.1f a %.1f frei %d auf %d/%d warte %.0f laesst %d vor %.0f" % q
		print("    ", w.nr, " Weg ", w.pfad.slice(maxi(0, w.pi - 2), w.pi + 3), z)
func _lang(di: PackedStringArray, minuten: float) -> void:
	var offen: Array = range(knoten.size()); var orte: Array[Vector2] = []
	while offen.size():
		var best := -1; var bz := 0
		for i: int in offen:
			var z := 0
			for j: int in offen: if (knoten[i][0] as Vector2).distance_to(knoten[j][0]) < 230.0: z += 1
			if z > bz: bz = z; best = i
		var m: Vector2 = knoten[best][0]; orte.append(m); offen = offen.filter(func(j): return (knoten[j][0] as Vector2).distance_to(m) >= 230.0)
	var von := int(arg.get("von", 0)); var bis_ := int(arg.get("bis", orte.size())); print(knoten.size(), " Kreuzungen, ", orte.size(), " Standorte, hier ", von, " bis ", bis_ - 1)
	for d in di:
		var su := {n = 0, tief = 0, haus = 0, front = 0, haenger = 0, sichtbar = 0}; var warten := 0.0; var stau := 0.0; var ms := 0.0; var kn := {}; var st := {}
		for i in range(von, mini(bis_, orte.size())):
			var r := _messen(orte[i], float(d), minuten, 100 + i); _bericht(r); su.n += 1; su.tief += r.tief.size(); su.haus += r.haus.size(); su.front += r.front.size(); su.haenger += int(r.stat.haenger); su.sichtbar += int(r.stat.get("sichtbar", 0)); warten = maxf(warten, r.warten); stau = maxf(stau, r.stau); ms += r.ms
			for k in r.knoten: kn[k] = maxf(float(kn.get(k, 0.0)), r.knoten[k])
			for k in r.stau_alle: st[k] = maxf(float(st.get(k, 0.0)), r.stau_alle[k])
		var ks: Array = kn.keys(); ks.sort_custom(func(a, b): return kn[a] > kn[b])
		print("\nSUMME Dichte ", d, ": ", su, "  laengstes Warten %.0f s, Stau hoechstens %.0f %%, %.2f ms, Kreuzungen mit Verkehr %d, davon Warten > 60 s: %d, > 30 s: %d" % [warten, stau, ms / maxi(su.n, 1), kn.size(), ks.filter(func(k): return kn[k] > 60.0).size(), ks.filter(func(k): return kn[k] > 30.0).size()])
		for k: int in ks.slice(0, 8): print("    ", (knoten[k][0] as Vector2).round(), " Ampel" if knoten[k][1] else "", " Warten %.0f s, Stau %.0f %%" % [kn[k], float(st.get(k, 0.0))])

# ---------------------------------------------------------------- Faelle mit Moped und Streife (leere Strasse, nur gesetzte Wagen)
const STRASSE := 9                             ## Leonberger Strasse, 273 m, mit Gegenspur
class Wache extends Node3D:                    ## Streife fuer den Test: nur die Felder, die verkehr.gd liest
	var h := Vector2(0, -1); var p := Vector2.ZERO; var v := 0.0; var y := 0.0; var sonder := false; var wagen: Array = []
var _m: Schein
func _leer(ab: float) -> void:
	_leeren(); v.dichte = 0.0; v._erst = false; v._rng.seed = 3; var o: Vector3 = netz.ort(STRASSE, ab); v.kamera = o; v._kam = o; v.streife = null; v.spieler = {}
	if _m == null: _m = Schein.new(); root.add_child(_m)
	game.player = _m; _m.st.crashed = false
## Moped auf der Fahrlinie: s Meter, quer (+ rechts), Tempo, Nase (rad)
func _moped(s: float, quer: float, tempo: float, nase := 0.0, umgekehrt := false) -> void:
	var p: Vector3 = netz.ort(STRASSE, s); var d: Vector2 = netz.richtung(STRASSE, s); var r := Vector2(-d.y, d.x); if umgekehrt: d = -d
	_m.setze(p + Vector3(r.x, 0, r.y) * quer, d, tempo); if nase != 0.0: _m.st.transform.basis = _m.st.transform.basis * Basis(Vector3.RIGHT, nase); _m.global_transform = _m.st.transform
func _spalt(w) -> float:                       ## Luft zwischen Blech und Moped (0,35 m Lenkerhaelfte), negativ = Treffer
	var q := Vector2(_m.st.transform.origin.x - w.p.x, _m.st.transform.origin.z - w.p.z); var x: float = maxf(q.dot(w.h) - w.bug, -w.heck - q.dot(w.h)); var y: float = absf(q.dot(Vector2(-w.h.y, w.h.x))) - w.breit * .5
	return Vector2(maxf(x, 0.0), maxf(y, 0.0)).length() - .35 if x > 0.0 or y > 0.0 else maxf(x, y) - .35
func _spieler() -> void:
	print("\nMoped und Streife"); var g: int = v.nz.gegen(netz, STRASSE); var w; var w2; var nah := 9.0; var li := 0.0; var mi := 0.0; var s := 0.0; var t_hupe := -1.0; var steht_ab := -1.0; var da := false
	# 1 steht mitten in der Spur, Gegenverkehr laesst kein Ueberholen zu
	_leer(150); w = v.setze("kompakt", STRASSE, 30.0); 
	for f in 60 * 26:
		if f % 90 == 0 and f < 60 * 22: v.setze("klein", g, 5.0)
		_moped(150, 0.0, 0.0); v.schritt(DT); nah = minf(nah, _spalt(w))
		if w.v < 1.5 and steht_ab < 0.0: steht_ab = f * DT
		if v.statistik.hupen and t_hupe < 0.0: t_hupe = f * DT - steht_ab
	_pruef("Moped steht im Weg: Auto haelt an", nah > .3 and steht_ab > 0.0, "Abstand %.1f m" % nah); _pruef("hupt erst nach mehr als 8 s, und nur einmal", t_hupe > 8.0 and t_hupe < 13.0 and v.statistik.hupen == 1, "%.1f s, %d mal" % [t_hupe, v.statistik.hupen])
	# 2 Strasse frei: vorbei mit Abstand und wieder auf die eigene Spur
	nah = 9.0
	for f in 60 * 24:
		_moped(150, 0.0, 0.0); v.schritt(DT); if w in v.wagen: nah = minf(nah, _spalt(w)); li = minf(li, w.vers); da = da or w.teil() != STRASSE or w.s > 165.0
		if arg.has("laut") and f % 60 == 0: print('    t %.1f auto s %.1f v %.1f a %.1f vers %.2f ziel %.2f ueber %s folgt %.1f rueck %.1f block %.1f' % [f * DT, w.s, w.v, w.a, w.vers, w.vers_z, w.ueber, w.folgt, w.rueck, w.block])
	_pruef("Gegenspur frei: faehrt mit Abstand vorbei", da and nah > .75, "Abstand %.2f m, Versatz %.1f m" % [nah, li]); _pruef("ordnet sich wieder ein", absf(w.vers) < .4, "%.2f m" % w.vers)
	# 3 langsames Moped mit 20 km/h
	_leer(60); w = v.setze("kombi", STRASSE, 20.0); s = 50.0; nah = 9.0; var seite := 9.0; da = false
	for f in 60 * 26:
		s += 5.6 * DT; _moped(s, .5, 5.6); v.schritt(DT); if not w in v.wagen: break
		nah = minf(nah, _spalt(w)); var q := Vector2(_m.st.transform.origin.x - w.p.x, _m.st.transform.origin.z - w.p.z); if absf(q.dot(w.h)) < 2.0: seite = minf(seite, absf(q.dot(Vector2(-w.h.y, w.h.x))) - w.breit * .5 - .35)
		da = da or q.dot(w.h) < -8.0
		if arg.has("laut") and f % 30 == 0: print('    t %.1f moped %.0f auto s %.1f v %.1f a %.1f vers %.2f ziel %.2f ueber %s nerv %.1f vor %.1f reihe %s wild %.1f' % [f * DT, s, w.s, w.v, w.a, w.vers, w.vers_z, w.ueber, w.nerv, q.dot(w.h), v.spieler.reihe, v.spieler.wild])
	_pruef("ueberholt langsames Moped", da, "Moped bei %.0f m, Ueberholer %d" % [s, v.statistik.ueberholt]); _pruef("Seitenabstand mindestens 1,1 m", seite > 1.1 and nah > .9, "%.2f m" % seite)
	# 4 dasselbe mit Gegenverkehr: keine Frontalbegegnung
	var front := 99.0; var vorbei := 0; nah = 99.0; var treff := {}; var gleich := 0; var je := {}
	for lauf in 24:                                                                            # der Entgegenkommende taucht jedes Mal ein Stueck naeher oder spaeter auf
		_leer(60); w = v.setze("suv", STRASSE, 15.0); s = 45.0; var los: float = 30.0 * float(lauf % 6); var weit: float = 95.0 + 22.0 * float(lauf / 6)
		for f in 60 * 24:
			if f >= los and int(f - los) % 260 == 0 and netz.l[g] - w.s - weit > 3.0: v.setze("klein", g, maxf(3.0, netz.l[g] - w.s - weit))
			s += 5.0 * DT; _moped(s, .4, 5.0); v.schritt(DT); if not w in v.wagen: break
			nah = minf(nah, _spalt(w))
			for x in v.wagen: if x != w and x.h.dot(w.h) < -.6 and x.p.distance_to(w.p) < 12.0: treff[Vector2i(lauf, x.nr)] = 1; gleich += int(w.vers < -1.0); var tf := _tiefe(_ecken(w), _ecken(x)); front = minf(front, -tf if tf > 0.0 else absf((Vector2(x.p.x - w.p.x, x.p.z - w.p.z)).dot(Vector2(-w.h.y, w.h.x))) - (x.breit + w.breit) * .5); je[lauf] = minf(je.get(lauf, 9.0), snappedf(-tf if tf > 0.0 else front, .01))
			if arg.has("laut") and f % 30 == 0 and lauf == int(arg.laut): print('    lauf %d t %.0f moped %.0f auto %.0f v %.1f vers %.2f ueber %s gegen %s' % [lauf, f * DT, s, w.s, w.v, w.vers, w.ueber, v.wagen.filter(func(x): return x != w).map(func(x): return "%d:%.0f" % [x.teil(), x.s])])
			if Vector2(_m.st.transform.origin.x - w.p.x, _m.st.transform.origin.z - w.p.z).dot(w.h) < -5.0: vorbei += 1; break
	if arg.has("laut"): print("    je Runde ", je)
	_pruef("mit Gegenverkehr: keine Beruehrung", front > .1 and nah > .3, "Luft zum Gegenverkehr %.2f m, zum Moped %.2f m, %d von 24 vorbei, %d Begegnungen" % [front, nah, vorbei, treff.size()]); _pruef("dabei wirklich Gegenverkehr getroffen", treff.size() >= 20, "%d Wagen, in %d Takten war das Auto dabei ausgeschert" % [treff.size(), gleich])
	# 5 Wheelie in Schlangenlinien: dahinter bleiben, nicht in den Gegenverkehr ausweichen
	for hoch: float in [.6, 0.0]:
		_leer(60); w = v.setze("kompakt", STRASSE, 20.0); s = 48.0; nah = 99.0; li = 0.0
		for f in 60 * 22: s += 7.5 * DT; _moped(s, sin(f * DT * 2.6) * 1.3, 7.5, hoch); v.schritt(DT); nah = minf(nah, _spalt(w)); li = minf(li, w.vers)
		_pruef("Wheelie mit Schlenkern" if hoch > 0.0 else "Schlangenlinie ohne Wheelie", nah > 1.0 and li > -.5, "Abstand %.1f m, Versatz nach links %.2f m" % [nah, -li])
	# 6 Moped kommt auf der eigenen Spur entgegen
	_leer(120); w = v.setze("limo", STRASSE, 30.0); s = 200.0; li = 0.0; var v_min := 99.0
	for f in 60 * 8:
		if s > 32.0: s -= 9.0 * DT
		_moped(s, -.3, 9.0, 0.0, true); v.schritt(DT)
		if s > w.s: li = minf(li, w.vers); v_min = minf(v_min, w.v)
	_pruef("Geisterfahrer-Moped: bremst und bleibt auf seiner Spur", li > -.5 and v_min < 3.0 and v.statistik.hupen <= 1, "langsamstes Tempo %.0f km/h, links %.2f m, gehupt %d (hoechstens einmal)" % [v_min * 3.6, -li, v.statistik.hupen])
	# 7 Vollbremsung vor dem Auto
	_leer(60); w = v.setze("transporter", STRASSE, 25.0); s = 43.0; nah = 9.0; var vm := 12.5; w.v = 12.5
	for f in 60 * 8:
		if f > 60: vm = maxf(0.0, vm - 8.0 * DT)
		s += vm * DT; _moped(s, 0.0, vm); v.schritt(DT); nah = minf(nah, _spalt(w))
	_pruef("Vollbremsung vor dem Auto: kein Auffahren", nah > .1, "Abstand %.1f m" % nah)
	# 8 Blaulicht von hinten
	var st := Wache.new(); root.add_child(st); st.wagen = [st]; game.player = null
	_leer(100); game.player = null; v.streife = st; w = v.setze("kompakt", STRASSE, 60.0); st.sonder = true; s = 5.0; mi = 0.0; v_min = 99.0
	for f in 60 * 7: s += 16.0 * DT; var o3: Vector3 = netz.ort(STRASSE, minf(s, 270.0)); st.p = Vector2(o3.x, o3.z); st.y = o3.y; st.h = netz.richtung(STRASSE, minf(s, 270.0)); st.v = 16.0; v.schritt(DT); mi = maxf(mi, w.vers); if s < w.s: v_min = minf(v_min, w.v)
	_pruef("Blaulicht von hinten: rechts ran und langsam", mi > .6 and v_min < 6.0, "Versatz %.2f m, %.0f km/h" % [mi, v_min * 3.6])
	# 9 Streife steht in der Schlange: nicht ueberholen. Steht sie allein am Rand, dann schon
	for allein: bool in [false, true]:
		_leer(140); game.player = null; v.streife = st; st.sonder = false; st.v = 0.0; w2 = null
		if not allein: w2 = v.setze("kombi", STRASSE, 150.0, {tempo = 0.01, v = 0.0})
		var o4: Vector3 = netz.ort(STRASSE, 140.0); st.p = Vector2(o4.x, o4.z); st.y = o4.y; st.h = netz.richtung(STRASSE, 140.0); w = v.setze("klein", STRASSE, 60.0); da = false; li = 0.0; var t := 0.0
		for f in 60 * 20:
			v.schritt(DT); li = minf(li, w.vers); t = maxf(t, _tiefe(_ecken(w), PackedVector2Array([st.p + st.h * 3.4 + Vector2(-st.h.y, st.h.x) * .9, st.p + st.h * 3.4 - Vector2(-st.h.y, st.h.x) * .9, st.p - st.h * 1.1 - Vector2(-st.h.y, st.h.x) * .9, st.p - st.h * 1.1 + Vector2(-st.h.y, st.h.x) * .9])))
			if arg.has("laut") and allein and f % 30 == 0: print('    t %.1f auto s %.1f v %.1f a %.1f vers %.2f ziel %.2f ueber %s nerv %.1f block %.1f reihe %s' % [f * DT, w.s, w.v, w.a, w.vers, w.vers_z, w.ueber, w.nerv, w.block, st.get_meta("reihe", false)])
		if allein: _pruef("Streife steht allein: vorbei ohne Beruehrung", (w.s > 150.0 or w.teil() != STRASSE) and t < .05, "s %.0f, Tiefe %.2f" % [w.s, t])
		else: _pruef("Streife in der Schlange: Auto bleibt dahinter", li > -.4 and w.s < 140.0 and t < .05, "links %.2f m" % -li)
	# 10 Moped steht auf der Strassenmitte, von beiden Seiten kommt ein Auto: beide muessen rechts vorbei. 
	for quer: float in [-1.35, -1.6]:
		_leer(150); v.streife = null; w = v.setze("klein", STRASSE, 95.0); var gs: Dictionary = netz.naechste_spur(Vector2(netz.ort(STRASSE, 150.0).x, netz.ort(STRASSE, 150.0).z), -netz.richtung(STRASSE, 150.0), 9.0, true); w2 = v.setze("klein", int(gs.id), maxf(2.0, float(gs.s) - 55.0)); nah = 9.0; mi = 0.0; s = 0.0
		for f in 60 * 45: _moped(150, quer, 0.0); v.schritt(DT); nah = minf(nah, minf(_spalt(w) if not w.tot else 9.0, _spalt(w2) if not w2.tot else 9.0)); mi = maxf(mi, w.stand); s = maxf(s, w2.stand)
		_pruef("Moped auf der Mitte (%.2f m): beide Autos kommen vorbei" % quer, mi < 20.0 and s < 20.0 and nah > .1, "laengstes Stehen %.0f / %.0f s, Abstand %.2f m" % [mi, s, nah])
	# 11 Moped steht knapp links in der Spur, zwei Autos stehen schon dicht dahinter. Bis 0.2.2 kamen sie nie weg (Kontrollstelle, 108 s)
	for luft0: float in [1.4, 3.0]:
		_leer(150); v.streife = null; w = v.setze("klein", STRASSE, 150.0 - 2.8 - luft0, {v = 0.0}); w2 = v.setze("klein", STRASSE, 144.6 - 2.8 - luft0, {v = 0.0}); nah = 9.0; da = false
		for f in 60 * 40: _moped(150, -1.4, 0.0); v.schritt(DT); nah = minf(nah, minf(_spalt(w) if not w.tot else 9.0, _spalt(w2) if not w2.tot else 9.0)); da = da or (w.tot or w.teil() != STRASSE or w.s > 156.0) and (w2.tot or w2.teil() != STRASSE or w2.s > 156.0)
		_pruef("Moped knapp links, %.1f m davor zwei Autos: beide kommen vorbei" % luft0, da and nah > .02, "s %.0f / %.0f, Abstand %.2f m" % [w.s, w2.s, nah])
	st.queue_free(); v.streife = null; _parkende(); _leeren()

## Kein parkendes Auto darf in eine befahrene Spur ragen
func _parkende() -> void:
	var schlecht := 0; var pa: Node = leben.parkend; var zahl := 0
	for i in pa.n:
		if pa.ort[i].x > 5000.0: continue
		zahl += 1; var p := Vector2(pa.ort[i].x, pa.ort[i].z); var f: Dictionary = pa.Kat.info(pa.ARTEN[pa.typ[i]]); var h := Vector2(-sin(pa.gier[i]), -cos(pa.gier[i])); var re := Vector2(-h.y, h.x); var u: PackedInt32Array = netz.umkreis(p, 14.0); var x := false
		var teile := {}
		for k in range(0, u.size(), 2):
			if netz.gut[u[k]]: teile[u[k]] = 1; for c in netz.nx[u[k]]: if netz.gut[c]: teile[c] = 1
		for t: int in teile: for m in netz._n[t]:
			var q: Vector2 = netz.flach(t, m) - p; if q.dot(h) < f.bug + .85 and q.dot(h) > -f.heck - .85 and absf(q.dot(re)) < f.B * .5 + .85: x = x or Vector2(maxf(maxf(-f.heck - q.dot(h), q.dot(h) - f.bug), 0.0), maxf(absf(q.dot(re)) - f.B * .5, 0.0)).length() < .85
		if x: schlecht += 1
	_pruef("Parkende Autos blockieren keine Spur", schlecht == 0, "%d von %d, vorher entfernt %d" % [schlecht, zahl, leben.geraeumt])

# ================================================================ Dauerfahrt: ein Moped, das sich wie ein Spieler benimmt
## Faehrt auf dem Strassennetz und macht dabei alles, was Spieler so machen. Je Laune: Gewicht, Dauer in Sekunden.
const LAUNEN := {normal = [5.0, 12.0], troedel = [2.0, 14.0], vollbremse = [2.0, 5.0], stoppie = [1.5, 4.0], wheelie = [2.0, 7.0], steht = [1.2, 7.0], steht_lang = [.7, 26.0], wenden = [1.0, 9.0], gegen = [1.0, 7.0], rand = [1.0, 12.0], mitte = [1.2, 12.0], sturz = [.7, 7.0], schlenkern = [1.0, 8.0], draengeln = [.8, 10.0], wheeliebremse = [1.5, 6.0], drift = [1.5, 3.5], quer = [1.0, 9.0]}
class Fahrer extends RefCounted:
	var v: Node; var n: RefCounted; var m: Node3D; var st: RefCounted; var rng := RandomNumberGenerator.new()
	var pfad := PackedInt32Array(); var pi := 0; var s := 0.0; var tempo := 8.0; var quer := .3; var quer_z := .3; var fall := "normal"; var t := 4.0; var frech := false; var frei := false
	var p := Vector2.ZERO; var h := Vector2(0, -1); var dreh := 0.0; var ziel_spur := -1; var ziel_h := Vector2.ZERO; var faelle := {}; var letzt := {}; var uhr := 0.0; var ignoriert := -99.0; var y := 0.0; var wagt := 0.0; var gier := 0.0
	func start(spur: int, ab: float) -> void:
		pfad = PackedInt32Array([spur]); pi = 0; s = ab; frei = false; tempo = 6.0; _weiter(); _hin(0.0)
	func _weiter() -> void:
		if pi > 8: pfad = pfad.slice(pi - 3); pi = 3
		while pfad.size() - pi < 12:
			var e := pfad[-1]
			if e >= n.spuren: pfad.append(n.nach[e]); continue
			var best := -1; var bw := 0.0
			for c in n.nx[e]:
				var z: int = n.nach[c]
				if not n.gut[z] or str(n.teile[z].k).begins_with("motorway"): continue
				var g: float = rng.randf_range(.3, 1.0) * float({secondary = 1.0, tertiary = 1.0, residential = .8}.get(str(n.teile[z].k), .2))
				if absf(n.winkel[c]) > 130.0: g *= .01
				if g > bw: bw = g; best = c
			if best < 0: break
			pfad.append(best)
	func _laune() -> void:
		var su := 0.0
		for k: String in LAUNEN: su += LAUNEN[k][0]
		var z := rng.randf() * su
		for k: String in LAUNEN:
			z -= LAUNEN[k][0]
			if z <= 0.0: fall = k; break
		if fall in ["wenden", "gegen"] and (pfad[pi] >= n.spuren or v.nz.gegen(n, pfad[pi]) < 0 or n.l[pfad[pi]] - s < 30.0 or n.teile[pfad[pi]].j): fall = "normal"
		t = LAUNEN[fall][1] * rng.randf_range(.7, 1.3); faelle[fall] = int(faelle.get(fall, 0)) + 1; frech = rng.randf() < .2; wagt = 0.0
		quer_z = {rand = 1.15, mitte = -1.25, gegen = -3.1}.get(fall, rng.randf_range(-.3, .6))
		if fall == "wenden": ziel_spur = v.nz.gegen(n, pfad[pi])
	func _hin(dt: float) -> void:
		var o: Vector3 = n.ort(pfad[pi], s); var r: Vector2 = n.richtung(pfad[pi], s); y = o.y; var q := Vector2(o.x, o.z) + Vector2(-r.y, r.x) * quer; var d := q - p
		h = d.normalized() if dt > 0.0 and tempo > 1.0 and d.length() > .01 and d.dot(r) > 0.0 else r; p = q
	## Wer steht oder faehrt vor mir? Ein Spieler faehrt niemandem absichtlich hinten rein.
	func _vor_mir() -> float:
		var z := 99.0
		for x in v.wagen:
			var e := Vector2(x.p.x, x.p.z) - p; var l := e.dot(h)
			if l < -1.0 or l > tempo * 2.4 + 14.0 or absf(e.dot(Vector2(-h.y, h.x))) > 1.7 + (0.6 if l > 12.0 else 0.0) + x.breit * .1: continue
			var luft: float = l - (x.hinten if x.h.dot(h) > 0.0 else x.bug) - 1.6
			z = minf(z, sqrt(2.0 * 3.5 * maxf(0.0, luft)) + maxf(0.0, x.v * x.h.dot(h)) * .9 if luft > 0.0 else 0.0)
		return z
	func _kreuzung() -> float:
		var d: float = -s; var z := 99.0
		for i in range(pi, mini(pi + 4, pfad.size() - 1)):
			var e := pfad[i]; d += n.l[e]
			if d > 45.0: break
			if e >= n.spuren: continue
			var c := pfad[i + 1]; z = minf(z, sqrt(pow(n.tempo(c, n.l[c] * .5), 2.0) + 7.0 * maxf(0.0, d)))
			if v._amp_i[e] >= 0 and v.props and d < 40.0 and int(v.props.signal_state(v._amp_i[e])) in [0, 1, 3]: z = minf(z, sqrt(7.0 * maxf(0.0, d - 2.5)))
			var warten := false
			for f: PackedFloat32Array in n.kf[c]:
				if f[5] != 1.0: continue
				z = minf(z, sqrt(20.0 + 6.0 * maxf(0.0, d)))
				for l: Array in [v.auf[int(f[0])], v.kommt[int(f[0])]]:
					for x in l:
						if x.v > 1.0 and Vector2(x.p.x, x.p.z).distance_to(p) < 14.0 + x.v * 3.6: warten = true
			if warten and frech and d < 25.0: ignoriert = uhr
			elif warten:
				wagt += .017
				if wagt < 14.0: z = minf(z, sqrt(6.0 * maxf(0.0, d - 1.5)))
			elif d < 3.0: wagt = 0.0
		return z
	func schritt(dt: float) -> void:
		uhr += dt; t -= dt
		if t <= 0.0 and not frei:
			if pfad[pi] < n.spuren: _laune()
			else: fall = "normal"; quer_z = .3
		letzt[fall] = uhr; var lim: float = n.tempo(pfad[pi], s); var z := minf(lim * 1.06, 16.5); var ab := 4.0; var nase := 0.0; var hin := 2.2; var sturz := false
		match fall:
			"troedel": z = minf(z, 5.5)
			"vollbremse", "stoppie":
				if t < LAUNEN[fall][1] * .7: z = 0.0; ab = 9.2 if fall == "vollbremse" else 10.5; nase = -.45 if fall == "stoppie" and tempo > 1.5 else 0.0
			"wheelie": z = minf(z, 11.0); nase = .7 if tempo > 3.0 else 0.0; quer_z = sin(uhr * 1.7) * .5
			"wheeliebremse":                                                                          # erst hoch, dann Nase runter und voll in die Eisen
				if t > 2.6: z = minf(z, 13.0); nase = .8 if tempo > 3.0 else 0.0
				elif t > .8: z = 0.0; ab = 9.0
			"drift": z = 1.5; ab = 6.5                                                                # rutscht quer und wird dabei schnell langsamer
			"quer": z = 0.0; ab = 5.0                                                                 # stellt sich quer auf die Fahrbahn
			"schlenkern": quer_z = sin(uhr * 2.3) * 1.1; hin = 3.2
			"steht", "steht_lang": z = 0.0; ab = 3.5
			"sturz": z = 0.0; ab = 11.0; sturz = true
			"wenden": z = 2.4
			"draengeln": z = minf(lim * 1.3, 17.0)
		if frei: _wenden(dt)
		else:
			if not sturz: z = minf(z, minf(_vor_mir(), _kreuzung() if fall != "gegen" else 99.0))
			tempo = move_toward(tempo, z, (ab if z < tempo else 2.3) * dt); quer = move_toward(quer, quer_z, hin * dt * clampf(tempo * .3, 0.0, 1.0)); s += tempo * dt
			while s >= n.l[pfad[pi]] and pi + 1 < pfad.size():
				s -= n.l[pfad[pi]]; pi += 1; _weiter()
				if fall in ["gegen", "wenden"]: fall = "normal"; quer_z = .3
			if pi + 1 >= pfad.size() and s > n.l[pfad[pi]] - 6.0 and pfad[pi] < n.spuren:                 # Sackgasse: umdrehen
				ziel_spur = v.nz.gegen(n, pfad[pi]); fall = "wenden"; t = 9.0
				if ziel_spur < 0: _neu_anfangen()
			steht_t = 0.0 if tempo > 1.0 else steht_t + dt
			steckt = 0.0 if tempo > 1.5 else steckt + dt * (0.0 if fall in ["steht", "steht_lang", "sturz", "quer"] else 1.0)
			if steckt > 45.0: _neu_anfangen()
			_hin(dt)
			if fall == "wenden" and tempo < 3.2 and ziel_spur >= 0: frei = true; dreh = 0.0; ziel_h = -h
		gier = move_toward(gier, 1.0 if fall == "drift" and tempo > 2.0 else (1.45 if fall == "quer" and tempo < 4.0 else 0.0), 2.6 * dt)
		var d3 := Vector3(h.x, 0, h.y); var hg := h.rotated(gier); st.transform = Transform3D(Basis.looking_at(Vector3(hg.x, 0, hg.y), Vector3.UP) * Basis(Vector3.RIGHT, nase), Vector3(p.x, y, p.y)); st.velocity = d3 * tempo; st.speed = tempo; st.crashed = sturz; st.wheelie = nase > .1; st.stoppie = nase < -.1; st.pitch = nase; st.rpm = 3000.0 + tempo * 250.0; m.global_transform = st.transform
	var steckt := 0.0; var steht_t := 0.0; var versetzt := 0
	func _neu_anfangen() -> void:
		steckt = 0.0; versetzt += 1
		for i in 60:
			var q: Dictionary = n.naechste_spur(Vector2(rng.randf_range(-500, 500), rng.randf_range(400, 1150)), Vector2.ZERO, 60.0, true)
			if not q.is_empty() and n.l[q.id] > 60.0 and not n.teile[q.id].j: start(q.id, n.l[q.id] * .3); fall = "normal"; t = 6.0; return
	## Umdrehen: kleiner Bogen nach links auf die Gegenspur
	func _wenden(dt: float) -> void:
		tempo = move_toward(tempo, minf(2.4, _vor_mir() + .3), 4.0 * dt); var g := -tempo / 2.3 * dt
		if dreh > -PI + .15: h = h.rotated(g); dreh += g
		p += h * tempo * dt
		if dreh <= -PI + .15:
			var b := 1e9; var bk := 0
			for k in n._n[ziel_spur]:
				var q: float = n.flach(ziel_spur, k).distance_squared_to(p)
				if q < b: b = q; bk = k
			pfad = PackedInt32Array([ziel_spur]); pi = 0; s = bk / n._st[ziel_spur]; var r: Vector2 = n.richtung(ziel_spur, s); quer = clampf((p - n.flach(ziel_spur, bk)).dot(Vector2(-r.y, r.x)), -3.5, 2.5); quer_z = .3; frei = false; fall = "normal"; t = 6.0; _weiter()
	func ecken() -> PackedVector2Array: var g := h.rotated(gier); var r := Vector2(-g.y, g.x) * .32; return PackedVector2Array([p + g * .92 + r, p + g * .92 - r, p - g * .92 - r, p - g * .92 + r])
	func eben(k: String, sek: float) -> bool: return uhr - float(letzt.get(k, -99.0)) < sek

func _dauerfahrt(minuten: float, saat: int) -> void:
	_leeren(); v.dichte = float(arg.get("dichte", .7)); v._rng.seed = saat; seed(saat); _m = Schein.new(); root.add_child(_m); var bst: RefCounted = load("res://scripts/bike/bike_state.gd").new(); _m.set("st", bst); game.player = _m
	var f := Fahrer.new(); f.v = v; f.n = netz; f.m = _m; f.st = bst; f.rng.seed = saat; var sp: Dictionary = netz.naechste_spur(Vector2(6, 822), Vector2.ZERO, 30.0, true); f.start(sp.id, sp.s); v.spieler = {}
	var pol: Node = null
	if arg.has("polizei"): var sk := GDScript.new(); sk.source_code = "extends Node3D\nvar verkehr: Node\nvar parkend: Object\nvar passanten: Object"; sk.reload(); var we: Node3D = sk.new(); we.verkehr = v; root.add_child(we); root.get_node("Game").start_new(); root.get_node("Game").in_menu = false; root.get_node("Game").settings.polizei = "locker"; game.player = _m; pol = load("res://scripts/life/police.gd").new(); pol.bilder = false; we.add_child(pol); pol.set_physics_process(false); pol.setup(null); v.streife = pol; await physics_frame
	var nahe_n := 0; var vorn_n := 0; var schritte := int(minuten * 60.0 / DT); var kon := {}; var treffer: Array = []; var ch := PackedFloat32Array(); var cp := PackedFloat32Array(); var us := 0; var up := 0; var warten := 0.0; var warten_wo := {}; var steht := {}; var hup0 := {}; var neu_nah := 0; var kennt := {}; var schieben := 0; var hupen: Array = []; var spur: Array[String] = []; var alt := not v.has_method("_wache")
	for i in schritte:
		if i % 60 == 0: for x in v.wagen: var e := Vector2(x.p.x, x.p.z) - f.p; if e.length() < 80.0: nahe_n += 1; if e.dot(f.h) > 0.0: vorn_n += 1
		v.props.t += DT; f.schritt(DT); v.kamera = Vector3(f.p.x, f.y + 2.0, f.p.y) - Vector3(f.h.x, 0, f.h.y) * 5.0; v.blick = Vector3(f.h.x, 0, f.h.y); var t0 := Time.get_ticks_usec()
		if alt: v.schritt(DT)
		v._physics_process(DT * .5); v._physics_process(DT * .5)
		us += Time.get_ticks_usec() - t0
		if pol: t0 = Time.get_ticks_usec(); pol.takt(DT * .5); pol.takt(DT * .5); up += Time.get_ticks_usec() - t0
		if i % 60 == 59: ch.append(us / 1000.0); cp.append(up / 1000.0); us = 0; up = 0
		for k: String in v.statistik:
			if k.begins_with("hupe_") and int(v.statistik[k]) > int(hup0.get(k, 0)): hup0[k] = int(v.statistik[k]); hupen.append([snappedf(f.uhr, .1), k, f.fall, snappedf(f.tempo, .1), f.p.round(), f.h.round(), _grund(k, f)])
		var me := f.ecken()
		if arg.has("laut") and i % 12 == 0:                                                      # Mitschnitt: der naechste Wagen in den letzten 3 s
			var nw = null
			for x in v.wagen: if nw == null or x.p.distance_squared_to(Vector3(f.p.x, f.y, f.p.y)) < nw.p.distance_squared_to(Vector3(f.p.x, f.y, f.p.y)): nw = x
			if nw: var q0 := f.p - Vector2(nw.p.x, nw.p.z); spur.append("%.1f %s %d: vor %.1f rechts %.1f | v %.1f a %.1f vers %.1f>%.1f ueber %s ausw %.1f | moped %.1f richtung %.1f" % [f.uhr, nw.art, nw.nr, q0.dot(nw.h), q0.dot(Vector2(-nw.h.y, nw.h.x)), nw.v, nw.a, nw.vers, nw.vers_z, nw.ueber, nw.ausw_t, f.tempo, f.h.dot(nw.h)])
			if spur.size() > 16: spur.pop_front()
		for x in v.wagen:
			var o := Vector2(x.p.x, x.p.z); var d2 := o.distance_squared_to(f.p)
			if not kennt.has(x.nr):
				kennt[x.nr] = 1
				if d2 < 3600.0 and i > 120: neu_nah += 1
			if i % 12 == 0:
				if x.v >= .3 or x.halt_t > 0.0: steht.erase(x.nr)
				else:
					steht[x.nr] = float(steht.get(x.nr, 0.0)) + .2
					if steht[x.nr] > warten and not _vor_ampel(x): warten = steht[x.nr]; warten_wo = {art = x.art, p = o.round(), auf = x.grund, warum = x.grund_art, fall = f.fall, bei = f.p.round(), min = snappedf(f.uhr / 60.0, .1)}
			if d2 > 170.0 or absf(x.p.y - f.y) > 3.0: continue
			var ko: Node3D = x.koerper; var px: Vector2 = Vector2(ko.global_position.x, ko.global_position.z) if ko else o; var hh: Vector2 = Vector2(-ko.global_basis.z.x, -ko.global_basis.z.z).normalized() if ko else x.h; var r: Vector2 = Vector2(-hh.y, hh.x) * (float(x.breit) * .5); var e := PackedVector2Array([px + hh * x.bug + r, px + hh * x.bug - r, px - hh * x.heck - r, px - hh * x.heck + r])
			if _tiefe(e, me) <= 0.0: continue
			if x.v > .3 and kon.get(x.nr, -99.0) > f.uhr - .5 and (f.p - px).dot(hh) > 0.0: schieben += 1
			if f.uhr - float(kon.get(x.nr, -99.0)) > 4.0:
				var q := f.p - px; var vorn: bool = q.dot(hh) > x.bug - .7; var quer_: bool = absf(q.dot(Vector2(-hh.y, hh.x))) > x.breit * .5 - .1; var gl := f.h.dot(hh); var no: Vector2 = (hh if vorn else (r.normalized() * signf(q.dot(r)) if quer_ else -hh)); var va: float = x.v * hh.dot(no); var vm := -f.tempo * f.h.dot(no); var auto_faehrt: bool = va > .25 and va > vm; var art := "Moped faehrt rein"
				if auto_faehrt: art = "hinten drauf" if gl > .35 or f.tempo < 1.0 else ("frontal" if gl < -.6 else "von der Seite")
				var schuld: bool = not auto_faehrt or f.eben("gegen", 2.5) and gl < .35 or f.eben("wenden", 3.0) or f.uhr - f.ignoriert < 5.0
				treffer.append([snappedf(f.uhr, .1), art, "Spieler" if schuld else "AUTO", f.fall, "auto %.1f moped %.1f" % [x.v, f.tempo], x.art, f.p.round(), "Teil %d" % x.teil(), "vers %.1f ueber %s" % [x.vers, x.ueber]])
				if arg.has("laut"): print("  -- ", treffer[-1]); print("      ", "\n      ".join(spur))
			kon[x.nr] = f.uhr
	var su := 0.0; var sp_ := 0.0
	for x in ch: su += x
	for x in cp: sp_ += x
	var ch2 := ch.duplicate(); ch2.sort(); var cp2 := cp.duplicate(); cp2.sort(); var nz := maxi(ch.size(), 1); var zahl := {}
	print("\nDAUERFAHRT %.0f min, Saat %d, Dichte %.1f. Faelle: %s" % [minuten, saat, v.dichte, f.faelle])
	for x: Array in treffer: var k := "%s (%s)" % [x[1], x[2]]; zahl[k] = int(zahl.get(k, 0)) + 1
	print("  Beruehrungen: ", zahl, "  geschoben (Schritte): ", schieben)
	for x: Array in treffer.filter(func(x): return x[2] == "AUTO" or arg.has("laut")).slice(0, 40): print("    ", x)
	var hf := {}
	for x: Array in hupen: var k := "%s bei %s" % [x[1], x[2]]; hf[k] = int(hf.get(k, 0)) + 1
	print("  Hupen: ", v.statistik.hupen, " = %.2f je Minute  " % (v.statistik.hupen / minuten), hf)
	var ohne := hupen.filter(func(x): return x[6] == ""); print("  Hupen ohne Grund: ", ohne.size())
	for x: Array in (hupen if arg.has("laut") else ohne): print("    ", x)
	_pruef("Dauerfahrt: keine Hupe ohne Grund", ohne.is_empty() or alt, str(ohne.size()))
	print("  Moped versetzt (Sackgasse oder festgefahren): ", f.versetzt); print("  Eingesetzt unter 60 m: ", neu_nah, "  laengstes Warten %.0f s %s" % [warten, warten_wo]); print("  ", v.statistik)
	print("  Verkehr: %.1f ms je Spielsekunde (Mitte %.1f, bestes Viertel %.1f, schlimmste Sekunde %.1f) = %.3f ms je Schritt bei 120/s, %.3f bei 60/s" % [su / nz, ch2[nz / 2], ch2[nz / 4], ch2[-1], su / nz / 120.0, su / nz / 60.0])
	print("  Autos im Umkreis von 80 m: %.1f im Mittel, davon vor dem Moped %.1f; Wagen insgesamt %d" % [nahe_n * 60.0 / schritte, vorn_n * 60.0 / schritte, v.wagen.size()])
	if pol: print("  Polizei: %.1f ms je Spielsekunde (Mitte %.1f, bestes Viertel %.1f) = %.3f ms bei 120/s; %s" % [sp_ / nz, cp2[nz / 2], cp2[nz / 4], sp_ / nz / 120.0, pol.statistik])
	var auf_ := treffer.filter(func(x): return x[2] == "AUTO").size(); _pruef("Dauerfahrt: kein Auto faehrt das Moped an", auf_ == 0, str(auf_))

## Wohin geht die Rechenzeit? Ruft die Teile einzeln auf einem laufenden Bild auf.
func _prof() -> void:
	var o: PackedStringArray = str(arg.get("wo", "6,822")).split(","); _leeren(); v.dichte = float(arg.get("dichte", .7)); v._rng.seed = 5; var q: Dictionary = netz.naechste_spur(Vector2(float(o[0]), float(o[1])), Vector2.ZERO, 60.0, true); var p: Vector3 = netz.ort(q.id, q.s)
	v.kamera = p; v._kam = p; v._erst = true; _m = Schein.new(); root.add_child(_m); game.player = _m; _m.setze(p + Vector3(300, 0, 0), Vector2(1, 0), 0.0)
	for f in 60 * 60: v.props.t += DT; v.schritt(DT)
	var t0 := Time.get_ticks_usec(); for f in 600: v.schritt(DT)
	print("schritt: %.1f ms je Spielsekunde, %d Wagen" % [(Time.get_ticks_usec() - t0) / 10000.0, v.wagen.size()])
	for name_: String in ["_denken", "_quer", "_im_weg", "_stellen", "_nachbarn", "_spieler_lesen", "_nachschub", "_verklemmt"]:
		t0 = Time.get_ticks_usec(); var n := 0
		for k in 40:
			if name_ in ["_spieler_lesen"]: v.call(name_, DT); n += 1; continue
			if name_ in ["_nachschub", "_verklemmt"]: v.call(name_); n += 1; continue
			for w in v.wagen.duplicate():
				n += 1
				match name_:
					"_denken": v._denken(w, .1)
					"_quer": v._quer(w, true)
					"_im_weg": v._im_weg(w, .1, 40.0)
					"_stellen": v._stellen(w, .1)
					"_nachbarn": w.nahe_t = -1.0; v._nachbarn(w)
		print("  %-16s %.1f us je Aufruf" % [name_, (Time.get_ticks_usec() - t0) / float(maxi(n, 1))])
	print("  Denken je Sekunde: ", v.wagen.map(func(w): return 1.0 / w.takt).reduce(func(a, b): return a + b, 0.0))

## War die Hupe berechtigt? Leer = nein.
func _grund(k: String, f: Fahrer) -> String:
	if k.ends_with("vorfahrt"): return "Vorfahrt genommen" if f.uhr - f.ignoriert < 7.0 else ("zieht quer" if f.eben("wenden", 5.0) or f.eben("gegen", 5.0) or f.eben("schlenkern", 2.0) else "")
	if k.ends_with("entgegen"): return "Gegenspur" if f.eben("gegen", 4.0) or f.eben("wenden", 5.0) or f.eben("mitte", 3.0) or f.eben("schlenkern", 3.0) else ""
	if k.ends_with("ramm"): return "gerammt"
	return "blockiert" if f.steht_t > 7.5 else ""

## Der Spieler zu Fuss (bike/zufuss.gd), sein Moped steht weitab. weg(sek) -> Vector3(Meter auf der Strasse, Meter nach rechts, Tempo quer)
class Geher extends Node3D:
	class St:
		var velocity := Vector3.ZERO
		var speed := 0.0
	var st: RefCounted = St.new(); var aktiv := true; var nahe := false
func _gehen() -> void:
	print("\nZu Fuss"); var ge := Geher.new(); root.add_child(ge); game.fuss = ge
	for fall: Array in [["quert die Strasse", func(t: float) -> Vector3: return Vector3(100, maxf(-4.5, 4.5 - t * 1.75), -1.75 if t < 5.2 else 0.0), 40.0], ["rennt vor das Auto", func(t: float) -> Vector3: return Vector3(92, maxf(-4.5, 4.5 - t * 5.0), -5.0 if t < 1.8 else 0.0), 62.0], ["bleibt auf der Fahrbahn stehen", func(_t: float) -> Vector3: return Vector3(120, 0, 0), 50.0], ["steht auf dem Gehweg", func(_t: float) -> Vector3: return Vector3(120, 4.6, 0), 50.0]]:
		_leer(80); _moped(250, 14.0, 0.0); var w = v.setze("kombi", STRASSE, fall[2]); w.v = 12.0 if fall[0] != "rennt vor das Auto" else 9.0; var nah := 99.0; var vm := 99.0; var da := false; var hupt := 0
		for f in 60 * 30:
			var x: Vector3 = fall[1].call(f * DT); var o: Vector3 = netz.ort(STRASSE, x.x); var d: Vector2 = netz.richtung(STRASSE, x.x); var r := Vector3(-d.y, 0, d.x); ge.global_position = o + r * x.y; ge.st.velocity = r * x.z; ge.st.speed = absf(x.z)
			v.schritt(DT); if not w in v.wagen: da = true; break
			var q := Vector2(ge.global_position.x - w.p.x, ge.global_position.z - w.p.z); var a: float = maxf(q.dot(w.h) - w.bug, -w.heck - q.dot(w.h)); var b: float = absf(q.dot(Vector2(-w.h.y, w.h.x))) - w.breit * .5; nah = minf(nah, Vector2(maxf(a, 0.0), maxf(b, 0.0)).length() - .25); vm = minf(vm, w.v); da = da or w.teil() != STRASSE or w.s > x.x + 8.0
			if arg.has("laut") and f % 20 == 0: print("    %s t %.1f auto s %.1f v %.1f a %.1f vers %.2f quer %.1f" % [fall[0], f * DT, w.s, w.v, w.a, w.vers, x.y])
		hupt = v.statistik.hupen
		if fall[0] == "steht auf dem Gehweg": _pruef(fall[0] + ": Auto faehrt normal weiter", vm > 7.0 and da and hupt == 0, "langsamstes Tempo %.0f km/h, gehupt %d" % [vm * 3.6, hupt])
		else: _pruef(fall[0] + ": Auto bremst und faehrt niemanden an", nah > .2 and da, "Abstand %.1f m, langsamstes Tempo %.0f km/h, danach weiter: %s, gehupt %d" % [nah, vm * 3.6, da, hupt])
	game.fuss = null; ge.queue_free(); _leeren()
