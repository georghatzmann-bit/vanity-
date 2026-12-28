extends RefCounted
## MITSPIELER ZU FUSS. Der eigene Spieler schickt zehnmal je Sekunde, wo er laeuft (nur solange er zu Fuss ist), bei den anderen laeuft dieselbe Figur mit derselben Haltung (bike/zufuss_gang.gd).
##   Nachricht {t = "fuss", nr, s Zaehler, a 1|0 zu Fuss, x, y, z, g Gier, v m/s, l Luft 0|1, u 1 = liegt am Boden, b Kopf, j Nummer des letzten Sprungs, h Steigen oder Fallen m/s}. j und h fehlen bei aelteren Spielen, dann zaehlt nur l. Das Ende (a = 0) geht sicher hinaus.
##   k = er tankt gerade (bike/tanken.gd netz(), gezeigt von net/mittanken.gd), fehlt sonst und bei aelteren Spielen
##   mc = er sitzt im McDonald's oder ist gerade dabei (net/mitsitz.gd), fehlt sonst und bei aelteren Spielen
##   sende(net, dt) je Bild · sauber(d, nr) -> {} | geprueft · an_spieler(eintrag, d) · am Mitfahrer: .fuss.an, .fuss.ort, .fuss.lauf(dt) Stelle, .fuss.bild(dt) Figur
const Gang := preload("res://scripts/bike/zufuss_gang.gd")
const Paket := preload("res://scripts/net/paket.gd")
const Mittanken := preload("res://scripts/net/mittanken.gd")
const Mitsitz := preload("res://scripts/net/mitsitz.gd")
var tankt: RefCounted; var sitzt := Mitsitz.new(); static var _tk := -1; static var _sz := 0
static var _t := 0.0; static var _war := false; static var _s := 0; static var _j := 0; static var _l := 0
var an := false; var ort := Vector3.ZERO; var gang := Gang.new(); var _m: Node3D; var _ziel := Vector3.ZERO; var _gier := 0.0; var _v := 0.0; var _luft := false; var _h := 0.0; var _sprung := -1; var _hop := false; var _liegt := false; var _kopf := 0.0; var _alter := 0.0; var _nr := -1; var _lt := 0.0; var _vz := 0.0; var _alt := Vector3.ZERO; var _zv := Vector3.ZERO
static func sende(net: Node, dt: float) -> void:
	_t -= dt; var f: Node3D = Game.fuss; if is_instance_valid(f) and f.sprung_nr != _j: _j = f.sprung_nr; _t = 0.0          # Absprung, Abheben und Landen sofort melden
	if is_instance_valid(f) and int(f.gang.luft > 0.0) != _l: _l = 1 - _l; _t = 0.0
	var tk: Dictionary = f.tanken.netz() if is_instance_valid(f) and f.get("tanken") else {}; var tz := int(tk.p) * 2 + int(tk.f) if not tk.is_empty() else -1; if tz != _tk: _tk = tz; _t = 0.0
	var zi: Dictionary = Mitsitz.von_mir(f) if is_instance_valid(f) else {}; var zz := int(zi.p) * 5 + int(zi.f) if not zi.is_empty() else 0; if zz != _sz: _sz = zz; _t = 0.0
	var da: bool = Game.zu_fuss() and f.zustand != f.Z.STEIGT_AB and f.zustand != f.Z.STEIGT_AUF and f.zustand != f.Z.MITFAHRT          # hinten bei einem Freund: das zeigt net/sozius.gd
	if is_instance_valid(f) and not da and f.zustand == f.Z.GESTUERZT and f._vom_moped and f._lieg_t > .3: da = true          # vom Moped gefallen: wo er liegt, damit er bei allen am selben Fleck aufsteht
	if not da and not _war or da and _t > 0.0: return
	_t = .1; _s += 1; var d := {t = "fuss", nr = net.ich, s = _s, a = 1 if da else 0}; _war = da; if not da and is_instance_valid(f) and f.zustand == f.Z.MITFAHRT: d.mf = 1
	if da and f.zustand == f.Z.GESTUERZT and f._ruhig > .1: _t = .4                                    # liegt still: selten reicht
	if da: var p: Vector3 = f.global_position; d.merge({x = snappedf(p.x, .01), y = snappedf(p.y, .01), z = snappedf(p.z, .01), g = snappedf(f.gier, .01), v = 0.0 if f.zustand == f.Z.GESTUERZT else snappedf(f.gang.v, .01), l = 1 if f.gang.luft > 0.0 else 0, u = 1 if f.zustand == f.Z.GESTUERZT else 0, b = snappedf(f.gang.blick.x, .05), j = f.sprung_nr, h = snappedf(clampf(f.velocity.y, -30.0, 9.0) if f.gang.luft > 0.0 else 0.0, .01)})
	if da and not tk.is_empty(): d.k = tk
	if da and not zi.is_empty(): d.mc = zi
	if net.gastgeber: net.an_alle(d, not da)
	else: net._an(1, d, not da)
static func sauber(d: Dictionary, nr: int) -> Dictionary:
	var o := {t = "fuss", nr = nr, s = int(Paket.zahl(d, "s", 0, 2000000000, -1)), a = int(Paket.zahl(d, "a", 0, 1, -1))}; if o.s < 0 or o.a < 0: return {}
	if d.has("mf"): o.mf = 1
	if o.a == 1:
		for k: Array in [["x", -1600.0, 1600.0], ["y", -100.0, 900.0], ["z", -2100.0, 2100.0], ["g", -7.0, 7.0], ["v", 0.0, 9.0], ["l", 0.0, 1.0], ["u", 0.0, 1.0], ["b", -2.0, 2.0]]:
			var w := Paket.zahl(d, k[0], k[1], k[2], NAN); if is_nan(w): return {}
			o[k[0]] = w
		o.j = int(Paket.zahl(d, "j", 0, 999, -1)); o.h = Paket.zahl(d, "h", -30.0, 9.0, 0.0); if d.has("k"): o.k = Mittanken.sauber(d.k)
		if d.has("mc"): o.mc = Mitsitz.sauber(d.mc)
	return o
static func an_spieler(e: Dictionary, d: Dictionary) -> void:
	var k: Variant = e.get("knoten"); if d.is_empty() or not is_instance_valid(k): return
	if k.get("fuss") == null: k.fuss = new(); k.fuss._m = k
	k.fuss._nachricht(d)
func _nachricht(d: Dictionary) -> void:
	if int(d.s) <= _nr and _nr - int(d.s) < 100000: return
	_zv = ((Vector3(d.x, d.y, d.z) - _ziel) / clampf(_alter, .05, .6)).limit_length(40.0) if an and _liegt and d.has("x") and float(d.u) > .5 else Vector3.ZERO          # wie schnell er gerade rutscht
	_nr = int(d.s); _alter = 0.0
	if int(d.a) == 0: _ende(d.has("mf")); return
	if d.has("k") and tankt == null and not (d.k as Dictionary).is_empty(): tankt = Mittanken.new(); if not _m.tree_exiting.is_connected(tankt.ende): _m.tree_exiting.connect(tankt.ende)
	if tankt: tankt.nachricht(d.get("k", {}), _m)
	sitzt.nachricht(d.get("mc", {}), _m, int(d.nr))
	_ziel = Vector3(d.x, d.y, d.z); _gier = d.g; _v = d.v; _luft = d.l > .5; _liegt = d.u > .5; _kopf = d.b; _h = d.get("h", 0.0) if _luft else 0.0; var j := int(d.get("j", -1)); if j >= 0 and _sprung >= 0 and j != _sprung and gang.r != null: gang.springe(_v); _hop = true
	_sprung = j; if not an: an = true; ort = _ziel; _alt = ort; _vz = 0.0
## Sein Fahrzeug wird ausgetauscht (vom Moped ins Auto): Figur sofort zurueckgeben
func weg() -> void:
	an = false; sitzt.ende(); if tankt: tankt.ende()
	if gang.r != null and is_instance_valid(gang.r): gang.aus()
func _ende(hinten := false) -> void:
	sitzt.ende(); if gang.r != null and is_instance_valid(gang.r) and gang.r.get("gang") != gang: gang.r = null; an = false          # sitzt schon hinten bei jemandem: Figur nicht anfassen
	if tankt: tankt.ende()
	var war: bool = gang.r != null and is_instance_valid(gang.r) and not gang.r.get("_puppe"); an = false; var ein: bool = war and not hinten and _m != null and is_instance_valid(_m.n) and _m.n.has_method("einsteigen_fern") and ort.distance_to(_m.st.transform.origin) < 4.0
	if ein: _m.n.rider.auf_ab.merke()                      # Opel Rocks: er steigt durch die Tuer ein, aus der Haltung, in der er dasteht
	if war: gang.aus()
	if ein: _m.n.einsteigen_fern()
	gang.r = null
## Wo er ist, auch wenn ihn gerade niemand sieht oder das Modell noch laedt (Karte, Spielmodi, Polizei und Autos fragen danach). Ist seine Leitung weg, bleibt er stehen, wo er war
func lauf(dt: float) -> void:
	if not an: return
	_alter += dt; if _alter > 6.0 and not (_m != null and _m.fehlt): _ende(); return
	_alt = ort; var a := minf(_alter, .22); var z := _ziel + Basis(Vector3.UP, _gier) * Vector3.FORWARD * _v * a; if _luft and _h != 0.0: z.y += _h * a - 5.64 * a * a
	var hy := ort.y; ort = z if ort.distance_to(z) > 6.0 else ort.lerp(z, 1.0 - exp(-dt * 10.0)); if _luft and absf(hy - z.y) < 3.0: ort.y = lerpf(hy, z.y, 1.0 - exp(-dt * 26.0))          # Flugbahn statt Nachziehen, sonst kommt der Sprung nur halb so hoch an
func bild(dt: float) -> void:
	if not an or _m == null or not is_instance_valid(_m.n) or not is_instance_valid(_m.n.get("rider")): return
	var r: Node3D = _m.n.rider; if r.get("skel") == null: return
	var alt := _alt
	if _liegt:
		if r.get("_puppe"):
			if is_instance_valid(r.puppe): r.puppe.ziel = _ziel + _zv * minf(_alter, .25); r.puppe.ziel_v = _zv
		elif (_m.letzt as Dictionary).get("crashed", false) and not _m._lag: pass          # der Sturz vom Moped kommt gleich (mitfahrer.gd), das Bild ist einen Augenblick hinterher
		else: r.ragdoll(true, Basis(Vector3.UP, _gier) * Vector3.FORWARD * 1.5 + Vector3.UP * 1.3)
		return
	var g: Variant = r.get("gang"); if g != null and g != gang and is_instance_valid(_m.sitz_bei) and g.get("phase") in ["auf", "sitzt", "ab"]: return          # steigt gerade noch ab
	if r.get("_puppe"): gang.r = r; gang.aus_puppe(_ziel, _gier, 1.0); ort = _ziel; alt = ort
	elif gang.r != r or r.get("gang") != gang: gang.an(r, ort, _gier)
	gang.gier = lerp_angle(gang.gier, _gier, 1.0 - exp(-dt * 11.0)); var w := ort - alt; w.y = 0.0; _vz = lerpf(_vz, clampf(w.length() / maxf(dt, .001), 0.0, 6.5), 1.0 - exp(-dt * 12.0)); _lt = _lt + dt if _luft else 0.0
	gang.ort = ort; gang.v = _vz if _vz > .06 else 0.0; gang.luft = _lt + .12 if _luft else 0.0; gang.faellt = maxf(.60 - _lt, .02) if _luft and _hop else 9.0; _hop = _hop and (_luft or gang._spr >= 0.0); gang.hocke = 0.0; gang.blick = Vector2(_kopf, 0); if tankt: tankt.takt(dt, gang)
	if not sitzt.bild(dt, gang): gang.bild(dt)
