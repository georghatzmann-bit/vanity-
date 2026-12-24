extends SceneTree
## Pruefstand fuer den Mehrspieler (ohne Grafik, mehrere Prozesse). Aufruf:
##   cd game && godot --headless --path . --script res://dev/test_netz.gd -- [--only=code,paket,fahrt,...] [--dauer=60] [--laut]
## Teile: code paket serie puffer fahrt regeln modi abbruch version muell voll lan ende      Der Test startet selbst zwei weitere Godot-Prozesse als Mitspieler.
## dauer: --only=dauer --minuten=10 [--tor=25575]   langer Lauf zu dritt, alle 8 s eine andere Regel. --tor = Fahrer2 kommt ueber einen anderen Port herein (dort kann eine kuenstlich schlechte Leitung stehen)
## puffer: schlechte Leitung nachgestellt (--laufzeit=150 --schwank=40 --verlust=3); --mitfahrer=/pfad/alt.gd misst eine andere Fassung von mitfahrer.gd zum Vergleich
const Code := preload("res://scripts/net/code.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const Regeln := preload("res://scripts/net/regeln.gd")
class Puppe extends Node3D:
	var st: RefCounted = Zustand.new(); var remote := false; var geholt := 0
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; geholt += 1
	func set_input_enabled(_b: bool) -> void: pass
var g: Node; var ev: Node; var geo: Node; var n: Node; var p: Puppe; var args := {}; var fails := 0; var checks := 0; var meld := []; var ordner := ""; var kinder := {}; var chat_ := []; var toast_ := []
const PORT := 24755
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); geo = root.get_node("Geo"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; ev.net_status.connect(func(t: String, o: bool) -> void: meld.append([t, o])); Engine.max_fps = 60
	p = Puppe.new(); root.add_child(p); g.player = p; p.st.engine_on = true; p.st.rpm = 5000.0; n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.jung_s = 2.0; root.add_child(n); n.chat_neu.connect(func(i: int, t: String) -> void: chat_.append([i, t])); ev.toast.connect(func(a: String, b: String, _k: String) -> void: toast_.append([a, b]))
	physics_frame.connect(fahre)                                                                   # im Physiktakt, genau wie das echte Moped
	ordner = args.get("ordner", OS.get_user_data_dir() + "/netztest"); DirAccess.make_dir_recursive_absolute(ordner)
	if args.has("rolle"): await _mitspieler(); quit(0); return
	for t: String in (Array(str(args.only).split(",")) if args.has("only") else ["code", "paket", "serie", "puffer", "fahrt", "regeln", "modi", "abbruch", "version", "muell", "voll", "lan", "ende"]): var z := Time.get_ticks_msec(); print("\n== ", t); await call("t_" + t); print("   (%d ms)" % (Time.get_ticks_msec() - z))
	n.leave(); for k: int in kinder: if OS.is_process_running(k): OS.kill(k)
	for f in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + f)
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(name: String, cond: bool, info := "") -> void:
	checks += 1; if not cond: fails += 1
	if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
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
			e.verz = k._warte_verz; e.rauch = maxf(e.rauch, k.letzt.rauch); if k.st.clutch_kick > .9 and k.st.wheelie_art == "kupplung": e.clutch = true
		if n.modus.art == "wheelie" and n.modus.t > 1.0: ev.wheelie_live.emit(minf(n.modus.t * 8.0, 20.0 + spur * 15.0), 3.0, .6)
		for c: Array in chat_:
			match str(c[1]):
				"haenger": if spur == 1: OS.delay_msec(1500)                                             # dieses Spiel steht 1,5 s ganz still, wie beim Nachladen auf einem langsamen Rechner
				"stand": e.auge = auge.raus(); e.chat = chat_.map(func(x: Array) -> Array: return [n.name_von(x[0]), x[1]]); e.n = n.players.size(); e.hour = g.state.hour; e.cfg = n.players[1].cfg.bike; e.wetter = n._wetter; e.ping = n.ping(); e.modi = ergeb; e.geholt = p.geholt; e.regeln = g.runden_regeln; e.runde = n.runde; e.fremd = g.fremde_runde(); e.darf = g.setze_regel("polizei", "aus"); e.gilt = g.regel("polizei"); e.hilfe = g.regel("assist"); e.toast = toast_.duplicate(); schreibe(e)
				"hallo alle": n.chat("Servus von %d [b]<x>" % spur)
		chat_.clear()
	e.ende = meld[-1] if meld.size() else []; await process_frame; e.weg = true; e.gilt = g.regel("polizei"); e.hilfe = g.regel("assist"); e.leer = g.runden_regeln.is_empty(); e.hour = g.state.hour; e.weather = g.state.weather; e.set_polizei = g.settings.polizei; e.offline_leer = n.players.is_empty(); schreibe(e)
## Sieht den anderen beim Fahren zu: Abweichung vom Kreis, Schritt je Bild gegen das erlaubte Tempo (12 m/s, die Abspieluhr darf 10 % schneller laufen), Rueckwaertsfahren, laengste Paketluecke und das laengste eigene Bild (daran erkennt man einen ueberlasteten Rechner)
class Auge:
	var fehler := 0.0; var mittel := 0.0; var sprung := 0.0; var rueck := 0; var luecke := 0.0; var bild := 0.0; var proben := 0; var alt := {}; var war := {}; var _z := 0; var _gut := 0.0; var _gut_n := 0
	func schau(n: Node) -> void:
		var j := Time.get_ticks_usec(); var dt := (j - _z) * 1e-6; if _z > 0: bild = maxf(bild, dt)
		_z = j; _gut_n -= 1; if dt > .35 and dt < 60.0: _gut = 12.0 * 1.1 * dt; _gut_n = 3                 # stand dieses Spiel selbst, darf die Welt danach einmal nachruecken
		elif _gut_n <= 0: _gut = 0.0
		for i: int in n.players:
			var k: Variant = n.players[i].knoten; if not is_instance_valid(k) or k.letzt.is_empty() or k._puffer.size() < 2: continue
			var o: Vector3 = k.ort(); var m := Vector2(300 + (0 if i == 1 else (n.players[i].name as String).right(1).to_int()) * 200, 1000); var f := absf(Vector2(o.x, o.z).distance_to(m) - 50.0); if f > 20.0: alt.erase(i); continue          # steht gerade fuer einen anderen Test woanders
			war[i] = int(war.get(i, 0)) + 1; if war[i] < 60 or not alt.has(i): alt[i] = [o, j]; continue
			var weg_ := o - (alt[i][0] as Vector3); var d := (j - int(alt[i][1])) * 1e-6; alt[i] = [o, j]; fehler = maxf(fehler, f); mittel += f; proben += 1; luecke = maxf(luecke, k.alter); sprung = maxf(sprung, weg_.length() - 12.0 * 1.1 * d - _gut); if weg_.dot(-k.st.transform.basis.z) < -.002: rueck += 1
	func gut() -> bool: return proben > 100 and fehler < .6 and sprung < .8 and rueck == 0
	func text() -> String: return "Abweichung max %.3f m, Mittel %.4f m, groesster Sprung %.2f m, rueckwaerts %d mal, Luecke %d ms, laengstes eigenes Bild %d ms" % [fehler, mittel / maxf(1, proben), sprung, rueck, int(luecke * 1000), int(bild * 1000)]
	func raus() -> Dictionary: return {gut = gut(), text = text()}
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
	var c := Code.mache("127.0.0.1", n._port); for i in [1, 2]: kind(i, c if i == 1 else "127.0.0.1:%s" % args.get("tor", str(n._port)))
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
	var b := Paket.packe(s, {rauch = .7, schild_weg = true, blinker_weg = true}, 123456); var d := Paket.entpacke(b); ok("Groesse", b.size() == Paket.LANG, "%d Byte, %.1f kB/s je Spieler" % [b.size(), b.size() * 25 / 1024.0]); ok("Lage", d.pos.distance_to(s.transform.origin) < .002 and Basis(d.rot).x.distance_to(s.transform.basis.x) < .001); ok("Werte", absf(d.lean - s.lean) < .001 and absf(d.pitch - s.pitch) < .001 and absf(d.velocity.z - 25.0) < .01 and d.gear == 4 and d.wheelie and d.horn and not d.crashed and d.schild_weg and d.blinker_weg and not d.spiegel_weg and d.wheelie_art == "kupplung" and d.clutch_kick == 1.0 and d.trick == "superman" and d.surface == "gravel" and absf(d.rauch - .7) < .01)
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
	var c: Dictionary = g.stock_config("s51"); c.colors.lack = "#123456"; c.parts.extra = "ext_rakete"; for q: Dictionary in g.catalog.parts: if q.slot == "zylinder" and q.level > 0 and q.fits.has("s51"): c.parts.zylinder = q.id; break
	var vor := c.duplicate(true); var a := Regeln.erlaubt(c, {tuning = "serie", nitro = true}); ok("Nur Serie: alle Teile Serie, Farbe bleibt", a.parts == g.stock_config("s51").parts and a.colors.lack == "#123456"); var b := Regeln.erlaubt(c, {tuning = "alles", nitro = false}); ok("Ohne Nitro: nur die Rakete fehlt", b.parts.extra == g.stock_config("s51").parts.extra and b.parts.zylinder == c.parts.zylinder); ok("Spielstand unberuehrt", c == vor); ok("alles erlaubt = nichts geaendert", is_same(Regeln.erlaubt(c, {tuning = "alles", nitro = true}), c))
	var h := {polizei = "hart", traffic = 1.0, nitro = false}; var gut := Regeln.pruefe(h); ok("Regeln gelesen", gut.polizei == "hart" and gut.traffic == 1.0 and gut.nitro == false and gut.size() == g.REGELN.size())
	for x: Variant in [null, 7, [], "x", {polizei = 5, traffic = "viel", nitro = 1, wetter = "schnee", assist_max = NAN, tageszeit = [], boese = "res://x"}, {traffic = 99.0, assist_max = -3}, {zeitraffer = 1e30}]: var e := Regeln.pruefe(x, gut); ok("kaputte Regeln: " + str(x).left(20), e.size() == g.REGELN.size() and e.polizei == "hart" and e.wetter in g.WERTE.wetter and e.traffic >= 0.0 and e.traffic <= 1.0 and e.assist_max >= 0.0 and e.assist_max <= 1.0 and e.zeitraffer <= 600.0 and e.nitro is bool)
	for v: String in Regeln.VORLAGEN: ok("Vorlage " + v, Regeln.vorlage_von(Regeln.pruefe(Regeln.VORLAGEN[v].regeln)) == v)
	for f: Array in Regeln.FELDER: for o: Array in f[2]: ok("Name %s %s" % [f[0], o[0]], Regeln.wert_name(f[0], o[0]) == o[1])
	ok("Zwischenwert nimmt den naechsten Namen", Regeln.wert_name("traffic", .5) == "Wenig" and Regeln.wert_name("traffic", .6) == "Normal"); ok("Unterschied", str(Regeln.unterschied(gut, Regeln.pruefe({polizei = "aus"}, gut))) == str([["Polizei", "Aus"]])); var ru := Regeln.runde_pruefe({name = "[b]Kö\nnig<" + "z".repeat(80), max = 99, privat = "ja"}); ok("Runde gesaeubert", ru.max == 8 and ru.privat == false and ru.name.length() <= 24 and not ru.name.contains("["), str(ru))
## Weg des Senders zur Zeit t (ms): Stadtfahrt mit Kurven, Bremsen und Vollgas
static func weg(t: float) -> Array:
	var s := t * .001; var bogen := 11.0 * s + 9.0 * sin(s * .6) / .6; var v := 11.0 + 9.0 * cos(s * .6); var w := sin(bogen * .02) * 1.2; var q := Vector2.ZERO; var n_ := int(bogen / 5.0)
	q = Vector2(bogen, 40.0 * sin(bogen * .02)); var d := Vector2(1.0, .8 * cos(bogen * .02)); return [q, d.normalized(), v * d.length(), w, n_]
## BEWEGUNGSPUFFER mit gerechneter Uhr: Bilder, Pakete und Leitung laufen in einer eigenen Zeit, nicht in der des Rechners. Das Ergebnis ist darum auf jedem Rechner gleich, auch unter Vollast. In mitfahrer.gd wird dafuer nur die Uhr getauscht
##   ruckt = Pakete kommen stossweise, alle 15 bis 130 ms ein Schwung · lahm = der Absender schafft seine Physik nicht: alle 0,7 s kommt er 130 ms lang nur ein Drittel so weit, wie sein Tempo sagt. Er wird wirklich um bis zu 17 m/s langsamer, nur schwingen darf es nicht
##   selbst = der eigene Rechner ruckelt: Bilder von 12 bis 45 ms, jedes 60. haengt 70 bis 300 ms (Godot laesst dann Zeit aus) · haengt = der Absender steht alle 5 s fuer 1,2 s ganz · loch, langloch = alle 5 s kommt 0,4 s oder 1 s lang nichts an
const PUFFER := {"": [.30, 1.2, 2.5], "ruckt": [.30, 1.2, 2.5], "lahm": [.80, 13.0, 18.0], "selbst": [.40, 2.0, 5.0], "haengt": [.30, 2.0, 4.0], "loch": [.30, 2.0, 7.0], "langloch": [.60, 6.0, 9.0]}          ## Fall -> Temposprung im Mittel, 99 % darunter, groesster (m/s)
const FALL := {"": "", "ruckt": ", Absender ruckelt", "lahm": ", Absender in Zeitlupe", "selbst": ", eigener Rechner ruckelt", "haengt": ", Absender haengt 1,2 s", "loch": ", Funkloch 0,4 s", "langloch": ", Funkloch 1 s"}
func t_puffer() -> void:
	for f: String in PUFFER: if not args.has("fall") or args.fall == (f if f != "" else "glatt"): _puffer_lauf(f)
## Im langen Funkloch faehrt der andere geradeaus weiter, weil niemand seine Kurve kennt: darum darf er dort bis 1,2 m neben der Spur sein
func _puffer_lauf(fall: String) -> void:
	var lz := float(args.get("laufzeit", "150")); var sw := float(args.get("schwank", "40")); var ve := float(args.get("verlust", "3")); var dauer := float(args.get("dauer", "120")) * 1000.0
	var S := GDScript.new(); var q: String = FileAccess.get_file_as_string(args.get("mitfahrer", "res://scripts/net/mitfahrer.gd")); var uhren := q.count("Time.get_ticks_usec() * .001"); S.source_code = q.replace("Time.get_ticks_usec() * .001", "probe_ms") + "\nvar probe_ms := 0.0\n"; ok("Uhr getauscht" + FALL[fall], uhren == 2 and not S.source_code.contains("Time.get_ticks") and S.reload() == OK)
	var k: Node3D = S.new(); root.add_child(k); k.set_process(false); k.setup(2, "Probe", Color.RED, g.stock_config("s51")); var r := RandomNumberGenerator.new(); r.seed = int(args.get("saat", "11")); var post := []; var naechst := 0.0; var st := Zustand.new(); var alt := Vector3.INF; var j := 0.0; var schub := 0.0; var letzte_an := 0.0
	var weniger := 0.0; var rueck := 0; var ruck := []; var alt_v := -1.0; var hinten := []; var vmax := 0.0; var ab := 0.0; var bild := 0
	while j < dauer:
		var echt := 1000.0 / 60.0; bild += 1                                                            # ein Bild: so lange dauert es, und das sagt Godot dem Spiel davon
		if fall == "selbst": echt = r.randf_range(70.0, 300.0) if bild % 60 == 0 else r.randf_range(12.0, 45.0)
		j += echt; var dt := minf(echt, 4000.0 / 60.0) * .001; k.probe_ms = j + r.randf_range(-1.5, 1.5)
		if fall == "ruckt" and j > schub: schub = j + r.randf_range(15.0, 130.0)
		while naechst <= j:                                                                             # Paket losschicken
			var stempel := naechst; var an := naechst; if fall == "lahm" and fmod(naechst, 700.0) < 130.0: weniger += 22.0
			if fall == "haengt" and fmod(naechst, 5000.0) < 1200.0 and naechst > 5000.0:                 # der Rechner steht: danach zwei Pakete mit altem Stempel, dann geht es an derselben Stelle weiter
				var h := fmod(naechst, 5000.0); if h > 67.0: weniger += 1000.0 / 30.0; naechst += 1000.0 / 30.0; continue
				an = naechst - h + 1200.0
			var a := weg(stempel - weniger); st.transform = Transform3D(Basis(Vector3.UP, atan2(-a[1].x, -a[1].y)), Vector3(a[0].x, 500, a[0].y)); st.velocity = Vector3(a[1].x, 0, a[1].y) * a[2]; st.speed = a[2]
			if r.randf() * 100.0 >= ve and not (fall.ends_with("loch") and fmod(naechst, 5000.0) < (400.0 if fall == "loch" else 1000.0)): an = maxf(an, schub) + lz + r.randf_range(-sw, sw); if an > letzte_an: letzte_an = an; post.append([an, Paket.packe(st, {}, int(stempel))])          # ueberholte Pakete wirft ENet weg
			naechst += 1000.0 / 30.0
		while post.size() and post[0][0] <= j: k.paket(Paket.entpacke(post.pop_front()[1]))
		k._process(dt); var o: Vector3 = k.st.transform.origin; var d := o - alt; alt = o; if j < 4000.0: continue
		var v := Vector2(d.x, d.z).length() / (echt * .001); if d.dot(-k.st.transform.basis.z) < -.002: rueck += 1
		if alt_v >= 0.0: ruck.append(absf(v - alt_v))
		alt_v = v; vmax = maxf(vmax, v - k.letzt.velocity.length()); var sch := .8 * cos(o.x * .02); ab = maxf(ab, absf(o.z - 40.0 * sin(o.x * .02)) / sqrt(1.0 + sch * sch))
		var u := j - weniger - 2500.0; var w := j - weniger + 500.0                                      # wie weit hinterher: wann war der Absender an dieser Stelle
		for i in 14:
			var m := (u + w) * .5
			if (weg(m)[0] as Vector2).x < o.x: u = m
			else: w = m
		hinten.append(j - weniger - u)
		if args.has("spur") and ruck.size() and ruck[-1] > float(args.spur): print("   %.0f ms: Tempo %.1f, Sprung %.1f, Rest %.2f, rollt %s, Paket vor %.0f ms, Uhr %.0f vor dem letzten, Bild %.0f" % [j, v, ruck[-1], k._rest.length(), k._gerollt, k.alter * 1000.0, float(k._puffer[-1].zeit) - k._uhr, echt])
	ruck.sort(); hinten.sort(); var mit: float = ruck.reduce(func(x: float, y: float) -> float: return x + y, 0.0) / ruck.size(); var p99: float = ruck[int(ruck.size() * .99)]; var g_: Array = PUFFER[fall]
	ok("schlechte Leitung %d ms +-%d, %d %% Verlust: faehrt gleichmaessig%s" % [lz, sw, ve, FALL[fall]], rueck == 0 and mit < g_[0] and p99 < g_[1] and ruck[-1] < g_[2] and ab < (1.2 if fall == "langloch" else .5) and vmax < 22.0, "Temposprung von Bild zu Bild: Mittel %.2f, 99 %% unter %.2f, groesster %.2f m/s · rueckwaerts %d mal · neben der Spur max %.2f m · hoechstens %.0f m/s schneller als der andere wirklich · %d ms hinterher" % [mit, p99, ruck[-1], rueck, ab, vmax, hinten[hinten.size() / 2]]); k.queue_free()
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
	ok("Gastgeber darf, eigene Einstellung bleibt", g.setze_regel("polizei", "hart") and g.regel("polizei") == "hart" and g.settings.polizei != "hart" and not g.fremde_runde()); for k: Array in [["traffic", .35], ["assist_max", .6], ["wetter", "regen"], ["tageszeit", "nacht"], ["nitro", false], ["tuning", "serie"], ["stoss", false]]: g.setze_regel(k[0], k[1])
	await bis(2.0); await stand_holen()
	for i in [1, 2]:
		var e := lies(i); var q: Dictionary = e.get("regeln", {}); ok("Fahrer%d hat die Regeln" % i, q.get("polizei") == "hart" and absf(float(q.get("traffic", 9)) - .35) < .01 and q.get("wetter") == "regen" and q.get("tageszeit") == "nacht" and q.get("nitro") == false and q.get("tuning") == "serie" and q.get("stoss") == false, str(e.get("toast", []).slice(-2))); ok("Fahrer%d kann nichts aendern" % i, e.get("darf") == false and e.get("fremd") == true and e.get("gilt") == "hart" and absf(float(e.get("hilfe", 9)) - .6) < .01); ok("Fahrer%d Nacht und Regen" % i, absf(float(e.get("hour", 0)) - 23.0) < .3 and e.get("wetter") == "regen", "%.2f %s" % [e.get("hour", 0), e.get("wetter", "")])
	ok("Moped von Fahrer2 ist jetzt Serie", n.players.values().all(func(x: Dictionary) -> bool: return x.cfg.parts == g.stock_config(x.cfg.bike).parts)); var vor: Dictionary = g.runden_regeln.duplicate(); var e2 := await roh(func(c: ENetMultiplayerPeer, i: int) -> void:
		if i == 0: c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = "Schlau"}))
		if i in [30, 50, 70]: c.put_packet(Paket.text({t = "regeln", regeln = {polizei = "aus"}})), 3.0); ok("Regeln von einem Mitspieler zaehlen nicht", g.runden_regeln == vor and e2.da)
	n.setze_runde_("max", 3); await bis(.6); e2 = await roh(func(c: ENetMultiplayerPeer, i: int) -> void: if i == 0: c.put_packet(Paket.text({t = "hallo", v = Paket.PROTO, name = "Vierter"})), 3.0); ok("Runde fuer 3: der vierte bekommt eine Absage", e2.antwort.get("t") == "nein" and "voll" in str(e2.antwort.get("grund")), str(e2.antwort.get("grund"))); n.setze_runde_("max", 8)
	var nr: int = n.players.keys().filter(func(i: int) -> bool: return n.players[i].name == "Fahrer2")[0]; n.wirf_raus(nr); await bis(6.0, func() -> bool: return lies(2).get("weg", false)); var w := lies(2); ok("Herausgenommen: eigene Einstellungen, Uhr und Wetter sind zurueck", w.get("weg", false) and w.get("leer", false) and w.get("gilt") == "locker" and w.get("set_polizei") == "locker" and absf(float(w.get("hilfe", 0)) - 1.0) < .01 and absf(float(w.get("hour", 0)) - 9.25) < .1 and w.get("weather") == "wolkig", "%s · %s Uhr, %s" % [w.get("ende"), w.get("hour"), w.get("weather")])
	kind(2, Code.mache("127.0.0.1", n._port)); ok("wieder dabei", await bis(40.0, func() -> bool: return n.players.size() == 3)); for k: String in Regeln.VORLAGEN.normal.regeln: g.setze_regel(k, Regeln.VORLAGEN.normal.regeln[k])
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
func t_abbruch() -> void:
	if not await zu_dritt(): ok("zu dritt", false); return
	var opfer: int = kinder.keys().filter(func(k: int) -> bool: return kinder[k] == 2)[-1];          # der neueste: "regeln" hat Fahrer2 schon einmal neu gestartet
	var t := Time.get_ticks_msec(); meld.clear(); OS.kill(opfer); var weg := await bis(22.0, func() -> bool: return n.players.size() == 2); ok("Absturz eines Mitspielers faellt auf", weg, "nach %.1f s, „%s“" % [(Time.get_ticks_msec() - t) * .001, meld[-1][0] if meld.size() else ""]); ok("andere fahren weiter", n.players.values().any(func(x: Dictionary) -> bool: return x.name == "Fahrer1" and x.knoten.alter < .5)); kinder.erase(opfer)
	kind(2, Code.mache("127.0.0.1", n._port)); ok("wieder einsteigen geht", await bis(40.0, func() -> bool: return n.players.size() == 3))
func roh(tu: Callable, sek := 4.0) -> Dictionary:                                                    ## fremder Client ohne net.gd
	var c := ENetMultiplayerPeer.new(); c.create_client("127.0.0.1", n._port); var e := {da = false, antwort = {}, getrennt = false, n = 0}; var ende := Time.get_ticks_msec() + int(sek * 1000.0); c.peer_disconnected.connect(func(_i: int) -> void: e.getrennt = true)
	while Time.get_ticks_msec() < ende and not e.getrennt:
		c.poll(); if c.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED: e.da = true; c.set_target_peer(1); tu.call(c, e.n); e.n += 1
		while c.get_available_packet_count() > 0: var d := Paket.lies_text(c.get_packet()); if not d.is_empty(): e.antwort = d
		await process_frame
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
	oeffne(); var s: Node = load("res://scripts/net/lan.gd").new(); root.add_child(s); var gef := []; await bis(5.0, func() -> bool: gef.clear(); gef.append_array(s.spiele().filter(func(x: Dictionary) -> bool: return x.port == n._port)); return gef.size() > 0); ok("im LAN gefunden", gef.size() == 1 and gef[0].name == "Leitung" and gef[0].passt and Code.lies(gef[0].code).port == n._port, str(gef))
	n.setze_runde_("privat", true); ok("Nur mit Code: nicht mehr in der Liste", await bis(12.0, func() -> bool: return s.spiele().filter(func(x: Dictionary) -> bool: return x.port == n._port).is_empty())); n.setze_runde_("privat", false); ok("wieder in der Liste", await bis(8.0, func() -> bool: return s.spiele().any(func(x: Dictionary) -> bool: return x.port == n._port))); s.queue_free(); ok("Codes fuer alle Netze", n.codes().size() >= 1, str(n.codes()))
func t_ende() -> void:
	var da := await zu_dritt(); n.leave(); ok("offline leer", n.players.is_empty() and not n.online and n.my_code() == ""); if da: await bis(12.0, func() -> bool: return lies(1).get("weg", false) and lies(2).get("weg", false)); ok("Gastgeber hat seine eigenen Regeln zurueck", g.runden_regeln.is_empty()); ok("Mitspieler erfahren es", lies(1).get("weg", false) and lies(1).get("offline_leer", false) and "beendet" in str(lies(1).get("ende")), str(lies(1).get("ende")))
	meld.clear(); var t := Time.get_ticks_msec(); var r: bool = await n.join("127.0.0.1:24999"); ok("niemand da", not r and not n.online, "%.1f s: %s" % [(Time.get_ticks_msec() - t) * .001, meld[-1][0]]); r = await n.join("QUATSCH"); ok("falscher Code", not r, meld[-1][0]); ok("danach wieder aufmachen", n.host(PORT))
