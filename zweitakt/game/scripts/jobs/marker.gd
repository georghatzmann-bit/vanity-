extends Node3D
## Zielpunkt fuer Auftraege, Missionen, Laeden, Rennen. In der Welt sieht man davon NICHTS Leuchtendes: ui/zielpfeil.gd zeigt am Bildschirm einen kleinen Pfeil mit Entfernung.
##   const Marker := preload("res://scripts/jobs/marker.gd")
##   var m := Marker.make("pizza", Color("#ff7a3c"), "Pizzeria"); add_child(m); m.global_position = boden
##   m.radius = 5.5        so nah muss man heran, dort blendet der Pfeil aus · m.fuellung(0..1) Fortschritt beim Anhalten · m.leuchten(0..1) "jetzt!" in Gruen
##   m.kraft = .5          erst spaeter dran: kein Pfeil · m.ziel = false   nur ein Ort, kein Ziel (Startpunkt, Fund): nie ein Pfeil
##   m.kegel = 1           ein Verkehrskegel am Strassenrand · 2 = einer links, einer rechts (Startplatz)
## art und farbe bleiben fuer Karte und Anzeige lesbar.
const Pylon := preload("res://scripts/jobs/pylon.gd")
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Pfeil := preload("res://scripts/ui/zielpfeil.gd")
var art := "ziel"
var farbe := Color(1, .75, .2)
var text := ""
var kraft := 1.0
var ziel := true
var radius := 5.5
var hoehe := 1.6                           ## so hoch ueber dem Boden zeigt der Pfeil hin
var kegel := 0
var fuell := 0.0
var gut := 0.0

static func make(art_: String, farbe_: Color, text_: String) -> Node3D:
	var m: Node3D = (load("res://scripts/jobs/marker.gd") as GDScript).new(); m.art = art_; m.farbe = farbe_; m.text = text_; return m
func _ready() -> void: add_to_group("weltmarken"); Pfeil.sicher(get_tree()); if kegel > 0 and DisplayServer.get_name() != "headless": _kegel.call_deferred()          # call_deferred: der Ort wird erst nach add_child gesetzt
func fuellung(x: float) -> void: fuell = x
func leuchten(x: float) -> void: gut = x
func _kegel() -> void:
	if not is_inside_tree(): return
	var p := Vector2(global_position.x, global_position.z); var r := Strecke.naechste(p, 25.0); if r.is_empty(): Pylon.stell(self, [p]); return
	var q := (r.dir as Vector2).orthogonal(); if q.dot(p - r.pos) < 0.0: q = -q
	Pylon.stell(self, [p + q * 1.25] if kegel == 1 else [p + q * minf(radius, 1.1), p - q * minf(radius, 1.1)])
