extends SceneTree
## Pruefstand fuer MERT (life/freund_mert.gd, life/mert_rennen.gd): echte Strasse (nur Boden), echte Fahrphysik, ohne Bild.
##   cd game && XDG_DATA_HOME=/tmp/x godot --headless --fixed-fps 60 --path . --script res://dev/test_mert.gd -- --only=rennen --moped=s51,ninja [--reak=.25,1.3] [--laut]
##   rennen: je Moped einmal wach (gewinnt) und einmal verschlafen (verliert) · faelle: Fruehstart, Sturz, Wegfahren, Polizei, Auftrag, zu spaet, Menue · danach: Handy, Belohnung, Spielstand · netz: Gastgeber und Gast · weg: Mert faehrt um den Block
var a := {}; var g: Node; var welt: Node3D; var kern: Node3D; var m: Node3D; var b: RigidBody3D; var fehler := 0; var gesagt: Array = []; var toasts: Array = []; var ende: Array = []
var R: GDScript          ## life/mert_rennen.gd, erst zur Laufzeit: vorher gibt es "Game" noch nicht
func _initialize() -> void: _lauf.call_deferred()
func ok(x: bool, t: String) -> void:
	print("  %s %s" % ["ok    " if x else "FEHLER", t]); if not x: fehler += 1
func takt(n: int) -> void:
	for i in n:
		await physics_frame; _sauber(); if _kam_v: _kam_v.kamera = b.global_position + b.global_basis.z * 4.0 + Vector3.UP * 2.0; _kam_v.blick = -b.global_basis.z
var _kam_v: Node
func _sauber() -> void: if b.st.crashed and not _darf_stuerzen: _stuerze += 1; b.crash.recover(b)
var _darf_stuerzen := false; var _stuerze := 0
func _lauf() -> void:
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	R = load("res://scripts/life/mert_rennen.gd"); g = root.get_node("Game"); g.settings = g.default_settings(); g.settings.pannen = false; g.settings.verschleiss = "aus"; g.state = g.new_state(); g.state.weather = "klar"; g.state.hour = 22.0; load("res://scripts/core/input_setup.gd").setup(); g.in_menu = false
	welt = load("res://scripts/world/world.gd").new(); root.add_child(welt); g.world = welt; await welt.build(["ground"])
	b = load("res://scripts/bike/bike.gd").new(); root.add_child(b); b.setup(g.stock_config("s51")); b.motor.auto = true; g.player = b
	b.freeze = true; var o: Vector3 = R.raum(-30, -.4); b.global_position = o + Vector3.UP * 3.0; await takt(40)
	for s: float in [0.0, 60.0, 120.0, 180.0]: welt.sys.ground.ensure_collision(R.raum(s, 0), 80.0); await takt(6)
	b.freeze = false; var ev := root.get_node("Events"); ev.say.connect(func(w: String, t: String, _s: float) -> void: gesagt.append(t); if a.has("laut"): print("      %s: %s" % [w, t]))
	ev.toast.connect(func(t: String, u: String, _k: String) -> void: toasts.append([t, u]); if a.has("laut"): print("      [%s] %s" % [t, u]))
	ev.mission_ended.connect(func(d: Dictionary, gut: bool) -> void: ende.append([d, gut]); if a.has("laut"): print("      Ende: %s | %s" % [d.get("titel_ende", ""), d.get("text_ende", "")]))
	kern = load("res://scripts/life/freunde.gd").new(); root.add_child(kern); for w: String in kern.leute.keys(): if w != "mert": kern.leute[w].queue_free(); kern.leute.erase(w)
	m = kern.leute.mert
	for t: String in str(a.get("only", "rennen,faelle,danach,netz,weg,haengt,sperre,strasse,tasten")).split(","): print(t.to_upper()); await call("t_" + t)
	print("MERT OK" if fehler == 0 else "FEHLER %d" % fehler); quit(mini(fehler, 1))
## Moped an einen Platz stellen, Mert an seinen
func stelle(s: float, q: float) -> void:
	b.drive = {gas = 0.0}; if b.st.crashed: b.crash.recover(b)
	var o: Vector3 = R.raum(s, q); var u: Vector2 = R.vorn(); b.teleport(o + Vector3.UP * .05, atan2(-u.x, -u.y)); await takt(50)
func neu(moped: String) -> void:
	kern.aufraeumen(); m._wahl = 0; var c: Dictionary = g.stock_config(moped); if a.has("tuning"): for x: String in ["rit_14", "aus_reso", "ver_21", "zyl_70", "kup_4", "krm_32", "zue_vape", "kw_verst"]: c.parts[g.part(x).slot] = x
	g.state.bikes[moped] = c; g.state.current = moped; b.setup(c.duplicate(true)); b.motor.auto = true; await stelle(4.0, -1.6); await takt(20); gesagt.clear(); toasts.clear(); ende.clear()
	var t := 0; while not (m.geladen and m.figur.fertig()) and t < 600: await takt(1); t += 1
func an_die_linie() -> bool:
	m._annehmen(); await stelle(R.START - R.BUG - .3, R.spieler_q()); var t := 0
	while m._ich != "start" and t < 900: await takt(1); t += 1
	return m._ich == "start"
## Ein Mensch: reagiert reak Sekunden nach LOS mit Vollgas und haelt die Spur. Haelt nach dem Ziel an
func fahre(reak: float, bis := "") -> Dictionary:
	var spur := []; var t := 0; var wach := 0.0; var ziel := 0.0
	while m._ich in ["start", "renn"] and t < 60 * 60:
		await takt(1); t += 1; var l: Vector2 = R.lage(m._hier()); var z: float = m.figur.los_t; var v := Vector2(b.linear_velocity.x, b.linear_velocity.z); var qv: float = R.lage(R.ANFANG + v).y; var hz := -b.global_basis.z; var schief: float = R.vorn().angle_to(Vector2(hz.x, hz.z)); var len: float = clampf(-(l.y - R.spieler_q()) * .35 - qv * .35 - schief * 2.2, -1.0, 1.0)
		if z >= reak: wach += 1.0 / 60.0
		b.drive = {gas = 1.0 if z >= reak else 0.0, lenk = len if absf(len) > .12 and b.st.speed > 2.0 else 0.0}
		if t % 30 == 0 and z > 0.0: spur.append("%.1fs %.0f:%.0f" % [z, l.x + R.BUG - R.START, R.weg(m._w, z)])
		ziel = z
		if bis != "" and z > 1.5: return {}
	b.drive = {gas = 0.0, bremse = 1.0}; return {spur = spur, t = ziel}
func t_rennen() -> void:
	for x: String in str(a.get("moped", "s51,schwalbe,beta,eride,ninja,r125")).split(","):
		var erg := []; for r: String in str(a.get("reak", ".25,1.4")).split(","):
			await neu(x); if not await an_die_linie(): ok(false, "%s: Rennen beginnt nicht (%s %s)" % [x, m._ich, m.ph]); continue
			var p: Dictionary = m._plan; var f: Dictionary = await fahre(float(r)); var sieg: bool = ende.size() > 0 and ende[-1][1]; var soll := float(r) < .8
			ok(ende.size() == 1 and sieg == soll, "%-8s Reaktion %.2f s: %s, ich %.2f s, Mert %.2f s (gerechnet %.2f), Tempo %d km/h | am Gas nach %.2f s, naechstes Mal %+.2f s | %s" % [x, float(r), "gewonnen" if sieg else "verloren", f.t, p.t, p.ideal, b.st.speed * 3.6, m._wach, m._luft(), ende[-1][0].get("text_ende", "") if ende.size() else "-"]); if a.has("laut"): print("      ich:Mert  ", "  ".join(f.spur))
			var t := 0; while m._t < 9.0 and t < 700: await takt(1); t += 1
			var steht: float = R.lage(Vector2(b.global_position.x, b.global_position.z)).x; if soll: ok(m.figur.art == R.HAELT and R.lage(m.figur.punkt(m.figur._s, 0)).x < 200.0, "Mert steht wieder (%.0f m), ich %.0f m, er sagt: %s" % [m.figur._s, steht, gesagt[-1] if gesagt.size() else "-"])
func warte(bed: Callable, sek: float) -> bool:
	var t := 0; while not bed.call() and t < sek * 60.0: await takt(1); t += 1
	return bed.call()
func letzt() -> String: return str(ende[-1][0].get("text_ende", "")) if ende.size() else "-"
func t_faelle() -> void:
	g.state.freunde = {}; print(" Fruehstart"); await neu("s51"); ok(await an_die_linie(), "an der Linie"); g.state.money = 100.0
	for n in 3:
		if m._ich != "start": await stelle(R.START - R.BUG - .3, R.spieler_q()); await warte(func() -> bool: return m._ich == "start", 15.0)
		while m._ich == "start" and m.figur.los_t < -.4: await takt(1); b.drive = {gas = 1.0 if m.figur.los_t > -2.0 else 0.0}
		b.drive = {gas = 0.0, bremse = 1.0}; if n < 2: ok(m._ich == "linie" and m.ph == "linie" and ende.is_empty(), "%d. Mal zu frueh: zurueck an die Linie (%s)" % [n + 1, gesagt[-1]])
	ok(m._ich == "" and ende.size() == 1 and not m.rennt, "3. Mal zu frueh: Absage (%s | %s)" % [letzt(), gesagt[-1]]); ok(m.ph == "heim" and int(m.fach().get("nieder", 0)) == 0, "zaehlt nicht als Niederlage")
	print(" Sturz"); await neu("s51"); m._wahl = 1; g.state.money = 100.0; await an_die_linie(); await fahre(.2, "x"); _darf_stuerzen = true; b.crash.fall(b, 6.0, "wand"); await takt(30); ok(m._ich == "" and g.state.money == 100.0 and ende.size() == 1, "Sturz: Absage, Geld bleibt (%s | %s)" % [letzt(), gesagt[-1]]); _darf_stuerzen = false; await takt(5)
	print(" Wegfahren"); await neu("s51"); m._wahl = 1; g.state.money = 100.0; await an_die_linie(); await fahre(.2, "x"); await stelle(30.0, -40.0); ok(m._ich == "" and is_equal_approx(g.state.money, 90.0) and int(m.fach().nieder) == 1, "Wegfahren im Rennen: verloren, 10 Euro weg (%s)" % letzt())
	print(" Polizei"); await neu("s51"); m._wahl = 2; g.state.money = 100.0; await an_die_linie(); await fahre(.2, "x"); m.probe.polizei = true; await takt(30); ok(m._ich == "" and g.state.money == 100.0 and m.ph == "heim", "Polizei: Rennen aus, Geld bleibt (%s | %s)" % [letzt(), gesagt[-1]]); await neu("s51"); m._annehmen(); await takt(5); ok(m._ich == "" and m.ph == "da", "mit Polizei nimmt er kein Rennen an (%s)" % gesagt[-1]); m.probe.erase("polizei")
	print(" Auftrag"); await neu("s51"); await an_die_linie(); root.get_node("Events").mission_started.emit({titel = "Pizza", quelle = "jobs"}); await takt(5); ok(m._ich == "" and m.ph == "heim", "anderer Auftrag beginnt: Rennen aus (%s)" % gesagt[-1])
	print(" Nicht an die Linie"); await neu("s51"); g.state.freunde = {}; m._annehmen(); await stelle(-28.0, -.6); await warte(func() -> bool: return m._ich == "", 95.0); ok(m._ich == "" and ende.size() == 1 and int(m.fach().get("nieder", 0)) == 0, "wartet %.0f s, dann ist gut (%s | %s)" % [81.0, letzt(), gesagt[-1]])
	await neu("s51"); m._annehmen(); await takt(30); await stelle(150.0, -.6); await takt(10); ok(m._ich == "", "weggefahren vor dem Start: Absage (%s)" % letzt())
	print(" Menue und Tag"); await neu("s51"); await an_die_linie(); g.in_menu = true; await takt(5); ok(m._ich == "" and m.ph == "da" and not m.rennt, "Hauptmenue mitten drin: aufgeraeumt"); g.in_menu = false; await takt(10)
	await neu("s51"); g.state.hour = 12.0; ok(m.da(), "Hell, aber ich stehe daneben: er bleibt"); await stelle(30.0, -160.0); await takt(60); ok(not m.geladen and not m.da(), "Hell und keiner da: weg"); await stelle(4.0, -1.6); await takt(60); ok(not m.geladen, "Mittags steht er nicht da"); g.state.hour = 22.0; await takt(60); ok(m.geladen, "Abends wieder da")
func t_weg() -> void:
	await neu("s51"); m._setze("linie"); await warte(func() -> bool: return m.figur.art == R.LINIE, 20.0); ok(m.figur.art == R.LINIE, "steigt auf und rollt an die Linie"); m._setze("heim"); var t := 0; var lagen := []; var tief := 0.0; var schnell := 0.0; var alt: Vector3 = m.figur.st.transform.origin; var sprung := 0.0
	while m.ph == "heim" and t < 95 * 60:
		await takt(1); t += 1; var p: Vector3 = m.figur.st.transform.origin; sprung = maxf(sprung, p.distance_to(alt)); alt = p; schnell = maxf(schnell, m.figur.v)
		if t % 300 == 0: lagen.append("%.0f/%.0f" % [p.x, p.z])
	ok(m.ph == "da" and m.figur.art == R.STEHT and m.figur.st.transform.origin.distance_to(R.raum(R.PLATZ.x, R.PLATZ.y)) < .5, "Um den Block in %.0f s, steht wieder an seinem Platz" % (t / 60.0)); ok(sprung < .45, "springt nie (groesster Schritt %.2f m, hoechstens %.0f km/h)" % [sprung, schnell * 3.6]); print("      ", " ".join(lagen))
class Klotz extends Node3D:
	var x := 0
## Etwas steht ihm im Weg: Er muss vorbei, darf nichts beruehren, nicht springen und muss nach Hause kommen
func t_haengt() -> void:
	for f: Array in [["Moped auf der Rueckspur", [[150.0, 0.0]]], ["Moped dicht vor ihm", [[24.0, 0.0]]], ["zwei Mopeds", [[60.0, .3], [66.0, -1.4]]], ["alles zu", [[80.0, -3.6], [80.0, -2.0], [80.0, -.4], [80.0, 1.2], [80.0, 2.8]]], ["auf der Gegenspur", [[-1.0, 0.0]]], ["auf seinem Platz", [[-2.0, 0.0]]]]:
		await neu("s51"); m._setze("linie"); await warte(func() -> bool: return m.figur.art == R.LINIE, 20.0); await stelle(30.0, -9.0); m._setze("heim"); var l: Array = []; await takt(1)
		for z: Array in f[1]:
			var k := Klotz.new(); root.add_child(k); k.add_to_group("mitspieler"); l.append(k); var p: Vector2 = R.punkt(z[0], R.mert_q() + z[1] if z[0] < 40.0 else z[1])
			if z[0] == -1.0: p = m.figur._pf[int(m.figur._pf.size() * .6)]
			if z[0] == -2.0: p = R.punkt(R.PLATZ.x, R.PLATZ.y)
			k.global_position = R.raum(R.lage(p).x, R.lage(p).y)
		var t := 0; var nah := 99.0; var alt: Vector3 = m.figur.st.transform.origin; var sprung := 0.0; var steht_ := 0.0; var amax := 0.0
		while m.ph == "heim" and t < 100 * 60:
			await takt(1); t += 1; var o: Vector3 = m.figur.st.transform.origin; sprung = maxf(sprung, o.distance_to(alt)); alt = o; amax = maxf(amax, absf(m.figur._aus)); if m.figur.v < .1 and m.figur.art == R.HEIM: steht_ += 1.0 / 60.0
			for k: Node3D in l: nah = minf(nah, Vector2(k.global_position.x - o.x, k.global_position.z - o.z).length())
		ok(m.ph == "da" and m.figur.art == R.STEHT and sprung < .45 and (nah > 1.0 or f[0] == "alles zu"), "%-24s daheim nach %.0f s, stand davon %.0f s, naechster Abstand %.2f m, wich %.1f m aus, groesster Schritt %.2f m" % [f[0], t / 60.0, steht_, nah, amax, sprung]); for k: Node in l: k.queue_free()
	print(" Zeitgrenze"); await neu("s51"); m._setze("linie"); await warte(func() -> bool: return m.figur.art == R.LINIE, 20.0); await stelle(30.0, -60.0); m._setze("heim"); await takt(5); m.figur.set_meta("probe", 1); var z0 := 0
	while m.ph == "heim" and z0 < 95 * 60: m.figur._px = minf(m.figur._px, 100.0); await takt(1); z0 += 1
	ok(m.ph == "da" and m.figur.art == R.STEHT and z0 < 64 * 60, "kommt er gar nicht vom Fleck und sieht ihn keiner: nach %.0f s wieder da" % (z0 / 60.0)); m.figur.art = R.HEIM; m.ph = "da"; m.wunsch(kern.netz.ich(), "rennen", {}); ok(m.ph == "linie", "ein neues Rennen geht immer, auch wenn er noch unterwegs ist")
## Ist die Sperre dicht? Ein Wagen kommt in jedem Tempo und jedem Abstand auf die Haltelinie zu. Meldet takt() "ruhig", darf er nicht mehr auf die Strecke rollen
func t_sperre() -> void:
	var L: Node = await _verkehr(0.0); var v: Node = L.verkehr; var n: RefCounted = L.netz; var p := PackedVector2Array(); for s in range(4, 206, 6): p.append(R.punkt(s, R.MITTE))
	var S: GDScript = load("res://scripts/life/strasse_frei.gd"); var z: RefCounted = S.new(); z.an(v, p, R.vorn(), R.START - 4.0); var wege: Array = []; for c: int in z.quer.keys() + z.rein.keys(): if not z.zu.has(n.von[c]): wege.append(c)
	z.aus(); var zahl := 0; var ruhig := 0; var loch: Array = []
	for c: int in wege:
		for tempo: float in [3.0, 4.5, 6.0, 7.5, 9.0, 11.0, 13.0]:
			var d := tempo * tempo / 13.0 - 1.9
			while d < tempo * tempo / 9.0 + .2 * tempo + 1.5:
				for x: RefCounted in (v.wagen as Array).duplicate(): v.weg(x)
				z = S.new(); z.an(v, p, R.vorn(), R.START - 4.0); var w: RefCounted = v.setze("kombi", n.von[c], 6.0); var s: float = n.l[n.von[c]] - n.zurueck[c] - w.bug - d; d += .6
				if s < 1.0: z.aus(); continue
				v._abmelden(w); w.pfad = w.pfad.slice(0, w.pi + 1); w.pfad.append(c); v._verlaengern(w); v._melden(w); w.s = s; w.v = tempo; w.a_ist = 0.0
				var r: bool = z.takt(true); var drin := false; var t := 0
				while t < 200 and not drin and (v.wagen as Array).has(w) and (t < 30 or w.v > .05):
					await takt(1); t += 1; if t % 12 == 0: z.takt(true)
					drin = absf(R.lage(Vector2(w.p.x, w.p.z)).y - R.MITTE) < 4.2
				zahl += 1; ruhig += int(r); z.aus(); if r and drin: loch.append("Weg %d mit %.0f km/h aus %.1f m" % [c, tempo * 3.6, d - .6])
	ok(wege.size() > 2 and ruhig > 40 and loch.is_empty(), "%d Wege auf die Strecke, %d Anfahrten, %d mal ruhig gemeldet, davon doch noch hereingerollt %d %s" % [wege.size(), zahl, ruhig, loch.size(), ", ".join(loch.slice(0, 6))]); L.queue_free(); _kam_v = null; welt.sys.erase("life"); await takt(2)
func _verkehr(menge: float) -> Node:
	var L: Node = load("res://scripts/life/life.gd").new(); L.bilder = false; L.nur = ["parkend"]; welt.add_child(L); await L.build(welt); welt.sys.life = L; g.setze_regel("traffic", menge); g.state.hour = 20.0; L.verkehr.stunde = 18.0; _kam_v = L.verkehr; return L
## Echter Verkehr (life.gd) auf der Strecke: Kommt waehrend des Rennens ein Auto in den Weg? Dazu werden vor jedem Rennen Wagen auf die Zufahrten gesetzt. --offen: ohne Sperre, zum Vergleich
func t_strasse() -> void:
	var L: Node = await _verkehr(1.0); var v: Node = L.verkehr; var n: RefCounted = L.netz          # ohne Bild fragt verkehr.gd die Kamera nicht selbst ab, das macht takt()
	var spuren: Array = []; for s in range(4, 206, 6): var q: Dictionary = n.naechste_spur(R.punkt(s, R.MITTE), R.vorn(), 4.0); if not q.is_empty() and q.id < n.spuren and not spuren.has(q.id): spuren.append(q.id)
	var rein: Array = []; for c in range(n.spuren, n.teile.size()): if n.nach[c] in spuren and not n.von[c] in spuren: rein.append(c)
	print("      Spuren der Strecke %s, Zufahrten %s" % [spuren, rein.map(func(c: int) -> String: return "%d (%.0f m)" % [n.von[c], n.l[n.von[c]]])])
	ok(not spuren.is_empty(), "die Strecke liegt auf dem Spurnetz"); var drauf := 0; var rempler := 0; var zu_nah := 0; var gewartet := 0.0; var frueh := 0
	for k in int(a.get("mal", "4")):
		await neu("s51"); m._annehmen(); await stelle(R.START - R.BUG - .3, R.spieler_q()); if a.has("offen"): m._zu_t = 1.0e9
		for c: int in rein: var w: RefCounted = v.setze("kombi", n.von[c], maxf(3.0, n.l[n.von[c]] - 40.0 - 12.0 * k)); if w and not w.fest: v._abmelden(w); w.pfad = w.pfad.slice(0, w.pi + 1); w.pfad.append(c); v._verlaengern(w); v._melden(w)
		var w2: RefCounted = v.setze("kombi", spuren[0], 14.0 + 20.0 * k); var t := 0
		while not m._los and m._ich != "start" and t < 60 * 45: await takt(1); t += 1
		if not a.has("offen") and not m._zu.takt(true): frueh += 1; print("      Lauf %d: Startzeichen, obwohl noch einer kommt" % (k + 1))          # beim Startzeichen darf keiner mehr unterwegs auf die Strecke sein
		while m._ich != "start" and t < 60 * 45: await takt(1); t += 1
		var wer := ""; gewartet = maxf(gewartet, t / 60.0); var nah := 99.0; var mnah := 99.0; var max_ := 0; var wach := 0
		while m._ich in ["start", "renn"] and t < 60 * 90:
			await takt(1); t += 1; if m.figur.los_t > .25: wach += 1
			var l: Vector2 = R.lage(m._hier()); b.drive = {gas = 1.0 if m.figur.los_t > .25 else 0.0, lenk = clampf(-(l.y - R.spieler_q()) * .35 - R.lage(R.ANFANG + Vector2(b.linear_velocity.x, b.linear_velocity.z)).y * .35 - float(R.vorn().angle_to(Vector2(-b.global_basis.z.x, -b.global_basis.z.z))) * 2.2, -1.0, 1.0)}
			var da := 0
			for w: RefCounted in v.wagen:
				var q: Vector2 = R.lage(Vector2(w.p.x, w.p.z)); if absf(q.y - R.MITTE) > 4.2: continue
				if q.x > l.x - 3.0 and q.x < R.START + R.LANG + 20.0:
					da += 1; if wer == "": wer = ", das erste auf Teil %d (Spuren bis %d) bei %.0f m, quer %.1f, %.1f m/s, %.1f s nach dem Start, ich bei %.0f m" % [w.pfad[w.pi], n.spuren, q.x, q.y, w.v, m.figur.los_t, l.x]
				nah = minf(nah, Vector2(w.p.x, w.p.z).distance_to(m._hier())); var o: Vector3 = m.figur.st.transform.origin; mnah = minf(mnah, Vector2(w.p.x - o.x, w.p.z - o.z).length())
			max_ = maxi(max_, da)
		b.drive = {gas = 0.0, bremse = 1.0}; drauf += int(max_ > 0); rempler += int(nah < 2.6); zu_nah += int(mnah < 1.7)
		print("      Lauf %d: Start nach %.0f s, Autos auf der Strecke hoechstens %d, naechstes Auto zu mir %.1f m, zu Mert %.1f m, Mert verlor %.2f s, umgeleitet %d (%s)%s" % [k + 1, gewartet, max_, nah, mnah, m.figur.verlust, m._zu.umgeleitet, letzt(), wer]); await takt(60 * 6)
	ok(drauf == 0 and rempler == 0 and zu_nah == 0 and frueh == 0, "Autos vor uns in %d Laeufen, zusammengestossen %d, bei Mert zu nah %d, zu frueh losgelassen %d, laengstes Warten %.0f s" % [drauf, rempler, zu_nah, frueh, gewartet]); await neu("s51"); ok(m._zu.zu.is_empty() and spuren.all(func(t2: int) -> bool: return n.gut[t2] == 1), "danach ist die Strasse wieder offen")
	# Mert allein mit einem Auto, das mitten auf der Strecke steht: links am Rand (er zieht vorbei) und in der Mitte (er bremst)
	for f: Array in [["Auto links", -1.0], ["Auto genau vor ihm", 1.2]]:
		await neu("s51"); m._w = R.plan(g.stock_config("s51"), 5).w; m.figur.starten(m._w, 0.0); m.ph = "ziel"; m._t = 0.0; m._erg = {}; m.nr = 1; var w: RefCounted = v.setze("kombi", spuren[0], 40.0); var p: Vector2 = R.punkt(R.START + 60.0, R.MITTE + f[1]); v.set_physics_process(false); w.p = Vector3(p.x, w.p.y, p.y); w.h = R.vorn(); w.v = 0.0; var mn := 99.0; var qmax := 0.0; var vmin := 99.0
		for i in 60 * 14: await takt(1); w.p = Vector3(p.x, w.p.y, p.y); m._t = 0.0; m._gesagt = true; var o := R.lage(Vector2(m.figur.st.transform.origin.x, m.figur.st.transform.origin.z)) as Vector2; if absf(o.x - R.START - 60.0) < 2.4: mn = minf(mn, absf(o.y - R.MITTE - f[1])); vmin = minf(vmin, m.figur.v); qmax = maxf(qmax, o.y)
		var vorn: float = R.START + 60.0 - m.figur._s; ok(mn > 1.55 if f[0] == "Auto links" else vorn > 2.6, "%s: seitlich %.2f m daran vorbei, rechts bis %.1f m, steht am Ende %.1f m davor, verlor %.1f s" % [f[0], mn, qmax, vorn, m.figur.verlust]); v.weg(w); v.set_physics_process(true)
	_kam_v = null; welt.sys.erase("life"); L.queue_free(); await takt(3)
func t_danach() -> void:
	await neu("s51"); g.state.freunde = {mert = {getroffen = true, siege = 4.0, nieder = 2.0}}; g.state.money = 50.0; await an_die_linie(); await fahre(.2); ok(int(m.fach().siege) == 5 and bool(m.fach().get("respekt", false)), "fuenfter Sieg: Respekt"); await takt(60 * 8); var toast := "-"; for t: Array in toasts: if str(t[0]).contains("Respekt"): toast = t[1]
	ok(is_equal_approx(float(g.state.money), 90.0), "Belohnung %.0f Euro (%s | %s)" % [float(g.state.money) - 50.0, toast, gesagt[-1]])
	var post := func() -> int: return int(m.fach().get("post_nr", 0))
	await neu("s51"); g.state.freunde = {mert = {getroffen = true}}; await an_die_linie(); await fahre(1.5); m.fach().prahl_tag = 0; var n: int = post.call(); await stelle(4.0, -1.6); m._post_t = 1.0; await takt(120); ok(post.call() == n + 1 and int(m.fach().prahl) == 2, "nach der Niederlage prahlt er auf dem Handy: %s" % str(m.fach().post[0][1]))
	for i in 2: m.fach().prahl_tag = 0; g.state.hour = 15.0; await warte(func() -> bool: return int(m.fach().prahl) == 1 - i, 200.0)
	ok(int(m.fach().prahl) == 0, "noch zwei an den naechsten Tagen, dann ist Ruhe (%s)" % str(m.fach().post.map(func(q: Array) -> String: return q[1]))); g.state.hour = 22.0
	var alt: Dictionary = JSON.parse_string(JSON.stringify(g.state)); g.state = alt; await neu("s51"); ok(int(m.fach().nieder) == 1, "Spielstand gespeichert und geladen"); g.state.erase("freunde"); await neu("s51"); ok(await an_die_linie(), "alter Spielstand ohne Freunde laeuft")
	ok(not kern.frei() and kern.frei("mert"), "die anderen lassen einen in Ruhe, solange man faehrt")
	g.state.freunde = {}; m._ende(true, .4); ok(m.fach().siege == 1, "Zaehlt")
## Zwei Rechner, ohne Leitung: Der Gast bekommt nur die Zustaende
func t_netz() -> void:
	await neu("s51"); m.wunsch(77, "rennen", {}); ok(m.nr == 77 and m.ph == "linie" and m._ich == "", "Gast fordert ihn heraus: Der Gastgeber sieht zu, faehrt nicht selbst"); await takt(5); ok(m.ph == "heim", "Gast ist nicht (mehr) da: Mert faehrt heim")
	await neu("s51"); m._annehmen(); m.wunsch(77, "ab", {}); m.wunsch(77, "bereit", {w = [1, 2, 3]}); m.wunsch(77, "fertig", {sieg = true}); ok(m.ph == "linie" and not m._bereit, "Fremde koennen mein Rennen nicht beenden"); m.wunsch(kern.netz.ich(), "bereit", {w = ["x", NAN, 1e9]}); ok(not m._bereit, "Unsinn im Fahrplan wird abgelehnt")
	var Pa: GDScript = load("res://scripts/net/paket.gd"); await neu("s51"); m._w = R.plan(g.stock_config("s51"), 5).w; m.ph = "lauf"; m.nr = kern.netz.ich(); m._t = 6.0; m._vor = 4.0; var pa: PackedByteArray = Pa.text({t = "freunde", w = "mert", z = m.zustand()}); var z2: Dictionary = Pa.lies_text(pa) if Pa.has_method("lies_text") else JSON.parse_string(pa.slice(1).get_string_from_utf8())
	m.ph = "da"; m._w = PackedFloat32Array(); m.nimm(z2.z); ok(m._w.size() > 30 and absf(R.fertig_t(m._w) - 13.8) < .6 and pa.size() < 4000, "durch die Leitung: %d Bytes, Fahrplan kommt an (%.2f s)" % [pa.size(), R.fertig_t(m._w)]); await neu("s51")
	var w: Array = R.plan(g.stock_config("s51"), 5).w; m.nimm({ph = "lauf", nr = kern.netz.ich(), t = 6.0, w = w, vor = 4.0}); await takt(30); var s: float = R.lage(Vector2(m.figur.wo().x, m.figur.wo().z)).x; ok(s > R.START and s < R.START + 30.0, "Wer spaeter kommt, sieht ihn schon fahren (%.0f m)" % (s - R.START)); m.nimm({ph = "quatsch"}); m.nimm({}); ok(m.ph == "da", "leerer Zustand heisst: er steht da")
## Mit echter Oberflaeche, echten Auftraegen, Missionen, Konto: F ueber die Taste, Anzeige, Kegel und Marken danach wieder da
func t_ganz() -> void:
	var sy: Dictionary = {}; for f: String in ["res://scripts/career/economy.gd", "res://scripts/jobs/jobs.gd", "res://scripts/missions/missions.gd", "res://scripts/ui/ui.gd"]: var x: Node = load(f).new(); root.add_child(x); sy[f.get_file().get_basename()] = x
	for k: String in ["jobs", "missions"]: if sy[k].has_method("build"): await sy[k].build(welt)
	await process_frame; g.in_menu = false; sy.ui.start_game(); await takt(10); var j: Node = sy.jobs; var hud: Control = sy.ui.hud
	await neu("s51"); g.state.money = 100.0; await stelle(3.2, .4); await takt(60); ok(sy.ui.zone == "mert", "am Moped steht: %s | %s" % [sy.ui.zone_text(), str(sy.ui.zone_daten.get("titel", ""))])
	druck("trick2"); await takt(6); ok(str(sy.ui.zone_daten.get("titel", "")).begins_with("Einsatz 10"), "Taste 2: %s" % str(sy.ui.zone_daten.get("titel", ""))); los("trick2")
	druck("interagieren"); await takt(4); los("interagieren"); await takt(10); ok(m._ich == "linie" and not g.zu_fuss(), "F: Rennen angenommen, nicht abgestiegen (%s, zu Fuss %s)" % [m._ich, g.zu_fuss()]); ok(bool(j._fremd) and str(hud.auftrag.get("titel", "")) == "Rennen gegen Mert", "Tafel: %s | %s, %s" % [hud.auftrag.get("titel", ""), hud.auftrag.get("hinweis", ""), hud.auftrag.get("ziel_name", "")])
	await stelle(R.START - R.BUG - .3, R.spieler_q()); await warte(func() -> bool: return m._ich == "start", 15.0); await fahre(.25); ok(ende.size() == 1 and ende[0][1] and is_equal_approx(float(g.state.money), 110.0), "gewonnen, Geld %.0f (%s)" % [float(g.state.money), letzt()]); await takt(30); ok(not j._fremd and hud.auftrag.is_empty(), "danach sind Auftraege wieder frei")
	var geld: float = g.state.money; toasts.clear(); m._belohnen(); ok(is_equal_approx(float(g.state.money), geld + 40.0) and bool(sy.economy.besitzt("hlt_handy_cnc", "s51")), "Geschenk nach dem fuenften Sieg: %s" % str(toasts)); g.state.money = geld; m._belohnen(); ok(is_equal_approx(float(g.state.money), geld + 40.0), "hat er das Teil schon: nur Geld")
	await neu("s51"); m._wahl = 0; await stelle(3.2, .2); var z: Node3D = load("res://scripts/bike/zufuss.gd").new(); root.add_child(z); z.verbinde(b)
	b.drive = {}; await takt(90); var hin: Dictionary = z.hinweis_ab(); druck("absteigen"); await takt(3); los("absteigen"); await warte(func() -> bool: return z.zustand == 2, 4.0); ok(g.zu_fuss(), "abgestiegen mit U (%s)" % str(hin))
	var f: Vector3 = m.figur.steher.global_position; z._versetze(f + Vector3(R.vorn().x, 0, R.vorn().y) * 1.5); await takt(40); var h: Dictionary = z.hinweis(); druck("interagieren"); await takt(3); los("interagieren"); await takt(20); ok(m._ich == "linie", "zu Fuss angesprochen (%s): %s" % [str(h), str(hud.auftrag.get("hinweis", ""))]); await takt(60 * 20); ok(m._ich == "linie", "er wartet, bis ich mein Moped geholt habe")
## Echte Tasten, mit Absteigen (zufuss.gd): F kurz nimmt das Rennen an, F halten steigt ab, U steigt ab. Die Haltezeit misst zufuss.gd mit der echten Uhr
func t_tasten() -> void:
	var sy: Dictionary = {}; for f: String in ["res://scripts/career/economy.gd", "res://scripts/jobs/jobs.gd", "res://scripts/missions/missions.gd", "res://scripts/ui/ui.gd"]: var x: Node = load(f).new(); root.add_child(x); sy[f.get_file().get_basename()] = x
	for k: String in ["jobs", "missions"]: if sy[k].has_method("build"): await sy[k].build(welt)
	await process_frame; g.in_menu = false; sy.ui.start_game(); await takt(10); g.state.money = 100.0
	var z: Node3D = load("res://scripts/bike/zufuss.gd").new(); root.add_child(z); z.verbinde(b)
	for f: Array in [["F kurz", KEY_F, 90], ["F ganz kurz", KEY_F, 20], ["F halten", KEY_F, 620], ["U", KEY_U, 90], ["F kurz, noch am Rollen", KEY_F, 90], ["F zweimal schnell", KEY_F, 90]]:
		await neu("s51"); if g.zu_fuss(): z.aufsteigen(); await warte(func() -> bool: return not g.zu_fuss() and z.zustand == 0, 6.0)
		await stelle(3.2, .4); b.drive = {}; if f[0].contains("Rollen"): b.linear_velocity = Vector3(R.vorn().x, 0, R.vorn().y) * 1.5
		else: await takt(70)
		if f[0].contains("Rollen"): await takt(6)
		var zone: String = str(sy.ui.zone); var h: Dictionary = z.hinweis_ab(); await tippe(f[1], f[2]); if f[0].contains("zweimal"): await tippe(f[1], f[2])
		await takt(20); var an: bool = m._ich == "linie"; await warte(func() -> bool: return z.zustand == 2, 2.5); var zf: bool = g.zu_fuss(); var soll: bool = f[0].begins_with("F") and not f[0].contains("halten")
		ok(an == soll and (zf != soll or f[0].contains("zweimal")), "%-24s Zone '%s', Hinweis %s: Rennen %s, zu Fuss %s" % [f[0], zone, str(h), an, zf])
	await warte(func() -> bool: return z.zustand == 2, 4.0)
func tippe(k: Key, ms: int) -> void:
	for an: bool in [true, false]:
		var e := InputEventKey.new(); e.physical_keycode = k; e.keycode = k; e.pressed = an; Input.parse_input_event(e); var t0 := Time.get_ticks_msec(); await takt(3)
		while Time.get_ticks_msec() - t0 < ms: await takt(1); OS.delay_msec(4)
func druck(a_: String) -> void: var e := InputEventAction.new(); e.action = a_; e.pressed = true; Input.parse_input_event(e)
func los(a_: String) -> void: var e := InputEventAction.new(); e.action = a_; e.pressed = false; Input.parse_input_event(e)
class Wagen extends RefCounted:
	var p := Vector3.ZERO; var h := Vector2(1, 0); var v := 0.0
class Sicht extends RefCounted:
	var ja := false
	func _sichtbar(_p: Vector3) -> bool: return ja
class Leben extends Node:
	var l: Array = []; var verkehr := Sicht.new()
	func autos() -> Array: return l
	func weg(w: Variant) -> void: l.erase(w)
## Autos auf der Rennspur: ferne verschwinden, bei nahen wartet er, danach geht es los. Wie lange dauert das Bauen?
func t_verkehr() -> void:
	var le := Leben.new(); root.add_child(le); welt.sys.life = le; await neu("s51"); var fern := Wagen.new(); fern.p = R.raum(120.0, -.4); var nah := Wagen.new(); nah.p = R.raum(45.0, -.4); var neben := Wagen.new(); neben.p = R.raum(60.0, -6.0); le.l = [fern, nah, neben]; le.verkehr.ja = true
	m._annehmen(); await stelle(R.START - R.BUG - .3, R.spieler_q()); await warte(func() -> bool: return m._bereit, 15.0); await takt(180); ok(m._ich == "linie" and le.l == [nah, neben] or m._ich == "linie" and le.l.size() == 3, "ein Auto auf der Bahn: er wartet (%d Autos, %s)" % [le.l.size(), str(m._hud.get("hinweis", ""))])
	nah.p = R.raum(240.0, -.4); fern.p = R.raum(260.0, -.4); await warte(func() -> bool: return m._ich == "start", 3.0); ok(m._ich == "start" and le.l.has(neben), "Bahn frei: es geht los, das parkende Auto bleibt"); welt.sys.erase("life"); le.queue_free()
	await takt(5); var f: Node3D = R.new(); root.add_child(f); var t0 := Time.get_ticks_usec(); f.bauen(true); print("      Modell bauen %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0)); f.queue_free(); await takt(3)
	g.state.freunde = {}; ok(m.karte().is_empty(), "auf der Karte erst, wenn man ihn kennt"); kern.kennt("mert"); ok(m.karte().size() == 1, "danach abends ein Punkt"); g.state.hour = 12.0; ok(m.karte().is_empty(), "mittags nicht"); g.state.hour = 22.0
