extends "res://scripts/life/freund_figur.gd"
## EIN BEAMTER, gefuehrt von den echten Aufnahmen (bike/werk_gang.gd) statt vom eigenen Gang in police_beamter.gd. Fuer Kontrolle und Festnahme (polizei_szene.gd) und fuer Mitspieler, die zuschauen (police_teilen.gd).
##   nimm(beamter, Gangart.new()) macht neu(beamter) · raus(ort, gier) steigt aus dem Wagen · lauf([Orte], m/s, gier am Ende) · da() · neben(wer, seite) geht im gleichen Schritt neben ihm
##   pose("koppel"|"block"|"stift"|"gruss"|"reicht"|"lampe") Haende · h (polizei_haende.gd) einzeln · rein(rolle, ort im Wagen) setzt sich, danach ist zustand "auto" und die Figur gehoert wieder police_optik.gd
const Haende := preload("res://scripts/life/polizei_haende.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
class Gangart extends "res://scripts/bike/werk_gang.gd":
	var aufrecht := true          ## Gruss, Block, Papiere: der Koerper dreht und neigt sich nicht zu jeder Hand hin
	func _lehnen(dt: float) -> void:
		if not aufrecht: super(dt); return
		var alt := greif; greif = {}; super(dt); greif = alt
var h: RefCounted; var zustand := "auto"; var pfad: Array[Vector3] = []; var ende := NAN; var nacht := false
var _zt := 0.0; var _rolle := ""; var _sitz := Transform3D(); var _wer: Node3D = null; var _seite := 1.0; var _dazu := 0.0; var _strahler: SpotLight3D; var _stab: MeshInstance3D; var _leuchtet := Vector3.INF; var _u := 0.0
func neu(beamter: Node3D) -> void:
	nimm(beamter, Gangart.new()); h = Haende.new(g); top_level = true; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; g.tritt = _tritt
func _tritt(p: Vector3, laut: float) -> void: if DisplayServer.get_name() != "headless" and laut > .12: Sfx.go("schritt_hart", p, lerpf(-15.0, -5.0, clampf(laut, 0.0, 1.0)), randf_range(.86, .98))
func draussen() -> bool: return zustand == "frei"
func im_auto() -> bool: return zustand == "auto"

# ================================================================ Aus- und einsteigen
## Aus der Sitzhaltung heraus: erst gebueckt durch die Tuer, dann aufrichten
func raus(p: Vector3, gi: float) -> void:
	_wer = null
	var alt: Transform3D = r.global_transform; r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; p.y = boden(p); global_position = p; gier = gi; ziel = Vector3.INF; pfad.clear(); _v = 0.0; ende = NAN; r.set("_sitzt", false); r.tu("stehen")
	g.an(r, p, gi); g.merke(alt, 1.0); g._hock = .95; g.hocke = .95; g.beuge = .42; zustand = "raus"; _zt = 0.0
## Schon draussen (Kontrollstelle, Beamter stand schon da): ohne Aussteigen uebernehmen
func hier() -> void:
	var alt: Transform3D = r.global_transform; r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; global_position = alt.origin; gier = alt.basis.get_euler().y; ziel = Vector3.INF; pfad.clear(); _v = 0.0; ende = NAN; r.tu("stehen"); g.an(r, alt.origin, gier, true); g.merke(alt, .4); zustand = "frei"
func setze(p: Vector3, gi: float) -> void:
	_wer = null
	p.y = boden(p); r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; r.set("_sitzt", false); r.tu("stehen"); pfad.clear(); ende = NAN; stelle(p, gi); zustand = "frei"; h.a.clear(); g.greif = {}; g.beuge = 0.0; g.hocke = 0.0; g.knie = 0.0
## Hinsetzen. sitz = Platz im Wagen (Rahmen des Wagens), eltern = Wagen
func rein(rolle: String, sitz: Transform3D) -> void: _wer = null; _rolle = rolle; _sitz = sitz; zustand = "rein"; _zt = 0.0; h.alle_weg(.25); leuchte(Vector3.INF); g.beuge = .45; g.hocke = .9; g.knie = 0.0; ziel = Vector3.INF; pfad.clear(); schau_weg()
func sofort_rein(rolle: String, sitz: Transform3D) -> void: _wer = null; _rolle = rolle; _sitz = sitz; _im_sitz(0.0)
func _im_sitz(sek: float) -> void:
	var alt: Transform3D = g.lage(); h._leeren(); leuchte(Vector3.INF); g.greif = {}; g.beuge = 0.0; g.hocke = 0.0; g.knie = 0.0; g.kk = 0.0; g.aus(); g.r = null; r.sitze(_rolle); r.transform = _sitz; if sek > 0.0: r.merke(alt, sek)
	r.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT; r.reset_physics_interpolation(); zustand = "auto"

# ================================================================ Gehen
func lauf(p: Array, m_s := 1.6, am_ende := NAN) -> void:
	_wer = null; pfad.clear(); for q: Vector3 in p: pfad.append(q)
	ende = am_ende; tempo = m_s; if pfad.size(): geh(pfad.pop_front(), m_s)
	elif not is_nan(ende): dreh(ende)
func da() -> bool: return zustand == "frei" and ziel == Vector3.INF and pfad.is_empty() and _v < .08
func rest() -> float:
	var s := 0.0; var p := global_position; for q: Vector3 in ([ziel] if ziel != Vector3.INF else []) + pfad: s += p.distance_to(q); p = q
	return s
func neben(wer: Node3D, seite := 1.0) -> void: _wer = wer; _seite = seite; _dazu = 0.0; ziel = Vector3.INF; pfad.clear()
func allein() -> void: _wer = null
func sieh_zu(p: Vector3) -> void: dreh(atan2(-(p.x - global_position.x), -(p.z - global_position.z)))

# ================================================================ Haende
const KOPPEL := {l = [Vector3(-.135, -.345, -.175), Vector3(.72, -.42, -.42), Vector3(.1, -.75, .55), "umarmung", Vector3(-1.0, -.1, .55)]}
const BLOCK := {l = [Vector3(-.045, -.215, -.345), Vector3(.62, .16, -.75), Vector3(.55, -.45, .42), "handy", Vector3(-.75, -1.0, .15)], r = [Vector3(.055, -.140, -.375), Vector3(-.62, -.42, -.55), Vector3(.35, -.75, .4), "handy", Vector3(1.0, -.75, .1)]}
func _an_brust(q: Array) -> Transform3D: return Haende.lage((r.P[r.bi.spine_03] as Vector3) + (q[0] as Vector3), q[1], q[2])
func pose(n: String, sek := .5) -> void:
	match n:
		"koppel": h.zu("l", _an_brust(KOPPEL.l), sek, KOPPEL.l[3], KOPPEL.l[4]); if h.hat("r"): h.weg("r", sek)
		"block": h.zu("l", _an_brust(BLOCK.l), sek, "handy", BLOCK.l[4]); h.zu("r", func() -> Transform3D: var x := _an_brust(BLOCK.r); x.origin += Vector3(.012 * sin(_u * 9.0) + .02 * sin(_u * 1.6), .004 * sin(_u * 17.0), .008 * sin(_u * 11.0)); return g.lage() * x, sek, "handy", BLOCK.r[4])
		"gruss": h.zu("r", Haende.lage((r.P[r.bi.head] as Vector3) + Vector3(.115, .135, -.115), Vector3(-.78, .50, -.12), Vector3(.45, -.35, .75)), sek, "offen", Vector3(1.0, -.1, .1))
		"haengt": h.alle_weg(sek)
## Taschenlampe in der rechten Hand, ueber der Schulter wie bei Beamten ueblich. p = wohin sie leuchtet (Weltort), INF = weg
func leuchte(p: Vector3) -> void:
	if p == Vector3.INF:
		if _leuchtet != Vector3.INF and h.hat("r"): h.weg("r", .4)
		_leuchtet = p; if _strahler: _strahler.visible = false; _stab.visible = false
		return
	if _strahler == null:
		_stab = MeshInstance3D.new(); var z := CylinderMesh.new(); z.top_radius = .021; z.bottom_radius = .014; z.height = .17; z.radial_segments = 14; _stab.mesh = z; var m := StandardMaterial3D.new(); m.albedo_color = Color(.02, .02, .022); m.roughness = .4; m.metallic = .6; _stab.material_override = m; add_child(_stab)
		_strahler = SpotLight3D.new(); _strahler.spot_range = 9.0; _strahler.spot_angle = 17.0; _strahler.spot_attenuation = .7; _strahler.light_energy = 5.5; _strahler.light_color = Color(.94, .97, 1.0); _strahler.shadow_enabled = false; add_child(_strahler)
		for q: Node3D in [_stab, _strahler]: q.top_level = true
	if _leuchtet == Vector3.INF: h.zu("r", func() -> Transform3D: var x: Transform3D = g.lage(); var o: Vector3 = x * Vector3(.23, 1.52, -.17); var hin := (_leuchtet - o).normalized(); return Haende.lage(o, x.basis * Vector3(-.25, .85, .2), hin), .5, "faust", Vector3(.7, -.8, .1))
	_leuchtet = p
func _lampe_takt() -> void:
	var an: bool = _leuchtet != Vector3.INF and h.a.has("r") and float(h.a.r.k) > .6 and zustand == "frei"
	if _strahler == null: return
	_strahler.visible = an; _stab.visible = an; if not an: return
	var x: Transform3D = g.hand_welt("r"); var v := x.basis.y; _stab.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, v)), x.origin + v * .03); _strahler.global_transform = Transform3D(Basis.looking_at(v, Vector3.UP if absf(v.y) < .97 else Vector3.FORWARD), x.origin + v * .125)

# ================================================================ Je Bild
func takt(dt: float) -> void:
	if zustand == "auto" or r == null or r.skel == null or not is_inside_tree(): return
	_zt += dt; _u += dt; r.set("_sitz", maxf(0.0, float(r.get("_sitz")) - dt * 1.6) if zustand != "rein" else 0.0)
	match zustand:
		"raus":
			if _zt > .55: g.hocke = 0.0; g.beuge = 0.0
			if _zt > 1.0: zustand = "frei"; if pfad.size() and ziel == Vector3.INF: geh(pfad.pop_front(), tempo)
		"rein": if _zt > .42: _im_sitz(.65); return
	h.takt(dt)
	if is_instance_valid(_wer): _mitgehen(dt); return
	if zustand == "raus": var z := ziel; ziel = Vector3.INF; super(dt); ziel = z
	else:
		if ziel != Vector3.INF and pfad.size() and Vector2(ziel.x - global_position.x, ziel.z - global_position.z).length() < .30 + tempo * .18: geh(pfad.pop_front(), tempo)
		super(dt); if ziel == Vector3.INF and pfad.is_empty() and not is_nan(ende): dreh(ende); ende = NAN
	_lampe_takt()
## Laeuft einer Stelle nach, die ueber das Netz kommt (polizei_zuschauer.gd): p, Gier und Tempo sind bis zu 0,2 s alt, dazwischen geht er im selben Tempo weiter
func folge(p: Vector3, gi: float, m_s: float, dt: float) -> void:
	if zustand != "frei": takt(dt); return
	_zt += dt; _u += dt; r.set("_sitz", maxf(0.0, float(r.get("_sitz")) - dt * 1.6)); h.takt(dt); var alt := global_position; var vor := Basis(Vector3.UP, gi) * Vector3.FORWARD; var z := p + vor * m_s * .1; var n := alt + vor * m_s * dt; n = n.lerp(z, 1.0 - exp(-dt * 4.0)) if m_s > .1 else alt.lerp(z, 1.0 - exp(-dt * 6.0)); n.y = lerpf(alt.y, boden(n), 1.0 - exp(-dt * 14.0)); global_position = n; gier = lerp_angle(gier, gi, 1.0 - exp(-dt * 8.0))
	_v = lerpf(_v, clampf(Vector2(n.x - alt.x, n.z - alt.z).length() / maxf(dt, .001), 0.0, 3.4), 1.0 - exp(-dt * 10.0)); g.ort = n; g.gier = gier; g.v = _v if _v > .05 else 0.0; _gesten(dt); g.bild(dt); _lampe_takt()
## Im gleichen Schritt neben dem Spieler: der Takt der Beine kommt von ihm, darum treten beide zusammen auf
func _mitgehen(dt: float) -> void:
	var gg: RefCounted = _wer.get("gang"); var gi: float = _wer.gier; var q := Basis(Vector3.UP, gi); var p: Vector3 = _wer.global_position + q * Vector3(_seite * .56, 0, .16); _dazu = minf(_dazu + dt * 1.6, 1.0); var alt := global_position; var neu_ := alt.lerp(p, 1.0 - exp(-dt * lerpf(4.0, 16.0, _dazu)))
	neu_.y = lerpf(alt.y, boden(neu_), 1.0 - exp(-dt * 14.0)); global_position = neu_; gier = lerp_angle(gier, gi, 1.0 - exp(-dt * 8.0)); _v = lerpf(_v, clampf((neu_ - alt).dot(Basis(Vector3.UP, gier) * Vector3.FORWARD) / maxf(dt, .001), 0.0, 3.0), 1.0 - exp(-dt * 10.0)); g.ort = neu_; g.gier = gier; g.v = _v
	if gg != null and _v > .5 and _dazu >= 1.0: g._ph = lerp_angle(float(g._ph) * TAU, float(gg._ph) * TAU, 1.0 - exp(-dt * 3.0)) / TAU
	_gesten(dt); g.bild(dt); _lampe_takt()
