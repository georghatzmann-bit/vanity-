extends RefCounted
## Womit setzt das Moped auf, wenn man es ganz nach hinten zieht (Scrape)? Gemessen am echten Modell: Kennzeichen, Ruecklicht, Auspuff oder Schutzblech, je nachdem, was gerade dran ist.
## th = Winkel (rad), bei dem der hinterste untere Punkt den Boden beruehrt, p = dieser Punkt (lokal). bike.gd ruft neu() nach jedem Umbau und danach schritt() je Bild, bis fertig: ein Netz je Bild, jedes Netz nur einmal.
## Was schon vor dem Kipppunkt streift (Ende vom Kotfluegel, Kennzeichen), gibt nach und biegt sich weg (biegen: es dreht sich um die Achse nach oben, statt im Boden zu stecken). Tragen kann das Heck erst AB hinter dem Kipppunkt.
const AB := 0.07                                 ## rad hinter dem Kipppunkt
const WEICH := ["kotfluegel", "kennzeichen", "schild", "schmutz"]      ## diese Teile biegen sich
const MAX := 1.66                                ## rad (95 Grad): weiter als senkrecht haengt niemand am Lenker
const OHNE := 1.35                               ## rad, wenn hinten gar nichts dran ist
const H_AB := 50.0                               ## Huelle: so hoch laege das Hinterrad, wenn das Moped auf dem harten Heck steht, bei 50, 60 ... 130 Grad (heb). Weiter als heck.th kippt es naemlich ueber das Heck, nicht mehr um das Rad
const H_N := 9
const H_MAX := 0.30                              ## m
const FEIN := 5000                               ## so viele Punkte je Netz reichen
static var _merk := {}
static var _huell := {}
var th := OHNE; var p := Vector3(0, 0.3, 1.0); var teil := ""; var fertig := false; var x_auf := 0.4      ## x_auf = so weit hinter dem Kipppunkt ist das (rad, wie -bike.pitch_bal)
var _liste := []; var _hat := []; var _nabe := Vector3.ZERO; var _R := 0.29; var _kipp := 0.6; var _warte := 0; var _bieg := 0.0; var _sp := Vector2(0.55, 0.5)
var _rest := []; var _hoch := PackedFloat32Array()      ## _rest = Netze, deren Huelle noch fehlt, _hoch = m unter der Achse je Winkel

func neu(b: Node3D) -> void: biegen(b, 0.0); fertig = false; _liste.clear(); _hat.clear(); _rest.clear(); _hoch.resize(H_N); _hoch.fill(0.0); _warte = 4; _R = b.wr.R; _nabe = b.wr.hub + b.wr.ax * (b.wr.s0 * 1.6); _sp = Vector2(_nabe.z - b.com0.z, b.com0.y - _nabe.y); _kipp = atan2(_nabe.z - b.com0.z, b.com0.y - _nabe.y)      # erst sind die Teile alle da

func schritt(b: Node3D) -> void:
	if fertig: return
	if _warte > 0:
		_warte -= 1; if _warte > 0: return
		if not is_instance_valid(b.visual) or not b.visual.is_inside_tree(): fertig = true; return
		var inv: Transform3D = b.global_transform.affine_inverse()
		for mi: MeshInstance3D in b.visual.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or not _da(mi, b.visual) or str(mi.name).begins_with("reifen") or str(mi.name).begins_with("felge"): continue
			var tr := inv * mi.global_transform; var bb := tr * mi.get_aabb(); if bb.end.z < _nabe.z - 0.25: continue
			if not _weich(str(mi.name)) and bb.end.y > _nabe.y: _rest.append([mi.mesh, tr])
			if bb.end.z < _nabe.z + 0.1: continue
			_liste.append([_winkel(Vector3(0, bb.position.y, bb.end.z)), mi.mesh, tr, str(mi.name), mi])
		_liste.sort_custom(func(x, y): return x[0] < y[0]); return
	if _liste.is_empty() or _bester() <= _liste[0][0]: _setzen(); return             # was jetzt noch kommt, liegt hoeher
	var x: Array = _liste.pop_front(); var m: Mesh = x[1]; var tr: Transform3D = x[2]; var k := "%s %.2f %.2f %.3f" % [m.resource_path if m.resource_path != "" else str(m.get_rid().get_id()), tr.origin.y, tr.origin.z, tr.basis.y.y]
	if not _merk.has(k):
		var best := 9.0; var bp := Vector3.ZERO
		for s in m.get_surface_count():
			var a: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]; var n := maxi(1, a.size() / FEIN)
			for i in range(0, a.size(), n):
				var q := tr * a[i]; if q.z < _nabe.z: continue
				var w := _winkel(q); if w > 0.2 and w < best: best = w; bp = q
		_merk[k] = [best, bp]
	if _merk[k][0] < 2.0: _hat.append([_merk[k][0], _merk[k][1], x[3], x[4], x[4].transform])

static func _weich(n: String) -> bool: return WEICH.any(func(w: String) -> bool: return n.begins_with(w))
## Danach, wieder ein Netz je Bild: die Huelle der harten Teile fuer alles jenseits von th
func weiter() -> void:
	if _rest.is_empty(): return
	var x: Array = _rest.pop_back(); var m: Mesh = x[0]; var tr: Transform3D = x[1]; var k := "%s %.2f %.2f %.3f" % [m.resource_path if m.resource_path != "" else str(m.get_rid().get_id()), tr.origin.y, tr.origin.z, tr.basis.y.y]
	if not _huell.has(k):
		var h := PackedFloat32Array(); h.resize(H_N); h.fill(-9.0); var si := PackedFloat32Array(); var co := PackedFloat32Array()
		for i in H_N: var w := deg_to_rad(H_AB + 10.0 * i); si.append(sin(w)); co.append(cos(w))
		for s in m.get_surface_count():
			var a: PackedVector3Array = m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]; var n := maxi(1, a.size() / 700)
			for j in range(0, a.size(), n):
				var q := tr * a[j]; var dz := q.z - _nabe.z; var dy := q.y - _nabe.y; if dz < -0.3: continue
				for i in H_N: h[i] = maxf(h[i], dz * si[i] - dy * co[i])
		_huell[k] = h
	var g: PackedFloat32Array = _huell[k]; for i in H_N: _hoch[i] = maxf(_hoch[i], g[i])
func _tief(w: float) -> float: var x := clampf((rad_to_deg(w) - H_AB) / 10.0, 0.0, H_N - 1.001); var i := int(x); return lerpf(_hoch[i], _hoch[i + 1], x - i)
## So viel (m) hebt das Heck das Hinterrad vom Boden, wenn das Moped w (rad) gegen die Strasse steht
func heb(w: float) -> float: return clampf(_tief(w) - maxf(_R, _tief(th)), 0.0, H_MAX) if w > th and _hoch.size() == H_N else 0.0

## So weit (rad) kippt das Moped um das Hinterrad, bis dieser Punkt den Boden beruehrt
func _winkel(q: Vector3) -> float:
	var dy := q.y - _nabe.y; var dz := q.z - _nabe.z; var r := sqrt(dy * dy + dz * dz); return 9.0 if r <= _R else atan2(dy, dz) + asin(_R / r)
func _bester() -> float:
	var g := 9.0
	for h: Array in _hat: if h[0] >= _kipp + AB: g = minf(g, h[0])
	for h: Array in _hat: if h[0] < _kipp + AB: g = minf(g, maxf(h[0] + 0.35, _kipp + AB))
	return g
func _setzen() -> void:
	fertig = true; var g := _bester(); if g > 8.0: th = maxf(OHNE, _kipp + AB); x_auf = _bis(th); return
	th = minf(g, MAX); x_auf = _bis(th); var best := 9.0
	for h: Array in _hat: if absf(h[0] - g) < best: best = absf(h[0] - g); p = h[1]; teil = h[2]
	_liste.clear()
## Winkel "hinter dem Kipppunkt", so wie ihn bike.gd rechnet (Schwerpunkt gegen den Aufstandspunkt), wenn das Heck aufsetzt. Fuer den Bogen im Bild
func _bis(t: float) -> float: return maxf(0.05, -atan2(_sp.x * cos(t) - _sp.y * sin(t), _R + _sp.y * cos(t) + _sp.x * sin(t)))
func _da(n: Node, bis: Node) -> bool:
	while n != bis and n != null:
		if n is Node3D and not n.visible: return false
		n = n.get_parent()
	return true

## Weiche Enden weichen dem Boden aus. w = Winkel des Mopeds gegen die Strasse (rad), 0 = alles wieder gerade
func biegen(b: Node3D, w: float) -> void:
	if not fertig or w <= 0.2 and _bieg <= 0.0: return
	_bieg = w if w > 0.2 else 0.0
	for h: Array in _hat:
		var mi: Variant = h[3]; if not is_instance_valid(mi) or not _weich(str(h[2])): continue
		var d := clampf(_bieg - float(h[0]), 0.0, 0.6); var e: Node3D = (mi as Node3D).get_parent(); if e == null: continue
		if d <= 0.0:
			if mi.transform != h[4]: mi.transform = h[4]
		else: var zu := e.global_transform.affine_inverse() * b.global_transform; mi.transform = zu * Transform3D(Basis(), _nabe) * Transform3D(Basis(Vector3.RIGHT, -d), Vector3.ZERO) * Transform3D(Basis(), -_nabe) * zu.affine_inverse() * h[4]
