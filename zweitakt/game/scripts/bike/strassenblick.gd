extends RefCounted
## Der Blick des Fahrers auf die Strasse (nur fuer die Lenkung, bike.gd). Sagt, wohin die Strasse unter dem Moped laeuft. Weiss nichts vom Ziel des Spielers und raet nie:
##   schau(ort, kopf, tempo) -> da = true, wenn genau eine Strassenrichtung in Frage kommt. Dann gilt:
##     winkel   rad, um so viel zeigt die Nase links (+) oder rechts (-) an der Strasse vorbei (+ = nach rechts drehen)
##     kruemm   1/m, so stark biegt die Strasse auf den naechsten Metern (+ = rechts herum)
##   biegt(ort, kopf, gier, tempo, seite) -> nur solange eine Lenktaste gehalten wird. ecke = true, wenn auf dieser Seite wirklich eine Kurve oder Einmuendung liegt. Dann gilt:
##     k_soll   1/m, so eng muesste er jetzt drehen, damit er in seiner Spur herauskommt (+ = rechts herum) · k_vor dasselbe fuer die engste Stelle, die gleich kommt (ohne Vorzeichen) · ueber = true: die Nase zeigt schon an der Strasse vorbei
##     Die Lenkung macht die Taste damit nur etwas kraeftiger oder sanfter, nie dreht sie von selbst. Auf gerader Strasse (Spur wechseln, ausweichen, Einfahrt) ist ecke immer false.
## Daten: Spurnetz des Verkehrs (life/netz.gd). Im Spiel das schon geladene, im Pruefstand setzt man "quelle". Ohne Netz ist da immer false und die Lenkung geht wie ohne Hilfe.
## Rechenzeit rund 0,05 ms, 20-mal je Sekunde.
const WEIT := 3.6                        ## m: so nah muss eine Spur sein, sonst ist man nicht auf der Strasse
const BLICK := 0.60                      ## s: so weit schaut er voraus (dazu 2 m)
const ZWEI := 0.21                       ## rad: laufen zwei moegliche Strassen weiter auseinander als das, weiss keiner, welche gemeint ist
static var quelle: RefCounted = null
var da := false; var winkel := 0.0; var kruemm := 0.0; var name := ""
var abzweig := 999.0                     ## m bis zur naechsten Einmuendung oder engen Kurve voraus (999 = keine in Sicht). Nur fuer das Gas sehr starker Mopeds (bike.gd TK_)
var _t := 0.0; var _ri := 0.0
var links := 0.0                         ## m: so viel weiter links zielt ein sehr starkes Moped in der Ecke (bike.gd): es braucht am Ausgang mehr Platz bis zum Bordstein
var ecke := false; var k_soll := 0.0; var k_vor := 0.0; var ueber := false
var gegen := false                       ## er hat eben noch durch eine Ecke gelenkt und tippt jetzt dagegen: k_soll gilt weiter fuer diese Ecke
var _et := 0.0; var _weg := PackedInt32Array(); var _weg_t := 9.0; var _weg_s := 0.0; var _weg_u := 0.0; var _reich := 0.0      ## die Ecke, durch die er gerade gefahren ist: beim Loslassen weiss der Blick damit auch mitten auf der Kreuzung, wohin

func _netz() -> RefCounted:
	if quelle: return quelle
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Game"); var w: Variant = g.get("world") if g else null
	if not is_instance_valid(w): return null
	if w and w.get("sys") is Dictionary and w.sys.get("life") and w.sys.life.get("netz"): return w.sys.life.netz if w.sys.life.netz.ok else null
	return null

## Gerade keine Hilfe (Rad in der Luft, Drift, Wand). Die Ecke, in der er steckt, bleibt noch einen Moment gemerkt: beim harten Bremsen wird hinten das Rad fuer ein Hundertstel leicht
func weg(dt := 9.0) -> void: da = false; abzweig = 999.0; _t = 0.0; ecke = false; gegen = false; _et = 0.0; _weg_t += dt

## Hat er in den letzten t Sekunden durch eine Ecke gelenkt?
func eben_ecke(t := 0.5) -> bool: return _weg_t < t
func schau(p: Vector2, kopf: float, v: float, dt: float) -> void:
	_t -= dt; _weg_t += dt
	if _t > 0.0:                                                    # dazwischen nur die Nase nachfuehren
		if da: winkel = wrapf(_ri - kopf, -PI, PI)
		return
	_t = 0.05; var war := da; da = false; var n := _netz(); if n == null: return
	var f := Vector2(sin(kopf), -cos(kopf)); var c: PackedInt32Array = n.umkreis(p, 2.0); var bw := 1e9; var id := -1; var bs := 0.0; var bv := 1.0; var ri: Array[float] = []
	for i in range(0, c.size(), 2):
		var t := c[i]; var k := c[i + 1]
		if (n.flach(t, k) as Vector2).distance_squared_to(p) > 42.0: continue
		for j in range(maxi(0, k - 2), mini(n._n[t] - 1, k + 2)):
			var a: Vector2 = n.flach(t, j); var ab: Vector2 = n.flach(t, j + 1) - a; var l2 := ab.length_squared()
			if l2 < 1e-6: continue
			var u := clampf((p - a).dot(ab) / l2, 0.0, 1.0); var d := (a + ab * u).distance_to(p)
			if d > WEIT: continue
			var co := ab.dot(f) / sqrt(l2)
			if absf(co) < 0.82: continue                               # quer zur Nase (mehr als 35 Grad): kommt nicht in Frage
			var s := signf(co); ri.append(atan2(ab.x * s, -ab.y * s)); var w := d + (1.0 - absf(co)) * 6.0
			if w < bw: bw = w; id = t; bs = (j + u) / n._st[t]; bv = s
	abzweig = 999.0; if id < 0: return
	abzweig = _abzweig(n, id, bs, bv, 6.0 + v * 2.8); var hier := _richt(n, id, bs, bv); for r in ri: if absf(wrapf(r - hier, -PI, PI)) > ZWEI: _aus_ecke(n, p, kopf, v); return
	var vor := 2.0 + v * BLICK; var dort := _dort(n, id, bs, bv, vor)
	kruemm = wrapf(dort - hier, -PI, PI) / vor; _ri = hier; winkel = wrapf(hier - kopf, -PI, PI); da = true

## Wie weit ist es bis zur naechsten Stelle, an der man abbiegen kann oder muss? Weiter als weit schaut er nicht
func _abzweig(n: RefCounted, id: int, s: float, vz: float, weit: float) -> float:
	if id >= n.spuren: return 0.0
	var rest: float = n.l[id] - s if vz > 0.0 else s
	if rest < weit:
		if vz < 0.0: return rest
		for b: int in n.nx[id]: if absf(n.winkel[b]) > 40.0 and absf(n.winkel[b]) < 150.0: return rest
	var x := 4.0; var r := _richt(n, id, s, vz)
	while x < minf(rest, weit):
		var r2 := _richt(n, id, s + x * vz, vz); if absf(wrapf(r2 - r, -PI, PI)) > 0.45: return x
		x += 4.0
	return 999.0

func _richt(n: RefCounted, id: int, s: float, vz: float) -> float: var r: Vector2 = n.richtung(id, clampf(s, 0.0, n.l[id])) * vz; return atan2(r.x, -r.y)
## Richtung der Strasse vor Meter weiter vorn. An Kreuzungen zaehlt nur geradeaus: abbiegen entscheidet der Spieler
func _dort(n: RefCounted, id: int, s: float, vz: float, vor: float) -> float:
	var z := s + vor * vz; var letzte := _richt(n, id, clampf(z, 0.0, n.l[id]), vz)
	if vz < 0.0 or z <= n.l[id] or id >= n.spuren: return letzte      # auf der Gegenspur ist am Ende Schluss, das genuegt
	var rest: float = z - n.l[id]; var bv := -1; var bw := 25.0
	for v: int in n.nx[id]: if absf(n.winkel[v]) < bw: bw = absf(n.winkel[v]); bv = v
	if bv < 0: return letzte
	if rest <= n.l[bv]: return _richt(n, bv, rest, 1.0)
	var nn: int = n.nach[bv]; return _richt(n, nn, rest - n.l[bv], 1.0) if nn >= 0 else letzte

## Mitten auf der Kreuzung laufen viele Strassen durcheinander. Kommt er gerade aus einer Ecke, zaehlt die, durch die er gefahren ist
func _aus_ecke(n: RefCounted, p: Vector2, kopf: float, v: float) -> void:
	if _weg_t > 1.5 or _weg.is_empty(): return
	var a := _naechster(n, p, _weg); if a.y > WEIT: return
	var hier := _auf(n, _weg, a.x); if absf(wrapf(hier - kopf, -PI, PI)) > 0.61: return
	var vor := 2.0 + v * BLICK; kruemm = wrapf(_auf(n, _weg, a.x + vor) - hier, -PI, PI) / vor; _ri = hier; winkel = wrapf(hier - kopf, -PI, PI); da = true

## Richtung nach s Metern auf aneinandergehaengten Spuren
func _auf(n: RefCounted, w: PackedInt32Array, s: float) -> float:
	for i in w.size():
		if s <= n.l[w[i]] or i == w.size() - 1: return _richt(n, w[i], s, 1.0)
		s -= n.l[w[i]]
	return 0.0
## (Meter ab Anfang, Abstand, um so viel liegt der Weg rechts vom Punkt) der naechsten Stelle auf diesen Spuren
func _naechster(n: RefCounted, p: Vector2, w: PackedInt32Array) -> Vector3:
	var o := Vector3(0, 1e9, 0); var ab := 0.0
	for t in w:
		var bd := 1e9; var bk := 0
		for j in range(0, n._n[t], 3):
			var d: float = (n.flach(t, j) as Vector2).distance_squared_to(p)
			if d < bd: bd = d; bk = j
		var q := _punkt(n, t, bk, p); if q.y < o.y: o = Vector3(ab + q.x, q.y, q.z)
		ab += n.l[t]
	return o

const NAH := 5.0                         ## m: so weit neben der Spur gilt eine Ecke noch
const LC := Vector2(3.0, 0.42)           ## m, s: auf diesem Weg (plus Tempo mal s) kommt er zurueck auf seine Linie, ohne zu schwingen
const VOR := 0.25                        ## s: so weit vor der Ecke faengt der Bogen an (dazu 1,5 m)
const LINKS := 0.35                      ## m: in der Ecke zielt er so weit links von der Spurmitte, weg vom rechten Bordstein. Am Ausgang einer engen Linkskurve (Bachstrasse, Grabenstrasse) ist rechts nur 1,3 bis 1,5 m Platz, links gut 4 m
func biegt(p: Vector2, kopf: float, gier: float, v: float, seite: float, dt: float) -> void:
	_et -= dt
	if _et > 0.0: return
	_et = 0.05; var drin := (ecke or _weg_t < 0.3) and seite == _weg_u; ecke = false; gegen = false; var n := _netz(); if n == null: return
	if seite == -_weg_u and _weg_t < 0.8 and _weg.size() > 1:      # eben noch durch eine Ecke gelenkt, jetzt kurz dagegen: gemeint ist dieselbe Ecke, nur etwas weiter
		var a := _naechster(n, p, _weg)
		if a.y < NAH: k_soll = _bogen(n, _weg, a.x, a.z, kopf + gier * 0.14, v).x; gegen = true; return
	var c: PackedInt32Array = n.umkreis(p, 2.0); var nah := {}
	for i in range(0, c.size(), 2):
		var t := c[i]; var d: float = (n.flach(t, c[i + 1]) as Vector2).distance_squared_to(p)
		if d < 36.0 and d < float(nah.get(t, [1e9])[0]): nah[t] = [d, c[i + 1]]
	var bw := 1e9; var kopf2 := kopf + gier * 0.14; var reich := maxf(2.0 + v * 1.1, _reich if drin else 0.0); _reich = reich      # wer die Ecke schon sieht und dann hart bremst, vergisst sie nicht: sonst dreht die Taste bei 12 km/h voll ein, sechs Meter vor der Ecke (Jetforce, E Ride: starke Bremsen)
	for t: int in nah:
		var bo := _punkt(n, t, nah[t][1], p); if bo.y > NAH: continue
		if absf(wrapf(_richt(n, t, bo.x, 1.0) - kopf, -PI, PI)) > (1.95 if drin and t in _weg else 1.35): continue      # traegt es ihn nach aussen, liegt die naechste Stelle der Spur schon hinter dem Knick und zeigt fast quer zu ihm
		var wege: Array[PackedInt32Array] = []
		if t >= n.spuren: wege.append(PackedInt32Array([t, n.nach[t]]) if n.nach[t] >= 0 else PackedInt32Array([t]))
		else:
			wege.append(PackedInt32Array([t]))
			if n.l[t] - bo.x < reich:
				for vb: int in n.nx[t]: if n.nach[vb] >= 0 and absf(n.winkel[vb]) < 150.0: wege.append(PackedInt32Array([t, vb, n.nach[vb]]))
		for w in wege:
			var s: float = bo.x; var kommt := wrapf(_auf(n, w, s + reich) - _auf(n, w, s), -PI, PI) * seite      # so weit biegt es auf seiner Seite noch herum
			var bleibt: bool = drin and (w.size() > 1 and w[0] in _weg and w[1] in _weg or w[0] == _weg[-1])      # noch dieselbe Taste durch dieselbe Ecke: auch am Ausgang dranbleiben
			if not bleibt and kommt < 0.40: continue      # hier biegt auf dieser Seite nichts ab
			var bg := _bogen(n, w, s, bo.z, kopf2, v); var k := bg.x; var psi := bg.y; var kw := bg.z
			var wert := bo.y * 0.10 + absf(psi) * 0.25 + absf(k * v - gier) * 0.5 - (1.0 if bleibt else 0.0)
			if wert < bw: bw = wert; k_soll = k; ueber = psi * seite <= 0.0 and kw * seite < 0.06 and kommt < 0.20; ecke = true; _weg = w; _weg_t = 0.0; _weg_s = s
	_weg_u = seite; if not ecke: return
	k_vor = 0.0; var x := _weg_s; var r := _auf(n, _weg, x)
	while x < _weg_s + reich:
		x += 2.5; var r2 := _auf(n, _weg, x); k_vor = maxf(k_vor, wrapf(r2 - r, -PI, PI) * seite / 2.5); r = r2
## So eng muesste er bei s auf dem Weg w drehen (1/m), so weit steht die Nase daneben (rad), so eng ist der Weg dort. z = Meter, die der Weg rechts von ihm liegt. Er faengt vor dem Knick an: aus der Ecke wird ein runder Bogen
func _bogen(n: RefCounted, w: PackedInt32Array, s: float, z: float, kopf2: float, v: float) -> Vector3:
	var s2 := s + v * 0.14; var vor := 1.5 + v * VOR; var psi := wrapf(_auf(n, w, s2 + vor * 0.3) - kopf2, -PI, PI); var lc := LC.x + v * LC.y
	var kw := wrapf(_auf(n, w, s2 + vor) - _auf(n, w, maxf(s2 - 1.0, 0.0)), -PI, PI) / (vor + 1.0)
	return Vector3(kw + 2.0 * sin(psi) / lc + clampf(z - LINKS - links, -2.5, 2.5) / (lc * lc), psi, kw)
## wie _naechster, aber nur um Punkt k der Spur t
func _punkt(n: RefCounted, t: int, k: int, p: Vector2) -> Vector3:
	var o := Vector3(0, 1e9, 0)
	for j in range(maxi(0, k - 3), mini(n._n[t] - 1, k + 3)):
		var a: Vector2 = n.flach(t, j); var d: Vector2 = n.flach(t, j + 1) - a; var l2 := d.length_squared()
		if l2 < 1e-6: continue
		var u := clampf((p - a).dot(d) / l2, 0.0, 1.0); var q := a + d * u; var e := q.distance_to(p)
		if e < o.y: o = Vector3((j + u) / n._st[t], e, d.normalized().cross(q - p))
	return o
