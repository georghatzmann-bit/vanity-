extends "res://dev/test_mcd_besuch.gd"
## SELBST ESSEN: F = genau ein Bissen, F im Kauen gedrueckt zaehlt einmal nach, F gehalten isst weiter, rechts/links waehlt, alles leer -> Tablett wegbringen, abgeben, abgeraeumt.
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --fixed-fps 60 --path . --script res://dev/test_mcd_essen.gd -- [--teil=essen,tuete] [--laut]
func _run() -> void:
	if not "--teil" in " ".join(OS.get_cmdline_user_args()): OS.set_environment("ZT_TEIL", "essen,tuete")
	await super()
func gegessen() -> int:
	var n := 0; for x: int in m.netz.meine().get("stufen", []): n += x
	return n
func hoehe(tab: Node3D, i: int) -> float: return (tab.dinge()[i].knoten as Node3D).get_parent().position.y
func t_essen(_pl: Array[int]) -> void:
	await bereit(true); var tab := await _bis_essen(); if tab == null: return
	var kam: float = 0.0
	if rig: kam = rig.cam.global_position.distance_to(f.kopf())
	await takte(20); ok("Hinweis nennt das Ding", text().begins_with("Abbeißen: "), text()); await takte(600); ok("ohne Taste isst er 10 s lang nichts", gegessen() == 0, str(m.netz.meine().stufen))
	await taste("interagieren"); ok("ein Bissen", await bis(400, func() -> bool: return gegessen() == 1)); await takte(600); ok("und bei einem bleibt es", gegessen() == 1, str(m.netz.meine().stufen))
	await taste("interagieren"); await takte(40); await taste("interagieren"); await taste("interagieren"); ok("im Kauen gedrueckt: genau einer dazu", await bis(900, func() -> bool: return gegessen() == 3)); await takte(700); ok("nicht mehr als das", gegessen() == 3, str(m.netz.meine().stufen))
	if rig: ok("Kamera ist naeher", rig._zf._ess >= 0.0 and rig._zf._ess <= 1.0, "%.2f m vor dem Bissen, jetzt %.2f m, Anteil %.2f" % [kam, rig.cam.global_position.distance_to(f.kopf()), rig._zf._ess])
	var vor := text(); var u := range(tab.dinge().size()).map(func(i: int) -> float: return hoehe(tab, i)); await pfeil("rechts"); await takte(12); ok("rechts waehlt das naechste", text() != vor and text() != "", "%s -> %s" % [vor, text()])
	ok("es hebt sich", range(u.size()).any(func(i: int) -> bool: return hoehe(tab, i) > u[i] + .010)); ok("Waehlen isst nichts", gegessen() == 3); await takte(130); ok("und senkt sich wieder", range(u.size()).all(func(i: int) -> bool: return absf(hoehe(tab, i) - u[i]) < .0006)); ok("Getraenk heisst Trinken", _alle_worte(tab).any(func(t: String) -> bool: return t.begins_with("Trinken: ")), str(_alle_worte(tab)))
	Input.action_press("interagieren"); f._unhandled_input(_ev("interagieren", true)); var t := Engine.get_physics_frames(); ok("F halten isst alles auf", await bis(12000, func() -> bool: return tab.leer()), "%.0f s, %s" % [(Engine.get_physics_frames() - t) / 60.0, m.netz.meine().stufen]); await takte(20); ok("gehalten steht er nicht auf", f.sitz.sitzt()); Input.action_release("interagieren"); f._unhandled_input(_ev("interagieren", false))
	await bis(700, func() -> bool: return text() == "Tablett wegbringen"); ok("leer: wegbringen", text() == "Tablett wegbringen", text()); await bis(700, func() -> bool: return not f.sitz.isst()); await taste("interagieren"); ok("steht mit Tablett", await bis(1200, func() -> bool: return f.zustand == f.Z.LAUFEN) and f.sitz.traegt_was() == tab, "Stand %d" % st())
	await takte(30); var r: Dictionary = m.orte.rueckgabe[0]; await stelle_weg(m.v2(r.steh) + Vector2(.3, .3), m.v2(r.ort)); await takte(15); ok("Hinweis Abgeben", text() == "Tablett abgeben", text()); await taste("interagieren"); ok("abgegeben", await bis(1000, func() -> bool: return st() == 0))
	ok("nichts liegt mehr drauf", tab.get_children().all(func(k: Node) -> bool: return not k is Node3D or k == tab._platte or not (k as Node3D).visible))
func _ev(n: String, an: bool) -> InputEventAction: var e := InputEventAction.new(); e.action = n; e.pressed = an; return e
func pfeil(n: String) -> void: be._unhandled_input(_ev(n, true)); await physics_frame
func _alle_worte(tab: Node3D) -> Array: return tab.dinge().map(func(d: Dictionary) -> String: return be._wort(tab, int(d.i)))
func _bis_essen() -> Node3D:
	var s: Dictionary = await saeule(0); await stelle_hin(m.v2(s.steh), m.v2(s.ort)); await takte(15); ok("Bestellen", text() == "Bestellen", text()); await taste("interagieren"); await bestelle(); ok("bezahlt", st() == 2)
	var p: Dictionary = m.orte.plaetze[19]; for q: Dictionary in m.orte.plaetze: if q.art == "stuhl" and int(q.tisch) in [9, 10, 11, 12] and m.netz.platz_von(int(q.nr)) == 0: p = q; break
	await geh_weg(p); await takte(15); await taste("interagieren"); ok("sitzt", await bis(700, func() -> bool: return f.sitz.sitzt())); ok("Essen kommt", await bis(2600, func() -> bool: return st() == 4)); await takte(40); var tab: Node3D = m.tablett_von(1); ok("Tablett vor mir", tab != null and f.sitz.mahl == tab); return tab
func t_tuete(_pl: Array[int]) -> void: pass
