extends RefCounted
## WER GEGEN DICH FÄHRT, wenn keiner da ist: acht feste Leute mit festen Mopeds. Keiner passt sich an dich an: Wer sie schlagen will, muss schrauben.
##   alle() · hole(id)   {id, name, farbe, reaktion, sieg, satz, bike, teile}     cfg(id)   fertiges Moped (Teile samt allem, was sie brauchen)
##   fahrplan(cfg, m, ort := "") -> Meter alle 0,1 s (mit ort zählt auch die Steigung der Strecke) · zeit(plan, m) -> Sekunden     so schnell kommt dieses Moped die Strecke hinunter
const Dyno := preload("res://scripts/bike/dyno.gd")
const HAFT := .86                            ## so viel Zug bringt das Hinterrad auf die Straße (wie life/mert_rennen.gd, am echten Fahren gemessen)
const LEUTE := [
	{id = "timo", name = "Trecker-Timo", farbe = "#d98a3a", reaktion = .45, sieg = 20, bike = "schwalbe", teile = {}, satz = "Alles original. Geht aber."},
	{id = "benno", name = "Bremsen-Benno", farbe = "#58b8ff", reaktion = .42, sieg = 30, bike = "s51", teile = {zyl = "zyl_50s", ver = "ver_19", aus = "aus_sport"}, satz = "Bremsen kann ich. Gas geben auch."},
	{id = "vroni", name = "Vollgas-Vroni", farbe = "#ff4d3a", reaktion = .38, sieg = 40, bike = "s51", teile = {zyl = "zyl_60", ver = "ver_19", aus = "aus_sport", rit = "rit_16"}, satz = "Mein Rücklicht kennst du ja schon."},
	{id = "guenni", name = "Getunter Günni", farbe = "#ffb02e", reaktion = .35, sieg = 60, bike = "sr50", teile = {zyl = "zyl_85", ver = "ver_28", rit = "rit_r21"}, satz = "Da ist nur ein bisschen was gemacht."},
	{id = "olli", name = "Öl-Olli", farbe = "#c9a24a", reaktion = .31, sieg = 80, bike = "jet", teile = {zyl = "jt_zyl_80", ver = "jt_ver_28", mem = "jt_mem_big", aus = "jt_aus_street", var_ = "jt_var_gross", dro = "jt_dro_offen"}, satz = "Nicht hinter mir herfahren. Es tropft."},
	{id = "kira", name = "Kurven-Kira", farbe = "#ff7ad1", reaktion = .27, sieg = 100, bike = "r125", teile = {zyl = "yr_zyl_195", aus = "yr_aus_race"}, satz = "Geradeaus ist ja einfach."},
	{id = "vito", name = "Vollgas-Vito", farbe = "#ff5a4d", reaktion = .24, sieg = 130, bike = "eride", teile = {}, satz = "Hörst du nichts? Eben."},
	{id = "unbekannt", name = "Die Unbekannte", farbe = "#1c1d20", reaktion = .20, sieg = 160, bike = "ninja", teile = {zyl = "ni_zyl_450", luf = "ni_luf_race", ver = "ni_ver_46", rit = "ni_rit_14"}, satz = "…"}]
static var _cfg := {}; static var _plan := {}
static func _spiel() -> Node: return (Engine.get_main_loop() as SceneTree).root.get_node("Game")
static func alle() -> Array: return LEUTE
static func hole(id: String) -> Dictionary:
	for d: Dictionary in LEUTE: if d.id == id: return d
	return LEUTE[0]
static func cfg(id: String) -> Dictionary:
	if not _cfg.has(id): var d := hole(id); _cfg[id] = baue(str(d.bike), d.teile, str(d.farbe))
	return (_cfg[id] as Dictionary).duplicate(true)
static func baue(bike: String, teile: Dictionary, farbe := "") -> Dictionary:
	var c: Dictionary = _spiel().stock_config(bike).duplicate(true); var l := {}; for p: Dictionary in _spiel().catalog.get("parts", []): l[p.id] = p
	var offen: Array = teile.values(); var rein := func(id: String) -> void: if l.has(id): c.parts[str(l[id].slot)] = id
	while not offen.is_empty():                                            # was ein Teil braucht, kommt mit: sonst wäre es kein Moped, das man nachbauen kann
		var id: String = offen.pop_front(); if not l.has(id): continue
		rein.call(id); for n: String in l[id].get("needs", []): if str(c.parts.get(str(l[n].slot), "")) != n: offen.append(n)
	if farbe != "": c.colors = (c.get("colors", {}) as Dictionary).duplicate(); c.colors.lack = farbe
	return c

static func fahrplan(c: Dictionary, laenge: float, ort := "") -> PackedFloat32Array:
	var d: Dictionary = Dyno.Motor.params(c); var m := float(d.masse) + 75.0; var a := PackedFloat32Array(); var grip := m * 9.81 * HAFT
	for k in 160:
		var w := k * .5; var f := 0.0
		if d.antrieb == "vario": f = Dyno.Vario.lage(d, w).z
		else:
			for g: Variant in d.gaenge:
				var i := float(g) * float(d.end); var n := maxf(w / float(d.rad_h) * i * 9.5492966, minf(3200.0, float(d.n_max) * .5))
				if n <= float(d.n_max): f = maxf(f, Dyno.force(d, Dyno.Motor.full(d, n), i))
		a.append((minf(f, grip) - Dyno.resist(d, w, m)) / (m * 1.06))
	var o := PackedFloat32Array([0.0]); var s := 0.0; var v := 0.0; var berg := PackedFloat32Array(); if ort != "": berg = _steigung(ort, laenge + 60.0)
	while s < laenge + 60.0 and o.size() < 1200:
		for k in 5: var i := clampf(v * 2.0, 0.0, 158.0); v = maxf(0.0, v + lerpf(a[int(i)], a[int(i) + 1], i - int(i)) * .02 * .93 - (0.0 if berg.is_empty() else berg[mini(int(s * .05), berg.size() - 1)]) * .02); s += v * .02
		o.append(s); if v < .2 and o.size() > 60: break
	return o
## Was der Berg an Zug kostet, in m/s², je 20 m
static func _steigung(ort: String, bis: float) -> PackedFloat32Array:
	var S: GDScript = load("res://scripts/rennen/strecken.gd"); var o := PackedFloat32Array(); var s := 0.0
	while s < bis: o.append(9.81 * (S.Strecke.hoehe(S.punkt(ort, s + 20.0)) - S.Strecke.hoehe(S.punkt(ort, s))) / 20.0); s += 20.0
	return o
static func plan(id: String) -> PackedFloat32Array:
	if not _plan.has(id): _plan[id] = fahrplan(cfg(id), 402.0)
	return _plan[id]
static func zeit(p: PackedFloat32Array, m: float) -> float:
	for i in range(1, p.size()): if p[i] >= m: return (i - 1 + (m - p[i - 1]) / maxf(.001, p[i] - p[i - 1])) * .1
	return p.size() * .1
static func weg(p: PackedFloat32Array, t: float) -> float: var x := maxf(0.0, t) * 10.0; var i := int(x); return p[-1] + (p[-1] - p[-2]) * (x - p.size() + 1) if i >= p.size() - 1 else lerpf(p[i], p[i + 1], x - i)
## Tempo in m/s nach t Sekunden, weich genommen (für Bild und Ausrollen)
static func tempo(p: PackedFloat32Array, t: float) -> float: return (weg(p, t + .15) - weg(p, maxf(0.0, t - .15))) / (.15 + minf(t, .15)) if t > 0.0 else 0.0
