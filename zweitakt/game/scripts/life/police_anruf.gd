extends RefCounted
## EIN ANWOHNER RUFT AN: Nach dem 50er (shop/boeller.gd) kommt mit Verzoegerung eine Streife zum Platz und schaut nach. Ohne Blaulicht, sie wissen ja nicht, wer es war.
##   rufe(ort, eigen)      auf JEDEM Rechner rufen, auf dem es knallt. eigen = ich hab ihn gezuendet
##   laeuft() -> bool      eine Streife ist gerufen, unterwegs oder schaut sich um
##   gesucht() -> bool     ich hab gezuendet und bin noch nicht aus dem Schneider: dann schauen sie auch auf Leute zu Fuss (police.gd _moped)
## Ablauf: wartet (WARTE) -> faehrt -> schaut (steigen aus, leuchten mit der Lampe herum, SCHAUT) -> steigen ein, fahren weg.
## Erwischt wird nur, wer dann noch nah am Platz ist UND den sie wirklich sehen (Wagen oder Beamter, freier Strahl). Dann laeuft alles wie immer: anhalten, Kontrolle, Bussgeld. Wer weglaeuft, wird verfolgt.
## Im Mehrspieler lenkt der Rechner mit der Leitung (police_teilen.gd). Gesehen wird auf dem Rechner dessen, der gezuendet hat, das Aussteigen zeigt jeder selbst.
const Wagen := preload("res://scripts/life/police_wagen.gd")
const Bussgeld := preload("res://scripts/law/bussgeld.gd")
const WARTE := Vector2(15.0, 24.0)              ## s vom Knall bis der Wagen losfaehrt
const SCHAUT := 15.0
const NAH_FUSS := 48.0; const NAH_MOPED := 70.0 ## so nah am Platz ist man verdaechtig
const LAMPE := 27.0
const ANRUF := ["Ey! Ich ruf jetzt die Polizei!", "Seid ihr noch ganz dicht? Ich ruf an!", "Es reicht! Ich hol die Polizei!", "Geht's noch? Die Polizei ist gleich da!"]
const DA := ["Hier hat doch gerade einer geböllert.", "Riecht noch nach Pulver. Schau mal da drüben.", "Da liegt noch das ganze Papier.", "Eben war doch hier noch einer."]
const NIX := ["Keiner mehr da. Fahren wir.", "Weg sind sie. Komm.", "Nix. Beim nächsten Mal vielleicht."]
var pol: Node3D
var a := {}                                     ## {ort: Vector2, y, z: "wartet" | "faehrt" | "schaut" | "geht", t, w: Wagen, noch}
var mein := {}                                  ## {ort: Vector2, t}
var gesehen := 0.0                              ## 0..1: so sicher sind sie sich
var zu_fuss := false                            ## zu Fuss angehalten (police_fuss.gd reisst_aus misst dann von dort)
var _ziel: Node3D = null; var _licht: SpotLight3D = null; var _optik: Node = null; var _aus := 0.0; var _war := {}

func _init(p: Node3D) -> void: pol = p
func laeuft() -> bool: return not a.is_empty()
func gesucht() -> bool: return not mein.is_empty()
func rufe(o: Vector3, eigen: bool) -> void:
	if pol.haerte == "aus" or Game.in_menu: return
	var q := Vector2(o.x, o.z); if eigen: mein = {ort = q, t = 0.0}; gesehen = 0.0
	if eigen and pol.is_inside_tree(): pol.get_tree().create_timer(4.2, false).timeout.connect(func() -> void: Events.say.emit("Aus einem Fenster", ANRUF.pick_random(), 3.0))
	if a.is_empty(): a = {ort = q, y = o.y, z = "wartet", t = randf_range(WARTE.x, WARTE.y), w = null, noch = 0.0}
	elif str(a.z) != "wartet": a.ort = q; a.y = o.y; if str(a.z) == "schaut": a.z = "faehrt"; a.t = 0.0          # knallt es noch einmal, fahren sie dorthin

## Einmal je Bild auf jedem Rechner (police.gd _takt)
func takt(dt: float) -> void:
	if not mein.is_empty():
		mein.t = float(mein.t) + dt; var i: Node3D = Game.ich(); var weg := Vector2(i.global_position.x, i.global_position.z).distance_to(mein.ort) if is_instance_valid(i) and i.is_inside_tree() else 0.0
		if a.is_empty() and float(mein.t) > 3.0 or float(mein.t) > 240.0 or weg > 260.0 or pol.phase != pol.Ph.STREIFE: mein = {}; gesehen = 0.0
	_zeigen(dt)
	if a.is_empty(): return
	if pol.haerte == "aus" or Game.in_menu: schluss(); return
	var chef: bool = not pol.teilen.gast(); a.t = float(a.t) + (-dt if str(a.z) == "wartet" else dt)
	match str(a.z):
		"wartet": if float(a.t) <= 0.0: a.z = "faehrt"; a.t = 0.0; if chef and pol.phase == pol.Ph.STREIFE: _losschicken()
		"faehrt":
			if chef:
				if pol.phase != pol.Ph.STREIFE: schluss(); return
				if not is_instance_valid(a.w) or not a.w in pol.wagen: _losschicken(); if not is_instance_valid(a.w): schluss(); return
			var w := _hier(); if w and absf(w.v) < .4 and (not chef or w == a.w and bool(a.get("da", false))): a.z = "schaut"; a.t = 0.0; a.noch = 0.0
			elif float(a.t) > 120.0: schluss()
		"schaut":
			if float(a.t) > SCHAUT and (float(a.t) > SCHAUT + 14.0 or _optik == null or not is_instance_valid(_optik) or _optik.im_wagen()): schluss()

## Wagen holen: den, der schon im Ort ist, sonst einen von der Wache (der kommt ein paar Strassen weiter ins Bild, nie im Blick)
func _losschicken() -> void:
	a.w = null; var bd := INF
	for w: Wagen in pol.wagen: if not w.krad and w != pol.stelle.w and not w.sonder and w.mitte().distance_to(a.ort) < bd: bd = w.mitte().distance_to(a.ort); a.w = w
	if a.w == null:
		var m := _marke(Vector3(a.ort.x, a.y, a.ort.y)); if pol.dienst.antreten(m, true): a.w = pol.dienst.w
	if a.w: a.w.parken = false; a.w.halt_bei = Vector2.INF; if a.w.has_meta("park"): a.w.remove_meta("park")
## Lenkt der Anruf diesen Wagen gerade? (police.gd _fuehren, nur bei der Leitung)
func lenkt(w: Wagen) -> bool: return not a.is_empty() and is_instance_valid(a.w) and a.w == w and str(a.z) in ["faehrt", "schaut"] and pol.phase == pol.Ph.STREIFE
func fuehre(w: Wagen) -> void:
	if pol.dienst.w == w: pol.dienst.geht = false; pol.dienst.bis = maxf(pol.dienst.bis, 40.0)
	w.set_meta("auftrag", "schauen"); w.stil = Wagen.STIL.neugierig; w.folge = {}; w.parken = false
	if str(a.z) == "schaut": w.tempo_max = 0.0; return
	var d := w.mitte().distance_to(a.ort); a.da = d < 16.0 or d < 75.0 and float(a.t) > 4.0 and w.rest() < 14.0
	if a.da: w.tempo_max = 0.0; return
	w.tempo_max = 99.0 if d > 70.0 else 8.0; if w.rest() < 12.0 or w.linie == null or float(a.t) - float(a.get("neu", -9.0)) > 1.5: a.neu = a.t; pol._route(w, a.ort, Vector2.ZERO, d < 90.0)
## Vorbei: einsteigen, weiterfahren
func schluss() -> void:
	if is_instance_valid(_optik) and not _optik.im_wagen() and pol.phase == pol.Ph.STREIFE: _optik.einsteigen()
	var w: Variant = a.get("w"); a = {}; _licht_aus()
	if is_instance_valid(w) and w in pol.wagen and pol.phase == pol.Ph.STREIFE and not pol.teilen.gast(): w.tempo_max = 99.0; w.set_meta("auftrag", "neu"); if pol.dienst.w == w: pol.dienst.abfahren(Game.ich())
## Police._ende(): alles auf Anfang
func ende() -> void: a = {}; mein = {}; gesehen = 0.0; zu_fuss = false; _licht_aus()

## Der Wagen, der am Platz steht (jeder Rechner sucht ihn selbst)
func _hier() -> Wagen:
	if is_instance_valid(a.w) and a.w in pol.wagen: return a.w
	var best: Wagen = null; var bd := 75.0
	for w: Wagen in pol.wagen: if not w.krad and not w.sonder and not w.fern and w.mitte().distance_to(a.ort) < bd: bd = w.mitte().distance_to(a.ort); best = w
	return best
func _marke(o: Vector3) -> Node3D:
	if not is_instance_valid(_ziel): _ziel = Node3D.new(); _ziel.name = "AnrufZiel"; pol.add_child(_ziel)
	_ziel.global_position = o; return _ziel

# ---------------------------------------------------------------- Aussteigen und mit der Lampe herumleuchten
func _zeigen(dt: float) -> void:
	if a.is_empty() or str(a.z) != "schaut" or pol.phase != pol.Ph.STREIFE: _licht_aus(); return
	var w := _hier(); var o: Node = pol._optik(w) if w else null; if o == null or (o.beamte as Array).size() < 2 and not o.has_method("aussteigen"): return
	var t := float(a.t)
	if not is_same(o, _optik) or not _war.has("raus"):
		_optik = o; _war = {raus = true}; var re := Vector2(-w.h.y, w.h.x); var ri: Vector2 = (a.ort - w.mitte()); var l := ri.length(); var q: Vector2 = w.mitte() + (ri / l if l > .1 else re) * clampf(l - 2.0, 4.0, 9.0); if (q - w.mitte()).dot(re) < 1.6: q = w.mitte() + re * 3.2 + w.h * clampf((q - w.mitte()).dot(w.h), -1.0, 5.0)
		var m := _marke(Vector3(q.x, w.netz._y(q.x, q.y), q.y)); m.look_at_from_position(m.global_position, m.global_position + Vector3(re.x, 0, re.y)); o.aussteigen(m)
	if o.beamte.size() < 2: return
	var b: Node3D = o.beamte[1]
	if o._z == "da":
		if not _war.has("satz"): _war.satz = true; _sag(w, DA)
		if b.modus != "stehen": b.tu("stehen")
		o._zt = 1.0; var g := t * .55; var ri2: Vector2 = (a.ort - b.ort()); var wi := ri2.angle() + sin(g * 2.1) * 1.15 + sin(g * .9 + 1.0) * .5; var p: Vector2 = b.ort() + Vector2.from_angle(wi) * 11.0
		b.ziel_blick = null; b.schau_punkt = b.schau_punkt.lerp(Vector3(p.x, b.global_position.y + .2 + .5 * sin(g * 1.7), p.y), 1.0 - exp(-dt * 2.6)) if b.schau_punkt != Vector3.INF else Vector3(p.x, b.global_position.y + .3, p.y); b.h2 = b.h2.rotated(clampf(b.h2.angle_to(p - b.ort()), -.8 * dt, .8 * dt)); b._endblick = Vector2.ZERO
		_leuchte(b, dt)
	if t > SCHAUT and not _war.has("rein"): _war.rein = true; _licht_aus(); _sag(w, NIX); o.einsteigen()
func _sag(w: Wagen, l: Array) -> void:
	var i: Node3D = Game.ich(); if is_instance_valid(i) and i.is_inside_tree() and Vector2(i.global_position.x, i.global_position.z).distance_to(w.mitte()) < 42.0: Events.say.emit("Streife", l.pick_random(), 3.2)
func _leuchte(b: Node3D, _dt: float) -> void:
	if not pol._nacht: return
	if not is_instance_valid(_licht): _licht = SpotLight3D.new(); _licht.light_color = Color(.93, .96, 1.0); _licht.light_energy = 9.0; _licht.spot_range = LAMPE; _licht.spot_angle = 15.0; _licht.spot_attenuation = .9; _licht.spot_angle_attenuation = 1.6; _licht.shadow_enabled = true; pol.add_child(_licht)
	_licht.visible = true; var o: Vector3 = b.global_position + Vector3(b.h2.x, 0, b.h2.y) * .30 + Vector3.UP * 1.12; if o.distance_to(b.schau_punkt) > .5: _licht.look_at_from_position(o, b.schau_punkt)
func _licht_aus() -> void:
	if is_instance_valid(_licht): _licht.visible = false
	if a.is_empty() or str(a.get("z", "")) != "schaut": _war = {}; _optik = null if a.is_empty() else _optik

# ---------------------------------------------------------------- Sehen sie mich? (police.gd _wahrnehmen, 10-mal je Sekunde, auf dem Rechner des Zuenders)
## true = hier ist alles gesagt: erwischt, oder ich bin zu Fuss, dann zaehlt sonst nichts
func schau(b: Node3D, wer: Wagen, dt: float) -> bool:
	if mein.is_empty(): return pol.fuss
	var m: Vector2 = pol._ort(b); var weg := m.distance_to(mein.ort); var nah := NAH_FUSS if pol.fuss else NAH_MOPED; var w := wer; var d := m.distance_to(w.mitte()) if w else 999.0
	if w and w.mitte().distance_to(mein.ort) > 95.0: w = null
	if w == null and _beamter_sieht(b): w = _hier(); d = 12.0
	if w and weg < nah: gesehen = minf(1.0, gesehen + dt * lerpf(1.1, .45, clampf(d / 45.0, 0.0, 1.0)))
	else: gesehen = maxf(0.0, gesehen - dt * .30)
	pol._zeig(maxf(gesehen, .08 if w else 0.0)); if gesehen < 1.0 or w == null: return pol.fuss
	gesehen = 0.0; pol.akte = Bussgeld.sammeln(pol.akte, [{id = "boeller", text = "Böller gezündet", schwere = 3, wert = 0.0, sicht = 60.0}]); zu_fuss = pol.fuss; pol.zuf._ort0 = m
	if pol.phase == pol.Ph.STREIFE: pol._anhalten(w, "Halt, Polizei! Warst du das gerade?")
	var o: Node = pol._optik(w); if pol.phase == pol.Ph.ANHALTEN and o and not o.im_wagen() and w.mitte().distance_to(m) > 40.0: o.einsteigen()
	return true
func _beamter_sieht(b: Node3D) -> bool:
	if a.is_empty() or str(a.z) != "schaut" or not is_instance_valid(_optik) or (_optik.beamte as Array).size() < 2 or not _optik.am_moped(): return false
	var c: Node3D = _optik.beamte[1]; var au := c.global_position + Vector3.UP * 1.6; var rel := b.global_position + Vector3.UP - au; var d := rel.length(); if d > 34.0 or c.schau_punkt == Vector3.INF: return false
	var w := absf(Vector2(rel.x, rel.z).angle_to(Vector2(c.schau_punkt.x - au.x, c.schau_punkt.z - au.z))); if d > 5.0 and w > (.42 if d > 16.0 else .85): return false
	var s := PhysicsRayQueryParameters3D.create(au, au + rel, 1 | 2 | 8); s.exclude = [(b as CollisionObject3D).get_rid()] if b is CollisionObject3D else []; if is_instance_valid(_optik._koll): s.exclude += [_optik._koll.get_rid()]
	return pol.get_world_3d().direct_space_state.intersect_ray(s).is_empty()
