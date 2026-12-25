extends SceneTree
## Hat jedes Auto sein eigenes Bild? godot --headless --path game --script res://dev/test_autovorrat.gd   (Ende 0 = ja)
## In 0.2.0 lag derselbe Wagen mehrfach im Vorrat: Standen zwei Kombis nah beieinander, war einer unsichtbar, den Stosskasten hatte er trotzdem.
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var w := Node3D.new(); root.add_child(w); var l: Node3D = load("res://scripts/life/life.gd").new(); l.nur = ["nix"]; l.bilder = true; w.add_child(l); await l.build(null); var v: Node = l.verkehr; v.dichte = 0.0; var schlecht := 0
	for a: String in v._pool: var z := _versch(v._pool[a]); schlecht += v._pool[a].size() - z; print("Vorrat %s: %d Eintraege, %d verschiedene" % [a, v._pool[a].size(), z])
	var sp: Dictionary = l.netz.naechste_spur(Vector2(310, 927), Vector2.ZERO, 40.0, true); v.kamera = l.netz.ort(sp.id, sp.s); v.blick = Vector3.FORWARD
	for art: String in ["kombi", "kompakt", "klein", "suv", "limo", "transporter"]:
		for x in v.wagen.duplicate(): v.weg(x)
		for i in 5: v.setze(art, sp.id, float(sp.s) + (i - 2.0) * 9.0, {v = 0.0})
		for i in 3: await process_frame
		var b := {}; var ks: Array = v.wagen.filter(func(x: RefCounted) -> bool: return x.art == art and x.nah != null)
		for x in ks: b[x.nah] = 1
		schlecht += ks.size() - b.size(); print("%s beieinander: %d, eigene Bilder: %d, unsichtbar: %d" % [art, ks.size(), b.size(), ks.size() - b.size()])
	print("Ergebnis: ", "alles gut" if schlecht == 0 else "%d FEHLER" % schlecht); quit(1 if schlecht else 0)
func _versch(l: Array) -> int:
	var d := {}
	for f in l: d[f] = 1
	return d.size()
