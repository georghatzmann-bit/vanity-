extends SceneTree
## SITZEN, ESSEN, TRAGEN ansehen: echter Raum (scripts/shop/mcd.gd), echte Figur, echter Ablauf (scripts/bike/zufuss_sitz.gd), kein Moped, keine Stadt.
## ZT_TIMEOUT=280 tools/run.sh 960x540 --script res://dev/sitz_studio.gd -- <plaetze: 2,20,34> <ordner/> [--teil=setzen,auf] [--n=12] [--von=seite|gegen|vorn|schraeg|oben|hinten] [--b=300] [--ohne] (nur messen, ohne Bild)
## Rechnet jede Bewegung einmal durch und misst (Becken auf der Flaeche, Fuesse am Boden, Rutschen, Spruenge), dann noch einmal mit n Augenblicken als Bildstreifen.
const DT := 1.0 / 60.0; const REIHEN := 2
const VON := {seite = Vector3(3.4, 1.15, -.35), gegen = Vector3(-3.4, 1.15, -.35), vorn = Vector3(.9, 1.5, -3.3), schraeg = Vector3(2.3, 1.9, -2.4), schraeg2 = Vector3(-2.3, 1.9, -2.4), oben = Vector3(.4, 3.4, -.9), hinten = Vector3(1.6, 1.8, 2.7)}
var g: Node; var m: Node3D; var r: Node3D; var gang: RefCounted; var si: Node; var cam: Camera3D; var out := ""; var B := 300; var H := 420; var n := 12; var von := "seite"; var bilder := true; var fov := 34.0; var naeher := 1.0
var mess := {}; var war := {}; var fertig := ""; var q := {}          ## Saeule oder Rueckgabe, vor der er steht
class Boden extends Node3D:
	func ground_y(_x: float, _z: float, _h := INF) -> float: return 0.0
class Welt extends Node3D:
	var sys := {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := OS.get_cmdline_user_args(); out = a[1]; DirAccess.make_dir_recursive_absolute(out); var teile := PackedStringArray(["setzen", "auf"])
	for x in a:
		if x.begins_with("--n="): n = int(x.trim_prefix("--n="))
		if x.begins_with("--von="): von = x.trim_prefix("--von=")
		if x.begins_with("--b="): B = int(x.trim_prefix("--b=")); H = int(B * 1.3)
		if x.begins_with("--nah="): naeher = float(x.trim_prefix("--nah="))
		if x.begins_with("--teil="): teile = x.trim_prefix("--teil=").split(",")
		if x == "--ohne": bilder = false
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.stufe_auto = false; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false; var w := Welt.new(); root.add_child(w); w.sys = {ground = Boden.new()}; w.add_child(w.sys.ground); g.world = w
	m = load("res://scripts/shop/mcd.gd").new(); m.process_mode = Node.PROCESS_MODE_DISABLED; if m.get("leute_an") != null: m.leute_an = false
	root.add_child(m); m.lade_jetzt(); w.sys.mcd = m; if m.get("_teil") is Dictionary and m._teil.get("grob"): m._teil.grob.visible = false          # die einfachen Koerper fuer weit weg
	m.raum.visible = true
	if not "--licht" in a: for k: Node in m.find_children("*", "", true, false): if k is Light3D or k is ReflectionProbe or k is SubViewport or k is CPUParticles3D: k.set("visible", false)          # das echte Licht rechnet hier zu lange
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-52, 40, 0); so.light_energy = 1.3; so.shadow_enabled = true; so.directional_shadow_max_distance = 9.0; so.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL; root.add_child(so)
	var we := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(.62, .66, .70); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(.86, .88, .95); e.ambient_light_energy = .75; e.tonemap_mode = Environment.TONE_MAPPER_AGX; we.environment = e; root.add_child(we)
	cam = Camera3D.new(); root.add_child(cam); cam.make_current(); g.camera = cam; root.disable_3d = true
	for i in 6: await physics_frame
	for nr in a[0].split(","): await platz(int(nr), teile)
	quit()
func figur(p: Dictionary) -> void:
	if r: r.queue_free(); si.queue_free()
	r = load("res://scripts/bike/rider.gd").new(); root.add_child(r); r.setup("fahrer", null); r.helm("ohne" if "--ohnehelm" in OS.get_cmdline_user_args() else "integral"); r.set_process(false); gang = load("res://scripts/bike/zufuss_gang.gd").new(); var d: Vector3 = p.einstieg - p.gang; gang.an(r, p.gang, atan2(-d.x, -d.z)); gang.setze(p.gang, atan2(-d.x, -d.z))
	si = load("res://scripts/bike/zufuss_sitz.gd").new(); root.add_child(si); si.gang = gang; si.stuhl_setze = m.stuhl_setze; si.stuhl_ruhe = m.stuhl; si.fertig.connect(func(x: String) -> void: fertig = x)
	for i in 20: schritt()
func schritt() -> void: si.bild(DT)
func platz(nr: int, teile: PackedStringArray) -> void:
	var p: Dictionary = m.platz(nr); print("== Platz ", nr, " ", p.art, " Tisch ", p.tisch)
	for j in m._stuehle.size(): if j + 1 != int(p.stuhl): m.stuhl_setze(j + 1, Transform3D(Basis(), Vector3(0, -50, 0)))          # die Nachbarn verdecken nur
	for t in teile: await lauf(t, nr, p)
var tab: Node3D; var num: Node3D
## Was vor der Bewegung schon war
func vorher(t: String, p: Dictionary) -> void:
	figur(p); if tab: tab.queue_free(); tab = null
	if num: num.queue_free(); num = null
	if p.stuhl: m.stuhl_setze(p.stuhl, m.stuhl(p.stuhl))
	si.helm_auto = false; q = m.rueckgabe(1) if t == "rueck" else m.saeule(1) if t in ["tippen", "karte"] else {}; if not q.is_empty(): gang.setze(q.steh, q.gier); for i in 5: schritt()
	if t in ["setzen", "nummer", "tippen", "karte"]:
		if t == "nummer": num = nummer(); root.add_child(num); num.global_transform = Transform3D(Basis(Vector3.UP, gang.gier + PI), gang.ort + Basis(Vector3.UP, gang.gier) * Vector3(-.1, 1.05, -.5)); si.nimm(num, "l"); for i in 90: schritt()
		return
	if t != "rueck": si.gleich_da(p); for i in 90: schritt()
	if t in ["helm"]: return
	if t in ["helmauf", "aufhelm"]:
		si.helm_ablegen()
		for i in 400:
			schritt()
			if si._tun.is_empty() and i > 5: break
	if t in ["helmauf", "auf", "aufhelm"]: return
	r.helm_ab(true)
	tab = tablett() if t not in ["tunken", "tunkpommes"] else load("res://scripts/shop/mcd_tablett.gd").baue([28, 9, 35, 44]); root.add_child(tab); tab.global_transform = p.tablett; if t == "rueck": tab.global_transform = Transform3D(Basis(Vector3.UP, gang.gier), gang.ort + Basis(Vector3.UP, gang.gier) * Vector3(0, .75, -.5)); return
	for i in 30: schritt()
## Eine Bewegung: erst messen, dann dieselbe noch einmal mit Bildern
func lauf(t: String, nr: int, p: Dictionary) -> void:
	seed(nr); vorher(t, p); mess = {}; war = {}; fertig = ""; seed(nr); los(t, p); var i := 0; var zeit := {}
	while i < (330 if t == "burger" else 60 * 20) and not ist_fertig(t, i): schritt(); messe(i); var ph := "%s%d/%d" % [si.phase, si._plan.size(), si._tun.size()]; zeit[ph] = float(zeit.get(ph, 0.0)) + DT; i += 1
	print("  %s: %.2f s, fertig=%s" % [t, i * DT, fertig]); var zt := ""; for k: String in zeit: zt += "%s %.2f  " % [k, zeit[k]]
	print("     ", zt); var mt := ""; for k: String in mess: mt += "%s %s  " % [k, mess[k]]
	print("     ", mt)
	if not bilder: return
	seed(nr); vorher(t, p); seed(nr); fertig = ""; los(t, p); var sp := ceili(n / float(REIHEN)); var bild := Image.create(B * sp, H * REIHEN, false, Image.FORMAT_RGB8); var s := 0
	for k in n:
		while s < int(round(k * (i - 1.0) / (n - 1.0))): ist_fertig(t, s); schritt(); s += 1          # ist_fertig loest auch die zweite Haelfte aus (zweiter Tipp, Klappe)
		await foto(bild, k, p)
	bild.save_png(out + "p%d_%s_%s.png" % [nr, t, von])
func los(t: String, p: Dictionary) -> void:
	match t:
		"setzen": si.setzen(p)
		"nummer": si.setzen(p)
		"auf", "aufhelm": si.aufstehen()
		"helm": si.helm_ablegen()
		"helmauf": si.helm_aufsetzen()
		"burger": si.iss(tab, 0)
		"pommes": si.iss(tab, 1)
		"trinken": si.iss(tab, 2)
		"tunken": si.iss(tab, 0)
		"tunkpommes": si.iss(tab, 2)
		"mitauf": si.aufstehen(tab)
		"rueck": si.trage(tab)
		"tippen": si.tippe(q.schirm.global_transform * Vector3(.08, .12, 0))
		"karte": si.zeige_karte(q.karte.global_position)
var _dann := false
func ist_fertig(t: String, i: int) -> bool:
	if i == 0: _dann = false
	if t in ["setzen", "auf", "aufhelm", "mitauf"]: return fertig in ["setzen", "aufstehen"]
	if t == "nummer" and not _dann: if fertig == "setzen": _dann = true; si.leg_ab(si.p.nummer)
	if t == "nummer": return _dann and si._tun.is_empty() and i > 20
	if t == "tippen": if i == 45: si.tippe(q.schirm.global_transform * Vector3(-.12, -.22, 0))
	if t == "tippen": return i > 170
	if t == "rueck": if i == 100: si.kipp_aus(q.klappe); si.leg_ab(q.ablage)
	return si._tun.is_empty() and i > (150 if t == "rueck" else 20)
## Ersatz, bis scripts/shop/mcd_tablett.gd da ist (gleiche Knoten, gleiche Aufrufe)
class Tab extends Node3D:
	var st := [4, 8, 4]; var d: Array = []
	func dinge() -> Array: return d
	func stufe(i: int) -> int: return st[i]
	func weniger(i: int) -> bool: st[i] = maxi(0, st[i] - 1); return st[i] > 0
	func leer() -> bool: return st[0] + st[1] + st[2] == 0
	func happen(_i: int) -> Node3D: var k := Node3D.new(); var q := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(.008, .008, .06); q.mesh = b; q.material_override = mat(Color(.95, .78, .30)); k.add_child(q); return k
	static func mat(c: Color) -> StandardMaterial3D: var ma := StandardMaterial3D.new(); ma.albedo_color = c; return ma
static func punkt(k: Node3D, n: String, o: Vector3, la := Vector3.FORWARD, qu := Vector3.DOWN) -> void: var g := Node3D.new(); g.name = n; qu = (qu - la.normalized() * qu.dot(la.normalized())).normalized(); la = la.normalized(); g.transform = Transform3D(Basis(la, qu, la.cross(qu)), o); k.add_child(g)
static func form(k: Node3D, me: Mesh, o: Vector3, c: Color) -> void: var q := MeshInstance3D.new(); q.mesh = me; q.position = o; q.material_override = Tab.mat(c); k.add_child(q)
static func zyl(r0: float, r1: float, h: float) -> CylinderMesh: var c := CylinderMesh.new(); c.bottom_radius = r0; c.top_radius = r1; c.height = h; return c
static func qua(g_: Vector3) -> BoxMesh: var b := BoxMesh.new(); b.size = g_; return b
func tablett() -> Node3D:
	var pf := "res://scripts/shop/mcd_tablett.gd"; if ResourceLoader.exists(pf) and not "--ersatz" in OS.get_cmdline_user_args(): return load(pf).baue([11, 35, 44])
	var x := Tab.new(); form(x, qua(Vector3(.42, .018, .31)), Vector3(0, .009, 0), Color(.35, .33, .31)); punkt(x, "griff_l", Vector3(-.205, .004, .03), Vector3(.55, 0, -.83), Vector3(-.83, 0, -.55)); punkt(x, "griff_r", Vector3(.205, .004, .03), Vector3(-.55, 0, -.83), Vector3(.83, 0, -.55))
	var bu := Node3D.new(); x.add_child(bu); bu.position = Vector3(-.09, .02, .03); form(bu, zyl(.052, .048, .06), Vector3(0, .03, 0), Color(.80, .55, .28)); punkt(bu, "hand_l", Vector3(-.052, .03, .01), Vector3(.35, .2, -.9), Vector3(-.35, -.9, 0)); punkt(bu, "hand_r", Vector3(.052, .03, .01), Vector3(-.35, .2, -.9), Vector3(.35, -.9, 0)); var mu := Node3D.new(); mu.name = "mund"; mu.position = Vector3(0, .03, .05); bu.add_child(mu)
	var po := Node3D.new(); x.add_child(po); po.position = Vector3(.10, .02, .05); form(po, qua(Vector3(.09, .09, .04)), Vector3(0, .045, 0), Color(.80, .15, .12)); form(po, qua(Vector3(.07, .05, .03)), Vector3(0, .10, 0), Color(.95, .78, .30)); punkt(po, "hand_r", Vector3(0, .125, 0), Vector3(0, -.8, -.5), Vector3(1, 0, 0))
	var be := Node3D.new(); x.add_child(be); be.position = Vector3(.12, .02, -.09); form(be, zyl(.032, .044, .15), Vector3(0, .075, 0), Color(.92, .92, .90)); form(be, zyl(.004, .004, .09), Vector3(0, .19, .0), Color(.9, .9, .9)); punkt(be, "hand_r", Vector3(.042, .08, 0), Vector3(-.2, .1, -.95), Vector3(0, -1, 0)); mu = Node3D.new(); mu.name = "mund"; mu.position = Vector3(0, .235, 0); be.add_child(mu)
	x.d = [{i = 0, name = "Burger", griff = "zwei", knoten = bu}, {i = 1, name = "Pommes", griff = "happen", knoten = po}, {i = 2, name = "Becher", griff = "eine", knoten = be}]; return x
func nummer() -> Node3D:
	var pf := "res://scripts/shop/mcd_tablett.gd"; if ResourceLoader.exists(pf) and not "--ersatz" in OS.get_cmdline_user_args(): return load(pf).nummer(123)
	var x := Node3D.new(); form(x, zyl(.045, .045, .012), Vector3(0, .006, 0), Color(.15, .15, .15)); form(x, zyl(.006, .006, .20), Vector3(0, .10, 0), Color(.15, .15, .15)); form(x, qua(Vector3(.11, .09, .01)), Vector3(0, .23, 0), Color(.95, .75, .15)); punkt(x, "griff", Vector3(0, .09, .01), Vector3(-.2, 0, -1), Vector3(0, -1, 0)); return x
func _max(k: String, v: float, i: int) -> void: if not mess.has(k) or v > float(mess[k].x): mess[k] = Vector2(snappedf(v, .001), i)
func messe(i: int) -> void:
	if si._stueck and is_instance_valid(si._stueck) and si._tunk > .5: var sp: Vector3 = (si._stueck.find_child("mund", true, false) as Node3D).global_position; for d: Dictionary in tab.dinge(): if d.griff == "tunken": var ab := snappedf(sp.distance_to((d.knoten as Node3D).global_position + Vector3.UP * .012), .001); if ab < float(mess.get("Sosse", Vector2(9, 0)).x): mess["Sosse"] = Vector2(ab, i)
	var l: Transform3D = r.global_transform; var jetzt := {}
	for b: String in ["pelvis", "head", "hand_l", "hand_r", "foot_l", "foot_r", "calf_l", "calf_r", "lowerarm_l", "lowerarm_r"]: var o: Vector3 = l * (r.P[r.bi[b]] as Vector3); jetzt[b] = o
	if not war.is_empty():
		for b: String in jetzt: var v: float = (jetzt[b] as Vector3).distance_to(war[b]); _max("weg_" + b, v, i)
		for k in 2:
			var fp: Vector3 = gang._fp[k]; var fo: Vector3 = war["f%d" % k]; if absf(fp.y - m.form.origin.y) < .002 and absf(fo.y - m.form.origin.y) < .002: _max("rutsch%d" % k, Vector2(fp.x - fo.x, fp.z - fo.z).length(), i)
			_max("tief%d" % k, m.form.origin.y - fp.y, i)
	for k in 2: jetzt["f%d" % k] = gang._fp[k]
	for h: String in gang.greif: var q: Dictionary = gang.greif[h]; if float(q.k) > .98 and gang._mz <= 0.0: _max("hand_ab_" + h, (gang.hand_welt(h).origin as Vector3).distance_to((q.x as Transform3D).origin), i)
	war = jetzt; mess["becken"] = snappedf((l * (r.P[r.bi.pelvis] as Vector3)).y - m.form.origin.y - float(si.p.get("hoch", .45)), .001)
func foto(bild: Image, k: int, p: Dictionary) -> void:
	var weit: float = (p.ort as Vector3).distance_to(p.einstieg) if p.art == "bank" else 0.0; var x := Transform3D(Basis(Vector3.UP, p.gier), (p.ort as Vector3).lerp(p.einstieg, .5 if p.art == "bank" else 0.0)); if not q.is_empty(): x = Transform3D(Basis(Vector3.UP, q.gier), q.steh)
	var v: Vector3 = VON[von] * naeher * (1.0 + weit * .28); var zi: Vector3 = x * (Vector3(0, .80, .05) if q.is_empty() else Vector3(0, 1.10, -.2)); var o: Vector3 = x * v; cam.fov = fov; cam.look_at_from_position(o, zi); cam.near = maxf(.05, o.distance_to(zi) - 1.15 - weit * .3); root.disable_3d = false; await process_frame; await process_frame; await RenderingServer.frame_post_draw; root.disable_3d = true
	var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); var br := mini(im.get_width(), int(im.get_height() * float(B) / H)); im = im.get_region(Rect2i((im.get_width() - br) / 2, 0, br, im.get_height())); im.resize(B, H, Image.INTERPOLATE_LANCZOS); bild.blit_rect(im, Rect2i(0, 0, B, H), Vector2i(k % ceili(n / float(REIHEN)) * B, k / ceili(n / float(REIHEN)) * H))
