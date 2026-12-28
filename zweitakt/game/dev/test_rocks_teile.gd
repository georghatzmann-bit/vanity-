extends SceneTree
## ROCKS, KATALOG UND RECHT: Teile vollstaendig, Wirkung stimmt, Recht stimmt, Texte ohne "Moped". godot --headless --path . --script res://dev/test_rocks_teile.gd
var gut := 0; var schlecht := 0
func ja(ok: bool, was: String) -> void:
	if ok: gut += 1
	else: schlecht += 1; print("FEHLT  ", was)
func _initialize() -> void: _lauf.call_deferred()
func _lauf() -> void:
	await process_frame
	var g := root.get_node("Game"); g.fluechtig = true; g.settings = g.default_settings(); g.state = g.new_state()
	var U: GDScript = load("res://scripts/ui/umbau.gd"); var D: GDScript = load("res://scripts/bike/dyno.gd"); var Z: GDScript = load("res://scripts/law/zulassung.gd"); var FZ: GDScript = load("res://scripts/bike/fahrzeug.gd"); var M: GDScript = load("res://scripts/bike/engine.gd")
	var k: Dictionary = g.catalog.bikes.rocks; var teile: Array = g.catalog.parts.filter(func(p: Dictionary) -> bool: return "rocks" in p.fits); var kauf := teile.filter(func(p: Dictionary) -> bool: return float(p.price) > 0.0)
	print("Teile fuer den Rocks: ", teile.size(), ", davon zu kaufen: ", kauf.size()); ja(kauf.size() >= 80, "mindestens 80 Teile")
	ja(int(k.price) == 8000, "8000 Euro"); ja(FZ.auto("rocks") and not FZ.auto("s51"), "auto()"); ja(g.elektrisch("rocks"), "elektrisch")
	for p: Dictionary in teile:
		for f: String in ["id", "slot", "name", "desc", "price", "visual", "level", "needs", "mods"]: ja(p.has(f), str(p.id) + " ohne " + f)
		ja(g.catalog.slots.any(func(s: Dictionary) -> bool: return s.id == p.slot), str(p.id) + " Platz gibt es nicht")
		for w: String in ["Moped", "ss "]: if w == "Moped": ja(not w in str(p.desc) or not str(p.id).begins_with("roc_"), str(p.id) + ": Moped im Text")
		for n: String in p.needs: ja(not g.part(n).is_empty(), str(p.id) + " braucht " + n)
	for s: String in k.stock: ja("rocks" in g.part(str(k.stock[s])).get("fits", []), "Serie " + s)
	var c: Dictionary = g.stock_config("rocks"); var werte := func(t: Array) -> Dictionary:
		var q := c.duplicate(true)
		for id: String in t: q.parts[g.part(id).slot] = id
		var w: Dictionary = D.stats(q); w.p = M.params(q); return w
	var zeile := func(n: String, t: Array) -> Dictionary: var w: Dictionary = werte.call(t); print("%-34s %5.1f PS  %3d km/h  %4d kg  kw %.1f dauer %.1f" % [n, w.ps, roundi(w.vmax), roundi(w.p.masse), w.p.kw, w.p.kw_dauer]); return w
	var a: Dictionary = zeile.call("Serie", []); ja(absf(a.vmax - 45.0) < 2.0, "Serie 45, ist %s" % a.vmax)
	for i: Array in [["Chip 1", ["roc_chip_55"], 55], ["Chip 2", ["roc_chip_65"], 65], ["Chip 3", ["roc_chip_75"], 75]]: var w: Dictionary = zeile.call(i[0], i[1]); ja(absf(w.vmax - i[2]) < 4.0, "%s faehrt %s" % [i[0], w.vmax])
	zeile.call("Chip offen allein", ["roc_chip_offen"]); zeile.call("gewickelt", ["roc_chip_offen", "roc_con_mittel", "roc_mot_wick", "roc_akk_65"]); zeile.call("Sport", ["roc_chip_offen", "roc_con_sport", "roc_mot_sport", "roc_akk_8", "roc_kue_luefter"]); var ex: Dictionary = zeile.call("Renn", ["roc_chip_offen", "roc_con_extrem", "roc_mot_extrem", "roc_akk_11", "roc_kue_wasser"]); ja(ex.ps > 28.0, "Renn-Umbau stark")
	# Ketten: was dazu Pflicht ist, kommt mit
	print("Kette Renn-Motor: ", U.kette(c, ["roc_mot_extrem"], func(_i: String) -> bool: return false))
	# Recht
	g.state.money = 5000; g.state.bikes["rocks"] = c.duplicate(true); print(Z.angebote("rocks", "rathaus").map(func(x: Dictionary) -> Array: return [x.art, x.titel, x.moeglich, x.grund])); var ok: bool = Z.anmelden("rocks", "versicherung", "rathaus"); ja(ok, "kleines Kennzeichen: " + Z.letzter_grund); ja(Z.status("rocks").legal, "Serie legal: " + str(Z.status("rocks").gruende))
	g.state.bikes.rocks.parts.drossel = "roc_chip_65"; var st: Dictionary = Z.status("rocks"); ja(not st.legal, "Chip illegal"); print(st.gruende); print(Z.angebote("rocks", "rathaus").map(func(x: Dictionary) -> Array: return [x.art, x.titel, x.moeglich, x.grund]))
	for gr: Dictionary in U.gruppen("rocks"): print(gr.id, " | ", gr.name, " | ", gr.text, " | ", gr.slots)
	for s: Dictionary in g.catalog.slots: for id: String in U.karten(s.id, "rocks"): ja(U.satz(id) != "", id + " ohne Satz")
	print(gut, " gut, ", schlecht, " schlecht"); quit(1 if schlecht else 0)
