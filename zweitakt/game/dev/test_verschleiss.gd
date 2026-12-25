extends SceneTree
## Pruefstand fuer scripts/bike/verschleiss.gd und data/defekte.json.
##   cd game && godot --headless --fixed-fps 60 --path . --script res://dev/test_verschleiss.gd -- [--only=daten,aus,...] [--stunden=100]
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
	game = root.get_node("Game"); ev = root.get_node("Events"); game.state = game.new_state(); game.settings.verschleiss = "locker"; root.get_node("Geo").free()
	ev.toast.connect(func(a, t, k): rufe.append([a, t, k])); ev.say.connect(func(w, t, _s): sprueche.append([w, t]))
	Eingabe.setup(); world = Node3D.new(); root.add_child(world); _box(Vector3(6000, 2, 8000), Vector3(0, -1, 0)); _box(Vector3(10, 4, 1), Vector3(300, 2, -60)); await physics_frame
	b = Bike.new(); b.set_meta("no_rider", true); root.add_child(b); game.player = b; b.setup(game.config()); v = b.verschleiss
	if v == null: print("FEHLER kein Verschleiss-Knoten am Moped"); quit(1); return
	v.immer = true
	horche()
	var all := ["daten", "aus", "defekte", "flicken", "reparieren", "speichern", "wechsel", "alt", "leihe", "knallen", "festsitzen", "bremsen", "auftrag", "sturz", "klemmer", "teiletausch", "sprueche", "messung", "tempo", "balance"]
	for n in (Array(str(args.only).split(",")) if args.has("only") else all): var t0 := Time.get_ticks_msec(); print("\n== ", n); await call("t_" + n); print("   (%d ms)" % (Time.get_ticks_msec() - t0))
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))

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
	b.teleport(Vector3.ZERO, 0.0); v.sperre = false; v._sagt_t = 0.0; v.rabatt = 0.0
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
func m_flattern() -> float:                                                ## so weit huepft das Vorderrad beim Rollen (mm)
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -9.0); b.wf.w = 9.0 / b.wf.R; b.wr.w = 9.0 / b.wr.R; b.motor.gear = 0; await sim(1.6, {kupplung = 1.0})
	var g := [9.0, -9.0]; await sim(0.6, {kupplung = 1.0}, func(): g[0] = minf(g[0], b.wf.s); g[1] = maxf(g[1], b.wf.s)); return (g[1] - g[0]) * 1000.0
func m_schieben() -> float: b.teleport(Vector3.ZERO, 0.0); await sim(0.4); await sim(4.0, {gas = 1.0}); return b.st.speed
func m_kurve() -> float:
	b.teleport(Vector3.ZERO, 0.0); await sim(0.3); b._dv = Vector3(0, 0, -11.0); b.wf.w = 11.0 / b.wf.R; b.wr.w = 11.0 / b.wr.R; b.motor.gear = 3; await sim(1.8, {gas = 0.35, lenk = 1.0}); return absf(b.st.lean)

# --- Daten --------------------------------------------------------------------------------------------------------------------
func t_daten() -> void:
	var d := V.daten(); var bad := []; var slots := {}; for s: Dictionary in game.catalog.slots: slots[s.id] = true
	var urs := ["km", "vollgas", "begrenzer", "bummeln", "hitze", "fett", "kerze_oel", "drehzahl", "last_welle", "last_motor", "last_kupplung", "last_kette", "schleifen", "knallen", "kratzen", "ruetteln", "licht", "schalten", "schalt_hart", "burnout", "drift", "wheelie", "dreck", "regen", "bremse_v", "bremse_h", "holper", "landung", "sturz"]
	var ids := {}; var feld := ["id", "slot", "name", "symptom", "erklaerung", "ursachen", "wirkung", "vorwarnzeit", "vorwarnung", "text", "notreparatur", "reparatur", "schwere", "gruppe", "abnutzung"]
	for x: Dictionary in d.defekte:
		for k: String in feld: if not x.has(k): bad.append("%s ohne %s" % [x.get("id"), k])
		if ids.has(x.id): bad.append("doppelt " + x.id)
		ids[x.id] = true; if not slots.has(x.slot): bad.append("%s: Slot %s" % [x.id, x.slot])
		if not d.teile.has(x.slot): bad.append("%s: kein Preis fuer %s" % [x.id, x.slot])
		for k: String in x.ursachen: if not k in urs or float(x.ursachen[k]) <= 0.0: bad.append("%s: Ursache %s" % [x.id, k])
		for w: Dictionary in [x.wirkung, x.vorwarnung.wirkung, x.notreparatur.wirkung]: for k: String in w: if not V.NEUTRAL.has(k) and not V.NULLEN.has(k): bad.append("%s: Wirkung %s" % [x.id, k])
		if float(x.vorwarnzeit) < 5.0 or str(x.vorwarnung.text).length() < 10: bad.append("%s: keine Vorwarnung" % x.id)
		if float(x.notreparatur.sekunden) < 3.0 or float(x.notreparatur.sekunden) > 6.0: bad.append("%s: Flickzeit" % x.id)
		if int(x.schwere) == 3 and x.reparatur.selbst: bad.append("%s: schwer, aber selbst" % x.id)
		if not d.texte.has(x.gruppe): bad.append("%s: keine Sprueche fuer %s" % [x.id, x.gruppe])
	ok("Defekte vollstaendig", bad.is_empty() and ids.size() >= 24, "%d Defekte %s" % [ids.size(), bad.slice(0, 8)])
	var muss := ["kerze_veroelt", "kolben_klemmer", "kolben_fresser", "kw_lager", "fussdichtung", "kopfdichtung", "kupplung_belag", "kette_lang", "kette_riss", "ritzel_zaehne", "platt_v", "platt_h", "speichen_lose", "felge_krumm", "gaszug", "kupplung_zug", "bremszug_v", "bremsbelag", "gabel_undicht", "daempfer_weich", "vergaser_zu", "unterbrecher", "birne_vorn", "birne_hinten", "kruemmer_lose", "kruemmer_riss", "auspuff_halter", "lenker_krumm", "raste_krumm", "spiegel_ab", "blinker_ab", "kennzeichen_ab"]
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
	game.settings.verschleiss = "aus"; await frisch(); var a: Array = await _spur(); var g: Array = await _spur()
	ok("Testfahrt ist wiederholbar", a == g, "%d Werte" % a.size())
	game.settings.verschleiss = "locker"; await frisch(); ruhig(); var c: Array = await _spur(); ok("Neues Moped mit Verschleiss faehrt auf den Millimeter gleich", a == c)
	v.bestrafe("kerze_veroelt"); v.bestrafe("platt_h"); v.bestrafe("kennzeichen_ab"); var e: Array = await _spur(); ok("Kaputtes Moped faehrt anders", a != e)
	ok("Kennzeichen fehlt im Spielstand", str(V.katalogteil(game.config().parts.kennzeichen).visual) == "ohne")
	game.settings.verschleiss = "aus"; await sim(0.3); var h: Array = await _spur(); ok("Ausschalten heilt alles, Fahrt wieder gleich", _gleich(a, h))
	ok("Ausgeschaltet: keine Defekte, Teile wieder dran", v.defekte().is_empty() and v.zustand("kerze") == 1.0 and game.config().parts.kennzeichen == game.stock_config("s51").parts.kennzeichen)
	for i in 40: v.takt(0.5, {km = 5.0, vollgas = 5.0, sturz = 1.0})
	ok("Ausgeschaltet: Pannen sind unmoeglich", v.defekte().is_empty() and not v.bestrafe("platt_h"))
	game.settings.verschleiss = "locker"

# --- Jeder Defekt einzeln: Warnung zuerst, dann Defekt, Wirkung messbar, Flicken, Reparieren ------------------------------------
func t_defekte() -> void:
	await frisch(); ruhig(); var heil := {anzug = await m_anzug(), brems = await m_bremsweg(false), brems_v = await m_bremsweg(true), roll = await m_ausrollen(), ei_v = await m_flattern(), ei_h = await m_eiern(true), wipp_v = await m_nachwippen(false), wipp_h = await m_nachwippen(true), seit = await m_seitlich(), kurve = await m_kurve()}
	print("   heil: ", heil)
	var only: Array = Array(str(args.id).split(",")) if args.has("id") else []
	for x: Dictionary in V.daten().defekte:
		if not only.is_empty() and not x.id in only: continue
		await frisch(); var s: String = x.slot; var id: String = x.id
		# Ursache bis zur Schwelle, dann eine normale halbe Sekunde Fahrt mit genau dieser Ursache
		if x.has("vorher"): v._conf.zustand[s] = float(x.vorher) - 0.05
		for y: Dictionary in V.daten().defekte: v._f.last[y.id] = 0.0
		v._f.last[id] = float(v._f.schwelle[id]) * 0.999; var u := {fahrt = 0.5, km = 0.004}; u[x.ursachen.keys()[0]] = float(x.ursachen[x.ursachen.keys()[0]]) * 0.02
		if x.get("art", "") == "sturz": u.sturz = float(x.ursachen.sturz) * 0.05
		v.takt(0.5, u); var erst: Array = signale.filter(func(q): return q[0] in ["warnung", "defekt"])
		var warn: bool = erst.size() == 1 and erst[0][0] == "warnung" and erst[0][1] == id; var toast: bool = not rufe.is_empty() and rufe[0][2] == "warn"; var gelb: bool = v.anzeige().size() == 1 and v.anzeige()[0].stufe == 1
		var t := 0.0; var halt := {fahrt = 0.5, km = 0.001}; if x.get("art", "") == "hitze": halt.hitze = 0.0001
		while t < 700.0 and not signale.any(func(q): return q[0] == "defekt"): v.takt(0.5, halt); t += 0.5
		var da: bool = signale.any(func(q): return q[0] == "defekt" and q[1] == id); var rot: bool = v.anzeige().size() == 1 and v.anzeige()[0].stufe == 2
		var w := ""; var messbar := false; var f: Dictionary = v.faktor; ruhig(); v._sagt_t = 0.0; b._controls(0.0); var wk: Dictionary = x.wirkung
		if wk.has("aus") or wk.has("kein_gas") or float(wk.get("antrieb", 1.0)) == 0.0:
			var a: float = await m_schieben(); messbar = a < 2.8 and a > 0.8 and v.liegen(); w = "kein Antrieb, Schieben %.1f km/h" % (a * 3.6)
		elif wk.has("bremse_v") and float(wk.bremse_v) == 0.0: var a: float = await m_bremsweg(true); var c: float = await m_bremsweg(false); messbar = a > float(heil.brems_v) * 2.5 and c < float(heil.brems) * 3.2; w = "vorn %.1f m (heil %.1f), beide %.1f m" % [a, heil.brems_v, c]
		elif wk.has("bremse_h"): var a: float = await m_bremsweg(false); var lose: bool = float(wk.bremse_h) == 0.0; messbar = a > float(heil.brems) * (1.06 if lose else 1.15) and a < float(heil.brems) * 3.2; w = "Bremsweg %.1f m (heil %.1f)" % [a, heil.brems]
		elif wk.has("rundlauf_v"): var a: float = await m_flattern(); messbar = a > float(heil.ei_v) + 5.0; w = "Vorderrad huepft %.1f mm (heil %.1f)" % [a, heil.ei_v]
		elif wk.has("rundlauf_h"): var a: float = await m_eiern(true); var r: float = await m_ausrollen(); messbar = a > float(heil.ei_h) * 1.5 + 15.0 and r < float(heil.roll); w = "Radlast schwankt %.0f N (heil %.0f), Ausrollen %.1f m/s (heil %.1f)" % [a, heil.ei_h, r, heil.roll]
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
		var gf: bool = v.notreparatur(id) and v.defekte()[0].stufe == "geflickt" and v.fahrbereit(); if x.get("weg", false): gf = gf and str(V.katalogteil(game.config().parts[s]).visual) != "ohne"
		var km := 0.0; while km < 200.0 and v.defekte().size() > 0 and v.defekte()[0].stufe == "geflickt": v.takt(0.5, {km = 0.25}); km += 0.25
		var wieder: bool = v.defekte().size() == 1 and v.defekte()[0].stufe == "defekt"
		game.state.money = 5000; var k: int = v.kosten(s, "werkstatt"); var ks: int = v.kosten(s, "selbst"); var selbst: bool = v.reparieren(s, "selbst"); var hz: float = v.zustand(s); if not selbst: v.reparieren(s, "werkstatt")
		var geheilt: bool = v.defekte().is_empty() and hz > 0.9 or not selbst and v.zustand(s) == 1.0 and v.defekte().is_empty(); var echt: bool = game.config().parts[s] == game.stock_config("s51").parts[s]
		ok("%-15s" % id, warn and toast and gelb and da and rot and messbar and rest and gf and wieder and geheilt and echt and selbst == bool(x.reparatur.selbst) and k > 0 and k >= ks, "Warnung %.0f s vorher · %s · geflickt %.0f km · selbst %s €, Werkstatt %d €%s" % [t, w, km, str(ks) if x.reparatur.selbst else "-", k, "" if warn and toast and gelb and da and rot and messbar and rest and gf and wieder and geheilt and echt else "   %s" % [[warn, toast, gelb, da, rot, messbar, rest, gf, wieder, geheilt, echt]]])

func t_flicken() -> void:
	await frisch(); ruhig(); v.bestrafe("kette_riss"); ok("Kette ab: kein Antrieb, Motor dreht frei", v.liegen())
	await sim(1.0, {gas = 1.0}); ok("Drehzahl steigt ohne Vortrieb", b.st.rpm > 4500.0 and b.st.speed < 3.0, "%.0f 1/min bei %.1f km/h" % [b.st.rpm, b.st.speed * 3.6])
	b.teleport(Vector3.ZERO, 0.0); await sim(0.4); var a: Dictionary = v.aktion(); ok("Hinweis fuers HUD", a.get("id", "") == "kette_riss" and str(a.taste) != "", "%s" % [a])
	await sim(3.0, {flicken = true}); ok("Halb fertig", v.fortschritt > 0.4 and v.fortschritt < 0.6, "%.2f" % v.fortschritt); await sim(0.3); ok("Loslassen bricht ab", v.fortschritt == 0.0)
	await sim(float(a.sekunden) + 0.4, {flicken = true}); ok("Halten flickt die Kette", v.defekte()[0].stufe == "geflickt" and v.fahrbereit(), "Rest %.0f km" % v.defekte()[0].rest)
	await sim(5.0, {gas = 1.0}); ok("Faehrt wieder", b.st.speed > 6.0, "%.0f km/h" % (b.st.speed * 3.6))
	for e: Dictionary in v._f.liste: e.stufe = 2
	v._rechne(); await sim(1.0, {gas = 0.5, flicken = true}); ok("Im Fahren wird nicht geflickt", v.fortschritt == 0.0 or b.st.speed < 0.8)
	var km := []; for i in 8: v.notreparatur("kette_riss"); km.append(v._f.liste[0].rest); v._f.liste[0].stufe = 2
	ok("Haelt jedes Mal kuerzer, aber nie unter 3 km", km[0] > km[3] and km.min() >= 3.0, "%s" % [km.map(func(x): return snappedf(x, 0.1))])

func t_reparieren() -> void:
	await frisch("s51", [], 100); ruhig(); v.bestrafe("kupplung_belag"); var ks: int = v.kosten("kupplung", "selbst"); var kw: int = v.kosten("kupplung", "werkstatt")
	ok("Selbst ist billiger als machen lassen", ks > 0 and ks < kw, "%d / %d €" % [ks, kw]); v.rabatt = 0.3; ok("Rabatt der Spaetschicht wirkt", v.kosten("kupplung", "werkstatt") < kw, "%d €" % v.kosten("kupplung", "werkstatt")); v.rabatt = 0.0
	ok("Selbst repariert und bezahlt", v.reparieren("kupplung", "selbst") and game.state.money == 100 - ks and is_equal_approx(v.zustand("kupplung"), 0.95) and v.defekte().is_empty())
	v.bestrafe("ziehkeil"); ok("Getriebe geht nicht selbst", not v.reparieren("getriebe", "selbst") and not v.selbst_moeglich("getriebe") and v.defekte().size() == 1)
	game.state.money = 1000; ok("Werkstatt macht das Getriebe", v.reparieren("getriebe", "werkstatt") and v.defekte().is_empty() and v.zustand("getriebe") == 1.0); ok("Kleiner Bonus nach der Werkstatt", v.faktor.leistung > 1.0, "x %.3f" % v.faktor.leistung)
	v._f.gut = 0.4; v.takt(0.5, {km = 0.5}); ok("Bonus haelt nur eine Weile", v.faktor.leistung <= 1.0)
	ok("Heiles Teil kostet nichts", v.kosten("tacho", "werkstatt") == 0 and not v.reparieren("tacho")); v.bestrafe("reifen_glatt"); game.state.money = 200
	ok("Ersatzteil kaufen", v.teil_kaufen("reifen") and v.ersatzteile("reifen") == 1 and game.state.money == 200 - v.preis_ersatzteil("reifen")); var g: int = game.state.money
	ok("Mit eigenem Teil ist der Einbau kostenlos", v.kosten("reifen", "selbst") == 0 and v.reparieren("reifen", "selbst") and game.state.money == g and v.ersatzteile("reifen") == 0)
	v.bestrafe("bremsbelag", 1); var fr: int = v.kosten("bremsen", "werkstatt"); v._breche(v._f.liste[0]); ok("Wer bei der Warnung kommt, zahlt weniger", fr < v.kosten("bremsen", "werkstatt"), "%d statt %d €" % [fr, v.kosten("bremsen", "werkstatt")])
	v.bestrafe("birne_vorn"); v.bestrafe("kruemmer_lose"); game.state.money = 1000; var su: int = v.kosten_alles(); ok("Alles auf einmal", su > 0 and v.reparieren_alles() and v.defekte().is_empty() and game.state.money == 1000 - su, "%d €" % su)
	ok("Liste fuer die Werkstatt", v.teile().size() == V.daten().teile.size() and v.teile()[0].has("werkstatt"))
	v._conf.zustand.kolben = 0.5; ok("Wartung ohne Defekt", v.kosten("kolben") > 0 and v.reparieren("kolben") and v.zustand("kolben") == 1.0)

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
	ok("Schwalbe ist heil", v.moped == "schwalbe" and v.defekte().is_empty() and b.motor.springt == 0.0); v.bestrafe("daempfer_weich"); ok("S51 aus der Ferne lesbar", v.defekte("s51").size() == 1 and v.zustand("kette", "s51") < 0.5 and v.kosten("kette", "werkstatt", "s51") > 0)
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
	await frisch(); v._f.last = v._f.last.duplicate(); var vor: Dictionary = v._f.last.duplicate(); var schlag := [0.0]
	for i in 6:
		await sim(0.7, {gas = 1.0, kupplung = 1.0}, func(): schlag[0] += b.motor.knall_neu); await sim(0.6, {gas = 1.0}, func(): schlag[0] += b.motor.knall_neu); await sim(0.6, {bremse = 1.0})
	var je := func(id: String) -> float: return (float(v._f.last[id]) - float(vor[id])) / maxf(schlag[0], 0.01)
	ok("Schnalzen kostet Kupplung und Kette", schlag[0] > 1.0 and je.call("kupplung_belag") > 0.002 and je.call("kette_lang") > 0.002, "%.1f Schlaege, Belag %.4f, Kette %.4f je Schlag" % [schlag[0], je.call("kupplung_belag"), je.call("kette_lang")])
	ok("Ein Abend voller Wheelies macht nichts kaputt", float(je.call("kupplung_belag")) * 60.0 < 0.5, "60 Schlaege = %.0f %%" % (float(je.call("kupplung_belag")) * 6000.0))

func t_festsitzen() -> void:
	for x: Dictionary in V.daten().defekte:
		if not x.get("liegenbleiber", false): continue
		await frisch("s51", [], 0); game.state.anschreiben = V.KREDIT; ruhig(); v.bestrafe(x.id); var s: float = await m_schieben(); b.teleport(Vector3(50, 0, 50), 0.0); await sim(0.4)
		var w: bool = v.reparieren(x.slot, "werkstatt"); if w: v.bestrafe(x.id)
		var n: bool = v.notreparatur(x.id); ok("%s ohne einen Cent" % x.id, s > 0.8 and w and n and v.fahrbereit(), "Schieben %.1f km/h, Werkstatt schreibt an (%d €), Flicken geht" % [s * 3.6, v.schulden()])
	await frisch("s51", [], 0); ruhig(); v.bestrafe("kette_riss"); b.teleport(Vector3(900, 0, -300), 0.0); await sim(0.4); var k: int = v.kosten_abschleppen(); var g: bool = v.abschleppen(); await sim(0.4); var o: Vector3 = v.ort_werkstatt()
	ok("Abschleppen auf Pump", g and v.schulden() == k and Vector2(b.global_position.x - o.x, b.global_position.z - o.z).length() < 1.5, "%d €, Moped steht bei %.0f, %.0f" % [k, b.global_position.x, b.global_position.z])
	game.add_money(100); await process_frame; await process_frame; ok("Von Einnahmen geht ein Teil auf die Serviette", v.schulden() == k - 25 or v.schulden() == 0, "noch %d €, Konto %d €" % [v.schulden(), game.state.money]); game.add_money(400); await process_frame; await process_frame; ok("Schulden sind weg", v.schulden() == 0 and game.state.money == 500 - k)
	ev.wanted_changed.emit(2); ok("Bei Verfolgung kommt kein Transporter", not v.abschleppen()); ev.wanted_changed.emit(0)
	v.bestrafe("birne_vorn"); game.state.money = 0; game.state.anschreiben = V.KREDIT; ok("Volle Serviette: Kleinkram muss warten", not v.reparieren("scheinwerfer", "werkstatt")); game.state.anschreiben = 0

func t_bremsen() -> void:
	var beide := 0; var wurf := RandomNumberGenerator.new(); wurf.seed = 3
	await frisch(); game.settings.verschleiss = "realistisch"
	for i in 6000:
		v.takt(0.5, {fahrt = 60.0, km = 2.0, bremse_v = 3.0, bremse_h = 3.0, holper = 2.0, landung = 1.0, ruetteln = 3.0, sturz = 0.5 if i % 9 == 0 else 0.0})
		if v.faktor.bremse_v < 0.35 and v.faktor.bremse_h < 0.35: beide += 1
		if wurf.randf() < 0.1: for d: Dictionary in v.defekte(): if wurf.randf() < 0.5: v.notreparatur(d.id)
		if wurf.randf() < 0.03: v._heile(v._conf, "bremsen", 1.0); v._rechne()
	ok("6000 harte Bremsungen: nie beide Bremsen weg", beide == 0); game.settings.verschleiss = "locker"

func t_auftrag() -> void:
	await frisch(); ev.mission_started.emit({}); v.bestrafe("kerze_bruecke", 1)
	for i in 300: v.takt(0.5, {fahrt = 1.0})
	ok("Im Auftrag bleibt man nicht liegen", v.defekte()[0].stufe == "warnung"); ev.mission_ended.emit({}, true)
	for i in 5: v.takt(0.5, {fahrt = 1.0})
	ok("Danach schon", v.defekte()[0].stufe == "defekt"); await frisch(); v._f.zeit = 0.0
	for i in 2390: v.takt(0.5, {fahrt = 0.5, km = 0.006, vollgas = 1.0, landung = 0.3, hitze = 0.1, sturz = 0.5 if i % 400 == 0 else 0.0})
	ok("Die ersten 20 Minuten geht nichts kaputt, auch bei Vollgas und kleinen Stuerzen", v.defekte().is_empty() and signale.is_empty(), "%.1f min" % (v._f.zeit / 60.0))
	for x: Dictionary in V.daten().defekte: if x.get("art", "") == "sturz": v._f.last[x.id] = 0.95 * float(v._f.schwelle[x.id])
	v.takt(0.5, {fahrt = 0.5, sturz = 8.0}); ok("Schwerer Sturz: auch in der Schonzeit", v.defekte().size() == 1, "%s" % [v.defekte().map(func(d): return d.id)])
	await frisch(); v.sperre = true
	for i in 200: v.takt(0.5, {fahrt = 5.0, km = 1.0, vollgas = 1.0})
	ok("sperre haelt alles auf", v.defekte().is_empty()); v.sperre = false

func t_sturz() -> void:
	var n := 0; var arten := {}; var harte := [0, 0.0]; var hoer := func(st: float, _p: Vector3) -> void: if st > 7.8: harte[0] += 1; harte[1] = maxf(harte[1], st)
	seed(11); root.get_node("Events").crash.connect(hoer)
	for i in 24:
		await frisch()
		b.teleport(Vector3(300, 0, -30), 0.0); await sim(0.3); b._dv = Vector3(0, 0, -15.0 - i % 4); b.wf.w = 15.0 / b.wf.R; b.wr.w = 15.0 / b.wr.R; b.motor.gear = 3; await sim(3.0, {gas = 1.0})
		for q: Array in signale: if q[0] == "warnung": n += 1; arten[q[1]] = true
	root.get_node("Events").crash.disconnect(hoer)
	ok("Gegen die Wand: oft, aber nicht immer geht etwas kaputt", harte[0] >= 12 and n >= harte[0] * 0.25 and n <= harte[0] * 0.9, "%d Schaeden bei %d harten Aufprallen (bis %.1f m/s): %s" % [n, harte[0], harte[1], arten.keys()])
	await frisch()
	for i in 8: v._sturz(12.0, Vector3.ZERO); v.takt(1.0, {fahrt = 1.0})
	ok("Sturzserie: hoechstens ein Schaden auf einmal", v.defekte().size() <= 1 + 0, "%d" % v.defekte().size())

func t_klemmer() -> void:
	await frisch(); b.klemmer = 1.0; await sim(1.6, {gas = 0.5}); ok("Erster Klemmer: nur Schreck", v.defekte().is_empty() and v.zustand("kolben") < 0.9, "Zustand %.2f" % v.zustand("kolben"))
	b.klemmer = 1.0; await sim(1.6, {gas = 0.5}); ok("Zweiter Klemmer: Riefen bleiben", v.defekte().size() == 1 and v.defekte()[0].id == "kolben_klemmer" and v.faktor.leistung < 0.75)
	var l := 0; v._f.gross = 0.0
	for i in 6: b.klemmer = 0.5; await sim(1.0, {gas = 0.5})
	ok("Weiter heizen fuehrt zum Fresser", float(v._f.last.kolben_fresser) > 1.0, "Last %.2f %d" % [v._f.last.kolben_fresser, l])
	# mageres, scharfes Moped auf echter Vollgasfahrt
	await frisch("s51", ["zyl_70", "kpf_plan"] if not V.katalogteil("zyl_70").is_empty() and not V.katalogteil("kpf_plan").is_empty() else []); game.config().setup = {duese = -3.0, zuendung = 4.0}; b.setup(game.config()); b.hitze = 0.9; v._f.ruhe = 0.0; var h := [0.0]
	await sim(25.0, {gas = 1.0}, func(): h[0] = maxf(h[0], b.hitze)); ok("Zu mager eingestellt wird es heiss", h[0] > 0.93, "Spitze %.2f, Zustand Kolben %.2f, %s" % [h[0], v.zustand("kolben"), v.defekte().map(func(d): return d.id)])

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
	irre = {km = 47.0, vollgas = 34.0, begrenzer = 7.0, bummeln = 3.0, ruetteln = 36.0, licht = 60.0, schalten = 13.0, schalt_hart = 3.0, schleifen = 3.6, bremse_v = 20.0, bremse_h = 13.0, holper = 24.0, landung = 9.0, sturz = 16.0, stuerze = 8.0, knallen = 55.0, kratzen = 6.0, burnout = 3.5, drift = 3.0, wheelie = 7.0, dreck = 9.0, regen = 5.0, last = 0.85}}
## Verdienst netto je Spielstunde (gemessen von jobs, Ruf-Stufe passend zum Ausbau). Wer nur Unsinn macht, arbeitet weniger.
const LOHN := {serie = 1890.0, sport = 2560.0, ende = 3540.0, murks = 2420.0}
const ARBEIT := {brav = 1.0, normal = 0.9, irre = 0.65}
func t_balance() -> void:
	var std := int(args.get("stunden", "100")); var modi: Array = Array(str(args.get("modus", "locker,realistisch")).split(","))
	for modus: String in modi:
		game.settings.verschleiss = modus; print("   Modus %s, je %d h      Warnung/h  klein/h  mittel/h  gross/h  liegen/h  laengste Pause   Kosten/h  Anteil v. Verdienst   Verdienst/h" % [modus, std])
		for stil: String in STIL: for stufe: String in STUFEN: if (not args.has("stufe") or args.stufe == stufe) and (not args.has("stil") or args.stil == stil): _fahre(modus, stil, stufe, std)
	game.settings.verschleiss = "locker"

func _fahre(modus: String, stil: String, stufe: String, std: int) -> void:
	var c: Dictionary = game.stock_config("s51"); var fehlt := []
	for id: String in STUFEN[stufe]:
		if V.katalogteil(id).is_empty(): fehlt.append(id)
		else: c.parts[V.katalogteil(id).slot] = id
	if not fehlt.is_empty(): print("      fehlende Teile: ", fehlt)
	var w: Node3D = V.new(); w.stumm = true; root.add_child(w); w.b = null; w.an(c); var p := Motor.params(c); var m := Motor.new(); m.setup(c, p); var heiss := Motor.heat(p); var s: Dictionary = STIL[stil]; var r := RandomNumberGenerator.new(); r.seed = hash(stil + stufe + modus)
	game.state.money = 1000000; game.state.anschreiben = 0; w._f.km = 0.0; var z := {warnung = 0, d1 = 0, d2 = 0, d3 = 0, liegen = 0}; var arten := {}; var zeiten := []; var gross := []; var jetzt := [0.0]; var ausgaben := 0.0
	w.warnung.connect(func(_d): z.warnung += 1)
	w.defekt.connect(func(d):
		if d.wieder: return
		z["d%d" % d.schwere] += 1; z.liegen += int(d.liegenbleiber); zeiten.append(jetzt[0]); arten[d.id] = int(arten.get(d.id, 0)) + 1
		if d.schwere == 3: gross.append(jetzt[0]))
	var nm: float = m.nm_peak * float(s.last); var ges: float = float(m.gears[2]); var dt := 10.0; var unloesbar := 0; var fest := 0.0
	for i in std * 3600 / int(dt):
		jetzt[0] += dt; var u := {fahrt = dt}; var wild := r.randf_range(0.3, 1.7)
		for k: String in s: if not k in ["sturz", "stuerze", "last", "landung", "holper"]: u[k] = float(s[k]) * dt / 3600.0 * wild
		if r.randf() < float(s.stuerze) * dt / 3600.0: u.sturz = float(s.sturz) / float(s.stuerze) * r.randf_range(0.4, 1.6)
		if float(s.landung) > 0.0 and r.randf() < float(s.landung) * 2.5 * dt / 3600.0: u.landung = 0.4 * r.randf_range(0.3, 1.7)
		if r.randf() < float(s.holper) * dt / 3600.0: u.holper = r.randf_range(0.5, 1.5)
		var mi := dt / 60.0 * float(s.vollgas) / 40.0; u.last_welle = mi * maxf(0.0, nm / float(p.nm_welle) - 1.0); u.last_motor = mi * maxf(0.0, nm / 11.0 - 1.0) * 0.5; u.last_kupplung = mi * maxf(0.0, nm / float(p.kupplung_nm) - 0.85); u.last_kette = mi * maxf(0.0, nm * ges / float(p.kette_nm) - 0.8)
		var t: float = 0.32 + (heiss + float(w.faktor.hitze) - 0.32) * minf(1.0, float(s.last) + 0.12); if t > 0.88: u.hitze = mi * clampf((t - 0.88) * 9.0, 0.0, 2.0)
		w._pruef = 1.0; w.takt(dt, u)
		# Verhalten des Spielers: Liegenbleiber sofort flicken, sonst nach ein paar Minuten zur Werkstatt oder selbst machen
		for d: Dictionary in w.defekte():
			if d.liegenbleiber:
				if not w.notreparatur(d.id): unloesbar += 1
			elif d.stufe == "defekt" and stil != "brav" and r.randf() < dt / 240.0: w.notreparatur(d.id)
			elif d.stufe != "warnung" and r.randf() < dt / (600.0 if d.schwere > 1 else 900.0) or d.stufe == "warnung" and stil == "brav" and r.randf() < dt / 500.0:
				var art := "selbst" if d.selbst and r.randf() < 0.55 else "werkstatt"; var k: int = w.kosten(d.slot, art); ausgaben += k
				if not w.reparieren(d.slot, art): unloesbar += 1
		if w.liegen(): fest += dt
	var pro := float(std); var lohn: float = float(LOHN[stufe]) * float(ARBEIT[stil]); var anteil_ := ausgaben / pro / lohn; var pause := 0.0; var kurz := 0; for i in range(1, zeiten.size()): pause = maxf(pause, zeiten[i] - zeiten[i - 1]); kurz += int(zeiten[i] - zeiten[i - 1] < 240.0)
	var eng := 0; for i in range(1, gross.size()): eng += int(gross[i] - gross[i - 1] < 3600.0 * (0.95 if modus == "locker" else 0.4))
	var je_h: float = float(z.d1 + z.d2 + z.d3) / pro
	print("      %-7s %-6s  %8.2f  %8.2f  %8.2f  %7.2f  %8.2f  %9.0f min  %8.0f €  %12.1f %%  %12.0f €" % [stil, stufe, z.warnung / pro, z.d1 / pro, z.d2 / pro, z.d3 / pro, z.liegen / pro, pause / 60.0, ausgaben / pro, anteil_ * 100.0, lohn])
	if args.has("arten"): var l: Array = arten.keys(); l.sort_custom(func(a, q): return arten[a] > arten[q]); print("         ", ", ".join(l.map(func(a): return "%s %d" % [a, arten[a]])))
	ok("%s/%s/%s loesbar" % [modus, stil, stufe], unloesbar == 0 and eng == 0 and fest < 60.0, "Liegezeit %.0f s, kurz hintereinander %d" % [fest, kurz])
	if modus == "locker" and stufe != "murks":                                   # Ziel der Leitung: brav selten, normal 1,5 bis 2, wild 2,5 bis 3 Pannen je Stunde, nie mehr als 10 % vom Verdienst
		ok("%s/%s Haeufigkeit" % [stil, stufe], je_h < {brav = 1.2, normal = 2.1, irre = 3.1}[stil] and (je_h > {brav = 0.4, normal = 1.4, irre = 2.3}[stil] or std < 60), "%.2f Pannen je Stunde = alle %.0f min" % [je_h, 60.0 / maxf(je_h, 0.01)])
		ok("%s/%s Kosten" % [stil, stufe], anteil_ <= 0.10, "%.1f %% vom Verdienst" % (anteil_ * 100.0))
	w.queue_free()
