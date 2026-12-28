extends SceneTree
## Pruefstand fuer scripts/bike/verschleiss.gd und data/defekte.json.
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_verschleiss.gd -- [--only=daten,aus,...] [--stunden=100] [--bike=s51] [--stufe=serie] [--stil=brav] [--pflege=ja|nein] [--modus=normal] [--arten]
## 0.2.2 umgestellt auf uebergabe/schaden_soll.md (Entscheidung vom 26.12.): "aus" gibt es nur noch als Regel einer Online-Runde, Standard ist "normal", Stuerze machen keine Pannen mehr,
## kaputt heisst neues Teil, Pannen kommen nur vom Uebertreiben oder von vergessener Pflege. Die alten Richtwerte (1,5 bis 2 Pannen je Stunde bei normaler Fahrt) waren dem Auftraggeber viel zu viel.
## "balance" faehrt 100 Stunden je Fahrstil und Ausbaustufe (nur die Verschleiss-Rechnung, ohne Physik) und druckt Pannen und Kosten je Stunde.
const Bike := preload("res://scripts/bike/bike.gd")
const V := preload("res://scripts/bike/verschleiss.gd")
const Motor := preload("res://scripts/bike/engine.gd")
const Eingabe := preload("res://scripts/core/input_setup.gd")
var TICK := 1.0 / Engine.physics_ticks_per_second          ## Aufruf mit --fixed-fps gleich diesem Wert (project.godot)
var args := {}; var checks := 0; var fails := 0
var game: Node; var ev: Node; var world: Node3D; var b: RigidBody3D; var v: Node3D
var rufe := []; var sprueche := []; var signale := []

func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	game = root.get_node("Game"); ev = root.get_node("Events"); game.state = game.new_state(); game.settings.verschleiss = "normal"; root.get_node("Geo").free()
	ev.toast.connect(func(a, t, k): rufe.append([a, t, k])); ev.say.connect(func(w, t, _s): sprueche.append([w, t]))
	Eingabe.setup(); world = Node3D.new(); root.add_child(world); _box(Vector3(6000, 2, 8000), Vector3(0, -1, 0)); _box(Vector3(10, 4, 1), Vector3(300, 2, -60)); await physics_frame
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b; b.setup(game.config()); v = b.verschleiss
	if v == null: print("FEHLER kein Verschleiss-Knoten am Moped"); quit(1); return
	v.immer = true
	horche()
	var all := ["daten", "aus", "defekte", "flicken", "reparieren", "speichern", "wechsel", "alt", "leihe", "knallen", "festsitzen", "bremsen", "auftrag", "tank", "mopeds", "sturz", "klemmer", "uebertreiben", "vollgas", "pflege", "kaufen", "teiletausch", "regal", "schutz", "preise", "sprueche", "messung", "tempo", "balance"]
	for n in (Array(str(args.only).split(",")) if args.has("only") else all): var t0 := Time.get_ticks_msec(); print("\n== ", n); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t0))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))

## Ein kaputtes Teil bleibt kaputt, auch wenn man es ausbaut und wieder einbaut (Fund 27.12.: Tausch gegen das kostenlose Serienteil heilte einen Fresser fuer 0 Euro)
func _tausche(slot: String, id: String) -> void: v._conf.parts[slot] = id; v.umgebaut()
func _ids() -> Array: return v.defekte().map(func(d: Dictionary) -> String: return d.id)
func t_regal() -> void:
	var tuning := func(bk: String, s: String) -> String:
		var o := ""; var p := -1
		for t: Dictionary in game.catalog.parts: if t.slot == s and bk in t.get("fits", [bk]) and int(t.get("price", 0)) > p and not str(t.id).ends_with("_ohne"): p = int(t.get("price", 0)); o = t.id
		return o
	for bk: String in ["s51", "ninja", "r125", "jet", "beta", "schwalbe", "eride"]:
		var schlecht := []; var n := 0; await frisch(bk, [], 50); var stock: Dictionary = game.stock_config(bk).parts
		for x: Dictionary in V.daten().defekte:
			if not V._passt(x, bk) or x.get("art", "") == "sturz" or x.get("weg", false) or not stock.has(x.slot): continue
			var gut: String = tuning.call(bk, x.slot); var anders: String = stock[x.slot]; if gut == anders or gut == "": continue
			await frisch(bk, [gut], 50); ruhig(); v._f.liste = [{id = x.id, stufe = 2, rest = 0.0, start = 9.0, flick = 0}]; v._conf.zustand[x.slot] = 0.2; v._f.klemmt = 1.0 if x.slot in ["kolben", "zylinder", "controller"] else 0.0; v._rechne(); n += 1; var k0: int = v.kosten(x.slot, "selbst"); var kl: float = v._f.klemmt
			_tausche(x.slot, anders); var weg: bool = not x.id in _ids() and v.zustand(x.slot) > 0.9 and str(v.regal_schaden(bk, gut).get("id", "")) == x.id; if not weg: schlecht.append(x.id + " bleibt am Moped")
			game.state = JSON.parse_string(JSON.stringify(game.state)); v._binde(game.state.bikes[bk])                       # zwischendurch gespeichert und geladen
			_tausche(x.slot, gut); if not x.id in _ids() or v.zustand(x.slot) > 0.3 or v._f.klemmt != kl: schlecht.append("%s geheilt (%s, %.2f, %s)" % [x.id, _ids(), v.zustand(x.slot), v._f.klemmt])
			var k1 := 0; for s: String in ["kolben", "zylinder"] if x.slot == "kolben" else [x.slot]: k1 += v.kosten(s, "selbst")
			if k1 < k0 * 0.9: schlecht.append("%s: %d statt %d Euro" % [x.id, k1, k0])
			V.vergiss(bk, gut); if not v.regal_schaden(bk, gut).is_empty(): schlecht.append(x.id + " nach Neukauf")
		ok("%s: %d Schaeden bleiben am Teil" % [bk, n], schlecht.is_empty() and n > 3, str(schlecht.slice(0, 5)))
	# Fresser: ein anderer Kolben allein hilft nicht, der Zylinder hat Riefen
	await frisch("s51", [tuning.call("s51", "kolben"), tuning.call("s51", "zylinder")], 5000); ruhig(); v.bestrafe("kolben_fresser"); var alt_k: String = v._conf.parts.kolben; var alt_z: String = v._conf.parts.zylinder; _tausche("kolben", "kolben_serie" if game.catalog.parts.any(func(t: Dictionary) -> bool: return t.id == "kolben_serie") else str(game.stock_config("s51").parts.kolben))
	ok("Fresser, nur Kolben getauscht: laeuft wieder, aber mit halber Kraft", v.fahrbereit() and _ids() == ["zylinder_riefen"] and v.faktor.leistung < 0.6, "%s %.2f" % [_ids(), v.faktor.leistung]); ok("Der Zylinder kostet noch", v.kosten("zylinder", "selbst") > 100 and v.braucht_teil("zylinder"), "%d €" % v.kosten("zylinder", "selbst"))
	_tausche("zylinder", str(game.stock_config("s51").parts.zylinder)); ok("Beides getauscht: heil", v.defekte().is_empty() and v.faktor.leistung > 0.95); _tausche("zylinder", alt_z); ok("Alter Zylinder zurueck: Riefen sind wieder da", _ids() == ["zylinder_riefen"]); _tausche("kolben", alt_k); ok("Alter Kolben zurueck: sitzt wieder fest", v.liegen() and _ids().size() == 2)
	ok("Beides laesst sich reparieren", v.reparieren("kolben", "selbst") and v.reparieren("zylinder", "selbst") and v.defekte().is_empty() and v.fahrbereit())
	await frisch("s51", [alt_z], 5000); ruhig(); v.bestrafe("kolben_fresser"); _tausche("zylinder", str(game.stock_config("s51").parts.zylinder)); ok("Fresser, nur Zylinder getauscht: der Kolben sitzt noch fest", v.liegen() and _ids() == ["kolben_fresser"]); v.reparieren("kolben", "selbst"); _tausche("zylinder", alt_z); ok("Der alte Zylinder hat seine Riefen behalten", _ids() == ["zylinder_riefen"], str(_ids()))
	await frisch("s51", [], 500); ruhig(); v._f.guete.kette = 0.6; var ke: String = v._conf.parts.kette; _tausche("kette", tuning.call("s51", "kette")); var dz: float = v._f.guete.get("kette", 1.0); _tausche("kette", ke); ok("Guenstiges Teil bleibt guenstig", dz == 1.0 and v._f.guete.get("kette", 1.0) == 0.6)
## Ein Auftrag schuetzt, aber nicht endlos: annehmen, nie fertig machen und quaelen war der Freibrief (Fund 27.12.)
func t_schutz() -> void:
	var quael := {fahrt = 10.0, km = 0.12, burnout = 0.10, begrenzer = 0.10, vollgas = 0.17, drehzahl = 0.17, schleifen = 0.05}; var erste := func(minuten: int, u: Dictionary) -> float:
		for i in minuten * 6: v._pruef = 1.0; v.takt(10.0, u); if not v._f.liste.is_empty(): return i / 6.0
		return -1.0
	await frisch(); v._mission = false; var ohne: float = erste.call(60, quael); await frisch(); ev.mission_started.emit({}); var mit: float = erste.call(60, quael); ok("Quaelen im Auftrag schuetzt nicht: es geht so schnell kaputt wie sonst auch", mit > 0.0 and mit < ohne + 3.0,          # Entscheidung 27.12.: der Auftrag schuetzt nur vor Unverschuldetem, nicht wer quaelt (vorher 60 min ohne Folge)
		 "ohne Auftrag nach %.1f min, im Auftrag nach %.1f min" % [ohne, mit])
	await frisch(); ev.mission_started.emit({}); for i in 12 * 6: v._pruef = 1.0; v.takt(10.0, {fahrt = 10.0, km = 0.12, vollgas = 0.05})
	ok("Normal gefahren, 12 min Auftrag: Schutz haelt", v._schuetzt(), "%.0f s verbraucht" % v._f.schutz); var war: float = v._f.schutz; ev.mission_ended.emit({}, false); ev.mission_started.emit({}); ok("Abbrechen und neu annehmen fuellt nichts auf", v._f.schutz == war); ev.mission_ended.emit({}, true); ok("Fertig gemacht: voller Schutz", v._f.schutz == 0.0 and not v._schuetzt())
	await frisch(); ev.mission_started.emit({}); v._f.schutz = v.SCHUTZ_S; ev.mission_ended.emit({}, false); for i in 20 * 6: v._pruef = 1.0; v.takt(10.0, {fahrt = 10.0, km = 0.12})
	ok("Ohne Auftrag kommt der Schutz langsam wieder", v._f.schutz < 1.0, "%.0f s" % v._f.schutz)
## Motorschaden an voll getunten Mopeds: hoechstens rund eine Viertelstunde Arbeit (Fund 27.12.: Ninja 6969 Euro, Jetforce 2503 fuer einen Klemmer)
func t_preise() -> void:
	for bk: String in ["s51", "schwalbe", "beta", "ninja", "r125", "jet", "eride"]:
		for voll: bool in [false, true]:
			var l := []
			if voll:
				for s: String in game.stock_config(bk).parts:
					var o := ""; var p := 0; for t: Dictionary in game.catalog.parts: if t.slot == s and bk in t.get("fits", [bk]) and int(t.get("price", 0)) > p: p = int(t.price); o = t.id
					if o != "": l.append(o)
			await frisch(bk, l, 9999); ruhig(); var liste := []; for x: Dictionary in v._meine: v._f.liste = [{id = x.id, stufe = 2, rest = 0.0, start = 9.0, flick = 0}]; liste.append([v.kosten(x.slot, "selbst") if v.selbst_moeglich(x.slot) else v.kosten(x.slot, "werkstatt"), x.id])
			# Ein Klemmer (Hitze, sonst nichts falsch gemacht) kostet hoechstens rund 15 min normales Geldverdienen: Serie 707, voll getunt 1772 Euro je Stunde (test_bestellen, EIN). E Ride: statt Klemmer der Regler
			for q: Array in liste:
				if str(q[1]).begins_with("kolben_klemmer") or bk == "eride" and str(q[1]).begins_with("regler_durch"): ok("%s %s: %s ist nach einer Viertelstunde verdient" % [bk, "voll getunt" if voll else "Serie", q[1]], q[0] / (1772.0 if voll else 707.0) * 60.0 <= 15.5, "%d Euro = %.0f min" % [q[0], q[0] / (1772.0 if voll else 707.0) * 60.0])
			liste.sort_custom(func(q: Array, w: Array) -> bool: return q[0] > w[0]); ok("%s %s: der teuerste Schaden bleibt bezahlbar" % [bk, "voll getunt" if voll else "Serie"], liste[0][0] <= (560 if voll else 320), ", ".join(liste.slice(0, 5).map(func(q: Array) -> String: return "%s %d" % [q[1], q[0]])))

func horche() -> void:
	v.warnung.connect(func(d): signale.append(["warnung", d.id, d])); v.defekt.connect(func(d): signale.append(["defekt", d.id, d])); v.geflickt.connect(func(d): signale.append(["geflickt", d.id, d])); v.repariert.connect(func(s): signale.append(["repariert", s, {}]))
func ok(n: String, c: bool, info := "") -> void:
	checks += 1; if not c: fails += 1
	print("   %s %s  %s" % ["OK    " if c else "FEHLER", n, info])
func _box(size: Vector3, pos: Vector3) -> void:
	var s := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new(); x.size = size; c.shape = x; s.add_child(c); s.position = pos; s.collision_layer = 1; s.set_meta("surface", "asphalt"); world.add_child(s)

# --- Hilfen -----------------------------------------------------------------------------------------------------------------
func sim(sek: float, drive := {}, jeder := Callable()) -> void:
	b.drive = drive if not drive.is_empty() else {gas = 0.0}
	for i in int(sek / TICK): await physics_frame; if jeder.is_valid(): jeder.call()
## frisches Moped im frischen Spielstand
func frisch(bike := "s51", teile := [], geld := 500) -> void:
	game.state = game.new_state(); game.state.money = geld; var c: Dictionary = game.stock_config(bike); for id: String in teile: c.parts[V.katalogteil(id).slot] = id
	game.state.bikes[bike] = c; game.state.current = bike; game.settings.assist = 0.6; game.settings.auto_shift = true; b.setup(c); b.motor.auto = true; b.assist = 0.6; b.hitze = 0.35; b.nitro_fill = 1.0; b.st.headlight = true; b.wet = 0.0
	if b.st.crashed: b.reset_upright(); await sim(0.3)
	b.teleport(Vector3.ZERO, 0.0); v.sperre = false; v._sagt_t = 0.0; v.rabatt = 0.0; b.klemmer = 0.0; b.waerme.kalt(); V.pflege_seite = false; game.runden_regeln = {}
	await sim(0.3); v._f.km = 10.0; v._f.zeit = 9999.0; rufe.clear(); sprueche.clear(); signale.clear()
func ruhig() -> void: v.sperre = true                                      ## waehrend der Messfahrt geht nichts Zufaelliges kaputt
func anteil(a: float, c: float) -> float: return a / maxf(c, 0.001)

## Messfahrten: jede liefert eine Zahl, die mit heilem Moped bekannt ist
func m_anzug() -> float: b.teleport(Vector3.ZERO, 0.0); await sim(0.4); await sim(7.0, {gas = 1.0}); return b.st.speed
func m_bremsweg(vorn: bool) -> float:
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -11.0); b.wf.w = 11.0 / b.wf.R; b.wr.w = 11.0 / b.wr.R; b.motor.gear = 3; await sim(0.2)
	var z: float = b.global_position.z; var t := 0.0; while b.st.speed > 0.6 and t < 5.0: await sim(0.1, {vorn = 1.0} if vorn else {bremse = 1.0}); t += 0.1
	return absf(b.global_position.z - z)
func m_ausrollen() -> float:
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -9.0); b.wf.w = 9.0 / b.wf.R; b.wr.w = 9.0 / b.wr.R; b.motor.gear = 0; await sim(4.0, {kupplung = 1.0}); return b.st.speed
func m_eiern(hinten: bool) -> float:
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -9.0); b.wf.w = 9.0 / b.wf.R; b.wr.w = 9.0 / b.wr.R; b.motor.gear = 0; await sim(0.8, {kupplung = 1.0})
	var a := [0.0, 0.0, 0]; await sim(1.5, {kupplung = 1.0}, func(): var n: float = b.wr.N if hinten else b.wf.N; a[0] += n; a[1] += n * n; a[2] += 1)
	var mi: float = a[0] / a[2]; return sqrt(maxf(a[1] / a[2] - mi * mi, 0.0))
func m_nachwippen(hinten: bool) -> float:
	b.teleport(Vector3(0, 0.0, 0), 0.0); await sim(0.4); b._dv = Vector3(0, -1.6 if hinten else -0.7, 0); await sim(0.25); var g := [9.0, -9.0]
	await sim(0.8, {}, func(): var s: float = b.wr.s if hinten else b.wf.s; g[0] = minf(g[0], s); g[1] = maxf(g[1], s)); return g[1] - g[0]
func m_seitlich() -> float:
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -9.0); b.wf.w = 9.0 / b.wf.R; b.wr.w = 9.0 / b.wr.R; b.motor.gear = 2; await sim(5.0, {gas = 0.7}); return absf(b.global_position.x)
func m_flattern() -> float:                                                ## so weit huepft das Vorderrad beim Rollen (mm), im Mittel aus drei Fahrten: je nachdem, wie es gerade aufsetzt, sind es bei losen Speichen 6 bis 10
	var summe := 0.0
	for i in 3:
		b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -9.0); b.wf.w = 9.0 / b.wf.R; b.wr.w = 9.0 / b.wr.R; b.motor.gear = 0; await sim(1.6, {kupplung = 1.0})
		var g := [9.0, -9.0]; await sim(0.6, {kupplung = 1.0}, func(): g[0] = minf(g[0], b.wf.s); g[1] = maxf(g[1], b.wf.s)); summe += (g[1] - g[0]) * 1000.0
	return summe / 3.0
func m_schieben() -> float: b.teleport(Vector3.ZERO, 0.0); await sim(0.4); await sim(4.0, {gas = 1.0}); return b.st.speed
func m_kurve() -> float:
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -11.0); b.wf.w = 11.0 / b.wf.R; b.wr.w = 11.0 / b.wr.R; b.motor.gear = 3; await sim(1.8, {gas = 0.35, lenk = 1.0}); return absf(b.st.lean)

# --- Daten --------------------------------------------------------------------------------------------------------------------
func t_daten() -> void:
	var d := V.daten(); var bad := []; var slots := {}; for s: Dictionary in game.catalog.slots: slots[s.id] = true
	var urs := ["km", "vollgas", "begrenzer", "bummeln", "hitze", "fett", "kerze_oel", "drehzahl", "last_welle", "last_motor", "last_kupplung", "last_kette", "schleifen", "knallen", "kratzen", "ruetteln", "licht", "schalten", "schalt_hart", "burnout", "drift", "wheelie", "dreck", "regen", "bremse_v", "bremse_h", "holper", "landung", "sturz", "mager", "kante", "leer"]
	var ids := {}; var feld := ["id", "slot", "name", "symptom", "erklaerung", "ursachen", "wirkung", "vorwarnzeit", "vorwarnung", "text", "notreparatur", "reparatur", "schwere", "gruppe", "abnutzung"]
	for x: Dictionary in d.defekte:
		for k: String in feld: if not x.has(k): bad.append("%s ohne %s" % [x.get("id"), k])
		if ids.has(x.id): bad.append("doppelt " + x.id)
		ids[x.id] = true; if not slots.has(x.slot) and not d.eigen.has(x.slot) and not d.eigen.values().any(func(e: Dictionary) -> bool: return e.get("statt", "") == x.slot): bad.append("%s: Slot %s" % [x.id, x.slot])
		if not d.teile.has(x.slot): bad.append("%s: kein Preis fuer %s" % [x.id, x.slot])
		for k: String in x.ursachen: if not k in urs or float(x.ursachen[k]) <= 0.0: bad.append("%s: Ursache %s" % [x.id, k])
		for w: Dictionary in [x.wirkung, x.vorwarnung.wirkung, x.notreparatur.wirkung]: for k: String in w: if not V.NEUTRAL.has(k) and not V.NULLEN.has(k): bad.append("%s: Wirkung %s" % [x.id, k])
		if float(x.vorwarnzeit) < 5.0 or str(x.vorwarnung.text).length() < 10: bad.append("%s: keine Vorwarnung" % x.id)
		if x.notreparatur.get("geht", true) and (float(x.notreparatur.sekunden) < 10.0 or float(x.notreparatur.sekunden) > 25.0): bad.append("%s: Flickzeit" % x.id)      # Vorgabe 10 bis 25 s, vorher 3 bis 6
		if x.reparatur.has("teil") and float(x.reparatur.teil) <= 0.0 and float(x.reparatur.fest) <= 0.0: bad.append("%s: umsonst" % x.id)      # Kolben darf man jetzt selbst wechseln (neues Teil aus dem Laden)
		if not d.texte.has(x.gruppe): bad.append("%s: keine Sprueche fuer %s" % [x.id, x.gruppe])
	ok("Defekte vollstaendig", bad.is_empty() and ids.size() >= 24, "%d Defekte %s" % [ids.size(), bad.slice(0, 8)])
	var muss := ["kolben_loch", "membran_bruch", "kette_ab", "riemen_riss", "kuehler_leck", "regler_durch", "akku_zelle", "stecker_lose", "gabel_krumm", "radlager", "kerze_veroelt", "kolben_klemmer", "kolben_fresser", "kw_lager", "fussdichtung", "kopfdichtung", "kupplung_belag", "kette_lang", "kette_riss", "ritzel_zaehne", "platt_v", "platt_h", "speichen_lose", "felge_krumm", "gaszug", "kupplung_zug", "bremszug_v", "bremsbelag", "gabel_undicht", "daempfer_weich", "vergaser_zu", "unterbrecher", "birne_vorn", "birne_hinten", "kruemmer_lose", "kruemmer_riss", "auspuff_halter", "spiegel_ab", "blinker_ab", "kennzeichen_ab"]
	ok("Pflichtliste abgedeckt", muss.all(func(i): return ids.has(i)), "%s" % [muss.filter(func(i): return not ids.has(i))])
	var n := 0; var alle := {}; for g: String in d.texte: for t: Array in d.texte[g]: n += 1; alle[t[1]] = true
	ok("Sprueche", n >= 60 and alle.size() == n, "%d, davon verschieden %d" % [n, alle.size()])
	var hb := []; for k: String in d.haltbar: if V.katalogteil(k).is_empty(): hb.append(k)
	ok("Haltbarkeit nennt nur echte Teile", hb.is_empty(), "%s" % [hb])

# --- Ausgeschaltet = exakt wie frueher ---------------------------------------------------------------------------------------
func _spur() -> Array:
	await sim(0.7); b.motor._prng.seed = 1; b.setup(game.config()); b.teleport(Vector3.ZERO, 0.0); b.hitze = 0.35; b._clear_motion(); await sim(0.5); var o := []
	var f := func(): o.append(b.st.transform.origin); o.append(b.st.rpm)
	await sim(5.0, {gas = 1.0}, f); await sim(2.0, {gas = 0.6, lenk = 0.7}, f); await sim(1.5, {bremse = 1.0}, f); await sim(2.0, {gas = 1.0, hinten = 1.0}, f); return o
## Gleich bis auf Rundung (letzte Stelle), 0,001 mm bzw. 0,001 U/min
func _gleich(a: Array, h: Array) -> bool:
	return a.size() == h.size() and range(a.size()).all(func(i): return (a[i] - h[i]).length() < 1e-6 if a[i] is Vector3 else absf(a[i] - h[i]) < 1e-3)
func t_aus() -> void:
	game.settings.verschleiss = "aus"; ok("Allein gibt es kein Aus", str(game.regel("verschleiss")) != "aus" or game.has_method("einstellung_fest"), str(game.regel("verschleiss"))); game.settings.verschleiss = "normal"
	await frisch(); game.runden_regeln = game.eigene_regeln(); game.runden_regeln.verschleiss = "aus"; b._env(); await sim(0.3); var a: Array = await _spur(); var g: Array = await _spur(); ok("Testfahrt ist wiederholbar", a == g, "%d Werte" % a.size())
	await frisch(); ruhig(); var c: Array = await _spur(); ok("Neues Moped mit Verschleiss faehrt auf den Millimeter gleich", a == c)
	v.bestrafe("kerze_veroelt"); v.bestrafe("platt_h"); v.bestrafe("kennzeichen_ab"); var e: Array = await _spur(); ok("Kaputtes Moped faehrt anders", a != e)
	ok("Kennzeichen fehlt im Spielstand", str(V.katalogteil(game.config().parts.kennzeichen).visual) == "ohne"); var vor := JSON.stringify([game.config().pannen.liste, game.config().zustand])
	game.runden_regeln = game.eigene_regeln(); game.runden_regeln.verschleiss = "aus"; await sim(0.3); ok("Runde mit Aus: das kaputte Moped laeuft wieder heil", v.defekte().is_empty() and v.anzeige().is_empty() and v.pflege("s51").is_empty() and b.motor.gut == 1.0 and b.wr.haft == b.p.haft_h)
	for i in 40: v.takt(0.5, {km = 5.0, vollgas = 5.0, burnout = 1.0})
	v._sturz(20.0, b.global_position); ok("Runde mit Aus: Pannen sind unmoeglich", v.defekte().is_empty() and not v.bestrafe("platt_h"))
	ok("Runde mit Aus: der eigene Spielstand bleibt unberuehrt", JSON.stringify([game.config().pannen.liste, game.config().zustand]) == vor)
	game.runden_regeln = {}; await sim(0.3); ok("Nach der Runde ist die alte Panne wieder da", v.defekte().size() == 3)

# --- Jeder Defekt einzeln: Warnung zuerst, dann Defekt, Wirkung messbar, Flicken, Reparieren ------------------------------------
func t_defekte() -> void:
	await frisch(); ruhig(); var heil := {anzug = await m_anzug(), brems = await m_bremsweg(false), brems_v = await m_bremsweg(true), roll = await m_ausrollen(), ei_v = await m_flattern(), ei_h = await m_eiern(true), wipp_v = await m_nachwippen(false), wipp_h = await m_nachwippen(true), seit = await m_seitlich(), kurve = await m_kurve()}
	print("   heil: ", heil)
	var only: Array = Array(str(args.id).split(",")) if args.has("id") else []
	for x: Dictionary in V.daten().defekte:
		if not only.is_empty() and not x.id in only: continue
		if (x.ursachen as Dictionary).is_empty(): continue          # kommt nie von selbst, nur als Folge (Riefen nach einem Fresser): prueft t_regal
		await frisch(); var s: String = x.slot; var id: String = x.id
		# Ursache bis zur Schwelle, dann eine normale halbe Sekunde Fahrt mit genau dieser Ursache
		if x.get("art", "") in ["sturz", "hart"] or x.id.begins_with("kolben_klemmer") or not V._passt(x, "s51") or str(v._conf.parts.get(s, "")) in x.get("ohne_teil", []): continue                    # Sturz und Hitze haben eigene Pruefungen, der Rest gehoert zu anderen Mopeds
		if x.has("vorher"): v._conf.zustand[s] = float(x.vorher) - 0.05
		V.pflege_seite = true; v._quaal = 9.0; for k: String in v._f.pflege: v._f.pflege[k] = 1.5
		v._pflege_cache.clear()
		for y: Dictionary in V.daten().defekte: v._f.last[y.id] = 0.0
		v._f.last[id] = float(v._f.schwelle[id]) * 0.999; var u := {fahrt = 0.5, km = 0.004}; u[x.ursachen.keys()[0]] = float(x.ursachen[x.ursachen.keys()[0]]) * 0.02
		v.takt(0.5, u); var erst: Array = signale.filter(func(q): return q[0] in ["warnung", "defekt"])
		var warn: bool = erst.size() == 1 and erst[0][0] == "warnung" and erst[0][1] == id; var toast: bool = not rufe.is_empty() and rufe[0][2] == "warn"; var gelb: bool = v.anzeige().size() == 1 and v.anzeige()[0].stufe == 1
		var t := 0.0; var halt := {fahrt = 0.5, km = 0.001}
		while t < 1200.0 and not signale.any(func(q): return q[0] == "defekt"): v.takt(0.5, halt); t += 0.5
		var da: bool = signale.any(func(q): return q[0] == "defekt" and q[1] == id); var rot: bool = v.anzeige().size() >= 1 and v.anzeige()[0].stufe == 2
		var w := ""; var messbar := false; var f: Dictionary = v.faktor; ruhig(); v._sagt_t = 0.0; b._controls(0.0); var wk: Dictionary = x.wirkung
		if wk.has("aus") or wk.has("kein_gas") or float(wk.get("antrieb", 1.0)) == 0.0:
			var a: float = await m_schieben(); messbar = a < 2.8 and a > 0.8 and v.liegen(); w = "kein Antrieb, Schieben %.1f km/h" % (a * 3.6)
		elif wk.has("bremse_v") and float(wk.bremse_v) == 0.0: var a: float = await m_bremsweg(true); var c: float = await m_bremsweg(false); messbar = a > float(heil.brems_v) * 2.5 and c < float(heil.brems) * 3.2; w = "vorn %.1f m (heil %.1f), beide %.1f m" % [a, heil.brems_v, c]
		elif wk.has("bremse_h"): var a: float = await m_bremsweg(false); var lose: bool = float(wk.bremse_h) == 0.0; messbar = a > float(heil.brems) * (1.06 if lose else 1.15) and a < float(heil.brems) * 3.2; w = "Bremsweg %.1f m (heil %.1f)" % [a, heil.brems]
		elif wk.has("rundlauf_v"): var a: float = await m_flattern(); messbar = a > float(heil.ei_v) + 5.0; w = "Vorderrad huepft %.1f mm (heil %.1f)" % [a, heil.ei_v]
		elif wk.has("rundlauf_h"): var a: float = await m_eiern(true); var r: float = await m_ausrollen(); messbar = (a > float(heil.ei_h) * 1.5 + 15.0 or float(wk.get("roll_h", 1.0)) >= 1.5) and r < float(heil.roll) * (0.96 if wk.has("roll_h") else 1.0); w = "Radlast schwankt %.0f N (heil %.0f), Ausrollen %.1f m/s (heil %.1f)" % [a, heil.ei_h, r, heil.roll]
		elif wk.has("daempf_v"): var a: float = await m_nachwippen(false); messbar = a > float(heil.wipp_v) * 1.25; w = "Nachwippen %.0f mm (heil %.0f)" % [a * 1000.0, float(heil.wipp_v) * 1000.0]
		elif wk.has("daempf_h"): var a: float = await m_nachwippen(true); messbar = a > float(heil.wipp_h) * 1.25; w = "Nachwippen %.0f mm (heil %.0f)" % [a * 1000.0, float(heil.wipp_h) * 1000.0]
		elif wk.has("zieht"): var a: float = await m_seitlich(); messbar = a > float(heil.seit) + 1.5; w = "nach 5 s %.1f m daneben (heil %.1f)" % [a, heil.seit]
		elif wk.has("schraeg"): var a: float = await m_kurve(); messbar = a < float(heil.kurve) - 0.03; w = "Schraeglage %.0f Grad (heil %.0f)" % [rad_to_deg(a), rad_to_deg(heil.kurve)]
		elif wk.has("grip_h"): messbar = b.wr.haft < 0.9; w = "Haftung hinten %.2f" % b.wr.haft
		elif wk.has("licht"): await sim(0.3); messbar = not b.st.headlight; w = "Scheinwerfer aus"
		elif wk.has("ruecklicht"): await sim(0.3); messbar = v._heck_aus; w = "Ruecklicht aus"
		elif x.get("weg", false): messbar = str(V.katalogteil(game.config().parts[s]).visual) == "ohne"; w = "Teil fehlt am Moped"
		elif wk.has("kein_hebel"): messbar = b._f_hebel == 0.0 and b.motor.schalt_x > 2.0; w = "Schaltzeit x %.1f, Hebel tot" % b.motor.schalt_x
		else: var a: float = await m_anzug(); messbar = a < float(heil.anzug) * 0.965; w = "nach 7 s %.1f km/h (heil %.1f)" % [a * 3.6, float(heil.anzug) * 3.6]
		v.sperre = false; var rest: bool = v._f.liste.size() == 1
		var geht: bool = x.notreparatur.get("geht", true); var gf: bool = v.notreparatur(id) and v.defekte()[0].stufe == "geflickt" and v.fahrbereit() if geht else not v.notreparatur(id) and v.liegen() and v.aktion().is_empty(); if x.get("weg", false): gf = gf and str(V.katalogteil(game.config().parts[s]).visual) != "ohne"
		var km := 0.0; while km < 200.0 and v.defekte().size() > 0 and v.defekte()[0].stufe == "geflickt": v.takt(0.5, {km = 0.25}); km += 0.25
		var wieder: bool = v.defekte().size() == 1 and v.defekte()[0].stufe == "defekt"; ok("%s: Notlauf reicht nach Hause" % id, not geht or km >= 7.9, "%.0f km" % km)
		game.state.money = 5000; var k: int = v.kosten(s, "werkstatt"); var ks: int = v.kosten(s, "selbst"); var selbst: bool = v.reparieren(s, "selbst"); var hz: float = v.zustand(s); if not selbst: v.reparieren(s, "werkstatt")
		var geheilt: bool = v.defekte().is_empty() and (hz > 0.9 or float(x.reparatur.teil) <= 0.0 and hz >= 0.6) or not selbst and v.zustand(s) == 1.0 and v.defekte().is_empty(); var echt: bool = game.config().parts[s] == game.stock_config("s51").parts[s]
		ok("%-15s" % id, warn and toast and gelb and da and rot and messbar and rest and gf and wieder and geheilt and echt and selbst == bool(x.reparatur.selbst) and k > 0 and k >= ks, "Warnung %.0f s vorher · %s · geflickt %.0f km · selbst %s €, Werkstatt %d €%s" % [t, w, km, str(ks) if x.reparatur.selbst else "-", k, "" if warn and toast and gelb and da and rot and messbar and rest and gf and wieder and geheilt and echt else "   %s" % [[warn, toast, gelb, da, rot, messbar, rest, gf, wieder, geheilt, echt]]])

func t_flicken() -> void:
	await frisch(); ruhig(); v.bestrafe("kette_riss"); ok("Kette ab: kein Antrieb, Motor dreht frei", v.liegen())
	await sim(1.0, {gas = 1.0}); ok("Drehzahl steigt ohne Vortrieb", b.st.rpm > 4500.0 and b.st.speed < 3.0, "%.0f 1/min bei %.1f km/h" % [b.st.rpm, b.st.speed * 3.6])
	b.teleport(Vector3.ZERO, 0.0); await sim(0.4); var a: Dictionary = v.aktion(); ok("Hinweis fuers HUD", a.get("id", "") == "kette_riss" and str(a.taste) != "", "%s" % [a])
	await sim(11.0, {flicken = true}); ok("Halb fertig", v.fortschritt > 0.4 and v.fortschritt < 0.6, "%.2f" % v.fortschritt); await sim(0.5); ok("Kurz loslassen wirft einen nicht zurueck", v.fortschritt > 0.4)
	await sim(float(a.sekunden) * 0.6 + 0.6, {flicken = true}); ok("Halten flickt die Kette", v.defekte()[0].stufe == "geflickt" and v.fahrbereit(), "Rest %.0f km" % v.defekte()[0].rest)
	await sim(5.0, {gas = 1.0}); ok("Notlauf: faehrt wieder, aber lahm", b.st.speed > 4.0 and v.faktor.leistung < 0.65, "%.0f km/h" % (b.st.speed * 3.6))
	for e: Dictionary in v._f.liste: e.stufe = 2
	v._rechne(); await sim(1.0, {gas = 0.5, flicken = true}); ok("Im Fahren wird nicht geflickt", v.fortschritt == 0.0 or b.st.speed < 0.8)
	var km := []; for i in 8: v.notreparatur("kette_riss"); km.append(v._f.liste[0].rest); v._f.liste[0].stufe = 2
	ok("Haelt jedes Mal kuerzer, aber immer bis nach Hause (8 km)", km[0] > km[3] and km.min() >= 7.99, "%s" % [km.map(func(x): return snappedf(x, 0.1))])

func t_reparieren() -> void:
	await frisch("s51", [], 100); ruhig(); v.bestrafe("kupplung_belag"); var ks: int = v.kosten("kupplung", "selbst"); var kw: int = v.kosten("kupplung", "werkstatt")
	ok("Selbst ist billiger als machen lassen", ks > 0 and ks < kw, "%d / %d €" % [ks, kw]); v.rabatt = 0.3; ok("Rabatt der Spaetschicht wirkt", v.kosten("kupplung", "werkstatt") < kw, "%d €" % v.kosten("kupplung", "werkstatt")); v.rabatt = 0.0
	ok("Kaputt kostet das volle neue Teil", ks >= v.preis_ersatzteil("kupplung") and v.braucht_teil("kupplung")); ok("Selbst eingebaut und bezahlt", v.reparieren("kupplung", "selbst") and game.state.money == 100 - ks and v.zustand("kupplung") == 1.0 and v.defekte().is_empty()); ok("Das alte Teil liegt in der Schrottkiste", v.schrott().n == 1 and v.schrott().wert > 0, str(v.schrott()))
	v.bestrafe("ziehkeil"); game.state.money = 50; ok("Getriebe geht nicht selbst", not v.reparieren("getriebe", "selbst") and not v.selbst_moeglich("getriebe") and v.defekte().size() == 1)
	game.state.money = 1000; ok("Werkstatt macht das Getriebe", v.reparieren("getriebe", "werkstatt") and v.defekte().is_empty() and v.zustand("getriebe") == 1.0); ok("Kleiner Bonus nach der Werkstatt", v.faktor.leistung > 1.0, "x %.3f" % v.faktor.leistung)
	v._f.gut = 0.4; v.takt(0.5, {km = 0.5}); ok("Bonus haelt nur eine Weile", v.faktor.leistung <= 1.0)
	ok("Heiles Teil kostet nichts", v.kosten("tacho", "werkstatt") == 0 and not v.reparieren("tacho")); v.bestrafe("reifen_glatt"); game.state.money = 200
	var vorher: int = v.preis_ersatzteil("reifen"); ok("Ersatzteil kaufen", v.teil_kaufen("reifen") and v.ersatzteile("reifen") == 1 and game.state.money == 200 - vorher);      # Preis vorher merken: Ist nur ein Stueck kaputt, kostet es nur das; ein zweites auf Vorrat kostet das ganze Teil
	var g: int = game.state.money
	ok("Mit eigenem Teil ist der Einbau kostenlos", v.kosten("reifen", "selbst") == 0 and v.reparieren("reifen", "selbst") and game.state.money == g and v.ersatzteile("reifen") == 0)
	v.bestrafe("kette_lang"); v._conf.zustand.kette = 0.5; ok("Kette spannen braucht kein neues Teil, macht sie aber nicht neu", not v.braucht_teil("kette") and v.kosten("kette", "selbst") <= 5 and v.reparieren("kette", "selbst") and v.defekte().is_empty() and v.zustand("kette") < 0.95, "Zustand %.2f" % v.zustand("kette")); v._conf.zustand.kette = 1.0
	v.bestrafe("bremsbelag", 1); var fr: int = v.kosten("bremsen", "werkstatt"); v._breche(v._f.liste[0]); ok("Wer bei der Warnung kommt, zahlt weniger", fr < v.kosten("bremsen", "werkstatt"), "%d statt %d €" % [fr, v.kosten("bremsen", "werkstatt")])
	v.bestrafe("birne_vorn"); v.bestrafe("kruemmer_lose"); game.state.money = 1000; var su: int = v.kosten_alles(); ok("Alles auf einmal", su > 0 and v.reparieren_alles() and v.defekte().is_empty() and game.state.money == 1000 - su, "%d €" % su)
	ok("Liste fuer die Werkstatt", v.teile().size() == V.daten().teile.keys().filter(func(x: String) -> bool: return V.hat_slot("s51", x)).size() and v.teile()[0].has("werkstatt") and v.teile()[0].has("braucht_teil"))
	v._conf.zustand.reifen = 0.5; ok("Muede: neues Teil, das alte wird angerechnet", v.kosten("reifen", "selbst") == roundi(v._preis("reifen") * 0.5) and v.reparieren("reifen") and v.zustand("reifen") == 1.0)
	v.bestrafe("kolben_fresser"); game.state.money = 1000; ok("Kolbenfresser: Kolben und Zylinder neu", v.liegen() and v.kosten("kolben", "selbst") > v.preis_ersatzteil("kolben") + v.preis_ersatzteil("zylinder") - 5 and v.reparieren("kolben", "selbst") and v.fahrbereit() and v.zustand("zylinder") == 1.0, "%d €" % (1000 - game.state.money))

func t_speichern() -> void:
	await frisch(); ruhig(); v.bestrafe("kerze_veroelt"); v.bestrafe("kennzeichen_ab"); v.bestrafe("gabel_undicht", 1); v.notreparatur("kerze_veroelt"); v._conf.zustand.reifen = 0.61; v._rechne()
	var vor: Array = v.defekte().map(func(d): return [d.id, d.stufe, snappedf(d.rest, 0.01)]); var fa: Dictionary = v.faktor.duplicate(); var text := JSON.stringify(game.state)
	await frisch(); ok("Dazwischen ist alles heil", v.defekte().is_empty()); game.state = JSON.parse_string(text); b.setup(game.config()); v.sperre = true; await sim(0.3)
	var nach: Array = v.defekte().map(func(d): return [d.id, d.stufe, snappedf(d.rest, 0.01)]); ok("Laden bringt dieselben Defekte zurueck", vor == nach, "%s / %s" % [vor, nach])
	var gl := true; for k: String in fa: if absf(float(fa[k]) - float(v.faktor[k])) > 1e-4: gl = false
	ok("Wirkung und Zustand wie vorher", gl and absf(v.zustand("reifen") - 0.61) < 0.001 and V.zustand_von("s51", "reifen") < 0.62); ok("Kennzeichen bleibt weg", V.katalogteil(game.config().parts.kennzeichen).visual == "ohne")
	game.state.money = 500; v.reparieren("kennzeichen", "selbst"); ok("Repariert: Kennzeichen wieder dran", game.config().parts.kennzeichen == game.stock_config("s51").parts.kennzeichen)

func t_wechsel() -> void:
	await frisch(); ruhig(); game.state.bikes.schwalbe = game.stock_config("schwalbe"); v.bestrafe("kette_lang"); game.state.current = "schwalbe"; b.setup(game.config()); await sim(0.3)
	ok("Schwalbe ist heil", v.moped == "schwalbe" and v.defekte().is_empty() and b.motor.springt == 0.0); v.bestrafe("daempfer_weich"); ok("S51 aus der Ferne lesbar", v.defekte("s51").size() == 1 and v.zustand("kette", "s51") < 0.7 and v.kosten("kette", "werkstatt", "s51") > 0)
	game.state.current = "s51"; b.setup(game.config()); await sim(0.3); ok("Zurueck auf der S51: Kette noch kaputt, Daempfer heil", v.defekte().size() == 1 and v.defekte()[0].id == "kette_lang" and v.faktor.daempf_h == 1.0 and b.motor.springt > 0.0)
	game.state.money = 500; ok("Anderes Moped reparieren", v.reparieren("daempfer", "werkstatt", "schwalbe") and v.defekte("schwalbe").is_empty() and v.defekte().size() == 1)
	for bk: String in game.catalog.bikes: await frisch(bk); if v.moped != bk or not v.defekte().is_empty(): ok("Moped " + bk, false)
	ok("Alle %d Mopeds" % game.catalog.bikes.size(), true)

func t_alt() -> void:
	await frisch(); var alt := {version = 1, money = 40, current = "s51", bikes = {s51 = {bike = "s51", parts = {zylinder = "zyl_stock", kolben = "kol_stock"}, colors = {lack = "#7a1f1c"}}}}
	game.state = JSON.parse_string(JSON.stringify(alt)); b.setup(game.config()); await sim(0.3); ok("Alter Spielstand: alles 1.0, nichts kaputt", v.defekte().is_empty() and V.daten().teile.keys().all(func(s): return v.zustand(s) > 0.999) and v.faktor == V.NEUTRAL)
	game.state.bikes.s51.pannen = {v = 1, last = {}, liste = [{id = "gibts_nicht", stufe = 2}, 5, {id = "kerze_veroelt", stufe = 2, rest = 0, start = 1}], saat = 3}; b.setup(game.config()); v._conf = {}; await sim(0.3)
	for k in ["km", "ruhe"]: ok("Kaputte Eintraege stoeren nicht (%s)" % k, v._f.has(k))
	ok("Nur der gueltige Defekt bleibt", v.defekte().size() == 1)
	for i in 20: v.takt(0.5, {km = 0.1, fahrt = 5.0})
	game.state = {}; await sim(0.3); ok("Leerer Spielstand: ruht", v.defekte().is_empty() and v.faktor == V.NEUTRAL)

## Geliehene Mopeds: fahren heil, nutzen nichts ab, und das eigene bleibt so kaputt, wie es war
func t_leihe() -> void:
	await frisch(); v.bestrafe("kette_lang"); await sim(0.3); var vorher := JSON.stringify([game.state.bikes.s51.pannen.liste, game.state.bikes.s51.zustand])
	var c: Dictionary = game.stock_config("s51"); c.leihe = true; b.setup(c); await sim(2.0, {gas = 1.0})
	ok("Leihmoped faehrt heil", b.motor.springt == 0.0 and b.wf.haft == b.p.haft_v and v.defekte().is_empty() and v.anzeige().is_empty() and v.aktion().is_empty())
	v._sturz(20.0, b.global_position); ok("Eigenes Moped unveraendert", JSON.stringify([game.state.bikes.s51.pannen.liste, game.state.bikes.s51.zustand]) == vorher)
	b.setup(game.config()); await sim(0.3); ok("Wieder auf dem eigenen: Defekt noch da", v.defekte().size() == 1 and b.motor.springt > 0.0)
	b.set_remote(true); ok("Fremde Mopeds haben keinen Verschleiss", b.verschleiss == null); await process_frame; b.set_remote(false); b.setup(game.config()); v = b.verschleiss; v.immer = true; horche(); ok("Danach wieder da", v != null and v.is_in_group("verschleiss"))

## Kupplung schnalzen lassen und Gaenge ohne Kupplung: zaehlt fuer Kupplung, Kette und Getriebe
func t_knallen() -> void:
	await frisch(); v._f.last = v._f.last.duplicate(); V.pflege_seite = true; for k: String in v._f.pflege: v._f.pflege[k] = 1.5
	v._pflege_cache.clear(); var vor: Dictionary = v._f.last.duplicate(); var schlag := [0.0]
	for i in 6:
		await sim(0.7, {gas = 1.0, kupplung = 1.0}, func(): schlag[0] += b.motor.knall_neu; v._quaal = 9.0); await sim(0.6, {gas = 1.0}, func(): schlag[0] += b.motor.knall_neu); await sim(0.6, {bremse = 1.0})
	var je := func(id: String) -> float: return (float(v._f.last[id]) - float(vor[id])) / maxf(schlag[0], 0.01)
	ok("Wer nur noch schnalzt: das kostet Kupplung und Kette", schlag[0] > 1.0 and je.call("kupplung_belag") > 0.002 and je.call("kette_lang") > 0.002, "%.1f Schlaege, Belag %.4f, Kette %.4f je Schlag" % [schlag[0], je.call("kupplung_belag"), je.call("kette_lang")])
	await frisch(); vor = v._f.last.duplicate(); for i in 40: v.takt(60.0, {fahrt = 60.0, km = 0.5, knallen = 1.5, wheelie = 0.1})
	ok("40 Schlaege in 40 Minuten kosten fast nichts", float(v._f.last.kupplung_belag) - float(vor.kupplung_belag) < 0.05 and signale.is_empty(), "Belag %.1f %%" % ((float(v._f.last.kupplung_belag) - float(vor.kupplung_belag)) * 100.0))      # 0.2.2: Schaden zaehlt erst beim Uebertreiben

func t_festsitzen() -> void:
	for x: Dictionary in V.daten().defekte:
		if not x.get("liegenbleiber", false): continue
		if not V._passt(x, "s51"): continue
		await frisch("s51", [], 0); game.state.anschreiben = V.KREDIT; ruhig(); v.bestrafe(x.id); var s: float = await m_schieben(); b.teleport(Vector3(50, 0, 50), 0.0); await sim(0.4)
		var w: bool = v.reparieren(x.slot, "werkstatt"); if w: v.bestrafe(x.id)
		var geht: bool = x.notreparatur.get("geht", true); var n: bool = v.notreparatur(x.id); ok("%s ohne einen Cent" % x.id, s > 0.8 and w and (n and v.fahrbereit() if geht else v.abschleppen()), "Schieben %.1f km/h, Werkstatt schreibt an (%d €), %s" % [s * 3.6, v.schulden(), "Flicken geht" if geht else "Abschleppen geht"])
	await frisch("s51", [], 0); ruhig(); v.bestrafe("kette_riss"); b.teleport(Vector3(900, 0, -300), 0.0); await sim(0.4); var k: int = v.kosten_abschleppen(); var g: bool = v.abschleppen(); await sim(0.4); var o: Vector3 = v.ort_werkstatt()
	ok("Abschleppen auf Pump", g and v.schulden() == k and Vector2(b.global_position.x - o.x, b.global_position.z - o.z).length() < 1.5, "%d €, Moped steht bei %.0f, %.0f" % [k, b.global_position.x, b.global_position.z])
	game.add_money(100); await process_frame; await process_frame; ok("Von Einnahmen geht ein Teil auf die Serviette", v.schulden() == k - 25 or v.schulden() == 0, "noch %d €, Konto %d €" % [v.schulden(), game.state.money]); game.add_money(400); await process_frame; await process_frame; ok("Schulden sind weg", v.schulden() == 0 and game.state.money == 500 - k)
	ev.wanted_changed.emit(2); ok("Bei Verfolgung kommt kein Transporter", not v.abschleppen()); ev.wanted_changed.emit(0)
	v.bestrafe("birne_vorn"); game.state.money = 0; game.state.anschreiben = V.KREDIT; ok("Volle Serviette: Kleinkram muss warten", not v.reparieren("scheinwerfer", "werkstatt")); game.state.anschreiben = 0

func t_bremsen() -> void:
	var beide := 0; var wurf := RandomNumberGenerator.new(); wurf.seed = 3
	await frisch(); game.settings.verschleiss = "realistisch"
	for i in 6000:
		v.takt(0.5, {fahrt = 60.0, km = 2.0, bremse_v = 3.0, bremse_h = 3.0, holper = 2.0, landung = 1.0, ruetteln = 3.0, burnout = 1.0})
		if v.faktor.bremse_v < 0.35 and v.faktor.bremse_h < 0.35: beide += 1
		if wurf.randf() < 0.1: for d: Dictionary in v.defekte(): if wurf.randf() < 0.5: v.notreparatur(d.id)
		if wurf.randf() < 0.03: v._heile(v._conf, "bremsen", 1.0); v._rechne()
	ok("6000 harte Bremsungen: nie beide Bremsen weg", beide == 0); game.settings.verschleiss = "normal"

func t_auftrag() -> void:
	await frisch(); ev.mission_started.emit({}); v.bestrafe("kerze_bruecke", 1)
	for i in 300: v.takt(0.5, {fahrt = 1.0})
	ok("Im Auftrag bleibt man nicht liegen", v.defekte()[0].stufe == "warnung"); ev.mission_ended.emit({}, true)
	for i in 400: v.takt(0.5, {fahrt = 1.0})                              # bestrafe(id, 1) legt eine frische Warnung an, die laeuft erst ab
	ok("Danach schon", v.defekte()[0].stufe == "defekt"); await frisch(); v._f.zeit = 0.0
	for i in 2390: v.takt(0.5, {fahrt = 0.5, km = 0.006, vollgas = 1.0, landung = 0.3, hitze = 0.1, burnout = 0.2}); if i == 1190: ok("Die ersten 10 Minuten geht nichts kaputt, auch bei Vollgas und Burnouts", v.defekte().is_empty() and signale.is_empty(), "%.1f min" % (v._f.zeit / 60.0)); break
	v.sturz(17.0); ok("Harter Einschlag in den ersten 10 Minuten: nur Kleinkram", v.defekte().all(func(d: Dictionary) -> bool: return d.art == "sturz"), "%s" % [v.defekte().map(func(d): return d.id)])      # 0.2.2: Stuerze machen keine Pannen mehr (schaden_soll.md)
	await frisch(); v.sperre = true
	for i in 200: v.takt(0.5, {fahrt = 5.0, km = 1.0, vollgas = 1.0})
	ok("sperre haelt alles auf", v.defekte().is_empty()); v.sperre = false

## Benzin und Pannen melden nie gleichzeitig (0.2.2, Kollege tanken): auf Reserve und leer faengt nichts Neues an, danach geht es normal weiter
func _benzin(x: float, res := false) -> void:
	if b.tank: b.tank.inhalt = x; b.tank.reserve = res; b.tank._warn = res
	b.st.tank = x; b.st.reserve = res
func t_tank() -> void:
	await frisch(); v._f.zeit = 9999.0; v._f.ruhe = 0.0; var u := {fahrt = 0.5, km = 0.006, vollgas = 0.5, begrenzer = 0.5, hitze = 0.4, burnout = 0.5, bremse_v = 2.0, bremse_h = 2.0}
	_benzin(0.14, true); v.bestrafe("kerze_bruecke", 1); v.bestrafe("kette_riss", 2); v.notreparatur("kette_riss"); ok("Panne gemeldet: der Tank wartet", v.redet()); signale.clear(); rufe.clear()
	for i in 2400: v.takt(0.5, u)
	ok("20 min Quaelen auf Reserve: keine neue Panne, nichts geht wieder auf", signale.is_empty() and rufe.is_empty() and v.defekte().size() == 2, "%s %s" % [signale.map(func(s): return s[1]), rufe.map(func(s): return s[0])])
	await frisch(); ruhig(); v.bestrafe("auspuff_halter", 2); await sim(1.0); ok("Schaden, Tank voll: F flickt", v.aktion().get("id", "") == "auspuff_halter"); _benzin(0.0, true); await sim(1.0); ok("Tank leer: die Taste gehoert dem Benzin", v.aktion().is_empty() and not v.liegen())
	v.bestrafe("kette_riss", 2); await sim(1.0); ok("Tank leer und Kette gerissen: erst flicken", v.aktion().get("id", "") == "kette_riss" and v.liegen())
	await frisch(); v._f.zeit = 9999.0; v._f.ruhe = 0.0; signale.clear(); _benzin(1.0)
	for i in 2400: v.takt(0.5, u)
	ok("Vollgetankt: es geht normal weiter", not signale.is_empty()); await frisch(); await sim(13.0); ok("Nach 12 s darf der Tank reden", not v.redet()); v.bestrafe("kette_riss", 2); await sim(13.0); ok("Liegt mit gerissener Kette: der Tank wartet weiter", v.redet() and v.liegen())
	if b.tank:                                                          # Ende zu Ende: beim Fahren kommt die Reserve kurz nach einer Panne. Beide Meldungen muessen nacheinander kommen
		await frisch(); b.teleport(Vector3.ZERO, 0.0); await sim(2.0, {gas = 0.5}); _benzin(0.1502); rufe.clear(); v.bestrafe("auspuff_halter", 2); var wann := [-1.0, 0.0]
		await sim(30.0, {gas = 0.5}, func() -> void:
			wann[1] += TICK
			if wann[0] < 0.0 and rufe.any(func(q): return q[0] == "Reserve"): wann[0] = wann[1])
		ok("Reserve wartet, bis die Panne gelesen ist", rufe.any(func(q): return q[0] == "Reserve") and wann[0] >= 11.0, "nach %.1f s %s" % [wann[0], rufe.map(func(q): return q[0])])
	_benzin(1.0)

## Kurzer Durchlauf je Moped: jede Panne, die es haben kann, wird angekuendigt, verstaendlich gemeldet, laesst sich flicken oder abschleppen und mit einem neuen Teil heilen
func t_mopeds() -> void:
	for bk: String in game.catalog.bikes:
		await frisch(bk); if v.moped != bk: ok(bk, false, "nicht gebunden"); continue
		var schlecht := []; var n := 0; var teuer := 0; var teuer_id := ""; var schlepp := 0
		for x: Dictionary in v._meine.duplicate():
			v._f.liste = []; v._f.weg = {}; v._f.ersatz = {}; v._conf.zustand = {}; v._rechne(); rufe.clear(); game.state.money = 5000; game.state.anschreiben = 0; n += 1
			if x.get("art", "") == "sturz": continue
			if not v.bestrafe(x.id, 1): schlecht.append(x.id + " geht nicht"); continue
			v._breche(v._f.liste.back()); var d: Dictionary = v.defekte().filter(func(q): return q.id == x.id)[0]
			if rufe.size() < 2 or rufe.any(func(q): return str(q[0]).length() < 4 or str(q[1]).length() < 12 or str(q[1]).length() > 190): schlecht.append("%s Text %s" % [x.id, rufe.map(func(q): return str(q[0]).length() * 1000 + str(q[1]).length())])
			if args.has("texte") and (args.texte == "alle" or bk == args.texte): print("      %s | %s | %s" % [x.id, " / ".join(rufe.map(func(q): return "%s: %s" % [q[0], q[1]])), d.flicken if d.geht else "(abschleppen)"])
			if not d.geht: schlepp += 1
			elif not v.notreparatur(x.id) or v.liegen(): schlecht.append(x.id + " liegt trotz Flicken")
			var wer := "selbst" if v.selbst_moeglich(x.slot) else "werkstatt"; var k: int = v.kosten(x.slot, wer); if k > teuer: teuer = k; teuer_id = x.id      # Kurbelwelle, Getriebe und Akkuzellen macht nur die Werkstatt
			if v.angebote(x.slot).size() < 2 and v.braucht_teil(x.slot): schlecht.append(x.id + " kein Teil im Laden")
			if not v.reparieren(x.slot, wer) or v.defekte().any(func(q): return q.id == x.id) or v.liegen(): schlecht.append(x.id + " heilt nicht")
		ok(bk, schlecht.is_empty(), "%d Schaeden, %d nur mit Abschleppen, teuerster %s %d Euro %s" % [n, schlepp, teuer_id, teuer, schlecht])

func t_sturz() -> void:
	# Stuerze sind keine Pannen mehr: Kleinkram, alles faehrt weiter. Nur ein harter Einschlag trifft EIN groesseres Teil, danach ist Schonzeit
	await frisch(); var kl := {}
	for i in 60: v.sturz(1.5 + i % 9, 1.0 if i % 2 else -1.0); for d: Dictionary in v.defekte(): kl[d.id] = true
	ok("60 leichte und mittlere Stuerze: nur Spiegel und Blinker", kl.keys().all(func(x: String) -> bool: return x in ["spiegel_ab", "blinker_ab"]) and v.fahrbereit(), str(kl.keys())); ok("Keine Meldung, kein Zeichen im Bild, nichts zu flicken", rufe.is_empty() and v.anzeige().is_empty() and v.aktion().is_empty(), str(rufe))
	ok("Der Motor merkt nichts davon", v.faktor.leistung == 1.0 and v.zustand("kolben") > 0.99 and v.zustand("zylinder") > 0.99 and v.zustand("kurbelwelle") > 0.99); var k0: float = v.krumm(); var z0: float = absf(v.faktor.zieht); v.aufgehoben()
	ok("Aufheben biegt den Lenker grob gerade", k0 > 0.2 and v.krumm() == 0.0 and absf(v.faktor.zieht) < 0.05, "krumm %.2f, zieht %.2f -> %.3f" % [k0, z0, v.faktor.zieht])
	var ko := 0; for t: Dictionary in v.teile(): if t.schoenheit: ko += int(t.selbst)
	ok("Schoenheitsreparatur ist billig", ko > 0 and ko <= 60, "%d Euro fuer Lack, Lenker, Rasten, Spiegel, Blinker nach 60 Stuerzen" % ko)
	await frisch(); for i in 15: v.sturz(16.0, 1.0); v.takt(1.0, {fahrt = 56.0})
	var g: Array = v.defekte().filter(func(d: Dictionary) -> bool: return d.art != "sturz"); ok("15 harte Einschlaege in 14 Minuten: hoechstens ein groesseres Teil", g.size() == 1 and v.fahrbereit() or g.size() == 1 and v.notreparatur(g[0].id) and v.fahrbereit(), str(g.map(func(d: Dictionary) -> String: return d.id)))
	var arten := {}; for i in 60: await frisch("s51" if i % 2 else "ninja"); v.sturz(17.0); for d: Dictionary in v.defekte(): if d.art != "sturz": arten[d.art_id] = int(arten.get(d.art_id, 0)) + 1
	ok("Harter Einschlag trifft Rad, Gabel, Reifen oder Kuehler", arten.keys().all(func(x: String) -> bool: return x in ["felge_krumm", "gabel_krumm", "platt_v", "kuehler_leck"]) and arten.size() >= 3, str(arten))

func t_klemmer() -> void:
	await frisch(); b.klemmer = 1.0; await sim(1.6, {gas = 0.5}); ok("Erster Klemmer: Riefen, etwas weniger Kraft", v.defekte().size() == 1 and v.defekte()[0].id == "kolben_klemmer" and v.faktor.leistung > 0.88 and v.faktor.leistung < 0.96 and v.fahrbereit(), "Leistung %.2f, Zustand %.2f" % [v.faktor.leistung, v.zustand("kolben")])
	b.klemmer = 1.0; await sim(1.6, {gas = 0.5}); ok("Zweiter Klemmer: noch schwaecher, faehrt weiter", v.faktor.leistung < 0.88 and v.fahrbereit(), "Leistung %.2f" % v.faktor.leistung); var n := 2
	while v.fahrbereit() and n < 8: b.klemmer = 0.5; await sim(1.0, {gas = 0.5}); n += 1
	ok("Nach 4 bis 5 Klemmern ist der Kolben fest", n in [4, 5] and v.liegen() and v.defekte().any(func(d: Dictionary) -> bool: return d.id in ["kolben_fresser", "kolben_loch"]), "nach %d: %s" % [n, v.defekte().map(func(d: Dictionary) -> String: return d.id)])
	ok("Am Strassenrand nichts zu machen, der Text sagt was hilft", v.aktion().is_empty() and str(rufe[-1][1]).contains("abschleppen") or rufe.any(func(q: Array) -> bool: return str(q[1]).contains("abschleppen")))
	game.state.money = 1000; ok("Neuer Kolben und Zylinder: wieder volle Kraft, bis auf die 3 % vor dem Einfahren (0.2.3)", v.reparieren("kolben", "selbst") and v.faktor.leistung >= 0.965 and v.defekte().is_empty() and not v.einfahren().is_empty(), "%.3f" % v.faktor.leistung)
	for bk: String in ["beta", "ninja", "r125", "jet", "eride"]:
		await frisch(bk); n = 0
		while v.fahrbereit() and n < 9: b.klemmer = 0.4; await sim(0.8, {gas = 0.3}); n += 1
		ok("%s: nach %d Mal ist Schluss" % [bk, n], v.liegen() and n >= 3 and n <= 6, str(v.defekte().map(func(d: Dictionary) -> String: return d.id)))

## Schaden durch Fahrweise zaehlt erst, wenn es jemand uebertreibt
func t_uebertreiben() -> void:
	await frisch(); for i in 3600: v.takt(1.0, {fahrt = 1.0, km = 0.013, vollgas = 0.012, burnout = 0.17 if i % 600 < 2 else 0.0, wheelie = 0.004, knallen = 0.4 if i % 120 == 0 else 0.0, landung = 0.5 if i % 700 == 0 else 0.0})
	ok("Eine Stunde flott mit Wheelies und kurzen Burnouts: keine Warnung", signale.is_empty(), str(signale.map(func(q: Array) -> String: return q[1])))
	await frisch(); var t := 0.0
	while signale.is_empty() and t < 3600.0: v.takt(1.0, {fahrt = 1.0, km = 0.002, burnout = 0.0167, begrenzer = 0.0167, hitze = 0.01}); t += 1.0
	ok("Dauerburnout im Begrenzer: Warnung nach Minuten", t > 60.0 and t < 900.0, "%.0f s: %s" % [t, signale.map(func(q: Array) -> String: return q[1])]); var t1 := t
	while signale.size() < 2 and t < 3600.0: v.takt(1.0, {fahrt = 1.0, km = 0.002, burnout = 0.0167, begrenzer = 0.0167}); t += 1.0
	ok("Von der Warnung bis zur Panne mindestens 30 s", t - t1 >= 30.0, "%.0f s" % (t - t1)); var t2 := t; var n := signale.size()
	while signale.size() == n and t < 9000.0: v.takt(1.0, {fahrt = 1.0, km = 0.002, burnout = 0.0167, begrenzer = 0.0167}); t += 1.0
	ok("Danach mindestens 10 Minuten Ruhe", t - t1 >= 480.0, "naechste Warnung nach %.0f s (seit der Panne %.0f s)" % [t - t1, t - t2])

## Wer im Serienmoped nur Gas haelt, uebertreibt nicht (Fund 27.12.: Die Jetforce haengt mit 45 km/h von Haus aus dauernd im Begrenzer, das zaehlte als Quaelen: 1,8 bis 3,6 Pannen je Stunde statt 0,2 bis 0,4)
## Punkte bis 0,3 sind erlaubt: Die E Ride sammelt bei Endtempo 109 km/h etwas ueber "drehzahl" (0,22 je Minute), das klingt ab, sobald sie langsamer wird. Vor der Reparatur hatte die Jetforce hier 0,5
func t_vollgas() -> void:
	var fahre := func(bk: String, teile: Array) -> Dictionary:
		await frisch(bk, teile); ruhig(); v.set_physics_process(false); var o := {begrenzer = 0.0, haengt = 0.0, quaal = 0.0}; var t := [0.0]; v._quaal = 0.0
		await sim(60.0, {gas = 1.0}, func():
			t[0] += TICK; if b.motor.limiter: o.haengt += TICK / 60.0
			if t[0] >= 0.1: var u: Dictionary = v._messen(t[0]); v.takt(t[0], u); t[0] = 0.0; o.begrenzer += float(u.get("begrenzer", 0.0)); o.quaal = maxf(o.quaal, v._quaal))
		v.set_physics_process(true); return o
	for bk: String in game.catalog.bikes:
		var o: Dictionary = await fahre.call(bk, []); ok("%s Serie, eine Minute Vollgas: kein Uebertreiben" % bk, o.quaal < 0.3 and o.begrenzer < 0.02, "im Begrenzer %.2f min, gezaehlt %.2f, Punkte %.2f" % [o.haengt, o.begrenzer, o.quaal])
		if bk == "jet": ok("jet: Sie haengt dabei wirklich im Begrenzer", o.haengt > 0.2, "%.2f min" % o.haengt)
	var z: Dictionary = await fahre.call("s51", ["zyl_60"]); ok("S51 mit 60er und kurzer Uebersetzung: der Begrenzer zaehlt weiter", z.begrenzer > 0.15 and absf(z.begrenzer - z.haengt) < 0.05, "im Begrenzer %.2f min, gezaehlt %.2f" % [z.haengt, z.begrenzer])

func t_pflege() -> void:
	for bk: String in game.catalog.bikes: await frisch(bk); var l: Array = v.pflege().map(func(x: Dictionary) -> String: return x.id); ok("Pflege " + bk, l.size() >= 4 and (not bk in ["ninja", "r125"] or "oel" in l and "wasser" in l) and (bk != "eride" or not "kerze" in l) and (bk != "jet" or "riemen" in l and not "kette" in l), str(l))
	await frisch(); for i in 1200: v._pflege_takt(30.0)
	ok("Ohne Pflegeseite in der Garage wird nichts ueberfaellig", v.pflege().all(func(x: Dictionary) -> bool: return x.stand < 2) and v.pflege_satz() == ""); V.pflege_seite = true; await frisch(); V.pflege_seite = true
	for i in 240: v._pflege_takt(30.0)
	ok("Nach 2 h ist alles gut", v.pflege().all(func(x: Dictionary) -> bool: return x.stand == 0)); for i in 90: v._pflege_takt(30.0)
	ok("Nach knapp 3 h: Bald dran", v.pflege().all(func(x: Dictionary) -> bool: return x.wort == "Bald dran"), str(v.pflege()[0].anteil)); for i in 120: v._pflege_takt(30.0)
	ok("Nach fast 4 h: Ueberfaellig, ein Satz zur Heimkehr", v.pflege().all(func(x: Dictionary) -> bool: return x.wort == "Überfällig") and v.pflege_satz() != "" and v.faktor.leistung == 1.0, v.pflege_satz()); for i in 260: v._pflege_takt(30.0)
	ok("Nach 6 h spuert man es", v.faktor.leistung < 0.99 and v.faktor.bremse_v < 0.98 and v.defekte().is_empty(), "Leistung %.2f, Bremse %.2f" % [v.faktor.leistung, v.faktor.bremse_v]); v._warne(v.def("kette_lang"))
	var n0: int = v.mittel("kettenspray"); ok("Kette schmieren: Mittel wird weniger, Warnung ist weg, alles gut", v.pflegen("kette") and v.mittel("kettenspray") == n0 - 1 and v.defekte().is_empty() and v.pflege()[0].wort == "Gut"); game.state.mittel.reiniger = 0
	ok("Ohne Mittel geht es nicht", not v.pflegen("filter")); game.state.money = 20; ok("Mittel kaufen", v.mittel_kaufen("reiniger") and game.state.money == 14 and v.pflegen("filter")); var t := JSON.stringify(game.state); game.state = JSON.parse_string(t); b.setup(game.config()); await sim(0.3); ok("Pflege wird gespeichert", v.pflege()[0].stand == 0 and v.pflege().any(func(x: Dictionary) -> bool: return x.stand == 2)); V.pflege_seite = false

func t_kaufen() -> void:
	await frisch("s51", [], 500); v.bestrafe("reifen_glatt"); var l: Array = v.angebote("reifen"); ok("Vier Angebote, guenstig bis besser", l.size() == 4 and l[1].preis < l[2].preis and l[2].preis < l[3].preis and l[1].haltbar < 1.0 and l[3].haltbar > 1.0, str(l.map(func(x: Dictionary) -> String: return "%s %d" % [x.name, x.preis])))
	v.notreparatur("reifen_glatt"); ok("Geflickt ist nicht repariert", v.braucht_teil("reifen") and v.defekte().size() == 1); ok("Guenstiger Reifen", v.teil_kaufen("reifen", "", "guenstig") and v.reparieren("reifen", "selbst") and v.zustand("reifen") == 1.0 and absf(v._haltbar("reifen") - 0.6 * V.haltbarkeit(game.config().parts.reifen)) < 0.001, "haelt x %.2f" % v._haltbar("reifen"))
	v.bestrafe("kette_riss"); game.state.money = 0; ok("Ohne Geld: gebrauchtes Teil auf Kredit", not v.teil_kaufen("kette") and v.teil_kaufen("kette", "", "gebraucht") and v.reparieren("kette", "selbst") and v.fahrbereit() and absf(v.zustand("kette") - 0.6) < 0.01 and v.schulden() > 0, "%d Euro Schulden" % v.schulden())
	game.state.money = 100; ok("Schrottkiste verkaufen", v.schrott().n == 2 and v.schrott_verkaufen() > 0 and v.schrott().n == 0, "%d Euro" % game.state.money)
	ok("Balken = Rechenwert", V.haltbarkeit("ket_oring") > 2.0 and V.haltbarkeit("ket_race") < 1.0 and V.haelt_km("ket_oring") > V.haelt_km("ket_stock") * 2, "O-Ring %d km, Serie %d km, Rennkette %d km" % [V.haelt_km("ket_oring"), V.haelt_km("ket_stock"), V.haelt_km("ket_race")])

func t_teiletausch() -> void:
	await frisch(); ruhig(); v.bestrafe("reifen_glatt"); var c: Dictionary = game.config(); var alt: String = c.parts.reifen; var neu := ""
	for p: Dictionary in game.catalog.parts: if p.slot == "reifen" and "s51" in p.fits and p.id != alt: neu = p.id; break
	c.parts.reifen = neu; ev.bike_config_changed.emit(); await sim(0.3); ok("Neuer Reifen: Defekt weg, Zustand 100 %", v.defekte().is_empty() and v.zustand("reifen") > 0.999 and b.wr.haft == b.p.haft_h, neu)
	c.parts.reifen = alt; ev.bike_config_changed.emit(); await sim(0.3); ok("Der alte Reifen ist immer noch alt", v.zustand("reifen") < 0.4, "%.2f" % v.zustand("reifen"))
	game.state.jobs = {markt = {zustand = {("s51/" + neu): 0.55}}}; c.parts.reifen = neu; ev.bike_config_changed.emit(); await sim(0.3); ok("Gebrauchtteil vom Markt bringt seinen Zustand mit", absf(v.zustand("reifen") - 0.55) < 0.001 and float(v._f.last.reifen_glatt) > 0.2)
	game.state.bikes.schwalbe = game.stock_config("schwalbe"); game.state.jobs.markt.zustand["moped/schwalbe"] = 0.6; game.state.current = "schwalbe"; b.setup(game.config()); await sim(0.3); var z := 0.0; for s: String in V.daten().teile: z += v.zustand(s)
	ok("Scheunenfund ist schon muede", z / V.daten().teile.size() < 0.8, "Schnitt %.2f" % (z / V.daten().teile.size()))

func t_sprueche() -> void:
	await frisch(); game.state.spaetschicht = {entdeckt = true}; v._gesagt.clear(); var doppelt := 0; var letzte := []
	for i in 120: v._sagt_t = 0.0; v._sprich(["zuendung", "kette", "bremse", "geflickt", "reifen", "motor"][i % 6])
	for s: Array in sprueche: doppelt += int(s[1] in letzte); letzte.append(s[1]); if letzte.size() > 15: letzte.pop_front()
	ok("Keine Wiederholung innerhalb von 15 Spruechen", doppelt == 0 and sprueche.size() > 25, "%d Sprueche" % sprueche.size())
	ok("Nur die Crew redet", sprueche.all(func(s): return s[0] in ["", "Toni", "Jessi", "Olaf"])); game.state.spaetschicht = {}; sprueche.clear()
	for gruppe: String in v._d.texte: v._gesagt.clear(); v._sagt_t = 0.0; v._sprich(gruppe)
	ok("Vorher sagt das Moped selbst, was los ist, die Crew erst danach", sprueche.size() > 10 and sprueche.all(func(s): return s[0] == ""), "%d Saetze" % sprueche.size())
	var ohne: Array = v._d.texte.keys().filter(func(k): return not v._d.texte[k].any(func(t): return t[0] == "")); ok("Jede Panne hat einen sachlichen Satz ohne Person", ohne.is_empty(), str(ohne))

# --- Echte Mengen aus der Physik (Grundlage der Balance) ------------------------------------------------------------------------
func t_messung() -> void:
	for teile: Array in STUFEN.values():
		await frisch("s51", teile); ruhig(); var s := {}
		b.verschleiss.set_physics_process(false); var t := [0.0]
		var mess := func():
			v._smax_v = maxf(v._smax_v, b.wf.s); v._smax_h = maxf(v._smax_h, b.wr.s); t[0] += TICK
			if t[0] >= 0.1:
				var u: Dictionary = v._messen(t[0]); t[0] = 0.0
				for k: String in u: s[k] = float(s.get(k, 0.0)) + float(u[k])
		for i in 6: await sim(9.0, {gas = 1.0}, mess); await sim(3.0, {bremse = 1.0}, mess); await sim(1.0, {}, mess)
		var stunde := {}; for k: String in s: stunde[k] = snappedf(float(s[k]) * 3600.0 / 78.0, 0.001)
		print("   Vollgas-Bremsen-Schleife, hochgerechnet auf 1 h (%d Teile): %s" % [teile.size(), stunde]); b.verschleiss.set_physics_process(true)
	ok("Messung laeuft", true)

func t_tempo() -> void:
	await frisch(); ruhig(); var n := 3000; var t0 := Time.get_ticks_usec(); for i in n: v.takt(0.1, v._messen(0.1))
	var us := float(Time.get_ticks_usec() - t0) / n; ok("Rechenzeit", us < 400.0, "%.0f µs je Takt bei 10 Hz = %.3f ms je Sekunde" % [us, us * 0.01])

# --- Balance --------------------------------------------------------------------------------------------------------------------
const STUFEN := {serie = [], sport = ["zyl_60", "kol_sport", "ver_19", "luf_sport", "aus_sport", "kup_4", "zue_elek", "ket_verst", "rei_strasse"], ende = ["zyl_90", "kol_schmiede", "kw_renn", "ver_28", "luf_race", "aus_reso2", "krm_36", "kup_renn", "get_5r", "zue_race", "ket_race", "rei_semi", "fel_alu", "gab_usd", "dae_gas", "bre_scheibe"], murks = ["zyl_90", "kpf_plan", "ver_28", "luf_race", "aus_reso2", "krm_36", "zue_race"]}
## je Stunde Fahrzeit: brav = tuckert zur Arbeit, normal = Auftraege, Stadt und Landstrasse, irre = Wheelies, Spruenge, Burnouts, viele Stuerze
const STIL := {
	brav = {km = 33.0, vollgas = 5.0, begrenzer = 0.1, bummeln = 16.0, ruetteln = 9.0, licht = 60.0, schalten = 4.0, schalt_hart = 0.1, schleifen = 0.5, bremse_v = 5.0, bremse_h = 3.0, holper = 1.5, landung = 0.0, sturz = 0.5, stuerze = 0.4, kratzen = 0.0, dreck = 1.0, regen = 3.0, last = 0.35},
	normal = {km = 41.0, vollgas = 19.0, begrenzer = 1.6, bummeln = 8.0, ruetteln = 19.0, licht = 60.0, schalten = 8.0, schalt_hart = 0.6, schleifen = 1.2, bremse_v = 11.0, bremse_h = 6.0, holper = 7.0, landung = 1.0, sturz = 3.6, stuerze = 2.0, knallen = 10.0, kratzen = 2.0, burnout = 0.3, drift = 0.4, wheelie = 1.2, dreck = 3.0, regen = 4.0, last = 0.6},
	irre = {klemmer = 0.8, hitze = 1.6, km = 47.0, vollgas = 34.0, begrenzer = 7.0, bummeln = 3.0, ruetteln = 36.0, licht = 60.0, schalten = 13.0, schalt_hart = 3.0, schleifen = 3.6, bremse_v = 20.0, bremse_h = 13.0, holper = 24.0, landung = 9.0, sturz = 16.0, stuerze = 8.0, knallen = 55.0, kratzen = 6.0, burnout = 3.5, drift = 3.0, wheelie = 7.0, dreck = 9.0, regen = 5.0, last = 0.85}}
## Verdienst netto je Spielstunde (gemessen von jobs, Ruf-Stufe passend zum Ausbau). Wer nur Unsinn macht, arbeitet weniger.
const LOHN := {serie = 1890.0, sport = 2560.0, ende = 3540.0, murks = 2420.0}
const ARBEIT := {brav = 1.0, normal = 0.9, irre = 0.65}
func t_balance() -> void:
	var std := int(args.get("stunden", "100")); var modi: Array = Array(str(args.get("modus", "normal")).split(","))
	for gepflegt: bool in ([true, false] if not args.has("pflege") else [args.pflege == "ja"]): for modus: String in modi:
		game.settings.verschleiss = modus; _pflegt_er = gepflegt; print("   Modus %s, je %d h, " % [modus, std] + ("gepflegt" if gepflegt else "NIE gepflegt")); print("   Modus %s, je %d h      Warnung/h  klein/h  mittel/h  gross/h  liegen/h  laengste Pause   Kosten/h  Anteil v. Verdienst   Verdienst/h" % [modus, std])
		for stil: String in STIL: for stufe: String in STUFEN: if (not args.has("stufe") or args.stufe == stufe) and (not args.has("stil") or args.stil == stil): _fahre(modus, stil, stufe, std)
	game.settings.verschleiss = "normal"

var _pflegt_er := true
func _fahre(modus: String, stil: String, stufe: String, std: int) -> void:
	var bike := str(args.get("bike", "s51")); var c: Dictionary = game.stock_config(bike); var fehlt := []
	for id: String in STUFEN[stufe]:
		if V.katalogteil(id).is_empty(): fehlt.append(id)
		else: c.parts[V.katalogteil(id).slot] = id
	if not fehlt.is_empty(): print("      fehlende Teile: ", fehlt)
	var w: Node3D = V.new(); w.stumm = true; root.add_child(w); w.b = null; V.pflege_seite = true; w.an(c); var p := Motor.params(c); var m := Motor.new(); m.setup(c, p); var heiss := Motor.heat(p); var s: Dictionary = STIL[stil]; var r := RandomNumberGenerator.new(); r.seed = hash(stil + stufe + modus)
	game.state.money = 1000000; game.state.anschreiben = 0; w._f.km = 0.0; var z := {warnung = 0, d1 = 0, d2 = 0, d3 = 0, liegen = 0}; var arten := {}; var zeiten := []; var gross := []; var jetzt := [0.0]; var ausgaben := 0.0
	w.warnung.connect(func(_d): z.warnung += 1)
	w.defekt.connect(func(d):
		if d.wieder: return
		z["d%d" % d.schwere] += 1; z.liegen += int(d.liegenbleiber); if not str(d.id).begins_with("kolben_") and not str(d.id).begins_with("regler"): zeiten.append(jetzt[0])
		arten[d.art_id] = int(arten.get(d.art_id, 0)) + 1
		if d.schwere == 3: gross.append(jetzt[0]))
	var nm: float = m.nm_peak * float(s.last); var ges: float = float(m.gears[mini(2, m.gears.size() - 1)]); var dt := 10.0; var unloesbar := 0; var fest := 0.0
	for i in std * 3600 / int(dt):
		jetzt[0] += dt; var u := {fahrt = dt}; var wild := r.randf_range(0.3, 1.7)
		for k: String in s: if not k in ["sturz", "stuerze", "last", "landung", "holper", "klemmer"]: u[k] = float(s[k]) * dt / 3600.0 * wild
		if r.randf() < float(s.stuerze) * dt / 3600.0: w.sturz(r.randf_range(1.5, 9.0) if r.randf() < 0.9 else 16.0)
		if _pflegt_er and i % 30 == 0: for q: Dictionary in w.pflege(): if q.anteil > 0.95: game.state.mittel = {}; for mi_: String in V.daten().mittel: game.state.mittel[mi_] = 9; w.pflegen(q.id)
		if r.randf() < float(s.get("klemmer", 0.0)) * dt / 3600.0 and w.fahrbereit(): w._klemmer_vorbei()
		if float(s.landung) > 0.0 and r.randf() < float(s.landung) * 2.5 * dt / 3600.0: u.landung = 0.4 * r.randf_range(0.3, 1.7)
		if r.randf() < float(s.holper) * dt / 3600.0: u.holper = r.randf_range(0.5, 1.5)
		var mi := dt / 60.0 * float(s.vollgas) / 40.0; u.last_welle = mi * maxf(0.0, nm / float(p.nm_welle) - 1.0); u.last_motor = mi * maxf(0.0, nm / 11.0 - 1.0) * 0.5; u.last_kupplung = mi * maxf(0.0, nm / float(p.kupplung_nm) - 0.85); u.last_kette = mi * maxf(0.0, nm * ges / float(p.kette_nm) - 0.8)
		
		w._pruef = 1.0; w.takt(dt, u)
		# Verhalten des Spielers: Liegenbleiber sofort flicken, sonst nach ein paar Minuten zur Werkstatt oder selbst machen
		for d: Dictionary in (w.defekte() if not w._f.liste.is_empty() else []):
			if d.art == "sturz" and r.randf() > dt / 3600.0: continue
			if d.liegenbleiber:
				if not d.geht: ausgaben += w.kosten(d.slot, "werkstatt") + 60; w.reparieren(d.slot, "werkstatt")      # abschleppen lassen
				elif not w.notreparatur(d.id): unloesbar += 1
			elif d.stufe == "defekt" and stil != "brav" and r.randf() < dt / 240.0: w.notreparatur(d.id)
			elif d.stufe != "warnung" and r.randf() < dt / (600.0 if d.schwere > 1 else 900.0) or d.stufe == "warnung" and stil == "brav" and r.randf() < dt / 500.0:
				var art := "selbst" if d.selbst and r.randf() < 0.55 else "werkstatt"; var k: int = w.kosten(d.slot, art); ausgaben += k
				if not w.reparieren(d.slot, art): unloesbar += 1
		if w.liegen(): fest += dt
	var pro := float(std); var lohn: float = float(LOHN[stufe]) * float(ARBEIT[stil]); var anteil_ := ausgaben / pro / lohn; var pause := 0.0; var kurz := 0; for i in range(1, zeiten.size()): pause = maxf(pause, zeiten[i] - zeiten[i - 1]); kurz += int(zeiten[i] - zeiten[i - 1] < 540.0)
	var eng := 0; for i in range(1, gross.size()): eng += int(gross[i] - gross[i - 1] < 3600.0 * (0.95 if modus == "locker" else 0.4))
	var je_h: float = float(z.d1 + z.d2 + z.d3) / pro
	print("      %-7s %-6s  %8.2f  %8.2f  %8.2f  %7.2f  %8.2f  %9.0f min  %8.0f €  %12.1f %%  %12.0f €" % [stil, stufe, z.warnung / pro, z.d1 / pro, z.d2 / pro, z.d3 / pro, z.liegen / pro, pause / 60.0, ausgaben / pro, anteil_ * 100.0, lohn])
	if args.has("arten"): var l: Array = arten.keys(); l.sort_custom(func(a, q): return arten[a] > arten[q]); print("         ", ", ".join(l.map(func(a): return "%s %d" % [a, arten[a]])))
	ok("%s/%s/%s loesbar" % [modus, stil, stufe], unloesbar == 0 and fest < 60.0 and kurz == 0, "Liegezeit %.0f s, kurz hintereinander %d" % [fest, kurz])
	var ziel: float = {brav = 0.34, normal = 1.0, irre = 6.2}[stil]; if not _pflegt_er: ziel = {brav = 1.3, normal = 1.7, irre = 6.4}[stil]                                      # schaden_soll.md Punkt 1 und 4
	if modus == "normal": ok("%s/%s hoechstens %.2f je Stunde" % [stil, stufe, ziel], je_h <= ziel and (stil == "irre" or not _pflegt_er or z.liegen == 0) and (stil != "irre" or je_h >= 3.8), "%.2f, Liegenbleiber %.2f" % [je_h, z.liegen / pro]); ok("%s/%s Kosten" % [stil, stufe], anteil_ <= (0.15 if stil != "irre" else 0.30), "%.1f %% vom Verdienst" % (anteil_ * 100.0))
	if modus == "alt":                                   # Ziel der Leitung: brav selten, normal 1,5 bis 2, wild 2,5 bis 3 Pannen je Stunde, nie mehr als 10 % vom Verdienst
		ok("%s/%s Haeufigkeit" % [stil, stufe], je_h < {brav = 1.2, normal = 2.1, irre = 3.1}[stil] and (je_h > {brav = 0.4, normal = 1.4, irre = 2.3}[stil] or std < 60), "%.2f Pannen je Stunde = alle %.0f min" % [je_h, 60.0 / maxf(je_h, 0.01)])
		ok("%s/%s Kosten" % [stil, stufe], anteil_ <= 0.10, "%.1f %% vom Verdienst" % (anteil_ * 100.0))
	w.queue_free()
