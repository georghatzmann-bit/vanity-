extends Node
## Attrappe von net/mcd_netz.gd fuer Buehnen und Pruefstaende von Bedienung und Gaesten: Bestellungen laufen nur herunter
var liste: Array = []; var plaetze := {}; var saeulen := {}; var gaeste: Node
func bestellungen() -> Array: return liste
var fuehrer := true
func ich() -> int: return 1
func fuehrt() -> bool: return fuehrer
func platz_von(p: int) -> int: return plaetze.get(p, 0)
func saeule_von(s: int) -> int: return saeulen.get(s, 0)
func gast_platz(p: int, an: bool) -> bool:
	if an and plaetze.get(p, 0) != 0 or not an and plaetze.get(p, 0) != -1: return false
	if an: plaetze[p] = -1
	else: plaetze.erase(p)
	return true
func gast_saeule(s: int, an: bool) -> bool:
	if an and saeulen.get(s, 0) != 0 or not an and saeulen.get(s, 0) != -1: return false
	if an: saeulen[s] = -1
	else: saeulen.erase(s)
	return true
func bestelle(n: int, platz: int, tisch: int, rest := 20.0, sachen := [11, 35, 44]) -> void: plaetze[platz] = 1; liste.append({wer = 1, n = n, st = 3, rest = rest, platz = platz, tisch = tisch, sachen = sachen, stufen = [], hier = true})
func geliefert(n: int) -> void: for b: Dictionary in liste: if b.n == n: b.st = 4
func _process(dt: float) -> void:
	for b: Dictionary in liste: if b.st == 3: b.rest -= dt
	for b: Dictionary in liste:          # wie mcd_netz.gd _vorladen()
		if not b.has("vor"): if load("res://scripts/shop/mcd_tablett.gd").vor(b.get("sachen", [])): b["vor"] = true
		if not b.has("vor"): return
