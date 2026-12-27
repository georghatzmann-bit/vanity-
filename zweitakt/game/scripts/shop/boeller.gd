extends Node3D
## BOELLER von Najib (Spielgegenstand). Name, Preis, Knall, Rauch, mehr nicht. Verletzt niemanden, macht nichts kaputt.
##   const Boeller := preload("res://scripts/shop/boeller.gd");  var b := Boeller.hole()      der eine Knoten (Gruppe "boeller"), entsteht beim ersten Aufruf
##   anzahl(stufe := 0) -> int              Vorrat; 0 = alle zusammen
##   geben(stufe, n := 1)                   dazu (negativ = weg). Stufe 1 Kracher, 2 Dicker Boeller, 3 der 50-g-Boeller
##   lege(stufe := 0) -> bool               nur zu Fuss: hinhocken, anzuenden, dann laeuft die Schnur (0 = gewaehlte Sorte). false: Satz in grund
##   zuende(ort, stufe, wer := "")          irgendwo einen anzuenden, kostet nichts (Maxi und Mert machen das). Nur auf dem fuehrenden Rechner rufen, alle anderen sehen ihn auch
##   liegt() -> int · frei(ort, stufe) -> bool     brennende eigene · darf dort einer hin? Nur leere Plaetze, nie an Haus, Mensch, Tier, Auto (Satz in grund)
##   platz(ort) -> String                   "edeka" | "platz" | "feld" | "" (nirgends davon)
##   signal gelegt(ort, stufe, wer) · geknallt(ort, stufe, wer)      wer = "" bist du selbst, sonst Name des Mitspielers oder der Figur
## Meldet jeden Knall an life/freunde.gd (melde_knall: 1.0 = 50 g, .55 dicker, .3 Kracher). Das Bild kommt aus fx/knall.gd, die Streife aus life/police_anruf.gd
## Taste `boeller` (J): kurz = anzuenden, halten = andere Sorte. Vorrat: Game.state.boeller = {vorrat: [n, n, n], wahl: 1..3, satz: bool}
## Figuren, die Abstand brauchen: add_to_group("kein_boeller")
signal gelegt(ort: Vector3, stufe: int, wer: String)
signal geknallt(ort: Vector3, stufe: int, wer: String)
signal vorrat_neu
const Sfx := preload("res://scripts/audio/sfx.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Knall := preload("res://scripts/fx/knall.gd")
const Werk := preload("res://scripts/bike/werk_gang.gd")
const Hinweis := preload("res://scripts/shop/boeller_anzeige.gd")
const Paket := preload("res://scripts/net/paket.gd")
const NAMEN := ["", "Kracher", "Dicker Böller", "50-g-Böller"]
const VIELE := ["", "Kracher", "Dicke Böller", "50-g-Böller"]
const LUNTE := [0.0, 3.2, 4.6, 7.0]                    ## s, bis er knallt
const SATZ := "In echt ist das gefährlich und verboten. Hier ist es nur ein Spiel."
const HOECHSTENS := 4                                  ## so viele eigene brennen gleichzeitig
const ALLES := 20                                      ## so viele Spuren liegen insgesamt im Bild, dann verschwindet die aelteste
const HOCKT := 1.75; const BRENNT := 1.30              ## s in der Hocke · ab dann brennt die Schnur
## Je Stufe: Leute erschrecken bis m, Autoalarm bis m, Anteil der Wagen, Lautstaerke fuer die Streife, Ruck der Kamera, Pegel vom Nachhall
const WIRKT := [[], [13.0, 8.0, .35, .5, .25, -14.0], [34.0, 28.0, .7, 1.3, .7, -3.0], [75.0, 70.0, .8, 3.0, 1.0, 3.0]]
const HAUS := [0.0, 9.0, 13.0, 15.0]                   ## auf Parkplaetzen: so weit weg von Haeusern
const LEUTE := [0.0, 8.0, 14.0, 24.0]                  ## so weit weg von Leuten und Tieren
const WAGEN := [0.0, 4.0, 6.0, 9.0]                    ## so weit weg von Autos
const UMFALLEN := [0.0, .9, 1.7, 5.5]                  ## naeher dran: es haut einen um (und man steht von selbst wieder auf)
const PFEIFEN := [0.0, 0.0, 3.0, 17.0]                 ## naeher dran: kurz pfeift das Ohr
const EDEKA := Vector2(-172.0, 412.0)
const RUFE := ["Spinnst du?", "Geht's noch?", "Sag mal, hast du sie noch alle?", "Ey, lass das!", "Ich hab mich zu Tode erschreckt.", "Muss das sein?", "Räum das nachher wenigstens weg.", "Boah. Meine Ohren."]
static var _eins: Node3D = null
static var _netze := {}
static var _flaechen: Array[PackedVector2Array] = []
var grund := ""
var _l: Array[Dictionary] = []                         ## brennende: {k: Knoten, s, zeit, wer, eigen, licht, ton}
var _hocke := {}                                       ## ich zuende gerade an: {t, s, o, z: ZuFuss, k: Knoten, an: bool, zu: bool}
var _reste: Array[Node3D] = []
var _pause := 0.0; var _druck := -1.0; var _welt: Node = null; var _ruf := 0.0; var _anz: Node = null; var _rn := RandomNumberGenerator.new(); var _net: Node = null; var _such := 0.0; var _ohr := 0.0; var _filter := {}

static func hole() -> Node3D:
	if is_instance_valid(_eins): return _eins
	_eins = (load("res://scripts/shop/boeller.gd") as GDScript).new(); _eins.name = "Boeller"
	(Engine.get_main_loop() as SceneTree).root.get_node("Game").add_child(_eins); return _eins
func _init() -> void: add_to_group("boeller")
func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; process_mode = Node.PROCESS_MODE_PAUSABLE; _rn.randomize(); _welt = Game.world

# ------------------------------------------------------------------ Vorrat
func _fach() -> Dictionary:
	if not Game.state.get("boeller") is Dictionary: Game.state.boeller = {}
	var f: Dictionary = Game.state.boeller; var v: Variant = f.get("vorrat")
	if not v is Array or (v as Array).size() != 3: f.vorrat = [0, 0, 0]
	f.wahl = clampi(int(f.get("wahl", 1)), 1, 3); return f
func anzahl(stufe := 0) -> int:
	if Game.state.is_empty(): return 0
	var v: Array = _fach().vorrat; return int(v[clampi(stufe, 1, 3) - 1]) if stufe > 0 else int(v[0]) + int(v[1]) + int(v[2])
func geben(stufe: int, n := 1) -> void:
	if Game.state.is_empty() or n == 0: return
	var f := _fach(); var i := clampi(stufe, 1, 3) - 1; f.vorrat[i] = clampi(int(f.vorrat[i]) + n, 0, 99)
	if n > 0: f.wahl = i + 1
	if n > 0 and not bool(f.get("satz", false)): f.satz = true; Events.toast.emit("Böller", SATZ, "info")
	vorrat_neu.emit()
func wahl() -> int:
	if anzahl() == 0: return 0
	var w := int(_fach().wahl); if anzahl(w) > 0: return w
	for s: int in [3, 2, 1]: if anzahl(s) > 0: return s
	return 0
func waehle(stufe: int) -> void: _fach().wahl = clampi(stufe, 1, 3); vorrat_neu.emit()
func naechste() -> void:
	var w := wahl(); if w == 0: return
	for i in 3:
		w = w % 3 + 1
		if anzahl(w) > 0: waehle(w); return
func liegt() -> int: return _l.filter(func(q: Dictionary) -> bool: return q.eigen).size()

# ------------------------------------------------------------------ Wo darf einer hin?
func _nein(t: String) -> bool: grund = t; return false
static func _parkplaetze() -> Array[PackedVector2Array]:
	if _flaechen.is_empty():
		for a: Variant in Geo.map.areas:
			if not a is Array or str(a[0]) != "P": continue
			var p := PackedVector2Array(); for q: Array in a[1]: p.append(Vector2(q[0], q[1]))
			if p.size() > 2 and absf(_inhalt(p)) > 850.0: _flaechen.append(p)
	return _flaechen
static func _inhalt(p: PackedVector2Array) -> float:
	var a := 0.0; for i in p.size(): a += p[i].cross(p[(i + 1) % p.size()])
	return a * .5
func platz(o: Vector3) -> String:
	var q := Vector2(o.x, o.z)
	for p in _parkplaetze(): if Geometry2D.is_point_in_polygon(q, p): return "edeka" if q.distance_to(EDEKA) < 110.0 else "platz"
	var g: Variant = _sys("ground"); if g and g.has_method("surface") and str(g.surface(q.x, q.y, o.y + .5)) in ["grass", "dirt", "gravel"] and not Strecke.im_haus(q, 30.0): return "feld"
	return ""
func _nacht() -> bool: var h := fposmod(float(Game.state.get("hour", 12.0)), 24.0); return h >= 21.0 or h < 5.0
## Darf dort einer liegen? Nur auf leeren Plaetzen, nicht an Haeusern, Leuten, Tieren und Autos
func frei(ort: Vector3, s := 1) -> bool:
	s = clampi(s, 1, 3); var q := Vector2(ort.x, ort.z); var p := platz(ort)
	if p == "": return _nein("Hier nicht. Such dir einen leeren Platz, zum Beispiel nachts den Parkplatz vom Edeka.")
	if p != "feld" and not _nacht(): return _nein("Hier ist zu viel los. Nachts ist der Platz leer.")
	if p != "feld" and Strecke.im_haus(q, HAUS[s]): return _nein("Zu nah am Haus.")
	for n: Node in get_tree().get_nodes_in_group("kein_boeller"): if n is Node3D and n.is_visible_in_tree() and n.global_position.distance_to(ort) < 40.0: return _nein("Nicht hier. Das fällt doch auf.")
	var fr := _freunde()
	if fr: for w: String in fr.leute: if fr.leute[w].geladen and fr.leute[w].ort().distance_to(ort) < LEUTE[s] * (1.6 if w == "fabian" else .7): return _nein("Nicht neben dem Hund." if w == "fabian" else "Zu nah an %s." % fr.NAMEN.get(w, w))
	var L := _leben(); if L == null: return true
	var pa: Variant = L.get("passanten"); if is_instance_valid(pa) and pa.get("leute") is Array: for f in pa.leute: if f.p.distance_to(ort) < LEUTE[s]: return _nein("Da ist jemand. Warte kurz.")
	var ti: Variant = L.get("tiere"); if is_instance_valid(ti) and ti.get("katzen") is Array: for t in ti.katzen: if t.p.distance_to(ort) < LEUTE[s]: return _nein("Da sitzt eine Katze.")
	var ve: Variant = L.get("verkehr"); if is_instance_valid(ve) and ve.get("wagen") is Array: for w in ve.wagen: if w.p.distance_to(ort) < WAGEN[s] + 3.0: return _nein("Zu nah am Auto.")
	var pk: Variant = L.get("parkend"); if is_instance_valid(pk) and pk.get("ort") is PackedVector3Array and not _wagen_bei(pk, q, WAGEN[s]).is_empty(): return _nein("Zu nah am Auto.")
	var m: Vector3 = Game.fuss.moped_ort() if is_instance_valid(Game.fuss) and Game.fuss.has_method("moped_ort") else Vector3.INF; if s == 3 and m.distance_to(ort) < 4.0: return _nein("Dein Moped steht zu nah.")
	return true
func _sys(n: String) -> Node: var v: Variant = Game.world.sys.get(n) if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; return v if is_instance_valid(v) else null
func _leben() -> Node: return _sys("life")
func _fx() -> Node: return _sys("fx")
func _freunde() -> Node:
	for n: Node in get_tree().get_nodes_in_group("kumpels"): if n.has_method("melde_knall"): return n
	return null
func _boden(p: Vector3) -> float: var g := _sys("ground"); return g.ground_y(p.x, p.z, p.y + .5) if g and g.has_method("ground_y") else Geo.height(p.x, p.z)
func _wagen_bei(pk: Node, q: Vector2, r: float) -> Array[int]:
	var o: Array[int] = []; var P: PackedVector3Array = pk.ort
	for i in P.size(): if absf(P[i].x - q.x) < r and absf(P[i].z - q.y) < r and Vector2(P[i].x, P[i].z).distance_to(q) < r and pk.da[i] == 1: o.append(i)
	return o

# ------------------------------------------------------------------ Hinhocken und anzuenden
func lege(stufe := 0) -> bool:
	var s := stufe if stufe > 0 else wahl(); if s <= 0 or anzahl(s) <= 0: return _nein("Du hast keine Böller mehr." if anzahl() == 0 else "Davon hast du keine mehr.")
	var z: Variant = Game.fuss; if not Game.zu_fuss() or not is_instance_valid(z): return _nein("Steig erst ab.")
	if z.zustand != z.Z.LAUFEN or not (z.halt as Array).is_empty() or z.sperre != "" or z._im_rennen(): return _nein("Geht gerade nicht.")
	if absf(z.tempo) > 2.4: return _nein("Bleib kurz stehen.")
	if not _hocke.is_empty() or liegt() >= HOECHSTENS or _pause > 0.0: return _nein("Warte, bis die anderen durch sind.")
	var vor := Basis(Vector3.UP, z.gier) * Vector3.FORWARD; var o: Vector3 = z.global_position + vor * .52 + vor.cross(Vector3.UP) * .10; o.y = _boden(o)
	if absf(o.y - z.global_position.y) > .45: return _nein("Such dir eine ebene Stelle.")
	if not frei(o, s): return false
	var k := _knoten(s); k.global_position = o + Vector3.UP * .6; k.rotation.y = z.gier + PI; var f := _fach(); f.vorrat[s - 1] = int(f.vorrat[s - 1]) - 1
	_hocke = {t = 0.0, s = s, o = o, z = z, k = k, an = false, zu = false, vor = vor, g0 = z.gang.hocke}; z.halt.append(self); vorrat_neu.emit(); Game.save(); return true
## Hocke: die rechte Hand stellt ihn hin, dann das Feuerzeug an die Schnur, aufstehen, weg
func _hocken(dt: float) -> void:
	var h := _hocke; var z: Variant = h.z; var s: int = h.s; h.t = float(h.t) + dt; var t: float = h.t; var k: Node3D = h.k
	if not is_instance_valid(z) or z.zustand != z.Z.LAUFEN or not Game.zu_fuss(): _hocke_aus(); return
	var g: RefCounted = z.gang; var vor: Vector3 = h.vor; var re := vor.cross(Vector3.UP); var tief := smoothstep(0.0, .42, t) * (1.0 - smoothstep(HOCKT - .30, HOCKT, t)); g.hocke = 1.0 if t < HOCKT - .30 else 0.0; g.beuge = .70 * tief
	var spitze: Vector3 = h.o + Basis(Vector3.UP, k.rotation.y) * _spitze(s); var ab := smoothstep(.10, .55, t); var hoehe: float = [0.0, .012, .022, .055][s]
	if t < .62: k.global_position = (z.global_position + vor * .42 + re * .20 + Vector3.UP * .78).lerp(h.o, ab)
	else: k.global_position = h.o
	var hin: Vector3 = k.global_position + Vector3.UP * (hoehe + .055) + re * .02 if t < .66 else (k.global_position + Vector3.UP * (hoehe + .055)).lerp(spitze + re * .045 + Vector3.UP * .030 - vor * .02, smoothstep(.66, .92, t))
	g.greif.r = {x = Werk.griff("r", hin, (vor * .55 - re * .25 + Vector3.DOWN * .70).normalized(), (-re * .8 + Vector3.DOWN * .4).normalized()), k = smoothstep(.02, .30, t) * (1.0 - smoothstep(HOCKT - .42, HOCKT - .10, t)), f = "umarmung" if t < .64 else "zwicken", pol = Vector3(.55, -.2, .55)}
	g.greif.l = {x = Werk.griff("l", z.global_position - re * .16 + vor * .24 + Vector3.UP * .50, (vor * .9 + Vector3.DOWN * .3).normalized(), Vector3.DOWN), k = .9 * smoothstep(.15, .5, t) * (1.0 - smoothstep(HOCKT - .45, HOCKT - .15, t)), f = "locker", pol = Vector3(-.6, -.1, .4)}
	if t > .82 and not h.an: h.an = true; Sfx.go("lunte_an", h.o, 2.0); h.li = _lampe(k, Color(1.0, .66, .30), 1.3); h.li.global_position = spitze + Vector3.UP * .03
	if h.an and not h.zu: h.li.light_energy = _rn.randf_range(.45, .8); if _fx() and _rn.randf() < dt * 22.0: _fx().feuer(spitze + Vector3.UP * .015, Vector3.UP * .10, .022, .12)
	if t > BRENNT and not h.zu: h.zu = true; h.li.queue_free(); _brennt(k, s, "", true); _sende(h.o, s, k.rotation.y)
	if t >= HOCKT: _hocke_aus()
func _hocke_aus() -> void:
	var z: Variant = _hocke.z; if is_instance_valid(z): (z.halt as Array).erase(self); z.gang.hocke = 0.0; z.gang.beuge = 0.0; z.gang.greif.erase("r"); z.gang.greif.erase("l")
	if not _hocke.zu and is_instance_valid(_hocke.k): _hocke.k.queue_free(); var f := _fach(); f.vorrat[int(_hocke.s) - 1] = int(f.vorrat[int(_hocke.s) - 1]) + 1; vorrat_neu.emit()          # gestoert, bevor er brannte: man hat ihn noch
	_hocke = {}; _pause = .25
func zuende(ort: Vector3, stufe: int, wer := "") -> void:
	var o := Vector3(ort.x, _boden(ort), ort.z); var s := clampi(stufe, 1, 3); var k := _knoten(s); k.global_position = o; k.rotation.y = _rn.randf() * TAU; _brennt(k, s, wer, false); _sende(o, s, k.rotation.y, wer)

# ------------------------------------------------------------------ Netz: eine kleine Nachricht, jeder Rechner laesst die Schnur selbst abbrennen
func _online() -> bool: return is_instance_valid(_net) and bool(_net.online) and _net.players.size() > 1
func _netz_an(dt: float) -> void:
	if is_instance_valid(_net): return
	_such -= dt; if _such > 0.0: return
	_such = 1.0; _net = get_tree().get_first_node_in_group("net"); if _net == null or not "arten" in _net: _net = null; return
	_net.arten["boeller"] = _vom_netz
func _sende(o: Vector3, s: int, g: float, figur := "") -> void:
	if not _online(): return
	var d := {t = "boeller", x = snappedf(o.x, .01), y = snappedf(o.y, .01), z = snappedf(o.z, .01), s = s, g = snappedf(g, .01)}; if figur != "": d.f = figur
	if _net.gastgeber: d.nr = _net.ich; _net.an_alle(d)
	else: _net._an(1, d)
func _vom_netz(von: int, d: Dictionary) -> void:
	if Game.in_menu or _l.size() > 30 or not is_instance_valid(_net): return
	var s := int(Paket.zahl(d, "s", 1, 3, 1)); var o := Vector3(Paket.zahl(d, "x", -4000, 4000, 0), Paket.zahl(d, "y", -100, 400, 0), Paket.zahl(d, "z", -4000, 4000, 0)); var g := Paket.zahl(d, "g", -10, 10, 0); var nr := von
	if _net.gastgeber:
		var k: Variant = _net.players[von].knoten if _net.players.has(von) else null; if not is_instance_valid(k) or k.ort().distance_to(o) > 12.0 or Time.get_ticks_msec() - int(_letzt.get(von, -9999)) < 900: return          # nur neben sich und nicht im Dauerfeuer
		_letzt[von] = Time.get_ticks_msec(); _net.an_alle({t = "boeller", x = o.x, y = o.y, z = o.z, s = s, g = g, nr = von}, true, _net._pid.get(von, 0))
	else: nr = int(Paket.zahl(d, "nr", 1, _net.MAX, 1))
	if nr == _net.ich: return
	var fi := Paket.wort(d, "f", 12) if not _net.gastgeber else ""; var ki := _knoten(s); ki.global_position = o; ki.rotation.y = g; _brennt(ki, s, fi if fi != "" else str(_net.players[nr].name) if _net.players.has(nr) else "Jemand", false)
var _letzt := {}

# ------------------------------------------------------------------ Liegen, brennen
func _knoten(s: int) -> Node3D:
	var k := Node3D.new(); add_child(k); var mi := MeshInstance3D.new(); mi.mesh = netz(s); mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.visibility_range_end = 70.0; k.add_child(mi); return k
func _lampe(k: Node3D, f: Color, r: float) -> OmniLight3D:
	var li := OmniLight3D.new(); li.light_color = f; li.light_energy = 0.0; li.omni_range = r; li.shadow_enabled = false; li.distance_fade_enabled = true; li.distance_fade_begin = 30.0; li.distance_fade_length = 12.0; k.add_child(li); return li
func _brennt(k: Node3D, s: int, wer: String, eigen: bool) -> void:
	var li := _lampe(k, Color(1.0, .62, .26), 1.8); li.position = _spitze(s); _l.append({k = k, s = s, zeit = float(LUNTE[s]), wer = wer, eigen = eigen, licht = li, ton = Sfx.loop("lunte", k, 2.0 if s == 3 else 0.0) if is_instance_valid(Sfx.inst) else null, rauch = 0.0}); gelegt.emit(k.global_position, s, wer)
static func _spitze(s: int) -> Vector3: return [Vector3.ZERO, Vector3(.0, .02, -.085), Vector3(0, .035, -.125), Vector3(0, .118, -.150)][s]
func _process(dt: float) -> void:
	if _pause > 0.0: _pause -= dt
	_ruf -= dt; _netz_an(dt); _ohren(dt)
	if not is_same(_welt, Game.world): _welt = Game.world; _alles_weg()
	if _anz == null and anzahl() > 0: var u := get_tree().get_first_node_in_group("ui"); if u and u.get("hud") is Control: _anz = Hinweis.new(); _anz.b = self; u.hud.add_child(_anz)
	if not _hocke.is_empty(): _hocken(dt)
	if _druck >= 0.0:
		_druck += dt
		if _druck > .38: _druck = -2.0; naechste()
	for i in range(_l.size() - 1, -1, -1): if _brennen(_l[i], dt): var q := _l[i]; _l.remove_at(i); _knall(q)
func _alles_weg() -> void:
	for q in _l: q.k.queue_free()
	for r in _reste: if is_instance_valid(r): r.queue_free()
	if not _hocke.is_empty(): _hocke.zu = true; _hocke.k.queue_free(); _hocke_aus()
	_l.clear(); _reste.clear()
func _brennen(q: Dictionary, dt: float) -> bool:
	var k: Node3D = q.k; var fx := _fx(); q.zeit -= dt; (q.licht as OmniLight3D).light_energy = _rn.randf_range(.25, .75) * (1.6 if q.s == 3 else 1.0)
	if fx and is_instance_valid(Game.camera) and Game.camera.global_position.distance_squared_to(k.position) < 3600.0:
		var weg := 1.0 - clampf(float(q.zeit) / float(LUNTE[q.s]), 0.0, 1.0); var o := k.to_global((_spitze(q.s) as Vector3).lerp(_wurzel(q.s), weg)); (q.licht as OmniLight3D).global_position = o; if _rn.randf() < dt * 55.0: fx.funken(o, Vector3.UP, 1, 1.5)          # die Glut wandert die Schnur hinunter
		q.rauch = float(q.rauch) - dt; if q.rauch <= 0.0: q.rauch = .14; fx.rauch(o, Vector3(0, .5, 0), .05, Color(.75, .75, .75, .28), .9, 3.0)
	return q.zeit <= 0.0
static func _wurzel(s: int) -> Vector3: return [Vector3.ZERO, Vector3(0, .012, -.035), Vector3(0, .022, -.060), Vector3(0, .055, -.070)][s]

# ------------------------------------------------------------------ Knall
const TON := ["", "boeller_klein", "boeller_dick", "boeller_gross"]; const STARK := [0.0, .3, .55, 1.0]
func _knall(q: Dictionary) -> void:
	var o: Vector3 = q.k.global_position; var s: int = q.s; q.k.queue_free(); var kn := Knall.hole(Game.world); if kn: kn.zeig(o, s)
	_laut(TON[s], o, LAUT[s][0], LAUT[s][1]); _ruck(o, float(WIRKT[s][4]), [0.0, 9.0, 26.0, 90.0][s]); _rest(o, s); var enge := _enge(o)
	if s > 1 or enge > .3: _laut("boeller_echo", o, float(WIRKT[s][5]) + 1.0 - (1.0 - enge) * 6.0, 110.0, .06)
	if s == 3: _laut("boeller_echo", o + Vector3(60, 0, -50), -2.0 - (1.0 - enge) * 6.0, 110.0, .62)                      # zweites Echo, das vom anderen Ende vom Ort zurueckkommt
	_umgebung(o, s, q.eigen); _nah_dran(o, s); geknallt.emit(o, s, q.wer); var fr := _freunde(); if fr: fr.melde_knall(o, STARK[s], q.wer)
	var L := _leben(); var p: Variant = L.get("police") if L else null; if not is_instance_valid(p): return
	if s == 3 and p.get("anruf") != null: p.anruf.rufe(o, q.eigen)                                              # Anwohner rufen an, die Streife kommt etwas spaeter
	elif q.eigen and p.has_method("knall"): p.knall(o, float(WIRKT[s][3]))
func _ruck(o: Vector3, st: float, weit: float) -> void:
	var c: Node3D = Game.camera; if not is_instance_valid(c): return
	var a := clampf(st * (1.0 - c.global_position.distance_to(o) / weit), 0.0, .85); if a <= .01: return
	for n: Node in [c, c.get_parent()]: if n and n.has_method("shake"): n.shake(a); break
## Der Schall braucht seine Zeit: 100 m weg kommt der Knall 0,3 s nach dem Blitz
## Der Knall selbst geht an der Mischung fuer den Fahrklang vorbei (deren Kompressor drueckt ihn um 7 dB platt) und hat eine eigene Grenze bei -1 dB. Der Regler "Effekte" gilt trotzdem.
const LAUT := [[], [-3.0, 9.0], [2.0, 17.0], [8.0, 34.0]]          ## je Sorte: dB in der Naehe, bis zu so vielen Metern voll laut
static func _knallbus() -> StringName:
	var i := AudioServer.get_bus_index(&"Knall"); if i < 0:
		i = AudioServer.bus_count; AudioServer.add_bus(i); AudioServer.set_bus_name(i, &"Knall"); AudioServer.set_bus_send(i, &"Master"); var g := AudioEffectHardLimiter.new(); g.ceiling_db = -1.0; g.release = .035; AudioServer.add_bus_effect(i, g)
	var v := 0.0 if Sfx.stumm("vol_fx") else clampf(float(Game.settings.get("vol_fx", .9)), 0.0, 1.0); AudioServer.set_bus_mute(i, v < .005); AudioServer.set_bus_volume_db(i, linear_to_db(pow(maxf(v, .01), 1.6))); return &"Knall"
func _laut(n: String, o: Vector3, db: float, weit: float, spaeter := 0.0) -> void:
	var st: AudioStream = Sfx.stream(n); if st == null: return
	var d := Game.camera.global_position.distance_to(o) if is_instance_valid(Game.camera) and Game.camera.is_inside_tree() else 0.0
	var tu := func() -> void:
		var p := AudioStreamPlayer3D.new(); p.stream = st; p.volume_db = db; p.max_db = db; p.unit_size = weit; p.max_distance = 1800.0; p.pitch_scale = _rn.randf_range(.97, 1.03); p.panning_strength = .7; p.attenuation_filter_cutoff_hz = 5200.0; p.attenuation_filter_db = -20.0; p.bus = _knallbus()
		add_child(p); p.global_position = o; p.finished.connect(p.queue_free); p.play()
	var t := minf(d / 343.0, 2.5) + spaeter; if t < .02: tu.call()
	else: get_tree().create_timer(t, false).timeout.connect(tu)
## 0 freies Feld .. 1 enge Bebauung: so viel wirft der Ort zurueck
func _enge(o: Vector3) -> float:
	var n := 0; for b: Dictionary in Geo.buildings: if absf(float(b.c[0]) - o.x) < 95.0 and absf(float(b.c[1]) - o.z) < 95.0: n += 1
	return clampf(n / 22.0, 0.0, 1.0)
## Zu nah: es haut einen um. Danach steht man von selbst auf, mehr passiert nicht. Dazu kurz Pfeifen im Ohr, alles andere klingt dumpf
func _nah_dran(o: Vector3, s: int) -> void:
	var i: Node3D = Game.ich(); if not is_instance_valid(i) or not i.is_inside_tree(): return
	var d := i.global_position - o; var w := d.length(); if w < UMFALLEN[s] and Game.zu_fuss(): d.y = 0.0; Game.fuss.stolpern((d.normalized() if d.length() > .05 else Vector3.FORWARD) * lerpf(4.8, 2.6, w / UMFALLEN[s]))
	if w < PFEIFEN[s]: _ohr = maxf(_ohr, lerpf(4.5, 1.6, w / PFEIFEN[s])); Sfx.go("ohren_pfeifen", null, lerpf(0.0, -9.0, w / PFEIFEN[s])); _dumpf()
func _dumpf() -> void:
	for n: String in ["FX", "Motor", "Umgebung", "Stimmen", "Musik"]:
		var b := AudioServer.get_bus_index(n); if b < 0 or _filter.has(n): continue
		var f := AudioEffectLowPassFilter.new(); f.cutoff_hz = 20000.0; AudioServer.add_bus_effect(b, f); _filter[n] = f
func _ohren(dt: float) -> void:
	if _filter.is_empty(): return
	_ohr -= dt; var k := smoothstep(0.0, 2.2, _ohr); for n: String in _filter: (_filter[n] as AudioEffectLowPassFilter).cutoff_hz = lerpf(18000.0, 620.0, pow(k, .35))
	if _ohr > 0.0: return
	for n: String in _filter:
		var b := AudioServer.get_bus_index(n); if b < 0: continue
		for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1): if AudioServer.get_bus_effect(b, i) == _filter[n]: AudioServer.remove_bus_effect(b, i)
	_filter.clear()

# ------------------------------------------------------------------ Was drumherum passiert
func _umgebung(o: Vector3, s: int, eigen: bool) -> void:
	var L := _leben(); if L == null: return
	var q := Vector2(o.x, o.z); var w: Array = WIRKT[s]
	# Autoalarm
	var pk: Variant = L.get("parkend")
	if is_instance_valid(pk) and pk.get("alarm") is Dictionary and pk.get("ort") is PackedVector3Array:
		var nah := _wagen_bei(pk, q, w[1]); nah.sort_custom(func(a: int, b: int) -> bool: return pk.ort[a].distance_squared_to(o) < pk.ort[b].distance_squared_to(o)); var n := 0
		for i in nah: if n < (6 if s == 3 else 4) and (n == 0 and s > 1 or _rn.randf() < float(w[2])): n += 1; get_tree().create_timer(.25 + .3 * n + _rn.randf() * .3, false).timeout.connect(_alarm.bind(pk, i))
	# Leute
	var pa: Variant = L.get("passanten")
	if is_instance_valid(pa):
		if pa.has_method("erschrecken"): pa.erschrecken(o, float(w[0]))
		elif pa.get("leute") is Array: _leute(pa, o, float(w[0]))
	# Tiere
	var ti: Variant = L.get("tiere")
	if is_instance_valid(ti):
		if ti.has_method("knall"): ti.knall(o)
		elif ti.has_method("_trupp") and is_instance_valid(Game.camera):
			var kam: Vector3 = Game.camera.global_position; for g in (ti.trupps as Array).duplicate(): if not g.auf and g.ort.distance_to(q) < 60.0: ti._trupp(g, 0.0, kam, q, 60.0)
			for t in (ti.katzen as Array).duplicate(): ti._katze(t, 0.0, kam, q, 34.0)
	if s > 1 and _enge(o) > .1:                                                    # irgendwo im Ort bellt ein Hund
		var a := _rn.randf() * TAU; var h := o + Vector3(cos(a), 0, sin(a)) * _rn.randf_range(45.0, 90.0); h.y = Geo.height(h.x, h.z) + .6
		for t: float in [.7, 1.7, 3.1]: if t < 3.0 or _rn.randf() < .5: get_tree().create_timer(t + _rn.randf() * .25, false).timeout.connect(func() -> void: Sfx.go("hund", h, 2.0))
	if eigen and s > 1: _ruft(L, o)
func _alarm(pk: Variant, i: int) -> void:
	if not is_instance_valid(pk) or pk.alarm.has(i): return
	pk.alarm[i] = _rn.randf_range(7.0, 13.0); var nah: Variant = pk.get("_nah"); if nah is Dictionary and nah.has(i): nah[i].bits = 12
func _leute(pa: Node, o: Vector3, r: float) -> void:
	var n := 0; var q := Vector2(o.x, o.z)
	for f in pa.leute:
		var d: float = f.p.distance_to(o); if d > r or f.quert or n >= 6 or not (f.st in [pa.GEHEN, pa.STEHEN]): continue
		n += 1; pa._wer = [q, Vector2.ZERO, [], 0.0]; pa._springen(f, (Vector2(f.p.x, f.p.z) - q).normalized()); f.set("gerufen", true)
func _ruft(L: Node, o: Vector3) -> void:
	var pa: Variant = L.get("passanten"); if _ruf > 0.0 or not is_instance_valid(pa) or not pa.get("leute") is Array: return
	var best: Variant = null; var bd := 32.0
	for f in pa.leute: var d: float = f.p.distance_to(o); if d < bd and f.st == pa.SPRUNG: bd = d; best = f
	if best == null: return
	_ruf = 9.0; get_tree().create_timer(1.3, false).timeout.connect(func() -> void:
		if not is_instance_valid(pa) or not best in pa.leute: return
		if best.st == pa.SCHIMPFEN: best.t = 3.2; best.f.clip("schimpfen", .3)
		Events.say.emit("Passantin" if best.f.p.frau else "Passant", RUFE[_rn.randi() % RUFE.size()], 3.0))

# ------------------------------------------------------------------ Was liegen bleibt: dunkler Fleck und Papier, nach zwei Minuten weg
func _rest(o: Vector3, s: int) -> void:
	var k := Node3D.new(); add_child(k); k.position = Vector3(o.x, _boden(o) + .012, o.z); k.rotation.y = _rn.randf() * TAU; _reste.append(k)
	var g: Variant = Game.world.sys.get("ground") if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null
	if is_instance_valid(g) and g.has_method("normal"): var no: Vector3 = (g.normal(o.x, o.z) as Vector3).normalized(); if no.y > .8: k.basis = Basis(Quaternion(Vector3.UP, no)) * k.basis
	var mi := MeshInstance3D.new(); mi.mesh = _fetzen(s); mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; mi.visibility_range_end = 45.0; k.add_child(mi)
	get_tree().create_timer(120.0, false).timeout.connect(func() -> void: if is_instance_valid(k): _reste.erase(k); k.queue_free())
	if _reste.size() > ALLES: var a: Node3D = _reste.pop_front(); if is_instance_valid(a): a.queue_free()
static func _stoff(rauh := .85) -> StandardMaterial3D: var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = rauh; return m
static func _fetzen(s: int) -> Mesh:
	if _netze.has("f%d" % s): return _netze["f%d" % s]
	var r := RandomNumberGenerator.new(); r.seed = 7 + s; var t := SurfaceTool.new(); t.begin(Mesh.PRIMITIVE_TRIANGLES); t.set_normal(Vector3.UP); var weit: float = [0.0, .35, .95, 2.1][s]
	if true:                                                                                              # Russ, zum Rand hin durchsichtig
		for i in 16:
			var a := TAU * i / 16.0; var b := TAU * (i + 1) / 16.0; var ra: float = weit * .34 * (1.0 + .25 * sin(a * 3.0 + s)); var rb: float = weit * .34 * (1.0 + .25 * sin(b * 3.0 + s))
			t.set_color(Color(.03, .028, .026, .62)); t.add_vertex(Vector3.ZERO); t.set_color(Color(.03, .028, .026, 0)); t.add_vertex(Vector3(cos(a) * ra, 0, sin(a) * ra)); t.set_color(Color(.03, .028, .026, 0)); t.add_vertex(Vector3(cos(b) * rb, 0, sin(b) * rb))
	for i: int in [0, 16, 44, 120][s]:
		var c := Vector3(r.randfn(0, weit * .5), .004 + r.randf() * .006, r.randfn(0, weit * .5)); var a := r.randf() * TAU; var x := Vector3(cos(a), r.randf_range(-.15, .15), sin(a)) * r.randf_range(.005, .016); var y := Vector3(-sin(a), r.randf_range(-.1, .2), cos(a)) * r.randf_range(.004, .010)
		var f: Color = [Color(.58, .10, .08), Color(.52, .09, .08), Color(.62, .56, .47), Color(.36, .31, .27)][r.randi() % 4]; f.a = 1.0; t.set_color(f)
		for p: Vector3 in [c - x - y, c + x - y, c + x + y, c - x - y, c + x + y, c - x + y]: t.add_vertex(p)
	var m := t.commit(); var st := _stoff(.95); st.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; st.cull_mode = BaseMaterial3D.CULL_DISABLED; st.render_priority = -5; m.surface_set_material(0, st); _netze["f%d" % s] = m; return m
## Modell je Stufe (auch fuer Kisten am Schwarzmarkt und das Bild im Laden). Liegt auf y = 0
static func netz(s: int) -> Mesh:
	if _netze.has(s): return _netze[s]
	var t := SurfaceTool.new(); t.begin(Mesh.PRIMITIVE_TRIANGLES); var rot := Color(.60, .07, .06); var hell := Color(.80, .74, .60); var schnur := Color(.22, .30, .20)
	match s:
		1: _rolle(t, Vector3(0, .011, 0), .011, .070, rot, hell); _schnur(t, Vector3(0, .012, -.035), Vector3(.0, .02, -.085), .0016, schnur)
		2: _rolle(t, Vector3(0, .021, 0), .021, .120, rot, Color(.86, .70, .18)); _schnur(t, Vector3(0, .022, -.060), Vector3(0, .035, -.125), .0022, schnur)
		_:                                                                  # der 50er: dicke braune Rolle, mit Klebeband umwickelt, kein Aufdruck
			_rolle(t, Vector3(0, .053, 0), .053, .140, Color(.46, .34, .22), Color(.16, .16, .17)); _schnur(t, Vector3(0, .055, -.070), Vector3(0, .118, -.150), .0032, schnur)
	t.generate_normals(); var m := t.commit(); m.surface_set_material(0, _stoff(.62)); _netze[s] = m; return m
static func _rolle(t: SurfaceTool, c: Vector3, r: float, l: float, f: Color, band: Color) -> void:
	var n := 12; var L := [-.5, -.32, -.18, .18, .32, .5]
	for j in 5:
		t.set_color(band if j == 1 or j == 3 else f)
		for i in n:
			var a := TAU * i / n; var b := TAU * (i + 1) / n; var pa := Vector3(cos(a), sin(a), 0) * r; var pb := Vector3(cos(b), sin(b), 0) * r; var z0 := Vector3(0, 0, L[j] * l); var z1 := Vector3(0, 0, L[j + 1] * l)
			for p: Vector3 in [pa + z0, pb + z0, pb + z1, pa + z0, pb + z1, pa + z1]: t.set_smooth_group(j); t.add_vertex(c + p)
	for e: float in [-.5, .5]:
		t.set_color(Color(.50, .42, .32)); t.set_smooth_group(-1)
		for i in n:
			var a := TAU * i / n; var b := TAU * (i + 1) / n; var pa := c + Vector3(cos(a) * r, sin(a) * r, e * l); var pb := c + Vector3(cos(b) * r, sin(b) * r, e * l); var m := c + Vector3(0, 0, e * l * .94)
			for p: Vector3 in ([pb, pa, m] if e < 0.0 else [pa, pb, m]): t.add_vertex(p)
static func _schnur(t: SurfaceTool, a: Vector3, b: Vector3, r: float, f: Color) -> void:
	var d := (b - a).normalized(); var x := d.cross(Vector3.RIGHT if absf(d.x) < .8 else Vector3.UP).normalized() * r; var y := d.cross(x); t.set_color(f); t.set_smooth_group(-1)
	for i in 4:
		var u := x * cos(TAU * i / 4.0) + y * sin(TAU * i / 4.0); var v := x * cos(TAU * (i + 1) / 4.0) + y * sin(TAU * (i + 1) / 4.0)
		for p: Vector3 in [a + u, a + v, b + v, a + u, b + v, b + u]: t.add_vertex(p)
# ------------------------------------------------------------------ Taste
func _darf() -> bool:
	if Game.in_menu or Game.state.is_empty() or anzahl() == 0: return false
	var u := get_tree().get_first_node_in_group("ui"); return u == null or u.get("im_spiel") == true and (u.get("stapel") as Array).is_empty() and not u.dialog_offen()
func _unhandled_input(e: InputEvent) -> void:
	if not InputMap.has_action("boeller") or not e.is_action("boeller") or e.is_echo(): return
	if e.is_pressed(): _druck = 0.0 if _darf() else -1.0
	elif _druck >= 0.0:
		_druck = -1.0; if _darf() and not lege(): Events.toast.emit("Böller", grund, "warn")
	else: _druck = -1.0
