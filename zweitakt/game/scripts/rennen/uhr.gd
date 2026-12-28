extends RefCounted
## GEMEINSAME UHR für ein Rennen übers Netz. Jeder Rechner zählt seine eigenen Millisekunden (net._ms); aus ein paar Hin- und Rückwegen wird, wie weit die Uhr des Gastgebers daneben liegt.
##   u.probe(hin, wirt, zurueck)   hin/zurueck = eigene Uhr beim Fragen und bei der Antwort, wirt = Uhr des Gastgebers dazwischen
##   u.meine(wirt_ms) -> float     Zeitpunkt des Gastgebers auf meiner Uhr
## Es zählen nur die letzten ACHT Proben: Hakt ein Rechner beim Laden, läuft seine Uhr danach anders, und alte Proben wären falsch.
const ACHT := 8
var ab := 0.0; var weg := INF; var _p := []          ## ab = Uhr des Gastgebers minus meine, weg = kürzester Hin- und Rückweg in ms
func probe(hin: float, wirt: float, zurueck: float) -> void:
	var w := zurueck - hin; if w < 0.0 or w > 4000.0: return
	_p.append([w, wirt - (hin + zurueck) * .5]); if _p.size() > ACHT: _p.pop_front()
	weg = INF; for q: Array in _p: if float(q[0]) < weg: weg = q[0]; ab = q[1]
func meine(wirt_ms: float) -> float: return wirt_ms - ab
func gut() -> bool: return _p.size() >= 3
