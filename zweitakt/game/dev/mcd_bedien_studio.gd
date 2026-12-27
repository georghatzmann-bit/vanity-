extends SceneTree
## Bedienung im Restaurant (Kisten statt Moebel, echte Masse) als Bildstreifen: tools/run.sh 420x420 --script res://dev/mcd_bedien_studio.gd -- --platz=16 --aus=/tmp/b --von=2.5 --bis=-3 --n=8 [--cam=seite|vorn|hinten --weit=2.4 --folgt=1]
## Zeiten = rest in Sekunden (20 = Nummer hingestellt, 0 = Essen steht). Zwischen den Bildern laufen Einzelschritte mit 1/60 s.
class Besuch extends Node:
	var nummern := {}
	func nummer_knoten(n: int) -> Node3D: return nummern.get(n)
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var m: Node = load("res://scripts/shop/mcd.gd").new(); m.selbst = false; root.add_child(m); m.set_process(false)
	if a.get("raum", "0") == "1": m.lade_jetzt()
	else: m.raum = Node3D.new(); m.raum.transform = m.form; m.add_child(m.raum); m._kisten(); m._stuhl_bau(-1); m._wege_bau(); m._ende()
	var e := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.7, .68, .64); u.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; u.ambient_light_color = Color(1.0, .95, .88); u.ambient_light_energy = .75; u.tonemap_mode = Environment.TONE_MAPPER_FILMIC; e.environment = u; m.add_child(e)
	var so := DirectionalLight3D.new(); so.rotation_degrees = Vector3(-58, 65, 0); so.light_energy = .9; so.light_color = Color(1, .95, .87); m.add_child(so)
	for c in m.raum.get_children(): if c is MeshInstance3D and c.position.y > 1.9: c.visible = false
	for q: String in ["tuer", "klang", "netz", "besuch", "gaeste", "bedienung"]: if m.get(q) is Node: (m.get(q) as Node).free()
	var nz: Node = load("res://dev/mcd_netz_attrappe.gd").new(); m.netz = nz; m.add_child(nz); m.wege = load("res://scripts/shop/mcd_wege.gd").new(); m.wege.mcd = m; m.wege.baue(); var bd: Node3D = load("res://scripts/shop/mcd_bedienung.gd").new(); bd.mcd = m; m.bedienung = bd; m.add_child(bd)
	var pl := int(a.get("platz", 16)); var p: Dictionary = m.platz(pl); var ti: Dictionary = m.tisch(p.tisch); var nr := Node3D.new()
	if ResourceLoader.exists("res://scripts/shop/mcd_tablett.gd") and a.get("echt", "1") == "1": nr = load("res://scripts/shop/mcd_tablett.gd").nummer(148)
	else: var mi := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(.10, .26, .03); mi.mesh = q; mi.position.y = .13; nr.add_child(mi); var g := Node3D.new(); g.name = "griff"; g.position = Vector3(.05, .10, 0); g.basis = Basis(Vector3(0, 0, -1), Vector3(0, -1, 0), Vector3(-1, 0, 0)); nr.add_child(g)
	m.add_child(nr); nr.global_transform = ti.nummer; var be := Besuch.new(); m.besuch = be; m.add_child(be); be.nummern[148] = nr
	var cam := Camera3D.new(); m.add_child(cam); cam.fov = 38; cam.make_current(); cam.global_position = m.welt(Vector2(9, 5), 2.5); nz.bestelle(148, pl, p.tisch, float(a.get("start", 20))); bd.abgestellt.connect(func(n: int, _t: Node3D) -> void: nz.geliefert(n); print("abgestellt bei rest %.2f" % nz.liste[0].rest)); var rest := float(a.get("start", 20)); var von := float(a.get("von", 2.5)); var bis := float(a.get("bis", -3.0)); var n := int(a.get("n", 8)); var weit := float(a.get("weit", 2.4))
	for i in n:
		var soll := lerpf(von, bis, float(i) / maxi(n - 1, 1))
		while rest > soll: rest -= 1.0 / 60; nz._process(1.0 / 60); bd._process(1.0 / 60); for k: Node3D in bd.kraefte: k._process(1.0 / 60)
		var k: Node3D = bd.kraefte[0] if not bd.kraefte.is_empty() else null; var st: Vector3 = ti.stell; var r: Vector3 = (ti.ort - ti.stell).normalized(); var q := r.cross(Vector3.UP); var mitte: Vector3 = (st + ti.ort) * .5 + Vector3(0, float(a.get("hoehe", .95)), 0)
		if k and a.get("folgt", "0") == "1": st = k.global_position; r = -k.global_basis.z; q = r.cross(Vector3.UP); mitte = st + Vector3(0, float(a.get("hoehe", .95)), 0)
		cam.global_position = mitte + {seite = q * weit + Vector3(0, .35, 0), links = -q * weit + Vector3(0, .35, 0), vorn = r * weit + q * .9 + Vector3(0, .5, 0), hinten = -r * weit + q * 1.2 + Vector3(0, .8, 0), oben = Vector3(0, weit, 0) - r * .4}[a.get("cam", "seite")]; cam.look_at(mitte)
		nz.set_process(false); bd.set_process(false); for x: Node3D in bd.kraefte: x.set_process(false)
		for j in (4 if i == 0 else 2): await process_frame
		await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png("%s_%02d.png" % [a.get("aus", "/tmp/b"), i])
		if k: print("%d rest %.2f Zustand %d Ort %s v %.2f" % [i, rest, k.stand, str(bd.ab(k.position)), k.v])
	print("ms ", bd.ms); quit()
