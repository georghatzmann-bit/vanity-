extends RefCounted
## JEDES TEIL EIN EIGENER HANDGRIFF: haengt an den Ablauf in schraub_szene.gd (_plan_anbauen, _plan_rad) das, was nur zu dieser Art Teil gehoert, dazu echte Schrauben und die Probe am Ende.
##   art(slot)            Familie: kerze zylinder vergaser auspuff kette antrieb rad bremse fahrwerk lenkung strom blech folie motor
##   bolzen(z)            sucht am Teil die Stellen fuer die Schrauben und setzt sie dort hin (z.bolzen, ueber Kreuz geordnet)
##   schale(z, liegt)     die kleine Blechschale auf dem Wagen, in der die Schrauben landen, da wo noch Platz ist
##   ab(z) / an(z)        mit den Fingern herausdrehen und in die Schale legen / herausnehmen und von Hand ansetzen
##   haken(z, wo)         "ansehen" "vor" "raus" "zwischen" "dran" "nach"
##   probe(z)             antreten, Hebel druecken, einfedern, Rad drehen, Licht, Hupe
## z ist immer die Szene. Neue Handgriffe sind nur neue z._s(...)-Schritte. Was am Moped bewegt wird, stellt z.rueck am Ende wieder hin.
const Gang := preload("res://scripts/bike/werk_gang.gd"); const T := preload("res://scripts/bike/teil_bild.gd"); const Klein := preload("res://scripts/ui/schraub_teile.gd"); const Pflege := preload("res://scripts/ui/schraub_pflege.gd")
const U := Vector3.UP
const ART := {kerze = "kerze", zylinder = "zylinder", kopf = "zylinder", kolben = "zylinder", membran = "zylinder", vergaser = "vergaser", luftfilter = "vergaser", drossel = "vergaser", auspuff = "auspuff", endtopf = "auspuff", kruemmer = "auspuff",
	kette = "kette", riemen = "antrieb", ritzel = "antrieb", kettenrad = "antrieb", variomatik = "antrieb", gegenfeder = "antrieb", gewichte = "antrieb", primaer = "antrieb", reifen = "rad", felgen = "rad", bremsen = "bremse", scheiben = "blech", handbremse = "lenkung",
	gabel = "fahrwerk", daempfer = "fahrwerk", schwinge = "fahrwerk", faltenbalg = "fahrwerk", stabi = "fahrwerk", lenker = "lenkung", armaturen = "lenkung", griffe = "lenkung",
	zuendung = "strom", scheinwerfer = "strom", ruecklicht = "strom", blinker = "strom", controller = "strom", regler = "strom", akku = "strom", ladegeraet = "strom", unterlicht = "strom", tacho = "strom", hupe = "strom", musik = "strom",
	design = "folie", deko = "folie", extra = "folie", innen = "folie", motor = "motor", kurbelwelle = "motor", gehaeuse = "motor", getriebe = "motor", kupplung = "motor", motordeckel = "motor", kuehlung = "motor"}
static func art(slot: String) -> String: return ART.get(slot, "blech")
## Muster der Schrauben (Reihenfolge = ueber Kreuz) und wie weit sie hoechstens auseinander sitzen (m, rechts und hoch)
const MUSTER := {zylinder = [[[-1, 1], [1, -1], [1, 1], [-1, -1]], .036, .034], vergaser = [[[-1, 0], [1, 0]], .026, 0.0], auspuff = [[[-1, 0], [1, 0]], .12, 0.0], kette = [[[0, 0]], 0.0, 0.0], antrieb = [[[0, 1], [.87, -.5], [-.87, -.5]], .032, .032], rad = [[[0, 0]], 0.0, 0.0],
	bremse = [[[0, 1], [0, -1]], 0.0, .030], fahrwerk = [[[0, 1], [0, -1]], 0.0, .10], lenkung = [[[-1, 0], [1, 0]], .026, 0.0], strom = [[[-1, 0], [1, 0]], .030, 0.0], blech = [[[-1, 1], [1, -1], [1, 1]], .11, .07], motor = [[[-1, 1], [1, -1], [1, 1], [-1, -1]], .052, .044]}
const KOPF := {ratsche = "sechskant", schluessel = "sechskant", imbus = "inbus", schrauber = "kreuz", zange = "schloss"}

# ================================================================ Schrauben
static func bolzen(z: Node3D) -> void:
	z.bolzen.clear(); var fam: String = z.fam; var wa: String = z.werk_art; if not MUSTER.has(fam) or not KOPF.has(wa): return
	var q: Array = MUSTER[fam]; var mu: Array = q[0]; if z.stufe < 2: mu = mu.slice(0, 2)
	var kopf: String = "achse" if fam == "rad" else "mutter" if fam == "zylinder" and KOPF[wa] == "sechskant" else KOPF[wa]; var ziele: Array = []; var B: Vector3 = z.B; var R: Vector3 = z.Pj.basis.x
	if fam == "rad" or mu.size() == 1: ziele = [B]
	elif not (z.fund as Dictionary).is_empty():
		var neu: RefCounted = z.neu; var gr: Vector3 = neu.hi - neu.lo; if gr.x < .13 and gr.y < .13: mu = mu.slice(0, 2)
		if gr.x < .05 and gr.y < .05: mu = [[0, 0]]
		var m: Vector3 = (neu.lo + neu.hi) * .5; var b0: Vector3 = z.Q * (z.sitz.affine_inverse() * B); m.x = lerpf(m.x, b0.x, .6); m.y = lerpf(m.y, b0.y, .6); var p := T.punkte(neu.k); var l := PackedVector3Array(); var sch := maxi(1, p.size() / 5000); for i in range(0, p.size(), sch): l.append(z.Q * p[i])
		for e: Array in mu:
			var zx: float = m.x + float(e[0]) * minf(q[1], gr.x * .30); var zy: float = m.y + float(e[1]) * minf(q[2], gr.y * .30); var best := -INF; var bp := b0
			for w in l:
				var ab := Vector2(w.x - zx, w.y - zy).length(); if ab > .045: continue
				var g := w.z - ab * 2.4; if g > best: best = g; bp = w
			ziele.append(z.sitz * (z.Q.inverse() * bp) as Vector3)
	else:
		var hin: Array = []; for e: Array in mu: hin.append((z.sitz as Transform3D).origin + R * (e[0] * float(q[1])) + U * (e[1] * float(q[2])))
		var t := _tiefen(z, hin); for i in hin.size(): ziele.append((hin[i] as Vector3) + z.a * (float(t[i]) if t[i] > -.05 else (B - z.sitz.origin).dot(z.a)))
	# keine zwei auf demselben Fleck
	var da: Array = []
	for p: Vector3 in ziele:
		if da.any(func(o: Vector3) -> bool: return o.distance_to(p) < .019): continue
		da.append(p)
	for p: Vector3 in da:
		var d: RefCounted = z.ding(Klein.bau(kopf), Transform3D.IDENTITY); var b := {p = p, d = d, w = float(z.bolzen.size()) * .7, o = 0.0, w0 = 0.0, o0 = 0.0}; d.x = lage(z, b); d.k.global_transform = d.x; z.bolzen.append(b)
static func lage(z: Node3D, b: Dictionary) -> Transform3D: var a: Vector3 = z.a; return Transform3D(Basis(a, b.w) * Basis(a, U, a.cross(U)), (b.p as Vector3) + a * float(b.o))
## Wie weit aussen das Blech an mehreren Stellen steht, in einem Durchgang durch die Netze (m ueber dem Punkt, nach aussen)
static func _tiefen(z: Node3D, orte: Array) -> Array:
	var iv: Transform3D = (z.M as Transform3D).affine_inverse(); var la: Vector3 = iv.basis * z.a; var lo: Array = orte.map(func(o: Vector3) -> Vector3: return iv * o); var bx := AABB(lo[0], Vector3.ZERO); var w := []; for o: Vector3 in lo: bx = bx.expand(o - la * .08).expand(o + la * .20); w.append([])
	bx = bx.grow(.016)
	for q: Array in z._netzliste():
		var x: Transform3D = q[1]; var me: Mesh = q[0]; if not (x * me.get_aabb()).intersects(bx): continue
		var n := x.affine_inverse() * bx
		for f in me.get_surface_count():
			var p: PackedVector3Array = me.surface_get_arrays(f)[Mesh.ARRAY_VERTEX]
			for k in range(0, p.size(), maxi(1, p.size() / 5000)):
				if not n.has_point(p[k]): continue
				var v := x * p[k]; for i in lo.size(): var d := v - (lo[i] as Vector3); var u := d.dot(la); if u > -.08 and u < .20 and (d - la * u).length() < .016: w[i].append(u)
	return w.map(func(l: Array) -> float: l.sort(); return -1.0 if l.is_empty() else float(l[mini(l.size() - 1, int(l.size() * .72))]))
static func dreh(z: Node3D, b: Dictionary, w: float, o: float) -> void: b.w = w; b.o = o; b.d.x = lage(z, b)

## Fingerspitzen an p, die Hand kommt von ihm her. rolle: um die Schraube gedreht. KNEIF: wo sich Daumen und Zeigefinger beim Griff "zwicken" treffen, gemessen
## vom Griffpunkt der Hand aus (rechts; links gespiegelt)
const KNEIF := Vector3(.028, -.032, .041)
static func rh(z: Node3D, p: Vector3, rolle := 0.0, s := "r") -> Transform3D:
	var a: Vector3 = z.a; var sg := 1.0 if s == "r" else -1.0; var R: Vector3 = z.Pj.basis.x * sg; var la := (-a * .42 - R * .80 - U * .35).normalized(); var hin := (-a - U * .22).normalized(); var m := (hin - la * hin.dot(la)).normalized()
	var h := Gang.griff(s, Vector3.ZERO, la, m * .787 - la.cross(m) * .616 * sg); var b := Basis(a, rolle); return Transform3D(b * h.basis, p - b * (h.basis * Vector3(KNEIF.x, KNEIF.y, KNEIF.z * sg)))
static func _am_bolzen(z: Node3D) -> Transform3D: var a: Vector3 = z.a; return Transform3D(Basis(a, U, a.cross(U)), Vector3.ZERO).affine_inverse() * rh(z, Vector3.ZERO)
## Flach auf der Ablage: +X nach oben, so herum, dass die Hand von ihm her daran kommt
static func flach(z: Node3D, p: Vector3) -> Transform3D: var f := (p - (z.Pj as Transform3D) * Vector3(.10, 0, .16)).slide(U).normalized(); return Transform3D(Basis(U, f.cross(U), f), p)
static func rh_flach(z: Node3D, p: Vector3) -> Transform3D: return flach(z, p) * _am_bolzen(z)

## Freie Stelle auf dem Wagen: weg von allem, was dort liegt oder liegen wird
static func platz(z: Node3D, r: float) -> Vector3:
	var iv: Transform3D = (z.Pj as Transform3D).affine_inverse(); var c: Vector3 = iv * (z.wagen as Node3D).global_position; var best := -INF; var o := Vector2(c.x, c.z)
	var gx := maxf(.155 - r, .0); var gz := .285 - r
	for i in 9:
		for k in 15:
			var p := Vector2(c.x - gx + gx * i / 4.0, c.z - gz + gz * k / 7.0); var na := .12; for q: Vector2 in z.belegt: na = minf(na, p.distance_to(q))
			var g := minf(na - r, .02) * 6.0 - p.distance_to(Vector2(.40, -.06 + z.wagen_z)) * .35; if g > best: best = g; o = p
	for i in 8: z.belegt.append(o + Vector2.from_angle(i * TAU / 8.0) * r)
	z.belegt.append(o); return (z.Pj as Transform3D) * Vector3(o.x, z.wagen_h - .004, o.y)
static func schale(z: Node3D, liegt: Array) -> void:
	z.belegt = []; var iv: Transform3D = (z.Pj as Transform3D).affine_inverse(); var sachen := liegt.duplicate(); if z.werkz: sachen.append([z.werkz, z._werk_liegt()])
	for q: Array in sachen:
		var p := T.punkte((q[0] as RefCounted).k); var x: Transform3D = iv * (q[1] as Transform3D)
		for i in range(0, p.size(), maxi(1, p.size() / 160)): var v := x * p[i]; z.belegt.append(Vector2(v.x, v.z))
	if z.bolzen.is_empty(): return
	var o := platz(z, .056); var d: RefCounted = z.ding(Klein.bau("schale"), flach(z, o)); z.schale_x = d.x
	for i in z.bolzen.size(): var w: float = i * TAU / maxf(z.bolzen.size(), 1.0) + .5; var b := Basis(U, w * 2.3) * Basis(Vector3.BACK, .16) * Basis(Vector3.RIGHT, i * 1.1); z.bolzen[i].ruhe = Transform3D(b, o + Vector3(cos(w), 0, sin(w)) * .020 + U * .0115 + b * Vector3(.010, 0, 0))

const REISE := .34; const DREHER := 2
static func _roll(q: float, ri: float) -> float: var g := q * DREHER; var f := g - floorf(g); return ri * (-.50 + 1.0 * (smoothstep(0.0, .62, f) - smoothstep(.62, 1.0, f)))
static func _fort(q: float) -> float: var g := q * DREHER; return 1.0 if q >= 1.0 else (floorf(g) + smoothstep(0.0, .62, g - floorf(g))) / DREHER
static func _fingerweg(z: Node3D, u: float, ri: float) -> Transform3D:
	var n: int = z.bolzen.size(); var k := mini(int(u * n), n - 1); var p := u * n - k; var b: Dictionary = z.bolzen[k]; var q := clampf((p - REISE) / (.94 - REISE), 0.0, 1.0); var x := rh(z, (b.p as Vector3) + z.a * (float(b.o) + .005), _roll(q, ri))
	if p < REISE and k > 0: var v: Dictionary = z.bolzen[k - 1]; var e := smoothstep(0.0, 1.0, p / REISE); x = rh(z, (v.p as Vector3) + z.a * .031, _roll(1.0, ri)).interpolate_with(x, e); x.origin += z.a * .025 * sin(PI * e)
	return x
static func _halt(z: Node3D, b: Dictionary, k: int) -> void:          ## zwischen den Fingern
	var x: Transform3D = _am_bolzen(z).affine_inverse(); x.origin += x.basis * Vector3(.004 * k, .0, 0) + Vector3(-.009 * k, .004 * (k % 2), 0); b.d.rel.r = x.affine_inverse(); z.nimm(b.d, "r")
static func ab(z: Node3D) -> void:
	var n: int = z.bolzen.size(); if n == 0: return
	z._s("schrauben_ab", .30 + .40 * n, func() -> void:
		z.B = z.B0; z.links.call(); for b: Dictionary in z.bolzen: b.w0 = b.w; b.o0 = b.o; b.da = false
		z.hand("r", func(u: float) -> Transform3D: return _fingerweg(z, u, 1.0), .30, "zwicken", .03); z.nach(.45, z._nah_klein),
	func(u: float) -> void:
		for k in n:
			var p := u * n - k; var b: Dictionary = z.bolzen[k]; if p < REISE or b.da: continue
			if p >= .95: b.da = true; _halt(z, b, k); z.klang("klick"); continue
			var f := _fort(clampf((p - REISE) / (.94 - REISE), 0.0, 1.0)); dreh(z, b, float(b.w0) + 2.4 * f, lerpf(b.o0, .026, f)),
	func() -> void: for k in n: if not z.bolzen[k].da: z.bolzen[k].da = true; _halt(z, z.bolzen[k], k))
	z._s("schrauben_weg", .55, func() -> void: z._nah_schale(); z.blick_z = (func() -> Vector3: return z.schale_x.origin); var h := rh_flach(z, z.schale_x.origin + U * .045); z.hand("r", func(_u: float) -> Transform3D: return h, .46, "zwicken", .05), Callable(), func() -> void:
		z.klang("klimper"); for b: Dictionary in z.bolzen: b.d.an = ""; b.d.von = b.d.x; b.d.ruhe = b.ruhe; b.d.faellt = 0.0)
static func an(z: Node3D) -> void:
	var n: int = z.bolzen.size(); if n == 0: return
	z._s("schrauben_holen", .55, func() -> void:
		z.links.call(); if not z.neu.eins: z.frei("r", .1)
		z._nah_schale(); z.blick_z = (func() -> Vector3: return z.schale_x.origin); var h := rh_flach(z, z.schale_x.origin + U * .026); z.hand("r", func(_u: float) -> Transform3D: return h, .48, "zwicken", .05), Callable(), func() -> void: z.klang("klimper"); for k in n: _halt(z, z.bolzen[k], k))
	z._s("schrauben_an", .34 + .42 * n, func() -> void:
		z.g.reich = minf(z.g.reich, .82); z.B = z.B0; z.blick_z = (func() -> Vector3: return z.B); for b: Dictionary in z.bolzen: b.w0 = b.w; b.da = false
		for b: Dictionary in z.bolzen: b.o = .026
		z.hand("r", func(u: float) -> Transform3D: return _fingerweg(z, u, -1.0), .32, "zwicken", .04); z.nach(.20, z._nah_klein),
	func(u: float) -> void:
		for k in n:
			var p := u * n - k; var b: Dictionary = z.bolzen[k]; if p < REISE: continue
			if not b.da: b.da = true; b.d.an = ""; z.klang("dreh")
			var f := _fort(clampf((p - REISE) / (.94 - REISE), 0.0, 1.0)); dreh(z, b, float(b.w0) - 2.4 * f, lerpf(.026, .0045, f)),
	func() -> void: for b: Dictionary in z.bolzen: b.d.an = ""; dreh(z, b, float(b.w0) - 2.4, .0045))
## Ohne eigene Bewegung: alle Schrauben sind weg oder wieder fest (kurze Fassung)
static func setze(z: Node3D, sichtbar: bool) -> void: for b: Dictionary in z.bolzen: b.d.an = ""; b.d.faellt = -1.0; b.d.k.visible = sichtbar; b.o = 0.0; b.d.x = lage(z, b)

## Ninja, R125, Beta: vor dem Motor sitzt eine Seitenverkleidung. Die ist fuer Arbeiten dahinter schon ab und kommt beim Schnitt zur Probe wieder dran
static func freimachen(z: Node3D) -> void:
	if not z.fam in ["kerze", "zylinder", "vergaser", "motor"] and not str(z.auf.get("slot", "")) in ["zuendung", "regler"]: return
	for n: Node3D in z.visual.find_children("*", "MeshInstance3D", true, false):
		var w := str(n.name); if not n.visible or not (w in ["seiten_serie", "plastik_l", "plastik_r"] or w.begins_with("verkleidung__") and z.id in ["ninja", "r125"]): continue
		if w.ends_with("_l") and z.s_ > 0.0 or w.ends_with("_r") and z.s_ < 0.0: continue
		n.visible = false; if not n in z.frei_weg: z.frei_weg.append(n); z._versteckt.append(n)

# ================================================================ Bausteine
## um einen Punkt gedreht
static func _um(x: Transform3D, c: Vector3, b: Basis) -> Transform3D: return Transform3D(b, c - b * c) * x
static func _mitte(z: Node3D, d: RefCounted, x: Transform3D) -> Vector3: return x * (z.Q.inverse() * ((d.lo + d.hi) * .5))
## Rechte Hand mit Lappen: kommt aus der Hosentasche, wischt um p, geht wieder weg
static func wisch(z: Node3D, sek: float, p: Callable, weit := .03) -> void:
	var R: Vector3 = z.Pj.basis.x; var a: Vector3 = z.a; var la: RefCounted = z.ding(T.werkzeug("lappen"), Transform3D.IDENTITY); la.k.visible = false; var h0 := Gang.griff("r", a * .020, -a * .30 + U * .45 - R * .80, -a); la.rel.r = Transform3D(Basis(a, -PI * .1) * Basis(R, a, R.cross(a)), a * .009).affine_inverse() * h0
	var w := func(u: float) -> Transform3D: var x := h0; x.basis = Basis(a, .20 * sin(u * TAU * 2.5)) * x.basis; x.origin += (p.call() as Vector3) + R * weit * sin(u * TAU * 2.5) + U * weit * .7 * cos(u * TAU * 1.25); return x
	z._s("lappen", .48, func() -> void: z.links.call(); z.blick_z = p; la.k.visible = true; z.nimm(la, "r"); z.hand("r", func(_u: float) -> Transform3D: var x: Transform3D = w.call(0.0); return x, .44, "offen", .03))
	z._s("wischen", sek, func() -> void: z.klang("wisch"); z.nach(sek * .5, func() -> void: z.klang("wisch")); z.hand("r", w, .05, "offen", 0.0))
	z._s("lappen_weg", .32, func() -> void: z.frei("r", .35), Callable(), func() -> void: la.k.visible = false)
## Ein loses Ende mit Haltepunkt oben im Moped (Schlauch, Kabel): beiseite 0..1
static func _los_x(z: Node3D, d: Dictionary, e: float) -> Transform3D:
	var a: Vector3 = z.a; var b := Basis(a, U, a.cross(U)); var o: Vector3 = d.p; var fest := o + b * Vector3(-.045, .120, .038); var k := Basis(a, .95 * e) * Basis(a.cross(U), .42 * e); return Transform3D(k * b, fest + k * (o - fest))
static func _loses(z: Node3D, was: String, p: Vector3) -> Dictionary: var d := {p = p, e = 0.0}; d.d = z.ding(Klein.bau(was), Transform3D.IDENTITY); d.d.x = _los_x(z, d, 0.0); return d
static func _lose_weg(z: Node3D, n: String, d: Dictionary, sek: float, von: float, bis: float, ton: String) -> void:
	z._s(n, sek, func() -> void:
		z.blick_z = (func() -> Vector3: return d.p); var h := func(u: float) -> Transform3D: var x := _los_x(z, d, lerpf(von, bis, smoothstep(.46, .92, u))); return rh(z, x.origin, 0.0, "l")
		z.hand("l", h, sek * .40, "zwicken", .03); z.nach(sek * (.52 if bis > von else .90), func() -> void: z.klang(ton)),
	func(u: float) -> void: d.d.x = _los_x(z, d, lerpf(von, bis, smoothstep(.46, .92, u))))
## Kleines Ding, das auf der Ablage bereitliegt. mitte: so weit sitzt der Rand von der Mitte weg (Ringe fasst er am Rand)
static func _bereit(z: Node3D, was: String, rand := 0.0) -> RefCounted: var d: RefCounted = z.ding(Klein.bau(was), flach(z, platz(z, .030) + U * .003)); var rel := _am_bolzen(z); rel.origin += Vector3(0, 0, -rand); d.rel.r = rel; return d
static func _holen(z: Node3D, n: String, d: RefCounted) -> void: z._s(n, .52, func() -> void: z.links.call(); z.blick_z = (func() -> Vector3: return d.x.origin); var x0: Transform3D = d.x; z.hand("r", func(_u: float) -> Transform3D: return x0 * (d.rel.r as Transform3D), .46, "zwicken", .05), Callable(), func() -> void: z.nimm(d, "r"))
static func _schau(z: Node3D, n: String, d: RefCounted, sek := .95) -> void:
	z._s(n, sek, func() -> void:
		var c: Vector3 = (z.g.lage() as Transform3D) * Vector3(.06, 1.00 if not z.steht else 1.40, -.36); z._gesicht(c); z.blick_z = (func() -> Vector3: return d.x.origin); var b := Basis(z.a, U, (z.a as Vector3).cross(U)); z.hand("r", func(u: float) -> Transform3D: return Transform3D(Basis(U, .5 * sin(u * 4.0)) * b, c) * (d.rel.r as Transform3D), .42, "zwicken", .02))
static func _setzen(z: Node3D, n: String, d: RefCounted, ziel: Transform3D, sek: float, dreher: bool, ton: String) -> void:
	z._s(n, sek, func() -> void:
		z.blick_z = (func() -> Vector3: return ziel.origin); z._nah_klein(); var ax := ziel.basis.x; var vor := ziel; vor.origin += ax * .055
		z.hand("r", func(u: float) -> Transform3D:
			var x := vor.interpolate_with(ziel, smoothstep(.45, .85, u)); if dreher: x.basis = Basis(ax, -_roll(clampf((u - .45) / .55, 0.0, 1.0), 1.0)) * x.basis
			return x * (d.rel.r as Transform3D), .42, "zwicken", .03); z.nach(sek * .8, func() -> void: z.klang(ton)), Callable(), func() -> void: d.an = ""; d.x = ziel)
## vom Moped weg auf die Ablage
static func _abnehmen(z: Node3D, n: String, d: RefCounted, hin: Transform3D, ton: String) -> void:
	z._s(n, .50, func() -> void: z.links.call(); z.blick_z = (func() -> Vector3: return d.x.origin); var x0: Transform3D = d.x; z.hand("r", func(_u: float) -> Transform3D: return x0 * (d.rel.r as Transform3D), .40, "zwicken", .03), Callable(), func() -> void: z.nimm(d, "r"); z.klang(ton))
	z._s(n + "_weg", .52, func() -> void: z.hand("r", func(_u: float) -> Transform3D: return hin * (d.rel.r as Transform3D), .46, "zwicken", .05), Callable(), func() -> void: d.an = ""; d.x = hin)
static func klaps(z: Node3D, n: String, p: Callable, male := 2) -> void:
	var R: Vector3 = z.Pj.basis.x; var a: Vector3 = z.a; var h := Gang.griff("r", Vector3.ZERO, -a * .30 + U * .62 - R * .60, -a)
	z._s(n, .28 + .30 * male, func() -> void:
		z.blick_z = p; for k in male: z.nach(.34 + .30 * k, func() -> void: z.klang("klopf"))
		z.hand("r", func(u: float) -> Transform3D: var t := clampf((u * (.28 + .30 * male) - .22) / (.30 * male), 0.0, 1.0); var x := h; x.origin = (p.call() as Vector3) + a * (.022 + .055 * absf(cos(t * PI * male))); return x, .22, "offen", .02))
## Halten und druecken mit der flachen Rechten, drueckt n-mal nach
static func druck(z: Node3D, n: String, sek: float, orte: Array, ton: String) -> void:
	var R: Vector3 = z.Pj.basis.x; var a: Vector3 = z.a; var h := Gang.griff("r", Vector3.ZERO, -a * .30 + U * .62 - R * .60, -a); var m := orte.size()
	z._s(n, sek, func() -> void:
		for k in m: z.nach(sek * (k + .62) / m, func() -> void: z.klang(ton))
		z.hand("r", func(u: float) -> Transform3D:
			var k := mini(int(u * m), m - 1); var p := u * m - k; var o: Vector3 = orte[k]; if k > 0: o = (orte[k - 1] as Vector3).lerp(o, smoothstep(0.0, .4, p))
			var x := h; x.origin = o + a * (.024 + .040 * (1.0 - smoothstep(.35, .60, p) + smoothstep(.85, 1.0, p))); return x, .25, "offen", .03),
	func(u: float) -> void: z.g.stemm = -.05 * absf(sin(u * PI * m)))

# ================================================================ Was am Moped bewegt wird
static func merke(z: Node3D, k: Node3D) -> Transform3D:
	if k == null: return Transform3D.IDENTITY
	if not z.gemerkt.has(k): var x := k.transform; z.gemerkt[k] = x; z.rueck.append(func() -> void: if is_instance_valid(k): k.transform = x)
	return z.gemerkt[k]
static func _kn(z: Node3D, n: String) -> Node3D: var k: Variant = (z.visual.kn as Dictionary).get(n) if z.visual.get("kn") is Dictionary else null; return k if k is Node3D and is_instance_valid(k) else null
static func setz(z: Node3D, n: String, b: Basis, o := Vector3.ZERO) -> void: var k := _kn(z, n); if k: k.transform = merke(z, k) * Transform3D(b, Vector3.ZERO); k.transform.origin += o
## Vorn und hinten einfedern (m): der Rahmen sinkt, die Raeder bleiben am Boden
static func feder(z: Node3D, vorn: float, hinten: float) -> void:
	var v: Node3D = z.visual; var x := merke(z, v); var k := atan2(vorn - hinten, 1.22); v.transform = x * Transform3D(Basis(Vector3.RIGHT, -k), Vector3(0, -(vorn + hinten) * .5, 0))
	if v.has_method("_schwenk") and v.get("_r_schwinge") is Vector3:
		if (v.get("_r_vorn") as Vector3) != Vector3.ZERO: setz(z, "swing_f", Basis(Vector3.RIGHT, v._schwenk(v._r_vorn, vorn)))
		else: setz(z, "fork_lower", Basis.IDENTITY, Vector3(0, vorn, 0))
		setz(z, "swingarm", Basis(Vector3.RIGHT, v._schwenk(v._r_schwinge, hinten))); if v.has_method("_daempfer"):
			for q: Variant in v.kn: if str(q).begins_with("daempfer") and _kn(z, str(q)): merke(z, _kn(z, str(q)))
			v._daempfer()
## Rad so weit drehen, dass es ausrollt. w: Winkel
static func rad(z: Node3D, hinten: bool, w: float) -> void:
	for n: String in (["wheel_r"] if hinten else ["wheel_f"]) if _kn(z, "wheel_r") else (["wheel_hl", "wheel_hr"] if hinten else ["wheel_vl"]): setz(z, n, Basis(Vector3.RIGHT, w))
static func licht(z: Node3D, an_: bool) -> void:
	if not z.visual.has_method("licht"): return
	if not z.gemerkt.has("licht"): z.gemerkt["licht"] = Transform3D.IDENTITY; var v: Node3D = z.visual; z.rueck.append(func() -> void: if is_instance_valid(v): v.licht(false))
	z.visual.licht(an_)
static func blinken(z: Node3D, an_: bool) -> void:
	var m: Variant = (z.visual.mats as Dictionary).get("blinker") if z.visual.get("mats") is Dictionary else null; if not m is ShaderMaterial: licht(z, an_); return
	(m as ShaderMaterial).set_shader_parameter("an", 1.0 if an_ else 0.0); if not z.gemerkt.has("blk"): z.gemerkt["blk"] = Transform3D.IDENTITY; z.rueck.append(func() -> void: (m as ShaderMaterial).set_shader_parameter("an", 0.0))

# ================================================================ Handgriffe je Familie
static func haken(z: Node3D, wo: String) -> void:
	if z.stufe == 0: return
	var fam: String = z.fam; var a: Vector3 = z.a; var R: Vector3 = z.Pj.basis.x; var B: Vector3 = z.B0; var achse := Basis(a, U, a.cross(U)); var viel: bool = z.stufe > 1
	match wo:
		"ansehen":
			if z.gross or not viel: return
			z._s("ansehen_neu", 1.15, func() -> void:
				var x: Transform3D = z._vor_sich(z.neu, .22, -.42, .04); var c := _mitte(z, z.neu, x); var x0: Transform3D = z.neu.x; var weit := .55 if z.neu.eins else .20; z._gesicht(c); z.blick_z = (func() -> Vector3: return z.neu.x.origin)
				z.trage(z.neu, func(u: float) -> Transform3D: var y := x0.interpolate_with(x, smoothstep(0.0, .40, u)); return _um(y, _mitte(z, z.neu, y), Basis(U, weit * sin(TAU * smoothstep(.25, 1.0, u)))), .08))
		"vor":
			match fam:
				"kerze": z.lose = _loses(z, "kerzenstecker", B + a * .012); _lose_weg(z, "stecker_ab", z.lose, .90, 0.0, 1.0, "stecker")
				"vergaser": _hahn(z, "hahn_zu", 1.0); z.lose = _loses(z, "schlauch", B + U * .030 + a * .004 - R * .012); _lose_weg(z, "schlauch_ab", z.lose, .90, 0.0, 1.0, "stecker")
				"auspuff": var d := _bereit(z, "feder"); var hin: Transform3D = d.x; d.x = Transform3D(Basis(a, -.5) * achse, B + R * .055 + a * .004); z.lose = {d = d, x = d.x, hin = hin}; _abnehmen(z, "federn_ab", d, hin, "feder")
				"strom": z.lose = _loses(z, "kabel", B + U * .026 + a * .006 - R * .018); _lose_weg(z, "stecker_ab", z.lose, .80, 0.0, 1.0, "stecker")
				"motor": _wanne(z)
				"folie": if viel: wisch(z, 1.2, func() -> Vector3: return B, .05)
		"raus":          # das alte Teil in der Hand: kurz ansehen, was damit ist
			if not viel or not z.alt.eins or not fam in ["kerze", "zylinder", "bremse", "antrieb", "strom"]: return
			z._s("ansehen_alt", 1.05, func() -> void:
				var x: Transform3D = z._vor_sich(z.alt, .22, -.40, .05); var c := _mitte(z, z.alt, x); var weg: Callable = z.bahn(z.alt.x, func() -> Transform3D: return x, .02, 0.0, .45); z._gesicht(c); z.blick_z = (func() -> Vector3: return z.alt.x.origin)
				z.trage(z.alt, func(u: float) -> Transform3D: var y: Transform3D = weg.call(u); return _um(y, _mitte(z, z.alt, y), Basis(U, .6 * sin(TAU * smoothstep(.40, 1.0, u)))), .08))
		"zwischen":
			if not viel and fam != "bremse": return
			match fam:
				"zylinder":
					var fl: Vector3 = z.sitz.origin; var kip := achse
					if not (z.fund as Dictionary).is_empty(): fl = z.sitz * (z.Q.inverse() * Vector3((z.neu.lo.x + z.neu.hi.x) * .5, lerpf(z.neu.lo.y, z.neu.hi.y, .12), lerpf(z.neu.hi.z, z.neu.lo.z, .30))); kip = Basis(Quaternion(a, (U * .85 + a * .5).normalized())) * achse
					wisch(z, 1.0, func() -> Vector3: return fl, .022); var d := _bereit(z, "dichtung", .030); _holen(z, "dichtung_holen", d); _setzen(z, "dichtung", d, Transform3D(kip, fl), .95, false, "papier"); z.weg_mit.append(d)
				"vergaser": var d := _bereit(z, "duese"); _holen(z, "duese_holen", d); _schau(z, "duese_ansehen", d, .90); var o: Vector3 = _mitte(z, z.neu, z.lege_n); o.y = z._boden0 + z.wagen_h + (z.neu.hi.y - z.neu.lo.y) * .5; _setzen(z, "duese", d, flach(z, o), 1.15, true, "klick"); z.weg_mit.append(d)
				"auspuff": z.g.reich = minf(z.g.reich, .76); var d := _bereit(z, "dichtring", .018); _holen(z, "dichtring_holen", d); var o: Vector3 = (z.bolzen[0].p as Vector3) - a * .012 if not z.bolzen.is_empty() else B; _setzen(z, "dichtring", d, Transform3D(achse, o), 1.15, true, "klick"); z.weg_mit.append(d)
				"bremse": druck(z, "kolben_zurueck", 1.25, [B - a * .012, B - a * .012], "hebel")
				"antrieb", "blech": wisch(z, 1.1, func() -> Vector3: return B - a * .02, .035)
				"fahrwerk": wisch(z, 1.0, func() -> Vector3: return B - a * .01, .02)
		"dran":
			match fam:
				"zylinder": druck(z, "draufschieben", .95, [B + U * .02, B + U * .02], "klopf")
				"vergaser": _lose_weg(z, "schlauch_dran", z.lose, .90, 1.0, 0.0, "stecker")
				"strom": _lose_weg(z, "stecker_drauf", z.lose, .85, 1.0, 0.0, "stecker")
				"auspuff": _holen(z, "federn_holen", z.lose.d); _setzen(z, "federn_einhaken", z.lose.d, z.lose.x, .90, false, "feder")
				"kette": _einfaedeln(z, "einfaedeln", 1.9)
				"antrieb": _einfaedeln(z, "durchdrehen", 1.4)
				"blech": druck(z, "richten", 1.10, [B + R * .05 + U * .02, B - R * .06], "klick")
				"fahrwerk", "lenkung": druck(z, "ausrichten", .95, [B + R * .03, B - R * .02], "klick")
				"folie":
					var gr: Vector3 = z.neu.hi - z.neu.lo; var sx := clampf(gr.x * .32, .04, .11); var h := Gang.griff("r", Vector3.ZERO, -a * .30 + U * .62 - R * .60, -a)
					z._s("glattstreichen", 2.1, func() -> void:
						z.klang("wisch"); z.nach(.7, func() -> void: z.klang("wisch")); z.nach(1.4, func() -> void: z.klang("wisch")); z._nah_klein(); z.links.call()
						z.hand("r", func(u: float) -> Transform3D: var x := h; x.origin = B + a * .012 + R * sx * (1.0 - 2.0 * smoothstep(.12, .95, fposmod(u * 3.0, 1.0))) * (1.0 if int(u * 3.0) % 2 == 0 else -1.0) + U * (.045 - .045 * floorf(minf(u * 3.0, 2.9))); return x, .25, "offen", .03))
					var tr: RefCounted = z.ding(T.ersatz("design"), z.sitz); tr.k.visible = false; tr.rel.r = Transform3D(achse, z.sitz.origin + U * .10 + R * .03).affine_inverse() * rh(z, z.sitz.origin + U * .10 + R * .03); var tx := Transform3D(achse, z.sitz.origin)
					z._s("traeger_ab", 1.25, func() -> void: tr.k.visible = true; tr.k.scale = Vector3.ONE; z.hand("r", func(u: float) -> Transform3D: var e := smoothstep(.36, 1.0, u); var x := tx; x.basis = Basis(R, -1.1 * e) * x.basis; x.origin += a * (.006 + .22 * e) - U * .10 * e; return x * (tr.rel.r as Transform3D), .40, "zwicken", .02); z.nach(.45, func() -> void: z.klang("papier")),
						func(u: float) -> void: if u > .34 and tr.an == "": z.nimm(tr, "r"), func() -> void: tr.an = ""; tr.k.visible = false)
		"nach":
			match fam:
				"kerze": _lose_weg(z, "stecker_drauf", z.lose, .85, 1.0, 0.0, "stecker")
				"vergaser": _hahn(z, "hahn_auf", -1.0)
				"kette":
					var h := Gang.griff("r", Vector3.ZERO, -a * .70 + U * .35 - R * .40, -a * .2 + U * .8 - R * .3)
					z._s("spannung", 1.05, func() -> void: z.klang("dreh"); z.blick_z = (func() -> Vector3: return B); z.hand("r", func(u: float) -> Transform3D: var x := h; x.origin = B - x.basis.x * .085 + U * (-.020 + .016 * absf(sin(u * TAU))); return x, .30, "zeigen", .02))
				"auspuff": klaps(z, "klaps_rohr", func() -> Vector3: return B, 2)
				"blech": wisch(z, 1.0, func() -> Vector3: return B, .05); klaps(z, "klaps", func() -> Vector3: return B, 2)
				"motor": _oel(z)
## Kerze: die ersten Gaenge dreht er von Hand. z.sitz_v ist die Lage kurz davor
static func von_hand(z: Node3D) -> void:
	z._s("von_hand", 1.55, func() -> void: z.neu.an = ""; z.trag = {}; z._nah_klein(); z.links.call(); z.klang("dreh"); z.nach(.8, func() -> void: z.klang("dreh")); z.hand("r", func(u: float) -> Transform3D: return rh(z, z.neu.x.origin + z.a * .022, _roll(clampf((u - .1) / .88, 0.0, 1.0), -1.0)), .22, "zwicken", .0),
		func(u: float) -> void: var f := _fort(clampf((u - .1) / .88, 0.0, 1.0)); var x: Transform3D = z.sitz_v; x = x.interpolate_with(z.sitz, f); x.basis = Basis(z.a, -2.4 * f) * x.basis; z.neu.x = x, func() -> void: z._sitzt())
static func _hahn(z: Node3D, n: String, ri: float) -> void:
	var p: Vector3 = (z.B0 as Vector3) + U * .085 - z.Pj.basis.x * .03 + z.a * .006; var w: Array = [0.0]
	z._s(n, .72, func() -> void: z.blick_z = (func() -> Vector3: return p); w[0] = 0.0; z.nach(.52, func() -> void: z.klang("dreh")); z.hand("l", func(u: float) -> Transform3D: return rh(z, p, ri * (-.5 + 1.1 * smoothstep(.55, .95, u)), "l"), .34, "zwicken", .03))
static func _einfaedeln(z: Node3D, n: String, sek: float) -> void:
	var a: Vector3 = z.a; var R: Vector3 = z.Pj.basis.x; var B: Vector3 = z.B0; var hin := signf((z.M.basis.z as Vector3).dot(R))
	z._s(n, sek, func() -> void:
		z.links.call(); z.klang("kette"); z.nach(sek * .5, func() -> void: z.klang("kette")); z.blick_z = (func() -> Vector3: return B)
		z.hand("r", func(u: float) -> Transform3D: var p := fposmod(u * 3.0, 1.0); var e := smoothstep(0.0, .66, p) - smoothstep(.66, 1.0, p); return rh(z, B + R * hin * (.040 - .075 * e) + a * (.010 + .020 * smoothstep(.62, .72, p) * (1.0 - smoothstep(.9, 1.0, p)))), .28, "zwicken", .02),
		func(u: float) -> void: var p := fposmod(u * 3.0, 1.0) if u < 1.0 else 1.0; heben(z, true, smoothstep(0.0, .15, u) * (1.0 - smoothstep(.88, 1.0, u))); rad(z, true, -.42 * (floorf(minf(u * 3.0, 2.99)) + smoothstep(0.0, .66, p))))
## Hinten oder vorn einen Fingerbreit angehoben, sonst koennte sich das Rad nicht drehen
static func heben(z: Node3D, hinten: bool, e: float) -> void: var x := merke(z, z.visual); var p := Vector3(0, 0, -.62 if hinten else .62); var b := Basis(Vector3.RIGHT, (-.016 if hinten else .016) * e); (z.visual as Node3D).transform = x * Transform3D(b, p - b * p)
static func _wanne(z: Node3D) -> void:
	var a: Vector3 = z.a; var R: Vector3 = z.Pj.basis.x; var B: Vector3 = z.B0; var u0: Vector3 = B - a * .05; u0.y = z._hoehe(u0) + .001; var v0: Vector3 = (z.Pj as Transform3D) * Vector3(.09, 0, -.24); v0.y = z._hoehe(v0) + .001; var d: RefCounted = z.ding(Klein.bau("wanne"), Transform3D(Basis(U, R, U.cross(R)), v0)); var h := Gang.griff("r", Vector3.ZERO, -a * .35 - U * .75 - R * .45, -R * .8 - U * .3); var strahl := _strahl(z, Color("#3a2410"))
	z._s("wanne", 1.15, func() -> void: z.blick_z = (func() -> Vector3: return d.x.origin); z.g.tief = .8; z.nach(.30, func() -> void: z._nah_tief(u0 + U * .12)); z.nach(.45, func() -> void: z.klang("schieben")); z.links.call(); z.hand("r", func(u: float) -> Transform3D: var x := h; x.origin = v0.lerp(u0, .30 * smoothstep(.40, .66, u)) + R * .128 + U * .142; return x, .42, "umarmung", .04), func(u: float) -> void: d.x.origin = v0.lerp(u0, .30 * smoothstep(.40, .66, u) + .70 * smoothstep(.60, .96, u)))          # das letzte Stueck rutscht sie von selbst
	z._s("oel_ab", 1.55, func() -> void: z.links.call(); z.blick_z = (func() -> Vector3: return B); z.g.tief = z.rad_; z.klang("oel"); z.hand("r", func(u: float) -> Transform3D: return rh(z, B - U * .035 + a * .008, _roll(clampf(u * 2.2, 0.0, 1.0), 1.0)), .35, "zwicken", .03), func(u: float) -> void: _strahl_x(strahl, B - U * .050 - a * .01, Vector3(u0.x, u0.y + .014, u0.z), u > .30 and u < .97, 1.0 - .55 * u), func() -> void: strahl.visible = false)
static func _oel(z: Node3D) -> void:
	var a: Vector3 = z.a; var R: Vector3 = z.Pj.basis.x; var B: Vector3 = (z.B0 as Vector3) + U * .050 + a * .004; var d: RefCounted = Pflege._dose(z, "flasche"); var st: Vector3 = (z.Pj as Transform3D) * Vector3(.30, 0, -.16); st.y = z._hoehe(st) + .226; var b0 := Basis(a, U, a.cross(U)); var steh := Transform3D(b0, st); d.x = steh; d.an = ""; var strahl := _strahl(z, Color("#a8741f"))
	var gi := func(k: float) -> Transform3D: var y: Vector3 = (-U * (.62 * k) - a * (.78 * k) + U * (1.0 - k)).normalized(); var x: Vector3 = a - y * y.dot(a); x = x.normalized() if x.length() > .05 else U; return Transform3D(Basis(x, y, x.cross(y)), B + U * lerpf(.10, .040, k) + a * lerpf(.14, .030, k))
	z._s("oel_holen", .60, func() -> void: z.links.call(); z.blick_z = (func() -> Vector3: return st); z.g.tief = .8; z.hand("r", func(_u: float) -> Transform3D: return steh * (d.rel.r as Transform3D), .52, "umarmung", .04), Callable(), func() -> void: z.nimm(d, "r"))
	z._s("oel_einfuellen", 1.95, func() -> void: z.g.tief = z.rad_; z.blick_z = (func() -> Vector3: return B); z._nah_klein(); z.nach(.6, func() -> void: z.klang("oel")); z.hand("r", func(u: float) -> Transform3D: return (gi.call(smoothstep(.12, .34, u) - smoothstep(.90, 1.0, u)) as Transform3D) * (d.rel.r as Transform3D), .50, "umarmung", .04), func(u: float) -> void: _strahl_x(strahl, d.x.origin, B, u > .36 and u < .90, 1.0), func() -> void: strahl.visible = false)
	z._s("oel_weg", .50, func() -> void: z.hand("r", func(_u: float) -> Transform3D: return steh * (d.rel.r as Transform3D), .46, "umarmung", .04), Callable(), func() -> void: d.an = ""; d.x = steh)
static func _strahl(z: Node3D, farbe: Color) -> MeshInstance3D: var s := MeshInstance3D.new(); var c := CylinderMesh.new(); c.top_radius = .0026; c.bottom_radius = .0017; c.height = 1.0; c.radial_segments = 8; var m := StandardMaterial3D.new(); m.albedo_color = farbe; m.roughness = .08; m.metallic_specular = .8; c.material = m; s.mesh = c; z.add_child(s); s.top_level = true; s.visible = false; return s
static func _strahl_x(s: MeshInstance3D, p: Vector3, e: Vector3, an_: bool, dick: float) -> void: s.visible = an_; if an_: s.global_transform = Transform3D(Basis(Vector3(dick, 0, 0), Vector3(p.x - e.x, maxf(p.y - e.y, .01), p.z - e.z), Vector3(0, 0, dick)), (p + e) * .5)

# ================================================================ Probe am Ende
static func probe(z: Node3D) -> void:
	var fam: String = z.fam; var slot := str(z.auf.get("slot", "")); if z.stufe == 0: return
	if z.id == "rocks": (_probe_rad if fam in ["rad", "bremse"] else _probe_licht if fam == "strom" else _probe_blick).call(z); return
	match fam:
		"kerze", "zylinder", "vergaser", "auspuff", "motor": _probe_motor(z)
		"strom":
			if slot in ["zuendung", "regler", "controller", "ladegeraet"]: _probe_motor(z)
			else: _probe_licht(z)
		"kette", "antrieb", "rad":
			if fam == "antrieb" and ((Pflege._rad(z, true)[0] as Vector3) - (z.B0 as Vector3)).slide(U).length() > .40: _probe_motor(z)          # Primaertrieb, Variomatik: das Hinterrad ist zu weit weg
			else: _probe_rad(z)
		"bremse": _probe_hebel(z)
		"fahrwerk": _probe_feder(z)
		"lenkung": _probe_lenker(z)
		_: _probe_blick(z)
## Schnitt: er steht schon da, der Wagen ist zur Seite geschoben. ziel: worum es geht (Kamera und Blick)
static func _tisch_weg(z: Node3D, er: Vector3) -> void:          ## im Schnitt rueckt auch der Tisch mit dem alten Teil dahin, wo Platz ist: nicht in seine Beine, nicht ans Moped, nicht in den Wagen
	var a: Vector3 = z.a; var R: Vector3 = z.Pj.basis.x; var t0: Vector3 = z.tisch.global_position; var best := Vector3.ZERO; var note := -INF
	for w: float in [0.0, .3, .6, .9, 1.3]:
		for r: float in [0.0, -.45, .45, -.9, .9]:
			var c := a * w + R * r; var q := t0 + c; var frei := minf(minf((q - er).slide(U).length() - .80, (q - (z.wagen as Node3D).global_position).slide(U).length() - .72), (q - (z.B0 as Vector3)).dot(a) - .62); var n := minf(frei, 0.0) * 10.0 - c.length(); if n > note: note = n; best = c
	for d: RefCounted in z.dinge:
		if d.an == "" and d != z.neu and (d.x.origin - t0).slide(U).length() < .55 and d.x.origin.y > z._boden0 + .02 and not z.bolzen.any(func(b: Dictionary) -> bool: return b.d == d and b.o < .02): d.x.origin += best; d.ruhe.origin += best; d.von.origin += best
	z.tisch.global_position += best
static func _schnitt(z: Node3D, x: Transform3D, ziel: Vector3) -> void:
	for n: Node3D in z.frei_weg: if is_instance_valid(n): n.visible = true
	var a: Vector3 = z.a; var weg := a * .55; if z.wagen and is_instance_valid(z.wagen) and not z.weggeschoben:
		z.weggeschoben = true; var w0: Vector3 = z.wagen.global_position; for d: RefCounted in z.dinge:
			if d.an == "" and d.x.origin.y > w0.y + z.wagen_h - .06 and (d.x.origin - w0).slide(U).length() < .48 and d != z.neu and not z.bolzen.any(func(b: Dictionary) -> bool: return b.d == d and b.o < .02): d.x.origin += weg; d.ruhe.origin += weg; d.von.origin += weg
		z.wagen.global_position += weg
		if z.tisch and is_instance_valid(z.tisch): _tisch_weg(z, x.origin)
	var g: RefCounted = z.g; g.knie = 0.0; g.kk = 0.0; g.tief = 0.0; g.spreiz = 0.0; g.stemm = 0.0; for s: String in z.haende: var h: RefCounted = z.haende[s]; h.k = 0.0; h.k0 = 0.0; h.k1 = 0.0; h.ziel = Callable(); h.f = "locker"
	g.setze(Vector3(x.origin.x, z._hoehe(x.origin), x.origin.z), x.basis.get_euler().y); z.Pj = Transform3D(x.basis, Vector3(x.origin.x, z._boden0, x.origin.z)); z.steht = true; z.B = ziel; z.blick_z = func() -> Vector3: return ziel
	for i in 8: g.bild(1.0 / 20.0)
	z._ganz(false)
static func _griff_ort(z: Node3D, s: float) -> Node3D:
	var q := "ik_hand_" + ("l" if s < 0.0 else "r"); var v := str((z.visual.get("varianten") as Dictionary).get("lenker", "")) if z.visual.get("varianten") is Dictionary else ""; var k := _kn(z, q + "__" + v); return k if k else _kn(z, q)
static func _seite(z: Node3D) -> float: return z.s_ if z.s_ != 0.0 else -1.0
## Platz neben dem Moped, Blick zum Moped
static func _neben(z: Node3D, s: float, ab: float, zz: float) -> Transform3D: var M: Transform3D = z.M; var n: Vector3 = M.basis * Vector3(s, 0, 0); return Transform3D(Basis(U, atan2(n.x, n.z)), M * Vector3(s * ab, 0, zz))
## Hand von oben am Griff, von der Seite her
static func _hand_griff(z: Node3D, k: Node3D, s: float, h: String) -> Transform3D: var n: Vector3 = z.M.basis * Vector3(s, 0, 0); var v: Vector3 = z.M.basis * Vector3(0, 0, -1); return Gang.griff(h, k.global_position + U * .014 + n * .02, -n * .55 + v * .35 - U * .30, -U * .9 + v * .2)
static func _schuettelt(z: Node3D, t: float, k: float) -> void:
	var m: Variant = z.visual.get("model"); if not m is Node3D: return
	var x := merke(z, m); var am := .0013 * k; (m as Node3D).transform = x; m.position += Vector3(sin(t * 143.0) * am * .45, absf(sin(t * 147.0)) * am, sin(t * 151.0 + 1.3) * am * .5); m.rotation.z += sin(t * 137.0) * am * .9
static func _qualm(z: Node3D) -> CPUParticles3D:
	var p: CPUParticles3D = Pflege._nebel(z, Color(.74, .75, .80, .16), .10, 20, .55, 13.0, 1.0); p.direction = z.M.basis * Vector3(0, .25, 1); var k: Node3D = null; var v := str((z.visual.get("varianten") as Dictionary).get("auspuff", "")) if z.visual.get("varianten") is Dictionary else ""; k = _kn(z, "fx_exhaust__" + v); if k == null: k = _kn(z, "fx_exhaust")
	p.top_level = true; if k: p.global_position = k.global_position
	else: p.amount = 1
	return p
static func _probe_motor(z: Node3D) -> void:
	if z.id == "eride": _probe_licht(z); return
	var ks := _kn(z, "kickstarter"); if ks is MeshInstance3D and ks.is_visible_in_tree() and not z.id in ["jet", "ninja", "r125", "rieju"]: _antreten(z, ks)
	else: _anlasser(z)
static func _antreten(z: Node3D, ks: MeshInstance3D) -> void:
	var v: PackedVector3Array = ks.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]; var we := 0.0; for q in v: we = maxf(we, q.y * q.y + q.z * q.z)
	var su := Vector3.ZERO; var n := 0
	for q in v:
		if q.y * q.y + q.z * q.z > we * .80: su += q; n += 1
	var fern := su / maxf(1.0, n); var M: Transform3D = z.M; var ol: Vector3 = M.affine_inverse() * (ks.global_transform * fern); var s := signf(ol.x) if absf(ol.x) > .02 else -1.0; var bein := "r" if s < 0.0 else "l"; var hd := bein
	var x := Transform3D(M.basis.orthonormalized(), M * Vector3(s * (absf(ol.x) + .20), 0, ol.z + .13)); var k := [0.0, 0.0, 0.0]; var rauch: Array = [null]
	z._s("antreten", 1.30, func() -> void:
		_schnitt(z, x, M * Vector3(ol.x, .50, ol.z)); z.einstellung(M * Vector3(s * 2.05, .74, -1.75), M * Vector3(s * 1.80, .66, -1.45), M * Vector3(s * .22, .72, ol.z - .05), M * Vector3(s * .22, .66, ol.z), 40.0, 3.0); merke(z, ks); var gr := _griff_ort(z, s); if gr: z.hand(hd, func(_u: float) -> Transform3D: return Gang.griff(hd, gr.global_position + U * .014, M.basis * Vector3(-s * .15, -.25, -1), -U), .30, "lenker", .02)
		z.fuss = func() -> void: _fuss(z, bein, ks.global_transform * fern + U * .010, k[0]); z.nach(.44, func() -> void: z.klang("kick")); z.nach(.78, func() -> void: z.klang("anspringen_beta" if z.id == "beta" else "anspringen")),
	func(u: float) -> void:
		var t := u * 1.30; k[0] = smoothstep(.06, .36, t); var d := smoothstep(.42, .60, t) - smoothstep(.62, .76, t) + smoothstep(.80, .96, t) - smoothstep(1.02, 1.18, t); z.g.hocke = .16 * d; setz(z, "kickstarter", Basis(Vector3.RIGHT, signf(fern.z) * d * 1.02)); if t > .95: _schuettelt(z, z.zeit, 1.0))
	z._s("laeuft", 1.15, func() -> void: rauch[0] = _qualm(z); rauch[0].emitting = true; z.blick_z = (func() -> Vector3: return M * Vector3(0, .55, .30)), func(u: float) -> void: k[0] = 1.0 - smoothstep(0.0, .35, u); z.g.hocke = 0.0; _schuettelt(z, z.zeit, 1.0 - smoothstep(.85, 1.0, u)), func() -> void: rauch[0].emitting = false; z.fuss = Callable())
## Ballen auf den Tritt, der Rest des Beins folgt
static func _fuss(z: Node3D, s: String, p: Vector3, k: float) -> void:
	if k < .002: return
	var r: Node3D = z.r; var bi: Dictionary = r.bi; var fi: int = bi["foot_" + s]; var q := Quaternion(Vector3.RIGHT, .16 * k) * (r.R[fi] as Quaternion).slerp(Quaternion(Vector3.UP, 0.0), k); var o: Vector3 = (z.g.lage() as Transform3D).affine_inverse() * p; var ab: Vector3 = q * ((r.rh[bi["ball_" + s]] as Vector3) - (r.rh[fi] as Vector3)); var an_ := o - ab + Vector3(0, float(r._sohle), 0); var von: Vector3 = r.P[fi]
	var ziel := von.lerp(an_, k) + Vector3(0, .05 * sin(PI * k), .04 * sin(PI * k)); r._ik(bi["thigh_" + s], bi["calf_" + s], fi, ziel, Vector3(.10 if s == "r" else -.10, .25, -1).normalized(), r.rn["thigh_" + s], r.laenge["thigh_" + s]); r._setz(fi, q); r._fk(); r._schreiben()
## Knopf am Lenker, dann laeuft er (Jetforce, Ninja, R125)
static func _anlasser(z: Node3D) -> void:
	var s := _seite(z); var gr := _griff_ort(z, s); if gr == null: _probe_blick(z); return
	var gl: Vector3 = (z.M as Transform3D).affine_inverse() * gr.global_position; var x := _neben(z, s, absf(gl.x) + .36, gl.z + .10); var rauch: Array = [null]
	z._s("anlasser", 1.20, func() -> void: _schnitt(z, x, gr.global_position - U * .30); z.hand("r", func(_u: float) -> Transform3D: return _hand_griff(z, gr, s, "r"), .42, "daumen", .03); z.nach(.50, func() -> void: z.klang("jet_anlasser")), func(u: float) -> void: if u > .55: _schuettelt(z, z.zeit, .5))
	z._s("laeuft", 1.25, func() -> void: rauch[0] = _qualm(z); rauch[0].emitting = true; licht(z, true); (z.haende.r as Object).set("f", "lenker"), func(u: float) -> void: _schuettelt(z, z.zeit, 1.0 - smoothstep(.85, 1.0, u)), func() -> void: rauch[0].emitting = false; licht(z, false))
static func _probe_licht(z: Node3D) -> void:
	var s := _seite(z); var gr := _griff_ort(z, s); var slot := str(z.auf.get("slot", "")); var wo: Vector3 = z.B0; var x := _neben(z, s, 1.02, .10)
	if gr and z.id != "rocks": var gl: Vector3 = (z.M as Transform3D).affine_inverse() * gr.global_position; x = _neben(z, s, absf(gl.x) + .36, gl.z + .10)
	z._s("schalter", .70, func() -> void: _schnitt(z, x, wo.lerp(x.origin + U * .9, .25)); z.blick_z = (func() -> Vector3: return wo); if gr and z.id != "rocks": z.hand("r", func(_u: float) -> Transform3D: return _hand_griff(z, gr, s, "r"), .42, "daumen", .03); z.nach(.58, func() -> void: z.klang("klick")))
	z._s("licht_probe" if slot != "hupe" else "hupe_probe", 1.60, func() -> void: if slot == "hupe": z.klang("hupe"); z.nach(.62, func() -> void: z.klang("hupe")), func(u: float) -> void: var h := fposmod(u * 2.0, 1.0) < .62 and u < .98 or u > .72 and u < .95; var n: int = 1 if h else 0; if n != z.lampe: z.lampe = n; (blinken if slot == "blinker" else licht).call(z, h); if slot == "blinker": z.klang("blink"), func() -> void: licht(z, false); if slot == "blinker": blinken(z, false))
static func _probe_hebel(z: Node3D) -> void:
	var s := _seite(z); var gr := _griff_ort(z, s); if gr == null: _probe_blick(z); return
	var gl: Vector3 = (z.M as Transform3D).affine_inverse() * gr.global_position; var x := _neben(z, s, absf(gl.x) + .36, gl.z + .10); z._s("zum_hebel", .55, func() -> void: _schnitt(z, x, gr.global_position - U * .20); z.hand("r", func(_u: float) -> Transform3D: return _hand_griff(z, gr, s, "r"), .46, "offen", .03))
	for i in 3:
		z._s("pumpen", .52, func() -> void: z.klang("hebel"); (z.haende.r as Object).set("f", "lenker"); z.nach(.30, func() -> void: (z.haende.r as Object).set("f", "offen")), func(u: float) -> void: var d := smoothstep(0.0, .35, u) - smoothstep(.60, 1.0, u); feder(z, .010 * d, 0.0); z.g.beuge = .06 * d; if z.visual.has_method("_licht_setzen") and z.id != "rocks": z.visual._licht_setzen(0.0, 1.0 if d > .4 else 0.0))
static func _probe_feder(z: Node3D) -> void:
	var s := _seite(z); var gr := _griff_ort(z, s); var si := _kn(z, "ik_seat"); if gr == null or si == null: _probe_blick(z); return
	var iv: Transform3D = (z.M as Transform3D).affine_inverse(); var gl := iv * gr.global_position; var sl := iv * si.global_position; var x := _neben(z, s, absf(gl.x) + .26, (gl.z + sl.z) * .5); var vor_h := "l" if s < 0.0 else "r"; var hin_h := "r" if s < 0.0 else "l"; var n: Vector3 = z.M.basis * Vector3(s, 0, 0)
	z._s("auflegen", .60, func() -> void: _schnitt(z, x, z.M * Vector3(0, .62, 0)); z.hand(vor_h, func(_u: float) -> Transform3D: return _hand_griff(z, gr, s, vor_h), .48, "lenker", .03); z.hand(hin_h, func(_u: float) -> Transform3D: return Gang.griff(hin_h, si.global_position + n * .07 + U * .012, -n * .8 - U * .2, -U), .48, "offen", .03))
	for i in 2: z._s("einfedern", .78, func() -> void: z.nach(.26, func() -> void: z.klang("feder_tief")), func(u: float) -> void: var d := smoothstep(0.0, .34, u) - 1.12 * smoothstep(.40, .74, u) + .12 * smoothstep(.74, 1.0, u); feder(z, .052 * d, .046 * d); z.g.hocke = .22 * maxf(d, 0.0); z.g.beuge = .22 * maxf(d, 0.0), func() -> void: z.g.hocke = 0.0; z.g.beuge = 0.0)
static func _probe_lenker(z: Node3D) -> void:
	var s := _seite(z); var gr := _griff_ort(z, s); if gr == null: _probe_blick(z); return
	var gl: Vector3 = (z.M as Transform3D).affine_inverse() * gr.global_position; var x := _neben(z, s, absf(gl.x) + .38, gl.z + .10); z._s("zum_lenker", .55, func() -> void: _schnitt(z, x, gr.global_position - U * .15); z.hand("r", func(_u: float) -> Transform3D: return _hand_griff(z, gr, s, "r"), .46, "lenker", .03))
	z._s("lenken", 1.70, func() -> void: z.klang("dreh"); z.nach(.85, func() -> void: z.klang("dreh")), func(u: float) -> void: setz(z, "steer", Basis(U, .30 * sin(u * TAU) * smoothstep(0.0, .1, u))))
## Rad anschubsen und zusehen, wie es rund laeuft
static func _probe_rad(z: Node3D) -> void:
	var hinten: bool = z.fam != "rad" and z.fam != "bremse" or z.auf.get("hinten", false); var w := Pflege._rad(z, hinten); var mi: Vector3 = w[0]; var ra: float = w[1]; var a: Vector3 = z.a; var R: Vector3 = z.Pj.basis.x; var breit: float = clampf((w[3] as Vector3).x * .5, .03, .08)
	if z.id == "rocks": mi = z.B0; ra = .27; breit = .0
	var hin := signf(((z.B0 as Vector3) - mi).dot(R)); if hin == 0.0: hin = 1.0
	var vorw: float = signf((z.M.basis.z as Vector3).dot(R)); var h := Gang.griff("r", Vector3.ZERO, -a * .30 + U * .72 - R * .50, -a)
	z._s("rad_drehen", 1.95, func() -> void:
		z.links.call(); z.klang("freilauf"); z.blick_z = (func() -> Vector3: return mi); if z.fam == "rad": z._rad_sicht(R * z.rollt, true)
		else: z._ganz(false)
		z.hand("r", func(u: float) -> Transform3D: var x := h; var wi: float = hin * .75 - vorw * .75 * smoothstep(.16, .34, u); x.origin = mi + a * (breit + .014 + .06 * smoothstep(.32, .45, u)) + (U * cos(wi) + R * sin(wi)) * ra * .86; return x, .28, "offen", .02),
	func(u: float) -> void: heben(z, hinten, smoothstep(0.0, .12, u) * (1.0 - smoothstep(.93, 1.0, u))); var e := clampf((u - .18) / .80, 0.0, 1.0); rad(z, hinten, -9.0 * (1.0 - pow(1.0 - e, 2.2))))
static func _probe_blick(z: Node3D) -> void:
	var x: Transform3D = z.Pj; x.origin += z.a * .30; var B: Vector3 = z.B0
	z._s("zuruecktreten", .85, func() -> void: z.frei("", .4); z.g.knie = 0.0; z.g.tief = 0.0; z.steht = true; z.blick_z = (func() -> Vector3: return B); z._ganz(false))
	z._s("betrachten", 1.15, func() -> void: z.hand("r", func(_u: float) -> Transform3D: return (z.g.lage() as Transform3D) * Gang.griff("r", Vector3(.20, 1.02, -.24), Vector3(-.75, .25, -.45), Vector3(-.2, .1, 1)), .50, "locker", .02))
