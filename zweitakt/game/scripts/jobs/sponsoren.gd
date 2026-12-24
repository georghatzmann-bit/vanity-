extends Node
## Sponsorvertraege: Aufkleber ans Moped, Geld pro Kilometer und pro Stunt.
##   angebote() -> [{id, name, text, farbe, km_lohn, stunt_lohn (pro 100 Punkte), tage, pflicht, geht, grund}] · unterschreiben(id) -> bool · kuendigen()
##   vertrag() -> {} oder {id, name, tage_rest, km, punkte_heute, pflicht, pflicht_ok, offen, verdient}
##   aufkleber(visual: Node3D)          klebt das aktuelle Logo an ein bike_visual (Garage, Menue) · logo(id) -> Texture2D
const W := preload("res://scripts/jobs/wirtschaft.gd")
## km/stunt = Anteil von RATE je Minute; pflicht: {punkte = Stuntpunkte pro Tag, km = Kilometer pro Tag, stuerze = hoechstens so viele am Tag}
const FIRMEN := {
	kolben = {name = "KOLBEN-KALLE", unter = "Zweiradteile", farbe = "#d8232a", farbe2 = "#ffffff", ruf = 1, km = .075, stunt = .05, tage = 3, pflicht = {km = 3.0}, text = "Einfach fahren, einfach Geld. Kalle zahlt für jeden Kilometer mit seinem Namen am Moped."},
	brezel = {name = "BREZEL-BLITZ", unter = "backt schneller", farbe = "#f2b84b", farbe2 = "#4a2408", ruf = 1, km = .10, stunt = .0, tage = 2, pflicht = {stuerze = 4}, text = "Unsere Kunden mögen heile Mopeds. Mehr als vier Stürze am Tag, und die Brezel rollt ohne dich."},
	limo = {name = "HECKENGÄU LIMO", unter = "sprudelt anders", farbe = "#19a05a", farbe2 = "#fff36b", ruf = 2, km = .05, stunt = .12, tage = 3, pflicht = {punkte = 400}, text = "Wir wollen was sehen! Zeig jeden Tag ein paar Tricks, dann läuft die Limo und das Geld."},
	reifen = {name = "REIFEN RUDI", unter = "Grip seit 1983", farbe = "#1b1d22", farbe2 = "#ffd21f", ruf = 3, km = .12, stunt = .06, tage = 4, pflicht = {km = 6.0}, text = "Rudi zahlt gut, aber nur, wenn du auch fährst. Sechs Kilometer am Tag, sonst schmollt er."},
	funken = {name = "FUNKENFLUG", unter = "Zündtechnik", farbe = "#2a5bd7", farbe2 = "#e8f3ff", ruf = 4, km = .07, stunt = .16, tage = 4, pflicht = {punkte = 1200}, text = "Für Leute, bei denen es hinten raus knallt. Hohe Pflicht, hoher Lohn."},
	nacht = {name = "NACHTSCHICHT", unter = "Energy Drink", farbe = "#7a1fd0", farbe2 = "#38ffb0", ruf = 5, km = .10, stunt = .18, tage = 5, pflicht = {punkte = 2000, stuerze = 6}, text = "Der größte Vertrag der Stadt. Dein Moped auf jeder Dose. Fast."}}
var j: Node
var meldung := ""
var _logos := {}
var _an: Array[Node] = []
var _vis: Variant = null; var _pruef := 0.0

func fach() -> Dictionary: return j.fach("sponsor", {id = "", bis = 0, km = 0.0, heute_km = 0.0, punkte = 0, stuerze = 0, offen = 0.0, verdient = 0, mahnung = 0})
func _ready() -> void:
	Events.stunt.connect(_stunt); Events.crash.connect(func(_i: float, _p: Vector3): if _laeuft(): fach().stuerze = int(fach().stuerze) + 1)
## Die meisten Firmen wollen ein angemeldetes Moped (scripts/law/zulassung.gd). FUNKENFLUG und NACHTSCHICHT ist das egal.
const EGAL := ["funken", "nacht"]
var _recht := true; var _recht_t := 0.0; var _gemahnt := 0
func _erlaubt(id: String) -> bool: return id in EGAL or bool(j._recht().get("sponsoren", true))
func _laeuft() -> bool: return j != null and not Game.state.is_empty() and FIRMEN.has(fach().id)
func neu_laden() -> void: _ab()
func _lohn_km(f: Dictionary) -> float: return snappedf(W.rate(j.level) * float(f.km) / .62, .1)            ## 0,62 km je Minute im Stadtverkehr
func _lohn_stunt(f: Dictionary) -> float: return snappedf(W.rate(j.level) * float(f.stunt) / 5.0, .1)        ## rund 500 Punkte je Minute
func _pflicht(p: Dictionary) -> String:
	var t := []; if p.has("km"): t.append("%s km am Tag fahren" % W.komma(p.km, 0))
	if p.has("punkte"): t.append("%d Stuntpunkte am Tag" % int(p.punkte))
	if p.has("stuerze"): t.append("höchstens %d Stürze am Tag" % int(p.stuerze))
	return " und ".join(t)

func angebote() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	for id: String in FIRMEN:
		var f: Dictionary = FIRMEN[id]; var g := "" if j.level >= int(f.ruf) else "Dafür brauchst du den Ruf „%s“." % W.STUFEN[int(f.ruf) - 1].name
		if g == "" and _laeuft(): g = "Du hast schon einen Sponsor."
		if g == "" and not _erlaubt(id): g = "%s will nur angemeldete Mopeds. Geh erst zum Rathaus." % f.name
		o.append({id = id, name = f.name, unter = f.unter, text = f.text, farbe = Color(str(f.farbe)), km_lohn = _lohn_km(f), stunt_lohn = _lohn_stunt(f), tage = f.tage, pflicht = _pflicht(f.pflicht), geht = g == "", grund = g})
	return o
func unterschreiben(id: String) -> bool:
	for a in angebote():
		if a.id != id: continue
		if not a.geht: meldung = a.grund; Events.toast.emit("Geht nicht", a.grund, "warn"); return false
		var f := fach(); f.merge({id = id, bis = j.tag + int(a.tage), km = 0.0, heute_km = 0.0, punkte = 0, stuerze = 0, offen = 0.0, verdient = 0, mahnung = 0}, true); Events.toast.emit("Vertrag unterschrieben", "%s klebt jetzt an deinem Moped." % a.name, "epic"); _vis = null; Game.save(); j.melden(); return true
	return false
func kuendigen() -> void: if _laeuft(): _auszahlen(); fach().id = ""; _ab(); j.melden()
func vertrag() -> Dictionary:
	if not _laeuft(): return {}
	var f := fach(); var d: Dictionary = FIRMEN[f.id]; return {id = f.id, name = d.name, farbe = Color(str(d.farbe)), tage_rest = maxi(0, int(f.bis) - j.tag), km = float(f.km), km_heute = float(f.heute_km), punkte_heute = int(f.punkte), stuerze_heute = int(f.stuerze), pflicht = _pflicht(d.pflicht), pflicht_ok = _ok(d.pflicht, f), offen = int(f.offen), verdient = int(f.verdient), km_lohn = _lohn_km(d), stunt_lohn = _lohn_stunt(d)}
func _ok(p: Dictionary, f: Dictionary) -> bool: return float(f.heute_km) >= float(p.get("km", 0.0)) and int(f.punkte) >= int(p.get("punkte", 0)) and int(f.stuerze) <= int(p.get("stuerze", 9999))

func _stunt(k: String, pkt: int, _t: String) -> void:
	if not _laeuft() or k == "speed" or not _recht: return
	var f := fach(); var d: Dictionary = FIRMEN[f.id]; f.punkte = int(f.punkte) + pkt; var deckel := W.rate(j.level) * 5.0                   # am Tag hoechstens 5 Minutenloehne fuer Tricks
	var heute := float(f.get("stunt_heute", 0.0)); var x := minf(pkt * .01 * _lohn_stunt(d), maxf(0.0, deckel - heute)); f.stunt_heute = heute + x; f.offen = float(f.offen) + x
func takt(dt: float, p: Node3D) -> void:
	_pruef -= dt
	if _pruef <= 0.0:
		_pruef = 1.0; var v: Variant = p.get("visual")
		if _laeuft() and is_instance_valid(v) and (not is_same(v, _vis) or _an.is_empty() or not is_instance_valid(_an[0])): _ab(); _vis = v; aufkleber(v)
	if not _laeuft() or p.st.crashed: return
	_recht_t -= dt
	if _recht_t <= 0.0:
		_recht_t = 3.0; _recht = _erlaubt(fach().id)
		if not _recht and _gemahnt != j.tag: _gemahnt = j.tag; Events.toast.emit(FIRMEN[fach().id].name, "Dein Moped ist nicht angemeldet. Solange zahlt dein Sponsor nichts.", "warn")
	if not _recht: return
	var km := absf(p.st.speed) * dt * .001; if km > .001 * 80.0 * dt: return
	var f := fach(); f.km = float(f.km) + km; f.heute_km = float(f.heute_km) + km; f.offen = float(f.offen) + km * _lohn_km(FIRMEN[f.id])
	if fmod(float(f.km), 3.0) < km and float(f.km) > 1.0: _auszahlen()
func _auszahlen() -> void:
	var f := fach(); var x := int(f.offen); if x <= 0: return
	f.offen = float(f.offen) - x; f.verdient = int(f.verdient) + x; j.konto.buche(x, "Sponsor: " + str(FIRMEN[f.id].name), "sponsor"); Events.toast.emit(FIRMEN[f.id].name, "Sponsorengeld: +%s" % W.geld(x), "money")
func neuer_tag(_a: float) -> void:
	if not _laeuft(): return
	var f := fach(); var d: Dictionary = FIRMEN[f.id]; var gut := _ok(d.pflicht, f)
	if gut: _auszahlen(); j.gib_ruf(5)
	else:
		f.mahnung = int(f.mahnung) + 1; f.offen = float(f.offen) * .5; _auszahlen(); Events.toast.emit(d.name, "Pflicht nicht erfüllt. Es gibt nur die Hälfte." + (" Der Vertrag ist weg." if int(f.mahnung) >= 2 else " Noch ein Mal, und der Vertrag ist weg."), "warn")
	f.heute_km = 0.0; f.punkte = 0; f.stuerze = 0; f.stunt_heute = 0.0
	if int(f.mahnung) >= 2 or j.tag >= int(f.bis):
		if int(f.mahnung) < 2: Events.toast.emit(d.name, "Vertrag erfüllt. Zusammen: %s. Du kannst neu unterschreiben." % W.geld(int(f.verdient)), "ok")
		f.id = ""; _ab()
	j.melden()

# ------------------------------------------------------------------ Aufkleber
func _ab() -> void:
	for n in _an: if is_instance_valid(n): n.queue_free()
	_an.clear(); _vis = null

func logo(id: String) -> Texture2D:
	if _logos.has(id) or DisplayServer.get_name() == "headless": return _logos.get(id)
	var v := SubViewport.new(); v.size = Vector2i(768, 288); v.transparent_bg = true; v.render_target_update_mode = SubViewport.UPDATE_ONCE; v.disable_3d = true; add_child(v)
	var c: Control = Logo.new(); c.f = FIRMEN[id]; c.size = Vector2(768, 288); v.add_child(c); await RenderingServer.frame_post_draw; await RenderingServer.frame_post_draw
	var img := v.get_texture().get_image(); v.queue_free(); if img == null or img.is_empty(): return null
	img.generate_mipmaps(); _logos[id] = ImageTexture.create_from_image(img); return _logos[id]

class Logo extends Control:
	var f := {}
	func _draw() -> void:
		var a := Color(str(f.farbe)); var b := Color(str(f.farbe2)); var r := Rect2(6, 6, size.x - 12, size.y - 12); var s := StyleBoxFlat.new(); s.bg_color = b; s.set_corner_radius_all(58); s.anti_aliasing_size = 1.5; draw_style_box(s, r)
		s = s.duplicate(); s.bg_color = a; s.set_corner_radius_all(48); draw_style_box(s, r.grow(-12)); draw_colored_polygon(PackedVector2Array([Vector2(size.x * .80, 20), Vector2(size.x * .87, 20), Vector2(size.x * .79, size.y - 20), Vector2(size.x * .72, size.y - 20)]), Color(b, .16))
		var ft := SystemFont.new(); ft.font_names = PackedStringArray(["Arial Black", "DejaVu Sans", "Arial"]); ft.font_weight = 900; ft.font_italic = true; var g := 150; while ft.get_string_size(f.name, HORIZONTAL_ALIGNMENT_LEFT, -1, g).x > size.x - 90.0: g -= 4
		draw_string(ft, Vector2(0, size.y * .5 + g * .18), f.name, HORIZONTAL_ALIGNMENT_CENTER, size.x, g, b); draw_string(ft, Vector2(0, size.y * .82), f.unter, HORIZONTAL_ALIGNMENT_CENTER, size.x, 42, Color(b, .92))

## Zwei Decals (links/rechts) auf dem Seitendeckel unter der Bank; sie treffen nur das Moped, nicht die Strasse.
func aufkleber(vis: Node3D) -> void:
	if not _laeuft() or DisplayServer.get_name() == "headless": return
	var t: Texture2D = await logo(fach().id); if t == null or not is_instance_valid(vis): return
	var wo := Vector3(0, .565, .285); var m: Node3D = vis.marker("anb_sponsor") if vis.has_method("marker") else null; if m: wo = vis.to_local(m.global_position)
	for s: float in [-1.0, 1.0]:
		var d := Decal.new(); d.texture_albedo = t; d.size = Vector3(.205, .20, .077); d.normal_fade = .35; d.upper_fade = .02; d.lower_fade = .02; d.distance_fade_enabled = true; d.distance_fade_begin = 45.0; d.distance_fade_length = 12.0
		vis.add_child(d); d.basis = Basis(Vector3(0, 0, -s), Vector3(s, 0, 0), Vector3(0, -1, 0)); d.position = Vector3(s * .13, wo.y, wo.z); _an.append(d)
