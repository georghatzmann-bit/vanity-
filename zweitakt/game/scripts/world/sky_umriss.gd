extends RefCounted
## UMRISS: was rund um die Kamera den Himmel verdeckt (Haeuser, Daecher, Baeume, Huegel), als schmales Bild aus N Richtungen. Der Himmel-Shader malt es NUR ins Rundbild
## fuer Spiegelungen und Umgebungslicht (sky_lib.gdshaderinc, cube): Lack, Scheiben und nasser Asphalt spiegeln so die Dachkante mit ihrer hellen und dunklen Seite,
## und das Licht im Schatten kommt aus der Richtung, aus der es in echt kommt. Kostet keinen Zeichenaufruf, nur zwei Texturzugriffe im Rundbild.
##   setup(mat)                       Material des Himmels
##   takt(ort, licht, himmel, sonne, boden, nacht, sofort) -> bool     alle paar Zehntelsekunden rufen; true = das Bild hat sich merklich geaendert
##   boden                            mittlere Farbe des Bodens ringsum (0..1): Asphalt, Wiese, Acker, Wald
## Rechnet im Nebenfaden (etwa 5 ms je Lauf), beim ersten Mal baut er dort sein grobes Hoehenraster (4 m).
const N := 96; const ZELLE := 4.0; const NX := 768; const NZ := 1024
const PUTZ := Vector3(.50, .47, .41); const DACH := Vector3(.135, .072, .045); const LAUB := Vector3(.040, .062, .020); const HANG := Vector3(.050, .070, .030)
const GRUND := [Vector3(.125, .118, .108), Vector3(.060, .085, .030), Vector3(.085, .095, .040), Vector3(.045, .050, .025)]          ## befestigt, Wiese, Feldfrucht, Wald
static var _hoch := PackedByteArray()                       ## Hoehe ueber Grund in 0,25 m
static var _art := PackedByteArray()                        ## 0 nichts, 1 Haus, 2 Baum
static var _mit_baum := false                              ## der Himmel steht vor der Natur: sobald die Baeume da sind, einmal neu
var boden := Vector3(.105, .115, .062)
var _bild: Image; var _tex: ImageTexture; var _auftrag := -1; var _erg := {}; var _ist := PackedFloat32Array(); var _soll := PackedFloat32Array(); var _merk := []; var _tb := Vector3(.105, .115, .062)

func setup(mat: ShaderMaterial) -> void:
	_ist.resize(N * 8); _bild = Image.create_empty(N, 2, false, Image.FORMAT_RGBAF); _tex = ImageTexture.create_from_image(_bild); mat.set_shader_parameter("umriss", _tex)

func takt(ort: Vector3, licht: Vector3, himmel: Vector3, sonne: Vector3, nacht: float, sofort := false) -> bool:
	if _auftrag >= 0 and (sofort or WorkerThreadPool.is_task_completed(_auftrag)):
		WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1; _soll = _erg.f; _tb = _erg.b
	var na: Node = Game.world.sys.get("nature") if Game.world and Game.world.get("sys") else null; var wald: bool = na != null and bool(na.get("ok"))
	var m := [ort.snapped(Vector3.ONE * 1.5), sonne.snapped(Vector3.ONE * .02), licht.snapped(Vector3.ONE * .05), himmel.snapped(Vector3.ONE * .01), wald]
	if _auftrag < 0 and m != _merk:
		_merk = m; var baum := [na._nah, na._idx, na._arten, na._bel] if wald else []
		var f := _rechne.bind(ort, licht, himmel, sonne, nacht, Geo.heights, Geo.buildings, baum)
		if sofort: f.call(); _soll = _erg.f; _tb = _erg.b
		else: _auftrag = WorkerThreadPool.add_task(f)
	if _soll.is_empty(): return false
	var k := 1.0 if sofort else .45; var weit := 0.0; boden = boden.lerp(_tb, k)
	for i in _ist.size(): var d := (_soll[i] - _ist[i]) * k; _ist[i] += d; weit = maxf(weit, absf(d))
	if weit < .004: return false
	_bild.set_data(N, 2, false, Image.FORMAT_RGBAF, _ist.to_byte_array()); _tex.update(_bild); return true
func ende() -> void:
	if _auftrag >= 0: WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1

## Grobes Raster: Haeuser aus den Umrissen, Baeume als Kreis ihrer Krone
static func _raster(haeuser: Array, baum: Array) -> void:
	var h := PackedByteArray(); var a := PackedByteArray(); h.resize(NX * NZ); a.resize(NX * NZ)
	if baum.size():
		var nah: PackedFloat32Array = baum[0]; var idx: PackedInt32Array = baum[1]; var arten: Array = baum[2]
		for e in idx.size() / 4:
			var ar: Dictionary = arten[idx[e * 4 + 1]]; var hh: float = ar.h; if hh < 1.6: continue
			for i in range(idx[e * 4 + 2], idx[e * 4 + 2] + idx[e * 4 + 3]):
				var o := i * 16; var x := nah[o + 3]; var z := nah[o + 11]; var r: float = float(ar.b) * sqrt(nah[o] * nah[o] + nah[o + 2] * nah[o + 2]) * .85; var w := mini(int(hh * nah[o + 5] * 3.8), 255)
				for cz in range(maxi(int((z - r + 2048.0) / ZELLE), 0), mini(int((z + r + 2048.0) / ZELLE), NZ - 1) + 1):
					for cx in range(maxi(int((x - r + 1536.0) / ZELLE), 0), mini(int((x + r + 1536.0) / ZELLE), NX - 1) + 1):
						var q := cz * NX + cx; if h[q] < w: h[q] = w; a[q] = 2
	for b: Dictionary in haeuser:
		var p := PackedVector2Array(); var lo := Vector2.INF; var hi := -Vector2.INF; var w := mini(int(float(b.h) * 4.0), 255)
		for v: Array in b.p: var t := Vector2(v[0], v[1]); p.append(t); lo = lo.min(t); hi = hi.max(t)
		for cz in range(maxi(int((lo.y + 2048.0) / ZELLE), 0), mini(int((hi.y + 2048.0) / ZELLE), NZ - 1) + 1):
			for cx in range(maxi(int((lo.x + 1536.0) / ZELLE), 0), mini(int((hi.x + 1536.0) / ZELLE), NX - 1) + 1):
				if Geometry2D.is_point_in_polygon(Vector2((cx + .5) * ZELLE - 1536.0, (cz + .5) * ZELLE - 2048.0), p): var q := cz * NX + cx; h[q] = maxi(w, 1); a[q] = 1
	_art = a; _hoch = h; _mit_baum = baum.size() > 0

## Strahlen in alle Richtungen: hoechster Winkel, dazu was dort steht. Zeile 1: Wand/Laub + Oberkante (Sinus des Winkels), Zeile 2: Dach + Traufkante
func _rechne(ort: Vector3, licht: Vector3, himmel: Vector3, sonne: Vector3, nacht: float, gel: PackedFloat32Array, haeuser: Array, baum: Array) -> void:
	if _hoch.is_empty() or (baum.size() and not _mit_baum): _raster(haeuser, baum)
	var f := PackedFloat32Array(); f.resize(N * 8); var mb := Vector3.ZERO; var mn := 0.0; var bel: PackedByteArray = baum[3] if baum.size() else PackedByteArray(); var nachtl := Vector3(.030, .022, .014) * nacht; var y0 := ort.y
	for i in N:
		var w := (i + .5) / N * TAU - PI; var rx := cos(w); var rz := sin(w); var d := 2.5; var best := .035; var art := 3; var weit := 300.0
		while d < 340.0:
			var cx := int((ort.x + rx * d + 1536.0) / ZELLE); var cz := int((ort.z + rz * d + 2048.0) / ZELLE)
			if cx < 0 or cz < 0 or cx >= NX or cz >= NZ: break
			var q := cz * NX + cx; var a := _art[q]; var gr := gel[mini(cz * 2 + 1, 2048) * 1537 + cx * 2 + 1] - y0
			if d < 60.0 and a != 1 and bel.size(): var bb := bel[q]; var g := 1.0 / (d + 4.0); mb += (GRUND[3] if bb & 4 else (GRUND[2] if bb & 2 else (GRUND[1] if bb & 1 else GRUND[0]))) * g; mn += g
			if a != 2 or d > 7.0:
				var t := (gr + _hoch[q] * .25) / d; if t > best: best = t; art = a if a > 0 else 3; weit = d
			d += maxf(2.0, d * .07)
		var s := best / sqrt(1.0 + best * best); var o := i * 4; var o2 := (N + i) * 4; var gegen := -(rx * sonne.x + rz * sonne.z); var auf := maxf(sonne.y, 0.0); var traufe := 1.0; var c := Vector3.ZERO; var c2 := Vector3.ZERO
		match art:
			1:      # Hauswand schaut zu uns: hell, wenn die Sonne hinter uns steht. Das Dach darueber bekommt mehr Licht von oben
				c = PUTZ * (licht * maxf(gegen, 0.0) * .8 * float(auf > 0.0) + himmel * .75 + licht * auf * .06); c2 = DACH * (licht * maxf(gegen * .5 + auf * .8, 0.0) + himmel); traufe = s * .66; c += nachtl * 1.4
			2: c = LAUB * (licht * (maxf(gegen, 0.0) * .7 + auf * .45 + .12) + himmel * .9); c2 = c
			_: c = HANG * (licht * auf + himmel); c2 = c
		var f_ := 1.0 - exp(-weit / 900.0); c = c.lerp(himmel * 1.4, f_) + nachtl * .15; c2 = c2.lerp(himmel * 1.4, f_) + nachtl * .1
		f[o] = c.x; f[o + 1] = c.y; f[o + 2] = c.z; f[o + 3] = s; f[o2] = c2.x; f[o2 + 1] = c2.y; f[o2 + 2] = c2.z; f[o2 + 3] = traufe
	_erg = {f = f, b = mb / mn if mn > 0.0 else Vector3(.105, .115, .062)}
