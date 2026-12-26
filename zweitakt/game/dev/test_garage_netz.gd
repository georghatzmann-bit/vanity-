extends SceneTree
## Pruefstand: MEHRERE LEUTE IN DER WERKSTATT (shop/spaetschicht.gd + shop/spaet_netz.gd) mit 2 bis 4 echten Prozessen ueber ENet auf diesem Rechner.
##   cd game && XDG_DATA_HOME=/tmp/x godot --headless --path . --script res://dev/test_garage_netz.gd -- [--only=rein,umbau,tausch,raus,abbruch,wirtweg,dazu] [--leute=3] [--laut]
## Mit Bild (nur der Gastgeber, ohne Stadt):  tools/run.sh 960x540 --script res://dev/test_garage_netz.gd -- --only=rein,umbau --aus=/ordner/
## Dieser Prozess ist der Gastgeber und fuehrt Regie. Die Mitspieler starten von selbst, bekommen ihre Aufgaben ueber befehl_<nr>.json und schreiben fuenfmal je Sekunde nach stand_<nr>.json, was sie sehen.
## Jeder Prozess hat die echte Werkstatt, ein echtes Moped mit Physik und die echten Moped-Modelle der anderen (Mitfahrer.auch_ohne_bild), nur keine Stadt.
const Code := preload("res://scripts/net/code.gd")
const DIR := "res://assets/models/wahrzeichen/"
var PORT := int(OS.get_environment("ZT_PORT")) if OS.has_environment("ZT_PORT") else 24871          ## ZT_PORT=24900: zwei Prüfstände zugleich, ohne dass einer beim anderen mitspielt
class Welt extends Node3D: var sys := {}
## Oberflaeche fuer heimreise.gd: blendet nicht ab, macht es gleich
class Hud extends Node: 
	var _stufe := 0; var auftrag := {}
	func setze_ziel(_o: Vector2, _n := "") -> void: pass
class Attrappe extends Node:
	var hud := Hud.new()
	func abblende(tu: Callable) -> void: tu.call()
	func schliesse_alle() -> void: pass
class Cop extends Node:
	var sieht := false; var rufe := []
	func give_up(g := false) -> void: rufe.append(g)
var S: GDScript; var args := {}; var g: Node; var ev: Node; var n: Node; var w: Welt; var b: RigidBody3D; var s: Node3D; var kam: Camera3D; var ordner := ""; var nr := 0; var checks := 0; var fails := 0; var kinder := {}
var _bn := 0; var _befehl := {}; var _schr := 0.0; var _tut := ""; var _attrappe := Attrappe.new(); var _raum: Node3D; var _ui: Control; var _seq := 0
## Schlimmstes seit dem letzten "merke": Ueberlappung mit einem sichtbaren Mitspieler, Stoss gegen das eigene Moped, Kamera in einem fremden Moped
var mess := {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var kv := a.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("aus"): RenderingServer.render_loop_enabled = false          # nur fuer die Bilder selbst zeichnen, sonst kommt der Gastgeber nicht hinterher
	nr = int(args.get("nr", "0")); ordner = args.get("ordner", OS.get_user_data_dir() + "/garagetest"); DirAccess.make_dir_recursive_absolute(ordner); Engine.max_fps = 40
	S = load("res://scripts/shop/spaetschicht.gd"); g = root.get_node("Game"); ev = root.get_node("Events"); g.settings = g.default_settings(); g.state = g.new_state(); g.state.money = 9000; g.in_menu = false; g.fluechtig = true; g.settings.name = ["Wirt", "Anna", "Ben", "Cem"][nr]; load("res://scripts/core/input_setup.gd").setup()
	if nr == 2: g.state.bikes.schwalbe = g.stock_config("schwalbe"); g.state.owned.schwalbe = {}; g.state.current = "schwalbe"
	w = Welt.new(); root.add_child(w); g.world = w; _box(Vector3(160, 2, 160), Vector3(517.84, 54.10, -1228.15)); _schuppen()
	for k: String in ["ground", "buildings", "nature", "props"]: var q := Node3D.new(); w.add_child(q); w.sys[k] = q
	w.sys.landmarks = null; var life := Node3D.new(); w.add_child(life); w.sys.life = life; var c := Cop.new(); c.name = "Polizei"; life.add_child(c)
	kam = Camera3D.new(); w.add_child(kam); kam.make_current(); g.camera = kam; kam.global_position = Vector3(530, 60, -1200); await physics_frame
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); g.player = b; b.setup(g.config()); b.teleport(Vector3(530 + nr * 4, 55.1, -1195), 0.0); s = S.new(); w.add_child(s); w.sys.spaetschicht = s; await s.build(w)
	var M: GDScript = load("res://scripts/net/mitfahrer.gd"); if "auch_ohne_bild" in M: M.auch_ohne_bild = true
	n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.treff_an = false; n.lan_an = false; n.jung_s = 2.0; n.wieder_s = 8.0; root.add_child(n)
	if ResourceLoader.exists("res://scripts/jobs/spaet.gd"): var sp: Node = load("res://scripts/jobs/spaet.gd").new(); root.add_child(sp)
	_attrappe.hud.add_to_group("hud"); root.add_child(_attrappe); _attrappe.add_child(_attrappe.hud); var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); g.state.werkstatt_entdeckt = true; g.state.spaetschicht = {entdeckt = true}
	merke(); physics_frame.connect(_messen); var bl := Blick.new(); bl.f = _messen; bl.process_priority = 1 << 20; bl.process_mode = Node.PROCESS_MODE_ALWAYS; root.add_child(bl)
	if nr > 0: await _gast(); quit(0); return
	for f in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + f)
	ok("Runde ist auf", await n.host(PORT)); for k in range(1, clampi(int(args.get("leute", "3")), 2, 4)): kind(k)
	ok("alle dabei", await bis(func() -> bool: return n.players.size() == kinder.size() + 1 and alle().all(func(k: int) -> bool: return stand(k).get("online") == true), 90.0), str(n.players.size())); await warte(2.5)
	for t: String in (Array(str(args.only).split(",")) if args.has("only") else ["rein", "umbau", "tausch", "raus", "stau", "abbruch", "dazu", "wirtweg"]): var z := Time.get_ticks_msec(); print("\n== ", t); await call("t_" + t); print("   (%.1f s)" % ((Time.get_ticks_msec() - z) * .001))
	for k in kinder.values(): sag(k, "ende")
	await warte(1.0); n.leave(); await warte(.5); for p: int in kinder: if OS.is_process_running(p): OS.kill(p)
	print("\n%d Prüfungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func knips(name: String) -> void:
	if not args.has("aus") or DisplayServer.get_name() == "headless": return
	RenderingServer.render_loop_enabled = true
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(str(args.aus) + name + ".png"); print("   Bild ", name); RenderingServer.render_loop_enabled = false
func ok(name: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	print("   %s %s  %s" % ["OK    " if gut else "FEHLER", name, info])
func _box(gr: Vector3, p: Vector3) -> void: var q := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = gr; c.shape = x; q.add_child(c); q.position = p; q.collision_layer = 1; q.set_meta("surface", "asphalt"); w.add_child(q)
func _schuppen() -> void:
	var D: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "3614.daten.txt")); var F := FileAccess.get_file_as_bytes(DIR + "3614.kol.txt").to_float32_array(); var i := 0
	for k in D.kol:
		var P := PackedVector3Array()
		for v in int(k[1]): P.append(Vector3(F[i], F[i + 1], F[i + 2])); i += 3
		var h := ConcavePolygonShape3D.new(); h.set_faces(P); var q := StaticBody3D.new(); var c := CollisionShape3D.new(); c.shape = h; q.add_child(c); q.collision_layer = 2 if k[0] == "kol" else 1; q.position = Vector3(D.o[0], D.o[1], D.o[2]); w.add_child(q)
func warte(sek: float) -> void: await bis(func() -> bool: return false, sek, 1.0)
func bis(f: Callable, sek: float, lahm := 1.0 if DisplayServer.get_name() == "headless" else 4.0) -> bool:
	var e := Time.get_ticks_msec() + int(sek * lahm * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame; _takt()
		if f.call(): return true
	return false
# ------------------------------------------------------------------ was jeder tut und sieht
func _gast() -> void:
	await n.join(Code.mache("127.0.0.1", int(args.get("tor", str(PORT))))); await warte(.6); b.teleport(Vector3(530 + nr * 4, 55.1, -1195), 0.0)          # net.gd stellt ihn neben den Gastgeber auf den echten Boden, der liegt hier 2 m unter der flachen Bühne
	var e := Time.get_ticks_msec() + 400000
	while Time.get_ticks_msec() < e and _tut != "ende": await process_frame; _takt()
func _takt() -> void:
	_schr -= 1.0 / 40.0; if _schr <= 0.0: _schr = .2; _schreibe("stand_%d" % nr, bericht())
	if nr > 0 and _tut == "" and FileAccess.file_exists(ordner + "/befehl_%d.json" % nr):
		var d := _lies("befehl_%d" % nr); if int(d.get("n", 0)) > _bn: _bn = int(d.n); _befehl = d; tu(d)
func tu(d: Dictionary) -> void:
	_tut = str(d.was)
	match _tut:
		"rein": await rein(float(d.get("z", 4.4)))
		"raus": s.hupen(); s.hupen()
		"hupe": for i in 2: b.drive = {gas = 0.0, hupe = true}; await warte(.14); b.drive = {gas = 0.0}; await warte(.25)
		"teil": g.state.bikes[g.state.current].parts[str(d.slot)] = str(d.id); ev.bike_config_changed.emit()
		"moped": g.state.bikes[str(d.id)] = g.stock_config(str(d.id)); g.state.owned[str(d.id)] = {}; g.state.current = str(d.id); ev.bike_config_changed.emit()
		"werkstatt": werkstatt(true)
		"werkstatt_zu": werkstatt(false)
		"merke": merke()
		"reise": var h := load("res://scripts/shop/heimreise.gd"); mess.grund = h.grund(); mess.preis = h.preis(); var vorher := int(g.state.money); mess.ging = h.los(_attrappe); mess.zahlt = vorher - int(g.state.money)
		"stirb": OS.kill(OS.get_process_id())
		"frier": OS.delay_msec(int(float(d.sek) * 1000.0))
		"geh": n.leave()
		"stell": b.teleport(Vector3(d.x, 55.1, d.z), 0.0); b.drive = {gas = 0.0}
		"ende": return
	_tut = ""
func werkstatt(an: bool) -> void:
	if an and _raum == null: _ui = Control.new(); root.add_child(_ui); _raum = load("res://scripts/ui/raum3d.gd").new(); _raum.auf(_ui, "spaet"); _raum.moped(g.state.current, g.config())
	elif not an and _raum: _raum.zu(); _raum = null; _ui.queue_free(); _ui = null
func rein(z := 4.4) -> bool:
	var x: Transform3D = s._welt(Vector3(0, 0, z)); b.drive = {gas = 0.0}; b.teleport(Vector3(x.origin.x, 55.1, x.origin.z), s._gier(s.rahmen.basis)); await warte(.6); if z > 9.0: b.drive = {gas = .3}; await bis(func() -> bool: return s._lok(b.global_position).z < 8.4, 8.0); b.drive = {gas = 0.0, bremse = .5}; await warte(.8)
	if args.has("aus"): s.hupen(); s.hupen()
	else: for i in 2: b.drive = {gas = 0.0, hupe = true}; await warte(.14); b.drive = {gas = 0.0}; await warte(.25)
	await bis(func() -> bool: return s._tore.obena.offen > .9, 5.0); b.drive = {gas = .35}; var da := await bis(func() -> bool: return s._haelt, 12.0); b.drive = {gas = 0.0}; return da
func merke() -> void: mess = {nah = 99.0, wen = 0, wo = "", schub = 0.0, kam = 99.0, klemmt = 0, buehne = 99.0, bilder = 0, stoss = 0, lage = b.global_position if b else Vector3.ZERO}
func _b_fest() -> bool: return b.collision_layer != 0
## Misst nach allen anderen, also genau das, was gleich gezeichnet wird
class Blick extends Node:
	var f: Callable
	func _process(_dt: float) -> void: f.call(false)
func _messen(physik := true) -> void:
	if n == null or s == null or mess.is_empty(): return
	var v: float = b.linear_velocity.length(); if not s._haelt and not b.freeze and b.drive.get("gas", 0.0) == 0.0 and v > mess.schub and b.global_position.y > 54.0: mess.schub = v
	var c := root.get_camera_3d()
	for i: int in n.players:
		var k: Variant = n.players[i].knoten; if not is_instance_valid(k) or not is_instance_valid(k.n) or not k.visible: continue
		var o: Vector3 = (k.n as Node3D).global_position; var e := o.distance_to(b.global_position)
		if physik:          # im Physiktakt zaehlt nur, was anstossen kann. Ein eben versetzter Koerper meldet dort noch einen Takt lang die alte Stelle, gezeichnet wird er dort nie
			if e < .9 and k.n.collision_layer != 0 and _b_fest(): mess.stoss += 1
			continue
		if e < .9: mess.bilder += 1
		if e < mess.nah and b.is_visible_in_tree(): mess.nah = e; mess.wen = i; mess.wo = "%s, %s halle %d gemeldet %s fehlt %s Paket %.1f s" % [S.Z.find_key(s.zustand), n.players[i].name, k.halle, s.netz.stand.has(i), n.players[i].fehlt, k.alter]
		if c: mess.kam = minf(mess.kam, c.global_position.distance_to(o + Vector3.UP * .7))
		if _raum and _raum.visual: mess.buehne = minf(mess.buehne, o.distance_to((_raum.visual as Node3D).global_position))
func bericht() -> Dictionary:
	var l := {}
	for i: int in n.players:
		var k: Variant = n.players[i].knoten; if not is_instance_valid(k): continue
		var o: Vector3 = k.n.global_position if is_instance_valid(k.n) else k.ort(); var q: Vector3 = s._lok(o); l[str(i)] = {name = n.players[i].name, da = is_instance_valid(k.n), sicht = k.visible, x = q.x, y = o.y, z = q.z, kol = k.n.collision_layer if is_instance_valid(k.n) else -1, bike = n.players[i].cfg.bike, teile = n.players[i].cfg.parts, gebaut = str(k.n.cfg.get("bike", "")) if is_instance_valid(k.n) else "", fehlt = n.players[i].fehlt, schild = k._schild.visible, alter = snappedf(k.alter, .01), v = k.st.velocity.length(), rest = k.w._rest.length(), halle = k.halle, geist = k._geist}
	var c := root.get_camera_3d(); var m := mess.duplicate(); m.erase("lage"); return {geld = int(g.state.money), online = n.online, ich = n.ich, wirt = n.wirt, gastgeber = n.gastgeber, n = n.players.size(), z = S.Z.find_key(s.zustand), haelt = s._haelt, y = b.global_position.y, lz = s._lok(b.global_position).z, lx = s._lok(b.global_position).x, frost = b.freeze, sturz = b.st.crashed, tor = s._tore.obena.offen, toru = s._tore.untenb.offen, kam_werk = c == s._kam, kam_ok = c != null, pause = paused, welt = w.sys.ground.visible, raum = s._raum != null and s._raum.visible, leute = l, mess = m, t = Time.get_ticks_msec()}
func _schreibe(name: String, d: Dictionary) -> void: var p := ordner + "/" + name; var f := FileAccess.open(p + ".neu", FileAccess.WRITE); if f: f.store_string(JSON.stringify(d)); f.close(); DirAccess.rename_absolute(p + ".neu", p + ".json")
func _lies(name: String) -> Dictionary: var p := ordner + "/" + name + ".json"; var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null; return x if x is Dictionary else {}
# ------------------------------------------------------------------ Regie
func kind(k: int) -> void:
	for q: String in ["befehl_%d.json", "stand_%d.json"]: if FileAccess.file_exists(ordner + "/" + q % k): DirAccess.remove_absolute(ordner + "/" + q % k)          # sonst fuehrt der Neue den letzten Befehl des Alten aus
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", ordner + "/prozess_%d.log" % k, "--script", "res://dev/test_garage_netz.gd", "--", "--nr=%d" % k, "--ordner=" + ordner]); kinder[pid] = k
func alle() -> Array: return kinder.values()
func stand(k: int) -> Dictionary: return bericht() if k == 0 else _lies("stand_%d" % k)
func sag(k: int, was: String, d := {}) -> void:
	d = d.duplicate(); d.was = was; _seq += 1; d.n = _seq
	if k == 0: tu(d)
	else: _schreibe("befehl_%d" % k, d)
func wer(liste: Array, f: Callable) -> bool: return liste.all(func(k: int) -> bool: return f.call(stand(k)))
## Name -> Nummer in der Runde (Beitritt geht im Kreuzfeuer, darum nicht fest)
func num(k: int) -> String: return str(int(stand(k).get("ich", 0)))
func zeig(l: Array) -> void:
	for k: int in l:
		var d := stand(k); if d.is_empty(): print("   [%d] weg" % k); continue
		var t := "   [%d %s] %s y %.1f lok %.1f/%.1f Tor %.2f/%.2f Raum %s | naechster %.2f m (%s) Schub %.1f Kamera %.2f Buehne %.2f |" % [k, ["Wirt", "Anna", "Ben", "Cem"][k], d.z, d.y, d.lx, d.lz, d.tor, d.toru, d.raum, d.mess.nah, d.mess.wo, d.mess.schub, d.mess.kam, d.mess.buehne]
		for i: String in d.leute: var q: Dictionary = d.leute[i]; t += " %s %s(%.1f %.1f %.1f k%d%s)" % [q.name, "" if q.sicht else "unsichtbar ", q.x, q.y, q.z, q.kol, "" if q.kol == 8 or q.halle == 2 else " Paket vor %.2f s, %.1f m/s, daneben %.1f, halle %d%s" % [q.alter, q.v, q.rest, q.halle, " geist" if q.geist else ""]]
		print(t)
func t_rein() -> void:
	var l := [0] + alle(); for k: int in l: sag(k, "merke")
	# alle stehen Schlange, der naechste hupt, sobald der vorige im Schuppen ist
	var oben := l.filter(func(k: int) -> bool: return stand(k).get("z", "ZU") != "DRIN"); for k: int in oben: if k > 0: sag(k, "stell", {x = 517.84 + 9.0 + k * 3.0, z = -1205.0})
	await warte(1.5); for k: int in l: sag(k, "merke")
	await warte(.4)
	for k: int in oben:          # wer schon unten ist, bleibt da
		sag(k, "rein"); var da := await bis(func() -> bool: return stand(k).haelt, 22.0); ok("%d kommt in den Schuppen" % k, da, stand(k).z); if not da: zeig(l)
		await bis(func() -> bool: return stand(k).z in ["RUNTER", "RAUS_U", "DRIN"], 8.0)
	ok("alle unten", await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return d.z == "DRIN"), 40.0)); await warte(3.0); zeig(l); await knips("rein")
	for k: int in l:
		var d := stand(k); ok("%d: niemand steckt in meinem Moped" % k, d.mess.nah > .9 and int(d.mess.stoss) == 0, "%.2f m, %s" % [d.mess.nah, d.mess.wo]); ok("%d: Kamera steckt in keinem Moped" % k, d.mess.kam > .55, "%.2f m" % d.mess.kam); ok("%d: niemand hat mich geschubst" % k, d.mess.schub < 1.5, "%.1f m/s" % d.mess.schub); ok("%d: ich sehe alle anderen" % k, d.leute.size() == l.size() - 1 and d.leute.values().all(func(q: Dictionary) -> bool: return q.sicht and q.da), str(d.leute.values().map(func(q: Dictionary) -> bool: return q.sicht)))
		ok("%d: die anderen stehen auf freien Plätzen" % k, abstand(d) > 1.0, "%.2f m" % abstand(d)); ok("%d: Tore zu" % k, d.tor < .02, "%.2f" % d.tor)
## kleinster Abstand zwischen zwei sichtbaren Mopeds
func abstand(d: Dictionary) -> float:
	var P := [Vector2(d.lx, d.lz)]; for q: Dictionary in d.leute.values(): if q.sicht: P.append(Vector2(q.x, q.z))
	var m := 99.0; for i in P.size(): for j in i: m = minf(m, (P[i] as Vector2).distance_to(P[j]))
	return m
func unten(l: Array) -> void: if not wer(l, func(d: Dictionary) -> bool: return d.z == "DRIN"): await t_rein()
## Schnellreise zur Garage (shop/heimreise.gd): alle gleichzeitig, jeder zahlt 15 €, keiner landet im anderen, danach geht das Tor wie immer auf
func t_reise() -> void:
	var l := [0] + alle(); for k: int in l: if stand(k).z != "ZU": sag(k, "raus")
	await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return d.z == "ZU" and not d.haelt), 60.0); for k: int in l: sag(k, "stell", {x = 517.84 + 40.0 + k * 3.0, z = -1185.0})
	await warte(2.0); for k: int in l: sag(k, "merke")
	await warte(.5); for k: int in l: sag(k, "reise")
	await warte(3.0); zeig(l)
	for i in l.size(): var d := stand(l[i]); ok("%d: steht vor dem Tor" % l[i], d.lz > 3.0 and d.lz < 9.5 and absf(d.lx) < 5.0 and d.y > 54.0, "%.1f / %.1f %s" % [d.lx, d.lz, d.mess.get("grund", "?")]); ok("%d: 15 € bezahlt" % l[i], int(d.mess.get("zahlt", 0)) == 15, str(d.mess.get("zahlt"))); ok("%d: nicht umgefallen, nicht geschubst" % l[i], not d.sturz and d.mess.schub < 2.5, "%.1f m/s" % d.mess.schub); ok("%d: keiner steht im anderen" % l[i], abstand(d) > .7, "%.2f m" % abstand(d))
	sag(1, "hupe"); ok("Hupen macht das Tor auf", await bis(func() -> bool: return stand(1).tor > .9, 12.0)); for k: int in l: sag(k, "stell", {x = 517.84 + 9.0 + k * 3.0, z = -1205.0})
	await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return d.tor < .02), 25.0)
func t_umbau() -> void:
	var l := [0] + alle(); await unten(l); for k: int in l: sag(k, "werkstatt")
	await warte(2.0); for k: int in l: sag(k, "merke")
	await warte(1.0); var teil := ""; for q: Dictionary in g.catalog.parts: if q.slot == "auspuff" and q.level > 0 and (q.get("fits", []) as Array).has("s51"): teil = q.id
	sag(1, "teil", {slot = "auspuff", id = teil}); var i1 := num(1); ok("Umbau kommt bei allen an (%s)" % teil, await bis(func() -> bool: return wer(l.filter(func(k: int) -> bool: return k != 1), func(d: Dictionary) -> bool: return d.leute.has(i1) and d.leute[i1].teile.auspuff == teil), 8.0)); await warte(2.0); zeig(l); await knips("umbau")
	for k: int in l: var d := stand(k); ok("%d: am Moped auf der Bühne steckt kein anderes" % k, d.mess.buehne > 1.3, "%.2f m" % d.mess.buehne); ok("%d: Zeit läuft weiter" % k, not d.pause); ok("%d: kein fremdes Moped vor der Kamera" % k, d.mess.kam > .9, "%.2f m" % d.mess.kam)
	for k: int in l: sag(k, "werkstatt_zu")
	await warte(1.0); for k: int in l: ok("%d: nach der Werkstatt wieder die Kamera im Keller" % k, stand(k).kam_werk and stand(k).z == "DRIN")
func t_tausch() -> void:
	var l := [0] + alle(); await unten(l); for k: int in l: sag(k, "merke")
	sag(1, "moped", {id = "sr50"}); var i1 := num(1); ok("Mopedwechsel unten: alle sehen es", await bis(func() -> bool: return wer(l.filter(func(k: int) -> bool: return k != 1), func(d: Dictionary) -> bool: return d.leute[i1].gebaut == "sr50"), 15.0)); await warte(1.0); zeig(l)
	ok("er steht noch auf der Bühne", stand(1).z == "DRIN" and stand(1).haelt); for k: int in l: ok("%d: keiner steckt im anderen" % k, stand(k).mess.nah > .9 and abstand(stand(k)) > 1.0, "%.2f / %.2f" % [stand(k).mess.nah, abstand(stand(k))])
func t_raus() -> void:
	var l := [0] + alle(); await unten(l); for k: int in l: sag(k, "merke")
	sag(1, "raus"); ok("1 kommt hoch und ist frei", await bis(func() -> bool: var d := stand(1); return not d.haelt and d.z in ["RAUS", "ZU"], 35.0), stand(1).z); var i1 := num(1); await warte(1.0); zeig(l); ok("die anderen merken davon nichts", wer(l.filter(func(k: int) -> bool: return k != 1), func(d: Dictionary) -> bool: return d.z == "DRIN" and d.mess.nah > .9)); ok("unten sieht ihn keiner mehr", wer(l.filter(func(k: int) -> bool: return k != 1), func(d: Dictionary) -> bool: return not d.leute[i1].sicht)); ok("oben sieht er keinen", stand(1).leute.values().all(func(q: Dictionary) -> bool: return not q.sicht))
	# zwei kommen gleichzeitig heraus und stehen an derselben Stelle: kein Stoss
	for k: int in l: if k != 1: sag(k, "raus")
	ok("alle anderen kommen hoch", await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return not d.haelt and d.y > 50.0), 45.0)); await warte(2.0); zeig(l); for k: int in l: var d := stand(k); ok("%d: draußen nicht weggeschleudert" % k, d.mess.schub < 2.0 and not d.sturz, "%.1f m/s" % d.mess.schub); ok("%d: Welt und Kamera wieder da" % k, d.welt and not d.kam_werk)
	for k: int in l: sag(k, "stell", {x = 517.84 + 9.0 + k * 3.0, z = -1205.0})
	ok("Tore gehen zu", await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return d.tor < .02 and d.z == "ZU"), 25.0)); ok("und alle sehen sich wieder", await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return d.leute.values().all(func(q: Dictionary) -> bool: return q.sicht and q.kol == 8)), 8.0)); for i in 4: zeig(l); if fails > 0: await warte(1.5)
func t_abbruch() -> void:
	var l := [0] + alle(); await unten(l); var letzter: int = alle()[-1]; var rest := l.filter(func(k: int) -> bool: return k != letzter); var il := num(letzter); for k: int in l: sag(k, "merke")
	sag(letzter, "stirb"); ok("Absturz unten: die anderen sehen es", await bis(func() -> bool: return wer(rest, func(d: Dictionary) -> bool: return d.leute.has(il) and d.leute[il].fehlt), 12.0)); zeig(rest); ok("sein Moped bleibt stehen, wo es war", wer(rest, func(d: Dictionary) -> bool: return d.leute[il].sicht and d.mess.nah > .9)); ok("und verschwindet dann", await bis(func() -> bool: return wer(rest, func(d: Dictionary) -> bool: return not d.leute.has(il)), 40.0)); for p: int in kinder.keys(): if kinder[p] == letzter: kinder.erase(p)
	ok("die anderen sind noch unten", wer(rest, func(d: Dictionary) -> bool: return d.z == "DRIN" and d.haelt)); kind(letzter); ok("er kommt wieder dazu und landet oben", await bis(func() -> bool: var d := stand(letzter); return d.get("online") == true and int(d.n) == l.size() and d.z == "ZU" and d.y > 50.0, 60.0)); await warte(5.0); zeig(l); ok("er sieht unten niemanden durch den Boden", stand(letzter).leute.values().all(func(q: Dictionary) -> bool: return not q.sicht))
## Unten haengt ein Rechner lange (Laden, Windows): Danach darf niemand fuer einen Moment auf der Buehne eines anderen stehen
func t_stau() -> void:
	var l := [0] + alle(); await unten(l)
	for f: Array in [[0, 6.0], [0, 16.0], [1, 16.0]]:
		var rest := l.filter(func(k: int) -> bool: return k != f[0]); await warte(1.0); for k: int in l: sag(k, "merke")
		await warte(1.0); sag(f[0], "frier", {sek = f[1]}); await warte(f[1] + 1.0 if f[0] > 0 else 1.0); var t := "%s hängt %d s" % [["Wirt", "Anna", "Ben", "Cem"][f[0]], f[1]]
		ok(t + ": danach sehen sich alle wieder", await bis(func() -> bool: return wer(l, func(d: Dictionary) -> bool: return d.online and int(d.n) == l.size() and d.z == "DRIN" and d.leute.values().all(func(q: Dictionary) -> bool: return q.sicht and not q.fehlt)), 40.0)); await warte(4.0); zeig(l)
		for k: int in l: var d := stand(k); ok(t + ": bei %d stand niemand auf der Bühne" % k, d.mess.nah > .9 and int(d.mess.stoss) == 0 and abstand(d) > 1.0, "%.2f m, %d Bilder, %d Stöße (%s)" % [d.mess.nah, d.mess.bilder, d.mess.stoss, d.mess.wo])
func t_dazu() -> void:
	var l := [0] + alle(); var letzter: int = alle()[-1]; await unten(l); if stand(letzter).z != "ZU": sag(letzter, "raus"); await bis(func() -> bool: return not stand(letzter).haelt, 35.0)
	sag(letzter, "rein", {z = 4.4}); ok("und kommt hinein", await bis(func() -> bool: return stand(letzter).z == "DRIN", 45.0)); await warte(5.0); zeig(l); ok("alle sehen alle", wer(l, func(d: Dictionary) -> bool: return d.leute.size() == l.size() - 1 and d.leute.values().all(func(q: Dictionary) -> bool: return q.sicht) and abstand(d) > 1.0))
func t_wirtweg() -> void:
	var l := [0] + alle(); await unten(l); if l.size() < 3: return
	var rest := alle(); for k: int in rest: sag(k, "merke")
	n.leave(); ok("Gastgeber geht, die anderen bleiben unten zusammen", await bis(func() -> bool: return wer(rest, func(d: Dictionary) -> bool: return d.online and int(d.n) == rest.size() and d.z == "DRIN" and d.leute.values().all(func(q: Dictionary) -> bool: return q.sicht and not q.fehlt)), 40.0)); zeig(rest); ok("und stehen nicht ineinander", wer(rest, func(d: Dictionary) -> bool: return d.mess.nah > .9 and abstand(d) > 1.0)); ok("ich selbst bin noch in der Werkstatt, allein", s.zustand == S.Z.DRIN and s._haelt and not n.online)
