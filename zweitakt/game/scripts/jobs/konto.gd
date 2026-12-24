extends Node
## Kontobuch: die letzten 100 Buchungen. Hoert auf Events.money_changed und erfasst damit auch Kaeufe anderer Module (Laden, Tanken, Strafen).
##   buche(betrag, text, art) -> bool     Geld bewegen UND beschriften (minus = Ausgabe; false, wenn das Geld nicht reicht)
##   liste(n) -> Array[{t, h, betrag, text, art, stand}]      neueste zuerst; t = Spieltag, h = Uhrzeit
##   heute() / gesamt() -> {ein, aus, arten: {art: summe}}
const W := preload("res://scripts/jobs/wirtschaft.gd")
const MAX := 100
var j: Node
var _label := []

func _ready() -> void: Events.money_changed.connect(_geld)
func fach() -> Dictionary: return j.fach("konto", {liste = [], tag = {t = 1, ein = 0, aus = 0, arten = {}}, alles = {ein = 0, aus = 0, arten = {}}})

func buche(betrag: int, text: String, art := "sonstiges") -> bool:
	if betrag == 0: return true
	if betrag < 0 and int(Game.state.get("money", 0)) < -betrag: return false
	_label = [text, art]; Game.add_money(betrag); _label = []; return true

## Beschriftung fuer die naechste Buchung eines anderen Moduls (optional)
func merke(text: String, art := "sonstiges") -> void: _label = [text, art]

func _geld(stand: int, d: int) -> void:
	if d == 0 or j == null or not Game.state.has("money"): return
	var text := "Einnahme" if d > 0 else "Ausgabe"; var art := "fahrt" if d > 0 else "laden"
	if _label.size() == 2: text = _label[0]; art = _label[1]
	_label = []; var f := fach(); var l: Array = f.liste
	# viele kleine gleiche Buchungen zusammenfassen
	if l.size() > 0 and str(l[0].text) == text and signf(float(l[0].betrag)) == signf(d) and int(l[0].t) == j.tag and absf(float(l[0].h) - j.stunde) < 0.6: l[0].betrag = int(l[0].betrag) + d; l[0].stand = stand; l[0].h = j.stunde
	else: l.push_front({t = j.tag, h = snappedf(j.stunde, .01), betrag = d, text = text, art = art, stand = stand})
	while l.size() > MAX: l.pop_back()
	if int(f.tag.t) != j.tag: f.tag = {t = j.tag, ein = 0, aus = 0, arten = {}}
	for s: Dictionary in [f.tag, f.alles]:
		if d > 0: s.ein = int(s.ein) + d
		else: s.aus = int(s.aus) - d
		s.arten[art] = int(s.arten.get(art, 0)) + d
	j.melden()

func liste(n := MAX) -> Array: return (fach().liste as Array).slice(0, n).duplicate(true)
func heute() -> Dictionary:
	var f := fach(); return (f.tag as Dictionary).duplicate(true) if int(f.tag.t) == j.tag else {t = j.tag, ein = 0, aus = 0, arten = {}}
func gesamt() -> Dictionary: return (fach().alles as Dictionary).duplicate(true)
