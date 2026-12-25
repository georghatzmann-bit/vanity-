extends RefCounted
## VERWAHRT: Mopeds, die die Streife mitgenommen hat (zu Fuss abgehauen und stehen gelassen, oder ohne echtes Schild abgestellt). Rechnet nur, zeigt nichts an.
##   Game.state.verwahrt = {moped-id: {preis, grund}}. Das Moped gehoert weiter dem Spieler und steht im Hof der Polizei (hof()). Es ist nie fuer immer weg.
##   da(id) -> bool · gebuehr(id) -> int · nehmen(id, grund) -> int · loesen(id, dazu) -> {bezahlt, offen}     id "" = das Moped, das gerade gefahren wird
## Reicht das Geld nicht, wird der Rest angeschrieben (law/bussgeld.gd offen): Man bekommt das Moped immer zurueck.
const Bussgeld := preload("res://scripts/law/bussgeld.gd")
const HOF := Vector3(-81.4, 0, 960.6); const HOF_GIER := -.253          ## Platz neben der Wache (landmarks polizei_platz)
const PREIS := {jagd = {locker = 45, normal = 60, hart = 90}, schild = {locker = 30, normal = 40, hart = 60}}

static func alle() -> Dictionary: var v: Variant = Game.state.get("verwahrt"); return v if v is Dictionary else {}
static func _id(id: String) -> String: return id if id != "" else str(Game.state.get("current", ""))
static func da(id := "") -> bool: return alle().get(_id(id)) is Dictionary
static func gebuehr(id := "") -> int: return clampi(int((alle()[_id(id)] as Dictionary).get("preis", 0)), 0, 200) if da(id) else 0
static func nehmen(id: String, grund: String, haerte := "locker") -> int:
	id = _id(id); var p: Dictionary = PREIS.get(grund, PREIS.schild); var v := alle(); v[id] = {preis = int(p.get(haerte, p.locker)), grund = grund}; Game.state["verwahrt"] = v; return int(v[id].preis)
## Bezahlen, soweit Geld da ist; der Rest wird angeschrieben. dazu = Kosten fuers Herbringen
static func loesen(id := "", dazu := 0) -> Dictionary:
	if not da(id): return {bezahlt = 0, offen = 0}
	var summe := gebuehr(id) + maxi(0, dazu); alle().erase(_id(id)); if alle().is_empty(): Game.state.erase("verwahrt")
	var jetzt := clampi(int(Game.state.get("money", 0)), 0, summe); var rest := summe - jetzt
	if jetzt > 0: Bussgeld._buchen(-jetzt, "Moped ausgelöst")
	if rest > 0: Bussgeld.anschreiben(rest)
	return {bezahlt = jetzt, offen = rest}
## Der kurze Satz dazu
static func satz(e: Dictionary) -> String:
	if int(e.offen) <= 0: return "Bezahlt: %d €." % int(e.bezahlt)
	return "%s%d € sind angeschrieben und gehen von deinen nächsten Einnahmen ab." % ["Bezahlt: %d €. " % int(e.bezahlt) if int(e.bezahlt) > 0 else "", int(e.offen)]
## Kaputte Eintraege aus alten oder fremden Staenden weg
static func heilen(s: Dictionary) -> void:
	var v: Variant = s.get("verwahrt"); if not s.has("verwahrt"): return
	if v is Dictionary: for id: Variant in v.keys(): if not id is String or not v[id] is Dictionary or not (v[id].get("preis") is int or v[id].get("preis") is float) or not (s.get("bikes", {}) as Dictionary).has(id): v.erase(id)
	if not v is Dictionary or v.is_empty(): s.erase("verwahrt")
