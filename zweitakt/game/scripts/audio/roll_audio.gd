extends Node3D
## Alles, was am Moped ausser dem Motor klingt: Reifen, Rutschen, Fahrtwind, Kette, Hupe, Landung, Bordstein, Metallkratzen,
## Heck auf Asphalt beim steilen Wheelie, Raste in der Kurve, Aufquietschen beim Kupplungsstart, Schieben ohne Motor.
## Wird von engine_audio.gd angelegt und mit update_state(st, dt, abstand, eigen) versorgt.
const Sfx := preload("res://scripts/audio/sfx.gd")
const SURF := {asphalt = "rollen_asphalt", concrete = "rollen_asphalt", metal = "rollen_asphalt", cobble = "rollen_pflaster", gravel = "rollen_schotter", dirt = "rollen_schotter", grass = "rollen_gras", forest = "rollen_gras"}
const SURF_DB := {asphalt = -7.0, concrete = -5.0, metal = 0.0, cobble = -1.0, gravel = -3.0, dirt = -6.0, grass = -4.0, forest = -1.0}
const Raum := preload("res://scripts/audio/raum.gd")
const HUPE := {ente = "hupe_ente", mehrklang = "hupe_mehrklang", lkw = "lkw_hupe", sirene = "hupe_sirene"}      ## Slot "hupe", sonst Serie
const HUPE_SERIE := {schwalbe = "hupe_schwalbe", star = "hupe_schwalbe", habicht = "hupe_schwalbe"}              ## Hupe im Blechkleid: tiefer
const HARD := ["asphalt", "concrete", "cobble", "metal"]
var horn := "hupe_s51"
var riemen := false                        ## Roller mit Keilriemen: keine Kette zu hoeren
var schleift := 0.0                        ## 0..1 von defekt_audio.gd: loser Auspuff schleift in der Rechtskurve
var _p := {}                               ## Name -> AudioStreamPlayer3D
var _v := {}                               ## Name -> geglaettete Lautstaerke (linear)
var _wind: AudioStreamPlayer; var _wv := 0.0
var _air := 0.0; var _vy := 0.0; var _sf := 0.0; var _sr := 0.0; var _cd := 0.0

var _kick := 0.0; var _schleif := 0.0; var _raste := 0.0

## hupe = Variante des Slots "hupe" (stock, ente, mehrklang, lkw, sirene)
func setup(bike_id: String, _cfg: Dictionary, hupe := "stock") -> void:
	var alt := horn; horn = HUPE.get(hupe, HUPE_SERIE.get(bike_id, "hupe_s51"))
	if alt != horn and _p.has(alt): _p[alt].queue_free(); _p.erase(alt); _v.erase(alt)

## weich ein- und ausblenden; startet und stoppt den Player nach Bedarf
static func _gibt(n: String) -> bool: return ["", "_1"].any(func(k: String) -> bool: return ResourceLoader.exists("res://assets/audio/fx/%s%s.wav" % [n, k]) or ResourceLoader.exists("res://assets/audio/fx/%s%s.ogg" % [n, k]))
static var _kratzt := ""; static var _setzt_auf := ""      ## Aufnahmen fuer den Scrape, solange es sie noch nicht gibt die alten
func lv(n: String, target: float, pitch: float, dt: float, up := 14.0, down := 9.0, pos := Vector3(0, .1, .3)) -> void:
	var v: float = _v.get(n, 0.0)
	if v < .002 and target < .002:
		if _p.has(n) and _p[n].playing: _p[n].stop()
		return
	v = lerpf(v, target, 1.0 - exp(-dt * (up if target > v else down))); _v[n] = v
	var p: AudioStreamPlayer3D = _p.get(n)
	if p == null: p = Sfx.loop(n, self, 0.0, false); p.position = pos; p.panning_strength = .6; _p[n] = p
	if p.stream == null: return
	if not p.playing: p.play(randf() * p.stream.get_length() * .9)
	p.volume_db = float(Sfx.def(n)[0]) + linear_to_db(maxf(v, .0005)); p.pitch_scale = clampf(pitch, .2, 3.0)

func update_state(st: RefCounted, dt: float, dist: float, own: bool) -> void:
	var spd := absf(st.speed); var vel: Vector3 = st.velocity
	if dist > (140.0 if own else 80.0):
		for n in _p: if _p[n].playing: _p[n].stop(); _v[n] = 0.0
		return
	# --- Rollen je Belag
	var on_f: bool = st.contact_f; var on_r: bool = st.contact_r; var k := (.5 if on_f else 0.0) + (.5 if on_r else 0.0); var roll := clampf(spd / 22.0, 0.0, 1.3)
	var cur: String = SURF.get(st.surface_r if on_r else st.surface_f, "rollen_asphalt"); var amp := pow(roll, .8) * k * db_to_linear(float(SURF_DB.get(st.surface_r if on_r else st.surface_f, -5.0)))
	if not own: amp *= .6
	for n in ["rollen_asphalt", "rollen_pflaster", "rollen_schotter", "rollen_gras"]:
		var pi := clampf(spd / 8.0, .3, 2.6) if n == "rollen_pflaster" else .72 + roll * .55
		lv(n, amp if n == cur and spd > .5 and not st.crashed else 0.0, pi, dt)
	# --- Rutschen: hinten durchdrehen/blockieren und quer
	var sl := clampf((absf(st.spin_r) - 1.2) / 6.0, 0.0, 1.0) * float(on_r) + clampf((absf(st.slip_side) - .9) / 4.0, 0.0, 1.0) * float(on_r)
	if on_f and st.brake_f > .92 and spd > 6.0 and st.susp_f > .07: sl += .12
	sl = clampf(sl, 0.0, 1.0); var hard: bool = st.surface_r in HARD
	lv("reifen_quietschen", pow(sl, .7) if hard else 0.0, .86 + sl * .18 + clampf(absf(st.spin_r) * .006, 0.0, .15), dt, 22.0, 12.0)
	lv("rutschen_schotter", pow(sl, .7) if not hard else 0.0, .85 + sl * .25, dt, 22.0, 10.0)
	# --- Kette, Metall auf Asphalt, Hupe
	var ch := clampf(spd / 14.0, 0.0, 1.4) * (1.0 - .55 * float(st.load))
	lv("kette", ch * (.55 if own else .3) if spd > .6 and not st.crashed and not riemen else 0.0, clampf(spd / 10.0, .25, 2.4), dt, 8.0, 8.0, Vector3(0, .32, .3))
	lv("kratzen_metall", clampf(vel.length() / 9.0, 0.0, 1.0) if st.crashed and (st.contact_f or st.contact_r or absf(vel.y) < 1.2) and vel.length() > 1.4 else 0.0, .8 + clampf(vel.length() * .02, 0.0, .4), dt, 20.0, 7.0)
	lv(horn, 1.0 if st.horn else 0.0, 1.0 + .004 * sin(Time.get_ticks_msec() * .031), dt, 90.0, 60.0, Vector3(0, .65, -.5))
	# --- Kupplung geschnalzt: der Reifen quietscht einmal kurz auf
	var kk: float = st.clutch_kick
	if kk > _kick + .08 and on_r and st.surface_r in HARD: Sfx.go("reifen_chirp", st.pos_r if own else global_position, lerpf(-15.0, 0.0, sqrt(kk)) - (0.0 if own else 6.0), lerpf(1.12, .94, kk))
	_kick = kk
	# --- Steiler Wheelie: Kotfluegel und Halter setzen auf (gleicher Wert wie bei den Funken in bike_fx.gd). Tiefe Kurve: Raste kratzt
	if _kratzt == "": _kratzt = "scrape" if _gibt("scrape") else "heck_schleift"; _setzt_auf = "scrape_an" if _gibt("scrape_an") else "heck_aufsetzen"
	var steil: float = st.scrape if on_r and not st.crashed else 0.0; var hs := steil * clampf(spd / 7.0, 0.0, 1.0)      # Scrape: bike.gd _kratzen()
	if steil > .15 and _schleif <= 0.0: Sfx.go(_setzt_auf, st.pos_r if own else global_position, -5.0 + 5.0 * clampf(spd / 10.0, 0.0, 1.0), 1.0); _schleif = .7
	_schleif = maxf(.25, _schleif - dt) if steil > .05 else maxf(0.0, _schleif - dt)
	lv(_kratzt, hs if st.surface_r in HARD else hs * .35, .84 + clampf(spd * .012, 0.0, .3), dt, 30.0, 14.0, Vector3(0, .1, 1.0))
	var ra := clampf((absf(st.lean) - .79) * 7.0, 0.0, 1.0) * clampf(spd / 9.0, 0.0, 1.0) if not st.crashed and on_r else 0.0; _raste = lerpf(_raste, ra, 1.0 - exp(-dt * 20.0))
	lv("raste_schleift", maxf(_raste, schleift) if st.surface_r in HARD else 0.0, .9 + clampf(spd * .01, 0.0, .3), dt, 30.0, 14.0, Vector3(signf(st.lean) * .3, .1, .05))
	# --- Motor aus und langsam: geschoben oder ausgerollt
	lv("schieben", clampf(spd / 1.6, 0.0, 1.0) * clampf((4.5 - spd) / 2.0, 0.0, 1.0) if not st.engine_on and not st.crashed and on_r and spd > .12 else 0.0, .55 + .45 * clampf(spd / 1.4, 0.0, 2.0), dt, 6.0, 5.0)
	# --- Fahrtwind nur fuer den eigenen Fahrer, ohne Ort
	if own:
		var w := clampf((vel.length() - 5.0) / 27.0, 0.0, 1.35); w = w * w * (.80 if Raum.helm > .5 else (.42 if dist > 1.9 else .50)); _wv = lerpf(_wv, w, 1.0 - exp(-dt * 5.0))
		if _wind == null: _wind = AudioStreamPlayer.new(); _wind.stream = Sfx.stream("fahrtwind"); _wind.bus = &"Umgebung"; add_child(_wind)
		if _wv > .004:
			Sfx.pegel(_wind, linear_to_db(_wv) - 4.5); if not _wind.playing and _wind.stream: _wind.play()
			_wind.pitch_scale = .75 + clampf(vel.length() / 40.0, 0.0, 1.0) * .55
		elif _wind.playing: _wind.stop()
	# --- Landung und harte Kanten
	_cd -= dt; var df: float = (st.susp_f - _sf) / dt; var dr: float = (st.susp_r - _sr) / dt; _sf = st.susp_f; _sr = st.susp_r
	if st.airborne: _air += dt; _vy = minf(_vy, vel.y) if _air > .02 else vel.y
	elif _air > 0.0:
		if _air > .14 and not st.crashed and _cd <= 0.0:
			var hit := clampf(-_vy, 0.0, 14.0); _cd = .25
			if hit < 3.0: Sfx.go("sprung_auf", global_position, remap(hit, 0.0, 3.0, -9.0, 0.0) - (0.0 if own else 5.0))      # kleiner Hopser: Reifen und Federn, kein Schlag
			else: Sfx.go("landung", global_position, clampf(remap(hit, 1.0, 9.0, -14.0, 3.0), -16.0, 4.0) - (0.0 if own else 5.0), clampf(1.12 - hit * .02, .85, 1.12))
			if hit > 5.0: Sfx.go("gabel_schlag", global_position, remap(hit, 5.0, 11.0, -6.0, 3.0))
		_air = 0.0; _vy = 0.0
	elif _cd <= 0.0 and spd > 2.0 and maxf(df, dr) > 1.1 and not st.crashed:
		var h := maxf(df, dr); _cd = .13
		Sfx.go("bordstein", global_position, clampf(remap(h, 1.1, 4.0, -13.0, 1.0), -14.0, 2.0) - (0.0 if own else 5.0), clampf(1.1 - h * .03, .9, 1.1))
