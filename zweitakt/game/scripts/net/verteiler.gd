extends RefCounted
## VERTEILER: Wer bekommt wen wie oft? Nahe Mitspieler 30-mal je Sekunde, mittlere 15-mal, ferne 10- oder 5-mal. Reicht das Hochladen des Gastgebers nicht (1 Mbit/s soll genuegen), werden zuerst die fernen seltener.
##   plan(orte {nr -> Vector3}, leute {peer -> nr}, wirt) -> {peer -> {nr -> Abstand in ms}}      takt(ort, orte, ich) -> Abstand in ms fuer die eigenen Pakete an den Gastgeber      last(plan) -> Byte je Sekunde
const STUFEN := [33, 66, 100, 200]
const BUDGET := 92000.0                      ## Byte je Sekunde fuer alle Fahrdaten zusammen (1 Mbit/s = 125000)
const PAKET := 96.0                          ## Zustand 68 + Stuetzpunkt 20 + Kopf 8
const UMSCHLAG := 32.0                       ## je Datagramm (IP, UDP, ENet)
const BUENDEL := 110.0                       ## mehr Datagramme je Sekunde und Gast gibt es nicht, der Rest faehrt mit
static func _stufe(e: float, voll: bool) -> int: return 0 if e < 60.0 or e < 150.0 and not voll else (1 if e < 150.0 else (2 if e < 400.0 else 3))
static func last(p: Dictionary) -> float:
	var s := 0.0; for q: int in p: s += _je(p[q])
	return s
static func _je(w: Dictionary) -> float:
	var r := 0.0; for nr: int in w: r += 1000.0 / float(w[nr])
	return r * PAKET + minf(r, BUENDEL) * UMSCHLAG
static func plan(orte: Dictionary, leute: Dictionary, wirt: int, weg := 0.0) -> Dictionary:
	var p := {}; var l := []; var voll := leute.size() > 3; var alle: Array = leute.values(); alle.append(wirt)
	for q: int in leute:
		var w := {}; var o: Vector3 = orte.get(leute[q], Vector3.INF)
		for nr: int in alle:
			if nr == leute[q]: continue
			var z: Vector3 = orte.get(nr, Vector3.INF); var e := o.distance_to(z) if o != Vector3.INF and z != Vector3.INF else 100.0; w[nr] = STUFEN[_stufe(e, voll)]; l.append([e, q, nr])
		p[q] = w
	var budget := maxf(BUDGET * .5, BUDGET - weg); var s := last(p); if s <= budget: return p          # weg = Byte je Sekunde, die gerade fuer Stimmen draufgehen
	l.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])                                   # die fernsten zuerst drosseln, in drei Runden
	for bis: int in [66, 100, 200]:
		for x: Array in l:
			var w: Dictionary = p[x[1]]; if w[x[2]] >= bis: continue
			s -= _je(w); w[x[2]] = bis; s += _je(w); if s <= budget: return p
	return p
static func takt(ort: Vector3, orte: Dictionary, ich: int) -> float:
	var e := INF; for nr: int in orte: if nr != ich and orte[nr] != Vector3.INF: e = minf(e, ort.distance_to(orte[nr]))
	return 33.0 if e < 200.0 else (66.0 if e < 500.0 else 100.0)
