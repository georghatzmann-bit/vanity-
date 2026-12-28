extends RefCounted
## KLEINTEILE FUER DEN FILM IN DER WERKSTATT (schraub_extra.gd): Schrauben, Muttern, Dichtung, Duese, Feder, Schlauch, Kabel, Schale, Wanne.
## bau(art) -> Node3D. Ursprung wie bei teil_bild.gd: +X zeigt zum Schrauber. Schrauben: Ursprung unter dem Kopf, Gewinde nach -X. Schale und Wanne: +X ist oben.
## Jedes Netz entsteht einmal beim ersten Gebrauch und ist winzig (unter 1500 Ecken).
const T := preload("res://scripts/bike/teil_bild.gd"); const Z := preload("res://scripts/world/zapfsaeule.gd")
const ME := Color("#d0a24c"); const SCHWARZ := Color("#0c0c0d")
static var _l := {}
static func bau(art: String) -> Node3D: var o := Node3D.new(); var m := MeshInstance3D.new(); m.mesh = netz(art); o.add_child(m); return o
## Gewinde: feine Rillen, die man beim Herausdrehen wandern sieht
static func _gewinde(st: SurfaceTool, lang: float, r: float) -> void:
	var p := []; var n := int(lang / .0022)
	for i in n + 1: p.append([-lang + i * .0022, r if i % 2 == 0 else r * .84])
	T._dreh(st, p, T.ST, Vector3.ZERO, 12)
static func _eck(st: SurfaceTool, x0: float, x1: float, r: float, c: Color) -> void: Z.haut(st, [[Vector3(x0, 0, 0), Vector2(r * .93, r * .93), 2.0], [Vector3(x0 + .001, 0, 0), Vector2(r, r), 2.0], [Vector3(x1 - .0012, 0, 0), Vector2(r, r), 2.0], [Vector3(x1, 0, 0), Vector2(r * .86, r * .86), 2.0]], c, 6)
## Ring mit Loch um X
static func _ring(st: SurfaceTool, d: float, ri: float, ra: float, c: Color, sei := 28) -> void: _topf(st, [[0.0, ri], [0.0, ra], [d, ra], [d, ri], [0.0, ri]], c, sei)
## Offenes Gefaess um X (oben = +X): p = [[x, Halbmesser], ...] aussen vom Boden zum Rand hinauf und innen wieder hinunter. T._dreh kann das nicht, es verdreht den Ring, sobald es zurueck geht
static func _topf(st: SurfaceTool, p: Array, c: Color, sei := 36) -> void:
	st.set_color(c); for i in p.size() - 1:
		var x0: float = p[i][0]; var r0: float = p[i][1]; var x1: float = p[i + 1][0]; var r1: float = p[i + 1][1]
		for s in sei:
			var v := TAU * s / sei; var w := TAU * (s + 1) / sei; var m := (v + w) * .5; var aus := Vector3(r0 - r1, cos(m) * (x1 - x0), sin(m) * (x1 - x0))
			var a := Vector3(x0, cos(v) * r0, sin(v) * r0); var b := Vector3(x0, cos(w) * r0, sin(w) * r0); var d := Vector3(x1, cos(v) * r1, sin(v) * r1); var e := Vector3(x1, cos(w) * r1, sin(w) * r1)
			if r0 > .0001: Z._drei(st, a, b, e, aus)
			if r1 > .0001: Z._drei(st, a, e, d, aus)
static func netz(art: String) -> ArrayMesh:
	if _l.has(art): return _l[art]
	var am := ArrayMesh.new(); var ka := Z.neu(0); var ru := Z.neu(1); var pl := Z.neu(1); var gu := Z.neu(1)
	match art:
		"sechskant": _gewinde(ru, .024, .0040); T._dreh(ru, [[0.0, .0112], [.0014, .0112]], T.ST, Vector3.ZERO, 20); _eck(ka, .0014, .0082, .0088, T.ST)
		"mutter": _gewinde(ru, .026, .0038); _eck(ka, 0.0, .0082, .0088, T.ST); T._dreh(ru, [[.0080, .0036], [.0125, .0036], [.0130, .0030]], T.ST, Vector3.ZERO, 12)
		"inbus": _gewinde(ru, .022, .0036); T._dreh(ru, [[0.0, .0064], [.0004, .0068], [.0064, .0068], [.0070, .0062]], T.DU, Vector3.ZERO, 20); Z.haut(ka, [[Vector3(.0066, 0, 0), Vector2(.0036, .0036), 2.0], [Vector3(.0072, 0, 0), Vector2(.0036, .0036), 2.0]], SCHWARZ, 6)
		"kreuz":
			_gewinde(ru, .020, .0030); T._dreh(ru, [[0.0, .0066], [.0012, .0068], [.0028, .0058], [.0038, .0036]], T.ST, Vector3.ZERO, 20)
			T._kasten(ka, Vector3(.0034, 0, 0), Vector3(.0008, .0040, .0009), SCHWARZ); T._kasten(ka, Vector3(.0034, 0, 0), Vector3(.0008, .0009, .0040), SCHWARZ)
		"achse": _gewinde(ru, .030, .0062); T._dreh(ru, [[0.0, .0170], [.0020, .0170]], T.ST, Vector3.ZERO, 24); _eck(ka, .0020, .0130, .0140, T.ST); T._dreh(ru, [[.0128, .0058], [.0185, .0058], [.0190, .0050]], T.ST, Vector3.ZERO, 14)
		"schloss":          # Kettenschloss: zwei Bolzen, Lasche, Federblech
			for y: float in [-.0064, .0064]: T._dreh(ru, [[-.012, .0020], [.0042, .0020]], T.ST, Vector3(0, 0, y), 10)
			Z.haut(ru, [[Vector3(0, 0, 0), Vector2(.0112, .0050), 2.6], [Vector3(.0014, 0, 0), Vector2(.0112, .0050), 2.6]], T.ST, 20); Z.haut(ru, [[Vector3(.0020, 0, 0), Vector2(.0104, .0040), 2.6], [Vector3(.0028, 0, 0), Vector2(.0104, .0040), 2.6]], ME, 20)
		"schale": _topf(ru, [[0.0, 0.0], [0.0, .046], [.001, .050], [.015, .056], [.016, .0555], [.015, .0535], [.0030, .047], [.0026, .040], [.0026, 0.0]], T.ST)
		"dichtung": _ring(pl, .0014, .024, .036, Color("#8d8f7c"), 32)
		"dichtring": _ring(ru, .0030, .0155, .0205, T.KU, 28)
		"duese": T._dreh(ru, [[-.012, .0026], [-.002, .0030], [-.001, .0030]], ME, Vector3.ZERO, 14); _eck(ka, -.001, .007, .0052, ME)
		"feder":          # Auspufffeder laengs Y, ein Haken an jedem Ende
			var p := [Vector3(.004, -.034, 0), Vector3(-.001, -.031, 0), Vector3(0, -.026, 0)]
			for i in 73: var w := TAU * i / 9.0; p.append(Vector3(cos(w) * .0056, -.024 + i * .048 / 72.0, sin(w) * .0056))
			p.append_array([Vector3(0, .026, 0), Vector3(-.001, .031, 0), Vector3(.004, .034, 0)]); T._weg(ru, p, .0011, T.ST, 6)
		"schlauch":          # Ende bei 0, geht nach oben ins Moped
			T._weg(gu, [Vector3(-.004, 0, 0), Vector3(.006, .012, .001), Vector3(.012, .036, .006), Vector3(.004, .072, .020), Vector3(-.022, .104, .034), Vector3(-.050, .120, .040)], .0050, T.SW, 12); T._dreh(ru, [[-.0014, .0062], [.0014, .0062]], T.ST, Vector3(.0065, .013, .001), 16)
		"kerzenstecker":
			T._dreh(pl, [[-.026, .0092], [-.004, .0104], [.010, .0104], [.021, .0075]], T.SW, Vector3.ZERO, 20); T._weg(gu, [Vector3(.018, 0, 0), Vector3(.030, .010, .002), Vector3(.030, .040, .008), Vector3(.012, .080, .022), Vector3(-.024, .110, .034), Vector3(-.050, .124, .040)], .0036, T.SW, 10)
		"kabel":
			Z.haut(pl, [[Vector3(-.012, 0, 0), Vector2(.0090, .0062), 5.0], [Vector3(.012, 0, 0), Vector2(.0096, .0068), 5.0], [Vector3(.016, 0, 0), Vector2(.0060, .0050), 3.0]], T.WE, 20)
			for y: float in [-.0032, 0.0, .0032]: T._weg(pl, [Vector3(.014, 0, y), Vector3(.026, .010, y), Vector3(.026, .040, y + .006), Vector3(.008, .078, y + .020), Vector3(-.030, .112, y + .034), Vector3(-.055, .124, y + .040)], .0017, [T.RO, T.SW, Color("#3f7f52")][int((y + .0032) / .0032 + .5)], 7)
		"wanne": _topf(pl, [[0.0, 0.0], [0.0, .117], [.004, .128], [.056, .148], [.060, .154], [.062, .152], [.058, .142], [.010, .120], [.008, .108], [.008, 0.0]], T.DU, 40)
	for q: Array in [[ka, "metall"], [ru, "metall"], [pl, "plast"], [gu, "gummi"]]: if T._voll(q[0]): Z.fertig(q[0], am, q[1])
	_l[art] = am; return am
