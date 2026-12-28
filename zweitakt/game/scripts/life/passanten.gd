extends Node3D
## FUSSGAENGER rund um die Kamera, vor allem in der Altstadt und beim McDonald's. Sie benehmen sich wie echte Leute:
##   · sie bleiben auf dem Gehweg und gehen dort an der Hausseite aneinander vorbei
##   · ueber die Strasse nur geradeaus an Zebrastreifen, Ampeln oder einer kurzen Stelle: stehen bleiben, links und rechts schauen, auf eine Luecke warten, gehen
##   · kommt ein Moped auf den Gehweg, bleiben sie stehen und treten zur Hausseite zurueck. Nie auf die Fahrbahn, nie auf ein Fahrzeug zu
##   · der Blick folgt lauten Mopeds; manche gehen zu zweit, reden, telefonieren, joggen oder sitzen auf einer Bank
## Es wird nie jemand verletzt: sie haben keinen Koerper, und wer doch zu dicht am Moped waere, wird daneben geschoben.
const Leute := preload("res://scripts/life/leute.gd")
const HOECHSTENS := 34
const R_WEG := 135.0
enum {GEHEN, STEHEN, WARTEN, SPRUNG, SCHIMPFEN, FLUCHT, SITZEN}          ## SPRUNG = tritt gerade zurueck, SCHIMPFEN = schaut dem Fahrzeug nach
enum {STELLE, ZEBRA, AMPEL}                                             ## Arten von Uebergaengen
## Orte mit viel Betrieb: [Mitte, Radius, Gewicht]
const BELEBT := [[Vector2(-56, 893), 170.0, 1.0], [Vector2(489, -1212), 110.0, 1.0], [Vector2(15, 1080), 160.0, .55]]
const RUFE := ["Vorsicht!", "Oh, das war knapp.", "Langsam bitte!", "Hier ist der Gehweg.", "Bitte aufpassen!"]
const RUFE_LEISE := ["Schönes Moped!", "Ist das eine Simson?", "So eins hatte ich früher auch.", "Guten Tag!", "Gute Fahrt!"]
const VOR_ZEIT := 1.1                          ## Sicherheit beim Ueberqueren: so viele Sekunden, bevor jemand kommt, sind sie drueben

class Fuss extends RefCounted:
	var f: Leute.Figur; var weg := 0; var ri := 1; var s := 0.0; var l := 1.0; var v := 1.3; var tempo := 0.0; var seite := 0.0; var seite_z := 0.0
	var st := GEHEN; var t := 0.0; var p := Vector3.ZERO; var gier := 0.0; var gier_z := 0.0; var y_z := 0.0; var pruef := 0.0; var fahrbahn := false
	var sp_w := -1; var sp_i := 0; var sp_a := 0.0; var sp_l := 0.0; var sp_r := Vector2.ZERO; var rest := 0.0          ## gemerktes Wegstueck (Weg, Nummer, Anfang, Laenge, Richtung); gesammelte Zeit
	var luecke := false; var auto: RefCounted = null; var spr_v := Vector2.ZERO; var spr_b := Vector2.ZERO; var partner: Fuss = null; var jogger := false; var bild := 0.0
	# Ueberqueren
	var quert := false; var qa := Vector2.ZERO; var qb := Vector2.ZERO; var ql := 0.0; var qs := 0.0; var qz: Array = []; var qart := STELLE; var qamp := -1; var qhalt := false; var qzur := false; var qmuss := false; var naechste := 0.0; var geduld := 0.0
	var aussen := 0.0; var quer_z := .3; var achtung := 0.0; var schaut := Vector2.INF; var stil := .3; var mit: Fuss = null; var vor: Fuss = null; var bank := -1; var gerufen := false; var bitte := false; var um := 0.0; var um_t := 0.0; var kopf_v := 0.0
var leben: Node = null
var leute: Array[Fuss] = []
var statistik := {gesetzt = 0, spruenge = 0, zu_nah = 0, quer = 0, gewartet = 0, zurueck = 0}
var bilder := true
var dichte := 1.0
var _pool := {}; var _rng := RandomNumberGenerator.new(); var _mitte := PackedVector2Array(); var _lang := PackedFloat32Array(); var _nah: PackedInt32Array = []; var _nah_t := 0.0; var _nach_t := 0.0; var _stunde := 15.0; var _regen := false; var _ruf_t := 20.0; var _erst := true; var _namen: Array = []; var _t := 0.0; var _kam := Vector3(1e6, 0, 0)
var _aus := PackedFloat32Array()               ## je Weg: +1 = Hausseite liegt rechts (in Zaehlrichtung), -1 links, 0 = Fussweg ohne Strasse, 9 = noch nicht bestimmt
var _raster := {}                              ## 4-m-Zelle -> Punktnummern der Gehwege
var _pw := PackedInt32Array(); var _ps := PackedFloat32Array()             ## Punkt -> Weg und Meter
var _stellen := {}                             ## Weg -> [[s, Weg drueben, s drueben, Art, Ampel], ...]
var _ende := {}                                ## Wegende -> [[Anschluss, quer ueber die Strasse?], ...]
var _fahr: Array = []                          ## je Weg: Stellen, wo er selbst ueber eine Strasse fuehrt: [[von, bis, Art, Ampel], ...]
var _klar := PackedFloat32Array()              ## je Wegende: Meter, bis zu denen man gehen kann, ohne auf der Fahrbahn zu stehen
var _spurab := PackedFloat32Array()            ## je Gehwegpunkt: Abstand der Fahrlinie, zur Hausseite hin gezaehlt (99 = keine in der Naehe, 98 = eine quer dazu)
var _luft := PackedFloat32Array()              ## je Gehwegpunkt: Platz bis zur Hauswand auf der Hausseite
const RAND := 2.05                             ## so weit neben der Fahrlinie (Mitte der Autos) geht man, wenn Platz ist
var _auftrag := -1; var bereit := false
var _osm: Array = []; var _rot := {}; var _baenke: Array = []; var _bank_da := {}

func setup(l: Node) -> void:
	leben = l; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; _rng.randomize()
	if not Leute.da(): return
	Events.graphics_changed.connect(Leute.guete); Leute.guete(str(Game.settings.get("preset", "hoch")))
	_namen = Leute.namen(); bilder = l.bilder; _pw.resize(l.netz.gang.size()); _ps.resize(l.netz.gang.size()); var nr := 0
	for w: Array in l.netz.wege:
		var a := 0.0; var g0 := int(w[0])
		for i in int(w[1]):
			if i > 0: a += l.netz.gang[g0 + i - 1].distance_to(l.netz.gang[g0 + i])
			_pw[g0 + i] = nr; _ps[g0 + i] = a; var c := Vector2i((l.netz.gang[g0 + i] / 4.0).floor())
			if not _raster.has(c): _raster[c] = PackedInt32Array()
			_raster[c].append(g0 + i)
		_lang.append(a); _mitte.append(l.netz.gang[g0 + int(w[1]) / 2]); nr += 1
	_aus.resize(nr); _aus.fill(9.0)
	var karte: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json"))
	if karte is Dictionary: for q: Array in karte.get("pts", []): if str(q[0]) == "crossing": _osm.append([Vector2(q[1], q[2]), AMPEL if q[-1] == "traffic_signals" else (ZEBRA if q[-1] in ["marked", "uncontrolled", "zebra"] else STELLE)])
	_fahr.resize(nr); _zu.resize(nr); _sack.resize(nr * 2); _klar.resize(nr * 2); _spurab.resize(_pw.size()); _luft.resize(_pw.size())
	for c in range(l.netz.spuren, l.netz.teile.size()):
		if not l.netz.gut[c]: continue
		for k in l.netz._n[c]:
			var z := Vector2i((l.netz.flach(c, k) / 4.0).floor())
			if not _bahnen.has(z): _bahnen[z] = PackedInt32Array()
			_bahnen[z].append(c); _bahnen[z].append(k)
	if bilder: _auftrag = WorkerThreadPool.add_task(_vorrechnen, false, "Gehwege")                 # im Hintergrund: Uebergaenge, Hausseiten, Anschluesse
	else: _vorrechnen(); bereit = true
	if bilder and is_inside_tree(): for n: String in _namen: Leute.person(n); await get_tree().process_frame
	_baenke_suchen()
func _exit_tree() -> void:
	if _auftrag >= 0: WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1
func _vorrechnen() -> void:
	for w in _lang.size(): _hausseite(w); _querungen(w); _raender(w); _enge(w)
	for w in _lang.size(): _uebergaenge(w)
	for e in _lang.size() * 2: _anschluesse(e)
func _raender(w: int) -> void:
	var g: PackedVector2Array = leben.netz.gang; var a := int(leben.netz.wege[w][0]); var n := int(leben.netz.wege[w][1]); var au := _aus[w] if _aus[w] != 0.0 else 1.0
	for i in range(a, a + n):
		var r := (g[mini(i + 1, a + n - 1)] - g[maxi(i - 1, a)]).normalized(); var hs := _re(r) * au; var sp := _spur(g[i], 2.6); _luft[i] = _wand(g[i], hs)
		_spurab[i] = 99.0 if sp.is_empty() else 98.0 if absf((sp.dir as Vector2).dot(r)) < .5 else (g[i] - (sp.pos as Vector2)).dot(hs)
## Enge Gassen: wo zwischen Hauswand und Autos kein Mensch passt, geht auch keiner. Vom Weg bleibt das laengste gute Stueck, davor kehrt man um.
const PLATZ := 1.2
var _zu := PackedByteArray(); var _sack := PackedByteArray()             ## Weg ganz gesperrt · Wegende ohne Anschluss
func _enge(w: int) -> void:
	var n := _lang.size(); var g0 := int(leben.netz.wege[w][0]); var s := 0.0; var von := -1.0; var bv := 0.0; var bb := -1.0; var a: float = _klar[w]; var b: float = _klar[w + n]; var alles := true; var bis := 0.0; var g: PackedVector2Array = leben.netz.gang; var m := int(leben.netz.wege[w][1])
	for i in m:
		if i > 0: s += g[g0 + i - 1].distance_to(g[g0 + i])
		if s < a - .5 or s > b + .5: continue
		var gut: bool = _spurab[g0 + i] > 98.5 or _fahr[w].any(func(x: Array) -> bool: return s > x[0] - .6 and s < x[1] + .6) or _neben(w, g0 + i, i, m) >= PLATZ and not (_aus[w] == 0.0 and absf(_spurab[g0 + i]) < PLATZ)          # Fussweg laeuft schraeg in die Strasse: er endet am Rand
		if gut:
			if von < 0.0: von = s
			bis = s
			if bis - von > bb - bv: bv = von; bb = bis
		else: von = -1.0; alles = false
	if alles: return
	if bb - bv < 6.0: _zu[w] = 1; _klar[w] = _lang[w]; _klar[w + n] = 0.0; return
	if bv > a + 1.0: _klar[w] = bv; _sack[w] = 1 if bv > a + 6.0 else 0
	if bb < b - 1.0: _klar[w + n] = bb; _sack[w + n] = 1 if bb < b - 6.0 else 0
func _neben(w: int, gp: int, i: int, m: int) -> float:                            ## so weit neben der Fahrlinie geht man an diesem Gehwegpunkt
	var g: PackedVector2Array = leben.netz.gang; var ab: float = _spurab[gp]; var laengs := ab < 90.0; var hi := clampf(_luft[gp] - .42, 0.0, 2.6 if laengs else 1.1); var q := minf(.3, hi); var hs := _re((g[gp + mini(1, m - 1 - i)] - g[gp - mini(1, i)]).normalized()) * (_aus[w] if _aus[w] != 0.0 else 1.0)
	if laengs: q = maxf(q, minf(hi, RAND - ab)) if _aus[w] != 0.0 or ab >= 0.0 else maxf(-2.4, minf(q, -RAND - ab))
	return _abstand(g[gp] + hs * q)
## Wo fuehrt der Weg selbst ueber eine Fahrbahn? Endet er mitten auf der Strasse, gilt der letzte Punkt davor als Ende.
func _querungen(w: int) -> void:
	var l: Array = []; var n := _lang.size(); var ga: int = leben.netz.wege[w][2]; var g: float = _lang[w]; var von := -1.0; var quer := false; var s := 0.0; _klar[w] = 0.0; _klar[w + n] = g
	while s <= g + .99:
		var o := _ort(w, minf(s, g)); var sp := _spur(o[0], 1.75); var x: bool = not sp.is_empty() and absf((sp.dir as Vector2).dot(o[1])) < .62; var drin: bool = x if ga == 2 else not sp.is_empty()
		if drin and s <= g - .01:
			if von < 0.0: von = s; quer = false
			quer = quer or x
		elif von >= 0.0:
			var a := maxf(0.0, von - .7); var b := minf(g, s + (.0 if s <= g - .01 else 1.0)); von = -1.0
			if quer and b - a < 16.0:
				if a <= .8: _klar[w] = b
				elif b >= g - .8: _klar[w + n] = a
				else: var m: Vector2 = _ort(w, (a + b) * .5)[0]; var art := _osm_art(m, 6.0); l.append([a, b, art, _ampel_bei(m) if art == AMPEL else -1])
		s += 1.0
	if _klar[w + n] - _klar[w] < 2.0: _klar[w] = 0.0; _klar[w + n] = g
	_klar[w] = _zurueck(w, _klar[w], 1.0); _klar[w + n] = _zurueck(w, _klar[w + n], -1.0)
	for x: Array in l: x[0] = _zurueck(w, x[0], -1.0); x[1] = _zurueck(w, x[1], 1.0)
	_fahr[w] = l
## Wartepunkt: liegt er in der Bahn der Autos, auf dem eigenen Weg so weit zurueck, bis WARTE m frei sind (hoechstens 6 m, sonst bleibt er und zaehlt als eng)
const WARTE := 1.6
func _zurueck(w: int, s: float, ri: float) -> float:
	for i in 21:
		var x := s + ri * i * .3
		if x < 0.0 or x > _lang[w]: break
		if _abstand(_ort(w, x)[0]) >= WARTE: return x
	return s
## Meter bis zur naechsten Fahrlinie, Kreuzungen mitgezaehlt (3 = keine in der Naehe)
func _abstand(p: Vector2) -> float: var o := _spur(p, 3.25); return minf(3.0, float(o.d)) if not o.is_empty() else 3.0
func _osm_art(m: Vector2, weit: float) -> int:
	var bd := weit; var art := STELLE
	for z: Array in _osm: if m.distance_to(z[0]) < bd: bd = m.distance_to(z[0]); art = z[1]
	return ZEBRA if art == AMPEL and _ampel_bei(m) < 0 else art
func _ampel_bei(m: Vector2) -> int:
	var u: PackedInt32Array = leben.netz.umkreis(m, 14.0)
	for k in range(0, u.size(), 2): if u[k] < leben.netz.spuren and leben.netz.teile[u[k]].amp != null and leben.netz.flach(u[k], u[k + 1]).distance_to(m) < 30.0: return int(leben.netz.teile[u[k]].amp[0])
	return -1
func _drauf(w: int, s: float) -> bool: return s < _klar[w] or s > _klar[w + _lang.size()] or _fahr[w].any(func(x: Array) -> bool: return s > x[0] - .5 and s < x[1] + .5)

func zeit(h: float, _n: bool) -> void: _stunde = h
func wetter(k: String) -> void: _regen = k in ["regen", "gewitter"]

# ================================================================ Weg
func _ort(w: int, s: float) -> Array:           ## [Ort, Richtung]
	var g: PackedVector2Array = leben.netz.gang; var x: Array = leben.netz.wege[w]; var i := int(x[0]); var e := i + int(x[1]) - 1
	while i < e - 1:
		var d := g[i].distance_to(g[i + 1])
		if s <= d: break
		s -= d; i += 1
	var r := g[i + 1] - g[i]; var q := r.length(); r = r / maxf(q, .001); return [g[i] + r * clampf(s, 0.0, q), r]
## Wie _ort, aber merkt sich das Wegstueck des Fussgaengers: kein Suchen vom Anfang, keine neue Liste
func _ort_f(f: Fuss) -> Vector2:                ## Ort; die Richtung steht danach in f.sp_r
	var g: PackedVector2Array = leben.netz.gang
	if f.sp_w != f.weg or f.s < f.sp_a or f.s > f.sp_a + f.sp_l:
		var x: Array = leben.netz.wege[f.weg]; var i := int(x[0]); var e := i + int(x[1]) - 1; var s := f.s; var a := 0.0; var d := g[i].distance_to(g[i + 1])
		while i < e - 1 and s > d: s -= d; a += d; i += 1; d = g[i].distance_to(g[i + 1])
		f.sp_w = f.weg; f.sp_i = i; f.sp_a = a if a > 0.0 else -1e9; f.sp_l = d if a > 0.0 else 1e9 + d; f.sp_r = (g[i + 1] - g[i]) / maxf(d, .001)
		if i >= e - 1: f.sp_l = 3e9
	var a0 := maxf(f.sp_a, 0.0); return g[f.sp_i] + f.sp_r * clampf(f.s - a0, 0.0, g[f.sp_i].distance_to(g[f.sp_i + 1]))
func _boden(p: Vector2, y := INF) -> float: return leben.netz.boden.ground_y(p.x, p.y, y) if leben.netz.boden else 0.0
static func _re(r: Vector2) -> Vector2: return Vector2(-r.y, r.x)
func _strasse(p: Vector2, weit: float) -> bool: return not _spur(p, weit).is_empty()
## Naechste Fahrlinie, auch die Bahnen ueber Kreuzungen (die kennt naechste_spur nicht): {pos, dir, d}
func _spur(p: Vector2, weit: float) -> Dictionary:
	var o: Dictionary = leben.netz.naechste_spur(p, Vector2.ZERO, weit, true); var bd: float = o.d if not o.is_empty() else weit - .25; var c := Vector2i((p / 4.0).floor()); var bi := Vector2i(-1, 0); bd *= bd
	for y in range(c.y - 1, c.y + 2): for x in range(c.x - 1, c.x + 2):
		var l: PackedInt32Array = _bahnen.get(Vector2i(x, y), LEER)
		for i in range(0, l.size(), 2): var d: float = leben.netz.flach(l[i], l[i + 1]).distance_squared_to(p); if d < bd: bd = d; bi = Vector2i(l[i], l[i + 1])
	if bi.x < 0: return o
	var a: Vector2 = leben.netz.flach(bi.x, maxi(0, bi.y - 1)); var b: Vector2 = leben.netz.flach(bi.x, bi.y + 1); return {pos = leben.netz.flach(bi.x, bi.y), dir = (b - a).normalized(), d = sqrt(bd), id = bi.x}
const LEER: PackedInt32Array = []
var _bahnen := {}                              ## 4-m-Zelle -> [Verbindung, Punkt, ...]
var _kreuz := {}                               ## Uebergang -> {Teil: [Meter auf dem Teil, Meter auf dem Uebergang]}
## Welche Fahrlinien kreuzen die Linie a-b, und wo?
func _kreuzt(a: Vector2, b: Vector2) -> Dictionary:
	var key := Vector4i(roundi(a.x * 4.0), roundi(a.y * 4.0), roundi(b.x * 4.0), roundi(b.y * 4.0))
	if _kreuz.has(key): return _kreuz[key]
	var o := {}; _kreuz[key] = o; var n: RefCounted = leben.netz; var l := a.distance_to(b); var r := (b - a) / maxf(l, .01); var a2 := a - r * .9; var b2 := b + r * .9; var u: PackedInt32Array = n.umkreis((a + b) * .5, l * .5 + 8.0); var verb := {}
	for i in range(0, u.size(), 2):
		var t := u[i]
		if not n.gut[t]: continue
		for c: int in n.nx[t]: if n.gut[c]: verb[c] = true
		if o.has(t) or n.flach(t, u[i + 1]).distance_squared_to(a) > 900.0: continue
		for k in range(maxi(0, u[i + 1] - 4), mini(n._n[t] - 1, u[i + 1] + 5)):
			var x: Variant = Geometry2D.segment_intersects_segment(n.flach(t, k), n.flach(t, k + 1), a2, b2)
			if x != null: o[t] = [(k + n.flach(t, k).distance_to(x) / maxf(n.flach(t, k).distance_to(n.flach(t, k + 1)), .01)) / n._st[t], clampf((x - a).dot(r), 0.0, l)]; break
	for c: int in verb:
		if n.flach(c, 0).distance_squared_to(a) > 2500.0: continue
		for k in n._n[c] - 1:
			var x: Variant = Geometry2D.segment_intersects_segment(n.flach(c, k), n.flach(c, k + 1), a2, b2)
			if x != null: o[c] = [(k + n.flach(c, k).distance_to(x) / maxf(n.flach(c, k).distance_to(n.flach(c, k + 1)), .01)) / n._st[c], clampf((x - a).dot(r), 0.0, l)]; break
	return o
func _wand(p: Vector2, d: Vector2) -> float: return leben.verkehr.nz.wand_rechts(p, d)            ## Meter bis zur Hauswand in Richtung d

## Auf welcher Seite des Weges liegen die Haeuser (weg von der Strasse)?
func _hausseite(w: int) -> float:
	if _aus[w] < 5.0: return _aus[w]
	var sum := 0.0
	if int(leben.netz.wege[w][2]) != 1:
		for u: float in [.2, .5, .8]:
			var o := _ort(w, _lang[w] * u); var p: Vector2 = o[0]; var r: Vector2 = o[1]; var a: Dictionary = leben.netz.naechste_spur(p, r, 9.0); var b: Dictionary = leben.netz.naechste_spur(p, -r, 9.0)
			if a.is_empty() and b.is_empty(): continue
			var m: Vector2 = a.pos if b.is_empty() else (b.pos if a.is_empty() else (a.pos + b.pos) * .5); sum += signf((p - m).dot(_re(r)))
	_aus[w] = signf(sum); return _aus[w]

## Uebergaenge an diesem Weg: zuerst die echten (Zebra, Ampel, abgesenkte Stelle), dazu alle 45 m eine kurze, gerade Stelle abseits der Kreuzungen
func _uebergaenge(w: int) -> Array:
	if _stellen.has(w): return _stellen[w]
	var l: Array = []; _stellen[w] = l; var au := _hausseite(w)
	if int(leben.netz.wege[w][2]) != 0 or au == 0.0: return l
	var s := 0.0
	for z: Array in _osm:
		var q: Vector2 = z[0]
		if q.distance_to(_mitte[w]) > _lang[w] * .5 + 12.0: continue
		var bs := -1.0; var bd := 9.0; s = 0.0
		while s <= _lang[w]:
			var d: float = (_ort(w, s)[0] as Vector2).distance_to(q)
			if d < bd: bd = d; bs = s
			s += 1.0
		if bs > .5 and bs < _lang[w] - .5: _stelle_dazu(l, w, bs, au, int(z[1]))
	s = 14.0
	while s < _lang[w] - 14.0:
		if l.all(func(x: Array) -> bool: return absf(x[0] - s) > 28.0): _stelle_dazu(l, w, s, au, STELLE)
		s += 15.0
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0]); return l
func _stelle_dazu(l: Array, w: int, s: float, au: float, art: int) -> void:
	var o := _ort(w, s); var p: Vector2 = o[0]; var n := _re(o[1]) * -au; var d := 5.0; var z := -1; var g: PackedVector2Array = leben.netz.gang
	while d < 14.0 and z < 0:                                                                     # geradeaus hinueber: wo ist der Gehweg gegenueber?
		var q := p + n * d; var c := Vector2i((q / 4.0).floor()); var bd := .9
		for y in range(c.y - 1, c.y + 2): for x in range(c.x - 1, c.x + 2): for k in _raster.get(Vector2i(x, y), PackedInt32Array()):
			if _pw[k] != w and int(leben.netz.wege[_pw[k]][2]) == 0 and g[k].distance_to(q) < bd: bd = g[k].distance_to(q); z = k
		d += .5
	if z < 0: return
	var m := (p + g[z]) * .5; var sp: Dictionary = leben.netz.naechste_spur(m, Vector2.ZERO, 3.5, true)
	if sp.is_empty() or absf((sp.dir as Vector2).dot((g[z] - p).normalized())) > .45: return
	var t := int(sp.id); var amp := -1
	if art == STELLE and (t >= leben.netz.spuren or leben.netz.teile[t].j or float(sp.s) < 13.0 or leben.netz.l[t] - float(sp.s) < 15.0 or float(sp.tempo) > 16.0): return      # nicht in der Kreuzung, im Kreisel oder ausserorts
	if art == AMPEL:
		amp = _ampel_bei(m)
		if amp < 0: art = ZEBRA
	if _drauf(w, s) or _drauf(_pw[z], _ps[z]) or _abstand(p) < 1.4 or _abstand(g[z]) < 1.4: return
	l.append([s, _pw[z], _ps[z], art, amp])

## Anschluesse am Wegende: welche fuehren ueber eine Strasse, und ist die Stelle dafuer gut genug?
func _anschluesse(ende: int) -> Array:
	if _ende.has(ende): return _ende[ende]
	var l: Array = []; _ende[ende] = l; var n := _lang.size(); var w0 := ende % n; var a: Vector2 = _ort(w0, _klar[ende])[0]; var haus: Callable = leben.verkehr.nz._drin
	if _sack[ende]: return l
	for j in leben.netz.an[ende]:
		var w := int(j) % n
		if w == w0 or _lang[w] < 3.0 or _zu[w] or _sack[int(j)]: continue
		var b: Vector2 = _ort(w, _klar[int(j)])[0]; var d := a.distance_to(b); var quer := false; var schraeg := false
		for k in range(1, int(d / .7)):
			var q := a.lerp(b, k * .7 / d); var sp := _spur(q, 1.7)
			if not sp.is_empty():
				quer = true; if absf((sp.dir as Vector2).dot((b - a) / d)) > .62: schraeg = true
			elif haus.call(q): schraeg = true; quer = true; break                                      # da steht ein Haus dazwischen
		if quer and (schraeg or d > 13.0 or _abstand(a) < 1.3 or _abstand(b) < 1.3): continue
		l.append([int(j), quer])
	return l

func _belebt(p: Vector2) -> float:
	var g := .16
	for b: Array in BELEBT: g = maxf(g, float(b[2]) * clampf(1.6 - p.distance_to(b[0]) / float(b[1]), 0.0, 1.0))
	return g
func _soll(kam: Vector2) -> int:
	var tag := .12 if _stunde < 5.5 or _stunde > 23.0 else (.35 if _stunde < 7.0 or _stunde > 20.5 else 1.0)
	return int(round(HOECHSTENS * dichte * clampf(.35 + _belebt(kam) * .75, 0.0, 1.0) * tag * (.45 if _regen else 1.0)))

func _setzen(kam: Vector3, blick: Vector3) -> void:
	if _nah.is_empty(): return
	if not _regen and _rng.randf() < .06 and _auf_bank(kam, blick): return
	var w := _nah[_rng.randi() % _nah.size()]; var m := _mitte[w]
	if _rng.randf() > _belebt(m): return
	var s := _rng.randf() * _lang[w]
	if _drauf(w, s): return
	var o := _ort(w, s); var p: Vector2 = o[0]; var d := Vector3(p.x - kam.x, 0, p.y - kam.z); var a := d.length()
	if a > R_WEG - 15.0 or a < 8.0 or not _erst and (a < 28.0 or a < 85.0 and d.normalized().dot(blick) > .3): return
	for x in leute: if Vector2(x.p.x, x.p.z).distance_squared_to(p) < 9.0: return
	var zu_zweit := leute.size() < HOECHSTENS - 1; var z := _rng.randf(); var ri := 1 if _rng.randf() < .5 else -1; var f := _neu(w, s, ri)
	if f == null: return
	var au := _hausseite(w); var r: Vector2 = (o[1] as Vector2) * ri; var hs := _re(o[1]) * (au if au != 0.0 else 1.0)      # hs = Richtung Hauswand
	if f.f.art == "laeuferin": f.jogger = true; f.v = _rng.randf_range(2.6, 3.1); return
	var platz := _platz(p, hs) if z < .13 or z >= .36 and z < .46 else 0.0
	if z < .13 and zu_zweit and au != 0.0 and platz > .4:                                         # stehen beisammen und reden, an der Hausseite
		var g := _neu(w, s, ri); var mi := p + hs * (platz - .1); f.partner = g; g.partner = f; f.st = STEHEN; g.st = STEHEN; f.t = _rng.randf_range(25, 90); g.t = f.t; var e: Vector2 = o[1]
		f.p = _p3(mi - e * .55); g.p = _p3(mi + e * .55); f.gier = atan2(-e.x, -e.y); g.gier = atan2(e.x, e.y); f.gier_z = f.gier; g.gier_z = g.gier; f.f.clip("reden", .01); g.f.clip("zuhoeren" if g.f.p.clips.has("zuhoeren") else "reden", .01); g.f.eile = f.f.eile; f.f.t = _rng.randf(); g.f.t = f.f.t          # beide aus derselben Aufnahme: einer redet, der andere reagiert im selben Moment
	elif z < .36 and zu_zweit:                                                                  # gehen zu zweit nebeneinander
		var g := _neu(w, s, ri); g.vor = f; f.mit = g; f.v = minf(f.v, g.v) * .94; g.v = f.v; g.p = _p3(p + hs * .62)
	elif z >= .36 and z < .46 and platz >= 0.0: f.st = STEHEN; f.t = _rng.randf_range(10, 40); f.f.clip("handy", .01); f.p = _p3(p + hs * platz); f.gier = atan2(hs.x, hs.y) + _rng.randf_range(-.7, .7); f.gier_z = f.gier
## So weit neben dem Weg zur Hausseite hin steht man gut: nicht an der Wand, nicht auf der Fahrbahn (-1 = hier ist kein Platz)
func _platz(p: Vector2, hs: Vector2) -> float:
	var luft := _wand(p, hs) - .5; var o := .6
	while o <= minf(luft, 2.2) + .01:
		if not _strasse(p + hs * o, 2.0): return o
		o += .3
	return maxf(0.0, minf(luft, .6)) if not _strasse(p, 2.0) else -1.0
func _p3(p: Vector2) -> Vector3: return Vector3(p.x, _boden(p), p.y)

# ---------------------------------------------------------------- Baenke
func _baenke_suchen() -> void:
	var w: Variant = leben.get("_welt"); var pr: Variant = w.sys.get("props") if w and w.get("sys") is Dictionary else null
	if pr == null or not pr.art.has("bank") or _namen.is_empty() or not Leute.person(_namen[0]).clips.has("sitzen"): return
	var o: Object = pr.art.bank
	for t in o.buf.size() / 16:
		var x: Transform3D = pr._xf(o.buf, t); var p := Vector2(x.origin.x, x.origin.z)
		if not _strasse(p, 2.2): _baenke.append([p, -x.basis.z.normalized(), x.origin.y])                          # die Lehne ist bei +z
func _auf_bank(kam: Vector3, blick: Vector3) -> bool:
	if _baenke.is_empty(): return false
	var i := _rng.randi() % _baenke.size(); var b: Array = _baenke[i]; var d := Vector3(b[0].x - kam.x, 0, b[0].y - kam.z); var a := d.length()
	if a > R_WEG - 15.0 or _bank_da.has(i) or not _erst and (a < 28.0 or a < 85.0 and d.normalized().dot(blick) > .3): return false
	var wo := -1; var bd := 900.0
	for w in _nah: if _mitte[w].distance_squared_to(b[0]) < bd: bd = _mitte[w].distance_squared_to(b[0]); wo = w
	if wo < 0: return false
	var f := _neu(wo, _lang[wo] * .5, 1)
	if f == null: return false
	var vorn: Vector3 = b[1]; var u := Vector2(vorn.z, -vorn.x) * _rng.randf_range(-.4, .4)
	f.st = SITZEN; f.t = _rng.randf_range(60, 200); f.bank = i; _bank_da[i] = true; f.p = Vector3(b[0].x + u.x, _boden(b[0]), b[0].y + u.y); f.y_z = f.p.y; f.gier = atan2(-vorn.x, -vorn.z); f.gier_z = f.gier; f.f.clip(["sitzen", "sitzen", "sitzen_handy"].pick_random(), .01); f.f.transform = Transform3D(Basis(Vector3.UP, f.gier), f.p); return true

func _neu(w: int, s: float, ri: int) -> Fuss:
	var im := {}
	for x in leute: im[x.f.art] = int(im.get(x.f.art, 0)) + 1
	var n: String = _namen[_rng.randi() % _namen.size()]
	for _i in 3:                                                                               # gleiche Leute moeglichst nicht doppelt
		var q: String = _namen[_rng.randi() % _namen.size()]
		if int(im.get(q, 0)) < int(im.get(n, 0)): n = q
	if n == "laeuferin" and (_stunde < 6.5 or _stunde > 21.0): n = "parka"
	var f := Fuss.new(); var l: Array = _pool.get(n, [])
	if l.is_empty(): f.f = Leute.bringe(n, self)
	else: f.f = l.pop_back(); f.f.visible = true
	if f.f == null: return null
	var o := _ort(w, s); f.weg = w; f.s = s; f.l = _lang[w]; f.ri = ri; var ga: Dictionary = f.f.p.clips.get("gehen", {}); f.v = float(ga.v) * _rng.randf_range(.90, 1.08) if ga.has("v") else _rng.randf_range(1.05, 1.5) * (.72 if n in ["opa", "oma"] else 1.0); f.stil = _rng.randf_range(.1, .55); f.quer_z = f.stil; f.aussen = _hausseite(w); f.naechste = _rng.randf_range(4.0, 25.0)
	var r: Vector2 = o[1] * ri; f.seite = f.quer_z * _vz(f); f.seite_z = f.seite; f.p = _p3((o[0] as Vector2) + _re(r) * f.seite); f.y_z = f.p.y; f.gier = atan2(-r.x, -r.y); f.gier_z = f.gier; f.f.clip("gehen", .01); f.f.t = _rng.randf(); f.pruef = _rng.randf() * .2
	f.f.anziehen(_rng.randi()); f.f.groesse = _rng.randf_range(.95, 1.045); f.f.eile = _rng.randf_range(.93, 1.08); f.f.sieh(0.0); leute.append(f); statistik.gesetzt += 1; return f
## Vorzeichen: quer_z zaehlt zur Hausseite hin, seite zaehlt rechts der Gehrichtung
func _vz(f: Fuss) -> float: return f.aussen * f.ri if f.aussen != 0.0 else 1.0
func _weg(f: Fuss) -> void:
	_trennen(f); f.f.visible = false; var n := f.f.art
	if f.bank >= 0: _bank_da.erase(f.bank)
	if not _pool.has(n): _pool[n] = []
	_pool[n].append(f.f); leute.erase(f)
func _trennen(f: Fuss) -> void:
	if f.partner: f.partner.partner = null; f.partner.t = minf(f.partner.t, 2.5); f.partner = null
	if f.mit: _allein(f.mit); f.mit = null
	if f.vor: var a := f.vor; f.vor = null; a.mit = null; _allein(f)
func _allein(f: Fuss) -> void:                   ## ging neben jemandem her und geht jetzt selbst weiter
	var a := f.vor if f.vor else null; f.vor = null
	if a: f.weg = a.weg; f.ri = a.ri; f.s = a.s; f.l = a.l; f.aussen = a.aussen; f.quert = a.quert; f.qa = a.qa; f.qb = a.qb; f.ql = a.ql; f.qs = a.qs; f.qz = a.qz; f.qart = a.qart; f.qamp = a.qamp; f.st = GEHEN if a.st in [SPRUNG, SCHIMPFEN] else a.st

# ================================================================ Hauptschleife
func _process(dt: float) -> void:
	if _namen.is_empty() or leben.verkehr == null: return
	if not bereit:
		if _auftrag < 0 or not WorkerThreadPool.is_task_completed(_auftrag): return
		WorkerThreadPool.wait_for_task_completion(_auftrag); _auftrag = -1; bereit = true
	schritt(minf(dt, .1), leben.verkehr.kamera, leben.verkehr.blick)
func schritt(dt: float, kam: Vector3, blick: Vector3) -> void:
	if kam.distance_squared_to(_kam) > 10000.0: _erst = true; _nah_t = 0.0; _nach_t = 0.0
	_kam = kam; _t += dt; _nah_t -= dt; _nach_t -= dt; _ruf_t -= dt
	if _nah_t <= 0.0:
		_nah_t = 1.0; _nah.clear(); var k := Vector2(kam.x, kam.z)
		for i in _mitte.size(): if _mitte[i].distance_squared_to(k) < R_WEG * R_WEG and _lang[i] > 6.0 and not (bereit and _zu[i]): _nah.append(i)
	if _nach_t <= 0.0:
		_nach_t = .15; var soll := _soll(Vector2(kam.x, kam.z))
		for i in range(leute.size() - 1, -1, -1): if i < leute.size() and (leute[i].p.distance_to(kam) > R_WEG or leute.size() > soll + 4 and leute[i].p.distance_to(kam) > 110.0): _weg(leute[i])
		if leute.size() < soll: for _i in (400 if _erst else 5): if leute.size() < soll: _setzen(kam, blick)
		_erst = false
	_autos_t -= dt
	if _autos_t <= 0.0: _autos_t = .1; _autos.clear(); for w in leben.verkehr.wagen: if w.v > .4 and absf(w.p.x - kam.x) < 130.0 and absf(w.p.z - kam.z) < 130.0: _autos.append(w)
	if _autos_t == .1:
		_rollt.clear(); _folgt.clear()
		var hi: Array = leben.verkehr.hindernisse; var ra: Array = leben.verkehr.raeder
		for i in hi.size(): var h: Array = hi[i]; if int(h[4]) != 3 and (h[1] as Vector2).length() > 2.5: _rollt.append([h[0], h[1], h[3], int(h[4]) == 0 and not _strasse(h[0], 2.0), ra[i].dreh if i < ra.size() else 0.0, i]); if _rollt[-1][3]: _folgen(i, h[0], (h[1] as Vector2).normalized())
	var fuss: Array = leben.verkehr.fuss; fuss.clear()
	for i in range(leute.size() - 1, -1, -1):
		var f := leute[i]; f.pruef -= dt
		if f.pruef <= 0.0: f.pruef += .1 if f.quert or f.p.distance_squared_to(kam) < 3600.0 else .3; _denken(f)
		f.rest += dt; var e2 := f.p.distance_squared_to(kam); var takt := 0.0 if e2 < 1600.0 or f.st == SPRUNG else (.03 if e2 < 4900.0 else .06)          # nah jedes Bild, ab 40 m 30-mal, ab 70 m 15-mal je Sekunde
		if f.rest >= takt: _bewegen(f, f.rest); f.rest = 0.0
		if f.fahrbahn: fuss.append([Vector2(f.p.x, f.p.z), Vector2(-sin(f.gier), -cos(f.gier)) * f.tempo, f.p.y])
		if f.st == WARTEN and f.quert and f.bitte: var m := (f.qa + f.qb) * .5; fuss.append([m, Vector2.ZERO, f.p.y]); fuss.append([f.qa.lerp(f.qb, .28), Vector2.ZERO, f.p.y]); fuss.append([f.qa.lerp(f.qb, .72), Vector2.ZERO, f.p.y])      # am Zebrastreifen halten die Autos an

## Kommt ein Fahrzeug direkt auf den Fussgaenger zu? Liefert die Seite, zu der er ausweichen koennte, oder ZERO. Merkt sich in _wer, wo es ist.
var _wer: Array = [Vector2.ZERO, Vector2.ZERO, [], 0.0]
var _folgt := {}                               ## Mopeds, die gerade einem Gehweg folgen: Nummer -> [Weg, Meter neben dessen Mitte]. In Biegungen weiss man so, wo sie langkommen
func _am_weg(w: int, p: Vector2) -> Array:     ## naechster Punkt des Gehwegs: [Abstand, Ort, Richtung]
	var g: PackedVector2Array = leben.netz.gang; var x: Array = leben.netz.wege[w]; var o := [1e9, p, Vector2.RIGHT]
	for i in range(int(x[0]), int(x[0]) + int(x[1]) - 1):
		var q := Geometry2D.get_closest_point_to_segment(p, g[i], g[i + 1]); var d := q.distance_to(p)
		if d < o[0]: o = [d, q, (g[i + 1] - g[i]).normalized()]
	return o
func _folgen(i: int, p: Vector2, d: Vector2) -> void:
	var bd := 1.4
	for w: int in _nah:
		if _mitte[w].distance_to(p) > _lang[w] * .5 + 2.0: continue
		var o := _am_weg(w, p)
		if o[0] < bd and absf(d.dot(o[2])) > .75: bd = o[0]; _folgt[i] = [w, (p - (o[1] as Vector2)).dot(_re(o[2]))]
func _linie(x: Array, p: Vector2) -> Array:    ## Wo kommt es bei p vorbei? [Ort, Querrichtung]
	var o := _am_weg(x[0], p); var n := _re(o[2]); return [(o[1] as Vector2) + n * float(x[1]), n]
func _gefahr(f: Fuss) -> Vector2:
	var p := Vector2(f.p.x, f.p.z)
	var hs: Array = leben.verkehr.hindernisse; var ra: Array = leben.verkehr.raeder
	for i in hs.size():
		var h: Array = hs[i]
		if int(h[4]) == 3: continue
		var ve: Vector2 = h[1]
		if i < ra.size() and absf(ra[i].dreh) > .12: ve = _biegt(ve, ra[i].dreh, p.distance_to(h[0]))
		var weit := (.8 if f.st == GEHEN and f.achtung > .5 and f.tempo < .5 else 1.25) if int(h[4]) == 0 else 1.6                                      # wer schon am Rand steht, bleibt ruhig
		var a := _nah_dran(p, h[0], ve, weit, float(h[3]) - f.p.y); var e := p - (h[0] as Vector2)
		if a == Vector2.ZERO and _folgt.has(i) and absf(float(h[3]) - f.p.y) < 2.5 and ve.length() > 2.5 and e.dot(ve) > 0.0 and e.length() < ve.length() * 1.05 + 1.2:
			var l := _linie(_folgt[i], p); var q := (p - (l[0] as Vector2)).dot(l[1]); if absf(q) < weit: a = l[1] * (1.0 if q >= 0.0 else -1.0)
		if a != Vector2.ZERO: _wer = [h[0], h[1], _folgt.get(i, []), ra[i].dreh if i < ra.size() else 0.0]; return a
	if f.p.distance_squared_to(_kam) < 10000.0:
		for w in _autos:
			if w.v < .8 or absf(w.p.x - f.p.x) > 32.0 or absf(w.p.z - f.p.z) > 32.0: continue
			var q: Vector2 = Vector2(w.p.x, w.p.z) + w.h * w.bug; var a := _nah_dran(p, q, w.h * w.v, w.breit * .5 + (.35 if w.v > 3.0 else .15), w.p.y - f.p.y, .8)
			if a != Vector2.ZERO and w.a > -3.0: _wer = [q, w.h * w.v, [], 0.0]; return a
	return Vector2.ZERO
## Faehrt es eine Kurve, zaehlt die Richtung, in der es dort ankommt, wo ich stehe
func _biegt(ve: Vector2, dreh: float, weit: float) -> Vector2: return ve.rotated(dreh * minf(weit / maxf(ve.length(), 3.0), 1.2) * .5)
func _nah_dran(p: Vector2, q: Vector2, v: Vector2, r: float, dy: float, langsam := 2.2) -> Vector2:
	var sp := v.length()
	if absf(dy) > 2.5: return Vector2.ZERO
	var e := p - q
	if sp < langsam: return Vector2.ZERO
	var d := v / sp; var vor := e.dot(d); var quer := e.dot(Vector2(-d.y, d.x))
	if vor < -.6 or vor > sp * 1.05 + 1.2 or absf(quer) > r: return Vector2.ZERO
	return Vector2(-d.y, d.x) * (1.0 if quer >= 0.0 else -1.0)

func _denken(f: Fuss) -> void:
	var p := Vector2(f.p.x, f.p.z); f.auto = null; var bd_ := 90.0
	for w in _autos: var d: float = absf(w.p.y - f.p.y) * 9.0 + Vector2(w.p.x, w.p.z).distance_squared_to(p) - w.bug * w.bug; if d < bd_: bd_ = d; f.auto = w
	_schauen(f, p)
	if f.vor != null:                                                                           # geht neben jemandem: der andere denkt fuer beide
		f.fahrbahn = f.vor.fahrbahn or f.vor.quert and f.vor.st == GEHEN
		if not f.fahrbahn and f.st != SPRUNG: var b := _gefahr(f); if b != Vector2.ZERO: _trennen(f); _springen(f, b)
		return
	if f.st != SPRUNG and f.st != SITZEN and not (f.quert and f.st == GEHEN):
		var a := _gefahr(f)
		if a != Vector2.ZERO:
			var nochmal: bool = f.st == SCHIMPFEN and f.t > 1.2                                  # eben erst zurueckgetreten: nur dann nochmal, wenn es wirklich eng wird
			if not nochmal or _knapp_vorbei(p): _springen(f, a, nochmal); return
	if f.st == SPRUNG or f.st == SITZEN: return
	if f.quert and f.st == GEHEN: _quere_denken(f); f.fahrbahn = f.qs > .3 and f.qs < f.ql - .3; return
	var gp := f.sp_i if f.sp_w == f.weg else int(leben.netz.wege[f.weg][0]); var ab: float = _spurab[gp]; var laengs := ab < 90.0
	if f.aussen == 0.0 and laengs: ab *= f.ri
	f.fahrbahn = _abstand(p) < 1.3 if f.luecke or f.st == WARTEN else laengs and absf(ab + f.seite * _vz(f)) < 1.35
	# --- Kommt ein Moped den Gehweg entlang? Frueh stehen bleiben und an die Hausseite treten
	var warnt := false; var bord := 9.0
	for h: Array in _rollt:
		if absf(float(h[2]) - f.p.y) > 2.5: continue
		var v: Vector2 = h[1]; var sp := v.length(); var e: Vector2 = p - h[0]
		if absf(h[4]) > .12: v = _biegt(v, h[4], e.length())
		var d := v / sp; var vor := e.dot(d); var breit := 1.9
		if h[3]: breit += minf(2.6, maxf(0.0, vor) * .22)                                            # rollt auf dem Gehweg: der macht Bogen, also frueher
		elif laengs and ab < 1.7: breit += 1.3                                                      # Gasse ohne Gehweg
		if vor <= 0.0 or vor > sp * 2.6 + 3.0: continue
		var l: Array = _linie(_folgt[h[5]], p) if _folgt.has(h[5]) else []
		if absf(e.dot(_re(d))) < breit or l and absf((p - (l[0] as Vector2)).dot(l[1])) < 1.9:
			warnt = true
			if f.sp_r != Vector2.ZERO:                                                   # Auf welcher Seite seiner Linie stehe ich? Dort bleibe ich, ausser es ist noch viel Zeit
				var n := _re(f.sp_r * f.ri) * _vz(f); var hier := (p - _ort_f(f)).dot(n); var dort: float = ((l[0] if l else h[0] + d * vor) - p).dot(n) + hier; var in_ := clampf(_luft[gp] - .42, 0.0, 1.1); var zeit := vor / sp
				var platz := in_ - dort > .9
				if hier < dort - (.35 if platz and zeit > .8 else -.1) and (zeit < 2.6 or not platz):
					bord = hier
					for x: float in [-1.2, -.9, -.6, -.3, 0.0]: if x < hier and dort - x > .95 and not _strasse(p + n * (x - hier), 2.15) and _wand(p, -n) > hier - x + .4: bord = x; break
				elif h[3] and not platz and zeit > 1.9:                       # rollt dicht an der Hauswand: frueh zur Bordsteinseite, nie auf die Fahrbahn
					for x: float in [-1.0, -.6, -.1]: if dort - x > absf(in_ - dort) + .3 and not _strasse(p + n * (x - hier), 2.15) and _wand(p, -n) > hier - x + .4: bord = x; break
			break
	if laengs and ab < 1.6 and not warnt: for w in _autos:                            # Gasse ohne Gehweg: auch Autos vorbeilassen
		if w.v < 1.5 or absf(w.p.x - f.p.x) > 26.0 or absf(w.p.z - f.p.z) > 26.0 or absf(w.p.y - f.p.y) > 2.5: continue
		var e := p - Vector2(w.p.x, w.p.z); var vor := e.dot(w.h) - float(w.bug)
		if vor > -4.0 and vor < w.v * 2.2 + 3.0 and absf(e.dot(_re(w.h))) < w.breit * .5 + 1.1: warnt = true; break
	if warnt: f.achtung = 1.0
	else: f.achtung = maxf(0.0, f.achtung - .12)
	# --- Seite auf dem Gehweg: an der Hausseite vorbei
	var lo := -.25 if f.aussen != 0.0 else -.6; var hi := 1.1
	if f.st == GEHEN or f.achtung > 0.0:
		var r := f.sp_r * f.ri; hi = clampf(_luft[gp] - .42, 0.0, 2.6 if laengs else 1.1); f.quer_z = minf(f.stil, hi)
		for o in leute:                                                                         # Entgegenkommende: rechts vorbei
			if o == f or o == f.mit: continue
			var e := Vector2(o.p.x, o.p.z) - p
			if e.length_squared() < 20.0 and e.dot(r) > 0.0 and absf(e.dot(_re(r))) < 1.3: f.quer_z = minf(.6, hi) if _vz(f) > 0.0 else lo; break
		if f.mit: f.quer_z = minf(f.quer_z, .15)
		if f.achtung > 0.0: f.quer_z = minf(hi, bord) if warnt else f.seite * _vz(f)
		if warnt and bord < 8.0: pass
		elif laengs and (f.aussen != 0.0 or ab >= 0.0): f.quer_z = maxf(f.quer_z, minf(hi, RAND - ab))      # Gasse ohne Gehweg: ganz am Rand gehen
		elif laengs: f.quer_z = maxf(-2.4, minf(f.quer_z, -RAND - ab))
	var sp_: Dictionary = leben.verkehr.spieler
	if f.st == GEHEN and not sp_.is_empty() and _ruf_t <= 0.0 and float(sp_.tempo) < 6.0 and p.distance_to(sp_.p) < 6.0 and _rng.randf() < .006: _ruf_t = 90.0; Events.say.emit("Passantin" if f.f.p.frau else "Passant", RUFE_LEISE.pick_random(), 3.0)
	if f.st == WARTEN: _warten(f, .1); f.bitte = f.st == WARTEN and f.quert and f.qart == ZEBRA and f.geduld > .5 and _koennen_halten(f)

## Der Kopf folgt lauten Mopeds und dem, was einem nahe kommt
func _schauen(f: Fuss, p: Vector2) -> void:
	f.schaut = Vector2.INF
	if f.st == WARTEN and f.quert: return
	var bd := 26.0
	for h: Array in leben.verkehr.hindernisse:
		if int(h[4]) == 3: continue
		var v: Vector2 = h[1]; var d := p.distance_to(h[0]); var laut := 1.0 if int(h[4]) == 0 else .5
		if d < bd * laut * (1.0 if v.length() > 4.0 else .45): bd = d; f.schaut = h[0]

# ================================================================ Ueber die Strasse
func _quere(f: Fuss, b: Vector2, ziel: Array, art: int, amp: int, a: Vector2, muss := false) -> void:
	f.quert = true; f.qmuss = muss; f.qa = a; f.qb = b; f.ql = maxf(a.distance_to(b), .05); f.qs = 0.0; f.qz = ziel; f.qart = art; f.qamp = amp; f.qhalt = false; f.qzur = false; f.geduld = 0.0; f.t = 1.1 + _rng.randf() * .8; f.st = WARTEN; f.f.clip("stehen", .3); statistik.gewartet += 1
## Am Bordstein: erst schauen, dann auf eine Luecke warten. Wird es zu lang, geht man woanders weiter.
func _warten(f: Fuss, dt: float) -> void:
	f.geduld += dt; f.t -= dt
	if not f.quert: f.st = GEHEN; f.f.clip("gehen", .3); return
	if f.t <= 0.0 and Vector2(f.p.x, f.p.z).distance_squared_to(f.qa) < .2 and _frei(f): f.st = GEHEN; f.f.clip("gehen", .3); statistik.quer += 1; return
	if f.geduld > (60.0 if f.qart != STELLE else 24.0): f.quert = false; f.st = GEHEN; f.f.clip("gehen", .35); f.naechste = _rng.randf_range(35.0, 80.0); if f.qmuss: f.ri = -f.ri; f.seite = -f.seite
func _rot_zeit(amp: int) -> float:               ## so lange haben die Autos schon Rot (-1 = haben sie nicht)
	var pr: Node = leben.verkehr.props
	if pr == null or amp < 0: return -1.0
	var x: Array = _rot.get(amp, [-1.0, -9.0])
	if x[1] < _t - .05:
		var rot := int(pr.signal_state(amp)) == 0; x = [(x[0] if x[0] >= 0.0 and _t - x[1] < 1.0 else (_t if _rot.has(amp) and _t - x[1] < 1.0 else _t - 60.0)) if rot else -1.0, _t]; _rot[amp] = x
	return _t - x[0] if x[0] >= 0.0 else -1.0

## Alles, was gleich ueber die Linie a-b kommt: [Meter bis dahin, Stelle auf der Linie (m ab a), halbe Breite, Tempo, Wagen oder null, Meter bis es vorbei ist]
func _kommt(a: Vector2, b: Vector2, y: float) -> Array:
	var o: Array = []; var v: Node = leben.verkehr; var l := a.distance_to(b); var r := (b - a) / maxf(l, .01); var m := (a + b) * .5
	var kq := _kreuzt(a, b)
	if _t - _plan_t > .1: _planen()
	for t: int in kq:
		for x: Array in _plan.get(t, []):
			var w: RefCounted = x[0]; var u: float = x[1] - w.s + kq[t][0]
			if w.teil() != x[2]: u -= leben.netz.l[x[2]]                                                  # seit eben ein Teil weiter
			if u < -w.hinten - 1.0 or u > 105.0 or w.tot or absf(w.p.y - y) > 5.0: continue
			var d: float = u - w.bug - .4; o.append([d, kq[t][1], w.breit * .5 + .55 + absf(w.vers), w.v, w, d + w.bug + w.hinten + .8])
	for h: Array in v.hindernisse:
		if int(h[4]) == 3 or absf(float(h[3]) - y) > 5.0: continue
		var ve: Vector2 = h[1]; var sp := ve.length(); var e: Vector2 = m - h[0]; var d := e.length()
		if sp < .7:
			if d < l * .5 + 1.5: o.append([maxf(0.0, d - l * .5), clampf((h[0] - a).dot(r), 0.0, l), 1.2, 0.0, null, 9.0])
			continue
		if d > 110.0: continue
		var di := ve / sp; var vor := e.dot(di); var lat := absf(e.dot(_re(di)))
		if vor < -l * .5 - 1.0 or lat > l * .5 + 2.5 + maxf(0.0, vor) * .22: continue
		var den := di.cross(r); var u := l * .5
		if absf(den) > .25: u = clampf(((h[0] as Vector2) - a).cross(di) / r.cross(di), 0.0, l)
		o.append([vor - 1.0 - absf(di.dot(r)) * l * .5, u, .95, sp, null, vor + 1.6])
	return o
## Wer faehrt demnaechst ueber welches Teil? {Teil: [[Wagen, Meter vom Anfang seines jetzigen Teils, jetziges Teil], ...]}, zehnmal je Sekunde und nur, wenn jemand queren will
var _plan := {}; var _plan_t := -9.0
func _planen() -> void:
	_plan_t = _t; _plan.clear(); var lang: PackedFloat32Array = leben.netz.l
	for w in leben.verkehr.wagen:
		if absf(w.p.x - _kam.x) > R_WEG + 100.0 or absf(w.p.z - _kam.z) > R_WEG + 100.0: continue
		var i := maxi(0, w.pi - 1); var u: float = -lang[w.pfad[i]] if i < w.pi else 0.0; var t0: int = w.teil(); var weit: float = 105.0 + w.s; var n: int = w.pfad.size()
		while i < n and u < weit:
			var t: int = w.pfad[i]
			if not _plan.has(t): _plan[t] = []
			_plan[t].append([w, u, t0]); u += lang[t]; i += 1
var _rollt: Array = []                         ## Mopeds und Streifen, die gerade fahren: [Ort, Tempo, Hoehe, faehrt neben der Fahrbahn]
var _autos: Array = []; var _autos_t := 0.0    ## fahrende Wagen in der Naehe, zehnmal je Sekunde neu
## Ist die Strasse lange genug frei? Wer anfahren oder Gas geben koennte, zaehlt mit.
func _frei(f: Fuss) -> bool:
	var dauer := f.ql / (f.v * 1.12) + VOR_ZEIT; var rot := _rot_zeit(f.qamp) if f.qart == AMPEL else -1.0
	if f.qart == AMPEL and (rot < .8 or rot > 9.0): return false
	for x: Array in _kommt(f.qa, f.qb, f.p.y):
		var w: Variant = x[4]; var s: float = maxf(0.0, x[0]); var v: float = x[3]
		if w != null:
			if x[0] < 0.0 and x[5] > 0.0: return false                                                 # steht oder faehrt gerade auf dem Uebergang
			if v < .35 and s > .7 and (w.grund == -2 or f.qart == AMPEL or w.halt_t > 0.0 and s > 3.0): continue      # hat angehalten und laesst vor
			if f.qart == AMPEL and w.a_ist < -.4 and s > v * v / 7.0: continue
			var an := .9 if v < 8.0 else .3
			if (sqrt(v * v + 2.0 * an * s) - v) / an < dauer: return false
		else:
			var g := maxf(v, 7.0) if v >= .7 else 0.0
			if v < .7: return false
			if s / g < dauer + .6: return false
	return true
## Koennen alle, die kommen, noch bequem vor dem Zebrastreifen halten?
func _koennen_halten(f: Fuss) -> bool:
	for x: Array in _kommt(f.qa, f.qb, f.p.y): if x[4] != null and x[3] > .5 and x[0] < x[3] * x[3] / 5.0 + 3.0: return false
	return true
## Unterwegs auf der Strasse: kommt doch einer, rechtzeitig stehen bleiben, zuegig weiter oder einen Schritt zurueck. Nie davor.
func _quere_denken(f: Fuss) -> void:
	f.qhalt = false; f.qzur = false; var eile := f.v * 1.12; var vz := eile; var kommt := _kommt(f.qa, f.qb, f.p.y)
	var mitten: bool = kommt.any(func(x: Array) -> bool: return x[5] > 0.0 and x[3] > .35 and x[0] < x[3] * 4.0 and absf(f.qs - x[1]) < x[2] + .35)          # stehe ich schon in der Bahn von jemandem? Dann nicht zoegern
	for x: Array in kommt:
		var v: float = x[3]; var u: float = x[1]; var b: float = x[2] + .35
		if x[5] < 0.0 or f.qs > u + b: continue                                                      # vorbei, oder ich bin schon drueber
		if v < .35 and x[0] > .3: continue
		var t0: float = maxf(0.0, x[0]) / maxf(v, .5); var t1: float = maxf(0.0, x[5]) / maxf(v, .5)
		if x[4] != null and x[4].a_ist < -.8 and x[0] > v * v / 4.5 + 1.0: continue                          # bremst schon fuer mich
		if t0 > 4.5: continue
		var hin := u + b - f.qs                                                                     # so weit muss ich noch, bis er hinter mir durchpasst
		if f.qs < u - b and not mitten and hin / eile > t0 - (1.5 if x[4] == null else 1.0): f.qhalt = f.qhalt or u - b - f.qs < 1.1; continue      # noch davor: stehen bleiben und vorbeilassen, nicht knapp durchhuschen
		if hin / eile < t0 - .5: continue
		if hin / 2.2 < t0 - .35: vz = 2.2; continue                                                 # zuegig weiter
		if f.qs < u - b:
			if (u - b - f.qs) / eile < t1: f.qhalt = f.qhalt or u - b - f.qs < 1.1                      # davor stehen bleiben, bis er vorbei ist
		elif f.qs - (u - b) < hin: f.qzur = true                                                     # ein, zwei Schritte zurueck
		else: vz = 2.3
	f.qz[2] = vz

# ================================================================ Erschrecken: stehen bleiben oder zurueck zur Hausseite
## So weit laege x neben der Bahn des Fahrzeugs (+ rechts), falls es geradeaus faehrt, den Bogen weiterfaehrt oder dem Gehweg folgt
func _daneben(x: Vector2, g: Vector2, v: Vector2, l: Array) -> PackedFloat32Array:
	var d := v.normalized(); var o := PackedFloat32Array([(x - g).dot(_re(d))]); var dreh: float = _wer[3]
	if absf(dreh) > .12: var r := v.length() / dreh; var m := g + _re(d) * r; o.append((absf(r) - x.distance_to(m)) * signf(r))
	if l: o.append((x - (l[0] as Vector2)).dot(l[1]))
	return o
## Einen Schritt weg, aber nur, wenn er auf JEDER moeglichen Bahn des Fahrzeugs hilft: nie quer davor, nie naeher an die Fahrbahn, nie in eine Wand. Sonst bleibt man stehen.
## Kommt das Fahrzeug aus _wer in der naechsten Sekunde naeher als 0,8 m vorbei?
func _knapp_vorbei(p: Vector2) -> bool:
	var v: Vector2 = _wer[1]; var sp := v.length(); if sp < 1.5: return false
	var e: Vector2 = p - (_wer[0] as Vector2); var d := v / sp; var vor := e.dot(d); return vor > -.4 and vor < sp + .9 and absf(e.dot(Vector2(-d.y, d.x))) < .8
func _springen(f: Fuss, a: Vector2, nochmal := false) -> void:
	var p := Vector2(f.p.x, f.p.z); var g: Vector2 = _wer[0]; var v: Vector2 = _wer[1]; var ich := a
	if v.length_squared() < .1 or p.distance_squared_to(g) > 1600.0: v = -a.orthogonal(); g = p - v * 9.0
	var d := v.normalized(); _trennen(f)
	var hs := _re(f.sp_r if f.sp_r != Vector2.ZERO else _ort(f.weg, f.s)[1]) * (f.aussen if f.aussen != 0.0 else 1.0); var best := p
	var l: Array = _linie(_wer[2], p) if _wer[2] else []; var hier := _daneben(p, g, v, l); var eng := 9.0; var zeit := maxf(0.0, (p - g).dot(d) - .9) / maxf(v.length(), 1.0)
	for x in hier: eng = minf(eng, absf(x))
	var bw := eng + .15; var spur0 := _abstand(p)
	for r: Vector2 in ([hs, (hs + ich).normalized(), (hs - d * .8).normalized(), (hs + d * .8).normalized(), ich] if f.aussen != 0.0 else [ich, (ich + d * .6).normalized(), (ich - d * .6).normalized(), -ich]):
		for w: float in [1.35, .9, .55]:
			var q := p + r * w; var dort := _daneben(q, g, v, l); var luft := 9.0; var gut := true
			for i in dort.size():
				luft = minf(luft, absf(dort[i]))
				if signf(dort[i]) != signf(hier[i]) and (absf(hier[i]) > .15 or zeit < 1.2) or absf(dort[i]) < minf(absf(hier[i]), 1.1) - .05: gut = false
			var wert := minf(luft, 1.6) + (.25 if r == hs else 0.0) - w * .1
			if not gut or wert <= bw or _wand(p, r) < w + .25: continue
			var spur := _abstand(q); if spur < 2.1 and spur < spur0 + .05: continue                       # Richtung Fahrbahn: nein
			bw = wert; best = q
	f.quert = false; f.st = SPRUNG; f.t = 0.0; f.spr_v = p; f.spr_b = best; f.gier_z = atan2(-(g - p).x, -(g - p).y); f.tempo = 0.0; f.fahrbahn = _strasse(p, 1.6); statistik.spruenge += 1; f.y_z = _boden(best, f.p.y + 1.0)
	f.f.clip("gehen" if best != p else "stehen", .12); f.gerufen = nochmal
	if not nochmal and leben.police and leben.police.has_method("melden"): leben.police.melden("fussgaenger", "Fußgänger erschreckt", 2)

func _bewegen(f: Fuss, dt: float) -> void:
	var p := Vector2(f.p.x, f.p.z); var dreh := 5.0; var neu := p; var takt := 1.0; var luecke := false
	if f.vor != null and f.st != SPRUNG:                                                           # neben jemandem her, an der Hausseite
		var a := f.vor; var r := Vector2(-sin(a.gier), -cos(a.gier)); var se := _re(r) * (_vz(a) if a.aussen != 0.0 else 1.0); var ziel := Vector2(a.p.x, a.p.z) + se * (.62 if a.quert else minf(.62, maxf(.45, _wand(Vector2(a.p.x, a.p.z), se) - .35)))
		var soll := clampf((ziel - p).length() * 2.5, 0.0, 2.4); neu = p.move_toward(ziel, maxf(a.tempo + .4, soll) * dt); f.tempo = lerpf(f.tempo, p.distance_to(neu) / maxf(dt, .001), minf(1.0, dt * 6.0)); f.gier_z = a.gier_z; f.f.clip("gehen" if a.st == GEHEN and not a.qhalt else "stehen", .3)
	else:
		match f.st:
			GEHEN:
				var r: Vector2
				if f.quert:                                                                           # geradeaus ueber die Strasse
					var ziel_v: float = 0.0 if f.qhalt else (-1.3 if f.qzur else float(f.qz[2])); f.tempo = move_toward(f.tempo, ziel_v, dt * 5.0); f.qs = maxf(0.0, f.qs + f.tempo * dt); r = (f.qb - f.qa) / f.ql; neu = f.qa + r * minf(f.qs, f.ql); takt = signf(f.tempo) if f.tempo != 0.0 else 1.0
					f.f.clip("stehen" if absf(f.tempo) < .15 and f.qhalt else "gehen", .25)
					if f.qs >= f.ql: _drueben(f)
					elif f.qzur and f.qs <= .05: f.st = WARTEN; f.t = 1.0; f.f.clip("stehen", .3); statistik.zurueck += 1
				else:
					var steht := f.achtung > .55; var n := _lang.size(); var vs := f.s; f.tempo = move_toward(f.tempo, 0.0 if steht else f.v, dt * (4.0 if steht else 2.5))
					f.seite_z = f.quer_z * _vz(f); f.seite += clampf(f.seite_z - f.seite, -1, 1) * dt * (1.8 if f.achtung > 0.0 else .9)
					if not f.jogger: f.f.clip("stehen" if steht and f.tempo < .2 else "gehen", .25)
					neu = _ort_f(f); r = f.sp_r * f.ri; luecke = p.distance_squared_to(neu + _re(r) * f.seite) > 1.2          # Luecke zwischen zwei Gehwegen oder nach einem Schritt zur Seite: zu Fuss hingehen, der Weg wartet so lange
					if not luecke: f.s += f.tempo * dt * f.ri; neu = _ort_f(f); r = f.sp_r * f.ri; f.naechste -= f.tempo * dt
					if luecke: pass
					elif f.ri > 0 and f.s >= _klar[f.weg + n] or f.ri < 0 and f.s <= _klar[f.weg]: _weiter(f, neu)
					elif _vor_strasse(f, vs): pass
					elif f.naechste <= 0.0 and not steht and not f.jogger: _hinueber(f, vs)
					elif not f.jogger and f.mit == null and f.aussen != 0.0 and not steht and _rng.randf() < dt * .006 and _spurab[f.sp_i] > 1.9: f.st = STEHEN; f.t = _rng.randf_range(5, 16); f.f.clip("handy" if _rng.randf() < .7 else "stehen", .45)
				if luecke: r = (neu + _re(r) * f.seite - p).normalized(); f.gier_z = atan2(-r.x, -r.y); neu = p + r * f.tempo * dt
				else:
					if f.st == GEHEN and not f.quert: neu += _re(r) * f.seite
					if f.st == GEHEN: f.gier_z = atan2(-r.x, -r.y); neu = p + ((neu - p) * minf(1.0, dt * 6.0)).limit_length((absf(f.tempo) + 1.2) * dt)
					else: neu = p
				if f.jogger and f.f.c != "rennen" and not f.quert: f.f.clip("rennen")
			STEHEN:
				f.tempo = 0.0; f.t -= dt
				if f.partner == null and f.f.c in ["reden", "zuhoeren"]: f.f.clip("stehen", .5)
				if f.t <= 0.0:
					f.st = GEHEN; f.f.clip("gehen", .35); _aufschliessen(f)
					if f.partner: f.partner.partner = null; f.partner = null
			SITZEN:
				f.t -= dt; f.tempo = 0.0
				if f.t <= 0.0 and f.p.distance_squared_to(_kam) > 3600.0: _weg(f); return
			WARTEN:
				f.tempo = move_toward(f.tempo, 0.0, dt * 4.0)
				if f.quert:                                                                          # die letzten Schritte bis an den Rand gehen, dann stehen bleiben
					var r := f.qa - p; var fern := r.length() > .35; if not fern: r = f.qb - f.qa
					f.gier_z = atan2(-r.x, -r.y); neu = p.move_toward(f.qa, dt * 1.2); f.tempo = p.distance_to(neu) / maxf(dt, .001); f.f.clip("gehen" if fern else "stehen", .3)
			SPRUNG:
				f.t += dt; dreh = 9.0; var weit := f.spr_v.distance_to(f.spr_b); var dauer := .25 + weit * .42; var x := clampf(f.t / dauer, 0.0, 1.0); x = x * x * (3.0 - 2.0 * x); neu = f.spr_v.lerp(f.spr_b, x); f.tempo = p.distance_to(neu) / maxf(dt, .001)
				takt = -1.0 if (f.spr_b - f.spr_v).dot(Vector2(-sin(f.gier), -cos(f.gier))) < 0.0 else 1.0
				if f.t >= dauer + .15: f.st = SCHIMPFEN; f.t = _rng.randf_range(1.4, 2.8); f.tempo = 0.0; f.f.clip("stehen", .25)
			SCHIMPFEN:
				f.t -= dt; f.tempo = 0.0; var s: Dictionary = leben.verkehr.spieler
				if not s.is_empty():
					var e: Vector2 = s.p - p
					if e.length_squared() < 900.0: f.gier_z = atan2(-e.x, -e.y)
					if not f.gerufen: f.gerufen = true; if _ruf_t <= 0.0 and e.length() < 7.0 and float(s.tempo) > 4.0 and _rng.randf() < .4: _ruf_t = 45.0; f.f.clip("schimpfen", .3); Events.say.emit("Passantin" if f.f.p.frau else "Passant", RUFE.pick_random(), 2.5)
				if f.t <= 0.0: _aufschliessen(f); f.st = GEHEN; f.f.clip("gehen", .3)
	f.luecke = luecke; neu = _knapp(f, p, neu, dt)
	f.gier = lerp_angle(f.gier, f.gier_z, minf(1.0, dt * dreh))
	if neu.distance_squared_to(p) > 1.0e-6 or f.bild <= 0.0: f.bild = .5; f.y_z = _boden(neu, f.p.y + .8)
	f.bild -= dt; f.p = Vector3(neu.x, f.p.y + clampf(f.y_z - f.p.y, -1.0, 1.0) * minf(1.0, dt * 14.0), neu.y)
	f.f.transform = Transform3D(Basis(Vector3.UP, f.gier).scaled(Vector3.ONE * f.f.groesse), f.p); f.f.weiter(dt, absf(f.tempo) * takt); _kopf(f, dt)
## Im letzten Moment: wer gleich beruehrt wuerde, macht einen schnellen Schritt zur Seite, immer von der Linie des Fahrzeugs weg. So steckt niemand in einem Moped oder Auto.
func _knapp(f: Fuss, p: Vector2, neu: Vector2, dt: float) -> Vector2:
	if f.st == SITZEN: return neu
	for h: Array in leben.verkehr.hindernisse:
		if int(h[4]) == 3 or absf(neu.x - h[0].x) > 9.0 or absf(neu.y - h[0].y) > 9.0 or absf(float(h[3]) - f.p.y) > 2.5: continue
		var ve: Vector2 = h[1]; var sp := ve.length(); var e: Vector2 = neu - h[0]; var a := e.length()
		if sp < 1.5:
			if a < .8: neu += (e / a if a > .01 else Vector2.RIGHT) * minf(.8 - a, 1.6 * dt)
			continue
		var d := ve / sp; var vor := e.dot(d); if vor < -1.1 or vor > 1.1 + sp * .34: continue
		neu = _seitlich(f, p, neu, _re(d), e.dot(_re(d)), .72 if int(h[4]) == 0 else 1.2, dt)
	if f.auto and not f.auto.tot:
		var w: RefCounted = f.auto; var e := neu - Vector2(w.p.x, w.p.z); var vor := e.dot(w.h)
		if vor < w.bug + .2 + w.v * .4 and vor > -w.heck - .2 and w.v > .15: neu = _seitlich(f, p, neu, _re(w.h), e.dot(_re(w.h)), w.breit * .5 + .3, dt)
	return neu
func _seitlich(f: Fuss, p: Vector2, neu: Vector2, re: Vector2, quer: float, soll: float, dt: float) -> Vector2:
	if absf(quer) >= soll: return neu
	var z := signf(quer) if absf(quer) > .02 else 1.0; var weit := minf(soll - absf(quer), 3.4 * dt)
	if _wand(neu, re * z) < weit + .12: return neu
	statistik.zu_nah += 1; f.spr_b += re * z * weit; return neu + re * z * weit
## Kopf drehen: am Bordstein links, rechts, links; sonst zu dem, was laut ist
func _kopf(f: Fuss, dt: float) -> void:
	var w := 0.0
	if f.st == WARTEN and f.quert: w = sin(f.geduld * 2.1) * 1.05
	elif f.schaut != Vector2.INF: var e := f.schaut - Vector2(f.p.x, f.p.z); var x := angle_difference(f.gier, atan2(-e.x, -e.y)); w = clampf(x, -1.1, 1.1) if absf(x) < 2.3 else 0.0
	elif f.st == GEHEN and not f.jogger:                                                          # unterwegs schaut man sich ab und zu um
		f.um_t -= dt; if f.um_t <= 0.0: f.um = _rng.randf_range(-.65, .65) if f.um == 0.0 and _rng.randf() < .5 else 0.0; f.um_t = _rng.randf_range(1.2, 3.0) if f.um != 0.0 else _rng.randf_range(3.0, 9.0)
		w = f.um
	f.kopf_v = lerpf(f.kopf_v, clampf((w - f.f.blick) * 4.5, -3.2, 3.2), minf(1.0, dt * 8.0)); f.f.sieh(f.f.blick + f.kopf_v * dt)          # laeuft weich an und weich aus

## An einem Uebergang vorbeigekommen? Manche wollen hinueber
func _hinueber(f: Fuss, vorher: float) -> void:
	for x: Array in _uebergaenge(f.weg):
		if (x[0] - vorher) * (x[0] - f.s) > 0.0 or x[0] == vorher: continue
		if _rng.randf() > (.65 if x[3] != STELLE else .3): f.naechste = 6.0; return
		var o := _ort(f.weg, x[0]); var b := _ort(x[1], x[2]); var r: Vector2 = (b[0] - o[0]).normalized(); f.s = x[0]
		_quere(f, (b[0] as Vector2) + r * .1, [int(x[1]), float(x[2]), f.v, 0], int(x[3]), int(x[4]), (o[0] as Vector2) - r * .05); return
## Fuehrt der eigene Weg gleich ueber eine Strasse? Dann erst schauen
func _vor_strasse(f: Fuss, vorher: float) -> bool:
	for x: Array in _fahr[f.weg]:
		var a: float = x[0] if f.ri > 0 else x[1]; var b: float = x[1] if f.ri > 0 else x[0]
		if (a - vorher) * f.ri < 0.0 or (f.s - a) * f.ri < 0.0: continue
		f.s = a; _quere(f, _ort(f.weg, b)[0], [f.weg, b, f.v, f.ri], int(x[2]), int(x[3]), _ort(f.weg, a)[0], true); return true
	return false
func _drueben(f: Fuss) -> void:
	f.quert = false; f.fahrbahn = false; f.weg = int(f.qz[0]); f.s = float(f.qz[1]); f.l = _lang[f.weg]; f.aussen = _hausseite(f.weg); f.naechste = _rng.randf_range(30.0, 90.0); f.sp_w = -1
	f.ri = int(f.qz[3]) if int(f.qz[3]) != 0 else (1 if _rng.randf() < .5 else -1); f.seite = 0.0; f.tempo = f.v; f.seite_z = f.stil * _vz(f)
## Wegende: Anschluss suchen; liegt eine Strasse dazwischen, erst schauen
func _weiter(f: Fuss, hier: Vector2) -> void:
	var n := _lang.size(); var ende := f.weg + (n if f.ri > 0 else 0); var wahl := _anschluesse(ende); f.s = _klar[ende]
	if wahl.is_empty() or f.jogger and wahl.all(func(x: Array) -> bool: return x[1]) and _rng.randf() < .5: f.ri = -f.ri; f.s += f.ri * .02; f.seite = -f.seite; return
	var frei := wahl.filter(func(x: Array) -> bool: return not x[1]); var x: Array = (frei if not frei.is_empty() and _rng.randf() < .7 else wahl).pick_random(); var j: int = x[0]; var w := j % n; var g: Vector2 = _ort(w, _klar[j])[0]
	if x[1]: var art := _osm_art((hier + g) * .5, 7.0); _quere(f, g, [w, _klar[j], f.v, 1 if j < n else -1], art, _ampel_bei((hier + g) * .5) if art == AMPEL else -1, hier, true); return
	f.weg = w; f.ri = 1 if j < n else -1; f.l = _lang[w]; f.s = _klar[j]; f.aussen = _hausseite(w); f.sp_w = -1; f.seite = 0.0
func _aufschliessen(f: Fuss) -> void:            ## vom Stehplatz zurueck zum naechsten Punkt des Gehwegs
	var p := Vector2(f.p.x, f.p.z); f.quert = false; var g: PackedVector2Array = leben.netz.gang; var x: Array = leben.netz.wege[f.weg]; var best := 1e9; var s := 0.0; var bs := 0.0
	for i in int(x[1]) - 1:
		var a := g[int(x[0]) + i]; var b := g[int(x[0]) + i + 1]; var l := a.distance_to(b); var q := Geometry2D.get_closest_point_to_segment(p, a, b); var d := q.distance_to(p)
		if d < best: best = d; bs = s + a.distance_to(q)
		s += l
	var o := _ort(f.weg, bs); var r: Vector2 = o[1] * f.ri; f.s = bs; f.seite = clampf((p - (o[0] as Vector2)).dot(_re(r)), -2.5, 2.5); f.sp_w = -1
