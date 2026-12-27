extends Node3D
## BEDIENUNG IM SCHNELLRESTAURANT (Svenja, bei viel Betrieb ein Kollege; erfundene Figuren aus blender/figuren_crew.py): bringt das Tablett aus der Kueche an den Tisch und nimmt die Tischnummer mit.
##   bedienung.mcd = mcd; mcd.add_child(bedienung). Schaut selbst in mcd.netz.bestellungen(): Zustand STEHT mit rest (s) bis zum Essen. Losgehen = so, dass sie bei rest 1,5 am Tisch ist; bei rest 0 steht das Tablett.
##   Signale abgestellt(n, tablett) (Tablett ist jetzt Kind von mcd und liegt auf tisch.tablett) · nummer_weg(n) (Aufsteller in ihrer Hand)
##   sofort(n) ohne Weg hinstellen: Raum nicht zu sehen oder zu spaet · orte() -> [Vector3] · im Bild nur, wenn sie unterwegs ist
## Ablauf: KUECHE - HOLT (hinter der Ecke zum Brett) - NIMMT - GEHT - STELLT_AB - SAGT - NUMMER - ZURUECK
## Raum der Figuren: x wie lokal, y hoch, z = -lokal y (derselbe Bezug wie mcd.raum)
signal abgestellt(n: int, tablett: Node3D)
signal nummer_weg(n: int)
enum S {KUECHE, HOLT, NIMMT, GEHT, STELLT_AB, SAGT, NUMMER, ZURUECK, ZUR_NUMMER}
const Wege := preload("res://scripts/shop/mcd_wege.gd")
const Bed := preload("res://scripts/shop/mcd_bedienung.gd")
const TABLETT := "res://scripts/shop/mcd_tablett.gd"
const STEHT := 3; const TEMPO := 1.2; const NIMMT_T := 1.2; const AB := 1.5
const SAETZE := ["So, einmal die %d. Guten Appetit!", "Bitte schön, lasst es euch schmecken.", "Achtung, die Pommes sind heiß.", "Einmal für euch. Die Nummer nehm ich mit.", "Bitte schön.", "Hier, dein Getränk ist ganz voll, Vorsicht."]
const LEER := "Dann stell ich's mal hier hin."; const WEG_DA := "Darf ich mal kurz durch?"
var mcd: Node = null
var kraefte: Array = []; var ms := 0.0
var _fertig_n := {}; var _satz := -1; var _pruef := 0.0; var _blase: Blase

func _ready() -> void:
	transform = mcd.form; set_process(true)
	for n: String in FIGUREN: _bestellt.append_array(_dateien(n))
var _bestellt: Array = []          ## Dateien, die noch anzufordern sind: eine je Bild, sonst stockt es beim Laden
const FIGUREN := ["crew_svenja", "crew_kollege"]
## Figuren schon vorher anlegen, unsichtbar, eine je halbe Sekunde
func _vorbereiten() -> void:
	if kraefte.size() >= FIGUREN.size() or not _bestellt.is_empty(): return
	var l := _dateien(FIGUREN[kraefte.size()]); if l.any(func(d: String) -> bool: return ResourceLoader.load_threaded_get_status(d) == ResourceLoader.THREAD_LOAD_IN_PROGRESS): return
	for d: String in l: if ResourceLoader.load_threaded_get_status(d) == ResourceLoader.THREAD_LOAD_LOADED: _halt.append(ResourceLoader.load_threaded_get(d))
	kraefte.append(_neu(FIGUREN[kraefte.size()])); _halt.clear()
static func _dateien(n: String) -> Array:
	var o := "res://assets/models/figuren/"; var l := [o + n + ".glb", o + "tex/%s_brauen.png" % n]
	for t: String in ["haut", "hose", "jacke", "schuhe"]: l.append_array([o + "tex/%s_%s_a.jpg" % [n, t], o + "tex/%s_%s_n.jpg" % [n, t], o + "tex/%s_%s_m.png" % [n, t]]); if t in ["hose", "jacke"]: l.append(o + "tex/%s_%s_ns.jpg" % [n, t])
	return l
var _halt: Array = []
var _geschirr := false
static func zu(p: Vector2) -> Vector3: return Vector3(p.x, 0, -p.y)
static func ab(p: Vector3) -> Vector2: return Vector2(p.x, -p.z)
func orte() -> Array[Vector3]:
	var o: Array[Vector3] = []
	for k: Kraft in kraefte: if k.visible: o.append(k.global_position)
	return o
func zu_sehen() -> bool:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null; return mcd.geladen() and (c == null or c.global_position.distance_to(mcd.welt(Vector2(9, 5))) < 45.0)

func _process(dt: float) -> void:
	if mcd == null or mcd.netz == null or not mcd.geladen(): return
	if not _bestellt.is_empty(): ResourceLoader.load_threaded_request(_bestellt.pop_front())
	elif not _geschirr: _geschirr = not ResourceLoader.exists(TABLETT) or load(TABLETT).vor([])          # Tablett, Einlage, Serviette, Nummer: schon beim Aufbauen, je Bild eins
	var t := Time.get_ticks_usec(); var seh := zu_sehen(); _pruef -= dt
	if _pruef <= 0.0: _pruef = .25; _schauen(seh); _vorbereiten()
	var los := false
	for k: Kraft in kraefte: if k.stand != S.KUECHE: los = true; _schritt(k, dt, seh)
	if los: mcd.wege.takt()
	ms = lerpf(ms, (Time.get_ticks_usec() - t) / 1000.0, .05)

func _schauen(seh: bool) -> void:
	var da := {}; var offen := 0
	for b: Dictionary in mcd.netz.bestellungen():
		da[int(b.n)] = true; if int(b.st) != STEHT or int(b.get("tisch", 0)) < 1 or _fertig_n.has(int(b.n)): continue
		offen += 1; var wer := _bei(int(b.n))
		if wer: wer.rest = float(b.rest); continue
		if not seh or float(b.rest) < -1.0: sofort(int(b.n)); continue
		var k := _frei(offen); if k == null: continue
		var w := _strecke(b); if float(b.rest) <= AB + .3 + w * (1.0 / TEMPO + .17) + NIMMT_T + 2.2: _los(k, b)
	for n: int in _fertig_n.keys(): if not da.has(n): _fertig_n.erase(n)
	for k: Kraft in kraefte: if k.b and not da.has(int(k.b.n)) and k.stand in [S.HOLT, S.NIMMT, S.GEHT]: _umkehren(k)
func _bei(n: int) -> Kraft:
	for k: Kraft in kraefte: if k.b and int(k.b.n) == n and k.stand != S.KUECHE: return k
	return null
func _frei(offen: int) -> Kraft:
	if kraefte.is_empty(): kraefte.append(_neu("crew_svenja"))
	for k: Kraft in kraefte: if k.stand == S.KUECHE: return k
	for k: Kraft in kraefte: if k.stand == S.ZURUECK and k.lauf.lang - k.s < 4.5: return null          # ist gleich wieder da und nimmt das naechste mit
	if kraefte.size() < 2 and offen > 0: kraefte.append(_neu("crew_kollege")); return kraefte[-1]          # sie ist noch unterwegs und kaeme zu spaet: der Kollege bringt es
	return null
func _neu(art: String) -> Kraft: var k := Kraft.new(); k.name = art; k.bed = self; add_child(k); k.beginne(art); k.visible = false; return k
func _strecke(b: Dictionary) -> float:
	if not b.has("_w"):
		var t: Dictionary = mcd.tisch(int(b.tisch)); var w := Wege.laenge(_pfad(_brett(), _stell(b), "")); if w < .5: return _brett().distance_to(_stell(b)) * 1.35
		b["_w"] = w
	return b["_w"]
## Wo sie zum Abstellen steht: wie im Plan. An der langen Theke mit den Hockern waere das zu weit weg, dort schraeg hinter dem Platz
func _stell(b: Dictionary) -> Vector2:
	if b.has("_st"): return b["_st"]
	var t: Dictionary = mcd.tisch(int(b.tisch)); var o: Vector2 = mcd.lokal(t.stell); var pl := int(b.get("platz", 0)); var p: Dictionary = mcd.platz(pl) if pl > 0 else {}
	if p.has("tablett"):
		var z: Vector2 = mcd.lokal((p.tablett as Transform3D).origin); var s: Vector2 = mcd.lokal(p.ort)
		if float(t.gr.x) <= 2.0: if o.distance_to(z) > 1.2: o = o.move_toward(z, .07)
		if float(t.gr.x) > 2.0:
			var gut := 9.0; var orte: Array = t.plaetze.map(func(q: int) -> Vector2: return mcd.lokal(mcd.platz(q).ort))
			for i in 24:
				for r: float in [.46, .54, .62]:
					var c := s + Vector2.from_angle(i * TAU / 24.0) * r; var w := c.distance_to(z); if w < .62 or mcd.wege.luft(c) < .20: continue
					var eng: float = orte.map(func(q: Vector2) -> float: return q.distance_to(c)).min(); w += maxf(0.0, .44 - eng) * 6.0; if w < gut: gut = w; o = c
	b["_st"] = o; return o
func _brett() -> Vector2: return Vector2(mcd.orte.kueche.weg[1][0], mcd.orte.kueche.weg[1][1])
func _start() -> Vector2: return Vector2(mcd.orte.kueche.weg[0][0], mcd.orte.kueche.weg[0][1])
## Kueche und Durchgang stehen fest im Plan, erst dahinter sucht das Netz
func _pfad(von: Vector2, nach: Vector2, ich: String) -> PackedVector2Array:
	var k: Array = mcd.orte.kueche.weg; var o := PackedVector2Array(); var hin := von.y > 9.6 and von.x > 13.9; var her := nach.y > 9.6 and nach.x > 13.9; var tor := Vector2(k[3][0], k[3][1]) if hin else Vector2(k[2][0] + .2, k[3][1] + .25)          # zurueck etwas weiter rechts: dort wartet man, bis der Durchgang frei ist
	if hin and her: return PackedVector2Array([von, nach]) if von.y > 11.2 or nach.y < 11.2 else PackedVector2Array([von, Vector2(k[1][0], maxf(von.y, k[2][1]) + .05), Vector2(k[1][0], k[1][1]), nach])
	if hin: o.append(von); for i in [2]: o.append(Vector2(k[i][0], k[i][1]))
	var m: PackedVector2Array = mcd.wege.pfad(tor if hin else von, tor if her else nach, [ich]); if m.is_empty(): return m
	o.append_array(m); if her: for i in [2, 1]: o.append(Vector2(k[i][0], k[i][1]))
	if her: o.append(nach)
	return o

func _los(k: Kraft, b: Dictionary) -> void:
	k.b = b; k.rest = float(b.rest); b["_los"] = k.rest; k.tisch = mcd.tisch(int(b.tisch)); var p: Dictionary = mcd.platz(int(b.platz)) if int(b.get("platz", 0)) > 0 else {}
	k.ziel_tab = p.tablett if p.has("tablett") else k.tisch.tabletts[0]; k.tab = _tablett(b); add_child(k.tab)
	var br: Array = mcd.orte.kueche.brett; k.tab.transform = Transform3D(Basis(), Vector3(br[0], br[2], -float(br[1]))); k.hin(_start(), Vector2(-1, 0)); k.visible = true; k.gehe_lokal(PackedVector2Array([_start(), _brett()]), 1.35, Vector2(0, 1)); k.setze(S.HOLT)
func _tablett(b: Dictionary) -> Node3D:
	var sk: Script = load(TABLETT) if ResourceLoader.exists(TABLETT) else null; var t: Node3D = sk.baue(b.get("sachen", [])) if sk else null
	if t == null: var m := MeshInstance3D.new(); var q := BoxMesh.new(); q.size = Vector3(.42, .012, .31); m.mesh = q; m.position.y = .006; t = Node3D.new(); t.add_child(m)
	if t.has_method("setze_stufen") and b.has("stufen") and not (b.stufen as Array).is_empty(): t.setze_stufen(b.stufen)
	return t
func _hinstellen(n: int, t: Node3D, x: Transform3D) -> void:
	_fertig_n[n] = true
	if t.get_parent() != mcd: t.reparent(mcd, true)
	t.global_transform = x; abgestellt.emit(n, t)
func sofort(n: int) -> void:
	if _fertig_n.has(n): return
	var k := _bei(n)
	if k and k.tab: var t := k.tab; k.tab = null; k.kl = 0.0; k.kr = 0.0; _hinstellen(n, t, k.ziel_tab); nummer_weg.emit(n); _heim(k); return
	for b: Dictionary in mcd.netz.bestellungen():
		if int(b.n) == n:
			var p: Dictionary = mcd.platz(int(b.platz)) if int(b.get("platz", 0)) > 0 else {}; var ti: Dictionary = mcd.tisch(int(b.tisch)); if ti.is_empty(): return
			_hinstellen(n, _tablett(b), p.tablett if p.has("tablett") else ti.tabletts[0]); nummer_weg.emit(n); return
func _umkehren(k: Kraft) -> void: k.b = {}; _heim(k)
func _heim(k: Kraft) -> void:
	var q := _pfad(ab(k.position), _start(), k.name); if q.is_empty(): _weg(k); return
	k.gehe_lokal(q, 1.25, Vector2.ZERO); k.setze(S.ZURUECK)
func _weg(k: Kraft) -> void:
	for d: Node3D in [k.tab, k.nummer]: if is_instance_valid(d): d.queue_free()
	k.tab = null; k.nummer = null; k.kl = 0.0; k.kr = 0.0; k.b = {}; k.visible = false; k.stand = S.KUECHE; mcd.wege.leute.erase(k.name)
func sage(k: Kraft, text: String) -> void:
	k.redet(clampf(text.length() * .055, .8, 2.6)); var c := get_viewport().get_camera_3d(); if c == null or c.global_position.distance_to(k.global_position) > 10.0: return
	if _blase == null: _blase = Blase.new(); add_child(_blase)
	_blase.zeige(k, text, clampf(1.2 + text.length() * .05, 1.8, 4.2))
func _satz_fuer(n: int, leer: bool) -> String:
	if leer: return LEER
	var i := randi() % SAETZE.size(); if i == _satz: i = (i + 1) % SAETZE.size()
	_satz = i; return SAETZE[i] % n if "%d" in SAETZE[i] else SAETZE[i]

# ================================================================ Ein Gang
func _schritt(k: Kraft, dt: float, seh: bool) -> void:
	k.zt += dt; k.rest -= dt; mcd.wege.leute[k.name] = ab(k.position); var n := int(k.b.get("n", 0))
	if not seh and k.stand != S.ZURUECK: if k.tab and n > 0: sofort(n)
	if not seh: _weg(k); return
	match k.stand:
		S.HOLT: if k.da() or k.zt > 4.0: k.setze(S.NIMMT); k.halt = k.im_raum(k.tab)
		S.NIMMT:
			var a := smoothstep(0.0, .42, k.zt / NIMMT_T); var h := smoothstep(.40, 1.0, k.zt / NIMMT_T); k.kl = a; k.kr = a; k.beuge = .28 * a * (1.0 - h); k.tisch_k = 1.0 - smoothstep(.40, .62, k.zt / NIMMT_T)
			k.halt = k.h0.interpolate_with(k.trag(0.0), h); k.tab.transform = k.transform * k.halt
			if k.zt >= NIMMT_T: k.tisch_k = 0.0; _geht(k)
		S.GEHT: _gehen(k, dt, n)
		S.STELLT_AB: _abstellen(k, n)
		S.SAGT:
			var l := 1.0 - smoothstep(0.0, .40, k.zt); k.kl = minf(k.kl, l); k.kr = minf(k.kr, l); k.beuge = k.b0 * (1.0 - smoothstep(.05, .75, k.zt)); k.vor = k.v0 * (1.0 - smoothstep(.2, .8, k.zt))
			if k.zt - dt < .35 and k.zt >= .35: var s := _sitzt_da(k); k.schau_punkt = s; sage(k, _satz_fuer(n, s == Vector3.INF))
			if k.zt > 1.7: _nummer_nehmen(k, n)
		S.NUMMER:
			var a := smoothstep(0.0, .55, k.zt); if is_instance_valid(k.nummer) and k.nummer.get_parent() != k.skel: k.hand_z = k.im_raum(k.griff_n)
			k.beuge = k.b0 * smoothstep(0.0, .55, k.zt) * (1.0 - smoothstep(.70, 1.25, k.zt)); k.vor = k.v0 * smoothstep(0.0, .5, k.zt) * (1.0 - smoothstep(.7, 1.2, k.zt)); k.kr = a
			if k.zt > .62 and is_instance_valid(k.nummer) and k.nummer.get_parent() != k.skel: k.nimm_nummer(); nummer_weg.emit(n)
			if k.zt > .62: k.hand_heim = smoothstep(.62, 1.25, k.zt)
			if k.zt > 1.3 or not is_instance_valid(k.nummer): _heim(k)
		S.ZUR_NUMMER:
			k.schau_punkt = Vector3.INF; _blockiert(k, dt, WEG_DA)
			if k.da() or k.zt > 9.0: _nummer_nehmen(k, n)
		S.ZURUECK:
			k.schau_punkt = Vector3.INF; _blockiert(k, dt, "")
			if k.da(): _weg(k)
func _geht(k: Kraft) -> void:
	var z := _stell(k.b); var q := _pfad(ab(k.position), z, k.name); if q.is_empty(): sofort(int(k.b.n)); return
	k.gehe_lokal(q, TEMPO, (mcd.lokal(k.tisch.ort) if float(k.tisch.gr.x) <= 2.0 else mcd.lokal(k.ziel_tab.origin)) - z); k.setze(S.GEHT)
func _gehen(k: Kraft, dt: float, n: int) -> void:
	k.halt = k.trag(k.gang_y()); k.tab.transform = k.transform * k.halt; k.kl = 1.0; k.kr = 1.0; var uebrig: float = k.lauf.lang - k.s
	k.tempo_ziel = clampf(uebrig / maxf(k.rest - AB - 1.1, .2), .85, 1.42) if uebrig > .5 else TEMPO
	k.schau_punkt = (k.tisch.nummer as Transform3D).origin + Vector3(0, .1, 0) if uebrig < 3.0 else Vector3.INF
	_blockiert(k, dt, WEG_DA)
	if k.stand != S.GEHT: return
	if k.rest < -7.0: sofort(n)
	elif k.da(): k.setze(S.STELLT_AB); k.plane(k.ziel_tab, _andere(k)); k.schau_punkt = k.ziel_tab.origin
## Steht jemand im Weg: anhalten, nach 1,5 s etwas sagen und neu suchen, nach 6 s den eigenen Spieler sanft zur Seite schieben
func _blockiert(k: Kraft, dt: float, satz: String) -> void:
	if k.lauf.lang - k.s < .3: k.halt_an = false; k.steht_t = 0.0; return
	if k.stand == S.ZURUECK and ab(k.position).distance_to(Vector2(mcd.orte.kueche.weg[2][0] + .2, mcd.orte.kueche.weg[3][1] + .25)) < .36:          # der Durchgang zur Kueche ist nur fuer einen breit
		for q: Kraft in kraefte: if q != k and q.stand in [S.HOLT, S.NIMMT, S.GEHT] and ab(q.position).y > 9.2 and ab(q.position).x > 14.2: k.halt_an = true; return
	var r: Vector2 = k.lauf.richtung(k.s, .5); var w: String = mcd.wege.steht_da(ab(k.position), r, k.name, .95 if not k.halt_an else 1.1); k.halt_an = w != ""
	if w == "": k.steht_t = maxf(0.0, k.steht_t - dt * 2.0); return
	k.steht_t += dt; var alt := k.steht_t - dt
	if alt < 1.5 and k.steht_t >= 1.5 and satz != "" and w.begins_with("spieler"): sage(k, satz)
	if fmod(alt, .8) > fmod(k.steht_t, .8):
		var z: Vector2 = k.lauf.p[-1]; mcd.wege.sperre(w, mcd.wege.leute[w], .44); var q := _pfad(ab(k.position), z, k.name)
		if not q.is_empty() and Wege.laenge(q) < k.lauf.lang - k.s + 9.0: var e := k.endblick; k.gehe_lokal(q, TEMPO, e)
	if k.steht_t > 6.0 and w == "spieler":
		var sp: Node = get_tree().get_first_node_in_group("zufuss"); var q := Vector2(-r.y, r.x); if (mcd.wege.leute[w] - ab(k.position)).dot(q) < 0.0: q = -q
		if sp and sp.has_method("move_and_collide"): sp.move_and_collide(global_basis * zu(q) * dt * .6)
	elif k.steht_t > 4.0 and not w.begins_with("spieler"): k.halt_an = false
func _abstellen(k: Kraft, n: int) -> void:
	var u := k.zt / AB; k.kl = 1.0; k.kr = 1.0; k.beuge = k.b0 * smoothstep(0.0, .46, u); k.vor = k.v0 * smoothstep(.05, .5, u)
	k.halt = k.ab_bahn(u); k.tisch_k = smoothstep(.30, .46, u); k.tab.transform = k.transform * k.halt
	if u >= 1.0: var t := k.tab; k.tab = null; k.halt_welt = k.ziel_tab; k.b0 = k.beuge_ist; k.v0 = k.vor; k.setze(S.SAGT); _hinstellen(n, t, k.ziel_tab)
func _andere(k: Kraft) -> bool:          # steht schon ein anderes Tablett auf dem Tisch?
	for c: Node in mcd.get_children(): if c is Node3D and c != k.tab and c.has_method("dinge") and (c as Node3D).global_position.distance_to(k.ziel_tab.origin) < 1.0: return true
	return false
func _sitzt_da(k: Kraft) -> Vector3:
	var p := int(k.b.get("platz", 0)); if p > 0 and mcd.netz.platz_von(p) != 0: return mcd.platz(p).ort + Vector3(0, 1.22, 0)
	for q: int in k.tisch.plaetze: if mcd.netz.platz_von(q) > 0: return mcd.platz(q).ort + Vector3(0, 1.22, 0)
	return Vector3.INF
func _nummer_nehmen(k: Kraft, n: int) -> void:
	var d: Node3D = mcd.nummer_knoten(n) if mcd.has_method("nummer_knoten") else null; if d == null: nummer_weg.emit(n); _heim(k); return
	var w: Vector2 = mcd.lokal(d.global_position); var z: Vector2 = mcd.lokal(k.tisch.stell)
	if k.stand != S.ZUR_NUMMER and ab(k.position).distance_to(w) > 1.12 and ab(k.position).distance_to(z) > .3:          # steht am anderen Ende der langen Theke
		var q := _pfad(ab(k.position), z, k.name); if not q.is_empty(): k.halt_welt = null; k.gehe_lokal(q, 1.1, w - z); k.setze(S.ZUR_NUMMER); return
	k.nummer = d; k.griff_n = d.find_child("griff", true, false) as Node3D; if k.griff_n == null: k.griff_n = d
	k.hand_z = k.im_raum(k.griff_n); k.hand_heim = 0.0; k.reichweite(k.hand_z.origin); k.schau_punkt = k.griff_n.global_position; k.setze(S.NUMMER)

# ================================================================ Figur
class Kraft extends "res://scripts/life/police_beamter.gd":
	const HAARE := {crew_svenja = [Color(.085, .055, .035), Color(.20, .135, .085)], crew_kollege = [Color(.055, .040, .030), Color(.13, .095, .070)]}
	const BRAUEN := {crew_svenja = Color(.10, .068, .046), crew_kollege = Color(.065, .048, .036)}
	const HALS := .0
	var bed: Node3D; var stand := 0; var b := {}; var zt := 0.0; var rest := 0.0; var tisch := {}; var ziel_tab := Transform3D(); var tab: Node3D; var nummer: Node3D; var griff_n: Node3D
	var lauf: RefCounted = Wege.Lauf.new(); var s := 0.0; var tempo_ziel := 1.2; var endblick := Vector2.ZERO; var halt_an := false; var steht_t := 0.0; var schritt := .66
	var halt := Transform3D(); var h0 := Transform3D(); var halt_welt: Variant = null; var kl := 0.0; var kr := 0.0; var tisch_k := 0.0; var beuge := 0.0; var b0 := 0.0; var vor := 0.0; var v0 := 0.0; var hand_z := Transform3D(); var hand_heim := 0.0; var _bahn: Array = []; var _nr_x := Transform3D(); var blick := Vector2(0, -1)
	class Eben extends RefCounted:
		func _y(_x: float, _z: float) -> float: return 0.0
	func beginne(art: String) -> void:
		kind = art; _laden(); if skel == null: return
		_stehend = true; _sitz = 0.0; helm_art = "ohne"; netz = Eben.new()
		for q: String in ["l", "r"]: _hz[q] = {z = Vector3.ZERO, v = Vector3.DOWN, q = Vector3.BACK, p = Vector3.BACK, neu = true}
	func _aussehen_lesen() -> void: pass
	func _gesagt(_w: String, _t2: String, _s: float) -> void: pass
	func helm(_a: String) -> void: pass
	func redet(sek: float) -> void: _sag = maxf(_sag, sek)
	func _mat(n: String) -> Material:
		var m := super(n)
		if m is ShaderMaterial:
			match n:
				"jacke", "hose": for k: Array in [["tex_f", load(ORT + "tex/detail_denim.png")], ["kachel", Vector2(16, 16)], ["fein", .45], ["fein_farbe", .35], ["glanz", .16], ["flaum", .14], ["lack", 0.0]]: m.set_shader_parameter(k[0], k[1])
				"haar": m.set_shader_parameter("wurzel", HAARE[kind][0]); m.set_shader_parameter("spitze", HAARE[kind][1]); m.set_shader_parameter("kurz", 1.0)
		elif m is StandardMaterial3D and n == "brauen": m.albedo_color = BRAUEN[kind]
		return m
	func setze(n: int) -> void: stand = n; zt = 0.0; h0 = halt; if n == S.NIMMT: h0 = im_raum(tab)
	func im_raum(n: Node3D) -> Transform3D: return global_transform.affine_inverse() * n.global_transform
	func hin(o: Vector2, r: Vector2) -> void: position = Bed.zu(o); blick = r; v = 0.0; _drehen(); for q: String in _hz: _hz[q].neu = true
	func _drehen() -> void: var d := Bed.zu(blick); rotation = Vector3(0, atan2(-d.x, -d.z), 0)
	func gehe_lokal(p: PackedVector2Array, tempo: float, e: Vector2) -> void: lauf = Wege.Lauf.neu(p); s = 0.0; tempo_ziel = tempo; endblick = e.normalized(); halt_an = false
	func da() -> bool: return s >= lauf.lang - .01 and v < .06 and (endblick == Vector2.ZERO or absf(blick.angle_to(endblick)) < .06)
	func gang_y() -> float: return .012 * _gang_k * cos(2.0 * TAU * _ph)
	func trag(y: float) -> Transform3D: return Transform3D(Basis(Vector3.UP, _wende), Vector3(.006 * _gang_k * sin(TAU * _ph), 1.015 * _gr() + y, -.385))
	var _wende := 0.0
	func _gr() -> float: return float(masse.get("hoehe", 1.7)) / 1.70
	func _laufen(dt: float) -> void:
		var uebrig: float = lauf.lang - s; var zt2 := 0.0
		if uebrig > .005 and not halt_an:
			zt2 = minf(tempo_ziel, .12 + uebrig * 2.0); var r: Vector2 = lauf.richtung(s, .30); if r != Vector2.ZERO: var w := blick.angle_to(r); blick = blick.rotated(clampf(w * 6.0, -3.6, 3.6) * dt); zt2 *= clampf(1.3 - absf(w) * .85, .10, 1.0)
			if uebrig < .30 and endblick != Vector2.ZERO: blick = blick.rotated(clampf(blick.angle_to(endblick) * 5.0, -2.8, 2.8) * dt)
		elif endblick != Vector2.ZERO and uebrig <= .005: blick = blick.rotated(clampf(blick.angle_to(endblick) * 7.0, -2.8, 2.8) * dt)
		v = move_toward(v, zt2, (2.6 if zt2 > v else 3.4) * dt); if uebrig > .005: s = minf(lauf.lang, s + v * dt); position = Bed.zu(lauf.punkt(s))
		_drehen(); schritt = lerpf(.50, .74, clampf((v - .5) / .9, 0.0, 1.0)); _ph = fposmod(_ph + v * dt / (schritt * 2.0), 1.0); _gang_k = _weich(_gang_k, clampf(v / .55, 0.0, 1.0), dt, 9.0)
		if is_instance_valid(tab) and stand in [S.NIMMT, S.GEHT, S.STELLT_AB]: tab.transform = transform * halt          # nach dem Schritt, sonst haengt das Tablett ein Bild hinter den Haenden
	func _pose(dt: float) -> void:
		var g := _gang_k; var a := TAU * _ph; var bl := Vector2.ZERO
		if schau_punkt != Vector3.INF: var d := global_transform.affine_inverse() * schau_punkt - Vector3(0, 1.52 - .30 * beuge, -.40 * beuge); bl = Vector2(atan2(d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
		if g > .5: bl = Vector2(clampf(bl.x, -.7, .7), clampf(bl.y, -.35, .1))
		_bz = _bz.lerp(Vector2(clampf(bl.x, -1.2, 1.2), clampf(bl.y, -.75, .4)), 1.0 - exp(-dt * 5.0)); _gt -= dt
		if _gt < 0.0: _gt = randf_range(2.5, 6.0); _gewicht2 = randf_range(-.8, .8)
		_gewicht = _weich(_gewicht, _gewicht2 * (1.0 - g) * (1.0 - minf(beuge * 3.0, 1.0)), dt, 1.6); var at := sin(_t * 1.35); var tr := minf(kl, kr) if tab else 0.0
		_neig = _weich(_neig, lerpf(-.02 * tr, .05 * (1.0 - tr), g), dt, 5.0); _nyaw = _weich(_nyaw, clampf(_bz.x, -.6, .6) * .30 * (1.0 - tr), dt, 3.0)
		for versuch in 4:          # so weit vorbeugen, dass die Haende wirklich am Tablett bleiben
			var hub := -.005 - .020 * g + .014 * g * cos(2.0 * a) - .055 * beuge; var h := _hip0 + Vector3(_gewicht * .032 + .016 * g * sin(a), hub + float(masse.get("sohle", .027)) - absf(_gewicht) * .006, .010 + .085 * beuge * (1.0 - vor) - .20 * vor)
			_oberkoerper(h, _neig + beuge * .95 + at * .005, -_gewicht * .05 + .02 * g * sin(a) * (1.0 - tr * .7), _nyaw - (.11 - .085 * tr) * g * cos(a), -.03 - .30 * beuge)
			L[bi.pelvis] = Quaternion(Vector3.UP, .12 * g * cos(a)) * Quaternion(Vector3.BACK, _gewicht * .055 - .035 * g * sin(a)) * L[bi.pelvis]; _fk();
			var weit := _fehlt() if versuch < 3 and minf(kl, kr) > .5 and (tab or halt_welt != null) and stand != S.GEHT else 0.0
			if weit < .002: break
			beuge = minf(1.5, beuge + weit * minf(kl, kr) / .40)
		beuge_ist = beuge; _kopf(_bz.x, _bz.y * .85 + at * .005 + .02, _gewicht * .04)
		for q: String in ["l", "r"]:
			var sg := -1.0 if q == "l" else 1.0; var ph := fposmod(_ph + (0.0 if q == "l" else 0.5), 1.0); _arm(q, sg, g, a, dt)
			var fx := rh[bi["ball_" + q]]; var st := schritt * 2.0 * .60; var z := 0.0; var y := 0.0; var ki := 0.0
			if ph < .60: var u := ph / .60; z = lerpf(-st * .5, st * .5, u); ki = .26 * (1.0 - smoothstep(0.0, .16, u)) - .50 * smoothstep(.70, 1.0, u); y = .050 * smoothstep(.72, 1.0, u)
			else: var u := (ph - .60) / .40; z = lerpf(st * .5, -st * .5, u * u * (3.0 - 2.0 * u)); y = .050 * (1.0 - u) + .070 * sin(PI * minf(u * 1.12, 1.0)); ki = lerpf(-.70, .28, smoothstep(.05, .85, u))
			var frei := maxf(0.0, _gewicht * -sg); var px := lerpf(sg * (.092 + .035 * frei), sg * .068, g); var pz := lerpf(fx.z - .035 * frei - (.26 * vor if q == "r" else -.02 * vor), fx.z * .5 + z, g); _bein_ik(q, Vector3(px, y * g + (.012 * vor if q == "l" else 0.0), pz), ki * g - (.22 * vor if q == "l" else 0.0), lerpf(.14 + .14 * frei, .06, g), Vector3(sg * (.14 + .12 * frei) * (1.0 - g * .6), .05, -1.0))
	## Arme: haengen oder schwingen; mit kl/kr geht die Hand an das Tablett (Rand, unten beim Tragen, seitlich am Tisch) oder rechts an die Tischnummer
	func _arm(q: String, sg: float, g: float, a: float, dt: float) -> void:
		_schulter(q, .012 + .01 * sin(_t * 1.35), .10 * beuge); var sch: Vector3 = P[bi["upperarm_" + q]]; var sw := cos(a) * (-1.0 if q == "l" else 1.0); var k := kl if q == "l" else kr
		var z := Vector3(sg * lerpf(.075, .055, g), -.525 + .02 * g + .03 * g * absf(sw), -.03 - .20 * g * sw - .03 * g + .46 * sin(minf(beuge, 1.4)))          # vorgebeugt haengt der Arm neben dem Bein und nicht durch den Tisch
		var vo := Vector3(-sg * .05, -1.0, -.14 - .40 * g * sw); var qu := Vector3(sg * .25, -.1, 1.0); var po := Vector3(sg * .5, 0, 1.0); var gr := "umarmung"
		if nummer and q == "r" and stand == S.ZURUECK: k = 1.0
		_setze_arm(q, sch, z, vo, qu, po, "umarmung" if k > .3 else gr, dt, 22.0 if g > .5 else 8.0); if k <= .001: return
		var o: Dictionary = _hz[q]; var Z: Vector3; var D: Vector3; var N: Vector3; var W := Vector3(sg * .55, -.9, .65)
		if nummer and q == "r":
			var t := hand_z; var hz := Transform3D(Basis(Vector3(-.30, .12, -.95).normalized(), Vector3(.05, -1.0, -.14).normalized(), Vector3.ZERO), Vector3(.20, 1.02 * _gr() + .008 * g * cos(2.0 * a), -.27)); var h := hand_heim if stand == S.NUMMER else 1.0
			Z = t.origin.lerp(hz.origin, h) + Vector3(0, .05 * sin(PI * h), 0); D = t.basis.x.normalized().slerp(hz.basis.x, h); N = Vector3.ZERO; var Q := t.basis.y.normalized().lerp(hz.basis.y, h); W = Vector3(.7, -.9, .5)
			_hand(q, (sch + o.z).lerp(Z, k), (o.v as Vector3).slerp(D, k), (o.q as Vector3).lerp(Q, k), (o.p as Vector3).lerp(W, k)); _fing_ist[q].ziel = "umarmung" if stand == S.NUMMER and zt < .5 else "aufsteller"; fehl[q] = _griff(q).origin.distance_to(Z) if k > .98 else 0.0; return
		var gt := _am_tablett(sg); Z = gt[0]; D = gt[1]; var Q2: Vector3 = gt[2]
		_hand(q, (sch + o.z).lerp(Z, k), (o.v as Vector3).slerp(D, k), (o.q as Vector3).lerp(Q2, k), (o.p as Vector3).lerp(W, k)); _fing_ist[q].ziel = "tablett"; fehl[q] = _griff(q).origin.distance_to(Z) if k > .98 else 0.0
	## Wo die Hand am Tablett liegt: [Handmitte, Richtung der Finger, quer]. Beim Tragen darunter, am Tisch am Rand
	func _am_tablett(sg: float) -> Array:
		var T: Transform3D = halt if halt_welt == null or tab else global_transform.affine_inverse() * (halt_welt as Transform3D); var fern := smoothstep(.62, 1.0, -T.origin.z); var u := Vector3(sg * cos(fern * 1.05), 0, sin(fern * 1.05)); var ut := T.basis.inverse() * u; var r := minf(.206 / maxf(absf(ut.x), .001), .151 / maxf(absf(ut.z), .001))
		var unten := T.origin + u * (r - .046) + Vector3(0, -.006, .02); var rand := T.origin + u * (r + .006) + Vector3(0, .042, .012); var Z := unten.lerp(rand, tisch_k)
		var D := Vector3(-sg * .30, -.12, -.95).lerp(Vector3(-sg * lerpf(.12, .55, fern), -.10, -.98), tisch_k).normalized(); var N := Vector3(-sg * .42, .90, .03).lerp(Vector3(-sg * lerpf(.98, .25, fern), -.12, -.75 * fern), tisch_k); var Q2 := D.cross(N) * (1.0 if sg < 0.0 else -1.0)
		return [Z, D, Q2]
	## Um wie viel der Arm zu kurz ist (m)
	func _fehlt() -> float:
		var m := 0.0
		for q: String in ["l", "r"]:
			var gt := _am_tablett(-1.0 if q == "l" else 1.0); var D: Vector3 = gt[1]; var Q: Vector3 = gt[2]; Q = (Q - D * Q.dot(D)).normalized(); var fl := D.cross(Q) * (-1.0 if q == "l" else 1.0); var o: int = bi["upperarm_" + q]; var u: int = bi["lowerarm_" + q]; var h: int = bi["hand_" + q]
			m = maxf(m, ((gt[0] as Vector3) - D * .082 - fl * .030).distance_to(P[o]) - .985 * (rh[o].distance_to(rh[u]) + rh[u].distance_to(rh[h])))
		return m
	var beuge_ist := 0.0
	var fehl := {l = 0.0, r = 0.0}          ## wie weit die Hand von dem weg ist, was sie halten soll (m)
	func _dinge() -> void: if nummer and nummer.get_parent() == skel: nummer.transform = _griff("r") * _nr_x
	func nimm_nummer() -> void: var g := griff_n.global_transform; _nr_x = g.affine_inverse() * nummer.global_transform; nummer.reparent(skel, true)
	## Bahn fuers Abstellen: erst dorthin, wo sie gut hinkommt, dann schieben und zurechtdrehen
	func plane(welt: Transform3D, voll: bool) -> void:
		var z := global_transform.affine_inverse() * welt; var gier := z.basis.get_euler().y; _wende = 0.0; if absf(gier) > PI * .5 + .02: _wende = PI
		var f := z.origin; var nah := Vector3(clampf(f.x, -.10, .10), f.y, maxf(f.z, -.60)); if voll: nah = f
		h0 = halt; _bahn = [halt.origin, nah, f, wrapf(gier - _dreh_ist(), -PI, PI), _dreh_ist()]; if absf(_bahn[3]) > PI * .5 + .02: _bahn[3] = wrapf(_bahn[3] + PI, -PI, PI); ziel_tab = welt * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) if false else welt
		reichweite(Vector3(f.x, 1.0, f.z + .17))
	func _dreh_ist() -> float: return halt.basis.get_euler().y
	func reichweite(o: Vector3) -> void: var w := Vector2(o.x, o.z).length(); b0 = clampf(.12 + (w - .24) * 1.45, .12, 1.05); v0 = clampf((w - .66) * 2.4, 0.0, 1.0)
	func ab_bahn(u: float) -> Transform3D:
		var a := smoothstep(0.0, .44, u); var d := smoothstep(.44, .94, u); var p: Vector3 = (_bahn[0] as Vector3).lerp(_bahn[1], a); p.y = lerpf(_bahn[0].y, _bahn[1].y, a * a * (3.0 - 2.0 * a)) + .03 * sin(PI * a) * (1.0 - a); p = p.lerp(_bahn[2], d); return Transform3D(Basis(Vector3.UP, float(_bahn[4]) + float(_bahn[3]) * smoothstep(.40, .92, u)), p)

# ================================================================ Sprechblase
class Blase extends CanvasLayer:
	var _wer: Node3D; var _t := 0.0; var _f: Control; var _text := ""; var _gr := 20
	const Stil := preload("res://scripts/ui/stil.gd")
	func _init() -> void: layer = 4; _f = Control.new(); _f.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_f); _f.draw.connect(_malen)
	func zeige(wer: Node3D, text: String, sek: float) -> void: _wer = wer; _text = text; _t = sek; visible = true
	func _process(dt: float) -> void:
		if _t <= 0.0: return
		_t -= dt; var c := get_viewport().get_camera_3d(); if _t <= 0.0 or not is_instance_valid(_wer) or c == null: visible = false; return
		var o := _wer.global_position + Vector3(0, 1.86, 0); visible = not c.is_position_behind(o); if visible: _f.position = c.unproject_position(o); _f.modulate.a = clampf(minf(_t / .18, 1.0), 0.0, 1.0); _f.queue_redraw()
	func _malen() -> void:
		var g := maxi(15, roundi(get_viewport().get_visible_rect().size.y / 1080.0 * 25.0)); var f := Stil.satz(); var b := f.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, g); var r := g * .62; var w := b.x + r * 2.0; var h := g * 1.95; var x := -w * .32; var y := -h - g * .7
		_f.draw_colored_polygon(PackedVector2Array([Vector2(x + h * Stil.SCHRAEGE, y), Vector2(x + w + h * Stil.SCHRAEGE, y), Vector2(x + w, y + h), Vector2(g * .55, y + h), Vector2(0, 0), Vector2(0, y + h), Vector2(x, y + h)]), Stil.PAPIER)
		_f.draw_string(f, Vector2(x + r + h * .1, y + h * .5 + g * .34), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, g, Stil.RUSS)
