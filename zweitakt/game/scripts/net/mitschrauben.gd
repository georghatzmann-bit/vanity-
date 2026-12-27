extends RefCounted
## EIN MITSPIELER SCHRAUBT ODER PFLEGT: die anderen sehen ihn neben seinem Moped knien, die Haende am Teil. Nur das Knien und die Stelle gehen durchs Netz, nicht jeder Griff.
##   Nachricht {t = "schraubt", nr, a 1|0, x, z, g Platz und Blick im Raum des Mopeds, k 1 = kniet 0 = steht gebeugt, p, q, r Stelle am Teil im Raum des Mopeds}. Kommt aus schraub_szene.gd (jetzt), alle 2,5 s und bei jeder Aenderung.
##   takt(net, dt) je Bild (net.gd) · sauber(d) -> {} | geprueft. Aeltere Spiele kennen die Nachricht nicht und uebergehen sie.
const Gang := preload("res://scripts/bike/werk_gang.gd")
const Paket := preload("res://scripts/net/paket.gd")
const FELDER := [["x", -2.5, 2.5], ["z", -2.5, 2.5], ["g", -7.0, 7.0], ["k", 0.0, 1.0], ["p", -1.5, 1.5], ["q", -.2, 1.8], ["r", -1.8, 1.8]]
const ALT := 8.0
static var jetzt := {}                       ## was der eigene Spieler gerade tut, {} = nichts
static var leute := {}                       ## nr -> Mitschrauber
static var _netz: Node; static var _t := 0.0; static var _war := {}
var d := {}; var alter := 0.0; var gang: RefCounted; var _zeit := 0.0; var _weg := 0.0
static func sauber(v: Dictionary) -> Dictionary:
	var o := {a = int(Paket.zahl(v, "a", 0, 1, 0))}; if o.a == 0: return o
	for f: Array in FELDER:
		var w := Paket.zahl(v, f[0], f[1], f[2], NAN); if is_nan(w): return {}
		o[f[0]] = w
	return o
static func takt(net: Node, dt: float) -> void:
	if net != _netz: _netz = net; leute = {}; _war = {}; net.arten["schraubt"] = _vom_netz
	_t -= dt; if jetzt != _war or not jetzt.is_empty() and _t <= 0.0: _t = 2.5; _war = jetzt.duplicate(); _melde(net)
	for nr: int in leute.keys():
		var e: RefCounted = leute[nr]; var k: Variant = net.players[nr].get("knoten") if net.players.has(nr) else null
		if not is_instance_valid(k) or not e.bild(k, dt): e.ende(); leute.erase(nr)
static func _melde(net: Node) -> void:
	var m := {t = "schraubt", a = 0 if _war.is_empty() else 1}; m.merge(_war)
	if net.gastgeber: m.nr = net.ich; net.an_alle(m)
	else: net._an(1, m)
static func _vom_netz(von: int, v: Dictionary) -> void:
	if not is_instance_valid(_netz): return
	var o := sauber(v); if o.is_empty(): return
	if _netz.gastgeber: var m := {t = "schraubt", nr = von}; m.merge(o); _netz.an_alle(m, true, _netz._pid.get(von, 0))
	else: von = int(Paket.zahl(v, "nr", 1, _netz.MAX, 0))
	if von > 0 and von != _netz.ich: setze(von, o)
static func setze(nr: int, o: Dictionary) -> void:
	if o.a == 1:
		if not leute.has(nr): leute[nr] = new()
		leute[nr].d = o; leute[nr].alter = 0.0; leute[nr]._weg = 0.0
	elif leute.has(nr): leute[nr].d = {}
## Ein Bild. false = fertig, er sitzt wieder oder steht, wie es sonst waere
func bild(k: Node3D, dt: float) -> bool:
	alter += dt; _zeit += dt; if alter > ALT: d = {}
	if d.is_empty(): _weg += dt; if _weg > .8 or gang == null: return false
	var fuss: Variant = k.get("fuss"); if fuss and fuss.an: return false                      # er laeuft: das geht vor (mitfuss.gd)
	var b: Variant = k.get("n"); if not is_instance_valid(b) or not is_instance_valid(b.get("rider")) or b.rider.get("skel") == null: return true
	var r: Node3D = b.rider; if r.get("_puppe"): return false
	var v: Variant = b.get("visual"); var o: Transform3D = (v as Node3D).global_transform if is_instance_valid(v) else b.global_transform; var M := Transform3D(Basis(Vector3.UP, atan2(o.basis.z.x, o.basis.z.z)), o.origin)
	if d.is_empty(): gang.knie = 0.0; gang.greif = {}; gang.bild(dt); return true
	var ort := M * Vector3(d.x, 0, d.z); var gier := M.basis.get_euler().y + float(d.g)
	if gang == null or gang.r != r: gang = Gang.new(); gang.an(r, ort, gier)
	gang.boden_y = M.origin.y; gang.ort = ort; gang.gier = gier; gang.v = 0.0; gang.knie = d.k; gang.tief = .3; gang.hocke = 0.0
	# rechts dreht er am Werkzeug, links haelt er fest; ab und zu setzt er kurz ab
	var B := M * Vector3(d.p, d.q, d.r); var vor := Basis(Vector3.UP, gier) * Vector3.FORWARD; var seit := vor.cross(Vector3.UP); var zieht := sin(_zeit * 4.2) * smoothstep(-.5, .1, sin(_zeit * .9)); var ein := smoothstep(.35, 1.1, _zeit)
	gang.greif = {r = {x = Gang.griff("r", B + seit * (.06 + .02 * zieht) + Vector3.UP * (.05 * zieht - .01) - vor * .03, vor * .8 - seit * .45, -seit), k = ein, f = "umarmung", pol = Vector3(.35, -.75, .45)},
		l = {x = Gang.griff("l", B - seit * .09 - Vector3.UP * .05 - vor * .03, vor * .8 + seit * .45, seit), k = ein, f = "umarmung", pol = Vector3(-.35, -.75, .45)}}
	gang.blick = Vector2(0, -.35); gang.bild(dt); return true
func ende() -> void:
	if gang and gang.r != null and is_instance_valid(gang.r) and gang.r.get("gang") == gang and not gang.r.get("_puppe"): gang.aus()
	gang = null
