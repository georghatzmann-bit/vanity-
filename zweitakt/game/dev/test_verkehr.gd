extends SceneTree
## VERKEHR-PRUEFUNG ohne Bild (Dauertest). Aufruf in game/:
##   godot --headless --path . --script res://dev/test_verkehr.gd                                kurzer Pflichttest (Orte + Spieler + Rechenzeit), Ende 0 = gruen
##   ... -- --lang [--minuten=30] [--dichte=0.4,0.7,1.0]                                         alle Kreuzungen der Karte
##   ... -- --ort=-155,315 --minuten=16 [--dichte=0.7] [--saat=5] [--stunde=16] [--liste=20]     eine Stelle genau ansehen
##   ... -- --spieler                                                                            nur die Faelle mit Moped
## Gemessen: laengstes Warten, Stau (4 und mehr stehen laenger als 8 s an einem Knoten), Durchdringungen, Autos an Hauswaenden, Frontalbegegnung, Neuaufsetzer, ms je Schritt.
const DT := 1.0 / 60.0
const ORTE := [Vector2(-155, 315), Vector2(-40, 940), Vector2(500, 860), Vector2(470, -1300), Vector2(-420, 900), Vector2(480, -1720)]
class Schein extends Node3D:
	class St:
		var transform := Transform3D()
		var velocity := Vector3.ZERO
		var crashed := false
		var headlight := true
		var steer := 0.0
	var st := St.new()
	func setze(p: Vector3, d: Vector2, v: float) -> void:
		st.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP), p); st.velocity = Vector3(d.x, 0, d.y) * v; global_transform = st.transform
class Ampel extends Node:
	var a: Array; var t := 0.0
	func signal_state(i: int, _d = null) -> int:      # 0 Rot, 1 Rot-Gelb, 2 Gruen, 3 Gelb (wie props.gd)
		var g := int(a[i].g); var u := fposmod(t + float(a[i].get("k", 0)) * 21.0, 62.0)
		if g == 2: u = fposmod(t, 11.0); return 2 if u < 5.0 else (3 if u < 6.5 else 0)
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
	else:
		for i in ORTE.size(): var r := _messen(ORTE[i], [.7, .7, 1.0, .7, 1.0, .7][i], float(arg.get("minuten", 5)), 5 + i); _bericht(r); _urteil(r)
		_spieler()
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
	for f in 60 * 16:
		if f % 90 == 0 and f < 60 * 13: v.setze("klein", g, 5.0)
		_moped(150, 0.0, 0.0); v.schritt(DT); nah = minf(nah, _spalt(w))
		if w.v < 1.5 and steht_ab < 0.0: steht_ab = f * DT
		if v.statistik.hupen and t_hupe < 0.0: t_hupe = f * DT - steht_ab
	_pruef("Moped steht im Weg: Auto haelt an", nah > .3 and steht_ab > 0.0, "Abstand %.1f m" % nah); _pruef("hupt nach etwa 3 s", t_hupe > 2.4 and t_hupe < 5.0, "%.1f s" % t_hupe)
	# 2 Strasse frei: vorbei mit Abstand und wieder auf die eigene Spur
	nah = 9.0
	for f in 60 * 20: _moped(150, 0.0, 0.0); v.schritt(DT); if w in v.wagen: nah = minf(nah, _spalt(w)); li = minf(li, w.vers); da = da or w.teil() != STRASSE or w.s > 165.0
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
	if arg.has("laut"): print("    je Lauf ", je)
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
	_pruef("Geisterfahrer-Moped: bremst und bleibt auf seiner Spur", li > -.5 and v_min < 3.0, "langsamstes Tempo %.0f km/h, links %.2f m, gehupt %d" % [v_min * 3.6, -li, v.statistik.hupen])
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
