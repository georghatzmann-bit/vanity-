extends SceneTree
## Kennzeichen und Ruecklicht: jedes Moped x jeder Halter x jedes Ruecklicht x kleines und grosses Schild (alles rund 30 Sekunden).
##   godot --headless --path . --script res://dev/test_schild.gd [-- --bike=s51,sr50] [--mm] [--gepaeck]      --mm = Lage von Schild und Lampe in Millimetern mit ausgeben, --gepaeck = grosses Schild auch mit jedem Traeger, Koffer und jeder Tasche
## Geprueft wird je Kombination (Masse in mm, Ansicht genau von hinten = Moped-Laengsachse):
##   VERDECKT   Schild und Leuchte liegen in der Ansicht von hinten uebereinander   ·   BERUEHRT  sie kommen sich naeher als 2 mm
##   BLINKER    das Schild verdeckt einen hinteren Blinker zu mehr als einem Fuenftel oder beruehrt ihn (jeder Halter x jeder Blinker)
##   AUSPUFF    das Schild kommt einem Auspuff naeher als 5 mm (jeder Halter x jeder Auspuff)
## und je Halter: DAVOR = Schraube, Ring oder Blech steht im Schriftfeld vor dem Schild   ·   LOSE = nichts haelt das Schild (naechstes Netz weiter als 3 mm)
const R := 2.0                                                              ## Raster der Ansicht von hinten
const GX := 200; const GY := 420; const X0 := -200.0; const Y0 := 150.0       ## Bildfeld: x -200..200, Hoehe 150..990
const ABSTAND := 2.0
var _fehler := 0; var _mm := false

func _initialize() -> void: _los.call_deferred()
func _los() -> void:
	var a := {}; for s in OS.get_cmdline_user_args(): var kv := s.trim_prefix("--").split("=", true, 1); a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_mm = a.has("mm"); var t0 := Time.get_ticks_msec(); var g: Node = root.get_node("Game"); var n := 0
	var liste: PackedStringArray = str(a.get("bike", "s51,s50,s51e,schwalbe,star,habicht,sr50,beta,eride,jet,ninja,r125")).split(",")
	for id: String in liste:
		var v: Node3D = load("res://scripts/bike/bike_visual.gd").new(); root.add_child(v); var c0: Dictionary = g.stock_config(id); var halter := []; var lampen := []; var last := []; var blinker := []; var rohre := []
		for p: Dictionary in g.catalog.parts:
			if not id in p.fits: continue
			if p.slot == "kennzeichen": halter.append(p.id)
			elif p.slot == "gepaeck" and a.has("gepaeck"): last.append(p.id)
			elif p.slot == "ruecklicht": lampen.append(p.id)
			elif p.slot == "blinker": blinker.append(p.id)
			elif p.slot == "auspuff": rohre.append(p.id)
		var L := {}
		for l: String in lampen:
			var c: Dictionary = c0.duplicate(true); c.parts.ruecklicht = l; v.setup(id, c); await process_frame; var q := _lampe(v); if not q.is_empty(): L[l] = q
		var K := {}
		for l: String in blinker:
			var c: Dictionary = c0.duplicate(true); c.parts.blinker = l; v.setup(id, c); await process_frame; var q := _blinker(v); if not q.is_empty(): K[l] = q
		var Q := {}
		for l: String in rohre: var c: Dictionary = c0.duplicate(true); c.parts.auspuff = l; v.setup(id, c); await process_frame; Q[l] = _rohr(v)
		for h: String in halter:
			for gross: bool in [false, true]:
				var c: Dictionary = c0.duplicate(true); c.parts.kennzeichen = h; c["kennzeichen"] = {text = "PF ZT 26" if gross else "071 ZWT", farbe = "blau", art = "gross" if gross else "versicherung"}
				v.setup(id, c); await process_frame; var s := _schild(v); var wo := "%s %s %s" % [id, h, "gross" if gross else "klein"]
				if s.is_empty():
					if h.ends_with("ohne"): continue
					_melde(wo + ": KEIN SCHILD"); continue
				if _mm: print("  %s Schild x %.0f..%.0f Hoehe %.0f..%.0f laengs %.0f..%.0f" % [wo, s.lo.x, s.hi.x, s.lo.y, s.hi.y, s.lo.z, s.hi.z])
				for t: String in _davor(v, s): _melde("%s: DAVOR %s" % [wo, t])
				for q: String in last:                                                # Traeger, Koffer und Taschen: steht etwas vor dem Schild?
					if not gross: break
					c.parts.gepaeck = q; v.setup(id, c); await process_frame; var sq := _schild(v); n += 1
					if sq.is_empty(): continue
					for t: String in _davor(v, sq): _melde("%s mit %s: DAVOR %s" % [wo, q, t])
				if not last.is_empty() and gross: c.parts.gepaeck = c0.parts.get("gepaeck", ""); v.setup(id, c); await process_frame; s = _schild(v)
				var los := _halt(v, s); if los > 3.0: _melde("%s: LOSE, naechstes Netz %.0f mm weg" % [wo, los])
				for l: String in L:
					n += 1; var f := 0; var la: Dictionary = L[l]
					for i: int in s.bild: if la.bild.has(i): f += 1
					if f > 2: _melde("%s mit %s: VERDECKT %.0f mm2, %s vorn" % [wo, l, f * R * R, "Lampe" if la.hi.z > s.hi.z else "Schild"])
					if absf(s.mi.x) < 60.0 and s.mi.y > la.mi.y: _melde("%s mit %s: DARUEBER, das Schild sitzt ueber dem Ruecklicht" % [wo, l])
					var d := INF
					for p: Vector3 in la.p: d = minf(d, _zum_schild(p, s))
					if d < ABSTAND: _melde("%s mit %s: BERUEHRT, Abstand %.1f mm" % [wo, l, d])
				var KH := K                                                           # R125: die hinteren Blinker sitzen am Halter und wandern mit ihm, also am echten Halter messen
				if (v.get_script() as Script).get_script_constant_map().get("HECKBLINKER", {}).has(id) and h != str(c0.parts.kennzeichen):
					KH = {}
					for l: String in blinker: c.parts.blinker = l; v.setup(id, c); await process_frame; var q := _blinker(v); if not q.is_empty(): KH[l] = q
					c.parts.blinker = c0.parts.blinker; v.setup(id, c); await process_frame; s = _schild(v)
				for l: String in KH:
					n += 1
					for la: Dictionary in KH[l]:
						var f := 0; for i: int in s.bild: if la.bild.has(i): f += 1
						if f > .2 * la.bild.size() and s.hi.z > la.lo.z: _melde("%s mit %s: BLINKER %s zu %.0f Prozent verdeckt" % [wo, l, "links" if la.mi.x < 0.0 else "rechts", 100.0 * f / maxf(1.0, la.bild.size())])
						var d := INF
						for p: Vector3 in la.p: d = minf(d, _zum_schild(p, s))
						if d < ABSTAND: _melde("%s mit %s: BLINKER beruehrt, Abstand %.1f mm" % [wo, l, d])
				var nah := AABB(s.lo - Vector3.ONE * 6.0, s.hi - s.lo + Vector3.ONE * 12.0)
				for l: String in Q:
					n += 1; var d := INF
					for p: Vector3 in Q[l]: if nah.has_point(p): d = minf(d, _zum_schild(p, s))
					if d < 5.0: _melde("%s mit %s: AUSPUFF, Abstand %.1f mm" % [wo, l, d])
		if _mm:
			for l: String in L: print("  %s %s Lampe x %.0f..%.0f Hoehe %.0f..%.0f laengs %.0f..%.0f" % [id, l, L[l].lo.x, L[l].hi.x, L[l].lo.y, L[l].hi.y, L[l].lo.z, L[l].hi.z])
		v.queue_free(); await process_frame
	print("Schild und Ruecklicht: %d Kombinationen, %d Fehler, %.0f s" % [n, _fehler, (Time.get_ticks_msec() - t0) / 1000.0]); quit(1 if _fehler else 0)

func _melde(t: String) -> void: _fehler += 1; print("FEHLER ", t)

## alle sichtbaren Netze als [Name, Lage in mm, Netz]
func _netze(v: Node3D) -> Array:
	var o := []; var inv: Transform3D = v.model.global_transform.affine_inverse()
	for n: MeshInstance3D in v.model.find_children("*", "MeshInstance3D", true, false):
		if n.is_visible_in_tree() and n.mesh: o.append([str(n.name), (inv * n.global_transform).scaled(Vector3.ONE * 1000.0), n])
	return o

static func _dreiecke(m: Mesh, i: int) -> PackedVector3Array:
	var a := m.surface_get_arrays(i); var p: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var x: Variant = a[Mesh.ARRAY_INDEX]; if x == null or (x as PackedInt32Array).is_empty(): return p
	var o := PackedVector3Array(); for j: int in x: o.append(p[j])
	return o

func _lampe(v: Node3D) -> Dictionary:
	var f := PackedVector3Array()
	for q: Array in _netze(v):
		var na: String = q[0]; var mi: MeshInstance3D = q[2]; var gehaeuse := na.begins_with("ruecklicht__")
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i); if gehaeuse or m and m.resource_name == "licht_hinten" and not na.begins_with("gepaeck") and not na.begins_with("kennzeichen"): 
				var t := (q[1] as Transform3D) * _dreiecke(mi.mesh, i)
				for j in range(0, t.size(), 3): if t[j].z > 300.0: f.append(t[j]); f.append(t[j + 1]); f.append(t[j + 2])      # nicht die Kontrollleuchte im Tacho
	return _form(f) if not f.is_empty() else {}

## Glaeser der hinteren Blinker, links und rechts getrennt
func _blinker(v: Node3D) -> Array:
	var f := [PackedVector3Array(), PackedVector3Array()]
	for q: Array in _netze(v):
		var na: String = q[0]; var mi: MeshInstance3D = q[2]
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i); if m == null or not m.resource_name in ["blinker", "lauf"]: continue
			var t := (q[1] as Transform3D) * _dreiecke(mi.mesh, i)
			for j in range(0, t.size(), 3):
				if t[j].z < 300.0: continue
				var s := 0 if t[j].x < 0.0 else 1; f[s].append(t[j]); f[s].append(t[j + 1]); f[s].append(t[j + 2])
	return f.filter(func(x: PackedVector3Array) -> bool: return not x.is_empty()).map(_form)

## Punkte des Auspuffs hinter der Mitte des Mopeds, auf 3 mm ausgeduennt
func _rohr(v: Node3D) -> PackedVector3Array:
	var sieb := {}
	for q: Array in _netze(v):
		if not str(q[0]).contains("auspuff"): continue
		var mi: MeshInstance3D = q[2]
		for i in mi.mesh.get_surface_count():
			for p in (q[1] as Transform3D) * (mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array): if p.z > 300.0: sieb[Vector3i((p / 3.0).round())] = p
	return PackedVector3Array(sieb.values())

func _schild(v: Node3D) -> Dictionary:
	for q: Array in _netze(v):
		var mi: MeshInstance3D = q[2]
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i); if m == null or m.resource_name != "schild": continue
			var t := (q[1] as Transform3D) * _dreiecke(mi.mesh, i); var s := _form(t)
			var nn := Vector3.ZERO                                              # Blick auf die Schrift: Mittel aller nach aussen zeigenden Flaechen
			for j in range(0, t.size(), 3): var k := (t[j + 2] - t[j]).cross(t[j + 1] - t[j]); if k.z > absf(k.x) * .3 or absf(k.x) > k.length() * .8 and signf(k.x) == signf(s.mi.x) and absf(s.mi.x) > 50.0: nn += k
			if nn == Vector3.ZERO: nn = Vector3.BACK
			nn = nn.normalized(); var r := Vector3.UP.cross(nn).normalized(); var h := nn.cross(r); var b := Basis(r, h, nn); var lo := Vector3.INF; var hi := -lo
			for p in t: var w := p * b; lo = lo.min(w); hi = hi.max(w)
			var w := PackedVector3Array(); for p in t: w.append(p * b)
			var hm := {}                                                       # Vorderseite des (leicht gewoelbten) Blechs: Hoehe je 3-mm-Feld
			for j in range(0, w.size(), 3):
				var n2 := (w[j + 2] - w[j]).cross(w[j + 1] - w[j]); if n2.z < .3 * n2.length(): continue
				var k0 := w[j].min(w[j + 1]).min(w[j + 2]); var k1 := w[j].max(w[j + 1]).max(w[j + 2])
				for x in range(floori(k0.x / 3.0), floori(k1.x / 3.0) + 1):
					var z := w[j].z - (n2.x * ((x + .5) * 3.0 - w[j].x)) / n2.z                                    # das Blech ist nur quer gewoelbt
					for y in range(floori(k0.y / 3.0), floori(k1.y / 3.0) + 1): hm[Vector2i(x, y)] = maxf(hm.get(Vector2i(x, y), -INF), clampf(z, k0.z, k1.z))
			s.basis = b; s.blo = lo; s.bhi = hi; s.netz = mi; s.nr = i; s.vorn = hm; return s
	return {}

## Umriss in der Ansicht von hinten (Rasterfelder), Kasten und Punkte
func _form(t: PackedVector3Array) -> Dictionary:
	var lo := Vector3.INF; var hi := -lo; var b := {}
	for p in t: lo = lo.min(p); hi = hi.max(p)
	for j in range(0, t.size(), 3):
		var p := Vector2(t[j].x, t[j].y); var q := Vector2(t[j + 1].x, t[j + 1].y); var r := Vector2(t[j + 2].x, t[j + 2].y); var f := (q - p).cross(r - p); if absf(f) < .01: continue
		var a := p.min(q).min(r); var e := p.max(q).max(r)
		for y in range(maxi(0, ceili((a.y - Y0) / R - .5)), mini(GY - 1, floori((e.y - Y0) / R - .5)) + 1):
			for x in range(maxi(0, ceili((a.x - X0) / R - .5)), mini(GX - 1, floori((e.x - X0) / R - .5)) + 1):
				var c := Vector2(X0 + (x + .5) * R, Y0 + (y + .5) * R); var u := (q - p).cross(c - p) / f; var w := (r - q).cross(c - q) / f; var z := (p - r).cross(c - r) / f
				if u >= 0.0 and w >= 0.0 and z >= 0.0: b[y * GX + x] = true
	var sieb := {}; for p in t: sieb[Vector3i((p / 1.5).round())] = p
	return {lo = lo, hi = hi, mi = (lo + hi) * .5, bild = b, p = PackedVector3Array(sieb.values())}

static func _zum_schild(p: Vector3, s: Dictionary) -> float:
	var w := p * (s.basis as Basis); return (w - w.clamp(s.blo, s.bhi)).length()

## Netze, die im Schriftfeld (12 mm Rand oben und unten, 8 mm an den Seiten) vor dem Blech stehen; die beiden Schrauben des Schilds selbst sitzen oben im Rand
func _davor(v: Node3D, s: Dictionary) -> Array:
	var o := []; var lo: Vector3 = s.blo; var hi: Vector3 = s.bhi; var kasten := AABB(s.lo - Vector3.ONE * 40.0, s.hi - s.lo + Vector3.ONE * 80.0)
	for q: Array in _netze(v):
		var mi: MeshInstance3D = q[2]; var x: Transform3D = q[1]; if not (x * mi.get_aabb()).intersects(kasten): continue
		if mi == s.netz: continue
		for i in mi.mesh.get_surface_count():
			var z := 0; var vor := -INF; var a := Vector3.INF; var e := -a
			for p in x * (mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				var w := p * (s.basis as Basis)
				if w.x > lo.x + 8.0 and w.x < hi.x - 8.0 and w.y > lo.y + 12.0 and w.y < hi.y - 14.0 and w.z > lo.z and w.z < hi.z + 60.0:
					var f: float = w.z - float((s.vorn as Dictionary).get(Vector2i(floori(w.x / 3.0), floori(w.y / 3.0)), INF)); if f > .15: z += 1; a = a.min(w); e = e.max(w); vor = maxf(vor, f)
			if z > 2: o.append("%s (%d Punkte) %.0f..%.0f mm von links, %.0f..%.0f mm von oben, steht %.1f mm vor" % [q[0], z, a.x - lo.x, e.x - lo.x, hi.y - e.y, hi.y - a.y, vor])
	return o

## Abstand vom Schild zum naechsten Netz, das nicht selbst zum Schild gehoert
func _halt(v: Node3D, s: Dictionary) -> float:
	var d := INF; var kasten := AABB(s.lo - Vector3.ONE * 30.0, s.hi - s.lo + Vector3.ONE * 60.0)
	for q: Array in _netze(v):
		var mi: MeshInstance3D = q[2]; var x: Transform3D = q[1]; if mi == s.netz or not (x * mi.get_aabb()).intersects(kasten): continue
		for i in mi.mesh.get_surface_count():
			var t := x * _dreiecke(mi.mesh, i)
			for j in range(0, t.size(), 3):
				d = minf(d, _zum_schild(t[j], s)); d = minf(d, _zum_schild((t[j] + t[j + 1] + t[j + 2]) / 3.0, s)); if d < .5: return d
	return d
