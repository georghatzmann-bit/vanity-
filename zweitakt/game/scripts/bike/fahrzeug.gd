extends RefCounted
## MOPED ODER AUTO: Mopeds fahren mit bike.gd und bike_visual.gd, der Rocks (vier Raeder) mit vierrad.gd und vierrad_optik.gd. Wer ein Fahrzeug nur anhand seiner id anlegt, fragt hier.
##   auto(id) -> bool · neu(id) -> Fahrzeugknoten (setup() ruft man selbst) · sicht(id, alt) -> Modell (alt wird weiterbenutzt, wenn es passt, sonst ersetzt) · passt(knoten, id)
##   wort(id) -> "Auto" | "Moped" (beide saechlich: "dein Auto", "das Moped")
##   datei(id) -> Modelldatei oder ""
##   tausche(alt) -> der Spieler faehrt ab jetzt das Fahrzeug aus Game.config(); Kamera, zu Fuss und main.gd wissen Bescheid. bike.gd ruft das selbst, wenn das Skript nicht mehr passt
const MOPED := "res://scripts/bike/bike.gd"
const AUTO := "res://scripts/bike/vierrad.gd"
const SICHT := "res://scripts/bike/bike_visual.gd"
const SICHT_AUTO := "res://scripts/bike/vierrad_optik.gd"
static func _spiel() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
static func auto(id: String) -> bool:
	var g := _spiel(); if g == null: return id == "rocks"
	var k: Variant = (g.catalog.get("bikes", {}) as Dictionary).get(id); return k is Dictionary and int((k.get("base", {}) as Dictionary).get("raeder", 2)) == 4
static func wort(id := "") -> String:
	if id == "": var g := _spiel(); id = str(g.state.get("current", "")) if g and g.state is Dictionary else ""
	return "Auto" if auto(id) else "Moped"
## Text fuer das Fahrzeug id ("" = das gerade gefahrene): aus "dein Moped" wird "dein Auto"
static func text(s: String, id := "") -> String:
	if not ("Moped" in s or "Lenker" in s) or wort(id) == "Moped": return s
	return s.replace("am Lenker ist nur noch", "an der Tür ist nur noch").replace("Der Lenker", "Das Lenkrad").replace("den Lenker", "das Lenkrad").replace("Lenker", "Lenkrad").replace("Moped", "Auto")
## Modelldatei. Gibt es sie nicht: ""
static func datei(id: String) -> String: var p := ("res://assets/models/autos/%s.glb" if auto(id) else "res://assets/models/mopeds/%s.glb") % id; return p if ResourceLoader.exists(p) else ""
static func ist_auto(n: Variant) -> bool: return n is Node and is_instance_valid(n) and (n as Node).get("raeder") is Array
static func passt(n: Node, id: String) -> bool: return ist_auto(n) == auto(id)
static func sicht_auto(v: Node) -> bool: return v.get_script() != null and (v.get_script() as Script).resource_path == SICHT_AUTO
static func neu(id: String) -> Node3D: return (load(AUTO if auto(id) else MOPED) as GDScript).new()
static func sicht(id: String, alt: Node3D = null) -> Node3D:
	var pfad := SICHT_AUTO if auto(id) else SICHT
	if is_instance_valid(alt) and alt.get_script() and (alt.get_script() as Script).resource_path == pfad: return alt
	var n: Node3D = (load(pfad) as GDScript).new()
	if is_instance_valid(alt):
		n.name = alt.name; n.visible = alt.visible; var e := alt.get_parent()
		if e: var i := alt.get_index(); var x := alt.transform; alt.name = "alt"; e.remove_child(alt); e.add_child(n); e.move_child(n, i); n.transform = x
		alt.queue_free()
	return n
static func tausche(alt: RigidBody3D) -> RigidBody3D:
	var g := _spiel(); var c: Dictionary = g.config(); var e := alt.get_parent(); var n := neu(str(c.get("bike", "s51"))) as RigidBody3D; if e == null: return alt
	var x := alt.global_transform; var fuss: Variant = g.fuss if is_instance_valid(g.fuss) and g.fuss.get("b") == alt else null; var steht: bool = alt.geparkt; var kam: Variant = null
	n.name = alt.name; alt.name = "Vorheriges"; n.process_mode = alt.process_mode; n.input_enabled = alt.input_enabled; n.lenk_mal = alt.lenk_mal
	alt.set_physics_process(false); alt.set_process(false); alt.freeze = true; alt.collision_layer = 0; alt.collision_mask = 0; alt.visible = false
	e.add_child(n); e.move_child(n, alt.get_index()); g.player = n; n.setup(c)
	if e.get("bike") == alt: e.set("bike", n)
	if e.get("cam") is Node: kam = e.get("cam")
	if is_instance_valid(alt.audio): alt.audio.queue_free(); alt.audio = null
	n.st.headlight = alt.st.headlight
	if fuss: fuss.neues_fahrzeug(n, x)
	if fuss == null or not steht:
		var p := x.origin; var yaw := x.basis.get_euler().y; if absf(x.basis.z.y) > .8 or x.basis.y.y < .3: yaw = alt.safe_yaw
		n.teleport(p, yaw); if n.is_inside_tree() and n.crash.has_method("_platz_frei") and not n.crash._platz_frei(n, p, yaw): _platz_suchen(n, p, yaw)
	if is_instance_valid(kam) and kam.get("bike") == alt: kam.follow(n); if kam.has_method("schnitt"): kam.schnitt()
	alt.queue_free(); return n
## Das Auto ist breiter als das Moped, das eben noch hier stand: ein paar Meter weiter, wo es passt
static func _platz_suchen(n: RigidBody3D, p: Vector3, yaw: float) -> void:
	var sp := n.get_world_3d().direct_space_state; if sp == null: return
	for d: float in [1.0, 1.8, 2.8, 4.0, 5.5, 7.5]:
		for i in 12:
			var a := yaw + TAU * i / 12.0; var q := p + Vector3(sin(a), 0, cos(a)) * d; var f := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 1.6, q - Vector3.UP * 2.0, 3, [n.get_rid()]); var h := sp.intersect_ray(f)
			if h.is_empty() or (h.normal as Vector3).y < .85 or absf((h.position as Vector3).y - p.y) > 1.0: continue
			q.y = (h.position as Vector3).y; var s := PhysicsRayQueryParameters3D.create(p + Vector3.UP * .9, q + Vector3.UP * .9, 3, [n.get_rid()]); if not sp.intersect_ray(s).is_empty(): continue
			for g: float in [yaw, yaw + PI * .5]: if n.crash._platz_frei(n, q, g): n.teleport(q, g); return
