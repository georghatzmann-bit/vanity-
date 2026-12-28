extends "res://scripts/bike/rider.gd"
## IM AUTO SITZEN (Rocks): dieselbe Figur wie auf dem Moped, aber sitzend. Haende am Lenkrad (fassen beim Kurbeln um), Fuesse an den Pedalen, rechte Hand an die Handbremse und zur Hupe, Blick in die Kurve und beim Rueckwaertsfahren nach hinten.
## Aufrufe wie rider.gd. Ein- und Aussteigen durch die Tuer: ein_aus.gd. Im Auto ohne Helm (helm_weg), zu Fuss auch, solange er zum Auto gehoert.
##   platz = "fahrer" (links) | "beifahrer" (rechts, Haende auf den Knien): vor setup() setzen
const EinAus := preload("res://scripts/bike/ein_aus.gd")
const LEHNE := -.24                       ## so weit lehnt er zurueck (rad)
const UM := 1.15                          ## so weit geht eine Hand mit dem Lenkrad mit, dann fasst sie um (rad)
const UM_S := .24
var platz := "fahrer"
var _lr := 0.0; var _g := {l = 0.0, r = 0.0}; var _um := {l = 1.0, r = 1.0}; var _um_von := {l = 0.0, r = 0.0}; var _um_zu := {l = 0.0, r = 0.0}; var _ruh_h := 0.0; var _hb := 0.0; var _hu := 0.0; var _gas_f := 0.0; var _br_f := 0.0; var _rand := {}

func setup(k: String, vis: Node3D) -> void:
	if auf_ab == null: auf_ab = EinAus.new(self); auf_ab.seite = -1.0 if platz == "fahrer" else 1.0
	helm_weg = true; super(k, vis); _rand = {}
func helm_ab(_an: bool) -> void: super(true)
## Der Sturz vom Moped gibt es hier nicht: angeschnallt bleibt er sitzen. Zu Fuss kann ihn trotzdem etwas umwerfen
func ragdoll(an: bool, tempo := Vector3.ZERO, plan := {}) -> void:
	if an and gang == null and not _stehend and _auf >= 1.0: emote("angst"); return
	super(an, tempo, plan)
func _schieb_takt(_st: RefCounted, _dt: float) -> void: schieben_k = 0.0
func hahn(_ort: Vector3) -> void: pass

func _ziel_fahrer(st: RefCounted, dt: float) -> void:
	var fahrer := platz == "fahrer"; var sg0 := -1.0 if fahrer else 1.0; var h := _marke("sitz_" + platz).origin + Vector3(clampf(_n.z, -.2, .2) * .06, maxf(-_n.y, -.012) * .5, 0)
	var rw := smoothstep(0.0, 1.0, _rueck); var N := LEHNE - clampf(_n.x, -.25, .35) * .55 + sin(_t * 1.45) * .004; var roll := clampf(_n.z * 1.1, -.16, .16); var yaw := _schau * .10 + rw * .42
	_hb = _weich(_hb, 1.0 if fahrer and float(st.get("handbremse") if st.get("handbremse") != null else 0.0) > .25 else 0.0, dt, 13.0); _hu = _weich(_hu, 1.0 if fahrer and st.horn else 0.0, dt, 16.0)
	_oberkoerper(h, N + .10 * _hb, roll, yaw, .30)
	var ky := _schau * .75 + rw * 1.15; var kn: float = .02 - _bh * 0.0 + sin(_t * .9) * .006; if absf(st.speed) < .5: ky += sin(_t * .43) * .30 * (1.0 if sin(_t * .19) > .2 else .2)
	_kopf(ky, kn, -float(st.lean) * .25 + sin(_t * .7) * .008)
	for s: String in ["l", "r"]: _schulter(s, .02, .12 if fahrer else .02)
	if fahrer: _lenkrad(st, dt)
	else: _haende_knie()
	# Fuesse
	_gas_f = _weich(_gas_f, _gas, dt, 20.0); _br_f = _weich(_br_f, 1.0 if _br > .04 else 0.0, dt, 17.0)
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var z: Vector3; var kipp := .62; var gier := .10; var pol := Vector3(sg * .16, 1.0, -.55)
		if not fahrer: z = Vector3(h.x + sg * .10, .300, -.36 + .02 * sg); kipp = .06; gier = .14
		elif s == "l": z = _marke("ik_fuss_l").origin + Vector3(0, .02, .06); kipp = .35; pol.x = -.30
		else:
			var g := _marke("ik_fuss_r").origin + Vector3(0, .055 - .010 * _gas_f, -.004 - .018 * _gas_f); var b := g + Vector3(-.095, .030, .045 - .020 * _br); z = g.lerp(b, _br_f) + Vector3(0, .012, .035) * sin(PI * _br_f); kipp = .72 - .16 * (_gas_f * (1.0 - _br_f) + _br * _br_f); gier = lerpf(.12, -.02, _br_f)
		_bein_ik(s, z, kipp, gier, pol)
	if _emo_k > .02 and not fahrer or sg0 > 0.0: pass

## Rand des Lenkrads aus dem Modell: Halbmesser, Ruhewinkel der Haende
func _rand_lesen() -> bool:
	if not _rand.is_empty(): return true
	if not is_instance_valid(visual) or not visual.get("kn") is Dictionary or not visual.kn.has("lenkrad"): return false
	var x := {}
	for s: String in ["l", "r"]:
		var m: Node3D = visual.kn.get("ik_hand_" + s)
		if m == null: return false
		var p := (visual.kn.lenkrad as Node3D).global_transform.affine_inverse() * m.global_position; x[s] = [atan2(p.y, p.x), Vector2(p.x, p.y).length(), p.z]; _g[s] = x[s][0]
	_rand = x; return true
func _lenkrad(st: RefCounted, dt: float) -> void:
	if not _rand_lesen(): _haende_knie(); return
	var w: Variant = st.get("lenkrad"); _lr = float(w) if w != null else 0.0; var X := _marke("lenkrad"); X.basis = X.basis.orthonormalized() * Basis(Vector3.BACK, _lr); var achse := X.basis.z
	_ruh_h = _ruh_h + dt if absf(_lr) < .25 else 0.0
	for s: String in ["l", "r"]:
		var o := "r" if s == "l" else "l"; var w0: float = _rand[s][0]; var a := wrapf(float(_g[s]) - _lr - w0, -PI * 3.0, PI * 3.0)
		if _um[s] >= 1.0:
			var weit := absf(a) > UM or _ruh_h > .5 and absf(a) > .22
			if weit and (_um[o] >= 1.0 or absf(a) > UM + .5): _um[s] = 0.0; _um_von[s] = clampf(a, -UM - .6, UM + .6); _um_zu[s] = 0.0 if absf(_lr) < .25 else -signf(a) * .50
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var w0: float = _rand[s][0]; var rad: float = _rand[s][1]; var a: float; var heb := 0.0
		if _um[s] < 1.0:
			_um[s] = minf(1.0, float(_um[s]) + dt / UM_S); var e := smoothstep(0.0, 1.0, float(_um[s])); a = lerpf(_um_von[s], _um_zu[s], e); heb = sin(PI * e); _g[s] = w0 + a + _lr
		else: a = float(_g[s]) - _lr - w0
		var wi := w0 + a; var aus := X.basis * Vector3(cos(wi), sin(wi), 0); var tang := X.basis * Vector3(-sin(wi), cos(wi), 0) * -sg          # zeigt zum kleinen Finger
		var ziel := X * Vector3(cos(wi) * rad, sin(wi) * rad, _rand[s][2]) + (achse * .05 + aus * .03) * heb; var vor := (-achse * .80 - aus * .45 + X.basis.y * .10).normalized(); var qu := tang; var pol := Vector3(-.10 if s == "l" else .45, -.95, .10); var griff := "lenker" if heb < .5 else "offen"
		if s == "r" and _hu > .01: var u := X.basis.y; ziel = ziel.lerp(X.origin + achse * .055, _hu); vor = vor.slerp((u * .9 - achse * .25).normalized(), _hu); qu = qu.lerp(X.basis.x, _hu); if _hu > .4: griff = "offen"
		if s == "r" and _hb > .01: var m := _marke("handbremse"); ziel = ziel.lerp(m * Vector3(.0, .012, -.215), _hb) + Vector3(0, .05, .02) * sin(PI * _hb); vor = vor.slerp(Vector3(.35, -.75, -.45).normalized(), _hb); qu = qu.lerp(Vector3(.1, -.2, 1.0), _hb); pol = pol.lerp(Vector3(.35, .2, 1.0), _hb); griff = "lenker" if _hb > .6 or _hb < .1 else "offen"
		if s == "l" and _emo_k > .01 and _emo in ["winken", "daumen", "jubel", "schimpfen", "lachen"]:
			var e := smoothstep(0.0, 1.0, _emo_k); var sch: Vector3 = P[bi.upperarm_l]; var z2 := sch + Vector3(-.10 + .03 * sin(_t * 9.0), .10, -.36); var v2 := Vector3(.10 + .25 * sin(_t * 9.0), 1.0, -.15); var q2 := Vector3(-1.0, 0, .1); var f2 := "offen"
			if _emo == "daumen": v2 = Vector3(.3, .1, -.95); q2 = Vector3(.05, -1.0, 0); z2.y -= .10; f2 = "daumen"
			elif _emo in ["jubel", "schimpfen"]: f2 = "faust"; z2.y += .04 * sin(_t * 14.0)
			ziel = ziel.lerp(z2, e); vor = vor.slerp(v2.normalized(), e); qu = qu.lerp(q2, e); if e > .35: griff = f2
		_fing_ist[s].ziel = griff; _hand(s, ziel, vor, qu, pol)
func _haende_knie() -> void:
	for s: String in ["l", "r"]:
		var sg := -1.0 if s == "l" else 1.0; var ziel := _marke("sitz_" + platz).origin + Vector3(sg * .115, .125, -.30); _fing_ist[s].ziel = "locker"; _hand(s, ziel, Vector3(-sg * .18, -.22, -1.0), Vector3(sg * 1.0, -.22, .1), Vector3(sg * .7, -.6, .4))
