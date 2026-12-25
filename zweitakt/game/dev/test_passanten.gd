extends SceneTree
## Fussgaenger-Dauertest ohne Bild: godot --headless --path game --script res://dev/test_passanten.gd -- [--min=10] [--saat=1] [--stunde=16] [--gehweg] [--zeilen=8]
## Ein Moped faehrt ordentlich auf der Strasse durch die Altstadt (oder mit --gehweg ueber die Gehwege). Gezaehlt wird:
##   beinahe = jemand ist einem Fahrzeug auf der Fahrbahn vor die Raeder gelaufen (weniger als 1 s, Streifen Fahrzeugbreite + 35 cm), selbst = er ging dabei selbst hinein
##   strasse = Sekunden auf der Fahrbahn ausserhalb eines Uebergangs, vor = beim Erschrecken quer vor das Moped oder auf die Fahrbahn gesprungen
const Leben := preload("res://dev/test_leben.gd")
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	var a := {}
	for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var game := root.get_node("Game"); game.settings.traffic = float(a.get("dichte", 1.0)); var w := Node3D.new(); root.add_child(w); var saat := int(a.get("saat", 1)); seed(saat)
	var l: Node3D = load("res://scripts/life/life.gd").new(); l.bilder = false; l.nur = ["passanten"]; w.add_child(l); await l.build(null); await process_frame; var v = l.verkehr; var ps = l.passanten
	var bo: Node = load("res://scripts/world/ground.gd").new(); bo._load_fields(); l.netz.boden = bo; v.boden = bo                 # Hoehen wie im Spiel: ohne sie sehen Leute und Autos einander nicht
	for n: Node in [l, v, ps]: n.set_process(false); n.set_physics_process(false)
	v.bilder = false; v.dichte = float(a.get("dichte", 1.0)); v.stunde = float(a.get("stunde", 16)); v._rng.seed = saat; ps._rng.seed = saat; ps.zeit(v.stunde, false)
	var pr := Leben.Ampel.new(); pr.a = JSON.parse_string(FileAccess.get_file_as_string("res://baked/props.json")).ampeln; root.add_child(pr); v.props = pr
	var m := Leben.Schein.new(); root.add_child(m); game.player = m; var geh := a.has("gehweg"); var zmax := int(a.get("zeilen", 8)); var dt := 1.0 / 30.0; var n := int(float(a.get("min", 10)) * 60.0 / dt)
	var rng := RandomNumberGenerator.new(); rng.seed = saat; var pos := Vector2(-20, 1000); var weg := PackedVector3Array(); var k := 0; var u := 0.0; var tempo := 0.0; var h := Vector2(0, 1); var z := {beinahe = 0, selbst = 0, moped = 0, strasse = 0.0, vor = 0, spruenge = 0, voll = 0, zug = 0.0, min_moped = 99.0, beruehrt = 0, quer = 0, strecke = 0.0}
	var wo_ := {}; var orte := {}; var alt := {}; var zul := {}; var auf := {}; var vm := {}; var zeit := 0; var tmax := 0; var leute := 0; var weit := 0.0; var steht := 0.0
	for f in n:
		v.props.t += dt
		if k + 2 >= weg.size():                                                                    # naechstes Ziel
			for _i in 40:
				var mi: Vector2 = [Vector2(-56, 893), Vector2(15, 1080), Vector2(-20, 980)][rng.randi() % 3]; var zi := mi + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(60, 260); var r = l.netz.route(pos, zi)
				if r.size() < 2: continue
				weg = l.netz.linie(r, 0.0, 1.0); k = 0; u = 0.0
				if weg.size() > 60: break
			if geh:                                                                                    # Gehwege statt Strasse
				var wo := -1; var bd := 1e9
				for i in l.netz.wege.size(): var d: float = ps._mitte[i].distance_to(pos) + rng.randf() * 90.0; if d < bd and d > 5.0 and ps._lang[i] > 45.0 and int(l.netz.wege[i][2]) == 0 and ps._mitte[i].distance_to(Vector2(-20, 980)) < 330.0: bd = d; wo = i
				weg = PackedVector3Array(); var vor := rng.randf() < .5
				for i in int(ps._lang[wo]): var q: Vector2 = ps._ort(wo, float(i) if vor else ps._lang[wo] - i)[0]; weg.append(Vector3(q.x, 0, q.y))
				k = 0; pos = Vector2(weg[0].x, weg[0].z)
		var p0 := Vector2(weg[k].x, weg[k].z); var p1 := Vector2(weg[k + 1].x, weg[k + 1].z); var soll := 9.0 if geh else 12.5; h = (p1 - p0).normalized() if p1.distance_squared_to(p0) > 1e-6 else h
		var kn := mini(k + 12, weg.size() - 2); var h2 := (Vector2(weg[kn + 1].x, weg[kn + 1].z) - Vector2(weg[kn].x, weg[kn].z)).normalized(); if h.dot(h2) < .9: soll = minf(soll, 6.0)
		if not geh: for x in v.wagen:                                                               # nicht in Autos hineinfahren
			var e := Vector2(x.p.x, x.p.z) - pos; var vo := e.dot(h); if vo > 0.0 and vo < tempo * 1.3 + 9.0 and absf(e.dot(Vector2(-h.y, h.x))) < 1.9 and x.h.dot(h) > -.3: soll = minf(soll, maxf(0.0, (vo - 5.5) * .8))
		tempo = move_toward(tempo, soll, dt * (3.0 if soll > tempo else 7.0)); u += tempo * dt; steht = steht + dt if tempo < .4 else 0.0
		if steht > 25.0: k = weg.size(); steht = 0.0; continue
		while k + 2 < weg.size() and u >= Vector2(weg[k].x, weg[k].z).distance_to(Vector2(weg[k + 1].x, weg[k + 1].z)): u -= Vector2(weg[k].x, weg[k].z).distance_to(Vector2(weg[k + 1].x, weg[k + 1].z)); k += 1
		p0 = Vector2(weg[k].x, weg[k].z); pos = p0 + h * u; z.strecke += tempo * dt
		m.st.transform = Transform3D(Basis.looking_at(Vector3(h.x, 0, h.y), Vector3.UP), Vector3(pos.x, bo.ground_y(pos.x, pos.y), pos.y)); m.st.velocity = Vector3(h.x, 0, h.y) * tempo; m.global_transform = m.st.transform; v.kamera = m.st.transform.origin; v.blick = Vector3(h.x, 0, h.y)
		v.schritt(dt); var t0 := Time.get_ticks_usec(); ps.schritt(dt, v.kamera, v.blick); var t := Time.get_ticks_usec() - t0; zeit += t
		if f > 60: tmax = maxi(tmax, t)
		leute += ps.leute.size()
		for x in v.wagen: if x.a_ist < -5.0: vm[x.nr] = vm.get(x.nr, 0) + 1; z.voll += 1 if vm[x.nr] == 1 else 0
		for x in ps.leute:
			var p := Vector2(x.p.x, x.p.z); var id: int = x.get_instance_id(); var ve: Vector2 = (p - alt[id]) / dt if alt.has(id) and p.distance_to(alt[id]) < .5 else Vector2.ZERO; alt[id] = p; z.zug += ve.length() * dt
			var sp: Dictionary = l.netz.naechste_spur(p, Vector2.ZERO, 1.5, true); var drauf := not sp.is_empty(); var ueber: bool = x.get("quert") == true or drauf and ve.length() > .3 and absf(ve.normalized().dot(sp.dir)) < .7
			if drauf and not ueber:
				z.strasse += dt
				if a.has("wo"): var sl := "Weg %d Art %d Zustand %d aussen %s Abstand %.1f %s" % [x.weg, l.netz.wege[x.weg][2], x.st, x.get("aussen"), sp.d, "Partner" if x.get("vor") != null or x.get("mit") != null else ""]; wo_[sl] = float(wo_.get(sl, 0.0)) + dt; if not orte.has(sl): orte[sl] = p.round()
			if ueber and drauf and not auf.has(id): auf[id] = 1; z.quer += 1
			if not drauf: auf.erase(id)
			if x.st == ps.SPRUNG and x.t <= dt * 1.01 and not zul.has([id, "s"]):
				zul[[id, "s"]] = f; z.spruenge += 1; var b: Vector2 = x.spr_b if x.get("spr_b") != null else p; var q0: float = (p - pos).dot(Vector2(-h.y, h.x)); var q1: float = (b - pos).dot(Vector2(-h.y, h.x)); var spb: Dictionary = l.netz.naechste_spur(b, Vector2.ZERO, 1.7, true)
				if not drauf and not spb.is_empty() or q0 * q1 < 0.0 and absf(q0) > .2 and p.distance_to(pos) < 25.0 and geh: z.vor += 1
			elif x.st != ps.SPRUNG: zul.erase([id, "s"])
			# Fahrzeuge: das Moped und alle Wagen
			var dm := p.distance_to(pos); if dm < z.min_moped: z.min_moped = dm
			if a.has("laut") and f % 12 == 0 and dm < 45.0:
				var l_: Array = x.get_meta("spur", []); l_.append("%.1f: vor %.1f quer %.1f Zustand %d Achtung %.1f Seite %.2f>%.2f Tempo %.1f" % [f * dt, (p - pos).dot(h), (p - pos).dot(Vector2(-h.y, h.x)), x.st, x.achtung, x.seite, x.quer_z, x.tempo]); x.set_meta("spur", l_.slice(-14))
			var fz: Array = [[pos, h, tempo, .35, 1.0, 0, 0.0]]
			for c in v.wagen: if absf(c.p.x - p.x) < 26.0 and absf(c.p.z - p.y) < 26.0: fz.append([Vector2(c.p.x, c.p.z), c.h, c.v, c.breit * .5, c.bug, c.nr, c.a_ist])
			for c: Array in fz:
				var e: Vector2 = p - c[0]; var vo: float = e.dot(c[1]) - c[4]; var la: float = absf(e.dot(Vector2(-c[1].y, c[1].x))); var key := [id, c[5]]
				if vo > -2.0 and vo < maxf(0.0, c[2] * 1.0) and la < c[3] + .35 and c[2] > 2.0 and (drauf or c[5] == 0):
					if not zul.has(key):
						var hinein: bool = ve.length() > .35 and ve.dot(Vector2(-c[1].y, c[1].x)) * signf(e.dot(Vector2(-c[1].y, c[1].x))) < -.3; z.beinahe += 1; z.selbst += 1 if hinein else 0; z.moped += 1 if c[5] == 0 else 0
						if zmax > 0: zmax -= 1; print("  %.0f s (%.0f, %.0f) %s Zustand %d%s, %s %.0f km/h, %.1f m davor, %.1f m daneben, geht %.1f m/s%s" % [f * dt, p.x, p.y, x.f.art, x.st, " quert" if x.get("quert") == true else "", "Moped" if c[5] == 0 else "Wagen %d" % c[5], c[2] * 3.6, vo, la, ve.length(), (" selbst" if hinein else "") + (" haelt %s zurueck %s Tempo %.1f a %.1f" % [x.qhalt, x.qzur, x.tempo, c[6]] if x.get("quert") == true else "")]); if a.has("laut"): print("        ", "\n        ".join(PackedStringArray(x.get_meta("spur", [])))) 
						if zmax > 0 and x.get("sp_i") != null: print("      Weg %d Art %d aussen %.0f Spur %.1f Luft %.1f Achtung %.1f Seite %.2f soll %.2f ri %d" % [x.weg, l.netz.wege[x.weg][2] if l.netz.wege[x.weg].size() > 2 else -1, x.aussen, ps._spurab[x.sp_i], ps._luft[x.sp_i], x.achtung, x.seite, x.quer_z, x.ri])
					zul[key] = f
				elif zul.has(key) and f - int(zul[key]) > 60: zul.erase(key)
				if vo > -c[4] * 2.0 and vo < 0.0 and la < c[3] and c[2] > 1.0 and not zul.has([id, c[5], "b"]): zul[[id, c[5], "b"]] = f; z.beruehrt += 1; if a.has("wo"): print("    beruehrt %.0f s (%.0f, %.0f) %s Zustand %d quert %s, Weg %d Art %d, %s %.0f km/h, %.1f m daneben, Spur %s" % [f * dt, p.x, p.y, x.f.art, x.st, x.get("quert"), x.weg, l.netz.wege[x.weg][2], "Moped" if c[5] == 0 else "Wagen %d" % c[5], c[2] * 3.6, la, sp.get("d", -1)], " ", pos.distance_to(p))
		if f % 900 == 0: await process_frame
	z.strasse = snappedf(z.strasse, .1); z.zug = roundi(z.zug); z.strecke = roundi(z.strecke); z.min_moped = snappedf(z.min_moped, .01)
	print("[Leute] %s min %s Saat %d: %s" % ["Gehwegfahrt" if geh else "Strassenfahrt", a.get("min", 10), saat, z]); print("  im Schnitt %.1f Leute, %.3f ms je Schritt, hoechstens %.1f; %s" % [leute / float(n), zeit / 1000.0 / n, tmax / 1000.0, ps.statistik])
	var ks := wo_.keys(); ks.sort_custom(func(c, d): return wo_[c] > wo_[d]); for c in ks.slice(0, 25): print("    %.1f s %s %s" % [wo_[c], c, orte[c]])
	quit()
