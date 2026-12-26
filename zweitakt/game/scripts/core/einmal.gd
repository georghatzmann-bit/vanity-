extends Node
## NUR EINMAL: Wer das Spiel ein zweites Mal startet, bekommt das erste Fenster nach vorn und keine zweite Stadt im Speicher.
## Das erste Spiel lauscht auf einem festen Anschluss, nur auf dem eigenen Rechner (127.0.0.1, die Firewall fragt da nicht). Ein zweites findet ihn besetzt, fragt nach und geht wieder zu.
## Antwortet niemand (fremdes Programm auf dem Anschluss, oder das alte Spiel geht gerade zu), startet das zweite ganz normal.
const PORT := 47621
const GRUSS := "ZWEITAKT HEIMSHEIM"
const GEDULD := 4000                       ## ms: Das erste laedt vielleicht gerade
static var _s: TCPServer
var main: Node
var _gast: Array = []                      ## [Leitung, seit]

## false = es laeuft schon eins, und es ist jetzt vorn. Vor allem anderen aufrufen: sonst haelt das zweite den Merker des ersten fuer einen Absturz
static func erster(port := PORT, geduld := GEDULD) -> bool:
	_s = TCPServer.new(); if _s.listen(port, "127.0.0.1") == OK: return true
	_s = null; var c := StreamPeerTCP.new(); if c.connect_to_host("127.0.0.1", port) != OK: return true
	var bis := Time.get_ticks_msec() + geduld; var gefragt := false; var t := ""
	while Time.get_ticks_msec() < bis:
		c.poll(); if c.get_status() in [StreamPeerTCP.STATUS_ERROR, StreamPeerTCP.STATUS_NONE]: return true
		if c.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			if not gefragt: gefragt = true; c.put_data((GRUSS + " wer\n").to_utf8_buffer())
			if c.get_available_bytes() > 0: t += c.get_utf8_string(c.get_available_bytes())
			if "\n" in t:
				if not t.begins_with(GRUSS): return true
				var nr := int(t.trim_prefix(GRUSS)); if nr > 0 and DisplayServer.get_name() != "headless": DisplayServer.enable_for_stealing_focus(nr)          # Windows laesst ein Fenster nur nach vorn, wenn das gerade gestartete Programm es erlaubt
				c.put_data((GRUSS + " vor\n").to_utf8_buffer()); OS.delay_msec(120); print("Das Spiel laeuft schon. Es kommt nach vorn."); return false
		OS.delay_msec(10); if DisplayServer.get_name() != "headless": DisplayServer.process_events()
	return true
static func zu() -> void: if _s: _s.stop(); _s = null

func _init() -> void: name = "einmal"; process_mode = Node.PROCESS_MODE_ALWAYS; set_process(_s != null)
func _exit_tree() -> void: zu()
func _process(_d: float) -> void:
	if _s and _s.is_connection_available(): _gast.append([_s.take_connection(), Time.get_ticks_msec(), ""])
	for g: Array in _gast.duplicate():
		var c: StreamPeerTCP = g[0]; c.poll()
		if c.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - int(g[1]) > 6000: _gast.erase(g); continue
		if c.get_available_bytes() > 0: g[2] = (str(g[2]) + c.get_utf8_string(mini(c.get_available_bytes(), 200))).right(200)
		if (GRUSS + " wer\n") in str(g[2]): g[2] = ""; c.put_data(("%s %d\n" % [GRUSS, OS.get_process_id()]).to_utf8_buffer())
		elif (GRUSS + " vor\n") in str(g[2]): g[2] = ""; _vor()
func _vor() -> void:
	print("Noch einmal gestartet: dieses Fenster kommt nach vorn"); if DisplayServer.get_name() == "headless": return
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED: (load("res://scripts/core/startklar.gd") as GDScript).fenster(bool(Game.settings.fullscreen))
	DisplayServer.window_move_to_foreground(); DisplayServer.window_request_attention()
