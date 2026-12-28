extends RefCounted
## HAENDE, DIE ETWAS TUN: fuehrt g.greif eines Gangs (bike/zufuss_gang.gd, bike/werk_gang.gd) weich von Ziel zu Ziel. Fuer Beamte (polizei_figur.gd) und fuer den Spieler in Kontrolle und Festnahme.
##   var h := Haende.new(gang)
##   h.zu("r", ziel, sek, finger, pol)   ziel = Transform3D im Figurraum (vor ihm = -z) oder Callable, die eine Weltlage liefert (die Hand folgt ihr)
##   h.weg("r", sek) Arm haengt wieder · h.dran("r") angekommen? · h.takt(dt) VOR gang.bild
## lage(ort, finger, quer) baut eine Handlage: finger = Handgelenk -> Finger, quer = Zeigefinger -> kleiner Finger. griff(s, ort, finger, flaeche): flaeche = wohin die Handflaeche zeigt
var g: RefCounted; var a := {}
func _init(gang: RefCounted) -> void: g = gang
static func lage(ort: Vector3, finger: Vector3, quer: Vector3) -> Transform3D:
	var x := finger.normalized(); var y := quer - x * quer.dot(x); y = y.normalized() if y.length() > .01 else x.cross(Vector3.UP).normalized(); return Transform3D(Basis(x, y, x.cross(y)), ort)
static func griff(s: String, ort: Vector3, finger: Vector3, flaeche: Vector3) -> Transform3D:
	var x := finger.normalized(); var n := flaeche * (1.0 if s == "r" else -1.0); n = n - x * n.dot(x); n = n.normalized() if n.length() > .01 else x.cross(Vector3.UP).normalized(); var y := n.cross(x); return Transform3D(Basis(x, y, x.cross(y)), ort)
func _welt(z: Variant) -> Transform3D: return z.call() if z is Callable else g.lage() * (z as Transform3D)
func zu(s: String, z: Variant, sek := .5, f := "locker", pol := Vector3(0, -.8, .5)) -> void:
	var alt: Dictionary = a.get(s, {}); var k := float(alt.get("k", 0.0)); var von := Transform3D(); if k > .02: von = g.lage().affine_inverse() * (alt.x as Transform3D)
	a[s] = {z = z, von = von, neu = k <= .02, k = k, k0 = k, t = 0.0, d = maxf(sek, .05), f = f, pol = pol, weg = false, x = alt.get("x", Transform3D())}
func weg(s: String, sek := .45) -> void: if a.has(s): a[s].weg = true; a[s].t = 0.0; a[s].d = maxf(sek, .05); a[s].k0 = a[s].k; a[s].f = "locker"
func alle_weg(sek := .45) -> void: for s: String in a.keys(): if not a[s].weg: weg(s, sek)
func dran(s: String) -> bool: return a.has(s) and not a[s].weg and float(a[s].t) >= float(a[s].d)
func hat(s: String) -> bool: return a.has(s) and not a[s].weg
func takt(dt: float) -> void:
	for s: String in a.keys():
		var q: Dictionary = a[s]; q.t = float(q.t) + dt; var u := clampf(float(q.t) / float(q.d), 0.0, 1.0); var e := u * u * u * (u * (u * 6.0 - 15.0) + 10.0)          # kleinster Ruck: so greift ein Mensch
		if q.weg:
			q.k = float(q.k0) * (1.0 - e); if u >= 1.0: a.erase(s); g.greif.erase(s); continue
		else:
			var z := _welt(q.z); if q.neu: q.x = z; q.k = e
			else: var von: Transform3D = g.lage() * (q.von as Transform3D); q.x = von.interpolate_with(z, e); q.k = lerpf(float(q.k0), 1.0, e)
		g.greif[s] = {x = q.x, k = q.k, f = q.f, pol = q.pol, ruht = true}
func leer() -> void: for s: String in a: g.greif.erase(s)
func _leeren() -> void: leer(); a.clear()
