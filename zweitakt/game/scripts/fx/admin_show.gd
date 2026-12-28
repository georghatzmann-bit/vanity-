extends Node
## ADMIN-SHOW (net/admin.gd legt den Knoten an): geldregen, geld_mal, paket, feuerwerk, boellerregen, disco, wetter, zeit, dazu enthuellung (Live-Event) und alles aus admin_extra.gd.
##   an(id, d) · aus(id, ziel) · alles_aus() · vorladen() (= vorholen(): Netze, Shader und Klaenge im Hintergrund)       d = {id, ziel, wert, sek, von, same, ort, nach}
##   signal paket_offen(info)      info = {stufe, stufe_name, id, name, slot_name, wert, bike, dabei} oder mit geld, wenn er schon alles hat
##   geld_faktor() -> 1|2|5 · geld_rest() -> Sekunden
## GELD und TEILE nur, wenn ich gemeint bin. Beides ueber den normalen Weg: jobs/konto.gd mit Beleg, Game.state.owned, Game.save.
##   geldregen: Je Befehl (d.same) gibt es nie mehr als den Wert, auch nach Verlassen und Wiederkommen. geld_mal: zahlt zu verdientem Geld den Rest dazu; Verkaeufe, Erstattungen und Geschenke zaehlen nicht.
## Die Arbeit machen admin_geldregen.gd, admin_paket.gd, admin_feuerwerk.gd, admin_boeller.gd, admin_disco.gd, admin_himmel.gd; hier sind Geld, Spielerliste und Klang.
signal paket_offen(info: Dictionary)
const Sfx := preload("res://scripts/audio/sfx.gd"); const Regen := preload("res://scripts/fx/admin_geldregen.gd"); const Paket := preload("res://scripts/fx/admin_paket.gd"); const Himmel := preload("res://scripts/fx/admin_himmel.gd")
const FEUER := "res://scripts/fx/admin_feuerwerk.gd"; const KNALL := "res://scripts/fx/admin_boeller.gd"; const DISCO := "res://scripts/fx/admin_disco.gd"; const ENTH := "res://scripts/fx/admin_enthuellung.gd"; const EXTRA := "res://scripts/fx/admin_extra.gd"; const DAZU := ["farbe", "regnet", "ufo", "beben", "musik", "countdown", "licht"]
const EURO := {klein = 50, mittel = 150, gross = 500}; const SEK := {geldregen = 30.0, geld_mal = 300.0, feuerwerk = 25.0, boellerregen = 12.0, disco = 40.0, wetter = 180.0, zeit = 180.0, enthuellung = 100.0, farbe = 45.0, regnet = 40.0, ufo = 50.0, beben = 10.0, musik = 90.0, countdown = 12.0, licht = 40.0}
const VERDIENT := ["tricks", "fahrt", "ziel", "auftrag", "kunden", "tages", "sponsor", "betrieb", "mission", "wette", "rennen", "auftraege", "strecke"]
const ERSATZ := {normal = 60, selten = 200, legendaer = 1000}          ## wer schon alles hat, bekommt Geld
var admin: Node                                      ## setzt net/admin.gd
var eigene_anzeige := true
var _regen: Node3D; var _paket: Node3D; var _feuer: Node3D; var _knall: Node3D; var _disco: Node3D; var _himmel: Node; var _enth: Node3D; var _extra: Node3D; var _laeuft := {}; var _mal := 1; var _mal_t := 0.0; var _sp: Array[Dictionary] = []; var _alt := {}; var _toene: Array[int] = []; var _ton_t := 0.0; var _ge := {}; var _merk := 0.0; var _rs := 0; var _zu := 0.0; var _vor := 0
static var _bekommen := {}                           ## "g" + same -> schon gezahlte Euro (Geldregen), "p" + same -> true (Paket)

# ---------------------------------------------------------------- Befehle
func an(id: String, d: Dictionary) -> void:
	var same := int(d.get("same", 0)); var sek := float(d.get("sek", 0.0)); if sek <= 0.0: sek = float(SEK.get(id, 0.0))
	_messen(0.0)
	match id:
		"geldregen":
			var w := int(EURO.get(str(d.get("wert", "mittel")), 150)); if not _regen: _regen = _kind(Regen); _regen.geholt.connect(_schein); _regen.voll.connect(_voll)
			_rs = same; var schon := int(_bekommen.get("g%d" % same, 0)) if same != 0 else 0; _ge = {wert = w, sek = sek, mich = _mich(d)}; _regen.los(w, sek, same, _mich(d), mini(schon, w)); _merken("g", same, schon)
		"geld_mal": if _mich(d): _mal = 5 if int(float(str(d.get("wert", 2)))) == 5 else 2; _mal_t = sek; _hoeren(true)
		"paket": _kiste(d, same)
		"feuerwerk":
			if not _feuer: _feuer = _kind(load(FEUER))
			_feuer.los(_mitte.bind(d.ort if d.get("ort") is Vector3 else Vector3.INF), same, sek)
		"boellerregen": if not _knall: _knall = _kind(load(KNALL))
		"disco": if not _disco: _disco = _kind(load(DISCO))
		"wetter": if not _himmel: _himmel = _kind(Himmel)
		"zeit": if not _himmel: _himmel = _kind(Himmel)
		"enthuellung":
			if not _enth: _enth = _kind(load(ENTH))
			_enth.los(d, sek)
		_:
			if not id in DAZU: return
			if not _extra: _extra = _kind(load(EXTRA))
			_extra.an(id, d, sek)
	match id:
		"boellerregen": _knall.los(same, sek)
		"disco": _disco.an()
		"wetter": _himmel.wetter(Himmel.WETTER.get(str(d.get("wert", "")), ""))
		"zeit": if Himmel.STUNDE.has(str(d.get("wert", ""))): _himmel.zeit(Himmel.STUNDE[str(d.wert)])
	if id != "paket": _laeuft[id] = true
func aus(id: String, _ziel := 0) -> void:
	_laeuft.erase(id); if id in DAZU and _extra: _extra.aus(id, _ziel)
	match id:
		"geldregen": if _regen: _regen.halt(); Game.save()
		"geld_mal": _mal = 1; _mal_t = 0.0; _hoeren(false)
		"feuerwerk": if _feuer: _feuer.halt()
		"boellerregen": if _knall: _knall.halt()
		"disco": if _disco: _disco.aus()
		"wetter": if _himmel: _himmel.wetter_zurueck()
		"zeit": if _himmel: _himmel.zeit_zurueck()
		"enthuellung": if _enth: _enth.halt()
func alles_aus() -> void:
	var geld := _laeuft.has("geldregen"); _laeuft.clear(); _mal = 1; _mal_t = 0.0; _hoeren(false)
	for k: Node in [_enth, _extra, _regen, _paket, _feuer, _knall, _disco, _himmel]: if is_instance_valid(k): k.weg()
	for i in _toene: _stumm(i)
	_toene.clear(); if geld: Game.save()
func _exit_tree() -> void: alles_aus()
func _kind(s: GDScript) -> Node:
	var n: Node = s.new(); if "show" in n: n.set("show", self)
	add_child(n); return n
func _mich(d: Dictionary) -> bool: return admin.meint_mich(d) if is_instance_valid(admin) and admin.has_method("meint_mich") else int(d.get("ziel", 0)) == 0 or int(d.get("ziel", 0)) == _ich()
func _netz() -> Node: return get_tree().get_first_node_in_group("net") if is_inside_tree() else null
func _ich() -> int: var n := _netz(); return int(n.ich) if n and n.get("online") else 1
func _hindernis() -> String: return str(admin.hindernis()) if is_instance_valid(admin) and admin.has_method("hindernis") else ""

# ---------------------------------------------------------------- Geld
func _konto() -> Node: return get_tree().get_first_node_in_group("konto")
func _buche(n: int, text: String, art: String) -> void:
	if n <= 0: return
	var k := _konto(); if k: k.buche(n, text, art)
	else: Game.add_money(n)
static func _merken(was: String, same: int, n: Variant) -> void:
	if same == 0: return
	_bekommen["%s%d" % [was, same]] = n; if _bekommen.size() > 60: _bekommen.erase(_bekommen.keys()[0])
func _schein(e: int) -> void:
	if e <= 0: return
	_merken("g", _rs, _regen.summe); _buche(e, "Geldregen", "geschenk"); if t_ms() - _ton_t > 70.0: _ton_t = t_ms(); Sfx.go("mcd_papier", null, -7.0, randf_range(1.15, 1.45)); if _regen.summe % 50 < e: Sfx.go("kasse", null, -13.0, 1.2)
func _voll() -> void: Events.toast.emit("Taschen voll", "Mehr Geld passt nicht rein.", "money")
static func t_ms() -> float: return float(Time.get_ticks_msec())
func geld_faktor() -> int: return _mal
func geld_rest() -> float: return maxf(_mal_t, 0.0)
func _hoeren(an_: bool) -> void:
	if Events.money_changed.is_connected(_verdient): Events.money_changed.disconnect(_verdient)
	if an_: Events.money_changed.connect(_verdient)          # neu anhaengen: laeuft so nach dem Kontobuch und kann dort lesen, wofuer das Geld war
func _verdient(_stand: int, d: int) -> void:
	if d <= 0 or _mal <= 1: return
	var k := _konto(); if k == null: return
	var l: Array = k.fach().liste; if l.is_empty(): return
	var e: Dictionary = l[0]; var tx := str(e.text); if not str(e.art) in VERDIENT or tx == "Einnahme" or tx.contains("zurück") or tx == "Geldregen": return
	var v := get_tree().get_first_node_in_group("verschleiss"); if v and v.get("_tilgt") == true: return
	_buche.call_deferred(d * (_mal - 1), "Doppeltes Geld" if _mal == 2 else "Fünffaches Geld", "geschenk")          # "geschenk" steht nicht in VERDIENT, zaehlt also nicht noch einmal

# ---------------------------------------------------------------- Paket
func _kiste(d: Dictionary, same: int) -> void:
	if not _paket: _paket = _kind(Paket)
	var st := str(d.get("wert", "selten")); if not st in Paket.STUFEN: st = "selten"
	if _mich(d) and not (same != 0 and _bekommen.has("p%d" % same)):
		_merken("p", same, true); var info := schenke(st, hash([same, _ich()])); paket_offen.emit(info)
		if _hindernis() == "" and not Game.in_menu and not Game.ich() == null: _paket.zeig(_mein_ort, info, true)
		elif eigene_anzeige: _paket._tafel(info); _paket.set_process(true)
	var me := _mein_ort()
	for p: Dictionary in _sp: if not p.ich and (int(d.get("ziel", 0)) in [0, int(p.nr)]) and not me.is_empty() and (p.o as Vector3).distance_to(me.o) < 140.0: _paket.zeig(_ort_nr.bind(int(p.nr)), {stufe = st}, false)
## Waehlt ein Teil fuer mein Moped und legt es ins Regal. Hat er schon alles, gibt es Geld
func schenke(st: String, saat: int) -> Dictionary:
	var bike := str(Game.state.get("current", "s51")); var cfg: Dictionary = Game.state.bikes.get(bike, Game.stock_config(bike)); var eco := get_tree().get_first_node_in_group("economy"); var o: Variant = Game.state.owned.get(bike)
	var hab := func(id: String) -> bool: return eco.besitzt(id, bike) if eco else o is Dictionary and o.has(id)
	var best: Variant = load("res://scripts/career/bestellung.gd"); var bn: Node = best.hol() if best else null; var da := (func(id: String) -> bool: return not (bn.fuer("teil", bike, id) as Dictionary).is_empty()) if bn and bn.has_method("fuer") else Callable()
	var i := Paket.waehle(bike, cfg, st, saat, hab, da)
	if i.is_empty(): var e := int(ERSATZ[st]); _buche(e, "Überraschungspaket", "geschenk"); Game.save(); return {stufe = st, stufe_name = Paket.NAMEN[st], geld = e, wert = e, name = "Du hast schon alles. Dafür gibt es Geld!", id = "", slot = "", slot_name = "", bike = bike, dabei = []}
	Paket.ins_regal(bike, [i.id] + i.dabei); return i
func spruehe(o: Vector3, f: Color, n: int, tempo: float, leben: float) -> void: _feuer_da(); _feuer.spruehe(o, f, n, tempo, leben)
func qualm(o: Vector3, g: float) -> void:                        # ein paar weiche Ballen, die der Wind mitnimmt
	_feuer_da(); _feuer._an(); for i in 3: _feuer._ballen(o, Vector3(randf_range(-2, 2), randf_range(.6, 2.4), randf_range(-2, 2)), _feuer.t + .03 * i, randf_range(2.4, 4.2), .5 * g, randf_range(2.0, 3.4) * g, Color(.78, .77, .75, .34))
func salut(o: Vector3) -> void:                                 # Legendaer: vier Raketen steigen rundherum
	_feuer_da(); for i in 4: var w := TAU * i / 4.0 + .6; var z := o + Vector3(cos(w), 0, sin(w)) * 75.0; _feuer.rakete.call_deferred(o + Vector3(cos(w), .03, sin(w)) * 38.0, z + Vector3(0, 50.0 + 8.0 * i, 0), ["gold", "ring", "weide", "kugel"][i], randi(), 1.5 + .45 * i)
func _feuer_da() -> void: if not _feuer: _feuer = _kind(load(FEUER))

# ---------------------------------------------------------------- fuer die Teile der Show
func stufe() -> String: return str(Game.settings.get("preset", "hoch"))
func himmel() -> Node3D: return _sys("sky")
func boden_knoten() -> Node: return _sys("ground")
func fx() -> Node: return _sys("fx")
func _sys(n: String) -> Node: var q: Variant = Game.world.sys.get(n) if is_instance_valid(Game.world) and Game.world.get("sys") is Dictionary else null; return q if is_instance_valid(q) else null
func nacht() -> float: var h := himmel(); return float(h.nacht) if h else 0.0
func ruck(a: float) -> void:
	if a <= 0.0 or _ruhig(): return
	var c: Node = Game.camera if is_instance_valid(Game.camera) else null; if c and not c.has_method("shake"): c = c.get_parent()
	if c and c.has_method("shake"): c.shake(a)
static func _ruhig() -> bool: return bool((load("res://scripts/ui/stil.gd") as GDScript).get("ruhig"))
func spieler() -> Array[Dictionary]: return _sp                  ## [{ich, nr, o, v}], Fuesse am Boden
func _mein_ort() -> Dictionary:
	for p in _sp: if p.ich: return p
	return {}
func _ort_nr(nr: int) -> Dictionary:
	for p in _sp: if p.nr == nr: return p
	return {}
## Feuerwerk steht ueber dem Ort des Befehls; ist der weit weg, ueber mir (auf 200 m gerundet, damit Nachbarn dasselbe sehen)
func _mitte(fest: Vector3) -> Vector3:
	var p := _mein_ort(); var o: Vector3 = p.o if not p.is_empty() else (Game.camera.global_position if is_instance_valid(Game.camera) else Vector3.ZERO)
	if fest.is_finite() and Vector2(fest.x - o.x, fest.z - o.z).length() < 350.0: return fest
	return Vector3(snappedf(o.x, 200.0), o.y, snappedf(o.z, 200.0))
func _messen(dt: float) -> void:
	var n := _netz(); var neu: Array[Dictionary] = []; var i := Game.ich(); var wer := []
	if is_instance_valid(i) and i.is_inside_tree(): wer.append([_ich(), i.global_position, true])
	if n and n.get("online") and n.get("players") is Dictionary: for nr: int in n.players: if nr != _ich(): var k: Variant = n.players[nr].get("knoten"); if is_instance_valid(k) and k.has_method("ort"): wer.append([nr, k.ort(), false])
	for w: Array in wer:
		var a: Dictionary = _alt.get(w[0], {}); var v: Vector3 = a.get("v", Vector3.ZERO)
		if not a.is_empty() and dt > 0.0: var roh: Vector3 = (w[1] - a.o) / dt; v = v.lerp(roh, 1.0 - exp(-dt * 8.0)) if roh.length() < 75.0 else Vector3.ZERO          # weiter als 270 km/h ist ein Sprung (Schnellreise)
		var q := {ich = w[2], nr = w[0], o = w[1], v = v}; neu.append(q); _alt[w[0]] = q
	_sp = neu
func _process(dt: float) -> void:
	_messen(dt); _toene = _toene.filter(func(i: int) -> bool: return is_instance_id_valid(i))
	if _mal_t > 0.0 and not get_tree().paused: _mal_t -= dt
	if _laeuft.has("geldregen") and _ge.get("mich", false) and _regen and _regen.laeuft() and _regen.summe < _regen.hoechstens and _hindernis() != "":          # drinnen faellt nichts: Dann kommt es von selbst nach und nach
		_zu += dt * float(_ge.wert) / maxf(5.0, float(_ge.sek)); if _zu >= 5.0: var e := mini(int(_zu), _regen.hoechstens - _regen.summe); _zu = 0.0; _regen.summe += e; _schein(e)
	if _vor > 0: _vorholen_schritt()
## Klang kommt so spaet an, wie er in echt braucht (343 m/s, hoechstens 2,5 s). weit = Abstand in m, bis zu dem er voll klingt; lang > 0: nach so vielen Sekunden Schluss
## Augen: Alles, was hell aufleuchtet (Feuerwerk, Boeller, Blitz), fragt dieselbe Uhr. Zusammen bleiben es so hoechstens 2,5 helle Augenblicke je Sekunde
const HELL := 24; static var _hell_f := -999
static func hell_frei(immer := false) -> bool:
	var j := Engine.get_physics_frames(); if j - _hell_f < HELL and not immer: return false
	_hell_f = j; return true
func schall(n: String, o: Vector3, db: float, weit: float, spaeter := 0.0, hoehe := 1.0, lang := 0.0) -> void:
	var st: AudioStream = Sfx.stream(n); if st == null or _toene.size() >= 32 or not is_inside_tree(): return
	var c := get_viewport().get_camera_3d(); var d := c.global_position.distance_to(o) if c else 0.0; var p := AudioStreamPlayer3D.new(); p.stream = st; p.volume_db = db; p.max_db = db; p.unit_size = weit; p.max_distance = 1800.0; p.pitch_scale = hoehe * randf_range(.97, 1.03); p.attenuation_filter_cutoff_hz = 5200.0; p.attenuation_filter_db = -20.0; p.panning_strength = .7
	p.bus = (load("res://scripts/shop/boeller.gd") as GDScript)._knallbus(); add_child(p); p.global_position = o; _toene.append(p.get_instance_id()); p.finished.connect(p.queue_free); var w := minf(d / 343.0, 2.5) + spaeter
	if w > .02: get_tree().create_timer(w, false).timeout.connect(_klinge.bind(p.get_instance_id()))
	else: p.play()
	get_tree().create_timer(w + (lang if lang > 0.0 else 9.0), false).timeout.connect(_stumm.bind(p.get_instance_id()))
func _klinge(i: int) -> void: var p: Object = instance_from_id(i); if is_instance_valid(p) and (p as Node).is_inside_tree(): p.play()
func _stumm(i: int) -> void: var p: Object = instance_from_id(i); if is_instance_valid(p): p.queue_free()

# ---------------------------------------------------------------- Vorholen
const KLANG := ["boeller_dick", "boeller_echo", "boeller_klein", "sprung_zisch", "rakete_start", "lunte", "aufprall_schwer", "plastik_bruch", "ui_level", "ui_erfolg", "jubel", "paket", "mcd_papier", "kasse"]
func vorladen() -> void: vorholen()
func vorholen() -> void: if _vor == 0: _vor = 1; _shader_holen()
func _shader_holen() -> void: for f in ["admin_schein", "admin_stern", "admin_wolke", "admin_strahl", "admin_disco", "admin_holz", "admin_kugel", "admin_tuch", "admin_stab", "admin_farbe"]: ResourceLoader.load_threaded_request("res://shaders/%s.gdshader" % f)
func _vorholen_schritt() -> void:                               # je Bild hoechstens eine Sache, damit nichts hakt
	_vor += 1; var i := _vor - 10
	if i < 0: return
	if i < KLANG.size(): Sfx.stream(KLANG[i])
	elif i == KLANG.size() and not _regen: _regen = _kind(Regen); _regen.geholt.connect(_schein); _regen.voll.connect(_voll)
	elif i == KLANG.size() + 4: _feuer_da()
	elif i == KLANG.size() + 8 and not _disco: _disco = _kind(load(DISCO))
	elif i == KLANG.size() + 12 and not _knall: _knall = _kind(load(KNALL))
	elif i == KLANG.size() + 16 and not _paket: _paket = _kind(Paket); var k: Node3D = Paket.kiste(""); k.free()
	elif i == KLANG.size() + 20: (load("res://scripts/ui/umbau.gd") as GDScript).bereit(str(Game.state.get("current", "s51")))
	elif i == KLANG.size() + 24:                                # einmal zur Probe aussuchen, dann ist beim ersten Paket schon alles geladen
		var bike := str(Game.state.get("current", "s51")); load("res://scripts/career/bestellung.gd"); load("res://scripts/bike/verschleiss.gd"); Paket.waehle(bike, Game.state.bikes.get(bike, Game.stock_config(bike)), "normal", 1, func(_id: String) -> bool: return false)
	elif i == KLANG.size() + 28: _paket.bauen(str(Game.state.get("current", "s51"))); _vor = -1
