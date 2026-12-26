extends RefCounted
## SCHRAUBEN AM STRASSENRAND: Wer die Taste haelt, steigt ab, kniet sich ans kaputte Teil und schraubt. Ist er fertig, steigt er wieder auf.
## Gehoert verschleiss.gd (_flicken). Bewegung: zufuss.gd (absteigen, aufsteigen, halt) und zufuss_gang.gd (hocke, hand). Fehlt der Fahrer (Tests, Fernsteuerung), laeuft nur der Balken.
enum P {AUS, STEIGT_AB, KNIET, FERTIG}
## wo am Moped (x links, z hinten), nach Slot
const ORT := {reifen = 0.62, felgen = 0.62, kette = 0.45, kettenrad = 0.45, ritzel = 0.2, bremsen = -0.55, gabel = -0.6, scheinwerfer = -0.75, griffe = -0.35, lenker = -0.35, ruecklicht = 0.85, kennzeichen = 0.85, auspuff = 0.5, daempfer = 0.45, spiegel = -0.3, blinker = 0.8, kuehler = -0.45, riemen = 0.35, gewichte = 0.3, variomatik = 0.3, regler = 0.15, akku = 0.05}
var phase := P.AUS; var _t := 0.0; var _z: Node3D; var _von := Vector3.ZERO; var _gier := 0.0

func an() -> bool: return phase == P.STEIGT_AB or phase == P.KNIET
## true, sobald der Fahrer am Teil kniet (oder niemand absteigen kann): dann laeuft der Balken
func takt(b: RigidBody3D, slot: String, dt: float) -> bool:
	_t += dt
	match phase:
		P.AUS, P.FERTIG:
			var z: Node3D = b.get("zufuss"); if z == null or not is_instance_valid(z) or not z.is_inside_tree() or z.geht_ab() != "" or not z.absteigen(): return b.get("abgestiegen") != true
			_z = z; z._f_nehmen(); phase = P.STEIGT_AB; _t = 0.0; return false
		P.STEIGT_AB:
			if not _da(): return false
			if _z.zustand == _z.Z.LAUFEN:
				if not "schrauben" in _z.halt: _z.halt.append("schrauben")
				phase = P.KNIET; _t = 0.0; _von = b.global_transform.affine_inverse() * _z.global_position; _gier = _z.gier
			elif _t > 4.0: ende(false)
			return false
		P.KNIET:
			if not _da() or _z.zustand != _z.Z.LAUFEN: ende(false); return false
			var e := smoothstep(0.0, 0.7, _t); var s := signf(_von.x) if absf(_von.x) > 0.2 else -1.0; var o := Vector3(s * 0.66, _von.y, float(ORT.get(slot, 0.15))); var p: Vector3 = b.global_transform * _von.lerp(o, e); p.y = _z.global_position.y
			_z.global_position = p; var w: Vector3 = b.global_transform * Vector3(0, 0, o.z) - p; _z.gier = lerp_angle(_z.gier, atan2(-w.x, -w.z), 1.0 - exp(-dt * 9.0))
			_z.gang.hocke = e; _z.gang.hand = e * (0.72 + 0.28 * sin(_t * 5.2) * (0.6 + 0.4 * sin(_t * 0.9)))      # zieht nach, greift um, zieht nach
			return _t > 0.55
	return false
func _da() -> bool: return is_instance_valid(_z) and _z.is_inside_tree()
## Aufhoeren: fertig = true steigt gleich wieder auf, sonst bleibt er zu Fuss neben dem Moped
func ende(fertig: bool) -> void:
	if phase == P.AUS or phase == P.FERTIG: return
	phase = P.FERTIG
	if _da(): _z.halt.erase("schrauben"); _z.gang.hocke = 0.0; _z.gang.hand = 0.0; if fertig and _z.zustand == _z.Z.LAUFEN: _z.aufsteigen()
	_z = null; _t = 0.0
