extends RefCounted
## Karosserie des Streifenwagens: Fernstufen, Raeder mit Federweg, Beifahrertuer am Scharnier, Fenster, Leuchten, blaue Hauben, Schriftanzeige.
## Wird von police_optik.gd benutzt:
##   baue(eltern) · stelle(wagen, dt, entfernung) · tuer(0..1) · fenster(0..1) · leuchten(licht, motor, bremse, blinker_l, blinker_r, rueck)
##   blaulicht(rechts, links) je 0..1 · anzeige("" | "STOP" | "FOLGEN") · punkte: Orte im Wagen (balken, grill, sitz_lenken, sitz_beifahrer)
const Kat := preload("res://scripts/life/auto_katalog.gd")
const ORT := "res://assets/models/polizei/"
const NAH := 40.0
const MITTEL := 130.0
const TUER_WEIT := 1.10                    ## Oeffnungswinkel in rad
const RAD_R := 0.335
const ECKE := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]        ## vl, vr, hl, hr (wie police_wagen.rad_y)

var punkte := {}
var da := false
var _tuer: Node3D; var _fenster: Node3D; var _fenster_y := 0.0
var _raeder: Array[MeshInstance3D] = []; var _rad_ort: Array[Vector3] = []; var _rad_h: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _teile: Array[GeometryInstance3D] = []; var _puppe: MeshInstance3D
var _hauben: Array[StandardMaterial3D] = []; var _grill: Array[StandardMaterial3D] = []
var _anzeige: StandardMaterial3D; var _text := "-"
var _bits := -1; var _blau := false; var _daten := Vector4(Kat.POLIZEI_SILBER, 7, 0, 0.12)

func baue(eltern: Node3D) -> void:
	var m := Kat.modell("streife")
	if m.is_empty(): return
	var info: Dictionary = m.info; var sitz: Array = info.get("sitz", [-.36, .47, .0]); da = true
	punkte = {sitz_lenken = Vector3(sitz[0], sitz[1], sitz[2]), sitz_beifahrer = Vector3(-float(sitz[0]), sitz[1], sitz[2])}
	_daten.y = 84.0 + float(posmod(int(eltern.w.nr), 6))                     # Kennzeichen BWL 4-... (Landespolizei) liegen auf 84..89
	if ResourceLoader.exists(ORT + "streife.glb"): _nah(eltern, m)
	else: _mesh(m.k0, eltern, 0.0, NAH, true)
	_mesh(m.get("k1"), eltern, NAH, MITTEL, true); _mesh(m.get("k2"), eltern, MITTEL, 900.0, false)
	_puppe = _mesh(m.get("fahrer"), eltern, 0.0, 90.0, false)
	for i in 4:
		var e: Vector2 = ECKE[i]; var hinten := e.y > 0.0; var ort := Vector3(e.x * float(info.spur[1 if hinten else 0]), RAD_R, float(info.achsen[1 if hinten else 0]))
		var r := _mesh(m.rad, eltern, 0.0, NAH, true); r.position = ort; _raeder.append(r); _rad_ort.append(ort)
	leuchten(false, false, false, false, false, false); blaulicht(0.0, 0.0); anzeige("")

func _nah(eltern: Node3D, _m: Dictionary) -> void:
	var sz: Node = (load(ORT + "streife.glb") as PackedScene).instantiate()
	for n: String in ["koerper", "tuer", "fenster", "blau_r", "blau_l", "anzeige"]:
		var q := sz.find_child(n, true, false) as MeshInstance3D
		if q == null: continue
		var p: Node3D = eltern
		if n == "fenster": p = _tuer
		var me := q.mesh.duplicate() as ArrayMesh
		for i in me.get_surface_count():
			var alt := q.mesh.surface_get_material(i); var art := str(alt.resource_name) if alt else "auto"
			if art.begins_with("auto"): me.surface_set_material(i, Kat.material(art, false))
		var x := _mesh(me, p, 0.0, NAH, n in ["koerper", "tuer"]); x.name = n.capitalize(); x.position = q.position
		match n:
			"tuer": _tuer = x
			"fenster": _fenster = x; _fenster_y = x.position.y
			"blau_r", "blau_l":
				var h := StandardMaterial3D.new(); h.albedo_color = Color(.012, .05, .50); h.roughness = .10; h.clearcoat_enabled = true; h.clearcoat_roughness = .03; h.rim_enabled = true; h.rim = .35; h.emission_enabled = true; h.emission = Color(.03, .14, 1.0); h.emission_energy_multiplier = 0.0
				x.material_override = h; _hauben.append(h)
				if n == "blau_r": punkte.balken = x.position
			"anzeige":
				_anzeige = StandardMaterial3D.new(); _anzeige.albedo_color = Color(.012, .012, .014); _anzeige.roughness = .18; _anzeige.emission_enabled = false; _anzeige.emission_texture = load(ORT + "anzeige.png"); _anzeige.emission = Color.BLACK; _anzeige.emission_energy_multiplier = 5.0; _anzeige.uv1_scale = Vector3(1, .5, 1); _anzeige.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC; x.material_override = _anzeige
	sz.free(); punkte.grill = Vector3(.17, .585, -2.30)

func _mesh(m: Mesh, p: Node3D, von: float, bis: float, schatten: bool) -> MeshInstance3D:
	if m == null: return null
	var q := MeshInstance3D.new(); q.mesh = m; q.visibility_range_begin = von; q.visibility_range_end = bis; q.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if schatten else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; p.add_child(q); _teile.append(q); return q

## Raeder: drehen, lenken und dem Boden folgen, waehrend sich der Aufbau neigt
func stelle(w: Node3D, dt: float, d: float) -> void:
	if not da or d > NAH + 4.0: return
	var zu := w.global_transform.affine_inverse(); var roll: float = w.rad_dreh
	for i in 4:
		var o := _rad_ort[i]; var welt := w.global_transform * Vector3(o.x, 0, o.z); welt.y = float(w.rad_y[i]) + RAD_R
		var y := clampf((zu * welt).y, RAD_R - .09, RAD_R + .10); _rad_h[i] = lerpf(_rad_h[i], y, 1.0 - exp(-dt * 30.0)) if _rad_h[i] > 0.0 else y
		# Innenrad schlaegt staerker ein als das Aussenrad
		var le: float = w.lenk if i < 2 else 0.0; le *= 1.0 + .10 * signf(le) * signf(o.x) if absf(le) > .02 else 1.0
		var b := Basis(Vector3.UP, -le) * Basis(Vector3.RIGHT, -roll); _raeder[i].transform = Transform3D(b if o.x > 0.0 else b * Basis(Vector3.UP, PI), Vector3(o.x, _rad_h[i], o.z))

func tuer(x: float) -> void:
	if _tuer: _tuer.rotation.y = -TUER_WEIT * (x * x * (3.0 - 2.0 * x))
func fenster(x: float) -> void:
	if _fenster: _fenster.position = Vector3(.10 * x, _fenster_y - .46 * x, 0)
## Puppe am Steuer, solange die echten Beamten zu weit weg sind
func puppe(an: bool) -> void:
	if _puppe: _puppe.visible = an

func leuchten(licht: bool, motor: bool, bremse: bool, links: bool, rechts: bool, rueck: bool) -> void:
	var b := (Kat.LICHT if licht else 0) | (Kat.MOTOR if motor else 0) | (Kat.BREMSE if bremse else 0) | (Kat.BLINK_L if links else 0) | (Kat.BLINK_R if rechts else 0) | (Kat.RUECK if rueck else 0) | (Kat.BLAU if _blau else 0)
	if b == _bits: return
	_bits = b; _daten.z = b
	for t in _teile: if t.material_override == null: t.set_instance_shader_parameter("daten", _daten)

func sonder(an: bool) -> void: _blau = an
func blaulicht(r: float, l: float) -> void:
	if _hauben.size() == 2: _hauben[0].emission_energy_multiplier = r * 22.0; _hauben[1].emission_energy_multiplier = l * 22.0

func anzeige(t: String) -> void:
	if t == _text or _anzeige == null: return
	_text = t; _anzeige.emission_enabled = t != ""; _anzeige.emission_operator = BaseMaterial3D.EMISSION_OP_ADD; _anzeige.uv1_offset = Vector3(0, .5 if t == "FOLGEN" else 0.0, 0)
