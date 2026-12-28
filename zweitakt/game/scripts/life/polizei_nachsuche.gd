extends RefCounted
## NACHSUCHE: Hast du sie abgehaengt, sind die Sterne weg, aber ein, zwei Wagen fahren ohne Blaulicht noch eine Weile durch die Gegend, in der sie dich verloren haben. Danach ist wirklich Ruhe.
##   beginne(ort, sek, n)  police.gd give_up ruft das (allein und beim Gastgeber) · aus() sofort Schluss (Rennen, Mission, Kulisse) · an, rest (s)
##   lenkt(w) / fuehre(w)  police.gd _fuehren: Ziele auf Ringen um den letzten bekannten Ort, nie um den Spieler. takt(dt) jedes Bild
## Fair: Sie wissen nicht, wo du bist. Erkannt wirst du nur aus der Naehe und nur, wenn du noch genauso aussiehst (police_merken.gd). Umziehen, anderes Moped oder abstellen hilft. Vor deinem Haus wartet keiner (HAUS).
## Je Flucht gibt es hoechstens eine Nachsuche.
const Wagen := preload("res://scripts/life/police_wagen.gd")
const Zuhause := preload("res://scripts/shop/zuhause.gd")
const DAUER := {locker = 90.0, normal = 180.0, hart = 240.0}
const ZAHL := {locker = 1, normal = 2, hart = 2}
const INNEN := 130.0; const AUSSEN := 430.0      ## m um den letzten Ort
const HAUS := 120.0                              ## m Abstand zum eigenen Haus
const TEMPO := 10.0                              ## m/s, sie schauen ja
const SPRUCH := ["{w}, wir schauen hier noch eine Weile nach ihm.", "{w}, fahren die Ecke noch ab. Weit kann er nicht sein.", "Leitstelle: Moped ist weg, die Beschreibung habt ihr. Schaut noch danach."]
var pol: Node3D; var an := false; var rest := 0.0; var ort := Vector2.ZERO; var wagen: Array[Wagen] = []; var runden := 0
var _z := {}; var _war: Array[Vector2] = []; var _gesagt := 0.0; var _haus := Vector2.INF; var _weit_t := 0.0

func _init(p: Node3D) -> void: pol = p
func beginne(o: Vector2, sek: float, n: int) -> void:
	if sek < 5.0 or pol.haerte == "aus": return
	var l: Array = pol.wagen.filter(func(w: Wagen) -> bool: return not w.krad and w != pol.stelle.w); if l.is_empty(): return
	l.sort_custom(func(x: Wagen, y: Wagen) -> bool: return x.mitte().distance_to(o) < y.mitte().distance_to(o)); wagen.assign(l.slice(0, n))
	an = true; rest = sek; ort = o; _z.clear(); _war.clear(); _gesagt = 7.0; _weit_t = 0.0; runden += 1; _haus = Zuhause.ort() if Zuhause.da() else Vector2.INF
	for w in wagen: w.set_meta("auftrag", "neu"); w.parken = false; w.halt_bei = Vector2.INF; if w.has_meta("park"): w.remove_meta("park")
func aus() -> void:
	if not an: return
	an = false; rest = 0.0; _z.clear()
	for w in wagen:
		if not is_instance_valid(w) or not w in pol.wagen: continue
		w.tempo_max = 99.0; w.parken = false; if str(w.get_meta("auftrag", "")) == "schauen": w.set_meta("auftrag", "neu")
		if pol.dienst.w == w: pol.dienst.abfahren(Game.ich())
	wagen.clear()
func hat(w: Wagen) -> bool: return an and w in wagen
func lenkt(w: Wagen) -> bool: return hat(w) and pol.phase == pol.Ph.STREIFE and not (w == pol._erster and pol.verdacht > pol.NEUGIER)

func takt(dt: float) -> void:
	if not an: return
	rest -= dt
	if rest <= 0.0 or pol.phase != pol.Ph.STREIFE or pol.haerte == "aus" or Game.in_menu: aus(); return
	if _gesagt > 0.0: _gesagt -= dt; if _gesagt <= 0.0: _sage()
	var i: Variant = Game.ich(); var weg := 0.0 if not is_instance_valid(i) or not i.is_inside_tree() else Vector2(i.global_position.x, i.global_position.z).distance_to(ort); _weit_t = _weit_t + dt if weg > 900.0 else 0.0
	if _weit_t > 30.0: aus()
## Einmal am Funk: Man hoert, dass sie noch da sind und wonach sie schauen
func _sage() -> void:
	if wagen.is_empty() or pol._t - pol._funk_t < 3.0: _gesagt = 2.0; return
	pol._funk_t = pol._t; pol.funkton(); Events.say.emit("Funk", str(SPRUCH.pick_random()).format({w = pol.Funk.rufname(wagen[0].nr)}), 4.5)

func fuehre(w: Wagen) -> void:
	if pol.dienst.w == w: pol.dienst.geht = false; pol.dienst.bis = maxf(pol.dienst.bis, 20.0)
	w.set_meta("auftrag", "schauen"); w.stil = Wagen.STIL.neugierig; w.folge = {}; w.parken = false; var z: Dictionary = _z.get(w.nr, {}); var m := w.mitte()
	if not z.is_empty():
		if float(z.get("steht", 0.0)) > pol._t: w.tempo_max = 0.0; return          # kurz an der Kreuzung stehen und schauen
		if z.has("steht") or m.distance_to(z.ort) < 24.0 or pol._t > float(z.bis) or w.rest() < 6.0 and pol._t > float(z.neu) + 4.0:
			if not z.has("steht") and m.distance_to(z.ort) < 24.0: _war.append(z.ort); if randf() < .35: z.steht = pol._t + randf_range(3.0, 6.0); return
			z = {}
	if z.is_empty():
		var q := _ziel(w); if q == Vector2.INF: w.tempo_max = TEMPO; pol._tour(w); return
		z = {ort = q, bis = pol._t + 55.0, neu = -9.0}; _z[w.nr] = z
	w.tempo_max = TEMPO
	if w.linie == null or w.rest() < 14.0 or pol._t > float(z.neu) + 3.0: z.neu = pol._t; pol._route(w, z.ort, Vector2.ZERO, false)
## Kreuzung auf dem Ring, an der noch keiner war, weg vom anderen Wagen und nicht vor dem Haus
func _ziel(w: Wagen) -> Vector2:
	var best := Vector2.INF; var bg := -INF; var m := w.mitte(); var andere: Array[Vector2] = []
	for n: int in _z: if n != w.nr: andere.append(_z[n].ort)
	for i in 14:
		var q := Geo.node_pos(pol.netz.knoten(ort + Vector2.from_angle(randf() * TAU) * randf_range(INNEN, AUSSEN))); var d := q.distance_to(m)
		if d < 60.0 or q.distance_to(ort) > AUSSEN + 80.0 or not _vom_haus(q): continue
		var g := -absf(d - 170.0) * .01 + randf(); for x in _war: if x.distance_to(q) < 80.0: g -= 1.5
		for x in andere: if x.distance_to(q) < 150.0: g -= 2.0
		if g > bg: bg = g; best = q
	return best
func _vom_haus(q: Vector2) -> bool: return _haus == Vector2.INF or q.distance_to(_haus) > HAUS
