extends "res://dev/test_sitz.gd"
## McDONALD'S VON VORN BIS HINTEN, ohne Bild, NUR mit echten Tasten und echter Maus (Input.parse_input_event), nichts wird direkt aufgerufen:
## fahren, abstellen, absteigen, zur Tuer laufen, bestellen, bezahlen, Nummer nehmen, setzen, hinstellen, 20 s, essen, Tablett weg, hinaus, aufsteigen, wegfahren.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_mcd.gd -- [--teil=tasten,maus,pad,arm,verfolgt,umsetzen,pause,weiter] [--platz=20] [--leer (ohne Bedienung und Gaeste: Notweg)]
## pad: alles nur mit dem Gamepad, auch Laufen und F · umsetzen: mit dem Tablett an einen anderen Tisch · pause: nichts tun an der Saeule ("Bist du noch da?")
## weiter: ins Hauptmenue und gleich wieder "Weiter" (ohne Neustart des Programms), in jeder Lage. Nummer und Tablett sind dann wieder in der Hand
## tasten: Saeule mit Pfeilen und Enter · maus: Saeule mit der Maus, hinterher zum Mitnehmen · arm: kein Geld · verfolgt: Polizei hinter mir
class Job extends Node:
	var level := 1
	var current := {id = "pizza1", waerme = .8, kalt = false}
class Cop extends Node:
	var stufe := 0
	var ausser_sicht := 0.0
var be: Node; var cop: Cop; var _t0 := 0

func _run() -> void:
	if "--bilder" in " ".join(OS.get_cmdline_user_args()): root.disable_3d = true
	if not "--teil" in " ".join(OS.get_cmdline_user_args()): OS.set_environment("ZT_TEIL", "tasten,maus,pad,arm,verfolgt,umsetzen,pause,weiter")
	await super()
## Mit --bilder=ordner/ (und ohne --headless, tools/run.sh 960x540): Bilder an den wichtigen Stellen. Dazwischen wird nicht gezeichnet
func knips(n: String) -> void:
	if out == "" or arg.has("nur") and not n.left(2) in str(arg.nur).split(","): return
	root.disable_3d = false; for i in 4: await process_frame
	await RenderingServer.frame_post_draw; var b := root.get_texture().get_image(); b.convert(Image.FORMAT_RGB8); b.save_jpg(out + n + ".jpg", .9); root.disable_3d = true; print("      Bild ", n)
func bereit() -> void:
	be = m.besuch; be.set_process(true); be.set_process_unhandled_input(true); m.set_process(true); m.selbst = false; m.leute_an = not arg.has("leer"); if m.bedienung == null: m._leute_da(); m.bereit.emit()
	if root.get_node_or_null("oekonomie") == null: var e: Node = load("res://scripts/career/economy.gd").new(); e.name = "oekonomie"; root.add_child(e)
	if cop == null: var l := Node.new(); g.world.add_child(l); g.world.sys["life"] = l; cop = Cop.new(); cop.name = "Polizei"; l.add_child(cop)
	var t := Time.get_ticks_msec(); while m.bedienung and m.bedienung.kraefte.size() < 2 and Time.get_ticks_msec() - t < 40000: await process_frame          # hier vergeht die Spielzeit viel schneller als das Laden der Figuren dauert
	if m.bedienung and not m.bedienung.abgestellt.is_connected(_gebracht): m.bedienung.abgestellt.connect(_gebracht); print("   Bedienung da nach %.1f s: %d" % [(Time.get_ticks_msec() - t) / 1000.0, m.bedienung.kraefte.size()])
	cop.stufe = 0; g.state.erase("mcd_letzt"); g.state.money = 200; g.state["mcd_ct"] = 0; g.state["hour"] = 13.0; root.size = Vector2i(1280, 720) if out == "" else root.size
# ---------------------------------------------------------------- echte Eingaben
func k(code: int, an: bool) -> void: var e := InputEventKey.new(); e.physical_keycode = code as Key; e.keycode = code as Key; e.pressed = an; Input.parse_input_event(e); Input.flush_buffered_events()
func tipp(code: int, n := 4) -> void: k(code, true); await takte(n); k(code, false); await takte(3)
func pad(knopf: int, n := 4) -> void:
	for an: bool in [true, false]: var e := InputEventJoypadButton.new(); e.device = 0; e.button_index = knopf as JoyButton; e.pressed = an; e.pressure = 1.0 if an else 0.0; Input.parse_input_event(e); Input.flush_buffered_events(); await takte(n)
func stick(x: float, y: float) -> void:
	for a: Array in [[JOY_AXIS_LEFT_X, x], [JOY_AXIS_LEFT_Y, y]]: var e := InputEventJoypadMotion.new(); e.device = 0; e.axis = a[0]; e.axis_value = a[1]; Input.parse_input_event(e)
	Input.flush_buffered_events()
var _pad := false
func vor(an: bool) -> void:
	if _pad: stick(0, -1.0 if an else 0.0)
	else: k(KEY_W, an)
## Aufstehen: Leertaste, am Steuerkreuz-Geraet der Sprungknopf
func auf() -> void:
	if _pad: await pad(knopf_fuer("springen"))
	else: await tipp(KEY_SPACE)
func knopf_fuer(a: String) -> int:
	for e: InputEvent in InputMap.action_get_events(a): if e is InputEventJoypadButton: return e.button_index
	return JOY_BUTTON_A
func eff() -> void:
	if _pad: await pad(JOY_BUTTON_Y)
	else: await tipp(KEY_F)
func dreh(x: float) -> void: var e := InputEventJoypadMotion.new(); e.device = 0; e.axis = JOY_AXIS_RIGHT_X; e.axis_value = clampf(x, -1, 1); Input.parse_input_event(e); Input.flush_buffered_events()
func maus(p: Vector2, an := -1) -> void:
	if an < 0: var e := InputEventMouseMotion.new(); e.position = p; e.global_position = p; e.relative = Vector2(3, 0); Input.parse_input_event(e)
	else: var e := InputEventMouseButton.new(); e.position = p; e.global_position = p; e.button_index = MOUSE_BUTTON_LEFT; e.pressed = an == 1; Input.parse_input_event(e)
	Input.flush_buffered_events()
## Mit W dorthin, den Blick mit dem rechten Stick (wie mit der Maus) nachgefuehrt
func lauf(o: Vector2, nah := .22, n := 1500) -> bool:
	var z: Vector3 = m.welt(o); var an := false; var gut := false; var fest := 0; var alt: Vector3 = f.global_position
	for i in n:
		var d: Vector3 = (z - f.global_position) * Vector3(1, 0, 1); if d.length() < nah: gut = true; break
		var dy := wrapf(atan2(-d.x, -d.z) - blick(), -PI, PI); dreh(-dy * 1.6 if absf(dy) > .03 else 0.0); var los := absf(dy) < (.25 if d.length() > .7 else .12); if los != an: an = los; vor(an)
		await physics_frame; fest = fest + 1 if an and f.global_position.distance_to(alt) < .002 else 0; alt = f.global_position
		if fest > 90: print("      haengt bei ", m.lokal(f.global_position), " auf dem Weg nach ", o); break
	dreh(0.0); if an: vor(false)
	await takte(6); return gut
func blick() -> float: var c := root.get_camera_3d(); var q := -c.global_basis.z; return atan2(-q.x, -q.z)
## Kurz in eine Richtung druecken: die Figur dreht sich dorthin
func schau(o: Vector2) -> void:
	for i in 90:
		var d: Vector3 = (m.welt(o) - f.global_position) * Vector3(1, 0, 1); var dy := wrapf(atan2(-d.x, -d.z) - blick(), -PI, PI); if absf(dy) < .06: break
		dreh(-dy * 1.6); await physics_frame
	dreh(0.0); vor(true); await takte(5); vor(false); await takte(15)
func _gebracht(n: int, _t: Node3D) -> void: print("      Nummer %d gebracht, Pruefuhr %.1f s, rest %.1f (0 = genau 20 s nach dem Hinstellen)" % [n, uhr(), float(m.netz.nach_nr(n).get("rest", 0.0))])
func text() -> String: return str(f.hinweis().get("text", ""))
func st() -> int: return int(m.netz.meine().get("st", 0))
## Geld auf den Cent: mcd_ct sind Cent, die schon ausgegeben, aber noch nicht vom Konto genommen sind
func ct() -> int: return int(g.state.money) * 100 - int(g.state.get("mcd_ct", 0))
func uhr(neu := false) -> float:
	if neu: _t0 = Engine.get_physics_frames()
	return (Engine.get_physics_frames() - _t0) / 60.0

# ---------------------------------------------------------------- Stationen
func zum_laden() -> void:          # mit dem Moped ankommen, bremsen, F
	if f.zustand != f.Z.FAHREN: f.aufs_moped(); await takte(20)
	var x: Vector3 = (m.welt(Vector2(6, -8)) - m.welt(Vector2(5, -8))).normalized(); bike.teleport(m.welt(Vector2(-6, -8)) + Vector3.UP * .1, atan2(-x.x, -x.z)); await takte(40); k(KEY_W, true); await takte(70); var v: float = bike.st.speed; k(KEY_W, false); k(KEY_S, true)
	await bis(400, func() -> bool: return absf(bike.st.speed) < .3); k(KEY_S, false); await takte(40); ok("gefahren und gebremst", v > 2.0 and absf(bike.st.speed) < .5, "%.0f km/h, jetzt %.1f, steht bei %s" % [v * 3.6, bike.st.speed * 3.6, m.lokal(bike.global_position)])
	await eff(); ok("abgestiegen", await bis(400, func() -> bool: return f.zustand == f.Z.LAUFEN)); await takte(30)
func hinein() -> void:
	uhr(true); var a: bool = await lauf(Vector2(4.9, -2.4), .4); ok("vor der Tuer", a, "%.1f s" % uhr()); ok("durch die Tuer", await lauf(Vector2(4.9, 1.9)), "%.1f s, innen %s" % [uhr(), m.innen(f.global_position)]); await knips("01_drin")
func an_die_saeule(nr: int) -> Node:
	var s: Dictionary = m.orte.saeulen[nr - 1]; var steh: Vector2 = m.v2(s.steh); var ort: Vector2 = m.v2(s.ort); var weg := steh + (steh - ort).normalized() * .25
	ok("zur Saeule %d" % nr, await lauf(weg, .2)); await schau(ort); await takte(10)
	if m.netz.saeule_von(nr) == -1: uhr(true); await bis(3000, func() -> bool: return m.netz.saeule_von(nr) == 0); await takte(12); print("      ein Gast war davor, %.1f s gewartet" % uhr())
	ok("Hinweis", text() == "Bestellen", "\"%s\" bei %s" % [text(), m.lokal(f.global_position)]); await knips("02_davor"); await eff()
	var gut: bool = await bis(300, func() -> bool: return m.saeulen_ui != null and m.saeulen_ui.offen() and m.saeulen_ui._u >= 1.0); ok("Saeule offen, Kamera davor", gut and root.get_camera_3d() == m.saeulen_ui._cam); await takte(12); await knips("03_start"); return m.saeulen_ui
func schirm() -> String: return m.saeulen_ui._sch.schirm if m.saeulen_ui and m.saeulen_ui.offen() else "zu"
func enter(soll: String) -> void:
	if _pad: await pad(JOY_BUTTON_A)
	else: await tipp(KEY_ENTER)
	var gut: bool = await bis(60, func() -> bool: return schirm() == soll); await takte(14); if not gut: ok("Enter -> " + soll, false, "ist " + schirm())
func richtung(c: int) -> void:
	if not _pad: await tipp(c); return
	var v: Vector2 = {KEY_DOWN: Vector2.DOWN, KEY_UP: Vector2.UP, KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT}[c]; stick(v.x, v.y); await takte(4); stick(0, 0); await takte(4)
## Mit den Pfeiltasten zu dem Feld, in dem dieser Punkt liegt
func pfeile(p: Vector2) -> void:
	var h: Control = m.saeulen_ui._sch
	for i in 14:
		if h._i >= 0 and h._wo(h._f[h._i]).has_point(p): return
		var d: Vector2 = p - h._wo(h._f[maxi(h._i, 0)]).get_center(); var q: Rect2 = h._wo(h._f[maxi(h._i, 0)]); var quer: bool = p.x < q.position.x or p.x > q.end.x
		if absf(d.y) > 90.0 and not (quer and absf(d.x) > absf(d.y)) or not quer: await richtung(KEY_DOWN if d.y > 0 else KEY_UP)
		else: await richtung(KEY_RIGHT if d.x > 0 else KEY_LEFT)
	ok("Pfeile zu %s" % p, false, "ist bei %s" % h._wo(h._f[maxi(h._i, 0)]))
func knopf(art: String, n := 0) -> Vector2:
	for x: Dictionary in m.saeulen_ui._sch._f:
		if str(x.get("art", "")) != art: continue
		if n == 0: return m.saeulen_ui._sch._wo(x).get_center()
		n -= 1
	ok("Knopf " + art, false); return Vector2.ZERO
func tippe_auf(p: Vector2, soll: String) -> void:
	var u: Node = m.saeulen_ui; var b: Vector2 = root.get_final_transform() * u._cam.unproject_position(u.ort(p))
	maus(b); await takte(3);
	maus(b, 1); await takte(1);
	await takte(3); maus(b, 0); var gut: bool = await bis(60, func() -> bool: return schirm() == soll); await takte(16); if not gut and soll != "": ok("Maus %s -> %s" % [p, soll], false, "ist " + schirm())
func platz_nah(ab: Vector2) -> Dictionary:
	var best := {}; var w := 99.0
	for p: Dictionary in m.orte.plaetze:
		if int(p.nr) == int(arg.get("platz", 0)): return p
		var d: float = m.v2(p.gang).distance_to(ab); if p.art == "stuhl" and d < w and m.netz.platz_von(int(p.nr)) == 0: w = d; best = p
	return best
func hinaus() -> void:
	uhr(true); ok("zurueck zur Tuer", await lauf(Vector2(4.9, 2.2), .4)); ok("hinaus", await lauf(Vector2(4.9, -2.4), .4), "%.1f s" % uhr()); await takte(30)
	var o: Vector2 = m.lokal(bike.global_position); for i in 3: if not f.nahe: await lauf(o + Vector2(0, .9 - i * .3), .35, 1200)
	ok("am Moped", f.nahe, text()); await eff(); ok("aufgestiegen", await bis(600, func() -> bool: return f.zustand == f.Z.FAHREN)); await takte(60); var a: Vector3 = bike.global_position; k(KEY_W, true); await takte(120); k(KEY_W, false); ok("faehrt weg", bike.global_position.distance_to(a) > 3.0, "%.1f m in 2 s" % bike.global_position.distance_to(a)); k(KEY_S, true); await takte(150); k(KEY_S, false)

# ---------------------------------------------------------------- Ablaeufe
func t_tasten(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); await hinein(); var u: Node = await an_die_saeule(1); var c := ct()
	ok("Start", schirm() == "start", schirm()); await enter("karte"); await pfeile(Vector2(380, 320)); await knips("04_karte"); await tipp(KEY_ENTER); await takte(6); await knips("05_tippt"); await takte(20); ok("eine Seite fuer alles", schirm() == "gericht", schirm()); var nr: int = u._sch.wahl.nr; var pr: int = load("res://scripts/shop/mcd_karte.gd").preis(u._sch._fuer_mich(), false); await richtung(KEY_UP); await richtung(KEY_RIGHT); ok("Pfeil rechts nimmt eine Sosse", int(u._sch.wahl.sosse) > 0 and load("res://scripts/shop/mcd_karte.gd").preis(u._sch._fuer_mich(), false) == pr + 70, str(u._sch.wahl)); await richtung(KEY_LEFT); ok("und links wieder weg", int(u._sch.wahl.sosse) == 0); await richtung(KEY_DOWN); await noch()
	ok("im Warenkorb", u._sch.korb.size() == 1, "Gericht %d: %s, %d ct" % [nr, str(u._sch.korb[0].nrs if u._sch.korb else []), u._sch.summe()]); await pfeile(Vector2(690, 1510)); await enter("korb"); var soll: int = u._sch.summe(); await enter("nummer"); await takte(30); await knips("06_nummer"); await bis(200, func() -> bool: return schirm() == "zahlen"); await takte(55); await knips("07_zahlen"); ok("Nummer in der Hand", f.sitz.traegt_was() != null, "Nummer %d" % u._sch.n)
	ok("bezahlt", await bis(500, func() -> bool: return st() == 2), "%d ct abgezogen, Preis %d ct" % [c - ct(), soll]); ok("auf den Cent genau", c - ct() == soll); ok("Bon", schirm() == "fertig", schirm()); await takte(30); await knips("08_bon"); await tipp(KEY_ENTER); await bis(120, func() -> bool: return not u.offen()); await takte(40); ok("Kamera wieder bei ihm", root.get_camera_3d() == rig.cam and g.camera == rig.cam and f.halt.is_empty() and bike.input_enabled); await knips("09_weiter")
	var p := platz_nah(m.lokal(f.global_position)); print("   Platz %d am Tisch %d" % [p.nr, p.tisch]); ok("zum Platz", await lauf(Vector2(5.4, 2.0), .5) and await lauf(m.v2(p.gang), .3)); await schau(m.v2(p.ort)); ok("Hinweis Hinsetzen", text() == "Hinsetzen", "\"%s\" bei %s" % [text(), m.lokal(f.global_position)])
	await eff(); ok("sitzt", await bis(700, func() -> bool: return f.sitz.sitzt())); ok("Nummer steht auf dem Tisch", await bis(500, func() -> bool: return st() == 3)); uhr(true); await takte(60); await knips("10_wartet"); ok("Essen kommt", await bis(2400, func() -> bool: return st() == 4), "%.1f s nach dem Hinstellen" % uhr()); await knips("11_kommt"); await takte(60); ok("isst", f.sitz.mahl != null)
	ok("Hinweis zum Essen", text().begins_with("Abbeißen"), text()); k(KEY_F, true)
	uhr(true); for i in 4: if out != "": await takte(150); await knips("12_isst%d" % i)
	await bis(5400, func() -> bool: var l: Array = m.netz.meine().stufen; return l.all(func(x: int) -> bool: return x >= 2)); print("   gegessen nach %.0f s: %s" % [uhr(), m.netz.meine().stufen]); ok("isst von allem", m.netz.meine().stufen.all(func(x: int) -> bool: return x >= 1)); k(KEY_F, false); ok("kein Vorteil", g.state.get("snack") == null and not g.state.has("bonus_bis"))
	await auf(); ok("steht mit Tablett", await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt()); await takte(20); await knips("13_traegt"); var r: Dictionary = m.orte.rueckgabe[0]
	ok("zur Rueckgabe", await lauf(m.v2(r.steh) + Vector2(0, .35), .3)); await schau(m.v2(r.ort)); ok("Hinweis Abgeben", text() == "Tablett abgeben", "\"%s\" bei %s" % [text(), m.lokal(f.global_position)]); await eff(); ok("abgegeben", await bis(900, func() -> bool: return st() == 0 and not f.sitz.traegt())); await takte(60); await hinaus(); ok("nichts offen", m.netz.bestellungen().is_empty() and m.netz.mein_platz() == 0)
func t_maus(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); await hinein(); var u: Node = await an_die_saeule(1); var c := ct()
	await tippe_auf(Vector2(656, 1160), "karte"); ok("Mitnehmen", not u._sch.hier); await tippe_auf(Vector2(106, 480), "karte"); ok("Rubrik mit der Maus", u._sch.rubrik == "Burger", u._sch.rubrik); await tippe_auf(Vector2(380, 320), "gericht"); await tippe_auf(knopf("pfeil", 3), "gericht"); ok("Pfeil mit der Maus", int(u._sch.wahl.beilage) == 1, str(u._sch.wahl)); await tippe_auf(knopf("einzeln"), "gericht"); ok("Einzeln", u._sch.wahl.menue == false and u._sch._zeilen().is_empty()); await tippe_auf(knopf("noch"), "karte")
	ok("im Warenkorb", u._sch.korb.size() == 1, "%d ct" % u._sch.summe()); await tippe_auf(Vector2(690, 1510), "korb"); var soll: int = u._sch.summe(); await tippe_auf(Vector2(650, 1490), "zahlen"); ok("bezahlt", await bis(500, func() -> bool: return st() == 3), "%d ct, Stand %d" % [c - ct(), st()]); ok("auf den Cent genau", c - ct() == soll); ok("Nummer ab 200", int(m.netz.meine().get("n", 0)) >= 200)
	await bis(400, func() -> bool: return not u.offen()); await takte(30); ok("zur Abholung", await lauf(Vector2(5.4, 2.6), .5) and await lauf(Vector2(5.4, 7.1), .5) and await lauf(Vector2(13.6, 7.4), .5) and await lauf(m.v2(m.orte.abholung.steh), .4)); uhr(true); ok("Tuete da", await bis(1800, func() -> bool: return st() == 4), "noch %.1f s gewartet" % uhr()); await takte(20); ok("Hinweis", text() == "Tüte nehmen", text()); await eff(); ok("Tuete in der Hand", await bis(300, func() -> bool: return f.sitz.traegt())); await takte(40)
	ok("zurueck", await lauf(Vector2(13.6, 7.4), .5) and await lauf(Vector2(5.4, 7.1), .5) and await lauf(Vector2(5.4, 2.6), .5)); await hinaus(); ok("nichts offen", m.netz.bestellungen().is_empty() and not f.sitz.traegt(), str(m.netz.bestellungen()))
func t_arm(_pl: Array[int]) -> void:
	await bereit(); g.state.money = 1; await zum_laden(); await hinein(); var u: Node = await an_die_saeule(1); var c := ct(); await enter("karte"); await pfeile(Vector2(380, 320)); await enter("gericht")
	await noch()
	await pfeile(Vector2(690, 1510)); await enter("korb"); await enter("geld"); ok("nichts abgezogen", ct() == c and m.netz.bestellungen().is_empty(), "%d ct, fehlt %d Euro" % [ct(), u._sch.fehlt]); await tipp(KEY_ESCAPE); await takte(20); ok("zurueck im Warenkorb", schirm() == "korb", schirm())
	for i in 6: if u.offen(): await tipp(KEY_ESCAPE); await takte(20)
	ok("Esc fuehrt hinaus", not u.offen(), schirm()); await takte(40); ok("Saeule wieder frei", m.netz.saeule_von(1) == 0); await hinaus()
func t_verfolgt(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); await hinein(); var u: Node = await an_die_saeule(1); cop.stufe = 2; await takte(5); await tipp(KEY_ENTER); await takte(20); ok("Im Moment nicht moeglich", schirm() == "start" and u._sch.meldung != "", u._sch.meldung); cop.stufe = 0; await takte(5); var jb := Job.new(); jb.add_to_group("jobs"); root.add_child(jb); await enter("karte"); ok("danach geht es", schirm() == "karte"); ok("Lieferung wird kalt", u._sch.meldung == "Deine Lieferung wird kalt.", u._sch.meldung); await tipp(KEY_ESCAPE); await takte(20); await enter("karte"); ok("nur einmal", u._sch.meldung == ""); g.state.mcd_letzt = [{nrs = [11, 35, 44], ct = 1, n = 2, gross = false}, {nrs = [9999], ct = 5, n = 1, gross = false}]; ok("unbekanntes Gericht: kein letztes Mal", u._sch.letztes().is_empty()); (g.state.mcd_letzt as Array).pop_back(); await tipp(KEY_ESCAPE); await takte(20); await pfeile(Vector2(450, 1400)); await enter("korb"); ok("wie letztes Mal, heutiger Preis", u._sch.korb.size() == 1 and u._sch.summe() == 2 * load("res://scripts/shop/mcd_karte.gd").preis([11, 35, 44]), "%d ct" % u._sch.summe())
	for i in 2: await tipp(KEY_ESCAPE); await takte(20)
	jb.queue_free(); await tipp(KEY_ESCAPE); await takte(20); await tipp(KEY_ESCAPE); await takte(60); ok("zu", not u.offen()); await hinaus()
## Auf der Seite des Gerichts "Noch etwas" druecken: links neben Bezahlen
func noch() -> void:
	var h: Control = m.saeulen_ui._sch
	for i in 4: if h._i >= 0 and str(h._f[h._i].get("art", "")) != "noch": await richtung(KEY_LEFT if str(h._f[h._i].get("art", "")) == "zahlen" else KEY_DOWN)
	await enter("karte")
## Der kurze Weg: Hier essen, Gericht, Bezahlen. Drei Tasten, die Nummer und das Zahlen laufen von selbst
func bestelle() -> void:
	var u: Node = m.saeulen_ui; await enter("karte"); await pfeile(Vector2(380, 320)); await enter("gericht"); await enter("nummer"); await bis(500, func() -> bool: return st() == 2); await takte(30); await tipp(KEY_ENTER); await bis(120, func() -> bool: return not u.offen()); await takte(40)
func setz_dich(p: Dictionary) -> void:
	ok("zum Platz %d" % p.nr, await lauf(m.v2(p.gang), .3)); await schau(m.v2(p.ort)); ok("Hinweis Hinsetzen", text() == "Hinsetzen", "\"%s\" bei %s" % [text(), m.lokal(f.global_position)]); await eff(); ok("sitzt", await bis(700, func() -> bool: return f.sitz.sitzt()))
func t_umsetzen(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); await hinein(); await an_die_saeule(1); await bestelle(); await lauf(Vector2(5.4, 2.0), .5); await setz_dich(platz_nah(Vector2(6.4, 2.0))); var a: int = m.netz.mein_platz(); ok("Essen kommt", await bis(2400, func() -> bool: return st() == 4)); await takte(60); await eff(); await takte(340); var vor: Array = m.netz.meine().stufen.duplicate()
	await auf(); ok("steht mit Tablett", await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt() and st() == 5); await takte(20); ok("Platz frei", m.netz.platz_von(a) == 0); var p := {}; var w := 99.0
	for q: Dictionary in m.orte.plaetze: var d: float = m.v2(q.gang).distance_to(m.lokal(f.global_position)); if q.art == "stuhl" and int(q.tisch) != int(m.orte.plaetze[a - 1].tisch) and d < w: w = d; p = q
	await setz_dich(p); ok("Tablett steht wieder", await bis(400, func() -> bool: return st() == 4 and not f.sitz.traegt()), "Stand %d am Platz %d" % [st(), m.netz.mein_platz()]); await takte(60); await eff(); await takte(640); var nach: Array = m.netz.meine().stufen; ok("isst weiter", range(vor.size()).any(func(i: int) -> bool: return nach[i] > vor[i]), "%s -> %s" % [vor, nach]); var tab: Node3D = m.tablett_von(m.netz.ich()); ok("Tablett auf seinem Platz", tab != null and tab.global_position.distance_to(m.platz(m.netz.mein_platz()).tablett.origin) < .05, "Platz %d statt %d" % [m.netz.mein_platz(), a])
	await auf(); await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(20); f.zum_moped(); await takte(60); ok("weg auf dem Moped: nichts offen", m.netz.bestellungen().is_empty() and not f.sitz.traegt())
func t_pause(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); await hinein(); var u: Node = await an_die_saeule(1); u.ruhe_s = 4.0; await enter("karte"); await takte(300); ok("Bist du noch da?", u._sch.frage > 0, "noch %d s" % u._sch.frage); await tipp(KEY_SPACE); await takte(10); ok("Taste: weiter, sonst nichts", u._sch.frage == 0 and schirm() == "karte", schirm()); await takte(1300); ok("ohne Antwort geht sie zu", not u.offen()); await takte(60); ok("frei", m.netz.saeule_von(1) == 0 and f.halt.is_empty()); u.ruhe_s = 45.0; await hinaus()
func t_pad(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); _pad = true; await hinein(); var u: Node = await an_die_saeule(1); var c := ct(); await enter("karte"); await pfeile(Vector2(380, 320)); await enter("gericht"); await pad(JOY_BUTTON_B); await takte(20); ok("B geht zurueck", schirm() == "karte", schirm()); await pfeile(Vector2(380, 320))
	await enter("gericht"); await noch()
	await pfeile(Vector2(690, 1510)); await enter("korb"); var soll: int = u._sch.summe(); await enter("nummer"); ok("bezahlt", await bis(600, func() -> bool: return st() == 2), "%d ct" % (c - ct())); ok("auf den Cent genau", c - ct() == soll); await takte(30); await pad(JOY_BUTTON_A); await bis(120, func() -> bool: return not u.offen()); await takte(40)
	await lauf(Vector2(5.4, 2.0), .5); await setz_dich(platz_nah(Vector2(6.4, 2.0))); ok("Essen kommt", await bis(2400, func() -> bool: return st() == 4)); await takte(60); await eff(); await takte(340); ok("Knopf beisst ab", m.netz.meine().stufen.any(func(x: int) -> bool: return x >= 1), str(m.netz.meine().stufen)); await auf(); ok("steht mit Tablett", await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt(), "%s %s %s %s" % [f.zustand, f.sitz.phase, be.wahl, f.halt]); await takte(20); var r: Dictionary = m.orte.rueckgabe[0]
	ok("zur Rueckgabe", await lauf(m.v2(r.steh) + Vector2(0, .35), .3)); await schau(m.v2(r.ort)); await eff(); ok("abgegeben", await bis(900, func() -> bool: return st() == 0 and not f.sitz.traegt())); await takte(60); await hinaus(); _pad = false; stick(0, 0)
## Wie core/main.gd _to_menu() und _on_continue(): Figur und Moped weg, etwas spaeter neue. Game.state bleibt dasselbe Objekt
func hauptmenue(online := false) -> void:
	var o: Vector3 = bike.global_position; f.merken(); g.fuss = null; f.queue_free(); bike.queue_free(); g.player = null; g.in_menu = true; rig.queue_free(); await takte(40); g.in_menu = false
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(o, 0.0); f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike)
	if online: g.state.erase("zufuss")
	else: f.laden()
	rig = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(rig); rig.follow(bike); await takte(60)
func iss_auf_und_weg() -> void:
	await takte(30); await eff(); ok("isst", await bis(900, func() -> bool: return m.netz.meine().stufen.any(func(x: int) -> bool: return x >= 1))); await auf(); ok("steht mit Tablett", await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt()); await takte(20)
	var r: Dictionary = m.orte.rueckgabe[0]; await lauf(m.v2(r.steh) + Vector2(0, .35), .3); await schau(m.v2(r.ort)); await eff(); ok("abgegeben", await bis(900, func() -> bool: return st() == 0 and not f.sitz.traegt())); await takte(30)
func t_weiter(_pl: Array[int]) -> void:
	await bereit()
	for lage: String in str(arg.get("lagen", "hand,wartet,isst,traegt,saeule,moped")).split(","):
		print("  == ", lage); g.state.money = 200; g.state["mcd_ct"] = 0; g.state.erase("mcd_letzt"); await zum_laden(); await hinein(); var c := ct(); var u: Node = await an_die_saeule(1); var p := {}
		if lage == "saeule":
			await enter("karte"); await pfeile(Vector2(380, 320))
			await enter("gericht"); await noch()
			await pfeile(Vector2(690, 1510)); await enter("korb"); await enter("nummer"); ok("Nummer genommen, noch nicht bezahlt", st() == 1)
		else: await bestelle()
		if lage in ["wartet", "isst", "traegt"]:
			await lauf(Vector2(5.4, 2.0), .5); p = platz_nah(Vector2(6.4, 2.0)); await setz_dich(p); await bis(500, func() -> bool: return st() == 3)
			if lage != "wartet": await bis(2400, func() -> bool: return st() == 4); await takte(420)
			if lage == "traegt": await auf(); await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(20)
		var vor := st(); var n := int(m.netz.meine().get("n", 0)); var stuhl := int(p.get("stuhl", 0)); await hauptmenue(lage == "moped")
		if stuhl > 0: ok("Stuhl steht wieder am Tisch", m.stuhl_jetzt(stuhl).origin.distance_to(m.stuhl(stuhl).origin) < .02)
		if lage == "moped": ok("auf dem Moped: Geld zurueck, nichts offen", await bis(200, func() -> bool: return m.netz.bestellungen().is_empty()) and ct() == c and not g.state.has("mcd_offen"), "%d statt %d ct" % [ct(), c]); continue
		if lage == "saeule": ok("nichts bezahlt, nichts offen", st() == 0 and ct() == c and not f.sitz.traegt() and m.netz.saeule_von(1) == 0, "Stand %d, %d ct" % [st(), ct() - c]); await hinaus(); continue
		var k: Node3D = f.sitz.traegt_was(); print("   nach Weiter: Stand %d -> %d, in der Hand %s, steht bei %s" % [vor, st(), k, m.lokal(f.global_position)]); await knips("20_weiter_" + lage)
		if lage in ["hand", "traegt"]: var a: float = (f.gang.hand_welt("l").origin as Vector3).distance_to(k.global_position) if k else 9.0; ok("wieder in der Hand", k != null and k == (m.besuch.nummer_knoten(n) if lage == "hand" else m.tablett_von(m.netz.ich())) and a < .35, "%.2f m von der Hand" % a)
		if lage == "traegt": ok("nur das Tablett, keine Nummer mehr dabei", m.besuch.nummer_knoten(n) == null)
		ok("noch kein Hinweis draussen", text() == "", text()); await lauf(Vector2(4.9, -2.4), .4); ok("hinein", await lauf(Vector2(4.9, 1.9), .4)); await lauf(Vector2(5.4, 2.0), .5); await setz_dich(p if not p.is_empty() else platz_nah(Vector2(6.4, 2.0))); ok("Essen kommt", await bis(2400, func() -> bool: return st() == 4), "Stand %d" % st())
		ok("Tablett vor ihm", await bis(540, func() -> bool: return m.tablett_von(m.netz.ich()) != null and m.tablett_von(m.netz.ich()).global_position.distance_to(m.platz(m.netz.mein_platz()).tablett.origin) < .3), str(m.tablett_von(m.netz.ich()))); await iss_auf_und_weg(); ok("bezahlt genau einmal, nichts offen", ct() < c and m.netz.bestellungen().is_empty() and not g.state.has("mcd_offen"), "%d ct" % (c - ct())); await hinaus()
## Leertaste zu jedem Zeitpunkt beim Essen: er steht immer auf, kein Druck geht verloren
func t_aufstehen(_pl: Array[int]) -> void:
	await bereit(); await zum_laden(); await hinein(); await an_die_saeule(1); await bestelle(); await lauf(Vector2(5.4, 2.0), .5); var p := platz_nah(Vector2(6.4, 2.0)); var i := 0
	for n: int in [2, 4, 12, 25, 295, 305]:
		await lauf(m.v2(p.gang), .3); await schau(m.v2(p.ort)); await eff(); var s: bool = await bis(700, func() -> bool: return f.sitz.sitzt()); var da: bool = await bis(2400, func() -> bool: return st() == 4); await takte(n); var was := "%s tun %s wartet \"%s\" wahl %s" % [f.sitz.phase, str(f.sitz._tun.map(func(x: Variant) -> String: return str(x).left(40))), be._wartet, be.wahl]
		await auf(); ok("%d nach %d Bildern" % [i, n], s and da and await bis(900, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt() and st() == 5, was + " danach Zustand %d %s traegt %s Stand %d wartet %s" % [f.zustand, f.sitz.phase, f.sitz.traegt(), st(), be._wartet]); await takte(20); i += 1
		if f.zustand != f.Z.LAUFEN: await auf(); await bis(900, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(20)
