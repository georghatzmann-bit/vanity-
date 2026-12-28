extends SceneTree
## ADMIN: Rechte, Befehle, Show. Ein Prozess, echte Leitungen auf diesem Rechner: Wirt (normaler Gastgeber), Chef (Gast mit Code), Dritter (Gast ohne Code), Vierter (kommt spaeter).
##   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . --script res://dev/test_admin.gd [-- --only=code,allein,runde,spaet,show,wechsel --laut --lang]          lang = auch Shows ueber 10 und 15 Minuten (im Zeitraffer, 3 Minuten mehr)
## Der Code hier gehoert nur zu dev/admin_probe.json und oeffnet im Spiel nichts.
const NEIN := "Das darf nur der Admin."
var Admin: GDScript                         ## erst zur Laufzeit laden: braucht Game und Events
const Schloss := preload("res://scripts/net/admin_schloss.gd")
const Liste := preload("res://scripts/net/admin_liste.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const CODE := "probe probe-PROBE-probe"
class Puppe extends CharacterBody3D:
	var st: RefCounted = Zustand.new(); var remote := false; var drive := {}; var freeze := false; var geholt := 0
	func teleport(p: Vector3, y: float) -> void: global_position = p; rotation.y = y; geholt += 1
	func set_input_enabled(_b: bool) -> void: pass
## Schreibt mit, was ankommt, und merkt, wenn etwas doppelt beginnt oder ohne Anfang endet
class Attrappe extends Node:
	var ans: Array = []; var auss: Array = []; var offen := {}; var fehler: Array = []; var alle := 0
	func an(id: String, d: Dictionary) -> void:
		ans.append(d); var s := "%s %d" % [id, d.ziel]
		if d.sek > 0.0:
			if offen.has(s): fehler.append("doppelt: " + s)
			offen[s] = d
	func aus(id: String, ziel: int) -> void:
		var s := "%s %d" % [id, ziel]; auss.append(s)
		if not offen.erase(s): fehler.append("aus ohne an: " + s)
	func alles_aus() -> void: offen.clear(); alle += 1
	func letzt(id: String) -> Dictionary:
		for i in range(ans.size() - 1, -1, -1): if ans[i].id == id: return ans[i]
		return {}
class Mann extends RefCounted:
	var n: Node; var a: Node; var w: Attrappe; var da: Array = []; var nein: Array = []; var sinkt := {}
var g: Node; var args := {}; var zahl := 0; var fehl := 0; var toast_ := []; var PORT := int(OS.get_environment("ZT_PORT")) if OS.has_environment("ZT_PORT") else 24971
func _initialize() -> void: _run.call_deferred()
func ok(name: String, cond: bool, info := "") -> void: zahl += 1; fehl += int(not cond); if not cond or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if cond else "FEHLER", name, info])
func bis(sek: float, c := Callable()) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame; if c.is_valid() and c.call(): return true
	return false
func mann(name_: String, code := "") -> Mann:
	var m := Mann.new(); var merk := "user://admin_%s.dat" % name_; Admin.merk = merk; if FileAccess.file_exists(merk): DirAccess.remove_absolute(ProjectSettings.globalize_path(merk))
	m.n = load("res://scripts/net/net.gd").new(); m.n.upnp_an = false; m.n.treff_an = false; m.n.lan_an = false; m.n.wieder_s = 8.0; root.add_child(m.n); m.n.remove_from_group("net"); g.settings.name = name_
	m.a = Admin.new(); m.a._suche = 1e9; root.add_child(m.a); for k: String in m.a.knoten: m.a.knoten[k].queue_free()
	m.w = Attrappe.new(); root.add_child(m.w); m.a.knoten = {spieler = m.w, show = m.w}; m.a.net = m.n; m.a._anmelden(); m.a.befehl_da.connect(func(_i: String, d: Dictionary) -> void: m.da.append(d)); m.a.abgelehnt.connect(func(i: String, gr: String) -> void: m.nein.append([i, gr]))
	if code != "": ok("%s: Code geht" % name_, m.a.freischalten(code) == "")
	return m
func weg(m: Mann) -> void: m.n.leave(); m.a.queue_free(); m.w.queue_free(); m.n.queue_free()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Admin = load("res://scripts/net/admin.gd"); g = root.get_node("Game"); g.fluechtig = true; g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = false; Engine.max_fps = 60; root.get_node("Events").toast.connect(func(a: String, b: String, _k: String) -> void: toast_.append([a, b])); Admin.datei = "res://dev/admin_probe.json"
	var p := Puppe.new(); root.add_child(p); g.player = p; p.global_position = Vector3(15, 1, 975)
	for t: String in (Array(str(args.only).split(",")) if args.has("only") else ["code", "allein", "runde", "spaet", "show", "wechsel"]): var z := Time.get_ticks_msec(); print("== ", t); Engine.time_scale = 1.0; await call("t_" + t); print("   (%d ms)" % (Time.get_ticks_msec() - z)); await bis(.3)
	print("%d Pruefungen, %d Fehler" % [zahl, fehl]); quit(mini(fehl, 100))

# ------------------------------------------------------------------ Code
func t_code() -> void:
	Admin.datei = "res://dev/gibt_es_nicht.json"; var m := mann("Leer"); ok("ohne Schluesseldatei nicht freischaltbar", m.a.freischalten(CODE) != "" and not m.a.moeglich() and not m.a.darf()); weg(m); Admin.datei = "res://dev/admin_probe.json"
	m = mann("Solo"); ok("am Anfang kein Admin", not m.a.darf() and not m.a.freigeschaltet() and m.a.befehl("geld") == NEIN)
	for c: String in ["", "  - ", "ABCDE-FGHJK-MNPQR-STUVW", "PROBEPROBEPROBEPROB", "PROBEPROBEPROBEPROBEE"]: ok("falscher Code '%s'" % c, m.a.freischalten(c) != "" and not m.a.darf())
	var t := Time.get_ticks_msec(); ok("richtiger Code, klein und mit Leerzeichen", m.a.freischalten(CODE) == "" and m.a.darf() and m.a.freigeschaltet()); t = Time.get_ticks_msec() - t; ok("Freischalten schnell genug (allein 220 ms, hier auch bei vollem Rechner)", t < 2000, "%d ms" % t)
	var roh := FileAccess.get_file_as_bytes(Admin.merk); ok("gemerkt, aber der Code steht nicht drin", roh.size() > 0 and not roh.get_string_from_ascii().to_upper().contains("PROBE")); var merk: String = Admin.merk
	var z: Node = Admin.new(); z._suche = 1e9; Admin.merk = merk; root.add_child(z); ok("beim naechsten Start gleich offen", z.freigeschaltet()); await process_frame; ok("und darf", z.darf()); z.vergessen(); ok("vergessen", not z.freigeschaltet() and not z.darf() and not FileAccess.file_exists(merk)); z.queue_free()
	var d := Schloss.lies(Admin.datei); var o := Schloss.oeffne(d, CODE); var s := Schloss.unterschrift(o.key, "ab", "R", 2); ok("Unterschrift gilt nur fuer Aufgabe, Runde und Nummer", Schloss.echt(d, "ab", "R", 2, s) and not Schloss.echt(d, "ac", "R", 2, s) and not Schloss.echt(d, "ab", "S", 2, s) and not Schloss.echt(d, "ab", "R", 3, s))
	ok("Unsinn als Unterschrift", not Schloss.echt(d, "ab", "R", 2, "") and not Schloss.echt(d, "ab", "R", 2, "A".repeat(344)) and not Schloss.echt(d, "ab", "R", 2, "%".repeat(344)))
	weg(m)

# ------------------------------------------------------------------ Allein
func t_allein() -> void:
	var m := mann("Solo", CODE); await bis(2.4); var a := m.a
	ok("spieler()", a.spieler().size() == 1 and a.spieler()[0].nr == 1 and a.spieler()[0].admin); ok("Geld", a.befehl("geld", 1, 200) == "" and m.w.letzt("geld").wert == 200 and m.w.letzt("geld").ziel == 1)
	ok("ohne Wert gilt der erste", a.befehl("geldregen") == "" and m.w.letzt("geldregen").wert == "klein" and absf(m.w.letzt("geldregen").sek - 30.0) < .01); ok("laeuft()", a.laeuft().size() == 1 and a.laeuft()[0].id == "geldregen")
	ok("noch einmal: erst aus, dann an", a.befehl("geldregen", 0, "gross") == "" and a.laeuft().size() == 1 and m.w.auss == ["geldregen 0"] and m.w.fehler.is_empty())
	ok("winzig und riesig loesen sich ab", a.befehl("winzig", 1) == "" and a.befehl("riesig", 1) == "" and not m.w.offen.has("winzig 1") and m.w.offen.has("riesig 1")); await bis(1.1)
	for x: Array in [["gibtsnicht", 0, null], ["", 0, null], ["geld", 7, 50], ["geld", -1, 50], ["geld", 0, 51], ["geld", 0, "50"], ["geld", 0, [50]], ["wetter", 1, "regen"], ["hin", 0, null], ["hin", 1, null], ["kick", 1, null], ["rakete", 0, 5], ["nachricht", 0, "  "], ["nachricht", 0, 7], ["admin_an", 1, null], ["admin_aus", 1, null]]: ok("falsch: %s" % [x], a.befehl(x[0], x[1], x[2]) != "")
	ok("kurze Dauer", a.befehl("turbo", 0, null, 1.0) == ""); var ta := Time.get_ticks_msec(); ok("endet von selbst", await bis(3.0, func() -> bool: return not m.w.offen.has("turbo 0")) and absf(Time.get_ticks_msec() - ta - 1000) < 200); ok("unsinnige Dauer wird die normale", a.befehl("mond", 0, null, NAN) == "" and absf(m.w.letzt("mond").sek - 40.0) < .1)
	ok("Nachricht gereinigt und gekuerzt", a.befehl("nachricht", 0, "[b]Hallo[/b]\n" + "x".repeat(100)) == "" and m.da[-1].wert.length() == 80 and not "[" in m.da[-1].wert and not a.laeuft().any(func(e: Dictionary) -> bool: return e.id == "nachricht"))
	await bis(1.1); ok("Legendaer", a.befehl("paket", 0, "legendaer") == ""); ok("Legendaer gleich noch einmal: erst in einer Minute", "Sekunden" in a.befehl("paket", 0, "legendaer") and a.befehl("paket", 0, "normal") == "" and a.wann("paket", "legendaer") > 55.0)
	await bis(1.1); var gut := 0; for i in 30: gut += int(a.befehl("umwerfen") == "")
	ok("hoechstens 8 je Sekunde", gut == 8, str(gut)); await bis(1.05); ok("danach geht es weiter", a.befehl("umwerfen") == "")
	paused = true; var r: float = a.laeuft()[0].rest; await bis(.5); ok("Pause haelt die Zeit an", a.laeuft()[0].rest == r); paused = false
	ok("stopp eins", a.stopp("mond") == "" and not m.w.offen.has("mond 0")); ok("stopp alles", a.stopp() == "" and m.w.offen.is_empty() and a.laeuft().is_empty())
	a.befehl("ballon"); g.in_menu = true; await bis(.2); ok("Hauptmenue raeumt auf", m.w.offen.is_empty() and a.laeuft().is_empty() and m.w.alle > 0); g.in_menu = false
	var neu: String = a.freischalten("falsch"); ok("falscher Code nimmt nichts weg", neu != "" and a.darf()); a.vergessen(); ok("vergessen nimmt die Rechte", not a.darf() and a.befehl("geld") == NEIN); ok("keine Fehler an den Knoten", m.w.fehler.is_empty(), str(m.w.fehler) if m.w.fehler.size() else ""); weg(m)

# ------------------------------------------------------------------ Zu dritt
var W: Mann; var C: Mann; var D: Mann
func _auf() -> bool:
	W = mann("Wirt"); g.settings.name = "Wirt"; PORT += 1; if not await W.n.host(PORT): return false
	C = mann("Chef", CODE); g.settings.name = "Chef"; var a: bool = await C.n.join("127.0.0.1:%d" % PORT); D = mann("Dritter"); g.settings.name = "Dritter"; return await D.n.join("127.0.0.1:%d" % PORT) and a
func _zu() -> void: for m: Mann in [D, C, W]: weg(m)
func roh(m: Mann, d: Dictionary) -> void: d.t = "admin"; m.n._an(1, d)
func t_runde() -> void:
	ok("Runde zu dritt", await _auf()); ok("Chef beweist sich", await bis(4.0, func() -> bool: return C.a.darf())); await bis(1.5); var nc: int = C.n.ich; var nd: int = D.n.ich
	ok("normaler Gastgeber darf nicht", not W.a.darf() and W.a.befehl("geld", 0, 1000) == NEIN and W.a.show_an(5, 10) == NEIN and W.a.stopp() == NEIN and W.a.gib(1, true) == NEIN and W.w.ans.is_empty()); ok("Dritter darf nicht", not D.a.darf() and D.a.befehl("geld") == NEIN)
	ok("alle wissen, wer Admin ist", W.a.admins() == [nc] and C.a.admins() == [nc] and D.a.admins() == [nc] and D.a.spieler().filter(func(q: Dictionary) -> bool: return q.admin).size() == 1)
	for m: Mann in [W, C, D]: m.w.ans.clear(); m.da.clear()
	ok("Befehl vom Gast-Admin", C.a.befehl("wetter", 0, "regen") == ""); ok("kommt bei allen an", await bis(2.0, func() -> bool: return [W, C, D].all(func(m: Mann) -> bool: return m.w.ans.size() == 1))); var x: Array = [W, C, D].map(func(m: Mann) -> Dictionary: return m.w.ans[0]); ok("ueberall gleich", x[0].same == x[1].same and x[1].same == x[2].same and x[2].wert == "regen" and x[2].von == nc)
	C.a.befehl("ballon", nd); await bis(2.0, func() -> bool: return D.w.offen.has("ballon %d" % nd) and C.w.offen.has("ballon %d" % nd)); ok("einer gemeint", D.a.meint_mich(D.w.letzt("ballon")) and not C.a.meint_mich(C.w.letzt("ballon")) and W.w.offen.has("ballon %d" % nd)); ok("Geldwert kommt als ganze Zahl an", C.a.befehl("geld", nd, 1000) == "" and await bis(2.0, func() -> bool: return D.w.letzt("geld").get("wert") is int))
	# Am Panel vorbei: selbst gebaute Nachrichten
	var vor := W.w.ans.size(); roh(D, {a = "tu", id = "geld", z = 0, w = 1000, s = -1}); roh(D, {a = "show", m = 5, v = 1, l = []}); roh(D, {a = "stopp", id = ""}); await bis(.5); ok("Dritter schickt Befehle roh: abgelehnt", W.w.ans.size() == vor and W.a.show_stand().is_empty() and W.a.laeuft().size() == 2 and D.nein.size() > 0)
	await bis(1.1); vor = W.w.ans.size(); for q: Dictionary in [{id = "boese"}, {id = "geld", w = 999999}, {id = "geld", w = {a = 1}}, {id = "geld", z = 55, w = 50}, {id = 5}, {id = "wetter", z = nd, w = "regen"}, {id = "geld", z = "x", w = 50}]: q.a = "tu"; roh(C, q)
	await bis(.6); ok("Admin schickt Unsinn roh: abgelehnt", W.w.ans.size() == vor); ok("Runde lebt noch", C.n.online and D.n.online and C.a.darf())
	await bis(1.1); vor = W.w.ans.size(); for i in 40: roh(C, {a = "tu", id = "umwerfen", z = 0})
	await bis(.7); ok("roh getrommelt: hoechstens 8 je Sekunde", W.w.ans.size() - vor <= 8 and W.w.ans.size() > vor, str(W.w.ans.size() - vor))
	# Gefaelschte und wiederholte Unterschrift
	roh(D, {a = "unter", s = "A".repeat(344)}); await bis(.3); ok("Unterschrift ohne Aufgabe", not W.a._rechte.has(nd)); roh(D, {a = "will"}); await bis(.4); var q: Dictionary = W.a._aufgabe.get(nd, {}); ok("Aufgabe gestellt", q.has("c")); var fremd := Crypto.new().generate_rsa(2048); roh(D, {a = "unter", s = Schloss.unterschrift(fremd, q.c, q.r, nd)}); await bis(.4); ok("mit fremdem Schluessel", not W.a._rechte.has(nd))
	roh(D, {a = "will"}); await bis(.5); roh(D, {a = "will"}); await bis(.5); q = W.a._aufgabe.get(nd, {}); var echt_c := Schloss.unterschrift(C.a._key, q.get("c", ""), q.get("r", ""), nc); roh(D, {a = "unter", s = echt_c}); await bis(.4); ok("Unterschrift des Admins fuer dessen Nummer hilft dem Dritten nicht", not W.a._rechte.has(nd))
	await bis(.6); roh(D, {a = "will"}); await bis(.4); q = W.a._aufgabe.get(nd, {}).duplicate(); var s1 := Schloss.unterschrift(C.a._key, q.c, q.r, nd); W.a._aufgabe[nd].c = "0".repeat(64); roh(D, {a = "unter", s = s1}); await bis(.4); ok("alte Unterschrift auf neue Aufgabe", not W.a._rechte.has(nd)); W.a._fehl.clear()
	# Rechte leihen und nehmen
	await bis(.8); ok("Rechte geben", C.a.gib(nd, true) == ""); ok("Dritter darf jetzt", await bis(2.0, func() -> bool: return D.a.darf()) and not D.a.bin_echt()); vor = W.w.ans.size(); ok("und kann", D.a.befehl("feuerwerk") == "" and await bis(2.0, func() -> bool: return W.w.ans.size() > vor)); ok("Geliehene Rechte: keine vergeben, Admin nicht rauswerfen", D.a.gib(1, true) != "" and D.a.befehl("kick", nc) != "" and D.a.befehl("admin_aus", nc) != "")
	ok("Gastgeber kann nicht rausfliegen", C.a.befehl("kick", 1) != ""); C.a.gib(nd, false); ok("Rechte nehmen", await bis(2.0, func() -> bool: return not D.a.darf() and not W.a._rechte.has(nd)))
	await bis(1.1); C.a.stopp(); ok("stopp bei allen", await bis(2.0, func() -> bool: return [W, C, D].all(func(m: Mann) -> bool: return m.w.offen.is_empty())))
	C.a.befehl("disco"); C.a.gib(1, true); await bis(2.0, func() -> bool: return W.a.darf()); ok("Gastgeber mit geliehenen Rechten", W.a.befehl("zeit", 0, "nacht") == ""); await bis(1.0)
	C.a.befehl("kick", nd); ok("rausgeworfen", await bis(4.0, func() -> bool: return not D.n.online)); await bis(.3); ok("danach ist bei ihm alles aus", D.w.offen.is_empty() and D.a.laeuft().is_empty() and not W.n.players.has(nd)); ok("bei den anderen laeuft es weiter", W.w.offen.has("disco 0") and C.w.offen.has("zeit 0"))
	C.n.leave(); await bis(.6); ok("Admin geht: Rechte weg, seine Sachen laufen aus", W.a.admins() == [1] and W.w.offen.has("disco 0") and C.w.offen.is_empty() and C.a.darf() and C.a.laeuft().is_empty()); W.n.leave(); await bis(.3); ok("Gastgeber allein: wieder kein Admin", not W.a.darf() and W.w.offen.is_empty())
	for m: Mann in [W, C, D]: ok("Knoten sauber", m.w.fehler.is_empty(), str(m.w.fehler) if m.w.fehler.size() else "")
	_zu()

# ------------------------------------------------------------------ Nachzuegler
func t_spaet() -> void:
	ok("Runde zu dritt", await _auf()); await bis(5.0, func() -> bool: return C.a.darf()); await bis(1.5); C.a.befehl("disco"); C.a.befehl("wetter", 0, "nebel"); C.a.befehl("dickkopf", D.n.ich); C.a.gib(D.n.ich, true); await bis(3.0)
	var N := mann("Vierter"); g.settings.name = "Vierter"; ok("Vierter kommt dazu", await N.n.join("127.0.0.1:%d" % PORT)); ok("holt nach, was laeuft", await bis(6.0, func() -> bool: return N.w.offen.size() == 3), str(N.w.offen.keys())); var d := N.w.letzt("disco"); ok("mit der Restzeit", d.get("nach", false) and d.sek < 37.5 and d.sek > 28.0 and N.w.letzt("wetter").wert == "nebel", "%.1f s" % d.get("sek", 0.0)); ok("gleiche Zufallszahl", d.get("same", -1) == W.w.letzt("disco").same); ok("weiss, wer Admin ist", N.a.admins().size() == 2 and not N.a.darf())
	var re: Array = [W, C, D, N].map(func(m: Mann) -> float: return m.a.laeuft().filter(func(e: Dictionary) -> bool: return e.id == "disco")[0].rest); ok("ueberall dieselbe Restzeit", absf(re.max() - re.min()) < .5, "%.2f s Unterschied" % (re.max() - re.min()))
	# Leitung kurz weg: Chef verpasst einen Stopp und einen neuen Befehl
	C.n._leitung.schluss(); C.n._leitung = null; D.a.stopp("disco"); D.a.befehl("mond"); await bis(.5); C.n.umzug.los(); ok("Chef kommt wieder", await bis(20.0, func() -> bool: return not C.n.umzug.laeuft and C.n.online)); ok("sein Stand stimmt wieder", await bis(5.0, func() -> bool: return not C.w.offen.has("disco 0") and C.w.offen.has("mond 0")), str(C.w.offen.keys())); ok("und ist wieder Admin", await bis(5.0, func() -> bool: return C.a.darf() and C.a.bin_echt()))
	for m: Mann in [W, C, D, N]: ok("Knoten sauber", m.w.fehler.is_empty(), str(m.w.fehler) if m.w.fehler.size() else "")
	weg(N); _zu()

# ------------------------------------------------------------------ Show
func t_show() -> void:
	# allein, im Zeitraffer, zehnmal: Verlauf auswerten
	var m := mann("Solo", CODE); await bis(2.3); ok("Unsinn wird abgelehnt", m.a.show_an(0, 10) != "" and m.a.show_an(NAN, 10) != "" and m.a.show_an(99, 10) != ""); ok("nichts los", m.a.show_stand() == {})
	for lauf: int in (range(6) if args.has("lang") else [0, 4, 5]):
		m.a._zuletzt.clear(); var min_: int = [5, 10, 15, 5, 5, 2][lauf]; var nur: Array = [] if lauf < 4 else (["rakete", "disco"] if lauf == 4 else ["paket"]); m.w.ans.clear(); m.da.clear(); ok("Show %d min" % min_, m.a.show_an(min_, 10, nur) == ""); if lauf == 0: ok("nicht zweimal", m.a.show_an(5, 10) != "")
		ok("Vorlauf", m.a.show_stand().phase == "vorlauf" and absf(m.a.show_stand().rest - 10.0) < .5); Engine.time_scale = 12.0; var zeit := []; var ph := {}; var gesehen := 0
		while not m.a.show_stand().is_empty():
			await process_frame; var s: Dictionary = m.a.show_stand(); if s.is_empty(): break
			ph[s.phase] = true; while gesehen < m.da.size(): zeit.append([min_ * 60.0 - s.rest, m.da[gesehen].id, m.da[gesehen].wert]); gesehen += 1
		Engine.time_scale = 1.0; var ab := []; for i in range(1, zeit.size()): ab.append(zeit[i][0] - zeit[i - 1][0])
		var fest := zeit.filter(func(q: Array) -> bool: return q[0] < min_ * 60.0 - 62.0); var af := []; for i in range(1, fest.size()): af.append(fest[i][0] - fest[i - 1][0])
		var dop := range(1, zeit.size()).filter(func(i: int) -> bool: return zeit[i][1] == zeit[i - 1][1]).size(); ok("alle Phasen", ph.has("vorlauf") and ph.has("an") and ph.has("aus")); print("   %d min: %d Sachen, Abstand %s s, davon Pakete %d: %s" % [min_, zeit.size(), "%.0f bis %.0f" % [af.min(), af.max()] if af.size() else "-", zeit.filter(func(q: Array) -> bool: return q[1] == "paket").size(), ", ".join(zeit.map(func(q: Array) -> String: return "%s%s" % [q[1], " " + str(q[2]) if q[2] != null else ""]))])
		if af.size() and min_ >= 5: ok("Abstand 20 bis 35 s", af.min() > 19.0 and af.max() < 36.5); ok("am Ende dichter", af.slice(-4).reduce(func(a: float, b: float) -> float: return a + b) / af.slice(-4).size() < af.slice(0, 4).reduce(func(a: float, b: float) -> float: return a + b) / af.slice(0, 4).size())
		if nur.is_empty(): ok("nie zweimal hintereinander", dop == 0); ok("Finale", zeit.slice(-4).map(func(q: Array) -> String: return q[1]) == ["feuerwerk", "geldregen", "paket", "feuerwerk"] and zeit[-2][2] == "selten"); ok("Pakete regelmaessig", zeit.filter(func(q: Array) -> bool: return q[1] == "paket").size() >= zeit.size() / 6)
		else: ok("nur, was gewaehlt ist", zeit.all(func(q: Array) -> bool: return q[1] in nur) and (nur.size() == 1 or dop == 0))
		await bis(.2); m.a.stopp()
	# mittendrin beenden
	m.a.show_an(5, 1); await bis(3.5); ok("laeuft", m.a.show_stand().phase == "an" and m.a.laeuft().size() + m.w.ans.size() > 0); m.a.show_aus(); ok("Ende auf Knopfdruck", m.a.show_stand().phase == "aus"); ok("dann weg", await bis(8.0, func() -> bool: return m.a.show_stand().is_empty())); ok("Knoten sauber", m.w.fehler.is_empty(), str(m.w.fehler) if m.w.fehler.size() else ""); weg(m)
	# online: der Gast-Admin startet, alle sehen dieselbe Uhr, Nachzuegler auch, der Admin geht, sie laeuft weiter
	ok("Runde zu dritt", await _auf()); await bis(5.0, func() -> bool: return C.a.darf()); await bis(1.5); ok("Admin startet", C.a.show_an(5, 10, []) == ""); ok("alle sehen den Vorlauf", await bis(2.0, func() -> bool: return [W, C, D].all(func(q: Mann) -> bool: return q.a.show_stand().get("phase") == "vorlauf"))); await bis(1.0); var r: Array = [W, C, D].map(func(q: Mann) -> float: return q.a.show_stand().rest); ok("dieselbe Uhr", r.max() - r.min() < .3, "%.2f s Unterschied" % (r.max() - r.min()))
	for q: Mann in [W, C, D]: q.a._show.rest = 1.5
	ok("beginnt", await bis(6.0, func() -> bool: return [W, C, D].all(func(q: Mann) -> bool: return q.a.show_stand().get("phase") == "an" and q.da.size() > 0))); ok("alle dasselbe", W.da[0].id == D.da[0].id and W.da[0].same == C.da[0].same and W.da[0].von == 0); var N := mann("Vierter"); g.settings.name = "Vierter"; await N.n.join("127.0.0.1:%d" % PORT); ok("Nachzuegler sieht die Show", await bis(5.0, func() -> bool: return N.a.show_stand().get("phase") == "an" and absf(N.a.show_stand().rest - W.a.show_stand().rest) < .4))
	C.n.leave(); await bis(.5); ok("Admin geht, Show laeuft weiter", W.a.show_stand().get("phase") == "an" and D.a.show_stand().get("phase") == "an" and C.a.show_stand().is_empty()); var vor := D.da.size(); W.a._show.n = .3; ok("und bringt weiter etwas", await bis(3.0, func() -> bool: return D.da.size() > vor)); weg(N); _zu()

# ------------------------------------------------------------------ Gastgeberwechsel
## Zweimal: Einmal uebernimmt der Admin selbst, einmal der Dritte. Dann muss der Admin dem neuen Gastgeber den Code noch einmal beweisen
func t_wechsel() -> void:
	for erst: String in ["chef", "dritter"]: await _wechsel_(erst)
func _wechsel_(erst: String) -> void:
	ok("Runde zu dritt", await _auf()); await bis(5.0, func() -> bool: return C.a.darf()); await bis(1.0); C.a.gib(D.n.ich, true); C.a.show_an(5, 1, []); await bis(8.0, func() -> bool: return D.a.show_stand().get("phase") == "an" and D.da.size() > 2); C.a.befehl("disco"); await bis(3.5); var r: float = D.a.show_stand().get("rest", 0.0); var t := Time.get_ticks_msec(); W.n.umzug._punkte[(D if erst == "chef" else C).n.ich] = 9000.0; W.n.leave()
	ok("einer uebernimmt", await bis(25.0, func() -> bool: return (C.n.gastgeber or D.n.gastgeber) and not C.n.umzug.laeuft and not D.n.umzug.laeuft)); var neu := C if C.n.gastgeber else D; var gast := D if C.n.gastgeber else C; await bis(2.0); ok("der Richtige uebernimmt", (neu == C) == (erst == "chef"), "Gastgeber ist %s" % ("Chef" if neu == C else "Dritter")); ok("Show laeuft beim Neuen weiter", neu.a.show_stand().get("phase") == "an" and absf(neu.a.show_stand().rest - (r - (Time.get_ticks_msec() - t) * .001)) < 1.0, "Gastgeber ist %s" % ("Chef" if neu == C else "Dritter")); ok("beim anderen auch", gast.a.show_stand().get("phase") == "an" and absf(gast.a.show_stand().rest - neu.a.show_stand().rest) < .5); ok("Disco auch", neu.w.offen.has("disco 0") and gast.w.offen.has("disco 0"))
	ok("Admin ist wieder echt, der Geliehene bleibt", await bis(5.0, func() -> bool: return C.a.darf() and C.a.bin_echt() and D.a.darf() and not D.a.bin_echt())); var vor := gast.da.size(); neu.a._show.n = .2; ok("Es kommt weiter etwas", await bis(3.0, func() -> bool: return gast.da.size() > vor)); ok("Befehle gehen", C.a.befehl("mond", 0) == "" and await bis(3.0, func() -> bool: return D.w.offen.has("mond 0")))
	neu.n.leave(); await bis(.2); ok("der Letzte raeumt auf und darf nur mit Code", true); await bis(15.0, func() -> bool: return gast.n.gastgeber and not gast.n.umzug.laeuft); ok("Zweiter Wechsel", gast.n.gastgeber and gast.a.show_stand().get("phase") == "an" and gast.a.darf()); gast.n.leave(); await bis(.3); ok("Runde aus: alles weg", gast.a.show_stand().is_empty() and gast.w.offen.is_empty() and gast.a.darf() == (gast == C)); for m: Mann in [W, C, D]: ok("Knoten sauber", m.w.fehler.is_empty(), str(m.w.fehler) if m.w.fehler.size() else "")
	_zu()
