extends RefCounted
## DIENSTPLAN: Heimsheim ist klein, die Streife ist nur ab und zu da (police.gd ruft takt() einmal je Sekunde).
##   Hoechstens EIN Wagen im Ort. Er kommt alle paar Minuten (PAUSE), dreht ein paar Minuten seine Runde in der Naehe (DAUER) und faehrt wieder weg.
##   Dazwischen steht er auf der Wache: Alle Wagen, die keinen Dienst haben, liegen in pol.reserve und sind nicht in pol.wagen (Karte, Verkehr und Missionen kennen nur pol.wagen).
##   Jede dritte bis vierte Schicht ist statt einer Runde eine Kontrollstelle am Strassenrand (police_stelle.gd).
##   Er taucht nie im Blick und nie hinter dem Spieler auf und verschwindet erst, wenn ihn keiner mehr sieht.
##   Verstaerkung in einer Verfolgung kommt von der Wache und braucht Zeit (ANFAHRT).
##   Missionen, die eine Streife brauchen (Flucht, Unterschlupf), bekommen sofort eine.
## Pruefstaende rufen police.setup() statt build(): Dann sind wie frueher zwei Wagen dauernd im Dienst (dauernd()).
const Wagen := preload("res://scripts/life/police_wagen.gd")
const Z := preload("res://scripts/law/zulassung.gd")
const PAUSE := Vector2(520.0, 960.0)            ## s auf der Wache zwischen zwei Schichten. Mit der Schicht (rund 4 Minuten) sind das 12 bis 20 Minuten von einer zur naechsten
const ERSTE := Vector2(270.0, 540.0)            ## s bis zur ersten Schicht nach dem Start
const DAUER := Vector2(170.0, 270.0)            ## s Runde in der Naehe
const MAL := {locker = 1.3, normal = 1.0, hart = 0.7}
const NACHT := 0.85; const WOCHENENDE := 0.55   ## nachts etwas oefter, in den Naechten auf Samstag und Sonntag deutlich
const SATT := 45.0                              ## s im Blick, dann ist es genug und er faehrt weg
const ANFAHRT := {locker = 40.0, normal = 28.0, hart = 17.0}
const STELLE := 0.3                             ## Anteil der Schichten mit Kontrollstelle

var pol: Node3D
var an := false                                 ## Dienstplan laeuft (im Spiel immer, in Pruefstaenden nicht)
var w: Wagen = null                             ## der Wagen, der gerade Schicht hat
var bis := 0.0                                  ## s bis zum naechsten Wechsel: ohne w Pause, mit w Rest der Schicht
var geht := false                               ## Schicht vorbei, er faehrt weg
var schichten := 0; var stellen := 0
var _blick := 0.0; var _ohne := 0; var _kommt: Array[Dictionary] = []

func _init(p: Node3D) -> void: pol = p

func start() -> void:
	an = true
	while not pol.wagen.is_empty(): pol._einruecken(pol.wagen[0])
	pol.reserve.sort_custom(func(x: Wagen, y: Wagen) -> bool: return x.nr < y.nr); w = null; bis = randf_range(ERSTE.x, ERSTE.y) * _mal()
## Pruefstand: zwei Wagen dauernd auf Streife, kein Plan
func dauernd() -> void:
	an = false; w = null; geht = false; _kommt.clear(); pol.stelle.weg()
	for n in 2: for x: Wagen in pol.reserve: if x.nr == n: _raus(x); pol._aufsetzen(x, [Vector2(-77, 975), Vector2(0, 804)][n]); break
	pol.wagen.sort_custom(func(x: Wagen, y: Wagen) -> bool: return x.nr < y.nr)

func _mal() -> float:
	var m: float = MAL.get(pol.haerte, 1.0)
	if pol._nacht: m *= WOCHENENDE if wochenende(Z.tag(), pol._stunde) else NACHT
	return m
## Tag 1 ist ein Montag. Freitag- und Samstagabend und die Stunden nach Mitternacht
static func wochenende(tag: int, stunde: float) -> bool: var t := (tag - 1) % 7; return t in [4, 5] if stunde > 12.0 else t in [5, 6]

# ================================================================ Einmal je Sekunde
func takt(b: Node3D) -> void:
	if not an: return
	if w and not w in pol.wagen: w = null; geht = false; bis = maxf(bis, 60.0)
	if Game.in_menu and w == null: return
	if pol.haerte == "aus": if w == null: return                                          # abgeschaltet: Es gibt keine Streife
	var ruf := _mission()
	if pol.nachsuche.an and not ruf and (w == null or pol.nachsuche.hat(w)): return          # sie schauen noch nach ihm, erst danach beginnt die Pause
	if w == null:
		if pol.phase != pol.Ph.STREIFE: return
		bis -= 1.0
		if ruf or bis <= 0.0 and b != null: antreten(b, ruf)
		return
	if pol.phase != pol.Ph.STREIFE or w.sonder: geht = true; bis = 0.0; return            # nach Jagd oder Kontrolle ist fuer heute Schluss
	if ruf: geht = false; bis = maxf(bis, 60.0); return
	var d := float(w.get_meta("abstand", 999.0)); bis -= 1.0
	if pol.stelle.w == w: return                                                          # die Kontrollstelle endet von selbst
	if not w.fern and d < 110.0 and pol._sichtbar(w.mitte()): _blick += 1.0
	if not geht and (bis <= 0.0 or _blick > SATT or pol.haerte == "aus"): abfahren(b)
	if geht and w != pol._erster and pol._knall.is_empty() and (w.fern or d > 150.0 and not pol._sichtbar(w.mitte(), true)): ende()

func ende() -> void:
	var x := w; w = null; geht = false; bis = randf_range(PAUSE.x, PAUSE.y) * _mal(); if x and x in pol.wagen: pol._einruecken(x)
## Runde vorbei: Er nimmt die Runde, die am weitesten vom Spieler weg liegt
func abfahren(b: Node3D) -> void:
	geht = true; bis = 0.0; if w.has_meta("park"): w.remove_meta("park")
	w.set_meta("park_t", 0.0); w.set_meta("vorrat", PackedInt64Array()); if b == null: return
	var m: Vector2 = pol._ort(b); var weit := -1.0
	for r: int in pol.RUNDEN.size():
		var p: Array = pol.RUNDEN[r].p
		for i in p.size(): var d := m.distance_to(Vector2(p[i][0], p[i][1])); if d > weit: weit = d; w.set_meta("runde", r); w.set_meta("i", i)

## Schicht beginnt. mission = true: jemand braucht sofort eine Streife
func antreten(b: Node3D, mission := false) -> bool:
	var x := holen(false); if x == null: return false
	var st: Variant = b.get("st") if b else null; var m: Vector2 = pol._ort(b) if b else Vector2(0, 804); var ve := Vector2(st.velocity.x, st.velocity.z) if st else Vector2.ZERO
	w = x; geht = false; _blick = 0.0; schichten += 1; bis = randf_range(DAUER.x, DAUER.y)
	if not mission and pol.haerte != "aus" and (_ohne >= 3 or randf() < STELLE) and pol.stelle.aufbauen(w, m): _ohne = 0; stellen += 1; return true
	_ohne += 1; if not pol.netz.innerorts(m): m = Vector2(0, 804)                         # der Spieler ist draussen: Die Streife faehrt trotzdem im Ort
	var q := platz(m, ve); if q == Vector2.INF: pol._einruecken(w); w = null; bis = 15.0; return false
	var bd := INF; var ziel := m + (ve.normalized() * 60.0 if ve.length() > 3.0 else Vector2.ZERO)
	for r: int in pol.RUNDEN.size():
		var p: Array = pol.RUNDEN[r].p
		for i in p.size(): var d := ziel.distance_to(Vector2(p[i][0], p[i][1])); if d < bd: bd = d; w.set_meta("runde", r); w.set_meta("i", i)
	if w.has_meta("park"): w.remove_meta("park")
	w.linie = null; w.parken = false; w.halt_bei = Vector2.INF; w.set_meta("vorrat", PackedInt64Array()); w.set_meta("start", pol.netz.knoten(q)); pol._tour(w, true)
	return true

## Kreuzung ein paar Strassen weiter, die man nicht sieht, und nie hinter dem Spieler
func platz(m: Vector2, ve: Vector2) -> Vector2:
	var dreh := randf() * TAU
	for vorn in [true, false]:
		for i in 28:
			var q := Geo.node_pos(pol.netz.knoten(m + Vector2.from_angle(dreh + i * 2.4) * (215.0 + i * 8.0))); var d := q.distance_to(m)
			if d < 200.0 or d > 520.0 or pol._zu_eng.has(q) or vorn and ve.length() > 2.0 and (q - m).dot(ve) < 0.15 * d * ve.length() or pol._sichtbar(q, true): continue
			return q
		if ve.length() <= 2.0: break
	return Vector2.INF

# ================================================================ Wache
func _raus(x: Wagen) -> void: pol.reserve.erase(x); pol.wagen.append(x); x.visible = true; x.fern = true; x.collision_layer = 0; x.sonder = false; x.fest = 0.0; x.set_meta("auftrag", "streife"); x.set_meta("abstand", 999.0); x.remove_meta("reserve")
## Einen Wagen von der Wache holen. krad = lieber das Kraftrad
func holen(krad: bool) -> Wagen:
	var best: Wagen = null
	for x: Wagen in pol.reserve: if best == null or x.krad == krad and best.krad != krad: best = x
	if best and best.krad and not krad: return null
	if best: _raus(best)
	return best

# ---------------------------------------------------------------- Verstaerkung: braucht Zeit
## Einen weiteren Wagen rufen. Er meldet sich am Funk und ist erst nach der Anfahrt da
func rufen() -> void:
	var frei: Array = pol.reserve.filter(func(x: Wagen) -> bool: return not _kommt.any(func(k: Dictionary) -> bool: return k.w == x)); if frei.is_empty(): return
	var krad: bool = pol.wagen.size() + _kommt.size() >= 2; var x: Wagen = frei[0]
	for y: Wagen in frei: if y.krad == krad: x = y; break
	_kommt.append({w = x, t = float(ANFAHRT.get(pol.haerte, 30.0)) * randf_range(0.85, 1.25) + 6.0 * _kommt.size()}); pol.jagd.sage("kraftrad" if x.krad else "zweite", x, 4.0)
func unterwegs() -> int: return _kommt.size()
func abblasen() -> void: _kommt.clear()
func anfahrt(dt: float) -> void:
	for i in range(_kommt.size() - 1, -1, -1):
		var k: Dictionary = _kommt[i]; k.t = float(k.t) - dt; if float(k.t) > 0.0: continue
		_kommt.remove_at(i); var x: Wagen = k.w; if not x in pol.reserve: continue
		_raus(x); x.set_meta("reserve", true); x.parken = false; x.halt_bei = Vector2.INF; pol._frei_aufsetzen(x); x.fern = false; x.collision_layer = 8; pol._signal(x, true, pol.phase != pol.Ph.SUCHE)

## Laeuft gerade irgendeine Mission? (dann keine Nachsuche)
func in_mission() -> bool: var n: Node = pol.get_tree().get_first_node_in_group("missions") if pol.is_inside_tree() else null; return n != null and is_instance_valid(n.get("lauf"))
## Laeuft gerade eine Mission, die eine Streife braucht?
func _mission() -> bool:
	if not pol.is_inside_tree() or pol.haerte == "aus": return false
	var n: Node = pol.get_tree().get_first_node_in_group("missions"); if n == null: return false
	var l: Variant = n.get("lauf"); if not is_instance_valid(l) or not l.get("d") is Dictionary or l.get("fertig") == true: return false
	return str((l.d as Dictionary).get("art", "")) in ["flucht", "versteck"]
