extends RefCounted
## EINE STRASSE FÜR EIN RENNEN FREI HALTEN (Merts Strecke, life/freund_mert.gd). Der Verkehr fährt auf jedem Rechner für sich, also macht das auch jeder Rechner für sich.
##   an(verkehr, punkte, richtung)     Spuren unter diesen Punkten zumachen: Neue Wagen planen anders, wer schon dorthin will, biegt woanders ab
##   takt()                            ein paarmal je Sekunde: Wer keinen anderen Weg hat, wartet vor der Einfahrt
##   aus()                             wieder auf. Wer schon drauf ist, fährt einfach hinaus
var v: Node = null; var zu := PackedInt32Array(); var umgeleitet := 0; var _auf := PackedInt32Array()
func an(verkehr: Node, punkte: PackedVector2Array, richtung: Vector2) -> void:
	aus(); if not is_instance_valid(verkehr) or verkehr.get("netz") == null or not verkehr.netz.ok: return
	v = verkehr
	for p in punkte:
		var s: Dictionary = v.netz.naechste_spur(p, richtung, 4.0); if s.is_empty() or int(s.id) >= v.netz.spuren or zu.has(int(s.id)): continue
		zu.append(int(s.id)); if v.netz.gut[int(s.id)]: v.netz.gut[int(s.id)] = 0; _auf.append(int(s.id))
	takt()
func aus() -> void:
	if is_instance_valid(v) and v.get("netz") != null: for t in _auf: v.netz.gut[t] = 1
	v = null; zu = PackedInt32Array(); _auf = PackedInt32Array()
func takt() -> void:
	if zu.is_empty() or not is_instance_valid(v): return
	for w: RefCounted in (v.wagen as Array).duplicate():
		var j := -1
		for i in range(w.pi + 1, w.pfad.size()): if zu.has(w.pfad[i]): j = i; break
		if j < 0 or zu.has(w.pfad[w.pi]) or j - 2 < w.pi: continue          # fährt woanders, ist schon drauf oder biegt gerade ein
		var weit: float = v.netz.l[w.pfad[w.pi]] - w.s; for i in range(w.pi + 1, j - 1): weit += v.netz.l[w.pfad[i]]
		var bremst: float = w.v * w.v / 5.0 + 9.0
		if not w.fest and weit > bremst or not w.fest and w.v < 1.0 and weit > 5.0:
			var alt: PackedInt32Array = w.pfad.duplicate(); v._abmelden(w); w.pfad = w.pfad.slice(0, j - 1); v._verlaengern(w)
			if w.pfad.size() < j: w.pfad = alt
			else: w.frei = -1; w.frei2 = -1; umgeleitet += 1
			v._melden(w); if w.pfad != alt: continue
		if weit < bremst + 3.0 and weit > 2.0: w.sperre = maxf(w.sperre, .4)
