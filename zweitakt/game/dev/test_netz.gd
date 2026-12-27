extends SceneTree
## Pruefstand fuer den Mehrspieler (ohne Grafik, mehrere Prozesse). Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_netz.gd -- [--only=code,paket,fahrt,...] [--dauer=60] [--laut]
## Teile: code paket serie puffer verteiler fern fahrt regeln modi abbrecher wieder umzug abbruch version muell zwei eilig voll lan ende      Der Test startet selbst zwei weitere Godot-Prozesse als Mitspieler.
## dauer: --only=dauer --minuten=10 [--tor=25575]   langer Lauf zu dritt, alle 8 s eine andere Regel. --tor = Fahrer2 kommt ueber einen anderen Port herein (dort kann eine kuenstlich schlechte Leitung stehen)
## puffer: schlechte Leitungen mit gerechneter Uhr (netz_leitung.gd), unabhaengig von der Last des Rechners
const Code := preload("res://scripts/net/code.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
class Puppe extends Node3D:
	var st: RefCounted = Zustand.new(); var remote := false; var geholt := 0
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; geholt += 1
	func set_input_enabled(_b: bool) -> void: pass
var g: Node; var ev: Node; var geo: Node; var n: Node; var p: Puppe; var args := {}; var fails := 0; var checks := 0; var meld := []; var ordner := ""; var kinder := {}; var chat_ := []; var toast_ := []
var PORT := int(OS.get_environment("ZT_PORT")) if OS.has_environment("ZT_PORT") else 24755          ## ZT_PORT=24900: zwei Prüfstände zugleich, ohne dass einer beim anderen mitspielt
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; ev.net_status.connect(func(t: String, o: bool) -> void: meld.append([t, o])); Engine.max_fps = 60
	p = Puppe.new(); root.add_child(p); g.player = p; p.st.engine_on = true; p.st.rpm = 5000.0; n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.treff_an = false; n.jung_s = 2.0; root.add_child(n); n.chat_neu.connect(func(i: int, t: String) -> void: chat_.append([i, t])); ev.toast.connect(func(a: String, b: String, _k: String) -> void: toast_.append([a, b]))
	physics_frame.connect(fahre)                                                                   # im Physiktakt, genau wie das echte Moped
	ordner = args.get("ordner", OS.get_user_data_dir() + "/netztest"); DirAccess.make_dir_recursive_absolute(ordner)
	if args.has("rolle"): await call("_" + args.rolle); quit(0); return
	for t: String in (Array(str(args.only).split(",")) if args.has("only") else ["code", "paket", "serie", "puffer", "verteiler", "fern", "fahrt", "regeln", "modi", "abbrecher", "abbruch", "wieder", "umzug", "version", "muell", "zwei", "eilig", "voll", "lan", "ende"]): var z := Time.get_ticks_msec(); print("\n== ", t); await call("t_" + t); print("   (%d ms)" % (Time.get_ticks_msec() - z))
	n.leave(); for k: int in kinder: if OS.is_process_running(k): OS.kill(k)
	for f in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + f)
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
## Wie viele wirklich da sind. Wer nur die Leitung verloren hat, behaelt seinen Platz noch eine Minute
func da() -> int: return n.players.values().filter(func(x: Dictionary) -> bool: return not x.fehlt).size()
func bis(sek: float, c := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame; if c.is_valid() and c.call(): return true
	return false
# --- Kreisfahrt, damit jeder nachrechnen kann, wo der andere sein muesste
var spur := 0; var still := false; var wo := Vector3.INF; var gefahren := 0.0          ## gefahrene Zeit: zaehlt je Physikschritt. Haengt der Rechner, bleibt die Puppe stehen wie das echte Moped
static func kreis(k: int, t: float) -> Array: var m := Vector2(300 + k * 200, 1000); var w := t * 12.0 / 50.0; return [m + Vector2(cos(w), sin(w)) * 50.0, Vector2(-sin(w), cos(w)), m]
func fahre() -> void:
	var st: RefCounted = p.st; var mo: Node = n.modus
	if mo.art == "rennen" and mo.phase in ["vorlauf", "lauf"]:
		var s: Dictionary = mo.Kurse.strecke(mo.kurs); var i := clampf(mo.Kurse.VORLAUF - 1 + maxf(0.0, mo.t) * (44.0 + spur * 4.0) / 2.0, 0, s.pts.size() - 1.01); var k := int(i); var q: Vector2 = s.pts[k].lerp(s.pts[k + 1], i - k); setze(q, (s.pts[k + 1] - s.pts[k]).normalized(), 45.0 if mo.t > 0.0 else 0.0); return
	if wo != Vector3.INF: p.global_position = wo; st.velocity = Vector3.ZERO; st.speed = 0.0; return
	gefahren += 1.0 / Engine.physics_ticks_per_second; var a := kreis(spur, gefahren); setze(a[0], a[1], 12.0); st.angular = Vector3(0, -12.0 / 50.0, 0); st.clutch_kick = 1.0 if (Time.get_ticks_msec() / 500) % 4 == 0 else 0.0; st.wheelie_art = "kupplung" if st.clutch_kick > 0.0 else ""
func setze(q: Vector2, d: Vector2, v: float) -> void: p.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(q.x, 500.0, q.y)); p.st.velocity = Vector3(d.x, 0, d.y) * v; p.st.speed = v

# ------------------------------------------------------------------ Mitspieler-Prozess
func _mitspieler() -> void:
	spur = int(args.nr); g.settings.name = "Fahrer%d" % spur; var auge := Auge.new(); var e := {join = false, n = 0, clutch = false, chat = [], modi = [], cfg = "", rauch = 0.0}; var anf := Time.get_ticks_msec(); var ergeb := []; ev.mission_ended.connect(func(d: Dictionary, _o: bool) -> void: ergeb.append([d.id, d.get("text_ende", "")]))
	g.settings.polizei = "locker"; g.settings.assist = 1.0; g.state.hour = 9.25; g.state.weather = "wolkig"
	if spur == 2: g.state.bikes["schwalbe"] = g.stock_config("schwalbe"); g.state.current = "schwalbe"
	e.join = await n.join(args.code); e.zeit_join = Time.get_ticks_msec() - anf; e.meld = meld.duplicate(); schreibe(e)
	while n.online:
		await process_frame
		if n.modus.art == "frei" and wo == Vector3.INF: auge.schau(n)
		for i: int in n.players:
			var k: Variant = n.players[i].knoten; if not is_instance_valid(k) or k.letzt.is_empty(): continue
			e.verz = k.hinter() * .001; e.rauch = maxf(e.rauch, k.letzt.rauch); if k.st.clutch_kick > .9 and k.st.wheelie_art == "kupplung": e.clutch = true
		if n.modus.art == "wheelie" and n.modus.t > 1.0: ev.wheelie_live.emit(minf(n.modus.t * 8.0, 20.0 + spur * 15.0), 3.0, .6)
		for c: Array in chat_:
			match str(c[1]):
				"haenger": if spur == 1: OS.delay_msec(1500)                                             # dieses Spiel steht 1,5 s ganz still, wie beim Nachladen auf einem langsamen Rechner
				"stand": e.auge = auge.raus(); e.chat = chat_.map(func(x: Array) -> Array: return [n.name_von(x[0]), x[1]]); e.n = n.players.size(); e.hour = g.state.hour; e.cfg = n.players[1].cfg.bike; e.wetter = n._wetter; e.ping = n.ping(); e.modi = ergeb; e.geholt = p.geholt; e.regeln = g.runden_regeln; e.runde = n.runde; e.fremd = g.fremde_runde(); e.darf = g.setze_regel("polizei", "aus"); e.gilt = g.regel("polizei"); e.hilfe = g.regel("assist"); e.toast = toast_.duplicate(); schreibe(e)
				"hallo alle": n.chat("Servus von %d [b]<x>" % spur)
		chat_.clear()
	e.ende = meld[-1] if meld.size() else []; await process_frame; e.weg = true; e.gilt = g.regel("polizei"); e.hilfe = g.regel("assist"); e.leer = g.runden_regeln.is_empty(); e.hour = g.state.hour; e.weather = g.state.weather; e.set_polizei = g.settings.polizei; e.offline_leer = n.players.is_empty(); schreibe(e)
## Rolle Gastgeber in einem eigenen Prozess: macht auf, hoert auf Zurufe
func _wirt() -> void:
	spur = 3; g.settings.name = "Wirt"; await n.host(int(args.code)); schreibe({join = true, code = n.my_code()})
	while n.online:
		await process_frame
		for c: Array in chat_:
			match str(c[1]):
				"rennen": n.starte_modus("rennen", "panorama")
				"wheelie": n.starte_modus("wheelie")
				"geh": n.leave()
				"haeng": OS.delay_msec(1500)
		chat_.clear()
	for i in 90: await process_frame
## Sieht den anderen beim Fahren zu: Abweichung vom Kreis, Schritt je Bild gegen das erlaubte Tempo (12 m/s, die Abspieluhr darf 10 % schneller laufen), Rueckwaertsfahren, laengste Paketluecke und das laengste eigene Bild (daran erkennt man einen ueberlasteten Rechner)
class Auge:
	var fehler := 0.0; var mittel := 0.0; var sprung := 0.0; var rueck := 0; var luecke := 0.0; var bild := 0.0; var proben := 0; var alt := {}; var war := {}; var _z := 0; var _nach := 0
	func schau(n: Node) -> void:
		var j := Time.get_ticks_usec(); var dt := (j - _z) * 1e-6; if _z > 0: bild = maxf(bild, dt)
		_z = j; if dt > .35 and dt < 60.0: _nach = j + 1000000                                          # stand dieses Spiel selbst, gleiten die anderen danach weich nach (wiedergabe.gd FEDER): eine Sekunde lang zaehlt ihr Schritt nicht
		for i: int in n.players:
			var k: Variant = n.players[i].knoten; if not is_instance_valid(k) or k.letzt.is_empty() or k.w.l.size() < 2: continue
			var o: Vector3 = k.ort(); var m := Vector2(300 + (0 if i == 1 else (n.players[i].name as String).right(1).to_int()) * 200, 1000); var f := absf(Vector2(o.x, o.z).distance_to(m) - 50.0); if f > 20.0: alt.erase(i); continue          # steht gerade fuer einen anderen Test woanders
			war[i] = int(war.get(i, 0)) + 1; if war[i] < 60 or not alt.has(i): alt[i] = [o, j]; continue
			var weg_ := o - (alt[i][0] as Vector3); var d := (j - int(alt[i][1])) * 1e-6; alt[i] = [o, j]; fehler = maxf(fehler, f); mittel += f; proben += 1; luecke = maxf(luecke, k.alter); if j > _nach: sprung = maxf(sprung, weg_.length() - 12.0 * 1.1 * d)
			if weg_.dot(-k.st.transform.basis.z) < -.002: rueck += 1
	func gut() -> bool: return proben > 100 and fehler < .6 and sprung < .8 and rueck == 0
	func text() -> String: return "Abweichung max %.3f m, Mittel %.4f m, groesster Sprung %.2f m, rueckwaerts %d mal, Luecke %d ms, laengstes eigenes Bild %d ms" % [fehler, mittel / maxf(1, proben), sprung, rueck, int(luecke * 1000), int(bild * 1000)]
	func raus() -> Dictionary: return {gut = gut(), text = text()}
func schreibe(e: Dictionary) -> void: var f := FileAccess.open(ordner + "/%s_neu.json" % args.nr, FileAccess.WRITE); f.store_string(JSON.stringify(e)); f.close(); DirAccess.rename_absolute(ordner + "/%s_neu.json" % args.nr, ordner + "/%s.json" % args.nr)
func lies(nr: int) -> Dictionary: var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(ordner + "/%d.json" % nr)) if FileAccess.file_exists(ordner + "/%d.json" % nr) else null; return x if x is Dictionary else {}
func kind(nr: int, code: String, rolle := "mitspieler") -> int:
	if FileAccess.file_exists(ordner + "/%d.json" % nr): DirAccess.remove_absolute(ordner + "/%d.json" % nr)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://dev/test_netz.gd", "--", "--rolle=" + rolle, "--nr=%d" % nr, "--code=" + code, "--ordner=" + ordner]); kinder[pid] = nr; return pid
func stand_holen() -> void:
	for i in [1, 2]: if FileAccess.file_exists(ordner + "/%d.json" % i): DirAccess.remove_absolute(ordner + "/%d.json" % i)
	n._chat_t = 0.0; n.chat("stand"); await bis(4.0, func() -> bool: return not lies(1).is_empty() and (not lies(2).is_empty() or n.players.size() < 3))
func oeffne() -> bool: spur = 0; g.settings.name = "Leitung"; return n.host(PORT) if not n.online else true
func zu_dritt() -> bool:
	oeffne(); if da() >= 3: return true
	## Nur den Fehlenden neu starten: Nach einem Absturz (abbruch, abbrecher) lief sonst der andere zweimal, und ein Platz war mit einem Doppelgaenger belegt
	var c := Code.mache("127.0.0.1", n._port); var da_: Array = n.players.values().filter(func(x: Dictionary) -> bool: return not x.fehlt).map(func(x: Dictionary) -> String: return str(x.name))
	for i in [1, 2]: if not da_.any(func(x: String) -> bool: return x.begins_with("Fahrer%d" % i)): kind(i, c if i == 1 else "127.0.0.1:%s" % args.get("tor", str(n._port)))
	return await bis(60.0, func() -> bool: return da() >= 3)

# ------------------------------------------------------------------ Pruefungen
func t_code() -> void:
	var gut := true; var r := RandomNumberGenerator.new(); r.seed = 7
	for i in 4000:
		var ip := "%d.%d.%d.%d" % [r.randi_range(1, 223), r.randi_range(0, 255), r.randi_range(0, 255), r.randi_range(0, 255)]; var po := 24555 if i % 2 == 0 else r.randi_range(1, 65535); var z := Code.lies(Code.mache(ip, po)); if not z.ok or z.ip != ip or z.port != po: gut = false; print("   ", ip, ":", po, " -> ", z); break
	ok("4000 Codes hin und zurueck", gut, Code.mache("192.168.178.20") + "  " + Code.mache("84.12.33.7", 30000)); ok("klein geschrieben, ohne Strich", Code.lies(Code.mache("10.0.0.5").to_lower().replace("-", " ")).ip == "10.0.0.5"); var durch := 0; var tausch := 0
	for i in 4000:
		var c := Code.mache("192.168.%d.%d" % [r.randi_range(0, 255), r.randi_range(1, 254)], 24555 if i % 2 == 0 else 25000).replace("-", ""); var k := r.randi_range(0, c.length() - 1); var neu := Code.ABC[r.randi_range(0, 31)]; if neu == c[k]: continue
		if Code.lies(c.left(k) + neu + c.substr(k + 1)).ok: durch += 1
		if k > 0 and c[k] != c[k - 1] and Code.lies(c.left(k - 1) + c[k] + c[k - 1] + c.substr(k + 1)).ok: tausch += 1
	ok("Tippfehler fallen auf", durch < 60 and tausch < 60, "%d und %d von 4000 rutschen durch" % [durch, tausch])
	for s: String in ["", "ABC", "0OI1-0OI1", "999.1.1.1", "1.2.3", "1.2.3.4:99999", "1.2.3.4:x", "0.0.0.0", "255.255.255.255", "ä".repeat(50), "K7QM 3XZ", "1.2.3.4.5"]: var z := Code.lies(s); ok("abgelehnt: " + s.left(12), not z.ok and str(z.grund).length() > 8)
	ok("IP mit Port", Code.lies(" 1.2.3.4:30000 ").port == 30000); ok("Arten", Code.art("192.168.1.2") == "lan" and Code.art("26.4.4.4") == "vpn" and Code.art("100.70.1.1") == "cgnat" and Code.art("8.8.8.8") == "netz" and Code.art("172.20.1.1") == "lan" and Code.art("x") == "")
func t_paket() -> void:
	var s := Zustand.new(); s.transform = Transform3D(Basis(Vector3(.3, .8, -.2).normalized(), 2.1), Vector3(-1234.567, 512.25, 1777.891)); s.velocity = Vector3(12.3, -4.5, 25.0); s.lean = -.62; s.pitch = .81; s.clutch = .5; s.clutch_kick = 1.0; s.wheelie_art = "kupplung"; s.gear = 4; s.rpm = 8765; s.rpm_max = 11000; s.trick = "superman"; s.surface_r = "gravel"; s.wheelie = true; s.horn = true
	var b := Paket.packe(s, {rauch = .7, schild_weg = true, blinker_weg = true}, 123456); var d := Paket.entpacke(b); ok("Groesse", b.size() == Paket.LANG, "%d Byte, %.1f kB/s je Spieler" % [b.size(), b.size() * 25 / 1024.0]); ok("Lage", d.pos.distance_to(s.transform.origin) < .002 and Basis(d.rot).x.distance_to(s.transform.basis.x) < .001); ok("Werte", absf(d.lean - s.lean) < .001 and absf(d.pitch - s.pitch) < .001 and absf(d.velocity.z - 25.0) < .01 and d.gear == 4 and d.wheelie and d.horn and not d.crashed and d.schild_weg and d.blinker_weg and not d.spiegel_weg and d.wheelie_art == "kupplung" and d.clutch_kick == 1.0 and d.trick == "superman" and d.surface == "gravel" and absf(d.rauch - .7) < .01)
	var dp := Paket.entpacke(Paket.packe(s, {panne = true, rauch = .55}, 7)); ok("Panne und Qualm kommen an, ohne ein Byte mehr", dp.panne == true and absf(dp.rauch - .55) < .01 and d.panne == false and dp.surface == s.surface_r and dp.trick == s.trick and dp.wheelie_art == s.wheelie_art)
	s.hocke = .8; var d1 := Paket.entpacke(Paket.packe(s, {}, 5)); s.hocke = 0.0; var d2 := Paket.entpacke(Paket.packe(s, {}, 6)); ok("Hocke vor dem Sprung kommt an", d1.hocke == true and d2.hocke == false and d1.wheelie and not d1.schild_weg)
	s.velocity = Vector3(NAN, INF, 0); s.lean = NAN; s.transform.origin.x = 1.0; d = Paket.entpacke(Paket.packe(s, {}, 1)); ok("NaN bleibt draussen", d.is_empty() or is_finite(d.lean) and is_finite(d.velocity.x)); var r := RandomNumberGenerator.new(); r.seed = 3; var durch := 0; var t0 := Time.get_ticks_usec()
	for i in 6000:
		var m := PackedByteArray(); m.resize(r.randi_range(0, 90) if i % 3 else Paket.LANG); for k in m.size(): m[k] = r.randi_range(0, 255)
		if m.size() > 1: m[0] = 1 + i % 2; if m[0] == 1: m[1] = 123
		if not Paket.entpacke(m).is_empty() or not Paket.lies_text(m).is_empty(): durch += 1
	ok("6000 Muellpakete abgelehnt", durch <= 3, "%d rutschen durch" % durch); durch = 0
	for i in 3000: var m := b.duplicate(); m[r.randi_range(2, 66)] ^= 1 << r.randi_range(0, 7); if not Paket.entpacke(m).is_empty(): durch += 1
	ok("gekippte Bits fallen auf", durch < 40, str(durch)); ok("zu tief verschachtelt", Paket.lies_text(PackedByteArray([1]) + ("{\"t\":" + "[".repeat(900) + "]".repeat(900) + "}").to_utf8_buffer()).is_empty()); ok("zu lang", Paket.lies_text(Paket.text({t = "x", a = "y".repeat(5000)})).is_empty()); ok("kein Text als t", Paket.lies_text(Paket.text({t = 5})).is_empty())
	var c := Paket.cfg({bike = "schwalbe", parts = {zylinder = "gibtsnicht", auspuff = 7, quatsch = "x", kolben = "zyl_stock"}, colors = {lack = "#12345g", lack2 = "#a0b0c0", finish = "boese"}, kennzeichen = {text = "AH 18", farbe = "pink"}, script = "res://x.gd"}, g); ok("Moped-Daten gesaeubert", c.bike == "schwalbe" and c.parts == g.stock_config("schwalbe").parts and c.colors.lack == g.stock_config("schwalbe").colors.lack and c.colors.lack2 == "#a0b0c0" and not c.has("script") and c.kennzeichen.farbe == "blau", str(c.kennzeichen))
	for bk: String in g.catalog.bikes: var e: Dictionary = g.stock_config(bk); e.pflege = {alter = .4, schmutz = .7}; e.startnummer = "46"; var z := Paket.cfg(JSON.parse_string(JSON.stringify(Paket.cfg_raus(e))), g); ok("Moped %s kommt gleich an" % bk, z.bike == bk and z.parts == e.parts and z.colors == e.colors and z.startnummer == "46" and is_equal_approx(z.pflege.alter, .4) and is_equal_approx(z.pflege.schmutz, .7), "" if z.parts == e.parts and z.colors == e.colors else str([z.parts, z.colors, e.colors]))
	var alle := 0; var fort := []
	for q: Dictionary in g.catalog.parts: for bk: String in g.catalog.bikes: if not q.get("fits") is Array or q.fits.is_empty() or q.fits.has(bk): var e: Dictionary = g.stock_config(bk); e.parts[q.slot] = q.id; alle += 1; if Paket.cfg(Paket.cfg_raus(e), g).parts.get(q.slot) != q.id: fort.append(q.id)
	ok("jedes Teil an jedem Moped kommt an", fort.is_empty(), "%d Kombinationen %s" % [alle, str(fort.slice(0, 5))]); ok("Dreck gesaeubert", Paket.cfg({bike = "s51", pflege = {alter = NAN, schmutz = 99}}, g).pflege.schmutz == 1.0)
	for x: Variant in [null, 5, [], "x", {}, {bike = 5, parts = [], colors = 7, design = {farbe = {}}, kennzeichen = {text = []}}]: ok("cfg haelt Unsinn aus", Paket.cfg(x, g).has("bike"))
	ok("eigenes Moped kommt durch", Paket.cfg(JSON.parse_string(JSON.stringify(Paket.cfg_raus(g.config()))), g).parts == g.config().parts); ok("Namen", Paket.name_("[b]Ka\u202erl\n<x>" + "z".repeat(99)).length() <= 18 and not Paket.name_("[b]\u202e").contains("[") and Paket.name_("  ") == "Mopedfan" and Paket.name_(5) == "Mopedfan", Paket.name_("[b]Ka\u202erl\n"))
func t_serie() -> void:
	var c: Dictionary = g.stock_config("s51"); c.colors.lack = "#123456"; c.parts.extra = "ext_nitro"; for q: Dictionary in g.catalog.parts: if q.slot == "zylinder" and q.level > 0 and q.fits.has("s51"): c.parts.zylinder = q.id; break
	var vor := c.duplicate(true); var a := Regeln.erlaubt(c, {tuning = "serie", nitro = true}); ok("Nur Serie: alle Teile Serie, Farbe bleibt", a.parts == g.stock_config("s51").parts and a.colors.lack == "#123456"); var b := Regeln.erlaubt(c, {tuning = "alles", nitro = false}); ok("Ohne Nitro: nur das Nitro fehlt", b.parts.extra == g.stock_config("s51").parts.extra and b.parts.zylinder == c.parts.zylinder); ok("Spielstand unberuehrt", c == vor); ok("alles erlaubt = nichts geaendert", is_same(Regeln.erlaubt(c, {tuning = "alles", nitro = true}), c))
	var h := {polizei = "hart", traffic = 1.0, nitro = false}; var gut := Regeln.pruefe(h); ok("Regeln gelesen", gut.polizei == "hart" and gut.traffic == 1.0 and gut.nitro == false and gut.size() == g.REGELN.size())
	for x: Variant in [null, 7, [], "x", {polizei = 5, traffic = "viel", nitro = 1, wetter = "schnee", assist_max = NAN, tageszeit = [], boese = "res://x"}, {traffic = 99.0, assist_max = -3}, {zeitraffer = 1e30}]: var e := Regeln.pruefe(x, gut); ok("kaputte Regeln: " + str(x).left(20), e.size() == g.REGELN.size() and e.polizei == "hart" and e.wetter in g.WERTE.wetter and e.traffic >= 0.0 and e.traffic <= 1.0 and e.assist_max >= 0.0 and e.assist_max <= 1.0 and e.zeitraffer <= 600.0 and e.nitro is bool)
	for v: String in Regeln.VORLAGEN: ok("Vorlage " + v, Regeln.vorlage_von(Regeln.pruefe(Regeln.VORLAGEN[v].regeln)) == v)
	for f: Array in Regeln.FELDER: for o: Array in f[2]: ok("Name %s %s" % [f[0], o[0]], Regeln.wert_name(f[0], o[0]) == o[1])
	ok("Zwischenwert nimmt den naechsten Namen", Regeln.wert_name("traffic", .5) == "Wenig" and Regeln.wert_name("traffic", .6) == "Normal"); ok("Unterschied", str(Regeln.unterschied(gut, Regeln.pruefe({polizei = "aus"}, gut))) == str([["Polizei", "Aus"]])); var ru := Regeln.runde_pruefe({name = "[b]Kö\nnig<" + "z".repeat(80), max = 99, privat = "ja"}); ok("Runde gesaeubert", ru.max == 8 and ru.privat == false and ru.name.length() <= 24 and not ru.name.contains("["), str(ru))
## Schlechte Leitungen mit gerechneter Uhr: echte aufgenommene Fahrt, auf jedem Rechner dasselbe Ergebnis (netz_leitung.gd). Grenzen: Temposprung 99 % und groesster (m/s), groesster Winkelsprung (Grad), Alter (ms)
func t_puffer() -> void:
	var L: RefCounted = load("res://dev/netz_leitung.gd").new()
	for z: Array in [["gut 15±2", {laufzeit = 15, schwank = 2, verlust = 0}, .7, 4.5, 1.5, 15], ["WLAN mit Haengern", {laufzeit = 25, schwank = 5, verlust = 1, fall = "wlan"}, .9, 7.0, 4.0, 30], ["mittel 50±12, 1 %", {laufzeit = 50, schwank = 12, verlust = 1}, .7, 5.0, 2.0, 45], ["schlecht 150±40, 3 %", {laufzeit = 150, schwank = 40, verlust = 3}, 1.1, 5.5, 5.0, 150], ["schlecht, nur jedes zweite Paket (weiter weg)", {laufzeit = 150, schwank = 40, verlust = 3, jeder = 4}, 1.4, 6.0, 6.0, 190],
		["schlecht, sein Rechner ruckelt", {fall = "ruckt"}, 1.2, 6.0, 5.0, 260], ["schlecht, mein Rechner ruckelt", {fall = "selbst"}, 2.0, 10.0, 35.0, 170], ["schlecht, sein Spiel steht alle 5 s", {fall = "haengt"}, 1.6, 6.0, 6.0, 170], ["schlecht, alle 5 s ein Funkloch", {fall = "loch"}, 2.0, 6.0, 6.0, 170]]:
		var o: Dictionary = z[1]; o.mit_alt = 1; var r: Dictionary = L.messe(o)
		ok("Leitung " + z[0], r.sprung99 < z[2] and r.sprungmax < z[3] and r.winkelmax < z[4] and r.alter < z[5] and r.rueck == 0 and r.boden < .06, "Temposprung %.2f / %.1f m/s (echt %.2f) · Winkel %.1f° · %d ms alt · neben der Spur %.2f m · %.0f us je Bild" % [r.sprung99, r.sprungmax, r.echt99, r.winkelmax, r.alter, r.neben, r.us])
func t_verteiler() -> void:
	var V: GDScript = load("res://scripts/net/verteiler.gd"); var leute := {}; var nah := {1: Vector3.ZERO}; var weit := {1: Vector3.ZERO}; for i in 7: leute[100 + i] = i + 2; nah[i + 2] = Vector3(i * 4, 0, 0); weit[i + 2] = Vector3(cos(i) * 900.0, 0, sin(i) * 900.0)
	for z: Array in [["alle acht dicht beieinander", nah], ["alle weit verstreut", weit]]:
		var pl: Dictionary = V.plan(z[1], leute, 1); var l: float = V.last(pl); var h := {}; for q: int in pl: for nr: int in pl[q]: h[pl[q][nr]] = int(h.get(pl[q][nr], 0)) + 1
		ok("Gastgeber mit 7 Gaesten, " + z[0], l < 100000.0 and pl.size() == 7 and pl.values().all(func(w: Dictionary) -> bool: return w.size() == 7), "%.0f kbit/s hoch, Abstaende %s" % [l * .008, str(h)])
	var zwei: Dictionary = V.plan({1: Vector3.ZERO, 2: Vector3(9, 0, 0)}, {5: 2}, 1); ok("zu zweit nebeneinander: jedes Paket", zwei[5][1] == 33 and V.takt(Vector3.ZERO, {1: Vector3.ZERO, 2: Vector3(9, 0, 0)}, 1) == 33.0)
## Ein Freund steigt ab und geht weit weg von seinem Moped (oder die Polizei nimmt es mit): Er selbst bleibt zu sehen, sein Name und sein Ort gehoeren zu ihm und nicht zum Moped
func t_fern() -> void:
	var F: GDScript = load("res://scripts/net/mitfuss.gd"); var m: Node3D = load("res://scripts/net/mitfahrer.gd").new(); root.add_child(m); m.setup(2, "Freund", Color.RED, g.stock_config("s51")); var kam := Camera3D.new(); root.add_child(kam); kam.make_current(); var st: RefCounted = Zustand.new(); var a := Vector3(300, 500, 1000); var e := {knoten = m}; var s := 0
	for z: Array in [[0.0, 5.0], [145.0, 5.0], [470.0, 5.0], [900.0, 5.0], [900.0, 200.0], [900.0, 600.0]]:                  # Meter vom Moped, Meter von mir
		var q := a + Vector3(0, 0, -z[0]); kam.global_position = q + Vector3(0, 1.7, -z[1]); st.transform = Transform3D(Basis(), a)
		for i in 25: s += 1; m.paket(Paket.entpacke(Paket.packe(st, {}, Time.get_ticks_msec()))); F.an_spieler(e, F.sauber({t = "fuss", nr = 2, s = s, a = 1, x = q.x, y = q.y, z = q.z, g = 0.0, v = 0.0, l = 0, u = 0, b = 0.0}, 2)); await create_timer(.04).timeout
		ok("%d m vom Moped, %d m von mir" % z, m.visible == (z[1] < 450.0) and m._schild.visible == (z[1] < 140.0) and (not m._schild.visible or m._schild.global_position.distance_to(q) < 3.0) and m.ort().distance_to(q) < 1.0, "zu sehen %s, Name %s, Ort %.1f m daneben" % [m.visible, m._schild.visible, m.ort().distance_to(q)])
	kam.global_position = m.ort() + Vector3(0, 1.7, 5); m.wartet(true); await bis(7.0); ok("Leitung weg: Er bleibt stehen, wo er war", m.fuss.an and m.visible and m.ort().distance_to(a) > 890.0); m.wartet(false); await bis(1.0); ok("ohne Nachricht sitzt er wieder am Moped", not m.fuss.an and m.ort().distance_to(a) < 1.0); m.queue_free(); kam.queue_free()
func t_fahrt() -> void:
	ok("Spiel offen", oeffne(), n.my_code()); ok("zu dritt", await zu_dritt(), str(n.players.values().map(func(x: Dictionary) -> String: return x.name))); if n.players.size() < 3: return
	g.state.hour = 22.5; ev.weather_changed.emit("klar"); g.state.weather = "regen"; n._welt_t = 0.0; ok("Moped von Fahrer2", n.players.values().any(func(x: Dictionary) -> bool: return x.cfg.bike == "schwalbe")); var dauer := float(args.get("dauer", "60")); var b0: int = n.bilanz.bytes_raus; await bis(3.0)
	var auge := Auge.new(); await bis(dauer * .5, func() -> bool: auge.schau(n); return false)
	n._chat_t = 0.0; n.chat("haenger"); await bis(dauer * .5, func() -> bool: auge.schau(n); return false)
	ok("%d s Fahrt beim Gastgeber, ein Mitspieler haengt 1,5 s" % int(dauer), auge.gut() and auge.luecke > 1.0, "%s, %.1f kB/s raus" % [auge.text(), (n.bilanz.bytes_raus - b0) / dauer / 1024.0])
	n._chat_t = 0.0; n.chat("hallo alle"); g.state.bikes["sr50"] = g.stock_config("sr50"); g.state.current = "sr50"; ev.bike_config_changed.emit(); await bis(2.5); ok("Chat kommt an, ohne Steuerzeichen", chat_.any(func(x: Array) -> bool: return str(x[1]) == "Servus von 1 b/x" or str(x[1]).begins_with("Servus von 1")) and not str(chat_).contains("<"), str(chat_)); await stand_holen()
	for i in [1, 2]:
		var e := lies(i); ok("Fahrer%d dabei" % i, e.get("join", false) and e.get("n", 0) == 3, "nach %d ms" % int(e.get("zeit_join", -1))); ok("Fahrer%d sieht glatte Fahrt" % i, e.get("auge", {}).get("gut", false), "%s, Verzoegerung %d ms" % [e.get("auge", {}).get("text", "nichts gemessen"), int(e.get("verz", 9) * 1000)]); ok("Fahrer%d Kupplungs-Kick" % i, e.get("clutch", false)); ok("Fahrer%d Uhr und Wetter" % i, absf(e.get("hour", 0) - 22.5) < .2 and e.get("wetter", "") == "regen", "%.2f %s" % [e.get("hour", 0), e.get("wetter", "")]); ok("Fahrer%d sieht neues Moped" % i, e.get("cfg", "") == "sr50"); ok("Fahrer%d zum Gastgeber gesetzt" % i, e.get("geholt", 0) >= 1)
func t_regeln() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	ok("Gastgeber darf, eigene Einstellung bleibt", g.setze_regel("polizei", "hart") and g.regel("polizei") == "hart" and g.settings.polizei != "hart" and not g.fremde_runde()); for k: Array in [["traffic", .35], ["assist_max", .6], ["wetter", "regen"], ["tageszeit", "nacht"], ["nitro", false], ["tuning", "serie"], ["stoss", false], ["verschleiss", "aus"]]: g.setze_regel(k[0], k[1])
	await bis(2.0); await stand_holen()
	for i in [1, 2]:
		var e := lies(i); var q: Dictionary = e.get("regeln", {}); ok("Fahrer%d hat die Regeln" % i, q.get("polizei") == "hart" and absf(float(q.get("traffic", 9)) - .35) < .01 and q.get("wetter") == "regen" and q.get("tageszeit") == "nacht" and q.get("nitro") == false and q.get("tuning") == "serie" and q.get("stoss") == false and q.get("verschleiss") == "aus", str(e.get("toast", []).slice(-2))); ok("Fahrer%d kann nichts aendern" % i, e.get("darf") == false and e.get("fremd") == true and e.get("gilt") == "hart" and absf(float(e.get("hilfe", 9)) - .6) < .01); ok("Fahrer%d Nacht und Regen" % i, absf(float(e.get("hour", 0)) - 23.0) < .3 and e.get("wetter") == "regen", "%.2f %s" % [e.get("hour", 0), e.get("wetter", "")])
	ok("Moped von Fahrer2 ist jetzt Serie", n.players.values().all(func(x: Dictionary) -> bool: return x.cfg.parts == g.stock_config(x.cfg.bike).parts)); var vor: Dictionary = g.runden_regeln.duplicate(); var e2 := await roh(func(c: ENetMultiplayerPeer, i: int) -> void:
		if i == 0: c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = "Schlau"}))
		if i in [30, 50, 70]: c.put_packet(Paket.text({t = "regeln", regeln = {polizei = "aus"}})), 3.0); ok("Regeln von einem Mitspieler zaehlen nicht", g.runden_regeln == vor and e2.da)
	n.setze_runde_("max", 3); await bis(.6); e2 = await roh(func(c: ENetMultiplayerPeer, i: int) -> void: if i == 0: c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = "Vierter"})), 3.0); ok("Runde fuer 3: der vierte bekommt eine Absage", e2.antwort.get("t") == "nein" and "voll" in str(e2.antwort.get("grund")), str(e2.antwort.get("grund"))); n.setze_runde_("max", 8)
	var nr: int = n.players.keys().filter(func(i: int) -> bool: return n.players[i].name == "Fahrer2")[0]; n.wirf_raus(nr); await bis(6.0, func() -> bool: return lies(2).get("weg", false)); var w := lies(2); ok("Herausgenommen: eigene Einstellungen, Uhr und Wetter sind zurueck", w.get("weg", false) and w.get("leer", false) and w.get("gilt") == "locker" and w.get("set_polizei") == "locker" and absf(float(w.get("hilfe", 0)) - 1.0) < .01 and absf(float(w.get("hour", 0)) - 9.25) < .1 and w.get("weather") == "wolkig", "%s · %s Uhr, %s" % [w.get("ende"), w.get("hour"), w.get("weather")])
	kind(2, Code.mache("127.0.0.1", n._port)); ok("wieder dabei", await bis(40.0, func() -> bool: return da() == 3));          # "Schlau" von oben ist weg, sein Platz bleibt aber noch frei
	for k: String in Regeln.VORLAGEN.normal.regeln: g.setze_regel(k, Regeln.VORLAGEN.normal.regeln[k])
	await bis(1.0)
func t_dauer() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	var r := RandomNumberGenerator.new(); r.seed = 3; var ende := Time.get_ticks_msec() + int(float(args.get("minuten", "10")) * 60000.0); var weg_ := 0; var luecke := 0.0; var runden := 0; var post := 0
	while Time.get_ticks_msec() < ende:
		var f: Array = Regeln.FELDER[r.randi() % Regeln.FELDER.size()]; g.setze_regel(f[0], f[2][r.randi() % f[2].size()][0]); if runden % 3 == 0: n.schnell(r.randi() % 8); post += 1
		var bis_ := Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < bis_:
			await process_frame; for q: Dictionary in n.players.values(): if not q.ich and is_instance_valid(q.knoten) and runden > 0: luecke = maxf(luecke, q.knoten.alter)
		runden += 1; if n.players.size() != 3: weg_ += 1
	await bis(1.5); await stand_holen(); var gleich := true
	for i in [1, 2]: var e := lies(i); var q: Dictionary = e.get("regeln", {}); for k: String in g.runden_regeln: if not Regeln._gleich(q.get(k), g.runden_regeln[k]): gleich = false; print("   anders: ", i, " ", k, " ", q.get(k), " ", g.runden_regeln[k])
	ok("langer Lauf: alle noch da, alle haben dieselben Regeln", weg_ == 0 and n.players.size() == 3 and gleich, "%d Regeln geaendert, %d Zurufe, laengste Luecke %.2f s" % [runden, post, luecke])
func t_modi() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	await bis(1.0); ok("unbekannter Kurs", not n.starte_modus("rennen", "mars")); ok("Rennen startet", n.starte_modus("rennen", "panorama")); await bis(8.0); ok("laeuft", n.spielt() and n.modus.phase == "lauf"); n.modus.wert(2, {tor = 7, zeit = 1.0}); n.modus.wert(3, {tor = NAN}); n.modus.wert(77, {tor = 0}); await bis(45.0, func() -> bool: return n.modus.phase == "ende"); var st: Array = n.modus._tafel; ok("Rennen fertig, alle im Ziel", st.size() == 3 and st.all(func(x: Array) -> bool: return x[2]), str(st)); ok("Schnellster gewinnt", st.size() == 3 and n.name_von(st[0][0]) == "Fahrer2" and st[0][1] < st[1][1])
	await bis(10.0, func() -> bool: return n.modus.phase == "aus"); ok("Wheelie-Battle startet", n.starte_modus("wheelie")); await bis(14.0); n.modus.wert(2, {m = 9999.0}); n.modus.wert(2, {m = "viel"}); ok("geschummelter Wheelie zaehlt nicht", n.modus.werte[2].m < 100.0, str(n.modus.werte[2].m)); n.modus.t = 179.0; await bis(4.0, func() -> bool: return n.modus.phase == "ende"); st = n.modus._tafel; ok("Sieger stimmt", st.size() == 3 and n.name_von(st[0][0]) == "Fahrer2" and absf(st[0][1] - 50.0) < 1.0, str(st))
	await bis(10.0, func() -> bool: return n.modus.phase == "aus"); ok("Fangen startet", n.starte_modus("fangen")); await bis(7.0); var f0: int = n.modus.faenger; n.modus.faenger = 2; n.modus._sperre = 0.0; await bis(2.0, func() -> bool: wo = n.ort_von(2); return n.modus.faenger == 1); ok("Beruehrung gibt die Rolle weiter", n.modus.faenger == 1, "erst %d" % f0); wo = Vector3.INF; n.beende_modus(); await bis(1.0); ok("abgebrochen", not n.spielt()); await stand_holen(); var e := lies(1); ok("Mitspieler hat alle Ergebnisse", e.get("modi", []).size() >= 3, str(e.get("modi")))
## Einer stuerzt mitten im Rennen ab: Die anderen warten im Ziel nur kurz auf ihn, und beim naechsten Start steht er nicht mit in der Aufstellung
## Wer in einem Teil davor abgestuerzt ist, haette noch bis zu 60 s seinen Platz: hier gleich frei geben, sonst sind es vier
func _geister_weg() -> void:
	ok("kein Geist mehr da", await bis(40.0, func() -> bool:
		for i: int in n.umzug._frist: n.umzug._frist[i] = 0                                           # erst wenn seine Leitung wirklich zu ist (umzug.gd weg_mit), vorher haelt net.gd ihn noch in _nr
		return n.players.size() == 3))
func t_abbrecher() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	await _geister_weg()
	await bis(1.0); ok("Rennen startet", n.starte_modus("rennen", "panorama")); await bis(12.0); var m: Node = n.modus; var opfer := _pid_von(2); OS.kill(opfer); kinder.erase(opfer)
	var t := Time.get_ticks_msec(); var fertig := await bis(60.0, func() -> bool: return m.phase == "ende"); var st: Array = m._tafel; var letzter := 0.0
	for q: Array in st: if q[2]: letzter = maxf(letzter, q[1])
	ok("Rennen ist kurz nach dem letzten im Ziel vorbei", fertig and st.filter(func(q: Array) -> bool: return q[2]).size() == 2 and m.t < letzter + 13.0, "Schluss bei %.1f s, letzter im Ziel %.1f s, %s" % [m.t, letzter, st]); await bis(10.0, func() -> bool: return m.phase == "aus")
	ok("sein Platz ist noch frei", n.players.size() == 3 and da() == 2); ok("naechstes Rennen startet", n.starte_modus("rennen", "panorama")); ok("ohne den, der weg ist", m.werte.size() == 2, str(m.werte.keys())); n.beende_modus()
func t_abbruch() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	var opfer: int = kinder.keys().filter(func(k: int) -> bool: return kinder[k] == 2)[-1];          # der neueste: "regeln" hat Fahrer2 schon einmal neu gestartet
	var t := Time.get_ticks_msec(); meld.clear(); OS.kill(opfer); var weg := await bis(22.0, func() -> bool: return da() == 2); ok("Absturz eines Mitspielers faellt auf", weg, "nach %.1f s, „%s“" % [(Time.get_ticks_msec() - t) * .001, meld[-1][0] if meld.size() else ""]); ok("andere fahren weiter", n.players.values().any(func(x: Dictionary) -> bool: return x.name == "Fahrer1" and x.knoten.alter < .5)); kinder.erase(opfer)
	kind(2, Code.mache("127.0.0.1", n._port)); ok("wieder einsteigen geht", await bis(40.0, func() -> bool: return da() == 3))
## Leitung weg = der Prozess steht (kill -STOP): Es kommt nichts mehr und es geht nichts mehr, genau wie bei einem Funkloch. Nur unter Linux
func _steh(pid: int, an: bool) -> void: OS.execute("kill", ["-STOP" if an else "-CONT", str(pid)])
func _pid_von(nr: int) -> int: return kinder.keys().filter(func(k: int) -> bool: return kinder[k] == nr)[-1]
func t_wieder() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	## nr: der Fahrer2, der da ist, nicht der Geist des Abgestuerzten, dessen Platz nach "abbruch" noch frei gehalten wird. Solange der den Namen hat, heisst der Neue "Fahrer2 2"
	await _geister_weg(); n.wieder_s = 20.0; await bis(3.0)
	var nr: int = n.players.keys().filter(func(i: int) -> bool: return n.players[i].name.begins_with("Fahrer2") and not n.players[i].fehlt)[0]; var heisst: String = n.players[nr].name; var pid := _pid_von(2); var k: Node3D = n.players[nr].knoten; var zurueck_ := []; var f := func(i: int) -> void: zurueck_.append(i)
	n.wieder.connect(f)
	for sek: float in [1.2, 3.2, 14.0]:                                                                # kurzes Zucken, Funkloch, lange weg (die alte Verbindung ist tot)
		zurueck_.clear(); var sprung := [0.0, Vector3.INF, false]; _steh(pid, true); var t := Time.get_ticks_msec()
		await bis(sek, func() -> bool:
			var o: Vector3 = k.st.transform.origin; if sprung[1] != Vector3.INF: sprung[0] = maxf(sprung[0], o.distance_to(sprung[1]))
			sprung[1] = o; sprung[2] = sprung[2] or n.players[nr].fehlt; return false)
		var steht: float = (k.st.velocity as Vector3).length(); _steh(pid, false); t = Time.get_ticks_msec(); var da := await bis(14.0, func() -> bool: return n.players.has(nr) and not n.players[nr].fehlt and k.alter < .3); var t2 := Time.get_ticks_msec() - t
		ok("Leitung %.1f s weg: Platz, Nummer und Moped bleiben" % sek, da and is_instance_valid(k) and n.players.size() == 3 and n.players[nr].name == heisst and bool(sprung[2]) == (sek > 2.5) and (sek < 2.5 or zurueck_ == [nr]), "wieder da nach %d ms, rollt sanft aus (hoechstens %.2f m je Bild, danach %.1f m/s)" % [t2, sprung[0], steht]); await bis(2.0)
	n.wieder.disconnect(f); await stand_holen(); var e := lies(2); ok("Er selbst merkt kaum etwas: online, alle da", e.get("n", 0) == 3 and e.get("regeln", {}).size() > 0, str(e.get("toast", []).slice(-2))); var g_: float = n.players[nr].knoten.w.versatz; ok("Uhr stimmt wieder", is_finite(g_) and k.hinter() < 250.0, "%d ms" % k.hinter())
	_steh(pid, true); n.wieder_s = 3.0; var weg := await bis(22.0, func() -> bool: return not n.players.has(nr)); ok("Kommt er nicht wieder, wird der Platz frei", weg); n.wieder_s = 60.0; OS.kill(pid); kinder.erase(pid)
## Der Gastgeber geht oder stuerzt ab: Runde, Nummern, Regeln und das laufende Spiel bleiben
func t_umzug() -> void:
	n.leave(); await bis(1.0); for kk: int in kinder.keys(): OS.kill(kk); kinder.erase(kk)
	spur = 0; g.settings.name = "Leitung"
	for z: Array in [["verabschiedet sich", "geh", "wheelie", 7.0], ["stuerzt ab", "", "rennen", 16.0]]:
		var port := PORT + 100 if z[1] != "" else PORT + 200; var pid := kind(3, str(port), "wirt"); await bis(20.0, func() -> bool: return not lies(3).is_empty()); var c := Code.mache("127.0.0.1", port); ok("beigetreten", await n.join(c), n.status); for i in [1, 2]: kind(i, c)
		if not await bis(40.0, func() -> bool: return n.players.size() == 4): ok("zu viert", false, str(n.players.size())); return
		await bis(6.0); var vor := {}; for i: int in n.players: vor[i] = n.players[i].name
		var ich_: int = n.ich; n._chat_t = 0.0; n.chat(z[2]); ok("Spiel laeuft", await bis(3.0, func() -> bool: return n.spielt())); await bis(11.0); var t_vor: float = n.modus.t; var ta: Array = n.modus._tafel.duplicate(true); var uhr := Time.get_ticks_msec()
		if z[1] != "": n._chat_t = 0.0; n.chat(z[1])
		else: OS.kill(pid)
		var wechsel := await bis(25.0, func() -> bool: return n.wirt != 1 and not n.umzug.laeuft and n.players.keys().all(func(i: int) -> bool: return not n.players[i].fehlt or i == 1)); var dauer := (Time.get_ticks_msec() - uhr) * .001
		ok("Gastgeber %s: %s uebernimmt, alle drei wieder zusammen" % [z[0], n.name_von(n.wirt)], wechsel and dauer < z[3] and n.ich == ich_ and n.players.keys().all(func(i: int) -> bool: return n.players[i].name == vor[i]), "nach %.1f s, %s" % [dauer, str(n.players.keys().map(func(i: int) -> String: return "%d %s%s" % [i, n.players[i].name, " (fehlt)" if n.players[i].fehlt else ""]))])
		if not wechsel: print("   ", n.umzug.protokoll, n.umzug.erbe); return
		await bis(2.0); var jetzt: Array = n.modus._tafel if not n.gastgeber else n.modus.stand(); ok("%s laeuft weiter, Uhr und Wertung stimmen" % Modus_name(z[2]), n.spielt() and absf(n.modus.t - t_vor - (Time.get_ticks_msec() - uhr) * .001) < .6 and jetzt.size() >= 3 and jetzt.all(func(q: Array) -> bool: return ta.all(func(a: Array) -> bool: return a[0] != q[0] or a[2] or q[2] or q[1] >= a[1])), "%.1f s, vorher %s jetzt %s" % [n.modus.t, str(ta), str(jetzt)])
		ok("Alle fahren", n.players.keys().all(func(i: int) -> bool: return i == n.ich or i == 1 or n.players[i].knoten.alter < .5)); ok("Regeln bleiben", not g.runden_regeln.is_empty() and g.runde_eigen == n.gastgeber); await bis(6.0, func() -> bool: return z[2] == "wheelie"); if z[2] == "rennen": var j2: Array = n.modus._tafel if not n.gastgeber else n.modus.stand(); ok("Tore zaehlen beim neuen Gastgeber weiter", j2.any(func(q: Array) -> bool: return q[2] or jetzt.any(func(a: Array) -> bool: return a[0] == q[0] and q[1] > a[1])), str(j2))
		n.leave(); await bis(1.5); for kk: int in kinder.keys(): OS.kill(kk); kinder.erase(kk)
func Modus_name(a: String) -> String: return n.Modus.NAMEN[a]
func roh(tu: Callable, sek := 4.0) -> Dictionary:                                                    ## fremder Client ohne net.gd
	var c := ENetMultiplayerPeer.new(); c.create_client("127.0.0.1", n._port); var e := {da = false, antwort = {}, getrennt = false, n = 0}; var ende := Time.get_ticks_msec() + int(sek * 1000.0); c.peer_disconnected.connect(func(_i: int) -> void: e.getrennt = true)
	while Time.get_ticks_msec() < ende and not e.getrennt:
		c.poll(); if c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: e.da = true; c.set_target_peer(1); tu.call(c, e.n); e.n += 1
		while c.get_available_packet_count() > 0: var d := Paket.lies_text(c.get_packet()); if not d.is_empty(): e.antwort = d
		await process_frame
	c.close(); await bis(.3); return e
func t_version() -> void:
	oeffne(); var vor: int = n.players.size(); var e := await roh(func(c: ENetMultiplayerPeer, i: int) -> void: if i == 0: c.put_packet(Paket.text({t = "hallo", v = 99, name = "Alt"}))); ok("falsche Version wird abgelehnt", e.antwort.get("t") == "nein" and str(e.antwort.get("grund")) == n.Fassung.ALT and int(e.antwort.get("v", 0)) == Paket.PROTO and e.getrennt, str(e.antwort.get("grund")))          # seit 0.2.2 sagt der Satz, WER aktualisieren muss: Hier ist der Gast neuer
	e = await roh(func(c: ENetMultiplayerPeer, i: int) -> void: if i == 0: c.put_packet(Paket.text({t = "hallo", v = 7, name = "Null21"}))); ok("Gast mit 0.2.1 bekommt: bitte im Launcher aktualisieren", str(e.antwort.get("grund")) == n.Fassung.NEU and e.getrennt, str(e.antwort.get("grund")))
	ok("nicht aufgenommen", n.players.size() == vor); e = await roh(_stumm, 8.0); ok("Schweiger fliegt raus", e.getrennt, str(e.antwort.get("grund")))
var _r := RandomNumberGenerator.new()
func _zufall(c: ENetMultiplayerPeer, _i: int) -> void:
	var m := PackedByteArray(); m.resize(_r.randi_range(1, 300))
	for k in m.size(): m[k] = _r.randi_range(0, 255)
	c.put_packet(m)
func _flut(c: ENetMultiplayerPeer, i: int) -> void:
	if i == 0: c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = "Flut", cfg = {bike = [1]}})); return
	for k in 60: c.put_packet(Paket.packe(p.st, {}, Time.get_ticks_msec() + k))
func _riese(c: ENetMultiplayerPeer, i: int) -> void:
	if i == 0: var m := PackedByteArray(); m.resize(200000); c.put_packet(m)
func _schraeg(c: ENetMultiplayerPeer, i: int) -> void:
	if i == 0: c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = {}, cfg = 7})); return
	if i < 200 and i % 20 == 0: c.put_packet(Paket.text([{t = "chat", text = 5}, {t = "wert", tor = "x"}, {t = "cfg", cfg = []}, {t = "chat", text = "a".repeat(900)}, {t = "wert"}, {t = "chat"}, {t = "cfg"}, {t = "chat", text = [1]}, {t = "wert", m = -5}][int(i / 20.0) - 1]))
func _stumm(_c: ENetMultiplayerPeer, _i: int) -> void: pass
func t_muell() -> void:
	oeffne(); var vor := da(); _r.seed = 5; var e := await roh(_zufall); ok("Muell fliegt raus", e.getrennt, "nach %d Paketen" % e.n); var b := await roh(_stumm, 2.0); ok("und bleibt eine Minute gesperrt", b.getrennt or not b.da); n._bann.clear()
	e = await roh(_flut); ok("Flut wird gestoppt", e.getrennt, "nach %d Bildern" % e.n); n._bann.clear(); e = await roh(_riese); ok("Riesenpaket fliegt raus", e.getrennt); n._bann.clear()
	e = await roh(_schraeg, 5.0); ok("schraege Nachrichten stoeren nicht", e.antwort.size() > 0 and not e.getrennt); ok("alle anderen noch da", da() == vor, "%d Leute, %d mal Muell gezaehlt" % [n.players.size(), n.bilanz.muell])
## Zwei Gastgeber unter einem Code: Beide rechnen fuer sich, und immer bleibt genau einer
func t_zwei() -> void:
	var U: GDScript = load("res://scripts/net/umzug.gd"); var r := RandomNumberGenerator.new(); r.seed = 3; var gut := 0
	for i in 5000: var a := {n = r.randi_range(1, 3), amt = r.randi_range(0, 2), nr = r.randi_range(1, 3), lauf = "%08x" % r.randi()}; var b := {n = r.randi_range(1, 3), amt = r.randi_range(0, 2), nr = r.randi_range(1, 3), lauf = "%08x" % r.randi()}; gut += 1 if U.bleibt(a, b) != U.bleibt(b, a) else 0
	ok("5000 Paare: immer bleibt genau einer", gut == 5000, str(gut)); ok("mehr Leute gehen vor", U.bleibt({n = 3, amt = 0, nr = 5, lauf = "b"}, {n = 1, amt = 4, nr = 1, lauf = "a"})); ok("sonst, wer zuletzt uebernommen hat", U.bleibt({n = 2, amt = 1, nr = 5, lauf = "b"}, {n = 2, amt = 0, nr = 1, lauf = "a"}))
	oeffne(); await bis(.5); n.umzug.zweiter({}); n.umzug.zweiter({nr = "x", amt = NAN, n = [], lauf = 7}); n.umzug.zweiter({nr = 2, amt = 9999, n = 8, lauf = n.weg._lauf}); ok("Unsinn und die eigene Frage aendern nichts", n.online and n.gastgeber and not n.umzug.laeuft)
## Wer zurueckkommt, faehrt schon. Haengt das Spiel des Gastgebers genau dann einen Moment, liegen Fahrdaten hinter (oder vor) dem "hallo". Das ist kein Muell, und niemand darf dafuer gesperrt werden
func t_eilig() -> void:
	oeffne(); n._bann.clear()
	for z: Array in [["hallo zuerst", true], ["Fahrdaten zuerst", false]]:
		var c := ENetMultiplayerPeer.new(); c.create_client("127.0.0.1", n._port); await bis(3.0, func() -> bool: c.poll(); return c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED); c.set_target_peer(1); var a := []; var auf := func() -> bool:
			if c.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED: return true
			c.poll(); while c.get_available_packet_count() > 0: var d := Paket.lies_text(c.get_packet()); if d.get("t") in ["willkommen", "nein"]: a.append(d.t)
			return a.size() > 0
		await bis(.3, func() -> bool: c.poll(); return false); var hallo := Paket.text({t = "hallo", v = Paket.PROTO, name = "Eilig"}); if z[1]: c.put_packet(hallo)
		c.transfer_mode = MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
		for i in 12: c.put_packet(Paket.packe(p.st, {}, Time.get_ticks_msec() + i)); c.poll(); OS.delay_msec(20)                  # der Hauptfaden des Gastgebers steht so lange
		c.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE; if not z[1]: c.put_packet(hallo); c.poll()
		await bis(3.0, auf); await bis(.5, func() -> bool: auf.call(); return false); ok("Gastgeber haengt 240 ms, %s: kommt trotzdem herein" % z[0], a == ["willkommen"] and c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and n._bann.is_empty(), "%s, gesperrt %d" % [a, n._bann.size()]); c.close(); n._bann.clear(); await bis(.5)
func t_voll() -> void:
	oeffne(); var l := []; var frei: int = n.MAX - n.players.size(); for i in frei + 1: var c := ENetMultiplayerPeer.new(); c.create_client("127.0.0.1", n._port); l.append({c = c, a = {}, los = false, n = 0})
	await bis(3.0, func() -> bool:
		for x: Dictionary in l:
			if x.c.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED: x.c.poll()
			if x.c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and not x.los: x.los = true; x.c.set_target_peer(1); x.c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = "Gast"}))
			while x.c.get_available_packet_count() > 0:
				var d := Paket.lies_text(x.c.get_packet()); if d.get("t") in ["willkommen", "nein"]: x.a = d
				if d.get("t") == "dabei": x.n += 1
		return l.all(func(x: Dictionary) -> bool: return x.a.get("t") == "nein" or x.n >= n.MAX - 1))
	ok("jeder erfaehrt von jedem", l.filter(func(x: Dictionary) -> bool: return x.a.get("t") == "willkommen" and x.n == n.MAX - 1).size() == frei, str(l.map(func(x: Dictionary) -> int: return x.n)))
	ok("acht passen rein", n.players.size() == n.MAX, str(n.players.size())); ok("der neunte bekommt eine Absage", l.filter(func(x: Dictionary) -> bool: return x.a.get("t") == "nein").size() == 1, str(l.map(func(x: Dictionary) -> String: return str(x.a.get("grund", x.a.get("t")))))); var namen := {}; for i: int in n.players: namen[n.players[i].name] = 1
	n.wieder_s = 3.0; ok("Namen eindeutig", namen.size() == n.MAX); for x: Dictionary in l: x.c.close()
	await bis(1.0); ok("wieder Platz", await bis(20.0, func() -> bool: return n.players.size() == n.MAX - frei)); n.wieder_s = 60.0
func t_lan() -> void:
	oeffne(); var s: Node = load("res://scripts/net/lan.gd").new(); root.add_child(s); var gef := []; await bis(5.0, func() -> bool: gef.clear(); gef.append_array(s.spiele().filter(func(x: Dictionary) -> bool: return x.port == n._port)); return gef.size() > 0); ok("im LAN gefunden", gef.size() == 1 and gef[0].name == "Leitung" and gef[0].passt and Code.lies(gef[0].code).port == n._port, str(gef))
	n.setze_runde_("privat", true); ok("Nur mit Code: nicht mehr in der Liste", await bis(12.0, func() -> bool: return s.spiele().filter(func(x: Dictionary) -> bool: return x.port == n._port).is_empty())); n.setze_runde_("privat", false); ok("wieder in der Liste", await bis(8.0, func() -> bool: return s.spiele().any(func(x: Dictionary) -> bool: return x.port == n._port))); s.queue_free(); ok("Codes fuer alle Netze", n.codes().size() >= 1, str(n.codes()))
func t_ende() -> void:
	var da := await zu_dritt(); n.leave(); ok("offline leer", n.players.is_empty() and not n.online and n.my_code() == ""); if da: await bis(6.0); ok("Gastgeber hat seine eigenen Regeln zurueck", g.runden_regeln.is_empty()); ok("Die anderen fahren ohne ihn weiter", kinder.keys().filter(func(k: int) -> bool: return OS.is_process_running(k)).size() >= 2 and not lies(1).get("weg", false) and not lies(2).get("weg", false), str([kinder.values(), kinder.keys().map(func(k: int) -> bool: return OS.is_process_running(k)), lies(1).get("weg"), lies(2).get("weg"), lies(1).get("ende")]))
	meld.clear(); var t := Time.get_ticks_msec(); var r: bool = await n.join("127.0.0.1:24999"); ok("niemand da", not r and not n.online, "%.1f s: %s" % [(Time.get_ticks_msec() - t) * .001, meld[-1][0]]); r = await n.join("QUATSCH"); ok("falscher Code", not r, meld[-1][0]); ok("danach wieder aufmachen", n.host(PORT))
