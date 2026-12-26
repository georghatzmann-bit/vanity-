extends RefCounted
## EIN MITSPIELER TANKT: dieselbe Bewegung wie beim eigenen Fahrer (bike/tank_bild.gd), dazu Pistole, Schlauch und Anzeige an seiner Saeule. Die Nachricht kommt mit "fuss" (net/mitfuss.gd, Feld k), gebaut von bike/tanken.gd netz():
##   p Phase (tank_bild.gd P), q s in der Phase, n Nummer der Zapfstelle oder -1 = Kanister, i Seite 0|1, f 1 = Benzin laeuft, e Cent.
##   sauber(Variant) -> {} | geprueft · nachricht(d, Mitfahrer) · takt(dt, gang) je Bild vor gang.bild · ende()
const Bild := preload("res://scripts/bike/tank_bild.gd")
const Tanken := preload("res://scripts/bike/tanken.gd")
const Tank := preload("res://scripts/bike/tank.gd")
const Saeule := preload("res://scripts/world/zapfsaeule.gd")
const Paket := preload("res://scripts/net/paket.gd")
const P := Bild.P
const STEHT := [P.AUF, P.STECKT, P.TANKT, P.RAUS, P.ZU, P.NIMMT, P.HAENGT]
var bild: RefCounted; var stelle: RefCounted; var _k := {}; var _m: Node3D; var _ding: Node3D; var _fest := 0.0; var _cent := 0.0
static func sauber(v: Variant) -> Dictionary:
	if not v is Dictionary: return {}
	var o := {}; for a: Array in [["p", 1, 12], ["q", 0, 20], ["n", -1, 63], ["i", 0, 1], ["f", 0, 1], ["e", 0, 9999]]:
		var w := Paket.zahl(v, a[0], a[1], a[2], NAN); if is_nan(w): return {}
		o[a[0]] = w if a[0] == "q" else float(int(w))
	return o
func nachricht(d: Dictionary, m: Node3D) -> void:
	_m = m; if d.is_empty(): ende(); return
	if _k.is_empty() or int(_k.n) != int(d.n) or int(_k.i) != int(d.i): ende(); _k = d; _belegen()
	var neu: bool = int(_k.p) != int(d.p); _k = d
	if bild and (neu or absf(bild.t - float(d.q)) > .45 and int(d.p) in STEHT and int(d.p) != P.TANKT): bild.setze(int(d.p)); bild.t = float(d.q)
	if stelle and int(d.p) >= P.WIEDER: _frei()
## Seine Saeule ist besetzt, auch wenn ihn hier gerade niemand sieht. Stehen zwei zugleich an derselben, behaelt sie der mit der kleineren Nummer
func _belegen() -> void:
	if int(_k.n) < 0 or int(_k.p) >= P.WIEDER or not Game.is_inside_tree(): return
	var s := Game.get_tree().get_first_node_in_group("zapfsaeulen"); if s == null: return
	var x: RefCounted = s.stelle(int(_k.n)); if x == null: return
	var t: Node = Game.fuss.tanken if is_instance_valid(Game.fuss) else null
	if t and t.an() and t.stelle == x: return          # wir zapfen selbst hier: er bekommt nur eine Pistole in die Hand
	stelle = x; stelle.frei = false; stelle.seil.ruht = false
func _frei() -> void:
	if stelle == null: return
	if is_instance_valid(stelle.pistole): stelle.pistole.global_transform = stelle.halter
	stelle.seil.koerper = []; stelle.seil.hat_moped = false; stelle.seil.ruht = false; stelle.frei = true; stelle = null
func ende() -> void:
	if bild: bild.ende(); bild = null
	_frei(); _k = {}; _fest = 0.0; if is_instance_valid(_ding): _ding.queue_free()
	_ding = null
func _bauen(gang: RefCounted) -> bool:
	var b: Node3D = _m.n; var id := str(b.cfg.get("bike", "")); if not is_instance_valid(b.visual) or not Tank._m(id).has("stutzen"): return false
	var d := {}
	if int(_k.n) < 0:
		_ding = MeshInstance3D.new(); _ding.mesh = Tanken.kanister_netz(); _ding.top_level = true; _m.add_child(_ding); var x := Tanken.platz_kanister(b); if is_instance_valid(Game.fuss): x.origin.y = Game.fuss._boden(x.origin, .7)
		x.origin.y += .305; _ding.global_transform = x; d = Tanken.ding_kanister(_ding, b)
	else:
		var s := Game.get_tree().get_first_node_in_group("zapfsaeulen"); if s == null: return false
		var st: RefCounted = stelle if stelle else s.stelle(int(_k.n)); if st == null or (st.x.origin as Vector3).distance_to(b.global_position) > 9.0: return false
		d = Tanken.ding_saeule(st, 1.0 if int(_k.i) == 1 else -1.0)
		if stelle == null: _ding = MeshInstance3D.new(); _ding.mesh = (st.pistole as MeshInstance3D).mesh; _ding.top_level = true; _m.add_child(_ding); _ding.global_transform = st.halter; d.knoten = _ding
		else: stelle.seil.hat_moped = true
	bild = Bild.new(); bild.start(gang, b.visual, id, 1.0 if int(_k.i) == 1 else -1.0, d, _m); bild.setze(int(_k.p)); bild.t = float(_k.q); return true
func takt(dt: float, gang: RefCounted) -> void:
	if _k.is_empty(): return
	if bild and (bild.gang != gang or not is_instance_valid(bild.moped) or not is_instance_valid(bild.ding.knoten)): bild.ende(); bild = null
	if bild == null and not _bauen(gang): return
	bild.fliesst = int(_k.f) == 1; var p := int(bild.phase); var fest: bool = p in STEHT; _fest = move_toward(_fest, 1.0 if fest else 0.0, dt * 3.0)
	if fest:          # an Moped und Saeule steht er genau dort, wo die Haende hinpassen
		var x: Transform3D = bild.platz() if p != P.NIMMT and p != P.HAENGT else stelle.stand(bild.hand_p() == "r") if stelle else Transform3D(Basis(Vector3.UP, gang.gier), gang.ort)
		var w := x.origin - gang.ort as Vector3; w.y = 0.0; if w.length() < 1.2: gang.ort += w * _fest; gang.gier = lerp_angle(gang.gier, x.basis.get_euler().y, _fest)
	if stelle == null: return
	var b: Node3D = _m.n; stelle.seil.koerper = [gang.ort]; stelle.seil.moped = Transform3D(Basis(Vector3.UP, b.global_rotation.y), b.global_position); stelle.seil.boden = minf(b.global_position.y, stelle.boden)
	var id: String = bild.id; var pr := Tank.preis(id); _cent = lerpf(_cent, float(_k.e), 1.0 - exp(-dt * 9.0)) if absf(_cent - float(_k.e)) < 200.0 else float(_k.e); if p >= P.TANKT and p < P.WIEDER: stelle.zeige(_cent / 100.0, _cent / 100.0 / maxf(pr, .01), Tank.sorte_name(id), pr)
