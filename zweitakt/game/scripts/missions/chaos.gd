extends Node
## CHAOS-SCHALTER, freigeschaltet mit goldenen Zuendkerzen. Waehrend einer Mission und bei Rennen im Netz sind sie aus.
##   setze(name, an) -> bool · an(name) · frei(name) · bei(n) -> Name des Schalters, den die n-te Kerze freischaltet · liste() -> [{id, name, text, ab, frei, an}]
const C := {
	mond = {ab = 5, name = "Mondschwerkraft", text = "Alles wird leicht. Auch dein Vorderrad."}, riesenrad = {ab = 10, name = "Riesenrad-Wheelie", text = "Je steiler der Wheelie, desto größer das Vorderrad. Und er kippt fast nie."},
	zeitlupe = {ab = 15, name = "Zeitlupe bei Stunts", text = "Große Tricks laufen in Zeitlupe. Nur allein, nicht im Netz."}, kraft = {ab = 20, name = "Superkraft", text = "Dein Moped hat gefrühstückt. Sehr viel gefrühstückt."},
}
var m: Node; var _an := {}; var _rad: Node3D; var _rad_s := 1.0; var _rad_ruhe := Basis(); var _lupe := 0.0
func _ready() -> void: Events.stunt.connect(func(art: String, _p: int, _x: String) -> void: if wirkt("zeitlupe") and art in ["backflip", "frontflip"]: _slow())
func frei(n: String) -> bool: return C.has(n) and (m.kerzen.gefunden() >= int(C[n].ab) or bool(m.fach("chaos").get("alle", false)))
func an(n: String) -> bool: return _an.get(n, false)
func wirkt(n: String) -> bool: return an(n) and (m.current.is_empty() or m.current.get("typ", "") == "geschichte") and not m.im_rennen_netz()
func setze(n: String, on: bool) -> bool:
	if not C.has(n) or on and not frei(n): return false
	_an[n] = on; if n == "mond" and on: m.leonie.sag("mond")
	return true
func aus() -> void: _an.clear(); _groesse(1.0)
func bei(n: int) -> String:
	for k: String in C: if int(C[k].ab) == n: return C[k].name
	return ""
func liste() -> Array: return C.keys().map(func(k: String) -> Dictionary: return {id = k, name = C[k].name, text = C[k].text, ab = C[k].ab, frei = frei(k), an = an(k)})
func _slow() -> void: if _lupe <= 0.0 and Game.camera and Game.camera.has_method("zeitlupe"): _lupe = 4.0; Game.camera.zeitlupe(.35, 1.1)
func _groesse(z: float) -> void:
	if is_equal_approx(z, _rad_s) and z == 1.0: return
	_rad_s = z; var p: Variant = Game.player; if not is_instance_valid(p) or p.get("visual") == null: return
	var vis: Node = p.visual; if not vis.get("kn") is Dictionary or not vis.kn.has("wheel_f") or not vis.get("_ruhe") is Dictionary: return
	if _rad != vis.kn.wheel_f: _rad = vis.kn.wheel_f; _rad_ruhe = (vis._ruhe.wheel_f as Transform3D).basis.orthonormalized()
	var tr: Transform3D = vis._ruhe.wheel_f; tr.basis = _rad_ruhe.scaled(Vector3.ONE * z); vis._ruhe.wheel_f = tr
func takt(dt: float, p: Node3D) -> void:
	_lupe -= dt; var st: RefCounted = p.st
	if wirkt("mond"): p.add_impulse(Vector3.UP * 9.81 * .72 * dt)
	if wirkt("kraft") and st.throttle > .4 and st.contact_r and not st.crashed and st.clutch < .4 and st.speed < 55.0: p.add_impulse(-p.global_basis.z.slide(Vector3.UP).normalized() * 6.5 * st.throttle * dt)
	if wirkt("riesenrad") and not st.crashed:
		_groesse(lerpf(_rad_s, 1.0 + clampf(st.pitch, 0.0, 1.2) * 1.7 if st.wheelie else 1.0, 1.0 - exp(-dt * 5.0)))
		if st.wheelie and st.pitch > .95: p._dw += p.global_basis.x * -(float(st.pitch) - .95) * 22.0 * dt          # Halt kurz vor dem Kipppunkt
	elif _rad_s != 1.0: _groesse(move_toward(_rad_s, 1.0, dt * 2.0))
	if wirkt("zeitlupe") and st.airborne and st.air_time > .55 and absf(st.pitch) > .9: _slow()
