extends SceneTree
## Bestellsaeule ohne Laden: alle Schirme mit echten Tasten durchgehen und als Bogen speichern.
##   ZT_TIMEOUT=100 tools/run.sh 640x720 --script res://dev/mcd_saeule_studio.gd -- --aus=/tmp/s [--start=<datei.png> nur den Startbildschirm in voller Groesse] [--geld=50]
var S: Node; var netz: Node; var bilder: Array[Image] = []; var namen := []
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for i in 3: await process_frame
	var G: Node = root.get_node("Game"); G.state.money = int(a.get("geld", 50)); G.state.mcd_ct = 0; G.state.erase("mcd_letzt")
	root.add_child(load("res://scripts/career/economy.gd").new()); netz = load("res://scripts/net/mcd_netz.gd").new(); root.add_child(netz)
	var w := WorldEnvironment.new(); var u := Environment.new(); u.background_mode = Environment.BG_COLOR; u.background_color = Color(.5, .46, .4); w.environment = u; root.add_child(w)
	var c := Camera3D.new(); root.add_child(c); c.look_at_from_position(Vector3(.8, 1.7, 1.9), Vector3(0, 1.3, 0)); c.make_current()
	var t := Node3D.new(); root.add_child(t); t.position = Vector3(0, 1.45, 0)
	S = load("res://scripts/ui/mcd_saeule.gd").new(); root.add_child(S); S.geschlossen.connect(func(g: String) -> void: print("geschlossen ", g)); S.bestellt.connect(func(l: Array, ct: int, h: bool) -> void: print("bestellt ", l, " ", ct, " hier=", h, " geld ", G.state.money, " ct ", G.state.get("mcd_ct")))
	S.oeffne({nr = 3, schirm = t, schirm_gr = Vector2(.45, .8)}); await warte(.7)
	if a.has("start"): S.set_process(false); S._vp.size = Vector2i(900, 1600); S._sch._mit_tasten = false; S._sch.neu(); await warte(.3); await bild("start"); bilder[0].save_webp(a.start, true, .92); quit(); return
	await bild("start"); await fenster(a, "f0")
	await taste(KEY_ENTER); await bild("wo"); await taste(KEY_ENTER); await bild("karte")
	await taste(KEY_RIGHT); await taste(KEY_DOWN); await bild("karte_tasten")
	S._sch.rubrik = "McNuggets & Fingerfood"; S._sch.zeige("karte"); await warte(.3); await bild("karte_nug")
	S._sch.gericht(11); await warte(.3); await bild("gericht"); await taste(KEY_ENTER); await bild("groesse"); await taste(KEY_RIGHT); await taste(KEY_ENTER); await bild("beilage"); await taste(KEY_ENTER); await bild("getraenk"); await taste(KEY_ENTER); await bild("sosse"); await taste(KEY_DOWN); await taste(KEY_ENTER); await bild("dazu")
	S._sch.gericht(28); await warte(.2); await taste(KEY_ENTER); await taste(KEY_ENTER); S._sch.gericht(23); await warte(.2); await bild("gericht23"); await taste(KEY_ENTER); await taste(KEY_ENTER); await warte(.2)
	S._sch.gericht(59); await warte(.2); await taste(KEY_ENTER); await warte(.2); await bild("voll"); S._sch.zeige("korb"); await warte(.3); await bild("korb")
	await taste(KEY_ENTER, false); await warte(.35); await bild("nummer"); await warte(2.4); await bild("zahlen"); await warte(3.0); await bild("fertig"); await warte(4.0)
	S.oeffne({nr = 3, schirm = t, schirm_gr = Vector2(.45, .8)}); await warte(.7); S._sch.zeige("karte"); await warte(.3); await bild("letztes")
	S._sch.fehlt = 3; S._sch.zeige("geld"); await warte(.3); await bild("geld"); S._still = 46.0; await warte(1.2); print("still ", S._still, " frage ", S._sch.frage); await bild("noch_da"); await fenster(a, "f1")
	var sp := 6; var bw := 360; var bh := 640; var z := ceili(bilder.size() / float(sp)); var o := Image.create(sp * (bw + 6), z * (bh + 6), false, Image.FORMAT_RGB8)
	for i in bilder.size(): var b := bilder[i]; b.convert(Image.FORMAT_RGB8); b.resize(bw, bh, Image.INTERPOLATE_LANCZOS); o.blit_rect(b, Rect2i(0, 0, bw, bh), Vector2i((i % sp) * (bw + 6), i / sp * (bh + 6)))
	o.save_jpg("%s_bogen.jpg" % a.get("aus", "/tmp/s"), .9); print(namen); quit()
func warte(s: float) -> void: await create_timer(s).timeout
func taste(k: int, ruhig := true) -> void:
	for an in [true, false]: var e := InputEventKey.new(); e.keycode = k; e.physical_keycode = k; e.pressed = an; Input.parse_input_event(e); await process_frame
	if ruhig: await warte(.36)
func bild(n: String) -> void:
	if S._vp == null or not is_instance_valid(S._vp): print("zu bei ", n); return
	await RenderingServer.frame_post_draw; bilder.append(S._vp.get_texture().get_image()); namen.append(n + ":" + S._sch.schirm)
func fenster(a: Dictionary, n: String) -> void: await RenderingServer.frame_post_draw; root.get_texture().get_image().save_jpg("%s_%s.jpg" % [a.get("aus", "/tmp/s"), n], .88)
