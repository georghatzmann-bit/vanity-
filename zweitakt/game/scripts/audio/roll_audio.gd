extends Node3D
## Alles, was am Moped ausser dem Motor klingt: Reifen, Rutschen, Fahrtwind, Kette, Hupe, Landung, Bordstein, Metallkratzen,
## Heck auf Asphalt beim steilen Wheelie, Raste in der Kurve, Aufquietschen beim Kupplungsstart, Schieben ohne Motor.
## Nichts geht an und aus: Bremse haengt an Druck und Raddrehung, Reifen am Schlupf (blockiert = quietscht, dreht durch = reisst und heult),
## Rollen an Tempo, Naesse und an der Federung (rauer Boden ist zu hoeren), Kette an Tempo, Last und Kettenkasten.
## Tonhoehe wird kaum gezogen, dafuer blenden langsame und schnelle Aufnahmen ineinander. Aufnahmen: tools/synth_audio_fahren.py
## Wird von engine_audio.gd angelegt und mit update_state(st, dt, abstand, eigen) versorgt.
const Sfx := preload("res://scripts/audio/sfx.gd")
const SURF := {asphalt = "rollen_asphalt", concrete = "rollen_asphalt", metal = "rollen_asphalt", cobble = "rollen_pflaster", gravel = "rollen_schotter", dirt = "rollen_schotter", grass = "rollen_gras", forest = "rollen_gras"}
const SURF_DB := {asphalt = -7.0, concrete = -5.0, metal = 0.0, cobble = -1.0, gravel = -3.0, dirt = -6.0, grass = -4.0, forest = -1.0}
const Raum := preload("res://scripts/audio/raum.gd")
const HUPE := {ente = "hupe_ente", mehrklang = "hupe_mehrklang", lkw = "lkw_hupe", sirene = "hupe_sirene"}      ## Slot "hupe", sonst Serie
const HUPE_SERIE := {rocks = "auto_hupe", schwalbe = "hupe_schwalbe", star = "hupe_schwalbe", habicht = "hupe_schwalbe"}              ## Hupe im Blechkleid: tiefer
const HARD := ["asphalt", "concrete", "cobble", "metal"]
const HUPE_50 := ["beta", "fantic", "rieju"]                                                                              ## Enduro: helle Schnarre
const SCHEIBE_V := ["bre_scheibe", "bre_260", "bre_sr50", "bre_race", "bre_rundum"]; const SCHEIBE_H := ["bre_race", "bre_rundum"]      ## bei den Simson-Mopeds, sonst Trommel. Alle anderen haben ab Werk Scheiben
const FEIN := {rollen_asphalt = 7, rollen_tempo = 7, rollen_pflaster = 6, rollen_schotter = 6, rollen_gras = 6, rollen_nass = 7, bremse_reibt = 11, bremse_scheibe = 11, reifen_quietschen = 5, reifen_burnout = 6, rutschen_schotter = 6, kette = 7, kette_schnell = 7, kratzen_metall = 6, raste_schleift = 6, scrape = 5, heck_schleift = 5, schieben = 5}      ## Hoechstwert am eigenen Moped in dB ueber dem Grundpegel
const SIMSON := ["s51", "s50", "schwalbe", "star", "habicht", "sr50"]
var horn := "hupe_s51"
var riemen := false                        ## Roller mit Keilriemen: keine Kette zu hoeren
var schleift := 0.0                        ## 0..1 von defekt_audio.gd: loser Auspuff schleift in der Rechtskurve
var _p := {}                               ## Name -> AudioStreamPlayer3D
var _v := {}                               ## Name -> geglaettete Lautstaerke (linear)
var _wind: AudioStreamPlayer; var _wv := 0.0
var _air := 0.0; var _vy := 0.0; var _sf := 0.0; var _sr := 0.0; var _cd := 0.0

var _kick := 0.0; var _schleif := 0.0; var _raste := 0.0
var _scheibe_v := 0.0; var _scheibe_h := 0.0; var _kasten := 0.0      ## 1 = Scheibenbremse; 1 = Kette laeuft in Schlaeuchen (Simson): leise und dumpf
var _rau := 0.0; var _gummi := 0.0; var _brv := 0.0; var _brh := 0.0; var _last := 0.0; var _tempo := 0.0; var _schlag := 0.0; var _wucht := 0.0; var _grip := Vector2.ONE; var _grip_z := Vector2.ONE; var _grip_t := 0.0; var _stoss := 1.0; var _stoss_z := 1.0; var _stoss_t := 0.0; var _valt := Vector3.ZERO; var _wind2: AudioStreamPlayer

## hupe = Variante des Slots "hupe" (stock, ente, mehrklang, lkw, sirene)
func setup(bike_id: String, cfg: Dictionary, hupe := "stock") -> void:
	var alt := horn; horn = HUPE.get(hupe, HUPE_SERIE.get(bike_id, "hupe_50er" if bike_id in HUPE_50 else "hupe_s51"))
	var teile: Variant = cfg.get("parts"); var bre := str(teile.get("bremsen", "bre_stock")) if teile is Dictionary else "bre_stock"; var sim := bike_id in SIMSON
	_scheibe_v = float(not sim or bre in SCHEIBE_V); _scheibe_h = float(not sim or bre in SCHEIBE_H); _kasten = float(sim)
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
	if FEIN.has(n): p.max_db = clampf(p.volume_db + float(FEIN[n]), -24.0, 6.0)      # sonst schneidet Godot am eigenen Moped alles bei +3 dB ab: das Ohr ist so nah, dass halbe Bremse und volle Bremse gleich laut waren

func update_state(st: RefCounted, dt: float, dist: float, own: bool) -> void:
	var spd := absf(st.speed); var vel: Vector3 = st.velocity
	if dist > (140.0 if own else 80.0):
		for n in _p: if _p[n].playing: _p[n].stop(); _v[n] = 0.0
		return
	# --- Boden durch die Federung: jede Welle macht das Rollen kurz lauter
	var df: float = (st.susp_f - _sf) / dt; var dr: float = (st.susp_r - _sr) / dt; _sf = st.susp_f; _sr = st.susp_r
	_rau = lerpf(_rau, clampf(maxf(absf(df), absf(dr)) * 1.6, 0.0, 1.0), 1.0 - exp(-dt * 22.0))
	var spieler: Node = Game.player if is_instance_valid(Game.player) else null; var w: Variant = spieler.get("wet") if spieler else 0.0; var nass := float(w) if w is float else 0.0
	# --- Rollen je Belag
	var on_f: bool = st.contact_f; var on_r: bool = st.contact_r; var k := (.5 if on_f else 0.0) + (.5 if on_r else 0.0); var roll := clampf(spd / 22.0, 0.0, 1.3)
	var bel: String = st.surface_r if on_r else st.surface_f; var hart: bool = bel in HARD
	var cur: String = SURF.get(bel, "rollen_asphalt"); var amp := pow(roll, .8) * k * db_to_linear(float(SURF_DB.get(bel, -5.0)) + 4.5 * _rau - .8)
	if not own: amp *= .6
	if st.crashed or spd < .5: amp = 0.0
	var schnell := smoothstep(5.0, 17.0, spd) if cur == "rollen_asphalt" else 0.0
	for n in ["rollen_asphalt", "rollen_pflaster", "rollen_schotter", "rollen_gras"]:
		var pi := clampf(.62 + spd / 22.0, .62, 1.3) if n == "rollen_pflaster" else .88 + roll * .2
		lv(n, amp * cos(schnell * PI * .5) * (1.0 - .3 * nass * float(hart)) if n == cur else 0.0, pi, dt)
	lv("rollen_tempo", amp * sin(schnell * PI * .5) * (1.0 - .3 * nass) if cur == "rollen_asphalt" else 0.0, .92 + roll * .14, dt)
	lv("rollen_nass", amp * nass * (.55 + 1.1 * roll) if hart else 0.0, .9 + roll * .16, dt, 6.0, 5.0)
	# --- Bremse: Belag reibt auf Trommel oder Scheibe. Ein blockiertes Rad reibt nicht, eine Trommel wird bei jeder Umdrehung einmal lauter
	var brv: float = st.brake_f if on_f or st.airborne else 0.0; var brh: float = st.brake_r; var vh := maxf(0.0, spd + (minf(st.spin_r, 0.0) if st.speed >= 0.0 else 0.0)); if st.crashed: brv = 0.0; brh = 0.0
	var rv: float = _reib(brv, spd) * (1.0 + .22 * (1.0 - _scheibe_v) * sin(st.wheel_f)); var rh: float = _reib(brh, vh) * .8 * (1.0 + .28 * (1.0 - _scheibe_h) * sin(st.wheel_r + 1.0)); var bl := 1.0 if own else .55
	lv("bremse_reibt", (rv * (1.0 - _scheibe_v) + rh * (1.0 - _scheibe_h) + .22 * rv * _scheibe_v) * bl, .84 + clampf(spd * .012, 0.0, .26), dt, 16.0, 12.0, Vector3(0, .3, -.3))
	lv("bremse_scheibe", (rv * _scheibe_v + rh * _scheibe_h) * bl * (1.0 + .5 * nass), .88 + clampf(spd * .010, 0.0, .24), dt, 16.0, 12.0, Vector3(0, .3, -.5))
	if _tempo > 1.3 and spd <= 1.3 and maxf(_brv, _brh) > .3 and not st.crashed and randf() < (.55 if own else .3) + .3 * nass:      # kurz vor dem Stand piept oder knarzt der Belag
		Sfx.go("bremse_piept", st.pos_f if own else global_position, randf_range(-9.0, -1.0) - (0.0 if own else 5.0), randf_range(.9, 1.08) - .22 * (1.0 - _scheibe_v))
	_brv = lerpf(_brv, brv, 1.0 - exp(-dt * 8.0)); _brh = lerpf(_brh, brh, 1.0 - exp(-dt * 8.0)); _tempo = spd
	# --- Sturz: das Moped schlittert, huepft und dreht sich. Jeder Stoss klappert, dazwischen kratzt es mal lauter, mal leiser
	var schlitter := clampf(vel.length() / 7.0, 0.0, 1.25) if st.crashed and (on_f or on_r or absf(vel.y) < 1.2) and vel.length() > 1.4 else 0.0; var hieb := (vel - _valt).length(); _valt = vel
	if schlitter > 0.0:
		_stoss_t -= dt; _schlag -= dt; _stoss = lerpf(_stoss, _stoss_z, 1.0 - exp(-dt * 30.0))
		if _stoss_t <= 0.0: _stoss_t = randf_range(.05, .28); _stoss_z = randf_range(.06, 1.0)
		if _schlag <= 0.0 and (hieb > 1.0 or randf() < dt * vel.length() * .30):
			_schlag = randf_range(.09, .26); _stoss = 1.15; Sfx.go("moped_klappert" if randf() < .5 else "aufprall_leicht", global_position, clampf(-12.0 + 4.0 * hieb + 5.0 * schlitter, -12.0, 0.0) - (0.0 if own else 4.0), randf_range(.88, 1.16))
	else: _stoss = 1.0
	# --- Rutschen: hinten blockiert oder quer = quietscht; dreht durch = quietscht zuerst, dann reisst und heult der heisse Gummi
	var dreh := clampf((st.spin_r - 1.2) / 6.0, 0.0, 1.0) * float(on_r); var block := clampf((-st.spin_r - 1.2) / 6.0, 0.0, 1.0) * float(on_r); var quer := clampf((absf(st.slip_side) - .9) / 4.0, 0.0, 1.0) * float(on_r)
	if on_f and st.brake_f > .92 and spd > 6.0 and st.susp_f > .07: block += .12
	_grip_t -= dt; _grip = _grip.lerp(_grip_z, 1.0 - exp(-dt * 7.0))      # Gummi greift und reisst wieder los: Lautstaerke (x) und Tonhoehe (y) wandern wie in der echten Aufnahme
	if _grip_t <= 0.0: _grip_t = randf_range(.12, .55); _grip_z = Vector2(randf_range(.42, 1.12), randf_range(.92, 1.08))
	_gummi = move_toward(_gummi, 1.0 if dreh > .25 else 0.0, dt * (1.1 if dreh > .25 else .5)); if st.crashed: dreh = 0.0; block = 0.0; quer = 0.0
	var sl := clampf(dreh + block + quer, 0.0, 1.0); var hard: bool = st.surface_r in HARD; var trocken := 1.0 - .85 * nass
	lv("reifen_quietschen", (pow(clampf(block + quer, 0.0, 1.0), .7) + pow(dreh, .7) * (1.0 - .72 * _gummi)) * trocken * lerpf(1.0, _grip.x, .7) if hard else 0.0, (.88 + sl * .14 + clampf(spd * .003, 0.0, .06)) * lerpf(1.0, _grip.y, .6), dt, 22.0, 12.0)
	lv("reifen_burnout", pow(dreh, .6) * (.35 + .75 * _gummi) * trocken * _grip.x * 1.15 if hard else 0.0, (.84 + clampf(absf(st.spin_r) * .012, 0.0, .24)) * _grip.y, dt, 16.0, 8.0, Vector3(0, .1, .6))
	lv("rutschen_schotter", maxf(pow(sl, .7), schlitter * _stoss * .9) if not hard else pow(sl, .8) * .4 * nass, .88 + sl * .2, dt, 22.0, 10.0)
	# --- Kette: langsam klickt Glied fuer Glied, schnell surrt sie. Bei Simson laeuft sie in Gummischlaeuchen. Lastwechsel und Schlagloch: sie schlaegt
	var ch := clampf(spd / 14.0, 0.0, 1.2) * (1.0 - .55 * float(st.load)) * (.55 if own else .3) * (1.0 - .55 * _kasten) if spd > .6 and not st.crashed and not riemen else 0.0; var ks := smoothstep(2.5, 9.0, spd)
	lv("kette", ch * cos(ks * PI * .5) * 1.5, clampf(.75 + spd * .07, .75, 1.2), dt, 8.0, 8.0, Vector3(0, .32, .3))
	lv("kette_schnell", ch * sin(ks * PI * .5), clampf(.82 + spd * .014, .82, 1.2), dt, 8.0, 8.0, Vector3(0, .32, .3))
	_schlag -= dt; var ruck: float = absf(st.load - _last); _last = lerpf(_last, st.load, 1.0 - exp(-dt * 9.0))
	if own and _schlag <= 0.0 and not riemen and not st.crashed and on_r and spd > 1.5 and st.gear > 0 and ruck > .55 and st.clutch < .5:
		_schlag = .5; Sfx.go("kette_schlag", global_position, -17.0 + 6.0 * ruck - 6.0 * _kasten, randf_range(.9, 1.1))
	# --- Metall auf Asphalt, Hupe
	lv("kratzen_metall", schlitter * _stoss * (1.0 if hard else .3), .8 + clampf(vel.length() * .02, 0.0, .3) + .10 * _stoss, dt, 40.0, 34.0)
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
	# --- Fahrtwind nur fuer den eigenen Fahrer, ohne Ort. Ab etwa 75 km/h kommt das Zischen dazu
	if own:
		var we := clampf((vel.length() - 3.5) / 28.0, 0.0, 1.35); we = pow(we, 1.6) * (.80 if Raum.helm > .5 else (.42 if dist > 1.9 else .50)); _wv = lerpf(_wv, we, 1.0 - exp(-dt * 5.0)); var zisch := smoothstep(15.0, 32.0, vel.length()) * PI * .5
		if _wind == null: _wind = _windspur("fahrtwind"); _wind2 = _windspur("fahrtwind_schnell")
		_blasen(_wind, _wv * cos(zisch * .75), .94 + clampf(vel.length() / 40.0, 0.0, 1.0) * .12); _blasen(_wind2, _wv * sin(zisch), .94 + clampf(vel.length() / 60.0, 0.0, 1.0) * .12)
	# --- Landung und harte Kanten
	_cd -= dt
	if st.airborne: _air += dt; _vy = minf(_vy, vel.y) if _air > .02 else vel.y
	elif _air > 0.0:
		if _air > .14 and not st.crashed and _cd <= 0.0:
			var hit := clampf(-_vy, 0.0, 14.0); _cd = .25
			if hit < 3.0: Sfx.go("sprung_auf", global_position, remap(hit, 0.0, 3.0, -9.0, 0.0) - (0.0 if own else 5.0))      # kleiner Hopser: Reifen und Federn, kein Schlag
			else: Sfx.go("landung", global_position, clampf(remap(hit, 1.0, 9.0, -14.0, 3.0), -16.0, 4.0) - (0.0 if own else 5.0), clampf(1.12 - hit * .02, .85, 1.12))
			Sfx.go("moped_klappert", global_position, clampf(remap(hit, 1.0, 7.0, -11.0, 3.0), -12.0, 4.0) - (0.0 if own else 5.0))
			if hit > 5.0: Sfx.go("gabel_schlag", global_position, remap(hit, 5.0, 11.0, -6.0, 3.0))
			if own and not riemen: _schlag = .3; Sfx.go("kette_schlag", global_position, clampf(remap(hit, 1.0, 9.0, -16.0, -3.0), -16.0, -2.0) - 5.0 * _kasten, randf_range(.9, 1.1))
		_air = 0.0; _vy = 0.0
	elif spd > 2.0 and not st.crashed and maxf(df, dr) > .42 and (_cd <= 0.0 or maxf(df, dr) > _wucht * 1.5):                # Kante, Loch, Gullydeckel: ein staerkerer Stoss darf den schwaecheren davor uebertoenen
		var h := maxf(df, dr); _cd = .15; _wucht = h
		if h < 1.1:
			if own: Sfx.go("sprung_auf", global_position, clampf(remap(h, .42, 1.1, -21.0, -9.0), -21.0, -9.0), randf_range(1.05, 1.25))      # die Federung arbeitet hoerbar, aber leise
		else:
			Sfx.go("bordstein", global_position, clampf(remap(h, 1.1, 4.0, -8.0, 2.0), -8.0, 2.0) - (0.0 if own else 5.0), clampf(1.1 - h * .03, .9, 1.1) * randf_range(.95, 1.06))
			if own and h > 1.7 and _schlag <= 0.0 and not riemen: _schlag = .2; Sfx.go("kette_schlag", global_position, clampf(remap(h, 1.7, 5.0, -13.0, -4.0), -13.0, -3.0) - 5.0 * _kasten, randf_range(.9, 1.1))      # die Kette klatscht auf die Schwinge
			Sfx.go("moped_klappert", global_position, clampf(remap(h, 1.1, 4.0, -10.0, 1.0), -10.0, 2.0) - (0.0 if own else 5.0))      # Bleche, Staender, Schutzblech: das macht aus dem dumpfen Schlag ein Moped
			if own and h > 2.6: Sfx.go("gabel_schlag", global_position, clampf(remap(h, 2.6, 5.0, -10.0, 0.0), -10.0, 0.0))

static func _reib(d: float, v: float) -> float: return pow(clampf(d, 0.0, 1.0), .7) * smoothstep(.15, 2.2, v) * (.45 + .55 * clampf(v / 14.0, 0.0, 1.0))
func _windspur(n: String) -> AudioStreamPlayer: var p := AudioStreamPlayer.new(); p.stream = Sfx.stream(n); p.bus = &"Umgebung"; add_child(p); return p
func _blasen(p: AudioStreamPlayer, v: float, ton: float) -> void:
	if v > .004:
		Sfx.pegel(p, linear_to_db(v) - 4.5); if not p.playing and p.stream: p.play(randf() * p.stream.get_length() * .9)
		p.pitch_scale = ton
	elif p.playing: p.stop()
