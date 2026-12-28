extends Node3D
## BOELLERREGEN (fx/admin_show.gd ruft): Boeller fallen rund um die Spieler vom Himmel, knallen und rauchen. Nur Schreck, nie Schaden:
## Es ruft nichts aus shop/boeller.gd (kein Signal, darum stuerzt keiner, keine Polizei, Fabians Hund bleibt ruhig). Hell wird es hoechstens alle HELL Sekunden.
##   los(same, sek) · halt() · weg()
const Boeller := preload("res://scripts/shop/boeller.gd"); const Knall := preload("res://scripts/fx/knall.gd"); const Strecke := preload("res://scripts/jobs/strecke.gd")
const HELL := .42; const JE_S := 4.6; const NETZE := 16
var show: Node; var t := 0.0; var geknallt := 0; var helle: Array[float] = []; var _bis := 0.0; var _wart := 0.0; var _r := RandomNumberGenerator.new(); var _f: Array[Dictionary] = []; var _k: Array[MeshInstance3D] = []; var _hell_t := -9.0
func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; top_level = true; global_transform = Transform3D.IDENTITY; set_process(false)
	for i in NETZE: var m := MeshInstance3D.new(); m.mesh = Boeller.netz([1, 2, 1, 3][i % 4]); m.scale = Vector3.ONE * 1.6; m.visible = false; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(m); _k.append(m)
func los(same: int, sek: float) -> void: _r.seed = same; _bis = t + sek; _wart = .7; set_process(true)
func laeuft() -> bool: return t < _bis or not _f.is_empty()
func halt() -> void: _bis = minf(_bis, t)
func weg() -> void: _bis = t; _f.clear(); set_process(false); for m in _k: m.visible = false
func _wirf(p: Dictionary) -> void:
	var fr := -1; for i in _k.size(): if not _k[i].visible: fr = i; break
	if fr < 0: return
	var v: Vector3 = p.v * Vector3(1, 0, 1); var w := _r.randf() * TAU; var weit := _r.randf_range(3.2, 13.0); var T := _r.randf_range(1.2, 1.6); var z: Vector3 = p.o + v * (T + .5) + Vector3(cos(w), 0, sin(w)) * weit; if Strecke.im_haus(Vector2(z.x, z.z), .3): return
	var g: Node = show.boden_knoten() if show else null; z.y = g.ground_y(z.x, z.z, p.o.y + 1.5) if g else p.o.y; var h := 5.2 * T * T; _k[fr].visible = true
	_f.append({m = _k[fr], z = z, von = z + Vector3(_r.randf_range(-3, 3), h, _r.randf_range(-3, 3)), t0 = t, T = T, an = _r.randf_range(.12, .75), hoch = _r.randf() < .3, dr = Vector3(_r.randf_range(-9, 9), _r.randf_range(-5, 5), _r.randf_range(-9, 9)), dick = _r.randf_range(.8, 1.25), fu = 0.0})
func _process(dt: float) -> void:
	t += dt; var alle: Array = show.spieler() if show else []; var me := {}; for p: Dictionary in alle: if p.ich: me = p
	if t < _bis - .5:
		_wart -= dt
		while _wart <= 0.0:
			_wart += _r.randf_range(.6, 1.4) / JE_S; var q: Array = alle.filter(func(p: Dictionary) -> bool: return p.ich or me.is_empty() or (p.o as Vector3).distance_to(me.o) < 70.0); if q.size(): _wirf(me if not me.is_empty() and _r.randf() < .7 else q[_r.randi() % q.size()])
	var fx: Node = show.fx() if show else null
	for i in range(_f.size() - 1, -1, -1):
		var f := _f[i]; var u := (t - float(f.t0)) / float(f.T); var m: MeshInstance3D = f.m; var o: Vector3
		if u < 1.0: o = (f.von as Vector3).lerp(f.z, u); o.y = lerpf(f.von.y, f.z.y + .04, u * u)
		else: var s := t - float(f.t0) - float(f.T); o = f.z + Vector3(0, .04 + maxf(0.0, 2.4 * s - 6.5 * s * s), 0)
		m.global_transform = Transform3D(Basis.from_euler((f.dr as Vector3) * (t - float(f.t0)) * (1.0 if u < 1.0 else .4)).scaled(Vector3.ONE * 1.6), o)
		if fx and t - float(f.fu) > .05: f.fu = t; fx.funken(o + Vector3(0, .06, 0), Vector3.UP, 1, 1.6)
		if t < float(f.t0) + float(f.T) + (float(f.an) if not f.hoch else -.18): continue
		_f.remove_at(i); m.visible = false; _knall(o, float(f.dick), me)
func _knall(o: Vector3, by: float, me: Dictionary) -> void:
	geknallt += 1; var fx: Node = show.fx() if show else null
	if fx and Game.world:
		var k: Node = Knall.hole(Game.world); if k: k._satz(fx, o + Vector3(0, .1, 0), o.y - .04, 5, 2.0, 16, 14, by * 1.35, fx.menge)
		if t - _hell_t >= HELL and (show == null or not show.has_method("hell_frei") or show.hell_frei()): _hell_t = t; helle.append(t); fx.blitzlicht(o + Vector3(0, .4, 0), Color(1.0, .78, .5), 5.0, 9.0, .16)
	if show:
		show.spruehe(o + Vector3(0, .15, 0), Color(1.0, .62, .22), 20, 8.0, .55); show.qualm(o + Vector3(0, .5, 0), by)
		show.schall("boeller_dick" if by > 1.05 else "boeller_klein", o, 4.0, 14.0, 0.0, 1.0 / by); var d: float = o.distance_to(me.o) if not me.is_empty() else 99.0; if d < 9.0: show.ruck(.10 * (1.0 - d / 9.0) + .02)
