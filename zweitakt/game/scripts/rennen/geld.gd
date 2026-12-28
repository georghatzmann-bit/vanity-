extends RefCounted
## GELD UND BESTZEITEN der Rennen. Gebucht wird nur mit dem Ergebnis, je Rennen genau einmal, und nie mehr als der eigene Einsatz.
##   warum_nicht(einsatz) · heute_schon(gegner) · quote(gegner, ort, lang) · buche(r, gilt, vorn) -> {summe, zeilen} · zeit_merken(r, z) -> {neu, alt}
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Liste := preload("res://scripts/rennen/gegner_liste.gd")
const STUFEN := [1.0, .5, .25]               ## Siegprämie beim ersten, zweiten, dritten Sieg am Tag, danach nichts mehr
var k: Node
func _init(kern: Node) -> void: k = kern
func fach() -> Dictionary:
	if not Game.state.get("rennen") is Dictionary: Game.state.rennen = {v = 1}
	var f: Dictionary = Game.state.rennen; for q: Array in [["zeiten", {}], ["siege", {}], ["tag", {}], ["letzte", []], ["blatt", {}]]: if typeof(f.get(q[0])) != typeof(q[1]): f[q[0]] = q[1]
	return f
func _tagnr() -> int: var j := k.get_tree().get_first_node_in_group("jobs") if k.is_inside_tree() else null; return int(j.tag) if j else 1
func tag() -> Dictionary:
	var f := fach(); var n := _tagnr(); if int(f.tag.get("nr", -1)) != n: f.tag = {nr = n, verlust = 0, praemien = 0, leute = {}}
	return f.tag
func warum_nicht(einsatz: int) -> String:
	if einsatz <= 0: return ""
	if int(Game.state.get("money", 0)) < einsatz: return "Für diesen Einsatz fehlen dir %d €." % (einsatz - int(Game.state.get("money", 0)))
	if int(tag().verlust) + einsatz > W.RENN_GRENZE: return "Du hast heute schon %d € verloren. Ohne Einsatz geht es weiter." % int(tag().verlust)
	return ""
func heute_schon(id: String) -> bool: return (tag().leute as Dictionary).has(id)
## Womit man gegen jemanden aus der Liste rechnet: schneller als ich bringt mehr. Gerechnet mit den echten Teilen
func quote(id: String, ort: String, lang: int) -> float:
	var a := Liste.zeit(Liste.fahrplan(Game.config(), float(lang), ort), lang); var b := Liste.zeit(Liste.fahrplan(Liste.cfg(id), float(lang), ort), lang); return snappedf(clampf(1.7 + (a / maxf(b, 1.0) - 1.0) * 6.0, 1.1, 3.0), .1)
func buche(r: Dictionary, gilt: bool, vorn: bool) -> Dictionary:
	var f := fach(); var o := {summe = 0, zeilen = []}; if not gilt or f.letzte.any(func(x: Variant) -> bool: return int(x) == int(r.r)): return o
	f.letzte.append(int(r.r)); while f.letzte.size() > 16: f.letzte.pop_front()
	var t := tag(); var e: int = r.einsatz; var text := "Drag Race gegen %s" % r.name
	if not vorn:
		e = mini(e, int(Game.state.get("money", 0))); if e > 0: t.verlust = int(t.verlust) + e; _konto(-e, text); o.summe = -e; o.zeilen.append(["Dein Einsatz", -e])
		if r.solo and int(r.einsatz) > 0: t.leute[r.gegner] = true
	elif r.solo:
		var g := roundi(e * (float(r.quote) - 1.0)); if e > 0: t.leute[r.gegner] = true; _dazu(o, "Einsatz gewonnen", g, text)
		if not f.siege.has(r.gegner): f.siege[r.gegner] = true; _dazu(o, "Zum ersten Mal geschlagen", int(Liste.hole(r.gegner).sieg), text)
	else:
		_dazu(o, "Einsatz von %s" % r.name, e, text); var n := int(t.praemien); if n < STUFEN.size(): t.praemien = n + 1; _dazu(o, "Siegprämie", roundi(int(W.RENN_PRAEMIE.drag[0]) * STUFEN[n]), text)
	if o.summe != 0: k.klang("kasse" if o.summe > 0 else "geld_aus")
	Game.save(); return o
func _dazu(o: Dictionary, was: String, n: int, text: String) -> void: if n > 0: _konto(n, text); o.summe += n; o.zeilen.append([was, n])
func _konto(n: int, text: String) -> void:
	var c := k.get_tree().get_first_node_in_group("konto") if k.is_inside_tree() else null
	if c and c.has_method("buche"): c.buche(n, text, "wette")
	else: Game.add_money(n)
func schluessel(ort: String, lang: int) -> String: return "%s_%d/%s" % [ort, lang, str(Game.config().get("bike", "s51"))]
func beste(ort: String, lang: int) -> Array: var x: Variant = fach().zeiten.get(schluessel(ort, lang)); return x if x is Array and (x as Array).size() >= 5 else []
func zeit_merken(r: Dictionary, z: Dictionary) -> Dictionary:
	if not z.has("gesamt"): return {neu = false, alt = []}
	var alt := beste(r.ort, r.lang); var et := float(z["m%d" % int(r.lang)]); var neu: bool = alt.is_empty() or et < float(alt[3 if int(r.lang) > 201 else 2])
	if neu: fach().zeiten[schluessel(r.ort, r.lang)] = [z.reaktion, z.m18, z.m201, z.get("m402", 0.0), z.kmh, _tagnr()].map(func(x: float) -> float: return snappedf(x, .001))
	return {neu = neu and not alt.is_empty(), alt = alt}
