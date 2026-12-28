extends RefCounted
## PFLEGE AM MOPED (gehoert zu schraub_szene.gd): baut den Plan aus Schritten fuer Kette, Reifendruck, Kerze, Luftfilter, Bremsen, Oel, Kuehlwasser, Riemen und Stecker. Je 4 bis 8 s.
## z ist immer die Szene. Alles rechnet im Platz des Fahrers z.Pj (x rechts, z zu ihm hin), Handlagen macht werk_gang.griff.
const Gang := preload("res://scripts/bike/werk_gang.gd"); const T := preload("res://scripts/bike/teil_bild.gd"); const Z := preload("res://scripts/world/zapfsaeule.gd")
const U := Vector3.UP
## Name in der Szene -> [Aufnahmen, dB, Tonhoehe]: nur echte Aufnahmen, die schon im Spiel sind
const TON := {paket = ["paket", 0.0, 1.0], papier = ["kleidung", 1.0, 1.25], ablegen = ["tank_greif", -3.0, .92], teil_los = ["tank_haengt", -5.0, .9], teil_einbau = ["teil_einbau", -3.0, 1.0], ratsche_kurz = ["ratsche", -4.0, 1.0], schrauber = ["kupplung_hebel", 0.0, 1.15], spray = ["spraydose", 0.0, 1.0], pumpe = ["sprung_zisch", -11.0, .8], klopf = ["koerper", -9.0, 1.5], wisch = ["kleidung", 1.0, .95], stecker = ["tank_steckt", -2.0, 1.2], dreh = ["kupplung_hebel", -3.0, .9], oel = ["tank_rauscht", -7.0, 1.3],
	klick = ["blinker_aus", 2.0, 1.1], blink = ["blinker_an", 2.0, 1.0], klimper = ["tank_haengt", -9.0, 1.9], feder = ["tank_haengt", -6.0, 1.5], hebel = ["kupplung_hebel", 1.0, .9], feder_tief = ["gabel_schlag", -7.0, 1.0], kette = ["kette_sprung", -9.0, 1.25], freilauf = ["kette_sprung", -11.0, 1.5], schieben = ["kleidung", 0.0, .7], kick = ["kick", -2.0, 1.0], anspringen = ["anspringen", -3.0, 1.0], anspringen_beta = ["anspringen_beta", -3.0, 1.0], jet_anlasser = ["jet_anlasser", -3.0, 1.0], hupe = ["hupe_50er", -8.0, 1.0]}

static func klang(z: Node3D, n: String, _o: Vector3, laut := 1.0) -> void:
	var s := z.get_tree().get_first_node_in_group("sfx") if z.is_inside_tree() else null; if s == null: return
	if n == "tritt": s.play("schritt_hart", null, linear_to_db(clampf(laut, .05, 1.0)) - 7.0); return
	var q: Array = TON.get(n, []); if q.is_empty(): return
	s.play(q[0], null, q[1], q[2])

# ---------------------------------------------------------------- Bausteine
static func _ort(z: Node3D, b: Vector3, s: float, ab := .56, quer := .07) -> void:
	z.s_ = s; z.wo = "s"; z.a = z.M.basis * Vector3(s, 0, 0); z.Pj.basis = Basis(U, atan2(z.a.x, z.a.z)); z.Q = z.Pj.basis.inverse() * z.M.basis; z.B = b; z.steht = b.y - z._boden0 > .8; z.Pj.origin = Vector3(b.x, z._boden0, b.z) + z.a * ab - z.Pj.basis.x * quer
	var x: Transform3D = z.Pj * Transform3D(Basis.IDENTITY, Vector3(.06, 0, .62)); z.g.setze(Vector3(x.origin.x, z._hoehe(x.origin), x.origin.z), z.Pj.basis.get_euler().y)
static func _bild(z: Node3D, nah := false) -> void:
	if nah: z.nach(.26, func() -> void: z._kn_vor = z._knochen()); z.nach(.38, z._nah)          # erst wenn er sich hinbeugt: dann weiss die Kamera, wo Kopf und Arme sind
	else: z._ganz(true)
## Ding an einer Hand fuehren
static func _fuehre(z: Node3D, d: RefCounted, s: String, x: Callable, w := .4, f := "umarmung", hoch := .03) -> void: z.hand(s, func(u: float) -> Transform3D: return (x.call(u) as Transform3D) * (d.rel[s] as Transform3D), w, f, hoch)
static func _slot_ort(z: Node3D, l: Array) -> Array:          ## [Weltpunkt, Seite] des ersten Slots, den das Moped kennt
	for slot: String in l:
		var f: Dictionary = T.finde(z.visual, slot, -1.0); if f.is_empty(): continue
		var m: Vector3 = f.mitte; var s := signf(m.x) if absf(m.x) > .035 else -1.0; var b: AABB = f.box; return _davor(z, z.M * Vector3(b.end.x if s > 0.0 else b.position.x, m.y, m.z), s)
	var o: Vector3 = z._fokus(l[0]); var q: float = float((z.visual.fokus(l[0]) as Dictionary).get("seite", 0.0)) if z.visual.has_method("fokus") else 0.0; var se := signf(o.x) if absf(o.x) > .035 else (q if q != 0.0 else -1.0); return _davor(z, z.M * Vector3(se * maxf(absf(o.x), .10), o.y, o.z), se)
## Liegt die Stelle hinter einer Verkleidung, wird aussen davor gearbeitet: nichts greift durchs Blech
static func _davor(z: Node3D, p: Vector3, s: float) -> Array: z.a = z.M.basis * Vector3(s, 0, 0); var w: float = z._aussen(p); return [p + z.a * clampf(w, 0.0, .18), s]
static func _rad(z: Node3D, hinten: bool) -> Array: var f: Dictionary = T.finde(z.visual, "reifen", -1.0, hinten); return [z.M * (f.mitte as Vector3), (f.box as AABB).size.y * .5, f.knoten[0], Vector3((f.box as AABB).size.x, 0, 0)] if not f.is_empty() else [z.M * Vector3(0, .28, .6 if hinten else -.6), .28, null, Vector3(.08, 0, 0)]
static func _nebel(z: Node3D, farbe: Color, gr: float, menge: int, tempo: float, streu: float, leben: float) -> CPUParticles3D:
	var p := CPUParticles3D.new(); var q := QuadMesh.new(); q.size = Vector2.ONE * gr; var m := StandardMaterial3D.new(); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.vertex_color_use_as_albedo = true; m.disable_receive_shadows = true; var g := GradientTexture2D.new(); g.fill = GradientTexture2D.FILL_RADIAL; g.fill_from = Vector2(.5, .5); g.fill_to = Vector2(.5, .02); g.width = 32; g.height = 32; var v := Gradient.new(); v.set_color(0, Color.WHITE); v.set_color(1, Color(1, 1, 1, 0)); g.gradient = v; m.albedo_texture = g; q.material = m
	p.mesh = q; p.amount = menge; p.lifetime = leben; p.emitting = false; p.direction = Vector3(-1, 0, 0); p.spread = streu; p.initial_velocity_min = tempo * .7; p.initial_velocity_max = tempo; p.gravity = Vector3(0, -.3, 0); p.color = farbe; p.damping_min = tempo; p.damping_max = tempo * 1.6; p.local_coords = false; var k := Curve.new(); k.add_point(Vector2(0, .3)); k.add_point(Vector2(1, 1.6)); p.scale_amount_curve = k; var gf := Gradient.new(); gf.set_color(0, Color.WHITE); gf.set_color(1, Color(1, 1, 1, 0)); p.color_ramp = gf; z.add_child(p); return p
static func _anfang(z: Node3D, tief := .6) -> void:
	z._geh("hingehen", z.Pj, func() -> void: z.blick_z = (func() -> Vector3: return z.B); _bild(z))
	if not z.steht: z._s("hinknien", .75, func() -> void: z.g.knie = 1.0; z.g.tief = tief)
static func _schluss(z: Node3D, sek := .9) -> void: z._s("fertig", sek, func() -> void: _bild(z); z.frei("", .4); z.g.knie = 0.0; z.g.tief = 0.0)
## Sprueh- oder Oeldose in der rechten Hand: Griff um die Dose, Zeigefinger oben
static func _dose(z: Node3D, art: String) -> RefCounted:
	var d: RefCounted = z.ding(T.werkzeug(art), Transform3D.IDENTITY); var x := _dose_x(z, Vector3.ZERO, 0.0); var R: Vector3 = z.Pj.basis.x; var tief := -.075 if art == "spray" else -.135; var r := .034 if art == "spray" else .036; var p := x * Vector3(.012 if art == "spray" else 0.0, tief, 0) + R * r
	d.rel.r = x.affine_inverse() * Gang.griff("r", p, -z.a * .92 - R * .30 + U * .12, -R); z.nimm(d, "r"); return d
## Duese bei B + ab, Strahl zu B, um kipp nach vorn geneigt
static func _dose_x(z: Node3D, p: Vector3, kipp: float) -> Transform3D: var b := Basis(z.a, U, (z.a as Vector3).cross(U)); return Transform3D(Basis(z.Pj.basis.x, -kipp) * b, p)
static func _halte(z: Node3D, d: RefCounted, hoch := 1.08) -> void: _fuehre(z, d, "r", func(_u: float) -> Transform3D: return (z.g.lage() as Transform3D) * Transform3D(Basis(Vector3(0, 0, 1), U, Vector3(-1, 0, 0)), Vector3(.23, hoch, -.30)), .05, "umarmung", 0.0)

# ---------------------------------------------------------------- Die Arbeiten
static func plane(z: Node3D, punkt: String) -> void:
	match punkt:
		"kette", "riemen": _kette(z, punkt == "riemen")
		"reifen": _reifen(z)
		"kerze": _kerze(z)
		"filter": _filter(z)
		"bremsen": _bremsen(z)
		"strom": _strom(z)
		"getriebe": _giessen(z, ["getriebe", "gehaeuse", "motordeckel", "variomatik"], Color("#b98a34"))
		"wasser": _giessen(z, ["kuehlung", "kuehler", "zylinder"], Color("#4fa86a"))
		_: _giessen(z, ["oel", "motordeckel", "gehaeuse"], Color("#a8741f"))

## Kette spruehen: linke Hand dreht das Hinterrad weiter, rechte haelt die Dose ruhig auf die Kette
static func _kette(z: Node3D, riemen: bool) -> void:
	var w := _rad(z, true); var o: Array = _slot_ort(z, ["variomatik"] if riemen else ["kette", "kettenrad"]); var s: float = o[1]; var mitte: Vector3 = w[0]; var r: float = w[1]; var hebt := 0.0
	var b: Vector3 = (o[0] as Vector3) if riemen else mitte + z.M.basis * Vector3(s * .055, .052, -.14); _ort(z, b, s, .58 if riemen or s > 0.0 else .53, .02 if riemen else (-.20 if s < 0.0 else .02)); var M0: Transform3D = z.M
	# Schwalbe: das Rad steckt unter dem Blech, da kommt keine Hand hin. Dann stuetzt er sich aussen ab und faehrt mit der Dose die Kette entlang
	var blech: float = -1.0 if riemen else z._aussen(mitte + U * (r + .06)); var zu_ := blech > .09
	# auf dem Hauptstaender: das Hinterrad ist einen Fingerbreit in der Luft, sonst koennte es sich nicht drehen
	var vis: Node3D = z.visual; var alt: Transform3D = vis.transform; z.rueck.append(func() -> void: if is_instance_valid(vis): vis.transform = alt)
	var vorn: Vector3 = _rad(z, false)[0]; vorn.y = z._boden0; var kipp := Transform3D(Basis(M0.basis.x, -.017), Vector3.ZERO); var hoch := func(e: float) -> void: var k := Basis(M0.basis.x, -.017 * e); vis.global_transform = Transform3D(k, vorn - k * vorn) * (vis.get_parent() as Node3D).global_transform * alt
	var rad: Node3D = w[2]; var rad0 := rad.transform if rad else Transform3D.IDENTITY; if rad: z.rueck.append(func() -> void: if is_instance_valid(rad): rad.transform = rad0)
	var dreh := [0.0, 0.0]; hebt = kipp.basis.get_euler().x
	var d := _dose(z, "spray"); var nb := _nebel(z, Color(.93, .93, .90, .30), .035, 26, .55, 9.0, .34); var R: Vector3 = z.Pj.basis.x; var achse: Vector3 = M0.basis.x; var hin := signf((M0.basis.z).dot(R)); var hoch_v := U * (absf(hebt) * (mitte - vorn).length())
	var kante := clampf((w[3] as Vector3).x * .5 - .03, .012, .04)          # breiter Reifen: vorn an der Kante anfassen statt darueber hinweg
	var reif := func(w_: float) -> Transform3D:          # Hand auf der Lauffläche, w_ = Winkel ab oben nach hinten
		var n := Basis(achse, -w_) * U if hin < 0.0 else Basis(achse, w_) * U; var ta: Vector3 = n.cross(achse).normalized(); var p: Vector3 = mitte + hoch_v + n * (r + .006 - kante * kante * 6.0) + z.a * kante; return Gang.griff("l", p, -z.a * .90 + n * -.25 + ta * .1, -n)
	z._geh("hingehen", z.Pj, func() -> void: z.blick_z = (func() -> Vector3: return z.B); _bild(z); _halte(z, d), func(u: float) -> void: hoch.call(u))
	z._s("hinknien", .75, func() -> void: hoch.call(1.0); z.g.knie = 1.0; z.g.tief = .75 if riemen or s > 0.0 else .40)
	var duese := func(_u: float) -> Transform3D: return _dose_x(z, z.B + hoch_v + z.a * .125 + U * .045, .30)
	# Riemen: die Linke wischt mit dem Lappen ueber den Deckel
	var wisch := func(u: float) -> Transform3D: return Gang.griff("l", z.B + hoch_v - R * (.115 + .022 * cos(u * TAU)) + U * (.022 * sin(u * TAU) - .02) + z.a * .012, -z.a * .30 + U * .80 + R * .35, -z.a)
	var stuetz := func(_u: float) -> Transform3D: return Gang.griff("l", mitte + hoch_v + U * (r + .05) - R * .10 + z.a * (blech + .010), U * .75 + R * .25 - z.a * .12, -z.a)
	if riemen: var la: RefCounted = z.ding(T.werkzeug("lappen"), Transform3D.IDENTITY); var h0 := wisch.call(0.0) as Transform3D; la.rel.l = Transform3D(Basis(R, z.a, R.cross(z.a)), h0.origin - z.a * .004).affine_inverse() * h0; z.nimm(la, "l")
	z._s("greifen", .50, func() -> void: _bild(z, true); _fuehre(z, d, "r", duese, .45); z.hand("l", (func(_u: float) -> Transform3D: return wisch.call(0.0)) if riemen else stuetz if zu_ else (func(_u: float) -> Transform3D: return reif.call(-.25)), .45, "offen" if riemen or zu_ else "umarmung", .04))
	for k in 3:
		z._s("spruehen", 1.05, func() -> void:
			dreh[0] = dreh[1]; _fuehre(z, d, "r", duese if not zu_ else (func(u: float) -> Transform3D: return (duese.call(u) as Transform3D).translated(-R * .05 * sin(PI * u))), .05, "umarmung", 0.0); nb.emitting = true; if k != 1: z.klang("spray")
			if riemen: z.hand("l", wisch, .05, "offen", 0.0); return
			if zu_: return
			z.hand("l", func(u: float) -> Transform3D: var zu := smoothstep(0.0, .70, u); var ab := smoothstep(.70, 1.0, u); var x: Transform3D = reif.call(-.25 + .55 * (zu - ab)); x.origin += U * .035 * sin(PI * ab); return x, .05, "umarmung", 0.0),
		func(u: float) -> void: nb.global_position = d.x * Vector3(-.10, -.004, 0); nb.global_basis = d.x.basis; dreh[1] = 0.0 if riemen or zu_ else dreh[0] + .55 * smoothstep(0.0, .70, u) + .16 * smoothstep(.70, 1.0, u); if rad: rad.transform = rad0 * Transform3D(Basis(Vector3.RIGHT, dreh[1] * (1.0 if hin >= 0.0 else -1.0) * (1.0 if hin >= 0.0 else -1.0)), Vector3.ZERO))
	z._s("fertig", .95, func() -> void: _bild(z); nb.emitting = false; z.frei("l", .4); _halte(z, d); (z.haende.r as Object).set("w", .5); z.g.knie = 0.0; z.g.tief = 0.0, func(u: float) -> void: hoch.call(1.0 - u))

## Reifendruck: Standpumpe steht schon am Rad, vier ruhige Hübe mit dem Oberkoerper, dann ein Blick auf die Anzeige
static func _reifen(z: Node3D) -> void:
	var w := _rad(z, false); var s := -1.0; var m: Vector3 = w[0]; _ort(z, m, s, .72, -.10); z.steht = true; var Pj: Transform3D = z.Pj; var pu := Pj * Transform3D(Basis(U, PI / 2), Vector3(0, 0, -.36))
	var fuss := T.werkzeug("pumpe"); z.add_child(fuss); fuss.top_level = true; fuss.global_transform = pu; var st: RefCounted = z.ding(T.werkzeug("stange"), pu); st.rel = {l = Transform3D.IDENTITY, r = Transform3D.IDENTITY}
	# Schlauch vom Fuss zum Ventil
	var ven: Vector3 = m + z.a * .045 + U * (float(w[1]) * -.52) + Pj.basis.x * .05; var bogen := SurfaceTool.new(); bogen = Z.neu(0); var p0 := pu * Vector3(-.02, .05, .02); var p3 := ven; var p1: Vector3 = p0 + Pj.basis.x * -.16 + U * -.02 + z.a * .05; var p2: Vector3 = ven + z.a * .16 + U * -.02; var l := []
	for i in 21: var t := i / 20.0; var q := p0.bezier_interpolate(p1, p2, p3, t); q.y = maxf(q.y, z._boden0 + .008); l.append([q, Vector2(.0055, .0055), 2.0])
	Z.haut(bogen, l, Color("#17181a"), 10); var am := ArrayMesh.new(); Z.fertig(bogen, am, "gummi"); var sch := MeshInstance3D.new(); sch.mesh = am; z.add_child(sch); sch.top_level = true; sch.global_transform = Transform3D.IDENTITY
	var R := Pj.basis.x; var hoch := func(h: float) -> Transform3D: return pu * Transform3D(Basis.IDENTITY, Vector3(0, h, 0))
	for q: String in ["l", "r"]: var sg := 1.0 if q == "r" else -1.0; st.rel[q] = (hoch.call(.6) as Transform3D).affine_inverse() * Gang.griff(q, (hoch.call(.6) as Transform3D).origin + R * sg * .085 + U * .016 + z.a * .012, -z.a * .80 - U * .45 - R * sg * .15, -U * .9 - z.a * .35)
	st.x = hoch.call(.68)
	z._geh("hingehen", Pj, func() -> void: z.blick_z = (func() -> Vector3: return pu.origin + U * .6); _bild(z))
	z._s("greifen", .60, func() -> void: z._hand_an(st, .5, "lenker"))
	z._s("aufziehen", .55, func() -> void: z.trage(st, func(u: float) -> Transform3D: return hoch.call(lerpf(.68, .93, smoothstep(0.0, 1.0, u))), .05, "lenker"))
	for k in 3: z._s("pumpen", .95, func() -> void: z.klang("pumpe"); z.trage(st, func(u: float) -> Transform3D: return hoch.call(.93 - .25 * (smoothstep(0.0, .50, u) - smoothstep(.54, 1.0, u)) if k < 2 else .93 - .25 * smoothstep(0.0, .6, u)), .05, "lenker"))
	z._s("pruefen", .95, func() -> void: z.blick_z = (func() -> Vector3: return pu.origin + U * .08); z.einstellung(pu.origin + z.a * .95 + R * .80 + U * .62, pu.origin + z.a * .88 + R * .72 + U * .56, pu.origin + U * .16, pu.origin + U * .14, 38.0, 4.0); st.an = ""; z.frei("", .55))

## Kerze heraus, ins Licht halten, ansehen, wieder hinein
static func _kerze(z: Node3D) -> void:
	var o: Vector3 = z._fokus("kerze"); var s := signf(o.x) if absf(o.x) > .03 else (1.0 if z.id in ["ninja", "r125"] else -1.0); o.x = s * maxf(absf(o.x), .085); _ort(z, z.M * o, s); var R: Vector3 = z.Pj.basis.x; z.werk_art = "kerzen"; var w: RefCounted = z.ding(T.werkzeug("kerzen"), Transform3D.IDENTITY); z.werkz = w; var kn := T.ersatz("kerze"); var ke: RefCounted = z.ding(kn, Transform3D.IDENTITY); kn.visible = false
	w.rel.r = z._werk_griff(); z.nimm(w, "r"); var sitz := Transform3D(Basis(z.a, U, (z.a as Vector3).cross(U)), z.B)
	var hf := Vector3(-.52, .10, -.85); var hp := Vector3(-.75, -.50, .30)
	z._geh("hingehen", z.Pj, func() -> void: z.blick_z = (func() -> Vector3: return z.B); _bild(z); z.hand("r", func(_u: float) -> Transform3D: return (z.g.lage() as Transform3D) * Gang.griff("r", Vector3(.26, .84, -.18), Vector3(-.1, -.4, -1), Vector3(-1, -.1, 0)), .05, "lenker", 0.0))
	if not z.steht: z._s("hinknien", .75, func() -> void: z.g.knie = 1.0; z.g.tief = .55)
	z._s("ansetzen", .55, func() -> void: _bild(z, true); z.hand("r", func(u: float) -> Transform3D: return z._werk_an(.10, .10 * (1.0 - smoothstep(.45, 1.0, u))) * z._werk_griff(), .5, "lenker", .04))
	z._schrauben("loesen", 2, .55, 1.0)
	z._s("herausziehen", .55, func() -> void: z.hand("r", func(u: float) -> Transform3D: return z._werk_an(.10, .16 * smoothstep(0.0, .9, u)) * z._werk_griff(), .05, "lenker", 0.0), func(u: float) -> void: if u > .02: kn.visible = true; ke.x = Transform3D(w.x.basis, w.x * Vector3(.014, 0, 0)))
	# linke Hand nimmt die Kerze aus der Nuss und haelt sie vors Gesicht
	var nim := func(k: Transform3D) -> Transform3D: return Gang.griff("l", k.origin + k.basis.x * .012, (k.basis.x * -.35 - z.a * .4 + U * .35 + R * .55), -k.basis.x * .1 - U * .3 - z.a * .75)
	z._s("abnehmen", .45, func() -> void: var k0: Transform3D = ke.x; z.hand("l", func(_u: float) -> Transform3D: return _finger(z, k0), .42, "daumen", .03), func(_u: float) -> void: ke.x = Transform3D(w.x.basis, w.x * Vector3(.014, 0, 0)), func() -> void: ke.rel.l = ke.x.affine_inverse() * _finger(z, ke.x); z.nimm(ke, "l"))
	var schau: Vector3 = z.Pj * Vector3(-.03, .95 if not z.steht else 1.40, -.37)
	z._s("ansehen", 1.65, func() -> void:
		z.g.tief = .3; z.blick_z = (func() -> Vector3: return ke.x.origin); z.hand("r", func(_u: float) -> Transform3D: return (z.g.lage() as Transform3D) * Gang.griff("r", Vector3(.24, .56, -.30), Vector3(-.2, -.35, -1), Vector3(-1, -.2, 0)), .6, "lenker", 0.0)
		_fuehre(z, ke, "l", func(u: float) -> Transform3D: var x: Vector3 = schau; return Transform3D(Basis(U, .5 + .9 * smoothstep(.3, .9, u)) * Basis(z.a, U, (z.a as Vector3).cross(U)), x), .55, "daumen", .04)
		z._gesicht(schau))
	z._s("wieder_rein", .75, func() -> void: z.g.tief = .55; z.blick_z = (func() -> Vector3: return z.B); _bild(z, true); _fuehre(z, ke, "l", func(u: float) -> Transform3D: return Transform3D(sitz.basis, z.B + z.a * .05 * (1.0 - smoothstep(.6, 1.0, u))), .5, "daumen", .03), Callable(), func() -> void: ke.an = ""; ke.x = sitz)
	_schluss(z); if nim.is_null(): pass
## Zwei Finger und Daumen der linken Hand an einer kleinen Sache
static func _finger(z: Node3D, k: Transform3D) -> Transform3D: var R: Vector3 = z.Pj.basis.x; var h := Gang.griff("l", Vector3.ZERO, -z.a * .55 + R * .75 + U * .10, -z.a * .55 - U * .62 - R * .2); h.origin = k.origin + k.basis.x * .008 - h.basis.x * .062 + h.basis.z * -.020; return h

## Luftfilter ausklopfen: herausnehmen, dreimal gegen den Handballen, Staub faellt, wieder hinein
static func _filter(z: Node3D) -> void:
	var o: Array = _slot_ort(z, ["luftfilter"]); _ort(z, o[0], o[1]); var R: Vector3 = z.Pj.basis.x; var f: RefCounted = z.ding(T.ersatz("luftfilter"), Transform3D.IDENTITY); f.k.visible = false; var sitz := Transform3D(Basis(z.a, U, (z.a as Vector3).cross(U)), z.B); f.rel.r = sitz.affine_inverse() * Gang.griff("r", z.B + z.a * .012 + R * .040, -z.a * .75 - R * .45 + U * .15, -R); f.x = sitz
	var staub := _nebel(z, Color(.62, .54, .42, .34), .05, 18, .22, 40.0, .8); staub.direction = Vector3(0, -1, 0); staub.one_shot = true; staub.explosiveness = .85
	_anfang(z)
	z._s("greifen", .50, func() -> void: _bild(z, true); f.k.visible = true; z.hand("r", func(_u: float) -> Transform3D: return sitz * (f.rel.r as Transform3D), .45, "umarmung", .04))
	var vor := func(u: float) -> Transform3D: var L: Transform3D = z.g.lage(); return L * Transform3D(Basis(Vector3.UP, PI * .5) * Basis(Vector3.BACK, -.25), Vector3(.045 + .055 * u, .70, -.36))
	z._s("herausnehmen", .75, func() -> void: z.klang("teil_los"); z.nach(.45, func() -> void: z._gesicht((z.g.lage() as Transform3D) * Vector3(.045, .70, -.36))); z.nimm(f, "r"); _fuehre(z, f, "r", func(u: float) -> Transform3D: var x := sitz; x.origin += z.a * .16 * smoothstep(0.0, .5, u); return x.interpolate_with(vor.call(1.0), smoothstep(.4, 1.0, u)), .05, "umarmung", 0.0); z.hand("l", func(_u: float) -> Transform3D: return (z.g.lage() as Transform3D) * Gang.griff("l", Vector3(-.035, .70, -.36), Vector3(.10, .25, -1), Vector3(1, .1, 0)), .65, "offen", .03))
	for k in 3: z._s("klopfen", .42, func() -> void: _fuehre(z, f, "r", func(u: float) -> Transform3D: return vor.call(1.0 - (smoothstep(.0, .40, u) - smoothstep(.45, 1.0, u))), .04, "umarmung", 0.0); z.nach(.17, func() -> void: z.klang("klopf"); staub.global_position = f.x.origin - U * .03; staub.restart()))
	z._s("einsetzen", .85, func() -> void: z.frei("l", .4); _bild(z, true); _fuehre(z, f, "r", func(u: float) -> Transform3D: var x := sitz; x.origin += z.a * .14 * (1.0 - smoothstep(.55, 1.0, u)); return x, .45, "umarmung", .04); z.nach(.75, func() -> void: z.klang("teil_einbau")), Callable(), func() -> void: f.an = ""; f.x = sitz; f.k.visible = false)
	_schluss(z)

## Bremse reinigen: ansprühen, dann mit dem Lappen wischen
static func _bremsen(z: Node3D) -> void:
	var w := _rad(z, false); var f: Dictionary = T.finde(z.visual, "bremsen", -1.0); var s := -1.0; var p: Vector3 = w[0]; if not f.is_empty(): var m: Vector3 = f.mitte; s = signf(m.x) if absf(m.x) > .02 else -1.0; p = z.M * Vector3(s * maxf(absf(m.x), .05), m.y, m.z)
	else: p += z.M.basis * Vector3(s * .055, .03, 0)
	_ort(z, p, s, .56, .05); var d := _dose(z, "spray"); var nb := _nebel(z, Color(.93, .93, .92, .28), .04, 24, .6, 10.0, .32); var la: RefCounted = z.ding(T.werkzeug("lappen"), Transform3D.IDENTITY); var R: Vector3 = z.Pj.basis.x
	var h0 := Gang.griff("l", z.B + z.a * .022, -z.a * .30 + U * .55 + R * .75, -z.a); var lx := Transform3D(Basis(z.a, PI * .1) * Basis(R, z.a, R.cross(z.a)), z.B + z.a * .010); la.rel.l = lx.affine_inverse() * h0; z.nimm(la, "l")
	z._geh("hingehen", z.Pj, func() -> void: z.blick_z = (func() -> Vector3: return z.B); _bild(z); _halte(z, d); z.hand("l", func(_u: float) -> Transform3D: return (z.g.lage() as Transform3D) * Gang.griff("l", Vector3(-.25, .86, -.12), Vector3(0, -.7, -.7), Vector3(1, 0, 0)), .05, "umarmung", 0.0))
	z._s("hinknien", .75, func() -> void: z.g.knie = 1.0; z.g.tief = .75)
	var du := func(u: float) -> Transform3D: return _dose_x(z, z.B + z.a * .15 + U * (.035 + .012 * sin(u * TAU)) + R * .05 * sin(u * TAU * .5 - .8), .22)
	z._s("ansetzen", .50, func() -> void: _bild(z, true); _fuehre(z, d, "r", du, .45))
	z._s("spruehen", 1.05, func() -> void: _fuehre(z, d, "r", du, .05, "umarmung", 0.0); nb.emitting = true; z.klang("spray"), func(_u: float) -> void: nb.global_position = d.x * Vector3(-.10, -.004, 0); nb.global_basis = d.x.basis, func() -> void: nb.emitting = false)
	var wi := func(u: float) -> Transform3D: var x := h0; x.origin += R * .035 * sin(u * TAU * 3.0) + U * .022 * cos(u * TAU * 1.5); x.basis = Basis(z.a, .18 * sin(u * TAU * 3.0)) * x.basis; return x
	z._s("ran", .42, func() -> void: _halte(z, d, .58); (z.haende.r as Object).set("w", .5); z.hand("l", func(_u: float) -> Transform3D: return wi.call(0.0), .4, "offen", .03))
	z._s("wischen", 1.6, func() -> void: z.klang("wisch"); z.nach(.7, func() -> void: z.klang("wisch")); z.hand("l", wi, .05, "offen", 0.0))
	z._s("fertig", .9, func() -> void: _bild(z); z.frei("l", .4); z.g.knie = 0.0; z.g.tief = 0.0; _halte(z, d); (z.haende.r as Object).set("w", .5))

## Oel oder Kuehlwasser: Flasche mit beiden Haenden, ein duenner Strahl laeuft hinein
static func _giessen(z: Node3D, l: Array, farbe: Color) -> void:
	var o: Array = _slot_ort(z, l); _ort(z, (o[0] as Vector3) + U * .05, o[1]); var R: Vector3 = z.Pj.basis.x; var d := _dose(z, "flasche"); var strahl := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = .0024; c.bottom_radius = .0017; c.height = 1.0; c.radial_segments = 8; var m := StandardMaterial3D.new(); m.albedo_color = farbe; m.roughness = .08; m.metallic_specular = .8; c.material = m; strahl.mesh = c; z.add_child(strahl); strahl.top_level = true; strahl.visible = false
	var trichter := T.netz("w_trichter", ""); var tr := MeshInstance3D.new(); tr.mesh = trichter; z.add_child(tr); tr.top_level = true; tr.global_transform = Transform3D(Basis.IDENTITY, z.B + z.a * .035); var ein: Vector3 = z.B + z.a * .035 + U * .055
	var gi := func(k: float) -> Transform3D: var y: Vector3 = (-U * (.62 * k) - z.a * (.78 * k) + U * (1.0 - k)).normalized(); var x: Vector3 = (z.a as Vector3) - y * y.dot(z.a); x = x.normalized() if x.length() > .05 else U; var b := Basis(x, y, x.cross(y)); return Transform3D(b, ein + U * lerpf(.10, .045, k) + z.a * lerpf(.14, .02, k))
	var u0 := Gang.griff("l", (gi.call(1.0) as Transform3D) * Vector3(0, -.205, 0) - U * .038, -z.a * .55 + R * .75 + U * .1, U); d.rel.l = (gi.call(1.0) as Transform3D).affine_inverse() * u0
	z._geh("hingehen", z.Pj, func() -> void: z.blick_z = (func() -> Vector3: return z.B); _bild(z); _halte(z, d))
	if not z.steht: z._s("hinknien", .75, func() -> void: z.g.knie = 1.0; z.g.tief = .4)
	z._s("ansetzen", .80, func() -> void: _bild(z, true); z.klang("dreh"); _fuehre(z, d, "r", func(u: float) -> Transform3D: return gi.call(smoothstep(.45, 1.0, u)), .5); z.nach(.35, func() -> void: _fuehre(z, d, "l", func(_u: float) -> Transform3D: return gi.call(1.0), .42)))
	z._s("giessen", 1.9, func() -> void: z.klang("oel"); for q: String in ["r", "l"]: _fuehre(z, d, q, func(u: float) -> Transform3D: var x: Transform3D = gi.call(1.0); x.basis = Basis(R, -.10 * smoothstep(0.0, 1.0, u)) * x.basis; return x, .05, "umarmung", 0.0),
	func(u: float) -> void: var p: Vector3 = d.x.origin; var e := ein - U * .02; strahl.visible = u > .06 and u < .93; var h := maxf(p.y - e.y, .01); strahl.global_transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(p.x - e.x, h, p.z - e.z), Vector3(0, 0, 1)), (p + e) * .5), func() -> void: strahl.visible = false)
	z._s("absetzen", .50, func() -> void: z.frei("l", .35); _fuehre(z, d, "r", func(u: float) -> Transform3D: return gi.call(1.0 - smoothstep(0.0, .8, u)), .06, "umarmung", 0.0), Callable(), func() -> void: tr.visible = false)
	z._s("fertig", .85, func() -> void: _bild(z); z.g.knie = 0.0; z.g.tief = 0.0; _halte(z, d); (z.haende.r as Object).set("w", .5))

## Stecker abziehen, Kontakte ansprühen, wieder drauf
static func _strom(z: Node3D) -> void:
	var o: Array = _slot_ort(z, ["controller", "regler", "akku"]); _ort(z, o[0], o[1]); var R: Vector3 = z.Pj.basis.x; var d := _dose(z, "spray"); var nb := _nebel(z, Color(.93, .93, .92, .28), .035, 22, .5, 9.0, .32); var st: RefCounted = z.ding(T.werkzeug("stecker"), Transform3D.IDENTITY); var sitz := Transform3D(Basis(z.a, U, (z.a as Vector3).cross(U)), z.B + z.a * .028 - R * .02); st.x = sitz; st.rel.l = sitz.affine_inverse() * _finger(z, sitz)
	z._geh("hingehen", z.Pj, func() -> void: z.blick_z = (func() -> Vector3: return z.B); _bild(z); _halte(z, d))
	if not z.steht: z._s("hinknien", .75, func() -> void: z.g.knie = 1.0; z.g.tief = .5)
	z._s("greifen", .45, func() -> void: _bild(z, true); z.hand("l", func(_u: float) -> Transform3D: return sitz * (st.rel.l as Transform3D), .42, "daumen", .03), Callable(), func() -> void: z.nimm(st, "l"))
	var ab := sitz; ab.origin += z.a * .10 - R * .07 - U * .02
	z._s("abziehen", .50, func() -> void: z.klang("stecker"); _fuehre(z, st, "l", func(u: float) -> Transform3D: return sitz.interpolate_with(ab, smoothstep(.15, .9, u)), .05, "daumen", 0.0); _fuehre(z, d, "r", func(_u: float) -> Transform3D: return _dose_x(z, z.B + z.a * .13 + U * .03 + R * .02, .2), .48))
	z._s("spruehen", 1.0, func() -> void: _fuehre(z, d, "r", func(u: float) -> Transform3D: return _dose_x(z, z.B + z.a * .13 + U * .03 + R * (.02 - .03 * sin(u * PI)), .2), .05, "umarmung", 0.0); nb.emitting = true; z.klang("spray"), func(_u: float) -> void: nb.global_position = d.x * Vector3(-.10, -.004, 0); nb.global_basis = d.x.basis, func() -> void: nb.emitting = false)
	z._s("aufstecken", .70, func() -> void: _halte(z, d, .60); (z.haende.r as Object).set("w", .45); _fuehre(z, st, "l", func(u: float) -> Transform3D: return ab.interpolate_with(sitz, smoothstep(.1, .85, u)), .05, "daumen", 0.0); z.nach(.55, func() -> void: z.klang("stecker")), Callable(), func() -> void: st.an = ""; st.x = sitz)
	z._s("fertig", .85, func() -> void: _bild(z); z.frei("l", .4); z.g.knie = 0.0; z.g.tief = 0.0; _halte(z, d); (z.haende.r as Object).set("w", .5))
