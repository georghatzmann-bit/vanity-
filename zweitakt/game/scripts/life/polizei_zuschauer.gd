extends Node3D
## MIT FREUNDEN: Kontrolle und Festnahme bei den Mitspielern. Der Rechner des Angehaltenen spielt die Szene (polizei_szene.gd) und schickt fuenfmal je Sekunde, wo die Beamten sind, hier laufen dieselben Figuren mit.
## Wer zuschaut, hat keine Kamera, keine Sperre und zahlt nichts. Er kann danebenstehen oder weiterfahren.
##   packe(szene) -> Dictionary   {a = "b", k Wagen, s 1 = Haende hoch, f = [[wer, haltung, x, y, gier, tempo], ...]}  (cm, tausendstel, hundertstel), hoechstens zwei Eintraege
##   sauber(d) -> {} | geprueft · zeige(d, moped-Figur des Angehaltenen)
const Figur := preload("res://scripts/life/polizei_figur.gd")
const Haende := preload("res://scripts/life/polizei_haende.gd")
const Paket := preload("res://scripts/net/paket.gd")
const WEG := 2.5                                  ## s ohne Nachricht: Beamte sitzen wieder
enum {STEHT, KOPPEL, GRUSS, BLOCK, BUECKT, KNIET, REICHT}
var o: Node3D; var w: Node3D; var fig: Array = []; var _soll := [{}, {}]; var _pose := [-1, -1]; var _alter := 0.0; var _wen: Node3D = null; var _hoch := false; var _ha: RefCounted

static func packe(s: Node3D) -> Dictionary:
	var l := []
	for n in 2:
		var x: Node3D = s.fig[n]; if x.zustand != "frei" and x.zustand != "raus": continue
		var p := STEHT
		if x.g.knie > .5: p = KNIET
		elif x.g.beuge > .2: p = BUECKT
		elif x.r.modus in ["schreiben", "abriss"]: p = BLOCK
		elif x.h.hat("r"): p = GRUSS if x.g.hand_welt("r").origin.y > x.global_position.y + 1.5 else REICHT
		elif x.h.hat("l"): p = KOPPEL
		l.append([n, p, roundi(x.global_position.x * 100.0), roundi(x.global_position.z * 100.0), roundi(wrapf(x.gier, -PI, PI) * 1000.0), roundi(x._v * 100.0)])
	return {t = "pol", a = "b", k = s.w.nr, s = 1 if s.ich and s.ich.hat("l") and s.ich.hat("r") else 0, f = l}
static func sauber(d: Dictionary) -> Dictionary:
	if not d.get("f") is Array or (d.f as Array).size() > 2: return {}
	var l := []
	for e: Variant in d.f:
		if not e is Array or (e as Array).size() != 6: return {}
		for x: Variant in e: if not (x is float or x is int) or not is_finite(float(x)) or absf(float(x)) > 9e5: return {}
		l.append([clampi(int(e[0]), 0, 1), clampi(int(e[1]), 0, REICHT), int(e[2]), int(e[3]), clampi(int(e[4]), -3200, 3200), clampi(int(e[5]), 0, 600)])
	return {t = "pol", a = "b", k = int(Paket.zahl(d, "k", 0, 99, -1)), s = int(Paket.zahl(d, "s", 0, 1, 0)), f = l}

## Beamte dieses Wagens uebernehmen. false = kein Modell geladen
func starte(optik: Node3D) -> bool:
	o = optik; w = o.w; o._figuren(); if o.beamte.size() < 2 or o.beamte[0].skel == null: return false
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; process_priority = -10; o.add_child(self)
	for n in 2:
		var x: Node3D = Figur.new(); add_child(x); x.neu(o.beamte[n]); fig.append(x)
		if not bool(o.beamte[n].get("_sitzt")): x.hier()
	o.szene = self; o._z = "szene"; o._fz = "szene"; return true
func laeuft_noch() -> bool: return true
func zeige(d: Dictionary, wen: Node3D) -> void:
	_alter = 0.0; _wen = wen; var da := [false, false]
	for e: Array in d.f:
		var n: int = e[0]; var x: Node3D = fig[n]; var p := Vector3(e[2] * .01, 0, e[3] * .01); p.y = w.netz._y(p.x, p.z); da[n] = true; _soll[n] = {p = p, g = e[4] * .001, v = e[5] * .01, h = e[1]}
		if x.im_auto():
			if n == 1: o._tuer_z = 1.0; o._klapp(0.0)
			if p.distance_to(x.r.global_position) < 4.0: x.raus(p, e[4] * .001)
			else: x.setze(p, e[4] * .001)
		elif x.global_position.distance_to(p) > 5.0: x.setze(p, e[4] * .001)          # Schnitt oder lange nichts gehoert
	for n in 2: if not da[n]: _soll[n] = {}
	_haende(d.s == 1)
func _haende(an: bool) -> void:
	if an == _hoch and (_ha == null or _wen != null): return
	_hoch = an; var fu: Variant = _wen.get("fuss") if _wen != null and is_instance_valid(_wen) else null; if fu == null or fu.get("gang") == null or fu.gang.r == null: _hoch = false; return
	if _ha == null or _ha.g != fu.gang: _ha = Haende.new(fu.gang)
	if an: for s: String in ["l", "r"]: var sg := -1.0 if s == "l" else 1.0; _ha.zu(s, Haende.griff(s, Vector3(sg * .37, 1.47, -.20), Vector3(sg * .10, .98, -.05), Vector3(0, .05, -1)), .55, "offen", Vector3(sg * .8, -.75, .15))
	else: _ha.alle_weg(.5)
func _process(dt: float) -> void:
	if not is_instance_valid(w): return
	dt = minf(dt, .05); _alter += dt; if _alter > WEG: _soll = [{}, {}]
	for n in 2:
		var x: Node3D = fig[n]; var s: Dictionary = _soll[n]; var ro: String = ["lenken", "beifahrer"][n]; var k: AnimatableBody3D = [o._koll2, o._koll][n]
		if s.is_empty():
			if x.zustand == "frei":
				_halte(n, STEHT)
				if x.global_position.distance_to(o.global_transform * _platz(ro).origin) < 2.6: x.rein(ro, _platz(ro))
				else: x.sofort_rein(ro, _platz(ro))
			x.takt(dt)
		else: x.folge(s.p, s.g, s.v, dt); _halte(n, s.h)
		k.collision_layer = 8 if x.zustand == "frei" else 0; k.global_transform = Transform3D(Basis(), x.global_position)
	if fig[1].zustand == "frei" and _alter < WEG and not _soll[1].is_empty() and fig[1].global_position.distance_to(o.global_transform * _platz("beifahrer").origin) > 2.2: o._tuer_z = 0.0
	if _ha: _ha.takt(dt)
	if _soll[0].is_empty() and _soll[1].is_empty() and fig[0].im_auto() and fig[1].im_auto() and _alter > .6: raeume()
func _halte(n: int, h: int) -> void:
	if _pose[n] == h or fig[n].zustand != "frei": return
	_pose[n] = h; var x: Node3D = fig[n]; x.g.knie = 1.0 if h == KNIET else 0.0; x.g.tief = .5; x.g.beuge = .42 if h == BUECKT else 0.0; x.g.hocke = .30 if h == BUECKT else 0.0; x.r.tu("schreiben" if h == BLOCK else "stehen"); x.r._dinge()
	match h:
		KOPPEL: x.pose("koppel")
		GRUSS: x.pose("gruss", .4)
		BLOCK: x.pose("block")
		REICHT: x.h.zu("r", Haende.griff("r", Vector3(.10, 1.13, -.50), Vector3(0, .12, -1), Vector3(-.8, .5, 0)), .5, "zwicken", Vector3(.5, -.9, .3))
		_: x.pose("haengt")
func _platz(ro: String) -> Transform3D: return Transform3D(Basis(), o.auto.punkte.get("sitz_" + ro, o.SITZ[ro]))
func raeume() -> void:
	if _ha: _ha._leeren()
	if is_instance_valid(o) and o.szene == self:
		for n in 2: var ro: String = ["lenken", "beifahrer"][n]; if not fig[n].im_auto(): fig[n].sofort_rein(ro, _platz(ro))
		o.szene = null; o._z = "drin"; o._fz = "drin"; o._zt = 0.0; o._tuer_z = 0.0; o._koll.collision_layer = 0; o._koll2.collision_layer = 0
	queue_free()
