extends RefCounted
## Der Blick des Fahrers auf die Strasse (nur fuer die Lenkung, bike.gd). Sagt, wohin die Strasse unter dem Moped laeuft. Weiss nichts vom Ziel des Spielers und raet nie:
##   schau(ort, kopf, tempo) -> da = true, wenn genau eine Strassenrichtung in Frage kommt. Dann gilt:
##     winkel   rad, um so viel zeigt die Nase links (+) oder rechts (-) an der Strasse vorbei (+ = nach rechts drehen)
##     kruemm   1/m, so stark biegt die Strasse auf den naechsten Metern (+ = rechts herum)
## Daten: Spurnetz des Verkehrs (life/netz.gd). Im Spiel das schon geladene, im Pruefstand setzt man "quelle". Ohne Netz ist da immer false und die Lenkung geht wie ohne Hilfe.
## Rechenzeit rund 0,05 ms, 20-mal je Sekunde.
const WEIT := 3.6                        ## m: so nah muss eine Spur sein, sonst ist man nicht auf der Strasse
const BLICK := 0.60                      ## s: so weit schaut er voraus (dazu 2 m)
const ZWEI := 0.21                       ## rad: laufen zwei moegliche Strassen weiter auseinander als das, weiss keiner, welche gemeint ist
static var quelle: RefCounted = null
var da := false; var winkel := 0.0; var kruemm := 0.0; var name := ""
var _t := 0.0; var _ri := 0.0

func _netz() -> RefCounted:
	if quelle: return quelle
	var g: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null(^"Game"); var w: Variant = g.get("world") if g else null
	if not is_instance_valid(w): return null
	if w and w.get("sys") is Dictionary and w.sys.get("life") and w.sys.life.get("netz"): return w.sys.life.netz if w.sys.life.netz.ok else null
	return null

func weg() -> void: da = false; _t = 0.0

func schau(p: Vector2, kopf: float, v: float, dt: float) -> void:
	_t -= dt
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
	if id < 0: return
	var hier := _richt(n, id, bs, bv); for r in ri: if absf(wrapf(r - hier, -PI, PI)) > ZWEI: return
	var vor := 2.0 + v * BLICK; var dort := _dort(n, id, bs, bv, vor)
	kruemm = wrapf(dort - hier, -PI, PI) / vor; _ri = hier; winkel = wrapf(hier - kopf, -PI, PI); da = true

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
