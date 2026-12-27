extends "res://scripts/ui/schirm.gd"
## BEI NAJIB: links die Liste, rechts sieht man die Ware wirklich auf den Kisten liegen, im Licht der Tischlampe, dahinter Najib. Die Welt laeuft weiter (auch online).
## Daten: {najib = life/freund_najib.gd}. Ware und Preise: shop/markt_waren.gd · Auslage: shop/markt_auslage.gd
const Waren := preload("res://scripts/shop/markt_waren.gd")
const W := preload("res://scripts/jobs/wirtschaft.gd")
const T2 := preload("res://scripts/ui/teil2.gd")
const Boeller := preload("res://scripts/shop/boeller.gd")
var _n: Node3D; var _a: Node3D; var _l: VBoxContainer; var _satz: Label; var _tu: B.Tun; var _hin: Label
var _kam: Camera3D; var _alt: Camera3D = null; var _alt_spiel: Variant = null; var _von := Transform3D(); var _von_fov := 70.0; var _k := 0.0; var _ist := Transform3D(); var _wahl := ""

func _init() -> void: super(); haelt_an = false; vorhang = -1.0; hud_an = false
func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["ui_accept", "Kaufen"], ["ui_cancel", "Gehen"]]
func auf(d: Dictionary) -> void:
	_n = d.get("najib"); _a = _n.auslage if is_instance_valid(_n) else null
	spaltenbild("Najib", 660.0); _geld = Stil.label("", "liste"); _geld.add_theme_font_size_override("font_size", 34); sp_zeilen.add_child(_geld); Events.money_changed.connect(_geld_neu); _geld_neu(int(Game.state.get("money", 0)), 0); sp_zeilen.add_child(B.luft(20))
	_l = B.spalte(2); _l.custom_minimum_size.x = 540; _l.size_flags_horizontal = SIZE_SHRINK_BEGIN; sp_zeilen.add_child(_l)
	_hin = Stil.label("", "satz_leise", null, true); _hin.custom_minimum_size.x = 420; _hin.size_flags_horizontal = SIZE_SHRINK_BEGIN; sp_unten.add_child(_hin)
	_kamera(); _neu()
func _geld_neu(w: int, _d: int) -> void: if is_instance_valid(_geld): _geld.text = "Du hast %s" % Stil.geld(w)
func fokus_start() -> Control: return erster(_l)

func _neu(auf_nr := -1) -> void:
	B.leeren(_l); var alt := ""; var i := 0
	for w: Dictionary in Waren.liste():
		if str(w.art) != alt: alt = str(w.art); _l.add_child(B.luft(14 if i > 0 else 0)); _l.add_child(Stil.label("Böller" if alt == "boeller" else "Ohne Zulassung", "satz_leise"))
		var z := T2.Posten.new("", Waren.name_von(w), Waren.satz_von(w), W.geld(int(w.preis)), 72); z.x_links = RAND; z.spalte = spalte; z.schluessel = w.id; z.focus_entered.connect(_zeig.bind(w)); z.pressed.connect(_kaufe.bind(str(w.id)))
		var g := Waren.geht(w); if g != "": z.gesperrt = true; z.unter = g; z.accessibility_description = g
		if str(w.art) == "teil" and g == "": z.marke = "Laden " + W.geld(int(w.neu))
		_l.add_child(z); i += 1
	if auf_nr >= 0: var alle := _l.get_children().filter(func(c: Node) -> bool: return c is BaseButton); if not alle.is_empty(): (alle[mini(auf_nr, alle.size() - 1)] as Control).grab_focus.call_deferred()
	_hinweis()
## Was in der Tasche ist und wo man es loswird
func _hinweis() -> void:
	var b: Node3D = Boeller.hole(); var t := PackedStringArray(); for s: int in [1, 2, 3]: if b.anzahl(s) > 0: t.append("%d %s" % [b.anzahl(s), Boeller.NAMEN[s] if b.anzahl(s) == 1 else Boeller.VIELE[s]])
	_hin.text = "" if t.is_empty() else "In deiner Tasche: %s." % ", ".join(t)
func _zeig(w: Dictionary) -> void: _wahl = str(w.id); if is_instance_valid(_a): _a.zeige(w)
func _kaufe(id: String) -> void:
	var w := Waren.ware(id); var nr := _l.get_children().filter(func(c: Node) -> bool: return c is BaseButton).find(get_viewport().gui_get_focus_owner()); var kopie := w.duplicate()
	if not Waren.kaufen(id):
		Stil.ton("ui_fehler"); if is_instance_valid(_n) and Waren.grund.begins_with("Dir fehlen"): _n.pleite()
		_neu(nr); return
	Stil.ton("kasse"); if is_instance_valid(_n): _n.verkauft(kopie)
	if str(kopie.art) == "teil": Events.toast.emit(Waren.name_von(kopie), "Liegt in deiner Werkstatt.", "ok")
	_neu(nr)

# ------------------------------------------------------------------ Kamera
static var _neueste: Object = null                       ## die zuletzt geoeffnete Seite: nur sie fuehrt Kamera und Auslage, eine alte blendet nur noch aus
func _kamera() -> void:
	_neueste = self
	if not is_instance_valid(_a): return
	_alt = get_viewport().get_camera_3d(); _alt_spiel = Game.camera
	if _alt and _alt.has_meta("vor"): var v: Array = _alt.get_meta("vor"); _alt = v[0] if is_instance_valid(v[0]) else null; _alt_spiel = v[1]      # die alte Seite blendet noch aus: deren Kamera ist gleich weg, also die vom Spiel nehmen
	_kam = Camera3D.new(); _kam.set_meta("vor", [_alt, _alt_spiel]); _kam.top_level = true; _kam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _kam.near = .04; _kam.far = _alt.far if _alt else 4000.0; _kam.environment = _alt.environment if _alt else null
	var at := CameraAttributesPractical.new(); at.dof_blur_far_enabled = str(Game.settings.get("preset", "hoch")) != "niedrig"; at.dof_blur_far_distance = 2.4; at.dof_blur_far_transition = 2.5; at.dof_blur_amount = .06; _kam.attributes = at; _a.add_child(_kam)
	_von = _alt.global_transform if _alt else _a.kamera(); _von_fov = _alt.fov if _alt else 60.0; _kam.global_transform = _von; _kam.fov = _von_fov; _ist = _a.kamera(); _kam.make_current(); Game.camera = _kam
func _process(dt: float) -> void:
	if not is_instance_valid(_kam) or not is_instance_valid(_a) or _neueste != self: return
	if ui and ui.oberster() == self and (not is_instance_valid(_n) or not _n.geladen): ui.schliesse_alle(); return
	if not _kam.current: _kam.make_current()
	Game.camera = _kam; _k = minf(_k + dt / .55, 1.0); var u := _k * _k * (3.0 - 2.0 * _k); var e := 1.0 - exp(-dt * 7.0); var z: Transform3D = _a.kamera(); _ist = Transform3D(Basis(_ist.basis.get_rotation_quaternion().slerp(z.basis.get_rotation_quaternion(), e)), _ist.origin.lerp(z.origin, e))
	_kam.global_transform = Transform3D(Basis(_von.basis.orthonormalized().get_rotation_quaternion().slerp(_ist.basis.get_rotation_quaternion(), u)), _von.origin.lerp(_ist.origin, u)); _kam.fov = lerpf(_von_fov, _a.FOV, u)
	var br := size.x if size.x > 0.0 else 1920.0; _kam.h_offset = -u * tan(deg_to_rad(_a.FOV) * .5) * _kam.global_position.distance_to(_a.global_position + Vector3.UP * _a.hoch) * (660.0 / br) * (br / maxf(size.y, 1.0)) * .92          # die Ware liegt in der Mitte des freien Teils
func zu() -> void:
	if _neueste != self:
		if is_instance_valid(_kam): _kam.queue_free()
		return
	_neueste = null
	if is_instance_valid(_a): _a.ruhe()
	if is_instance_valid(_n): _n._offen = false
	if is_instance_valid(_kam):
		if _kam.current and is_instance_valid(_alt): _alt.make_current()
		Game.camera = _alt_spiel if is_instance_valid(_alt_spiel) else _alt if is_instance_valid(_alt) else null; _kam.queue_free()
