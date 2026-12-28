extends Node3D
## DER GEGNER AUS DER LISTE auf der Strecke: echtes Moped (bike.gd ferngesteuert), Weg und Zeit kommen fertig aus gegner_liste.gd. Er wartet auf keinen und holt nichts auf.
##   setup(id) · stelle(ort, quer) · fahre(s, v, dt, gas)   s = Meter des Vorderrads ab der Startlinie
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Liste := preload("res://scripts/rennen/gegner_liste.gd")
const Zustand := preload("res://scripts/bike/bike_state.gd")
const GAENGE := [0.0, 6.0, 11.5, 17.0, 23.0, 999.0]
var n: Node3D; var st := Zustand.new(); var ort := ""; var quer := 0.0; var s := 0.0; var v := 0.0; var _a := 0.0; var _nick := 0.0; var _halb := .62; var _t := 0.0
func setup(id: String) -> void:
	var d := Liste.hole(id); var c := Liste.cfg(id); n = load("res://scripts/bike/fahrzeug.gd").neu(str(c.bike)); n.name = "Moped"; n.top_level = true; add_child(n); n.set_remote(true); n.setup(c); var p: Variant = n.get("p"); if p is Dictionary and p.has("radstand"): _halb = float(p.radstand) * .5
	var f: Variant = n.get("rider"); if is_instance_valid(f) and f.has_method("aussehen"): var u := Color(str(d.farbe)); f.aussehen({jacke = "#" + u.lerp(Color("#24262b"), .30).to_html(false), helm = "#" + u.to_html(false), helm_art = "integral", visier = "dunkel"})
	if n.get("visual") and n.visual.has_method("parken"): n.visual.parken(false)
	st.engine_on = true; st.headlight = true; st.rpm_max = 9000.0
func stelle(o: String, q: float, wo: float) -> void: ort = o; quer = q; v = 0.0; _a = 0.0; _nick = 0.0; s = wo; fahre(wo, 0.0, 0.0, 0.0); n.global_transform = st.transform; n.apply_remote(st)
func ort_() -> Vector3: return st.transform.origin
func fahre(wo: float, tempo: float, dt: float, gas: float) -> void:
	_t += dt; var a := clampf((tempo - v) / maxf(dt, .001), -9.0, 9.0) if dt > 0.0 else 0.0; _a = lerpf(_a, a, 1.0 - exp(-dt * 6.0)); s = wo; v = tempo; _nick = lerpf(_nick, clampf((_a - 3.4) * .05, 0.0, .16) * smoothstep(0.5, 3.0, v), 1.0 - exp(-dt * 7.0))
	var m := Strecken.punkt(ort, s - _halb, quer); var d := Strecken.ri(ort, s - _halb); var h0 := Strecke.hoehe(m + d * _halb); var h1 := Strecke.hoehe(m - d * _halb); var b := Basis(Vector3.UP, atan2(-d.x, -d.y)) * Basis(Vector3.RIGHT, atan2(h0 - h1, _halb * 2.0)); var y := (h0 + h1) * .5 + sin(_nick) * _halb
	if _nick > .001: b = b * Basis(Vector3.RIGHT, _nick)
	st.transform = Transform3D(b, Vector3(m.x, y + .01, m.y)); st.pitch = _nick; st.lean = 0.0; st.contact_f = _nick < .03; st.contact_r = true; st.pos_f = Vector3(m.x + d.x * _halb, h0, m.y + d.y * _halb); st.pos_r = Vector3(m.x - d.x * _halb, h1, m.y - d.y * _halb)
	st.speed = v; st.velocity = Vector3(d.x, 0, d.y) * v; st.wheel_f = fposmod(st.wheel_f - v * dt / .29, TAU); st.wheel_r = fposmod(st.wheel_r - v * dt / .29, TAU); var k := 1; while k < 5 and v > GAENGE[k]: k += 1
	st.gear = k if v > .3 else 0; st.rpm = lerpf(4600.0, 8800.0, clampf(inverse_lerp(GAENGE[k - 1] * .72, minf(GAENGE[k], 30.0), v), 0, 1)) if v > .3 and gas > .1 else (1400.0 + v * 90.0 + 4600.0 * gas * absf(sin(_t * 5.0)))
	st.throttle = gas; st.load = gas; st.brake_light = gas <= 0.0; st.susp_f = .035 if _nick < .02 else 0.0; st.susp_r = .045; n.apply_remote(st)
