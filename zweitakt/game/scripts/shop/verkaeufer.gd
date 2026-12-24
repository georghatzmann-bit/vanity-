extends "res://scripts/bike/rider.gd"
## Verkäufer hinter der Theke (erfundene Figur, blender/shop_figur.py). Steht, schaut herum, dreht sich zu dir und winkt, wenn du reinkommst.
## Haltung, Blick und Gesicht kommen aus rider.gd (warte). Eigene Kleidung: folgt nicht den Farben, die du für dich gewählt hast.
const KLEIDUNG := {jacke = "#23404a", hose = "#2a2c30"}
static func gibt() -> bool: return ResourceLoader.exists("res://assets/models/figuren/haendler.glb")
func beginne(blick: Node3D) -> void:
	kind = "haendler"; _laden()
	if skel == null: return
	super.helm("ohne"); _aussehen_lesen(); warte(blick)
func helm(_art: String) -> void: pass
func _aussehen_lesen() -> void:
	if skel == null: return
	aussehen(KLEIDUNG)
	for n: String in ["jacke", "hose"]:                 # gleicher Stoff wie beim Fahrer, also auch dessen Grundton zum Umfärben
		var g: Array = GRUND.get("fahrer_" + n, []); if g.size() == 2 and mats.has(n): (mats[n] as ShaderMaterial).set_shader_parameter("grund", g[0]); (mats[n] as ShaderMaterial).set_shader_parameter("grund_hell", g[1])
func gruss() -> void: emote("winken")
