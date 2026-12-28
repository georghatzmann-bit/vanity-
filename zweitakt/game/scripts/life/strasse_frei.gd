extends RefCounted
## EINE STRASSE FÜR EIN RENNEN FREI HALTEN (Merts Strecke, life/freund_mert.gd). Der Verkehr fährt auf jedem Rechner für sich, also macht das auch jeder Rechner für sich.
##   an(verkehr, punkte, richtung, ab)  ab = so viele Meter hinter dem ersten Punkt steht der Start: Wer dahinter einbiegt, stört nicht. Spuren unter dieser Linie zumachen: Neue Wagen planen anders, wer schon dorthin will, biegt woanders ab
##   takt(halten) -> bool              ein paarmal je Sekunde: Wer keinen anderen Weg hat, wartet vor der Einfahrt. halten = auch wer quer hinüber will, wartet an seiner Haltelinie
##                                     true = es fährt gerade keiner hinüber oder hinein
##   aus()                             wieder auf. Wer schon drauf ist, fährt einfach hinaus
var v: Node = null; var zu := PackedInt32Array(); var quer := {}; var rein := {}; var umgeleitet := 0; var _auf := PackedInt32Array(); var _a := Vector2.ZERO; var _b := Vector2.ZERO
func an(verkehr: Node, punkte: PackedVector2Array, richtung: Vector2, ab := 0.0) -> void:
	aus(); if not is_instance_valid(verkehr) or verkehr.get("netz") == null or not verkehr.netz.ok: return
	v = verkehr; var n: RefCounted = v.netz
	for p in punkte:
		var s: Dictionary = n.naechste_spur(p, richtung, 4.0); if s.is_empty() or int(s.id) >= n.spuren or zu.has(int(s.id)): continue
		zu.append(int(s.id)); if n.gut[int(s.id)]: n.gut[int(s.id)] = 0; _auf.append(int(s.id))
	_a = punkte[0]; _b = punkte[-1]
	for c in range(n.spuren, n.teile.size()):          # Wege über die Kreuzungen, die die Linie schneiden
		if zu.has(n.nach[c]) and (n.flach(c, n._n[c] - 1) - _a).dot(richtung) > ab: rein[c] = true
		if zu.has(n.von[c]) or zu.has(n.nach[c]) or _weg_zur_linie(n.flach(c, 0)).length() > 45.0: continue
		for k: int in n._n[c]: if _weg_zur_linie(n.flach(c, k)).length() < 3.6: quer[c] = true; break
	takt()
func aus() -> void:
	if is_instance_valid(v) and v.get("netz") != null: _gut(1)
	v = null; zu = PackedInt32Array(); _auf = PackedInt32Array(); quer = {}; rein = {}
func _weg_zur_linie(p: Vector2) -> Vector2: return Geometry2D.get_closest_point_to_segment(p, _a, _b) - p
func _gut(x: int) -> void: for t in _auf: v.netz.gut[t] = x
func takt(halten := false) -> bool:
	var ruhig := true; if zu.is_empty() or not is_instance_valid(v): return true
	for w: RefCounted in (v.wagen as Array).duplicate():
		if zu.has(w.pfad[w.pi]):
			if w.pfad.size() - w.pi < 8 and not w.fest: _gut(1); v._abmelden(w); v._verlaengern(w); v._melden(w); _gut(0)          # schon drauf: Er darf ganz normal zu Ende fahren
			continue
		if rein.has(w.pfad[w.pi]) or quer.has(w.pfad[w.pi]) and _weg_zur_linie(Vector2(w.p.x, w.p.z)).dot(w.h) > -2.0 - w.hinten: ruhig = false; continue          # ist schon in der Kreuzung
		var j := -1
		for i in range(w.pi + 1, w.pfad.size()): if zu.has(w.pfad[i]): j = i; break
		if j - 2 >= w.pi and not w.fest and (_luft(w, j) > w.v * w.v / 5.0 + 4.0 or w.v < 1.0 and _luft(w, j) > 1.0):
			var alt: PackedInt32Array = w.pfad.duplicate(); v._abmelden(w); w.pfad = w.pfad.slice(0, j - 1); v._verlaengern(w)
			if w.pfad.size() < j: w.pfad = alt
			else: w.frei = -1; w.frei2 = -1; umgeleitet += 1; j = -1
			v._melden(w)
		if j - 2 < w.pi: j = -1
		if halten and j < 0 and w.pi + 1 < w.pfad.size() and quer.has(w.pfad[w.pi + 1]): j = w.pi + 2
		if j < 0: continue
		var d := _luft(w, j); if d < w.v * w.v / 13.0 - 1.5: ruhig = false; continue          # kann nicht mehr anhalten
		if d < w.v * w.v / 9.0 + .2 * w.v + .8: w.sperre = maxf(w.sperre, .5)
		if w.v > .5 and d < w.v * w.v / 11.0 + .25 * w.v - .5: ruhig = false          # er bremst, aber es wird knapp (bis die Bremse packt, rollt er noch ein Stück): erst los, wenn er wirklich steht
		if w.sperre > 0.0 and w.v < .5: w.warte = maxf(w.warte, .5); w.frei = -1; w.frei2 = -1          # wer hier wartet, hat keine Vorfahrt: sonst lässt ihn einer auf der Strecke vor und steht selbst im Weg
	return ruhig
## Meter von der Stoßstange bis zur Haltelinie vor dem Teil pfad[j]
func _luft(w: RefCounted, j: int) -> float:
	var d: float = v.netz.l[w.pfad[w.pi]] - w.s - w.bug; for i in range(w.pi + 1, j - 1): d += v.netz.l[w.pfad[i]]
	return d - v.netz.zurueck[w.pfad[j - 1]]
