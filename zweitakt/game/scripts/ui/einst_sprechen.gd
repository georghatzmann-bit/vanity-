extends Node
## Einstellungen, Kapitel "Sprechen" (Reiter 7): Mikrofon an oder aus, druecken oder offen, Taste, Geraet, Pegel mit Hoerprobe, Lautstaerke, einzelne Mitspieler stumm.
## Haengt als Knoten in der Liste des Kapitels: verlaesst man es, ist auch das Mikrofon wieder zu (net/stimme.gd, pruefen).
const Stil := preload("res://scripts/ui/stil.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const WAS := "Dein Ton geht nur an die Leute in deiner Nähe, über den Rechner vom Gastgeber. Gespeichert wird nichts, und sonst bekommt ihn niemand."
var e: Control; var net: Node; var st: Node
var _nur: Array = []; var _balken: B.Balken; var _test: Control; var _taste_z: Control; var _geraet: Control; var _geraete := []; var _t := 0.0; var _stand := ""; var _da := ""; var _wer: Control
func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS; tree_exiting.connect(_zu)
func _zu() -> void: if is_instance_valid(st): st.pruefen = false; st.probe_aus()
func bauen(ein: Control) -> void:
	e = ein; net = ein.get_tree().get_first_node_in_group("net"); st = net.get("stimme") if net else null; e._liste.add_child(self); var S: Dictionary = Game.settings
	e._dazu(B.schalter("Mit den anderen reden", "Aus: Dein Mikrofon bleibt zu. An: Wer beim Fahren näher als 45 Meter ist, kann dich hören.", bool(S.get("stimme_an", false)), func(an: Variant) -> void: S.stimme_an = bool(an); e._merken = .6; if st: st.neu_oeffnen(); _zeigen()))
	var h := B.rand(20, 2, 20, 10); h.add_child(Stil.label(WAS, "satz_leise", null, true)); e._liste.add_child(h)
	_nur.append(e._dazu(B.auswahl("Wann man dich hört", "", str(S.get("stimme_art", "druecken")), [["druecken", "Taste halten", "Man hört dich nur, solange du die Taste hältst."], ["offen", "Immer", "Man hört dich, sobald du etwas sagst. Nimm dafür Kopfhörer, sonst hören die anderen dein Spiel mit."]], func(v: Variant) -> void: S.stimme_art = v; e._merken = .6; _zeigen())))
	_taste_z = e._tastenzeile("sprechen", "Taste zum Sprechen"); (_taste_z.get_child(1) as Label).add_theme_font_override("font", Stil.liste()); (_taste_z.get_child(1) as Label).add_theme_font_size_override("font_size", 30); _taste_z.add_child(B.luft(0, 16)); e._liste.add_child(_taste_z); _nur.append(_taste_z)
	var kn := _taste_z.find_children("*", "Button", true, false); for i in range(1, kn.size()): kn[i - 1].focus_neighbor_right = kn[i - 1].get_path_to(kn[i]); kn[i].focus_neighbor_left = kn[i].get_path_to(kn[i - 1])          # die Zeilen darueber und darunter sind breiter und fingen den Pfeil sonst ab
	_geraete = _liste(); _geraet = e._dazu(B.auswahl("Mikrofon", "Nimm das, bei dem sich der Balken bewegt, wenn du redest.", _gewaehlt(), _geraete, func(v: Variant) -> void: S.stimme_geraet = v; e._merken = .6; if st: st.neu_oeffnen())); _nur.append(_geraet)
	_test = e._dazu(B.aktion("Ausprobieren", "Sprich drei Sekunden lang. Danach hörst du dich so, wie die anderen dich hören.", _probe)); _nur.append(_test)
	var r := B.rand(20, 4, 20, 14); _balken = B.Balken.new(10.0); r.add_child(_balken); e._liste.add_child(r); _nur.append(r)
	e._dazu(B.TonZeile.new("vol_reden", "Stimmen", "So laut hörst du die anderen, wenn sie mit dir reden."))
	_wer = B.spalte(2); e._liste.add_child(_wer); _leute(); _zeigen()
func _liste() -> Array: return st.geraete() if st else [["", "Standard"]]
func _gewaehlt() -> String: var g := str(Game.settings.get("stimme_geraet", "")); return g if _geraete.any(func(q: Array) -> bool: return q[0] == g) else ""
func _zeigen() -> void:
	var an := bool(Game.settings.get("stimme_an", false)); for c: Control in _nur: c.visible = an
	_taste_z.visible = an and str(Game.settings.get("stimme_art", "druecken")) == "druecken"; e._nachbarn(); e._satz_jetzt()
func _probe() -> void:
	if st == null: return
	if st.probe_stand() >= 0.0: st.probe_aus()
	else: st.probe_an()
## Wer gerade mitfaehrt, einzeln abstellbar
func _leute() -> void:
	var k := ""; if st and net.online: for nr: int in net.players: if nr != net.ich: k += "%d %s %s," % [nr, net.players[nr].name, st.stumm(nr)]
	if k == _da: return
	var f := e.get_viewport().gui_get_focus_owner(); var fok: int = f.get_meta("nr", -1) if f and _wer.is_ancestor_of(f) else -1; _da = k; B.leeren(_wer); if k == "": return
	var l := Stil.label("Wen du hören willst", "satz_leise"); l.custom_minimum_size.y = 62; l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM; var m := B.rand(20, 0, 0, 4); m.add_child(l); _wer.add_child(m)
	for nr: int in net.players:
		if nr == net.ich: continue
		var z := B.schalter(str(net.players[nr].name), "Aus: Du hörst ihn nicht mehr. Er bekommt davon nichts mit.", not st.stumm(nr), func(an: Variant) -> void: st.setze_stumm(nr, not bool(an))); z.still = true; z.custom_minimum_size.y = 58; z.set_meta("nr", nr); _wer.add_child(z); if nr == fok: z.grab_focus()
func _process(dt: float) -> void:
	if e == null: return
	var an: bool = st != null and bool(Game.settings.get("stimme_an", false)); if st: st.pruefen = an
	var p: float = st.probe_stand() if an else -1.0; _balken.setze(st.pegel() if an else 0.0, st.pegel() if an else 0.0); var s := ""
	if p == 2.0: s = "So klingst du"
	elif p >= 0.0: s = "Sprich jetzt, noch %d" % ceili((1.0 - p) * 3.0)
	if _test.rechts != s: _test.rechts = s; _test.queue_redraw()
	_t -= dt; if _t > 0.0: return
	_t = .3; _leute(); var g := _liste(); if g != _geraete: _geraete = g; _geraet.optionen = g; _geraet.wert = _gewaehlt(); _geraet.queue_redraw()
	if stand() != _stand: _stand = stand(); e._satz_jetzt()
## Der Satz unten, solange links das Kapitel gewaehlt ist
func stand() -> String:
	if st == null: return ""
	if st.fehler != "": return st.fehler
	if net.online and not st.erlaubt(): return "In dieser Runde hat der Gastgeber das Sprechen ausgeschaltet."
	if not st.an(): return "Dein Mikrofon ist zu. Die anderen hörst du trotzdem."
	if str(Game.settings.get("stimme_art", "druecken")) == "offen": return "Dein Mikrofon ist an, solange du mit anderen fährst."
	var n: String = e.Belegung.name_von("sprechen", 0); return "Halte %s und sprich." % n if n != "–" else "Dir fehlt noch eine Taste zum Sprechen."
