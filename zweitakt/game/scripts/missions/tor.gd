extends Node3D
## TOR fuer Rennen, wie Leute es selbst aufbauen: Verkehrskegel links und rechts am Fahrbahnrand, am Ziel dazu eine Kreidelinie quer ueber die Strasse. Nichts leuchtet.
##   var t := Tor.make(tor, farbe); add_child(t)     tor = Eintrag aus kurse.gd {pos, dir, halb, art}
##   t.kraft = 1 (dran, bekommt den Zielpfeil) | .3 (kommt danach) · t.durchfahren() raeumt es weg, sobald es hinter einem liegt
const Strecke := preload("res://scripts/jobs/strecke.gd")
const Pylon := preload("res://scripts/jobs/pylon.gd")
const Pfeil := preload("res://scripts/ui/zielpfeil.gd")
var tor := {}
var farbe := Color("#ffb020")
var kraft := 1.0
var ziel := true; var radius := 7.0; var hoehe := 1.1; var fuell := 0.0; var gut := 0.0          ## fuer ui/zielpfeil.gd, wie bei jobs/marker.gd
var _weg := -1.0

static func make(t: Dictionary, f: Color) -> Node3D:
	var n: Node3D = (load("res://scripts/missions/tor.gd") as GDScript).new(); n.tor = t; n.farbe = f; return n

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_to_group("weltmarken"); Pfeil.sicher(get_tree())
	var p: Vector2 = tor.pos; var d: Vector2 = tor.dir; var h: float = tor.halb; global_transform = Transform3D(Basis(), Vector3(p.x, Strecke.hoehe(p), p.y)); if DisplayServer.get_name() == "headless": return
	var q := Vector2(-d.y, d.x); var l := []; var am_ziel: bool = tor.get("art", "tor") == "ziel"
	for s: float in [-1.0, 1.0]: for k in (3 if am_ziel else 2): l.append(p + q * s * h - d * (k * 1.1))
	Pylon.stell(self, l); if am_ziel: Pylon.linie(self, p - q * (h - .35), p + q * (h - .35), .14)

func durchfahren() -> void: if _weg < 0.0: _weg = 0.0; ziel = false
func _process(dt: float) -> void: if _weg >= 0.0: _weg += dt; if _weg > 2.5: queue_free()
