extends "res://scripts/ui/schirm.gd"
## DRAG RACE EINSTELLEN: gegen wen, wo, wie lang, um wie viel. Links die Wahl, rechts beide Mopeds mit PS, damit jeder vorher weiß, worauf er sich einlässt.
##   ui.oeffne("rennen", {ort = "moensheimer", nr = 2})   beides geht auch leer: dann gilt die letzte Wahl. Hat gerade ein Freund gefragt, steht hier seine Frage mit Ja und Nein (fürs Gamepad)
const Strecken := preload("res://scripts/rennen/strecken.gd")
const Liste := preload("res://scripts/rennen/gegner_liste.gd")
const W := preload("res://scripts/jobs/wirtschaft.gd")
const Teile := preload("res://scripts/rennen/anzeige.gd")
var k: Node; var wer := ""; var ort := "moensheimer"; var lang := 402; var einsatz := 0; var _zeile := {}; var _los: B.Knopf; var _grund: Label; var _re: VBoxContainer; var _netz := ""; var _t := 0.0          ## wer = "2" (Spielernummer) oder "timo" (aus der Liste)
func _init() -> void: super(); vorhang = 1.0
func hinweise() -> Array: return [["rauf_runter", "Wählen"], ["ui_accept", "Auswählen"], ["ui_cancel", "Zurück"]]
func bauen() -> void: k = get_tree().get_first_node_in_group("rennen"); spaltenbild("Drag Race", 860.0, true); sp_breit = 900.0; _re = B.spalte(10); _re.size_flags_vertical = SIZE_EXPAND_FILL; sp_rechts.add_child(_re)
func auf(d: Dictionary) -> void:
	if k == null: return
	var b: Dictionary = k.geld.fach().blatt; ort = str(d.get("ort", "")); if not Strecken.DRAG.has(ort): ort = str(b.get("ort", "moensheimer"))
	if not Strecken.DRAG.has(ort): ort = "moensheimer"
	lang = int(b.get("lang", 402)); einsatz = int(b.get("einsatz", 0)); var fr := freunde(); wer = str(int(d.get("nr", 0)))
	if not fr.has(int(wer)): wer = str(fr[0]) if not fr.is_empty() else str(b.get("gegner", ""))
	if not wer.is_valid_int() and str(Liste.hole(wer).id) != wer: wer = _naechster()
	_neu()
func wieder() -> void: _neu()
func freunde() -> Array: var n: Node = k.net; return n.players.keys().filter(func(i: int) -> bool: return i != int(n.ich) and not bool(n.players[i].get("fehlt", false))) if n and n.online else []
## Wer aus der Liste ist als Nächstes dran? Der Erste, den man noch nicht geschlagen hat
func _naechster() -> String:
	for q: Dictionary in Liste.alle(): if not k.geld.fach().siege.has(q.id): return q.id
	return Liste.alle()[-1].id
func _freund() -> bool: return wer.is_valid_int()
func _process(dt: float) -> void: _t -= dt; if _t <= 0.0 and k: _t = .5; if _stand() != _netz: _neu()
func _stand() -> String: return str([freunde(), k.frage.get("r", 0), k.gefragt.get("nr", 0)])
func fokus_start() -> Control: return _los if is_instance_valid(_los) and not _los.disabled else _zeile.get("wer")

func _neu() -> void:
	_netz = _stand(); var hat := get_viewport().gui_get_focus_owner(); var fk := ""; for n: String in _zeile: if is_instance_valid(_zeile[n]) and _zeile[n] == hat: fk = n
	B.leeren(sp_zeilen); B.leeren(_re); B.leeren(sp_unten); _zeile = {}; if not k.frage.is_empty(): _frage(); return
	var o := []; for i: int in freunde(): o.append([str(i), k.net.name_von(i), "Fährt gerade in deiner Runde."])
	for q: Dictionary in Liste.alle(): o.append([q.id, q.name, "„%s“" % q.satz])
	if not o.any(func(q: Array) -> bool: return q[0] == wer): wer = _naechster()
	if not lang in Strecken.DRAG[ort].lang: lang = 201
	var orte := Strecken.DRAG.keys().map(func(s: String) -> Array: return [s, Strecken.titel(s), Strecken.DRAG[s].wo]); var l: Array = Strecken.DRAG[ort].lang.map(func(m: int) -> Array: return [m, "%d Meter" % m, "Hier zählt vor allem der Start." if m < 300 else "Die klassische Viertelmeile."])
	var e: Array = W.RENN_EINSATZ.map(func(n: int) -> Array: return [n, "Keiner" if n == 0 else "%d €" % n, "Einfach so, um die Ehre." if n == 0 else "Wer vorn ist, bekommt beide Einsätze." if _freund() else "Gewonnen %d € dazu, verloren %d € weg." % [roundi(n * (_quote() - 1.0)), n]])
	_dazu("wer", B.auswahl("Gegen", "", wer, o, func(v: String) -> void: wer = v; _neu())); _dazu("ort", B.auswahl("Strecke", "", ort, orte, func(v: String) -> void: ort = v; _neu())); _dazu("lang", B.auswahl("Länge", "", lang, l, func(v: int) -> void: lang = v; _neu())); _dazu("einsatz", B.auswahl("Einsatz", "", einsatz, e, func(v: int) -> void: einsatz = v; _neu()))
	if not _freund() and k.geld.heute_schon(wer): _zeile.einsatz.gesperrt = "Um Geld fährt %s heute nicht mehr gegen dich." % Liste.hole(wer).name; einsatz = 0; _zeile.einsatz.wert = 0
	var g: String = k.warum_nicht(einsatz); sp_zeilen.add_child(B.luft(18)); var r := B.reihe(14); sp_zeilen.add_child(r); _los = B.Knopf.new("%s fragen" % k.net.name_von(int(wer)) if _freund() else "Losfahren", "haupt"); _los.disabled = g != "" or not k.gefragt.is_empty(); _los.pressed.connect(_start); r.add_child(_los)
	_grund = Stil.label(g if g != "" else ("%s hat die Frage noch auf dem Schirm." % k.gefragt.name if not k.gefragt.is_empty() else "Ihr steht dann beide an der Linie. Der Verkehr ist weg."), "satz_leise", null, true); sp_zeilen.add_child(B.luft(8)); sp_zeilen.add_child(_grund); _mopeds()
	if fk != "" and _zeile.has(fk): (_zeile[fk] as Control).grab_focus.call_deferred()
func _dazu(n: String, z: Control) -> void: _zeile[n] = z; z.size_flags_horizontal = SIZE_EXPAND_FILL; sp_zeilen.add_child(z)
func _quote() -> float: return k.geld.quote(wer, ort, lang)
func _cfg() -> Dictionary: return k.net.players[int(wer)].cfg if _freund() else Liste.cfg(wer)
func _mopeds() -> void:
	var r := B.reihe(40); r.size_flags_vertical = SIZE_SHRINK_CENTER; _re.add_child(B.luft(30)); _re.add_child(r); r.add_child(_einer("Du", Game.config())); r.add_child(_einer(k.net.name_von(int(wer)) if _freund() else Liste.hole(wer).name, _cfg())); _re.add_child(B.luft(16))
	var b: Array = k.geld.beste(ort, lang); if not b.is_empty(): _wert("Deine Bestzeit mit diesem Moped", "%s s" % Teile.sek(b[3 if lang > 201 else 2]))
	if not _freund():
		var p := Liste.fahrplan(Liste.cfg(wer), float(lang), ort); _wert("Seine Zeit hier" if wer in ["timo", "benno", "guenni", "olli", "vito"] else "Ihre Zeit hier", "ungefähr %s s" % Teile.sek(Liste.zeit(p, lang), 1)); if not k.geld.fach().siege.has(wer): _wert("Wenn du zum ersten Mal gewinnst", Stil.plus(int(Liste.hole(wer).sieg)))
	_re.add_child(B.luft(10)); _re.add_child(Stil.label("Jeder fährt sein eigenes Moped, so wie es dasteht. Wer schneller sein will, muss schrauben.", "satz_leise", null, true))
func _wert(a: String, b: String) -> void: var r := B.reihe(16); r.add_child(Stil.label(a, "satz")); r.add_child(B.fuell()); var l := Stil.label(b, "zahl"); r.add_child(l); _re.add_child(r)
func _einer(n: String, c: Dictionary) -> Control:
	var v := B.spalte(2); v.size_flags_horizontal = SIZE_EXPAND_FILL; var m := Teile.moped(c); var t := TextureRect.new(); t.texture = Teile.bild(str(c.get("bike", "s51"))); t.custom_minimum_size = Vector2(300, 230); t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; t.mouse_filter = MOUSE_FILTER_IGNORE
	v.add_child(t); v.add_child(Stil.label(n, "titel2")); v.add_child(Stil.label(m.name, "satz_leise")); v.add_child(Stil.label("%s PS" % Teile.sek(m.ps, 1), "titel2", Stil.SCHILD)); return v
## Ein Freund wartet auf Antwort
func _frage() -> void:
	var f: Dictionary = k.frage; wer = str(f.nr); ort = f.ort; lang = f.lang; sp_zeilen.add_child(Stil.label("%s will ein Rennen" % f.name, "titel2", null, true)); sp_zeilen.add_child(B.luft(8)); sp_zeilen.add_child(Stil.label("%d Meter, %s. %s." % [f.lang, Strecken.titel(f.ort), Teile.einsatz(int(f.einsatz))], "satz", null, true)); sp_zeilen.add_child(B.luft(20))
	_los = B.Knopf.new("Ja, los", "haupt"); _los.pressed.connect(func() -> void: ui.schliesse_alle(); k.antworte(true)); var nein := B.Knopf.new("Nein"); nein.pressed.connect(func() -> void: k.antworte(false); _neu()); var r := B.reihe(14); r.add_child(_los); r.add_child(nein); sp_zeilen.add_child(r); _mopeds(); _los.grab_focus.call_deferred()
func _start() -> void:
	k.geld.fach().blatt = {ort = ort, lang = lang, einsatz = einsatz, gegner = wer if not _freund() else str(k.geld.fach().blatt.get("gegner", ""))}; var g: String = k.frag(int(wer), ort, lang, einsatz) if _freund() else k.allein(wer, ort, lang, einsatz)
	if g != "": Stil.ton("ui_fehler"); _grund.text = g; return
	if _freund(): ui.schliesse_alle()
