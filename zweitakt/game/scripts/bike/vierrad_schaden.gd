extends "res://scripts/bike/crash.gd"
## ZUSAMMENSTOESSE UND UMKIPPEN beim Vierrad (Rocks). Der Insasse bleibt drin, ihm passiert nichts.
##   beulen 0..1       waechst mit jedem Aufprall (Tempoaenderung in m/s), stellen = wo (lokal) und wie stark, fuer Dellen am Modell. reparieren() macht alles heil
##   umgekippt         st.crashed = true, wenn er auf der Seite oder dem Dach liegt. R stellt ihn auf (recover, wie beim Moped), sonst nach LIEGEN_MAX von selbst.
##                     Rollt er von allein wieder auf die Raeder, geht es einfach weiter
##   HART              ab dieser Tempoaenderung zaehlt ein Aufprall fuer Auftraege und Missionen wie ein Sturz (Signal Events.crash)
const AB := 1.6                              ## m/s: darunter kein Kratzer
const HART := 5.5
const VOLL := 13.0                           ## m/s ueber AB: Totalschaden auf einen Schlag
const LIEGEN_MAX := 15.0
const FENSTER := 0.12                        ## s, so lange zaehlt ein Aufprall zusammen
var beulen := 0.0
var stellen: Array = []                      ## [[Ort lokal, Staerke 0..1], ...] hoechstens 8, neueste zuletzt
var letzter := 0.0                           ## m/s, letzter Aufprall
var _s_dv := Vector3.ZERO; var _s_t := -1.0; var _s_ort := Vector3.ZERO; var _s_auto := false; var _s_pause := 0.0
var _zw_t := 0.0; var _zw_d := 0.0; var _zw_gap := 0.0; var _gesagt := false; var _auf := 0.0

func _init() -> void: rider_shape = 99

func reparieren(b: Node = null) -> void: beulen = 0.0; stellen.clear(); _merken(b)
## In der Werkstatt steht der Schaden unter "Lack und Kleinteile" (verschleiss.gd, Platz rahmen). Dort repariert, ist hier auch alles glatt. vierrad.gd ruft das bei jeder Aenderung
func abgleich(b: Node) -> void:
	var v: Node = b.verschleiss; if v == null or not is_instance_valid(v) or beulen <= 0.0 or not b.strom or not b.strom.eigen: return
	var e: Dictionary = b.strom.eintrag(b.strom.id); var s: Variant = (e.get("pannen", {}) as Dictionary).get("spur") if e.get("pannen", {}) is Dictionary else null; if not s is Dictionary: return
	if not e.get("beulen_werk", false): _werk(e)                        # Beulen von vorher, die Werkstatt weiss noch nichts davon
	elif float(s.get("kratzer", 0.0)) < .001: reparieren(b)
func _werk(e: Dictionary) -> void:
	var p: Variant = e.get("pannen"); if not p is Dictionary or not p.get("spur") is Dictionary or not e.get("zustand") is Dictionary: e.erase("beulen_werk"); return
	p.spur.kratzer = beulen; e.zustand.rahmen = snappedf(1.0 - .65 * beulen, .001); if beulen > 0.0: e.beulen_werk = true
	else: e.erase("beulen_werk")
func _merken(b: Node) -> void:
	if b == null: return
	b.st.beulen = beulen
	if b.strom and b.strom.eigen: var e: Dictionary = b.strom.eintrag(b.strom.id); if not e.is_empty(): e.beulen = snappedf(beulen, 0.001); e.dellen = stellen.map(func(x: Array) -> Array: var o: Vector3 = x[0]; return [snappedf(o.x, .01), snappedf(o.y, .01), snappedf(o.z, .01), snappedf(float(x[1]), .001)])
	if b.strom and b.strom.eigen: _werk(b.strom.eintrag(b.strom.id))
	_zeigen(b)
func _zeigen(b: Node) -> void: if is_instance_valid(b.visual) and b.visual.has_method("dellen"): b.visual.dellen(stellen)
func laden(b: Node) -> void:
	var e: Dictionary = b.strom.eintrag(b.strom.id) if b.strom and b.strom.eigen else b.cfg; var x: Variant = e.get("beulen", 0.0); beulen = clampf(float(x), 0.0, 1.0) if x is float or x is int else 0.0; b.st.beulen = beulen; stellen.clear()
	if beulen > 0.0 and e.get("dellen") is Array:
		for q: Variant in e.dellen: if q is Array and q.size() == 4 and q.all(func(z: Variant) -> bool: return z is float or z is int): stellen.append([Vector3(clampf(q[0], -.8, .8), clampf(q[1], 0.0, 1.6), clampf(q[2], -1.3, 1.3)), clampf(q[3], 0.0, 1.0)])
	if stellen.size() > 8: stellen = stellen.slice(-8)

func contacts(b: RigidBody3D, s: PhysicsDirectBodyState3D, hitv: Vector3, dt: float) -> void:
	_touch = maxf(0.0, _touch - dt); _scrape = 0.0; _s_pause = maxf(0.0, _s_pause - dt)
	if _s_t >= 0.0:
		_s_t += dt
		if _s_t >= FENSTER: _aufprall(b, _s_dv.length())
	var n := s.get_contact_count(); if n == 0: return
	_touch = 0.15; last_impact = hitv.length()
	for i in n:
		_scrape_pos = s.get_contact_collider_position(i); _scrape_n = s.get_contact_local_normal(i); var o := s.get_contact_collider_object(i)
		if o is CollisionObject3D and o.collision_layer & 8: _s_auto = true
	_scrape = s.linear_velocity.length()
	if b._tick < 20: return
	if _s_t < 0.0 and last_impact > 0.5: _s_t = 0.0; _s_dv = Vector3.ZERO; _s_ort = b._B.transposed() * (_scrape_pos - s.transform.origin)
	if _s_t >= 0.0: _s_dv += hitv

func _aufprall(b: RigidBody3D, dv: float) -> void:
	_s_t = -1.0; letzter = dv; var auto := _s_auto; _s_auto = false
	if dv < 0.8: return
	b.rumble(clampf(dv * 0.12, 0.1, 1.0)); shake(b, clampf(dv * 0.07, 0.0, 0.8))
	beule(b, dv, _s_ort)
	if dv > HART and _s_pause <= 0.0 and not b.st.crashed: _s_pause = 1.0; reason = "auto" if auto else "wand"; b._emit("crash", [dv, b.global_position]); _zaehle(b)
	elif DisplayServer.get_name() != "headless" and mine(b) and dv > 1.0: load("res://scripts/audio/sfx.gd").go("aufprall_leicht" if dv < 4.0 else "aufprall_mittel", b.to_global(_s_ort), clampf(dv * 2.0 - 9.0, -9.0, 1.0))
func beule(b: RigidBody3D, dv: float, ort: Vector3) -> void:
	var x := dv - AB - float(b.p.get("schutz", 0.0)); if x <= 0.0: return
	var k := minf(pow(x / VOLL, 1.6), 1.0); beulen = minf(1.0, beulen + k); stellen.append([ort, k]); if stellen.size() > 8: stellen.pop_front()
	_merken(b)
func _zaehle(b: Node) -> void:
	var s: Variant = b._game("state"); if s is Dictionary and s.has("stats") and mine(b): s.stats.crashes = int(s.stats.get("crashes", 0)) + 1

## Auf der Seite oder dem Dach. "landung" (aus _air) und alles, wonach er noch auf den Raedern steht, macht nur Beulen
func fall(b: RigidBody3D, impact: float, why: String) -> void:
	if b.st.crashed: return
	if b._B.y.y > 0.5:
		if why == "landung": beule(b, impact * 0.8, Vector3(0, 0.15, 0)); b.rumble(0.8); shake(b, 0.4)
		return
	b.st.crashed = true; reason = why; t = 0.0; _auf = 0.0; _gesagt = false; _cancel(b); _zw_t = 0.0; _zw_d = 0.0
	b.physics_material_override.friction = 0.45; b.physics_material_override.bounce = 0.05
	b._emit("crash", [clampf(impact, 2.0, 4.0), b.global_position]); shake(b, 0.5); b.rumble(1.0); _zaehle(b)

func aufgehoben(b: RigidBody3D) -> void: super.aufgehoben(b); b.st.zweirad = false

## Passt das Auto hier hin? (feste Dinge und Fahrzeuge, ohne Bordsteine)
func _platz_frei(b: RigidBody3D, pos: Vector3, yaw: float) -> bool:
	var sp: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state if b.is_inside_tree() else null
	if sp == null: return true
	var k := BoxShape3D.new(); k.size = Vector3(1.6, 1.0, 2.6); var q := PhysicsShapeQueryParameters3D.new(); q.shape = k; q.collision_mask = 2 | 8; q.exclude = [b.get_rid()]
	q.transform = Transform3D(Basis(Vector3.UP, yaw), pos + Vector3.UP * 0.95); return sp.intersect_shape(q, 1).is_empty()

func tick(b: RigidBody3D, dt: float) -> void:
	var st: RefCounted = b.st; _n += 1; _spark(b)
	var up: float = b._B.y.y
	if st.crashed:
		t += dt; _auf = _auf + dt if up > 0.85 and st.contact_f and st.contact_r else 0.0
		if _auf > 0.35: aufgehoben(b); return                                  # hat sich ganz herumgerollt und steht wieder
		if t > 0.9 and not _gesagt and mine(b): _gesagt = true; b._hinweis("umgekippt", 3, "Umgekippt", "[%s] stellt ihn wieder auf." % b._taste("reset"))
		if t > LIEGEN_MAX: recover(b)
		return
	var ground: bool = st.contact_f or st.contact_r
	if up < 0.42 and (ground or _touch > 0.0):                                 # ueber 65 Grad: nicht mehr zu retten
		_down += dt; if _down > 0.15: _down = 0.0; fall(b, clampf(b._v.length() * 0.4, 2.0, 4.0), "umgekippt")
		return
	_down = 0.0
	if _n % 30 == 0 and st.contact_f and st.contact_r and not st.zweirad and up > 0.9 and st.surface_r in ["asphalt", "concrete", "cobble"]:
		var f: Vector3 = -st.transform.basis.z; b._hist.append([st.transform.origin, atan2(-f.x, -f.z)]); if b._hist.size() > 7: b._hist.pop_front()
	if _sq == null: _sphere = SphereShape3D.new(); _sphere.radius = 1.9; _sq = PhysicsShapeQueryParameters3D.new(); _sq.shape = _sphere; _sq.collision_mask = 8; _sq.exclude = [b.get_rid()]      # Beinahe-Unfall: breiter als das Moped
	_zwei(b, st, dt); _stunts(b, st, dt)

## Auf zwei Raedern fahren gibt Punkte, wenn er danach wieder auf allen vieren steht
func _zwei(b: RigidBody3D, st: RefCounted, dt: float) -> void:
	if st.zweirad: _zw_gap = 0.0; _zw_t += dt; _zw_d += b._v.length() * dt
	elif _zw_t > 0.0:
		_zw_gap += dt
		if _zw_gap > 0.3:
			if _zw_t > 0.7 and _zw_d > 5.0: _score(b, "zweirad", 40.0 + _zw_d * 4.0 + _zw_t * 30.0, "Auf zwei Rädern %d m" % roundi(_zw_d)); _stat(b, "zweirad_m", _zw_d)
			_zw_t = 0.0; _zw_d = 0.0
