extends RefCounted
## HUD ZU FUSS: der eine Hinweis zur Taste (Absteigen, Aufsteigen, Aufheben, Zurueck) und das kleine Schild am Moped, vor dem man steht.
## hud.gd ruft male(hud, flaeche) einmal je Bild. Alles kommt aus Game.fuss (scripts/bike/zufuss.gd: hinweis(), schild()).
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const HILFE := [["gas", "Laufen, dazu links, rechts, zurück"], ["kupplung", "Halten: rennen"], ["interagieren", "Benutzen, aufsteigen"], ["kamera", "Mit eigenen Augen sehen"]]
static var _a := 0.0; static var _h := {}; static var _sa := 0.0; static var _s := {}; static var _zeit := 0
static func male(hud: Control, z: Control) -> void:
	var f: Node3D = Game.fuss; var n := Time.get_ticks_msec(); var dt := clampf((n - _zeit) * .001, 0.0, .1); _zeit = n
	if f == null or not is_instance_valid(f): _a = 0.0; _sa = 0.0; return
	_hilfe(hud, f.aktiv)
	var h: Dictionary = f.hinweis(); if not h.is_empty(): _h = h
	_a = move_toward(_a, 0.0 if h.is_empty() else 1.0, dt * 6.0); var s: Dictionary = f.schild(); if not s.is_empty(): _s = s
	_sa = move_toward(_sa, 0.0 if s.is_empty() else 1.0, dt * 5.0)
	if _sa > .01 and not _s.is_empty() and is_instance_valid(_s.knoten): _schild(hud, z, Stil.sanft(_sa))
	if _a > .01 and not _h.is_empty():
		var a := Stil.sanft(_a); var ta := Z.taste_name(_h.taste); var kb := Z.kappenbreite(ta, 34); var b := Z.breite(_h.text, Stil.kopf(), 25) + kb + 48.0; var r := Rect2(hud.size.x * .5 - b * .5, hud.size.y * .76 + (1.0 - a) * 12.0, b, 54); hud._tafel(r, a); Z.tastenkappe(z, ta, r.position + Vector2(14, 10), 34); Z.schreibe(z, _h.text, r.position + Vector2(28 + kb, 36), Stil.kopf(), 25, Color(Stil.TEXT, a))
## Zu Fuss gelten andere Tasten: die Fahrhilfe links macht Platz, beim ersten Mal stehen kurz die drei zum Laufen da
static var _war := false
static func _hilfe(hud: Control, zf: bool) -> void:
	if zf == _war: return
	_war = zf; var alt: Variant = hud.get("_hilfe"); if is_instance_valid(alt): alt.queue_free(); hud.set("_hilfe", null)
	if zf and int(Game.settings.get("zufuss_gelernt", 0)) <= 1: hud.hilfe_zeigen(12.0)
## Name, Umbauten, Herkunft. Haengt ueber dem Moped, bleibt aber immer ganz im Bild
static func _schild(hud: Control, z: Control, a: float) -> void:
	var cam := z.get_viewport().get_camera_3d(); if cam == null: return
	var o: Vector3 = (_s.knoten as Node3D).global_position + Vector3.UP * 1.30; if cam.is_position_behind(o): return
	var l: Array = []; if str(_s.von) != "": l.append(["Gehört " + str(_s.von), Stil.TEXT2])
	if str(_s.original) != "": l.append(["Original von " + str(_s.original), Stil.AKZENT])
	var u: Array = _s.umbauten; if u.is_empty(): l.append(["Noch nichts umgebaut", Stil.TEXT2])
	else:
		for i in mini(u.size(), 4): l.append([str(u[i]), Stil.TEXT2])
		if u.size() > 4: l.append(["und %d weitere Umbauten" % (u.size() - 4), Stil.TEXT3])
	var b := Z.breite(str(_s.name), Stil.kopf(), 24); for t: Array in l: b = maxf(b, Z.breite(t[0], Stil.inter(), 15))
	b = minf(b, 340.0) + 36.0; var h := 44.0 + l.size() * 21.0 + 8.0; var m := cam.unproject_position(o); var g := z.get_viewport().get_visible_rect().size; m *= hud.size / g; var fk: Vector3 = Game.fuss.kopf(); var fx := cam.unproject_position(fk).x * hud.size.x / g.x if not cam.is_position_behind(fk) and cam.global_position.distance_to(fk) > .6 else -999.0; var px := m.x - b * .5
	if px < fx + 62.0 and px + b > fx - 62.0: px = fx + 62.0 if m.x >= fx else fx - 62.0 - b                       # nie vor der eigenen Figur
	var p := Vector2(clampf(px, 24.0, hud.size.x - b - 24.0), clampf(m.y - h - 18.0, 110.0, hud.size.y * .70 - h)); hud._tafel(Rect2(p, Vector2(b, h)), a); Z.schreibe(z, str(_s.name), p + Vector2(18, 32), Stil.kopf(), 24, Color(Stil.TEXT, a), 0, 340.0)
	for i in l.size(): Z.schreibe(z, l[i][0], p + Vector2(18, 57 + i * 21), Stil.inter(), 15, Color(l[i][1] as Color, a), 0, 340.0)
