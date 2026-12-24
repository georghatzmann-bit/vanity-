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
## Eigenschaften: haelt_an (Spiel anhalten), vorhang (1 = unscharf + dunkel, 0 = Verlauf links, -1 = keiner, fuer 3D-Bildschirme), hud_an
const Stil := preload("res://scripts/ui/stil.gd")
const Sym := preload("res://scripts/ui/symbole.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const B := preload("res://scripts/ui/bausteine.gd")
const RAND := 88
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
func _passe() -> void:
	if aussen == null: return
	var r := maxi(RAND if size.x > 1500 else 56, int((size.x - breite_max) * .5)); aussen.add_theme_constant_override("margin_left", r); aussen.add_theme_constant_override("margin_right", r)
	aussen.add_theme_constant_override("margin_top", 56 if size.y > 950 else 36); aussen.add_theme_constant_override("margin_bottom", 40 if size.y > 950 else 26)
## Kopfzeile (schraeger Titel, rechts Geld) + Inhalt + Fusszeile mit Tasten. rechts: Zusatz-Element in der Kopfzeile
func kopf(titel: String, unter := "", mit_geld := false, rechts: Control = null) -> VBoxContainer:
	var g := grundriss(); var k := B.reihe(20); g.add_child(k); var strich := TitelStrich.new(); k.add_child(strich); var v := B.spalte(-4); v.size_flags_vertical = SIZE_SHRINK_CENTER; k.add_child(v)
	v.add_child(Stil.label(titel.to_upper(), "titel")); if unter != "": v.add_child(Stil.label(unter, "hinweis"))
	kopf_frei = B.fuell(); k.add_child(kopf_frei); if rechts: rechts.size_flags_vertical = SIZE_SHRINK_CENTER; k.add_child(rechts)
	if mit_geld and not Game.state.is_empty():
		var f := B.Flaeche.new(14, Color(1, 1, 1, .06)); f.innen_rand(18, 8); f.size_flags_vertical = SIZE_SHRINK_CENTER; _geld = Stil.label(Stil.geld(int(Game.state.money)), "zahl", Stil.AKZENT); f.add_child(_geld); k.add_child(f)
		Events.money_changed.connect(_geld_neu)
	var m := B.spalte(16); m.size_flags_vertical = SIZE_EXPAND_FILL; g.add_child(m); inhalt = m; _fuss = B.reihe(28); _fuss.custom_minimum_size.y = 32; g.add_child(_fuss); fuss_neu(); return m
func _geld_neu(w: int, _d: int) -> void: if is_instance_valid(_geld): _geld.text = Stil.geld(w)
func fuss_neu() -> void:
	if _fuss == null: return
	B.leeren(_fuss); for h: Array in hinweise(): _fuss.add_child(B.Taste.new(h[0], h[1], 27))
func erster(n: Node = self) -> Control:
	for c in n.get_children():
		if c is Control and not c.visible: continue
		if c is Control and c.focus_mode == FOCUS_ALL and not (c is BaseButton and c.disabled): return c
		var r := erster(c); if r: return r
	return null

class TitelStrich extends Control:
	func _init() -> void: custom_minimum_size = Vector2(26, 54); size_flags_vertical = Control.SIZE_SHRINK_CENTER; mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void: Z.schraege(self, Rect2(0, 5, 9, 44), Stil.AKZENT, .21); Z.schraege(self, Rect2(14, 5, 4, 44), Color(Stil.AKZENT, .45), .21)
