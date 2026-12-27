extends "res://dev/ui_studio2.gd"
## Bilder zum Sprechen im Spiel: tools/run.sh 1920x1080 --script res://dev/stimme_studio.gd -- --out=/pfad/ --flach --nur=sprech0,sprech1,sprech2,sprech3,reden0,reden1,name0
## sprech 0 aus, 1 Taste halten und Pegel, 2 immer an mit Mitspielern, 3 Fehler · reden 0 Lobby mit Stumm, 1 Zeichen unten im Bild · name0 Zeichen ueber dem Namen (3D)
class Netz2 extends "res://dev/test_ui2.gd".Netz:
	var stimme: Node
func _netz(an: bool) -> Node:
	var x := Netz2.new(); x.stimme = load("res://scripts/net/stimme.gd").new(); x.stimme.net = x; root.add_child(x); x.add_child(x.stimme); x.stimme.set_process(false); x.add_to_group("net"); x.n = 4
	if an: x._auf(false); x.players[1].ich = false; x.players[3].ich = true; x.ich = 3
	return x
func _leer(x: Node) -> void: x.stimme._l.clear(); x.stimme._auf = false; x.free()
func b_sprech(n: String) -> void:
	var i := int(n.right(1)); await _los(); var x := _netz(i >= 2); var s: Dictionary = b.g.settings; s.stimme_an = i > 0; s.stimme_art = "offen" if i == 2 else "druecken"; if i == 3: x.stimme.fehler = x.stimme.F_AUF
	x.stimme._auf = i > 0 and i < 3; x.stimme.f.pegel = .55
	_grund(true); var e: Control = b.ui.oeffne("einstellungen", {reiter = 7}); await b.warte(.6); if i == 1: x.stimme.f.probe = 1; x.stimme.f.probe_teil = .4; e._reden._test.grab_focus()
	if i == 2: x.stimme._st[x.players[2].name] = true
	await b.warte(.5); await knips(n); await _zu(); _leer(x)
func b_reden(n: String) -> void:
	var i := int(n.right(1)); await _los(); var x := _netz(true); _grund(true)
	if i == 0: x.stimme._st[x.players[2].name] = true; b.ui.im_spiel = true; var s: Control = b.ui.oeffne("lobby", {}); await b.bilder(6); s._reiter.setze(0); s._baue(); await knips(n); await _zu(); _leer(x); return
	b.g.in_menu = false; var z: CanvasLayer = load("res://scripts/net/anzeige.gd").new(); z.net = x; root.add_child(z); await b.bilder(3); z.karte_t = 99.0; z._seit = 20.0; for nr: int in [1, 4]: x.stimme._l[nr] = {ton = null, s = {stumm = false, laeuft = true, zuletzt = 1e12, pegel = .1}}
	x.stimme.f.spricht = true; await b.warte(1.2); await knips(n); z.free(); _leer(x)
func b_name(n: String) -> void:
	await _los(); _grund(false); root.disable_3d = false; b.ui.visible = false; var r := Node3D.new(); root.add_child(r); var we := WorldEnvironment.new(); we.environment = Environment.new(); we.environment.background_mode = Environment.BG_COLOR; we.environment.background_color = Color("#7f97a6"); r.add_child(we)
	var c := Camera3D.new(); r.add_child(c); c.global_position = Vector3(0, 1.7, 0); c.current = true; var i := 0
	for q: Array in [["Max", 0.0, false], ["Mia", .7, false], ["Jo", .7, true]]:
		var m: Node3D = load("res://scripts/net/mitfahrer.gd").new(); r.add_child(m); m.setup(i + 2, q[0], [Color.SKY_BLUE, Color.ORANGE, Color.LIGHT_GREEN][i], {}); m.set_process(false); m.set_physics_process(false); m.visible = true; if q[2]: m._panne = true; m._beschrifte()
		m._schild.visible = true; m._schild.global_position = Vector3(-3.0 + i * 3.0, 2.0, -9.0); m.redet = q[1]; for k in 20: m._ton_bild(.05)
		i += 1
	await b.bilder(8); await RenderingServer.frame_post_draw; root.get_texture().get_image().save_png(out + n + ".png"); r.free(); b.ui.visible = true
