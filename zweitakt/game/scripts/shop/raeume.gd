extends RefCounted
## RAEUME, in die man hineingeht: McDonald's, Garage, Laeden. Jeder Raum steht in der Gruppe "raum" und hat
##   innen(ort) -> bool · geladen() -> bool · raum_id() -> String "mcd" · raum_name() -> String "im McDonald's" · klangart() -> String
##   abstand(ort) -> float  Meter bis zum Raum, 0 = drin · belegt() -> bool  liegt etwas von ihm im Speicher · besetzt() -> bool  ich bin gerade drin, darf nicht weg
##   f_meins() -> bool · hinweis() -> {} | {taste, text, satz} · druck() -> bool        genau wie shop/mcd.gd
## HIER FRAGEN:
##   bei(ort) -> Node       in welchem Raum liegt dieser Ort, null = draussen
##   f_geber(ort) -> Node   welchem Raum gehoert F gerade (der Raum, in dem man steht, geht vor)
##   darf_laden(raum, ort)  fragt der Raum, bevor er anfaengt · muss_weg(raum, ort) fragt er danach. ort = Kamera
## Wie viele zugleich: niedrig 1, mittel 2, sonst alle. Erst geht der alte weg, dann kommt der neue; so lange bleibt dessen Tuer zu.
const STUFEN := {"niedrig": [60.0, 90.0, 1], "mittel": [110.0, 170.0, 2]}; const SONST := [150.0, 260.0, 99]          ## [laden ab m, weg ab m, wie viele zugleich]
const VOR := 8.0          ## m: so viel naeher muss ein anderer Raum sein, damit einer Platz macht (sonst laden zwei im Wechsel)

static func alle() -> Array: var b := Engine.get_main_loop() as SceneTree; return b.get_nodes_in_group("raum") if b else []
static func bei(ort: Vector3) -> Node:
	for r: Node in alle(): if bool(r.innen(ort)): return r
	return null
static func f_geber(ort: Vector3) -> Node:
	var da := bei(ort); if da != null and bool(da.f_meins()): return da
	for r: Node in alle(): if r != da and bool(r.f_meins()): return r
	return null
static func stufe() -> Array:
	var b := Engine.get_main_loop() as SceneTree; var g: Node = b.root.get_node_or_null("Game") if b else null; return STUFEN.get(str(g.settings.get("preset", "hoch")), SONST) if g and g.settings else SONST
static func darf_laden(raum: Node, ort: Vector3) -> bool:
	var st := stufe(); if float(raum.abstand(ort)) >= float(st[0]): return false
	return _andere(raum) < int(st[2])
static func muss_weg(raum: Node, ort: Vector3) -> bool:
	if bool(raum.besetzt()): return false
	var st := stufe(); var d := float(raum.abstand(ort)); if d > float(st[1]): return true
	if _andere(raum) + 1 < int(st[2]): return false          # noch Platz fuer einen weiteren
	for r: Node in alle(): if r != raum and bool(r.belegt()) and not bool(r.besetzt()) and float(r.abstand(ort)) > d: return false          # ein anderer liegt weiter weg, der geht zuerst
	for r: Node in alle(): if r != raum and not bool(r.belegt()) and float(r.abstand(ort)) < minf(float(st[0]), d - VOR): return true
	return false
static func _andere(raum: Node) -> int: return alle().filter(func(r: Node) -> bool: return r != raum and bool(r.belegt())).size()
