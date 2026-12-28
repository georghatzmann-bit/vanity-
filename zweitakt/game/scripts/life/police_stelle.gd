extends RefCounted
## KONTROLLSTELLE: Ab und zu steht die Streife am Rand der Hauptstrasse, zwei Beamte neben dem Wagen, einer mit der Kelle. Sie winken einzelne Autos heraus,
## sehen sich die Papiere an und lassen sie weiterfahren. Kommt der Spieler vorbei, winken sie manchmal auch ihn heraus (WINKT, hoechstens einmal je Stelle).
## Hoechstens eine im Ort: Sie ist eine Schicht aus dem Dienstplan (police_dienst.gd). Aufgebaut wird nur, wo gerade keiner hinsieht.
##   aufbauen(wagen, spieler_ort) -> bool · takt(b, dt) · weg() (sofort aufloesen) · w (Wagen oder null) · steht() -> bool
## Die Autos halten ueber die Haltestellen des Verkehrs an (halte, halt_t in verkehr.gd). Die Beamten zeichnet police_optik.gd (Merkmal "posten" am Wagen: 0 weg, 1 stehen da, 2 winken, 3 schreiben).
const Wagen := preload("res://scripts/life/police_wagen.gd")
const DAUER := Vector2(210.0, 330.0)            ## s
const HINTER := 8.6                              ## m: so weit hinter der Streife (Mitte zu Mitte) haelt das Auto
const PRUEFT := Vector2(17.0, 27.0)              ## s je Auto
const WINKT := {locker = 0.3, normal = 0.45, hart = 0.7}
const VON := [Vector2(15, 975), Vector2(-93, 509)]
const SATZ := ["Verkehrskontrolle. Fahr bitte hier rechts ran.", "Guten Tag, allgemeine Kontrolle. Halt bitte kurz an."]

var pol: Node3D
var w: Wagen = null
var rest := 0.0
var auto: RefCounted = null                      ## das Auto, das gerade kontrolliert wird
var spieler := false                             ## der Spieler ist herausgewinkt
var geprueft := 0
var _auto_t := 0.0; var _pause := 0.0; var _t := 0.0; var _gefragt := false; var _steht := 0.0

func _init(p: Node3D) -> void: pol = p
func steht() -> bool: return w != null and w.parken and int(w.get_meta("posten", 0)) > 0

func aufbauen(x: Wagen, m: Vector2) -> bool:
	var l: Array = pol.PLAETZE.duplicate(); l.shuffle()
	for p: Array in l:
		var q := Vector2(p[1], p[2]); var d := q.distance_to(m); if d < 190.0 or pol._sichtbar(q, true): continue
		var a := randi() % 2; var ids: PackedInt64Array = pol.netz.weg(pol.netz.knoten(VON[a]), pol.netz.knoten(VON[1 - a]), false, -1); if ids.size() < 3: continue
		var li: RefCounted = pol.netz.linie(ids, false); var bi := -1; var bd := 9.0
		for i in li.n(): var e: float = li.p[i].distance_to(q); if e < bd: bd = e; bi = i
		if bi < 40 or bi > li.n() - 40: continue
		x.linie = null; x.parken = false; x.halt_bei = Vector2.INF; if x.has_meta("park"): x.remove_meta("park")
		x.fern = true; x.collision_layer = 0; x.set_meta("vorrat", PackedInt64Array()); x.set_meta("auftrag", "streife"); x.set_meta("park_t", 9999.0); pol._umfeld(x, q)
		var gut := false
		for v: int in [0, -5, 5, -10, 10, -16, 16]:                                          # ein Stueck weiter, wenn da eine Laterne oder ein parkendes Auto steht
			if x.parke_sofort(li, float(bi + v)) and _luft(x): gut = true; break
		if not gut: x.parken = false; continue
		w = x; rest = randf_range(DAUER.x, DAUER.y); auto = null; spieler = false; _gefragt = false; _pause = 4.0; geprueft = 0; return true
	return false

## Haben die Beamten rechts neben dem Wagen Platz? (Plaetze: police_optik.gd P_WINK, P_NEBEN und beim angehaltenen Auto)
var _q := PhysicsShapeQueryParameters3D.new()
func _luft(x: Wagen) -> bool:
	if _q.shape == null: var k := CapsuleShape3D.new(); k.radius = 0.3; k.height = 1.7; _q.shape = k; _q.collision_mask = 2
	var r := Vector2(-x.h.y, x.h.x)
	for o: Vector2 in [Vector2(1.5, 3.3), Vector2(1.75, 0.8), Vector2(2.15, 3.2), Vector2(1.9, 5.8), Vector2(1.75, 8.5)]:
		var z := x.mitte() + r * o.x - x.h * o.y; if pol.Netz.Kram.kreis(z, 0.3): return false
		_q.transform = Transform3D(Basis(), Vector3(z.x, pol.netz._y(z.x, z.y) + 1.1, z.y)); if not pol.get_world_3d().direct_space_state.intersect_shape(_q, 1).is_empty(): return false
	return true

## Sofort weg (der Wagen wird woanders gebraucht)
func weg() -> void:
	_auto_los(); if w: w.set_meta("posten", 0); w.set_meta("park_t", 0.0)
	w = null; spieler = false
## Feierabend: Beamte steigen ein, danach faehrt der Wagen weg
func abbauen() -> void: rest = 0.0; _auto_los(); spieler = false; if w: w.set_meta("posten", 0)

func takt(b: Node3D, dt: float) -> void:
	if w == null: return
	if not w in pol.wagen: weg(); return
	_t += dt; if _t < 0.1: return
	var d := _t; _t = 0.0; rest -= d
	if not w.parken and not w.sonder: weg(); return                                     # jemand hat ihn weggeschickt
	if w.sonder and not spieler:                                                        # Einsatz: alles einpacken und hinterher
		if int(w.get_meta("posten", 0)) > 0: abbauen()
		var o: Node = pol._optik(w); if o == null or o.im_wagen(): w = null
		return
	if pol.phase == pol.Ph.STREIFE:
		if spieler: spieler = false; rest = 0.0                                             # seine Kontrolle ist vorbei, sie packen ein
		if rest <= 0.0:
			_auto_los(); w.set_meta("posten", 0); var o: Node = pol._optik(w)
			if o == null or o.im_wagen(): var x := w; w = null; x.set_meta("park_t", 0.0); x.parken = false; x.tempo_max = 99.0; pol.dienst.abfahren(b)
			return
		if int(w.get_meta("posten", 0)) == 0: w.set_meta("posten", 1)
		_spieler_winken(b); if not spieler: _verkehr(d)
	elif spieler:
		if pol.phase in [pol.Ph.VERFOLGUNG, pol.Ph.SUCHE]: abbauen()                          # er haut ab: einsteigen, dann los
		elif pol.phase == pol.Ph.ANHALTEN and b:
			var vor: float = (pol._ort(b) - w.mitte()).dot(w.h); if vor > 24.0: abbauen(); return      # vorbeigerollt: hinterherfahren
			if vor < -35.0 and absf(float(b.st.speed)) < 1.0:                              # zu frueh stehen geblieben
				if _steht >= 0.0: _steht += d
				if _steht > 2.0: _steht = -1.0; Events.say.emit("Streife", "Komm bitte noch ein Stück näher.", 4.0)

# ---------------------------------------------------------------- Autos
func _verkehr(d: float) -> void:
	var ve: Object = pol._leben.get("verkehr") if pol._leben else null; if ve == null or not ve.get("wagen") is Array: return
	if auto:
		if not auto in ve.wagen or auto.tot: auto = null; _pause = 6.0; w.set_meta("posten", 1); return
		_auto_t += d
		if auto.halt_t > 0.0:
			if not auto.has_meta("kontrolle"): auto.set_meta("kontrolle", true); auto.halt_t = randf_range(PRUEFT.x, PRUEFT.y); geprueft += 1; w.set_meta("posten", 3); w.set_meta("posten_auto", Vector2(auto.p.x, auto.p.z))
		elif auto.has_meta("kontrolle") or _auto_t > 30.0: _auto_los()
		return
	_pause -= d; if _pause > 0.0: return
	_pause = 1.0; var q := w.mitte() - w.h * HINTER; var sp: Dictionary = ve.netz.naechste_spur(q, w.h, 5.0, true); if sp.is_empty() or (sp.dir as Vector2).dot(w.h) < 0.8: return
	var best: RefCounted = null; var bd := 95.0
	for x: RefCounted in ve.wagen:
		if x.fest or not x.halte.is_empty() or x.anh != null or x.has_meta("kontrolle"): continue
		var weit := -float(x.s); var da := false
		for i in range(x.pi, mini(x.pfad.size(), x.pi + 5)):
			if x.pfad[i] == int(sp.id): weit += float(sp.s); da = true; break
			weit += float(ve.netz.l[x.pfad[i]])
		if da and weit > 32.0 and weit < bd: bd = weit; best = x
	if best: auto = best; _auto_t = 0.0; best.halte = [[int(sp.id), float(sp.s)]]; best.halt_i = -1; w.set_meta("posten", 2)
func _auto_los() -> void:
	if auto: auto.halte = []; auto.halt_i = -1; auto.halt_t = 0.0; auto.vers_z = 0.0
	auto = null; _pause = randf_range(9.0, 22.0); if w and int(w.get_meta("posten", 0)) > 1: w.set_meta("posten", 1)

# ---------------------------------------------------------------- Spieler
func _spieler_winken(b: Node3D) -> void:
	if _gefragt or b == null or w.fern or pol.haerte == "aus" or pol.fuss or pol._ruhe > 0.0 or pol.verdacht > 0.3: return
	var e: Vector2 = pol._ort(b) - w.mitte(); var ve := Vector2(b.st.velocity.x, b.st.velocity.z); var vor := -e.dot(w.h)
	if vor < 13.0 or vor > 38.0 or absf(e.cross(w.h)) > 6.5 or ve.dot(w.h) < 3.0 or ve.length() > 18.0 or not bool(w.get_meta("sieht", false)): return
	_gefragt = true; _steht = 0.0; if randf() > float(WINKT.get(pol.haerte, 0.3)) or _beschaeftigt(): return
	_auto_los(); spieler = true; w.set_meta("posten", 2); pol.akte = pol.Bussgeld.sammeln(pol.akte, pol._papier); pol._blick.routine = false; pol._anhalten(w, SATZ[randi() % 2]); w.set_meta("ton", false)
## Wer gerade eine Mission faehrt, wird nicht aufgehalten
func _beschaeftigt() -> bool:
	if is_instance_valid(Game.fuss) and Game.fuss.has_method("_im_rennen") and Game.fuss._im_rennen(): return true
	var n: Node = pol.get_tree().get_first_node_in_group("missions") if pol.is_inside_tree() else null; return n != null and n.get("current") is Dictionary and not (n.current as Dictionary).is_empty()
