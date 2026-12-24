extends SceneTree
## Speicher je Teilsystem (ohne Grafikkarte: nur der Hauptspeicher). godot --headless --path . --script res://dev/speicher.gd
func _mb() -> String:
	var rss := 0
	for l in FileAccess.get_file_as_string("/proc/self/status").split("\n"): if l.begins_with("VmRSS"): rss = int(l.get_slice(":", 1).to_int() / 1024.0)
	return "statisch %d MB, gesamt %d MB, Objekte %d" % [OS.get_static_memory_usage() / 1048576, rss, Performance.get_monitor(Performance.OBJECT_COUNT)]
func _init() -> void: los.call_deferred()
func los() -> void:
	print("Start: ", _mb()); var n: Node = load("res://scripts/core/main.gd").new(); root.add_child(n)
	while n.get("world") == null: await process_frame
	n.world.progress.connect(func(t: String, f: float) -> void: print("vor %s (%.0f %%): %s" % [t, f * 100.0, _mb()]))
	while not Game_menue(n): await process_frame
	for i in 60: await process_frame
	print("Menue: ", _mb()); quit()
func Game_menue(n: Node) -> bool: return n.get("_show") != null and n.mod.has("net")
