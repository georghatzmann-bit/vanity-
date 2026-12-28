extends "res://scripts/life/freund.gd"
## NAJIB. Steht nachts (21 bis 5 Uhr) hinter dem Drive-in zwischen den Baeumen: Transporter, Klapptisch, Lampe. Verkauft Boeller und Teile ohne Zulassung (shop/markt_waren.gd, ui/schwarzmarkt.gd).
## Platz: shop/schwarzmarkt.gd · Auslage: shop/markt_auslage.gd. Kein Punkt auf der Karte; Maxi und Mert erzaehlen von ihm.
## Er kommt und geht nur, wenn keiner in der Naehe ist: Nichts taucht vor den Augen auf. Alles hier rechnet jeder Rechner fuer sich, ausser was er sagt (kern.sag). Die Ware hat jeder Spieler selbst, darum gibt es keine eigenen Netznachrichten.
##   zeig(haltung)   "lehnen" | "zaehlen" | "schauen" | "reden" festhalten (Pruefstand), "" = wieder von selbst · verkauft(ware) von der Oberflaeche · offen() darf man kaufen
const Platz := preload("res://scripts/shop/schwarzmarkt.gd")
const Auslage := preload("res://scripts/shop/markt_auslage.gd")
const Waren := preload("res://scripts/shop/markt_waren.gd")
const Werk := preload("res://scripts/bike/werk_gang.gd")
const Boeller := preload("res://scripts/shop/boeller.gd")
const FREI := 90.0                                       ## so weit muss jeder weg sein, bevor er kommt oder geht
const FARBEN := {art = "boss", helm_art = "ohne"}
const STEHT := Vector2(-6.74, -.34); const LEHNT := Vector2(-6.70, -.32); const KISTE := Vector2(-7.02, -1.20)       ## im Rahmen des Platzes
const TISCH := .735; const KANTE := -6.035
const HOCKT := .845                                      ## m ueber dem Boden: so hoch sind die Hueftgelenke, wenn das Gesaess an der Tischkante ruht
const TIEF := .105                                       ## m von den Hueftgelenken bis zur Kante. Die Fuesse bleiben bei LEHNT stehen, also ein gutes Stueck davor: so sind die Beine fast gestreckt
const NEIGT := .14                                       ## rad, so weit lehnt er sich zurueck
## Gang fuer den Tisch: Die Fuesse stehen, das Becken geht nach hinten an die Kante. lehnt 0..1 · huefte = Mitte zwischen den Hueftgelenken in der Welt, wenn er ganz angelehnt ist
class Anlehnen extends "res://scripts/bike/zufuss_gang.gd":
	var lehnt := 0.0; var huefte := Vector3.ZERO
	func _haende(dt: float) -> void:
		if lehnt > .001: _anlehnen(lehnt)
		super(dt)
	func _anlehnen(e: float) -> void:
		var L: Array[Quaternion] = r.L; var bi: Dictionary = r.bi; var off: Vector3 = r._hip_off; var f := {}; for s: String in S: f[s] = [r.P[bi["foot_" + s]], r.R[bi["foot_" + s]], (r.P[bi["calf_" + s]] as Vector3) - ((r.P[bi["thigh_" + s]] as Vector3) + (r.P[bi["foot_" + s]] as Vector3)) * .5]
		var q0: Quaternion = r.R[0]; var h := ((r.P[0] as Vector3) + q0 * off).lerp(lage().affine_inverse() * huefte, e); L[0] = Quaternion(Vector3.RIGHT, NEIGT * e) * q0; r.wurzel = h - L[0] * off - r.rh[0]
		var ge := Quaternion(Vector3.RIGHT, -NEIGT * .45 * e); L[bi.neck_01] = ge * (L[bi.neck_01] as Quaternion); L[bi.head] = ge * (L[bi.head] as Quaternion); r._fk()          # der Kopf bleibt gerade
		for s: String in S:
			var th: int = bi["thigh_" + s]; var p: Vector3 = f[s][0]; var a: Vector3 = r.P[th]; var lg: Vector2 = r.laenge["thigh_" + s]; var d := p - a; var lm := (lg.x + lg.y) * .999; if d.length() > lm: p = a + d.normalized() * lm
			var pol: Vector3 = f[s][2]; pol = pol.normalized().lerp(Vector3(-.12 if s == "l" else .12, .35, -1), e); r._ik(th, bi["calf_" + s], bi["foot_" + s], p, pol.normalized(), r.rn["thigh_" + s], lg); r._setz(bi["foot_" + s], f[s][1])
		r._fk()
const S := {
	neu = ["Kennen wir uns? Egal. Schau dich um.", "Wer hat dich geschickt? Mert? Dachte ich mir.", "Na, verlaufen? Nein? Gut. Ich bin Najib."],
	hallo = ["Na, du schon wieder.", "Da ist er ja. Was darf's sein?", "Schau, was heute da ist.", "Pssst. Komm her.", "Heute sind gute Sachen dabei.", "Alles frisch. Also, fast alles.", "Ey, schön dich zu sehen. Hast du Geld dabei?", "Ich hab nichts gesehen, du hast nichts gesehen. Was brauchst du?", "Preise sind heute besser als im Laden. Wie immer.", "Komm ran, ich beiß nicht."],
	motor = ["Mach den Motor aus, Mann. Muss ja nicht jeder hören.", "Leise! Willst du, dass das ganze Drive-in kommt?", "Lauter geht's nicht, oder?"],
	allein = ["Zwanzig, vierzig, sechzig ... mist, verzählt.", "Wo bleibt der denn ...", "Kalt heute.", "Ich riech die Pommes bis hier. Folter.", "War da was? Nee.", "Noch eine Stunde, dann Burger.", "Hundert, hundertzwanzig ... läuft."],
	labern = ["Der 50er? Einmal zünden, dann rennen. Nicht gehen. Rennen.", "Am besten auf dem leeren Edeka-Parkplatz. Da stört's keinen.", "Zugelassen? Klar. Von mir.", "Rechnung? Der war gut.", "Umtausch gibt's nicht. Ich bin ja kein Kaufhaus.", "Maxi wollte Raten zahlen. Raten! Bei mir!", "Mert hat gefragt, ob ich schnellen Strom hab. Der Typ ist nicht normal.",
		"Fabian kauft bei mir nie was. Der Hund mag meine Böller nicht.", "Wenn die Streife fragt: Ich verkauf Kirschkuchen.", "Tagsüber schlaf ich. Du nicht?", "Hol dir Handschuhe. Oder kauf welche. Bei mir. Hab ich aber nicht."],
	boeller = ["Viel Spaß. Und Abstand halten.", "Weit weg von Leuten, ja?", "Nicht in der Hand halten. Ich mein's ernst.", "Sag keinem, woher.", "Such dir einen leeren Platz. Und dann Beine in die Hand."],
	gross = ["Der ist kein Spielzeug. Anzünden und weg da.", "Das ist der einzige heute. Mach was draus.", "Den hört man bis Leonberg. Renn, Junge.", "Wenn der hochgeht, will ich nicht daneben stehen."],
	teil = ["Gutes Teil. Eintragen musst du selber.", "Bau's ein und fahr vorsichtig an der Streife vorbei.", "Passt. Hab ich ausgemessen. Mit den Augen.", "Beste Ware. Frag nicht, woher.", "Damit zieht er. Aber sag nicht, dass du's von mir hast."],
	pleite = ["Ohne Geld kein Böller. Ist wie im Kino.", "Komm wieder, wenn du flüssig bist.", "Anschreiben? Bei mir? Haha."],
	tschuess = ["Bis morgen Nacht.", "Mach's gut. Und leise.", "Du warst nie hier.", "Grüß Mert. Der schuldet mir noch was.", "Fahr vorsichtig."],
	knall = ["Ey! Doch nicht hier!", "Alter, willst du mich verraten?", "Woanders! Ganz weit woanders!"],
	zu = ["Feierabend. Morgen Nacht wieder.", "Es wird hell. Ich bin quasi schon weg.", "Ich pack ein. Komm heute Nacht wieder."],
	streife = ["Da steht eine Streife. Benimm dich normal.", "Polizei. Ich verkauf hier Kuchen, klar?", "Pssst. Streife. Wir zählen einfach Sterne."]}
const POST := ["Kam gerade was Neues rein. Du weißt wo.", "Heute liegt was für dein Moped da. Hinten, wie immer.", "Bin heute Nacht wieder da. Bring Geld mit."]
var figur: Node3D; var platz: Node3D; var auslage: Node3D
var _da := false; var _pos := ""; var _pt := 0.0; var _pd := 0.0; var _fest := ""; var _u := 0.0; var _neig := 0.0; var _lk := 0.0; var _zk := 0.0; var _ph := 0.0; var _blick := Vector3.INF; var _bt := 0.0
var _hier := false; var _gegruesst := -999.0; var _red := 0.0; var _t := 0.0; var _bund: MeshInstance3D; var _stapel: MeshInstance3D; var _schein: MeshInstance3D; var _hk: Node3D; var _angst := 0.0; var _hz := false; var _offen := false; var _kunde := false; var _nt := 5.0; var _blau := -999.0

func bereit() -> void: saetze = S; kern.knall.connect(_knall); _pos = "lehnen"
func ort() -> Vector3: return figur.global_position if is_instance_valid(figur) else _mitte()
func _mitte() -> Vector3: return Vector3(Platz.ORT.x, 55.1, Platz.ORT.y)
func offen() -> bool: return geladen and is_instance_valid(figur) and Waren.ist_nacht()
func _keiner(m: float) -> bool:
	for p: Vector3 in kern.spieler().values(): if Vector2(p.x - Platz.ORT.x, p.z - Platz.ORT.y).length() < m: return false
	return true
func da() -> bool:
	var soll := Waren.ist_nacht(); if soll != _da and (_keiner(FREI) or kern.auch_im_menue): _da = soll
	return _da
func laden() -> void: platz = Platz.new(); add_child(platz); platz.laden(Game.world)
func entladen() -> void:
	if is_instance_valid(_hk): kern.hilfe("", _hk, Callable())
	if is_instance_valid(platz): platz.weg(); platz.queue_free()
	for n: Node in [figur, auslage, _hk]: if is_instance_valid(n): n.queue_free()
	platz = null; figur = null; auslage = null; _hk = null; _bund = null; _hz = false; _hier = false
func aufraeumen() -> void: _da = false; _gegruesst = -999.0; _hier = false; _red = 0.0

# ------------------------------------------------------------------ Aufbau
func _bauen() -> void:
	figur = kern.figur("Najib", FARBEN, self); figur.add_to_group("kein_boeller"); figur.nimm(figur.r, Anlehnen.new()); figur.stelle(_p(LEHNT), Platz.blick(Vector2(-1, 0))); _stoffe()
	_hk = Node3D.new(); add_child(_hk); _hk.global_position = _p(Vector2(-6.80, -.95)); kern.hilfe("Najib fragen, was er hat", _hk, _oeffne, 2.1)
	_bund = _scheine(14); _stapel = _scheine(9); _schein = _scheine(1); for m: MeshInstance3D in [_bund, _stapel, _schein]: add_child(m); m.top_level = true; m.visible = false
	_pos = "lehnen"; _pt = 0.0; _pd = 14.0; _lk = 1.0; _neig = 1.0
func _p(q: Vector2) -> Vector3: return Platz.welt3(q, _boden(q))
func _boden(q: Vector2) -> float:
	var h: float = platz.punkte.get("boden", 55.1) if is_instance_valid(platz) else 55.1; var w := Platz.welt(q); if not is_inside_tree(): return h
	var a := PhysicsRayQueryParameters3D.create(Vector3(w.x, h + .4, w.y), Vector3(w.x, h - .8, w.y), 3); var t := get_world_3d().direct_space_state.intersect_ray(a); return t.position.y if not t.is_empty() else h
## Baumwolle statt Nylon, dunkle kurze Haare (Werte aus der Vorarbeit)
func _stoffe() -> void:
	var m: Dictionary = figur.r.mats; if m.get("jacke") is ShaderMaterial:
		m.jacke.set_shader_parameter("tex_f", load("res://assets/models/figuren/tex/detail_denim.png")); m.jacke.set_shader_parameter("kachel", Vector2(8.0, 8.0))
		for k: Array in [["fein", .7], ["fein_farbe", .8], ["glanz", .10], ["lack", 0.0], ["flaum", .22], ["falten", 1.0]]: m.jacke.set_shader_parameter(k[0], k[1])
	for k: Array in [["jacke", Color(.36, .375, .30), Vector3(.80, .80, .88), .0168], ["hose", Color(.235, .265, .335), Vector3(.74, .78, .91), .0140]]:      # Olivgruen und dunkle Jeans: ganz in Schwarz sah man nachts nur einen Umriss
		if m.get(k[0]) is ShaderMaterial: m[k[0]].set_shader_parameter("farbe", k[1]); m[k[0]].set_shader_parameter("grund", k[2]); m[k[0]].set_shader_parameter("grund_hell", k[3]); m[k[0]].set_shader_parameter("farbe_glatt", .75)
	if m.get("haar") is ShaderMaterial: m.haar.set_shader_parameter("wurzel", Color(.030, .022, .017)); m.haar.set_shader_parameter("spitze", Color(.075, .054, .041)); m.haar.set_shader_parameter("kurz", 1.0)
	if m.get("brauen") is StandardMaterial3D: m.brauen.albedo_color = Color(.036, .026, .021)
## Geldscheine ohne Aufdruck, nur Farbe und ein heller Streifen: liegen in XZ, lang in Z
const RUECK := Vector3(0, -.514, -.857)               ## Rueckseite: er haelt das Geld zu sich, von vorn faengt sie so das Licht von oben
static func _scheine(n: int) -> MeshInstance3D:
	var t := SurfaceTool.new(); t.begin(Mesh.PRIMITIVE_TRIANGLES); t.set_normal(Vector3.UP); var F := [Color(.56, .66, .57), Color(.74, .57, .47), Color(.54, .63, .75)]; var r := RandomNumberGenerator.new(); r.seed = n
	for i in n:
		var y := i * .0009; var a := r.randfn(0, .035); var b := Basis(Vector3.UP, a); var o := Vector3(r.randfn(0, .0016), y, r.randfn(0, .0022)); var f: Color = F[(i / 3) % 3]
		for s: Array in [[-.066, .030, f], [.030, .044, f.lightened(.45)], [.044, .066, f]]:
			var teile := 5; for k in teile:
				var z0 := lerpf(s[0], s[1], float(k) / teile); var z1 := lerpf(s[0], s[1], float(k + 1) / teile); var h0 := -z0 * z0 * 1.1; var h1 := -z1 * z1 * 1.1; t.set_color(s[2])
				var e := [Vector3(-.034, h0, z0), Vector3(.034, h0, z0), Vector3(.034, h1, z1), Vector3(-.034, h0, z0), Vector3(.034, h1, z1), Vector3(-.034, h1, z1)]
				t.set_normal(Vector3.UP); for v: Vector3 in e: t.add_vertex(b * v + o)
				t.set_normal(RUECK); for j in [0, 2, 1, 3, 5, 4]: t.add_vertex(b * (e[j] as Vector3) + o)
	var m := MeshInstance3D.new(); m.mesh = t.commit(); var st := StandardMaterial3D.new(); st.vertex_color_use_as_albedo = true; st.vertex_color_is_srgb = true; st.roughness = .8; m.material_override = st; m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; m.visibility_range_end = 25.0; return m          # ohne Schatten: die duennen Lagen wuerden sich sonst selbst schwarz machen

# ------------------------------------------------------------------ Jedes Bild
func takt(dt: float) -> void:
	_t += dt; _nebenbei(dt); if not geladen or not is_instance_valid(platz): return
	if not platz.takt(dt): return
	if auslage == null: auslage = Auslage.new(); add_child(auslage); auslage.bauen(_p(KISTE), Platz.blick(Vector2(.42, .91))); return
	if figur == null: _bauen(); return          # jedes in einem eigenen Bild, damit nichts ruckelt
	auslage.takt(dt); _wer_kommt(dt); _haltung(dt)
## Alle paar Sekunden: ab und zu eine Nachricht (hoechstens jede dritte Nacht, nie waehrend eines Auftrags), und er merkt, wenn eine Streife vorbeikommt
func _nebenbei(dt: float) -> void:
	_nt -= dt; if _nt > 0.0 or Game.in_menu: return
	_nt = 5.0; if not Waren.ist_nacht(): return
	if _hier and is_instance_valid(figur) and _t - _blau > 180.0:
		var L: Variant = Game.world.sys.get("life") if is_instance_valid(Game.world) else null; var pol: Variant = L.get("police") if is_instance_valid(L) else null
		if is_instance_valid(pol) and pol.get("wagen") is Array: for w: Variant in pol.wagen: if not w.fern and w.mitte().distance_to(Platz.ORT) < 75.0 and _t - _blau > 180.0: _blau = _t; _red = 5.0; _sage("streife", 3.2)
	var f := fach(); var n: int = Waren.nacht(); if not bool(f.get("getroffen", false)) or not _keiner(250.0) or not kern.frei(wer): return
	if not f.has("post_nacht"): f.post_nacht = n
	elif n < int(f.post_nacht): f.post_nacht = n
	elif n - int(f.post_nacht) >= 3 and randf() < .08: f.post_nacht = n; kern.handy(wer, POST.pick_random())
func lebt(dt: float) -> void: if geladen and figur: takt(dt)
func zeig(n: String) -> void: _fest = n; if n != "": _wechsel(n, 999.0)

func _wer_kommt(dt: float) -> void:
	_red = maxf(0.0, _red - dt); _angst = maxf(0.0, _angst - dt); var i: Node3D = Game.ich(); if not is_instance_valid(i): return
	var d := figur.global_position.distance_to(i.global_position); var war := _hier; _hier = d < (4.2 if not war else 6.5)
	if _hier and not war and _t - _gegruesst > 45.0 and _fest == "":
		_gegruesst = _t; var f := fach(); var neu := not bool(f.get("getroffen", false)); kern.kennt(wer); _red = 4.5
		if not Waren.ist_nacht(): _sage("zu")
		elif not Game.zu_fuss() and _laeuft(): _sage("motor")
		else: _sage("neu" if neu else "hallo", 3.4)
	elif not _hier and war and _kunde: _kunde = false; _sage("tschuess", 2.4)
	elif _hier and _red <= 0.0 and not _offen and _fest == "" and randf() < dt / 26.0: _red = 5.0; _sage("labern", 3.8)
	elif not _hier and d < 14.0 and _red <= 0.0 and _fest == "" and randf() < dt / 34.0: _red = 6.0; _sage("allein", 2.8)
func _sage(lage: String, sek := 3.0) -> void: if kern.da_und_nah(wer): kern.sag_hier(wer, kern.satz(wer, lage), sek)
func _laeuft() -> bool: var p: Node = Game.player; return is_instance_valid(p) and p.get("motor") != null and p.motor.running and not p.motor.aus and not p.motor.tot and not p.motor.elektro
func _knall(o: Vector3, _st: float, _w: String) -> void:
	if not geladen or figur == null or o.distance_to(figur.global_position) > 45.0: return
	_angst = 3.0; figur.geste("angst"); get_tree().create_timer(1.6, false).timeout.connect(func() -> void: if geladen and is_instance_valid(figur): _sage("knall", 2.6))

# ------------------------------------------------------------------ Kaufen
func _oeffne() -> void:
	if not offen(): _sage("zu"); return
	var u := get_tree().get_first_node_in_group("ui"); if u and u.has_method("oeffne"): _offen = true; _kunde = true; u.oeffne("schwarzmarkt", {najib = self})
func verkauft(w: Dictionary) -> void:
	_sage("teil" if str(w.art) == "teil" else "gross" if int(w.stufe) == 3 else "boeller", 3.4); _red = 5.0; if _fest == "": _wechsel("zaehlen", 4.2)
func pleite() -> void: if _red <= 1.0: _sage("pleite"); _red = 4.0

# ------------------------------------------------------------------ Haltung: lehnt am Tisch, schaut sich um, zaehlt Scheine, redet
func _wechsel(n: String, sek: float) -> void: _pos = n; _pt = 0.0; _pd = sek
func _haltung(dt: float) -> void:
	_pt += dt; var i: Node3D = Game.ich(); var nah := _hier and is_instance_valid(i)
	if _fest == "" and (_pt > _pd or nah and _pos != "reden" and _pos != "zaehlen" or not nah and _pos == "reden"):
		if nah: _wechsel("reden", 9999.0)
		else: var l := ["lehnen", "zaehlen", "schauen"]; l.erase(_pos); var n: String = l[randi() % l.size()]; _wechsel(n, {lehnen = 16.0, zaehlen = 11.0, schauen = 9.0}[n] * randf_range(.8, 1.3))
	var ziel := _p(LEHNT if _pos == "lehnen" else STEHT); var g: RefCounted = figur.g; var fp: Vector3 = figur.global_position; var w := Vector2(ziel.x - fp.x, ziel.z - fp.z).length()
	# Erst gerade hinstellen, dann einen kleinen Schritt gehen: rueckwaerts an den Tisch, vorwaerts wieder weg
	var weg_ := _lk + _neig > .03 and _pos != "lehnen"; if w > .02 and not weg_ and _zk < .05: var s := minf(w, dt * .42 * smoothstep(0.0, .3, _pt)); fp += Vector3(ziel.x - fp.x, 0, ziel.z - fp.z).normalized() * s; figur.global_position = fp
	var am := _pos == "lehnen" and w < .03; _neig = move_toward(_neig, 1.0 if am else 0.0, dt * .95); _lk = move_toward(_lk, 1.0 if am and _neig > .45 else 0.0, dt * 1.8)          # erst das Becken, dann die Haende: sonst reichen die Arme nicht bis zur Kante
	var zaehlt := _pos == "zaehlen" and w < .05 and _angst <= 0.0 and _lk <= .01 and _neig < .3; _zk = move_toward(_zk, 1.0 if zaehlt else 0.0, dt * 2.0)
	var soll := Platz.blick(Vector2(-1, -.12)); if _pos == "reden" or _pos == "zaehlen" and nah: var v := i.global_position - fp; soll = atan2(-v.x, -v.z)
	elif _pos == "zaehlen": soll = Platz.blick(Vector2(-.72, -.70))
	elif _pos == "schauen": soll = Platz.blick(Vector2(-.30, -.95) if fmod(_pt, 8.0) < 4.2 else Vector2(-.9, .42))
	if _neig > .12: soll = Platz.blick(Vector2(-1, -.12))          # solange er am Tisch lehnt, dreht er sich nicht
	figur.dreh(soll)
	# Wohin er schaut
	_bt -= dt; if _pos in ["reden", "zaehlen"] and nah and (_pos == "reden" or fmod(_pt, 2.6) < .9): _blick = i.global_position + Vector3.UP * (1.45 if Game.zu_fuss() else 1.25)
	elif _bt <= 0.0: _bt = randf_range(1.4, 3.6); var q: Vector2 = [Vector2(-9, -7), Vector2(-13, 3), Vector2(-7.5, -6), Vector2(-4, -8), Vector2(-16, -2)][randi() % 5]; _blick = Platz.welt3(q, fp.y + randf_range(.9, 1.9))
	if _pos == "zaehlen" and not (nah and fmod(_pt, 2.6) < .9): _blick = fp + Basis(Vector3.UP, figur.gier) * Vector3(0, 1.05, -.42)
	figur.schau(_blick); g.lehnt = smoothstep(0.0, 1.0, _neig); g.huefte = Platz.welt3(Vector2(KANTE - TIEF, LEHNT.y), float(platz.punkte.boden) + HOCKT); g.beuge = lerpf(g.beuge, .07 * _zk, 1.0 - exp(-dt * 6.0)); _haende(dt, g); figur.takt(dt); _nachher(g)
	if _pos == "reden" and _red > 0.0 and not figur.gestikuliert() and randf() < dt / 3.4: figur.geste(["schimpfen", "daumen", "lachen"][randi() % 3])

## Weltlage der Figur (Pruefstand). Das Anlehnen macht der Gang selbst, die Figur kippt nicht mehr im Ganzen
func _schief(g: RefCounted) -> Transform3D: return g.lage()
func _haende(dt: float, g: RefCounted) -> void:
	if _lk > .01:          # beide Haende auf der Tischkante hinter ihm
		var h := float(platz.punkte.boden) + TISCH; var k := smoothstep(0.0, 1.0, _lk)
		for s: String in ["l", "r"]:
			var y: float = LEHNT.y + (-.25 if s == "l" else .24); var o := Platz.welt3(Vector2(KANTE + .018, y), h + .016 + .06 * sin(PI * k) * (1.0 - k)); var fi := Platz.welt3(Vector2(1.0, -.35 if s == "l" else .35), 0.0) - Platz.welt3(Vector2.ZERO, 0.0)
			g.greif[s] = {x = Werk.griff(s, o, fi.normalized(), Vector3.DOWN), k = k, f = "locker", pol = Vector3(-.55 if s == "l" else .55, -.35, .75)}; _hz = true
	elif _zk > .01:
		var x: Transform3D = g.lage(); _ph += dt * 1.55 * (.8 + .4 * sin(_pt * .7)); var u := fmod(_ph, 1.0); var hin := smoothstep(.0, .30, u) * (1.0 - smoothstep(.46, .82, u)); var k := smoothstep(0.0, 1.0, _zk)
		var li := Vector3(-.055, 1.085, -.315); var re := Vector3(.115, 1.075, -.300).lerp(li + Vector3(.052, .030, -.028), hin) + Vector3(0, .018 * sin(PI * u), 0)
		g.greif.l = {x = Werk.griff("l", x * li, x.basis * Vector3(.42, .10, -.90), x.basis * Vector3(.35, .80, .45)), k = k, f = "handy", pol = Vector3(-.5, -.85, .15)}
		g.greif.r = {x = Werk.griff("r", x * re, x.basis * Vector3(-.62, .05, -.78), x.basis * Vector3(-.45, .62, .62)), k = k, f = "handy", pol = Vector3(.55, -.8, .2)}; _hz = true
	elif _hz: g.greif.erase("l"); g.greif.erase("r"); _hz = false
func _nachher(g: RefCounted) -> void:
	var an := _zk > .5; _bund.visible = an; _stapel.visible = an; _schein.visible = an and fmod(_ph, 1.0) > .42 and fmod(_ph, 1.0) < .86; if not an: return
	var L: Transform3D = g.hand_welt("l"); var R: Transform3D = g.hand_welt("r"); var x: Transform3D = g.lage()
	_bund.global_transform = Transform3D(x.basis * Basis(Vector3.RIGHT, .95), L.origin + x.basis * Vector3(.030, .022, -.020)); _stapel.global_transform = Transform3D(x.basis * Basis(Vector3.RIGHT, .95), R.origin + x.basis * Vector3(-.030, .020, -.018)); _schein.global_transform = Transform3D(x.basis * Basis(Vector3.RIGHT, .70), R.origin + x.basis * Vector3(-.045, .034, -.034))
