extends "res://scripts/ui/schirm.gd"
## "SO SIEHST DU AUS": den eigenen Charakter machen. Links Rubriken und Farben, rechts steht die Figur gross auf der Buehne. Jede Aenderung sieht man sofort, gespeichert wird erst mit "Fertig".
##   ui.oeffne("figur", {danach = Callable})   Online vor dem Start (ui/lobby.gd). Ohne danach: umziehen, danach zurueck
const Raum := preload("res://scripts/ui/raum3d.gd"); const Daten := preload("res://scripts/bike/figur_daten.gd"); const T2 := preload("res://scripts/ui/teil2.gd")
const REITER := ["Fertige Looks", "Helm", "Kleidung", "Gesicht"]
const FARBEN := [["#15171a", "Schwarz"], ["#5b6066", "Grau"], ["#f1efe8", "Weiß"], ["#a01a17", "Rot"], ["#c75a1c", "Orange"], ["#e2a72c", "Gelb"], ["#2f6b3c", "Grün"], ["#5d6b3a", "Oliv"], ["#24507f", "Blau"], ["#8fb7c9", "Hellblau"], ["#6a3d86", "Lila"], ["#8a5a35", "Braun"]]
const WORT := {integral = "Integral", jet = "Jethelm", dunkel = "Dunkel", klar = "Klar", gold = "Gold", blau = "Blau", glanz = "Glänzend", matt = "Matt", metallic = "Metallic", hell = "Hell", mittel = "Mittel", braun = "Braun", schwarz = "Schwarz", blond = "Blond", rot = "Rot", grau = "Grau"}
## Kamera je Rubrik: [Gier, Neigung, Abstand, Blickwinkel, Punkt]
const BLICK := [[.42, .06, 4.7, 28.0, Vector3(0, .95, 0)], [.62, .05, 1.75, 28.0, Vector3(0, 1.66, 0)], [.42, .05, 3.7, 28.0, Vector3(0, 1.05, 0)], [.34, .02, 1.35, 28.0, Vector3(0, 1.66, 0)]]
var raum: Node3D; var r: Node3D; var d := {}; var _danach := Callable(); var _reiter: Rubriken; var _platz: VBoxContainer; var _ja: B.MenueZeile; var _fertig := false; var _erste: Control; var _auge: Node3D          ## _auge: dahin schaut er. rider.gd rechnet 1,35 m Kopfhoehe dazu, darum liegt der Punkt so weit unter der Kamera
func _init() -> void: super(); vorhang = -1.0
func hinweise() -> Array: return [["ui_accept", "Auswählen"], ["blaettern", "Weiter"], ["ui_cancel", "Zurück"]]
func bauen() -> void:
	spaltenbild("So siehst du aus", 800.0); _reiter = Rubriken.new(REITER, spalte, 38); sp_zeilen.add_child(_reiter); _reiter.gewechselt.connect(_seite); _reiter.hinein.connect(func() -> void: if _erste: _erste.grab_focus())
	sp_zeilen.add_child(B.luft(22)); _platz = B.spalte(6); _platz.custom_minimum_size.x = 560; sp_zeilen.add_child(_platz)
	var z := B.MenueZeile.new("Überrasch mich", "", 30); z.spalte = spalte; z.size_flags_horizontal = SIZE_SHRINK_BEGIN; z.pressed.connect(_zufall); sp_unten.add_child(z)
	_ja = B.MenueZeile.new("Fertig", "", 50); _ja.spalte = spalte; _ja.size_flags_horizontal = SIZE_SHRINK_BEGIN; _ja.pressed.connect(_nimm); sp_unten.add_child(_ja)
func auf(w: Dictionary) -> void:
	_danach = w.get("danach", Callable()); d = Daten.pruefe(Game.eigen("figur")); raum = Raum.new(); raum.auf(self); raum.versatz = Vector2(.33, 0)
	r = load("res://scripts/bike/rider.gd").new(); raum._halter.add_child(r); r.setup("fahrer", null); r.eigener = false; _auge = Node3D.new(); raum.add_child(_auge); _auge.top_level = true; r.warte(_auge); raum.schau.drehen = 0.0; raum.schau.fahrer = false; raum.schau.zeige(r)
	_reiter.setze(0, false); _seite(0); raum.schau._setze(1.0); raum.schau._versatz = raum.versatz; _an()
func zu() -> void: if raum: raum.zu()
func fokus_start() -> Control: return _reiter.zeile()
func _process(_dt: float) -> void: if is_instance_valid(_auge) and raum.schau: _auge.global_position = raum.schau.cam.global_position - Vector3(0, 1.35, 0)
func blaettern(n: int) -> void: _reiter.blaettern(n); var z := _reiter.zeile(); if z: z.grab_focus()
func _an() -> void: if is_instance_valid(r): r.aussehen(d); r.helm_ab(_reiter.i == 3)
func _seite(i: int) -> void:
	B.leeren(_platz); _erste = null; var s: Node3D = raum.schau; var b: Array = BLICK[i]; s._zg = b[0]; s._zn = b[1]; s._za = b[2]; s._zf = b[3]; s._zp = b[4]; s._ruhe = 0.0
	match i:
		0: for l: Dictionary in load("res://scripts/bike/rider.gd").LOOKS: var m := B.MenueZeile.new(l.name, "", 32); m.spalte = spalte; m.folgt_maus = false; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(_look.bind(l)); _dazu(m)
		1: _wahl("Form", "helm_art"); _farben("Farbe", "helm"); _farben("Streifen", "helm2"); _wahl("Visier", "visier"); _wahl("Lack", "lack")
		2: _farben("Jacke", "jacke"); _farben("Hose", "hose"); _farben("Handschuhe", "handschuhe")
		3: _wahl("Haut", "haut"); _wahl("Haare", "haare")
	_an()
func _dazu(c: Control) -> void: _platz.add_child(c); if _erste == null: _erste = c
func _look(l: Dictionary) -> void:
	for k: String in Daten.STOFF: d[k] = str(l.get(k, ""))
	d.helm_art = str(l.get("helm_art", "integral")); d.visier = str(l.get("visier", "dunkel")); d.lack = "matt" if l.get("matt", false) else "metallic" if l.get("metallic", false) else "glanz"; d = Daten.pruefe(d); _an(); Stil.ton("ui_ok")
func _wahl(titel: String, k: String) -> void:
	var o := []; for w: String in Daten.SEHR[k]: o.append([w, WORT[w]])
	var z := B.auswahl(titel, "", d[k], o, func(w: Variant) -> void: d[k] = str(w); d = Daten.pruefe(d); _an()); z.still = true; z.bund = true; z.custom_minimum_size = Vector2(590, 54); z.size_flags_horizontal = SIZE_SHRINK_BEGIN; _dazu(z)
func _farben(titel: String, k: String) -> void:
	var kopf_ := B.reihe(14); var t := Stil.label(titel, "satz"); var n := Stil.label("", "satz_leise"); kopf_.add_child(t); kopf_.add_child(n); _platz.add_child(kopf_); var g := B.reihe(3); var alle: Array = [["", "Original"]] + FARBEN
	var male := func() -> void: for c: T2.Farbfeld in g.get_children(): c.an = c.get_meta("f") == d[k]; c.queue_redraw(); if c.an: n.text = c.titel
	for f: Array in alle:
		var c := T2.Farbfeld.new(Color("#3a322b") if f[0] == "" else Color(f[0]), f[1], 42); c.custom_minimum_size = Vector2(41, 44); c.folgt_maus = false; c.set_meta("f", f[0]); g.add_child(c)
		c.pressed.connect(func() -> void: d[k] = f[0]; _an(); male.call(); Stil.ton("ui_ok")); c.focus_entered.connect(func() -> void: n.text = f[1]); c.focus_exited.connect(func() -> void: male.call_deferred())
	male.call(); _platz.add_child(g); if _erste == null: _erste = g.get_child(0)
	_platz.add_child(B.luft(8))
func _zufall() -> void:
	for k: String in Daten.SEHR: d[k] = (Daten.SEHR[k] as Array).pick_random()
	for k: String in Daten.STOFF: d[k] = FARBEN.pick_random()[0] if randf() < .8 else ""
	d = Daten.pruefe(d); Stil.ton("ui_ok"); _seite(_reiter.i)
func _nimm() -> void:
	if _fertig: return
	_fertig = true; Daten.nimm(d); Stil.ton("ui_erfolg"); var w := _danach; ui.zurueck(); if w.is_valid(): w.call()
