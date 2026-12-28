extends "res://dev/test_zufuss.gd"
## Ein- und Aussteigen, Laufen, Speichern mit dem Opel Rocks: dieselben Pruefungen wie test_zufuss.gd, nur sitzt der Fahrer im Auto.
##   godot --headless --fixed-fps 60 --path . --script res://dev/test_rocks_fuss.gd -- --teil=kern --mal=30 [--saat=2]
const FZ := preload("res://scripts/bike/fahrzeug.gd")
func _neu(p: Vector2, yaw: float, laden := false) -> void:
	if not g.state.bikes.has("rocks"): g.state.bikes["rocks"] = g.stock_config("rocks")
	g.state.current = "rocks"
	if is_instance_valid(f): f.queue_free(); bike.queue_free(); g.fuss = null; await process_frame
	bike = FZ.neu("rocks"); root.add_child(bike); bike.setup(g.config()); g.player = bike; bike.teleport(Vector3(p.x, w.sys.ground.ground_y(p.x, p.y) + .05, p.y), yaw)
	f = load("res://scripts/bike/zufuss.gd").new(); root.add_child(f); f.verbinde(bike); if laden: f.laden()
	await takte(40)
## Durch die Tuer dauert laenger als vom Moped herunter (ein_aus.gd AUS_S)
func bis(n: int, c: Callable) -> bool: return await super(n + 100, c)
