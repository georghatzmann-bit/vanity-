extends Control
## GRUNDLAGE jedes Bildschirms. Ein Bildschirm ist ein Skript mit  extends "res://scripts/ui/schirm.gd"  und ueberschreibt, was er braucht:
##   func bauen() -> void              Inhalt anlegen (Behaelter "inhalt" nutzen; kopf("Titel") macht Kopfzeile + Fusszeile)
##   func auf(daten: Dictionary)       wurde geoeffnet (Daten aus ui.oeffne("name", daten))
##   func zu() -> void                 wird geschlossen
##   func wieder() -> void             liegt wieder oben (der Bildschirm darueber wurde geschlossen)
##   func zurueck() -> bool            Esc/B: true = selbst behandelt (z. B. Unterseite verlassen)
##   func blaettern(d: int) -> void    Q/E bzw. LB/RB
##   func taste(e: InputEvent) -> bool freie Tasten; true = verbraucht
##   func hinweise() -> Array          Fusszeile: [["ui_accept", "Auswählen"], ["ui_cancel", "Zurück"]]
##   func fokus_start() -> Control     erstes Element fuer Tastatur/Gamepad (sonst das erste fokussierbare)
## SPALTENBILD (Menues): spaltenbild("Einstellungen") legt links die feste Spalte mit schraeger Kante an und gibt den Behaelter fuer ihre Zeilen zurueck, punkt("Weiter", tu) macht eine Zeile.
##   sp_rechts (= inhalt) neben der Spalte, sp_unten ganz unten in der Spalte, Tasten unten rechts. grund = true: rechts eine ruhige Flaeche statt Spielbild. Rubriken = Zeilen, die rechts die Seite wechseln (wie B.Reiter)
## Eigenschaften: haelt_an (Spiel anhalten), vorhang (1 = unscharf + dunkel, 0 = Verlauf links, -1 = keiner, fuer 3D-Bildschirme), hud_an
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const RAND := 64
var ui: Node                              ## ui.gd
var haelt_an := true
var vorhang := 1.0
var hud_an := false
var breite_max := 1744.0                  ## Inhaltsbreite; auf sehr breiten Bildschirmen mittig
var aussen: MarginContainer
var inhalt: VBoxContainer                 ## Hauptbereich zwischen Kopf und Fuss
var _fuss: HBoxContainer
var _geld: Label
var fokus_alt: Control = null
var kopf_frei: Control = null             ## leere Stelle in der Kopfzeile zwischen Titel und Geld: dort zeigt meldungen.gd Meldungen, ohne etwas zu verdecken

func _init() -> void: set_anchors_preset(PRESET_FULL_RECT); mouse_filter = MOUSE_FILTER_IGNORE; theme = Stil.thema()
func bauen() -> void: pass
func auf(_daten: Dictionary) -> void: pass
func zu() -> void: pass
func wieder() -> void: pass
func zurueck() -> bool: return false
func blaettern(_d: int) -> void: pass
func taste(_e: InputEvent) -> bool: return false
func hinweise() -> Array: return [["ui_accept", "Auswählen"], ["ui_cancel", "Zurück"]]
func fokus_start() -> Control: return null

func grundriss() -> VBoxContainer:
	aussen = B.rand(RAND, 56, RAND, 40); aussen.set_anchors_preset(PRESET_FULL_RECT); add_child(aussen); inhalt = B.spalte(20); aussen.add_child(inhalt); resized.connect(_passe); _passe.call_deferred(); return inhalt
var spalte: B.Spalte = null; var sp_zeilen: VBoxContainer; var sp_unten: VBoxContainer; var sp_rechts: VBoxContainer; var _sp_links: VBoxContainer; var sp_breit := 1240.0          ## sp_breit: so breit wird der Bereich rechts hoechstens
func spaltenbild(titel := "", breit := 640.0, grund := false) -> VBoxContainer:
	if grund: var g := ColorRect.new(); g.color = Stil.FLAECHE; g.set_anchors_preset(PRESET_FULL_RECT); g.mouse_filter = MOUSE_FILTER_IGNORE; add_child(g)
	spalte = B.Spalte.new(breit); add_child(spalte); aussen = B.rand(RAND, 48, RAND, 40); aussen.set_anchors_preset(PRESET_FULL_RECT); add_child(aussen); var r := B.reihe(56); aussen.add_child(r)
	_sp_links = B.spalte(0); _sp_links.custom_minimum_size.x = breit - RAND - 8; r.add_child(_sp_links); if titel != "": _sp_links.add_child(Stil.label(titel, "titel")); _sp_links.add_child(B.luft(22))
	sp_zeilen = B.spalte(0); _sp_links.add_child(sp_zeilen); _sp_links.add_child(B.fuell()); sp_unten = B.spalte(4); _sp_links.add_child(sp_unten)
	var v := B.spalte(16); v.size_flags_horizontal = SIZE_EXPAND_FILL; r.add_child(v); sp_rechts = B.spalte(16); sp_rechts.size_flags_vertical = SIZE_EXPAND_FILL; v.add_child(sp_rechts); inhalt = sp_rechts
	_fuss = B.reihe(32); _fuss.alignment = BoxContainer.ALIGNMENT_END; _fuss.custom_minimum_size.y = 34; v.add_child(_fuss); _fuss_bild = not grund; fuss_neu(); fussplatz(); resized.connect(_passe); _passe.call_deferred(); return sp_zeilen
## Meldungen im Menue stehen unten im Streifen der Tasten, rechts neben der Spalte. Solange eine da ist, sind die Tasten weg: so verdeckt sie nie etwas
class Fussplatz extends Control:
	var s: Control                                                             ## der Bildschirm (schirm.gd)
	func _process(_dt: float) -> void:
		var x: float = s.spalte.breit if s.spalte else 0.0; position = Vector2(x, s.size.y - 90.0); size = Vector2(s.size.x - x - 24.0, 90.0)
		var m: Node = s.ui.get("meldungen") if s.ui else null; var da: bool = m != null and s.ui.oberster() == s and m._liste.get_child_count() > 0
		if s._fuss: for c: Node in s._fuss.get_children(): (c as Control).visible = not da
func fussplatz() -> void: var f := Fussplatz.new(); f.s = self; f.mouse_filter = MOUSE_FILTER_IGNORE; add_child(f); kopf_frei = f
## Eine Zeile in der Spalte. Der helle Balken endet genau an der schraegen Kante
func punkt(t: String, tu: Callable, g := 42) -> B.MenueZeile: var m := B.MenueZeile.new(t, "", g); m.spalte = spalte; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.pressed.connect(tu); sp_zeilen.add_child(m); return m
func _passe_spalte() -> void:
	var eng := size.y < 950.0; aussen.add_theme_constant_override("margin_left", RAND); aussen.add_theme_constant_override("margin_top", 34 if eng else 48); aussen.add_theme_constant_override("margin_bottom", 36 if eng else 40)
	aussen.add_theme_constant_override("margin_right", maxi(RAND, int(size.x - spalte.breit - 48.0 - sp_breit)))
func _passe() -> void:
	if spalte: _passe_spalte(); return
	if aussen == null: return
	var r := maxi(RAND if size.x > 1500 else 48, int((size.x - breite_max) * .5)); aussen.add_theme_constant_override("margin_left", r); aussen.add_theme_constant_override("margin_right", r)
	aussen.add_theme_constant_override("margin_top", 56 if size.y > 950 else 36); aussen.add_theme_constant_override("margin_bottom", 40 if size.y > 950 else 26)
## Kopfzeile (Titel, rechts Geld) + Inhalt + Fusszeile mit Tasten. rechts: Zusatz-Element in der Kopfzeile
func kopf(titel: String, unter := "", mit_geld := false, rechts: Control = null) -> VBoxContainer:
	var g := grundriss(); var k := B.reihe(20); g.add_child(k); var v := B.spalte(-4); v.size_flags_vertical = SIZE_SHRINK_CENTER; k.add_child(v)
	v.add_child(Stil.label(titel, "titel")); if unter != "": v.add_child(Stil.label(unter, "hinweis"))
	kopf_frei = B.fuell(); k.add_child(kopf_frei); if rechts: rechts.size_flags_vertical = SIZE_SHRINK_CENTER; k.add_child(rechts)
	if mit_geld and not Game.state.is_empty():
		_geld = Stil.label(Stil.geld(int(Game.state.money)), "titel2"); _geld.size_flags_vertical = SIZE_SHRINK_CENTER; k.add_child(_geld)
		Events.money_changed.connect(_geld_neu)
	var m := B.spalte(16); m.size_flags_vertical = SIZE_EXPAND_FILL; g.add_child(m); inhalt = m; _fuss = B.reihe(28); _fuss.custom_minimum_size.y = 32; g.add_child(_fuss); fuss_neu(); return m
func _geld_neu(w: int, _d: int) -> void: if is_instance_valid(_geld): _geld.text = Stil.geld(w)
func fuss_neu() -> void:
	if _fuss == null: return
	B.leeren(_fuss); if _fuss_bild and not _fuss.has_meta("hof"): _fuss.set_meta("hof", true); _fuss.draw.connect(_fuss_hof); _fuss.sort_children.connect(_fuss.queue_redraw)
	for h: Array in hinweise(): var t := B.Taste.new(h[0], h[1], 28); t.auf_bild = _fuss_bild; _fuss.add_child(t)
## Hinter den Tasten wird das Bild weich dunkler: Sie stehen auch mal vor einer hellen Wand
func _fuss_hof() -> void:
	if not _fuss_bild: return
	var r := Rect2(); for c: Node in _fuss.get_children(): if c is Control and c.visible and not c.is_queued_for_deletion(): r = c.get_rect() if not r.has_area() else r.merge(c.get_rect())
	if r.has_area(): Z.hof(_fuss, r, .44)
var _fuss_bild := false                   ## Tasten liegen direkt auf dem Spielbild: Schrift mit Schatten
func erster(n: Node = self) -> Control:
	for c in n.get_children():
		if c is Control and not c.visible: continue
		if c is Control and c.focus_mode == FOCUS_ALL and not (c is BaseButton and c.disabled): return c
		var r := erster(c); if r: return r
	return null

## Die Maus wechselt das Kapitel erst mit einem Klick, sonst springt die Seite schon beim Drueberfahren
class Rubrik extends B.MenueZeile:
	func aktiv() -> bool: return not disabled and has_focus()
## Zeilen in der Spalte, die rechts die Seite wechseln: Fokus auf eine Zeile zeigt sie sofort, Enter (Signal hinein) geht nach rechts. Aufrufe wie bei B.Reiter: i, setze, blaettern, gewechselt
class Rubriken extends VBoxContainer:
	signal gewechselt(i: int)
	signal hinein
	var namen: Array = []; var i := 0; var g := 42; var sp: Control
	func _init(n: Array, s: Control, gr := 42) -> void: g = gr; sp = s; add_theme_constant_override("separation", 0); mouse_filter = MOUSE_FILTER_IGNORE; namen = n; neu()
	func neu() -> void:
		B.leeren(self); i = clampi(i, 0, maxi(0, namen.size() - 1))
		for k in namen.size(): var m := Rubrik.new(str(namen[k]), "", g); m.spalte = sp; m.folgt_maus = false; m.size_flags_horizontal = SIZE_SHRINK_BEGIN; m.hier = k == i; m.focus_entered.connect(_auf.bind(k)); m.pressed.connect(func() -> void: hinein.emit()); add_child(m)
	func _auf(k: int) -> void: if k != i: setze(k)
	func setze(n: int, melden := true) -> void:
		if namen.is_empty(): return
		var alt := i; i = posmod(n, namen.size()); for k in get_child_count(): (get_child(k) as B.MenueZeile).hier = k == i
		if melden and alt != i: gewechselt.emit(i)
	func blaettern(d: int) -> void: setze(i + d); Stil.ton("ui_klick")
	func zeile() -> Control: return get_child(i) if i < get_child_count() else null
	func groesse(gr: int) -> void: g = gr; for m: B.MenueZeile in get_children(): m.groesse(gr)
