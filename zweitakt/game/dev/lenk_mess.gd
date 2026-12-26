extends SceneTree
## Messstand Lenkung: echte Strassen (Boden, Haeuser, Schilder), echte Kamera, drei Fahrer mit Tasten. Ohne Bild.
##   godot --headless --fixed-fps 60 --path . --script res://dev/lenk_mess.gd -- --strecke=wohnen,altstadt --fahrer=ruhig,hektisch,anfaenger --moped=s51 [--art=normal] [--set=N:3.8,ROLL:45;N:4.2 (mehrere Saetze mit ;)] [--csv=ordner] [--rausch=0.3] [--wetter=regen]
const Orte := {
	haupt = [Vector2(17, 1088), Vector2(-160, 345)], kreisel = [Vector2(-293, 330), Vector2(14, 975)], altstadt = [Vector2(-77, 870), Vector2(-258, 495)], wohnen = [Vector2(413, 604), Vector2(14, 975)], wohnen2 = [Vector2(14, 975), Vector2(413, 604)]}
class Mensch extends "res://dev/fahrer_tastatur.gd":
	var reak := .20; var auf := .11; var zu := .015; var kurz := .13; var pause := .14; var rausch := .30; var blick := .95; var vorschau := .45; var brems := 2.6
	var _h := 0; var _hs := 9.0; var druecke := 0; var _p: Array = []; var _sch := .11; var rng := RandomNumberGenerator.new(); var _g := 0.0; var _b := 0.0
	func bereit() -> void:
		rng.seed = 7; _sch = auf; vmax[-1] = 0.0
		for i in range(p.size() - 2, -1, -1): vmax[i] = minf(clampf(sqrt(kurvenlust * 4.0 / maxf(absf((p[i] - p[maxi(i - 4, 0)]).angle_to(p[mini(i + 4, p.size() - 1)] - p[i])), .001)), tempo_min / 3.6, tempo / 3.6), sqrt(vmax[i + 1] * vmax[i + 1] + 2.0 * brems))
	func tick(dt: float, bike: Object) -> Dictionary:
		var x: Vector3 = bike.global_position; var v: Vector3 = bike.linear_velocity; var bl: Vector3 = -bike.global_transform.basis.z; zeit += dt; _messen(Vector2(x.x, x.z))
		_p.append([Vector2(x.x, x.z), Vector2(v.x, v.z), atan2(bl.x, -bl.z), -bike.angular_velocity.y, k]); if _p.size() > roundi(reak / dt) + 1: _p.pop_front()
		var o: Array = _p[0]; var t: float = o[1].length(); var hier: Vector2 = o[0] + o[1] * reak; var z := p[mini(int(o[4]) + roundi(3.0 + t * (blick + reak * .5)), p.size() - 1)]; var w := z - hier
		var e: float = wrapf(atan2(w.x, -w.y) - o[2] - o[3] * (reak * .6 + rausch), -PI, PI); _hs += dt; var nun := _h
		if _h == 0:
			if absf(e) > _sch and _hs > pause: nun = int(signf(e))
		elif _hs > kurz and e * _h < zu: nun = 0
		if nun != _h: _h = nun; _hs = 0.0; _sch = auf * rng.randf_range(.8, 1.25); if nun != 0: druecke += 1
		var ziel := vmax[mini(int(o[4]) + int(t * (vorschau + reak)), vmax.size() - 1)]
		_g = 1.0 if t < ziel - .3 else 0.0; _b = 1.0 if t > ziel + .7 else 0.0
		return {gas = _g, bremse = _b, lenk = float(_h)}
	func neu_an() -> void: _p.clear(); _h = 0; _hs = 9.0; _letzter = Vector2.INF
const FAHRER := {
	ruhig = {tempo = 44.0, kurvenlust = 4.2},
	hektisch = {tempo = 47.0, kurvenlust = 4.8, reak = .30, auf = .07, zu = -.05, kurz = .15, pause = .04, vorschau = .30},
	anfaenger = {tempo = 45.0, kurvenlust = 4.6, reak = .35, auf = .14, zu = -.02, kurz = .20, pause = .15, vorschau = .02, brems = 3.4, blick = .75}}
var a := {}; var g: Node; var geo: Node; var netz: RefCounted; var welt: Node3D; var b: RigidBody3D; var kam: Node; var meine := {}
func _initialize() -> void: _lauf.call_deferred()
func q(l: PackedFloat32Array, x: float) -> float:
	var s := l.duplicate()
	for i in s.size(): s[i] = absf(s[i])
	s.sort(); return s[int(x * (s.size() - 1))] if s.size() else 0.0
func abl(l: PackedFloat32Array, n := 3) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	for i in range(n, l.size()): o.append((l[i] - l[i - n]) * 60.0 / n)
	return o
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); geo = root.get_node("Geo"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.settings.stufe_auto = false; g.settings.lenkung = str(a.get("art", "normal")); g.settings.assist = float(a.get("assist", ".6")); g.state = g.new_state(); g.state.weather = str(a.get("wetter", "klar"))
	load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	netz = load("res://scripts/life/netz.gd").new(); netz.laden(); if ResourceLoader.exists("res://scripts/bike/strassenblick.gd"): load("res://scripts/bike/strassenblick.gd").quelle = netz
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"]); netz.boden = welt.sys.ground
	print("%-9s %-9s %-6s | Tasten Wechsel /100m | Abst.  max >1.5 >3 | raus Ber Sturz | Roll95 max | Lage95 max | Gierruck95 | Kam95 KamB95 | >20/s | km/h  s" % ["Strecke", "Fahrer", "Moped"])
	for se: String in str(a.get("set", "")).split(";"):
		if se != "": print("-- ", se)
		a.set = se
		for sa: String in str(a.get("saaten", "7")).split(","):
			a.saat = sa
			for m: String in str(a.get("moped", "s51")).split(","): for n: String in str(a.get("strecke", "wohnen,wohnen2,altstadt,kreisel,haupt")).split(","): for w: String in str(a.get("fahrer", "ruhig,hektisch,anfaenger")).split(","): await _fahrt(n, w, m)
	quit()
func _hin(f: Mensch, li: PackedVector3Array, i: int) -> void:
	var s0 := f.p[mini(i, f.p.size() - 8)]; var r := (f.p[mini(i + 4, f.p.size() - 1)] - s0).normalized(); kam.cam.global_position = Vector3(s0.x, li[0].y + 6, s0.y); b.crash.aufstehen(b) if b.st.crashed else null
	b.freeze = true; b.global_position = Vector3(s0.x, li[0].y + 1.0, s0.y); for j in 30: await physics_frame
	b.freeze = false; var hit: Dictionary = geo.ray_ground(root.get_world_3d(), s0.x, s0.y); b.teleport(Vector3(s0.x, (hit.position.y if hit else li[0].y) + .05, s0.y), atan2(-r.x, -r.y)); for j in 25: await physics_frame
	f.neu_an()
func _fahrt(strecke: String, wer: String, moped: String) -> void:
	var li: PackedVector3Array = netz.linie(netz.route(Orte[strecke][0], Orte[strecke][1]), 2.0, 1.0); var f := Mensch.new(); for x in FAHRER[wer]: f.set(x, FAHRER[wer][x])
	if a.has("rausch"): f.rausch = float(a.rausch)
	if a.has("tempo"): f.tempo = float(a.tempo)
	f.linie(li); f.bereit(); f.rng.seed = int(a.get("saat", "7"))
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.stock_config(moped)); b.assist = float(g.settings.assist); b.motor.auto = true; g.player = b
	if b.get("lenk"):
		b.lenk.art = b.lenk.ARTEN[g.settings.lenkung].duplicate()
		for x: String in (str(a.set).split(",") if a.get("set", "") != "" else PackedStringArray()):
			var kv := x.split(":")
			if b.lenk.art.has(kv[0]): b.lenk.art[kv[0]] = float(kv[1])
			else: b.lenk.set(kv[0], float(kv[1]))
		meine = b.lenk.art
	kam = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(kam); kam.follow(b); await _hin(f, li, 0)
	var lage := PackedFloat32Array(); var kopf := PackedFloat32Array(); var kk := PackedFloat32Array(); var raus := 0; var ber := 0; var stz := 0; var u15 := 0; var u3 := 0; var in15 := false; var in3 := false; var wt := 9.0; var steht := 0.0; var csv: FileAccess = null; var schnitt: Array[int] = [0]
	if a.has("csv"): csv = FileAccess.open("%s/%s_%s_%s.csv" % [a.csv, strecke, wer, moped], FileAccess.WRITE); csv.store_line("t,kmh,taste,lage,kopf,kamera,neben,gas,bremse,druck,blick,steer,x,z")
	var a0 := 0.0; var k0 := 0.0; var y0 := 0.0; var dr := PackedFloat32Array()
	while not f.fertig and f.zeit < 260.0:
		b.drive = f.tick(1.0 / 60.0, b); if b.get("lenk"): b.lenk.art = meine
		await physics_frame
		var bl := -b.global_transform.basis.z; var ko := atan2(bl.x, -bl.z); var kb: Vector3 = -kam.cam.global_transform.basis.z; var ka := atan2(kb.x, -kb.z); a0 += wrapf(ko - k0, -PI, PI); k0 = ko; y0 += wrapf(ka - fposmod(y0, TAU), -PI, PI)
		lage.append(rad_to_deg(b.st.lean)); kopf.append(rad_to_deg(a0)); kk.append(rad_to_deg(y0)); var d: float = absf(f.werte[-1])
		if d > 1.5 and not in15: in15 = true; u15 += 1
		elif d < 1.0: in15 = false
		if d > 3.0 and not in3: in3 = true; u3 += 1
		elif d < 1.5: in3 = false
		if b.crash.wand_t < .05 and wt > .5:
			ber += 1; if a.has("laut"): print("   streift bei ", Vector2(b.global_position.x, b.global_position.z).snappedf(.1), " %.0f km/h neben %.1f" % [b._v.length() * 3.6, f.werte[-1]])
		wt = b.crash.wand_t; steht = steht + 1.0 / 60.0 if b._v.length() < .8 else 0.0
		if csv: csv.store_line("%.3f,%.1f,%d,%.2f,%.2f,%.2f,%.2f,%d,%d,%.3f,%.2f,%.2f,%.2f,%.2f" % [f.zeit, b._v.length() * 3.6, f._h, lage[-1], kopf[-1], kk[-1], f.werte[-1], b.drive.gas, b.drive.bremse, b._druck, rad_to_deg(b.lenk.blick) if b.get("lenk") else 0.0, rad_to_deg(b.st.steer), b.global_position.x, b.global_position.z])
		if b.st.crashed or steht > 4.0 or d > 9.0:
			if b.st.crashed: stz += 1; for j in 40: await physics_frame
			raus += 1; if a.has("laut"): print("   raus bei ", Vector2(b.global_position.x, b.global_position.z).round(), " neben %.1f %s" % [d, b.crash.reason if b.st.crashed else ""])
			if raus > 6: break
			await _hin(f, li, f.k + 10); steht = 0.0; wt = 9.0; in15 = false; in3 = false; k0 = atan2((-b.global_transform.basis.z).x, b.global_transform.basis.z.z); schnitt.append(lage.size())
	# Schnitte (Zuruecksetzen) aus den Ableitungen nehmen
	var we := 0; var vor := 0
	for x in lage:
		var s := 1 if x > 4.0 else (-1 if x < -4.0 else 0)
		if s != 0 and s != vor:
			if vor != 0: we += 1
			vor = s
	var ro := PackedFloat32Array(); var gi := PackedFloat32Array(); var gr := PackedFloat32Array(); var kr := PackedFloat32Array(); var kb2 := PackedFloat32Array(); schnitt.append(lage.size())
	for i in schnitt.size() - 1:
		if schnitt[i + 1] - schnitt[i] <= 60: continue
		ro.append_array(abl(lage.slice(schnitt[i] + 30, schnitt[i + 1]))); var x := abl(kopf.slice(schnitt[i] + 30, schnitt[i + 1])); gi.append_array(x); gr.append_array(abl(x)); x = abl(kk.slice(schnitt[i] + 30, schnitt[i + 1])); kr.append_array(x); kb2.append_array(abl(x))
	var viel := 0
	for x in gi: if absf(x) > 20.0: viel += 1
	print("%-9s %-9s %-6s | %5.1f %5.1f | %5.2f %5.2f %3d %3d | %3d %3d %3d | %4.0f %4.0f | %4.0f %4.0f | %4.0f | %4.0f %4.0f | %3.0f%% | %4.1f %4.0f" % [strecke, wer, moped, f.druecke / maxf(f.weg, 1) * 100, we / maxf(f.weg, 1) * 100, f.mittel(), f.groesste, u15, u3, raus, ber, stz, q(ro, .95), q(ro, 1.0), q(lage, .95), q(lage, 1.0), q(gr, .95), q(kr, .95), q(kb2, .95), 100.0 * viel / maxf(gi.size(), 1), f.weg / maxf(f.zeit, 1) * 3.6, f.zeit])
	b.drive = {}; kam.queue_free(); b.queue_free(); g.player = null; await process_frame; await physics_frame
