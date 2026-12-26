extends RefCounted
## ZU FUSS: "Aufsteigen" mit Taste direkt neben dem Moped, der Name ueber fremden Mopeds und beim allerersten Mal die Tasten zum Laufen.
## Was zu tun ist, sagt Game.fuss (scripts/bike/zufuss.gd: hinweis(), schild()); hud.gd entscheidet, welcher Hinweis dran ist.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const HILFE := [["gas", "Laufen, dazu links, rechts, zurück"], ["kupplung", "Halten: rennen"], ["interagieren", "Benutzen, aufsteigen"], ["kamera", "Mit eigenen Augen sehen"]]
const GR := 50                             ## Schriftgroesse neben dem Moped
static var _sa := 0.0; static var _s := {}; static var _war := false; static var _seite := 1.0; static var _p := Vector2.INF; static var _wer := 0; static var _b := 0.0
## Einmal je Bild. true = es gibt etwas zu malen
static func takt(hud: Control, dt: float) -> bool:
	_b += dt; if _b > .25: _p = Vector2.INF
	var f: Node3D = Game.fuss; if f == null or not is_instance_valid(f): _sa = 0.0; return false
	_hilfe(hud, f.aktiv); var s: Dictionary = f.schild(); if str(s.get("von", "")) == "": s = {}          # das eigene kennt man
	if not s.is_empty(): _s = s
	_sa = move_toward(_sa, 0.0 if s.is_empty() else 1.0, dt / Stil.MITTEL); return _sa > 0.0
## Zu Fuss gelten andere Tasten: beim ersten Mal stehen sie kurz da
static func _hilfe(hud: Control, zf: bool) -> void:
	if zf == _war: return
	_war = zf; var alt: Variant = hud.get("_hilfe"); if is_instance_valid(alt): alt.queue_free(); hud.set("_hilfe", null)
	if zf and int(Game.settings.get("zufuss_gelernt", 0)) <= 1: hud.hilfe_zeigen(12.0)
class Hilfe extends Control:
	const ZEILE := 58.0
	var oben := 0.0: set = _o
	func _o(y: float) -> void: if absf(y - oben) > .5: oben = y; queue_redraw()
	func _init() -> void: set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var y := oben; var kb := 0.0; for h: Array in HILFE: kb = maxf(kb, Z.kappenbreite(Z.taste_name(h[0]), 44.0))
		for h: Array in HILFE: Z.taste(self, Z.taste_name(h[0]), Vector2(64, y), 44.0); Z.auf_bild(self, h[1], Vector2(64 + kb + 20, y + 32), Stil.satz(), 30, Stil.PAPIER); y += ZEILE

# ------------------------------------------------------------------ Hinweis neben dem Moped
static func _bild(hud: Control, cam: Camera3D, o: Vector3) -> Vector2: return cam.unproject_position(o) * hud.size / hud.get_viewport().get_visible_rect().size
## Umriss des Mopeds im Bild
static func _umriss(hud: Control, cam: Camera3D, k: Node3D) -> Rect2:
	var r := Rect2(); var erst := true; var x := k.global_transform
	for q: Vector3 in [Vector3(-.34, 1.02, -.42), Vector3(.34, 1.02, -.42), Vector3(0, .15, -.95), Vector3(0, .15, .95), Vector3(-.2, .85, .55), Vector3(.2, .85, .55), Vector3(0, .02, -.6), Vector3(0, .02, .6)]:
		var p := _bild(hud, cam, x * q); if erst: r = Rect2(p, Vector2.ZERO); erst = false
		else: r = r.expand(p)
	return r
## Wo steht die eigene Figur im Bild? x-Bereich, leer = nicht zu sehen
static func _figur(hud: Control, cam: Camera3D) -> Vector2:
	var ko: Vector3 = Game.fuss.kopf(); if cam.is_position_behind(ko) or cam.global_position.distance_to(ko) < .6: return Vector2(1, 0)
	var a := _bild(hud, cam, ko); var b := _bild(hud, cam, ko - Vector3.UP * 1.55); var w := absf(b.y - a.y) * .19 + 14.0; return Vector2(minf(a.x, b.x) - w, maxf(a.x, b.x) + w)
## Taste und Wort rechts neben dem Moped (Platz? sonst links, sonst darueber). Gibt die Flaeche zurueck
static func am_moped(hud: Control, z: Control, k: Node3D, text: String, aktion: String, a: float) -> Rect2:
	var cam := z.get_viewport().get_camera_3d(); var n := Z.taste_name(aktion); var h := GR * .97; var kb := Z.kappenbreite(n, h); var bt := Z.breite(text, Stil.liste(), GR); var b := kb + 18.0 + bt; var rand: float = hud.RAND
	var p := Vector2(hud.size.x - rand - b, hud.size.y - hud.UNTEN - h); var links := false; var ganz := Rect2(Vector2(rand, 150), Vector2(hud.size.x - 2.0 * rand, hud.size.y - 150.0 - hud.UNTEN))
	if cam != null and not cam.is_position_behind(k.global_transform * Vector3(0, .6, 0)):
		var u := _umriss(hud, cam, k); var f := _figur(hud, cam); var y := clampf(u.position.y + u.size.y * .30, ganz.position.y, ganz.end.y - h); var wahl: Array = []
		for s: float in [_seite, -_seite]:
			var x := u.end.x + 34.0 if s > 0.0 else u.position.x - 34.0 - b
			if f.x < f.y and x < f.y and x + b > f.x: x = f.y + 12.0 if s > 0.0 else f.x - 12.0 - b          # nie auf die eigene Figur
			if x >= ganz.position.x and x + b <= ganz.end.x: wahl = [s, x]; break
		if wahl.is_empty(): p = Vector2(clampf(u.get_center().x - b * .5, ganz.position.x, ganz.end.x - b), clampf(u.position.y - h - 26.0, ganz.position.y, ganz.end.y - h))
		else: _seite = wahl[0]; links = _seite < 0.0; p = Vector2(wahl[1], y)
	var mi: Control = hud.mini; if mi.visible and Rect2(p, Vector2(b, h)).intersects(mi.get_rect().grow(16.0)): p.y = mi.position.y - 52.0 - h          # nicht auf die Karte (und ihren Streifen)
	var id := k.get_instance_id(); var dt := minf(_b, .1); _b = 0.0
	if _p == Vector2.INF or id != _wer or _p.distance_to(p) > 260.0: _p = p
	else: _p = _p.lerp(p, 1.0 - exp(-dt * 20.0))
	_wer = id; var q := _p.round(); var kx := q.x if not links else q.x + bt + 18.0; var tx := q.x + kb + 18.0 if not links else q.x
	if not (Z.gamepad and n.length() <= 1): z.draw_rect(Rect2(kx, q.y, kb, h).grow(2.0), Color(.047, .043, .031, .35 * a))
	Z.taste(z, n, Vector2(kx, q.y), h, false, a); Z.auf_bild(z, text, Vector2(tx, q.y + h * .80), Stil.liste(), GR, Color(Stil.PAPIER, a)); return Rect2(q, Vector2(b, h))
## Fremdes Moped (Runde mit Freunden): Name, wem es gehoert und wie viel daran gemacht ist
static func fremd(hud: Control, z: Control) -> void:
	if _sa <= .01 or _s.is_empty() or not is_instance_valid(_s.knoten): return
	var cam := z.get_viewport().get_camera_3d(); if cam == null: return
	var o: Vector3 = (_s.knoten as Node3D).global_position + Vector3.UP * 1.45; if cam.is_position_behind(o): return
	var n: int = (_s.umbauten as Array).size(); var l: Array[String] = ["Gehört " + str(_s.von), "Noch nichts umgebaut" if n == 0 else ("Ein Teil umgebaut" if n == 1 else "%d Teile umgebaut" % n)]; if str(_s.original) not in ["", str(_s.von)]: l.append("Original von " + str(_s.original))
	var b := Z.breite(str(_s.name), Stil.liste(), 40); for t in l: b = maxf(b, Z.breite(t, Stil.satz(), 28))
	var h := 44.0 + l.size() * 34.0; var m := _bild(hud, cam, o); var f := _figur(hud, cam); var x := m.x - b * .5
	if f.x < f.y and x < f.y and x + b > f.x: x = f.y + 12.0 if m.x >= (f.x + f.y) * .5 else f.x - 12.0 - b
	var p := Vector2(clampf(x, hud.RAND, hud.size.x - b - hud.RAND), clampf(m.y - h - 14.0, 130.0, hud.size.y * .66 - h)); var a := _sa; Z.auf_bild(z, str(_s.name), p + Vector2(0, 32), Stil.liste(), 40, Color(Stil.PAPIER, a))
	for i in l.size(): Z.auf_bild(z, l[i], p + Vector2(0, 72 + i * 34), Stil.satz(), 28, Color(Stil.PAPIER, a))
	hud.flaechen.append(Rect2(p, Vector2(b, h)))
