extends SceneTree
## Regie-Kamera: Vorrang, Wechsel, Besitzer verschwindet, Menue mittendrin: die Spielkamera ist immer wieder da. godot --headless --path . --script res://dev/test_regie_kamera.gd
var gut := 0; var rot := 0
func ok(b: bool, t: String) -> void: gut += int(b); rot += int(not b); print("  gut  " if b else "  ROT  ", t)
func _initialize() -> void: _lauf.call_deferred()
func warte(n: int) -> void: for i in n: await process_frame
func _lauf() -> void:
	await process_frame; var G: Node = root.get_node("Game"); G.fluechtig = true; G.in_menu = false
	var welt := Node3D.new(); root.add_child(welt); var kam := Camera3D.new(); welt.add_child(kam); kam.position = Vector3(0, 2, 6); kam.make_current(); G.camera = kam
	var R: Node = load("res://scripts/szene/regie.gd").hole(); await process_frame; ok(R == load("res://scripts/szene/regie.gd").hole(), "es gibt nur eine Regie")
	var a := Node3D.new(); var b := Node3D.new(); welt.add_child(a); welt.add_child(b); b.position = Vector3(4, 0, 0); var weg := []; R.genommen.connect(func(w: Node) -> void: weg.append(w))
	ok(R.kamera_an(a, {vorrang = 40, balken = true}), "a bekommt die Kamera"); R.einstellung({von = Vector3(3, 2, 3), nach = Vector3(2, 1, 2), auf = {an = a, versatz = Vector3(0, 1, 0)}, sek = .3, mm = 50.0}); await warte(3)
	ok(root.get_camera_3d() == R.kamera() and G.camera == R.kamera(), "Regiekamera ist an"); ok(R.kamera().global_position.distance_to(Vector3(3, 2, 3)) < 1.0, "steht am Anfang der Fahrt"); var z := (Vector3(0, 1, 0) - R.kamera().global_position as Vector3).normalized(); ok(z.dot(-R.kamera().global_basis.z) > .999, "schaut auf a")
	ok(not R.kamera_an(b, {vorrang = 40}), "gleich wichtig bekommt sie nicht"); ok(R.kamera_an(b, {vorrang = 80}), "wichtiger bekommt sie"); ok(weg == [a], "a wird gesagt, dass sie weg ist"); R.kamera_aus(a); ok(R.laeuft(80), "a kann sie b nicht wegnehmen"); ok(not R.laeuft(90), "laeuft(90) sagt nein")
	R.kamera_aus(b, .1); await create_timer(.3).timeout; await warte(2); ok(root.get_camera_3d() == kam and G.camera == kam and R.kamera() == null, "danach wieder die Spielkamera")
	R.kamera_an(b, {balken = true}); R.einstellung({nach = Vector3(1, 1, 1), auf = Vector3.ZERO}); await warte(3); b.queue_free(); await create_timer(.6).timeout; await warte(2); ok(root.get_camera_3d() == kam and not R.laeuft(), "Besitzer weg: Spielkamera wieder da"); ok(R._ebene == null, "keine Balken mehr")
	R.kamera_an(a, {balken = true, vorrang = 70}); await warte(3); weg.clear(); G.in_menu = true; await warte(3); ok(root.get_camera_3d() == kam and weg == [a], "Menue: sofort zurueck, a weiss es"); ok(not R.kamera_an(a), "im Menue gibt es keine Szene"); G.in_menu = false
	R.kamera_an(a); await warte(2); kam.queue_free(); await warte(2); R.kamera_aus(a); await create_timer(.5).timeout; await warte(2); ok(R.kamera() == null, "Spielkamera verschwunden: kein Absturz, Regie raeumt auf")
	# halle
	var M: Node3D = load("res://scripts/net/mitfahrer.gd").new(); var X := Transform3D(Basis(), Vector3(1, 2, 3))
	M.halle_setze(&"rennen", 3); ok(M.halle == 3, "halle: rennen"); M.halle_setze(&"spaet", 2, X, Vector3.ONE, true); ok(M.halle == 2 and M.lage == X and M.unten, "halle: spaet geht vor"); M.halle_setze(&"szene", 1); ok(M.halle == 1 and not M.unten, "halle: szene geht vor"); M.halle_frei(&"spaet"); ok(M.halle == 1, "halle: szene bleibt"); M.halle_frei(&"szene"); ok(M.halle == 3, "halle: rennen wieder"); M.halle_frei(&"rennen"); ok(M.halle == 0 and not M.unten, "halle: am Ende sichtbar"); M.free()
	print("ERGEBNIS regie: %d gut, %d rot" % [gut, rot]); quit(1 if rot else 0)
