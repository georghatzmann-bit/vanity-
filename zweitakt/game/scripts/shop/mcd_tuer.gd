extends Node3D
## SCHIEBETUER VORN AM SCHNELLRESTAURANT (Eingang 1, lokal x 3,86..5,94). Zwei Fluegel des Hauses (nah_tuer1l/r) fahren je 1 m zur Seite.
## Sensor wie in echt: ein Feld vor und hinter der Tuer; wer schnell kommt, wird frueher gesehen. Auf 0,9 s, bleibt 2,5 s, zu 1,1 s, geht sofort wieder auf, wenn jemand kommt.
## Jeder Rechner rechnet das selbst aus allen Leuten (Spieler, Mitspieler, Gaeste, Bedienung): dafuer geht nichts ueber das Netz.
## Solange der Raum nicht fertig geladen ist, bleibt sie zu. u = 0 zu .. 1 offen, auf() ist wahr, wenn man durchpasst.
## SCHWELLE: Mopeds und Autos kommen auch durch die offene Tuer nicht hinein. Eigener Koerper auf Ebene SCHWELLE; nur wer die Ebene in der Maske hat, stoesst dagegen. Der Fussgaenger kennt sie nicht.
const WEG := 1.0; const FELD := 1.55; const HALTEN := 2.5; const AUF_V := 1.85; const ZU_V := 1.22; const A := 6.0
const SCHWELLE := 1 << 9
var mcd: Node3D
var u := 0.0
var _v := 0.0; var _ziel := false; var _ruhe := 0.0; var _t := 0.0; var _fl: Array = []; var _alt := {}
var _zu: CollisionShape3D; var _m := Vector2(4.9, 0.0); var _b := 2.08; var _maske: Object

func _ready() -> void:
	name = "tuer"; transform = mcd.form; var t: Dictionary = mcd.orte.tueren[0]; _m = Vector2(t.mitte[0], t.mitte[1]); _b = float(t.breit)
	_zu = _koerper("zu", 2, Vector3(_b + .1, 2.5, .10), Vector3(_m.x, 1.25, -.03)); _zu.get_parent().set_meta("surface", "glass"); _koerper("schwelle", SCHWELLE, Vector3(_b + .1, 2.3, .20), Vector3(_m.x, 1.15, -.06))
func _koerper(n: String, ebene: int, g: Vector3, o: Vector3) -> CollisionShape3D:
	var k := StaticBody3D.new(); k.name = n; k.collision_layer = ebene; k.collision_mask = 0; var c := CollisionShape3D.new(); var f := BoxShape3D.new(); f.size = g; c.shape = f; c.position = o; k.add_child(c); add_child(k); return c
## Das Hausmodell ist da (oder null): Fluegel merken
func haus(h: Node3D) -> void:
	_fl.clear(); if h == null: return
	for q: Array in [["nah_tuer1l", -1.0], ["nah_tuer1r", 1.0]]: var k := h.find_child(q[0], true, false) as Node3D; if k: _fl.append([k, k.position, q[1]])
	_stell()
func auf() -> bool: return u > .55
func _stell() -> void:
	for q: Array in _fl:
		var k: Node3D = q[0]; if not is_instance_valid(k): continue
		var p := k.get_parent() as Node3D; k.position = (q[1] as Vector3) + p.global_basis.inverse() * (mcd.form.basis.x * float(q[2]) * WEG * u) if p and p.is_inside_tree() else q[1]
	_zu.disabled = auf()
## Steht oder kommt jemand im Feld? Schnelle werden frueher gesehen (Radar), wer weggeht, zaehlt nur noch nah
func _da() -> bool:
	var neu := {}; var da := false; var i := 0
	for o: Vector3 in mcd.leute():
		i += 1; var p: Vector2 = mcd.lokal(o); if absf(o.y - (mcd.form.origin.y as float)) > 2.2 or absf(p.x - _m.x) > 6.0 or absf(p.y) > 9.0: continue
		var s := 0.0; for a: Vector2 in _alt.values(): if a.distance_to(p) < 1.2: s = (absf(a.y) - absf(p.y)) / .1; break
		neu[i] = p; if absf(p.x - _m.x) < _b * .5 + .35 and absf(p.y) < FELD + clampf(s, -1.0, 5.0) * .42: da = true
	_alt = neu; return da
func _physics_process(dt: float) -> void:
	_t -= dt
	if _t <= 0.0:
		_t = .1; _moped(); var da: bool = mcd.geladen() and _da()
		if da: _ruhe = HALTEN
		else: _ruhe -= .1
		var z := da or _ruhe > 0.0 and _ziel
		if z != _ziel: _ziel = z; if mcd.klang: mcd.klang.tuer(z)
	var rest := (1.0 - u) if _ziel else u; if rest <= 0.0001 and absf(_v) < .001: return
	var v := minf(AUF_V if _ziel else ZU_V, sqrt(2.0 * 4.0 * maxf(rest, 0.0)) + .02); _v = move_toward(_v, v if _ziel else -v, A * dt * (2.0 if signf(_v) != (1.0 if _ziel else -1.0) else 1.0)); u = clampf(u + _v * dt, 0.0, 1.0)
	if u <= 0.0 and not _ziel or u >= 1.0 and _ziel: _v = 0.0
	_stell()
## Das eigene Moped lernt die Schwelle nur in der Naehe kennen
func _moped() -> void:
	var b: Variant = Game.player if Game else null; if not b is RigidBody3D or not is_instance_valid(b) or not b.is_inside_tree(): return
	var nah: bool = mcd.lokal(b.global_position).distance_to(_m) < 14.0 and int(b.collision_mask) != 0
	if nah: b.collision_mask |= SCHWELLE; _maske = b
	elif _maske == b: b.collision_mask &= ~SCHWELLE; _maske = null
