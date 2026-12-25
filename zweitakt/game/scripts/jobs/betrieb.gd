extends Node
## Deine eigene kleine Zweirad-Werkstatt: kaufen, ausbauen, jeden Spieltag etwas Geld.
##   ausbauten() -> [{id, name, text, preis, pro_tag, hat, geht (bool), grund}] · kaufen(id) -> bool · hat(id) · stufe() 0..7 · pro_tag() -> int · uebersicht()
##   Vorteile: auftrag_plus() Lohn-Zuschlag, kunden_plus() mehr Kundenplaetze, verkauf_plus() bessere Teilepreise
## Das Tageseinkommen gibt es nur anteilig zur wirklich gespielten Zeit. Uhr vorstellen lohnt sich also nicht.
const W := preload("res://scripts/jobs/wirtschaft.gd")
const BAU := [
	{id = "halle", name = "Kleine Halle", text = "Eigene Halle mit Tor. Die brauchst du für alles andere.", preis = 1000, tag = 28, ruf = 2},
	{id = "buehne", name = "Hebebühne", text = "Ein Kunde mehr am Tag.", preis = 750, tag = 22, ruf = 2, kunden = 1},
	{id = "druckluft", name = "Kompressor und Schlagschrauber", text = "Alles geht schneller. 5 % mehr Lohn bei jedem Auftrag.", preis = 550, tag = 8, ruf = 2, lohn = .05},
	{id = "schild", name = "Leuchtschild", text = "Deine Gebrauchtteile bringen mehr.", preis = 350, tag = 12, ruf = 3, verkauf = .03},
	{id = "lack", name = "Lackierkabine", text = "Kein Staub, keine Fliegen im Klarlack.", preis = 1300, tag = 36, ruf = 3},
	{id = "azubi", name = "Azubi Mo", text = "Redet viel, schafft aber was weg.", preis = 1000, tag = 42, ruf = 4, kunden = 1},
	{id = "pruefstand", name = "Leistungsprüfstand", text = "Kunden sehen, was es bringt. 5 % mehr Lohn bei jedem Auftrag.", preis = 1700, tag = 36, ruf = 4, lohn = .05}]
var j: Node
var meldung := ""

func fach() -> Dictionary: return j.fach("betrieb", {hat = [], verdient = 0, invest = 0})
func hat(id: String) -> bool: return not Game.state.is_empty() and id in fach().hat
func stufe() -> int: return (fach().hat as Array).size() if not Game.state.is_empty() else 0
func _summe(k: String) -> float:
	var s := 0.0; for b: Dictionary in BAU: s += float(b.get(k, 0.0)) if hat(b.id) else 0.0
	return s
func auftrag_plus() -> float: return _summe("lohn")
func verkauf_plus() -> float: return _summe("verkauf")
func kunden_plus() -> int: return int(_summe("kunden"))
func pro_tag() -> int: return int(_summe("tag"))
func _grund(b: Dictionary) -> String:
	if b.id != "halle" and not hat("halle"): return "Kauf zuerst die Halle."
	if j.level < int(b.ruf): return "Dafür brauchst du den Ruf „%s“." % W.STUFEN[int(b.ruf) - 1].name
	if int(Game.state.money) < int(b.preis): return "Dir fehlen %s." % W.geld(int(b.preis) - int(Game.state.money))
	return ""
func ausbauten() -> Array[Dictionary]:
	var o: Array[Dictionary] = []; if Game.state.is_empty(): return o
	for b: Dictionary in BAU: var g := "" if hat(b.id) else _grund(b); o.append({id = b.id, name = b.name, text = b.text, preis = b.preis, pro_tag = b.tag, hat = hat(b.id), geht = g == "" and not hat(b.id), grund = g})
	return o
func kaufen(id: String) -> bool:
	for b: Dictionary in BAU:
		if b.id != id: continue
		var g := "Das hast du schon." if hat(id) else _grund(b)
		if g != "" or not j.konto.buche(-int(b.preis), "Werkstatt: " + b.name, "betrieb"): meldung = g; Events.toast.emit("Geht nicht", g, "warn"); return false
		fach().hat.append(id); fach().invest = int(fach().invest) + int(b.preis); Events.toast.emit(b.name, "Bringt %s am Tag." % W.geld(int(b.tag)), "epic"); j._klang("ui_level"); if j.kunden and b.has("kunden"): j.kunden.fach().tag = 0; j.kunden._auffuellen()
		Game.save(); j.melden(); return true
	return false
func neuer_tag(anteil: float) -> void:
	var x := roundi(pro_tag() * anteil); if x <= 0: return
	fach().verdient = int(fach().verdient) + x; j.konto.buche(x, "Tageskasse deiner Werkstatt", "betrieb"); Events.toast.emit("Deine Werkstatt", "Tageskasse: +%s" % W.geld(x), "money")
func uebersicht() -> Dictionary: return {hat = stufe() > 0, stufe = stufe(), pro_tag = pro_tag(), verdient = int(fach().verdient), invest = int(fach().invest)}
