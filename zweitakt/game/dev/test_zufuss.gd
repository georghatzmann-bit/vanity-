extends SceneTree
## ZU FUSS (scripts/bike/zufuss.gd) ohne Bild: echtes Moped, Haeuser, Zaeune, Laternen.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_zufuss.gd -- [--teil=kern|treppe|springen|spiel|weg|polizei|alles] [--mal=200] [--min=30] [--saat=1] [--sys=ground,buildings,props]
## kern: so oft auf- und absteigen an zufaelligen Orten, Stufe, Sturz, Auto, Umkippen, Speichern und Laden, Zurueckholen. weg: so viele Minuten Zufallslauf ohne Steckenbleiben und ohne Durchfallen.
## treppe (auch in kern): auf eine Treppe zurennen, aus vielen Entfernungen, hinauf und hinunter. Der Kopf darf in keinem Bild absacken
## polizei: Kontrolle, Jagd zu Fuss, Moped mitgenommen und ausgeloest [--nur=kontrolle,stehen,jagd,moped,schild,geld,speichern] [--bilder]
## freunde: mit Mitspielern springt niemand zurueck aufs Moped (R, Pausemenue, Feststecken)
## springen: aus dem Stand und Lauf, ueber Zaun, Bank, Mauer, hinauf auf eine Rampe, was zu hoch oder zu gefaehrlich ist, geht nicht
## netz: --teil=netz (ohne --fixed-fps!) startet einen zweiten Prozess als Mitspieler
var g: Node; var bike: Node3D; var f: Node3D; var w: Node3D; var fails := 0; var checks := 0; var arg := {}; var rng := RandomNumberGenerator.new(); var net: Node; var meld: Array[String] = []
func _initialize() -> void: _run.call_deferred()
func ok(name_: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	print("   %s %s  %s" % ["OK    " if gut else "FEHLER", name_, info])
func takte(n: int) -> void: for i in n: await physics_frame
func bis(n: int, c: Callable) -> bool:
	for i in n:
		await physics_frame; if c.call(): return true
	return false
func y(p: Vector3) -> float: return w.sys.ground.ground_y(p.x, p.z, p.y)
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var q := a.trim_prefix("--").split("="); arg[q[0]] = q[1] if q.size() > 1 else "ja"
	var t0 := Time.get_ticks_msec(); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true; load("res://scripts/core/input_setup.gd").setup(); rng.seed = int(arg.get("saat", "1"))
	root.get_node("Events").toast.connect(func(a: String, b: String, _c: String) -> void: meld.append(a + ": " + b))
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco); w = load("res://scripts/world/world.gd").new(); root.add_child(w); await w.build(Array(str(arg.get("sys", "ground" if arg.get("teil") == "netz" else "ground,buildings,props")).split(","))); g.world = w
	g.in_menu = false; await _neu(Vector2(15, 975), -.6); print("Welt steht nach %.1f s" % ((Time.get_ticks_msec() - t0) * .001)); var teil := str(arg.get("teil", "alles")).split(",")
	if "netz" in teil or arg.has("gast"): await _netz()
	if "freunde" in teil or "alles" in teil: await _freunde()
	if "kern" in teil or "alles" in teil: await _kern()
	if "treppe" in teil: await _steh(); f.absteigen(); await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(30); await _anlauf()
	if "springen" in teil or "alles" in teil: await _springen()
	if "spiel" in teil or "alles" in teil: await _spiel()
	if "polizei" in teil or "alles" in teil: await _polizei()
	if "weg" in teil or "alles" in teil: await _weg()
	if checks == 0 and not arg.has("gast"): fails += 1; print("   FEHLER es wurde gar nichts geprueft")
	if not arg.has("gast"): print("\n%d Pruefungen, %d Fehler, %.0f s" % [checks, fails, (Time.get_ticks_msec() - t0) * .001])
	quit(mini(fails, 100))
func _neu(p: Vector2, yaw: float, laden := false) -> void:
	if is_instance_valid(f): f.queue_free(); bike.queue_free(); g.fuss = null; await process_frame
	bike = load("res://scripts/bike/bike.gd").new(); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(Vector3(p.x, y(Vector3(p.x, INF, p.y)) + .05 if false else w.sys.ground.ground_y(p.x, p.y) + .05, p.y), yaw)
	f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); if laden: f.laden()
	await takte(40)
## Zufaelliger Ort an einer Strasse oder einem Weg, etwas daneben
func _ort() -> Array:
	var geo := root.get_node("Geo"); var ro: Array = geo.map.roads; for i in 200:
		var r: Dictionary = ro[rng.randi() % ro.size()]; if r.k in ["motorway", "motorway_link"] or r.p.size() < 2: continue
		var k := rng.randi_range(1, r.p.size() - 1); var a := Vector2(geo.map.nodes[r.p[k - 1]][0], geo.map.nodes[r.p[k - 1]][1]); var b := Vector2(geo.map.nodes[r.p[k]][0], geo.map.nodes[r.p[k]][1]); if a.distance_to(b) < 3.0: continue
		var d := (b - a).normalized(); var p := a.lerp(b, rng.randf()) + Vector2(-d.y, d.x) * rng.randf_range(-3.5, 3.5); if absf(p.x) > 1450.0 or absf(p.y) > 1950.0: continue
		return [p, atan2(-d.x, -d.y) + rng.randf_range(-.6, .6)]
	return [Vector2(15, 975), 0.0]
func _kern() -> void:
	var mal := int(arg.get("mal", "200")); var gut := 0; var eng := 0; var schlecht: Array[String] = []; var max_weg := 0.0; var max_ruck := 0.0; var rutsch := 0.0; var zeit := 0; var hang := 0.0; var gemacht := 0; var spruenge := 0
	print("\n== %d mal absteigen und aufsteigen" % mal)
	while gemacht < mal:
		var o := _ort(); bike.teleport(Vector3(o[0].x, w.sys.ground.ground_y(o[0].x, o[0].y) + .05, o[0].y), o[1]); await takte(50); if bike.st.crashed or not (bike.st.contact_f and bike.st.contact_r) or absf(bike.st.speed) > .9: bike.crash.recover(bike); await takte(40); if bike.st.crashed or f.geht_ab() != "": spruenge += 1; continue
		var x0 := bike.global_transform; hang = maxf(hang, absf(asin(x0.basis.z.y))); meld.clear()
		if not f.absteigen(): eng += 1; gemacht += 1; continue
		gemacht += 1; var fehl := ""; if not await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN): fehl = "kommt nicht runter"
		await takte(30); var p := f.global_position; if absf(p.y - y(p)) > .75: fehl = "steht %.2f m neben dem Boden" % (p.y - y(p))
		if not f._frei(p + Vector3.UP * .05): fehl = "steht in einer Wand"
		if not bike.freeze or bike.st.engine_on: fehl = "Moped nicht abgestellt"
		var m0 := bike.global_position; f.gang.rutsch = 0.0; var a := rng.randf() * TAU; f.fern = {weg = Vector2(sin(a), cos(a)), rennen = rng.randf() < .4}; var alt: Vector3 = f.global_position; var ruck := 0.0
		for i in rng.randi_range(40, 130): await physics_frame; f._process(1.0 / 60.0); ruck = maxf(ruck, f.global_position.distance_to(alt)); alt = f.global_position
		f.fern = {weg = Vector2.ZERO}; await takte(15); f.fern = {}; rutsch = maxf(rutsch, f.gang.rutsch); max_ruck = maxf(max_ruck, ruck); if bike.global_position.distance_to(m0) > .002: fehl = "Moped ist gewandert"
		if f.global_position.y < y(f.global_position) - .8: fehl = "unter dem Boden"
		if f.global_position.distance_to(bike.global_position) > 1.9: f.zum_moped(); await takte(20)
		if f.global_position.distance_to(bike.global_position) > 3.2: fehl = "zum_moped() landet %.1f m weg" % f.global_position.distance_to(bike.global_position)
		var t := 0; f.aufsteigen(); while f.zustand != f.Z.FAHREN and t < 480: await physics_frame; t += 1
		zeit = maxi(zeit, t); if f.zustand != f.Z.FAHREN: fehl = "kommt nicht drauf (%d)" % f.zustand; f.aufs_moped()
		await takte(25); var d := Vector2(bike.global_position.x - x0.origin.x, bike.global_position.z - x0.origin.z).length(); max_weg = maxf(max_weg, d); if d > .6: fehl = "Moped %.2f m versetzt" % d
		if bike.rider.top_level or bike.rider.get("gang") != null or bike.freeze or bike.abgestiegen or bike.st.crashed: fehl = "Zustand nach dem Aufsteigen falsch %s %s %s %s %s" % [bike.rider.top_level, bike.rider.gang != null, bike.freeze, bike.abgestiegen, bike.st.crashed]
		if fehl == "": gut += 1
		elif schlecht.size() < 12: schlecht.append("%s bei %.0f/%.0f" % [fehl, o[0].x, o[0].y])
	ok("alle Male sauber", gut == mal - eng, "%d gut, %d mal zu eng (mit Hinweis), Moped hoechstens %.2f m versetzt, laengstes Aufsteigen %.1f s, steilster Ort %.0f Grad, uebersprungen %d" % [gut, eng, max_weg, zeit / 60.0, rad_to_deg(hang), spruenge])
	for s in schlecht: print("        ", s)
	ok("zu eng ist die Ausnahme", eng <= mal * .06, "%d" % eng); ok("Fuss am Boden rutscht nicht", rutsch < .0005, "%.5f m" % rutsch); ok("kein Sprung beim Laufen", max_ruck < .42, "%.2f m in einem Schritt" % max_ruck)
	await _einzeln()
## Treppe: Der Koerper geht auf einer geraden Linie, jeder Schritt ist genau eine Stufe. Frueher sackte er gehend je Schritt 51 cm ab und trat ueber zwei bis drei Stufen (Spanne 38,7 cm gegen die Treppenlinie),
## und die Pruefung "faellt nicht" merkte davon nichts
func _treppe_neu(o: Vector3, vor: Vector3, steil: float) -> Dictionary: return {o = o, vor = vor, steil = steil, tief = INF, hoch = -INF, ruck = 0.0, y = INF, schw = [false, false], fuss = [], knie = []}
func _treppe_takt(m: Dictionary, von: float, bis_: float) -> void:
	var r: Node3D = f.r; var p: Vector3 = r.global_transform * (r.P[0] as Vector3); var s: float = (p - m.o).dot(m.vor); var drin := s > von and s < bis_
	if drin: var y: float = p.y - m.o.y - s * m.steil; m.tief = minf(m.tief, y); m.hoch = maxf(m.hoch, y); m.ruck = maxf(m.ruck, absf(p.y - m.y) if m.y != INF else 0.0); m.y = p.y
	for i in 2:
		var u: bool = f.gang._schw[i]
		if m.schw[i] and not u and drin:
			var n: String = ["l", "r"][i]; var a: Vector3 = r.P[r.bi["thigh_" + n]]; var k: Vector3 = r.P[r.bi["calf_" + n]]; m.fuss.append(f.gang._fp[i]); m.knie.append(rad_to_deg((a - k).angle_to(k - (r.P[r.bi["foot_" + n]] as Vector3))))
		m.schw[i] = u
func _treppe_ok(m: Dictionary, wie: String) -> void:
	var stufe := 0.0; var gleich := 0; for i in range(1, m.fuss.size()): var h := absf(m.fuss[i].y - m.fuss[i - 1].y); stufe = maxf(stufe, h); if h < .05: gleich += 1
	ok("Treppe %s: Koerper sinkt und steigt gleichmaessig" % wie, m.hoch - m.tief < .08 and m.ruck < .035, "%.1f cm Spanne gegen die Treppenlinie, hoechstens %.1f cm je Bild" % [(m.hoch - m.tief) * 100, m.ruck * 100])
	ok("Treppe %s: eine Stufe je Schritt" % wie, m.fuss.size() >= 4 and stufe < .20 and gleich == 0, "%d Schritte, hoechster %.0f cm" % [m.fuss.size(), stufe * 100])
	if not m.knie.is_empty(): ok("Treppe %s: Knie gebeugt beim Aufsetzen" % wie, m.knie.min() > 9.0, "%.0f bis %.0f Grad" % [m.knie.min(), m.knie.max()])
## Auf die Treppe ZURENNEN. Die Pruefung oben startet hinunter immer am selben Punkt und fand nicht, dass der ganze Koerper je nach Anlauf an der ersten Stufe in einem Bild 8 bis 71 cm absackte
## (im Laufen sind beide Fuesse in der Luft, der landende bekam den Platz des anderen; oder er setzte beim Bremsen zu weit vorn auf). Darum: jeder Anlauf von 1,5 bis 2,6 m, dazu hin und her wie ein Spieler.
## Gemessen wird der Kopf von der ersten bis zur letzten Bewegung, also auch auf dem letzten Meter vor der Treppe. Und die stehenden Fuesse muessen dabei auf ihrem Platz stehen, sonst schwebt er nur
var _am := {}
func _anlauf_takt(wo: String) -> void:
	await physics_frame
	var r: Node3D = f.r; var k: float = f.kopf().y; var d: float = 0.0 if _am.y == INF else k - _am.y; _am.y = k
	if d < _am.ab: _am.ab = d; _am.wo = wo
	_am.auf = maxf(_am.auf, d); if d < -.03: _am.zahl += 1
	for i in 2:
		if f.gang._schw[i]: continue
		var kn: int = r.bi[["ball_l", "ball_r"][i]]; var b: Vector3 = r.global_transform * (r.P[kn] as Vector3); var e := b.distance_to(f.gang._fp[i] + Vector3.UP * (r.rh[kn].y + r._sohle - r.rh[r.bi[["foot_l", "foot_r"][i]]].y)); _am.fuss = maxf(_am.fuss, e); _am.n += 1; if e > .03: _am.daneben += 1
func _anlauf() -> void:
	var o := f.global_position + Vector3.UP * 60.0; var b := Basis(Vector3.UP, -.6); var vor := b * Vector3.FORWARD; var n := 9; var h := .17; var tie := .29; var unten := f.global_position; var teile: Array[Node] = [_kasten(o - Vector3.UP * .5, Vector3(40, 1, 40), 1)]          # hoch oben ist nichts im Weg
	for i in n - 1: teile.append(_kasten(o + vor * (i + .5) * tie + Vector3.UP * (h * (i + 1) - .75), Vector3(5, 1.5, tie), 2, b))
	var kante := (n - 1) * tie; teile.append(_kasten(o + vor * (kante + 4.0) + Vector3.UP * (h * n - .75), Vector3(5, 1.5, 8.0), 2, b)); await takte(3)
	for ab in [false, true]:
		var name_ := "hinunter" if ab else "hinauf"; var hin := -vor if ab else vor; var gi: float = wrapf(-.6 + (PI if ab else 0.0), -PI, PI); _am = {ab = 0.0, auf = 0.0, wo = "", zahl = 0, fuss = 0.0, n = 0, daneben = 0, y = INF}
		for cm in range(150, 261, 10):
			var p := o + vor * (kante + cm * .01) + Vector3.UP * h * n if ab else o - vor * cm * .01
			f.fern = {}; f._auf_die_fuesse(p + Vector3.UP * .01); f.gier = gi; f.gang.setze(p, gi); await takte(30); _am.y = INF; f.fern = {weg = Vector2(hin.x, hin.z), rennen = true}; var i := 0
			while i < 400 and ((f.global_position - o).dot(vor) > -.8 if ab else (f.global_position - o).dot(vor) < kante + .8): await _anlauf_takt("Anlauf %.1f m, Bild %d" % [cm * .01, i]); i += 1
			if i >= 400: _am.wo = "kommt nicht an (Anlauf %.1f m)" % (cm * .01); _am.ab = -9.0
		_anlauf_ok("rennend %s, Anlauf 1,5 bis 2,6 m" % name_)
	# hin und her, ohne Versetzen: immer eine andere Entfernung und Richtung
	var z := RandomNumberGenerator.new(); z.seed = 1; _am = {ab = 0.0, auf = 0.0, wo = "", zahl = 0, fuss = 0.0, n = 0, daneben = 0, y = INF}; f._auf_die_fuesse(o - vor * 2.5); f.gier = -.6; f.gang.setze(o - vor * 2.5, -.6); await takte(30)
	for lauf in 12:
		var ab := lauf % 2 == 1; var weit := z.randf_range(.8, 2.4) if ab else kante + z.randf_range(1.0, 2.6); var quer := z.randf_range(-.6, .6); var i := 0
		while i < 500 and ((f.global_position - o).dot(vor) > -weit if ab else (f.global_position - o).dot(vor) < weit):
			var q := clampf((quer - (f.global_position - o).dot(b.x)) * .4, -.4, .4); var w2 := (vor * (-1.0 if ab else 1.0) + b.x * q).normalized(); f.fern = {weg = Vector2(w2.x, w2.z), rennen = true}; await _anlauf_takt("Lauf %d, Bild %d" % [lauf, i]); i += 1
		if z.randf() < .4: f.fern = {}
		for k in z.randi_range(5, 60): await _anlauf_takt("nach Lauf %d" % lauf)
	_anlauf_ok("rennend hin und her"); f.fern = {}; for t in teile: t.queue_free()
	f._auf_die_fuesse(unten); f.gang.setze(unten, f.gier); await takte(20)
func _anlauf_ok(wie: String) -> void:
	ok("Treppe %s: Kopf sackt nicht ab" % wie, _am.ab > -.03 and _am.auf < .035, "faellt hoechstens %.1f cm je Bild (%s), steigt hoechstens %.1f, %d Bilder ueber 3 cm" % [-_am.ab * 100, _am.wo, _am.auf * 100, _am.zahl])
	ok("Treppe %s: stehende Fuesse stehen" % wie, _am.fuss < .09 and _am.daneben < _am.n * .01, "hoechstens %.1f cm neben ihrem Platz, in %d von %d Bildern mehr als 3 cm" % [_am.fuss * 100, _am.daneben, _am.n])
func _steh(p := Vector2(15, 975), yaw := -.6) -> void:
	if f.zustand != f.Z.FAHREN: f.aufs_moped()
	bike.teleport(Vector3(p.x, w.sys.ground.ground_y(p.x, p.y) + .05, p.y), yaw); await takte(50)
class Verbunden extends Node:
	var online := true
## Mit Freunden: kein Zurueckspringen aufs Moped, weder mit R noch ueber das Pausemenue noch beim Feststecken
func _freunde() -> void:
	var v := Verbunden.new(); root.add_child(v); var n0: Node = get_first_node_in_group("net"); if n0 != null: n0.remove_from_group("net")
	v.add_to_group("net"); ok("gilt als verbunden", f.mit_freunden()); var pause: Object = load("res://scripts/ui/pause.gd").new(); var ui := Attrappe.new(); root.add_child(ui); pause.ui = ui
	await _steh(); bike.crash.fall(bike, 9.0, "Test"); await bis(500, func() -> bool: return f.zustand == f.Z.LAUFEN); await bis(700, func() -> bool: return f.abgestellt)
	var m0 := bike.global_position; var p0: Vector3 = f.global_position; meld.clear(); f._reset(); await takte(40)
	ok("R nach dem Sturz: bleibt zu Fuss", f.zustand == f.Z.LAUFEN and f.global_position.distance_to(p0) < .3, "%.2f m" % f.global_position.distance_to(p0)); ok("Moped bleibt liegen", bike.global_position.distance_to(m0) < .05 and f.moped_liegt); ok("es wird erklaert", meld.size() > 0 and str(meld[-1]).contains("hinlaufen"), str(meld))
	f._versetze(f.global_position + Vector3(12, 0, 8)); await takte(20); p0 = f.global_position; f._reset(); await takte(40); ok("R aus 14 m: bleibt, wo er ist", f.global_position.distance_to(p0) < .3 and f.zustand == f.Z.LAUFEN)
	ok("Werkstatt aus 14 m: sitzt nicht ploetzlich drauf", not f.mit_moped() and f.zustand == f.Z.LAUFEN)
	pause._reset(); await takte(40); ok("Pausemenue setzt nur an die Strasse", f.zustand == f.Z.LAUFEN and bike.global_position.distance_to(m0) < .05 and f.global_position.distance_to(p0) < 60.0, "%.1f m" % f.global_position.distance_to(p0))
	f._versetze(m0 + Vector3(30, 0, 25)); await takte(20); p0 = f.global_position; f._fest_t = 3.0; ok("Feststecken: Hinweis nennt die Strasse", f.hinweis().get("text", "") == "Zur Straße", str(f.hinweis())); f._reset(); await takte(30); ok("Feststecken: an die Strasse, nicht ans Moped", f.global_position.distance_to(m0) > 5.0 and f.zustand == f.Z.LAUFEN and f.global_position.y > y(f.global_position) - .3, "%.1f m vom Moped" % f.global_position.distance_to(m0))
	f._heraus(); await takte(30); ok("Freikommen von selbst: ebenso", f.global_position.distance_to(m0) > 5.0 and f.zustand == f.Z.LAUFEN)
	f._versetze(m0 + Vector3(1.4, 0, 0)); await takte(20); f.aufsteigen(); ok("hingehen, aufheben, aufsteigen geht", await bis(700, func() -> bool: return f.zustand == f.Z.FAHREN) and not bike.st.crashed)
	pause.free(); ui.queue_free(); v.remove_from_group("net"); v.queue_free(); if n0 != null: n0.add_to_group("net")
	ok("allein gilt wieder das Alte", not f.mit_freunden()); await _steh()
class Attrappe extends Node:
	func zurueck() -> void: pass
## Umfallen aus dem Stand, zwoelfmal: Das Moped schob sich mit dem eingeklemmten Fahrer manchmal bis 5 m weit weg und galt danach 11 s lang nicht als ruhig
func _sturz_im_stand() -> void:
	var weit := 0.0; var lang := 0
	for i in 12:
		await _steh(); var a := bike.global_position; bike.crash.fall(bike, 9.0, "Test"); var n := 0
		while n < 900 and not (f.abgestellt and f.zustand == f.Z.LAUFEN): await physics_frame; n += 1
		weit = maxf(weit, a.distance_to(bike.global_position)); lang = maxi(lang, n)
	ok("umgefallenes Moped bleibt da und liegt bald ruhig", weit < 1.3 and lang < 360, "hoechstens %.2f m weit, %.1f s" % [weit, lang / 60.0])
## Das Moped liegt 30 cm neben einer Hauswand: Beim Aufheben steckt kein Gelenk in der Wand. Einmal mit Platz auf der anderen Seite, einmal in einer engen Gasse
func _heben_an_der_wand() -> void:
	for gasse in [false, true]:
		await _steh(); bike.crash.fall(bike, 9.0, "Test"); await bis(900, func() -> bool: return f.abgestellt and f.zustand == f.Z.LAUFEN)
		var hin := bike.global_basis.x; hin = hin * (-1.0 if hin.y > 0.0 else 1.0); hin.y = 0.0; hin = hin.normalized(); var c := bike.global_position; var d := 0.0
		for n in ["ik_hand_l", "ik_hand_r", "ik_seat"]: d = maxf(d, ((bike.visual.marker(n) as Node3D).global_position - c).dot(hin))
		var lage := Basis(hin, Vector3.UP, hin.cross(Vector3.UP)); d += .30; f._auf_die_fuesse(c - hin * .3 + lage.z * 1.9); f.gang.setze(f.global_position, f.gier); var wand := [_kasten(c + hin * (d + 1.0) + Vector3.UP * 1.4, Vector3(2, 3, 8), 1, lage)]
		if gasse: wand.append(_kasten(c - hin * 1.75 + Vector3.UP * 1.4, Vector3(2, 3, 8), 1, lage))
		await takte(20); f.aufsteigen(); var drin := -9.0; var i := 0; var wo := ""
		while i < 600 and f.zustand != f.Z.FAHREN:
			await physics_frame; i += 1; var r: Node3D = f.r
			for g_ in r.P.size():
				var na := str(r.bi.find_key(g_)); if f.zustand == f.Z.HIN and (na.contains("hand") or na.contains("arm") or na.contains("_0")) and not na.contains("spine") and not na.contains("neck"): continue          # auf dem Weg dorthin schwingen die Arme wie beim Gehen an jeder Wand entlang, hier geht es ums Aufheben
				var s := (r.global_transform * (r.P[g_] as Vector3) - c).dot(hin); var e := maxf(s - d, -.75 - s if gasse else -9.0)
				if e > drin: drin = e; wo = "%s, Bild %d, Zustand %d" % [r.bi.find_key(g_), i, f.zustand]
		ok("Aufheben an der Wand%s: kein Gelenk in der Wand" % (" in der Gasse" if gasse else ""), f.zustand == f.Z.FAHREN and drin < .03, "%.0f cm (%s), Zustand %d" % [drin * 100, wo, f.zustand])
		for n: Node in wand: n.queue_free()
		await takte(5)
func _kasten(p: Vector3, gr: Vector3, lage := 2, dreh := Basis()) -> StaticBody3D:
	var k := AnimatableBody3D.new(); k.sync_to_physics = false; k.collision_layer = lage; var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = gr; c.shape = b; k.add_child(c); root.add_child(k); k.global_transform = Transform3D(dreh, p); return k
## Ein Anlauf auf ein Hindernis, das 6 m vor ihm steht. Druck auf die Taste ab Abstand ab (m). -> {vor, hoch (hoechster Punkt), y (am Ende), ruck, takte in der Luft}
func _satz(o: Vector3, b: Basis, start: float, v: int, ab: float, quer := 0.0, gr := Vector2.ZERO) -> Dictionary:
	var vor := b * Vector3.FORWARD; var p := o + vor * start; f._auf_die_fuesse(p); f.gier = b.get_euler().y; f.gang.setze(p, f.gier); await takte(12)
	var ri := vor.rotated(Vector3.UP, quer); f.fern = {weg = Vector2(ri.x, ri.z) if v > 0 else Vector2.ZERO, rennen = v > 1}; var weg := false; var e := {hoch = 0.0, ruck = 0.0, luft = 0, bahn = false, fuss = 9.0, wo = ""}; var alt: Vector3 = f.global_position; var nach := 0
	for i in 420:
		if not weg and (6.0 - (f.global_position - o).dot(vor) <= ab or v == 0): f.fern.springen = true; weg = true
		await physics_frame; f._process(1.0 / 60.0); e.hoch = maxf(e.hoch, f.global_position.y - o.y); e.ruck = maxf(e.ruck, f.global_position.distance_to(alt)); alt = f.global_position; e.bahn = e.bahn or f._satz_t >= 0.0
		if f._luft > 0.0: e.luft += 1
		if gr.x > 0.0:                                                                         # Sohle ueber der Kante? (Ferse und Ballen, solange sie ueber dem Hindernis sind)
			for s in ["foot_l", "ball_l", "foot_r", "ball_r"]:
				var q: Vector3 = f.r.global_transform * (f.r.P[f.r.bi[s]] as Vector3) - o; var x := q.dot(vor) - 6.0; if x < 0.0 or x > gr.y: continue
				var u: float = q.y - gr.x - (f.r._sohle if s.begins_with("foot") else .035); if u < e.fuss: e.fuss = u; e.wo = "%s %.2f" % [s, f._satz_t]
		if weg: nach += 1
		if weg and nach > 20 and f._luft == 0.0 and f._feder < 0.0: f.fern.weg = Vector2.ZERO
		if nach > 100: break
	f.fern = {}; e.vor = (f.global_position - o).dot(vor); e.y = f.global_position.y - o.y; e.frei = f._frei(f.global_position + Vector3.UP * .05); return e
func _springen() -> void:
	print("\n== Springen zu Fuss"); await _steh(); f.absteigen(); await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(30)
	var unten: Vector3 = f.global_position; var o := unten + Vector3.UP * 30.0; var b := Basis(Vector3.UP, .4); var vor := b * Vector3.FORWARD; var boden := _kasten(o - Vector3.UP * .5, Vector3(40, 1, 40), 1); await takte(2)
	# Taste: aus dem Stand
	f._auf_die_fuesse(o); f.gier = .4; f.gang.setze(o, .4); await takte(20); var hoch := 0.0; var n := 0; var ev := InputEventAction.new(); ev.action = "springen"; ev.pressed = true; Input.parse_input_event(ev); await takte(2); ev = InputEventAction.new(); ev.action = "springen"; Input.parse_input_event(ev)
	for i in 90: await physics_frame; f._process(1.0 / 60.0); hoch = maxf(hoch, f.global_position.y - o.y); n += 1 if f._luft > 0.0 else 0
	ok("Taste springt aus dem Stand", hoch > .48 and hoch < .64, "%.2f m hoch, %.2f s in der Luft" % [hoch, n / 60.0]); ok("landet, wo er stand", Vector2(f.global_position.x - o.x, f.global_position.z - o.z).length() < .05 and absf(f.global_position.y - o.y) < .05)
	var e: Dictionary = await _satz(o, b, -8.0, 2, 9.0); ok("Sprung aus dem Lauf", e.hoch > .48 and e.hoch < .64 and e.ruck < .16, "%.2f m hoch, %.2f s, weitester Schritt je Takt %.2f m" % [e.hoch, e.luft / 60.0, e.ruck])
	# Hindernisse: Name, Hoehe, Tiefe, Anlauf (0 Stand, 1 gehen, 2 laufen), Absprung davor, schraeg, soll hinueber | hinauf | davor
	for h: Array in [["Zaeunchen im Lauf", .5, .06, 2, 1.3, 0.0, "hin"], ["Zaeunchen im Gehen", .5, .06, 1, .8, 0.0, "hin"], ["Bank im Gehen", .48, .5, 1, .8, 0.0, "hin"], ["Bank im Lauf", .48, .5, 2, 1.4, 0.0, "hin"], ["Mauer 80 im Lauf", .8, .24, 2, 1.4, 0.0, "hin"], ["Mauer 80 im Gehen", .8, .24, 1, .7, 0.0, "hin"], ["Mauer 80 aus dem Stand", .8, .24, 0, 0.0, 0.0, "hin"], ["Mauer 100 im Lauf", 1.0, .3, 2, 1.2, 0.0, "hin"], ["Mauer 100 schraeg", 1.0, .24, 2, 1.3, .5, "hin"], ["Zaun 95 im Gehen", .95, .05, 1, .8, 0.0, "hin"], ["Rampe 100 hinauf", 1.0, 4.0, 2, 1.2, 0.0, "auf"], ["Rampe 60 aus dem Stand", .6, 4.0, 0, 0.0, 0.0, "auf"], ["Mauer 140 geht nicht", 1.4, .24, 2, 1.2, 0.0, "davor"], ["Hauswand", 4.0, .3, 2, 1.0, 0.0, "davor"]]:
		var k := _kasten(o + vor * (6.0 + h[2] * .5) + Vector3.UP * h[1] * .5, Vector3(8, h[1], h[2]), 2, b); await takte(3); e = await _satz(o, b, 5.25 if h[3] == 0 else .5, h[3], h[4], h[5], Vector2(h[1], h[2]) if h[6] == "hin" else Vector2.ZERO); var gut: bool = e.frei and e.ruck < .30 and f.zustand == f.Z.LAUFEN
		match h[6]:
			"hin": gut = gut and e.vor > 6.0 + h[2] + .2 and absf(e.y) < .05 and e.hoch < h[1] + .35 and e.fuss > -.03
			"auf": gut = gut and e.vor > 6.0 and absf(e.y - h[1]) < .05
			"davor": gut = gut and e.vor < 6.0 and absf(e.y) < .05
		ok(h[0], gut, "bis %.2f m, hoechstens %.2f m, am Ende %.2f m hoch, %.2f s in der Luft, groesster Schritt %.2f m, Sohle %.2f m ueber der Kante (%s)" % [e.vor - 6.0, e.hoch, e.y, e.luft / 60.0, e.ruck, e.fuss, e.wo]); k.queue_free(); await takte(2)
	# Gelaender mit Abgrund dahinter: er springt, aber nicht hinueber
	boden.queue_free(); boden = _kasten(o + vor * -4.0 - Vector3.UP * .5, Vector3(20, 1, 20.3), 1, b); var ge := _kasten(o + vor * 6.05 + Vector3.UP * .5, Vector3(8, 1.0, .06), 2, b); await takte(3); e = await _satz(o, b, 1.0, 2, 1.2); ok("Gelaender an der Bruecke: nicht hinunter", e.vor < 6.1 and absf(e.y) < .05, "bis %.2f m" % (e.vor - 6.0)); ge.queue_free(); boden.queue_free()
	f._auf_die_fuesse(unten); f.gang.setze(unten, .4); await takte(20); ok("danach geht alles weiter", f.zustand == f.Z.LAUFEN and not f.is_queued_for_deletion()); f.aufs_moped(); await takte(20)
func _einzeln() -> void:
	print("\n== Einzelne Dinge"); var fahrt: Array[Vector3] = []
	for i in 6:                                                                             # faehrt sich nach dem Absteigen genau wie vorher: gerade Laeufe steigen ab und auf, ungerade warten gleich lange
		await _steh(); var t0 := Engine.get_physics_frames()
		if i % 2 == 0: f.absteigen(); await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(30); f.aufsteigen(); await bis(300, func() -> bool: return f.zustand == f.Z.FAHREN)
		await takte(maxi(1, 600 - (Engine.get_physics_frames() - t0))); await _steh(); await takte(150); bike.drive = {gas = 1.0, lenken = .15}; await takte(240); bike.drive = {}; fahrt.append(bike.global_position)
	var normal := maxf(maxf(fahrt[1].distance_to(fahrt[3]), fahrt[3].distance_to(fahrt[5])), .05); var danach := maxf(fahrt[2].distance_to(fahrt[3]), fahrt[4].distance_to(fahrt[5])); ok("Fahrverhalten danach wie vorher", danach < normal * 2.0, "4 s Vollgas: hoechstens %.3f m Unterschied, von Fahrt zu Fahrt ohne Absteigen %.3f m" % [danach, normal])
	await _steh(); var id: String = bike.cfg.bike; ok("Seitenstaender", f._staender_winkel() >= 0.0 and f._staender_winkel() <= .2, "%s lehnt %.1f Grad" % [id, rad_to_deg(f._staender_winkel())])
	bike.st.speed = 5.0; ok("im Fahren kein Absteigen", f.geht_ab() != ""); await takte(3); f.absteigen(); await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(40)
	ok("Moped lehnt links auf dem Staender", bike.global_basis.x.y >= -.01 and bike.global_basis.x.y < .25, "%.1f Grad" % rad_to_deg(asin(bike.global_basis.x.y))); ok("Game.ich() ist die Figur", g.zu_fuss() and g.ich() == f and g.player == bike); ok("F gehoert dem Moped", g.f_belegt() and f.hinweis().get("text") == "Aufsteigen", str(f.hinweis())); ok("Schild am Moped", f.schild().get("name", "") != "", str(f.schild().get("name")) + " " + str(f.schild().get("umbauten")) + " " + str(f.schild().get("original")))
	# Tempo
	var ge: float = -.6 + PI * .5; var r := Vector2(-sin(ge), -cos(ge)); f.fern = {weg = r}; await takte(60); var v1: float = f.st.speed; f.fern = {weg = r, rennen = true}; await takte(70); var v2: float = f.st.speed; f.fern = {}; var h0 := f.global_position; await takte(50); ok("Gehen und Laufen", absf(v1 - 1.75) < .15 and v2 > 4.4, "%.2f und %.2f m/s, Anhalteweg %.2f m" % [v1, v2, f.global_position.distance_to(h0)])
	# Bordstein, Treppe, Zaun, Wand
	var unten := f.global_position; var o := unten + Vector3.UP * 30.0; var b := Basis(Vector3.UP, f.gier); var vor := b * Vector3.FORWARD; var teile: Array[Node] = [_kasten(o - Vector3.UP * .5, Vector3(30, 1, 30), 1)]; await takte(2); f._auf_die_fuesse(o + Vector3.UP * .02); f.gang.setze(o, f.gier); await takte(10)          # hoch oben ist nichts im Weg
	for i in 6: teile.append(_kasten(o + vor * (2.0 + i * .30) + Vector3.UP * (.085 * (i + 1) - .5 + .085 * i), Vector3(4, 1.0, .30), 2, b))
	teile.append(_kasten(o + vor * 5.0 + Vector3.UP * (1.02 - .5), Vector3(4, 1.0, 2.4), 2, b)); teile.append(_kasten(o + vor * 7.2 + Vector3.UP * .6, Vector3(6, 1.2, .1), 2, b)); await takte(3); f.fern = {weg = Vector2(vor.x, vor.z)}; var hoch := 0.0
	var tm := _treppe_neu(o, vor, .17 / .30)
	for i in 330: await physics_frame; _treppe_takt(tm, 2.2, 3.4); hoch = maxf(hoch, f.global_position.y - o.y); if arg.has("laut") and i % 12 == 0: print("%.2f vor, %.2f hoch, quer %.2f, Tempo %.2f, steigt %.2f, Boden %s" % [(f.global_position - o).dot(vor), f.global_position.y - o.y, (f.global_position - o).dot(b.x), f.tempo, f._steig, f.is_on_floor()], " ", range(f.get_slide_collision_count()).map(func(q: int) -> String: return str(f.get_slide_collision(q).get_normal())))
	ok("Treppe hinauf (6 Stufen zu 17 cm)", hoch > .95, "%.2f m hoch" % hoch); _treppe_ok(tm, "hinauf"); await takte(120); ok("Zaun haelt", (f.global_position - o).dot(vor) < 7.0 and (f.global_position - o).dot(vor) > 5.0, "%.2f m" % (f.global_position - o).dot(vor)); f.fern = {}
	# Hinunter galt er frueher auf jeder Stufe kurz als fallend, Haende und Fuesse ruckten
	for rennt in [false, true]:
		f._auf_die_fuesse(o + vor * 5.4 + Vector3.UP * 1.03); f.gier = wrapf(b.get_euler().y + PI, -PI, PI); f.gang.setze(f.global_position, f.gier); await takte(20); f.fern = {weg = -Vector2(vor.x, vor.z), rennen = rennt}; var luft := 0; tm = _treppe_neu(o, vor, .17 / .30)
		# laenger als frueher (90 und 200): auf der Treppe geht er jetzt eine Stufe je Schritt, also langsamer
		for i in (170 if rennt else 300): await physics_frame; _treppe_takt(tm, 2.0, 3.4); if f._luft > .05: luft += 1
		var tief: float = f.global_position.y - o.y; f.fern = {}; ok("Treppe hinunter, %s: steigt, faellt nicht" % ("rennend" if rennt else "gehend"), luft == 0 and tief < .10, "%d Bilder in der Luft, Ende %.2f m hoch" % [luft, tief]); _treppe_ok(tm, "hinunter, " + ("rennend" if rennt else "gehend")); await takte(30)
	for t in teile: t.queue_free()
	f._auf_die_fuesse(unten); f.gang.setze(unten, f.gier); await takte(5); await _anlauf()
	await takte(60); ok("steht wieder unten", absf(f.global_position.y - y(f.global_position)) < .2, "%.2f" % (f.global_position.y - y(f.global_position)))
	# Auto
	var au := _kasten(f.global_position + Vector3(6, .75, 0), Vector3(4.2, 1.4, 1.8), 8); au.set_meta("velocity", Vector3(-6, 0, 0)); var ge0 := false
	for i in 70: au.global_position.x -= .1; await physics_frame; ge0 = ge0 or f.zustand == f.Z.GESTUERZT
	au.queue_free(); ok("Auto erwischt ihn: stolpert nur", ge0); ok("steht von selbst wieder auf", await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN), "Moped steht noch: %s" % (not f.moped_liegt)); await takte(80); ok("nach dem Aufstehen auf dem Boden", absf(f.global_position.y - y(f.global_position)) < .4 and bike.rider.gang != null)
	# Hoher Sprung
	f.global_position += Vector3.UP * 5.5; f._alt = f.global_position; var st := await bis(120, func() -> bool: return f.zustand == f.Z.GESTUERZT); ok("Sturz aus 5 m: er faellt hin und steht auf", st and await bis(300, func() -> bool: return f.zustand == f.Z.LAUFEN)); await takte(80)
	# Umwerfen
	var mo := bike.global_position; f.umwerfen(Vector3(3, 0, 0)); await bis(700, func() -> bool: return f.abgestellt); ok("angefahrenes Moped kippt um und bleibt liegen", f.moped_liegt and absf(bike.global_basis.y.y) < .75 and bike.global_position.distance_to(mo) < 4.0, "%.1f m gerutscht, Hochachse %.2f" % [bike.global_position.distance_to(mo), bike.global_basis.y.y])
	# Speichern und Laden, liegend und stehend
	for liegt in [true, false]:
		if not liegt: f.zum_moped(); await takte(10); f.aufsteigen(); ok("Aufheben und aufsteigen", await bis(600, func() -> bool: return f.zustand == f.Z.FAHREN) and not bike.st.crashed); await takte(60); ok("nach dem Aufheben faehrt es", bike.global_basis.y.y > .9 and bike.st.contact_f and bike.st.engine_on); f.absteigen(); await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN); f.fern = {weg = Vector2(1, 0)}; await takte(180); f.fern = {}; await takte(30)
		g.state.pos = [bike.global_position.x, bike.global_position.z, bike.global_rotation.y]; f.merken(); var m0 := bike.global_transform; var p0 := f.global_position; g.save(); g.state = g._heile(g._load(g.SAVE, {})); ok("Spielstand laedt", g.state.get("zufuss") is Dictionary)
		await _neu(Vector2(g.state.pos[0], g.state.pos[1]), g.state.pos[2], true); ok("Moped steht genau dort (%s)" % ("liegend" if liegt else "stehend"), bike.global_position.distance_to(m0.origin) < .002 and bike.global_basis.y.dot(m0.basis.y) > .9999 and f.moped_liegt == liegt, "%.4f m" % bike.global_position.distance_to(m0.origin)); ok("Spieler steht genau dort", f.aktiv and f.global_position.distance_to(p0) < .10, "%.3f m" % f.global_position.distance_to(p0))
	# Zurueckholen, Teleport, Sturz vom Moped
	g.state.money = 500; f._versetze(f.global_position + Vector3(25, 0, 10)); await takte(30); var pr: int = f.holen_preis(); var gr: String = f.holen(); ok("Moped zurueckholen", gr == "" and bike.global_position.distance_to(f.global_position) < 9.0 and int(g.state.money) == 500 - pr, "%s %d Euro, %.1f m" % [gr, pr, bike.global_position.distance_to(f.global_position)])
	f._gesucht = 2; f._versetze(f.global_position + Vector3(25, 0, 10)); ok("nicht bei Verfolgung", f.holen() != ""); f._gesucht = 0; bike.teleport(Vector3(15, w.sys.ground.ground_y(15, 975) + .05, 975), -.6); await takte(30); ok("teleport() setzt ihn drauf", f.zustand == f.Z.FAHREN and not bike.rider.top_level and not bike.freeze and bike.st.contact_f)
	bike.crash.fall(bike, 9.0, "Test"); await takte(20); ok("Sturz erkannt", bike.st.crashed); ok("er steht selbst auf", await bis(400, func() -> bool: return f.zustand == f.Z.LAUFEN), str(meld.slice(-2))); ok("Moped liegt noch da", await bis(700, func() -> bool: return f.abgestellt) and f.moped_liegt)
	await _sturz_im_stand(); await _heben_an_der_wand(); await _steh(); bike.crash.fall(bike, 9.0, "Test"); await bis(700, func() -> bool: return f.abgestellt and f.zustand == f.Z.LAUFEN)
	f._reset(); await takte(60); ok("R: wieder auf der Strasse", f.zustand == f.Z.FAHREN and not bike.st.crashed and bike.global_basis.y.y > .9)
	var alt := {ort = [1, 2], moped = "x"}; g.state["zufuss"] = alt; await _neu(Vector2(15, 975), -.6, true); ok("kaputter Eintrag schadet nicht", f.zustand == f.Z.FAHREN and not g.state.has("zufuss"))
	ok("alte Staende ohne Eintrag", not f.laden() and f.zustand == f.Z.FAHREN)

func _weg() -> void:
	var mi := float(arg.get("min", "30")); print("\n== %.0f Minuten Zufallslauf" % mi); var n := int(mi * 3600.0); var orte := maxi(1, int(mi / 3.0)); var durch := 0; var fest := 0; var strecke := 0.0; var tief := 0.0; var ruck := 0.0; var drin := 0; var stolper := 0; var stellen: Array[String] = []; var t0 := Time.get_ticks_msec()
	for o in orte:
		var q := _ort(); if o % 2 == 0: q = [Vector2(rng.randf_range(-250, 300), rng.randf_range(750, 1200)), rng.randf() * TAU]
		await _steh(q[0], q[1]); if f.geht_ab() != "": bike.crash.recover(bike); await takte(60)
		if not f.absteigen(): bike.teleport(Vector3(15, 0, 975), 0.0); await takte(60); f.absteigen()
		await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f._versetze(f.global_position + Vector3(6, 0, 0)); await takte(5); var a := rng.randf() * TAU; var alt := f.global_position; var anker := alt; var seit := 0; var holt := 0.0; var takt := 0
		for i in n / orte:
			if takt <= 0: takt = rng.randi_range(20, 260); a += rng.randf_range(-1.9, 1.9); holt = rng.randf()
			takt -= 1; f.fern = {weg = Vector2(sin(a), cos(a)) if holt > .08 else Vector2.ZERO, rennen = holt > .55}; await physics_frame; var p := f.global_position; var d := p.distance_to(alt); strecke += minf(d, .2); if f.zustand != f.Z.LAUFEN: stolper += 1 if f.zustand == f.Z.GESTUERZT else 0; alt = p; seit = 0; anker = p; continue
			if d > .5: ruck = maxf(ruck, d); if stellen.size() < 10: stellen.append("Sprung %.1f m bei %.0f/%.0f" % [d, p.x, p.z])
			alt = p; var u := p.y - y(p); tief = minf(tief, u); if u < -1.0: durch += 1
			if i % 60 == 0:
				if p.distance_to(anker) > 1.0: anker = p; seit = 0
				else: seit += 1
				if seit > 22: fest += 1; seit = 0; stellen.append("steckt bei %.1f/%.1f/%.1f" % [p.x, p.y, p.z])
				if not f._frei(p + Vector3.UP * .06): drin += 1; if stellen.size() < 10: stellen.append("in Wand %.1f/%.1f/%.1f" % [p.x, p.y, p.z])
	f.fern = {}; print("   gelaufen %.1f km in %.0f s Rechenzeit, gestolpert %d Takte" % [strecke * .001, (Time.get_ticks_msec() - t0) * .001, stolper]); ok("nie durch den Boden", durch == 0, "tiefster Punkt %.2f m" % tief); ok("nie eingeklemmt", fest == 0, str(fest)); ok("nie in einer Wand", drin <= 1, str(drin)); for s in stellen: print("        ", s)

# ================================================================ Mit Anzeige, Auftraegen und Missionen
func druck(a: String) -> void:
	for an in [true, false]: var e := InputEventAction.new(); e.action = a; e.pressed = an; Input.parse_input_event(e); await takte(3)
func _spiel() -> void:
	g.settings.zufuss_gelernt = 0; print("\n== Tasten, Laeden, Handy, Karte, Missionen"); var ui: Node = load("res://scripts/ui/ui.gd").new(); root.add_child(ui); root.move_child(ui, 0); var mi: Node = load("res://scripts/missions/missions.gd").new(); root.add_child(mi); await mi.build(w); var jo: Node = load("res://scripts/jobs/jobs.gd").new(); root.add_child(jo); await jo.build(w)
	var cam: Node = load("res://scripts/camera/camera_rig.gd").new(); root.add_child(cam); cam.follow(bike); ui.start_game()
	for i in 30:                                                                            # ein Platz ohne Laden und ohne Mission, an dem es auch nach zwei Sekunden noch steht (am Hang rollt es sonst weg)
		var q := _ort(); await _steh(q[0], q[1]); await takte(110); if ui.zone == "" and f.geht_ab() == "" and not bike.st.crashed: break
	await takte(90); g.state.money = 800; var ev := root.get_node("Events"); var Orte: GDScript = load("res://scripts/ui/orte.gd"); var Api: GDScript = load("res://scripts/jobs/handy_api.gd")
	ok("Hinweis zum Absteigen, solange es neu ist", f.hinweis().get("text", "") == "Absteigen", "%s | Grund: %s | F vergeben: %s, Zone %s, Stand %.1f" % [f.hinweis(), f.geht_ab(), f._f_vergeben(), ui.zone, f._still]); await druck("interagieren"); ok("F steigt ab", await bis(120, func() -> bool: return f.zustand == f.Z.LAUFEN)); await takte(20); ok("Kamera haengt an der Figur", cam.cam.global_position.distance_to(f.global_position) < 5.0 and cam._zf._an, "%.1f m" % cam.cam.global_position.distance_to(f.global_position))
	ev.zone_entered.emit("rathaus", {name = "Rathaus"}); await takte(12); ok("nie zwei F-Hinweise: Moped geht vor", f.nahe and not ui.zone_frei()); var wg: Vector3 = f.global_position - bike.global_position; f.fern = {weg = Vector2(wg.x, wg.z).normalized()}; await takte(150); f.fern = {}; await takte(20); ok("weiter weg: der Laden ist dran", ui.zone_frei() and f.hinweis().is_empty(), "Zone %s, Dialog %s, im Spiel %s, %s" % [ui.zone, ui._dialog != null, ui.im_spiel, ui._zonen.keys()]); await druck("interagieren"); await takte(10); ok("F oeffnet zu Fuss das Rathaus", ui.offen(), str(ui.stapel.map(func(s: Node) -> String: return s.name)))
	var p0 := f.global_position; Input.action_press("gas"); await takte(30); Input.action_release("gas"); ok("bei offenem Fenster laeuft niemand", f.global_position.distance_to(p0) < .05); ui.schliesse_alle(); await takte(12); ev.zone_left.emit("rathaus"); Input.action_press("gas"); await takte(60); Input.action_release("gas"); ok("W laeuft los", f.global_position.distance_to(p0) > .8, "%.1f m" % f.global_position.distance_to(p0)); await takte(20)
	ok("Moped ist auf der Karte", Orte.auftraege().any(func(o: Dictionary) -> bool: return o.id == "mein_moped")); f._versetze(f.global_position + Vector3(60, 0, 20)); await takte(30); ok("Weg zum Moped wird gezeigt", ui.hud.ziel_name == "deinem Moped", Orte.hin(ui.hud.ziel_name)); meld.clear(); ok("Mission ohne Moped geht nicht", not mi.start("r_altstadt") and meld.any(func(m: String) -> bool: return m.begins_with("Hol erst")), str(meld))
	var d: Dictionary = Api.tu("moped_holen"); ok("Handy: Moped zurueckholen", d.ok and bike.global_position.distance_to(f.global_position) < 9.0, str(d)); ui.open_phone(); await takte(20); ui.schliesse_alle(); await takte(10); ui.open_map(); await takte(20); ui.schliesse_alle(); await takte(10); f.zum_moped(); await takte(15); await druck("interagieren"); ok("F steigt auf", await bis(300, func() -> bool: return f.zustand == f.Z.FAHREN)); await takte(60); ok("Kamera wieder beim Fahren", not cam._zf._an)
	ev.zone_entered.emit("rathaus", {name = "Rathaus"}); await takte(40); await druck("interagieren"); await takte(10); ok("auf dem Moped geht der Laden vor", f.zustand == f.Z.FAHREN and ui.offen()); ui.schliesse_alle(); ev.zone_left.emit("rathaus"); await takte(20)
	await _ein_druck(ui, mi, jo); await _laden(ui, Orte)
	await _steh(); Input.action_press("gas"); await takte(120); ok("nach allem faehrt es wieder", bike.st.speed > 3.0, "%.0f km/h" % (bike.st.speed * 3.6)); await druck("interagieren"); ok("F im Fahren tut nichts", f.zustand == f.Z.FAHREN); Input.action_release("gas"); for n: Node in [cam, jo, mi, ui]: n.queue_free()
	await takte(5)

## Ein Druck auf F tut genau eine Sache: Aufsteigen im Startkreis startet nicht auch noch die Mission, erst der naechste Druck
func _ein_druck(ui: Node, mi: Node, jo: Node) -> void:
	print("\n== Ein Druck auf F, eine Sache"); ui.schliesse_alle(); if f.zustand != f.Z.FAHREN: f.aufs_moped()
	for id: String in ["z_altstadt", "kap2", "r_altstadt"]:
		if arg.has("wette"): break
		var q: Vector2 = Vector2.INF
		for m: Dictionary in mi.list(): if m.id == id: q = m.pos
		for fall: String in ["daneben", "Sturz", "F lang"]:
			mi.abort(); await _steh(q + Vector2(4.9, 0) if fall == "daneben" else q, 0.0); await takte(150)
			if fall == "Sturz": bike.crash.fall(bike, 9.0, "Test")
			else: f.absteigen()
			await bis(700, func() -> bool: return f.zustand == f.Z.LAUFEN and (fall != "Sturz" or f.abgestellt))
			if fall == "Sturz":          # er steht noch auf: F gehoert niemandem. Danach erst warten, bis er steht (frueher verdeckten das 11 s, bis das Moped als ruhig galt)
				var frueh: float = f._steif; var a3 := await _druck_lang(jo, 6); ok("%s: F beim Aufstehen startet nichts" % id, mi.current.is_empty() and not a3 and f.zustand == f.Z.LAUFEN, "noch %.1f s, Mission '%s'" % [frueh, mi.current.get("titel", "")])
			await bis(300, func() -> bool: return f._steif <= 0.0); await takte(80)
			if fall == "daneben": f._versetze(Vector3(q.x + 3.9, bike.global_position.y, q.y))
			else: f.zum_moped()
			await takte(30); var kreis: bool = ui.zone == "mission" and f.nahe and mi.current.is_empty(); var wer: String = str(f.hinweis().get("text")); var auch := await _druck_lang(jo, 200 if fall == "F lang" else 6); await bis(400, func() -> bool: return f.zustand == f.Z.FAHREN); await takte(60)
			ok("%s, %s: F steigt nur auf" % [id, fall], kreis and f.zustand == f.Z.FAHREN and mi.current.is_empty() and not auch, "im Kreis und am Moped: %s, Hinweis '%s', Mission '%s', Auftrag haette F auch bekommen: %s" % [kreis, wer, mi.current.get("titel", ""), auch])
			if fall != "daneben": await druck("interagieren"); await takte(10); ok("%s: der naechste Druck startet sie" % id, not mi.current.is_empty(), "'%s' Zone '%s'" % [mi.current.get("titel", ""), ui.zone])
	mi.abort()
	for i in 30:                                                                            # ein Platz ohne Laden und ohne Mission, an dem es auch nach zwei Sekunden noch steht (am Hang rollt es sonst weg)
		var o := _ort(); await _steh(o[0], o[1]); await takte(20); if ui.zone == "" and f.geht_ab() == "" and not bike.st.crashed: break
	await takte(90); var auch2 := await _druck_lang(jo, 6); ok("F zum Absteigen gilt nur dem Absteigen", await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN) and not auch2 and mi.current.is_empty(), "Auftrag haette F auch bekommen: %s" % auch2); f.aufs_moped()
	for m: Dictionary in mi.list(): if m.id == "z_altstadt": await _steh(m.pos, 0.0)
	await takte(150); f.kontrolle = "Absteigen"; bike.set_input_enabled(false); await _druck_lang(jo, 6); await takte(30); ok("in der Kontrolle startet F keine Mission", ui.zone == "mission" and mi.current.is_empty(), str(mi.current.get("titel", ""))); f.kontrolle = ""; bike.set_input_enabled(true); mi.abort(); await takte(150)
	# Das Moped steht am Treffpunkt einer Wette, der Spieler ist woanders: F gilt dort nicht der Wette. Steht er dabei, sitzt er zum Wetten gleich auf
	var wo: Vector2 = jo.wetten.warteplatz("ampel2"); var ri: Vector2 = jo.wetten._richtung("ampel2"); await _steh(wo - ri * 4.0, atan2(-ri.x, -ri.y)); await takte(60); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f._versetze(f.global_position + Vector3(70, 0, 25)); await takte(60); var geld: int = g.state.money; meld.clear(); await _druck_lang(jo, 6); await takte(20)
	ok("F weit weg vom Moped startet keine Wette", not jo.wetten.laeuft and ui.zone != "wette", "Zone '%s' Wette laeuft: %s %s" % [ui.zone, jo.wetten.laeuft, meld]); if jo.wetten.laeuft: jo.wetten.abbrechen()
	f.zum_moped(); var weg: Vector3 = f.global_position - bike.global_position; weg.y = 0.0; f._versetze(bike.global_position + weg.normalized() * 3.2); await takte(60); var frei: bool = not f.nahe and ui.zone == "wette"; await _druck_lang(jo, 6); await takte(20); ok("F am Treffpunkt: Wette laeuft, er sitzt auf dem Moped", frei and jo.wetten.laeuft and f.zustand == f.Z.FAHREN, "Zone frei %s, laeuft %s, Zustand %d, fremd %s, Weg %.1f, Zone %s, %s" % [frei, jo.wetten.laeuft, f.zustand, jo._fremd, Vector2(bike.global_position.x, bike.global_position.z).distance_to(wo), jo.wetten._zone, meld]); if jo.wetten.laeuft: jo.wetten.abbrechen()
	if f.zustand != f.Z.FAHREN: f.aufs_moped()
	g.state.money = geld; await _zeitung(jo)
## Zeitung: im Stehen wirft F weiter die Zeitung (und steigt nicht zugleich ab), zu Fuss wirft niemand vom Moped aus
func _zeitung(jo: Node) -> void:
	var l: Dictionary = {}
	for i in 12:
		if l.is_empty(): l = jo.angebot("zeitung", 2000 + i, "S1")
	jo.start_auftrag(l)
	var z: Dictionary = jo.z().lauf; await _steh(Vector2(z.stopps[0].ort[0], z.stopps[0].ort[1])); await bis(400, func() -> bool: return int(z.i) > 0); if int(z.i) < 1 or str(z.stopps[1].typ) != "werfen": ok("Zeitung geladen", false, str(z.i)); jo.cancel(); return
	var s: Dictionary = z.stopps[1]; var h := Vector2(s.haus[0], s.haus[1]); var o := Vector2(s.ort[0], s.ort[1]); var quer := (h - o).normalized(); await _steh(o, atan2(-quer.y, quer.x)); await takte(120); var n0: int = int(s.get("v", 0)) + int(z.i); await _druck_lang(jo, 6); await takte(60)
	ok("im Stehen wirft F die Zeitung und steigt nicht ab", f.zustand == f.Z.FAHREN and int(s.get("v", 0)) + int(z.i) > n0, "Zustand %d, Wurf %s" % [f.zustand, z.wurf]); if f.zustand == f.Z.FAHREN: f.absteigen()
	f.aufs_moped(); s = z.stopps[int(z.i)]; h = Vector2(s.haus[0], s.haus[1]); o = Vector2(s.ort[0], s.ort[1]); quer = (h - o).normalized(); await _steh(o, atan2(-quer.y, quer.x)); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f._versetze(f.global_position + Vector3(3, 0, 0)); await takte(40); ok("neben dem Moped, F frei", not g.f_belegt()); n0 = int(s.get("v", 0)) + int(z.i); await _druck_lang(jo, 6); await takte(30); ok("zu Fuss wirft F keine Zeitung", int(s.get("v", 0)) + int(z.i) == n0); f.aufs_moped(); jo.cancel(); await takte(20)
## F so viele Takte halten. true = die Auftraege haben denselben Druck auch bekommen
func _druck_lang(jo: Node, n: int) -> bool:
	var auch := false; var e := InputEventAction.new(); e.action = "interagieren"; e.pressed = true; Input.parse_input_event(e)
	for i in n: await physics_frame; auch = auch or jo.taste
	e = InputEventAction.new(); e.action = "interagieren"; e.pressed = false; Input.parse_input_event(e)
	for i in 6: await physics_frame; auch = auch or jo.taste
	return auch
## Zu Fuss im Laden: "Auftraege in der Naehe" zeigt genau die Auftraege, nicht das eigene Moped oder Missionen
func _laden(ui: Node, Orte: GDScript) -> void:
	for id: String in ["edeka", "tankstelle"]:          # im McDonalds bestellt man seit 0.2.3 innen an der Saeule (dev/test_mcd_besuch.gd)
		var p := Vector2.INF
		for o: Dictionary in Orte.liste(): if o.zone == id: p = o.pos
		await _steh(p, 0.0); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); await takte(20); ui.open_place(id); await takte(20); var nah: Array = Orte.auftraege().filter(func(o: Dictionary) -> bool: return o.pos.distance_to(p) < 260.0); var soll := mini(4, nah.filter(func(o: Dictionary) -> bool: return o.has("job")).size())
		var s: Control = ui.stapel.back() if not ui.stapel.is_empty() else null; var da: Array = s._rechts.find_children("*", "Button", true, false) if s and s.get("_rechts") else []; ok("%s zu Fuss: Liste stimmt" % id, s != null and da.size() == soll and (soll > 0 or s._rechts.get_child_count() == 1), "%d Knoepfe, %d Auftraege, %d Eintraege in der Naehe" % [da.size(), soll, nah.size()]); ui.schliesse_alle(); await takte(12); if f.zustand != f.Z.FAHREN: f.aufs_moped()

# ================================================================ Polizei zu Fuss und das mitgenommene Moped (life/police_fuss.gd, law/verwahrung.gd)
var pol: Node3D; var sagt: Array[String] = []; var eng := 99.0
func _pol_neu(hart := "locker", p := Vector2(0, 804), yaw := 2.95) -> void:
	if is_instance_valid(pol): pol.queue_free(); await physics_frame
	g.settings.polizei = hart; g.state.erase("verwahrt"); g.state.erase("recht"); g.state.money = 500; load("res://scripts/law/zulassung.gd").vergessen(); f.sperre = ""; f.kontrolle = ""; f.halt.clear(); bike.set_input_enabled(true)
	pol = load("res://scripts/life/police.gd").new(); pol.bilder = arg.has("bilder"); w.add_child(pol); pol.setup(w); await _steh(p, yaw); await takte(30); sagt.clear(); meld.clear(); eng = 99.0
## Wagen nr steht "weit" Meter hinter dem Moped auf der Strasse und faehrt darauf zu
func _wagen_her(nr: int, weit: float, orte: Array) -> void:
	var n: RefCounted = pol.netz; var ids := PackedInt64Array([n.knoten(Vector2(orte[0][0], orte[0][1]), true)])
	for i in range(1, orte.size()): ids.append_array((n.weg(ids[-1], n.knoten(Vector2(orte[i][0], orte[i][1]), true), true, ids[-2] if ids.size() > 1 else -1) as PackedInt64Array).slice(1))
	var l: RefCounted = n.linie(ids, true); var q := Vector2(bike.global_position.x, bike.global_position.z); var b := 0; var bd := 1e9
	for i in l.n():
		if l.p[i].distance_to(q) < bd: bd = l.p[i].distance_to(q); b = i
	var c: Node3D = pol.wagen[nr]; c.parken = false; c.halt_bei = Vector2.INF; c.fern = false; c.collision_layer = 8; c.setze(l, maxf(2.0, b - weit)); c.v = 6.0; c.set_meta("vorrat", PackedInt64Array()); c.set_meta("auftrag", "streife")
func _mass() -> void:                                                                      ## naechster Abstand Blech zu Mensch, solange der Wagen rollt
	for c in pol.wagen:
		if c.fern or absf(c.v) < .4: continue
		var q: Vector2 = Vector2(f.global_position.x, f.global_position.z) - c.mitte(); eng = minf(eng, Vector2(maxf(absf(q.dot(c.h)) - 2.34, 0.0), maxf(absf(q.dot(Vector2(-c.h.y, c.h.x))) - .94, 0.0)).length())
## Rennt dorthin, wo ihn keiner sieht: hinter die naechste Hausecke, dann stehen bleiben
func _fliehe(sek: float) -> float:
	var t := 0.0; var ri := Vector2(1, 0); var warte := 0; var raum := w.get_world_3d().direct_space_state; var alt := f.global_position; var fest := 0; var ab := 0.0
	while t < sek and pol.phase in [1, 2, 3]:
		if warte <= 0:
			warte = 25; var best := -1e9; var auge: Array = []; for c in pol.wagen: if c.sonder and not c.fern: auge.append(c.auge())
			for i in 16:
				var v := Vector2.from_angle(i * TAU / 16.0 + ab); var wert := v.dot(ri) * 3.0
				for weit: float in [6.0, 14.0, 24.0]:
					var z := f.global_position + Vector3(v.x, 0, v.y) * weit; z.y = y(z) + 1.2; var r := PhysicsRayQueryParameters3D.create(f.global_position + Vector3.UP, z, 2); if not raum.intersect_ray(r).is_empty(): wert -= 30.0 / weit; break
					for a: Vector3 in auge: var r2 := PhysicsRayQueryParameters3D.create(a, z, 2); wert += 8.0 if not raum.intersect_ray(r2).is_empty() else minf(a.distance_to(z), 60.0) * .05
				if wert > best: best = wert; ri = v
			if f.global_position.distance_to(alt) < .8 and pol.sieht: fest += 1; ab = fest * .7; ri = ri.rotated(2.0)
			alt = f.global_position
		warte -= 1; f.fern = {weg = ri if pol.ausser_sicht < 4.0 else Vector2.ZERO, rennen = true}; await physics_frame; t += 1.0 / 60; _mass()
	f.fern = {}; return t
func _polizei() -> void:
	print("\n== Polizei zu Fuss"); var ev := root.get_node("Events"); ev.say.connect(func(a: String, b: String, _s: float) -> void: sagt.append(a + ": " + b)); var Ver: GDScript = load("res://scripts/law/verwahrung.gd"); var Zu: GDScript = load("res://scripts/law/zulassung.gd"); var strasse := [[15, 975], [0, 804], [-93, 509]]; var nur := str(arg.get("nur", "kontrolle,stehen,jagd,moped,schild,geld,speichern")).split(",")
	if "kontrolle" in nur:
		await _pol_neu(); _wagen_her(0, 18.0, strasse); await takte(20); pol.akte.assign([{id = "wheelie", text = "Wheelie", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._anhalten(pol.wagen[0])
		ok("angehalten -> Kontrolle", await bis(60 * 25, func() -> bool: return pol.phase == 4), "Abstand %.1f m" % pol.wagen[0].mitte().distance_to(Vector2(bike.global_position.x, bike.global_position.z))); ok("F heisst jetzt Absteigen", f.hinweis().get("text", "") == "Absteigen", str(f.hinweis())); await takte(50); await druck("interagieren"); ok("F steigt in der Kontrolle ab", f.zustand != f.Z.FAHREN); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); ok("nur ein Hinweis bei F", f.hinweis().get("text", "") == "Weiter" and g.f_belegt(), str(f.hinweis()))
		var t := await _fliehe(1.0) if pol.phase == 2 else 0.0; var r0: Vector3 = f.global_position - bike.global_position; f.fern = {weg = Vector2(r0.x, r0.z).normalized(), rennen = true}; ok("weglaufen -> Verfolgung", await bis(60 * 4, func() -> bool: return pol.phase == 2), "Phase %d" % pol.phase); t = await _fliehe(90.0); ok("ausser Sicht -> weg", pol.phase == 0 and g.state.money == 500, "nach %.0f s" % t); ok("kein Wagen kommt ihm zu nah", eng > .3, "%.2f m" % eng); ok("Tasten frei, nichts haengt", f.halt.is_empty() and f.sperre == "" and bike.input_enabled); print("      ", "\n       ".join(sagt + meld))
	if "stehen" in nur:
		await _pol_neu(); _wagen_her(0, 18.0, strasse); await takte(20); pol.akte.assign([{id = "wheelie", text = "Wheelie", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._anhalten(pol.wagen[0]); await takte(60); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN)
		ok("absteigen und warten: ganz normale Kontrolle", await bis(60 * 25, func() -> bool: return pol.phase == 4) and pol.statistik.verfolgungen == 0); ok("Kontrolle geht vorbei", await bis(60 * 40, func() -> bool: return pol.phase == 0)); ok("danach frei", f.halt.is_empty() and f.sperre == "" and bike.input_enabled and f._bereit()); print("      ", "\n       ".join(sagt + meld))
	if "jagd" in nur:
		await _pol_neu(); _wagen_her(0, 24.0, strasse); await takte(20); pol.akte.assign([{id = "tempo", text = "Zu schnell", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._erster = pol.wagen[0]; pol._grund = pol.grund(); pol._verfolgen(); await takte(10); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN)
		var r1: Vector3 = f.global_position - bike.global_position; f.fern = {weg = Vector2(r1.x, r1.z).normalized(), rennen = false}; for i in 60 * 5: await physics_frame; _mass()
		ok("gehend neben der Streife ist man noch nicht gestellt", pol.phase in [2, 3], "Phase %d" % pol.phase); f.fern = {}; ok("stehen bleiben -> gestellt", await bis(60 * 25, func() -> bool: _mass(); return pol.phase == 4), "Halt %.1f s, Wagen %.1f m" % [pol._halt_t, pol.wagen[0].mitte().distance_to(Vector2(f.global_position.x, f.global_position.z))]); ok("gestellt: er bleibt da", (f.halt as Array).has(pol)); ok("zahlt und ist frei", await bis(60 * 40, func() -> bool: return pol.phase == 0) and f.halt.is_empty() and f.sperre == "" and int(g.state.money) < 500, "%d Euro" % g.state.money); ok("kein Wagen kommt ihm zu nah", eng > .3, "%.2f m" % eng); print("      ", "\n       ".join(sagt + meld))
	if "moped" in nur:
		await _pol_neu(); _wagen_her(0, 24.0, strasse); await takte(20); pol.akte.assign([{id = "tempo", text = "Zu schnell", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._erster = pol.wagen[0]; pol._grund = pol.grund(); pol._verfolgen(); await takte(10); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); var t2 := await _fliehe(120.0); ok("Jagd zu Fuss: abgehauen", pol.phase == 0, "nach %.0f s" % t2)
		f._versetze(bike.global_position + Vector3(120, 0, 30)); await takte(10); if not Ver.da(): _wagen_her(1, 30.0, strasse)
		ok("Streife findet das Moped und nimmt es mit", await bis(60 * 60, func() -> bool: return Ver.da()), str(pol.zuf.vor)); await takte(30); var hof: Vector3 = Ver.HOF; ok("es steht bei der Polizei", bike.global_position.distance_to(Vector3(hof.x, bike.global_position.y, hof.z)) < 1.0 and f.abgestellt and absf(bike.global_position.y - w.sys.ground.ground_y(hof.x, hof.z)) < .3, str(bike.global_position)); print("      ", "\n       ".join(sagt + meld))
		ok("mit_moped() sagt, wo es ist", not f.mit_moped() and "Polizei" in meld[-1], meld[-1]); ok("wechseln geht nicht zu ihm", not get_first_node_in_group("economy").wechseln("s51") if g.state.current != "s51" else true)
		f._versetze(bike.global_position + Vector3(-1.3, 0, .4)); await takte(20); ok("Hinweis nennt den Preis", "45" in str(f.hinweis().get("text", "")), str(f.hinweis())); await druck("interagieren"); ok("F loest aus", not Ver.da() and int(g.state.money) == 455, "%d Euro" % g.state.money); await takte(10); await druck("interagieren"); ok("dann aufsteigen und fahren", await bis(400, func() -> bool: return f.zustand == f.Z.FAHREN)); await takte(60); Input.action_press("gas"); await takte(90); Input.action_release("gas"); ok("es faehrt", bike.st.speed > 1.5, "%.1f m/s" % bike.st.speed)
	if "schild" in nur:
		for ohne in [true, false]:
			await _pol_neu(); Zu.daten("s51").erase("karte_bis"); if ohne: Zu.abmelden("s51"); g.state.bikes.s51.parts.kennzeichen = "ken_ohne"
			else: g.state = g.new_state(); g.state.money = 500; ok("  Start-Moped ist angemeldet", Zu.maengel("s51").is_empty(), str(Zu.maengel("s51")))
			f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f._versetze(bike.global_position + Vector3(140, 0, 30)); await takte(30); _wagen_her(0, 60.0, strasse); await takte(60 * 20); ok("  die erste Minute passiert nichts", not Ver.da() and pol.zuf.vor.is_empty()); pol.zuf._park_t = 61.0; _wagen_her(0, 60.0, strasse); await bis(60 * 50, func() -> bool: return Ver.da())
			ok("ohne Schild abgestellt: wird mitgenommen" if ohne else "mit gueltigem Schild: bleibt stehen", Ver.da() == ohne, "%s vor %s seh %.1f park %.0f Phase %d Schild %s Wagen %.0f m" % [sagt + meld, pol.zuf.vor, pol.zuf._seh, pol.zuf._park_t, pol.phase, pol.zuf._ohne_schild(), pol.wagen[0].mitte().distance_to(Vector2(bike.global_position.x, bike.global_position.z))]); f.aufs_moped()
	if "geld" in nur:
		await _pol_neu(); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); g.state.money = 12; f.mitnehmen("jagd", "locker"); f._versetze(Vector3(15, y(Vector3(15, 30, 975)), 975)); await takte(20); var pr: int = f.holen_preis(); ok("ohne Geld: Handy bringt es, Rest angeschrieben", f.holen() == "" and not Ver.da() and int(g.state.money) == 0 and int(g.state.recht.offen) == pr - 12 and bike.global_position.distance_to(f.global_position) < 9.0, "%d Euro, offen %d" % [pr, g.state.recht.offen])
		f.mitnehmen("schild", "hart"); f._reset(); await takte(20); f.mit_moped(); ok("Zuruecksetzen bringt zum Moped, nicht drauf", f.zustand == f.Z.LAUFEN and Ver.da() and f.global_position.distance_to(bike.global_position) < 3.5); bike.teleport(Vector3(15, w.sys.ground.ground_y(15, 975) + .05, 975), -.6); await takte(20); ok("wird das Moped versetzt, ist es ausgeloest", f.zustand == f.Z.FAHREN and not Ver.da())
		g.state.bikes.schwalbe = g.stock_config("schwalbe"); g.state.owned.schwalbe = {}; g.state.money = 200; f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f.mitnehmen("jagd", "locker"); await takte(5); ok("zweites Moped herbringen lassen", f.bringen("schwalbe") == "" and g.state.current == "schwalbe"); await takte(20); ok("steht neben ihm, erstes noch bei der Polizei", bike.global_position.distance_to(f.global_position) < 9.0 and str(bike.cfg.bike) == "schwalbe" and Ver.da("s51") and not Ver.da() and f.zustand == f.Z.LAUFEN and f.abgestellt, "%.1f m %s" % [bike.global_position.distance_to(f.global_position), bike.cfg.bike])
		var eco: Node = get_first_node_in_group("economy"); ok("erst ausloesen, dann wechseln", not eco.wechseln("s51"), str(eco.letzter_grund)); var ap: Dictionary = load("res://scripts/law/verwahrung.gd").loesen("s51"); ok("im Handy ausgeloest", ap.bezahlt == 45 and eco.wechseln("s51")); await takte(20); f.aufs_moped(); await takte(10)
	if "speichern" in nur:
		await _pol_neu(); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN); f.mitnehmen("jagd", "normal"); await takte(5); f.merken(); g.save(); g.state = g._heile(g._load(g.SAVE, {})); ok("gespeichert: steht bei der Polizei", Ver.da() and Ver.gebuehr() == 60); await _neu(Vector2(15, 975), -.6, true); ok("nach dem Laden auch", f.zustand == f.Z.LAUFEN and Ver.da() and bike.global_position.distance_to(Vector3(Ver.HOF.x, bike.global_position.y, Ver.HOF.z)) < 1.0)
		g.state.verwahrt = {s51 = "kaputt", xyz = {preis = 3}}; g._heile(g.state); ok("kaputte Eintraege fliegen raus", not g.state.has("verwahrt")); f.aufs_moped()
	if "viele" in nur:                                                                    # viele Jagden an zufaelligen Strassen: jede geht zu Ende, nie ein Zusammenstoss, danach ist alles frei
		var n_ := int(arg.get("laeufe", "12")); var weg_n := 0; var da_n := 0; var schlecht: Array[String] = []; var enge := 99.0; var laengste := 0.0; var geholt := 0; var aus_n := 0
		for i in n_:
			var hart: String = ["locker", "normal", "hart"][i % 3]; var o := _ort(); await _pol_neu(hart, o[0], o[1]); if bike.st.crashed: bike.crash.recover(bike); await takte(60)
			var q := Vector2(bike.global_position.x, bike.global_position.z); var v3 := -bike.global_basis.z; var lw: Dictionary = pol.netz.lage(q, Vector2(v3.x, v3.z).normalized(), true, 20.0)
			if lw.is_empty() or f.geht_ab() != "": aus_n += 1; continue
			var ids := PackedInt64Array([lw.a, lw.b]); ids.append_array(pol.netz.geradeaus(lw.a, lw.b, 160.0, true)); var l: RefCounted = pol.netz.linie(ids, true); if l == null or l.n() < 30: aus_n += 1; continue
			var c: Node3D = pol.wagen[0]; c.parken = false; c.halt_bei = Vector2.INF; c.fern = false; c.collision_layer = 8; c.setze(l, 4.0); c.set_meta("auftrag", "streife")
			if c.mitte().distance_to(q) < 9.0: c.setze(l, minf(26.0, l.n() - 8.0))
			pol.akte.assign([{id = "tempo", text = "Zu schnell", schwere = 2, wert = 30.0, sicht = 60.0}]); pol._erster = c; pol._grund = pol.grund(); pol._verfolgen(); await takte(20); f.absteigen(); await bis(150, func() -> bool: return f.zustand == f.Z.LAUFEN)
			var stehen := i % 4 == 3; var t := 0.0
			if stehen: await bis(60 * 60, func() -> bool: _mass(); return pol.phase in [0, 4])
			else: t = await _fliehe(150.0); laengste = maxf(laengste, t); weg_n += 1 if pol.phase == 0 else 0
			if pol.phase == 4: da_n += 1; await bis(60 * 45, func() -> bool: return pol.phase == 0)
			enge = minf(enge, eng); if eng < .3: schlecht.append("%s Wagen kam auf %.2f m heran bei %.0f/%.0f" % [hart, eng, q.x, q.y])
			if pol.phase != 0: schlecht.append("%s Phase %d nach dem Ende bei %.0f/%.0f, ausser Sicht %.0f s, Halt %.0f s" % [hart, pol.phase, q.x, q.y, pol.ausser_sicht, pol._halt_t])
			await takte(60 * 25); if not f.halt.is_empty() or f.sperre != "" or not bike.input_enabled: schlecht.append("haengt fest bei %.0f/%.0f" % [q.x, q.y])
			if Ver.da(): geholt += 1; f.aufs_moped(); if Ver.da() or f.zustand != f.Z.FAHREN: schlecht.append("ohne Moped bei %.0f/%.0f" % [q.x, q.y])
			print("   %2d %-6s %s %.0f/%.0f: Ende Phase %d nach %.0f s, naechster Wagen %.1f m, Stufe %d, Moped %s" % [i, hart, "steht" if stehen else "rennt", q.x, q.y, pol.phase, t, eng, pol.stufe, "abgeholt" if geholt and f.zustand == f.Z.FAHREN else "da"])
		ok("viele Jagden zu Fuss", schlecht.is_empty() and aus_n < n_, "%d gelaufen, %d ohne passende Strasse ausgelassen, %d weg, %d gestellt, naechster Wagen %.2f m, laengste %.0f s, %d mal Moped abgeholt" % [n_ - aus_n, aus_n, weg_n, da_n, enge, laengste, geholt]); for x in schlecht: print("        ", x)
	if is_instance_valid(pol): pol.queue_free()

# ================================================================ Netz
func _netz() -> void:
	net = load("res://scripts/net/net.gd").new(); root.add_child(net); net.upnp_an = false; Engine.max_fps = 60
	if arg.has("gast"):
		g.settings.name = "Gast"; if not await net.join("127.0.0.1:24789"): quit(1); return
		await takte(150); f.absteigen(); await takte(90); var o0 := f.global_position; f.fern = {weg = Vector2(-1, .3), rennen = false}; await takte(240); f.fern = {}; await takte(30); f.springen(); await takte(90); print("   Gast: Zustand %d, gelaufen %.1f m, Moped %s" % [f.zustand, f.global_position.distance_to(o0), bike.global_position]); await takte(200); f.zum_moped(); await takte(30); f.aufsteigen(); await takte(400); net.leave(); quit(0); return
	g.settings.name = "Chef"; ok("Spiel offen", await net.host(24789)); var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://dev/test_zufuss.gd", "--", "--teil=netz", "--gast"])
	ok("Gast kommt", await bis(60 * 60, func() -> bool: return net.players.size() > 1)); if net.players.size() < 2: OS.kill(pid); return
	var nr: int = net.players.keys().filter(func(k: int) -> bool: return k != net.ich)[0]; var k: Node3D = null; var sah := false; var weg := 0.0; var alt := Vector3.INF; var steh := Vector3.INF; var mweg := 0.0; var wieder := false; var hoch := 0.0
	for i in 60 * 27:
		await physics_frame; if not net.players.has(nr): break
		k = net.players[nr].knoten; if not is_instance_valid(k): continue
		if not is_instance_valid(k.n): k._modell(); continue          # ohne Bild baut er sich kein Moped
		if k.get("fuss") != null and k.fuss.an:
			var p: Vector3 = k.n.rider.global_position; if alt != Vector3.INF: weg += p.distance_to(alt)
			hoch = maxf(hoch, p.y - y(p)); alt = p; if not sah: steh = k.n.global_position
			sah = true; mweg = maxf(mweg, k.n.global_position.distance_to(steh))
		elif sah: wieder = true
	ok("Gast laeuft sichtbar", sah and weg > 5.0, "%.1f m" % weg); ok("sein Sprung ist zu sehen", hoch > .35 and hoch < .8, "%.2f m hoch" % hoch); ok("sein Moped bleibt stehen", sah and mweg < .25, "%.2f m" % mweg); ok("er sitzt wieder drauf", wieder); net.leave(); await takte(30); if OS.is_process_running(pid): OS.kill(pid)
