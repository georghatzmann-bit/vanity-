extends SceneTree
## MAXI, der ganze Ablauf ohne Bild und ohne Stadt (Gelaende aus den Kartenhoehen): antreten, alle vier Handgriffe, anspringen, mitfahren, ausgehen, neuer Platz.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_maxi.gd -- [platz: Nummer in ORTE]
## Misst Haende und Fuss am Ding (mm), Spruenge der Figuren (m je Bild), Dauer je Phase, Tempo und Abstand beim Mitfahren, wo er am Ende steht, Geld und Halt.
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Studio := preload("res://dev/maxi_studio.gd")
var g: Node; var kern: Node3D; var M: Node3D; var b: Node3D; var f: Node3D; var fehler := 0; var _boden_da := {}
func _initialize() -> void: _lauf.call_deferred()
func soll(ok: bool, was: String) -> void:
	print(("  OK     " if ok else "  FEHLER ") + was); if not ok: fehler += 1
func bilder(n: int) -> void: for i in n: await physics_frame; await process_frame
func boden(m: Vector2) -> void:          # Kollision aus den Kartenhoehen, 48-m-Kacheln
	for i in range(-1, 2):
		for j in range(-1, 2):
			var k := Vector2i((m / 48.0).floor()) + Vector2i(i, j); if _boden_da.has(k): continue
			_boden_da[k] = true; var p := PackedVector3Array(); var n := 16
			for a in n:
				for c in n:
					var q := []; for e: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]: var w := Vector2(k) * 48.0 + (Vector2(a, c) + e) * 3.0; q.append(Vector3(w.x, Strecke.hoehe(w), w.y))
					for e: int in [0, 1, 2, 0, 2, 3]: p.append(q[e])
			var s := StaticBody3D.new(); s.collision_layer = 1; var cs := CollisionShape3D.new(); var sh := ConcavePolygonShape3D.new(); sh.set_faces(p); sh.backface_collision = true; cs.shape = sh; s.add_child(cs); root.add_child(s)
func hin(p: Vector2, gier := 0.0) -> void: boden(p); await physics_frame; b.teleport(Vector3(p.x, Strecke.hoehe(p) + .05, p.y), gier); await bilder(20)
func bis(p: Array, sek: float) -> bool:
	for i in int(sek * 60): if M.z.p in p: return true
	else: await bilder(1)
	return M.z.p in p
func _lauf() -> void:
	var a := OS.get_cmdline_user_args(); g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.stufe_auto = false; g.state = g.new_state(); load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	var w := Studio.Welt.new(); root.add_child(w); w.sys = {ground = Studio.Boden.new()}; w.add_child(w.sys.ground); g.world = w; var cam := Camera3D.new(); root.add_child(cam); cam.current = true
	g.state.bikes = {"s51": g.stock_config("s51")}; g.state.current = "s51"; g.state.money = 100; g.state.owned = {"s51": {}}; var ec: Node = load("res://scripts/career/economy.gd").new(); root.add_child(ec); ec.add_to_group("economy")
	boden(Vector2(0, 0)); b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.config()); g.player = b; f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(b); await hin(Vector2(-1200, -1500))
	kern = load("res://scripts/life/freunde.gd").new(); kern.auch_im_menue = true; root.add_child(kern); M = kern.leute.maxi; var ges := []; root.get_node("Events").say.connect(func(_w: String, t: String, _s: float) -> void: ges.append(t))
	soll(await bis(["steht"], 8.0), "Maxi steht nach %.1f s an Platz %d (%s)" % [M._t, M.z.o, M.ORTE[M.z.o][3]]); if a.size() > 0: M._setze("steht", {o = int(a[0])})
	var geld: float = g.state.money; var arten := ["kerze", "kabel", "kette", "sprit", "kerze"]
	for nr in 5:
		var o := Vector2(M.ORTE[M.z.o][0], M.ORTE[M.z.o][1]); var d: Vector2 = M._richtung(M.z.o); var re := Vector2(-d.y, d.x); print("== Runde ", nr + 1, " Platz ", M.ORTE[M.z.o][3], " ", arten[nr]); boden(o); await hin(o - d * 5.0 - re * 1.6, deg_to_rad(M.ORTE[M.z.o][2]))
		for i in 600: await bilder(1); if is_instance_valid(M.n): break
		soll(is_instance_valid(M.n) and is_instance_valid(M.figur), "geladen"); if not is_instance_valid(M.n): break
		if nr == 0 and not "kurz" in a: await _antreten()
		soll(kern.hinweis_moped() == "Absteigen" or b.global_position.distance_to(M.ort()) > 4.0, "Hinweis auf dem Moped: '%s'" % kern.hinweis_moped()); f.absteigen()
		for i in 300: await bilder(1); if f.zustand == f.Z.LAUFEN: break
		soll(f.zustand == f.Z.LAUFEN, "abgestiegen"); var seite: float = [1.0, -1.0, -1.0, -1.0, 1.0][nr]; var p: Vector2 = o - d * .4 + re * 1.45 * seite; f.global_position = Vector3(p.x, M.n.global_position.y + .05, p.y); await bilder(30)
		soll(kern.f_meins() and f.hinweis().get("text", "") == "Maxi helfen", "F-Hinweis: " + str(f.hinweis())); M.z.a = M.Hilfe.ARTEN[posmod(M.Hilfe.ARTEN.find(arten[nr]) - (1 if M.z.n > 0 else 0), 4)]; seed(4)
		if nr < 4 and not "kurz" in a: await _aufhoeren(arten[nr], nr)
		var ev := InputEventAction.new(); ev.action = "interagieren"; ev.pressed = true; f._unhandled_input(ev) if f.has_method("_unhandled_input") else kern.druck(); await bilder(2); if M.z.p != "hilft": print("   (Taste nicht angekommen, direkt)"); kern.druck(); await bilder(2)
		M.z.a = arten[nr]; if M.hilfe and M.hilfe.art != arten[nr]: M.nimm(M.z.merged({p = "steht"}, true)); M.nimm(M.z.merged({p = "hilft", h = 1}, true)); M._pt = 0.0
		soll(M.z.p == "hilft" and M.hilfe != null, "hilft: " + str(M.z)); await _helfen(arten[nr])
		await _los(nr); if nr == 0 or nr == 4: await _fahren(d, nr == 4)
		else: M.fahrer.aus(); M._setze("aus", {e = []}); await bis(["aus"], 2.0)
		for i in 400: await bilder(1); if M._stufe == 3: break
		soll(M._stufe == 3 and M.figur.g.r != null, "nach dem Ausgehen abgestiegen (Stufe %d)" % M._stufe); print("   Geld ", g.state.money, " geholfen ", kern.fach("maxi").geholfen, "  Teile ", g.state.owned)
		f.aufs_moped(); var weit := o + Vector2(700, 700) if nr % 2 == 0 else o - Vector2(700, 700); await hin(weit); var alt: int = M.z.o; soll(await bis(["weg"], 14.0), "weg, wenn keiner mehr da ist (nach %.0f s Pause wieder)" % M._pause); await bilder(5); soll(not is_instance_valid(M.n), "Modell abgegeben"); M._pause = 1.0; soll(await bis(["steht"], 14.0) and M.z.o != alt, "steht wieder, Platz %d statt %d" % [M.z.o, alt])
	soll(g.state.money > geld + 40, "Geld dazu: %d" % int(g.state.money - geld)); soll((g.state.owned.s51 as Dictionary).size() == 1, "beim fuenften Mal ein Teil: " + str(g.state.owned.s51.keys()))
	print("Saetze (", ges.size(), "): ", ges.slice(0, 40)); print("MAXI: %d Fehler" % fehler); quit(fehler)
var _pos := {}
func sprung(n: String, p: Vector3) -> float: var d: float = (_pos[n] as Vector3).distance_to(p) if _pos.has(n) else 0.0; _pos[n] = p; return d
func becken(r: Node3D) -> Vector3: return r.global_transform * (r.P[0] as Vector3)
func _antreten() -> void:
	var tr := 0; var hf := 0.0; var hl := 0.0; var hr := 0.0; var sp := 0.0; var war := false; _pos.clear(); var win := false; var kwm := 0.0; var y0 := 9.0; var y1 := 0.0
	for i in 60 * 26:
		await bilder(1); var ga: RefCounted = M.figur.g; if M._treten and not war: tr += 1
		if i % 40 == 0 and "zeig" in OS.get_cmdline_user_args(): print("   t %.1f k_t %.2f stufe %d treten %s tritt %.2f kw %.2f wink %.1f nah %.1f lt %.1f da %s" % [i / 60.0, M._k_t, M._stufe, M._treten, ga.tritt_k, M._kw, M._wink, M._nah().d, M._lt, M.geladen])
		war = M._treten; win = win or M.figur._ge == "winken"; kwm = maxf(kwm, M._kw); if M.figur.r.get("skel") == null: continue
		if ga.tritt_k > .99: hf = maxf(hf, ga.fuss_fehler); y0 = minf(y0, becken(M.figur.r).y - M.n.global_position.y); y1 = maxf(y1, becken(M.figur.r).y - M.n.global_position.y)
		if ga.greif.has("l") and ga.greif.l.k > .99 and M._treten: hl = maxf(hl, ga.fehler.l)
		if ga.greif.has("r") and ga.greif.r.k > .99 and M._treten: hr = maxf(hr, ga.fehler.r)
		if i > 5: sp = maxf(sp, sprung("becken", becken(M.figur.r)))
	soll(tr >= 2, "tritt in Reihen: %d in 26 s, Kickstarter %.2f rad" % [tr, kwm]); soll(hf < .02, "Fuss auf dem Pedal: %.0f mm" % (hf * 1000)); soll(hl < .03 and hr < .03, "Haende am Lenker %.0f mm, Bank %.0f mm" % [hl * 1000, hr * 1000]); soll(sp < .04, "Becken groesster Sprung %.0f mm je Bild, Hub %.2f..%.2f m" % [sp * 1000, y0, y1]); soll(win, "winkt, wenn einer kommt")
## Mitten im Handgriff aufhoeren: vor .5 s passiert nichts, danach sofort. Kein Geld, der Spieler laeuft los, Maxi steht wieder an seinem Platz, und es ist noch derselbe Handgriff
func _aufhoeren(art: String, nr: int) -> void:
	var taste: String = ["gas", "interagieren", "links", "interagieren"][nr]; var wann: float = [.3, 2.5, 4.0, 7.0][nr]; var geld: float = g.state.money; var n0: int = M.z.n; var al: String = M.z.a; var t := 0.0; var o: Vector3 = f.global_position; var figur_: Node3D = M.figur.r
	M._noch = true; M.z.a = art; kern.druck(); await bilder(1); soll(M.z.p == "hilft" and M.hilfe != null and M.z.a == art and f.hinweis().get("text", "") == "Aufhören", "%s: Hinweis beim Helfen: %s" % [art, f.hinweis()])
	while t < wann: await bilder(1); t += 1.0 / 60.0
	soll(M.z.p == "hilft", "hilft noch nach %.1f s" % t); Input.action_press(taste); var ab := 0.0; _pos.clear(); var sp := 0.0; var spm := 0.0; sprung("h", becken(f.gang.r)); sprung("m", becken(figur_))
	while M.z.p == "hilft" and ab < 3.0: await bilder(1); ab += 1.0 / 60.0; sp = maxf(sp, sprung("h", becken(f.gang.r))); spm = maxf(spm, sprung("m", becken(figur_)))
	soll(M.z.p == "steht" and ab < (.05 if wann > .5 else .3), "Taste %s: aufgehoert nach %.2f s (%.2f s nach dem Anfang)" % [taste, ab, t + ab]); soll(M.hilfe == null and not "maxi" in f.halt and f.gang.haltung == Callable() and int(M.z.h) == 0 and int(M.z.n) == n0, "Spieler ist wieder frei")
	for i in 240:
		await bilder(1); if i == 60: Input.action_release(taste)
		sp = maxf(sp, sprung("h", becken(f.gang.r))); spm = maxf(spm, sprung("m", becken(figur_)))
	var weg := Vector2(f.global_position.x - o.x, f.global_position.z - o.z).length(); var st: Vector3 = M.X() * M.STAND; soll(sp < .08 and spm < .06, "Spruenge beim Aufhoeren: Helfer %.0f mm, Maxi %.0f mm" % [sp * 1000, spm * 1000]); soll(taste == "interagieren" or weg > .8, "danach laeuft der Spieler los (%.1f m)" % weg)
	soll(Vector2(st.x - M.figur.global_position.x, st.z - M.figur.global_position.z).length() < .13 and not M._kommt, "Maxi steht wieder an seinem Platz"); soll(M.z.p == "steht" and g.state.money == geld, "kein Geld, er wartet weiter"); soll(M.get_children().filter(func(k: Node) -> bool: return k is Node3D and k.top_level and k != M.figur).is_empty(), "kein Werkzeug bleibt liegen"); soll(absf(M.fahrer.einschlag) < .01, "Lenker gerade")
	kern.druck(); if M.z.p != "hilft": f.global_position = o; await bilder(20); kern.druck()
	await bilder(1); soll(M.z.p == "hilft" and M.z.a == art, "noch einmal helfen: derselbe Handgriff (%s)" % M.z.a); M._abbruch(); await bilder(2); f.global_position = o; M.z.a = al; await bilder(30)
func _helfen(art: String) -> void:
	var t := 0.0; var hf := 0.0; var sp := 0.0; _pos.clear(); var st := {}; var nah := 9.0; var spm := 0.0; var wo := ""
	if "zeig" in OS.get_cmdline_user_args(): await bilder(3); print("   hilfe r ", M.hilfe.r, " wirt.r ", M.hilfe.wirt.r, " an ", M.hilfe._an, " hal ", M.hilfe.wirt.haltung, " f.gang gleich ", f.gang == M.hilfe.wirt, " zust ", f.zustand)
	while M.z.p == "hilft" and t < 45.0:
		await bilder(1); t += 1.0 / 60.0; var h: RefCounted = M.hilfe; if h == null or h.r == null: continue
		st[h.stufe] = st.get(h.stufe, 0.0) + 1.0 / 60.0; if h.gemessen > hf: hf = h.gemessen; wo = "%.1f s %s" % [h.t, "l" if h.fehler.l > h.fehler.r else "r"]
		var d := sprung("h", becken(h.r)); if d > sp: sp = d
		spm = maxf(spm, sprung("m", becken(M.figur.r))); nah = minf(nah, Vector2(h.ort.x - M.figur.global_position.x, h.ort.z - M.figur.global_position.z).length())
	soll(t < 30.0, "%s dauert %.1f s, Stufen %s" % [art, t, st]); soll(hf < .035, "Haende am Ding: groesster Abstand %.0f mm (%s)" % [hf * 1000, wo]); soll(sp < .06 and spm < .06, "Spruenge: Helfer %.0f mm, Maxi %.0f mm" % [sp * 1000, spm * 1000]); soll(nah > .42, "Abstand Helfer zu Maxi mindestens %.2f m" % nah); await bilder(2); soll(not "maxi" in f.halt and f.gang.haltung == Callable(), "Spieler ist wieder frei"); soll(f.global_position.distance_to(M.n.global_position) < 2.6, "steht noch am Moped (%.2f m)" % f.global_position.distance_to(M.n.global_position))
func _los(nr: int) -> void:
	var t := 0.0; var sp := 0.0; var wo := ""; _pos.clear(); var an := -1.0; var nah := 9.0
	while M.z.p == "an" and t < 14.0:
		await bilder(1); t += 1.0 / 60.0; if M.fahrer.an and an < 0.0: an = t
		var d := sprung("m", becken(M.figur.r)); if d > sp: sp = d; wo = "%.2f s Stufe %d" % [t, M._stufe]
		nah = minf(nah, Vector2(f.global_position.x - M.figur.r.global_position.x, f.global_position.z - M.figur.r.global_position.z).length())
	soll(M.z.p == "wartet" and M._stufe == 5 and M._sitz, "laeuft nach %.1f s, sitzt (Stufe %d, %.1f s)" % [an, M._stufe, t]); soll(sp < .07, "groesster Sprung beim Anspringen und Aufsteigen %.0f mm (%s)" % [sp * 1000, wo]); soll(nah > .40, "Abstand zu dir %.2f m" % nah); if nr != 0 and nr != 4: await bilder(30)
func _fahren(_d: Vector2, rast := false) -> void:          # rast: unterwegs 60 s stehen bleiben, dabei darf er nichts vom Fahren rufen
	var stehen := []; var rollen := []; var hoert := func(_w: String, t_: String, _s: float) -> void: (stehen if M.fahrer.v < .5 else rollen).append(t_)
	root.get_node("Events").say.connect(hoert)
	f.aufs_moped(); await bilder(5); var o := Vector2(M.n.global_position.x, M.n.global_position.z); var r: Dictionary = {}; for k in 6: r = Strecke.route(o + M._richtung(M.z.o) * 6.0, M._platz((M.z.o + 2 + k) % 12)); if (r.pts as PackedVector2Array).size() > 3: break
	var pts := Strecke.gleich(r.pts, 1.0); var x := 0.0; var t := 0.0; var vm := 0.0; var am := 0.0; var sp := 0.0; var wm := 0.0; var gier := NAN; var nm := 0.0; b.freeze = true; var alt := Vector2.INF; var hm := 0.0; var tm := 0.0
	while t < 150.0 and M.z.p in ["wartet", "faehrt"]:
		if "zeig" in OS.get_cmdline_user_args() and int(t * 60.0) % 300 == 0: print("   t %.0f x %.0f p %s s %.0f v %.1f d %.1f | %d ms" % [t, x, M.z.p, M.fahrer.s, M.fahrer.v, M.fahrer.ort.distance_to(Vector2(b.global_position.x, b.global_position.z)), Time.get_ticks_msec()])
		await bilder(1); t += 1.0 / 60.0; M._weg_s = 420.0; tm = maxf(0.0, tm - 5.0 / 60.0) if rast and t > 14.0 and t < 74.0 else minf(tm + 2.0 / 60.0, minf(9.5 + 3.0 * sin(t * .3), sqrt(maxf(0.0, 2.0 * 3.0 * (pts.size() - 4.0 - x))))); x += tm / 60.0; var i := mini(int(x), pts.size() - 2); var p := pts[i].lerp(pts[i + 1], minf(x - i, 1.0)); b.global_position = Vector3(p.x, Strecke.hoehe(p) + .3, p.y); if M.z.p != "faehrt": continue
		var q := Vector2(M.n.global_position.x, M.n.global_position.z); if alt != Vector2.INF: sp = maxf(sp, q.distance_to(alt))
		alt = q; vm = maxf(vm, M.fahrer.v); am = maxf(am, q.distance_to(p)); var gi: float = M.n.global_rotation.y; if not is_nan(gier): wm = maxf(wm, absf(wrapf(gi - gier, -PI, PI)) * 60.0)
		gier = gi; nm = maxf(nm, absf(M.fahrer._lean)); hm = maxf(hm, absf(M.n.global_position.y - Strecke.hoehe(q)))
	root.get_node("Events").say.disconnect(hoert); if rast: soll(stehen.size() > 0 and stehen.filter(func(x: String) -> bool: return x in M.saetze.fahrt).is_empty(), "60 s Pause unterwegs, im Stand sagt er: " + str(stehen)); soll(rollen.filter(func(x: String) -> bool: return x in M.saetze.rast).is_empty(), "beim Fahren sagt er: " + str(rollen))
	soll(M.z.p == "aus", "faehrt mit: %.0f m in %.0f s, hoechstens %.0f km/h, dann aus" % [M.fahrer.s, t, vm * 3.6]); soll(am < 45.0, "bleibt dran: hoechstens %.0f m Abstand" % am); soll(sp < .40, "groesster Weg je Bild %.2f m" % sp); soll(wm < 2.6, "dreht hoechstens %.1f rad/s, Schraeglage %.2f" % [wm, nm]); soll(hm < .25, "auf dem Boden (%.2f m)" % hm)
	for i in 900: await bilder(1); if M.fahrer.steht(): break
	var e: Vector2 = M.fahrer.ort; var n: Dictionary = Strecke.naechste(e, 20.0); soll(not Strecke.im_haus(e, .5), "steht nicht im Haus"); print("   steht %.1f m neben der Mitte, Fahrbahn %.1f m breit" % [n.get("dist", -1.0), float(root.get_node("Geo").map.roads[n.road].w) if not n.is_empty() else -1.0]); b.freeze = false; b.teleport(b.global_position, 0.0); await bilder(5)
