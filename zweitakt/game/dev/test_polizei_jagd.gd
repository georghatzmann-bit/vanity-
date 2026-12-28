extends SceneTree
## VERFOLGUNGSJAGDEN MESSEN: ein nachgemachter Fluechtender (test_polizei_fluechtling.gd, echte Tasten, 200 ms) haut im echten Ort vor der Streife ab. Ohne Bild. Aufruf:
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_polizei_jagd.gd -- [--jagden=6] [--koennen=anfaenger,gut,koenner] [--haerte=normal] [--saat=1] [--moped=s51] [--uhr=15] [--dichte=0.5] [--laut] [--grenze=600] [--dienst=echt: ein Wagen wie im Spiel] [--aus=datei.jsonl: je Jagd eine Zeile anhaengen] [--spur=NR: zweimal je Sekunde alles ueber diesen Wagen]
## Je Jagd eine Zeile, am Ende Tabelle: Dauer, Entkommen, Stufe, Abstand, haengende Streifen, Streifen in Haeusern/Autos, Spruenge in Sicht, Rechenzeit.
const Mensch := preload("res://dev/test_polizei_fluechtling.gd")
const AUSBAU := preload("res://dev/test_physik.gd").SETS
## Startorte (x, z) und wohin er schaut
const START := [[8, 890, 0, 804], [-93, 509, -60, 620], [-310, 889, -200, 960], [334, 640, 280, 600], [509, 877, 420, 915], [-458, 610, -420, 680], [59, 1127, 120, 1080], [-160, 757, -170, 800], [-220, 1126, -270, 1095], [233, 745, 190, 770], [8, 449, 80, 470], [-566, 245, -480, 270], [262, 945, 200, 942], [444, 704, 400, 670], [-198, 750, -205, 700], [591, 806, 560, 780], [-36, 852, -30, 900], [167, 448, 120, 455], [-376, 752, -340, 830], [241, 1004, 180, 1040]]
var a := {}; var game: Node; var geo: Node; var ev: Node; var welt: Node3D; var leben: Node3D; var pol: Node3D; var b: RigidBody3D; var kam: Camera3D
var zeilen: Array = []; var kasten := PhysicsShapeQueryParameters3D.new(); var funk: Array = []; var ende_grund := ""

func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); geo = root.get_node("Geo"); ev = root.get_node("Events"); game.fluechtig = true; game.settings = game.default_settings(); game.settings.pannen = false; game.settings.verschleiss = "aus"; game.settings.polizei = str(a.get("haerte", "normal")); game.settings.traffic = float(a.get("dichte", 0.5)); game.settings.assist = 0.6
	load("res://scripts/core/input_setup.gd").setup(); game.start_new(); game.fluechtig = true; game.state.hour = float(a.get("uhr", 15.0)); game.in_menu = false
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); await welt.build(["ground", "buildings", "landmarks", "props"]); welt.sys.ground.load_all_collision()
	kam = Camera3D.new(); kam.fov = 70.0; root.add_child(kam); kam.current = true; kam.global_position = Vector3(0, 60, 900)
	leben = load("res://scripts/life/life.gd").new(); leben.name = "life"; leben.nur = ["parkend", "police"]; leben.bilder = false; welt.add_child(leben); await leben.build(welt); welt.sys.life = leben; pol = leben.police
	if pol.get("dienst") and a.get("dienst") == "echt": pol.dienst.start()          # wie im Spiel: EIN Wagen im Dienst, die anderen stehen auf der Wache
	elif pol.get("dienst"): pol.dienst.dauernd()          # seit 0.2.2 faehrt im Spiel nur ab und zu eine Streife (police_dienst.gd). Hier zaehlen die Jagden, also zwei Wagen dauernd unterwegs
	ev.time_changed.emit(float(game.state.hour)); ev.say.connect(func(w: String, t: String, _s: float) -> void: funk.append(w + ": " + t); if a.has("laut"): print("        ", w, ": ", t))
	if a.has("laut"): ev.toast.connect(func(t: String, x: String, _k: String) -> void: print("        [", t, "] ", x))
	var bo := BoxShape3D.new(); bo.size = Vector3(1.70, .9, 4.4); kasten.shape = bo; kasten.collision_mask = 2
	if pol.has_method("dev_an"): pol.dev_an()
	b = load("res://scripts/bike/bike.gd").new(); b.set_meta("no_rider", true); root.add_child(b)
	var saat := int(a.get("saat", 1)); var kn := str(a.get("koennen", "anfaenger,gut,koenner")).split(","); var mo := str(a.get("moped", "s51,s51+siebz,eride")).split(",")
	for i in int(a.get("jagden", 6)):
		var n := saat + i; await _jagd(n, kn[i % kn.size()], mo[(n / kn.size()) % mo.size()])
	_tabelle(); quit()

func _moped(m: String) -> void:
	var teil := m.split("+"); var c: Dictionary = game.stock_config(teil[0])
	if teil.size() > 1: for id: String in AUSBAU[teil[1]]: if not game.part(id).is_empty(): c.parts[game.part(id).slot] = id
	game.state.current = teil[0]; if not game.state.bikes.has(teil[0]): game.state.bikes[teil[0]] = c
	b.setup(c); b.assist = 0.6; b.motor.auto = true; game.player = b; b.drive = {}

func _jagd(n: int, koennen: String, moped: String) -> void:
	seed(n * 7919 + 13); _moped(moped); funk.clear(); var o: Array = START[n % START.size()]; var q := Vector2(o[0], o[1]); var h := (Vector2(o[2], o[3]) - q).normalized()
	if pol.phase != 0: pol._ende()
	if pol.has_method("vergessen"): pol.vergessen()
	if a.get("dienst") == "echt":
		if pol.get("nachsuche"): pol.nachsuche.aus()
		while not pol.wagen.is_empty(): pol._einruecken(pol.wagen[0])
		pol.dienst.w = pol.dienst.holen(false); pol.dienst.geht = false; pol.dienst.bis = 300.0; pol._aufsetzen(pol.dienst.w, Vector2(0, 804))
	var la: Dictionary = pol.netz.lage(q, h, false, 40.0); if la.is_empty(): print("  kein Start bei ", q); return
	var l: RefCounted = pol.netz.linie(PackedInt64Array([la.a, la.b]) + pol.netz.geradeaus(la.a, la.b, 160.0, false), false); var s0 := 24.0; q = l.punkt(s0); h = l.richtung(int(s0))
	kam.global_position = Vector3(q.x, pol.netz._y(q.x, q.y) + 4.0, q.y); for i in 5: await physics_frame
	b.teleport(Vector3(q.x, pol.netz._y(q.x, q.y) + 0.06, q.y), atan2(-h.x, -h.y)); b.set_input_enabled(true); b._dv = Vector3(h.x, 0, h.y) * 9.0
	var f := Mensch.new(); f.setup(geo, root.get_world_3d(), pol, koennen, n); f.start(q, l.ids)
	# Die Streife ist hinter ihm und will ihn anhalten
	for i in pol.wagen.size():
		var w: Node = pol.wagen[i]; pol._signal(w, false, false); w.folge = {}; w.remove_meta("park")
		if i > 0: pol._aufsetzen(w, Vector2(pol.RUNDEN[(n * 3 + i) % pol.RUNDEN.size()].p[(n + i) % 5][0], pol.RUNDEN[(n * 3 + i) % pol.RUNDEN.size()].p[(n + i) % 5][1]))
	var w0: Node = pol.wagen[0]; w0.parken = false; w0.halt_bei = Vector2.INF; w0.fern = false; w0.collision_layer = 8; w0.set_meta("vorrat", PackedInt64Array()); w0.set_meta("auftrag", "streife"); w0.setze(l, 6.0); w0.v = 8.5
	var schuld: Array[Dictionary] = [{id = "tempo", text = "zu schnell", schwere = 2, wert = 28.0, limit = 50.0, kmh = 81.0, sicht = 60.0}]; pol._ruhe = 0.0; pol.akte = schuld; pol.verdacht = 1.0; pol._anhalten(w0)
	var t := 0.0; var los := -1.0; var z := {n = n, koennen = koennen, moped = moped, dauer = 0.0, ende = "offen", stufe = 0, abstand = 0.0, gesehen = 0.0, haengt = 0.0, haus = 0, auto = 0, sprung = 0, stuerze = 0, wende = 0, sicht_max = 0.0, us = 0.0, us_max = 0.0, weg = 0.0, kmh = 0.0, stufen = [], wo = "", versteckt = 0, klemmt = 0, hw = {}, aw = {}}; var ab_n := 0; var ges := 0; var war := false; var alt := {}; var still := {}; var grenze := float(a.get("grenze", 600.0)); var letzt := Vector2(b.global_position.x, b.global_position.z); var reset_t := 0.0; var schritt := 0; messung.clear()
	while t < grenze:
		f.tick(1.0 / 60.0, b)
		var bl := -b.global_transform.basis.z; kam.global_position = b.global_position + Vector3(0, 2.6, 0) - bl * 5.5; kam.look_at(b.global_position + Vector3(0, 1.0, 0) + bl * 6.0)
		if b.st.crashed:
			if not war: z.stuerze += 1; war = true; reset_t = 0.0
			reset_t += 1.0 / 60.0; if reset_t > 3.4: Input.action_press(&"reset")
		else:
			if war: war = false; f._kuerzen(Vector2(b.global_position.x, b.global_position.z), true); f._weiter(); f._linie()
			Input.action_release(&"reset")
		await physics_frame; t += 1.0 / 60.0; schritt += 1; var m := Vector2(b.global_position.x, b.global_position.z); z.weg += m.distance_to(letzt) if m.distance_to(letzt) < 3.0 else 0.0; letzt = m
		if pol.get("us") != null: messung.append(pol.us)
		if a.has("rein") and pol.stufe >= 5 and messung.size() % 600 == 0:                       # reine Rechenzeit ohne den Rest des Spiels dazwischen: 60 Takte am Stueck
			var r0 := _cpu(); for x in 90: pol.takt(1.0 / 60.0)
			print("     REIN St %d: %.0f us je Bild (%d Streifen im Einsatz)" % [pol.stufe, (_cpu() - r0) / 90.0, pol.wagen.filter(func(w: Node) -> bool: return w.sonder and not w.fern).size()])
		if los < 0.0 and pol.phase == 2: los = t
		if pol.stufe > z.stufe: z.stufe = pol.stufe; z.stufen.append(int(t - maxf(los, 0.0)))
		if a.get("laut") == "2" and los < 0.0 and schritt % 60 == 0: print("     %5.1f s vor  %s %.0f km/h  " % [t, m.round(), b.linear_velocity.length() * 3.6], f.info(), "  ids ", f.ids.slice(0, 5).map(func(i): return geo.node_pos(i).round()))
		if los >= 0.0:
			var nah := 999.0
			for w: Node in pol.wagen: if w.sonder: nah = minf(nah, m.distance_to(w.mitte()))
			if nah < 900.0: z.abstand += nah; ab_n += 1
			if pol.sieht: ges += 1
			if schritt % 12 == 0: _pruefe(z, m, still, alt, t)
			z.sicht_max = maxf(z.sicht_max, pol.ausser_sicht)
			if a.has("spur") and schritt % int(a.get("spurtakt", 30)) == 0 and t > float(a.get("von", 0.0)) and t < float(a.get("bis", 9999.0)):
				for w: Node in pol.wagen:
					if not str(w.nr) in str(a.spur).split(",") or not w.sonder: continue
					var ro: Dictionary = pol.jagd.rolle.get(w.nr, {}) if pol.get("jagd") else {}
					print("       #%d %.1f s %s %s v %.1f soll %.1f s %.0f rest %.0f wendet %d(%.1f) rueck %.1f fest %.1f luft %.1f %s tmax %.0f ueber %d vz %.1f/%.1f sicht %s ziel %s %s %s  Moped %.0f km/h vor %.1f re %.1f folge %s pause %.1f breite %.1f" % [w.nr, t, ro.get("r", "?"), w.mitte().round(), w.v, w._wunsch, w.s, w.rest(), w.wendet, w._w_t, w.rueck, w.fest, w.luft, w.hindernis.name if w.hindernis is Node else ("Auto" if w.hindernis else "-"), w.tempo_max, w.ueber, w.versatz, w._vz, w.get_meta("sieht"), "%.0f m" % w.mitte().distance_to(ro.ort) if ro.has("n") else "-", "ganz" if ro.get("ganz", false) else "", "quer" if w.steht_quer else "", b.linear_velocity.length() * 3.6, (m - w.mitte()).dot(w.h), (m - w.mitte()).dot(Vector2(-w.h.y, w.h.x)), ("vorbei" if w.folge.get("vorbei", false) else "ja") if not w.folge.is_empty() else "-", w._ue_pause, w._breite(w.s) if w.linie else 0.0])
			if a.has("laut") and schritt % 120 == 0: print("     %5.0f s  St %d %s  %s %.0f km/h  aussen %.0f  Mensch hinter %.0f ruhig %.0f %s | %s" % [t, pol.stufe, pol.zustand, m.round(), b.linear_velocity.length() * 3.6, pol.ausser_sicht, f.hinter, f.ruhig, "Versteck" if f.versteckt > 0 else "", ", ".join(pol.wagen.filter(func(w): return w.sonder).map(func(w): return "%d %s %.0f m %.0f km/h%s" % [w.nr, str(w.get_meta("rolle", "")), m.distance_to(w.mitte()), w.v * 3.6, " fest%.0f" % w.fest if w.fest > 1.0 else ""]))]); if a.laut == "2": print("            ", f.info())
		if pol.phase == 4: z.ende = "kontrolle"; break
		if pol.phase == 0: z.ende = "entkommen" if los >= 0.0 else "abgebrochen"; break
	f.loslassen(); z.dauer = t - maxf(los, 0.0); z.abstand /= maxi(ab_n, 1); z.gesehen = 100.0 * ges / maxi(ab_n, 1); z.wende = f.gewendet; z.klemmt = f.klemmt; z.versteckt = 1 if f.versteckt != 0.0 else 0; z.kmh = z.weg / maxf(t, 1.0) * 3.6; _zeiten(z); z.wo = str(letzt.round())
	zeilen.append(z)
	if a.has("laut") and pol.get("jagd"): print("     ZAHL ", pol.jagd.get("zahl"), " ", pol.wagen.map(func(w: Node) -> String: return "%d: %s" % [w.nr, str(w.zaehler)]))
	print("  %3d %-9s %-10s %-10s %4.0f s  St %d %s  Abstand %3.0f m  gesehen %3.0f %%  max. ausser Sicht %2.0f s  %2.0f km/h  Stuerze %d Wenden %d eng %d klemmt %d | haengt %.0f s Haus %d Auto %d Sprung %d | %3.0f us (99 %% unter %.1f ms) %s %s%s" % [n, koennen, moped, z.ende, z.dauer, z.stufe, z.stufen, z.abstand, z.gesehen, z.sicht_max, z.kmh, z.stuerze, z.wende, f.enge, f.klemmt, z.haengt, z.haus, z.auto, z.sprung, z.us, z.us_max / 1000.0, z.wo, z.hw if z.haus else "", z.aw if z.auto else ""])
	if a.has("aus"): var fo := FileAccess.open(str(a.aus), FileAccess.READ_WRITE if FileAccess.file_exists(str(a.aus)) else FileAccess.WRITE); fo.seek_end(); z.erase("hw"); z.erase("aw"); fo.store_line(JSON.stringify(z)); fo.close()
	if pol.phase == 4: b.set_input_enabled(true)
	pol._ende(); for w: Node in pol.wagen: if w.has_meta("optik"): w.get_meta("optik").einsteigen()
	b.linear_velocity = Vector3.ZERO; for i in 20: await physics_frame

## Blech im Haus oder Auto zaehlt ab 20 cm: Aussen am Kasten kippt der Wagen in Kurven schon einmal ein paar Zentimeter ueber eine Mauer
## 5-mal je Sekunde: Blech im Haus? Blech im Auto? Gesprungen, wo man es sieht? Haengt einer?
func _pruefe(z: Dictionary, m: Vector2, still: Dictionary, alt: Dictionary, _t: float) -> void:
	for w: Node3D in pol.wagen:
		var q: Vector2 = w.mitte()
		if w.fern or not w.sonder: alt.erase(w.nr); still.erase(w.nr); continue
		if alt.has(w.nr) and q.distance_to(alt[w.nr]) > maxf(absf(w.v), 3.0) * 0.2 * 2.2 + 1.5 and (q.distance_to(m) < 160.0 or alt[w.nr].distance_to(m) < 160.0) and (pol._sichtbar(q) or pol._sichtbar(alt[w.nr])): z.sprung += 1; if a.has("laut"): print("     SPRUNG ", w.nr, " ", alt[w.nr].round(), " -> ", q.round())
		alt[w.nr] = q; var soll: bool = bool(w.get_meta("wartet", false)) or q.distance_to(m) < 14.0
		if absf(w.v) < 0.4 and not soll:
			still[w.nr] = float(still.get(w.nr, 0.0)) + 0.2; _steht(w, _t, m, float(still[w.nr]))
			if float(still[w.nr]) > 6.0: z.haengt += 0.2; if (a.has("laut") or a.has("fall")) and int(float(still[w.nr]) * 5) % 25 == 0: print("     HAENGT %d bei %s %s luft %.1f hindernis %s wunsch %.1f rest %.0f wendet %d rueck %.1f" % [w.nr, q.round(), str(w.get_meta("rolle", "")), w.luft, w.hindernis, w._wunsch, w.rest(), w.wendet, w.rueck])
		else: still.erase(w.nr)
		var krad: bool = w.get("krad") == true; (kasten.shape as BoxShape3D).size = Vector3(.40, .9, 1.7) if krad else Vector3(1.45, .9, 4.2)          # die Motorradstreife ist schmal
		kasten.transform = w.global_transform * Transform3D(Basis(), Vector3(0, 1.0, 0)); kasten.exclude = [w.get_rid()]
		if a.has("fall"): _merk(w)
		var tr: Array = root.get_world_3d().direct_space_state.intersect_shape(kasten, 2)
		if not tr.is_empty() and a.has("fall"): _fall(w, tr[0], _t)
		if not tr.is_empty(): z.haus += 1; var na := "%s nr %d %s v %d drin %s quer %s %s" % [str((q / 3.0).round() * 3.0), w.nr, str(w.get_meta("rolle", "")), roundi(w.v / 2.0) * 2, str(w._drin(w.p, w.h, w.schwimm)) if w.has_method("_drin") and w.get("_kasten") else "-", str(w.steht_quer), str(tr[0].collider.get_path()).right(40)]; z.hw[na] = int(z.hw.get(na, 0)) + 1
		var ho: Vector2 = Vector2(-w.global_transform.basis.z.x, -w.global_transform.basis.z.z).normalized()
		for x: RefCounted in w.umfeld:
			var c: Vector2 = Vector2(x.p.x, x.p.z) + x.h * (float(x.bug) - float(x.heck)) * 0.5
			if c.distance_to(q) < 4.5 + (float(x.bug) + float(x.heck)) * 0.5 and absf(x.p.y - w.y) < 2.5 and w._nah(q, ho, 0.85 if krad else 2.1, 0.20 if krad else 0.72, c, x.h, (float(x.bug) + float(x.heck)) * 0.5 - 0.1, float(x.breit) * 0.5 - 0.1): z.auto += 1; var na2 := "%s nr %d %s v %d weit %s quer %s vers %.1f %s v %.1f" % [str((q / 3.0).round() * 3.0), w.nr, str(w.get_meta("rolle", "")), roundi(w.v / 2.0) * 2, str(w.get("_weit")), str(w.steht_quer), w.versatz, str(x.get("art")), float(x.v) if x.get("v") != null else 0.0]; z.aw[na2] = int(z.aw.get(na2, 0)) + 1; break

## --fall: die letzten Sekunden eines Wagens zeigen, bevor er irgendwo anstoesst
var _film := {}; var _film_t := {}
func _merk(w: Node3D) -> void:
	if not _film.has(w.nr): _film[w.nr] = []
	var o: Array = _film[w.nr]; var d: float = absf(w._breite(w.s)) if w.linie else 0.0
	o.append("%s h %s v %.1f soll %.1f s %.0f/%d wendet %d(%.1f) rueck %.1f fest %.1f ueber %d vers %.2f/%.2f breite %.1f krumm %.2f luft %.1f lenk %.2f %s%s%s" % [w.mitte().snappedf(0.1), Vector2(w.h).snappedf(0.01), w.v, w._wunsch, w.s, w.linie.n() if w.linie else 0, w.wendet, w._w_t, w.rueck, w.fest, w.ueber, w.versatz, w._vz, d, w.linie.k[clampi(int(w.s), 0, w.linie.n() - 1)] if w.linie else 0.0, w.luft, w.lenk, str(w.get_meta("rolle", "")), " quer" if not w.quer.is_empty() else "", " steht_quer" if w.steht_quer else ""])
	if o.size() > 14: o.pop_front()
func _steht(w: Node3D, t: float, m: Vector2, seit: float) -> void:
	if not a.has("fall") or absf(seit - 5.0) > 0.05: return
	var hi: Object = w.hindernis; var was := "-" if hi == null else str((hi as Node).get_path()).right(40) if hi is Node else "Auto v %.1f art %s" % [hi.v, hi.get("art")]; var ro: Dictionary = pol.jagd.rolle.get(w.nr, {})
	print("     STEHT #%d t %.0f  Phase %d Moped %.0f m weg %s folge %s  tempo_max %.0f  Hindernis %s  Ziel %s ganz %s bis %s steckt %s" % [w.nr, t, pol.phase, m.distance_to(w.mitte()), "kehrt " + str(snappedf(float(ro.kehrt) - pol.jagd._t, 0.1)) if ro.has("kehrt") else "", str(w.folge.keys()), w.tempo_max, was, ro.get("ort", "-"), ro.get("ganz", "-"), ro.get("bis", "-"), w._steckt()])
	for z: String in _film.get(w.nr, []): print("          ", z)
func _fall(w: Node3D, tr: Dictionary, t: float) -> void:
	if t - float(_film_t.get(w.nr, -99.0)) < 3.0: _film_t[w.nr] = t; return
	_film_t[w.nr] = t; var rid: RID = tr.rid; var sh := PhysicsServer3D.body_get_shape(rid, tr.shape); var ty := PhysicsServer3D.shape_get_type(sh); var x: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM) * PhysicsServer3D.body_get_shape_transform(rid, tr.shape)
	print("     FALL #%d t %.0f  an %s Form %d %s bei %s hoch %.2f (Wagen y %.2f)" % [w.nr, t, str(tr.collider.get_path()).right(46), ty, str(PhysicsServer3D.shape_get_data(sh)).left(60) if ty != 7 and ty != 8 else "Netz", Vector2(x.origin.x, x.origin.z).snappedf(0.1), x.origin.y - w.y, w.y])
	for z: String in _film[w.nr]: print("          ", z)
	if w.linie: print("          Linie ", range(maxi(0, int(w.s) - 6), mini(w.linie.n(), int(w.s) + 14), 2).map(func(i): return Vector2(w.linie.p[i]).snappedf(0.1)))

## Rechenzeit je Bild: Auf dem vollen Messrechner nimmt das Betriebssystem den Prozess mitten im Takt weg (Pausen ab 3 ms). Die zaehlen nicht mit, stehen aber als Anteil dabei
var messung := PackedFloat32Array()
func _zeiten(z: Dictionary) -> void:
	if messung.is_empty(): return
	messung.sort(); var su := 0.0; var n := 0
	for x in messung: if x < 3000.0: su += x; n += 1
	z.us = su / maxi(n, 1); z.us50 = messung[messung.size() / 2]; z.us_max = messung[int(n * 0.99)]; z.pausen = 100.0 * (messung.size() - n) / messung.size()

func _mittel(x: Array, f: String) -> float:
	var r := 0.0
	for z: Dictionary in x: r += float(z[f])
	return r / maxi(x.size(), 1)
func _tabelle() -> void:
	print("\nKOENNEN    n  entkommen  kontrolle  offen | Dauer Mittel (Median) entk/erw | Stufe | Abstand | haengt | Haus Auto Sprung | us/Bild")
	for k: String in ["anfaenger", "gut", "koenner", "alle"]:
		var l := zeilen.filter(func(z: Dictionary) -> bool: return k == "alle" or z.koennen == k); if l.is_empty(): continue
		var e := l.filter(func(z): return z.ende == "entkommen"); var c := l.filter(func(z): return z.ende == "kontrolle"); var su := _mittel
		var da := l.map(func(z): return z.dauer); da.sort()
		print("%-9s %2d  %3d (%2.0f %%)  %3d       %3d   | %4.0f s (%4.0f) %4.0f / %4.0f | %.1f | %3.0f m | %.1f s | %d %d %d | %.0f" % [k, l.size(), e.size(), 100.0 * e.size() / l.size(), c.size(), l.size() - e.size() - c.size(), su.call(l, "dauer"), da[da.size() / 2], su.call(e, "dauer"), su.call(c, "dauer"), su.call(l, "stufe"), su.call(l, "abstand"), su.call(l, "haengt"), int(su.call(l, "haus") * l.size()), int(su.call(l, "auto") * l.size()), int(su.call(l, "sprung") * l.size()), su.call(l, "us")])

## Echte Rechenzeit dieses Prozesses in us (ohne die Zeit, in der andere Programme dran waren). Nur Linux
func _cpu() -> float: var f := FileAccess.open("/proc/self/schedstat", FileAccess.READ); return float(f.get_line().split(" ")[0]) / 1000.0 if f else float(Time.get_ticks_usec())
