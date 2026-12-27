extends RefCounted
## EIN MITSPIELER IM McDONALD'S: hinsetzen, essen, tragen, aufstehen, dieselbe Bewegung wie beim eigenen (bike/zufuss_sitz.gd). Haengt an net/mitfuss.gd, Feld mc in der Nachricht "fuss": {p Platz 1..63, f 1 geht zum Stuhl, 2 setzt sich, 3 sitzt, 4 steht auf}.
## Was er in der Hand hat oder isst, steht im Stand von mcd_netz.gd (bestellungen). Tablett und Nummer selbst gehoeren mcd.gd: tablett_von(spieler), nummer_von(spieler) -> Node3D oder null. Fehlen sie, sitzt er eben mit leeren Haenden da.
##   von_mir(zufuss) -> {} | {p, f} · sauber(Variant) -> {} | geprueft · nachricht(d, Mitfahrer, nr) · bild(dt, gang) -> true = hat die Figur schon gezeichnet · ende()
const Sitz := preload("res://scripts/bike/zufuss_sitz.gd")
const Paket := preload("res://scripts/net/paket.gd")
const PHASEN := ["", "hin", "setzt", "sitzt", "auf"]
var sitz: Node; var _m: Node3D; var _d := {}; var _wer := -1; var _t := 0.0; var _gegessen: Array = []
var _o := Vector3.ZERO; var _g := 0.0; var _fuehrt := false; var _rest := Vector3.ZERO          ## solange er am Platz ist, fuehrt die Bewegung die Stelle und nicht die Leitung; danach geht der Unterschied weich weg, sonst ruckt er beim Aufstehen
static func von_mir(f: Node3D) -> Dictionary: return {p = int(f.sitz.p.get("nr", 0)), f = PHASEN.find(f.sitz.phase)} if f.get("sitz") != null and f.sitz.an() and f.sitz.p.has("nr") else {}
static func sauber(v: Variant) -> Dictionary:
	if not v is Dictionary: return {}
	var p := int(Paket.zahl(v, "p", 0, 9999, 0)); var f := int(Paket.zahl(v, "f", 0, 9, 0)); return {p = p, f = f} if p >= 1 and p <= 255 and f >= 1 and f <= 4 else {}
static func _mcd() -> Node: var b := Engine.get_main_loop() as SceneTree; return b.get_first_node_in_group("mcd") if b else null
func nachricht(d: Dictionary, m: Node3D, nr: int) -> void: _m = m; _wer = nr; _d = d
func _da(gang: RefCounted) -> bool:
	if sitz != null and is_instance_valid(sitz): sitz.gang = gang; return true
	if _d.is_empty() and _bestellt().is_empty(): return false
	sitz = Sitz.new(); sitz.zeigen = true; sitz.gang = gang; _m.add_child(sitz); return true
func _bestellt() -> Dictionary:
	var mc := _mcd(); var ne: Variant = mc.get("netz") if mc else null; if not ne is Object or not is_instance_valid(ne): return {}
	for b: Dictionary in ne.bestellungen(): if int(b.get("wer", 0)) == _wer: return b
	return {}
func _ding(was: String) -> Node3D: var mc := _mcd(); var k: Variant = mc.call(was, _wer) if mc and mc.has_method(was) else null; return k if k is Node3D and is_instance_valid(k) else null
func bild(dt: float, gang: RefCounted) -> bool:
	if gang.r == null or not _da(gang): return false
	var no: Vector3 = gang.ort; if _fuehrt and _o.distance_to(no) > 2.5: _fuehrt = false; _rest = Vector3.ZERO
	if _fuehrt: gang.ort = _o; gang.gier = _g
	elif _rest != Vector3.ZERO: _rest = _rest * exp(-dt * 5.0) if _rest.length() > .002 else Vector3.ZERO; gang.ort = no + _rest
	_t -= dt; if _t <= 0.0: _t = .15; _denke(gang)
	if sitz.an(): sitz.bild(dt); _o = gang.ort; _g = gang.gier; _fuehrt = true; return true
	if _fuehrt: _fuehrt = false; _rest = (_o - no) * Vector3(1, 0, 1)
	if not sitz.traegt() and not sitz.beschaeftigt(): return false
	sitz.bild(dt); return true
func _denke(gang: RefCounted) -> void:
	var mc := _mcd(); var f := int(_d.get("f", 0)); var b := _bestellt(); var st := int(b.get("st", 0)); var tab := _ding("tablett_von"); var num := _ding("nummer_von")
	# Koerper
	if f in [1, 2, 3] and mc != null:
		var p: Dictionary = mc.platz(int(_d.p))
		if sitz.an() and int(sitz.p.get("nr", 0)) != int(_d.p): sitz.weg()
		if not sitz.an() and not p.is_empty():
			if f == 3 or (gang.ort as Vector3).distance_to(p.gang) > 1.6: sitz.gleich_da(p)          # kam erst dazu, da sass er schon
			else: sitz.setzen(p)
	elif sitz.an() and sitz.phase != "auf": sitz.aufstehen(tab if st == 5 else null)
	if sitz.beschaeftigt(): return
	# Haende
	if num and st in [1, 2] and sitz.traegt_was() != num: sitz.nimm(num, "l")
	elif num and st >= 3 and sitz.traegt_was() == num and sitz.sitzt(): sitz.leg_ab(sitz.p.nummer)
	elif tab and st == 5 and not sitz.an() and sitz.traegt_was() != tab: sitz.trage(tab)
	elif st == 0 and sitz.traegt() and not sitz.an(): sitz.lass_los()
	# Essen: der Stand sagt, was weniger geworden ist
	var s: Array = b.get("stufen", []); if tab and st == 4 and sitz.sitzt():
		for i in s.size():
			var alt := int(_gegessen[i]) if i < _gegessen.size() else int(s[i])
			if int(s[i]) > alt and tab.has_method("dinge"): sitz.iss(tab, i); break
	_gegessen = s.duplicate(); sitz.mahl = null
func ende() -> void:
	_d = {}; _fuehrt = false; _rest = Vector3.ZERO; if sitz != null and is_instance_valid(sitz): sitz.weg(); sitz.queue_free()
	sitz = null
