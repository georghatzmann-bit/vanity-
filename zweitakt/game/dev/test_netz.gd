extends SceneTree
## Pruefstand fuer den Mehrspieler (ohne Grafik, mehrere Prozesse). Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_netz.gd -- [--only=code,paket,fahrt,...] [--dauer=60] [--laut]
## Teile: code paket fahrt modi abbruch version muell voll lan ende      Der Test startet selbst zwei weitere Godot-Prozesse als Mitspieler.
const Code := preload("res://scripts/net/code.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
class Puppe extends Node3D:
	var st: RefCounted = Zustand.new(); var remote := false; var geholt := 0
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; geholt += 1
	func set_input_enabled(_b: bool) -> void: pass
var g: Node; var ev: Node; var geo: Node; var n: Node; var p: Puppe; var args := {}; var fails := 0; var checks := 0; var meld := []; var ordner := ""; var kinder := {}; var chat_ := []
const PORT := 24755
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; ev.net_status.connect(func(t: String, o: bool) -> void: meld.append([t, o])); Engine.max_fps = 60
	p = Puppe.new(); root.add_child(p); g.player = p; p.st.engine_on = true; p.st.rpm = 5000.0; n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.jung_s = 2.0; root.add_child(n); n.chat_neu.connect(func(i: int, t: String) -> void: chat_.append([i, t]))
	ordner = args.get("ordner", OS.get_user_data_dir() + "/netztest"); DirAccess.make_dir_recursive_absolute(ordner)
	if args.has("rolle"): await _mitspieler(); quit(0); return
	for t: String in (Array(str(args.only).split(",")) if args.has("only") else ["code", "paket", "fahrt", "modi", "abbruch", "version", "muell", "voll", "lan", "ende"]): var z := Time.get_ticks_msec(); print("\n== ", t); await call("t_" + t); print("   (%d ms)" % (Time.get_ticks_msec() - z))
	n.leave(); for k: int in kinder: if OS.is_process_running(k): OS.kill(k)
	for f in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + f)
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
func bis(sek: float, c := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		fahre(); await process_frame; if c.is_valid() and c.call(): return true
	return false
# --- Kreisfahrt, damit jeder nachrechnen kann, wo der andere sein muesste
var spur := 0; var still := false; var wo := Vector3.INF
static func kreis(k: int, t: float) -> Array: var m := Vector2(300 + k * 200, 1000); var w := t * 12.0 / 50.0; return [m + Vector2(cos(w), sin(w)) * 50.0, Vector2(-sin(w), cos(w)), m]
func fahre() -> void:
	var st: RefCounted = p.st; var mo: Node = n.modus
	if mo.art == "rennen" and mo.phase in ["vorlauf", "lauf"]:
		var s: Dictionary = mo.Kurse.strecke(mo.kurs); var i := clampf(mo.Kurse.VORLAUF - 1 + maxf(0.0, mo.t) * (44.0 + spur * 4.0) / 2.0, 0, s.pts.size() - 1.01); var k := int(i); var q: Vector2 = s.pts[k].lerp(s.pts[k + 1], i - k); setze(q, (s.pts[k + 1] - s.pts[k]).normalized(), 45.0 if mo.t > 0.0 else 0.0); return
	if wo != Vector3.INF: p.global_position = wo; st.velocity = Vector3.ZERO; st.speed = 0.0; return
	var a := kreis(spur, Time.get_ticks_msec() * .001); setze(a[0], a[1], 12.0); st.angular = Vector3(0, -12.0 / 50.0, 0); st.clutch_kick = 1.0 if (Time.get_ticks_msec() / 500) % 4 == 0 else 0.0; st.wheelie_art = "kupplung" if st.clutch_kick > 0.0 else ""
func setze(q: Vector2, d: Vector2, v: float) -> void: p.global_transform = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.y)), Vector3(q.x, 500.0, q.y)); p.st.velocity = Vector3(d.x, 0, d.y) * v; p.st.speed = v

# ------------------------------------------------------------------ Mitspieler-Prozess
func _mitspieler() -> void:
	spur = int(args.nr); g.settings.name = "Fahrer%d" % spur; var e := {join = false, n = 0, fehler = 0.0, mittel = 0.0, sprung = 0.0, proben = 0, luecke = 0.0, clutch = false, chat = [], modi = [], cfg = "", rauch = 0.0}; var anf := Time.get_ticks_msec(); var ergeb := []; ev.mission_ended.connect(func(d: Dictionary, _o: bool) -> void: ergeb.append([d.id, d.get("text_ende", "")]))
	if spur == 2: g.state.bikes["schwalbe"] = g.stock_config("schwalbe"); g.state.current = "schwalbe"; g.state.passenger = true
	e.join = await n.join(args.code); e.zeit_join = Time.get_ticks_msec() - anf; e.meld = meld.duplicate(); var alt := {}; var war := {}; schreibe(e)
	while n.online:
		fahre(); await process_frame
		for i: int in n.players:
			var k: Variant = n.players[i].knoten; if not is_instance_valid(k) or k.letzt.is_empty() or n.modus.art != "frei" or wo != Vector3.INF or k._puffer.size() < 3: continue
			var o: Vector3 = k.ort(); var s2 := 0 if i == 1 else (n.players[i].name as String).right(1).to_int(); var m: Vector2 = kreis(s2, 0.0)[2]; var f := absf(Vector2(o.x, o.z).distance_to(m) - 50.0); if f > 20.0: continue                                        # steht gerade fuer einen anderen Test woanders
			war[i] = int(war.get(i, 0)) + 1; if war[i] < 60: alt[i] = [o, Time.get_ticks_usec()]; continue
			e.fehler = maxf(e.fehler, f); e.mittel += f; e.proben += 1; e.luecke = maxf(e.luecke, k.alter); e.verz = k._warte_verz; if k.st.clutch_kick > .9 and k.st.wheelie_art == "kupplung": e.clutch = true
			e.rauch = maxf(e.rauch, k.letzt.rauch); var dt := (Time.get_ticks_usec() - int(alt[i][1])) * 1e-6; if dt > .004: var weg: float = o.distance_to(alt[i][0]); e.sprung = maxf(e.sprung, weg - 12.0 * dt); alt[i] = [o, Time.get_ticks_usec()]
		if n.modus.art == "wheelie" and n.modus.t > 1.0: ev.wheelie_live.emit(minf(n.modus.t * 8.0, 20.0 + spur * 15.0), 3.0, .6)
		for c: Array in chat_:
			match str(c[1]):
				"stand": e.chat = chat_.map(func(x: Array) -> Array: return [n.name_von(x[0]), x[1]]); e.n = n.players.size(); e.hour = g.state.hour; e.cfg = n.players[1].cfg.bike; e.wetter = n._wetter; e.ping = n.ping(); e.modi = ergeb; e.geholt = p.geholt; schreibe(e)
				"hallo alle": n.chat("Servus von %d [b]<x>" % spur)
		chat_.clear()
	e.ende = meld[-1] if meld.size() else []; e.weg = true; e.offline_leer = n.players.is_empty(); schreibe(e)
func schreibe(e: Dictionary) -> void: var f := FileAccess.open(ordner + "/%s_neu.json" % args.nr, FileAccess.WRITE); f.store_string(JSON.stringify(e)); f.close(); DirAccess.rename_absolute(ordner + "/%s_neu.json" % args.nr, ordner + "/%s.json" % args.nr)
func lies(nr: int) -> Dictionary: var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(ordner + "/%d.json" % nr)) if FileAccess.file_exists(ordner + "/%d.json" % nr) else null; return x if x is Dictionary else {}
func kind(nr: int, code: String) -> int:
	if FileAccess.file_exists(ordner + "/%d.json" % nr): DirAccess.remove_absolute(ordner + "/%d.json" % nr)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://dev/test_netz.gd", "--", "--rolle=fahrer", "--nr=%d" % nr, "--code=" + code, "--ordner=" + ordner]); kinder[pid] = nr; return pid
func stand_holen() -> void:
	for i in [1, 2]: if FileAccess.file_exists(ordner + "/%d.json" % i): DirAccess.remove_absolute(ordner + "/%d.json" % i)
	n._chat_t = 0.0; n.chat("stand"); await bis(4.0, func() -> bool: return not lies(1).is_empty() and (not lies(2).is_empty() or n.players.size() < 3))
func oeffne() -> bool: spur = 0; g.settings.name = "Leitung"; return n.host(PORT) if not n.online else true
func zu_dritt() -> bool:
	oeffne(); if n.players.size() >= 3: return true
	var c := Code.mache("127.0.0.1", n._port); for i in [1, 2]: kind(i, c if i == 1 else "127.0.0.1:%d" % n._port)
	return await bis(60.0, func() -> bool: return n.players.size() >= 3)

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
	var b := Paket.packe(s, {rauch = .7, schild_weg = true, sozia = true}, 123456); var d := Paket.entpacke(b); ok("Groesse", b.size() == Paket.LANG, "%d Byte, %.1f kB/s je Spieler" % [b.size(), b.size() * 25 / 1024.0]); ok("Lage", d.pos.distance_to(s.transform.origin) < .002 and Basis(d.rot).x.distance_to(s.transform.basis.x) < .001); ok("Werte", absf(d.lean - s.lean) < .001 and absf(d.pitch - s.pitch) < .001 and absf(d.velocity.z - 25.0) < .01 and d.gear == 4 and d.wheelie and d.horn and not d.crashed and d.schild_weg and d.sozia and not d.spiegel_weg and d.wheelie_art == "kupplung" and d.clutch_kick == 1.0 and d.trick == "superman" and d.surface == "gravel" and absf(d.rauch - .7) < .01)
	s.velocity = Vector3(NAN, INF, 0); s.lean = NAN; s.transform.origin.x = 1.0; d = Paket.entpacke(Paket.packe(s, {}, 1)); ok("NaN bleibt draussen", d.is_empty() or is_finite(d.lean) and is_finite(d.velocity.x)); var r := RandomNumberGenerator.new(); r.seed = 3; var durch := 0; var t0 := Time.get_ticks_usec()
	for i in 6000:
		var m := PackedByteArray(); m.resize(r.randi_range(0, 90) if i % 3 else Paket.LANG); for k in m.size(): m[k] = r.randi_range(0, 255)
		if m.size() > 1: m[0] = 1 + i % 2; if m[0] == 1: m[1] = 123
		if not Paket.entpacke(m).is_empty() or not Paket.lies_text(m).is_empty(): durch += 1
	ok("6000 Muellpakete abgelehnt", durch <= 3, "%d rutschen durch" % durch); durch = 0
	for i in 3000: var m := b.duplicate(); m[r.randi_range(2, 66)] ^= 1 << r.randi_range(0, 7); if not Paket.entpacke(m).is_empty(): durch += 1
	ok("gekippte Bits fallen auf", durch < 40, str(durch)); ok("zu tief verschachtelt", Paket.lies_text(PackedByteArray([1]) + ("{\"t\":" + "[".repeat(900) + "]".repeat(900) + "}").to_utf8_buffer()).is_empty()); ok("zu lang", Paket.lies_text(Paket.text({t = "x", a = "y".repeat(5000)})).is_empty()); ok("kein Text als t", Paket.lies_text(Paket.text({t = 5})).is_empty())
	var c := Paket.cfg({bike = "schwalbe", parts = {zylinder = "gibtsnicht", auspuff = 7, quatsch = "x", kolben = "zyl_stock"}, colors = {lack = "#12345g", lack2 = "#a0b0c0", finish = "boese"}, kennzeichen = {text = "AH 18", farbe = "pink"}, script = "res://x.gd"}, g); ok("Moped-Daten gesaeubert", c.bike == "schwalbe" and c.parts == g.stock_config("schwalbe").parts and c.colors.lack == g.stock_config("schwalbe").colors.lack and c.colors.lack2 == "#a0b0c0" and not c.has("script") and c.kennzeichen.farbe == "blau", str(c.kennzeichen))
	for x: Variant in [null, 5, [], "x", {}, {bike = 5, parts = [], colors = 7, design = {farbe = {}}, kennzeichen = {text = []}}]: ok("cfg haelt Unsinn aus", Paket.cfg(x, g).has("bike"))
	ok("eigenes Moped kommt durch", Paket.cfg(JSON.parse_string(JSON.stringify(Paket.cfg_raus(g.config()))), g).parts == g.config().parts); ok("Namen", Paket.name_("[b]Ka\u202erl\n<x>" + "z".repeat(99)).length() <= 18 and not Paket.name_("[b]\u202e").contains("[") and Paket.name_("  ") == "Mopedfan" and Paket.name_(5) == "Mopedfan", Paket.name_("[b]Ka\u202erl\n"))
func t_fahrt() -> void:
	ok("Spiel offen", oeffne(), n.my_code()); ok("zu dritt", await zu_dritt(), str(n.players.values().map(func(x: Dictionary) -> String: return x.name))); if n.players.size() < 3: return
	g.state.hour = 22.5; ev.weather_changed.emit("klar"); g.state.weather = "regen"; n._welt_t = 0.0; ok("Moped von Fahrer2", n.players.values().any(func(x: Dictionary) -> bool: return x.cfg.bike == "schwalbe")); var dauer := float(args.get("dauer", "60")); var f := [0.0, 0.0, 0, 0.0]; var b0: int = n.bilanz.bytes_raus; await bis(3.0)
	await bis(dauer, func() -> bool:
		for i: int in n.players: if i != 1: var k: Node3D = n.players[i].knoten; var o: Vector3 = k.ort(); var e := absf(Vector2(o.x, o.z).distance_to(kreis((n.players[i].name as String).right(1).to_int(), 0.0)[2]) - 50.0); f[0] = maxf(f[0], e); f[1] += e; f[2] += 1; f[3] = maxf(f[3], k.alter)
		return false)
	ok("%d s Fahrt beim Gastgeber" % int(dauer), f[0] < .6 and f[2] > 100, "Abweichung max %.3f m, Mittel %.4f m, laengste Luecke %d ms, %.1f kB/s raus" % [f[0], f[1] / maxf(1, f[2]), int(f[3] * 1000), (n.bilanz.bytes_raus - b0) / dauer / 1024.0]); ok("Sozia kommt an", n.players.values().any(func(x: Dictionary) -> bool: return x.knoten != null and x.knoten.letzt.get("sozia", false)))
	n._chat_t = 0.0; n.chat("hallo alle"); g.state.bikes["sr50"] = g.stock_config("sr50"); g.state.current = "sr50"; ev.bike_config_changed.emit(); await bis(2.5); ok("Chat kommt an, ohne Steuerzeichen", chat_.any(func(x: Array) -> bool: return str(x[1]) == "Servus von 1 b/x" or str(x[1]).begins_with("Servus von 1")) and not str(chat_).contains("<"), str(chat_)); await stand_holen()
	for i in [1, 2]:
		var e := lies(i); ok("Fahrer%d dabei" % i, e.get("join", false) and e.get("n", 0) == 3, "nach %d ms" % int(e.get("zeit_join", -1))); ok("Fahrer%d sieht glatte Fahrt" % i, e.get("proben", 0) > 100 and e.fehler < .6 and e.sprung < .8, "Abweichung max %.3f m, Mittel %.4f m, groesster Sprung %.2f m, Luecke %d ms, Verzoegerung %d ms" % [e.get("fehler", 9), e.get("mittel", 9) / maxf(1, e.get("proben", 1)), e.get("sprung", 9), int(e.get("luecke", 9) * 1000), int(e.get("verz", 9) * 1000)]); ok("Fahrer%d Kupplungs-Kick" % i, e.get("clutch", false)); ok("Fahrer%d Uhr und Wetter" % i, absf(e.get("hour", 0) - 22.5) < .2 and e.get("wetter", "") == "regen", "%.2f %s" % [e.get("hour", 0), e.get("wetter", "")]); ok("Fahrer%d sieht neues Moped" % i, e.get("cfg", "") == "sr50"); ok("Fahrer%d zum Gastgeber gesetzt" % i, e.get("geholt", 0) >= 1)
func t_modi() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	await bis(1.0); ok("unbekannter Kurs", not n.starte_modus("rennen", "mars")); ok("Rennen startet", n.starte_modus("rennen", "panorama")); await bis(8.0); ok("laeuft", n.spielt() and n.modus.phase == "lauf"); n.modus.wert(2, {tor = 7, zeit = 1.0}); n.modus.wert(3, {tor = NAN}); n.modus.wert(77, {tor = 0}); await bis(45.0, func() -> bool: return n.modus.phase == "ende"); var st: Array = n.modus._tafel; ok("Rennen fertig, alle im Ziel", st.size() == 3 and st.all(func(x: Array) -> bool: return x[2]), str(st)); ok("Schnellster gewinnt", st.size() == 3 and n.name_von(st[0][0]) == "Fahrer2" and st[0][1] < st[1][1])
	await bis(10.0, func() -> bool: return n.modus.phase == "aus"); ok("Wheelie-Battle startet", n.starte_modus("wheelie")); await bis(14.0); n.modus.wert(2, {m = 9999.0}); n.modus.wert(2, {m = "viel"}); ok("geschummelter Wheelie zaehlt nicht", n.modus.werte[2].m < 100.0, str(n.modus.werte[2].m)); n.modus.t = 179.0; await bis(4.0, func() -> bool: return n.modus.phase == "ende"); st = n.modus._tafel; ok("Sieger stimmt", st.size() == 3 and n.name_von(st[0][0]) == "Fahrer2" and absf(st[0][1] - 50.0) < 1.0, str(st))
	await bis(10.0, func() -> bool: return n.modus.phase == "aus"); ok("Fangen startet", n.starte_modus("fangen")); await bis(7.0); var f0: int = n.modus.faenger; n.modus.faenger = 2; n.modus._sperre = 0.0; await bis(2.0, func() -> bool: wo = n.ort_von(2); return n.modus.faenger == 1); ok("Beruehrung gibt die Rolle weiter", n.modus.faenger == 1, "erst %d" % f0); wo = Vector3.INF; n.beende_modus(); await bis(1.0); ok("abgebrochen", not n.spielt()); await stand_holen(); var e := lies(1); ok("Mitspieler hat alle Ergebnisse", e.get("modi", []).size() >= 3, str(e.get("modi")))
func t_abbruch() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	var opfer: int = kinder.find_key(2); var t := Time.get_ticks_msec(); meld.clear(); OS.kill(opfer); var weg := await bis(14.0, func() -> bool: return n.players.size() == 2); ok("Absturz eines Mitspielers faellt auf", weg, "nach %.1f s, „%s“" % [(Time.get_ticks_msec() - t) * .001, meld[-1][0] if meld.size() else ""]); ok("andere fahren weiter", n.players.values().any(func(x: Dictionary) -> bool: return x.name == "Fahrer1" and x.knoten.alter < .5)); kinder.erase(opfer)
	kind(2, Code.mache("127.0.0.1", n._port)); ok("wieder einsteigen geht", await bis(40.0, func() -> bool: return n.players.size() == 3))
func roh(tu: Callable, sek := 4.0) -> Dictionary:                                                    ## fremder Client ohne net.gd
	var c := ENetMultiplayerPeer.new(); c.create_client("127.0.0.1", n._port); var e := {da = false, antwort = {}, getrennt = false, n = 0}; var ende := Time.get_ticks_msec() + int(sek * 1000.0); c.peer_disconnected.connect(func(_i: int) -> void: e.getrennt = true)
	while Time.get_ticks_msec() < ende and not e.getrennt:
		c.poll(); if c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: e.da = true; c.set_target_peer(1); tu.call(c, e.n); e.n += 1
		while c.get_available_packet_count() > 0: var d := Paket.lies_text(c.get_packet()); if not d.is_empty(): e.antwort = d
		fahre(); await process_frame
	c.close(); await bis(.3); return e
func t_version() -> void:
	oeffne(); var vor: int = n.players.size(); var e := await roh(func(c: ENetMultiplayerPeer, i: int) -> void: if i == 0: c.put_packet(Paket.text({t = "hallo", v = 99, name = "Alt"}))); ok("falsche Version wird abgelehnt", e.antwort.get("t") == "nein" and "version" in str(e.antwort.get("grund")) and e.getrennt, str(e.antwort.get("grund"))); ok("nicht aufgenommen", n.players.size() == vor); e = await roh(_stumm, 8.0); ok("Schweiger fliegt raus", e.getrennt, str(e.antwort.get("grund")))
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
	oeffne(); var vor: int = n.players.size(); _r.seed = 5; var e := await roh(_zufall); ok("Muell fliegt raus", e.getrennt, "nach %d Paketen" % e.n); var b := await roh(_stumm, 2.0); ok("und bleibt eine Minute gesperrt", b.getrennt or not b.da); n._bann.clear()
	e = await roh(_flut); ok("Flut wird gestoppt", e.getrennt, "nach %d Bildern" % e.n); n._bann.clear(); e = await roh(_riese); ok("Riesenpaket fliegt raus", e.getrennt); n._bann.clear()
	e = await roh(_schraeg, 5.0); ok("schraege Nachrichten stoeren nicht", e.antwort.size() > 0 and not e.getrennt); ok("alle anderen noch da", n.players.size() == vor, "%d Leute, %d mal Muell gezaehlt" % [n.players.size(), n.bilanz.muell])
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
	ok("Namen eindeutig", namen.size() == n.MAX); for x: Dictionary in l: x.c.close()
	await bis(1.0); ok("wieder Platz", await bis(12.0, func() -> bool: return n.players.size() == n.MAX - frei))
func t_lan() -> void:
	oeffne(); var s: Node = load("res://scripts/net/lan.gd").new(); root.add_child(s); var gef := []; await bis(5.0, func() -> bool: gef.clear(); gef.append_array(s.spiele().filter(func(x: Dictionary) -> bool: return x.port == n._port)); return gef.size() > 0); ok("im LAN gefunden", gef.size() == 1 and gef[0].name == "Leitung" and gef[0].passt and Code.lies(gef[0].code).port == n._port, str(gef)); s.queue_free(); ok("Codes fuer alle Netze", n.codes().size() >= 1, str(n.codes()))
func t_ende() -> void:
	var da := await zu_dritt(); n.leave(); ok("offline leer", n.players.is_empty() and not n.online and n.my_code() == ""); if da: await bis(12.0, func() -> bool: return lies(1).get("weg", false) and lies(2).get("weg", false)); ok("Mitspieler erfahren es", lies(1).get("weg", false) and lies(1).get("offline_leer", false) and "beendet" in str(lies(1).get("ende")), str(lies(1).get("ende")))
	meld.clear(); var t := Time.get_ticks_msec(); var r: bool = await n.join("127.0.0.1:24999"); ok("niemand da", not r and not n.online, "%.1f s: %s" % [(Time.get_ticks_msec() - t) * .001, meld[-1][0]]); r = await n.join("QUATSCH"); ok("falscher Code", not r, meld[-1][0]); ok("danach wieder aufmachen", n.host(PORT))
