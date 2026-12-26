extends CanvasLayer
## FOTOMODUS: Tasten links unten, Werte darueber, "Foto" rechts unten. Alles direkt auf dem Bild, damit man den Ausschnitt sieht. camera_rig.gd blendet die Ebene
## nach ein paar Sekunden und fuer die Aufnahme aus und schreibt die Werte nach `werte`.
const Stil := preload("res://scripts/ui/stil.gd")
const Z := preload("res://scripts/ui/zeichnen.gd")
const TASTEN := [["W A S D", "Fliegen"], ["Q  E", "Runter, hoch"], ["Shift", "Schneller"], ["X  Y", "Kippen"], ["Mausrad", "Zoom"], ["F", "Unschärfe"], ["Rechtsklick", "Schärfe festhalten"], ["Tab", "Hilfe aus"], ["P", "Zurück"]]
const PAD := [["LT RT", "Runter, hoch"], ["X", "Unschärfe"], ["B", "Zurück"]]
var werte := "": set = _w
var _b := Bild.new()
func _init() -> void: layer = 40; _b.a = self; _b.set_anchors_preset(Control.PRESET_FULL_RECT); _b.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_b)
func _w(t: String) -> void: if t != werte: werte = t; _b.queue_redraw()
class Bild extends Control:
	var a: CanvasLayer
	func _draw() -> void:
		var l: Array = PAD if Z.gamepad else TASTEN; var kb := 0.0; for q: Array in l: kb = maxf(kb, Z.kappenbreite(q[0], 36.0))
		var y := size.y - 56.0 - l.size() * 46.0 + 10.0; Z.auf_bild(self, "Fotomodus", Vector2(64, y - 74.0), Stil.titel(), 56, Stil.PAPIER); Z.auf_bild(self, a.werte, Vector2(64, y - 28.0), Stil.satz(), 28, Stil.PAPIER)
		for q: Array in l: Z.taste(self, q[0], Vector2(64, y), 36.0); Z.auf_bild(self, q[1], Vector2(64 + kb + 18.0, y + 28.0), Stil.satz(), 28, Stil.PAPIER); y += 46.0
		var n := "A" if Z.gamepad else "Klick"; var h := 56.0; var b := Z.kappenbreite(n, h); Z.taste(self, n, Vector2(size.x - 64 - b, size.y - 56 - h), h); Z.auf_bild(self, "Foto", Vector2(size.x - 64 - b - 18, size.y - 56 - 11), Stil.liste(), 58, Stil.PAPIER, 2)
