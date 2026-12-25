extends SceneTree
## PRUEFSTAND fuer den Weg zueinander (net/weg.gd). Laeuft ohne Grafik, nimmt Befehle aus einer Datei und schreibt das Ergebnis daneben. Gestartet von dev/netz_labor.py in nachgebauten Heimnetzen.
##   godot --headless --path . --script res://dev/test_weg.gd -- --name=A --ordner=/pfad
##   Befehle (JSON, Feld b): auf {code} | mit {code, warm} | weg | stand | da {code} | mess | aus
class Puppe extends Node3D:
	var st: RefCounted = (load("res://scripts/bike/bike_state.gd") as GDScript).new(); var remote := false
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y
	func set_input_enabled(_b: bool) -> void: pass
var args := {}; var g: Node; var n: Node; var ev: Node; var meld := []; var schritte := []; var nr := 0
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	g = root.get_node("Game"); ev = root.get_node("Events"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.name = args.name; g.in_menu = false; Engine.max_fps = int(args.get("fps", "60"))
	ev.net_status.connect(func(t: String, o: bool) -> void: meld.append([t, o]))
	var p := Puppe.new(); root.add_child(p); g.player = p; p.st.engine_on = true; n = load("res://scripts/net/net.gd").new(); n.upnp_an = args.has("freigabe"); n.lan_an = not args.has("ohne_lan"); root.add_child(n); n.schritt.connect(func(t: String, a: float) -> void: schritte.append([t, snappedf(a, .01)]))
	var pfad: String = args.ordner + "/" + args.name; antworte({bereit = true}, pfad)
	while true:
		await process_frame; if not FileAccess.file_exists(pfad + ".befehl"): continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(pfad + ".befehl")); DirAccess.remove_absolute(pfad + ".befehl"); if not d is Dictionary: continue
		meld.clear(); schritte.clear(); var anf := Time.get_ticks_msec(); var e := {}
		match d.b:
			"auf": e.ok = await n.host(int(d.get("port", 24555)), str(d.get("code", ""))); e.code = n.my_code()
			"warm": n.vorwaermen(d.code); await create_timer(1.5).timeout
			"mit": e.ok = await n.join(d.code); e.ms = Time.get_ticks_msec() - anf; e.art = n.weg.art; e.proto = n.weg.protokoll.duplicate(); e.ziele = n.weg._ziele; e.eigen = n.weg.kandidaten(1, n.weg.mess); if e.ok: await create_timer(.8).timeout; e.leute = n.players.size(); e.ping = n.ping()
			"weg": n.leave()
			"verbraucht": n.weg.Vermittler._heute = {tag = int(Time.get_unix_time_from_system() / 86400.0), n = n.weg.Vermittler.AM_TAG}          # als waeren heute schon alle Nachrichten hinausgegangen
			"da": e.da = await n.runde_da(d.code)
			"stand": e.leute = n.players.values().map(func(x: Dictionary) -> String: return x.name); e.online = n.online; e.gastgeber = n.gastgeber; e.wirt = n.wirt; e.da = n.players.values().filter(func(x: Dictionary) -> bool: return not x.fehlt).size(); e.internet = n.internet; e.grund = n.grund; e.ping = n.ping(); e.router = n.weg.mess.router; e.klopfe = n.weg._klopfe.size(); e.bruecken = n.weg._bruecken.size(); e.code = n.my_code(); e.mess = n.weg.mess; e.host = n.weg.protokoll.duplicate(); e.status = n.status; e.umzug = n.umzug.protokoll.map(func(q: Array) -> Array: return [Time.get_ticks_msec() - q[0], q[1]]); e.dienste = n.weg.treff.stand() if n.weg.treff else {}; e.ntfy = n.weg.Vermittler._heute.n
			"aus": antworte({}, pfad); break
		e.zeit = Time.get_ticks_msec() - anf; e.meld = meld.duplicate(); e.schritte = schritte.duplicate(); e.rat = n.rat(); antworte(e, pfad)
	n.leave(); n.free(); quit()
func antworte(e: Dictionary, pfad: String) -> void: var f := FileAccess.open(pfad + ".neu", FileAccess.WRITE); f.store_string(JSON.stringify(e)); f.close(); DirAccess.rename_absolute(pfad + ".neu", pfad + ".antwort")
