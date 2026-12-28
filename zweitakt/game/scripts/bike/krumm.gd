extends RefCounted
## KRUMM NACH DEM STURZ: verdreht Lenker (mit Griffen, Tacho und Spiegeln), den Hebel und die Fussrasten am Modell. Werte -1..1, + = rechts. 0 = wie neu.
## Die Lagen stehen in bike_visual._ruhe, darauf drehen Gas, Schalthebel und Spiegelwackeln weiter. Geht auch bei Mitspielern (net/mitfahrer.gd): nur die Zahlen muessen da sein.
const LENKER := 0.30                             ## rad: so weit steht der Lenker nach einem harten Sturz schief
const RASTE := 0.62
const HEBEL := 0.34

static func setze(v: Node, lenker: float, raste: float, hebel: float) -> void:
	if v == null or not v.get("kn") is Dictionary or not v.get("_ruhe") is Dictionary: return
	var kn: Dictionary = v.kn; var ruhe: Dictionary = v._ruhe; var st: Node3D = kn.get("steer"); if st == null: return
	var m: Dictionary = v.get_meta("krumm", {}); if not is_same(m.get("st"), st): m = {st = st, ruhe = {}, mitte = _mitte(kn)}; v.set_meta("krumm", m)      # neues Modell: neue Ruhelagen merken
	var o: Dictionary = m.ruhe; var c: Vector3 = m.mitte
	var dreh := Transform3D(Basis(Vector3.UP, -lenker * LENKER) * Basis(Vector3.BACK, -lenker * LENKER * 0.35), Vector3.ZERO); dreh = Transform3D(Basis.IDENTITY, c) * dreh * Transform3D(Basis.IDENTITY, -c)
	for n: String in kn:
		var k: Node3D = kn[n]; if k == null or not is_instance_valid(k): continue
		var x := Transform3D.IDENTITY
		if n.begins_with("lenker__") or n.begins_with("griffe__") or n.begins_with("armaturen__") or n.begins_with("tacho__") or n.begins_with("spiegel__") or n.begins_with("ik_hand") or n.begins_with("grip_"):
			if k.get_parent() != st: continue
			x = dreh; if n.begins_with("griffe__") and n.ends_with("__r" if hebel > 0.0 else "__l"): var a := Vector3(0.0, c.y, c.z); x = x * Transform3D(Basis.IDENTITY, a) * Transform3D(Basis(Vector3.RIGHT, -absf(hebel) * HEBEL), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -a)
		elif n.begins_with("fussrast") and (n.ends_with("_r") or n.ends_with("_l")):
			var re := n.ends_with("_r"); if re != (raste > 0.0) and raste != 0.0 and not o.has(n): continue
			var w := absf(raste) if re == (raste > 0.0) else 0.0; var s := 1.0 if re else -1.0; var a := Vector3(0.11 * s, _hoehe(k), k.position.z if k.position.length() > 0.05 else _tiefe(k)); x = Transform3D(Basis.IDENTITY, a) * Transform3D(Basis(Vector3.BACK, s * w * RASTE) * Basis(Vector3.UP, -s * w * RASTE * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -a)
		else: continue
		if not o.has(n): o[n] = ruhe.get(n, k.transform)
		var neu: Transform3D = x * (o[n] as Transform3D); ruhe[n] = neu; k.transform = neu

## Drehpunkt: Mitte der Lenkerklemmung (im Rahmen der Lenkung)
static func _mitte(kn: Dictionary) -> Vector3:
	for n: String in ["lenker__stock", "lenker__enduro", "lenker__stummel", "griffe__stock__l"]:
		if kn.has(n) and kn[n]: var a := _kasten(kn[n]); if a.size != Vector3.ZERO: var c := a.get_center(); return Vector3(0.0, a.position.y + a.size.y * 0.35, c.z)
	return Vector3(0, 0.3, 0)
static func _hoehe(k: Node3D) -> float: var a := _kasten(k); return a.get_center().y
static func _tiefe(k: Node3D) -> float: var a := _kasten(k); return a.get_center().z
static func _kasten(k: Node3D) -> AABB:
	var a := AABB(); var da := false; var l: Array = [k]; l.append_array(k.find_children("*", "MeshInstance3D", true, false))
	for n: Node in l:
		if not n is MeshInstance3D or (n as MeshInstance3D).mesh == null: continue
		var x := Transform3D.IDENTITY; var q: Node = n; while q != k.get_parent() and q is Node3D: x = (q as Node3D).transform * x; q = q.get_parent()
		var b := x * (n as MeshInstance3D).get_aabb(); a = a.merge(b) if da else b; da = true
	return a
