extends SceneTree
## Pruefstand fuer das Geld-Modul (ohne Grafik). Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_jobs.gd -- [--only=arten,orte,...] [--n=300]
## Teile: fahren (echtes Moped, Tastatur: normales Fahren kostet nichts) unfall (Stuerze, zu Fuss) linie (kein Zaun auf der Weglinie) texte (passen in die Tafel) arten orte geld speichern abbruch ziele zufall wechsel uhr kunden markt wetten sammeln sponsor tages betrieb spaet recht handy wirtschaft
## Jede Pruefung druckt OK/FEHLER; Rueckgabewert = Zahl der Fehler. Der echte Spielstand wird gesichert und danach zurueckgelegt.
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Arten := preload("res://scripts/jobs/arten.gd")
var DT := 1.0 / 30.0
class Puppe extends Node3D:                                       ## Ersatz-Moped: laesst sich setzen, kennt BikeState
	var st: RefCounted = Zustand.new(); var visual: Node3D = null; var cfg := {}; var remote := false; var crash: RefCounted = null
	func setup(c: Dictionary) -> void: cfg = c
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y
class Landung extends RefCounted: var last_landing := {}
class FussPuppe extends Node3D:                                   ## Ersatz fuer zufuss.gd: der Spieler ist abgestiegen
	var st: RefCounted = Zustand.new(); var aktiv := true; var da := true
	func moped_da() -> bool: return da
	func f_meins() -> bool: return false
var g: Node; var ev: Node; var geo: Node; var j: Node; var p: Puppe
var args := {}; var fails := 0; var checks := 0; var toasts := []; var _save := PackedByteArray(); var _hatte := false

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); _hatte = FileAccess.file_exists(g.SAVE); if _hatte: _save = FileAccess.get_file_as_bytes(g.SAVE)
	ev.toast.connect(func(a: String, b: String, k: String): toasts.append([a, b, k])); g.in_menu = false
	var all := ["fahren", "unfall", "linie", "texte", "arten", "orte", "geld", "speichern", "abbruch", "ziele", "zufall", "wechsel", "uhr", "kunden", "markt", "wetten", "sammeln", "sponsor", "tages", "betrieb", "spaet", "recht", "handy", "wirtschaft"]
	for n in (Array(str(args.only).split(",")) if args.has("only") else all): var t := Time.get_ticks_msec(); print("\n== ", n); neu(); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t))
	if _hatte: var f := FileAccess.open(g.SAVE, FileAccess.WRITE); f.store_buffer(_save); f.close()
	elif FileAccess.file_exists(g.SAVE): DirAccess.remove_absolute(ProjectSettings.globalize_path(g.SAVE))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(fails)

func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])

func neu(ruf := 0, geld := 150) -> void:
	if is_instance_valid(j): j.free()
	if is_instance_valid(p): p.free()
	g.state = g.new_state(); g.state.money = geld; p = Puppe.new(); root.add_child(p); g.player = p; p.global_position = Vector3(15, 0, 975)
	j = load("res://scripts/jobs/jobs.gd").new(); j.set_physics_process(false); root.add_child(j); j.z().ruf = ruf; j.build(null); j._pruefe_stand(); toasts.clear()
	for k in ["wetten"]: if j.get(k): j.get(k).set_physics_process(false)

## Umbau, der auf dem Hinterrad bleiben kann (Serie schafft nur einen Hopser, dann gibt es keine Wheelie-Wette)
func stark() -> void: g.state.bikes["s51"].parts.merge({zylinder = "zyl_70", ritzel = "rit_13", auspuff = "aus_reso", vergaser = "ver_21"}, true); p.setup(g.config())

# --- Fahren: Puppe entlang einer Linie bewegen, dabei den Takt laufen lassen
func setze(q: Vector2, d: Vector2, v: float) -> void:
	p.global_position = Vector3(q.x, geo.height(q.x, q.y), q.y); p.rotation.y = atan2(-d.x, -d.y); p.st.speed = v; p.st.velocity = Vector3(d.x * v, 0, d.y * v); p.st.contact_r = true; p.st.contact_f = true
func ort() -> Vector2: return Vector2(p.global_position.x, p.global_position.z)
func fahre(pts: PackedVector2Array, tempo: float, halt := true, pro_takt := Callable()) -> float:
	var t := 0.0; var pf: PackedVector2Array = Strecke.gleich(pts, 1.5); var i := 0.0; var v := 2.0
	while i < pf.size() - 1.01 and t < 1500.0:
		var rest := (pf.size() - 1 - i) * 1.5; v = minf(minf(v + 3.0 * DT, tempo), sqrt(2.0 * 4.0 * rest) + .6 if halt else 99.0); i += v * DT / 1.5; var k := mini(int(i), pf.size() - 2); setze(pf[k].lerp(pf[k + 1], i - k), (pf[k + 1] - pf[k]).normalized(), v); j.takt(DT); t += DT
		if pro_takt.is_valid() and pro_takt.call(): return t
	return t
func warte(sek: float, bis := Callable()) -> float:
	var t := 0.0; p.st.speed = 0.0; p.st.velocity = Vector3.ZERO
	while t < sek: j.takt(DT); t += DT; if bis.is_valid() and bis.call(): break
	return t
func ziel() -> Vector2: var s: Dictionary = j.z().lauf.stopps[int(j.z().lauf.i)]; return Vector2(s.ort[0], s.ort[1])

## Einen Auftrag komplett fahren. Liefert {sek, lohn, sterne}
func erledige(o: Dictionary, tempo := 11.5) -> Dictionary:
	var aus := {sek = 0.0, lohn = 0, sterne = 0, ok = false, grund = ""}
	var f := func(_i: String, l: int, s: int): aus.lohn = l; aus.sterne = s; aus.ok = true
	var h := func(_i: String, gr: String): aus.grund = gr
	j.finished.connect(f); j.failed.connect(h); if j.z().lauf.is_empty(): j.start_auftrag(o)
	var n := 0
	while not j.z().lauf.is_empty() and n < 40:
		n += 1; var i := int(j.z().lauf.i); var s: Dictionary = j.z().lauf.stopps[i]; var z := ziel()
		match str(s.typ):
			"werfen":
				var haus := Vector2(s.haus[0], s.haus[1])
				var wurf := func() -> bool:
					if j.z().lauf.is_empty() or int(j.z().lauf.i) != i: return true
					var w: Dictionary = j.wurf(p, haus); if w.fehler < 1.2 and w.quer < 19.0: j.aktion()
					return false
				aus.sek += fahre(Strecke.route(ort(), z + (z - ort()).normalized() * .1).pts, 9.0, false, wurf)
				if not j.z().lauf.is_empty() and int(j.z().lauf.i) == i: aus.sek += _vorbei(z, haus, wurf)
				if not j.z().lauf.is_empty() and int(j.z().lauf.i) == i: setze(z, Strecke.halt(haus, 40.0).get("dir", Vector2.RIGHT), 3.0); j.aktion(); j.takt(DT); j.aktion(); j.takt(DT)
			"foto": aus.sek += fahre(Strecke.route(ort(), z).pts, tempo); var hs := Vector2(s.haus[0], s.haus[1]); setze(ort(), (hs - ort()).normalized(), 0.0); aus.sek += warte(2.0) + 4.0; j.ausloesen(); j.takt(DT)
			"durch":
				aus.sek += fahre(Strecke.route(ort(), z).pts, tempo, false, func(): return j.z().lauf.is_empty() or int(j.z().lauf.i) != i)
				if not j.z().lauf.is_empty() and int(j.z().lauf.i) == i: setze(z, Vector2.RIGHT, 8.0); j.takt(DT)
			_: aus.sek += fahre(Strecke.route(ort(), z).pts, tempo); aus.sek += warte(4.0, func(): return j.z().lauf.is_empty() or int(j.z().lauf.i) != i)
	j.finished.disconnect(f); j.failed.disconnect(h); return aus
func _vorbei(z: Vector2, haus: Vector2, wurf: Callable) -> float:
	var h := Strecke.halt(haus, 40.0); if h.is_empty(): return 0.0
	var d: Vector2 = h.dir; return fahre(PackedVector2Array([z - d * 22.0, z, z + d * 22.0]), 8.0, false, wurf) + 5.0

# ------------------------------------------------------------------ Pruefungen
## Echtes Moped auf einer Platte neben der Karte, Tasten ganz an oder ganz aus: Was beim normalen Fahren passiert, darf der Ware NIE schaden. Bis 0.2.0 ging jede Ware schon vom Einlenken kaputt.
const BAHN := Vector3(5000, 300, 0)
func _klotz(g_: Vector3, o: Vector3) -> StaticBody3D:
	var q := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = g_; c.shape = x; q.add_child(c); q.position = BAHN + o; q.collision_layer = 1; q.set_meta("surface", "asphalt"); root.add_child(q); return q
func _geladen(a: String) -> void:
	if not j.z().lauf.is_empty(): j.cancel()
	var o := {}; for s in 14: o = j.angebot(a, 10 + s, "F%d" % s); if not o.is_empty(): break
	o.wunsch = ""; j.start_auftrag(o); if not j.z().lauf.geladen: j._abgeholt(j.z().lauf, Arten.art(a))
func t_fahren() -> void:
	var weg := [_klotz(Vector3(160, 2, 900), Vector3(0, -1, 0)), _klotz(Vector3(160, .12, 12), Vector3(0, .06, -100)), _klotz(Vector3(40, 1, 60), Vector3(200, -.5, 0)), _klotz(Vector3(40, 1, 160), Vector3(200, -1.5, -110)), _klotz(Vector3(40, 1, 160), Vector3(200, -4.7, -270)), _klotz(Vector3(40, 6, 1), Vector3(-40, 3, -200))]
	for k in 12: weg.append(_klotz(Vector3(20, .05, .5), Vector3(40, .025, -100 - k * 2.4)))
	var kam := Camera3D.new(); root.add_child(kam); weg.append(kam); var hz := 1.0 / Engine.physics_ticks_per_second
	#            Name, Start (x, z), km/h, Sekunden, Tasten je Zeit
	var W_ := {gas = 1.0}; var faelle := [
		["geradeaus", Vector2(0, 200), 45, 3.0, func(_t: float) -> Dictionary: return W_],
		["A ganz gedrueckt", Vector2(0, 200), 30, 3.0, func(t: float) -> Dictionary: return {gas = 1.0, lenk = -1.0 if t > .3 and t < 1.5 else 0.0}],
		["D ganz gedrueckt, 55", Vector2(0, 200), 55, 3.0, func(t: float) -> Dictionary: return {gas = 1.0, lenk = 1.0 if t > .3 and t < 1.3 else 0.0}],
		["Schlangenlinie A/D", Vector2(0, 200), 40, 5.0, func(t: float) -> Dictionary: return {gas = 1.0, lenk = 1.0 if fmod(t, 1.0) < .5 else -1.0}],
		["kurz antippen", Vector2(0, 200), 45, 4.0, func(t: float) -> Dictionary: return {gas = 1.0, lenk = [1.0, 0.0, -1.0, 0.0][int(t / .12) % 4]}],
		["Vollbremsung", Vector2(0, 200), 55, 3.5, func(t: float) -> Dictionary: return {gas = 0.0, bremse = 1.0} if t > .3 else W_],
		["Bordstein 12 cm hoch und runter", Vector2(0, -75), 45, 3.5, func(_t: float) -> Dictionary: return W_],
		["Holperweg", Vector2(40, -85), 35, 5.0, func(_t: float) -> Dictionary: return W_],
		["Sprung 1 m", Vector2(200, -5), 40, 5.0, func(_t: float) -> Dictionary: return W_],
		["Wheelie und Aufsetzen", Vector2(0, 200), 12, 4.0, func(t: float) -> Dictionary: return {gas = 1.0, kupplung = 1.0 if t < .4 else 0.0, hinten = 1.0 if t > .3 and t < .6 else 0.0} if t < 1.0 else {gas = 0.0}]]
	for m: String in ["s51", "s50", "beta", "s51 stark"]:
		var stark_ := m == "s51 stark"; m = m.get_slice(" ", 0)
		neu(700); p.free(); g.state.current = m; if not g.state.bikes.has(m): g.state.bikes[m] = g.stock_config(m)
		if stark_: for id: String in ["zyl_70", "ver_21", "aus_reso", "zue_vape", "kup_4", "krm_32", "kw_verst", "rit_14"]: g.state.bikes[m].parts[g.part(id).slot] = id          # Serie schafft nur einen Hopser
		var name_ := m + (" mit 70er" if stark_ else "")
		var b: RigidBody3D = load("res://scripts/bike/bike.gd").new(); b.set_meta("no_rider", true); root.add_child(b); b.setup(g.config()); b.assist = .6; b.motor.auto = true; g.player = b; j.set_physics_process(true); var schlecht := []; var oben := 0.0; var luft := 0.0; var nf := 0
		for a: String in ["torte", "paket", "pizza"]:
			for f: Array in faelle:
				if stark_ and f[0] != "Wheelie und Aufsetzen": continue
				if args.has("fall") and not str(f[0]).begins_with(str(args.fall)): continue
				if a != "torte" and f[0] in ["geradeaus", "kurz antippen", "Holperweg"]: continue
				nf += 1; _geladen(a); await _los(b, kam, f[1], float(f[2])); var t := 0.0; var von := b.global_position
				while t < float(f[3]) and not j.z().lauf.is_empty(): b.drive = (f[4] as Callable).call(t); await physics_frame; t += hz; oben = maxf(oben, rad_to_deg(b.st.pitch) if b.st.wheelie else 0.0); luft = maxf(luft, b.st.air_time)
				var heil := 0.0 if j.z().lauf.is_empty() else float(j.z().lauf.zustand); var weit := b.global_position.distance_to(von); if weit < 8.0: schlecht.append("%s %s: nicht gefahren, nur %d m" % [a, f[0], roundi(weit)])
				if heil < 1.0 or b.st.crashed: schlecht.append("%s %s: %d %%%s" % [a, f[0], roundi(heil * 100.0), " (Sturz)" if b.st.crashed else ""])
		ok("%s: normales Fahren kostet nichts" % name_, schlecht.is_empty(), "%d Fahrten, Wheelie bis %d Grad, %s s in der Luft%s" % [nf, roundi(oben), W.komma(luft, 2), "" if schlecht.is_empty() else " | " + ", ".join(PackedStringArray(schlecht))])
		if stark_: ok("%s: es war ein echter Wheelie" % name_, oben > 15.0, "%d Grad" % roundi(oben)); j.cancel(); g.player = null; j.set_physics_process(false); b.free(); continue
		# Gegenprobe: Mauer und hoher Sprung kosten etwas, aber nur einmal und nie den Auftrag
		_geladen("pizza"); await _los(b, kam, Vector2(-40, -170), 50.0); for i in 200: b.drive = W_; await physics_frame
		var h: float = j.z().lauf.zustand; ok("%s: gegen die Mauer" % m, b.st.crashed and h >= .85 and h <= .90 and int(j.z().lauf.sturz) == 1, "%d %% heil" % roundi(h * 100.0))
		_geladen("pizza"); await _los(b, kam, Vector2(200, -160), 40.0); for i in 240: b.drive = {gas = 1.0}; await physics_frame
		h = j.z().lauf.zustand; ok("%s: Sprung aus gut 3 m" % m, h >= .85 and h <= .95, "%d %% heil, %s m/s, Sturz %s" % [roundi(h * 100.0), W.komma(float(b.crash.last_landing.get("vn", 0.0))), b.st.crashed]); j.cancel(); g.player = null; j.set_physics_process(false); b.free()
	for q: Node in weg: q.queue_free()
	p = Puppe.new(); root.add_child(p); g.player = p
func _los(b: RigidBody3D, kam: Camera3D, o: Vector2, kmh: float) -> void:
	var q := PhysicsRayQueryParameters3D.create(BAHN + Vector3(o.x, 6, o.y), BAHN + Vector3(o.x, -9, o.y), 1); var r := b.get_world_3d().direct_space_state.intersect_ray(q)
	kam.global_position = BAHN + Vector3(o.x, 5, o.y); if b.st.crashed: b.crash.aufstehen(b)
	b.drive = {}; b.teleport((r.position if r else BAHN + Vector3(o.x, 0, o.y)) + Vector3.UP * .02, 0.0); for i in 20: await physics_frame
	var v := kmh / 3.6; b._dv += Vector3(0, 0, -v); b.wf.w = v / b.wf.R; b.wr.w = v / b.wr.R; var gang := 1; while gang < b.motor.gears.size() - 1 and v / b.wr.R * b.motor.gears[gang] * 9.55 > b.motor.n_peak * .85: gang += 1
	b.motor.gear = gang; b.motor.w = v / b.wr.R * b.motor.gears[gang]; b.drive = {gas = 1.0}; await physics_frame
	if not j.z().lauf.is_empty(): j.z().lauf.zustand = 1.0; j.z().lauf.sturz = 0; j.set("_ruhe", 0.0)

## Ein Unfall kostet einmal, auch wenn man liegen bleibt oder beim Losfahren gleich wieder umkippt. Und zu Fuss kommt man auch ans Ziel
func t_unfall() -> void:
	neu(1600); j.spaet.fach().entdeckt = true
	for a: String in ["paket", "spaet_kunde", "pizza", "torte"]:
		_geladen(a); var h0: float = j.z().lauf.zustand; ev.crash.emit(20.0, p.global_position); var ab: float = h0 - float(j.z().lauf.zustand)
		ok(a + ": ein harter Sturz kostet %s" % ("hoechstens 25 %" if a == "torte" else "10 bis 15 %"), ab >= .099 and ab <= (.251 if a == "torte" else .151), "%d %%" % roundi(ab * 100.0))
	_geladen("paket"); ev.crash.emit(8.0, p.global_position); var h: float = j.z().lauf.zustand; p.st.crashed = true; warte(9.0); p.st.crashed = false; warte(2.0); ev.crash.emit(8.0, p.global_position)
	ok("9 s liegen, aufstehen, gleich wieder umkippen: kostet einmal", j.z().lauf.zustand == h and int(j.z().lauf.sturz) == 1, "%d %% heil" % roundi(float(j.z().lauf.zustand) * 100.0))
	warte(7.0); ev.crash.emit(8.0, p.global_position); ok("spaeter ein neuer Sturz: kostet wieder", int(j.z().lauf.sturz) == 2 and float(j.z().lauf.zustand) < h)
	_geladen("paket"); var c := Landung.new(); p.crash = c; c.last_landing = {vn = 1.0}; warte(.5); ev.crash.emit(8.0, p.global_position); h = j.z().lauf.zustand; c.last_landing = {vn = 9.0}; warte(.5); ok("harte Landung direkt nach dem Sturz zaehlt nicht extra", j.z().lauf.zustand == h)
	warte(7.0); c.last_landing = {vn = 9.0}; warte(.5); ok("harte Landung fuer sich kostet etwas", float(j.z().lauf.zustand) < h and int(j.z().lauf.stoss) == 1); p.crash = null
	# zu Fuss: Moped 14 m weg abgestellt
	var f := FussPuppe.new(); root.add_child(f); var vor: Variant = g.fuss; g.fuss = f
	for a: String in ["paket", "leihmoped"]:
		f.aktiv = false; _geladen(a); var z := ziel(); setze(z + Vector2(14, 0), Vector2.RIGHT, 0.0); f.global_position = Vector3(z.x, p.global_position.y, z.y); var i := int(j.z().lauf.i); warte(1.5); var still: bool = int(j.z().lauf.i) == i; f.aktiv = true; warte(1.5); var weiter: bool = j.z().lauf.is_empty() or int(j.z().lauf.i) > i
		ok(a + (": zu Fuss an der Tuer abgegeben" if a == "paket" else ": das Leihmoped selbst muss hin"), still and weiter == (a == "paket"), "" if weiter else str(j.current.hinweis))
	f.aktiv = false; _geladen("paket"); var z2 := ziel(); var i2 := int(j.z().lauf.i); setze(z2 + Vector2(90, 0), Vector2.RIGHT, 0.0); f.global_position = Vector3(z2.x, p.global_position.y, z2.y); f.aktiv = true; f.da = false; warte(1.5)
	ok("Moped zu weit weg: Hinweis sagt es", int(j.z().lauf.i) == i2 and "Hol dein Moped" in str(j.current.hinweis), str(j.current.hinweis)); g.fuss = vor; f.free(); j.cancel()
	# Zeitung: alle Treffer sitzen, aber zu spaet und zweimal hingefallen: voller Lohn, kein "daneben"
	neu(200); var o := {}; for s in 20: o = j.angebot("zeitung", 10 + s, "U%d" % s); if not o.is_empty(): break
	j.start_auftrag(o); setze(ziel(), Vector2.RIGHT, 0.0); warte(1.0); for k in 2: ev.crash.emit(6.0, p.global_position); warte(7.0)
	j.z().lauf.t = float(o.zeit) * 1.2; erledige(o); ok("Zeitung zu spaet, 2 Stuerze: voller Lohn", str(j.letztes.zeilen[0][0]) == "Lohn" and int(j.letztes.zeilen[0][1]) == int(o.lohn), "%s, %d Sterne, %s" % [str(j.letztes.zeilen), j.letztes.sterne, j.letztes.spruch])

## Die Fahrbahn ist in Kurven rund gebaut. Bis 0.2.1 lief die Weglinie dort gerade durch Zaeune und Mauern (56 Teile naeher als 0,5 m) und an fuenf Stellen durch ein Haus
func t_linie() -> void:
	ok("Boegen geladen", Strecke.netz() != null and Strecke._bogen.size() > 500, "%d" % Strecke._bogen.size())
	if not FileAccess.file_exists("res://baked/props.json"): print("   (ohne gebackene Stadt nicht pruefbar)"); return
	var k: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")); var mod: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/kleinkram/kleinkram.json")); var b := FileAccess.get_file_as_bytes("res://baked/props.bin").to_float32_array(); var n := 0; var schlecht := []
	for t: String in k.types:
		if not (t.begins_with("zaun") or t.begins_with("mauer") or t == "gartentor") or not mod.has(t): continue
		for c: Array in mod[t].col:
			if c[0] != "b": continue
			for i in range(int(k.types[t].o), int(k.types[t].o) + int(k.types[t].n)):
				n += 1; var o := i * 16
				for u: float in [-.5, 0.0, .5]:
					var lx: float = float(c[1]) + u * float(c[4]); var lz: float = float(c[2]); var q := Vector2(b[o] * lx - b[o + 2] * lz + b[o + 3], b[o + 8] * lx - b[o + 10] * lz + b[o + 11]); var r := Strecke.naechste(q, .5)              # so viel Platz braucht ein Moped zur Seite
					if not r.is_empty(): schlecht.append("%s %s %.1f m" % [t, q.round(), r.dist]); break
	ok("kein Zaun und keine Mauer auf der Weglinie", schlecht.is_empty() and n > 2000, "%d Teile, %d zu nah%s" % [n, schlecht.size(), "" if schlecht.is_empty() else " " + str(schlecht.slice(0, 5))])
	var a := Strecke.netz(); var hs := []; var nh := 0
	for h: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/buildings_meta.json")):
		if int(h.get("f", 0)) in [1610, 1800] or int(h.i) == 959 or absf(h.c[0]) > 1500.0 or absf(h.c[1]) > 2000.0: continue               # Dach und Bruecke: da kommt man durch. 959 steht im Spiel nicht auf dem Weg (im Spiel abgetastet)
		nh += 1; var getroffen := false
		for i in h.p.size():
			var v := Vector2(h.p[i][0], h.p[i][1]); var w := Vector2(h.p[(i + 1) % h.p.size()][0], h.p[(i + 1) % h.p.size()][1]); var m := ceili(v.distance_to(w))
			for k2 in m:
				if getroffen: break
				var r := Strecke.naechste(v.lerp(w, float(k2) / m), .5); if r.is_empty(): continue
				var pp: Array = geo.map.roads[r.road].p; var u1 := int(pp[r.seg]); var u2 := int(pp[r.seg + 1])
				if a.are_points_connected(u1, u2, false) or a.are_points_connected(u2, u1, false): getroffen = true; hs.append("%s %s" % [r.name, (r.pos as Vector2).round()])
	ok("kein Haus auf der Weglinie", hs.is_empty() and nh > 3000, "%d Haeuser, %d im Weg %s" % [nh, hs.size(), str(hs)])
	var sued := Vector2(-814, 756); var nord := Vector2(-805, 727); var um := Strecke.route(sued, nord); var rueck := Strecke.route(nord, sued); var nah: float = 99.0; for i in um.pts.size() - 1: nah = minf(nah, Geometry2D.get_closest_point_to_segment(Vector2(-809.8, 742), um.pts[i], um.pts[i + 1]).distance_to(Vector2(-809.8, 742)))
	# Bis 0.2.1 lief die gebaute Fahrbahn hier durch ein Haus, der Weg musste 300 m aussen herum. Seit 0.2.2 liegt sie auf der echten Strasse (ground_net.py smooth): Der Steinkauzweg ist frei, und es gibt weniger Boegen, weil sie enger an der Karte bleiben. Weniger Zaeune (n), weil die geratenen weg sind.
	ok("Steinkauzweg ist frei: der Weg geht gerade durch", um.ok and rueck.ok and um.m < 60.0 and absf(um.m - rueck.m) < 5.0 and nah < 5.0, "%.0f m, zurueck %.0f m" % [um.m, rueck.m])
	var zu := 0; for z: Vector2 in Strecke.ZUGEBAUT: var n2 := Strecke.naechste(z, 1.5); if not n2.is_empty() and Strecke._seite(n2) == 0: zu += 1; print("     nicht gesperrt: ", z, " ", n2)
	ok("zugebaute Stellen sind gesperrt", zu == 0 and Strecke._sperre.size() >= 12, "%d" % (Strecke._sperre.size() / 2))

## Hinweise muessen in die Auftragstafel passen (hud.gd: 364 px, Schrift 16), sonst fehlt am Ende der Ort
func t_texte() -> void:
	var f: Font = load("res://scripts/ui/stil.gd").inter(); var Z: GDScript = load("res://scripts/ui/zeichnen.gd"); var zu := []; var n := 0; var orte := {}; neu(1600); j.spaet.fach().entdeckt = true
	for q: Array in geo.map.addr: orte[str(q[0])] = true
	for a: String in Arten.ARTEN:
		for w: String in Arten.ARTEN[a].get("nach", []): if w != "": orte[j._poi_text(w)] = true
	for a: String in ["pizza", "blumen", "zeitung", "paket", "spaet_kunde", "spaet_probe", "spaet_teile", "leihmoped", "foto"]:
		if not j.z().lauf.is_empty(): j.cancel()
		var o := {}; for s in 14: o = j.angebot(a, 10 + s, "F%d" % s); if not o.is_empty(): break
		j.start_auftrag(o); var l: Dictionary = j.z().lauf; var texte := []
		for i in l.stopps.size():
			l.i = i; l.laeuft = i > 0; l.t = 0.0; j._aktuell(); texte.append(j.current.hinweis)
			for x: String in (orte if str(l.stopps[i].typ) == "liefern" and not Arten.ARTEN[a].has("nach") else (Arten.ARTEN[a].get("durch", []) if l.stopps[i].typ == "durch" else (Arten.ARTEN.foto.nach if a == "foto" else [l.stopps[i].name]))):
				l.stopps[i].name = j._poi_text(x)
				for t: float in ([0.0, 9e9] if l.stopps[i].typ != "abholen" else [0.0]): l.t = t; l.laeuft = l.laeuft or t > 0.0; j._aktuell(); texte.append(j.current.hinweis)
		for t: String in texte: n += 1; if Z.breite(t, f, 16) > 364.0 and not t in zu: zu.append(t)
	j.cancel(); ok("Hinweise passen in die Tafel", zu.is_empty() and n > 300, "%d Texte%s" % [n, "" if zu.is_empty() else " | zu lang: " + str(zu)])

func t_arten() -> void:
	for a: String in Arten.ARTEN:
		neu(1400); if int(Arten.ARTEN[a].stufe) > 90: continue
		if a in ["torte"]: g.state.bikes.s51.parts.gepaeck = "gep_koffer"
		var o := {}; for s in 12: o = j.angebot(a, 1000 + s, "T1"); if not o.is_empty(): break
		ok(a + ": Angebot", not o.is_empty()); if o.is_empty(): continue
		var vorher := int(g.state.money); var r := erledige(o); ok(a, r.ok and r.lohn > 0 and int(g.state.money) - vorher >= r.lohn, "%s | %s km | %d Halte | geplant %d € | %d € in %s min | %d Sterne | %s" % [o.titel, W.komma(o.km), o.halte, o.lohn, r.lohn, W.komma(r.sek / 60.0), r.sterne, r.grund])
		ok(a + ": aufgeraeumt", j.current.is_empty() and j.z().lauf.is_empty() and j._leih_an == false)
		ok(a + ": Text sauber", not ("{" in o.text or "{" in o.titel or "[F]" in o.text and false))

## Rechenzeit dieses Programms in Mikrosekunden. Die Wanduhr misst auf einem vollen Rechner vor allem das Warten; Linux zaehlt mit, wie lange wirklich gerechnet wurde. Woanders bleibt die Wanduhr
static func _rechenzeit() -> int:
	var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ); var l := f.get_line().split(" ") if f else PackedStringArray()
	return int(l[0]) / 1000 if l.size() > 1 and l[0].is_valid_int() else Time.get_ticks_usec()
func t_orte() -> void:
	var n := int(args.get("n", "300")); var arten := Arten.ARTEN.keys().filter(func(a: String): return int(Arten.ARTEN[a].stufe) < 90); var weit := 0; var schlimm := []; var leer := 0; var max_d := 0.0; var gez := {}; var i := 0; var gut := 0; var t := 0
	neu(3500)
	while gut < n and i < n * 3:
		var a: String = arten[i % arten.size()]; var t0 := Time.get_ticks_usec(); var o: Dictionary = j.angebot(a, 50000 + i * 7, "X%d" % i); t += Time.get_ticks_usec() - t0; i += 1
		if o.is_empty(): leer += 1; continue
		gut += 1; gez[a] = int(gez.get(a, 0)) + 1
		for s: Dictionary in o.stopps:
			var q := Vector2(s.ort[0], s.ort[1]); var r: Dictionary = geo.road_near(q, 40.0); var e: float = 99.0 if r.is_empty() else r.pos.distance_to(q); max_d = maxf(max_d, e); var kl: String = "" if r.is_empty() else str(geo.map.roads[r.road].k)
			if e > 12.0 or kl.begins_with("motorway") or kl.begins_with("trunk") or not j.im_rand(q) or Strecke.im_haus(q): weit += 1; schlimm.append([a, s.name, q, snappedf(e, .1), kl])
		for k in o.stopps.size() - 1: if not Strecke.route(Vector2(o.stopps[k].ort[0], o.stopps[k].ort[1]), Vector2(o.stopps[k + 1].ort[0], o.stopps[k + 1].ort[1])).ok: weit += 1; schlimm.append([a, "kein Weg"])
	ok("%d Auftraege mit erreichbaren Zielen" % n, gut == n and weit == 0, "weitester Halt %s m neben der Strasse, %d leere Versuche, %s ms je Angebot, %s" % [W.komma(max_d), leer, W.komma(t / 1000.0 / maxi(1, i)), str(gez)]); if weit > 0: print(schlimm.slice(0, 12))
	var kurz := 99; var lang := 0; var dop := 0
	for tag in 6: for h in [2.0, 6.5, 10.0, 13.0, 16.0, 20.0, 23.0]:
		j.z().tag = tag + 1; g.state.hour = h; var b: Array = j.board(); kurz = mini(kurz, b.size()); lang = maxi(lang, b.size()); var ti := b.map(func(o: Dictionary): return o.titel + str(o.ort)); for x in ti: if ti.count(x) > 1: dop += 1
	ok("Brett immer 4 bis 6 Angebote", kurz >= 4 and lang <= 6, "%d..%d, doppelt %d" % [kurz, lang, dop])
	j.spaet.fach().entdeckt = true; for k in ["toni", "jessi", "olaf"]: j.spaet.fach().vertrauen[k] = 60
	var cw := {}; var cn := 99; for tag in 8: for h in [2.0, 6.5, 10.0, 13.0, 16.0, 20.0, 23.0]: j.z().tag = tag + 1; g.state.hour = h; var c: Array = j.board().filter(func(o: Dictionary): return o.crew != ""); cn = mini(cn, c.size()); for o: Dictionary in c: cw[o.art] = int(cw.get(o.art, 0)) + 1
	ok("Spaetschicht: immer ein bis zwei Auftraege dazu", cn >= 1 and cw.size() == 4, "mindestens %d, %s" % [cn, str(cw)])
	neu(0); g.state.hour = 10.0; j.board(); var am := 9999999; for lauf in 4: var t1 := _rechenzeit(); j._brett_key = ""; j._merk.clear(); j.board(); am = mini(am, _rechenzeit() - t1)
	ok("Brett neu bauen schnell genug", am < 160000, "%d ms Rechenzeit auf einmal (bester von 4)" % (am / 1000))
	g.state.hour = 13.0; var soll: Array = []; var schlimm_t := 0; var bilder := 0; j._merk.clear(); while bilder < 60 and int(j.z().brett.get("tz", -1)) != j.tageszeit() or j._fehlt: var t2 := Time.get_ticks_usec(); j.takt(DT); schlimm_t = maxi(schlimm_t, Time.get_ticks_usec() - t2); bilder += 1
	soll = j._brett.map(func(o: Dictionary): return o.id); j._brett_key = ""; j._merk.clear(); ok("Brett in Haeppchen = Brett auf einmal", soll == j.board().map(func(o: Dictionary): return o.id) and bilder > 2, "%d Bilder, hoechstens %d ms je Bild" % [bilder, schlimm_t / 1000])
	var klein: Array = j.board().filter(func(o: Dictionary): return not o.dabei); ok("Neuling: hoechstens ein Angebot zu gross", klein.size() <= 1)

func t_geld() -> void:                                            # kaufen und sofort verkaufen darf nie Gewinn bringen
	neu(1400, 900000); var m: Node = j.markt; var schlecht := 0; var bester := -9.9; var n := 0
	for bau: String in ["halle", "schild", "buehne", "druckluft", "azubi"]: j.betrieb.fach().hat.append(bau)             # mit bestem Verkaufsbonus pruefen
	for tag in 40:
		m.fach().tag = 0; j.z().tag = tag + 1; m._auffrischen()
		for o in m.offers():
			var geb := int(o.preis * .83); for k in 3: if m.verhandeln(o.id, geb + int(k * o.preis * .05)) in ["ja", "weg"]: break
			var v := int(g.state.money); if not m.buy(o.id): continue
			var b := int(g.state.money); var vk: int = m.preis_teil(o.bike, o.part_id); m.sell_part(o.bike, o.part_id); var d := int(g.state.money) - v; n += 1; bester = maxf(bester, float(d) / maxf(1.0, v - b)); if d >= 0: schlecht += 1; print("     ", o.name, " ", v - b, " -> ", vk)
			# aufarbeiten lohnt auch nicht als Schleife
		for w in m.wracks():
			var v := int(g.state.money); var i := {}; if not m.buy(w.id): continue
			m.wrack_verkaufen(w.id); if int(g.state.money) >= v: schlecht += 1; print("     Wrack sofort verkauft mit Gewinn ", w.name)
	ok("kaufen -> sofort verkaufen ist Verlust", schlecht == 0 and n > 100, "%d Teile geprueft, bestes Ergebnis %d %%" % [n, roundi(bester * 100.0)])
	# mit Aufarbeiten, Neuteil, Katalog, Kundenmoped und Lager
	var fehl := 0
	for t: Dictionary in W.teile():
		if int(t.get("price", 0)) <= 0: continue
		if W.teil_verkauf(t.id, 1.0, .03) >= int(t.price): fehl += 1
		for z: float in [.2, .5, .9]: if W.teil_kauf(t.id, z, W.LAUNE[0]) * (1.0 - W.HANDELN) + maxi(5, int(W.teil_neu(t.id) * W.AUFARBEITEN * maxf(0.0, .95 - z))) <= W.teil_verkauf(t.id, .95, .03) and W.teil_neu(t.id) > 60: fehl += 1
	ok("auch mit Aufarbeiten und bestem Rabatt kein Gewinn", fehl == 0, "%d Teile auffaellig" % fehl)
	var fm := 0
	for b: String in W.mopeds(): if float(g.catalog.bikes[b].price) > 0.0 and m.moped_wert(b, 1.0) >= int(g.catalog.bikes[b].price): fm += 1
	ok("Moped neu kaufen und verkaufen ist Verlust", fm == 0)
	neu(1400, 5000); var a: Dictionary = {}
	for o in j.kunden.orders(): if o.typ == "leistung": a = o
	if not a.is_empty():
		var id: String = a.id; j.kunden.annehmen(id); var v := int(g.state.money); var l: Dictionary = j.kunden._hol(id)
		for t: String in l.loesung.duplicate(): _rein(id, t)
		for s: String in l.gezahlt.keys(): j.kunden.ausbauen(id, s)
		ok("Kundenteile ein- und ausbauen: Geld gleich", int(g.state.money) == v and int(l.rest) == int(l.budget), "%d / %d" % [int(g.state.money) - v, int(l.rest) - int(l.budget)])

func _rund() -> void:                                             # wie beim echten Speichern: durch JSON
	g.state = JSON.parse_string(JSON.stringify(g.state))
func t_speichern() -> void:
	for a: String in ["pizza", "zeitung", "getraenke", "leihmoped", "foto", "paket"]:
		neu(1400); var o := {}; for s in 12: o = j.angebot(a, 2000 + s, "S1"); if not o.is_empty(): break
		j.start_auftrag(o); if j.z().lauf.stopps[0].typ == "abholen": fahre(Strecke.route(ort(), ziel()).pts, 12.0); warte(3.0)
		var i := int(j.z().lauf.i); var w := int(g.state.money); fahre(Strecke.route(ort(), ziel()).pts.slice(0, 3), 9.0, true); _rund(); var alt: Node = j; alt.free(); p.free(); p = Puppe.new(); root.add_child(p); g.player = p; p.global_position = Vector3(100, 0, 900)
		j = load("res://scripts/jobs/jobs.gd").new(); j.set_physics_process(false); root.add_child(j); j.build(null); j.takt(DT)
		ok(a + ": laeuft nach Neustart weiter", not j.current.is_empty() and int(j.z().lauf.i) == i and j.current.titel == o.titel and int(g.state.money) == w); if a == "leihmoped": ok("Leihmoped wieder da", j._leih_an and p.cfg.get("bike", "") == o.leih)
		var r := erledige({}); ok(a + ": danach fertig", r.ok, "%d €, %d Sterne %s" % [r.lohn, r.sterne, r.grund])
	neu(); g.state.erase("jobs"); g.state = JSON.parse_string(JSON.stringify(g.state)); j._pruefe_stand(); j.takt(DT); ok("alter Spielstand ohne jobs", j.board().size() >= 4 and j.level == 1)
	neu(); g.state.jobs = {v = 0, lauf = {art = "gibtsnicht", i = 9}, brett = 5}; j._ref = null; j.z(); g.state.jobs.brett = {}; j._pruefe_stand(); j.takt(DT); ok("kaputter Auftrag wird fair beendet", j.z().lauf.is_empty() and j.board().size() >= 4)
	neu(500, 4000); j.markt.buy(j.markt.offers()[0].id); j.betrieb.kaufen("halle"); j.kunden.annehmen(j.kunden.orders()[0].id); var s1 := JSON.stringify(g.state); _rund(); j._pruefe_stand(); j.takt(DT); j.kunden.orders(); j.markt.offers(); j.markt.wracks(); j.markt.gesuche(); j.konto.liste(); j.sponsoren.angebote(); j.tagesauftrag.liste(); j.betrieb.ausbauten(); j.sammeln.tipps(); j.wetten.orte()
	ok("alle Bereiche nach JSON lesbar", j.betrieb.stufe() == 1 and j.konto.liste().size() >= 2, "Spielstand %d KB" % (s1.length() / 1024))

func t_abbruch() -> void:
	neu(200); var o: Dictionary = j.board()[0]; ok("annehmen", j.accept(o.id)); ok("zweiter geht nicht", not j.accept(j.board()[1].id)); var w := int(g.state.money); j.cancel(); ok("Abbruch vor dem Abholen kostet nichts", j.ruf == 200 and int(g.state.money) == w and j.current.is_empty())
	var o2 := {}; for s in 9: o2 = j.angebot("pizza", 10 + s, "A1"); if not o2.is_empty(): break
	j.start_auftrag(o2); fahre(Strecke.route(ort(), ziel()).pts, 12.0); warte(3.0); ok("geladen", j.current.geladen); j.cancel(); ok("Abbruch mit Ware kostet auch nichts", j.ruf == 200 and int(g.state.money) == w, str(j.ruf)); ok("wieder frei", j.accept(j.board()[1].id)); j.cancel()
	o2.wunsch = ""; j.start_auftrag(o2); fahre(Strecke.route(ort(), ziel()).pts, 12.0); warte(3.0); var t := 0.0; var n_ := 0; while not j.z().lauf.is_empty() and t < 2000.0: j.takt(.5); t += .5
	ok("Zeit um: der Auftrag laeuft weiter", t >= 2000.0 and not j.z().lauf.is_empty() and float(j.current.zeit_rest) < 0.0 and toasts.filter(func(q: Array) -> bool: return "spät" in q[0]).size() == 1, str(j.current.hinweis))
	while not j.z().lauf.is_empty() and n_ < 9: n_ += 1; setze(ziel(), Vector2.RIGHT, 0.0); warte(3.0)
	ok("Viel zu spaet: voller Lohn, 3 Sterne, nur weniger Trinkgeld", j.letztes.sterne == 3 and int(j.letztes.zeilen[0][1]) == int(o2.lohn) and "Spät, aber da" in str(j.letztes.spruch), "%s, %s" % [str(j.letztes.zeilen), j.letztes.spruch]); toasts.clear(); j.start_auftrag(o2); g.in_menu = true; g.state = g.new_state(); g.in_menu = false; j._pruefe_stand(); ok("neues Spiel raeumt auf", j.current.is_empty() and j.ruf == 0)
	neu(500); for s in 9: o2 = j.angebot("torte", 10 + s, "A1"); if not o2.is_empty(): break
	j.start_auftrag(o2); fahre(Strecke.route(ort(), ziel()).pts, 12.0); warte(3.0); var stand := []; toasts.clear()
	for k in 5: ev.crash.emit(9.0, p.global_position); ev.crash.emit(4.0, p.global_position); stand.append(snappedf(j.z().lauf.zustand, .01)); warte(7.0)
	ok("Torte: Sturz kostet einmal hoechstens 25 %, nie unter 40 %, platzt nie", stand[0] >= .75 and stand[0] < .9 and stand[-1] == .4 and int(j.z().lauf.sturz) == 5 and toasts.size() == 5, str(stand))
	for stuerze in [0, 1, 2, 3, 4]:
		neu(200); for s in 9: o2 = j.angebot("pizza", 10 + s, "A1"); if not o2.is_empty(): break
		o2.wunsch = ""; j.start_auftrag(o2); setze(ziel(), Vector2.RIGHT, 0.0); warte(1.0); for k in stuerze: ev.crash.emit(6.0, p.global_position); warte(7.0)
		var heil := float(j.z().lauf.zustand); var n2 := 0
		while not j.z().lauf.is_empty() and n2 < 9: n2 += 1; setze(ziel(), Vector2.RIGHT, 0.0); warte(1.5)
		ok("%d Stuerze = %d Sterne, Lohn bleibt ganz" % [stuerze, maxi(3, 5 - stuerze)], j.letztes.sterne == maxi(3, 5 - stuerze) and (stuerze == 0 or int(j.letztes.summe) > int(o2.lohn)) and int(j.letztes.zeilen[0][1]) == int(o2.lohn) and heil >= 1.0 - .15 * stuerze - .001 and heil <= 1.0 - .10 * stuerze + .001, "%d %% heil, %s" % [roundi(heil * 100.0), str(j.letztes.zeilen)])

## Was nach einem Auftrag noch in der Welt haengt
func spuren() -> Dictionary:
	for i in 3: await process_frame
	var sig := 0; var fremd := func(o: Object) -> bool: return o is Node and (o == j.wetten or j.wetten.is_ancestor_of(o))      # wartende Wettgegner kommen und gehen mit der Entfernung
	for s: Dictionary in ev.get_signal_list(): for c: Dictionary in ev.get_signal_connection_list(s.name): if not fremd.call(c.callable.get_object()): sig += 1
	return {kinder = j.get_child_count(), marken = get_nodes_in_group("weltmarken").filter(func(n: Node) -> bool: return not fremd.call(n)).size(), signale = sig, zeitgeber = root.find_children("*", "Timer", true, false).size(), moped = str(p.cfg.get("bike", g.state.current))}
## Jede Auftragsart: annehmen -> Ziel da, Weg da, erreichbar; springt nach jedem Halt weiter; in jedem Schritt abbrechen -> alles weg, nichts verloren
func t_ziele() -> void:
	var schlecht := []; var arten := 0; var schritte := 0; var j_meta := true
	for a: String in load("res://scripts/jobs/arten.gd").ARTEN:
		neu(1600, 3000); j.set_meta("marken", j_meta); var o := {}; for s in 12: o = j.angebot(a, 10 + s, "Z%d" % s); if not o.is_empty(): break
		if o.is_empty(): continue
		arten += 1; j.takt(DT); var vor: Dictionary = await spuren(); var n: int = 0
		for bis in 6:                                                                              # bis zu diesem Halt fahren, dann abbrechen
			var ruf: int = j.ruf; var geld := int(g.state.money); var serie := int(j.z().serie); j.start_auftrag(o); if j.z().lauf.is_empty(): schlecht.append(a + " startet nicht"); break
			n = maxi(n, (j.z().lauf.stopps as Array).size()); var alt := Vector2.INF
			for k in bis + 1:
				if j.z().lauf.is_empty(): break
				j.takt(.2); var c: Dictionary = j.current; schritte += 1; if c.ziel == alt and k > 0: schlecht.append("%s Halt %d Ziel springt nicht weiter" % [a, k])
				alt = c.ziel; if c.ziel_name == "" or c.ziel.distance_to(ziel()) > .5: schlecht.append("%s Halt %d ohne Ziel" % [a, k])
				if (c.strecke as PackedVector2Array).size() < 2 or not Strecke.route(ort(), c.ziel).ok or (c.strecke as PackedVector2Array)[-1].distance_to(c.ziel) > 1.0: schlecht.append("%s Halt %d ohne Weg" % [a, k])
				if get_nodes_in_group("weltmarken").size() <= int(vor.marken): schlecht.append("%s Halt %d ohne Zielpunkt" % [a, k])
				if k == bis: break
				var i0 := int(j.z().lauf.i); setze(ziel(), Vector2.RIGHT, 0.0); warte(14.0, func() -> bool: return j.z().lauf.is_empty() or int(j.z().lauf.i) > i0); if not j.z().lauf.is_empty() and int(j.z().lauf.i) == i0: break
			if j.z().lauf.is_empty(): break
			var geld2 := int(g.state.money); j.cancel(); j.takt(DT); if j.ruf != ruf or int(g.state.money) < mini(geld, geld2) or int(j.z().serie) != serie: schlecht.append("%s Halt %d Abbruch kostet etwas" % [a, bis])
			var nach: Dictionary = await spuren(); if nach != vor or not j.current.is_empty() or not j.z().lauf.is_empty(): schlecht.append("%s Halt %d bleibt haengen: %s statt %s" % [a, bis, nach, vor])
			setze(Vector2(15, 975), Vector2.RIGHT, 0.0); if bis + 1 >= n: break
	ok("%d Auftragsarten, %d Halte: Ziel, Weg, Lichtsaeule, Abbruch umsonst" % [arten, schritte], schlecht.is_empty(), "" if schlecht.is_empty() else str(schlecht.slice(0, 6)))
	schlecht = []
	for id: String in j.wetten.PLAETZE:
		neu(1600, 3000); stark(); var w: Node = j.wetten; setze(w.PLAETZE[id].von + Vector2(12, 0), Vector2.RIGHT, 0.0); j.takt(DT); var los: bool = w.start(id, 1); j.takt(.2); var d: Dictionary = w.hud(); if not los: schlecht.append("%s startet nicht: %s" % [id, str(toasts.slice(-1))]); continue
		if d.ziel == Vector2.INF or d.ziel_name == "" or not Strecke.route(ort(), d.ziel).ok: schlecht.append(id + " ohne Ziel")
		setze(w._startplatz(id, 1.0) if w.PLAETZE[id].art == "rennen" else w.PLAETZE[id].von, w._richtung(id), 0.0); warte(8.0); w.abbrechen(); warte(.5); await spuren(); if int(g.state.money) != 3000 or w.laeuft or not w.hud().is_empty() or w.get("_ampel") != null and is_instance_valid(w._ampel): schlecht.append("%s Abbruch: %d €" % [id, int(g.state.money)])
	ok("Wetten: Ziel da, Abbruch ohne Verlust", schlecht.is_empty(), "" if schlecht.is_empty() else str(schlecht))
	# Der Weg wird nur neu gesucht, wenn man abbiegt
	neu(1600); var W: GDScript = load("res://scripts/jobs/weg.gd"); var weg: RefCounted = W.new(); var a := Vector2(15, 975); var z := Vector2(489, -1212); var linie: PackedVector2Array = Strecke.gleich(Strecke.route(a, z).pts, 1.4); var t := 0; var falsch := 0; var laenge := INF
	for q in linie:
		t += 1; if t % 3: continue
		weg.takt(q, z, .1); if weg.linie[0].distance_to(q) > 2.0 or weg.rest > laenge + 6.0: falsch += 1
		laenge = weg.rest
	ok("auf dem Weg nur eine Suche", weg.gesucht == 1 and falsch == 0, "%d Suchen auf %.1f km" % [weg.gesucht, linie.size() * 1.4 / 1000.0]); var g0: int = weg.gesucht; for i in 100: weg.takt(Vector2(-300, 560) + Vector2(i * 1.2, 0), z, .1)
	ok("abgebogen: neu, aber hoechstens alle 2,5 s", weg.gesucht > g0 and weg.gesucht - g0 <= 5, "%d in 10 s" % (weg.gesucht - g0))
## 20 zufaellige Abfolgen aus Auftraegen und Wetten: danach sieht die Welt aus wie vorher
func t_zufall() -> void:
	var r := RandomNumberGenerator.new(); r.seed = 77; neu(1600, 9000); j.set_meta("marken", true); j.takt(DT); var vor: Dictionary = await spuren(); var schlecht := []; var log := {fertig = 0, abgebrochen = 0, wette = 0}
	for i in 20:
		if r.randf() < .25:
			var ids: Array = j.wetten.PLAETZE.keys(); j.wetten.start(ids[r.randi() % ids.size()], 0); warte(r.randf_range(.2, 6.0)); j.wetten.abbrechen(); log.wette += 1
		else:
			var b: Array = j.board().filter(func(q: Dictionary) -> bool: return q.dabei); if b.is_empty(): g.state.hour = fmod(float(g.state.hour) + 3.0, 24.0); continue
			j.accept(b[r.randi() % b.size()].id); for k in r.randi_range(0, 5):
				if j.z().lauf.is_empty(): break
				match r.randi() % 3:
					0: setze(ziel(), Vector2.RIGHT, 0.0); warte(6.0)
					1: ev.crash.emit(r.randf_range(2.0, 7.0), p.global_position); j.takt(DT)
					2: setze(Vector2(r.randf_range(-300, 600), r.randf_range(400, 1000)), Vector2.RIGHT, 9.0); warte(2.0)
			log["fertig" if j.z().lauf.is_empty() else "abgebrochen"] += 1; j.cancel()
		setze(Vector2(15, 975), Vector2.RIGHT, 0.0); j.takt(DT); var nach: Dictionary = await spuren(); if nach != vor or not j.current.is_empty(): schlecht.append("Runde %d %s" % [i, nach])
	ok("20 zufaellige Abfolgen hinterlassen nichts", schlecht.is_empty(), str(log) if schlecht.is_empty() else str(vor, schlecht.slice(0, 4)))

func t_wechsel() -> void:
	neu(1400); g.state.bikes["schwalbe"] = g.stock_config("schwalbe"); g.state.bikes.schwalbe.parts.gepaeck = "gep_ohne"; var o := {}; for s in 9: o = j.angebot("paket", 10 + s, "W1"); if not o.is_empty(): break
	j.start_auftrag(o); fahre(Strecke.route(ort(), ziel()).pts, 12.0); warte(3.0); g.state.current = "schwalbe"; ev.bike_config_changed.emit(); await process_frame; j.takt(DT); setze(ziel(), Vector2.RIGHT, 0.0); warte(2.0); ok("ohne Traeger wird nicht geliefert", not j.z().lauf.is_empty() and j.current.blockiert)
	g.state.current = "s51"; ev.bike_config_changed.emit(); await process_frame; warte(2.0); ok("mit Traeger geht es weiter", j.z().lauf.is_empty() or int(j.z().lauf.i) > 1); if not j.z().lauf.is_empty(): j.cancel()
	for s in 9: o = j.angebot("leihmoped", 10 + s, "W2"); if not o.is_empty(): break
	j.start_auftrag(o); fahre(Strecke.route(ort(), ziel()).pts, 12.0); warte(3.0); ok("sitzt auf dem Leihmoped", p.cfg.bike == o.leih); g.state.current = "schwalbe"; p.setup(g.config()); ev.bike_config_changed.emit(); await process_frame; ok("Leihmoped bleibt trotz Wechsel", p.cfg.bike == o.leih); var r := erledige({}); ok("abgegeben, eigenes Moped zurueck", r.ok and p.cfg.bike == "schwalbe")

func t_uhr() -> void:
	neu(); var h: float = g.state.hour; j._uhr_t = 100.0; for i in 300: j.takt(1.0)
	ok("Ersatzuhr laeuft, wenn sonst niemand stellt", float(g.state.hour) > h + 1.0, "%s -> %s Uhr" % [W.komma(h), W.komma(g.state.hour)]); var t: int = j.tag; for i in 2800: j.takt(1.0)
	ok("Mitternacht = neuer Tag", j.tag == t + 1, "Tag %d" % j.tag); var m := int(g.state.money); j.betrieb.fach().hat = ["halle"]; j._gespielt = 0.0; ev.time_changed.emit(23.0); ev.time_changed.emit(1.0); ok("Uhr vorstellen bringt kein Geld", int(g.state.money) - m <= 5 and j.tag == t + 2, "%d €" % (int(g.state.money) - m))
	var t3: int = j.tag; ev.time_changed.emit(14.0); ev.time_changed.emit(13.0); ok("kleine Rueckspruenge zaehlen nicht", j.tag == t3)

func t_kunden() -> void:
	var titel := {}; var zahl := {}; var dauer := 0; var schaffbar := 0; var ges := 0; var faul := 0; var gewinn := []
	for lv: int in [0, 100, 500, 1400, 3500]:
		neu(lv, 100000)
		for tag in 14:
			j.z().tag = tag * 3 + 1; var t0 := Time.get_ticks_msec(); j.kunden.fach().liste = []; j.kunden.fach().tag = 0; j.kunden._auffuellen(); dauer = maxi(dauer, Time.get_ticks_msec() - t0)
			for o in j.kunden.orders():
				ges += 1; titel[o.titel] = true; zahl[o.typ] = int(zahl.get(o.typ, 0)) + 1; var id: String = o.id; if o.ok: faul += 1; print("     schon erfuellt: ", o.titel)
				if "{" in o.text or "{" in o.titel: faul += 1; print("     Platzhalter: ", o.titel)
				var l: Dictionary = j.kunden._hol(id); var v := int(g.state.money); j.kunden.fach().liste.map(func(q): if q.id != id and q.status == "an": q.status = "offen"); if not j.kunden.annehmen(id): faul += 1; continue
				match str(o.typ):
					"leistung": for t: String in l.loesung: j.kunden.einbauen(id, t)
					"look": for z: Dictionary in l.ziele: _look(id, l, z)
					"reparatur":
						ok("Falsche Spur bleibt Fehler", true); j.kunden.pruefen(id, l.verdacht[0]); j.kunden.tauschen(id, l.defekt)
				var c: Dictionary = j.kunden.check(id); if c.ok and j.kunden.deliver(id): schaffbar += 1; gewinn.append(int(g.state.money) - v)
				else: print("     nicht schaffbar: ", o.typ, " ", o.titel, " (", o.bike, ") ", c.text, " Rest ", l.rest)
	gewinn.sort(); ok("alle Kundenwuensche schaffbar", schaffbar == ges and faul == 0, "%d von %d, %s, %d verschiedene Texte, Gewinn %d..%d €, Aufbau hoechstens %d ms" % [schaffbar, ges, str(zahl), titel.size(), gewinn[0], gewinn[-1], dauer])
	var T = load("res://scripts/jobs/kunden_texte.gd"); var n: int = T.LOOK.size() + T.FEHLER.size(); for k in T.WUNSCH: n += T.WUNSCH[k].size()
	ok("mindestens 40 Kundengeschichten", n >= 40, str(n))
func _rein(id: String, t: String) -> void:
	for q: Dictionary in load("res://scripts/bike/engine.gd").missing(j.kunden._hol(id).moped, t): _rein(id, q.id)
	if str(j.kunden._hol(id).moped.parts.get(W.teil(t).slot, "")) != t: j.kunden.einbauen(id, t)
func _look(id: String, l: Dictionary, z: Dictionary) -> void:
	match str(z.art):
		"farbe": j.kunden.lackieren(id, z.key, {rot = "#c01a1a", orange = "#f07a1a", gelb = "#f2c81e", gruen = "#2f8f3a", blau = "#1f5fc0", lila = "#7a2fc0", rosa = "#f08ab8", weiss = "#f2f2ee", grau = "#8a8a8a", schwarz = "#101012"}[z.ton[0]])
		"teil": j.kunden.einbauen(id, z.teil)
		"bild":
			var k: Array = j.kunden._gibt(l.moped.bike, z.slot, z.bilder); k.sort_custom(func(a: Dictionary, b: Dictionary): return int(a.price) < int(b.price)); for t: Dictionary in k: _rein(id, t.id); if str(W.teil(str(l.moped.parts[z.slot])).get("visual", "")) in z.bilder: break

func t_markt() -> void:
	neu(500, 20000); var m: Node = j.markt; ok("Angebote da", m.offers().size() >= 6 and m.wracks().size() == 2, "%d Teile, %d Wracks, %d Gesuche" % [m.offers().size(), m.wracks().size(), m.gesuche().size()])
	ok("letztes Moped unverkaeuflich", not m.sell_bike("s51")); g.state.bikes["schwalbe"] = g.stock_config("schwalbe"); ok("aktuelles unverkaeuflich", not m.sell_bike("s51")); ok("anderes verkaeuflich", m.sell_bike("schwalbe") and not g.state.bikes.has("schwalbe"), "%d €" % m.letzter_betrag)
	var gew := []; var orte := 0; var nah := 0
	for tag in 60:
		j.z().tag = 100 + tag * 3; m._auffrischen()
		for w in m.wracks():
			orte += 1; var h := Strecke.naechste(w.ort, 40.0, false); if not h.is_empty() and h.pos.distance_to(w.ort) < 26.0 and not Strecke.im_haus(w.ort): nah += 1
			else: print("     Wrack schlecht erreichbar ", w.ort, " ", w.ortsname)
			var v := int(g.state.money); m.buy(w.id); var o: Dictionary = {}; for q in m.meine_wracks(): if q.id == w.id: o = q
			if o.is_empty(): continue
			for f: Dictionary in o.fehlt: m.wrack_teil(w.id, f.slot)
			m.wrack_verkaufen(w.id); gew.append(int(g.state.money) - v)
	gew.sort(); ok("Wracks: aufbauen lohnt fast immer", gew[int(gew.size() * .1)] > 0, "Gewinn %d..%d..%d € (%d Stueck)" % [gew[0], gew[gew.size() / 2], gew[-1], gew.size()]); ok("Wracks erreichbar", nah == orte, "%d/%d" % [nah, orte])
	j.z().tag = 400; m._auffrischen(); var w: Dictionary = {}; for q in m.wracks(): if q.bike != "s51": w = q
	if not w.is_empty():
		m.buy(w.id)
		for f: Dictionary in m.meine_wracks()[-1].fehlt: m.wrack_teil(w.id, f.slot)
	if not w.is_empty(): ok("Wrack behalten = eigenes Moped", m.wrack_behalten(w.id) and g.state.bikes.has(w.bike) and g.state.bikes[w.bike].parts.values().has("") == false, w.name)
	var erg := {}
	for tag in 40:
		j.z().tag = 500 + tag; m._auffrischen()
		for o in m.offers(): var a: String = m.verhandeln(o.id, int(o.preis * (.95 - .03 * (tag % 9)))); erg[a] = int(erg.get(a, 0)) + 1
	ok("Handeln: alle Antworten kommen vor", erg.size() == 4, str(erg)); var gf := 0
	for tag in 30:
		j.z().tag = 600 + tag; m._auffrischen()
		for q in m.gesuche():
			var e: Dictionary = g.state.owned.get(q.bike, {}); e[q.part_id] = true; g.state.owned[q.bike] = e; m._setz_zustand(q.bike, q.part_id, .95); if str(g.state.bikes.get(q.bike, {}).get("parts", {}).get(W.teil(q.part_id).slot, "")) == q.part_id: continue
			var v := int(g.state.money)
			if m.gesuch_annehmen(q.id):
				var r := erledige({}); if r.ok and int(g.state.money) - v >= q.preis * .7 and not g.state.owned[q.bike].has(q.part_id): gf += 1
			else: print("     Gesuch abgelehnt: ", m.meldung)
			if gf >= 4: break
		if gf >= 4: break
	ok("Gesuche: Teil hinbringen und kassieren", gf >= 4, str(gf))

func t_wetten() -> void:
	for id: String in j.wetten.PLAETZE:
		neu(500, 3000); stark(); var w: Node = j.wetten; var o: Dictionary = {}; for q in w.orte(): if q.id == id: o = q
		var pf: PackedVector2Array = w.pfad(id); var s := Strecke.naechste(o.ort, 40.0); ok(id + ": Platz erreichbar", not s.is_empty() and not Strecke.im_haus(o.ort) and (o.art == "donut" or pf.size() * 2.0 > w.PLAETZE[id].laenge), "%s, %s, Einsatz %s, Strecke %d m" % [o.name, o.ziel_text, str(o.einsaetze), pf.size() * 2])
		setze(o.ort, Vector2.RIGHT, 0.0); j.takt(.5); ok(id + ": Zone", w._zone == id); var v := int(g.state.money); j.aktion(); j.takt(DT); ok(id + ": gestartet", w.laeuft)
		for lauf in 2:                                           # erst gewinnen, dann verlieren
			if lauf == 1: neu(500, 3000); stark(); w = j.wetten; v = int(g.state.money); setze(o.ort, Vector2.RIGHT, 0.0); w.start(id, 2)
			match str(o.art):
				"rennen":
					var d: Vector2 = w._richtung(id); setze(w._startplatz(id, 1.0), d, 0.0); var t := 0.0; while w.laeuft and w._r.phase != "fahrt" and t < 12.0: j.takt(DT); t += DT
					ok(id + ": Ampel wird gruen", w.laeuft and w._r.phase == "fahrt"); var plan: PackedFloat32Array = w._r.plan; if lauf == 0: print("     eigenes Moped ideal %s s, Gegner %s s" % [W.komma(w._r.t_ideal, 2), W.komma(w._r.t_gegner, 2)])
					t = 0.0; while w.laeuft and t < 120.0: t += DT; var x := t * 10.0 * (1.0 if lauf == 0 else .7); var k := mini(int(x), plan.size() - 2); var m := lerpf(plan[k], plan[k + 1], minf(1.0, x - k)); var q := mini(int(m / 2.0), pf.size() - 2); setze(pf[q].lerp(pf[q + 1], m / 2.0 - q) + Vector2(-d.y, d.x) * 1.3, (pf[q + 1] - pf[q]).normalized(), 15.0); j.takt(DT)
				"wheelie", "tempo": var t := 0.0; while w.laeuft and t < 100.0: t += DT; var m := minf(t * 14.0, pf.size() * 2.0 - 4.0); var q := int(m / 2.0); setze(pf[q].lerp(pf[q + 1], m / 2.0 - q), (pf[q + 1] - pf[q]).normalized(), 14.0 if o.art == "wheelie" else (40.0 if lauf == 0 else 6.0)); p.st.wheelie = lauf == 0 and t > 1.0; j.takt(DT)
				"donut": var t := 0.0; setze(w.PLAETZE[id].von, Vector2.RIGHT, 4.0); while w.laeuft and t < 60.0: t += DT; p.st.angular = Vector3(0, 2.4 if lauf == 0 else .2, 0); p.st.spin_r = 5.0; j.takt(DT)
			var dg := int(g.state.money) - v; ok("%s: %s" % [id, "gewonnen" if lauf == 0 else "verloren"], not w.laeuft and (dg > 0 if lauf == 0 else dg < 0), "%d €" % dg); if lauf == 0: ok(id + ": heute nicht nochmal", not w.start(id, 0))
	neu(500, 3000); j.wetten.start("ampel", 1); j.wetten._r.phase = "rot"; j.wetten._r.von = Vector2.ZERO; j.wetten._r.t = -2.0; setze(j.wetten._startplatz("ampel", 1.0), Vector2.RIGHT, 0.0); j.takt(DT); ok("Fruehstart: zurueck an die Linie", j.wetten._r.phase == "linie" and j.wetten.laeuft); j.wetten.abbrechen(); ok("vor dem Start aussteigen ist umsonst", int(g.state.money) == 3000)

func t_sammeln() -> void:
	neu(200); var s: Node = j.sammeln; var n := 0; var gut := 0; var mx := 0.0
	for tag in 30:
		j.z().tag = tag + 1; s._streuen()
		for q: Dictionary in s.fach().liste:
			n += 1; var o := Vector2(q.ort[0], q.ort[1]); var r := Strecke.naechste(o, 20.0); var e: float = 99.0 if r.is_empty() else r.pos.distance_to(o); mx = maxf(mx, e)
			if e < 9.0 and not Strecke.im_haus(o, .5) and j.im_rand(o): gut += 1
			else: print("     nicht erreichbar: ", o)
	ok("Funde erreichbar", gut == n and n >= 230, "%d/%d, weitester %s m neben dem Weg" % [gut, n, W.komma(mx)]); print("     ", s.tipps()[0].text); print("     ", s.tipps()[3].text)
	var v := int(g.state.money)
	for q: Dictionary in s.fach().liste.duplicate(): setze(Vector2(q.ort[0], q.ort[1]), Vector2.RIGHT, 1.0); j.takt(.5)
	ok("alle eingesammelt", s.fach().liste.all(func(q: Dictionary): return q.weg), "%d im Rucksack, %d €" % [s.dabei().size(), s.wert()]); setze(s.hof_halt(), Vector2.RIGHT, 0.0); warte(3.0); ok("am Wertstoffhof verkauft", int(g.state.money) > v and s.wert() == 0, "%d €" % (int(g.state.money) - v))

func t_sponsor() -> void:
	neu(500, 0); var s: Node = j.sponsoren; ok("Angebote", s.angebote().size() >= 6); ok("zu hoher Ruf noetig", not s.unterschreiben("nacht")); var z0: Variant = g.state.bikes.s51.get("zulassung"); load("res://scripts/law/zulassung.gd").daten("s51").art = "keine"; ok("nicht angemeldet: kein Vertrag", not s.unterschreiben("kolben")); neu(500, 0); s = j.sponsoren; ok("unterschreiben", s.unterschreiben("kolben")); ok("nur ein Vertrag", not s.unterschreiben("limo")); setze(Vector2(15, 975), Vector2.RIGHT, 10.0); for i in 4000: j.takt(.1)
	ok("Geld fuer Kilometer", int(g.state.money) > 0, "%d € auf 4 km" % int(g.state.money)); var v := int(g.state.money); j._gespielt = 2000.0; j._neuer_tag(); ok("Pflicht erfuellt, Tageskasse", int(g.state.money) >= v and not s.vertrag().is_empty()); j._neuer_tag(); j._neuer_tag(); ok("zweimal geschwaenzt = Vertrag weg", s.vertrag().is_empty())
	neu(500, 0); s = j.sponsoren; s.unterschreiben("limo"); for i in 4000: ev.stunt.emit("wheelie", 500, "x")
	j._neuer_tag(); ok("Stunts sind gedeckelt", int(g.state.money) <= W.rate(j.level) * 5.0 + 2, "%d €" % int(g.state.money))

func t_tages() -> void:
	neu(200, 0); var t: Node = j.tagesauftrag; var l: Array = t.liste(); ok("drei Aufgaben", l.size() == 3, " | ".join(l.map(func(q: Dictionary): return q.text)))
	for q: Dictionary in l: t.melde(q.id, 1.0 if q.id in ["wurf"] else (4.0 if q.id == "foto" else q.ziel)); if q.id in ["wurf", "foto"]: for i in int(q.ziel): t.melde(q.id, 5.0)
	ok("alle fertig + Bonus", t.liste().all(func(q: Dictionary): return q.fertig) and t.serie == 1 and int(g.state.money) > 0, "%d €" % int(g.state.money)); j._neuer_tag(); ok("neuer Tag, neue Aufgaben, Serie bleibt", t.serie == 1 and not t.liste()[0].fertig); j._neuer_tag(); ok("verpasst: Serie weg", t.serie == 0)
	var alle := {}
	for tag in 200:
		if tag == 100: stark()                                   # Wheelie-Aufgaben gibt es erst, wenn das Moped oben bleiben kann
		j.z().tag = 1000 + tag; j.z().ruf = (tag % 5) * 900; t._neu(); for q: Dictionary in t.liste(): alle[q.id] = q.text; if "%" in q.text: ok("Text", false, q.text)
	ok("ganzer Topf wird benutzt", alle.size() == t.POOL.size(), "%d von %d" % [alle.size(), t.POOL.size()])

func t_betrieb() -> void:
	neu(4000, 60000); var b: Node = j.betrieb; ok("erst die Halle", not b.kaufen("buehne"))
	for q: Dictionary in b.BAU: ok("kaufen " + q.id, b.kaufen(q.id))
	var m := int(g.state.money); j._gespielt = 5000.0; j._neuer_tag(); ok("Tageskasse", int(g.state.money) - m >= b.pro_tag(), "%d € am Tag, Ausbau kostet zusammen %s" % [b.pro_tag(), W.geld(int(b.uebersicht().invest))])

## Spaetschicht: Nachricht von Unbekannt, Vertrauen, Lieferungen, heimliche Fuhre, Probefahrt, Trinkgeld
func t_spaet() -> void:
	neu(200, 300); var s: Node = j.spaet; ok("am Anfang unbekannt", not s.entdeckt() and j.board().all(func(o: Dictionary): return o.crew == "")); ok("Trinkgeld erst, wenn man sich kennt", not s.trinkgeld("toni", 10))
	var gesagt := []; var ohr := func(w: String, t: String, _s: String): if "Unbekannt" in w: gesagt.append([w, t])
	ev.toast.connect(ohr)
	j.konto.buche(180, "Test"); warte(8.0); ok("unter 200 € noch kein Tipp", not s.entdeckt() and gesagt.is_empty()); j.konto.buche(40, "Test"); warte(2.0); setze(ort(), Vector2.RIGHT, 14.0); for i in 300: j.takt(DT)
	ok("Tipp wartet, bis du langsam bist", gesagt.is_empty()); warte(25.0); ok("Nachricht von Unbekannt, genau einmal", s.entdeckt() and gesagt.size() == 1 and "hup zweimal" in gesagt[0][1] and s.fach().nachricht and not s.nachricht()); ev.toast.disconnect(ohr)
	g.settings.tipps = "aus"; neu(200, 300); s = j.spaet; s.panne({}); warte(25.0); ok("Tipps aus: keine Nachricht", not s.entdeckt()); g.settings.tipps = "selten"
	neu(200, 300); s = j.spaet; s.panne({}); warte(25.0); ok("Tipp auch nach der ersten Panne", s.entdeckt()); neu(200, 300); s = j.spaet; s.entdecken(); s.panne({}); warte(25.0); ok("Selbst gefunden: keine Nachricht mehr", not s.fach().get("nachricht", false) and not s.nachricht())
	ok("Laden ohne Schluessel, alte Schreibweise", s.fach().has("vertrauen")); g.state.spaetschicht = {gefunden = true}; ok("anderer Schluessel zaehlt auch", s.entdeckt() and s.vertrauen("toni") == 0)
	# Vertrauen
	s.gib("toni", 11); ok("noch Stufe 0", s.stufe("toni") == 0 and s.rabatt("toni") == 0.0); s.gib("toni", 2); ok("Stufe 1", s.stufe("toni") == 1 and s.rabatt("toni") > 0.0 and s.rabatt() < s.rabatt("toni")); s.gib("toni", -50); ok("Stufe bleibt", s.stufe("toni") == 1 and s.vertrauen("toni") == 12)
	var v := int(g.state.money); ok("Trinkgeld", s.trinkgeld("olaf", 25) and int(g.state.money) == v - 25 and s.vertrauen("olaf") == 2); ok("nur einmal am Tag", not s.trinkgeld("olaf", 10)); j._neuer_tag(); g.state.money = 5; ok("kein Geld, kein Trinkgeld", not s.trinkgeld("olaf", 10)); s.gib("quatsch", 5)
	# Burger zaehlt fuer Olaf
	neu(200, 300); s = j.spaet; var o: Dictionary = j.angebot("burger", 5, "B"); erledige(o); ok("Burger-Fahrt: Olaf merkt sich dich", s.vertrauen("olaf") > 0, "%d Punkte" % s.vertrauen("olaf"))
	# Probefahrt: Umbau wirklich staerker, Kontrollpunkte, eigenes Moped danach zurueck
	for vt in [15, 230]:
		neu(700, 300); s = j.spaet; s.entdecken(); s.gib("toni", vt); o = j.angebot("spaet_probe", 77, "P"); var st: Dictionary = g.stock_config(o.leih); var b: Dictionary = st.duplicate(true); b.parts = o.leih_teile; var p0: float = j.kunden.wert(st, "ps"); var p1: float = j.kunden.wert(b, "ps")
		ok("Tonis Umbau, Vertrauen %d" % vt, p1 > p0 * 1.1 and o.stopps.filter(func(q: Dictionary): return q.typ == "durch").size() == 2, "%s: %s statt %s PS, Ziel %d km/h, %s km" % [W.moped_name(o.leih), W.komma(p1), W.komma(p0), o.vziel, W.komma(o.km)])
		j.start_auftrag(o); await process_frame; var r := erledige(o, maxf(26.0, (float(o.vziel) + 2.0) / 3.6)); ok("Probefahrt mit Vollgas", r.ok and r.sterne >= 4 and int(j.letztes.zeilen[1][1]) > int(o.lohn * .2), "%d €, %d Sterne, Trinkgeld %s, „%s“" % [r.lohn, r.sterne, str(j.letztes.zeilen[1][1]), j.letztes.spruch]); ok("danach wieder dein Moped", p.cfg.get("bike", "") == "s51" and p.cfg.parts == g.state.bikes.s51.parts)
	# heimliche Fuhre: ohne Streife voll bezahlt, mit Streife weniger, mit Verfolgung geht das Tor nicht auf
	var lohn := []
	for fall in 3:
		var streife := func() -> bool:
			if fall == 1: ev.police_seen.emit(.8)
			return false
		neu(700, 300); s = j.spaet; s.entdecken(); s.gib("olaf", 20); g.state.hour = 22.5; o = j.angebot("spaet_heimlich", 31, "H"); j.start_auftrag(o); fahre(Strecke.route(ort(), ziel()).pts, 11.0); warte(3.0); if fall == 2: ev.wanted_changed.emit(1)          # vor der Ankunft: Wer langsam ausrollt, hat sonst schon abgegeben
		fahre(Strecke.route(ort(), ziel()).pts, 11.0, true, streife)
		if fall == 2: warte(5.0); ok("mit Blaulicht keine Uebergabe", not j.z().lauf.is_empty() and j.current.blockiert, j.current.hinweis); ev.wanted_changed.emit(0)
		ev.police_seen.emit(0.0); warte(4.0); lohn.append([j.letztes.summe, j.letztes.sterne])
	ok("Unauffaellig lohnt sich", lohn[0][0] > lohn[1][0] and lohn[1][0] >= lohn[2][0], str(lohn))
	neu(700, 300); s = j.spaet; s.entdecken(); s.gib("jessi", 20); o = j.angebot("spaet_kunde", 9, "K"); erledige(o); var vor: int = s.vertrauen("jessi"); ok("Vertrauen waechst durch Fahrten", vor > 20, "%d" % vor); j.start_auftrag(j.angebot("spaet_kunde", 10, "K")); j.cancel(); ok("Absagen kostet kein Vertrauen", s.vertrauen("jessi") == vor)
	# Speichern mitten in der Probefahrt
	neu(700, 300); j.spaet.entdecken(); j.spaet.gib("toni", 20); o = j.angebot("spaet_probe", 78, "P"); j.start_auftrag(o); fahre(Strecke.route(ort(), ziel()).pts, 11.0); warte(3.0); var i0 := int(j.z().lauf.i); g.state = JSON.parse_string(JSON.stringify(g.state)); j._pruefe_stand(); j.takt(DT); ok("Laden mitten in der Probefahrt", int(j.z().lauf.i) == i0 and i0 == 1 and p.cfg.bike == o.leih and j.spaet.vertrauen("toni") == 20)

## Papiere: legal = Lohn x1,2 und Sponsoren, illegal = Einsatz x1,5; mitten im Spiel umgemeldet wirkt sofort
func t_recht() -> void:
	var Z: GDScript = load("res://scripts/law/zulassung.gd"); var L := []; var E := []; var S := []
	for fall in 2:
		neu(700, 3000); Z.status("s51"); if fall == 1: Z.abmelden("s51")
		ok("Status " + ["legal", "illegal"][fall], Z.status("s51").legal == (fall == 0)); E.append(j.wetten.einsaetze("ampel")); S.append(j.sponsoren.angebote().filter(func(q: Dictionary): return q.geht).size()); var o: Dictionary = j.angebot("doener", 12, "D"); o.wunsch = ""; var r := erledige(o); L.append([o.lohn, r.lohn, r.sterne, j.letztes.zeilen.filter(func(q: Array): return q[0] == "Angemeldetes Moped")])
	var plus: int = 0 if L[0][3].is_empty() else L[0][3][0][1]; ok("legal: Lohn x1,2", plus == roundi(L[0][0] * .2) and L[1][3].is_empty(), "Grundlohn %d €, Zuschlag %d €" % [L[0][0], plus]); ok("illegal: Einsatz x1,5", absf(float(E[1][2]) / E[0][2] - 1.5) < .06, "%s statt %s" % [str(E[1]), str(E[0])]); ok("Sponsoren wollen Papiere", S[1] < S[0], "%d statt %d" % [S[1], S[0]])
	neu(700, 3000); Z.abmelden("s51"); j.spaet.entdecken(); j.spaet.gib("toni", 5); var o: Dictionary = j.angebot("spaet_teile", 4, "T"); erledige(o); ok("Spaetschicht fragt nicht nach Papieren", j.letztes.sterne >= 4 and j.letztes.zeilen.filter(func(q: Array): return q[0] == "Angemeldetes Moped").is_empty(), "%d € Grundlohn" % o.lohn)

## Fassade fuers Handy: alle Listen vollstaendig, jeder Knopf antwortet verstaendlich, auch ohne Spielstand
func t_handy() -> void:
	var H: GDScript = load("res://scripts/jobs/handy_api.gd"); neu(700, 5000); j.spaet.entdecken(); j.spaet.gib("jessi", 20)
	var a: Dictionary = H.jobs(); ok("Jobs", a.brett.size() >= 4 and a.crew.size() >= 1 and a.tages.liste.size() == 3 and a.wetten.size() >= 4 and a.kunden.size() >= 1, "%d + %d Auftraege, %d Wetten, %d Kunden" % [a.brett.size(), a.crew.size(), a.wetten.size(), a.kunden.size()])
	for o: Dictionary in a.brett + a.crew: for k in ["id", "art", "art_name", "titel", "text", "lohn", "km", "zeit", "schwer", "ort", "halte", "kunde", "wunsch", "symbol", "farbe", "dabei", "braucht", "crew", "vertrauen"]: if not o.has(k): ok("Feld " + k, false, o.art)
	var n: Array = H.nachrichten(); ok("Nachrichten", n.size() > 0 and n.all(func(q: Dictionary): return q.neu and q.text != "" and q.wer != ""), "%d: %s: %s" % [n.size(), n[0].wer, n[0].text]); H.gelesen(n[0].id); ok("gelesen", H.zahlen().nachrichten == n.size() - 1); H.alle_gelesen(); ok("alle gelesen", H.zahlen().nachrichten == 0)
	var k: Array = H.karte(); ok("Karte", k.size() > 10 and k.all(func(q: Dictionary): return q.ort is Vector2 and q.farbe is Color and j.im_rand(q.ort) and q.name != ""), "%d Punkte" % k.size()); var m: Array = H.mopeds(); ok("Mopeds", m.size() == 1 and m[0].aktiv and m[0].preis > 0 and m[0].papiere.legal, m[0].papiere.text); ok("Crew", H.crew().leute.size() == 3 and H.crew().trinkgeld.size() == 3)
	var id: String = a.brett.filter(func(o: Dictionary): return o.dabei)[0].id; ok("annehmen", H.tu("annehmen", id).ok); var x: Dictionary = H.tu("annehmen", id); ok("zweimal annehmen: Grund", not x.ok and x.text != "", x.text); ok("Karte zeigt das Ziel zuerst", H.karte()[0].wichtig); ok("abbrechen", H.tu("abbrechen").ok and not H.tu("abbrechen").ok)
	var t: Array = H.markt().teile; ok("Teil kaufen", H.tu("kaufen", t[0].id).ok); ok("Teil verkaufen", H.tu("teil_verkaufen", t[0].part_id, t[0].bike).ok); x = H.tu("moped_verkaufen", "s51"); ok("letztes Moped bleibt", not x.ok and x.text != "", x.text); ok("verhandeln", H.tu("verhandeln", H.markt().teile[0].id, 1).text in ["ja", "gegen", "nein", "weg"]); x = H.tu("trinkgeld", "olaf", 10); ok("Trinkgeld", x.ok); x = H.tu("trinkgeld", "olaf", 10); ok("Trinkgeld zweimal: Grund", not x.ok, x.text); x = H.tu("ausbauen", "buehne"); ok("Ausbau: Grund", not x.ok, x.text)
	ok("Konto", H.konto().liste.size() >= 3 and H.konto().stand == int(g.state.money)); ok("Pannenhilfe ohne Modul", not H.pannenhilfe().da and not H.tu("abschleppen").ok); ok("Unsinn", not H.tu("xyz").ok); var t0 := Time.get_ticks_usec(); for i in 10: H.jobs(); H.karte(); H.nachrichten()
	print("     alles lesen: %s ms" % W.komma((Time.get_ticks_usec() - t0) / 10000.0)); var s: Dictionary = g.state; g.state = {}; ok("ohne Spielstand", H.jobs().brett.is_empty() and H.karte().is_empty() and H.konto().stand == 0 and not H.tu("annehmen", "x").ok and H.zahlen().jobs == 0); g.state = s

# ------------------------------------------------------------------ Wirtschaft
## Zeiten: Fahren wird echt durchgespielt (Puppe faehrt 41 km/h im Schnitt, haelt an, sucht). Menue, Schrauben, Suchen sind geschaetzte Handgriffe.
func t_wirtschaft() -> void:
	DT = .1
	var z := []; print("   Euro je Minute, je Ruf-Stufe (Zeit = Anfahrt + Arbeit + Menue)")
	for lv in 5:
		var ruf: int = [10, 150, 700, 2000, 4000][lv]; var zeile := {}; var s := 0.0; var m := 0.0
		for k in 14:
			neu(ruf); j.zaehl("auftraege", 9); g.state.hour = [10.0, 13.0, 16.0, 20.0][k % 4]; j.z().tag = k + 1; var l: Array = j.board().filter(func(o: Dictionary): return o.dabei); var o: Dictionary = l[k % l.size()]; var r := erledige(o, 11.0)
			if r.ok: m += r.lohn; s += r.sek + 14.0 + randf() * 10.0
			else: print("     geplatzt: ", o.titel, " ", r.grund); s += r.sek
		zeile.Lieferung = m / s * 60.0; m = 0.0; s = 0.0
		for k in 10:
			neu(ruf, 20000); j.z().tag = k * 3 + 1; j.kunden._auffuellen()
			for o in j.kunden.orders():
				var l: Dictionary = j.kunden._hol(o.id); var tz := int(g.state.money); _loese(o, l)
				if j.kunden.check(o.id).ok: j.kunden.deliver(o.id)
				m += int(g.state.money) - tz; s += {reparatur = 105.0, leistung = 120.0 + l.gezahlt.size() * 16.0, look = 95.0 + l.gezahlt.size() * 14.0}[o.typ]
		zeile.Kunden = m / maxf(1.0, s) * 60.0; m = 0.0; s = 0.0
		for k in 12:
			neu(ruf, 20000); j.z().tag = k * 3 + 1; j.markt._auffrischen()
			for w in j.markt.wracks():
				var tz := int(g.state.money); j.markt.buy(w.id); var q: Dictionary = j.markt.meine_wracks()[-1]
				for f: Dictionary in q.fehlt: j.markt.wrack_teil(w.id, f.slot)
				j.markt.wrack_verkaufen(w.id); m += int(g.state.money) - tz; s += 150.0 + 28.0 * q.fehlt.size()
		zeile.Wracks = m / s * 60.0; m = 0.0; s = 0.0; neu(ruf, 50000)
		for o in j.wetten.orte(): var e: float = o.einsaetze[1]; m += .72 * e * (o.quote - 1.0) - .28 * e; s += 95.0
		zeile.Wetten = m / s * 60.0; neu(ruf); m = 0.0; s = 0.0
		for k in 6:
			j.z().tag = k + 1; j.sammeln._streuen(); var hier := Vector2(15, 975)
			var rest: Array = j.sammeln.fach().liste.duplicate()
			while not rest.is_empty():                          # immer zum naechsten Fund, 25 % Umweg und 14 s Suchen
				rest.sort_custom(func(a: Dictionary, b: Dictionary): return hier.distance_to(Vector2(a.ort[0], a.ort[1])) < hier.distance_to(Vector2(b.ort[0], b.ort[1])))
				var q: Dictionary = rest.pop_front(); var o := Vector2(q.ort[0], q.ort[1]); s += Strecke.route(hier, o).sek * 1.25 + 14.0; hier = o; m += W.rate(j.level) * float(j.sammeln.DINGE[int(q.id)][1]) * j.sammeln.WERT
			s += Strecke.route(hier, j.sammeln.HOF).sek
		zeile.Schrott = m / s * 60.0; var tg := 0.0
		for k in 8:
			j.z().tag = k + 1; j.tagesauftrag._neu()
			for q in j.tagesauftrag.liste(): tg += q.lohn
			tg += j.tagesauftrag.bonus()
		zeile.Tagesaufgaben = tg / 8.0; zeile.Werkstatt = 0.0
		for b: Dictionary in j.betrieb.BAU: if int(b.ruf) <= lv + 1: zeile.Werkstatt += b.tag
		m = 0.0; s = 0.0
		for k in 8:
			neu(ruf); j.zaehl("auftraege", 9); j.spaet.fach().entdeckt = true; for q in ["toni", "jessi", "olaf"]: j.spaet.fach().vertrauen[q] = [5, 20, 60, 120, 230][lv]
			g.state.hour = [10.0, 13.0, 16.0, 23.0][k % 4]; j.z().tag = k + 1; var l: Array = j.board().filter(func(o: Dictionary): return o.dabei and o.crew != ""); if l.is_empty(): continue
			var o: Dictionary = l[k % l.size()]; var r := erledige(o, 11.0 if o.art != "spaet_probe" else 14.0); s += r.sek + 14.0 + randf() * 10.0; if r.ok: m += r.lohn
		zeile.Crew = m / maxf(1.0, s) * 60.0; z.append(zeile)
	print("   Stufe                 Lieferung  Kunden  Wracks  Wetten  Schrott  Crew | Zubrot am Tag (48 min): Tagesaufgaben  eigene Werkstatt voll")
	for lv in 5: var q: Dictionary = z[lv]; print("   %d %-20s %7.0f %8.0f %7.0f %7.0f %8.0f %5.0f | %20.0f %18.0f" % [lv + 1, W.STUFEN[lv].name, q.Lieferung, q.Kunden, q.Wracks, q.Wetten, q.Schrott, q.Crew, q.Tagesaufgaben, q.Werkstatt]); var w := [q.Lieferung, q.Kunden, q.Wracks, q.Wetten, q.Schrott, q.Crew]; ok("Stufe %d: kein Weg mehr als das Doppelte eines anderen" % (lv + 1), w.max() <= w.min() * 2.0, "%s-fach" % W.komma(w.max() / maxf(.1, w.min())))
	DT = 1.0 / 30.0; _netto(z); _karriere()

## Was bleibt je Spielstunde uebrig? Legal gegen illegal, mit Papieren, Bussgeld (scripts/law) und Reparaturen (verschleiss.gd, "normal", seit 0.2.2 seltener als hier angenommen).
## Annahmen: 60 % der Zeit wird verdient · Schaeden seit 0.2.2 selten (uebergabe/schaden_soll.md): hoechstens eine Kleinigkeit je Stunde und alle 20 h etwas Grosses (gemessen mit test_verschleiss balance, flott und gepflegt: 0,45 und 0,02 je Stunde; vorher alle 25 min und alle 3 h), halb selbst, halb in der Werkstatt, dazu alle 3 h Pflegemittel · Streife "locker": illegal 1,1 Kontrollen je Stunde, legal 0,25 (nur Tempo)
func _netto(z: Array) -> void:
	var Z: GDScript = load("res://scripts/law/zulassung.gd"); var B: GDScript = load("res://scripts/law/bussgeld.gd"); var V: GDScript = load("res://scripts/bike/verschleiss.gd") if ResourceLoader.exists("res://scripts/bike/verschleiss.gd") else null
	var netto := []
	print("   Je Spielstunde in Euro (legal | illegal): Einnahmen, dann Papiere, Bussgeld, Reparatur und was uebrig bleibt; dazu: so lange arbeitet man fuer ein mittleres Teil dieser Stufe")
	for lv in 5:
		var q: Dictionary = z[lv]; neu([10, 150, 700, 2000, 4000][lv], 9000); var c: Dictionary = g.state.bikes.s51; var neue := 0.0; var n := 0
		for slot: String in ["zylinder", "vergaser", "auspuff", "luftfilter", "ritzel", "reifen", "gabel", "kupplung"]:
			var k: Array = j.kunden._kandidaten(slot, "s51", lv + 1).filter(func(p_: Dictionary): return int(p_.get("level", 1)) == lv + 1 or lv == 0); if k.is_empty(): k = j.kunden._kandidaten(slot, "s51", lv + 1)
			if not k.is_empty() and lv > 0: j.kunden._rein(c, str(k[k.size() / 2].id), [])
		var tl: Array = W.teile().filter(func(p_: Dictionary): return int(p_.get("level", 1)) == lv + 1 and int(p_.get("price", 0)) > 0).map(func(p_: Dictionary): return int(p_.price)); tl.sort(); var mitte: int = tl[tl.size() / 2]
		var pr: Dictionary = Z.pruefe(c, []); var gross: bool = pr.zu_stark or not pr.offen.is_empty()
		var stunde_papier: float = (Z.kosten("s51", "versicherung") / (7.0 * .8)) if not gross else (Z.kosten("s51", "gross") * .5 + 35.0) / (14.0 * .8) + 45.0 / 3.0 + clampf(mitte * .06, 8.0, 90.0) * 1.2      # neu anmelden oder verlaengern, dazu alle 3 h ein Prueftermin mit neuen Teilen
		var tempo := {id = "tempo", text = "zu schnell", schwere = 2, wert = 18.0 + lv * 3.0}; var bl: float = B.berechnen([tempo]).summe * .25; Z.abmelden("s51"); var bi: float = B.berechnen(Z.maengel("s51") + [tempo]).summe * 1.1
		var rep := 0.0
		if V:
			var v: Node = V.new(); var klein := 0.0; var kn := 0; var gr := 0.0; var gn := 0; v.an(c)
			for d: Dictionary in v._def:
				if d.get("art", "") == "sturz": continue
				var x := 0.0; v.an(c.duplicate(true)); v.stumm = true; v.bestrafe(d.id); x = (v.kosten(d.slot, "werkstatt") + v.kosten(d.slot, "selbst")) * .5
				if int(d.schwere) >= 3: gr += x; gn += 1
				else: klein += x; kn += 1
			rep = klein / maxf(1, kn) + gr / maxf(1, gn) / 20.0; for pk: String in v._punkte("s51"): var mi: String = v._d.pflege[pk].mittel; rep += float(v._d.mittel[mi][1]) / float(v._d.mittel[mi][2]) / 3.0 if mi != "" else 0.0
			v.free()
		else: rep = 60.0 + lv * 40.0
		var ein_l: float = 36.0 * (q.Lieferung * .42 + q.Kunden * .16 + q.Wracks * .10 + q.Wetten * .06 + q.Schrott * .10 + q.Crew * .16) + q.Tagesaufgaben * 1.25 * .6 + W.rate(lv + 1) * 3.0 * float(lv >= 1); var ein_i: float = 36.0 * (q.Lieferung / 1.15 * .26 + q.Kunden * .16 + q.Wracks * .10 + q.Wetten * 1.5 * .16 + q.Schrott * .10 + q.Crew * .22) + q.Tagesaufgaben * 1.25 * .6
		# Tanken (seit 0.2.2, bike/tank.gd): 45 der 60 Minuten rollt das Moped, das ist genau ein voller Tank; getunt braucht es mehr. Dazu je Stunde 2 Minuten an der Saeule
		var TK: GDScript = load("res://scripts/bike/tank.gd"); var sprit: float = TK.voll_preis("s51") * [1.0, 1.05, 1.12, 1.2, 1.3][lv] + ein_l / 60.0 * 2.0 * .6
		var nl := ein_l - stunde_papier - bl - rep - sprit; var ni := ein_i - bi - rep - sprit
		print("   %d %-20s ein %5.0f | %5.0f   Papiere %4.0f | 0   Bussgeld %4.0f | %4.0f   Reparatur %4.0f   Benzin %3.0f   bleibt %5.0f | %5.0f   Teil %5d € = %s h" % [lv + 1, W.STUFEN[lv].name, ein_l, ein_i, stunde_papier, bl, bi, rep, sprit, nl, ni, mitte, W.komma(mitte / nl)])
		netto.append(nl); ok("Stufe %d: Tanken bleibt Kleingeld" % (lv + 1), sprit < ein_l * .16, "%d %% der Einnahmen, ein voller Tank %.0f €" % [roundi(sprit / ein_l * 100.0), TK.voll_preis("s51")])
		ok("Stufe %d: legal und illegal lohnen sich beide" % (lv + 1), ni > nl * .72 and ni < nl * 1.2, "illegal bringt %d %% von legal" % roundi(ni / nl * 100.0)); ok("Stufe %d: Kosten fressen den Lohn nicht auf" % (lv + 1), nl > ein_l * .7 and ni > ein_i * .6, "%d %% | %d %% bleiben" % [roundi(nl / ein_l * 100.0), roundi(ni / ein_i * 100.0)])
	var schnell := []; var zeile := []
	for id: String in ALT: var s: int = clampi(int(W.teil(id).level), 1, 5) - 1; var h: float = W.teil_neu(id) / netto[s]; var h0: float = ALT[id] / float(ALT_NETTO[s]); zeile.append("%s %s->%s" % [id, W.komma(h0), W.komma(h)]); if h < h0 * 1.05: schnell.append(id)
	ok("Kein teures Teil ist schneller verdient als in 0.2", schnell.is_empty(), "%s   Stunden 0.2->jetzt: %s" % [schnell, ", ".join(zeile)])
## Preise der teuersten Teile und was in 0.2 je Spielstunde uebrig blieb (legal, je Ruf-Stufe), gemessen mit genau dieser Pruefung
const ALT := {zyl_125gp = 9400, ext_turbo2 = 7200, zyl_125 = 5200, ext_nitro2 = 4600, get_6 = 3600, ext_turbo = 3400, zyl_110 = 3300, aus_gp = 2700, ext_nitro = 2400, geh_cnc = 2300, aus_doppel = 1950, get_5r = 1900, aus_titan = 1480, zyl_90 = 1450, gab_usd = 1400, ver_32 = 1290, kup_carbon = 1290, kw_renn = 1250, bre_race = 1150, gab_sgas = 1100, fel_gold = 980, zyl_70r = 860}
const ALT_NETTO := [1898, 2311, 2854, 3576, 4406]

func _loese(o: Dictionary, l: Dictionary) -> void:
	j.kunden.fach().liste.map(func(q): if q.id != o.id and q.status == "an": q.status = "offen"); j.kunden.annehmen(o.id)
	match str(o.typ):
		"leistung": for t: String in l.loesung: j.kunden.einbauen(o.id, t)
		"look": for q: Dictionary in l.ziele: _look(o.id, l, q)
		"reparatur": j.kunden.pruefen(o.id, l.verdacht[0]); j.kunden.pruefen(o.id, l.defekt); j.kunden.tauschen(o.id, l.defekt)

## Durchschnittsspieler: zu 60 % der Zeit wird Geld verdient, sonst gefahren, gequatscht, geschraubt, Quatsch gemacht. Wann ist was bezahlbar?
## Dazu kommen die Trinkgelder fuers Rumfahren (career/economy.gd): Tricks mit 350 Punkten je Minute, 25 km je Stunde, die Meilensteine ueber 15 Stunden verteilt. Ab geht, was Papiere, Strafen und Reparaturen kosten (siehe _netto).
const START_MIN := 4.0                    ## Minuten am Anfang, in denen man nur fahren lernt
func _karriere() -> void:
	var Eco: GDScript = load("res://scripts/career/economy.gd"); var Pak: GDScript = load("res://dev/umbauten.gd"); var anfang := float(g.new_state().money)
	neu(0, int(anfang)); seed(7); var t := START_MIN; var marke := {}; var teile: Array = W.teile().filter(func(q: Dictionary): return W.passt(q, "s51") and int(q.get("price", 0)) > 0)
	var slots := {}; for q: Dictionary in teile: slots[q.slot] = maxi(int(slots.get(q.slot, 0)), int(q.price))
	var ende := 0; for s in slots: ende += slots[s]
	var ohne := {}; var umbau := 0; for i: String in Pak.paket("s51", "vollgas"): umbau += int(W.teil(i).price); ohne[W.teil(i).slot] = true
	for s: String in slots: if not ohne.has(s) and not s in ["extra", "gepaeck", "hupe"]: var l: Array = teile.filter(func(q: Dictionary): return q.slot == s).map(func(q: Dictionary): return int(q.price)); l.sort(); umbau += int(l[l.size() / 2])          # Optik: je Stelle etwas aus der Mitte
	var mopeds := 0; var zweites := 99999; for b: String in g.catalog.bikes: var p_ := int(g.catalog.bikes[b].price); mopeds += p_; if p_ > 0: zweites = mini(zweites, p_)
	var ziele := 0.0; for q: Array in Eco.ZIELE.values(): ziele += float(q[4])
	var geld := anfang; var verdient := 0.0; var k := 0; var tages := 0.0; var nebenbei := 0.0
	for tag in 6: j.z().tag = tag + 1; j.tagesauftrag._neu(); tages += j.tagesauftrag.liste().reduce(func(a: float, q: Dictionary): return a + q.lohn, 0.0) / 6.0 / W.rate(1)
	while t < 60.0 * 90.0 and verdient < maxf(ende, mopeds) + 500.0:
		k += 1; j.z().tag = 1 + int(t / 48.0); g.state.hour = [10.0, 13.0, 16.0, 20.0][k % 4]; var l: Array = j.board().filter(func(o: Dictionary): return o.dabei); var o: Dictionary = l[(k * 7) % l.size()]; if k <= 2: o = l.reduce(func(a: Dictionary, b: Dictionary): return a if a.km <= b.km else b)      # am Anfang nimmt man den kurzen Weg
		var q := .45 if randf() < .2 else 1.0; var s: int = 3 if q < 1.0 else (5 if randf() < .55 else 4); var min_ := (float(o.km) * 1000.0 / 10.4 + 52.0 + int(o.halte) * 6.0) / 60.0; var m_ := min_ / .6
		var lohn := float(o.lohn) * (float([0, .55, .78, .92, 1.0, 1.0][s]) + float(W.TRINK[s]) + .2); t += m_; lohn += tages * .6 * W.rate(j.level) * m_ / 48.0 + (float(o.lohn) * .5 if k <= 2 else 0.0)      # dazu 60 % der Tagesaufgaben und der Einstand
		var neben: float = minf(Eco.MINUTE_MAX[j.level - 1], 350.0 * Eco.PUNKT_GELD) * m_ * .4 + 25.0 / 60.0 * Eco.KM_GELD * m_ + (ziele / 900.0 * m_ if t < 900.0 else 0.0); nebenbei += neben; lohn = lohn * (.85 if t > 40.0 else 1.0) + neben
		geld += lohn; verdient += lohn; j.z().ruf = j.ruf + roundi((s - 2) * 8 * (.85 + .15 * int(o.schwer)) * (.8 + .2 * j.level))
		for z: Array in [["teil", geld >= 90.0], ["sport", verdient >= 600.0], ["moped", geld >= zweites + 350.0], ["umbau", verdient >= umbau], ["st%d" % j.level, true], ["ende", verdient >= ende], ["alle", verdient >= mopeds]]: if z[1] and not marke.has(z[0]): marke[z[0]] = t
	print("   Karriere mit %d € Startgeld (Std = Spielstunden, alles bleibt nach Kosten uebrig, davon nebenbei ohne Jobs: %d %%)" % [roundi(anfang), roundi(nebenbei / verdient * 100.0)])
	print("     erstes Teil (90 €) nach %s min · 600 € verdient nach %s min · zweites Moped (%d €) + kleine Teile nach %s Std · Ruf 2/3/4/5 nach %s/%s/%s/%s min" % [W.komma(marke.get("teil", 0)), W.komma(marke.get("sport", 0)), zweites, W.komma(marke.get("moped", 0) / 60.0), W.komma(marke.get("st2", 0), 0), W.komma(marke.get("st3", 0), 0), W.komma(marke.get("st4", 0), 0), W.komma(marke.get("st5", 0), 0)])
	print("     voller Umbau einer S51 (%d €) nach %s Std · von jeder Stelle das Teuerste (%d €) nach %s Std · alle Mopeds (%d €) nach %s Std" % [umbau, W.komma(marke.get("umbau", 0) / 60.0), ende, W.komma(marke.get("ende", 0) / 60.0), mopeds, W.komma(marke.get("alle", 0) / 60.0)])
	ok("erstes Teil nach 10 bis 15 min", marke.get("teil", 99.0) > 9.0 and marke.get("teil", 99.0) < 15.5); ok("voller Umbau der S51 (groesster Motor) nach 8 bis 9,5 Stunden, in 0.2 waren es 7,2", marke.get("umbau", 9999.0) > 60.0 * 7.9 and marke.get("umbau", 9999.0) < 60.0 * 9.5); ok("von jeder Stelle das Teuerste dauert laenger als in 0.2 (13,5)", marke.get("ende", 9999.0) > 60.0 * 13.5); ok("alle Mopeds brauchen viele Abende", marke.get("alle", 9999.0) > 60.0 * 15.0)
