extends SceneTree
## NETZPROBE: Finden sich zwei Rechner im echten Internet? Ohne Bild, ohne Stadt, mit dem echten Netzteil des Spiels (scripts/net) und den echten Diensten. Laeuft auch, wenn assets/, baked/ und .godot/ fehlen.
##   Rechner 1:  godot --headless --path game --script res://dev/netz_probe.gd -- --rolle=wirt --code=ABC234 --sekunden=120
##   Rechner 2:  godot --headless --path game --script res://dev/netz_probe.gd -- --rolle=gast --code=ABC234
## wirt: Runde mit festem Code, bleibt --sekunden (60) offen, mit --bis_gast=1 hoert er 3 s nach dem letzten Gast auf. gast: sucht bis zu --warten (60) Sekunden nach der Runde, tauscht dann --sekunden (20) Fahrdaten aus.
## Beide: --ohne=ntfy|peerjs (ein Dienst aus) · --ohne_lan=1 (nicht ueber die Liste im eigenen Netz) · --laut (Ablauf mitschreiben)
## Ausgabe: genau eine Zeile JSON, keine Adressen. Rueckgabewert 0 = drin und Fahrdaten kamen an, 1 = nicht. Code: 6 Zeichen aus 2-9 und A-Z ohne I und O
class Puppe extends Node3D:
	var st: RefCounted = (load("res://scripts/bike/bike_state.gd") as GDScript).new(); var remote := false
	func teleport(_p: Vector3, _y: float) -> void: pass
	func set_input_enabled(_b: bool) -> void: pass
var args := {}; var g: Node; var n: Node; var p: Puppe; var s := 0.0; var meld := []; var sah := {}; var anf := 0
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for a in OS.get_cmdline_user_args(): var kv := a.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	anf = Time.get_ticks_msec(); Engine.max_fps = 60; var V: GDScript = load("res://scripts/net/vermittler.gd"); var C: GDScript = load("res://scripts/net/code.gd"); var wirt: bool = args.get("rolle", "gast") == "wirt"
	var z: Dictionary = C.lies(str(args.get("code", ""))); if not z.ok or z.treff == "": _aus({fehler = "Der Code braucht 6 Zeichen aus 2-9 und A-Z ohne I und O."}, 1); return
	V.dienste(); if args.has("ohne"): V._liste.treff = V._liste.treff.filter(func(q: Dictionary) -> bool: return q.art != args.ohne)
	g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.settings.name = "Wirt" if wirt else "Gast"; g.in_menu = false
	root.get_node("Events").net_status.connect(func(t: String, _o: bool) -> void: meld.append(t); _sag(t))
	p = Puppe.new(); root.add_child(p); g.player = p; p.st.engine_on = true; p.st.rpm = 5000.0; physics_frame.connect(_fahre)
	n = load("res://scripts/net/net.gd").new(); n.lan_an = not args.has("ohne_lan")
	root.add_child(n); n.schritt.connect(func(t: String, a: float) -> void: _sag("%3d %% %s" % [roundi(a * 100.0), t]))
	if wirt: await _wirt(z.treff)
	else: await _gast(z.treff)
func _sag(t: String) -> void: if args.has("laut"): printerr("%6.2f s  %s" % [(Time.get_ticks_msec() - anf) * .001, t])
## Kreisfahrt auf dem Feld, damit sich immer etwas bewegt. Gast und Wirt fahren dicht beieinander, dann gehen 30 Pakete je Sekunde hinaus
func _fahre() -> void:
	s += 1.0 / Engine.physics_ticks_per_second; var r := 40.0 if args.get("rolle") == "wirt" else 44.0; var w := s * 10.0 / r; var v := Vector3(-sin(w), 0, cos(w))
	p.global_transform = Transform3D(Basis(Vector3.UP, atan2(-v.x, -v.z)), Vector3(300.0 + cos(w) * r, 100.0, 1000.0 + sin(w) * r)); p.st.velocity = v * 10.0; p.st.speed = 10.0; p.st.angular = Vector3(0, -10.0 / r, 0)
## Welche Fahrpakete kamen an? Gezaehlt am Stempel des Absenders. Er schickt alle zwei Physikschritte eines (33 ms), jede groessere Luecke ist ein verlorenes
func _zaehle() -> void:
	for i: int in n.players:
		var k: Variant = n.players[i].knoten; if not is_instance_valid(k): continue
		var e: Dictionary = sah.get_or_add(i, {n = 0, weg = 0, z = -1.0}); var ping := int(n.players[i].ping); if ping > 0: e.ping = ping
		for x: Variant in k.w.l:
			if x.z <= e.z or x.z != float(x.d.zeit): continue
			if e.z >= 0.0 and x.z - e.z < 2000.0: e.weg += maxi(0, roundi((x.z - e.z) / 33.33) - 1)
			e.z = x.z; e.n += 1
func _paketverlust(e: Dictionary) -> float: return snappedf(100.0 * e.weg / maxf(1.0, e.weg + e.n), .1)
func _dienste() -> int: return int(n.weg.treff.stand().offen) if n.weg.treff else 0
func _netz() -> Dictionary: var m: Dictionary = n.weg.mess; return {router = str(m.router) if str(m.router) != "" else ("?" if int(m.da) > 0 else "keine Antwort"), messungen = int(m.da), ipv6 = (m.v6 as Array).size() > 0}
## Nach welchem Muster vergibt ein strenger Router seine Nummern? (stun.gd zaehler) Nur das Muster, keine Nummern
func _muster(e: Dictionary) -> void:
	if e.router != "streng": return
	var m: Array = await (load("res://scripts/net/stun.gd") as GDScript).zaehler(1.0); e.muster = "nicht vorherzusagen" if m.is_empty() else ("zaehlt, Schritt %d" % m[2] if m[2] != 0 else "Bereich von %d" % (m[1] - m[0]))
func _wirt(code: String) -> void:
	var ok: bool = await n.host(24555, code); var e := {rolle = "wirt", offen = ok, drin = false}; if not ok: e.fehler = meld[-1] if meld.size() else ""; _aus(e, 1); return
	var ende := Time.get_ticks_msec() + int(float(args.get("sekunden", "60")) * 1000.0); var auf := -1.0; var dienste := 0; var meist := 0; var leer := 0
	while Time.get_ticks_msec() < ende:
		await process_frame; dienste = maxi(dienste, _dienste()); if auf < 0.0 and n.internet != "": auf = (Time.get_ticks_msec() - anf) * .001
		_zaehle(); meist = maxi(meist, n.players.size() - 1); if meist > 0 and n.players.size() == 1 and args.has("bis_gast"): leer += 1; if leer > 180: break
	e.merge(_netz()); e.drin = meist > 0; e.gaeste = meist; e.dienste = dienste; e.internet = n.internet; e.bereit_s = snappedf(auf, .01)
	e.fahrt = sah.values().map(func(x: Dictionary) -> Dictionary: return {pakete = x.n, verlust = _paketverlust(x), ping = x.get("ping", 0)}); e.ablauf = _ablauf(); _aus(e, 0 if e.drin and sah.values().any(func(x: Dictionary) -> bool: return x.n > 20) else 1)
func _ablauf() -> Array: return n.weg.protokoll.map(func(x: Array) -> String: return "%d ms %s" % x)
func _gast(code: String) -> void:
	var bis := Time.get_ticks_msec() + int(float(args.get("warten", "60")) * 1000.0); var e := {rolle = "gast", drin = false, versuche = 0}; var los := 0; var saetze := []
	while true:
		los = Time.get_ticks_msec(); e.versuche += 1; e.drin = await n.join(code); if e.drin or Time.get_ticks_msec() > bis: break
		if meld.size(): saetze.append("%s (%.1f s)" % [meld[-1], (Time.get_ticks_msec() - los) * .001]); e.rat = n.rat()
		await create_timer(2.0).timeout
	e.sekunden = snappedf((Time.get_ticks_msec() - los) * .001, .01); e.merge(_netz()); e.weg = n.weg.art; e.weg_text = n.weg_text(); e.ablauf = _ablauf(); if saetze.size(): e.vorher = saetze.slice(-3)
	if not e.drin: _aus(e, 1); return
	var ende := Time.get_ticks_msec() + int(float(args.get("sekunden", "20")) * 1000.0); var pings := []; var t := 0
	while Time.get_ticks_msec() < ende and n.online:
		await process_frame; _zaehle(); if Time.get_ticks_msec() - t > 500: t = Time.get_ticks_msec(); if n.ping() > 0: pings.append(n.ping())
	pings.sort(); e.gehalten = n.online; e.ping = pings[pings.size() / 2] if pings.size() else 0; var w: Dictionary = sah.get(n.wirt, {n = 0, weg = 0}); e.pakete = w.n; e.verlust = _paketverlust(w); _aus(e, 0 if e.gehalten and int(e.pakete) > 100 else 1)
func _aus(e: Dictionary, wert: int) -> void:
	if e.has("router"): await _muster(e)
	if n: n.leave(); await create_timer(.6).timeout; n.free()
	print(JSON.stringify(e)); quit(wert)
