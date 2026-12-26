extends Node
## TANKEN AN DER ESSO UND KANISTER. Ein Knoten am Fahrer zu Fuss (zufuss.gd verbinde), Gruppe "tanken". Was man sieht, steht in tank_bild.gd, was im Tank ist, in tank.gd.
## Ablauf nach einem Druck auf [interagieren]: zum Moped, Deckel auf, zur Saeule, Pistole nehmen, einstecken. Taste halten = tanken, loslassen = aufhoeren, bei voll klackt sie von selbst. Dann einhaengen, Deckel zu, bezahlt.
## Reicht das Geld nicht, stoppt es beim letzten Cent. Weglaufen (Lauftaste) bricht sauber ab: Pistole zurueck, Deckel zu. Cents unter einem Euro merkt sich Game.state.tank_cent.
##   LESEN  an() · angebot() {} | {text} · hinweis() {} | {taste, text} · netz() {} | {...} fuer die Mitspieler · minuten()
##   TUN    druck() Taste gedrueckt -> bool genommen · kanister_rufen() -> String ("" = kommt, sonst warum nicht) · meldung("reserve"|"leer") · abreissen() sofort Schluss (Sturz, Teleport)
const Tank := preload("res://scripts/bike/tank.gd")
const Bild := preload("res://scripts/bike/tank_bild.gd")
const Saeule := preload("res://scripts/world/zapfsaeule.gd")
const P := Bild.P
const FUELL_S := 13.5                        ## s fuer einen ganzen Tank
const VOLL := .985                           ## ab hier gibt es nichts zu tanken
const PAUSE := 2.4                           ## s nach dem Loslassen, dann haengt er sie ein
const KANISTER_L := 2.0; const KANISTER_PLUS := 4.0; const KANISTER_S := Vector2(60, 90)
const KAN_ORT := Vector3(-1.12, 0, .62)      ## steht links neben dem Moped
var z: Node3D; var bild: RefCounted = null; var stelle: RefCounted = null; var liter := 0.0; var fliesst := false; var kanister := {}
var _nr := -1; var _weg: Array[Vector3] = []; var _ziel := Transform3D.IDENTITY; var _weg_t := 0.0; var _max_t := 0.0; var _pause := 0.0; var _voll := false; var _gesperrt := Vector3.INF; var _ang := {}; var _ang_t := 0.0; var _los_t := 0.0; var _will_weg := 0.0; var _schub := 0.0; var _kan: Node3D; var _ton := {}; var _schild: Control; var _geld_aus := false; var _pump_nr := -1; var _druck_t := 0.0; var _war_f := false; var _ziel_alt := false

func _init() -> void: name = "tanken"; add_to_group("tanken")
func _ready() -> void: Events.money_changed.connect(_schuld); Events.mission_started.connect(_auftrag)
## Angenommen, aber der Tank reicht nicht: gleich sagen (das Handy sagt es schon vorher)
func _auftrag(q: Dictionary) -> void:
	var zi: Variant = q.get("ziel"); var km: float = Vector2(z.global_position.x, z.global_position.z).distance_to(zi) * .0014 if zi is Vector2 and zi != Vector2.INF else 0.0; var w := Tank.warnung(maxf(float(q.get("zeit", 0.0)) if q.get("zeit") != null else 0.0, 0.0), km); if w != "": Events.toast.emit("Wenig Benzin", w, "warn")
func _exit_tree() -> void: if an(): abreissen()
func _b() -> RigidBody3D: return z.b if is_instance_valid(z) and is_instance_valid(z.b) else null
func _t() -> RefCounted: var b := _b(); return b.tank if b and b.tank and b.tank.eigen else null
func an() -> bool: return bild != null
func saeulen() -> Node: return get_tree().get_first_node_in_group("zapfsaeulen") if is_inside_tree() else null
static func platz_kanister(m: Node3D) -> Transform3D: var g := Basis(Vector3.UP, m.global_rotation.y); return Transform3D(g * Basis(Vector3.UP, 1.25), m.global_position + g * KAN_ORT)

# ================================================================ Was gerade geht
## Zu Fuss neben dem Moped (oder noch im Sattel): kann hier getankt werden?
func angebot() -> Dictionary: return _ang
func _angebot() -> Dictionary:
	var b := _b(); var t := _t(); if t == null or an() or Tank.aus() or t.inhalt > VOLL or b.st.crashed or absf(b.st.speed) > .5 or z.moped_liegt or not b.drive.is_empty(): return {}
	if kanister.get("da", false) and is_instance_valid(_kan) and _kan.global_position.distance_to(b.global_position) < 4.0: return {art = "kanister", text = "Kanister einfüllen"}
	var s := saeulen(); if s == null or _gesperrt.distance_to(b.global_position) < 2.5: return {}
	var n: int = s.naechste(b.global_position); if n >= 0: return {art = "saeule", nr = n, text = "Tanken"}
	return {art = "besetzt", text = "Die Säule ist besetzt"} if s.naechste(b.global_position, false) >= 0 else {}
## Im Sattel an der freien Saeule (oder am Kanister): [interagieren] heisst absteigen, nicht einkaufen
func gilt() -> bool: return not _ang.is_empty() and _ang.art != "besetzt"
func hinweis() -> Dictionary:
	if an():
		if bild.phase != P.TANKT or stelle == null: return {}
		return {taste = "interagieren", text = "Tank ist voll" if _voll else "Mehr Geld hast du nicht" if _geld_aus else "Halten und tanken"} if not fliesst else {taste = "interagieren", text = "Loslassen: aufhören"}
	return {taste = "interagieren", text = _ang.text} if not _ang.is_empty() and _ang.art != "besetzt" else {}
func druck() -> bool:
	_ang = _angebot(); if _ang.is_empty() or _ang.art == "besetzt" or z.zustand != z.Z.LAUFEN: return false
	return los(_ang)
func los(a: Dictionary) -> bool:
	var b := _b(); var m: Node3D = b.visual; var id := str(b.cfg.get("bike", "")); if not Tank._m(id).has("stutzen"): return false
	bild = Bild.new(); liter = 0.0; _voll = false; _geld_aus = false; _pause = 0.0; _los_t = 0.0; _will_weg = 0.0; _schub = 0.0; stelle = null; _nr = -1; var d := {}; var s := -1.0
	if a.art == "saeule":
		stelle = saeulen().stelle(int(a.nr)); _nr = stelle.nr; stelle.frei = false; stelle.seil.ruht = false; var l: Vector3 = b.global_transform.affine_inverse() * (stelle.x.origin as Vector3); s = -1.0 if l.x < 0.0 else 1.0
		var luft: float = absf(l.x) - .31; if luft < .85: s = -s          # zu eng dazwischen: von der anderen Seite
		d = ding_saeule(stelle, s); stelle.seil.hat_moped = true
	else: d = ding_kanister(_kan, b)
	bild.start(z.gang, m, id, s, d, self); if not "tanken" in z.halt: z.halt.append("tanken")
	z._f_nehmen(); _gehe(P.HIN, bild.platz()); z._gelernt(); return true
static func ding_saeule(st: RefCounted, seite: float) -> Dictionary:
	var dir := Vector3(0, -sin(Saeule.KNICK), -cos(Saeule.KNICK)); return {art = "pistole", knoten = st.pistole, halter = st.halter, weg = st.x.basis.z * .09 + Vector3.UP * .03, knick = Saeule.KNICK, neigung = .40, punkt = Saeule.SPITZE - dir * Saeule.TIEF, roll = 1.30, trage = [Vector3(.16, 1.04, -.36), Vector3(.93, -.20, .28)], anzeige = st.x * Vector3(0, 1.3, .3)}
static func ding_kanister(k: Node3D, _m: Node3D) -> Dictionary:
	var w := .30; var dir := Vector3(0, sin(w), -cos(w)); return {art = "kanister", knoten = k, halter = k.global_transform, weg = Vector3.UP * .06, knick = -w, neigung = .72, punkt = Vector3(0, -.005, -.285) - dir * .04, griff = Vector3(0, -.004, 0), roll = 1.45, trage = [Vector3(.27, .86, -.06), Vector3(.10, .0, 1.0)], beuge = .70, quer = -20.0, halt = .8, hocke = .80, zeit = 1.9, hoch = .4}

# ================================================================ Ablauf
func _physics_process(dt: float) -> void:
	if z == null or not is_instance_valid(z) or _b() == null: return
	_ang_t -= dt; if _ang_t <= 0.0: _ang_t = .12; _ang = _angebot(); if _gesperrt != Vector3.INF and _gesperrt.distance_to(_b().global_position) > 2.5: _gesperrt = Vector3.INF
	_kanister_takt(dt); _hahn_ziel(); if not an(): return
	if z.zustand != z.Z.LAUFEN or _t() == null or not is_instance_valid(bild.moped) or not is_instance_valid(bild.ding.knoten): abreissen(); return
	var frei: bool = z.b.input_enabled and not Game.in_menu and not get_tree().paused; var f: bool = frei and Input.is_action_pressed(&"interagieren") and not z._f_haelt or fern_f
	_abbruch(dt, frei); z.fern = {weg = Vector2.ZERO}
	match int(bild.phase):
		P.HIN: if _lauf(dt): bild.setze(P.AUF); _klang("tank_deckel", .45)
		P.AUF: if bild.fertig(): _zum_griff(P.SAEULE)
		P.SAEULE: if _lauf(dt): bild.setze(P.NIMMT); _klang("tank_greif", .5)
		P.NIMMT: if bild.fertig(): _gehe(P.MOPED, bild.platz())
		P.MOPED: if _lauf(dt): bild.setze(P.STECKT); _klang("tank_steckt", 1.0)
		P.STECKT: if bild.fertig(): bild.setze(P.TANKT); _pause = 0.0; _los_t = 0.0
		P.TANKT: _tankt(dt, f)
		P.RAUS: if bild.fertig(): _zum_griff(P.ZURUECK)
		P.ZURUECK: if _lauf(dt): bild.setze(P.HAENGT); _klang("tank_haengt", .55)
		P.HAENGT: if bild.fertig(): _zahle(); _loslassen(); _gehe(P.WIEDER, bild.platz())
		P.WIEDER: if _lauf(dt): bild.setze(P.ZU); _klang("tank_deckel", .75)
		P.ZU: if bild.fertig(): _gesperrt = z.b.global_position; _schluss()
var fern_f := false                          ## Pruefstaende halten die Taste
func _zum_griff(p: int) -> void: _gehe(p, stelle.stand(bild.hand_p() == "r") if stelle else _kan_stand())
func _kan_stand() -> Transform3D:
	var k: Transform3D = bild.ding.halter; var m: Vector3 = z.b.global_position; var w: Vector3 = k.origin - bild.platz().origin; w.y = 0.0; w = w.normalized() if w.length() > .05 else Vector3.FORWARD; var g := atan2(-w.x, -w.z); var bs := Basis(Vector3.UP, g); var p: Vector3 = k.origin - w * .34 - bs.x * .20; p.y = m.y; return Transform3D(bs, p)
func _abbruch(dt: float, frei: bool) -> void:
	var w := false; if frei and _weg_t + bild.t > .4: for a: StringName in [&"gas", &"bremse", &"links", &"rechts"]: w = w or Input.is_action_pressed(a)
	_will_weg = _will_weg + dt if w else 0.0; if _will_weg < .35: return
	_will_weg = -INF; var t: float = bild.t
	match int(bild.phase):
		P.HIN: _schluss()
		P.AUF: bild.setze(P.ZU); bild.t = maxf(bild.dauer(P.ZU) - t, 0.0)
		P.SAEULE: _loslassen(); _gehe(P.WIEDER, bild.platz())
		P.NIMMT: bild.setze(P.HAENGT); bild.t = maxf(bild.dauer(P.HAENGT) - t, 0.0)
		P.MOPED: _zum_griff(P.ZURUECK)
		P.STECKT: bild.setze(P.RAUS); bild.t = maxf(bild.dauer(P.RAUS) - t, 0.0)
		P.TANKT: _aus(); bild.setze(P.RAUS); _klang("tank_steckt", .1)
		_: _will_weg = 0.0
func _schluss() -> void:
	_aus(); _loslassen(); bild.ende(); bild = null; z.halt.erase("tanken"); z.fern = {}; _ziel_alt = false
	if kanister.get("leer", false): kanister = {}; _kan = null
	Game.save()
func _loslassen() -> void:
	if stelle: stelle.pistole.global_transform = stelle.halter; stelle.seil.koerper = []; stelle.seil.hat_moped = false; stelle.frei = true; stelle.seil.ruht = false; stelle = null
## Sofort Schluss: alles haengt wieder, bezahlt wird, was geflossen ist
func abreissen() -> void:
	if not an(): return
	_zahle(); if is_instance_valid(z): _schluss()

func _gehe(p: int, ziel: Transform3D) -> void:
	bild.setze(p); _ziel = ziel; _weg_t = 0.0; _weg = []; var m: Node3D = z.b; var g := Transform3D(Basis(Vector3.UP, m.global_rotation.y), m.global_position); var inv := g.affine_inverse(); var a: Vector3 = inv * z.global_position; var c: Vector3 = inv * ziel.origin
	if a.x * c.x < 0.0:
		var q := a.z + (c.z - a.z) * absf(a.x) / maxf(absf(a.x - c.x), .01)
		if absf(q) < 1.25: var e := 1.45 if absf(a.z - 1.45) + absf(c.z - 1.45) < absf(a.z + 1.45) + absf(c.z + 1.45) else -1.45; _weg = [g * Vector3(signf(a.x) * .62, 0, e), g * Vector3(signf(c.x) * .62, 0, e)]
	_weg.append(ziel.origin); var l := 0.0; var von: Vector3 = z.global_position; for p2 in _weg: l += von.distance_to(p2); von = p2
	_max_t = 1.6 + l / .85
## Laeuft den Weg entlang, die letzten Zentimeter stellt er sich genau hin. true = steht
func _lauf(dt: float) -> bool:
	_weg_t += dt; var d := _weg[0] - z.global_position; d.y = 0.0; var letzte := _weg.size() == 1; var w := d.length()
	if not letzte: if w < .30: _weg.remove_at(0)
	if letzte and w < .34 or _weg_t > _max_t:
		var zi: Vector3 = _weg.back(); var k := minf(dt * (.85 if _weg_t < _max_t else 1.6), Vector2(zi.x - z.global_position.x, zi.z - z.global_position.z).length()); var h := Vector3(zi.x - z.global_position.x, 0, zi.z - z.global_position.z); z.global_position += h.normalized() * k if h.length() > .001 else Vector3.ZERO
		var gz := _ziel.basis.get_euler().y; var dg := wrapf(gz - z.gier, -PI, PI); z.gier = wrapf(z.gier + clampf(dg * 7.0, -4.2, 4.2) * dt, -PI, PI); z.tempo = 0.0; return absf(dg) < .05 and (h.length() < .02 or h.length() < .12 and _weg_t > _max_t * .7) or _weg_t > _max_t + 1.5          # drueckt ihn die Verkleidung ein paar Zentimeter weg, reicht der Arm trotzdem
	if w > .01: var r := Vector2(d.x, d.z).normalized() * (clampf(w * 1.5, .55, 1.0) if letzte else 1.0); z.fern = {weg = r}
	return false

func _tankt(dt: float, f: bool) -> void:
	var t := _t(); var id: String = t.id; var pr := Tank.preis(id); var kan := stelle == null; _los_t += dt; if kan: f = not kanister.get("leer", false)
	var rest: float = (1.0 - t.inhalt) * Tank.liter(id); var geld := INF if kan else maxf(float(int(Game.state.get("money", 0))) * 100.0 - float(Game.state.get("tank_cent", 0)), 0.0); if kan: rest = minf(rest, KANISTER_L - liter)
	var darf := geld / (pr * 100.0) - liter if not kan else INF; fliesst = f and not _voll and not _geld_aus and _los_t > .15; _schub = move_toward(_schub, 1.0 if fliesst else 0.0, dt * (2.6 if fliesst else 9.0)); bild.fliesst = fliesst
	if fliesst:
		_pause = 0.0; var q := (Tank.liter(id) / FUELL_S if not kan else KANISTER_L / 7.0) * _schub * (1.0 if rest > .25 or kan else .55) * dt; var h := minf(q, minf(rest, darf)); liter += h; t.fuellen(z.b, h / Tank.liter(id)); if not kan: _druck_t += dt
		if rest - h <= .0005:
			_voll = true
			if kan: kanister.leer = true
			else: t.inhalt = 1.0
		elif darf - h <= .00005: _geld_aus = true; Events.toast.emit("Mehr Geld hast du nicht", "%s Liter für %s. Das reicht für rund %d Minuten." % [_k(liter), _euro(), maxi(1, roundi(t.minuten()))], "info")
		if _voll or _geld_aus: fliesst = false; bild.fliesst = false; if not kan: _spiele("tank_klack")
	else: _pause += dt
	if stelle: stelle.zeige(cent() / 100.0, liter, Tank.sorte_name(id), pr)
	_strahl(fliesst); _schild_an()
	if _pause > (.9 if _voll or _geld_aus or kan else PAUSE if liter > .02 else 14.0): _aus(); bild.setze(P.RAUS); _klang("tank_steckt", .1)
func _aus() -> void:
	fliesst = false; if bild: bild.fliesst = false
	_strahl(false)
func cent() -> int: return floori(liter * Tank.preis(str(_b().cfg.get("bike", ""))) * 100.0 + .0001) if stelle != null or _nr >= 0 else 0
func _k(x: float) -> String: return ("%.2f" % x).replace(".", ",")
func _euro() -> String: return _k(cent() / 100.0) + " €"
func _zahle() -> void:
	if _nr < 0 or liter <= 0.0: return
	var c := cent() + int(Game.state.get("tank_cent", 0)); var e := mini(floori(c / 100.0), int(Game.state.get("money", 0))); Game.state.tank_cent = c - e * 100 if c - e * 100 < 100 else 99; var satz := "%s Liter %s für %s" % [_k(liter), Tank.sorte_name(str(_b().cfg.bike)), _euro()]; _nr = -1
	_abbuchen(e, "Getankt: " + satz)
	Events.toast.emit("Bezahlt", satz + ".", "ok"); liter = 0.0

# ================================================================ Reserve, leer, Kanister
func minuten() -> float: var t := _t(); return 999.0 if t == null or Tank.aus() else t.minuten()
func esso() -> Vector2: var o := Saeule.O + Saeule.HX * 7.9 + Saeule.HY * 17.0; return Vector2(o.x, o.z)
func meldung(_was: String) -> void:
	var h := get_tree().get_first_node_in_group("hud"); if h and h.has_method("setze_ziel") and h.ziel_ort() == Vector2.INF: h.setze_ziel(esso(), "Esso"); _ziel_alt = true
## Ziel wieder weg, sobald der Tank voll genug ist
func _hahn_ziel() -> void:
	if not _ziel_alt or minuten() < 12.0: return
	_ziel_alt = false; var h := get_tree().get_first_node_in_group("hud"); if h and h.get("ziel_name") == "Esso": h.setze_ziel(Vector2.INF)
func kanister_preis() -> int: var t := _t(); return ceili(KANISTER_L * Tank.preis(t.id) + KANISTER_PLUS) if t else 0
func kanister_geht() -> String:
	var t := _t(); if t == null: return "Dieses Moped braucht kein Benzin." if _b() == null or _b().tank == null else "Das Leihmoped ist betankt."
	if Tank.aus(): return "In dieser Runde ist Tanken aus."
	if not kanister.is_empty(): return "Der Kanister steht neben deinem Moped." if kanister.get("da", false) else "Ist schon unterwegs."
	if t.inhalt > .5: return "Dein Tank ist noch gut gefüllt."
	return ""
func kanister_rufen() -> String:
	var g := kanister_geht(); if g != "": return g
	var p: int = kanister_preis(); var bar := mini(p, int(Game.state.get("money", 0))); _abbuchen(bar, "Kanister, 2 Liter")
	if p > bar: Game.state.tank_schuld = int(Game.state.get("tank_schuld", 0)) + p - bar
	kanister = {rest = randf_range(KANISTER_S.x, KANISTER_S.y), da = false}; Events.toast.emit("Kanister kommt", "2 Liter, %d €%s. Bleib beim Moped, er ist in gut einer Minute da." % [p, "" if p == bar else ", den Rest zahlst du später"], "ok"); return ""
func _schuld(_v: int, d: int) -> void:
	var s := int(Game.state.get("tank_schuld", 0)); if d <= 0 or s <= 0: return
	_schuld_ab.call_deferred(mini(s, d))
func _schuld_ab(n: int) -> void:
	n = mini(n, mini(int(Game.state.get("tank_schuld", 0)), int(Game.state.get("money", 0)))); if n <= 0: return
	Game.state.tank_schuld = int(Game.state.tank_schuld) - n; _abbuchen(n, "Kanister, Rest bezahlt")
func _abbuchen(n: int, text: String) -> void:
	if n <= 0: return
	var ec := get_tree().get_first_node_in_group("economy") if is_inside_tree() else null
	if ec and ec.has_method("bezahle"): ec.bezahle(n, text, "tanken")
	else: Game.add_money(-n)
func _kanister_takt(dt: float) -> void:
	if kanister.is_empty(): return
	var b := _b(); if not kanister.da:
		if Game.in_menu: return
		kanister.rest = float(kanister.rest) - dt; if kanister.rest > 0.0 or absf(b.st.speed) > .3 or b.st.crashed or b.st.airborne or an(): return
		kanister.da = true; _kan = kanister_bauen(); var x := platz_kanister(b); if z.has_method("_boden"): x.origin.y = z._boden(x.origin, .7)
		x.origin.y += .305; _kan.global_transform = x; Events.toast.emit("Dein Kanister ist da", "Er steht neben dem Moped. Absteigen und einfüllen.", "ok"); _spiele("tank_haengt", x.origin); return
	if not is_instance_valid(_kan): kanister = {}
	elif not an() and _kan.global_position.distance_to(b.global_position) > 60.0: _kan.queue_free(); kanister = {}
func kanister_bauen() -> Node3D: var k := MeshInstance3D.new(); k.mesh = kanister_netz(); k.name = "kanister"; k.top_level = true; add_child(k); return k
static var _kn: ArrayMesh
## Roter 5-Liter-Kanister: Ursprung im Griff, -Z zum Ausguss
static func kanister_netz() -> ArrayMesh:
	if _kn: return _kn
	var am := ArrayMesh.new(); var st := Saeule.neu(); var ro := Color("#b3161b"); var h := .305
	Saeule.haut(st, [[Vector3(0, -h, .005), Vector2(.060, .110), 5.0], [Vector3(0, -h + .012, .005), Vector2(.070, .121), 5.0], [Vector3(0, -.105, .005), Vector2(.070, .121), 5.0], [Vector3(0, -.070, .010), Vector2(.062, .108), 4.5], [Vector3(0, -.058, .012), Vector2(.045, .085), 4.0]], ro, 28)
	Saeule.haut(st, [[Vector3(0, -.066, .092), Vector2(.013, .010), 3.0], [Vector3(0, -.020, .085), Vector2(.013, .010), 3.0], [Vector3(0, -.002, .060), Vector2(.014, .010), 3.0], [Vector3(0, 0, .0), Vector2(.014, .010), 3.0], [Vector3(0, -.004, -.050), Vector2(.014, .010), 3.0], [Vector3(0, -.024, -.070), Vector2(.013, .010), 3.0], [Vector3(0, -.066, -.076), Vector2(.013, .010), 3.0]], ro, 12); Saeule.fertig(st, am, "plast"); st = Saeule.neu(); var sw := Color("#16171a")
	Saeule.haut(st, [[Vector3(0, -.074, -.088), Vector2(.019, .019), 2.0], [Vector3(0, -.066, -.112), Vector2(.019, .019), 2.0]], sw, 16); Saeule.haut(st, [[Vector3(0, -.068, -.105), Vector2(.0130, .0130), 2.0], [Vector3(0, -.050, -.160), Vector2(.0115, .0115), 2.0], [Vector3(0, -.028, -.220), Vector2(.0100, .0100), 2.0], [Vector3(0, -.005, -.285), Vector2(.0090, .0090), 2.0]], sw, 14); Saeule.fertig(st, am, "plast"); _kn = am; return am

# ================================================================ Seil, Bild, Ton
func _process(dt: float) -> void:
	if _schild and is_instance_valid(_schild): _schild.takt(dt, an() and bild.phase in [P.TANKT, P.RAUS] and _nr >= 0)
	if stelle and an(): var m: Node3D = z.b; stelle.seil.koerper = [z.gang.ort]; stelle.seil.moped = Transform3D(Basis(Vector3.UP, m.global_rotation.y), m.global_position); stelle.seil.boden = minf(m.global_position.y, stelle.boden)
func _schild_an() -> void:
	if _nr < 0: return
	if not is_instance_valid(_schild):
		var h := get_tree().get_first_node_in_group("hud"); if h == null: return
		_schild = (load("res://scripts/ui/tank_schild.gd") as GDScript).new(); h.add_child(_schild)
	_schild.setze(_k(liter) + " l", _euro(), _t().inhalt, Tank.sorte_name(_t().id), Tank.preis(_t().id))
func _klang(n: String, nach_s: float) -> void: await get_tree().create_timer(nach_s, false).timeout; if an(): _spiele(n)
func _spiele(n: String, wo := Vector3.INF) -> void: z._ton(n, wo if wo != Vector3.INF else (bild.ding.knoten as Node3D).global_position if an() and is_instance_valid(bild.ding.knoten) else z.global_position)
func _strahl(an_: bool) -> void:
	for n: String in ["tank_pumpe", "tank_rauscht"]:
		var p: AudioStreamPlayer3D = _ton.get(n); if p == null:
			if not an_: continue
			var s := get_tree().get_first_node_in_group("sfx"); var q: Variant = s.stream(n) if s and s.has_method("stream") else null; if not q is AudioStream: continue
			p = AudioStreamPlayer3D.new(); p.stream = q; p.unit_size = 3.0; p.max_distance = 40.0; p.bus = "FX" if AudioServer.get_bus_index("FX") >= 0 else "Master"; add_child(p); _ton[n] = p
		if an_ and not p.playing: p.play()
		elif not an_ and p.playing: p.stop()
		if an_: p.global_position = stelle.x.origin + Vector3.UP * .8 if n == "tank_pumpe" and stelle else bild.stutzen()

# ================================================================ Netz
## Was die anderen wissen muessen: Phase, Zeit darin, Stelle (-1 = Kanister), Seite, fliesst, Cent
func netz() -> Dictionary: return {} if not an() else {p = int(bild.phase), q = snappedf(minf(bild.t, 20.0), .01), n = stelle.nr if stelle else (_nr if _nr >= 0 else -1), i = 1 if bild.seite > 0.0 else 0, f = 1 if fliesst else 0, e = cent()}
