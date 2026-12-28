extends SceneTree
## Pruefstand: McDONALD'S ZUSAMMEN (net/mcd_netz.gd) mit 2 bis 4 echten Prozessen ueber ENet auf diesem Rechner, ohne Raum und ohne Bild.
##   cd game && XDG_DATA_HOME=/tmp/x godot --headless --path . --script res://dev/test_mcd_netz.gd -- [--only=allein,stuhl,bestellen,geld,weg,wirtweg] [--leute=3] [--laut]
## Schlechte Leitung: dev/mcd_drossel.py starten und --tor=24961 mitgeben, dann gehen die Mitspieler ueber die Drossel (Verzug und Verlust).
## Dieser Prozess ist der Gastgeber und fuehrt Regie. Die Mitspieler bekommen ihre Aufgaben ueber befehl_<nr>.json und schreiben zehnmal je Sekunde nach stand_<nr>.json, was sie sehen.
var PORT := int(OS.get_environment("ZT_PORT")) if OS.has_environment("ZT_PORT") else 24951
## Nur so viel Laden, wie das Netz braucht: welcher Platz an welchem Tisch
class Laden extends Node:
	var t := {}; var bedienung: Node = null
	func _init() -> void: var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mcd_plaetze.json")); for p: Dictionary in d.plaetze: t[int(p.nr)] = {nr = int(p.nr), tisch = int(p.tisch)}
	func platz(nr: int) -> Dictionary: return t.get(nr, {})
class Cop extends Node:
	var stufe := 0
	var ausser_sicht := 0.0
class Welt extends Node3D: var sys := {}
var Code: GDScript; var Paket: GDScript; var Karte: GDScript          # erst zur Laufzeit laden, vorher gibt es Game noch nicht
var args := {}; var g: Node; var n: Node; var m: Node; var l: Laden; var ordner := ""; var nr := 0; var checks := 0; var fails := 0; var kinder := {}
var _bn := 0; var _schr := 0.0; var _tut := ""; var _seq := 0; var ant := []; var verl := []; var groesste := 0
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	Code = load("res://scripts/net/code.gd"); Paket = load("res://scripts/net/paket.gd"); Karte = load("res://scripts/shop/mcd_karte.gd")
	for a in OS.get_cmdline_user_args(): var kv := a.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	nr = int(args.get("nr", "0")); ordner = args.get("ordner", OS.get_user_data_dir() + "/mcdtest"); DirAccess.make_dir_recursive_absolute(ordner); Engine.max_fps = 60
	g = root.get_node("Game"); g.settings = g.default_settings(); g.state = g.new_state(); g.state.money = 100; g.in_menu = false; g.fluechtig = true; g.settings.name = ["Wirt", "Anna", "Ben", "Cem"][nr]
	var eco: Node = load("res://scripts/career/economy.gd").new(); root.add_child(eco)
	n = load("res://scripts/net/net.gd").new(); n.upnp_an = false; n.treff_an = false; n.lan_an = false; n.wieder_s = 6.0; root.add_child(n)
	l = Laden.new(); root.add_child(l); m = load("res://scripts/net/mcd_netz.gd").new(); m.mcd = l; root.add_child(m); m.n_nach = 3.0
	m.antwort.connect(func(w: String, ja: bool, d: Dictionary) -> void: ant.append([w, ja, d, Time.get_ticks_msec()])); m.verloren.connect(func(gr: String, ct: int) -> void: verl.append([gr, ct]))
	await warte(1.2)
	if nr > 0: await _gast(); quit(0); return
	for f in DirAccess.get_files_at(ordner): DirAccess.remove_absolute(ordner + "/" + f)
	var was: Array = Array(str(args.only).split(",")) if args.has("only") else ["allein", "stuhl", "bestellen", "geld", "weg", "wirtweg"]
	if "allein" in was: was.erase("allein"); print("\n== allein"); await t_allein()
	if not was.is_empty():
		ok("Fassung der Leitung ist 10 oder neuer", Paket.PROTO >= 10, str(Paket.PROTO)); ok("Runde ist auf", await n.host(PORT)); for k in range(1, clampi(int(args.get("leute", "3")), 2, 4)): kind(k)
		ok("alle dabei", await bis(func() -> bool: return n.players.size() == kinder.size() + 1 and alle().all(func(k: int) -> bool: return stand(k).get("online") == true), 90.0), str(n.players.size())); await warte(1.5)
		for t: String in was: var z := Time.get_ticks_msec(); print("\n== ", t); await call("t_" + t); print("   (%.1f s)" % ((Time.get_ticks_msec() - z) * .001))
		for k in kinder.values(): sag(k, "ende")
		await warte(1.0); n.leave(); await warte(.5); for p: int in kinder: if OS.is_process_running(p): OS.kill(p)
	print("\n%d Prüfungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
func ok(name: String, gut: bool, info := "") -> void:
	checks += 1; if not gut: fails += 1
	if not gut or args.has("laut") or info != "": print("   %s %s  %s" % ["OK    " if gut else "FEHLER", name, info])
	else: print("   OK     ", name)
func warte(sek: float) -> void: await bis(func() -> bool: return false, sek)
func bis(f: Callable, sek: float) -> bool:
	var e := Time.get_ticks_msec() + int(sek * 1000.0)
	while Time.get_ticks_msec() < e:
		await process_frame; _takt()
		if f.call(): return true
	return false
# ------------------------------------------------------------------ was jeder tut und sieht
func _gast() -> void:
	await n.join(Code.mache("127.0.0.1", int(args.get("tor", str(PORT)))))
	var e := Time.get_ticks_msec() + 300000; while Time.get_ticks_msec() < e and _tut != "ende": await process_frame; _takt()
func _takt() -> void:
	_schr -= 1.0 / 60.0; if _schr <= 0.0: _schr = .1; _schreibe("stand_%d" % nr, bericht())
	if m and m.is_inside_tree(): groesste = maxi(groesste, Paket.text(m.als_text()).size())
	if nr > 0 and FileAccess.file_exists(ordner + "/befehl_%d.json" % nr):
		var d := _lies("befehl_%d" % nr); if int(d.get("n", 0)) > _bn: _bn = int(d.n); tu(d)
func tu(d: Dictionary) -> void:
	_tut = str(d.was)
	match _tut:
		"wunsch": m.wunsch(str(d.w), (d.get("d", {}) as Dictionary).duplicate(true))
		"stuhl":          # um die Wette auf denselben Stuhl und wieder hoch, d.mal-mal
			for i in int(d.mal):
				var p := int(d.p); var k := ant.size(); m.wunsch("platz", {p = p}); await bis(func() -> bool: return ant.size() > k and ant.slice(k).any(func(a: Array) -> bool: return a[0] == "platz"), 4.0)
				if ant.back()[1]: await warte(.03 + randf() * .03); m.wunsch("auf")
				await warte(randf() * .02)
			_tut = "fertig"
		"geld": g.state.money = int(d.m); g.state.mcd_ct = int(d.get("ct", 0))
		"leitung": var pe: Variant = n._peer; if pe: pe.close()          # Kabel raus
		"leer": ant.clear(); verl.clear()
		"allein": n.leave()
func bericht() -> Dictionary:
	if m == null: return {}
	return {online = n.online, ich = m.ich(), netz_ich = n.ich, fuehrt = m.fuehrt(), n = n.players.size(), pl = m._pl.duplicate(), sa = m._sa.duplicate(), be = m.bestellungen().map(func(b: Dictionary) -> Dictionary: return {n = b.n, wer = b.wer, st = b.st, rest = snappedf(b.rest, .01), platz = b.platz, tisch = b.tisch, sachen = b.sachen, stufen = b.stufen}), geld = int(g.state.money), ct = Karte.rest(), offen = g.state.get("mcd_offen"), ant = ant.map(func(a: Array) -> Array: return a.slice(0, 3)).slice(-60), verl = verl, post = m._post.size(), tut = _tut, bn = _bn, mal = ant.size()}
func _schreibe(name: String, d: Dictionary) -> void: var p := ordner + "/" + name; var f := FileAccess.open(p + ".neu", FileAccess.WRITE); if f: f.store_string(JSON.stringify(d)); f.close(); DirAccess.rename_absolute(p + ".neu", p + ".json")
func _lies(name: String) -> Dictionary: var p := ordner + "/" + name + ".json"; var x: Variant = JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null; return x if x is Dictionary else {}
# ------------------------------------------------------------------ Regie
func kind(k: int) -> void:
	for q: String in ["befehl_%d.json", "stand_%d.json"]: if FileAccess.file_exists(ordner + "/" + q % k): DirAccess.remove_absolute(ordner + "/" + q % k)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", ordner + "/prozess_%d.log" % k, "--script", "res://dev/test_mcd_netz.gd", "--", "--nr=%d" % k, "--ordner=" + ordner, "--tor=" + str(args.get("tor", PORT))]); kinder[pid] = k
func alle() -> Array: return kinder.values()
func stand(k: int) -> Dictionary: return JSON.parse_string(JSON.stringify(bericht())) if k == 0 else _lies("stand_%d" % k)
func sag(k: int, was: String, d := {}) -> void:
	d = d.duplicate(true); d.was = was; _seq += 1; d.n = _seq
	if k == 0: tu(d)
	else: _schreibe("befehl_%d" % k, d); await bis(func() -> bool: return int(stand(k).get("bn", 0)) >= int(d.n), 8.0)
func wunsch(k: int, w: String, d := {}) -> Array:          # Wunsch von Spieler k, wartet auf die Antwort: [w, ja, d]
	var vor := int(stand(k).get("mal", 0)); await sag(k, "wunsch", {w = w, d = d}); await bis(func() -> bool: return int(stand(k).get("mal", 0)) > vor, 8.0)
	var a: Array = stand(k).get("ant", []); return a.back() if int(stand(k).get("mal", 0)) > vor else [w, false, {grund = "stumm"}]
func num(k: int) -> int: return int(stand(k).get("ich", 0))
func bestellung(k: int, von: int) -> Dictionary:
	for b: Dictionary in stand(k).get("be", []): if int(b.wer) == von: return b
	return {}
func gleich() -> bool:          # sehen alle dasselbe?
	var a := stand(0); return alle().all(func(k: int) -> bool: var b := stand(k); return str(_ohne(a)) == str(_ohne(b)))
func _ohne(d: Dictionary) -> Array: return [_sort(d.get("pl", {})), _sort(d.get("sa", {})), (d.get("be", []) as Array).map(func(b: Dictionary) -> Array: return [int(b.n), int(b.wer), int(b.st), int(b.platz), str(b.sachen), str(b.stufen)])]
func _sort(d: Dictionary) -> Array:
	var o := []; var k := d.keys(); k.sort(); for q: Variant in k: o.append([str(q), int(d[q])])
	return o

func t_allein() -> void:
	g.state.money = 100; g.state.mcd_ct = 0; var s := 0
	for i in 3: ok("7,49 € bezahlt (%d)" % (i + 1), Karte.zahle(749)); s += 749
	ok("dreimal 7,49 € sind 22 € und 47 Cent", int(g.state.money) == 78 and Karte.rest() == 47, "%d € weg, Rest %d ct" % [100 - int(g.state.money), Karte.rest()])
	Karte.erstatte(749); ok("eins zurück: 14,98 €", int(g.state.money) == 86 and Karte.rest() == 98, "%d %d" % [g.state.money, Karte.rest()]); Karte.erstatte(1498); ok("alles zurück: wieder 100 € und 0 Cent", int(g.state.money) == 100 and Karte.rest() == 0, "%d %d" % [g.state.money, Karte.rest()])
	g.state.money = 9; g.state.mcd_ct = 0; ok("9,99 € gehen mit 9 €, der Rest wird gemerkt", Karte.reicht(999) and Karte.zahle(999) and int(g.state.money) == 0 and Karte.rest() == 99, "%d %d" % [g.state.money, Karte.rest()]); ok("danach reicht es nicht einmal für 70 Cent", not Karte.reicht(70) and Karte.fehlt(70) == 1)
	g.state.mcd_ct = 0; g.state.money = 5; m.wunsch("nummer", {s = 1}); await warte(.1); var nu := int(ant.back()[2].get("n", 0)); ok("Aufsteller genommen", ant.back()[1] and nu > 100, str(nu)); m.wunsch("bezahlt", {sachen = [11, 35, 44], ct = 999, hier = true}); await warte(.1)
	ok("kein Geld: nein, fehlt 4 €, nichts abgezogen", not ant.back()[1] and ant.back()[2].get("grund") == "geld" and ant.back()[2].get("fehlt") == 4 and int(g.state.money) == 5 and not g.state.has("mcd_offen"), str(ant.back()))
	g.state.money = 50; m.wunsch("bezahlt", {sachen = [11, 35, 44], ct = 999, hier = true}); await warte(.1); ok("bezahlt", ant.back()[1] and int(g.state.money) == 41 and Karte.rest() == 99 and g.state.has("mcd_offen"), "%d %d" % [g.state.money, Karte.rest()]); ok("ohne Platz zählt nichts", m.meine().st == 2)
	m.wunsch("platz", {p = 1}); m.wunsch("hin"); await warte(.1); var t := Time.get_ticks_msec(); ok("Nummer steht, Uhr läuft", m.meine().st == 3 and m.meine().rest > 2.7); m.wunsch("bezahlt", {sachen = [44], ct = 399, hier = true}); await warte(.1); ok("zweite Bestellung währenddessen: nein", not ant.back()[1] and int(g.state.money) == 41)
	var po := Cop.new(); po.name = "Polizei"; var we := Welt.new(); we.sys.life = Node.new(); we.add_child(we.sys.life); we.sys.life.add_child(po); root.add_child(we); g.world = we; po.stufe = 2; await warte(1.2); var steht: float = m.meine().rest; await warte(.8); ok("Verfolgung: die Küche wartet", is_equal_approx(m.meine().rest, steht) and m.verfolgt(), "%.2f" % steht); po.stufe = 0; await warte(1.2); t += 2000
	await bis(func() -> bool: return m.meine().rest <= 0.0, 6.0); m.geliefert(nu); ok("Essen da nach n Sekunden", m.meine().st == 4, "%.2f s" % ((Time.get_ticks_msec() - t) * .001)); await warte(1.2); 
	for i in 9: m.wunsch("iss", {d = 0})
	await warte(.1); ok("höchstens fünf Bissen vom Burger", m.meine().stufen[0] == 5, str(m.meine().stufen)); m.wunsch("nimm"); m.wunsch("auf"); m.wunsch("rueck"); await warte(.1); ok("Tablett weg, Aufsteller wieder im Halter, Platz frei", m.meine().is_empty() and m._halter[1].has(nu) and m._pl.is_empty() and m._halter[1].size() == 6)
	g.state.erase("mcd_offen"); m.wunsch("nummer", {s = 2}); m.wunsch("bezahlt", {sachen = [20], ct = 739, hier = true}); await warte(.1); var vor: int = int(g.state.money) * 100 - Karte.rest(); ev_busted(); await warte(.1); ok("Festnahme vor dem Essen: Geld zurück", int(g.state.money) * 100 - Karte.rest() == vor + 739 and m.meine().is_empty() and not g.state.has("mcd_offen"), str(verl))
	m.wunsch("nummer", {s = 2}); m.wunsch("bezahlt", {sachen = [20], ct = 739, hier = true}); await warte(.1); vor = int(g.state.money) * 100 - Karte.rest(); g.state = JSON.parse_string(JSON.stringify(g.state)); await warte(.2); ok("Spiel neu geladen vor dem Essen: Geld zurück", int(g.state.money) * 100 - Karte.rest() == vor + 739 and m.meine().is_empty() and not g.state.has("mcd_offen"), "%d %d" % [vor, int(g.state.money) * 100 - Karte.rest()])
	g.state = g.new_state(); g.state.erase("mcd_ct"); g.state.money = 30; await warte(.2); ok("alter Spielstand ohne Cent geht", Karte.zahle(250) and int(g.state.money) == 28 and Karte.rest() == 50); g.state.money = 100; g.state.mcd_ct = 0; ant.clear(); verl.clear()
func ev_busted() -> void: root.get_node("Events").busted.emit(0)

func t_stuhl() -> void:
	var a := [0] + alle(); var doppelt := 0; var z := {n = 0, zwei = 0}
	for k: int in a: await sag(k, "leer")
	for k: int in alle(): _seq += 1; _schreibe("befehl_%d" % k, {was = "stuhl", p = 5, mal = 100, n = _seq})
	var sehen := func() -> void: for q: int in m._pl: if m._pl.values().count(m._pl[q]) > 1: z.zwei += 1
	process_frame.connect(sehen); _tut = ""; tu({was = "stuhl", p = 5, mal = 100}); ok("100-mal zugleich auf denselben Stuhl, alle werden fertig", await bis(func() -> bool: return a.all(func(k: int) -> bool: return stand(k).get("tut") == "fertig"), 90.0)); process_frame.disconnect(sehen)
	ok("nie einer auf zwei Stühlen", z.zwei == 0); await warte(.6); ok("am Ende ist der Stuhl frei", m._pl.is_empty() and gleich(), str(m._pl))
	var r := []; for k: int in a: r.append(await wunsch(k, "platz", {p = 5}))
	ok("genau einer bekommt ihn, die anderen hören einen freien Platz am selben Tisch", r.filter(func(x: Array) -> bool: return x[1]).size() == 1 and r.filter(func(x: Array) -> bool: return not x[1]).all(func(x: Array) -> bool: return int(x[2].get("statt", 0)) == 0 or l.platz(int(x[2].statt)).tisch == l.platz(5).tisch), str(r))
	ok("Gäste sitzen nie auf besetzten Stühlen", not m.gast_platz(5, true)); ok("Gast setzt sich", m.gast_platz(6, true)); var x: Array = await wunsch(1, "platz", {p = 6}); ok("und dort kommt kein Spieler hin", not x[1]); m.gast_platz(6, false); for k: int in a: await wunsch(k, "auf")

func t_bestellen() -> void:
	for k: int in [0] + alle(): await sag(k, "leer"); await sag(k, "geld", {m = 50})
	var r: Array = await wunsch(1, "saeule", {s = 2}); var r2: Array = await wunsch(0, "saeule", {s = 2}); ok("an eine Säule passt nur einer", r[1] and not r2[1]); await wunsch(1, "saeule_frei")
	var nn := {}; for k: int in [0] + alle(): var q: Array = await wunsch(k, "nummer", {s = 1}); nn[k] = int(q[2].get("n", 0))
	ok("jeder hat eine andere Tischnummer", nn.values().all(func(v: int) -> bool: return v > 100 and nn.values().count(v) == 1), str(nn)); for k: int in [0] + alle(): var q: Array = await wunsch(k, "bezahlt", {sachen = [11, 36, 144, 40], ct = 1169, hier = true}); ok("Spieler %d bezahlt" % k, q[1] and int(stand(k).geld) == 39 and int(stand(k).ct) == 69, "%s € %s ct" % [stand(k).geld, stand(k).ct])
	var p := 1; for k: int in [0] + alle(): await wunsch(k, "platz", {p = p}); p += 3
	await sag(1, "wunsch", {w = "hin"}); var t := Time.get_ticks_msec(); await bis(func() -> bool: return int(bestellung(0, num(1)).get("st", 0)) == 3, 4.0); await warte(.5); var d := absf(float(bestellung(0, num(1)).rest) - float(bestellung(1, num(1)).rest)); ok("die Uhr läuft bei allen gleich", d < .35, "%.2f s Unterschied" % d)
	await bis(func() -> bool: return float(bestellung(0, num(1)).rest) <= 0.0, 6.0); m.geliefert(nn[1]); ok("alle sehen das Tablett", await bis(func() -> bool: return ([0] + alle()).all(func(k: int) -> bool: return int(bestellung(k, num(1)).get("st", 0)) == 4), 3.0), "%.1f s nach dem Hinstellen" % ((Time.get_ticks_msec() - t) * .001))
	for i in 3: await wunsch(1, "iss", {d = 1})
	ok("alle sehen drei Griffe Pommes weg", await bis(func() -> bool: return ([0] + alle()).all(func(k: int) -> bool: return int(bestellung(k, num(1)).stufen[1]) == 3), 3.0)); await warte(.4); ok("alle sehen denselben Stand", gleich())
	await wunsch(1, "nimm"); await wunsch(1, "auf"); await wunsch(1, "rueck"); await warte(.3); ok("Tablett abgegeben, bei allen weg", ([0] + alle()).all(func(k: int) -> bool: return bestellung(k, num(1)).is_empty()))
	await wunsch(0, "hin"); if alle().size() > 1: await wunsch(2, "hin")
	await warte(.3); ok("eine Meldung passt in ein Paket", groesste < 1400, "größte %d Byte" % groesste)
	# Vier Bestellungen mit je sechs Teilen, 20 Gäste: der schlimmste Fall
	var b_alt: Array = m._be.duplicate(); var pl_alt: Dictionary = m._pl.duplicate(); for i in 4: m._be.append({n = 170 + i, wer = 0, st = 4, rest = -3.21, platz = 40 + i, tisch = 12 + i, sachen = [111, 136, 144, 40, 41, 42], stufen = [5, 6, 5, 1, 1, 1], hier = true, halter = 8, alt = 0.0})
	for i in 20: m._pl[30 + i] = -1
	var gross: int = Paket.text(m.als_text()).size(); m._be = b_alt; m._pl = pl_alt; ok("auch voll besetzt unter 1500 Byte (ohne Gäste-Bewegung)", gross < 1500, "%d Byte" % gross)
	m.geliefert(nn[0]); if alle().size() > 1: m.geliefert(nn[2])
	for k: int in [0] + alle(): await wunsch(k, "nimm"); await wunsch(k, "auf"); await wunsch(k, "rueck")
	await warte(1.2); ok("alles abgeräumt", m._be.is_empty() and m._pl.is_empty() and m._halter.values().all(func(h: Array) -> bool: return h.size() == 6), str(m._be))

func t_geld() -> void:
	await sag(1, "leer"); await sag(1, "geld", {m = 3}); await wunsch(1, "nummer", {s = 3}); var q: Array = await wunsch(1, "bezahlt", {sachen = [11, 35, 44], ct = 999, hier = true}); ok("Mitspieler ohne Geld: freundlich nein, nichts abgezogen", not q[1] and str(q[2].get("grund")) == "geld" and int(stand(1).geld) == 3, str(q)); await wunsch(1, "storno"); await warte(.3); ok("Aufsteller ist zurück", m._be.is_empty())
	await sag(1, "geld", {m = 50}); await wunsch(1, "nummer", {s = 3}); await sag(1, "wunsch", {w = "bezahlt", d = {sachen = [11, 35, 44], ct = 999, hier = true}}); await sag(1, "wunsch", {w = "bezahlt", d = {sachen = [11, 35, 44], ct = 999, hier = true}}); await warte(1.0); ok("zweimal gedrückt, nur einmal bezahlt", int(stand(1).geld) == 41 and int(stand(1).ct) == 99, "%s € %s ct" % [stand(1).geld, stand(1).ct])
	await wunsch(1, "storno"); await sag(1, "geld", {m = 50}); await warte(.3); m._be.clear(); m._neu = true

func t_weg() -> void:
	await sag(1, "leer"); await sag(1, "geld", {m = 50}); await wunsch(1, "nummer", {s = 4}); await wunsch(1, "bezahlt", {sachen = [11, 35, 44], ct = 999, hier = true}); await wunsch(1, "platz", {p = 8}); var alt := num(1); await sag(1, "leitung"); await warte(1.0); await sag(1, "wunsch", {w = "hin"})
	ok("Leitung weg und wieder da: Platz und Essen sind noch seins", await bis(func() -> bool: var b := bestellung(0, num(1)); return not b.is_empty() and stand(1).online == true and int(b.get("st", 0)) >= 3 and m._pl.get(8, 0) == num(1), 25.0), "Nummer %d -> %d, %s" % [alt, num(1), bestellung(0, num(1))])
	await bis(func() -> bool: return int(bestellung(0, num(1)).get("st", 0)) == 4, 14.0); ok("Essen kommt genau einmal, Geld nur einmal weg", int(stand(1).geld) == 41 and m._be.filter(func(b: Dictionary) -> bool: return b.wer == num(1)).size() == 1, "%s €, %d Bestellungen" % [stand(1).geld, m._be.size()])
	# Einer geht ganz, bevor das Essen kommt: allein kommt es trotzdem
	await wunsch(1, "rueck"); await sag(1, "geld", {m = 50}); await wunsch(1, "nummer", {s = 4}); await wunsch(1, "bezahlt", {sachen = [29], ct = 649, hier = true}); await wunsch(1, "hin"); var nr1 := num(1); await sag(1, "allein"); ok("Mitspieler verlässt die Runde: sein Platz ist frei", await bis(func() -> bool: return m._pl.values().count(nr1) == 0, 20.0), str(m._pl))
	ok("sein Essen kommt bei ihm allein trotzdem", await bis(func() -> bool: var b := bestellung(1, num(1)); return stand(1).online == false and int(b.get("st", 0)) == 4, 14.0), str(stand(1).be)); ok("Geld stimmt", int(stand(1).geld) == 44, str(stand(1).geld))
	sag(1, "ende"); await warte(.8)
	for p: int in kinder.keys(): if kinder[p] == 1 and OS.is_process_running(p): OS.kill(p)
	for p: int in kinder.keys(): if kinder[p] == 1: kinder.erase(p)
	await warte(1.0); kind(1); ok("wieder dabei", await bis(func() -> bool: return stand(1).get("online") == true and n.players.size() == kinder.size() + 1, 60.0)); await warte(1.0)

func t_wirtweg() -> void:
	if alle().size() < 2: return
	for k: int in alle(): await sag(k, "leer"); await sag(k, "geld", {m = 50}); await wunsch(k, "auf")
	await wunsch(1, "nummer", {s = 5}); await wunsch(1, "bezahlt", {sachen = [11, 35, 44], ct = 999, hier = true}); await wunsch(1, "platz", {p = 10}); await wunsch(1, "hin"); await wunsch(2, "nummer", {s = 5}); await wunsch(2, "bezahlt", {sachen = [20], ct = 739, hier = true}); await wunsch(2, "platz", {p = 14}); await wunsch(0, "platz", {p = 20}); await warte(.4)
	var n1 := int(bestellung(1, num(1)).get("n", 0)); var n2 := int(bestellung(2, num(2)).get("n", 0)); n.leave(); var rest := alle()
	ok("Gastgeber geht: die anderen spielen zusammen weiter", await bis(func() -> bool: return rest.all(func(k: int) -> bool: return stand(k).online == true and int(stand(k).n) == rest.size()) and rest.any(func(k: int) -> bool: return stand(k).fuehrt == true), 40.0))
	ok("Essen kommt trotzdem", await bis(func() -> bool: return rest.all(func(k: int) -> bool: return int(bestellung(k, num(1)).get("st", 0)) == 4), 16.0), str(stand(1).be)); await wunsch(2, "hin"); ok("auch wer danach erst hinstellt, bekommt es", await bis(func() -> bool: return int(bestellung(2, num(2)).get("st", 0)) == 4, 16.0), str(stand(2).be))
	ok("dieselben Nummern, Geld nur einmal weg", int(bestellung(1, num(1)).get("n", 0)) == n1 and int(bestellung(2, num(2)).get("n", 0)) == n2 and int(stand(1).geld) == 41 and int(stand(2).geld) == 43, "%s %s" % [stand(1).geld, stand(2).geld]); ok("der Platz des alten Gastgebers ist frei", rest.all(func(k: int) -> bool: return not stand(k).pl.has("20")), str(stand(1).pl)); ok("sehen dasselbe", await bis(func() -> bool: return str(_ohne(stand(1))) == str(_ohne(stand(2))), 4.0), "%s | %s" % [_ohne(stand(1)), _ohne(stand(2))])
