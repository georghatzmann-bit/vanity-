extends "res://scripts/bike/auf_ab.gd"
## HINTEN AUF- UND ABSTEIGEN: dieselbe Bewegung wie in auf_ab.gd, aber am Moped eines anderen, ein Stueck weiter hinten. Die Haende gehen erst auf die Schultern des Fahrers, dann um ihn herum.
##   moped, fahrer (Figur des Fahrers oder null), marken (sozius_platz.gd) setzt sozius_haltung.gd
var moped: Node3D; var fahrer: Node3D; var marken := {}; var lage_m := Transform3D()          ## lage_m = wo das Moped in diesem Bild gezeigt wird
func _init(rider: Node3D) -> void: super(rider); griff_name = "umarmung"
func rahmen() -> Transform3D:
	var x := lage_m; var f := -x.basis.z.normalized(); if absf(f.y) > .8: return x.orthonormalized()
	var s := f.cross(Vector3.UP).normalized(); return Transform3D(Basis(s, s.cross(f), -f), x.origin)
func _sitzpunkt() -> Vector3: return marken.sitz
func platz() -> Transform3D: return Transform3D(Basis(Vector3.UP, GIER * seite), Vector3(.62 * seite, boden_y, float(marken.sitz.z) + .06))
func _heck_figur() -> Node3D: return moped.get("visual") if is_instance_valid(moped) else null
func _griff(s: String, d: Transform3D, sitz: Array, t: float, na: String) -> Array:
	if not is_instance_valid(fahrer) or fahrer.get("skel") == null or fahrer.get("_puppe"): var m: Vector3 = d * (marken["hand_" + s] as Vector3); return [m, sitz[1], sitz[2], Vector3(-1.0 if s == "l" else 1.0, -.5, .4)]
	var sg := -1.0 if s == "l" else 1.0; var a: int = fahrer.bi["upperarm_" + s]; var c: int = fahrer.bi["clavicle_" + s]; var p: Vector3 = ((fahrer.P[a] as Vector3) * .72 + (fahrer.P[c] as Vector3) * .28) + Vector3(0, .085, .02); var k := smoothstep(.58, .90, t)
	var vor := Vector3(-seite * .35, -.40, -.85).normalized() if s != na else Vector3(-seite * .10, -.35, -.93).normalized(); var pol := Vector3(sg * .9, -.35, .5)
	# auf dem Weg von der Schulter zum Bauch aussen am Arm des Fahrers vorbei
	return [(d * p).lerp(sitz[0], k) + d.basis * Vector3(sg * .20, .02, .05) * sin(PI * k), vor.slerp((sitz[1] as Vector3).normalized(), k), Vector3(sg, .15, 0).lerp(sitz[2], k), pol]
