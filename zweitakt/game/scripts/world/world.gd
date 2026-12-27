extends Node3D
## Baut Heimsheim aus den Teilsystemen. Jedes System: extends Node3D, func build(world) (darf await benutzen), optional func stream(cam: Vector3).
signal progress(text: String, frac: float)
const SYSTEMS := {
	sky = ["res://scripts/world/sky.gd", "Himmel"], ground = ["res://scripts/world/ground.gd", "Gelände und Straßen"],
	buildings = ["res://scripts/world/buildings.gd", "3756 Gebäude"], nature = ["res://scripts/world/nature.gd", "44 515 Bäume"],
	landmarks = ["res://scripts/world/landmarks.gd", "McDonald's und Altstadt"], mcd = ["res://scripts/shop/mcd.gd", "McDonald's innen"], showroom = ["res://scripts/shop/showroom.gd", "Moped-Laden"], spaetschicht = ["res://scripts/shop/spaetschicht.gd", "Nichts Besonderes"],
	props = ["res://scripts/world/props.gd", "Schilder und Laternen"],
	life = ["res://scripts/life/life.gd", "Verkehr"], fx = ["res://scripts/fx/fx.gd", "Effekte"],
}
## Stehen still oder werden je Bild gesetzt: ohne Zwischenbilder der Physik. Sonst blendet Godot beim Nachladen zwischen dem alten und dem neuen Baum auf demselben Platz,
## und Baeume, Buesche und Gras fliegen bei mehr als 60 Bildern je Sekunde alle paar Meter quer durchs Bild (dev/test_zittern.gd). props und life haben bewegte Koerper und regeln das selbst.
const STILL := ["sky", "ground", "buildings", "nature", "landmarks", "mcd", "showroom"]
const ZL := preload("res://scripts/core/zeitlinie.gd")
var sys := {}
var _strom: Array[Node3D] = []            ## Teilsysteme mit stream(), in Baureihenfolge
var anteil := 1.0                         ## so viel vom Ladebalken gehoert build(); den Rest meldet main.gd (Shader vorbereiten)
func build(which: Array = SYSTEMS.keys()) -> void:
	Game.world = self; var i := 0
	for k in which:
		progress.emit(SYSTEMS[k][1], anteil * i / which.size()); await get_tree().process_frame
		if ResourceLoader.exists(SYSTEMS[k][0]):
			await ZL.lies(self, k); ZL.notiz(k + " lesen"); var n: Node3D = load(SYSTEMS[k][0]).new(); n.name = k; if k in STILL: n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(n); sys[k] = n; var t := Time.get_ticks_msec(); ZL.notiz(k + " bauen")
			await n.build(self); if n.has_method("stream"): _strom.append(n)
			print("[Welt] %s %d ms" % [k, Time.get_ticks_msec() - t])
		i += 1
	progress.emit("Fertig" if anteil >= 1.0 else "Grafik wird vorbereitet", anteil)
func melde(text: String, f: float) -> void: progress.emit(text, f)
func _process(_d: float) -> void:
	var c := get_viewport().get_camera_3d()
	if c == null: return
	var p := c.global_position; for n in _strom: ZL.notiz(n.name); n.stream(p)
	ZL.notiz("Spiel")
