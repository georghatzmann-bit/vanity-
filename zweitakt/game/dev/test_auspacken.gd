extends SceneTree
## Pruefstand fuer Auspacken, Anbauen und Pflegen (ui/schraub_szene.gd, ui/schraub_pflege.gd, bike/werk_gang.gd, bike/teil_bild.gd, bike/paket_bild.gd)
## cd game && nice -n 5 godot --headless --path . --fixed-fps 60 --script res://dev/test_auspacken.gd [-- --mopeds=s51,ninja --slots=auspuff --kurz --laut --katalog --jedes]
## --katalog: nur jedes Teil des Katalogs auspacken lassen (Aufbau) und nachmessen, ob es wirklich in seinen Karton passt. --jedes: jedes Teil des Katalogs einmal ganz auspacken und anbauen
## Jeder Slot aus Katalog und Verschleiss, jedes Moped: laeuft durch, Dauer (Auspacken 6 bis 9, Anbauen 9 bis 16, Pflege 3 bis 8 s), Haende am Ziel, Teil sitzt am Ende am Moped, nichts bleibt liegen. Dazu Abbruch, Ueberspringen, zweites Mal schneller.
const S := preload("res://scripts/ui/schraub_szene.gd"); const V := preload("res://scripts/bike/verschleiss.gd")
const PAPPE := .45                          ## so lange (s, je Szene zusammen) darf die Mittellinie eines Unterarms hoechstens durch eine Wand oder Klappe des Kartons laufen, je Schritt und Klappe hoechstens .21: das sind einzelne Bilder beim Umgreifen, nie eine Haltung. Vor der Korrektur waren es bis zu 4,6 s
const RUMPF := .70                          ## so lange (s) darf ein Arm in einer Szene hoechstens tiefer als 4 cm im eigenen Koerper stecken (nur im schnellen Wechsel, nie in einer Haltung). Vor der Korrektur waren es bis zu 1,5 s
const KOPF := .050                          ## so tief darf der Kopf (Kugel 10 cm, mit Haaren) hoechstens in den Umriss eines Rades reichen: Haare streifen den Reifen. Vor der Korrektur ging er 20 cm tief mitten hindurch
const VERSTELLT := .48                      ## so viel vom Bild duerfen Ruecken, Schulter, Knie oder das andere Rad in der Nahaufnahme beim Loesen und Festziehen im Mittel verstellen. Vor der Korrektur waren es bis zu 100 %
const NAH := .60                            ## so lange (s, je Szene zusammen) darf ein Teil der Kopfmitte naeher als 9 cm kommen (Gesicht im Blech). Vor der Korrektur fegte der Kopf bis zu 1,2 s durch das Teil
const HAND := .030                           ## so weit darf die Hand hoechstens vom Griffpunkt weg sein, sobald sie dort ist (m)
const LANG_AB := 13.0; const LANG_BIS := 30.7          # 0.2.5: ein ganzer Einbau ist ein kleiner Film (20 bis 30 s, Kleinkram kuerzer)
var g: Node; var checks := 0; var fails := 0; var laut := false; var raum: Node3D; var wirt: Control; var schlimm := {}
func _initialize() -> void: _run.call_deferred()
func ok(n: String, w: bool, z := "") -> void:
	checks += 1; if not w: fails += 1; print("  FEHLER ", n, "  ", z)
	elif laut: print("  gut ", n, "  ", z)
func _opt(n: String) -> Array:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--" + n + "="): return Array(a.split("=")[1].split(","))
	return []
func _laden(m: String) -> bool:
	if raum: raum.zu(); raum.queue_free(); wirt.queue_free(); await process_frame
	g.state.bikes = {m: g.stock_config(m)}; g.state.current = m; wirt = Control.new(); wirt.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(wirt); raum = load("res://scripts/ui/raum3d.gd").new(); raum.auf(wirt, "studio"); raum.moped(m, g.state.bikes[m])
	for i in 6000:
		await process_frame; OS.delay_msec(2); if raum.visual and raum._soll.is_empty(): break
	return raum.visual != null
## Anbauen kommt im Spiel nur fuer Plaetze, die kaputtgehen koennen (garage.gd _handgriff). Traeger, Lenker und Sitzbank baut er nie in der Szene an
func _geht_kaputt(m: String, slot: String) -> bool:
	for x: Dictionary in V.daten().defekte: if str(x.slot) == slot and V._passt(x, m): return true
	return false
## Einen Auftrag ganz durchspielen. {dauer, hand (m), wo, ok, weg}
func _spiel(m: String, auf: Dictionary, bis := 99.0, was := "") -> Dictionary:
	var s: Node3D = S.new(); var e := {n = 0, ok = false}; s.fertig.connect(func(o: bool) -> void: e.n += 1; e.ok = o); s.start(raum, m, auf); s.set_process(false); var t := 0.0; var h := 0.0; var wo := ""; var dt := 1.0 / 20.0; var rumpf := 0.0; var rw := {}; var pappe := 0.0; var pw := {}; var rir := 0.0; var kir := 0.0; var hir := 0.0; var deck := 0.0; var dn := 0; var nah := 0.0; var nw := {}
	var luft := 0.0; for d: Variant in s.dinge: if not d.rel.is_empty() and str(auf.art) != "pflege": luft = maxf(luft, _luft(d))
	while e.n == 0 and t < 60.0:
		s.takt(dt); t += dt; if e.n == 0 and s.fehler() > h: h = s.fehler(); wo = s.schritt()
		if e.n == 0 and maxf(s.g.durch("l"), s.g.durch("r")) > .04: rumpf += dt; rw[s.schritt()] = rw.get(s.schritt(), 0.0) + dt
		if e.n == 0 and str(auf.art) != "pflege" and _kopf_luft(s) < .09: nah += dt; nw[s.schritt()] = nw.get(s.schritt(), 0.0) + dt
		if e.n == 0 and str(auf.art) != "anbauen": var pk := _durch_pappe(s); if pk != "": pappe += dt; pw[s.schritt() + "/" + pk] = pw.get(s.schritt() + "/" + pk, 0.0) + dt
		if e.n == 0 and str(auf.art) == "anbauen" and s.has_method("_ist_rad"):
			if s._ist_rad(): var q := _raeder(s); rir = maxf(rir, q.x); kir = maxf(kir, q.y); hir = maxf(hir, q.z)
			if s.schritt() in ["loesen", "festziehen"]: var c: Camera3D = s.kam; var o: Vector3 = c.global_position; deck += S._gedeckt(o, o - c.global_basis.z * o.distance_to(s.B), s._knochen() + (s._kugeln(false).filter(func(x: Array) -> bool: return x[1] == .13) if s._ist_rad() else []), c.fov); dn += 1
		if t >= bis and e.n == 0: s.call(was)
	if t > 2.0 and str(auf.art) == "anbauen" and str(auf.get("slot", "")) in ["reifen", "felgen"]: ok("%s %s Raeder nie ineinander" % [m, auf.slot], rir <= .004, "%.0f mm" % (rir * 1000.0)); ok("%s %s Kopf nicht im Rad" % [m, auf.slot], kir <= KOPF, "%.0f mm" % (kir * 1000.0)); ok("%s %s Rad rollt nicht durch die Hand" % [m, auf.slot], hir <= HAND, "%.0f mm" % (hir * 1000.0))          # die vordere Hand blieb stehen, das Rad lief hindurch (auf dem Foto gesehen)
	if dn > 5: ok("%s %s Nahaufnahme frei" % [m, auf.slot], deck / dn <= VERSTELLT, "%.0f %% verstellt" % (100.0 * deck / dn))
	if t > 2.0 and str(auf.art) in ["auspacken", "beides"]: ok("%s %s %s Arm nicht durch Kartonwand oder Klappe" % [m, str(auf.art), str(auf.get("slot", ""))], pappe <= PAPPE + .001 and (pw.is_empty() or float(pw.values().max()) <= .21), "%.2f s %s" % [pappe, pw])
	if t > 2.0 and (str(auf.art) in ["auspacken", "beides"] or str(auf.art) == "anbauen" and _geht_kaputt(m, str(auf.get("slot", "")))): ok("%s %s %s Kopf nicht im Teil" % [m, str(auf.art), str(auf.get("slot", ""))], nah <= NAH + .001, "%.2f s %s" % [nah, nw])
	if t > 2.0: ok("%s %s %s Arm nicht im eigenen Koerper" % [m, str(auf.art), str(auf.get("slot", ""))], rumpf <= RUMPF * (2.5 if str(auf.art) == "anbauen" and not str(auf.get("slot", "")) in _kann_kaputt() else 1.0), "%.2f s %s" % [rumpf, rw])          # Lenker, Armaturen, Design: baut man in 0.2.2 nie von Hand an (gehen nicht kaputt), dort ist es noch OFFEN: E Ride Lenker 1,65 s. Kommt das dazu (0.2.3), muss hier dieselbe Grenze gelten
	return {luft = luft, dauer = t, hand = h, wo = wo, ok = e.ok, n = e.n, soll = s.dauer()}
## Abstand (m) von der Kopfmitte zum naechsten Punkt eines Teils, das er gerade traegt oder das am Moped dran ist
func _kopf_luft(s: Node3D) -> float:
	if not s.g.kopf_nah.is_valid(): return 9.0
	var r: Node3D = s.g.r; var h: Vector3 = r.P[r.bi["head"]]; h += (h - (r.P[r.bi["neck_01"]] as Vector3)).normalized() * .07; var w: Vector3 = (s.g.lage() as Transform3D) * h; var d := 9.0
	for v: Vector3 in s.g.kopf_nah.call(w): d = minf(d, v.distance_to(w))
	return d
## Jedes Teil aus dem Katalog einmal ganz durch die Szene (--jedes): auspacken, und anbauen, wo der Platz kaputtgehen kann. Dauert je Moped 1 bis 2 Minuten
func _jedes(m: String) -> void:
	var n := 0
	for p: Dictionary in g.catalog.parts:
		if not m in p.get("fits", []) or not _opt("slots").is_empty() and not p.slot in _opt("slots"): continue
		for art: String in ["anbauen", "auspacken"] if p.slot in _kann_kaputt() else ["auspacken"]:
			var c: Dictionary = g.stock_config(m); if art == "anbauen": c.parts[p.slot] = p.id
			g.state.bikes[m] = c; raum.moped(m, c); await process_frame; n += 1
			var e := await _eins(m, {art = art, slot = p.slot, teil = p.id, schnell = false}); ok("%s %s %s Haende am Teil" % [m, p.id, art], e.n == 1 and e.ok and e.hand <= HAND, "%.0f mm bei %s" % [e.hand * 1000.0, e.wo])
	print("   %s: %d Laeufe durch die Szene" % [m, n]); g.state.bikes[m] = g.stock_config(m)
## Raeder als volle Scheiben: [so tief steckt eins im anderen, so tief der Kopf in einem, so tief Handgelenk oder Knoechel im wegrollenden] (m)
func _raeder(s: Node3D) -> Vector3:
	var iq: Basis = s.Q.inverse(); var mi: Vector3 = iq * ((s.neu.lo + s.neu.hi) * .5); var ax := (iq * Vector3.BACK).normalized(); var ho := (iq * Vector3.UP).normalized(); var ra: float = (s.neu.hi.y - s.neu.lo.y) * .5; var hb: float = (s.neu.hi.z - s.neu.lo.z) * .5; var o := Vector3.ZERO
	var tief := func(x: Transform3D, p: Vector3) -> float: var v := x.affine_inverse() * p - mi; var h := v.dot(ax); return minf(hb - absf(h), ra - (v - ax * h).length())
	var lg: Transform3D = s.g.lage(); var k: Vector3 = lg * (s.g.r.P[s.g.r.bi.head] as Vector3); k += (k - lg * (s.g.r.P[s.g.r.bi.neck_01] as Vector3)).normalized() * .07
	for d: Variant in [s.neu, s.alt]: if d.k.visible: o.y = maxf(o.y, .10 + tief.call(d.x, k))
	if s.schritt() == "wegrollen":
		for n: String in ["hand_l", "hand_r", "middle_01_l", "middle_01_r"]: o.z = maxf(o.z, tief.call(s.alt.x, lg * (s.g.r.P[s.g.r.bi[n]] as Vector3)))
	if s.neu.k.visible and s.alt.k.visible:
		for i in 32: for h: float in [-1.0, 0.0, 1.0]: for w: float in [1.0, .7]: o.x = maxf(o.x, tief.call(s.neu.x, s.alt.x * (mi + ax * hb * h + ho.rotated(ax, TAU * i / 32.0) * ra * w)))
	return o
## Geht ein Unterarm (Ellbogen bis Handgelenk) durch eine Wand (w0..3) oder Klappe (k0..3) des Kartons? "" = nein
func _durch_pappe(s: Node3D) -> String:
	var k: Node3D = s.paket if s.get("paket") != null and is_instance_valid(s.paket) else null
	if k == null or not k.is_inside_tree(): return ""
	var lg: Transform3D = s.g.lage(); var m: Vector3 = k.masse; var h := m * .5; var ti := minf(h.x, h.z) * .92
	for sd: String in ["l", "r"]:
		var a: Vector3 = lg * (s.g.r.P[s.g.r.bi["lowerarm_" + sd]] as Vector3); var b: Vector3 = lg * (s.g.r.P[s.g.r.bi["hand_" + sd]] as Vector3)
		for i in 4:
			var x: Transform3D = (k._kl[i] as Node3D).global_transform.affine_inverse(); var p := x * a; var q := x * b
			if p.y * q.y < 0.0:
				var z := p.lerp(q, p.y / (p.y - q.y)); var r: Rect2 = [Rect2(-h.x, 0, m.x, h.z), Rect2(-h.x, -h.z, m.x, h.z), Rect2(0, -h.z, ti, m.z), Rect2(-ti, -h.z, ti, m.z)][i]
				if r.has_point(Vector2(z.x, z.z)): return "k%d%s" % [i, sd]
			var y: Transform3D = k.global_transform.affine_inverse(); p = y * a; q = y * b; var ax := 2 if i < 2 else 0; var an := 0 if i < 2 else 2; var wo := h[ax] * (-1.0 if i % 2 == 0 else 1.0)
			if (p[ax] - wo) * (q[ax] - wo) < 0.0:
				var z := p.lerp(q, (wo - p[ax]) / (q[ax] - p[ax]))
				if z.y > 0.0 and z.y < m.y and absf(z[an]) < h[an]: return "w%d%s" % [i, sd]
	return ""
func _kann_kaputt() -> Array: return V.daten().defekte.map(func(x: Dictionary) -> String: return x.slot)
## Fasst er wirklich ans Teil oder in die Luft daneben? Abstand von der Handmitte zum naechsten Punkt auf dem Netz (m)
func _luft(d: Variant) -> float:
	var weit := 0.0; var pt := PackedVector3Array()
	for mi: Node in ([d.k] if d.k is MeshInstance3D else []) + d.k.find_children("*", "MeshInstance3D", true, false):
		var x: Transform3D = (d.k as Node3D).global_transform.affine_inverse() * (mi as Node3D).global_transform; var fl: PackedVector3Array = mi.mesh.get_faces() if mi.mesh else PackedVector3Array(); for i in range(0, fl.size() - 2, 3 * maxi(1, fl.size() / 15000)): for j in 3: pt.append(x * fl[i + j])
	if pt.is_empty(): return 0.0
	for s: String in d.rel:
		var o: Transform3D = d.rel[s]; var nah := INF; for i in range(0, pt.size() - 2, 3 * maxi(1, pt.size() / 15000)): for j in 3: nah = minf(nah, o.origin.distance_to(Geometry3D.get_closest_point_to_segment(o.origin, pt[i + j], pt[i + (j + 1) % 3])))
		weit = maxf(weit, nah)
	return weit
func _sicht() -> Dictionary:
	var o := {}; for k: String in raum.visual.kn: var n: Variant = raum.visual.kn[k]; if n is Node3D: o[k] = [(n as Node3D).visible, (n as Node3D).transform]
	return o
func _run() -> void:
	laut = "--laut" in OS.get_cmdline_user_args(); var kurz := "--kurz" in OS.get_cmdline_user_args(); g = root.get_node("Game"); g.state = g.new_state(); g.settings = g.default_settings(); g.in_menu = true
	var ms := _opt("mopeds"); if ms.is_empty(): ms = ["s51", "schwalbe", "jet", "ninja", "r125", "eride", "rocks"] if kurz else ["s51", "s50", "s51e", "sr50", "schwalbe", "star", "habicht", "jet", "ninja", "r125", "eride", "beta", "rocks", "fantic"].filter(func(x: String) -> bool: return not g.stock_config(x).is_empty())
	var nur := _opt("slots"); var v: Node = V.new(); v.stumm = true; v.process_mode = Node.PROCESS_MODE_DISABLED; root.add_child(v)
	for m: String in ms:
		if not await _laden(m): ok("Moped laedt " + m, false); continue
		if "--katalog" in OS.get_cmdline_user_args(): await _katalog(m); continue
		if "--jedes" in OS.get_cmdline_user_args(): await _jedes(m); continue
		var slots := {}; for sl: String in g.state.bikes[m].parts: slots[sl] = true
		for x: Dictionary in V.daten().defekte: if V._passt(x, m): slots[x.slot] = true
		print("== %s: %d Slots" % [m, slots.size()]); var vor := _sicht(); var k := 0
		for sl: String in slots:
			if not nur.is_empty() and not sl in nur: continue
			k += 1; var auf := {art = "anbauen", slot = sl, teil = "", schnell = false}; var e := await _eins(m, auf); ok("%s %s Hand liegt am Teil" % [m, sl], e.luft <= .066, "%.0f mm daneben" % (e.luft * 1000.0)); ok("%s %s anbauen laeuft durch" % [m, sl], e.n == 1 and e.ok, str(e)); ok("%s %s Dauer" % [m, sl], e.dauer >= LANG_AB and e.dauer <= LANG_BIS, "%.1f s" % e.dauer); ok("%s %s Haende am Teil" % [m, sl], e.hand <= HAND, "%.0f mm bei %s" % [e.hand * 1000.0, e.wo]); _merk(m + " " + sl, e)
			if sl in ["reifen", "felgen"]: e = await _eins(m, {art = "anbauen", slot = sl, teil = "", schnell = false, hinten = true}); ok("%s %s hinten anbauen" % [m, sl], e.n == 1 and e.ok and e.dauer >= LANG_AB and e.dauer <= LANG_BIS and e.hand <= HAND, "%.1f s, %.0f mm bei %s" % [e.dauer, e.hand * 1000.0, e.wo])          # das Hinterrad geht zur anderen Seite heraus
			if k % 4 == 1 or S.groesse(sl, m) == "gross": e = await _eins(m, {art = "auspacken", slot = sl, teil = "", schnell = false}); ok("%s %s auspacken" % [m, sl], e.n == 1 and e.ok and e.dauer >= 6.0 and e.dauer <= 9.3, "%.1f s" % e.dauer); ok("%s %s Haende am Karton" % [m, sl], e.hand <= HAND, "%.0f mm bei %s" % [e.hand * 1000.0, e.wo]); _merk(m + " Karton " + sl, e)
		var nach := _sicht(); var anders := []; for q: String in vor: if not nach.has(q) or nach[q][0] != vor[q][0] or not (nach[q][1] as Transform3D).is_equal_approx(vor[q][1]): anders.append(q)
		ok(m + " sieht danach aus wie vorher", anders.is_empty(), str(anders)); ok(m + " raeumt auf", root.get_tree().get_nodes_in_group("schraub_szene").is_empty() and raum.film == null)
		v._binde(g.state.bikes[m]); for x: Dictionary in v.pflege(m):
			var e := await _eins(m, {art = "pflege", punkt = x.id, slot = x.slots[0], schnell = false}); ok("%s Pflege %s" % [m, x.id], e.n == 1 and e.ok and e.dauer >= 3.0 and e.dauer <= 8.3, "%.1f s" % e.dauer); ok("%s Pflege %s Haende" % [m, x.id], e.hand <= HAND, "%.0f mm bei %s" % [e.hand * 1000.0, e.wo]); _merk(m + " Pflege " + x.id, e)
		nach = _sicht(); anders = []; for q: String in vor: if nach[q][0] != vor[q][0] or not (nach[q][1] as Transform3D).is_equal_approx(vor[q][1]): anders.append(q)
		ok(m + " nach der Pflege wie vorher", anders.is_empty(), str(anders))
	if "--katalog" in OS.get_cmdline_user_args() or "--jedes" in OS.get_cmdline_user_args(): print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100)); return
	# Zusammen, zweites Mal, Abbruch, Ueberspringen, einstellen, Pflegemittel, Kartons
	var m0: String = ms[-1]; var sl0 := "auspuff" if m0 != "eride" else "controller"; S._schon.clear(); var e1 := await _eins(m0, {art = "beides", slot = sl0}); ok("Auspacken und Anbauen 20 bis 31 s", e1.dauer >= 20.0 and e1.dauer <= 31.0, "%.1f s" % e1.dauer)
	var e2 := await _eins(m0, {art = "beides", slot = sl0}); ok("dasselbe Teil geht beim zweiten Mal schneller", e2.dauer < e1.dauer * .75, "%.1f gegen %.1f s" % [e2.dauer, e1.dauer])
	S._schon.clear(); await _eins(m0, {art = "auspacken", slot = sl0}, 1.0, "abbrechen"); var e4 := await _eins(m0, {art = "auspacken", slot = sl0}); ok("nach einem Abbruch wieder die ganze Bewegung", e4.dauer >= 6.0, "%.1f s" % e4.dauer)
	for q: Array in [["ueberspringen", true], ["abbrechen", false]]:
		for t: float in [.0, .4, 3.0, 7.5, 12.0]:
			var vor := _sicht(); var e := await _eins(m0, {art = "beides", slot = sl0, schnell = false}, t, q[0]); ok("%s nach %.1f s" % [q[0], t], e.n == 1 and e.ok == q[1], str(e)); var nach := _sicht(); var gut := true; for w: String in vor: gut = gut and nach[w][0] == vor[w][0]
			ok("%s nach %.1f s: Moped ganz" % [q[0], t], gut and raum.film == null and root.get_tree().get_nodes_in_group("schraub_szene").is_empty())
	var e3 := await _eins(m0, {art = "anbauen", slot = "vergaser", neu = false, schnell = false}); ok("nur einstellen 4 bis 9 s", e3.ok and e3.dauer > 4.0 and e3.dauer < 9.0, "%.1f s" % e3.dauer)
	for mi: String in ["kettenspray", "motoroel", "reiniger"]: var e := await _eins(m0, {art = "auspacken", slot = "", mittel = mi, groesse = "klein", schnell = false}); ok("Pflegemittel auspacken " + mi, e.ok and e.hand <= HAND, "%.0f mm bei %s, %.1f s" % [e.hand * 1000.0, e.wo, e.dauer])
	await _tuning(m0); await _wartet(m0); await _verteilt(m0)
	var gibt := await _eins(m0, {art = "anbauen", slot = "gibt_es_nicht", schnell = false}); ok("unbekannter Slot stuerzt nicht ab", gibt.ok)
	await _netz(m0)
	S.pakete(raum, [{slot = "auspuff", teil = ""}, {slot = "kerze", teil = ""}, {slot = "reifen", teil = ""}, {slot = "kolben", teil = ""}, {slot = "kolben", teil = ""}]); await process_frame; ok("hoechstens vier Kartons", root.get_tree().get_nodes_in_group("garage_pakete").size() == 4); S.pakete(raum, []); await process_frame; await process_frame; ok("Kartons wieder weg", root.get_tree().get_nodes_in_group("garage_pakete").is_empty())
	var l := schlimm.keys(); l.sort_custom(func(x: String, y: String) -> bool: return schlimm[x][0] > schlimm[y][0]); for q: String in l.slice(0, 12): print("  Hand am weitesten weg: %-28s %.0f mm bei %s" % [q, schlimm[q][0] * 1000.0, schlimm[q][1]])
	print("\n%d Pruefungen, %d Fehler" % [checks, fails]); quit(mini(fails, 100))
## Jedes Teil, das man fuer dieses Moped kaufen kann: es liegt eins im Karton, und es ragt nirgends durch Wand oder Deckel (der Deckel ist am Anfang zu)
func _katalog(m: String) -> void:
	var T := load("res://scripts/bike/teil_bild.gd"); var n := 0
	for p: Dictionary in g.catalog.parts:
		if not m in p.get("fits", []): continue
		var s: Variant = S.new(); s.start(raum, m, {art = "auspacken", slot = p.slot, teil = p.id, schnell = false}); s.set_process(false); n += 1
		var da: bool = s.neu != null and T.punkte(s.neu.k).size() >= 12; ok("%s %s liegt im Karton" % [m, p.id], da)
		if da:
			var b: AABB = (s.paket_x.affine_inverse() * s.neu.x * Transform3D(s.Q.inverse(), Vector3.ZERO)) * AABB(s.neu.lo, s.neu.hi - s.neu.lo); var ma: Vector3 = s.paket.masse; var raus := maxf(maxf(-ma.x * .5 - b.position.x, b.end.x - ma.x * .5), maxf(-ma.z * .5 - b.position.z, b.end.z - ma.z * .5)); raus = maxf(raus, maxf(-b.position.y, b.end.y - ma.y))
			ok("%s %s passt in den Karton" % [m, p.id], raus <= .004, "%.0f mm draussen, Teil %s, Karton %s" % [raus * 1000.0, b.size.snapped(Vector3.ONE * .01), ma.snapped(Vector3.ONE * .01)])
		s.abbrechen(); if n % 8 == 0: await process_frame
	print("   %s: %d Teile aus dem Katalog" % [m, n])
## Bestelltes Tuningteil: im Karton liegt genau dieses Teil und nicht das alte, und am Moped bleibt solange alles, wie es war
func _tuning(m: String) -> void:
	var c: Dictionary = g.state.bikes[m]; var n := 0; var gleich := []; var vor := _sicht()
	for sl: String in ["auspuff", "endtopf", "sitzbank", "lenker", "griffe"]:
		for p: Dictionary in g.catalog.parts:
			if p.slot != sl or not m in p.get("fits", []) or str(c.parts.get(sl, "")) in ["", p.id] or str(p.id).ends_with("_ohne") or str(p.get("visual", "")) in ["", "stock"]: continue
			var s: Node3D = S.new(); s.start(raum, m, {art = "auspacken", slot = sl, teil = p.id, schnell = false}); s.set_process(false); n += 1
			if not s.anders: gleich.append(p.id)
			s.abbrechen(); await process_frame; break
	var nach := _sicht(); var gut := true; for w: String in vor: gut = gut and nach.has(w) and nach[w][0] == vor[w][0]
	if m == "rocks": gleich.erase("roc_sit_bezug")          # der Bezug gehoert zum grossen Sitz: im Karton liegt ein Bild davon
	ok("Tuningteil: im Karton liegt das bestellte (%d Teile)" % n, gleich.is_empty(), str(gleich)); ok("Tuningteil: das Moped bleibt solange, wie es war", gut)
## Das Moped wird gerade erst geladen (Paket fuer ein anderes): die Szene wartet, faengt dann an und laesst sich auch vorher abbrechen
func _wartet(m: String) -> void:
	var pr: bool = raum.is_processing(); raum.set_process(false); raum._soll = [m]; var s: Node3D = S.new(); var e := {n = 0}; s.fertig.connect(func(_o: bool) -> void: e.n += 1); s.start(raum, m, {art = "auspacken", slot = "kerze" if m != "eride" else "kette", teil = "", schnell = false}); s.set_process(false)
	s._process(.02); var da: bool = s.laeuft(); raum._soll = []; s._process(.02); ok("wartet, bis das Moped steht", not da and s.laeuft() and e.n == 0); s.abbrechen(); await process_frame
	raum._soll = [m]; s = S.new(); s.fertig.connect(func(_o: bool) -> void: e.n += 1); s.start(raum, m, {art = "auspacken", slot = "kerze", teil = "", schnell = false}); s.abbrechen(); raum._soll = []; await process_frame; ok("Abbruch beim Warten", e.n == 2 and root.get_tree().get_nodes_in_group("schraub_szene").is_empty(), str(e)); raum.set_process(pr)
## In der Garage verteilt die Szene ihren Aufbau auf mehrere Bilder (gleich = false). So lange ist sie unsichtbar und am Moped sitzt das echte Teil. Danach ist alles wie beim Aufbau am Stueck, und abbrechen geht auch mittendrin
func _verteilt(m: String) -> void:
	for auf: Dictionary in [{art = "auspacken", slot = "raeder" if m != "eride" else "kette", teil = "", schnell = false}, {art = "anbauen", slot = "auspuff" if m != "eride" else "controller", teil = "", schnell = false}]:
		var pr: bool = raum.is_processing(); raum.set_process(false); var v := S.new() as Node3D; v.start(raum, m, auf.duplicate()); v.set_process(false); var soll := [v.plan.size(), snappedf(v.dauer(), .01), v.dinge.size()]; v.abbrechen(); await process_frame
		var e := {n = 0}; var s: Node3D = S.new(); s.gleich = false; s.fertig.connect(func(_o: bool) -> void: e.n += 1); s.start(raum, m, auf.duplicate()); s.set_process(false); var bilder := 0; var gut := true; var zu := 0
		while not s.laeuft() and bilder < 20:
			gut = gut and not s.visible; for n: Variant in s._versteckt: gut = gut and (n as Node3D).visible
			s._process(.016); bilder += 1; zu = s._versteckt.size()
		var ist := [s.plan.size(), snappedf(s.dauer(), .01), s.dinge.size()]; ok("%s %s: Aufbau verteilt, vorher nichts zu sehen" % [m, auf.art], gut and s.visible and bilder >= 4, "%d Bilder, %d echte Teile" % [bilder, zu]); ok("%s %s: verteilt gleich wie am Stueck" % [m, auf.art], ist == soll, "%s / %s" % [ist, soll]); s.abbrechen(); await process_frame
		s = S.new(); s.gleich = false; s.fertig.connect(func(_o: bool) -> void: e.n += 1); s.start(raum, m, auf.duplicate()); s.set_process(false); s._process(.016); s._process(.016); var teile: Array = s._versteckt.duplicate(); s.abbrechen(); var da := true
		for n: Variant in teile: da = da and (n as Node3D).visible
		await process_frame; ok("%s %s: Abbruch mitten im Aufbau" % [m, auf.art], e.n == 2 and da and root.get_tree().get_nodes_in_group("schraub_szene").is_empty(), str(e)); raum.set_process(pr)
## Mitspieler (net/mitschrauben.gd): was die Szene meldet, kommt beim anderen als Knien mit den Haenden am Teil an
class Bike extends Node3D:
	var rider: Node3D
	var visual: Node3D
class Mitsp extends Node3D:
	var n: Node3D
	var fuss: RefCounted = null
class Netz extends Node:
	const MAX := 8
	var players := {}; var gastgeber := true; var ich := 1; var arten := {}; var _pid := {}; var raus: Array = []
	func an_alle(d: Dictionary, _s := true, _o := 0) -> void: raus.append(d.duplicate())
	func _an(_z: int, d: Dictionary, _s := true) -> void: raus.append(d.duplicate())
func _netz(m: String) -> void:
	var Mit: GDScript = load("res://scripts/net/mitschrauben.gd"); var net := Netz.new(); root.add_child(net); var gast := Netz.new(); gast.gastgeber = false; gast.ich = 2; root.add_child(gast)
	var s: Node3D = S.new(); s.start(raum, m, {art = "anbauen", slot = "auspuff" if m != "eride" else "controller", teil = "", schnell = false}); s.set_process(false); var t := 0.0
	while t < 14.0 and s.is_inside_tree(): s.takt(.05); t += .05; Mit.takt(net, .05)
	if is_instance_valid(s) and s.is_inside_tree(): s.abbrechen()
	await process_frame; Mit.takt(net, .05); var knie := net.raus.filter(func(d: Dictionary) -> bool: return d.a == 1); ok("Netz: meldet Knien und Ende", not knie.is_empty() and net.raus[-1].a == 0 and net.raus.size() <= 14, "%d Nachrichten, zuletzt %s" % [net.raus.size(), net.raus[-1] if net.raus else {}])
	if knie.is_empty(): return
	ok("Netz: Nachricht gilt", Mit.sauber(knie[0]).size() == 8 and Mit.sauber({a = 1, x = "weg"}).is_empty() and Mit.sauber({a = 1, x = 99.0, z = 0.0, g = 0.0, k = 1.0, p = 0.0, q = 0.0, r = 0.0}).get("x", 0.0) <= 2.5, str(knie[0]))
	var b := Bike.new(); root.add_child(b); b.visual = Node3D.new(); b.add_child(b.visual); b.rider = load("res://scripts/bike/rider.gd").new(); b.add_child(b.rider); b.rider.setup("fahrer", null); b.rider.set_process(false); var k := Mitsp.new(); k.n = b; root.add_child(k); b.global_position = Vector3(3, 0, 5); b.rotation.y = 1.1; gast.players = {1: {knoten = k}}
	Mit.jetzt = {}; Mit.takt(gast, .02); gast.arten["schraubt"].call(1, knie[0]); var weit := 0.0; for i in 150: Mit.takt(gast, .02); if i > 90: weit = maxf(weit, maxf(Mit.leute[1].gang.fehler.l, Mit.leute[1].gang.fehler.r))
	var ge: RefCounted = Mit.leute[1].gang; ok("Netz: der andere sieht ihn knien, Haende am Teil", b.rider.get("gang") == ge and ge.kk > .95 and weit < .06, "kk %.2f, Hand %.0f mm" % [ge.kk, weit * 1000.0]); ok("Netz: er kniet neben dem Moped", ge.ort.distance_to(b.global_position) < 1.8 and ge.ort.distance_to(b.global_position) > .25, str(ge.ort))
	gast.arten["schraubt"].call(1, {t = "schraubt", nr = 1, a = 0}); for i in 60: Mit.takt(gast, .02)
	ok("Netz: danach sitzt er wieder", b.rider.get("gang") == null and Mit.leute.is_empty()); gast.arten["schraubt"].call(1, knie[0]); for i in 10: Mit.takt(gast, .02)
	for i in 450: Mit.takt(gast, .02)
	ok("Netz: ohne Nachricht hoert es nach 8 s auf", Mit.leute.is_empty()); for x: Node in [net, gast, b, k]: x.queue_free()
func _merk(n: String, e: Dictionary) -> void: schlimm[n] = [e.hand, e.wo]
func _eins(m: String, auf: Dictionary, bis := 99.0, was := "") -> Dictionary: var e := _spiel(m, auf, bis, was); await process_frame; return e
