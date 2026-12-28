extends RefCounted
## PLATZ HINTEN: Darf auf diesem Moped jemand mitfahren, und wo sitzt er? (net/sozius.gd, bike/sozius_haltung.gd)
##   geht(cfg) -> "" | "einsitz" | "rasten" | "auto" · marken(moped) -> {sitz, hand_l, hand_r, fuss_l, fuss_r} im Rahmen des Mopeds · KG
const KG := 65.0
const ABSTAND := .29                      ## so weit sitzt er mindestens hinter dem Fahrer
## Teile, mit denen hinten niemand mehr sitzen kann
const EINSITZER := ["sit_hoecker", "er_sit_kurz", "er_sit_dick", "ni_sit_hoecker", "ni_sit_hoecker2", "ni_sit_race", "jt_sit_carbon", "yr_sit_hoecker", "yr_sit_hoecker2"]
## Mopeds, die ab Werk hinten keine Rasten haben: erst mit diesem Teil
const RASTEN := {eride = "er_fus_sozius"}
static func geht(cfg: Dictionary) -> String:
	var id := str(cfg.get("bike", "s51")); if id == "rocks": return "auto"
	var t: Dictionary = cfg.parts if cfg.get("parts") is Dictionary else {}
	for s: String in t: if str(t[s]) in EINSITZER: return "einsitz"
	if RASTEN.has(id) and not RASTEN[id] in t.values(): return "rasten"
	return ""
static func marken(m: Node3D) -> Dictionary:
	var v: Variant = m.get("visual"); var o := {}; if not is_instance_valid(v) or not v.has_method("marker") or not m.is_inside_tree(): return o
	var inv := m.global_transform.affine_inverse()
	for k: Array in [["sitz", "ik_pass_seat"], ["vorn", "ik_seat"], ["hand_l", "ik_pass_hand_l"], ["hand_r", "ik_pass_hand_r"], ["fuss_l", "ik_pass_foot_l"], ["fuss_r", "ik_pass_foot_r"]]:
		var n: Node3D = v.marker(k[1]); if n == null: return {}
		o[k[0]] = inv * n.global_position
	(o as Dictionary).sitz.z = maxf(o.sitz.z, o.vorn.z + ABSTAND)
	for s: String in ["fuss_l", "fuss_r"]: if o[s].y < .2: o[s] = Vector3(-.166 if s == "fuss_l" else .166, .294, .454)          # Star: Marke liegt am Boden
	return o
