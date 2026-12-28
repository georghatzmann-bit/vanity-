extends RefCounted
## Zusammenstoesse, Stuerze, Zuruecksetzen – und die Stunt-Wertung (Wheelie, Stoppie, Flips, Drift, Beinahe-Unfall).
## Stellschrauben: SCHLAG = so viel m/s Geschwindigkeitsaenderung wirft den Fahrer ab (+ "schutz" vom Sturzbuegel); LIEGEZEIT = Sekunden bis zum Aufstehen;
##   STREIF = so schnell quer zur Wand prallt es nur ab und faehrt weiter (flacher Winkel). Bordstein und Boden am Rahmen kratzen nur. In den ersten 0,45 s nach der Wand wirft nichts den Fahrer ab, der nur zurueckfedert.
const SCHLAG := 5.2
const LIEGEZEIT := 2.7
const KIPP := 1.13                          ## 65 Grad: ab hier ist das Moped nicht mehr zu retten
const STREIF := 4.6                         ## so schnell (m/s quer zur Wand) darf man eine Wand flach streifen und faehrt weiter (+ 1.4 mit voller Fahrhilfe)

var rider_shape := 5
var t := 0.0                                ## Zeit seit Sturz
var sparks: GPUParticles3D
var last_landing := {}                      ## {quality, vn, roll, pitch, yaw, flips, air} fuer HUD/Tests
var last_impact := 0.0
var reason := ""
const REIB_MOPED := 0.54                      ## liegendes Moped auf Asphalt: Versuche 3,5 bis 5,5 m/s²
var _vh: Array[Vector3] = []                ## Tempo der letzten 0,15 s, so wie es ohne Zusammenstoss war
var _heb := 2.0; var _kipp_t := 0.0; var _down := 0.0; var _touch := 0.0; var _scrape := 0.0; var _scrape_pos := Vector3.ZERO; var _scrape_n := Vector3.UP
var _soft := false; var _vr := []
# Wand flach getroffen: abprallen (bike.gd uebernimmt neu_v und dreht um "dreh" weg)
var prallt := false; var neu_v := Vector3.ZERO; var dreh := 0.0; var wand_n := Vector3.ZERO; var wand_t := 9.0; var wand_v := 0.0; var wand_vy := 0.0      ## wand_v = Tempo vor der Beruehrung: mehr wird es danach nicht
# Stunts
var _wh_d := 0.0; var _wh_t := 0.0; var _wh_gap := 0.0; var _wh_a := 0.0; var _wh_live := 0.0; var _wh_max := 0.0
var _st_d := 0.0; var _st_t := 0.0; var _st_gap := 0.0
var _sk_d := 0.0; var _sk_t := 0.0; var _sk_gap := 0.0                      ## Scrape: Meter und Sekunden, die das Heck gekratzt hat (Anzeige: hud.gd)
var _dr_d := 0.0; var _dr_t := 0.0; var _dr_gap := 0.0; var _dr_a := 0.0
var _bo_t := 0.0; var _bo_yaw := 0.0
var _in_air := false; var _air_t := 0.0; var _rot_x := 0.0; var _rot_y := 0.0; var _air_v := Vector3.ZERO; var _air_p := Vector3.ZERO; var _whip := 0.0; var _tricks := {}
var _near := {}; var _near_cd := 0.0; var _n := 0; var _mile := 0.0; var _neu := 0.0; var _neu_t := 0.0
var _front := Vector3.ZERO; var _front_v := 0.0      ## frontal gegen Wand oder Auto: Fahrtrichtung davor und so schnell prallt es zurueck (m/s), siehe _prallen()
const DREHT := 8.0; const DREHT_Y := 4.0                ## rad/s: schneller dreht sich das Moped im Sturz nicht lange (ueberhaupt / um die Hochachse)
const PRALL := 0.13; const NASE := 0.95              ## Anteil vom Tempo, der zurueckkommt · rad, so hoch darf das Heck dabei steigen
var _sphere: SphereShape3D; var _sq: PhysicsShapeQueryParameters3D

# --- Zusammenstoss ----------------------------------------------------------------------------------------------------
func contacts(b: RigidBody3D, s: PhysicsDirectBodyState3D, hitv: Vector3, dt: float) -> void:
	_touch = maxf(0.0, _touch - dt); _scrape = 0.0; wand_t += dt; _vh.append(b._v_set); if _vh.size() > 9: _vh.pop_front()
	var n := s.get_contact_count()
	if n == 0:
		if b.wf.ob == 1 and b.wf.n1.y < 0.4 and b.wf.contact and wand_t > 0.15 and b._tick >= 20 and not b.st.crashed: _abprallen(b, b.wf.n1, b.wf.gv, b._v_set)      # nur das Vorderrad beruehrt die Wand
		return
	_touch = 0.15; var imp := hitv.length(); var head := false; var car: Object = null
	for i in n:
		if s.get_contact_local_shape(i) in [rider_shape, 6] and rider_shape == 5 or s.get_contact_local_shape(i) == rider_shape: head = true
		var o := s.get_contact_collider_object(i)
		if o is CollisionObject3D and o.collision_layer & 8: car = o
		_scrape_pos = s.get_contact_collider_position(i); _scrape_n = s.get_contact_local_normal(i)
	_scrape = s.linear_velocity.length(); last_impact = imp
	if b._tick < 20: return
	if imp > 0.8: b.rumble(clampf(imp * 0.15, 0.1, 1.0)); shake(b, clampf(imp * 0.08, 0.0, 0.8))
	if b.st.crashed: return
	var wn := Vector3.ZERO; var vc := Vector3.ZERO; var steil := 0; var tief := 0; var bo := minf(b.wf.p0.y, b.wr.p0.y) + 0.22
	for i in n:
		var q := s.get_contact_local_normal(i); if s.get_contact_collider_position(i).y < bo: tief += 1; continue      # Rahmen kratzt am Boden oder Bordstein
		if absf(q.y) > 0.55: continue
		var r: Vector3 = b._x - s.get_contact_collider_position(i); if q.x * r.x + q.z * r.z < 0.0: q = -q
		if s.get_contact_collider_object(i) is RigidBody3D and not car: continue
		wn += q; vc += s.get_contact_collider_velocity_at_position(i); steil += 1
	if steil > 0 and _abprallen(b, wn, vc / steil, b._v_set): return
	if tief == n and b._B.y.y > 0.45 and (b.st.contact_f or b.st.contact_r) and imp < 4.5:
		neu_v = b._v_set * 0.995; neu_v.y = maxf(neu_v.y, minf(s.linear_velocity.y, 0.5)); prallt = true; return
	var A: float = b.assist; var up: float = b._B.y.y
	if imp > SCHLAG + 2.2 * A + float(b.p.schutz): fall(b, imp, "auto" if car else "wand")
	elif head and (imp > (2.6 + 1.6 * A if up > 0.6 else 1.6 + 1.2 * A) or up < 0.35): fall(b, maxf(imp, 2.0), "kopf")

## Hauswand, Zaun oder Auto flach getroffen: das Moped prallt ab, dreht sich an der Wand entlang und faehrt weiter. false = zu steil oder zu schnell
func _abprallen(b: RigidBody3D, n: Vector3, vc: Vector3, v0: Vector3) -> bool:
	n.y = 0.0; if n.length_squared() < 0.01 or b._B.y.y < 0.35: return false
	n = n.normalized(); var v := v0 - vc; var vn := -v.dot(n); var vt := v + n * vn; vt.y = 0.0; var t := vt.length()
	if wand_t > 0.3: wand_v = Vector2(v0.x, v0.z).length(); wand_vy = v0.y
	if vn < 0.02: wand_n = n; wand_t = minf(wand_t, 0.2); return vn > -3.0 and t > 1.5      # gleitet schon weg
	if vn > STREIF + 1.4 * b.assist + float(b.p.schutz): return false
	if t < 2.5 or vn > t * 1.05:                                                       # steil getroffen: aufrecht regeln das Rad und die Federn, in Schraeglage stuetzt sich der Fahrer langsam ab
		if absf(b._B.x.y) < 0.2: return false
		neu_v = vc + vt * 0.6 + n * (0.5 + 0.12 * vn); neu_v.y = v0.y; prallt = true; wand_n = n; wand_t = 0.0; _vr.clear(); dreh = 0.0; return true
	var w := vn / maxf(sqrt(vn * vn + t * t), 0.1)                                     # Sinus des Winkels zur Wand
	if wand_t > 0.3: b.rumble(clampf(vn * 0.2, 0.1, 0.8)); shake(b, clampf(vn * 0.06, 0.02, 0.3))
	neu_v = vc + vt * (1.0 - 0.02 - 0.30 * w * w - 0.10 * w) + n * (0.7 + 0.18 * vn); neu_v.y = v0.y; prallt = true; wand_n = n; wand_t = 0.0; _vr.clear()
	var fl := Vector3.UP.cross(b._B.x); fl.y = 0.0; var ziel := (vt / t + n * 0.07).normalized()
	dreh = 0.0 if fl.dot(vt) < 0.0 or fl.normalized().dot(n) > 0.07 else -fl.normalized().signed_angle_to(ziel, Vector3.UP)      # + = rechts herum
	return true

func fall(b: RigidBody3D, impact: float, why: String) -> void:
	if b.st.crashed: return
	var v: Vector3 = b._v; b.st.crashed = true; reason = why; t = 0.0; _kipp_t = 0.0; _heb = clampf(0.9 + 0.09 * _vorher(v, "wand").length(), 1.1, 2.9); _soft = v.length() < 2.2 and impact < 3.0
	_cancel(b); b.st.wheelie = false; b.st.stoppie = false
	if b.rider and b.rider.has_method("ragdoll"): var ab := abwurf(why, impact, v, b._w, _vorher(v, why), b._B, b._B * (Vector3(0, 1.0, 0.2) - b.center_of_mass)); b.rider.ragdoll(true, ab.v, {w = ab.w, art = why, moped = b, vor = _vorher(v, why)})
	var L: float = b.M; b._mass_props(false)
	# Fahrer springt ab: das leichtere Moped bekommt einen Dreher
	b._dw += Vector3(b._rng.randf_range(-1, 1), b._rng.randf_range(-1.4, 1.4), b._rng.randf_range(-1, 1)) * clampf(impact * 0.25, 0.2, 2.2) * (L / b.M) * 0.6
	b.physics_material_override.friction = REIB_MOPED; b.physics_material_override.bounce = 0.03; b._dw += b._w.limit_length(6.5) - b._w; if why == "lenker": b._dv -= Vector3(v.x, 0, v.z) * 0.22      # das Vorderrad blockiert, der Fahrer fliegt voraus
	_front = Vector3.ZERO
	if why in ["wand", "auto"]:                                                     # frontal gegen Wand oder Auto: Gabel und Rad geben nach, das Moped prallt ein Stueck zurueck und bleibt tief. Vorher stieg es 1,2 m hoch, stand eine Sekunde auf der Nase und fiel durch den Fahrer
		var vh := _vorher(v, why); vh.y = 0.0; var fl := Vector3.UP.cross(b._B.x); fl.y = 0.0
		if vh.length() > 7.0 and fl.length() > 0.5 and fl.normalized().dot(vh.normalized()) > 0.8: _front = vh.normalized(); _front_v = clampf(PRALL * vh.length(), 0.6, 2.4); _heb = minf(_heb, 0.8 + 0.065 * vh.length())
	if b._shapes.size() > rider_shape: b._shapes[rider_shape].set_deferred("disabled", true)
	if b._shapes.size() > 6 and rider_shape == 5: b._shapes[6].set_deferred("disabled", true)
	b._emit("crash", [impact, b.global_position]); shake(b, clampf(0.35 + impact * 0.06, 0.0, 1.0)); b.rumble(1.0)
	var s: Variant = b._game("state"); if s is Dictionary and s.has("stats") and mine(b): s.stats.crashes = int(s.stats.get("crashes", 0)) + 1

## Tempo kurz vor dem Schlag: Das Moped steht schon an der Wand, der Fahrer fliegt mit dem weiter, was er vorher hatte
func _vorher(v: Vector3, why: String) -> Vector3:
	if not why in ["wand", "auto", "kopf", "lenker"]: return v
	var o := v
	for x: Vector3 in _vh: if x.length() > o.length(): o = x
	return o
## ABWURF: mit welchem Schwung verlaesst der Fahrer den Sitz? Grundlage ist immer, was sein Platz auf dem Moped gerade wirklich macht (Tempo plus Drehung), dazu kommt die Eigenheit der Sturzart.
##   v, w = Tempo und Drehung des Mopeds · vor = Tempo vor dem Schlag · B = Lage des Mopeds · sitz = vom Schwerpunkt zum Fahrer. Rueckgabe {v, w}. Auch fuer Mitspieler (net/mitfahrer.gd)
static func abwurf(why: String, impact: float, v: Vector3, w: Vector3, vor: Vector3, B: Basis, sitz: Vector3) -> Dictionary:
	var X := B.x; var fl := Vector3.UP.cross(X); fl = fl.normalized() if fl.length() > 0.1 else Vector3.FORWARD; var tv := v + w.limit_length(4.5).cross(sitz); var tw := w.limit_length(4.0); var sp := vor.length(); var zuf := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1))
	match why:
		"highsider":                                                                  # das Moped schnellt aus der Schraeglage hoch und schleudert ihn wie ein Katapult nach oben und aussen
			var r := signf(w.dot(fl)); tv.y = clampf(2.5 + 0.09 * sp, 2.6, 4.4); tw = fl * r * randf_range(2.2, 4.2) - X * randf_range(0.6, 2.2) + zuf * 0.8
		"rutscher", "umgekippt": tv.y = clampf(tv.y, -2.2, 0.4); tv -= fl * minf(sp * 0.03, 0.6); tw = w.limit_length(2.4) + zuf * 0.3      # er rutscht hinter dem Moped her
		"ueberschlag": tv = v * 0.88 + w.limit_length(3.0).cross(sitz) * 0.6 - fl * 0.9; tv.y = clampf(tv.y, -2.0, 1.0); tw = w.limit_length(2.6) + zuf * 0.3      # rutscht hinten runter und faellt auf den Ruecken, das Moped laeuft ohne ihn weiter
		"lenker": tv = vor * 0.96; tv.y = clampf(0.7 + 0.12 * sp, 0.8, 2.6); tw = -X * clampf(2.4 + 0.13 * sp, 2.4, 5.0) + zuf * 0.4
		"wand", "auto", "kopf":                                                       # das Moped steht, er nicht: Tank und Lenker heben ihn an, die Beine bleiben haengen, der Oberkoerper dreht nach vorn
			if B.y.y > 0.35: tv = Vector3(vor.x, 0, vor.z) * 0.86; tv.y = clampf(0.5 + 0.13 * sp, 0.6, 3.2); tw = -X * clampf(0.8 + 0.17 * sp, 1.0, 4.8) + zuf * 0.5
			if why == "auto" and B.y.y > 0.35: tv.y = clampf(0.6 + 0.19 * sp, 0.8, 4.1); tw = -X * clampf(1.0 + 0.20 * sp, 1.2, 5.2) + zuf * 0.5      # das Heck steigt und hebt ihn ueber Haube oder Dach (Fahrversuche: oberhalb von etwa 40 km/h geht der Oberkoerper ueber das Auto)
		"landung": tv.y *= 0.7; tw = w.limit_length(5.0) + zuf * 0.4
		_: tv.y += clampf(impact * 0.12 + 0.4, 0.4, 2.0); tw += zuf
	return {v = tv, w = tw}

## Mitspieler: Die Sturzart steht nicht im Paket, sie ergibt sich aus Lage, Drehung und dem Tempo kurz davor
static func art_fern(v: Vector3, w: Vector3, vor: Vector3, B: Basis) -> String:
	var fl := Vector3.UP.cross(B.x); fl = fl.normalized() if fl.length() > 0.1 else Vector3.FORWARD; var nick := -B.z.y; var roll := w.dot(fl)
	if nick > 0.75: return "ueberschlag"
	if nick < -0.5: return "lenker"
	if absf(roll) > 2.5 and roll * B.x.y > 0.0 and absf(B.x.y) < 0.75: return "highsider"      # war geneigt und schnellt hoch
	if vor.length() - v.length() > maxf(3.0, vor.length() * 0.35): return "wand"
	return "rutscher" if absf(B.x.y) > 0.3 else "umgekippt"

func mine(b: Node) -> bool: return is_same(b._game("player"), b)

## Sturz beenden, ohne das Moped zu bewegen: Fahrer sitzt wieder, Gewicht und Reibung wie beim Fahren
func aufstehen(b: RigidBody3D, fahrer := true) -> void:
	var was: bool = b.st.crashed; if was and is_instance_valid(b.verschleiss): b.verschleiss.aufgehoben()                       # Lenker und Hebel sind wieder grob gerade
	b.st.crashed = false; t = 0.0; _down = 0.0; _vh.clear(); _cancel(b); _in_air = false
	if fahrer and was and b.rider and b.rider.has_method("ragdoll"): b.rider.ragdoll(false, Vector3.ZERO)
	b._mass_props(true); b.physics_material_override.friction = 0.18; b.physics_material_override.bounce = 0.0
	if b._shapes.size() > rider_shape: b._shapes[rider_shape].set_deferred("disabled", false)

## Wieder aufstellen: letzte sichere Strassenposition, rechts auf der Fahrbahn, in Fahrtrichtung
func recover(b: RigidBody3D) -> void:
	aufstehen(b)
	var pos: Vector3 = b.safe_pos; var yaw: float = b.safe_yaw
	if b._hist.size() > 0: pos = b._hist[0][0]; yaw = b._hist[0][1]
	var geo := b.get_node_or_null("/root/Geo")
	if geo:
		var r: Dictionary = geo.road_near(Vector2(pos.x, pos.z), 14.0, func(q): return not int(q.get("f", 0)) == 3 and str(q.get("k", "")) not in ["footway", "path", "steps", "cycleway"])
		if not r.is_empty():
			var d: Vector2 = r.dir; if d.dot(Vector2(-sin(yaw), -cos(yaw))) < 0.0: d = -d
			var w: float = float(geo.map.roads[r.road].get("w", 5.0)); var side := Vector2(-d.y, d.x) * clampf(w * 0.24, 0.6, 2.2)
			pos = Vector3(r.pos.x + side.x, pos.y, r.pos.y + side.y); yaw = atan2(-d.x, -d.y)
	pos = _boden_unter(b, pos, geo)
	if not _platz_frei(b, pos, yaw):                      # Schranke, Zaun oder Auto genau hier: ein Stueck zurueck (oder vor), sonst klemmt das Moped und R hilft nicht
		var vor := Vector3(-sin(yaw), 0, -cos(yaw))
		for w: float in [-3.0, -5.0, 4.0, -8.0, 7.0, -12.0, 11.0]:
			var o := _boden_unter(b, pos + vor * w, geo); if absf(o.y - pos.y) < 2.5 and _platz_frei(b, o, yaw): pos = o; break
	var keep: Array = b._hist.duplicate(); b.teleport(pos, yaw); b._hist = keep.slice(0, 1); b._emit("respawned")

## Moped wieder in die Hand nehmen, ohne es zu versetzen (zufuss.gd)
func aufgehoben(b: RigidBody3D) -> void: _touch = 0.0; aufstehen(b, false)

func _boden_unter(b: RigidBody3D, pos: Vector3, geo: Node) -> Vector3:
	if not b.is_inside_tree(): return pos
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 4.0, pos - Vector3.UP * 30.0, 3); q.exclude = [b.get_rid()]
	var sp: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state
	var h := sp.intersect_ray(q) if sp else {}
	if not h.is_empty(): pos.y = h.position.y
	elif geo and absf(pos.x) < 1536.0 and absf(pos.z) < 2048.0: pos.y = maxf(pos.y, geo.height(pos.x, pos.z))
	return pos
## Passt das Moped mit Fahrer hier hin? (feste Dinge und Fahrzeuge, ohne Bordsteine)
func _platz_frei(b: RigidBody3D, pos: Vector3, yaw: float) -> bool:
	var sp: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state if b.is_inside_tree() else null
	if sp == null: return true
	var k := BoxShape3D.new(); k.size = Vector3(.6, .9, 2.0); var q := PhysicsShapeQueryParameters3D.new(); q.shape = k; q.collision_mask = 2 | 8; q.exclude = [b.get_rid()]
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3.UP * .9); return sp.intersect_shape(q, 1).is_empty()

func shake(b: Node, a: float) -> void:
	if not mine(b): return
	var c: Variant = b._game("camera")
	if is_instance_valid(c) and c is Node:
		for n in [c, c.get_parent()]: if n and n.has_method("shake"): n.shake(a); return

# --- je Physik-Takt -----------------------------------------------------------------------------------------------------
func tick(b: RigidBody3D, dt: float) -> void:
	var st: RefCounted = b.st; _n += 1
	_spark(b)
	if st.crashed:
		t += dt; b._dw -= b._w * minf(1.0, dt * (1.6 if _touch > 0.0 else 0.25))      # Blech, Lenker und Rasten nehmen den Schwung aus dem Ueberschlag
		_kreiseln(b, dt)
		if _touch > 0.0 and b._v.y > _heb: b._dv.y -= (b._v.y - _heb) * 0.5          # auch bei 80 km/h gegen die Wand fliegt es nicht in den Himmel
		if _front != Vector3.ZERO and t < 0.9: _prallen(b, dt)
		_umfallen(b, dt)
		if b.zufuss and b.zufuss.sturz(): return          # der Spieler steht selbst wieder auf (zufuss.gd)
		var slow: bool = b._v.length() < 0.6
		if t > LIEGEZEIT or (_soft and t > 1.3) or (slow and t > 2.0): recover(b)
		return
	# Vorderrad rammt eine Wand: in 50 ms zu viel Tempo verloren
	_vr.append(b._v); if _vr.size() > 6: _vr.pop_front()
	if b.wf.contact and b.wf.cn.y < 0.55 or b.wf.ob == 1 and b.wf.n1.y < 0.4:
		var dv: float = (_vr[0] - b._v).length()
		if dv > SCHLAG + 1.6 * b.assist + float(b.p.schutz) and _vr.size() == 6: fall(b, dv, "wand"); return
	var ground: bool = st.contact_f or st.contact_r
	# umgekippt / ueberschlagen
	if (ground or _touch > 0.0) and (absf(st.lean) > KIPP or absf(st.pitch) > (1.75 if not b.scrape else 2.2)):
		_down += dt
		if _down > 0.10: fall(b, clampf(b._v.length() * 0.35, 1.5, 8.0), "ueberschlag" if absf(st.pitch) > 1.75 else ("rutscher" if b._v.length() > 2.0 else "umgekippt")); _down = 0.0; return
	else: _down = 0.0
	# Highsider: Hinterrad fasst schlagartig, Moped wirft ab
	if ground and wand_t > 0.45 and absf(b._w.dot(-b._B.z)) > lerpf(8.5, 12.0, b.assist) and b._v.length() > 6.0: b._dv += Vector3.UP * 1.3; fall(b, 5.0, "highsider"); return
	if _n % 30 == 0 and st.contact_f and st.contact_r and absf(st.lean) < 0.5 and st.surface_r in ["asphalt", "concrete", "cobble"] and st.transform.basis.y.y > 0.9:
		var f: Vector3 = -st.transform.basis.z; b._hist.append([st.transform.origin, atan2(-f.x, -f.z)]); if b._hist.size() > 7: b._hist.pop_front()
	_stunts(b, st, dt)

## Kein Kreisel: 100 kg Blech drehen sich beim Rutschen ein- oder zweimal herum, nicht fuenfmal (gemessen 1900 Grad mit bis zu 1300 Grad/s). Was schneller dreht, wird rasch langsamer, am Boden auch das Drehen um die Hochachse
func _kreiseln(b: RigidBody3D, dt: float) -> void:
	var w: Vector3 = b._w; var l := w.length(); if l > DREHT: w *= 1.0 - (l - DREHT) / l * minf(1.0, dt * 14.0)
	var zu := absf(w.y) - DREHT_Y; if zu > 0.0: w.y -= signf(w.y) * zu * minf(1.0, dt * 9.0)
	if _touch > 0.0 or b.st.contact_f or b.st.contact_r: w.y *= 1.0 - minf(1.0, dt * 1.4 * smoothstep(0.3, 0.9, t))
	b._dw += w - b._w

## Nach dem frontalen Aufprall: rueckwaerts weg von der Wand (dahinter faellt der Fahrer herunter), das Heck steigt hoechstens rund 50 Grad und kommt wieder herunter
func _prallen(b: RigidBody3D, dt: float) -> void:
	var weg: float = -b._v.dot(_front)
	if t < 0.30 and weg < _front_v: b._dv -= _front * minf(_front_v - weg, 40.0 * dt)
	if b._v.y > _heb: b._dv.y -= (b._v.y - _heb) * minf(1.0, dt * 40.0)
	var nase: float = asin(clampf(b._B.z.y, -1.0, 1.0)); var X: Vector3 = b._B.x; var w: float = -b._w.dot(X)      # + = Nase tief, Heck hoch
	var darf := maxf(NASE - nase, 0.0) * 6.0 - maxf(nase - NASE, 0.0) * 3.0; if w > darf: b._dw += X * ((w - darf) * minf(1.0, dt * 25.0))
	b._dw.y -= b._w.y * minf(1.0, dt * 3.0)                                          # und es kreiselt nicht

## Auf Lenker und Sitzbank oder hochkant an der Wand bleibt kein Moped stehen: es kippt zur Seite, moeglichst weg vom Fahrer
func _umfallen(b: RigidBody3D, dt: float) -> void:
	var rechts: Vector3 = b._B.x
	if t < 0.35 or (_touch <= 0.0 and not b.st.contact_f and not b.st.contact_r) or absf(rechts.y) > 0.72 or b._v.length() > 1.6 or b._w.length() > 2.6: return
	_kipp_t += dt
	if _kipp_t > 3.0: return                                                         # eingeklemmt: dann bleibt es eben so liegen, ohne Zappeln
	var seite := signf(rechts.y)
	if absf(rechts.y) < 0.12:
		seite = 1.0; var pu: Variant = b.rider.get("puppe") if b.rider else null
		if pu and not pu.koerper.is_empty() and is_instance_valid(pu.koerper[0]) and (pu.koerper[0].global_position - b.global_position).dot(rechts) < 0.0: seite = -1.0
	b._dw += rechts.cross(Vector3.UP * seite).normalized() * (9.0 + 7.0 * _kipp_t) * dt      # der breite Lenker haelt dagegen, darum mit der Zeit mehr

func _spark(b: RigidBody3D) -> void:
	if DisplayServer.get_name() == "headless": return
	var on: bool = _scrape > 3.0 and _touch > 0.1 and (b.st.crashed or _scrape > 5.0)
	if sparks == null:
		if not on: return
		sparks = GPUParticles3D.new(); sparks.amount = 90; sparks.lifetime = 0.55; sparks.explosiveness = 0.1; sparks.top_level = true; sparks.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 8, 16))
		var m := ParticleProcessMaterial.new(); m.direction = Vector3.UP; m.spread = 38.0; m.initial_velocity_min = 2.0; m.initial_velocity_max = 7.5; m.gravity = Vector3(0, -9.8, 0); m.scale_min = 0.5; m.scale_max = 1.3
		m.particle_flag_align_y = true; m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE; m.emission_sphere_radius = 0.07; m.damping_min = 0.5; m.damping_max = 2.0
		var g := Gradient.new(); g.set_color(0, Color(1, 0.93, 0.7, 1)); g.set_color(1, Color(1, 0.25, 0.03, 0)); g.add_point(0.45, Color(1, 0.62, 0.18, 1)); var gt := GradientTexture1D.new(); gt.gradient = g; m.color_ramp = gt
		var mm := StandardMaterial3D.new(); mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mm.vertex_color_use_as_albedo = true; mm.albedo_color = Color(5.0, 3.6, 2.0); mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; mm.cull_mode = BaseMaterial3D.CULL_DISABLED
		var q := QuadMesh.new(); q.size = Vector2(0.008, 0.11); q.material = mm
		var q2 := QuadMesh.new(); q2.size = Vector2(0.008, 0.11); q2.material = mm
		sparks.process_material = m; sparks.draw_passes = 1; sparks.draw_pass_1 = q; sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; b.add_child.call_deferred(sparks)
	if not sparks.is_inside_tree(): return
	sparks.emitting = on
	if on:
		sparks.global_position = _scrape_pos + _scrape_n * 0.03
		var m: ParticleProcessMaterial = sparks.process_material; m.direction = (b._v.normalized() * 0.8 + _scrape_n * 0.5).normalized(); m.initial_velocity_max = clampf(_scrape * 0.8, 3.0, 13.0); m.initial_velocity_min = m.initial_velocity_max * 0.3

# --- Stunts ---------------------------------------------------------------------------------------------------------------
func _cancel(b: Node) -> void:
	if _wh_t > 0.0: b._emit("wheelie_live", [0.0, 0.0, 0.0])
	_vr.clear(); _wh_t = 0.0; _wh_d = 0.0; _wh_max = 0.0; _st_t = 0.0; _st_d = 0.0; _sk_t = 0.0; _sk_d = 0.0; _dr_t = 0.0; _dr_d = 0.0; _bo_t = 0.0; _bo_yaw = 0.0; _tricks.clear(); _in_air = false; _near.clear(); _neu = 0.0

func _stat(b: Node, key: String, v: float, best := true) -> void:
	if not mine(b): return
	var s: Variant = b._game("state"); if not s is Dictionary or not s.has("stats"): return
	s.stats[key] = maxf(float(s.stats.get(key, 0.0)), v) if best else float(s.stats.get(key, 0.0)) + v

func _score(b: Node, kind: String, pts: float, text: String) -> void: b._emit("stunt", [kind, int(roundf(pts / 5.0) * 5.0), text])

func _stunts(b: RigidBody3D, st: RefCounted, dt: float) -> void:
	var v: float = b._v.length()
	# Wheelie
	if st.wheelie:
		_wh_gap = 0.0; _wh_t += dt; _wh_d += v * dt; _wh_a += st.pitch * dt; _wh_max = maxf(_wh_max, st.pitch); _wh_live -= dt
		if _wh_live <= 0.0 and _wh_t > 0.25: _wh_live = 0.08; b._emit("wheelie_live", [_wh_d, _wh_t, rad_to_deg(st.pitch)])
	elif _wh_t > 0.0:
		_wh_gap += dt
		if _wh_gap > 0.22:
			b._emit("wheelie_live", [0.0, 0.0, 0.0])
			if _wh_t > 0.7 and _wh_d > 3.0:
				var avg := rad_to_deg(_wh_a / _wh_t); _stat(b, "wheelie_m", _wh_d); _stat(b, "wheelie_s", _wh_t)
				_score(b, "wheelie", _wh_d * 1.6 + _wh_t * 12.0 * (1.0 + avg / 45.0), "Wheelie %d m" % roundi(_wh_d) if _wh_d < 150.0 else "Monster-Wheelie %d m" % roundi(_wh_d))
			_wh_t = 0.0; _wh_d = 0.0; _wh_a = 0.0; _wh_max = 0.0
	# Scrape: das Heck kratzt. Wer absetzt und gleich wieder aufsetzt, sammelt weiter
	if b.scrape: _sk_gap = 0.0; _sk_t += dt; _sk_d += v * dt
	elif _sk_t > 0.0:
		_sk_gap += dt
		if _sk_gap > 1.2:
			if _sk_t > 0.3 and _sk_d > 1.0: _stat(b, "scrape_m", _sk_d); _stat(b, "scrape_s", _sk_t); _score(b, "scrape", 30.0 + _sk_d * 6.0 + _sk_t * 45.0, "Scrape %d m" % maxi(1, roundi(_sk_d)))
			_sk_t = 0.0; _sk_d = 0.0
	# Stoppie
	if st.stoppie: _st_gap = 0.0; _st_t += dt; _st_d += v * dt
	elif _st_t > 0.0:
		_st_gap += dt
		if _st_gap > 0.2:
			if _st_t > 0.45 and _st_d > 1.5: _score(b, "stoppie", 40.0 + _st_d * 9.0 + _st_t * 30.0, "Stoppie %d m" % roundi(_st_d))
			_st_t = 0.0; _st_d = 0.0
	# Drift, Burnout, Donut
	var yr: float = -b._w.y
	if st.contact_r and absf(st.slip_side) > 1.6 and v > 4.0 and not st.wheelie: _dr_gap = 0.0; _dr_t += dt; _dr_d += v * dt; _dr_a = maxf(_dr_a, absf(atan2(st.slip_side, maxf(absf(b.wr.vl), 0.5))))
	elif _dr_t > 0.0:
		_dr_gap += dt
		if _dr_gap > 0.3:
			if _dr_t > 0.45 and _dr_d > 5.0: _score(b, "drift", _dr_d * 5.0 * (0.6 + _dr_a), "Drift %d m" % roundi(_dr_d))
			_dr_t = 0.0; _dr_d = 0.0; _dr_a = 0.0
	if st.contact_r and st.spin_r > 3.0 and v < 5.0: _bo_t += dt; _bo_yaw += yr * dt
	elif _bo_t > 0.0:
		_bo_t -= dt * 3.0
		if _bo_t <= 0.0 or v > 6.0: _bo_t = 0.0; _bo_yaw = 0.0
	if absf(_bo_yaw) > TAU: _score(b, "drift", 120.0, "Donut"); _bo_yaw -= signf(_bo_yaw) * TAU
	elif _bo_t > 2.5 and absf(_bo_yaw) < 1.0: _score(b, "drift", 60.0, "Burnout"); _bo_t = 0.01; _bo_yaw = 0.0
	_air(b, st, dt)
	# Hoechstgeschwindigkeit
	var kmh := v * 3.6
	if st.contact_r and _n % 12 == 0:
		var s: Variant = b._game("state"); var old := float(s.stats.get("top", 0.0)) if s is Dictionary and s.has("stats") else 0.0
		if kmh > old and mine(b):
			_stat(b, "top", kmh); var m := floorf(kmh / 10.0) * 10.0
			if m >= 60.0 and m > maxf(floorf(old / 10.0) * 10.0, _mile): _mile = m; _neu = m; _neu_t = 0.0
		if _neu > 0.0:                       # erst melden, wenn sie nicht mehr schneller wird: EIN Rekord statt fuenf hintereinander
			_neu_t += dt * 12.0
			if _neu_t > 1.6 or kmh < _neu - 3.0: _score(b, "speed", _neu, "Neuer Rekord: über %d km/h" % int(_neu)); _neu = 0.0
	if _n % 6 == 0: _nearmiss(b, v, dt * 6.0)

func _air(b: RigidBody3D, st: RefCounted, dt: float) -> void:
	var ground: bool = st.contact_f or st.contact_r
	if not ground:
		if not _in_air: _in_air = true; _air_t = 0.0; _rot_x = 0.0; _rot_y = 0.0; _whip = 0.0; _tricks.clear(); _air_p = b._x
		_air_t += dt; _rot_x += b._w.dot(b._B.x) * dt; _rot_y -= b._w.y * dt; _air_v = b._v
		var dev: float = absf(wrapf(atan2(b._B.z.x, b._B.z.z) - b._air_ref, -PI, PI)); if absf(_rot_y) < 2.6: _whip = maxf(_whip, minf(dev, absf(st.lean) * 1.3))
		if st.trick != "": _tricks[st.trick] = _tricks.get(st.trick, 0.0) + dt
		return
	if not _in_air: return
	_in_air = false
	if _air_t < 0.28 or b.scrape and b._wh == 1 and _air_t < 0.7 and _air_v.y > -4.0: return      # das kratzende Heck ist kurz abgehoben und wieder unten: der Wheelie laeuft weiter
	# Landung bewerten: Neigung gegen den Boden, Richtung gegen Flugrichtung, Aufprall
	var n: Vector3 = b.wr.cn if st.contact_r else b.wf.cn; if n.y < 0.2: n = Vector3.UP
	var roll := absf(asin(clampf(b._B.x.dot(n), -1.0, 1.0))); var pit: float = asin(clampf((-b._B.z).dot(n), -1.0, 1.0)); var over: bool = b._B.y.dot(n) < 0.05
	var vh := _air_v - n * _air_v.dot(n); var fl: Vector3 = Vector3.UP.cross(b._B.x).normalized(); var yaw := absf(fl.signed_angle_to(vh.normalized(), Vector3.UP)) if vh.length() > 3.0 else 0.0
	var vn := maxf(0.0, -_air_v.dot(n)); var A: float = b.assist; var trav: float = (float(b.p.fw_v) + float(b.p.fw_h)) * 0.5
	var vmax := 5.6 + 28.0 * trav + 2.0 * A
	var back := int(floorf((_rot_x + 1.1) / TAU)) if _rot_x > 0.0 else 0; var front := int(floorf((-_rot_x + 1.1) / TAU)) if _rot_x < 0.0 else 0; var spin := int(floorf((absf(_rot_y) + 0.9) / TAU))
	var q := 1.0 - clampf(roll / 0.95, 0.0, 1.0) * 0.45 - clampf(absf(pit) / 1.1, 0.0, 1.0) * 0.3 - clampf(yaw / 1.2, 0.0, 1.0) * 0.3 - clampf((vn - vmax * 0.55) / (vmax * 0.45), 0.0, 1.0) * 0.35
	var selbst: bool = float(b.sprung_seit) < 0.95                                      # mit der Taste gesprungen (bike.gd _springen): kein Schlag aufs Moped oder die Pakete, aber auch keine Punkte fuers Huepfen
	last_landing = {quality = q, vn = vn if not selbst else minf(vn, 2.5), roll = roll, pitch = pit, yaw = yaw, back = back, front = front, spin = spin, air = _air_t, dist = Vector2(b._x.x - _air_p.x, b._x.z - _air_p.z).length()}
	b.rumble(clampf(vn * 0.12, 0.1, 1.0)); shake(b, clampf(vn * 0.045, 0.0, 0.6) * (0.35 if selbst else 1.0))
	var kurz: bool = _air_t < 0.6 and vn < 3.5 or selbst                                          # kleiner Hopser in der Kurve (Kante im Belag): Die Schraeglage gehoert dazu und ist kein Sturz
	if over or roll > (1.15 if kurz else lerpf(0.72, 0.98, A)) or pit < -1.05 or pit > (1.75 if kurz else 1.35) or (yaw > lerpf(1.0, 1.35, A) and vh.length() > 5.0) or vn > vmax: fall(b, maxf(vn, 3.0), "landung"); return
	if selbst: return
	_stat(b, "air_s", _air_t)
	var good := 1.25 if q > 0.8 else (1.0 if q > 0.5 else 0.6); var how := " – sauber!" if q > 0.8 else (" – gelandet" if q > 0.5 else " – gerade so")
	if q < 0.5:                                                                        # schraeg: Schlag ins Moped, Tempo weg
		b._dw += -b._B.z * signf(b._rng.randf() - 0.5) * (0.6 - q) * 2.4; b._dv -= vh * 0.12 * (1.0 - q)
	var multi := ["", "", "Doppel-", "Dreifach-", "Vierfach-"]
	if back > 0: _stat(b, "flips", back, false); _score(b, "backflip", 300.0 * back * back * good, multi[mini(back, 4)] + "Backflip" + how)
	if front > 0: _stat(b, "flips", front, false); _score(b, "frontflip", 350.0 * front * front * good, multi[mini(front, 4)] + "Frontflip" + how)
	if spin > 0: _score(b, "whip", 220.0 * spin * good, "%d-Grad-Drehung%s" % [spin * 360, how])
	elif _whip > 0.35 and back + front == 0: _score(b, "whip", 90.0 + _whip * 90.0 * good, "Whip" + how)
	for k in _tricks: if _tricks[k] > 0.3: _score(b, "air", (80.0 + 160.0 * _tricks[k]) * good, {superman = "Superman", nohander = "Freihändig", tabletop = "Tabletop"}.get(k, "Trick") + how)
	if _air_t > 0.55: _score(b, "air", _air_t * 45.0 + last_landing.dist * 1.5, "%s Sekunden Flug" % str(snappedf(_air_t, 0.1)).replace(".", ","))

func _nearmiss(b: RigidBody3D, v: float, dt: float) -> void:
	_near_cd = maxf(0.0, _near_cd - dt)
	if _touch > 0.0: _near.clear(); _near_cd = 1.0
	if v < 6.0 and _near.is_empty(): return
	if _sq == null: _sphere = SphereShape3D.new(); _sphere.radius = 1.25; _sq = PhysicsShapeQueryParameters3D.new(); _sq.shape = _sphere; _sq.collision_mask = 8; _sq.exclude = [b.get_rid()]
	_sq.transform = Transform3D(Basis(), b._x); var now := {}
	for r in b._space.intersect_shape(_sq, 4):
		var o: Object = r.collider; if o == null: continue
		var ov := Vector3.ZERO
		if o is RigidBody3D: ov = o.linear_velocity
		elif o.has_meta("velocity"): ov = o.get_meta("velocity")
		var rel: float = (b._v - ov).length()
		if rel > 6.5: now[r.collider_id] = rel
	if _near_cd <= 0.0:
		for id in _near:
			if not now.has(id): _score(b, "nearmiss", 30.0 + _near[id] * 4.0, "Haarscharf vorbei!"); _near_cd = 1.2; break
	_near = now
